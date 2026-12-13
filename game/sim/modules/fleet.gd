class_name SimFleet
extends SimModule
## Fishing grounds, the boat and its trip pipeline (provision -> at sea -> landing).
## v4 (M12) adds several boats, hulls and parts here.

## Minimum deckhands per hull (PLAN.md v4 section 10.1).
const HULL_MIN_DECKHANDS := {"skiff": 0, "cutter": 1, "longliner": 2, "trawler": 3}
const DEFAULT_BOAT_ID := "boat_1"
const OWNER := "owner"
## Each deckhand on an owner trip nets this share of the ground's base yield per sea day.
const NET_SHARE_PER_DAY := 0.3

var boats: Array[Dictionary] = [{"id": DEFAULT_BOAT_ID, "name": "Skiff", "hull": "skiff"}]
var grounds: Array[Dictionary] = []
var grounds_by_id: Dictionary = {}
var active_trip: Dictionary = {}
var trips_launched: int = 0


func module_id() -> String:
	return "fleet"


func load_data() -> void:
	SimModule.load_json_list("res://data/grounds.json", "grounds", grounds, grounds_by_id)
	# M9 renamed deep_trench -> kelp_trench; keep old saves' active trips pointed
	# at the same water instead of falling back to the first ground.
	if not grounds_by_id.has("deep_trench") and grounds_by_id.has("kelp_trench"):
		grounds_by_id["deep_trench"] = grounds_by_id["kelp_trench"]


func is_ground_unlocked(ground_id: String) -> bool:
	var g: Dictionary = grounds_by_id.get(ground_id, {})
	if g.is_empty() or not bool(g.get("available", true)):
		return false
	return sim().company.know_how >= int(g.get("unlock_know_how", 0))


## Grounds this milestone has opened for trips (the others are still data-only).
func available_grounds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g in grounds:
		if bool(g.get("available", true)):
			out.append(g)
	return out


func get_boat(boat_id: String) -> Dictionary:
	for b in boats:
		if str(b["id"]) == boat_id:
			return b
	return {}


func get_min_deckhands(boat_id: String) -> int:
	return int(HULL_MIN_DECKHANDS.get(str(get_boat(boat_id).get("hull", "skiff")), 0))


func is_boat_at_sea(boat_id: String) -> bool:
	return not active_trip.is_empty() and str(active_trip.get("boat_id", DEFAULT_BOAT_ID)) == boat_id


## Crew rules for sailing (PLAN.md v4 section 10.1). The HUD shows the same
## reasons, and plan_trip() calls this, so the UI cannot bypass it.
## skipper_id is "owner" or a hired skipper's id; crew_ids are hired deckhands.
func can_launch_trip(boat_id: String, skipper_id: String, crew_ids: Array = []) -> Dictionary:
	var crew := sim().crew
	var reasons: Array[String] = []
	if get_boat(boat_id).is_empty():
		reasons.append("Unknown boat.")
		return {"ok": false, "reasons": reasons}
	if is_boat_at_sea(boat_id):
		reasons.append("The boat is already at sea.")

	if skipper_id == "":
		reasons.append("Needs a skipper")
	elif skipper_id != OWNER:
		var skipper := crew.get_member(skipper_id)
		if skipper.is_empty():
			reasons.append("Needs a skipper")
		elif str(skipper.get("role", "")) != "skipper":
			reasons.append("%s is not a skipper" % skipper["name"])
		elif crew.is_busy(skipper_id):
			reasons.append("%s is at sea" % skipper["name"])

	var deckhands := 0
	var seen: Dictionary = {}
	for raw_id in crew_ids:
		var id := str(raw_id)
		if seen.has(id) or id == skipper_id:
			continue
		seen[id] = true
		var m := crew.get_member(id)
		if m.is_empty():
			reasons.append("%s is not hired" % id)
		elif str(m.get("role", "")) != "deckhand":
			reasons.append("%s is not a deckhand" % m["name"])
		elif crew.is_busy(id):
			reasons.append("%s is at sea" % m["name"])
		else:
			deckhands += 1
	var missing := get_min_deckhands(boat_id) - deckhands
	if missing > 0:
		reasons.append("Needs %d more deckhand%s" % [missing, "" if missing == 1 else "s"])

	return {"ok": reasons.is_empty(), "reasons": reasons}


## Picks the crew for skipper = "crew": the best free hired skipper plus every
## free deckhand. skipper_id is "" when no skipper is free.
func auto_crew() -> Dictionary:
	var crew := sim().crew
	return {
		"skipper_id": crew.best_skipper_id(crew.get_available("skipper")),
		"crew_ids": crew.get_available("deckhand"),
	}


## skipper: "crew" (auto-pick free hired crew), "owner", or a hired skipper id.
## crew_ids: deckhand ids; ignored for "crew", which picks them automatically.
func plan_trip(ground_id: String, target_species_id: String = "", skipper: String = "crew", budgets: Dictionary = {}, crew_ids: Array = [], boat_id: String = DEFAULT_BOAT_ID) -> Dictionary:
	var s := sim()
	if is_boat_at_sea(boat_id):
		return _blocked(["A trip is already active."])
	if not grounds_by_id.has(ground_id):
		return _blocked(["Unknown fishing ground."])
	if not is_ground_unlocked(ground_id):
		return _blocked(["Ground locked (need more know-how)."])

	var skipper_id := skipper
	var deckhand_ids: Array = crew_ids.duplicate()
	if skipper == "crew":
		var picked := auto_crew()
		skipper_id = str(picked["skipper_id"])
		deckhand_ids = picked["crew_ids"]
	var check := can_launch_trip(boat_id, skipper_id, deckhand_ids)
	if not bool(check["ok"]):
		return _blocked(check["reasons"])

	var ground: Dictionary = grounds_by_id[ground_id]
	var fuel_mult := clampf(float(budgets.get("fuel", 1.0)), 0.7, 1.4)
	var ice_mult := clampf(float(budgets.get("ice", 1.0)), 0.7, 1.4)
	var bait_mult := clampf(float(budgets.get("bait", 1.0)), 0.7, 1.4)

	var fuel_cost := float(ground.get("fuel_cost", 20)) * fuel_mult
	var ice_cost := 10.0 * ice_mult
	var bait_cost := 12.0 * bait_mult
	var total_cost := snappedf(fuel_cost + ice_cost + bait_cost, 0.01)

	if s.company.money < total_cost:
		return _blocked(["Not enough funds ($%.2f needed)." % total_cost])

	var is_owner := skipper_id == OWNER
	var sailing: Array[String] = []
	if not is_owner:
		sailing.append(skipper_id)
	for id in deckhand_ids:
		if not sailing.has(str(id)):
			sailing.append(str(id))

	s.company.add_money(-total_cost)
	active_trip = {
		"id": s.next_id(),
		"boat_id": boat_id,
		"ground_id": ground_id,
		"ground_name": str(ground.get("name", ground_id)),
		"target_species_id": target_species_id,
		"skipper": OWNER if is_owner else "crew",
		"skipper_id": skipper_id,
		"crew_ids": sailing,
		"crew_skill": 0.0 if is_owner else s.crew.trip_skill(skipper_id, deckhand_ids),
		"phase": "provision",
		"days_remaining": 1,
		"total_sea_days": int(ground.get("sea_days", 2)),
		"fuel_budget": fuel_mult,
		"ice_budget": ice_mult,
		"bait_budget": bait_mult,
		"total_cost": total_cost,
	}
	if is_owner:
		# Owner trips are fished by hand, one session per sea day (#28).
		active_trip["deckhands"] = deckhand_ids.size()
		active_trip["day_fished"] = false
		active_trip["sea_catches"] = []
		active_trip["sea_lost"] = 0
		active_trip["sea_snaps"] = 0
		active_trip["sea_bait"] = 0
	s.crew.set_assignment(sailing, boat_id)
	trips_launched += 1
	s.trip_updated.emit(active_trip)
	return {"ok": true, "trip": active_trip}


func _blocked(reasons: Array) -> Dictionary:
	return {"ok": false, "reason": str(reasons[0]), "reasons": reasons}


func tick_day() -> void:
	if active_trip.is_empty():
		return
	var s := sim()
	if is_owner_at_sea():
		# The day ends: if the owner did not fish it, they fished it off-screen.
		if not bool(active_trip.get("day_fished", false)):
			_record_sea_day(_auto_sea_day(active_trip))
		active_trip["day_fished"] = false
	active_trip["days_remaining"] = int(active_trip["days_remaining"]) - 1
	if int(active_trip["days_remaining"]) > 0:
		s.trip_updated.emit(active_trip)
		return

	if str(active_trip["phase"]) == "provision":
		active_trip["phase"] = "at_sea"
		active_trip["days_remaining"] = int(active_trip["total_sea_days"])
		s.trip_updated.emit(active_trip)
	elif str(active_trip["phase"]) == "at_sea":
		var finished := active_trip.duplicate(true)
		active_trip.clear()
		s.crew.set_assignment(finished.get("crew_ids", []), "")
		var res := resolve_owner_trip(finished) if str(finished.get("skipper", "")) == OWNER else resolve_crew_trip(finished)
		s.ingest_catch_result(res, float(finished.get("total_cost", 0.0)))
		s.trip_updated.emit({})


# --- Owner-skippered trips: one hand-fishing session per sea day (#28) ---

func is_owner_at_sea() -> bool:
	return not active_trip.is_empty() and str(active_trip.get("skipper", "")) == OWNER \
		and str(active_trip.get("phase", "")) == "at_sea"


## True when the owner is at sea and today's session has not been fished yet.
func needs_owner_sea_day() -> bool:
	return is_owner_at_sea() and not bool(active_trip.get("day_fished", false))


## {ground_id, ground_name, bands, day, total_days, deckhands} for today's sea day.
func owner_sea_day_info() -> Dictionary:
	if not is_owner_at_sea():
		return {}
	var ground: Dictionary = grounds_by_id.get(str(active_trip["ground_id"]), {})
	var total := int(active_trip.get("total_sea_days", 1))
	return {
		"ground_id": str(active_trip["ground_id"]),
		"ground_name": str(active_trip.get("ground_name", "")),
		"bands": ground.get("bands", ["shallow"]).duplicate(),
		"day": clampi(total - int(active_trip.get("days_remaining", total)) + 1, 1, total),
		"total_days": total,
		"deckhands": int(active_trip.get("deckhands", 0)),
	}


## Store a hand-fished sea-day session on the trip. The fish stay aboard
## (iced in the hold) and land with the boat. Returns false if no session is due.
func record_owner_sea_day(result: CatchResult) -> bool:
	if not needs_owner_sea_day() or result == null:
		return false
	_record_sea_day(result)
	active_trip["day_fished"] = true
	sim().trip_updated.emit(active_trip)
	return true


## The owner hands today to the crew: the off-screen auto haul is recorded now.
func auto_owner_sea_day() -> bool:
	if not needs_owner_sea_day():
		return false
	_record_sea_day(_auto_sea_day(active_trip))
	active_trip["day_fished"] = true
	sim().trip_updated.emit(active_trip)
	return true


func _record_sea_day(result: CatchResult) -> void:
	var stored: Array = active_trip.get("sea_catches", [])
	for c in result.catches:
		stored.append(c.duplicate(true))
	active_trip["sea_catches"] = stored
	active_trip["sea_lost"] = int(active_trip.get("sea_lost", 0)) + result.lost_fish
	active_trip["sea_snaps"] = int(active_trip.get("sea_snaps", 0)) + result.line_snaps
	active_trip["sea_bait"] = int(active_trip.get("sea_bait", 0)) + result.bait_used


## One sea day fished off-screen by the owner (v1 owner-trip rate, split per day).
func _auto_sea_day(trip: Dictionary) -> CatchResult:
	var s := sim()
	var rng := s.rng
	var ground: Dictionary = grounds_by_id.get(str(trip["ground_id"]), grounds[0])
	var res := CatchResult.new()
	res.location = str(trip["ground_id"])
	res.season = s.calendar.get_season()
	res.auto_fished = true
	var pool := _ground_pool(ground, res.season, false)
	var days := maxi(1, int(trip.get("total_sea_days", 1)))
	var per_day := float(ground.get("base_yield", 5)) * float(trip.get("bait_budget", 1.0)) * 1.15 / float(days)
	var count := maxi(1, int(round(per_day * rng.randf_range(0.85, 1.15))))
	var acc := 0.80 + (float(trip.get("ice_budget", 1.0)) - 1.0) * 0.25
	for _i in range(count):
		var sp := _pick_species(pool, str(trip.get("target_species_id", "")), rng)
		res.bait_used += 1
		res.add_catch(sp, clampf(acc + rng.randf_range(-0.10, 0.08), 0.35, 0.96), false, rng)
	return res


## Everything the owner trip brings home: the per-day sessions plus the
## deckhands' net haul (each deckhand works a small net every sea day).
func resolve_owner_trip(trip: Dictionary) -> CatchResult:
	var s := sim()
	var rng := s.rng
	var ground: Dictionary = grounds_by_id.get(str(trip["ground_id"]), grounds[0])
	var res := CatchResult.new()
	res.location = str(trip["ground_id"])
	res.season = s.calendar.get_season()
	res.auto_fished = false
	for c in trip.get("sea_catches", []):
		res.catches.append((c as Dictionary).duplicate(true))
	res.lost_fish = int(trip.get("sea_lost", 0))
	res.line_snaps = int(trip.get("sea_snaps", 0))
	res.bait_used = int(trip.get("sea_bait", 0))

	var deckhands := int(trip.get("deckhands", 0))
	if deckhands > 0:
		var pool := _ground_pool(ground, res.season, false)
		var days := maxi(1, int(trip.get("total_sea_days", 1)))
		var per_hand := float(ground.get("base_yield", 5)) * NET_SHARE_PER_DAY
		var count := int(round(per_hand * days * deckhands * rng.randf_range(0.85, 1.15)))
		var acc := 0.62 + (float(trip.get("ice_budget", 1.0)) - 1.0) * 0.25
		for _i in range(count):
			var sp := _pick_species(pool, "", rng)
			res.add_catch(sp, clampf(acc + rng.randf_range(-0.10, 0.08), 0.35, 0.96), false, rng)
	return res


func _ground_pool(ground: Dictionary, season: String, include_hand_only: bool) -> Array[Dictionary]:
	var s := sim()
	var ground_id := str(ground.get("id", ""))
	var pool: Array[Dictionary] = []
	for band in ground.get("bands", ["shallow"]):
		for sp in s.species_db.filter(str(band), season, include_hand_only, ground_id):
			pool.append(sp)
	if pool.is_empty():
		pool = s.species_db.filter("", season, include_hand_only, ground_id)
	if pool.is_empty():
		pool = s.species_db.filter("shallow", "", include_hand_only)
	return pool


func _pick_species(pool: Array[Dictionary], target_id: String, rng: RandomNumberGenerator) -> Dictionary:
	var s := sim()
	if target_id != "" and rng.randf() < 0.55 and not s.species_db.get_by_id(target_id).is_empty():
		return s.species_db.get_by_id(target_id)
	return pool[rng.randi() % pool.size()]


func resolve_crew_trip(trip: Dictionary) -> CatchResult:
	var s := sim()
	var rng := s.rng
	var season := s.calendar.get_season()
	var crew_skill := float(trip.get("crew_skill", s.crew.crew_skill))
	var ground: Dictionary = grounds_by_id.get(str(trip["ground_id"]), grounds[0])
	var res := CatchResult.new()
	res.location = str(trip["ground_id"])
	res.season = season
	res.auto_fished = (str(trip["skipper"]) != "owner")

	var pool := _ground_pool(ground, season, not res.auto_fished)

	var base_yield := float(ground.get("base_yield", 5))
	var bait_mult := float(trip.get("bait_budget", 1.0))
	var skill_mult := 1.15 if str(trip["skipper"]) == "owner" else (0.75 + crew_skill * 0.45)
	var haul_count := maxi(2, int(round(base_yield * bait_mult * skill_mult * rng.randf_range(0.85, 1.15))))

	var ice_bonus := (float(trip.get("ice_budget", 1.0)) - 1.0) * 0.25
	var base_acc := (0.86 if str(trip["skipper"]) == "owner" else (0.58 + crew_skill * 0.22)) + ice_bonus

	var target_id := str(trip.get("target_species_id", ""))
	for _i in range(haul_count):
		var sp: Dictionary
		if target_id != "" and rng.randf() < 0.55 and not s.species_db.get_by_id(target_id).is_empty():
			sp = s.species_db.get_by_id(target_id)
		else:
			sp = pool[rng.randi() % pool.size()]
		res.bait_used += 1
		res.add_catch(sp, clampf(base_acc + rng.randf_range(-0.10, 0.08), 0.35, 0.96), not res.auto_fished, rng)

	return res


func to_dict() -> Dictionary:
	return {
		"boats": boats.duplicate(true),
		"active_trip": active_trip.duplicate(true),
		"trips_launched": trips_launched,
	}


func from_dict(data: Dictionary) -> void:
	var saved_boats := SimModule.copy_dict_array(data.get("boats", []))
	if not saved_boats.is_empty():
		boats = saved_boats
	active_trip = SimModule.copy_dict(data.get("active_trip", {}))
	if not active_trip.is_empty() and not active_trip.has("boat_id"):
		active_trip["boat_id"] = DEFAULT_BOAT_ID
	trips_launched = int(data.get("trips_launched", 0))

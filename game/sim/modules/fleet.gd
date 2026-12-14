class_name SimFleet
extends SimModule
## Fishing grounds, the boat, boat parts and the trip pipeline
## (provision/travel -> at sea -> landing). M10 adds the six part slots.

## Minimum deckhands per hull (PLAN.md v4 section 10.1).
const HULL_MIN_DECKHANDS := {"skiff": 0, "cutter": 1, "longliner": 2, "trawler": 3}
const PARTS_PATH := "res://data/parts.json"
const PART_SLOTS: Array[String] = ["engine", "hull", "sonar", "icebox", "winch", "lights"]
const DEFAULT_BOAT_ID := "boat_1"
const OWNER := "owner"
## Each deckhand on an owner trip nets this share of the ground's base yield per sea day.
const NET_SHARE_PER_DAY := 0.3
## A crew trip's fixed haul needs to cover days of wages, fuel and ice.
const CREW_HAUL_MULT: float = 1.5

var boats: Array[Dictionary] = [{"id": DEFAULT_BOAT_ID, "name": "Skiff", "hull": "skiff"}]
var grounds: Array[Dictionary] = []
var grounds_by_id: Dictionary = {}
var active_trip: Dictionary = {}
var trips_launched: int = 0
## Part slot -> tier (1..3).
var parts: Dictionary = {}
## Part slot -> Array[Dictionary] of tier entries.
var part_data: Dictionary = {}


func module_id() -> String:
	return "fleet"


func load_data() -> void:
	SimModule.load_json_list("res://data/grounds.json", "grounds", grounds, grounds_by_id)
	# M9 renamed deep_trench -> kelp_trench; keep old saves' active trips pointed
	# at the same water instead of falling back to the first ground.
	if not grounds_by_id.has("deep_trench") and grounds_by_id.has("kelp_trench"):
		grounds_by_id["deep_trench"] = grounds_by_id["kelp_trench"]
	load_parts()


func load_parts() -> void:
	part_data.clear()
	for slot in PART_SLOTS:
		part_data[slot] = []
		parts[slot] = 1
	if not FileAccess.file_exists(PARTS_PATH):
		push_error("SimFleet: missing %s" % PARTS_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PARTS_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("SimFleet: invalid JSON in %s" % PARTS_PATH)
		return
	var raw_slots: Variant = (parsed as Dictionary).get("slots", {})
	if typeof(raw_slots) != TYPE_DICTIONARY:
		return
	for slot in PART_SLOTS:
		var raw: Variant = (raw_slots as Dictionary).get(slot, [])
		if typeof(raw) != TYPE_ARRAY:
			continue
		var entries: Array[Dictionary] = []
		for item: Variant in raw:
			if typeof(item) == TYPE_DICTIONARY:
				entries.append((item as Dictionary).duplicate(true))
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("tier", 0)) < int(b.get("tier", 0)))
		part_data[slot] = entries


# --- Boat parts (PLAN §8.3) ---

func part_tier(slot: String) -> int:
	return int(parts.get(slot, 1))


func max_part_tier(slot: String) -> int:
	var entries: Array = part_data.get(slot, [])
	return entries.size()


func part_entry(slot: String, p_tier: int = -1) -> Dictionary:
	var entries: Array = part_data.get(slot, [])
	var want := p_tier if p_tier > 0 else part_tier(slot)
	for entry: Dictionary in entries:
		if int(entry.get("tier", 0)) == want:
			return entry
	return {}


func part_name(slot: String, p_tier: int = -1) -> String:
	return str(part_entry(slot, p_tier).get("name", slot.capitalize()))


func install_part(slot: String) -> Dictionary:
	if not part_data.has(slot):
		return {"ok": false, "reason": "Unknown boat part."}
	var next := part_tier(slot) + 1
	if next > max_part_tier(slot):
		return {"ok": false, "reason": "Already the best %s." % slot}
	var entry := part_entry(slot, next)
	var price := int(entry.get("cost", 0))
	var s := sim()
	if s == null or s.company.money < float(price):
		return {"ok": false, "reason": "Need $%d for the %s." % [price, str(entry.get("name", slot))]}
	s.company.add_money(-float(price))
	parts[slot] = next
	s.upgrades_changed.emit()
	return {"ok": true, "reason": "", "tier": next, "name": str(entry.get("name", slot))}


## Everything the crew trips and the hand-fishing scene read from the parts.
func part_stats() -> Dictionary:
	var engine := part_entry("engine")
	var hull := part_entry("hull")
	var sonar := part_entry("sonar")
	var icebox := part_entry("icebox")
	var winch := part_entry("winch")
	var lights := part_entry("lights")
	return {
		"engine_travel_days": int(engine.get("travel_days", 1)),
		"time_bonus": float(engine.get("time_bonus", 0.0)),
		"rocking": float(hull.get("rocking", 1.0)),
		"hold_bonus": float(hull.get("hold_bonus", 0.0)),
		"storm_safety": float(hull.get("storm_safety", 0.0)),
		"sonar_tier": int(sonar.get("detail", 1)),
		"haul_range": float(sonar.get("haul_range", 1.0)),
		"ice_box_tier": int(icebox.get("grade_tier", 0)),
		"live_well": bool(icebox.get("live_well", false)),
		"winch": bool(winch.get("deep_band", false)),
		"landing_bonus": float(winch.get("landing_bonus", 0.0)),
		"lights": bool(lights.get("night_trips", false)),
		"night_bonus": float(lights.get("night_bonus", 0.0)),
	}


## One readable line per part for the Plan Trip forecast. Pass the ground's
## effective bands to keep the winch line honest about deep water.
func part_lines(bands: Array = []) -> Array[String]:
	var lines: Array[String] = []
	var engine := part_entry("engine")
	var travel := int(engine.get("travel_days", 1))
	lines.append("Engine %s: %s travel, +%d s per hand-fishing day" % [
		str(engine.get("name", "Outboard")),
		"same-day" if travel <= 0 else "%d day" % travel,
		int(engine.get("time_bonus", 0.0)),
	])
	var hull := part_entry("hull")
	lines.append("Hull %s: rocking %d%%, hold +%d%%, storm safety +%d%%" % [
		str(hull.get("name", "Hull")),
		int(round((1.0 - float(hull.get("rocking", 1.0))) * 100.0)),
		int(round(float(hull.get("hold_bonus", 0.0)) * 100.0)),
		int(round(float(hull.get("storm_safety", 0.0)) * 100.0)),
	])
	var sonar := part_entry("sonar")
	lines.append("Sonar %s: detail tier %d, haul forecast %d%% tighter" % [
		str(sonar.get("name", "Sonar")),
		int(sonar.get("detail", 1)),
		int(round((1.0 - float(sonar.get("haul_range", 1.0))) * 100.0)),
	])
	var icebox := part_entry("icebox")
	lines.append("Ice box %s: hand grade +%d step%s" % [
		str(icebox.get("name", "Ice")),
		int(icebox.get("grade_tier", 0)),
		"" if int(icebox.get("grade_tier", 0)) == 1 else "s",
	])
	var winch := part_entry("winch")
	var winch_ready := bool(winch.get("deep_band", false))
	var has_deep := winch_ready and (bands.is_empty() or bands.has("deep"))
	var winch_text := "deep band" if has_deep else ("deep-ready, no deep water here" if winch_ready else "no deep band")
	lines.append("Winch %s: %s, heavy landing +%d%%" % [
		str(winch.get("name", "Winch")),
		winch_text,
		int(round(float(winch.get("landing_bonus", 0.0)) * 100.0)),
	])
	var lights := part_entry("lights")
	var night_bonus := float(lights.get("night_bonus", 0.0))
	lines.append("Lights %s: %s%s" % [
		str(lights.get("name", "Lights")),
		"night trips" if bool(lights.get("night_trips", false)) else "day trips only",
		", night haul +%d%%" % int(round(night_bonus * 100.0)) if night_bonus > 0.0 else "",
	])
	return lines


## The ground bands open to this boat: without a winch, deep water stays shut.
func _bands_for_ground(ground: Dictionary, p: Dictionary) -> Array:
	var bands: Array = (ground.get("bands", ["shallow"]) as Array).duplicate()
	if not bool(p.get("winch", false)):
		bands = bands.filter(func(b: Variant) -> bool: return str(b) != "deep")
	return bands


## Pre-sail numbers for the Plan Trip panel. `ok` can be false while the parts
## lines still show what the boat would do.
func trip_forecast(ground_id: String, skipper: String = "crew", crew_ids: Array = [], boat_id: String = DEFAULT_BOAT_ID, budgets: Dictionary = {}) -> Dictionary:
	var s := sim()
	var ground: Dictionary = grounds_by_id.get(ground_id, {})
	var p := part_stats()
	var ground_bands := _bands_for_ground(ground, p) if not ground.is_empty() else []
	var lines := part_lines(ground_bands)
	if ground.is_empty():
		return {"ok": false, "reason": "Unknown fishing ground.", "lines": lines}
	var skipper_id := skipper
	var deckhand_ids: Array = crew_ids.duplicate()
	if skipper == "crew" and s != null:
		var picked := auto_crew()
		skipper_id = str(picked["skipper_id"])
		deckhand_ids = picked["crew_ids"]
	var check := can_launch_trip(boat_id, skipper_id, deckhand_ids)
	var bands := ground_bands
	var fuel_mult := clampf(float(budgets.get("fuel", 1.0)), 0.7, 1.4)
	var ice_mult := clampf(float(budgets.get("ice", 1.0)), 0.7, 1.4)
	var bait_mult := clampf(float(budgets.get("bait", 1.0)), 0.7, 1.4)
	var total_cost := snappedf(float(ground.get("fuel_cost", 20)) * fuel_mult + 10.0 * ice_mult + 12.0 * bait_mult, 0.01)
	var is_owner := skipper_id == OWNER
	var skill := 1.0 if is_owner else (s.crew.trip_skill(skipper_id, deckhand_ids) if s != null and skipper_id != "" else 0.0)
	var skill_mult := 1.15 if is_owner else 0.75 + skill * 0.45
	var night := bool(p["lights"])
	var night_bonus := float(p["night_bonus"]) if night else 0.0
	var expected := maxi(2, int(round(float(ground.get("base_yield", 5)) * bait_mult * skill_mult * (1.0 + float(p["hold_bonus"]) * 0.5) * (1.0 + night_bonus))))
	var spread := 0.15 * float(p["haul_range"])
	var accuracy := (0.86 if is_owner else 0.58 + skill * 0.22) + float(p["ice_box_tier"]) * 0.04
	var storm := clampf(float(ground.get("storm_odds", 0.1)) * (1.0 - float(p["storm_safety"])), 0.0, 1.0)
	var reasons: Array = check.get("reasons", [])
	if bands.is_empty():
		reasons.append("Needs the winch to fish the deep.")
	return {
		"ok": bool(check.get("ok", false)) and not bands.is_empty(),
		"reason": str(reasons[0]) if not reasons.is_empty() else "",
		"reasons": reasons,
		"ground_id": ground_id,
		"ground_name": str(ground.get("name", ground_id)),
		"skipper": skipper_id,
		"bands": bands,
		"travel_days": int(p["engine_travel_days"]),
		"sea_days": int(ground.get("sea_days", 2)),
		"days": int(p["engine_travel_days"]) + int(ground.get("sea_days", 2)),
		"fuel_cost": snappedf(float(ground.get("fuel_cost", 20)) * fuel_mult, 0.01),
		"total_cost": total_cost,
		"expected_yield": expected,
		"expected_yield_min": maxi(1, int(round(float(expected) * (1.0 - spread)))),
		"expected_yield_max": int(round(float(expected) * (1.0 + spread))),
		"expected_grade": "B" if accuracy >= 0.65 else "C",
		"storm_odds": snappedf(storm, 0.01),
		"hand_grade_tier": int(p["ice_box_tier"]),
		"deep_band": bands.has("deep"),
		"night_trips": night,
		"night_bonus": night_bonus,
		"lines": lines,
	}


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

	var ground: Dictionary = grounds_by_id[ground_id]
	var p := part_stats()
	var bands := _bands_for_ground(ground, p)
	if bands.is_empty():
		return _blocked(["The %s is deep water: install the winch first." % str(ground.get("name", ground_id))])

	var skipper_id := skipper
	var deckhand_ids: Array = crew_ids.duplicate()
	if skipper == "crew":
		var picked := auto_crew()
		skipper_id = str(picked["skipper_id"])
		deckhand_ids = picked["crew_ids"]
	var check := can_launch_trip(boat_id, skipper_id, deckhand_ids)
	if not bool(check["ok"]):
		return _blocked(check["reasons"])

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

	var travel_days := int(p["engine_travel_days"])
	var sea_days := int(ground.get("sea_days", 2))
	var storm_odds := snappedf(clampf(float(ground.get("storm_odds", 0.1)) * (1.0 - float(p["storm_safety"])), 0.0, 1.0), 0.001)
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
		"phase": "provision" if travel_days > 0 else "at_sea",
		"days_remaining": travel_days if travel_days > 0 else sea_days,
		"travel_days": travel_days,
		"total_sea_days": sea_days,
		"bands": bands,
		"storm_odds": storm_odds,
		"storm_hit": false,
		"night": bool(p["lights"]),
		"morale_bonus": 0.0,
		"fuel_budget": fuel_mult,
		"ice_budget": ice_mult,
		"bait_budget": bait_mult,
		"parts": p,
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
		# Skipper's presence: the crew sails happier (PLAN §7.7) and the
		# deckhands' net haul reflects it in resolve_owner_trip().
		if deckhand_ids.size() > 0:
			active_trip["morale_bonus"] = 0.10
		s.crew.adjust_morale(sailing, 0.10)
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
		finished["storm_hit"] = _storm_roll(finished)
		var res := resolve_owner_trip(finished) if str(finished.get("skipper", "")) == OWNER else resolve_crew_trip(finished)
		var report := _build_trip_report(finished, res)
		s.ingest_catch_result(res, float(finished.get("total_cost", 0.0)))
		s.trip_report.emit(report)
		s.trip_updated.emit({})


## A storm roll on its own RNG so the shared game RNG sequence is unchanged.
## The seed mixes the run seed, trip id and day; forecast odds already include
## the hull's storm safety.
func _storm_roll(trip: Dictionary) -> bool:
	var s := sim()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(s.rng.seed) + int(trip.get("id", 0)) * 7919 + s.calendar.total_days * 104729
	return rng.randf() < float(trip.get("storm_odds", 0.0))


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
		"bands": (active_trip.get("bands", ground.get("bands", ["shallow"])) as Array).duplicate(),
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
	var p := _trip_parts(trip)
	var pool := _ground_pool(ground, res.season, false, trip.get("bands", []))
	var days := maxi(1, int(trip.get("total_sea_days", 1)))
	var per_day := float(ground.get("base_yield", 5)) * float(trip.get("bait_budget", 1.0)) * 1.15 / float(days)
	var count := maxi(1, int(round(per_day * (1.0 + float(p["hold_bonus"]) * 0.5) * rng.randf_range(0.85, 1.15))))
	var acc := 0.80 + (float(trip.get("ice_budget", 1.0)) - 1.0) * 0.25 + float(p["ice_box_tier"]) * 0.04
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

	var p := _trip_parts(trip)
	var storm_hit := bool(trip.get("storm_hit", false))
	var storm_safety := float(p["storm_safety"])
	var storm_haul := 1.0 - (0.30 * (1.0 - storm_safety) if storm_hit else 0.0)
	var storm_acc := (-0.12 * (1.0 - storm_safety)) if storm_hit else 0.0
	var morale := float(trip.get("morale_bonus", 0.0))
	var deckhands := int(trip.get("deckhands", 0))
	if deckhands > 0:
		var pool := _ground_pool(ground, res.season, false, trip.get("bands", []))
		var days := maxi(1, int(trip.get("total_sea_days", 1)))
		var per_hand := float(ground.get("base_yield", 5)) * NET_SHARE_PER_DAY
		var count := int(round(per_hand * days * deckhands * (1.0 + float(p["hold_bonus"]) * 0.5) * (1.0 + morale) * storm_haul * rng.randf_range(0.85, 1.15)))
		var acc := 0.62 + (float(trip.get("ice_budget", 1.0)) - 1.0) * 0.25 + float(p["ice_box_tier"]) * 0.04 + storm_acc
		for _i in range(count):
			var sp := _pick_species(pool, "", rng)
			res.add_catch(sp, clampf(acc + rng.randf_range(-0.10, 0.08), 0.35, 0.96), false, rng)
	return res


func _ground_pool(ground: Dictionary, season: String, include_hand_only: bool, bands_override: Array = []) -> Array[Dictionary]:
	var s := sim()
	var ground_id := str(ground.get("id", ""))
	var bands: Array = bands_override if not bands_override.is_empty() else ground.get("bands", ["shallow"])
	var pool: Array[Dictionary] = []
	for band in bands:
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

	var pool := _ground_pool(ground, season, not res.auto_fished, trip.get("bands", []))

	var p := _trip_parts(trip)
	var base_yield := float(ground.get("base_yield", 5))
	var bait_mult := float(trip.get("bait_budget", 1.0))
	var skill_mult := 1.15 if str(trip["skipper"]) == "owner" else (0.75 + crew_skill * 0.45)
	var hold_mult := 1.0 + float(p["hold_bonus"]) * 0.5
	var night := bool(trip.get("night", bool(p["lights"])))
	var night_mult := 1.0 + (float(p["night_bonus"]) if night else 0.0)
	var storm_hit := bool(trip.get("storm_hit", false))
	var storm_safety := float(p["storm_safety"])
	var storm_haul := 1.0 - (0.30 * (1.0 - storm_safety) if storm_hit else 0.0)
	var storm_acc := (-0.12 * (1.0 - storm_safety)) if storm_hit else 0.0
	var haul_count := maxi(2, int(round(base_yield * bait_mult * skill_mult * hold_mult * night_mult * storm_haul * CREW_HAUL_MULT * rng.randf_range(0.85, 1.15))))

	var ice_bonus := (float(trip.get("ice_budget", 1.0)) - 1.0) * 0.25 + float(p["ice_box_tier"]) * 0.04
	var base_acc := (0.86 if str(trip["skipper"]) == "owner" else (0.58 + crew_skill * 0.22)) + ice_bonus + storm_acc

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


func _trip_parts(trip: Dictionary) -> Dictionary:
	var raw: Variant = trip.get("parts", {})
	if typeof(raw) == TYPE_DICTIONARY and not (raw as Dictionary).is_empty():
		return raw as Dictionary
	return part_stats()


## The landing summary for the HUD: what came home, who sailed, and why the
## hand-caught tag matters (PLAN §7.6–7.7).
func _build_trip_report(trip: Dictionary, result: CatchResult) -> Dictionary:
	var hand := 0
	var alive := 0
	var weight := 0.0
	for c in result.catches:
		weight += float(c.get("weight_kg", 0.0))
		if bool(c.get("hand_caught", false)):
			hand += 1
		if bool(c.get("alive", false)):
			alive += 1
	var s := sim()
	var lines: Array[String] = []
	lines.append("Landed %d fish (%.1f kg) from %s." % [result.catches.size(), weight, str(trip.get("ground_name", trip.get("ground_id", "the sea")))])
	if str(trip.get("skipper", "")) == OWNER and not (trip.get("crew_ids", []) as Array).is_empty():
		lines.append("Skipper's presence: crew morale +10%")
	if bool(trip.get("storm_hit", false)):
		lines.append("Storm hit: the haul is cut and the crew is soaked.")
	if hand > 0:
		# Only advertise a premium buyer this company can actually sell to,
		# and keep it to one clear line.
		var best_buyer: Dictionary = {}
		var best_premium := 0.0
		for buyer in s.market.buyers:
			var premium := float(buyer.get("hand_caught_premium", 0.0))
			if premium <= best_premium:
				continue
			if float(buyer.get("min_reputation", 0.0)) > s.company.reputation:
				continue
			best_buyer = buyer
			best_premium = premium
		if not best_buyer.is_empty():
			lines.append("Hand-caught premium: %s +%d%%" % [str(best_buyer.get("name", best_buyer.get("id", ""))), int(round(best_premium * 100.0))])
	return {
		"trip_id": int(trip.get("id", 0)),
		"ground_id": str(trip.get("ground_id", "")),
		"ground_name": str(trip.get("ground_name", "")),
		"skipper": str(trip.get("skipper", "")),
		"days": int(trip.get("travel_days", 0)) + int(trip.get("total_sea_days", 0)),
		"fish": result.catches.size(),
		"weight_kg": snappedf(weight, 0.01),
		"hand_caught": hand,
		"alive": alive,
		"storm_odds": float(trip.get("storm_odds", 0.0)),
		"storm_hit": bool(trip.get("storm_hit", false)),
		"lost": result.lost_fish,
		"snaps": result.line_snaps,
		"lines": lines,
	}


func to_dict() -> Dictionary:
	return {
		"boats": boats.duplicate(true),
		"active_trip": active_trip.duplicate(true),
		"trips_launched": trips_launched,
		"parts": parts.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	var saved_boats := SimModule.copy_dict_array(data.get("boats", []))
	if not saved_boats.is_empty():
		boats = saved_boats
	active_trip = SimModule.copy_dict(data.get("active_trip", {}))
	if not active_trip.is_empty() and not active_trip.has("boat_id"):
		active_trip["boat_id"] = DEFAULT_BOAT_ID
	trips_launched = int(data.get("trips_launched", 0))
	var saved_parts: Variant = data.get("parts", {})
	parts.clear()
	for slot in PART_SLOTS:
		var t := 1
		if typeof(saved_parts) == TYPE_DICTIONARY:
			t = int((saved_parts as Dictionary).get(slot, 1))
		parts[slot] = clampi(t, 1, maxi(1, max_part_tier(slot)))

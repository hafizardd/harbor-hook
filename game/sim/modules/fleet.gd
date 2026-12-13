class_name SimFleet
extends SimModule
## Fishing grounds, the boat and its trip pipeline (provision -> at sea -> landing).
## v4 (M12) adds several boats, hulls and parts here.

var grounds: Array[Dictionary] = []
var grounds_by_id: Dictionary = {}
var active_trip: Dictionary = {}
var trips_launched: int = 0


func module_id() -> String:
	return "fleet"


func load_data() -> void:
	SimModule.load_json_list("res://data/grounds.json", "grounds", grounds, grounds_by_id)


func is_ground_unlocked(ground_id: String) -> bool:
	var g: Dictionary = grounds_by_id.get(ground_id, {})
	if g.is_empty():
		return false
	return sim().company.know_how >= int(g.get("unlock_know_how", 0))


func plan_trip(ground_id: String, target_species_id: String = "", skipper: String = "crew", budgets: Dictionary = {}) -> Dictionary:
	var s := sim()
	if not active_trip.is_empty():
		return {"ok": false, "reason": "A trip is already active."}
	if not grounds_by_id.has(ground_id):
		return {"ok": false, "reason": "Unknown fishing ground."}
	if not is_ground_unlocked(ground_id):
		return {"ok": false, "reason": "Ground locked (need more know-how)."}

	var ground: Dictionary = grounds_by_id[ground_id]
	var fuel_mult := clampf(float(budgets.get("fuel", 1.0)), 0.7, 1.4)
	var ice_mult := clampf(float(budgets.get("ice", 1.0)), 0.7, 1.4)
	var bait_mult := clampf(float(budgets.get("bait", 1.0)), 0.7, 1.4)

	var fuel_cost := float(ground.get("fuel_cost", 20)) * fuel_mult
	var ice_cost := 10.0 * ice_mult
	var bait_cost := 12.0 * bait_mult
	var total_cost := snappedf(fuel_cost + ice_cost + bait_cost, 0.01)

	if s.company.money < total_cost:
		return {"ok": false, "reason": "Not enough funds ($%.2f needed)." % total_cost}

	s.company.add_money(-total_cost)
	active_trip = {
		"id": s.next_id(),
		"ground_id": ground_id,
		"ground_name": str(ground.get("name", ground_id)),
		"target_species_id": target_species_id,
		"skipper": skipper,
		"phase": "provision",
		"days_remaining": 1,
		"total_sea_days": int(ground.get("sea_days", 2)),
		"fuel_budget": fuel_mult,
		"ice_budget": ice_mult,
		"bait_budget": bait_mult,
		"total_cost": total_cost,
	}
	trips_launched += 1
	s.trip_updated.emit(active_trip)
	return {"ok": true, "trip": active_trip}


func tick_day() -> void:
	if active_trip.is_empty():
		return
	var s := sim()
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
		var res := resolve_crew_trip(finished)
		s.inventory.ingest_catch_result(res, float(finished.get("total_cost", 0.0)))
		s.trip_updated.emit({})


func resolve_crew_trip(trip: Dictionary) -> CatchResult:
	var s := sim()
	var rng := s.rng
	var season := s.calendar.get_season()
	var crew_skill := s.crew.crew_skill
	var ground: Dictionary = grounds_by_id.get(str(trip["ground_id"]), grounds[0])
	var res := CatchResult.new()
	res.location = str(trip["ground_id"])
	res.season = season
	res.auto_fished = (str(trip["skipper"]) != "owner")

	var pool: Array[Dictionary] = []
	for band in ground.get("bands", ["shallow"]):
		for sp in s.species_db.filter(str(band), season, not res.auto_fished):
			pool.append(sp)
	if pool.is_empty():
		pool = s.species_db.filter("shallow", "", not res.auto_fished)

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
		"active_trip": active_trip.duplicate(true),
		"trips_launched": trips_launched,
	}


func from_dict(data: Dictionary) -> void:
	active_trip = SimModule.copy_dict(data.get("active_trip", {}))
	trips_launched = int(data.get("trips_launched", 0))

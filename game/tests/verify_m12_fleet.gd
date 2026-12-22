extends SceneTree
## Headless M12 Fleet checks (#61, #62, #64):
## Hull classes, berths per tier, buying new & used boats, condition wear & repair,
## 3 concurrent trips sailing in parallel (the M12 gate!), save migration from
## single active_trip to trips[], and standing orders running 5 trips unattended.

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_check_hulls_and_berths()
	_check_three_concurrent_trips_gate()
	_check_condition_and_repair()
	_check_used_listings()
	_check_save_migration()
	_check_standing_orders_five_trips()
	_finish()


func _check_hulls_and_berths() -> void:
	var sim := HarborSim.new(1211)
	sim.unlocks.open_all()
	_assert(sim.fleet.get_hulls().size() == 4, "boats.json defines 4 hull classes")
	_assert(sim.fleet.get_max_berths() == 1, "Tier 1 Pier Shack has 1 berth")
	sim.company.money = 10000.0
	var blocked := sim.fleet.buy_boat("cutter")
	_assert(not bool(blocked["ok"]), "cannot buy 2nd boat when Tier 1 berth is full")

	sim.debug_set_tier(2)
	_assert(sim.fleet.get_max_berths() == 2, "Tier 2 Dock opens 2 berths")
	var buy2 := sim.fleet.buy_boat("cutter", "Fjord Runner")
	_assert(bool(buy2["ok"]), "buying cutter succeeds at Tier 2")
	_assert(sim.fleet.boats.size() == 2, "fleet now holds 2 boats")

	sim.debug_set_tier(3)
	_assert(sim.fleet.get_max_berths() == 3, "Tier 3 Harbor opens 3 berths")
	var buy3 := sim.fleet.buy_boat("skiff", "East Gull")
	_assert(bool(buy3["ok"]), "buying 3rd boat succeeds at Tier 3")
	_assert(sim.fleet.boats.size() == 3, "fleet now holds 3 boats")


func _check_three_concurrent_trips_gate() -> void:
	var sim := HarborSim.new(1212)
	sim.unlocks.open_all()
	sim.company.money = 10000.0
	sim.debug_set_tier(3)
	var b2 := str((sim.fleet.buy_boat("skiff", "Sea Wren")["boat"] as Dictionary)["id"])
	var b3 := str((sim.fleet.buy_boat("cutter", "Nord Star")["boat"] as Dictionary)["id"])

	# Hire 2 skippers + 1 deckhand (owner skippers boat 1, Mira boat 2, Nadia + Tomas boat 3).
	sim.hire_staff("mira_solis")
	sim.hire_staff("nadia_voss")
	sim.hire_staff("tomas_reed")

	var t1 := sim.plan_trip("harbor_shallows", "", SimFleet.OWNER, {}, [], SimFleet.DEFAULT_BOAT_ID)
	var t2 := sim.plan_trip("outer_shelf", "", "mira_solis", {}, [], b2)
	var t3 := sim.plan_trip("harbor_shallows", "", "nadia_voss", {}, ["tomas_reed"], b3)
	_assert(bool(t1["ok"]), "boat 1 (owner) sails: %s" % str(t1.get("reason", "")))
	_assert(bool(t2["ok"]), "boat 2 (Mira) sails: %s" % str(t2.get("reason", "")))
	_assert(bool(t3["ok"]), "boat 3 (Nadia + Tomas) sails: %s" % str(t3.get("reason", "")))
	_assert(sim.fleet.get_trips_count() == 3, "3 trips run in parallel!")

	# Rule cannot be bypassed: busy skipper cannot sail another trip; busy boat cannot double-launch.
	var double_crew := sim.plan_trip("harbor_shallows", "", "mira_solis", {}, [], b3)
	_assert(not bool(double_crew["ok"]), "busy skipper refused on another boat")
	var double_boat := sim.plan_trip("harbor_shallows", "", SimFleet.OWNER, {}, [], b2)
	_assert(not bool(double_boat["ok"]), "boat already at sea refused second trip")

	# Advance days until all 3 land.
	var reports: Array[String] = []
	sim.trip_report.connect(func(r: Dictionary) -> void: reports.append(str(r.get("boat_id", ""))))
	for _d in range(8):
		sim.tick_day()
	_assert(sim.fleet.get_trips_count() == 0, "all 3 concurrent trips complete cleanly")
	_assert(reports.size() == 3, "all 3 trips emitted their trip report (got %d)" % reports.size())
	_assert(not sim.crew.is_busy("mira_solis") and not sim.crew.is_busy("nadia_voss") and not sim.crew.is_busy("tomas_reed"),
		"all sailing crew freed after landing")
	_assert(int(sim.crew.get_member("mira_solis")["xp"]) > 0, "crew earned XP from concurrent voyage")


func _check_condition_and_repair() -> void:
	var sim := HarborSim.new(1213)
	sim.unlocks.open_all()
	sim.company.money = 1000.0
	sim.hire_staff("mira_solis")
	var start_cond := float(sim.fleet.boats[0]["condition"])
	sim.plan_trip("harbor_shallows", "", "mira_solis", {}, [], SimFleet.DEFAULT_BOAT_ID)
	for _d in range(5):
		sim.tick_day()
	var after_cond := float(sim.fleet.boats[0]["condition"])
	_assert(after_cond < start_cond, "trip wears boat condition (%.1f -> %.1f)" % [start_cond, after_cond])
	var cost := sim.fleet.get_repair_cost(SimFleet.DEFAULT_BOAT_ID)
	_assert(cost > 0.0, "worn boat has positive repair cost")
	var rep := sim.fleet.repair_boat(SimFleet.DEFAULT_BOAT_ID)
	_assert(bool(rep["ok"]) and float(sim.fleet.boats[0]["condition"]) == 100.0, "repair restores condition to 100%")


func _check_used_listings() -> void:
	var sim := HarborSim.new(1214)
	sim.unlocks.open_all()
	sim.company.money = 5000.0
	sim.debug_set_tier(2)
	_assert(not sim.fleet.used_listings.is_empty(), "weekly second-hand listings exist")
	var listing: Dictionary = sim.fleet.used_listings[0]
	var lid := str(listing["id"])
	var buy := sim.fleet.buy_used_boat(lid)
	_assert(bool(buy["ok"]), "can buy second-hand boat when berth is free")
	_assert(float((buy["boat"] as Dictionary)["condition"]) < 90.0, "second-hand boat starts with worn condition")


func _check_save_migration() -> void:
	var sim := HarborSim.new(1215)
	sim.unlocks.open_all()
	sim.company.money = 1000.0
	sim.hire_staff("mira_solis")
	sim.plan_trip("harbor_shallows", "", "mira_solis", {}, [], SimFleet.DEFAULT_BOAT_ID)
	var data := sim.to_dict()
	# Simulate legacy v2 save that only had active_trip and no trips[].
	var fleet_d: Dictionary = (data["modules"] as Dictionary)["fleet"]
	fleet_d.erase("trips")
	var loaded := HarborSim.new(1215)
	loaded.unlocks.open_all()
	_assert(loaded.from_dict(data), "legacy active_trip save loads")
	_assert(loaded.fleet.get_trips_count() == 1, "legacy active_trip migrated into trips[]")


func _check_standing_orders_five_trips() -> void:
	var sim := HarborSim.new(1216)
	sim.unlocks.open_all()
	sim.company.money = 3000.0
	sim.hire_staff("mira_solis")
	sim.hire_staff("freja_holm") # Cook keeps crew rested across 5 runs
	sim.crew.assign_to_room("freja_holm", "crew_mess")
	var set_r := sim.fleet.set_standing_order(SimFleet.DEFAULT_BOAT_ID, {
		"enabled": true,
		"ground_id": "harbor_shallows",
		"skipper_id": "mira_solis",
		"sell_rule": "best_buyer",
		"fatigue_limit": 95.0,
		"condition_limit": 10.0,
	})
	_assert(bool(set_r["ok"]), "standing order enabled")
	var completed := [0]
	sim.trip_report.connect(func(_r: Dictionary) -> void: completed[0] = int(completed[0]) + 1)
	# Tick up to 35 days (each harbor shallows trip is ~3 days).
	for _d in range(35):
		sim.tick_day()
		if int(completed[0]) >= 5:
			break
	_assert(int(completed[0]) >= 5, "standing order ran at least 5 trips unattended (got %d)" % int(completed[0]))
	var order := sim.fleet.get_standing_order(SimFleet.DEFAULT_BOAT_ID)
	_assert(int(order.get("trips_completed", 0)) >= 5, "standing order counter tracked 5 trips")


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M12_FLEET_OK (%d checks)" % _checks)
		root.get_node("App").call("quit", 0)
	else:
		print("M12_FLEET_FAILED (%d/%d):" % [_failures.size(), _checks])
		for f in _failures:
			print("  - " + f)
		root.get_node("App").call("quit", 1)

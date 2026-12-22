extends SceneTree
## Headless M12 Crew 2.0 checks (#54-#60, #65):
## Levels/XP/fatigue/morale/wages, role perks at 3/6/9 wired into formulas,
## traits & pair effects, mechanic & cook roles, single-place assignments,
## weekly hiring board & Boat Club trainees, Training Shed, and crew events.

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_check_levels_xp_wages()
	_check_role_perks_and_formulas()
	_check_traits_and_pairs()
	_check_mechanic_and_cook()
	_check_assignments()
	_check_hiring_board_and_boat_club()
	_check_training_shed()
	_check_crew_events()
	_check_save_roundtrip()
	_finish()


func _check_levels_xp_wages() -> void:
	var sim := HarborSim.new(1201)
	sim.unlocks.open_all()
	sim.company.money = 2000.0
	_assert(bool(sim.hire_staff("mira_solis")["ok"]), "hire Mira")
	var m := sim.crew.get_member("mira_solis")
	_assert(int(m["level"]) == 1 and int(m["xp"]) == 0, "new hire starts at Lv.1, 0 XP")
	var base_wage := float(m["daily_wage"])
	var base_skill := float(m["skill"])
	var leveled := sim.crew.grant_xp(["mira_solis"], 260, "test")
	_assert(not leveled.is_empty(), "granting 260 XP levels Mira up")
	m = sim.crew.get_member("mira_solis")
	_assert(int(m["level"]) == 3, "260 XP reaches Lv.3 (got %d)" % int(m["level"]))
	_assert(float(m["daily_wage"]) > base_wage, "wage scales up with level")
	_assert(float(m["skill"]) > base_skill, "skill scales up with level")
	_assert(sim.crew.get_pending_perks_for("mira_solis").has(3), "Lv.3 queues perk choice")

	# Fatigue accumulates at sea and recovers ashore / faster while resting.
	m["fatigue"] = 50.0
	sim.crew.assign_to_rest("mira_solis")
	sim.crew.tick_day()
	_assert(float(sim.crew.get_member("mira_solis")["fatigue"]) < 30.0, "resting recovers fatigue faster")


func _check_role_perks_and_formulas() -> void:
	var sim := HarborSim.new(1202)
	sim.unlocks.open_all()
	sim.company.money = 5000.0
	for sid in ["mira_solis", "tomas_reed", "bram_keller", "lin_chen", "henrik_dahl", "freja_holm"]:
		_assert(bool(sim.hire_staff(sid)["ok"]), "hire %s" % sid)

	# Verify every role has 2 choices at levels 3, 6, 9.
	for role in SimCrew.ROLES:
		for lv in [3, 6, 9]:
			var raw: Array = (sim.crew.perk_table.get(role, {}) as Dictionary).get(str(lv), [])
			_assert(raw.size() == 2, "role %s Lv.%d has 2 perk choices" % [role, lv])

	# Skipper perks: Weather Eye & Fast Hauls.
	sim.crew.grant_xp(["mira_solis"], 2000, "test")
	var base_fc := sim.fleet.trip_forecast("outer_shelf", "mira_solis", ["tomas_reed"], SimFleet.DEFAULT_BOAT_ID)
	_assert(bool(sim.crew.choose_perk("mira_solis", 3, "weather_eye")["ok"]), "choose Weather Eye")
	_assert(bool(sim.crew.choose_perk("mira_solis", 6, "fast_hauls")["ok"]), "choose Fast Hauls")
	var perk_fc := sim.fleet.trip_forecast("outer_shelf", "mira_solis", ["tomas_reed"], SimFleet.DEFAULT_BOAT_ID)
	_assert(float(perk_fc["storm_odds"]) < float(base_fc["storm_odds"]), "Weather Eye lowers storm odds")
	_assert(int(perk_fc["sea_days"]) == int(base_fc["sea_days"]) - 1, "Fast Hauls cuts sea days by 1")

	# Deckhand Lv.9 Second Skipper allows skippering a Skiff.
	sim.crew.grant_xp(["tomas_reed"], 2000, "test")
	_assert(not sim.crew.can_skipper_hull("tomas_reed", "skiff"), "deckhand cannot skipper before perk")
	_assert(bool(sim.crew.choose_perk("tomas_reed", 9, "second_skipper")["ok"]), "choose Second Skipper")
	_assert(sim.crew.can_skipper_hull("tomas_reed", "skiff"), "Second Skipper can skipper a Skiff")
	_assert(not sim.crew.can_skipper_hull("tomas_reed", "cutter"), "Second Skipper cannot skipper a Cutter")

	# Clerk Ledger cuts wages and Haggler raises sale price.
	var wages_before := sim.get_daily_wages()
	sim.crew.grant_xp(["lin_chen"], 260, "test")
	_assert(bool(sim.crew.choose_perk("lin_chen", 3, "ledger")["ok"]), "choose Ledger")
	_assert(sim.get_daily_wages() < wages_before, "Ledger lowers daily wages")
	sim.crew.grant_xp(["lin_chen"], 2000, "test")
	var res := CatchResult.new()
	res.add_catch(sim.species_db.get_by_id("cod"), 0.9, false, sim.rng)
	var crates := sim.ingest_catch_result(res)
	var q_before := sim.quote_sale(int(crates[0]["id"]), "wholesaler", false)
	_assert(bool(sim.crew.choose_perk("lin_chen", 3, "haggler")["ok"]), "switch to Haggler for test")
	var q_after := sim.quote_sale(int(crates[0]["id"]), "wholesaler", false)
	_assert(float(q_after["net"]) > float(q_before["net"]), "Haggler increases sale price")

	# Processor Oak Smoke boosts smoked value.
	sim.crew.grant_xp(["bram_keller"], 260, "test")
	sim.inventory.smoked_stock.append({
		"id": sim.next_id(), "species_id": "cod", "species_name": "Cod",
		"qty": 2, "weight_kg": 4.0, "grade": "A", "base_price": 18,
		"hand_caught": false, "alive": false, "cost_basis": 10.0,
	})
	var sm_id := int(sim.inventory.smoked_stock[0]["id"])
	var sq1 := sim.quote_sale(sm_id, "wholesaler", true)
	_assert(bool(sim.crew.choose_perk("bram_keller", 3, "oak_smoke")["ok"]), "choose Oak Smoke")
	var sq2 := sim.quote_sale(sm_id, "wholesaler", true)
	_assert(float(sq2["net"]) > float(sq1["net"]), "Oak Smoke boosts smoked stock price")


func _check_traits_and_pairs() -> void:
	var sim := HarborSim.new(1203)
	sim.unlocks.open_all()
	_assert(sim.crew.traits_list.size() >= 16, "traits.json defines at least 16 traits")
	sim.company.money = 1000.0
	sim.hire_staff("tomas_reed") # early_riser
	sim.hire_staff("owen_hale") # night_watch
	var pair := sim.crew.evaluate_pair_effects(["tomas_reed", "owen_hale"])
	_assert(float(pair["pair_morale"]) < 0.0, "Early Riser + Night Owl produces conflict morale penalty")
	var effects: Array = pair["effects"]
	_assert(not effects.is_empty() and str((effects[0] as Dictionary)["kind"]) == "conflict", "pair conflict reported with kind conflict")

	# Only 1 trait visible before trip; all revealed after trip.
	_assert(sim.crew.get_visible_traits(sim.crew.get_member("tomas_reed")).size() == 1, "only 1 trait visible after hire")
	var rev := sim.crew.reveal_all_traits(["tomas_reed"])
	_assert(not rev.is_empty(), "reveal_all_traits reveals hidden trait")
	_assert(sim.crew.get_visible_traits(sim.crew.get_member("tomas_reed")).size() == 2, "all traits visible after reveal")


func _check_mechanic_and_cook() -> void:
	var sim := HarborSim.new(1204)
	sim.unlocks.open_all()
	sim.company.money = 2000.0
	sim.fleet.boats[0]["condition"] = 50.0
	var repair_no_mech := sim.fleet.get_repair_cost(SimFleet.DEFAULT_BOAT_ID)
	_assert(bool(sim.hire_staff("henrik_dahl")["ok"]), "hire Mechanic Henrik Dahl")
	var repair_with_mech := sim.fleet.get_repair_cost(SimFleet.DEFAULT_BOAT_ID)
	_assert(repair_with_mech < repair_no_mech, "Mechanic lowers boat repair cost")
	_assert(bool(sim.crew.assign_to_room("henrik_dahl", "boat_shed")["ok"]), "assign Mechanic to Boat Shed")
	var repair_in_shed := sim.fleet.get_repair_cost(SimFleet.DEFAULT_BOAT_ID)
	_assert(repair_in_shed < repair_with_mech, "Mechanic stationed in Boat Shed boosts discount")

	_assert(bool(sim.hire_staff("freja_holm")["ok"]), "hire Cook Freja Holm")
	_assert(bool(sim.crew.assign_to_room("freja_holm", "crew_mess")["ok"]), "assign Cook to Crew Mess")
	var cook_fx := sim.crew.cook_effects()
	_assert(bool(cook_fx["has_cook"]) and float(cook_fx["fatigue_recovery_mult"]) >= 0.35, "Cook at Crew Mess boosts recovery")


func _check_assignments() -> void:
	var sim := HarborSim.new(1205)
	sim.unlocks.open_all()
	sim.company.money = 2000.0
	sim.hire_staff("mira_solis")
	_assert(bool(sim.crew.assign_to_room("mira_solis", "office")["ok"]), "assign Mira to Office")
	var blocked := sim.can_launch_trip(SimFleet.DEFAULT_BOAT_ID, "mira_solis", [])
	_assert(not bool(blocked["ok"]), "room-assigned skipper cannot sail simultaneously")
	_assert(bool(sim.crew.clear_assignment("mira_solis")["ok"]), "clear Mira assignment")
	var sail := sim.plan_trip("harbor_shallows", "", "mira_solis", {}, [], SimFleet.DEFAULT_BOAT_ID)
	_assert(bool(sail["ok"]), "free Mira can sail")
	var conflict := sim.crew.assign_to_room("mira_solis", "smoker")
	_assert(not bool(conflict["ok"]), "cannot assign crew to room while at sea")


func _check_hiring_board_and_boat_club() -> void:
	var sim := HarborSim.new(1206)
	sim.unlocks.open_all()
	var board0 := sim.crew.get_hiring_board()
	_assert(board0.size() >= 3 and board0.size() <= 5, "weekly board generates 3-5 candidates (got %d)" % board0.size())
	var first_id := str(board0[0]["id"])
	sim.company.money = 1000.0
	_assert(bool(sim.hire_staff(first_id)["ok"]), "can hire candidate from weekly board")

	# Advance 7 days to trigger refresh.
	for _i in range(7):
		sim.crew.tick_day()
	_assert(sim.crew.hiring_week > 0, "hiring board refreshes after 7 days")

	# Boat Club open adds trainee deckhands.
	sim.town.set_project_open("boat_club", true)
	sim.crew.refresh_hiring_pool(sim.crew.hiring_week + 1)
	var trainees := 0
	for c in sim.crew.get_hiring_board():
		if bool(c.get("is_trainee", false)):
			trainees += 1
	_assert(trainees >= 1, "Boat Club adds affordable trainee deckhands")


func _check_training_shed() -> void:
	var sim := HarborSim.new(1207)
	sim.unlocks.open_all()
	sim.company.money = 3000.0
	sim.hire_staff("tomas_reed")
	var no_shed := sim.crew.start_training("tomas_reed", "drill")
	_assert(not bool(no_shed["ok"]), "cannot train without Training Shed built")
	sim.debug_set_tier(2)
	_assert(bool(sim.build_on_plot("e", "training_shed")["ok"]), "build Training Shed on plot E")
	var start := sim.crew.start_training("tomas_reed", "drill")
	_assert(bool(start["ok"]), "start Quick Drill training")
	_assert(sim.crew.is_training("tomas_reed"), "crew marked as training")
	_assert(sim.crew.is_busy("tomas_reed"), "training crew unavailable to sail")
	sim.crew.tick_day()
	_assert(sim.crew.is_training("tomas_reed"), "still training after 1 of 2 days")
	sim.crew.tick_day()
	_assert(not sim.crew.is_training("tomas_reed"), "finished training after 2 days")
	_assert(int(sim.crew.get_member("tomas_reed")["xp"]) >= 80, "trained crew received XP")


func _check_crew_events() -> void:
	var sim := HarborSim.new(1208)
	sim.unlocks.open_all()
	var crew_events := 0
	for ev in sim.events.events_pool:
		if str(ev.get("category", "")) == "crew":
			crew_events += 1
	_assert(crew_events >= 6, "at least 6 crew events in events.json (got %d)" % crew_events)
	sim.company.money = 500.0
	sim.hire_staff("tomas_reed")
	sim.crew.get_member("tomas_reed")["morale"] = 0.50
	sim.trigger_event("crew_raise_request")
	var r := sim.resolve_event(0)
	_assert(bool(r["ok"]), "crew event resolves cleanly")
	_assert(float(sim.crew.get_member("tomas_reed")["morale"]) > 0.50, "crew event morale choice lifts morale")


func _check_save_roundtrip() -> void:
	var sim := HarborSim.new(1209)
	sim.unlocks.open_all()
	sim.company.money = 3000.0
	sim.hire_staff("mira_solis")
	sim.crew.grant_xp(["mira_solis"], 260, "test")
	sim.crew.choose_perk("mira_solis", 3, "weather_eye")
	sim.crew.assign_to_rest("mira_solis")
	var data := sim.to_dict()
	var sim2 := HarborSim.new(9999)
	sim2.unlocks.open_all()
	_assert(sim2.from_dict(data), "save roundtrip loads")
	var m2 := sim2.crew.get_member("mira_solis")
	_assert(int(m2["level"]) == 3 and sim2.crew.has_perk("mira_solis", "weather_eye"), "level and perk survive save")
	_assert(sim2.crew.is_resting("mira_solis"), "assignment survives save")
	_assert(sim2.crew.hiring_pool.size() == sim.crew.hiring_pool.size(), "weekly hiring pool survives save")


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M12_CREW_OK (%d checks)" % _checks)
		root.get_node("App").call("quit", 0)
	else:
		print("M12_CREW_FAILED (%d/%d):" % [_failures.size(), _checks])
		for f in _failures:
			print("  - " + f)
		root.get_node("App").call("quit", 1)

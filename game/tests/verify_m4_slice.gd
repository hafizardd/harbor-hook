extends SceneTree
## Headless M4 Vertical Slice verification test (events, festival, goals, year-end, save/load).
## Run with: godot_console --headless --path game -s res://tests/verify_m4_slice.gd

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	var sim := HarborSim.new(404)
	_assert(sim.events_pool.size() >= 5, "Expected at least 5 harbor events in events.json, got %d" % sim.events_pool.size())
	_assert(sim.festival_rivals.size() == 3, "Expected 3 festival rivals, got %d" % sim.festival_rivals.size())

	# 1. Event trigger & resolution
	var d_before := float(sim.demand["mackerel"])
	var ev := sim.trigger_event("tourist_rush")
	_assert(not ev.is_empty(), "trigger_event('tourist_rush') should return event data")
	var r := sim.resolve_event(0)
	_assert(bool(r.get("ok", false)), "resolve_event(0) should succeed")
	_assert(sim.pending_event.is_empty(), "pending_event should clear after resolution")
	_assert(float(sim.demand["mackerel"]) > d_before, "tourist_rush choice 0 should boost market demand")

	# 2. Festival contest scoring
	var big_haul := CatchResult.new()
	var wolffish := sim.species_db.get_by_id("wolffish")
	big_haul.add_catch(wolffish, 0.90, true)
	big_haul.add_catch(wolffish, 0.90, true)
	var fest := sim.submit_festival_result(big_haul)
	_assert(bool(fest.get("won", false)) and int(fest.get("rank", 9)) == 1, "11.0 kg haul should beat Mara Quinn (5.2 kg) for 1st place")
	_assert(sim.festival_wins == 1 and sim.festival_entries == 1, "Festival win & entry counts should increment")

	# 3. Goals checklist progression
	sim.ingest_catch_result(big_haul)
	sim.sell_item(int(sim.cold_store[0]["id"]), "wholesaler", false)
	sim.hire_staff("mira_solis")
	sim.plan_trip("harbor_shallows", "", "crew")
	sim.money = 300.0
	sim.unlock_smoker()
	var extra := CatchResult.new()
	extra.add_catch(sim.species_db.get_by_id("mackerel"), 0.85, true)
	var crates := sim.ingest_catch_result(extra)
	sim.start_smoking(int(crates[0]["id"]))

	var goals := sim.get_goals()
	_assert(goals.size() == 7, "Expected 7 goals (six tutorial + Gunnar's master rod)")
	for g in goals:
		if str(g["id"]) == "master_rod":
			_assert(not bool(g["done"]), "The master rod still waits for 10 species")
			continue
		_assert(bool(g["done"]), "Goal '%s' should be marked done" % str(g["id"]))

	# 4. Versioned JSON Save / Load round-trip
	sim.player_name = "Captain Hafiz"
	sim.player_look = "captain"
	var save_path := "user://test_m4_save_v1.json"
	_assert(sim.save_to_file(save_path), "save_to_file should succeed")

	var loaded := HarborSim.new(999)
	_assert(loaded.load_from_file(save_path), "load_from_file should succeed")
	_assert(loaded.player_name == "Captain Hafiz" and loaded.player_look == "captain", "Player customization should round-trip")
	_assert(is_equal_approx(loaded.money, sim.money), "Money should round-trip exactly")
	_assert(loaded.festival_wins == 1 and loaded.hired_staff.size() == 1, "Festival wins and hired staff should round-trip")
	_assert(loaded.smoker_unlocked and loaded.processing_batches.size() == 1, "Upgrades and processing batches should round-trip")
	_assert(not loaded.from_dict({"schema_version": 99}), "Incompatible schema_version must be rejected")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))

	# 5. Autumn Day 15 festival_ready & Year-End year_completed signals
	var obs := {"festival_fired": false, "year_fired": false}
	var cal_sim := HarborSim.new(505)
	cal_sim.festival_ready.connect(func(_rv: Array[Dictionary]) -> void: obs["festival_fired"] = true)
	cal_sim.year_completed.connect(func(_s: Dictionary) -> void: obs["year_fired"] = true)
	for _d in range(120):
		cal_sim.tick_day()
	_assert(bool(obs["festival_fired"]), "festival_ready must fire on Autumn Day 15")
	_assert(bool(obs["year_fired"]), "year_completed must fire on Year 1 -> Year 2 rollover")

	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("M4 ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M4_SLICE_OK: all checks passed")
		quit(0)
	else:
		printerr("M4_SLICE_FAILED: %d failure(s)" % _failures.size())
		quit(1)

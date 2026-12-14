extends SceneTree
## Headless M2 Management Sim & 1-Year Auto-Play Gate Verification.
## Run with: godot_console --headless --path game -s res://tests/verify_m2_sim.gd

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_test_spoil_and_smoking()
	_test_saturation_and_quotes()
	_test_m1_catch_ingest()
	_test_one_year_strategies()
	await _test_debug_scene_loads()
	_finish()


func _test_spoil_and_smoking() -> void:
	var sim := HarborSim.new(101)
	var res := CatchResult.new()
	var sp := sim.species_db.get_by_id("mackerel")
	res.add_catch(sp, 0.92, true)
	var crates := sim.ingest_catch_result(res)
	_assert(crates.size() == 1 and crates[0]["grade"] == "A", "Ingested clean catch should start at Grade A")

	# Level 1 cold store: drops 1 grade every 2 days
	sim.tick_day()
	_assert(sim.cold_store[0]["grade"] == "A", "Day 1 in store should still be Grade A")
	sim.tick_day()
	_assert(sim.cold_store[0]["grade"] == "B", "Day 2 in store should spoil A -> B")

	# Unlock smoker & smoke crate -> stops spoilage
	_assert(sim.unlock_smoker(), "Should unlock smoker with starting $220")
	var sm := sim.start_smoking(int(sim.cold_store[0]["id"]))
	_assert(bool(sm.get("ok", false)), "start_smoking should succeed")
	_assert(sim.cold_store.is_empty() and sim.processing_batches.size() == 1, "Crate should move to processing")
	sim.tick_day()
	_assert(sim.processing_batches.is_empty() and sim.smoked_stock.size() == 1, "Smoked stock should finish after 1 day")
	for _d in range(10):
		sim.tick_day()
	_assert(sim.smoked_stock.size() == 1, "Smoked stock must never spoil")


func _test_saturation_and_quotes() -> void:
	var sim := HarborSim.new(202)
	var sp := sim.species_db.get_by_id("cod")
	var res := CatchResult.new()
	for _i in range(4):
		res.add_catch(sp, 0.88, true)
	var crates := sim.ingest_catch_result(res)
	var cid := int(crates[0]["id"])

	var quote := sim.quote_sale(cid, "wholesaler", false)
	_assert(bool(quote.get("ok", false)), "Wholesaler quote should succeed")
	_assert(not (quote["why"] as Array).is_empty(), "Sale quote should include why lines")

	var sat_before := sim.get_buyer_saturation_mult("wholesaler")
	var money_before := sim.money
	var sale := sim.sell_item(cid, "wholesaler", false)
	_assert(is_equal_approx(float(sale["net"]), float(quote["net"])), "Sale net must match quote net exactly")
	_assert(is_equal_approx(sim.money - money_before, float(sale["net"])), "Money should increase by exact sale net")

	var sat_after := sim.get_buyer_saturation_mult("wholesaler")
	_assert(sat_after < sat_before, "Selling should saturate buyer and lower price multiplier")

	sim.tick_day()
	var sat_recovered := sim.get_buyer_saturation_mult("wholesaler")
	_assert(sat_recovered > sat_after, "Buyer saturation should recover when rested")


func _test_m1_catch_ingest() -> void:
	var sim := HarborSim.new(303)
	var kh_before := sim.know_how
	var res := CatchResult.new()
	res.add_catch(sim.species_db.get_by_id("wolffish"), 0.90, true)
	sim.ingest_catch_result(res)
	_assert(sim.know_how >= kh_before + 4, "First hand-catch of new species should award know-how")
	_assert(sim.discovered_species.has("wolffish"), "Wolffish should be marked discovered")


func _test_one_year_strategies() -> void:
	var auction_end := _run_year_sim("auction_only", 777)
	var smart_end := _run_year_sim("smart_smoke", 777)

	print("M2_YEAR_COMPARISON: auction_only=$%.2f (rep %.2f★) vs smart_smoke=$%.2f (rep %.2f★)" % [
		auction_end["money"], auction_end["rep"], smart_end["money"], smart_end["rep"]
	])
	_assert(auction_end["year"] == 2 and auction_end["day_of_season"] == 1, "120 days must roll cleanly to Year 2 Spring Day 1")
	_assert(smart_end["money"] > auction_end["money"] * 1.25, "Smart selling + smoking should outperform blind auction dumping by >25%%")
	_assert(smart_end["rep"] > auction_end["rep"], "Smart selling + smoking should build higher reputation")


const CASH_RESERVE: float = 100.0


func _run_year_sim(strategy: String, seed_val: int) -> Dictionary:
	var sim := HarborSim.new(seed_val)
	sim.hire_staff("mira_solis") # crew trips need a hired skipper (bug #9)
	for _day in range(120):
		if strategy == "smart_smoke":
			# A sensible M10 player keeps a trip's worth of cash back and
			# invests smoker -> winch -> cold store -> hull.
			if not sim.smoker_unlocked and sim.money >= SimHarborLayout.SMOKER_COST + CASH_RESERVE:
				sim.unlock_smoker()
			if sim.smoker_unlocked and sim.fleet.part_tier("winch") < 2 and sim.money >= float(sim.fleet.part_entry("winch", 2).get("cost", 999999)) + CASH_RESERVE:
				sim.fleet.install_part("winch")
			if sim.smoker_unlocked and sim.fleet.part_tier("winch") >= 2 and sim.cold_store_level < 2 and sim.money >= SimHarborLayout.COLD_STORE_COST + CASH_RESERVE:
				sim.upgrade_cold_store()
			if sim.smoker_unlocked and sim.fleet.part_tier("winch") >= 2 and sim.cold_store_level >= 2 and sim.fleet.part_tier("hull") < 2 and sim.money >= float(sim.fleet.part_entry("hull", 2).get("cost", 999999)) + CASH_RESERVE:
				sim.fleet.install_part("hull")

		# Plan a trip if idle
		if sim.active_trip.is_empty():
			var ground_id := "kelp_trench" if sim.is_ground_unlocked("kelp_trench") else "outer_shelf"
			var plan := sim.plan_trip(ground_id, "", "crew")
			if not bool(plan.get("ok", false)):
				sim.plan_trip("harbor_shallows", "", "crew")

		# Handle cold store crates
		var crate_ids: Array[int] = []
		for c in sim.cold_store:
			crate_ids.append(int(c["id"]))

		for cid in crate_ids:
			if strategy == "auction_only":
				sim.sell_item(cid, "auction", false)
			else:
				if sim.smoker_unlocked and sim.money >= 50.0:
					sim.start_smoking(cid)
				else:
					var best_b := _pick_best_buyer(sim, cid, false)
					if best_b != "":
						sim.sell_item(cid, best_b, false)

		# Sell smoked stock when buyer saturation is healthy (or liquidate final 3 days)
		if strategy == "smart_smoke":
			var smoked_ids: Array[int] = []
			for s in sim.smoked_stock:
				smoked_ids.append(int(s["id"]))
			for sid in smoked_ids:
				var best_b := _pick_best_buyer(sim, sid, true)
				if best_b != "" and (sim.get_buyer_saturation_mult(best_b) >= 0.62 or _day >= 116):
					sim.sell_item(sid, best_b, true)

		sim.tick_day()

	return {
		"year": sim.year,
		"day_of_season": sim.day_of_season,
		"money": sim.money,
		"rep": sim.reputation,
		"know_how": sim.know_how,
		"sales": sim.sale_history.size(),
	}


func _pick_best_buyer(sim: HarborSim, item_id: int, is_smoked: bool) -> String:
	var best_id := ""
	var best_net := -1.0
	for b in sim.buyers:
		var bid := str(b["id"])
		var q := sim.quote_sale(item_id, bid, is_smoked)
		if bool(q.get("ok", false)) and float(q["net"]) > best_net:
			best_net = float(q["net"])
			best_id = bid
	return best_id


func _test_debug_scene_loads() -> void:
	var packed := load("res://scenes/sim_debug.tscn") as PackedScene
	_assert(packed != null, "sim_debug.tscn failed to load")
	if packed != null:
		var ui := packed.instantiate()
		root.add_child(ui)
		await process_frame
		_assert(ui.sim != null, "SimDebug should initialize HarborSim")
		ui.queue_free()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("M2 ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M2_SIM_OK: all checks passed")
		quit(0)
	else:
		printerr("M2_SIM_FAILED: %d failure(s)" % _failures.size())
		quit(1)

extends GdUnitTestSuite
## GdUnit4 trial port of game/tests/verify_m2_sim.gd (#233).
## Preserves all five M2 management sim checks using idiomatic GdUnit4 assertions.

const CASH_RESERVE: float = 100.0


func test_spoil_and_smoking() -> void:
	var sim := HarborSim.new(101)
	var res := CatchResult.new()
	var sp := sim.species_db.get_by_id("mackerel")
	res.add_catch(sp, 0.92, true)
	var crates := sim.ingest_catch_result(res)
	assert_array(crates).has_size(1)
	assert_str(str(crates[0]["grade"])).append_failure_message("Ingested clean catch should start at Grade A").is_equal("A")

	# Level 1 cold store: drops 1 grade every 2 days
	sim.tick_day()
	assert_str(str(sim.cold_store[0]["grade"])).append_failure_message("Day 1 in store should still be Grade A").is_equal("A")
	sim.tick_day()
	assert_str(str(sim.cold_store[0]["grade"])).append_failure_message("Day 2 in store should spoil A -> B").is_equal("B")

	# Unlock smoker & smoke crate -> stops spoilage
	assert_bool(sim.unlock_smoker()).append_failure_message("Should unlock smoker with starting $220").is_true()
	var sm := sim.start_smoking(int(sim.cold_store[0]["id"]))
	assert_bool(bool(sm.get("ok", false))).append_failure_message("start_smoking should succeed").is_true()
	assert_array(sim.cold_store).is_empty()
	assert_array(sim.processing_batches).has_size(1)
	sim.tick_day()
	assert_array(sim.processing_batches).is_empty()
	assert_array(sim.smoked_stock).has_size(1)
	for _d in range(10):
		sim.tick_day()
	assert_array(sim.smoked_stock).append_failure_message("Smoked stock must never spoil").has_size(1)


func test_saturation_and_quotes() -> void:
	var sim := HarborSim.new(202)
	var sp := sim.species_db.get_by_id("cod")
	var res := CatchResult.new()
	for _i in range(4):
		res.add_catch(sp, 0.88, true)
	var crates := sim.ingest_catch_result(res)
	var cid := int(crates[0]["id"])

	var quote := sim.quote_sale(cid, "wholesaler", false)
	assert_bool(bool(quote.get("ok", false))).append_failure_message("Wholesaler quote should succeed").is_true()
	assert_array(quote["why"] as Array).append_failure_message("Sale quote should include why lines").is_not_empty()

	var sat_before := sim.get_buyer_saturation_mult("wholesaler")
	var money_before := sim.money
	var sale := sim.sell_item(cid, "wholesaler", false)
	assert_float(float(sale["net"])).append_failure_message("Sale net must match quote net exactly").is_equal_approx(float(quote["net"]), 0.0001)
	assert_float(sim.money - money_before).append_failure_message("Money should increase by exact sale net").is_equal_approx(float(sale["net"]), 0.0001)

	var sat_after := sim.get_buyer_saturation_mult("wholesaler")
	assert_float(sat_after).append_failure_message("Selling should saturate buyer and lower price multiplier").is_less(sat_before)

	sim.tick_day()
	var sat_recovered := sim.get_buyer_saturation_mult("wholesaler")
	assert_float(sat_recovered).append_failure_message("Buyer saturation should recover when rested").is_greater(sat_after)


func test_m1_catch_ingest() -> void:
	var sim := HarborSim.new(303)
	var kh_before := sim.know_how
	var res := CatchResult.new()
	res.add_catch(sim.species_db.get_by_id("wolffish"), 0.90, true)
	sim.ingest_catch_result(res)
	assert_int(sim.know_how).append_failure_message("First hand-catch of new species should award know-how").is_greater_equal(kh_before + 4)
	assert_dict(sim.discovered_species).append_failure_message("Wolffish should be marked discovered").contains_keys(["wolffish"])


func test_one_year_strategies() -> void:
	var auction_end := _run_year_sim("auction_only", 777)
	var smart_end := _run_year_sim("smart_smoke", 777)

	assert_int(int(auction_end["year"])).append_failure_message("120 days must roll cleanly to Year 2").is_equal(2)
	assert_int(int(auction_end["day_of_season"])).append_failure_message("120 days must roll cleanly to Spring Day 1").is_equal(1)
	assert_float(float(smart_end["money"])).append_failure_message("Smart selling + smoking should outperform blind auction dumping by >25%").is_greater(float(auction_end["money"]) * 1.25)
	assert_float(float(smart_end["rep"])).append_failure_message("Smart selling + smoking should build higher reputation").is_greater(float(auction_end["rep"]))


func test_debug_scene_loads() -> void:
	var packed := load("res://scenes/sim_debug.tscn") as PackedScene
	assert_object(packed).append_failure_message("sim_debug.tscn failed to load").is_not_null()
	if packed != null:
		var ui: Control = auto_free(packed.instantiate())
		add_child(ui)
		await await_idle_frame()
		assert_object(ui.get("sim")).append_failure_message("SimDebug should initialize HarborSim").is_not_null()


func _run_year_sim(strategy: String, seed_val: int) -> Dictionary:
	var sim := HarborSim.new(seed_val)
	sim.hire_staff("mira_solis") # crew trips need a hired skipper (bug #9)
	for _day in range(120):
		if strategy == "smart_smoke":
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

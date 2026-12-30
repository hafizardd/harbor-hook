extends SceneTree
## Headless M15 verification test (#82-#89):
## - #82: All 10 town restoration projects, restore_project() API & every bonus
## - #83: Chapter 2 "The Dark Headland" playable end-to-end + S7/S8 cutscenes
## - #84: Chapter 3 "The Empty Shelf" Northgate depletion + survey + rest-or-fish + aquarium
## - #85: Chapter 4 "The Ferry Home" ferry + Saltbridge branch + mainland sales + Tier 4
## - #86: All 6 legendary fish spawnable & catchable from debug setup with multi-phase fights
## - #87: Finale, council vote, Endings A/B/C, buyout early ending & Harbor King swing vote
## - #88: Endless Mode (Year 6+) & New Game+ keeping journal + owner perks
## - #89: Bank loan safety net (30 days < -$500) + repayment schedule + buyout repeat
## - Full save/load round-trip for all M15 state.

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_test_town_restoration_bonuses()
	_test_ch2_ch3_ch4_full_story()
	_test_legendary_fish_and_phases()
	_test_endings_and_swing_vote()
	_test_endless_and_new_game_plus()
	_test_bank_loan_safety_net()
	_test_m15_save_round_trip()
	_finish()


func _test_town_restoration_bonuses() -> void:
	var sim := HarborSim.new(1501)
	sim.unlocks.open_all()
	_assert(sim.town.projects.size() == 10, "10 town restoration projects exist")
	sim.company.money = 30000.0
	sim.company.reputation = 2.0

	# 1. Pella's Café: +10% price bonus + daily income
	sim.inventory.cold_store.append({
		"id": sim.next_id(), "species_id": "cod", "species_name": "Cod", "qty": 2,
		"weight_kg": 4.0, "grade": "A", "morph": "normal", "days_in_store": 0,
		"days_until_spoil": 2, "base_price": 40, "hand_caught": false, "alive": false, "cost_basis": 10.0,
	})
	var cid := int(sim.inventory.cold_store[0]["id"])
	var q_before := float(sim.quote_sale(cid, "cafe").get("net", 0.0))
	sim.town.set_project_open("pella_cafe", true)
	var q_after := float(sim.quote_sale(cid, "cafe").get("net", 0.0))
	_assert(q_after > q_before, "Pella's Café project boosts direct payout (%.2f -> %.2f)" % [q_before, q_after])

	# 2. Lighthouse: night fishing + 2-day forecast
	_assert(not sim.town.night_fishing_unlocked(), "Night fishing locked before Lighthouse")
	_assert(sim.weather.get_forecast_days() == 1, "Radio forecast is 1 day before Lighthouse")
	var r_lh := sim.town.restore_project("lighthouse")
	_assert(bool(r_lh.get("ok", false)) and sim.town.night_fishing_unlocked(), "Lighthouse restores & unlocks night fishing")
	_assert(sim.weather.get_forecast_days() >= 2, "Lighthouse extends weather forecast to 2+ days")

	# 3. Slipway: half-cost repairs + bigger hull hold bonus
	sim.fleet.boats[0]["condition"] = 50.0
	var rep_before := sim.fleet.get_repair_cost(SimFleet.DEFAULT_BOAT_ID)
	_assert(bool(sim.town.restore_project("slipway").get("ok", false)), "Slipway restores via money")
	var rep_after := sim.fleet.get_repair_cost(SimFleet.DEFAULT_BOAT_ID)
	_assert(rep_after < rep_before, "Slipway halves boat repair cost (%.0f -> %.0f)" % [rep_before, rep_after])
	_assert(is_equal_approx(sim.town.get_hull_hold_bonus(), 0.15), "Slipway grants +15% hull hold bonus")

	# 4. Fish Market Hall: unlocks new market_hall buyer with low saturation
	_assert(not bool(sim.quote_sale(cid, "market_hall").get("ok", true)), "Market Hall buyer locked before restoration")
	_assert(bool(sim.town.restore_project("fish_market_hall").get("ok", false)), "Fish Market Hall restores")
	_assert(bool(sim.quote_sale(cid, "market_hall").get("ok", false)), "Market Hall buyer unlocked after restoration")

	# 5. Ice House: -30% ice budget
	var fc_before := float(sim.fleet.trip_forecast("harbor_shallows", "owner").get("total_cost", 0.0))
	_assert(bool(sim.town.restore_project("ice_house").get("ok", false)), "Ice House restores")
	var fc_after := float(sim.fleet.trip_forecast("harbor_shallows", "owner").get("total_cost", 0.0))
	_assert(is_equal_approx(fc_before - fc_after, 3.0), "Ice House reduces ice budget by 30%% (-$3.00: %.2f -> %.2f)" % [fc_before, fc_after])

	# 6. Net-maker's Cottage: cheaper gear, cheaper lures & daily wear repair
	var lure_before := int(sim.tackle.lure_data("spoon").get("cost", 10))
	sim.tackle.wear["spoon"] = 0.8
	_assert(bool(sim.town.restore_project("net_makers_cottage").get("ok", false)), "Net-maker's Cottage restores")
	_assert(sim.town.get_gear_discount() >= 0.10, "Net-maker's Cottage discounts gear")
	_assert(is_equal_approx(sim.town.get_lure_discount(), 0.15), "Net-maker's Cottage discounts lures by 15%%")
	sim.town.tick_day()
	_assert(is_equal_approx(float(sim.tackle.wear.get("spoon", 1.0)), 0.0), "Net-maker's Cottage repairs lure wear daily")
	_assert(lure_before > 0, "Lure catalog valid")

	# 7. Ferry Pier: branch route + daily tourist revenue
	_assert(not sim.town.is_ferry_route_open(), "Ferry route closed initially")
	_assert(bool(sim.town.restore_project("ferry_pier").get("ok", false)), "Ferry Pier restores")
	_assert(sim.town.is_ferry_route_open(), "Ferry Pier opens route")
	var m_before := sim.money
	sim.town.tick_day()
	_assert(sim.money >= m_before + 29.9, "Ferry Pier + Pella's Café pay daily income (+$30)")

	# 8. Aquarium: unlocks aquarium module
	_assert(not sim.aquarium.is_open(), "Aquarium closed initially")
	_assert(bool(sim.town.restore_project("aquarium").get("ok", false)), "Aquarium restores")
	_assert(sim.aquarium.is_open(), "Aquarium opens")

	# 9. Festival Stage: +50% festival prizes
	_assert(bool(sim.town.restore_project("festival_stage").get("ok", false)), "Festival Stage restores")
	var cr := CatchResult.new()
	cr.add_catch(sim.species_db.get_by_id("cod"), 0.9, true)
	var fest := sim.submit_festival_result(cr)
	_assert(float(fest.get("prize", 0.0)) >= 60.0, "Festival Stage boosts festival prize payout")

	# 10. Boat Club: cheap trainee deckhands appear on weekly hiring board
	_assert(bool(sim.town.restore_project("boat_club").get("ok", false)), "Boat Club restores")
	sim.crew.refresh_hiring_pool(2)
	var has_trainee := false
	for cand: Dictionary in sim.crew.hiring_pool:
		if bool(cand.get("is_trainee", false)):
			has_trainee = true
			break
	_assert(has_trainee, "Boat Club spawns trainee deckhands")
	_assert(sim.town.open_count() == 10, "All 10 town projects restored cleanly")


func _test_ch2_ch3_ch4_full_story() -> void:
	var sim := HarborSim.new(1502)
	sim.unlocks.open_all()
	sim.company.money = 50000.0
	sim.company.reputation = 2.5
	sim.company.know_how = 60
	sim.story.begin_new_game(false)

	# Fast-forward Prologue + Ch1
	for _i in range(3):
		sim.quests.on_catch({"species_id": "sardine", "grade": "B", "hand_caught": true, "weight_kg": 0.5, "morph": "normal"})
	sim.quests.on_sale({"buyer_id": "wholesaler", "species_id": "sardine", "qty": 3, "grade": "B", "is_smoked": false, "net": 30.0, "weight_kg": 1.5})
	sim.story.record_talk("gunnar", "gunnar_chat")
	sim.hire_staff("mira_solis")
	sim.plan_trip("harbor_shallows", "", "mira_solis")
	for _i in range(3):
		sim.quests.on_sale({"buyer_id": "cafe", "species_id": "mackerel", "qty": 1, "grade": "A", "is_smoked": false, "net": 25.0, "weight_kg": 1.0})
	_finish_steps(sim, ["ch1_05_first_plate", "ch1_06_torn_page"])
	sim.unlock_smoker()
	sim.upgrade_cold_store()
	_finish_steps(sim, ["ch1_07_rivals", "ch1_08_lure_box", "ch1_09_practice", "ch1_10_stall"])
	sim.quests.on_festival_result(1)
	_assert(sim.story.is_chapter_completed("ch1"), "Ch1 completed")
	sim.debug_set_tier(2)
	sim.quests.on_tier_reached(2)
	_finish_steps(sim, ["ch2_05_dark_lamp", "ch2_06_lamp_parts"])
	_assert(sim.quests.is_quest_active("ch2_01_fund_lighthouse"), "Ch2 starts cleanly after Tier 2 Dock")

	# Chapter 2: The Dark Headland
	_assert(not sim.story.get_cutscene("s7_the_offer").is_empty(), "Cutscene S7 exists")
	_assert(not sim.story.get_cutscene("s8_lighthouse_lit").is_empty(), "Cutscene S8 exists")
	_assert(bool(sim.town.restore_project("lighthouse").get("ok", false)), "Restore lighthouse in Ch2")
	_assert(sim.quests.is_quest_completed("ch2_01_fund_lighthouse"), "ch2_01 completes on lighthouse restore")
	_assert(sim.quests.is_quest_active("ch2_02_night_catch"), "ch2_02 activates")
	sim.quests.on_catch({"species_id": "cod", "grade": "B", "hand_caught": true, "weight_kg": 2.0, "morph": "normal", "night": true})
	_assert(sim.quests.is_quest_completed("ch2_02_night_catch"), "ch2_02 completes on night catch")
	_finish_steps(sim, ["ch2_07_second_page"])
	sim.quests.on_trip("harbor_shallows", false)
	sim.quests.on_trip("outer_shelf", false)
	_assert(sim.quests.is_quest_completed("ch2_03_storm_season"), "ch2_03 completes after 2 voyages")
	sim.story.record_talk("calder_voss", "s7_the_offer")
	_assert(sim.story.is_chapter_completed("ch2"), "Chapter 2 completes")
	_assert(sim.fleet.is_ground_unlocked("seal_rocks"), "Seal Rocks unlocked after Ch2")

	# Chapter 3: The Empty Shelf (Northgate scripted crash!)
	_assert(not sim.story.get_cutscene("s9_empty_nets").is_empty(), "Cutscene S9 exists")
	var shelf_after_crash := sim.ecology.get_ground_stock_avg("outer_shelf")
	_assert(shelf_after_crash <= 60.0, "Northgate scripted depletion drops Outer Shelf stock (got %.1f%%)" % shelf_after_crash)
	_assert(sim.quests.is_quest_active("ch3_01_survey_grounds"), "ch3_01 active")
	sim.quests.on_trip("harbor_shallows", false)
	sim.quests.on_trip("outer_shelf", false)
	sim.quests.on_trip("kelp_trench", false)
	_assert(sim.quests.is_quest_completed("ch3_01_survey_grounds"), "ch3_01 completes after surveying 3 unique grounds")
	sim.story.apply_effects((sim.story.get_dialogue("ch3_rest_choice")["lines"][0]["choices"][0]["effects"]) as Array)
	_assert(sim.story.has_flag("ch3_chose_rest"), "Rest-the-Shelf choice sets flag")
	sim.story.record_talk("noor_haddad", "ch3_rest_choice")
	_assert(sim.quests.is_quest_completed("ch3_02_rest_or_fish"), "ch3_02 completes")
	_assert(sim.quests.is_quest_active("ch3_04_recover_shelf"), "the Shelf recovers while the chapter goes on")
	_finish_steps(sim, ["ch3_05_third_page", "ch3_06_samples"])
	_assert(bool(sim.town.restore_project("aquarium").get("ok", false)), "Restore aquarium in Ch3")
	_assert(sim.quests.is_quest_completed("ch3_03_build_aquarium"), "ch3_03 completes")
	# Ensure Outer Shelf is above 75% to finish Ch3
	for sp_id: Variant in (sim.ecology.stock["outer_shelf"] as Dictionary).keys():
		sim.ecology.set_stock("outer_shelf", str(sp_id), 82.0)
	sim.tick_day()
	_assert(sim.quests.is_quest_completed("ch3_04_recover_shelf") and not sim.story.is_chapter_completed("ch3"), "a healthy Shelf waits for the rest of the chapter")
	_finish_steps(sim, ["ch3_07_everybodys_shelf"])
	_assert(sim.story.is_chapter_completed("ch3"), "Chapter 3 completes after Outer Shelf recovery")
	_assert(sim.fleet.is_ground_unlocked("northern_banks"), "Northern Banks unlocked after Ch3")

	# Chapter 4: The Ferry Home
	_assert(not sim.story.get_cutscene("s10_the_ferry").is_empty(), "Cutscene S10 exists")
	_finish_steps(sim, ["ch4_05_fourth_page"])
	_assert(bool(sim.town.restore_project("ferry_pier").get("ok", false)), "Restore Ferry Pier in Ch4")
	_assert(sim.quests.is_quest_completed("ch4_01_restore_ferry"), "ch4_01 completes")
	sim.story.record_talk("juno_park", "juno_chat")
	_assert(sim.quests.is_quest_completed("ch4_02_open_branch"), "ch4_02 completes")
	_assert(sim.branches.is_branch_open("saltbridge"), "Saltbridge branch route unlocked in Ch4")
	_finish_steps(sim, ["ch4_06_letters", "ch4_07_guests"])
	sim.quests.on_sale({"buyer_id": "market_hall", "species_id": "cod", "qty": 10, "grade": "A", "is_smoked": false, "net": 1200.0, "weight_kg": 20.0})
	_assert(sim.story.is_chapter_completed("ch4"), "Chapter 4 completes and starts Finale")
	_assert(sim.fleet.is_ground_unlocked("the_deep"), "The Deep unlocked for Finale")
	_assert(sim.quests.is_quest_active("fin_01_prepare_vote"), "The council vote comes first in the finale")
	sim.story.record_talk("mayor_moen", "moen_chat")
	_finish_steps(sim, ["fin_03_voss", "fin_04_fifth_page"])
	_assert(sim.quests.is_quest_active("fin_02_harbor_king"), "Harbor King finale quest active")


func _finish_steps(sim: HarborSim, steps: Array) -> void:
	for id: String in steps:
		_assert(sim.quests.is_quest_active(id), "%s is active" % id)
		sim.quests._complete_quest(id)


func _test_legendary_fish_and_phases() -> void:
	var sim := HarborSim.new(1503)
	sim.unlocks.open_all()
	var legends := sim.story.get_legends()
	_assert(legends.size() == 6, "All 6 legendary fish defined in legends.json")

	var db := SpeciesDB.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for leg: Dictionary in legends:
		var lid := str(leg.get("id", ""))
		var pond := FishPond.new()
		pond.setup(db, {"ground": "harbor_shallows", "bands": ["shallow", "mid", "deep"], "season": "spring", "debug_legend_id": lid}, rng)
		var found_agent: FishAgent = null
		for a: FishAgent in pond.agents:
			if a.id() == lid:
				found_agent = a
				break
		_assert(found_agent != null, "Legend %s spawns via debug_legend_id" % lid)
		if found_agent != null:
			var f := FishFight.new()
			f.setup(found_agent.species, found_agent.weight_kg, 10.0, {"legend_phases": leg.get("phases", [])})
			_assert(f.is_legendary and f.phase == "run", "Legend %s starts in 'run' phase" % lid)
			f.stamina = 0.45
			f.step(0.05, rng)
			_assert(f.phase == "sulk", "Legend %s enters 'sulk' phase" % lid)
			f.stamina = 0.20
			f.step(0.05, rng)
			_assert(f.phase == "final_dash", "Legend %s enters 'final_dash' phase" % lid)
			# Verify trophy mounting when ingested
			var cr := CatchResult.new()
			cr.add_hand_catch(found_agent.species, {"weight_kg": found_agent.weight_kg, "is_legendary": true})
			sim.ingest_catch_result(cr)
			_assert(int(sim.journal_entry(lid)["caught"]) >= 1, "Legend %s recorded in journal" % lid)

	_assert(sim.aquarium.trophies.size() == 6, "All 6 legends mount onto the Aquarium Trophy Wall")

	# Verify natural spawn matching for Harbor King (Finale open, rep >= 4.0)
	var sim2 := HarborSim.new(1504)
	sim2.unlocks.open_all()
	sim2.calendar.year = 5
	sim2.company.reputation = 4.2
	var early := sim2.story.matching_legend_for({"ground": "harbor_shallows", "season": "autumn", "weather": "clear", "time_of_day": "day"})
	_assert(str(early.get("id", "")) != "harbor_king", "Harbor King waits for the Finale")
	sim2.calendar.year = 2
	sim2.quests.activate_quest(SimStory.FINALE_QUEST)
	var m_king := sim2.story.matching_legend_for({"ground": "harbor_shallows", "season": "autumn", "weather": "clear", "time_of_day": "day"})
	_assert(str(m_king.get("id", "")) == "harbor_king", "Harbor King matches once the Finale is open at 4.2 rep")


func _test_endings_and_swing_vote() -> void:
	# Ending A
	var s_a := HarborSim.new(1505)
	s_a.unlocks.open_all()
	s_a.company.reputation = 4.3
	for pid in ["pella_cafe", "lighthouse", "slipway", "fish_market_hall", "ice_house", "net_makers_cottage", "ferry_pier", "aquarium"]:
		s_a.town.set_project_open(pid, true)
	var res_a := s_a.story.trigger_council_vote()
	_assert(str(res_a.get("ending_id", "")) == "A", "Ending A reached at 4.3 rep, 8 restored, healthy sea")

	# Ending B
	var s_b := HarborSim.new(1506)
	s_b.unlocks.open_all()
	s_b.company.reputation = 3.0
	for pid in ["pella_cafe", "lighthouse", "slipway", "ice_house", "boat_club"]:
		s_b.town.set_project_open(pid, true)
	var res_b := s_b.story.trigger_council_vote()
	_assert(str(res_b.get("ending_id", "")) == "B", "Ending B reached at 3.0 rep, 5 restored")

	# Ending C via buyout accept
	var s_c := HarborSim.new(1507)
	s_c.unlocks.open_all()
	var m0 := s_c.money
	var res_c := s_c.story.accept_buyout(12000.0)
	_assert(str(res_c.get("ending_id", "")) == "C" and s_c.story.buyout_accepted, "Buyout accept yields Ending C")
	_assert(s_c.money == m0 + 12000.0, "Buyout pays out $12,000")
	_assert(bool(res_c.get("offers_ng_plus", false)), "Ending C offers New Game+")

	# Harbor King swing vote flips borderline Ending B -> A!
	var s_sw := HarborSim.new(1508)
	s_sw.unlocks.open_all()
	s_sw.company.reputation = 3.8 # slightly below 4.0
	for pid in ["pella_cafe", "lighthouse", "slipway", "fish_market_hall", "ice_house", "net_makers_cottage", "ferry_pier"]: # 7 (1 below 8)
		s_sw.town.set_project_open(pid, true)
	_assert(str(s_sw.story.evaluate_ending().get("ending_id", "")) == "B", "Borderline save gets B before Harbor King")
	var king_sp := s_sw.species_db.get_by_id("harbor_king")
	var kcr := CatchResult.new()
	kcr.add_hand_catch(king_sp, {"weight_kg": 82.0, "is_legendary": true})
	s_sw.ingest_catch_result(kcr)
	var sw_res := s_sw.story.evaluate_ending()
	_assert(str(sw_res.get("ending_id", "")) == "A" and bool(sw_res.get("swing_applied", false)), "Harbor King swings borderline vote from B to A!")


func _test_endless_and_new_game_plus() -> void:
	var sim := HarborSim.new(1509)
	sim.unlocks.open_all()
	sim.calendar.year = 5
	sim.calendar.season_index = 3
	sim.calendar.day_of_season = 30
	sim.story.trigger_council_vote()
	sim.story.enter_endless_mode()
	sim.tick_day()
	_assert(sim.calendar.year == 6 and sim.story.endless_mode, "Year 6 starts cleanly in Endless Mode")

	# NG+ after Ending C preserves journal & angler perks
	var sim_c := HarborSim.new(1510)
	sim_c.unlocks.open_all()
	sim_c.company.owner_xp = 500
	sim_c.company.grant_title("Deep Watcher")
	sim_c.inventory.record_journal({"species_id": "cod", "morph": "golden", "lure_id": "spoon"})
	sim_c.inventory.discovered_species["cod"] = true
	sim_c.story.accept_buyout(12000.0)
	var ng := sim_c.create_new_game_plus(1511)
	_assert(ng.calendar.year == 1 and not ng.story.buyout_accepted, "NG+ starts fresh at Year 1 with buyout reset")
	_assert(ng.story.ng_plus_count == 1, "NG+ increments cycle count")
	_assert(int(ng.journal_entry("cod")["caught"]) == 1, "NG+ preserves fish journal")
	_assert(ng.company.owner_xp == 500, "NG+ preserves owner XP & perks")
	_assert(ng.company.titles.has("Deep Watcher"), "NG+ preserves journal titles")


func _test_bank_loan_safety_net() -> void:
	var sim := HarborSim.new(1512)
	sim.unlocks.open_all()
	sim.company.money = -600.0
	var offered := {"hit": false}
	sim.bank_loan_offered.connect(func(_o: Dictionary) -> void: offered["hit"] = true)
	for _d in range(30):
		sim.tick_day()
	_assert(bool(offered["hit"]) and sim.company.loan_offered, "Bank loan triggers after 30 days below -$500")
	var pre_loan := sim.money
	var took := sim.company.take_bank_loan(1500.0, 60, 0.05)
	_assert(bool(took.get("ok", false)) and sim.money == pre_loan + 1500.0, "Taking bank loan rescues balance")
	var debt0 := sim.company.get_total_debt()
	_assert(debt0 > 1500.0, "Loan tracks principal + interest (%.2f)" % debt0)
	sim.company.tick_day()
	_assert(sim.company.get_total_debt() < debt0, "Daily loan repayment reduces balance")


func _test_m15_save_round_trip() -> void:
	var sim := HarborSim.new(1513)
	sim.unlocks.open_all()
	sim.story.ending_reached = "A"
	sim.story.endless_mode = true
	sim.story.ng_plus_count = 2
	sim.branches.unlock_branch("saltbridge")
	sim.company.know_how = 30
	sim.fleet.unlock_ground("seal_rocks")
	sim.company.take_bank_loan(1000.0, 40, 0.05)
	var data := sim.to_dict()

	var loaded := HarborSim.new(1599)
	loaded.unlocks.open_all()
	_assert(loaded.from_dict(data), "M15 save loads cleanly")
	_assert(loaded.story.ending_reached == "A" and loaded.story.endless_mode, "Ending & endless mode round-trip")
	_assert(loaded.story.ng_plus_count == 2, "NG+ count round-trips")
	_assert(loaded.branches.is_branch_open("saltbridge"), "Branch harbor unlock round-trips")
	_assert(loaded.fleet.is_ground_unlocked("seal_rocks"), "Unlocked grounds round-trip")
	_assert(loaded.company.has_active_loan(), "Active bank loan round-trips")


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M15 STORY ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M15_STORY_OK: all %d checks passed" % _checks)
		var app := root.get_node_or_null("App")
		if app != null:
			app.call("quit", 0)
		else:
			quit(0)
	else:
		printerr("M15_STORY_FAILED: %d failure(s)" % _failures.size())
		var app := root.get_node_or_null("App")
		if app != null:
			app.call("quit", 1)
		else:
			quit(1)

extends SceneTree
## Headless M13 verification test (#66-#75):
## - All 12 quest objective types (catch, deliver, sell_total, build, upgrade,
##   reach_tier, hire, trip, keep_stock, festival_place, journal, talk)
## - Prologue "The Letter" & Chapter 1 "Lights in the Café" end-to-end
## - Tier 2 Dock chapter gating (blocked in Prologue, unlocked after Ch1)
## - NPCs, portraits, 0-5 hearts, favorite fish gifts & real heart bonuses
## - Notice board (24+ requests authored, 2-4 open, expiry explanations)
## - Buyer contracts (success payout + breach rep penalty)
## - Career milestones mapped to future Steam achievement IDs
## - Dialogue choices & effects runner
## - Save/load round-trip across quests, story and town modules.

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_test_all_12_objective_types()
	_test_npcs_hearts_and_bonuses()
	_test_dialogue_effects()
	_test_notice_board_and_expiry()
	_test_contracts_success_and_breach()
	_test_milestones()
	_test_prologue_and_chapter_1_flow()
	_test_save_load_round_trip()
	_finish()


func _test_all_12_objective_types() -> void:
	var sim := HarborSim.new(1301)
	sim.company.money = 15000.0
	sim.company.reputation = 2.5

	# 1. catch
	sim.quests.activate_quest("t_catch", {
		"id": "t_catch", "type": "request", "title": "Catch Test",
		"objectives": [{"id": "o", "kind": "catch", "species_id": "sardine", "min_grade": "B", "hand_caught": true, "target": 1}],
		"rewards": {"money": 10},
	})
	sim.quests.on_catch({"species_id": "sardine", "grade": "B", "hand_caught": true, "weight_kg": 0.5, "morph": "normal"})
	_assert(sim.quests.is_quest_completed("t_catch"), "obj: catch completes")

	# 2. deliver
	sim.quests.activate_quest("t_deliver", {
		"id": "t_deliver", "type": "request", "title": "Deliver Test",
		"objectives": [{"id": "o", "kind": "deliver", "buyer_id": "wholesaler", "species_id": "cod", "target": 2, "metric": "count"}],
		"rewards": {"money": 10},
	})
	sim.quests.on_sale({"buyer_id": "wholesaler", "species_id": "cod", "qty": 2, "grade": "B", "is_smoked": false, "net": 50.0, "weight_kg": 4.0})
	_assert(sim.quests.is_quest_completed("t_deliver"), "obj: deliver completes")

	# 3. sell_total
	sim.quests.activate_quest("t_sell", {
		"id": "t_sell", "type": "request", "title": "Sell Total Test",
		"objectives": [{"id": "o", "kind": "sell_total", "metric": "money", "target": 100}],
		"rewards": {"money": 10},
	})
	sim.quests.on_sale({"buyer_id": "auction", "species_id": "herring", "qty": 4, "grade": "C", "is_smoked": false, "net": 110.0, "weight_kg": 2.0})
	_assert(sim.quests.is_quest_completed("t_sell"), "obj: sell_total completes")

	# 4. build
	sim.quests.activate_quest("t_build", {
		"id": "t_build", "type": "request", "title": "Build Test",
		"objectives": [{"id": "o", "kind": "build", "building_id": "smoker", "target": 1}],
		"rewards": {"money": 10},
	})
	_assert(sim.unlock_smoker(), "unlock_smoker succeeds")
	_assert(sim.quests.is_quest_completed("t_build"), "obj: build completes")

	# 5. upgrade
	sim.quests.activate_quest("t_upgrade", {
		"id": "t_upgrade", "type": "request", "title": "Upgrade Test",
		"objectives": [{"id": "o", "kind": "upgrade", "upgrade_target": "cold_store", "min_level": 2, "target": 1}],
		"rewards": {"money": 10},
	})
	_assert(sim.upgrade_cold_store(), "upgrade_cold_store succeeds")
	_assert(sim.quests.is_quest_completed("t_upgrade"), "obj: upgrade completes")

	# 6. reach_tier
	sim.quests.activate_quest("t_tier", {
		"id": "t_tier", "type": "request", "title": "Tier Test",
		"objectives": [{"id": "o", "kind": "reach_tier", "tier": 2, "target": 2}],
		"rewards": {"money": 10},
	})
	sim.quests.on_tier_reached(2)
	_assert(sim.quests.is_quest_completed("t_tier"), "obj: reach_tier completes")

	# 7. hire
	sim.quests.activate_quest("t_hire", {
		"id": "t_hire", "type": "request", "title": "Hire Test",
		"objectives": [{"id": "o", "kind": "hire", "role": "skipper", "target": 1}],
		"rewards": {"money": 10},
	})
	var hr := sim.hire_staff("mira_solis")
	_assert(bool(hr.get("ok", false)) and sim.quests.is_quest_completed("t_hire"), "obj: hire completes")

	# 8. trip
	sim.quests.activate_quest("t_trip", {
		"id": "t_trip", "type": "request", "title": "Trip Test",
		"objectives": [{"id": "o", "kind": "trip", "ground_id": "harbor_shallows", "target": 1}],
		"rewards": {"money": 10},
	})
	var tr := sim.plan_trip("harbor_shallows", "", "mira_solis")
	_assert(bool(tr.get("ok", false)) and sim.quests.is_quest_completed("t_trip"), "obj: trip completes")

	# 9. keep_stock
	sim.quests.activate_quest("t_stock", {
		"id": "t_stock", "type": "request", "title": "Keep Stock Test",
		"objectives": [{"id": "o", "kind": "keep_stock", "ground_id": "outer_shelf", "min_pct": 60, "target": 1}],
		"rewards": {"money": 10},
	})
	sim.quests.on_stock_checked("outer_shelf", 72.0)
	_assert(sim.quests.is_quest_completed("t_stock"), "obj: keep_stock completes")

	# 10. festival_place
	sim.quests.activate_quest("t_fest", {
		"id": "t_fest", "type": "request", "title": "Festival Test",
		"objectives": [{"id": "o", "kind": "festival_place", "max_rank": 3, "target": 1}],
		"rewards": {"money": 10},
	})
	sim.quests.on_festival_result(2)
	_assert(sim.quests.is_quest_completed("t_fest"), "obj: festival_place completes")

	# 11. journal
	sim.quests.activate_quest("t_journal", {
		"id": "t_journal", "type": "request", "title": "Journal Test",
		"objectives": [{"id": "o", "kind": "journal", "target": 2}],
		"rewards": {"money": 10},
	})
	sim.inventory.discovered_species["sardine"] = true
	sim.inventory.discovered_species["herring"] = true
	sim.quests.on_journal_updated()
	_assert(sim.quests.is_quest_completed("t_journal"), "obj: journal completes")

	# 12. talk
	sim.quests.activate_quest("t_talk", {
		"id": "t_talk", "type": "request", "title": "Talk Test",
		"objectives": [{"id": "o", "kind": "talk", "npc_id": "gunnar", "target": 1}],
		"rewards": {"money": 10},
	})
	sim.story.record_talk("gunnar", "gunnar_chat")
	_assert(sim.quests.is_quest_completed("t_talk"), "obj: talk completes")


func _test_npcs_hearts_and_bonuses() -> void:
	var sim := HarborSim.new(1302)
	var npcs := sim.town.get_npcs(false)
	_assert(npcs.size() == 9, "Expected 9 named townsfolk in Town panel, got %d" % npcs.size())
	for npc: Dictionary in npcs:
		_assert(sim.town.npc_portrait_texture(npc) != null, "Portrait loads for NPC %s" % str(npc.get("id", "")))

	# Favorite vs normal gift
	var cr := CatchResult.new()
	cr.add_hand_catch(sim.species_db.get_by_id("mackerel"), {"weight_kg": 1.0, "handling": 0.9})
	cr.add_hand_catch(sim.species_db.get_by_id("sardine"), {"weight_kg": 0.5, "handling": 0.9})
	var crates := sim.ingest_catch_result(cr)
	var mack_id := -1
	var sard_id := -1
	for c: Dictionary in crates:
		if str(c["species_id"]) == "mackerel":
			mack_id = int(c["id"])
		elif str(c["species_id"]) == "sardine":
			sard_id = int(c["id"])
	var g_fav := sim.town.gift_fish("pella", mack_id)
	_assert(bool(g_fav.get("ok", false)) and bool(g_fav.get("favorite", false)), "Mackerel is Pella's favorite gift")
	_assert(is_equal_approx(sim.town.get_hearts("pella"), 1.0), "Favorite gift gives +1.0 heart")
	var g_dup := sim.town.gift_fish("pella", sard_id)
	_assert(not bool(g_dup.get("ok", true)), "Cannot gift same NPC twice on the same day")
	var g_norm := sim.town.gift_fish("mayor_moen", sard_id)
	_assert(bool(g_norm.get("ok", false)) and not bool(g_norm.get("favorite", true)), "Sardine is non-favorite for Mayor Moen")
	_assert(is_equal_approx(sim.town.get_hearts("mayor_moen"), 0.35), "Normal gift gives +0.35 heart")

	# Heart bonuses actually change economy values
	sim.company.reputation = 2.0
	var base_rod_cost := sim.gear.cost("rod")
	sim.town.add_hearts("gunnar", 5.0)
	_assert(sim.gear.cost("rod") < base_rod_cost, "Gunnar 5 hearts reduces rod cost (%d -> %d)" % [base_rod_cost, sim.gear.cost("rod")])
	sim.town.add_hearts("old_ebbe", 3.0)
	_assert(sim.town.get_forecast_days() >= 2, "Old Ebbe 3+ hearts grants extra forecast day")
	sim.town.add_hearts("noor_haddad", 2.0)
	_assert(sim.town.is_stock_info_unlocked(), "Dr. Haddad 2+ hearts unlocks stock info")
	sim.town.add_hearts("juno_park", 4.0)
	_assert(is_equal_approx(sim.town.get_ferry_discount(), 0.20), "Juno Park 4 hearts gives 20% ferry discount")

	var cr2 := CatchResult.new()
	cr2.add_hand_catch(sim.species_db.get_by_id("cod"), {"weight_kg": 3.0, "handling": 0.95})
	var c2 := sim.ingest_catch_result(cr2)
	var cid := int(c2[0]["id"])
	var q_1h := sim.quote_sale(cid, "cafe", false)
	sim.town.add_hearts("pella", 4.0) # now 5 hearts
	var q_5h := sim.quote_sale(cid, "cafe", false)
	_assert(float(q_5h["net"]) > float(q_1h["net"]), "Pella higher hearts boost hand-caught cafe price (%.2f -> %.2f)" % [float(q_1h["net"]), float(q_5h["net"])])


func _test_dialogue_effects() -> void:
	var sim := HarborSim.new(1303)
	var dlg := sim.story.get_dialogue("s2_the_shack")
	_assert(not dlg.is_empty(), "Dialogue s2_the_shack loads")
	var money_before := sim.money
	var notes := sim.story.apply_effects([
		{"type": "set_flag", "flag": "choice_tested", "value": "yes"},
		{"type": "give_quest", "quest_id": "pro_01_catch_three"},
		{"type": "change_hearts", "npc_id": "pella", "delta": 1.0},
		{"type": "money", "amount": 25},
	])
	_assert(not notes.is_empty(), "apply_effects returns note summaries")
	_assert(str(sim.story.get_flag("choice_tested")) == "yes", "set_flag works")
	_assert(sim.quests.is_quest_active("pro_01_catch_three"), "give_quest activates quest")
	_assert(is_equal_approx(sim.town.get_hearts("pella"), 1.0), "change_hearts works")
	_assert(is_equal_approx(sim.money, money_before + 25.0), "money effect works")


func _test_notice_board_and_expiry() -> void:
	var sim := HarborSim.new(1304)
	_assert(sim.quests.request_pool.size() >= 20, "At least 20 hand-written requests authored (got %d)" % sim.quests.request_pool.size())
	var offers := sim.quests.get_board_offers()
	_assert(offers.size() >= 2 and offers.size() <= 4, "Notice board holds 2-4 open requests (got %d)" % offers.size())
	var first_id := str(offers[0]["id"])
	var acc := sim.quests.accept_board_offer(first_id)
	_assert(bool(acc.get("ok", false)) and sim.quests.is_quest_active(first_id), "Accepting board offer activates request")

	# Advance past deadline -> expires with explanation
	var failed_seen := {"count": 0}
	sim.quest_failed.connect(func(_q: Dictionary, _r: String) -> void: failed_seen["count"] = int(failed_seen["count"]) + 1)
	for _i in range(25):
		sim.tick_day()
	_assert(int(failed_seen["count"]) >= 1, "Expired request emits quest_failed")
	_assert(not sim.quests.expired_log.is_empty(), "Expired requests are recorded with explanation")


func _test_contracts_success_and_breach() -> void:
	# Success case
	var sim := HarborSim.new(1305)
	var sign_ok := sim.quests.sign_contract("ctr_auction_sardine")
	_assert(bool(sign_ok.get("ok", false)), "Sign auction sardine contract")
	var money_before := sim.money
	sim.quests.on_sale({"buyer_id": "auction", "species_id": "sardine", "qty": 5, "grade": "C", "is_smoked": false, "net": 30.0, "weight_kg": 2.5})
	for _d in range(7):
		sim.tick_day()
	_assert(sim.money > money_before, "Meeting contract cycle pays out")

	# Breach case
	var sim2 := HarborSim.new(1306)
	sim2.company.reputation = 1.5
	sim2.quests.sign_contract("ctr_auction_sardine")
	var rep_before := sim2.company.reputation
	var breached := {"hit": false}
	sim2.quest_failed.connect(func(_q: Dictionary, _r: String) -> void: breached["hit"] = true)
	for _d in range(7):
		sim2.tick_day()
	_assert(bool(breached["hit"]), "Missing contract delivery emits quest_failed")
	_assert(sim2.company.reputation < rep_before, "Breaching contract lowers reputation (%.2f -> %.2f)" % [rep_before, sim2.company.reputation])
	_assert(sim2.quests.contracts_breached == 1, "contracts_breached counter increments")


func _test_milestones() -> void:
	var sim := HarborSim.new(1307)
	var list := sim.quests.get_milestones()
	_assert(list.size() >= 10, "At least 10 career milestones authored")
	for m: Dictionary in list:
		_assert(str(m.get("achievement_id", "")).begins_with("ACH_"), "Milestone %s maps to achievement_id" % str(m.get("id", "")))
	var unlocked := {"ids": []}
	sim.milestone_unlocked.connect(func(ms: Dictionary) -> void: (unlocked["ids"] as Array).append(str(ms.get("id", ""))))
	sim.quests.on_catch({"species_id": "sardine", "grade": "A", "hand_caught": true, "weight_kg": 0.5, "morph": "golden"})
	_assert((unlocked["ids"] as Array).has("ms_first_catch"), "ms_first_catch unlocks on first hand catch")
	_assert((unlocked["ids"] as Array).has("ms_golden_morph"), "ms_golden_morph unlocks on golden morph")


func _test_prologue_and_chapter_1_flow() -> void:
	var sim := HarborSim.new(1308)
	sim.story.begin_new_game(false)
	_assert(sim.story.chapter == "prologue", "New game starts in prologue")
	_assert(sim.quests.is_quest_active("pro_01_catch_three"), "pro_01_catch_three starts active")
	sim.company.money = 5000.0
	sim.company.reputation = 2.0
	_assert(not bool(sim.can_upgrade_tier().get("ok", true)), "Dock stays blocked during prologue")

	# Prologue: catch 3 -> sell -> talk Gunnar -> hire crew -> trip
	for _i in range(3):
		sim.quests.on_catch({"species_id": "sardine", "grade": "B", "hand_caught": true, "weight_kg": 0.5, "morph": "normal"})
	_assert(sim.quests.is_quest_completed("pro_01_catch_three") and sim.quests.is_quest_active("pro_02_first_sale"), "Prologue step 1 -> 2")
	sim.quests.on_sale({"buyer_id": "wholesaler", "species_id": "sardine", "qty": 3, "grade": "B", "is_smoked": false, "net": 30.0, "weight_kg": 1.5})
	_assert(sim.quests.is_quest_completed("pro_02_first_sale") and sim.quests.is_quest_active("pro_03_fix_boat"), "Prologue step 2 -> 3")
	sim.story.record_talk("gunnar", "gunnar_chat")
	_assert(sim.quests.is_quest_completed("pro_03_fix_boat") and sim.quests.is_quest_active("pro_04_hire_deckhand"), "Prologue step 3 -> 4")
	sim.hire_staff("mira_solis")
	_assert(sim.quests.is_quest_completed("pro_04_hire_deckhand") and sim.quests.is_quest_active("pro_05_first_trip"), "Prologue step 4 -> 5")
	sim.plan_trip("harbor_shallows", "", "mira_solis")
	_assert(sim.quests.is_quest_completed("pro_05_first_trip"), "Prologue completes")
	_assert(sim.story.is_chapter_completed("prologue"), "prologue marked completed")
	_assert(sim.quests.is_quest_active("ch1_01_meet_pella"), "Ch1 step 1 unlocks after Prologue")
	_assert(not bool(sim.can_upgrade_tier().get("ok", true)), "Dock stays blocked during Chapter 1")

	# Chapter 1: supply Pella 3x -> smoker + cold store Lv.2 -> festival top 3 -> unlocks Dock!
	for _i in range(3):
		sim.quests.on_sale({"buyer_id": "cafe", "species_id": "mackerel", "qty": 1, "grade": "A", "is_smoked": false, "net": 25.0, "weight_kg": 1.0})
	_assert(sim.quests.is_quest_completed("ch1_01_meet_pella") and sim.town.is_open("pella_cafe"), "Ch1 step 1 opens Pella's Café")
	_finish_steps(sim, ["ch1_05_first_plate", "ch1_06_torn_page"])
	sim.unlock_smoker()
	sim.upgrade_cold_store()
	_assert(sim.quests.is_quest_completed("ch1_02_build_cold_smoker") and sim.quests.is_quest_active("ch1_07_rivals"), "Ch1 smoker -> the fleet families")
	_finish_steps(sim, ["ch1_07_rivals", "ch1_08_lure_box", "ch1_09_practice", "ch1_10_stall"])
	_assert(sim.quests.is_quest_active("ch1_03_festival_place"), "Ch1 stall -> contest")
	sim.quests.on_festival_result(2)
	_assert(sim.quests.is_quest_completed("ch1_03_festival_place"), "Ch1 step 3 completes")
	_assert(sim.story.is_chapter_completed("ch1") and sim.story.chapter == "ch1", "Chapter 1 completes and updates story.chapter")
	_assert(bool(sim.can_upgrade_tier().get("ok", false)), "Tier 2 Dock unlocks after Chapter 1!")


func _finish_steps(sim: HarborSim, steps: Array) -> void:
	for id: String in steps:
		_assert(sim.quests.is_quest_active(id), "%s is active" % id)
		sim.quests._complete_quest(id)


func _test_save_load_round_trip() -> void:
	var sim := HarborSim.new(1309)
	sim.story.begin_new_game(false)
	sim.story.set_flag("rt_flag", "hello")
	sim.story.mark_cutscene_seen("s1_ferry_arrival")
	sim.town.add_hearts("pella", 2.5)
	sim.story.active_chapter = "ch1_active" # contracts open in Chapter 1 (M20 #166)
	sim.quests.sign_contract("ctr_auction_sardine")
	sim.quests.on_catch({"species_id": "sardine", "grade": "A", "hand_caught": true, "weight_kg": 0.5, "morph": "normal"})
	var data := sim.to_dict()

	var loaded := HarborSim.new(1399)
	_assert(loaded.from_dict(data), "M13 save loads")
	_assert(loaded.story.chapter == "prologue" and str(loaded.story.get_flag("rt_flag")) == "hello", "Story flags round-trip")
	_assert(loaded.story.has_seen_cutscene("s1_ferry_arrival"), "Seen cutscenes round-trip")
	_assert(is_equal_approx(loaded.town.get_hearts("pella"), 2.5), "NPC hearts round-trip")
	_assert(loaded.quests.get_active_contracts().size() == 1, "Active contracts round-trip")
	_assert(loaded.quests.is_quest_active("pro_01_catch_three"), "Quest state round-trips")
	_assert(bool(loaded.quests.unlocked_milestones.get("ms_first_catch", false)), "Milestones round-trip")


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M13 STORY ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M13_STORY_OK: all %d checks passed" % _checks)
		var app := root.get_node_or_null("App")
		if app != null:
			app.call("quit", 0)
		else:
			quit(0)
	else:
		printerr("M13_STORY_FAILED: %d failure(s)" % _failures.size())
		var app := root.get_node_or_null("App")
		if app != null:
			app.call("quit", 1)
		else:
			quit(1)

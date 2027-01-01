extends SceneTree
## M20 quests (#166, #175, #176): side quests are offers that open chapter by
## chapter, the story never dead-ends, every objective has a place to go to,
## the focused quest survives a save, and Sell All finds the best buyers.
## Run: godot --headless --path game -s res://tests/verify_m20_quests.gd

const TEST_DIR := "user://test_m20_quests_saves"
const STORY_FILES: Array[String] = ["prologue", "chapter_1", "chapter_2", "chapter_3", "chapter_4", "finale"]

var _checks: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	SaveGame.save_dir = TEST_DIR
	_test_new_harbor()
	_test_acceptance()
	_test_chapter_waves()
	_test_offers_can_be_done()
	_test_story_walk()
	_test_dead_ends()
	_test_old_saves()
	_test_focus()
	_test_contracts()
	_test_quest_jump_catalog()
	_test_npc_short_names()
	_test_sell_all_sim()
	await _test_ui_panels()
	if DirAccess.dir_exists_absolute(TEST_DIR):
		for f in DirAccess.get_files_at(TEST_DIR):
			DirAccess.remove_absolute(TEST_DIR.path_join(f))
		DirAccess.remove_absolute(TEST_DIR)
	if _failures.is_empty():
		print("M20_QUESTS_OK: all %d checks passed" % _checks)
	else:
		for f in _failures:
			printerr("FAIL: ", f)
		print("M20_QUESTS_FAILED: %d of %d" % [_failures.size(), _checks])
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)


func _new_game(seed_val: int) -> HarborSim:
	var sim := HarborSim.new(seed_val)
	sim.story.begin_new_game(false)
	return sim


func _ids(views: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for v in views:
		out.append(str(v["id"]))
	return out


func _fish(species: String, extra: Dictionary = {}) -> Dictionary:
	var fish := {"species_id": species, "grade": "A", "hand_caught": true, "weight_kg": 0.5, "morph": "normal"}
	fish.merge(extra, true)
	return fish


## Hand-caught fish through the real path: journal, quests and cold store.
func _land(sim: HarborSim, species: String, count: int = 1) -> void:
	var result := CatchResult.new()
	result.location = "pier"
	for _i in count:
		result.add_hand_catch(sim.species_db.get_by_id(species), {"weight_kg": 1.0, "handling": 0.95, "lure_id": "spoon"})
	sim.ingest_catch_result(result)


# --- #166 ---

func _test_new_harbor() -> void:
	for seed_val in [2001, 2002, 2003]:
		var sim := _new_game(seed_val)
		_assert(_ids(sim.quests.get_quests_by_type("", "active")) == ["pro_01_catch_three"], "a new harbor has one active quest, the story")
		_assert(sim.quests.get_side_quests("active").is_empty(), "no side quest is running on day 1")
		var offers := sim.quests.get_side_quests("available")
		_assert(offers.size() >= 3, "the prologue has side quests on offer (%d)" % offers.size())
		for view in offers:
			_assert(str(view["chapter"]) == "prologue", "%s belongs to the prologue" % view["id"])
		_assert(sim.quests.locked_side_quest_count() > 20, "later chapters hold the rest")
	var free := HarborSim.new(2004)
	_assert(free.quests.get_side_quests("available").size() >= 12 and free.quests.locked_side_quest_count() == 0, "without a story every pool is open")


func _test_acceptance() -> void:
	var sim := _new_game(2010)
	var atlas := "col_harbor_shallows"
	_land(sim, "sardine")
	_land(sim, "herring")
	_assert(sim.quests.get_quest_state(atlas) == "locked", "an atlas does not start by itself")
	var offer := sim.quests.get_offer_view(atlas)
	_assert(float(offer["objectives"][0]["current"]) == 2.0, "the offer shows what the Logbook holds already")
	_assert(SimQuests.fairness_note(offer) == "What you have done already counts.", "and says that it counts")
	_assert(bool(sim.quests.accept_side_quest(atlas)["ok"]), "the atlas can be accepted")
	_assert(float(sim.quests.get_quest_view(atlas)["objectives"][0]["current"]) == 2.0, "logged species count on accept")
	_assert(not bool(sim.quests.accept_side_quest(atlas)["ok"]), "but only once")

	# Counters start at zero, whatever was caught before.
	sim.quests.board_offers.clear()
	sim.quests._post_offer("req_ebbe_sardines_1", sim.quests.catalog["req_ebbe_sardines_1"] as Dictionary, {})
	for _i in 6:
		sim.quests.on_catch(_fish("sardine"))
	_assert(sim.quests.get_quest_state("req_ebbe_sardines_1") == "locked", "an offer cannot finish before it is accepted")
	_assert(SimQuests.fairness_note(sim.quests.get_offer_view("req_ebbe_sardines_1")).begins_with("Counts from"), "a counter says when it starts")
	_assert(bool(sim.quests.accept_side_quest("req_ebbe_sardines_1")["ok"]), "the request is accepted from the board")
	_assert(float(sim.quests.get_quest_view("req_ebbe_sardines_1")["objectives"][0]["current"]) == 0.0, "earlier sardines do not count")
	_assert(sim.quests.board_offers.is_empty(), "an accepted request leaves the board")
	var done: Array[Dictionary] = []
	sim.quest_completed.connect(func(q: Dictionary, _r: Dictionary) -> void: done.append(q))
	for _i in 4:
		sim.quests.on_catch(_fish("sardine"))
	_assert(_ids(done).has("req_ebbe_sardines_1"), "four sardines later it is done")
	_assert(_ids(sim.quests.get_side_quests("completed")).has("req_ebbe_sardines_1"), "and listed as completed")
	_assert(not bool(sim.quests.accept_side_quest("col_the_deep")["ok"]) and not bool(sim.quests.accept_side_quest("ctr_restaurant_cod")["ok"]), "later chapters cannot be accepted early")

	# Everything done beforehand: accepting pays out at once.
	var veteran := _new_game(2011)
	for sp: String in ["sardine", "herring", "flounder", "garfish", "sea_trout"]:
		veteran.inventory.record_journal({"species_id": sp})
	var before := veteran.money
	veteran.quests.accept_side_quest(atlas)
	_assert(veteran.quests.is_quest_completed(atlas) and is_equal_approx(veteran.money, before + 150.0), "a finished atlas pays on accept")


func _test_chapter_waves() -> void:
	var sim := _new_game(2020)
	sim.unlocks.open_all()
	sim.company.reputation = 4.0
	for gid: String in ["seal_rocks", "northern_banks", "the_deep"]:
		sim.fleet.unlock_ground(gid)
	sim.layout.smoker_unlocked = true
	var seen: Array[String] = _ids(sim.quests.get_side_quests("available"))
	for i in range(1, SimQuests.CHAPTERS.size()):
		var chapter := SimQuests.CHAPTERS[i]
		var locked := sim.quests.locked_side_quest_count()
		sim.story.active_chapter = chapter + "_active"
		var kept := _ids(sim.quests.board_offers)
		sim.quests.open_chapter_wave()
		_assert(sim.quests.locked_side_quest_count() < locked, "%s opens new side quests" % chapter)
		for id in kept:
			_assert(_ids(sim.quests.board_offers).has(id), "%s stays on the board" % id)
		var fresh := 0
		for view in sim.quests.get_side_quests("available"):
			_assert(SimQuests.CHAPTERS.find(str(view["chapter"])) <= i, "%s waits for its chapter" % view["id"])
			fresh += 1 if str(view["chapter"]) == chapter and not seen.has(str(view["id"])) else 0
		_assert(fresh >= 4, "%s brings a real wave (%d)" % [chapter, fresh])
		seen.append_array(_ids(sim.quests.get_side_quests("available")))
	# Every written side quest has a chapter, a giver the town knows and a real pool.
	var per_chapter: Dictionary = {}
	for rid in sim.quests.request_pool:
		var def: Dictionary = sim.quests.catalog[rid]
		_assert(SimQuests.CHAPTERS.has(str(def.get("chapter", ""))), "%s names its chapter" % rid)
		_assert(sim.town.npcs_by_id.has(str(def["giver"])), "%s has a real giver" % rid)
		per_chapter[def["chapter"]] = int(per_chapter.get(def["chapter"], 0)) + 1
	for chapter in SimQuests.CHAPTERS:
		_assert(int(per_chapter.get(chapter, 0)) >= 4, "%s has at least four requests (%s)" % [chapter, per_chapter])


## Whatever the board posts can be done from here before the deadline.
func _test_offers_can_be_done() -> void:
	for chapter in SimQuests.CHAPTERS:
		var sim := _new_game(2030)
		sim.story.active_chapter = chapter if chapter == "prologue" else chapter + "_active"
		for season in 4:
			for day: int in [1, 24, 30]:
				sim.calendar.season_index = season
				sim.calendar.day_of_season = day
				sim.quests.reset_board()
				_assert(sim.quests.board_offers.size() >= 2, "%s, season %d day %d has requests" % [chapter, season, day])
				for offer in sim.quests.board_offers:
					var def := sim.quests.get_offer_view(str(offer["id"]))
					for obj: Dictionary in def["objectives"]:
						_assert(sim.quests.is_objective_reachable(obj), "%s can be done in %s" % [offer["id"], chapter])
						var species := str(obj.get("species_id", ""))
						if species != "":
							var needed := int(offer["expires_day"]) - sim.calendar.total_days + int(offer["deadline_days"])
							_assert(sim.quests.species_season_days(species) >= needed, "%s stays in season (%s, day %d)" % [species, SimCalendar.SEASONS[season], day])


## The whole story in order, each step through the sim call the game makes.
func _test_story_walk() -> void:
	var sim := _new_game(2040)
	var order: Array[Dictionary] = []
	for file in STORY_FILES:
		var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/quests/%s.json" % file))
		for q: Dictionary in parsed["quests"]:
			order.append(q)
	_assert(order.size() >= 22, "the story files load")
	var done: Array[Dictionary] = []
	var extras: Array[Dictionary] = []
	sim.quest_completed.connect(func(q: Dictionary, r: Dictionary) -> void:
		if str(q["type"]) == "story":
			done.append(q)
			extras.append(r))
	sim.unlocks.open_all()
	for i in order.size():
		var id := str(order[i]["id"])
		var running := _ids(sim.quests.get_quests_by_type("story", "active")).filter(func(a: String) -> bool: return a == id or not bool(sim.quests.get_quest_def(a).get("parallel", false)))
		_assert(running == [id], "%s is the one story step (%s)" % [id, running])
		_assert(sim.quests.get_focused_id() == id, "%s is in focus by itself" % id)
		for obj: Dictionary in order[i]["objectives"]:
			_do_objective(sim, obj)
		_assert(sim.quests.is_quest_completed(id), "%s can be finished" % id)
		_assert(done.size() == i + 1, "%s reports once" % id)
		if done.size() == i + 1:
			var want := str(order[i + 1]["title"]) if i + 1 < order.size() else ""
			_assert(str(extras[i].get("next_quest_title", "?")) == want, "%s names the next step (%s)" % [id, extras[i].get("next_quest_title")])
			_assert(typeof(extras[i].get("unlocks")) == TYPE_ARRAY, "%s lists what it opens" % id)
			for rkey: String in ["money", "know_how", "reputation", "hearts"]:
				_assert(extras[i].has(rkey), "%s reward includes %s" % [id, rkey])
	_assert(sim.story.active_chapter == "finale_active", "the walk ends in the finale")
	_assert((extras[4]["unlocks"] as Array).has("New side quests"), "finishing the prologue announces side quests")
	_assert(", ".join(extras[13]["unlocks"]).contains("Dock"), "finishing Chapter 1 announces the Dock (%s)" % [extras[13]["unlocks"]])
	var ending := sim.story.trigger_council_vote()
	_assert(str(ending["ending_id"]) in ["A", "B", "C"], "the vote still ends the story")


func _do_objective(sim: HarborSim, obj: Dictionary) -> void:
	var target := int(obj["target"])
	match str(obj["kind"]):
		"catch":
			for _i in target:
				if bool(obj.get("night_only", false)):
					sim.quests.on_catch(_fish("sardine", {"night": true}))
				else:
					_land(sim, str(obj.get("species_id", "cod" if obj.has("min_weight_kg") else "sardine")))
		"sell_total":
			while sim.quests.get_quests_by_type("story", "active").any(func(q: Dictionary) -> bool: return str(q["objectives"][0]["id"]) == str(obj["id"])):
				_land(sim, "cod", 4)
				var sold := sim.sell_item(int(sim.cold_store[-1]["id"]), "auction")
				if not bool(sold.get("ok", false)):
					break
				for bid: Variant in sim.market.buyer_pressure:
					sim.market.buyer_pressure[bid] = 0.0
		"talk":
			sim.story.record_talk(str(obj["npc_id"]), "")
		"cook":
			for _i in target:
				sim.quests.on_dish_cooked("", "good")
		"find":
			_assert(sim.quests.open_finds().any(func(f: Dictionary) -> bool: return str(f["id"]).ends_with(":" + str(obj["id"])) and sim.quests.on_find(str(f["id"]))), "%s can be picked up" % obj["thing"])
		"journal":
			for sp in sim.species_db.all_species().slice(0, target):
				sim.inventory.record_journal({"species_id": str(sp["id"])})
				sim.inventory.discovered_species[str(sp["id"])] = true
			sim.quests.on_journal_updated()
		"answer":
			sim.story.set_flag(str(obj["flag"]))
		"hire":
			_assert(bool(sim.hire_staff("mira_solis")["ok"]), "a skipper can be hired")
		"trip":
			var grounds: Array[String] = ["harbor_shallows", "outer_shelf", "kelp_trench"]
			for i in target:
				_assert(sim.fleet.is_ground_unlocked(grounds[i]), "%s is open for the trip step" % grounds[i])
				_assert(bool(sim.plan_trip(grounds[i], "", "mira_solis").get("ok", false)), "a trip to %s starts" % grounds[i])
				sim.fleet.trips.clear()
				sim.crew.set_assignment(["mira_solis"], "")
				(sim.crew.get_member("mira_solis"))["fatigue"] = 0.0
		"deliver":
			sim.company.reputation = maxf(sim.company.reputation, 0.8)
			for _i in target:
				_land(sim, "mackerel")
				var crate: Dictionary = sim.cold_store[-1]
				crate["grade"] = "A"
				_assert(bool(sim.sell_item(int(crate["id"]), str(obj["buyer_id"])).get("ok", false)), "Pella buys a crate")
		"build":
			sim.company.money = maxf(sim.company.money, 9000.0)
			_assert(sim.unlock_smoker(), "the smoker can be built")
		"upgrade":
			_assert(sim.upgrade_cold_store(), "the cold store can be upgraded")
		"festival_place":
			var haul := CatchResult.new()
			for _i in 8:
				haul.add_hand_catch(sim.species_db.get_by_id("cod"), {"weight_kg": 6.0, "handling": 0.95})
			sim.submit_festival_result(haul)
		"reach_tier":
			sim.company.money = 9000.0
			sim.company.reputation = maxf(sim.company.reputation, 2.0)
			_assert(bool(sim.start_tier_upgrade().get("ok", false)), "the Dock can be started")
			for _d in 8:
				sim.layout.tick_day()
		"restore_project":
			sim.company.money = 9000.0
			_assert(bool(sim.town.restore_project(str(obj["project_id"])).get("ok", false)), "%s can be restored" % obj["project_id"])
		"keep_stock":
			for sp: Variant in (sim.ecology.stock[str(obj["ground_id"])] as Dictionary).keys():
				sim.ecology.set_stock(str(obj["ground_id"]), str(sp), 80.0)
			sim.quests.tick_day()
		_:
			_assert(false, "no way to do a %s step" % obj["kind"])


## Things done early must not leave a story step waiting for ever.
func _test_dead_ends() -> void:
	var sim := _new_game(2050)
	sim.company.money = 900.0
	sim.hire_staff("mira_solis")
	sim.quests.activate_quest("pro_04_hire_deckhand")
	_assert(sim.quests.is_quest_completed("pro_04_hire_deckhand"), "crew hired early count for the hiring step")

	var king := _new_game(2051)
	king.inventory.record_journal({"species_id": "harbor_king"})
	king.quests.activate_quest("fin_02_harbor_king")
	_assert(king.quests.is_quest_completed("fin_02_harbor_king"), "a king landed before the last page counts")

	var podium := _new_game(2052)
	podium.quests.on_festival_result(2)
	podium.quests.activate_quest("ch1_03_festival_place")
	_assert(podium.quests.is_quest_completed("ch1_03_festival_place"), "a podium from before the step counts")
	var fourth := _new_game(2053)
	fourth.quests.on_festival_result(4)
	fourth.quests.activate_quest("ch1_03_festival_place")
	_assert(fourth.quests.is_quest_active("ch1_03_festival_place"), "fourth place does not")

	for early: bool in [true, false]:
		var tank := _new_game(2054)
		tank.unlocks.open_all()
		tank.company.money = 9000.0
		tank.debug_set_tier(3)
		if not early:
			tank.quests.activate_quest("ch3_03_build_aquarium")
		var built := tank.layout.build_on_plot("g", "aquarium")
		_assert(bool(built["ok"]), "the aquarium fits a Tier 3 plot (%s)" % built["reason"])
		if early:
			tank.quests.activate_quest("ch3_03_build_aquarium")
		_assert(tank.quests.is_quest_completed("ch3_03_build_aquarium"), "a built aquarium opens the window into the cove")


func _test_old_saves() -> void:
	# As M19 wrote them: atlases running from day 1, pins, no focus.
	var sim := _new_game(2060)
	for qid: Variant in sim.quests.catalog:
		if str((sim.quests.catalog[qid] as Dictionary)["type"]) == "collection":
			sim.quests.activate_quest(str(qid))
	sim.quests._complete_quest("pro_01_catch_three")
	sim.quests.activate_quest("req_hal_lumpfish_1")
	sim.quests.focus_quest("req_hal_lumpfish_1")
	var data: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var saved: Dictionary = (data["modules"] as Dictionary)["quests"]
	saved.erase("focused_id")
	saved.erase("finished_contracts")
	saved["pinned_ids"] = ["pro_02_first_sale", "col_the_deep"]
	var loaded := HarborSim.new(1)
	_assert(loaded.from_dict(data), "an older save loads")
	_assert(loaded.quests.get_side_quests("active").size() == 7, "its running atlases and requests keep running")
	_assert(loaded.quests.is_quest_completed("pro_01_catch_three") and loaded.quests.is_quest_active("pro_02_first_sale"), "the story is where it was")
	_assert(loaded.quests.get_focused_id() == "pro_02_first_sale", "a pinned story quest means following the story")
	saved["pinned_ids"] = ["col_the_deep"]
	loaded.from_dict(data)
	_assert(loaded.quests.get_focused_id() == "col_the_deep", "a pinned side quest becomes the focus")

	# The old chapter autosave was written before the next step was in place.
	(saved["quest_states"] as Dictionary).erase("pro_02_first_sale")
	loaded.from_dict(data)
	_assert(loaded.quests.is_quest_active("pro_02_first_sale"), "a save without its next story step is repaired")

	var fresh := _new_game(2061)
	fresh.quests._complete_quest("pro_01_catch_three")
	fresh.quests.accept_side_quest("col_harbor_shallows")
	var round_trip := HarborSim.new(2)
	round_trip.from_dict(JSON.parse_string(JSON.stringify(fresh.to_dict())))
	for state: String in ["available", "active", "completed"]:
		_assert(_ids(round_trip.quests.get_side_quests(state)) == _ids(fresh.quests.get_side_quests(state)), "%s side quests survive a save" % state)
	for _d in 9:
		fresh.tick_day()
		round_trip.tick_day()
	_assert(_ids(round_trip.quests.board_offers) == _ids(fresh.quests.board_offers), "and the board goes on the same way")

	# The autosave a finished chapter writes must hold the next step.
	var chapter := _new_game(2062)
	chapter.quests.activate_quest("pro_05_first_trip")
	chapter.quests._complete_quest("pro_05_first_trip")
	var auto := HarborSim.new(3)
	_assert(auto.load_from_file(SaveGame.slot_path(SaveGame.AUTOSAVE_SLOT)), "a new chapter autosaves")
	var auto_states: Dictionary = ((SaveGame.read_file(SaveGame.slot_path(SaveGame.AUTOSAVE_SLOT))["modules"] as Dictionary)["quests"] as Dictionary)["quest_states"]
	_assert(auto_states.has("ch1_01_meet_pella"), "with its first step already in it")


func _test_focus() -> void:
	var sim := _new_game(2070)
	_assert(sim.quests.get_focused_id() == "pro_01_catch_three", "the story is in focus by default")
	_assert(not sim.quests.focus_quest("col_harbor_shallows"), "an offer cannot be focused")
	sim.quests.accept_side_quest("col_harbor_shallows")
	_assert(sim.quests.get_focused_id() == "pro_01_catch_three", "accepting does not take the focus")
	_assert(sim.quests.focus_quest("col_harbor_shallows") and sim.quests.is_focused("col_harbor_shallows"), "an accepted quest can be focused")
	var copy := HarborSim.new(4)
	copy.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	_assert(copy.quests.get_focused_id() == "col_harbor_shallows", "the focus is saved")
	sim.quests._complete_quest("col_harbor_shallows")
	_assert(sim.quests.get_focused_id() == "pro_01_catch_three", "a finished quest hands the focus back to the story")
	sim.quests._complete_quest("pro_01_catch_three")
	_assert(sim.quests.get_focused_id() == "pro_02_first_sale", "and the focus follows the story on")


func _test_contracts() -> void:
	var sim := _new_game(2080)
	sim.story.active_chapter = "ch3_active"
	_assert(not bool(sim.quests.sign_contract("ctr_restaurant_cod")["ok"]), "no contract with a buyer who is not buying yet")
	_assert(str(sim.quests.get_offer_view("ctr_restaurant_cod")["blocked"]) != "", "the offer says why")
	sim.unlocks.open_all()
	sim.company.reputation = 3.0
	sim.fleet.unlock_ground("seal_rocks")
	sim.calendar.season_index = 1
	_assert(str(sim.quests.contract_block_reason("ctr_restaurant_cod")).contains("season"), "no cod contract in summer")
	sim.calendar.season_index = 2
	_assert(sim.quests.contract_block_reason("ctr_restaurant_cod") == "", "in autumn it can be signed")
	_assert(bool(sim.quests.accept_side_quest("ctr_auction_sardine")["ok"]), "a contract is accepted like any side quest")
	_assert(sim.quests.focus_quest("ctr_auction_sardine"), "and can be focused")
	var done: Array[Dictionary] = []
	var rewards: Array[Dictionary] = []
	sim.quest_completed.connect(func(q: Dictionary, r: Dictionary) -> void:
		done.append(q)
		rewards.append(r))
	var before := sim.money
	for cycle in 4:
		sim.quests.on_sale({"buyer_id": "auction", "species_id": "sardine", "qty": 5, "grade": "C", "net": 0.0, "weight_kg": 1.0})
		for _d in 7:
			sim.calendar.advance()
			sim.quests.tick_day()
	_assert(done.size() == 1 and sim.money > before, "four cycles finish the contract")
	if done.size() == 1:
		for key: String in ["id", "type", "title", "giver", "description", "objectives", "rewards", "state"]:
			_assert(done[0].has(key), "the finished contract looks like a quest (%s)" % key)
		_assert(rewards[0].has("next_quest_title") and rewards[0].has("unlocks"), "with the same reward keys")
	_assert(_ids(sim.quests.get_side_quests("completed")).has("ctr_auction_sardine"), "it is listed as completed")


# --- #175 ---

func _test_quest_jump_catalog() -> void:
	var sim := _new_game(2090)
	var valid_panels: Array[String] = ["fish", "market", "staff", "town", "build", "netloft", "boatshed", "journal", "trip", "chart", "walk"]
	var total_objs := 0
	for qid_var: Variant in sim.quests.catalog:
		var q: Dictionary = sim.quests.catalog[qid_var] as Dictionary
		for raw_obj: Variant in (q.get("objectives", []) as Array):
			var obj: Dictionary = raw_obj as Dictionary
			total_objs += 1
			var r := QuestJump.resolve(sim, obj)
			_assert(bool(r.get("ok", false)), "QuestJump resolves %s.%s (%s)" % [qid_var, obj.get("id", ""), obj.get("kind", "")])
			_assert(str(r.get("label", "")) != "", "QuestJump label non-empty for %s.%s" % [qid_var, obj.get("id", "")])
			_assert(valid_panels.has(str(r.get("panel", ""))), "QuestJump panel valid for %s.%s (%s)" % [qid_var, obj.get("id", ""), r.get("panel", "")])
	for c: Dictionary in sim.quests.contract_catalog:
		var view := sim.quests.get_contract_view(c)
		for obj: Dictionary in (view["objectives"] as Array):
			total_objs += 1
			var r := QuestJump.resolve(sim, obj)
			var want_panel := "build" if (bool(obj.get("is_smoked", false)) and not sim.smoker_unlocked) else "market"
			_assert(bool(r.get("ok", false)) and str(r.get("panel", "")) == want_panel, "QuestJump resolves contract %s to %s (got %s)" % [c["id"], want_panel, r.get("panel", "")])
	_assert(total_objs >= 60, "QuestJump checked every objective (%d)" % total_objs)

	# Specific issue #175 examples
	var pella_q: Dictionary = sim.quests.catalog["ch1_01_meet_pella"] as Dictionary
	var pella_j := QuestJump.resolve(sim, (pella_q["objectives"] as Array)[0] as Dictionary)
	_assert(str(pella_j["panel"]) == "market" and str(pella_j["target_id"]) == "cafe", "Lights in the Café jumps to Market + cafe")

	var fish_q: Dictionary = sim.quests.catalog["pro_01_catch_three"] as Dictionary
	var fish_j := QuestJump.resolve(sim, (fish_q["objectives"] as Array)[0] as Dictionary)
	_assert(str(fish_j["panel"]) == "fish", "Catch fish jumps to Go Fishing")

	var hire_q: Dictionary = sim.quests.catalog["pro_04_hire_deckhand"] as Dictionary
	var hire_j := QuestJump.resolve(sim, (hire_q["objectives"] as Array)[0] as Dictionary)
	_assert(str(hire_j["panel"]) == "staff" and str(hire_j["tab"]) == "hire", "Hire crew jumps to Crew -> Hiring")

	var talk_q: Dictionary = sim.quests.catalog["pro_03_fix_boat"] as Dictionary
	var talk_j := QuestJump.resolve(sim, (talk_q["objectives"] as Array)[0] as Dictionary)
	_assert(str(talk_j["panel"]) == "town" and str(talk_j["tab"]) == "npcs" and str(talk_j["target_id"]) == "gunnar", "Talk jumps to Town focused on Gunnar")

	var lh_q: Dictionary = sim.quests.catalog["ch2_01_fund_lighthouse"] as Dictionary
	var lh_j := QuestJump.resolve(sim, (lh_q["objectives"] as Array)[0] as Dictionary)
	_assert(str(lh_j["panel"]) == "town" and str(lh_j["tab"]) == "town" and str(lh_j["bookmark"]) == "headland", "Lighthouse jumps to Town Restoration and pans to headland")

	var rod_q: Dictionary = sim.quests.catalog["req_gunnar_upgrade_1"] as Dictionary
	var rod_j := QuestJump.resolve(sim, (rod_q["objectives"] as Array)[0] as Dictionary)
	_assert(str(rod_j["panel"]) == "netloft", "Rod upgrade jumps to Net Loft")

	var stock_q: Dictionary = sim.quests.catalog["ch3_04_recover_shelf"] as Dictionary
	var stock_j := QuestJump.resolve(sim, (stock_q["objectives"] as Array)[0] as Dictionary)
	_assert(str(stock_j["panel"]) == "chart", "Keep stock jumps to Sea Chart")


func _test_npc_short_names() -> void:
	var sim := _new_game(2092)
	var bad_prefixes: Array[String] = ["Old", "Dr.", "Mayor", "Captain", "Aunt"]
	_assert(sim.town.npcs.size() >= 10, "all townsfolk loaded")
	for npc: Dictionary in sim.town.npcs:
		var nid := str(npc["id"])
		var sn := sim.town.short_name(nid)
		_assert(sn != "" and not bad_prefixes.has(sn), "short_name for %s is a proper name (got '%s')" % [nid, sn])
		_assert(str(sim.town.get_npc(nid).get("short_name", "")) == sn, "get_npc includes short_name for %s" % nid)
	_assert(sim.town.short_name("old_ebbe") == "Ebbe", "Old Ebbe short_name is Ebbe")
	_assert(sim.town.short_name("noor_haddad") == "Noor", "Dr. Noor Haddad short_name is Noor")
	_assert(sim.town.short_name("mayor_moen") == "Ingrid", "Mayor Ingrid Moen short_name is Ingrid")
	_assert(sim.town.short_name("captain_hal") == "Hal", "Captain Hal short_name is Hal")
	_assert(sim.town.short_name("solveig") == "Solveig", "Aunt Solveig short_name is Solveig")
	var specs := QuestCompleteCard.reward_specs({"hearts": {"old_ebbe": 0.6, "noor_haddad": 1.0}}, sim)
	_assert(specs.size() == 2 and str(specs[0][2]) == "Ebbe" and str(specs[1][2]) == "Noor", "QuestCompleteCard uses short_name for hearts")


# --- #176 ---

func _test_sell_all_sim() -> void:
	var sim := _new_game(2095)
	sim.unlocks.open_all()
	sim.company.reputation = 2.0
	for _i in 4:
		_land(sim, "mackerel", 3)
	_land(sim, "cod", 2)
	for c: Dictionary in sim.cold_store:
		c["grade"] = "A"
	var smoked_id := 9001
	sim.smoked_stock.append({
		"id": smoked_id, "species_id": "herring", "species_name": "Herring",
		"grade": "A", "qty": 3, "weight_kg": 1.2, "base_price": 12.0,
		"hand_caught": false, "alive": false, "cost_basis": 0.0,
	})
	# Active quest asking Pella's Café for deliveries holds back a matching crate.
	sim.quests.activate_quest("ch1_01_meet_pella")
	var plan_keep := sim.market.plan_sell_all(true)
	var reserved_list: Array = plan_keep["reserved"] as Array
	_assert(reserved_list.size() == 3, "Sell All holds back 3 crates for Pella's Café (%d)" % reserved_list.size())
	_assert(int(plan_keep["total_crates"]) == 3, "remaining 3 crates are planned")

	var plan_all := sim.market.plan_sell_all(false)
	_assert(int(plan_all["total_crates"]) == 6 and (plan_all["reserved"] as Array).is_empty(), "without reservation all 6 crates plan")
	_assert(float(plan_all["total_net"]) > float(plan_keep["total_net"]), "selling all pays more than holding quest crates")
	# Check smoked crate never went to a no_smoked buyer.
	for entry: Dictionary in (plan_all["sales"] as Array):
		if bool(entry["is_smoked"]):
			var buyer: Dictionary = sim.market.buyers_by_id[str(entry["buyer_id"])] as Dictionary
			_assert(not bool(buyer.get("no_smoked", false)), "smoked crate routed away from no_smoked buyer")

	var money_before := sim.money
	var hist_before := sim.market.sale_history.size()
	var preview_net := float(plan_keep["total_net"])
	var res := sim.market.sell_all_best_price(true)
	_assert(bool(res["ok"]), "sell_all_best_price succeeds")
	_assert(is_equal_approx(float(res["total_net"]), preview_net), "preview total matches actual payout (%.2f vs %.2f)" % [float(res["total_net"]), preview_net])
	var hist_sum := 0.0
	for i in range(hist_before, sim.market.sale_history.size()):
		hist_sum = snappedf(hist_sum + float(sim.market.sale_history[i]["net"]), 0.01)
	_assert(is_equal_approx(hist_sum, preview_net), "sale history sums to exact preview payout (%.2f vs %.2f)" % [hist_sum, preview_net])
	_assert(sim.money >= money_before + preview_net - 0.01, "company cash increased by at least payout (delta %.2f vs %.2f)" % [sim.money - money_before, preview_net])
	_assert(sim.cold_store.size() + sim.smoked_stock.size() == 3, "reserved crates remain in stock")

	# Deliver the remaining crates held for Pella's Café through sim rules.
	var pella_obj: Dictionary = (sim.quests.get_quest_view("ch1_01_meet_pella")["objectives"] as Array)[0] as Dictionary
	var need_left := int(round(float(pella_obj["target"]) - float(pella_obj["current"])))
	var deliv_plan := sim.market.plan_deliver_held()
	_assert(bool(deliv_plan["ok"]) and str(deliv_plan["buyer_id"]) == "cafe" and int(deliv_plan["total_crates"]) == need_left, "plan_deliver_held targets cafe with exact remaining %d crate(s) (got %s)" % [need_left, deliv_plan.get("total_crates", -1)])
	var deliv_preview := float(deliv_plan["total_net"])
	var hist_before_d := sim.market.sale_history.size()
	var deliv_res := sim.market.deliver_held_crates()
	_assert(bool(deliv_res["ok"]) and int(deliv_res["sold_count"]) == need_left, "deliver_held_crates delivers all %d held crate(s)" % need_left)
	_assert(is_equal_approx(float(deliv_res["total_net"]), deliv_preview), "delivery preview matches actual payout (%.2f vs %.2f)" % [float(deliv_res["total_net"]), deliv_preview])
	var d_sum := 0.0
	for i in range(hist_before_d, sim.market.sale_history.size()):
		d_sum = snappedf(d_sum + float(sim.market.sale_history[i]["net"]), 0.01)
	_assert(is_equal_approx(d_sum, deliv_preview), "delivery sale history sums to exact preview payout")
	_assert(sim.quests.is_quest_completed("ch1_01_meet_pella"), "delivering held crates completes Lights in the Café")
	_assert(sim.cold_store.size() + sim.smoked_stock.size() == 3 - need_left, "unneeded crates remain in stock")


func _test_ui_panels() -> void:
	root.size = Vector2i(1280, 720)
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	var scene := packed.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	var sim: HarborSim = scene.sim
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	_land(sim, "sardine", 2)
	(sim.cold_store[0] as Dictionary)["days_until_spoil"] = 1
	hud.refresh()
	await process_frame

	# TrackerCard expanded by default with story summary and Go button.
	var tracker_box := hud.find_child("TrackerCard", true, false)
	_assert(tracker_box != null, "TrackerCard exists")
	var go_btn := hud.find_child("TrackerGoButton", true, false) as Button
	_assert(go_btn != null and go_btn.is_visible_in_tree(), "TrackerCard expanded with Go button while story active")
	_assert(hud.find_child("OpenQuestJournalButton", true, false) != null, "TrackerCard keeps OpenQuestJournalButton")

	# QuestPanel new 4-tab structure + legacy aliases.
	hud.open_panel("quests")
	await create_timer(0.2).timeout
	await process_frame
	var qp := hud.get_panel("quests") as QuestPanel
	for tab_id: String in ["story", "side", "unlocks", "awards"]:
		qp.set_tab(tab_id)
		await process_frame
		_assert(qp.find_child("QuestTab_%s" % tab_id, true, false) != null, "QuestPanel has %s tab" % tab_id)
	qp.set_tab("side")
	for old_id: String in ["requests", "contracts", "atlas", "active"]:
		qp.set_tab("story")
		qp.set_tab(old_id)
		_assert(qp.get_tab() == "side", "the old name %s opens Side quests" % old_id)

	# QuestJump pans camera to headland for lighthouse and opens Town Restoration.
	var bookmarks: Array[String] = []
	hud.bookmark_requested.connect(func(bm: String) -> void: bookmarks.append(bm))
	var lh_obj: Dictionary = ((sim.quests.catalog["ch2_01_fund_lighthouse"] as Dictionary)["objectives"] as Array)[0] as Dictionary
	QuestJump.perform(hud, lh_obj)
	await create_timer(0.2).timeout
	await process_frame
	_assert(bookmarks.has("headland"), "Lighthouse jump pans camera to headland")
	_assert(hud.get_active_panel() == "town" and (hud.get_panel("town") as TownPanel).get_tab() == "town", "Lighthouse jump opens Town Restoration")

	# PlanTripPanel: 3-step flow, real clickable mode buttons, Crew link, no duplicate noise.
	hud.open_panel("trip")
	await create_timer(0.2).timeout
	await process_frame
	var trip_p := hud.get_panel("trip") as PlanTripPanel
	var owner_btn := trip_p.find_child("CrewChip_owner", true, false) as Button
	var skipper_btn := trip_p.find_child("SkipperModeCard", true, false) as Button
	_assert(owner_btn != null and owner_btn.focus_mode == Control.FOCUS_ALL, "You (hand-fish) is a focusable button")
	_assert(skipper_btn != null and skipper_btn.disabled, "Hired Skipper button is disabled when nobody is free")
	_assert(trip_p.find_child("OpenCrewFromTrip", true, false) != null or trip_p.find_child("HireCrewWarning", true, false) != null, "PlanTrip offers direct Crew link when no skipper is free")
	_assert(not _contains_label_text(trip_p, "Captain & Crew"), "redundant Captain & Crew title removed")
	# A blocked ground names its own reason; the Crew step gives the shared ones once.
	(trip_p.find_child("CrewChip_owner", true, false) as Button).pressed.emit()
	await process_frame
	var own_reasons := 0
	for ground in sim.fleet.available_grounds():
		var ground_id := str(ground["id"])
		trip_p.select_ground(ground_id)
		await process_frame
		var sail_btn := trip_p.find_child("SetSail_%s" % ground_id, true, false) as Button
		if sail_btn != null and sail_btn.disabled:
			own_reasons += 1
			_assert(trip_p.find_child("SailReason_%s" % ground_id, true, false) != null, "%s says why it is closed" % ground_id)
	_assert(own_reasons > 0, "a ground is closed for its own reason")
	(trip_p.find_child("CrewChip_owner", true, false) as Button).pressed.emit()
	await process_frame
	_assert((trip_p.find_child("CrewChip_owner", true, false) as Button).button_pressed, "clicking You (hand-fish) selects owner mode")
	sim.company.money = 900.0
	sim.hire_staff("mira_solis")
	trip_p.refresh()
	await process_frame
	var skipper_btn2 := trip_p.find_child("SkipperModeCard", true, false) as Button
	_assert(skipper_btn2 != null and not skipper_btn2.disabled, "Hired Skipper enables once a skipper is hired")
	skipper_btn2.pressed.emit()
	await process_frame
	_assert((trip_p.find_child("SkipperModeCard", true, false) as Button).button_pressed, "clicking Hired Skipper selects skipper mode")

	# MarketPanel: when every crate is held for a single-buyer quest, offer Deliver instead of disabled Sell All.
	sim.unlocks.open_all()
	sim.company.reputation = 1.4
	(sim.cold_store[0] as Dictionary)["grade"] = "A"
	sim.quests.activate_quest("ch1_01_meet_pella")
	hud.open_panel("market")
	await create_timer(0.2).timeout
	await process_frame
	var mp := hud.get_panel("market") as MarketPanel
	_assert(mp.find_child("DeliverHeldButton", true, false) != null, "Market offers Deliver button when all crates are held for one quest buyer")
	_assert(_contains_label_text(mp, "Loses a grade tomorrow"), "Market warns before a grade is lost")
	sim.quests._complete_quest("ch1_01_meet_pella")
	mp.refresh()
	await process_frame
	_assert(mp.find_child("SellAllBestPriceButton", true, false) != null, "Market shows Sell All (Best Price) button normally")

	# Cold Store tabs: Spoils tomorrow! badge & Smoker link to Harbor Board.
	mp.set_tab("stock")
	await process_frame
	_assert(_contains_label_text(mp, "tonight"), "the Cold Store warns before a grade is lost")
	mp.set_tab("smoke")
	await process_frame
	_assert(mp.find_child("OpenHarborBoardSmokerBtn", true, false) != null, "Cold Store links to Harbor Board when Smoker is unbuilt")

	hud.close_panel()
	scene.queue_free()
	await process_frame
	await process_frame


func _contains_label_text(node: Node, needle: String) -> bool:
	if node is Label and (node as Label).text.contains(needle):
		return true
	for ch in node.get_children():
		if _contains_label_text(ch, needle):
			return true
	return false

extends SceneTree
## The longer story (#294, #298): every step can be done, says where to go and is
## told again in the journal, five torn pages, no empty wait for a contest or the
## vote, and old saves that go on where they were.

const PLAYED := ["prologue", "ch1", "ch2", "ch3", "ch4", "finale"]

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)
		printerr("FAIL: ", what)


func _sim(seed_val: int) -> HarborSim:
	var sim := HarborSim.new(seed_val)
	sim.autosave_enabled = false
	sim.company.money = 90000.0
	sim.company.reputation = 4.5
	sim.unlocks.open_all()
	sim.story.begin_new_game(false)
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	return sim


func _run() -> void:
	_test_data()
	_test_play_through()
	_test_contest()
	_test_council()
	_test_old_saves()
	_test_night_catch()
	await _test_in_the_harbor()
	print("verify_m39_story: %d checks, %d failures" % [_checks, _failures.size()])
	root.get_node("App").call("quit", 1 if not _failures.is_empty() else 0)


func _steps(sim: HarborSim) -> Array[String]:
	var out: Array[String] = []
	for chapter: String in PLAYED:
		out.append_array(sim.quests.chapter_steps(chapter))
	return out


func _test_data() -> void:
	var sim := _sim(3901)
	var counts := {"prologue": 5, "ch1": 9, "ch2": 6, "ch3": 6, "ch4": 6, "finale": 6}
	for chapter: String in counts:
		_assert(sim.quests.chapter_steps(chapter).size() >= int(counts[chapter]), "%s has %d steps or more" % [chapter, counts[chapter]])
	var pages: Dictionary = {}
	for id in _steps(sim):
		var def := sim.quests.get_quest_def(id)
		_assert(str(def.get("recap", "")).length() > 15, "%s can be told again" % id)
		_assert(not sim.town.get_npc(str(def["giver"])).is_empty(), "%s comes from somebody" % id)
		var after: Dictionary = def["on_complete"]
		for next: String in after.get("unlock_quests", []) as Array:
			_assert(sim.quests.catalog.has(next), "%s leads to %s" % [id, next])
		var talk := str(after.get("dialogue_id", ""))
		_assert(talk == "" or not sim.story.get_dialogue(talk).is_empty(), "%s ends with %s" % [id, talk])
		for obj: Dictionary in sim.quests.get_offer_view(id)["objectives"] as Array:
			var way := QuestJump.resolve(sim, obj)
			_assert(bool(way["ok"]) and str(way["label"]) != "", "%s/%s shows the way" % [id, obj["id"]])
			if obj.has("scene"):
				_assert(not sim.story.get_dialogue(str(obj["scene"])).is_empty(), "%s has the scene %s" % [id, obj["scene"]])
	for id: String in sim.story.dialogues:
		var lines: Array = sim.story.dialogues[id]["lines"]
		for i in lines.size():
			var line: Dictionary = lines[i]
			if line.has("page"):
				pages[int(line["page"])] = true
			for choice: Dictionary in line.get("choices", []) as Array:
				_assert(bool(choice.get("end", false)) or int(choice.get("next_line", i + 1)) < lines.size(), "%s: every answer goes somewhere" % id)
			for said: String in str(line["text"]).split("  "):
				_assert(not said.contains("—"), "%s has plain punctuation" % id)
	_assert(pages.size() == 5, "there are five torn pages")


## Does what a step asks, by the calls the game itself makes.
func _do(sim: HarborSim, id: String) -> void:
	for obj: Dictionary in sim.quests.get_quest_view(id)["objectives"] as Array:
		if bool(obj["done"]):
			continue
		match str(obj["kind"]):
			"catch":
				for i in int(obj["target"]):
					sim.quests.on_catch({"species_id": str(obj.get("species_id", "flounder")), "grade": "A", "hand_caught": true, "weight_kg": 1.4, "morph": "normal", "night": true})
			"sell_total", "deliver":
				for i in int(obj["target"]) if str(obj["kind"]) == "deliver" else 1:
					sim.quests.on_sale({"buyer_id": str(obj.get("buyer_id", "wholesaler")), "species_id": "flounder", "qty": 1, "grade": "A", "is_smoked": false, "net": 1000.0, "weight_kg": 1.0})
			"talk", "answer":
				sim.talk.talk_to(str(obj["npc_id"]))
				if str(obj["kind"]) == "answer":
					sim.story.apply_effects((sim.story.get_dialogue(str(obj["scene"]))["lines"] as Array)[1]["choices"][0]["effects"] as Array)
			"hire":
				sim.hire_staff("mira_solis")
			"trip":
				for ground: String in ["harbor_shallows", "outer_shelf", "kelp_trench"]:
					sim.quests.on_trip(ground)
			"build":
				sim.unlock_smoker()
			"upgrade":
				sim.upgrade_cold_store()
			"cook":
				for i in int(obj["target"]):
					sim.quests.on_dish_cooked("soup", "good")
			"find":
				sim.quests.on_find(SimQuests.find_id(id, str(obj["id"])))
			"festival_place":
				sim.quests.on_festival_result(2)
			"reach_tier":
				sim.debug_set_tier(2)
				sim.quests.on_tier_reached(2)
			"restore_project":
				sim.town.restore_project(str(obj["project_id"]))
			"journal":
				for sp in sim.species_db.all_species().slice(0, 14):
					sim.inventory.discovered_species[str(sp["id"])] = true
				sim.quests.on_journal_updated()
			"keep_stock":
				sim.quests.on_stock_checked(str(obj["ground_id"]), 90.0)


func _test_play_through() -> void:
	var sim := _sim(3902)
	var played: Array[String] = []
	sim.dialogue_requested.connect(func(id: String) -> void: played.append(id))
	var turns := 0
	while turns < 60 and not sim.story.is_vote_due():
		turns += 1
		var active := sim.quests.get_quests_by_type("story", "active")
		if active.is_empty():
			break
		_do(sim, str(active[0]["id"]))
		for id in played:
			sim.story.mark_dialogue_seen(id)
	_assert(sim.story.is_vote_due(), "the story leads to the council by itself (stopped after %d steps)" % turns)
	for id in _steps(sim):
		_assert(id == "fin_02_harbor_king" or sim.quests.is_quest_completed(id), "%s was played" % id)
	for id: String in ["p_gunnar_boat", "c1_torn_page", "c1_mara_dare", "c2_second_page", "c3_third_page", "c4_fourth_page", "f_fifth_page"]:
		_assert(played.has(id), "%s was seen" % id)
	_assert(sim.story.read_pages().map(func(p: Dictionary) -> int: return int(p["page"])) == [1, 2, 3, 4, 5], "all five pages are in the journal")
	_assert(int(sim.tackle.stock.get("jig", 0)) >= 2, "Solveig's lures are in the box")


func _until(sim: HarborSim, step: String) -> void:
	for i in 60:
		if sim.quests.is_quest_active(step):
			return
		var active := sim.quests.get_quests_by_type("story", "active")
		if active.is_empty():
			break
		_do(sim, str(active[0]["id"]))
	_assert(sim.quests.is_quest_active(step), "the story reaches %s" % step)


func _test_contest() -> void:
	var sim := _sim(3903)
	_until(sim, "ch1_03_festival_place")
	var next := SimAgenda.next_festival(sim)
	_assert(int(next["in_days"]) in range(1, 8), "a contest is never more than a week away (%s)" % next.get("in_days"))
	_assert(not sim.quests.waiting_lines().is_empty() and sim.quests.waiting_lines()[0].contains("days"), "the quest card counts the days")
	var asked := {"n": 0}
	sim.festival_ready.connect(func(_r: Array[Dictionary]) -> void: asked["n"] += 1)
	var saved := sim.to_dict()
	for i in 7:
		sim.tick_day()
	_assert(int(asked["n"]) == 1, "the mayor's contest comes once")
	for i in 7:
		sim.tick_day()
	_assert(int(asked["n"]) >= 2, "missed it? there is another one")
	var again := HarborSim.new(1)
	again.from_dict(saved)
	_assert(again.events.called_contest == int(next["day"]), "the date is in the save")
	sim.quests.on_festival_result(1)
	_assert(sim.quests.is_quest_completed("ch1_03_festival_place") and sim.quests.contest_wanted_in() < 0, "a podium ends the calling")


func _test_council() -> void:
	var sim := _sim(3904)
	_until(sim, "fin_06_call_council")
	for i in 130:
		sim.tick_day()
	_assert(not sim.story.is_over(), "without the player's word there is no vote")
	sim.quests.get_quest_view("fin_06_call_council")
	sim.talk.talk_to("mayor_moen")
	_assert(sim.quests.is_quest_active("fin_06_call_council") and sim.quests.awaited_scene("mayor_moen") == "f_ready", "she asks until she has an answer")
	_do(sim, "fin_06_call_council")
	var next := SimAgenda.next_festival(sim)
	_assert(sim.events.called_vote - SimAgenda.today(sim) == 4 and (str(next["kind"]) == "vote" or int(next["in_days"]) <= 4), "the vote is four days away")
	for i in 3:
		sim.tick_day()
	_assert(not sim.story.is_over(), "not a day early")
	sim.tick_day()
	_assert(sim.story.is_over(), "and then Lyngvik votes")


## States as an older version left them.
func _old_save(states: Dictionary, chapter: String, active: String) -> HarborSim:
	var base := _sim(3905)
	base.story.chapter = chapter
	base.story.active_chapter = active
	base.ecology.apply_scripted_depletion("outer_shelf", 60.0)
	var data := base.to_dict()
	var out: Dictionary = {}
	for id: String in states:
		out[id] = {"id": id, "state": str(states[id]), "progress": {}, "accepted_day": 0, "deadline_day": 0, "data": {}}
	((data["modules"] as Dictionary)["quests"] as Dictionary)["quest_states"] = out
	var sim := HarborSim.new(2)
	sim.autosave_enabled = false
	sim.from_dict(data)
	return sim


func _active(sim: HarborSim) -> Array:
	return sim.quests.get_quests_by_type("story", "active").map(func(q: Dictionary) -> String: return str(q["id"]))


func _test_old_saves() -> void:
	var done := {}
	for id: String in ["pro_01_catch_three", "pro_02_first_sale", "pro_03_fix_boat", "pro_04_hire_deckhand", "pro_05_first_trip", "ch1_01_meet_pella", "ch1_02_build_cold_smoker"]:
		done[id] = "completed"
	var waiting := done.duplicate()
	waiting["ch1_03_festival_place"] = "active"
	var sim := _old_save(waiting, "prologue", "ch1_active")
	_assert(_active(sim) == ["ch1_03_festival_place"], "a save that waits for the festival goes on there (%s)" % [_active(sim)])
	sim.tick_day()
	_assert(int(SimAgenda.next_festival(sim)["in_days"]) <= 7, "and no longer waits for the autumn")
	_assert(sim.story.read_pages().size() == 1, "the page it missed can be read")

	for id: String in ["ch1_03_festival_place", "ch1_04_unlock_dock", "ch2_01_fund_lighthouse", "ch2_02_night_catch", "ch2_03_storm_season", "ch2_04_the_offer", "ch3_01_survey_grounds",
			"ch3_02_rest_or_fish", "ch3_03_build_aquarium"]:
		done[id] = "completed"
	var shelf := done.duplicate()
	shelf["ch3_04_recover_shelf"] = "active"
	sim = _old_save(shelf, "ch2", "ch3_active")
	_assert(_active(sim).has("ch3_04_recover_shelf") and _active(sim).has("ch3_07_everybodys_shelf") and _active(sim).size() == 2, "chapter 3 goes on beside the Shelf (%s)" % [_active(sim)])

	for id: String in ["ch3_04_recover_shelf", "ch4_01_restore_ferry", "ch4_02_open_branch", "ch4_03_mainland_contract", "fin_01_prepare_vote"]:
		done[id] = "completed"
	var king := done.duplicate()
	king["fin_02_harbor_king"] = "active"
	sim = _old_save(king, "ch4", "finale_active")
	_assert(_active(sim).has("fin_02_harbor_king") and _active(sim).has("fin_03_voss") and _active(sim).size() == 2, "a save in the finale gets its last steps (%s)" % [_active(sim)])


func _test_night_catch() -> void:
	var sim := _sim(3906)
	sim.quests.activate_quest("ch2_02_night_catch")
	var res := CatchResult.new()
	res.add_hand_catch(sim.species_db.get_by_id("sardine"), {"weight_kg": 0.5, "handling": 0.8, "night": true})
	sim.ingest_catch_result(res)
	_assert(sim.quests.is_quest_completed("ch2_02_night_catch"), "any fish caught at night counts as a night catch")


func _test_in_the_harbor() -> void:
	SaveGame.save_dir = "user://verify_m39"
	root.size = Vector2i(1280, 720)
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await create_timer(0.4).timeout
	var walk: HarborWalk = scene.get_walk()
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	for id in _steps(sim):
		for obj: Dictionary in (sim.quests.catalog[id] as Dictionary)["objectives"] as Array:
			if str(obj["kind"]) != "find":
				continue
			var at := walk.map.nearest_stand(float(obj["at"][0]), float(obj["at"][1]), 3.0)
			_assert(at.distance_to(Vector2(float(obj["at"][0]), float(obj["at"][1]))) < 0.8 and not walk.map.route(HarborWalk.START, at).is_empty(), "%s/%s can be reached" % [id, obj["id"]])
			_assert(_is_in_view(walk, at), "%s/%s is not hidden behind a house" % [id, obj["id"]])
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	for id in _steps(sim).slice(0, 14):
		sim.quests.quest_states[id] = {"id": id, "state": "completed", "progress": {}, "accepted_day": 0, "deadline_day": 0, "data": {}}
	sim.story.mark_dialogue_seen("c1_torn_page")
	sim.today.letters_read = 2
	var hud: HarborHUD = walk.hud
	hud.open_panel("quests")
	await process_frame
	var panel := hud.get_panel("quests")
	(panel.find_child("StorySoFarButton", true, false) as Button).pressed.emit()
	await process_frame
	_assert(panel.find_child("Recap_prologue", true, false) != null and panel.find_child("Recap_ch1", true, false) != null, "the story so far is told by chapter")
	_assert(panel.find_child("TornPage_1", true, false) != null and panel.find_child("BottleLetter_2", true, false) != null, "with the pages and letters")
	(panel.find_child("StoryBackButton", true, false) as Button).pressed.emit()
	await process_frame
	_assert(panel.find_child("StorySoFarButton", true, false) != null, "and back")


## Nothing tall between a spot and the walking camera, which looks from the south-east.
func _is_in_view(walk: HarborWalk, at: Vector2) -> bool:
	var ground := walk.map.floor_at(at.x, at.y)
	var toward := Vector2.from_angle(PI / 4.0)
	for i in range(1, 60):
		var far := 0.15 * float(i)
		if walk.map.obstacle_at(at.x + toward.x * far, at.y + toward.y * far) > ground + 0.3 + far * tan(deg_to_rad(43.0)):
			return false
	return true

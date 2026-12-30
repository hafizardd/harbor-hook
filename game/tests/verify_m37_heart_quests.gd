extends SceneTree
## People ask in person (#305) and tell a story of their own at 3 and 4 hearts (#306).

var _failures: Array[String] = []
var _checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)
		printerr("FAIL: ", what)


func _run() -> void:
	SaveGame.save_dir = "user://verify_m37_saves"
	_test_data()
	_test_hand_over()
	_test_every_story()
	await _test_in_the_harbor()
	print("verify_m37_heart_quests: %d checks, %d failures" % [_checks, _failures.size()])
	root.get_node("App").call("quit", 1 if not _failures.is_empty() else 0)


func _sim() -> HarborSim:
	var sim := HarborSim.new()
	sim.autosave_enabled = false
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	sim.unlocks.open_all()
	sim.company.reputation = 3.0
	sim.town.set_project_open("pella_cafe", true)
	for npc in sim.town.get_npcs():
		sim.town.npc_met[npc["id"]] = true
		sim.story.mark_dialogue_seen(str(npc["default_dialogue"]))
	return sim


func _test_data() -> void:
	var sim := _sim()
	var hearts := 0
	for qid: String in sim.quests.catalog:
		var def: Dictionary = sim.quests.catalog[qid]
		match str(def["type"]):
			"request":
				_assert(str(def.get("ask", "")).length() > 20, "%s is asked in the person's own words" % qid)
			"heart":
				hearts += 1
				_assert(not sim.story.get_dialogue(str(def["ask_dialogue"])).is_empty(), "%s has an opening scene" % qid)
				for obj: Dictionary in def["objectives"] as Array:
					if obj.has("dialogue_id"):
						_assert(not sim.story.get_dialogue(str(obj["dialogue_id"])).is_empty(), "%s has the scene %s" % [qid, obj["dialogue_id"]])
	_assert(hearts == 18, "two stories for each of the nine (%d)" % hearts)


func _test_hand_over() -> void:
	var sim := _sim()
	sim.quests.board_offers.clear()
	_assert(sim.talk.mark_of("pella") == "", "nothing to ask, no mark")
	sim.quests._post_offer("req_pella_mackerel_1", sim.quests.get_quest_def("req_pella_mackerel_1"), {})
	_assert(sim.talk.mark_of("pella") == "ask", "a request on the board shows over the person's head")
	var ask := sim.talk.ask_dialogue("pella")
	var choices: Array = ((ask["lines"] as Array)[-1] as Dictionary)["choices"]
	sim.story.apply_effects((choices[1] as Dictionary)["effects"])
	_assert(sim.talk.mark_of("pella") == "", "not now: no mark for today")
	sim.calendar.total_days += 1
	_assert(sim.talk.mark_of("pella") == "ask", "and they ask again the day after")
	sim.story.apply_effects((choices[0] as Dictionary)["effects"])
	_assert(sim.quests.is_quest_active("req_pella_mackerel_1") and sim.talk.mark_of("pella") == "", "saying yes takes the request")
	sim.home.inventory.cold_store.clear()
	sim.home.inventory.cold_store.append({"id": 9001, "species_id": "mackerel", "species_name": "Mackerel", "qty": 5, "grade": "B", "weight_kg": 2.5, "base_price": 10.0, "days_in_grade": 0})
	_assert(sim.talk.mark_of("pella") == "ready", "the fish they wait for is in the Cold Store")
	var before := sim.company.money
	var talk := sim.talk.town_dialogue("pella")
	var give: Dictionary = (((talk["lines"] as Array)[0] as Dictionary)["choices"] as Array)[0]
	sim.story.apply_effects(give["effects"])
	_assert(sim.quests.is_quest_completed("req_pella_mackerel_1"), "handing it over finishes the request")
	_assert(int(sim.home.inventory.cold_store[0]["qty"]) == 2, "only what was asked for is taken")
	_assert(sim.company.money > before + 85.0, "the fish is paid for besides the reward ($%.0f)" % (sim.company.money - before))


## Plays all eighteen the way a player does: talk, look, fetch, cook, catch, talk.
func _test_every_story() -> void:
	var sim := _sim()
	var scenes: Array[String] = []
	sim.dialogue_requested.connect(func(id: String) -> void: scenes.append(id))
	for npc in sim.town.get_npcs():
		var id := str(npc["id"])
		sim.quests.board_offers.clear()
		sim.town.npc_hearts[id] = 2.9
		_assert(sim.quests.next_heart_quest(id) == "", "%s says nothing at 2 hearts" % id)
		for need: int in SimQuests.HEART_STEPS:
			sim.town.npc_hearts[id] = float(need)
			var qid := "heart_%s_%d" % [id, need]
			_assert(sim.quests.next_heart_quest(id) == qid, "%s is offered" % qid)
			sim.talk.talk_to(id)
			var asked: Dictionary = (sim.story.get_dialogue(SimTalk.TALK_ID)["lines"] as Array)[-1]
			sim.story.apply_effects(((asked["choices"] as Array)[0] as Dictionary)["effects"])
			_assert(sim.quests.is_quest_active(qid), "%s starts with a yes" % qid)
			var money := sim.company.money
			for obj: Dictionary in sim.quests.get_quest_def(qid)["objectives"] as Array:
				_assert(sim.quests.is_quest_active(qid), "%s goes on until its last step" % qid)
				match str(obj["kind"]):
					"find":
						_assert(sim.quests.on_find(SimQuests.find_id(qid, str(obj["id"]))), "%s: %s" % [qid, obj["label"]])
					"talk":
						if bool(obj.get("last", false)):
							_assert(sim.talk.mark_of(id) == "ready", "%s waits for you" % id)
						sim.talk.talk_to(str(obj["npc_id"]))
						_assert(scenes[-1] == str(obj["dialogue_id"]), "%s plays %s" % [qid, obj["dialogue_id"]])
					"cook":
						for i in int(obj["target"]):
							sim.quests.on_dish_cooked("fish_soup", "good")
					"catch":
						for i in int(obj["target"]):
							sim.quests.on_catch({"species_id": "cod", "grade": "A", "hand_caught": true, "night": true, "weight_kg": 1.0})
			_assert(sim.quests.is_quest_completed(qid), "%s is finished" % qid)
			_assert(sim.company.money > money, "%s says thanks" % qid)
			_assert(sim.quests.next_heart_quest(id) == "", "the next story waits for another day")
			sim.calendar.total_days += 1
	var copy := _sim()
	copy.talk.from_dict(sim.talk.to_dict())
	_assert(copy.talk.later == sim.talk.later, "who was told to wait is saved")


func _test_in_the_harbor() -> void:
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await create_timer(0.4).timeout
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	var walk: HarborWalk = scene.get_walk()
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	# Everything to be found lies where one can stand and walk to.
	for qid: String in sim.quests.catalog:
		for obj: Dictionary in sim.quests.catalog[qid]["objectives"] as Array:
			if str(obj["kind"]) == "find":
				var raw: Array = obj["at"]
				var want := Vector2(float(raw[0]), float(raw[1]))
				var at := walk.map.nearest_stand(want.x, want.y, 3.0)
				_assert(at != Vector2.INF and at.distance_to(want) < 0.8, "%s/%s lies in the open (%s, nearest %s)" % [qid, obj["id"], want, at])
				_assert(at != Vector2.INF and not walk.map.route(HarborWalk.START, at).is_empty(), "%s/%s can be reached" % [qid, obj["id"]])
	sim.quests.activate_quest("heart_pella_3")
	await create_timer(0.1).timeout
	_assert(_quest_finds(walk).size() == 1, "the letter lies there")
	var button := QuestJump.resolve(sim, QuestJump.first_open_objective(sim.quests.get_quest_view("heart_pella_3")))
	_assert(str(button["target_id"]) == "find:heart_pella_3:o0", "the quest card leads there")
	walk.go_and_use(str(button["target_id"]))
	_assert(walk.is_on_foot() and walk.walker.is_on_route(), "and you walk")
	walk.walker.place(Vector2(12.5, -12.4))
	await create_timer(0.1).timeout
	walk.use(_quest_finds(walk)[0])
	await create_timer(0.1).timeout
	_assert(_quest_finds(walk).is_empty() and float(sim.quests.quest_states["heart_pella_3"]["progress"]["o0"]) == 1.0, "picked up")

	# Somebody with a question comes over.
	sim.quests.board_offers.clear()
	sim.quests._post_offer("req_moen_sales_1", sim.quests.get_quest_def("req_moen_sales_1"), {})
	sim.town.npc_met["mayor_moen"] = true
	sim.story.mark_dialogue_seen("moen_chat")
	walk.time_of_day.set_time(0.40)
	await create_timer(0.2).timeout
	walk.walker.place(walk.folk.spot_of("mayor_moen") + Vector2(-1.5, 3.2))
	walk._refresh_marks()
	walk._roam_t = HarborWalk.VISIT_AFTER
	var came := false
	for i in 200:
		await create_timer(0.05).timeout
		if walk.hud.is_story_playing():
			came = true
			break
	_assert(came and walk._talking == "npc:mayor_moen", "Ingrid comes over and asks (%s)" % walk._talking)
	scene.queue_free()
	await process_frame


## Without the things that lie about just for today (#300).
func _quest_finds(walk: HarborWalk) -> Array[Dictionary]:
	return walk.finds.list().filter(func(t: Dictionary) -> bool: return str(t["id"]).begins_with("find:"))

extends SceneTree
## The calendar (#291) and season goals (#295).

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)
		printerr("FAIL: ", what)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _run() -> void:
	SaveGame.save_dir = "user://m34_saves"
	SaveGame.legacy_v1_path = "user://m34_saves/none_v1.json"
	_test_agenda()
	_test_birthday()
	_test_ambitions()
	await _test_scene()
	if _failures.is_empty():
		print("M34_CALENDAR_OK (%d checks)" % _checks)
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _sim(rng_seed: int = 7) -> HarborSim:
	var sim := HarborSim.new(rng_seed)
	sim.autosave_enabled = false
	return sim


func _kinds(list: Array[Dictionary]) -> Array:
	return list.map(func(it: Dictionary) -> String: return str(it["kind"]))


func _test_agenda() -> void:
	var sim := _sim()
	sim.story.begin_new_game(false)
	_assert(SimAgenda.today(sim) == 0 and SimAgenda.date_of(0) == [1, 0, 1], "day one is day 0")
	for n: int in [0, 29, 30, 119, 120, 454]:
		var d := SimAgenda.date_of(n)
		_assert(SimAgenda.day_number(d[0], d[1], d[2]) == n, "day %d survives the round trip" % n)
	var fest_day := SimAgenda.day_number(1, 2, 15)
	_assert(_kinds(SimAgenda.items(sim, fest_day, fest_day)).has("festival"), "the Harbor Festival is on Autumn 15")
	var next := SimAgenda.next_festival(sim)
	_assert(int(next["day"]) == int(next["in_days"]) and int(next["in_days"]) > 0, "the next festival counts down from today")
	sim.quests.activate_quest(SimStory.FINALE_QUEST)
	_assert(_kinds(SimAgenda.items(sim, fest_day, fest_day)).has("festival"), "the festival stays a festival in the Finale")
	sim.events.call_council(4)
	_assert(_kinds(SimAgenda.items(sim, 4, 4)).has("vote"), "a called council is on the calendar")
	_assert(not _kinds(SimAgenda.items(sim, fest_day + 120, fest_day + 120)).has("vote"), "and only once")
	sim.quests.refresh_board(true)
	var offer := sim.quests.get_board_offers()[0]
	sim.quests.accept_board_offer(str(offer["id"]))
	var view := sim.quests.get_quest_view(str(offer["id"]))
	var due := int(view["days_left"])
	_assert(SimAgenda.items(sim, due, due).any(func(it: Dictionary) -> bool: return str(it["title"]) == str(view["title"])), "an accepted request shows on its last day")
	for npc: Dictionary in sim.town.get_npcs(false):
		_assert((npc.get("birthday", []) as Array).size() == 2, "%s has a birthday" % str(npc["id"]))


func _test_birthday() -> void:
	var gains: Array[float] = []
	for day: int in [11, 12]:
		var sim := _sim()
		sim.calendar.day_of_season = day
		sim.home.inventory.cold_store.append({"id": 900, "species_id": "sardine", "species_name": "Sardine", "qty": 2, "weight_kg": 1.0, "grade": "B",
			"morph": "", "days_in_store": 0, "days_until_spoil": 5, "base_price": 8, "hand_caught": false, "alive": false, "cost_basis": 0.0})
		gains.append(float(sim.town.gift_fish("pella", 900)["delta"]))
	_assert(is_equal_approx(gains[1], gains[0] * 3.0), "a birthday gift counts three times")


func _test_ambitions() -> void:
	var sim := _sim()
	sim.story.begin_new_game(false)
	var offers := sim.ambitions.get_offers()
	var paths := offers.map(func(o: Dictionary) -> String: return str(o["path"]))
	_assert(offers.size() == 3 and paths == ["angler", "trader", "neighbour"], "three goals, one for each kind of player")
	_assert(str(sim.ambitions.get_offers()) == str(offers), "the offers stay the same while the season lasts")
	_assert(not offers.any(func(o: Dictionary) -> bool: return str(o["id"]) in ["dishes", "trips"]), "nothing a new harbor cannot do")
	# The angler's goal, whichever came up, is swapped for a fixed one to test the steps.
	sim.ambitions.offered = [{"id": "hand_fish", "steps": [2.0, 4.0, 6.0]}]
	sim.quests.stats["hand_catches"] = 5
	_assert(bool(sim.ambitions.choose("hand_fish")["ok"]) and not bool(sim.ambitions.choose("hand_fish")["ok"]), "one goal a season")
	_assert(float(sim.ambitions.get_current()["current"]) == 0.0, "earlier catches do not count")
	var money := sim.money
	sim.quests.stats["hand_catches"] = 9
	sim.quests.check_milestones()
	_assert(int(sim.ambitions.get_current()["reached"]) == 2 and sim.money >= money + 180.0, "bronze and silver pay at once")
	var copy := _sim()
	copy.from_dict(sim.to_dict())
	_assert(str(copy.ambitions.get_current()) == str(sim.ambitions.get_current()), "the goal survives a save")
	sim.ambitions.check()
	var after := sim.money
	sim.ambitions.check()
	_assert(sim.money == after, "no step pays twice")
	for i in 30:
		sim.tick_day()
	_assert(sim.ambitions.medals.size() == 1 and int(sim.ambitions.medals[0]["reached"]) >= 2, "the medal goes on the shelf when the season ends")
	_assert(sim.ambitions.needs_choice() and not sim.ambitions.get_offers().any(func(o: Dictionary) -> bool: return str(o["id"]) == "hand_fish"), "new goals, not the same one again")


func _test_scene() -> void:
	root.size = Vector2i(1280, 720)
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate() as Node3D
	root.add_child(scene)
	await _frames(4)
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	var sim := scene.get("sim") as HarborSim
	sim.autosave_enabled = false
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	await _frames(2)
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_Y
		ev.physical_keycode = KEY_Y
		ev.pressed = down
		root.push_input(ev)
	await _frames(3)
	_assert(hud.get_active_panel() == "calendar", "Y opens the calendar")
	var panel := hud.get_panel("calendar") as CalendarPanel
	_assert(panel.find_child("CalendarGrid", true, false).get_child_count() == 30, "thirty days on a page")
	_assert(panel.get_global_rect().end.y <= 720.0, "the calendar fits 1280x720")
	panel.turn_page(2)
	await _frames(2)
	(panel.find_child("Day_15", true, false) as Button).pressed.emit()
	await _frames(2)
	var titles := panel.find_children("*", "Label", true, false).map(func(l: Node) -> String: return (l as Label).text)
	_assert(titles.has("Harbor Festival"), "Autumn 15 names the festival")
	hud.get_modal().show_season_goals()
	await _frames(2)
	var cards := hud.get_modal().find_children("Goal_*", "", true, false)
	_assert(cards.size() == 3, "three goal cards")
	if not cards.is_empty():
		(cards[0] as Button).pressed.emit()
	await _frames(2)
	_assert(not sim.ambitions.get_current().is_empty() and hud.find_child("TrackerGoal", true, false) != null, "the chosen goal shows on the quest card")
	scene.queue_free()
	await _frames(3)

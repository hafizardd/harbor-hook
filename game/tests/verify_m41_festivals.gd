extends SceneTree
## The four festivals (#307): dates, words, the race, the fire, the lanterns, and
## the dressed places in the harbor.

var _failures := PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)
		push_error("FAIL: " + what)


func _run() -> void:
	_test_dates()
	_test_race()
	_test_fire()
	_test_lanterns()
	_test_contest_and_words()
	await _test_harbor()
	if _failures.is_empty():
		print("verify_m41_festivals OK (%d checks)" % _checks)
	else:
		print("verify_m41_festivals FAILED: ", _failures)
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _sim_on(season: int, day: int) -> HarborSim:
	var sim := HarborSim.new(7)
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	_to(sim, season, day)
	return sim


func _to(sim: HarborSim, season: int, day: int) -> void:
	sim.calendar.season_index = season
	sim.calendar.day_of_season = day
	sim.calendar.total_days = season * SimCalendar.DAYS_PER_SEASON + day - 1


func _test_dates() -> void:
	var sim := _sim_on(0, 1)
	var seasons := {}
	for fest in sim.events.festivals:
		seasons[fest["season"]] = true
		for npc: Dictionary in sim.town.get_npcs(false):
			_assert(npc.get("birthday", []) != [fest["season"], int(fest["day"])], "%s is on nobody's birthday" % fest["id"])
		for id: String in fest["pins"] as Dictionary:
			_assert((fest["talk"] as Dictionary).has(id) and ((fest["talk"] as Dictionary)[id] as Array).size() >= 2, "%s has two things to say at %s" % [id, fest["id"]])
	_assert(seasons.size() == 4 and sim.events.festivals.size() == 4, "One festival in every season")
	_assert(sim.festivals.today().is_empty(), "No festival on an ordinary day")
	var listed := SimAgenda.items(sim, 0, SimAgenda.YEAR_DAYS - 1).filter(func(it: Dictionary) -> bool: return it["kind"] == "festival")
	_assert(listed.size() == 4, "The calendar shows all four")
	for seed_val in 12:
		var other := HarborSim.new(seed_val)
		for year in 3:
			for fest in other.events.festivals:
				var abs_day := SimAgenda.day_number(year + 1, SimCalendar.SEASONS.find(str(fest["season"])), int(fest["day"]))
				_assert(not other.weather.state_for_day(abs_day) in ["storm", "rain", "fog"], "No bad weather on a festival (seed %d)" % seed_val)
	var opened: Array[String] = []
	sim.festival_opened.connect(func(fest: Dictionary) -> void: opened.append(str(fest["id"])))
	_to(sim, 0, 17)
	sim.tick_day()
	_assert(opened == (["regatta"] as Array[String]), "The regatta opens on its morning")
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, 0)
	_assert(sim.festivals.today().is_empty(), "Nothing during the first day's lessons")


static func _row(race: RowRace, skill: int) -> int:
	var n := 0
	while not race.is_done() and n < 20000:
		n += 1
		race.step(1.0 / 60.0)
		match skill:
			2: # every stroke
				if race.in_green():
					race.press()
			1: # two of three
				if race.in_green() and race.strokes % 3 != 0:
					race.press()
	return race.place()


func _test_race() -> void:
	var sim := _sim_on(0, 18)
	_assert(_row(RowRace.new(sim.festivals.rivals()), 2) == 1, "Rowing in time wins the race")
	var some := _row(RowRace.new(sim.festivals.rivals()), 1)
	_assert(some in [2, 3], "Two good strokes of three come in the middle (%d)" % some)
	var idle := RowRace.new(sim.festivals.rivals())
	_assert(_row(idle, 0) == 4, "Doing nothing comes in last")
	_assert(idle.time < 200.0, "Even the last boat gets there")
	var quick := RowRace.new(sim.festivals.rivals())
	_row(quick, 2)
	_assert(quick.time > 14.0 and quick.time < 45.0, "A good race takes about half a minute (%.0f s)" % quick.time)
	var early := RowRace.new(sim.festivals.rivals())
	early.wait = 0.0
	early.press()
	_assert(early.last == "early" and early.has_rowed(), "A press too soon is the stroke")
	early.phase = RowRace.GREEN_AT
	early.press()
	_assert(early.last == "early", "One press a stroke")
	var before := sim.money
	var r := sim.festivals.finish_race(1)
	_assert(is_equal_approx(sim.money, before + 90.0) and int(r["place"]) == 1, "The winner is paid")
	_assert(sim.festivals.is_done() and sim.festivals.finish_race(1).is_empty(), "One race a year")
	var top := sim.festivals.rivals()[0]
	sim.festivals.race_wins = 50
	_assert(top > 0.78 and sim.festivals.rivals()[0] <= 0.901, "The others get better, within reason")
	_assert(_row(RowRace.new(sim.festivals.rivals()), 2) == 1, "And can still be beaten")


func _test_fire() -> void:
	var sim := _sim_on(1, 15)
	_assert(sim.festivals.open_things().size() == 7, "Driftwood lies about")
	_assert(sim.festivals.light_fire().is_empty(), "No fire without wood")
	for i in 5:
		_assert(sim.festivals.take_wood("fest:%d" % i), "Bundle %d counts" % i)
	_assert(not sim.festivals.take_wood("fest:0") and sim.festivals.open_things().is_empty(), "Five are enough")
	var copy := HarborSim.new(1)
	copy.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())) as Dictionary)
	_assert(copy.festivals.is_ready() and copy.festivals.wood.size() == 5, "The pile survives a save")
	var hearts := sim.town.get_hearts("pella")
	_assert(not sim.festivals.light_fire().is_empty(), "The fire is lit")
	_assert(sim.town.get_hearts("pella") > hearts and sim.town.get_hearts("calder_voss") <= 0.0, "Those who are there like it")
	_assert(sim.festivals.light_fire().is_empty(), "Once a year")
	_to(sim, 1, 16)
	_assert(sim.festivals.today().is_empty() and sim.festivals.open_things().is_empty(), "Over the next day")


func _test_lanterns() -> void:
	var sim := _sim_on(3, 20)
	_assert(sim.festivals.lantern_dialogue().is_empty(), "First listen to the others")
	for id: String in ["pella", "gunnar", "old_ebbe"]:
		var talk := sim.talk.town_dialogue(id)
		var first: Dictionary = ((talk["lines"] as Array)[0]["choices"] as Array)[0]
		_assert(str(first["label"]) == "Who is your lantern for?", "%s can be asked" % id)
		_assert(str(((talk["lines"] as Array)[int(first["next_line"])] as Dictionary)["text"]).length() > 40, "%s tells a story" % id)
		sim.story.apply_effects(first["effects"] as Array)
		_assert(not sim.festivals.can_ask(id), "And tells it once")
	var own := sim.festivals.lantern_dialogue()
	var choices: Array = (own["lines"] as Array)[0]["choices"]
	_assert(choices.size() == 4, "Four people it can be for")
	for c: Dictionary in choices:
		_assert(bool(((own["lines"] as Array)[int(c["next_line"])] as Dictionary).get("end", false)), "Every choice is answered")
	var hearts := sim.town.get_hearts("old_ebbe")
	sim.story.apply_effects((choices[0] as Dictionary)["effects"] as Array)
	_assert(sim.festivals.is_done() and sim.festivals.lantern_for == 0 and sim.town.get_hearts("old_ebbe") > hearts, "The lantern is on the water")


func _test_contest_and_words() -> void:
	var sim := _sim_on(2, 15)
	_assert(str(sim.festivals.today()["activity"]) == "contest" and not sim.festivals.is_done(), "The contest is on the green")
	sim.submit_festival_result(null)
	_assert(sim.festivals.is_done(), "Entered once")
	var lines := {}
	for fest in sim.events.festivals:
		_to(sim, SimCalendar.SEASONS.find(str(fest["season"])), int(fest["day"]))
		var said := str(((sim.talk.town_dialogue("juno_park")["lines"] as Array)[0] as Dictionary)["text"])
		_assert(((fest["talk"] as Dictionary)["juno_park"] as Array).any(func(l: Dictionary) -> bool: return str(l["text"]) == said), "Juno talks about %s" % fest["id"])
		lines[said] = true
	_assert(lines.size() == 4, "Something else each time")
	_to(sim, 2, 20)
	sim.events.called_contest = SimAgenda.today(sim)
	_assert(str(sim.festivals.today()["name"]) == "Harbor Evening" and str(sim.festivals.today()["ground"]) == "green", "An evening the mayor calls is on the green too")


func _test_harbor() -> void:
	SaveGame.save_dir = "user://verify_m41"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	var walk: HarborWalk = scene.get_walk()
	var hud := walk.hud
	hud.guide.visible = false
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	await process_frame
	var tracks := {}
	for fest in sim.events.festivals:
		var id := str(fest["id"])
		_to(sim, SimCalendar.SEASONS.find(str(fest["season"])), int(fest["day"]))
		sim.day_advanced.emit(sim._day_info())
		walk.time_of_day.set_time(0.72)
		walk.go_and_use("festival")
		for _i in 40:
			await process_frame
		_assert(walk.festival.ground.place == str(fest["ground"]), "%s dresses its own place" % id)
		_assert(not walk.festival.place().is_empty(), "%s has something to take part in" % id)
		_assert(walk.map.route(walk.walker.spot(), walk.festival.place()["at"] as Vector2).size() > 0, "One can walk there at %s" % id)
		for who: String in fest["pins"] as Dictionary:
			var raw: Array = (fest["pins"] as Dictionary)[who]
			var at := Vector2(float(raw[0]), float(raw[1]))
			_assert(walk.map.nearest_stand(at.x, at.y, 1.0) != Vector2.INF, "%s has a place to stand at %s" % [who, id])
			if walk.folk.is_about(who):
				_assert(walk.folk.spot_of(who).distance_to(at) < 1.2, "%s is at %s" % [who, id])
		for thing: Dictionary in sim.festivals.open_things():
			var spot: Array = thing["at"]
			var near := walk.map.nearest_stand(float(spot[0]), float(spot[1]), 3.0)
			_assert(near != Vector2.INF and not walk.map.route(walk.walker.spot(), near).is_empty(), "%s can be reached" % thing["id"])
		walk.festival.set("_look_t", 0.0)
		await process_frame
		tracks[scene.desired_music_state()] = true
		_assert(scene.desired_music_state() == str(fest["track"]), "%s plays its own tune (%s)" % [id, scene.desired_music_state()])
		if id == "regatta":
			await _race_once(sim, walk, hud)
		elif id == "midsummer":
			for i in 5:
				sim.festivals.take_wood("fest:%d" % i)
			walk.festival.join()
			_assert(walk.festival.ground.is_burning(), "The fire burns")
			var from := walk.folk.spot_of("pella")
			walk.festival.join()
			for _i in 30:
				await process_frame
			_assert(walk.festival.is_dancing() and walk.folk.spot_of("pella") != from, "They dance round it, and so do you")
			walk.festival.stop_dancing()
	_assert(tracks.size() == 4, "Four festivals, four tunes")
	_to(sim, 0, 5)
	sim.day_advanced.emit(sim._day_info())
	for _i in 4:
		await process_frame
	_assert(walk.festival.ground.place == "" and walk.festival.place().is_empty(), "All of it is put away the next day")
	scene.queue_free()
	await process_frame


func _race_once(sim: HarborSim, walk: HarborWalk, hud: HarborHUD) -> void:
	walk.festival.join()
	await process_frame
	await process_frame
	_assert(walk.festival.is_racing() and hud.is_modal_open() and not walk.walker.visible, "You sit in the boat")
	var oars := hud.get_modal().find_child("RowGame", true, false) as RowGame
	oars.race.wait = 0.0
	oars.race.phase = RowRace.GREEN_AT
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	oars._gui_input(space)
	_assert(oars.race.last == "good", "Space pulls the oars")
	_assert(hud.get_modal().go_back() and oars.held, "Esc rests the oars")
	_assert(hud.get_modal().go_back(), "A second Esc gives up")
	await process_frame
	_assert(not walk.festival.is_racing() and walk.walker.visible and sim.festivals.best_place == 4, "Back on the beach, last")
	hud.get_modal().go_back()
	await process_frame
	_assert(not hud.is_modal_open(), "And the result can be closed")

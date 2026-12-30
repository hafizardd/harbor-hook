extends SceneTree
## M36: walking the harbor, the townsfolk's days and small talk (#301, #306).

const OPEN_SPOTS := {
	"cafe": Vector2(-3.7, -10.6), "square": Vector2(-0.7, -11.4), "festival green": Vector2(-0.6, -15.6),
	"church": Vector2(-0.6, -17.6), "headland": Vector2(12.1, -2.9), "keeper": Vector2(15.5, -7.2),
	"beach": Vector2(-14.4, 1.4), "boathouse": Vector2(-17.3, -0.45), "ridge": Vector2(-3.0, -19.5), "pier end": Vector2(4.2, 6.6),
}

var _failures: int = 0
var scene: Node
var sim: HarborSim
var hud: HarborHUD
var walk: HarborWalk


func _initialize() -> void:
	call_deferred("_run")


func _assert(cond: bool, message: String) -> void:
	if not cond:
		_failures += 1
		push_error("FAIL: " + message)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _run() -> void:
	SaveGame.save_dir = "user://verify_m36_saves"
	_test_lines()
	scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(3)
	sim = scene.sim
	sim.autosave_enabled = false
	hud = scene.get_node("HUD/HarborHUD") as HarborHUD
	walk = scene.get_walk()
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	_test_map()
	_test_walker()
	_test_folk()
	await _test_modes()
	await _test_talk()
	scene.queue_free()
	await _frames(2)
	print("M36_WALKING_OK" if _failures == 0 else "M36_WALKING_FAILED (%d)" % _failures)
	root.get_node("App").call("quit", 0 if _failures == 0 else 1)


## Every person has enough to say in every situation, and conditions are spelled right.
func _test_lines() -> void:
	var s := HarborSim.new()
	for npc: Dictionary in s.town.get_npcs():
		var id := str(npc["id"])
		_assert(s.talk.town_lines.has(id) and s.talk.gift_lines.has(id), "%s has lines" % id)
		var heard := {}
		for day in 24:
			s.calendar.total_days = day
			s.calendar.season_index = day / 6 % 4
			s.town.npc_hearts[id] = float(day % 6)
			var text := s.talk.pick(id, s.talk.town_lines[id], {"hearts": day % 6})
			_assert(text != "", "%s always finds something to say" % id)
			var before: Variant = heard.get(text, null)
			_assert(before == null or day - int(before) >= 2, "%s does not say the same thing two days in a row: %s" % [id, text])
			heard[text] = day
		_assert(heard.size() >= 8, "%s has a varied tongue (%d lines in 24 days)" % [id, heard.size()])
	var traits: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://data/traits.json")) as Dictionary)["traits"]
	for t: Dictionary in traits:
		_assert(s.talk.crew_lines.any(func(l: Dictionary) -> bool: return str((l.get("when", {}) as Dictionary).get("trait", "")) == str(t["id"])), "trait %s can be heard" % str(t["id"]))
	var back := HarborSim.new()
	s.talk.on_foot = true
	back.talk.from_dict(JSON.parse_string(JSON.stringify(s.talk.to_dict())) as Dictionary)
	_assert(back.talk.on_foot and back.talk.said.size() == s.talk.said.size(), "talk is saved")


func _test_map() -> void:
	for place: String in OPEN_SPOTS:
		var way := walk.map.route(HarborWalk.START, OPEN_SPOTS[place])
		_assert(not way.is_empty() and way[-1].distance_to(OPEN_SPOTS[place]) < 0.7, "one can walk to the %s" % place)
	_assert(not walk.map.can_stand(-1.4, -0.7), "the office is solid")
	_assert(not walk.map.can_stand(0.0, 7.0), "the sea is not a floor")
	_assert(not walk.map.can_stand(3.0, -12.0), "houses are solid")
	for pid: String in HarborWalk.BUILDING_FRONTS:
		var front: Vector2 = HarborWalk.BUILDING_FRONTS[pid]
		_assert(not walk.map.route(HarborWalk.START, front).is_empty(), "one can walk to %s" % pid)


func _test_walker() -> void:
	var w := walk.walker
	w.place(HarborWalk.START)
	for _i in 600: # straight at the sea for ten seconds
		w.step(1.0 / 60.0, Vector2(0.0, 1.0), true)
	_assert(walk.map.can_stand(w.position.x, w.position.z), "walking into the sea stops at the edge")
	var arrived := [false]
	w.place(HarborWalk.START)
	_assert(w.go_to(OPEN_SPOTS["church"], func() -> void: arrived[0] = true, true), "a route to the church")
	var low := 99.0
	for _i in 60 * 40:
		if arrived[0]:
			break
		w.step(1.0 / 60.0, Vector2.ZERO, false)
		low = minf(low, w.position.y - walk.map.floor_at(w.position.x, w.position.z))
	_assert(arrived[0], "the walk to the church ends there")
	_assert(low > -0.5, "feet stay on the stairs (%.2f)" % low)
	_assert(w.scale.x < 1.1 and Walker.body_scale(0.0, 2.0) > 1.4, "bodies fit the houses in town and the rooms on the pier")


func _test_folk() -> void:
	var f := walk.folk
	for id in f.ids():
		for stop: Dictionary in (f._people[id] as Dictionary)["stops"]:
			var at := Townsfolk._vec(stop["at"])
			_assert(walk.map.nearest_stand(at.x, at.y, 1.2) != Vector2.INF, "%s can stand at %s" % [id, at])
			_assert(not walk.map.route(at, HarborWalk.START).is_empty(), "%s can be reached at %s" % [id, at])
	f.step(0.016, 10.0)
	_assert(f.is_about("pella") and f.is_about("gunnar"), "people are out in the morning")
	_assert(not f.is_about("calder_voss"), "Voss stays away until the story brings him")
	sim.town.npc_met["calder_voss"] = true
	f.step(0.016, 3.0)
	_assert(not f.is_about("pella") and not f.is_about("mayor_moen"), "people sleep at night")
	f.step(0.016, 11.9)
	_assert(f.is_about("calder_voss"), "Voss walks the quay once you know him")
	var from := f.spot_of("gunnar")
	for i in 60 * 40:
		f.step(1.0 / 60.0, 12.05)
	_assert(f.spot_of("gunnar").distance_to(Vector2(0.6, -12.2)) < 1.0 and from.distance_to(f.spot_of("gunnar")) > 5.0, "Gunnar walks up for lunch")


func _test_modes() -> void:
	hud.set_speed(1)
	_assert(not walk.is_on_foot() and not walk.walker.visible, "an old save starts with the view from above")
	walk.toggle()
	await _frames(4)
	_assert(walk.is_walking() and scene.camera_rig.is_following(), "R puts you on your feet")
	_assert(not (scene._angler_root as Node3D).visible, "there is only one of you")
	walk.walker.place(Vector2(4.2, 6.2))
	await _frames(12)
	walk._near = walk._find_near()
	_assert(str(walk._near.get("id", "")) == "OwnerHitbox", "the end of the pier offers fishing (%s)" % str(walk._near.get("id", "")))
	walk.use(walk._near)
	_assert(hud.is_modal_open(), "and E opens the fishing choice")
	hud.back_from_modal()
	hud.get_modal().visible = false
	walk.walker.place(HarborWalk.BUILDING_FRONTS["pella_cafe"])
	walk.folk._hour = -10.0
	walk.folk.step(0.0, 3.0)
	var cafe := walk._find_near()
	_assert(str(cafe.get("id", "")) == "Project_pella_cafe", "a closed house says what it needs")
	walk.use(cafe)
	_assert(hud.get_active_panel() == "town" and (hud.get_panel("town") as TownPanel).get_tab() == "town", "and opens the restoration page")
	hud.close_panel()
	walk.walker.place(HarborWalk.MIRROR + Vector2(0.0, 0.5))
	walk.use(walk._find_near())
	_assert(hud.is_modal_open(), "the mirror opens Change look")
	hud.get_modal().visible = false
	await _frames(2)
	hud.set_speed(1)
	scene.camera_rig.jump_to_bookmark("town")
	await _frames(2)
	_assert(not walk.is_on_foot() and not scene.camera_rig.is_following(), "asking for a view leaves the walk")


func _test_talk() -> void:
	walk.set_on_foot(true)
	await _frames(2)
	sim.town.npc_met["pella"] = true
	sim.story.mark_dialogue_seen("pella_chat")
	walk.folk._hour = -10.0
	walk.folk.step(0.0, 7.0)
	var beside := walk.folk.spot_of("pella") + Vector2(0.8, 0.0)
	walk.walker.place(beside)
	var hearts := sim.town.get_hearts("pella")
	walk.walker.place(Vector2(-1.9, -10.0))
	_assert(str(walk._find_near().get("id", "")) != "npc:pella", "nobody talks up a terrace wall")
	walk.walker.place(beside)
	walk.use(walk._find_near())
	_assert(hud.is_story_playing(), "Pella answers")
	hud.get_dialogue_box().choose(0)
	_assert(sim.town.get_hearts("pella") > hearts, "a chat brings you closer")
	hud.get_dialogue_box().finish()
	await _frames(3)
	_assert(walk._talking == "" and walk.folk._held == "", "and then she goes on with her day")
	sim.home.inventory.cold_store.append({"id": 9001, "species_id": "mackerel", "species_name": "Mackerel", "grade": "A", "qty": 2, "weight_kg": 1.0, "days_until_spoil": 3})
	var with_gift := sim.talk.town_dialogue("pella")
	_assert((with_gift["lines"] as Array).size() == 3, "a fish in the store can be given")
	sim.story.apply_effects(((with_gift["lines"][0]["choices"] as Array)[1] as Dictionary)["effects"])
	_assert(sim.town.is_gifted_today("pella"), "and it is given")
	sim.home.crew.hired_staff.clear()
	sim.crew.hire_staff("tomas_reed")
	var tomas := sim.home.crew.get_member("tomas_reed")
	_assert(not tomas.is_empty(), "Tomas is hired")
	tomas["morale"] = 0.5
	tomas["fatigue"] = 70.0
	sim.company.money = 100.0
	_assert(sim.talk.crew_context(tomas)["mood"] == "tired", "tired crew say so")
	_assert(sim.talk.do_with_crew("tomas_reed", "meal") != "" and float(tomas["fatigue"]) < 60.0, "a hot lunch helps")
	_assert(sim.talk.do_with_crew("tomas_reed", "meal") == "", "once a day")
	_assert(sim.company.money < 100.0, "and costs a little")
	var told := {}
	for day in 3:
		sim.calendar.total_days += 1
		told[sim.talk.next_story("tomas_reed")] = true
		sim.talk.do_with_crew("tomas_reed", "home")
	sim.calendar.total_days += 1
	_assert(told.size() == 3 and not sim.talk.can_do("tomas_reed", "home"), "three stories from home, all different")
	_assert(float(tomas["morale"]) > 0.6, "and it all lifts the mood")
	_assert(sim.talk.talk_to_crew("tomas_reed") and hud.is_story_playing(), "the crew answer too")
	hud.get_dialogue_box().finish()

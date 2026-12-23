extends SceneTree
## Regression checks for the bugs of QA round 1 (#185 to #196).

const HARBOR := "res://scenes/harbor_spike.tscn"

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


func _member(id: String, role: String, level: int = 1) -> Dictionary:
	return {"id": id, "name": id.capitalize(), "role": role, "skill": 0.7, "daily_wage": 4.0, "hire_cost": 0.0,
		"level": level, "xp": SimCrew.xp_for_level(level), "morale": 0.9, "fatigue": 0.0, "assignment": "", "traits": [], "perks": {}}


func _add(crew: SimCrew, id: String, role: String, level: int = 1) -> void:
	var m := _member(id, role, level)
	crew._normalize_member(m)
	crew.hired_staff.append(m)


func _rich_sim(rng_seed: int) -> HarborSim:
	var sim := HarborSim.new(rng_seed)
	sim.autosave_enabled = false
	sim.unlocks.open_all()
	sim.company.money = 20000.0
	sim.company.reputation = 4.0
	sim.company.know_how = 60
	sim.debug_set_tier(2)
	return sim


func _run() -> void:
	SaveGame.save_dir = "user://m22_saves"
	SaveGame.legacy_v1_path = "user://m22_saves/none_v1.json"
	_test_owner_sails_once()
	_test_deckhand_limit()
	_test_load_restores_grounds()
	_test_event_survives_save()
	_test_small_crew_fixes()
	_test_texts()
	await _test_harbor_scene()
	if _failures.is_empty():
		print("M22_QA_FIXES_OK (%d checks)" % _checks)
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


# --- #185 ---

func _test_owner_sails_once() -> void:
	var sim := _rich_sim(11)
	sim.fleet.buy_boat("skiff")
	var a := str(sim.fleet.boats[0]["id"])
	var b := str(sim.fleet.boats[1]["id"])
	_assert(sim.fleet.owner_busy_reason() == "", "the owner starts free")
	_assert(bool(sim.plan_trip("harbor_shallows", "", "owner", {}, [], a)["ok"]), "the first owner trip sails")
	var before := sim.money
	var second := sim.plan_trip("harbor_shallows", "", "owner", {}, [], b)
	_assert(not bool(second["ok"]) and str(second.get("reason", "")).contains("already at sea on"), "the second is refused with a reason (%s)" % second.get("reason", ""))
	_assert(is_equal_approx(sim.money, before) and sim.fleet.trips.size() == 1, "and costs nothing")
	_add(sim.crew, "sk", "skipper")
	_assert(bool(sim.plan_trip("harbor_shallows", "", "sk", {}, [], b)["ok"]), "a hired skipper can still take the second boat")


# --- #188 ---

func _test_deckhand_limit() -> void:
	var sim := _rich_sim(42)
	_add(sim.crew, "sk", "skipper")
	var hands: Array = []
	for i in 4:
		_add(sim.crew, "dh%d" % i, "deckhand")
		hands.append("dh%d" % i)
	sim.crew.get_member("dh0")["fatigue"] = 60.0
	var boat := str(sim.fleet.boats[0]["id"])
	var most := sim.fleet.get_max_deckhands(boat)
	_assert(most == 1, "a skiff takes one deckhand")
	_assert(bool(sim.can_launch_trip(boat, "sk", hands.slice(0, most))["ok"]), "a full boat may sail")
	var over := sim.can_launch_trip(boat, "sk", hands.slice(0, most + 1))
	_assert(not bool(over["ok"]) and str((over["reasons"] as Array)[0]) == "Takes at most 1 deckhand", "one too many is refused (%s)" % [over["reasons"]])
	_assert(sim.fleet.auto_crew(boat)["crew_ids"] == ["dh1"], "the automatic crew fits and is rested")
	sim.fleet.set_standing_order(boat, {"ground_id": "harbor_shallows", "skipper_id": "sk", "crew_ids": hands})
	sim.fleet.tick_standing_orders()
	var trip := sim.fleet.get_trip_for_boat(boat)
	_assert(not trip.is_empty() and (trip["crew_ids"] as Array).size() == most + 1, "an old standing order with too many hands still sails, trimmed")
	_assert(PlanTripPanel.crew_need_text(0, 1) == "Takes a skipper and up to 1 deckhand", "limit text, none needed")
	_assert(PlanTripPanel.crew_need_text(1, 2) == "Takes a skipper and 1 to 2 deckhands", "limit text, a range")
	_assert(PlanTripPanel.crew_need_text(2, 2) == "Takes a skipper and 2 deckhands", "limit text, a fixed number")


# --- #186 ---

func _test_load_restores_grounds() -> void:
	var sim := HarborSim.new(3)
	sim.autosave_enabled = false
	var early: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var closed: Array[String] = []
	for gid: String in sim.fleet.grounds_by_id:
		if not bool(sim.fleet.grounds_by_id[gid]["available"]):
			closed.append(gid)
			sim.fleet.unlock_ground(gid)
	_assert(closed.size() >= 5, "some grounds start uncharted")
	var late: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	_assert(sim.from_dict(early), "the early save loads")
	for gid in closed:
		_assert(not bool(sim.fleet.grounds_by_id[gid]["available"]), "%s is uncharted again" % gid)
	_assert(sim.from_dict(late), "the late save loads")
	for gid in closed:
		_assert(bool(sim.fleet.grounds_by_id[gid]["available"]), "%s is charted in the late save" % gid)
	# With a branch, whose fleet shares the grounds.
	var far := _rich_sim(4)
	far.branches.unlock_branch("saltbridge")
	far.fleet.unlock_ground("seal_rocks")
	var data: Dictionary = JSON.parse_string(JSON.stringify(far.to_dict()))
	var copy := HarborSim.new(4)
	copy.from_dict(data)
	_assert(bool(copy.home.fleet.grounds_by_id["seal_rocks"]["available"]), "loading a branch keeps the home grounds")


# --- #187 ---

func _test_event_survives_save() -> void:
	var sim := HarborSim.new(5)
	sim.autosave_enabled = false
	var id := str(sim.events.events_pool[0]["id"])
	sim.events.trigger_event(id)
	var copy := HarborSim.new(5)
	copy.autosave_enabled = false
	copy.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	_assert(str(copy.events.pending_event.get("id", "")) == id, "an open event is still open after loading")
	_assert(bool(copy.resolve_event(0)["ok"]), "and can be answered")
	_assert(copy.events.pending_event.is_empty() and not copy.events.events_pool[0].is_empty(), "once, without hurting the event list")
	sim.resolve_event(0)
	copy.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	_assert(copy.events.pending_event.is_empty(), "an answered event stays answered")


func _test_small_crew_fixes() -> void:
	var sim := _rich_sim(34)
	_add(sim.crew, "sk", "skipper")
	_add(sim.crew, "dh", "deckhand")
	_assert(is_equal_approx(sim.crew.trip_skill("sk", ["dh"]), sim.crew.trip_skill("sk", ["dh", "dh", "sk"])), "nobody counts twice in trip skill")
	sim.branches.unlock_branch("saltbridge")
	var h := sim.get_harbor("saltbridge")
	_add(h.crew, "clerk_a", "clerk", 5)
	_add(h.crew, "clerk_b", "clerk", 5)
	sim.branches.appoint_manager("saltbridge", "clerk_a")
	sim.branches.appoint_manager("saltbridge", "clerk_b")
	_assert(h.manager_id == "clerk_b" and str(h.crew.get_member("clerk_a")["assignment"]) == "", "the old manager leaves the office")


# --- #189, #195 ---

func _test_texts() -> void:
	var cafe := RegEx.create_from_string("\\bCafe\\b|Grade-D")
	var code := RegEx.create_from_string("\\bS\\d+\\b")
	for dir: String in ["res://data", "res://data/quests", "res://data/dialogue"]:
		for file in DirAccess.get_files_at(dir):
			if file.ends_with(".json"):
				_assert(cafe.search(FileAccess.get_file_as_string("%s/%s" % [dir, file])) == null, "%s spells Café and Grade D the usual way" % file)
	var scenes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes.json"))
	for scene: Dictionary in scenes["cutscenes"]:
		_assert(code.search(str(scene["title"])) == null, "no storyboard code in '%s'" % scene["title"])


# --- #190 to #194, #196: the real harbor ---

func _key(code: Key, shift: bool = false) -> void:
	for down: bool in [true, false]:
		var k := InputEventKey.new()
		k.keycode = code
		k.physical_keycode = code
		k.shift_pressed = shift
		k.pressed = down
		root.push_input(k)
		await process_frame


func _wheel_down(at: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	root.push_input(move, true)
	for down: bool in [true, false]:
		var w := InputEventMouseButton.new()
		w.button_index = MOUSE_BUTTON_WHEEL_DOWN
		w.position = at
		w.global_position = at
		w.pressed = down
		root.push_input(w, true)
		await process_frame


func _test_harbor_scene() -> void:
	root.size = Vector2i(1280, 720)
	var harbor := (load(HARBOR) as PackedScene).instantiate()
	root.add_child(harbor)
	await _frames(8)
	var sim: HarborSim = harbor.get("sim")
	sim.autosave_enabled = false
	var hud: HarborHUD = harbor.get("_harbor_hud")
	var rig: DioramaCamera = harbor.get("camera_rig")
	var guide := hud.guide
	guide.skip()
	hud.set_speed(0)
	await _frames(4)

	# #192: Tab finds the dock, and every dock panel has a key.
	root.gui_release_focus()
	await _key(KEY_TAB)
	var held := root.gui_get_focus_owner()
	_assert(held != null and held.name == "Dock_trip" and held.has_focus(true), "Tab starts at the dock with a ring (%s)" % held)
	await _key(KEY_TAB)
	_assert(root.gui_get_focus_owner() != held, "Tab moves on")
	root.gui_release_focus()
	for pair: Array in [[KEY_Z, "trip"], [KEY_X, "market"], [KEY_C, "staff"]]:
		await _key(pair[0])
		_assert(hud.get_active_panel() == pair[1], "%s opens %s (%s)" % [OS.get_keycode_string(pair[0]), pair[1], hud.get_active_panel()])
	await _key(KEY_TAB)
	held = root.gui_get_focus_owner()
	_assert(held != null and hud.get_panel("staff").is_ancestor_of(held), "Tab goes into the open panel (%s)" % held)
	hud.get_panel("staff").refresh()
	held = root.gui_get_focus_owner()
	_assert(held != null and hud.get_panel("staff").is_ancestor_of(held), "a rebuilt panel keeps the keyboard focus")

	# #194: the wheel at the end of a list stays in the panel.
	var zoom := rig.zoom_index
	await _wheel_down(hud.get_panel("staff").get_global_rect().get_center())
	for _i in 30:
		await _wheel_down(hud.get_panel("staff").get_global_rect().get_center())
	_assert(rig.zoom_index == zoom, "scrolling past the end of a panel leaves the camera alone")
	hud.close_panel()
	hud.open_sea_chart()
	await _frames(15)
	await _wheel_down(Vector2(640, 360))
	_assert(rig.zoom_index == zoom, "so does the Sea Chart")
	hud.close_sea_chart()
	await _frames(15)
	await _wheel_down(Vector2(640, 300))
	_assert(rig.zoom_index == mini(zoom + 1, rig.zoom_steps.size() - 1), "over the harbor the wheel still zooms")

	# #193: the fog keeps its distance to the harbor at the far zoom.
	await _frames(90)
	var tod: TimeOfDay = harbor.get("_time_of_day")
	_assert(tod.fog_shift > 10.0, "the fog moves back with the camera (%.1f)" % tod.fog_shift)
	rig.step_zoom(-1)
	var spray := harbor.find_child("SprayParticles", true, false) as GPUParticles3D
	_assert(spray != null and ((spray.draw_pass_1 as QuadMesh).material as StandardMaterial3D).albedo_texture != null, "spray has a soft texture")

	# The Logbook is wide; the panel after it is not.
	for close_first: bool in [true, false]:
		hud.open_panel("journal")
		await _frames(30)
		if close_first:
			hud.close_panel()
			await _frames(30)
		hud.open_panel("trip")
		await _frames(30)
		_assert(hud.get_panel("trip").size.x <= HarborHUD.DRAWER_WIDTH + 1.0, "Plan Trip keeps its width after the Logbook (%.0f, closed first: %s)" % [hud.get_panel("trip").size.x, close_first])
		hud.close_panel()
		await _frames(30)

	# #190: the tour never covers the wide screens.
	guide.start(true)
	for i in guide._steps.size():
		sim.story.set_flag(SimStory.TUTORIAL_FLAG, i)
		for place: String in ["chart", "journal"]:
			if place == "chart":
				hud.open_sea_chart()
			else:
				hud.open_panel("journal")
			await _frames(3)
			var card := guide.find_child("GuideCard", true, false) as Control
			var book: Control = hud.get_panel("journal") if place == "journal" else hud.find_child("SeaChartOverlay", true, false) as Control
			if card.visible:
				_assert(card.get_global_rect().position.y >= 0.0 and card.get_global_rect().end.y <= book.get_global_rect().position.y + 1.0,
					"step %d stays above the %s (%s, %s)" % [i, place, card.get_global_rect(), book.get_global_rect()])
			hud.close_sea_chart()
			hud.close_panel()
			await _frames(2)
	guide.skip()

	# #185, #188 in the Plan Trip panel.
	_add(sim.crew, "sk", "skipper")
	for i in 3:
		_add(sim.crew, "dh%d" % i, "deckhand")
	hud.open_panel("trip")
	await _frames(3)
	var trip := hud.get_panel("trip") as PlanTripPanel
	_assert(_picked(trip) == ["dh0"], "the panel picks as many hands as fit (%s)" % [_picked(trip)])
	(trip.find_child("DeckChip_dh2", true, false) as Button).pressed.emit()
	_assert(_picked(trip) == ["dh2"], "picking another swaps on a full boat (%s)" % [_picked(trip)])
	(trip.find_child("DeckChip_dh2", true, false) as Button).pressed.emit()
	_assert(_picked(trip).is_empty(), "and it can sail without any (%s)" % [_picked(trip)])
	sim.company.money = 5000.0
	_assert(bool(sim.plan_trip("harbor_shallows", "", "owner")["ok"]), "the owner sails")
	trip.refresh()
	var you := trip.find_child("CrewChip_owner", true, false) as Button
	_assert(you.disabled and you.tooltip_text.contains("already at sea"), "the You card is off and says why (%s)" % you.tooltip_text)

	# #191: nothing stays open in front of a scene.
	var player := hud.get_cutscene_player()
	_assert(player.play_cutscene(_any_scene(), true), "a scene plays")
	_assert(hud.get_active_panel() == "" and not hud.is_sea_chart_open(), "the panel closes for a scene")
	player.skip()
	await _frames(20)

	# #196: a full tank asks first.
	while hud.is_modal_open():
		hud.get_modal().visible = false
		await _frames(2)
	var kept := {"species_id": "cod", "species_name": "Cod", "weight_kg": 2.0}
	var calls: Array[int] = []
	for button: String in ["TankKeepBtn", "TankSwapBtn"]:
		hud.get_modal().show_tank_swap(kept, {"species_name": "Haddock"}, func() -> void: calls.append(1))
		await _frames(2)
		_assert(hud.is_modal_open() and _all_text(hud.get_modal()).contains("Cod") and _all_text(hud.get_modal()).contains("Haddock"), "the question names both fish")
		(hud.get_modal().find_child(button, true, false) as Button).pressed.emit()
		await _frames(2)
		_assert(not hud.is_modal_open() and calls.size() == (0 if button == "TankKeepBtn" else 1), "%s does what it says" % button)

	# #187: the popup comes back.
	sim.events.pending_event = sim.events.events_pool[0].duplicate(true)
	hud.get_modal().resume_event()
	await _frames(3)
	_assert(hud.is_modal_open() and _all_text(hud.get_modal()).contains(str(sim.events.events_pool[0]["title"])), "an open event asks again after loading")
	harbor.queue_free()
	await _frames(3)


func _any_scene() -> String:
	var scenes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes.json"))
	return str(((scenes["cutscenes"] as Array)[3] as Dictionary)["id"])


func _picked(trip: PlanTripPanel) -> Array:
	var out: Array = []
	for node in trip.find_children("DeckChip_*", "Button", true, false):
		if (node as Button).button_pressed:
			out.append(str(node.get_meta("crew_id")))
	return out


func _all_text(from: Node) -> String:
	var out := ""
	for node in from.find_children("*", "Label", true, false):
		if (node as Label).is_visible_in_tree():
			out += (node as Label).text + "\n"
	for node in from.find_children("*", "Button", true, false):
		if (node as Button).is_visible_in_tree():
			out += (node as Button).text + "\n"
	return out

extends SceneTree
## A new harbor opens its shortcuts place by place: the button and the key of a
## panel work once the player walked up to its building.

const DOCK: Array[String] = ["trip", "chart", "fish", "market", "staff", "netloft", "build", "town"]
const KEY_OF := {"trip": KEY_Z, "chart": KEY_M, "fish": KEY_F, "market": KEY_X, "staff": KEY_C, "netloft": KEY_L, "build": KEY_H, "town": KEY_T}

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


func _press(code: Key) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
	await _frames(3)


func _is_open(panel: String) -> bool:
	match panel:
		"chart":
			return hud.is_sea_chart_open()
		"fish":
			return hud.is_modal_open()
	return hud.get_active_panel() == panel


func _close_all() -> void:
	hud.close_panel()
	hud.close_sea_chart()
	hud.back_from_modal()
	await _frames(2)


func _dock(panel: String) -> Button:
	return hud.find_child("Dock_" + panel, true, false) as Button


func _open_scene() -> void:
	scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(3)
	sim = scene.sim
	sim.autosave_enabled = false
	hud = scene.get_node("HUD/HarborHUD") as HarborHUD
	walk = scene.get_walk()
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()


func _run() -> void:
	SaveGame.save_dir = "user://verify_m44_saves"
	_test_module()
	await _open_scene()
	_assert(DOCK.all(sim.places.is_known) and not _dock("staff").disabled, "a harbor from before knows every place")
	sim.places.begin()
	walk.walker.place(HarborWalk.START)
	walk.set_on_foot(true, true)
	await _frames(12)
	await _test_shortcuts()
	await _test_links()
	await _test_from_above()
	await _test_tutorial()
	await _test_card()
	await _test_maps()
	scene.queue_free()
	await _frames(2)
	print("M44_FIND_YOUR_WAY_OK" if _failures == 0 else "M44_FIND_YOUR_WAY_FAILED (%d)" % _failures)
	root.get_node("App").call("quit", 0 if _failures == 0 else 1)


func _test_module() -> void:
	var s := HarborSim.new()
	_assert(s.places.is_known("staff"), "a sim made in code knows every place")
	s.places.begin()
	for panel in DOCK:
		_assert(not s.places.is_known(panel) and s.places.place_name(s.places.place_for(panel)) != "", "%s starts closed and has a place" % panel)
	for panel: String in ["journal", "quests", "calendar", "saves"]:
		_assert(s.places.is_known(panel), "%s is always at hand" % panel)
	var opened := s.places.visit("OfficeHitbox")
	_assert(opened.size() == 4 and opened.has("staff") and opened.has("build"), "the office opens four panels: %s" % [opened])
	_assert(s.places.visit("OfficeHitbox").is_empty(), "once")
	_assert(s.places.visit("npc:gunnar") == (["town"] as Array[String]), "a talk in Lyngvik opens Town")
	var data := s.to_dict()
	var again := HarborSim.new()
	again.from_dict(data)
	_assert(again.places.is_known("staff") and not again.places.is_known("market"), "saved with the harbor")
	(data["modules"] as Dictionary).erase("places")
	var old := HarborSim.new()
	old.places.begin()
	old.from_dict(data)
	_assert(old.places.is_known("market"), "a save from before knows every place")


func _test_shortcuts() -> void:
	for panel in DOCK:
		_assert(_dock(panel).disabled and _dock(panel).tooltip_text.contains(sim.places.place_name(sim.places.place_for(panel))), "%s is locked and names its place" % panel)
		await _press(KEY_OF[panel])
		_assert(not _is_open(panel), "%s does not open with its key" % panel)
	_assert(not _dock("journal").disabled, "the Logbook is in your pocket")
	walk.go_and_use("OfficeHitbox")
	walk.walker.place(Vector2(-1.4, 1.9)) # by the office wall
	walk.walker.stop()
	walk._look_t = 0.0
	await _frames(4)
	_assert(sim.places.is_seen("OfficeHitbox"), "standing at the office is enough")
	await _close_all()
	for panel: String in ["staff", "trip", "build", "chart"]:
		_assert(not _dock(panel).disabled, "%s is open now" % panel)
		await _press(KEY_OF[panel])
		_assert(_is_open(panel), "%s opens with its key" % panel)
		await _close_all()
	await _press(KEY_X)
	_assert(not _is_open("market"), "the market still waits")


## A quest button walks to the place the first time and opens the panel there.
func _test_links() -> void:
	var asked: Array[String] = []
	var note := func(id: String) -> void: asked.append(id)
	hud.walk_requested.connect(note)
	QuestJump.perform(hud, {"kind": "sell_total", "current": 0, "target": 1})
	_assert(asked == (["ColdStoreHitbox>market"] as Array[String]) and not _is_open("market"), "the quest button walks first: %s" % [asked])
	hud.walk_requested.disconnect(note)
	var until := Time.get_ticks_msec() + 12000
	while not _is_open("market") and Time.get_ticks_msec() < until:
		await process_frame
	_assert(_is_open("market") and sim.places.is_known("market"), "and opens Market at the Cold Store")
	await _close_all()
	hud.visit_panel("market")
	_assert(_is_open("market"), "the next time it opens at once")
	await _close_all()


func _test_from_above() -> void:
	walk.set_on_foot(false, true)
	await _frames(4)
	hud.visit_panel("netloft")
	_assert(walk.is_on_foot() and not _is_open("netloft"), "a click on a new building from above walks there")
	walk.walker.stop()
	_assert(hud.is_panel_known("market") and not hud.is_panel_known("netloft"), "that alone opens nothing")


## Gunnar's steps send the player on foot, also in the view from above.
func _test_tutorial() -> void:
	sim.places.begin()
	walk.walker.place(HarborWalk.START)
	walk.set_on_foot(false, true)
	hud.guide.start()
	hud.guide.next_step()
	await _frames(3)
	_assert(hud.guide.step_id() == "catch" and _dock("fish").disabled, "the pier comes first")
	_assert(str((hud.guide.todo_of(hud.guide.current_step())[0] as Dictionary)["text"]).begins_with("Walk"), "the card says to walk")
	sim.places.visit("OwnerHitbox")
	await _frames(3)
	_assert(not _dock("fish").disabled, "then its button opens")
	hud.guide.skip()
	await _frames(2)
	_assert(not _dock("fish").disabled and _dock("market").disabled, "skipping the tour keeps the places to find")


## The quest card says who, what, how far and where.
func _test_card() -> void:
	sim.story.begin_new_game(false)
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	var until := Time.get_ticks_msec() + 5000
	await _frames(3)
	while (hud.is_story_playing() or hud.is_modal_open()) and Time.get_ticks_msec() < until:
		hud.get_cutscene_player().skip()
		hud.get_dialogue_box().finish()
		await _frames(2)
	hud.close_panel()
	await create_timer(0.3).timeout # the drawer slides out
	hud.refresh()
	await _frames(3)
	var quest := sim.quests.get_focused_quest()
	var title := hud.find_child("TrackerTitle", true, false) as Label
	var go := hud.find_child("TrackerGoButton", true, false) as Button
	_assert(not quest.is_empty() and title != null and title.text == str(quest["title"]), "the card names the quest")
	_assert(hud.find_child("TrackerFace", true, false) != null and hud.find_child("TrackerWhere", true, false) != null, "it shows who asked and where to go")
	_assert(go != null and go.is_visible_in_tree() and go.size.y >= 30.0, "its button is big enough to hit")
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		await _frames(4)
		var card := (hud.find_child("QuestTracker", true, false) as Control).get_global_rect()
		var mini := hud.get_mini_map().get_global_rect()
		var dock := (hud.find_child("BottomDock", true, false) as Control).get_global_rect()
		_assert(card.end.y <= mini.position.y and mini.end.y <= dock.position.y + 1.0 and mini.size.x > 150.0, "card, minimap and dock stand apart at %s" % size)


func _test_maps() -> void:
	walk.set_on_foot(true, true)
	walk.walker.place(Vector2(-0.7, -11.5))
	await _frames(20)
	var guide := hud.map_guide
	var mini := hud.get_mini_map().map
	var draws: Array[int] = [0]
	var on_draw := func() -> void: draws[0] += 1
	mini.draw.connect(on_draw)
	await _frames(4)
	mini.draw.disconnect(on_draw)
	_assert(draws[0] >= 3, "the minimap redraws every frame while visible: %d" % draws[0])
	mini._aim_at(mini.size)
	_assert(mini.to_map(walk.walker.spot()).distance_to(mini.size * 0.5) < 1.0, "the minimap follows the player")
	var yaw := deg_to_rad(scene.camera_rig.get_yaw())
	var ahead := walk.walker.spot() - Vector2(sin(yaw), cos(yaw)) * 3.0
	var up := mini.to_map(ahead) - mini.size * 0.5
	_assert(up.y < -5.0 and absf(up.x) < 0.5, "up on the minimap is up on the screen: %s" % up)
	_assert(guide.area_name(guide.focus()) == "Lyngvik Town", "it names the town")
	var ids := guide.places().map(func(p: Dictionary) -> String: return str(p["id"]))
	for id: String in ["OfficeHitbox", "ColdStoreHitbox", "NetLoftHitbox", "OwnerHitbox", "BoatHitbox", "NoticeBoard"] + HarborWalk.BUILDING_FRONTS.keys().map(func(p: String) -> String: return "Project_" + p):
		_assert(ids.has(id), "%s is on the map" % id)
	_assert(guide.people().size() >= 5, "so are the people")
	await _press(KEY_O)
	var panel := hud.get_panel("map") as MapPanel
	_assert(hud.get_active_panel() == "map" and panel.get_title().contains("Skarra"), "O opens the big map")
	panel.pick("ColdStoreHitbox")
	await _frames(2)
	(panel.find_child("MapGoButton", true, false) as Button).pressed.emit()
	await _frames(2)
	_assert(hud.get_active_panel() == "" and walk.walker.is_on_route(), "Walk there closes the map and goes")
	walk.walker.stop()
	for id: String in ["saltbridge", "kestrel_rock"]:
		sim.branches.unlock_branch(id)
		sim.set_view_harbor(id)
		await _frames(4)
		hud.get_dialogue_box().finish()
		_assert(guide.places().size() >= 5 and guide.area_name(guide.focus()) != "", "%s has a map" % id)
		_assert(ResourceLoader.exists(HarborMap.PICTURE % id) and not _dock("market").disabled, "with a picture, and its panels are open")
		hud.open_panel("map")
		await _frames(2)
		_assert(panel.get_title().contains(sim.get_harbor(id).name), "the big map shows %s" % id)
		hud.close_panel()

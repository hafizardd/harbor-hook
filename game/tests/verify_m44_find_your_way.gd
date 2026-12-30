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

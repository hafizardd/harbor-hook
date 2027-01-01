extends SceneTree
## M47: walking survives every menu, panel and camera move (playtest 2027-01-01).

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
	SaveGame.save_dir = "user://verify_m47_saves"
	scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(3)
	sim = scene.sim
	sim.autosave_enabled = false
	hud = scene.get_node("HUD/HarborHUD") as HarborHUD
	walk = scene.get_walk()
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	sim.unlocks.open_all()
	walk.set_on_foot(true, true)
	await _frames(5)
	await _test_menus()
	scene.queue_free()
	await _frames(2)
	print("M47_WALK_STAYS_OK" if _failures == 0 else "M47_WALK_STAYS_FAILED (%d)" % _failures)
	root.get_node("App").call("quit", 0 if _failures == 0 else 1)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
		await _frames(1)


## Walks a little and says whether the body moved.
func _moves() -> bool:
	walk.walker.place(HarborWalk.START)
	var from := walk.walker.spot()
	for act: String in ["cam_pan_left", "cam_pan_right", "cam_pan_up", "cam_pan_down"]:
		Input.action_press(act)
		await create_timer(0.15).timeout
		Input.action_release(act)
		if walk.walker.spot().distance_to(from) > 0.05:
			return true
	return false


func _check(what: String) -> void:
	await create_timer(0.3).timeout
	_assert(walk.is_walking(), "still on foot after " + what)
	_assert(await _moves(), "W A S D moves after " + what)
	walk.set_on_foot(true, true)


func _test_menus() -> void:
	await _check("the start")
	await _key(KEY_ESCAPE)
	_assert(hud.is_modal_open(), "Esc opens the menu")
	await _key(KEY_ESCAPE)
	await _check("the harbor menu")
	for id: String in hud._panels:
		hud.open_panel(id)
		await create_timer(0.25).timeout
		await _key(KEY_ESCAPE)
		await _check("the %s panel" % id)
	hud.open_sea_chart()
	await create_timer(0.25).timeout
	await _key(KEY_ESCAPE)
	await _check("the Sea Chart")
	hud.open_panel("fish")
	await create_timer(0.25).timeout
	hud.get_modal().visible = false
	await _check("the fishing choice")
	hud.open_harbor_menu()
	await create_timer(0.1).timeout
	hud.get_modal().open_settings()
	await create_timer(0.2).timeout
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	await _check("the settings page")
	scene.open_photo_mode()
	await create_timer(0.3).timeout
	await _key(KEY_ESCAPE)
	await _check("photo mode")
	await _key(KEY_2)
	await create_timer(0.3).timeout
	_assert(not walk.is_walking() and sim.talk.on_foot, "2 shows the town, a save still says walking")
	_assert(await _moves() or walk.is_walking(), "a step ends the look from above")
	await _check("a camera view")
	sim.harbor_tier_completed.emit({"tier": 2, "name": "Test"})
	_assert(not walk.is_walking(), "a new tier is shown from above")
	await create_timer(0.5).timeout
	hud.get_modal().visible = false
	for _i in 300:
		if walk.is_walking():
			break
		await create_timer(0.05).timeout
	await _check("a finished harbor upgrade")
	walk.toggle()
	Input.action_press("cam_pan_left")
	await create_timer(0.3).timeout
	Input.action_release("cam_pan_left")
	_assert(not walk.is_walking() and not sim.talk.on_foot, "R still leaves walking for good")

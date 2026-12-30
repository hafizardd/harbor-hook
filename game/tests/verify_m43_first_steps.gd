extends SceneTree
## The first day on foot with real key presses: W A S D has to move the player
## while Gunnar's tutorial holds the clock (#306, #309).

const KEYS: Array[Key] = [KEY_W, KEY_A, KEY_S, KEY_D]

var _failures: int = 0
var scene: Node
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


func _key(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)


## Holds a key for a moment and says how far that took the player.
func _hold(code: Key) -> float:
	walk.walker.place(HarborWalk.START)
	var from := walk.walker.spot()
	_key(code, true)
	var until := Time.get_ticks_msec() + 400
	while Time.get_ticks_msec() < until:
		await process_frame
	_key(code, false)
	await _frames(2)
	return walk.walker.spot().distance_to(from)


func _end_story() -> void:
	for _i in 200:
		if not hud.is_story_playing() and not hud.is_modal_open() and not scene.camera_rig.is_transitioning():
			return
		if hud.get_cutscene_player().is_playing():
			hud.get_cutscene_player().skip()
		elif hud.get_dialogue_box().visible:
			hud.get_dialogue_box().finish()
		await process_frame


func _run() -> void:
	SaveGame.save_dir = "user://verify_m43_saves"
	scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(3)
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	hud = scene.get_node("HUD/HarborHUD") as HarborHUD
	walk = scene.get_walk()
	walk.set_on_foot(true, true)
	sim.story.begin_new_game(true)
	await _frames(5)
	await _end_story()
	await _frames(10)
	print("state: step=%s locked=%s speed=%d paused=%s may_move=%s walking=%s" % [hud.guide.step_id(), hud.guide.is_locked(), hud._speed_level, scene.is_world_paused(), walk._may_move(), walk.is_walking()])
	_assert(hud.guide.is_locked() and hud.is_clock_stopped(), "the first day holds the clock")
	for code in KEYS:
		var far: float = await _hold(code)
		_assert(far > 0.2, "%s walks on the first day (%.2f m)" % [OS.get_keycode_string(code), far])
	hud.guide.skip()
	await _frames(3)
	_assert(not hud.is_clock_stopped(), "time runs once the first day is skipped")
	_assert(await _hold(KEY_A) > 0.2, "A walks after skipping")
	hud.toggle_pause()
	await _frames(3)
	_assert(await _hold(KEY_A) < 0.05, "Pause still holds the player")
	hud.toggle_pause()
	await _frames(3)
	_assert(await _hold(KEY_A) > 0.2, "and lets go again")
	scene.queue_free()
	await _frames(2)
	await _test_continue()
	print("M43_FIRST_STEPS_OK" if _failures == 0 else "M43_FIRST_STEPS_FAILED (%d)" % _failures)
	root.get_node("App").call("quit", 0 if _failures == 0 else 1)


## A new game is saved before its story starts. Continue on that save starts it.
func _test_continue() -> void:
	var fresh := HarborSim.new()
	_assert(fresh.save_slot("slot_3"), "a new game is saved at once")
	root.get_node("SceneRouter").set_pending_params({"load_save": true, "load_path": SaveGame.slot_path("slot_3")})
	scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(5)
	(scene.sim as HarborSim).autosave_enabled = false
	hud = scene.get_node("HUD/HarborHUD") as HarborHUD
	walk = scene.get_walk()
	_assert(scene.sim.story.has_begun() and hud.guide.step_id() == "welcome", "the first day begins")
	_assert(hud.is_story_playing(), "with the ferry")
	await _end_story()
	await _frames(10)
	_assert(await _hold(KEY_W) > 0.2, "and W walks there too")
	scene.queue_free()
	await _frames(2)

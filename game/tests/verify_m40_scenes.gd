extends SceneTree
## Scenes with people in them (#304): whoever speaks is on stage and in the shot,
## the everyday people step aside, and skipping leaves nothing behind.

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0
var _sounds: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)
		printerr("FAIL: ", what)


func _run() -> void:
	SaveGame.save_dir = "user://verify_m40"
	root.size = Vector2i(1280, 720)
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await create_timer(0.4).timeout
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	var walk: HarborWalk = scene.get_walk()
	var player := walk.hud.get_cutscene_player()
	var box := walk.hud.get_dialogue_box()
	player.skip()
	box.finish()
	await process_frame
	player.sound_wanted.connect(func(sfx: String) -> void: _sounds.append(sfx))
	_test_data(sim, walk)
	for id: String in sim.story.cutscenes:
		await _play(id, player, box, walk)
	_assert(_sounds.has("bell") and _sounds.has("crowd"), "scenes have sounds (%s)" % [_sounds])
	await _test_talks(sim, walk, player, box)
	await _test_skip(walk, player, box)
	print("verify_m40_scenes: %d checks, %d failures" % [_checks, _failures.size()])
	root.get_node("App").call("quit", 1 if not _failures.is_empty() else 0)


func _test_data(sim: HarborSim, walk: HarborWalk) -> void:
	for id: String in sim.story.cutscenes:
		var data := sim.story.get_cutscene(id)
		var who: Dictionary = {}
		for a: Dictionary in data["cast"] as Array:
			_assert(not who.has(str(a["who"])), "%s: %s is there once" % [id, a["who"]])
			who[str(a["who"])] = true
			var at := Vector2(float(a["at"][0]), float(a["at"][1]))
			_assert(walk.map.floor_at(at.x, at.y) > 0.2 and walk.map.nearest_stand(at.x, at.y).distance_to(at) < 2.0, "%s: %s has ground to stand on" % [id, a["who"]])
		for line: Dictionary in sim.story.get_dialogue(str(data["dialogue_id"]))["lines"] as Array:
			_assert(who.has(CutscenePlayer.seen_in(line)), "%s: %s is in the cast" % [id, CutscenePlayer.seen_in(line)])


## Every line, by its first answer.
func _play(id: String, player: CutscenePlayer, box: DialogueBox, walk: HarborWalk) -> void:
	_assert(player.play_cutscene(id, true), id + " plays")
	await process_frame
	player.set("_cam_done", true)
	player.call("_cut", 0)
	var mine := str(player.get("_current_id"))
	for _i in 12:
		if not box.is_active() or str(player.get("_current_id")) != mine:
			break
		await process_frame
		var line: Dictionary = (box.get("_lines") as Array)[int(box.get("_line_idx"))]
		var shots: Dictionary = (player.get("_current_data") as Dictionary).get("shots", {})
		var who := str((shots.get(str(box.get("_line_idx")), {}) as Dictionary).get("who", CutscenePlayer.seen_in(line)))
		_assert(_in_shot(walk, who), "%s: %s is on screen for \"%s\"" % [id, who, str(line["text"]).left(30)])
		_assert(not walk.folk.visible, "%s: nobody is there twice" % id)
		box.reveal_instant()
		if (line.get("choices", []) as Array).is_empty():
			box.advance()
		else:
			box.choose(0)
	player.skip()
	await process_frame
	_assert(not walk.stage.is_open() and walk.folk.visible and walk.stage.get_child_count() == 0, id + " leaves the stage empty")


## The head is inside the picture, above the card and not behind the camera.
func _in_shot(walk: HarborWalk, who: String) -> bool:
	var node := walk.stage.actor(who)
	if node == null or not node.is_visible_in_tree():
		return false
	var head := node.global_position + Vector3(0.0, 0.7 * node.scale.x, 0.0)
	var cam := walk.rig.camera
	var at := cam.unproject_position(head)
	return not cam.is_position_behind(head) and Rect2(120.0, 60.0, 1040.0, 440.0).has_point(at)


## Story talks bring their people along; everyday words do not.
func _test_talks(sim: HarborSim, walk: HarborWalk, player: CutscenePlayer, box: DialogueBox) -> void:
	walk.set_on_foot(false, true)
	for id: String in ["c1_torn_page", "c4_fourth_page", "f_voice_ebbe"]:
		sim.dialogue_requested.emit(id)
		await process_frame
		_assert(box.is_active() and player.is_playing() and walk.stage.is_open(), id + " is staged")
		var line: Dictionary = (box.get("_lines") as Array)[0]
		_assert(_in_shot(walk, CutscenePlayer.seen_in(line)), id + ": the speaker is on screen")
		var before := sim.story.seen_cutscenes.size()
		player.skip()
		await process_frame
		_assert(not player.is_playing() and not box.is_active() and not walk.stage.is_open(), id + " can be skipped")
		_assert(sim.story.has_seen_dialogue(id) and sim.story.seen_cutscenes.size() == before, id + " counts as heard, not as a scene")
	sim.dialogue_requested.emit("gunnar_chat")
	await process_frame
	_assert(box.is_active() and not player.is_playing(), "everyday words open the card alone")
	box.finish()


## At any point, and with reduced motion, where everybody stands still from the start.
func _test_skip(walk: HarborWalk, player: CutscenePlayer, box: DialogueBox) -> void:
	var xf := walk.rig.camera.global_transform
	for steps in 3:
		player.play_cutscene("s9_empty_nets", true)
		for _i in steps * 4:
			await process_frame
		if steps == 2:
			box.reveal_instant()
			box.advance()
		player.skip()
		_assert(not player.is_playing() and not walk.stage.is_open(), "skipped after %d frames" % (steps * 4))
	_assert(walk.rig.camera.global_position.distance_to(xf.origin) < 3.0, "the camera is back")
	var settings := root.get_node("/root/Settings")
	settings.call("set_reduce_motion", true, false)
	player.play_cutscene("s1_ferry_arrival", true)
	var owner_at := walk.stage.actor("owner").position
	await process_frame
	await process_frame
	var eye := walk.rig.camera.global_position
	for _i in 5:
		await process_frame
	_assert(walk.stage.actor("owner").position.is_equal_approx(owner_at) and walk.rig.camera.global_position.is_equal_approx(eye), "reduced motion: nobody walks and the camera holds")
	player.skip()
	settings.call("set_reduce_motion", false, false)

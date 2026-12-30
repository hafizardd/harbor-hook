extends SceneTree
## Dev-only: every line of the story scenes, to see who is on screen (#304).
## godot_hidden.ps1 res://tools/capture_m40.gd <out_dir> <w> <h> <scene,scene,...|talk:<id>>


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[1]), int(args[2]))
	DirAccess.make_dir_recursive_absolute(args[0])
	SaveGame.save_dir = "user://capture_m40"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await create_timer(0.4).timeout
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	var hud: HarborHUD = scene.get_walk().hud
	hud.guide.visible = false
	var player := hud.get_cutscene_player()
	var box := hud.get_dialogue_box()
	sim.town.npc_met["calder_voss"] = true
	player.skip()
	box.finish()
	scene.get_walk().set_on_foot(false, true)
	(scene.get_walk().time_of_day as TimeOfDay).set_time(0.4)
	for id in args[3].split(","):
		player.cutscene_finished.emit("")
		if id.begins_with("talk:"):
			sim.dialogue_requested.emit(id.trim_prefix("talk:"))
			id = id.trim_prefix("talk:")
		else:
			player.play_cutscene(id, true)
			await create_timer(2.6).timeout
			await _shot(args[0], id + "_open")
			await create_timer(3.4).timeout
		for n in 9:
			if not box.is_active():
				break
			await create_timer(0.9).timeout
			box.reveal_instant()
			await _shot(args[0], "%s_%d" % [id, n])
			var line: Dictionary = (box.get("_lines") as Array)[int(box.get("_line_idx"))]
			if (line.get("choices", []) as Array).is_empty():
				box.advance()
			else:
				box.choose(0)
		(player.get("_never_check") as CheckBox).button_pressed = false
		player.set("_current_data", {})
		player.finish()
		await create_timer(0.2).timeout
	print("M40_CAPTURE_OK")
	root.get_node("App").call("quit", 0)


func _shot(dir: String, shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(shot_name + ".png"))

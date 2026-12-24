extends SceneTree
## Dev-only: the free demo's last card and its line in the main menu (#106).
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m29.gd <out_dir>

var _out := "user://m29"


func _initialize() -> void:
	_run.call_deferred()


func _shot(shot_name: String) -> void:
	for _i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.save_dir = "user://capture_m29_saves"
	Demo.forced = true
	var menu := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	var scene: Node
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(2560, 1440)]:
		root.size = size
		if size.x == 1280:
			await _shot("menu")
			menu.queue_free()
			scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
			root.add_child(scene)
			for _i in 6:
				await process_frame
			var sim: HarborSim = scene.get("sim")
			sim.autosave_enabled = false
			(scene.get_node("HUD/HarborHUD") as HarborHUD).get_modal().show_demo_end()
		await _shot("end_%d" % size.x)
	Demo.forced = false
	root.get_node("App").call("quit", 0)

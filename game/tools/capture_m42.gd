extends SceneTree
## Dev-only: picking a difficulty (#308), in New Harbor and in Settings.
## godot_hidden.ps1 res://tools/capture_m42.gd <out_dir> <w> <h> [locale]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[1]), int(args[2]))
	DirAccess.make_dir_recursive_absolute(args[0])
	SaveGame.save_dir = "user://capture_m42"
	if args.size() > 3:
		TranslationServer.set_locale(args[3])
	var menu := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await create_timer(0.8).timeout
	menu.show_view("new", false)
	await _shot(args[0], "new_harbor_1")
	menu.show_new_step(2)
	await _shot(args[0], "new_harbor_2")
	menu.queue_free()
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await create_timer(0.5).timeout
	scene.sim.autosave_enabled = false
	scene.sim.difficulty.begin("salty")
	var hud: HarborHUD = scene.get_walk().hud
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.get_modal().show_harbor_menu()
	hud.get_modal().open_settings()
	await _shot(args[0], "settings")
	(hud.get_modal().find_child("Difficulty_calm", true, false) as Button).pressed.emit()
	await _shot(args[0], "settings_ask")
	print("CAPTURE_M42_OK")
	root.get_node("App").call("quit", 0)


func _shot(dir: String, title: String) -> void:
	await create_timer(0.7).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(title + ".png"))

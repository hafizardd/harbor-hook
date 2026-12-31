extends SceneTree
## Dev-only: the main menu with its footer, and the credits top, bottom and unfolded.
## godot_hidden.ps1 res://tools/capture_m45.gd <out_dir> [w h] [locale]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 2:
		root.size = Vector2i(int(args[1]), int(args[2]))
	if args.size() > 3:
		TranslationServer.set_locale(args[3])
	var menu: Node = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	while menu.call("is_menu_loading"):
		await process_frame
	await create_timer(1.0).timeout
	await _shot(args[0], "menu")
	menu.call("show_view", "credits", false)
	await create_timer(0.6).timeout
	await _shot(args[0], "credits")
	var page := menu.find_child("CreditsPage", true, false) as CreditsPage
	(page.find_child("License_ofl", true, false) as Button).button_pressed = true
	await process_frame
	await process_frame
	(page.find_child("CreditsScroll", true, false) as ScrollContainer).scroll_vertical = 420
	await _shot(args[0], "credits_license")
	menu.queue_free()
	await process_frame
	print("M45_CAPTURE_OK")
	root.get_node("App").call("quit", 0)


func _shot(dir: String, shot_name: String) -> void:
	for _i in 3:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [dir, shot_name])

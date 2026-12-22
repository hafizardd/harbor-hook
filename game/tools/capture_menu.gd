extends SceneTree
## Dev-only: renders the main menu and the fishing view, saving screenshots.
func _initialize() -> void:
	call_deferred("_run") # autoloads exist only after the first idle


func _run() -> void:
	var out_dir: String = OS.get_cmdline_user_args()[0]
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	for i in range(90):
		await process_frame
	root.get_texture().get_image().save_png(out_dir + "/shot_menu.png")
	menu.queue_free()
	await process_frame
	var scene: Node = load("res://scenes/harbor_spike.tscn").instantiate()
	root.add_child(scene)
	for i in range(5):
		await process_frame
	scene.get_node("DioramaCamera").set_view_mode(DioramaCamera.ViewMode.FISHING)
	for i in range(80):
		await process_frame
	root.get_texture().get_image().save_png(out_dir + "/shot_fishing.png")
	print("saved menu+fishing")
	root.get_node("App").call("quit", 0)

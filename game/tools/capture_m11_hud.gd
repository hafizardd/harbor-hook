extends SceneTree
## Dev-only: renders the M11 Harbor Board (tier 2 Dock, buildings on plots E
## and F), the scrolled building shelf, 2560x1440 and the tier reveal modal.
## Usage: godot --path game --rendering-driver opengl3 -s res://tools/capture_m11_hud.gd -- <out_dir>

var _out_dir := "user://"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out_dir = args[0] if args.size() > 0 else "user://"
	if not DirAccess.dir_exists_absolute(_out_dir):
		DirAccess.make_dir_recursive_absolute(_out_dir)
	root.size = Vector2i(1280, 720)

	var scene: Node = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for _i in range(6):
		await process_frame
	scene._time_of_day.running = false
	scene._time_of_day.set_time(0.32)

	var sim: HarborSim = scene.sim
	sim.unlocks.open_all()
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	hud.set_speed(0)
	_seed(sim)
	hud.refresh()
	hud.open_panel("build")
	for _i in range(14):
		await process_frame
	hud._toast_timer = 0.0
	hud._toast_panel.visible = false
	await _frames(2)
	_save("harbor_board", "1280x720")

	var panel := hud.get_panel("build") as BuildPanel
	panel.select_plot("e")
	await _frames(8)
	if panel.scroll_box != null:
		panel.scroll_box.scroll_vertical = 440
		await _frames(6)
		_save("harbor_board_map", "1280x720")
		panel.scroll_box.scroll_vertical = 10000
		await _frames(4)
		_save("harbor_board_shelf", "1280x720")
		panel.scroll_box.scroll_vertical = 0
		await _frames(2)

	root.size = Vector2i(2560, 1440)
	await _frames(8)
	_save("harbor_board", "2560x1440")

	hud.close_panel()
	await _frames(4)
	sim.harbor_tier_completed.emit(sim.get_tier_info(3))
	await _frames(10)
	_save("harbor_reveal", "2560x1440")
	root.size = Vector2i(1280, 720)
	await _frames(6)
	_save("harbor_reveal", "1280x720")

	var app := root.get_node_or_null("App")
	if app != null and app.has_method("quit"):
		app.call("quit")
	else:
		quit()


func _seed(sim: HarborSim) -> void:
	sim.debug_set_tier(2)
	sim.company.money = 5200.0
	sim.company.reputation = 2.1
	sim.story.chapter = "ch2"
	sim.unlock_smoker()
	sim.upgrade_cold_store()
	sim.upgrade_net_loft()
	sim.build_on_plot("e", "crew_mess")
	sim.build_on_plot("f", "training_shed")
	sim.town.set_project_open("pella_cafe", true)
	sim.town.set_project_open("lighthouse", true)
	sim.company.money = 12450.0
	sim.company.reputation = 2.6


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _save(shot: String, res: String) -> void:
	root.get_texture().get_image().save_png("%s/%s_%s.png" % [_out_dir, shot, res])
	print("saved ", shot, " ", res)

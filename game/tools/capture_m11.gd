extends SceneTree
## Dev-only: renders the M11 tier 1 harbor, tier construction site and a built-up
## tier 4 port (new plot rooms, town restoration, staff), saves PNGs and prints
## draw-call / fps numbers. No class_name; not shipped in the game flow.
## Usage: godot --path game --rendering-driver opengl3 -s res://tools/capture_m11.gd -- <out_dir>

var _out_dir := "user://"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out_dir = args[0] if args.size() > 0 else "user://"
	if not DirAccess.dir_exists_absolute(_out_dir):
		DirAccess.make_dir_recursive_absolute(_out_dir)
	root.size = Vector2i(1600, 900)

	var scene: Node = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	var sim: HarborSim = scene.sim
	var cam: DioramaCamera = scene.get_node("DioramaCamera") as DioramaCamera
	var tod: TimeOfDay = scene._time_of_day
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	tod.running = false
	hud.set_speed(0)

	# --- Tier 1: day, golden hour, night ---
	sim.company.money = 1200.0
	for shot in [["tier1_day", 0.32], ["tier1_golden", 0.68], ["tier1_night", 0.86]]:
		tod.set_time(float(shot[1]))
		await _frames(18)
		_save(str(shot[0]))
		if str(shot[0]) == "tier1_day":
			_print_stats("TIER1")

	# --- Construction in progress at tier 1 -> Dock ---
	sim.company.money = 3000.0
	sim.company.reputation = 1.5
	sim.story.chapter = ""
	sim.start_tier_upgrade()
	cam.jump_to_bookmark("town")
	tod.set_time(0.42)
	await _frames(55)
	_save("construction_day")
	hud.visible = false
	cam.set_tier(1, true)
	cam._target_pan = Vector3(1.0, 0.0, -5.6)
	cam._current_pan = cam._target_pan
	cam._apply_diorama_transform()
	await _frames(45)
	_save("construction_close")

	# --- Tier 4: built port with plot rooms + town projects ---
	sim.debug_set_tier(4)
	sim.company.money = 20000.0
	sim.company.reputation = 3.5
	sim.unlock_smoker()
	sim.upgrade_cold_store()
	sim.upgrade_net_loft()
	sim.build_on_plot("e", "crew_mess")
	sim.build_on_plot("f", "bait_station")
	sim.build_on_plot("g", "aquarium")
	sim.build_on_plot("h", "cannery")
	for pid in ["pella_cafe", "lighthouse", "slipway", "fish_market_hall", "ice_house", "festival_stage"]:
		sim.town.set_project_open(pid, true)
	sim.company.money = 18000.0
	for member in sim.get_available_staff().slice(0, 2):
		sim.hire_staff(str(member["id"]))

	hud.visible = true
	cam.set_tier(4, true)
	cam.jump_to_bookmark("cove")
	await _frames(45)
	_save("tier4_day")
	_print_stats("")

	tod.set_time(0.86)
	await _frames(12)
	_save("tier4_night")

	tod.set_time(0.32)
	cam.rotate_step(1)
	await _frames(45)
	_save("tier4_rot")

	cam.jump_to_bookmark("town")
	tod.set_time(0.62)
	await _frames(50)
	_save("tier4_town")

	# Clean world shots without the HUD: overview + close views of the new plot rooms.
	hud.visible = false
	cam.jump_to_bookmark("cove")
	cam.step_zoom(1)
	cam._target_pan = Vector3(0.0, 0.0, -3.5)
	cam._current_pan = cam._target_pan
	cam._apply_diorama_transform()
	tod.set_time(0.42)
	await _frames(30)
	_save("tier4_overview")

	cam.step_zoom(-1)
	cam._target_pan = Vector3(-9.0, 0.0, -6.6)
	cam._current_pan = cam._target_pan
	cam._apply_diorama_transform()
	await _frames(20)
	_save("plot_rooms_e_g")

	cam._target_pan = Vector3(9.0, 0.0, -6.6)
	cam._current_pan = cam._target_pan
	cam._apply_diorama_transform()
	await _frames(20)
	_save("plot_rooms_f_h")

	for spec in [["e", Vector3(-7.8, 0.0, -6.2)], ["g", Vector3(-10.2, 0.0, -7.8)],
			["f", Vector3(7.8, 0.0, -6.2)], ["h", Vector3(10.2, 0.0, -7.8)]]:
		cam._target_pan = spec[1]
		cam._current_pan = spec[1]
		cam._apply_diorama_transform()
		await _frames(12)
		_save("room_" + str(spec[0]))

	var app := root.get_node_or_null("App")
	if app != null and app.has_method("quit"):
		app.call("quit")
	else:
		quit()


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _save(shot: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png("%s/%s.png" % [_out_dir, shot])
	print("M11_CAPTURE saved ", shot)


func _print_stats(tag: String) -> void:
	var draw_calls := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var fps := Engine.get_frames_per_second()
	var size := root.get_texture().get_size()
	if tag == "":
		print("M11_CAPTURE draw_calls=%d fps=%.1f size=%dx%d" % [draw_calls, fps, size.x, size.y])
	else:
		print("M11_CAPTURE_%s draw_calls=%d fps=%.1f size=%dx%d" % [tag, draw_calls, fps, size.x, size.y])

extends SceneTree
## Dev-only: renders the M11 tier 1 harbor, tier construction site and a built-up
## tier 4 port (new plot rooms, town restoration, staff), saves PNGs and measures
## Tier 4 draw calls / fps with and without the HUD. No class_name; not shipped in
## the game flow.
## Usage: godot --path game --rendering-driver opengl3 -s res://tools/capture_m11.gd -- <out_dir> [WxH]

const PERF_FRAMES := 90

var _out_dir := "user://"
var _vp := Vector2i(1280, 720)


func _initialize() -> void:
	call_deferred("_run")


func _parse_viewport(args: PackedStringArray) -> void:
	for arg in args:
		var parts := arg.to_lower().split("x")
		if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
			var w := int(parts[0])
			var h := int(parts[1])
			if w >= 320 and h >= 240:
				_vp = Vector2i(w, h)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out_dir = args[0] if args.size() > 0 else "user://"
	_parse_viewport(args)
	if not DirAccess.dir_exists_absolute(_out_dir):
		DirAccess.make_dir_recursive_absolute(_out_dir)
	root.size = _vp
	if not OS.has_feature("web"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("M11_CAPTURE viewport=%dx%d" % [_vp.x, _vp.y])

	var scene: Node = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	scene.pause_freezes_world = false # film the crew at work on a stopped clock
	await _frames(6)
	var sim: HarborSim = scene.sim
	sim.unlocks.open_all()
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
	cam._target_pan = Vector3(-1.6, 0.0, -5.8)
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

	cam.set_tier(4, true)
	cam.jump_to_bookmark("cove")
	tod.set_time(0.42)
	hud.visible = false
	await _frames(30)
	var perf_3d := await _measure()
	hud.visible = true
	await _frames(15)
	var perf_total := await _measure()
	_print_perf(perf_3d, perf_total)

	await _frames(20)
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
	cam._target_pan = Vector3(-7.8, 0.0, -6.5)
	cam._current_pan = cam._target_pan
	cam._apply_diorama_transform()
	await _frames(20)
	_save("plot_rooms_e_g")

	cam._target_pan = Vector3(4.8, 0.0, -6.7)
	cam._current_pan = cam._target_pan
	cam._apply_diorama_transform()
	await _frames(20)
	_save("plot_rooms_f_h")

	for spec in [["e", Vector3(-5.8, 0.0, -6.4)], ["g", Vector3(-9.8, 0.0, -6.4)],
			["f", Vector3(2.8, 0.0, -6.4)], ["h", Vector3(6.8, 0.0, -7.05)]]:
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


## Averages wall-clock fps and records max draw calls over PERF_FRAMES rendered frames.
func _measure() -> Dictionary:
	await RenderingServer.frame_post_draw
	var t0 := Time.get_ticks_usec()
	var max_draw_calls := 0
	for _i in range(PERF_FRAMES):
		await RenderingServer.frame_post_draw
		var dc := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		max_draw_calls = maxi(max_draw_calls, dc)
	var elapsed := maxf(float(Time.get_ticks_usec() - t0) / 1000000.0, 0.0001)
	return {"fps": float(PERF_FRAMES) / elapsed, "draw_calls": max_draw_calls}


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


func _print_perf(perf_3d: Dictionary, perf_total: Dictionary) -> void:
	var result := {
		"bench": "m11_tier4",
		"platform": "web" if OS.has_feature("web") else OS.get_name(),
		"renderer": RenderingServer.get_video_adapter_name(),
		"viewport": "%dx%d" % [_vp.x, _vp.y],
		"draw_calls_3d": int(perf_3d["draw_calls"]),
		"draw_calls_total": int(perf_total["draw_calls"]),
		"fps_avg_3d": snappedf(float(perf_3d["fps"]), 0.1),
		"fps_avg_total": snappedf(float(perf_total["fps"]), 0.1),
		"frames": PERF_FRAMES,
	}
	print("M11_PERF " + JSON.stringify(result))

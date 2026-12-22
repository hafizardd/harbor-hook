extends SceneTree
## Dev-only: renders one branch scenery set (M16) in the real harbor lighting,
## with stand-in rooms on its plots, and prints draw calls.
## Usage: godot --path game --rendering-driver opengl3 -s res://tools/preview_branch_set.gd -- <set script> <out_dir> [quick]
## e.g. ... -- res://scripts/saltbridge_set.gd C:/tmp/shots quick

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[1] if args.size() > 1 else "user://"
	var quick := args.has("quick")
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	var scene: Node = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)
	(scene.get_node("HUD") as CanvasLayer).visible = false
	var world := scene.get_node("HarborWorld") as Node3D
	for n in world.get_children():
		if n is Node3D and not (n.name in ["SeaSurface", "WeatherVFX"]):
			(n as Node3D).visible = false
			n.process_mode = Node.PROCESS_MODE_DISABLED
	var tod: TimeOfDay = scene._time_of_day
	tod.running = false
	var branch: BranchSet = (load(args[0]) as GDScript).new()
	world.add_child(branch)
	branch.build(tod)
	branch.apply_tier(2, false)
	for spec: Array in [["a", "office"], ["b", "cold"], ["c", "crew_mess"]]:
		var room := CutawayRoom.new()
		room.room_kind = str(spec[1])
		room.room_size = CutawayRoom.default_room_size(room.room_kind)
		room.position = BranchSet.PLOT_CENTERS[spec[0]]
		world.add_child(room)
	for i in 3:
		var boat := HarborArt.model("watercraft-kit", "boat-fishing-small", 1.15)
		boat.position = BranchSet.BERTHS[i] + Vector3(0, -0.32, 0)
		boat.rotation.y = PI * 0.5
		world.add_child(boat)
	var sea := scene._sea_mat as ShaderMaterial
	sea.set_shader_parameter("rect_a", branch.foam_rect_a)
	sea.set_shader_parameter("rect_b", branch.foam_rect_b)
	sea.set_shader_parameter("use_shore_mask", 1.0 if branch.shore_mask_path != "" else 0.0)
	if branch.shore_mask_path != "":
		sea.set_shader_parameter("shore_mask", load(branch.shore_mask_path))
		sea.set_shader_parameter("shore_bounds", branch.shore_bounds)
	var cam: DioramaCamera = scene.get_node("DioramaCamera") as DioramaCamera
	cam.pan_bounds = branch.pan_bounds
	# name, time of day, yaw step, zoom, focus
	var shots: Array = [["day_mid", 0.32, 0, 1, Vector2.ZERO], ["day_far", 0.32, 0, 2, Vector2(0, -2)], ["night_mid", 0.86, 0, 1, Vector2.ZERO]]
	if not quick:
		shots += [["golden_landmark", 0.68, 0, 1, branch.landmark], ["day_yaw1", 0.32, 1, 1, Vector2.ZERO], ["day_yaw2", 0.32, 2, 1, Vector2.ZERO],
			["day_yaw3", 0.32, 3, 1, Vector2.ZERO], ["day_near", 0.32, 0, 0, Vector2(2, 1)]]
	for s: Array in shots:
		tod.set_time(float(s[1]))
		cam.yaw_step = int(s[2])
		cam._target_yaw_deg = cam.base_yaw_degrees + 90.0 * int(s[2])
		cam._current_yaw_deg = cam._target_yaw_deg
		cam.zoom_index = int(s[3])
		cam._target_view_height = cam.zoom_steps[cam.zoom_index]
		cam._current_view_height = cam._target_view_height
		cam._target_pitch_deg = cam._pitch_for_zoom(cam.zoom_index)
		cam._current_pitch_deg = cam._target_pitch_deg
		cam._target_pan = Vector3((s[4] as Vector2).x, 0, (s[4] as Vector2).y)
		cam._current_pan = cam._target_pan
		await _frames(12)
		for room in world.find_children("*", "CutawayRoom", true, false):
			(room as CutawayRoom).update_for_camera(cam.camera)
		await _frames(8)
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, s[0]])
		print("SHOT %s draws=%d" % [s[0], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	scene.queue_free()
	await _frames(3)
	root.get_node("App").call("quit", 0)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame

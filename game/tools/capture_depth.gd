extends SceneTree
## Dev-only: map depth screenshots (PLAN §0d, PR 6): the three harbors at every
## rotation and zoom, and the backdrop of every fishing ground. Prints draw calls.
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_depth.gd <out_dir> [WxH] [groups: skarra,saltbridge,kestrel_rock,grounds,light]

var _out: String = "user://"
var _scene: Node
var _cam: DioramaCamera


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://"
	var wh := (args[1] if args.size() > 1 else "1280x720").split("x")
	root.size = Vector2i(int(wh[0]), int(wh[1]))
	var groups: PackedStringArray = args[2].split(",") if args.size() > 2 else PackedStringArray(["skarra", "saltbridge", "kestrel_rock", "grounds", "light"])
	DirAccess.make_dir_recursive_absolute(_out)
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(4)
	_cam = _scene.get_node("DioramaCamera") as DioramaCamera
	var sim: HarborSim = _scene.sim
	var hud := _scene.get_node("HUD/HarborHUD") as HarborHUD
	hud.get_dialogue_box().finish()
	_scene._time_of_day.running = false
	_scene._time_of_day.set_time(0.34)
	for hid: String in ["skarra", "saltbridge", "kestrel_rock"]:
		if not groups.has(hid):
			continue
		if hid != "skarra":
			sim.branches.unlock_branch(hid)
			sim.set_view_harbor(hid)
			await _frames(4)
		hud.visible = false
		for zoom: int in [1, 2, 0]:
			while _cam.zoom_index != zoom:
				_cam.step_zoom(signi(zoom - _cam.zoom_index))
			for turn in (4 if zoom > 0 else 1):
				await _frames(40)
				_shot("%s_z%d_r%d" % [hid, zoom, turn])
				if zoom > 0:
					_cam.rotate_step(1)
	if groups.has("light"):
		sim.set_view_harbor("skarra")
		_cam.jump_to_bookmark("town")
		_cam.step_zoom(1)
		hud.visible = false
		for spec: Array in [["dawn", 0.03], ["golden", 0.66], ["night", 0.88]]:
			_scene._time_of_day.set_time(spec[1])
			await _frames(40)
			_shot("light_%s" % spec[0])
		_scene._time_of_day.set_time(0.34)
	if groups.has("grounds"):
		sim.set_view_harbor("skarra")
		var f := _scene.get_node("HarborWorld/Fishing3D") as Fishing3D
		_scene.enter_view("fishing", {"mode": "boat"})
		await _frames(70)
		for g: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/grounds.json"))["grounds"]:
			var cfg: Dictionary = _scene.fishing_config()
			cfg["ground"] = str(g["id"])
			cfg["bands"] = g["bands"]
			f.begin(cfg)
			_scene.apply_ground_water(f.view.get_backdrop())
			await _frames(75)
			_shot("ground_%s" % g["id"])
	_scene.queue_free()
	await _frames(3)
	print("DEPTH_CAPTURE_OK")
	root.get_node("App").call("quit", 0)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(shot_name: String) -> void:
	print("%s: %d draw calls" % [shot_name, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	root.get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))

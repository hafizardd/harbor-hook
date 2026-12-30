extends SceneTree
## Contact sheet of every look: front and back, or random player looks (#302, #303).
## Usage: tools/godot_hidden.ps1 res://tools/capture_looks.gd <out_dir> [owner]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://looks"
	DirAccess.make_dir_recursive_absolute(out)
	var ids: Array = (CharacterLook.data()["looks"] as Dictionary).keys()
	if args.size() > 1:
		ids = []
		var rng := RandomNumberGenerator.new()
		rng.seed = 4
		for _i in 40:
			ids.append(CharacterLook.random_owner(rng))
	root.size = Vector2i(1800, 1300)
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#b9d0d4")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.95, 0.90, 0.82)
	env.environment.ambient_light_energy = 0.62
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 5.6
	cam.position = Vector3(3.5, 1.6 - 2.05, 10)
	cam.rotation_degrees.x = -8
	world.add_child(cam)
	cam.current = true
	var t0 := Time.get_ticks_usec()
	for i in ids.size():
		for back in 2:
			if ids.size() > 30 and args.size() > 1 and back == 1:
				continue
			var p := HarborArt.model("mini-characters", str(ids[i]), 1.0)
			var col := i % 9
			world.add_child(p)
			p.position = Vector3(col * 0.86 + back * 0.0, -float(i / 9) * 1.02, 0)
			p.rotation_degrees.y = 25.0 if back == 0 else 205.0
			p.name = "P%d_%d" % [i, back]
			HarborArt.play_anim(p, "idle", 0.0)
			p.visible = back == 0
	print("built ", ids.size(), " looks in ", (Time.get_ticks_usec() - t0) / 1000.0, " ms (two each)")
	for shot in 2:
		for c in world.get_children():
			if str(c.name).begins_with("P"):
				(c as Node3D).visible = str(c.name).ends_with("_%d" % shot)
		for _i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%d.png" % [out, "owner" if args.size() > 1 else "looks", shot])
	print("LOOKS_CAPTURE_OK")
	root.get_node("App").call("quit", 0)

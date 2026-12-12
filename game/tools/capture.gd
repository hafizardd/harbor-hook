extends SceneTree
## Dev-only: renders the harbor scene and saves screenshots.
## Usage: godot --path game -s res://tools/capture.gd -- <out_dir> [populated]
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://"
	var populated := args.size() > 1 and args[1] == "populated"
	root.size = Vector2i(1600, 900)
	var scene: Node = load("res://scenes/harbor_spike.tscn").instantiate()
	root.add_child(scene)
	for i in range(4):
		await process_frame
	var sim: HarborSim = scene.sim
	var cam: DioramaCamera = scene.get_node("DioramaCamera")
	var tod: TimeOfDay = scene._time_of_day
	tod.running = false
	if populated:
		sim.money = 5000.0
		sim.unlock_smoker()
		sim.upgrade_net_loft()
		for s in sim.get_available_staff().slice(0, 3):
			sim.hire_staff(str(s["id"]))
		sim.plan_trip("harbor_shallows", "", "crew")
		for d in range(3):
			sim.tick_day()
		if not sim.cold_store.is_empty():
			sim.start_smoking(int(sim.cold_store[0]["id"]))
	var shots := [["day", 0.32, 1, 0], ["golden", 0.68, 1, 0], ["night", 0.86, 1, 0], ["close", 0.4, 0, 0], ["rot", 0.45, 1, 1], ["far", 0.3, 2, 0]]
	for s in shots:
		tod.set_time(s[1])
		while cam.zoom_index != s[2]:
			cam.step_zoom(signi(s[2] - cam.zoom_index))
		if s[3] != 0 and cam.yaw_step == 0:
			cam.rotate_step(1)
		elif s[3] == 0 and cam.yaw_step != 0:
			cam.rotate_step(-cam.yaw_step)
		for i in range(70):
			await process_frame
		var img := root.get_texture().get_image()
		img.save_png("%s/shot_%s.png" % [out_dir, s[0]])
		print("saved ", s[0])
	quit()

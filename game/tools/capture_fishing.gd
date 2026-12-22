extends SceneTree
## Dev-only: renders the 3D fishing view through each phase and saves
## screenshots, plus an fps sample (spike gate #18).
## Usage: godot --path game --rendering-driver opengl3 -s res://tools/capture_fishing.gd -- <out_dir> [pier|boat] [WxH]
func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://"
	var mode: String = args[1] if args.size() > 1 else "pier"
	var res_str: String = args[2] if args.size() > 2 else "1600x900"
	var parts := res_str.split("x")
	root.size = Vector2i(int(parts[0]), int(parts[1])) if parts.size() == 2 else Vector2i(1600, 900)
	var scene: Node = load("res://scenes/harbor_spike.tscn").instantiate()
	root.add_child(scene)
	for i in range(5):
		await process_frame
	scene._time_of_day.running = false
	scene._time_of_day.set_time(0.36)
	scene.enter_view("fishing", {"mode": mode})
	var fishing: Fishing3D = scene.get_node("HarborWorld/Fishing3D")
	var c := fishing.controller
	for i in range(80):
		await process_frame
	# Read: aim at a school and start charging.
	for sp: Dictionary in c.db.all_species():
		c.discovered[str(sp["id"])] = true
	var fish := c.pond.agents[0]
	c.set_aim_target(fish.pos + Vector3(1.4, 0, 0.6))
	for i in range(20):
		await process_frame
	_save(out_dir, mode + "_aim")
	c.primary_pressed()
	while c.power < c.sweet_power() * 0.7:
		await process_frame
	_save(out_dir, mode + "_read")
	while c.power < c.sweet_power():
		await process_frame
	c.primary_released()
	for i in range(20):
		await process_frame
	_save(out_dir, mode + "_cast")
	while c.state == FishingController.State.CAST:
		await process_frame
	for i in range(40):
		await process_frame
	# Put a hungry fish on the lure (prefer >= 1.5 kg on boat so net/gaff triggers) and fight it.
	var biter: FishAgent = null
	for a in c.pond.agents:
		if a.state != FishAgent.State.FLEE:
			if biter == null or (mode == "boat" and a.weight_kg >= 1.5):
				biter = a
				if mode != "boat" or a.weight_kg >= 1.5:
					break
	biter.interest = 1.0
	biter.set_state(FishAgent.State.FOLLOW)
	for i in range(360):
		c.lure.pos.y = -biter.home_depth
		if biter.state in [FishAgent.State.WANDER, FishAgent.State.FOLLOW]:
			biter.pos = c.lure.pos + Vector3(0.2, 0.0, 0.2)
		await process_frame
		if c.state == FishingController.State.STRIKE:
			break
	_save(out_dir, mode + "_bite")
	c.primary_pressed()
	c.primary_released()
	# Every announced move, staged so each callout is on screen.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for move: String in FishFight.MOVES:
		if c.fight == null:
			break
		c.fight.stamina = 0.8
		c.fight.streak = 3
		c.fight.move = ""
		c.fight._begin_tell(move, rng)
		for i in range(18):
			await process_frame
		_save(out_dir, "%s_tell_%s" % [mode, move])
		if c.fight == null:
			break
		c.fight.tell_t = 0.0
		c.reel_held = move == "dive"
		for i in range(24):
			await process_frame
		_save(out_dir, "%s_move_%s" % [mode, move])
		if c.fight != null:
			c.fight.move_t = 0.0
			for i in range(3):
				await process_frame
	var frames := 0
	var saved_fight := false
	var t0 := Time.get_ticks_usec()
	while c.state == FishingController.State.FIGHT and frames < 1500:
		var f := c.fight
		c.reel_held = f.tension < (f.safe_band.x + f.safe_band.y) * 0.5 and not f.jumping
		c.set_rod_input(1.0 if f.direction == FishFight.Dir.LEFT else (-1.0 if f.direction == FishFight.Dir.RIGHT else 0.0))
		await process_frame
		frames += 1
		if not saved_fight and ((frames >= 60 and c.fight != null and c.fight.is_side_run()) or frames == 95):
			saved_fight = true
			_save(out_dir, mode + "_fight")
	var fps := float(frames) / maxf(float(Time.get_ticks_usec() - t0) / 1000000.0, 0.001)
	print("fight frames=%d fps=%.1f fish=%d draw_calls=%d" % [frames, fps, c.pond.agents.size(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	if c.state == FishingController.State.LAND:
		while absf(c.land_marker() - 0.5) > c.land_window() * 0.5:
			await process_frame
		_save(out_dir, mode + "_land")
		c.primary_pressed()
	for i in range(30):
		await process_frame
	_save(out_dir, mode + "_result")
	var app := root.get_node_or_null("App")
	if app != null and app.has_method("quit"):
		app.call("quit")
	else:
		quit()


func _save(out_dir: String, shot: String) -> void:
	root.get_texture().get_image().save_png("%s/fish_%s.png" % [out_dir, shot])
	print("saved ", shot)

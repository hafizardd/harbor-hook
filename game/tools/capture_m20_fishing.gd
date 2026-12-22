extends SceneTree
## Dev-only: M20 fishing screenshots (#177, #168, #169, #170 RodModel).
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 -TimeoutSec 180 res://tools/capture_m20_fishing.gd <out_dir> [w h] [groups]

var _out: String = "user://"
var _scene: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://"
	root.size = Vector2i(int(args[1]), int(args[2])) if args.size() > 2 else Vector2i(1280, 720)
	var groups: PackedStringArray = args[3].split(",") if args.size() > 3 else PackedStringArray(["looks", "states", "rods", "pier"])
	DirAccess.make_dir_recursive_absolute(_out)
	if groups.has("rods"):
		await _rods_lineup()
	if groups.has("looks") or groups.has("states") or groups.has("pier"):
		_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
		root.add_child(_scene)
		await _frames(5)
		_scene._time_of_day.running = false
		_scene._time_of_day.set_time(0.36)
		var hud: HarborHUD = _scene.get_node("HUD/HarborHUD") as HarborHUD
		hud.get_dialogue_box().finish()
		_scene.sim.inventory.discovered_species["mackerel"] = true
		_scene.sim.inventory.discovered_species["herring"] = true
		if groups.has("pier"):
			await _pier_rods()
		if groups.has("looks"):
			await _looks()
		if groups.has("states"):
			await _states()
		_scene.queue_free()
		await _frames(4)
	print("M20_FISHING_CAPTURE_OK")
	root.get_node("App").call("quit", 0)


func _pier_rods() -> void:
	var orig_cam: Camera3D = (_scene.get_node("DioramaCamera/Camera3D") as Camera3D) if _scene.has_node("DioramaCamera/Camera3D") else root.get_camera_3d()
	var close_cam := Camera3D.new()
	close_cam.fov = 34.0
	_scene.add_child(close_cam)
	var angler: Node3D = _scene.get_node("HarborWorld/OwnerCharacter") as Node3D
	var focus := angler.global_position + Vector3(0.15, 1.35, 0.85)
	close_cam.look_at_from_position(focus + Vector3(2.8, 0.9, 2.2), focus, Vector3.UP)
	close_cam.current = true
	_scene.sim.gear.tiers = {"rod": 1, "reel": 1, "line": 1}
	_scene.sim.upgrades_changed.emit()
	await _frames(10)
	await _shot("pier_rod_t1")
	_scene.sim.gear.tiers = {"rod": 4, "reel": 4, "line": 4}
	_scene.sim.upgrades_changed.emit()
	await _frames(10)
	await _shot("pier_rod_t4")
	if orig_cam != null:
		orig_cam.current = true
	close_cam.queue_free()
	await _frames(3)


func _looks() -> void:
	for look: String in ["oilskin", "knit", "captain"]:
		_scene.sim.player_look = look
		_scene.sim.gear.tiers = {"rod": 2, "reel": 2, "line": 2}
		_scene.enter_view("fishing", {"mode": "boat"})
		var f: Fishing3D = _scene.get_node("HarborWorld/Fishing3D") as Fishing3D
		while f.controller.state != FishingController.State.READ:
			await process_frame
		await _frames(20)
		await _shot("boat_read_%s" % look)
		_scene.enter_view("diorama")
		await _frames(6)


func _states() -> void:
	_scene.sim.player_look = "oilskin"
	_scene.sim.gear.tiers = {"rod": 4, "reel": 4, "line": 4}
	_scene.enter_view("fishing", {"mode": "boat"})
	var f: Fishing3D = _scene.get_node("HarborWorld/Fishing3D") as Fishing3D
	var c := f.controller
	while c.state != FishingController.State.READ:
		await process_frame
	# Put a known mackerel right under the aim so the clue card displays Match verdict.
	var mac: FishAgent = null
	for a in c.pond.agents:
		if a.id() == "mackerel":
			mac = a
			break
	if mac == null:
		mac = FishAgent.new(_scene.sim.species_db.get_by_id("mackerel"), 2.5)
		mac.home_depth = 1.0
		mac.school = {"center": c.aim_target, "members": 1}
		c.pond.agents.append(mac)
	mac.weight_kg = 2.5
	var aim_p := Vector3(c.origin.x, -1.0, c.pond.region.position.y + 4.0)
	mac.pos = aim_p
	mac.school = {"center": Vector3(aim_p.x, 0.0, aim_p.z), "target": Vector3(aim_p.x, 0.0, aim_p.z), "members": 1}
	c.set_aim_target(Vector3(aim_p.x, 0.0, aim_p.z))
	f.hud._refresh_clue_panel()
	await _frames(10)
	await _shot("boat_read_t4_match")

	# Tackle bag open showing gear rare-luck line.
	f.hud.toggle_lure_bag()
	await _frames(14)
	await _shot("boat_bag_t4")
	f.hud.close_lure_bag()

	# Cast -> retrieve (shows depth bar with Shallow/Mid/Deep + markers).
	c.release_cast(0.65)
	while c.state != FishingController.State.RETRIEVE:
		await process_frame
	await _frames(30)
	await _shot("boat_retrieve_depth")

	# Hook & fight (shows drag/streak tip and tight fight cluster).
	c.biter = mac
	mac.pos = Vector3(c.origin.x + 1.0, -1.0, c.origin.z + 11.0)
	c._strike()
	c.fight.time = 2.0
	c.fight.tension = 0.56
	await _frames(18)
	await _shot("boat_fight_tip")

	# Active callout clears earlier move warning.
	f.hud.show_message("The hook is working loose. Keep the rod still!", "warn")
	c.fight._begin_tell("jump", RandomNumberGenerator.new())
	await _frames(12)
	await _shot("boat_fight_callout")

	# Land -> Result (must show NO stale land banner, and large 3D fish turntable).
	c.fight.outcome = "ready"
	c._step_fight(0.0)
	f.hud.show_message("Tap when the marker is in the window to net it!", "info")
	await _frames(6)
	c._land_success()
	await _frames(20)
	await _shot("boat_result_trophy")
	_scene.enter_view("diorama")
	await _frames(6)


func _rods_lineup() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.76, 0.85, 0.90)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.95, 0.94, 0.90)
	e.ambient_light_energy = 0.75
	env.environment = e
	holder.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 35, 0)
	sun.light_energy = 1.25
	holder.add_child(sun)
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 1.0, 4.6)
	cam.fov = 38.0
	cam.look_at_from_position(cam.position, Vector3(0.0, 0.88, 0.0), Vector3.UP)
	holder.add_child(cam)
	cam.current = true
	for i in 4:
		var tier := i + 1
		var x := (float(i) - 1.5) * 0.95
		var rod := RodModel.build(tier, tier, tier, false)
		rod.position = Vector3(x, 0.0, 0.0)
		rod.rotation_degrees = Vector3(0.0, 48.0, 0.0)
		holder.add_child(rod)
		var lbl := HarborArt.world_label("T%d" % tier, 48, HarborArt.TIMBER_DARK, Color.WHITE)
		lbl.position = Vector3(x, -0.35, 0.0)
		holder.add_child(lbl)
		# Line swatch hanging off the tip
		var line := HarborArt.box("Line%d" % tier, Vector3(0.015, 1.6, 0.015), Vector3(x, 1.2, 0.2), _unshaded(RodModel.line_color(tier)))
		holder.add_child(line)
	await _frames(12)
	await _shot("rods_lineup")
	holder.queue_free()
	await _frames(3)


func _unshaded(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(shot_name: String) -> void:
	await _frames(10)
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, shot_name])
	print("SHOT %s" % shot_name)

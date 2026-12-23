extends SceneTree
## Captures 12 varied cinematic storyboard shots (S1-S12) matching docs/storyboard/story_bible.md.
## Run: godot --path game --rendering-driver opengl3 -s res://tools/capture_storyboard.gd -- <out_dir>

var _out_dir: String = ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out_dir = args[0] if not args.is_empty() else "user://storyboard_raw"
	if not DirAccess.dir_exists_absolute(_out_dir):
		DirAccess.make_dir_recursive_absolute(_out_dir)
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(640, 360)
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	var scene := packed.instantiate()
	root.add_child(scene)
	scene.pause_freezes_world = false # film the crew at work on a stopped clock
	await _wait_frames(12)

	var sim: HarborSim = scene.sim
	sim.unlocks.open_all()
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	var cam: Camera3D = scene.camera_rig.camera
	var tod: TimeOfDay = scene._time_of_day
	scene.camera_rig.set_process(false)
	hud.visible = false
	if tod != null:
		tod.running = false

	# S1 Ferry Arrival — low sea-level arc, rosy DAWN
	if tod != null:
		tod.set_time(0.015)
	await _shoot(cam, Vector3(28.0, 6.2, 24.0), Vector3(1.0, 2.2, -3.5), 36.0, "s01_ferry_arrival.png")

	# S2 The Pier Shack — intimate high-side macro push onto desk, MORNING
	if tod != null:
		tod.set_time(0.13)
	await _shoot(cam, Vector3(3.6, 4.2, 4.3), Vector3(-1.4, 1.55, -0.7), 24.0, "s02_the_shack.png")

	# S3 First Catch — water-skimming over-shoulder behind pier angler, BRIGHT DAY
	if tod != null:
		tod.set_time(0.28)
	await _shoot(cam, Vector3(0.6, 2.9, 9.8), Vector3(5.2, 0.8, 5.8), 33.0, "s03_first_catch.png")

	# S4 Tarp Off — lateral tracking view parallel to pier flank, AFTERNOON
	if tod != null:
		tod.set_time(0.42)
	await _shoot(cam, Vector3(-5.8, 4.7, 13.6), Vector3(-1.8, 1.0, 3.6), 28.0, "s04_tarp_off.png")

	# S5 Lights in the Café — uphill crane framing Pella's awning + patio, GOLDEN HOUR
	sim.town.set_project_open("pella_cafe", true)
	if tod != null:
		tod.set_time(0.62)
	await _wait_frames(6)
	await _shoot(cam, Vector3(1.4, 5.1, -3.0), Vector3(-3.5, 2.4, -12.35), 30.0, "s05_pella_cafe.png")

	# S6 Festival Year 1 — twilight rotating panorama over lit stage & slope, DUSK
	sim.town.set_project_open("festival_stage", true)
	if tod != null:
		tod.set_time(0.725)
	await _wait_frames(6)
	await _shoot(cam, Vector3(-1.6, 9.4, -2.5), Vector3(-4.2, 3.1, -15.6), 33.0, "s06_festival_y1.png")

	# S7 The Offer — dramatic low-angle push at outer quay, LATE DUSK
	sim.company.money = 15000.0
	sim.company.reputation = 2.6
	sim.debug_set_tier(2)
	if tod != null:
		tod.set_time(0.76)
	await _wait_frames(6)
	await _shoot(cam, Vector3(12.2, 3.4, 15.8), Vector3(-1.0, 1.4, 2.0), 35.0, "s07_the_offer.png")

	# S8 Lighthouse Lit — 3/4 headland sweep past dark pines, DEEP NIGHT
	sim.town.set_project_open("lighthouse", true)
	if tod != null:
		tod.set_time(0.86)
	await _wait_frames(6)
	await _shoot(cam, Vector3(22.5, 8.2, 7.5), Vector3(11.0, 2.5, -5.0), 30.0, "s08_lighthouse_lit.png")

	# S9 Empty Nets — high detached pullback, COOL MORNING
	if tod != null:
		tod.set_time(0.11)
	await _wait_frames(5)
	await _shoot(cam, Vector3(-18.0, 13.5, 22.0), Vector3(-1.0, 1.0, 1.0), 34.0, "s09_empty_nets.png")

	# S10 The Ferry — parallel wharf track alongside ferry pier, CRISP DAY
	sim.debug_set_tier(4)
	sim.town.set_project_open("ferry_pier", true)
	if tod != null:
		tod.set_time(0.32)
	await _wait_frames(6)
	await _shoot(cam, Vector3(-20.5, 5.2, 13.5), Vector3(-10.5, 1.2, 0.5), 29.0, "s10_the_ferry.png")

	# S11 Council Vote — elevated amphitheater descent over Town Hall, NIGHT
	sim.town.set_project_open("fish_market_hall", true)
	sim.town.set_project_open("aquarium", true)
	if tod != null:
		tod.set_time(0.84)
	await _wait_frames(6)
	await _shoot(cam, Vector3(10.5, 12.8, 1.5), Vector3(-1.8, 2.6, -13.0), 27.0, "s11_council_vote.png")

	# S12 Epilogue — grand sunset harbor orbit of thriving Port, GOLDEN SUNSET
	sim.town.set_project_open("boat_club", true)
	sim.town.set_project_open("slipway", true)
	sim.town.set_project_open("ice_house", true)
	sim.town.set_project_open("net_makers_cottage", true)
	if tod != null:
		tod.set_time(0.68)
	await _wait_frames(6)
	await _shoot(cam, Vector3(26.0, 14.5, 23.0), Vector3(-1.2, 2.0, -7.5), 34.0, "s12_epilogue.png")

	print("STORYBOARD_CAPTURE_OK: saved 12 shots to %s" % _out_dir)
	scene.queue_free()
	await _wait_frames(2)
	var app := root.get_node_or_null("App")
	if app != null:
		app.call("quit", 0)
	else:
		quit(0)


func _shoot(cam: Camera3D, pos: Vector3, look: Vector3, fov: float, filename: String) -> void:
	cam.fov = fov
	cam.global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(look, Vector3.UP)
	await _wait_frames(8)
	var img := root.get_texture().get_image()
	if img != null and not img.is_empty():
		img.save_png(_out_dir.path_join(filename))


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame

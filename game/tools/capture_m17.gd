extends SceneTree
## M17 Visual Review & Day-Cycle Sequence Capture Tool (run via tools/godot_hidden.ps1).
## Usage:
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m17.gd <out_dir> [video_frames]
##
## Produces:
## - m17_diorama_day_1280.png       : Tier 4 harbor, swinging cranes, laundry, cart, staff hauling crates
## - m17_diorama_dusk_1280.png      : Dusk/night with lighthouse rotating beam + flare + lit town
## - m17_construction_1280.png      : Scaffolding + hammering builders + dust
## - m17_fishing_fight_1280.png     : 3D fishing view with angler fishing pose & bent rod
## - m17_journal_turntable_1280.png : Logbook species page with interactive 3D fish turntable
## - m17_hud_motion_1280.png        : HUD showing quest banner + grade flip + crew level-up burst
## - m17_hud_2560.png               : 2560x1440 responsive HUD check
## - day_cycle/frame_000.png ..     : Full animated day -> dusk -> night -> dawn sequence for ffmpeg video

var _out_dir: String = ""
var _video_frames: int = 36


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out_dir = args[0] if args.size() >= 1 else ProjectSettings.globalize_path("user://m17_shots")
	if args.size() >= 2:
		_video_frames = clampi(int(args[1]), 0, 120)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	if _video_frames > 0:
		DirAccess.make_dir_recursive_absolute(_out_dir.path_join("day_cycle"))
	call_deferred("_run")


func _run() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	var scene := packed.instantiate()
	root.add_child(scene)
	scene.pause_freezes_world = false # film the crew at work on a stopped clock
	await _frames(8)

	var sim: HarborSim = scene.sim
	sim.unlocks.open_all()
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	var world := scene.get_node("HarborWorld") as Node3D
	var hset := world.get_node("HarborSet") as HarborSet
	var diorama := world.get_node("HarborDiorama") as HarborDiorama
	var tod: TimeOfDay = scene._time_of_day

	# Seed a lively Tier 4 harbor with crew, crates, town projects open
	sim.debug_set_tier(4)
	sim.company.money = 12000.0
	sim.company.reputation = 4.2
	sim.unlock_smoker()
	sim.upgrade_cold_store()
	sim.upgrade_net_loft()
	sim.build_on_plot("e", "crew_mess")
	sim.build_on_plot("f", "bait_station")
	sim.build_on_plot("g", "aquarium")
	sim.build_on_plot("h", "cannery")
	for pid in ["pella_cafe", "lighthouse", "slipway", "fish_market_hall", "festival_stage"]:
		sim.town.set_project_open(pid, true)
	sim.hire_staff("mira_solis")
	sim.hire_staff("tomas_reed")
	sim.hire_staff("bram_keller")
	var cr := CatchResult.new()
	for sp_id in ["cod", "mackerel", "sea_trout"]:
		cr.add_catch(sim.species_db.get_by_id(sp_id), 0.94, true)
	sim.ingest_catch_result(cr)
	# Also trigger a gull steal & crate haul so diorama is bustling!
	hset.trigger_gull_steal()
	tod.running = false
	tod.set_time(0.34)
	await _frames(20)
	await _snap("m17_diorama_day_1280.png")

	# 2. Dusk/night lighthouse beam + glowing flare + town windows
	tod.set_time(0.84)
	await _frames(12)
	await _snap("m17_diorama_dusk_1280.png")

	# 3. Day-cycle video frames (36 smooth steps across dawn -> day -> golden -> dusk -> night -> dawn)
	if _video_frames > 0:
		hud.visible = false
		for i in range(_video_frames):
			var t := fposmod(0.06 + float(i) / float(_video_frames), 1.0)
			tod.set_time(t)
			if i == 10:
				hset.trigger_gull_steal()
			await _frames(4)
			await _snap("day_cycle/frame_%03d.png" % i)
		hud.visible = true

	# 4. UI Motion: quest banner + crate grade flip + crew portrait level-up burst
	tod.set_time(0.32)
	hud.open_panel("staff")
	await _frames(4)
	sim.crew_level_up.emit({"staff_id": "mira_solis", "name": "Mira Solis", "new_level": 2, "perk_choices": []})
	hud.show_completion_banner("Quest Complete: Lights in the Cafe", "+$180, +15 KH")
	if hud.get_motion() != null:
		hud.get_motion().play_grade_flip("A", "B", "Atlantic Cod", null)
	await _frames(6)
	await _snap("m17_hud_motion_1280.png")

	# 5. Fish Journal species page with 3D turntable
	hud.open_panel("journal")
	await _frames(4)
	var jp := hud.get_panel("journal") as FishJournalPanel
	jp.select_species("cod")
	await _frames(10)
	await _snap("m17_journal_turntable_1280.png")
	hud.close_panel()

	# 6. Construction site with hammering builders
	sim.debug_set_tier(1)
	sim.company.money = 12000.0
	sim.company.reputation = 4.2
	sim.start_tier_upgrade()
	await _frames(10)
	await _snap("m17_construction_1280.png")

	# 7. Fishing view with fishing animations & angler pose
	scene.camera_rig.set_view_mode(DioramaCamera.ViewMode.FISHING, true)
	await _frames(16)
	var fc: FishingController = scene._fishing.controller
	fc.primary_pressed()
	fc.power = 0.65
	fc.primary_released()
	await _frames(8)
	await _snap("m17_fishing_fight_1280.png")
	scene.camera_rig.set_view_mode(DioramaCamera.ViewMode.DIORAMA, true)
	await _frames(8)

	# 8. 2560x1440 responsive HUD check
	DisplayServer.window_set_size(Vector2i(2560, 1440))
	sim.debug_set_tier(4)
	hud.open_panel("journal")
	await _frames(8)
	jp.select_species("cod")
	await _frames(10)
	await _snap("m17_hud_2560.png")
	hud.close_panel()

	print("M17_CAPTURE_OK: saved shots to ", _out_dir)
	scene.queue_free()
	await _frames(4)
	root.get_node("App").call("quit", 0)


func _snap(rel_path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join(rel_path))


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame

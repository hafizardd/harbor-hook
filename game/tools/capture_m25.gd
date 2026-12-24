extends SceneTree
## Dev-only: the four seasons (#116) at Tier 1 and Tier 4, the festival, both
## branches, and the draw calls of each.
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m25.gd <out_dir> [part]
## part: all (default), home or branches.

const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
var _out := "user://m25"
var _scene: Node
var _sim: HarborSim


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	print("M25 %s draw_calls=%d" % [shot_name, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	root.get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))


func _date(season: int, day: int) -> void:
	_sim.calendar.season_index = season
	_sim.calendar.day_of_season = day
	_scene.call("_sync_season")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	var part := args[1] if args.size() > 1 else "all"
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.save_dir = "user://capture_m25_saves"
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(6)
	_sim = _scene.get("sim")
	_sim.autosave_enabled = false
	var cam := _scene.get_node("DioramaCamera") as DioramaCamera
	var tod: TimeOfDay = _scene.get("_time_of_day")
	var hud := _scene.get_node("HUD/HarborHUD") as HarborHUD
	hud.get_dialogue_box().finish()
	hud.set_speed(0)
	hud.visible = false
	(_scene.get_node("HUD") as CanvasLayer).visible = false
	tod.running = false
	tod.set_time(0.36)
	_sim.unlocks.open_all()
	if part != "branches":
		for s in 4:
			_date(s, 5)
			await _frames(30)
			await _shot("tier1_" + SEASONS[s])
		_sim.debug_set_tier(4)
		_sim.company.reputation = 3.5
		_sim.company.money = 90000.0
		_sim.unlock_smoker()
		for row: Array in [["e", "crew_mess"], ["f", "bait_station"], ["g", "aquarium"], ["h", "cannery"]]:
			_sim.build_on_plot(str(row[0]), str(row[1]))
		for pid: String in ["pella_cafe", "lighthouse", "slipway", "fish_market_hall", "ice_house", "festival_stage"]:
			_sim.town.set_project_open(pid, true)
		cam.set_tier(4, true)
		for s in 4:
			_date(s, 5)
			cam.jump_to_bookmark("cove")
			await _frames(45)
			await _shot("tier4_" + SEASONS[s])
			cam.jump_to_bookmark("town")
			await _frames(45)
			await _shot("town_" + SEASONS[s])
		_date(2, 14)
		tod.set_time(0.80)
		await _frames(20)
		await _shot("festival_evening")
		_date(3, 14)
		await _frames(20)
		await _shot("town_winter_night")
		cam.jump_to_bookmark("cove")
		await _frames(45)
		await _shot("tier4_winter_night")
	if part != "home":
		_sim.debug_set_tier(4)
		_sim.company.reputation = 5.0
		_sim.company.know_how = 90
		_sim.company.money = 90000.0
		tod.set_time(0.36)
		for id: String in ["saltbridge", "kestrel_rock"]:
			_sim.branches.unlock_branch(id)
			_sim.set_view_harbor(id)
			for s in 4:
				_date(s, 5)
				await _frames(45)
				await _shot("%s_%s" % [id, SEASONS[s]])
	root.get_node("App").call("quit")

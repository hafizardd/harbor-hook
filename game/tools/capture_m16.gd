extends SceneTree
## Dev-only: M16 screenshots of both branch harbors, the Harbors & Freight
## panel and the sea chart. Prints draw calls per shot.
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m16.gd <out_dir> [width height] [only-prefix]

var _scene: Node
var _sim: HarborSim
var _hud: HarborHUD
var _cam: DioramaCamera
var _out: String = "user://"
var _only: String = ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://"
	root.size = Vector2i(int(args[1]), int(args[2])) if args.size() > 2 else Vector2i(1280, 720)
	_only = args[3] if args.size() > 3 else ""
	DirAccess.make_dir_recursive_absolute(_out)
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	_scene.pause_freezes_world = false # film the crew at work on a stopped clock
	await _frames(4)
	_sim = _scene.sim
	_sim.unlocks.open_all()
	_hud = _scene.get_node("HUD/HarborHUD") as HarborHUD
	_cam = _scene.get_node("DioramaCamera") as DioramaCamera
	_sim.company.money = 9000.0
	_sim.company.reputation = 4.0
	_sim.company.know_how = 60
	_hud.refresh()
	_scene._time_of_day.running = false
	_scene._time_of_day.set_time(0.32)
	_hud.open_panel("branch")
	await _shot("01_home_before_branches")
	_hud.close_panel()
	_hud.open_sea_chart()
	(_hud.find_child("SeaChartOverlay", true, false) as SeaChartPanel).select_port("kestrel_rock")
	await _shot("02_chart_locked")
	_hud.close_sea_chart()

	for hid: String in ["saltbridge", "kestrel_rock"]:
		_sim.branches.unlock_branch(hid)
		_staff(hid)
	for i in 24:
		_sim.tick_day()
		_sim.pending_event = {}
	_hide_modals()
	for hid: String in ["saltbridge", "kestrel_rock"]:
		var h := _sim.get_harbor(hid)
		_sim.with_harbor(hid, func() -> void: h.layout.debug_set_tier(2))
		h.layout.build_on_plot("c", "smoker" if hid == "saltbridge" else "crew_mess")
		for g: String in ["A", "A", "B", "B", "C", "A", "B", "D"]:
			h.inventory.cold_store.append(_crate("haddock" if hid == "saltbridge" else "halibut", g))
		_sim.set_view_harbor(hid)
		await _frames(2)
		if hid == "saltbridge":
			await _shot("03_saltbridge_arrival")
		_hud.get_dialogue_box().finish()
		_hide_modals()
		_scene.get_branch_diorama().sync_all()
		await _frames(30)
		await _shot("04_%s_day" % hid)
		await _perf(hid)
		_cam.jump_to_bookmark("town")
		await _frames(50)
		await _shot("05_%s_landmark" % hid)
		_scene._time_of_day.set_time(0.86)
		_cam.jump_to_bookmark("cove")
		await _frames(50)
		await _shot("06_%s_night" % hid)
		_scene._time_of_day.set_time(0.74)
		_cam.step_zoom(-1)
		for turn in 4:
			await _frames(40)
			await _shot("06r_%s_dusk_%d" % [hid, turn])
			_cam.rotate_step(1)
		_cam.step_zoom(1)
		_scene._time_of_day.set_time(0.32)
	_sim.freight.ship("kestrel_rock", "skarra", [_sim.cold_store[0]["id"], _sim.cold_store[1]["id"]])
	_sim.set_view_harbor("saltbridge")
	_hide_modals()
	_sim.freight.ship("saltbridge", "skarra", [_sim.cold_store[0]["id"]], [], [])
	var panel := _hud.get_panel("branch") as BranchPanel
	_hud.open_panel("branch")
	await _shot("07_manager_tab")
	panel.scroll_box.scroll_vertical = 2000
	await _shot("08_manager_scrolled")
	panel.set_tab("freight")
	panel.scroll_box.scroll_vertical = 0
	(panel.find_child("PickGrade_B", true, false) as Button).pressed.emit()
	await _shot("09_freight_tab")
	panel.set_tab("reports")
	await _shot("10_reports_tab")
	for p: String in ["build", "market", "trip", "staff"]:
		_hud.open_panel(p)
		await _shot("11_branch_%s" % p)
	_hud.close_panel()
	_hud.open_sea_chart()
	var chart := _hud.find_child("SeaChartOverlay", true, false) as SeaChartPanel
	await _shot("12_chart_branch_ground")
	chart.select_port("kestrel_rock")
	await _shot("13_chart_port")
	_hud.close_sea_chart()
	_sim.set_view_harbor("skarra")
	_hide_modals()
	_hud.open_panel("branch")
	panel.set_tab("harbor")
	await _shot("14_home_overview")
	_scene.queue_free()
	await _frames(3)
	print("M16_CAPTURE_OK")
	root.get_node("App").call("quit", 0)


func _hide_modals() -> void:
	for h in _sim.get_harbors():
		h.crew.pending_perks.clear()
	(_hud.find_child("EventModal", true, false) as Control).visible = false
	_hud._pending_tier_reveals.clear()
	_hud._pending_crew_perks.clear()


func _staff(hid: String) -> void:
	var h := _sim.get_harbor(hid)
	var models: Array[String] = ["character-female-a", "character-male-b", "character-worker", "character-female-d"]
	var specs: Array = [["Astrid Vik", "clerk", 5], ["Bjorn Dahl", "skipper", 3], ["Tove Lund", "deckhand", 2], ["Nils Berg", "deckhand", 1]]
	for i in specs.size():
		var s: Array = specs[i]
		h.crew.hired_staff.append({
			"id": "%s_%d" % [hid, i], "name": s[0], "role": s[1], "skill": 0.8, "daily_wage": 5.0, "hire_cost": 40.0, "level": s[2],
			"xp": SimCrew.xp_for_level(int(s[2])), "morale": 0.9, "fatigue": 0.0, "assignment": "", "traits": [], "perks": {}, "model": models[i],
		})
	_sim.branches.appoint_manager(hid, "%s_0" % hid)


func _crate(species: String, grade: String) -> Dictionary:
	var sp := _sim.species_db.get_by_id(species)
	return {
		"id": _sim.next_id(), "species_id": species, "species_name": str(sp["name"]), "qty": 4, "grade": grade, "weight_kg": 8.0,
		"base_price": float(sp["base_price"]), "morph": "normal", "days_in_store": 0, "days_until_spoil": 3, "hand_caught": false, "alive": false, "cost_basis": 0.0,
	}


## Wall-clock fps with vsync off, full HUD, plus the worst draw count.
func _perf(hid: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _frames(20)
	var draws := 0
	var start := Time.get_ticks_usec()
	for _i in 240:
		await process_frame
		draws = maxi(draws, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	print("M16_PERF %s fps=%.0f draws=%d low_effects=%s" % [hid, 240.0e6 / float(Time.get_ticks_usec() - start), draws, str(root.get_node("Settings").is_low_effects())])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(shot_name: String) -> void:
	if _only != "" and not shot_name.begins_with(_only):
		return
	await _frames(16)
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, shot_name])
	print("SHOT %s draws=%d" % [shot_name, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])

extends SceneTree
## Dev-only: M20 stream E before/after screenshots at day & night:
##   - labels: hovering boat with active trip, construction works, crew nameplate
##   - boats: base skiff vs full fleet (skiff, cutter, longliner, trawler) with fitted parts
##   - buildings: Lv.1 vs Lv.2 Cold Store & Net Loft
##   - ui: NetLoftPanel, BoatShedPanel, BuildPanel at 1280x720 and 2560x1440
## Run hidden:
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 -TimeoutSec 180 res://tools/capture_m20_upgrades.gd <out_dir>

var _out: String = ""
var _scene: Node
var _hud: HarborHUD
var _diorama: HarborDiorama
var _cam: DioramaCamera


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://"
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = Vector2i(1280, 720)
	root.get_node("Settings").call("set_value", "video/effects_quality", "high", false)

	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(6)
	_hud = _scene.get_node("HUD/HarborHUD") as HarborHUD
	_diorama = _scene.get_node("HarborWorld/HarborDiorama") as HarborDiorama
	_cam = _scene.get_node("DioramaCamera") as DioramaCamera
	_scene._time_of_day.running = false
	var sim: HarborSim = _scene.sim
	sim.unlocks.open_all()
	sim.company.money = 50000.0
	sim.company.reputation = 3.5

	# 1. BEFORE: Base tier-1 harbor, day & night (skiff, Lv.1 buildings)
	_set_night(false)
	_focus_cove(1, 0)
	await _frames(4)
	await _save("01_before_day.png")
	_set_night(true)
	await _frames(4)
	await _save("02_before_night.png")

	# 2. UI BEFORE (T1 / Lv.1) at 1280x720
	_set_night(false)
	_hud.open_panel("netloft")
	await _frames(12)
	await _save("03_ui_netloft_before_1280.png")
	_hud.open_panel("boatshed")
	await _frames(12)
	await _save("04_ui_boatshed_before_1280.png")
	_hud.open_panel("build")
	(_hud.get_panel("build") as BuildPanel).select_plot("c")
	await _frames(12)
	(_hud.get_panel("build") as HudPanel).scroll_box.scroll_vertical = 0
	await _frames(3)
	await _save("05_ui_build_before_1280.png")
	_hud.close_panel()
	await _frames(6)

	# 3. WORLD LABELS: active trip merged on boat hover, crew nameplate close zoom
	sim.hire_staff("mira_solis")
	sim.hire_staff("nadia_voss")
	sim.plan_trip("harbor_shallows", "", "crew")
	await _frames(4)
	var labels := _diorama.get_world_labels()
	var hb_boat := _diorama.get_hitbox("BoatHitbox")
	labels.show_hover("BoatHitbox", str(hb_boat.get_meta("hover_text")), Vector3(0.0, 2.2, 0.0), _diorama._boat_pivot)
	_focus_cove(1, 0)
	await _frames(12)
	await _save("06_labels_boat_hover.png")
	labels.clear_hover()
	_focus_cove(0, 0) # close zoom shows crew nameplates
	await _frames(12)
	await _save("07_labels_crew_close.png")

	# 4. AFTER: Upgraded tier-4 fleet (4 hulls, all T3 fitted parts) + Lv.2 buildings
	sim.debug_set_tier(4)
	sim.upgrade_cold_store()
	sim.upgrade_net_loft()
	sim.fleet.trips.clear()
	sim.fleet.boats[0]["hull"] = "skiff"
	sim.fleet.buy_boat("cutter", "Fjord Wren")
	sim.fleet.buy_boat("longliner", "North Star")
	sim.fleet.buy_boat("trawler", "Sea King")
	for slot: String in SimFleet.PART_SLOTS:
		while sim.fleet.install_part(slot).get("ok", false):
			pass
	_diorama.sync_all()
	_focus_cove(2, 0) # wide enough to see all 4 moored boats
	await create_timer(0.65).timeout # let pop_in/bounce settle cleanly
	await _frames(4)
	await _save("08_after_fleet_day.png")

	_set_night(true)
	await create_timer(0.9).timeout # let floodlight beams fade in
	await _frames(4)
	await _save("09_after_fleet_night.png")

	# Close-up of upgraded buildings (exterior walls shown briefly so condenser, pipes & awning are visible)
	_set_night(false)
	_scene.set_process(false)
	_focus_cove(1, 2)
	_diorama.update_cutaways(_cam.camera, true)
	await _frames(4)
	await _save("10_after_buildings_north_day.png")
	_focus_cove(1, 0)
	_diorama.update_cutaways(_cam.camera, true)
	await _frames(4)
	await _save("11_after_buildings_south_day.png")
	_scene.set_process(true)
	_diorama.update_cutaways(_cam.camera, false)

	# 5. UI AFTER (T3/T4 / Lv.2) at 1280x720 and 2560x1440
	_hud.open_panel("boatshed")
	await _frames(12)
	await _save("12_ui_boatshed_after_1280.png")
	_hud.open_panel("build")
	(_hud.get_panel("build") as BuildPanel).select_plot("c")
	await _frames(12)
	var bp := _hud.get_panel("build") as HudPanel
	var up_card := bp.find_child("UpgradeCard_cold_store", true, false) as Control
	if up_card != null:
		bp.scroll_box.ensure_control_visible(up_card)
	await _frames(3)
	await _save("13_ui_build_after_1280.png")

	root.size = Vector2i(2560, 1440)
	_hud.open_panel("netloft")
	await _frames(12)
	await _save("14_ui_netloft_2560.png")

	_scene.queue_free()
	await _frames(3)
	print("M20_UPGRADES_CAPTURE_OK")
	root.get_node("App").call("quit", 0)


func _set_night(on: bool) -> void:
	_scene.call("_apply_day_night", on)


func _focus_cove(zoom_idx: int, yaw: int) -> void:
	_cam.jump_to_bookmark("cove")
	_cam.zoom_index = zoom_idx
	_cam.yaw_step = yaw
	_cam._target_view_height = _cam.zoom_steps[zoom_idx]
	_cam._current_view_height = _cam._target_view_height
	_cam._target_yaw_deg = _cam.base_yaw_degrees + float(yaw) * 90.0
	_cam._current_yaw_deg = _cam._target_yaw_deg
	_cam._target_pitch_deg = float(_cam.call("_pitch_for_zoom", zoom_idx))
	_cam._current_pitch_deg = _cam._target_pitch_deg
	_cam.call("_apply_diorama_transform")
	_diorama.update_cutaways(_cam.camera, false)


func _save(filename: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(filename))
	print("saved " + filename)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame

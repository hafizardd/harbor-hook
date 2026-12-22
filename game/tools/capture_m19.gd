extends SceneTree
## Dev-only: M19 screenshots, one group per issue: water glare (150), sea chart
## button (151), main menu settings (133), harbor menu and pause (136, 134) and
## the retrieve chips (135), and the unlock tasks.
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m19.gd <out_dir> [width height] [groups, e.g. "water,chart"]

const GROUPS: Array[String] = ["water", "chart", "settings", "menu", "retrieve", "unlocks"]

var _out: String = "user://"
var _scene: Node
var _hud: HarborHUD


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://"
	root.size = Vector2i(int(args[1]), int(args[2])) if args.size() > 2 else Vector2i(1280, 720)
	var groups: PackedStringArray = args[3].split(",") if args.size() > 3 else PackedStringArray(GROUPS)
	DirAccess.make_dir_recursive_absolute(_out)
	if groups.has("settings"):
		await _settings()
	if groups.has("water") or groups.has("chart") or groups.has("menu") or groups.has("retrieve") or groups.has("unlocks"):
		if groups.has("water"): # glow makes glare worse, so judge it with glow on
			root.get_node("Settings").call("set_value", "video/effects_quality", "high", false)
		_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
		root.add_child(_scene)
		await _frames(4)
		_hud = _scene.get_node("HUD/HarborHUD") as HarborHUD
		_scene._time_of_day.running = false
		for g in groups:
			if g != "settings":
				await call("_" + g)
		_scene.queue_free()
		await _frames(3)
	print("M19_CAPTURE_OK")
	root.get_node("App").call("quit", 0)


## Dusk at every rotation in all three harbors, then day and night at Skarra.
func _water() -> void:
	var sim: HarborSim = _scene.sim
	var cam := _scene.get_node("DioramaCamera") as DioramaCamera
	_hud.visible = false
	for hid: String in ["skarra", "saltbridge", "kestrel_rock"]:
		if hid != "skarra":
			sim.branches.unlock_branch(hid)
			sim.set_view_harbor(hid)
		_hud.get_dialogue_box().finish()
		_scene._time_of_day.set_time(0.74)
		for turn in 4:
			await _frames(26)
			await _shot("water_%s_dusk_%d" % [hid, turn])
			cam.rotate_step(1)
	sim.set_view_harbor("skarra")
	for spec: Array in [["dawn", 0.02], ["day", 0.36], ["golden", 0.66], ["night", 0.88]]:
		_scene._time_of_day.set_time(spec[1])
		cam.rotate_step(1)
		await _frames(26)
		await _shot("water_skarra_%s" % spec[0])
	_hud.visible = true


func _chart() -> void:
	_scene._time_of_day.set_time(0.32)
	_hud.open_sea_chart()
	await _shot("chart_ground")
	_hud.close_sea_chart()


func _settings() -> void:
	var menu: Node = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await _frames(70)
	await _shot("settings_menu")
	(menu.find_child("SettingsBtn", true, false) as Button).button_pressed = true
	await _shot("settings_top")
	var scroll := menu.find_child("SettingsScroll", true, false) as ScrollContainer
	if scroll != null:
		scroll.scroll_vertical = 5000
		await _shot("settings_bottom")
	menu.queue_free()
	await _frames(3)


func _menu() -> void:
	_scene._time_of_day.set_time(0.32)
	await _shot("menu_paused")
	_hud.set_speed(1)
	await _shot("menu_running")
	_hud.call("open_harbor_menu")
	await _shot("menu_open")
	_hud._modal.open_settings()
	await _shot("menu_settings")
	_hud._modal.close_settings()
	_hud.call("close_harbor_menu")


func _retrieve() -> void:
	_scene._time_of_day.set_time(0.36)
	_scene.enter_view("fishing", {"mode": "pier"})
	var c: FishingController = (_scene.get_node("HarborWorld/Fishing3D") as Fishing3D).controller
	while c.state != FishingController.State.READ:
		await process_frame
	c.pond.agents.clear() # nothing may bite during the shots
	c.release_cast(0.7)
	while c.state != FishingController.State.RETRIEVE:
		await process_frame
	await _shot("retrieve_pause")
	c.lure.pos.z += 6.0
	c.primary_pressed()
	await _frames(30)
	await _shot("retrieve_steady")
	c.assists["toggle_reel"] = true
	c.select_lure(2)
	await _shot("retrieve_toggle_reel")


## Half-done tasks on every panel that shows them.
func _unlocks() -> void:
	var sim: HarborSim = _scene.sim
	_scene._time_of_day.set_time(0.32)
	_hud.get_dialogue_box().finish()
	sim.company.money = 900.0
	sim.company.reputation = 3.0
	sim.company.know_how = 9
	sim.layout.tier = 2
	var catch_res := CatchResult.new()
	catch_res.location = "outer_shelf"
	for i in 3:
		catch_res.add_hand_catch(sim.species_db.get_by_id("mackerel" if i < 2 else "cod"), {"weight_kg": 0.9, "handling": 0.9, "lure_id": "shad"})
	sim.ingest_catch_result(catch_res)
	for i in 3:
		sim.unlocks.on_trip_finished()
	await _frames(20)
	await _shot("unlocks_banner")
	for spec: Array in [["quests", "unlocks_journal"], ["netloft", "unlocks_net_loft"], ["boatshed", "unlocks_boat_shed"], ["build", "unlocks_build"], ["market", "unlocks_market"], ["trip", "unlocks_trip"]]:
		_hud.open_panel(spec[0])
		var panel := _hud.get_panel(spec[0])
		if panel is QuestPanel:
			(panel as QuestPanel).set_tab("unlocks")
		await _shot(spec[1])
		panel.scroll_box.scroll_vertical = 420
		await _shot(str(spec[1]) + "_2")
	_hud.close_panel()
	_hud.open_sea_chart()
	_hud._sea_chart._on_ground_clicked("kelp_trench")
	await _shot("unlocks_chart")
	_hud.close_sea_chart()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(shot_name: String) -> void:
	await _frames(14)
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, shot_name])
	print("SHOT %s" % shot_name)

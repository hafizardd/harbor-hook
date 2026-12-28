extends SceneTree
## Dev-only: crab and lobster pots (#112): quay, Sea Chart, Net Loft, Logbook.
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m23.gd <out_dir> [width height]

var _out := "user://m23"


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))


func _look(cam: DioramaCamera, at: Vector2, height: float) -> void:
	cam.set("_target_pan", Vector3(at.x, 0.0, at.y))
	cam.set("_current_pan", Vector3(at.x, 0.0, at.y))
	cam.set("_target_view_height", height)
	cam.set("_current_view_height", height)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	root.size = Vector2i(int(args[1]), int(args[2])) if args.size() > 2 else Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.save_dir = "user://capture_m23_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	var cam := scene.get_node("DioramaCamera") as DioramaCamera
	hud.get_dialogue_box().finish()
	hud.set_speed(0)
	hud.open_panel("netloft")
	(hud.get_panel("netloft") as NetLoftPanel).set_tab("pots")
	await _frames(20)
	_scroll_to(hud.get_panel("netloft"), "BuyPot")
	await _frames(5)
	await _shot("loft_locked")
	hud.close_panel()

	sim.unlocks.open_all()
	sim.company.money = 9000.0
	sim.tackle.bait_cut = 12
	for _i in 6:
		sim.pots.buy()
	hud.visible = false
	hud.get_modal().visible = false
	_look(cam, Vector2(-3.5, 1.5), 9.0)
	await _frames(60)
	await _shot("stack")
	sim.pots.set_pots("harbor_shallows", 3)
	sim.pots.set_pots("harbor_shallows", 1)
	sim.pots.strings[0]["set_day"] = sim.calendar.total_days - 4
	_look(cam, Vector2(-7.0, 3.0), 14.0)
	await _frames(60)
	await _shot("buoys")
	_look(cam, Vector2(0.0, 0.0), 20.0)
	await _frames(20)
	await _shot("harbor")
	hud.visible = true

	hud.toggle_sea_chart()
	await _frames(30)
	await _shot("chart")
	sim.pots.haul(int(sim.pots.strings[0]["id"]))
	await _frames(20)
	await _shot("chart_hauled")
	hud.close_sea_chart()
	hud.open_panel("netloft")
	(hud.get_panel("netloft") as NetLoftPanel).set_tab("pots")
	await _frames(20)
	_scroll_to(hud.get_panel("netloft"), "BuyPot")
	await _frames(5)
	await _shot("loft")
	hud.close_panel()
	hud.show_journal()
	(hud.get_panel("journal") as FishJournalPanel).select_species("crab")
	await _frames(40)
	await _shot("logbook_crab")
	(hud.get_panel("journal") as FishJournalPanel).select_species("lobster")
	await _frames(40)
	await _shot("logbook_lobster")
	hud.close_panel()

	sim.company.money = 20.0
	hud.get_modal().show_event({"id": "storm", "title": "Storm damage", "description": "The gale tore planks off the pier.", "choices": [
		{"label": "Repair it now (-$60)", "money": -60.0}, {"label": "Leave it", "reputation": -0.05}]})
	await _frames(20)
	await _shot("event_debt")
	hud.get_modal().visible = false

	sim.company.money = 9000.0
	sim.branches.unlock_branch("saltbridge")
	sim.branches.unlock_branch("kestrel_rock")
	sim.set_view_harbor("kestrel_rock")
	hud.get_modal().visible = false
	for _i in 6:
		sim.pots.buy()
	sim.pots.set_pots("kestrel_rock_waters", 3)
	hud.visible = false
	_look(cam, Vector2(-1.0, 2.0), 20.0)
	await _frames(90)
	await _shot("kestrel")
	root.get_node("App").call("quit")


func _scroll_to(panel: Control, node_name: String) -> void:
	var target := panel.find_child(node_name, true, false) as Control
	var at: Node = target
	while at != null and not at is ScrollContainer:
		at = at.get_parent()
	if at != null:
		(at as ScrollContainer).ensure_control_visible(target)

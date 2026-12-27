extends SceneTree
## Captures Crew Hiring, Roster, and Training screenshots for issue #229 visual review.
## Run hidden:
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_crew_redesign.gd <out_dir> <w> <h> [mode]
## Modes:
##   all -> hiring_<w>x<h>.png, roster_<w>x<h>.png, training_<w>x<h>.png (+ hiring_id_<w>x<h>.png when w == 1280)

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "C:/tmp/ui_shots_229"
	var w := int(args[1]) if args.size() > 1 else 1280
	var h := int(args[2]) if args.size() > 2 else 720
	var mode := args[3] if args.size() > 3 else "all"
	root.size = Vector2i(w, h)
	DirAccess.make_dir_recursive_absolute(out)
	SaveGame.save_dir = "user://capture_crew_saves"

	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)

	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	var settings := root.get_node_or_null("Settings")
	if settings != null:
		settings.call("set_value", "help/tips", false)
	sim.unlocks.open_all()
	sim.company.money = 2230.0
	sim.company.reputation = 1.9
	sim.debug_set_tier(3)
	hud.get_dialogue_box().finish()

	# Hire a realistic early-mid crew for Roster & Hiring comparison
	sim.hire_staff("mira_solis")
	sim.hire_staff("nadia_voss")
	await _frames(4)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.get_modal().visible = false
	hud._toast_panel.visible = false
	hud._banner_panel.visible = false

	# 1. Hiring tab (English) — matches 05-crew-hiring.png (2 hired, fresh weekly board + specialists)
	hud.open_panel("staff")
	var panel := hud.get_panel("staff") as CrewPanel
	panel.set_tab("hire")
	await _frames(14)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.get_modal().visible = false
	hud._toast_panel.visible = false
	hud._banner_panel.visible = false
	await _frames(2)
	var hire_path := out.path_join("hiring_%dx%d.png" % [w, h])
	root.get_texture().get_image().save_png(hire_path)
	print("SAVED: %s" % hire_path)

	# 2. Hiring tab (Indonesian) at 1280x720 (or when requested)
	if mode == "all" and w == 1280:
		TranslationServer.set_locale("id")
		panel.set_tab("hire")
		panel.refresh()
		await _frames(8)
		hud._toast_panel.visible = false
		hud._banner_panel.visible = false
		var id_path := out.path_join("hiring_id_%dx%d.png" % [w, h])
		root.get_texture().get_image().save_png(id_path)
		print("SAVED: %s" % id_path)
		TranslationServer.set_locale("en")

	# 3. Roster tab with pending perk + mechanic & cook synergy buffs
	var board := sim.crew.get_hiring_board()
	for cand: Dictionary in board:
		var r := str(cand.get("role", ""))
		if r == "mechanic" or r == "cook":
			sim.hire_staff(str(cand["id"]))
	sim.crew.grant_xp(["mira_solis"], 260, "capture")
	hud.consume_recent_crew_level_up("mira_solis")
	await _frames(3)
	hud._modal_queue.clear()
	hud.get_modal().visible = false
	var backdrop := hud.find_child("ModalBackdrop", true, false) as Control
	if backdrop != null:
		backdrop.visible = false
	panel.set_tab("roster")
	panel.refresh()
	await _frames(10)
	hud._modal_queue.clear()
	hud.get_modal().visible = false
	if backdrop != null:
		backdrop.visible = false
	hud._toast_panel.visible = false
	hud._banner_panel.visible = false
	await _frames(2)
	var roster_path := out.path_join("roster_%dx%d.png" % [w, h])
	root.get_texture().get_image().save_png(roster_path)
	print("SAVED: %s" % roster_path)

	# 4. Training tab with Training Shed built + one crew in progress + free crew to enroll
	if mode == "all" and w == 1280:
		sim.build_on_plot("f", "training_shed")
		sim.crew.start_training("nadia_voss", "drill")
		panel.set_tab("train")
		panel.refresh()
		await _frames(10)
		hud.get_modal().visible = false
		hud._toast_panel.visible = false
		hud._banner_panel.visible = false
		await _frames(2)
		var train_path := out.path_join("training_%dx%d.png" % [w, h])
		root.get_texture().get_image().save_png(train_path)
		print("SAVED: %s" % train_path)

	if settings != null:
		settings.call("set_value", "help/tips", true)

	print("CREW_CAPTURE_OK")
	scene.queue_free()
	await _frames(3)
	root.get_node("App").call("quit", 0)


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame

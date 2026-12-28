extends SceneTree
## Dev-only: the side panels on a lively Dock-tier harbor, each scrolled top to bottom.
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_panels.gd <out_dir> [width height]

const MAX_PAGES := 3


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if not args.is_empty() else "user://panels"
	root.size = Vector2i(int(args[1]), int(args[2])) if args.size() > 2 else Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(out)
	SaveGame.save_dir = "user://capture_panels_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	sim.unlocks.open_all()
	sim.company.money = 2400.0
	sim.company.reputation = 1.8
	hud.get_dialogue_box().finish()
	for id: String in ["mira_solis", "nadia_voss"]:
		sim.hire_staff(id)
	var haul := CatchResult.new()
	for spec: Array in [["mackerel", 1.1], ["sardine", 0.4], ["cod", 3.2], ["herring", 0.6], ["cod", 2.8]]:
		haul.add_hand_catch(sim.species_db.get_by_id(spec[0]), {"weight_kg": spec[1], "handling": 0.9})
	sim.ingest_catch_result(haul)
	hud.get_modal().visible = false
	var shots: Array[Array] = [
		["trip", ""], ["boatshed", ""], ["market", "market"], ["market", "stock"],
		["staff", "roster"], ["staff", "hire"], ["staff", "train"], ["netloft", "gear"], ["netloft", "lures"], ["netloft", "pots"], ["build", ""],
		["town", "town"], ["town", "npcs"], ["quests", "story"], ["quests", "side"], ["aquarium", ""], ["branch", ""],
	]
	for shot in shots:
		hud.get_dialogue_box().finish()
		hud.get_modal().visible = false
		hud.close_panel()
		await _frames(10)
		hud.open_panel(str(shot[0]))
		var panel := hud.get_panel(str(shot[0])) as HudPanel
		if str(shot[1]) != "":
			panel.call("set_tab", shot[1])
		await _frames(14)
		var bar := panel.scroll_box.get_v_scroll_bar()
		print("%s %s: %d px of content in %d" % [shot[0], shot[1], int(bar.max_value), int(bar.page)])
		for page in MAX_PAGES:
			panel.scroll_box.scroll_vertical = int(bar.page * 0.95) * page
			hud.get_modal().visible = false
			await _frames(2)
			root.get_texture().get_image().save_png(out.path_join("%s_%s_%d.png" % [shot[0], shot[1], page]))
			if bar.value + bar.page >= bar.max_value - 1.0:
				break
	print("PANELS_CAPTURE_OK")
	scene.queue_free()
	await _frames(3)
	root.get_node("App").call("quit", 0)


func _frames(n: int) -> void:
	for i in n:
		await process_frame

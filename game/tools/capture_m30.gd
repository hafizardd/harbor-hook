extends SceneTree
## Dev-only: every panel and the main screens at 1280x720 (#114), in Bahasa Indonesia
## unless you ask for English. Used to compare before and after a design change.
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m30.gd <out_dir> [panels|world] [id|en]

var _out := "user://m30"


func _initialize() -> void:
	_run.call_deferred()


func _shot(shot_name: String, frames: int = 12) -> void:
	for _i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	var part := args[1] if args.size() > 1 else "panels"
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.save_dir = "user://capture_m30_saves"
	root.size = Vector2i(1280, 720)
	var settings := root.get_node("Settings")
	settings.set("path", "user://capture_m30.cfg")
	settings.call("set_value", "ui/language", args[2] if args.size() > 2 else "id")
	if part == "world":
		var menu := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
		root.add_child(menu)
		await _shot("menu", 60)
		for view: String in ["new", "settings", "help"]:
			menu.call("show_view", view, false)
			await _shot("menu_" + view, 30)
		menu.queue_free()
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for _i in 6:
		await process_frame
	var sim: HarborSim = scene.get("sim")
	sim.autosave_enabled = false
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.unlocks.open_all()
	sim.debug_set_tier(4)
	sim.company.money = 60000.0
	sim.company.reputation = 4.5
	sim.company.know_how = 60
	sim.unlock_smoker()
	for plot: Array in [["e", "crew_mess"], ["f", "boat_shed"], ["g", "aquarium"], ["h", "training_shed"]]:
		sim.build_on_plot(plot[0], plot[1])
	for staff in sim.get_available_staff().slice(0, 4):
		sim.hire_staff(str(staff["id"]))
	var haul := CatchResult.new()
	for id: String in ["cod", "herring", "mackerel", "haddock", "halibut", "crab"]:
		haul.add_hand_catch(sim.species_db.get_by_id(id), {"weight_kg": 2.0, "handling": 0.9})
	sim.ingest_catch_result(haul)
	sim.branches.unlock_branch("saltbridge")
	for _i in 9:
		sim.tick_day()
		sim.pending_event = {}
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.get_modal().visible = false
	if part == "panels":
		for spec: Array in [["trip"], ["boatshed"], ["market", "market", "stock"], ["staff", "roster", "hire", "train"], ["netloft", "gear", "lures", "pots"], ["build"],
				["town", "town", "npcs", "board", "kitchen"], ["quests", "story", "unlocks"], ["aquarium", "tanks"], ["branch"], ["journal"], ["calendar"]]:
			hud.open_panel(str(spec[0]))
			for tab: String in (spec.slice(1) if spec.size() > 1 else [""]):
				if tab != "":
					hud.get_panel(str(spec[0])).call("set_tab", tab)
				hud.get_modal().visible = false
				await _shot("%s_%s" % [spec[0], tab])
		hud.show_angler()
		await _shot("angler")
	else:
		await _shot("harbor", 30)
		hud.open_harbor_menu()
		await _shot("pause")
		hud.close_harbor_menu()
		hud.open_sea_chart()
		await _shot("chart")
		hud.close_sea_chart()
		hud.get_dialogue_box().start_dialogue(str(sim.story.dialogues.keys()[0]))
		hud.get_dialogue_box().reveal_instant()
		await _shot("dialogue")
		hud.get_dialogue_box().finish()
		hud.get_modal().show_festival_invite(sim.events.get_festival_rivals())
		await _shot("festival")
		hud.get_modal().visible = false
		sim.set_view_harbor("saltbridge")
		await _shot("saltbridge", 60)
		sim.set_view_harbor("skarra")
		scene.call("enter_view", "fishing", {"mode": "pier"})
		await _shot("fishing", 60)
	settings.call("set_value", "ui/language", "")
	root.get_node("App").call("quit", 0)

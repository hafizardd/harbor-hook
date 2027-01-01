extends SceneTree
## Dev-only: every panel and the main screens at 1280x720 (#114), in Bahasa Indonesia
## unless you ask for English. Used to compare before and after a design change.
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m30.gd <out_dir> [panels|popups|world] [id|en] [height, 1440 for 2560x1440]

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
	var tall := int(args[3]) if args.size() > 3 else 720
	root.size = Vector2i(tall * 16 / 9, tall)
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
		for spec: Array in [["trip"], ["boatshed"], ["market", "market", "stock", "smoke", "bait"], ["staff", "roster", "hire", "train"], ["netloft", "gear", "lures", "pots"], ["build"],
				["town", "town", "npcs", "board", "kitchen"], ["quests", "story", "unlocks"], ["aquarium", "tanks", "trophies", "ledger"], ["branch", "harbor", "freight", "reports"], ["journal"], ["calendar"]]:
			hud.open_panel(str(spec[0]))
			for tab: String in (spec.slice(1) if spec.size() > 1 else [""]):
				if tab != "":
					hud.get_panel(str(spec[0])).call("set_tab", tab)
				hud.get_modal().visible = false
				await _shot("%s_%s" % [spec[0], tab])
		hud.show_angler()
		await _shot("angler")
	elif part == "popups":
		await _popups(sim, hud.get_modal())
		scene.call("enter_view", "fishing", {"mode": "pier"})
		await _shot("fishing_read", 60)
		var fishing: Fishing3D = scene.get("_fishing")
		fishing.controller.last_entry = {"species_id": "halibut", "species_name": "Halibut", "length_cm": 120.0, "weight_kg": 21.5, "morph": "golden", "grade": "A"}
		fishing.controller._set_state(FishingController.State.RESULT)
		fishing.hud.show_result(fishing.controller.last_entry)
		await _shot("fishing_catch", 30)
		fishing.hud.show_summary(haul)
		await _shot("fishing_summary", 30)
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


func _popups(sim: HarborSim, modal: HudModal) -> void:
	var member := str(sim.crew.hired_staff[0]["id"])
	var quest: Dictionary = sim.quests.get_quests_by_type("story", "active").front() if not sim.quests.get_quests_by_type("story", "active").is_empty() else {"title": "First Light", "type": "story"}
	var shots := {
		"quest": modal.show_quest_complete.bind(quest, {"money": 50.0, "reputation": 0.2, "know_how": 3}),
		"perk": modal.show_crew_perk_choice.bind(member, 3),
		"goals": modal.show_season_goals,
		"spot": modal.show_fishing_choice,
		"event": modal.show_event.bind(sim.events.events_pool[0]),
		"buyout": modal.show_buyout_confirm.bind(20000.0),
		"look": func() -> void:
			modal.show_harbor_menu()
			modal.show_look_page(),
		"tier": modal.show_tier_reveal.bind({"name": "Working Harbor", "set_pieces": ["crane"]}, []),
		"settings": modal.open_settings,
		"help": modal.open_help,
	}
	for id: String in shots:
		modal.visible = false
		(shots[id] as Callable).call()
		await _shot("popup_" + id, 40)
	modal.visible = false
	modal.close_pages()

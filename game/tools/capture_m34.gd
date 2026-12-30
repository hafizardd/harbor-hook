extends SceneTree
## Dev-only: the calendar (#291), the season goals (#295) and the medal shelf.
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m34.gd <out_dir> [width height] [locale]

var _out := "user://m34"


func _initialize() -> void:
	_run.call_deferred()


func _shot(shot_name: String) -> void:
	for _i in 14:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	root.size = Vector2i(int(args[1]), int(args[2])) if args.size() > 2 else Vector2i(1280, 720)
	if args.size() > 3:
		TranslationServer.set_locale(args[3])
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.save_dir = "user://capture_m34_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for _i in 6:
		await process_frame
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.set_speed(0)
	for i in 6:
		sim.tick_day()
	hud._modal_queue.clear()
	hud.get_modal().visible = false
	var offer := sim.quests.get_board_offers()[0]
	sim.quests.accept_board_offer(str(offer["id"]))
	hud.get_modal().visible = false
	hud._modal_queue.clear()
	hud.get_modal().show_season_goals()
	await _shot("goals")
	hud.get_modal().visible = false
	sim.ambitions.choose(str(sim.ambitions.get_offers()[0]["id"]))
	sim.ambitions.current["reached"] = 1
	hud.refresh()
	await _shot("harbor")
	hud.open_panel("calendar")
	var panel := hud.get_panel("calendar") as CalendarPanel
	await _shot("calendar")
	panel.turn_page(2)
	panel.pick_day(SimAgenda.day_number(1, 2, 15))
	await _shot("calendar_autumn")
	sim.ambitions.medals = [{"season": 0, "id": "hand_fish", "reached": 3}, {"season": 1, "id": "hearts", "reached": 1}]
	hud.open_panel("quests")
	(hud.get_panel("quests") as QuestPanel).set_tab("awards")
	await _shot("awards")
	print("M34_CAPTURE_OK ", _out)
	root.get_node("App").call("quit", 0)

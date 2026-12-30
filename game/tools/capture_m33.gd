extends SceneTree
## Dev-only: the "Clear and honest" screens (#292-#299): quest card, journal,
## unlocks, kitchen, the buyout and the journal after the ending.
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m33.gd <out_dir> [width height] [locale]

var _out := "user://m33"


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(shot_name: String) -> void:
	await _frames(12)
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
	SaveGame.save_dir = "user://capture_m33_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.set_speed(0)
	hud.get_modal().visible = false
	hud.refresh()
	await _frames(20)
	hud.open_panel("quests")
	await _shot("journal")
	(hud.get_panel("quests") as QuestPanel).set_tab("unlocks")
	await _shot("unlocks")
	sim.company.reputation = 2.0
	sim.town.set_project_open("pella_cafe", true)
	sim.story.mark_dialogue_seen(TownPanel.KITCHEN_TALK)
	sim.story.mark_dialogue_seen(SimStory.OFFER_DIALOGUE)
	var town := hud.get_panel("town") as TownPanel
	hud.open_panel("town")
	town.set_tab("kitchen")
	await _frames(3)
	(town.find_child("Pick_pan_herring", true, false) as Button).pressed.emit()
	await _shot("kitchen_missing")
	for row: Array in [["herring", 2, "B"], ["mackerel", 5, "B"]]:
		var sp := sim.species_db.get_by_id(str(row[0]))
		sim.home.inventory.cold_store.append({
			"id": sim.next_id(), "species_id": row[0], "species_name": str(sp["name"]), "qty": row[1],
			"weight_kg": 1.0, "grade": row[2], "morph": "", "days_in_store": 0, "days_until_spoil": 5,
			"base_price": int(sp["base_price"]), "hand_caught": false, "alive": false, "cost_basis": 0.0,
		})
	town.focus_recipe("grilled_mackerel")
	await _shot("kitchen_ready")
	sim.story.request_buyout_offer()
	await _shot("buyout")
	hud.get_modal().visible = false
	sim.story.trigger_council_vote()
	await _shot("ending")
	hud.get_modal().visible = false
	hud.open_panel("quests")
	(hud.get_panel("quests") as QuestPanel).set_tab("story")
	await _shot("journal_after")
	print("M33_CAPTURE_OK ", _out)
	root.get_node("App").call("quit", 0)

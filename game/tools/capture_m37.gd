extends SceneTree
## Dev-only: people who ask in person, and things to find (#305, #306).
## godot_hidden.ps1 res://tools/capture_m37.gd <out_dir> [w] [h] [locale]

var _out := ""
var _scene: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	root.size = Vector2i(int(args[1]) if args.size() > 1 else 1280, int(args[2]) if args.size() > 2 else 720)
	if args.size() > 3:
		TranslationServer.set_locale(args[3])
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.save_dir = "user://capture_m37"
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await create_timer(0.4).timeout
	var sim: HarborSim = _scene.sim
	sim.autosave_enabled = false
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	sim.town.set_project_open("pella_cafe", true)
	for npc in sim.town.get_npcs():
		sim.town.npc_met[npc["id"]] = true
		sim.story.mark_dialogue_seen(str(npc["default_dialogue"]))
	var walk: HarborWalk = _scene.get_walk()
	var hud: HarborHUD = walk.hud
	sim.quests.board_offers.clear()
	for id: String in ["req_moen_sales_1", "req_pella_mackerel_1"]:
		sim.quests._post_offer(id, sim.quests.get_quest_def(id), {})
	sim.quests.activate_quest("heart_noor_haddad_3")
	sim.quests.activate_quest("heart_gunnar_3")
	for o: String in ["o0", "o1"]:
		sim.quests.on_find(SimQuests.find_id("heart_gunnar_3", o))
	hud.guide.visible = false
	sim.quests.focus_quest("heart_noor_haddad_3")
	walk.time_of_day.set_time(0.40)
	await create_timer(0.6).timeout
	hud.bookmark_requested.emit("town")
	await create_timer(1.6).timeout
	await _shot("above")
	walk.set_on_foot(true, true)
	walk.walker.place(walk.folk.spot_of("mayor_moen") + Vector2(-0.6, 3.6))
	await create_timer(1.4).timeout
	await _shot("street")
	walk.walker.place(Vector2(1.9, -11.0))
	await create_timer(1.2).timeout
	await _shot("find")
	walk.walker.place(walk.folk.spot_of("mayor_moen") + Vector2(0.2, 1.0))
	walk._talk("npc:mayor_moen")
	hud.get_dialogue_box().reveal_instant()
	await create_timer(1.4).timeout
	await _shot("ask")
	hud.get_dialogue_box().finish()
	await create_timer(0.5).timeout
	(hud.get_panel("town") as TownPanel).set_tab("npcs")
	hud.open_panel("town")
	await create_timer(0.8).timeout
	await _shot("panel")
	hud.open_panel("quests")
	(hud.get_panel("quests") as QuestPanel).set_tab("side")
	await create_timer(0.8).timeout
	await _shot("journal")
	print("M37_CAPTURE_OK")
	root.get_node("App").call("quit", 0)


func _shot(shot: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(shot + ".png"))

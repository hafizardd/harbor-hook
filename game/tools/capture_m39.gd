extends SceneTree
## Dev-only: the longer story in the journal, the quest card and a scene (#294, #298).
## godot_hidden.ps1 res://tools/capture_m39.gd <out_dir> [w] [h] [locale]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[1]) if args.size() > 1 else 1280, int(args[2]) if args.size() > 2 else 720)
	if args.size() > 3:
		TranslationServer.set_locale(args[3])
	DirAccess.make_dir_recursive_absolute(args[0])
	SaveGame.save_dir = "user://capture_m39"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await create_timer(0.4).timeout
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	var walk: HarborWalk = scene.get_walk()
	var hud: HarborHUD = walk.hud
	hud.guide.visible = false
	walk.time_of_day.set_time(0.40)
	var shot := func(shot_name: String) -> void:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(str(args[0]).path_join(shot_name + ".png"))
	var steps: Array[String] = []
	for chapter: String in ["prologue", "ch1"]:
		steps.append_array(sim.quests.chapter_steps(chapter))
	sim.quests.quest_states.clear()
	for id in steps:
		if id == "ch1_03_festival_place":
			break
		sim.quests.quest_states[id] = {"id": id, "state": "completed", "progress": {}, "accepted_day": 0, "deadline_day": 0, "data": {}}
	sim.story.active_chapter = "ch1"
	sim.quests.activate_quest("ch1_03_festival_place")
	sim.events.called_contest = sim.calendar.total_days + 4
	for id: String in ["c1_torn_page", "c1_rivals"]:
		sim.story.mark_dialogue_seen(id)
	sim.today.letters_read = 2
	hud.refresh()
	await create_timer(1.0).timeout
	await shot.call("waiting")
	hud.open_panel("quests")
	await create_timer(0.8).timeout
	await shot.call("quest")
	var panel := hud.get_panel("quests")
	(panel.find_child("StorySoFarButton", true, false) as Button).pressed.emit()
	await create_timer(0.6).timeout
	await shot.call("so_far")
	var scroll := panel.find_child("TornPage_1", true, false) as Control
	if scroll != null:
		var up: Node = scroll.get_parent()
		while up != null and not up is ScrollContainer:
			up = up.get_parent()
		if up != null:
			(up as ScrollContainer).ensure_control_visible(scroll)
	await create_timer(0.4).timeout
	await shot.call("pages")
	hud.close_panel()
	sim.dialogue_requested.emit("c1_torn_page")
	await create_timer(1.6).timeout
	hud.get_dialogue_box().reveal_instant()
	await create_timer(0.5).timeout
	await shot.call("scene")
	print("M39_CAPTURE_OK")
	root.get_node("App").call("quit", 0)

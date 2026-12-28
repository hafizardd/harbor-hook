extends SceneTree
## Captures the Quest Journal notebook (#271) for visual review.
## Run hidden:
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_quest_journal_redesign.gd <out_dir> <w> <h> [en|id] [colorblind]

var _out := ""
var _tag := ""
var _hud: HarborHUD


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	root.size = Vector2i(int(args[1]), int(args[2]))
	var lang := args[3] if args.size() > 3 else "en"
	_tag = "%s_%s%s" % [args[2], lang, "_cb" if args.size() > 4 else ""]
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.save_dir = "user://capture_quest_journal_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	TranslationServer.set_locale(lang)
	root.get_node("Settings").call("set_value", "assists/colorblind_cues", args.size() > 4)
	var sim: HarborSim = scene.sim
	_hud = scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()
	_hud.guide.skip()
	_hud.guide.visible = false
	_hud.set_speed(0)
	var haul := CatchResult.new()
	for spec: Array in [["cod", 2.4], ["mackerel", 0.9], ["sardine", 0.3], ["sardine", 0.3]]:
		haul.add_hand_catch(sim.species_db.get_by_id(spec[0]), {"weight_kg": spec[1], "handling": 0.9})
	sim.ingest_catch_result(haul)
	sim.quests.unlocked_milestones["ms_golden_morph"] = true
	sim.quests.unlocked_milestones["ms_ten_hand_catches"] = true
	await _frames(90)
	_quiet()
	_hud.open_panel("quests")
	var panel := _hud.get_panel("quests") as QuestPanel
	await _shot("story")
	var offers := sim.quests.get_side_quests("available")
	sim.quests.accept_side_quest(str(offers[0]["id"]))
	panel.select_quest(str(offers[1]["id"]))
	await _shot("side")
	panel.select_quest(str(offers[0]["id"]))
	await _shot("side_doing")
	panel.set_tab("unlocks")
	await _shot("unlocks")
	panel.set_tab("awards")
	await _shot("awards")
	# Late game: every chapter's offers, contracts running and blocked, a step with two goals.
	for id: String in sim.quests.catalog:
		if id.begins_with("pro_"):
			sim.quests.quest_states[id] = {"state": "completed", "progress": {}}
	sim.quests.activate_quest("ch1_02_build_cold_smoker")
	sim.story.chapter = "ch4"
	sim.story.active_chapter = "ch4"
	sim.quests.reset_board()
	sim.quests.sign_contract("ctr_auction_sardine")
	_quiet()
	panel.set_tab("story")
	await _shot("late_story")
	panel.select_quest("ctr_restaurant_monkfish")
	await _shot("late_blocked")
	panel.select_quest("ctr_auction_sardine")
	await _shot("late_contract")
	print("QUEST_JOURNAL_CAPTURE_OK")
	scene.queue_free()
	await _frames(3)
	root.get_node("App").call("quit", 0)


func _quiet() -> void:
	_hud.get_modal().visible = false
	_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()
	var toast := _hud.find_child("ToastPanel", true, false) as Control
	if toast != null:
		toast.visible = false


func _shot(shot: String) -> void:
	await _frames(12)
	_quiet()
	var panel := _hud.get_panel("quests")
	var bar := panel.scroll_box.get_v_scroll_bar()
	print("%s: %d px of content in %d, panel min %s, panel %s" % [shot, int(bar.max_value), int(bar.page), panel.get_combined_minimum_size(), panel.size])
	await _frames(2)
	root.get_texture().get_image().save_png(_out.path_join("%s_%s.png" % [shot, _tag]))


func _frames(n: int) -> void:
	for i in n:
		await process_frame

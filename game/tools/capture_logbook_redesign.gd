extends SceneTree
## Captures the Logbook (#272) for visual review.
## Run hidden:
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_logbook_redesign.gd <out_dir> <w> <h> [en|id] [colorblind]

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
	SaveGame.save_dir = "user://capture_logbook_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	TranslationServer.set_locale(lang)
	root.get_node("Settings").call("set_value", "assists/colorblind_cues", args.size() > 4)
	var sim: HarborSim = scene.sim
	_hud = scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	_hud.guide.skip()
	_hud.guide.visible = false
	_hud.set_speed(0)
	for spec: Array in [["sardine", 4, 0.0], ["herring", 2, 0.0], ["flounder", 1, 0.0], ["sea_trout", 1, 3.42], ["cod", 2, 4.82], ["wrasse", 1, 0.0], ["halibut", 1, 61.0], ["old_copperjaw", 1, 44.0], ["crab", 3, 1.1], ["squid", 2, 1.4], ["garfish", 0, 0.0]]:
		if int(spec[1]) == 0:
			continue
		sim.inventory.journal[spec[0]] = {"caught": spec[1], "morphs": {"normal": 1, "golden": int(spec[1]) - 1}, "first": spec[0] == "squid", "best_lure": "", "best_lure_count": 0, "lures": {}}
		sim.inventory.discovered_species[spec[0]] = true
		if float(spec[2]) > 0.0:
			sim.inventory.species_records[spec[0]] = {"weight_kg": spec[2], "length_cm": 61.4}
	for ground in sim.grounds.slice(0, 4):
		ground["available"] = true
	sim.company.titles.append("Golden Angler")
	sim.company.active_title = "Golden Angler"
	sim.company.owner_xp = SimAngler.xp_for_level(6) + 130
	sim.angler.ranks = {"quick_set": 1, "feel_the_line": 1, "far_sight": 1}
	await _frames(20)
	_hud.open_panel("journal")
	var panel := _hud.get_panel("journal") as FishJournalPanel
	await _shot("contents")
	for id: String in ["cod", "garfish", "sea_trout", "halibut", "crab", "squid", "old_copperjaw", "harbor_king", "lobster"]:
		panel.select_species(id)
		await _shot("fish_" + id)
	(panel.find_child("BackToJournal", true, false) as Button).pressed.emit()
	(panel.find_child("Ground_all", true, false) as Button).pressed.emit()
	await _shot("all")
	(panel.find_child("Ground_the_deep", true, false) as Button).pressed.emit()
	await _shot("locked")
	panel.show_angler()
	panel.select_perk("fine_tip")
	await _shot("angler")
	panel.select_perk("contract_book")
	await _shot("angler_locked")
	panel.show_journal()
	await _frames(6)
	root.get_texture().get_image().save_png(_out.path_join("turning_%s.png" % _tag))
	print("LOGBOOK_CAPTURE_OK")
	scene.queue_free()
	await _frames(3)
	root.get_node("App").call("quit", 0)


func _shot(shot: String) -> void:
	await create_timer(0.45).timeout
	_hud._modal_queue.clear()
	_hud.get_modal().visible = false
	_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()
	await _frames(3)
	var panel := _hud.get_panel("journal")
	var note := ""
	for page_name: String in ["LeftPage", "RightPage"]:
		var page := panel.find_child(page_name, true, false) as Control
		note += " %s %s of %s" % [page_name, page.get_combined_minimum_size(), page.size]
	print(shot + note)
	root.get_texture().get_image().save_png(_out.path_join("%s_%s.png" % [shot, _tag]))


func _frames(n: int) -> void:
	for i in n:
		await process_frame

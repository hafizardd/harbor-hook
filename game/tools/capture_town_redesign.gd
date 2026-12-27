extends SceneTree
## Captures all Lyngvik Town noticeboard redesign screenshots (#231) into an output folder:
##   - townsfolk_<w>x<h>.png, restoration_<w>x<h>.png
##   - (when mode == "all", at 1280x720):
##       townsfolk_id_1280x720.png, restoration_id_1280x720.png,
##       kitchen_1280x720.png, board_1280x720.png
##
## Run hidden (never open a visible window):
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_town_redesign.gd C:/tmp/ui_shots_231 1280 720 all
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_town_redesign.gd C:/tmp/ui_shots_231 2560 1440 hi

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "C:/tmp/ui_shots_231"
	var w := int(args[1]) if args.size() > 1 else 1280
	var h := int(args[2]) if args.size() > 2 else 720
	var mode := args[3] if args.size() > 3 else "all"
	root.size = Vector2i(w, h)
	DirAccess.make_dir_recursive_absolute(out)
	SaveGame.save_dir = "user://capture_town_saves"

	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)

	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	hud.set_speed(0)
	sim.unlocks.open_all()
	sim.company.money = 2230.0
	sim.company.reputation = 1.9

	# Seed fresh favorite catches (Mackerel for Pella, Cod for Gunnar, Herring for Old Ebbe + Kitchen).
	var haul := CatchResult.new()
	haul.add_hand_catch(sim.species_db.get_by_id("mackerel"), {"weight_kg": 1.1, "handling": 0.9})
	haul.add_hand_catch(sim.species_db.get_by_id("cod"), {"weight_kg": 2.4, "handling": 0.9})
	for _i in range(3):
		haul.add_hand_catch(sim.species_db.get_by_id("herring"), {"weight_kg": 0.45, "handling": 0.9})
	sim.ingest_catch_result(haul)
	sim.quests.refresh_board(true)

	await _frames(4)
	_quiet_overlays(hud)

	hud.open_panel("town")
	var tp := hud.get_panel("town") as TownPanel
	tp.select_npc("pella")
	tp.select_project("fish_market_hall")
	await _frames(10)
	_quiet_overlays(hud)

	# 1. Townsfolk (English)
	TranslationServer.set_locale("en")
	tp.set_tab("npcs")
	tp.refresh()
	await _frames(6)
	_quiet_overlays(hud)
	_save(out, "townsfolk_%dx%d.png" % [w, h])

	# 2. Restoration (English)
	tp.set_tab("town")
	tp.select_project("fish_market_hall")
	tp.refresh()
	await _frames(6)
	_quiet_overlays(hud)
	_save(out, "restoration_%dx%d.png" % [w, h])

	if mode == "all":
		# 3. Townsfolk (Indonesian)
		TranslationServer.set_locale("id")
		tp.set_tab("npcs")
		tp.refresh()
		await _frames(6)
		_quiet_overlays(hud)
		_save(out, "townsfolk_id_%dx%d.png" % [w, h])

		# 4. Restoration (Indonesian)
		tp.set_tab("town")
		tp.select_project("fish_market_hall")
		tp.refresh()
		await _frames(6)
		_quiet_overlays(hud)
		_save(out, "restoration_id_%dx%d.png" % [w, h])

		# 5. Notice Board (English, with active board offers)
		TranslationServer.set_locale("en")
		tp.set_tab("board")
		tp.refresh()
		await _frames(6)
		_quiet_overlays(hud)
		_save(out, "board_%dx%d.png" % [w, h])

		# 6. Kitchen (English, with Pella's Café open & Pan Herring unfolded)
		sim.town.set_project_open("pella_cafe", true)
		sim.town.add_hearts("pella", 1.5)
		tp.focus_recipe("pan_herring")
		await _frames(8)
		_quiet_overlays(hud)
		_save(out, "kitchen_%dx%d.png" % [w, h])

	TranslationServer.set_locale("en")
	print("TOWN_CAPTURE_OK")
	scene.queue_free()
	await _frames(3)
	root.get_node("App").call("quit", 0)


func _quiet_overlays(hud: HarborHUD) -> void:
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.get_modal().visible = false
	if hud.guide != null:
		hud.guide.confirm_tip()
		var gcard := hud.guide.find_child("GuideCard", true, false) as Control
		if gcard != null:
			gcard.visible = false
	for overlay_name: String in ["Toast", "QuestBanner"]:
		var ov := hud.find_child(overlay_name, true, false) as Control
		if ov != null:
			ov.visible = false


func _save(out: String, filename: String) -> void:
	var path := out.path_join(filename)
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("SAVED: %s (%dx%d)" % [path, img.get_width(), img.get_height()])


func _frames(n: int) -> void:
	for _i in n:
		await process_frame

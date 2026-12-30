extends SceneTree
## Screens of the character creator, the look page and new faces in the harbor (#302, #303).
## Usage: tools/godot_hidden.ps1 res://tools/capture_m35.gd <out_dir> <w> <h> [locale]

var _out := ""


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(id: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_out, id])


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = Vector2i(int(args[1]), int(args[2]))
	if args.size() > 3:
		TranslationServer.set_locale(args[3])
	var menu := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate() as Control
	root.add_child(menu)
	await _frames(30)
	menu.call("show_view", "new")
	await _frames(200)
	await _shot("creator")
	menu.queue_free()
	await _frames(3)
	SaveGame.save_dir = "user://capture_m35_saves"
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
	sim.player_look = "me:4,3,1,1,2,1,2"
	hud.owner_look_changed.emit()
	for id: String in ["mara_quinn", "calder_voss", "solveig", "captain_hal"]:
		sim.town.npc_met[id] = true
	await _frames(60)
	await _shot("harbor")
	hud.open_panel("town")
	await _frames(20)
	await _shot("town")
	hud.close_panel()
	hud.open_harbor_menu()
	await _frames(20)
	var look := hud.find_child("MenuLook", true, false) as Button
	if look != null:
		await _shot("menu")
		look.pressed.emit()
		await _frames(20)
		await _shot("look")
	print("M35_CAPTURE_OK")
	root.get_node("App").call("quit", 0)

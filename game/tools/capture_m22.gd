extends SceneTree
## Dev-only: the screens changed after QA round 1 (#184).
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m22.gd <out_dir> [width height]

var _out := "user://m22"


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	root.size = Vector2i(int(args[1]), int(args[2])) if args.size() > 2 else Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.save_dir = "user://capture_m22_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	hud.get_modal().visible = false

	# A scene that starts over an open panel.
	hud.open_panel("market")
	await _frames(15)
	hud.get_cutscene_player().play_cutscene(_scene_id(3), true)
	await _frames(40)
	await _shot("scene")
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	await _frames(20)

	# The owner is at sea and a second boat waits.
	sim.unlocks.open_all()
	sim.company.money = 9000.0
	sim.debug_set_tier(2)
	sim.fleet.buy_boat("skiff")
	for id: String in ["mira_solis", "nadia_voss"]:
		sim.hire_staff(id)
	sim.plan_trip("harbor_shallows", "", "owner")
	hud.get_modal().visible = false
	hud.open_panel("trip")
	await _frames(4)
	var second := hud.get_panel("trip").find_child("SelectBoat_%s" % sim.fleet.boats[1]["id"], true, false) as Button
	second.pressed.emit()
	await _frames(15)
	await _shot("owner_busy")
	hud.close_panel()

	hud.get_modal().show_tank_swap({"species_name": "Mackerel", "weight_kg": 1.12}, {"species_name": "Herring"}, func() -> void: pass)
	await _frames(20)
	await _shot("tank_swap")
	hud.get_modal().visible = false
	await _frames(15)

	# Gunnar's card beside the wind and depth panels.
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, 1)
	hud.guide._replay = true
	hud.choose_fishing("pier")
	await _frames(150)
	await _shot("pier_tour")
	root.get_node("App").call("quit")


func _scene_id(index: int) -> String:
	var scenes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes.json"))
	return str(((scenes["cutscenes"] as Array)[index] as Dictionary)["id"])

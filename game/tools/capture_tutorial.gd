extends SceneTree
## Dev-only: tutorial screenshots (PLAN §0d, PR 5): every step of the first day,
## the fishing hints, tips and the Help page.
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_tutorial.gd <out_dir> [WxH]

var _out: String = "user://"
var _scene: Node
var _hud: HarborHUD
var _guide: HarborGuide


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://"
	var wh := (args[1] if args.size() > 1 else "1280x720").split("x")
	root.size = Vector2i(int(wh[0]), int(wh[1]))
	DirAccess.make_dir_recursive_absolute(_out)
	var settings := root.get_node("Settings")
	settings.set("path", "user://capture_tutorial.cfg") # never the player's own settings
	settings.call("reset_to_defaults")
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(4)
	_hud = _scene.get_node("HUD/HarborHUD") as HarborHUD
	_guide = _hud.guide
	var sim: HarborSim = _scene.sim
	_scene._time_of_day.running = false
	_scene._time_of_day.set_time(0.32)
	sim.story.begin_new_game(false)
	await _shot("01_welcome")
	_guide.next_step()
	await _shot("02_fish")
	_hud.open_panel("fish")
	await _shot("03_fish_spot")
	_hud.get_modal().visible = false
	await _fishing()
	var res := CatchResult.new()
	for i in 3:
		res.add_hand_catch(sim.species_db.get_by_id("sardine" if i < 2 else "herring"), {"weight_kg": 0.3, "handling": 0.9, "lure_id": "spoon"})
	sim.ingest_catch_result(res)
	_quiet()
	await _frames(10)
	_quiet()
	await _shot("10_sell")
	_hud.open_panel("market")
	await _shot("11_sell_panel")
	_hud.close_panel()
	_guide.next_step()
	_hud.open_panel("town")
	await _shot("12_talk")
	_hud.close_panel()
	_guide.next_step()
	_hud.open_panel("staff")
	await _shot("13_hire")
	_hud.close_panel()
	_guide.next_step()
	await _shot("14_sail")
	_hud.open_panel("trip")
	await _shot("15_sail_panel")
	_hud.close_panel()
	_guide.next_step()
	await _shot("16_day")
	_guide.next_step()
	await _shot("17_done")
	_guide.next_step()
	await _frames(200) # toasts leave
	_hud.open_panel("netloft")
	await _shot("20_tip_panel")
	_hud.close_panel()
	_hud.show_journal()
	await _shot("21_tip_journal")
	_hud.close_panel()
	_hud.open_sea_chart()
	await _shot("22_tip_chart")
	_hud.close_sea_chart()
	_hud.open_harbor_menu()
	await _shot("23_menu")
	_hud.get_modal().open_help()
	(_hud.get_modal().find_child("Topic_fight_moves", true, false) as Button).button_pressed = true
	await _shot("24_help")
	_scene.queue_free()
	await _frames(3)
	var menu: Node = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await _frames(60)
	await _shot("25_main_menu")
	menu.queue_free()
	await _frames(3)
	print("TUTORIAL_CAPTURE_OK")
	root.get_node("App").call("quit", 0)


func _fishing() -> void:
	_scene.enter_view("fishing", {"mode": "pier"})
	var c: FishingController = (_scene.get_node("HarborWorld/Fishing3D") as Fishing3D).controller
	while c.state != FishingController.State.READ:
		await process_frame
	await _shot("04_cast")
	c.release_cast(0.7)
	while c.state != FishingController.State.RETRIEVE:
		await process_frame
	c.primary_pressed()
	await _shot("05_reel")
	c.primary_released()
	var biter: FishAgent = c.pond.agents[0]
	biter.interest = 1.0
	biter.set_state(FishAgent.State.FOLLOW)
	for _i in 1800:
		if c.state == FishingController.State.STRIKE:
			c.primary_pressed()
			c.primary_released()
		if c.state == FishingController.State.FIGHT:
			await _shot("06_fight")
			break
		c.lure.pos.y = -biter.home_depth
		if biter.state in [FishAgent.State.WANDER, FishAgent.State.FOLLOW]:
			biter.pos = c.lure.pos + Vector3(0.2, 0.0, 0.2)
		await process_frame
	c.finish()
	_scene.enter_view("diorama")
	await _frames(10)


func _quiet() -> void:
	_hud.get_dialogue_box().finish()
	if _hud.get_cutscene_player().is_playing():
		_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(shot_name: String) -> void:
	await _frames(24)
	root.get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))

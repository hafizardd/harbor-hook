extends SceneTree
## Pictures of the round 2 work: dialogue looks, money, Pella's café, the tour.
## Run hidden: tools/godot_hidden.ps1 res://tools/capture_round2.gd <out_dir> [en|id] [part ...]

var _out: String = ""
var _parts: PackedStringArray = []
var _scene: Node
var _sim: HarborSim
var _hud: HarborHUD


func _initialize() -> void:
	call_deferred("_run")


func _wants(part: String) -> bool:
	return _parts.is_empty() or _parts.has(part)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(shot: String) -> void:
	await _frames(2)
	root.get_texture().get_image().save_png(_out.path_join(shot + ".png"))


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var lang := args[1] if args.size() > 1 else "en"
	_parts = args.slice(2)
	root.size = Vector2i(1280, 720)
	SaveGame.save_dir = "user://capture_round2"
	TranslationServer.set_locale(lang)
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(10)
	_sim = _scene.get("sim")
	_sim.autosave_enabled = false
	_sim.player_name = "Astrid"
	_hud = _scene.get_node("HUD/HarborHUD") as HarborHUD
	_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()
	await _frames(4)
	if _wants("dialogue"):
		await _dialogue()
	if _wants("money"):
		await _money()
	if _wants("tour"):
		await _tour()
	if _wants("cafe"):
		await _cafe()
	root.get_node("App").call("quit")


func _dialogue() -> void:
	var box := _hud.get_dialogue_box()
	_hud.get_cutscene_player().play_cutscene("s1_ferry_arrival", true)
	await _frames(40)
	for i in 4:
		box.reveal_instant()
		await _frames(20)
		await _shot("dialogue_%d" % (i + 1))
		box.advance()
	_hud.get_cutscene_player().skip()
	await _frames(10)
	box.start_dialogue("s2_the_shack")
	box.advance()
	await _frames(10)
	await _shot("dialogue_logbook")
	box.finish()
	box.start_dialogue("gunnar_chat")
	box.reveal_instant()
	await _shot("dialogue_chat")
	box.finish()


func _money() -> void:
	_sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	for amount: float in [3068.0, 48250.0, 1284000.0]:
		_sim.company.money = amount
		_hud.refresh()
		await _shot("money_%d" % int(amount))


func _cafe() -> void:
	_sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	_sim.town.set_project_open("pella_cafe", true)
	for shot: Array in [["pan_herring", 0.35], ["black_stew", 0.72], ["lantern_supper", 0.9]]:
		_scene.get("_time_of_day").call("set_time", float(shot[1]))
		var recipe: Dictionary = _sim.kitchen.recipes_by_id[shot[0]]
		var species: Array[Dictionary] = []
		for need: Dictionary in recipe["ingredients"]:
			for i in int(need["qty"]):
				species.append(_sim.species_db.get_by_id(str((need["species"] as Array)[0])))
		var dish := {"id": _sim.next_id(), "recipe_id": shot[0], "by": "hand", "tier": "rough", "raw": 60.0, "repeat": 0, "special": false, "pay": 65.0, "day": 1}
		_sim.kitchen.dishes.append(dish)
		_hud.get_modal().show_cooking(dish, species)
		await _frames(30)
		await _shot("cafe_%s_unlit" % shot[0])
		var stove := _hud.get_modal().find_child("CookStove", true, false) as CookStove
		stove.gauge.press()
		while stove.gauge.progress() < 0.5:
			if stove.gauge.heat < stove.gauge.band_center:
				stove.gauge.press()
			else:
				stove.gauge.release()
			await process_frame
		await _shot("cafe_%s_cooking" % shot[0])
		if shot[0] == "black_stew":
			while stove.gauge.heat < 1.05:
				stove.gauge.press()
				await process_frame
			await _frames(25)
			await _shot("cafe_burning")
			stove.step_back()
			await _shot("cafe_hold")
		stove.finish()
		await _frames(60)
		await _shot("cafe_%s_result" % shot[0])
		_hud.get_modal().visible = false
		await _frames(5)


func _tour() -> void:
	var guide := _hud.guide
	_hud.get_modal().visible = false
	guide.start(false)
	await _frames(30)
	(_scene.get("camera_rig") as DioramaCamera).rotate_step(1)
	await _frames(20)
	await _shot("tour_welcome")
	guide.next_step()
	await _frames(20)
	await _shot("tour_catch_spot")
	await _frames(140)
	await _shot("tour_catch")
	_hud.open_panel("fish")
	await _frames(40)
	await _shot("tour_pier")
	_hud.get_modal().visible = false
	_scene.call("enter_view", "fishing", {"mode": "pier"})
	var c := (_scene.get_node("HarborWorld/Fishing3D") as Fishing3D).controller
	while c.state != FishingController.State.READ:
		await process_frame
	await _frames(70)
	await _shot("tour_cast")
	c.release_cast(0.7)
	while c.state != FishingController.State.RETRIEVE:
		await process_frame
	await _frames(40)
	await _shot("tour_reel")
	for kind: String in ["strike", "fight"]:
		var demo := guide.find_child("GuideDemo", true, false) as GuideDemo
		demo.set_process(false)
		demo.kind = kind
		demo._t = float(GuideDemo.STILLS[kind])
		demo.queue_redraw()
		await _shot("tour_demo_" + kind)
	c.finish()
	_scene.call("enter_view", "diorama")
	await _frames(30)
	for step: Array in [["sell", "market"], ["talk", "town"], ["hire", "staff"], ["sail", "trip"], ["day", ""], ["done", ""]]:
		while str(guide.current_step().get("id", "")) != step[0]:
			guide.next_step()
		if step[1] != "":
			_hud.open_panel(str(step[1]))
		await _frames(150)
		await _shot("tour_" + str(step[0]))
		_hud.close_panel()
	guide.skip()
	await _frames(4)
	_hud.show_journal()
	await _frames(60)
	await _shot("tip_journal")
	_hud.close_panel()
	await _frames(10)
	_hud.toggle_sea_chart()
	await _frames(60)
	await _shot("tip_chart")
	_hud.toggle_sea_chart()
	await _frames(10)
	_hud.open_panel("boatshed")
	await _frames(60)
	await _shot("tip_boatshed")

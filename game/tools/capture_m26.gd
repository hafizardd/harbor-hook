extends SceneTree
## Dev-only: photo mode (#110): the bar, the frames, the filters, the hours, low
## camera angles in every harbor and the photo of a catch.
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m26.gd <out_dir> [part]
## part: all (default), harbor, title or catch.

var _out := "user://m26"
var _scene: Node
var _photo: PhotoMode
var _title_only := false


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(shot_name: String) -> void:
	await _frames(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	var part := args[1] if args.size() > 1 else "all"
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.save_dir = "user://capture_m26_saves"
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(6)
	var sim: HarborSim = _scene.get("sim")
	sim.autosave_enabled = false
	var hud := _scene.get_node("HUD/HarborHUD") as HarborHUD
	hud.get_dialogue_box().finish()
	hud.set_speed(0)
	(_scene.get("_time_of_day") as TimeOfDay).set_time(0.36)
	sim.unlocks.open_all()
	sim.debug_set_tier(4)
	_photo = _scene.call("get_photo_mode")
	_photo.folder_override = ProjectSettings.globalize_path(_out)
	await _frames(40)
	_title_only = part == "title"
	if part != "catch":
		await _harbor(sim)
	if part == "all" or part == "catch":
		await _catch("pier")
		await _catch("boat")
	root.get_node("App").call("quit")


func _harbor(sim: HarborSim) -> void:
	hud_menu()
	await _shot("menu")
	(_scene.get_node("HUD/HarborHUD") as HarborHUD).close_harbor_menu()
	_scene.call("open_photo_mode")
	await _shot("open")
	_photo.next_frame()
	_photo.next_filter()
	await _shot("postcard_honey")
	await _photo.take()
	await _shot("note")
	var title := _photo.find_child("PhotoTitle", true, false) as LineEdit
	await _shot("title_idle")
	_photo.edit_title()
	await _shot("title_empty")
	title.text = "Our first cod, first day!"
	title.text_changed.emit(title.text)
	title.caret_column = title.text.length()
	await _shot("title_typing")
	title.select(4, 9)
	await _shot("title_selected")
	title.deselect()
	title.text = "W".repeat(PhotoMode.TITLE_MAX)
	title.text_changed.emit(title.text)
	title.caret_column = title.text.length()
	title.insert_text_at_caret("W")
	await _shot("title_widest")
	title.text = "Our first cod, first day!"
	title.text_changed.emit(title.text)
	await _photo.take()
	print("M26 titled picture ", _photo.last_path)
	if _title_only:
		_photo.close()
		return
	_photo.next_frame()
	_photo.toggle_vignette()
	await _shot("square_vignette")
	_photo.next_frame()
	_photo.toggle_bar()
	await _frames(200)
	for i in 6:
		_photo.next_filter()
		await _shot("filter_%d" % _photo.filter_index)
	_photo.toggle_vignette()
	while _photo.filter_index != 0:
		_photo.next_filter()
	for i in 5:
		_photo.next_time()
		await _shot("hour_%d" % _photo.time_index)
	_photo.next_time()
	_photo.tilt(90.0)
	for i in 4:
		_photo.turn(90.0)
		await _frames(60)
		await _shot("low_%d" % i)
	_photo.zoom(9.0)
	await _frames(60)
	await _shot("low_far")
	_photo.zoom(0.1)
	await _frames(60)
	await _shot("low_near")
	_photo.close()
	for id: String in ["saltbridge", "kestrel_rock"]:
		sim.branches.unlock_branch(id)
		sim.set_view_harbor(id)
		await _frames(30)
		(_scene.get_node("HUD/HarborHUD") as HarborHUD).get_dialogue_box().finish()
		await _frames(3)
		_scene.call("open_photo_mode")
		_photo.toggle_bar()
		_photo.tilt(90.0)
		_photo.zoom(1.6)
		await _frames(200)
		await _shot(id + "_low")
		while _photo.time_index != 5:
			_photo.next_time()
		await _shot(id + "_night")
		_photo.close()
	sim.set_view_harbor(SimHarbor.HOME)


func hud_menu() -> void:
	(_scene.get_node("HUD/HarborHUD") as HarborHUD).open_harbor_menu()


func _catch(mode: String) -> void:
	_scene.call("enter_view", "fishing", {"mode": mode})
	await _frames(20)
	var fishing: Fishing3D = _scene.get("_fishing")
	var c := fishing.controller
	for row: Array in [["cod", 78.0, 4.2], ["halibut", 160.0, 60.0]]:
		if c.db.get_by_id(str(row[0])).is_empty():
			print("M26 no species ", row[0])
			continue
		c.last_entry = {"species_id": row[0], "species_name": c.db.get_by_id(str(row[0]))["name"], "length_cm": row[1], "weight_kg": row[2], "morph": "normal", "grade": "A", "quality": 0.9}
		c._set_state(FishingController.State.RESULT)
		fishing.hud.show_result(c.last_entry)
		await _shot("card_%s_%s" % [mode, row[0]])
		_scene.call("open_photo_mode")
		_photo.next_frame()
		await _frames(20)
		await _shot("catch_%s_%s" % [mode, row[0]])
		_photo.toggle_bar()
		_photo.next_frame()
		_photo.next_frame()
		_photo.turn(-60.0)
		await _frames(200)
		await _shot("catch2_%s_%s" % [mode, row[0]])
		_photo.close()
		await _shot("after_%s_%s" % [mode, row[0]])
	_scene.call("enter_view", "diorama")
	await _frames(60)

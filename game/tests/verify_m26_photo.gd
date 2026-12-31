extends SceneTree
## Photo mode (#110): it changes nothing for good, it opens only when it may,
## and pictures are saved or say why not.

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0
var _scene: Node
var _sim: HarborSim
var _hud: HarborHUD
var _photo: PhotoMode
var _tod: TimeOfDay
var _dir := ""


func _initialize() -> void:
	call_deferred("_run")


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)
		printerr("FAIL: ", what)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = down
		root.push_input(ev)
	await _frames(2)


## A key as a keyboard sends it into a text field: with its letter.
func _type(words: String) -> void:
	for i in words.length():
		var ev := InputEventKey.new()
		ev.unicode = words.unicode_at(i)
		ev.keycode = OS.find_keycode_from_string(words[i].to_upper()) if words[i] != " " else KEY_SPACE
		ev.physical_keycode = ev.keycode
		ev.pressed = true
		root.push_input(ev)
		var up := ev.duplicate() as InputEventKey
		up.pressed = false
		root.push_input(up)
	await _frames(2)


func _click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = at
		ev.global_position = at
		ev.pressed = down
		root.push_input(ev)
	await _frames(2)


func _picture(size: Vector2i = Vector2i(1280, 720)) -> Image:
	return Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	_dir = ProjectSettings.globalize_path("user://verify_m26_photos")
	_wipe()
	SaveGame.save_dir = "user://verify_m26_saves"
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(6)
	_sim = _scene.get("sim")
	_sim.autosave_enabled = false
	_hud = _scene.get_node("HUD/HarborHUD") as HarborHUD
	_hud.get_dialogue_box().finish()
	_tod = _scene.get("_time_of_day")
	_photo = _scene.call("get_photo_mode")
	_photo.folder_override = _dir
	await _frames(4)
	await _test_nothing_changes()
	await _test_paused_stays_paused()
	await _test_gates()
	await _test_camera()
	await _test_looks()
	await _test_title()
	_test_files()
	await _test_sizes()
	await _test_branches()
	await _test_catch()
	await _test_leaving_open()
	_wipe()
	print("verify_m26_photo: %d checks, %d failures" % [_checks, _failures.size()])
	root.get_node("App").call("quit", 1 if not _failures.is_empty() else 0)


func _wipe() -> void:
	if DirAccess.dir_exists_absolute(_dir):
		for f in DirAccess.get_files_at(_dir):
			DirAccess.remove_absolute(_dir.path_join(f))
		DirAccess.remove_absolute(_dir)


func _visible_labels() -> int:
	var n := 0
	for l in get_nodes_in_group(HarborArt.WORLD_LABELS):
		if (l as Node3D).visible:
			n += 1
	return n


func _test_nothing_changes() -> void:
	_hud.set_speed(1)
	await _frames(3)
	HarborArt.popup(_scene.get("harbor_world") as Node3D, Vector3.UP, "Squawk!", Color.WHITE)
	var labels := _visible_labels()
	_assert(labels > 0, "a popup is on screen before the photo")
	var date := _sim.calendar.total_days
	var night: bool = _scene.get("_is_night")
	var old_cam := root.get_camera_3d()
	await _key(KEY_K)
	_assert(_photo.is_open(), "K opens photo mode")
	var hour := _tod.time
	var clock := _sim.calendar.clock
	var at := old_cam.global_transform
	_assert(paused, "the world stops")
	_assert(root.get_camera_3d() == _photo.get_camera(), "it films with its own camera")
	_assert(_photo.get_camera().global_transform.is_equal_approx(at), "and starts from the view you had")
	_assert(not (_scene.get_node("HUD") as CanvasLayer).visible, "the HUD hides")
	_assert(not (_scene.get_node("GuideLayer") as CanvasLayer).visible, "the guide hides")
	_assert(_visible_labels() == 0, "floating labels hide")
	for i in 5:
		await _key(KEY_T)
	_assert(_tod.is_night(), "the last hour is night")
	_assert(bool(_scene.get("_is_night")) == night, "the borrowed night stays out of the game")
	_photo.turn(50.0)
	_photo.pan(Vector2(0.4, 0.2))
	await _frames(10)
	await _key(KEY_SPACE)
	_assert(_photo.is_open(), "Space takes a picture, it does not resume the harbor")
	await _frames(4)
	await _key(KEY_ESCAPE)
	_assert(not _photo.is_open() and not _photo.visible, "Esc leaves")
	_assert(not paused, "the world goes on")
	_assert(absf(_tod.time - hour) < 0.002, "the hour is back")
	_assert(absf(_sim.calendar.clock - clock) < 0.002 and _sim.calendar.total_days == date, "the date never moved")
	_assert(root.get_camera_3d() == old_cam and old_cam.global_transform.is_equal_approx(at), "the camera is back")
	_assert((_scene.get_node("HUD") as CanvasLayer).visible and _hud.visible, "the HUD is back")
	_assert(_visible_labels() == labels, "the labels are back")
	_assert(_hud.is_clock_running(), "the speed is as it was")
	_assert(not _hud.is_modal_open(), "Esc did not open the harbor menu too")
	_assert(not FileAccess.file_exists(SaveGame.slot_path("autosave")), "no autosave was written")


func _test_paused_stays_paused() -> void:
	_hud.set_speed(0)
	await _frames(2)
	await _key(KEY_K)
	await _key(KEY_K)
	_assert(not _photo.is_open() and _hud.is_clock_stopped(), "a paused harbor is still paused after K, K")
	paused = true
	_photo.open(_scene.call("_harbor_shot"), _tod)
	_photo.close()
	_assert(paused, "a tree that was paused stays paused")
	paused = false


func _test_gates() -> void:
	_hud.open_harbor_menu()
	await _frames(2)
	await _key(KEY_K)
	_assert(not _photo.is_open(), "K does nothing behind the menu")
	var b := _hud.find_child("MenuPhoto", true, false) as Button
	_assert(b != null, "the menu has a photo button")
	b.pressed.emit()
	await _frames(2)
	_assert(_photo.is_open() and not _hud.is_modal_open(), "it closes the menu and opens photo mode")
	_photo.close()
	_sim.story.begin_new_game(true)
	await _frames(3)
	if _hud.is_story_playing():
		await _key(KEY_K)
		_assert(not _photo.is_open(), "not during a dialogue or a cutscene")
	else:
		_assert(false, "the prologue plays")
	_hud.get_cutscene_player().skip()
	await _frames(3)
	_hud.get_dialogue_box().finish()
	await _frames(3)


func _test_camera() -> void:
	_scene.call("open_photo_mode")
	_assert(_photo.is_open(), "it opens again after the prologue")
	var rig := _scene.get_node("DioramaCamera") as DioramaCamera
	for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_photo.pan(dir * 100.0)
		var focus: Vector3 = _photo.get("_focus")
		_assert(rig.get_pan_bounds().grow(0.01).has_point(Vector2(focus.x, focus.z)), "the focus stays inside the harbor going %s" % dir)
	for tilt_by: float in [400.0, -400.0]:
		for zoom_by: float in [0.01, 100.0]:
			_photo.tilt(tilt_by)
			_photo.zoom(zoom_by)
			for i in 6:
				_photo.turn(60.0)
				_photo.call("_snap")
				var eye := _photo.get_camera().global_position
				_assert(eye.y >= 1.99 and eye.is_finite(), "the camera stays above the ground")
				_assert(-_photo.get_camera().global_basis.z.y < 0.0 or _photo.get_camera().global_basis.z.y > 0.1, "and always looks down a little")
	_photo.close()


func _test_looks() -> void:
	_scene.call("open_photo_mode")
	var filter := _photo.find_child("Filter", true, false) as Control
	_assert(not filter.visible, "no filter pass for the natural look")
	for i in PhotoMode.FILTERS.size():
		_assert(filter.visible == (_photo.filter_index > 0), "the pass runs only for a filter")
		await _key(KEY_C)
	_assert(_photo.filter_index == 0, "filters go round")
	await _key(KEY_V)
	_assert(_photo.vignette and filter.visible, "V darkens the corners")
	await _key(KEY_B)
	_assert(PhotoMode.FRAMES[_photo.frame_index] == "Postcard", "B picks a frame")
	await _key(KEY_L)
	_assert(not _photo.logo, "L takes the logo off")
	var bar := _photo.find_child("Controls", true, false) as Control
	await _key(KEY_TAB)
	_assert(not bar.visible and _photo.note_text() != "", "Tab hides the bar and says how to get it back")
	await _key(KEY_TAB)
	_assert(bar.visible, "Tab brings it back")
	for id: String in ["PhotoTime", "PhotoFilter", "PhotoVignette", "PhotoFrame", "PhotoLogo", "PhotoHide", "PhotoClose", "PhotoSave"]:
		_assert(_photo.find_child(id, true, false) is Button, "%s has a button for the mouse" % id)
	_photo.close()
	_scene.call("open_photo_mode")
	_assert(_photo.frame_index == 0 and not _photo.vignette and _photo.logo, "every visit starts plain")
	_photo.close()


func _test_title() -> void:
	_scene.call("open_photo_mode")
	await _frames(2)
	var field := _photo.find_child("PhotoTitle", true, false) as LineEdit
	var tip := _photo.find_child("TitleTip", true, false).get_child(0) as Label
	var fallback := "Greetings from %s" % _photo.get("_place")
	await _key(KEY_N)
	_assert(not field.is_visible_in_tree() and not _photo.is_typing(), "no title field without the postcard")
	await _key(KEY_B)
	_assert(field.is_visible_in_tree() and not _photo.is_typing(), "the postcard takes a title and leaves the keys alone")
	_assert(Rect2(0, 720 * 0.87, 1280, 720 * 0.13).encloses(field.get_global_rect()), "the title is written on the card itself")
	_assert(_photo.postcard_title() == fallback, "the title is the default until one is typed")
	await _key(KEY_N)
	_assert(_photo.is_typing() and field.text == "", "N starts typing and is not typed itself")
	var shots := [0]
	var count := func() -> void: shots[0] += 1
	_photo.shutter.connect(count)
	var before := [_photo.time_index, _photo.filter_index, _photo.frame_index, _photo.vignette, _photo.logo, _photo.get("_focus"), _photo.get("_yaw"), _photo.get("_pitch"), _photo.get("_height")]
	Input.action_press("ui_left") # held keys must not steer either
	await _type("wasd qerf tcbvlhkn")
	Input.action_release("ui_left")
	_assert(field.text == "wasd qerf tcbvlhkn", "shortcut letters and Space are typed")
	_assert(_photo.is_open() and _photo.is_typing() and shots[0] == 0, "and neither close photo mode nor take a picture")
	_assert(before == [_photo.time_index, _photo.filter_index, _photo.frame_index, _photo.vignette, _photo.logo, _photo.get("_focus"), _photo.get("_yaw"), _photo.get("_pitch"), _photo.get("_height")], "and change no option and no camera")
	_assert((_photo.find_child("Controls", true, false) as Control).visible, "and don't hide the bar")
	_assert(_photo.postcard_title() == "wasd qerf tcbvlhkn", "the card shows the typed title")
	for done: Key in [KEY_ENTER, KEY_ESCAPE, KEY_TAB]:
		_photo.edit_title()
		await _key(done)
		_assert(_photo.is_open() and not _photo.is_typing() and shots[0] == 0, "%s only ends the typing" % OS.get_keycode_string(done))
	await _click(field.get_global_rect().get_center())
	_assert(_photo.is_typing(), "a click starts typing too")
	await _click(Vector2(640, 500))
	_assert(not _photo.is_typing(), "a click on the picture ends it")
	await _key(KEY_V)
	_assert(_photo.vignette, "then the shortcuts work again")
	# Never into the logo, never off the card, and the default stays full size.
	for area: Vector2 in [Vector2(1024, 768), Vector2(1280, 720), Vector2(2560, 1080)]:
		for with_logo: bool in [true, false]:
			_photo.logo = with_logo
			field.text = ""
			_assert(is_equal_approx(_photo.title_size(area), 5.2 * area.y / 100.0), "the default title keeps its size at %s" % area)
			field.text = "W".repeat(PhotoMode.TITLE_MAX)
			var wide := PhotoMode.HEADING_FONT.get_string_size(field.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(_photo.title_size(area))).x
			_assert(wide <= _photo.title_room(area) + 1.0, "the widest title fits at %s" % area)
	_photo.logo = true
	field.text = ""
	_photo.edit_title()
	await _type("x".repeat(PhotoMode.TITLE_MAX + 8))
	_assert(field.text.length() == PhotoMode.TITLE_MAX, "the field stops at %d letters" % PhotoMode.TITLE_MAX)
	_assert(field.get_scroll_offset() == 0.0, "all of a long title stays in sight")
	_assert(tip.text.contains("at most") and tip.text.contains(str(PhotoMode.TITLE_MAX)), "and the tip says why it stops")
	field.clear()
	await _type("Cod \u6d77day")
	_assert(field.text == "Cod day" and field.caret_column == 7, "a character the font lacks is left out")
	await _type("\u6d77")
	_assert(tip.text.contains("can't print"), "and the tip says so")
	await _type("s")
	_assert(field.text == "Cod days" and tip.text.begins_with("8 "), "the next letter counts on")
	_assert(PhotoMode.printable("a\nb\tc") == "a b c", "a pasted line break is a space")
	field.text = "  Two boats  "
	await _key(KEY_ENTER)
	_assert(field.text == "Two boats", "spaces at the ends go when the typing ends")
	field.text = "   "
	_assert(_photo.postcard_title() == fallback, "only spaces count as empty")
	field.text = "Fish"
	await _key(KEY_ENTER)
	await _photo.take()
	_assert(_photo.postcard_title() == "Fish", "the picture keeps the title")
	await _key(KEY_TAB)
	_assert(not field.is_visible_in_tree(), "a hidden bar shows the card as it will be")
	await _key(KEY_TAB)
	_photo.next_frame()
	_assert(not field.is_visible_in_tree(), "another frame hides the field")
	_photo.shutter.disconnect(count)
	_photo.close()
	_scene.call("open_photo_mode")
	_photo.next_frame()
	_assert(_photo.postcard_title() == fallback, "every visit starts with the default title")
	_photo.close()


func _test_files() -> void:
	var a := _photo.store(_picture())
	var b := _photo.store(_picture())
	var c := _photo.store(_picture())
	_assert(bool(a["ok"]) and bool(b["ok"]) and bool(c["ok"]), "a missing folder is made")
	_assert(a["path"] != b["path"] and b["path"] != c["path"] and a["path"] != c["path"], "pictures of one second get their own names")
	_assert(FileAccess.file_exists(str(a["path"])) and FileAccess.file_exists(str(c["path"])), "and are all there")
	while PhotoMode.FRAMES[_photo.frame_index] != "Square":
		_photo.next_frame()
	var square := _photo.store(_picture())
	var saved := Image.load_from_file(str(square["path"]))
	_assert(saved.get_size() == Vector2i(720, 720), "a square is cut out of the middle")
	_photo.next_frame()
	# A file where the folder should be: nothing can be written there.
	var blocker := _dir.path_join("blocker")
	FileAccess.open(blocker, FileAccess.WRITE).store_string("x")
	_photo.folder_override = blocker
	var bad := _photo.store(_picture())
	_assert(not bool(bad["ok"]) and str(bad["text"]).contains(blocker), "a folder that can't be written says so")
	_assert(not bool(_photo.store(null)["ok"]), "no picture is no crash")
	_photo.folder_override = _dir


func _test_sizes() -> void:
	for size: Vector2i in [Vector2i(1024, 768), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
		root.size = size
		await _frames(3)
		_scene.call("open_photo_mode")
		_photo.next_frame()
		await _frames(3)
		var view := root.get_visible_rect()
		for id: String in ["Controls", "PhotoSave", "PhotoTime", "PhotoTitle"]:
			var c := _photo.find_child(id, true, false) as Control
			_assert(view.encloses(c.get_global_rect()), "%s fits at %s" % [id, size])
		_photo.close()
	root.size = Vector2i(1280, 720)
	await _frames(2)


func _test_branches() -> void:
	for id: String in ["saltbridge", "kestrel_rock"]:
		_sim.branches.unlock_branch(id)
		_sim.set_view_harbor(id)
		await _frames(4)
		_hud.get_dialogue_box().finish()
		await _frames(2)
		_scene.call("open_photo_mode")
		_assert(_photo.is_open(), "photo mode works in %s" % id)
		for i in 5:
			_photo.next_time()
		_photo.close()
		_assert(not _photo.is_open() and not paused, "and leaves it again")
	_sim.set_view_harbor(SimHarbor.HOME)
	await _frames(4)


func _test_catch() -> void:
	_sim.unlocks.open_all()
	var hands := FishingView.CATCH_IN_HANDS
	_assert(FishingView._catch_offset(Vector3(0.6, 0.2, 0.1), false).is_equal_approx(hands + Vector3(0.0, 0.0, 0.05)), "a small fish lies against the fingertips")
	for flat: bool in [false, true]:
		var tall := FishingView.CATCH_MAX_TALL
		var big := FishingView._catch_offset(Vector3(1.0, 0.1, tall) if flat else Vector3(1.0, tall, 0.1), flat)
		_assert(big.y - tall * 0.5 > 0.2, "a big fish does not hang down to the feet")
		_assert(big.y + tall * 0.5 <= FishingView.CATCH_TOP + 0.001, "a big fish leaves the face free")
	for mode: String in ["pier", "boat"]:
		_scene.call("enter_view", "fishing", {"mode": mode})
		await _frames(6)
		var fishing: Fishing3D = _scene.get("_fishing")
		var c := fishing.controller
		await _key(KEY_K)
		_assert(not _photo.is_open(), "K does nothing while reading the water")
		c.last_entry = {"species_id": "halibut", "species_name": "Halibut", "length_cm": 120.0, "weight_kg": 21.5, "morph": "normal", "grade": "A"}
		c._set_state(FishingController.State.RESULT)
		fishing.hud.show_result(c.last_entry)
		await _frames(2)
		var angler := fishing.view.angler
		var stood := angler.transform
		await _key(KEY_K)
		_assert(_photo.is_open(), "K on the catch card opens photo mode (%s)" % mode)
		var since := c.state_time
		var fish := fishing.view.find_child("FishModel", true, false) as MeshInstance3D
		if fish == null:
			fish = fishing.view.get("_fish_model")
		_assert(fish.visible and fish.global_position.distance_to(angler.global_position) < 1.2, "the fish is in the angler's hands")
		_assert(not fishing.view.rod_pivot.visible, "the rod is put away")
		_assert(not fishing.hud_layer.visible, "the catch card hides")
		for by: float in [300.0, -600.0]:
			_photo.turn(by)
			_photo.call("_snap")
			var to_cam := (_photo.get_camera().global_position - angler.global_position).normalized()
			_assert(to_cam.dot(angler.global_basis.z) > 0.2, "the camera stays in front of the angler")
		await _frames(20)
		_assert(c.state == FishingController.State.RESULT and is_equal_approx(c.state_time, since), "the card waits")
		_photo.close()
		_assert(angler.transform.is_equal_approx(stood), "the angler turns back (%s)" % mode)
		_assert(fishing.view.rod_pivot.visible and fishing.hud_layer.visible, "rod and card are back")
		_assert(root.get_camera_3d() == fishing.view.camera, "the fishing camera is back")
		var b := fishing.hud.find_child("PhotoButton", true, false) as Button
		b.pressed.emit()
		_assert(_photo.is_open(), "the card's button does the same")
		_photo.close()
		_scene.call("enter_view", "diorama")
		await _frames(60)
	# Fishing started while on foot must hide the walker so catch photo mode doesn't show two owners.
	var walk: HarborWalk = _scene.call("get_walk")
	var was_on_foot: bool = walk.is_on_foot()
	var old_spot: Vector2 = walk.walker.spot()
	var harbor_angler: Node3D = _scene.get("_angler_root")
	walk.set_on_foot(true, true)
	walk.walker.place(Vector2(4.2, 6.6))
	await _frames(2)
	_assert(walk.walker.visible, "the walker shows on the finger pier before fishing")
	_scene.call("enter_view", "fishing", {"mode": "pier"})
	await _frames(6)
	_assert(not walk.walker.visible, "the walker hides while fishing from the pier")
	_assert(not harbor_angler.visible, "the posed harbor angler hides while fishing from the pier")
	var fishing_on_foot: Fishing3D = _scene.get("_fishing")
	fishing_on_foot.controller.last_entry = {"species_id": "mackerel", "species_name": "Mackerel", "length_cm": 34.0, "weight_kg": 0.6, "morph": "normal", "grade": "A"}
	fishing_on_foot.controller._set_state(FishingController.State.RESULT)
	fishing_on_foot.hud.show_result(fishing_on_foot.controller.last_entry)
	await _frames(2)
	await _key(KEY_K)
	_assert(_photo.is_open(), "K opens catch photo mode when fishing started on foot")
	_assert(not walk.walker.visible and not harbor_angler.visible and fishing_on_foot.view.angler.visible, "only the posing angler appears in the catch photo")
	_photo.close()
	_scene.call("enter_view", "diorama")
	await _frames(6)
	_assert(walk.walker.visible and not harbor_angler.visible, "the walker comes back when returning from fishing on foot")
	walk.walker.place(old_spot)
	walk.set_on_foot(was_on_foot, true)


func _test_leaving_open() -> void:
	_scene.call("open_photo_mode")
	_assert(_photo.is_open() and paused, "open before the scene goes")
	_scene.queue_free()
	await _frames(3)
	_assert(not paused, "leaving the scene lets the tree run again")

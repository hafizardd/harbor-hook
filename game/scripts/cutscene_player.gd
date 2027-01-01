class_name CutscenePlayer
extends Control
## Short skippable in-engine diorama cutscene runner (M13 #73):
## - Smooth camera keyframe rail over the real 3D harbor
## - Top & bottom letterbox bars
## - The cast walks on stage and the camera cuts to who speaks (CutsceneStage, #304)
## - Paired with DialogueBox
## - Skip button + "Never show again" toggle saved via Settings autoload.

signal cutscene_started(cutscene_id: String)
signal cutscene_finished(cutscene_id: String)
signal sound_wanted(sfx: String)

var sim: HarborSim
var hud: HarborHUD
var camera_rig: DioramaCamera
var dialogue_box: DialogueBox
var time_of_day: TimeOfDay
var owner_model_provider: Callable
var stage: CutsceneStage

const TOD_PRESETS := {
	"dawn": 0.015,
	"morning": 0.13,
	"day": 0.28,
	"golden": 0.62,
	"dusk": 0.725,
	"night": 0.86,
}

var _saved_tod: float = -1.0
var _saved_tod_running: bool = true

var _top_bar: ColorRect
var _bot_bar: ColorRect
var _chrome: HBoxContainer
var _title_lbl: Label
var _never_check: CheckBox
var _skip_btn: Button

var _playing: bool = false
var _skipping: bool = false
var _current_id: String = ""
var _current_data: Dictionary = {}
var _keyframes: Array = []
var _kf_index: int = 0
var _kf_elapsed: float = 0.0
var _cam_done: bool = false
var _dlg_done: bool = false
var _saved_fov: float = 30.0
var _saved_xform: Transform3D
var _letterbox_tween: Tween
var _shot: Dictionary = {} # where the camera is since the last cut
var _shot_t: float = 0.0
var _speaker: String = ""
var _talk: bool = false # a story talk without a scene of its own


func setup(p_hud: HarborHUD, p_sim: HarborSim, p_camera_rig: DioramaCamera, p_dialogue_box: DialogueBox) -> void:
	hud = p_hud
	sim = p_sim
	camera_rig = p_camera_rig
	dialogue_box = p_dialogue_box
	name = "CutscenePlayer"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	if dialogue_box != null:
		dialogue_box.dialogue_finished.connect(_on_dialogue_finished)
		dialogue_box.line_shown.connect(_on_line_shown)


func _build_ui() -> void:
	_top_bar = ColorRect.new()
	_top_bar.name = "LetterboxTop"
	_top_bar.color = Color(0.05, 0.09, 0.12, 0.96)
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_bottom = 0.0
	add_child(_top_bar)

	_bot_bar = ColorRect.new()
	_bot_bar.name = "LetterboxBottom"
	_bot_bar.color = Color(0.05, 0.09, 0.12, 0.96)
	_bot_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bot_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bot_bar.offset_top = 0.0
	add_child(_bot_bar)

	_chrome = HBoxContainer.new()
	_chrome.name = "CutsceneControls"
	_chrome.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_chrome.offset_left = 18.0
	_chrome.offset_right = -18.0
	_chrome.offset_top = 10.0
	_chrome.offset_bottom = 44.0
	_chrome.add_theme_constant_override("separation", 12)
	add_child(_chrome)

	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_color_override("font_color", Color(0.99, 0.96, 0.90))
	_title_lbl.add_theme_font_size_override("font_size", 14)
	_chrome.add_child(_title_lbl)

	_never_check = CheckBox.new()
	_never_check.name = "CutsceneNeverShowCheck"
	_never_check.text = "Never show again"
	# A paper plate, so the box shows on the dark bar.
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.965, 0.925, 0.845)
	plate.set_corner_radius_all(10)
	plate.content_margin_left = 8.0
	plate.content_margin_right = 10.0
	for st: String in ["normal", "hover", "pressed", "hover_pressed"]:
		_never_check.add_theme_stylebox_override(st, plate)
	for col_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		_never_check.add_theme_color_override(col_name, HudIcons.INK)
	_never_check.add_theme_font_size_override("font_size", 12)
	_chrome.add_child(_never_check)

	_skip_btn = Button.new()
	_skip_btn.name = "CutsceneSkipButton"
	_skip_btn.text = "Skip Scene"
	_skip_btn.custom_minimum_size = Vector2(96, 28)
	_skip_btn.pressed.connect(skip)
	_chrome.add_child(_skip_btn)


func is_playing() -> bool:
	return _playing


func play_cutscene(cutscene_id: String, force: bool = false) -> bool:
	if sim == null or sim.story == null:
		return false
	var settings := get_node_or_null("/root/Settings")
	if not force and settings != null and settings.has_method("is_cutscene_suppressed"):
		if bool(settings.call("is_cutscene_suppressed", cutscene_id)):
			# Still run effects/quests via dialogue start if needed, or advance directly.
			return false
	return _play(cutscene_id, sim.story.get_cutscene(cutscene_id))


## A story talk that has no scene of its own: `scene` says who meets where (cast,
## view). False when there is nobody to show.
func play_talk(dialogue_id: String, scene: Dictionary) -> bool:
	if stage == null or scene.is_empty() or _playing:
		return false
	return _play("", scene.merged({"title": str(sim.story.get_dialogue(dialogue_id).get("title", "")), "dialogue_id": dialogue_id, "letterbox": false}))


func _play(cutscene_id: String, data: Dictionary) -> bool:
	if data.is_empty():
		return false
	_talk = cutscene_id == ""
	_current_id = cutscene_id
	_current_data = data
	_keyframes = (data.get("keyframes", []) as Array).duplicate(true)
	_kf_index = 0
	_kf_elapsed = 0.0
	_cam_done = _keyframes.is_empty()
	_dlg_done = true
	_playing = true
	visible = true
	_title_lbl.text = str(data.get("title", cutscene_id))
	_chrome.visible = not _talk
	_shot = {}
	_speaker = ""
	_never_check.button_pressed = false
	if hud != null:
		hud.set_cutscene_chrome_hidden(true)

	if camera_rig != null and camera_rig.camera != null:
		_saved_xform = camera_rig.camera.global_transform
		_saved_fov = camera_rig.camera.fov
		camera_rig.set_process(false)
		if _is_still() and not _keyframes.is_empty():
			_keyframes = [_keyframes.back()]
		if not _keyframes.is_empty():
			_apply_keyframe(_keyframes[0] as Dictionary)

	if stage != null and not (data.get("cast", []) as Array).is_empty():
		stage.open(data, _is_still())
	else:
		_trigger_actor_animations(data.get("actors", []) as Array)

	var tod_name := str(data.get("time_of_day", ""))
	if tod_name != "" and time_of_day != null and TOD_PRESETS.has(tod_name):
		if _saved_tod < 0.0:
			_saved_tod = time_of_day.time
			_saved_tod_running = time_of_day.running
		time_of_day.running = false
		time_of_day.set_time(float(TOD_PRESETS[tod_name]))

	if bool(data.get("letterbox", true)):
		_tween_letterbox(56.0)

	var did := str(data.get("dialogue_id", ""))
	if did != "" and dialogue_box != null and dialogue_box.start_dialogue(did):
		_dlg_done = false

	cutscene_started.emit(cutscene_id)
	return true


func _trigger_actor_animations(actors: Array) -> void:
	for raw: Variant in actors:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var spec: Dictionary = raw as Dictionary
		var node_name := str(spec.get("node", ""))
		var anim_name := str(spec.get("anim", "idle"))
		if node_name == "owner" and owner_model_provider.is_valid():
			var model: Variant = owner_model_provider.call()
			if model is Node3D:
				var ca := (model as Node3D).get_node_or_null("CharacterAnimator") as CharacterAnimator
				if ca != null:
					ca.set_state(anim_name)
				else:
					HarborArt.play_anim(model as Node, anim_name, 0.25)


func _is_still() -> bool:
	var settings := get_node_or_null("/root/Settings")
	return settings != null and settings.has_method("is_reduce_motion") and bool(settings.call("is_reduce_motion"))


## Who is seen while a line is up: its speaker, or the player reading and thinking.
static func seen_in(line: Dictionary) -> String:
	if str(line.get("kind", "speech")) != "speech":
		return "owner"
	return str(line.get("npc_id", ""))


func _on_line_shown(index: int, line: Dictionary) -> void:
	if not _playing or stage == null or not stage.is_open():
		return
	_speaker = seen_in(line)
	stage.voice = dialogue_box.is_voicing
	stage.on_line(index, _speaker, str(line.get("emote", "")), Mood.of_line(line), str(line.get("kind", "speech")) == "speech")
	for cue: Dictionary in _current_data.get("sounds", []) as Array:
		if int(cue.get("line", 0)) == index:
			sound_wanted.emit(str(cue["sfx"]))
	if index > 0 or _cam_done:
		_cam_done = true
		_cut(index)


## Cuts to the shot the scene names for a line, or close on who speaks.
func _cut(index: int) -> void:
	var shots: Dictionary = _current_data.get("shots", {}) as Dictionary
	var next: Dictionary = shots.get(str(index), {}) as Dictionary
	var who := str(next.get("who", _speaker))
	if next.has("pos") and stage.has_actor(who) and not stage.can_see(who, _arr_to_vec3(next["pos"])):
		next = {} # a house went up in front of the shot
	if not next.has("pos"): # a shot may name somebody else to look at
		if not stage.has_actor(who):
			return
		stage.arrive(who)
		var view: Dictionary = (_current_data.get("view", {}) as Dictionary).duplicate()
		view.merge(next, true)
		next = stage.close_shot(who, view)
	_shot = next
	stage.look_from(_arr_to_vec3(_shot["pos"]))
	_shot_t = 0.0
	_apply_keyframe(_shot)


## A close shot creeps nearer, so it never looks like a photo.
func _hold_shot(delta: float) -> void:
	if _shot.is_empty() or _is_still():
		return
	_shot_t += delta
	var near := _shot.duplicate()
	near["pos"] = _arr_to_vec3(_shot["pos"]).lerp(_arr_to_vec3(_shot["look_at"]), 0.09 * (1.0 - exp(-_shot_t * 0.22)))
	_apply_keyframe(near)


func _process(delta: float) -> void:
	if not _playing:
		return
	if stage != null:
		stage.step(delta)
	if _cam_done:
		_hold_shot(delta)
		return
	if _keyframes.size() <= 1:
		_end_rail()
		return
	var next_kf := _keyframes[_kf_index + 1] as Dictionary
	var prev_kf := _keyframes[_kf_index] as Dictionary
	var dur := maxf(0.1, float(next_kf.get("duration", 2.0)))
	_kf_elapsed += delta
	var t := clampf(_kf_elapsed / dur, 0.0, 1.0)
	var ease_t := t * t * (3.0 - 2.0 * t)
	_lerp_keyframes(prev_kf, next_kf, ease_t)
	if t >= 1.0:
		_kf_index += 1
		_kf_elapsed = 0.0
		if _kf_index >= _keyframes.size() - 1:
			_end_rail()


## The opening move is over: now to who is speaking.
func _end_rail() -> void:
	_cam_done = true
	if stage != null and stage.is_open() and _shot.is_empty() and not _dlg_done:
		_cut(0)


func _apply_keyframe(kf: Dictionary) -> void:
	if camera_rig == null or camera_rig.camera == null:
		return
	var pos := _arr_to_vec3(kf.get("pos", [15.0, 9.0, 16.0]))
	var look := _arr_to_vec3(kf.get("look_at", [0.0, 1.0, 0.0]))
	camera_rig.camera.fov = float(kf.get("fov", 30.0))
	camera_rig.camera.global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(look, Vector3.UP)


func _lerp_keyframes(a: Dictionary, b: Dictionary, t: float) -> void:
	if camera_rig == null or camera_rig.camera == null:
		return
	var pos := _arr_to_vec3(a.get("pos", [15.0, 9.0, 16.0])).lerp(_arr_to_vec3(b.get("pos", [15.0, 9.0, 16.0])), t)
	var look := _arr_to_vec3(a.get("look_at", [0.0, 1.0, 0.0])).lerp(_arr_to_vec3(b.get("look_at", [0.0, 1.0, 0.0])), t)
	camera_rig.camera.fov = lerpf(float(a.get("fov", 30.0)), float(b.get("fov", 30.0)), t)
	camera_rig.camera.global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(look, Vector3.UP)


func _arr_to_vec3(raw: Variant) -> Vector3:
	if raw is Vector3:
		return raw
	if raw is Array and (raw as Array).size() >= 3:
		var arr := raw as Array
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3.ZERO


func _tween_letterbox(height_px: float) -> void:
	if _letterbox_tween != null and _letterbox_tween.is_valid():
		_letterbox_tween.kill()
	_letterbox_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_letterbox_tween.tween_property(_top_bar, "offset_bottom", height_px, 0.28)
	_letterbox_tween.tween_property(_bot_bar, "offset_top", -height_px, 0.28)


func _on_dialogue_finished(_dialogue_id: String) -> void:
	if not _playing:
		return
	_dlg_done = true
	finish()


## Ends the scene, what it says, and every scene that would follow by itself.
func skip() -> void:
	if not _playing:
		return
	_skipping = true
	var this_one := _current_id
	var over := dialogue_box == null or dialogue_box.skip_dialogue() # false: it stopped at a decision
	if over and _current_id == this_one:
		finish()
	_skipping = false


func finish() -> void:
	if not _playing:
		return
	var done_id := _current_id
	var next_cs := str(_current_data.get("next_cutscene", ""))
	var goes_on := next_cs != "" and not _skipping and not _never_check.button_pressed
	if _never_check != null and _never_check.button_pressed:
		var settings := get_node_or_null("/root/Settings")
		if settings != null and settings.has_method("suppress_cutscene"):
			settings.call("suppress_cutscene", done_id, true)
	if sim != null and sim.story != null and done_id != "":
		sim.story.mark_cutscene_seen(done_id)
	_playing = false
	if stage != null:
		stage.clear()
	_tween_letterbox(0.0)
	if camera_rig != null and camera_rig.camera != null:
		camera_rig.camera.fov = _saved_fov
		camera_rig.camera.global_transform = _saved_xform
		camera_rig.set_process(true)
	visible = false
	if time_of_day != null and _saved_tod >= 0.0 and not goes_on:
		time_of_day.set_time(_saved_tod)
		time_of_day.running = _saved_tod_running
		_saved_tod = -1.0
	if hud != null:
		hud.set_cutscene_chrome_hidden(false)
	cutscene_finished.emit(done_id)
	if next_cs != "" and not (goes_on and play_cutscene(next_cs)):
		_pass_over(next_cs)


## A scene the player does not see still happened: it counts as seen and gives
## what it gives. One with a decision in it plays after all.
func _pass_over(cutscene_id: String) -> void:
	while cutscene_id != "":
		var data := sim.story.get_cutscene(cutscene_id)
		var talk := str(data.get("dialogue_id", ""))
		if talk != "" and dialogue_box != null and not dialogue_box.skip_unopened(talk):
			play_cutscene(cutscene_id, true)
			return
		sim.story.mark_cutscene_seen(cutscene_id)
		cutscene_finished.emit(cutscene_id)
		cutscene_id = str(data.get("next_cutscene", ""))

class_name DialogueBox
extends Control
## Lightweight branching dialogue overlay (M13 #68):
## Portrait, speaker nameplate, typewriter reveal, branching choices,
## effects runner (via SimStory.apply_effects), Skip, and scrollable History log.
##
## A line has a "kind", so the player sees at once who is really there:
## - speech (the default): somebody in front of you. Parchment card and face.
## - letter, logbook: words on paper. Ruled page, no face, a pen that scratches.
## - thought, memory: inside your head. Dark card, slanted text, a soft voice.

signal dialogue_finished(dialogue_id: String)
signal line_shown(index: int, line: Dictionary)
## One tick of the typewriter: "speech", "page" or "thought", and how high.
signal voice(sound: String, pitch: float)

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const BODY_FONT := preload("res://ui/fonts/Nunito-600.ttf")
const CHARS_PER_SEC := 46.0
## The typewriter breathes at the end of a sentence, and a little at a comma.
const PAUSES := {".": 0.24, "!": 0.24, "?": 0.24, ",": 0.08, ";": 0.1, ":": 0.1}
const LETTERS_PER_TICK := 3
const PAPER_KINDS: Array[String] = ["letter", "logbook"]
const HEAD_KINDS: Array[String] = ["thought", "memory"]
## What stands beside the name when nobody is there to say it.
const KIND_CAPTIONS := {"letter": "A letter", "logbook": "From her logbook", "thought": "To yourself", "memory": "You remember"}
const KIND_ICONS := {"letter": "contract", "logbook": "book"}
const VOICES := {
	"pella": 1.26, "juno_park": 1.18, "mara_quinn": 1.12, "noor_haddad": 1.06, "mayor_moen": 0.98,
	"calder_voss": 0.84, "gunnar": 0.78, "captain_hal": 0.72, "old_ebbe": 0.68,
}
const NIGHT := Color(0.075, 0.130, 0.165, 0.96)
const RULE := Color(0.36, 0.52, 0.62, 0.30)

var sim: HarborSim
var hud: HarborHUD

var _panel: PanelContainer
var _face_frame: PanelContainer
var _portrait: TextureRect
var _live: TalkPortrait # the speaker in the flesh, in the round frame
var _slanted: FontVariation
var _kind: String = "speech"
var _pitch: float = 1.0
var _hold: float = 0.0
var _ticked_at: int = 0
var _speaker_lbl: Label
var _title_lbl: Label
var _text_lbl: Label
var _choices_box: VBoxContainer
var _next_btn: Button
var _skip_btn: Button
var _history_btn: Button
var _history_panel: PanelContainer
var _history_list: VBoxContainer

var _current_id: String = ""
var _title: String = ""
var _lines: Array = []
var _line_idx: int = 0
var _full_text: String = ""
var _visible_chars: float = 0.0
var _history: Array[Dictionary] = []
var _active: bool = false


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	hud = p_hud
	sim = p_sim
	name = "DialogueBox"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _build_ui() -> void:
	# History popover above the dialogue card.
	_history_panel = PanelContainer.new()
	_history_panel.name = "DialogueHistory"
	_history_panel.visible = false
	_history_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_history_panel.offset_left = 180.0
	_history_panel.offset_right = -180.0
	_history_panel.offset_top = -406.0
	_history_panel.offset_bottom = -220.0
	add_child(_history_panel)

	var hvb := VBoxContainer.new()
	hvb.add_theme_constant_override("separation", 6)
	_history_panel.add_child(hvb)
	var htitle := Label.new()
	htitle.text = "Dialogue Log"
	htitle.add_theme_font_override("font", HEADING_FONT)
	htitle.add_theme_font_size_override("font_size", 14)
	htitle.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	hvb.add_child(htitle)
	var hscroll := ScrollContainer.new()
	hscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hvb.add_child(hscroll)
	_history_list = VBoxContainer.new()
	_history_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_history_list.add_theme_constant_override("separation", 4)
	hscroll.add_child(_history_list)

	# Main bottom dialogue panel.
	_panel = PanelContainer.new()
	_panel.name = "DialogueCard"
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_panel.offset_left = 120.0
	_panel.offset_right = -120.0
	_panel.offset_top = -212.0
	_panel.offset_bottom = -22.0
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN # more answers need more room, upwards
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)

	var root_h := HBoxContainer.new()
	root_h.add_theme_constant_override("separation", 16)
	_panel.add_child(root_h)

	var pframe := PanelContainer.new()
	pframe.custom_minimum_size = Vector2(106, 106)
	pframe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.92, 0.87, 0.78)
	psb.border_color = Color(0.78, 0.67, 0.50)
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(99)
	pframe.add_theme_stylebox_override("panel", psb)
	pframe.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_face_frame = pframe
	root_h.add_child(pframe)
	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pframe.add_child(_portrait)

	var main_v := VBoxContainer.new()
	main_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_v.add_theme_constant_override("separation", 6)
	root_h.add_child(main_v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	main_v.add_child(head)
	_speaker_lbl = Label.new()
	_speaker_lbl.add_theme_font_override("font", HEADING_FONT)
	_speaker_lbl.add_theme_font_size_override("font_size", 16)
	_speaker_lbl.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	head.add_child(_speaker_lbl)
	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 12)
	_title_lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	head.add_child(_title_lbl)

	_history_btn = Button.new()
	_history_btn.name = "DialogueHistoryButton"
	_history_btn.text = "Log"
	_history_btn.custom_minimum_size = Vector2(0, 26)
	_history_btn.add_theme_font_size_override("font_size", 12)
	_history_btn.pressed.connect(toggle_history)
	head.add_child(_history_btn)

	_skip_btn = Button.new()
	_skip_btn.name = "DialogueSkipButton"
	_skip_btn.text = "Skip"
	_skip_btn.custom_minimum_size = Vector2(0, 26)
	_skip_btn.add_theme_font_size_override("font_size", 12)
	_skip_btn.pressed.connect(skip_dialogue)
	head.add_child(_skip_btn)

	_text_lbl = Label.new()
	_text_lbl.name = "DialogueText"
	_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text_lbl.add_theme_font_size_override("font_size", 16)
	_text_lbl.draw.connect(_draw_ruled_lines)
	main_v.add_child(_text_lbl)
	_slanted = FontVariation.new()
	_slanted.base_font = BODY_FONT
	_slanted.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(0.18, 1.0), Vector2.ZERO)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	main_v.add_child(foot)

	_choices_box = VBoxContainer.new()
	_choices_box.name = "DialogueChoices"
	_choices_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choices_box.add_theme_constant_override("separation", 8)
	foot.add_child(_choices_box)

	_next_btn = Button.new()
	_next_btn.name = "DialogueNextButton"
	_next_btn.text = "Next"
	_next_btn.custom_minimum_size = Vector2(92, 32)
	_next_btn.size_flags_vertical = Control.SIZE_SHRINK_END
	_next_btn.pressed.connect(advance)
	foot.add_child(_next_btn)


func is_active() -> bool:
	return _active


func current_line() -> Dictionary:
	return _lines[_line_idx] as Dictionary if _active and _line_idx < _lines.size() else {}


func get_history() -> Array[Dictionary]:
	return _history.duplicate(true)


func start_dialogue(dialogue_id: String) -> bool:
	if sim == null or sim.story == null:
		return false
	var data := sim.story.get_dialogue(dialogue_id)
	if data.is_empty():
		return false
	_current_id = dialogue_id
	_lines = (data.get("lines", []) as Array).duplicate(true)
	if _lines.is_empty():
		return false
	_title = str(data.get("title", ""))
	_line_idx = 0
	# In a scene the button up there skips everything, so one is enough.
	_skip_btn.visible = not _in_scene()
	_active = true
	visible = true
	_history_panel.visible = false
	_show_line(_line_idx)
	return true


func _show_line(index: int) -> void:
	if index < 0 or index >= _lines.size():
		finish()
		return
	var line: Dictionary = _lines[index] as Dictionary
	_show_kind(line)
	var speaker := _speaker_lbl.text
	_full_text = Loc.t(str(line.get("text", "")))
	_visible_chars = 0.0
	_hold = 0.0
	_ticked_at = 0
	_text_lbl.text = _full_text
	_text_lbl.visible_characters = 0

	_history.append({"speaker": speaker, "text": str(line.get("text", ""))})
	_rebuild_history()

	var eff: Variant = line.get("effects", [])
	if typeof(eff) == TYPE_ARRAY and not (eff as Array).is_empty() and sim != null:
		_tell(sim.story.apply_effects(eff as Array))

	for c in _choices_box.get_children():
		_choices_box.remove_child(c)
		c.queue_free()

	var choices: Array = line.get("choices", []) as Array
	if not choices.is_empty():
		_next_btn.visible = false
		for i in range(choices.size()):
			var ch: Dictionary = choices[i] as Dictionary
			var btn := _build_choice_button(i, str(ch.get("label", Loc.f("Option %d", (i + 1)))))
			_choices_box.add_child(btn)
		if _choices_box.get_child_count() > 0:
			_focus_control.call_deferred(_choices_box.get_child(0) as Control)
	else:
		_next_btn.visible = true
		_next_btn.text = "Done" if bool(line.get("end", false)) or index >= _lines.size() - 1 else "Next"
		_focus_control.call_deferred(_next_btn)
	line_shown.emit(index, line)


## Dresses the card for who, or what, is talking.
func _show_kind(line: Dictionary) -> void:
	_kind = str(line.get("kind", "speech"))
	var on_paper := _kind in PAPER_KINDS
	var in_head := _kind in HEAD_KINDS
	var me := _kind == "thought"
	_pitch = float(VOICES.get(str(line.get("npc_id", "")), 1.0))
	_speaker_lbl.text = sim.player_name if me else str(line.get("speaker", ""))
	_speaker_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED if me else Node.AUTO_TRANSLATE_MODE_INHERIT
	_title_lbl.text = str(line.get("source", KIND_CAPTIONS.get(_kind, _title)))

	var face := str(line.get("portrait", ""))
	if on_paper:
		_portrait.texture = HudIcons.get_icon(str(KIND_ICONS[_kind]), Color(0.47, 0.35, 0.22))
	elif me:
		_portrait.texture = sim.company.owner_portrait()
	else:
		_portrait.texture = load(face) as Texture2D if face != "" and ResourceLoader.exists(face) else null
	_show_live(line, "" if on_paper else (sim.company.owner_model() if me else face.get_file().get_basename()))
	_portrait.modulate = Color(1, 1, 1, 0.72) if in_head else Color.WHITE
	var frame := _face_frame.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	frame.set_corner_radius_all(6 if on_paper else 53)
	frame.set_content_margin_all(26.0 if on_paper else 0.0)
	frame.bg_color = Color(0.965, 0.930, 0.840) if on_paper else (Color(0.16, 0.24, 0.29) if in_head else Color(0.92, 0.87, 0.78))
	frame.border_color = Color(0.33, 0.44, 0.50) if in_head else Color(0.78, 0.67, 0.50)
	_face_frame.add_theme_stylebox_override("panel", frame)

	if not on_paper and not in_head:
		_panel.remove_theme_stylebox_override("panel")
		_text_lbl.remove_theme_font_override("font")
		_text_lbl.remove_theme_color_override("font_color")
		_text_lbl.remove_theme_constant_override("line_spacing")
	else:
		var card := (_panel.get_theme_stylebox("panel", "PanelContainer") as StyleBoxFlat).duplicate() as StyleBoxFlat
		card.bg_color = NIGHT if in_head else Color(0.992, 0.978, 0.925)
		card.border_color = Color(0.30, 0.42, 0.48, 0.8) if in_head else Color(0.72, 0.60, 0.42)
		card.set_corner_radius_all(26 if in_head else 3)
		_panel.add_theme_stylebox_override("panel", card)
		_text_lbl.add_theme_font_override("font", _slanted)
		_text_lbl.add_theme_color_override("font_color", HudIcons.CREAM if in_head else Color(0.24, 0.20, 0.36))
		_text_lbl.add_theme_constant_override("line_spacing", 6 if on_paper else 3)
	_speaker_lbl.add_theme_color_override("font_color", Color(1.0, 0.76, 0.52) if in_head else HarborHUD.ACCENT_ORANGE)
	_title_lbl.add_theme_color_override("font_color", Color(0.72, 0.80, 0.84) if in_head else HarborHUD.INK_MUTED)
	_text_lbl.queue_redraw()


## The face on the card lives: it blinks, talks and feels what it says. The picture
## stays for people without a look of their own.
func _show_live(line: Dictionary, look_id: String) -> void:
	if look_id == "" or not CharacterLook.has_look(look_id) or DisplayServer.get_name() == "headless":
		if _live != null:
			_live.stop()
		return
	if _live == null:
		_live = TalkPortrait.new()
		add_child(_live)
	_live.show_person(look_id, Mood.of_line(line), not _kind in HEAD_KINDS, is_voicing, HudMotion.is_reduced(self))
	_portrait.texture = _live.get_texture()


## Somebody is talking right now: the letters run, and it is no letter or thought.
func is_voicing() -> bool:
	return _active and _kind == "speech" and _hold <= 0.0 and _text_lbl.visible_characters >= 0 and _text_lbl.visible_characters < _full_text.length()


## The lines of the page, under every row of writing it has room for.
func _draw_ruled_lines() -> void:
	if not _kind in PAPER_KINDS:
		return
	var step := float(_text_lbl.get_line_height() + _text_lbl.get_theme_constant("line_spacing"))
	var y := float(_text_lbl.get_line_height()) + 1.0
	while y < _text_lbl.size.y:
		_text_lbl.draw_line(Vector2(0.0, y), Vector2(_text_lbl.size.x, y), RULE, 1.0)
		y += step


## Another language in the middle of a line: the line goes on in it.
func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSLATION_CHANGED or not _active:
		return
	_full_text = Loc.t(str((_lines[_line_idx] as Dictionary).get("text", "")))
	_text_lbl.text = _full_text
	_rebuild_history()


func _build_choice_button(idx: int, label_text: String) -> Button:
	var btn := Button.new()
	btn.name = "DialogueChoice_%d" % idx
	btn.text = ""
	btn.custom_minimum_size = Vector2(0, 38)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_stylebox_override("normal", _choice_style(false, false))
	btn.add_theme_stylebox_override("hover", _choice_style(true, false))
	btn.add_theme_stylebox_override("focus", _choice_style(true, false))
	btn.add_theme_stylebox_override("pressed", _choice_style(true, true))

	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 8)
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_top", 0)
	pad.add_theme_constant_override("margin_bottom", 2)
	btn.add_child(pad)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	pad.add_child(row)

	var keycap := PanelContainer.new()
	keycap.custom_minimum_size = Vector2(22, 22)
	keycap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	keycap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keycap.add_theme_stylebox_override("panel", _keycap_style(false))
	row.add_child(keycap)

	var key_lbl := Label.new()
	key_lbl.text = str(idx + 1)
	key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_lbl.add_theme_font_override("font", HEADING_FONT)
	key_lbl.add_theme_font_size_override("font_size", 12)
	keycap.add_child(key_lbl)

	var text_lbl := Label.new()
	text_lbl.text = label_text
	text_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text_lbl.clip_text = true
	text_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_lbl.add_theme_font_override("font", HEADING_FONT)
	text_lbl.add_theme_font_size_override("font_size", 14)
	row.add_child(text_lbl)

	var chev := TextureRect.new()
	chev.texture = HudIcons.get_icon("chevron_right", HarborHUD.ACCENT_ORANGE)
	chev.custom_minimum_size = Vector2(12, 12)
	chev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chev.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	chev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(chev)

	btn.set_meta("pad", pad)
	btn.set_meta("keycap", keycap)
	btn.set_meta("key_lbl", key_lbl)
	btn.set_meta("text_lbl", text_lbl)
	btn.set_meta("chev", chev)

	btn.focus_entered.connect(func() -> void: _update_choice_visual(btn, true, false))
	btn.focus_exited.connect(func() -> void: _update_choice_visual(btn, false, false))
	btn.mouse_entered.connect(func() -> void:
		if btn.is_inside_tree() and btn.is_visible_in_tree():
			btn.grab_focus()
		_update_choice_visual(btn, true, false)
	)
	btn.mouse_exited.connect(func() -> void: _update_choice_visual(btn, btn.has_focus(), false))
	btn.button_down.connect(func() -> void: _update_choice_visual(btn, true, true))
	btn.button_up.connect(func() -> void: _update_choice_visual(btn, btn.has_focus() or btn.is_hovered(), false))
	btn.pressed.connect(func() -> void: choose(idx))

	_update_choice_visual(btn, false, false)
	return btn


func _update_choice_visual(btn: Button, active: bool, depressed: bool) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var pad := btn.get_meta("pad", null) as MarginContainer
	var keycap := btn.get_meta("keycap", null) as PanelContainer
	var key_lbl := btn.get_meta("key_lbl", null) as Label
	var text_lbl := btn.get_meta("text_lbl", null) as Label
	var chev := btn.get_meta("chev", null) as TextureRect
	if pad != null:
		pad.add_theme_constant_override("margin_top", 2 if depressed else 0)
		pad.add_theme_constant_override("margin_bottom", 0 if depressed else 2)
	if keycap != null:
		keycap.add_theme_stylebox_override("panel", _keycap_style(active))
	if key_lbl != null:
		key_lbl.add_theme_color_override("font_color", Color(1.0, 0.980, 0.941) if active else Color(0.212, 0.314, 0.337))
	if text_lbl != null:
		text_lbl.add_theme_color_override("font_color", Color(0.106, 0.200, 0.224) if active else Color(0.125, 0.224, 0.251))
	if chev != null:
		chev.modulate.a = 1.0 if active else 0.0


func _focus_control(ctrl: Control) -> void:
	if ctrl != null and is_instance_valid(ctrl) and ctrl.is_inside_tree() and ctrl.is_visible_in_tree():
		ctrl.grab_focus()


func _choice_style(active: bool, depressed: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if active:
		sb.bg_color = Color(0.984, 0.918, 0.796, 1.0) if depressed else Color(1.0, 0.957, 0.875, 1.0)
		sb.border_color = HarborHUD.ACCENT_ORANGE_HOVER if depressed else HarborHUD.ACCENT_ORANGE
		sb.border_width_left = 2
		sb.border_width_top = 2
		sb.border_width_right = 2
		sb.border_width_bottom = 2 if depressed else 4
	else:
		sb.bg_color = Color(0.941, 0.902, 0.824, 0.98)
		sb.border_color = Color(0.776, 0.706, 0.584, 1.0)
		sb.border_width_left = 1
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 3
	sb.set_corner_radius_all(8)
	sb.anti_aliasing_size = 1.2
	return sb


func _keycap_style(active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if active:
		sb.bg_color = HarborHUD.ACCENT_ORANGE
		sb.border_color = Color(0.663, 0.239, 0.071)
		sb.border_width_bottom = 2
	else:
		sb.bg_color = Color(0.886, 0.835, 0.737)
		sb.border_color = Color(0.757, 0.686, 0.561)
		sb.border_width_bottom = 1
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 0.0
	sb.content_margin_right = 0.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 0.0
	sb.anti_aliasing_size = 1.0
	return sb


func _process(delta: float) -> void:
	if not _active:
		return
	if _text_lbl.visible_characters < 0 or _text_lbl.visible_characters >= _full_text.length():
		return
	_hold -= delta
	if _hold > 0.0:
		return
	var before := int(_visible_chars)
	_visible_chars += minf(delta, 0.1) * CHARS_PER_SEC
	var now := mini(int(_visible_chars), _full_text.length())
	for i in range(before, now):
		# A pause belongs to the end of a word: "1,400" and "..." read on.
		if PAUSES.has(_full_text[i]) and i + 1 < _full_text.length() and _full_text[i + 1] == " ":
			now = i + 1
			_visible_chars = float(now)
			_hold = float(PAUSES[_full_text[i]])
			break
	if now >= _full_text.length():
		_text_lbl.visible_characters = -1
	else:
		_text_lbl.visible_characters = now
	if now - _ticked_at >= LETTERS_PER_TICK or (before == 0 and now > 0):
		_ticked_at = now
		voice.emit("page" if _kind in PAPER_KINDS else ("thought" if _kind in HEAD_KINDS else "speech"), _pitch)


func reveal_instant() -> void:
	_visible_chars = float(_full_text.length())
	_text_lbl.visible_characters = -1


func advance() -> void:
	if not _active:
		return
	if _text_lbl.visible_characters >= 0 and _text_lbl.visible_characters < _full_text.length():
		reveal_instant()
		return
	var line: Dictionary = _lines[_line_idx] as Dictionary
	if not (line.get("choices", []) as Array).is_empty():
		return
	if bool(line.get("end", false)) or _line_idx >= _lines.size() - 1:
		finish()
		return
	_line_idx += 1
	_show_line(_line_idx)


func choose(choice_index: int) -> void:
	if not _active:
		return
	var line: Dictionary = _lines[_line_idx] as Dictionary
	var choices: Array = line.get("choices", []) as Array
	if choice_index < 0 or choice_index >= choices.size():
		return
	var ch: Dictionary = choices[choice_index] as Dictionary
	var effects: Array = ch.get("effects", []) as Array
	if not effects.is_empty() and sim != null:
		_tell(sim.story.apply_effects(effects))
	var next_idx := int(ch.get("next_line", _line_idx + 1))
	if next_idx >= _lines.size() or bool(ch.get("end", false)):
		finish()
	else:
		_line_idx = next_idx
		_show_line(_line_idx)


## Straight to the end. Nothing is lost: what the lines still had to give is
## given, and a question answers itself with its first, friendly answer. Only a
## decision that shapes the story ("decide") stops it; then this is false.
func skip_dialogue() -> bool:
	if not _active:
		return true
	var stop := _run_rest(_lines, _line_idx, true)
	if stop < 0:
		finish()
		return true
	if stop != _line_idx:
		_line_idx = stop
		_show_line(stop)
	reveal_instant()
	return false


## The same for a dialogue that never got to open. False: it has a decision.
func skip_unopened(dialogue_id: String) -> bool:
	var lines: Array = sim.story.get_dialogue(dialogue_id).get("lines", []) as Array
	for line: Dictionary in lines:
		if bool(line.get("decide", false)):
			return false
	_run_rest(lines, 0, false)
	sim.story.mark_dialogue_seen(dialogue_id)
	return true


## Walks the lines from `at` without showing them. `opened`: that first line is
## already on screen, so its effects are done. Returns the line of a decision, or -1.
func _run_rest(lines: Array, at: int, opened: bool) -> int:
	var notes: Array[String] = []
	var stop := -1
	for _i in lines.size() * 2: # never in circles
		if at >= lines.size():
			break
		var line: Dictionary = lines[at]
		if bool(line.get("decide", false)):
			stop = at
			break
		if not opened:
			notes.append_array(sim.story.apply_effects(line.get("effects", []) as Array))
		opened = false
		var step := line
		var choices: Array = line.get("choices", []) as Array
		if not choices.is_empty():
			step = choices[0]
			notes.append_array(sim.story.apply_effects(step.get("effects", []) as Array))
		if bool(step.get("end", false)):
			break
		at = int(step.get("next_line", at + 1))
	_tell(notes)
	return stop


func _tell(notes: Array[String]) -> void:
	if hud != null and not notes.is_empty():
		hud.show_toast(Loc.join(", ", notes))
		hud.refresh()


func _in_scene() -> bool:
	return hud != null and hud.get_cutscene_player() != null and hud.get_cutscene_player().is_playing()


func toggle_history() -> void:
	_history_panel.visible = not _history_panel.visible
	if _history_panel.visible:
		_rebuild_history()


func _rebuild_history() -> void:
	for c in _history_list.get_children():
		_history_list.remove_child(c)
		c.queue_free()
	for entry: Dictionary in _history:
		var l := Label.new()
		l.text = Loc.f("%s: %s", [str(entry.get("speaker", "")), str(entry.get("text", ""))])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_size_override("font_size", 12)
		_history_list.add_child(l)


func finish() -> void:
	if _live != null:
		_live.stop()
	if not _active:
		return
	var done_id := _current_id
	_active = false
	visible = false
	_history_panel.visible = false
	if sim != null and sim.story != null:
		sim.story.mark_dialogue_seen(done_id)
	dialogue_finished.emit(done_id)


func _unhandled_input(event: InputEvent) -> void:
	if not _active:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		advance()
		get_viewport().set_input_as_handled()
	elif key.physical_keycode == KEY_ESCAPE:
		if _in_scene():
			hud.get_cutscene_player().skip()
		else:
			skip_dialogue()
		get_viewport().set_input_as_handled()
	elif key.physical_keycode >= KEY_1 and key.physical_keycode <= KEY_4:
		choose(key.physical_keycode - KEY_1)
		get_viewport().set_input_as_handled()

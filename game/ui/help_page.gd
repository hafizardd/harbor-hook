class_name HelpPage
extends VBoxContainer
## Gunnar's notes, shared by the main menu and the harbor menu: the first day
## step by step and every tip. In the harbor it can also replay the first day.
## Settings is looked up in the tree because -s scripts compile this class
## before autoloads exist.

signal back_pressed
signal replay_pressed

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
## Screen height kept free around the list: page header, buttons and margins.
const CHROME := 200.0

## Only a harbor can replay the first day; the main menu hides that button.
var can_replay: bool = false

var _scroll: ScrollContainer
var _box: VBoxContainer
var _back: Button
var _replay_btn: Button
var _again_btn: Button


func _ready() -> void:
	name = "HelpPage"
	visible = false
	add_theme_constant_override("separation", 12)

	var header := HBoxContainer.new()
	add_child(header)
	var title := _heading(header, "Help", 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_back = Button.new()
	_back.name = "HelpBackBtn"
	_back.text = "Back (Esc)"
	_back.pressed.connect(func() -> void: back_pressed.emit())
	header.add_child(_back)

	_scroll = ScrollContainer.new()
	_scroll.name = "HelpScroll"
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	var pad := MarginContainer.new() # keeps the rows clear of the scrollbar
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 4)
	pad.add_theme_constant_override("margin_right", 16)
	_scroll.add_child(pad)
	_box = VBoxContainer.new()
	_box.name = "HelpBox"
	_box.add_theme_constant_override("separation", 6)
	pad.add_child(_box)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	add_child(foot)
	_replay_btn = Button.new()
	_replay_btn.name = "HelpReplayBtn"
	_replay_btn.text = "Replay the first day"
	_replay_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_replay_btn.pressed.connect(func() -> void: replay_pressed.emit())
	foot.add_child(_replay_btn)
	_again_btn = Button.new()
	_again_btn.name = "HelpTipsAgainBtn"
	_again_btn.text = "Show all tips again"
	_again_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_again_btn.pressed.connect(_reset_tips)
	foot.add_child(_again_btn)
	get_viewport().size_changed.connect(_fit)


func open() -> void:
	_fill()
	_replay_btn.visible = can_replay
	_again_btn.disabled = str(get_node("/root/Settings").call("get_value", "help/seen_tips")) == ""
	_again_btn.tooltip_text = "Every tip is still waiting for its first time." if _again_btn.disabled \
		else "Each tip shows again the next time it fits."
	visible = true
	_scroll.scroll_vertical = 0
	_fit()
	_back.grab_focus()


func close() -> void:
	visible = false


func _reset_tips() -> void:
	var settings := get_node("/root/Settings")
	settings.call("set_value", "help/seen_tips", "")
	settings.call("set_value", "help/tips", true)
	_again_btn.disabled = true
	_again_btn.text = "Tips will show again"
	_back.grab_focus()


func _fill() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_again_btn.text = "Show all tips again"
	var data := HarborGuide.load_data()
	var group := ""
	for tip: Dictionary in data.get("tips", []) as Array:
		if str(tip["group"]) != group:
			group = str(tip["group"])
			_heading(_box, group, 16)
		_topic(str(tip["id"]), str(tip["title"]), str(tip["text"]))
	_heading(_box, "Your first day", 16)
	for step: Dictionary in data.get("steps", []) as Array:
		if step.has("next"):
			continue # hello and goodbye
		var lines: Array[String] = [Loc.t(str(step["text"]))]
		for action: Dictionary in step.get("do", []) as Array:
			lines.append(_action_line(action))
		var fishing: Dictionary = step.get("fishing", {}) as Dictionary
		for key: String in ["cast", "reel", "fight"]:
			if fishing.has(key):
				lines.append(Loc.t(str(fishing[key]["text"])) + " " + Loc.t(str(fishing[key]["note"])))
		_topic(str(step["id"]), str(step["title"]), "\n".join(lines))


## "Open Market (X)". The mouse needs no name.
func _action_line(action: Dictionary) -> String:
	var keys: Array = (action.get("keys", []) as Array).filter(func(k: String) -> bool: return not k in ["mouse", "wheel", "move"])
	var words := Loc.t(str(action["text"]))
	return words if keys.is_empty() else "%s (%s)" % [words, ", ".join(keys.map(func(k: String) -> String: return Loc.t(k)))]


## A heading that folds its text out, one line of the list each.
func _topic(id: String, title: String, text: String) -> void:
	var head := Button.new()
	head.name = "Topic_%s" % id
	head.text = title
	head.toggle_mode = true
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.icon = HudIcons.get_icon("chevron_down", HarborHUD.ACCENT_ORANGE)
	head.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_theme_constant_override("icon_max_width", 13)
	head.add_theme_font_size_override("font_size", 14)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		head.add_theme_stylebox_override(state, _row_style(state != "normal"))
	for col: String in ["font_pressed_color", "font_hover_pressed_color"]:
		head.add_theme_color_override(col, HudIcons.INK)
	for col: String in ["icon_pressed_color", "icon_hover_pressed_color"]:
		head.add_theme_color_override(col, Color.WHITE)
	_box.add_child(head)
	var body := Label.new()
	body.name = "TopicText_%s" % id
	body.text = text
	body.visible = false
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 14)
	_box.add_child(body)
	head.toggled.connect(func(on: bool) -> void:
		body.visible = on
		head.icon = HudIcons.get_icon("chevron_up" if on else "chevron_down", HarborHUD.ACCENT_ORANGE)
		_fit.call_deferred()
	)


func _row_style(lit: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 0.975, 0.92) if lit else Color(0.965, 0.925, 0.845)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 6.0
	return sb


## The list is as tall as its content, up to what the window can show.
func _fit() -> void:
	if not visible:
		return
	var room := get_viewport_rect().size.y - CHROME
	var content := (_scroll.get_child(0) as Control).get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = minf(content, room)


func _heading(parent: Node, text: String, font_size: int) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", HarborKit.title_font(font_size))
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", HarborKit.INK_DARK if font_size >= 20 else HarborHUD.ACCENT_ORANGE)
	parent.add_child(lbl)
	return lbl

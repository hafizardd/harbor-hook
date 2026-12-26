class_name SettingsPage
extends VBoxContainer
## The settings list, shared by the main menu and the harbor menu. The list
## scrolls, so every setting stays reachable however short the window is (#133).
## Changes apply live. Settings is looked up in the tree because -s scripts
## compile this class before autoloads exist.

signal back_pressed

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const ACCENT_ORANGE := Color(0.949, 0.400, 0.169)
## Screen height kept free around the list: page header, card and margins.
const CHROME := 150.0

var _settings: Node
var _scroll: ScrollContainer
var _box: VBoxContainer
var _back: Button
var _autosave_btns: Dictionary = {}


func _ready() -> void:
	name = "SettingsPage"
	visible = false
	add_theme_constant_override("separation", 10)
	_settings = get_node("/root/Settings")

	var header := HBoxContainer.new()
	add_child(header)
	var title := _heading(header, "Settings", 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_back = Button.new()
	_back.name = "SettingsBackBtn"
	_back.text = "Back (Esc)"
	_back.pressed.connect(func() -> void: back_pressed.emit())
	header.add_child(_back)

	_scroll = ScrollContainer.new()
	_scroll.name = "SettingsScroll"
	_scroll.follow_focus = true # Tab and arrow keys scroll the list along
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	var pad := MarginContainer.new() # keeps the rows clear of the scrollbar
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 4)
	pad.add_theme_constant_override("margin_right", 14)
	_scroll.add_child(pad)
	_box = VBoxContainer.new()
	_box.name = "SettingsBox"
	_box.add_theme_constant_override("separation", 6)
	pad.add_child(_box)
	get_viewport().size_changed.connect(_fit)


func open() -> void:
	_fill() # current values, also when they changed outside this page
	visible = true
	_scroll.scroll_vertical = 0
	_fit()
	_back.grab_focus()


func close() -> void:
	visible = false
	_settings.call("save_settings") # keyboard changes to a slider have no drag to end


func _fill() -> void:
	_autosave_btns.clear()
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_heading(_box, "Language", 16)
	_add_languages()

	_heading(_box, "Autosave", 16)
	_add_autosave_intervals()

	_heading(_box, "Sound", 16)
	_add_setting_check("Mute all sound", "audio/muted")
	_add_volume_slider("Master", "audio/master_volume")
	_add_volume_slider("Music", "audio/music_volume")
	_add_volume_slider("Ambience", "audio/ambience_volume")
	_add_volume_slider("Sound effects", "audio/sfx_volume")
	_add_volume_slider("UI sounds", "audio/ui_volume")

	_heading(_box, "Display", 16)
	_add_check("High effects (shadows, glow)", not bool(_settings.call("is_low_effects")),
		func(on: bool) -> void: _store("video/effects_quality", "high" if on else "low"))
	_add_setting_check("Reduce UI motion", "ui/reduce_motion").name = "ReduceMotionCheck"
	if not OS.has_feature("web"):
		_add_check("Fullscreen", str(_read("video/window_mode")) == "fullscreen",
			func(on: bool) -> void: _store("video/window_mode", "fullscreen" if on else "windowed"))

	_heading(_box, "Help", 16)
	_add_setting_check("Gunnar's first-time tips", "help/tips").name = "TipsCheck"

	_heading(_box, "Fishing assists", 16)
	_add_setting_check("Auto-strike on bites", "assists/fishing_auto_strike")
	_add_setting_check("Wider green zone", "assists/fishing_wide_band")
	_add_setting_check("Line never snaps (it slips)", "assists/fishing_no_snap")
	_add_setting_check("Slower fish", "assists/fishing_slow_fight")
	_add_setting_check("Click to toggle reel (no holding)", "assists/fishing_toggle_reel")
	_add_setting_check("Colorblind-safe colors", "assists/colorblind_cues")


## The list is as tall as its content, up to what the window can show.
func _fit() -> void:
	if not visible:
		return
	var room := get_viewport_rect().size.y - CHROME
	var content := (_scroll.get_child(0) as Control).get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = minf(content, room)


func _read(key: String) -> Variant:
	return _settings.call("get_value", key)


func _store(key: String, value: Variant, persist: bool = true) -> void:
	_settings.call("set_value", key, value, persist)


func _heading(parent: Node, text: String, font_size: int) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", ACCENT_ORANGE)
	parent.add_child(lbl)
	return lbl


## One button per language, each in its own words.
func _add_languages() -> void:
	var row := HBoxContainer.new()
	row.name = "Languages"
	row.add_theme_constant_override("separation", 8)
	_box.add_child(row)
	var one := ButtonGroup.new()
	for id: String in Loc.LANGUAGES:
		var b := Button.new()
		b.name = "Language_" + id
		b.text = str(Loc.LANGUAGES[id])
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.toggle_mode = true
		b.button_group = one
		b.button_pressed = id == str(_settings.call("get_language"))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: _store("ui/language", id))
		row.add_child(b)


func _add_autosave_intervals() -> void:
	var row := HBoxContainer.new()
	row.name = "AutosaveIntervals"
	row.add_theme_constant_override("separation", 8)
	_box.add_child(row)
	var one := ButtonGroup.new()
	var current := int(_settings.call("get_autosave_minutes"))
	for mins: int in [0, 5, 10, 15]:
		var b := Button.new()
		b.name = "Autosave_%d" % mins
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.toggle_mode = true
		b.button_group = one
		b.button_pressed = (mins == current)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: _settings.call("set_autosave_minutes", mins))
		row.add_child(b)
		_autosave_btns[mins] = b
	_refresh_autosave_labels()


func _refresh_autosave_labels() -> void:
	for mins_key: Variant in _autosave_btns.keys():
		var mins: int = int(mins_key)
		var b := _autosave_btns[mins_key] as Button
		if b != null and is_instance_valid(b):
			b.text = Loc.t("Off") if mins == 0 else Loc.f("%d min", mins)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _scroll != null:
		_refresh_autosave_labels()
		_fit.call_deferred() # longer words may need another line


func _add_setting_check(text: String, key: String) -> CheckButton:
	return _add_check(text, bool(_read(key)), func(on: bool) -> void: _store(key, on))


func _add_check(text: String, on: bool, apply: Callable) -> CheckButton:
	var cb := CheckButton.new()
	cb.text = text
	cb.button_pressed = on
	cb.toggled.connect(apply)
	_box.add_child(cb)
	return cb


func _add_volume_slider(label: String, key: String) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label
	lbl.custom_minimum_size = Vector2(120, 0)
	row.add_child(lbl)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.scrollable = false # the wheel scrolls the list, not the volume
	slider.value = float(_read(key))
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Save once the drag ends; apply live while dragging.
	slider.value_changed.connect(func(v: float) -> void: _store(key, v, false))
	slider.drag_ended.connect(func(_changed: bool) -> void: _settings.call("save_settings"))
	row.add_child(slider)
	_box.add_child(row)

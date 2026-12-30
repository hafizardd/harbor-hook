class_name SettingsPage
extends VBoxContainer
## The settings list, shared by the main menu and the harbor menu. The list
## scrolls, so every setting stays reachable however short the window is (#133).
## Changes apply live. Settings is looked up in the tree because -s scripts
## compile this class before autoloads exist.

signal back_pressed

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
## Screen height kept free around the list: page header, card and margins.
const CHROME := 150.0

## The open harbor, for its difficulty; null in the main menu.
var sim: HarborSim
var _level_box: VBoxContainer
var _settings: Node
var _scroll: ScrollContainer
var _box: VBoxContainer
var _back: Button
var _autosave_btns: Dictionary = {}
var _preset_btns: Dictionary = {}
var _preset_status: Label
var _res_btns: Dictionary = {}
var _msaa_btns: Dictionary = {}
var _fps_btns: Dictionary = {}
var _video_checks: Dictionary = {}
var _syncing_ui: bool = false


func _ready() -> void:
	name = "SettingsPage"
	visible = false
	add_theme_constant_override("separation", 12)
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
	pad.add_theme_constant_override("margin_right", 16)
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
	_preset_btns.clear()
	_res_btns.clear()
	_msaa_btns.clear()
	_fps_btns.clear()
	_video_checks.clear()
	_preset_status = null
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_heading(_box, "Language", 16)
	_add_languages()

	if sim != null:
		_heading(_box, "Difficulty", 16)
		_level_box = VBoxContainer.new()
		_level_box.name = "DifficultyBox"
		_box.add_child(_level_box)
		_show_levels()

	_heading(_box, "Autosave", 16)
	_add_autosave_intervals()

	_heading(_box, "Sound", 16)
	_add_setting_check("Mute all sound", "audio/muted")
	_add_volume_slider("Master", "audio/master_volume")
	_add_volume_slider("Music", "audio/music_volume")
	_add_volume_slider("Ambience", "audio/ambience_volume")
	_add_volume_slider("Sound effects", "audio/sfx_volume")
	_add_volume_slider("UI sounds", "audio/ui_volume")

	_heading(_box, "Graphics", 16)
	_add_graphics_presets()
	_add_resolution_scale_row()
	_add_msaa_row()
	if not OS.has_feature("web"):
		_add_fps_limit_row()
	_add_video_check("Sun shadows", "video/shadows", "ShadowsCheck")
	_add_video_check("Bloom and glow", "video/glow", "GlowCheck")
	_add_video_check("Simple water", "video/simple_water", "SimpleWaterCheck")
	_add_video_check("Weather particles", "video/weather_particles", "WeatherParticlesCheck")
	if not OS.has_feature("web"):
		_add_video_check("Vertical sync", "video/vsync", "VsyncCheck")
	_add_setting_check("Reduce UI motion", "ui/reduce_motion").name = "ReduceMotionCheck"
	if not OS.has_feature("web"):
		_add_check("Fullscreen", str(_read("video/window_mode")) == "fullscreen",
			func(on: bool) -> void: _store("video/window_mode", "fullscreen" if on else "windowed")).name = "FullscreenCheck"

	_heading(_box, "Help", 16)
	_add_setting_check("Gunnar's first-time tips", "help/tips").name = "TipsCheck"

	_heading(_box, "Fishing assists", 16)
	_add_setting_check("Auto-strike on bites", "assists/fishing_auto_strike")
	_add_setting_check("Wider green zone", "assists/fishing_wide_band")
	_add_setting_check("Line never snaps (it slips)", "assists/fishing_no_snap")
	_add_setting_check("Slower fish", "assists/fishing_slow_fight")
	_add_setting_check("Click to toggle reel (no holding)", "assists/fishing_toggle_reel")
	_add_setting_check("Colorblind-safe colors", "assists/colorblind_cues")
	_sync_graphics_controls()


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
	lbl.add_theme_font_override("font", HarborKit.title_font(font_size))
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", HarborKit.INK_DARK if font_size >= 20 else HarborHUD.ACCENT_ORANGE)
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


## The level of this harbor. An easier one asks first, for there is no way back up.
func _show_levels(asking: String = "") -> void:
	for c in _level_box.get_children():
		_level_box.remove_child(c)
		c.queue_free()
	var levels := sim.difficulty
	var line := Label.new()
	line.name = "DifficultyLine"
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_font_size_override("font_size", 12)
	line.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	var row := HBoxContainer.new()
	row.name = "DifficultyRow"
	row.add_theme_constant_override("separation", 8)
	_level_box.add_child(row)
	_level_box.add_child(line)
	if asking != "":
		var now := Loc.t(levels.label())
		var next := Loc.t(str((levels.levels_by_id[asking] as Dictionary)["name"]))
		line.text = Loc.f("Once this harbor is on %s, it cannot go back to %s.", [next, now])
		var keep := _level_button(row, "DifficultyKeep", Loc.f("Stay on %s", now))
		keep.pressed.connect(func() -> void: _show_levels(); _focus_level.call_deferred())
		var change := _level_button(row, "DifficultyChange", Loc.f("Change to %s", next))
		change.pressed.connect(func() -> void: levels.lower_to(asking); _show_levels(); _focus_level.call_deferred())
		_focus_level.call_deferred()
		return
	line.text = "You can make this harbor easier at any time, but never harder again."
	for level in levels.levels:
		var id := str(level["id"])
		var b := _level_button(row, "Difficulty_" + id, Loc.t(str(level["name"])))
		b.toggle_mode = true
		b.set_pressed_no_signal(id == levels.level)
		b.disabled = levels.rank(id) > levels.rank(levels.level)
		b.tooltip_text = str(level["line"])
		b.pressed.connect(func() -> void: _show_levels("" if id == levels.level else id); _focus_level.call_deferred())


func _level_button(row: HBoxContainer, node_name: String, words: String) -> Button:
	var b := Button.new()
	b.name = node_name
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.text = words
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b)
	return b


## The row is rebuilt under the player's focus, so it goes to the level in use.
func _focus_level() -> void:
	for id: String in ["DifficultyKeep", "Difficulty_" + sim.difficulty.level]:
		var b := _level_box.find_child(id, true, false) as Button
		if b != null and b.is_inside_tree():
			b.grab_focus()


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


func _add_graphics_presets() -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	_box.add_child(header)
	var lbl := Label.new()
	lbl.text = "Preset"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(lbl)
	_preset_status = Label.new()
	_preset_status.name = "GraphicsPresetStatus"
	_preset_status.text = "Custom"
	_preset_status.visible = false
	header.add_child(_preset_status)

	var row := HBoxContainer.new()
	row.name = "GraphicsPresets"
	row.add_theme_constant_override("separation", 8)
	_box.add_child(row)
	for spec: Array in [["low", "Low"], ["medium", "Medium"], ["high", "High"]]:
		var pid: String = str(spec[0])
		var b := Button.new()
		b.name = "Preset_" + pid
		b.text = str(spec[1])
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			if _syncing_ui:
				return
			_settings.call("apply_graphics_preset", pid)
			_sync_graphics_controls()
		)
		row.add_child(b)
		_preset_btns[pid] = b


func _add_resolution_scale_row() -> void:
	var row := HBoxContainer.new()
	row.name = "ResolutionScaleRow"
	row.add_theme_constant_override("separation", 8)
	_box.add_child(row)
	var lbl := Label.new()
	lbl.text = "3D resolution"
	lbl.custom_minimum_size = Vector2(130, 0)
	row.add_child(lbl)
	for s: float in [0.75, 0.85, 1.0]:
		var pct := int(round(s * 100.0))
		var b := Button.new()
		b.name = "ResScale_%d" % pct
		b.text = "%d%%" % pct
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			if _syncing_ui:
				return
			_store("video/resolution_scale", s)
			_sync_graphics_controls()
		)
		row.add_child(b)
		_res_btns[pct] = b


func _add_msaa_row() -> void:
	var row := HBoxContainer.new()
	row.name = "MsaaRow"
	row.add_theme_constant_override("separation", 8)
	_box.add_child(row)
	var lbl := Label.new()
	lbl.text = "Anti-aliasing"
	lbl.custom_minimum_size = Vector2(130, 0)
	row.add_child(lbl)
	for spec: Array in [[0, "Off", false], [1, "2x", true], [2, "4x", true]]:
		var lv: int = int(spec[0])
		var b := Button.new()
		b.name = "Msaa_%d" % lv
		b.text = str(spec[1])
		if bool(spec[2]):
			b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			if _syncing_ui:
				return
			_store("video/msaa", lv)
			_sync_graphics_controls()
		)
		row.add_child(b)
		_msaa_btns[lv] = b


func _add_fps_limit_row() -> void:
	var row := HBoxContainer.new()
	row.name = "FpsLimitRow"
	row.add_theme_constant_override("separation", 8)
	_box.add_child(row)
	var lbl := Label.new()
	lbl.text = "FPS limit"
	lbl.custom_minimum_size = Vector2(130, 0)
	row.add_child(lbl)
	for spec: Array in [[30, "30", true], [60, "60", true], [0, "Unlimited", false]]:
		var lim: int = int(spec[0])
		var b := Button.new()
		b.name = "FpsLimit_%d" % lim
		b.text = str(spec[1])
		if bool(spec[2]):
			b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			if _syncing_ui:
				return
			_store("video/fps_limit", lim)
			_sync_graphics_controls()
		)
		row.add_child(b)
		_fps_btns[lim] = b


func _add_video_check(text: String, key: String, node_name: String) -> CheckButton:
	var cb := _add_check(text, bool(_read(key)), func(on: bool) -> void:
		if _syncing_ui:
			return
		_store(key, on)
		_sync_graphics_controls()
	)
	cb.name = node_name
	_video_checks[key] = cb
	return cb


func _sync_graphics_controls() -> void:
	_syncing_ui = true
	var quality := str(_settings.call("get_effects_quality"))
	for pid: Variant in _preset_btns.keys():
		var b := _preset_btns[pid] as Button
		if b != null and is_instance_valid(b):
			b.button_pressed = (str(pid) == quality)
	if _preset_status != null and is_instance_valid(_preset_status):
		_preset_status.visible = (quality == "custom")
	var cur_pct := int(round(float(_read("video/resolution_scale")) * 100.0))
	for pct: Variant in _res_btns.keys():
		var b := _res_btns[pct] as Button
		if b != null and is_instance_valid(b):
			b.button_pressed = (int(pct) == cur_pct)
	var cur_msaa := int(_read("video/msaa"))
	for lv: Variant in _msaa_btns.keys():
		var b := _msaa_btns[lv] as Button
		if b != null and is_instance_valid(b):
			b.button_pressed = (int(lv) == cur_msaa)
	var cur_fps := int(_read("video/fps_limit"))
	for lim: Variant in _fps_btns.keys():
		var b := _fps_btns[lim] as Button
		if b != null and is_instance_valid(b):
			b.button_pressed = (int(lim) == cur_fps)
	for key: Variant in _video_checks.keys():
		var cb := _video_checks[key] as CheckButton
		if cb != null and is_instance_valid(cb):
			cb.button_pressed = bool(_read(str(key)))
	_syncing_ui = false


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

class_name FishingHUD
extends Control
## Fishing HUD (PLAN §7.8): day clock, catch counter, the current lure and its
## tackle bag, cast power with the sweet spot and wind, tension gauge with the
## safe band, stamina, drag and line out, strike flash, net/gaff meter, result
## card with a turntable and the end-of-day summary.

signal auto_fish_pressed
signal end_day_pressed
signal again_pressed
signal return_pressed

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const BODY_FONT := preload("res://ui/fonts/Nunito-600.ttf")
const INK := Color(0.07, 0.13, 0.17, 0.88)
const PAPER := Color(0.99, 0.96, 0.9)
const DRIFTWOOD := Color(0.80, 0.70, 0.55)
const TRACK := Color(0.15, 0.22, 0.26)
const OUTLINE := Color(0.05, 0.09, 0.12)
const INK_MUTED := Color(0.337, 0.408, 0.424)
const ACCENT_ORANGE := Color(0.949, 0.400, 0.169)
const INSET_BG := Color(0.953, 0.918, 0.843)
const INSET_BORDER := Color(0.835, 0.753, 0.616)
const GRADE_COLORS := {
	"A": Color(0.184, 0.561, 0.384),
	"B": Color(0.18, 0.50, 0.54),
	"C": Color(0.78, 0.54, 0.18),
	"D": Color(0.45, 0.48, 0.50),
}
const ARC_A0: float = -2.4783675 # -142 deg
const ARC_A1: float = -0.6632251 # -38 deg
const ARC_MAX_TENSION: float = 1.2
const DRAG_NAMES: Array[String] = ["Light", "Gentle", "Balanced", "Firm", "Heavy"]

var controller: FishingController
var colorblind: bool = false

var _title: Label
var _season_lbl: Label
var _clock: Label
var _catch_count: Label
var _catch_weight: Label
var _lure_button_card: PanelContainer
var _lure_button: Button
var _lure_swatch: PanelContainer
var _lure_swatch_box: StyleBoxFlat
var _lure_name_lbl: Label
var _lure_count_lbl: Label
var _lure_best_lbl: Label
var _lure_pips: Array[PanelContainer] = []
var _lure_bag: PanelContainer
var _lure_bag_box: VBoxContainer
var _lure_bag_rows: Array[Dictionary] = []
var _controls_bar: HBoxContainer
var _ctrl_chips: Array[Dictionary] = []
var _lure_box_normal: StyleBoxFlat
var _lure_box_selected: StyleBoxFlat
var _lure_box_off: StyleBoxFlat
var _pip_on: StyleBoxFlat
var _pip_off: StyleBoxFlat
var _lure_flash: float = 0.0
var _lure_controller: FishingController
var _built_lure_count: int = -1
var _lure_ui_sig: String = ""
var _lure_ui_updates: int = 0
var _chip_box: StyleBoxFlat
var _chip_accent_box: StyleBoxFlat
var _controls_sig: String = ""
var _controls_hint: Label
var _banner: Label
var _banner_t: float = 0.0
var _auto_btn: Button
var _end_btn: Button
var _card: PanelContainer
var _card_badges_row: HBoxContainer
var _badge_first: PanelContainer
var _badge_record: PanelContainer
var _card_title: Label
var _card_rarity_row: HBoxContainer
var _card_stars: Array[TextureRect] = []
var _card_rarity_lbl: Label
var _card_morph_pill: PanelContainer
var _card_morph_lbl: Label
var _card_weight_lbl: Label
var _card_length_lbl: Label
var _card_grade_box: PanelContainer
var _card_grade_lbl: Label
var _card_handling_lbl: Label
var _card_xp_lbl: Label
var _again_btn: Button
var _summary_shown_ms: int = 0
const SUMMARY_KEY_DELAY_MS := 600
var _again_text: String = "Fish another day"
var _summary_note: String = ""
var _last_summary: CatchResult
var _turntable: Node3D
var _turntable_mesh: MeshInstance3D
var _summary: PanelContainer
var _summary_headline: Label
var _summary_grades_row: HBoxContainer
var _summary_grade_pills: Array[Dictionary] = []
var _sum_casts_lbl: Label
var _sum_strikes_lbl: Label
var _sum_lost_lbl: Label
var _sum_xp_lbl: Label
var _summary_note_lbl: Label
var _flash: float = 0.0
var _time: float = 0.0
var _ring_x_offset: float = 0.0
var _crank_angle: float = 0.0
var _alert_pulse: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var top := PanelContainer.new()
	top.name = "TopLeft"
	top.position = Vector2(16, 14)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 6)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(tv)

	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 10)
	th.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(th)
	_title = _label(th, 18, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var season_pill := _make_pill(Color(0.92, 0.87, 0.77), DRIFTWOOD, 8, 8, 2)
	th.add_child(season_pill)
	_season_lbl = _label(season_pill, 12, true)
	_season_lbl.add_theme_color_override("font_color", Color(0.28, 0.36, 0.39))

	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0, 1)
	div.color = Color(DRIFTWOOD.r, DRIFTWOOD.g, DRIFTWOOD.b, 0.55)
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(div)

	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 12)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(stats)

	var time_col := VBoxContainer.new()
	time_col.add_theme_constant_override("separation", 1)
	time_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.add_child(time_col)
	var time_cap := _label(time_col, 11, false)
	time_cap.text = "Time left"
	time_cap.add_theme_color_override("font_color", INK_MUTED)
	var time_row := HBoxContainer.new()
	time_row.add_theme_constant_override("separation", 5)
	time_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_col.add_child(time_row)
	var clock_ic := TextureRect.new()
	clock_ic.custom_minimum_size = Vector2(15, 15)
	clock_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	clock_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	clock_ic.texture = HudIcons.get_icon("clock")
	clock_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_row.add_child(clock_ic)
	_clock = _label(time_row, 16, true)

	var vsep := VSeparator.new()
	vsep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.add_child(vsep)

	var haul_col := VBoxContainer.new()
	haul_col.add_theme_constant_override("separation", 1)
	haul_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.add_child(haul_col)
	var haul_cap := _label(haul_col, 11, false)
	haul_cap.text = "Haul"
	haul_cap.add_theme_color_override("font_color", INK_MUTED)
	var haul_row := HBoxContainer.new()
	haul_row.add_theme_constant_override("separation", 5)
	haul_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	haul_col.add_child(haul_row)
	var fish_ic := TextureRect.new()
	fish_ic.custom_minimum_size = Vector2(15, 15)
	fish_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fish_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fish_ic.texture = HudIcons.get_icon("fish")
	fish_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	haul_row.add_child(fish_ic)
	_catch_count = _label(haul_row, 16, true)
	_catch_weight = _label(haul_row, 13, false)
	_catch_weight.add_theme_color_override("font_color", INK_MUTED)
	_catch_weight.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

	var right := HBoxContainer.new()
	right.name = "TopRight"
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.offset_left = -390
	right.offset_right = -16
	right.offset_top = 14
	right.alignment = BoxContainer.ALIGNMENT_END
	right.add_theme_constant_override("separation", 8)
	add_child(right)
	_auto_btn = Button.new()
	_auto_btn.text = "Auto-fish the rest (Q)"
	_auto_btn.tooltip_text = "Let the day finish on its own: an average haul, no rare fish."
	_auto_btn.focus_mode = Control.FOCUS_NONE
	_auto_btn.pressed.connect(func() -> void: auto_fish_pressed.emit())
	right.add_child(_auto_btn)
	_end_btn = Button.new()
	_end_btn.text = "End day (Esc)"
	_end_btn.focus_mode = Control.FOCUS_NONE
	_end_btn.pressed.connect(func() -> void: end_day_pressed.emit())
	right.add_child(_end_btn)

	_chip_box = _make_box(INK, Color(DRIFTWOOD.r, DRIFTWOOD.g, DRIFTWOOD.b, 0.45), 10, 9, 5, 1, 2)
	_chip_accent_box = _make_box(INK, Color(1.0, 0.82, 0.35, 0.9), 10, 9, 5, 1, 2)
	_controls_bar = HBoxContainer.new()
	_controls_bar.name = "ControlsBar"
	_controls_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_controls_bar.offset_left = -360
	_controls_bar.offset_right = 360
	_controls_bar.offset_top = -52
	_controls_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_controls_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_controls_bar.offset_bottom = -14
	_controls_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_controls_bar.add_theme_constant_override("separation", 10)
	_controls_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_controls_bar)
	_ctrl_chips.clear()
	for i in 3:
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_theme_stylebox_override("panel", _chip_box)
		chip.visible = false
		_controls_bar.add_child(chip)
		var chip_col := VBoxContainer.new()
		chip_col.add_theme_constant_override("separation", 2)
		chip_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(chip_col)
		var ch := HBoxContainer.new()
		ch.add_theme_constant_override("separation", 7)
		ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip_col.add_child(ch)
		var key_pill := _make_pill(Color(0.965, 0.925, 0.845, 0.96), Color(0.75, 0.65, 0.49), 6, 7, 2, 1, 2)
		ch.add_child(key_pill)
		var key_lbl := _label(key_pill, 12, true)
		key_lbl.add_theme_color_override("font_color", Color(0.11, 0.17, 0.19))
		var action_lbl := _label(ch, 13, true)
		action_lbl.add_theme_color_override("font_color", PAPER)
		var best_pill := _make_pill(Color(1.0, 0.80, 0.30), Color(0.78, 0.54, 0.18), 6, 6, 1)
		ch.add_child(best_pill)
		var best_lbl := _label(best_pill, 11, true)
		best_lbl.text = "Best"
		best_lbl.add_theme_color_override("font_color", Color(0.11, 0.17, 0.19))
		var effect_lbl := _label(chip_col, 11, false)
		effect_lbl.add_theme_color_override("font_color", Color(0.82, 0.86, 0.84))
		_ctrl_chips.append({
			"best_pill": best_pill,
			"effect_lbl": effect_lbl,
			"panel": chip,
			"key_pill": key_pill,
			"key_lbl": key_lbl,
			"action_lbl": action_lbl,
		})

	_controls_hint = Label.new()
	_controls_hint.name = "ControlsHint"
	_controls_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_controls_hint.offset_left = -360
	_controls_hint.offset_right = 360
	_controls_hint.offset_top = -98
	_controls_hint.offset_bottom = -76
	_controls_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_controls_hint.add_theme_font_size_override("font_size", 13)
	_controls_hint.add_theme_color_override("font_color", PAPER)
	_controls_hint.add_theme_color_override("font_outline_color", OUTLINE)
	_controls_hint.add_theme_constant_override("outline_size", 6)
	_controls_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_controls_hint)

	_build_lure_button()
	_build_lure_bag()

	_banner = Label.new()
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_left = -330
	_banner.offset_right = 330
	_banner.offset_top = 92
	_banner.offset_bottom = 132
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_override("font", HEADING_FONT)
	_banner.add_theme_font_size_override("font_size", 22)
	_banner.add_theme_color_override("font_outline_color", Color(0.05, 0.09, 0.12))
	_banner.add_theme_constant_override("outline_size", 8)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_banner)

	_build_card()
	_build_summary()
	# Pre-warm HUD icons once on load so the first fight/result frame stays hitch-free.
	HudIcons.get_icon("star", Color.WHITE)
	HudIcons.get_icon("fish", PAPER)
	HudIcons.get_icon("fish", _good_color())
	HudIcons.get_icon("clock")
	HudIcons.get_icon("fish")


func setup(p_controller: FishingController) -> void:
	controller = p_controller
	if controller.message.is_connected(show_message):
		return
	controller.message.connect(show_message)
	controller.bite.connect(func(_a: FishAgent) -> void: _flash = 1.0)
	controller.fish_lost.connect(func(reason: String) -> void:
		if reason == "snap" or reason == "fouled":
			_lure_flash = 1.0
	)
	controller.fish_landed.connect(show_result)
	controller.session_completed.connect(show_summary)
	controller.cast_released.connect(func(_from: Vector3, _to: Vector3, _power: float) -> void:
		close_lure_bag()
	)
	controller.state_changed.connect(func(s: int) -> void:
		if s != FishingController.State.RESULT:
			_card.visible = false
		if s != FishingController.State.SUMMARY:
			_summary.visible = false
		if s not in [FishingController.State.READ, FishingController.State.CAST, FishingController.State.RETRIEVE, FishingController.State.STRIKE]:
			close_lure_bag())


func reset() -> void:
	_card.visible = false
	_summary.visible = false
	_banner_t = 0.0
	_banner.text = ""
	_ring_x_offset = 0.0
	_crank_angle = 0.0
	_alert_pulse = 0.0
	_controls_sig = ""
	_lure_flash = 0.0
	close_lure_bag()


func show_message(text: String, kind: String) -> void:
	_banner.text = text
	_banner_t = 2.6
	var col := PAPER
	match kind:
		"good":
			col = Color(0.55, 0.95, 0.7) if not colorblind else Color(0.55, 0.8, 1.0)
		"warn":
			col = Color(1.0, 0.82, 0.35)
		"bad":
			col = Color(1.0, 0.5, 0.42) if not colorblind else Color(1.0, 0.65, 0.2)
	_banner.add_theme_color_override("font_color", col)


func _process(delta: float) -> void:
	if controller == null or not visible:
		return
	_time += delta
	_flash = maxf(0.0, _flash - delta * 2.5)
	_lure_flash = maxf(0.0, _lure_flash - delta * 1.8)
	if _lure_button_card != null:
		_lure_button_card.modulate = Color(1.0, 1.0 - 0.45 * _lure_flash, 1.0 - 0.55 * _lure_flash) if _lure_flash > 0.0 else Color.WHITE
	_ensure_lure_ui()
	_refresh_lure_ui()
	if _banner_t > 0.0:
		_banner_t -= delta
		_banner.modulate.a = clampf(_banner_t / 0.4, 0.0, 1.0)
	var c := controller
	var S := FishingController.State
	_title.text = c.title if c.title != "" else _mode_name(c.mode)
	_season_lbl.text = c.season.capitalize()
	var secs := int(ceil(c.remaining))
	_clock.text = "%d:%02d" % [secs / 60, secs % 60]
	if c.remaining < 15.0:
		_clock.add_theme_color_override("font_color", Color(0.85, 0.3, 0.2))
	else:
		_clock.remove_theme_color_override("font_color")
	var n_fish := c.result.catches.size()
	_catch_count.text = "%d fish" % n_fish
	_catch_weight.visible = n_fish > 0
	if n_fish > 0:
		_catch_weight.text = "%.2f kg" % c.result.total_weight_kg()
	var in_fight_ui := c.state in [S.FIGHT, S.LAND]
	var lure_ui_visible := c.state in [S.READ, S.CAST, S.RETRIEVE, S.STRIKE]
	if _lure_button_card != null:
		_lure_button_card.visible = lure_ui_visible
	if not lure_ui_visible:
		close_lure_bag()
	var controls_sig := "%d %s %s %s" % [c.state, c.lure.id(), c.lure.style, c.assists.get("toggle_reel", false)]
	if controls_sig != _controls_sig:
		_controls_sig = controls_sig
		_update_controls_bar(c.state)
	_banner.offset_top = 14 if in_fight_ui else 92
	_banner.offset_bottom = 52 if in_fight_ui else 132
	if in_fight_ui and c.fight != null:
		var target_off := -1.0 if c.fight.direction == FishFight.Dir.LEFT else (1.0 if c.fight.direction == FishFight.Dir.RIGHT else 0.0)
		_ring_x_offset = lerpf(_ring_x_offset, target_off, clampf(delta * 8.0, 0.0, 1.0))
		if c.fight.reeling:
			_crank_angle = fmod(_crank_angle + delta * 6.5, TAU)
		_alert_pulse += delta * 6.0
	else:
		_ring_x_offset = 0.0
	_auto_btn.disabled = c.state == S.SUMMARY
	_end_btn.disabled = c.state == S.SUMMARY
	if _turntable != null and _card.visible and not HudMotion.is_reduced(self):
		_turntable.rotation.y += delta * 1.2
	queue_redraw()


func _update_controls_bar(s: int) -> void:
	var S := FishingController.State
	var items: Array[Dictionary] = []
	match s:
		S.ARRIVE:
			items = [{"key": "", "action": "Reading the water...", "accent": false}]
		S.READ:
			items = [
				{"key": "Mouse / WASD", "action": "Aim", "accent": false},
				{"key": "Hold LMB / Space", "action": "Cast", "accent": false},
			]
		S.RETRIEVE:
			items = _retrieve_items()
		S.STRIKE:
			items = [{"key": "LMB / Space", "action": "Strike now!", "accent": true}]
	_controls_bar.visible = not items.is_empty()
	_controls_hint.visible = s == S.RETRIEVE
	if _controls_hint.visible:
		var lure_data := controller.lure.data
		_controls_hint.text = "Fish bite faster on the style they like. For the %s that is mostly %s." % [
			str(lure_data.get("name", "lure")), str(FishingLure.STYLE_NAMES[FishingLure.best_style(lure_data)])]
	for i in _ctrl_chips.size():
		var chip: Dictionary = _ctrl_chips[i]
		var panel: PanelContainer = chip["panel"]
		if i >= items.size():
			panel.visible = false
			continue
		panel.visible = true
		var item: Dictionary = items[i]
		var key_txt := str(item.get("key", ""))
		var accent := bool(item.get("accent", false))
		panel.add_theme_stylebox_override("panel", _chip_accent_box if accent else _chip_box)
		var kp: PanelContainer = chip["key_pill"]
		kp.visible = key_txt != ""
		(chip["key_lbl"] as Label).text = key_txt
		var act_lbl: Label = chip["action_lbl"]
		act_lbl.text = str(item.get("action", ""))
		act_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35) if accent else PAPER)
		(chip["best_pill"] as Control).visible = bool(item.get("best", false))
		var effect_lbl: Label = chip["effect_lbl"]
		effect_lbl.text = str(item.get("effect", ""))
		effect_lbl.visible = effect_lbl.text != ""


## One chip per retrieve style: the input, its name and what the lure does. The
## style being worked lights up and the lure's best one carries a tag (#135).
func _retrieve_items() -> Array[Dictionary]:
	var toggle := bool(controller.assists.get("toggle_reel", false))
	var specs: Array[Array] = [
		["steady", "Hold LMB / Space", "Reels the lure in, slowly rising"],
		["twitch", "Tap", "Makes the lure dart"],
		["pause", "Let go", "Lets the lure sink deeper"],
	]
	if toggle:
		specs = [
			["steady", "Click LMB / Space", "Keeps reeling the lure in"],
			["twitch", "Click twice fast", "Makes the lure dart"],
			["pause", "Click again", "Stops, so the lure sinks"],
		]
	var items: Array[Dictionary] = []
	for spec in specs:
		var style := str(spec[0])
		items.append({
			"key": spec[1],
			"action": FishingLure.STYLE_NAMES[style],
			"effect": spec[2],
			"accent": controller.lure.style == style,
			"best": FishingLure.best_style(controller.lure.data) == style,
		})
	return items


# --- Lure selector strip ----------------------------------------------------

func _build_lure_button() -> void:
	_lure_box_normal = _make_box(Color(0.97, 0.95, 0.91, 1.0), Color(0.80, 0.70, 0.55, 0.6), 8, 6, 3, 1, 2)
	_lure_box_selected = _make_box(Color(1.0, 0.96, 0.88, 1.0), ACCENT_ORANGE, 8, 6, 3, 2, 2)
	_lure_box_off = _make_box(Color(0.92, 0.90, 0.85, 0.9), Color(0.75, 0.72, 0.66, 0.5), 8, 6, 3, 1, 1)
	_pip_on = StyleBoxFlat.new()
	_pip_on.bg_color = Color(1.0, 0.80, 0.30)
	_pip_on.set_corner_radius_all(2)
	_pip_off = StyleBoxFlat.new()
	_pip_off.bg_color = Color(0.80, 0.70, 0.55, 0.35)
	_pip_off.set_corner_radius_all(2)

	_lure_button_card = PanelContainer.new()
	_lure_button_card.name = "LureButtonCard"
	_lure_button_card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_lure_button_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_lure_button_card.offset_left = 16
	_lure_button_card.offset_right = 236
	_lure_button_card.offset_top = -62
	_lure_button_card.offset_bottom = -14
	_lure_button_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_lure_button_card.add_theme_stylebox_override("panel", _make_box(INK, Color(DRIFTWOOD.r, DRIFTWOOD.g, DRIFTWOOD.b, 0.45), 8, 8, 5, 1, 2))
	_lure_button_card.visible = false
	add_child(_lure_button_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lure_button_card.add_child(col)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 5)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top)
	_lure_swatch = PanelContainer.new()
	_lure_swatch.custom_minimum_size = Vector2(12, 12)
	_lure_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_lure_swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lure_swatch_box = StyleBoxFlat.new()
	_lure_swatch_box.bg_color = Color(0.85, 0.87, 0.89)
	_lure_swatch_box.border_color = Color(0.40, 0.35, 0.28)
	_lure_swatch_box.set_border_width_all(1)
	_lure_swatch_box.set_corner_radius_all(4)
	_lure_swatch.add_theme_stylebox_override("panel", _lure_swatch_box)
	top.add_child(_lure_swatch)
	_lure_name_lbl = _label(top, 12, true)
	_lure_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lure_name_lbl.add_theme_color_override("font_color", PAPER)
	_lure_name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_lure_count_lbl = _label(top, 10, true)
	_lure_count_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.58))

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 4)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(bottom)
	var bag_icon := TextureRect.new()
	bag_icon.texture = HudIcons.get_icon("bag", PAPER)
	bag_icon.custom_minimum_size = Vector2(13, 13)
	bag_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bag_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bag_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(bag_icon)
	_lure_best_lbl = _label(bottom, 10, false)
	_lure_best_lbl.add_theme_color_override("font_color", Color(0.82, 0.86, 0.84))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(spacer)
	_lure_pips.clear()
	for _i in 5:
		var pip := PanelContainer.new()
		pip.custom_minimum_size = Vector2(5, 8)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip.add_theme_stylebox_override("panel", _pip_off)
		bottom.add_child(pip)
		_lure_pips.append(pip)
	var tab_pill := _make_pill(Color(0.965, 0.925, 0.845, 0.96), Color(0.75, 0.65, 0.49), 5, 5, 1, 1, 1)
	bottom.add_child(tab_pill)
	var tab_lbl := _label(tab_pill, 9, true)
	tab_lbl.text = "Tab"
	tab_lbl.add_theme_color_override("font_color", Color(0.11, 0.17, 0.19))

	_lure_button = Button.new()
	_lure_button.name = "LureButton"
	_lure_button.flat = true
	_lure_button.text = ""
	_lure_button.focus_mode = Control.FOCUS_NONE
	_lure_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_lure_button.tooltip_text = "Tackle bag (Tab)"
	_lure_button.pressed.connect(toggle_lure_bag)
	_lure_button_card.add_child(_lure_button)


func _build_lure_bag() -> void:
	_lure_bag = PanelContainer.new()
	_lure_bag.name = "LureBag"
	_lure_bag.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_lure_bag.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_lure_bag.offset_left = 16
	_lure_bag.offset_right = 366
	_lure_bag.offset_top = -450
	_lure_bag.offset_bottom = -70
	_lure_bag.mouse_filter = Control.MOUSE_FILTER_STOP
	_lure_bag.visible = false
	add_child(_lure_bag)
	_lure_bag_box = VBoxContainer.new()
	_lure_bag_box.add_theme_constant_override("separation", 5)
	_lure_bag_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lure_bag.add_child(_lure_bag_box)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	_lure_bag_box.add_child(title_row)
	var bag_icon := TextureRect.new()
	bag_icon.texture = HudIcons.get_icon("bag")
	bag_icon.custom_minimum_size = Vector2(18, 18)
	bag_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bag_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title_row.add_child(bag_icon)
	var title := _label(title_row, 16, true)
	title.text = "Tackle bag"
	title.add_theme_color_override("font_color", ACCENT_ORANGE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := Button.new()
	close.icon = HudIcons.get_icon("close")
	close.flat = true
	close.focus_mode = Control.FOCUS_NONE
	close.tooltip_text = "Close (Tab)"
	close.pressed.connect(close_lure_bag)
	title_row.add_child(close)

	var rows := VBoxContainer.new()
	rows.name = "LureBagRows"
	rows.add_theme_constant_override("separation", 2)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lure_bag_box.add_child(rows)
	var footer := _label(_lure_bag_box, 10, false)
	footer.text = "1-7 select. Tab close."
	footer.add_theme_color_override("font_color", INK_MUTED)


func _ensure_lure_ui() -> void:
	if controller == null:
		return
	var total := controller.lures.size()
	if controller == _lure_controller and total == _built_lure_count:
		return
	_lure_controller = controller
	_built_lure_count = total
	_rebuild_lure_bag()


func _rebuild_lure_bag() -> void:
	var rows := _lure_bag_box.get_node_or_null("LureBagRows")
	if rows == null:
		return
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	_lure_bag_rows.clear()
	_lure_ui_sig = ""
	var lures: Array[Dictionary] = controller.lures
	if lures.is_empty():
		lures = controller.available_lures()
	for lure in lures:
		var lure_id := str(lure.get("id", ""))
		if lure_id == "":
			continue
		var row := PanelContainer.new()
		row.name = "LureBagRowCard_%s" % lure_id
		row.custom_minimum_size = Vector2(0, 40)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_stylebox_override("panel", _lure_box_normal)
		rows.add_child(row)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(col)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 5)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(top)
		var key_pill := _make_pill(Color(0.965, 0.925, 0.845, 0.96), Color(0.75, 0.65, 0.49), 5, 4, 1, 1, 1)
		top.add_child(key_pill)
		var key_lbl := _label(key_pill, 10, true)
		key_lbl.add_theme_color_override("font_color", Color(0.11, 0.17, 0.19))
		var swatch := PanelContainer.new()
		swatch.custom_minimum_size = Vector2(10, 10)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var swatch_style := StyleBoxFlat.new()
		swatch_style.bg_color = Color.html(str(lure.get("color", "#d9dee2")))
		swatch_style.border_color = swatch_style.bg_color.darkened(0.4)
		swatch_style.set_border_width_all(1)
		swatch_style.set_corner_radius_all(4)
		swatch.add_theme_stylebox_override("panel", swatch_style)
		top.add_child(swatch)
		var name_lbl := _label(top, 11, true)
		name_lbl.text = str(lure.get("name", lure_id))
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var count_lbl := _label(top, 10, true)
		count_lbl.add_theme_color_override("font_color", INK_MUTED)

		var bottom := HBoxContainer.new()
		bottom.add_theme_constant_override("separation", 4)
		bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(bottom)
		var meta := _label(bottom, 10, false)
		meta.text = "%s, %s" % [FishingLure.best_label(lure), str(lure.get("depth", "shallow"))]
		meta.add_theme_color_override("font_color", INK_MUTED)
		meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pips := HBoxContainer.new()
		pips.add_theme_constant_override("separation", 2)
		pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bottom.add_child(pips)
		var pip_nodes: Array[PanelContainer] = []
		for _i in 5:
			var pip := PanelContainer.new()
			pip.custom_minimum_size = Vector2(4, 7)
			pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pip.add_theme_stylebox_override("panel", _pip_off)
			pips.add_child(pip)
			pip_nodes.append(pip)

		var hit := Button.new()
		hit.name = "LureBagRow_%s" % lure_id
		hit.flat = true
		hit.text = ""
		hit.focus_mode = Control.FOCUS_NONE
		hit.mouse_filter = Control.MOUSE_FILTER_STOP
		hit.tooltip_text = str(lure.get("description", ""))
		hit.pressed.connect(func() -> void: _on_bag_row(lure_id))
		row.add_child(hit)
		_lure_bag_rows.append({
			"id": lure_id,
			"bait": bool(lure.get("bait", false)),
			"row": row,
			"hit": hit,
			"key_lbl": key_lbl,
			"name_lbl": name_lbl,
			"count_lbl": count_lbl,
			"meta_lbl": meta,
			"pips": pip_nodes,
			"pip_count": pip_nodes.size(),
		})


func _on_bag_row(lure_id: String) -> void:
	if choose_lure(lure_id):
		close_lure_bag()



func _refresh_lure_ui() -> void:
	if _lure_button_card == null or controller == null:
		return
	var S := FishingController.State
	var show := controller.state in [S.READ, S.CAST, S.RETRIEVE, S.STRIKE]
	_lure_button_card.visible = show
	if not show:
		close_lure_bag()
		return
	var sig := _lure_ui_signature()
	if sig == _lure_ui_sig:
		return
	_lure_ui_sig = sig
	_lure_ui_updates += 1

	var available: Array[Dictionary] = controller.available_lures()
	var available_ids: Array[String] = []
	for lure in available:
		available_ids.append(str(lure.get("id", "")))
	var current := controller.lure
	var current_id := current.id() if current != null else ""
	var empty := available.is_empty()
	var name_text := "Out of lures"
	var count_text := "Bare spoon"
	var swatch_col := Color(0.85, 0.87, 0.89)
	var wear := 0.0
	if not empty and current != null:
		name_text = str(current.data.get("name", current_id))
		var count := controller.lure_count(current_id)
		count_text = "—" if count < 0 else ("x%d" % count)
		if current.is_bait():
			var quality := controller.bait_quality()
			count_text = "%s %d" % [quality.to_upper(), count] if quality != "" and count > 0 else "0"
		swatch_col = Color.html(str(current.data.get("color", "#d9dee2")))
		wear = current.wear
	_lure_name_lbl.text = name_text
	_lure_count_lbl.text = count_text
	_lure_best_lbl.text = FishingLure.best_label(current.data) if current != null else ""
	_lure_swatch_box.bg_color = swatch_col
	_lure_swatch_box.border_color = swatch_col.darkened(0.4)
	var filled := int(round(clampf(wear, 0.0, 1.0) * 5.0))
	for i in _lure_pips.size():
		_lure_pips[i].add_theme_stylebox_override("panel", _pip_on if i < filled else _pip_off)
	_lure_button.tooltip_text = "Tackle bag (Tab): %s" % name_text

	var styles := {
		"normal": _lure_box_normal,
		"selected": _lure_box_selected,
		"off": _lure_box_off,
	}
	for meta in _lure_bag_rows:
		var lure_id := str(meta["id"])
		var count := controller.lure_count(lure_id)
		var is_bait := bool(meta["bait"])
		var on := count != 0
		var selected := lure_id == current_id
		var key_index := available_ids.find(lure_id)
		var key_text := str(key_index + 1) if key_index >= 0 else "-"
		var row_count := "—" if count < 0 else ("0" if count == 0 else ("x%d" % count))
		if is_bait:
			var quality := controller.bait_quality()
			row_count = "%s %d" % [quality.to_upper(), count] if quality != "" and count > 0 else "0"
		var row_wear := float(controller.tackle_wear.get(lure_id, 0.0))
		if selected and controller.lure != null and not is_bait:
			row_wear = controller.lure.wear
		var style_key := "selected" if selected else ("normal" if on else "off")
		var row := meta["row"] as PanelContainer
		var hit := meta["hit"] as Button
		row.add_theme_stylebox_override("panel", styles[style_key])
		hit.disabled = not on
		hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if on else Control.CURSOR_ARROW
		hit.tooltip_text = "%s. %s" % [
			str((meta["name_lbl"] as Label).text),
			"Press %s to select." % key_text if on else "Out of stock.",
		]
		var fg := Color(0.11, 0.17, 0.19) if on else INK_MUTED
		(meta["key_lbl"] as Label).text = key_text
		(meta["name_lbl"] as Label).add_theme_color_override("font_color", fg)
		(meta["count_lbl"] as Label).text = row_count if on else "Out of stock"
		(meta["count_lbl"] as Label).add_theme_color_override("font_color", fg)
		var pips: Array = meta["pips"]
		var row_filled := int(round(clampf(row_wear, 0.0, 1.0) * 5.0))
		for i in pips.size():
			(pips[i] as PanelContainer).add_theme_stylebox_override("panel", _pip_on if i < row_filled else _pip_off)
		row.set_meta("lure_id", lure_id)
		row.set_meta("available", on)
		row.set_meta("selected", selected)
		row.set_meta("count_text", row_count if on else "Out of stock")
		row.set_meta("key", key_text)
		row.set_meta("wear", row_wear)
		row.set_meta("pip_count", int(meta.get("pip_count", 0)))
		hit.set_meta("lure_id", lure_id)
		hit.set_meta("available", on)
		hit.set_meta("selected", selected)


func _lure_ui_signature() -> String:
	var parts: Array[String] = [
		str(controller.state),
		str(_built_lure_count),
		str(controller.bait_cut),
		str(controller.bait_live),
		controller.bait_quality(),
		controller.lure.id() if controller.lure != null else "",
		"%.3f" % controller.lure.wear if controller.lure != null else "",
	]
	for lure in controller.lures:
		var id := str(lure.get("id", ""))
		parts.append("%s:%d:%.3f" % [id, controller.lure_count(id), float(controller.tackle_wear.get(id, 0.0))])
	return "|".join(parts)


## The lure button toggles the parchment bag; Tab does the same from Fishing3D.
func toggle_lure_bag() -> void:
	if controller == null or _lure_bag == null:
		return
	if _lure_bag.visible:
		close_lure_bag()
		return
	var S := FishingController.State
	if controller.state not in [S.READ, S.CAST, S.RETRIEVE, S.STRIKE]:
		return
	_ensure_lure_ui()
	_lure_ui_sig = ""
	_refresh_lure_ui()
	_lure_bag.visible = true
	_lure_bag.modulate.a = 0.0
	create_tween().tween_property(_lure_bag, "modulate:a", 1.0, 0.12)


func close_lure_bag() -> void:
	if _lure_bag != null:
		_lure_bag.visible = false
		_lure_bag.modulate.a = 1.0


## Mouse selection for the bag; the 1-7 keys go through Fishing3D.
func choose_lure(lure_id: String) -> bool:
	if controller == null:
		return false
	var available := controller.available_lures()
	for i in available.size():
		if str(available[i].get("id", "")) == lure_id:
			if controller.select_lure(i):
				close_lure_bag()
				return true
			return false
	return false


func _mode_name(m: String) -> String:
	match m:
		"boat":
			return "Boat"
		"festival":
			return "Festival contest"
	return "Pier"


# --- Gauges -----------------------------------------------------------------

func _draw() -> void:
	if controller == null:
		return
	var c := controller
	var S := FishingController.State
	var sz := size
	if c.state == S.READ:
		_draw_wind(Vector2(sz.x - 90, 120))
		if c.charging:
			_draw_power(Rect2(sz.x * 0.5 - 160, sz.y - 120, 320, 20))
	if c.sonar_tier > 0 and c.state not in [S.ARRIVE, S.RESULT, S.SUMMARY]:
		_draw_sonar(Rect2(22, sz.y - 290, 300, 170))
	if c.state in [S.RETRIEVE, S.STRIKE]:
		_draw_depth(Rect2(sz.x - 62, sz.y * 0.3, 22, sz.y * 0.4))
	if c.state in [S.FIGHT, S.LAND] and c.fight != null:
		_draw_fight(sz)
		if c.fight.inked > 0.0:
			_draw_ink(c.fight.inked / FishFight.INK_TIME)
	if c.state == S.LAND:
		_draw_land(Rect2(sz.x * 0.5 - 180, sz.y * 0.62, 360, 26))
	if _flash > 0.0:
		var col := Color(1.0, 0.85, 0.3, _flash * 0.35)
		draw_rect(Rect2(Vector2.ZERO, sz), col, false, 18.0 * _flash)
		draw_string(HEADING_FONT, Vector2(sz.x * 0.5 - 40, sz.y * 0.42), "!", HORIZONTAL_ALIGNMENT_CENTER, 80, int(80 + 30 * _flash), Color(1.0, 0.85, 0.3, _flash))


func _good_color() -> Color:
	return Color(0.3, 0.6, 0.95) if colorblind else Color(0.3, 0.78, 0.5)


func _bad_color() -> Color:
	return Color(0.98, 0.6, 0.12) if colorblind else Color(0.92, 0.32, 0.28)


func _draw_panel(r: Rect2) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = INK
	sb.set_corner_radius_all(8)
	draw_style_box(sb, r.grow(6))


func _draw_pill(r: Rect2, bg: Color, border_col: Color, radius: int, border_w: int = 1, bottom_w: int = 2) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border_col
	sb.border_width_left = border_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = bottom_w
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing_size = 1.2
	draw_style_box(sb, r)


func _draw_text(font: Font, pos: Vector2, text: String, align: HorizontalAlignment, width: float, font_size: int, col: Color, outline_px: int = 0) -> void:
	if outline_px > 0:
		draw_string_outline(font, pos, text, align, width, font_size, outline_px, OUTLINE)
	draw_string(font, pos, text, align, width, font_size, col)


func _arc_dir(norm: float) -> Vector2:
	var a := lerpf(ARC_A0, ARC_A1, clampf(norm, 0.0, 1.0))
	return Vector2(cos(a), sin(a))


func _draw_arc_seg(center: Vector2, radius: float, n0: float, n1: float, width: float, col: Color, cap_ends: bool = false) -> void:
	if n1 <= n0:
		return
	var a0 := lerpf(ARC_A0, ARC_A1, clampf(n0, 0.0, 1.0))
	var a1 := lerpf(ARC_A0, ARC_A1, clampf(n1, 0.0, 1.0))
	var segs := maxi(6, int(ceil((a1 - a0) * 18.0)))
	draw_arc(center, radius, a0, a1, segs, col, width, true)
	if cap_ends:
		var cap_r := width * 0.5
		draw_circle(center + Vector2(cos(a0), sin(a0)) * radius, cap_r, col, true, -1.0, true)
		draw_circle(center + Vector2(cos(a1), sin(a1)) * radius, cap_r, col, true, -1.0, true)


func _draw_chevrons(at: Vector2, dir: Vector2, col: Color, sc: float) -> void:
	var n := dir.normalized()
	var perp := Vector2(-n.y, n.x)
	var arm := 6.5 * sc
	var depth := 5.5 * sc
	var w := 2.8 * sc
	for i in 2:
		var tip := at + n * (float(i) * 7.5 * sc - 3.5 * sc)
		var pts := PackedVector2Array([
			tip - n * depth + perp * arm,
			tip,
			tip - n * depth - perp * arm,
		])
		draw_polyline(pts, Color(OUTLINE.r, OUTLINE.g, OUTLINE.b, 0.75), w + 2.0 * sc, true)
		draw_polyline(pts, col, w, true)


func _draw_power(r: Rect2) -> void:
	var c := controller
	_draw_panel(r)
	draw_rect(r, Color(0.15, 0.22, 0.26))
	draw_rect(Rect2(r.position, Vector2(r.size.x * c.power, r.size.y)), Color(0.98, 0.55, 0.2))
	var sx := r.position.x + r.size.x * c.sweet_power()
	draw_rect(Rect2(sx - 3, r.position.y - 8, 6, r.size.y), PAPER)
	# The lure strip sits above the bar, so keep the charge hint below it.
	draw_string(BODY_FONT, r.position + Vector2(0, r.size.y + 16), "Power — let go at the white marker", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, PAPER)


func _draw_wind(at: Vector2) -> void:
	var w := controller.wind
	_draw_panel(Rect2(at - Vector2(40, 40), Vector2(80, 92)))
	draw_string(BODY_FONT, at + Vector2(-40, -26), "Wind", HORIZONTAL_ALIGNMENT_CENTER, 80, 14, PAPER)
	# Screen space: +x right, +z (out to sea) is up.
	var v := Vector2(w.x, -w.y)
	var len := clampf(v.length() / 2.0, 0.25, 1.0) * 30.0
	if v.length() > 0.05:
		var tip := at + v.normalized() * len
		draw_line(at, tip, PAPER, 3.0)
		var back := -v.normalized() * 8.0
		draw_line(tip, tip + back.rotated(0.5), PAPER, 3.0)
		draw_line(tip, tip + back.rotated(-0.5), PAPER, 3.0)
	draw_string(BODY_FONT, at + Vector2(-40, 44), "%.1f m/s" % w.length(), HORIZONTAL_ALIGNMENT_CENTER, 80, 13, PAPER)


func _draw_depth(r: Rect2) -> void:
	var c := controller
	_draw_panel(r)
	var max_d := 6.0
	var cols := [Color(0.35, 0.68, 0.72), Color(0.18, 0.45, 0.56), Color(0.08, 0.25, 0.36)]
	for i in 3:
		var y0 := r.position.y + r.size.y * (float(i) * 2.0 / max_d)
		draw_rect(Rect2(r.position.x, y0, r.size.x, r.size.y / 3.0), cols[i])
	var limit := r.position.y + r.size.y * clampf(c.lure.max_depth / max_d, 0.0, 1.0)
	draw_rect(Rect2(r.position.x, limit, r.size.x, r.end.y - limit), Color(0.2, 0.17, 0.13))
	var ly := r.position.y + r.size.y * clampf(c.lure.depth() / max_d, 0.0, 1.0)
	draw_rect(Rect2(r.position.x - 6, ly - 3, r.size.x + 12, 6), Color(1.0, 0.8, 0.3))
	draw_string(BODY_FONT, Vector2(r.position.x - 30, r.position.y - 10), "Depth", HORIZONTAL_ALIGNMENT_CENTER, 80, 13, PAPER)


func _draw_fight(sz: Vector2) -> void:
	var f := controller.fight
	var sc := clampf(minf(sz.x / 1280.0, sz.y / 720.0), 0.78, 1.45)
	var cx := sz.x * 0.5
	var good := _good_color()
	var bad := _bad_color()
	var muted := Color(0.75, 0.83, 0.87)

	# Urgent edge highlight during surges or jumps.
	if f.jumping:
		draw_rect(Rect2(Vector2.ZERO, sz), Color(1.0, 0.76, 0.22, 0.16 + 0.08 * sin(_alert_pulse)), false, 16.0 * sc)
	elif f.surging:
		draw_rect(Rect2(Vector2.ZERO, sz), Color(bad.r, bad.g, bad.b, 0.18 + 0.10 * sin(_alert_pulse * 1.4)), false, 18.0 * sc)

	# --- 1. Curved overhead tension arc ---------------------------------------
	var arc_top_y := 72.0 * sc
	var radius := 214.0 * sc
	var center := Vector2(cx, arc_top_y + radius)
	_draw_arc_seg(center, radius, 0.0, 1.0, 34.0 * sc, Color(DRIFTWOOD.r, DRIFTWOOD.g, DRIFTWOOD.b, 0.42), true)
	_draw_arc_seg(center, radius, 0.0, 1.0, 30.0 * sc, INK, true)
	_draw_arc_seg(center, radius, 0.0, 1.0, 19.0 * sc, TRACK, true)

	# Slack & snap danger zones
	_draw_arc_seg(center, radius, 0.0, FishFight.SLACK_LEVEL / ARC_MAX_TENSION, 19.0 * sc, Color(0.50, 0.66, 0.76, 0.35), false)
	_draw_arc_seg(center, radius, 1.0 / ARC_MAX_TENSION, 1.0, 19.0 * sc, bad.darkened(0.15), false)

	# Dynamic green sweet-spot band (scales with fish rarity & weight)
	var b0 := clampf(f.safe_band.x / ARC_MAX_TENSION, 0.0, 1.0)
	var b1 := clampf(f.safe_band.y / ARC_MAX_TENSION, b0, 1.0)
	_draw_arc_seg(center, radius, b0, b1, 25.0 * sc, Color(good.r, good.g, good.b, 0.25), false)
	_draw_arc_seg(center, radius, b0, b1, 19.0 * sc, good, false)
	for bn: float in [b0, b1]:
		var b_dir := _arc_dir(bn)
		draw_line(center + b_dir * (radius - 12.0 * sc), center + b_dir * (radius + 12.0 * sc), PAPER, 2.4 * sc, true)

	# Live tension fill sweep
	var t_norm := clampf(f.tension / ARC_MAX_TENSION, 0.005, 1.0)
	var over_band := f.tension > f.safe_band.y
	var fill_col := bad.lightened(0.1) if over_band else Color(PAPER.r, PAPER.g, PAPER.b, 0.52)
	_draw_arc_seg(center, radius, 0.005, t_norm, 6.0 * sc, fill_col, false)

	# Fine tick marks along arc (10 = 1.0 snap threshold)
	for i in range(1, 12):
		var tn := float(i) / 12.0
		var is_snap := i == 10
		var t_dir := _arc_dir(tn)
		var r_in := radius - (11.5 if is_snap else 7.5) * sc
		var r_out := radius + (11.5 if is_snap else 7.5) * sc
		var t_col := Color(1.0, 0.85, 0.82) if is_snap else Color(PAPER.r, PAPER.g, PAPER.b, 0.26)
		draw_line(center + t_dir * r_in, center + t_dir * r_out, t_col, (2.4 if is_snap else 1.2) * sc, true)

	# Gold sweet-spot pinch arrows when inside band and countering a side run
	if f.in_band() and f.is_side_run() and f.rod_against() > 0.3:
		var m_dir := _arc_dir((b0 + b1) * 0.5)
		var m_tan := Vector2(-m_dir.y, m_dir.x)
		var a_col := Color(1.0, 0.85, 0.38)
		var p_out := center + m_dir * (radius + 16.5 * sc)
		draw_colored_polygon(PackedVector2Array([p_out, p_out + m_dir * (7.5 * sc) - m_tan * (4.5 * sc), p_out + m_dir * (7.5 * sc) + m_tan * (4.5 * sc)]), a_col)
		var p_in := center + m_dir * (radius - 16.5 * sc)
		draw_colored_polygon(PackedVector2Array([p_in, p_in - m_dir * (7.5 * sc) - m_tan * (4.5 * sc), p_in - m_dir * (7.5 * sc) + m_tan * (4.5 * sc)]), a_col)

	# Tension pointer needle
	var n_dir := _arc_dir(t_norm)
	draw_line(center + n_dir * (radius - 15.5 * sc), center + n_dir * (radius + 15.5 * sc), PAPER, 4.2 * sc, true)
	var dot_col := good if f.in_band() else (bad if over_band else Color(0.76, 0.84, 0.88))
	draw_circle(center + n_dir * radius, 5.2 * sc, PAPER, true, -1.0, true)
	draw_circle(center + n_dir * radius, 3.4 * sc, dot_col, true, -1.0, true)

	# Slack / Snap tip labels
	var p_left := center + _arc_dir(0.0) * radius
	var p_right := center + _arc_dir(1.0) * radius
	_draw_text(BODY_FONT, Vector2(p_left.x - 40.0 * sc, p_left.y + 34.0 * sc), "Slack", HORIZONTAL_ALIGNMENT_CENTER, 80.0 * sc, int(round(12.0 * sc)), Color(0.88, 0.95, 0.98), 4)
	_draw_text(HEADING_FONT, Vector2(p_right.x - 40.0 * sc, p_right.y + 34.0 * sc), "Snap!", HORIZONTAL_ALIGNMENT_CENTER, 80.0 * sc, int(round(12.0 * sc)), bad.lightened(0.32), 4)

	# --- 2. Urgent state callout pill inside arc hollow ---------------------
	var alert_txt := ""
	var alert_bg := INK
	var alert_border := DRIFTWOOD
	var alert_fg := PAPER
	if f.jumping:
		alert_txt = "JUMP — Release reel!"
		alert_bg = Color(0.92, 0.64, 0.14, 0.96)
		alert_border = Color(1.0, 0.90, 0.62)
		alert_fg = Color(0.10, 0.08, 0.04)
	elif f.surging:
		alert_txt = "SURGE — Ease off!"
		alert_bg = Color(bad.r, bad.g, bad.b, 0.95)
		alert_border = bad.lightened(0.45)
	elif f.direction == FishFight.Dir.DOWN and f.pattern == "diver":
		alert_txt = "DIVE — Keep line taut"
		alert_bg = Color(0.09, 0.24, 0.34, 0.94)
		alert_border = Color(0.42, 0.76, 0.94)
	if alert_txt != "":
		var ap_w := 184.0 * sc
		var ap_h := 26.0 * sc
		var ap_r := Rect2(cx - ap_w * 0.5, arc_top_y + 49.0 * sc, ap_w, ap_h)
		_draw_pill(ap_r, alert_bg, alert_border, int(round(13.0 * sc)))
		_draw_text(HEADING_FONT, Vector2(ap_r.position.x, ap_r.position.y + 17.5 * sc), alert_txt, HORIZONTAL_ALIGNMENT_CENTER, ap_w, int(round(12.0 * sc)), alert_fg)

	# --- 3. Fish stamina ring, directional chevrons & rod counter cue ---------
	var ring_c := Vector2(cx + _ring_x_offset * 66.0 * sc, arc_top_y + 126.0 * sc)
	var badge_r := 29.0 * sc
	draw_circle(ring_c, badge_r, INK, true, -1.0, true)
	draw_arc(ring_c, badge_r, 0.0, TAU, 40, Color(DRIFTWOOD.r, DRIFTWOOD.g, DRIFTWOOD.b, 0.5), 1.6 * sc, true)
	draw_arc(ring_c, 22.0 * sc, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.14), 5.2 * sc, true)
	var stam := clampf(f.stamina, 0.0, 1.0)
	if stam > 0.005:
		draw_arc(ring_c, 22.0 * sc, -PI * 0.5, -PI * 0.5 + TAU * stam, maxi(6, int(ceil(stam * 36.0))), Color(0.95, 0.75, 0.25), 5.2 * sc, true)
	var fish_col := good if f.in_band() else PAPER
	var fish_tex := HudIcons.get_icon("fish", fish_col)
	var icon_sz := 24.0 * sc
	draw_set_transform(ring_c, 0.0, Vector2(-1.0 if f.direction == FishFight.Dir.RIGHT else 1.0, 1.0))
	draw_texture_rect(fish_tex, Rect2(-icon_sz * 0.5, -icon_sz * 0.5, icon_sz, icon_sz), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if f.is_side_run():
		var countered := f.rod_against() > 0.3
		var ch_col := good if countered else Color(1.0, 0.83, 0.42)
		var bob := 0.0 if countered else sin(_alert_pulse) * 3.0 * sc
		var ch_dir := Vector2.LEFT if f.direction == FishFight.Dir.LEFT else Vector2.RIGHT
		_draw_chevrons(ring_c + ch_dir * (42.0 * sc + bob), ch_dir, ch_col, sc)

		var cue_w := 156.0 * sc
		var cue_h := 24.0 * sc
		var cue_r := Rect2(ring_c.x - cue_w * 0.5, ring_c.y + 38.0 * sc, cue_w, cue_h)
		if countered:
			_draw_pill(cue_r, Color(0.08, 0.34, 0.24, 0.92), good, int(round(12.0 * sc)))
			_draw_text(HEADING_FONT, Vector2(cue_r.position.x, cue_r.position.y + 16.5 * sc), "Countered  ×1.8", HORIZONTAL_ALIGNMENT_CENTER, cue_w, int(round(11.5 * sc)), Color(0.90, 1.0, 0.94))
		else:
			var cue_txt := "Lean rod right (D)" if f.direction == FishFight.Dir.LEFT else "Lean rod left (A)"
			_draw_pill(cue_r, INK, Color(1.0, 0.80, 0.36, 0.88), int(round(12.0 * sc)))
			_draw_text(HEADING_FONT, Vector2(cue_r.position.x, cue_r.position.y + 16.5 * sc), cue_txt, HORIZONTAL_ALIGNMENT_CENTER, cue_w, int(round(11.5 * sc)), Color(1.0, 0.88, 0.54))
	elif f.direction == FishFight.Dir.DOWN:
		_draw_chevrons(ring_c + Vector2(0.0, 39.0 * sc + sin(_alert_pulse) * 2.5 * sc), Vector2.DOWN, Color(0.48, 0.84, 1.0), sc)

	# --- 4. Bottom-center tactile Drag / Reel / Line-out deck -----------------
	var deck_y := sz.y - 54.0 * sc
	var hub_r := 39.0 * sc
	var wing_w := 154.0 * sc
	var wing_h := 66.0 * sc
	var gap := 14.0 * sc
	var pad := 11.0 * sc

	# Left wing: Drag 5-step dial
	var left_r := Rect2(cx - hub_r - gap - wing_w, deck_y - wing_h * 0.5, wing_w, wing_h)
	_draw_pill(left_r, INK, Color(DRIFTWOOD.r, DRIFTWOOD.g, DRIFTWOOD.b, 0.45), int(round(12.0 * sc)))
	_draw_text(BODY_FONT, Vector2(left_r.position.x + pad, left_r.position.y + 17.0 * sc), "Drag", HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(11.5 * sc)), muted)
	_draw_text(HEADING_FONT, Vector2(left_r.position.x + pad, left_r.position.y + 17.5 * sc), "Step %d / 5" % f.drag_step, HORIZONTAL_ALIGNMENT_RIGHT, wing_w - pad * 2.0, int(round(12.0 * sc)), PAPER)
	var pip_gap := 4.5 * sc
	var pip_w := (wing_w - pad * 2.0 - pip_gap * 4.0) / 5.0
	var pip_h := 10.0 * sc
	var pip_y := left_r.position.y + 27.0 * sc
	for i in 5:
		var pr := Rect2(left_r.position.x + pad + float(i) * (pip_w + pip_gap), pip_y, pip_w, pip_h)
		var on := i < f.drag_step
		var p_bg := (bad if i == 4 else Color(0.95, 0.75, 0.25)) if on else Color(1.0, 1.0, 1.0, 0.14)
		draw_rect(pr, p_bg)
	var drag_name := DRAG_NAMES[clampi(f.drag_step - 1, 0, DRAG_NAMES.size() - 1)]
	_draw_text(BODY_FONT, Vector2(left_r.position.x + pad, left_r.end.y - 10.0 * sc), "Wheel / W-S", HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(10.0 * sc)), muted)
	_draw_text(BODY_FONT, Vector2(left_r.position.x + pad, left_r.end.y - 10.0 * sc), drag_name, HORIZONTAL_ALIGNMENT_RIGHT, wing_w - pad * 2.0, int(round(10.0 * sc)), muted)

	# Center Reel Hub
	var hub_c := Vector2(cx, deck_y)
	var hub_bg := Color(0.08, 0.26, 0.23, 0.94) if f.reeling else INK
	var hub_ring := good if f.reeling else (Color(0.96, 0.74, 0.22) if f.jumping else DRIFTWOOD)
	draw_circle(hub_c, hub_r, hub_bg, true, -1.0, true)
	draw_arc(hub_c, hub_r, 0.0, TAU, 48, hub_ring, 3.0 * sc, true)
	draw_arc(hub_c, hub_r - 7.0 * sc, 0.0, TAU, 36, Color(PAPER.r, PAPER.g, PAPER.b, 0.16), 1.5 * sc, true)
	var crank_p := hub_c + Vector2(cos(_crank_angle - PI * 0.5), sin(_crank_angle - PI * 0.5)) * (hub_r + 2.5 * sc)
	draw_circle(crank_p, 5.2 * sc, OUTLINE, true, -1.0, true)
	draw_circle(crank_p, 3.6 * sc, Color(0.95, 0.75, 0.25), true, -1.0, true)
	_draw_text(HEADING_FONT, Vector2(hub_c.x - hub_r, hub_c.y + 1.0 * sc), "REELING" if f.reeling else "REEL", HORIZONTAL_ALIGNMENT_CENTER, hub_r * 2.0, int(round(12.0 * sc)), PAPER)
	_draw_text(BODY_FONT, Vector2(hub_c.x - hub_r, hub_c.y + 15.0 * sc), "Hold / Space", HORIZONTAL_ALIGNMENT_CENTER, hub_r * 2.0, int(round(9.5 * sc)), muted)

	# Right wing: Line out & spool bar
	var right_r := Rect2(cx + hub_r + gap, deck_y - wing_h * 0.5, wing_w, wing_h)
	_draw_pill(right_r, INK, Color(DRIFTWOOD.r, DRIFTWOOD.g, DRIFTWOOD.b, 0.45), int(round(12.0 * sc)))
	_draw_text(BODY_FONT, Vector2(right_r.position.x + pad, right_r.position.y + 17.0 * sc), "Line out", HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(11.5 * sc)), muted)
	_draw_text(HEADING_FONT, Vector2(right_r.position.x + pad, right_r.position.y + 17.5 * sc), "%.1f m" % f.line_out, HORIZONTAL_ALIGNMENT_RIGHT, wing_w - pad * 2.0, int(round(12.0 * sc)), PAPER)
	var bar_r := Rect2(right_r.position.x + pad, right_r.position.y + 28.0 * sc, wing_w - pad * 2.0, 8.0 * sc)
	draw_rect(bar_r, Color(1.0, 1.0, 1.0, 0.14))
	var ratio := clampf(f.line_out / maxf(f.capacity, 1.0), 0.0, 1.0)
	var spool_col := bad if ratio > 0.70 else Color(0.38, 0.78, 0.86)
	if ratio > 0.02:
		draw_rect(Rect2(bar_r.position, Vector2(maxf(bar_r.size.y, bar_r.size.x * ratio), bar_r.size.y)), spool_col)
	_draw_text(BODY_FONT, Vector2(right_r.position.x + pad, right_r.end.y - 10.0 * sc), "Land < %.1f m" % FishFight.LAND_DISTANCE, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(10.0 * sc)), muted)
	_draw_text(BODY_FONT, Vector2(right_r.position.x + pad, right_r.end.y - 10.0 * sc), "Max %d m" % int(f.capacity), HORIZONTAL_ALIGNMENT_RIGHT, wing_w - pad * 2.0, int(round(10.0 * sc)), muted)


## Boat sonar: the water column along the aim line (or lure / hooked fish).
## Distance runs left to right, depth top to bottom.
func _draw_sonar(r: Rect2) -> void:
	var c := controller
	_draw_panel(r)
	var title := "Sonar (species, sizes)" if c.sonar_tier >= 3 else ("Sonar (species)" if c.sonar_tier >= 2 else "Sonar")
	draw_string(BODY_FONT, r.position + Vector2(2, 12), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, PAPER)
	var plot := Rect2(r.position + Vector2(0, 20), r.size - Vector2(0, 20))
	var max_d := 6.0
	var range_m := c.sonar_range()
	draw_rect(plot, Color(0.03, 0.1, 0.13))
	# Band lines at 2 m and 4 m
	for d: float in [2.0, 4.0]:
		var y := plot.position.y + plot.size.y * d / max_d
		draw_dashed_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(0.35, 0.6, 0.65, 0.5), 1.0, 5.0)
		draw_string(BODY_FONT, Vector2(plot.position.x + 3, y - 3), "%d m" % int(d), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.6, 0.8, 0.85, 0.8))
	# Seabed
	var bed := PackedVector2Array()
	var floor_d := c.lure.max_depth if c.lure != null else max_d
	for i in 31:
		var t := float(i) / 30.0
		var d := minf(max_d, floor_d + 0.25 * sin(t * 9.0 + 1.3) + 0.15 * sin(t * 23.0))
		bed.append(Vector2(plot.position.x + plot.size.x * t, plot.position.y + plot.size.y * d / max_d))
	bed.append(plot.end)
	bed.append(Vector2(plot.position.x, plot.end.y))
	draw_colored_polygon(bed, Color(0.42, 0.3, 0.16))
	# Fish arcs
	for contact in c.sonar_contacts():
		var x := plot.position.x + plot.size.x * clampf(float(contact["dist"]) / range_m, 0.0, 1.0)
		var y := plot.position.y + plot.size.y * clampf(float(contact["depth"]) / max_d, 0.0, 1.0)
		var rad := clampf(4.0 + float(contact["weight_kg"]) * 2.0, 4.0, 14.0)
		var label := FishPond.sonar_label(contact, c.sonar_tier)
		var col := Color(1.0, 0.85, 0.3)
		if str(label["icon"]) != "":
			col = Color.html(str(contact["color"])).lightened(0.2)
		draw_arc(Vector2(x, y + rad * 0.5), rad, PI * 1.1, PI * 1.9, 10, col, 2.5)
		if str(label["icon"]) != "":
			draw_string(HEADING_FONT, Vector2(x - 5, y - rad * 0.4), str(label["icon"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		if str(label["size"]) != "":
			draw_string(BODY_FONT, Vector2(x + rad * 0.6, y + 4), str(label["size"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, PAPER)
	# Lure
	if c.state in [FishingController.State.RETRIEVE, FishingController.State.STRIKE]:
		var ld := c.lure.distance_to(c.origin)
		var lp := Vector2(plot.position.x + plot.size.x * clampf(ld / range_m, 0.0, 1.0), plot.position.y + plot.size.y * clampf(c.lure.depth() / max_d, 0.0, 1.0))
		draw_circle(lp, 3.5, PAPER)
	draw_string(BODY_FONT, Vector2(plot.end.x - 60, plot.end.y - 4), "%d m" % int(range_m), HORIZONTAL_ALIGNMENT_RIGHT, 56, 11, Color(0.8, 0.9, 0.9, 0.8))


func _draw_land(r: Rect2) -> void:
	var c := controller
	_draw_panel(r)
	draw_rect(r, Color(0.15, 0.22, 0.26))
	var w := c.land_window()
	draw_rect(Rect2(r.position.x + r.size.x * (0.5 - w), r.position.y, r.size.x * w * 2.0, r.size.y), _good_color())
	var mx := r.position.x + r.size.x * c.land_marker()
	draw_rect(Rect2(mx - 3, r.position.y - 6, 6, r.size.y + 12), PAPER)
	_draw_text(HEADING_FONT, r.position + Vector2(0, -12), ("NET IT!" if c.land_kind == "net" else "GAFF IT!"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 18, PAPER, 5)
	_draw_text(BODY_FONT, Vector2(r.position.x, r.end.y + 32), "Click / Space when the marker is in the window", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, PAPER, 4)


func _draw_ink(amount: float) -> void:
	var a := clampf(amount, 0.0, 1.0) * 0.75
	var sz := size
	for i in 7:
		var p := Vector2(sz.x * (0.2 + 0.1 * i), sz.y * (0.35 + 0.08 * sin(float(i) * 2.1)))
		draw_circle(p, 90.0 + 30.0 * sin(float(i)), Color(0.03, 0.03, 0.06, a))


# --- Result card and summary ------------------------------------------------

func _build_card() -> void:
	_card = PanelContainer.new()
	_card.name = "ResultCard"
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_card.offset_left = -205
	_card.offset_right = 205
	_card.offset_top = -205
	_card.offset_bottom = 195
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(v)

	_card_badges_row = HBoxContainer.new()
	_card_badges_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_card_badges_row.add_theme_constant_override("separation", 6)
	_card_badges_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_card_badges_row)
	_badge_first = _make_pill(ACCENT_ORANGE, ACCENT_ORANGE.darkened(0.25), 8, 9, 2, 1, 2)
	var bf_lbl := _label(_badge_first, 11, true)
	bf_lbl.text = "FIRST CATCH"
	bf_lbl.add_theme_color_override("font_color", Color.WHITE)
	_card_badges_row.add_child(_badge_first)
	_badge_record = _make_pill(Color(0.84, 0.58, 0.12), Color(0.64, 0.42, 0.08), 8, 9, 2, 1, 2)
	var br_lbl := _label(_badge_record, 11, true)
	br_lbl.text = "NEW RECORD"
	br_lbl.add_theme_color_override("font_color", Color.WHITE)
	_card_badges_row.add_child(_badge_record)

	_card_title = _label(v, 24, true)
	_card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_rarity_row = HBoxContainer.new()
	_card_rarity_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_card_rarity_row.add_theme_constant_override("separation", 4)
	_card_rarity_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_card_rarity_row)
	_card_stars.clear()
	for i in 5:
		var star := TextureRect.new()
		star.custom_minimum_size = Vector2(16, 16)
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card_rarity_row.add_child(star)
		_card_stars.append(star)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(3, 0)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_rarity_row.add_child(spacer)
	_card_rarity_lbl = _label(_card_rarity_row, 15, true)
	_card_morph_pill = _make_pill(Color(0.92, 0.87, 0.77), DRIFTWOOD, 7, 8, 2)
	_card_morph_lbl = _label(_card_morph_pill, 12, true)
	_card_morph_lbl.add_theme_color_override("font_color", Color(0.28, 0.36, 0.39))
	_card_rarity_row.add_child(_card_morph_pill)

	var svc := SubViewportContainer.new()
	svc.custom_minimum_size = Vector2(360, 124)
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(svc)
	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	sv.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	svc.add_child(sv)
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 0.14, 1.35)
	cam.fov = 35.0
	cam.look_at_from_position(cam.position, Vector3.ZERO, Vector3.UP)
	sv.add_child(cam)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 30, 0)
	light.light_energy = 1.25
	sv.add_child(light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(20, -140, 0)
	fill.light_energy = 0.45
	sv.add_child(fill)
	_turntable = Node3D.new()
	_turntable.rotation.y = 0.45
	sv.add_child(_turntable)
	_turntable_mesh = MeshInstance3D.new()
	_turntable_mesh.name = "TurntableFish"
	var tmat := StandardMaterial3D.new()
	tmat.vertex_color_use_as_albedo = true
	tmat.roughness = 0.86
	tmat.metallic = 0.0
	tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_turntable_mesh.material_override = tmat
	_turntable.add_child(_turntable_mesh)

	var inset := _make_pill(INSET_BG, INSET_BORDER, 10, 12, 8, 1, 2)
	v.add_child(inset)
	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", 10)
	mh.alignment = BoxContainer.ALIGNMENT_CENTER
	mh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inset.add_child(mh)
	_card_weight_lbl = _make_stat_col(mh, "Weight", 17)
	var vs1 := VSeparator.new()
	vs1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mh.add_child(vs1)
	_card_length_lbl = _make_stat_col(mh, "Length", 17)
	var vs2 := VSeparator.new()
	vs2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mh.add_child(vs2)
	var grade_wrap := HBoxContainer.new()
	grade_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grade_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	grade_wrap.add_theme_constant_override("separation", 8)
	grade_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mh.add_child(grade_wrap)
	var grade_cap := _label(grade_wrap, 11, false)
	grade_cap.text = "Grade"
	grade_cap.add_theme_color_override("font_color", INK_MUTED)
	_card_grade_box = _make_pill(GRADE_COLORS["A"], GRADE_COLORS["A"].darkened(0.25), 8, 0, 0, 1, 3)
	_card_grade_box.custom_minimum_size = Vector2(34, 34)
	grade_wrap.add_child(_card_grade_box)
	_card_grade_lbl = _label(_card_grade_box, 19, true)
	_card_grade_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_grade_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_grade_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_grade_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_card_grade_lbl.add_theme_color_override("font_color", Color.WHITE)

	var foot_margin := MarginContainer.new()
	foot_margin.add_theme_constant_override("margin_left", 4)
	foot_margin.add_theme_constant_override("margin_right", 4)
	foot_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(foot_margin)
	var fh := HBoxContainer.new()
	fh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot_margin.add_child(fh)
	var hand_row := HBoxContainer.new()
	hand_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_row.add_theme_constant_override("separation", 6)
	hand_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fh.add_child(hand_row)
	var hand_cap := _label(hand_row, 13, false)
	hand_cap.text = "Handling"
	hand_cap.add_theme_color_override("font_color", INK_MUTED)
	_card_handling_lbl = _label(hand_row, 14, true)
	_card_xp_lbl = _label(fh, 14, true)
	_card_xp_lbl.add_theme_color_override("font_color", ACCENT_ORANGE)

	var hint := _label(v, 12, false)
	hint.text = "Click or press Space to continue"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate.a = 0.72


func show_result(e: Dictionary) -> void:
	var is_first := bool(e.get("is_first", false))
	var is_record := bool(e.get("is_record", false))
	_badge_first.visible = is_first
	_badge_record.visible = is_record
	_card_badges_row.visible = is_first or is_record
	var morph := str(e.get("morph", "normal"))
	var fish_name := str(e.get("species_name", "Fish"))
	_card_title.text = ("%s %s" % [morph.capitalize(), fish_name]) if morph != "normal" and morph != "" else fish_name
	var rarity: String = str(e.get("rarity", "common"))
	var stars: int = clampi(int(SpeciesDB.RARITY_STARS.get(rarity, 1)), 1, 5)
	var r_label: String = str(SpeciesDB.RARITY_LABEL.get(rarity, "Common"))
	var r_col: Color = SpeciesDB.RARITY_COLOR.get(rarity, Color(0.56, 0.66, 0.72))
	var star_tex := HudIcons.get_icon("star", Color.WHITE)
	for i in _card_stars.size():
		var st: TextureRect = _card_stars[i]
		st.visible = i < stars
		if st.visible:
			st.texture = star_tex
			st.modulate = r_col
	_card_rarity_lbl.text = r_label
	_card_rarity_lbl.add_theme_color_override("font_color", r_col.darkened(0.26))
	if bool(e.get("released", false)):
		_card_morph_pill.visible = true
		_card_morph_lbl.text = "Released"
	elif morph != "normal" and morph != "":
		_card_morph_pill.visible = true
		_card_morph_lbl.text = morph.capitalize()
	else:
		_card_morph_pill.visible = false

	_card_weight_lbl.text = "%.2f kg" % float(e.get("weight_kg", 0.0))
	_card_length_lbl.text = "%.1f cm" % float(e.get("length_cm", 0.0))
	var grade := str(e.get("grade", "C"))
	var g_col: Color = GRADE_COLORS.get(grade, GRADE_COLORS["C"])
	_card_grade_box.add_theme_stylebox_override("panel", _make_box(g_col, g_col.darkened(0.25), 8, 0, 0, 1, 3))
	_card_grade_lbl.text = grade
	var handling := float(e.get("handling", 0.0))
	var hpct := int(round(handling * 100.0))
	_card_handling_lbl.text = "%d%%" % hpct
	_card_handling_lbl.add_theme_color_override("font_color", GRADE_COLORS["A"] if hpct >= 80 else Color(0.11, 0.17, 0.19))
	_card_xp_lbl.text = "+%d XP" % int(e.get("xp", 0))

	if _turntable_mesh != null and controller != null and controller.db != null:
		var sp := controller.db.get_by_id(str(e.get("species_id", "")))
		if not sp.is_empty():
			var m := FishMeshBuilder.mesh_for(sp, morph)
			_turntable_mesh.mesh = m
			var aabb := m.get_aabb()
			var max_dim := maxf(0.25, maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z)))
			var fit := 0.88 / max_dim
			_turntable_mesh.scale = Vector3.ONE * fit
			_turntable_mesh.position = -aabb.get_center() * fit
			_turntable.rotation.y = 0.45

	_card.visible = true
	if HudMotion.is_reduced(self):
		_card.scale = Vector2.ONE
	else:
		_card.scale = Vector2(0.85, 0.85)
		_card.pivot_offset = _card.size * 0.5
		create_tween().tween_property(_card, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _build_summary() -> void:
	_summary = PanelContainer.new()
	_summary.name = "Summary"
	_summary.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_summary.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_summary.grow_vertical = Control.GROW_DIRECTION_BOTH
	_summary.offset_left = -245
	_summary.offset_right = 245
	_summary.offset_top = -112
	_summary.offset_bottom = 112
	_summary.visible = false
	add_child(_summary)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_summary.add_child(v)
	var t := _label(v, 22, true)
	t.text = "Fishing day over"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_headline = _label(v, 16, true)
	_summary_headline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_grades_row = HBoxContainer.new()
	_summary_grades_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_summary_grades_row.add_theme_constant_override("separation", 8)
	_summary_grades_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_summary_grades_row)
	_summary_grade_pills.clear()
	for g: String in CatchResult.GRADE_ORDER:
		var g_col: Color = GRADE_COLORS.get(g, GRADE_COLORS["C"])
		var pill := _make_pill(g_col, g_col.darkened(0.25), 8, 10, 3, 1, 2)
		var lbl := _label(pill, 12, true)
		lbl.add_theme_color_override("font_color", Color.WHITE)
		_summary_grades_row.add_child(pill)
		_summary_grade_pills.append({"grade": g, "pill": pill, "label": lbl})

	var stat_box := _make_pill(INSET_BG, INSET_BORDER, 10, 12, 8, 1, 2)
	v.add_child(stat_box)
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 10)
	sh.alignment = BoxContainer.ALIGNMENT_CENTER
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stat_box.add_child(sh)
	_sum_casts_lbl = _make_stat_col(sh, "Casts", 16)
	var sv1 := VSeparator.new()
	sv1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh.add_child(sv1)
	_sum_strikes_lbl = _make_stat_col(sh, "Strikes", 16)
	var sv2 := VSeparator.new()
	sv2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh.add_child(sv2)
	_sum_lost_lbl = _make_stat_col(sh, "Lost", 16)
	var sv3 := VSeparator.new()
	sv3.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh.add_child(sv3)
	_sum_xp_lbl = _make_stat_col(sh, "Owner XP", 16)
	_sum_xp_lbl.add_theme_color_override("font_color", ACCENT_ORANGE)

	_summary_note_lbl = _label(v, 13, false)
	_summary_note_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_note_lbl.add_theme_color_override("font_color", INK_MUTED)
	_summary_note_lbl.visible = false

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 10)
	v.add_child(hb)
	var again := Button.new()
	again.name = "AgainBtn"
	again.text = "Fish another day (Space)"
	again.focus_mode = Control.FOCUS_NONE
	again.pressed.connect(func() -> void: again_pressed.emit())
	hb.add_child(again)
	_again_btn = again
	var back := Button.new()
	back.name = "ReturnBtn"
	back.text = "Back to the harbor (Esc)"
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func() -> void: return_pressed.emit())
	hb.add_child(back)


## Summary-card options set by the host: again_text "" hides the again button;
## note is an extra line under the stats. Can be called before or after show_summary.
func set_summary_options(again_text: String, note: String) -> void:
	_again_text = again_text
	_summary_note = note
	if _again_btn != null:
		_again_btn.text = again_text + " (Space)"
		_again_btn.visible = again_text != ""
	if _last_summary != null and _summary.visible:
		show_summary(_last_summary)


## True once the summary has been up long enough to take keyboard input, so the
## key that ended the day (or dismissed the last card) can't also skip it.
func summary_accepts_keys() -> bool:
	return _summary.visible and Time.get_ticks_msec() - _summary_shown_ms >= SUMMARY_KEY_DELAY_MS


func has_again() -> bool:
	return _again_btn != null and _again_btn.visible


func show_summary(r: CatchResult) -> void:
	if not _summary.visible:
		_summary_shown_ms = Time.get_ticks_msec()
	_last_summary = r
	_card.visible = false
	var hits := 0
	for s in r.strike_log:
		if s >= 0.0:
			hits += 1
	if r.catches.is_empty():
		_summary_headline.text = "No fish landed"
	else:
		var auto_tag := " — Auto-fished" if r.auto_fished else ""
		_summary_headline.text = "Landed %d fish (%.2f kg)%s" % [r.catches.size(), r.total_weight_kg(), auto_tag]
	var gc := r.grade_counts()
	_summary_grades_row.visible = not r.catches.is_empty()
	for gp in _summary_grade_pills:
		var g := str(gp["grade"])
		var cnt := int(gc.get(g, 0))
		(gp["pill"] as PanelContainer).visible = cnt > 0
		(gp["label"] as Label).text = "Grade %s: %d" % [g, cnt]
	_sum_casts_lbl.text = "%d" % r.bait_used
	_sum_strikes_lbl.text = "%d/%d" % [hits, r.strike_log.size()]
	_sum_lost_lbl.text = "%d (%d snap)" % [r.lost_fish, r.line_snaps] if r.line_snaps > 0 else "%d" % r.lost_fish
	_sum_xp_lbl.text = "+%d" % r.total_xp()
	_summary_note_lbl.text = _summary_note
	_summary_note_lbl.visible = _summary_note != ""
	_summary.visible = true


func _make_box(bg: Color, border_col: Color, radius: int, pad_h: float, pad_v: float, border_w: int = 1, bottom_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border_col
	sb.border_width_left = border_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = bottom_w
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing_size = 1.2
	return sb


func _make_pill(bg: Color, border_col: Color, radius: int, pad_h: float, pad_v: float, border_w: int = 1, bottom_w: int = 1) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", _make_box(bg, border_col, radius, pad_h, pad_v, border_w, bottom_w))
	return p


func _make_stat_col(parent: Node, caption: String, val_size: int, centered: bool = true) -> Label:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(col)
	var cap := _label(col, 11, false)
	cap.text = caption
	cap.add_theme_color_override("font_color", INK_MUTED)
	var val := _label(col, val_size, true)
	if centered:
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return val


func _label(parent: Node, font_size: int, heading: bool) -> Label:
	var l := Label.new()
	if heading:
		l.add_theme_font_override("font", HEADING_FONT)
	l.add_theme_font_size_override("font_size", font_size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

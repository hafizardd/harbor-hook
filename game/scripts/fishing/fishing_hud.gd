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
const GOLD := Color(1.0, 0.80, 0.30)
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

## Where the hooked fish is on screen (set by Fishing3D): () -> Vector2 or null.
var fish_point: Callable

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
var _banner_source: String = ""
var _banner_state: int = -1
var _shown_tips: Dictionary = {}
var _active_tip_id: String = ""
var _active_tip_t: float = 0.0
var _fight_tip_lbl: Label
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
var _streak_pop: float = 0.0
var _clue_panel: PanelContainer
var _clue_name: Label
var _clue_verdict_pill: PanelContainer
var _clue_verdict_icon: TextureRect
var _clue_verdict_lbl: Label
var _clue_note: Label
var _clue_rows: Array[Dictionary] = []
var _clue_sig: String = ""
var _lure_luck_lbl: Label
var _bag_gear_lbl: Label
var _badge_clean: PanelContainer
var _badge_clean_lbl: Label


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
	_end_btn.name = "EndDayButton"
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

	_fight_tip_lbl = Label.new()
	_fight_tip_lbl.name = "FightTip"
	_fight_tip_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_fight_tip_lbl.offset_left = -360
	_fight_tip_lbl.offset_right = 360
	_fight_tip_lbl.offset_top = -264
	_fight_tip_lbl.offset_bottom = -242
	_fight_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fight_tip_lbl.add_theme_font_size_override("font_size", 13)
	_fight_tip_lbl.add_theme_color_override("font_color", PAPER)
	_fight_tip_lbl.add_theme_color_override("font_outline_color", OUTLINE)
	_fight_tip_lbl.add_theme_constant_override("outline_size", 6)
	_fight_tip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fight_tip_lbl.visible = false
	add_child(_fight_tip_lbl)

	_build_lure_button()
	_build_lure_bag()
	_build_clue_panel()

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
	controller.fight_event.connect(func(ev: Dictionary) -> void:
		if str(ev["kind"]) == "streak" and not HudMotion.is_reduced(self):
			_streak_pop = 1.0
	)
	controller.fish_landed.connect(show_result)
	controller.session_completed.connect(show_summary)
	controller.cast_released.connect(func(_from: Vector3, _to: Vector3, _power: float) -> void:
		close_lure_bag()
	)
	controller.state_changed.connect(_on_state_changed)


func _on_state_changed(s: int) -> void:
	var S := FishingController.State
	if s != S.RESULT:
		_card.visible = false
	if s != S.SUMMARY:
		_summary.visible = false
	if s not in [S.READ, S.CAST, S.RETRIEVE, S.STRIKE]:
		close_lure_bag()
	# One source of truth for banners: clear stale banners immediately on transitions.
	if s in [S.RESULT, S.SUMMARY, S.STRIKE, S.FIGHT, S.LAND]:
		clear_banner()
	elif s == S.READ and _banner_source in ["land", "fight", "move_warn"]:
		clear_banner()
	_active_tip_id = ""
	_active_tip_t = 0.0


func clear_banner() -> void:
	_banner_t = 0.0
	_banner_source = ""
	_banner_state = -1
	if _banner != null:
		_banner.text = ""
		_banner.modulate.a = 0.0


func banner_text() -> String:
	return _banner.text if _banner != null and _banner_t > 0.0 else ""


func reset() -> void:
	_card.visible = false
	_summary.visible = false
	clear_banner()
	_shown_tips.clear()
	_active_tip_id = ""
	_active_tip_t = 0.0
	_ring_x_offset = 0.0
	_crank_angle = 0.0
	_alert_pulse = 0.0
	_streak_pop = 0.0
	_controls_sig = ""
	_clue_sig = ""
	_lure_flash = 0.0
	if _fight_tip_lbl != null:
		_fight_tip_lbl.visible = false
	close_lure_bag()


func show_message(text: String, kind: String) -> void:
	_banner.text = text
	_banner_t = 2.6
	_banner.modulate.a = 1.0
	_banner_state = int(controller.state) if controller != null else -1
	_banner_source = _classify_banner(text)
	var col := PAPER
	match kind:
		"good":
			col = Color(0.55, 0.95, 0.7) if not colorblind else Color(0.55, 0.8, 1.0)
		"warn":
			col = Color(1.0, 0.82, 0.35)
		"bad":
			col = Color(1.0, 0.5, 0.42) if not colorblind else Color(1.0, 0.65, 0.2)
	_banner.add_theme_color_override("font_color", col)


func _classify_banner(text: String) -> String:
	var low := text.to_lower()
	if low.contains("net it") or low.contains("gaff it") or low.contains("good taps"):
		return "land"
	if low.contains("working loose") or low.contains("keep the rod still") or low.contains("let go") or low.contains("stop reeling"):
		return "move_warn"
	if low.contains("snapped") or low.contains("threw the hook") or low.contains("fouled") or low.contains("tore out") or low.contains("spooled"):
		return "loss"
	if low.contains("fish on") or low.contains("last stand") or low.contains("strikes"):
		return "fight"
	return "info"


func _process(delta: float) -> void:
	if controller == null or not visible:
		return
	_time += delta
	_flash = maxf(0.0, _flash - delta * 2.5)
	_streak_pop = maxf(0.0, _streak_pop - delta * 3.0)
	_lure_flash = maxf(0.0, _lure_flash - delta * 1.8)
	if _lure_button_card != null:
		_lure_button_card.modulate = Color(1.0, 1.0 - 0.45 * _lure_flash, 1.0 - 0.55 * _lure_flash) if _lure_flash > 0.0 else Color.WHITE
	_ensure_lure_ui()
	_refresh_lure_ui()
	if _banner_t > 0.0:
		_banner_t -= delta
		_banner.modulate.a = clampf(_banner_t / 0.4, 0.0, 1.0)
		if _banner_t <= 0.0:
			clear_banner()
	var c := controller
	var S := FishingController.State
	# An active callout or a successful answer supersedes any earlier move warning.
	if c.state == S.FIGHT and c.fight != null and _banner_source == "move_warn":
		if c.fight.current_move() != "" or c.fight.move_result == "good":
			clear_banner()
	elif c.state == S.RESULT or c.state == S.SUMMARY:
		if _banner_t > 0.0 or _banner.text != "":
			clear_banner()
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
	_refresh_clue_panel()
	var controls_sig := "%d %s %s %s %s" % [c.state, c.lure.id(), c.lure.style, c.assists.get("toggle_reel", false), c.charging]
	if controls_sig != _controls_sig:
		_controls_sig = controls_sig
		_update_controls_bar(c.state)
	_update_contextual_tip(delta)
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
		_turntable.rotation.y += delta * 0.65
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
	_controls_hint.visible = s == S.RETRIEVE or (s == S.READ and not controller.charging)
	if s == S.RETRIEVE:
		var lure_data := controller.lure.data
		_controls_hint.text = "Match rhythm to the fish. For the %s that is mostly %s." % [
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


## Picks at most one contextual tip relevant right now. Tips shown long enough
## are marked seen so they never nag forever in the same session.
func contextual_tip() -> Dictionary:
	if controller == null:
		return {}
	var c := controller
	var S := FishingController.State
	if c.state == S.READ and not c.charging:
		if not c.pond.hot_spots.is_empty() and not _shown_tips.has("hot_spot"):
			return {"id": "hot_spot", "text": "Hot spots bubble on the surface: fish bite faster there."}
		if not _shown_tips.has("birds_ripples"):
			for cl in c.pond.clue_points():
				if bool(cl.get("birds", false)) or bool(cl.get("ripples", false)):
					return {"id": "birds_ripples", "text": "Birds and ripples mark shallow schools worth casting beside."}
	elif c.state == S.RETRIEVE:
		if c.lure_in_hot_spot and not _shown_tips.has("in_hot_spot"):
			return {"id": "in_hot_spot", "text": "In the hot spot: fish notice your lure from farther away."}
	elif c.state == S.FIGHT and c.fight != null:
		var f := c.fight
		if (f.slipping > 0.05 or f.time > 1.2) and not _shown_tips.has("drag"):
			return {"id": "drag", "text": "Drag (W/S or Wheel): higher drains faster; lower prevents snaps."}
		if f.in_band() and not _shown_tips.has("streak"):
			return {"id": "streak", "text": "Gold edge builds Clean Streak faster for bonus XP and price."}
	return {}


func _update_contextual_tip(delta: float) -> void:
	if controller == null:
		return
	var S := FishingController.State
	var tip := contextual_tip()
	var tip_id := str(tip.get("id", ""))
	if tip_id != "":
		if tip_id != _active_tip_id:
			_active_tip_id = tip_id
			_active_tip_t = 0.0
		else:
			_active_tip_t += delta
			if _active_tip_t >= 5.5:
				_shown_tips[tip_id] = true
				_active_tip_id = ""
				_active_tip_t = 0.0
				tip = contextual_tip()
				tip_id = str(tip.get("id", ""))
	else:
		if _active_tip_id != "" and _active_tip_t >= 2.5:
			_shown_tips[_active_tip_id] = true
		_active_tip_id = ""
		_active_tip_t = 0.0
	var in_fight := controller.state == S.FIGHT
	if _fight_tip_lbl != null:
		var show_fight_tip := in_fight and tip_id != ""
		_fight_tip_lbl.visible = show_fight_tip
		if show_fight_tip:
			var sc := _fight_scale(size)
			_fight_tip_lbl.offset_top = -232.0 * sc - 30.0
			_fight_tip_lbl.offset_bottom = -232.0 * sc - 8.0
			_fight_tip_lbl.text = str(tip.get("text", ""))
	if controller.state == S.READ and not controller.charging:
		_controls_hint.visible = tip_id != ""
		_controls_hint.text = str(tip.get("text", ""))
	elif controller.state == S.RETRIEVE:
		_controls_hint.visible = true
		if tip_id != "":
			_controls_hint.text = str(tip.get("text", ""))
		else:
			var lure_data := controller.lure.data
			_controls_hint.text = "Match rhythm to the fish. For the %s that is mostly %s." % [
				str(lure_data.get("name", "lure")), str(FishingLure.STYLE_NAMES[FishingLure.best_style(lure_data)])]
	else:
		_controls_hint.visible = false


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
	_lure_button_card.offset_right = 276
	_lure_button_card.offset_top = -66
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
	_lure_luck_lbl = _label(bottom, 10, true)
	_lure_luck_lbl.add_theme_color_override("font_color", GOLD)
	_lure_luck_lbl.visible = false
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
	_bag_gear_lbl = _label(_lure_bag_box, 10, true)
	_bag_gear_lbl.add_theme_color_override("font_color", Color(0.184, 0.561, 0.384))
	_bag_gear_lbl.visible = false
	var footer := _label(_lure_bag_box, 10, false)
	footer.text = "1-7 select. Tab close."
	footer.add_theme_color_override("font_color", INK_MUTED)


## What the fish by the lure (or under the aim) wants, from the Logbook.
func _build_clue_panel() -> void:
	_clue_panel = PanelContainer.new()
	_clue_panel.name = "CluePanel"
	_clue_panel.position = Vector2(16, 116)
	_clue_panel.custom_minimum_size = Vector2(216, 0)
	_clue_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clue_panel.add_theme_stylebox_override("panel", _make_box(INK, Color(DRIFTWOOD.r, DRIFTWOOD.g, DRIFTWOOD.b, 0.45), 10, 10, 7, 1, 2))
	_clue_panel.visible = false
	add_child(_clue_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clue_panel.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	_clue_name = _label(head, 14, true)
	_clue_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clue_name.add_theme_color_override("font_color", PAPER)
	_clue_verdict_pill = _make_pill(Color(0.20, 0.30, 0.34, 0.92), Color(DRIFTWOOD.r, DRIFTWOOD.g, DRIFTWOOD.b, 0.55), 7, 6, 2, 1, 1)
	_clue_verdict_pill.name = "ClueVerdict"
	head.add_child(_clue_verdict_pill)
	var vh := HBoxContainer.new()
	vh.add_theme_constant_override("separation", 4)
	vh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clue_verdict_pill.add_child(vh)
	_clue_verdict_icon = TextureRect.new()
	_clue_verdict_icon.custom_minimum_size = Vector2(11, 11)
	_clue_verdict_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_clue_verdict_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_clue_verdict_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clue_verdict_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vh.add_child(_clue_verdict_icon)
	_clue_verdict_lbl = _label(vh, 10, true)
	_clue_note = _label(col, 12, false)
	_clue_note.custom_minimum_size = Vector2(194, 0)
	_clue_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_clue_rows.clear()
	for i in 5:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(row)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(13, 13)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var text := _label(row, 12, false)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.custom_minimum_size = Vector2(175, 0)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_clue_rows.append({"row": row, "icon": icon, "text": text})


func _refresh_clue_panel() -> void:
	var fish := controller.clue_fish()
	_clue_panel.visible = fish != null
	if fish == null:
		return
	var clues := controller.match_clues(fish)
	var working := controller.state == FishingController.State.RETRIEVE
	var sig := "%s %d %s %s %s" % [fish.id(), fish.mood if working else 9, working, colorblind, clues]
	if sig == _clue_sig:
		return
	_clue_sig = sig
	var known := not clues.is_empty()
	_clue_name.text = str(fish.species.get("name", "Fish")) if known else "Unknown fish"
	_clue_verdict_pill.visible = known
	if known:
		var lure_ok := false
		var style_ok := false
		var depth_ok := false
		for cl in clues:
			var cid := str(cl.get("id", ""))
			if cid == "lure":
				lure_ok = bool(cl["ok"])
			elif cid == "style":
				style_ok = bool(cl["ok"])
			elif cid == "depth":
				depth_ok = bool(cl["ok"])
		var good := _good_color()
		if lure_ok and (not working or (style_ok and depth_ok)):
			_clue_verdict_pill.add_theme_stylebox_override("panel", _make_box(good.darkened(0.42), good, 7, 6, 2, 1, 1))
			_clue_verdict_icon.texture = HudIcons.get_icon("check", Color.WHITE)
			_clue_verdict_lbl.text = "Match"
			_clue_verdict_lbl.add_theme_color_override("font_color", PAPER)
		elif lure_ok:
			_clue_verdict_pill.add_theme_stylebox_override("panel", _make_box(Color(0.32, 0.25, 0.12, 0.94), GOLD, 7, 6, 2, 1, 1))
			_clue_verdict_icon.texture = HudIcons.get_icon("check", GOLD)
			_clue_verdict_lbl.text = "Lure OK"
			_clue_verdict_lbl.add_theme_color_override("font_color", GOLD)
		else:
			_clue_verdict_pill.add_theme_stylebox_override("panel", _make_box(Color(0.24, 0.18, 0.16, 0.94), _bad_color(), 7, 6, 2, 1, 1))
			_clue_verdict_icon.texture = HudIcons.get_icon("ring", _bad_color())
			_clue_verdict_lbl.text = "Switch"
			_clue_verdict_lbl.add_theme_color_override("font_color", PAPER)
	var note := ""
	var note_col := Color(0.82, 0.86, 0.84)
	if working:
		match fish.mood:
			1:
				note = "It likes how you work the lure."
				note_col = Color(0.55, 0.95, 0.7) if not colorblind else Color(0.55, 0.8, 1.0)
			-1:
				note = "Losing interest. Change your rhythm."
				note_col = GOLD
			_:
				note = "Curious about your lure."
	elif not known:
		note = str(fish.species.get("hint", "Catch it to fill its Logbook page."))
	_clue_note.text = note
	_clue_note.visible = note != ""
	_clue_note.add_theme_color_override("font_color", note_col)
	for i in _clue_rows.size():
		var parts := _clue_rows[i]
		(parts["row"] as Control).visible = i < clues.size()
		if i >= clues.size():
			continue
		var ok := bool(clues[i]["ok"])
		var cid := str(clues[i].get("id", ""))
		var prefix := ""
		match cid:
			"lure":
				prefix = "Lure: "
			"style":
				prefix = "Rhythm: "
			"depth":
				prefix = "Depth: "
		(parts["icon"] as TextureRect).texture = HudIcons.get_icon("check", _good_color()) if ok else HudIcons.get_icon("ring", DRIFTWOOD)
		var text: Label = parts["text"]
		text.text = prefix + str(clues[i]["text"])
		text.add_theme_color_override("font_color", PAPER if ok else Color(0.75, 0.83, 0.87))
	_clue_panel.reset_size()
	_clue_panel.reset_size.call_deferred()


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
		count_text = "Inf" if count < 0 else ("x%d" % count)
		if current.is_bait():
			var quality := controller.bait_quality()
			count_text = "%s %d" % [quality.to_upper(), count] if quality != "" and count > 0 else "0"
		swatch_col = Color.html(str(current.data.get("color", "#d9dee2")))
		wear = current.wear
	_lure_name_lbl.text = name_text
	_lure_count_lbl.text = count_text
	_lure_best_lbl.text = FishingLure.best_label(current.data) if current != null else ""
	var luck_pct := int(round((float(controller.gear.get("rare_luck", 1.0)) * float(controller.perks.get("rare_luck", 1.0)) - 1.0) * 100.0))
	if _lure_luck_lbl != null:
		_lure_luck_lbl.visible = luck_pct > 0
		_lure_luck_lbl.text = "Rare +%d%%" % luck_pct
	if _bag_gear_lbl != null:
		_bag_gear_lbl.visible = luck_pct > 0
		_bag_gear_lbl.text = "Gear & perks boost rare odds by +%d%%." % luck_pct
	_lure_swatch_box.bg_color = swatch_col
	_lure_swatch_box.border_color = swatch_col.darkened(0.4)
	var filled := int(round(clampf(wear, 0.0, 1.0) * 5.0))
	for i in _lure_pips.size():
		_lure_pips[i].add_theme_stylebox_override("panel", _pip_on if i < filled else _pip_off)
	var gear_tip := ("  Rare odds +%d%%" % luck_pct) if luck_pct > 0 else ""
	_lure_button.tooltip_text = "Tackle bag (Tab): %s%s" % [name_text, gear_tip]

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
		var row_count := "Inf" if count < 0 else ("0" if count == 0 else ("x%d" % count))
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
		_draw_wind(Vector2(sz.x - 84, 140))
		if c.charging:
			_draw_power(Rect2(sz.x * 0.5 - 160, sz.y - 120, 320, 20))
	if c.sonar_tier > 0 and c.state not in [S.ARRIVE, S.RESULT, S.SUMMARY]:
		_draw_sonar(Rect2(22, sz.y - 290, 300, 170))
	if c.state in [S.RETRIEVE, S.STRIKE]:
		_draw_depth(Rect2(sz.x - 52, sz.y * 0.25, 22, sz.y * 0.44))
	if c.state in [S.FIGHT, S.LAND] and c.fight != null:
		_draw_fight(sz)
		if c.fight.inked > 0.0:
			_draw_ink(c.fight.inked / FishFight.INK_TIME)
	if c.state == S.LAND:
		_draw_land(Rect2(sz.x * 0.5 - 180, sz.y - 232.0 * _fight_scale(sz) - 74.0, 360, 26))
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
	# The perfect-cast window around the marker
	var half := FishingCast.perfect_window(float(c.gear.get("aim_steady", 0.0)))
	var p0 := clampf(c.sweet_power() - half, 0.0, 1.0)
	var p1 := clampf(c.sweet_power() + half, 0.0, 1.0)
	draw_rect(Rect2(r.position.x + r.size.x * p0, r.position.y - 4, r.size.x * (p1 - p0), r.size.y + 8), _good_color())
	var sx := r.position.x + r.size.x * c.sweet_power()
	draw_rect(Rect2(sx - 1.5, r.position.y - 8, 3, r.size.y + 16), PAPER)
	# The lure strip sits above the bar, so keep the charge hint below it.
	_draw_text(BODY_FONT, r.position + Vector2(0, r.size.y + 24), "Let go at the marker for a perfect cast", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, PAPER, 5)


func _draw_wind(at: Vector2) -> void:
	var w := controller.wind
	_draw_panel(Rect2(at - Vector2(40, 40), Vector2(80, 92)))
	draw_string(BODY_FONT, at + Vector2(-40, -26), "Wind", HORIZONTAL_ALIGNMENT_CENTER, 80, 14, PAPER)
	# Screen space: +x right, +z (out to sea) is up.
	var v := Vector2(w.x, -w.y)
	var len := clampf(v.length() / 2.0, 0.55, 1.0) * 30.0
	if v.length() > 0.05:
		var tip := at + v.normalized() * len
		draw_line(at, tip, PAPER, 3.0)
		var back := -v.normalized() * 8.0
		draw_line(tip, tip + back.rotated(0.5), PAPER, 3.0)
		draw_line(tip, tip + back.rotated(-0.5), PAPER, 3.0)
	draw_string(BODY_FONT, at + Vector2(-40, 44), "%.1f m/s" % w.length(), HORIZONTAL_ALIGNMENT_CENTER, 80, 13, PAPER)


func _draw_depth(r: Rect2) -> void:
	var c := controller
	var card := Rect2(r.position.x - 76, r.position.y - 26, r.size.x + 104, r.size.y + 72)
	_draw_panel(card)
	_draw_text(HEADING_FONT, Vector2(card.position.x, r.position.y - 8), "Depth", HORIZONTAL_ALIGNMENT_CENTER, card.size.x, 13, PAPER)
	var max_d := 6.0
	var cols := [Color(0.35, 0.68, 0.72), Color(0.18, 0.45, 0.56), Color(0.08, 0.25, 0.36)]
	var band_names: Array[String] = ["Shallow", "Mid", "Deep"]
	for i in 3:
		var y0 := r.position.y + r.size.y * (float(i) * 2.0 / max_d)
		var bh := r.size.y / 3.0
		draw_rect(Rect2(r.position.x, y0, r.size.x, bh), cols[i])
		var active_band := c.lure.band() == band_names[i].to_lower()
		_draw_text(HEADING_FONT if active_band else BODY_FONT, Vector2(card.position.x + 4, y0 + bh * 0.5 + 4), band_names[i], HORIZONTAL_ALIGNMENT_RIGHT, r.position.x - card.position.x - 10, 11, GOLD if active_band else Color(0.84, 0.90, 0.92))
	# Numeric depth ticks at 0, 2, 4, 6 m
	for d_mark: int in [0, 2, 4, 6]:
		var my := r.position.y + r.size.y * (float(d_mark) / max_d)
		draw_line(Vector2(r.position.x - 3, my), Vector2(r.end.x + 3, my), Color(PAPER.r, PAPER.g, PAPER.b, 0.65), 1.2)
		_draw_text(BODY_FONT, Vector2(r.end.x + 5, my + 4), "%dm" % d_mark, HORIZONTAL_ALIGNMENT_LEFT, 26, 10, Color(0.86, 0.92, 0.94))
	# Seabed limit shaded below max_depth
	var limit := r.position.y + r.size.y * clampf(c.lure.max_depth / max_d, 0.0, 1.0)
	if limit < r.end.y - 1.0:
		draw_rect(Rect2(r.position.x, limit, r.size.x, r.end.y - limit), Color(0.22, 0.17, 0.12, 0.92))
		draw_line(Vector2(r.position.x - 4, limit), Vector2(r.end.x + 4, limit), Color(0.72, 0.58, 0.40), 2.0)
	# Current lure position marker
	var ly := r.position.y + r.size.y * clampf(c.lure.depth() / max_d, 0.0, 1.0)
	draw_rect(Rect2(r.position.x - 6, ly - 3, r.size.x + 12, 6), GOLD)
	_draw_text(HEADING_FONT, Vector2(card.position.x, r.end.y + 16), "%.1f m" % c.lure.depth(), HORIZONTAL_ALIGNMENT_CENTER, card.size.x, 11, GOLD)
	_draw_text(BODY_FONT, Vector2(card.position.x, r.end.y + 30), "Pause sinks", HORIZONTAL_ALIGNMENT_CENTER, card.size.x, 10, Color(0.82, 0.88, 0.90))
	_draw_text(BODY_FONT, Vector2(card.position.x, r.end.y + 42), "Steady rises", HORIZONTAL_ALIGNMENT_CENTER, card.size.x, 10, Color(0.82, 0.88, 0.90))


## The one fight cluster (bottom center): tension arc on top, fish stamina and
## clean streak inside it, then drag, reel and line out. Only warnings sit by the
## fish (_draw_callout).
func _draw_fight(sz: Vector2) -> void:
	var f := controller.fight
	var sc := _fight_scale(sz)
	var cx := sz.x * 0.5
	var bad := _bad_color()

	# Urgent edge highlight during surges, jumps and last stands.
	if f.jumping:
		draw_rect(Rect2(Vector2.ZERO, sz), Color(1.0, 0.76, 0.22, 0.16 + 0.08 * sin(_alert_pulse)), false, 16.0 * sc)
	elif f.surging:
		draw_rect(Rect2(Vector2.ZERO, sz), Color(bad.r, bad.g, bad.b, 0.18 + 0.10 * sin(_alert_pulse * 1.4)), false, 18.0 * sc)
	elif f.last_stand:
		draw_rect(Rect2(Vector2.ZERO, sz), Color(1.0, 0.55, 0.2, 0.12 + 0.05 * sin(_alert_pulse * 0.6)), false, 12.0 * sc)

	_draw_pill(Rect2(cx - 222.0 * sc, sz.y - 232.0 * sc, 444.0 * sc, 224.0 * sc), Color(INK.r, INK.g, INK.b, 0.46), Color(DRIFTWOOD.r, DRIFTWOOD.g, DRIFTWOOD.b, 0.28), int(round(18.0 * sc)))
	_draw_tension_arc(Vector2(cx, sz.y - 14.0 * sc), 200.0 * sc, sc)
	_draw_fish_ring(Vector2(cx + _ring_x_offset * 40.0 * sc, sz.y - 158.0 * sc), sc)
	_draw_streak(Vector2(cx, sz.y - 112.0 * sc), sc)
	_draw_fight_deck(cx, sz.y - 50.0 * sc, sc)
	if controller.state == FishingController.State.FIGHT:
		_draw_callout(sz, sc)


func _fight_scale(sz: Vector2) -> float:
	return clampf(minf(sz.x / 1280.0, sz.y / 720.0), 0.78, 1.45)


func _draw_tension_arc(center: Vector2, radius: float, sc: float) -> void:
	var f := controller.fight
	var good := _good_color()
	var bad := _bad_color()
	_draw_arc_seg(center, radius, 0.0, 1.0, 30.0 * sc, INK, true)
	_draw_arc_seg(center, radius, 0.0, 1.0, 19.0 * sc, TRACK, true)

	# Slack & snap danger zones
	_draw_arc_seg(center, radius, 0.0, FishFight.SLACK_LEVEL / ARC_MAX_TENSION, 19.0 * sc, Color(0.50, 0.66, 0.76, 0.35), false)
	_draw_arc_seg(center, radius, 1.0 / ARC_MAX_TENSION, 1.0, 19.0 * sc, bad.darkened(0.15), false)

	# The safe band, with the gold edge that builds the streak twice as fast
	var b0 := clampf(f.safe_band.x / ARC_MAX_TENSION, 0.0, 1.0)
	var b1 := clampf(f.safe_band.y / ARC_MAX_TENSION, b0, 1.0)
	_draw_arc_seg(center, radius, b0, b1, 25.0 * sc, Color(good.r, good.g, good.b, 0.25), false)
	_draw_arc_seg(center, radius, b0, b1, 19.0 * sc, good, false)
	_draw_arc_seg(center, radius + 7.0 * sc, lerpf(b0, b1, FishFight.STREAK_EDGE), b1, 5.0 * sc, GOLD, false)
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
		var is_snap := i == 10
		var t_dir := _arc_dir(float(i) / 12.0)
		var half := (11.5 if is_snap else 7.5) * sc
		var t_col := Color(1.0, 0.85, 0.82) if is_snap else Color(PAPER.r, PAPER.g, PAPER.b, 0.26)
		draw_line(center + t_dir * (radius - half), center + t_dir * (radius + half), t_col, (2.4 if is_snap else 1.2) * sc, true)

	# Tension pointer needle
	var n_dir := _arc_dir(t_norm)
	draw_line(center + n_dir * (radius - 15.5 * sc), center + n_dir * (radius + 15.5 * sc), PAPER, 4.2 * sc, true)
	var dot_col := good if f.in_band() else (bad if over_band else Color(0.76, 0.84, 0.88))
	draw_circle(center + n_dir * radius, 5.6 * sc, PAPER, true, -1.0, true)
	draw_circle(center + n_dir * radius, 3.8 * sc, dot_col, true, -1.0, true)

	var p_left := center + _arc_dir(0.0) * radius
	var p_right := center + _arc_dir(1.0) * radius
	_draw_text(BODY_FONT, Vector2(p_left.x - 40.0 * sc, p_left.y + 30.0 * sc), "Slack", HORIZONTAL_ALIGNMENT_CENTER, 80.0 * sc, int(round(12.0 * sc)), Color(0.88, 0.95, 0.98), 4)
	_draw_text(HEADING_FONT, Vector2(p_right.x - 40.0 * sc, p_right.y + 30.0 * sc), "Snap!", HORIZONTAL_ALIGNMENT_CENTER, 80.0 * sc, int(round(12.0 * sc)), bad.lightened(0.32), 4)


## The fish and how much fight it has left; it slides to the side it runs to.
func _draw_fish_ring(at: Vector2, sc: float) -> void:
	var f := controller.fight
	draw_circle(at, 25.0 * sc, INK, true, -1.0, true)
	draw_arc(at, 19.0 * sc, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.14), 5.0 * sc, true)
	var stam := clampf(f.stamina, 0.0, 1.0)
	if stam > 0.005:
		var col := Color(1.0, 0.55, 0.2) if f.last_stand else Color(0.95, 0.75, 0.25)
		draw_arc(at, 19.0 * sc, -PI * 0.5, -PI * 0.5 + TAU * stam, maxi(6, int(ceil(stam * 36.0))), col, 5.0 * sc, true)
	var fish_tex := HudIcons.get_icon("fish", _good_color() if f.in_band() else PAPER)
	var icon_sz := 21.0 * sc
	draw_set_transform(at, 0.0, Vector2(-1.0 if f.direction == FishFight.Dir.RIGHT else 1.0, 1.0))
	draw_texture_rect(fish_tex, Rect2(-icon_sz * 0.5, -icon_sz * 0.5, icon_sz, icon_sz), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if f.is_side_run():
		var ch_dir := Vector2.LEFT if f.direction == FishFight.Dir.LEFT else Vector2.RIGHT
		_draw_chevrons(at + ch_dir * 36.0 * sc, ch_dir, _good_color() if f.rod_against() > 0.3 else GOLD, sc * 0.9)


## Clean streak: five pips and the level. It pays XP, price and grade.
func _draw_streak(at: Vector2, sc: float) -> void:
	var f := controller.fight
	var pip := 9.0 * sc
	var gap := 5.0 * sc
	var pips_w := pip * float(FishFight.STREAK_MAX) + gap * float(FishFight.STREAK_MAX - 1)
	var text_w := 44.0 * sc
	var x := at.x - (text_w + pips_w) * 0.5
	_draw_text(BODY_FONT, Vector2(x, at.y + 4.0 * sc), "Clean", HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(12.0 * sc)), GOLD if f.streak > 0 else Color(0.75, 0.83, 0.87), 4)
	for i in FishFight.STREAK_MAX:
		var c := Vector2(x + text_w + pip * 0.5 + float(i) * (pip + gap), at.y)
		var on := i < f.streak
		var r := pip * 0.5 * (1.0 + (0.7 * _streak_pop if on and i == f.streak - 1 else 0.0))
		draw_circle(c, r + 1.5 * sc, OUTLINE, true, -1.0, true)
		draw_circle(c, r, GOLD if on else Color(0.30, 0.38, 0.42), true, -1.0, true)


func _draw_fight_deck(cx: float, deck_y: float, sc: float) -> void:
	var f := controller.fight
	var good := _good_color()
	var bad := _bad_color()
	var muted := Color(0.75, 0.83, 0.87)
	var hub_r := 36.0 * sc
	var wing_w := 154.0 * sc
	var wing_h := 62.0 * sc
	var gap := 12.0 * sc
	var pad := 11.0 * sc

	# Left wing: Drag 5-step dial
	var left_r := Rect2(cx - hub_r - gap - wing_w, deck_y - wing_h * 0.5, wing_w, wing_h)
	_draw_pill(left_r, INK, Color(DRIFTWOOD.r, DRIFTWOOD.g, DRIFTWOOD.b, 0.45), int(round(12.0 * sc)))
	_draw_text(BODY_FONT, Vector2(left_r.position.x + pad, left_r.position.y + 16.0 * sc), "Drag", HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(11.5 * sc)), muted)
	var drag_name := DRAG_NAMES[clampi(f.drag_step - 1, 0, DRAG_NAMES.size() - 1)]
	_draw_text(HEADING_FONT, Vector2(left_r.position.x + pad, left_r.position.y + 16.5 * sc), drag_name, HORIZONTAL_ALIGNMENT_RIGHT, wing_w - pad * 2.0, int(round(12.0 * sc)), PAPER)
	var pip_gap := 4.5 * sc
	var pip_w := (wing_w - pad * 2.0 - pip_gap * 4.0) / 5.0
	for i in 5:
		var pr := Rect2(left_r.position.x + pad + float(i) * (pip_w + pip_gap), left_r.position.y + 25.0 * sc, pip_w, 10.0 * sc)
		var on := i < f.drag_step
		draw_rect(pr, (bad if i == 4 else Color(0.95, 0.75, 0.25)) if on else Color(1.0, 1.0, 1.0, 0.14))
	var slipping := f.slipping > 0.05
	_draw_text(BODY_FONT, Vector2(left_r.position.x + pad, left_r.end.y - 9.0 * sc), "Drag slipping!" if slipping else "Wheel or W / S", HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(10.5 * sc)), GOLD if slipping else muted)

	# Center: the reel. It says what the current move wants from it.
	var hub_c := Vector2(cx, deck_y)
	var want := f.current_move()
	var let_go := want == "jump" or f.jumping
	var hold := want == "dive"
	var label := "REELING" if f.reeling else "REEL"
	var hub_ring := good if f.reeling else DRIFTWOOD
	if let_go:
		label = "LET GO"
		hub_ring = bad if f.reeling else good
	elif hold:
		label = "HOLD"
		hub_ring = good if f.reeling else GOLD
	draw_circle(hub_c, hub_r, Color(0.08, 0.26, 0.23, 0.94) if f.reeling else INK, true, -1.0, true)
	draw_arc(hub_c, hub_r, 0.0, TAU, 48, hub_ring, (5.0 if let_go or hold else 3.0) * sc, true)
	draw_arc(hub_c, hub_r - 7.0 * sc, 0.0, TAU, 36, Color(PAPER.r, PAPER.g, PAPER.b, 0.16), 1.5 * sc, true)
	var crank_p := hub_c + Vector2(cos(_crank_angle - PI * 0.5), sin(_crank_angle - PI * 0.5)) * (hub_r + 2.5 * sc)
	draw_circle(crank_p, 5.2 * sc, OUTLINE, true, -1.0, true)
	draw_circle(crank_p, 3.6 * sc, Color(0.95, 0.75, 0.25), true, -1.0, true)
	var toggle := bool(controller.assists.get("toggle_reel", false))
	var sub_label := "" if let_go else ("Keep reeling" if hold else ("Click" if toggle else "Hold"))
	_draw_text(HEADING_FONT, Vector2(hub_c.x - hub_r, hub_c.y + (6.0 if let_go else 2.0) * sc), label, HORIZONTAL_ALIGNMENT_CENTER, hub_r * 2.0, int(round(12.0 * sc)), PAPER)
	_draw_text(BODY_FONT, Vector2(hub_c.x - hub_r, hub_c.y + 15.0 * sc), sub_label, HORIZONTAL_ALIGNMENT_CENTER, hub_r * 2.0, int(round((9.5 if hold else 10.5) * sc)), muted)

	# Right wing: Line out & spool bar
	var right_r := Rect2(cx + hub_r + gap, deck_y - wing_h * 0.5, wing_w, wing_h)
	_draw_pill(right_r, INK, Color(DRIFTWOOD.r, DRIFTWOOD.g, DRIFTWOOD.b, 0.45), int(round(12.0 * sc)))
	_draw_text(BODY_FONT, Vector2(right_r.position.x + pad, right_r.position.y + 16.0 * sc), "Line out", HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(11.5 * sc)), muted)
	_draw_text(HEADING_FONT, Vector2(right_r.position.x + pad, right_r.position.y + 16.5 * sc), "%.1f m" % f.line_out, HORIZONTAL_ALIGNMENT_RIGHT, wing_w - pad * 2.0, int(round(12.0 * sc)), PAPER)
	var bar_r := Rect2(right_r.position.x + pad, right_r.position.y + 26.0 * sc, wing_w - pad * 2.0, 8.0 * sc)
	draw_rect(bar_r, Color(1.0, 1.0, 1.0, 0.14))
	var ratio := clampf(f.line_out / maxf(f.capacity, 1.0), 0.0, 1.0)
	if ratio > 0.02:
		draw_rect(Rect2(bar_r.position, Vector2(maxf(bar_r.size.y, bar_r.size.x * ratio), bar_r.size.y)), bad if ratio > 0.70 else Color(0.38, 0.78, 0.86))
	_draw_text(BODY_FONT, Vector2(right_r.position.x + pad, right_r.end.y - 9.0 * sc), "Land at %.1f m" % FishFight.LAND_DISTANCE, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(10.5 * sc)), muted)
	_draw_text(BODY_FONT, Vector2(right_r.position.x + pad, right_r.end.y - 9.0 * sc), "Max %d m" % int(f.capacity), HORIZONTAL_ALIGNMENT_RIGHT, wing_w - pad * 2.0, int(round(10.5 * sc)), muted)


## What the fish is doing and the answer to it: {title, answer, dir, state} where
## state is "" (act now), "good" (you are doing it) or "bad". Arrows show where to lean the rod, or where a jump
## or dive goes. Empty: nothing.
func fight_callout() -> Dictionary:
	var f := controller.fight if controller != null else null
	if f == null:
		return {}
	var want := f.current_move()
	if want == "" and f.move_result != "":
		var ok := f.move_result == "good"
		return {"title": "", "answer": "Well played!" if ok else "It got the better of you", "dir": Vector2.ZERO, "state": f.move_result}
	var state := "good" if want != "" and f.answers(want) else ""
	match want:
		"jump":
			return {"title": "It's going to jump" if f.tell != "" else "Jump!", "answer": "Let go of the reel", "dir": Vector2.UP, "state": state}
		"dive":
			return {"title": "It's going to dive" if f.tell != "" else "Dive!", "answer": "Hold the reel", "dir": Vector2.DOWN, "state": state}
		"shake":
			return {"title": "Head shake coming" if f.tell != "" else "Head shake!", "answer": "Keep the rod still", "dir": Vector2.ZERO, "state": state}
		"run":
			var left := f.move_side < 0
			return {"title": "Long run coming" if f.tell != "" else "Long run!", "answer": "Lean right (D)" if left else "Lean left (A)",
				"dir": Vector2.RIGHT if left else Vector2.LEFT, "state": state}
	if f.jumping:
		return {"title": "Jump!", "answer": "Let go of the reel", "dir": Vector2.UP, "state": "" if f.reeling else "good"}
	if f.surging:
		return {"title": "Surge!", "answer": "Ease off", "dir": Vector2.ZERO, "state": "" if f.reeling else "good"}
	if f.is_side_run() and f.rod_against() <= 0.3:
		var run_left := f.direction == FishFight.Dir.LEFT
		return {"title": "", "answer": "Lean right (D)" if run_left else "Lean left (A)", "dir": Vector2.RIGHT if run_left else Vector2.LEFT, "state": ""}
	return {}


## The only thing drawn by the fish: a warning pill with its answer.
func _draw_callout(sz: Vector2, sc: float) -> void:
	var info := fight_callout()
	if info.is_empty():
		return
	var f := controller.fight
	var title := str(info["title"])
	var w := 218.0 * sc
	var h := (50.0 if title != "" else 30.0) * sc
	var at := Vector2(sz.x * 0.5, sz.y * 0.4)
	if fish_point.is_valid():
		var p: Variant = fish_point.call()
		if p != null:
			at = p
	# Beside the fish, inside the screen and clear of the cluster and top bar.
	var x := clampf(at.x - w * 0.5, 12.0, sz.x - w - 12.0)
	var y := clampf(at.y - h - 26.0 * sc, 66.0 * sc, sz.y - 246.0 * sc - h)
	var r := Rect2(x, y, w, h)
	var border := GOLD
	match str(info["state"]):
		"good":
			border = _good_color()
		"bad":
			border = _bad_color()
	_draw_pill(r, Color(INK.r, INK.g, INK.b, 0.94), border, int(round(13.0 * sc)), int(round(2.0 * sc)), int(round(3.0 * sc)))
	var icon_w := 42.0 * sc
	var ic := Vector2(r.position.x + icon_w * 0.5, r.position.y + h * 0.5)
	var dir: Vector2 = info["dir"]
	if str(info["state"]) == "good":
		draw_texture_rect(HudIcons.get_icon("check"), Rect2(ic - Vector2.ONE * 9.0 * sc, Vector2.ONE * 18.0 * sc), false)
	elif dir != Vector2.ZERO:
		_draw_chevrons(ic, dir, border, sc)
	else:
		draw_texture_rect(HudIcons.get_icon("alert", border), Rect2(ic - Vector2.ONE * 9.0 * sc, Vector2.ONE * 18.0 * sc), false)
	var tx := r.position.x + icon_w
	var tw := w - icon_w - 10.0 * sc
	if title != "":
		_draw_text(BODY_FONT, Vector2(tx, r.position.y + 18.0 * sc), title, HORIZONTAL_ALIGNMENT_LEFT, tw, int(round(12.0 * sc)), Color(0.82, 0.88, 0.90))
		_draw_text(HEADING_FONT, Vector2(tx, r.position.y + 37.0 * sc), str(info["answer"]), HORIZONTAL_ALIGNMENT_LEFT, tw, int(round(16.0 * sc)), PAPER)
	else:
		_draw_text(HEADING_FONT, Vector2(tx, r.position.y + 20.0 * sc), str(info["answer"]), HORIZONTAL_ALIGNMENT_LEFT, tw, int(round(13.5 * sc)), PAPER)
	# Time until it happens (tell) or how long it lasts (move).
	var left := -1.0
	if f.tell != "":
		left = f.tell_t / f.tell_time()
	elif f.move != "":
		left = f.move_t / float(FishFight.MOVE_TIME[f.move])
	if left >= 0.0:
		draw_rect(Rect2(tx, r.end.y - 7.0 * sc, tw * clampf(left, 0.0, 1.0), 3.0 * sc), border)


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
	var taps := c.fight.land_taps() if c.fight != null else 1
	if taps > 1:
		for i in taps:
			var at := Vector2(r.get_center().x + (float(i) - float(taps - 1) * 0.5) * 20.0, r.position.y - 40.0)
			draw_circle(at, 8.0, OUTLINE, true, -1.0, true)
			draw_circle(at, 6.0, GOLD if i < c.land_hits else Color(0.30, 0.38, 0.42), true, -1.0, true)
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
	_card.offset_left = -250
	_card.offset_right = 250
	_card.offset_top = -262
	_card.offset_bottom = 262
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
	_badge_clean = _make_pill(GRADE_COLORS["A"], GRADE_COLORS["A"].darkened(0.25), 8, 9, 2, 1, 2)
	_badge_clean.name = "CleanBadge"
	_badge_clean_lbl = _label(_badge_clean, 11, true)
	_badge_clean_lbl.add_theme_color_override("font_color", Color.WHITE)
	_card_badges_row.add_child(_badge_clean)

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
	svc.custom_minimum_size = Vector2(460, 236)
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(svc)
	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	sv.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	svc.add_child(sv)
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 0.10, 1.15)
	cam.fov = 34.0
	cam.look_at_from_position(cam.position, Vector3.ZERO, Vector3.UP)
	sv.add_child(cam)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-34, 28, 0)
	light.light_energy = 1.35
	sv.add_child(light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(18, -145, 0)
	fill.light_energy = 0.6
	sv.add_child(fill)
	_turntable = Node3D.new()
	_turntable.rotation.y = -0.32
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
	clear_banner()
	var is_first := bool(e.get("is_first", false))
	var is_record := bool(e.get("is_record", false))
	_badge_first.visible = is_first
	_badge_record.visible = is_record
	var clean := int(e.get("clean", 0))
	_badge_clean.visible = clean > 0
	_badge_clean_lbl.text = "CLEAN x%d, +%d%% PRICE" % [clean, int(round(CatchResult.CLEAN_PRICE * 100.0 * float(clean)))]
	_card_badges_row.visible = is_first or is_record or clean > 0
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
			var fit := 1.02 / max_dim
			_turntable_mesh.scale = Vector3.ONE * fit
			_turntable_mesh.position = -aabb.get_center() * fit
			_turntable.rotation.y = -0.32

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
	clear_banner()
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
		var auto_tag := " (Auto-fished)" if r.auto_fished else ""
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

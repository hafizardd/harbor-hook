class_name LoadingScreen
extends Control
## Real-progress loading overlay shown during scene transitions to the harbor (#248).
## Built with the Harbor Hook HUD standard (HarborKit 9-slice wood frame + paper card,
## Alfa Slab One / Patrick Hand / Nunito fonts, HudIcons, vermilion progress bar,
## no emoji or Unicode separator slop, keyboard/mouse safe, reduced-motion aware).

const THEME_RES := preload("res://ui/harbor_theme.tres")

const SKY_TOP := Color(0.07, 0.15, 0.20)
const SKY_MID := Color(0.14, 0.28, 0.35)
const HORIZON_GLOW := Color(0.86, 0.56, 0.32, 0.28)
const WATER_TOP := Color(0.11, 0.24, 0.31)
const WATER_DEEP := Color(0.06, 0.14, 0.19)
const HEADLAND_FAR := Color(0.09, 0.19, 0.24)
const HEADLAND_NEAR := Color(0.06, 0.13, 0.17)
const BAR_TRACK := Color("#DFD1B8")
const BAR_BORDER := Color("#A89272")
const BAR_HIGHLIGHT := Color(0.88, 0.42, 0.20)
const LANTERN_GLOW := Color(1.0, 0.80, 0.44)

const TIPS: Array[String] = [
	"Cast beside ripples and diving gulls so you do not spook the school.",
	"Sell fresh crates early or smoke them before the ice runs thin.",
	"Keep the fight gauge in the green and ease off before the red.",
	"Rest overfished grounds for a few days so rare stocks bounce back.",
]

var _target_progress: float = 0.0
var _display_progress: float = 0.0
var _stage_text: String = "Preparing the harbor..."
var _title_text: String = "Skarra Cove"
var _tip_index: int = 0
var _showing: bool = false
var _time: float = 0.0
var _fade_tween: Tween

var _frame_panel: PanelContainer
var _title_lbl: Label
var _stage_lbl: Label
var _pct_lbl: Label
var _tip_lbl: Label
var _bar_canvas: _LoadingProgressBar
var _boat_icon: Texture2D


func _ready() -> void:
	name = "LoadingScreen"
	theme = THEME_RES
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	visible = false
	modulate.a = 0.0
	_boat_icon = HudIcons.get_icon("boat", HarborKit.INK_DARK)
	_build_ui()


func _build_ui() -> void:
	var center := CenterContainer.new()
	center.name = "LoadingCenter"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var margin := MarginContainer.new()
	margin.name = "LoadingMargin"
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(margin)

	_frame_panel = PanelContainer.new()
	_frame_panel.name = "LoadingFrame"
	_frame_panel.custom_minimum_size = Vector2(468, 0)
	_frame_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_frame_panel.add_theme_stylebox_override("panel", HarborKit.surface_style("wood_frame", 12.0, 12.0))
	margin.add_child(_frame_panel)

	var paper := PanelContainer.new()
	paper.name = "LoadingPaper"
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 22.0, 18.0))
	_frame_panel.add_child(paper)

	var col := VBoxContainer.new()
	col.name = "LoadingBody"
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.add_child(col)

	# Eyebrow with harbor icon (no emoji)
	var eye_row := HBoxContainer.new()
	eye_row.alignment = BoxContainer.ALIGNMENT_CENTER
	eye_row.add_theme_constant_override("separation", 6)
	eye_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(eye_row)

	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon("harbor", HarborKit.INK_MUTED_DARK)
	ic.custom_minimum_size = Vector2(15, 15)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	eye_row.add_child(ic)

	var eye_lbl := Label.new()
	eye_lbl.name = "EyebrowLabel"
	eye_lbl.text = "HARBOR HOOK"
	eye_lbl.add_theme_font_override("font", HarborKit.font_heading())
	eye_lbl.add_theme_font_size_override("font_size", 11)
	eye_lbl.add_theme_color_override("font_color", HarborKit.INK_MUTED_DARK)
	eye_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	eye_row.add_child(eye_lbl)

	# Destination title in Alfa Slab One
	_title_lbl = Label.new()
	_title_lbl.name = "TitleLabel"
	_title_lbl.text = _title_text
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_override("font", HarborKit.font_alfa())
	_title_lbl.add_theme_font_size_override("font_size", 28)
	_title_lbl.add_theme_color_override("font_color", HarborKit.INK_DARK)
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_title_lbl)

	col.add_child(HarborKit.make_dashed_divider(Color("#C4B190")))

	# Stage status + percentage row (justify-between)
	var status_row := HBoxContainer.new()
	status_row.name = "StatusRow"
	status_row.add_theme_constant_override("separation", 10)
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(status_row)

	_stage_lbl = Label.new()
	_stage_lbl.name = "StageLabel"
	_stage_lbl.text = _stage_text
	_stage_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stage_lbl.add_theme_font_override("font", HarborKit.font_heading())
	_stage_lbl.add_theme_font_size_override("font_size", 14)
	_stage_lbl.add_theme_color_override("font_color", HarborKit.INK_DARK)
	_stage_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_child(_stage_lbl)

	_pct_lbl = Label.new()
	_pct_lbl.name = "PercentLabel"
	_pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pct_lbl.add_theme_font_override("font", HarborKit.font_alfa())
	_pct_lbl.add_theme_font_size_override("font_size", 16)
	_pct_lbl.add_theme_color_override("font_color", HarborKit.ORANGE_MAIN)
	_pct_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_child(_pct_lbl)

	# Custom-drawn vermilion progress bar with small riding boat icon
	_bar_canvas = _LoadingProgressBar.new()
	_bar_canvas.name = "ProgressBar"
	_bar_canvas.boat_icon = _boat_icon
	_bar_canvas.custom_minimum_size = Vector2(400, 34)
	_bar_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_bar_canvas)

	# Handwritten harbor tip in Patrick Hand
	_tip_lbl = Label.new()
	_tip_lbl.name = "TipLabel"
	_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_lbl.custom_minimum_size = Vector2(380, 0)
	_tip_lbl.add_theme_font_override("font", HarborKit.font_hand())
	_tip_lbl.add_theme_font_size_override("font_size", 17)
	_tip_lbl.add_theme_color_override("font_color", HarborKit.INK_MUTED_DARK)
	_tip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_tip_lbl)

	_refresh_labels()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _pct_lbl != null:
		_refresh_labels()


## Shows the loading screen immediately (or with a quick fade-in) and resets progress.
func show_loading(title: String = "Skarra Cove", stage_text: String = "Preparing the harbor...", fade_in: float = 0.14) -> void:
	_kill_fade()
	_showing = true
	_title_text = title if title != "" else "Skarra Cove"
	_stage_text = stage_text if stage_text != "" else "Preparing the harbor..."
	_target_progress = 0.0
	_display_progress = 0.0
	_tip_index = (_tip_index + 1) % TIPS.size()
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = true
	_refresh_labels()
	_sync_bar()
	queue_redraw()
	if fade_in <= 0.0 or HudMotion.is_reduced(self) or not is_inside_tree():
		modulate.a = 1.0
		return
	modulate.a = 0.0
	_fade_tween = create_tween()
	_fade_tween.tween_property(self, "modulate:a", 1.0, fade_in).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Advances progress monotonically (0..1) and optionally updates the stage description.
func set_progress(fraction: float, stage_text: String = "") -> void:
	var clamped := clampf(fraction, 0.0, 1.0)
	if clamped > _target_progress:
		_target_progress = clamped
	if stage_text != "":
		_stage_text = stage_text
	if _target_progress >= 0.999 or HudMotion.is_reduced(self):
		_display_progress = _target_progress
	_refresh_labels()
	_sync_bar()


## Fades the loading screen out once loading is done.
func hide_loading(duration: float = 0.24) -> void:
	_kill_fade()
	_target_progress = 1.0
	_display_progress = 1.0
	_refresh_labels()
	_sync_bar()
	if duration <= 0.0 or HudMotion.is_reduced(self) or not is_inside_tree():
		hide_immediate()
		return
	# Manual frame fade: unlike awaiting a Tween, hide_immediate()/SceneRouter.clear()
	# during the fade ends this coroutine cleanly instead of leaving it pending.
	var start_a := modulate.a
	var elapsed := 0.0
	while _showing and visible and elapsed < duration and is_inside_tree():
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		modulate.a = lerpf(start_a, 0.0, clampf(elapsed / duration, 0.0, 1.0))
	if _showing:
		hide_immediate()


func hide_immediate() -> void:
	_kill_fade()
	_showing = false
	modulate.a = 0.0
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func is_showing() -> bool:
	return _showing


func get_progress() -> float:
	return _target_progress


func get_displayed_progress() -> float:
	return _display_progress


func get_stage_text() -> String:
	return _stage_text


func _kill_fade() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _refresh_labels() -> void:
	if _title_lbl != null:
		_title_lbl.text = _title_text
	if _stage_lbl != null:
		_stage_lbl.text = _stage_text
	if _pct_lbl != null:
		var pct := int(round(_display_progress * 100.0))
		_pct_lbl.text = Loc.f("%d%%", pct)
	if _tip_lbl != null:
		_tip_lbl.text = TIPS[_tip_index]


func _sync_bar() -> void:
	if _bar_canvas == null:
		return
	_bar_canvas.progress = _display_progress
	_bar_canvas.reduced_motion = HudMotion.is_reduced(self)
	_bar_canvas.wave_time = _time
	_bar_canvas.queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	var reduced := HudMotion.is_reduced(self)
	if not reduced:
		_time += delta
	var prev := _display_progress
	if reduced:
		_display_progress = _target_progress
	else:
		var step := maxf(delta * 2.8, (_target_progress - _display_progress) * clampf(delta * 10.0, 0.0, 1.0))
		_display_progress = move_toward(_display_progress, _target_progress, step)
	if not is_equal_approx(prev, _display_progress):
		_refresh_labels()
	_sync_bar()
	if not reduced:
		queue_redraw()


func _draw() -> void:
	var sz := size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return
	var horizon_y := sz.y * 0.62

	# Painted Nordic twilight sky gradient
	var bands := 12
	for i in range(bands):
		var t0 := float(i) / float(bands)
		var t1 := float(i + 1) / float(bands)
		var y0 := horizon_y * t0
		var y1 := horizon_y * t1 + 1.0
		var c := SKY_TOP.lerp(SKY_MID, t0)
		draw_rect(Rect2(0.0, y0, sz.x, y1 - y0), c)

	# Warm sunset glow right above the cove horizon
	draw_circle(Vector2(sz.x * 0.72, horizon_y), sz.x * 0.28, Color(HORIZON_GLOW.r, HORIZON_GLOW.g, HORIZON_GLOW.b, 0.14))
	draw_circle(Vector2(sz.x * 0.72, horizon_y), sz.x * 0.14, Color(HORIZON_GLOW.r, HORIZON_GLOW.g, HORIZON_GLOW.b, 0.16))

	# Far headland silhouette
	var far_pts := PackedVector2Array([
		Vector2(0.0, horizon_y),
		Vector2(0.0, horizon_y - sz.y * 0.07),
		Vector2(sz.x * 0.18, horizon_y - sz.y * 0.12),
		Vector2(sz.x * 0.36, horizon_y - sz.y * 0.05),
		Vector2(sz.x * 0.56, horizon_y - sz.y * 0.09),
		Vector2(sz.x * 0.80, horizon_y - sz.y * 0.14),
		Vector2(sz.x, horizon_y - sz.y * 0.08),
		Vector2(sz.x, horizon_y),
	])
	draw_colored_polygon(far_pts, HEADLAND_FAR)

	# Near cove headland on the right with a small lighthouse silhouette
	var near_pts := PackedVector2Array([
		Vector2(sz.x * 0.64, horizon_y + 2.0),
		Vector2(sz.x * 0.76, horizon_y - sz.y * 0.06),
		Vector2(sz.x * 0.90, horizon_y - sz.y * 0.08),
		Vector2(sz.x, horizon_y - sz.y * 0.05),
		Vector2(sz.x, horizon_y + 2.0),
	])
	draw_colored_polygon(near_pts, HEADLAND_NEAR)

	var lh_x := sz.x * 0.84
	var lh_base_y := horizon_y - sz.y * 0.065
	var lh_h := maxf(24.0, sz.y * 0.06)
	var lh_pts := PackedVector2Array([
		Vector2(lh_x - 6.0, lh_base_y),
		Vector2(lh_x - 3.5, lh_base_y - lh_h),
		Vector2(lh_x + 3.5, lh_base_y - lh_h),
		Vector2(lh_x + 6.0, lh_base_y),
	])
	draw_colored_polygon(lh_pts, HEADLAND_NEAR)
	var pulse := 0.85 + 0.15 * sin(_time * 2.2)
	var lamp_pos := Vector2(lh_x, lh_base_y - lh_h - 2.0)
	draw_circle(lamp_pos, 18.0 * pulse, Color(LANTERN_GLOW.r, LANTERN_GLOW.g, LANTERN_GLOW.b, 0.14))
	draw_circle(lamp_pos, 7.0 * pulse, Color(LANTERN_GLOW.r, LANTERN_GLOW.g, LANTERN_GLOW.b, 0.35))
	draw_circle(lamp_pos, 2.5, Color(1.0, 0.95, 0.80, 0.92))

	# Calm cove water below the horizon
	var water_h := sz.y - horizon_y
	for i in range(8):
		var t0 := float(i) / 8.0
		var t1 := float(i + 1) / 8.0
		var y0 := horizon_y + water_h * t0
		var y1 := horizon_y + water_h * t1 + 1.0
		draw_rect(Rect2(0.0, y0, sz.x, y1 - y0), WATER_TOP.lerp(WATER_DEEP, t0))

	# Subtle warm lighthouse reflection ribbons on the cove
	for i in range(5):
		var ry := horizon_y + 16.0 + float(i) * (water_h * 0.14)
		var drift := sin(_time * 1.4 + float(i) * 1.3) * 8.0
		var rw := maxf(18.0, 56.0 - float(i) * 7.0)
		var alpha := clampf(0.18 - float(i) * 0.025, 0.04, 0.22)
		draw_rect(Rect2(lh_x - rw * 0.5 + drift, ry, rw, 3.0), Color(LANTERN_GLOW.r, LANTERN_GLOW.g, LANTERN_GLOW.b, alpha))


class _LoadingProgressBar extends Control:
	var progress: float = 0.0
	var boat_icon: Texture2D
	var wave_time: float = 0.0
	var reduced_motion: bool = false
	var _track_sb: StyleBoxFlat
	var _fill_sb: StyleBoxFlat

	func _draw() -> void:
		var sz := size
		if sz.x <= 4.0 or sz.y <= 4.0:
			return
		var bar_h := 16.0
		var bar_y := sz.y - bar_h - 2.0
		var bar_rect := Rect2(0.0, bar_y, sz.x, bar_h)

		if _track_sb == null:
			_track_sb = StyleBoxFlat.new()
			_track_sb.bg_color = BAR_TRACK
			_track_sb.border_color = BAR_BORDER
			_track_sb.set_border_width_all(1)
			_track_sb.border_width_top = 2
			_track_sb.set_corner_radius_all(8)
			_track_sb.anti_aliasing_size = 1.0
		draw_style_box(_track_sb, bar_rect)

		# Vermilion progress fill
		var p := clampf(progress, 0.0, 1.0)
		var fill_w := maxf(0.0, (sz.x - 4.0) * p)
		if fill_w >= 4.0:
			var fill_rect := Rect2(2.0, bar_y + 2.0, fill_w, bar_h - 4.0)
			if _fill_sb == null:
				_fill_sb = StyleBoxFlat.new()
				_fill_sb.bg_color = HarborKit.ORANGE_MAIN
				_fill_sb.set_corner_radius_all(6)
				_fill_sb.anti_aliasing_size = 1.0
			draw_style_box(_fill_sb, fill_rect)
			# Soft warm highlight strip on top half
			if fill_w > 10.0:
				var hi_rect := Rect2(5.0, bar_y + 3.5, fill_w - 6.0, 3.0)
				draw_rect(hi_rect, BAR_HIGHLIGHT)

		# Small boat icon sailing above the progress tip
		if boat_icon != null:
			var icon_sz := 16.0
			var bx := clampf(2.0 + fill_w - icon_sz * 0.5, 2.0, sz.x - icon_sz - 2.0)
			var bob := 0.0 if reduced_motion else sin(wave_time * 3.8) * 1.6
			var by := maxf(0.0, bar_y - icon_sz - 1.0 + bob)
			draw_texture_rect(boat_icon, Rect2(bx, by, icon_sz, icon_sz), false)

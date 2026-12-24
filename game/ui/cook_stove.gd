class_name CookStove
extends Control
## The pot on Pella's stove, inside HudModal. It draws a HeatGauge with the
## fight gauge's look and feeds it the one button: Space, Enter or the mouse.

signal done(score: float)

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const BODY_FONT := preload("res://ui/fonts/Nunito-600.ttf")
const RADIUS: float = 225.0
const EMPTY := Color(0.25, 0.34, 0.39) # the bare track, clear of the backing

var gauge: HeatGauge
var colorblind: bool = false

var _finished: bool = false


func setup(recipe: Dictionary, assists: Dictionary, p_colorblind: bool) -> void:
	name = "CookStove"
	gauge = HeatGauge.new(recipe, assists)
	colorblind = p_colorblind
	custom_minimum_size = Vector2(0, 250)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_exited.connect(func() -> void: gauge.release())


func _process(delta: float) -> void:
	if _finished:
		return
	gauge.step(minf(delta, 0.1))
	queue_redraw()
	if gauge.is_done():
		finish()


## Ends the cooking with what the gauge has so far.
func finish() -> void:
	if _finished:
		return
	_finished = true
	done.emit(gauge.score())


func _gui_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	var click := event as InputEventMouseButton
	var hit := (key != null and not key.echo and key.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]) \
		or (click != null and click.button_index == MOUSE_BUTTON_LEFT)
	if hit:
		if event.is_pressed():
			gauge.press()
		else:
			gauge.release()
	# Space and Enter must not press a button too, echoes included.
	if hit or (key != null and key.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]):
		accept_event()


## What to do now, in as few words as possible.
func status() -> String:
	var button := "Click or press Space" if gauge.toggle else "Hold the mouse or Space"
	if not gauge.lit:
		return Loc.f("%s to light the stove", button)
	if gauge.is_warming():
		return "Warming up"
	if gauge.in_band():
		return "Just right"
	if gauge.heat >= HeatGauge.BURN_LEVEL:
		return "Burning! Let it cool"
	return "Too hot, let it cool" if gauge.heat > gauge.band_center else "Too cold, raise the heat"


func _draw() -> void:
	var good := GaugeArc.good_color(colorblind)
	var bad := GaugeArc.bad_color(colorblind)
	var top := FishFight.GAUGE_MAX
	draw_style_box(_backing(), Rect2(Vector2.ZERO, size))
	var center := Vector2(size.x * 0.5, 26.0 + RADIUS)

	GaugeArc.segment(self, center, RADIUS, 0.0, 1.0, 22.0, EMPTY, true)
	GaugeArc.segment(self, center, RADIUS, HeatGauge.BURN_LEVEL / top, 1.0, 22.0, bad.darkened(0.15))
	var b0 := clampf((gauge.band_center - gauge.band_half) / top, 0.0, 1.0)
	var b1 := clampf((gauge.band_center + gauge.band_half) / top, b0, 1.0)
	GaugeArc.segment(self, center, RADIUS, b0, b1, 22.0, good)
	for edge: float in [b0, b1]:
		GaugeArc.tick(self, center, RADIUS, edge, 13.0, GaugeArc.PAPER, 2.4)
	var at := clampf(gauge.heat / top, 0.005, 1.0)
	var hot := gauge.heat > gauge.band_center + gauge.band_half
	var fill := GaugeArc.PAPER if gauge.in_band() else (bad.lightened(0.1) if hot else Color(GaugeArc.PAPER, 0.62))
	GaugeArc.segment(self, center, RADIUS, 0.005, at, 10.0, fill)
	GaugeArc.tick(self, center, RADIUS, at, 17.0, GaugeArc.PAPER, 4.6)
	var knob := center + GaugeArc.dir(at) * RADIUS
	draw_circle(knob, 6.4, GaugeArc.PAPER, true, -1.0, true)
	draw_circle(knob, 4.2, good if gauge.in_band() else (bad if hot else Color(0.76, 0.84, 0.88)), true, -1.0, true)

	var soft := Color(0.88, 0.95, 0.98)
	var left := center + GaugeArc.dir(0.0) * RADIUS
	var right := center + GaugeArc.dir(1.0) * RADIUS
	_text(BODY_FONT, Vector2(left.x, left.y + 34.0), "Cold", 13, soft)
	_text(HEADING_FONT, Vector2(right.x, right.y + 34.0), "Burnt", 13, bad.lightened(0.32))
	var pot := HudIcons.get_icon("galley", HudIcons.CREAM)
	draw_texture_rect(pot, Rect2(center + Vector2(-26.0, -168.0), Vector2(52, 52)), false)
	_text(HEADING_FONT, center + Vector2(0, -92), status(), 17, GaugeArc.PAPER)

	# How done the dish is, with the share cooked in the green on top.
	var bar := Rect2(size.x * 0.5 - 160.0, size.y - 40.0, 320.0, 12.0)
	_bar(bar, 1.0, EMPTY)
	_bar(bar, gauge.progress(), Color(GaugeArc.PAPER, 0.45))
	_bar(bar, gauge.score(), good)
	_text(BODY_FONT, Vector2(size.x * 0.5, size.y - 10.0), "Cooked right", 12, soft)


func _bar(r: Rect2, share: float, col: Color) -> void:
	if share * r.size.x < 1.0:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(6)
	draw_style_box(sb, Rect2(r.position, Vector2(r.size.x * share, r.size.y)))


func _text(font: Font, at: Vector2, words: String, px: int, col: Color) -> void:
	draw_string(font, at - Vector2(170.0, 0.0), Loc.t(words), HORIZONTAL_ALIGNMENT_CENTER, 340.0, px, col)


func _backing() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = GaugeArc.INK
	sb.set_corner_radius_all(12)
	if has_focus(true):
		sb.set_border_width_all(2)
		sb.border_color = Color(0.18, 0.5, 0.54, 0.6)
	return sb

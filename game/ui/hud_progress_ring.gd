class_name HudProgressRing
extends Control
## A drawn progress ring for the logbook completion hero: a parchment track,
## an orange (or green, when complete) sweep, and a centered value.

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const BODY_FONT := preload("res://ui/fonts/Nunito-600.ttf")
const TRACK := Color(0.80, 0.70, 0.55, 0.45)
const INK := Color(0.11, 0.17, 0.19)

var progress: float = 0.0
var value_text: String = ""
var caption: String = ""
var complete: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(88, 88)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 9.0
	draw_arc(center, radius, 0.0, TAU, 56, TRACK, 10.0, true)
	var fill := clampf(progress, 0.0, 1.0)
	if fill > 0.001:
		var col := Color(0.184, 0.561, 0.384) if complete else HarborHUD.ACCENT_ORANGE
		draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + TAU * fill, maxi(8, int(ceil(56.0 * fill))), col, 10.0, true)
	draw_string(HarborKit.font_alfa(), Vector2(0, center.y + 2), Loc.t(value_text), HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, INK)
	draw_string(BODY_FONT, Vector2(0, center.y + 22), Loc.t(caption), HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Color(0.337, 0.408, 0.424))


func set_progress(p: float, value: String, label: String, is_complete: bool) -> void:
	progress = p
	value_text = value
	caption = label
	complete = is_complete
	queue_redraw()

class_name LogbookArt
extends RefCounted
## Drawn parts of the Logbook (PLAN §0d): the leather cover and paper pages, the
## fold between them, the water plate behind a fish, and the ink stamp.

const PAPER := Color(0.992, 0.968, 0.910)
const PAPER_EDGE := Color(0.90, 0.83, 0.70)
const LEATHER := Color(0.45, 0.27, 0.17)
const RULE := Color(0.72, 0.60, 0.43, 0.45)
const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
## Water plate colors, top to bottom, per depth band.
const WATER := {
	"shallow": [Color(0.72, 0.89, 0.89), Color(0.42, 0.72, 0.76)],
	"mid": [Color(0.50, 0.77, 0.81), Color(0.20, 0.47, 0.57)],
	"deep": [Color(0.27, 0.52, 0.62), Color(0.08, 0.20, 0.30)],
}


static func cover_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = LEATHER
	sb.border_color = LEATHER.darkened(0.3)
	sb.set_border_width_all(2)
	sb.border_width_bottom = 5
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(8.0)
	sb.content_margin_bottom = 11.0
	return sb


static func page_style(left: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER
	sb.border_color = PAPER_EDGE
	# Stacked page edges show on the outer side and below.
	sb.border_width_left = 4 if left else 0
	sb.border_width_right = 0 if left else 4
	sb.border_width_bottom = 4
	sb.corner_radius_top_left = 7 if left else 0
	sb.corner_radius_bottom_left = 7 if left else 0
	sb.corner_radius_top_right = 0 if left else 7
	sb.corner_radius_bottom_right = 0 if left else 7
	sb.content_margin_left = 18.0 if left else 24.0
	sb.content_margin_right = 24.0 if left else 18.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 14.0
	return sb


## The shaded fold, drawn over both pages.
class Fold extends Control:
	const HALF := 26.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var mid := size.x * 0.5
		var dark := Color(0.42, 0.29, 0.16, 0.34)
		var clear := Color(dark, 0.0)
		for side: float in [-1.0, 1.0]:
			draw_polygon(
				PackedVector2Array([Vector2(mid, 0), Vector2(mid + HALF * side, 0), Vector2(mid + HALF * side, size.y), Vector2(mid, size.y)]),
				PackedColorArray([dark, clear, clear, dark]))
		draw_line(Vector2(mid, 0), Vector2(mid, size.y), Color(0.36, 0.24, 0.13, 0.55), 1.5)


## A small painted view of the water the fish lives in.
class WaterPlate extends Control:
	var band: String = "shallow"
	var ink: Color = Color(0.45, 0.27, 0.17, 0.8)

	func _init(p_band: String, p_ink: Color) -> void:
		band = p_band if WATER.has(p_band) else "shallow"
		ink = p_ink
		clip_contents = true

	func _draw() -> void:
		var top: Color = WATER[band][0]
		var low: Color = WATER[band][1]
		var w := size.x
		var h := size.y
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), size, Vector2(0, h)]), PackedColorArray([top, top, low, low]))
		# Light shafts fade with depth.
		var light := Color(1, 1, 1, {"shallow": 0.20, "mid": 0.12, "deep": 0.05}[band])
		for i in 4:
			var x := w * (0.10 + 0.24 * i)
			draw_polygon(
				PackedVector2Array([Vector2(x, 0), Vector2(x + w * 0.08, 0), Vector2(x - w * 0.02, h), Vector2(x - w * 0.16, h)]),
				PackedColorArray([light, light, Color(light, 0.0), Color(light, 0.0)]))
		_draw_seabed(low, w, h)
		for i in 9: # bubbles
			var p := Vector2(w * (0.06 + 0.11 * i), h * (0.2 + 0.13 * ((i * 5) % 6)))
			draw_arc(p, 2.0 + float(i % 3), 0.0, TAU, 12, Color(1, 1, 1, 0.35), 1.0, true)
		draw_rect(Rect2(Vector2.ZERO, size), ink, false, 3.0)

	func _draw_seabed(low: Color, w: float, h: float) -> void:
		var sand := low.lerp(Color(0.93, 0.83, 0.62), {"shallow": 0.75, "mid": 0.35, "deep": 0.10}[band])
		var pts := PackedVector2Array([Vector2(0, h)])
		for i in 13:
			var t := float(i) / 12.0
			pts.append(Vector2(w * t, h * (0.88 + 0.035 * sin(t * 9.0) + 0.02 * sin(t * 23.0))))
		pts.append(Vector2(w, h))
		draw_colored_polygon(pts, sand)
		var weed := low.lerp(Color(0.16, 0.42, 0.30), 0.6)
		for spec: Vector2 in [Vector2(0.07, 0.30), Vector2(0.11, 0.42), Vector2(0.15, 0.24), Vector2(0.88, 0.36), Vector2(0.93, 0.26)]:
			var line := PackedVector2Array()
			for j in 8:
				var t := float(j) / 7.0
				line.append(Vector2(w * spec.x + sin(t * 5.0 + spec.x * 20.0) * 5.0, h * (0.93 - spec.y * t)))
			draw_polyline(line, weed, 4.0, true)
		draw_circle(Vector2(w * 0.80, h * 0.93), h * 0.06, low.lerp(Color(0.45, 0.47, 0.48), 0.6))
		draw_circle(Vector2(w * 0.76, h * 0.95), h * 0.04, low.lerp(Color(0.55, 0.56, 0.55), 0.6))


## A slightly turned ink stamp. Give it a plain Control as parent.
static func stamp(text: String, color: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "PageStamp"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PAPER, 0.90)
	sb.border_color = color
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 4.0
	panel.add_theme_stylebox_override("panel", sb)
	panel.rotation_degrees = -7.0
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 17)
	lbl.add_theme_color_override("font_color", color)
	panel.add_child(lbl)
	return panel

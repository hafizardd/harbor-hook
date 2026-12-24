class_name GaugeArc
extends RefCounted
## The curved gauge of the fishing fight and Pella's stove: an arc that fills
## from the left. Positions along it run from 0 to 1.

const INK := Color(0.07, 0.13, 0.17, 0.88)
const PAPER := Color(0.99, 0.96, 0.9)
const TRACK := Color(0.15, 0.22, 0.26)
const A0: float = -2.4783675 # -142 deg
const A1: float = -0.6632251 # -38 deg


static func good_color(colorblind: bool) -> Color:
	return Color(0.3, 0.6, 0.95) if colorblind else Color(0.3, 0.78, 0.5)


static func bad_color(colorblind: bool) -> Color:
	return Color(0.98, 0.6, 0.12) if colorblind else Color(0.92, 0.32, 0.28)


static func dir(norm: float) -> Vector2:
	return Vector2.from_angle(lerpf(A0, A1, clampf(norm, 0.0, 1.0)))


static func segment(on: CanvasItem, center: Vector2, radius: float, n0: float, n1: float, width: float, col: Color, cap_ends: bool = false) -> void:
	if n1 <= n0:
		return
	var a0 := lerpf(A0, A1, clampf(n0, 0.0, 1.0))
	var a1 := lerpf(A0, A1, clampf(n1, 0.0, 1.0))
	var segs := maxi(6, int(ceil((a1 - a0) * 18.0)))
	on.draw_arc(center, radius, a0, a1, segs, col, width, true)
	if cap_ends:
		for a: float in [a0, a1]:
			on.draw_circle(center + Vector2.from_angle(a) * radius, width * 0.5, col, true, -1.0, true)


## A short line across the arc.
static func tick(on: CanvasItem, center: Vector2, radius: float, norm: float, half: float, col: Color, width: float) -> void:
	var d := dir(norm)
	on.draw_line(center + d * (radius - half), center + d * (radius + half), col, width, true)

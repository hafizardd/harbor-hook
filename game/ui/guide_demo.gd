class_name GuideDemo
extends Control
## A small moving picture of what to do: the keys go down and the gauge, the lure
## or the needle answers. It loops on Gunnar's card while that moment lasts, and
## uses the shapes and colors of the real gauges.

const HEIGHT := 104.0
const CONTROLS := 84.0 # room for the key and the mouse on the left
const INK := Color(0.07, 0.13, 0.17, 0.94)
const GOLD := Color(1.0, 0.8, 0.3)
const POWER := Color(0.98, 0.55, 0.2)
const SWEET := 0.78
## Seconds of one loop, and the moment a still picture shows.
const LOOPS := {"cast": 3.2, "reel": 4.0, "strike": 2.6, "fight": 4.4}
const STILLS := {"cast": 1.5, "reel": 0.9, "strike": 1.35, "fight": 1.0}

var kind: String = "":
	set(v):
		if v == kind:
			return
		kind = v
		_t = 0.0
		visible = LOOPS.has(v)
var colorblind: bool = false

var _t: float = 0.0


func _init() -> void:
	name = "GuideDemo"
	custom_minimum_size = Vector2(0.0, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	visible = false


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if HudMotion.is_reduced(self):
		_t = float(STILLS[kind])
	else:
		_t = fmod(_t + delta, float(LOOPS[kind]))
	queue_redraw()


## Is the button down at this point of the loop?
func is_holding() -> bool:
	match kind:
		"cast":
			return _t > 0.4 and _t < 0.4 + 1.3
		"reel":
			return _t < 1.7
		"strike":
			return _t > 1.25 and _t < 1.55
		"fight":
			return fmod(_t, 1.1) < 0.6
	return false


func _draw() -> void:
	if not LOOPS.has(kind):
		return
	var back := StyleBoxFlat.new()
	back.bg_color = INK
	back.set_corner_radius_all(8)
	draw_style_box(back, Rect2(Vector2.ZERO, size))
	var held := is_holding()
	var key_w := KeyHint.width_of("Space")
	KeyHint.draw_key(self, Vector2((CONTROLS - 18.0) * 0.5, 12.0), "mouse", held)
	KeyHint.draw_key(self, Vector2((CONTROLS - key_w) * 0.5, 44.0), "Space", held)
	var word := "Hold" if held else "Let go"
	if kind == "strike":
		word = "Press!" if held else "Wait"
	draw_string(KeyHint.FONT, Vector2(0.0, HEIGHT - 12.0), Loc.t(word), HORIZONTAL_ALIGNMENT_CENTER, CONTROLS, 13, GOLD if held else Color(0.80, 0.87, 0.90))
	var stage := Rect2(CONTROLS, 8.0, size.x - CONTROLS - 10.0, HEIGHT - 16.0)
	match kind:
		"cast":
			_draw_cast(stage)
		"reel":
			_draw_reel(stage)
		"strike":
			_draw_strike(stage)
		"fight":
			_draw_fight(stage)


func _draw_cast(r: Rect2) -> void:
	var power := clampf((_t - 0.4) / 1.3, 0.0, 1.0) * SWEET
	var bar := Rect2(r.position.x + 6.0, r.end.y - 24.0, r.size.x - 12.0, 12.0)
	draw_rect(bar, GaugeArc.TRACK)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * power, bar.size.y)), POWER)
	draw_rect(Rect2(bar.position.x + bar.size.x * (SWEET - 0.05), bar.position.y - 3.0, bar.size.x * 0.1, bar.size.y + 6.0), GaugeArc.good_color(colorblind))
	draw_rect(Rect2(bar.position.x + bar.size.x * SWEET - 1.5, bar.position.y - 7.0, 3.0, bar.size.y + 14.0), GaugeArc.PAPER)
	# The lure flies out once the button is let go.
	var fly := clampf((_t - 1.75) / 0.7, 0.0, 1.0)
	var from := Vector2(r.position.x + 16.0, r.position.y + 34.0)
	var to := Vector2(bar.position.x + bar.size.x * SWEET, r.position.y + 42.0)
	draw_line(Vector2(r.position.x + 4.0, r.position.y + 48.0), from + Vector2(0.0, -8.0), GaugeArc.PAPER, 3.0, true)
	var at := from + Vector2(0.0, -8.0)
	if fly > 0.0:
		at = from.lerp(to, fly) + Vector2(0.0, -8.0 - 34.0 * 4.0 * fly * (1.0 - fly) * 0.6)
		draw_line(from + Vector2(0.0, -8.0), at, Color(GaugeArc.PAPER, 0.5), 1.2, true)
	draw_circle(at, 4.0, GOLD, true, -1.0, true)
	if fly >= 1.0:
		var ring := clampf((_t - 2.45) / 0.6, 0.0, 1.0)
		draw_arc(to + Vector2(0.0, -6.0), 5.0 + 14.0 * ring, 0.0, TAU, 24, Color(0.75, 0.92, 0.96, 1.0 - ring), 2.0, true)


func _draw_water(r: Rect2) -> void:
	var cols: Array[Color] = [Color(0.35, 0.68, 0.72), Color(0.18, 0.45, 0.56), Color(0.08, 0.25, 0.36)]
	for i in 3:
		draw_rect(Rect2(r.position + Vector2(0.0, r.size.y * float(i) / 3.0), Vector2(r.size.x, r.size.y / 3.0)), cols[i])


func _draw_reel(r: Rect2) -> void:
	var w := Rect2(r.position + Vector2(0.0, 12.0), r.size - Vector2(0.0, 12.0))
	_draw_water(w)
	# Held: up and towards the rod. Let go: down.
	var up := clampf(_t / 1.7, 0.0, 1.0)
	var sink := clampf((_t - 1.7) / 2.1, 0.0, 1.0)
	var depth := lerpf(0.82, 0.18, smoothstep(0.0, 1.0, up)) if _t < 1.7 else lerpf(0.18, 0.82, smoothstep(0.0, 1.0, sink))
	var x := w.position.x + w.size.x * (0.62 - 0.16 * up + 0.16 * sink)
	var at := Vector2(x, w.position.y + w.size.y * depth)
	draw_line(Vector2(w.position.x + 4.0, r.position.y + 2.0), at, Color(GaugeArc.PAPER, 0.75), 1.4, true)
	_draw_fish(at + Vector2(46.0, 5.0), 13.0, Color(0.05, 0.14, 0.20, 0.8))
	draw_circle(at, 4.5, GOLD, true, -1.0, true)
	var tip := Vector2(w.end.x - 14.0, w.get_center().y + (-12.0 if is_holding() else 12.0))
	var way := -1.0 if is_holding() else 1.0
	draw_line(tip - Vector2(0.0, way * 20.0), tip, GaugeArc.PAPER, 3.0, true)
	draw_colored_polygon(PackedVector2Array([tip + Vector2(0.0, way * 7.0), tip + Vector2(-7.0, -way * 2.0), tip + Vector2(7.0, -way * 2.0)]), GaugeArc.PAPER)


func _draw_strike(r: Rect2) -> void:
	var w := Rect2(r.position + Vector2(0.0, 34.0), r.size - Vector2(0.0, 34.0))
	_draw_water(w)
	var at := Vector2(w.get_center().x, w.position.y + 26.0)
	var near := clampf(_t / 1.0, 0.0, 1.0)
	_draw_fish(at + Vector2(lerpf(70.0, 15.0, near), 1.0), 15.0, Color(0.05, 0.14, 0.20, 0.85))
	draw_line(Vector2(r.position.x + 4.0, r.position.y + 4.0), at, Color(GaugeArc.PAPER, 0.75), 1.4, true)
	draw_circle(at, 4.5, GOLD, true, -1.0, true)
	if _t > 1.0 and _t < 1.6:
		var pop := 1.0 + 0.35 * maxf(0.0, 1.0 - (_t - 1.0) * 6.0)
		draw_string_outline(KeyHint.FONT, Vector2(at.x - 30.0, r.position.y + 30.0), "!", HORIZONTAL_ALIGNMENT_CENTER, 60.0, int(38.0 * pop), 8, Color(0.05, 0.09, 0.12))
		draw_string(KeyHint.FONT, Vector2(at.x - 30.0, r.position.y + 30.0), "!", HORIZONTAL_ALIGNMENT_CENTER, 60.0, int(38.0 * pop), GOLD)
	elif _t >= 1.6:
		var ring := clampf((_t - 1.6) / 0.7, 0.0, 1.0)
		draw_arc(at, 8.0 + 24.0 * ring, 0.0, TAU, 28, Color(GaugeArc.good_color(colorblind), 1.0 - ring), 4.0, true)


func _draw_fight(r: Rect2) -> void:
	var good := GaugeArc.good_color(colorblind)
	var radius := minf(r.size.x * 0.5 / 0.80, 118.0)
	var center := Vector2(r.get_center().x, r.position.y + 14.0 + radius)
	GaugeArc.segment(self, center, radius, 0.0, 1.0, 14.0, Color(0.25, 0.34, 0.39), true)
	GaugeArc.segment(self, center, radius, 0.86, 1.0, 14.0, GaugeArc.bad_color(colorblind))
	GaugeArc.segment(self, center, radius, 0.42, 0.74, 14.0, good)
	# Short holds: up while held, down when let go, always inside the green.
	var beat := fmod(_t, 1.1)
	var needle := 0.50 + 0.17 * (beat / 0.6 if beat < 0.6 else 1.0 - (beat - 0.6) / 0.5)
	GaugeArc.tick(self, center, radius, needle, 13.0, GaugeArc.PAPER, 4.0)
	draw_circle(center + GaugeArc.dir(needle) * radius, 5.0, GaugeArc.PAPER, true, -1.0, true)
	_draw_fish(Vector2(center.x, r.end.y - 14.0) + Vector2(sin(_t * 9.0) * 3.0, 0.0), 17.0, good.lightened(0.25))


func _draw_fish(at: Vector2, length: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 14:
		var a := TAU * float(i) / 14.0
		pts.append(at + Vector2(cos(a) * length, sin(a) * length * 0.42))
	draw_colored_polygon(pts, col)
	draw_colored_polygon(PackedVector2Array([at + Vector2(length * 0.8, 0.0), at + Vector2(length * 1.5, -length * 0.42), at + Vector2(length * 1.5, length * 0.42)]), col)

class_name KeyHint
extends Control
## Pictures of the keys and the mouse for one action, drawn next to its words.
## Names: "mouse" (left button), "wheel", "move", or the name on a key ("F",
## "Space"). `down` shows them pressed.

const FONT := preload("res://ui/fonts/Nunito-800.ttf")
const CAP := 24.0
const GAP := 5.0
const FACE := Color(0.99, 0.965, 0.91)
const EDGE := Color(0.62, 0.52, 0.40)

var keys: PackedStringArray = []
var down: bool = false:
	set(v):
		if v != down:
			down = v
			queue_redraw()


func _init(p_keys: PackedStringArray = []) -> void:
	keys = p_keys
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_measure()


func set_keys(p_keys: PackedStringArray) -> void:
	keys = p_keys
	_measure()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_measure()
		queue_redraw()


func _measure() -> void:
	var w := 0.0
	for k in keys:
		w += width_of(k) + GAP
	custom_minimum_size = Vector2(maxf(0.0, w - GAP), CAP + 3.0)


static func width_of(key: String) -> float:
	if key in ["mouse", "wheel", "move"]:
		return 18.0 if key != "move" else 26.0
	return maxf(CAP, FONT.get_string_size(Loc.t(key), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 14.0)


func _draw() -> void:
	var x := 0.0
	for k in keys:
		draw_key(self, Vector2(x, 0.0), k, down)
		x += width_of(k) + GAP


## One key or mouse with its top left corner at `at`.
static func draw_key(on: CanvasItem, at: Vector2, key: String, pressed: bool) -> void:
	if key in ["mouse", "wheel", "move"]:
		_draw_mouse(on, at + Vector2(4.0 if key == "move" else 0.0, 0.0), key, pressed)
		return
	var w := width_of(key)
	var sink := 2.0 if pressed else 0.0
	var foot := StyleBoxFlat.new()
	foot.bg_color = EDGE
	foot.set_corner_radius_all(6)
	on.draw_style_box(foot, Rect2(at + Vector2(0.0, 2.0), Vector2(w, CAP)))
	var face := StyleBoxFlat.new()
	face.bg_color = HarborHUD.ACCENT_ORANGE if pressed else FACE
	face.border_color = EDGE
	face.set_border_width_all(1)
	face.set_corner_radius_all(6)
	on.draw_style_box(face, Rect2(at + Vector2(0.0, sink), Vector2(w, CAP - 1.0)))
	on.draw_string(FONT, at + Vector2(0.0, 16.5 + sink), Loc.t(key), HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color.WHITE if pressed else HudIcons.INK)


static func _draw_mouse(on: CanvasItem, at: Vector2, kind: String, pressed: bool) -> void:
	var body := StyleBoxFlat.new()
	body.bg_color = FACE
	body.border_color = EDGE
	body.set_border_width_all(1)
	body.border_width_bottom = 3
	body.set_corner_radius_all(9)
	on.draw_style_box(body, Rect2(at, Vector2(18.0, CAP + 2.0)))
	var lit := HarborHUD.ACCENT_ORANGE if pressed else HarborHUD.ACCENT_ORANGE.lerp(FACE, 0.45)
	if kind == "mouse":
		var left := StyleBoxFlat.new()
		left.bg_color = lit
		left.corner_radius_top_left = 8
		on.draw_style_box(left, Rect2(at + Vector2(1.0, 1.0), Vector2(7.5, 10.0)))
	on.draw_line(at + Vector2(9.0, 1.0), at + Vector2(9.0, 11.0), EDGE, 1.0)
	on.draw_line(at + Vector2(1.0, 11.5), at + Vector2(17.0, 11.5), EDGE, 1.0)
	if kind == "wheel":
		var wheel := StyleBoxFlat.new()
		wheel.bg_color = HarborHUD.ACCENT_ORANGE
		wheel.set_corner_radius_all(3)
		on.draw_style_box(wheel, Rect2(at + Vector2(6.0, 3.0), Vector2(6.0, 8.0)))
	elif kind == "move":
		for side: float in [-1.0, 1.0]:
			var tip := at + Vector2(9.0 + side * 13.0, 13.0)
			on.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-side * 4.0, -4.0), tip + Vector2(-side * 4.0, 4.0)]), HarborHUD.ACCENT_ORANGE)

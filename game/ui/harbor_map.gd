class_name HarborMap
extends Control
## Draws the harbor on screen from above: a baked picture (tools/bake_harbor_maps.gd)
## with you, the places, the people and the quest's goal on it. The minimap turns
## with the camera, so up on the map is up on the screen; the big map keeps still.

const PICTURE := "res://assets/textures/map_%s.png"
## The part of the world on each picture: x, z, width, depth.
const AREAS := {
	"skarra": Rect2(-22.0, -23.0, 44.0, 32.0),
	"saltbridge": Rect2(-17.0, -14.0, 34.0, 24.0),
	"kestrel_rock": Rect2(-17.0, -14.0, 34.0, 24.0),
}
const SEA := Color("#7FB9BF")
const DISC := Color("#FFFEF8")
const INK := Color("#1C2B30")
const TEAL := Color("#2B6F7C")
const FONT := preload("res://ui/fonts/Nunito-800.ttf")
const NAME_PX := 12
const HINT_TIME := 5.0

var guide: MapGuide
## The big map: all of it, north up, with names.
var whole: bool = false
var px_per_m: float = 9.0
var picked: String = ""

var _hint: String = ""
var _hint_t: float = 0.0
var _time: float = 0.0
var _wait: float = 0.0
var _turn: float = 0.0
var _middle := Vector2.ZERO
var _pictures: Dictionary = {} # path -> Texture2D; a canvas does not keep what it draws


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS


## Makes a place stand out for a while: "you have to go here first".
func hint(place_id: String) -> void:
	_hint = place_id
	_hint_t = HINT_TIME


func _process(delta: float) -> void:
	if guide == null or not is_visible_in_tree():
		return
	_time += delta
	_hint_t = maxf(0.0, _hint_t - delta)
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.05
		queue_redraw()


## A spot in the harbor to a point on this control.
func to_map(at: Vector2) -> Vector2:
	return size * 0.5 + offset_of(at)


func offset_of(at: Vector2) -> Vector2:
	return ((at - _middle) * px_per_m).rotated(_turn)


func _picture(path: String) -> Texture2D:
	if not _pictures.has(path): # the demo ships without the branch harbors' maps
		_pictures[path] = load(path) if ResourceLoader.exists(path) else null
	return _pictures[path] as Texture2D


func _aim_at(room: Vector2) -> void:
	var area: Rect2 = AREAS[guide.harbor_id()]
	if whole:
		_turn = 0.0
		_middle = area.get_center()
		px_per_m = minf(room.x / area.size.x, room.y / area.size.y)
	else:
		_turn = guide.turn()
		_middle = guide.focus()


func _draw() -> void:
	if guide == null:
		return
	_aim_at(size)
	var id := guide.harbor_id()
	draw_rect(Rect2(Vector2.ZERO, size), SEA)
	draw_set_transform(to_map(Vector2.ZERO), _turn, Vector2(px_per_m, px_per_m))
	var picture := _picture(PICTURE % id)
	if picture != null:
		draw_texture_rect(picture, AREAS[id] as Rect2, false)
	draw_set_transform(Vector2.ZERO)
	var goal := guide.goal()
	var goal_id := str(goal.get("id", ""))
	var taken: Array[Rect2] = []
	var names: Array[Array] = []
	for place in guide.places():
		var p := to_map(place["at"])
		if not Rect2(Vector2.ZERO, size).grow(10.0).has_point(p):
			continue
		_draw_place(p, place)
		taken.append(Rect2(p, Vector2.ZERO).grow(_place_radius()))
		names.append([p, Loc.t(str(place["name"])), str(place["id"]) in [goal_id, picked]])
	for person in guide.people():
		_draw_person(to_map(person["at"]), person)
	var you := guide.you()
	if whole:
		if not you.is_empty():
			taken.append(Rect2(to_map(you["at"]), Vector2.ZERO).grow(9.0))
		names.sort_custom(func(a: Array, b: Array) -> bool: return bool(a[2]) and not bool(b[2]))
		for n in names:
			_draw_name(n[0], n[1], taken)
	if not goal.is_empty():
		_draw_goal(to_map(goal["at"]))
	if _hint_t > 0.0 and _hint != goal_id:
		for place in guide.places():
			if str(place["id"]) == _hint:
				_draw_goal(to_map(place["at"]))
	if you.is_empty():
		if not whole:
			_draw_look(size * 0.5)
	else:
		_draw_you(to_map(you["at"]), (you["facing"] as Vector2).rotated(_turn).angle())


func _place_radius() -> float:
	return 11.0 if whole else 8.5


func _draw_place(p: Vector2, place: Dictionary) -> void:
	var r := _place_radius()
	var seen := bool(place["seen"])
	draw_circle(p + Vector2(0.0, 1.5), r, Color(INK, 0.35), true, -1.0, true)
	draw_circle(p, r, DISC if seen else Color("#E4DCC8"), true, -1.0, true)
	draw_circle(p, r - 0.5, HarborKit.SELECT_YELLOW if str(place["id"]) == picked else (TEAL if seen else Color(INK, 0.45)), false, 2.0 if str(place["id"]) == picked else 1.5, true)
	var half := r * 0.66
	draw_texture_rect(HudIcons.get_icon(str(place["icon"])), Rect2(p - Vector2(half, half), Vector2(half, half) * 2.0), false, Color(1, 1, 1, 1.0 if seen else 0.4))
	if not seen: # not been there yet
		draw_circle(p + Vector2(r, -r) * 0.72, 3.5, DISC, true, -1.0, true)
		draw_circle(p + Vector2(r, -r) * 0.72, 2.5, HarborKit.ORANGE_MAIN, true, -1.0, true)


func _draw_person(p: Vector2, person: Dictionary) -> void:
	var r := 9.0 if whole else 7.0
	if not Rect2(Vector2.ZERO, size).grow(r).has_point(p):
		return
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 20:
		var dir := Vector2.from_angle(TAU * float(i) / 20.0)
		pts.append(p + dir * r)
		uvs.append(Vector2(0.5, 0.42) + dir * 0.38)
	draw_circle(p, r + 1.0, Color("#EBDFC7"), true, -1.0, true)
	draw_colored_polygon(pts, Color.WHITE, uvs, _picture(str(person["picture"])))
	draw_circle(p, r, Color("#8A6A45"), false, 1.5, true)
	if str(person["mark"]) != "":
		var at := p + Vector2(r, -r) * 0.75
		draw_circle(at, 5.0, HarborKit.ORANGE_MAIN, true, -1.0, true)
		draw_line(at + Vector2(0.0, -2.8), at + Vector2(0.0, 0.6), Color.WHITE, 1.6, true)
		draw_circle(at + Vector2(0.0, 2.7), 0.9, Color.WHITE)


## A pin with its tip on the spot; at the edge, pointing there, when it is far.
func _draw_goal(p: Vector2) -> void:
	var beat := 0.0 if HudMotion.is_reduced(self) else absf(sin(_time * 3.0)) * 3.0
	var room := Rect2(Vector2.ZERO, size).grow(-13.0)
	if room.has_point(p):
		var head := p + Vector2(0.0, -15.0 - beat)
		draw_circle(p, 3.0, Color(INK, 0.3), true, -1.0, true)
		draw_colored_polygon(PackedVector2Array([head + Vector2(-6.4, 3.4), head + Vector2(6.4, 3.4), head + Vector2(0.0, 13.5)]), HarborKit.ORANGE_MAIN)
		draw_circle(head, 8.0, DISC, true, -1.0, true)
		draw_circle(head, 7.0, HarborKit.ORANGE_MAIN, true, -1.0, true)
		draw_circle(head, 2.8, DISC, true, -1.0, true)
		return
	var out := p - size * 0.5
	var shrink := minf(room.size.x * 0.5 / maxf(absf(out.x), 0.01), room.size.y * 0.5 / maxf(absf(out.y), 0.01))
	var at := size * 0.5 + out * shrink
	var dir := out.normalized()
	draw_circle(at, 9.0, DISC, true, -1.0, true)
	draw_circle(at, 8.0, HarborKit.ORANGE_MAIN, true, -1.0, true)
	draw_colored_polygon(PackedVector2Array([at + dir * 5.5, at + dir.rotated(2.4) * 5.0, at + dir.rotated(-2.4) * 5.0]), DISC)


func _draw_you(p: Vector2, angle: float) -> void:
	for ring: Array in [[11.0, DISC], [8.5, HarborKit.ORANGE_MAIN]]:
		var r := float(ring[0])
		draw_colored_polygon(PackedVector2Array([
			p + Vector2.from_angle(angle) * r, p + Vector2.from_angle(angle + 2.45) * r,
			p - Vector2.from_angle(angle) * r * 0.35, p + Vector2.from_angle(angle - 2.45) * r]), ring[1])


## The middle of the view from above.
func _draw_look(p: Vector2) -> void:
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var corner := p + c * Vector2(17.0, 12.0)
		for w: Array in [[4.0, Color(INK, 0.55)], [2.0, DISC]]:
			draw_polyline(PackedVector2Array([corner - Vector2(c.x * 7.0, 0.0), corner, corner - Vector2(0.0, c.y * 6.0)]), w[1], w[0], true)


## A name goes under its place, or above or beside it when something is there.
## With no room at all it stays away; the slip below still tells it.
func _draw_name(p: Vector2, text: String, taken: Array[Rect2]) -> void:
	var w := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_PX).x
	var r := _place_radius()
	for at: Vector2 in [Vector2(-w * 0.5, r + 1.0), Vector2(-w * 0.5, -r - 16.0), Vector2(r + 3.0, -7.0), Vector2(-r - 3.0 - w, -7.0)]:
		var box := Rect2(p + at, Vector2(w, 14.0))
		if not Rect2(Vector2.ZERO, size).encloses(box) or taken.any(func(t: Rect2) -> bool: return t.intersects(box)):
			continue
		taken.append(box)
		var base := box.position + Vector2(0.0, 11.5)
		draw_string_outline(FONT, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_PX, 5, DISC)
		draw_string(FONT, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_PX, INK)
		return

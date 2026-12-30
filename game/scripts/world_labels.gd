class_name WorldLabels
extends Node3D
## Every floating label of a harbor goes through here (#174), so two of them never
## sit on top of each other. The rules, in order:
##   1. The hover label wins. It carries everything about the thing under the
##      mouse, so that thing's own trip chip or sign is hidden meanwhile.
##   2. Then the works sign, then trip chips, then crew names.
##   3. Each frame every wanted label is projected to a screen rectangle. A
##      label that would touch one already placed stays hidden.
## Labels keep one reading size at every zoom, and hang the same gap above
## whatever they name. Crew names show under the mouse or in the closest zoom.

enum Kind { HOVER, SIGN, CHIP, NAME }

## Text height on a 720 px tall view, per kind.
const TEXT_PX: Dictionary = {Kind.HOVER: 21.0, Kind.SIGN: 16.0, Kind.CHIP: 16.0, Kind.NAME: 15.0}
const DETAIL_PX: float = 15.0
const FONT_SIZE: int = 48
const GAP: float = 0.45 # metres between the top of a thing and its label
const PAD := Vector2(5.0, 3.0) # clear space kept round every label, in px at 720p
const EDGE := Vector2(10.0, 74.0) # the hover label stays this far inside the view (the top bar)
const NEAR_VIEW: float = 12.5 # metres of world in view below which names show by themselves
const POINTER_REACH: float = 34.0 # px at 720p from the pointer to a crew member
const CREAM := Color(1.0, 0.97, 0.90)
const DETAIL_GOLD := Color(1.0, 0.86, 0.56)
const INK := Color(0.09, 0.12, 0.15)

var hovered: String = ""
## A scene or a talk has the picture to itself: no label shows.
var muted: bool = false
var pointer := Vector2(-1.0, -1.0)

var _entries: Array[Dictionary] = [] # {label, kind, key, wanted, node, height, alpha}
var _title: Label3D
var _detail: Label3D
var _hover_node: Node3D
var _hover_pos := Vector3.ZERO
var _hover_age: float = 1.0
var _last_cam_xf := Transform3D.IDENTITY
var _last_cam_fov: float = -1.0
var _last_vp_size := Vector2.ZERO
var _last_pointer := Vector2(-2.0, -2.0)
var _arrange_dirty: bool = true


func _init() -> void:
	name = "WorldLabels"
	process_priority = 50 # after the boats, the crew and the camera have moved


func _ready() -> void:
	_title = _make("HoverLabel", CREAM)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_detail = _make("HoverDetail", DETAIL_GOLD)
	_detail.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	add_child(_title)
	add_child(_detail)


static func _make(node_name: String, color: Color) -> Label3D:
	var l := HarborArt.world_label("", FONT_SIZE, color, INK)
	l.name = node_name
	l.outline_size = 16
	l.line_spacing = -6.0
	l.visible = false
	return l


## A label this harbor owns: a trip chip or a works sign. It follows `node` at
## `height` above it when given, or stays where the caller puts it.
func add(node_name: String, kind: Kind, key: String, parent: Node3D, node: Node3D = null, height: float = 0.0) -> Label3D:
	var l := _make(node_name, CREAM)
	if kind == Kind.NAME:
		l.outline_size = 18
	parent.add_child(l)
	_entries.append({"label": l, "kind": kind, "key": key, "wanted": kind == Kind.NAME, "node": node, "height": height, "alpha": 0.0})
	return l


## Asks for a label or puts it away. It still has to find room on screen.
func want(label: Label3D, on: bool) -> void:
	for e in _entries:
		if e["label"] == label:
			e["wanted"] = on
			if on and not label.visible and str(e["key"]) != hovered:
				e["alpha"] = 1.0
				_fade(label, 1.0)
			elif not on:
				label.visible = false
				e["alpha"] = 0.0
	arrange()


func set_height(label: Label3D, height: float) -> void:
	for e in _entries:
		if e["label"] == label:
			e["height"] = height
	_arrange_dirty = true


func forget(label: Label3D) -> void:
	for i in range(_entries.size() - 1, -1, -1):
		if _entries[i]["label"] == label:
			_entries.remove_at(i)
	_arrange_dirty = true


func set_muted(on: bool) -> void:
	if muted == on:
		return
	muted = on
	_arrange_dirty = true
	if on:
		_title.visible = false
		_detail.visible = false
		for e in _entries:
			if is_instance_valid(e["label"]):
				(e["label"] as Label3D).visible = false


## Removes all labels of a given kind whose key starts with `prefix` (for example before rebuilding staff).
func forget_kind(kind: Kind, prefix: String = "") -> void:
	for i in range(_entries.size() - 1, -1, -1):
		if int(_entries[i]["kind"]) == kind and str(_entries[i]["key"]).begins_with(prefix):
			_entries.remove_at(i)
	_arrange_dirty = true


## Sets the current pointer screen position for crew nameplate hover-reveal.
func set_pointer(screen_pos: Vector2) -> void:
	if not pointer.is_equal_approx(screen_pos):
		pointer = screen_pos
		_arrange_dirty = true


## The one label for the thing under the mouse. `text` is "Name\nWhat it does".
func show_hover(key: String, text: String, at: Vector3, follow: Node3D = null) -> void:
	var fresh := key != hovered
	hovered = key
	set_hover_text(text)
	_hover_node = follow
	_hover_pos = at
	if fresh:
		_hover_age = 0.0
	arrange()


func set_hover_text(text: String) -> void:
	text = Loc.t(text)
	var cut := text.find("\n")
	_title.text = text if cut < 0 else text.substr(0, cut)
	_detail.text = "" if cut < 0 else text.substr(cut + 1)


func hover_text() -> String:
	return _title.text + ("\n" + _detail.text if _detail.text != "" else "")


func clear_hover() -> void:
	hovered = ""
	_hover_node = null
	pointer = Vector2(-1.0, -1.0)
	if _title != null:
		_title.visible = false
		_detail.visible = false


## Labels on screen right now: label -> Rect2 in viewport pixels.
func visible_rects(camera: Camera3D) -> Dictionary:
	var out: Dictionary = {}
	if hovered != "" and _title.is_visible_in_tree():
		out[_title] = _hover_rect(camera)
	for e in _entries:
		var l: Variant = e["label"]
		if is_instance_valid(l) and (l as Label3D).is_visible_in_tree():
			out[l] = rect_of(camera, l as Label3D)
	return out


func _process(delta: float) -> void:
	var dirty := _arrange_dirty
	if hovered != "" and _hover_age < 0.22:
		_hover_age += delta
		dirty = true
	else:
		_hover_age += delta
	for e in _entries:
		var lbl: Variant = e["label"]
		if not is_instance_valid(lbl):
			dirty = true
			continue
		var l3 := lbl as Label3D
		if l3.visible and float(e["alpha"]) < 1.0:
			e["alpha"] = minf(1.0, float(e["alpha"]) + delta * 6.0)
			_fade(l3, float(e["alpha"]))
		if bool(e["wanted"]):
			var follow: Variant = e["node"]
			if follow != null and is_instance_valid(follow) and (follow as Node3D).is_visible_in_tree():
				var pos := (follow as Node3D).global_position
				var prev: Variant = e.get("last_pos", null)
				if prev == null or (prev as Vector3).distance_squared_to(pos) > 0.0004:
					e["last_pos"] = pos
					dirty = true
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var vp_size := camera.get_viewport().get_visible_rect().size
		if not _last_cam_xf.is_equal_approx(camera.global_transform) \
				or not is_equal_approx(_last_cam_fov, camera.fov) \
				or not _last_vp_size.is_equal_approx(vp_size) \
				or not _last_pointer.is_equal_approx(pointer):
			_last_cam_xf = camera.global_transform
			_last_cam_fov = camera.fov
			_last_vp_size = vp_size
			_last_pointer = pointer
			dirty = true
	if dirty:
		_arrange_dirty = false
		arrange()


## Sizes, places and shows the labels for the current camera.
func arrange() -> void:
	if muted or not is_inside_tree() or not is_visible_in_tree():
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null or _title == null:
		return
	var taken: Array[Rect2] = []
	if hovered != "":
		_place_hover(camera)
		if _title.visible:
			taken.append(_hover_rect(camera))
	for i in range(_entries.size() - 1, -1, -1):
		if not is_instance_valid(_entries[i]["label"]):
			_entries.remove_at(i)
	for kind: int in [Kind.SIGN, Kind.CHIP, Kind.NAME]:
		for e in _entries:
			if int(e["kind"]) != kind:
				continue
			var l := e["label"] as Label3D
			var parent_3d := l.get_parent_node_3d()
			var follow := e["node"] as Node3D if e["node"] != null and is_instance_valid(e["node"]) else null
			var show_it := bool(e["wanted"]) and l.text != "" and (hovered == "" or str(e["key"]) != hovered) \
				and (parent_3d == null or parent_3d.is_visible_in_tree()) \
				and (follow == null or follow.is_visible_in_tree())
			if show_it:
				if follow != null:
					l.global_position = follow.global_position + Vector3(0.0, float(e["height"]) + GAP, 0.0)
				show_it = not camera.is_position_behind(l.global_position)
			if show_it and kind == Kind.NAME:
				show_it = _name_asked_for(camera, l)
			if show_it:
				_size(camera, l, float(TEXT_PX[kind]))
				var r := rect_of(camera, l)
				for other in taken:
					if other.intersects(r):
						show_it = false
						break
				if show_it:
					taken.append(r)
			if show_it and not l.visible:
				e["alpha"] = 0.0
				_fade(l, 0.0)
			l.visible = show_it


func _place_hover(camera: Camera3D) -> void:
	var at := _hover_pos
	if _hover_node != null and is_instance_valid(_hover_node):
		at += _hover_node.global_position
	at.y += GAP
	var shown := not camera.is_position_behind(at)
	_title.visible = shown
	_detail.visible = shown and _detail.text != ""
	if not shown:
		return
	# A quick pop: 0.7 to a touch over full size and back.
	var t := clampf(_hover_age / 0.18, 0.0, 1.0)
	var pop := 0.7 + 0.3 * (1.0 + 2.2 * pow(t - 1.0, 3.0) + 1.2 * pow(t - 1.0, 2.0))
	_title.global_position = at
	_detail.global_position = at
	_size(camera, _title, float(TEXT_PX[Kind.HOVER]) * pop)
	_size(camera, _detail, DETAIL_PX * pop)
	# Keep it whole on screen and clear of the top bar.
	var view := camera.get_viewport().get_visible_rect().size
	var unit := view.y / 720.0
	var r := _hover_rect(camera)
	var move := Vector2(
		maxf(0.0, EDGE.x * unit - r.position.x) - maxf(0.0, r.end.x - (view.x - EDGE.x * unit)),
		maxf(0.0, EDGE.y * unit - r.position.y) - maxf(0.0, r.end.y - (view.y - EDGE.x * unit)))
	if move != Vector2.ZERO:
		var step := camera.global_basis * Vector3(move.x, -move.y, 0.0) / _px_per_metre(camera, at)
		_title.global_position += step
		_detail.global_position += step


## Crew names: only for the crew member at the pointer, or close up.
func _name_asked_for(camera: Camera3D, l: Label3D) -> bool:
	var view := camera.get_viewport().get_visible_rect().size
	if view.y / _px_per_metre(camera, l.global_position) <= NEAR_VIEW:
		return true
	if hovered != "" or pointer.x < 0.0:
		return false
	var body := camera.unproject_position(l.global_position - Vector3(0.0, 0.9, 0.0))
	return body.distance_to(pointer) <= POINTER_REACH * view.y / 720.0


static func _fade(l: Label3D, alpha: float) -> void:
	l.modulate.a = alpha
	l.outline_modulate.a = alpha


static func _px_per_metre(camera: Camera3D, at: Vector3) -> float:
	var view := camera.get_viewport().get_visible_rect().size
	var depth := maxf(0.1, (at - camera.global_position).dot(-camera.global_basis.z))
	if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		return view.y / camera.size
	return view.y / (2.0 * depth * tan(deg_to_rad(camera.fov) * 0.5))


static func _size(camera: Camera3D, l: Label3D, px: float) -> void:
	var unit := camera.get_viewport().get_visible_rect().size.y / 720.0
	var want_size := px * unit / float(l.font_size) / (_px_per_metre(camera, l.global_position) * l.pixel_size)
	var parent_scale := 1.0
	var parent := l.get_parent_node_3d()
	if parent != null:
		parent_scale = maxf(0.05, parent.global_basis.get_scale().y)
	l.scale = Vector3.ONE * (want_size / parent_scale)


## A label's rectangle in viewport pixels, outline and breathing room included.
static func rect_of(camera: Camera3D, l: Label3D) -> Rect2:
	var px := _px_per_metre(camera, l.global_position) * l.pixel_size * l.global_basis.get_scale().y
	var font := l.font if l.font != null else ThemeDB.fallback_font
	var lines := Loc.t(l.text).split("\n")
	var size := Vector2.ZERO
	for line in lines:
		size.x = maxf(size.x, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size).x)
	size.y = font.get_height(l.font_size) * float(lines.size()) + l.line_spacing * float(lines.size() - 1)
	size = (size + Vector2.ONE * float(l.outline_size)) * px
	var center := camera.unproject_position(l.global_position)
	match l.vertical_alignment:
		VERTICAL_ALIGNMENT_BOTTOM:
			center.y -= size.y * 0.5
		VERTICAL_ALIGNMENT_TOP:
			center.y += size.y * 0.5
	var pad := PAD * camera.get_viewport().get_visible_rect().size.y / 720.0
	return Rect2(center - size * 0.5 - pad, size + pad * 2.0)


func _hover_rect(camera: Camera3D) -> Rect2:
	var r := rect_of(camera, _title)
	return r.merge(rect_of(camera, _detail)) if _detail.text != "" else r

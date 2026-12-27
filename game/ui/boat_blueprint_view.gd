class_name BoatBlueprintView
extends Control
## Architectural side-elevation blueprint projected directly from the real 3D
## BoatModel ArrayMesh for all four hulls (skiff, cutter, longliner, trawler).
##
## Solid white lines show the boat as currently fitted; pale translucent lines
## show the next tier of parts that can be added. Numbered callouts 1-6 sit at
## each part's real 3D anchor with leader lines and click/hover selection.

signal part_clicked(slot: String)

const PART_ORDER: Array[String] = ["engine", "hull", "sonar", "icebox", "winch", "lights"]
const CREASE_COS: float = 0.78 # ~38.7 deg: keeps boxy/chamfer edges, hides round cylinder ribs
const MIN_SEG_LEN_M: float = 0.025
const BADGE_RADIUS: float = 10.5

const SOLID_COLOR := Color(0.95, 0.98, 1.0, 0.92)
const PALE_COLOR := Color(0.74, 0.88, 1.0, 0.44)
const LEADER_COLOR := Color(0.92, 0.96, 1.0, 0.78)
const BADGE_BG := Color("#F6FAFD")
const BADGE_TEXT := Color("#1C2B30")
const BADGE_SELECTED_BG := Color("#F0C44C")
const BADGE_HOVER_RING := Color("#F6EFE0")
const WATERLINE_COLOR := Color(0.74, 0.88, 1.0, 0.28)

## Pure 2D PackedVector2Array caches (zero GPU resources); still cleared in App.clear_caches().
static var _single_edge_cache: Dictionary = {} # BoatModel signature -> {"pts": PackedVector2Array, "keys": Dictionary, "bounds": Rect2}
static var _pair_edge_cache: Dictionary = {} # "sig_now|sig_next" -> {"solid": PackedVector2Array, "pale": PackedVector2Array, "bounds": Rect2}

var _hull_id: String = "skiff"
var _tiers_now: Dictionary = {}
var _tiers_next: Dictionary = {}
var _selected_part: String = "engine"
var _hovered_part: String = ""
var _show_callouts: bool = true

var _solid_pts := PackedVector2Array()
var _pale_pts := PackedVector2Array()
var _bounds := Rect2(-2.0, -0.5, 4.0, 2.5)
var _badge_centers: Dictionary = {} # slot -> Vector2 (local control coords)
var _anchor_points: Dictionary = {} # slot -> Vector2 (local control coords)


static func clear_caches() -> void:
	_single_edge_cache = {}
	_pair_edge_cache = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false


func configure(hull_id: String, tiers_now: Dictionary, tiers_next: Dictionary, selected_part: String = "engine", show_callouts: bool = true) -> void:
	_hull_id = hull_id if BoatModel.HULLS.has(hull_id) else "skiff"
	_tiers_now = tiers_now.duplicate()
	_tiers_next = tiers_next.duplicate()
	_selected_part = selected_part
	_show_callouts = show_callouts
	mouse_filter = Control.MOUSE_FILTER_STOP if show_callouts else Control.MOUSE_FILTER_IGNORE
	_rebuild_geometry()
	queue_redraw()


func set_selected_part(slot: String) -> void:
	if _selected_part == slot:
		return
	_selected_part = slot
	queue_redraw()


func get_solid_edge_count() -> int:
	return int(_solid_pts.size() / 2)


func get_pale_edge_count() -> int:
	return int(_pale_pts.size() / 2)


func get_callout_rects() -> Dictionary:
	_update_callout_layout()
	var out: Dictionary = {}
	for slot: String in PART_ORDER:
		if _badge_centers.has(slot):
			var c: Vector2 = _badge_centers[slot]
			out[slot] = Rect2(c - Vector2(BADGE_RADIUS, BADGE_RADIUS), Vector2(BADGE_RADIUS * 2.0, BADGE_RADIUS * 2.0))
	return out


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_update_callout_layout()
		queue_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT:
		if _hovered_part != "":
			_hovered_part = ""
			tooltip_text = ""
			queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not _show_callouts:
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var hit := _hit_badge(mm.position)
		if hit != _hovered_part:
			_hovered_part = hit
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hit != "" else Control.CURSOR_ARROW
			tooltip_text = _part_tooltip(hit) if hit != "" else ""
			queue_redraw()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var hit := _hit_badge(mb.position)
			if hit != "":
				part_clicked.emit(hit)
				accept_event()


func _hit_badge(pos: Vector2) -> String:
	_update_callout_layout()
	var best := ""
	var best_d := BADGE_RADIUS + 5.0
	for slot: String in PART_ORDER:
		if not _badge_centers.has(slot):
			continue
		var d := pos.distance_to(_badge_centers[slot] as Vector2)
		if d <= best_d:
			best_d = d
			best = slot
	return best


func _part_tooltip(slot: String) -> String:
	var names := {
		"engine": "Engine",
		"hull": "Hull",
		"sonar": "Sonar",
		"icebox": "Ice box",
		"winch": "Winch",
		"lights": "Lights",
	}
	var idx := PART_ORDER.find(slot) + 1
	return Loc.f("%d. %s", [idx, Loc.t(str(names.get(slot, slot.capitalize())))])


func _rebuild_geometry() -> void:
	var sig_now := BoatModel.signature_for(_hull_id, _tiers_now)
	var sig_next := BoatModel.signature_for(_hull_id, _tiers_next)
	var pair_key := "%s|%s" % [sig_now, sig_next]
	if not _pair_edge_cache.has(pair_key):
		var d_now := _extract_edges(_hull_id, _tiers_now)
		var d_next := _extract_edges(_hull_id, _tiers_next) if sig_next != sig_now else d_now
		var solid_pts: PackedVector2Array = d_now["pts"] as PackedVector2Array
		var solid_keys: Dictionary = d_now["keys"] as Dictionary
		var pale_pts := PackedVector2Array()
		if sig_next != sig_now:
			var next_pts: PackedVector2Array = d_next["pts"] as PackedVector2Array
			var next_seg_keys: Array = d_next["seg_keys"] as Array
			var seg_count := next_seg_keys.size()
			for i in range(seg_count):
				if not solid_keys.has(next_seg_keys[i]):
					pale_pts.append(next_pts[i * 2])
					pale_pts.append(next_pts[i * 2 + 1])
		var b_now: Rect2 = d_now["bounds"] as Rect2
		var b_next: Rect2 = d_next["bounds"] as Rect2
		var merged := b_now.merge(b_next)
		_pair_edge_cache[pair_key] = {
			"solid": solid_pts,
			"pale": pale_pts,
			"bounds": merged,
		}
	var cached: Dictionary = _pair_edge_cache[pair_key] as Dictionary
	_solid_pts = cached["solid"] as PackedVector2Array
	_pale_pts = cached["pale"] as PackedVector2Array
	_bounds = cached["bounds"] as Rect2
	_update_callout_layout()


static func _extract_edges(hull_id: String, tiers: Dictionary) -> Dictionary:
	var sig := BoatModel.signature_for(hull_id, tiers)
	if _single_edge_cache.has(sig):
		return _single_edge_cache[sig] as Dictionary

	var bm := BoatModel.create(hull_id, tiers)
	var hull_mi := bm.get_node_or_null("Hull") as MeshInstance3D
	var mesh: ArrayMesh = hull_mi.mesh as ArrayMesh if hull_mi != null else null
	var arrays: Array = mesh.surface_get_arrays(0) if (mesh != null and mesh.get_surface_count() > 0) else []
	bm.free()

	var pts := PackedVector2Array()
	var keys: Dictionary = {}
	var seg_keys: Array = []
	var min_p := Vector2(1e6, 1e6)
	var max_p := Vector2(-1e6, -1e6)

	if not arrays.is_empty():
		var raw_v: Variant = arrays[Mesh.ARRAY_VERTEX]
		var verts: PackedVector3Array = (raw_v as PackedVector3Array) if raw_v is PackedVector3Array else PackedVector3Array()
		var raw_idx: Variant = arrays[Mesh.ARRAY_INDEX]
		var has_idx := raw_idx is PackedInt32Array and not (raw_idx as PackedInt32Array).is_empty()
		var indices: PackedInt32Array = (raw_idx as PackedInt32Array) if has_idx else PackedInt32Array()
		var tri_count := int(indices.size() / 3) if has_idx else int(verts.size() / 3)

		# Map edge key -> [va: Vector3, vb: Vector3, first_n: Vector3, count: int, crease: bool, sil: bool]
		var edges3d: Dictionary = {}
		for t in range(tri_count):
			var i0 := indices[t * 3] if has_idx else t * 3
			var i1 := indices[t * 3 + 1] if has_idx else t * 3 + 1
			var i2 := indices[t * 3 + 2] if has_idx else t * 3 + 2
			var v0 := verts[i0]
			var v1 := verts[i1]
			var v2 := verts[i2]
			var fn := (v1 - v0).cross(v2 - v0)
			if fn.length_squared() < 1e-10:
				continue
			fn = fn.normalized()
			_accum_edge(edges3d, v0, v1, fn)
			_accum_edge(edges3d, v1, v2, fn)
			_accum_edge(edges3d, v2, v0, fn)

		for edge_var: Variant in edges3d.values():
			var e: Array = edge_var as Array
			var count := int(e[3])
			var is_crease := bool(e[4])
			var is_sil := bool(e[5])
			if not (count == 1 or is_crease or is_sil):
				continue
			var va: Vector3 = e[0] as Vector3
			var vb: Vector3 = e[1] as Vector3
			var p0 := Vector2(va.x, va.y)
			var p1 := Vector2(vb.x, vb.y)
			if p0.distance_to(p1) < MIN_SEG_LEN_M:
				continue
			var k2 := _key_2d(p0, p1)
			if keys.has(k2):
				continue
			keys[k2] = true
			seg_keys.append(k2)
			pts.append(p0)
			pts.append(p1)
			min_p.x = minf(min_p.x, minf(p0.x, p1.x))
			min_p.y = minf(min_p.y, minf(p0.y, p1.y))
			max_p.x = maxf(max_p.x, maxf(p0.x, p1.x))
			max_p.y = maxf(max_p.y, maxf(p0.y, p1.y))

	if min_p.x > max_p.x:
		min_p = Vector2(-2.0, -0.5)
		max_p = Vector2(2.0, 2.0)
	var out := {
		"pts": pts,
		"keys": keys,
		"seg_keys": seg_keys,
		"bounds": Rect2(min_p, max_p - min_p),
	}
	_single_edge_cache[sig] = out
	return out


static func _accum_edge(edges: Dictionary, a: Vector3, b: Vector3, fn: Vector3) -> void:
	var qa := Vector3i(roundi(a.x * 400.0), roundi(a.y * 400.0), roundi(a.z * 400.0))
	var qb := Vector3i(roundi(b.x * 400.0), roundi(b.y * 400.0), roundi(b.z * 400.0))
	if qa == qb:
		return
	var key := _ordered_3d_key(qa, qb)
	if not edges.has(key):
		edges[key] = [a, b, fn, 1, false, false]
		return
	var e: Array = edges[key] as Array
	var n0: Vector3 = e[2] as Vector3
	e[3] = int(e[3]) + 1
	if n0.dot(fn) < CREASE_COS:
		e[4] = true
	if (n0.z > 0.02 and fn.z < -0.02) or (n0.z < -0.02 and fn.z > 0.02):
		e[5] = true


static func _ordered_3d_key(a: Vector3i, b: Vector3i) -> String:
	var swap := false
	if a.x != b.x:
		swap = a.x > b.x
	elif a.y != b.y:
		swap = a.y > b.y
	else:
		swap = a.z > b.z
	var lo := b if swap else a
	var hi := a if swap else b
	return "%d,%d,%d|%d,%d,%d" % [lo.x, lo.y, lo.z, hi.x, hi.y, hi.z]


static func _key_2d(a: Vector2, b: Vector2) -> String:
	var ax := roundi(a.x * 65.0)
	var ay := roundi(a.y * 65.0)
	var bx := roundi(b.x * 65.0)
	var by := roundi(b.y * 65.0)
	if ax > bx or (ax == bx and ay > by):
		return "%d,%d|%d,%d" % [bx, by, ax, ay]
	return "%d,%d|%d,%d" % [ax, ay, bx, by]


## Real 3D anchor coordinates (in BoatModel boat space: bow = +X, up = +Y)
## derived directly from BoatModel.HULLS[hull_id].
func _part_anchors_3d() -> Dictionary:
	var spec: Dictionary = BoatModel.HULLS.get(_hull_id, BoatModel.HULLS["skiff"]) as Dictionary
	var sc: Vector3 = spec["scale"] as Vector3
	var k := float(spec["k"])
	var draft := BoatModel.DRAFT
	var seat := BoatModel.SEAT
	var half := BoatModel.half_extents(_hull_id)

	var engine_pt: Vector2
	match _hull_id:
		"skiff":
			engine_pt = Vector2(-1.86 * sc.z, (1.0 - draft) * sc.y + 0.16)
		"cutter":
			engine_pt = Vector2(0.18 * sc.z, (1.78 - draft) * sc.y + 0.34)
		"longliner":
			engine_pt = Vector2(-0.78 * sc.z, (1.98 - draft) * sc.y + 0.38)
		"trawler":
			engine_pt = Vector2(0.14 * sc.z, (seat + 0.58 - draft) * sc.y + 0.55)
		_:
			engine_pt = Vector2(-1.5 * sc.z, (1.0 - draft) * sc.y)

	var hull_pt := Vector2(half.x * 0.40, (0.58 - draft) * sc.y)
	var dome: Vector3 = spec["dome"] as Vector3
	var sonar_pt := Vector2(dome.z * sc.z, (dome.y - draft) * sc.y + float(spec["dome_pole"]) * k + 0.18 * k)
	var ice: Vector3 = spec["icebox"] as Vector3
	var icebox_pt := Vector2(ice.z * sc.z, (ice.y - draft) * sc.y + 0.34 * k)
	var winch_pt := Vector2(float(spec["stern_z"]) * sc.z, (seat - draft) * sc.y + float(spec["gantry_h"]) * k * 0.88)
	var lamps: Vector3 = spec["lamps"] as Vector3
	var lights_pt := Vector2(lamps.z * sc.z, (lamps.y - draft) * sc.y + float(spec["lamp_pole"]) * k + 0.08 * k)

	return {
		"engine": engine_pt,
		"hull": hull_pt,
		"sonar": sonar_pt,
		"icebox": icebox_pt,
		"winch": winch_pt,
		"lights": lights_pt,
	}


func _badge_offsets() -> Dictionary:
	match _hull_id:
		"cutter":
			return {
				"engine": Vector2(-22.0, -24.0),
				"hull": Vector2(18.0, 2.0),
				"sonar": Vector2(18.0, -18.0),
				"icebox": Vector2(-24.0, 20.0),
				"winch": Vector2(-24.0, -14.0),
				"lights": Vector2(30.0, -6.0),
			}
		"longliner":
			return {
				"engine": Vector2(-18.0, -24.0),
				"hull": Vector2(16.0, 4.0),
				"sonar": Vector2(8.0, -22.0),
				"icebox": Vector2(-24.0, 18.0),
				"winch": Vector2(-24.0, -12.0),
				"lights": Vector2(30.0, -14.0),
			}
		"trawler":
			return {
				"engine": Vector2(-24.0, -18.0),
				"hull": Vector2(16.0, 4.0),
				"sonar": Vector2(8.0, -18.0),
				"icebox": Vector2(-20.0, 18.0),
				"winch": Vector2(-24.0, -14.0),
				"lights": Vector2(32.0, -6.0),
			}
		_: # skiff
			return {
				"engine": Vector2(-24.0, -6.0),
				"hull": Vector2(18.0, 0.0),
				"sonar": Vector2(24.0, -10.0),
				"icebox": Vector2(-12.0, -32.0),
				"winch": Vector2(-22.0, -14.0),
				"lights": Vector2(34.0, 0.0),
			}


func _project_params() -> Dictionary:
	var pad_l := 32.0 if _show_callouts else 8.0
	var pad_r := 30.0 if _show_callouts else 8.0
	var pad_t := 22.0 if _show_callouts else 6.0
	var pad_b := 10.0 if _show_callouts else 6.0
	var avail_w := maxf(24.0, size.x - pad_l - pad_r)
	var avail_h := maxf(24.0, size.y - pad_t - pad_b)
	var bw := maxf(0.1, _bounds.size.x)
	var bh := maxf(0.1, _bounds.size.y)
	var scale := minf(avail_w / bw, avail_h / bh)
	var cx := pad_l + avail_w * 0.5
	var cy := pad_t + avail_h * 0.5
	var bcenter := _bounds.position + _bounds.size * 0.5
	return {"scale": scale, "cx": cx, "cy": cy, "bcenter": bcenter}


func _to_canvas(p: Vector2, prm: Dictionary) -> Vector2:
	var sc := float(prm["scale"])
	var bc: Vector2 = prm["bcenter"] as Vector2
	return Vector2(
		float(prm["cx"]) + (p.x - bc.x) * sc,
		float(prm["cy"]) - (p.y - bc.y) * sc
	)


func _update_callout_layout() -> void:
	_badge_centers.clear()
	_anchor_points.clear()
	if not _show_callouts or size.x < 40.0 or size.y < 40.0:
		return
	var prm := _project_params()
	var anchors3d := _part_anchors_3d()
	var offsets := _badge_offsets()
	var margin := BADGE_RADIUS + 3.0
	for slot: String in PART_ORDER:
		var a2 := _to_canvas(anchors3d[slot] as Vector2, prm)
		_anchor_points[slot] = a2
		var off: Vector2 = offsets.get(slot, Vector2(0.0, -20.0)) as Vector2
		var c := a2 + off
		c.x = clampf(c.x, margin, maxf(margin, size.x - margin))
		c.y = clampf(c.y, margin, maxf(margin, size.y - margin))
		_badge_centers[slot] = c

	# Deterministic pair separation so badges never overlap on any hull or viewport size.
	var min_dist := BADGE_RADIUS * 2.0 + 7.0
	for _iter in range(24):
		for i in range(PART_ORDER.size()):
			var si := PART_ORDER[i]
			var ci: Vector2 = _badge_centers[si] as Vector2
			for j in range(i + 1, PART_ORDER.size()):
				var sj := PART_ORDER[j]
				var cj: Vector2 = _badge_centers[sj] as Vector2
				var delta := cj - ci
				var d := delta.length()
				if d < min_dist:
					var dir := delta / d if d > 0.001 else Vector2(1.0, -0.3).normalized()
					if absf(dir.x) < 0.25 and (ci.y <= margin + 2.0 or cj.y <= margin + 2.0):
						dir = Vector2(1.0 if cj.x >= ci.x else -1.0, 0.2).normalized()
					var push := (min_dist - d) * 0.54
					ci -= dir * push
					cj += dir * push
					ci.x = clampf(ci.x, margin, maxf(margin, size.x - margin))
					ci.y = clampf(ci.y, margin, maxf(margin, size.y - margin))
					cj.x = clampf(cj.x, margin, maxf(margin, size.x - margin))
					cj.y = clampf(cj.y, margin, maxf(margin, size.y - margin))
					_badge_centers[si] = ci
					_badge_centers[sj] = cj


func _draw() -> void:
	if size.x < 12.0 or size.y < 12.0:
		return
	var prm := _project_params()

	# Subtle waterline tick under the hull
	if _show_callouts:
		var wl_y := _to_canvas(Vector2(0.0, 0.0), prm).y
		if wl_y > 8.0 and wl_y < size.y - 4.0:
			var x := 10.0
			while x < size.x - 10.0:
				var x2 := minf(x + 7.0, size.x - 10.0)
				draw_line(Vector2(x, wl_y), Vector2(x2, wl_y), WATERLINE_COLOR, 1.0, true)
				x += 12.0

	# Pale upgrade-preview lines first (under solid hull lines)
	var pale_w := 1.1 if _show_callouts else 0.9
	for i in range(0, _pale_pts.size(), 2):
		var a := _to_canvas(_pale_pts[i], prm)
		var b := _to_canvas(_pale_pts[i + 1], prm)
		draw_line(a, b, PALE_COLOR, pale_w, true)

	# Solid current-boat lines
	var solid_w := 1.4 if _show_callouts else 1.2
	for i in range(0, _solid_pts.size(), 2):
		var a := _to_canvas(_solid_pts[i], prm)
		var b := _to_canvas(_solid_pts[i + 1], prm)
		draw_line(a, b, SOLID_COLOR, solid_w, true)

	if not _show_callouts:
		return

	_update_callout_layout()
	var font := HarborKit.font_heading()
	var font_sz := 12

	# Draw non-selected callouts first, selected callout last so it stays on top
	var draw_order: Array[String] = []
	for slot: String in PART_ORDER:
		if slot != _selected_part:
			draw_order.append(slot)
	if PART_ORDER.has(_selected_part):
		draw_order.append(_selected_part)

	for slot: String in draw_order:
		if not _badge_centers.has(slot) or not _anchor_points.has(slot):
			continue
		var anchor: Vector2 = _anchor_points[slot] as Vector2
		var center: Vector2 = _badge_centers[slot] as Vector2
		var is_sel := slot == _selected_part
		var is_hov := slot == _hovered_part

		var dir := (center - anchor)
		var dist := dir.length()
		var line_col := BADGE_SELECTED_BG if is_sel else LEADER_COLOR
		if dist > BADGE_RADIUS + 2.0:
			var edge_pt := center - dir.normalized() * BADGE_RADIUS
			draw_line(anchor, edge_pt, line_col, 1.6 if is_sel else 1.2, true)
		draw_circle(anchor, 2.6 if is_sel else 2.2, line_col)

		if is_hov and not is_sel:
			draw_arc(center, BADGE_RADIUS + 2.5, 0.0, TAU, 24, BADGE_HOVER_RING, 1.6, true)

		var fill := BADGE_SELECTED_BG if is_sel else BADGE_BG
		draw_circle(center, BADGE_RADIUS, fill)
		draw_arc(center, BADGE_RADIUS, 0.0, TAU, 24, BADGE_TEXT, 1.8 if is_sel else 1.3, true)

		var num_str := str(PART_ORDER.find(slot) + 1)
		var tsize := font.get_string_size(num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz)
		var pos := Vector2(center.x - tsize.x * 0.5, center.y + font.get_ascent(font_sz) * 0.42)
		draw_string(font, pos, num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, BADGE_TEXT)

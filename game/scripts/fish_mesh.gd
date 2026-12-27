class_name FishMeshBuilder
extends RefCounted
## Code-built procedural 3D fish meshes for the Harbor Hook catalogue.
##
## Every species is built from smooth spline-lofted anatomical geometry with
## asymmetric cross-sections, sculpted snouts/jaws, curved multi-segment fins,
## 3D layered eyes, and 3D limbs for crustaceans/cephalopods.
##
## Model space: nose at +X, tail at -X, ~1.0 unit long on X at scale 1.0, so
## runtime and card scale are `base_length_cm / 100.0`.
##
## Vertex attribute contract (shared by fish_surface.gdshader & fish_swim.gdshader):
##   NORMAL  : smooth vertex normals on body/eyes/limbs; smooth fin sheet normals
##   TANGENT : analytical surface tangent (w = 1.0) for micro-scale & fin-ray shading
##   COLOR   : sRGB base/countershading colour (fallback & shader base)
##   UV      : body (u = nose 0 -> tail 1, v = belly 0 -> dorsal 1);
##             fin  (u = root 0 -> tip 1, v = leading 0 -> trailing 1);
##             eye  (u = radial 0 center -> 1 rim, v = bottom 0 -> top 1)
##   UV2.x   : part id (constant per triangle, zero bleed):
##             0.00 = body + head skin (operculum curve evaluated in fragment shader)
##             0.35 = fin (fin rays + soft translucent margin)
##             0.65 = eye (pupil + iris + limbal ring + wet cornea)
##             0.85 = hard/detail part (UV2.y < 0.35 chitin shell, 0.35..0.65 teeth, > 0.65 mouth/gill)
##             1.00 = emissive bioluminescent esca
##   UV2.y   : part parameter (fin ray density, body mouth/shell tint, etc.)
##
## Meshes are cached by `id|morph`; App.clear_caches() drops them (#10).

const MORPHS: Array[String] = ["normal", "golden", "albino", "spotted", "dusk"]
const PATTERNS: Array[String] = ["none", "stripes", "spots", "bands", "mottled", "speckles"]

const PART_BODY: float = 0.0
const PART_FIN: float = 0.35
const PART_EYE: float = 0.65
const PART_DETAIL: float = 0.85
const PART_EMISSIVE: float = 1.0

static var _cache: Dictionary = {}


## The mesh for one species and morph. Cached; never mutated afterwards.
static func mesh_for(species: Dictionary, morph: String = "normal") -> ArrayMesh:
	var sp_id := str(species.get("id", "fish"))
	var use_morph := morph if MORPHS.has(morph) else "normal"
	var key := "%s|%s" % [sp_id, use_morph]
	var cached: ArrayMesh = _cache.get(key, null)
	if cached != null:
		return cached
	var mesh := _build(species, use_morph)
	_cache[key] = mesh
	return mesh


## Drops the cached meshes (GPU resources). App.clear_caches() calls this.
static func clear_caches() -> void:
	_cache.clear()


static func triangle_count(mesh: ArrayMesh) -> int:
	if mesh == null:
		return 0
	return int(mesh.get_faces().size() / 3.0)


## Resolved sRGB colour palette for a species + morph (shared with FishMaterials).
static func palette_for(species: Dictionary, morph: String = "normal") -> Dictionary:
	var use_morph := morph if MORPHS.has(morph) else "normal"
	var back := _hex(species, "color", Color(0.55, 0.65, 0.70))
	var belly := _hex(species, "belly_color", Color(0.92, 0.95, 0.96))
	var fin := _hex(species, "fin_color", back.darkened(0.2))
	var pattern := _hex(species, "pattern_color", back.darkened(0.3))
	var iris := _hex(species, "iris_color", Color(0.84, 0.78, 0.56))
	var esca := Color(0.98, 0.84, 0.42)
	if str(species.get("id", "")) == "lantern_queen":
		esca = Color(1.0, 0.88, 0.35)
	match use_morph:
		"golden":
			back = Color(0.88, 0.65, 0.20)
			belly = Color(0.99, 0.94, 0.74)
			fin = Color(0.76, 0.50, 0.14)
			pattern = Color(0.56, 0.35, 0.08)
			iris = Color(0.98, 0.82, 0.30)
		"albino":
			back = Color(0.95, 0.90, 0.88)
			belly = Color(0.99, 0.98, 0.97)
			fin = Color(0.96, 0.76, 0.78)
			pattern = Color(0.88, 0.62, 0.66)
			iris = Color(0.92, 0.42, 0.46)
		"spotted":
			pattern = Color(0.14, 0.11, 0.09) if back.get_luminance() > 0.30 else Color(0.86, 0.82, 0.74)
		"dusk":
			back = Color(0.20, 0.24, 0.46)
			belly = Color(0.72, 0.77, 0.88)
			fin = Color(0.28, 0.32, 0.58)
			pattern = Color(0.46, 0.44, 0.72)
			iris = Color(0.72, 0.82, 0.98)
	return {
		"back": back,
		"belly": belly,
		"fin": fin,
		"pattern": pattern,
		"iris": iris,
		"esca": esca,
		"tooth": Color(0.92, 0.89, 0.80),
		"mouth": Color(0.11, 0.08, 0.08),
		"eye": Color(0.08, 0.08, 0.08),
	}


## Effective pattern name after morph override.
static func pattern_for(species: Dictionary, morph: String = "normal") -> String:
	if morph == "spotted":
		return "spots"
	var pat := str(species.get("pattern", "none"))
	return pat if PATTERNS.has(pat) else "none"


## Head-to-operculum UV.x position per body/sub_body (0.0 disables gill arc).
static func head_u_for(species: Dictionary) -> float:
	var body := str(species.get("body", "slim"))
	var sub := str(species.get("sub_body", ""))
	match body:
		"squid", "lobster", "crab":
			return 0.0
		"shark":
			return 0.0 # porbeagle has 5 sculpted gill slits instead of a bony operculum
		"angler":
			return 0.0 # soft deep-sea skin; gill opening tucked behind pectoral
		"blob":
			return 0.0 if sub == "monkfish" else 0.30
		"flat":
			return 0.24
		"eel":
			return 0.32 if sub == "garfish" else 0.17
		"tuna":
			return 0.25
		"round":
			return 0.28 if sub == "dory" else 0.27
		_:
			if sub == "wolffish":
				return 0.24
			if sub == "ling":
				return 0.21
			return 0.25


# --- Build dispatch -----------------------------------------------------------

static func _build(species: Dictionary, morph: String) -> ArrayMesh:
	var pal := palette_for(species, morph)
	var girth := _girth(species)
	var seed := absi(str(species.get("id", "fish")).hash())
	var body := str(species.get("body", "slim"))
	var sub := str(species.get("sub_body", ""))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match body:
		"round":
			_build_round(st, pal, sub, girth, seed)
		"flat":
			_build_flat(st, pal, sub, girth, seed)
		"eel":
			_build_eel(st, pal, sub, girth, seed)
		"tuna":
			_build_tuna(st, pal, girth, seed)
		"shark":
			_build_shark(st, pal, girth, seed)
		"angler":
			_build_angler(st, pal, girth, seed)
		"blob":
			_build_blob(st, pal, sub, girth, seed, float(species.get("base_length_cm", 40.0)))
		"squid":
			_build_squid(st, pal, sub, girth, seed)
		"lobster":
			_build_lobster(st, pal, girth, seed)
		"crab":
			_build_crab(st, pal, seed)
		_:
			_build_slim(st, pal, sub, str(species.get("id", "")), girth, seed)
	var mesh: ArrayMesh = st.commit()
	return mesh


static func _girth(species: Dictionary) -> float:
	var length_m := maxf(float(species.get("base_length_cm", 30.0)) / 100.0, 0.01)
	var weight := maxf(float(species.get("base_weight_kg", 1.0)), 0.01)
	var ratio := weight / pow(length_m, 3.0)
	return clampf(pow(ratio / 14.0, 0.25), 0.80, 1.30)


static func _hex(species: Dictionary, key: String, fallback: Color) -> Color:
	var raw := str(species.get(key, ""))
	return Color.from_string(raw, fallback) if raw != "" else fallback


static func _frac(seed: int, salt: int) -> float:
	return float(posmod(seed + salt * 7919, 1000)) / 1000.0


# --- Low-level vertex & spline loft primitives --------------------------------

static func _safe_tangent(dir: Vector3, normal: Vector3) -> Plane:
	var t := dir - normal * dir.dot(normal)
	if t.length_squared() < 0.000001:
		var alt := Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT
		t = alt.cross(normal)
	t = t.normalized()
	return Plane(t.x, t.y, t.z, 1.0)


static func _push_v(st: SurfaceTool, pos: Vector3, normal: Vector3, tan_dir: Vector3, col: Color, uv: Vector2, uv2: Vector2) -> void:
	var n := normal.normalized() if normal.length_squared() > 0.000001 else Vector3.UP
	st.set_normal(n)
	st.set_tangent(_safe_tangent(tan_dir, n))
	st.set_color(col)
	st.set_uv(uv)
	st.set_uv2(uv2)
	st.add_vertex(pos)


## Evaluates one station profile into a ring of `segs` points starting at belly (-PI/2).
## Profile dict keys: x, yt (dorsal half-height), yb (ventral half-height), z (half-width),
## cy (vertical center), cz (lateral S-bend center).
static func _cross_pt(r: Dictionary, j: int, segs: int, shape: Dictionary) -> Vector3:
	var th := -PI * 0.5 + TAU * float(j) / float(segs)
	var s := sin(th)
	var c := cos(th)
	var top_pow: float = float(shape.get("top_pow", 0.92))
	var bot_pow: float = float(shape.get("bot_pow", 0.95))
	var flank_pow: float = float(shape.get("flank_pow", 0.88))
	var dorsal_pinch: float = float(shape.get("dorsal_pinch", 0.78))
	var ventral_pinch: float = float(shape.get("ventral_pinch", 0.76))
	var y_off: float
	if s >= 0.0:
		y_off = pow(s, top_pow) * float(r["yt"])
	else:
		y_off = -pow(-s, bot_pow) * float(r["yb"])
	var pinch := 1.0
	if s > 0.0:
		pinch = lerpf(1.0, dorsal_pinch, s)
	elif s < 0.0:
		pinch = lerpf(1.0, ventral_pinch, -s)
	var z_off := signf(c) * pow(absf(c), flank_pow) * float(r["z"]) * pinch
	return Vector3(float(r["x"]), float(r["cy"]) + y_off, float(r["cz"]) + z_off)


## Arc-proportional dorsal/ventral UV coordinate: 0.0 belly -> 0.5 flanks -> 1.0 dorsal.
static func _ring_v_uv(j: int, segs: int) -> float:
	var half := float(segs) * 0.5
	var f := float(j)
	return f / half if f <= half else (float(segs) - f) / half


## Smooth Catmull-Rom interpolation across authored control rings.
static func _sample_spline(ctrl: Array[Dictionary], count: int) -> Array[Dictionary]:
	var n := ctrl.size()
	if n < 2 or count <= 2:
		return ctrl
	var out: Array[Dictionary] = []
	for k in range(count):
		var u := float(k) / float(count - 1)
		var pos := u * float(n - 1)
		var i1 := clampi(int(floor(pos)), 0, n - 2)
		var i0 := maxi(i1 - 1, 0)
		var i2 := mini(i1 + 1, n - 1)
		var i3 := mini(i1 + 2, n - 1)
		var t := pos - float(i1)
		out.append({
			"x": _cr(float(ctrl[i0]["x"]), float(ctrl[i1]["x"]), float(ctrl[i2]["x"]), float(ctrl[i3]["x"]), t),
			"yt": maxf(0.003, _cr(float(ctrl[i0]["yt"]), float(ctrl[i1]["yt"]), float(ctrl[i2]["yt"]), float(ctrl[i3]["yt"]), t)),
			"yb": maxf(0.003, _cr(float(ctrl[i0]["yb"]), float(ctrl[i1]["yb"]), float(ctrl[i2]["yb"]), float(ctrl[i3]["yb"]), t)),
			"z": maxf(0.003, _cr(float(ctrl[i0]["z"]), float(ctrl[i1]["z"]), float(ctrl[i2]["z"]), float(ctrl[i3]["z"]), t)),
			"cy": _cr(float(ctrl[i0]["cy"]), float(ctrl[i1]["cy"]), float(ctrl[i2]["cy"]), float(ctrl[i3]["cy"]), t),
			"cz": _cr(float(ctrl[i0]["cz"]), float(ctrl[i1]["cz"]), float(ctrl[i2]["cz"]), float(ctrl[i3]["cz"]), t),
		})
	return out


static func _cr(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


static func _station(x: float, yt: float, yb: float, z: float, cy: float = 0.0, cz: float = 0.0) -> Dictionary:
	return {"x": x, "yt": yt, "yb": yb, "z": z, "cy": cy, "cz": cz}


static func _scale_stations(base: Array[Dictionary], hs: float, ws: float, hump_x: float = 0.0, hump: float = 0.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in base:
		var x: float = float(s["x"])
		var bump := 1.0 + hump * exp(-pow((x - hump_x) / 0.25, 2.0))
		out.append({
			"x": x,
			"yt": float(s["yt"]) * hs * bump,
			"yb": float(s["yb"]) * hs * bump,
			"z": float(s["z"]) * ws * bump,
			"cy": float(s["cy"]) * hs,
			"cz": float(s["cz"]) * ws,
		})
	return out


## Smooth-shaded anatomical loft along rings (rings run tail -> nose).
## Emits smooth vertex normals, anatomical UVs, tangents, and countershaded COLOR.
static func _loft_smooth(
	st: SurfaceTool,
	rings: Array[Dictionary],
	segs: int,
	shape: Dictionary,
	pal: Dictionary,
	part_id: float = PART_BODY,
	uv2_y: float = 0.0,
	cap_tail_x: float = -0.46,
	cap_nose_x: float = 0.50,
	nose_cy_off: float = 0.0,
	jaw_tuck: float = 0.0
) -> void:
	var nr := rings.size()
	var x_min := minf(cap_tail_x, float(rings[0]["x"]))
	var x_max := maxf(cap_nose_x, float(rings[nr - 1]["x"]))
	var x_span := maxf(x_max - x_min, 0.01)
	var back: Color = pal["back"] as Color
	var belly: Color = pal["belly"] as Color
	var uv2 := Vector2(part_id, uv2_y)

	var pts: Array = []
	var centers: Array[Vector3] = []
	for i in range(nr):
		var r: Dictionary = rings[i]
		var ring_pts: Array[Vector3] = []
		var c_y := float(r["cy"])
		var c_z := float(r["cz"])
		centers.append(Vector3(float(r["x"]), c_y, c_z))
		for j in range(segs):
			var p := _cross_pt(r, j, segs, shape)
			# Subtle lower-jaw tuck on the front-most two rings for a natural fish lip/mouth line.
			if jaw_tuck > 0.0 and i >= nr - 2:
				var th := -PI * 0.5 + TAU * float(j) / float(segs)
				var sn := sin(th)
				if sn < -0.10 and sn > -0.75:
					var w := (1.0 if i == nr - 1 else 0.45) * jaw_tuck
					p.x -= w * 0.018
					p.y += w * 0.004
			ring_pts.append(p)
		pts.append(ring_pts)

	# Compute smooth normals per vertex.
	var norms: Array = []
	for i in range(nr):
		var ring_n: Array[Vector3] = []
		var r_cur: Array = pts[i]
		var r_prev: Array = pts[maxi(i - 1, 0)]
		var r_next: Array = pts[mini(i + 1, nr - 1)]
		var ctr := centers[i]
		for j in range(segs):
			var p: Vector3 = r_cur[j]
			var jp := (j - 1 + segs) % segs
			var jn := (j + 1) % segs
			var tu: Vector3 = (r_next[j] as Vector3) - (r_prev[j] as Vector3)
			var tv: Vector3 = (r_cur[jn] as Vector3) - (r_cur[jp] as Vector3)
			var n := tu.cross(tv)
			if n.length_squared() < 0.00000001:
				n = p - ctr
			n = n.normalized()
			if n.dot(p - ctr) < 0.0:
				n = -n
			ring_n.append(n)
		norms.append(ring_n)

	# Emit quads.
	for i in range(nr - 1):
		var r0: Array = pts[i]
		var r1: Array = pts[i + 1]
		var n0: Array = norms[i]
		var n1: Array = norms[i + 1]
		var u0 := clampf((x_max - float(rings[i]["x"])) / x_span, 0.0, 1.0)
		var u1 := clampf((x_max - float(rings[i + 1]["x"])) / x_span, 0.0, 1.0)
		var ctr := (centers[i] + centers[i + 1]) * 0.5
		for j in range(segs):
			var j2 := (j + 1) % segs
			var a: Vector3 = r0[j]
			var b: Vector3 = r0[j2]
			var c: Vector3 = r1[j2]
			var d: Vector3 = r1[j]
			var na: Vector3 = n0[j]
			var nb: Vector3 = n0[j2]
			var nc: Vector3 = n1[j2]
			var nd: Vector3 = n1[j]
			var v0 := _ring_v_uv(j, segs)
			var v1 := _ring_v_uv(j2, segs)
			var ca := belly.lerp(back, smoothstep(0.18, 0.66, v0))
			var cb := belly.lerp(back, smoothstep(0.18, 0.66, v1))
			var tan_a := (a - d).normalized() if (a - d).length_squared() > 0.000001 else Vector3(-1.0, 0.0, 0.0)
			var tan_b := (b - c).normalized() if (b - c).length_squared() > 0.000001 else Vector3(-1.0, 0.0, 0.0)
			_emit_smooth_tri(st, a, b, c, na, nb, nc, tan_a, tan_b, tan_b, ca, cb, cb, Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1), uv2, ctr)
			_emit_smooth_tri(st, a, c, d, na, nc, nd, tan_a, tan_b, tan_a, ca, cb, ca, Vector2(u0, v0), Vector2(u1, v1), Vector2(u1, v0), uv2, ctr)

	# Tail cap (blunt narrow end).
	var tail_tip := Vector3(cap_tail_x, float(rings[0]["cy"]), float(rings[0]["cz"]))
	var tail_n := Vector3(-1.0, 0.0, 0.0)
	var tail_col := belly.lerp(back, 0.5)
	var u_tail0 := clampf((x_max - float(rings[0]["x"])) / x_span, 0.0, 1.0)
	var tail_ctr := (centers[0] + tail_tip) * 0.5
	for j in range(segs):
		var j2 := (j + 1) % segs
		var a: Vector3 = (pts[0] as Array)[j]
		var b: Vector3 = (pts[0] as Array)[j2]
		var na: Vector3 = (norms[0] as Array)[j]
		var nb: Vector3 = (norms[0] as Array)[j2]
		var v0 := _ring_v_uv(j, segs)
		var v1 := _ring_v_uv(j2, segs)
		var ca := belly.lerp(back, smoothstep(0.18, 0.66, v0))
		var cb := belly.lerp(back, smoothstep(0.18, 0.66, v1))
		_emit_smooth_tri(st, a, b, tail_tip, na, nb, tail_n, Vector3(-1.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0), ca, cb, tail_col, Vector2(u_tail0, v0), Vector2(u_tail0, v1), Vector2(1.0, 0.5), uv2, tail_ctr)

	# Rounded snout cap (smooth nose dome rather than a sharp pencil point).
	var last := nr - 1
	var rn: Dictionary = rings[last]
	var nose_tip := Vector3(cap_nose_x, float(rn["cy"]) + nose_cy_off, float(rn["cz"]))
	var nose_n := Vector3(1.0, nose_cy_off * 2.0, 0.0).normalized()
	var nose_col := belly.lerp(back, 0.54)
	var u_nose0 := clampf((x_max - float(rn["x"])) / x_span, 0.0, 1.0)
	var nose_ctr := (centers[last] + nose_tip) * 0.5
	for j in range(segs):
		var j2 := (j + 1) % segs
		var a: Vector3 = (pts[last] as Array)[j]
		var b: Vector3 = (pts[last] as Array)[j2]
		var na: Vector3 = (norms[last] as Array)[j]
		var nb: Vector3 = (norms[last] as Array)[j2]
		var v0 := _ring_v_uv(j, segs)
		var v1 := _ring_v_uv(j2, segs)
		var ca := belly.lerp(back, smoothstep(0.18, 0.66, v0))
		var cb := belly.lerp(back, smoothstep(0.18, 0.66, v1))
		_emit_smooth_tri(st, a, b, nose_tip, na, nb, nose_n, Vector3(-1.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0), ca, cb, nose_col, Vector2(u_nose0, v0), Vector2(u_nose0, v1), Vector2(0.0, 0.5), uv2, nose_ctr)


static func _emit_smooth_tri(
	st: SurfaceTool,
	a: Vector3, b: Vector3, c: Vector3,
	na: Vector3, nb: Vector3, nc: Vector3,
	ta: Vector3, tb: Vector3, tc: Vector3,
	ca: Color, cb: Color, cc: Color,
	uva: Vector2, uvb: Vector2, uvc: Vector2,
	uv2: Vector2,
	center: Vector3
) -> void:
	var fn := (b - a).cross(c - a)
	if fn.length_squared() < 0.000000000001:
		return
	if fn.dot((a + b + c) / 3.0 - center) < 0.0:
		_push_v(st, a, na, ta, ca, uva, uv2)
		_push_v(st, c, nc, tc, cc, uvc, uv2)
		_push_v(st, b, nb, tb, cb, uvb, uv2)
	else:
		_push_v(st, a, na, ta, ca, uva, uv2)
		_push_v(st, b, nb, tb, cb, uvb, uv2)
		_push_v(st, c, nc, tc, cc, uvc, uv2)


## Smooth curved fin sheet (root -> mid -> tip). Single-sided geometry rendered
## cleanly on both faces via cull_disabled + FRONT_FACING normal flip in shader.
static func _curved_fin(
	st: SurfaceTool,
	roots: Array[Vector3],
	tips: Array[Vector3],
	normal_hint: Vector3,
	pal: Dictionary,
	ray_density: float = 12.0,
	camber: Vector3 = Vector3.ZERO,
	use_mid: bool = true,
	fin_color_override: Color = Color(-1.0, 0.0, 0.0)
) -> void:
	var n := mini(roots.size(), tips.size())
	if n < 2:
		return
	var base_col: Color = fin_color_override if fin_color_override.r >= 0.0 else (pal["fin"] as Color)
	var root_col := base_col.darkened(0.18)
	var mid_col := base_col
	var tip_col := base_col.lightened(0.12)
	var uv2 := Vector2(PART_FIN, ray_density)
	var rows: Array = []
	if use_mid:
		var mids: Array[Vector3] = []
		for i in range(n):
			var v := float(i) / float(n - 1)
			var arch := sin(v * PI)
			mids.append(roots[i].lerp(tips[i], 0.52) + camber * arch)
		rows = [roots, mids, tips]
	else:
		rows = [roots, tips]

	var row_u: Array[float] = []
	var row_c: Array[Color] = []
	if use_mid:
		row_u = [0.0, 0.52, 1.0]
		row_c = [root_col, mid_col, tip_col]
	else:
		row_u = [0.0, 1.0]
		row_c = [root_col, tip_col]
	var nh := normal_hint.normalized()

	for r in range(rows.size() - 1):
		var a_row: Array = rows[r]
		var b_row: Array = rows[r + 1]
		var u0: float = row_u[r]
		var u1: float = row_u[r + 1]
		var c0: Color = row_c[r]
		var c1: Color = row_c[r + 1]
		for i in range(n - 1):
			var v0 := float(i) / float(n - 1)
			var v1 := float(i + 1) / float(n - 1)
			var p00: Vector3 = a_row[i]
			var p01: Vector3 = a_row[i + 1]
			var p11: Vector3 = b_row[i + 1]
			var p10: Vector3 = b_row[i]
			var t0 := (p10 - p00).normalized() if (p10 - p00).length_squared() > 0.000001 else Vector3.UP
			var t1 := (p11 - p01).normalized() if (p11 - p01).length_squared() > 0.000001 else Vector3.UP
			_emit_fin_tri(st, p00, p01, p11, nh, t0, t1, t1, c0, c0, c1, Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1), uv2)
			_emit_fin_tri(st, p00, p11, p10, nh, t0, t1, t0, c0, c1, c1, Vector2(u0, v0), Vector2(u1, v1), Vector2(u1, v0), uv2)


static func _emit_fin_tri(
	st: SurfaceTool,
	a: Vector3, b: Vector3, c: Vector3,
	hint: Vector3,
	ta: Vector3, tb: Vector3, tc: Vector3,
	ca: Color, cb: Color, cc: Color,
	uva: Vector2, uvb: Vector2, uvc: Vector2,
	uv2: Vector2
) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 0.000000000001:
		return
	n = n.normalized()
	if n.dot(hint) < 0.0:
		n = -n
		_push_v(st, a, n, ta, ca, uva, uv2)
		_push_v(st, c, n, tc, cc, uvc, uv2)
		_push_v(st, b, n, tb, cb, uvb, uv2)
	else:
		_push_v(st, a, n, ta, ca, uva, uv2)
		_push_v(st, b, n, tb, cb, uvb, uv2)
		_push_v(st, c, n, tc, cc, uvc, uv2)


## 3D sculpted domed eye (8-sided spherical cap, 2 rings -> 24 tris per eye).
## UV.x = radial 0 (pupil center) -> 1 (socket rim); UV.y = vertical 0..1.
static func _eye_3d(st: SurfaceTool, at: Vector3, out_dir: Vector3, radius: float, pal: Dictionary) -> void:
	var out := out_dir.normalized()
	var ref_up := Vector3.UP if absf(out.y) < 0.92 else Vector3.RIGHT
	var side := ref_up.cross(out).normalized()
	var vup := out.cross(side).normalized()
	var iris: Color = pal["iris"] as Color
	var pupil: Color = pal["eye"] as Color
	var uv2 := Vector2(PART_EYE, 0.0)
	const SEGS := 8
	var apex := at + out * (radius * 0.44)
	var mid_pts: Array[Vector3] = []
	var mid_nrm: Array[Vector3] = []
	var rim_pts: Array[Vector3] = []
	var rim_nrm: Array[Vector3] = []
	var rim_vy: Array[float] = []
	for i in range(SEGS):
		var th := TAU * float(i) / float(SEGS)
		var cs := cos(th)
		var sn := sin(th)
		var radial := side * cs + vup * sn
		mid_pts.append(at + radial * (radius * 0.62) + out * (radius * 0.30))
		mid_nrm.append((out * 0.78 + radial * 0.62).normalized())
		rim_pts.append(at + radial * radius - out * (radius * 0.08))
		rim_nrm.append((out * 0.35 + radial * 0.94).normalized())
		rim_vy.append(0.5 + 0.5 * sn)
	for i in range(SEGS):
		var i2 := (i + 1) % SEGS
		var vy0 := rim_vy[i]
		var vy1 := rim_vy[i2]
		var m0 := mid_pts[i]
		var m1 := mid_pts[i2]
		var r0 := rim_pts[i]
		var r1 := rim_pts[i2]
		var mn0 := mid_nrm[i]
		var mn1 := mid_nrm[i2]
		var rn0 := rim_nrm[i]
		var rn1 := rim_nrm[i2]
		_emit_smooth_tri(st, apex, m0, m1, out, mn0, mn1, side, side, side, pupil, iris, iris, Vector2(0.0, 0.5), Vector2(0.58, vy0), Vector2(0.58, vy1), uv2, at - out * radius)
		_emit_smooth_tri(st, m0, r0, r1, mn0, rn0, rn1, side, side, side, iris, iris.darkened(0.25), iris.darkened(0.25), Vector2(0.58, vy0), Vector2(1.0, vy0), Vector2(1.0, vy1), uv2, at - out * radius)
		_emit_smooth_tri(st, m0, r1, m1, mn0, rn1, mn1, side, side, side, iris, iris.darkened(0.25), iris, Vector2(0.58, vy0), Vector2(1.0, vy1), Vector2(0.58, vy1), uv2, at - out * radius)


## Tapered 3D limb segment (4 or 5 sides) with smooth normals & clean UV/UV2.
static func _limb(
	st: SurfaceTool,
	a: Vector3, b: Vector3,
	ra: float, rb: float,
	col_top: Color, col_under: Color,
	part_id: float = PART_DETAIL,
	uv2_y: float = 0.15,
	sides: int = 4,
	cap_end: bool = true
) -> void:
	var along := b - a
	var length := along.length()
	if length < 0.0001:
		return
	along /= length
	var ref_up := Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT
	var side := along.cross(ref_up).normalized()
	var up := side.cross(along).normalized()
	var mid := (a + b) * 0.5
	var uv2 := Vector2(part_id, uv2_y)
	for i in range(sides):
		var th0 := TAU * float(i) / float(sides)
		var th1 := TAU * float(i + 1) / float(sides)
		var d0 := side * cos(th0) + up * sin(th0)
		var d1 := side * cos(th1) + up * sin(th1)
		var c0 := col_under.lerp(col_top, clampf(0.5 + d0.y * 0.6, 0.0, 1.0))
		var c1 := col_under.lerp(col_top, clampf(0.5 + d1.y * 0.6, 0.0, 1.0))
		var v0 := float(i) / float(sides)
		var v1 := float(i + 1) / float(sides)
		var p00 := a + d0 * ra
		var p01 := a + d1 * ra
		var p11 := b + d1 * rb
		var p10 := b + d0 * rb
		_emit_smooth_tri(st, p00, p01, p11, d0, d1, d1, along, along, along, c0, c1, c1, Vector2(0.0, v0), Vector2(0.0, v1), Vector2(1.0, v1), uv2, mid)
		_emit_smooth_tri(st, p00, p11, p10, d0, d1, d0, along, along, along, c0, c1, c0, Vector2(0.0, v0), Vector2(1.0, v1), Vector2(1.0, v0), uv2, mid)
		if cap_end:
			var tip := b + along * (rb * 0.75)
			_emit_smooth_tri(st, p10, p11, tip, d0, d1, along, along, along, along, c0, c1, col_top, Vector2(0.85, v0), Vector2(0.85, v1), Vector2(1.0, 0.5), uv2, mid)


## Multi-segment curved 3D tentacle / antenna / barbel / lure stalk.
static func _tube_chain(
	st: SurfaceTool,
	pts: Array[Vector3],
	radii: Array[float],
	col_top: Color,
	col_under: Color,
	part_id: float = PART_DETAIL,
	uv2_y: float = 0.15,
	sides: int = 4
) -> void:
	for i in range(pts.size() - 1):
		_limb(st, pts[i], pts[i + 1], radii[i], radii[i + 1], col_top, col_under, part_id, uv2_y, sides, i == pts.size() - 2)


## Smooth 2-ring geodesic orb (32 tris) for glowing angler esca or bony tubercles.
static func _bulb(st: SurfaceTool, at: Vector3, radius: float, col: Color, part_id: float, uv2_y: float = 0.0) -> void:
	var uv2 := Vector2(part_id, uv2_y)
	const SEGS := 8
	var top := at + Vector3(0.0, radius, 0.0)
	var bot := at - Vector3(0.0, radius, 0.0)
	var up_r: Array[Vector3] = []
	var up_n: Array[Vector3] = []
	var lo_r: Array[Vector3] = []
	var lo_n: Array[Vector3] = []
	var h_r := cos(0.55)
	var h_y := sin(0.55)
	for i in range(SEGS):
		var th := TAU * float(i) / float(SEGS)
		var cs := cos(th)
		var sn := sin(th)
		var nu := Vector3(cs * h_r, h_y, sn * h_r).normalized()
		var nl := Vector3(cs * h_r, -h_y, sn * h_r).normalized()
		up_n.append(nu)
		lo_n.append(nl)
		up_r.append(at + nu * radius)
		lo_r.append(at + nl * radius)
	for i in range(SEGS):
		var i2 := (i + 1) % SEGS
		var v0 := float(i) / float(SEGS)
		var v1 := float(i + 1) / float(SEGS)
		_emit_smooth_tri(st, top, up_r[i], up_r[i2], Vector3.UP, up_n[i], up_n[i2], Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, col.lightened(0.25), col, col, Vector2(0.5, 1.0), Vector2(v0, 0.72), Vector2(v1, 0.72), uv2, at)
		_emit_smooth_tri(st, up_r[i], lo_r[i], lo_r[i2], up_n[i], lo_n[i], lo_n[i2], Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, col, col.darkened(0.08), col.darkened(0.08), Vector2(v0, 0.72), Vector2(v0, 0.28), Vector2(v1, 0.28), uv2, at)
		_emit_smooth_tri(st, up_r[i], lo_r[i2], up_r[i2], up_n[i], lo_n[i2], up_n[i2], Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, col, col.darkened(0.08), col, Vector2(v0, 0.72), Vector2(v1, 0.28), Vector2(v1, 0.72), uv2, at)
		_emit_smooth_tri(st, bot, lo_r[i2], lo_r[i], Vector3.DOWN, lo_n[i2], lo_n[i], Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, col.darkened(0.14), col.darkened(0.08), col.darkened(0.08), Vector2(0.5, 0.0), Vector2(v1, 0.28), Vector2(v0, 0.28), uv2, at)


## Single conical tooth / fang (4-sided pyramid, 4 tris).
static func _tooth(st: SurfaceTool, base: Vector3, tip: Vector3, radius: float, col: Color) -> void:
	var along := (tip - base).normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := side.cross(along).normalized()
	var uv2 := Vector2(PART_DETAIL, 0.5)
	var ctr := base - along * radius
	for i in range(4):
		var th0 := TAU * float(i) / 4.0
		var th1 := TAU * float(i + 1) / 4.0
		var d0 := side * cos(th0) + up * sin(th0)
		var d1 := side * cos(th1) + up * sin(th1)
		_emit_smooth_tri(st, base + d0 * radius, base + d1 * radius, tip, d0, d1, along, along, along, along, col.darkened(0.12), col.darkened(0.12), col, Vector2(0.0, float(i) * 0.25), Vector2(0.0, float(i + 1) * 0.25), Vector2(1.0, 0.5), uv2, ctr)


## Standard flared caudal fin helper (forked, emarginate, lunate, or rounded).
static func _caudal_fin(
	st: SurfaceTool,
	base_x: float,
	tip_x: float,
	peduncle_h: float,
	span_up: float,
	span_lo: float,
	notch_depth: float,
	pal: Dictionary,
	ray_density: float = 16.0,
	base_cy: float = 0.0
) -> void:
	var roots: Array[Vector3] = [
		Vector3(base_x, base_cy + peduncle_h * 0.92, 0.0),
		Vector3(base_x + 0.008, base_cy + peduncle_h * 0.45, 0.0),
		Vector3(base_x + 0.010, base_cy, 0.0),
		Vector3(base_x + 0.008, base_cy - peduncle_h * 0.45, 0.0),
		Vector3(base_x, base_cy - peduncle_h * 0.92, 0.0),
	]
	var notch_x := lerpf(tip_x, base_x, notch_depth)
	var mid_x := lerpf(tip_x, notch_x, 0.32)
	var tips: Array[Vector3] = [
		Vector3(tip_x, base_cy + span_up, 0.0),
		Vector3(mid_x, base_cy + span_up * 0.56, 0.0),
		Vector3(notch_x, base_cy, 0.0),
		Vector3(mid_x, base_cy - span_lo * 0.56, 0.0),
		Vector3(tip_x, base_cy - span_lo, 0.0),
	]
	_curved_fin(st, roots, tips, Vector3(0.0, 0.0, 1.0), pal, ray_density, Vector3.ZERO, true)


## Curved paired pectoral fin angled downward & outward so the ribbed fan reads
## cleanly from both 3/4 side cards and overhead fishing angles.
static func _pectorals(
	st: SurfaceTool,
	x0: float, x1: float,
	y_root: float, z_root: float,
	span_x: float, span_y: float, span_z: float,
	pal: Dictionary,
	ray_density: float = 10.0
) -> void:
	var lift_y := maxf(span_y, 0.044)
	for side: float in [-1.0, 1.0]:
		var roots: Array[Vector3] = [
			Vector3(x0, y_root + 0.018, z_root * side),
			Vector3((x0 + x1) * 0.5, y_root, (z_root + 0.004) * side),
			Vector3(x1, y_root - 0.018, (z_root - 0.002) * side),
		]
		var tips: Array[Vector3] = [
			Vector3(x0 - span_x * 0.78, y_root - lift_y * 0.12, (z_root + span_z * 0.90) * side),
			Vector3(x0 - span_x, y_root - lift_y * 0.95, (z_root + span_z * 0.85) * side),
			Vector3(x1 - span_x * 0.58, y_root - lift_y * 1.25, (z_root + span_z * 0.42) * side),
		]
		_curved_fin(st, roots, tips, Vector3(0.0, 0.55, 0.85 * side), pal, ray_density, Vector3(0.0, 0.006, 0.014 * side), true)


## Curved paired ventral/pelvic fins.
static func _pelvics(
	st: SurfaceTool,
	x_front: float, x_back: float,
	y_root: float, z_root: float,
	drop_y: float, sweep_x: float, spread_z: float,
	pal: Dictionary
) -> void:
	for side: float in [-1.0, 1.0]:
		var roots: Array[Vector3] = [
			Vector3(x_front, y_root, z_root * side),
			Vector3((x_front + x_back) * 0.5, y_root - 0.003, z_root * side),
			Vector3(x_back, y_root, z_root * 0.7 * side),
		]
		var tips: Array[Vector3] = [
			Vector3(x_front - sweep_x * 0.65, y_root - drop_y * 0.95, (z_root + spread_z) * side),
			Vector3(x_back - sweep_x, y_root - drop_y, (z_root + spread_z * 0.75) * side),
			Vector3(x_back - sweep_x * 0.35, y_root - drop_y * 0.40, (z_root + spread_z * 0.25) * side),
		]
		_curved_fin(st, roots, tips, Vector3(0.0, 0.2, side), pal, 7.0, Vector3.ZERO, false)


# --- 1. SLIM: pelagic, mackerel, gadoid, ling, salmonid, bass, wolffish -------

static func _build_slim(st: SurfaceTool, pal: Dictionary, sub: String, sp_id: String, girth: float, seed: int) -> void:
	var hs := girth * (0.94 + 0.08 * _frac(seed, 1))
	var ws := girth * (0.90 + 0.10 * _frac(seed, 2))
	var use_sub := sub if sub != "" else "pelagic"
	match use_sub:
		"gadoid":
			_build_slim_gadoid(st, pal, sp_id, hs, ws, seed)
		"ling":
			_build_slim_ling(st, pal, hs, ws)
		"wolffish":
			_build_slim_wolffish(st, pal, hs, ws)
		"salmonid":
			_build_slim_salmonid(st, pal, hs, ws)
		"bass":
			_build_slim_bass(st, pal, hs, ws)
		"mackerel":
			_build_slim_mackerel(st, pal, hs, ws)
		_:
			_build_slim_pelagic(st, pal, hs, ws, seed)


static func _build_slim_pelagic(st: SurfaceTool, pal: Dictionary, hs: float, ws: float, seed: int) -> void:
	# Sardine, Herring, Sprat, Silver Widow: sleek ventral keel, deep forked tail.
	var ctrl: Array[Dictionary] = [
		_station(-0.37, 0.028, 0.026, 0.016, 0.0),
		_station(-0.28, 0.068, 0.064, 0.036, 0.0),
		_station(-0.14, 0.102, 0.106, 0.052, 0.0),
		_station(0.04, 0.112, 0.122, 0.058, 0.0),
		_station(0.20, 0.104, 0.106, 0.054, 0.004),
		_station(0.34, 0.074, 0.072, 0.040, 0.008),
		_station(0.44, 0.038, 0.036, 0.022, 0.008),
		_station(0.48, 0.017, 0.016, 0.010, 0.006),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws, 0.04, 0.03 * _frac(seed, 3)), 13)
	var shape := {"top_pow": 1.05, "bot_pow": 1.18, "flank_pow": 0.92, "dorsal_pinch": 0.72, "ventral_pinch": 0.62}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.39, 0.50, 0.005, 0.8)
	# Deeply forked graceful caudal fin
	_caudal_fin(st, -0.365, -0.50, 0.030 * hs, 0.128 * hs, 0.122 * hs, 0.52, pal, 16.0)
	# Single curved dorsal near center-back
	_curved_fin(st,
		[Vector3(0.08, 0.102 * hs, 0.0), Vector3(0.00, 0.106 * hs, 0.0), Vector3(-0.08, 0.098 * hs, 0.0), Vector3(-0.14, 0.088 * hs, 0.0)],
		[Vector3(0.02, 0.190 * hs, 0.0), Vector3(-0.05, 0.192 * hs, 0.0), Vector3(-0.11, 0.160 * hs, 0.0), Vector3(-0.16, 0.120 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 11.0)
	# Clean low anal fin
	_curved_fin(st,
		[Vector3(-0.12, -0.092 * hs, 0.0), Vector3(-0.20, -0.072 * hs, 0.0), Vector3(-0.28, -0.052 * hs, 0.0)],
		[Vector3(-0.15, -0.140 * hs, 0.0), Vector3(-0.23, -0.118 * hs, 0.0), Vector3(-0.30, -0.080 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 9.0, Vector3.ZERO, false)
	_pectorals(st, 0.24, 0.18, -0.032 * hs, 0.044 * ws, 0.12, 0.040 * hs, 0.078 * ws, pal, 10.0)
	_pelvics(st, 0.02, -0.04, -0.108 * hs, 0.012 * ws, 0.052 * hs, 0.055, 0.024 * ws, pal)
	for side: float in [-1.0, 1.0]:
		_eye_3d(st, Vector3(0.365, 0.026 * hs, 0.032 * ws * side), Vector3(0.14, 0.08, side), 0.025, pal)


static func _build_slim_mackerel(st: SurfaceTool, pal: Dictionary, hs: float, ws: float) -> void:
	# Atlantic Mackerel: fusiform torpedo, twin dorsals + 4 rear finlets, deeply forked tail.
	var ctrl: Array[Dictionary] = [
		_station(-0.38, 0.020, 0.020, 0.015, 0.0),
		_station(-0.28, 0.058, 0.056, 0.042, 0.0),
		_station(-0.12, 0.096, 0.096, 0.062, 0.0),
		_station(0.06, 0.104, 0.102, 0.066, 0.0),
		_station(0.22, 0.094, 0.092, 0.058, 0.002),
		_station(0.36, 0.064, 0.062, 0.038, 0.002),
		_station(0.45, 0.030, 0.028, 0.018, 0.0),
		_station(0.485, 0.012, 0.011, 0.008, 0.0),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws), 13)
	var shape := {"top_pow": 0.94, "bot_pow": 0.98, "flank_pow": 0.85, "dorsal_pinch": 0.84, "ventral_pinch": 0.80}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.395, 0.50, 0.0, 0.7)
	_caudal_fin(st, -0.375, -0.50, 0.022 * hs, 0.138 * hs, 0.132 * hs, 0.56, pal, 18.0)
	# Swept triangular 1st dorsal
	_curved_fin(st,
		[Vector3(0.14, 0.096 * hs, 0.0), Vector3(0.06, 0.100 * hs, 0.0), Vector3(-0.02, 0.094 * hs, 0.0)],
		[Vector3(0.06, 0.192 * hs, 0.0), Vector3(-0.02, 0.165 * hs, 0.0), Vector3(-0.05, 0.118 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 10.0)
	# Smaller 2nd dorsal + mirroring anal
	_curved_fin(st,
		[Vector3(-0.10, 0.088 * hs, 0.0), Vector3(-0.18, 0.072 * hs, 0.0)],
		[Vector3(-0.14, 0.142 * hs, 0.0), Vector3(-0.21, 0.108 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 8.0, Vector3.ZERO, false)
	_curved_fin(st,
		[Vector3(-0.11, -0.086 * hs, 0.0), Vector3(-0.19, -0.070 * hs, 0.0)],
		[Vector3(-0.15, -0.136 * hs, 0.0), Vector3(-0.22, -0.102 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 8.0, Vector3.ZERO, false)
	# 4 dorsal & 4 ventral finlets
	for i in range(4):
		var fx := -0.23 - 0.034 * float(i)
		var fy := lerpf(0.062, 0.028, float(i) / 3.0) * hs
		_curved_fin(st,
			[Vector3(fx + 0.012, fy, 0.0), Vector3(fx - 0.012, fy * 0.88, 0.0)],
			[Vector3(fx - 0.004, fy + 0.026 * hs, 0.0), Vector3(fx - 0.016, fy + 0.014 * hs, 0.0)],
			Vector3(0.0, 0.0, 1.0), pal, 4.0, Vector3.ZERO, false)
		_curved_fin(st,
			[Vector3(fx + 0.012, -fy, 0.0), Vector3(fx - 0.012, -fy * 0.88, 0.0)],
			[Vector3(fx - 0.004, -fy - 0.024 * hs, 0.0), Vector3(fx - 0.016, -fy - 0.013 * hs, 0.0)],
			Vector3(0.0, 0.0, 1.0), pal, 4.0, Vector3.ZERO, false)
	_pectorals(st, 0.23, 0.17, -0.016 * hs, 0.052 * ws, 0.125, 0.032 * hs, 0.082 * ws, pal, 10.0)
	_pelvics(st, 0.14, 0.08, -0.092 * hs, 0.016 * ws, 0.048 * hs, 0.052, 0.024 * ws, pal)
	for side: float in [-1.0, 1.0]:
		_eye_3d(st, Vector3(0.370, 0.022 * hs, 0.031 * ws * side), Vector3(0.16, 0.06, side), 0.023, pal)


static func _build_slim_gadoid(st: SurfaceTool, pal: Dictionary, sp_id: String, hs: float, ws: float, seed: int) -> void:
	# Cod, Haddock, Pollock, Pollack, Coalfish, Whiting, Hake:
	# Fuller shoulders, rounded snout, 3 dorsal fins (2 for hake), 2 anal fins, chin barbel.
	var ctrl: Array[Dictionary] = [
		_station(-0.37, 0.034, 0.032, 0.020, 0.0),
		_station(-0.26, 0.074, 0.066, 0.044, 0.0),
		_station(-0.10, 0.114, 0.104, 0.066, 0.0),
		_station(0.08, 0.128, 0.118, 0.074, 0.004),
		_station(0.24, 0.118, 0.106, 0.068, 0.004),
		_station(0.36, 0.088, 0.076, 0.052, 0.0),
		_station(0.445, 0.050, 0.044, 0.030, -0.004),
		_station(0.482, 0.024, 0.022, 0.016, -0.006),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws, 0.10, 0.04 * _frac(seed, 3)), 13)
	var shape := {"top_pow": 0.88, "bot_pow": 0.90, "flank_pow": 0.86, "dorsal_pinch": 0.82, "ventral_pinch": 0.80}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.39, 0.50, -0.008, 1.0)
	# Broad slightly concave / square-fan gadoid tail
	var notch := 0.24 if sp_id in ["pollock", "pollack", "coalfish"] else 0.12
	_caudal_fin(st, -0.365, -0.50, 0.036 * hs, 0.118 * hs, 0.114 * hs, notch, pal, 18.0)
	if sp_id == "hake":
		# Hake: short triangular 1st dorsal + long flowing 2nd dorsal
		_curved_fin(st,
			[Vector3(0.20, 0.118 * hs, 0.0), Vector3(0.12, 0.122 * hs, 0.0), Vector3(0.05, 0.120 * hs, 0.0)],
			[Vector3(0.14, 0.205 * hs, 0.0), Vector3(0.07, 0.190 * hs, 0.0), Vector3(0.03, 0.145 * hs, 0.0)],
			Vector3(0.0, 0.0, 1.0), pal, 10.0)
		_curved_fin(st,
			[Vector3(0.02, 0.118 * hs, 0.0), Vector3(-0.10, 0.108 * hs, 0.0), Vector3(-0.22, 0.082 * hs, 0.0), Vector3(-0.33, 0.044 * hs, 0.0)],
			[Vector3(-0.02, 0.172 * hs, 0.0), Vector3(-0.13, 0.165 * hs, 0.0), Vector3(-0.25, 0.138 * hs, 0.0), Vector3(-0.35, 0.080 * hs, 0.0)],
			Vector3(0.0, 0.0, 1.0), pal, 18.0)
	else:
		# Classic 3 dorsal fins (Cod / Haddock / Pollock / Coalfish / Whiting)
		var d1_tall := 0.228 * hs if sp_id == "haddock" else 0.202 * hs
		_curved_fin(st,
			[Vector3(0.22, 0.116 * hs, 0.0), Vector3(0.15, 0.122 * hs, 0.0), Vector3(0.08, 0.122 * hs, 0.0)],
			[Vector3(0.16, d1_tall, 0.0), Vector3(0.09, d1_tall * 0.90, 0.0), Vector3(0.06, 0.145 * hs, 0.0)],
			Vector3(0.0, 0.0, 1.0), pal, 9.0)
		_curved_fin(st,
			[Vector3(0.05, 0.120 * hs, 0.0), Vector3(-0.05, 0.112 * hs, 0.0), Vector3(-0.15, 0.096 * hs, 0.0)],
			[Vector3(0.01, 0.184 * hs, 0.0), Vector3(-0.08, 0.176 * hs, 0.0), Vector3(-0.17, 0.136 * hs, 0.0)],
			Vector3(0.0, 0.0, 1.0), pal, 11.0)
		_curved_fin(st,
			[Vector3(-0.18, 0.088 * hs, 0.0), Vector3(-0.26, 0.066 * hs, 0.0), Vector3(-0.34, 0.040 * hs, 0.0)],
			[Vector3(-0.21, 0.148 * hs, 0.0), Vector3(-0.29, 0.128 * hs, 0.0), Vector3(-0.36, 0.072 * hs, 0.0)],
			Vector3(0.0, 0.0, 1.0), pal, 9.0)
	# 2 anal fins
	_curved_fin(st,
		[Vector3(0.02, -0.108 * hs, 0.0), Vector3(-0.07, -0.100 * hs, 0.0), Vector3(-0.16, -0.082 * hs, 0.0)],
		[Vector3(-0.02, -0.162 * hs, 0.0), Vector3(-0.10, -0.152 * hs, 0.0), Vector3(-0.18, -0.114 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 10.0, Vector3.ZERO, false)
	_curved_fin(st,
		[Vector3(-0.19, -0.076 * hs, 0.0), Vector3(-0.26, -0.058 * hs, 0.0), Vector3(-0.34, -0.036 * hs, 0.0)],
		[Vector3(-0.22, -0.128 * hs, 0.0), Vector3(-0.29, -0.112 * hs, 0.0), Vector3(-0.36, -0.064 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 8.0, Vector3.ZERO, false)
	_pectorals(st, 0.25, 0.19, -0.020 * hs, 0.062 * ws, 0.125, 0.036 * hs, 0.088 * ws, pal, 11.0)
	_pelvics(st, 0.24, 0.18, -0.098 * hs, 0.018 * ws, 0.058 * hs, 0.060, 0.028 * ws, pal)
	# Chin barbel (classic Cod & Haddock hallmark)
	if sp_id in ["cod", "haddock", "whiting"]:
		var b_len := 0.044 if sp_id == "cod" else 0.026
		var barbel_col: Color = (pal["belly"] as Color).lerp(pal["fin"] as Color, 0.35)
		_tube_chain(st,
			[Vector3(0.445, -0.044 * hs, 0.0), Vector3(0.450, -0.044 * hs - b_len * 0.55, 0.0), Vector3(0.438, -0.044 * hs - b_len, 0.0)],
			[0.006, 0.004, 0.0015], barbel_col, barbel_col, PART_DETAIL, 0.1, 4)
	for side: float in [-1.0, 1.0]:
		_eye_3d(st, Vector3(0.365, 0.038 * hs, 0.044 * ws * side), Vector3(0.18, 0.12, side), 0.025, pal)


static func _build_slim_ling(st: SurfaceTool, pal: Dictionary, hs: float, ws: float) -> void:
	# Ling & Tusk: elongated muscular body, long continuous dorsal & anal, rounded fan tail, chin barbel.
	var ctrl: Array[Dictionary] = [
		_station(-0.40, 0.028, 0.026, 0.018, 0.0),
		_station(-0.26, 0.056, 0.052, 0.038, 0.0),
		_station(-0.08, 0.078, 0.074, 0.054, 0.0),
		_station(0.12, 0.084, 0.080, 0.058, 0.0),
		_station(0.28, 0.078, 0.074, 0.054, -0.002),
		_station(0.40, 0.058, 0.052, 0.040, -0.004),
		_station(0.465, 0.030, 0.028, 0.022, -0.006),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws), 13)
	var shape := {"top_pow": 0.90, "bot_pow": 0.90, "flank_pow": 0.84, "dorsal_pinch": 0.85, "ventral_pinch": 0.85}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.42, 0.50, -0.006, 0.9)
	# Rounded paddle caudal fin
	_caudal_fin(st, -0.395, -0.50, 0.030 * hs, 0.088 * hs, 0.086 * hs, -0.15, pal, 16.0)
	# Short 1st dorsal + long continuous 2nd dorsal
	_curved_fin(st,
		[Vector3(0.25, 0.076 * hs, 0.0), Vector3(0.18, 0.080 * hs, 0.0), Vector3(0.12, 0.080 * hs, 0.0)],
		[Vector3(0.20, 0.132 * hs, 0.0), Vector3(0.14, 0.128 * hs, 0.0), Vector3(0.10, 0.098 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 8.0, Vector3.ZERO, false)
	_curved_fin(st,
		[Vector3(0.09, 0.080 * hs, 0.0), Vector3(-0.08, 0.074 * hs, 0.0), Vector3(-0.24, 0.056 * hs, 0.0), Vector3(-0.38, 0.030 * hs, 0.0)],
		[Vector3(0.06, 0.128 * hs, 0.0), Vector3(-0.10, 0.126 * hs, 0.0), Vector3(-0.26, 0.106 * hs, 0.0), Vector3(-0.40, 0.066 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 24.0)
	_curved_fin(st,
		[Vector3(0.02, -0.074 * hs, 0.0), Vector3(-0.12, -0.066 * hs, 0.0), Vector3(-0.26, -0.050 * hs, 0.0), Vector3(-0.38, -0.028 * hs, 0.0)],
		[Vector3(-0.01, -0.116 * hs, 0.0), Vector3(-0.14, -0.110 * hs, 0.0), Vector3(-0.28, -0.092 * hs, 0.0), Vector3(-0.40, -0.060 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 20.0, Vector3.ZERO, false)
	_pectorals(st, 0.28, 0.22, -0.016 * hs, 0.048 * ws, 0.105, 0.028 * hs, 0.072 * ws, pal, 10.0)
	_pelvics(st, 0.28, 0.23, -0.070 * hs, 0.014 * ws, 0.048 * hs, 0.048, 0.022 * ws, pal)
	var barbel_col: Color = (pal["belly"] as Color).lerp(pal["fin"] as Color, 0.35)
	_tube_chain(st,
		[Vector3(0.455, -0.032 * hs, 0.0), Vector3(0.458, -0.032 * hs - 0.026, 0.0), Vector3(0.445, -0.032 * hs - 0.048, 0.0)],
		[0.006, 0.004, 0.0015], barbel_col, barbel_col, PART_DETAIL, 0.1, 4)
	for side: float in [-1.0, 1.0]:
		_eye_3d(st, Vector3(0.390, 0.028 * hs, 0.036 * ws * side), Vector3(0.18, 0.12, side), 0.021, pal)


static func _build_slim_salmonid(st: SurfaceTool, pal: Dictionary, hs: float, ws: float) -> void:
	# Sea Trout: athletic streamlined trout, adipose fin, broad square-emarginate tail.
	var ctrl: Array[Dictionary] = [
		_station(-0.37, 0.040, 0.038, 0.022, 0.0),
		_station(-0.26, 0.078, 0.074, 0.044, 0.0),
		_station(-0.10, 0.114, 0.110, 0.062, 0.0),
		_station(0.08, 0.120, 0.118, 0.066, 0.0),
		_station(0.24, 0.108, 0.102, 0.060, 0.0),
		_station(0.37, 0.076, 0.070, 0.044, -0.002),
		_station(0.455, 0.038, 0.036, 0.024, -0.004),
		_station(0.486, 0.017, 0.016, 0.011, -0.004),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws), 13)
	var shape := {"top_pow": 0.90, "bot_pow": 0.92, "flank_pow": 0.88, "dorsal_pinch": 0.80, "ventral_pinch": 0.78}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.39, 0.50, -0.004, 1.0)
	_caudal_fin(st, -0.365, -0.50, 0.042 * hs, 0.126 * hs, 0.122 * hs, 0.18, pal, 18.0)
	# Dorsal fin
	_curved_fin(st,
		[Vector3(0.09, 0.114 * hs, 0.0), Vector3(0.00, 0.114 * hs, 0.0), Vector3(-0.09, 0.106 * hs, 0.0)],
		[Vector3(0.02, 0.200 * hs, 0.0), Vector3(-0.06, 0.194 * hs, 0.0), Vector3(-0.12, 0.145 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 12.0)
	# Iconic fleshy adipose fin near tail
	_curved_fin(st,
		[Vector3(-0.22, 0.080 * hs, 0.0), Vector3(-0.28, 0.062 * hs, 0.0)],
		[Vector3(-0.27, 0.116 * hs, 0.0), Vector3(-0.31, 0.088 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 4.0, Vector3.ZERO, false)
	# Anal fin
	_curved_fin(st,
		[Vector3(-0.14, -0.098 * hs, 0.0), Vector3(-0.22, -0.080 * hs, 0.0), Vector3(-0.28, -0.062 * hs, 0.0)],
		[Vector3(-0.19, -0.158 * hs, 0.0), Vector3(-0.26, -0.140 * hs, 0.0), Vector3(-0.30, -0.096 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 10.0, Vector3.ZERO, false)
	_pectorals(st, 0.25, 0.19, -0.030 * hs, 0.052 * ws, 0.125, 0.042 * hs, 0.082 * ws, pal, 10.0)
	_pelvics(st, 0.02, -0.04, -0.110 * hs, 0.016 * ws, 0.056 * hs, 0.060, 0.028 * ws, pal)
	for side: float in [-1.0, 1.0]:
		_eye_3d(st, Vector3(0.375, 0.030 * hs, 0.036 * ws * side), Vector3(0.16, 0.08, side), 0.023, pal)


static func _build_slim_bass(st: SurfaceTool, pal: Dictionary, hs: float, ws: float) -> void:
	# European Sea Bass: sleek silver predator, spiny 1st dorsal + soft 2nd dorsal, forked tail.
	var ctrl: Array[Dictionary] = [
		_station(-0.37, 0.036, 0.034, 0.020, 0.0),
		_station(-0.26, 0.076, 0.072, 0.040, 0.0),
		_station(-0.10, 0.118, 0.110, 0.058, 0.0),
		_station(0.08, 0.128, 0.118, 0.062, 0.0),
		_station(0.24, 0.112, 0.104, 0.056, 0.002),
		_station(0.37, 0.076, 0.072, 0.040, 0.002),
		_station(0.455, 0.036, 0.034, 0.022, 0.0),
		_station(0.486, 0.016, 0.015, 0.010, 0.0),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws), 13)
	var shape := {"top_pow": 0.92, "bot_pow": 0.96, "flank_pow": 0.90, "dorsal_pinch": 0.76, "ventral_pinch": 0.74}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.39, 0.50, 0.0, 0.9)
	_caudal_fin(st, -0.365, -0.50, 0.038 * hs, 0.128 * hs, 0.124 * hs, 0.34, pal, 18.0)
	# Spiny 1st dorsal
	_curved_fin(st,
		[Vector3(0.18, 0.116 * hs, 0.0), Vector3(0.10, 0.122 * hs, 0.0), Vector3(0.02, 0.120 * hs, 0.0), Vector3(-0.04, 0.114 * hs, 0.0)],
		[Vector3(0.14, 0.214 * hs, 0.0), Vector3(0.06, 0.218 * hs, 0.0), Vector3(-0.01, 0.184 * hs, 0.0), Vector3(-0.06, 0.132 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 10.0)
	# Soft 2nd dorsal + anal
	_curved_fin(st,
		[Vector3(-0.07, 0.110 * hs, 0.0), Vector3(-0.16, 0.094 * hs, 0.0), Vector3(-0.24, 0.074 * hs, 0.0)],
		[Vector3(-0.10, 0.188 * hs, 0.0), Vector3(-0.19, 0.166 * hs, 0.0), Vector3(-0.26, 0.115 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 12.0)
	_curved_fin(st,
		[Vector3(-0.09, -0.102 * hs, 0.0), Vector3(-0.18, -0.084 * hs, 0.0), Vector3(-0.25, -0.066 * hs, 0.0)],
		[Vector3(-0.13, -0.168 * hs, 0.0), Vector3(-0.21, -0.148 * hs, 0.0), Vector3(-0.27, -0.102 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 10.0, Vector3.ZERO, false)
	_pectorals(st, 0.24, 0.18, -0.022 * hs, 0.052 * ws, 0.125, 0.036 * hs, 0.082 * ws, pal, 10.0)
	_pelvics(st, 0.18, 0.11, -0.104 * hs, 0.016 * ws, 0.058 * hs, 0.062, 0.026 * ws, pal)
	for side: float in [-1.0, 1.0]:
		_eye_3d(st, Vector3(0.370, 0.032 * hs, 0.034 * ws * side), Vector3(0.16, 0.08, side), 0.024, pal)


static func _build_slim_wolffish(st: SurfaceTool, pal: Dictionary, hs: float, ws: float) -> void:
	# Atlantic Wolffish: massive blunt bulldog head, visible fang teeth, long high dorsal ribbon.
	var ctrl: Array[Dictionary] = [
		_station(-0.40, 0.024, 0.022, 0.016, 0.0),
		_station(-0.26, 0.056, 0.052, 0.036, 0.0),
		_station(-0.08, 0.086, 0.080, 0.054, 0.0),
		_station(0.12, 0.106, 0.096, 0.066, 0.004),
		_station(0.28, 0.114, 0.098, 0.070, 0.006),
		_station(0.40, 0.104, 0.086, 0.064, 0.002),
		_station(0.47, 0.074, 0.060, 0.048, -0.004),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws), 13)
	var shape := {"top_pow": 0.82, "bot_pow": 0.85, "flank_pow": 0.82, "dorsal_pinch": 0.86, "ventral_pinch": 0.84}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.42, 0.50, -0.010, 1.2)
	_caudal_fin(st, -0.395, -0.50, 0.026 * hs, 0.074 * hs, 0.072 * hs, -0.18, pal, 14.0)
	# Long continuous high dorsal fin running from nape to tail
	_curved_fin(st,
		[Vector3(0.30, 0.110 * hs, 0.0), Vector3(0.12, 0.104 * hs, 0.0), Vector3(-0.08, 0.084 * hs, 0.0), Vector3(-0.24, 0.058 * hs, 0.0), Vector3(-0.38, 0.028 * hs, 0.0)],
		[Vector3(0.27, 0.174 * hs, 0.0), Vector3(0.09, 0.172 * hs, 0.0), Vector3(-0.11, 0.150 * hs, 0.0), Vector3(-0.27, 0.118 * hs, 0.0), Vector3(-0.40, 0.064 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 28.0)
	_curved_fin(st,
		[Vector3(0.04, -0.084 * hs, 0.0), Vector3(-0.12, -0.070 * hs, 0.0), Vector3(-0.26, -0.048 * hs, 0.0), Vector3(-0.38, -0.024 * hs, 0.0)],
		[Vector3(0.00, -0.124 * hs, 0.0), Vector3(-0.15, -0.112 * hs, 0.0), Vector3(-0.28, -0.088 * hs, 0.0), Vector3(-0.40, -0.054 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 18.0, Vector3.ZERO, false)
	# Broad fan pectorals
	_pectorals(st, 0.28, 0.20, -0.024 * hs, 0.060 * ws, 0.115, 0.042 * hs, 0.092 * ws, pal, 12.0)
	# Prominent canine fangs on blunt jaw ("Teeth like a saw")
	var tooth_col: Color = pal["tooth"] as Color
	for i in range(6):
		var tz := lerpf(-0.032, 0.032, float(i) / 5.0) * ws
		var up_y := -0.022 * hs
		_tooth(st, Vector3(0.478, up_y + 0.012, tz), Vector3(0.494, up_y - 0.014, tz * 0.9), 0.0055, tooth_col)
	for side: float in [-1.0, 1.0]:
		_eye_3d(st, Vector3(0.405, 0.056 * hs, 0.050 * ws * side), Vector3(0.24, 0.20, side), 0.022, pal)


# --- 2. ROUND: bream, redfish, john_dory, wrasse, trophy legends --------------

static func _build_round(st: SurfaceTool, pal: Dictionary, sub: String, girth: float, seed: int) -> void:
	var hs := girth * (0.94 + 0.08 * _frac(seed, 1))
	var ws := girth * (0.82 + 0.10 * _frac(seed, 2))
	if sub == "dory":
		_build_round_dory(st, pal, hs, ws * 0.62)
		return
	var is_wrasse := sub == "wrasse"
	var is_trophy := sub == "trophy"
	var ctrl: Array[Dictionary]
	if is_wrasse:
		ctrl = [
			_station(-0.36, 0.048, 0.046, 0.022, 0.0),
			_station(-0.24, 0.106, 0.100, 0.044, 0.0),
			_station(-0.06, 0.146, 0.138, 0.058, 0.0),
			_station(0.12, 0.148, 0.138, 0.060, 0.002),
			_station(0.28, 0.120, 0.110, 0.052, 0.0),
			_station(0.40, 0.072, 0.066, 0.036, -0.004),
			_station(0.47, 0.032, 0.030, 0.018, -0.006),
		]
	else:
		# Bream, Redfish, Old Copperjaw, Harbor King: deep arched profile
		var jaw_drop := -0.014 if is_trophy else -0.006
		ctrl = [
			_station(-0.36, 0.042, 0.040, 0.020, 0.0),
			_station(-0.25, 0.118, 0.106, 0.042, 0.0),
			_station(-0.08, 0.184, 0.168, 0.060, 0.004),
			_station(0.10, 0.194, 0.172, 0.064, 0.004),
			_station(0.26, 0.154, 0.132, 0.056, -0.002),
			_station(0.38, 0.098, 0.084, 0.040, jaw_drop),
			_station(0.46, 0.046, 0.042, 0.022, jaw_drop),
		]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws, 0.04, 0.04 * _frac(seed, 3)), 13)
	var shape := {"top_pow": 0.90, "bot_pow": 0.94, "flank_pow": 0.96, "dorsal_pinch": 0.72, "ventral_pinch": 0.72}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.38, 0.50, -0.008, 1.1)
	# Caudal fin (rounded fan for wrasse, broad forked/emarginate for bream/redfish/trophy)
	var notch := -0.18 if is_wrasse else (0.20 if is_trophy else 0.34)
	_caudal_fin(st, -0.355, -0.50, 0.046 * hs, 0.140 * hs, 0.134 * hs, notch, pal, 18.0)
	# Long curved arched dorsal sail
	var dh := 0.215 * hs if is_wrasse else 0.278 * hs
	var dy_base := 0.138 * hs if is_wrasse else 0.180 * hs
	_curved_fin(st,
		[Vector3(0.20, dy_base * 0.90, 0.0), Vector3(0.08, dy_base, 0.0), Vector3(-0.06, dy_base * 0.96, 0.0), Vector3(-0.18, dy_base * 0.76, 0.0), Vector3(-0.27, dy_base * 0.52, 0.0)],
		[Vector3(0.14, dh * 0.96, 0.0), Vector3(0.02, dh, 0.0), Vector3(-0.11, dh * 0.94, 0.0), Vector3(-0.22, dh * 0.80, 0.0), Vector3(-0.30, dy_base * 0.78, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 18.0)
	# Anal sail
	var ah := 0.195 * hs if is_wrasse else 0.242 * hs
	var ay_base := 0.126 * hs if is_wrasse else 0.156 * hs
	_curved_fin(st,
		[Vector3(0.02, -ay_base, 0.0), Vector3(-0.10, -ay_base * 0.92, 0.0), Vector3(-0.22, -ay_base * 0.66, 0.0)],
		[Vector3(-0.03, -ah, 0.0), Vector3(-0.15, -ah * 0.92, 0.0), Vector3(-0.26, -ay_base * 0.90, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 14.0)
	_pectorals(st, 0.23, 0.17, -0.022 * hs, 0.052 * ws, 0.145, 0.044 * hs, 0.086 * ws, pal, 12.0)
	_pelvics(st, 0.18, 0.10, -(0.125 if is_wrasse else 0.154) * hs, 0.016 * ws, 0.072 * hs, 0.070, 0.028 * ws, pal)
	var eye_y := 0.046 * hs if is_wrasse else 0.058 * hs
	var eye_r := 0.028 if not is_wrasse else 0.024
	for side: float in [-1.0, 1.0]:
		_eye_3d(st, Vector3(0.335, eye_y, 0.040 * ws * side), Vector3(0.18, 0.10, side), eye_r, pal)


static func _build_round_dory(st: SurfaceTool, pal: Dictionary, hs: float, ws: float) -> void:
	# John Dory: tall wafer-thin oval, steep brow, filamentous spiny dorsal plumes.
	var ctrl: Array[Dictionary] = [
		_station(-0.37, 0.036, 0.034, 0.014, 0.0),
		_station(-0.26, 0.130, 0.122, 0.028, 0.0),
		_station(-0.08, 0.210, 0.194, 0.040, 0.0),
		_station(0.10, 0.214, 0.196, 0.042, 0.0),
		_station(0.25, 0.174, 0.156, 0.038, -0.008),
		_station(0.37, 0.112, 0.102, 0.028, -0.018),
		_station(0.46, 0.050, 0.046, 0.016, -0.028),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws), 13)
	var shape := {"top_pow": 0.96, "bot_pow": 0.96, "flank_pow": 1.05, "dorsal_pinch": 0.65, "ventral_pinch": 0.65}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.39, 0.50, -0.030, 1.2)
	_caudal_fin(st, -0.365, -0.50, 0.040 * hs, 0.122 * hs, 0.118 * hs, -0.14, pal, 16.0)
	# Dramatic tall filamentous spiny 1st dorsal (signature John Dory silhouette!)
	_curved_fin(st,
		[Vector3(0.20, 0.182 * hs, 0.0), Vector3(0.12, 0.205 * hs, 0.0), Vector3(0.04, 0.208 * hs, 0.0), Vector3(-0.04, 0.202 * hs, 0.0), Vector3(-0.12, 0.182 * hs, 0.0)],
		[Vector3(0.12, 0.355 * hs, 0.0), Vector3(0.02, 0.385 * hs, 0.0), Vector3(-0.08, 0.340 * hs, 0.0), Vector3(-0.15, 0.285 * hs, 0.0), Vector3(-0.20, 0.220 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 12.0)
	# Soft rear dorsal & sweeping anal fin
	_curved_fin(st,
		[Vector3(-0.14, 0.175 * hs, 0.0), Vector3(-0.24, 0.128 * hs, 0.0), Vector3(-0.33, 0.068 * hs, 0.0)],
		[Vector3(-0.18, 0.232 * hs, 0.0), Vector3(-0.28, 0.184 * hs, 0.0), Vector3(-0.36, 0.106 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 12.0, Vector3.ZERO, false)
	_curved_fin(st,
		[Vector3(0.06, -0.186 * hs, 0.0), Vector3(-0.10, -0.172 * hs, 0.0), Vector3(-0.24, -0.120 * hs, 0.0), Vector3(-0.33, -0.062 * hs, 0.0)],
		[Vector3(0.00, -0.270 * hs, 0.0), Vector3(-0.15, -0.248 * hs, 0.0), Vector3(-0.28, -0.176 * hs, 0.0), Vector3(-0.36, -0.098 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 16.0)
	_pectorals(st, 0.22, 0.17, -0.010 * hs, 0.036 * ws, 0.10, 0.032 * hs, 0.068 * ws, pal, 9.0)
	_pelvics(st, 0.22, 0.15, -0.156 * hs, 0.010 * ws, 0.115 * hs, 0.080, 0.022 * ws, pal)
	for side: float in [-1.0, 1.0]:
		_eye_3d(st, Vector3(0.320, 0.098 * hs, 0.028 * ws * side), Vector3(0.16, 0.10, side), 0.028, pal)


# --- 3. FLAT: flounder, plaice, turbot, halibut, greywall ---------------------

static func _build_flat(st: SurfaceTool, pal: Dictionary, sub: String, girth: float, seed: int) -> void:
	var hs := girth * (0.94 + 0.08 * _frac(seed, 1))
	var ws := girth * (0.96 + 0.08 * _frac(seed, 2))
	var is_turbot := sub == "turbot"
	var is_halibut := sub == "halibut"
	var w_mult := 1.24 if is_turbot else (0.88 if is_halibut else 1.02)
	var ctrl: Array[Dictionary] = [
		_station(-0.36, 0.018, 0.008, 0.044 * w_mult, 0.0),
		_station(-0.25, 0.036, 0.014, 0.125 * w_mult, 0.0),
		_station(-0.08, 0.050, 0.018, 0.188 * w_mult, 0.0),
		_station(0.10, 0.052, 0.018, 0.194 * w_mult, 0.0),
		_station(0.26, 0.044, 0.016, 0.152 * w_mult, 0.0),
		_station(0.38, 0.032, 0.012, 0.092 * w_mult, 0.0),
		_station(0.46, 0.016, 0.007, 0.038 * w_mult, 0.0),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws, 0.04, 0.04 * _frac(seed, 3)), 13)
	# Domed eyed dorsal side, nearly flat pale blind underside
	var shape := {"top_pow": 0.78, "bot_pow": 0.65, "flank_pow": 0.88, "dorsal_pinch": 0.90, "ventral_pinch": 0.92}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.38, 0.50, 0.0, 0.6)
	# Continuous flowing perimeter dorsal & anal fringe fins on both sides
	for side: float in [-1.0, 1.0]:
		var f_roots: Array[Vector3] = []
		var f_tips: Array[Vector3] = []
		for i in range(1, rings.size() - 1):
			var r: Dictionary = rings[i]
			var x: float = float(r["x"])
			var z: float = float(r["z"])
			var t := float(i - 1) / float(rings.size() - 3)
			var flare := sin(t * PI) * (0.068 if is_turbot else 0.058) + 0.014
			f_roots.append(Vector3(x, 0.002, (z - 0.008) * side))
			f_tips.append(Vector3(x - 0.012, 0.001, (z + flare) * side))
		_curved_fin(st, f_roots, f_tips, Vector3(0.0, 1.0, 0.0), pal, 28.0, Vector3.ZERO, false)
	# Broad horizontal caudal fan (concave crescent on halibut/greywall, rounded on plaice/flounder/turbot)
	var notch := 0.24 if is_halibut else -0.18
	var tip_x := -0.50
	var base_x := -0.36
	var notch_x := lerpf(tip_x, base_x, notch)
	var mid_x := lerpf(tip_x, notch_x, 0.34)
	var c_span := (0.118 if is_halibut else 0.098) * ws
	_curved_fin(st,
		[Vector3(base_x, 0.004, 0.038 * ws), Vector3(base_x + 0.006, 0.005, 0.018 * ws), Vector3(base_x + 0.008, 0.005, 0.0), Vector3(base_x + 0.006, 0.005, -0.018 * ws), Vector3(base_x, 0.004, -0.038 * ws)],
		[Vector3(tip_x, 0.002, c_span), Vector3(mid_x, 0.002, c_span * 0.56), Vector3(notch_x, 0.002, 0.0), Vector3(mid_x, 0.002, -c_span * 0.56), Vector3(tip_x, 0.002, -c_span)],
		Vector3(0.0, 1.0, 0.0), pal, 16.0)
	# Small dorsal pectoral fin on the eyed side
	_curved_fin(st,
		[Vector3(0.24, 0.038 * hs, 0.020 * ws), Vector3(0.20, 0.040 * hs, -0.015 * ws)],
		[Vector3(0.14, 0.056 * hs, 0.048 * ws), Vector3(0.12, 0.052 * hs, -0.005 * ws)],
		Vector3(0.0, 1.0, 0.0), pal, 8.0, Vector3.ZERO, false)
	# Both elevated 3D orbital eyes on the upper eyed side (natural asymmetric migration)
	_eye_3d(st, Vector3(0.355, 0.034 * hs, 0.036 * ws), Vector3(0.18, 0.96, 0.16), 0.022, pal)
	_eye_3d(st, Vector3(0.312, 0.037 * hs, -0.030 * ws), Vector3(0.16, 0.96, -0.14), 0.022, pal)


# --- 4. EEL: conger_eel, garfish ----------------------------------------------

static func _build_eel(st: SurfaceTool, pal: Dictionary, sub: String, girth: float, seed: int) -> void:
	var hs := girth * (0.90 + 0.08 * _frac(seed, 1))
	var ws := girth * (0.86 + 0.10 * _frac(seed, 2))
	if sub == "garfish":
		_build_eel_garfish(st, pal, hs, ws)
		return
	# Conger Eel: muscular serpentine body with subtle organic S-curve & continuous dorsal-caudal-anal ribbon.
	var ctrl: Array[Dictionary] = [
		_station(-0.46, 0.010, 0.010, 0.008, 0.0, 0.018),
		_station(-0.34, 0.026, 0.024, 0.022, 0.0, -0.012),
		_station(-0.18, 0.042, 0.040, 0.034, 0.0, -0.022),
		_station(0.00, 0.050, 0.048, 0.040, 0.0, 0.006),
		_station(0.18, 0.052, 0.048, 0.042, 0.002, 0.016),
		_station(0.33, 0.046, 0.042, 0.038, 0.002, 0.004),
		_station(0.43, 0.034, 0.030, 0.028, -0.002, 0.0),
		_station(0.48, 0.018, 0.016, 0.016, -0.004, 0.0),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws), 15)
	var shape := {"top_pow": 0.88, "bot_pow": 0.88, "flank_pow": 0.84, "dorsal_pinch": 0.90, "ventral_pinch": 0.90}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.50, 0.50, -0.005, 1.1)
	# Continuous flowing dorsal-to-tail ribbon following the S-curve
	var d_roots: Array[Vector3] = []
	var d_tips: Array[Vector3] = []
	for i in range(0, rings.size() - 3):
		var r: Dictionary = rings[i]
		var t := float(i) / float(rings.size() - 4)
		var fh := lerpf(0.014, 0.042, sin(t * PI * 0.88)) * hs
		d_roots.append(Vector3(float(r["x"]), float(r["cy"]) + float(r["yt"]) - 0.004, float(r["cz"])))
		d_tips.append(Vector3(float(r["x"]) - 0.012, float(r["cy"]) + float(r["yt"]) + fh, float(r["cz"])))
	_curved_fin(st, d_roots, d_tips, Vector3(0.0, 0.0, 1.0), pal, 32.0, Vector3.ZERO, false)
	# Continuous rear anal ribbon
	var a_roots: Array[Vector3] = []
	var a_tips: Array[Vector3] = []
	for i in range(0, rings.size() - 6):
		var r: Dictionary = rings[i]
		var t := float(i) / float(rings.size() - 7)
		var fh := lerpf(0.012, 0.030, sin(t * PI * 0.9)) * hs
		a_roots.append(Vector3(float(r["x"]), float(r["cy"]) - float(r["yb"]) + 0.004, float(r["cz"])))
		a_tips.append(Vector3(float(r["x"]) - 0.012, float(r["cy"]) - float(r["yb"]) - fh, float(r["cz"])))
	_curved_fin(st, a_roots, a_tips, Vector3(0.0, 0.0, 1.0), pal, 24.0, Vector3.ZERO, false)
	# Small rounded gill-edge pectorals
	_pectorals(st, 0.31, 0.27, -0.006 * hs, 0.036 * ws, 0.068, 0.018 * hs, 0.042 * ws, pal, 8.0)
	for side: float in [-1.0, 1.0]:
		_eye_3d(st, Vector3(0.415, 0.018 * hs, 0.026 * ws * side), Vector3(0.18, 0.16, side), 0.016, pal)


static func _build_eel_garfish(st: SurfaceTool, pal: Dictionary, hs: float, ws: float) -> void:
	# Garfish ("All beak and bones"): long needle beak, slender silver body, rear-set dorsal/anal, forked tail.
	var ctrl: Array[Dictionary] = [
		_station(-0.40, 0.016, 0.016, 0.012, 0.0),
		_station(-0.24, 0.036, 0.034, 0.024, 0.0),
		_station(-0.04, 0.046, 0.044, 0.030, 0.0),
		_station(0.14, 0.044, 0.042, 0.028, 0.0),
		_station(0.25, 0.036, 0.034, 0.024, 0.002),
		_station(0.32, 0.016, 0.015, 0.012, 0.002),
		_station(0.42, 0.009, 0.009, 0.007, 0.001),
		_station(0.49, 0.004, 0.004, 0.004, 0.0),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws), 15)
	var shape := {"top_pow": 0.95, "bot_pow": 1.05, "flank_pow": 0.92, "dorsal_pinch": 0.80, "ventral_pinch": 0.72}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.415, 0.505, 0.0, 0.5)
	_caudal_fin(st, -0.395, -0.50, 0.018 * hs, 0.086 * hs, 0.094 * hs, 0.48, pal, 14.0)
	# Rear-set opposed dorsal & anal fins (signature needlefish silhouette!)
	_curved_fin(st,
		[Vector3(-0.16, 0.040 * hs, 0.0), Vector3(-0.25, 0.034 * hs, 0.0), Vector3(-0.34, 0.022 * hs, 0.0)],
		[Vector3(-0.20, 0.094 * hs, 0.0), Vector3(-0.28, 0.072 * hs, 0.0), Vector3(-0.36, 0.044 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 12.0, Vector3.ZERO, false)
	_curved_fin(st,
		[Vector3(-0.15, -0.038 * hs, 0.0), Vector3(-0.24, -0.032 * hs, 0.0), Vector3(-0.34, -0.020 * hs, 0.0)],
		[Vector3(-0.19, -0.094 * hs, 0.0), Vector3(-0.27, -0.070 * hs, 0.0), Vector3(-0.36, -0.042 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 12.0, Vector3.ZERO, false)
	_pectorals(st, 0.16, 0.12, -0.008 * hs, 0.026 * ws, 0.082, 0.018 * hs, 0.048 * ws, pal, 8.0)
	_pelvics(st, -0.04, -0.08, -0.042 * hs, 0.008 * ws, 0.034 * hs, 0.040, 0.016 * ws, pal)
	for side: float in [-1.0, 1.0]:
		_eye_3d(st, Vector3(0.265, 0.016 * hs, 0.020 * ws * side), Vector3(0.14, 0.06, side), 0.017, pal)


# --- 5. TUNA: bluefin_tuna, storm_tuna ----------------------------------------

static func _build_tuna(st: SurfaceTool, pal: Dictionary, girth: float, seed: int) -> void:
	var hs := girth * (0.95 + 0.06 * _frac(seed, 1))
	var ws := girth * (0.92 + 0.08 * _frac(seed, 2))
	var ctrl: Array[Dictionary] = [
		_station(-0.42, 0.015, 0.015, 0.024, 0.0), # lateral keel widens peduncle in Z!
		_station(-0.32, 0.054, 0.050, 0.046, 0.0),
		_station(-0.16, 0.114, 0.110, 0.092, 0.0),
		_station(0.04, 0.136, 0.134, 0.110, 0.0),
		_station(0.20, 0.118, 0.114, 0.096, 0.0),
		_station(0.34, 0.078, 0.074, 0.066, 0.0),
		_station(0.44, 0.036, 0.034, 0.032, 0.0),
		_station(0.485, 0.013, 0.012, 0.012, 0.0),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws), 13)
	var shape := {"top_pow": 0.90, "bot_pow": 0.90, "flank_pow": 0.84, "dorsal_pinch": 0.86, "ventral_pinch": 0.86}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.435, 0.50, 0.0, 0.8)
	# Wide-chord powerful lunate crescent tail (real tuna proportion!)
	var tail_roots: Array[Vector3] = [
		Vector3(-0.405, 0.022 * hs, 0.0),
		Vector3(-0.415, 0.012 * hs, 0.0),
		Vector3(-0.420, 0.0, 0.0),
		Vector3(-0.415, -0.012 * hs, 0.0),
		Vector3(-0.405, -0.022 * hs, 0.0),
	]
	var tail_tips: Array[Vector3] = [
		Vector3(-0.500, 0.210 * hs, 0.0),
		Vector3(-0.472, 0.108 * hs, 0.0),
		Vector3(-0.445, 0.0, 0.0),
		Vector3(-0.472, -0.104 * hs, 0.0),
		Vector3(-0.500, -0.204 * hs, 0.0),
	]
	_curved_fin(st, tail_roots, tail_tips, Vector3(0.0, 0.0, 1.0), pal, 22.0, Vector3(0.016, 0.0, 0.0), true)
	# Swept 1st dorsal
	_curved_fin(st,
		[Vector3(0.18, 0.122 * hs, 0.0), Vector3(0.09, 0.132 * hs, 0.0), Vector3(0.00, 0.130 * hs, 0.0), Vector3(-0.08, 0.122 * hs, 0.0)],
		[Vector3(0.12, 0.228 * hs, 0.0), Vector3(0.02, 0.205 * hs, 0.0), Vector3(-0.06, 0.168 * hs, 0.0), Vector3(-0.11, 0.134 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 12.0)
	# Sickle-shaped 2nd dorsal + mirroring anal
	_curved_fin(st,
		[Vector3(-0.10, 0.118 * hs, 0.0), Vector3(-0.16, 0.104 * hs, 0.0), Vector3(-0.21, 0.090 * hs, 0.0)],
		[Vector3(-0.17, 0.226 * hs, 0.0), Vector3(-0.21, 0.176 * hs, 0.0), Vector3(-0.23, 0.115 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 10.0)
	_curved_fin(st,
		[Vector3(-0.11, -0.112 * hs, 0.0), Vector3(-0.17, -0.098 * hs, 0.0), Vector3(-0.22, -0.084 * hs, 0.0)],
		[Vector3(-0.18, -0.214 * hs, 0.0), Vector3(-0.22, -0.166 * hs, 0.0), Vector3(-0.24, -0.108 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 10.0)
	# 5 yellow-tinted tuna finlets top & bottom!
	var finlet_col := Color(0.84, 0.72, 0.28).lerp(pal["fin"] as Color, 0.35)
	for i in range(5):
		var fx := -0.24 - 0.032 * float(i)
		var fy := lerpf(0.080, 0.028, float(i) / 4.0) * hs
		_curved_fin(st,
			[Vector3(fx + 0.011, fy, 0.0), Vector3(fx - 0.011, fy * 0.86, 0.0)],
			[Vector3(fx - 0.005, fy + 0.026 * hs, 0.0), Vector3(fx - 0.016, fy + 0.012 * hs, 0.0)],
			Vector3(0.0, 0.0, 1.0), pal, 4.0, Vector3.ZERO, false, finlet_col)
		_curved_fin(st,
			[Vector3(fx + 0.011, -fy, 0.0), Vector3(fx - 0.011, -fy * 0.86, 0.0)],
			[Vector3(fx - 0.005, -fy - 0.024 * hs, 0.0), Vector3(fx - 0.016, -fy - 0.012 * hs, 0.0)],
			Vector3(0.0, 0.0, 1.0), pal, 4.0, Vector3.ZERO, false, finlet_col)
	# Long swept blade pectorals + pelvics
	_pectorals(st, 0.21, 0.15, -0.024 * hs, 0.090 * ws, 0.18, 0.044 * hs, 0.108 * ws, pal, 12.0)
	_pelvics(st, 0.14, 0.08, -0.118 * hs, 0.022 * ws, 0.056 * hs, 0.062, 0.028 * ws, pal)
	for side: float in [-1.0, 1.0]:
		_eye_3d(st, Vector3(0.365, 0.026 * hs, 0.052 * ws * side), Vector3(0.20, 0.08, side), 0.022, pal)


# --- 6. SHARK: porbeagle ------------------------------------------------------

static func _build_shark(st: SurfaceTool, pal: Dictionary, girth: float, seed: int) -> void:
	var hs := girth * (0.94 + 0.06 * _frac(seed, 1))
	var ws := girth * (0.92 + 0.06 * _frac(seed, 2))
	var ctrl: Array[Dictionary] = [
		_station(-0.40, 0.014, 0.014, 0.022, 0.0), # caudal lateral keel
		_station(-0.30, 0.048, 0.042, 0.042, 0.0),
		_station(-0.14, 0.096, 0.082, 0.078, 0.004),
		_station(0.06, 0.118, 0.098, 0.092, 0.006),
		_station(0.22, 0.104, 0.086, 0.084, 0.006),
		_station(0.34, 0.072, 0.056, 0.062, 0.010),
		_station(0.43, 0.040, 0.028, 0.036, 0.014), # overhanging conical shark snout
		_station(0.48, 0.016, 0.012, 0.016, 0.014),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws), 13)
	var shape := {"top_pow": 0.90, "bot_pow": 0.72, "flank_pow": 0.86, "dorsal_pinch": 0.84, "ventral_pinch": 0.92}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.415, 0.50, 0.012, 0.4)
	# Strong heterocercal lunate shark tail (upper lobe longer + subterminal notch)
	var t_roots: Array[Vector3] = [
		Vector3(-0.388, 0.020 * hs, 0.0),
		Vector3(-0.398, 0.010 * hs, 0.0),
		Vector3(-0.402, 0.0, 0.0),
		Vector3(-0.398, -0.010 * hs, 0.0),
		Vector3(-0.388, -0.020 * hs, 0.0),
	]
	var t_tips: Array[Vector3] = [
		Vector3(-0.500, 0.215 * hs, 0.0),
		Vector3(-0.462, 0.115 * hs, 0.0),
		Vector3(-0.432, -0.004 * hs, 0.0),
		Vector3(-0.460, -0.096 * hs, 0.0),
		Vector3(-0.486, -0.175 * hs, 0.0),
	]
	_curved_fin(st, t_roots, t_tips, Vector3(0.0, 0.0, 1.0), pal, 14.0, Vector3(0.018, 0.0, 0.0), true)
	# Iconic curved 1st dorsal fin with smooth leading edge & trailing notch
	_curved_fin(st,
		[Vector3(0.15, 0.110 * hs, 0.0), Vector3(0.08, 0.118 * hs, 0.0), Vector3(0.01, 0.116 * hs, 0.0), Vector3(-0.05, 0.108 * hs, 0.0), Vector3(-0.09, 0.102 * hs, 0.0)],
		[Vector3(0.09, 0.186 * hs, 0.0), Vector3(0.03, 0.246 * hs, 0.0), Vector3(-0.03, 0.262 * hs, 0.0), Vector3(-0.06, 0.174 * hs, 0.0), Vector3(-0.11, 0.122 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 8.0)
	# Small 2nd dorsal, pelvic, and anal fins
	_curved_fin(st,
		[Vector3(-0.24, 0.066 * hs, 0.0), Vector3(-0.30, 0.048 * hs, 0.0)],
		[Vector3(-0.29, 0.106 * hs, 0.0), Vector3(-0.33, 0.072 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 5.0, Vector3.ZERO, false)
	_curved_fin(st,
		[Vector3(-0.25, -0.056 * hs, 0.0), Vector3(-0.31, -0.040 * hs, 0.0)],
		[Vector3(-0.30, -0.092 * hs, 0.0), Vector3(-0.34, -0.062 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 5.0, Vector3.ZERO, false)
	_pelvics(st, -0.10, -0.18, -0.076 * hs, 0.028 * ws, 0.050 * hs, 0.065, 0.048 * ws, pal)
	# Broad swept wing-like shark pectorals
	for side: float in [-1.0, 1.0]:
		_curved_fin(st,
			[Vector3(0.18, -0.052 * hs, 0.070 * ws * side), Vector3(0.11, -0.058 * hs, 0.078 * ws * side), Vector3(0.04, -0.056 * hs, 0.074 * ws * side)],
			[Vector3(0.06, -0.088 * hs, 0.175 * ws * side), Vector3(-0.04, -0.078 * hs, 0.215 * ws * side), Vector3(-0.05, -0.056 * hs, 0.125 * ws * side)],
			Vector3(0.0, 1.0, 0.2 * side), pal, 9.0, Vector3(0.0, 0.012, 0.012 * side), true)
	# Underslung crescent shark mouth recess tucked cleanly onto the ventral jaw contour
	var mouth_col: Color = pal["mouth"] as Color
	var m_uv2 := Vector2(PART_DETAIL, 0.85)
	var m_pts: Array[Vector3] = [
		Vector3(0.392, -0.026 * hs, 0.0),
		Vector3(0.365, -0.034 * hs, 0.030 * ws),
		Vector3(0.354, -0.040 * hs, 0.020 * ws),
		Vector3(0.362, -0.042 * hs, 0.0),
		Vector3(0.354, -0.040 * hs, -0.020 * ws),
		Vector3(0.365, -0.034 * hs, -0.030 * ws),
	]
	for i in range(1, m_pts.size() - 1):
		_emit_fin_tri(st, m_pts[0], m_pts[i], m_pts[i + 1], Vector3(0.2, -1.0, 0.0), Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, mouth_col, mouth_col, mouth_col, Vector2(0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, 0.5), m_uv2)
	# 5 crisp shark gill slits on each side + dark pelagic shark eye
	var gill_col := (pal["back"] as Color).darkened(0.62)
	for side: float in [-1.0, 1.0]:
		for i in range(5):
			var gx := 0.268 - 0.016 * float(i)
			var gz := (0.078 + 0.003 * float(i)) * ws * side
			var gy_top := 0.034 * hs
			var gy_bot := -0.032 * hs
			_emit_fin_tri(st,
				Vector3(gx + 0.004, gy_top, gz),
				Vector3(gx - 0.003, gy_top - 0.004, gz + 0.003 * side),
				Vector3(gx - 0.006, gy_bot, gz + 0.002 * side),
				Vector3(0.0, 0.0, side), Vector3.UP, Vector3.UP, Vector3.UP,
				gill_col, gill_col, gill_col, Vector2(0.2, 0.2), Vector2(0.8, 0.2), Vector2(0.5, 0.8), m_uv2)
		_eye_3d(st, Vector3(0.376, 0.024 * hs, 0.048 * ws * side), Vector3(0.24, 0.06, side), 0.019, pal)


# --- 7. ANGLER: anglerfish, lantern_queen -------------------------------------

static func _build_angler(st: SurfaceTool, pal: Dictionary, girth: float, seed: int) -> void:
	var hs := girth * (0.94 + 0.06 * _frac(seed, 1))
	var ws := girth * (0.94 + 0.06 * _frac(seed, 2))
	# Bulbous deep-sea head tapering quickly into a muscular tail
	var ctrl: Array[Dictionary] = [
		_station(-0.40, 0.022, 0.020, 0.018, 0.0),
		_station(-0.28, 0.064, 0.058, 0.054, -0.004),
		_station(-0.12, 0.114, 0.106, 0.102, -0.006),
		_station(0.06, 0.168, 0.156, 0.156, -0.004),
		_station(0.22, 0.194, 0.180, 0.184, 0.0),
		_station(0.34, 0.174, 0.166, 0.168, 0.006),
		_station(0.43, 0.118, 0.128, 0.124, 0.012),
		_station(0.475, 0.056, 0.072, 0.072, 0.016),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws), 13)
	var shape := {"top_pow": 0.86, "bot_pow": 0.84, "flank_pow": 0.84, "dorsal_pinch": 0.90, "ventral_pinch": 0.90}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.415, 0.495, 0.016, 0.0)
	# Sculpted dark gaping mouth recess tucked flush inside the front head contour
	var mouth_col: Color = pal["mouth"] as Color
	var m_uv2 := Vector2(PART_DETAIL, 0.88)
	var m_center := Vector3(0.460, 0.012 * hs, 0.0)
	var m_ring: Array[Vector3] = []
	for i in range(8):
		var th := TAU * float(i) / 8.0
		var rx := 0.486 - 0.018 * absf(cos(th))
		m_ring.append(Vector3(rx, (0.012 + sin(th) * 0.056) * hs, cos(th) * 0.078 * ws))
	for i in range(8):
		var i2 := (i + 1) % 8
		_emit_fin_tri(st, m_center, m_ring[i], m_ring[i2], Vector3(1.0, 0.1, 0.0), Vector3.UP, Vector3.UP, Vector3.UP, mouth_col, mouth_col, mouth_col, Vector2(0.5, 0.5), Vector2(0.8, 0.5), Vector2(0.5, 0.8), m_uv2)
	# 11 bold inward-curving pale-ivory deep-sea fang teeth around lower & upper jaw!
	var tooth_col: Color = pal["tooth"] as Color
	for i in range(7):
		var a := lerpf(-1.05, 1.05, float(i) / 6.0)
		var base := Vector3(0.476 + (1.0 - absf(a) * 0.45) * 0.016, (-0.042 + absf(a) * 0.018) * hs, sin(a) * 0.076 * ws)
		var tip := base + Vector3(-0.016, 0.054 * hs, -sin(a) * 0.014 * ws)
		_tooth(st, base, tip, 0.0085, tooth_col)
	for i in range(4):
		var a := lerpf(-0.82, 0.82, float(i) / 3.0)
		var base := Vector3(0.474 + (1.0 - absf(a) * 0.4) * 0.012, (0.066 - absf(a) * 0.014) * hs, sin(a) * 0.062 * ws)
		var tip := base + Vector3(-0.014, -0.040 * hs, -sin(a) * 0.012 * ws)
		_tooth(st, base, tip, 0.0075, tooth_col)
	# Rounded fan caudal fin, rear dorsal & anal, paddle pectorals
	_caudal_fin(st, -0.395, -0.50, 0.026 * hs, 0.098 * hs, 0.094 * hs, -0.20, pal, 14.0)
	_curved_fin(st,
		[Vector3(-0.14, 0.106 * hs, 0.0), Vector3(-0.24, 0.072 * hs, 0.0), Vector3(-0.32, 0.044 * hs, 0.0)],
		[Vector3(-0.18, 0.168 * hs, 0.0), Vector3(-0.28, 0.140 * hs, 0.0), Vector3(-0.35, 0.086 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 10.0, Vector3.ZERO, false)
	_curved_fin(st,
		[Vector3(-0.16, -0.094 * hs, 0.0), Vector3(-0.26, -0.062 * hs, 0.0), Vector3(-0.33, -0.038 * hs, 0.0)],
		[Vector3(-0.20, -0.146 * hs, 0.0), Vector3(-0.29, -0.118 * hs, 0.0), Vector3(-0.35, -0.072 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 9.0, Vector3.ZERO, false)
	_pectorals(st, 0.12, 0.03, -0.056 * hs, 0.140 * ws, 0.11, 0.032 * hs, 0.088 * ws, pal, 10.0)
	# Gracefully arching 3D illicium rod + glowing bioluminescent esca bulb!
	var stalk_col := (pal["fin"] as Color).lightened(0.08)
	var stalk_pts: Array[Vector3] = [
		Vector3(0.22, 0.188 * hs, 0.0),
		Vector3(0.28, 0.278 * hs, 0.0),
		Vector3(0.39, 0.304 * hs, 0.0),
		Vector3(0.47, 0.250 * hs, 0.0),
	]
	_tube_chain(st, stalk_pts, [0.011, 0.008, 0.006, 0.004], stalk_col, stalk_col.darkened(0.2), PART_DETAIL, 0.15, 4)
	_bulb(st, Vector3(0.478, 0.232 * hs, 0.0), 0.032, pal["esca"] as Color, PART_EMISSIVE, 1.0)
	# Upward-forward deep-sea eyes
	for side: float in [-1.0, 1.0]:
		_eye_3d(st, Vector3(0.345, 0.128 * hs, 0.116 * ws * side), Vector3(0.35, 0.45, side), 0.025, pal)


# --- 8. BLOB: lumpfish, monkfish ----------------------------------------------

static func _build_blob(st: SurfaceTool, pal: Dictionary, sub: String, girth: float, seed: int, length_cm: float) -> void:
	var hs := girth * (0.94 + 0.06 * _frac(seed, 1))
	var ws := girth * (0.92 + 0.06 * _frac(seed, 2))
	if sub == "monkfish" or length_cm >= 65.0:
		_build_blob_monkfish(st, pal, hs, ws)
		return
	# Lumpfish: plump globular body with sculpted dorsal crest & rows of bony tubercles.
	var ctrl: Array[Dictionary] = [
		_station(-0.37, 0.036, 0.034, 0.028, 0.0),
		_station(-0.26, 0.112, 0.098, 0.088, 0.0),
		_station(-0.10, 0.184, 0.158, 0.146, 0.008),
		_station(0.08, 0.208, 0.172, 0.164, 0.010),
		_station(0.24, 0.180, 0.150, 0.148, 0.006),
		_station(0.37, 0.122, 0.106, 0.106, -0.002),
		_station(0.455, 0.056, 0.052, 0.052, -0.008),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws), 13)
	var shape := {"top_pow": 0.92, "bot_pow": 0.80, "flank_pow": 0.84, "dorsal_pinch": 0.72, "ventral_pinch": 0.92}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.39, 0.50, -0.010, 1.0)
	_caudal_fin(st, -0.365, -0.50, 0.040 * hs, 0.102 * hs, 0.098 * hs, -0.18, pal, 14.0)
	# Fleshy dorsal crest + 2nd dorsal + anal
	_curved_fin(st,
		[Vector3(0.24, 0.176 * hs, 0.0), Vector3(0.10, 0.204 * hs, 0.0), Vector3(-0.04, 0.194 * hs, 0.0)],
		[Vector3(0.18, 0.242 * hs, 0.0), Vector3(0.06, 0.260 * hs, 0.0), Vector3(-0.06, 0.232 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 8.0, Vector3.ZERO, false)
	_curved_fin(st,
		[Vector3(-0.12, 0.172 * hs, 0.0), Vector3(-0.22, 0.130 * hs, 0.0), Vector3(-0.30, 0.080 * hs, 0.0)],
		[Vector3(-0.16, 0.234 * hs, 0.0), Vector3(-0.26, 0.190 * hs, 0.0), Vector3(-0.33, 0.124 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 10.0, Vector3.ZERO, false)
	_curved_fin(st,
		[Vector3(-0.14, -0.142 * hs, 0.0), Vector3(-0.24, -0.106 * hs, 0.0), Vector3(-0.31, -0.064 * hs, 0.0)],
		[Vector3(-0.18, -0.198 * hs, 0.0), Vector3(-0.27, -0.158 * hs, 0.0), Vector3(-0.33, -0.104 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 10.0, Vector3.ZERO, false)
	_pectorals(st, 0.22, 0.12, -0.056 * hs, 0.134 * ws, 0.105, 0.044 * hs, 0.078 * ws, pal, 10.0)
	# Signature rows of bony tubercles on each flank (4 bumps per side)
	var bump_col: Color = (pal["back"] as Color).lightened(0.08)
	for side: float in [-1.0, 1.0]:
		for k in range(4):
			var bx := 0.20 - 0.12 * float(k)
			var bz := (0.146 - 0.022 * float(k)) * ws * side
			var by := (0.045 - 0.010 * float(k)) * hs
			_bulb(st, Vector3(bx, by, bz), 0.015, bump_col, PART_DETAIL, 0.18)
		_eye_3d(st, Vector3(0.355, 0.068 * hs, 0.096 * ws * side), Vector3(0.28, 0.16, side), 0.024, pal)


static func _build_blob_monkfish(st: SurfaceTool, pal: Dictionary, hs: float, ws: float) -> void:
	# Atlantic Monkfish ("A mouth with a tail"): wide flattened ambush head tapering swiftly to tail!
	var ctrl: Array[Dictionary] = [
		_station(-0.38, 0.022, 0.016, 0.024, 0.0),
		_station(-0.26, 0.048, 0.032, 0.066, 0.0),
		_station(-0.10, 0.078, 0.048, 0.128, 0.0),
		_station(0.08, 0.106, 0.062, 0.205, 0.0),
		_station(0.24, 0.114, 0.066, 0.242, 0.0),
		_station(0.38, 0.094, 0.056, 0.220, -0.004),
		_station(0.465, 0.054, 0.040, 0.148, -0.006),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws), 13)
	var shape := {"top_pow": 0.80, "bot_pow": 0.62, "flank_pow": 0.84, "dorsal_pinch": 0.92, "ventral_pinch": 0.95}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.40, 0.50, -0.006, 0.5)
	# Wide grinning front mouth + sharp teeth
	var tooth_col: Color = pal["tooth"] as Color
	for i in range(6):
		var tz := lerpf(-0.105, 0.105, float(i) / 5.0) * ws
		_tooth(st, Vector3(0.482, -0.028 * hs, tz), Vector3(0.466, 0.016 * hs, tz * 0.92), 0.007, tooth_col)
	# Broad fan tail, rear dorsal, huge arm-like paddle pectorals
	_caudal_fin(st, -0.375, -0.50, 0.026 * hs, 0.090 * hs, 0.086 * hs, -0.18, pal, 14.0)
	_curved_fin(st,
		[Vector3(-0.10, 0.072 * hs, 0.0), Vector3(-0.22, 0.050 * hs, 0.0), Vector3(-0.32, 0.028 * hs, 0.0)],
		[Vector3(-0.15, 0.132 * hs, 0.0), Vector3(-0.26, 0.106 * hs, 0.0), Vector3(-0.35, 0.064 * hs, 0.0)],
		Vector3(0.0, 0.0, 1.0), pal, 10.0, Vector3.ZERO, false)
	for side: float in [-1.0, 1.0]:
		_curved_fin(st,
			[Vector3(0.14, -0.016 * hs, 0.195 * ws * side), Vector3(0.04, -0.018 * hs, 0.175 * ws * side), Vector3(-0.06, -0.016 * hs, 0.132 * ws * side)],
			[Vector3(0.10, -0.022 * hs, 0.305 * ws * side), Vector3(-0.04, -0.020 * hs, 0.295 * ws * side), Vector3(-0.14, -0.016 * hs, 0.205 * ws * side)],
			Vector3(0.0, 1.0, 0.0), pal, 12.0, Vector3(0.0, 0.010, 0.0), true)
		# Upward-facing ambush eyes on top of head
		_eye_3d(st, Vector3(0.325, 0.098 * hs, 0.076 * ws * side), Vector3(0.22, 0.90, 0.35 * side), 0.022, pal)
	# Dorsal ambush fishing lure
	var stalk_col := (pal["fin"] as Color).lightened(0.08)
	_tube_chain(st,
		[Vector3(0.28, 0.108 * hs, 0.0), Vector3(0.34, 0.196 * hs, 0.0), Vector3(0.44, 0.214 * hs, 0.0)],
		[0.008, 0.006, 0.003], stalk_col, stalk_col, PART_DETAIL, 0.15, 4)
	_bulb(st, Vector3(0.455, 0.205 * hs, 0.0), 0.018, (pal["belly"] as Color).lerp(pal["fin"] as Color, 0.4), PART_DETAIL, 0.15)


# --- 9. SQUID: squid, cuttlefish ----------------------------------------------

static func _build_squid(st: SurfaceTool, pal: Dictionary, sub: String, girth: float, seed: int) -> void:
	var hs := girth * (0.92 + 0.06 * _frac(seed, 1))
	var ws := girth * (0.90 + 0.08 * _frac(seed, 2))
	if sub == "cuttlefish":
		_build_squid_cuttlefish(st, pal, hs, ws)
		return
	# Squid: sleek bullet mantle + arrowhead rear fins + sculpted head + 8 curved 3D arms + 2 long feeding tentacles.
	var ctrl: Array[Dictionary] = [
		_station(-0.48, 0.010, 0.010, 0.010, 0.0),
		_station(-0.38, 0.044, 0.042, 0.042, 0.0),
		_station(-0.22, 0.086, 0.084, 0.082, 0.0),
		_station(-0.04, 0.098, 0.096, 0.094, 0.0),
		_station(0.12, 0.088, 0.086, 0.084, 0.0),
		_station(0.18, 0.068, 0.066, 0.066, 0.0), # neck collar tuck
		_station(0.25, 0.074, 0.072, 0.072, 0.0), # head
		_station(0.31, 0.056, 0.054, 0.054, 0.0),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws), 13)
	var shape := {"top_pow": 0.94, "bot_pow": 0.94, "flank_pow": 0.92, "dorsal_pinch": 0.94, "ventral_pinch": 0.94}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.50, 0.33, 0.0, 0.0)
	# Broad diamond / arrowhead rear mantle fins angled slightly for 3/4 readability
	for side: float in [-1.0, 1.0]:
		_curved_fin(st,
			[Vector3(-0.46, 0.012 * hs, 0.012 * ws * side), Vector3(-0.35, 0.022 * hs, 0.048 * ws * side), Vector3(-0.24, 0.026 * hs, 0.076 * ws * side), Vector3(-0.16, 0.022 * hs, 0.084 * ws * side)],
			[Vector3(-0.48, 0.022 * hs, 0.052 * ws * side), Vector3(-0.34, 0.048 * hs, 0.186 * ws * side), Vector3(-0.21, 0.038 * hs, 0.168 * ws * side), Vector3(-0.15, 0.020 * hs, 0.098 * ws * side)],
			Vector3(0.0, 0.92, 0.38 * side), pal, 10.0, Vector3(0.0, 0.012, 0.0), true)
	# 8 gracefully curving 3D tapered arms (2-segment _limb tubes — never stippled lines!)
	var arm_top: Color = (pal["back"] as Color).lerp(pal["fin"] as Color, 0.35)
	var arm_bot: Color = pal["belly"] as Color
	for i in range(8):
		var th := TAU * float(i) / 8.0 + PI * 0.125
		var s := sin(th)
		var c := cos(th)
		var p0 := Vector3(0.295, s * 0.040 * hs, c * 0.040 * ws)
		var p1 := Vector3(0.390, (s * 0.056 - 0.010) * hs, c * 0.058 * ws)
		var p2 := Vector3(0.465, (s * 0.042 - 0.022) * hs, c * 0.046 * ws)
		_tube_chain(st, [p0, p1, p2], [0.015, 0.010, 0.003], arm_top, arm_bot, PART_DETAIL, 0.10, 4)
	# 2 longer 3D feeding tentacles with flared tentacular clubs!
	for side: float in [-1.0, 1.0]:
		var t0 := Vector3(0.295, -0.022 * hs, 0.032 * ws * side)
		var t1 := Vector3(0.385, -0.034 * hs, 0.056 * ws * side)
		var t2 := Vector3(0.465, -0.026 * hs, 0.042 * ws * side)
		var t3 := Vector3(0.505, -0.018 * hs, 0.026 * ws * side)
		_tube_chain(st, [t0, t1, t2, t3], [0.011, 0.008, 0.013, 0.003], arm_top, arm_bot, PART_DETAIL, 0.10, 4)
	# Large expressive cephalopod eyes on head sides
	for side: float in [-1.0, 1.0]:
		_eye_3d(st, Vector3(0.248, 0.012 * hs, 0.066 * ws * side), Vector3(0.14, 0.08, side), 0.029, pal)


static func _build_squid_cuttlefish(st: SurfaceTool, pal: Dictionary, hs: float, ws: float) -> void:
	# Cuttlefish: broad oval flattened mantle + undulating perimeter skirt fin + compact 3D arm crown.
	var ctrl: Array[Dictionary] = [
		_station(-0.46, 0.026, 0.022, 0.042, 0.0),
		_station(-0.34, 0.068, 0.056, 0.106, 0.0),
		_station(-0.16, 0.094, 0.076, 0.146, 0.0),
		_station(0.02, 0.096, 0.078, 0.148, 0.0),
		_station(0.16, 0.084, 0.068, 0.118, 0.0),
		_station(0.24, 0.076, 0.064, 0.098, 0.0),
		_station(0.32, 0.060, 0.052, 0.074, 0.0),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws), 13)
	var shape := {"top_pow": 0.86, "bot_pow": 0.72, "flank_pow": 0.86, "dorsal_pinch": 0.90, "ventral_pinch": 0.94}
	_loft_smooth(st, rings, 12, shape, pal, PART_BODY, 0.0, -0.485, 0.345, 0.0, 0.0)
	# Continuous undulating lateral skirt fin wrapping around both sides of the mantle
	for side: float in [-1.0, 1.0]:
		var s_roots: Array[Vector3] = []
		var s_tips: Array[Vector3] = []
		for i in range(0, rings.size() - 3):
			var r: Dictionary = rings[i]
			var x: float = float(r["x"])
			var z: float = float(r["z"])
			var wave := sin(float(i) * 1.45) * 0.022 * hs + 0.010 * hs
			s_roots.append(Vector3(x, -0.004, (z - 0.008) * side))
			s_tips.append(Vector3(x, wave, (z + 0.052 * ws) * side))
		_curved_fin(st, s_roots, s_tips, Vector3(0.0, 1.0, 0.0), pal, 24.0, Vector3.ZERO, false)
	# Compact curved 3D arm crown (8 stout tapered arms)
	var arm_top: Color = (pal["back"] as Color).lerp(pal["fin"] as Color, 0.28)
	var arm_bot: Color = pal["belly"] as Color
	for i in range(8):
		var th := TAU * float(i) / 8.0 + PI * 0.125
		var s := sin(th)
		var c := cos(th)
		var p0 := Vector3(0.305, s * 0.042 * hs, c * 0.052 * ws)
		var p1 := Vector3(0.415, (s * 0.046 - 0.014) * hs, c * 0.046 * ws)
		var p2 := Vector3(0.495, (s * 0.022 - 0.028) * hs, c * 0.026 * ws)
		_tube_chain(st, [p0, p1, p2], [0.020, 0.013, 0.004], arm_top, arm_bot, PART_DETAIL, 0.10, 4)
	for side: float in [-1.0, 1.0]:
		_eye_3d(st, Vector3(0.245, 0.024 * hs, 0.090 * ws * side), Vector3(0.22, 0.24, side), 0.027, pal)


# --- 10. LOBSTER: full 3D carapace, segmented abdomen, 3D claws & legs --------

static func _build_lobster(st: SurfaceTool, pal: Dictionary, girth: float, seed: int) -> void:
	var hs := girth * (0.94 + 0.06 * _frac(seed, 1))
	var ws := girth * (0.94 + 0.06 * _frac(seed, 2))
	# Segmented abdomen (-0.42..-0.02) + smooth bulky cephalothorax carapace (0.00..0.24)
	var ctrl: Array[Dictionary] = [
		_station(-0.42, 0.022, 0.014, 0.036, -0.014),
		_station(-0.34, 0.038, 0.022, 0.056, -0.006),
		_station(-0.24, 0.050, 0.030, 0.068, 0.002),
		_station(-0.14, 0.056, 0.034, 0.074, 0.004),
		_station(-0.04, 0.052, 0.034, 0.072, 0.002),
		_station(0.05, 0.068, 0.044, 0.082, 0.006),
		_station(0.15, 0.066, 0.044, 0.080, 0.006),
		_station(0.22, 0.048, 0.034, 0.062, 0.004),
	]
	var rings := _sample_spline(_scale_stations(ctrl, hs, ws), 13)
	# Crisp abdominal segment articulation on rear 6 rings
	for i in range(1, 6):
		var r: Dictionary = rings[i]
		var seg := 1.06 if (i % 2 == 1) else 0.94
		r["yt"] = float(r["yt"]) * seg
		r["z"] = float(r["z"]) * seg
	var shape := {"top_pow": 0.84, "bot_pow": 0.65, "flank_pow": 0.85, "dorsal_pinch": 0.88, "ventral_pinch": 0.90}
	_loft_smooth(st, rings, 10, shape, pal, PART_DETAIL, 0.14, -0.435, 0.255, 0.008, 0.0)
	var shell_top: Color = pal["back"] as Color
	var shell_mid: Color = pal["fin"] as Color
	var shell_bot: Color = pal["belly"] as Color
	# Pointed central rostrum spine between eyes
	_limb(st, Vector3(0.22, 0.038 * hs, 0.0), Vector3(0.30, 0.048 * hs, 0.0), 0.015, 0.003, shell_top, shell_mid, PART_DETAIL, 0.14, 4, true)
	# 5-leaf curved tail fan (telson + uropods)
	_curved_fin(st,
		[Vector3(-0.42, -0.010 * hs, 0.036 * ws), Vector3(-0.425, -0.008 * hs, 0.018 * ws), Vector3(-0.428, -0.006 * hs, 0.0), Vector3(-0.425, -0.008 * hs, -0.018 * ws), Vector3(-0.42, -0.010 * hs, -0.036 * ws)],
		[Vector3(-0.485, -0.024 * hs, 0.095 * ws), Vector3(-0.502, -0.026 * hs, 0.052 * ws), Vector3(-0.508, -0.026 * hs, 0.0), Vector3(-0.502, -0.026 * hs, -0.052 * ws), Vector3(-0.485, -0.024 * hs, -0.095 * ws)],
		Vector3(0.0, 1.0, 0.0), pal, 14.0, Vector3(0.0, 0.006, 0.0), true, shell_mid)
	# 2 bulky 3D asymmetric chelipeds (right = heavier crusher, left = sleeker cutter)
	for side: float in [-1.0, 1.0]:
		var crusher := 1.22 if side > 0.0 else 0.94
		var flip := Vector3(1.0, 1.0, side)
		var sh := Vector3(0.18, -0.004 * hs, 0.068 * ws) * flip
		var el := Vector3(0.28, -0.002 * hs, 0.135 * ws) * flip
		var wr := Vector3(0.35, 0.010 * hs, 0.120 * ws) * flip
		var palm := Vector3(0.43, 0.016 * hs, 0.100 * ws) * flip
		var finger_out := Vector3(0.505, 0.018 * hs, 0.088 * ws) * flip
		var finger_in := Vector3(0.495, 0.014 * hs, 0.054 * ws) * flip
		_limb(st, sh, el, 0.022, 0.024, shell_top, shell_bot, PART_DETAIL, 0.14, 4, false)
		_limb(st, el, wr, 0.024, 0.030 * crusher, shell_top, shell_bot, PART_DETAIL, 0.14, 4, false)
		_limb(st, wr, palm, 0.032 * crusher, 0.040 * crusher, shell_mid.lightened(0.08), shell_bot, PART_DETAIL, 0.14, 4, false)
		_limb(st, palm, finger_out, 0.028 * crusher, 0.006, shell_mid.lightened(0.12), shell_bot, PART_DETAIL, 0.14, 4, true)
		_limb(st, wr.lerp(palm, 0.72), finger_in, 0.020 * crusher, 0.005, shell_top.lightened(0.10), shell_bot, PART_DETAIL, 0.14, 4, true)
		# 4 pairs of 2-segment jointed 3D walking legs!
		for k in range(4):
			var lx := 0.14 - 0.056 * float(k)
			var root_p := Vector3(lx, -0.022 * hs, 0.066 * ws) * flip
			var knee_p := Vector3(lx - 0.022, 0.006 * hs, (0.140 - 0.008 * float(k)) * ws) * flip
			var foot_p := Vector3(lx - 0.048, -0.072 * hs, (0.175 - 0.010 * float(k)) * ws) * flip
			_limb(st, root_p, knee_p, 0.011, 0.009, shell_mid, shell_bot, PART_DETAIL, 0.14, 4, false)
			_limb(st, knee_p, foot_p, 0.009, 0.003, shell_mid, shell_bot, PART_DETAIL, 0.14, 4, true)
		# Long gracefully sweeping 3D antennae (never broken dotted lines!)
		var ant_col := shell_mid.lightened(0.16)
		_tube_chain(st, [
			Vector3(0.24, 0.028 * hs, 0.032 * ws) * flip,
			Vector3(0.34, 0.058 * hs, 0.088 * ws) * flip,
			Vector3(0.45, 0.088 * hs, 0.155 * ws) * flip,
		], [0.0065, 0.0045, 0.002], ant_col, shell_bot, PART_DETAIL, 0.14, 4)
		# Stalked glossy eyes
		var e_base := Vector3(0.228, 0.038 * hs, 0.036 * ws) * flip
		var e_tip := Vector3(0.258, 0.052 * hs, 0.048 * ws) * flip
		_limb(st, e_base, e_tip, 0.009, 0.010, shell_top, shell_mid, PART_DETAIL, 0.14, 4, false)
		_eye_3d(st, e_tip, Vector3(0.75, 0.25, 0.45 * side), 0.016, pal)


# --- 11. CRAB: Nordic Brown Crab (Cancer pagurus) -----------------------------

static func _build_crab(st: SurfaceTool, pal: Dictionary, seed: int) -> void:
	var wide := 0.96 + 0.08 * _frac(seed, 1)
	var ctrl: Array[Dictionary] = [
		_station(-0.22, 0.034, 0.020, 0.155 * wide, 0.014),
		_station(-0.14, 0.076, 0.040, 0.258 * wide, 0.016),
		_station(-0.03, 0.104, 0.052, 0.324 * wide, 0.018),
		_station(0.08, 0.100, 0.050, 0.322 * wide, 0.018),
		_station(0.16, 0.076, 0.038, 0.266 * wide, 0.016),
		_station(0.215, 0.042, 0.022, 0.178 * wide, 0.014),
	]
	var rings := _sample_spline(ctrl, 9)
	# Subtle pie-crust edge scalloping along carapace width
	for i in range(1, rings.size() - 1):
		var r: Dictionary = rings[i]
		r["z"] = float(r["z"]) * (1.0 + 0.03 * sin(float(i) * PI * 1.5))
	var shape := {"top_pow": 0.78, "bot_pow": 0.60, "flank_pow": 0.84, "dorsal_pinch": 0.92, "ventral_pinch": 0.94}
	_loft_smooth(st, rings, 12, shape, pal, PART_DETAIL, 0.12, -0.245, 0.235, 0.010, 0.0)
	var shell_top: Color = pal["back"] as Color
	var shell_mid: Color = pal["fin"] as Color
	var shell_bot: Color = pal["belly"] as Color
	var tip_dark := Color(0.14, 0.11, 0.10) # authentic black-tipped Brown Crab pincers!
	for side: float in [-1.0, 1.0]:
		var flip := Vector3(1.0, 1.0, side)
		# Stout 3D crusher claws with dark pincer tips
		_limb(st, Vector3(0.10, 0.0, 0.25 * wide) * flip, Vector3(0.25, 0.015, 0.37 * wide) * flip, 0.034, 0.040, shell_top, shell_bot, PART_DETAIL, 0.12, 4, false)
		_limb(st, Vector3(0.25, 0.015, 0.37 * wide) * flip, Vector3(0.39, 0.052, 0.29 * wide) * flip, 0.056, 0.068, shell_top, shell_bot, PART_DETAIL, 0.12, 5, false)
		_limb(st, Vector3(0.39, 0.062, 0.30 * wide) * flip, Vector3(0.45, 0.084, 0.23 * wide) * flip, 0.046, 0.032, shell_top, shell_mid, PART_DETAIL, 0.12, 4, false)
		_limb(st, Vector3(0.45, 0.084, 0.23 * wide) * flip, Vector3(0.50, 0.105, 0.16 * wide) * flip, 0.032, 0.010, tip_dark, tip_dark, PART_DETAIL, 0.12, 4, true)
		_limb(st, Vector3(0.39, 0.032, 0.26 * wide) * flip, Vector3(0.44, 0.028, 0.20 * wide) * flip, 0.034, 0.022, shell_mid, shell_bot, PART_DETAIL, 0.12, 4, false)
		_limb(st, Vector3(0.44, 0.028, 0.20 * wide) * flip, Vector3(0.48, 0.025, 0.15 * wide) * flip, 0.022, 0.008, tip_dark, tip_dark, PART_DETAIL, 0.12, 4, true)
		# 4 pairs of 2-segment jointed walking legs
		for k in range(4):
			var x := 0.075 - 0.082 * float(k)
			var knee := Vector3(x * 1.65 - 0.02, 0.066, (0.415 - 0.022 * float(k)) * wide)
			var foot := Vector3(x * 2.35 - 0.04, -0.108, (0.520 - 0.032 * float(k)) * wide)
			_limb(st, Vector3(x, -0.005, 0.245 * wide) * flip, knee * flip, 0.023, 0.021, shell_top, shell_bot, PART_DETAIL, 0.12, 4, false)
			_limb(st, knee * flip, foot * flip, 0.020, 0.005, shell_mid, shell_bot, PART_DETAIL, 0.12, 4, true)
		# Stalked glossy eyes
		var e_base := Vector3(0.195, 0.048, 0.058 * wide) * flip
		var e_tip := Vector3(0.242, 0.098, 0.062 * wide) * flip
		_limb(st, e_base, e_tip, 0.011, 0.012, shell_top, shell_mid, PART_DETAIL, 0.12, 4, false)
		_eye_3d(st, e_tip, Vector3(0.95, 0.20, 0.15 * side), 0.019, pal)

class_name FishMeshBuilder
extends RefCounted
## Code-built low-poly fish meshes for the M9 catalogue (#32 #33 #36).
##
## Every shipped fish is original geometry: a faceted lofted body plus fins and
## a few archetype extras (lure stalk, tentacles, claws). Model space is
## nose at +X, tail at -X, exactly 1.0 long on X at scale 1.0, so runtime and
## card scale are `base_length_cm / 100.0`. Vertex colours carry the species
## palette, its pattern and the morph; the swim shader and the card renderer
## both read COLOR. Nothing here uses textures, skeletons or imported assets.
##
## Meshes are cached by `id|morph`; App.clear_caches() drops them (#10).

const MORPHS: Array[String] = ["normal", "golden", "albino", "spotted", "dusk"]
const PATTERNS: Array[String] = ["none", "stripes", "spots", "bands", "mottled", "speckles"]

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


# --- Build dispatch -----------------------------------------------------------

static func _build(species: Dictionary, morph: String) -> ArrayMesh:
	var pal := _palette(species, morph)
	var pattern := str(species.get("pattern", "none"))
	if not PATTERNS.has(pattern):
		pattern = "none"
	if morph == "spotted":
		pattern = "spots"
	var girth := _girth(species)
	var seed := absi(str(species.get("id", "fish")).hash())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match str(species.get("body", "slim")):
		"round":
			_build_round(st, pal, pattern, girth, seed)
		"flat":
			_build_flat(st, pal, pattern, girth, seed)
		"eel":
			_build_eel(st, pal, pattern, girth, seed)
		"tuna":
			_build_tuna(st, pal, pattern, girth, seed)
		"shark":
			_build_shark(st, pal, pattern, girth, seed)
		"angler":
			_build_angler(st, pal, pattern, girth, seed)
		"blob":
			_build_blob(st, pal, pattern, girth, seed, float(species.get("base_length_cm", 40.0)))
		"squid":
			_build_squid(st, pal, pattern, girth, seed)
		"lobster":
			_build_lobster(st, pal, pattern, girth, seed)
		"crab":
			_build_crab(st, pal, pattern, seed)
		_:
			_build_slim(st, pal, pattern, girth, seed)
	var mesh: ArrayMesh = st.commit()
	return mesh


## Girth from the species weight/length ratio (kg per cubic metre of fish):
## a fat sardine and a slender wolffish read differently, not just by length.
static func _girth(species: Dictionary) -> float:
	var length_m := maxf(float(species.get("base_length_cm", 30.0)) / 100.0, 0.01)
	var weight := maxf(float(species.get("base_weight_kg", 1.0)), 0.01)
	var ratio := weight / pow(length_m, 3.0)
	return clampf(pow(ratio / 14.0, 0.28), 0.78, 1.35)


# --- Palette and morphs -------------------------------------------------------

static func _palette(species: Dictionary, morph: String) -> Dictionary:
	var back := _hex(species, "color", Color(0.55, 0.65, 0.70))
	var belly := _hex(species, "belly_color", Color(0.92, 0.95, 0.96))
	var fin := _hex(species, "fin_color", back.darkened(0.2))
	var pattern := _hex(species, "pattern_color", back.darkened(0.3))
	match morph:
		"golden":
			back = Color(0.90, 0.68, 0.22)
			belly = Color(1.0, 0.95, 0.78)
			fin = Color(0.80, 0.55, 0.14)
			pattern = Color(0.60, 0.38, 0.07)
		"albino":
			back = Color(0.97, 0.92, 0.90)
			belly = Color(1.0, 0.985, 0.98)
			fin = Color(0.98, 0.78, 0.80)
			pattern = Color(0.92, 0.62, 0.66)
		"spotted":
			# Dark spots stand out on light fish; pale spots on the near-black ones.
			pattern = Color(0.12, 0.10, 0.08) if back.get_luminance() > 0.32 else Color(0.86, 0.82, 0.76)
		"dusk":
			back = Color(0.16, 0.18, 0.40)
			belly = Color(0.72, 0.76, 0.86)
			fin = Color(0.24, 0.26, 0.52)
			pattern = Color(0.42, 0.38, 0.66)
	# Vertex colours are sRGB (what the palette says). StandardMaterial3D
	# linearises them itself in Compatibility; the swim shader does it once in
	# the fragment, so the in-water and card/landed paths agree.
	return {
		"back": back,
		"belly": belly,
		"fin": fin,
		"pattern": pattern,
		"eye": Color(0.09, 0.08, 0.07),
	}


static func _hex(species: Dictionary, key: String, fallback: Color) -> Color:
	var raw := str(species.get(key, ""))
	return Color.from_string(raw, fallback) if raw != "" else fallback


# --- Body colour and patterns -------------------------------------------------

static func _body_color(p: Vector3, ring: Vector4, pal: Dictionary, pattern: String, mouth: bool = false) -> Color:
	var hh := maxf(ring.y, 0.0001)
	var v := clampf(0.5 + 0.5 * (p.y - ring.w) / hh, 0.0, 1.0)
	var c: Color = (pal["belly"] as Color).lerp(pal["back"] as Color, smoothstep(0.16, 0.64, v))
	if mouth and p.x > 0.395 and v < 0.55:
		c = c.lerp(Color(0.09, 0.06, 0.05), 0.85)
	return _pattern_color(c, p, pal, pattern, v)


static func _fin_color(p: Vector3, pal: Dictionary, pattern: String) -> Color:
	var c: Color = pal["fin"] as Color
	if pattern != "none":
		c = _pattern_color(c, p, pal, pattern, 0.9)
	return c


static func _pattern_color(c: Color, p: Vector3, pal: Dictionary, pattern: String, v: float) -> Color:
	if pattern == "none" or v < 0.18:
		return c
	var pc: Color = pal["pattern"] as Color
	match pattern:
		"stripes":
			if fposmod(p.x * 11.0 + p.y * 1.6, 1.0) < 0.46:
				c = c.lerp(pc, 0.80)
		"bands":
			if fposmod(p.x * 3.4 + 0.15, 1.0) < 0.52:
				c = c.lerp(pc, 0.68)
		"spots":
			if v > 0.22 and _hash3(p * 13.0) > 0.72:
				c = c.lerp(pc, 0.9)
		"mottled":
			var n := _hash3(p * 8.0) * 0.65 + _hash3(p * 19.0 + Vector3(3.1, 1.7, 5.3)) * 0.35
			if n > 0.55:
				c = c.lerp(pc, 0.55)
		"speckles":
			if v > 0.22 and _hash3(p * 31.0) > 0.80:
				c = c.lerp(pc, 0.92)
	return c


static func _hash3(p: Vector3) -> float:
	var a := floori(p.x)
	var b := floori(p.y)
	var d := floori(p.z)
	var n := a * 374761393 + b * 668265263 + d * 1442695041
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(posmod(n, 10000)) / 10000.0


# --- Geometry primitives ------------------------------------------------------

static func _ring_pt(r: Vector4, j: int, segs: int) -> Vector3:
	var th := TAU * float(j) / float(segs)
	return Vector3(r.x, r.w + sin(th) * r.y, cos(th) * r.z)


static func _rings(base: Array[Vector3], hs: float, ws: float, hump_x: float, hump: float, bend: float = 0.0) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for v in base:
		var bump := 1.0 + hump * exp(-pow((v.x - hump_x) / 0.26, 2.0))
		out.append(Vector4(v.x, v.y * hs * bump, v.z * ws * bump, bend * sin((v.x + 0.5) * PI * 1.6)))
	return out


## Two flat-shaded triangles from a convex ring strip, normals pushed away
## from `center`.
static func _loft(st: SurfaceTool, rings: Array[Vector4], segs: int, pal: Dictionary, pattern: String, mouth: bool = false) -> void:
	# Double the ring stations so the per-vertex pattern has room to read while
	# the silhouette keeps its few, faceted control rings.
	var fine: Array[Vector4] = []
	for i in range(rings.size() - 1):
		var ra: Vector4 = rings[i]
		var rb: Vector4 = rings[i + 1]
		fine.append(ra)
		fine.append((ra + rb) * 0.5)
	fine.append(rings[rings.size() - 1])
	for i in range(fine.size() - 1):
		var r0: Vector4 = fine[i]
		var r1: Vector4 = fine[i + 1]
		var center := Vector3((r0.x + r1.x) * 0.5, (r0.w + r1.w) * 0.5, 0.0)
		for j in range(segs):
			var j2 := (j + 1) % segs
			var a := _ring_pt(r0, j, segs)
			var b := _ring_pt(r0, j2, segs)
			var c := _ring_pt(r1, j2, segs)
			var d := _ring_pt(r1, j, segs)
			_body_tri(st, a, b, c, center, _body_color(a, r0, pal, pattern, mouth), _body_color(b, r0, pal, pattern, mouth), _body_color(c, r1, pal, pattern, mouth))
			_body_tri(st, a, c, d, center, _body_color(a, r0, pal, pattern, mouth), _body_color(c, r1, pal, pattern, mouth), _body_color(d, r1, pal, pattern, mouth))


static func _body_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, center: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 0.000000000001:
		return
	n = n.normalized()
	if n.dot((a + b + c) / 3.0 - center) < 0.0:
		var tv := b
		b = c
		c = tv
		var tc := cb
		cb = cc
		cc = tc
		n = -n
	st.set_normal(n)
	st.set_color(ca)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(cb)
	st.add_vertex(b)
	st.set_normal(n)
	st.set_color(cc)
	st.add_vertex(c)


static func _cap(st: SurfaceTool, ring: Vector4, tip_x: float, segs: int, pal: Dictionary, pattern: String, mouth: bool = false) -> void:
	var tip := Vector3(tip_x, ring.w, 0.0)
	var center := Vector3((ring.x + tip_x) * 0.5, ring.w, 0.0)
	var ct := _body_color(tip, ring, pal, pattern, mouth)
	for j in range(segs):
		var a := _ring_pt(ring, j, segs)
		var b := _ring_pt(ring, (j + 1) % segs, segs)
		_body_tri(st, a, b, tip, center, _body_color(a, ring, pal, pattern, mouth), _body_color(b, ring, pal, pattern, mouth), ct)


## One fin triangle, emitted as a thin two-sided sheet: the offset and the
## flipped normal keep the fin readable from either side (it was edge-on and
## black in the first card pass), while `hint` keeps the lit side consistent.
static func _flat_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, hint: Vector3, pal: Dictionary, pattern: String) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 0.000000000001:
		return
	n = n.normalized()
	if n.dot(hint) < 0.0:
		var tv := b
		b = c
		c = tv
		n = -n
	var offset := hint.normalized() * 0.003
	_fin_sheet(st, a + offset, b + offset, c + offset, n, pal, pattern)
	_fin_sheet(st, a - offset, b - offset, c - offset, -n, pal, pattern)


static func _fin_sheet(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, pal: Dictionary, pattern: String) -> void:
	st.set_normal(n)
	st.set_color(_fin_color(a, pal, pattern))
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(_fin_color(b, pal, pattern))
	st.add_vertex(b)
	st.set_normal(n)
	st.set_color(_fin_color(c, pal, pattern))
	st.add_vertex(c)


static func _quad_fin(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3, pal: Dictionary, pattern: String) -> void:
	_flat_tri(st, a, b, c, hint, pal, pattern)
	_flat_tri(st, a, c, d, hint, pal, pattern)


## Faceted diamond eye pressed onto the body surface, facing `out`.
static func _eye(st: SurfaceTool, at: Vector3, out: Vector3, radius: float, pal: Dictionary) -> void:
	var up := Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT
	var side := up.cross(out).normalized()
	var vup := out.cross(side).normalized()
	var center := at + out * radius * 0.6
	var eye: Color = pal["eye"] as Color
	for i in range(4):
		var a := at + _eye_dir(i, side, vup, radius)
		var b := at + _eye_dir(i + 1, side, vup, radius)
		var n := out
		st.set_normal(n)
		st.set_color(eye)
		st.add_vertex(center)
		st.set_normal(n)
		st.set_color(eye)
		st.add_vertex(a)
		st.set_normal(n)
		st.set_color(eye)
		st.add_vertex(b)


static func _eye_dir(i: int, side: Vector3, vup: Vector3, radius: float) -> Vector3:
	match i % 4:
		0:
			return side * radius
		1:
			return vup * radius
		2:
			return -side * radius
		_:
			return -vup * radius


static func _frac(seed: int, salt: int) -> float:
	return float(posmod(seed + salt * 7919, 1000)) / 1000.0


# --- slim: herring, cod, whiting, bass, tusk, hake, sprat ... ------------------

static func _build_slim(st: SurfaceTool, pal: Dictionary, pattern: String, girth: float, seed: int) -> void:
	var hs := girth * (0.92 + 0.14 * _frac(seed, 1))
	var ws := girth * (0.88 + 0.18 * _frac(seed, 2))
	var base: Array[Vector3] = [
		Vector3(-0.44, 0.050, 0.030),
		Vector3(-0.38, 0.072, 0.043),
		Vector3(-0.28, 0.102, 0.058),
		Vector3(-0.14, 0.126, 0.069),
		Vector3(0.00, 0.130, 0.071),
		Vector3(0.14, 0.118, 0.065),
		Vector3(0.27, 0.090, 0.051),
		Vector3(0.37, 0.055, 0.033),
		Vector3(0.44, 0.022, 0.014),
	]
	var rings := _rings(base, hs, ws, 0.05, 0.05 + 0.09 * _frac(seed, 3))
	_loft(st, rings, 8, pal, pattern)
	_cap(st, rings[0], -0.46, 8, pal, pattern)
	_cap(st, rings[rings.size() - 1], 0.50, 8, pal, pattern)
	var fork := 0.085 + 0.045 * _frac(seed, 4)
	var bt := Vector3(-0.435, 0.035 * hs, 0.0)
	var bb := Vector3(-0.435, -0.032 * hs, 0.0)
	var mid := Vector3(-0.425, 0.0, 0.0)
	var up := Vector3(-0.50, fork, 0.0)
	var lo := Vector3(-0.50, -fork * 0.92, 0.0)
	var notch := Vector3(-0.452, 0.0, 0.0)
	var hint := Vector3(0.0, 0.0, 1.0)
	_flat_tri(st, bt, up, notch, hint, pal, pattern)
	_flat_tri(st, bt, notch, mid, hint, pal, pattern)
	_flat_tri(st, mid, notch, lo, hint, pal, pattern)
	_flat_tri(st, mid, lo, bb, hint, pal, pattern)
	# dorsal and anal fins
	_quad_fin(st,
		Vector3(-0.10, 0.118 * hs, 0.0), Vector3(0.13, 0.112 * hs, 0.0),
		Vector3(0.02, 0.196 * hs, 0.0), Vector3(-0.14, 0.175 * hs, 0.0), hint, pal, pattern)
	_quad_fin(st,
		Vector3(-0.16, -0.112 * hs, 0.0), Vector3(-0.02, -0.118 * hs, 0.0),
		Vector3(-0.02, -0.150 * hs, 0.0), Vector3(-0.14, -0.165 * hs, 0.0), hint, pal, pattern)
	# pectorals
	for side: float in [-1.0, 1.0]:
		_flat_tri(st,
			Vector3(0.20, -0.015 * hs, 0.050 * ws * side),
			Vector3(0.16, -0.005 * hs, 0.085 * ws * side),
			Vector3(0.10, -0.045 * hs, 0.110 * ws * side),
			Vector3(0.0, 1.0, 0.0), pal, pattern)
	# eyes
	for side: float in [-1.0, 1.0]:
		_eye(st, Vector3(0.335, 0.045 * hs, 0.040 * ws * side), Vector3(0.0, 0.0, side), 0.020, pal)


# --- round: bream, wrasse, john dory, redfish, legends ------------------------

static func _build_round(st: SurfaceTool, pal: Dictionary, pattern: String, girth: float, seed: int) -> void:
	var hs := girth * (0.94 + 0.12 * _frac(seed, 1))
	var ws := girth * (0.82 + 0.12 * _frac(seed, 2))
	var base: Array[Vector3] = [
		Vector3(-0.42, 0.040, 0.024),
		Vector3(-0.33, 0.105, 0.046),
		Vector3(-0.21, 0.160, 0.060),
		Vector3(-0.05, 0.190, 0.068),
		Vector3(0.10, 0.178, 0.066),
		Vector3(0.24, 0.130, 0.056),
		Vector3(0.35, 0.075, 0.037),
		Vector3(0.44, 0.026, 0.014),
	]
	var rings := _rings(base, hs, ws, -0.02, 0.05 + 0.08 * _frac(seed, 3))
	_loft(st, rings, 9, pal, pattern)
	_cap(st, rings[0], -0.44, 9, pal, pattern)
	_cap(st, rings[rings.size() - 1], 0.50, 9, pal, pattern)
	var hint := Vector3(0.0, 0.0, 1.0)
	# tall round caudal fan
	var r0 := rings[0]
	var up := 0.115 * hs
	var bt := Vector3(-0.415, r0.y, 0.0)
	var bb := Vector3(-0.415, -r0.y, 0.0)
	_quad_fin(st,
		Vector3(-0.418, 0.030 * hs, 0.0), Vector3(-0.50, up, 0.0),
		Vector3(-0.475, 0.0, 0.0), Vector3(-0.50, -up * 0.9, 0.0), hint, pal, pattern)
	_quad_fin(st,
		Vector3(-0.50, -up * 0.9, 0.0), Vector3(-0.475, 0.0, 0.0),
		Vector3(-0.418, -0.030 * hs, 0.0), bt, hint, pal, pattern)
	_flat_tri(st, bt, bb, Vector3(-0.44, 0.0, 0.0), hint, pal, pattern)
	# dorsal and anal sails
	_quad_fin(st,
		Vector3(-0.14, 0.160 * hs, 0.0), Vector3(0.10, 0.176 * hs, 0.0),
		Vector3(0.02, 0.265 * hs, 0.0), Vector3(-0.16, 0.235 * hs, 0.0), hint, pal, pattern)
	_quad_fin(st,
		Vector3(-0.15, -0.155 * hs, 0.0), Vector3(0.04, -0.170 * hs, 0.0),
		Vector3(-0.02, -0.245 * hs, 0.0), Vector3(-0.16, -0.225 * hs, 0.0), hint, pal, pattern)
	# pelvic and pectoral fins
	_flat_tri(st, Vector3(0.12, -0.150 * hs, 0.0), Vector3(0.02, -0.215 * hs, 0.0), Vector3(0.18, -0.195 * hs, 0.0), hint, pal, pattern)
	for side: float in [-1.0, 1.0]:
		_flat_tri(st,
			Vector3(0.20, -0.010 * hs, 0.060 * ws * side),
			Vector3(0.15, -0.040 * hs, 0.100 * ws * side),
			Vector3(0.07, -0.020 * hs, 0.085 * ws * side),
			Vector3(0.0, 1.0, 0.0), pal, pattern)
	for side: float in [-1.0, 1.0]:
		_eye(st, Vector3(0.300, 0.060 * hs, 0.046 * ws * side), Vector3(0.0, 0.0, side), 0.022, pal)


# --- flat: flounder, plaice, halibut, turbot, greywall -------------------------

static func _build_flat(st: SurfaceTool, pal: Dictionary, pattern: String, girth: float, seed: int) -> void:
	var hs := girth * (0.98 + 0.14 * _frac(seed, 1))
	var ws := girth * (0.94 + 0.14 * _frac(seed, 2))
	var base: Array[Vector3] = [
		Vector3(-0.40, 0.018, 0.050),
		Vector3(-0.30, 0.036, 0.125),
		Vector3(-0.14, 0.048, 0.180),
		Vector3(0.04, 0.050, 0.185),
		Vector3(0.20, 0.046, 0.155),
		Vector3(0.32, 0.038, 0.105),
		Vector3(0.41, 0.022, 0.050),
		Vector3(0.46, 0.008, 0.018),
	]
	var rings := _rings(base, hs, ws, 0.06, 0.04 + 0.06 * _frac(seed, 3))
	_loft(st, rings, 9, pal, pattern)
	_cap(st, rings[0], -0.43, 9, pal, pattern)
	_cap(st, rings[rings.size() - 1], 0.50, 9, pal, pattern)
	var hint := Vector3(0.0, 1.0, 0.0)
	# fringe fins widen the flat body; both sides
	for side: float in [-1.0, 1.0]:
		for i in range(1, rings.size() - 2):
			var r0: Vector4 = rings[i]
			var r1: Vector4 = rings[i + 1]
			_quad_fin(st,
				Vector3(r0.x, 0.0, r0.z * side), Vector3(r1.x, 0.0, r1.z * side),
				Vector3(r1.x, 0.0, (r1.z + 0.040) * side), Vector3(r0.x, 0.0, (r0.z + 0.040) * side),
				hint, pal, pattern)
	# caudal fan in the flat plane
	_quad_fin(st,
		Vector3(-0.415, 0.0, 0.030 * ws), Vector3(-0.50, 0.0, 0.075 * ws),
		Vector3(-0.465, 0.0, 0.0), Vector3(-0.50, 0.0, -0.075 * ws), hint, pal, pattern)
	_flat_tri(st, Vector3(-0.415, 0.0, 0.030 * ws), Vector3(-0.465, 0.0, 0.0), Vector3(-0.415, 0.0, -0.030 * ws), hint, pal, pattern)
	# both eyes on the upper side, the migrating one a little forward
	var eye_y := 0.042 * hs
	_eye(st, Vector3(0.330, eye_y, 0.050 * ws), Vector3(0.0, 1.0, 0.0), 0.020, pal)
	_eye(st, Vector3(0.270, eye_y, -0.055 * ws), Vector3(0.0, 1.0, 0.0), 0.020, pal)


# --- eel: garfish, conger eel -------------------------------------------------

static func _build_eel(st: SurfaceTool, pal: Dictionary, pattern: String, girth: float, seed: int) -> void:
	var hs := girth * (0.88 + 0.10 * _frac(seed, 1))
	var ws := girth * (0.84 + 0.12 * _frac(seed, 2))
	var base: Array[Vector3] = [
		Vector3(-0.48, 0.012, 0.010),
		Vector3(-0.42, 0.022, 0.018),
		Vector3(-0.34, 0.032, 0.026),
		Vector3(-0.25, 0.040, 0.032),
		Vector3(-0.15, 0.045, 0.035),
		Vector3(-0.04, 0.047, 0.036),
		Vector3(0.08, 0.046, 0.035),
		Vector3(0.19, 0.043, 0.033),
		Vector3(0.29, 0.038, 0.029),
		Vector3(0.37, 0.030, 0.023),
		Vector3(0.43, 0.019, 0.015),
		Vector3(0.47, 0.008, 0.007),
	]
	var rings := _rings(base, hs, ws, 0.1, 0.05, 0.018)
	_loft(st, rings, 8, pal, pattern)
	_cap(st, rings[0], -0.50, 8, pal, pattern)
	_cap(st, rings[rings.size() - 1], 0.50, 8, pal, pattern)
	var hint := Vector3(0.0, 0.0, 1.0)
	# continuous dorsal ribbon from behind the head to the tail tip
	for i in range(1, rings.size() - 2):
		var r0: Vector4 = rings[i]
		var r1: Vector4 = rings[i + 1]
		var b0 := Vector3(r0.x, r0.w + r0.y, 0.0)
		var b1 := Vector3(r1.x, r1.w + r1.y, 0.0)
		var h0 := 0.030 + 0.012 * float(i) / float(rings.size())
		var h1 := 0.030 + 0.012 * float(i + 1) / float(rings.size())
		_quad_fin(st, b0, b1, b1 + Vector3(-0.008, h1, 0.0), b0 + Vector3(-0.008, h0, 0.0), hint, pal, pattern)
	# a small anal ribbon along the rear half
	for i in range(2, rings.size() - 3):
		var r0: Vector4 = rings[i]
		var r1: Vector4 = rings[i + 1]
		var b0 := Vector3(r0.x, r0.w - r0.y, 0.0)
		var b1 := Vector3(r1.x, r1.w - r1.y, 0.0)
		_quad_fin(st, b0, b1, b1 + Vector3(-0.008, -0.018, 0.0), b0 + Vector3(-0.008, -0.018, 0.0), hint, pal, pattern)
	for side: float in [-1.0, 1.0]:
		_eye(st, Vector3(0.360, 0.030 * hs, 0.026 * ws * side), Vector3(0.0, 0.0, side), 0.016, pal)


# --- tuna: bluefin, storm tuna -------------------------------------------------

static func _build_tuna(st: SurfaceTool, pal: Dictionary, pattern: String, girth: float, seed: int) -> void:
	var hs := girth * (0.96 + 0.08 * _frac(seed, 1))
	var ws := girth * (0.94 + 0.10 * _frac(seed, 2))
	var base: Array[Vector3] = [
		Vector3(-0.46, 0.012, 0.010),
		Vector3(-0.40, 0.030, 0.026),
		Vector3(-0.30, 0.075, 0.066),
		Vector3(-0.16, 0.115, 0.105),
		Vector3(0.00, 0.132, 0.122),
		Vector3(0.14, 0.118, 0.110),
		Vector3(0.26, 0.090, 0.084),
		Vector3(0.35, 0.060, 0.056),
		Vector3(0.42, 0.032, 0.030),
		Vector3(0.47, 0.012, 0.011),
	]
	var rings := _rings(base, hs, ws, 0.02, 0.04, 0.0)
	_loft(st, rings, 9, pal, pattern)
	_cap(st, rings[0], -0.475, 9, pal, pattern)
	_cap(st, rings[rings.size() - 1], 0.50, 9, pal, pattern)
	var hint := Vector3(0.0, 0.0, 1.0)
	# crescent tail: a swept blade per lobe, wider chord than a sliver
	var up_a := Vector3(-0.448, 0.030 * hs, 0.0)
	var up_b := Vector3(-0.500, 0.200 * hs, 0.0)
	var up_c := Vector3(-0.478, 0.105 * hs, 0.0)
	var notch := Vector3(-0.460, 0.0, 0.0)
	var lo_a := Vector3(-0.448, -0.030 * hs, 0.0)
	var lo_b := Vector3(-0.500, -0.190 * hs, 0.0)
	var lo_c := Vector3(-0.478, -0.100 * hs, 0.0)
	_quad_fin(st, up_a, up_b, up_c, notch, hint, pal, pattern)
	_quad_fin(st, notch, lo_c, lo_b, lo_a, hint, pal, pattern)
	_flat_tri(st, up_a, notch, lo_a, hint, pal, pattern)
	# swept dorsal, second dorsal, anal
	_flat_tri(st, Vector3(0.12, 0.120 * hs, 0.0), Vector3(-0.02, 0.128 * hs, 0.0), Vector3(-0.01, 0.225 * hs, 0.0), hint, pal, pattern)
	_flat_tri(st, Vector3(-0.22, 0.115 * hs, 0.0), Vector3(-0.12, 0.116 * hs, 0.0), Vector3(-0.20, 0.170 * hs, 0.0), hint, pal, pattern)
	_flat_tri(st, Vector3(-0.08, -0.120 * hs, 0.0), Vector3(0.02, -0.122 * hs, 0.0), Vector3(-0.02, -0.175 * hs, 0.0), hint, pal, pattern)
	# finlets along the rear top and bottom
	for i in range(3):
		var fx := -0.36 + 0.055 * float(i)
		_flat_tri(st, Vector3(fx, 0.045 * hs, 0.0), Vector3(fx + 0.028, 0.040 * hs, 0.0), Vector3(fx + 0.010, 0.078 * hs, 0.0), hint, pal, pattern)
		_flat_tri(st, Vector3(fx, -0.038 * hs, 0.0), Vector3(fx + 0.028, -0.034 * hs, 0.0), Vector3(fx + 0.010, -0.072 * hs, 0.0), hint, pal, pattern)
	for side: float in [-1.0, 1.0]:
		_flat_tri(st,
			Vector3(0.16, -0.040 * hs, 0.105 * ws * side),
			Vector3(0.09, -0.060 * hs, 0.150 * ws * side),
			Vector3(0.04, -0.045 * hs, 0.100 * ws * side),
			Vector3(0.0, 1.0, 0.0), pal, pattern)
	for side: float in [-1.0, 1.0]:
		_eye(st, Vector3(0.360, 0.030 * hs, 0.040 * ws * side), Vector3(0.0, 0.0, side), 0.018, pal)


# --- shark: porbeagle ---------------------------------------------------------

static func _build_shark(st: SurfaceTool, pal: Dictionary, pattern: String, girth: float, seed: int) -> void:
	var hs := girth * (0.94 + 0.08 * _frac(seed, 1))
	var ws := girth * (0.92 + 0.10 * _frac(seed, 2))
	var base: Array[Vector3] = [
		Vector3(-0.46, 0.010, 0.008),
		Vector3(-0.38, 0.035, 0.030),
		Vector3(-0.26, 0.075, 0.066),
		Vector3(-0.10, 0.105, 0.095),
		Vector3(0.06, 0.112, 0.100),
		Vector3(0.20, 0.095, 0.086),
		Vector3(0.30, 0.070, 0.062),
		Vector3(0.38, 0.045, 0.040),
		Vector3(0.44, 0.022, 0.020),
		Vector3(0.47, 0.008, 0.007),
	]
	var rings := _rings(base, hs, ws, 0.08, 0.04, 0.0)
	_loft(st, rings, 9, pal, pattern)
	_cap(st, rings[0], -0.475, 9, pal, pattern)
	_cap(st, rings[rings.size() - 1], 0.50, 9, pal, pattern)
	var hint := Vector3(0.0, 0.0, 1.0)
	var up_a := Vector3(-0.448, 0.026 * hs, 0.0)
	var up_b := Vector3(-0.500, 0.190 * hs, 0.0)
	var up_c := Vector3(-0.476, 0.100 * hs, 0.0)
	var notch := Vector3(-0.458, 0.0, 0.0)
	var lo_a := Vector3(-0.448, -0.026 * hs, 0.0)
	var lo_b := Vector3(-0.500, -0.180 * hs, 0.0)
	var lo_c := Vector3(-0.476, -0.095 * hs, 0.0)
	_quad_fin(st, up_a, up_b, up_c, notch, hint, pal, pattern)
	_quad_fin(st, notch, lo_c, lo_b, lo_a, hint, pal, pattern)
	_flat_tri(st, up_a, notch, lo_a, hint, pal, pattern)
	# tall dorsal, second dorsal, pelvic, anal
	_quad_fin(st,
		Vector3(-0.06, 0.108 * hs, 0.0), Vector3(0.10, 0.098 * hs, 0.0),
		Vector3(0.02, 0.255 * hs, 0.0), Vector3(-0.09, 0.190 * hs, 0.0), hint, pal, pattern)
	_flat_tri(st, Vector3(-0.30, 0.045 * hs, 0.0), Vector3(-0.22, 0.048 * hs, 0.0), Vector3(-0.28, 0.095 * hs, 0.0), hint, pal, pattern)
	_flat_tri(st, Vector3(-0.34, -0.032 * hs, 0.0), Vector3(-0.25, -0.040 * hs, 0.0), Vector3(-0.31, -0.078 * hs, 0.0), hint, pal, pattern)
	_flat_tri(st, Vector3(-0.20, -0.060 * hs, 0.0), Vector3(-0.12, -0.070 * hs, 0.0), Vector3(-0.18, -0.108 * hs, 0.0), hint, pal, pattern)
	# broad pectorals
	for side: float in [-1.0, 1.0]:
		_quad_fin(st,
			Vector3(0.12, -0.060 * hs, 0.080 * ws * side),
			Vector3(0.05, -0.075 * hs, 0.130 * ws * side),
			Vector3(-0.04, -0.035 * hs, 0.190 * ws * side),
			Vector3(0.06, -0.020 * hs, 0.090 * ws * side),
			Vector3(0.0, 1.0, 0.0), pal, pattern)
	# gill slits and eyes
	for side: float in [-1.0, 1.0]:
		for i in range(2):
			var gx := 0.190 + 0.030 * float(i)
			_flat_tri(st,
				Vector3(gx, 0.062 * hs, 0.088 * ws * side),
				Vector3(gx + 0.012, 0.056 * hs, 0.086 * ws * side),
				Vector3(gx - 0.004, 0.010 * hs, 0.096 * ws * side),
				Vector3(0.0, 0.0, side), pal, pattern)
		_eye(st, Vector3(0.365, 0.035 * hs, 0.032 * ws * side), Vector3(0.0, 0.0, side), 0.016, pal)


# --- angler: anglerfish, lantern queen ----------------------------------------

static func _build_angler(st: SurfaceTool, pal: Dictionary, pattern: String, girth: float, seed: int) -> void:
	var hs := girth * (0.96 + 0.10 * _frac(seed, 1))
	var ws := girth * (0.94 + 0.10 * _frac(seed, 2))
	var base: Array[Vector3] = [
		Vector3(-0.46, 0.012, 0.010),
		Vector3(-0.38, 0.040, 0.034),
		Vector3(-0.28, 0.070, 0.062),
		Vector3(-0.14, 0.110, 0.100),
		Vector3(0.04, 0.160, 0.150),
		Vector3(0.20, 0.195, 0.185),
		Vector3(0.32, 0.215, 0.205),
		Vector3(0.40, 0.170, 0.165),
		Vector3(0.45, 0.095, 0.095),
	]
	var rings := _rings(base, hs, ws, 0.14, 0.05, 0.0)
	_loft(st, rings, 9, pal, pattern, true)
	_cap(st, rings[0], -0.475, 9, pal, pattern)
	_cap(st, rings[rings.size() - 1], 0.50, 9, pal, pattern, true)
	var hint := Vector3(0.0, 0.0, 1.0)
	# wide mouth front: a row of teeth around the lower lip
	for i in range(5):
		var th := TAU * (float(i) + 0.5) / 5.0
		var a := Vector3(0.475, sin(th) * 0.055, cos(th) * 0.055)
		var b := Vector3(0.500, sin(th) * 0.030, cos(th) * 0.030)
		var c := Vector3(0.475, sin(th) * 0.085, cos(th) * 0.085)
		_flat_tri(st, a, b, c, Vector3(0.0, 0.0, 1.0), pal, pattern)
	# small caudal fan
	_flat_tri(st, Vector3(-0.455, 0.020 * hs, 0.0), Vector3(-0.50, 0.075 * hs, 0.0), Vector3(-0.465, 0.0, 0.0), hint, pal, pattern)
	_flat_tri(st, Vector3(-0.465, 0.0, 0.0), Vector3(-0.50, -0.070 * hs, 0.0), Vector3(-0.455, -0.020 * hs, 0.0), hint, pal, pattern)
	# pectorals
	for side: float in [-1.0, 1.0]:
		_flat_tri(st,
			Vector3(0.10, -0.080 * hs, 0.100 * ws * side),
			Vector3(0.02, -0.100 * hs, 0.140 * ws * side),
			Vector3(0.00, -0.070 * hs, 0.100 * ws * side),
			Vector3(0.0, 1.0, 0.0), pal, pattern)
	# lure stalk and bulb on the forehead
	_quad_fin(st,
		Vector3(0.250, 0.215 * hs, 0.0), Vector3(0.285, 0.225 * hs, 0.0),
		Vector3(0.400, 0.320 * hs, 0.0), Vector3(0.365, 0.315 * hs, 0.0), hint, pal, pattern)
	_lure_bulb(st, Vector3(0.415, 0.330 * hs, 0.0), 0.030, pal)
	for side: float in [-1.0, 1.0]:
		_eye(st, Vector3(0.330, 0.140 * hs, 0.130 * ws * side), Vector3(0.0, 0.0, side), 0.022, pal)


static func _lure_bulb(st: SurfaceTool, at: Vector3, radius: float, pal: Dictionary) -> void:
	var color: Color = pal["fin"] as Color
	var up := Vector3(0.0, 1.0, 0.0)
	var side := Vector3(1.0, 0.0, 0.0)
	var fwd := Vector3(0.0, 0.0, 1.0)
	var top := at + up * radius
	var bottom := at - up * radius
	var ring: Array[Vector3] = [at + side * radius, at + fwd * radius, at - side * radius, at - fwd * radius]
	for i in range(4):
		var a := ring[i]
		var b := ring[(i + 1) % 4]
		_flat_tri_color(st, top, a, b, color)
		_flat_tri_color(st, bottom, b, a, color)


static func _flat_tri_color(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 0.000000000001:
		return
	n = n.normalized()
	st.set_normal(n)
	st.set_color(color)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(color)
	st.add_vertex(b)
	st.set_normal(n)
	st.set_color(color)
	st.add_vertex(c)


# --- blob: lumpfish, monkfish -------------------------------------------------

static func _build_blob(st: SurfaceTool, pal: Dictionary, pattern: String, girth: float, seed: int, length_cm: float) -> void:
	var hs := girth * (0.94 + 0.12 * _frac(seed, 1))
	var ws := girth * (0.92 + 0.12 * _frac(seed, 2))
	var base: Array[Vector3] = [
		Vector3(-0.44, 0.030, 0.026),
		Vector3(-0.36, 0.095, 0.085),
		Vector3(-0.24, 0.160, 0.148),
		Vector3(-0.08, 0.205, 0.190),
		Vector3(0.08, 0.215, 0.198),
		Vector3(0.22, 0.185, 0.170),
		Vector3(0.34, 0.130, 0.118),
		Vector3(0.43, 0.060, 0.055),
	]
	var rings := _rings(base, hs, ws, 0.0, 0.0)
	# lumpy silhouette: each ring swells a little differently
	for i in range(rings.size()):
		var r: Vector4 = rings[i]
		var lump := 1.0 + 0.09 * sin(float(i) * 2.3 + _frac(seed, 5) * TAU)
		rings[i] = Vector4(r.x, r.y * lump, r.z * lump, r.w)
	_loft(st, rings, 10, pal, pattern)
	_cap(st, rings[0], -0.455, 10, pal, pattern)
	_cap(st, rings[rings.size() - 1], 0.50, 10, pal, pattern)
	var hint := Vector3(0.0, 0.0, 1.0)
	# round caudal fan
	_quad_fin(st,
		Vector3(-0.445, 0.028 * hs, 0.0), Vector3(-0.50, 0.090 * hs, 0.0),
		Vector3(-0.475, 0.0, 0.0), Vector3(-0.50, -0.085 * hs, 0.0), hint, pal, pattern)
	_flat_tri(st, Vector3(-0.445, 0.028 * hs, 0.0), Vector3(-0.475, 0.0, 0.0), Vector3(-0.445, -0.026 * hs, 0.0), hint, pal, pattern)
	# small dorsal and pectorals
	_flat_tri(st, Vector3(-0.18, 0.200 * hs, 0.0), Vector3(-0.08, 0.208 * hs, 0.0), Vector3(-0.16, 0.260 * hs, 0.0), hint, pal, pattern)
	for side: float in [-1.0, 1.0]:
		_flat_tri(st,
			Vector3(0.14, -0.120 * hs, 0.150 * ws * side),
			Vector3(0.04, -0.140 * hs, 0.195 * ws * side),
			Vector3(0.00, -0.110 * hs, 0.135 * ws * side),
			Vector3(0.0, 1.0, 0.0), pal, pattern)
	for side: float in [-1.0, 1.0]:
		_eye(st, Vector3(0.320, 0.090 * hs, 0.130 * ws * side), Vector3(0.0, 0.0, side), 0.022, pal)
	# the monkfish grows a forehead lure too
	if length_cm >= 65.0:
		_quad_fin(st,
			Vector3(0.240, 0.205 * hs, 0.0), Vector3(0.270, 0.215 * hs, 0.0),
			Vector3(0.380, 0.300 * hs, 0.0), Vector3(0.350, 0.296 * hs, 0.0), hint, pal, pattern)
		_lure_bulb(st, Vector3(0.395, 0.310 * hs, 0.0), 0.026, pal)


# --- squid: squid, cuttlefish -------------------------------------------------

static func _build_squid(st: SurfaceTool, pal: Dictionary, pattern: String, girth: float, seed: int) -> void:
	var hs := girth * (0.92 + 0.10 * _frac(seed, 1))
	var ws := girth * (0.90 + 0.12 * _frac(seed, 2))
	var base: Array[Vector3] = [
		Vector3(-0.50, 0.006, 0.005),
		Vector3(-0.44, 0.035, 0.030),
		Vector3(-0.34, 0.075, 0.065),
		Vector3(-0.22, 0.105, 0.092),
		Vector3(-0.08, 0.118, 0.105),
		Vector3(0.06, 0.110, 0.098),
		Vector3(0.16, 0.090, 0.080),
		Vector3(0.24, 0.075, 0.068),
		Vector3(0.30, 0.070, 0.064),
	]
	var rings := _rings(base, hs, ws, -0.16, 0.05)
	_loft(st, rings, 8, pal, pattern)
	_cap(st, rings[0], -0.50, 8, pal, pattern)
	_cap(st, rings[rings.size() - 1], 0.335, 8, pal, pattern)
	var hint := Vector3(0.0, 0.0, 1.0)
	# mantle fins near the tail
	for side: float in [-1.0, 1.0]:
		_quad_fin(st,
			Vector3(-0.34, 0.020 * hs, 0.060 * ws * side),
			Vector3(-0.22, 0.030 * hs, 0.085 * ws * side),
			Vector3(-0.20, 0.0, 0.190 * ws * side),
			Vector3(-0.36, 0.0, 0.145 * ws * side),
			Vector3(0.0, 1.0, 0.0), pal, pattern)
	# eight tentacles spread forward from the head
	for i in range(8):
		var th := TAU * float(i) / 8.0
		var root := Vector3(0.300, sin(th) * 0.050, cos(th) * 0.045)
		var mid := Vector3(0.395, sin(th) * 0.080, cos(th) * 0.075)
		var tip := Vector3(0.500 if i % 2 == 0 else 0.465, sin(th) * 0.105, cos(th) * 0.100)
		var tangent := Vector3(0.0, cos(th), -sin(th))
		_flat_tri(st, root, mid, tip, tangent, pal, pattern)
	# eyes on the head sides
	for side: float in [-1.0, 1.0]:
		_eye(st, Vector3(0.250, 0.020 * hs, 0.072 * ws * side), Vector3(0.0, 0.0, side), 0.022, pal)


# --- lobster ------------------------------------------------------------------

static func _build_lobster(st: SurfaceTool, pal: Dictionary, pattern: String, girth: float, seed: int) -> void:
	var hs := girth * (0.95 + 0.10 * _frac(seed, 1))
	var ws := girth * (0.95 + 0.10 * _frac(seed, 2))
	var base: Array[Vector3] = [
		Vector3(-0.44, 0.020, 0.030),
		Vector3(-0.36, 0.040, 0.055),
		Vector3(-0.28, 0.050, 0.070),
		Vector3(-0.18, 0.055, 0.080),
		Vector3(-0.08, 0.052, 0.078),
		Vector3(0.02, 0.050, 0.075),
		Vector3(0.12, 0.048, 0.072),
		Vector3(0.22, 0.045, 0.068),
	]
	var rings := _rings(base, hs, ws, 0.0, 0.0, 0.0)
	for i in range(rings.size()):
		var r: Vector4 = rings[i]
		var seg := 1.0 + 0.10 * sin(float(i) * 2.6)
		rings[i] = Vector4(r.x, r.y * seg, r.z * seg, r.w)
	_loft(st, rings, 10, pal, pattern)
	_cap(st, rings[0], -0.455, 10, pal, pattern)
	_cap(st, rings[rings.size() - 1], 0.255, 10, pal, pattern)
	var hint := Vector3(0.0, 0.0, 1.0)
	# tail fan: three leaves
	for i in range(3):
		var th := TAU * float(i) / 3.0
		_flat_tri(st,
			Vector3(-0.440, 0.020, 0.025),
			Vector3(-0.500, sin(th) * 0.060, cos(th) * 0.060),
			Vector3(-0.440, -0.015, -0.025),
			Vector3(0.0, 1.0, 0.0), pal, pattern)
	# claws and arms
	for side: float in [-1.0, 1.0]:
		_quad_fin(st,
			Vector3(0.230, 0.020, 0.060 * ws * side),
			Vector3(0.340, 0.025, 0.110 * ws * side),
			Vector3(0.345, -0.015, 0.095 * ws * side),
			Vector3(0.235, -0.020, 0.050 * ws * side),
			hint, pal, pattern)
		_quad_fin(st,
			Vector3(0.340, 0.030, 0.100 * ws * side),
			Vector3(0.455, 0.035, 0.150 * ws * side),
			Vector3(0.420, 0.020, 0.195 * ws * side),
			Vector3(0.330, 0.015, 0.125 * ws * side),
			Vector3(0.0, 1.0, 0.0), pal, pattern)
		_flat_tri(st,
			Vector3(0.440, 0.030, 0.140 * ws * side),
			Vector3(0.500, 0.045, 0.175 * ws * side),
			Vector3(0.470, 0.0, 0.200 * ws * side),
			Vector3(0.0, 1.0, 0.0), pal, pattern)
		# antenna
		_quad_fin(st,
			Vector3(0.255, 0.040, 0.045 * ws * side),
			Vector3(0.445, 0.090, 0.115 * ws * side),
			Vector3(0.450, 0.080, 0.100 * ws * side),
			Vector3(0.260, 0.030, 0.035 * ws * side),
			Vector3(0.0, 0.0, 1.0), pal, pattern)
		# two walking legs
		for k in range(2):
			var lx := 0.060 + 0.070 * float(k)
			_quad_fin(st,
				Vector3(lx, -0.030, 0.060 * ws * side),
				Vector3(lx - 0.060, -0.080, 0.125 * ws * side),
				Vector3(lx - 0.075, -0.075, 0.115 * ws * side),
				Vector3(lx - 0.010, -0.025, 0.050 * ws * side),
				Vector3(0.0, 0.0, 1.0), pal, pattern)
		_eye(st, Vector3(0.225, 0.055, 0.055 * ws * side), Vector3(0.0, 0.3, side), 0.018, pal)


## Wide shell, two raised claws and eight bent legs. The crab faces +X like the
## fish, so its long side is Z.
static func _build_crab(st: SurfaceTool, pal: Dictionary, pattern: String, seed: int) -> void:
	var wide := 0.95 + 0.10 * _frac(seed, 1)
	var rings: Array[Vector4] = []
	for r: Array in [[-0.22, 0.030, 0.150], [-0.16, 0.070, 0.240], [-0.06, 0.098, 0.310], [0.05, 0.100, 0.325], [0.14, 0.078, 0.280], [0.20, 0.040, 0.190]]:
		rings.append(Vector4(float(r[0]), float(r[1]), float(r[2]) * wide, 0.02))
	_loft(st, rings, 10, pal, pattern)
	_cap(st, rings[0], -0.245, 10, pal, pattern)
	_cap(st, rings[rings.size() - 1], 0.225, 10, pal, pattern)
	for side: float in [-1.0, 1.0]:
		var flip := Vector3(1.0, 1.0, side)
		_limb(st, Vector3(0.10, 0.0, 0.25) * flip, Vector3(0.26, 0.02, 0.38) * flip, 0.035, 0.040, pal, pattern)
		_limb(st, Vector3(0.26, 0.02, 0.38) * flip, Vector3(0.40, 0.06, 0.30) * flip, 0.062, 0.070, pal, pattern)
		_limb(st, Vector3(0.40, 0.07, 0.31) * flip, Vector3(0.50, 0.12, 0.17) * flip, 0.050, 0.010, pal, pattern)
		_limb(st, Vector3(0.40, 0.04, 0.27) * flip, Vector3(0.48, 0.03, 0.15) * flip, 0.036, 0.008, pal, pattern)
		for k in 4:
			var x := 0.07 - 0.085 * float(k)
			var knee := Vector3(x * 1.7 - 0.02, 0.07, 0.42 - 0.02 * float(k))
			_limb(st, Vector3(x, 0.0, 0.24) * flip, knee * flip, 0.024, 0.022, pal, pattern)
			_limb(st, knee * flip, Vector3(x * 2.4 - 0.04, -0.11, 0.53 - 0.03 * float(k)) * flip, 0.021, 0.005, pal, pattern)
		_limb(st, Vector3(0.19, 0.05, 0.05) * flip, Vector3(0.235, 0.105, 0.055) * flip, 0.011, 0.013, pal, pattern)
		_eye(st, Vector3(0.250, 0.108, 0.055) * flip, Vector3(1.0, 0.0, 0.0), 0.020, pal)


## A tapered four-sided limb between two points.
static func _limb(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, pal: Dictionary, _pattern: String) -> void:
	var along := (b - a).normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := side.cross(along).normalized()
	var top: Color = pal["back"]
	var under: Color = pal["fin"]
	var mid := (a + b) * 0.5
	const SIDES := 4
	for i in SIDES:
		var d0 := side * cos(TAU * float(i) / SIDES) + up * sin(TAU * float(i) / SIDES)
		var d1 := side * cos(TAU * float(i + 1) / SIDES) + up * sin(TAU * float(i + 1) / SIDES)
		var col := under.lerp(top, clampf(0.5 + d0.y, 0.0, 1.0))
		_body_tri(st, a + d0 * ra, a + d1 * ra, b + d1 * rb, mid, col, col, col)
		_body_tri(st, a + d0 * ra, b + d1 * rb, b + d0 * rb, mid, col, col, col)
		_body_tri(st, b + d0 * rb, b + d1 * rb, b + along * rb * 0.7, mid, col, col, col)

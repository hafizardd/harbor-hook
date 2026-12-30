class_name KestrelSet
extends BranchSet
## Kestrel Rock (M16): a lonely lighthouse rock with trophy waters. Layered slate
## crags with lichen tops rise in steps behind the working deck to a granite
## lighthouse, reached by a zig-zag timber stair. Turf-roofed cabins, a derrick, a
## signal mast, fish racks and a whale-jaw arch fill the ledges; skerries and a
## bell buoy lie further out. Everything static is flattened into a few
## vertex-colour meshes; birds and smoke are MultiMeshes moved in _process.
## The rock shapes in MASSES also feed tools/bake_kestrel_mask.gd, so the
## shoreline foam always matches the geometry.

const IslandSetScript := preload("res://scripts/island_set.gd")
const MASK_PATH := "res://assets/textures/shore_mask_kestrel.png"

const SLATE := Color(0.35, 0.40, 0.45)
const SLATE_WARM := Color(0.48, 0.47, 0.44)
const SLATE_WET := Color(0.25, 0.30, 0.30)
const LICHEN := Color(0.52, 0.55, 0.31)
const MOSS := Color(0.35, 0.46, 0.27)
const TURF := Color(0.39, 0.48, 0.26)
const HEATHER := Color(0.52, 0.38, 0.47)
const GRANITE := Color(0.62, 0.61, 0.58)
const GUANO := Color(0.88, 0.88, 0.83)
const TARRED := Color(0.23, 0.20, 0.19)
const BONE := Color(0.88, 0.84, 0.73)

## Rock stacks: center x, z, radius x, z, squareness (1 = ellipse, lower = boxier),
## top height, layer count, ledge width in metres, seed, optional tilt of the
## strata (rise per metre along x, z). The first FIRST_SKERRY stacks form the island.
const MASSES: Array = [
	[-0.5, -6.6, 9.0, 3.3, 0.55, 0.92, 1, 0.0, 11], # shelf behind the deck
	[-11.3, -5.2, 3.0, 4.0, 0.8, 2.1, 2, 0.35, 12], # west shoulder
	[-10.7, -1.4, 2.2, 1.9, 0.9, 0.7, 1, 0.0, 13],
	[-3.2, -10.6, 8.4, 3.6, 0.65, 2.6, 2, 0.3, 14], # cabin terrace
	[2.9, -12.5, 4.5, 3.6, 0.75, 5.2, 3, 0.35, 15], # lighthouse rock
	[-6.6, -13.3, 4.4, 3.2, 0.8, 5.6, 4, 0.4, 16, 0.1, -0.12], # crag
	[-5.1, -13.6, 2.9, 2.4, 0.9, 7.2, 4, 0.3, 17, -0.12, -0.2], # pinnacle
	[-1.8, -14.9, 3.4, 2.6, 0.9, 4.6, 3, 0.4, 18, -0.1, -0.1], # saddle
	[8.8, -7.4, 2.9, 3.0, 0.8, 1.5, 2, 0.25, 19], # east shelf
	[8.8, -11.4, 2.5, 2.5, 0.85, 3.1, 2, 0.35, 20],
	[0.0, -16.6, 7.4, 2.5, 0.7, 2.1, 2, 0.5, 21], # north apron
	[9.7, -4.2, 1.5, 1.3, 1.0, 0.6, 1, 0.0, 22],
	[-5.3, -13.8, 2.5, 2.0, 0.95, 8.8, 5, 0.17, 23, -0.4, -0.45], # spires
	[-2.9, -13.9, 1.7, 1.5, 1.0, 6.7, 4, 0.18, 24, -0.4, -0.3],
	[-8.4, -13.2, 1.9, 1.7, 1.0, 7.0, 4, 0.2, 25, 0.4, -0.3],
	# Skerries and sea stacks
	[-19.5, -8.5, 2.6, 1.8, 0.9, 1.7, 2, 0.4, 31, 0.12, -0.16],
	[-17.6, 0.6, 1.4, 1.0, 1.0, 0.8, 1, 0.0, 32, -0.2, -0.1],
	[-16.2, -14.5, 1.5, 1.3, 1.0, 3.8, 4, 0.1, 33, -0.4, -0.2],
	[14.2, -13.2, 1.6, 1.4, 1.0, 3.9, 4, 0.12, 34, 0.35, -0.3],
	[16.6, -11.2, 1.5, 1.0, 1.0, 0.9, 1, 0.0, 35, 0.2, -0.22],
	[18.6, -4.6, 1.6, 1.1, 1.0, 0.7, 1, 0.0, 36, -0.18, -0.2],
	[-9.5, -21.5, 2.3, 1.6, 0.9, 1.4, 2, 0.4, 37, 0.1, 0.1],
	[5.0, -23.0, 2.0, 1.5, 0.9, 1.9, 2, 0.3, 38, -0.2, 0.1],
]
const FIRST_SKERRY: int = 15
const TERRACE_Y := 2.6
const PAD_Y := 5.2
const TOWER := Vector3(3.9, PAD_Y, -12.5)
const BUOY_POS := Vector3(-14.4, 0.0, 7.6)
const MAST_POS := Vector3(-11.9, 2.1, -6.3)
const BIRDS: int = 7
const PUFFS: int = 6 # per chimney


## Collects coloured triangles for one merged mesh.
class Batch:
	extends RefCounted
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var _box := BoxMesh.new()
	var _prism := PrismMesh.new()

	## Flat triangle whose front side looks towards `out`.
	func tri(p0: Vector3, p1: Vector3, p2: Vector3, c0: Color, c1: Color, c2: Color, out: Vector3) -> void:
		var n := (p1 - p0).cross(p2 - p0)
		if n.length_squared() < 0.0000001:
			return
		n = n.normalized()
		if n.dot(out) < 0.0:
			n = -n
			verts.append_array([p0, p1, p2])
			colors.append_array([c0, c1, c2])
		else: # Godot front faces wind clockwise
			verts.append_array([p0, p2, p1])
			colors.append_array([c0, c2, c1])
		normals.append_array([n, n, n])

	func box(size: Vector3, xf: Transform3D, color: Color) -> void:
		HarborArt._append_primitive(_box, xf * Transform3D(Basis.from_scale(size), Vector3.ZERO), color, verts, normals, colors)

	func box_at(size: Vector3, pos: Vector3, color: Color) -> void:
		box(size, Transform3D(Basis.IDENTITY, pos), color)

	## Triangular prism, ridge along local x, base centre at the origin of xf.
	func prism(width: float, depth: float, rise: float, xf: Transform3D, color: Color) -> void:
		var local := Basis(Vector3.UP, PI * 0.5) * Basis.from_scale(Vector3(depth, rise, width))
		HarborArt._append_primitive(_prism, xf * Transform3D(local, Vector3(0.0, rise * 0.5, 0.0)), color, verts, normals, colors)

	## Square beam between two points.
	func beam(a: Vector3, b: Vector3, thick: float, color: Color, height: float = -1.0) -> void:
		var dir := b - a
		if dir.length() < 0.001:
			return
		var up := Vector3.UP if absf(dir.normalized().y) < 0.98 else Vector3.RIGHT
		var basis := Basis.looking_at(dir, up)
		box(Vector3(thick, thick if height < 0.0 else height, dir.length()), Transform3D(basis, (a + b) * 0.5), color)

	## Faceted frustum standing on the origin of xf.
	func frustum(r0: float, r1: float, h: float, xf: Transform3D, color: Color, sides: int = 8, capped: bool = true) -> void:
		var top := Vector3(0.0, h, 0.0)
		for i in sides:
			var a0 := TAU * (float(i) + 0.5) / float(sides)
			var a1 := TAU * (float(i) + 1.5) / float(sides)
			var d0 := Vector3(cos(a0), 0.0, sin(a0))
			var d1 := Vector3(cos(a1), 0.0, sin(a1))
			var b0 := xf * (d0 * r0)
			var b1 := xf * (d1 * r0)
			var t0 := xf * (d0 * r1 + top)
			var t1 := xf * (d1 * r1 + top)
			var out := xf.basis * (d0 + d1 + Vector3(0.0, (r0 - r1) / maxf(h, 0.01), 0.0))
			tri(b0, b1, t0, color, color, color, out)
			tri(b1, t1, t0, color, color, color, out)
			if capped and r1 > 0.01:
				tri(t0, t1, xf * top, color, color, color, xf.basis.y)
			if capped and r0 > 0.01:
				tri(b0, b1, xf.origin, color, color, color, -xf.basis.y)

	func post(pos: Vector3, r: float, h: float, color: Color, sides: int = 7) -> void:
		frustum(r * 1.06, r, h, Transform3D(Basis.IDENTITY, pos), color, sides)

	## Rope sagging between two points.
	func rope(a: Vector3, b: Vector3, sag: float, color: Color, thick: float = 0.04, segments: int = 4) -> void:
		var prev := a
		for i in range(1, segments + 1):
			var t := float(i) / float(segments)
			var p := a.lerp(b, t) - Vector3(0.0, sag * 4.0 * t * (1.0 - t), 0.0)
			beam(prev, p, thick, color)
			prev = p

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return m


var _rng := RandomNumberGenerator.new()
var _solid := Batch.new() # large massing, casts shadows
var _props := Batch.new() # small dressing, no shadows
var _glass := Batch.new() # windows and lantern panes, glow at night
var _plank_xf: Array[Transform3D] = []
var _plank_col: Array[Color] = []
var _rock_xf: Array[Transform3D] = []
var _rock_col: Array[Color] = []
var _tuft_xf: Array[Transform3D] = []
var _tuft_col: Array[Color] = []
var _ledges: Array[Vector3] = [] # nesting spots on the high crags
var _jetty: Node3D
var _tier: int = 1
var _beam_pivot: Node3D
var _halo: MeshInstance3D
var _buoy: Node3D
var _flags: Node3D
var _flag_mats: Array[ShaderMaterial] = []
var _bird_bodies: MultiMesh
var _bird_wings: MultiMesh
var _birds: Array[Dictionary] = []
var _smoke: MultiMesh
var _smoke_bases: Array[Vector3] = []
var _wind := Vector2(0.45, 0.08)
var _wave_mult: float = 1.0
var _time: float = 0.0


func _init() -> void:
	shore_mask_path = MASK_PATH
	pan_bounds = Rect2(-12.0, -14.0, 24.0, 20.0)
	landmark = Vector2(-3.0, -8.0)
	landmark_on_map = Vector2(3.9, -12.4)
	landmark_zoom = 2
	landmark_name = "Lighthouse"
	landmark_icon = "lighthouse"


func build(p_time_of_day: TimeOfDay) -> void:
	super.build(p_time_of_day)
	_rng.seed = 7316
	_build_rocks()
	_build_ground_cover()
	_build_deck()
	_build_finger_pier()
	_build_ferry_stage()
	_build_stairs()
	_build_lighthouse()
	_build_cabins()
	_build_derrick()
	_build_signal_mast()
	_build_fish_rack(Vector3(-10.9, 2.1, -3.8))
	_build_whale_arch(Vector3(6.9, 0.92, -6.3))
	_build_anchor(Vector3(9.2, 1.5, -5.7))
	_build_deck_props()
	_build_lanterns()
	_build_buoy()
	_build_birds()
	_build_smoke()
	_commit_batches()
	_build_jetty()
	add_child(SeaBackdrop.harbor_ring("kestrel_rock"))
	apply_tier(1, false)


func apply_tier(tier: int, animate: bool = true) -> void:
	_tier = tier
	if _jetty == null:
		return
	var was := _jetty.visible
	_jetty.visible = tier >= 2
	if _jetty.visible and not was and animate and is_inside_tree():
		HarborArt.pop_in(_jetty)


func set_weather_wind(wind: Vector2, wave_height: float = 0.07) -> void:
	_wind = wind
	_wave_mult = clampf(wave_height / 0.07, 0.65, 2.8)
	for m in _flag_mats:
		m.set_shader_parameter("wind_strength", clampf(wind.length(), 0.2, 3.5))


func refresh_lighthouse() -> void:
	_process(0.0)


func _process(real_delta: float) -> void:
	var delta := WorldTime.scaled(real_delta)
	_time += delta
	var speed := clampf(_wind.length(), 0.25, 3.5)
	if _buoy != null:
		_buoy.position.y = sin(_time * 1.5) * 0.08 * _wave_mult
		_buoy.rotation = Vector3(cos(_time * 1.1) * 0.08, 0.4, sin(_time * 1.35) * 0.11) * Vector3(_wave_mult, 1.0, _wave_mult)
	if _flags != null:
		var yaw := atan2(-_wind.y, _wind.x) if _wind.length_squared() > 0.001 else 0.0
		_flags.rotation.y = yaw + sin(_time * (1.2 + speed)) * 0.12
	var night := time_of_day != null and time_of_day.is_night()
	if _beam_pivot != null:
		_beam_pivot.visible = night
		_beam_pivot.rotation.y = 0.5 + _time * 0.32
		_halo.visible = night
	_update_birds()
	_update_smoke(speed)


# ------------------------------------------------------------- rock shape ----

## Horizontal rings of one rock stack from the seabed to its top edge.
## Returns [rings: Array[PackedVector3Array], bands: PackedInt32Array] where
## band i describes the strip between ring i and i + 1 (0 wet, 1 cliff, 2 ledge).
static func mass_rings(spec: Array) -> Array:
	var cx: float = spec[0]
	var cz: float = spec[1]
	var rx: float = spec[2]
	var rz: float = spec[3]
	var square: float = spec[4]
	var top: float = spec[5]
	var layers: int = spec[6]
	var ledge: float = spec[7]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(spec[8]) * 977
	var n := clampi(int((rx + rz) * 2.6), 9, 30)
	var offs := PackedVector2Array()
	var s := PackedFloat32Array()
	for i in n:
		var a := TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / float(n)
		var c := cos(a)
		var d := sin(a)
		var f := rng.randf_range(0.9, 1.08)
		offs.append(Vector2(signf(c) * pow(absf(c), square) * rx, signf(d) * pow(absf(d), square) * rz) * f)
		s.append(1.0)
	var mean := (rx + rz) * 0.5
	var rings: Array[PackedVector3Array] = []
	var bands := PackedInt32Array()
	var ring := PackedVector3Array()
	for i in n:
		ring.append(Vector3(cx + offs[i].x * 1.0, -1.0, cz + offs[i].y * 1.0) + Vector3(offs[i].x, 0.0, offs[i].y).normalized() * 0.35)
	rings.append(ring)
	ring = PackedVector3Array()
	for i in n:
		ring.append(Vector3(cx + offs[i].x, minf(0.3, top * 0.5) + rng.randf_range(-0.07, 0.07), cz + offs[i].y))
	rings.append(ring)
	bands.append(0)
	var y_lo := 0.3
	for k in layers:
		var y_hi := top if k == layers - 1 else top * (float(k + 1) + rng.randf_range(-0.14, 0.14)) / float(layers)
		if y_hi - y_lo > 0.8:
			ring = PackedVector3Array()
			var ym := lerpf(y_lo, y_hi, rng.randf_range(0.4, 0.6))
			for i in n:
				s[i] -= rng.randf_range(-0.05, 0.16) / mean
				ring.append(Vector3(cx + offs[i].x * s[i], ym + rng.randf_range(-0.16, 0.16), cz + offs[i].y * s[i]))
			rings.append(ring)
			bands.append(1)
		ring = PackedVector3Array()
		var last := k == layers - 1
		for i in n:
			s[i] -= rng.randf_range(0.03, 0.17) / mean
			ring.append(Vector3(cx + offs[i].x * s[i], y_hi + (0.0 if last else rng.randf_range(-0.1, 0.1)), cz + offs[i].y * s[i]))
		rings.append(ring)
		bands.append(1)
		if not last:
			var inner := PackedVector3Array()
			for i in n:
				s[i] -= ledge * rng.randf_range(0.2, 1.8) / mean
				inner.append(Vector3(cx + offs[i].x * s[i], ring[i].y + 0.05, cz + offs[i].y * s[i]))
			rings.append(inner)
			bands.append(2)
		y_lo = y_hi
	if spec.size() > 9:
		for k in range(2, rings.size()):
			for i in n:
				var v := rings[k][i]
				rings[k][i].y = tilted_y(spec, v.x, v.y, v.z)
	return [rings, bands]


## Applies the strata tilt of a stack; it fades out towards the waterline.
static func tilted_y(spec: Array, x: float, y: float, z: float) -> float:
	if spec.size() <= 9:
		return y
	var lean := (x - float(spec[0])) * float(spec[9]) + (z - float(spec[1])) * float(spec[10])
	return y + lean * smoothstep(0.3, 1.2, y)


## Waterline outline (world x, z) of every rock stack.
static func shoreline_polygons() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for spec: Array in MASSES:
		var rings: Array[PackedVector3Array] = mass_rings(spec)[0]
		var poly := PackedVector2Array()
		for i in rings[0].size():
			var p := rings[0][i].lerp(rings[1][i], -rings[0][i].y / (rings[1][i].y - rings[0][i].y))
			poly.append(Vector2(p.x, p.z))
		out.append(poly)
	return out


## Positive inside land (metres), negative in the water.
static func shore_sdf(p: Vector2, polygons: Array[PackedVector2Array]) -> float:
	var best := -100.0
	for poly in polygons:
		var d := INF
		for i in poly.size():
			var a := poly[i]
			d = minf(d, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, a, poly[(i + 1) % poly.size()])))
		d = sqrt(d)
		best = maxf(best, d if Geometry2D.is_point_in_polygon(p, poly) else -d)
	return best


func _build_rocks() -> void:
	var rock := Batch.new()
	for m in MASSES.size():
		var spec: Array = MASSES[m]
		_add_mass(rock, spec, m)
	var mi := MeshInstance3D.new()
	mi.name = "Crags"
	mi.mesh = rock.mesh()
	mi.material_override = _vertex_mat(0.95)
	add_child(mi)


func _add_mass(rock: Batch, spec: Array, index: int) -> void:
	var data := mass_rings(spec)
	var rings: Array[PackedVector3Array] = data[0]
	var bands: PackedInt32Array = data[1]
	var center := Vector3(float(spec[0]), 0.0, float(spec[1]))
	var top: float = spec[5]
	var high := top > 4.0 or (index >= FIRST_SKERRY and top > 1.5)
	var n := rings[0].size()
	var layer_tint := 0.0
	for b in bands.size():
		var lo := rings[b]
		var hi := rings[b + 1]
		if bands[b] == 2:
			layer_tint = _rng.randf_range(-0.045, 0.045)
		for i in n:
			var j := (i + 1) % n
			var mid := (lo[i] + lo[j] + hi[i] + hi[j]) * 0.25
			var out := Vector3(mid.x - center.x, 0.0, mid.z - center.z).normalized()
			match bands[b]:
				0:
					var wet := SLATE_WET.lightened(_rng.randf_range(0.0, 0.08))
					var damp := wet.lerp(SLATE, 0.4)
					_quad(rock, lo[i], lo[j], hi[i], hi[j], wet, damp, out)
				1:
					var c := _cliff_color(mid.y, layer_tint)
					_quad(rock, lo[i], lo[j], hi[i], hi[j], c.darkened(0.07), c, out)
					if high and mid.y > 2.2 and _rng.randf() < 0.3:
						_guano(rock, lo[i], lo[j], hi[i], hi[j], out)
				2:
					var green := LICHEN.lerp(MOSS, _rng.randf())
					if _rng.randf() < 0.3:
						green = green.lerp(SLATE_WARM, 0.75)
					_quad(rock, lo[i], lo[j], hi[i], hi[j], green.lerp(SLATE_WARM, 0.3), green, Vector3.UP)
					if high and mid.y > 2.5 and lo[i].distance_to(hi[i]) > 0.3:
						_ledges.append(lo[i].lerp(hi[i], 0.6))
	_add_top(rock, rings[rings.size() - 1], spec, index)


func _quad(b: Batch, a0: Vector3, a1: Vector3, b0: Vector3, b1: Vector3, low: Color, high: Color, out: Vector3) -> void:
	var v := _rng.randf_range(-0.028, 0.028)
	var l2 := Color(low.r + v, low.g + v, low.b + v)
	var h2 := Color(high.r + v, high.g + v, high.b + v)
	if _rng.randf() < 0.5:
		b.tri(a0, a1, b0, low, low, high, out)
		b.tri(a1, b1, b0, l2, h2, h2, out)
	else:
		b.tri(a0, a1, b1, low, low, high, out)
		b.tri(a0, b1, b0, l2, h2, h2, out)


func _cliff_color(y: float, tint: float) -> Color:
	var c := SLATE.lerp(SLATE_WARM, clampf(_rng.randf_range(-0.1, 0.8), 0.0, 1.0))
	c = c.darkened(0.12 * (1.0 - smoothstep(0.3, 2.4, y)))
	return Color(c.r + tint, c.g + tint, c.b + tint)


## Pale streak running down a cliff facet from the ledge above.
func _guano(b: Batch, a0: Vector3, a1: Vector3, b0: Vector3, b1: Vector3, out: Vector3) -> void:
	var t := _rng.randf_range(0.25, 0.7)
	var w := _rng.randf_range(0.018, 0.045)
	var lift := out * 0.045
	var top0 := b0.lerp(b1, t - w) + lift
	var top1 := b0.lerp(b1, t + w) + lift
	var foot := a0.lerp(a1, t).lerp(b0.lerp(b1, t), _rng.randf_range(0.15, 0.5)) + lift
	b.tri(top0, top1, foot, GUANO, GUANO, GUANO.lerp(SLATE, 0.5), out)


func _add_top(b: Batch, edge: PackedVector3Array, spec: Array, index: int) -> void:
	var center := Vector3(float(spec[0]), 0.0, float(spec[1]))
	var top: float = spec[5]
	var n := edge.size()
	var bare := index >= FIRST_SKERRY or index == 2 or index >= 11
	var steps: Array[float] = [1.0, 0.82, 0.55, 0.28, 0.0]
	for k in steps.size() - 1:
		for i in n:
			var j := (i + 1) % n
			var p: Array[Vector3] = []
			var c: Array[Color] = []
			for q: Array in [[i, k], [j, k], [i, k + 1], [j, k + 1]]:
				var e := edge[int(q[0])]
				var f: float = steps[int(q[1])]
				var pt := Vector3(lerpf(center.x, e.x, f), 0.0, lerpf(center.z, e.z, f))
				pt.y = tilted_y(spec, pt.x, top, pt.z) + (0.03 if f < 0.9 else 0.0)
				p.append(pt)
				c.append(_top_color(pt, f, bare))
			b.tri(p[0], p[1], p[2], c[0], c[1], c[2], Vector3.UP)
			b.tri(p[1], p[3], p[2], c[1], c[3], c[2], Vector3.UP)


func _top_color(p: Vector3, f: float, bare: bool) -> Color:
	var n1: float = IslandSetScript._fbm(p.x * 0.42 + 3.0, p.z * 0.42 + 8.0)
	var n2: float = IslandSetScript._vnoise(p.x * 0.9 + 20.0, p.z * 0.9)
	var c := MOSS.lerp(LICHEN, smoothstep(0.25, 0.7, n1))
	c = c.lerp(HEATHER.lerp(MOSS, 0.35), smoothstep(0.62, 0.85, n2) * 0.6)
	c = c.lerp(SLATE_WARM, smoothstep(0.9, 1.0, f) * 0.55)
	if bare:
		c = c.lerp(SLATE_WARM, 0.55)
	return c


## Height of the highest flat top at (x, z), or -1 off the tops.
func _top_at(p: Vector2, tops: Array[PackedVector2Array]) -> float:
	var best := -1.0
	for m in tops.size():
		var spec: Array = MASSES[m]
		if float(spec[5]) > best and Geometry2D.is_point_in_polygon(p, tops[m]):
			best = tilted_y(spec, p.x, float(spec[5]), p.y)
	return best


func _build_ground_cover() -> void:
	var tops: Array[PackedVector2Array] = []
	var bases := shoreline_polygons()
	for spec: Array in MASSES:
		var rings: Array[PackedVector3Array] = mass_rings(spec)[0]
		var poly := PackedVector2Array()
		for v in rings[rings.size() - 1]:
			var c := Vector2(float(spec[0]), float(spec[1]))
			poly.append(c + (Vector2(v.x, v.z) - c) * 0.94)
		tops.append(poly)
	# Grass and heather tufts on the tops
	for i in 900:
		var p := Vector2(_rng.randf_range(-14.0, 11.5), _rng.randf_range(-19.0, -1.0))
		var y := _top_at(p, tops)
		if y < 0.85 or _is_kept_clear(p, y) or IslandSetScript._vnoise(p.x * 0.8, p.y * 0.8 + 5.0) < 0.45:
			continue
		if _covered_by_cliff(p, y, bases):
			continue
		var s := _rng.randf_range(0.6, 1.25)
		_tuft_xf.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.7, 1.1), s)), Vector3(p.x, y - 0.02, p.y)))
		var heather := IslandSetScript._vnoise(p.x * 0.5 + 9.0, p.y * 0.5) > 0.6
		_tuft_col.append(HEATHER.lerp(MOSS, _rng.randf_range(0.0, 0.3)) if heather else TURF.lerp(LICHEN, _rng.randf()).lightened(_rng.randf() * 0.08))
	# Boulders along the waterline and at the foot of the cliffs
	for m in bases.size():
		var poly := bases[m]
		for i in poly.size():
			if _rng.randf() > (0.42 if m < FIRST_SKERRY else 0.55):
				continue
			var spec: Array = MASSES[m]
			var c := Vector2(float(spec[0]), float(spec[1]))
			var p := poly[i] + (poly[i] - c).normalized() * _rng.randf_range(0.0, 0.5)
			if p.x > -8.2 and p.x < 12.6 and p.y > -4.9:
				continue
			var inside := false
			for o in bases.size():
				inside = inside or (o != m and Geometry2D.is_point_in_polygon(p, bases[o]))
			if inside:
				continue
			_boulder(Vector3(p.x, _rng.randf_range(-0.08, 0.1), p.y), _rng.randf_range(0.28, 0.72), true)
	for spec: Array in [[-8.6, 0.95, -6.1, 0.4], [-8.2, 0.95, -7.0, 0.55], [7.6, 0.95, -8.3, 0.4], [-9.6, 2.6, -8.0, 0.5], [-9.0, 2.65, -9.6, 0.6],
			[-4.4, 2.6, -10.0, 0.42], [6.0, 5.2, -11.0, 0.35], [-9.4, 2.1, -6.6, 0.4], [-12.9, 2.1, -4.6, 0.38], [0.2, 5.2, -14.2, 0.45], [-5.4, 6.3, -12.0, 0.4]]:
		_boulder(Vector3(float(spec[0]), float(spec[1]), float(spec[2])), float(spec[3]), false)
	var boulders := _multimesh("Boulders", IslandSetScript.faceted_rock_mesh(5), _rock_xf, _rock_col, _vertex_mat(0.96))
	boulders.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _boulder(pos: Vector3, s: float, wet: bool) -> void:
	var basis := Basis.from_euler(Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf() * TAU, _rng.randf_range(-0.3, 0.3)))
	_rock_xf.append(Transform3D(basis.scaled(Vector3(s * 1.1, s * 0.85, s)), pos))
	var c := SLATE.lerp(SLATE_WARM, _rng.randf())
	_rock_col.append(c.darkened(0.16) if wet else c.lightened(0.05))


## True where a higher rock stack rises over the spot.
func _covered_by_cliff(p: Vector2, y: float, bases: Array[PackedVector2Array]) -> bool:
	for m in bases.size():
		var spec: Array = MASSES[m]
		if float(spec[5]) > y + 0.9 and Geometry2D.is_point_in_polygon(p, bases[m]):
			return true
	return false


## Building footprints, stairs and paths stay free of tufts.
func _is_kept_clear(p: Vector2, y: float) -> bool:
	if p.y > -4.6 and absf(p.x) < 7.9:
		return true
	if y > 5.0 and y < 5.5:
		return Rect2(0.2, -13.9, 5.2, 2.9).has_point(p) or Rect2(2.0, -11.2, 1.6, 2.2).has_point(p)
	if y > 2.5 and y < 2.7:
		return Rect2(-7.6, -10.0, 6.4, 2.2).has_point(p) or Rect2(1.4, -8.6, 3.0, 2.0).has_point(p) or p.distance_to(Vector2(0.0, -8.5)) < 0.8
	if y < 1.0:
		return Rect2(2.0, -6.9, 5.8, 1.3).has_point(p)
	return Rect2(8.0, -9.2, 2.5, 2.2).has_point(p)


# ------------------------------------------------------------------ decks ----

func _build_deck() -> void:
	var r := DECK_RECT
	var plank_w := 0.4
	var gap := 0.035
	var rows := int(r.size.y / (plank_w + gap))
	var pitch := r.size.y / float(rows)
	for row in rows:
		var z := r.position.y + pitch * (float(row) + 0.5)
		var x := r.position.x
		var length := 1.3 if row % 2 == 0 else 2.6
		while x < r.end.x - 0.05:
			length = minf(length, r.end.x - x)
			if r.end.x - x - length < 0.5:
				length = r.end.x - x
			_plank(Vector3(x + length * 0.5, DECK_Y - 0.06 + _rng.randf_range(-0.012, 0.0), z), Vector3(length - gap, 0.12, pitch - gap))
			x += length
			length = _rng.randf_range(2.2, 3.6)
	_deck_frame(_solid, r, DECK_Y, 0.55)
	for i in 8:
		var x := lerpf(r.position.x + 0.1, r.end.x - 0.1, float(i) / 7.0)
		if x < FINGER_RECT.position.x - 0.3 or x > FINGER_RECT.end.x + 0.3:
			_piling(_props, Vector3(x, DECK_Y + 0.2, r.end.y + 0.02), 0.16)
	for side: float in [r.position.x, r.end.x]:
		for z: float in [-3.4, -1.6]:
			_piling(_props, Vector3(side, DECK_Y + 0.2, z), 0.16)
	# Cross braces between the front pilings
	for i in 4:
		var x0 := -7.4 + float(i) * 2.3
		_props.beam(Vector3(x0, 0.1, 2.5), Vector3(x0 + 2.0, 0.7, 2.5), 0.09, HarborArt.TIMBER_DARK)


## Dark slab and fascia boards under a plank floor.
func _deck_frame(b: Batch, r: Rect2, y: float, thick: float) -> void:
	var c := r.get_center()
	b.box_at(Vector3(r.size.x - 0.14, thick - 0.1, r.size.y - 0.14), Vector3(c.x, y - 0.12 - (thick - 0.1) * 0.5, c.y), HarborArt.TIMBER_DARK.darkened(0.15))
	var fascia := HarborArt.TIMBER_DARK.lightened(0.1)
	for z: float in [r.position.y, r.end.y]:
		b.box_at(Vector3(r.size.x + 0.1, 0.24, 0.09), Vector3(c.x, y - 0.17, z), fascia)
	for x: float in [r.position.x, r.end.x]:
		b.box_at(Vector3(0.09, 0.24, r.size.y + 0.1), Vector3(x, y - 0.17, c.y), fascia)


func _plank(pos: Vector3, size: Vector3) -> void:
	_plank_xf.append(Transform3D(Basis.from_scale(size), pos))
	_plank_col.append(_plank_color())


## Silver-grey sea-weathered timber, a little paler than the home pier.
func _plank_color() -> Color:
	var c := HarborArt.TIMBER.lerp(HarborArt.TIMBER_LIGHT, _rng.randf_range(0.15, 0.9))
	c = c.lerp(Color(0.56, 0.54, 0.49), _rng.randf_range(0.15, 0.55))
	return c.darkened(_rng.randf_range(0.05, 0.18))


func _piling(b: Batch, top: Vector3, r: float) -> void:
	b.post(Vector3(top.x, -1.0, top.z), r, top.y + 1.0, HarborArt.PILING, 8)
	b.post(Vector3(top.x, -0.3, top.z), r * 1.12, 0.52, Color(0.20, 0.27, 0.20), 8)


func _build_finger_pier() -> void:
	var r := FINGER_RECT
	var cols := 8
	var w := r.size.x / float(cols)
	for c in cols:
		var x := r.position.x + w * (float(c) + 0.5)
		var split := _rng.randf_range(1.6, 3.2)
		_plank(Vector3(x, FINGER_Y - 0.05, r.position.y + split * 0.5), Vector3(w - 0.04, 0.1, split - 0.03))
		_plank(Vector3(x, FINGER_Y - 0.05, r.position.y + split + (r.size.y - split) * 0.5), Vector3(w - 0.04, 0.1, r.size.y - split - 0.01))
	_deck_frame(_solid, r, FINGER_Y, 0.42)
	for z: float in [4.2, 5.8, 7.3]:
		for x: float in [r.position.x, r.end.x]:
			_piling(_props, Vector3(x, FINGER_Y + 0.14, z), 0.15)
	for x: float in [r.position.x + 0.08, r.end.x - 0.08]:
		var prev := Vector3.ZERO
		for i in 4:
			var p := Vector3(x, FINGER_Y, r.position.y + 0.35 + float(i) * 1.4)
			_props.box_at(Vector3(0.11, 0.72, 0.11), p + Vector3(0.0, 0.36, 0.0), HarborArt.TIMBER_DARK)
			if i > 0:
				_props.rope(prev, p + Vector3(0.0, 0.62, 0.0), 0.07, HarborArt.ROPE)
			prev = p + Vector3(0.0, 0.62, 0.0)


func _build_ferry_stage() -> void:
	# Boardwalk along the sea from the deck to the landing stage beside FERRY_DOCK
	var walk := Rect2(7.65, 0.15, 2.3, 1.15)
	var stage := Rect2(9.95, -1.2, 2.2, 2.5)
	_plank_floor(walk, DECK_Y - 0.02, false)
	_plank_floor(stage, DECK_Y - 0.06, true)
	_deck_frame(_props, walk, DECK_Y - 0.02, 0.3)
	_deck_frame(_solid, stage, DECK_Y - 0.06, 0.4)
	for p: Vector2 in [Vector2(9.95, -1.2), Vector2(12.15, -1.2), Vector2(9.95, 1.3), Vector2(12.15, 1.3), Vector2(8.8, 0.15), Vector2(8.8, 1.3), Vector2(11.05, 1.3)]:
		_piling(_props, Vector3(p.x, DECK_Y + 0.12, p.y), 0.13)
	# Rope rail on the rock side
	var prev := Vector3(7.75, DECK_Y + 0.62, 0.2)
	for p: Vector3 in [Vector3(7.75, DECK_Y, 0.2), Vector3(8.8, DECK_Y, 0.2), Vector3(9.98, DECK_Y, 0.1), Vector3(9.98, DECK_Y, -1.15), Vector3(12.1, DECK_Y, -1.15)]:
		_props.box_at(Vector3(0.09, 0.7, 0.09), p + Vector3(0.0, 0.33, 0.0), HarborArt.TIMBER_DARK)
		_props.rope(prev, p + Vector3(0.0, 0.6, 0.0), 0.06, HarborArt.ROPE)
		prev = p + Vector3(0.0, 0.6, 0.0)
	_bollard(Vector3(11.8, DECK_Y - 0.06, 0.95))
	# Mail sack bench and a notice board for the ferry
	var board := Transform3D(Basis(Vector3.UP, 0.25), Vector3(10.9, DECK_Y - 0.06, -0.85))
	for x: float in [-0.42, 0.42]:
		_props.box(Vector3(0.08, 1.25, 0.08), board * Transform3D(Basis.IDENTITY, Vector3(x, 0.62, 0.0)), HarborArt.TIMBER_DARK)
	_props.box(Vector3(0.86, 0.5, 0.05), board * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.95, 0.0)), HarborArt.SHED_SLATE)
	_props.box(Vector3(0.24, 0.3, 0.02), board * Transform3D(Basis.IDENTITY, Vector3(-0.22, 0.96, 0.035)), HarborArt.CREAM)
	_props.box(Vector3(0.28, 0.2, 0.02), board * Transform3D(Basis.IDENTITY, Vector3(0.16, 1.0, 0.035)), HarborArt.CREAM.darkened(0.08))
	_props.prism(1.05, 0.3, 0.16, board * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.22, 0.0)), HarborArt.SHED_RED)


func _plank_floor(r: Rect2, y: float, along_x: bool) -> void:
	var span := r.size.y if along_x else r.size.x
	var n := maxi(2, int(round(span / 0.36)))
	var w := span / float(n)
	for i in n:
		var o := w * (float(i) + 0.5)
		if along_x:
			_plank(Vector3(r.get_center().x, y - 0.05 + _rng.randf_range(-0.008, 0.008), r.position.y + o), Vector3(r.size.x + _rng.randf_range(-0.02, 0.06), 0.1, w - 0.035))
		else:
			_plank(Vector3(r.position.x + o, y - 0.05 + _rng.randf_range(-0.008, 0.008), r.get_center().y), Vector3(w - 0.035, 0.1, r.size.y + _rng.randf_range(-0.02, 0.06)))


func _bollard(pos: Vector3) -> void:
	_props.post(pos, 0.13, 0.42, HarborArt.IRON, 8)
	_props.post(pos + Vector3(0.0, 0.4, 0.0), 0.19, 0.08, HarborArt.IRON, 8)
	_props.post(pos + Vector3(0.0, 0.16, 0.0), 0.165, 0.13, HarborArt.ROPE, 8)


## Tier 2: an L-shaped jetty along the landward side of berth 1.
func _build_jetty() -> void:
	_jetty = Node3D.new()
	_jetty.name = "BerthJetty"
	add_child(_jetty)
	_plank_xf.clear()
	_plank_col.clear()
	var walk := Rect2(-7.5, 2.68, 1.2, 1.62)
	var head := Rect2(-10.0, 4.3, 3.9, 0.95)
	_plank_floor(walk, FINGER_Y + 0.04, true)
	_plank_floor(head, FINGER_Y, false)
	var planks := _multimesh("JettyPlanks", _unit_box(), _plank_xf, _plank_col, _vertex_mat(0.92), _jetty)
	planks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_props = Batch.new()
	_deck_frame(_props, walk, FINGER_Y + 0.04, 0.32)
	_deck_frame(_props, head, FINGER_Y, 0.36)
	for p: Vector2 in [Vector2(-7.5, 3.6), Vector2(-10.0, 4.3), Vector2(-10.0, 5.25), Vector2(-8.1, 4.3), Vector2(-8.1, 5.25), Vector2(-6.1, 4.3), Vector2(-6.1, 5.25)]:
		_piling(_props, Vector3(p.x, FINGER_Y + 0.16, p.y), 0.13)
	_bollard(Vector3(-9.3, FINGER_Y, 5.0))
	_bollard(Vector3(-6.7, FINGER_Y, 5.0))
	var prev := Vector3(-7.95, FINGER_Y + 0.62, 4.38)
	for x: float in [-7.95, -8.95, -9.92]:
		_props.box_at(Vector3(0.09, 0.7, 0.09), Vector3(x, FINGER_Y + 0.33, 4.38), HarborArt.TIMBER_DARK)
		_props.rope(prev, Vector3(x, FINGER_Y + 0.62, 4.38), 0.06, HarborArt.ROPE)
		prev = Vector3(x, FINGER_Y + 0.62, 4.38)
	_lobster_pot(Vector3(-9.6, FINGER_Y, 4.75), 0.2)
	var frame := _mesh_node("JettyFrame", _props.mesh(), _vertex_mat(0.92), false)
	_jetty.add_child(frame)


# ------------------------------------------------------------------ stairs ---

func _build_stairs() -> void:
	# Shelf -> terrace -> mid landing -> lighthouse rock, folding back twice
	_stair(Vector3(6.1, 0.92, -6.3), Vector3(3.3, TERRACE_Y, -6.3), 0.92)
	_landing(Rect2(2.2, -7.9, 1.1, 2.1), TERRACE_Y + 0.02, 0.9)
	_stair(Vector3(3.3, TERRACE_Y, -8.3), Vector3(5.7, 3.95, -8.3), 0.92)
	_landing(Rect2(5.7, -9.85, 1.1, 2.05), 3.95, 0.9)
	_stair(Vector3(5.7, 3.95, -9.35), Vector3(3.5, PAD_Y, -9.35), 3.0)
	_landing(Rect2(2.35, -10.7, 1.15, 1.85), PAD_Y + 0.03, 3.4)
	# Stepping stones: deck to the arch, terrace to the cabins, pad to the cottage
	for p: Vector3 in [Vector3(7.2, 0.93, -4.75), Vector3(7.35, 0.93, -5.4), Vector3(6.75, 0.93, -5.95),
			Vector3(1.6, 2.61, -7.9), Vector3(0.9, 2.61, -8.0), Vector3(0.2, 2.61, -7.9), Vector3(-0.6, 2.61, -7.85), Vector3(-1.4, 2.61, -7.75),
			Vector3(-2.2, 2.61, -7.75), Vector3(-3.2, 2.61, -7.7), Vector3(-4.2, 2.61, -7.75), Vector3(-5.2, 2.61, -7.7),
			Vector3(2.8, 5.24, -11.0), Vector3(2.4, 5.24, -11.4), Vector3(8.9, 1.52, -6.3), Vector3(8.2, 1.52, -5.7)]:
		var c := GRANITE.lerp(SLATE_WARM, _rng.randf()).darkened(_rng.randf() * 0.08)
		_props.frustum(0.36, 0.3, 0.07, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(_rng.randf_range(0.8, 1.1), 1.0, _rng.randf_range(0.7, 0.95))), p), c, 6)


## Open timber flight along x with stringers, treads and a rope rail.
func _stair(a: Vector3, b: Vector3, ground: float) -> void:
	var half := 0.44
	var steps := maxi(3, int(round((b.y - a.y) / 0.19)))
	var dir := signf(b.x - a.x)
	for s: float in [-half, half]:
		_solid.beam(a + Vector3(0.0, -0.08, s), b + Vector3(0.0, -0.08, s), 0.08, HarborArt.TIMBER_DARK, 0.2)
	for i in steps:
		var p := a.lerp(b, (float(i) + 0.5) / float(steps))
		_solid.box_at(Vector3(absf(b.x - a.x) / float(steps) + 0.05, 0.06, half * 2.0 + 0.1), p + Vector3(0.0, 0.05, 0.0), _plank_color().lightened(0.05))
	var posts := 3
	for s: float in [half + 0.02, -half - 0.02]:
		var prev := Vector3.ZERO
		for i in posts + 1:
			var p := a.lerp(b, float(i) / float(posts)) + Vector3(0.06 * dir * (1.0 if i == 0 else 0.0), 0.0, s)
			_props.box_at(Vector3(0.08, 0.8, 0.08), p + Vector3(0.0, 0.38, 0.0), HarborArt.TIMBER_DARK)
			var tip := p + Vector3(0.0, 0.7, 0.0)
			if i > 0:
				_props.rope(prev, tip, 0.06, HarborArt.ROPE, 0.045, 3)
			if i > 0 and p.y - ground > 0.5:
				_props.box_at(Vector3(0.1, p.y - ground + 0.2, 0.1), Vector3(p.x, (p.y + ground - 0.2) * 0.5, p.z), HarborArt.PILING)
			prev = tip


func _landing(r: Rect2, y: float, ground: float) -> void:
	_plank_floor(r, y, true)
	_deck_frame(_solid, r, y, 0.26)
	for x: float in [r.position.x + 0.08, r.end.x - 0.08]:
		for z: float in [r.position.y + 0.08, r.end.y - 0.08]:
			if y - ground > 0.4:
				_props.box_at(Vector3(0.12, y - ground, 0.12), Vector3(x, (y + ground) * 0.5 - 0.1, z), HarborArt.PILING)


# -------------------------------------------------------------- lighthouse ---

func _build_lighthouse() -> void:
	var o := Transform3D(Basis.IDENTITY, TOWER)
	var red := HarborArt.SHED_RED
	var cream := HarborArt.CREAM
	# Squat octagonal tower: granite footing, whitewash, one red waistband
	_solid.frustum(1.5, 1.42, 0.3, o.translated_local(Vector3(0.0, -0.1, 0.0)), GRANITE.darkened(0.1))
	_solid.frustum(1.32, 1.24, 0.85, o.translated_local(Vector3(0.0, 0.2, 0.0)), GRANITE)
	_solid.frustum(1.27, 1.27, 0.1, o.translated_local(Vector3(0.0, 1.0, 0.0)), GRANITE.lightened(0.12))
	_solid.frustum(1.2, 1.09, 0.85, o.translated_local(Vector3(0.0, 1.08, 0.0)), cream)
	_solid.frustum(1.12, 1.05, 0.6, o.translated_local(Vector3(0.0, 1.9, 0.0)), red)
	_solid.frustum(1.03, 0.98, 0.5, o.translated_local(Vector3(0.0, 2.48, 0.0)), cream)
	_solid.frustum(0.98, 1.3, 0.26, o.translated_local(Vector3(0.0, 2.96, 0.0)), GRANITE)
	_solid.frustum(1.42, 1.42, 0.1, o.translated_local(Vector3(0.0, 3.2, 0.0)), HarborArt.IRON.lightened(0.08))
	# Rough granite courses on the footing
	for i in 26:
		var a := TAU * _rng.randf()
		var facet := (floorf(a / (TAU / 8.0)) + 0.5) * TAU / 8.0 + PI / 8.0
		var out := Vector3(cos(facet), 0.0, sin(facet))
		var side := Vector3(-out.z, 0.0, out.x)
		var y := 0.32 + float(i % 3) * 0.24
		var p := out * (1.3 * cos(PI / 8.0) - y * 0.09 + 0.015) + side * _rng.randf_range(-0.32, 0.32) + Vector3(0.0, y, 0.0)
		_props.box(Vector3(0.03, 0.17, _rng.randf_range(0.2, 0.36)), o * Transform3D(Basis(out, Vector3.UP, out.cross(Vector3.UP)), p), GRANITE.lerp(SLATE, _rng.randf_range(0.1, 0.6)))
	# Gallery rail
	for i in 8:
		var a0 := TAU * (float(i) + 0.5) / 8.0
		var a1 := TAU * (float(i) + 1.5) / 8.0
		var p0 := TOWER + Vector3(cos(a0) * 1.34, 3.3, sin(a0) * 1.34)
		var p1 := TOWER + Vector3(cos(a1) * 1.34, 3.3, sin(a1) * 1.34)
		_props.box_at(Vector3(0.06, 0.46, 0.06), p0 + Vector3(0.0, 0.23, 0.0), cream)
		_props.beam(p0 + Vector3(0.0, 0.45, 0.0), p1 + Vector3(0.0, 0.45, 0.0), 0.05, cream)
		_props.beam(p0 + Vector3(0.0, 0.24, 0.0), p1 + Vector3(0.0, 0.24, 0.0), 0.03, cream)
	# Lantern room
	_solid.frustum(0.82, 0.8, 0.32, o.translated_local(Vector3(0.0, 3.28, 0.0)), red)
	for i in 8:
		var a := TAU * (float(i) + 0.5) / 8.0
		_solid.beam(TOWER + Vector3(cos(a) * 0.74, 3.55, sin(a) * 0.74), TOWER + Vector3(cos(a) * 0.74, 4.32, sin(a) * 0.74), 0.07, HarborArt.IRON)
	_solid.frustum(0.98, 0.94, 0.1, o.translated_local(Vector3(0.0, 4.28, 0.0)), red.darkened(0.15))
	_solid.frustum(0.92, 0.62, 0.26, o.translated_local(Vector3(0.0, 4.38, 0.0)), red)
	_solid.frustum(0.62, 0.16, 0.24, o.translated_local(Vector3(0.0, 4.64, 0.0)), red)
	_solid.frustum(0.16, 0.13, 0.2, o.translated_local(Vector3(0.0, 4.86, 0.0)), HarborArt.IRON)
	_props.beam(TOWER + Vector3(0.0, 5.0, 0.0), TOWER + Vector3(0.0, 5.5, 0.0), 0.04, HarborArt.IRON)
	_props.beam(TOWER + Vector3(-0.22, 5.36, 0.08), TOWER + Vector3(0.24, 5.36, -0.08), 0.045, HarborArt.IRON)
	# Door and stair windows on the two camera-side facets
	for spec: Array in [[PI * 0.25, 1.52, 0.26, 0.42], [PI * 0.25, 2.72, 0.2, 0.26], [PI * 1.25, 1.6, 0.26, 0.4], [-PI * 0.25, 1.5, 0.24, 0.4]]:
		var a: float = spec[0]
		var y: float = spec[1]
		var out := Vector3(cos(a), 0.0, sin(a))
		var facing := Basis(out.cross(Vector3.UP) * -1.0, Vector3.UP, out)
		var r := lerpf(1.2, 0.98, (y - 1.08) / 1.9) * cos(PI / 8.0)
		_window(o * Transform3D(facing, out * (r + 0.0) + Vector3(0.0, y, 0.0)), float(spec[2]), float(spec[3]), GRANITE, false)
	# Keeper's cottage built against the tower
	_house(Transform3D(Basis.IDENTITY, Vector3(1.75, PAD_Y, -12.5)), Vector3(2.5, 1.35, 1.8), cream, HarborArt.ROOF_DARK, red, false, 0.55)
	_build_lamp()


func _build_lamp() -> void:
	var glass := _glow_mat(Color(0.80, 0.62, 0.40), Color(1.0, 0.62, 0.28))
	var lens := Batch.new()
	lens.frustum(0.68, 0.68, 0.7, Transform3D(Basis.IDENTITY, TOWER + Vector3(0.0, 3.58, 0.0)), Color.WHITE)
	add_child(_mesh_node("LampGlass", lens.mesh(), glass, false))
	var light := OmniLight3D.new()
	light.name = "LampLight"
	light.light_color = HarborArt.LANTERN
	light.omni_range = 11.0
	light.omni_attenuation = 1.2
	light.light_cull_mask = 1 # tower lantern skips full-screen sea light pass (#251)
	light.position = TOWER + Vector3(0.9, 4.6, 1.6)
	add_child(light)
	if time_of_day != null:
		time_of_day.register_lantern(light, 1.9, null)
		time_of_day.register_glow_material(glass, 0.3, 1.15)
	# Two opposed beams that fade out along their length
	_beam_pivot = Node3D.new()
	_beam_pivot.name = "LampBeam"
	_beam_pivot.position = TOWER + Vector3(0.0, 3.95, 0.0)
	_beam_pivot.visible = false
	add_child(_beam_pivot)
	var b := Batch.new()
	for dir: float in [-1.0, 1.0]:
		var stops := [[0.6, 0.22, 0.28], [5.0, 0.62, 0.16], [11.0, 1.2, 0.06], [18.0, 1.9, 0.0]]
		for k in 3:
			for i in 12:
				var pts: Array[Vector3] = []
				var cols: Array[Color] = []
				for q: Array in [[k, i], [k, i + 1], [k + 1, i], [k + 1, i + 1]]:
					var stop: Array = stops[int(q[0])]
					var a := TAU * float(int(q[1])) / 12.0
					var x: float = stop[0]
					var rad: float = stop[1]
					pts.append(Vector3(x * dir, cos(a) * rad - x * 0.05, sin(a) * rad))
					cols.append(Color(1.0, 0.86, 0.58, float(stop[2])))
				var out := pts[0] * Vector3(0.0, 1.0, 1.0)
				b.tri(pts[0], pts[1], pts[2], cols[0], cols[1], cols[2], out)
				b.tri(pts[1], pts[3], pts[2], cols[1], cols[3], cols[2], out)
	_beam_pivot.add_child(_mesh_node("Beam", b.mesh(), _additive_mat(), false))
	# Soft halo around the lantern room
	var quad := QuadMesh.new()
	quad.size = Vector2(5.5, 5.5)
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.80, 0.48, 0.5))
	g.set_color(1, Color(1.0, 0.70, 0.36, 0.0))
	g.add_point(0.3, Color(1.0, 0.74, 0.40, 0.18))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var hm := _additive_mat()
	hm.albedo_texture = tex
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_halo = _mesh_node("LampHalo", quad, hm, false)
	_halo.position = TOWER + Vector3(0.0, 3.95, 0.0)
	_halo.visible = false
	add_child(_halo)


# --------------------------------------------------------------- buildings ---

func _build_cabins() -> void:
	_house(Transform3D(Basis(Vector3.UP, 0.07), Vector3(-2.7, TERRACE_Y, -8.95)), Vector3(2.3, 1.25, 1.6), TARRED, TURF, HarborArt.SHED_RED, true, -0.6)
	_house(Transform3D(Basis(Vector3.UP, -0.06), Vector3(-6.2, TERRACE_Y, -8.95)), Vector3(2.0, 1.2, 1.55), HarborArt.SHED_RED.darkened(0.12), TURF, HarborArt.CREAM, true, 0.5)
	# Oil and gear store on the east shelf
	_house(Transform3D(Basis(Vector3.UP, 0.12), Vector3(9.3, 1.5, -8.0)), Vector3(1.7, 1.15, 1.4), HarborArt.SHED_OCHRE.darkened(0.08), HarborArt.ROOF_DARK, HarborArt.SHED_SLATE, false, 2.0)
	# Firewood under the eaves of the tarred cabin
	for i in 11:
		var p := Vector3(-4.35 + float(i % 4) * 0.17 + float(i / 4) * 0.08, TERRACE_Y + 0.1 + float(i / 4) * 0.15, -8.75)
		_props.beam(p + Vector3(0.0, 0.0, -0.3), p + Vector3(0.0, 0.0, 0.3), 0.14, HarborArt.TIMBER_LIGHT.darkened(_rng.randf() * 0.2))


## Small gabled house, ridge along x, front towards +z. size = width, wall height, depth.
func _house(xf: Transform3D, size: Vector3, wall: Color, roof: Color, door: Color, turf: bool, chimney_x: float) -> void:
	var w := size.x
	var h := size.y
	var d := size.z
	var trim := HarborArt.CREAM if not turf or wall != TARRED else HarborArt.TIMBER_LIGHT
	var rise := d * 0.42
	_solid.box(Vector3(w + 0.16, 0.3, d + 0.16), xf.translated_local(Vector3(0.0, 0.05, 0.0)), GRANITE.darkened(0.12))
	_solid.box(Vector3(w, h, d), xf.translated_local(Vector3(0.0, 0.15 + h * 0.5, 0.0)), wall)
	_solid.prism(w, d, rise, xf.translated_local(Vector3(0.0, 0.15 + h, 0.0)), wall)
	# Upright boards
	var boards := int(w / 0.24)
	for i in range(1, boards):
		var x := -w * 0.5 + w * float(i) / float(boards)
		for z: float in [d * 0.5, -d * 0.5]:
			_props.box(Vector3(0.035, h - 0.04, 0.03), xf.translated_local(Vector3(x, 0.17 + h * 0.5, z)), wall.darkened(0.16))
	for x: float in [-w * 0.5, w * 0.5]:
		for z: float in [-d * 0.5, d * 0.5]:
			_solid.box(Vector3(0.12, h, 0.12), xf.translated_local(Vector3(x, 0.15 + h * 0.5, z)), trim)
	# Roof slabs with overhang
	var angle := atan2(rise, d * 0.5)
	var slope := Vector2(rise, d * 0.5).length() + 0.26
	var thick := 0.17 if turf else 0.1
	for s: float in [1.0, -1.0]:
		var tilt := Basis(Vector3.RIGHT, angle * s)
		var ridge := Vector3(0.0, 0.15 + h + rise + 0.03, 0.0)
		var mid := ridge + tilt * Vector3(0.0, 0.0, slope * 0.5 * s)
		_solid.box(Vector3(w + 0.38, 0.06, slope), xf * Transform3D(tilt, mid), HarborArt.TIMBER_DARK)
		_solid.box(Vector3(w + 0.3, thick, slope - 0.04), xf * Transform3D(tilt, mid + tilt * Vector3(0.0, thick * 0.5 + 0.02, 0.0)), roof)
		if turf:
			_solid.box(Vector3(w + 0.42, 0.13, 0.1), xf * Transform3D(tilt, ridge + tilt * Vector3(0.0, 0.1, slope * s)), HarborArt.TIMBER)
			for i in 12:
				var q := xf * (ridge + tilt * Vector3(_rng.randf_range(-w * 0.5, w * 0.5), thick, _rng.randf_range(0.12, slope - 0.12) * s))
				var sc := _rng.randf_range(0.45, 0.8)
				_tuft_xf.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * sc), q))
				_tuft_col.append(TURF.lerp(LICHEN, _rng.randf()).lightened(_rng.randf() * 0.1))
		else:
			for i in range(1, 4):
				var o := ridge + tilt * Vector3(0.0, thick + 0.02, slope * float(i) / 4.0 * s)
				_props.box(Vector3(w + 0.31, 0.03, 0.05), xf * Transform3D(tilt, o), roof.lightened(0.1))
		for x: float in [-w * 0.5 - 0.17, w * 0.5 + 0.17]:
			_solid.box(Vector3(0.06, 0.14, slope), xf * Transform3D(tilt, mid + Vector3(x, 0.0, 0.0)), trim)
	_solid.box(Vector3(w + 0.34, 0.1, 0.16), xf.translated_local(Vector3(0.0, 0.15 + h + rise + thick + 0.05, 0.0)), roof.darkened(0.12) if not turf else MOSS)
	# Door with frame and step, windows either side
	var door_x := -w * 0.18
	var front := d * 0.5
	_solid.box(Vector3(0.62, 1.02, 0.06), xf.translated_local(Vector3(door_x, 0.68, front + 0.02)), trim)
	_solid.box(Vector3(0.48, 0.92, 0.08), xf.translated_local(Vector3(door_x, 0.64, front + 0.035)), door)
	_props.box(Vector3(0.05, 0.05, 0.05), xf.translated_local(Vector3(door_x + 0.16, 0.62, front + 0.09)), HarborArt.IRON)
	_solid.box(Vector3(0.8, 0.14, 0.42), xf.translated_local(Vector3(door_x, 0.08, front + 0.26)), GRANITE)
	_window(xf * Transform3D(Basis.IDENTITY, Vector3(w * 0.26, 0.92, front)), 0.38, 0.4, trim, true)
	if w > 2.1:
		_window(xf * Transform3D(Basis.IDENTITY, Vector3(-w * 0.4, 0.92, front)), 0.2, 0.36, trim, false)
	_window(xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(w * 0.5, 0.95, 0.0)), 0.38, 0.4, trim, false)
	_window(xf * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-w * 0.5, 0.95, 0.0)), 0.38, 0.4, trim, false)
	_window(xf * Transform3D(Basis(Vector3.UP, PI), Vector3(0.1, 0.92, -front)), 0.38, 0.4, trim, false)
	if chimney_x < w * 0.5:
		var base := Vector3(chimney_x, 0.15 + h + rise * 0.5, -d * 0.16)
		_solid.box(Vector3(0.3, rise + 0.75, 0.3), xf.translated_local(base + Vector3(0.0, rise * 0.4, 0.0)), GRANITE.darkened(0.05))
		_solid.box(Vector3(0.38, 0.08, 0.38), xf.translated_local(base + Vector3(0.0, rise * 0.9 + 0.38, 0.0)), SLATE.darkened(0.2))
		_smoke_bases.append(xf * (base + Vector3(0.0, rise * 0.9 + 0.5, 0.0)))


## Framed window on a wall; xf sits on the wall with +z outwards.
func _window(xf: Transform3D, w: float, h: float, trim: Color, shutters: bool) -> void:
	_props.box(Vector3(w + 0.13, h + 0.13, 0.05), xf, trim)
	_props.box(Vector3(w + 0.2, 0.05, 0.12), xf.translated_local(Vector3(0.0, -h * 0.5 - 0.07, 0.03)), trim)
	_glass.box(Vector3(w, h, 0.03), xf.translated_local(Vector3(0.0, 0.0, 0.025)), Color.WHITE)
	_props.box(Vector3(0.03, h, 0.03), xf.translated_local(Vector3(0.0, 0.0, 0.035)), trim)
	_props.box(Vector3(w, 0.03, 0.03), xf.translated_local(Vector3(0.0, 0.0, 0.035)), trim)
	if shutters:
		for s: float in [-1.0, 1.0]:
			_props.box(Vector3(0.13, h + 0.08, 0.04), xf.translated_local(Vector3(s * (w * 0.5 + 0.14), 0.0, 0.02)), HarborArt.SHED_SLATE)


# ------------------------------------------------------------- set pieces ----

## Hand-cranked derrick that lifts stores from the shelf to the terrace.
func _build_derrick() -> void:
	var foot := Vector3(0.1, TERRACE_Y, -8.6)
	var head := foot + Vector3(0.0, 2.3, 0.0)
	var tip := foot + Vector3(1.15, 2.15, 2.05)
	_solid.post(foot - Vector3(0.0, 0.05, 0.0), 0.34, 0.22, GRANITE, 8)
	_solid.post(foot, 0.11, 2.4, HarborArt.TIMBER_DARK, 8)
	_solid.beam(foot + Vector3(0.0, 0.65, 0.0), tip, 0.13, HarborArt.TIMBER)
	_solid.post(head - Vector3(0.0, 0.05, 0.0), 0.15, 0.1, HarborArt.IRON, 8)
	_props.beam(head, tip, 0.035, HarborArt.ROPE)
	for back: Vector3 in [Vector3(-1.1, 0.0, -0.5), Vector3(0.7, 0.0, -0.9)]:
		_solid.beam(head - Vector3(0.0, 0.15, 0.0), foot + back, 0.08, HarborArt.TIMBER_DARK)
	# Rusty winch drum with crank
	var rust := Color(0.50, 0.30, 0.21)
	var drum := Transform3D(Basis(Vector3.FORWARD, PI * 0.5), foot + Vector3(-0.32, 0.6, 0.3))
	_props.frustum(0.15, 0.15, 0.6, drum, rust, 8)
	_props.frustum(0.24, 0.24, 0.05, drum, rust.darkened(0.2), 8)
	_props.frustum(0.24, 0.24, 0.05, drum.translated_local(Vector3(0.0, 0.56, 0.0)), rust.darkened(0.2), 8)
	for x: float in [-0.3, 0.26]:
		_props.box_at(Vector3(0.07, 0.62, 0.12), foot + Vector3(x, 0.3, 0.3), HarborArt.IRON)
	_props.beam(foot + Vector3(0.3, 0.6, 0.3), foot + Vector3(0.46, 0.6, 0.3), 0.05, HarborArt.IRON)
	_props.beam(foot + Vector3(0.46, 0.6, 0.3), foot + Vector3(0.46, 0.86, 0.38), 0.05, HarborArt.IRON)
	# Load: a slung crate
	var hook := tip - Vector3(0.0, 0.55, 0.0)
	_props.beam(tip, hook, 0.03, HarborArt.ROPE)
	_props.box_at(Vector3(0.1, 0.14, 0.1), hook, HarborArt.IRON)
	var crate := Transform3D(Basis(Vector3.UP, 0.4), hook - Vector3(0.0, 0.72, 0.0))
	for sx: float in [-0.26, 0.26]:
		for sz: float in [-0.26, 0.26]:
			_props.beam(hook, crate * Vector3(sx, 0.25, sz), 0.025, HarborArt.ROPE)
	_crate(_solid, crate, 0.52)


## Slatted crate centred on xf.
func _crate(b: Batch, xf: Transform3D, s: float) -> void:
	b.box(Vector3(s, s * 0.9, s) * 0.92, xf, HarborArt.TIMBER.darkened(0.12))
	for y: float in [-0.3, 0.0, 0.3]:
		b.box(Vector3(s, s * 0.24, s), xf.translated_local(Vector3(0.0, y * s, 0.0)), HarborArt.TIMBER_LIGHT.darkened(0.06 + absf(y) * 0.2))
	for sx: float in [-0.5, 0.5]:
		for sz: float in [-0.5, 0.5]:
			b.box(Vector3(0.07, s * 0.96, 0.07), xf.translated_local(Vector3(sx * s, 0.0, sz * s)), HarborArt.TIMBER)


func _build_signal_mast() -> void:
	var o := MAST_POS
	_solid.post(o - Vector3(0.0, 0.1, 0.0), 0.36, 0.34, GRANITE, 7)
	_solid.post(o, 0.075, 4.6, HarborArt.CREAM, 8)
	_props.post(o + Vector3(0.0, 4.6, 0.0), 0.11, 0.1, HarborArt.SHED_RED, 8)
	var yard := Vector3(0.95, 0.0, -0.95)
	_solid.beam(o + yard + Vector3(0.0, 3.5, 0.0), o - yard + Vector3(0.0, 3.5, 0.0), 0.08, HarborArt.CREAM)
	for p: Vector3 in [Vector3(1.4, 0.0, 0.7), Vector3(-1.1, 0.0, 1.1), Vector3(0.3, 0.0, -1.4)]:
		_props.beam(o + Vector3(0.0, 3.4, 0.0), o + p, 0.025, HarborArt.ROPE)
		_props.box_at(Vector3(0.1, 0.24, 0.1), o + p + Vector3(0.0, 0.06, 0.0), HarborArt.TIMBER_DARK)
	# Storm cone and ball hanging from the yard
	_props.beam(o + yard + Vector3(0.0, 3.5, 0.0), o + yard + Vector3(0.0, 2.2, 0.0), 0.02, HarborArt.ROPE)
	_props.frustum(0.24, 0.02, 0.42, Transform3D(Basis.IDENTITY, o + yard + Vector3(0.0, 2.75, 0.0)), HarborArt.IRON, 8)
	_props.beam(o - yard + Vector3(0.0, 3.5, 0.0), o - yard + Vector3(0.0, 2.6, 0.0), 0.02, HarborArt.ROPE)
	_props.frustum(0.1, 0.2, 0.15, Transform3D(Basis.IDENTITY, o - yard + Vector3(0.0, 2.6, 0.0)), HarborArt.IRON, 8)
	_props.frustum(0.2, 0.1, 0.15, Transform3D(Basis.IDENTITY, o - yard + Vector3(0.0, 2.75, 0.0)), HarborArt.IRON, 8)
	# Pennants, one mesh per colour
	_flags = Node3D.new()
	_flags.name = "SignalFlags"
	_flags.position = o
	add_child(_flags)
	var shader := load("res://shaders/wind_sway.gdshader") as Shader
	var hoist := [[HarborArt.SHED_RED, [[4.4, 1.5, 0.34], [2.62, 0.72, 0.36]]], [HarborArt.CREAM, [[3.12, 0.72, 0.36]]], [HarborArt.SHED_OCHRE, [[2.12, 0.72, 0.36]]]]
	for entry: Array in hoist:
		var color: Color = entry[0]
		var b := Batch.new()
		for f: Array in entry[1]:
			_pennant(b, float(f[0]), float(f[1]), float(f[2]), color)
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("albedo_color", color)
		m.set_shader_parameter("anchor_x", 0.08)
		_flag_mats.append(m)
		_flags.add_child(_mesh_node("Pennants", b.mesh(), m, false))


## Tapering flag from the mast (x = 0.08) with enough segments to ripple.
func _pennant(b: Batch, y: float, length: float, height: float, color: Color) -> void:
	var seg := 7
	for i in seg:
		var t0 := float(i) / float(seg)
		var t1 := float(i + 1) / float(seg)
		var h0 := height * 0.5 * (1.0 - t0 * 0.85)
		var h1 := height * 0.5 * (1.0 - t1 * 0.85)
		var x0 := 0.08 + length * t0
		var x1 := 0.08 + length * t1
		b.tri(Vector3(x0, y - h0, 0.0), Vector3(x0, y + h0, 0.0), Vector3(x1, y + h1, 0.0), color, color, color, Vector3.BACK)
		b.tri(Vector3(x0, y - h0, 0.0), Vector3(x1, y + h1, 0.0), Vector3(x1, y - h1, 0.0), color, color, color, Vector3.BACK)


func _build_fish_rack(o: Vector3) -> void:
	var xf := Transform3D(Basis(Vector3.UP, 0.5), o)
	var wood := HarborArt.TIMBER.darkened(0.05)
	for x: float in [-1.25, 0.0, 1.25]:
		_solid.beam(xf * Vector3(x, -0.1, -0.6), xf * Vector3(x, 1.75, 0.08), 0.08, wood)
		_solid.beam(xf * Vector3(x, -0.1, 0.6), xf * Vector3(x, 1.75, -0.08), 0.08, wood)
	var poles := [Vector2(1.62, 0.0), Vector2(1.05, 0.29), Vector2(1.05, -0.29)]
	for p: Vector2 in poles:
		_solid.beam(xf * Vector3(-1.5, p.x, p.y), xf * Vector3(1.5, p.x, p.y), 0.06, wood.lightened(0.1))
		for i in 11:
			var x := -1.2 + float(i) * 0.24 + _rng.randf_range(-0.03, 0.03)
			if absf(x) < 0.08:
				continue
			_hanging_fish(xf * Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.5, 0.5)), Vector3(x, p.x - 0.04, p.y)))


func _hanging_fish(xf: Transform3D) -> void:
	var c := Color(0.72, 0.70, 0.62).lerp(Color(0.60, 0.63, 0.62), _rng.randf())
	var s := _rng.randf_range(0.85, 1.1)
	var flat := xf * Transform3D(Basis.from_scale(Vector3(0.45, 1.0, 1.0) * s), Vector3(0.0, -0.5 * s, 0.0))
	_props.frustum(0.03, 0.1, 0.17, flat, c.darkened(0.1), 5, false)
	_props.frustum(0.1, 0.02, 0.24, flat.translated_local(Vector3(0.0, 0.17, 0.0)), c, 5, false)
	_props.frustum(0.02, 0.09, 0.1, flat.translated_local(Vector3(0.0, 0.4, 0.0)), c.darkened(0.12), 5, false)


## Two bleached whale jaw bones over the foot of the stair.
func _build_whale_arch(o: Vector3) -> void:
	for s: float in [-1.0, 1.0]:
		var prev := o + Vector3(0.0, -0.1, 0.78 * s)
		for i in range(1, 8):
			var t := float(i) / 7.0
			var p := o + Vector3(0.0, 2.75 * sin(t * PI * 0.5), s * (0.78 + 0.3 * sin(t * PI) - 0.76 * t * t))
			var c := BONE.lerp(Color(0.74, 0.70, 0.59), 0.5 * (1.0 - t))
			_solid.beam(prev, p + (p - prev) * 0.08, lerpf(0.25, 0.12, t), c, lerpf(0.3, 0.14, t))
			prev = p
		_props.post(o + Vector3(0.0, -0.08, 0.78 * s), 0.3, 0.2, SLATE, 6)


## Old stock anchor leaning on a boulder with a run of chain.
func _build_anchor(o: Vector3) -> void:
	var iron := Color(0.27, 0.25, 0.25)
	var xf := Transform3D(Basis(Vector3.UP, 0.15) * Basis(Vector3.RIGHT, -0.5), o + Vector3(0.0, 0.12, 0.0))
	_solid.beam(xf * Vector3(0.0, 0.0, 0.0), xf * Vector3(0.0, 1.5, 0.0), 0.12, iron)
	_solid.beam(xf * Vector3(-0.42, 1.28, -0.42), xf * Vector3(0.42, 1.28, 0.42), 0.075, HarborArt.TIMBER_DARK)
	var prev := xf * Vector3(-0.68, 0.42, 0.0)
	for i in range(1, 9):
		var a := PI * float(i) / 8.0
		var p := xf * Vector3(-cos(a) * 0.68, 0.42 - sin(a) * 0.42, 0.0)
		_solid.beam(prev, p, 0.12, iron)
		prev = p
	for s: float in [-1.0, 1.0]:
		_solid.box(Vector3(0.22, 0.24, 0.24), xf * Transform3D(Basis(Vector3.BACK, 0.6 * s), Vector3(0.62 * s, 0.44, 0.0)), iron.lightened(0.05))
	_boulder(o + Vector3(-0.35, 0.12, -0.55), 0.5, false)
	for i in 9:
		var p := o + Vector3(0.35 + float(i) * 0.11, 0.06, 0.3 + sin(float(i) * 0.5) * 0.2)
		_props.box(Vector3(0.14, 0.05, 0.09), Transform3D(Basis(Vector3.UP, float(i) * 0.7), p), iron.lightened(0.08))


func _build_deck_props() -> void:
	_bollard(Vector3(-4.7, DECK_Y, 2.35))
	_bollard(Vector3(-1.7, DECK_Y, 2.35))
	# Rope fenders on the berth side
	for x: float in [-4.1, -3.2, -2.3]:
		_props.beam(Vector3(x, DECK_Y, 2.62), Vector3(x, 0.66, 2.7), 0.03, HarborArt.ROPE)
		_props.post(Vector3(x, 0.3, 2.74), 0.1, 0.4, HarborArt.ROPE.darkened(0.2), 7)
	# Lobster pots in the lane between the plots and at the deck ends
	for p: Vector3 in [Vector3(2.45, DECK_Y, -3.85), Vector3(2.45, DECK_Y + 0.36, -3.85), Vector3(2.45, DECK_Y, -3.2), Vector3(7.15, DECK_Y, -2.6), Vector3(7.15, DECK_Y, -1.95), Vector3(7.15, DECK_Y + 0.36, -2.3), Vector3(5.35, FINGER_Y, 3.2), Vector3(11.5, DECK_Y - 0.06, -0.6)]:
		_lobster_pot(p, PI * 0.5 + _rng.randf_range(-0.15, 0.15))
	_crate(_props, Transform3D(Basis(Vector3.UP, 0.2), Vector3(-7.2, DECK_Y + 0.25, 2.2)), 0.5)
	_crate(_props, Transform3D(Basis(Vector3.UP, 0.15), Vector3(7.2, DECK_Y + 0.25, -3.6)), 0.52)
	_crate(_props, Transform3D(Basis(Vector3.UP, -0.2), Vector3(10.4, DECK_Y + 0.17, -0.8)), 0.46)
	# Barrels by the derrick and the stores
	for p: Vector3 in [Vector3(-0.9, TERRACE_Y, -8.9), Vector3(-0.55, TERRACE_Y, -9.25), Vector3(10.6, 1.5, -7.1), Vector3(1.0, 0.92, -6.2), Vector3(4.9, PAD_Y, -11.1)]:
		_barrel(p)
	_crate(_props, Transform3D(Basis(Vector3.UP, 0.5), Vector3(0.35, 1.17, -5.7)), 0.5)
	_crate(_props, Transform3D(Basis(Vector3.UP, -0.2), Vector3(-0.35, 1.17, -5.9)), 0.5)
	for spec: Array in [[Vector3(8.4, 3.13, -11.2), 0.6], [Vector3(9.3, 3.13, -11.9), 2.4], [Vector3(-7.9, TERRACE_Y, -9.9), 1.0], [Vector3(0.6, 2.13, -17.6), 4.0], [Vector3(-2.0, 2.13, -17.4), 5.2]]:
		_sheep(Transform3D(Basis(Vector3.UP, float(spec[1])), spec[0] as Vector3))
	# Coiled ropes
	for p: Vector3 in [Vector3(-5.6, DECK_Y, 2.3), Vector3(3.05, FINGER_Y, 3.1), Vector3(11.75, DECK_Y - 0.06, 0.35)]:
		for k in 3:
			var r := 0.27 - float(k) * 0.03
			for i in 10:
				var a0 := TAU * float(i) / 10.0
				var a1 := TAU * float(i + 1) / 10.0
				var y := 0.035 + float(k) * 0.055
				_props.beam(p + Vector3(cos(a0) * r, y, sin(a0) * r), p + Vector3(cos(a1) * r, y, sin(a1) * r), 0.07, HarborArt.ROPE.darkened(float(k) * 0.05))
	# Life ring on the finger pier rail
	for i in 12:
		var a0 := TAU * float(i) / 12.0
		var a1 := TAU * float(i + 1) / 12.0
		var c := HarborArt.CREAM if i % 3 == 0 else HarborArt.SHED_RED
		var hub := Vector3(2.58, FINGER_Y + 0.42, 5.4)
		_props.beam(hub + Vector3(0.0, sin(a0), cos(a0)) * 0.24, hub + Vector3(0.0, sin(a1), cos(a1)) * 0.24, 0.1, c)
	# Upturned dinghy hauled out on the west rocks
	var hull := Transform3D(Basis(Vector3.UP, 0.5), Vector3(-10.5, 0.72, -0.9))
	for i in 6:
		var t0 := float(i) / 6.0 * 2.0 - 1.0
		var t1 := float(i + 1) / 6.0 * 2.0 - 1.0
		var c := HarborArt.SHED_SLATE.lightened(0.05)
		for s: float in [-1.0, 1.0]:
			var w0 := 0.5 * sqrt(maxf(0.0, 1.0 - t0 * t0 * t0 * t0)) * s
			var w1 := 0.5 * sqrt(maxf(0.0, 1.0 - t1 * t1 * t1 * t1)) * s
			var k0 := hull * Vector3(t0 * 1.15, 0.52 - 0.12 * t0 * t0, 0.0)
			var k1 := hull * Vector3(t1 * 1.15, 0.52 - 0.12 * t1 * t1, 0.0)
			var m0 := hull * Vector3(t0 * 1.15, 0.36 - 0.1 * t0 * t0, w0 * 0.75)
			var m1 := hull * Vector3(t1 * 1.15, 0.36 - 0.1 * t1 * t1, w1 * 0.75)
			var g0 := hull * Vector3(t0 * 1.15, 0.0, w0)
			var g1 := hull * Vector3(t1 * 1.15, 0.0, w1)
			var out := hull.basis * Vector3(0.0, 0.6, s)
			_solid.tri(k0, k1, m0, c, c, c, out)
			_solid.tri(k1, m1, m0, c, c, c, out)
			_solid.tri(m0, m1, g0, HarborArt.CREAM, HarborArt.CREAM, HarborArt.CREAM, out)
			_solid.tri(m1, g1, g0, HarborArt.CREAM, HarborArt.CREAM, HarborArt.CREAM, out)
		_solid.beam(hull * Vector3(t0 * 1.15, 0.54 - 0.12 * t0 * t0, 0.0), hull * Vector3(t1 * 1.15, 0.54 - 0.12 * t1 * t1, 0.0), 0.06, HarborArt.TIMBER_DARK)


## One of the keeper's half-wild sheep, nose towards +x.
func _sheep(xf: Transform3D) -> void:
	var wool := HarborArt.CREAM.darkened(_rng.randf() * 0.1)
	var face := Color(0.27, 0.23, 0.22)
	var lying := Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(-0.3, 0.36, 0.0))
	_props.frustum(0.12, 0.23, 0.16, xf * lying, wool, 8)
	_props.frustum(0.23, 0.24, 0.24, xf * lying.translated_local(Vector3(0.0, 0.16, 0.0)), wool, 8)
	_props.frustum(0.24, 0.12, 0.16, xf * lying.translated_local(Vector3(0.0, 0.4, 0.0)), wool, 8)
	_props.box(Vector3(0.2, 0.14, 0.13), xf * Transform3D(Basis(Vector3.BACK, -0.5), Vector3(0.36, 0.46, 0.0)), face)
	_props.box(Vector3(0.05, 0.03, 0.3), xf.translated_local(Vector3(0.3, 0.52, 0.0)), face)
	for x: float in [-0.16, 0.16]:
		for z: float in [-0.11, 0.11]:
			_props.box(Vector3(0.05, 0.22, 0.05), xf.translated_local(Vector3(x, 0.1, z)), face)


func _barrel(p: Vector3) -> void:
	var c := HarborArt.TIMBER.lerp(HarborArt.TIMBER_LIGHT, _rng.randf() * 0.5)
	_props.frustum(0.18, 0.225, 0.26, Transform3D(Basis.IDENTITY, p), c, 9)
	_props.frustum(0.225, 0.18, 0.26, Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.26, 0.0)), c, 9)
	for y: float in [0.1, 0.36]:
		_props.frustum(0.215, 0.225, 0.05, Transform3D(Basis.IDENTITY, p + Vector3(0.0, y, 0.0)), HarborArt.IRON, 9)


func _lobster_pot(p: Vector3, yaw: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), p)
	var wood := HarborArt.TIMBER_LIGHT.darkened(_rng.randf() * 0.12)
	_props.box(Vector3(0.7, 0.05, 0.44), xf.translated_local(Vector3(0.0, 0.03, 0.0)), wood.darkened(0.1))
	var net := Color(0.25, 0.36, 0.34)
	for k in 6:
		var a0 := PI * float(k) / 6.0
		var a1 := PI * float(k + 1) / 6.0
		var p0 := Vector3(0.0, 0.05 + sin(a0) * 0.29, cos(a0) * 0.2)
		var p1 := Vector3(0.0, 0.05 + sin(a1) * 0.29, cos(a1) * 0.2)
		var out := xf.basis * (p0 + p1)
		var e := Vector3(0.31, 0.0, 0.0)
		_props.tri(xf * (p0 - e), xf * (p0 + e), xf * (p1 - e), net, net, net, out)
		_props.tri(xf * (p0 + e), xf * (p1 + e), xf * (p1 - e), net, net, net, out)
		for s: float in [-1.0, 1.0]:
			_props.tri(xf * (p0 + e * s), xf * (p1 + e * s), xf * (e * s + Vector3(0.0, 0.05, 0.0)), net.darkened(0.25), net.darkened(0.25), net.darkened(0.25), xf.basis.x * s)
		for x: float in [-0.31, 0.0, 0.31]:
			_props.beam(xf * (p0 * 1.03 + Vector3(x, 0.0, 0.0)), xf * (p1 * 1.03 + Vector3(x, 0.0, 0.0)), 0.04, wood)
		if k > 0:
			_props.beam(xf * (p0 * 1.05 - e * 1.1), xf * (p0 * 1.05 + e * 1.1), 0.028, wood)


# ---------------------------------------------------------------- lanterns ---

func _build_lanterns() -> void:
	var glow := _glow_mat(Color(0.66, 0.48, 0.30), Color(1.0, 0.56, 0.22))
	if time_of_day != null:
		time_of_day.register_glow_material(glow, 0.25, 0.95)
	# With a real light: deck corner, pier head, ferry stage. The rest only glow.
	var lit := [Vector3(-7.25, DECK_Y, 1.35), Vector3(5.55, FINGER_Y, 7.15), Vector3(11.95, DECK_Y - 0.06, -0.2)]
	var unlit := [Vector3(7.35, DECK_Y, 2.35), Vector3(2.35, TERRACE_Y, -5.95), Vector3(6.65, 3.95, -9.65), Vector3(2.2, PAD_Y, -10.4), Vector3(-4.4, TERRACE_Y, -7.75)]
	for p: Vector3 in lit:
		_lantern_post(p, 2.1, atan2(-p.x * 0.2, 1.0))
		var light := OmniLight3D.new()
		light.name = "LanternLight"
		light.light_color = HarborArt.LANTERN
		light.omni_range = 6.0
		light.omni_attenuation = 1.3
		light.light_cull_mask = 1 # stone lanterns skip full-screen sea light pass (#251)
		light.position = p + Vector3(0.0, 1.9, 0.3)
		add_child(light)
		if time_of_day != null:
			time_of_day.register_lantern(light, 1.7, null)
	for p: Vector3 in unlit:
		_lantern_post(p, 1.35, 0.6)
	add_child(_mesh_node("WindowGlow", _glass.mesh(), glow, false))


func _lantern_post(p: Vector3, h: float, yaw: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), p)
	_props.box(Vector3(0.12, h, 0.12), xf.translated_local(Vector3(0.0, h * 0.5, 0.0)), HarborArt.TIMBER_DARK)
	_props.box(Vector3(0.06, 0.06, 0.42), xf.translated_local(Vector3(0.0, h - 0.06, 0.18)), HarborArt.TIMBER_DARK)
	_props.beam(xf * Vector3(0.0, h - 0.34, 0.03), xf * Vector3(0.0, h - 0.08, 0.26), 0.045, HarborArt.TIMBER_DARK)
	var lamp := xf.translated_local(Vector3(0.0, h - 0.34, 0.33))
	_glass.box(Vector3(0.17, 0.22, 0.17), lamp, Color.WHITE)
	_props.box(Vector3(0.22, 0.04, 0.22), lamp.translated_local(Vector3(0.0, -0.13, 0.0)), HarborArt.IRON)
	_props.frustum(0.18, 0.05, 0.12, lamp.translated_local(Vector3(0.0, 0.11, 0.0)), HarborArt.IRON, 4)
	for sx: float in [-0.09, 0.09]:
		for sz: float in [-0.09, 0.09]:
			_props.box(Vector3(0.025, 0.24, 0.025), lamp.translated_local(Vector3(sx, 0.0, sz)), HarborArt.IRON)


# -------------------------------------------------------------- moving life --

func _build_buoy() -> void:
	_buoy = Node3D.new()
	_buoy.name = "BellBuoy"
	_buoy.position = BUOY_POS
	add_child(_buoy)
	var b := Batch.new()
	var o := Transform3D.IDENTITY
	b.frustum(0.5, 0.72, 0.4, o.translated_local(Vector3(0.0, -0.3, 0.0)), HarborArt.SHED_RED.darkened(0.2), 10)
	b.frustum(0.72, 0.66, 0.24, o.translated_local(Vector3(0.0, 0.1, 0.0)), HarborArt.SHED_RED, 10)
	b.frustum(0.62, 0.5, 0.07, o.translated_local(Vector3(0.0, 0.34, 0.0)), HarborArt.CREAM, 10)
	for i in 4:
		var a := TAU * float(i) / 4.0
		var a2 := TAU * float(i + 1) / 4.0
		var foot := Vector3(cos(a) * 0.44, 0.38, sin(a) * 0.44)
		var foot2 := Vector3(cos(a2) * 0.44, 0.38, sin(a2) * 0.44)
		var tip := Vector3(cos(a) * 0.16, 1.6, sin(a) * 0.16)
		var tip2 := Vector3(cos(a2) * 0.16, 1.6, sin(a2) * 0.16)
		b.beam(foot, tip, 0.06, HarborArt.SHED_RED)
		b.beam(foot.lerp(tip, 0.55), foot2.lerp(tip2, 0.55), 0.045, HarborArt.SHED_RED)
	b.frustum(0.2, 0.09, 0.26, o.translated_local(Vector3(0.0, 0.72, 0.0)), Color(0.72, 0.55, 0.28), 8)
	b.frustum(0.24, 0.22, 0.07, o.translated_local(Vector3(0.0, 1.58, 0.0)), HarborArt.IRON, 8)
	b.frustum(0.14, 0.02, 0.14, o.translated_local(Vector3(0.0, 1.87, 0.0)), HarborArt.IRON, 8)
	_buoy.add_child(_mesh_node("BuoyMesh", b.mesh(), _vertex_mat(0.85), false))
	var lamp := Batch.new()
	lamp.frustum(0.12, 0.12, 0.24, o.translated_local(Vector3(0.0, 1.64, 0.0)), Color.WHITE)
	var glow := _glow_mat(Color(0.75, 0.36, 0.26), Color(1.0, 0.30, 0.16))
	if time_of_day != null:
		time_of_day.register_glow_material(glow, 0.15, 1.1)
	_buoy.add_child(_mesh_node("BuoyLamp", lamp.mesh(), glow, false))


## Seabirds and two brown kestrels, drawn as two MultiMeshes (bodies, wings).
func _build_birds() -> void:
	var body := Batch.new()
	body.frustum(0.09, 0.02, 0.26, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 0.0, -0.05)), Color.WHITE, 6)
	body.frustum(0.09, 0.05, 0.24, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, -0.05)), Color.WHITE, 6)
	body.box_at(Vector3(0.16, 0.02, 0.16), Vector3(0.0, 0.0, 0.26), Color(0.88, 0.88, 0.88))
	body.box_at(Vector3(0.04, 0.04, 0.12), Vector3(0.0, 0.0, -0.34), Color(0.95, 0.70, 0.30))
	var wing := Batch.new()
	for y: float in [0.012, -0.012]:
		var up := Vector3(0.0, signf(y), 0.0)
		var white := Color.WHITE
		var tip := Color(0.55, 0.57, 0.6)
		wing.tri(Vector3(0.0, y, -0.13), Vector3(0.0, y, 0.13), Vector3(0.34, y, -0.17), white, white, white, up)
		wing.tri(Vector3(0.0, y, 0.13), Vector3(0.34, y, 0.06), Vector3(0.34, y, -0.17), white, white, white, up)
		wing.tri(Vector3(0.34, y, -0.17), Vector3(0.34, y, 0.06), Vector3(0.74, y, 0.1), white, white, tip, up)
	var xf: Array[Transform3D] = []
	var col: Array[Color] = []
	for i in BIRDS * 2:
		xf.append(Transform3D.IDENTITY)
		col.append(Color(0.56, 0.37, 0.25) if i % BIRDS >= BIRDS - 2 else Color(0.95, 0.95, 0.93))
	var bodies := _multimesh("BirdBodies", body.mesh(), xf.slice(0, BIRDS), col.slice(0, BIRDS), _vertex_mat(0.85))
	var wings := _multimesh("BirdWings", wing.mesh(), xf, col, _vertex_mat(0.85))
	(wings.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	for node: MultiMeshInstance3D in [bodies, wings]:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-18.0, 3.0, -24.0), Vector3(34.0, 14.0, 34.0))
	_bird_bodies = bodies.multimesh
	_bird_wings = wings.multimesh
	for i in BIRDS:
		var hawk := i >= BIRDS - 2
		_birds.append({
			"center": Vector3(-6.0, 9.6, -11.5) if hawk else Vector3(_rng.randf_range(-6.0, 2.0), _rng.randf_range(6.2, 8.8), _rng.randf_range(-10.0, -5.0)),
			"radius": _rng.randf_range(2.6, 3.6) if hawk else _rng.randf_range(4.5, 8.0),
			"speed": (0.42 if hawk else _rng.randf_range(0.24, 0.36)) * (1.0 if i % 2 == 0 else -1.0),
			"phase": TAU * float(i) / float(BIRDS) + _rng.randf_range(0.0, 0.5),
			"scale": 1.0 if hawk else 0.95,
		})
	# Birds resting on the ledges
	for i in mini(16, _ledges.size()):
		var spot := _ledges[_rng.randi_range(0, _ledges.size() - 1)]
		var o := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), spot)
		_props.box(Vector3(0.12, 0.12, 0.24), o.translated_local(Vector3(0.0, 0.1, 0.0)), Color(0.93, 0.93, 0.90))
		_props.box(Vector3(0.08, 0.1, 0.09), o.translated_local(Vector3(0.0, 0.2, -0.1)), Color(0.93, 0.93, 0.90))
		_props.box(Vector3(0.13, 0.05, 0.2), o.translated_local(Vector3(0.0, 0.14, 0.06)), Color(0.58, 0.61, 0.64))
	_update_birds()


func _update_birds() -> void:
	for i in _birds.size():
		var b: Dictionary = _birds[i]
		var speed: float = b["speed"]
		var phase: float = b["phase"]
		var radius: float = b["radius"]
		var center: Vector3 = b["center"]
		var size: float = b["scale"]
		var a := _time * speed + phase
		var pos := center + Vector3(cos(a) * radius, sin(a * 2.0 + phase) * 0.45, sin(a) * radius)
		var forward := Vector3(-sin(a), 0.0, cos(a)) * signf(speed)
		var basis := Basis.looking_at(forward, Vector3.UP) * Basis(Vector3.BACK, -0.3 * signf(speed))
		var root := Transform3D(basis.scaled(Vector3.ONE * size), pos)
		_bird_bodies.set_instance_transform(i, root)
		var glide := 0.5 + 0.5 * sin(_time * 0.5 + phase * 2.0)
		var flap := 0.14 + sin(_time * 8.0 + phase * 3.0) * 0.5 * (1.0 - smoothstep(0.25, 0.7, glide))
		_bird_wings.set_instance_transform(i, root * Transform3D(Basis(Vector3.BACK, flap), Vector3(0.05, 0.02, -0.02)))
		_bird_wings.set_instance_transform(i + BIRDS, root * Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.BACK, flap) * Basis.from_scale(Vector3(1.0, 1.0, -1.0)), Vector3(-0.05, 0.02, -0.02)))


func _build_smoke() -> void:
	var settings := get_node_or_null("/root/Settings")
	if settings != null and settings.has_method("is_low_effects") and bool(settings.call("is_low_effects")):
		return
	var sphere := SphereMesh.new()
	sphere.radius = 0.2
	sphere.height = 0.4
	sphere.radial_segments = 8
	sphere.rings = 5
	var xf: Array[Transform3D] = []
	for i in _smoke_bases.size() * PUFFS:
		xf.append(Transform3D(Basis.from_scale(Vector3.ONE * 0.01), _smoke_bases[i / PUFFS]))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.86, 0.87, 0.88, 0.3)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 1.0
	var puffs := _multimesh("StoveSmoke", sphere, xf, [], m)
	puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puffs.custom_aabb = AABB(Vector3(-14.0, 3.0, -20.0), Vector3(26.0, 9.0, 20.0))
	_smoke = puffs.multimesh


func _update_smoke(speed: float) -> void:
	if _smoke == null:
		return
	var drift := _wind.normalized() * minf(speed, 2.0)
	for i in _smoke.instance_count:
		var t := fposmod(_time * 0.12 + float(i % PUFFS) / float(PUFFS) + float(i / PUFFS) * 0.17, 1.0)
		var pos := _smoke_bases[i / PUFFS] + Vector3(drift.x * t * 1.3 + sin(_time * 1.2 + t * 5.0) * 0.1, t * 1.5, drift.y * t * 1.3)
		_smoke.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * maxf(0.02, sin(sqrt(t) * PI) * (0.45 + t * 1.3))), pos))


# ------------------------------------------------------------ mesh helpers ---

func _commit_batches() -> void:
	add_child(_mesh_node("Structures", _solid.mesh(), _vertex_mat(0.9), true))
	add_child(_mesh_node("Dressing", _props.mesh(), _vertex_mat(0.9), false))
	var planks := _multimesh("Planks", _unit_box(), _plank_xf, _plank_col, _vertex_mat(0.92))
	planks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tufts := _multimesh("Tufts", _tuft_mesh(), _tuft_xf, _tuft_col, _vertex_mat(0.96))
	tufts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_solid = null
	_glass = null


func _tuft_mesh() -> ArrayMesh:
	var b := Batch.new()
	for i in 6:
		var a := TAU * float(i) / 6.0
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-out.z, 0.0, out.x) * 0.075
		var foot := out * 0.05
		var tip := out * (0.2 if i % 2 == 0 else 0.13) + Vector3(0.0, 0.2 if i % 2 == 0 else 0.27, 0.0)
		var low := Color(0.78, 0.78, 0.78)
		b.tri(foot - side, foot + side, tip, low, low, Color.WHITE, out + Vector3(0.0, 0.8, 0.0))
		b.tri(foot - side, foot + side, tip, low, low, Color.WHITE, -out - Vector3(0.0, 0.8, 0.0))
	return b.mesh()


func _unit_box() -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3.ONE
	return m


func _mesh_node(node_name: String, mesh: Mesh, material: Material, shadow: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _multimesh(node_name: String, mesh: Mesh, xforms: Array[Transform3D], colors: Array[Color], material: Material, parent: Node3D = self) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.material_override = material
	parent.add_child(node)
	return node


func _vertex_mat(roughness: float) -> StandardMaterial3D:
	return HarborArt.batch_material(roughness)


func _glow_mat(albedo: Color, emission: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = 0.4
	m.metallic_specular = 0.2
	m.emission_enabled = true
	m.emission = emission
	m.emission_energy_multiplier = 0.2
	return m


func _additive_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	return m

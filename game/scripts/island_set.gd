extends Node3D
## Skarra Isle terrain, shoreline shape, pines/bushes/rocks and distant islets (M11 #45).
## No class_name: HarborSet preloads this script and adds it as "IslandSet".
## Static island_sdf()/height_at() are shared by the terrain mesh, TownSet and tools/bake_shore_mask.gd,
## so the baked shore mask matches the geometry.

const SHORE_MIN := Vector2(-48.0, -48.0)
const SHORE_SIZE := Vector2(96.0, 96.0)
const SHORE_FADE := 12.0
const QUAY_Y := 1.15
const LIGHTHOUSE_XZ := Vector2(10.4, -1.6)
const CELL := 0.55
const MIN_X := -25.25
const MAX_X := 20.4
const MIN_Z := -30.25
const MAX_Z := 6.55
## Distant sea stacks / islets (center xz, radius). Kept inside +-34 so mask borders stay open water.
const ISLETS: Array = [
	[Vector2(-27.0, -14.0), 3.0],
	[Vector2(-26.0, 6.0), 2.2],
	[Vector2(27.0, -16.0), 3.2],
	[Vector2(28.0, 3.0), 2.4],
	[Vector2(7.0, -31.5), 2.4],
	[Vector2(-9.0, -31.0), 2.2],
	[Vector2(22.0, -28.0), 2.4],
	[Vector2(-22.0, -27.0), 2.4],
	[Vector2(31.0, -8.0), 2.0],
]

var _rng := RandomNumberGenerator.new()
var _islet_pines: Array[Transform3D] = []

## Hills on top of the terraces: center xz, radius, height above the ground.
## They stay off the town, the plots and the beach (see _hill_room).
const HILLS: Array = [
	[Vector2(-10.6, -25.4), 7.6, 6.6],
	[Vector2(-0.4, -26.8), 5.6, 3.4],
	[Vector2(9.8, -25.6), 7.0, 5.2],
	[Vector2(-15.6, -18.6), 5.2, 3.0],
	[Vector2(15.4, -19.0), 5.0, 3.6],
	[Vector2(17.0, -12.6), 3.6, 1.7],
	[Vector2(-20.6, -9.4), 4.2, 3.9],
	[Vector2(-21.2, -4.2), 4.4, 2.9],
]
const LEDGE := 1.05 # height of one rock step


# ------------------------------------------------------------ shared shape ----

static func _sd_circle(p: Vector2, c: Vector2, r: float) -> float:
	return r - p.distance_to(c)


static func _sd_capsule(p: Vector2, a: Vector2, b: Vector2, r: float) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / ba.length_squared(), 0.0, 1.0)
	return r - pa.distance_to(ba * h)


static func _sd_box(p: Vector2, c: Vector2, half: Vector2, r: float) -> float:
	var d := (p - c).abs() - half + Vector2(r, r)
	var outside := Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length()
	var inside := minf(maxf(d.x, d.y), 0.0)
	return r - (outside + inside)


## Positive inside land (metres), 0 at the waterline, negative in the water.
static func island_sdf(x: float, z: float) -> float:
	var p := Vector2(x, z)
	# Harbor quay + town plateau, front edge at z = -4.7
	var d := _sd_box(p, Vector2(0.0, -12.15), Vector2(12.6, 7.45), 0.8)
	# North body behind the town
	d = maxf(d, _sd_box(p, Vector2(0.0, -18.2), Vector2(15.2, 8.2), 3.2))
	d = maxf(d, _sd_circle(p, Vector2(-11.5, -21.5), 4.2))
	d = maxf(d, _sd_circle(p, Vector2(10.5, -22.5), 4.5))
	d = maxf(d, _sd_circle(p, Vector2(1.0, -24.8), 4.4))
	d = maxf(d, _sd_circle(p, Vector2(-17.0, -12.8), 2.8))
	d = maxf(d, _sd_circle(p, Vector2(17.0, -12.2), 2.6))
	# West sandy beach curving into the cove
	d = maxf(d, _sd_capsule(p, Vector2(-15.4, -5.5), Vector2(-16.6, 1.4), 3.25))
	d = maxf(d, _sd_circle(p, Vector2(-17.2, 3.8), 1.8))
	# West headland sheltering the beach from the open sea
	d = maxf(d, _sd_capsule(p, Vector2(-20.2, -10.6), Vector2(-21.2, -1.2), 2.9))
	# East rock headland (lighthouse) + rock shelf curling into the cove corner
	d = maxf(d, _sd_capsule(p, Vector2(14.4, -7.0), Vector2(14.9, -2.0), 3.0))
	d = maxf(d, _sd_circle(p, Vector2(11.8, -2.4), 3.0))
	for islet in ISLETS:
		var c: Vector2 = islet[0]
		var r: float = islet[1]
		d = maxf(d, _sd_circle(p, c, r))
	return d


static func _town_height(x: float, z: float) -> float:
	var h := 0.0
	if z >= -10.2:
		h = QUAY_Y
	elif z >= -11.0:
		h = lerpf(1.85, QUAY_Y, smoothstep(-11.0, -10.2, z))
	elif z >= -13.7:
		h = 1.85
	elif z >= -14.6:
		h = lerpf(3.05, 1.85, smoothstep(-14.6, -13.7, z))
	elif z >= -17.2:
		h = 3.05
	elif z >= -18.1:
		h = lerpf(4.25, 3.05, smoothstep(-18.1, -17.2, z))
	elif z >= -20.6:
		h = 4.25
	elif z >= -22.8:
		h = lerpf(5.4, 4.25, smoothstep(-22.8, -20.6, z))
	else:
		h = 5.4
	var flat := 0.0
	if z >= -13.7 and z <= -11.0:
		flat = 1.0
	elif z >= -17.2 and z <= -14.6:
		flat = 1.0
	elif z >= -20.6 and z <= -18.1:
		flat = 1.0
	h += 0.16 * (1.0 - flat) * sin(x * 0.5 + 1.1) * sin(z * 0.45 + 0.4)
	return h


## Rock hills cut into ledges, 0 where nothing rises.
static func hill_height(x: float, z: float) -> float:
	var room := maxf(smoothstep(12.8, 14.6, absf(x)), smoothstep(-21.2, -22.8, z)) # clear of the town
	if x < -12.0 and z > -9.0:
		room = smoothstep(-17.4, -18.8, x) # clear of the beach
	elif x > 12.0 and z > -10.9:
		room = 0.0 # headland with the lighthouse and the keeper's hut
	if room <= 0.0:
		return 0.0
	var best := 0.0
	for hill: Array in HILLS:
		var c: Vector2 = hill[0]
		var f := clampf(1.0 - Vector2(x, z).distance_to(c) / float(hill[1]), 0.0, 1.0)
		best = maxf(best, float(hill[2]) * pow(f, 0.72))
	best *= 0.78 + 0.44 * _vnoise(x * 0.42 + 3.0, z * 0.42 + 9.0)
	var k := floorf(best / LEDGE)
	return (k + smoothstep(0.42, 0.86, best / LEDGE - k)) * LEDGE * room


## World-space ground height at (x, z). <= 0.05 sdf returns the submerged skirt height.
static func height_at(x: float, z: float) -> float:
	# Flat quay / coast plot pads (plots e-h at y 1.15) — checked before the sdf edge so
	# the full plot footprints out to z = -4.7 stay level on the quay stone edge.
	if absf(x) <= 12.45 and z >= -9.7 and z <= -4.62:
		return QUAY_Y
	var sd := island_sdf(x, z)
	if sd <= 0.05:
		return -0.35
	# East rock headland shelf (ramps up from the waterline so the shore reads as a sloping shelf)
	if (x >= 12.2 and z >= -10.8) or (x >= 8.8 and z >= -5.9 and z <= 0.7):
		var rh := 0.95 * smoothstep(0.0, 0.75, sd) + minf(sd, 3.0) * 0.32
		rh = minf(rh, 1.72)
		rh += 0.04 * sin(x * 1.9 + 0.5) * sin(z * 1.7) * smoothstep(0.4, 1.6, sd)
		return maxf(rh, 0.02)
	# West sandy beach
	if x <= -12.45 and z >= -9.7 or x <= -11.6 and z >= -8.0:
		var bh := 0.14 + minf(sd, 3.0) * 0.30
		bh = minf(bh, 0.95)
		bh += 0.055 * sin(x * 0.9 + z * 0.5) * smoothstep(0.8, 2.2, sd)
		bh += (1.0 - smoothstep(-7.6, -4.0, z)) * 0.22
		bh = lerpf(clampf(bh, 0.08, 1.1), QUAY_Y * smoothstep(0.0, 1.2, sd), 1.0 - smoothstep(-9.6, -7.6, z)) # meets the town slope
		return bh + hill_height(x, z) * smoothstep(0.0, 1.5, sd)
	# Town terraces + north ridge/cliffs: full height on the town core, coastal falloff on the flanks
	if z < -9.7:
		var town_h := _town_height(x, z) + hill_height(x, z)
		var inside := 1.0 - smoothstep(12.35, 13.1, absf(x))
		var w := maxf(inside, smoothstep(0.0, 2.4, sd))
		return lerpf(0.3, town_h, w)
	return QUAY_Y


func get_ground_height(x: float, z: float) -> float:
	return height_at(x, z)


# ---------------------------------------------------------------- faceted ----

static func _hash(x: float, y: float) -> float:
	return fposmod(sin(x * 12.9898 + y * 78.233) * 43758.5453, 1.0)


## Smooth 2D value noise (0..1) so terrain colors blend seamlessly instead of checkering.
static func _vnoise(x: float, z: float) -> float:
	var ix := floorf(x)
	var iz := floorf(z)
	var fx := x - ix
	var fz := z - iz
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uz := fz * fz * (3.0 - 2.0 * fz)
	var a := _hash(ix, iz)
	var b := _hash(ix + 1.0, iz)
	var c := _hash(ix, iz + 1.0)
	var d := _hash(ix + 1.0, iz + 1.0)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uz)


static func _fbm(x: float, z: float) -> float:
	return _vnoise(x, z) * 0.65 + _vnoise(x * 2.13 + 7.4, z * 2.13 + 3.1) * 0.35


## Low-poly faceted rock / icosahedron mesh (unit radius, flat normals).
static func faceted_rock_mesh(seed_val: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var phi := (1.0 + sqrt(5.0)) * 0.5
	var base: Array[Vector3] = [
		Vector3(-1, phi, 0), Vector3(1, phi, 0), Vector3(-1, -phi, 0), Vector3(1, -phi, 0),
		Vector3(0, -1, phi), Vector3(0, 1, phi), Vector3(0, -1, -phi), Vector3(0, 1, -phi),
		Vector3(phi, 0, -1), Vector3(phi, 0, 1), Vector3(-phi, 0, -1), Vector3(-phi, 0, 1),
	]
	var verts3: Array[Vector3] = []
	for v in base:
		var n := v.normalized() * rng.randf_range(0.82, 1.12)
		verts3.append(Vector3(n.x, n.y * 0.8, n.z))
	var faces := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2],
		[10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for f in faces:
		var p0: Vector3 = verts3[int(f[0])]
		var p1: Vector3 = verts3[int(f[1])]
		var p2: Vector3 = verts3[int(f[2])]
		# Outward shading normal; Godot front faces wind clockwise (right-hand cross points inward).
		var n := (p1 - p0).cross(p2 - p0)
		if n.dot(p0 + p1 + p2) < 0.0:
			var tmp := p1
			p1 = p2
			p2 = tmp
			n = -n
		var nn := n.normalized()
		verts.append(p0)
		verts.append(p2)
		verts.append(p1)
		normals.append(nn)
		normals.append(nn)
		normals.append(nn)
		colors.append(Color.WHITE)
		colors.append(Color.WHITE)
		colors.append(Color.WHITE)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static func _push_tri(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		p0: Vector3, p1: Vector3, p2: Vector3, color: Color) -> void:
	# p0, p1, p2 wind counter-clockwise seen from outside; swap to Godot's clockwise front faces.
	var n := (p1 - p0).cross(p2 - p0)
	if n.length_squared() < 0.0000001:
		return
	var nn := n.normalized()
	verts.append(p0)
	verts.append(p2)
	verts.append(p1)
	normals.append(nn)
	normals.append(nn)
	normals.append(nn)
	colors.append(color)
	colors.append(color)
	colors.append(color)


static func pine_canopy_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var sides := 6
	for layer in range(2):
		var base_y := 0.95 if layer == 0 else 1.85
		var radius := 0.95 if layer == 0 else 0.66
		var height := 1.65 if layer == 0 else 1.35
		var col := Color(0.82, 0.88, 0.82) if layer == 0 else Color(1.0, 1.0, 1.0)
		var base_center := Vector3(0.0, base_y, 0.0)
		var apex := base_center + Vector3(0.0, height, 0.0)
		for i in range(sides):
			var a0 := TAU * float(i) / float(sides)
			var a1 := TAU * float(i + 1) / float(sides)
			var p0 := base_center + Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
			var p1 := base_center + Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
			_push_tri(verts, normals, colors, p0, apex, p1, col)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _vc_mat(roughness: float = 0.94) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = roughness
	m.metallic_specular = 0.15
	return m


func _make_mmi(node_name: String, mesh: Mesh, transforms: Array[Transform3D], colors: Array[Color], mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	return mmi


# ------------------------------------------------------------------ build ----

func build(p_time_of_day: TimeOfDay) -> void:
	_rng.seed = 90210
	_islet_pines.clear()
	_build_terrain()
	_build_islets()
	_build_pines()
	_build_bushes()
	_build_rocks()
	_build_focal_props()
	_build_hill_life()
	# p_time_of_day kept for symmetry with other set builders (no lanterns live here).
	if p_time_of_day != null:
		pass


# ---------------------------------------------------------------- terrain ----

func _build_terrain() -> void:
	var xs: Array[float] = []
	var x := MIN_X
	while x <= MAX_X + 0.001:
		xs.append(x)
		x += CELL
	var zs: Array[float] = []
	var z := MIN_Z
	while z <= MAX_Z + 0.001:
		zs.append(z)
		z += CELL
	var cols := xs.size()
	var rows := zs.size()
	var count := cols * rows
	var sdd := PackedFloat32Array()
	var hh := PackedFloat32Array()
	sdd.resize(count)
	hh.resize(count)
	for j in range(rows):
		for i in range(cols):
			var px := xs[i]
			var pz := zs[j]
			var sd := island_sdf(px, pz)
			var idx := j * cols + i
			sdd[idx] = sd
			hh[idx] = height_at(px, pz) if sd > 0.05 else -0.28

	# Shared vertex table with smooth averaged normals and smooth fBM vertex colours
	# (eliminates checkerboard triangles while staying 1 draw call).
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	verts.resize(count)
	normals.resize(count)
	colors.resize(count)
	var eps := CELL
	for j in range(rows):
		for i in range(cols):
			var idx := j * cols + i
			var px := xs[i]
			var pz := zs[j]
			var py := hh[idx]
			verts[idx] = Vector3(px, py, pz)
			var hl := hh[j * cols + maxi(0, i - 1)]
			var hr := hh[j * cols + mini(cols - 1, i + 1)]
			var hu := hh[maxi(0, j - 1) * cols + i]
			var hd := hh[mini(rows - 1, j + 1) * cols + i]
			var nn := Vector3(hl - hr, 2.0 * eps, hu - hd).normalized()
			# Slightly soften steep terrace crease lighting for a clay-toy look.
			nn = nn.lerp(Vector3.UP, 0.25).normalized()
			normals[idx] = nn
			colors[idx] = _terrain_color(px, pz, py, nn.y)

	var indices := PackedInt32Array()
	for j in range(rows - 1):
		for i in range(cols - 1):
			var ia := j * cols + i
			var ib := ia + 1
			var ic := ia + cols
			var id := ic + 1
			if maxf(maxf(sdd[ia], sdd[ib]), maxf(sdd[ic], sdd[id])) <= 0.05:
				continue
			# Clockwise from above (Godot front faces): (a, b, c) and (b, d, c)
			for tri: Array in [[ia, ib, ic], [ib, id, ic]]:
				var p0 := verts[tri[0]]
				var p1 := verts[tri[1]]
				var p2 := verts[tri[2]]
				var face := (p2 - p0).cross(p1 - p0).normalized()
				# Rock steps are cut facets, meadows stay soft.
				if face.y < 0.80 and maxf(p0.y, maxf(p1.y, p2.y)) > 0.75:
					var stone := _cliff_color((p0 + p1 + p2) / 3.0)
					for p: Vector3 in [p0, p1, p2]:
						indices.append(verts.size())
						verts.append(p)
						normals.append(face)
						colors.append(stone)
				else:
					indices.append(tri[0])
					indices.append(tri[1])
					indices.append(tri[2])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "IslandTerrain"
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94
	mat.metallic_specular = 0.08
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Layered granite: each ledge has its own tone, damp and dark at the foot.
func _cliff_color(p: Vector3) -> Color:
	var layer := floorf(p.y / LEDGE)
	var c := Color(0.44, 0.45, 0.44).lerp(Color(0.63, 0.61, 0.56), _hash(layer * 3.7, 1.3) * 0.6 + _hash(p.x, p.z) * 0.4)
	return c.darkened(0.16 * (1.0 - smoothstep(0.3, 2.2, p.y)))


func _terrain_color(cx: float, cz: float, cy: float, ny: float) -> Color:
	var n_macro := _fbm(cx * 0.14 + 4.1, cz * 0.14 + 1.9)
	var n_micro := _vnoise(cx * 0.42 + 12.3, cz * 0.42 + 6.7)
	var sd := island_sdf(cx, cz)

	# Smooth blended weights for beach, east headland, shoreline, and coastal meadow.
	var beach_w := (1.0 - smoothstep(-13.8, -11.4, cx)) * smoothstep(-8.8, -6.2, cz)
	var east_w := smoothstep(10.0, 12.8, cx) * smoothstep(-11.2, -8.2, cz)
	east_w = maxf(east_w, smoothstep(8.6, 10.6, cx) * smoothstep(-5.6, -3.8, cz) * (1.0 - smoothstep(0.0, 1.4, cz)))

	# Meadow palette: warm Nordic moss, sage grass, subtle sunlit clover patches.
	var moss := Color(0.37, 0.50, 0.30)
	var meadow := Color(0.47, 0.60, 0.35)
	var clover := Color(0.54, 0.64, 0.38)
	var col := moss.lerp(meadow, smoothstep(0.22, 0.78, n_macro))
	col = col.lerp(clover, smoothstep(0.55, 0.92, n_micro) * 0.38)
	if cz < -12.0:
		col = col.lerp(Color(0.36, 0.49, 0.32), smoothstep(-12.0, -26.0, cz) * 0.32)

	# Smooth warm beach sand fading to damp shingle at the waterline.
	var dry_sand := Color(0.84, 0.76, 0.58).lerp(Color(0.77, 0.68, 0.50), n_micro)
	var wet_sand := Color(0.56, 0.50, 0.41)
	var wetness := maxf(1.0 - smoothstep(0.10, 0.58, cy), (1.0 - smoothstep(0.0, 0.7, sd)) * 0.42)
	var sand_col := dry_sand.lerp(wet_sand, clampf(wetness, 0.0, 1.0))
	beach_w *= 1.0 - smoothstep(1.05, 1.5, cy)
	col = col.lerp(sand_col, clampf(beach_w, 0.0, 1.0))
	# The hills dry out towards the top: straw grass, lichen and heather.
	if cz < -20.8 or absf(cx) > 12.6:
		var high := smoothstep(4.6, 9.0, cy) if cz < -14.0 else smoothstep(1.8, 4.6, cy)
		col = col.lerp(Color(0.60, 0.60, 0.38), high * 0.55)
		col = col.lerp(Color(0.53, 0.40, 0.48), high * smoothstep(0.55, 0.80, _vnoise(cx * 0.7 + 31.0, cz * 0.7 + 5.0)) * 0.75)

	# Smooth pale coastal granite headland with soft grass crest.
	var granite := Color(0.68, 0.67, 0.63).lerp(Color(0.56, 0.56, 0.53), n_macro)
	granite = granite.lerp(Color(0.46, 0.48, 0.46), 1.0 - smoothstep(0.08, 0.45, cy))
	granite = granite.lerp(meadow, smoothstep(1.15, 1.65, cy) * 0.42)
	col = col.lerp(granite, clampf(east_w, 0.0, 1.0))

	# Gentle coastal rock tint near the waterline & steeper slopes.
	var shore_w := (1.0 - smoothstep(0.04, 0.38, cy)) * (1.0 - smoothstep(0.2, 1.2, sd))
	col = col.lerp(Color(0.49, 0.51, 0.46), shore_w * 0.65)
	var slope_rock := Color(0.59, 0.58, 0.54).lerp(Color(0.50, 0.51, 0.48), n_macro)
	col = col.lerp(slope_rock, (1.0 - smoothstep(0.58, 0.88, ny)) * 0.82)
	if cy < 0.0:
		col = col.lerp(Color(0.26, 0.38, 0.39), clampf(-cy * 2.2, 0.0, 0.65))
	return col


# ----------------------------------------------------------------- islets ----

func _build_islets() -> void:
	# Leaning crags with lower shoulders and a grassy crown, one mesh for all of them.
	var batch := KestrelSet.Batch.new()
	for islet in ISLETS:
		var c: Vector2 = islet[0]
		var r: float = islet[1]
		var spin := _hash(c.x, c.y) * TAU
		# Main crag, then two shoulders of different height leaning against it.
		var top := _islet_crag(batch, c, r * 0.72, r * 0.95, 3)
		for k in 2:
			var angle := spin + float(k) * 2.3
			var size := r * (0.52 - float(k) * 0.12)
			_islet_crag(batch, c + Vector2(cos(angle), sin(angle)) * r * 0.66, size, size * (0.95 - float(k) * 0.3), 2)
		# One or two small pines on top of each islet.
		for k in range(2 if r >= 2.6 else 1):
			var off := Vector3((_hash(c.x + float(k) * 3.0, c.y) - 0.5) * r * 0.5, -0.05, (_hash(c.x, c.y + float(k) * 2.0) - 0.5) * r * 0.5)
			var s := 0.55 + _hash(c.x + float(k), c.y + 7.0) * 0.3
			var b := Basis(Vector3.UP, _hash(c.x + 1.0, c.y + float(k)) * TAU).scaled(Vector3(s, s, s))
			_islet_pines.append(Transform3D(b, top + off))
	var islets := MeshInstance3D.new()
	islets.name = "DistantIslets"
	islets.mesh = batch.mesh()
	islets.material_override = HarborArt.batch_material(0.95)
	islets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(islets)


## One leaning rock of [param layers] uneven ledges; returns the middle of its grassy top.
func _islet_crag(batch: KestrelSet.Batch, c: Vector2, radius: float, height: float, layers: int) -> Vector3:
	var y := -0.6
	var wide := radius
	var at := c
	for k in layers:
		var salt := _hash(c.x + float(k) * 2.7, c.y)
		var tall := (height + 0.6) / float(layers) * (0.75 + salt * 0.5)
		var turn := Basis(Vector3.UP, salt * TAU).scaled(Vector3(1.12, 1.0, 0.74 + salt * 0.22))
		var stone := Color(0.42, 0.44, 0.43).lerp(Color(0.60, 0.59, 0.54), float(k) / float(layers) * 0.6 + salt * 0.35)
		batch.frustum(wide, wide * 0.84, tall, Transform3D(turn, Vector3(at.x, y, at.y)), stone, 7)
		y += tall
		wide *= 0.80
		if k == layers - 1:
			batch.frustum(wide * 1.02, wide * 0.8, 0.14, Transform3D(turn, Vector3(at.x, y, at.y)), Color(0.42, 0.53, 0.32).lerp(Color(0.58, 0.60, 0.40), salt), 7)
		else:
			at += Vector2(salt - 0.5, _hash(c.y, c.x + float(k)) - 0.5) * radius * 0.34
	return Vector3(at.x, y + 0.14, at.y)


# ------------------------------------------------------------------ pines ----

func _is_town_clear_zone(x: float, z: float) -> bool:
	if absf(x) <= 13.2 and z >= -10.8 and z <= -4.1:
		return true
	if absf(x) <= 12.4 and z >= -20.8 and z <= -10.8:
		return true
	# East headland: lighthouse, keeper's hut, ferry pier corridor
	if Vector2(x, z).distance_to(LIGHTHOUSE_XZ) < 2.3:
		return true
	if Vector2(x, z).distance_to(Vector2(16.0, -8.4)) < 1.6:
		return true
	if x >= 14.9 and x <= 17.5 and z >= -1.6 and z <= 10.2:
		return true
	# West beach slipway + log stack
	if Vector2(x, z).distance_to(Vector2(-13.7, -1.0)) < 2.2:
		return true
	if Vector2(x, z).distance_to(Vector2(-15.8, -3.9)) < 1.5:
		return true
	return false


func _pine_xform(x: float, y: float, z: float, s: float) -> Transform3D:
	var r := _hash(x * 1.7, z * 2.3) * TAU
	return Transform3D(Basis(Vector3.UP, r).scaled(Vector3(s, s, s)), Vector3(x, y, z))


func _build_pines() -> void:
	var canopy_xf: Array[Transform3D] = []
	var canopy_col: Array[Color] = []
	var trunk_xf: Array[Transform3D] = []
	# Islet pines (bases already at islet top height)
	for t in _islet_pines:
		canopy_xf.append(t)
		canopy_col.append(Color(0.22, 0.35, 0.28).lerp(Color(0.28, 0.42, 0.32), _hash(t.origin.x, t.origin.z)))
		# Trunk reaches from just under the islet top to inside the canopy (base y 0.95 * scale).
		var s := t.basis.get_scale().y
		var base_y := t.origin.y - 0.15
		var top_y := t.origin.y + 0.95 * s + 0.15
		var trunk_h := maxf(0.8, top_y - base_y)
		trunk_xf.append(Transform3D(Basis.from_scale(Vector3(1.0, trunk_h / 1.3, 1.0)), Vector3(t.origin.x, (base_y + top_y) * 0.5, t.origin.z)))
	# Main island: grid + deterministic hash, dense on the north ridge and flanks.
	var step := 1.55
	var gx := -24.6
	while gx <= 20.0:
		var gz := -30.2
		while gz <= 5.0:
			var h1 := _hash(gx * 0.37 + 1.9, gz * 0.41 + 0.7)
			var h2 := _hash(gx * 0.53 + 4.3, gz * 0.29 + 2.1)
			var px := gx + (h1 - 0.5) * step * 0.9
			var pz := gz + (h2 - 0.5) * step * 0.9
			if not _is_town_clear_zone(px, pz):
				var sd := island_sdf(px, pz)
				if sd > 1.25:
					var wood := false
					var density := 0.0
					if pz < -20.9 and absf(px) < 17.5:
						density = 0.66
						wood = true
					elif absf(px) > 12.7 and pz < -10.5:
						density = 0.34
						wood = true
					elif px < -12.5 and pz < -8.2:
						density = 0.25
						wood = true
					if wood and _hash(px * 1.3 + 7.0, pz * 1.9 + 3.0) < density:
						var y := height_at(px, pz)
						var steep := absf(height_at(px + 0.45, pz) - y) + absf(height_at(px, pz + 0.45) - y)
						if y > 0.4 and steep < 0.5 and not (y > 9.0 and h1 < 0.7): # not on cliffs, few on the tops
							var s := 0.82 + _hash(px + 2.0, pz + 8.0) * 0.62
							canopy_xf.append(_pine_xform(px, y, pz, s))
							var shade := _hash(px * 2.1, pz * 1.4)
							canopy_col.append(Color(0.18, 0.33, 0.25).lerp(Color(0.30, 0.45, 0.31), shade))
							trunk_xf.append(Transform3D(Basis.IDENTITY, Vector3(px, y + 0.62 * s, pz)))
			gz += step
		gx += step
	if not canopy_xf.is_empty():
		add_child(_make_mmi("PineCanopies", pine_canopy_mesh(), canopy_xf, canopy_col, _vc_mat(0.95)))
		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.06
		trunk.bottom_radius = 0.11
		trunk.height = 1.3
		trunk.radial_segments = 5
		trunk.rings = 1
		var tmmi := _make_mmi("PineTrunks", trunk, trunk_xf, [], HarborArt.mat(Color(0.36, 0.27, 0.20), 0.95))
		tmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(tmmi)


# ------------------------------------------------------------------ bushes ---

func _build_bushes() -> void:
	var mesh := faceted_rock_mesh(11)
	var xf: Array[Transform3D] = []
	var col: Array[Color] = []
	# Dune grass / shrubs on the west beach back, hills and shore banks
	var spots: Array[Vector3] = []
	var step := 2.2
	var gx := -24.1
	while gx <= 19.0:
		var gz := -29.5
		while gz <= 5.0:
			var h1 := _hash(gx * 0.61 + 2.2, gz * 0.47 + 5.1)
			var h2 := _hash(gx * 0.33 + 8.4, gz * 0.71 + 1.3)
			var px := gx + (h1 - 0.5) * 1.5
			var pz := gz + (h2 - 0.5) * 1.5
			var skip := absf(px) <= 12.5 and pz >= -20.8 and pz <= -4.3
			if not skip and Vector2(px, pz).distance_to(LIGHTHOUSE_XZ) > 2.1:
				var sd := island_sdf(px, pz)
				if sd > 0.6:
					var density := 0.22
					if px < -12.0 and pz > -8.0:
						density = 0.36 if px > -18.5 else 0.6
					if _hash(px * 1.7 + 3.3, pz * 2.9 + 0.6) < density:
						var y := height_at(px, pz)
						if y > 0.15:
							spots.append(Vector3(px, y, pz))
			gz += step
		gx += step
	# A few shrubs along the terrace banks beside the lane
	for b in [[-9.6, -10.6], [-6.4, -10.65], [5.2, -10.6], [9.8, -10.65], [-7.2, -14.15], [-2.6, -14.1], [4.9, -14.15], [8.9, -14.12],
			[-9.2, -17.65], [-3.3, -17.6], [2.3, -17.65], [7.0, -17.6], [11.2, -17.62]]:
		var bx: float = b[0]
		var bz: float = b[1]
		spots.append(Vector3(bx, height_at(bx, bz), bz))
	for p in spots:
		var sx := 0.32 + _hash(p.x + 4.0, p.z) * 0.26
		var sy := 0.24 + _hash(p.x, p.z + 4.0) * 0.18
		var basis := Basis(Vector3.UP, _hash(p.x + 1.0, p.z + 9.0) * TAU).scaled(Vector3(sx, sy, sx))
		xf.append(Transform3D(basis, p + Vector3(0.0, sy * 0.45, 0.0)))
		var shade := _hash(p.x * 1.9, p.z * 2.3)
		if p.x < -12.0 and p.z > -8.0:
			col.append(Color(0.52, 0.56, 0.36).lerp(Color(0.60, 0.58, 0.40), shade))
		else:
			col.append(Color(0.34, 0.50, 0.28).lerp(Color(0.46, 0.60, 0.33), shade))
	if not xf.is_empty():
		var bushes := _make_mmi("Bushes", mesh, xf, col, _vc_mat(0.96))
		bushes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bushes)


# ------------------------------------------------------------------- rocks ---

func _build_rocks() -> void:
	var mesh := faceted_rock_mesh(5)
	var xf: Array[Transform3D] = []
	var col: Array[Color] = []
	var step := 1.45
	var gx := -24.6
	while gx <= 19.0:
		var gz := -29.5
		while gz <= 5.8:
			var h1 := _hash(gx * 0.43 + 3.7, gz * 0.59 + 1.1)
			var h2 := _hash(gx * 0.79 + 0.9, gz * 0.31 + 6.2)
			var px := gx + (h1 - 0.5) * step * 0.8
			var pz := gz + (h2 - 0.5) * step * 0.8
			var sd := island_sdf(px, pz)
			if sd > 0.02 and sd < 1.15:
				var blocked := false
				if absf(px) <= 13.2 and pz >= -6.2 and pz <= -4.0:
					blocked = true
				if px >= 14.8 and px <= 17.6 and pz >= -1.6 and pz <= 10.2:
					blocked = true
				if Vector2(px, pz).distance_to(Vector2(-13.7, -1.0)) < 2.0:
					blocked = true
				if Vector2(px, pz).distance_to(LIGHTHOUSE_XZ) < 2.0:
					blocked = true
				if not blocked and _hash(px * 1.9 + 5.0, pz * 1.3 + 2.0) < 0.34:
					var s := 0.28 + _hash(px + 3.0, pz + 1.0) * 0.34
					var y := height_at(px, pz)
					if y > 0.15:
						y = y + s * 0.16
					else:
						y = s * 0.2 - 0.05
					_append_rock(xf, col, px, y, pz, s, _hash(px, pz + 5.0))
			gz += step
		gx += step
	# Larger tide rocks around the east headland and cove corners
	for spec in [[17.6, 0.95, -1.2], [18.0, 0.9, -5.0], [15.9, 0.85, 1.7], [16.8, 0.75, 2.6], [8.4, 0.85, 0.4],
			[-12.2, 0.7, -3.3], [-18.6, 0.75, 1.6], [-18.9, 0.7, -3.4]]:
		var rx: float = spec[0]
		var rs: float = spec[1]
		var rz: float = spec[2]
		var gy := height_at(rx, rz)
		var ry := (gy + rs * 0.22) if gy > 0.1 else (rs * 0.24 - 0.05)
		_append_rock(xf, col, rx, ry, rz, rs, _hash(rx, rz))
	if not xf.is_empty():
		var mmi := _make_mmi("ShoreRocks", mesh, xf, col, _vc_mat(0.96))
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


func _append_rock(xf: Array[Transform3D], col: Array[Color], x: float, y: float, z: float, s: float, shade: float) -> void:
	var tilt_x := (shade - 0.5) * 0.45
	var tilt_z := (_hash(x * 1.3 + 2.0, z * 0.7 + 9.0) - 0.5) * 0.45
	var basis := Basis.from_euler(Vector3(tilt_x, shade * TAU, tilt_z)).scaled(Vector3(s * 1.06, s * 0.82, s))
	xf.append(Transform3D(basis, Vector3(x, y, z)))
	col.append(Color(0.60, 0.60, 0.56).lerp(Color(0.74, 0.72, 0.66), shade))


# -------------------------------------------------------------- hill life ----

## What people left on the hills: a red boathouse on the west headland, a cairn on
## the summit, sheep, a dry-stone wall and boulders under the ledges.
func _build_hill_life() -> void:
	var b := KestrelSet.Batch.new()
	var stone := Color(0.60, 0.59, 0.55)
	# Boathouse with its slip, facing the cove
	var hx := -18.9
	var hz := 0.1
	var hut := Transform3D(Basis(Vector3.UP, 0.35), Vector3(hx, maxf(height_at(hx, hz), 0.4) - 0.1, hz))
	b.box(Vector3(2.3, 0.35, 1.9), hut.translated_local(Vector3(0.0, 0.1, 0.0)), stone)
	b.box(Vector3(2.1, 1.35, 1.7), hut.translated_local(Vector3(0.0, 0.92, 0.0)), HarborArt.SHED_RED)
	b.prism(2.5, 2.2, 0.95, hut.translated_local(Vector3(0.0, 1.58, 0.0)), HarborArt.ROOF_DARK)
	b.box(Vector3(0.06, 1.05, 0.95), hut.translated_local(Vector3(1.07, 0.8, 0.0)), HarborArt.TIMBER_DARK)
	for wz: float in [-0.52, 0.52]:
		b.box(Vector3(0.09, 1.15, 0.08), hut.translated_local(Vector3(1.08, 0.82, wz)), HarborArt.CREAM)
	b.box(Vector3(0.09, 0.09, 1.12), hut.translated_local(Vector3(1.08, 1.38, 0.0)), HarborArt.CREAM)
	b.box(Vector3(0.5, 0.42, 0.06), hut.translated_local(Vector3(0.0, 1.0, 0.86)), HarborArt.CREAM)
	b.box(Vector3(0.38, 0.3, 0.08), hut.translated_local(Vector3(0.0, 1.0, 0.87)), Color(0.24, 0.31, 0.35))
	# Summit cairn
	var top := Vector3(-10.6, height_at(-10.6, -25.4), -25.4)
	for i in 5:
		var r := 0.62 - float(i) * 0.11
		b.frustum(r, r * 0.86, 0.3, Transform3D(Basis(Vector3.UP, float(i) * 0.7), top + Vector3(0.0, float(i) * 0.28, 0.0)), stone.darkened(_hash(float(i), 2.0) * 0.2), 7)
	# Wall between the pasture and the wood
	for i in 15:
		var wx := -13.3 - float(i) * 0.46
		var wz := -13.6 + sin(float(i) * 0.5) * 0.3
		var wy := height_at(wx, wz)
		if island_sdf(wx, wz) > 0.6:
			b.box(Vector3(0.44, 0.42 + _hash(wx, 1.0) * 0.12, 0.3), Transform3D(Basis(Vector3.UP, _hash(wx, wz) * 0.5), Vector3(wx, wy + 0.14, wz)), stone.darkened(_hash(wx, 4.0) * 0.22))
	# Sheep
	for spec: Array in [[-14.6, -11.6, 0.4], [-15.8, -12.4, 2.2], [-17.0, -11.4, 1.2], [-19.4, -7.0, 3.4], [-20.4, -3.4, 5.0], [15.2, -14.6, 2.6], [16.2, -15.6, 0.9]]:
		var sx := float(spec[0])
		var sz := float(spec[1])
		_sheep(b, Transform3D(Basis(Vector3.UP, float(spec[2])), Vector3(sx, height_at(sx, sz), sz)))
	# Scree under the ledges
	var gx := -24.6
	while gx <= 20.0:
		var gz := -30.0
		while gz <= -2.0:
			var px := gx + (_hash(gx, gz) - 0.5) * 0.9
			var pz := gz + (_hash(gz, gx) - 0.5) * 0.9
			var y := height_at(px, pz)
			var rise := maxf(absf(height_at(px + 0.7, pz) - y), absf(height_at(px, pz + 0.7) - y))
			if hill_height(px, pz) < 6.0 and rise > 0.55 and _hash(px * 3.1, pz * 1.7) < 0.16 and not _is_town_clear_zone(px, pz):
				var s := 0.2 + _hash(px, pz) * 0.36
				b.frustum(s, s * 0.6, s * 1.1, Transform3D(Basis.from_euler(Vector3(0.2, _hash(pz, px) * TAU, 0.15)), Vector3(px, y - 0.1, pz)), stone.darkened(_hash(px, 8.0) * 0.25), 6)
			gz += 1.1
		gx += 1.1
	var mi := MeshInstance3D.new()
	mi.name = "HillLife"
	mi.mesh = b.mesh()
	mi.material_override = HarborArt.batch_material(0.94)
	add_child(mi)


func _sheep(b: KestrelSet.Batch, xf: Transform3D) -> void:
	var wool := HarborArt.CREAM.darkened(_hash(xf.origin.x, xf.origin.z) * 0.1)
	var face := Color(0.27, 0.23, 0.22)
	var lying := Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(-0.3, 0.36, 0.0))
	b.frustum(0.14, 0.24, 0.18, xf * lying, wool, 7)
	b.frustum(0.24, 0.13, 0.42, xf * lying.translated_local(Vector3(0.0, 0.18, 0.0)), wool, 7)
	b.box(Vector3(0.2, 0.14, 0.13), xf * Transform3D(Basis(Vector3.BACK, -0.5), Vector3(0.36, 0.46, 0.0)), face)
	for x: float in [-0.16, 0.16]:
		b.box(Vector3(0.05, 0.22, 0.22), xf.translated_local(Vector3(x, 0.1, 0.0)), face)


# ----------------------------------------------------------- focal props ----

func _place_model(kit: String, model_name: String, scale_f: float, x: float, z: float, yaw: float, y_off: float = -0.05) -> Node3D:
	var m := HarborArt.model(kit, model_name, scale_f)
	var gy := height_at(x, z)
	if gy < 0.0:
		gy = 0.0
	m.position = Vector3(x, gy + y_off, z)
	m.rotation.y = yaw
	add_child(m)
	# Focal pines keep their shadow; rocks, logs and bushes stay off the shadow pass.
	HarborArt.set_cast_shadow(m, model_name.begins_with("tree_"))
	return m


func _build_focal_props() -> void:
	# Focal Kenney nature-kit models near the cove and skyline (CC0)
	_place_model("nature-kit", "tree_pineDefaultA", 3.2, -7.8, -21.7, 0.4)
	_place_model("nature-kit", "tree_pineDefaultA", 3.5, 5.3, -22.0, 2.1)
	_place_model("nature-kit", "tree_pineRoundA", 3.0, 11.3, -21.3, 1.2)
	_place_model("nature-kit", "tree_pineDefaultA", 3.1, -11.9, -21.1, 4.0)
	# East headland rocks
	_place_model("nature-kit", "rock_largeA", 1.7, 15.9, -7.9, 0.7)
	_place_model("nature-kit", "rock_largeB", 1.5, 16.5, -4.3, 2.2)
	_place_model("nature-kit", "stone_tallA", 1.25, 17.0, -6.1, 0.3)
	_place_model("nature-kit", "rock_smallA", 2.0, 14.2, -1.6, 1.1, -0.15)
	# West beach
	_place_model("nature-kit", "rock_largeA", 1.4, -18.1, -0.9, 1.9)
	var logs := _place_model("nature-kit", "log_stack", 1.9, -15.8, -3.9, 0.6, -0.02)
	logs.add_child(HarborArt.blob_shadow(0.75, 0.34))
	_place_model("nature-kit", "plant_bush", 1.9, -14.3, -5.7, 0.5)
	# Tide rocks framing the quay corners
	_place_model("nature-kit", "rock_smallC", 2.2, 11.6, -3.4, 0.4, -0.15)
	_place_model("nature-kit", "rock_smallA", 1.9, -11.8, -3.2, 2.5, -0.12)

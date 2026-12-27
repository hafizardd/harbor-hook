extends Node3D
## Skarra Isle terrain, shoreline shape, pines/bushes/rocks and distant islets (M11 #45).
## No class_name: HarborSet preloads this script and adds it as "IslandSet".
## Static island_sdf()/height_at() are shared by the terrain mesh, TownSet and tools/bake_shore_mask.gd,
## so the baked shore mask matches the geometry. Terraces, stairs and footpaths follow the
## plan in skarra_ground.gd; skarra_works.gd builds them and skarra_flora.gd plants the island (M20 #171).

const Ground := preload("res://scripts/skarra_ground.gd")
const Works := preload("res://scripts/skarra_works.gd")
const Flora := preload("res://scripts/skarra_flora.gd")

const SHORE_MIN := Vector2(-48.0, -48.0)
const SHORE_SIZE := Vector2(96.0, 96.0)
const SHORE_FADE := 12.0
const QUAY_Y := 1.15
const LIGHTHOUSE_XZ := Vector2(10.4, -1.6)
const CELL := 0.47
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


## Terraces: dry-stone walls hold them in the town, open slopes on both flanks.
static func _town_height(x: float, z: float) -> float:
	var slope := QUAY_Y
	var steps := QUAY_Y
	for w: Array in Ground.WALLS:
		var face := float(w[0])
		var rise := float(w[2]) - float(w[1])
		slope += rise * (1.0 - smoothstep(face - 0.75, face + 0.35, z))
		steps += rise * clampf((face - z) / Ground.WALL_THICK, 0.0, 1.0)
	var ridge := 1.15 * (1.0 - smoothstep(-22.8, -20.6, z))
	slope += ridge + 0.16 * sin(x * 0.5 + 1.1) * sin(z * 0.45 + 0.4)
	steps += ridge + 0.16 * sin(x * 0.5 + 1.1) * sin(z * 0.45 + 0.4) * (1.0 - smoothstep(-22.2, -20.8, z))
	return lerpf(steps, slope, smoothstep(Ground.WALL_HALF_X, Ground.WALL_HALF_X + 1.5, absf(x)))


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
		if z < -4.6: # leaves the quay without a step
			rh = lerpf(maxf(rh, 0.02), QUAY_Y, (1.0 - smoothstep(12.45, 13.6, x)) * smoothstep(-10.8, -10.0, z))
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
	return Ground.hash2(x, y)


static func _vnoise(x: float, z: float) -> float:
	return Ground.vnoise(x, z)


static func _fbm(x: float, z: float) -> float:
	return Ground.vnoise(x, z) * 0.65 + Ground.vnoise(x * 2.13 + 7.4, z * 2.13 + 3.1) * 0.35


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

func build(_time_of_day: TimeOfDay) -> void:
	_islet_pines.clear()
	fill_ground()
	_build_terrain()
	_build_islets()
	_build_pines()
	var works := WorldBatch.new()
	Works.build(works)
	_hill_details(works)
	add_child(works.node("Stoneworks"))
	_build_landmarks()
	var settings := get_node_or_null("/root/Settings")
	Flora.build(self, settings != null and bool(settings.call("is_low_effects")))


func set_low_effects(low: bool) -> void:
	Flora.apply_low_effects(self, low)


# ---------------------------------------------------------------- terrain ----

## Samples the island once per run into skarra_ground.gd: every builder, prop and
## villager reads the same grid the terrain mesh is made of.
static func fill_ground() -> void:
	if not Ground.grid_h.is_empty():
		return
	var x := MIN_X
	while x <= MAX_X + 0.001:
		Ground.grid_x.append(x)
		x += CELL
	# Rows are even, plus one on each side of a terrace wall so the step stays sharp.
	var rows: Array[float] = []
	for w: Array in Ground.WALLS:
		rows.append(float(w[0]))
		rows.append(float(w[0]) - Ground.WALL_THICK)
	var z := MIN_Z
	while z <= MAX_Z + 0.001:
		var free := true
		for w: Array in Ground.WALLS:
			if z > float(w[0]) - Ground.WALL_THICK - 0.14 and z < float(w[0]) + 0.14:
				free = false
		if free:
			rows.append(z)
		z += CELL
	rows.sort()
	Ground.grid_z = PackedFloat32Array(rows)
	for pz in Ground.grid_z:
		for px in Ground.grid_x:
			var sd := island_sdf(px, pz)
			Ground.grid_sd.append(sd)
			Ground.grid_h.append(height_at(px, pz) if sd > 0.05 else -0.28)
	Ground.fill_masks()


func _build_terrain() -> void:
	var cols := Ground.grid_x.size()
	var rows := Ground.grid_z.size()
	var count := cols * rows
	var hh := Ground.grid_h
	var sdd := Ground.grid_sd
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(count)
	normals.resize(count)
	colors.resize(count)
	for j in range(rows):
		var pz := Ground.grid_z[j]
		var dz := Ground.grid_z[mini(rows - 1, j + 1)] - Ground.grid_z[maxi(0, j - 1)]
		for i in range(cols):
			var idx := j * cols + i
			var px := Ground.grid_x[i]
			verts[idx] = Vector3(px, hh[idx], pz)
			var hl := hh[j * cols + maxi(0, i - 1)]
			var hr := hh[j * cols + mini(cols - 1, i + 1)]
			var hu := hh[maxi(0, j - 1) * cols + i]
			var hd := hh[mini(rows - 1, j + 1) * cols + i]
			# Slightly softened creases for a clay-toy look.
			var nn := Vector3((hl - hr) / (2.0 * CELL), 1.0, (hu - hd) / dz).normalized().lerp(Vector3.UP, 0.25).normalized()
			normals[idx] = nn
			colors[idx] = _terrain_color(px, pz, hh[idx], nn.y, sdd[idx], Ground.grid_path[idx], Ground.grid_foot[idx])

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
					var stone := _cliff_color((p0 + p1 + p2) / 3.0, face)
					for p: Vector3 in [p0, p1, p2]:
						indices.append(verts.size())
						verts.append(p)
						normals.append(face)
						colors.append(stone)
				else:
					indices.append(tri[0])
					indices.append(tri[1])
					indices.append(tri[2])
	for p in verts:
		uvs.append(Vector2(p.x + p.y * 0.5, p.z + p.y * 0.7) * 0.21)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "IslandTerrain"
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = load("res://assets/textures/ground_dabs.png") as Texture2D # brush dabs over the vertex colours
	mat.roughness = 0.94
	mat.metallic_specular = 0.08
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Layered granite: each ledge has its own tone, warm where the sun has dried it,
## mossy on the sloping shoulders, and wet and dark at the foot.
func _cliff_color(p: Vector3, face: Vector3) -> Color:
	var layer := floorf(p.y / LEDGE)
	var c := Color(0.46, 0.46, 0.45).lerp(Color(0.68, 0.64, 0.57), _hash(layer * 3.7, 1.3) * 0.55 + _hash(p.x, p.z) * 0.45)
	c = c.lerp(Color(0.62, 0.52, 0.42), 0.34 * _vnoise(p.x * 0.3 + 90.0, p.z * 0.3 + p.y))
	c = c.lerp(Color(0.45, 0.53, 0.32), smoothstep(0.42, 0.78, face.y) * (0.35 + 0.5 * Ground.moss_field(p.x, p.z)))
	return c.lerp(Color(0.30, 0.35, 0.34), 0.72 * (1.0 - smoothstep(0.15, 0.95, p.y)))


## Ground cover by height, slope, shore distance and noise.
func _terrain_color(cx: float, cz: float, cy: float, ny: float, sd: float, path: float, foot: float) -> Color:
	var macro := _fbm(cx * 0.14 + 4.1, cz * 0.14 + 1.9)
	var micro := _vnoise(cx * 0.75 + 12.3, cz * 0.75 + 6.7)
	var beach := (1.0 - smoothstep(-13.6, -11.6, cx)) * smoothstep(-8.6, -6.2, cz) * (1.0 - smoothstep(1.02, 1.42, cy))
	var headland := smoothstep(11.4, 13.4, cx) * smoothstep(-11.6, -8.6, cz)
	headland = maxf(headland, smoothstep(8.6, 10.6, cx) * smoothstep(-5.6, -3.8, cz) * (1.0 - smoothstep(0.0, 1.4, cz)))
	var wild := maxf(smoothstep(-20.2, -21.6, cz), smoothstep(12.4, 13.8, absf(cx)))

	# Meadow: moss in the hollows, grass, sunlit clover, straw where it dries out.
	var col := Color(0.35, 0.48, 0.29).lerp(Color(0.47, 0.59, 0.34), smoothstep(0.22, 0.74, macro))
	col = col.lerp(Color(0.57, 0.66, 0.38), smoothstep(0.55, 0.92, micro) * 0.55)
	col = col.lerp(Color(0.30, 0.42, 0.27), Ground.moss_field(cx, cz) * 0.42)
	col = col.lerp(Color(0.70, 0.65, 0.41), Ground.dry_field(cx, cz) * (0.34 + 0.34 * wild + 0.22 * headland))
	# Heather on the hills and the headland, lichen and straw towards the tops.
	var high := smoothstep(4.8, 9.0, cy) if cz < -14.0 else smoothstep(2.0, 4.6, cy)
	col = col.lerp(Color(0.64, 0.62, 0.42), high * wild * 0.55)
	col = col.lerp(Color(0.58, 0.42, 0.50), Ground.heather_field(cx, cz) * maxf(wild * smoothstep(1.4, 2.6, cy), headland * 0.8) * 0.72)

	# Headland: turf that breaks up into bare granite towards the sea.
	var granite := Color(0.70, 0.68, 0.62).lerp(Color(0.56, 0.56, 0.54), micro)
	var bare := headland * maxf(1.0 - smoothstep(0.7, 2.1, sd + (macro - 0.5) * 2.4), smoothstep(0.62, 0.80, _vnoise(cx * 0.55 + 70.0, cz * 0.55 + 9.0)) * 0.85)
	col = col.lerp(granite, clampf(bare, 0.0, 1.0))
	# Pebble shingle all round the shore, wet and dark at the waterline.
	var shingle := (1.0 - smoothstep(0.45, 1.25, sd + (micro - 0.5) * 0.7)) * (1.0 - smoothstep(0.75, 1.15, cy))
	col = col.lerp(Color(0.66, 0.63, 0.57).lerp(Color(0.52, 0.52, 0.50), _hash(cx, cz)), shingle * 0.9)
	# Beach: warm dry sand with ripples of coarser grain.
	var sand := Color(0.88, 0.79, 0.60).lerp(Color(0.79, 0.68, 0.49), micro * 0.7 + 0.3 * macro)
	sand = sand.lerp(Color(0.72, 0.68, 0.46), smoothstep(1.7, 3.0, sd) * Ground.dry_field(cx, cz) * 0.6)
	col = col.lerp(sand, clampf(beach, 0.0, 1.0))
	var wet := maxf(1.0 - smoothstep(0.10, 0.46, cy), (1.0 - smoothstep(0.0, 0.6, sd)) * 0.4)
	col = col.lerp(Color(0.55, 0.49, 0.40) if beach > 0.5 else Color(0.40, 0.42, 0.39), clampf(wet, 0.0, 1.0) * 0.8)

	# Bare rock where it is steep.
	col = col.lerp(Color(0.62, 0.60, 0.55).lerp(Color(0.50, 0.51, 0.48), macro), (1.0 - smoothstep(0.60, 0.86, ny)) * 0.82)
	# Trodden earth beside the paths, damp shade under walls and houses.
	if beach < 0.5:
		col = col.lerp(Color(0.62, 0.55, 0.38), (1.0 - smoothstep(0.0, 0.62, path + (micro - 0.5) * 0.3)) * 0.62)
	col = col.lerp(col.darkened(0.30), (1.0 - smoothstep(0.0, 0.75, foot)) * 0.62)
	if cy < 0.0:
		col = col.lerp(Color(0.26, 0.38, 0.39), clampf(-cy * 2.2, 0.0, 0.65))
	return col


# ----------------------------------------------------------------- islets ----

func _build_islets() -> void:
	# Leaning crags with lower shoulders and a grassy crown, one mesh for all of them.
	var batch := WorldBatch.new()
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
func _islet_crag(batch: WorldBatch, c: Vector2, radius: float, height: float, layers: int) -> Vector3:
	var y := -0.6
	var wide := radius
	var at := c
	for k in layers:
		var salt := _hash(c.x + float(k) * 2.7, c.y)
		var tall := (height + 0.6) / float(layers) * (0.75 + salt * 0.5)
		var turn := Basis(Vector3.UP, salt * TAU).scaled(Vector3(1.12, 1.0, 0.74 + salt * 0.22))
		var stone := Color(0.42, 0.44, 0.43).lerp(Color(0.60, 0.59, 0.54), float(k) / float(layers) * 0.6 + salt * 0.35)
		batch.cyl(wide, wide * 0.84, tall, Transform3D(turn, Vector3(at.x, y, at.y)), stone, 7)
		y += tall
		wide *= 0.80
		if k == layers - 1:
			batch.cyl(wide * 1.02, wide * 0.8, 0.14, Transform3D(turn, Vector3(at.x, y, at.y)), Color(0.42, 0.53, 0.32).lerp(Color(0.58, 0.60, 0.40), salt), 7)
		else:
			at += Vector2(salt - 0.5, _hash(c.y, c.x + float(k)) - 0.5) * radius * 0.34
	return Vector3(at.x, y + 0.14, at.y)


# ------------------------------------------------------------------ pines ----

## Room for a tree or a boulder: off the town, the plots, the paths and the piers.
func _is_clear(x: float, z: float, room: float) -> bool:
	if absf(x) <= 13.2 and z >= -10.8 and z <= -4.1:
		return false
	if absf(x) <= 12.4 and z >= -20.8 and z <= -10.8:
		return false
	if x >= 14.9 and x <= 17.5 and z >= -1.6 and z <= 10.2:
		return false # ferry pier corridor
	return Ground.is_open_ground(x, z, room)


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
			if _is_clear(px, pz, 0.45):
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
						var y := Ground.surface_at(px, pz) - 0.03
						var steep := absf(Ground.surface_at(px + 0.45, pz) - y) + absf(Ground.surface_at(px, pz + 0.45) - y)
						if y > 0.4 and steep < 0.5 and not (y > 9.0 and h1 < 0.7): # not on cliffs, few on the tops
							var s := 0.82 + _hash(px + 2.0, pz + 8.0) * 0.62
							canopy_xf.append(_pine_xform(px, y, pz, s))
							var shade := _hash(px * 2.1, pz * 1.4)
							canopy_col.append(Color(0.18, 0.33, 0.25).lerp(Color(0.30, 0.45, 0.31), shade))
							trunk_xf.append(Transform3D(Basis.IDENTITY, Vector3(px, y + 0.62 * s, pz)))
			gz += step
		gx += step
	if not canopy_xf.is_empty():
		add_child(_make_mmi("PineCanopies", pine_canopy_mesh(), canopy_xf, canopy_col, HarborArt.batch_material(0.95)))
		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.06
		trunk.bottom_radius = 0.11
		trunk.height = 1.3
		trunk.radial_segments = 5
		trunk.rings = 1
		var tmmi := _make_mmi("PineTrunks", trunk, trunk_xf, [], HarborArt.mat(Color(0.36, 0.27, 0.20), 0.95))
		tmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(tmmi)


# -------------------------------------------------------------- landmarks ----

## Small things on the hills that need no shadow: the pasture wall and the scree.
func _hill_details(b: WorldBatch) -> void:
	var stone := Color(0.62, 0.60, 0.55)
	for i in 15:
		var wx := -14.6 - float(i) * 0.42
		var wz := -13.6 + sin(float(i) * 0.5) * 0.3
		if Ground.shore_at(wx, wz) > 0.6:
			var y := Ground.surface_at(wx, wz)
			for k in 2:
				b.slab(Vector3(0.40, 0.24, 0.30 - float(k) * 0.05), Transform3D(Basis(Vector3.UP, (_hash(wx, wz + float(k)) - 0.5) * 0.5), Vector3(wx + float(k) * 0.16, y - 0.06 + float(k) * 0.2, wz)), stone.darkened(_hash(wx, 4.0 + float(k)) * 0.24), 0.05)
	var gx := -24.6
	while gx <= 20.0:
		var gz := -30.0
		while gz <= -2.0:
			var px := gx + (_hash(gx, gz) - 0.5) * 0.9
			var pz := gz + (_hash(gz, gx) - 0.5) * 0.9
			var y := Ground.surface_at(px, pz)
			var rise := maxf(absf(Ground.surface_at(px + 0.7, pz) - y), absf(Ground.surface_at(px, pz + 0.7) - y))
			if rise > 0.45 and rise < 1.15 and _hash(px * 3.1, pz * 1.7) < 0.16 and _is_clear(px, pz, 0.5):
				var s := 0.2 + _hash(px, pz) * 0.36
				b.cyl(s, s * 0.6, s * 1.0, Transform3D(Basis.from_euler(Vector3(0.15, _hash(pz, px) * TAU, 0.12)), Vector3(px, y - 0.18, pz)), stone.darkened(_hash(px, 8.0) * 0.25), 6)
			gz += 1.1
		gx += 1.1


## What stands on the hills and headlands, in one mesh that casts a shadow: the red
## boathouse, the summit cairn, sheep, tall pines, birches and boulders.
func _build_landmarks() -> void:
	var b := WorldBatch.new()
	var stone := Color(0.60, 0.59, 0.55)
	# Boathouse with its slip, facing the cove
	var hx := -18.9
	var hz := 0.1
	var hut := Transform3D(Basis(Vector3.UP, 0.35), Vector3(hx, maxf(Ground.surface_at(hx, hz), 0.4) - 0.1, hz))
	b.box(Vector3(2.3, 0.35, 1.9), hut.translated_local(Vector3(0.0, 0.1, 0.0)), stone)
	b.box(Vector3(2.1, 1.35, 1.7), hut.translated_local(Vector3(0.0, 0.92, 0.0)), HarborArt.SHED_RED)
	b.gable(2.1, 1.7, 0.95, hut.translated_local(Vector3(0.0, 1.58, 0.0)), HarborArt.ROOF_DARK, HarborArt.SHED_RED, HarborArt.CREAM)
	for cx: float in [-1.05, 1.05]:
		for cz: float in [-0.85, 0.85]:
			b.box(Vector3(0.11, 1.36, 0.11), hut.translated_local(Vector3(cx, 0.92, cz)), HarborArt.CREAM)
	b.box(Vector3(0.06, 1.05, 0.95), hut.translated_local(Vector3(1.07, 0.8, 0.0)), HarborArt.TIMBER_DARK)
	for wz: float in [-0.52, 0.52]:
		b.box(Vector3(0.09, 1.15, 0.08), hut.translated_local(Vector3(1.08, 0.82, wz)), HarborArt.CREAM)
	b.box(Vector3(0.09, 0.09, 1.12), hut.translated_local(Vector3(1.08, 1.38, 0.0)), HarborArt.CREAM)
	b.box(Vector3(0.5, 0.42, 0.06), hut.translated_local(Vector3(0.0, 1.0, 0.86)), HarborArt.CREAM)
	b.box(Vector3(0.38, 0.3, 0.08), hut.translated_local(Vector3(0.0, 1.0, 0.87)), Color(0.24, 0.31, 0.35))
	# Summit cairn
	var top := Vector3(-10.6, Ground.surface_at(-10.6, -25.4), -25.4)
	for i in 5:
		var r := 0.62 - float(i) * 0.11
		b.cyl(r, r * 0.86, 0.3, Transform3D(Basis(Vector3.UP, float(i) * 0.7), top + Vector3(0.0, float(i) * 0.28, 0.0)), stone.darkened(_hash(float(i), 2.0) * 0.2), 7)
	for spec: Array in [[-14.6, -11.6, 0.4], [-15.8, -12.4, 2.2], [-17.0, -11.4, 1.2], [-19.4, -7.0, 3.4], [-20.4, -3.4, 5.0], [15.2, -14.6, 2.6], [16.2, -15.6, 0.9]]:
		var sx := float(spec[0])
		var sz := float(spec[1])
		_sheep(b, Transform3D(Basis(Vector3.UP, float(spec[2])), Vector3(sx, Ground.surface_at(sx, sz), sz)))
	# Focal Kenney nature-kit models on the skyline and the headlands (CC0)
	for spec: Array in [["tree_pineDefaultA", 3.2, -8.6, -21.9, 0.4], ["tree_pineDefaultA", 3.5, 5.3, -22.0, 2.1], ["tree_pineRoundA", 3.0, 11.3, -21.3, 1.2], ["tree_pineDefaultA", 3.1, -11.9, -21.6, 4.0],
			["rock_largeA", 1.7, 17.2, -7.6, 0.7], ["rock_largeB", 1.5, 16.9, -4.6, 2.2], ["stone_tallA", 1.25, 17.0, -6.1, 0.3], ["rock_smallA", 2.0, 14.0, -1.2, 1.1],
			["rock_largeA", 1.4, -18.6, -2.6, 1.9], ["log_stack", 1.9, -16.3, -4.4, 0.6], ["rock_smallC", 2.2, 11.6, -3.9, 0.4], ["rock_smallA", 1.9, -11.8, -3.2, 2.5]]:
		var mx := float(spec[2])
		var mz := float(spec[3])
		b.model("nature-kit", str(spec[0]), float(spec[1]), Vector3(mx, maxf(Ground.surface_at(mx, mz), 0.0) - 0.08, mz), float(spec[4]), _natural)
	# Birches soften the edge of the town; their own mesh, as they turn with the season
	var birches := WorldBatch.new()
	for spec: Array in [[-13.6, -12.6, 1.0], [-14.2, -15.4, 1.2], [13.6, -13.4, 1.1], [13.2, -16.6, 0.95], [-13.4, -19.2, 1.05], [2.2, -21.8, 1.1], [15.5, -11.6, 0.9]]:
		_birch(birches, float(spec[0]), float(spec[1]), float(spec[2]))
	add_child(b.node("HillLife", HarborArt.batch_material(0.94), true))
	add_child(birches.node("Birches", HarborArt.batch_material(0.94), true))


## Kenney's nature palette moved onto ours: brown rock to granite, teal to moss.
static func _natural(c: Color) -> Color:
	if c.g > c.r and c.g >= c.b * 0.92:
		return Color(0.24, 0.39, 0.28).lerp(Color(0.44, 0.55, 0.33), clampf(c.get_luminance() * 1.3 - 0.2, 0.0, 1.0))
	if c.r - c.b > 0.12 and c.r > 0.62 and c.g < 0.62:
		return Color(0.60, 0.58, 0.54).lerp(Color(0.52, 0.51, 0.49), c.b) # rock faces
	return c


func _birch(b: WorldBatch, x: float, z: float, s: float) -> void:
	if not Ground.is_open_ground(x, z, 0.3):
		return
	var foot := Vector3(x, Ground.surface_at(x, z) - 0.06, z)
	var lean := Vector3((_hash(x, z) - 0.5) * 0.3, 1.75 * s, (_hash(z, x) - 0.5) * 0.3)
	b.pipe(foot, foot + lean, 0.065 * s, Color(0.90, 0.88, 0.82), 6)
	for k in 4:
		b.box(Vector3(0.14, 0.035, 0.14) * s, Transform3D(Basis.IDENTITY, foot + lean * (0.2 + 0.17 * float(k))), Color(0.30, 0.28, 0.27))
	var leaf := Color(0.55, 0.66, 0.34).lerp(Color(0.70, 0.70, 0.36), _hash(x, 3.0))
	for spec: Array in [[Vector3(0, 0.25, 0), 0.62], [Vector3(0.38, -0.12, 0.12), 0.42], [Vector3(-0.32, -0.05, -0.2), 0.46], [Vector3(0.02, 0.72, 0.05), 0.40]]:
		var r := float(spec[1]) * s
		b.blob(Vector3(r, r * 0.86, r), Transform3D(Basis(Vector3.UP, r * 9.0), foot + lean + (spec[0] as Vector3) * s), leaf.lightened(r * 0.06), 7, 5)


func _sheep(b: WorldBatch, xf: Transform3D) -> void:
	var wool := HarborArt.CREAM.darkened(_hash(xf.origin.x, xf.origin.z) * 0.1)
	var face := Color(0.27, 0.23, 0.22)
	var lying := Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(-0.3, 0.36, 0.0))
	b.cyl(0.14, 0.24, 0.18, xf * lying, wool, 7)
	b.cyl(0.24, 0.13, 0.42, xf * lying.translated_local(Vector3(0.0, 0.18, 0.0)), wool, 7)
	b.box(Vector3(0.2, 0.14, 0.13), xf * Transform3D(Basis(Vector3.BACK, -0.5), Vector3(0.36, 0.46, 0.0)), face)
	for x: float in [-0.16, 0.16]:
		b.box(Vector3(0.05, 0.22, 0.22), xf.translated_local(Vector3(x, 0.1, 0.0)), face)

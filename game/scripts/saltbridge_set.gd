class_name SaltbridgeSet
extends BranchSet
## Saltbridge, the first branch harbor (M16): a mainland coast town on a stone quay.
## West of the working deck an old stone-and-timber bridge crosses the river mouth to a
## gate tower; behind the plots stand the town hall clock, the brick cannery with its
## saw-tooth roof, and rows of narrow townhouses climbing into wooded hills.
## Almost everything is flattened into a few vertex-colour meshes by Batch; repeated
## pieces (paving, planks, trees, props) are MultiMeshes. land_sdf() is shared with
## tools/bake_saltbridge_mask.gd so the shoreline foam matches the geometry.

const IslandSetScript := preload("res://scripts/island_set.gd")
const MASK_BOUNDS := Vector4(-64.0, -64.0, 128.0, 128.0)
const MASK_FADE: float = 12.0
## Paved town quay behind the deck, and the bridge landing beside it (x, z, w, d).
const TOWN_QUAY := Rect2(-9.6, -14.6, 27.0, 10.2)
const LANDING := Rect2(-9.6, -4.4, 2.0, 3.8)
const WEST_LANDING := Rect2(-21.4, -4.7, 2.7, 3.8)
const FERRY_STAGE := Rect2(12.5, -4.4, 2.3, 5.2)
const BERTH_JETTY := Rect2(-7.3, 2.6, 1.3, 3.1)
const TIER2_JETTY := Rect2(6.4, 2.75, 4.4, 1.15)
const BRIDGE_X0: float = -18.7
const BRIDGE_X1: float = -9.5
const BRIDGE_Z0: float = -3.9
const BRIDGE_Z1: float = -1.7
## Bridge arches: centre x, half span, rise above the springing line.
const ARCHES: Array[Vector3] = [Vector3(-17.5, 1.2, 1.08), Vector3(-14.1, 1.5, 1.62), Vector3(-10.7, 1.2, 1.08)]
const SPRING_Y: float = 0.18

const PAVE := Color(0.64, 0.61, 0.55)
const GRANITE := Color(0.66, 0.65, 0.62)
const BRICK := Color(0.62, 0.32, 0.25)
const LEAF := Color(0.31, 0.47, 0.29)
const WALLS: Array[Color] = [
	Color(0.90, 0.85, 0.74), Color(0.66, 0.27, 0.21), Color(0.36, 0.48, 0.53), Color(0.82, 0.63, 0.33),
	Color(0.77, 0.72, 0.62), Color(0.56, 0.62, 0.55), Color(0.79, 0.50, 0.36), Color(0.88, 0.80, 0.66),
]
const ROOFS: Array[Color] = [
	Color(0.24, 0.28, 0.32), Color(0.52, 0.27, 0.20), Color(0.27, 0.35, 0.39), Color(0.45, 0.24, 0.19), Color(0.31, 0.31, 0.33),
]
const DOORS: Array[Color] = [Color(0.24, 0.37, 0.40), Color(0.50, 0.20, 0.17), Color(0.28, 0.38, 0.28), Color(0.33, 0.25, 0.19)]

## Town street lamps (x, ground y, z).
const LAMPS: Array[Vector3] = [
	Vector3(-8.7, 1.0, -9.6), Vector3(-4.6, 1.0, -9.6), Vector3(0.5, 1.0, -9.6), Vector3(15.9, 1.0, -9.2),
	Vector3(-9.1, 1.0, -4.8), Vector3(11.7, 1.0, -4.9), Vector3(-9.1, 1.0, -1.0), Vector3(-21.9, 1.0, -1.2),
]


## Flattens transformed primitives into one vertex-colour surface per bucket.
class Batch extends RefCounted:
	class Bucket extends RefCounted:
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var colors := PackedColorArray()

	## Applied to every primitive, so pieces can be authored around their own origin.
	var xf := Transform3D.IDENTITY
	var _buckets: Dictionary = {}
	var _templates: Dictionary = {}

	func _bucket(key: String) -> Bucket:
		if not _buckets.has(key):
			_buckets[key] = Bucket.new()
		return _buckets[key] as Bucket

	func _template(key: String, mesh: PrimitiveMesh, flat: bool) -> Bucket:
		var arrays := mesh.get_mesh_arrays()
		var sv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var sn: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var si: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var t := Bucket.new()
		for i in range(0, si.size(), 3):
			var a := sv[si[i]]
			var b := sv[si[i + 1]]
			var c := sv[si[i + 2]]
			var n := (c - a).cross(b - a)
			if n.length_squared() < 0.0000001:
				continue
			t.verts.append_array([a, b, c])
			if flat:
				t.normals.append_array([n, n, n])
			else:
				t.normals.append_array([sn[si[i]], sn[si[i + 1]], sn[si[i + 2]]])
		_templates[key] = t
		return t

	func _add(key: String, t: Bucket, local: Transform3D, color: Color) -> void:
		var b := _bucket(key)
		var m := xf * local
		b.verts.append_array(m * t.verts)
		b.normals.append_array(Transform3D(m.basis.inverse().transposed(), Vector3.ZERO) * t.normals)
		var cols := PackedColorArray()
		cols.resize(t.verts.size())
		cols.fill(color)
		b.colors.append_array(cols)

	func box(key: String, size: Vector3, pos: Vector3, color: Color, rot: Vector3 = Vector3.ZERO) -> void:
		var t: Bucket = _templates.get("box")
		if t == null:
			var bm := BoxMesh.new()
			bm.size = Vector3.ONE
			t = _template("box", bm, true)
		_add(key, t, Transform3D(Basis.from_euler(rot) * Basis.from_scale(size), pos), color)

	## Tapered cylinder or cone; `flat` gives faceted sides.
	func cyl(key: String, r_bottom: float, r_top: float, height: float, pos: Vector3, color: Color, sides: int = 8, flat: bool = false, rot: Vector3 = Vector3.ZERO) -> void:
		var ratio := r_top / r_bottom
		var id := "c%d|%.3f|%s" % [sides, ratio, flat]
		var t: Bucket = _templates.get(id)
		if t == null:
			var cm := CylinderMesh.new()
			cm.bottom_radius = 1.0
			cm.top_radius = ratio
			cm.height = 1.0
			cm.radial_segments = sides
			cm.rings = 0
			t = _template(id, cm, flat)
		_add(key, t, Transform3D(Basis.from_euler(rot) * Basis.from_scale(Vector3(r_bottom, height, r_bottom)), pos), color)

	## Triangle in xy extruded along z; apex 0.5 is a gable, 1.0 a saw tooth.
	func prism(key: String, size: Vector3, pos: Vector3, color: Color, apex: float = 0.5, yaw: float = 0.0) -> void:
		var id := "p%.2f" % apex
		var t: Bucket = _templates.get(id)
		if t == null:
			var pm := PrismMesh.new()
			pm.size = Vector3.ONE
			pm.left_to_right = apex
			t = _template(id, pm, true)
		_add(key, t, Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), pos), color)

	## Flat quad a-b-c-d facing `out`.
	func quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, color: Color) -> void:
		var k := _bucket(key)
		var n := (c - a).cross(b - a)
		var order: Array[Vector3] = [a, b, c, a, c, d]
		if n.dot(out) < 0.0:
			order = [a, c, b, a, d, c]
			n = -n
		n = (xf.basis * n).normalized()
		for p in order:
			k.verts.append(xf * p)
			k.normals.append(n)
			k.colors.append(color)

	func mesh(key: String) -> ArrayMesh:
		var b := _bucket(key)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = b.verts
		arrays[Mesh.ARRAY_NORMAL] = b.normals
		arrays[Mesh.ARRAY_COLOR] = b.colors
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return m

	func has(key: String) -> bool:
		return _buckets.has(key)


var _rng := RandomNumberGenerator.new()
var _b: Batch
var _time: float = 0.0
var _wave_mult: float = 1.0
var _lit_mat: StandardMaterial3D
var _dim_mat: StandardMaterial3D
var _plank_xf: Array[Transform3D] = []
var _plank_col: Array[Color] = []
var _pave_xf: Array[Transform3D] = []
var _pave_col: Array[Color] = []
var _pools: Array[Vector3] = []
var _blob_xf: Array[Transform3D] = []
var _bobbers: Array[Dictionary] = []
var _gulls: Array[Dictionary] = []
var _smoke: CPUParticles3D
var _flag: Node3D
var _flag_mat: ShaderMaterial
var _wind := Vector2(0.45, 0.08)
var _tier2: Node3D


func _init() -> void:
	shore_mask_path = "res://assets/textures/shore_mask_saltbridge.png"
	shore_bounds = MASK_BOUNDS
	pan_bounds = Rect2(-12.0, -7.0, 23.0, 13.0)
	landmark = Vector2(-7.5, -5.5)
	# Inset, so no foam slab shows between the finger pier pilings.
	foam_rect_b = Vector4(4.2, 4.4, 0.5, 1.6)


# ------------------------------------------------------------ land shape ----

static func _rect_sdf(x: float, z: float, r: Rect2) -> float:
	var c := r.get_center()
	var d := Vector2(absf(x - c.x), absf(z - c.y)) - r.size * 0.5
	return -(Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length() + minf(maxf(d.x, d.y), 0.0))


static func river_x(z: float) -> float:
	return -14.1 - 8.5 * smoothstep(-6.0, -28.0, z) - 14.0 * smoothstep(-26.0, -64.0, z) + 0.5 * sin(z * 0.33) * smoothstep(-6.0, -14.0, z)


static func river_half(z: float) -> float:
	return lerpf(4.5, 2.3, smoothstep(-3.0, -34.0, z))


## Natural ground only (no quay): positive inside land, in metres.
static func natural_sdf(x: float, z: float) -> float:
	var west := 0.6 + 8.5 * smoothstep(-20.0, -44.0, x) + 0.7 * sin(x * 0.42 + 0.6)
	var east := -5.6 + 12.5 * smoothstep(18.5, 46.0, x) + 0.7 * sin(x * 0.5) * smoothstep(18.0, 22.0, x)
	var coast := lerpf(west, east, smoothstep(-19.0, -9.0, x))
	var a := (coast - z) * 0.86
	var r := (absf(x - river_x(z)) - river_half(z)) * 0.93
	# Smooth minimum rounds the river mouth.
	var h := clampf(0.5 + 0.5 * (r - a) / 1.6, 0.0, 1.0)
	return lerpf(r, a, h) - 1.6 * h * (1.0 - h)


## Land plus stonework, for the shoreline mask.
static func land_sdf(x: float, z: float) -> float:
	var ground := natural_sdf(x, z)
	var stone := -INF
	for r: Rect2 in [TOWN_QUAY, LANDING, WEST_LANDING, DECK_RECT]:
		stone = maxf(stone, _rect_sdf(x, z, r))
	for px: float in [-15.95, -12.25]:
		stone = maxf(stone, _rect_sdf(x, z, Rect2(px - 0.4, BRIDGE_Z0 - 0.4, 0.8, BRIDGE_Z1 - BRIDGE_Z0 + 0.8)))
	# Offshore the two blend smoothly, or the depth colour shows a crease where
	# both shores are equally far away.
	var hard := maxf(ground, stone)
	var soft := hard + 2.5 * log(1.0 + exp(-absf(ground - stone) / 2.5))
	return lerpf(hard, soft, smoothstep(2.0, 6.0, -hard))


static func height_at(x: float, z: float) -> float:
	var sd := natural_sdf(x, z)
	if sd <= 0.0:
		return maxf(-1.4, sd * 0.65)
	var t := clampf(sd / 2.2, 0.0, 1.0)
	var h := 1.0 - (1.0 - t) * (1.0 - t)
	# Terraces of the town, then wooded hills running off into the fog.
	var up := 1.15 * smoothstep(-14.4, -15.6, z) + 1.35 * smoothstep(-19.3, -20.7, z)
	up *= 1.0 - 0.6 * smoothstep(-13.0, -22.0, x)
	var n: float = IslandSetScript._fbm(x * 0.075 + 3.1, z * 0.075 + 8.2)
	up += smoothstep(-25.0, -56.0, z) * (5.0 + 8.0 * n)
	up += smoothstep(-27.0, -52.0, x) * (2.0 + 5.0 * n) + smoothstep(25.0, 50.0, x) * (1.5 + 5.0 * n)
	h += up * smoothstep(0.8, 8.0, sd)
	h += 0.12 * sin(x * 0.6 + 1.0) * sin(z * 0.5) * smoothstep(1.5, 4.0, sd)
	if TOWN_QUAY.grow(-0.05).has_point(Vector2(x, z)):
		return minf(h, 0.55)
	return h


static func bridge_y(x: float) -> float:
	var u := (x + 14.1) / 4.6
	return 1.0 + 1.3 * maxf(0.0, 1.0 - u * u)


# ----------------------------------------------------------------- build ----

func build(p_time_of_day: TimeOfDay) -> void:
	super.build(p_time_of_day)
	_rng.seed = 1816
	_b = Batch.new()
	_lit_mat = _glow_mat(Color(0.86, 0.66, 0.40), Color(1.0, 0.54, 0.20), 0.18, 1.05)
	_dim_mat = _glow_mat(Color(0.42, 0.53, 0.58), Color(0.52, 0.40, 0.34), 0.05, 0.28)
	_build_terrain()
	_build_quay()
	_build_piers()
	_build_bridge()
	_build_gate_tower()
	_build_town_hall()
	_build_cannery()
	_build_houses()
	_build_square()
	_build_crane()
	_build_lamps()
	_build_props()
	_build_trees()
	_build_rocks()
	_flush_batches()
	_build_smoke()
	_build_water_life()
	_build_gulls()
	_build_tier2()
	_b = null
	add_child(SeaBackdrop.harbor_ring("saltbridge"))
	apply_tier(1, false)


func apply_tier(tier: int, animate: bool = true) -> void:
	if _tier2 == null:
		return
	var was := _tier2.visible
	_tier2.visible = tier >= 2
	if _tier2.visible and not was and animate and is_inside_tree():
		HarborArt.pop_in(_tier2)


func set_weather_wind(wind: Vector2, wave_height: float = 0.07) -> void:
	_wind = wind
	_wave_mult = clampf(wave_height / 0.07, 0.65, 2.8)
	if _flag_mat != null:
		_flag_mat.set_shader_parameter("wind_strength", clampf(wind.length(), 0.2, 3.5))
	if _smoke != null:
		_smoke.gravity = Vector3(wind.x, 0.12, wind.y).limit_length(2.0) * 0.55


func _process(real_delta: float) -> void:
	var delta := WorldTime.scaled(real_delta)
	_time += delta
	for b in _bobbers:
		var n: Node3D = b["node"]
		var ph: float = b["phase"]
		var roll: float = b["roll"]
		n.position.y = float(b["base_y"]) + sin(_time * 1.6 + ph) * float(b["amp"]) * _wave_mult
		n.rotation.z = sin(_time * 1.25 + ph) * roll * _wave_mult
		n.rotation.x = cos(_time * 1.05 + ph) * roll * 0.7 * _wave_mult
	for g in _gulls:
		var node: Node3D = g["node"]
		var speed: float = g["speed"]
		var phase: float = g["phase"]
		var a := _time * speed + phase
		var c: Vector3 = g["center"]
		var r: float = g["radius"]
		node.position = c + Vector3(cos(a) * r, sin(a * 2.0) * 0.35, sin(a) * r)
		node.rotation.y = -a + (PI if speed < 0.0 else 0.0)
		node.rotation.z = sin(a) * 0.25 * signf(speed)
		var glide := 0.5 + 0.5 * sin(_time * 0.6 + phase)
		var wing := sin(_time * 9.0 + phase * 3.0) * 0.55 * (1.0 - glide * 0.8)
		(g["wing_l"] as Node3D).rotation.z = wing
		(g["wing_r"] as Node3D).rotation.z = -wing
	if _flag != null:
		_flag.rotation.y = atan2(-_wind.y, _wind.x) + sin(_time * 2.4) * 0.16


# --------------------------------------------------------------- helpers ----

func _glow_mat(albedo: Color, emission: Color, day: float, night: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = 0.4
	m.metallic_specular = 0.2
	m.emission_enabled = true
	m.emission = emission
	m.emission_energy_multiplier = day
	if time_of_day != null:
		time_of_day.register_glow_material(m, day, night)
	return m


func _vc_mat(roughness: float = 0.92) -> StandardMaterial3D:
	return HarborArt.batch_material(roughness)


## Vertex colour times a world-projected tile, so stonework needs no UVs.
func _tile_mat(texture: String, scale_f: float) -> StandardMaterial3D:
	var m := _vc_mat(0.94)
	m.albedo_texture = load("res://assets/textures/%s.png" % texture) as Texture2D
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_triplanar_sharpness = 8.0
	m.uv1_scale = Vector3.ONE * scale_f
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _add_mesh(parent: Node3D, node_name: String, mesh: Mesh, material: Material, shadow: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## `material` null keeps the mesh's own surface materials (Kenney models).
func _add_mmi(parent: Node3D, node_name: String, mesh: Mesh, xforms: Array[Transform3D], colors: Array[Color], material: Material, shadow: bool = false) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)


func _unit_box() -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	return bm


## Many copies of one Kenney model as MultiMeshes (one per mesh in the model).
func _model_mmi(kit: String, model_name: String, xforms: Array[Transform3D]) -> void:
	var src := HarborArt.model(kit, model_name)
	for found in src.find_children("*", "MeshInstance3D", true, false):
		var mi := found as MeshInstance3D
		var local := mi.transform
		var p := mi.get_parent()
		while p != null and p != src:
			local = (p as Node3D).transform * local
			p = p.get_parent()
		var placed: Array[Transform3D] = []
		for t in xforms:
			placed.append(t * local)
		_add_mmi(self, "Props_" + model_name, mi.mesh, placed, [], null)
	src.free()


func _at(pos: Vector3, yaw: float = 0.0, s: float = 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), pos)


func _plank_color() -> Color:
	var c := HarborArt.TIMBER.lerp(HarborArt.TIMBER_LIGHT, _rng.randf_range(0.0, 0.8))
	return c.lerp(Color(0.52, 0.50, 0.46), _rng.randf_range(0.0, 0.35)).darkened(_rng.randf_range(0.0, 0.12))


## Timber decking over dark bearers with pilings; `top` is the walking height.
func _timber_deck(r: Rect2, top: float, along_x: bool, xforms: Array[Transform3D], colors: Array[Color], pile_step: float = 1.5) -> void:
	var span := r.size.y if along_x else r.size.x
	var count := maxi(1, roundi(span / 0.40))
	var pitch := span / float(count)
	for i in count:
		var o := (float(i) + 0.5) * pitch
		var length := (r.size.x if along_x else r.size.y) + _rng.randf_range(0.0, 0.08)
		var c := Vector3(r.get_center().x, top - 0.05 - _rng.randf_range(0.0, 0.012), r.position.y + o)
		var s := Vector3(length, 0.1, pitch - 0.035)
		if not along_x:
			c = Vector3(r.position.x + o, c.y, r.get_center().y)
			s = Vector3(pitch - 0.035, 0.1, length)
		xforms.append(Transform3D(Basis.from_scale(s), c))
		colors.append(_plank_color())
	var mid := r.get_center()
	_b.box("trim", Vector3(r.size.x - 0.12, 0.2, r.size.y - 0.12), Vector3(mid.x, top - 0.2, mid.y), HarborArt.TIMBER_DARK)
	var lengthwise := r.size.x if along_x else r.size.y
	var piles := maxi(1, roundi(lengthwise / pile_step))
	for i in piles + 1:
		var f := float(i) / float(piles)
		for side: float in [0.0, 1.0]:
			var p := Vector2(lerpf(r.position.x + 0.1, r.end.x - 0.1, f), lerpf(r.position.y, r.end.y, side))
			if not along_x:
				p = Vector2(lerpf(r.position.x, r.end.x, side), lerpf(r.position.y + 0.1, r.end.y - 0.1, f))
			_b.cyl("trim", 0.13, 0.12, top + 1.5, Vector3(p.x, (top - 1.34) * 0.5, p.y), HarborArt.PILING, 8)
			_b.cyl("trim", 0.15, 0.15, 0.34, Vector3(p.x, 0.03, p.y), Color(0.20, 0.27, 0.20), 8)
			_b.cyl("trim", 0.14, 0.11, 0.05, Vector3(p.x, top + 0.175, p.y), HarborArt.TIMBER_LIGHT.darkened(0.2), 8)


## Two roof slabs with overhang, a wall-coloured gable, bargeboards and ridge cap.
## The ridge runs along local z before `yaw`.
func _gable(center: Vector3, span: float, length: float, rise: float, yaw: float, roof: Color, wall: Color, wall_key: String = "mass", over: float = 0.16) -> void:
	var keep := _b.xf
	_b.xf = keep * Transform3D(Basis(Vector3.UP, yaw), center)
	var k := rise / (span * 0.5)
	var ang := atan(k)
	var half := span * 0.5 + over
	var slope := half / cos(ang)
	var t := 0.11
	_b.prism(wall_key, Vector3(span, rise, length), Vector3(0, rise * 0.5, 0), wall)
	for s: float in [-1.0, 1.0]:
		var c := Vector3(s * half * 0.5, rise - k * half * 0.5, 0) + Vector3(s * sin(ang), cos(ang), 0) * t * 0.5
		_b.box("mass", Vector3(slope, t, length + over * 2.0), c, roof, Vector3(0, 0, -s * ang))
		for e: float in [-1.0, 1.0]:
			_b.box("trim", Vector3(slope, 0.13, 0.05), c + Vector3(0, -0.05, e * (length * 0.5 + over + 0.012)), HarborArt.CREAM.darkened(0.04), Vector3(0, 0, -s * ang))
	_b.box("trim", Vector3(0.17, 0.1, length + over * 2.0 + 0.08), Vector3(0, rise + 0.12, 0), roof.darkened(0.22))
	_b.xf = keep


## Framed window with a cross bar and sill on a wall facing `yaw` (0 = +z).
func _window(pos: Vector3, w: float, h: float, yaw: float, shutter: Color = Color(0, 0, 0, 0), frame: Color = HarborArt.CREAM) -> void:
	var keep := _b.xf
	_b.xf = keep * Transform3D(Basis(Vector3.UP, yaw), pos)
	_b.box("trim", Vector3(w + 0.13, h + 0.13, 0.06), Vector3.ZERO, frame)
	_b.box("lit" if _rng.randf() < 0.66 else "dim", Vector3(w, h, 0.05), Vector3(0, 0, 0.02), Color.WHITE)
	_b.box("trim", Vector3(0.035, h, 0.02), Vector3(0, 0, 0.05), frame)
	_b.box("trim", Vector3(w, 0.035, 0.02), Vector3(0, h * 0.12, 0.05), frame)
	_b.box("trim", Vector3(w + 0.2, 0.05, 0.12), Vector3(0, -h * 0.5 - 0.08, 0.04), frame.darkened(0.08))
	if shutter.a > 0.0:
		for s: float in [-1.0, 1.0]:
			_b.box("trim", Vector3(0.13, h + 0.06, 0.04), Vector3(s * (w * 0.5 + 0.14), 0, 0.03), shutter)
	_b.xf = keep


# --------------------------------------------------------------- terrain ----

func _axis(from: float, to: float, fine_from: float, fine_to: float) -> Array[float]:
	var out: Array[float] = []
	var v := from
	while v < to:
		out.append(v)
		v += 0.8 if v >= fine_from and v < fine_to else 2.2
	out.append(to)
	return out


func _build_terrain() -> void:
	var xs := _axis(-68.0, 68.0, -33.0, 30.0)
	var zs := _axis(-66.0, 13.0, -28.0, 13.0)
	var cols := xs.size()
	var rows := zs.size()
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for z in zs:
		for x in xs:
			var y := height_at(x, z)
			var n := Vector3(height_at(x - 0.5, z) - height_at(x + 0.5, z), 1.0, height_at(x, z - 0.5) - height_at(x, z + 0.5)).normalized()
			verts.append(Vector3(x, y, z))
			normals.append(n.lerp(Vector3.UP, 0.25).normalized())
			colors.append(_ground_color(x, y, z, n.y))
	var indices := PackedInt32Array()
	for j in rows - 1:
		for i in cols - 1:
			var a := j * cols + i
			if verts[a].y <= -1.39 and verts[a + 1].y <= -1.39 and verts[a + cols].y <= -1.39 and verts[a + cols + 1].y <= -1.39:
				continue
			indices.append_array([a, a + 1, a + cols, a + 1, a + cols + 1, a + cols])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_add_mesh(self, "Mainland", mesh, _vc_mat(0.95), false)


## 0 on a street centre line, growing outwards (metres).
func _road_dist(x: float, z: float) -> float:
	var d := 99.0
	if x > -13.0 and x < 24.0:
		d = minf(absf(z + 15.1), absf(z + 19.9))
	if x < -20.0:
		d = minf(d, absf(z - (-2.9 - 4.0 * smoothstep(-21.0, -44.0, x) + 0.8 * sin((x + 21.0) * 0.22))))
	return d


func _ground_color(x: float, y: float, z: float, ny: float) -> Color:
	var macro: float = IslandSetScript._fbm(x * 0.13 + 4.1, z * 0.13 + 1.9)
	var micro: float = IslandSetScript._vnoise(x * 0.45 + 12.3, z * 0.45 + 6.7)
	var col := Color(0.38, 0.50, 0.30).lerp(Color(0.50, 0.60, 0.36), smoothstep(0.25, 0.75, macro))
	col = col.lerp(Color(0.60, 0.62, 0.38), smoothstep(0.55, 0.95, micro) * 0.35)
	col = col.lerp(Color(0.33, 0.45, 0.31), smoothstep(-24.0, -46.0, z) * 0.55)
	col = col.lerp(Color(0.66, 0.60, 0.48).lerp(Color(0.60, 0.56, 0.48), micro), 1.0 - smoothstep(0.55, 1.15, _road_dist(x, z)))
	var sand := Color(0.80, 0.73, 0.57).lerp(Color(0.68, 0.64, 0.54), micro)
	col = col.lerp(sand, 1.0 - smoothstep(0.55, 0.92, y))
	col = col.lerp(Color(0.52, 0.49, 0.41), 1.0 - smoothstep(0.05, 0.32, y))
	col = col.lerp(Color(0.57, 0.56, 0.52), (1.0 - smoothstep(0.60, 0.82, ny)) * 0.8)
	return col.lerp(Color(0.26, 0.38, 0.39), clampf(-y * 1.6, 0.0, 0.8))


# ------------------------------------------------------------------ quay ----

func _stone_block(r: Rect2, top: float) -> void:
	var c := r.get_center()
	_b.box("stone", Vector3(r.size.x, top + 1.6, r.size.y), Vector3(c.x, (top - 1.6) * 0.5, c.y), Color(0.88, 0.85, 0.80))


func _pave(r: Rect2, row_d: float, tint: Color) -> void:
	var rows := maxi(1, roundi(r.size.y / row_d))
	var d := r.size.y / float(rows)
	for j in rows:
		var x := r.position.x
		while x < r.end.x - 0.01:
			var w := _rng.randf_range(0.75, 1.25)
			if r.end.x - x - w < 0.55:
				w = r.end.x - x
			var y := 0.93 - _rng.randf_range(0.004, 0.018)
			_pave_xf.append(Transform3D(Basis.from_scale(Vector3(w - 0.035, 0.14, d - 0.035)), Vector3(x + w * 0.5, y, r.position.y + (float(j) + 0.5) * d)))
			var shade := _rng.randf()
			_pave_col.append(tint.darkened(shade * 0.13).lerp(Color(0.62, 0.65, 0.66), _rng.randf() * 0.30))
			x += w


## Granite edge stones from a to b (xz), and a weed line at the water.
func _coping(a: Vector2, b: Vector2, weed_out: Vector2) -> void:
	var length := a.distance_to(b)
	var count := maxi(1, roundi(length / 1.05))
	var dir := (b - a) / length
	var yaw := atan2(-dir.y, dir.x)
	for i in count:
		var p := a + dir * (float(i) + 0.5) * length / float(count)
		var s := Vector3(length / float(count) - 0.03, 0.2, 0.42)
		_pave_xf.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(s), Vector3(p.x - weed_out.x * 0.13, 0.90, p.y - weed_out.y * 0.13)))
		_pave_col.append(GRANITE.lightened(0.10 + _rng.randf() * 0.10))
	var m := (a + b) * 0.5
	_b.box("trim", Vector3(length, 0.26, 0.05), Vector3(m.x + weed_out.x * 0.02, 0.04, m.y + weed_out.y * 0.02), Color(0.25, 0.32, 0.24), Vector3(0, yaw, 0))
	_b.box("brick", Vector3(length, 0.24, 0.05), Vector3(m.x + weed_out.x * 0.02, 0.62, m.y + weed_out.y * 0.02), Color(0.92, 0.86, 0.82), Vector3(0, yaw, 0))


func _build_quay() -> void:
	_stone_block(DECK_RECT, 0.86)
	_stone_block(TOWN_QUAY, 0.86)
	_stone_block(LANDING, 0.86)
	_stone_block(WEST_LANDING, 0.86)
	_pave(DECK_RECT, 0.62, Color(0.68, 0.64, 0.56))
	_pave(TOWN_QUAY, 0.68, PAVE)
	_pave(LANDING, 0.64, PAVE)
	_pave(WEST_LANDING, 0.64, PAVE)
	var d := DECK_RECT
	var south := Vector2(0, 1)
	var east := Vector2(1, 0)
	_coping(Vector2(d.position.x, d.end.y), d.end, south)
	_coping(d.end, Vector2(d.end.x, d.position.y), east)
	_coping(Vector2(d.position.x, LANDING.end.y), Vector2(d.position.x, d.end.y), -east)
	_coping(Vector2(LANDING.position.x, LANDING.end.y), Vector2(d.position.x, LANDING.end.y), south)
	_coping(Vector2(d.end.x, d.position.y), Vector2(TOWN_QUAY.end.x, d.position.y), south)
	_coping(Vector2(TOWN_QUAY.position.x, TOWN_QUAY.position.y), Vector2(TOWN_QUAY.position.x, BRIDGE_Z0 - 0.2), -east)
	_coping(Vector2(TOWN_QUAY.end.x, TOWN_QUAY.end.y), Vector2(TOWN_QUAY.end.x, TOWN_QUAY.position.y), east)
	# Fender posts, bollards and iron ladders along the working edge.
	for x: float in [-4.9, -3.0, -1.1, 0.9, 7.0]:
		_b.box("trim", Vector3(0.2, 1.5, 0.16), Vector3(x, 0.18, d.end.y + 0.1), HarborArt.PILING)
	for x: float in [8.6, 10.4, 15.9]:
		_b.box("trim", Vector3(0.2, 1.5, 0.16), Vector3(x, 0.18, d.position.y + 0.1), HarborArt.PILING)
	for p: Vector2 in [Vector2(-4.4, 2.33), Vector2(-1.8, 2.33), Vector2(7.3, -0.6), Vector2(9.4, -4.75), Vector2(16.4, -4.75)]:
		_bollard(Vector3(p.x, 1.0, p.y))
	for x: float in [0.0, 11.0]:
		var z := d.end.y + 0.12 if x < 5.0 else d.position.y + 0.12
		for s: float in [-0.17, 0.17]:
			_b.box("trim", Vector3(0.05, 1.7, 0.05), Vector3(x + s, 0.35, z), HarborArt.IRON)
		for i in 5:
			_b.box("trim", Vector3(0.34, 0.04, 0.04), Vector3(x, -0.2 + float(i) * 0.27, z), HarborArt.IRON)


func _bollard(p: Vector3) -> void:
	_b.cyl("trim", 0.16, 0.12, 0.34, p + Vector3(0, 0.17, 0), HarborArt.IRON, 10)
	_b.cyl("trim", 0.19, 0.17, 0.09, p + Vector3(0, 0.37, 0), HarborArt.IRON.lightened(0.06), 10)
	_b.cyl("trim", 0.17, 0.17, 0.09, p + Vector3(0, 0.15, 0), HarborArt.ROPE, 10)


func _build_piers() -> void:
	_timber_deck(FINGER_RECT, FINGER_Y, false, _plank_xf, _plank_col)
	_timber_deck(BERTH_JETTY, 0.72, true, _plank_xf, _plank_col)
	_timber_deck(FERRY_STAGE, 0.78, true, _plank_xf, _plank_col)
	# Rope rails on both sides of the finger pier; its sea end stays open for the angler.
	for x: float in [FINGER_RECT.position.x + 0.1, FINGER_RECT.end.x - 0.1]:
		for i in 4:
			_b.box("trim", Vector3(0.11, 0.7, 0.11), Vector3(x, FINGER_Y + 0.33, 3.15 + float(i) * 1.12), HarborArt.TIMBER_DARK)
		_b.box("trim", Vector3(0.04, 0.04, 3.36), Vector3(x, FINGER_Y + 0.58, 4.83), HarborArt.ROPE)
	# Ferry landing: cream rails, a small timber portal and a fare board.
	var f := FERRY_STAGE
	for x: float in [f.position.x + 0.06, f.end.x - 0.06]:
		for i in 4:
			_b.box("trim", Vector3(0.08, 0.72, 0.08), Vector3(x, 1.14, -3.9 + float(i) * 1.3), HarborArt.CREAM)
		_b.box("trim", Vector3(0.07, 0.06, 4.0), Vector3(x, 1.48, -1.95), HarborArt.CREAM)
		_b.box("trim", Vector3(0.14, 2.0, 0.14), Vector3(x, 1.78, 0.3), HarborArt.SHED_RED)
	_b.box("trim", Vector3(f.size.x + 0.3, 0.42, 0.12), Vector3(f.get_center().x, 2.72, 0.3), HarborArt.CREAM)
	_gable(Vector3(f.get_center().x, 2.93, 0.3), 0.55, f.size.x + 0.3, 0.26, PI * 0.5, ROOFS[0], HarborArt.CREAM, "mass", 0.1)
	_sign("FERRY", Vector3(f.get_center().x, 2.72, 0.37), 0.0, 0.0052, f.size.x + 0.3)
	_bollard(Vector3(f.position.x + 0.35, 0.78, 0.45))
	_bollard(Vector3(f.end.x - 0.35, 0.78, 0.45))


func _sign(text: String, pos: Vector3, yaw: float, pixel: float, board_width: float) -> void:
	var l := SignLabel.make(text, 64, pixel, board_width)
	l.shaded = true
	l.double_sided = false
	l.position = pos
	l.rotation.y = yaw
	add_child(l)


# ---------------------------------------------------------------- bridge ----

func _build_bridge() -> void:
	var stone := Color(1.0, 0.95, 0.86)
	var zs: Array[float] = [BRIDGE_Z0, BRIDGE_Z1]
	var mid_z := (BRIDGE_Z0 + BRIDGE_Z1) * 0.5
	var width := BRIDGE_Z1 - BRIDGE_Z0
	var steps := 12
	for arch in ARCHES:
		for i in steps:
			# Cosine spacing keeps the arch smooth near its springing.
			var x0 := arch.x - cos(PI * float(i) / float(steps)) * arch.y
			var x1 := arch.x - cos(PI * float(i + 1) / float(steps)) * arch.y
			var y0 := SPRING_Y + arch.z * sin(PI * float(i) / float(steps))
			var y1 := SPRING_Y + arch.z * sin(PI * float(i + 1) / float(steps))
			for z in zs:
				var out := Vector3(0, 0, -1.0 if z < mid_z else 1.0)
				_b.quad("stone", Vector3(x0, y0, z), Vector3(x1, y1, z), Vector3(x1, bridge_y(x1), z), Vector3(x0, bridge_y(x0), z), out, stone)
				# Voussoir ring standing slightly proud of the wall.
				var m := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, z + out.z * 0.03)
				var ang := atan2(y1 - y0, x1 - x0)
				var seg := Vector2(x1 - x0, y1 - y0).length()
				m += Vector3(-sin(ang), cos(ang), 0) * 0.12
				_b.box("mass", Vector3(seg * 1.02, 0.26, 0.12), m, GRANITE.lightened(0.16 if i % 2 == 0 else 0.06), Vector3(0, 0, ang))
			_b.quad("stone", Vector3(x0, y0, BRIDGE_Z0), Vector3(x1, y1, BRIDGE_Z0), Vector3(x1, y1, BRIDGE_Z1), Vector3(x0, y0, BRIDGE_Z1), Vector3((arch.x - x0), -1.0, 0), stone.darkened(0.25))
	for r: Vector2 in [Vector2(-16.3, -15.6), Vector2(-12.6, -11.9)]:
		var cx := (r.x + r.y) * 0.5
		_b.box("stone", Vector3(r.y - r.x, SPRING_Y + 1.6, width), Vector3(cx, (SPRING_Y - 1.6) * 0.5, mid_z), stone)
		for z in zs:
			var out := Vector3(0, 0, -1.0 if z < mid_z else 1.0)
			_b.quad("stone", Vector3(r.x, SPRING_Y, z), Vector3(r.y, SPRING_Y, z), Vector3(r.y, bridge_y(r.y), z), Vector3(r.x, bridge_y(r.x), z), out, stone)
			# Pointed cutwater with a sloped cap.
			_b.cyl("stone", 0.52, 0.52, 1.95, Vector3(cx, -0.43, z), stone, 6, true)
			_b.cyl("mass", 0.60, 0.60, 0.14, Vector3(cx, 0.58, z), GRANITE.lightened(0.14), 6, true)
			_b.cyl("mass", 0.52, 0.05, 0.5, Vector3(cx, 0.88, z), GRANITE.lightened(0.04), 6, true)
	# Timber roadway, kerbs, posts and handrail following the curve.
	var n := 30
	for i in n:
		var x0 := lerpf(BRIDGE_X0, BRIDGE_X1, float(i) / float(n))
		var x1 := lerpf(BRIDGE_X0, BRIDGE_X1, float(i + 1) / float(n))
		var a := Vector3(x0, bridge_y(x0), 0)
		var b := Vector3(x1, bridge_y(x1), 0)
		var ang := atan2(b.y - a.y, b.x - a.x)
		var c := (a + b) * 0.5
		var seg := a.distance_to(b)
		_plank_xf.append(Transform3D(Basis(Vector3.BACK, ang) * Basis.from_scale(Vector3(seg - 0.025, 0.1, width + 0.16)), Vector3(c.x, c.y + 0.02, mid_z)))
		_plank_col.append(_plank_color())
		for z in zs:
			var side := -1.0 if z < mid_z else 1.0
			_b.box("mass", Vector3(seg * 1.03, 0.16, 0.2), Vector3(c.x, c.y + 0.12, z + side * 0.02), HarborArt.TIMBER, Vector3(0, 0, ang))
			_b.box("trim", Vector3(seg * 1.03, 0.09, 0.13), Vector3(c.x, c.y + 0.82, z), HarborArt.TIMBER_LIGHT.darkened(0.08), Vector3(0, 0, ang))
			_b.box("trim", Vector3(seg * 1.03, 0.06, 0.07), Vector3(c.x, c.y + 0.5, z), HarborArt.TIMBER, Vector3(0, 0, ang))
			if i % 3 == 0:
				_b.box("mass", Vector3(0.13, 0.86, 0.13), Vector3(a.x + 0.06, a.y + 0.44, z), HarborArt.TIMBER_DARK.lightened(0.1))
	# Stone newels where the bridge lands.
	for x: float in [BRIDGE_X0 + 0.02, BRIDGE_X1 + 0.05]:
		for z in zs:
			_b.box("mass", Vector3(0.42, 1.1, 0.42), Vector3(x, 1.5, z), GRANITE)
			_b.box("mass", Vector3(0.54, 0.12, 0.54), Vector3(x, 2.08, z), GRANITE.lightened(0.14))
	# Lanterns over the piers and the crown.
	for x: float in [-15.95, -14.1, -12.25]:
		var z := BRIDGE_Z0 if x == -14.1 else BRIDGE_Z1
		_lamp(Vector3(x, bridge_y(x) + 0.1, z), 1.7, false)
	_light(Vector3(-14.1, 3.7, mid_z + 0.4), 1.5, 7.5)


## Old toll gate at the far end of the bridge: arch, watch room and steep slate roof.
func _build_gate_tower() -> void:
	var keep := _b.xf
	_b.xf = Transform3D(Basis.IDENTITY, Vector3(-20.1, 1.0, -2.8))
	var stone := Color(1.0, 0.94, 0.84)
	for s: float in [-1.0, 1.0]:
		_b.box("stone", Vector3(1.7, 2.2, 0.62), Vector3(0, 1.1, s * 1.42), stone)
		_b.box("mass", Vector3(1.86, 0.22, 0.76), Vector3(0, 0.11, s * 1.42), GRANITE.darkened(0.06))
		_b.box("mass", Vector3(1.8, 0.4, 0.1), Vector3(0, 1.98, s * 1.02), HarborArt.TIMBER_DARK, Vector3(s * 0.7, 0, 0))
	_b.box("mass", Vector3(1.9, 0.2, 3.66), Vector3(0, 2.28, 0), GRANITE.lightened(0.1))
	_b.box("mass", Vector3(1.6, 1.35, 3.3), Vector3(0, 3.05, 0), Color(0.88, 0.82, 0.70))
	for x: float in [-0.78, 0.78]:
		for z: float in [-1.62, -0.55, 0.55, 1.62]:
			_b.box("trim", Vector3(0.12, 1.35, 0.12), Vector3(x, 3.05, z), HarborArt.TIMBER_DARK.lightened(0.06))
		_b.box("trim", Vector3(0.12, 0.11, 3.3), Vector3(x, 3.68, 0), HarborArt.TIMBER_DARK.lightened(0.06))
	for z: float in [-1.08, 0.0, 1.08]:
		_window(Vector3(0.81, 3.1, z), 0.5, 0.62, PI * 0.5)
		_window(Vector3(-0.81, 3.1, z), 0.5, 0.62, -PI * 0.5)
	_window(Vector3(0, 3.1, 1.66), 0.6, 0.62, 0.0)
	_gable(Vector3(0, 3.72, 0), 1.7, 3.4, 1.45, 0.0, ROOFS[3], Color(0.88, 0.82, 0.70), "mass", 0.2)
	_b.cyl("mass", 0.05, 0.03, 0.9, Vector3(0, 5.6, 1.5), HarborArt.IRON, 6)
	_b.xf = keep


# ------------------------------------------------------------- town hall ----

func _build_town_hall() -> void:
	var keep := _b.xf
	_b.xf = Transform3D(Basis.IDENTITY, Vector3(-2.3, 1.0, -12.5))
	var brick := Color(1.0, 0.92, 0.84)
	_b.box("mass", Vector3(3.9, 0.4, 2.9), Vector3(0, 0.2, 0), GRANITE)
	_b.box("brick", Vector3(3.7, 3.0, 2.7), Vector3(0, 1.8, 0), brick)
	_b.box("trim", Vector3(3.84, 0.14, 2.84), Vector3(0, 1.85, 0), HarborArt.CREAM)
	_b.box("trim", Vector3(3.9, 0.18, 2.9), Vector3(0, 3.3, 0), HarborArt.CREAM)
	for x: float in [-1.85, 1.85]:
		for z: float in [-1.35, 1.35]:
			for i in 5:
				_b.box("trim", Vector3(0.30 if i % 2 == 0 else 0.22, 0.26, 0.30 if i % 2 == 0 else 0.22), Vector3(x, 0.62 + float(i) * 0.58, z), HarborArt.CREAM.darkened(0.05))
	_gable(Vector3(0, 3.36, 0), 2.7, 3.7, 1.35, PI * 0.5, ROOFS[2], brick, "brick", 0.2)
	for x: float in [-1.28, 1.28]:
		for y: float in [1.15, 2.6]:
			_window(Vector3(x, y, 1.37), 0.52, 0.78, 0.0)
			_window(Vector3(x, y, -1.37), 0.52, 0.78, PI)
	for s: float in [-1.0, 1.0]:
		for y: float in [1.15, 2.6]:
			_window(Vector3(s * 1.87, y, 0), 0.52, 0.78, s * PI * 0.5)
	# Clock tower.
	_b.box("brick", Vector3(1.36, 5.9, 1.36), Vector3(0, 3.0, 1.05), brick)
	_b.box("trim", Vector3(1.54, 0.16, 1.54), Vector3(0, 4.52, 1.05), HarborArt.CREAM)
	_b.box("trim", Vector3(1.62, 0.2, 1.62), Vector3(0, 6.02, 1.05), HarborArt.CREAM)
	_b.box("trim", Vector3(0.72, 1.2, 0.08), Vector3(0, 0.98, 1.74), HarborArt.CREAM)
	_b.box("trim", Vector3(0.56, 1.1, 0.08), Vector3(0, 0.93, 1.77), DOORS[0])
	_b.box("mass", Vector3(1.5, 0.2, 0.6), Vector3(0, 0.1, 1.95), GRANITE.lightened(0.1))
	_window(Vector3(0, 2.65, 1.75), 0.42, 0.9, 0.0)
	for i in 4:
		var yaw := float(i) * PI * 0.5
		var face := Transform3D(Basis(Vector3.UP, yaw), Vector3(0, 5.27, 1.05)) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.69))
		var tower := _b.xf
		_b.xf = tower * face
		_b.cyl("trim", 0.53, 0.53, 0.08, Vector3.ZERO, HarborArt.TIMBER_DARK, 20, false, Vector3(PI * 0.5, 0, 0))
		_b.cyl("lit", 0.45, 0.45, 0.08, Vector3(0, 0, 0.02), Color.WHITE, 20, false, Vector3(PI * 0.5, 0, 0))
		_b.box("trim", Vector3(0.05, 0.3, 0.03), Vector3(0.05, 0.12, 0.07), HarborArt.IRON, Vector3(0, 0, -0.42))
		_b.box("trim", Vector3(0.05, 0.36, 0.03), Vector3(-0.15, 0.07, 0.07), HarborArt.IRON, Vector3(0, 0, 1.15))
		for h in 4:
			var a := float(h) * PI * 0.5
			_b.box("trim", Vector3(0.05, 0.08, 0.02), Vector3(sin(a), cos(a), 0) * 0.37 + Vector3(0, 0, 0.065), HarborArt.IRON, Vector3(0, 0, -a))
		_b.xf = tower
	# Open belfry under a four-sided spire.
	for x: float in [-0.55, 0.55]:
		for z: float in [-0.55, 0.55]:
			_b.box("mass", Vector3(0.18, 0.75, 0.18), Vector3(x, 6.45, 1.05 + z), HarborArt.CREAM)
	_b.cyl("trim", 0.28, 0.14, 0.4, Vector3(0, 6.5, 1.05), HarborArt.SHED_OCHRE.darkened(0.15), 10)
	_b.box("mass", Vector3(1.6, 0.14, 1.6), Vector3(0, 6.86, 1.05), HarborArt.CREAM)
	_b.cyl("mass", 1.15, 0.02, 1.7, Vector3(0, 7.76, 1.05), ROOFS[2], 4, true, Vector3(0, PI * 0.25, 0))
	_b.cyl("trim", 0.04, 0.03, 1.3, Vector3(0, 8.95, 1.05), HarborArt.IRON, 6)
	_b.xf = keep
	_flag = Node3D.new()
	_flag.name = "TownFlag"
	_flag.position = Vector3(-2.3, 10.25, -11.45)
	add_child(_flag)
	var cloth := BoxMesh.new()
	cloth.size = Vector3(0.95, 0.46, 0.03)
	cloth.subdivide_width = 8
	_flag_mat = ShaderMaterial.new()
	_flag_mat.shader = load("res://shaders/wind_sway.gdshader") as Shader
	_flag_mat.set_shader_parameter("albedo_color", HarborArt.SHED_RED)
	_flag_mat.set_shader_parameter("anchor_x", -0.475)
	_add_mesh(_flag, "Cloth", cloth, _flag_mat, false).position.x = 0.48


# --------------------------------------------------------------- cannery ----

func _build_cannery() -> void:
	var keep := _b.xf
	var x0 := 2.2
	var bay := 2.3
	var wall_h := 3.1
	var depth := 4.3
	_b.xf = Transform3D(Basis.IDENTITY, Vector3(x0, 1.0, -10.1))
	var tint := Color(1.0, 0.90, 0.84)
	var full := bay * 4.0
	_b.box("mass", Vector3(full + 0.2, 0.42, depth + 0.2), Vector3(full * 0.5, 0.21, -depth * 0.5), GRANITE.darkened(0.04))
	_b.box("brick", Vector3(full, wall_h, depth), Vector3(full * 0.5, wall_h * 0.5, -depth * 0.5), tint)
	_b.box("trim", Vector3(full + 0.16, 0.16, depth + 0.16), Vector3(full * 0.5, wall_h, -depth * 0.5), HarborArt.CREAM.darkened(0.05))
	var rise := 1.35
	for i in 4:
		var cx := (float(i) + 0.5) * bay
		# Saw tooth: glazed face to +x, slate slope falling to -x.
		_b.prism("brick", Vector3(bay, rise, depth), Vector3(cx, wall_h + 0.08 + rise * 0.5, -depth * 0.5), tint, 1.0)
		var ang := atan(rise / bay)
		_b.box("mass", Vector3(bay / cos(ang) + 0.16, 0.12, depth + 0.3), Vector3(cx - 0.05, wall_h + 0.14 + rise * 0.5, -depth * 0.5), ROOFS[2 if i % 2 == 0 else 0], Vector3(0, 0, ang))
		var gx := float(i + 1) * bay
		_b.box("lit", Vector3(0.06, 0.86, depth - 0.5), Vector3(gx + 0.02, wall_h + 0.72, -depth * 0.5), Color.WHITE)
		_b.box("trim", Vector3(0.14, 0.12, depth + 0.3), Vector3(gx + 0.04, wall_h + 1.24, -depth * 0.5), HarborArt.CREAM)
		_b.box("trim", Vector3(0.12, 0.1, depth), Vector3(gx + 0.04, wall_h + 0.24, -depth * 0.5), HarborArt.CREAM)
		for k in 7:
			_b.box("trim", Vector3(0.12, 0.95, 0.08), Vector3(gx + 0.03, wall_h + 0.72, -0.25 - float(k) * (depth - 0.5) / 6.0), HarborArt.CREAM)
		# Cream edging picks the saw-tooth out against the hill.
		_b.box("trim", Vector3(bay / cos(ang) + 0.12, 0.13, 0.07), Vector3(cx - 0.03, wall_h + 0.09 + rise * 0.5, 0.17), HarborArt.CREAM, Vector3(0, 0, ang))
		for k in 2:
			var wx := cx + (-0.5 if k == 0 else 0.5)
			if i != 1:
				_window(Vector3(wx, 1.42, 0.02), 0.62, 1.1, 0.0)
			_window(Vector3(wx, 1.42, -depth - 0.02), 0.62, 1.1, PI)
	for i in 5:
		var px := float(i) * bay
		_b.box("brick", Vector3(0.34, wall_h - 0.05, 0.2), Vector3(clampf(px, 0.14, full - 0.14), wall_h * 0.5, 0.06), tint.darkened(0.12))
	for z: float in [-1.2, -3.1]:
		_window(Vector3(full + 0.02, 1.42, z), 0.72, 1.1, PI * 0.5)
		_window(Vector3(-0.02, 1.42, z), 0.72, 1.1, -PI * 0.5)
	# Name board across the middle bays.
	_b.box("trim", Vector3(5.7, 0.72, 0.08), Vector3(bay * 1.6, 2.62, 0.2), HarborArt.TIMBER_DARK)
	_b.box("trim", Vector3(5.54, 0.58, 0.08), Vector3(bay * 1.6, 2.62, 0.22), HarborArt.CREAM)
	# Loading dock: double doors, canopy and timber platform.
	var dx := bay * 1.5
	_b.box("trim", Vector3(1.66, 1.72, 0.1), Vector3(dx, 1.2, 0.03), HarborArt.CREAM)
	for s: float in [-1.0, 1.0]:
		_b.box("trim", Vector3(0.72, 1.6, 0.1), Vector3(dx + s * 0.37, 1.16, 0.06), DOORS[0])
		_b.box("trim", Vector3(0.6, 0.1, 0.04), Vector3(dx + s * 0.37, 1.1, 0.13), DOORS[0].lightened(0.2), Vector3(0, 0, s * 0.9))
	_b.box("mass", Vector3(2.1, 0.09, 0.95), Vector3(dx, 2.12, 0.5), HarborArt.SHED_RED, Vector3(0.22, 0, 0))
	for s: float in [-0.9, 0.9]:
		_b.box("trim", Vector3(0.07, 0.07, 0.95), Vector3(dx + s, 1.86, 0.4), HarborArt.IRON, Vector3(-0.6, 0, 0))
	_b.box("mass", Vector3(4.6, 0.3, 1.0), Vector3(dx, 0.15, 0.52), HarborArt.TIMBER_DARK)
	for i in 11:
		_plank_xf.append(Transform3D(Basis.from_scale(Vector3(0.385, 0.08, 1.06)), _b.xf * Vector3(dx - 2.1 + float(i) * 0.42, 0.33, 0.53)))
		_plank_col.append(_plank_color())
	# Boiler house and stack.
	_b.box("brick", Vector3(1.5, 2.0, 1.7), Vector3(-0.9, 1.0, -2.7), tint.darkened(0.06))
	_b.box("trim", Vector3(1.64, 0.14, 1.84), Vector3(-0.9, 2.02, -2.7), HarborArt.CREAM.darkened(0.05))
	_b.cyl("brick", 0.62, 0.40, 6.6, Vector3(-0.9, 5.3, -2.7), tint, 10, true)
	for y: float in [2.3, 7.0]:
		_b.cyl("trim", 0.68 if y < 3.0 else 0.50, 0.68 if y < 3.0 else 0.50, 0.18, Vector3(-0.9, y, -2.7), HarborArt.CREAM, 10, true)
	_b.cyl("mass", 0.5, 0.55, 0.36, Vector3(-0.9, 8.5, -2.7), BRICK.darkened(0.3), 10, true)
	_b.xf = keep
	_sign("SALTBRIDGE CANNERY", Vector3(x0 + bay * 1.6, 3.60, -9.83), 0.0, 0.0076, 5.54)
	# Office wing closes the row on the east side.
	_townhouse(Vector3(13.25, 1.0, -12.2), 0.0, 2.7, 3.0, 2, WALLS[0], ROOFS[3], 1, false)
	_light(Vector3(5.65, 3.0, -8.7), 1.5, 6.5)


func _build_smoke() -> void:
	var settings := get_node_or_null("/root/Settings")
	if settings != null and settings.has_method("is_low_effects") and bool(settings.call("is_low_effects")):
		return
	_smoke = CPUParticles3D.new()
	_smoke.name = "CannerySmoke"
	_smoke.amount = 14
	_smoke.lifetime = 5.0
	_smoke.preprocess = 5.0
	_smoke.position = Vector3(1.3, 9.75, -12.8)
	_smoke.direction = Vector3.UP
	_smoke.spread = 8.0
	_smoke.initial_velocity_min = 0.7
	_smoke.initial_velocity_max = 0.95
	_smoke.angle_max = 360.0
	_smoke.use_fixed_seed = true
	_smoke.seed = 7
	_smoke.scale_amount_min = 0.8
	_smoke.scale_amount_max = 1.2
	var grow := Curve.new()
	grow.max_value = 2.0
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(1.0, 1.9))
	_smoke.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(0.90, 0.88, 0.85, 0.0))
	fade.set_color(1, Color(0.93, 0.92, 0.90, 0.0))
	fade.add_point(0.12, Color(0.86, 0.84, 0.81, 0.6))
	fade.add_point(0.55, Color(0.92, 0.91, 0.89, 0.34))
	_smoke.color_ramp = fade
	var puff := SphereMesh.new()
	puff.radius = 0.34
	puff.height = 0.62
	puff.radial_segments = 10
	puff.rings = 5
	_smoke.mesh = puff
	var m := _vc_mat(1.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smoke.material_override = m
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_smoke)
	set_weather_wind(_wind)


# ---------------------------------------------------------------- houses ----

## Narrow mainland townhouse. style 0 = gable to the street with hoist beam,
## 1 = eaves to the street with dormers, 2 = stepped gable.
func _townhouse(pos: Vector3, yaw: float, w: float, d: float, floors: int, wall: Color, roof: Color, style: int, brick: bool) -> void:
	var keep := _b.xf
	_b.xf = Transform3D(Basis(Vector3.UP, yaw), pos)
	var key := "brick" if brick else "mass"
	var tint := Color(1.0, 0.9, 0.82) if brick else wall
	var fh := 1.28
	var h := float(floors) * fh + 0.12
	var top := h + 0.22
	var front := d * 0.5
	var door: Color = DOORS[_rng.randi() % DOORS.size()]
	var shutter := door if _rng.randf() < 0.55 and not brick else Color(0, 0, 0, 0)
	_b.box("mass", Vector3(w + 0.14, 1.6, d + 0.14), Vector3(0, -0.55, 0), GRANITE.darkened(0.1))
	_b.box(key, Vector3(w, h, d), Vector3(0, 0.22 + h * 0.5, 0), tint)
	if not brick:
		for x: float in [-w * 0.5, w * 0.5]:
			for z: float in [-front, front]:
				_b.box("trim", Vector3(0.12, h, 0.12), Vector3(x, 0.22 + h * 0.5, z), HarborArt.CREAM)
	for f in range(1, floors):
		_b.box("trim", Vector3(w + 0.08, 0.08, d + 0.08), Vector3(0, 0.24 + float(f) * fh, 0), HarborArt.CREAM.darkened(0.06))
	_b.box("trim", Vector3(w + 0.12, 0.12, d + 0.12), Vector3(0, top - 0.04, 0), HarborArt.CREAM)
	var cols := 2 if w < 2.75 else 3
	for f in floors:
		var y := 0.22 + (float(f) + 0.55) * fh
		for c in cols:
			var x := (float(c) - float(cols - 1) * 0.5) * (w * 0.86 / float(cols))
			if f == 0 and c == 0:
				_b.box("trim", Vector3(0.7, 1.16, 0.06), Vector3(x, 0.78, front + 0.01), HarborArt.CREAM)
				_b.box("trim", Vector3(0.52, 1.04, 0.08), Vector3(x, 0.74, front + 0.02), door)
				_b.box("trim", Vector3(0.8, 0.2, 0.42), Vector3(x, 0.1, front + 0.2), GRANITE.lightened(0.05))
				_b.box("trim", Vector3(0.84, 0.07, 0.4), Vector3(x, 1.42, front + 0.18), roof, Vector3(0.28, 0, 0))
			else:
				_window(Vector3(x, y, front + 0.01), 0.42, 0.6, 0.0, shutter)
				if f == 0 and _rng.randf() < 0.7:
					_b.box("trim", Vector3(0.54, 0.14, 0.17), Vector3(x, y - 0.44, front + 0.12), HarborArt.TIMBER_DARK)
					_b.box("trim", Vector3(0.48, 0.12, 0.13), Vector3(x, y - 0.34, front + 0.12), LEAF)
					_b.box("trim", Vector3(0.13, 0.09, 0.12), Vector3(x + _rng.randf_range(-0.14, 0.14), y - 0.27, front + 0.13), Color(0.84, 0.38, 0.30))
			_window(Vector3(x, y, -front - 0.01), 0.42, 0.6, PI)
		for s: float in [-1.0, 1.0]:
			_window(Vector3(s * (w * 0.5 + 0.01), y, d * 0.12), 0.42, 0.6, s * PI * 0.5)
	var rise := w * 0.62
	match style:
		0:
			_gable(Vector3(0, top, 0), w, d, rise, 0.0, roof, tint, key)
			_window(Vector3(0, top + rise * 0.36, front + 0.01), 0.36, 0.44, 0.0)
			_b.box("trim", Vector3(0.12, 0.12, 0.6), Vector3(0, top + rise * 0.72, front + 0.3), HarborArt.TIMBER_DARK)
			_b.box("trim", Vector3(0.05, 0.34, 0.05), Vector3(0, top + rise * 0.72 - 0.2, front + 0.5), HarborArt.ROPE)
		1:
			rise = d * 0.50
			_gable(Vector3(0, top, 0), d, w, rise, PI * 0.5, roof, tint, key)
			for s: float in [-1.0, 1.0]:
				var p := Vector3(s * w * 0.24, top + 0.12, front - 0.42)
				_b.box(key, Vector3(0.62, 0.72, 0.8), p + Vector3(0, 0.3, 0), tint)
				_window(p + Vector3(0, 0.36, 0.41), 0.32, 0.4, 0.0)
				_gable(p + Vector3(0, 0.66, 0), 0.66, 0.84, 0.32, 0.0, roof, tint, key, 0.07)
		_:
			_gable(Vector3(0, top, 0), w - 0.1, d - 0.3, rise, 0.0, roof, tint, key, 0.0)
			for z: float in [front - 0.1, -front + 0.1]:
				for i in 4:
					var sw := w * (1.0 - float(i) * 0.24) + 0.02
					var sh := rise * 0.30
					_b.box(key, Vector3(sw, sh, 0.24), Vector3(0, top + sh * (float(i) + 0.5), z), tint)
					_b.box("trim", Vector3(sw + 0.08, 0.07, 0.32), Vector3(0, top + sh * float(i + 1), z), HarborArt.CREAM)
			_window(Vector3(0, top + rise * 0.42, front + 0.03), 0.36, 0.46, 0.0)
	var chim := Vector3(w * 0.27, top + rise * 0.62, -d * 0.24)
	_b.box("mass", Vector3(0.36, 1.1, 0.36), chim, BRICK.darkened(0.05))
	_b.box("trim", Vector3(0.46, 0.1, 0.46), chim + Vector3(0, 0.56, 0), GRANITE)
	_b.cyl("trim", 0.09, 0.08, 0.2, chim + Vector3(0, 0.7, 0), Color(0.70, 0.40, 0.28), 6)
	_b.xf = keep


func _build_houses() -> void:
	var i := 0
	# Front row beside the town hall.
	_townhouse(Vector3(-8.1, 1.0, -12.5), 0.0, 2.35, 2.8, 3, WALLS[3], ROOFS[0], 0, false)
	_townhouse(Vector3(-5.6, 1.0, -12.4), 0.0, 2.35, 2.8, 2, WALLS[2], ROOFS[1], 1, false)
	# Two staggered terraces up the slope.
	for row: Array in [[-17.4, -12.4, 21.0], [-22.5, -14.8, 22.5]]:
		var z: float = row[0]
		var x: float = row[1]
		var end: float = row[2]
		while x < end:
			var w := _rng.randf_range(2.2, 3.0)
			var brick := i % 4 == 1
			var floors := 3 if _rng.randf() < 0.28 else 2
			var px := x + w * 0.5
			var pz := z + _rng.randf_range(-0.25, 0.25)
			_townhouse(Vector3(px, height_at(px, z + 1.3) + 0.02, pz), 0.0, w, _rng.randf_range(2.6, 3.0), floors,
				WALLS[(i * 3 + 1) % WALLS.size()], ROOFS[(i * 2 + 1) % ROOFS.size()], [0, 2, 1, 0, 1][i % 5] as int, brick)
			x += w + (0.12 if i % 3 != 2 else 1.5)
			i += 1
	# Fishermen's end past the cannery, and the far bank behind the toll gate.
	var loose: Array[Vector4] = [Vector4(20.2, -10.6, -0.12, 2), Vector4(24.6, -9.2, -0.25, 2), Vector4(24.8, -14.6, -0.1, 3), Vector4(28.8, -12.0, -0.3, 2),
		Vector4(-23.4, -7.3, 0.15, 2), Vector4(-26.7, -7.9, 0.1, 3), Vector4(-30.2, -8.4, 0.12, 2), Vector4(-24.9, -12.4, 0.2, 2), Vector4(-29.0, -13.3, 0.15, 2), Vector4(-29.4, -0.6, 0.2, 2)]
	for s in loose:
		_townhouse(Vector3(s.x, height_at(s.x, s.y + 1.0), s.y), s.z, _rng.randf_range(2.4, 2.9), 2.8, int(s.w),
			WALLS[(i * 3 + 2) % WALLS.size()], ROOFS[(i * 2) % ROOFS.size()], [1, 0, 1, 2][i % 4] as int, i % 5 == 0)
		i += 1


# ---------------------------------------------------------------- square ----

func _build_square() -> void:
	# Market stalls with striped awnings, kept low so the rooms stay readable.
	_stall(Vector3(-7.4, 1.0, -7.3), 0.12, HarborArt.SHED_RED)
	_stall(Vector3(-4.7, 1.0, -7.5), -0.06, HarborArt.SHED_SLATE)
	_stall(Vector3(-2.0, 1.0, -7.2), 0.05, HarborArt.SHED_OCHRE)
	# Flush tram rails carry fish carts from the deck to the cannery dock.
	for x: float in [2.12, 2.72]:
		_b.box("trim", Vector3(0.06, 0.03, 11.4), Vector3(x, 1.0, -3.35), HarborArt.IRON.lightened(0.12))
	_b.box("trim", Vector3(0.7, 0.03, 0.06), Vector3(2.42, 1.0, 2.33), HarborArt.IRON.lightened(0.12))
	_cart(Vector3(2.42, 1.02, -7.2))
	# Benches and planters on the square.
	for p: Vector3 in [Vector3(-0.2, 1.0, -9.0), Vector3(-6.6, 1.0, -9.9), Vector3(10.4, 1.0, -7.4)]:
		_b.box("trim", Vector3(1.0, 0.08, 0.34), p + Vector3(0, 0.32, 0), HarborArt.TIMBER)
		_b.box("trim", Vector3(1.0, 0.26, 0.06), p + Vector3(0, 0.56, -0.16), HarborArt.TIMBER)
		for s: float in [-0.38, 0.38]:
			_b.box("trim", Vector3(0.08, 0.32, 0.3), p + Vector3(s, 0.16, 0), HarborArt.IRON)
	for p: Vector3 in [Vector3(-3.6, 1.0, -9.6), Vector3(-1.0, 1.0, -9.6), Vector3(12.8, 1.0, -8.4), Vector3(16.6, 1.0, -7.2), Vector3(-9.0, 1.0, -7.2)]:
		_b.box("trim", Vector3(0.62, 0.42, 0.62), p + Vector3(0, 0.21, 0), HarborArt.TIMBER_DARK)
		_b.box("trim", Vector3(0.70, 0.07, 0.70), p + Vector3(0, 0.42, 0), HarborArt.TIMBER)
	# Net racks on the east quay.
	for x: float in [8.7, 16.2]:
		var p := Vector3(x, 1.0, -6.2)
		for s: float in [-0.8, 0.8]:
			_b.box("trim", Vector3(0.09, 1.35, 0.09), p + Vector3(s, 0.67, 0), HarborArt.TIMBER_DARK)
		_b.box("trim", Vector3(1.8, 0.08, 0.08), p + Vector3(0, 1.32, 0), HarborArt.TIMBER_DARK)
		for k in 9:
			_b.box("trim", Vector3(0.03, 0.95 + 0.12 * sin(float(k) * 1.3), 0.03), p + Vector3(-0.7 + float(k) * 0.175, 0.84, 0.05), Color(0.24, 0.42, 0.39))
		for k in 5:
			_b.box("trim", Vector3(1.45, 0.03, 0.03), p + Vector3(0, 0.45 + float(k) * 0.2, 0.05), Color(0.27, 0.46, 0.42))
		for k in 4:
			_b.cyl("trim", 0.07, 0.07, 0.1, p + Vector3(-0.6 + float(k) * 0.4, 1.36, 0.02), HarborArt.SHED_OCHRE, 6)
	# Bunting from the town hall corner across the square.
	var flags: Array[Color] = [HarborArt.SHED_RED, HarborArt.CREAM, HarborArt.SHED_OCHRE, HarborArt.SHED_SLATE]
	for k in 12:
		var t := (float(k) + 0.5) / 12.0
		var y := 3.05 - 0.42 * (1.0 - pow(t * 2.0 - 1.0, 2.0))
		var px := lerpf(-8.7, 0.5, t)
		_b.box("trim", Vector3(0.80, 0.025, 0.025), Vector3(px, y + 0.13, -9.6), HarborArt.ROPE, Vector3(0, 0, (t * 2.0 - 1.0) * 0.18))
		_b.cyl("trim", 0.02, 0.15, 0.28, Vector3(px, y, -9.6), flags[k % 4], 3, true)


func _stall(p: Vector3, yaw: float, c: Color) -> void:
	var keep := _b.xf
	_b.xf = Transform3D(Basis(Vector3.UP, yaw), p)
	for x: float in [-0.95, 0.95]:
		_b.box("trim", Vector3(0.08, 1.75, 0.08), Vector3(x, 0.87, -0.5), HarborArt.TIMBER_DARK)
		_b.box("trim", Vector3(0.08, 1.45, 0.08), Vector3(x, 0.72, 0.5), HarborArt.TIMBER_DARK)
	for i in 7:
		_b.box("mass", Vector3(0.30, 0.06, 1.35), Vector3(-0.9 + float(i) * 0.3, 1.64, 0.05), c if i % 2 == 0 else HarborArt.CREAM, Vector3(0.27, 0, 0))
		_b.box("trim", Vector3(0.30, 0.16, 0.04), Vector3(-0.9 + float(i) * 0.3, 1.40, 0.70), c if i % 2 == 0 else HarborArt.CREAM)
	_b.box("mass", Vector3(1.9, 0.62, 0.7), Vector3(0, 0.31, 0.1), HarborArt.TIMBER)
	for i in 4:
		var x := -0.69 + float(i) * 0.46
		_b.box("trim", Vector3(0.42, 0.13, 0.6), Vector3(x, 0.68, 0.12), HarborArt.TIMBER_LIGHT, Vector3(0.14, 0, 0))
		var goods: Color = [Color(0.62, 0.70, 0.74), Color(0.80, 0.48, 0.34), Color(0.50, 0.62, 0.38), Color(0.84, 0.70, 0.40)][i]
		for k in 3:
			_b.box("trim", Vector3(0.10, 0.08, 0.42), Vector3(x - 0.12 + float(k) * 0.12, 0.76, 0.12), goods.darkened(float(k) * 0.08), Vector3(0.14, 0.1, 0))
	_b.xf = keep


func _cart(p: Vector3) -> void:
	_b.box("trim", Vector3(0.78, 0.08, 1.2), p + Vector3(0, 0.26, 0), HarborArt.TIMBER_DARK)
	for s: float in [-1.0, 1.0]:
		_b.box("trim", Vector3(0.06, 0.34, 1.2), p + Vector3(s * 0.38, 0.46, 0), HarborArt.TIMBER)
		_b.box("trim", Vector3(0.78, 0.34, 0.06), p + Vector3(0, 0.46, s * 0.58), HarborArt.TIMBER)
		for z: float in [-0.36, 0.36]:
			_b.cyl("trim", 0.15, 0.15, 0.07, p + Vector3(s * 0.31, 0.15, z), HarborArt.IRON, 10, false, Vector3(0, 0, PI * 0.5))
	for k in 6:
		_b.box("trim", Vector3(0.13, 0.12, 0.5), p + Vector3(-0.25 + float(k % 3) * 0.25, 0.6, -0.28 + float(k / 3) * 0.55), Color(0.60, 0.70, 0.76).darkened(float(k % 2) * 0.12), Vector3(0, 0.3 * float(k % 3 - 1), 0))


func _build_crane() -> void:
	var keep := _b.xf
	_b.xf = Transform3D(Basis.IDENTITY, Vector3(10.6, 1.0, -5.7))
	_b.cyl("mass", 0.55, 0.5, 0.3, Vector3(0, 0.15, 0), GRANITE, 12)
	_b.box("mass", Vector3(0.24, 2.4, 0.24), Vector3(0, 1.45, 0), HarborArt.SHED_SLATE)
	_b.xf = _b.xf * Transform3D(Basis(Vector3.UP, -0.9), Vector3.ZERO)
	_b.box("mass", Vector3(2.5, 0.16, 0.18), Vector3(0.95, 2.72, 0), HarborArt.SHED_SLATE, Vector3(0, 0, 0.24))
	_b.box("trim", Vector3(1.5, 0.1, 0.1), Vector3(0.55, 1.95, 0), HarborArt.SHED_SLATE.darkened(0.15), Vector3(0, 0, 0.85))
	_b.box("mass", Vector3(0.5, 0.42, 0.44), Vector3(-0.42, 2.25, 0), HarborArt.IRON)
	_b.cyl("trim", 0.17, 0.17, 0.4, Vector3(0.22, 1.0, 0), HarborArt.ROPE, 10, false, Vector3(PI * 0.5, 0, 0))
	_b.box("trim", Vector3(0.03, 1.35, 0.03), Vector3(2.08, 2.33, 0), HarborArt.IRON)
	_b.box("trim", Vector3(0.14, 0.2, 0.14), Vector3(2.08, 1.62, 0), HarborArt.IRON)
	_b.xf = keep


# ---------------------------------------------------------------- lights ----

## Iron lantern post; `pool` adds a soft night glow on flat ground under it.
func _lamp(p: Vector3, height: float = 2.3, pool: bool = true) -> void:
	_b.cyl("trim", 0.06, 0.045, height, p + Vector3(0, height * 0.5, 0), HarborArt.IRON, 7)
	_b.cyl("trim", 0.14, 0.10, 0.2, p + Vector3(0, 0.1, 0), HarborArt.IRON, 8)
	var c := p + Vector3(0, height + 0.16, 0)
	_b.box("lamp", Vector3(0.22, 0.28, 0.22), c, Color.WHITE)
	_b.box("trim", Vector3(0.28, 0.05, 0.28), c + Vector3(0, -0.16, 0), HarborArt.IRON)
	_b.cyl("trim", 0.24, 0.04, 0.18, c + Vector3(0, 0.23, 0), HarborArt.IRON, 4, true, Vector3(0, PI * 0.25, 0))
	if pool:
		_pools.append(p)


func _light(pos: Vector3, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.name = "LanternLight"
	light.light_color = HarborArt.LANTERN
	light.omni_range = reach
	light.omni_attenuation = 1.4
	light.light_cull_mask = 1 # quay lanterns skip full-screen sea light pass (#251)
	light.position = pos
	add_child(light)
	if time_of_day != null:
		time_of_day.register_lantern(light, energy)


func _build_lamps() -> void:
	for p in LAMPS:
		_lamp(p)
	for x: float in [-10.5, -3.0, 4.5, 12.0, 19.0]:
		_lamp(Vector3(x, height_at(x, -14.9) - 0.03, -14.9))
	_lamp(Vector3(-7.25, 1.0, 2.25))
	_light(Vector3(-7.0, 3.1, 2.3), 1.6, 5.5)
	_lamp(Vector3(5.6, FINGER_Y, 4.7), 2.2, false)
	_light(Vector3(5.4, 2.9, 4.6), 1.6, 5.5)
	_lamp(Vector3(7.2, 1.0, -4.1))
	_lamp(Vector3(12.65, 0.78, -4.0), 2.0)


# ----------------------------------------------------------------- props ----

func _build_props() -> void:
	var barrels: Array[Transform3D] = []
	var crates: Array[Transform3D] = []
	var boxes: Array[Transform3D] = []
	var specs: Array = [
		# Cannery dock and yard.
		[barrels, Vector3(7.80, 1.0, -9.4), 0.44], [barrels, Vector3(8.30, 1.0, -9.2), 0.44], [barrels, Vector3(8.10, 1.0, -8.75), 0.44],
		[barrels, Vector3(8.05, 1.42, -9.2), 0.42], [barrels, Vector3(10.90, 1.0, -9.5), 0.46], [barrels, Vector3(1.6, 1.0, -9.3), 0.44],
		[crates, Vector3(4.20, 1.37, -9.5), 0.44], [crates, Vector3(4.75, 1.37, -9.6), 0.44], [crates, Vector3(4.45, 1.72, -9.55), 0.42],
		[crates, Vector3(7.10, 1.37, -9.5), 0.44], [crates, Vector3(9.50, 1.0, -9.1), 0.48], [crates, Vector3(10.10, 1.0, -9.3), 0.48], [crates, Vector3(9.80, 1.38, -9.2), 0.44],
		[boxes, Vector3(12.50, 1.0, -8.0), 1.7], [boxes, Vector3(14.6, 1.0, -7.5), 1.7],
		# Square, east quay, ferry stage and jetty.
		[barrels, Vector3(-3.35, 1.0, -7.9), 0.4], [crates, Vector3(-6.0, 1.0, -7.0), 0.42], [barrels, Vector3(-9.0, 1.0, -8.2), 0.42],
		[crates, Vector3(9.5, 1.0, -7.2), 0.46], [barrels, Vector3(11.9, 1.0, -6.6), 0.44], [boxes, Vector3(15.3, 1.0, -5.6), 1.6],
		[barrels, Vector3(14.4, 0.78, -3.7), 0.4], [crates, Vector3(-6.3, 0.72, 3.0), 0.36], [barrels, Vector3(-8.0, 1.0, -0.95), 0.42],
		[crates, Vector3(8.0, 1.0, -5.3), 0.42], [barrels, Vector3(-22.4, 1.0, -4.4), 0.44], [barrels, Vector3(-22.9, 1.0, -4.0), 0.44],
	]
	for s: Array in specs:
		var list: Array[Transform3D] = s[0]
		var p: Vector3 = s[1]
		var size: float = s[2]
		list.append(_at(p, _rng.randf() * TAU if size < 1.0 else _rng.randf_range(-0.3, 0.3), size))
		_blob_xf.append(_at(p + Vector3(0, 0.02, 0), 0.0, 0.42))
	_model_mmi("pirate-kit", "barrel", barrels)
	_model_mmi("pirate-kit", "crate", crates)
	_model_mmi("survival-kit", "box-large", boxes)
	# Rowing boats drawn up on the river beach and the east strand.
	var boats: Array[Transform3D] = []
	for s: Vector3 in [Vector3(-20.6, 0.9, 0.7), Vector3(-23.0, 0.5, 0.8), Vector3(21.4, -0.6, -6.6), Vector3(24.0, -0.9, -5.9)]:
		boats.append(_at(Vector3(s.x, height_at(s.x, s.z) - 0.02, s.z), s.y, 0.62))
	_model_mmi("watercraft-kit", "boat-row-small", boats)
	# Rope coils.
	for p: Vector3 in [Vector3(-2.6, 1.0, 2.2), Vector3(14.4, 0.78, -1.2), Vector3(3.1, 0.8, 3.4)]:
		_b.cyl("trim", 0.27, 0.27, 0.07, p + Vector3(0, 0.035, 0), HarborArt.ROPE, 12)
		_b.cyl("trim", 0.22, 0.22, 0.07, p + Vector3(0.02, 0.10, 0), HarborArt.ROPE.darkened(0.08), 12)
		_b.cyl("trim", 0.09, 0.09, 0.02, p + Vector3(0.02, 0.14, 0), HarborArt.TIMBER_DARK, 10)


# ----------------------------------------------------------------- trees ----

func _blocked(x: float, z: float) -> bool:
	if TOWN_QUAY.grow(1.0).has_point(Vector2(x, z)) or WEST_LANDING.grow(1.5).has_point(Vector2(x, z)):
		return true
	if x > -15.8 and x < 25.0 and z > -24.9 and z < -14.0:
		return true
	if x < -21.0 and x > -32.5 and z > -15.6 and z < 1.6:
		return true
	if x > 17.0 and x < 31.0 and z > -17.0:
		return true
	return _road_dist(x, z) < 1.7


func _build_trees() -> void:
	var pines: Array[Transform3D] = []
	var pine_col: Array[Color] = []
	var trees: Array[Transform3D] = []
	var tree_col: Array[Color] = []
	var gx := -62.0
	while gx < 62.0:
		var gz := -62.0
		while gz < 9.0:
			var x := gx + _rng.randf_range(-0.8, 0.8)
			var z := gz + _rng.randf_range(-0.8, 0.8)
			var wood: float = IslandSetScript._fbm(x * 0.11 + 20.0, z * 0.11 + 5.0)
			var chance := smoothstep(0.38, 0.62, wood) * 0.85 + 0.06
			if _rng.randf() < chance and natural_sdf(x, z) > 1.7 and not _blocked(x, z):
				_tree(x, z, _rng.randf() < 0.62, pines, pine_col, trees, tree_col)
			gz += 1.9
		gx += 1.9
	# Street trees in the square's planters and gaps between houses.
	for p: Vector3 in [Vector3(-3.6, 1.4, -9.6), Vector3(-1.0, 1.4, -9.6), Vector3(12.8, 1.4, -8.4), Vector3(16.6, 1.4, -7.2), Vector3(-9.0, 1.4, -7.2)]:
		trees.append(_at(p, _rng.randf() * TAU, 0.42))
		tree_col.append(Color(0.42, 0.56, 0.32))
	for p: Vector2 in [Vector2(-22.2, -10.2), Vector2(-27.6, -10.6), Vector2(-33.0, -5.8), Vector2(-26.6, 0.4), Vector2(22.4, -12.6), Vector2(27.0, -9.0), Vector2(18.6, -13.4), Vector2(26.8, -15.8)]:
		_tree(p.x, p.y, false, pines, pine_col, trees, tree_col)
	var tb := Batch.new()
	tb.cyl("m", 0.13, 0.08, 1.1, Vector3(0, 0.5, 0), Color(0.52, 0.40, 0.31), 5, true)
	for i in 3:
		var f := float(i)
		tb.cyl("m", 1.0 - f * 0.23, 0.02, 1.35 - f * 0.12, Vector3(0, 1.45 + f * 0.78, 0), Color.WHITE.darkened(0.20 - f * 0.10), 7, true, Vector3(0, f * 0.5, 0))
	_add_mmi(self, "Pines", tb.mesh("m"), pines, pine_col, _vc_mat(0.95), true)
	_add_mmi(self, "Broadleaf", _broadleaf_mesh(), trees, tree_col, _vc_mat(0.95), true)


func _tree(x: float, z: float, pine: bool, pines: Array[Transform3D], pine_col: Array[Color], trees: Array[Transform3D], tree_col: Array[Color]) -> void:
	var t := _at(Vector3(x, height_at(x, z) - 0.06, z), _rng.randf() * TAU, _rng.randf_range(0.85, 1.4))
	var mix := _rng.randf()
	var turning := not pine and _rng.randf() < 0.10
	# Past this no camera position inside pan_bounds can see them.
	if absf(x) > 55.0 or z < -53.0:
		return
	if pine:
		pines.append(t)
		pine_col.append(Color(0.20, 0.35, 0.27).lerp(Color(0.31, 0.46, 0.32), mix))
	else:
		trees.append(t)
		var c := Color(0.36, 0.52, 0.29).lerp(Color(0.52, 0.62, 0.34), mix)
		tree_col.append(c.lerp(Color(0.74, 0.58, 0.30), 0.55) if turning else c)


## Trunk plus three overlapping faceted crowns.
func _broadleaf_mesh() -> ArrayMesh:
	var tb := Batch.new()
	tb.cyl("m", 0.14, 0.09, 1.3, Vector3(0, 0.6, 0), Color(0.72, 0.52, 0.42), 5, true)
	var out := tb.mesh("m").surface_get_arrays(0)
	var verts: PackedVector3Array = out[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = out[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = out[Mesh.ARRAY_COLOR]
	var rock: Array = (IslandSetScript.faceted_rock_mesh(23) as ArrayMesh).surface_get_arrays(0)
	var rv: PackedVector3Array = rock[Mesh.ARRAY_VERTEX]
	var rn: PackedVector3Array = rock[Mesh.ARRAY_NORMAL]
	var blobs: Array = [[Vector3(0, 1.75, 0), 0.92, 0.0], [Vector3(0.45, 1.45, 0.25), 0.62, 0.10], [Vector3(-0.35, 1.5, -0.35), 0.66, 0.16], [Vector3(-0.1, 2.35, 0.1), 0.6, -0.08]]
	for b: Array in blobs:
		var pos: Vector3 = b[0]
		var s: float = b[1]
		var shade: float = b[2]
		var xf := Transform3D(Basis(Vector3.UP, pos.x * 9.0).scaled(Vector3.ONE * s), pos)
		verts.append_array(xf * rv)
		normals.append_array(Transform3D(Basis(Vector3.UP, pos.x * 9.0), Vector3.ZERO) * rn)
		var c := PackedColorArray()
		c.resize(rv.size())
		c.fill(Color.WHITE.darkened(maxf(shade, 0.0)))
		colors.append_array(c)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _build_rocks() -> void:
	var xf: Array[Transform3D] = []
	var col: Array[Color] = []
	var bush_xf: Array[Transform3D] = []
	var bush_col: Array[Color] = []
	for i in 2600:
		var x := _rng.randf_range(-50.0, 50.0)
		var z := _rng.randf_range(-46.0, 11.0)
		var sd := natural_sdf(x, z)
		if land_sdf(x, z) > sd + 0.01 or absf(x + 14.1) < 5.4 and z > -6.0:
			continue
		var y := height_at(x, z)
		var turn := Basis.from_euler(Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf() * TAU, _rng.randf_range(-0.3, 0.3)))
		if sd > -0.5 and sd < 0.9 and _rng.randf() < 0.55:
			var s := _rng.randf_range(0.22, 0.62)
			xf.append(Transform3D(turn.scaled(Vector3(s * 1.1, s * 0.8, s)), Vector3(x, y + s * 0.12, z)))
			col.append(Color(0.56, 0.56, 0.53).lerp(Color(0.72, 0.70, 0.64), _rng.randf()))
		elif sd > 1.4 and _rng.randf() < 0.22 and not (x > -13.0 and x < 24.0 and z > -24.0) and _road_dist(x, z) > 1.2:
			var s := _rng.randf_range(0.28, 0.55)
			bush_xf.append(Transform3D(turn.scaled(Vector3(s, s * 0.75, s)), Vector3(x, y + s * 0.3, z)))
			bush_col.append(Color(0.34, 0.49, 0.28).lerp(Color(0.50, 0.60, 0.34), _rng.randf()))
	_add_mmi(self, "ShoreRocks", IslandSetScript.faceted_rock_mesh(5) as ArrayMesh, xf, col, _vc_mat(0.96))
	_add_mmi(self, "Bushes", IslandSetScript.faceted_rock_mesh(11) as ArrayMesh, bush_xf, bush_col, _vc_mat(0.96))


# ----------------------------------------------------------------- flush ----

func _flush_batches() -> void:
	_add_mesh(self, "TownMassing", _b.mesh("mass"), _vc_mat(), true)
	_add_mesh(self, "TownTrim", _b.mesh("trim"), _vc_mat(), false)
	_add_mesh(self, "Brickwork", _b.mesh("brick"), _tile_mat("brick_smoker", 0.62), true)
	_add_mesh(self, "Stonework", _b.mesh("stone"), _tile_mat("proc_stone", 0.55), true)
	_add_mesh(self, "WindowsLit", _b.mesh("lit"), _lit_mat, false)
	_add_mesh(self, "WindowsDim", _b.mesh("dim"), _dim_mat, false)
	_add_mesh(self, "LampGlass", _b.mesh("lamp"), _glow_mat(Color(1.0, 0.86, 0.58), Color(1.0, 0.66, 0.30), 0.3, 1.25), false)
	_add_mmi(self, "Paving", _unit_box(), _pave_xf, _pave_col, _vc_mat(0.95))
	_add_mmi(self, "Planks", _unit_box(), _plank_xf, _plank_col, _vc_mat(0.92))
	var blob := HarborArt.blob_shadow(1.0, 0.34)
	_add_mmi(self, "ContactShadows", blob.mesh, _blob_xf, [], blob.material_override)
	blob.free()
	# Lamp light pools: additive discs that only glow at night, instead of real lights.
	var pool := StandardMaterial3D.new()
	pool.albedo_color = Color.BLACK
	pool.metallic_specular = 0.0
	pool.disable_fog = true
	pool.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pool.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.68, 0.34))
	g.set_color(1, Color.BLACK)
	g.add_point(0.45, Color(0.30, 0.18, 0.08))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	pool.emission_enabled = true
	pool.emission = Color.BLACK
	pool.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	pool.emission_texture = gt
	if time_of_day != null:
		time_of_day.register_glow_material(pool, 0.0, 0.8)
	_add_mesh(self, "LampPools", _pool_mesh(), pool, false)


## One disc per lamp, cut at the quay edges so no glow hangs over the water.
func _pool_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	for p in _pools:
		var disc := Rect2(p.x - 2.7, p.z - 2.7, 5.4, 5.4)
		for r: Rect2 in [DECK_RECT, TOWN_QUAY, LANDING, WEST_LANDING]:
			var cut := disc.intersection(r)
			if not cut.has_area():
				continue
			var a := cut.position
			var b := cut.end
			for v: Vector2 in [a, Vector2(b.x, a.y), b, a, b, Vector2(a.x, b.y)]:
				verts.append(Vector3(v.x, 1.022, v.y))
				uvs.append((v - disc.position) / disc.size)
				normals.append(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


# ------------------------------------------------------------------ life ----

func _bob(node: Node3D, base_y: float, phase: float, amp: float, roll: float) -> void:
	_bobbers.append({"node": node, "base_y": base_y, "phase": phase, "amp": amp, "roll": roll})


func _build_water_life() -> void:
	for spec: Array in [[Vector3(-16.5, 0, 9.5), "buoy-flag", 0.55], [Vector3(16.8, 0, 8.4), "buoy", 0.55], [Vector3(-12.4, 0, 2.6), "buoy", 0.45]]:
		var b := HarborArt.model("watercraft-kit", str(spec[1]), float(spec[2]))
		b.position = spec[0]
		add_child(b)
		HarborArt.set_cast_shadow(b, false)
		_bob(b, -0.05, _rng.randf() * TAU, 0.07, 0.08)
	for spec: Array in [[Vector3(-10.6, 0, 0.7), 0.25], [Vector3(10.0, 0, -3.2), 1.45]]:
		var row := HarborArt.model("watercraft-kit", "boat-row-small", 0.72)
		row.position = spec[0]
		row.rotation.y = float(spec[1])
		add_child(row)
		HarborArt.set_cast_shadow(row, false)
		_bob(row, 0.04, _rng.randf() * TAU, 0.035, 0.045)


func _build_gulls() -> void:
	for i in 3:
		var g := Node3D.new()
		g.name = "Gull%d" % i
		add_child(g)
		var body := Batch.new()
		body.box("m", Vector3(0.16, 0.14, 0.46), Vector3.ZERO, Color(0.96, 0.96, 0.94))
		body.box("m", Vector3(0.05, 0.05, 0.1), Vector3(0, 0.02, -0.27), Color(0.98, 0.72, 0.2))
		_add_mesh(g, "Body", body.mesh("m"), _vc_mat(), false)
		var wings: Array[Node3D] = []
		for side: float in [-1.0, 1.0]:
			var wing := Batch.new()
			wing.box("m", Vector3(0.6, 0.03, 0.22), Vector3(0.30 * side, 0, 0.02), Color(0.96, 0.96, 0.94))
			wing.box("m", Vector3(0.18, 0.035, 0.16), Vector3(0.62 * side, 0, 0.04), Color(0.62, 0.66, 0.70))
			var mi := _add_mesh(g, "Wing", wing.mesh("m"), _vc_mat(), false)
			mi.position = Vector3(0.07 * side, 0.03, 0)
			wings.append(mi)
		_gulls.append({
			"node": g, "wing_l": wings[0], "wing_r": wings[1],
			"center": Vector3([-12.0, 3.0, 11.0][i], _rng.randf_range(5.0, 6.8), [1.0, 6.0, -1.0][i]),
			"radius": _rng.randf_range(4.0, 6.5),
			"speed": _rng.randf_range(0.25, 0.4) * (1.0 if i % 2 == 0 else -1.0),
			"phase": _rng.randf() * TAU,
		})


func _build_tier2() -> void:
	_tier2 = Node3D.new()
	_tier2.name = "Tier2Jetty"
	add_child(_tier2)
	# A fresh batch keeps the jetty out of the merged town meshes.
	var keep := _b
	_b = Batch.new()
	var xf: Array[Transform3D] = []
	var col: Array[Color] = []
	_timber_deck(TIER2_JETTY, 0.72, false, xf, col, 1.15)
	_bollard(Vector3(8.0, 0.72, 3.6))
	_bollard(Vector3(10.4, 0.72, 3.6))
	_lamp(Vector3(10.55, 0.72, 2.95), 1.9, false)
	_b.box("trim", Vector3(0.5, 0.16, 0.5), Vector3(7.3, 0.80, 2.78), HarborArt.TIMBER)
	_add_mesh(_tier2, "Frame", _b.mesh("trim"), _vc_mat(), false)
	_add_mesh(_tier2, "Lamp", _b.mesh("lamp"), _glow_mat(Color(1.0, 0.86, 0.58), Color(1.0, 0.66, 0.30), 0.3, 1.25), false)
	_add_mmi(_tier2, "Planks", _unit_box(), xf, col, _vc_mat(0.92))
	_b = keep

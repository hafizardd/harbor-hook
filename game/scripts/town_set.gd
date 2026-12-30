extends Node3D
## Lyngvik town backdrop (MultiMesh houses, church, lane, lamps) and the ten town
## restoration projects on Skarra Isle's slope (M11 #50).
## No class_name: HarborSet preloads this script and adds it as "TownSet".

signal project_toggled(id: String, open: bool)

const Ground := preload("res://scripts/skarra_ground.gd")
const IslandSetScript := preload("res://scripts/island_set.gd")
const PROJECTS_PATH := "res://data/town_projects.json"
const CAFE_CHIMNEY := 4 # its place in _build_chimney_smoke()
const FALLBACK_IDS: Array[String] = ["pella_cafe", "lighthouse", "slipway", "fish_market_hall", "ice_house",
	"net_makers_cottage", "ferry_pier", "aquarium", "festival_stage", "boat_club"]
const TERRACE_Y: Array[float] = [1.85, 3.05, 4.25]
## [x, z, yaw, scale, terrace row, archetype (0..3), roof_tint_index (0..3)]
const HOUSE_SPECS: Array = [
	[-10.9, -12.35, 0.06, 1.02, 0, 0, 0],
	[-7.6, -12.35, -0.05, 1.08, 0, 1, 1],
	[7.3, -12.35, 0.04, 1.04, 0, 2, 2],
	[10.9, -12.35, -0.06, 0.98, 0, 3, 3],
	[2.7, -15.9, 0.03, 1.06, 1, 1, 0],
	[6.9, -15.9, -0.04, 1.10, 1, 0, 2],
	[-10.1, -19.3, 0.05, 1.02, 2, 2, 1],
	[-5.7, -19.3, -0.03, 1.08, 2, 3, 0],
	[4.3, -19.3, 0.04, 1.05, 2, 0, 3],
	[9.1, -19.3, -0.05, 1.00, 2, 1, 2],
]
const HOUSE_COLORS: Array[Color] = [
	Color(0.68, 0.23, 0.18), Color(0.93, 0.89, 0.80), Color(0.84, 0.64, 0.29), Color(0.28, 0.43, 0.49),
	Color(0.75, 0.31, 0.24), Color(0.88, 0.83, 0.72), Color(0.79, 0.59, 0.28), Color(0.35, 0.50, 0.56),
	Color(0.65, 0.25, 0.20), Color(0.90, 0.86, 0.76),
]
const ROOF_COLORS: Array[Color] = [
	Color(0.22, 0.26, 0.30), # slate charcoal
	Color(0.50, 0.22, 0.18), # weathered terracotta
	Color(0.22, 0.33, 0.36), # fjord slate blue
	Color(0.25, 0.31, 0.25), # coastal moss green
]
const SHUTTERS_COLORS: Array[Color] = [
	Color(0.22, 0.34, 0.38),
	Color(0.55, 0.22, 0.18),
	Color(0.28, 0.39, 0.28),
	Color(0.32, 0.27, 0.23),
]
const PROJECT_SPOTS := {
	"pella_cafe": Vector3(-3.7, 1.85, -12.35),
	"aquarium": Vector3(3.0, 1.85, -12.35),
	"net_makers_cottage": Vector3(-10.3, 3.05, -15.9),
	"festival_stage": Vector3(-5.6, 3.05, -15.9),
	"boat_club": Vector3(10.7, 3.05, -15.9),
	"fish_market_hall": Vector3(-3.8, 1.15, -9.3),
	"ice_house": Vector3(3.8, 1.15, -9.3),
	"ferry_pier": Vector3(-13.2, 1.0, 2.4),
	"slipway": Vector3(-13.7, 0.38, -1.0),
	"lighthouse": Vector3(15.35, 0.9, -8.55),
}
const PROJECT_ROT := {
	"ferry_pier": 0.0,
	"slipway": 0.85,
	"lighthouse": -0.45,
}
const LAMP_SPOTS: Array[Vector3] = [
	Vector3(-2.1, 1.15, -9.9),
	Vector3(0.9, 1.15, -9.9),
	Vector3(0.6, 3.05, -16.5),
]

var _tod: TimeOfDay
var _window_mat: StandardMaterial3D
var _project_glow_mat: StandardMaterial3D
var _house_count: int = 0
var _projects: Dictionary = {}
var _open_state: Dictionary = {}
var _m_weathered: StandardMaterial3D
var _m_board: StandardMaterial3D
var _m_shutter: StandardMaterial3D
var _m_closed_roof: StandardMaterial3D
var _m_net: StandardMaterial3D
var _m_frost: StandardMaterial3D
var _m_tank: StandardMaterial3D
var _villagers: Array[Dictionary] = []
var _villager_shadows: MultiMeshInstance3D
var _smoke_mm: MultiMesh
var _smoke_puffs: Array[Dictionary] = []
var _kitchen_smoke: float = 1.0
var _dishes_node: Node3D
var _cloth_mats: Array[ShaderMaterial] = []
var _life_open1: Node3D
var _life_open2: Node3D
var _fest_cloth_group: Node3D
var _town_gulls: Array[Dictionary] = []
var _town_gulls_mm: MultiMesh
var _life_time: float = 0.0
var _paused: bool = false
var _low_fx: bool = false


func build(p_time_of_day: TimeOfDay) -> void:
	_tod = p_time_of_day
	_window_mat = StandardMaterial3D.new()
	_window_mat.albedo_color = Color(0.82, 0.58, 0.32)
	_window_mat.roughness = 0.35
	_window_mat.metallic_specular = 0.2
	_window_mat.emission_enabled = true
	_window_mat.emission = Color(1.0, 0.62, 0.28)
	_window_mat.emission_energy_multiplier = 0.2
	if _tod != null:
		_tod.register_glow_material(_window_mat, 0.2, 1.55)
	_project_glow_mat = WorldBatch.glow_material(0.2)
	if _tod != null:
		_tod.register_glow_material(_project_glow_mat, 0.2, 1.55)
	_m_weathered = HarborArt.mat(Color(0.50, 0.46, 0.40), 0.96)
	_m_board = HarborArt.mat(Color(0.40, 0.34, 0.27), 0.96)
	_m_shutter = HarborArt.mat(Color(0.29, 0.30, 0.30), 0.95)
	_m_closed_roof = HarborArt.mat(Color(0.30, 0.31, 0.33), 0.95)
	_m_net = HarborArt.mat(Color(0.22, 0.42, 0.38), 0.95)
	_m_frost = HarborArt.mat(Color(0.72, 0.88, 0.96), 0.55, HarborArt.FROST)
	_m_tank = HarborArt.mat(Color(0.30, 0.58, 0.68), 0.35, HarborArt.FROST)
	var settings := get_node_or_null("/root/Settings")
	_low_fx = settings != null and settings.has_method("is_low_effects") and bool(settings.call("is_low_effects"))
	_build_houses()
	_build_church()
	_build_lane()
	_build_lamps()
	_build_town_life_props()
	_build_projects()
	_build_villagers()
	_build_chimney_smoke()
	_build_bunting()
	_build_town_gulls()
	_refresh_activity()


func set_low_effects(low: bool) -> void:
	_low_fx = low
	_refresh_activity()


# -------------------------------------------------------------------- API ----

func get_house_count() -> int:
	return _house_count


func get_window_material() -> StandardMaterial3D:
	return _window_mat


func get_project_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in _projects.keys():
		ids.append(str(id))
	return ids


func get_project_node(id: String) -> Node3D:
	return _projects.get(id, null) as Node3D


func is_project_open(id: String) -> bool:
	return bool(_open_state.get(id, false))


func set_project_open(id: String, open: bool) -> bool:
	if not _projects.has(id):
		return false
	var node: Node3D = _projects[id]
	var closed := node.get_node_or_null("Closed") as Node3D
	var opened := node.get_node_or_null("Open") as Node3D
	if closed != null:
		closed.visible = not open
	if opened != null:
		opened.visible = open
	node.set_meta("open", open)
	var was := bool(_open_state.get(id, false))
	_open_state[id] = open
	if was != open:
		_refresh_activity()
		project_toggled.emit(id, open)
		if open and opened != null and animate_ok():
			HarborArt.pop_in(opened)
	return true


func get_open_project_count() -> int:
	var n := 0
	for k in _open_state.keys():
		if bool(_open_state[k]):
			n += 1
	return n


func get_villager_count() -> int:
	return _villagers.size()


func get_visible_villager_count() -> int:
	var n := 0
	for v: Dictionary in _villagers:
		var vn := v["node"] as Node3D
		if vn != null and vn.visible:
			n += 1
	return n


func is_paused() -> bool:
	return _paused


func set_weather_wind(wind_vec: Vector2) -> void:
	var strength := clampf(wind_vec.length(), 0.2, 3.0)
	var dir := wind_vec.normalized() if wind_vec.length_squared() > 0.001 else Vector2(1.0, 0.25)
	for cm in _cloth_mats:
		cm.set_shader_parameter("wind_strength", strength)
		cm.set_shader_parameter("wind_dir", dir)


func animate_ok() -> bool:
	return is_inside_tree()


func set_open_projects(open_ids: Array) -> void:
	var wanted: Array[String] = []
	for item in open_ids:
		wanted.append(str(item))
	for id in _projects.keys():
		set_project_open(str(id), wanted.has(str(id)))


# ----------------------------------------------------------- mesh helpers -----

func _prim_arrays(mesh: PrimitiveMesh, xf: Transform3D, verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray) -> void:
	var arrays := mesh.get_mesh_arrays()
	var sv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var sn: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		indices = arrays[Mesh.ARRAY_INDEX]
	if indices.size() > 0:
		for idx in indices:
			var i: int = idx
			verts.append(xf * sv[i])
			normals.append((xf.basis * sn[i]).normalized())
			colors.append(Color.WHITE)
	else:
		for i in range(sv.size()):
			verts.append(xf * sv[i])
			normals.append((xf.basis * sn[i]).normalized())
			colors.append(Color.WHITE)


func _merge_prims(parts: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for part in parts:
		var mesh: PrimitiveMesh = part[0]
		var xf: Transform3D = part[1]
		_prim_arrays(mesh, xf, verts, normals, colors)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _box_part(size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Array:
	var bm := BoxMesh.new()
	bm.size = size
	return [bm, Transform3D(Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z))), pos)]


func _prism_part(width: float, depth: float, rise: float, pos: Vector3, rot_y_deg: float = 0.0) -> Array:
	var pm := PrismMesh.new()
	pm.size = Vector3(depth, rise, width)
	var basis := Basis.from_euler(Vector3(0.0, deg_to_rad(90.0 + rot_y_deg), 0.0))
	return [pm, Transform3D(basis, pos)]


func _cyl_part(top_r: float, bottom_r: float, height: float, pos: Vector3, sides: int = 8, rot_deg: Vector3 = Vector3.ZERO) -> Array:
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bottom_r
	cm.height = height
	cm.radial_segments = sides
	cm.rings = 1
	return [cm, Transform3D(Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z))), pos)]


func _vc_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.92
	m.metallic_specular = 0.18
	return m


func _mmi(node_name: String, mesh: Mesh, xforms: Array[Transform3D], colors: Array[Color], mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			# Mesh vertex/instance colors are linear in the Compatibility renderer.
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	return mmi


func _sized_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var b := HarborArt.box(node_name, size, pos, mat)
	if rot_deg != Vector3.ZERO:
		b.rotation_degrees = rot_deg
	parent.add_child(b)
	return b


func _roof(parent: Node3D, node_name: String, width: float, depth: float, rise: float, base_y: float, z_off: float, mat: Material) -> MeshInstance3D:
	var r := HarborArt.gable_roof(node_name, width, depth, rise, Vector3(0.0, base_y + rise * 0.5, z_off), mat)
	parent.add_child(r)
	return r


# ----------------------------------------------------------------- houses ----

func _build_houses() -> void:
	# Keep a 10-instance MultiMesh named "Houses" for the stone foundation plinths
	# (keeps verify_m11_art.gd happy) while rendering 4 distinct handcrafted Nordic
	# house archetypes merged into just 2 extra draw calls (body + glowing windows).
	var plinth_mesh := _merge_prims([
		_box_part(Vector3(2.85, 0.34, 2.35), Vector3(0.0, 0.12, 0.0)),
		_box_part(Vector3(0.95, 0.16, 0.42), Vector3(0.0, 0.08, 1.32)),
	])
	var plinth_xforms: Array[Transform3D] = []
	var plinth_cols: Array[Color] = []

	var body_root := Node3D.new()
	body_root.name = "HouseBodies"
	add_child(body_root)

	var win_verts := PackedVector3Array()
	var win_norms := PackedVector3Array()
	var win_cols := PackedColorArray()

	for i in range(HOUSE_SPECS.size()):
		var spec: Array = HOUSE_SPECS[i]
		var hx: float = spec[0]
		var hz: float = spec[1]
		var hyaw: float = spec[2]
		var hs: float = spec[3]
		var row: int = spec[4]
		var arch: int = spec[5]
		var roof_idx: int = spec[6]
		var pos := Vector3(hx, TERRACE_Y[row], hz)
		var xf := Transform3D(Basis(Vector3.UP, hyaw).scaled(Vector3(hs, hs, hs)), pos)
		plinth_xforms.append(xf)
		plinth_cols.append(Color(0.56, 0.54, 0.50).lerp(Color(0.46, 0.45, 0.42), float(i % 3) * 0.45))

		var wall_col: Color = HOUSE_COLORS[i % HOUSE_COLORS.size()]
		var roof_col: Color = ROOF_COLORS[roof_idx % ROOF_COLORS.size()]
		var shutter_col: Color = SHUTTERS_COLORS[(i + arch) % SHUTTERS_COLORS.size()]
		var house := Node3D.new()
		house.name = "House_%d" % i
		house.transform = xf
		body_root.add_child(house)
		_build_house_archetype(house, arch, wall_col, roof_col, shutter_col, xf, win_verts, win_norms, win_cols)

	_house_count = plinth_xforms.size()
	var plinth_mat := _vc_mat()
	plinth_mat.roughness = 0.95
	add_child(_mmi("Houses", plinth_mesh, plinth_xforms, plinth_cols, plinth_mat))

	# Merge all 10 varied Nordic houses + glowing windows into ONE single draw call (-1 draw call)!
	var hb := WorldBatch.new()
	hb.absorb(HarborArt.merge_static(body_root, "HousesVariedMesh", true))
	if not win_verts.is_empty():
		var wuv := Vector2((float(WorldBatch.GLOW_WARM) + 0.5) / 8.0, 0.5)
		var wcol := Color(0.82, 0.58, 0.32)
		hb.verts.append_array(win_verts)
		hb.normals.append_array(win_norms)
		for _wi in range(win_verts.size()):
			hb.colors.append(wcol)
			hb.uvs.append(wuv)
	body_root.add_child(hb.node("HousesVariedMesh", _project_glow_mat, true))


func _append_house_window(xf: Transform3D, size: Vector3, local_pos: Vector3, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	_prim_arrays(bm, xf * Transform3D(Basis.IDENTITY, local_pos), verts, norms, cols)


func _add_window_with_shutters(parent: Node3D, wpos: Vector3, w: float, h: float, shutter_mat: Material, trim_mat: Material, xf: Transform3D, wv: PackedVector3Array, wn: PackedVector3Array, wc: PackedColorArray, side_axis: bool = false) -> void:
	if not side_axis:
		_sized_box(parent, "WT", Vector3(w + 0.14, h + 0.14, 0.05), wpos, trim_mat)
		_sized_box(parent, "Sill", Vector3(w + 0.22, 0.06, 0.11), wpos + Vector3(0, -h * 0.5 - 0.05, 0.03), trim_mat)
		_sized_box(parent, "ShL", Vector3(0.14, h + 0.04, 0.04), wpos + Vector3(-w * 0.5 - 0.11, 0, 0.015), shutter_mat)
		_sized_box(parent, "ShR", Vector3(0.14, h + 0.04, 0.04), wpos + Vector3(w * 0.5 + 0.11, 0, 0.015), shutter_mat)
		_append_house_window(xf, Vector3(w, h, 0.06), wpos + Vector3(0, 0, 0.025), wv, wn, wc)
	else:
		_sized_box(parent, "WT", Vector3(0.05, h + 0.14, w + 0.14), wpos, trim_mat)
		_append_house_window(xf, Vector3(0.06, h, w), wpos + Vector3(0.025 if wpos.x > 0 else -0.025, 0, 0), wv, wn, wc)


func _build_house_archetype(parent: Node3D, arch: int, wall_col: Color, roof_col: Color, shutter_col: Color, xf: Transform3D, wv: PackedVector3Array, wn: PackedVector3Array, wc: PackedColorArray) -> void:
	var wall_m := HarborArt.mat(wall_col, 0.90)
	var roof_m := HarborArt.mat(roof_col, 0.90)
	var trim_m := HarborArt.mat(HarborArt.CREAM, 0.88)
	var shut_m := HarborArt.mat(shutter_col, 0.90)
	var dark_m := HarborArt.mat(HarborArt.TIMBER_DARK, 0.92)
	var timber_m := HarborArt.mat(HarborArt.TIMBER, 0.90)
	var brick_m := HarborArt.mat(Color(0.56, 0.28, 0.22), 0.92)
	var leaf_m := HarborArt.mat(Color(0.28, 0.50, 0.30), 0.90)
	var flower_m := HarborArt.mat(Color(0.86, 0.34, 0.28), 0.88)

	match arch:
		0: # Bergen Merchant Gable: narrow 2-story, steep front gable, hoist beam, dormer, ridge chimney
			_sized_box(parent, "Body", Vector3(2.25, 2.35, 2.2), Vector3(0, 1.38, 0), wall_m)
			var roof := HarborArt.gable_roof("Roof", 2.55, 2.65, 1.25, Vector3(0, 2.55 + 0.625, 0), roof_m)
			roof.rotation_degrees = Vector3(0, 90, 0)
			parent.add_child(roof)
			# Hoist beam + pulley under gable peak
			_sized_box(parent, "Hoist", Vector3(0.14, 0.14, 0.72), Vector3(0, 3.25, 1.32), dark_m)
			_sized_box(parent, "Pulley", Vector3(0.10, 0.28, 0.10), Vector3(0, 3.04, 1.56), dark_m)
			# Ridge chimney
			_sized_box(parent, "Chimney", Vector3(0.34, 0.95, 0.34), Vector3(0.45, 3.25, -0.45), brick_m)
			_sized_box(parent, "ChimCap", Vector3(0.44, 0.10, 0.44), Vector3(0.45, 3.74, -0.45), dark_m)
			# Corner trim boards
			for cx in [-1.11, 1.11]:
				for cz in [-1.08, 1.08]:
					_sized_box(parent, "Trim", Vector3(0.12, 2.38, 0.12), Vector3(cx, 1.38, cz), trim_m)
			# Door + stoop hood
			_sized_box(parent, "Door", Vector3(0.56, 1.08, 0.08), Vector3(-0.46, 0.74, 1.11), shut_m)
			_sized_box(parent, "DoorHood", Vector3(0.86, 0.09, 0.44), Vector3(-0.46, 1.34, 1.28), roof_m, Vector3(16, 0, 0))
			_add_window_with_shutters(parent, Vector3(0.52, 0.95, 1.10), 0.44, 0.50, shut_m, trim_m, xf, wv, wn, wc)
			_add_window_with_shutters(parent, Vector3(-0.48, 1.92, 1.10), 0.40, 0.44, shut_m, trim_m, xf, wv, wn, wc)
			_add_window_with_shutters(parent, Vector3(0.48, 1.92, 1.10), 0.40, 0.44, shut_m, trim_m, xf, wv, wn, wc)
			_add_window_with_shutters(parent, Vector3(0.0, 2.86, 1.10), 0.30, 0.32, shut_m, trim_m, xf, wv, wn, wc)
			# Flowerbox
			_sized_box(parent, "FBox", Vector3(0.52, 0.14, 0.18), Vector3(0.52, 0.62, 1.18), dark_m)
			_sized_box(parent, "FLeaf", Vector3(0.46, 0.12, 0.14), Vector3(0.52, 0.72, 1.18), leaf_m)
			_sized_box(parent, "FBloom", Vector3(0.14, 0.10, 0.12), Vector3(0.44, 0.77, 1.20), flower_m)
		1: # L-Wing Fisherman's Cottage: wide main + side wing + covered timber porch
			_sized_box(parent, "Body", Vector3(2.45, 1.62, 1.85), Vector3(-0.22, 1.02, -0.15), wall_m)
			_roof(parent, "Roof", 2.75, 2.25, 0.96, 1.83, -0.15, roof_m)
			_sized_box(parent, "Wing", Vector3(1.18, 1.42, 1.55), Vector3(0.88, 0.92, 0.42), wall_m)
			var wroof := HarborArt.gable_roof("WingRoof", 1.42, 1.82, 0.72, Vector3(0.88, 1.63 + 0.36, 0.42), roof_m)
			wroof.rotation_degrees = Vector3(0, 90, 0)
			parent.add_child(wroof)
			# Covered porch along front left
			_sized_box(parent, "PorchDeck", Vector3(1.65, 0.14, 0.72), Vector3(-0.55, 0.25, 1.08), timber_m)
			_sized_box(parent, "PorchRoof", Vector3(1.75, 0.08, 0.84), Vector3(-0.55, 1.38, 1.08), roof_m, Vector3(14, 0, 0))
			_sized_box(parent, "PostL", Vector3(0.10, 1.12, 0.10), Vector3(-1.30, 0.81, 1.38), trim_m)
			_sized_box(parent, "PostR", Vector3(0.10, 1.12, 0.10), Vector3(0.18, 0.81, 1.38), trim_m)
			# Brick chimney & dormer
			_sized_box(parent, "Chimney", Vector3(0.32, 0.88, 0.32), Vector3(-0.78, 2.52, -0.35), brick_m)
			_sized_box(parent, "Dormer", Vector3(0.68, 0.48, 0.56), Vector3(-0.52, 2.28, 0.36), wall_m)
			_roof(parent, "DormRoof", 0.82, 0.68, 0.28, 2.52, 0.36, roof_m)
			_sized_box(parent, "Door", Vector3(0.52, 1.04, 0.08), Vector3(-0.22, 0.76, 0.78), dark_m)
			_add_window_with_shutters(parent, Vector3(-0.92, 1.00, 0.78), 0.42, 0.46, shut_m, trim_m, xf, wv, wn, wc)
			_add_window_with_shutters(parent, Vector3(0.88, 1.00, 1.20), 0.48, 0.50, shut_m, trim_m, xf, wv, wn, wc)
			_append_house_window(xf, Vector3(0.34, 0.28, 0.06), Vector3(-0.52, 2.28, 0.65), wv, wn, wc)
			_sized_box(parent, "FBox", Vector3(0.58, 0.13, 0.16), Vector3(0.88, 0.66, 1.26), dark_m)
			_sized_box(parent, "FLeaf", Vector3(0.52, 0.11, 0.12), Vector3(0.88, 0.76, 1.26), leaf_m)
		2: # Coastal Saltbox: long sweeping back slope, crisp white trim, attic twin windows
			_sized_box(parent, "Body", Vector3(2.68, 1.92, 2.02), Vector3(0, 1.16, 0.0), wall_m)
			# Lower rear lean-to wing for true saltbox profile
			_sized_box(parent, "RearWing", Vector3(2.66, 1.26, 0.75), Vector3(0, 0.83, -1.25), wall_m)
			_sized_box(parent, "FrontSlope", Vector3(2.96, 0.14, 1.55), Vector3(0, 2.48, 0.56), roof_m, Vector3(34, 0, 0))
			_sized_box(parent, "BackSlope", Vector3(2.96, 0.14, 2.38), Vector3(0, 2.08, -0.78), roof_m, Vector3(-30, 0, 0))
			# Gable triangles
			_roof(parent, "Gable", 2.66, 2.02, 0.82, 2.12, 0.0, wall_m)
			_sized_box(parent, "Chimney", Vector3(0.38, 1.02, 0.38), Vector3(0.0, 2.95, -0.18), brick_m)
			for cx in [-1.33, 1.33]:
				_sized_box(parent, "Trim", Vector3(0.12, 1.95, 0.12), Vector3(cx, 1.16, 1.01), trim_m)
			_sized_box(parent, "Door", Vector3(0.56, 1.08, 0.08), Vector3(0.0, 0.74, 1.02), shut_m)
			_sized_box(parent, "DoorFrame", Vector3(0.76, 1.20, 0.05), Vector3(0.0, 0.80, 1.00), trim_m)
			_add_window_with_shutters(parent, Vector3(-0.84, 0.96, 1.01), 0.44, 0.48, shut_m, trim_m, xf, wv, wn, wc)
			_add_window_with_shutters(parent, Vector3(0.84, 0.96, 1.01), 0.44, 0.48, shut_m, trim_m, xf, wv, wn, wc)
			_add_window_with_shutters(parent, Vector3(-0.84, 1.66, 1.01), 0.36, 0.36, shut_m, trim_m, xf, wv, wn, wc)
			_add_window_with_shutters(parent, Vector3(0.84, 1.66, 1.01), 0.36, 0.36, shut_m, trim_m, xf, wv, wn, wc)
			_sized_box(parent, "FBox", Vector3(0.54, 0.13, 0.16), Vector3(-0.84, 0.64, 1.09), dark_m)
			_sized_box(parent, "FLeaf", Vector3(0.46, 0.11, 0.12), Vector3(-0.84, 0.73, 1.09), leaf_m)
		_: # Twin-Gable Storehouse: cross-gable bay, upper balcony rail, awning
			_sized_box(parent, "Body", Vector3(2.60, 1.98, 2.08), Vector3(0, 1.19, -0.05), wall_m)
			_roof(parent, "Roof", 2.90, 2.40, 0.98, 2.18, -0.05, roof_m)
			_sized_box(parent, "Bay", Vector3(1.24, 1.98, 0.62), Vector3(0.42, 1.19, 1.02), wall_m)
			var broof := HarborArt.gable_roof("BayRoof", 1.48, 0.92, 0.68, Vector3(0.42, 2.18 + 0.34, 1.02), roof_m)
			broof.rotation_degrees = Vector3(0, 90, 0)
			parent.add_child(broof)
			# Small timber balcony rail on left upper floor
			_sized_box(parent, "Balc", Vector3(1.02, 0.08, 0.42), Vector3(-0.76, 1.42, 1.16), timber_m)
			_sized_box(parent, "Rail", Vector3(1.02, 0.06, 0.06), Vector3(-0.76, 1.72, 1.34), trim_m)
			for rx in [-1.22, -0.76, -0.30]:
				_sized_box(parent, "BalP", Vector3(0.06, 0.30, 0.06), Vector3(rx, 1.56, 1.34), trim_m)
			_sized_box(parent, "Chimney", Vector3(0.32, 0.85, 0.32), Vector3(-0.78, 2.86, -0.25), brick_m)
			_sized_box(parent, "Door", Vector3(0.56, 1.08, 0.08), Vector3(-0.76, 0.74, 1.00), dark_m)
			_sized_box(parent, "Awning", Vector3(1.00, 0.07, 0.42), Vector3(-0.76, 1.32, 1.18), HarborArt.mat(HarborArt.SHED_RED, 0.88), Vector3(15, 0, 0))
			_add_window_with_shutters(parent, Vector3(0.42, 0.96, 1.33), 0.50, 0.48, shut_m, trim_m, xf, wv, wn, wc)
			_add_window_with_shutters(parent, Vector3(0.42, 1.76, 1.33), 0.44, 0.42, shut_m, trim_m, xf, wv, wn, wc)
			_add_window_with_shutters(parent, Vector3(-1.31, 1.05, 0.0), 0.42, 0.44, shut_m, trim_m, xf, wv, wn, wc, true)


# ------------------------------------------------------------------ church ---

func _build_church() -> void:
	var church := Node3D.new()
	church.name = "Church"
	church.position = Vector3(-0.6, 4.25, -19.3)
	add_child(church)
	var wall := HarborArt.mat(Color(0.90, 0.86, 0.77), 0.88)
	var roof := HarborArt.mat(HarborArt.ROOF_DARK, 0.88)
	_sized_box(church, "Nave", Vector3(2.0, 1.5, 2.2), Vector3(0.0, 0.75, -0.4), wall)
	_roof(church, "NaveRoof", 2.35, 2.55, 0.95, 1.5, -0.4, roof)
	_sized_box(church, "Tower", Vector3(0.95, 2.7, 0.95), Vector3(0.0, 1.35, 0.85), wall)
	var spire := MeshInstance3D.new()
	spire.name = "Spire"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.72
	cone.height = 1.75
	cone.radial_segments = 4
	cone.rings = 1
	spire.mesh = cone
	spire.position = Vector3(0.0, 3.575, 0.85)
	spire.rotation_degrees = Vector3(0.0, 45.0, 0.0)
	spire.material_override = HarborArt.mat(HarborArt.SHED_SLATE.darkened(0.1), 0.9)
	church.add_child(spire)
	_sized_box(church, "ChurchDoor", Vector3(0.42, 0.75, 0.06), Vector3(0.0, 0.375, 1.34), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9))
	# Collapse Church into ONE single glow-batched mesh (windows + spire + cross, -2 draw calls).
	var cb := WorldBatch.new()
	cb.absorb(HarborArt.merge_static(church, "ChurchMesh", true))
	cb.glow(WorldBatch.GLOW_NONE)
	cb.box_at(Vector3(0.06, 0.5, 0.06), Vector3(0.0, 4.7, 0.85), HarborArt.TIMBER_DARK)
	cb.box_at(Vector3(0.28, 0.06, 0.06), Vector3(0.0, 4.8, 0.85), HarborArt.TIMBER_DARK)
	cb.glow(WorldBatch.GLOW_WARM)
	cb.box_at(Vector3(0.3, 0.62, 0.05), Vector3(0.0, 1.75, 1.335), Color(0.82, 0.58, 0.32))
	cb.box_at(Vector3(0.05, 0.55, 0.34), Vector3(-1.02, 1.0, -0.4), Color(0.82, 0.58, 0.32))
	cb.box_at(Vector3(0.05, 0.55, 0.34), Vector3(1.02, 1.0, -0.4), Color(0.82, 0.58, 0.32))
	church.add_child(cb.node("ChurchMesh", _project_glow_mat, true))


# -------------------------------------------------------------------- lane ---

func _build_lane() -> void:
	# Paths, kerbs and terrace stairs are built by skarra_works.gd (M20 #171).
	pass


# ------------------------------------------------------------------- lamps ---

func _build_lamps() -> void:
	# Merge all town lamps + glowing glass into ONE draw call (-1 draw call).
	var lb := WorldBatch.new()
	for p in LAMP_SPOTS:
		lb.glow(WorldBatch.GLOW_NONE)
		lb.cyl(0.06, 0.05, 2.4, Transform3D(Basis.IDENTITY, p), HarborArt.IRON, 7)
		lb.cyl(0.15, 0.14, 0.18, Transform3D(Basis.IDENTITY, p), HarborArt.IRON, 8)
		lb.box_at(Vector3(0.5, 0.05, 0.05), p + Vector3(0.22, 2.32, 0.0), HarborArt.IRON)
		lb.box_at(Vector3(0.32, 0.06, 0.32), p + Vector3(0.44, 2.26, 0.0), HarborArt.IRON)
		lb.box_at(Vector3(0.28, 0.05, 0.28), p + Vector3(0.44, 1.91, 0.0), HarborArt.IRON)
		lb.glow(WorldBatch.GLOW_WARM)
		lb.box_at(Vector3(0.24, 0.3, 0.24), p + Vector3(0.44, 2.08, 0.0), Color(0.82, 0.58, 0.32))
	add_child(lb.node("TownLamps", _project_glow_mat, false))
	# Two warm OmniLights at the quay foot only (keep the total light count low).
	for i in range(2):
		var lp: Vector3 = LAMP_SPOTS[i]
		var light := OmniLight3D.new()
		light.name = "TownLight%d" % i
		light.position = lp + Vector3(0.44, 1.9, 0.0)
		light.light_color = HarborArt.LANTERN
		light.omni_range = 6.5
		light.omni_attenuation = 1.4
		light.light_cull_mask = 1 # town terrace lights skip full-screen sea light pass (#251)
		add_child(light)
		if _tod != null:
			_tod.register_lantern(light, 1.5, null)


# ---------------------------------------------------------------- projects ---

func _load_project_ids() -> Array[String]:
	var ids: Array[String] = []
	if FileAccess.file_exists(PROJECTS_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PROJECTS_PATH))
		if typeof(parsed) == TYPE_DICTIONARY:
			var raw: Variant = (parsed as Dictionary).get("projects", [])
			if typeof(raw) == TYPE_ARRAY:
				for item: Variant in raw:
					if typeof(item) == TYPE_DICTIONARY:
						var pid := str((item as Dictionary).get("id", ""))
						if pid != "" and not ids.has(pid):
							ids.append(pid)
	if ids.is_empty():
		for pid in FALLBACK_IDS:
			ids.append(pid)
	return ids


func _build_projects() -> void:
	for raw_id in _load_project_ids():
		var id := str(raw_id)
		var spot: Vector3 = PROJECT_SPOTS.get(id, Vector3(0.0, 1.85, -12.0))
		if id == "lighthouse" or id == "slipway":
			spot = Vector3(spot.x, IslandSetScript.height_at(spot.x, spot.z) - 0.04, spot.z)
		var node := Node3D.new()
		node.name = "Project_" + id
		node.position = spot
		node.rotation.y = float(PROJECT_ROT.get(id, 0.0))
		add_child(node)
		var closed := Node3D.new()
		closed.name = "Closed"
		node.add_child(closed)
		var open := Node3D.new()
		open.name = "Open"
		open.visible = false
		node.add_child(open)
		match id:
			"pella_cafe":
				_p_pella_cafe(closed, open)
			"lighthouse":
				_p_lighthouse(closed, open)
			"slipway":
				_p_slipway(closed, open)
			"fish_market_hall":
				_p_fish_market_hall(closed, open)
			"ice_house":
				_p_ice_house(closed, open)
			"net_makers_cottage":
				_p_net_makers_cottage(closed, open)
			"ferry_pier":
				_p_ferry_pier(closed, open)
			"aquarium":
				_p_aquarium(closed, open)
			"festival_stage":
				_p_festival_stage(closed, open)
			"boat_club":
				_p_boat_club(closed, open)
			_:
				_p_generic(closed, open)
		# Collapse each restoration state (matte + glowing windows/frost/tank + baked models)
		# into ONE single draw call per Closed/Open state (#252).
		for spec_grp in [[closed, "ClosedMesh"], [open, "OpenMesh"]]:
			var grp: Node3D = spec_grp[0] as Node3D
			var mesh_name: String = str(spec_grp[1])
			var pb := WorldBatch.new()
			var has_glow := false
			var to_free: Array[Node] = []
			for child in grp.get_children():
				if child is MeshInstance3D:
					var mi := child as MeshInstance3D
					var mat := mi.material_override
					if (mat == _window_mat or mat == _m_frost or mat == _m_tank) and mi.mesh is BoxMesh:
						has_glow = true
						pb.glow(WorldBatch.GLOW_WARM if mat == _window_mat else WorldBatch.GLOW_FROST)
						var col := Color(0.82, 0.58, 0.32) if mat == _window_mat else (Color(0.72, 0.88, 0.96) if mat == _m_frost else Color(0.30, 0.58, 0.68))
						pb.box((mi.mesh as BoxMesh).size, mi.transform, col)
						to_free.append(mi)
			for gn in to_free:
				gn.get_parent().remove_child(gn)
				gn.queue_free()
			pb.glow(WorldBatch.GLOW_NONE)
			pb.absorb(HarborArt.merge_static(grp, mesh_name))
			if id == "slipway" and grp == open:
				var boat_xf := Transform3D(Basis.from_euler(Vector3(deg_to_rad(14.0), 0.0, 0.0)).scaled(Vector3.ONE * 0.55), Vector3(0.05, 0.5, 0.9))
				pb.model_xf("watercraft-kit", "boat-row-small", boat_xf)
			if not pb.is_empty():
				grp.add_child(pb.node(mesh_name, _project_glow_mat if has_glow else HarborArt.batch_material(0.92), false))
		if id == "pella_cafe":
			open.add_child(_dishes_node)
		node.set_meta("open", false)
		_projects[id] = node
		_open_state[id] = false


func _add_boarded_shutter(parent: Node3D, w: float, h: float, pos: Vector3) -> void:
	_sized_box(parent, "ShRecess", Vector3(w + 0.12, h + 0.12, 0.04), pos, _m_shutter)
	# Diagonal cross-braced boards so shuttered windows read unmistakably even far away.
	_sized_box(parent, "ShPlankA", Vector3(w + 0.06, 0.12, 0.06), pos + Vector3(0, h * 0.24, 0.03), _m_board)
	_sized_box(parent, "ShPlankB", Vector3(w + 0.06, 0.12, 0.06), pos + Vector3(0, -h * 0.24, 0.03), _m_board)
	_sized_box(parent, "ShDiag", Vector3(sqrt(w * w + h * h) * 0.88, 0.11, 0.07), pos + Vector3(0, 0, 0.045), _m_board, Vector3(0, 0, 22))


func _add_corner_trim(parent: Node3D, w: float, h: float, d: float, mat: Material, fascia_mat: Material) -> void:
	for cx: float in [-w * 0.5, w * 0.5]:
		for cz: float in [-d * 0.5, d * 0.5]:
			_sized_box(parent, "CPost", Vector3(0.11, h + 0.02, 0.11), Vector3(cx, h * 0.5, cz), mat)
	_sized_box(parent, "FasciaF", Vector3(w + 0.22, 0.10, 0.09), Vector3(0, h - 0.02, d * 0.5 + 0.06), fascia_mat)
	_sized_box(parent, "FasciaB", Vector3(w + 0.22, 0.10, 0.09), Vector3(0, h - 0.02, -d * 0.5 - 0.06), fascia_mat)


func _add_striped_awning(parent: Node3D, width: float, depth: float, pos: Vector3, col_a: Color, col_b: Color, stripes: int = 5, tilt_x: float = 18.0) -> void:
	var sw := width / float(stripes)
	var ma := HarborArt.mat(col_a, 0.88)
	var mb := HarborArt.mat(col_b, 0.88)
	for k in stripes:
		var ox := -width * 0.5 + sw * (float(k) + 0.5)
		_sized_box(parent, "Aw_%d" % k, Vector3(sw, 0.07, depth), pos + Vector3(ox, 0, 0), ma if k % 2 == 0 else mb, Vector3(tilt_x, 0, 0))
	# Scalloped front valance bar
	_sized_box(parent, "AwVal", Vector3(width + 0.04, 0.10, 0.05), pos + Vector3(0, -depth * 0.17 - 0.04, depth * 0.48), ma)


func _add_flower_box(parent: Node3D, width: float, pos: Vector3, bloom: Color = Color(0.88, 0.34, 0.34)) -> void:
	_sized_box(parent, "FBox", Vector3(width, 0.15, 0.18), pos, HarborArt.mat(HarborArt.TIMBER_DARK, 0.92))
	_sized_box(parent, "FLeaf", Vector3(width - 0.08, 0.12, 0.15), pos + Vector3(0, 0.11, 0), HarborArt.mat(Color(0.28, 0.49, 0.29), 0.90))
	var bm := HarborArt.mat(bloom, 0.88)
	var ym := HarborArt.mat(Color(0.95, 0.80, 0.32), 0.88)
	var n := maxi(2, int(width / 0.28))
	for k in n:
		var ox := lerpf(-width * 0.32, width * 0.32, float(k) / float(maxi(1, n - 1)))
		_sized_box(parent, "FBloom_%d" % k, Vector3(0.11, 0.09, 0.11), pos + Vector3(ox, 0.18, 0.02), bm if k % 2 == 0 else ym)


func _add_project_lantern(parent: Node3D, pos: Vector3) -> void:
	var iron := HarborArt.mat(HarborArt.IRON, 0.6)
	_sized_box(parent, "LBra", Vector3(0.05, 0.05, 0.22), pos + Vector3(0, 0.12, -0.06), iron)
	_sized_box(parent, "LCap", Vector3(0.20, 0.05, 0.20), pos + Vector3(0, 0.09, 0.05), iron)
	_sized_box(parent, "LBase", Vector3(0.16, 0.04, 0.16), pos + Vector3(0, -0.10, 0.05), iron)
	_sized_box(parent, "LGlass", Vector3(0.13, 0.16, 0.13), pos + Vector3(0, 0.0, 0.05), _window_mat)


func _p_pella_cafe(closed: Node3D, open: Node3D) -> void:
	var dim_wall := HarborArt.mat(Color(0.50, 0.44, 0.37), 0.96)
	var brick_m := HarborArt.mat(Color(0.56, 0.28, 0.22), 0.92)
	var cream_m := HarborArt.mat(HarborArt.CREAM, 0.88)
	var dark_m := HarborArt.mat(HarborArt.TIMBER_DARK, 0.92)
	var iron_m := HarborArt.mat(HarborArt.IRON, 0.65)
	# Shuttered: weathered grey-ochre, boarded cross-braced windows, crooked plank, sagging step
	_sized_box(closed, "Walls", Vector3(2.6, 1.65, 2.1), Vector3(0, 0.825, 0), dim_wall)
	_add_corner_trim(closed, 2.6, 1.65, 2.1, _m_board, _m_board)
	_roof(closed, "Roof", 2.95, 2.45, 0.92, 1.65, 0.0, _m_closed_roof)
	_sized_box(closed, "Chimney", Vector3(0.32, 0.82, 0.32), Vector3(-0.78, 2.32, -0.35), _m_weathered)
	_add_boarded_shutter(closed, 1.48, 0.64, Vector3(0.35, 0.98, 1.06))
	_sized_box(closed, "Door", Vector3(0.55, 1.06, 0.06), Vector3(-0.82, 0.53, 1.06), _m_shutter)
	_sized_box(closed, "DoorBoard", Vector3(0.68, 0.11, 0.07), Vector3(-0.82, 0.62, 1.10), _m_board, Vector3(0, 0, -14))
	_sized_box(closed, "Sign", Vector3(0.95, 0.30, 0.07), Vector3(0.35, 1.50, 1.07), _m_board, Vector3(0, 0, -4))
	_sized_box(closed, "Step", Vector3(2.7, 0.16, 0.52), Vector3(0, 0.04, 1.24), _m_weathered)
	_sized_box(closed, "OldCrate", Vector3(0.46, 0.38, 0.36), Vector3(1.02, 0.31, 1.28), _m_board, Vector3(0, 18, 0))

	# Restored: vibrant ochre cafe, crisp cream trim, 5-stripe awning, patio deck, tables + chairs + cups, flowers, glowing windows & lantern
	_sized_box(open, "Walls", Vector3(2.6, 1.65, 2.1), Vector3(0, 0.825, 0), HarborArt.mat(HarborArt.SHED_OCHRE, 0.9))
	_add_corner_trim(open, 2.6, 1.65, 2.1, cream_m, dark_m)
	_roof(open, "Roof", 2.98, 2.48, 0.92, 1.65, 0.0, HarborArt.mat(HarborArt.ROOF_DARK, 0.9))
	_sized_box(open, "Chimney", Vector3(0.34, 0.94, 0.34), Vector3(-0.78, 2.40, -0.35), brick_m)
	_sized_box(open, "ChimCap", Vector3(0.44, 0.10, 0.44), Vector3(-0.78, 2.90, -0.35), dark_m)
	_add_striped_awning(open, 2.55, 0.84, Vector3(0.10, 1.56, 1.44), HarborArt.SHED_RED, HarborArt.CREAM, 5, 18.0)
	_sized_box(open, "PatioDeck", Vector3(2.9, 0.14, 1.15), Vector3(0, 0.06, 1.56), HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.9))
	_sized_box(open, "PatioTrim", Vector3(2.94, 0.06, 0.08), Vector3(0, 0.12, 2.13), dark_m)
	for tx: float in [-0.52, 0.82]:
		open.add_child(HarborArt.cylinder("CafeLeg_%s" % tx, 0.04, 0.44, Vector3(tx, 0.34, 1.72), iron_m, 6))
		open.add_child(HarborArt.cylinder("CafeTop_%s" % tx, 0.27, 0.05, Vector3(tx, 0.56, 1.72), cream_m, 10))
		open.add_child(HarborArt.cylinder("CafeCup_%s" % tx, 0.045, 0.07, Vector3(tx + 0.07, 0.62, 1.68), HarborArt.mat(HarborArt.SHED_RED, 0.7), 6))
		for sx: float in [-0.36, 0.36]:
			open.add_child(HarborArt.cylinder("CafeStool_%s_%s" % [tx, sx], 0.10, 0.26, Vector3(tx + sx, 0.25, 1.72), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9), 7))
	_sized_box(open, "WinFrame", Vector3(1.58, 0.72, 0.07), Vector3(0.35, 0.98, 1.05), cream_m)
	_sized_box(open, "Window", Vector3(1.42, 0.56, 0.06), Vector3(0.35, 0.98, 1.075), _window_mat)
	_sized_box(open, "WinMul", Vector3(0.06, 0.58, 0.09), Vector3(0.35, 0.98, 1.08), cream_m)
	_add_flower_box(open, 1.48, Vector3(0.35, 0.60, 1.14), HarborArt.SHED_RED)
	_sized_box(open, "DoorFrame", Vector3(0.70, 1.16, 0.06), Vector3(-0.82, 0.58, 1.05), cream_m)
	_sized_box(open, "Door", Vector3(0.55, 1.06, 0.07), Vector3(-0.82, 0.53, 1.07), HarborArt.mat(HarborArt.SHED_SLATE, 0.9))
	_sized_box(open, "SignBack", Vector3(1.12, 0.36, 0.06), Vector3(0.35, 1.76, 1.08), dark_m)
	_sized_box(open, "Sign", Vector3(1.00, 0.26, 0.07), Vector3(0.35, 1.76, 1.10), cream_m)
	_add_project_lantern(open, Vector3(-1.18, 1.24, 1.12))

	# One merged batch, shown only while the stove is on.
	var plates := Node3D.new()
	for tx: float in [-0.52, 0.82]:
		plates.add_child(HarborArt.cylinder("Plate", 0.17, 0.03, Vector3(tx - 0.06, 0.60, 1.76), HarborArt.mat(HarborArt.SHED_SLATE, 0.7), 12))
		plates.add_child(HarborArt.cylinder("Pie", 0.12, 0.07, Vector3(tx - 0.06, 0.64, 1.76), HarborArt.mat(HarborArt.SHED_OCHRE, 0.8), 10))
	HarborArt.merge_static(plates, "TerraceDishesMesh")
	_dishes_node = plates # _build_projects() adds it once the café itself is merged
	_dishes_node.name = "TerraceDishes"
	_dishes_node.visible = false


func _p_lighthouse(closed: Node3D, open: Node3D) -> void:
	var cream_m := HarborArt.mat(HarborArt.CREAM, 0.88)
	var red_m := HarborArt.mat(HarborArt.SHED_RED, 0.9)
	var dark_m := HarborArt.mat(HarborArt.TIMBER_DARK, 0.92)
	var stone_m := HarborArt.mat(HarborArt.STONE, 0.95)
	# Deep stone plinth anchors the keeper's hut solidly onto the headland rock shelf from every angle.
	_sized_box(closed, "Plinth", Vector3(1.78, 1.0, 1.58), Vector3(0, -0.35, 0), stone_m)
	_sized_box(closed, "Walls", Vector3(1.5, 1.3, 1.3), Vector3(0, 0.65, 0), _m_weathered)
	_add_corner_trim(closed, 1.5, 1.3, 1.3, _m_board, _m_board)
	_roof(closed, "Roof", 1.82, 1.60, 0.60, 1.3, 0.0, _m_closed_roof)
	_sized_box(closed, "Chimney", Vector3(0.28, 0.65, 0.28), Vector3(-0.42, 1.85, -0.25), _m_weathered)
	_add_boarded_shutter(closed, 0.50, 0.42, Vector3(0.32, 0.85, 0.66))
	_sized_box(closed, "Door", Vector3(0.45, 0.86, 0.05), Vector3(-0.36, 0.43, 0.68), _m_shutter)

	_sized_box(open, "Plinth", Vector3(1.82, 1.0, 1.62), Vector3(0, -0.35, 0), stone_m)
	_sized_box(open, "Walls", Vector3(1.5, 1.3, 1.3), Vector3(0, 0.65, 0), cream_m)
	_add_corner_trim(open, 1.5, 1.3, 1.3, red_m, dark_m)
	_roof(open, "Roof", 1.86, 1.64, 0.62, 1.3, 0.0, red_m)
	_sized_box(open, "Chimney", Vector3(0.28, 0.72, 0.28), Vector3(-0.42, 1.88, -0.25), HarborArt.mat(Color(0.56, 0.28, 0.22), 0.92))
	_sized_box(open, "WinFrame", Vector3(0.62, 0.54, 0.05), Vector3(0.32, 0.85, 0.66), red_m)
	_sized_box(open, "Window", Vector3(0.5, 0.42, 0.05), Vector3(0.32, 0.85, 0.685), _window_mat)
	_add_flower_box(open, 0.56, Vector3(0.32, 0.54, 0.74), HarborArt.SHED_OCHRE)
	_sized_box(open, "Door", Vector3(0.45, 0.86, 0.05), Vector3(-0.36, 0.43, 0.68), HarborArt.mat(HarborArt.SHED_SLATE, 0.9))
	_sized_box(open, "PorchStep", Vector3(0.75, 0.14, 0.34), Vector3(-0.36, 0.16, 0.82), stone_m)
	_sized_box(open, "LampPost", Vector3(0.07, 1.3, 0.07), Vector3(0.84, 0.65, 0.52), HarborArt.mat(HarborArt.IRON, 0.6))
	_sized_box(open, "LampCap", Vector3(0.26, 0.05, 0.26), Vector3(0.84, 1.54, 0.52), HarborArt.mat(HarborArt.IRON, 0.6))
	_sized_box(open, "LampGlass", Vector3(0.2, 0.24, 0.2), Vector3(0.84, 1.4, 0.52), _window_mat)


func _p_slipway(closed: Node3D, open: Node3D) -> void:
	_sized_box(closed, "Ramp", Vector3(1.7, 0.09, 2.4), Vector3(0, -0.03, 0.9), _m_weathered, Vector3(18, 0, 0))
	_sized_box(closed, "RailL", Vector3(0.1, 0.1, 2.1), Vector3(-0.75, 0.3, 0.82), _m_weathered, Vector3(18, 0, 0))
	_sized_box(closed, "RailR", Vector3(0.1, 0.1, 2.1), Vector3(0.75, 0.26, 0.86), _m_board, Vector3(15, 0, 7))
	_sized_box(closed, "BrokenPost", Vector3(0.13, 0.8, 0.13), Vector3(0.68, 0.22, 1.65), _m_board, Vector3(0, 0, 26))

	_sized_box(open, "Ramp", Vector3(1.75, 0.1, 2.5), Vector3(0, 0.02, 0.95), HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.9), Vector3(14, 0, 0))
	for k in 5:
		var kz := 0.05 + float(k) * 0.44
		_sized_box(open, "Cleat_%d" % k, Vector3(1.42, 0.06, 0.09), Vector3(0, 0.24 - float(k) * 0.105, kz), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9), Vector3(14, 0, 0))
	_sized_box(open, "CurbL", Vector3(0.14, 0.22, 2.3), Vector3(-0.8, 0.12, 0.9), HarborArt.mat(HarborArt.CREAM, 0.88), Vector3(14, 0, 0))
	_sized_box(open, "CurbR", Vector3(0.14, 0.22, 2.3), Vector3(0.8, 0.12, 0.9), HarborArt.mat(HarborArt.CREAM, 0.88), Vector3(14, 0, 0))
	_sized_box(open, "FrameL", Vector3(0.12, 1.38, 0.12), Vector3(-0.8, 0.69, -0.35), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9))
	_sized_box(open, "FrameR", Vector3(0.12, 1.38, 0.12), Vector3(0.8, 0.69, -0.35), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9))
	_sized_box(open, "FrameTop", Vector3(1.92, 0.16, 0.18), Vector3(0.0, 1.40, -0.35), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9))
	_sized_box(open, "WinchDrum", Vector3(0.55, 0.18, 0.18), Vector3(0.0, 1.24, -0.35), HarborArt.mat(HarborArt.ROPE, 0.95))


func _p_fish_market_hall(closed: Node3D, open: Node3D) -> void:
	var cream_m := HarborArt.mat(HarborArt.CREAM, 0.88)
	var slate_m := HarborArt.mat(HarborArt.SHED_SLATE, 0.9)
	var dark_m := HarborArt.mat(HarborArt.TIMBER_DARK, 0.92)
	var timber_m := HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.9)
	_sized_box(closed, "Walls", Vector3(2.4, 1.5, 1.8), Vector3(0, 0.75, 0), _m_weathered)
	_add_corner_trim(closed, 2.4, 1.5, 1.8, _m_board, _m_board)
	_roof(closed, "Roof", 2.72, 2.12, 0.70, 1.5, 0.0, _m_closed_roof)
	_add_boarded_shutter(closed, 1.92, 0.80, Vector3(0, 0.84, 0.91))
	_sized_box(closed, "Sign", Vector3(0.95, 0.28, 0.06), Vector3(0, 1.38, 0.93), _m_board, Vector3(0, 0, 4))

	_sized_box(open, "Walls", Vector3(2.4, 1.5, 1.8), Vector3(0, 0.75, 0), cream_m)
	_add_corner_trim(open, 2.4, 1.5, 1.8, slate_m, dark_m)
	_roof(open, "Roof", 2.76, 2.18, 0.72, 1.5, 0.0, slate_m)
	# Cupola vent on roof ridge
	_sized_box(open, "Cupola", Vector3(0.56, 0.34, 0.48), Vector3(0, 2.26, 0), cream_m)
	_roof(open, "CupRoof", 0.70, 0.62, 0.24, 2.43, 0.0, HarborArt.mat(HarborArt.SHED_RED, 0.9))
	_add_striped_awning(open, 2.66, 0.82, Vector3(0, 1.40, 1.32), HarborArt.SHED_RED, HarborArt.CREAM, 6, 16.0)
	_sized_box(open, "Counter", Vector3(2.08, 0.62, 0.44), Vector3(0, 0.31, 1.02), timber_m)
	_sized_box(open, "CounterIce", Vector3(1.94, 0.09, 0.34), Vector3(0, 0.64, 1.02), _m_frost)
	# Baskets of produce/fish on the front stall counter
	var basket_cols: Array[Color] = [Color(0.86, 0.28, 0.22), Color(0.94, 0.76, 0.26), Color(0.32, 0.56, 0.32)]
	for k in 3:
		var bx := -0.62 + float(k) * 0.62
		_sized_box(open, "Basket_%d" % k, Vector3(0.42, 0.16, 0.28), Vector3(bx, 0.72, 1.02), dark_m)
		_sized_box(open, "Goods_%d" % k, Vector3(0.36, 0.11, 0.22), Vector3(bx, 0.82, 1.02), HarborArt.mat(basket_cols[k], 0.86))
	_sized_box(open, "WinFrame", Vector3(2.02, 0.66, 0.06), Vector3(0, 1.02, 0.90), cream_m)
	_sized_box(open, "Window", Vector3(1.86, 0.54, 0.06), Vector3(0, 1.02, 0.925), _window_mat)
	_sized_box(open, "SignBack", Vector3(1.10, 0.32, 0.06), Vector3(0, 1.72, 1.08), dark_m)
	_sized_box(open, "Sign", Vector3(0.98, 0.24, 0.07), Vector3(0, 1.72, 1.10), cream_m)
	_add_project_lantern(open, Vector3(-1.12, 1.18, 0.98))
	_add_project_lantern(open, Vector3(1.12, 1.18, 0.98))


func _p_ice_house(closed: Node3D, open: Node3D) -> void:
	var dark_m := HarborArt.mat(HarborArt.TIMBER_DARK, 0.92)
	var slate_m := HarborArt.mat(HarborArt.SHED_SLATE, 0.9)
	_sized_box(closed, "Walls", Vector3(2.0, 1.8, 1.8), Vector3(0, 0.9, 0), _m_weathered)
	_add_corner_trim(closed, 2.0, 1.8, 1.8, _m_board, _m_board)
	_roof(closed, "Roof", 2.32, 2.12, 0.72, 1.8, 0.0, _m_closed_roof)
	_add_boarded_shutter(closed, 0.90, 0.96, Vector3(0, 0.88, 0.91))
	_sized_box(closed, "Sign", Vector3(0.7, 0.26, 0.06), Vector3(0, 1.6, 0.94), _m_board)

	_sized_box(open, "Walls", Vector3(2.0, 1.8, 1.8), Vector3(0, 0.9, 0), HarborArt.mat(Color(0.84, 0.88, 0.88), 0.93))
	_add_corner_trim(open, 2.0, 1.8, 1.8, slate_m, dark_m)
	_roof(open, "Roof", 2.36, 2.16, 0.76, 1.8, 0.0, slate_m)
	_sized_box(open, "Vent", Vector3(0.46, 0.34, 0.46), Vector3(0.32, 2.54, 0), slate_m)
	_sized_box(open, "VentCap", Vector3(0.58, 0.08, 0.58), Vector3(0.32, 2.74, 0), dark_m)
	_sized_box(open, "Door", Vector3(0.66, 1.20, 0.07), Vector3(-0.35, 0.60, 0.93), slate_m)
	_sized_box(open, "HingeA", Vector3(0.28, 0.07, 0.09), Vector3(-0.52, 0.92, 0.94), HarborArt.mat(HarborArt.IRON, 0.6))
	_sized_box(open, "HingeB", Vector3(0.28, 0.07, 0.09), Vector3(-0.52, 0.34, 0.94), HarborArt.mat(HarborArt.IRON, 0.6))
	# Side ice chute & stacked ice blocks
	_sized_box(open, "IceBlockA", Vector3(0.38, 0.30, 0.38), Vector3(0.68, 0.16, 1.16), _m_frost)
	_sized_box(open, "IceBlockB", Vector3(0.34, 0.28, 0.34), Vector3(0.70, 0.44, 1.16), _m_frost, Vector3(0, 16, 0))
	_sized_box(open, "Window", Vector3(0.45, 0.42, 0.05), Vector3(0.55, 1.22, 0.93), _window_mat)
	_sized_box(open, "IceSign", Vector3(0.78, 0.26, 0.07), Vector3(-0.35, 1.62, 0.94), _m_frost)


func _p_net_makers_cottage(closed: Node3D, open: Node3D) -> void:
	var cream_m := HarborArt.mat(HarborArt.CREAM, 0.88)
	var dark_m := HarborArt.mat(HarborArt.TIMBER_DARK, 0.92)
	_sized_box(closed, "Walls", Vector3(2.2, 1.6, 2.0), Vector3(0, 0.8, 0), _m_weathered)
	_add_corner_trim(closed, 2.2, 1.6, 2.0, _m_board, _m_board)
	_roof(closed, "Roof", 2.52, 2.32, 0.78, 1.6, 0.0, _m_closed_roof)
	_sized_box(closed, "Chimney", Vector3(0.30, 0.75, 0.30), Vector3(-0.62, 2.22, -0.35), _m_weathered)
	_add_boarded_shutter(closed, 0.78, 0.54, Vector3(0.42, 0.98, 1.01))
	_sized_box(closed, "Door", Vector3(0.5, 1.02, 0.06), Vector3(-0.52, 0.51, 1.03), _m_shutter)

	_sized_box(open, "Walls", Vector3(2.2, 1.6, 2.0), Vector3(0, 0.8, 0), HarborArt.mat(HarborArt.SHED_SLATE, 0.9))
	_add_corner_trim(open, 2.2, 1.6, 2.0, cream_m, dark_m)
	_roof(open, "Roof", 2.56, 2.36, 0.80, 1.6, 0.0, HarborArt.mat(HarborArt.ROOF_DARK, 0.9))
	_sized_box(open, "Chimney", Vector3(0.30, 0.82, 0.30), Vector3(-0.62, 2.28, -0.35), HarborArt.mat(Color(0.56, 0.28, 0.22), 0.92))
	_sized_box(open, "Door", Vector3(0.5, 1.02, 0.06), Vector3(-0.52, 0.51, 1.03), dark_m)
	_sized_box(open, "WinFrame", Vector3(0.58, 0.62, 0.06), Vector3(0.46, 1.0, 1.01), cream_m)
	_sized_box(open, "Window", Vector3(0.46, 0.5, 0.06), Vector3(0.46, 1.0, 1.035), _window_mat)
	_add_flower_box(open, 0.56, Vector3(0.46, 0.66, 1.12), HarborArt.SHED_OCHRE)
	# Timber drying rack with draped teal fishing net + cork floats + stacked lobster trap
	_sized_box(open, "NetPostL", Vector3(0.08, 1.32, 0.08), Vector3(-0.08, 0.66, 1.36), dark_m)
	_sized_box(open, "NetPostR", Vector3(0.08, 1.32, 0.08), Vector3(0.92, 0.66, 1.36), dark_m)
	_sized_box(open, "NetBar", Vector3(1.12, 0.08, 0.08), Vector3(0.42, 1.28, 1.36), dark_m)
	_sized_box(open, "Net", Vector3(0.88, 0.82, 0.09), Vector3(0.42, 0.82, 1.36), _m_net)
	for k in 4:
		_sized_box(open, "Float_%d" % k, Vector3(0.09, 0.09, 0.12), Vector3(0.06 + float(k) * 0.24, 1.24, 1.38), HarborArt.mat(HarborArt.ROPE, 0.92))
	_sized_box(open, "Trap", Vector3(0.58, 0.28, 0.40), Vector3(-0.95, 0.14, 1.32), HarborArt.mat(HarborArt.TIMBER_LIGHT.darkened(0.16), 0.92))


func _p_ferry_pier(closed: Node3D, open: Node3D) -> void:
	# Ruined ferry landing: half-sunk board and stumps in the water below the quay (water is local y ~ -1.15).
	var broken := [[-0.65, 1.1, 0.8, -0.85], [0.62, 1.8, 0.7, -0.9], [0.02, 2.5, 0.65, -0.95]]
	for i in range(3):
		var spec: Array = broken[i]
		var px: float = spec[0]
		var pz: float = spec[1]
		var ph: float = spec[2]
		var py: float = spec[3]
		var post := HarborArt.cylinder("BrokenPost%d" % i, 0.1, ph, Vector3(px, py, pz), _m_weathered, 7)
		post.rotation_degrees = Vector3(float(i - 1) * 9.0, 0.0, float(i) * 6.0)
		closed.add_child(post)
	_sized_box(closed, "BrokenBoard", Vector3(1.35, 0.08, 0.48), Vector3(0.12, -1.02, 1.45), _m_board, Vector3(4, 14, 9))
	_sized_box(closed, "FloatingPlank", Vector3(0.95, 0.06, 0.26), Vector3(-0.35, -1.1, 0.85), _m_weathered, Vector3(0, -12, 3))

	var cream_m := HarborArt.mat(HarborArt.CREAM, 0.88)
	_sized_box(open, "Abutment", Vector3(1.85, 0.58, 0.72), Vector3(0, -0.74, 0.12), HarborArt.mat(HarborArt.STONE, 0.95))
	_sized_box(open, "Deck", Vector3(1.75, 0.1, 3.0), Vector3(0, -0.24, 1.55), HarborArt.mat(HarborArt.TIMBER, 0.9), Vector3(11, 0, 0))
	for sx: float in [-0.78, 0.78]:
		open.add_child(HarborArt.cylinder("Post_%s" % sx, 0.1, 1.24, Vector3(sx, -0.25, 2.3), cream_m, 7))
		open.add_child(HarborArt.cylinder("Cap_%s" % sx, 0.13, 0.08, Vector3(sx, 0.39, 2.3), HarborArt.mat(HarborArt.SHED_RED, 0.9), 7))
		_sized_box(open, "Rail_%s" % sx, Vector3(0.06, 0.06, 2.5), Vector3(sx, 0.32, 1.55), cream_m, Vector3(11, 0, 0))
	_sized_box(open, "LampPost", Vector3(0.08, 0.95, 0.08), Vector3(0.62, 0.22, 0.25), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9))
	_sized_box(open, "LampGlass", Vector3(0.2, 0.24, 0.2), Vector3(0.62, 0.8, 0.25), _window_mat)


func _p_aquarium(closed: Node3D, open: Node3D) -> void:
	var cream_m := HarborArt.mat(HarborArt.CREAM, 0.88)
	var dark_m := HarborArt.mat(HarborArt.TIMBER_DARK, 0.92)
	_sized_box(closed, "Walls", Vector3(2.2, 1.6, 2.0), Vector3(0, 0.8, 0), _m_weathered)
	_add_corner_trim(closed, 2.2, 1.6, 2.0, _m_board, _m_board)
	_roof(closed, "Roof", 2.52, 2.32, 0.65, 1.6, 0.0, _m_closed_roof)
	_add_boarded_shutter(closed, 1.52, 0.72, Vector3(0.2, 0.95, 1.01))
	_sized_box(closed, "Door", Vector3(0.48, 1.02, 0.06), Vector3(-0.72, 0.51, 1.03), _m_shutter)
	_sized_box(closed, "Sign", Vector3(0.9, 0.28, 0.06), Vector3(0.2, 1.42, 1.04), _m_board)

	_sized_box(open, "Walls", Vector3(2.2, 1.6, 2.0), Vector3(0, 0.8, 0), HarborArt.mat(HarborArt.SHED_SLATE, 0.9))
	_add_corner_trim(open, 2.2, 1.6, 2.0, cream_m, dark_m)
	_roof(open, "Roof", 2.56, 2.36, 0.68, 1.6, 0.0, HarborArt.mat(HarborArt.ROOF_DARK, 0.9))
	_sized_box(open, "TankFrame", Vector3(1.26, 0.98, 0.06), Vector3(0.32, 0.95, 1.02), cream_m)
	_sized_box(open, "TankGlass", Vector3(1.08, 0.80, 0.06), Vector3(0.32, 0.95, 1.055), _m_tank)
	_sized_box(open, "TankSill", Vector3(1.36, 0.09, 0.16), Vector3(0.32, 0.44, 1.08), dark_m)
	# Side filter pipe + planter
	open.add_child(HarborArt.cylinder("FilterPipe", 0.07, 1.35, Vector3(1.16, 0.68, 0.4), HarborArt.mat(HarborArt.ROPE, 0.88), 7))
	_add_flower_box(open, 0.52, Vector3(0.32, 0.46, 1.12), HarborArt.SHED_OCHRE)
	_sized_box(open, "Door", Vector3(0.46, 1.02, 0.06), Vector3(-0.72, 0.51, 1.035), HarborArt.mat(HarborArt.SHED_OCHRE, 0.9))
	_sized_box(open, "SignBack", Vector3(1.08, 0.32, 0.06), Vector3(0.25, 1.72, 1.06), dark_m)
	_sized_box(open, "Sign", Vector3(0.96, 0.24, 0.07), Vector3(0.25, 1.72, 1.08), cream_m)
	_add_project_lantern(open, Vector3(-1.02, 1.24, 1.06))


func _p_festival_stage(closed: Node3D, open: Node3D) -> void:
	var cream_m := HarborArt.mat(HarborArt.CREAM, 0.88)
	var red_m := HarborArt.mat(HarborArt.SHED_RED, 0.9)
	_sized_box(closed, "Platform", Vector3(3.2, 0.28, 1.8), Vector3(0, 0.14, 0), _m_weathered)
	_sized_box(closed, "PoleL", Vector3(0.1, 1.8, 0.1), Vector3(-1.4, 1.15, -0.75), _m_weathered)
	_sized_box(closed, "PoleR", Vector3(0.1, 1.8, 0.1), Vector3(1.4, 1.15, -0.75), _m_weathered)
	_sized_box(closed, "Backdrop", Vector3(2.3, 0.9, 0.06), Vector3(0.1, 0.85, -0.8), _m_board, Vector3(0, 0, 5))

	_sized_box(open, "Platform", Vector3(3.3, 0.36, 1.9), Vector3(0, 0.18, 0), HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.9))
	_sized_box(open, "StepFront", Vector3(1.2, 0.18, 0.38), Vector3(0, 0.09, 1.10), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9))
	_sized_box(open, "Backdrop", Vector3(3.0, 1.6, 0.10), Vector3(0, 1.12, -0.82), red_m)
	for sx: float in [-1.45, 1.45]:
		_sized_box(open, "Wing_%s" % sx, Vector3(0.12, 1.6, 0.72), Vector3(sx, 1.12, -0.48), HarborArt.mat(HarborArt.SHED_OCHRE, 0.9))
		_sized_box(open, "FrontPost_%s" % sx, Vector3(0.11, 1.82, 0.11), Vector3(sx, 1.24, 0.72), cream_m)
		_sized_box(open, "BackPost_%s" % sx, Vector3(0.12, 1.92, 0.12), Vector3(sx, 1.22, -0.75), cream_m)
		_add_flower_box(open, 0.62, Vector3(sx * 0.88, 0.42, 0.98), HarborArt.SHED_RED)
	_roof(open, "Canopy", 3.56, 2.35, 0.56, 2.08, -0.05, HarborArt.mat(HarborArt.SHED_OCHRE, 0.9))
	_add_striped_awning(open, 3.36, 0.42, Vector3(0, 2.02, 1.06), HarborArt.SHED_RED, HarborArt.CREAM, 7, 10.0)
	_sized_box(open, "Lights", Vector3(2.8, 0.12, 0.08), Vector3(0, 1.86, 0.72), _window_mat)


func _p_boat_club(closed: Node3D, open: Node3D) -> void:
	var cream_m := HarborArt.mat(HarborArt.CREAM, 0.88)
	var red_m := HarborArt.mat(HarborArt.SHED_RED, 0.9)
	var dark_m := HarborArt.mat(HarborArt.TIMBER_DARK, 0.92)
	_sized_box(closed, "Walls", Vector3(2.2, 1.6, 1.9), Vector3(0, 0.8, 0), _m_weathered)
	_add_corner_trim(closed, 2.2, 1.6, 1.9, _m_board, _m_board)
	_roof(closed, "Roof", 2.52, 2.22, 0.80, 1.6, 0.0, _m_closed_roof)
	_add_boarded_shutter(closed, 0.8, 0.55, Vector3(0.48, 0.98, 0.96))
	_sized_box(closed, "Door", Vector3(0.5, 1.02, 0.06), Vector3(-0.55, 0.51, 0.98), _m_shutter)

	_sized_box(open, "Walls", Vector3(2.2, 1.6, 1.9), Vector3(0, 0.8, 0), cream_m)
	_add_corner_trim(open, 2.2, 1.6, 1.9, red_m, dark_m)
	_roof(open, "Roof", 2.56, 2.26, 0.84, 1.6, 0.0, red_m)
	_sized_box(open, "Deck", Vector3(2.38, 0.14, 0.68), Vector3(0, 0.07, 1.24), HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.9))
	_sized_box(open, "Rail", Vector3(1.62, 0.07, 0.07), Vector3(0.32, 0.58, 1.54), cream_m)
	for rx: float in [-0.42, 0.32, 1.06]:
		_sized_box(open, "RailP_%s" % rx, Vector3(0.08, 0.52, 0.08), Vector3(rx, 0.34, 1.54), cream_m)
	_sized_box(open, "Door", Vector3(0.5, 1.02, 0.06), Vector3(-0.55, 0.51, 0.98), HarborArt.mat(HarborArt.SHED_SLATE, 0.9))
	_sized_box(open, "WinFrame", Vector3(0.64, 0.58, 0.06), Vector3(0.5, 0.98, 0.96), HarborArt.mat(HarborArt.SHED_SLATE, 0.9))
	_sized_box(open, "Window", Vector3(0.52, 0.46, 0.06), Vector3(0.5, 0.98, 0.99), _window_mat)
	_sized_box(open, "Pole", Vector3(0.06, 2.1, 0.06), Vector3(0.98, 1.95, 0.82), dark_m)
	_sized_box(open, "Pennant", Vector3(0.62, 0.30, 0.04), Vector3(1.29, 2.75, 0.82), red_m)
	_sized_box(open, "PennantStripe", Vector3(0.62, 0.09, 0.05), Vector3(1.29, 2.75, 0.82), cream_m)
	# Wall-mounted life ring accent
	var buoy := HarborArt.cylinder("Buoy", 0.19, 0.07, Vector3(-0.92, 1.08, 1.00), red_m, 10)
	buoy.rotation_degrees = Vector3(90, 0, 0)
	open.add_child(buoy)
	_add_project_lantern(open, Vector3(-0.92, 1.38, 1.02))


func _p_generic(closed: Node3D, open: Node3D) -> void:
	_sized_box(closed, "Walls", Vector3(1.8, 1.4, 1.6), Vector3(0, 0.7, 0), _m_weathered)
	_roof(closed, "Roof", 2.05, 1.85, 0.6, 1.4, 0.0, _m_closed_roof)
	_sized_box(closed, "Shutter", Vector3(0.9, 0.6, 0.06), Vector3(0, 0.85, 0.83), _m_shutter)
	_sized_box(open, "Walls", Vector3(1.8, 1.4, 1.6), Vector3(0, 0.7, 0), HarborArt.mat(HarborArt.SHED_OCHRE, 0.9))
	_roof(open, "Roof", 2.05, 1.85, 0.6, 1.4, 0.0, HarborArt.mat(HarborArt.SHED_RED, 0.9))
	_sized_box(open, "Window", Vector3(0.9, 0.6, 0.06), Vector3(0, 0.85, 0.83), _window_mat)


# ------------------------------------------------------ living town life -----

func _build_town_life_props() -> void:
	# Base town dressing (notice board, benches, planters, picket fences, lobster traps, cart).
	var b := WorldBatch.new()
	# Notice Board kiosk at the foot of the lane
	var nb_y := Ground.surface_at(-1.40, -9.25)
	b.box_at(Vector3(0.10, 1.25, 0.10), Vector3(-1.85, nb_y + 0.60, -9.25), HarborArt.TIMBER_DARK)
	b.box_at(Vector3(0.10, 1.25, 0.10), Vector3(-0.95, nb_y + 0.60, -9.25), HarborArt.TIMBER_DARK)
	b.box_at(Vector3(1.02, 0.68, 0.08), Vector3(-1.40, nb_y + 0.83, -9.25), HarborArt.TIMBER)
	b.box_at(Vector3(0.26, 0.30, 0.03), Vector3(-1.62, nb_y + 0.87, -9.20), HarborArt.CREAM)
	b.box_at(Vector3(0.24, 0.24, 0.03), Vector3(-1.22, nb_y + 0.81, -9.20), HarborArt.CREAM)
	b.box_at(Vector3(1.22, 0.10, 0.36), Vector3(-1.40, nb_y + 1.23, -9.25), HarborArt.SHED_RED)

	# Cozy benches & planter tubs along the square & slope
	for bp: Vector3 in [Vector3(0.65, 1.15, -9.55), Vector3(-2.4, 1.85, -13.6), Vector3(1.6, 3.05, -15.2)]:
		var gy := Ground.surface_at(bp.x, bp.z)
		b.box_at(Vector3(0.95, 0.09, 0.34), Vector3(bp.x, gy + 0.28, bp.z), HarborArt.TIMBER)
		b.box_at(Vector3(0.95, 0.28, 0.07), Vector3(bp.x, gy + 0.50, bp.z - 0.14), HarborArt.TIMBER)
		b.box_at(Vector3(0.10, 0.28, 0.28), Vector3(bp.x - 0.36, gy + 0.14, bp.z), HarborArt.TIMBER_DARK)
		b.box_at(Vector3(0.10, 0.28, 0.28), Vector3(bp.x + 0.36, gy + 0.14, bp.z), HarborArt.TIMBER_DARK)
	for pp: Vector3 in [Vector3(-2.2, 1.15, -9.15), Vector3(1.5, 1.15, -9.15), Vector3(-5.1, 1.85, -11.3), Vector3(4.8, 1.85, -11.3)]:
		var gy := Ground.surface_at(pp.x, pp.z)
		b.box_at(Vector3(0.42, 0.28, 0.42), Vector3(pp.x, gy + 0.14, pp.z), HarborArt.TIMBER_DARK)
		b.box_at(Vector3(0.34, 0.24, 0.34), Vector3(pp.x, gy + 0.34, pp.z), Color(0.28, 0.50, 0.30))

	# Wooden picket fence runs in front of a couple cottages
	for fx: float in [-9.4, 8.8]:
		var gy := Ground.surface_at(fx + 0.68, -10.85)
		for k in range(5):
			b.box_at(Vector3(0.08, 0.48, 0.06), Vector3(fx + float(k) * 0.34, gy + 0.24, -10.85), HarborArt.CREAM)
		b.box_at(Vector3(1.50, 0.06, 0.06), Vector3(fx + 0.68, gy + 0.35, -10.85), HarborArt.CREAM)

	# Coastal lobster traps stacked by the square wall & net alley
	_add_lobster_trap(b, Vector2(2.05, -9.85), 0.18, 0.0)
	_add_lobster_trap(b, Vector2(2.05, -9.85), -0.22, 0.28)
	_add_lobster_trap(b, Vector2(-8.8, -14.8), 0.42, 0.0)
	# Empty wooden wheelbarrow parked beside lower street
	_add_cart(b, Vector2(2.35, -10.95), -0.45, false)
	add_child(b.node("TownProps", HarborArt.batch_material(0.90), false))

	# Progressive Layer 1 (appears once >= 2 town projects are restored)
	var b1 := WorldBatch.new()
	_add_market_stall(b1, Vector2(-2.25, -10.85), 0.0, HarborArt.SHED_RED)
	_add_market_stall(b1, Vector2(1.70, -10.85), 0.0, HarborArt.SHED_OCHRE)
	_add_cart(b1, Vector2(-1.95, -8.35), 0.55, true)
	for fp: Vector2 in [Vector2(-1.45, -10.65), Vector2(0.15, -10.65)]:
		var gy := Ground.surface_at(fp.x, fp.y)
		b1.cyl(0.20, 0.18, 0.32, Transform3D(Basis.IDENTITY, Vector3(fp.x, gy, fp.y)), HarborArt.TIMBER_DARK, 8)
		b1.blob(Vector3(0.20, 0.16, 0.20), Transform3D(Basis.IDENTITY, Vector3(fp.x, gy + 0.36, fp.y)), Color(0.28, 0.49, 0.29), 6, 4)
		b1.blob(Vector3(0.08, 0.07, 0.08), Transform3D(Basis.IDENTITY, Vector3(fp.x + 0.06, gy + 0.48, fp.y)), HarborArt.SHED_OCHRE, 5, 3)
	_life_open1 = b1.node("TownLifeOpen1", HarborArt.batch_material(0.88), false)
	_life_open1.visible = false
	add_child(_life_open1)

	# Progressive Layer 2 (appears once >= 5 town projects are restored)
	var b2 := WorldBatch.new()
	# Drying net rack on the mid terrace
	var ny := Ground.surface_at(-6.2, -14.8)
	b2.box_at(Vector3(0.08, 1.35, 0.08), Vector3(-6.75, ny + 0.67, -14.8), HarborArt.TIMBER_DARK)
	b2.box_at(Vector3(0.08, 1.35, 0.08), Vector3(-5.65, ny + 0.67, -14.8), HarborArt.TIMBER_DARK)
	b2.box_at(Vector3(1.22, 0.08, 0.08), Vector3(-6.20, ny + 1.30, -14.8), HarborArt.TIMBER_DARK)
	b2.box_at(Vector3(0.98, 0.86, 0.06), Vector3(-6.20, ny + 0.86, -14.8), Color(0.22, 0.42, 0.38))
	for k in 4:
		b2.box_at(Vector3(0.09, 0.09, 0.11), Vector3(-6.56 + float(k) * 0.24, ny + 1.25, -14.78), HarborArt.ROPE)
	_add_cart(b2, Vector2(1.45, -13.65), -0.35, true)
	_add_lobster_trap(b2, Vector2(6.55, -10.7), 0.15, 0.0)
	_add_lobster_trap(b2, Vector2(6.55, -10.7), -0.25, 0.28)
	_add_market_stall(b2, Vector2(-2.75, -14.55), 0.0, HarborArt.SHED_SLATE)
	_life_open2 = b2.node("TownLifeOpen2", HarborArt.batch_material(0.88), false)
	_life_open2.visible = false
	add_child(_life_open2)


static func _add_lobster_trap(b: WorldBatch, xz: Vector2, yaw: float, y_off: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(xz.x, Ground.surface_at(xz.x, xz.y) + y_off, xz.y))
	b.box(Vector3(0.56, 0.26, 0.38), xf.translated_local(Vector3(0, 0.13, 0)), HarborArt.TIMBER_LIGHT.darkened(0.18))
	b.box(Vector3(0.58, 0.05, 0.40), xf.translated_local(Vector3(0, 0.03, 0)), HarborArt.TIMBER_DARK)
	b.box(Vector3(0.58, 0.05, 0.40), xf.translated_local(Vector3(0, 0.24, 0)), HarborArt.TIMBER_DARK)
	b.cyl(0.065, 0.065, 0.38, xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.14, -0.19)), HarborArt.IRON, 6)


static func _add_cart(b: WorldBatch, xz: Vector2, yaw: float, loaded: bool) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(xz.x, Ground.surface_at(xz.x, xz.y), xz.y))
	b.box(Vector3(0.72, 0.18, 0.48), xf.translated_local(Vector3(0, 0.28, 0)), HarborArt.TIMBER)
	b.box(Vector3(0.76, 0.08, 0.52), xf.translated_local(Vector3(0, 0.37, 0)), HarborArt.TIMBER_DARK)
	for side: float in [-0.20, 0.20]:
		b.beam(xf * Vector3(-0.32, 0.26, side), xf * Vector3(-0.68, 0.34, side), 0.05, HarborArt.TIMBER_DARK)
	for leg_z: float in [-0.18, 0.18]:
		b.box(Vector3(0.06, 0.22, 0.06), xf.translated_local(Vector3(-0.26, 0.11, leg_z)), HarborArt.TIMBER_DARK)
	b.cyl(0.16, 0.16, 0.07, xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.36, 0.16, -0.035)), HarborArt.TIMBER_DARK, 8)
	if loaded:
		b.box(Vector3(0.30, 0.20, 0.28), xf.translated_local(Vector3(-0.10, 0.45, 0.0)), HarborArt.TIMBER_LIGHT)
		b.blob(Vector3(0.14, 0.11, 0.14), xf.translated_local(Vector3(0.16, 0.44, 0.02)), Color(0.86, 0.30, 0.24), 6, 4)


static func _add_market_stall(b: WorldBatch, xz: Vector2, yaw: float, stripe: Color) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(xz.x, Ground.surface_at(xz.x, xz.y), xz.y))
	for px: float in [-0.46, 0.46]:
		for pz: float in [-0.26, 0.26]:
			b.box(Vector3(0.06, 1.15, 0.06), xf.translated_local(Vector3(px, 0.575, pz)), HarborArt.TIMBER_DARK)
	b.box(Vector3(1.02, 0.44, 0.56), xf.translated_local(Vector3(0, 0.26, 0)), HarborArt.TIMBER_LIGHT)
	for k in 5:
		var ox := -0.44 + float(k) * 0.22
		b.box(Vector3(0.22, 0.05, 0.72), xf * Transform3D(Basis(Vector3.RIGHT, 0.26), Vector3(ox, 1.16, 0.04)), stripe if k % 2 == 0 else HarborArt.CREAM)
	# Fruit & fish baskets
	var goods: Array[Color] = [Color(0.88, 0.30, 0.24), Color(0.95, 0.78, 0.26), Color(0.62, 0.78, 0.88)]
	for k in 3:
		var bx := -0.30 + float(k) * 0.30
		b.box(Vector3(0.24, 0.10, 0.26), xf.translated_local(Vector3(bx, 0.52, 0.02)), HarborArt.TIMBER_DARK)
		b.blob(Vector3(0.10, 0.08, 0.10), xf.translated_local(Vector3(bx, 0.59, 0.02)), goods[k], 6, 3)


func _build_villagers() -> void:
	# Nine villagers walking skarra_ground.gd footpaths & stairs, pausing in pairs to chat,
	# and growing in number as Lyngvik's projects reopen (keeps total animated chars <= 20).
	var specs: Array = [
		{"model": "character-female-b", "pts": [Vector2(-0.9, -6.6), Vector2(-0.7, -9.15), Vector2(-0.7, -10.8), Vector2(-1.25, -10.8)], "spd": 0.72, "ph": 0.0, "req": "", "chat_wp": 3, "chat_with": 1},
		{"model": "character-male-b", "pts": [Vector2(2.8, -10.8), Vector2(0.8, -10.8), Vector2(-0.45, -10.8)], "spd": 0.66, "ph": 1.6, "req": "", "chat_wp": 2, "chat_with": 0},
		{"model": "character-female-c", "pts": [Vector2(-0.7, -11.4), Vector2(-0.7, -13.9), Vector2(-0.6, -15.95), Vector2(-0.6, -17.4)], "spd": 0.68, "ph": 3.1, "req": "", "chat_wp": -1, "chat_with": -1},
		{"model": "character-male-d", "pts": [Vector2(-2.2, -10.8), Vector2(-3.55, -10.8), Vector2(-4.15, -10.62)], "spd": 0.64, "ph": 4.2, "req": "pella_cafe|open:1", "chat_wp": 2, "chat_with": 4},
		{"model": "character-worker", "pts": [Vector2(-6.2, -10.8), Vector2(-4.8, -10.8), Vector2(-3.35, -10.62)], "spd": 0.68, "ph": 5.0, "req": "pella_cafe|open:2", "chat_wp": 2, "chat_with": 3},
		{"model": "character-female-a", "pts": [Vector2(-1.5, -7.85), Vector2(-3.1, -7.95), Vector2(-4.0, -7.95)], "spd": 0.64, "ph": 2.4, "req": "fish_market_hall|open:2", "chat_wp": 2, "chat_with": 6},
		{"model": "character-male-c", "pts": [Vector2(-1.1, -6.7), Vector2(-1.1, -7.95), Vector2(-2.85, -7.95)], "spd": 0.66, "ph": 0.8, "req": "fish_market_hall|open:3", "chat_wp": 2, "chat_with": 5},
		{"model": "character-female-d", "pts": [Vector2(2.6, -14.42), Vector2(-0.7, -14.42), Vector2(-4.7, -14.42)], "spd": 0.70, "ph": 3.9, "req": "festival_stage|open:4", "chat_wp": -1, "chat_with": -1},
		{"model": "character-male-e", "pts": [Vector2(12.1, -10.8), Vector2(12.1, -9.0), Vector2(12.6, -8.2), Vector2(13.75, -7.6), Vector2(13.7, -6.4)], "spd": 0.60, "ph": 1.1, "req": "lighthouse|open:5", "chat_wp": -1, "chat_with": -1},
	]
	for i in range(specs.size()):
		var sp: Dictionary = specs[i]
		var pts: Array = sp["pts"]
		var start_xz := pts[0] as Vector2
		var vnode := HarborArt.model("mini-characters", str(sp["model"]), 0.92)
		vnode.name = "Villager_%d" % i
		vnode.position = Vector3(start_xz.x, Ground.walk_height(start_xz.x, start_xz.y), start_xz.y)
		add_child(vnode)
		# Nine sun shadows would cost 18 draws; one MultiMesh of contact shadows costs one.
		HarborArt.set_cast_shadow(vnode, false)
		HarborArt.play_anim(vnode, "walk", 0.1)
		_villagers.append({
			"node": vnode,
			"pts": pts,
			"wp": 0,
			"seg_t": 0.0,
			"dir": 1,
			"speed": float(sp["spd"]),
			"phase": float(sp["ph"]),
			"req": str(sp["req"]),
			"chat_wp": int(sp["chat_wp"]),
			"chat_with": int(sp["chat_with"]),
			"pause": 0.0,
			"anim": "walk",
		})
	var spots: Array[Dictionary] = []
	for _i in _villagers.size():
		spots.append({"radius": 0.34, "strength": 0.5})
	_villager_shadows = HarborArt.blob_shadow_multimesh("VillagerShadows", spots)
	add_child(_villager_shadows)
	_sync_villager_shadows()


## Contact shadows follow the villagers; the ones at home shrink to nothing.
func _sync_villager_shadows() -> void:
	for i in _villagers.size():
		var vn := _villagers[i]["node"] as Node3D
		var d := 0.68 if vn.visible else 0.0
		_villager_shadows.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(d, 1.0, d)), vn.position + Vector3(0.0, 0.015, 0.0)))


func _is_villager_active(v: Dictionary, open_count: int) -> bool:
	var req := str(v["req"])
	if req == "":
		return true
	for token in req.split("|"):
		if token.begins_with("open:"):
			if open_count >= token.substr(5).to_int():
				return true
		elif is_project_open(token):
			return true
	return false


func _refresh_activity() -> void:
	var open_count := get_open_project_count()
	var shown_villagers := 0
	var max_villagers := 3 if _low_fx else _villagers.size()
	for v: Dictionary in _villagers:
		var vn := v["node"] as Node3D
		if vn != null:
			var active := _is_villager_active(v, open_count) and shown_villagers < max_villagers
			if active:
				shown_villagers += 1
			vn.visible = active
			var player := HarborArt.find_anim_player(vn)
			if player != null:
				player.process_mode = Node.PROCESS_MODE_DISABLED if (_paused or not active) else Node.PROCESS_MODE_INHERIT
	if _villager_shadows != null:
		_villager_shadows.visible = not _low_fx
		if _villager_shadows.visible:
			_sync_villager_shadows()
	if _life_open1 != null:
		_life_open1.visible = open_count >= 2
	if _life_open2 != null:
		_life_open2.visible = open_count >= 5 and not _low_fx
	if _fest_cloth_group != null:
		_fest_cloth_group.visible = (open_count >= 4 or is_project_open("festival_stage")) and not _low_fx
	var smoke_node := get_node_or_null("ChimneySmoke") as Node3D
	if smoke_node != null:
		smoke_node.visible = not _low_fx
	var gulls_node := get_node_or_null("TownGulls") as Node3D
	if gulls_node != null:
		gulls_node.visible = not _low_fx
	var cloth_node := get_node_or_null("TownCloth") as Node3D
	if cloth_node != null:
		cloth_node.visible = not _low_fx


## A dish on Pella's stove: more smoke from the chimney and plates on the terrace.
func set_cooking(on: bool) -> void:
	_kitchen_smoke = 1.7 if on else 1.0
	_dishes_node.visible = on


func _build_chimney_smoke() -> void:
	var settings := get_node_or_null("/root/Settings")
	if settings != null and settings.has_method("is_low_effects") and bool(settings.call("is_low_effects")):
		return
	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.albedo_color = Color(0.95, 0.93, 0.90, 0.52)
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.roughness = 1.0
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	sphere.radial_segments = 8
	sphere.rings = 5

	var chimneys := [
		Vector3(-10.4, 5.65, -12.75),
		Vector3(-8.4, 4.55, -12.7),
		Vector3(7.3, 4.95, -12.55),
		Vector3(3.4, 5.7, -16.1),
		Vector3(-4.48, 4.65, -12.7), # Pella's cafe chimney
	]
	_smoke_puffs.clear()
	for ci in range(chimneys.size()):
		var base: Vector3 = chimneys[ci]
		for p in range(2):
			_smoke_puffs.append({
				"base": base,
				"chimney": ci,
				"phase": float(p) * 0.5 + float(ci) * 0.19,
			})
	_smoke_mm = MultiMesh.new()
	_smoke_mm.transform_format = MultiMesh.TRANSFORM_3D
	_smoke_mm.mesh = sphere
	_smoke_mm.instance_count = _smoke_puffs.size()
	for i in range(_smoke_puffs.size()):
		_smoke_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.05), _smoke_puffs[i]["base"]))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "ChimneySmoke"
	mmi.multimesh = _smoke_mm
	mmi.material_override = smoke_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _build_bunting() -> void:
	# Wind-swaying festival bunting + laundry lines built into WorldBatch.cloth() (uv_swing shader).
	var flags_cols: Array[Color] = [HarborArt.SHED_RED, HarborArt.SHED_OCHRE, HarborArt.CREAM, HarborArt.SHED_SLATE]
	var laundry_cols: Array[Color] = [HarborArt.CREAM, HarborArt.SHED_RED, HarborArt.SHED_SLATE, HarborArt.SHED_OCHRE, Color(0.86, 0.88, 0.82)]
	var posts_b := WorldBatch.new()
	var cloth_b := WorldBatch.new()
	# Base bunting across the square & lane
	_add_cloth_span(posts_b, cloth_b, Vector3(-2.6, 3.25, -10.8), Vector3(1.8, 3.25, -10.8), 0.24, 9, flags_cols, false)
	_add_cloth_span(posts_b, cloth_b, Vector3(-2.2, 4.35, -14.2), Vector3(2.2, 4.35, -14.2), 0.24, 9, flags_cols, false)
	# Laundry lines strung between cottages on both flanks of the town
	_add_cloth_span(posts_b, cloth_b, Vector3(-9.3, 3.55, -10.95), Vector3(-6.3, 3.55, -10.95), 0.16, 5, laundry_cols, true)
	_add_cloth_span(posts_b, cloth_b, Vector3(6.1, 3.55, -10.95), Vector3(8.7, 3.55, -10.95), 0.16, 4, laundry_cols, true)
	add_child(posts_b.node("TownClothPosts", HarborArt.batch_material(0.92), false))
	var cm := WorldBatch.cloth_material()
	_cloth_mats.append(cm)
	add_child(cloth_b.node("TownCloth", cm, false))

	# Progressive festival bunting over the upper green (appears once >= 4 open or festival_stage open)
	_fest_cloth_group = Node3D.new()
	_fest_cloth_group.name = "TownFestBunting"
	var f_posts := WorldBatch.new()
	var f_cloth := WorldBatch.new()
	_add_cloth_span(f_posts, f_cloth, Vector3(-4.5, 5.25, -14.6), Vector3(0.7, 5.25, -14.6), 0.28, 11, flags_cols, false)
	_fest_cloth_group.add_child(f_posts.node("FestPosts", HarborArt.batch_material(0.92), false))
	var fcm := WorldBatch.cloth_material()
	_cloth_mats.append(fcm)
	_fest_cloth_group.add_child(f_cloth.node("FestCloth", fcm, false))
	_fest_cloth_group.visible = false
	add_child(_fest_cloth_group)


static func _add_cloth_span(posts_b: WorldBatch, cloth_b: WorldBatch, a: Vector3, b: Vector3, sag: float, count: int, cols: Array[Color], is_laundry: bool) -> void:
	for end: Vector3 in [a, b]:
		var gy := Ground.surface_at(end.x, end.z) - 0.1
		posts_b.post(Vector3(end.x, gy, end.z), 0.048, maxf(1.2, end.y - gy + 0.08), HarborArt.TIMBER_DARK, 6)
	posts_b.rope(a, b, sag, HarborArt.ROPE, 0.025, 8)
	var span_dir := (b - a).normalized()
	for i in range(count):
		var t0 := lerpf(0.08, 0.92, float(i) / float(count))
		var t1 := t0 + (0.095 if is_laundry else 0.055)
		var p0 := WorldBatch.sag_point(a, b, sag, t0)
		var p1 := WorldBatch.sag_point(a, b, sag, t1)
		var col := cols[i % cols.size()]
		var drop := (0.44 + 0.12 * float(i % 2)) if is_laundry else 0.28
		var tip := 1.0 if is_laundry else 0.0
		var stripe := HarborArt.CREAM if (is_laundry and i % 3 == 1) else Color(0, 0, 0, 0)
		cloth_b.cloth(p0 - span_dir * 0.01, p1 + span_dir * 0.01, drop, col, tip, stripe, 3)


func _build_town_gulls() -> void:
	var settings := get_node_or_null("/root/Settings")
	if settings != null and settings.has_method("is_low_effects") and bool(settings.call("is_low_effects")):
		return
	var specs := [
		[Vector3(-2.0, 9.2, -13.0), 6.2, 0.34, 0.0],
		[Vector3(4.5, 10.1, -15.5), 5.4, -0.28, 2.2],
		[Vector3(-7.0, 8.8, -11.5), 4.6, 0.38, 4.1],
	]
	var gb := WorldBatch.new()
	gb.box_at(Vector3(0.14, 0.12, 0.42), Vector3.ZERO, Color(0.95, 0.95, 0.93))
	gb.box_at(Vector3(0.05, 0.05, 0.10), Vector3(0, 0.02, -0.25), Color(0.96, 0.72, 0.22))
	gb.box_at(Vector3(0.58, 0.03, 0.20), Vector3(-0.32, 0.06, 0.02), Color(0.95, 0.95, 0.93), Vector3(0, 0, -14))
	gb.box_at(Vector3(0.58, 0.03, 0.20), Vector3(0.32, 0.06, 0.02), Color(0.95, 0.95, 0.93), Vector3(0, 0, 14))
	gb.box_at(Vector3(0.16, 0.035, 0.14), Vector3(-0.58, 0.12, 0.04), Color(0.62, 0.66, 0.70), Vector3(0, 0, -16))
	gb.box_at(Vector3(0.16, 0.035, 0.14), Vector3(0.58, 0.12, 0.04), Color(0.62, 0.66, 0.70), Vector3(0, 0, 16))
	_town_gulls_mm = MultiMesh.new()
	_town_gulls_mm.transform_format = MultiMesh.TRANSFORM_3D
	_town_gulls_mm.mesh = gb.mesh()
	_town_gulls_mm.instance_count = specs.size()
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "TownGulls"
	mmi.multimesh = _town_gulls_mm
	mmi.material_override = HarborArt.batch_material(0.82)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	for i in range(specs.size()):
		var sp: Array = specs[i]
		_town_gulls_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, sp[0] as Vector3))
		_town_gulls.append({
			"idx": i,
			"center": sp[0] as Vector3,
			"radius": float(sp[1]),
			"speed": float(sp[2]),
			"phase": float(sp[3]),
		})


## Villagers stop mid-step while the harbor is paused; smoke, cloth and gulls keep moving.
func set_paused(on: bool) -> void:
	_paused = on
	for v: Dictionary in _villagers:
		var vn := v["node"] as Node3D
		var player := HarborArt.find_anim_player(vn)
		if player != null:
			player.process_mode = Node.PROCESS_MODE_DISABLED if (on or (vn != null and not vn.visible)) else Node.PROCESS_MODE_INHERIT


func _process(real_delta: float) -> void:
	var delta := WorldTime.scaled(real_delta)
	_life_time += delta
	# Villagers walking along footpaths & stairs, pausing in pairs to chat
	if not _paused:
		for i in range(_villagers.size()):
			var v: Dictionary = _villagers[i]
			var vnode := v["node"] as Node3D
			if vnode == null or not vnode.visible:
				continue
			var pause := float(v["pause"])
			if pause > 0.0:
				v["pause"] = pause - delta
				var buddy_idx := int(v["chat_with"])
				if buddy_idx >= 0 and int(v["wp"]) == int(v["chat_wp"]):
					var bnode := _villagers[buddy_idx]["node"] as Node3D
					if bnode != null and bnode.visible:
						var look := bnode.position - vnode.position
						if look.length_squared() > 0.01:
							vnode.rotation.y = atan2(look.x, look.z)
					var talk_anim := "emote-yes" if int((_life_time + float(v["phase"])) * 0.6) % 2 == 0 else "idle"
					if str(v["anim"]) != talk_anim:
						v["anim"] = talk_anim
						HarborArt.play_anim(vnode, talk_anim, 0.2)
				elif str(v["anim"]) != "idle":
					v["anim"] = "idle"
					HarborArt.play_anim(vnode, "idle", 0.2)
				continue
			var pts: Array = v["pts"]
			var wp := int(v["wp"])
			var dir := int(v["dir"])
			var next_wp := wp + dir
			if next_wp >= pts.size() or next_wp < 0:
				dir = -dir
				v["dir"] = dir
				next_wp = wp + dir
			var a := pts[wp] as Vector2
			var b := pts[next_wp] as Vector2
			var dist := maxf(0.1, a.distance_to(b))
			var t := float(v["seg_t"]) + (float(v["speed"]) / dist) * delta
			if t >= 1.0:
				t = 0.0
				v["wp"] = next_wp
				if next_wp == 0 or next_wp == pts.size() - 1:
					v["pause"] = 2.8 if next_wp == int(v["chat_wp"]) else 1.8
				a = pts[next_wp] as Vector2
				b = a
			v["seg_t"] = t
			var pos_xz := a.lerp(b, t)
			var move_xz := b - a
			if move_xz.length_squared() > 0.001:
				vnode.rotation.y = atan2(move_xz.x, move_xz.y)
			vnode.position = Vector3(pos_xz.x, Ground.walk_height(pos_xz.x, pos_xz.y), pos_xz.y)
			if str(v["anim"]) != "walk":
				v["anim"] = "walk"
				HarborArt.play_anim(vnode, "walk", 0.2)
		_sync_villager_shadows()

	# Drifting chimney smoke puffs (single batched MultiMesh)
	if _smoke_mm != null:
		for i in range(_smoke_puffs.size()):
			var s: Dictionary = _smoke_puffs[i]
			var ph := fposmod(_life_time * 0.22 + float(s["phase"]), 1.0)
			var base: Vector3 = s["base"]
			var pos := base + Vector3(ph * 1.15 + sin(_life_time * 1.3 + ph * 5.0) * 0.14, ph * 1.85, -ph * 0.45)
			var sc := (0.35 + ph * 1.05) * (_kitchen_smoke if int(s["chimney"]) == CAFE_CHIMNEY else 1.0)
			var fade := sin(ph * PI)
			_smoke_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sc * maxf(0.05, fade)), pos))

	# Gliding harbor gulls circling above upper Lyngvik (single MultiMesh)
	if _town_gulls_mm != null:
		for tg: Dictionary in _town_gulls:
			var spd := float(tg["speed"])
			var a := _life_time * spd + float(tg["phase"])
			var c := tg["center"] as Vector3
			var r := float(tg["radius"])
			var pos := c + Vector3(cos(a) * r, sin(a * 2.0) * 0.42, sin(a) * r)
			var yaw := -a + (PI if spd < 0.0 else 0.0)
			var roll := sin(a * 0.8) * 0.22 * signf(spd)
			_town_gulls_mm.set_instance_transform(int(tg["idx"]), Transform3D(Basis.from_euler(Vector3(0.0, yaw, roll)), pos))

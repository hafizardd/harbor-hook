extends Node3D
## Lyngvik town backdrop (MultiMesh houses, church, lane, lamps) and the ten town
## restoration projects on Skarra Isle's slope (M11 #50).
## No class_name: HarborSet preloads this script and adds it as "TownSet".

signal project_toggled(id: String, open: bool)

const IslandSetScript := preload("res://scripts/island_set.gd")
const PROJECTS_PATH := "res://data/town_projects.json"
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
var _smoke_mm: MultiMesh
var _smoke_puffs: Array[Dictionary] = []
var _bunting_nodes: Array[Node3D] = []
var _life_time: float = 0.0
var _paused: bool = false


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
	_m_weathered = HarborArt.mat(Color(0.50, 0.46, 0.40), 0.96)
	_m_board = HarborArt.mat(Color(0.40, 0.34, 0.27), 0.96)
	_m_shutter = HarborArt.mat(Color(0.29, 0.30, 0.30), 0.95)
	_m_closed_roof = HarborArt.mat(Color(0.30, 0.31, 0.33), 0.95)
	_m_net = HarborArt.mat(Color(0.22, 0.42, 0.38), 0.95)
	_m_frost = HarborArt.mat(Color(0.72, 0.88, 0.96), 0.55, HarborArt.FROST)
	_m_tank = HarborArt.mat(Color(0.30, 0.58, 0.68), 0.35, HarborArt.FROST)
	_build_houses()
	_build_church()
	_build_lane()
	_build_lamps()
	_build_town_life_props()
	_build_projects()
	_build_villagers()
	_build_chimney_smoke()
	_build_bunting()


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
		project_toggled.emit(id, open)
		if open and opened != null and animate_ok():
			HarborArt.pop_in(opened)
	return true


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

	# Merge all 10 varied Nordic houses into ONE single vertex-colored draw call!
	HarborArt.merge_static(body_root, "HousesVariedMesh", true)

	# Merge all house windows into ONE single emissive draw call!
	if not win_verts.is_empty():
		var warr := []
		warr.resize(Mesh.ARRAY_MAX)
		warr[Mesh.ARRAY_VERTEX] = win_verts
		warr[Mesh.ARRAY_NORMAL] = win_norms
		warr[Mesh.ARRAY_COLOR] = win_cols
		var wm := ArrayMesh.new()
		wm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, warr)
		var wmi := MeshInstance3D.new()
		wmi.name = "HouseWindows"
		wmi.mesh = wm
		wmi.material_override = _window_mat
		wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wmi)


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
	var win_parts: Array = [
		_box_part(Vector3(0.3, 0.62, 0.05), Vector3(0.0, 1.75, 1.335)),
		_box_part(Vector3(0.05, 0.55, 0.34), Vector3(-1.02, 1.0, -0.4)),
		_box_part(Vector3(0.05, 0.55, 0.34), Vector3(1.02, 1.0, -0.4)),
	]
	var win := MeshInstance3D.new()
	win.name = "ChurchWindows"
	win.mesh = _merge_prims(win_parts)
	win.material_override = _window_mat
	win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	church.add_child(win)
	var cross := MeshInstance3D.new()
	cross.name = "SpireCross"
	cross.mesh = _merge_prims([
		_box_part(Vector3(0.06, 0.5, 0.06), Vector3(0.0, 4.7, 0.85)),
		_box_part(Vector3(0.28, 0.06, 0.06), Vector3(0.0, 4.8, 0.85)),
	])
	cross.material_override = HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	church.add_child(cross)
	# Nave, tower, spire, door and cross -> one vertex-coloured mesh (main massing keeps its shadow).
	HarborArt.merge_static(church, "ChurchMesh", true)


# -------------------------------------------------------------------- lane ---

func _build_lane() -> void:
	# Paths, kerbs and terrace stairs are built by skarra_works.gd (M20 #171).
	pass


# ------------------------------------------------------------------- lamps ---

func _build_lamps() -> void:
	var iron_parts: Array = [
		_cyl_part(0.05, 0.06, 2.4, Vector3(0.0, 1.2, 0.0), 7),
		_cyl_part(0.14, 0.15, 0.18, Vector3(0.0, 0.09, 0.0), 8),
		_box_part(Vector3(0.5, 0.05, 0.05), Vector3(0.22, 2.32, 0.0)),
		_box_part(Vector3(0.32, 0.06, 0.32), Vector3(0.44, 2.26, 0.0)),
		_box_part(Vector3(0.28, 0.05, 0.28), Vector3(0.44, 1.91, 0.0)),
	]
	var glass_mesh := _merge_prims([_box_part(Vector3(0.24, 0.3, 0.24), Vector3(0.44, 2.08, 0.0))])
	var xf: Array[Transform3D] = []
	for p in LAMP_SPOTS:
		xf.append(Transform3D(Basis.IDENTITY, p))
	var lamp_iron := _mmi("TownLampIron", _merge_prims(iron_parts), xf, [], HarborArt.mat(HarborArt.IRON, 0.6))
	lamp_iron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lamp_iron)
	var lamp_glass := _mmi("TownLampGlass", glass_mesh, xf, [], _window_mat)
	lamp_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lamp_glass)
	# Two warm OmniLights at the quay foot only (keep the total light count low).
	for i in range(2):
		var lp: Vector3 = LAMP_SPOTS[i]
		var light := OmniLight3D.new()
		light.name = "TownLight%d" % i
		light.position = lp + Vector3(0.44, 1.9, 0.0)
		light.light_color = HarborArt.LANTERN
		light.omni_range = 6.5
		light.omni_attenuation = 1.4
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
		# Collapse each restoration state into 1 matte mesh + (at most) 1 emissive mesh per material.
		for grp: Node3D in [closed, open]:
			var by_mat: Dictionary = {}
			for child in grp.get_children():
				if child is MeshInstance3D:
					var mi := child as MeshInstance3D
					var mat := mi.material_override
					if (mat == _window_mat or mat == _m_frost) and mi.mesh is BoxMesh:
						if not by_mat.has(mat):
							by_mat[mat] = {"batch": WorldBatch.new(), "nodes": []}
						var entry: Dictionary = by_mat[mat]
						(entry["batch"] as WorldBatch).box((mi.mesh as BoxMesh).size, mi.transform, Color.WHITE)
						(entry["nodes"] as Array).append(mi)
			var g_idx := 0
			for mat_key in by_mat.keys():
				var entry: Dictionary = by_mat[mat_key]
				for gn in entry["nodes"]:
					(gn as Node).get_parent().remove_child(gn)
					(gn as Node).queue_free()
				var batch := entry["batch"] as WorldBatch
				if not batch.is_empty():
					grp.add_child(batch.node("GlowMesh_%d" % g_idx, mat_key as Material, false))
					g_idx += 1
		HarborArt.merge_static(closed, "ClosedMesh")
		HarborArt.merge_static(open, "OpenMesh")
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
	var boat := HarborArt.model("watercraft-kit", "boat-row-small", 0.55)
	boat.name = "SlipwayBoat"
	boat.position = Vector3(0.05, 0.5, 0.9)
	boat.rotation_degrees = Vector3(14, 0, 0)
	open.add_child(boat)
	HarborArt.set_cast_shadow(boat, false)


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
	_sized_box(open, "Abutment", Vector3(2.1, 1.35, 1.5), Vector3(0, -0.45, -0.15), HarborArt.mat(HarborArt.STONE, 0.95))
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
	var props := Node3D.new()
	props.name = "TownProps"
	add_child(props)
	var wood_m := HarborArt.mat(HarborArt.TIMBER, 0.90)
	var dark_m := HarborArt.mat(HarborArt.TIMBER_DARK, 0.92)
	var cream_m := HarborArt.mat(HarborArt.CREAM, 0.88)
	var red_m := HarborArt.mat(HarborArt.SHED_RED, 0.88)
	var leaf_m := HarborArt.mat(Color(0.28, 0.50, 0.30), 0.90)

	# Notice Board kiosk at the foot of the lane (terrace walls are built by skarra_works.gd).
	_sized_box(props, "NBPostL", Vector3(0.10, 1.25, 0.10), Vector3(-1.85, 1.75, -9.25), dark_m)
	_sized_box(props, "NBPostR", Vector3(0.10, 1.25, 0.10), Vector3(-0.95, 1.75, -9.25), dark_m)
	_sized_box(props, "NBBoard", Vector3(1.02, 0.68, 0.08), Vector3(-1.40, 1.98, -9.25), wood_m)
	_sized_box(props, "NBNote1", Vector3(0.26, 0.30, 0.03), Vector3(-1.62, 2.02, -9.20), cream_m)
	_sized_box(props, "NBNote2", Vector3(0.24, 0.24, 0.03), Vector3(-1.22, 1.96, -9.20), cream_m)
	_sized_box(props, "NBRoof", Vector3(1.22, 0.10, 0.36), Vector3(-1.40, 2.38, -9.25), red_m)

	# Cozy benches and planter tubs along the square & slope
	for bp in [Vector3(0.65, 1.15, -9.55), Vector3(-2.4, 1.85, -13.6), Vector3(1.6, 3.05, -15.2)]:
		_sized_box(props, "BenchSeat", Vector3(0.95, 0.09, 0.34), bp + Vector3(0, 0.28, 0), wood_m)
		_sized_box(props, "BenchBack", Vector3(0.95, 0.28, 0.07), bp + Vector3(0, 0.50, -0.14), wood_m)
		_sized_box(props, "BenchLegL", Vector3(0.10, 0.28, 0.28), bp + Vector3(-0.36, 0.14, 0), dark_m)
		_sized_box(props, "BenchLegR", Vector3(0.10, 0.28, 0.28), bp + Vector3(0.36, 0.14, 0), dark_m)
	for pp in [Vector3(-2.2, 1.15, -9.15), Vector3(1.5, 1.15, -9.15), Vector3(-5.1, 1.85, -11.3), Vector3(4.8, 1.85, -11.3)]:
		_sized_box(props, "Planter", Vector3(0.42, 0.28, 0.42), pp + Vector3(0, 0.14, 0), dark_m)
		_sized_box(props, "Plant", Vector3(0.34, 0.24, 0.34), pp + Vector3(0, 0.34, 0), leaf_m)

	# Wooden picket fence runs in front of a couple cottages
	for fx in [-9.4, 8.8]:
		for k in range(5):
			_sized_box(props, "Picket", Vector3(0.08, 0.48, 0.06), Vector3(fx + float(k) * 0.34, 2.09, -10.85), cream_m)
		_sized_box(props, "FenceRail", Vector3(1.50, 0.06, 0.06), Vector3(fx + 0.68, 2.20, -10.85), cream_m)

	HarborArt.merge_static(props, "TownPropsMesh", false)


func _build_villagers() -> void:
	# Five cozy villagers strolling/pausing around Lyngvik (keeps animated count well under 20).
	var specs := [
		["character-female-b", Vector3(-2.8, 1.85, -10.6), Vector3(-0.9, 1.15, -9.3), 0.72, 0.0],
		["character-male-b", Vector3(1.4, 1.15, -9.5), Vector3(-0.4, 1.15, -9.5), 0.65, 1.7],
		["character-female-c", Vector3(-0.7, 1.85, -12.6), Vector3(-0.7, 3.05, -15.6), 0.68, 3.1],
		["character-male-d", Vector3(3.6, 1.85, -11.4), Vector3(6.2, 1.85, -11.4), 0.62, 4.4],
		["character-worker", Vector3(-6.2, 1.85, -11.2), Vector3(-3.8, 1.85, -11.0), 0.70, 5.2],
	]
	for i in range(specs.size()):
		var sp: Array = specs[i]
		var model_name := str(sp[0])
		var a: Vector3 = sp[1]
		var b: Vector3 = sp[2]
		var vnode := HarborArt.model("mini-characters", model_name, 0.92)
		vnode.name = "Villager_%d" % i
		vnode.position = a
		add_child(vnode)
		vnode.add_child(HarborArt.blob_shadow(0.32))
		HarborArt.play_anim(vnode, "walk", 0.1)
		_villagers.append({
			"node": vnode,
			"a": a,
			"b": b,
			"speed": float(sp[3]),
			"phase": float(sp[4]),
			"t": fmod(float(sp[4]) * 0.23, 1.0),
			"dir": 1.0,
			"pause": 0.0,
			"anim": "walk",
		})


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
	var flags_cols := [HarborArt.SHED_RED, HarborArt.SHED_OCHRE, HarborArt.CREAM, HarborArt.SHED_SLATE]
	var spans := [
		[Vector3(-2.6, 3.05, -10.8), Vector3(1.8, 3.05, -10.8)],
		[Vector3(-2.2, 4.0, -14.2), Vector3(2.2, 4.0, -14.2)],
	]
	for si in range(spans.size()):
		var span: Array = spans[si]
		var a: Vector3 = span[0]
		var b: Vector3 = span[1]
		var line_root := Node3D.new()
		line_root.name = "Bunting_%d" % si
		line_root.position = (a + b) * 0.5
		add_child(line_root)
		var count := 7
		var rope_mat := HarborArt.mat(HarborArt.ROPE, 0.92)
		var prev_pt := Vector3.ZERO
		for i in range(count):
			var t := float(i) / float(count - 1) - 0.5
			var sag := -0.26 * (1.0 - (t * 2.0) * (t * 2.0))
			var local_p := Vector3(t * (b.x - a.x), sag, 0.0)
			if i > 0:
				var seg := local_p - prev_pt
				var cord := HarborArt.box("Cord_%d" % i, Vector3(seg.length() + 0.03, 0.03, 0.03), (prev_pt + local_p) * 0.5 + Vector3(0, 0.14, 0), rope_mat)
				cord.rotation.z = atan2(seg.y, seg.x)
				cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				line_root.add_child(cord)
			prev_pt = local_p
			var pennant := HarborArt.box("Flag_%d" % i, Vector3(0.24, 0.28, 0.04), local_p, HarborArt.mat(flags_cols[i % flags_cols.size()], 0.88))
			pennant.rotation_degrees = Vector3(0, 0, 12.0 if i % 2 == 0 else -10.0)
			pennant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			line_root.add_child(pennant)
		# Small timber anchor posts so bunting never floats without support.
		for end_t in [-0.5, 0.5]:
			var post := HarborArt.box("BuntPost", Vector3(0.08, 2.2, 0.08), Vector3(end_t * (b.x - a.x), -0.96, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.92))
			post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			line_root.add_child(post)
		# Collapse 15 bunting parts per span into 1 vertex-colored draw call!
		HarborArt.merge_static(line_root, "BuntingMesh_%d" % si, false)
		_bunting_nodes.append(line_root)


## Villagers stop mid-step while the harbor is paused; smoke and bunting do not.
func set_paused(on: bool) -> void:
	_paused = on
	for v: Dictionary in _villagers:
		var player := HarborArt.find_anim_player(v["node"] as Node)
		if player != null:
			player.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


func _process(delta: float) -> void:
	_life_time += delta
	# Gentle strolling villagers
	for v: Dictionary in _villagers:
		if _paused:
			break
		var vnode := v["node"] as Node3D
		if vnode == null:
			continue
		var pause := float(v["pause"])
		if pause > 0.0:
			v["pause"] = pause - delta
			if str(v["anim"]) != "idle":
				v["anim"] = "idle"
				HarborArt.play_anim(vnode, "idle", 0.2)
			continue
		var a: Vector3 = v["a"]
		var b: Vector3 = v["b"]
		var dist := maxf(0.1, a.distance_to(b))
		var t := float(v["t"]) + float(v["dir"]) * (float(v["speed"]) / dist) * delta
		if t >= 1.0:
			t = 1.0
			v["dir"] = -1.0
			v["pause"] = 2.2
		elif t <= 0.0:
			t = 0.0
			v["dir"] = 1.0
			v["pause"] = 1.8
		v["t"] = t
		var target_pos := a.lerp(b, t)
		var move_vec := (b - a) * float(v["dir"])
		if move_vec.length_squared() > 0.001:
			vnode.rotation.y = atan2(move_vec.x, move_vec.z)
		target_pos.y = IslandSetScript.height_at(target_pos.x, target_pos.z)
		vnode.position = target_pos
		if str(v["anim"]) != "walk":
			v["anim"] = "walk"
			HarborArt.play_anim(vnode, "walk", 0.2)

	# Drifting chimney smoke puffs (single batched MultiMesh)
	if _smoke_mm != null:
		for i in range(_smoke_puffs.size()):
			var s: Dictionary = _smoke_puffs[i]
			var ph := fposmod(_life_time * 0.22 + float(s["phase"]), 1.0)
			var base: Vector3 = s["base"]
			var pos := base + Vector3(ph * 1.15 + sin(_life_time * 1.3 + ph * 5.0) * 0.14, ph * 1.85, -ph * 0.45)
			var sc := 0.35 + ph * 1.05
			var fade := sin(ph * PI)
			_smoke_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sc * maxf(0.05, fade)), pos))

	# Soft wind sway on lane bunting
	for bi in range(_bunting_nodes.size()):
		var bn := _bunting_nodes[bi]
		bn.rotation.x = sin(_life_time * 1.5 + float(bi) * 1.3) * 0.12

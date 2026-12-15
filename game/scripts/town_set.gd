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
## [x, z, yaw, scale, terrace row]
const HOUSE_SPECS: Array = [
	[-10.9, -12.35, 0.06, 1.02, 0],
	[-7.6, -12.35, -0.05, 1.12, 0],
	[7.3, -12.35, 0.04, 1.06, 0],
	[10.9, -12.35, -0.06, 0.96, 0],
	[2.7, -15.9, 0.03, 1.08, 1],
	[6.9, -15.9, -0.04, 1.12, 1],
	[-10.1, -19.3, 0.05, 1.0, 2],
	[-5.7, -19.3, -0.03, 1.1, 2],
	[4.3, -19.3, 0.04, 1.06, 2],
	[9.1, -19.3, -0.05, 0.98, 2],
]
const HOUSE_COLORS: Array[Color] = [
	Color(0.66, 0.20, 0.16), Color(0.93, 0.89, 0.80), Color(0.83, 0.62, 0.27), Color(0.29, 0.42, 0.48),
	Color(0.72, 0.27, 0.21), Color(0.86, 0.82, 0.72), Color(0.77, 0.57, 0.26), Color(0.35, 0.49, 0.55),
	Color(0.66, 0.20, 0.16), Color(0.90, 0.86, 0.76),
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
	"lighthouse": Vector3(16.0, 0.9, -8.4),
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
	_build_projects()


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
			mm.set_instance_color(i, colors[i].srgb_to_linear())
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
	# Shared house geometry, instanced 10x as MultiMeshes (5 draw calls for 10 houses).
	var body_mesh := _merge_prims([_box_part(Vector3(2.5, 1.65, 2.1), Vector3(0.0, 0.825, 0.0))])
	var roof_parts: Array = [
		_prism_part(2.9, 2.5, 0.95, Vector3(0.0, 1.65 + 0.475, 0.0)),
		_box_part(Vector3(0.32, 0.8, 0.32), Vector3(0.62, 2.3, -0.35)),
	]
	var roof_mesh := _merge_prims(roof_parts)
	var trim_parts: Array = [
		_box_part(Vector3(0.13, 1.7, 0.13), Vector3(-1.21, 0.85, -1.01)),
		_box_part(Vector3(0.13, 1.7, 0.13), Vector3(1.21, 0.85, -1.01)),
		_box_part(Vector3(0.13, 1.7, 0.13), Vector3(-1.21, 0.85, 1.01)),
		_box_part(Vector3(0.13, 1.7, 0.13), Vector3(1.21, 0.85, 1.01)),
		_box_part(Vector3(0.56, 0.64, 0.06), Vector3(-0.75, 0.97, 1.04)),
		_box_part(Vector3(0.56, 0.64, 0.06), Vector3(0.75, 0.97, 1.04)),
		_box_part(Vector3(0.66, 1.14, 0.05), Vector3(0.0, 0.57, 1.035)),
		_box_part(Vector3(0.06, 0.64, 0.56), Vector3(-1.235, 0.97, 0.0)),
		_box_part(Vector3(0.06, 0.64, 0.56), Vector3(1.235, 0.97, 0.0)),
	]
	var trim_mesh := _merge_prims(trim_parts)
	var window_parts: Array = [
		_box_part(Vector3(0.42, 0.5, 0.06), Vector3(-0.75, 0.97, 1.075)),
		_box_part(Vector3(0.42, 0.5, 0.06), Vector3(0.75, 0.97, 1.075)),
		_box_part(Vector3(0.3, 0.32, 0.05), Vector3(0.0, 1.98, 1.26)),
		_box_part(Vector3(0.06, 0.5, 0.42), Vector3(-1.27, 0.97, 0.0)),
		_box_part(Vector3(0.06, 0.5, 0.42), Vector3(1.27, 0.97, 0.0)),
	]
	var window_mesh := _merge_prims(window_parts)
	var door_mesh := _merge_prims([_box_part(Vector3(0.54, 1.06, 0.07), Vector3(0.0, 0.53, 1.07))])

	var xforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var no_colors: Array[Color] = []
	for spec in HOUSE_SPECS:
		var hx: float = spec[0]
		var hz: float = spec[1]
		var hyaw: float = spec[2]
		var hs: float = spec[3]
		var row: int = spec[4]
		var pos := Vector3(hx, TERRACE_Y[row], hz)
		xforms.append(Transform3D(Basis(Vector3.UP, hyaw).scaled(Vector3(hs, hs, hs)), pos))
		colors.append(HOUSE_COLORS[xforms.size() - 1])
	_house_count = xforms.size()
	var body_mat := _vc_mat()
	body_mat.roughness = 0.9
	add_child(_mmi("Houses", body_mesh, xforms, colors, body_mat))
	add_child(_mmi("HouseRoofs", roof_mesh, xforms, no_colors, HarborArt.mat(HarborArt.ROOF_DARK, 0.9)))
	var details: Array[MultiMeshInstance3D] = [
		_mmi("HouseTrim", trim_mesh, xforms, no_colors, HarborArt.mat(HarborArt.CREAM, 0.88)),
		_mmi("HouseWindows", window_mesh, xforms, no_colors, _window_mat),
		_mmi("HouseDoors", door_mesh, xforms, no_colors, HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)),
	]
	for det in details:
		det.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(det)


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
	var xf: Array[Transform3D] = []
	var col: Array[Color] = []
	var z := -17.75
	while z <= -5.55:
		var x := -0.7 + sin(z * 0.65) * 0.28
		var y := IslandSetScript.height_at(x, z) + 0.035
		var ang := (fposmod(sin(z * 7.3) * 43758.5453, 1.0) - 0.5) * 0.5
		xf.append(Transform3D(Basis(Vector3.UP, ang), Vector3(x, y, z)))
		var shade := 0.62 + fposmod(sin(z * 3.1 + 1.0) * 2173.7, 1.0) * 0.1
		col.append(Color(shade, shade * 0.95, shade * 0.84))
		z += 0.55
	var bm := BoxMesh.new()
	bm.size = Vector3(0.62, 0.07, 0.48)
	var lane_mmi := _mmi("TownLane", bm, xf, col, _vc_mat())
	lane_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lane_mmi)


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
		# Collapse each restoration state to one vertex-coloured mesh; emissive windows/lamps
		# and the slipway boat stay as their own small meshes.
		HarborArt.merge_static(closed, "ClosedMesh")
		HarborArt.merge_static(open, "OpenMesh")
		node.set_meta("open", false)
		_projects[id] = node
		_open_state[id] = false


func _p_pella_cafe(closed: Node3D, open: Node3D) -> void:
	var dim_wall := HarborArt.mat(Color(0.52, 0.46, 0.38), 0.96)
	_sized_box(closed, "Walls", Vector3(2.6, 1.65, 2.1), Vector3(0, 0.825, 0), dim_wall)
	_roof(closed, "Roof", 2.9, 2.4, 0.88, 1.65, 0.0, _m_closed_roof)
	_sized_box(closed, "Shutter", Vector3(1.5, 0.66, 0.06), Vector3(0.35, 0.98, 1.07), _m_shutter)
	_sized_box(closed, "Door", Vector3(0.55, 1.06, 0.06), Vector3(-0.82, 0.53, 1.07), _m_board)
	_sized_box(closed, "Sign", Vector3(0.95, 0.32, 0.07), Vector3(0.3, 1.5, 1.06), _m_weathered)
	_sized_box(closed, "Step", Vector3(2.7, 0.16, 0.5), Vector3(0, 0.02, 1.2), _m_weathered)

	_sized_box(open, "Walls", Vector3(2.6, 1.65, 2.1), Vector3(0, 0.825, 0), HarborArt.mat(HarborArt.SHED_OCHRE, 0.9))
	_roof(open, "Roof", 2.9, 2.4, 0.88, 1.65, 0.0, HarborArt.mat(HarborArt.ROOF_DARK, 0.9))
	_sized_box(open, "Awning", Vector3(2.4, 0.09, 0.78), Vector3(0.25, 1.6, 1.42), HarborArt.mat(HarborArt.SHED_RED, 0.9), Vector3(18, 0, 0))
	_sized_box(open, "Window", Vector3(1.45, 0.6, 0.06), Vector3(0.35, 0.98, 1.075), _window_mat)
	_sized_box(open, "Door", Vector3(0.55, 1.06, 0.06), Vector3(-0.82, 0.53, 1.07), HarborArt.mat(HarborArt.SHED_SLATE, 0.9))
	_sized_box(open, "Sign", Vector3(1.0, 0.34, 0.07), Vector3(0.35, 1.52, 1.06), HarborArt.mat(HarborArt.CREAM, 0.88))


func _p_lighthouse(closed: Node3D, open: Node3D) -> void:
	_sized_box(closed, "Walls", Vector3(1.5, 1.3, 1.3), Vector3(0, 0.65, 0), _m_weathered)
	_roof(closed, "Roof", 1.78, 1.56, 0.55, 1.3, 0.0, _m_closed_roof)
	_sized_box(closed, "Shutter", Vector3(0.52, 0.42, 0.05), Vector3(0.32, 0.85, 0.68), _m_shutter)
	_sized_box(closed, "Door", Vector3(0.45, 0.86, 0.05), Vector3(-0.36, 0.43, 0.68), _m_board)

	_sized_box(open, "Walls", Vector3(1.5, 1.3, 1.3), Vector3(0, 0.65, 0), HarborArt.mat(HarborArt.CREAM, 0.88))
	_roof(open, "Roof", 1.78, 1.56, 0.55, 1.3, 0.0, HarborArt.mat(HarborArt.SHED_RED, 0.9))
	_sized_box(open, "Window", Vector3(0.5, 0.42, 0.05), Vector3(0.32, 0.85, 0.685), _window_mat)
	_sized_box(open, "Door", Vector3(0.45, 0.86, 0.05), Vector3(-0.36, 0.43, 0.68), HarborArt.mat(HarborArt.SHED_SLATE, 0.9))
	_sized_box(open, "LampPost", Vector3(0.07, 1.3, 0.07), Vector3(0.82, 0.65, 0.5), HarborArt.mat(HarborArt.IRON, 0.6))
	_sized_box(open, "LampGlass", Vector3(0.2, 0.24, 0.2), Vector3(0.82, 1.4, 0.5), _window_mat)


func _p_slipway(closed: Node3D, open: Node3D) -> void:
	_sized_box(closed, "Ramp", Vector3(1.7, 0.09, 2.4), Vector3(0, -0.03, 0.9), _m_weathered, Vector3(18, 0, 0))
	_sized_box(closed, "RailL", Vector3(0.1, 0.1, 2.1), Vector3(-0.75, 0.3, 0.82), _m_weathered, Vector3(18, 0, 0))
	_sized_box(closed, "RailR", Vector3(0.1, 0.1, 2.1), Vector3(0.75, 0.26, 0.86), _m_board, Vector3(15, 0, 7))
	_sized_box(closed, "BrokenPost", Vector3(0.13, 0.8, 0.13), Vector3(0.68, 0.22, 1.65), _m_board, Vector3(0, 0, 26))

	_sized_box(open, "Ramp", Vector3(1.75, 0.1, 2.5), Vector3(0, 0.02, 0.95), HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.9), Vector3(14, 0, 0))
	_sized_box(open, "CurbL", Vector3(0.14, 0.22, 2.3), Vector3(-0.8, 0.12, 0.9), HarborArt.mat(HarborArt.CREAM, 0.88), Vector3(14, 0, 0))
	_sized_box(open, "CurbR", Vector3(0.14, 0.22, 2.3), Vector3(0.8, 0.12, 0.9), HarborArt.mat(HarborArt.CREAM, 0.88), Vector3(14, 0, 0))
	var frame := MeshInstance3D.new()
	frame.name = "Frame"
	frame.mesh = _merge_prims([
		_box_part(Vector3(0.12, 1.3, 0.12), Vector3(-0.8, 0.65, -0.35)),
		_box_part(Vector3(0.12, 1.3, 0.12), Vector3(0.8, 0.65, -0.35)),
		_box_part(Vector3(1.85, 0.14, 0.16), Vector3(0.0, 1.36, -0.35)),
	])
	frame.material_override = HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	open.add_child(frame)
	var boat := HarborArt.model("watercraft-kit", "boat-row-small", 0.55)
	boat.name = "SlipwayBoat"
	boat.position = Vector3(0.05, 0.5, 0.9)
	boat.rotation_degrees = Vector3(14, 0, 0)
	open.add_child(boat)
	HarborArt.set_cast_shadow(boat, false)


func _p_fish_market_hall(closed: Node3D, open: Node3D) -> void:
	_sized_box(closed, "Walls", Vector3(2.4, 1.5, 1.8), Vector3(0, 0.75, 0), _m_weathered)
	_roof(closed, "Roof", 2.68, 2.08, 0.66, 1.5, 0.0, _m_closed_roof)
	_sized_box(closed, "Shutter", Vector3(2.0, 0.86, 0.06), Vector3(0, 0.85, 0.92), _m_shutter)
	_sized_box(closed, "Sign", Vector3(0.9, 0.3, 0.06), Vector3(0, 1.36, 0.93), _m_board)

	_sized_box(open, "Walls", Vector3(2.4, 1.5, 1.8), Vector3(0, 0.75, 0), HarborArt.mat(HarborArt.CREAM, 0.88))
	_roof(open, "Roof", 2.68, 2.08, 0.66, 1.5, 0.0, HarborArt.mat(HarborArt.SHED_SLATE, 0.9))
	_sized_box(open, "Awning", Vector3(2.6, 0.08, 0.72), Vector3(0, 1.42, 1.3), HarborArt.mat(HarborArt.SHED_RED, 0.9), Vector3(16, 0, 0))
	_sized_box(open, "Counter", Vector3(1.9, 0.62, 0.34), Vector3(0, 0.31, 0.95), HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.9))
	_sized_box(open, "Window", Vector3(1.9, 0.58, 0.05), Vector3(0, 1.02, 0.92), _window_mat)
	_sized_box(open, "Sign", Vector3(0.9, 0.28, 0.06), Vector3(0, 1.7, 1.07), HarborArt.mat(HarborArt.CREAM, 0.88))


func _p_ice_house(closed: Node3D, open: Node3D) -> void:
	_sized_box(closed, "Walls", Vector3(2.0, 1.8, 1.8), Vector3(0, 0.9, 0), _m_weathered)
	_roof(closed, "Roof", 2.28, 2.08, 0.7, 1.8, 0.0, _m_closed_roof)
	_sized_box(closed, "Shutter", Vector3(0.9, 1.0, 0.06), Vector3(0, 0.9, 0.93), _m_shutter)
	_sized_box(closed, "Sign", Vector3(0.7, 0.26, 0.06), Vector3(0, 1.6, 0.94), _m_board)

	_sized_box(open, "Walls", Vector3(2.0, 1.8, 1.8), Vector3(0, 0.9, 0), HarborArt.mat(Color(0.84, 0.87, 0.86), 0.93))
	_roof(open, "Roof", 2.28, 2.08, 0.7, 1.8, 0.0, HarborArt.mat(HarborArt.SHED_SLATE, 0.9))
	_sized_box(open, "Door", Vector3(0.62, 1.15, 0.06), Vector3(-0.35, 0.58, 0.93), HarborArt.mat(HarborArt.SHED_SLATE, 0.9))
	_sized_box(open, "Window", Vector3(0.45, 0.42, 0.05), Vector3(0.55, 1.2, 0.93), _window_mat)
	_sized_box(open, "IceSign", Vector3(0.7, 0.26, 0.07), Vector3(-0.35, 1.62, 0.935), _m_frost)


func _p_net_makers_cottage(closed: Node3D, open: Node3D) -> void:
	_sized_box(closed, "Walls", Vector3(2.2, 1.6, 2.0), Vector3(0, 0.8, 0), _m_weathered)
	_roof(closed, "Roof", 2.48, 2.28, 0.75, 1.6, 0.0, _m_closed_roof)
	_sized_box(closed, "Shutter", Vector3(0.8, 0.55, 0.06), Vector3(0.42, 0.98, 1.03), _m_shutter)
	_sized_box(closed, "Door", Vector3(0.5, 1.02, 0.06), Vector3(-0.52, 0.51, 1.03), _m_board)

	_sized_box(open, "Walls", Vector3(2.2, 1.6, 2.0), Vector3(0, 0.8, 0), HarborArt.mat(HarborArt.SHED_SLATE, 0.9))
	_roof(open, "Roof", 2.48, 2.28, 0.75, 1.6, 0.0, HarborArt.mat(HarborArt.ROOF_DARK, 0.9))
	_sized_box(open, "Door", Vector3(0.5, 1.02, 0.06), Vector3(-0.52, 0.51, 1.03), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9))
	_sized_box(open, "Window", Vector3(0.46, 0.5, 0.05), Vector3(0.46, 1.0, 1.035), _window_mat)
	_sized_box(open, "Net", Vector3(0.85, 0.82, 0.1), Vector3(0.38, 0.62, 1.28), _m_net)
	_sized_box(open, "NetPost", Vector3(0.07, 1.25, 0.07), Vector3(-0.1, 0.63, 1.28), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9))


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

	_sized_box(open, "Deck", Vector3(1.7, 0.1, 3.0), Vector3(0, -0.24, 1.55), HarborArt.mat(HarborArt.TIMBER, 0.9), Vector3(11, 0, 0))
	var post_l := HarborArt.cylinder("PostL", 0.1, 1.2, Vector3(-0.78, -0.25, 2.3), HarborArt.mat(HarborArt.CREAM, 0.88), 7)
	open.add_child(post_l)
	var post_r := HarborArt.cylinder("PostR", 0.1, 1.2, Vector3(0.78, -0.25, 2.3), HarborArt.mat(HarborArt.CREAM, 0.88), 7)
	open.add_child(post_r)
	_sized_box(open, "Rail", Vector3(0.06, 0.06, 2.5), Vector3(-0.78, 0.32, 1.55), HarborArt.mat(HarborArt.CREAM, 0.88), Vector3(11, 0, 0))
	_sized_box(open, "LampPost", Vector3(0.08, 0.95, 0.08), Vector3(0.62, 0.22, 0.25), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9))
	_sized_box(open, "LampGlass", Vector3(0.2, 0.24, 0.2), Vector3(0.62, 0.8, 0.25), _window_mat)


func _p_aquarium(closed: Node3D, open: Node3D) -> void:
	_sized_box(closed, "Walls", Vector3(2.2, 1.6, 2.0), Vector3(0, 0.8, 0), _m_weathered)
	_roof(closed, "Roof", 2.48, 2.28, 0.62, 1.6, 0.0, _m_closed_roof)
	_sized_box(closed, "Shutter", Vector3(1.55, 0.72, 0.06), Vector3(0.2, 0.95, 1.03), _m_shutter)
	_sized_box(closed, "Door", Vector3(0.48, 1.02, 0.06), Vector3(-0.72, 0.51, 1.03), _m_board)
	_sized_box(closed, "Sign", Vector3(0.9, 0.28, 0.06), Vector3(0.2, 1.42, 1.035), _m_board)

	_sized_box(open, "Walls", Vector3(2.2, 1.6, 2.0), Vector3(0, 0.8, 0), HarborArt.mat(HarborArt.SHED_SLATE, 0.9))
	_roof(open, "Roof", 2.48, 2.28, 0.62, 1.6, 0.0, HarborArt.mat(HarborArt.ROOF_DARK, 0.9))
	_sized_box(open, "TankFrame", Vector3(1.14, 0.9, 0.05), Vector3(0.32, 0.95, 1.025), HarborArt.mat(HarborArt.CREAM, 0.88))
	_sized_box(open, "TankGlass", Vector3(1.0, 0.76, 0.06), Vector3(0.32, 0.95, 1.06), _m_tank)
	_sized_box(open, "Door", Vector3(0.46, 1.02, 0.06), Vector3(-0.72, 0.51, 1.035), HarborArt.mat(HarborArt.SHED_OCHRE, 0.9))
	_sized_box(open, "Sign", Vector3(0.95, 0.28, 0.06), Vector3(0.25, 1.72, 1.07), HarborArt.mat(HarborArt.CREAM, 0.88))


func _p_festival_stage(closed: Node3D, open: Node3D) -> void:
	_sized_box(closed, "Platform", Vector3(3.2, 0.28, 1.8), Vector3(0, 0.14, 0), _m_weathered)
	_sized_box(closed, "PoleL", Vector3(0.1, 1.8, 0.1), Vector3(-1.4, 1.15, -0.75), _m_weathered)
	_sized_box(closed, "PoleR", Vector3(0.1, 1.8, 0.1), Vector3(1.4, 1.15, -0.75), _m_weathered)
	_sized_box(closed, "Backdrop", Vector3(2.3, 0.9, 0.06), Vector3(0.1, 0.85, -0.8), _m_board, Vector3(0, 0, 5))

	_sized_box(open, "Platform", Vector3(3.2, 0.34, 1.8), Vector3(0, 0.17, 0), HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.9))
	_sized_box(open, "Backdrop", Vector3(3.0, 1.5, 0.1), Vector3(0, 1.05, -0.82), HarborArt.mat(HarborArt.SHED_RED, 0.9))
	_roof(open, "Canopy", 3.5, 2.25, 0.5, 2.05, -0.15, HarborArt.mat(HarborArt.SHED_OCHRE, 0.9))
	_sized_box(open, "PoleL", Vector3(0.12, 1.9, 0.12), Vector3(-1.45, 1.12, -0.75), HarborArt.mat(HarborArt.CREAM, 0.88))
	_sized_box(open, "PoleR", Vector3(0.12, 1.9, 0.12), Vector3(1.45, 1.12, -0.75), HarborArt.mat(HarborArt.CREAM, 0.88))
	_sized_box(open, "Lights", Vector3(2.6, 0.12, 0.08), Vector3(0, 1.82, -0.74), _window_mat)


func _p_boat_club(closed: Node3D, open: Node3D) -> void:
	_sized_box(closed, "Walls", Vector3(2.2, 1.6, 1.9), Vector3(0, 0.8, 0), _m_weathered)
	_roof(closed, "Roof", 2.48, 2.18, 0.78, 1.6, 0.0, _m_closed_roof)
	_sized_box(closed, "Shutter", Vector3(0.8, 0.55, 0.06), Vector3(0.48, 0.98, 0.98), _m_shutter)
	_sized_box(closed, "Door", Vector3(0.5, 1.02, 0.06), Vector3(-0.55, 0.51, 0.98), _m_board)

	_sized_box(open, "Walls", Vector3(2.2, 1.6, 1.9), Vector3(0, 0.8, 0), HarborArt.mat(HarborArt.CREAM, 0.88))
	_roof(open, "Roof", 2.48, 2.18, 0.78, 1.6, 0.0, HarborArt.mat(HarborArt.SHED_RED, 0.9))
	_sized_box(open, "Door", Vector3(0.5, 1.02, 0.06), Vector3(-0.55, 0.51, 0.98), HarborArt.mat(HarborArt.SHED_SLATE, 0.9))
	_sized_box(open, "Window", Vector3(0.52, 0.46, 0.05), Vector3(0.5, 0.98, 0.985), _window_mat)
	_sized_box(open, "Pole", Vector3(0.05, 1.9, 0.05), Vector3(0.92, 1.9, 0.75), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9))
	_sized_box(open, "Pennant", Vector3(0.55, 0.3, 0.04), Vector3(1.2, 2.6, 0.75), HarborArt.mat(HarborArt.SHED_RED, 0.9))


func _p_generic(closed: Node3D, open: Node3D) -> void:
	_sized_box(closed, "Walls", Vector3(1.8, 1.4, 1.6), Vector3(0, 0.7, 0), _m_weathered)
	_roof(closed, "Roof", 2.05, 1.85, 0.6, 1.4, 0.0, _m_closed_roof)
	_sized_box(closed, "Shutter", Vector3(0.9, 0.6, 0.06), Vector3(0, 0.85, 0.83), _m_shutter)
	_sized_box(open, "Walls", Vector3(1.8, 1.4, 1.6), Vector3(0, 0.7, 0), HarborArt.mat(HarborArt.SHED_OCHRE, 0.9))
	_roof(open, "Roof", 2.05, 1.85, 0.6, 1.4, 0.0, HarborArt.mat(HarborArt.SHED_RED, 0.9))
	_sized_box(open, "Window", Vector3(0.9, 0.6, 0.06), Vector3(0, 0.85, 0.83), _window_mat)

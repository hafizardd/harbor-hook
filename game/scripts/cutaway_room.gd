class_name CutawayRoom
extends Node3D
## Cut-away room that hides the two walls facing an orthographic diorama camera.

signal hidden_walls_changed(hidden_names: PackedStringArray)

@export var room_size: Vector3 = Vector3(5.2, 2.8, 4.4)
@export var wall_thickness: float = 0.22
@export var floor_texture: Texture2D
@export var wall_texture: Texture2D

var _walls: Dictionary = {} # name -> { node: MeshInstance3D, normal: Vector3 }
var _hidden_walls: PackedStringArray = PackedStringArray()


func _ready() -> void:
	if _walls.is_empty():
		build_room()


func build_room() -> void:
	for child in get_children():
		child.queue_free()
	_walls.clear()

	var w := room_size.x
	var h := room_size.y
	var d := room_size.z
	var t := wall_thickness

	# Floor
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(w, 0.16, d)
	var floor_node := MeshInstance3D.new()
	floor_node.name = "Floor"
	floor_node.mesh = floor_mesh
	floor_node.position = Vector3(0.0, 0.08, 0.0)
	floor_node.material_override = _make_material(floor_texture, Color(0.76, 0.61, 0.45), Vector3(2.0, 2.0, 1.0), 0.78)
	add_child(floor_node)

	# Low perimeter trim so hidden walls still leave a clean architectural footprint
	var trim_mat := _make_material(null, Color(0.28, 0.24, 0.20), Vector3.ONE, 0.85)
	var trim_specs := [
		["TrimNorth", Vector3(w, 0.14, t), Vector3(0.0, 0.22, -d * 0.5 + t * 0.5)],
		["TrimSouth", Vector3(w, 0.14, t), Vector3(0.0, 0.22, d * 0.5 - t * 0.5)],
		["TrimEast", Vector3(t, 0.14, d), Vector3(w * 0.5 - t * 0.5, 0.22, 0.0)],
		["TrimWest", Vector3(t, 0.14, d), Vector3(-w * 0.5 + t * 0.5, 0.22, 0.0)],
	]
	for spec in trim_specs:
		var trim := MeshInstance3D.new()
		trim.name = spec[0]
		var bm := BoxMesh.new()
		bm.size = spec[1]
		trim.mesh = bm
		trim.position = spec[2]
		trim.material_override = trim_mat
		add_child(trim)

	# Four walls with outward normals
	var wall_mat := _make_material(wall_texture, Color(0.92, 0.88, 0.80), Vector3(2.0, 1.5, 1.0), 0.85)
	var wall_defs := [
		["North", Vector3(w, h, t), Vector3(0.0, h * 0.5 + 0.16, -d * 0.5 + t * 0.5), Vector3(0.0, 0.0, -1.0)],
		["South", Vector3(w, h, t), Vector3(0.0, h * 0.5 + 0.16, d * 0.5 - t * 0.5), Vector3(0.0, 0.0, 1.0)],
		["East", Vector3(t, h, d), Vector3(w * 0.5 - t * 0.5, h * 0.5 + 0.16, 0.0), Vector3(1.0, 0.0, 0.0)],
		["West", Vector3(t, h, d), Vector3(-w * 0.5 + t * 0.5, h * 0.5 + 0.16, 0.0), Vector3(-1.0, 0.0, 0.0)],
	]
	for wd in wall_defs:
		var wall := MeshInstance3D.new()
		wall.name = "Wall" + wd[0]
		var mesh := BoxMesh.new()
		mesh.size = wd[1]
		wall.mesh = mesh
		wall.position = wd[2]
		wall.material_override = wall_mat
		add_child(wall)
		_walls[wd[0]] = {"node": wall, "normal": wd[3]}

	_add_office_props()


func _add_office_props() -> void:
	# Simple low-poly desk + chair + ledger so the cut-away interior reads immediately
	var wood_mat := _make_material(null, Color(0.55, 0.36, 0.22), Vector3.ONE, 0.72)
	var accent_mat := _make_material(null, Color(0.95, 0.40, 0.17), Vector3.ONE, 0.60)
	var paper_mat := _make_material(null, Color(0.97, 0.95, 0.88), Vector3.ONE, 0.90)

	var desk := MeshInstance3D.new()
	desk.name = "OfficeDesk"
	var desk_mesh := BoxMesh.new()
	desk_mesh.size = Vector3(1.7, 0.76, 0.9)
	desk.mesh = desk_mesh
	desk.position = Vector3(-0.6, 0.54, -0.5)
	desk.material_override = wood_mat
	add_child(desk)

	var ledger := MeshInstance3D.new()
	ledger.name = "Ledger"
	var ledger_mesh := BoxMesh.new()
	ledger_mesh.size = Vector3(0.45, 0.06, 0.34)
	ledger.mesh = ledger_mesh
	ledger.position = Vector3(-0.35, 0.95, -0.5)
	ledger.material_override = paper_mat
	add_child(ledger)

	var chair := MeshInstance3D.new()
	chair.name = "OfficeChair"
	var chair_mesh := BoxMesh.new()
	chair_mesh.size = Vector3(0.58, 0.85, 0.58)
	chair.mesh = chair_mesh
	chair.position = Vector3(-0.6, 0.58, 0.25)
	chair.material_override = accent_mat
	add_child(chair)

	var cabinet := MeshInstance3D.new()
	cabinet.name = "FileCabinet"
	var cab_mesh := BoxMesh.new()
	cab_mesh.size = Vector3(0.7, 1.35, 0.65)
	cabinet.mesh = cab_mesh
	cabinet.position = Vector3(1.65, 0.84, -1.25)
	cabinet.material_override = _make_material(null, Color(0.32, 0.45, 0.50), Vector3.ONE, 0.65)
	add_child(cabinet)


func update_for_camera(camera: Camera3D, force_show_all: bool = false) -> void:
	if camera == null or _walls.is_empty():
		return

	# Direction from room center toward the camera on the XZ plane
	var cam_back := camera.global_transform.basis.z
	var to_cam_xz := Vector3(cam_back.x, 0.0, cam_back.z)
	if to_cam_xz.length_squared() < 0.0001:
		return
	to_cam_xz = to_cam_xz.normalized()

	var newly_hidden := PackedStringArray()
	for wall_name in ["North", "South", "East", "West"]:
		var entry: Dictionary = _walls[wall_name]
		var wall_node: MeshInstance3D = entry["node"]
		var local_normal: Vector3 = entry["normal"]
		var world_normal := (global_transform.basis * local_normal)
		world_normal.y = 0.0
		world_normal = world_normal.normalized()

		var should_hide := (not force_show_all) and (world_normal.dot(to_cam_xz) > 0.15)
		wall_node.visible = not should_hide
		if should_hide:
			newly_hidden.append(wall_name)

	if newly_hidden != _hidden_walls:
		_hidden_walls = newly_hidden
		hidden_walls_changed.emit(_hidden_walls)


func get_hidden_walls() -> PackedStringArray:
	return _hidden_walls


func _make_material(tex: Texture2D, color: Color, uv_scale: Vector3, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	if tex != null:
		mat.albedo_texture = tex
		mat.albedo_color = Color.WHITE
		mat.uv1_scale = uv_scale
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return mat

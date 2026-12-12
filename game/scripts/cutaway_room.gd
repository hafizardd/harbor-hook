class_name CutawayRoom
extends Node3D
## Dollhouse cut-away building: the two walls facing the diorama camera drop to low stubs so the
## interior stays readable (Two Point style), while the far walls keep windows, trim and wall art.
## `room_kind` picks the interior set: "office" (harbor office) or "cold" (cold store).

signal hidden_walls_changed(hidden_names: PackedStringArray)

@export var room_size: Vector3 = Vector3(5.2, 2.8, 4.4)
@export var wall_thickness: float = 0.22
@export var floor_texture: Texture2D
@export var wall_texture: Texture2D
@export var room_kind: String = "office"
@export var wall_tint: Color = HarborArt.SHED_RED
@export var interior_light_color: Color = Color(1.0, 0.80, 0.55)
@export var interior_light_energy: float = 0.9
@export var door_wall: String = "South"

var time_of_day: TimeOfDay
var _walls: Dictionary = {} # name -> { node: Node3D, stub: Node3D, normal: Vector3 }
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

	# Floor slab (slightly proud of the walls so the base reads as a plinth)
	var floor_node := HarborArt.box("Floor", Vector3(w + 0.12, 0.16, d + 0.12), Vector3(0.0, 0.08, 0.0),
		HarborArt.tex_mat(floor_texture, Color(0.95, 0.88, 0.78) if room_kind == "office" else Color(0.86, 0.93, 0.96), Vector3(2.0, 2.0, 1.0), 0.8))
	add_child(floor_node)
	add_child(HarborArt.box("Skirting", Vector3(w + 0.16, 0.08, d + 0.16), Vector3(0.0, 0.02, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))

	var outer := HarborArt.tex_mat(wall_texture, wall_tint, Vector3(2.0, 1.5, 1.0), 0.9)
	var trim := HarborArt.mat(HarborArt.CREAM, 0.8)
	var cap_mat := HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	var wall_defs := [
		["North", Vector3(w, h, t), Vector3(0.0, 0.0, -d * 0.5 + t * 0.5), Vector3(0.0, 0.0, -1.0)],
		["South", Vector3(w, h, t), Vector3(0.0, 0.0, d * 0.5 - t * 0.5), Vector3(0.0, 0.0, 1.0)],
		["East", Vector3(t, h, d), Vector3(w * 0.5 - t * 0.5, 0.0, 0.0), Vector3(1.0, 0.0, 0.0)],
		["West", Vector3(t, h, d), Vector3(-w * 0.5 + t * 0.5, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0)],
	]
	for wd in wall_defs:
		var wall_name: String = wd[0]
		var size: Vector3 = wd[1]
		var pos: Vector3 = wd[2]
		var normal: Vector3 = wd[3]
		var along_x := size.x > size.z
		var span := size.x if along_x else size.z

		# Full wall group (body + cap + corner posts + window/door)
		var wall := Node3D.new()
		wall.name = "Wall" + wall_name
		wall.position = pos
		add_child(wall)
		wall.add_child(HarborArt.box("Body", size, Vector3(0.0, h * 0.5 + 0.16, 0.0), outer))
		var cap_size := Vector3(size.x + 0.06, 0.1, size.z + 0.06) if along_x else Vector3(size.x + 0.06, 0.1, size.z + 0.06)
		wall.add_child(HarborArt.box("Cap", cap_size, Vector3(0.0, h + 0.21, 0.0), cap_mat))
		for end in [-1.0, 1.0]:
			var post_pos := Vector3(end * (span * 0.5), h * 0.5 + 0.16, 0.0) if along_x else Vector3(0.0, h * 0.5 + 0.16, end * (span * 0.5))
			wall.add_child(HarborArt.box("CornerPost", Vector3(t + 0.08, h + 0.02, t + 0.08), post_pos, trim))
		if wall_name == door_wall:
			_add_door(wall, along_x, normal, h, t)
		else:
			_add_window(wall, along_x, normal, h, t, wall_name)
		_add_wall_art(wall, wall_name, along_x, normal, h, t)

		# Low stub shown while the wall is cut away
		var stub := Node3D.new()
		stub.name = "Stub" + wall_name
		stub.position = pos
		stub.visible = false
		add_child(stub)
		var stub_h := 0.42
		stub.add_child(HarborArt.box("StubBody", Vector3(size.x, stub_h, size.z), Vector3(0.0, stub_h * 0.5 + 0.16, 0.0), outer))
		stub.add_child(HarborArt.box("StubCap", Vector3(cap_size.x, 0.08, cap_size.z), Vector3(0.0, stub_h + 0.2, 0.0), cap_mat))

		_walls[wall_name] = {"node": wall, "stub": stub, "normal": normal}

	var lamp := OmniLight3D.new()
	lamp.name = "InteriorLight"
	lamp.position = Vector3(0.0, h - 0.4, 0.0)
	lamp.light_color = interior_light_color
	lamp.light_energy = interior_light_energy
	lamp.omni_range = maxf(w, d) * 0.95
	lamp.omni_attenuation = 1.2
	lamp.light_cull_mask = 1 # don't light the sea (layer 2)
	add_child(lamp)

	if room_kind == "office":
		_add_office_props()
	elif room_kind == "cold":
		_add_cold_props()


func _add_window(wall: Node3D, along_x: bool, normal: Vector3, h: float, t: float, wall_name: String) -> void:
	var frame := HarborArt.mat(HarborArt.CREAM, 0.8)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.55, 0.72, 0.80)
	glass.roughness = 0.15
	glass.emission_enabled = true
	glass.emission = interior_light_color
	glass.emission_energy_multiplier = 0.3
	var count := 2 if (along_x and room_size.x > 4.0) or (not along_x and room_size.z > 4.0) else 1
	for i in range(count):
		var off := 0.0 if count == 1 else (-0.9 if i == 0 else 0.9)
		var c := Vector3(off, h * 0.58 + 0.16, 0.0) if along_x else Vector3(0.0, h * 0.58 + 0.16, off)
		var fsize := Vector3(0.9, 0.9, t + 0.06) if along_x else Vector3(t + 0.06, 0.9, 0.9)
		var gsize := Vector3(0.74, 0.74, t + 0.08) if along_x else Vector3(t + 0.08, 0.74, 0.74)
		wall.add_child(HarborArt.box("WindowFrame", fsize, c, frame))
		wall.add_child(HarborArt.box("WindowGlass", gsize, c, glass))
		var bar_v := Vector3(0.05, 0.74, t + 0.1) if along_x else Vector3(t + 0.1, 0.74, 0.05)
		var bar_h := Vector3(0.74, 0.05, t + 0.1) if along_x else Vector3(t + 0.1, 0.05, 0.74)
		wall.add_child(HarborArt.box("Mullion", bar_v, c, frame))
		wall.add_child(HarborArt.box("Transom", bar_h, c, frame))
		# Flower box under the office windows
		if room_kind == "office":
			var sill_pos := c + normal * (t * 0.5 + 0.12) + Vector3(0.0, -0.52, 0.0)
			var box_size := Vector3(0.8, 0.18, 0.22) if along_x else Vector3(0.22, 0.18, 0.8)
			wall.add_child(HarborArt.box("FlowerBox", box_size, sill_pos, HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))
			for k in range(3):
				var fp := sill_pos + (Vector3(-0.25 + 0.25 * k, 0.14, 0.0) if along_x else Vector3(0.0, 0.14, -0.25 + 0.25 * k))
				var bloom := MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = 0.09
				sm.height = 0.16
				sm.radial_segments = 8
				sm.rings = 4
				bloom.mesh = sm
				bloom.position = fp
				bloom.material_override = HarborArt.mat([Color(0.95, 0.42, 0.45), Color(0.98, 0.85, 0.35), Color(0.55, 0.42, 0.85)][k], 0.8)
				wall.add_child(bloom)
	wall.set_meta("glass", glass)


func _add_door(wall: Node3D, along_x: bool, normal: Vector3, h: float, t: float) -> void:
	var door_col := HarborArt.SHED_SLATE if room_kind == "office" else Color(0.82, 0.86, 0.88)
	var c := Vector3(0.6, 0.16 + 1.0, 0.0) if along_x else Vector3(0.0, 0.16 + 1.0, 0.6)
	var dsize := Vector3(0.95, 2.0, t + 0.06) if along_x else Vector3(t + 0.06, 2.0, 0.95)
	wall.add_child(HarborArt.box("DoorFrame", dsize + Vector3(0.14, 0.1, 0.0) if along_x else dsize + Vector3(0.0, 0.1, 0.14), c, HarborArt.mat(HarborArt.CREAM, 0.8)))
	wall.add_child(HarborArt.box("Door", dsize + Vector3(0.0, 0.0, 0.02) if along_x else dsize + Vector3(0.02, 0.0, 0.0), c, HarborArt.mat(door_col, 0.75)))
	var knob_pos := c + normal * (t * 0.5 + 0.04) + (Vector3(0.32, 0.0, 0.0) if along_x else Vector3(0.0, 0.0, 0.32))
	wall.add_child(HarborArt.box("Knob", Vector3(0.07, 0.07, 0.07), knob_pos, HarborArt.mat(Color(0.85, 0.68, 0.28), 0.35)))
	# Name board above the door
	var sign_pos := c + normal * (t * 0.5 + 0.03) + Vector3(0.0, 1.22, 0.0)
	var sign_size := Vector3(1.4, 0.34, 0.06) if along_x else Vector3(0.06, 0.34, 1.4)
	wall.add_child(HarborArt.box("NameBoard", sign_size, sign_pos, HarborArt.mat(HarborArt.CREAM, 0.8)))
	var label := Label3D.new()
	label.text = "HARBOR OFFICE" if room_kind == "office" else "COLD STORE"
	label.font_size = 40
	label.pixel_size = 0.005
	label.modulate = HarborArt.TIMBER_DARK
	label.outline_size = 0
	var f := load("res://ui/fonts/Nunito-800.ttf") as Font
	if f != null:
		label.font = f
	label.position = sign_pos + normal * 0.04
	label.basis = Basis.looking_at(-normal, Vector3.UP)
	wall.add_child(label)


func _add_wall_art(wall: Node3D, wall_name: String, along_x: bool, normal: Vector3, h: float, t: float) -> void:
	# Interior decor hangs on the inside face (-normal side) of the far walls.
	var inside := -normal * (t * 0.5 + 0.03)
	if room_kind == "office" and wall_name == "North":
		var board := HarborArt.box("ChartBoard", Vector3(1.5, 0.9, 0.05), inside + Vector3(-1.4, h * 0.55, 0.0), HarborArt.mat(Color(0.86, 0.80, 0.62), 0.9))
		wall.add_child(board)
		wall.add_child(HarborArt.box("ChartSea", Vector3(1.2, 0.6, 0.06), inside + Vector3(-1.4, h * 0.55, 0.0), HarborArt.mat(Color(0.45, 0.66, 0.74), 0.9)))
		wall.add_child(HarborArt.box("ChartIsland", Vector3(0.3, 0.2, 0.07), inside + Vector3(-1.5, h * 0.57, 0.0), HarborArt.mat(Color(0.56, 0.66, 0.40), 0.9)))
		wall.add_child(HarborArt.box("Shelf", Vector3(1.4, 0.06, 0.3), inside * 2.0 + Vector3(1.3, h * 0.62, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))
		for k in range(4):
			wall.add_child(HarborArt.box("Book", Vector3(0.12, 0.3, 0.22), inside * 2.0 + Vector3(0.85 + k * 0.16, h * 0.62 + 0.18, 0.0),
				HarborArt.mat([HarborArt.SHED_RED, HarborArt.SHED_SLATE, HarborArt.SHED_OCHRE, Color(0.36, 0.52, 0.36)][k], 0.85)))
	elif room_kind == "cold" and (wall_name == "North" or wall_name == "East"):
		# Steel racking with ice trays
		var rack := HarborArt.mat(Color(0.70, 0.76, 0.80), 0.45)
		for level in [0.7, 1.35]:
			var size := Vector3(room_size.x - 0.6, 0.05, 0.4) if along_x else Vector3(0.4, 0.05, room_size.z - 0.6)
			wall.add_child(HarborArt.box("Rack", size, -normal * (t * 0.5 + 0.26) + Vector3(0.0, level, 0.0), rack))
			var ice := Vector3(size.x * 0.9, 0.08, size.z * 0.9)
			wall.add_child(HarborArt.box("IceTray", ice, -normal * (t * 0.5 + 0.26) + Vector3(0.0, level + 0.07, 0.0), HarborArt.mat(Color(0.86, 0.95, 1.0), 0.3)))


func _add_office_props() -> void:
	var wood := HarborArt.mat(HarborArt.TIMBER, 0.85)
	var dark := HarborArt.mat(HarborArt.TIMBER_DARK, 0.85)
	# Rug
	add_child(HarborArt.box("Rug", Vector3(2.4, 0.03, 1.7), Vector3(0.2, 0.175, 0.3), HarborArt.mat(Color(0.62, 0.26, 0.22), 1.0)))
	add_child(HarborArt.box("RugBorder", Vector3(2.0, 0.035, 1.3), Vector3(0.2, 0.18, 0.3), HarborArt.mat(Color(0.86, 0.70, 0.42), 1.0)))
	# Desk with legs
	var desk := Node3D.new()
	desk.name = "Desk"
	desk.position = Vector3(0.6, 0.16, -0.7)
	add_child(desk)
	desk.add_child(HarborArt.box("Top", Vector3(1.8, 0.1, 0.9), Vector3(0, 0.8, 0), wood))
	for lx in [-0.82, 0.82]:
		for lz in [-0.38, 0.38]:
			desk.add_child(HarborArt.box("Leg", Vector3(0.09, 0.76, 0.09), Vector3(lx, 0.38, lz), dark))
	desk.add_child(HarborArt.box("Drawers", Vector3(0.5, 0.5, 0.8), Vector3(0.6, 0.5, 0), wood))
	desk.add_child(HarborArt.box("Ledger", Vector3(0.5, 0.06, 0.36), Vector3(-0.3, 0.88, 0.05), HarborArt.mat(Color(0.20, 0.38, 0.30), 0.8)))
	desk.add_child(HarborArt.box("LedgerPages", Vector3(0.46, 0.04, 0.32), Vector3(-0.3, 0.9, 0.05), HarborArt.mat(HarborArt.CREAM, 0.9)))
	var mug := HarborArt.cylinder("Mug", 0.06, 0.12, Vector3(0.35, 0.91, -0.2), HarborArt.mat(HarborArt.SHED_RED, 0.6), 8)
	desk.add_child(mug)
	# Desk lamp
	desk.add_child(HarborArt.cylinder("LampBase", 0.1, 0.04, Vector3(0.7, 0.87, -0.25), dark, 8))
	desk.add_child(HarborArt.box("LampArm", Vector3(0.03, 0.4, 0.03), Vector3(0.7, 1.07, -0.25), dark))
	var shade := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.05
	cone.bottom_radius = 0.14
	cone.height = 0.14
	shade.mesh = cone
	shade.position = Vector3(0.7, 1.27, -0.2)
	shade.material_override = HarborArt.mat(Color(0.28, 0.45, 0.38), 0.6, Color(0.3, 0.25, 0.1))
	desk.add_child(shade)
	# Chair
	var chair := Node3D.new()
	chair.name = "Chair"
	chair.position = Vector3(0.4, 0.16, 0.1)
	add_child(chair)
	chair.add_child(HarborArt.box("Seat", Vector3(0.55, 0.08, 0.55), Vector3(0, 0.48, 0), wood))
	chair.add_child(HarborArt.box("Back", Vector3(0.55, 0.6, 0.07), Vector3(0, 0.8, 0.25), wood))
	for lx in [-0.23, 0.23]:
		for lz in [-0.23, 0.23]:
			chair.add_child(HarborArt.box("Leg", Vector3(0.06, 0.46, 0.06), Vector3(lx, 0.23, lz), dark))
	# Filing cabinet
	var cab := Node3D.new()
	cab.position = Vector3(-2.1, 0.16, -1.6)
	add_child(cab)
	cab.add_child(HarborArt.box("Cabinet", Vector3(0.75, 1.5, 0.6), Vector3(0, 0.75, 0), HarborArt.mat(HarborArt.SHED_SLATE, 0.6)))
	for k in range(3):
		cab.add_child(HarborArt.box("Handle", Vector3(0.22, 0.04, 0.04), Vector3(0, 0.35 + k * 0.45, 0.32), HarborArt.mat(Color(0.85, 0.68, 0.28), 0.35)))
	# Potted plant & barrel stool
	var pot := HarborArt.cylinder("Pot", 0.2, 0.32, Vector3(-2.1, 0.32, 1.5), HarborArt.mat(Color(0.72, 0.40, 0.26), 0.9), 10)
	add_child(pot)
	var plant := HarborArt.model("nature-kit", "plant_bush", 1.6)
	plant.position = Vector3(-2.1, 0.46, 1.5)
	add_child(plant)
	var barrel := HarborArt.model("pirate-kit", "barrel", 0.38)
	barrel.position = Vector3(1.9, 0.16, 1.4)
	add_child(barrel)
	# Pendant lamp over the desk
	add_child(HarborArt.box("PendantCord", Vector3(0.02, 0.9, 0.02), Vector3(0.6, room_size.y - 0.3, -0.4), dark))
	var pendant := MeshInstance3D.new()
	var pc := CylinderMesh.new()
	pc.top_radius = 0.08
	pc.bottom_radius = 0.28
	pc.height = 0.22
	pendant.mesh = pc
	pendant.position = Vector3(0.6, room_size.y - 0.85, -0.4)
	pendant.material_override = HarborArt.mat(Color(0.20, 0.36, 0.30), 0.6, Color(0.5, 0.35, 0.15))
	add_child(pendant)
	for n in [desk, chair, cab]:
		var sh := HarborArt.blob_shadow(0.7, 0.3)
		sh.position = (n as Node3D).position + Vector3(0.0, 0.01, 0.0)
		add_child(sh)


func _add_cold_props() -> void:
	# Drain grate & ice chest; crates are spawned live by HarborDiorama.
	add_child(HarborArt.box("Drain", Vector3(0.6, 0.02, 0.6), Vector3(0.9, 0.17, 0.9), HarborArt.mat(Color(0.35, 0.40, 0.44), 0.5)))
	var chest := HarborArt.box("IceChest", Vector3(0.9, 0.55, 0.6), Vector3(-0.9, 0.44, 1.05), HarborArt.mat(Color(0.88, 0.93, 0.96), 0.4))
	add_child(chest)
	add_child(HarborArt.box("IceChestLid", Vector3(0.94, 0.06, 0.64), Vector3(-0.9, 0.74, 1.05), HarborArt.mat(HarborArt.SHED_SLATE, 0.5)))
	# Cold mist drifting low over the floor
	var mist := CPUParticles3D.new()
	mist.name = "ColdMist"
	mist.amount = 14
	mist.lifetime = 4.0
	mist.preprocess = 4.0
	mist.position = Vector3(0.0, 0.3, 0.0)
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(room_size.x * 0.4, 0.05, room_size.z * 0.4)
	mist.direction = Vector3(1, 0.2, 0)
	mist.spread = 180.0
	mist.initial_velocity_min = 0.05
	mist.initial_velocity_max = 0.15
	mist.gravity = Vector3.ZERO
	mist.scale_amount_min = 0.6
	mist.scale_amount_max = 1.1
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.2))
	curve.add_point(Vector2(0.5, 1.0))
	curve.add_point(Vector2(1.0, 0.3))
	mist.scale_amount_curve = curve
	var qm := QuadMesh.new()
	qm.size = Vector2(0.9, 0.5)
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mm.albedo_color = Color(0.9, 0.97, 1.0, 0.16)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	mm.albedo_texture = gt
	qm.material = mm
	mist.mesh = qm
	add_child(mist)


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
		var wall_node: Node3D = entry["node"]
		var stub: Node3D = entry["stub"]
		var local_normal: Vector3 = entry["normal"]
		var world_normal := (global_transform.basis * local_normal)
		world_normal.y = 0.0
		world_normal = world_normal.normalized()

		var should_hide := (not force_show_all) and (world_normal.dot(to_cam_xz) > 0.15)
		wall_node.visible = not should_hide
		stub.visible = should_hide
		if should_hide:
			newly_hidden.append(wall_name)

	if newly_hidden != _hidden_walls:
		_hidden_walls = newly_hidden
		hidden_walls_changed.emit(_hidden_walls)


func get_hidden_walls() -> PackedStringArray:
	return _hidden_walls


## Window glass materials (for night glow).
func get_window_materials() -> Array[StandardMaterial3D]:
	var out: Array[StandardMaterial3D] = []
	for wn in _walls:
		var n: Node3D = _walls[wn]["node"]
		if n.has_meta("glass"):
			out.append(n.get_meta("glass"))
	return out

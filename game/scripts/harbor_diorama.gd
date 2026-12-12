class_name HarborDiorama
extends Node3D
## M3 Live Diorama controller:
## Synchronizes Cold Store crates (spoil colors), Smoker shed + puffs, Net Loft,
## boat departure/return + berth trip chip, hired staff walking waypoints,
## and 3D click-to-open hitboxes with HarborSim.

signal object_clicked(action: String)

const TEX_DIR := "res://assets/textures/"
const GRADE_COLORS := {
	"A": Color(0.18, 0.56, 0.38),
	"B": Color(0.84, 0.67, 0.22),
	"C": Color(0.86, 0.43, 0.18),
	"D": Color(0.76, 0.25, 0.23),
}

var sim: HarborSim
var _boat_pivot: Node3D
var _crates_root: Node3D
var _staff_root: Node3D
var _smoker_built_group: Node3D
var _smoker_unbuilt_group: Node3D
var _smoke_puffs: Array[MeshInstance3D] = []
var _net_loft_upgrade_node: Node3D
var _berth_chip: Label3D
var _staff_actors: Array[Dictionary] = []

var _berth_pos: Vector3 = Vector3(-3.0, 0.15, 6.2)
var _sea_pos: Vector3 = Vector3(-9.5, 0.15, 13.5)
var _boat_target_pos: Vector3 = Vector3(-3.0, 0.15, 6.2)
var _time: float = 0.0

var _waypoints: Array[Vector3] = [
	Vector3(-1.2, 0.92, 1.8),  # Front of Office
	Vector3(3.1, 0.92, -0.5),  # Cold Store
	Vector3(3.2, 0.92, -2.9),  # Smoker pad
	Vector3(-3.0, 0.92, 3.2),  # Boat berth edge
	Vector3(0.8, 0.92, 2.2),   # Mid pier
]


func setup(p_sim: HarborSim, boat_pivot: Node3D) -> void:
	sim = p_sim
	_boat_pivot = boat_pivot
	_build_rooms()
	_build_berth_chip()
	_build_click_hitboxes()

	sim.day_advanced.connect(func(_i: Dictionary) -> void: sync_all())
	sim.trip_updated.connect(func(_t: Dictionary) -> void: sync_boat_and_chip())
	sim.catch_landed.connect(func(_c: Array[Dictionary]) -> void: sync_crates())
	sim.spoil_occurred.connect(func(_e: Array[Dictionary]) -> void: sync_crates())
	sim.sale_completed.connect(func(_r: Dictionary) -> void: sync_crates())
	sim.staff_changed.connect(func(_h: Array[Dictionary]) -> void: sync_staff())
	sim.upgrades_changed.connect(func() -> void: sync_upgrades())

	sync_all()


func _process(delta: float) -> void:
	_time += delta

	# Smoothly glide boat between berth and sea
	if _boat_pivot != null:
		var target := _boat_target_pos
		target.y = 0.15 + sin(_time * 1.9) * 0.08
		_boat_pivot.position = _boat_pivot.position.lerp(target, 1.0 - exp(-2.4 * delta))
		_boat_pivot.rotation.z = sin(_time * 1.3) * 0.035

	# Animate rising smoke puffs when smoker is actively processing a batch
	var smoking_now := sim != null and sim.smoker_unlocked and not sim.processing_batches.is_empty()
	for i in range(_smoke_puffs.size()):
		var puff := _smoke_puffs[i]
		puff.visible = smoking_now
		if smoking_now:
			var t := fmod(_time * 0.55 + float(i) * 0.33, 1.0)
			puff.position = Vector3(3.6, 3.25 + t * 2.1, -3.1)
			var s := 0.45 + t * 0.95
			puff.scale = Vector3(s, s, s)

	# Walk hired staff between pier waypoints
	for actor in _staff_actors:
		var node: Node3D = actor["node"]
		var wp_idx: int = int(actor["wp_idx"])
		var target_wp: Vector3 = _waypoints[wp_idx]
		var to_wp := target_wp - node.position
		to_wp.y = 0.0
		if to_wp.length() < 0.18:
			actor["wait"] = float(actor["wait"]) - delta
			if float(actor["wait"]) <= 0.0:
				actor["wp_idx"] = (wp_idx + 1) % _waypoints.size()
				actor["wait"] = 1.6
		else:
			var dir := to_wp.normalized()
			node.position += dir * 1.15 * delta
			node.rotation.y = atan2(dir.x, dir.z)


func sync_all() -> void:
	sync_crates()
	sync_upgrades()
	sync_boat_and_chip()
	sync_staff()


func sync_crates() -> void:
	if _crates_root == null or sim == null:
		return
	for c in _crates_root.get_children():
		c.queue_free()

	# Render up to 12 live crates in a 3x4 grid inside the Cold Store pad
	var max_crates := mini(sim.cold_store.size(), 12)
	for i in range(max_crates):
		var crate_data: Dictionary = sim.cold_store[i]
		var grade := str(crate_data.get("grade", "B"))
		var col: Color = GRADE_COLORS.get(grade, Color(0.84, 0.67, 0.22))
		var row := i / 3
		var col_i := i % 3
		var pos := Vector3(2.45 + float(col_i) * 0.82, 1.24, -0.45 + float(row) * 0.72)
		_crates_root.add_child(_make_box("LiveCrate_%d" % i, Vector3(0.68, 0.50, 0.58), pos, _make_mat(null, col, Vector3.ONE, 0.72)))


func sync_upgrades() -> void:
	if sim == null:
		return
	if _smoker_built_group != null:
		_smoker_built_group.visible = sim.smoker_unlocked
	if _smoker_unbuilt_group != null:
		_smoker_unbuilt_group.visible = not sim.smoker_unlocked
	if _net_loft_upgrade_node != null:
		_net_loft_upgrade_node.visible = sim.net_loft_level >= 2


func sync_boat_and_chip() -> void:
	if sim == null:
		return
	var at_sea := (not sim.active_trip.is_empty()) and (str(sim.active_trip.get("phase", "")) == "at_sea")
	_boat_target_pos = _sea_pos if at_sea else _berth_pos

	if _berth_chip != null:
		if sim.active_trip.is_empty():
			_berth_chip.visible = false
		else:
			_berth_chip.visible = true
			_berth_chip.text = "%s\n%s (%dd)" % [
				str(sim.active_trip["ground_name"]),
				str(sim.active_trip["phase"]).capitalize(),
				int(sim.active_trip["days_remaining"]),
			]


func sync_staff() -> void:
	if _staff_root == null or sim == null:
		return
	for c in _staff_root.get_children():
		c.queue_free()
	_staff_actors.clear()

	for i in range(sim.hired_staff.size()):
		var member: Dictionary = sim.hired_staff[i]
		var actor_node := _build_staff_figure(member)
		var start_wp := i % _waypoints.size()
		actor_node.position = _waypoints[start_wp]
		_staff_root.add_child(actor_node)
		_staff_actors.append({
			"id": str(member["id"]),
			"node": actor_node,
			"wp_idx": (start_wp + 1) % _waypoints.size(),
			"wait": 0.8 + float(i) * 0.5,
		})


func get_live_crate_count() -> int:
	return _crates_root.get_child_count() if _crates_root != null else 0


func get_staff_actor_count() -> int:
	return _staff_actors.size()


func try_pick_at_screen_pos(camera: Camera3D, screen_pos: Vector2) -> String:
	if camera == null or get_world_3d() == null:
		return ""
	var from := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 120.0)
	query.collide_with_bodies = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return ""
	var collider: Object = hit.get("collider")
	if collider is Node and (collider as Node).has_meta("diorama_action"):
		var action := str((collider as Node).get_meta("diorama_action"))
		object_clicked.emit(action)
		return action
	return ""


func _build_rooms() -> void:
	# 1. Cold Store pad (East wing on pier)
	var cold_tex := _load_tex("cold_tile.png")
	var metal_tex := _load_tex("wall_cold_metal.png")
	add_child(_make_box("ColdStoreFloor", Vector3(3.2, 0.14, 3.1), Vector3(3.25, 0.97, 0.45), _make_mat(cold_tex, Color(0.80, 0.89, 0.92), Vector3(2.0, 2.0, 1.0), 0.5)))
	add_child(_make_box("ColdStoreBackWall", Vector3(3.2, 1.9, 0.18), Vector3(3.25, 1.92, -1.05), _make_mat(metal_tex, Color(0.76, 0.84, 0.88), Vector3(2.0, 1.5, 1.0), 0.42)))

	_crates_root = Node3D.new()
	_crates_root.name = "LiveCrates"
	add_child(_crates_root)

	# 2. Processing / Smoker pad (North-East)
	var proc_tex := _load_tex("proc_stone.png")
	var brick_tex := _load_tex("brick_smoker.png")
	add_child(_make_box("SmokerPad", Vector3(3.0, 0.14, 2.4), Vector3(3.3, 0.97, -2.75), _make_mat(proc_tex, Color(0.62, 0.62, 0.60), Vector3(2.0, 2.0, 1.0), 0.88)))

	_smoker_unbuilt_group = Node3D.new()
	_smoker_unbuilt_group.name = "SmokerUnbuilt"
	_smoker_unbuilt_group.add_child(_make_box("UnbuiltCrate", Vector3(1.4, 0.55, 1.2), Vector3(3.3, 1.32, -2.8), _make_mat(null, Color(0.54, 0.48, 0.38), Vector3.ONE, 0.9)))
	add_child(_smoker_unbuilt_group)

	_smoker_built_group = Node3D.new()
	_smoker_built_group.name = "SmokerBuilt"
	_smoker_built_group.visible = false
	_smoker_built_group.add_child(_make_box("SmokerBody", Vector3(1.8, 1.7, 1.5), Vector3(3.3, 1.88, -2.9), _make_mat(brick_tex, Color(0.72, 0.40, 0.30), Vector3(1.5, 1.5, 1.0), 0.82)))
	_smoker_built_group.add_child(_make_box("SmokerChimney", Vector3(0.42, 1.35, 0.42), Vector3(3.6, 3.05, -3.1), _make_mat(null, Color(0.24, 0.24, 0.26), Vector3.ONE, 0.7)))
	add_child(_smoker_built_group)

	# Animated smoke puffs
	var puff_mat := StandardMaterial3D.new()
	puff_mat.albedo_color = Color(0.92, 0.92, 0.90, 0.62)
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in range(3):
		var puff := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.28
		puff.mesh = sph
		puff.material_override = puff_mat
		puff.visible = false
		add_child(puff)
		_smoke_puffs.append(puff)

	# 3. Net Loft pad (West)
	var loft_tex := _load_tex("loft_timber.png")
	add_child(_make_box("NetLoftPad", Vector3(2.4, 0.14, 2.8), Vector3(-4.2, 0.97, 2.4), _make_mat(loft_tex, Color(0.68, 0.52, 0.36), Vector3(2.0, 2.0, 1.0), 0.82)))
	add_child(_make_box("NetRack", Vector3(0.22, 1.35, 1.8), Vector3(-4.8, 1.72, 2.4), _make_mat(null, Color(0.32, 0.46, 0.40), Vector3.ONE, 0.78)))
	_net_loft_upgrade_node = _make_box("NetLoftGearBox", Vector3(0.9, 0.72, 0.9), Vector3(-3.8, 1.40, 2.4), _make_mat(null, Color(0.95, 0.40, 0.17), Vector3.ONE, 0.55))
	_net_loft_upgrade_node.visible = false
	add_child(_net_loft_upgrade_node)

	_staff_root = Node3D.new()
	_staff_root.name = "HiredStaff"
	add_child(_staff_root)


func _build_berth_chip() -> void:
	_berth_chip = Label3D.new()
	_berth_chip.name = "BerthTripChip"
	_berth_chip.position = Vector3(-3.0, 2.85, 6.2)
	_berth_chip.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_berth_chip.font_size = 34
	_berth_chip.outline_size = 8
	_berth_chip.modulate = Color(0.99, 0.96, 0.90)
	_berth_chip.visible = false
	add_child(_berth_chip)


func _build_click_hitboxes() -> void:
	var boxes := [
		["OfficeHitbox", Vector3(5.2, 2.8, 4.4), Vector3(-1.4, 2.3, -0.7), "trip"],
		["ColdStoreHitbox", Vector3(3.2, 2.0, 3.1), Vector3(3.25, 1.9, 0.45), "market"],
		["SmokerHitbox", Vector3(3.0, 2.2, 2.4), Vector3(3.3, 2.0, -2.75), "build"],
		["NetLoftHitbox", Vector3(2.4, 1.8, 2.8), Vector3(-4.2, 1.8, 2.4), "build"],
		["OwnerHitbox", Vector3(1.2, 2.0, 1.2), Vector3(4.2, 1.8, 6.6), "fish"],
		["BoatHitbox", Vector3(4.5, 2.0, 2.2), Vector3(-3.0, 1.1, 6.2), "trip"],
	]
	for b in boxes:
		var sb := StaticBody3D.new()
		sb.name = b[0]
		sb.position = b[2]
		sb.set_meta("diorama_action", b[3])
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = b[1]
		cs.shape = shape
		sb.add_child(cs)
		add_child(sb)


func _build_staff_figure(member: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Staff_" + str(member["id"])
	var coat_col := Color.html(str(member.get("coat_color", "#3d6b82")))
	var hat_col := Color.html(str(member.get("hat_color", "#f2c14e")))

	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.22
	cap.height = 0.90
	body.mesh = cap
	body.position = Vector3(0.0, 0.48, 0.0)
	body.material_override = _make_mat(null, coat_col, Vector3.ONE, 0.7)
	root.add_child(body)

	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.19
	head.mesh = sph
	head.position = Vector3(0.0, 1.08, 0.0)
	head.material_override = _make_mat(null, Color(0.92, 0.77, 0.65), Vector3.ONE, 0.75)
	root.add_child(head)

	var hat := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.18
	cyl.bottom_radius = 0.24
	cyl.height = 0.14
	hat.mesh = cyl
	hat.position = Vector3(0.0, 1.26, 0.0)
	hat.material_override = _make_mat(null, hat_col, Vector3.ONE, 0.65)
	root.add_child(hat)

	var tag := Label3D.new()
	tag.text = str(member.get("name", "Crew")).split(" ")[0]
	tag.position = Vector3(0.0, 1.62, 0.0)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 22
	tag.outline_size = 5
	root.add_child(tag)

	return root


func _make_box(node_name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	return mi


func _make_mat(tex: Texture2D, color: Color, uv_scale: Vector3, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	if tex != null:
		mat.albedo_texture = tex
		mat.albedo_color = Color.WHITE
		mat.uv1_scale = uv_scale
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return mat


func _load_tex(filename: String) -> Texture2D:
	var path := TEX_DIR + filename
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null

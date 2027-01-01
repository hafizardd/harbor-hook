class_name UpgradeDressing
extends Node3D
## Exterior level-upgrade props for harbor buildings (#170).
## Kept separate from CutawayRoom so wall art and base architecture stay clean.
## Wall-mounted groups listen to CutawayRoom.hidden_walls_changed and hide
## automatically when their wall cuts away. Celebratory bursts only play on
## live upgrades, never when loading a save.

const FROST_BLUE := Color(0.36, 0.62, 0.78)
const COPPER := Color(0.78, 0.45, 0.27)
const STEEL := Color(0.55, 0.60, 0.64)
const BUOY_ORANGE := Color(0.95, 0.47, 0.18)
const NET_GREEN := Color(0.24, 0.50, 0.42)
const BRASS := Color(0.87, 0.68, 0.30)

var _entries: Dictionary = {} # key -> {root, level, room, wall_groups: Dictionary}
var _primed: bool = false


func _init() -> void:
	name = "UpgradeDressing"


## Marks initial sync complete so subsequent upgrades play pop_in + confetti burst.
func mark_primed() -> void:
	_primed = true


## Shows a room at its level; an upgrade the player just bought is celebrated.
func sync_room_level(room: CutawayRoom, level: int) -> void:
	if room == null:
		return
	var before := room.level
	if room.set_level(level) and room.level > before and _primed:
		_celebrate(room, room.global_position + Vector3(0.0, room.room_size.y + 0.4, 0.0))


## Cold Store Lv.2 exterior: condenser & insulated pipes on the North wall,
## brass trim badge above the South door, stacked ice crates tucked east.
func sync_cold_store(room: CutawayRoom, level: int) -> void:
	if room == null:
		return
	room.set_level(level)
	var key := "cold_store"
	var want := level >= 2
	var entry: Dictionary = _entries.get(key, {})
	if not want:
		if not entry.is_empty():
			_set_visible(entry, false)
		return
	if entry.is_empty():
		entry = _build_cold_store_dressing(room)
		_entries[key] = entry
	var was_vis := bool((entry["root"] as Node3D).visible)
	_set_visible(entry, true)
	entry["level"] = level
	_sync_wall_visibility(entry)
	if not was_vis and _primed:
		_celebrate(entry["root"] as Node3D, room.global_position + Vector3(0.0, 2.2, 0.0))


## Net Loft Lv.2 exterior: brass-tipped ridge crest, front fascia trim,
## hanging glass buoys & coiled rope on plot B (open shelter, no cutaway walls).
func sync_net_loft(xf: Transform3D, level: int) -> void:
	var key := "net_loft"
	var want := level >= 2
	var entry: Dictionary = _entries.get(key, {})
	if not want:
		if not entry.is_empty():
			_set_visible(entry, false)
		return
	if entry.is_empty():
		entry = _build_net_loft_dressing(xf)
		_entries[key] = entry
	var was_vis := bool((entry["root"] as Node3D).visible)
	_set_visible(entry, true)
	entry["level"] = level
	if not was_vis and _primed:
		_celebrate(entry["root"] as Node3D, xf.origin + Vector3(0.0, 2.6, 0.0))


## Any plot building reaching Lv.2 gets a clean crest plaque & wall props that
## hide with the cut-away wall they hang on.
func sync_plot_room(plot_id: String, room: CutawayRoom, building_id: String, level: int) -> void:
	var key := "plot_" + plot_id
	var want := room != null and level >= 2
	var entry: Dictionary = _entries.get(key, {})
	if not want:
		if not entry.is_empty():
			_set_visible(entry, false)
		return
	if not entry.is_empty() and (entry["room"] != room or str(entry.get("building_id", "")) != building_id):
		remove_entry(key)
		entry = {}
	if entry.is_empty():
		entry = _build_plot_room_dressing(key, room, building_id)
		_entries[key] = entry
	var was_vis := bool((entry["root"] as Node3D).visible)
	_set_visible(entry, true)
	entry["level"] = level
	_sync_wall_visibility(entry)
	if not was_vis and _primed:
		_celebrate(entry["root"] as Node3D, room.global_position + Vector3(0.0, room.room_size.y + 0.3, 0.0))


func remove_entry(key: String) -> void:
	var entry: Dictionary = _entries.get(key, {})
	if entry.is_empty():
		return
	_entries.erase(key)
	var root := entry["root"] as Node3D
	if root != null and is_instance_valid(root):
		if root.get_parent() != null:
			root.get_parent().remove_child(root)
		root.queue_free()


func has_active_dressing(key: String) -> bool:
	var entry: Dictionary = _entries.get(key, {})
	if entry.is_empty():
		return false
	var root := entry["root"] as Node3D
	return root != null and is_instance_valid(root) and root.visible


func get_wall_group(key: String, wall_name: String) -> Node3D:
	var entry: Dictionary = _entries.get(key, {})
	if entry.is_empty():
		return null
	var groups: Dictionary = entry.get("wall_groups", {})
	return groups.get(wall_name, null) as Node3D


func _set_visible(entry: Dictionary, on: bool) -> void:
	var root := entry["root"] as Node3D
	if root != null and is_instance_valid(root):
		root.visible = on


func _build_cold_store_dressing(room: CutawayRoom) -> Dictionary:
	var root := Node3D.new()
	root.name = "ColdStoreUpgrade"
	root.position = room.position
	root.rotation.y = room.rotation.y
	root.visible = false
	add_child(root)

	var sz := room.room_size
	var half_x := sz.x * 0.5
	var half_z := sz.z * 0.5
	var wall_groups: Dictionary = {}

	# North wall: industrial chill condenser unit + insulated copper/steel pipe runs.
	var north := Node3D.new()
	north.name = "WallNorth"
	root.add_child(north)
	north.add_child(HarborArt.box("CondenserBody", Vector3(0.92, 0.58, 0.34), Vector3(0.55, 1.56, -half_z - 0.19), HarborArt.mat(STEEL, 0.72)))
	north.add_child(HarborArt.box("CondenserCap", Vector3(0.98, 0.06, 0.40), Vector3(0.55, 1.88, -half_z - 0.19), HarborArt.mat(FROST_BLUE, 0.75)))
	north.add_child(HarborArt.cylinder("FanRing", 0.21, 0.07, Vector3(0.55, 1.56, -half_z - 0.37), HarborArt.mat(HarborArt.IRON, 0.75), 10))
	north.get_node("FanRing").rotation_degrees = Vector3(90.0, 0.0, 0.0)
	north.add_child(HarborArt.cylinder("FanHub", 0.07, 0.09, Vector3(0.55, 1.56, -half_z - 0.38), HarborArt.mat(HarborArt.CREAM, 0.7), 8))
	north.get_node("FanHub").rotation_degrees = Vector3(90.0, 0.0, 0.0)
	north.add_child(HarborArt.cylinder("PipeA", 0.04, 1.12, Vector3(-0.08, 1.24, -half_z - 0.09), HarborArt.mat(COPPER, 0.65), 7))
	north.add_child(HarborArt.cylinder("PipeB", 0.04, 1.12, Vector3(0.06, 1.24, -half_z - 0.09), HarborArt.mat(FROST_BLUE, 0.75), 7))
	north.add_child(HarborArt.box("PipeBracket", Vector3(0.32, 0.06, 0.12), Vector3(-0.01, 1.55, -half_z - 0.06), HarborArt.mat(HarborArt.IRON, 0.7)))
	north.add_child(HarborArt.box("PipeHeader", Vector3(0.52, 0.08, 0.10), Vector3(0.24, 1.66, -half_z - 0.10), HarborArt.mat(COPPER, 0.65)))
	HarborArt.merge_static(north, "NorthChillMesh", false)
	wall_groups["North"] = north

	# South wall: insulated frost-blue awning + brass "II" trim crest above the door.
	var south := Node3D.new()
	south.name = "WallSouth"
	root.add_child(south)
	south.add_child(HarborArt.box("Awning", Vector3(1.56, 0.07, 0.42), Vector3(0.0, sz.y - 0.22, half_z + 0.18), HarborArt.mat(FROST_BLUE, 0.78)))
	south.get_node("Awning").rotation_degrees = Vector3(12.0, 0.0, 0.0)
	for sx: float in [-0.66, 0.66]:
		south.add_child(HarborArt.box("AwningBracket", Vector3(0.06, 0.24, 0.28), Vector3(sx, sz.y - 0.34, half_z + 0.10), HarborArt.mat(HarborArt.IRON, 0.75)))
	south.add_child(HarborArt.box("TierTrim", Vector3(sz.x * 0.96, 0.09, 0.07), Vector3(0.0, sz.y - 0.02, half_z + 0.05), HarborArt.mat(BRASS, 0.6)))
	HarborArt.merge_static(south, "SouthAwningMesh", false)
	wall_groups["South"] = south

	# East wall: frost gauge box + exterior trim strip + ground ice chest tucked tight.
	var east := Node3D.new()
	east.name = "WallEast"
	root.add_child(east)
	east.add_child(HarborArt.box("WallTrim", Vector3(0.07, 0.09, sz.z * 0.96), Vector3(half_x + 0.05, sz.y - 0.02, 0.0), HarborArt.mat(BRASS, 0.6)))
	east.add_child(HarborArt.box("ChillChest", Vector3(0.34, 0.36, 0.64), Vector3(half_x + 0.22, 0.18, -0.58), HarborArt.mat(HarborArt.CREAM, 0.8)))
	east.add_child(HarborArt.box("ChillLid", Vector3(0.38, 0.07, 0.68), Vector3(half_x + 0.22, 0.39, -0.58), HarborArt.mat(FROST_BLUE, 0.78)))
	east.add_child(HarborArt.box("CrateStack", Vector3(0.32, 0.24, 0.44), Vector3(half_x + 0.21, 0.12, 0.20), HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.88)))
	east.add_child(HarborArt.box("CrateStackTop", Vector3(0.28, 0.20, 0.38), Vector3(half_x + 0.20, 0.34, 0.18), HarborArt.mat(HarborArt.TIMBER, 0.88)))
	HarborArt.merge_static(east, "EastChillMesh", false)
	wall_groups["East"] = east

	# West wall: subtle brass trim band matching East & South.
	var west := Node3D.new()
	west.name = "WallWest"
	root.add_child(west)
	west.add_child(HarborArt.box("WallTrim", Vector3(0.07, 0.09, sz.z * 0.96), Vector3(-half_x - 0.05, sz.y - 0.02, 0.0), HarborArt.mat(BRASS, 0.6)))
	HarborArt.merge_static(west, "WestTrimMesh", false)
	wall_groups["West"] = west

	var entry := {"root": root, "level": 2, "room": room, "wall_groups": wall_groups, "building_id": "cold_store"}
	room.hidden_walls_changed.connect(func(_h: PackedStringArray) -> void: _sync_wall_visibility(entry))
	return entry


func _build_net_loft_dressing(xf: Transform3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "NetLoftUpgrade"
	root.position = xf.origin
	root.rotation.y = xf.basis.get_euler().y
	root.visible = false
	add_child(root)

	# Upgraded ochre roof ridge cap + brass finial + front eave sign trim + buoy garland.
	var mesh_group := Node3D.new()
	mesh_group.name = "LoftTrimGroup"
	root.add_child(mesh_group)
	mesh_group.add_child(HarborArt.box("RidgeBeam", Vector3(0.16, 0.10, 3.16), Vector3(0.0, 2.97, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.85)))
	for fz: float in [-1.52, 1.52]:
		mesh_group.add_child(HarborArt.cylinder("Finial", 0.06, 0.24, Vector3(0.0, 3.10, fz), HarborArt.mat(BRASS, 0.55), 8))
	mesh_group.add_child(HarborArt.box("EaveSign", Vector3(0.08, 0.24, 1.48), Vector3(1.16, 2.08, 0.0), HarborArt.mat(HarborArt.CREAM, 0.85)))
	mesh_group.add_child(HarborArt.box("EaveFrame", Vector3(0.06, 0.30, 1.56), Vector3(1.14, 2.08, 0.0), HarborArt.mat(NET_GREEN, 0.82)))
	# Hanging buoy floats along the open south beam
	for i in 5:
		var fx := -0.84 + float(i) * 0.42
		var col := BUOY_ORANGE if i % 2 == 0 else FROST_BLUE
		var sm := SphereMesh.new()
		sm.radius = 0.095
		sm.height = 0.19
		sm.radial_segments = 8
		sm.rings = 4
		var mi := MeshInstance3D.new()
		mi.name = "BuoyFloat_%d" % i
		mi.mesh = sm
		mi.position = Vector3(fx, 1.98, 1.32)
		mi.material_override = HarborArt.mat(col, 0.65)
		mesh_group.add_child(mi)
	# Stacked spare trap/coil right beside the north-east post
	mesh_group.add_child(HarborArt.cylinder("RopeCoil", 0.28, 0.16, Vector3(0.86, 0.13, 0.96), HarborArt.mat(HarborArt.ROPE, 0.92), 10))
	mesh_group.add_child(HarborArt.cylinder("RopeCoilTop", 0.20, 0.12, Vector3(0.86, 0.26, 0.96), HarborArt.mat(HarborArt.ROPE.darkened(0.12), 0.92), 10))
	HarborArt.merge_static(mesh_group, "NetLoftUpgradeMesh", false)

	return {"root": root, "level": 2, "room": null, "wall_groups": {}, "building_id": "net_loft"}


func _build_plot_room_dressing(key: String, room: CutawayRoom, building_id: String) -> Dictionary:
	var root := Node3D.new()
	root.name = "PlotUpgrade_" + key
	root.position = room.position
	root.rotation.y = room.rotation.y
	root.visible = false
	add_child(root)

	var sz := room.room_size
	var half_x := sz.x * 0.5
	var half_z := sz.z * 0.5
	var wall_groups: Dictionary = {}
	var accent: Color = BRASS
	if building_id in ["aquarium", "boat_shed"]:
		accent = FROST_BLUE
	elif building_id in ["crew_mess", "sales_counter"]:
		accent = BUOY_ORANGE
	elif building_id in ["bait_station", "training_shed"]:
		accent = NET_GREEN

	for wall_spec: Array in [
		["North", Vector3(sz.x * 0.94, 0.08, 0.07), Vector3(0.0, sz.y - 0.02, -half_z - 0.04)],
		["South", Vector3(sz.x * 0.94, 0.08, 0.07), Vector3(0.0, sz.y - 0.02, half_z + 0.04)],
		["East", Vector3(0.07, 0.08, sz.z * 0.94), Vector3(half_x + 0.04, sz.y - 0.02, 0.0)],
		["West", Vector3(0.07, 0.08, sz.z * 0.94), Vector3(-half_x - 0.04, sz.y - 0.02, 0.0)],
	]:
		var wname := str(wall_spec[0])
		var grp := Node3D.new()
		grp.name = "Wall" + wname
		root.add_child(grp)
		grp.add_child(HarborArt.box("Trim", wall_spec[1] as Vector3, wall_spec[2] as Vector3, HarborArt.mat(accent, 0.65)))
		if wname == "North":
			grp.add_child(HarborArt.box("RoofVent", Vector3(0.46, 0.24, 0.34), Vector3(0.0, sz.y + 0.12, -half_z + 0.10), HarborArt.mat(STEEL, 0.72)))
		HarborArt.merge_static(grp, wname + "UpgradeMesh", false)
		wall_groups[wname] = grp

	var entry := {"root": root, "level": 2, "room": room, "wall_groups": wall_groups, "building_id": building_id}
	room.hidden_walls_changed.connect(func(_h: PackedStringArray) -> void: _sync_wall_visibility(entry))
	return entry


func _sync_wall_visibility(entry: Dictionary) -> void:
	var room := entry.get("room", null) as CutawayRoom
	var groups: Dictionary = entry.get("wall_groups", {})
	if room == null or not is_instance_valid(room) or groups.is_empty():
		return
	var hidden := room.get_hidden_walls()
	for wname: Variant in groups:
		var grp := groups[wname] as Node3D
		if grp != null and is_instance_valid(grp):
			grp.visible = not hidden.has(str(wname))


func _celebrate(target: Node3D, world_pos: Vector3) -> void:
	HarborArt.pop_in(target)
	if _low_effects():
		return
	var burst := CPUParticles3D.new()
	burst.name = "UpgradeBurst"
	burst.one_shot = true
	burst.explosiveness = 0.92
	burst.amount = 18
	burst.lifetime = 0.95
	burst.direction = Vector3.UP
	burst.spread = 65.0
	burst.initial_velocity_min = 2.0
	burst.initial_velocity_max = 3.8
	burst.gravity = Vector3(0.0, -5.8, 0.0)
	burst.scale_amount_min = 0.55
	burst.scale_amount_max = 1.0
	var pm := BoxMesh.new()
	pm.size = Vector3(0.11, 0.11, 0.04)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.7
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.material = mat
	burst.mesh = pm
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.84, 0.34, 1.0))
	ramp.add_point(0.5, Color(0.95, 0.50, 0.22, 0.95))
	ramp.set_color(ramp.get_point_count() - 1, Color(1.0, 0.96, 0.82, 0.0))
	burst.color_ramp = ramp
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(burst)
	burst.global_position = world_pos
	burst.emitting = true
	var tw := burst.create_tween()
	tw.tween_interval(1.25)
	tw.tween_callback(burst.queue_free)


func _low_effects() -> bool:
	var s := get_node_or_null("/root/Settings")
	return s != null and s.has_method("is_low_effects") and bool(s.call("is_low_effects"))

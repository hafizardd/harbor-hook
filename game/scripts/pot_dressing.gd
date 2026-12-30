class_name PotDressing
extends Node3D
## Crab and lobster pots in the diorama (#112): the free ones stacked ashore and
## a colored buoy in the water for each string that is out. Two draw calls.

const BUOY_COLORS: Array[Color] = [Color(0.95, 0.47, 0.18), Color(0.93, 0.89, 0.80), Color(0.66, 0.20, 0.16)]
## Three on the deck, two on those, one on top.
const STACK: Array[Vector3] = [
	Vector3(0.0, 0.0, -0.52), Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.52),
	Vector3(0.0, 0.36, -0.26), Vector3(0.0, 0.36, 0.26), Vector3(0.0, 0.72, 0.0),
]

var _stack: MultiMeshInstance3D
var _buoys: MultiMeshInstance3D
var _spots: Array[Vector3] = []
var _time: float = 0.0


## `spots`: where buoys may float, one per possible string.
func setup(stack_at: Transform3D, spots: Array[Vector3]) -> void:
	name = "PotDressing"
	_spots = spots
	_stack = _many("PotStack", _pot_mesh(), STACK.size())
	_stack.transform = stack_at
	_buoys = _many("PotBuoys", _buoy_mesh(), spots.size())
	set_process(false)


func sync(pots: SimPots, animate: bool = true) -> void:
	var free := mini(pots.pots_free(), STACK.size())
	var grew := free > _stack.multimesh.visible_instance_count
	for i in STACK.size():
		# A little uneven, like someone stacked them by hand.
		_stack.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, sin(float(i) * 7.3) * 0.09), STACK[i]))
	_stack.multimesh.visible_instance_count = free
	if grew and animate:
		HarborArt.bounce(_stack, 0.1)
	var out := mini(pots.strings.size(), _spots.size())
	_buoys.multimesh.visible_instance_count = out
	set_process(out > 0)
	_float_buoys()


func shown() -> Vector2i:
	return Vector2i(_stack.multimesh.visible_instance_count, _buoys.multimesh.visible_instance_count)


func _process(real_delta: float) -> void:
	var delta := WorldTime.scaled(real_delta)
	_time += delta
	_float_buoys()


func _float_buoys() -> void:
	for i in _buoys.multimesh.visible_instance_count:
		var phase := _time * 1.7 + float(i) * 2.1
		var tilt := Basis(Vector3.FORWARD, sin(phase) * 0.16) * Basis(Vector3.RIGHT, cos(phase * 0.8) * 0.12)
		_buoys.multimesh.set_instance_transform(i, Transform3D(tilt, _spots[i] + Vector3.UP * sin(phase * 1.1) * 0.05))


func _many(node_name: String, mesh: Mesh, count: int) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


## A wooden creel: slatted floor, three hoops, laths and a net over it.
static func _pot_mesh() -> Mesh:
	var parts := Node3D.new()
	var wood := HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.9)
	var hoop := HarborArt.mat(HarborArt.TIMBER, 0.9)
	var net := HarborArt.mat(Color(0.20, 0.34, 0.31), 0.9)
	for z: float in [-0.17, 0.0, 0.17]:
		parts.add_child(HarborArt.box("Floor", Vector3(0.70, 0.04, 0.09), Vector3(0.0, 0.03, z), wood))
	const STEPS := 5
	for x: float in [-0.32, 0.0, 0.32]:
		for i in STEPS:
			var a0 := PI * float(i) / STEPS
			var a1 := PI * float(i + 1) / STEPS
			var p0 := Vector3(x, 0.05 + sin(a0) * 0.29, cos(a0) * 0.21)
			var p1 := Vector3(x, 0.05 + sin(a1) * 0.29, cos(a1) * 0.21)
			var bar := HarborArt.box("Hoop", Vector3(0.045, 0.04, p0.distance_to(p1) + 0.02), (p0 + p1) * 0.5, hoop)
			bar.rotation.x = atan2(-(p1.y - p0.y), p1.z - p0.z)
			parts.add_child(bar)
	for i in range(1, STEPS):
		var a := PI * float(i) / STEPS
		parts.add_child(HarborArt.box("Lath", Vector3(0.72, 0.03, 0.045), Vector3(0.0, 0.055 + sin(a) * 0.30, cos(a) * 0.215), wood))
	# Netting: dark panels just inside the laths, so the pot reads as solid.
	for i in STEPS:
		var a := PI * (float(i) + 0.5) / STEPS
		var panel := HarborArt.box("Net", Vector3(0.64, 0.012, 0.16), Vector3(0.0, 0.05 + sin(a) * 0.255, cos(a) * 0.185), net)
		panel.rotation.x = PI * 0.5 - a
		parts.add_child(panel)
	parts.add_child(HarborArt.cylinder("Rope", 0.09, 0.05, Vector3(0.18, 0.37, 0.0), HarborArt.mat(HarborArt.ROPE, 0.92), 8))
	return _take_mesh(parts)


static func _buoy_mesh() -> Mesh:
	var parts := Node3D.new()
	parts.add_child(HarborArt.cylinder("Body", 0.20, 0.26, Vector3(0.0, 0.08, 0.0), HarborArt.mat(BUOY_COLORS[0], 0.8), 10))
	parts.add_child(HarborArt.cylinder("Band", 0.205, 0.08, Vector3(0.0, 0.10, 0.0), HarborArt.mat(BUOY_COLORS[1], 0.8), 10))
	parts.add_child(HarborArt.cylinder("Shoulder", 0.13, 0.10, Vector3(0.0, 0.25, 0.0), HarborArt.mat(BUOY_COLORS[0], 0.8), 10))
	parts.add_child(HarborArt.cylinder("Stick", 0.025, 0.72, Vector3(0.0, 0.62, 0.0), HarborArt.mat(HarborArt.TIMBER, 0.9), 6))
	parts.add_child(HarborArt.box("Flag", Vector3(0.24, 0.15, 0.02), Vector3(0.13, 0.88, 0.0), HarborArt.mat(BUOY_COLORS[2], 0.85)))
	return _take_mesh(parts)


static func _take_mesh(parts: Node3D) -> Mesh:
	var merged := HarborArt.merge_static(parts, "Merged", false)
	var mesh := merged.mesh
	if merged.material_override != null:
		mesh.surface_set_material(0, merged.material_override)
	parts.free()
	return mesh

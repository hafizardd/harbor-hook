class_name SightLine
extends RefCounted
## Is anything built between two points? Reads the real meshes of the harbor, so a
## roof, a sign or a tree counts as what it is and not as a guessed box. Used to
## pick camera shots that show the people who talk.

## Things that never hide anybody: flat, see-through or far away.
const SKIP_NAMES: Array[String] = ["Sea", "Water", "Horizon", "Sky", "BlobShadow", "Beam", "Smoke", "Foam", "Wake", "Gull"]

## Bystanders, at the height of their chest. They cost a shot, they do not forbid it.
var crowd: Array[Vector3] = []

var _solids: Array[Dictionary] = [] # {mesh, inv: Transform3D, box: AABB in the world}


## Collects what stands near a spot. `without` are nodes that may be in the way,
## such as the people who are filmed.
func gather(world: Node3D, around: AABB, without: Array[Node]) -> void:
	_solids.clear()
	_collect(world, around, without)


func _collect(node: Node, around: AABB, without: Array[Node]) -> void:
	if without.has(node):
		return
	for word in SKIP_NAMES:
		if node.name.contains(word):
			return
	var room := node as CutawayRoom
	if node is Node3D and not (node as Node3D).visible and not (node.get_parent() is CutawayRoom) and room == null:
		return # the walls of a room come and go with the camera, the rest is not there
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null and not _is_clear(mi):
		_add(mi.mesh, mi.global_transform, around)
	var many := node as MultiMeshInstance3D
	if many != null and many.multimesh != null and many.multimesh.mesh != null:
		for i in many.multimesh.instance_count:
			_add(many.multimesh.mesh, many.global_transform * many.multimesh.get_instance_transform(i), around)
	for c in node.get_children():
		_collect(c, around, without)


static func _is_clear(mi: MeshInstance3D) -> bool:
	var mat := mi.material_override as BaseMaterial3D
	return mat != null and mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA


func _add(mesh: Mesh, xf: Transform3D, around: AABB) -> void:
	var box := xf * mesh.get_aabb()
	if box.size.length() > 0.35 and box.intersects(around) and absf(xf.basis.determinant()) > 0.000001:
		_solids.append({"mesh": mesh, "inv": xf.affine_inverse(), "box": box})


## True when nothing stands between the two points.
func is_clear(from: Vector3, to: Vector3) -> bool:
	for s in _solids:
		if (s["box"] as AABB).intersects_segment(from, to) == null:
			continue
		var tri := (s["mesh"] as Mesh).generate_triangle_mesh()
		var inv: Transform3D = s["inv"]
		if tri != null and not tri.intersect_segment(inv * from, inv * to).is_empty():
			return false
	return true


func size() -> int:
	return _solids.size()


# --- Two people talking ---

const YAWS: int = 24
const PITCHES: Array[float] = [-17.0, -25.0, -36.0, -50.0, -64.0]
const HEAD := 0.78 # of a body of scale 1
## The best side to watch somebody from: enough of the face, and the other's shoulder.
const BEST_ANGLE := 64.0

## The view on two people who face each other, for a camera with a narrow lens:
## {yaw, pitch, height, focus, clear}. `seen` is the one whose face matters.
## Both heads are free of anything built; with no such place it is the least bad one.
func two_shot(seen: Vector3, other: Vector3, body: float, near_yaw: float, fov: float) -> Dictionary:
	var middle := (seen + other) * 0.5
	var apart := Vector2(seen.x - other.x, seen.z - other.z).length()
	var facing := rad_to_deg(atan2(other.x - seen.x, other.z - seen.z))
	var best := {}
	var best_cost := 1e9
	for wide: float in [2.9, 2.3, 1.8, 1.4]:
		var height := maxf(wide * body, apart * 1.5 + 0.8 * body)
		var focus := middle + Vector3(0.0, HEAD * body - 0.17 * height, 0.0)
		for p in PITCHES.size():
			for i in YAWS:
				var yaw := float(i) * 360.0 / float(YAWS)
				var side := absf(wrapf(yaw - facing, -180.0, 180.0))
				var cost := absf(side - BEST_ANGLE) / 40.0 + 0.55 * float(p) + (0.0 if wide > 2.5 else 0.8) \
					+ absf(wrapf(yaw - near_yaw, -180.0, 180.0)) / 400.0
				if side > 125.0:
					cost += 2.0 # the back of the head
				elif side < 24.0:
					cost += 1.5 # one hides the other
				if cost >= best_cost:
					continue
				var rot := Basis.from_euler(Vector3(deg_to_rad(PITCHES[p]), deg_to_rad(yaw), 0.0))
				var eye := focus + rot * Vector3(0.0, 0.0, height / (2.0 * tan(deg_to_rad(fov) * 0.5)))
				var cuts := blocked(eye, rot.x, [seen + Vector3(0.0, HEAD * body, 0.0), other + Vector3(0.0, HEAD * body, 0.0), seen + Vector3(0.0, 0.4 * body, 0.0)], body)
				cost += 6.0 * float(cuts)
				var clear := cuts == 0
				for at in crowd:
					if Geometry3D.get_closest_point_to_segment(at, eye, seen + Vector3(0.0, 0.6 * body, 0.0)).distance_to(at) < 0.5 * body:
						cost += 1.6
				if cost < best_cost:
					best_cost = cost
					best = {"yaw": yaw, "pitch": PITCHES[p], "height": height, "focus": focus, "clear": clear}
		if not best.is_empty() and bool(best["clear"]):
			break
	return best


## How many of the lines from the camera are cut: to each point, and past it on
## both sides so that a face is not squeezed between two walls.
func blocked(eye: Vector3, right: Vector3, points: Array, body: float) -> int:
	var n := 0
	for at: Vector3 in points:
		for off: float in [0.0, -0.24, 0.24]:
			if not is_clear(eye, at + right * off * body):
				n += 1
	return n

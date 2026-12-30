class_name WalkFinds
extends Node3D
## Small things that lie about in the harbor to be picked up (#306): a letter, a
## lost key, half a name board. Each floats a little over a soft ring of light, so
## it reads from the view above too.

const RING_COLOR := Color(1.0, 0.86, 0.45)
const PAPER := Color(0.96, 0.92, 0.80)
const BRASS := Color(0.80, 0.62, 0.28)
const GLASS := Color(0.45, 0.68, 0.60)

var map: WalkMap
var _things: Dictionary = {} # id -> {node, at, name, verb}
var _t: float = 0.0


func setup(p_map: WalkMap) -> void:
	name = "WalkFinds"
	map = p_map


## Shows exactly these: [{id, at: [x, z], prop, thing}].
func show_things(list: Array[Dictionary]) -> void:
	var wanted: Dictionary = {}
	for f in list:
		wanted[f["id"]] = true
		if not _things.has(f["id"]):
			_add(f)
	for id: String in _things.keys():
		if not wanted.has(id):
			(_things[id]["node"] as Node3D).queue_free()
			_things.erase(id)


## {id, at, node, height, name, detail} for HarborWalk.
func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in _things:
		var t: Dictionary = _things[id]
		out.append({"id": id, "at": t["at"], "node": t["node"], "height": 0.55, "reach": 1.25, "name": t["name"], "detail": t["verb"]})
	return out


func step(delta: float) -> void:
	_t += delta
	for id: String in _things:
		var item := (_things[id]["node"] as Node3D).get_child(0) as Node3D
		item.position.y = 0.2 + 0.05 * sin(_t * 2.2)
		item.rotation.y = _t * 0.9


func _add(f: Dictionary) -> void:
	var raw := f["at"] as Array
	var at := map.nearest_stand(float(raw[0]), float(raw[1]), 3.0)
	if at == Vector2.INF:
		push_error("WalkFinds: nobody can reach %s" % f["id"])
		return
	var root := Node3D.new()
	root.position = Vector3(at.x, map.floor_at(at.x, at.y), at.y)
	var item := Node3D.new()
	_build(item, str(f["prop"]))
	HarborArt.merge_static(item, "Item", false)
	root.add_child(item)
	root.add_child(_ring())
	add_child(root)
	_things[f["id"]] = {"node": root, "at": at, "name": str(f["thing"]), "verb": "Look" if str(f["prop"]) == "look" else "Pick up"}


static func _ring() -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.27
	mesh.outer_radius = 0.33
	mesh.rings = 20
	mesh.ring_segments = 4
	ring.mesh = mesh
	ring.scale.y = 0.2
	ring.position.y = 0.04
	ring.material_override = HarborArt.mat(RING_COLOR, 0.9, RING_COLOR)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


static func _build(root: Node3D, prop: String) -> void:
	var box := func(size: Vector3, pos: Vector3, color: Color) -> void:
		root.add_child(HarborArt.box("Part", size, pos, HarborArt.mat(color, 0.9)))
	var rod := func(radius: float, height: float, pos: Vector3, color: Color) -> void:
		root.add_child(HarborArt.cylinder("Part", radius, height, pos, HarborArt.mat(color, 0.9)))
	match prop:
		"letter":
			box.call(Vector3(0.34, 0.24, 0.02), Vector3(0.0, 0.12, 0.0), PAPER)
			box.call(Vector3(0.08, 0.08, 0.03), Vector3(0.0, 0.12, 0.005), Color(0.72, 0.22, 0.17))
		"book":
			box.call(Vector3(0.30, 0.38, 0.09), Vector3(0.0, 0.19, 0.0), Color(0.30, 0.38, 0.44))
			box.call(Vector3(0.27, 0.35, 0.07), Vector3(0.02, 0.19, 0.0), PAPER)
		"box":
			box.call(Vector3(0.34, 0.24, 0.26), Vector3(0.0, 0.12, 0.0), Color(0.76, 0.60, 0.42))
			box.call(Vector3(0.05, 0.25, 0.27), Vector3(0.0, 0.12, 0.0), PAPER)
		"bottle":
			rod.call(0.08, 0.24, Vector3(0.0, 0.12, 0.0), GLASS)
			rod.call(0.035, 0.12, Vector3(0.0, 0.29, 0.0), GLASS)
			rod.call(0.04, 0.05, Vector3(0.0, 0.36, 0.0), Color(0.70, 0.52, 0.36))
		"bowl":
			rod.call(0.11, 0.04, Vector3(0.0, 0.05, 0.0), Color(0.27, 0.48, 0.66))
			rod.call(0.19, 0.10, Vector3(0.0, 0.12, 0.0), Color(0.33, 0.56, 0.74))
			rod.call(0.16, 0.02, Vector3(0.0, 0.17, 0.0), PAPER)
		"plank":
			box.call(Vector3(0.52, 0.17, 0.05), Vector3(0.0, 0.14, 0.0), Color(0.62, 0.43, 0.27))
			box.call(Vector3(0.38, 0.05, 0.06), Vector3(-0.03, 0.14, 0.0), PAPER)
		"tool":
			rod.call(0.045, 0.18, Vector3(0.0, 0.27, 0.0), Color(0.70, 0.42, 0.24))
			box.call(Vector3(0.06, 0.22, 0.02), Vector3(0.0, 0.10, 0.0), Color(0.72, 0.75, 0.77))
		"key":
			box.call(Vector3(0.05, 0.26, 0.04), Vector3(0.0, 0.14, 0.0), BRASS)
			box.call(Vector3(0.12, 0.05, 0.04), Vector3(0.05, 0.04, 0.0), BRASS)
			box.call(Vector3(0.16, 0.14, 0.04), Vector3(0.0, 0.32, 0.0), BRASS)
		"cup":
			box.call(Vector3(0.24, 0.08, 0.24), Vector3(0.0, 0.05, 0.0), Color(0.36, 0.25, 0.18))
			rod.call(0.05, 0.14, Vector3(0.0, 0.15, 0.0), BRASS)
			rod.call(0.12, 0.05, Vector3(0.0, 0.24, 0.0), BRASS)
		"look":
			box.call(Vector3(0.30, 0.34, 0.04), Vector3(0.0, 0.18, 0.0), Color(0.93, 0.90, 0.83))
			box.call(Vector3(0.24, 0.28, 0.05), Vector3(0.0, 0.18, 0.0), Color(0.16, 0.21, 0.27))
			box.call(Vector3(0.02, 0.28, 0.06), Vector3(0.0, 0.18, 0.0), Color(0.93, 0.90, 0.83))
		_:
			push_error("WalkFinds: unknown prop '%s'" % prop)

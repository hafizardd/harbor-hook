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
		out.append({"id": id, "at": t["at"], "node": t["node"], "height": float(t.get("height", 0.55)), "reach": 1.6 if t.has("anim") else 1.25, "name": t["name"], "detail": t["verb"]})
	return out


func step(delta: float) -> void:
	_t += delta
	for id: String in _things:
		if _things[id].has("anim"):
			continue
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
	if str(f["prop"]).begins_with("person:"):
		_add_person(f, root, at)
		return
	var item := Node3D.new()
	_build(item, str(f["prop"]))
	HarborArt.merge_static(item, "Item", false)
	root.add_child(item)
	root.add_child(_ring())
	add_child(root)
	_things[f["id"]] = {"node": root, "at": at, "name": str(f["thing"]), "verb": "Look" if str(f["prop"]) == "look" else "Pick up"}


## A visitor for the day: stands there and can be talked to.
func _add_person(f: Dictionary, root: Node3D, at: Vector2) -> void:
	var model_id := str(f["prop"]).trim_prefix("person:")
	var body := Walker.body_scale(at.x, at.y) * (0.78 if model_id == "visitor_broken_rod" else 1.0)
	var model := HarborArt.model("mini-characters", model_id, body)
	HarborArt.set_cast_shadow(model, false)
	root.rotation.y = 0.8
	root.add_child(model)
	root.add_child(HarborArt.blob_shadow(0.3 * body, 0.45))
	add_child(root)
	var anim := CharacterAnimator.attach(model, 412)
	anim.set_state("Idle")
	_things[f["id"]] = {"node": root, "at": at, "name": str(f["thing"]), "verb": "Talk", "height": 1.1 * body, "anim": anim}


func set_paused(on: bool) -> void:
	for id: String in _things:
		if _things[id].has("anim"):
			(_things[id]["anim"] as CharacterAnimator).set_frozen(on)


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
		"wood":
			for k in 4:
				var y := 0.09 + 0.11 * float(k / 3) + 0.02 * float(k % 2)
				root.add_child(HarborArt.box("Part", Vector3(0.5 - 0.05 * float(k), 0.09, 0.09), Vector3(0.02 * float(k), y, (float(k % 3) - 1.0) * 0.11), HarborArt.mat([Color(0.70, 0.62, 0.52), Color(0.58, 0.49, 0.40)][k % 2] as Color, 0.95)))
			box.call(Vector3(0.05, 0.24, 0.36), Vector3(0.0, 0.14, 0.0), HarborArt.ROPE)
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
		"shell":
			for i in 5:
				var a := (float(i) - 2.0) * 0.32
				box.call(Vector3(0.07, 0.24, 0.05), Vector3(sin(a) * 0.14, 0.05 + cos(a) * 0.12, 0.0), Color(0.95, 0.76, 0.66) if i % 2 == 0 else Color(0.98, 0.90, 0.82))
			box.call(Vector3(0.13, 0.06, 0.07), Vector3(0.0, 0.04, 0.0), Color(0.88, 0.62, 0.52))
		"herbs":
			for i in 5:
				var a := (float(i) - 2.0) * 0.35
				rod.call(0.018, 0.26, Vector3(sin(a) * 0.1, 0.15, 0.03 * float(i % 2)), Color(0.36, 0.52, 0.30))
				box.call(Vector3(0.08, 0.08, 0.06), Vector3(sin(a) * 0.17, 0.27 + 0.03 * float(i % 2), 0.0), Color(0.48, 0.65, 0.36))
			rod.call(0.05, 0.05, Vector3(0.0, 0.10, 0.0), Color(0.76, 0.60, 0.42))
		"coin":
			rod.call(0.12, 0.035, Vector3(0.0, 0.16, 0.0), BRASS)
			rod.call(0.08, 0.045, Vector3(0.0, 0.16, 0.0), Color(0.93, 0.78, 0.42))
		"feather":
			box.call(Vector3(0.02, 0.36, 0.02), Vector3(0.0, 0.18, 0.0), PAPER)
			box.call(Vector3(0.10, 0.22, 0.015), Vector3(0.0, 0.23, 0.0), Color(0.90, 0.92, 0.93))
			box.call(Vector3(0.07, 0.06, 0.018), Vector3(0.0, 0.35, 0.0), Color(0.35, 0.39, 0.44))
		"float":
			rod.call(0.13, 0.12, Vector3(0.0, 0.14, 0.0), Color(0.80, 0.26, 0.18))
			rod.call(0.09, 0.20, Vector3(0.0, 0.14, 0.0), PAPER)
			rod.call(0.03, 0.30, Vector3(0.0, 0.15, 0.0), Color(0.36, 0.25, 0.18))
		"hat":
			rod.call(0.17, 0.10, Vector3(0.0, 0.14, 0.0), PAPER)
			rod.call(0.14, 0.05, Vector3(0.0, 0.08, 0.0), Color(0.16, 0.22, 0.32))
			box.call(Vector3(0.20, 0.03, 0.12), Vector3(0.0, 0.06, 0.12), Color(0.12, 0.15, 0.20))
		"glasses":
			for x: float in [-0.09, 0.09]:
				box.call(Vector3(0.14, 0.12, 0.02), Vector3(x, 0.14, 0.0), Color(0.64, 0.23, 0.20))
				box.call(Vector3(0.10, 0.08, 0.03), Vector3(x, 0.14, 0.0), Color(0.80, 0.90, 0.93))
			box.call(Vector3(0.06, 0.02, 0.02), Vector3(0.0, 0.15, 0.0), Color(0.64, 0.23, 0.20))
		"scarf":
			box.call(Vector3(0.36, 0.08, 0.16), Vector3(0.0, 0.05, 0.0), Color(0.78, 0.24, 0.19))
			box.call(Vector3(0.10, 0.22, 0.05), Vector3(0.12, 0.14, 0.05), Color(0.86, 0.33, 0.25))
			box.call(Vector3(0.10, 0.03, 0.055), Vector3(0.12, 0.20, 0.05), PAPER)
		"look":
			box.call(Vector3(0.30, 0.34, 0.04), Vector3(0.0, 0.18, 0.0), Color(0.93, 0.90, 0.83))
			box.call(Vector3(0.24, 0.28, 0.05), Vector3(0.0, 0.18, 0.0), Color(0.16, 0.21, 0.27))
			box.call(Vector3(0.02, 0.28, 0.06), Vector3(0.0, 0.18, 0.0), Color(0.93, 0.90, 0.83))
		_:
			push_error("WalkFinds: unknown prop '%s'" % prop)

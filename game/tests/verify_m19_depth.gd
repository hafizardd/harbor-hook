extends SceneTree
## M19 map depth (PLAN §0d, PR 6): distant islands around each harbor, a backdrop
## for every fishing ground, the sea's ground colors and Skarra's hills.
## Run: godot --headless --path game -s res://tests/verify_m19_depth.gd

const IslandSetScript := preload("res://scripts/island_set.gd")
const HARBORS: Array[String] = ["skarra", "saltbridge", "kestrel_rock"]
const GROUND_TRIANGLES := 16000
const RING_TRIANGLES := 28000 # all four quarters; at most three are drawn (measured: +0.1 ms GPU at 1080p, RTX 3050)

var _checks: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_rings()
	_test_grounds()
	_test_hills()
	await _test_scene()
	if _failures.is_empty():
		print("M19_DEPTH_OK: all %d checks passed" % _checks)
	else:
		for f in _failures:
			printerr("FAIL: ", f)
		print("M19_DEPTH_FAILED: %d of %d" % [_failures.size(), _checks])
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _drawables(node: Node) -> int:
	return node.find_children("*", "GeometryInstance3D", true, false).size()


func _triangles(node: Node) -> int:
	var total := 0
	for n in node.find_children("*", "GeometryInstance3D", true, false):
		if n is MeshInstance3D:
			total += (n as MeshInstance3D).mesh.get_faces().size() / 3
		elif n is MultiMeshInstance3D:
			var mm := (n as MultiMeshInstance3D).multimesh
			total += mm.mesh.get_faces().size() / 3 * mm.instance_count
	return total


func _test_rings() -> void:
	for id in HARBORS:
		var ring := SeaBackdrop.harbor_ring(id)
		var quarters: Array[Node] = []
		if ring != null:
			for c in ring.get_children():
				if str(c.name).begins_with("Quarter"):
					quarters.append(c)
		_assert(ring != null and quarters.size() == 4, "%s has islands in four quarters" % id)
		if ring == null:
			continue
		for q in quarters:
			_assert(_drawables(q) >= 1 and _drawables(q) <= 2, "%s %s is one land mesh and at most one pine batch" % [id, q.name])
		var tris := _triangles(ring)
		_assert(tris <= RING_TRIANGLES, "%s ring stays light (%d triangles)" % [id, tris])
		ring.free()
	_assert(SeaBackdrop.harbor_ring("nowhere") == null, "an unknown harbor has no ring")


func _test_grounds() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/grounds.json"))
	for g: Dictionary in data["grounds"]:
		var id := str(g["id"])
		_assert(SeaBackdrop.GROUNDS.has(id), "%s has its own backdrop" % id)
		var s := SeaBackdrop.fishing_ground(id)
		_assert(s.ground == id and _drawables(s) >= 1 and _drawables(s) <= 6, "%s builds in a few draw calls (%d)" % [id, _drawables(s)])
		var tris := _triangles(s)
		_assert(tris <= GROUND_TRIANGLES, "%s stays light (%d triangles)" % [id, tris])
		s.free()
	var other := SeaBackdrop.fishing_ground("nowhere")
	_assert(other.ground == "outer_shelf", "an unknown ground falls back to open sea")
	other.free()


func _test_hills() -> void:
	# Hills rise behind and beside the town, never inside it.
	var x := -12.0
	while x <= 12.0:
		for z: float in [-6.0, -9.0, -12.0, -16.0, -20.0]:
			_assert(IslandSetScript.hill_height(x, z) < 0.05, "no hill in town at %.0f, %.0f" % [x, z])
		x += 3.0
	var top := 0.0
	x = -24.0
	while x <= 20.0:
		var z := -30.0
		while z <= 6.0:
			top = maxf(top, IslandSetScript.height_at(x, z))
			z += 1.0
		x += 1.0
	_assert(top > 5.0, "Skarra has real hills (highest %.1f)" % top)


func _test_scene() -> void:
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)
	var sea: ShaderMaterial = scene._sea_mat
	var rings := scene.find_children("DistantIslands", "Node3D", true, false)
	_assert(rings.size() >= 1, "the harbor on screen has its islands")
	var ring := rings[0] as SeaBackdrop
	_assert(_shown(ring) >= 1 and _shown(ring) <= 3, "only the far islands are drawn (%d quarters)" % _shown(ring))
	scene.enter_view("fishing", {"mode": "boat"})
	await _frames(6)
	var fishing := scene.get_node("HarborWorld/Fishing3D") as Fishing3D
	var backdrop := fishing.view.get_backdrop()
	_assert(backdrop != null and backdrop.is_inside_tree() and backdrop.ground == str(scene.fishing_config()["ground"]), "the trip shows the ground being fished")
	_assert(_shown(ring) == 0, "harbor islands are hidden while fishing")
	if backdrop != null:
		_assert(is_equal_approx(float(sea.get_shader_parameter("water_depth")), backdrop.water_depth()), "the sea takes the ground's depth")
	for id: String in ["the_deep", "harbor_shallows"]:
		var cfg: Dictionary = scene.fishing_config()
		cfg["ground"] = id
		fishing.begin(cfg)
		await _frames(2)
		_assert(fishing.view.get_backdrop().ground == id, "moving to %s swaps the backdrop" % id)
		_assert(fishing.find_children("GroundBackdrop*", "", true, false).size() <= 1, "%s leaves no old backdrop behind" % id)
	scene.enter_view("diorama", {})
	await _frames(50)
	_assert(is_equal_approx(float(sea.get_shader_parameter("water_depth")), 1.0) and is_zero_approx(float(sea.get_shader_parameter("open_bed"))), "back home the sea is the harbor's own")
	_assert(_shown(ring) >= 1, "the islands are back in the harbor view")
	scene.queue_free()
	await _frames(3)


func _shown(ring: SeaBackdrop) -> int:
	var n := 0
	for q in ring.get_children():
		n += 1 if (q as Node3D).visible else 0
	return n

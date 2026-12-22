extends SceneTree
## Headless M11 performance structure checks (#53): after batching, the built tier-4
## diorama must stay inside the draw-call budget. Asserts the structural counts that
## survive without a renderer: visible mesh instances, surfaces, shadow casters,
## per-room / per-project / per-tier-piece mesh counts, and static cache cleanup.
## Run: godot --headless --path game -s res://tests/verify_m11_perf.gd

const OPEN_PROJECTS: Array[String] = ["pella_cafe", "lighthouse", "slipway", "fish_market_hall", "ice_house", "festival_stage"]
const PROJECT_IDS: Array[String] = ["pella_cafe", "lighthouse", "slipway", "fish_market_hall", "ice_house",
	"net_makers_cottage", "ferry_pier", "aquarium", "festival_stage", "boat_club"]
const ROOM_NAMES: Array[String] = ["OfficeRoom", "ColdStore", "PlotRoom_e", "PlotRoom_f", "PlotRoom_g", "PlotRoom_h"]
const ROOM_LIMIT := 24       # visible MeshInstance3D per cut-away room (models kept for the look)
const ROOM_SURFACE_LIMIT := 26
const PROJECT_LIMIT := 5     # meshes per Closed/Open group (slipway hull model is the outlier)
const PIECE_LIMIT := 6       # meshes per tier set piece (models included)
const WORLD_LIMIT := 300     # visible MeshInstance3D + MultiMeshInstance3D under HarborWorld
const WORLD_SURFACE_LIMIT := 340
const SHADOW_LIMIT := 80     # visible shadow casters (directional shadow pass size)

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	_assert(packed != null, "harbor_spike.tscn loads")
	if packed == null:
		_finish()
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(4)

	var sim: HarborSim = scene.sim
	sim.unlocks.open_all()
	var world := scene.get_node_or_null("HarborWorld") as Node3D
	var harbor_set := world.get_node_or_null("HarborSet") as HarborSet
	var diorama := world.get_node_or_null("HarborDiorama") as HarborDiorama
	_assert(sim != null and world != null and harbor_set != null and diorama != null,
		"scene exposes sim, HarborWorld, HarborSet and HarborDiorama")

	# --- Seed the same built tier-4 state the perf capture measures ---
	sim.debug_set_tier(4)
	sim.company.money = 20000.0
	sim.company.reputation = 3.5
	sim.unlock_smoker()
	sim.upgrade_cold_store()
	sim.upgrade_net_loft()
	_assert(bool(sim.build_on_plot("e", "crew_mess").get("ok", false)), "crew mess builds on plot E")
	_assert(bool(sim.build_on_plot("f", "bait_station").get("ok", false)), "bait station builds on plot F")
	_assert(bool(sim.build_on_plot("g", "aquarium").get("ok", false)), "aquarium builds on plot G")
	_assert(bool(sim.build_on_plot("h", "cannery").get("ok", false)), "cannery builds on plot H")
	for pid in OPEN_PROJECTS:
		sim.town.set_project_open(pid, true)
	sim.company.money = 18000.0
	for member in sim.get_available_staff().slice(0, 2):
		sim.hire_staff(str(member["id"]))
	await _frames(12)

	# --- Whole-diorama geometry budget ---
	var world_geo := _geo(world)
	var world_surfaces := _surfaces(world)
	var world_shadowers := _shadowers(world)
	_assert(world_geo <= WORLD_LIMIT, "visible diorama meshes stay <= %d (got %d)" % [WORLD_LIMIT, world_geo])
	_assert(world_surfaces <= WORLD_SURFACE_LIMIT, "diorama mesh surfaces stay <= %d (got %d)" % [WORLD_SURFACE_LIMIT, world_surfaces])
	_assert(world_shadowers <= SHADOW_LIMIT, "diorama shadow casters stay <= %d (got %d)" % [SHADOW_LIMIT, world_shadowers])
	_assert(world_shadowers > 0, "main massing still casts sun shadows (%d casters)" % world_shadowers)

	# --- Cut-away rooms stay lean (batching still in place) ---
	for room_name in ROOM_NAMES:
		var room := world.find_child(room_name, true, false)
		_assert(room != null, "%s exists" % room_name)
		if room == null:
			continue
		var geo := _geo(room)
		var surfaces := _surfaces(room)
		_assert(geo >= 8, "%s keeps its visible geometry (got %d)" % [room_name, geo])
		_assert(geo <= ROOM_LIMIT, "%s visible meshes stay <= %d (got %d)" % [room_name, ROOM_LIMIT, geo])
		_assert(surfaces <= ROOM_SURFACE_LIMIT, "%s surfaces stay <= %d (got %d)" % [room_name, ROOM_SURFACE_LIMIT, surfaces])

	# --- Restoration projects: one merged mesh per Closed/Open state (+ windows/models) ---
	var town := harbor_set.get_town_set()
	_assert(town != null, "HarborSet exposes TownSet")
	if town != null:
		for pid in PROJECT_IDS:
			var node := town.call("get_project_node", pid) as Node3D
			_assert(node != null, "Project_%s exists" % pid)
			if node == null:
				continue
			var closed := node.get_node_or_null("Closed") as Node3D
			var opened := node.get_node_or_null("Open") as Node3D
			_assert(closed != null and opened != null, "%s keeps Closed and Open groups" % pid)
			if closed == null or opened == null:
				continue
			var c_geo := _count_meshes(closed)
			var o_geo := _count_meshes(opened)
			_assert(c_geo <= PROJECT_LIMIT, "%s Closed meshes stay <= %d (got %d)" % [pid, PROJECT_LIMIT, c_geo])
			_assert(o_geo <= PROJECT_LIMIT, "%s Open meshes stay <= %d (got %d)" % [pid, PROJECT_LIMIT, o_geo])
			_assert(c_geo + o_geo <= PROJECT_LIMIT + 1, "%s batches its states (closed %d + open %d)" % [pid, c_geo, o_geo])

	# --- Tier set pieces: merged static geometry per holder ---
	var tier_root := harbor_set.get_node_or_null("TierPieces")
	_assert(tier_root != null, "TierPieces group exists")
	if tier_root != null:
		var pieces := 0
		for piece in tier_root.get_children():
			if not (piece is Node3D):
				continue
			pieces += 1
			var geo := _count_meshes(piece)
			_assert(geo <= PIECE_LIMIT, "%s meshes stay <= %d (got %d)" % [piece.name, PIECE_LIMIT, geo])
		_assert(pieces == 8, "8 tier set pieces are built (got %d)" % pieces)

	# --- No static batching cache leaks: clearing HarborArt drops everything ---
	scene.queue_free()
	await _frames(3)
	HarborArt.clear_caches()
	_assert(HarborArt._model_cache.is_empty(), "HarborArt model cache clears")
	_assert(HarborArt._mat_cache.is_empty(), "HarborArt material cache clears")
	_assert(HarborArt._blob_tex == null, "HarborArt blob texture clears")

	print("M11_PERF world geo=%d surfaces=%d shadowers=%d" % [world_geo, world_surfaces, world_shadowers])
	_finish()


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


## Visible MeshInstance3D + MultiMeshInstance3D in the subtree (draw-call proxy).
func _geo(node: Node) -> int:
	if node == null or not (node is Node3D) or not (node as Node3D).is_visible_in_tree():
		return 0
	var n := 1 if node is MeshInstance3D or node is MultiMeshInstance3D else 0
	for child in node.get_children():
		n += _geo(child)
	return n


## Visible surface count (a mesh with several materials costs several draw calls).
func _surfaces(node: Node) -> int:
	if node == null or not (node is Node3D) or not (node as Node3D).is_visible_in_tree():
		return 0
	var n := 0
	if node is MultiMeshInstance3D:
		var mm := (node as MultiMeshInstance3D).multimesh
		if mm != null and mm.mesh != null:
			n += mm.mesh.get_surface_count()
	elif node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			n += mi.mesh.get_surface_count()
	for child in node.get_children():
		n += _surfaces(child)
	return n


## Visible shadow-casting geometry nodes (the shadow pass repeats each one).
func _shadowers(node: Node) -> int:
	if node == null or not (node is Node3D) or not (node as Node3D).is_visible_in_tree():
		return 0
	var n := 0
	if node is GeometryInstance3D and (node as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		n += 1
	for child in node.get_children():
		n += _shadowers(child)
	return n


## Mesh nodes in a subtree regardless of the visibility toggles (structure check).
func _count_meshes(node: Node) -> int:
	var n := 1 if node is MeshInstance3D or node is MultiMeshInstance3D else 0
	for child in node.get_children():
		n += _count_meshes(child)
	return n


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M11 PERF ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M11_PERF_OK: all %d checks passed" % _checks)
		quit(0)
	else:
		printerr("M11_PERF_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		for f in _failures:
			printerr(" - " + f)
		quit(1)

extends SceneTree
## Headless M20 world checks (#171 #172 #173):
## - #171: varied terrain colours, paths/stairs seated on ground, flora clear of plots/paths/buildings, low-effects flora cutback.
## - #172: CutawayRoom trim/glow/signs attached to cutaway walls for all 9 kinds; shuttered vs restored town projects; consolidated harbor props.
## - #173: progressive villager & prop scaling with restored projects, pair chatting & cafe/market routes, wind_sway cloth, set_paused() freezes villagers only, <= 20 animated chars, low-effects smoke/gull cutback.
## Run: godot --headless --path game -s res://tests/verify_m20_world.gd

const Ground := preload("res://scripts/skarra_ground.gd")
const IslandSetScript := preload("res://scripts/island_set.gd")
const Flora := preload("res://scripts/skarra_flora.gd")
const ALL_ROOM_KINDS: Array[String] = ["office", "cold", "bait_station", "crew_mess", "training_shed", "sales_counter", "boat_shed", "aquarium", "cannery"]
const FLORA_KINDS: Array[String] = ["GrassTufts", "Wildflowers", "Ferns", "HeatherBushes", "MossyRocks", "ShorePebbles"]

var _checks: int = 0
var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	_assert(packed != null, "harbor_spike.tscn loads")
	if packed == null:
		_finish()
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(4)

	var sim: HarborSim = scene.sim
	var hset := scene.get_node("HarborWorld/HarborSet") as HarborSet
	var island := hset.get_island()
	var town := hset.get_town_set()
	var diorama := scene.get_node("HarborWorld/HarborDiorama") as HarborDiorama

	_test_171_terrain_and_flora(island)
	_test_172_architecture(hset, town)
	await _test_173_living_town(scene, sim, hset, town, diorama)

	scene.queue_free()
	await _frames(3)
	await _test_low_effects_cutback()
	HarborArt.clear_caches()
	WorldBatch.clear_cache()
	_finish()


func _test_171_terrain_and_flora(island: Node3D) -> void:
	# Terrain vertex colours vary across meadow, moss, heather, sand and rock
	var terrain := island.get_node_or_null("IslandTerrain") as MeshInstance3D
	_assert(terrain != null and terrain.mesh != null, "IslandTerrain mesh exists")
	if terrain != null and terrain.mesh != null:
		var arr := terrain.mesh.surface_get_arrays(0)
		var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var unique_buckets: Dictionary = {}
		for c: Color in cols:
			unique_buckets["%d_%d_%d" % [int(c.r * 16.0), int(c.g * 16.0), int(c.b * 16.0)]] = true
		_assert(unique_buckets.size() >= 40, "Terrain vertex colours have rich variation (got %d buckets)" % unique_buckets.size())

	# Stoneworks mesh exists and path vertices match rendered terrain surface
	_assert(island.get_node_or_null("Stoneworks") is MeshInstance3D, "Stoneworks mesh exists")
	var max_path_err := 0.0
	var worst_pt := Vector2.ZERO
	var worst_id := ""
	for path: Dictionary in Ground.PATHS:
		for raw_pt in path["points"]:
			var pt := raw_pt as Vector2
			var h_surf := Ground.surface_at(pt.x, pt.y)
			var h_raw := IslandSetScript.height_at(pt.x, pt.y)
			var err := absf(h_surf - h_raw)
			if err > max_path_err:
				max_path_err = err
				worst_pt = pt
				worst_id = str(path["id"])
	_assert(max_path_err <= 0.35, "Path anchor points sit cleanly on terrain grid (max diff %.3f at %s %s)" % [max_path_err, worst_id, str(worst_pt)])

	# Flora scatter stays clear of plots, buildings, stairs and walkways.
	# Read Flora._placed directly because Godot's headless RenderingServer does not read back MultiMesh transforms.
	var bad_plot := 0
	var bad_plot_samples: Array[String] = []
	var bad_path := 0
	var bad_shore := 0
	var total_inst := 0
	for kind in FLORA_KINDS:
		var mmi := island.get_node_or_null(kind) as MultiMeshInstance3D
		_assert(mmi != null and mmi.multimesh != null, "Flora MultiMesh %s exists" % kind)
		if mmi == null or mmi.multimesh == null:
			continue
		var spots: Array[Transform3D] = Flora._placed[kind]["xf"]
		total_inst += spots.size()
		_assert(spots.size() > 10 and mmi.multimesh.instance_count == spots.size(), "Flora %s has meaningful count (%d)" % [kind, spots.size()])
		for i in range(spots.size()):
			var p := spots[i].origin
			for r: Rect2 in Ground.PLOTS:
				if r.has_point(Vector2(p.x, p.z)):
					bad_plot += 1
					if bad_plot_samples.size() < 5:
						bad_plot_samples.append("%s[%d]=(%.2f,%.2f,%.2f)" % [kind, i, p.x, p.y, p.z])
			if Ground.path_distance(p.x, p.z) < -0.01:
				bad_path += 1
			if kind == "ShorePebbles" and Ground.shore_at(p.x, p.z) > 1.55:
				bad_shore += 1
	_assert(total_inst >= 300, "Flora scatter populates the island (%d instances)" % total_inst)
	_assert(bad_plot == 0, "No flora instance sits inside a plot footprint (bad=%d %s)" % [bad_plot, str(bad_plot_samples)])
	_assert(bad_path == 0, "No flora instance sits on a footpath (bad=%d)" % bad_path)
	_assert(bad_shore == 0, "Shore pebbles stay near the shoreline (bad=%d)" % bad_shore)


func _test_172_architecture(hset: HarborSet, town: Node3D) -> void:
	# Consolidated HarborSet static meshes (lantern glass is merged into LanternPosts via glow_material)
	_assert(hset.get_node_or_null("HarborPropsMesh") is MeshInstance3D, "HarborSet merges quay props into HarborPropsMesh")
	var lposts := hset.get_node_or_null("LanternPosts") as MeshInstance3D
	_assert(lposts != null, "HarborSet merges lantern iron posts")
	var lposts_has_glow := false
	if lposts != null:
		if lposts.material_override is StandardMaterial3D:
			lposts_has_glow = (lposts.material_override as StandardMaterial3D).emission_enabled
		elif lposts.material_override is ShaderMaterial:
			lposts_has_glow = (lposts.material_override as ShaderMaterial).get_shader_parameter("glow_tex") != null
	_assert(lposts_has_glow, "HarborSet merges glowing lantern glass into LanternPosts")

	# Every CutawayRoom kind builds exterior trim & glow inside Wall<Name> so cutaway hides them together
	var test_cam := Camera3D.new()
	root.add_child(test_cam)
	for kind in ALL_ROOM_KINDS:
		var room := CutawayRoom.new()
		room.room_kind = kind
		root.add_child(room)
		for wn in ["North", "South", "East", "West"]:
			var wall := room.get_node_or_null("Wall" + wn) as Node3D
			_assert(wall != null, "%s builds Wall%s" % [kind, wn])
			if wall == null:
				continue
			var trim := wall.get_node_or_null("TrimMesh") as MeshInstance3D
			_assert(trim != null, "%s Wall%s includes exterior TrimMesh" % [kind, wn])
			_assert(trim != null and trim.material_override is StandardMaterial3D and (trim.material_override as StandardMaterial3D).emission_enabled,
				"%s Wall%s merges glowing glass into TrimMesh" % [kind, wn])
			if wn == room.door_wall:
				_assert(wall.find_children("*", "Label3D", true, false).size() >= 1, "%s door wall carries its Label3D sign" % kind)
		# Verify cutaway hides wall + its trim/glass/sign children when camera faces South
		test_cam.global_position = Vector3(0.0, 4.0, 10.0)
		test_cam.look_at(Vector3.ZERO, Vector3.UP)
		room.update_for_camera(test_cam)
		var south_wall := room.get_node("WallSouth") as Node3D
		_assert(not south_wall.visible and not south_wall.get_node("TrimMesh").is_visible_in_tree(),
			"%s hides exterior trim along with cut-away South wall" % kind)
		room.queue_free()
	test_cam.queue_free()

	# Town projects all have merged Closed & Open meshes
	for pid in town.call("get_project_ids"):
		var pnode := town.call("get_project_node", str(pid)) as Node3D
		_assert(pnode != null, "Town project %s exists" % str(pid))
		if pnode == null:
			continue
		_assert(pnode.get_node("Closed").get_node_or_null("ClosedMesh") is MeshInstance3D, "%s Closed builds ClosedMesh" % str(pid))
		_assert(pnode.get_node("Open").get_node_or_null("OpenMesh") is MeshInstance3D, "%s Open builds OpenMesh" % str(pid))


func _test_173_living_town(scene: Node, sim: HarborSim, hset: HarborSet, town: Node3D, diorama: HarborDiorama) -> void:
	# Wind-sway cloth bunting & laundry
	var cloth := town.get_node_or_null("TownCloth") as MeshInstance3D
	_assert(cloth != null and cloth.material_override is ShaderMaterial, "TownCloth uses ShaderMaterial")
	if cloth != null and cloth.material_override is ShaderMaterial:
		var sm := cloth.material_override as ShaderMaterial
		_assert(bool(sm.get_shader_parameter("uv_swing")), "TownCloth enables uv_swing on wind_sway shader")
		hset.set_weather_wind(Vector2(1.8, 0.4), 0.14)
		_assert(float(sm.get_shader_parameter("wind_strength")) > 1.5, "HarborSet.set_weather_wind drives town cloth wind")

	# Progressive activity scaling: 0 projects open -> sleepy town
	hset.apply_town_state([])
	var v_zero := int(town.call("get_visible_villager_count"))
	_assert(v_zero == 3, "0 open projects keeps sleepy base of 3 villagers (got %d)" % v_zero)
	_assert(not (town.get_node("TownLifeOpen1") as Node3D).visible, "TownLifeOpen1 hidden at 0 open projects")
	_assert(not (town.get_node("TownLifeOpen2") as Node3D).visible, "TownLifeOpen2 hidden at 0 open projects")
	_assert(not (town.get_node("TownFestBunting") as Node3D).visible, "TownFestBunting hidden at 0 open projects")

	# Opening Pella's Café + Fish Market Hall wakes villagers & market layer
	hset.set_project_open("pella_cafe", true)
	hset.set_project_open("fish_market_hall", true)
	var v_two := int(town.call("get_visible_villager_count"))
	_assert(v_two > v_zero, "Opening cafe & market adds visiting villagers (%d -> %d)" % [v_zero, v_two])
	_assert((town.get_node("TownLifeOpen1") as Node3D).visible, "TownLifeOpen1 appears at 2 open projects")

	# All projects open at tier 4 with hired crew -> full bustling town, still <= 20 animated characters
	sim.unlocks.open_all()
	sim.debug_set_tier(4)
	sim.company.money = 25000.0
	sim.company.reputation = 4.0
	for member in sim.get_available_staff().slice(0, 3):
		sim.hire_staff(str(member["id"]))
	var all_ids: Array = town.call("get_project_ids")
	hset.apply_town_state(all_ids)
	await _frames(4)
	var v_all := int(town.call("get_visible_villager_count"))
	_assert(v_all == 9, "All open projects wake all 9 villagers (got %d)" % v_all)
	_assert((town.get_node("TownLifeOpen2") as Node3D).visible, "TownLifeOpen2 appears at >= 5 open projects")
	_assert((town.get_node("TownFestBunting") as Node3D).visible, "TownFestBunting appears when festival opens")
	var total_chars := 1 + diorama.get_staff_actor_count() + v_all
	_assert(total_chars <= 20, "Total animated characters stays <= 20 (got %d)" % total_chars)

	# set_paused(true) freezes villagers while smoke & gulls keep animating
	scene.pause_freezes_world = true
	hset.set_paused(true)
	_assert(bool(town.call("is_paused")), "TownSet reports paused state")
	var v0 := town.get_node("Villager_0") as Node3D
	var gull0 := town.get_node_or_null("TownGull_0") as Node3D
	var p_before := v0.position
	var g_before := gull0.position if gull0 != null else Vector3.ZERO
	await _frames(10)
	_assert(v0.position.is_equal_approx(p_before), "Paused villagers hold still")
	if gull0 != null:
		_assert(not gull0.position.is_equal_approx(g_before), "Town gulls keep gliding while villagers are paused")

	# Unpaused villagers walk along footpaths/stairs matched to walk_height
	hset.set_paused(false)
	await _frames(10)
	_assert(not v0.position.is_equal_approx(p_before), "Unpaused villagers resume walking")
	var expected_y := Ground.walk_height(v0.position.x, v0.position.z)
	_assert(absf(v0.position.y - expected_y) < 0.08, "Villager feet follow Ground.walk_height (diff %.3f)" % absf(v0.position.y - expected_y))


func _test_low_effects_cutback() -> void:
	var settings := root.get_node_or_null("Settings")
	if settings == null or not settings.has_method("set_low_effects"):
		return
	var was_low := bool(settings.call("is_low_effects"))
	settings.call("set_low_effects", true, false)
	var holder := Node3D.new()
	root.add_child(holder)
	Flora.build(holder, true)
	var grass := holder.get_node_or_null("GrassTufts") as MultiMeshInstance3D
	_assert(grass != null and grass.multimesh.visible_instance_count < grass.multimesh.instance_count,
		"Low effects trims flora visible_instance_count")
	var town_script := load("res://scripts/town_set.gd") as GDScript
	var t_low := town_script.new() as Node3D
	holder.add_child(t_low)
	t_low.call("build", null)
	_assert(t_low.get_node_or_null("ChimneySmoke") == null, "Low effects skips ChimneySmoke")
	_assert(t_low.get_node_or_null("TownGull_0") == null, "Low effects skips extra town gulls")
	holder.queue_free()
	await _frames(2)
	settings.call("set_low_effects", was_low, false)


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M20 WORLD ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M20_WORLD_OK: all %d checks passed" % _checks)
		quit(0)
	else:
		printerr("M20_WORLD_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		for f in _failures:
			printerr(" - " + f)
		quit(1)

extends SceneTree
## Headless M11 world/art checks (#45 #49 #50 #47):
## shore mask texture + water shader bind, Skarra Isle terrain/pads/lighthouse,
## Lyngvik town houses + 10 restoration projects + night window glow, tier set pieces.
## Run with: godot --headless --path game -s res://tests/verify_m11_art.gd

const IslandSetScript := preload("res://scripts/island_set.gd")
const MASK_PATH := "res://assets/textures/shore_mask.png"
const BOUNDS := Vector4(-48.0, -48.0, 96.0, 96.0)
const PROJECT_IDS: Array[String] = ["pella_cafe", "lighthouse", "slipway", "fish_market_hall", "ice_house",
	"net_makers_cottage", "ferry_pier", "aquarium", "festival_stage", "boat_club"]
const TIER_PIECE_NAMES: Array[String] = ["TierPiece_quay_wall", "TierPiece_berth_2", "TierPiece_crane",
	"TierPiece_breakwater", "TierPiece_berth_3", "TierPiece_ferry_pier", "TierPiece_berth_4", "TierPiece_big_crane"]

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _mask_r(img: Image, wx: float, wz: float) -> float:
	var u := (wx - BOUNDS.x) / BOUNDS.z
	var v := (wz - BOUNDS.y) / BOUNDS.w
	var px := clampi(int(floor(u * float(img.get_width()))), 0, img.get_width() - 1)
	var py := clampi(int(floor(v * float(img.get_height()))), 0, img.get_height() - 1)
	return img.get_pixel(px, py).r


func _run_checks() -> void:
	# 1. Shore mask texture (#49)
	_assert(FileAccess.file_exists(MASK_PATH), "shore_mask.png exists")
	var img: Image = null
	if FileAccess.file_exists(MASK_PATH):
		img = Image.load_from_file(ProjectSettings.globalize_path(MASK_PATH))
	_assert(img != null and not img.is_empty(), "shore_mask.png loads")
	if img != null and not img.is_empty():
		var w := img.get_width()
		var h := img.get_height()
		_assert(w >= 256 and h >= 256, "shore mask at least 256px (got %dx%d)" % [w, h])
		var border_min := 1.0
		for x in range(w):
			border_min = minf(border_min, img.get_pixel(x, 0).r)
			border_min = minf(border_min, img.get_pixel(x, h - 1).r)
		for y in range(h):
			border_min = minf(border_min, img.get_pixel(0, y).r)
			border_min = minf(border_min, img.get_pixel(w - 1, y).r)
		_assert(border_min > 0.8, "mask border pixels are open water (min R %.3f)" % border_min)
		for spot in [Vector2(0.0, -8.0), Vector2(0.0, -14.0), Vector2(-15.0, -3.0), Vector2(14.3, -5.6),
				Vector2(-7.8, -6.2), Vector2(7.8, -6.2), Vector2(-10.2, -7.8), Vector2(10.2, -7.8)]:
			var r := _mask_r(img, spot.x, spot.y)
			_assert(r < 0.3, "mask low inside land at (%.1f, %.1f): R=%.3f" % [spot.x, spot.y, r])
		for spot in [Vector2(0.0, 25.0), Vector2(20.0, 20.0), Vector2(-30.0, 20.0), Vector2(40.0, -30.0)]:
			var r := _mask_r(img, spot.x, spot.y)
			_assert(r > 0.7, "mask high in open water at (%.1f, %.1f): R=%.3f" % [spot.x, spot.y, r])
		var mid := _mask_r(img, 0.0, 0.0)
		_assert(mid > 0.15 and mid < 0.85, "mask has a shore-distance gradient near the pier (R=%.3f)" % mid)
		var gradient_steps := 0
		for i in range(80):
			var wz := -4.0 + float(i) * 0.2
			var rr := _mask_r(img, 0.0, wz)
			if rr > 0.05 and rr < 0.95:
				gradient_steps += 1
		_assert(gradient_steps >= 10, "mask rises smoothly offshore (%d gradient samples)" % gradient_steps)
		var land_px := img.get_pixel(int((0.0 - BOUNDS.x) / BOUNDS.z * float(w)), int((-8.0 - BOUNDS.y) / BOUNDS.w * float(h)))
		_assert(land_px.a > 0.99, "mask alpha is opaque")
		print("M11_ART mask=%dx%d border_min=%.3f mid=%.3f" % [w, h, border_min, mid])

	# 2. Water shader exposes shore mask params (#49)
	var shader := load("res://shaders/harbor_water.gdshader") as Shader
	_assert(shader != null, "harbor_water.gdshader loads")
	if shader != null:
		_assert(shader.code.contains("shore_mask"), "water shader has shore_mask uniform")
		_assert(shader.code.contains("use_shore_mask"), "water shader has use_shore_mask uniform")
		_assert(shader.code.contains("shore_bounds"), "water shader has shore_bounds uniform")

	# 3. Scene: IslandSet / TownSet / Lighthouse (#45 #50)
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	_assert(packed != null, "harbor_spike.tscn loads")
	if packed == null:
		_finish()
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	var sea := scene.get_node_or_null("HarborWorld/SeaSurface") as MeshInstance3D
	_assert(sea != null, "SeaSurface exists")
	if sea != null:
		var sea_mat := sea.material_override as ShaderMaterial
		_assert(sea_mat != null, "SeaSurface has a ShaderMaterial")
		if sea_mat != null:
			_assert(sea_mat.get_shader_parameter("shore_mask") != null, "TimeOfDay.setup binds shore_mask texture")
			var use_mask := float(sea_mat.get_shader_parameter("use_shore_mask"))
			_assert(use_mask > 0.5, "TimeOfDay.setup enables use_shore_mask (%.2f)" % use_mask)
			var sb: Variant = sea_mat.get_shader_parameter("shore_bounds")
			_assert(sb is Vector4 and (sb as Vector4).is_equal_approx(BOUNDS), "shore_bounds matches bake tool bounds")

	var harbor_set := scene.get_node_or_null("HarborWorld/HarborSet") as HarborSet
	_assert(harbor_set != null, "HarborSet exists")
	if harbor_set == null:
		scene.queue_free()
		_finish()
		return

	var island := harbor_set.get_node_or_null("IslandSet") as Node3D
	var town := harbor_set.get_node_or_null("TownSet") as Node3D
	var lighthouse := harbor_set.get_node_or_null("Lighthouse") as Node3D
	_assert(island != null and harbor_set.get_island() == island, "IslandSet node exists and is exposed")
	_assert(town != null and harbor_set.get_town_set() == town, "TownSet node exists and is exposed")
	_assert(lighthouse != null, "Lighthouse node exists")
	if island != null:
		_assert(island.get_node_or_null("IslandTerrain") is MeshInstance3D, "IslandSet has an IslandTerrain mesh")
		_assert(island.get_node_or_null("PineCanopies") is MultiMeshInstance3D, "IslandSet pines are MultiMesh")
		_assert(island.has_method("get_ground_height"), "IslandSet exposes get_ground_height")
	if lighthouse != null:
		var lp := lighthouse.position
		_assert(lp.x >= 9.8 and lp.x <= 15.5 and lp.z >= -7.5 and lp.z <= -1.0, "Lighthouse sits on the east headland (%.1f, %.1f)" % [lp.x, lp.z])
		_assert(lp.y >= 1.0 and lp.y <= 1.7, "Lighthouse base sits on the headland height (y=%.2f)" % lp.y)
		_assert(lighthouse.get_node_or_null("LampRoom") != null, "Lighthouse keeps its lamp room")
	# Coast plot pads e-h stay flat/level at y ~1.15 and clear of nature props
	for pid in ["e", "f", "g", "h"]:
		var pads := {"e": Vector2(-7.8, -6.2), "f": Vector2(7.8, -6.2), "g": Vector2(-10.2, -7.8), "h": Vector2(10.2, -7.8)}
		var c: Vector2 = pads[pid]
		for corner in [Vector2(-1.7, -1.5), Vector2(1.7, -1.5), Vector2(-1.7, 1.5), Vector2(1.7, 1.5), Vector2.ZERO]:
			var hval := IslandSetScript.height_at(c.x + corner.x, c.y + corner.y)
			_assert(absf(hval - 1.15) < 0.02, "plot %s pad corner is level at 1.15 (got %.3f)" % [pid, hval])

	# 4. Town houses + restoration projects (#50)
	if town != null:
		var house_count := int(town.call("get_house_count"))
		_assert(house_count >= 8 and house_count <= 12, "TownSet has 8-12 houses (got %d)" % house_count)
		var houses_mmi := town.get_node_or_null("Houses") as MultiMeshInstance3D
		_assert(houses_mmi != null and houses_mmi.multimesh.instance_count == house_count, "House MultiMesh count matches")
		var ids: Array = town.call("get_project_ids")
		_assert(ids.size() == 10, "TownSet exposes 10 restoration projects (got %d)" % ids.size())
		for pid in PROJECT_IDS:
			_assert(ids.has(pid), "Project id %s present" % pid)
			var node := town.call("get_project_node", pid) as Node3D
			_assert(node != null and node.name == "Project_" + pid, "Project node Project_%s exists" % pid)
			if node != null:
				var closed := node.get_node_or_null("Closed") as Node3D
				var open := node.get_node_or_null("Open") as Node3D
				_assert(closed != null and open != null, "%s has Closed and Open groups" % pid)
				if closed != null and open != null:
					_assert(closed.visible and not open.visible, "%s starts closed" % pid)
					_assert(not bool(node.get_meta("open", true)), "%s meta starts closed" % pid)
		# Flip pella_cafe open and closed through HarborSet
		_assert(harbor_set.set_project_open("pella_cafe", true), "set_project_open(pella_cafe, true) returns true")
		var cafe := town.call("get_project_node", "pella_cafe") as Node3D
		_assert(cafe != null and (cafe.get_node("Closed") as Node3D).visible == false and (cafe.get_node("Open") as Node3D).visible, "pella_cafe open flips visuals")
		_assert(bool(cafe.get_meta("open", false)), "pella_cafe meta open")
		_assert(harbor_set.set_project_open("pella_cafe", false), "set_project_open(pella_cafe, false) returns true")
		_assert((cafe.get_node("Closed") as Node3D).visible and not (cafe.get_node("Open") as Node3D).visible, "pella_cafe closes again")
		_assert(not harbor_set.set_project_open("no_such_project", true), "unknown project id returns false")
		harbor_set.apply_town_state(["ice_house", "aquarium"])
		_assert((town.call("get_project_node", "ice_house") as Node3D).get_node("Open").visible, "apply_town_state opens ice_house")
		_assert((town.call("get_project_node", "aquarium") as Node3D).get_node("Open").visible, "apply_town_state opens aquarium")
		_assert(not (town.call("get_project_node", "slipway") as Node3D).get_node("Open").visible, "apply_town_state keeps unlisted projects closed")
		harbor_set.apply_town_state([])
		var any_open := false
		for pid2 in PROJECT_IDS:
			var n2 := town.call("get_project_node", pid2) as Node3D
			if n2 != null and (n2.get_node("Open") as Node3D).visible:
				any_open = true
		_assert(not any_open, "apply_town_state([]) closes all projects")

		# TimeOfDay day vs night drives the registered window glow material
		var tod := scene.get("_time_of_day") as TimeOfDay
		_assert(tod != null, "TimeOfDay exists on the scene")
		var win_mat := town.call("get_window_material") as StandardMaterial3D
		_assert(win_mat != null and win_mat.emission_enabled, "TownSet shares a window glow material")
		if tod != null and win_mat != null:
			tod.running = false
			tod.set_time(0.32)
			var day_e := win_mat.emission_energy_multiplier
			tod.set_time(0.86)
			var night_e := win_mat.emission_energy_multiplier
			_assert(day_e > 0.0, "window glow stays > 0 by day (%.3f)" % day_e)
			_assert(night_e > day_e, "window glow brighter at night (%.3f > %.3f)" % [night_e, day_e])
			print("M11_ART houses=%d projects=%d window_day=%.2f window_night=%.2f" % [house_count, ids.size(), day_e, night_e])
			# Lighthouse project lights the headland lamp/beam
			var beam_mat := harbor_set.get("_lighthouse_beam_mat") as ShaderMaterial
			harbor_set.call("_update_lighthouse", 2.0) # past the fade-in
			var closed_beam := float(beam_mat.get_shader_parameter("strength"))
			harbor_set.set_project_open("lighthouse", true)
			_assert(bool(harbor_set.get("_lighthouse_open")), "lighthouse project opens the headland lighthouse state")
			harbor_set.call("_update_lighthouse", 0.0)
			var open_beam := float(beam_mat.get_shader_parameter("strength"))
			_assert(closed_beam > 0.0 and open_beam > closed_beam, "open lighthouse strengthens the night beam (%.2f > %.2f)" % [open_beam, closed_beam])
			harbor_set.set_project_open("lighthouse", false)
			_assert(not bool(harbor_set.get("_lighthouse_open")), "closing the lighthouse project restores the dim state")
			harbor_set.call("_update_lighthouse", 0.0)
			_assert(is_equal_approx(float(beam_mat.get_shader_parameter("strength")), closed_beam), "closed lighthouse restores the beam strength")

	# 5. Tier set pieces (#47)
	var tier_root := harbor_set.get_node_or_null("TierPieces") as Node3D
	_assert(tier_root != null, "TierPieces group exists")
	if tier_root != null:
		var names: Array[String] = []
		for c in tier_root.get_children():
			if c is Node3D:
				names.append(str(c.name))
		_assert(names.size() == 8, "8 tier set pieces built (got %d)" % names.size())
		for expected in TIER_PIECE_NAMES:
			_assert(names.has(expected), "tier piece %s exists" % expected)
		_assert(_visible_piece_count(tier_root) == 0, "apply_tier(1) hides all tier pieces by default")
		harbor_set.apply_tier(2, false)
		var v2 := _visible_piece_count(tier_root)
		_assert(v2 == 3, "apply_tier(2) shows 3 pieces (got %d)" % v2)
		_assert((tier_root.get_node("TierPiece_crane") as Node3D).visible, "crane visible at tier 2")
		_assert(not (tier_root.get_node("TierPiece_breakwater") as Node3D).visible, "breakwater hidden at tier 2")
		harbor_set.apply_tier(3, false)
		var v3 := _visible_piece_count(tier_root)
		_assert(v3 == 5, "apply_tier(3) shows 5 pieces (got %d)" % v3)
		_assert((tier_root.get_node("TierPiece_breakwater") as Node3D).visible, "breakwater visible at tier 3")
		harbor_set.apply_tier(4, true)
		await process_frame
		var v4 := _visible_piece_count(tier_root)
		_assert(v4 == 8, "apply_tier(4) shows all 8 pieces (got %d)" % v4)
		harbor_set.apply_tier(1, false)
		_assert(_visible_piece_count(tier_root) == 0, "apply_tier(1) hides tier pieces again")
		print("M11_ART tiers visible: t1=0 t2=%d t3=%d t4=%d" % [v2, v3, v4])

	# 6. Fallback: TimeOfDay without the mask file path still works when unbound? (existing look kept)
	scene.queue_free()
	await process_frame
	_finish()


func _visible_piece_count(tier_root: Node3D) -> int:
	var count := 0
	for c in tier_root.get_children():
		if c is Node3D and (c as Node3D).visible:
			count += 1
	return count


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("M11 ART ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M11_ART_OK: all checks passed")
		quit(0)
	else:
		printerr("M11_ART_FAILED: %d failure(s)" % _failures.size())
		for f in _failures:
			printerr(" - " + f)
		quit(1)

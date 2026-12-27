extends SceneTree
## Headless M20 stream E verification (#174 world labels & nameplates, #170 UI
## upgrade cards, 3D fleet hulls & fitted parts, berth AABBs, and exterior
## building upgrade dressing).
## Run: godot --headless --path game -s res://tests/verify_m20_upgrades.gd

const FORBIDDEN_GLYPHS: Array[String] = [
	"★", "☆", "✓", "✔", "✕", "✖", "✗", "✘",
	"○", "●", "◯", "◉", "◎", "◐", "◑",
	"▶", "►", "▸", "⚓", "✦", "✧", "◆", "◇",
	"→", "←", "↑", "↓", "⇒", "➜",
	"|", "•", "—", "·",
]
const HULLS: Array[String] = ["skiff", "cutter", "longliner", "trawler"]

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	root.size = Vector2i(1280, 720)
	_check_boat_model_and_berths()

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
	var diorama := scene.get_node("HarborWorld/HarborDiorama") as HarborDiorama
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	var cam := scene.get_node("DioramaCamera") as DioramaCamera

	await _check_labels_home(sim, diorama, cam)
	await _check_fleet_live_and_branch(sim, scene, diorama, cam)
	await _check_building_dressing(sim, diorama, cam)
	await _check_upgrade_ui(sim, hud)

	scene.queue_free()
	await _frames(3)
	await _check_save_load_no_celebration(packed)

	root.get_node("App").call("clear_caches")
	_assert(BoatModel._mesh_cache.is_empty(), "App.clear_caches clears BoatModel._mesh_cache")
	_finish()


func _check_boat_model_and_berths() -> void:
	var base_tiers := {"engine": 1, "hull": 1, "sonar": 1, "icebox": 1, "winch": 1, "lights": 1}
	var max_tiers := {"engine": 3, "hull": 3, "sonar": 3, "icebox": 3, "winch": 3, "lights": 3}

	# Distinct silhouette extents for each hull class, single draw call per hull.
	var widths: Dictionary = {}
	var lengths: Dictionary = {}
	var max_aabb_xz: Dictionary = {}
	for h in HULLS:
		var bm := BoatModel.create(h, max_tiers)
		var hull_mi := bm.get_node_or_null("Hull") as MeshInstance3D
		var beam_mi := bm.get_node_or_null("LightBeams") as MeshInstance3D
		_assert(hull_mi != null and hull_mi.mesh.get_surface_count() == 1, "%s bakes to 1 hull surface" % h)
		_assert(beam_mi != null and beam_mi.mesh.get_surface_count() == 1, "%s T3 lights bake 1 beam surface" % h)
		var aabb := hull_mi.mesh.get_aabb()
		widths[h] = aabb.size.z
		lengths[h] = aabb.size.x
		max_aabb_xz[h] = Rect2(aabb.position.x, aabb.position.z, aabb.size.x, aabb.size.z)
		bm.free()

		var bm_base := BoatModel.create(h, base_tiers)
		_assert(bm_base.get_node_or_null("LightBeams") == null, "%s T1 has no LightBeams mesh" % h)
		bm_base.free()

	_assert(float(lengths["skiff"]) < float(lengths["cutter"]), "cutter is longer than skiff")
	_assert(float(lengths["cutter"]) < float(lengths["longliner"]), "longliner is longer than cutter")
	_assert(float(lengths["longliner"]) < float(lengths["trawler"]), "trawler is longer than longliner")
	_assert(float(widths["skiff"]) < float(widths["trawler"]), "trawler is wider than skiff")

	# Fishing view compact deck fittings: null at T1, <= 2 merged meshes (matte + emissive strip) at T3.
	_assert(BoatModel.build_fishing_fittings(base_tiers) == null, "fishing fittings null at T1")
	var fit := BoatModel.build_fishing_fittings(max_tiers)
	_assert(fit != null and fit.get_child_count() <= 2, "fishing fittings bake to <= 2 nodes at T3 (got %d)" % (fit.get_child_count() if fit != null else -1))
	if fit != null:
		fit.free()

	# Home harbor berth AABBs: NO overlap between any two boats for worst-case hull pairs,
	# and NO overlap with the main pier, finger pier, berth 4 pontoon, or ferry pier.
	var pier_rect := HarborSet.PIER_RECT
	var finger_rect := HarborSet.FINGER_RECT
	var pontoon_rect := Rect2(7.0 - 0.85, 9.0 - 0.5, 1.7, 1.0)
	var ferry_rect := Rect2(15.2, 0.45, 2.0, 9.2)
	for i in HarborDiorama.BERTH_SPOTS.size():
		for h1 in HULLS:
			var r1 := _placed_rect(HarborDiorama.BERTH_SPOTS[i], max_aabb_xz[h1] as Rect2)
			_assert(not r1.intersects(pier_rect), "home berth %d (%s) clears main pier" % [i, h1])
			_assert(not r1.intersects(finger_rect), "home berth %d (%s) clears finger pier" % [i, h1])
			_assert(not r1.intersects(pontoon_rect), "home berth %d (%s) clears berth 4 pontoon" % [i, h1])
			_assert(not r1.intersects(ferry_rect), "home berth %d (%s) clears ferry pier" % [i, h1])
			for j in range(i + 1, HarborDiorama.BERTH_SPOTS.size()):
				for h2 in HULLS:
					var r2 := _placed_rect(HarborDiorama.BERTH_SPOTS[j], max_aabb_xz[h2] as Rect2)
					_assert(not r1.intersects(r2), "home berth %d (%s) clears berth %d (%s)" % [i, h1, j, h2])

	# Branch harbor berth AABBs: NO overlap between boats, deck, finger pier or ferry.
	var b_deck := BranchSet.DECK_RECT
	var b_finger := BranchSet.FINGER_RECT
	var b_ferry := Rect2(BranchSet.FERRY_DOCK.x - 1.2, BranchSet.FERRY_DOCK.z - 2.4, 2.4, 4.8)
	for i in BranchDiorama.BRANCH_BERTHS.size():
		for h1 in HULLS:
			var r1 := _placed_rect(BranchDiorama.BRANCH_BERTHS[i], max_aabb_xz[h1] as Rect2)
			_assert(not r1.intersects(b_deck), "branch berth %d (%s) clears deck" % [i, h1])
			_assert(not r1.intersects(b_finger), "branch berth %d (%s) clears finger pier" % [i, h1])
			_assert(not r1.intersects(b_ferry), "branch berth %d (%s) clears ferry dock" % [i, h1])
			for j in range(i + 1, BranchDiorama.BRANCH_BERTHS.size()):
				for h2 in HULLS:
					var r2 := _placed_rect(BranchDiorama.BRANCH_BERTHS[j], max_aabb_xz[h2] as Rect2)
					_assert(not r1.intersects(r2), "branch berth %d (%s) clears berth %d (%s)" % [i, h1, j, h2])


func _placed_rect(pos: Vector3, local_r: Rect2) -> Rect2:
	return Rect2(local_r.position + Vector2(pos.x, pos.z), local_r.size)


func _check_labels_home(sim: HarborSim, diorama: HarborDiorama, cam: DioramaCamera) -> void:
	var labels := diorama.get_world_labels()
	_assert(labels != null, "HarborDiorama owns WorldLabels")
	if labels == null:
		return
	sim.company.money = 12000.0
	sim.company.reputation = 3.5
	sim.debug_set_tier(3)
	sim.start_tier_upgrade() # shows WorksSign on ConstructionSite
	sim.hire_staff("mira_solis")
	sim.hire_staff("nadia_voss")
	sim.hire_staff("tomas_reed")
	var b2 := str((sim.fleet.buy_boat("cutter", "Fjord Wren")["boat"] as Dictionary)["id"])
	sim.plan_trip("harbor_shallows", "", "crew")
	sim.plan_trip("outer_shelf", "", "mira_solis", {}, ["tomas_reed"], b2)
	await _frames(3)

	# Hovering BoatHitbox merges live trip status and hides BerthTripChip.
	var chip := diorama.get_node("BerthTripChip") as Label3D
	_assert(chip != null and chip.visible, "BerthTripChip visible when trip active and not hovered")
	var hb_boat := diorama.get_hitbox("BoatHitbox")
	labels.show_hover("BoatHitbox", str(hb_boat.get_meta("hover_text")), Vector3(0.0, 2.2, 0.0), diorama._boat_pivot)
	_assert(not chip.visible, "BerthTripChip hides while BoatHitbox is hovered")
	var ht := labels.hover_text()
	_assert(ht.contains("Harbor Shallows") and ht.contains("Provision"), "Boat hover merges live trip status (got: %s)" % ht)

	# Crew nameplates use strong dark outline and cream text.
	var names := diorama.find_children("Nameplate", "Label3D", true, false)
	_assert(not names.is_empty(), "crew nameplates exist")
	for n in names:
		var l := n as Label3D
		_assert(l.outline_size >= 16, "crew nameplate has strong dark outline")
		_assert(l.modulate.is_equal_approx(WorldLabels.CREAM) or l.modulate.r > 0.95, "crew nameplate uses cream text")

	# At wide zoom with pointer away, crew nameplates stay hidden (no clutter).
	labels.clear_hover()
	cam.zoom_index = 2
	cam.camera.position = cam.camera.position
	await _frames(2)
	labels.arrange()
	var shown_wide := 0
	for n in names:
		if (n as Label3D).is_visible_in_tree():
			shown_wide += 1
	_assert(shown_wide == 0, "crew nameplates stay hidden at wide zoom without hover (got %d)" % shown_wide)

	# Project visible label rects for every hitbox across all 4 rotations and 3 zooms.
	var hitbox_names := diorama.get_hitbox_names()
	for z in 3:
		for r in 4:
			_snap_cam(cam, z, r)
			await _frames(1)
			for hname in hitbox_names:
				var sb := diorama.get_hitbox(hname)
				var shape := (sb.get_child(0) as CollisionShape3D).shape as BoxShape3D
				var follow: Node3D = sb.get_meta("follow_node") as Node3D if sb.has_meta("follow_node") else null
				if follow != null:
					var h := float(sb.get_meta("hover_height")) if sb.has_meta("hover_height") else shape.size.y
					labels.show_hover(hname, str(sb.get_meta("hover_text", hname)), Vector3(0.0, h, 0.0), follow)
				else:
					labels.show_hover(hname, str(sb.get_meta("hover_text", hname)), sb.position + Vector3(0.0, shape.size.y * 0.5, 0.0), null)
				var rects := labels.visible_rects(cam.camera)
				_assert_no_overlap(rects, "home z=%d r=%d hover=%s" % [z, r, hname])
			labels.clear_hover()
			labels.arrange()
			_assert_no_overlap(labels.visible_rects(cam.camera), "home z=%d r=%d idle" % [z, r])

	# Finish construction so later checks start clean.
	for _i in 8:
		sim.tick_day()
	await _frames(2)


func _check_fleet_live_and_branch(sim: HarborSim, scene: Node, diorama: HarborDiorama, cam: DioramaCamera) -> void:
	# Installing parts updates both primary and extra fleet BoatModels.
	var primary_bm := diorama.get_boat_model(SimFleet.DEFAULT_BOAT_ID)
	_assert(primary_bm != null, "primary boat uses BoatModel")
	var sig_before := primary_bm.signature
	for slot in ["sonar", "lights", "icebox", "winch"]:
		_assert(bool(sim.fleet.install_part(slot).get("ok", false)), "install %s T2 succeeds" % slot)
	await _frames(2)
	_assert(primary_bm.signature != sig_before, "primary BoatModel refits on part install")
	_assert(primary_bm.get_node_or_null("LightBeams") != null, "lights T2 adds LightBeams mesh")

	# Extra boat sailing away keeps its fitted parts too.
	var p_parts := primary_bm.signature.substr(primary_bm.signature.find("/"))
	for raw_bid in diorama._extra_boats:
		var e_bm := diorama.get_boat_model(str(raw_bid))
		var e_parts := e_bm.signature.substr(e_bm.signature.find("/")) if e_bm != null else ""
		_assert(e_bm != null and e_parts == p_parts, "extra fleet boat shares fitted parts (%s vs %s)" % [e_parts, p_parts])

	# Branch harbor uses BoatModel & WorldLabels with non-overlapping rects.
	sim.company.money = 20000.0
	_assert(sim.branches.unlock_branch("saltbridge"), "unlock Saltbridge branch")
	scene.call("sail_to", "saltbridge")
	await root.get_node("SceneRouter").transition_finished
	await _frames(3)
	var branch := scene._branch as BranchDiorama
	_assert(branch != null, "BranchDiorama loaded for Saltbridge")
	if branch != null:
		var b_labels := branch.get_world_labels()
		_assert(b_labels != null, "BranchDiorama owns WorldLabels")
		var b_boat_id := str(sim.fleet.boats[0]["id"])
		var b_bm := branch.get_boat_model(b_boat_id)
		_assert(b_bm != null, "branch harbor boat uses BoatModel")
		sim.fleet.install_part("sonar")
		await _frames(2)
		_assert(b_bm.signature.contains("/3/"), "branch BoatModel updates when part upgraded (got %s)" % b_bm.signature)
		for z in 3:
			for r in 4:
				_snap_cam(cam, z, r)
				await _frames(1)
				for hname in branch._hitboxes.keys():
					var sb := branch._hitboxes[hname] as StaticBody3D
					var shape := (sb.get_child(0) as CollisionShape3D).shape as BoxShape3D
					var follow: Node3D = sb.get_meta("follow_node") as Node3D if sb.has_meta("follow_node") else null
					if follow != null:
						var h := float(sb.get_meta("hover_height")) if sb.has_meta("hover_height") else shape.size.y
						b_labels.show_hover(str(hname), str(sb.get_meta("hover_text")), Vector3(0.0, h, 0.0), follow)
					else:
						b_labels.show_hover(str(hname), str(sb.get_meta("hover_text")), sb.position + Vector3(0.0, shape.size.y * 0.5, 0.0), null)
					_assert_no_overlap(b_labels.visible_rects(cam.camera), "branch z=%d r=%d hover=%s" % [z, r, str(hname)])
				b_labels.clear_hover()
	scene.call("sail_to", SimHarbor.HOME)
	await root.get_node("SceneRouter").transition_finished
	await _frames(3)


func _check_building_dressing(sim: HarborSim, diorama: HarborDiorama, cam: DioramaCamera) -> void:
	var dressing := diorama.get_upgrade_dressing()
	_assert(dressing != null, "HarborDiorama owns UpgradeDressing")
	if dressing == null:
		return
	_assert(not dressing.has_active_dressing("cold_store"), "Cold Store dressing hidden at Lv.1")
	_assert(not dressing.has_active_dressing("net_loft"), "Net Loft dressing hidden at Lv.1")

	sim.company.money = 5000.0
	_assert(sim.upgrade_cold_store(), "upgrade Cold Store succeeds")
	_assert(sim.upgrade_net_loft(), "upgrade Net Loft succeeds")
	await _frames(2)
	_assert(dressing.has_active_dressing("cold_store"), "Cold Store dressing shows at Lv.2")
	_assert(dressing.has_active_dressing("net_loft"), "Net Loft dressing shows at Lv.2")
	_assert((diorama.get_node("NetLoftGearBox") as Node3D).visible, "NetLoftGearBox stays visible at Lv.2")

	# Back-to-back pop_in + bounce must never capture a flattened mid-tween base scale.
	var probe_node := Node3D.new()
	diorama.add_child(probe_node)
	HarborArt.pop_in(probe_node)
	HarborArt.bounce(probe_node, 0.08)
	await create_timer(0.55).timeout
	await _frames(2)
	_assert(probe_node.scale.is_equal_approx(Vector3.ONE), "pop_in + bounce restores exact base scale (got %s)" % probe_node.scale)
	diorama.remove_child(probe_node)
	probe_node.queue_free()

	# Wall-mounted Cold Store upgrade props hide with the cut-away wall they hang on.
	var cold := diorama.get_node("ColdStore") as CutawayRoom
	var saw_hidden := false
	for r in 4:
		_snap_cam(cam, 1, r)
		diorama.update_cutaways(cam.camera, false)
		await _frames(1)
		var hidden := cold.get_hidden_walls()
		for wname: String in ["North", "South", "East", "West"]:
			var grp := dressing.get_wall_group("cold_store", wname)
			_assert(grp != null, "Cold Store wall group %s exists" % wname)
			if grp != null:
				_assert(grp.visible == (not hidden.has(wname)), "Cold Store %s dressing matches wall visibility (rot %d)" % [wname, r])
				if hidden.has(wname):
					saw_hidden = true
	_assert(saw_hidden, "at least one Cold Store wall hid during rotation sweep")


func _check_upgrade_ui(sim: HarborSim, hud: HarborHUD) -> void:
	sim.company.money = 8000.0
	hud.get_cutscene_player().skip() # no panel opens under a story scene
	hud.get_dialogue_box().finish()
	for panel_id: String in ["netloft", "boatshed", "build"]:
		hud.open_panel(panel_id)
		await _frames(3)
		var panel := hud.get_panel(panel_id)
		_assert(panel != null, "panel %s opens" % panel_id)
		if panel == null:
			continue
		if panel_id == "build":
			(panel as BuildPanel).select_plot("c")
			await _frames(2)
		var rect := panel.get_global_rect()
		_assert(panel.get_combined_minimum_size().x <= HudPanel.WIDTH, "%s min width fits the panel (got %.1f)" % [panel_id, panel.get_combined_minimum_size().x])
		_assert(rect.size.x <= HarborHUD.DRAWER_WIDTH + 1.0, "%s fits drawer width (got %.1f)" % [panel_id, rect.size.x])
		if panel_id == "boatshed":
			_assert(panel.find_child("BoatBlueprint", true, false) is BoatBlueprintView, "boatshed shows real BoatBlueprintView")
			_assert(panel.find_child("PartsList", true, false) != null, "boatshed shows PartsList")
			_assert(panel.find_child("TierPips", true, false) != null, "boatshed shows tier pips")
			_assert(panel.find_child("PartDetailStats", true, false) != null, "boatshed shows Before-to-After stats")
		elif panel_id == "build":
			_assert(panel.find_child("SelectedBuildingName", true, false) != null, "build shows selected building name")
			_assert(panel.find_child("TierPips", true, false) != null, "build shows level pips")
			_assert(panel.find_child("UpgradeStatDelta", true, false) != null or panel.find_child("UpgradeDoneNote", true, false) != null, "build shows upgrade stat status")
			_assert(panel.find_child("OpenBuildingShortcut", true, false) != null, "build shows Open building shortcut")
		else:
			var cards := _find_upgrade_cards(panel)
			_assert(not cards.is_empty(), "%s uses UpgradeCard" % panel_id)
			var has_badge := false
			var has_pips := false
			var has_bars := false
			for c in cards:
				if c.find_child("TierBadge_*", true, false) != null:
					has_badge = true
				if c.find_child("TierPips", true, false) != null:
					has_pips = true
				if c.find_child("StatBars", true, false) != null:
					has_bars = true
			_assert(has_badge, "%s UpgradeCard shows tier badge" % panel_id)
			_assert(has_pips, "%s UpgradeCard shows tier pips" % panel_id)
			_assert(has_bars, "%s UpgradeCard shows Before->After stat bars" % panel_id)
		_check_no_forbidden(panel, panel_id)
		hud.close_panel()
		await _frames(2)


func _check_save_load_no_celebration(packed: PackedScene) -> void:
	var old_dir := SaveGame.save_dir
	var tmp_dir := "user://tmp_m20_upgrades_save"
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	SaveGame.save_dir = tmp_dir
	var prep := HarborSim.new(2026)
	prep.layout.cold_store_level = 2
	prep.layout.net_loft_level = 2
	prep.layout.plot_levels["b"] = 2
	prep.layout.plot_levels["c"] = 2
	var save_path := tmp_dir.path_join("slot_test.json")
	SaveGame.write_file(save_path, prep.to_dict())

	var router := root.get_node("SceneRouter")
	router.set("_pending_params", {"load_save": true, "load_path": save_path})
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(3)
	var diorama := scene.get_node("HarborWorld/HarborDiorama") as HarborDiorama
	var dressing := diorama.get_upgrade_dressing()
	_assert(dressing.has_active_dressing("cold_store"), "loaded Lv.2 Cold Store shows dressing immediately")
	_assert(dressing.has_active_dressing("net_loft"), "loaded Lv.2 Net Loft shows dressing immediately")
	_assert(dressing.find_child("UpgradeBurst", true, false) == null, "loading a Lv.2 save plays no celebration burst")
	scene.queue_free()
	await _frames(3)
	DirAccess.remove_absolute(save_path)
	DirAccess.remove_absolute(tmp_dir)
	SaveGame.save_dir = old_dir


func _snap_cam(cam: DioramaCamera, z: int, r: int) -> void:
	cam.zoom_index = z
	cam.yaw_step = r
	cam._target_view_height = cam.zoom_steps[z]
	cam._current_view_height = cam._target_view_height
	cam._target_yaw_deg = cam.base_yaw_degrees + float(r) * 90.0
	cam._current_yaw_deg = cam._target_yaw_deg
	cam._target_pitch_deg = float(cam.call("_pitch_for_zoom", z))
	cam._current_pitch_deg = cam._target_pitch_deg
	cam.call("_apply_diorama_transform")


func _find_upgrade_cards(node: Node) -> Array[UpgradeCard]:
	var out: Array[UpgradeCard] = []
	if node is UpgradeCard:
		out.append(node as UpgradeCard)
	for child in node.get_children():
		out.append_array(_find_upgrade_cards(child))
	return out


func _check_no_forbidden(node: Node, label: String) -> void:
	var text := _text_of(node)
	for g in FORBIDDEN_GLYPHS:
		_assert(not text.contains(g), "%s contains forbidden glyph %s" % [label, g])


func _text_of(node: Node) -> String:
	var out := ""
	if node is Label:
		out += (node as Label).text + " "
	elif node is Button:
		out += (node as Button).text + " "
	for child in node.get_children():
		out += _text_of(child)
	return out


func _assert_no_overlap(rects: Dictionary, context: String) -> void:
	var keys := rects.keys()
	for i in keys.size():
		var r1: Rect2 = rects[keys[i]] as Rect2
		for j in range(i + 1, keys.size()):
			var r2: Rect2 = rects[keys[j]] as Rect2
			_assert(not r1.intersects(r2), "labels overlap (%s): %s vs %s (%s vs %s)" % [context, (keys[i] as Node).name, (keys[j] as Node).name, r1, r2])


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M20_UPGRADES ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M20_UPGRADES_OK: %d checks passed" % _checks)
		root.get_node("App").call("quit", 0)
	else:
		printerr("M20_UPGRADES_FAILED: %d/%d failure(s)" % [_failures.size(), _checks])
		root.get_node("App").call("quit", 1)

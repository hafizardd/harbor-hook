extends SceneTree
## Headless M16 scene and HUD checks: switching harbors through SceneRouter
## (#91), both branch dioramas (#92 #93) and their budget, the Harbors &
## Freight panel (#94 #95), the sea chart ports, and the way back to Skarra.
## Run: godot --headless --path game -s res://tests/verify_m16_world.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0
var _scene: Node
var _sim: HarborSim
var _hud: HarborHUD
var _cam: DioramaCamera
var _router: Node


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	root.size = Vector2i(1280, 720)
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(3)
	_sim = _scene.sim
	_sim.unlocks.open_all()
	_hud = _scene.get_node("HUD/HarborHUD") as HarborHUD
	_cam = _scene.get_node("DioramaCamera") as DioramaCamera
	_router = root.get_node("SceneRouter")
	_sim.company.money = 20000.0
	_sim.company.reputation = 4.0
	_sim.company.know_how = 60

	_check_closed()
	for hid: String in ["saltbridge", "kestrel_rock"]:
		await _check_branch(hid)
	await _check_panel()
	await _check_chart()
	await _check_way_home()
	await _check_fishing()
	_check_load_goes_home()
	_scene.queue_free()
	await _frames(3)
	_finish()


func _check_closed() -> void:
	var chip := _hud.find_child("HarborChip", true, false) as Button
	_assert(chip != null and not chip.visible, "no harbor chip while Skarra is the only harbor")
	_hud.open_panel("branch")
	var charter := _find("Charter_kestrel_rock") as Button
	_assert(charter != null and charter.disabled and charter.tooltip_text != "", "a locked charter says why")
	_hud.close_panel()
	_assert(not _scene.sail_to("saltbridge"), "no sailing to a closed branch")


func _check_branch(hid: String) -> void:
	_sim.branches.unlock_branch(hid)
	var h := _sim.get_harbor(hid)
	_assert(not h.visited, "%s: not visited yet" % hid)
	_hud.sail_requested.emit(hid)
	await _router.transition_finished
	await _frames(2)
	var branch: BranchDiorama = _scene.get_branch_diorama()
	_assert(branch != null and branch.harbor_id == hid and branch.visible, "%s is on screen" % hid)
	if branch == null:
		return
	for path: String in ["HarborSet", "HarborDiorama", "OfficeRoom", "HarborBoat"]:
		var n := _scene.get_node("HarborWorld/" + path) as Node3D
		_assert(not n.visible and not n.can_process(), "%s: %s sleeps" % [hid, path])
	_assert(h.visited and _hud.get_dialogue_box().is_active(), "%s: Juno shows you around once" % hid)
	_hud.get_dialogue_box().finish()
	_assert((_hud.find_child("HarborChip", true, false) as Button).text == h.name, "%s: the HUD names the harbor" % hid)
	_assert(_cam.pan_bounds == branch.scenery.pan_bounds, "%s: camera bounds follow" % hid)
	_assert(_cam.jump_to_bookmark("town") and _cam.get_pan_target().distance_to(Vector3(branch.scenery.landmark.x, 0, branch.scenery.landmark.y)) < 0.05, "%s: key 2 shows its landmark" % hid)

	# Live objects follow the branch, never Skarra.
	_sim.home.inventory.cold_store.append(_crate("sardine", "A"))
	for g: String in ["A", "B", "C"]:
		h.inventory.cold_store.append(_crate("haddock", g))
	branch.sync_all()
	_assert(branch.get_crate_count() == 3 and branch.get_boat_count() == 1, "%s: 3 crates and 1 boat on show" % hid)
	_hire(h, hid + "_boss", "clerk", 5)
	_hire(h, hid + "_hand", "deckhand", 2)
	_sim.branches.appoint_manager(hid, hid + "_boss")
	branch.sync_all()
	_assert(branch.get_staff_count() == 2 and branch.find_child("Manager_*", true, false) != null, "%s: crew and manager stand on the quay" % hid)
	_assert(bool(_sim.layout.build_on_plot("c", "smoker")["ok"]) and branch.find_child("Smokehouse", true, false) != null, "%s: the smokehouse appears on plot C" % hid)
	var nodes := 0
	for vi in branch.find_children("*", "GeometryInstance3D", true, false):
		if (vi as GeometryInstance3D).is_visible_in_tree():
			nodes += 1
	_assert(nodes <= 220, "%s: %d visible draw nodes leave room under 400 draws" % [hid, nodes])
	for panel: String in ["trip", "market", "stock", "staff", "build", "boatshed", "netloft", "town", "journal", "branch"]:
		_hud.open_panel(panel)
		await process_frame
		_assert(_hud.get_active_panel() != "", "%s: panel %s opens" % [hid, panel])
		_hud.close_panel()
	_sim.tick_day()
	await _frames(2)


func _check_panel() -> void:
	# On Kestrel Rock with a manager.
	_hud.open_panel("branch")
	await process_frame
	var h := _sim.view_harbor()
	(_find("Preset_smoke") as Button).pressed.emit()
	_assert(str(h.rules["grades"]["C"]["action"]) == "smoke" and str(h.rules["grades"]["A"]["action"]) == "sell", "the preset sets every grade")
	var act := _find("RuleAction_A") as OptionButton
	act.item_selected.emit(2)
	_assert(str(h.rules["grades"]["A"]["action"]) == "ship", "a rule row changes one grade")
	(_find("CashFloorMore") as Button).pressed.emit()
	_assert(is_equal_approx(float(h.rules["cash_floor"]), 300.0), "the till floor steps by $100")
	(_find("DismissManager") as Button).pressed.emit()
	_assert(_sim.branches.get_manager(h).is_empty(), "the manager can be relieved")
	(_find("AppointManager_kestrel_rock_boss") as Button).pressed.emit()
	_assert(not _sim.branches.get_manager(h).is_empty(), "and appointed again")

	h.inventory.cold_store.clear()
	h.inventory.cold_store.append_array([_crate("haddock", "A"), _crate("haddock", "B")] as Array[Dictionary])
	var panel := _hud.get_panel("branch") as BranchPanel
	panel.set_tab("freight")
	(_find("PickGrade_A") as Button).pressed.emit()
	var forecast := _find("ArrivalForecast") as Label
	_assert(forecast != null and forecast.text.contains("1 A"), "the arrival grade is forecast (%s)" % (forecast.text if forecast != null else ""))
	(_find("SendFreight") as Button).pressed.emit()
	_assert(_sim.freight.shipments.size() == 1 and h.inventory.cold_store.size() == 1, "Send loads the ferry")
	_assert(_find("Shipment_*") != null, "the shipment is listed")
	for _i in SimBranches.REPORT_DAYS:
		_sim.tick_day()
	panel.set_tab("reports")
	_assert(_find("NetChart_kestrel_rock") != null and _find("Report_*") != null, "the weekly report is on file")
	_hud.close_panel()


func _check_chart() -> void:
	_hud.open_sea_chart()
	await process_frame
	var chart: SeaChartPanel = _hud.find_child("SeaChartOverlay", true, false) as SeaChartPanel
	for hid: String in ["skarra", "saltbridge", "kestrel_rock"]:
		chart.select_port(hid)
		var sail := chart.find_child("ChartSailButton", true, false) as Button
		_assert(sail != null and sail.disabled == (hid == _sim.view_harbor().id), "chart: the %s port card can sail there" % hid)
	for g in _sim.fleet.grounds:
		_assert(SeaChartPanel.GROUND_UV.has(str(g["id"])), "chart: %s has a place" % str(g["id"]))
	_hud.close_sea_chart()


func _check_way_home() -> void:
	_sim.home.inventory.cold_store.clear()
	_hud.sail_to_next_harbor()
	await _router.transition_finished
	await _frames(2)
	var diorama := _scene.get_node("HarborWorld/HarborDiorama") as HarborDiorama
	_assert(_sim.is_home_view() and diorama.visible and diorama.can_process(), "V goes round to Skarra")
	_assert(diorama.get_live_crate_count() == 0 and _scene.get_branch_diorama() == null, "Skarra shows its own cold store")
	_assert(_cam.get_pan_bounds() == DioramaCamera.TIER_BOUNDS[_sim.get_harbor_tier()], "the camera is back in the cove")


func _check_fishing() -> void:
	_sim.set_view_harbor("saltbridge")
	_scene._fishing_mode = "pier"
	var cfg: Dictionary = _scene.fishing_config()
	_assert(str(cfg["location"]) == "saltbridge_waters" and (cfg["bands"] as Array) == ["shallow"], "the branch pier fishes Saltbridge Waters")
	_scene._fishing_mode = "boat"
	cfg = _scene.fishing_config()
	_assert(str(cfg["location"]) == "cannery_deeps", "the branch boat reaches the deeps (%s)" % str(cfg["location"]))
	_router.go_to("fishing", {"festival": true})
	await _router.transition_finished
	_assert(_sim.is_home_view(), "the festival is held on Skarra")
	_router.go_to("diorama")
	await _router.transition_finished


func _check_load_goes_home() -> void:
	_sim.set_view_harbor("kestrel_rock")
	var data: Dictionary = JSON.parse_string(JSON.stringify(_sim.to_dict()))
	_assert(_sim.from_dict(data) and _sim.is_home_view(), "loading returns to Skarra")
	_assert(_scene.get_branch_diorama() == null and (_scene.get_node("HarborWorld/HarborSet") as Node3D).visible, "and the scene follows")


# --- Helpers ---

func _find(pattern: String) -> Node:
	return _hud.get_panel("branch").find_child(pattern, true, false)


func _crate(species: String, grade: String) -> Dictionary:
	var sp := _sim.species_db.get_by_id(species)
	return {
		"id": _sim.next_id(), "species_id": species, "species_name": str(sp["name"]), "qty": 4, "grade": grade, "weight_kg": 8.0,
		"base_price": float(sp["base_price"]), "morph": "normal", "days_in_store": 0, "days_until_spoil": 3, "hand_caught": false, "alive": false, "cost_basis": 0.0,
	}


func _hire(h: SimHarbor, id: String, role: String, level: int) -> void:
	h.crew.hired_staff.append({
		"id": id, "name": id.capitalize(), "role": role, "skill": 0.8, "daily_wage": 4.0, "hire_cost": 0.0, "level": level,
		"xp": SimCrew.xp_for_level(level), "morale": 0.9, "fatigue": 0.0, "assignment": "", "traits": [], "perks": {},
	})


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		printerr("  FAIL: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M16_WORLD_OK: %d checks passed" % _checks)
	else:
		print("M16_WORLD_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)

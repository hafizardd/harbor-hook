extends SceneTree
## Headless M3 Diorama Hookup verification test.
## Run with: godot_console --headless --path game -s res://tests/verify_m3_diorama.gd

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	_assert(packed != null, "harbor_spike.tscn failed to load")
	if packed == null:
		_finish()
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	var sim: HarborSim = scene.sim
	var diorama: HarborDiorama = scene.get_node("HarborWorld/HarborDiorama") as HarborDiorama
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	var cam_rig: DioramaCamera = scene.get_node("DioramaCamera") as DioramaCamera

	_assert(sim != null, "HarborSpike should own HarborSim")
	_assert(diorama != null, "HarborDiorama node missing")
	_assert(hud != null, "HarborHUD node missing")

	# 1. Staff hire spawns 3D crew figure and updates crew skill
	var skill_before := sim.crew_skill
	var hire_res := sim.hire_staff("mira_solis")
	_assert(bool(hire_res.get("ok", false)), "Hiring mira_solis should succeed")
	await process_frame
	_assert(diorama.get_staff_actor_count() == 1, "Hired staff should appear in 3D diorama")
	_assert(sim.crew_skill > skill_before, "Skipper hire should improve crew_skill")

	# 2. Boat departure/return + berth trip chip + live 3D crates
	var trip_res := sim.plan_trip("harbor_shallows", "", "crew")
	_assert(bool(trip_res.get("ok", false)), "Planning harbor_shallows trip should succeed")
	var chip: Label3D = diorama.get_node("BerthTripChip") as Label3D
	_assert(chip != null and chip.visible, "BerthTripChip should be visible while trip is active")

	# Provision -> At sea (1 day)
	sim.tick_day()
	_assert(str(sim.active_trip.get("phase", "")) == "at_sea", "Trip should move to at_sea after 1 day")
	_assert(diorama._boat_target_pos.distance_to(diorama._sea_pos) < 0.1, "Boat target should move out to sea")

	# Complete 2 sea days -> lands crates in Cold Store
	sim.tick_day()
	sim.tick_day()
	await process_frame
	_assert(sim.active_trip.is_empty(), "Trip should finish and clear active_trip")
	_assert(not chip.visible, "BerthTripChip should hide when idle")
	_assert(diorama._boat_target_pos.distance_to(diorama._berth_pos) < 0.1, "Boat target should return to berth")
	_assert(not sim.cold_store.is_empty(), "Completed trip should populate cold_store")
	_assert(diorama.get_live_crate_count() == sim.cold_store.size(), "3D live crate count should match cold_store")

	# 3. Smoker upgrade visibly switches 3D shed
	sim.money = 300.0
	_assert(sim.unlock_smoker(), "Smoker unlock should succeed")
	var built: Node3D = diorama.get_node("SmokerBuilt") as Node3D
	var unbuilt: Node3D = diorama.get_node("SmokerUnbuilt") as Node3D
	_assert(built.visible and not unbuilt.visible, "SmokerBuilt should show and SmokerUnbuilt hide after unlock")

	# 4. HUD panels and fishing hand-off
	for p in ["trip", "market", "staff", "build"]:
		hud.open_panel(p)
		_assert(hud.get_active_panel() == p, "HUD should open panel '%s'" % p)
	hud.open_panel("fish") # opens the pier / boat picker
	hud.choose_fishing("pier")
	await root.get_node("SceneRouter").transition_finished
	_assert(cam_rig.mode == DioramaCamera.ViewMode.FISHING, "HUD 'fish' action should enter FISHING view")
	_assert(not hud.visible, "HarborHUD should hide while fishing (pausing management clock)")

	scene.queue_free()
	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("M3 ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M3_DIORAMA_OK: all checks passed")
		quit(0)
	else:
		printerr("M3_DIORAMA_FAILED: %d failure(s)" % _failures.size())
		quit(1)

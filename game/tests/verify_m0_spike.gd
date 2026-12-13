extends SceneTree
## Headless M0 Camera Spike verification test.
## Run with: godot_console --headless --path game -s res://tests/verify_m0_spike.gd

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

	var cam_rig: DioramaCamera = scene.get_node("DioramaCamera") as DioramaCamera
	var room: CutawayRoom = scene.get_node("HarborWorld/OfficeRoom") as CutawayRoom
	var water_sec: Node3D = scene.get_node("WaterCrossSection") as Node3D
	var bands_ui: Control = scene.get_node("HUD/FishingBandsOverlay") as Control

	_assert(cam_rig != null, "DioramaCamera node missing")
	_assert(room != null, "OfficeRoom CutawayRoom node missing")
	_assert(cam_rig.camera.projection == Camera3D.PROJECTION_PERSPECTIVE and cam_rig.camera.fov <= 40.0, "Camera must be a narrow-FOV perspective lens")
	_assert(is_equal_approx(cam_rig.get_canonical_yaw_degrees(), 45.0), "Initial yaw should be 45 degrees")
	_assert(cam_rig.zoom_index == 1, "Initial zoom step should be 1")

	# Verify 4x 90-degree rotations hide 2 unique walls at each angle
	var seen_wall_sets: Dictionary = {}
	for step in range(4):
		cam_rig._current_yaw_deg = cam_rig._target_yaw_deg
		cam_rig._apply_diorama_transform()
		room.update_for_camera(cam_rig.camera, false)
		var hidden := room.get_hidden_walls()
		var key := ",".join(hidden)
		_assert(hidden.size() == 2, "Expected 2 hidden walls at yaw %d, got %d (%s)" % [
			int(cam_rig.get_canonical_yaw_degrees()),
			hidden.size(),
			key,
		])
		seen_wall_sets[key] = true
		cam_rig.rotate_step(1)

	_assert(seen_wall_sets.size() == 4, "Expected 4 distinct hidden wall pairs across 360 degrees, got %d" % seen_wall_sets.size())

	# Verify 3 zoom steps and clamping
	cam_rig.step_zoom(-1)
	_assert(cam_rig.zoom_index == 0, "Zoom in should reach step 0")
	cam_rig.step_zoom(-1)
	_assert(cam_rig.zoom_index == 0, "Zoom in should clamp at 0")
	cam_rig.step_zoom(1)
	cam_rig.step_zoom(1)
	_assert(cam_rig.zoom_index == 2, "Zoom out should reach step 2")
	cam_rig.step_zoom(1)
	_assert(cam_rig.zoom_index == 2, "Zoom out should clamp at 2")

	# Verify transition to the 3D fishing view and back
	var fishing := scene.get_node("HarborWorld/Fishing3D") as Fishing3D
	cam_rig.set_view_mode(DioramaCamera.ViewMode.FISHING, true)
	await process_frame
	_assert(not water_sec.visible, "Legacy WaterCrossSection stays hidden (fishing is in 3D)")
	_assert(not bands_ui.visible, "Legacy FishingBandsOverlay stays hidden")
	_assert(fishing.visible and fishing.active, "Fishing3D should be active in FISHING mode")
	_assert(fishing.view.camera.current, "Over-the-shoulder fishing camera should be current")
	_assert(room.get_hidden_walls().is_empty(), "All walls should be shown in FISHING mode")

	cam_rig.set_view_mode(DioramaCamera.ViewMode.DIORAMA, true)
	await process_frame
	_assert(not water_sec.visible, "WaterCrossSection should hide in DIORAMA mode")
	_assert(not bands_ui.visible, "FishingBandsOverlay should hide in DIORAMA mode")
	_assert(not fishing.visible and not fishing.active, "Fishing3D should hide in DIORAMA mode")
	_assert(cam_rig.camera.current, "Diorama camera is current again")

	scene.queue_free()
	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("M0 ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M0_CAMERA_SPIKE_OK: all checks passed")
		quit(0)
	else:
		printerr("M0_CAMERA_SPIKE_FAILED: %d failure(s)" % _failures.size())
		quit(1)

extends SceneTree
## Headless M11 world checks (#46 #47 #48 #50 #51 #52): plot-driven starter rooms,
## new cut-away building rooms on plots E-H, tier construction site, HarborSet
## tier/town sync, camera tier bounds/bookmarks, navmesh + staff NavigationAgent3D.
## Run: godot --headless --path game -s res://tests/verify_m11_world.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	root.size = Vector2i(1280, 720)
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	_assert(packed != null, "harbor_spike.tscn loads")
	if packed == null:
		_finish()
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	scene.pause_freezes_world = false # the staff walk while the clock stands still
	await process_frame
	await process_frame

	var sim: HarborSim = scene.sim
	sim.unlocks.open_all()
	var diorama: HarborDiorama = scene.get_node("HarborWorld/HarborDiorama") as HarborDiorama
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	var cam: DioramaCamera = scene.get_node("DioramaCamera") as DioramaCamera
	var harbor_set: HarborSet = scene.get_node("HarborWorld/HarborSet") as HarborSet
	_assert(sim != null and diorama != null and hud != null and cam != null and harbor_set != null,
		"scene exposes sim, diorama, HUD, camera and HarborSet")

	await _check_starter_rooms(scene, sim, diorama, cam)
	await _check_new_rooms(sim, diorama, hud, cam, harbor_set)
	await _check_direct_room_kinds(cam)
	await _check_camera(scene, sim, cam, hud)
	await _check_navmesh(sim, diorama)

	scene.queue_free()
	await process_frame
	await process_frame

	await _check_construction_and_town(packed)

	_finish()


# ------------------------------------------------------------ helpers ----

func _plot_pos(sim: HarborSim, plot_id: String) -> Vector3:
	var plot := sim.get_plot(plot_id)
	var raw: Variant = plot.get("position", [])
	if typeof(raw) == TYPE_ARRAY and (raw as Array).size() >= 3:
		var arr := raw as Array
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3.ZERO


func _plot_size(sim: HarborSim, plot_id: String) -> Vector2:
	var plot := sim.get_plot(plot_id)
	var raw: Variant = plot.get("footprint", [])
	if typeof(raw) == TYPE_ARRAY and (raw as Array).size() >= 2:
		var arr := raw as Array
		return Vector2(float(arr[0]), float(arr[1]))
	return Vector2.ZERO


func _near(a: Vector3, b: Vector3, eps: float = 0.05) -> bool:
	return a.distance_to(b) <= eps


func _rect_has(rect: Rect2, p: Vector3) -> bool:
	return p.x >= rect.position.x and p.x <= rect.end.x and p.z >= rect.position.y and p.z <= rect.end.y


func _rects_overlap(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x and a.end.x > b.position.x and a.position.y < b.end.y and a.end.y > b.position.y


func _room_rect(room: CutawayRoom, shrink: float = 0.0) -> Rect2:
	var half := Vector2(room.room_size.x, room.room_size.z) * 0.5 - Vector2(shrink, shrink)
	return Rect2(Vector2(room.position.x, room.position.z) - half, half * 2.0)


func _construction_rect(pos: Vector3) -> Rect2:
	var fp := HarborDiorama.CONSTRUCTION_FOOTPRINT
	return Rect2(pos.x - fp.x * 0.5, pos.z - fp.y * 0.5, fp.x, fp.y)


func _rect_inside_island(rect: Rect2) -> bool:
	return rect.position.x >= -20.0 and rect.end.x <= 20.0 and rect.position.y >= -30.25 and rect.end.y <= 6.55


func _key_event(code: Key) -> InputEventKey:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.keycode = code
	key.pressed = true
	return key


func _find_button(node: Node, text: String) -> Button:
	if node == null:
		return null
	for b in node.find_children("*", "Button", true, false):
		var btn := b as Button
		if btn != null and btn.text == text:
			return btn
	return null


func _has_label(room: Node, text: String) -> bool:
	for l in room.find_children("*", "Label3D", true, false):
		var lbl := l as Label3D
		if lbl != null and lbl.text == text:
			return true
	return false


func _all_footprint_rects(sim: HarborSim, include_new: bool) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for plot in sim.get_plots():
		var pid := str(plot.get("id", ""))
		if not include_new and pid in ["e", "f", "g", "h"]:
			continue
		var center := _plot_pos(sim, pid)
		var size := _plot_size(sim, pid)
		out.append(Rect2(center.x - size.x * 0.5, center.z - size.y * 0.5, size.x, size.y))
	return out


func _assert_path_clear(path: PackedVector3Array, rects: Array[Rect2], label: String) -> void:
	var hits := 0
	for i in range(path.size() - 1):
		var a := path[i]
		var b := path[i + 1]
		var steps := maxi(2, int(ceil(a.distance_to(b) / 0.08)))
		for s in range(steps + 1):
			var p := a.lerp(b, float(s) / float(steps))
			var xz := Vector2(p.x, p.z)
			for r in rects:
				if r.has_point(xz):
					hits += 1
	_assert(hits == 0, "%s path avoids every building footprint (hits=%d)" % [label, hits])


# ------------------------------------------------------ starting rooms ----

func _check_starter_rooms(scene: Node, sim: HarborSim, diorama: HarborDiorama, cam: DioramaCamera) -> void:
	_assert(scene.get_node_or_null("HarborWorld/HarborSet") is HarborSet, "HarborWorld/HarborSet path preserved")
	_assert(scene.get_node_or_null("HarborWorld/Fishing3D") != null, "HarborWorld/Fishing3D path preserved")
	_assert(cam.get_tier() == 1 and cam.get_pan_bounds() == DioramaCamera.TIER_BOUNDS[1], "camera starts on tier 1 bounds")

	# Plot A office (HarborSpike/OfficeRoom)
	var office := scene.get_node_or_null("HarborWorld/OfficeRoom") as CutawayRoom
	_assert(office != null, "HarborWorld/OfficeRoom exists as CutawayRoom")
	if office != null:
		_assert(office.room_kind == "office", "OfficeRoom room kind is office")
		_assert(_near(office.position, _plot_pos(sim, "a")), "OfficeRoom sits on plot A position")
		_assert(_near(office.global_position, _plot_pos(sim, "a")), "OfficeRoom global position matches plot A")

	# Plot B net loft
	var pad := diorama.get_node_or_null("NetLoftPad") as Node3D
	_assert(pad != null, "NetLoftPad exists")
	if pad != null:
		_assert(_near(pad.position, _plot_pos(sim, "b")), "NetLoftPad sits on plot B position")
	var gear := diorama.get_node_or_null("NetLoftGearBox") as Node3D
	_assert(gear != null and not gear.visible, "Net Loft upgrade gear starts hidden")
	sim.money = 500.0
	_assert(sim.upgrade_net_loft(), "net loft upgrade succeeds")
	await process_frame
	_assert(gear != null and gear.visible, "Net Loft upgrade gear shows at level 2")

	# Plot C cold store + live crates relative to the plot
	var cold := diorama.get_node_or_null("ColdStore") as CutawayRoom
	_assert(cold != null and cold.room_kind == "cold", "ColdStore CutawayRoom exists at plot C")
	if cold != null:
		_assert(_near(cold.position, _plot_pos(sim, "c")), "ColdStore sits on plot C position")
		_assert(_near(cold.global_position, _plot_pos(sim, "c")), "ColdStore global position matches plot C")
	var crates := diorama.get_node_or_null("LiveCrates") as Node3D
	_assert(crates != null, "LiveCrates root exists")
	if crates != null:
		_assert(_near(crates.position, _plot_pos(sim, "c")), "LiveCrates is placed relative to the Cold Store plot")

	# Plot D smoker: direct children named SmokerBuilt / SmokerUnbuilt on plot D
	var built := diorama.get_node_or_null("SmokerBuilt") as Node3D
	var unbuilt := diorama.get_node_or_null("SmokerUnbuilt") as Node3D
	_assert(built != null and unbuilt != null, "SmokerBuilt and SmokerUnbuilt direct children exist")
	if built != null and unbuilt != null:
		_assert(built.get_parent() == diorama and unbuilt.get_parent() == diorama, "smoker nodes are direct diorama children")
		_assert(_near(built.position, _plot_pos(sim, "d")), "SmokerBuilt sits on plot D position")
		_assert(_near(unbuilt.position, _plot_pos(sim, "d")), "SmokerUnbuilt sits on plot D position")
	_assert(not sim.smoker_unlocked and unbuilt != null and unbuilt.visible and built != null and not built.visible,
		"smoker starts unbuilt")
	sim.money = 500.0
	_assert(sim.unlock_smoker(), "smoker unlock succeeds")
	await process_frame
	_assert(built != null and built.visible and unbuilt != null and not unbuilt.visible,
		"SmokerBuilt shows and SmokerUnbuilt hides after unlock")


# --------------------------------------------------------- new rooms ----

func _check_new_rooms(sim: HarborSim, diorama: HarborDiorama, hud: HarborHUD, cam: DioramaCamera, harbor_set: HarborSet) -> void:
	sim.debug_set_tier(2)
	await process_frame
	_assert(cam.get_tier() == 2 and cam.get_pan_bounds() == DioramaCamera.TIER_BOUNDS[2], "camera follows tier 2")
	for piece in ["TierPiece_crane", "TierPiece_quay_wall", "TierPiece_berth_2"]:
		var node := harbor_set.find_child(piece, true, false) as Node3D
		_assert(node != null and node.visible, "HarborSet shows %s at tier 2" % piece)
	var breakwater := harbor_set.find_child("TierPiece_breakwater", true, false) as Node3D
	_assert(breakwater != null and not breakwater.visible, "HarborSet breakwater still hidden at tier 2")

	sim.money = 5000.0
	var res := sim.build_on_plot("e", "crew_mess")
	_assert(bool(res.get("ok", false)), "crew_mess builds on plot E")
	await process_frame
	var room_e := diorama.get_plot_room("e") as CutawayRoom
	_assert(room_e != null, "get_plot_room('e') returns a room")
	if room_e != null:
		_assert(room_e.room_kind == "crew_mess", "plot E room kind is crew_mess")
		_assert(_near(room_e.position, _plot_pos(sim, "e")), "plot E room sits on plot E position")
		_assert(is_equal_approx(room_e.rotation.y, float(sim.get_plot("e").get("rotation", 0.0))), "plot E room rotation matches plot")
		_assert(room_e.visible and room_e.get_child_count() > 5, "plot E room is visible and built")
		_assert(_has_label(room_e, "CREW MESS"), "plot E room has CREW MESS name board")
		_assert(room_e.get_window_materials().size() >= 2, "plot E room has window glass materials")
	var sb_e := diorama.get_node_or_null("PlotHitbox_e") as StaticBody3D
	_assert(sb_e != null, "plot E hitbox exists")
	if sb_e != null:
		_assert(str(sb_e.get_meta("diorama_action", "")) == "build", "crew mess hitbox opens the Harbor Board")
		_assert(str(sb_e.get_meta("hover_text", "")).contains("Crew Mess"), "crew mess hover label names Crew Mess")
	_assert(diorama.get_plot_room("f") == null, "empty plot F has no room")

	sim.debug_set_tier(4)
	await process_frame
	_assert(cam.get_tier() == 4 and cam.get_pan_bounds() == DioramaCamera.TIER_BOUNDS[4], "camera follows tier 4")
	for piece in ["TierPiece_ferry_pier", "TierPiece_berth_4", "TierPiece_big_crane", "TierPiece_breakwater"]:
		var node := harbor_set.find_child(piece, true, false) as Node3D
		_assert(node != null and node.visible, "HarborSet shows %s at tier 4" % piece)

	sim.money = 10000.0
	_assert(bool(sim.build_on_plot("f", "bait_station").get("ok", false)), "bait_station builds on plot F")
	_assert(bool(sim.build_on_plot("g", "aquarium").get("ok", false)), "aquarium builds on plot G")
	_assert(bool(sim.build_on_plot("h", "cannery").get("ok", false)), "cannery builds on plot H")
	await process_frame
	var expectations := [
		["f", "bait_station", "netloft", "Bait Station"],
		["g", "aquarium", "aquarium", "Aquarium"],
		["h", "cannery", "build", "Cannery"],
	]
	for spec in expectations:
		var pid: String = spec[0]
		var kind: String = spec[1]
		var action: String = spec[2]
		var hover: String = spec[3]
		var room := diorama.get_plot_room(pid) as CutawayRoom
		_assert(room != null, "plot %s room exists" % pid.to_upper())
		if room == null:
			continue
		_assert(room.room_kind == kind, "plot %s room kind is %s" % [pid.to_upper(), kind])
		_assert(_near(room.position, _plot_pos(sim, pid)), "plot %s room sits on plot %s position" % [pid.to_upper(), pid.to_upper()])
		_assert(room.visible and room.get_child_count() > 5, "plot %s room is visible and built" % pid.to_upper())
		_assert(_has_label(room, CutawayRoom.kind_label(kind)), "plot %s has %s name board" % [pid.to_upper(), kind])
		room.update_for_camera(cam.camera, false)
		_assert(room.get_hidden_walls().size() == 2, "plot %s room cuts away two walls" % pid.to_upper())
		var sb := diorama.get_node_or_null("PlotHitbox_" + pid) as StaticBody3D
		_assert(sb != null, "plot %s hitbox exists" % pid.to_upper())
		if sb != null:
			_assert(str(sb.get_meta("diorama_action", "")) == action, "plot %s hitbox action is %s" % [pid.to_upper(), action])
			_assert(str(sb.get_meta("hover_text", "")).contains(hover), "plot %s hover text names %s" % [pid.to_upper(), hover])

	# Built plot rooms stay inside their pads and never intersect each other.
	var built_ids: Array[String] = []
	var room_rects: Array[Rect2] = []
	for pid: String in ["e", "f", "g", "h"]:
		var room_rect := diorama.get_plot_room(pid) as CutawayRoom
		if room_rect == null:
			continue
		var fp: Vector2 = _plot_size(sim, pid)
		_assert(room_rect.room_size.x + 0.12 <= fp.x + 0.001 and room_rect.room_size.z + 0.12 <= fp.y + 0.001,
			"plot %s room fits its footprint with the floor overhang" % pid.to_upper())
		var center: Vector3 = _plot_pos(sim, pid)
		var pad := Rect2(center.x - fp.x * 0.5, center.z - fp.y * 0.5, fp.x, fp.y)
		var shrunk := _room_rect(room_rect, 0.05)
		_assert(pad.encloses(shrunk), "plot %s room sits inside its plot footprint" % pid.to_upper())
		built_ids.append(pid)
		room_rects.append(shrunk)
	for i in range(room_rects.size()):
		for j in range(i + 1, room_rects.size()):
			_assert(not _rects_overlap(room_rects[i], room_rects[j]),
				"built plot rooms %s and %s do not intersect" % [built_ids[i].to_upper(), built_ids[j].to_upper()])

	# Hover pick works over a plot hitbox position on screen (camera-visible hitbox meta path).
	_assert(diorama._hitboxes.has("PlotHitbox_e") and diorama._hitboxes.has("PlotHitbox_h"), "hitboxes dictionary stays in sync")
	_assert(str(HarborDiorama.ROOM_ACTION.get("sales_counter", "")) == "market", "sales counter hitbox opens the market")
	_assert(str(HarborDiorama.ROOM_ACTION.get("boat_shed", "")) == "boatshed", "boat shed hitbox opens the boat shed")
	_assert(str(HarborDiorama.ROOM_ACTION.get("bait_station", "")) == "netloft", "bait station hitbox opens the Net Loft")
	_assert(str(HarborDiorama.ROOM_HOVER_TEXT.get("aquarium", "")).contains("Tanks & trophies"), "aquarium hover label points at the Aquarium panel")
	_assert(str(HarborDiorama.ROOM_HOVER_TEXT.get("sales_counter", "")).contains("Market & Sell"), "sales counter hover label points at the market")
	_assert(str(HarborDiorama.ROOM_HOVER_TEXT.get("boat_shed", "")).contains("Boat parts"), "boat shed hover label points at boat parts")

	# Harbor Board still opens and lists plot actions.
	hud.open_panel("build")
	await process_frame
	_assert(hud.get_active_panel() == "build", "Harbor Board panel opens")
	hud.close_panel()
	await process_frame
	_assert(hud.get_active_panel() == "", "Harbor Board panel closes")

	# Stale rooms/hitboxes are removed and restored through a save round-trip.
	var saved := sim.to_dict()
	var modified := saved.duplicate(true)
	var modules: Dictionary = modified["modules"]
	var layout_dict: Dictionary = modules["harbor_layout"]
	var plot_buildings: Dictionary = layout_dict["plot_buildings"]
	plot_buildings.erase("g")
	sim.from_dict(modified)
	await process_frame
	_assert(diorama.get_plot_room("g") == null, "loading without plot G removes its room")
	_assert(diorama.get_node_or_null("PlotHitbox_g") == null, "stale plot G hitbox is removed")
	_assert(diorama.get_plot_room("e") != null and diorama.get_plot_room("h") != null, "other plot rooms stay")
	sim.from_dict(saved)
	await process_frame
	_assert(diorama.get_plot_room("g") is CutawayRoom, "save restore respawns plot G room")
	_assert(diorama.get_node_or_null("PlotHitbox_g") != null, "save restore respawns plot G hitbox")


# -------------------------------------------------- direct room kinds ----

func _check_direct_room_kinds(cam: DioramaCamera) -> void:
	var labels := {
		"bait_station": "BAIT STATION",
		"crew_mess": "CREW MESS",
		"training_shed": "TRAINING SHED",
		"sales_counter": "SALES COUNTER",
		"boat_shed": "BOAT SHED",
		"aquarium": "AQUARIUM",
		"cannery": "CANNERY",
	}
	for raw_kind in labels:
		var kind := str(raw_kind)
		var room := CutawayRoom.new()
		room.room_kind = kind
		root.add_child(room)
		await process_frame
		_assert(room.room_size.is_equal_approx(CutawayRoom.default_room_size(kind)), "%s gets its default room size" % kind)
		_assert(room.room_size.length() > 2.0, "%s room size is sane" % kind)
		_assert(room.floor_texture != null and room.wall_texture != null, "%s has floor and wall textures" % kind)
		_assert(room.get_child_count() >= 6, "%s has multiple visible children" % kind)
		var meshes := room.find_children("*", "MeshInstance3D", true, false)
		_assert(meshes.size() >= 12, "%s is built from many parts (got %d)" % [kind, meshes.size()])
		_assert(_has_label(room, labels[raw_kind]), "%s door board reads %s" % [kind, labels[raw_kind]])
		_assert(room.get_window_materials().size() >= 2, "%s has window glass materials" % kind)
		room.update_for_camera(cam.camera, false)
		_assert(room.get_hidden_walls().size() == 2, "%s cuts away two walls" % kind)
		room.update_for_camera(cam.camera, true)
		_assert(room.get_hidden_walls().is_empty(), "%s shows all walls in fishing mode" % kind)
		root.remove_child(room)
		room.queue_free()
		await process_frame


# ------------------------------------------------------------- camera ----

func _check_camera(scene: Node, _sim: HarborSim, cam: DioramaCamera, hud: HarborHUD) -> void:
	var prev := Rect2()
	var have_prev := false
	for t in [1, 2, 3, 4]:
		cam.set_tier(t, true)
		_assert(cam.get_tier() == t, "camera tier set to %d" % t)
		var b := cam.get_pan_bounds()
		_assert(b == DioramaCamera.TIER_BOUNDS[t], "tier %d bounds match the table" % t)
		_assert(_rect_inside_island(b), "tier %d pan bounds stay inside the island" % t)
		if have_prev:
			_assert(b.size.x > prev.size.x and b.size.y > prev.size.y, "tier %d bounds expand" % t)
		prev = b
		have_prev = true
		# Push the pan hard in every direction and confirm the clamp holds.
		for push in [Vector2(8000.0, 8000.0), Vector2(-16000.0, -16000.0), Vector2(8000.0, -8000.0), Vector2(-8000.0, 8000.0)]:
			cam._pan_by_screen_delta(push)
			var target := cam.get_pan_target()
			_assert(_rect_has(b, target), "tier %d pan target clamped inside bounds" % t)
			for _i in range(2):
				await process_frame
			var current := cam.get_pan_current()
			_assert(_rect_has(b, current), "tier %d pan current clamped inside bounds" % t)

	# Bookmarks
	cam.set_tier(4, true)
	_assert(cam.get_bookmark_names() == ["cove", "town", "headland"], "bookmark names are cove, town, headland")
	var town := cam.get_bookmark("town")
	_assert(not town.is_empty() and town.get("center") == Vector2(0.0, -11.0), "town bookmark sits at (0,-11)")
	_assert(cam.get_bookmark("missing").is_empty(), "unknown bookmark returns empty")
	cam.rotate_step(1)
	_assert(cam.yaw_step == 1, "camera rotates before bookmark jump")
	_assert(cam.jump_to_bookmark("town"), "jump_to_bookmark('town') succeeds")
	_assert(_near(cam.get_pan_target(), Vector3(0.0, 0.0, -11.0), 0.01), "town bookmark sets the target pan")
	_assert(cam.yaw_step == 0 and is_equal_approx(cam._target_yaw_deg, 45.0), "town bookmark resets yaw to 45")
	_assert(cam.zoom_index == int(town.get("zoom", -1)), "town bookmark sets the zoom step")
	_assert(not cam.jump_to_bookmark("nowhere"), "unknown bookmark jump fails")
	# Smooth motion actually moves the current pan toward the target.
	var before := cam.get_pan_current()
	for _i in range(6):
		await process_frame
	_assert(cam.get_pan_current().distance_to(Vector3(0.0, 0.0, -11.0)) < before.distance_to(Vector3(0.0, 0.0, -11.0)) or before.distance_to(Vector3(0.0, 0.0, -11.0)) < 0.05,
		"bookmark jump pans smoothly toward the target")

	# Keys 1, 2, 3 jump to cove, town and headland (diorama mode only).
	cam._unhandled_input(_key_event(KEY_1))
	_assert(_near(cam.get_pan_target(), Vector3(0.0, 0.0, 0.0), 0.01), "key 1 jumps to cove")
	cam._unhandled_input(_key_event(KEY_2))
	_assert(_near(cam.get_pan_target(), Vector3(0.0, 0.0, -11.0), 0.01), "key 2 jumps to town")
	cam._unhandled_input(_key_event(KEY_3))
	_assert(_near(cam.get_pan_target(), Vector3(9.5, 0.0, -2.0), 0.01), "key 3 jumps to headland")
	_assert(cam.zoom_index == int(cam.get_bookmark("headland").get("zoom", -1)), "key 3 applies the bookmark zoom")
	var saved_mode := cam.mode
	cam.mode = DioramaCamera.ViewMode.FISHING
	var fish_target := cam.get_pan_target()
	cam._unhandled_input(_key_event(KEY_2))
	_assert(cam.get_pan_target().is_equal_approx(fish_target), "bookmark keys are ignored outside diorama mode")
	cam.mode = saved_mode

	# Mouse path for the bookmarks: the HUD Camera Views buttons drive the same jumps.
	var view_town := hud.find_child("View_town", true, false) as Button
	var view_headland := hud.find_child("View_headland", true, false) as Button
	_assert(view_town != null and view_headland != null, "HUD Camera Views buttons exist")
	if view_town != null:
		view_town.pressed.emit()
		_assert(_near(cam.get_pan_target(), Vector3(0.0, 0.0, -11.0), 0.01), "Camera Views Town button jumps the camera (mouse path)")
	if view_headland != null:
		view_headland.pressed.emit()
		_assert(_near(cam.get_pan_target(), Vector3(9.5, 0.0, -2.0), 0.01), "Camera Views Headland button jumps the camera (mouse path)")
		cam.jump_to_bookmark("cove")

	# Q/E rotation and wheel zoom still work.
	cam.jump_to_bookmark("cove")
	var yaw_before := cam.get_canonical_yaw_degrees()
	cam._unhandled_input(_key_event(KEY_E))
	_assert(not is_equal_approx(cam.get_canonical_yaw_degrees(), yaw_before), "E rotates the camera")
	cam._unhandled_input(_key_event(KEY_Q))
	_assert(is_equal_approx(cam.get_canonical_yaw_degrees(), yaw_before), "Q rotates the camera back")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	cam._unhandled_input(wheel)
	_assert(cam.zoom_index == 0, "wheel up zooms in")
	var wheel_down := InputEventMouseButton.new()
	wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel_down.pressed = true
	cam._unhandled_input(wheel_down)
	_assert(cam.zoom_index == 1, "wheel down zooms out")

	# Tier reveal focus.
	cam.set_tier(1, true)
	cam._pan_by_screen_delta(Vector2(2000.0, 2000.0))
	cam.step_zoom(1)
	cam.play_tier_reveal(3)
	_assert(cam.get_tier() == 3 and cam.get_pan_bounds() == DioramaCamera.TIER_BOUNDS[3], "play_tier_reveal widens the bounds")
	_assert(_near(cam.get_pan_target(), Vector3.ZERO, 0.01) and cam.zoom_index == 1 and cam.yaw_step == 0,
		"play_tier_reveal focuses the cove")

	# H opens the Harbor Board, Esc still closes it.
	hud.close_panel()
	await process_frame
	scene._unhandled_input(_key_event(KEY_H))
	await process_frame
	_assert(hud.get_active_panel() == "build", "H opens the Harbor Board")
	scene._unhandled_input(_key_event(KEY_ESCAPE))
	await process_frame
	_assert(hud.get_active_panel() == "", "Esc closes the drawer")


# ------------------------------------------------------------ navmesh ----

func _check_navmesh(sim: HarborSim, diorama: HarborDiorama) -> void:
	var region := diorama.get_node_or_null("NavRegion") as NavigationRegion3D
	_assert(region != null, "NavRegion NavigationRegion3D exists under HarborDiorama")
	if region == null:
		return
	_assert(region.enabled and region.is_inside_tree(), "NavRegion is enabled and in the tree")
	var nm := region.navigation_mesh
	_assert(nm != null and nm.get_polygon_count() > 0, "NavRegion has a navigation mesh with polygons")
	await physics_frame
	await physics_frame
	diorama.rebuild_navmesh()
	await physics_frame
	await physics_frame
	await physics_frame

	_assert(diorama.is_nav_point_walkable(Vector3(0.0, 0.92, 2.3)), "front of office is walkable")
	_assert(diorama.is_nav_point_walkable(Vector3(-0.4, 1.16, -8.6)), "town lane on the quay is walkable")
	_assert(not diorama.is_nav_point_walkable(Vector3(3.25, 0.92, 0.45)), "inside the cold store is not walkable")
	_assert(not diorama.is_nav_point_walkable(_plot_pos(sim, "e")), "inside plot E building is not walkable")
	_assert(diorama.is_nav_point_walkable(Vector3(6.0, 1.16, -4.75)), "boardwalk link beside plot H stays walkable")
	_assert(not diorama.is_nav_point_walkable(Vector3(-20.0, 0.0, 20.0)), "open water is not walkable")

	var footprints := _all_footprint_rects(sim, true)
	var pier_pt := Vector3(0.0, 0.92, 3.0)
	var quay_pt := Vector3(-0.4, 1.16, -8.6)
	var path := diorama.get_nav_path(pier_pt, quay_pt)
	_assert(path.size() >= 2, "nav path pier to quay exists (points=%d)" % path.size())
	if path.size() >= 2:
		_assert(path[0].distance_to(pier_pt) < 0.5, "nav path starts near the pier")
		_assert(path[path.size() - 1].distance_to(quay_pt) < 0.5, "nav path ends near the town lane")
		_assert_path_clear(path, footprints, "pier to quay")

	# Across the quay behind the new buildings at tier 4.
	var back_w := Vector3(-7.8, 1.16, -9.0)
	var back_e := Vector3(7.8, 1.16, -9.0)
	_assert(diorama.is_nav_point_walkable(back_w) and diorama.is_nav_point_walkable(back_e), "quay back lane points are walkable")
	var across := diorama.get_nav_path(back_w, back_e)
	_assert(across.size() >= 2, "nav path across the quay behind new buildings exists (points=%d)" % across.size())
	if across.size() >= 2:
		_assert_path_clear(across, footprints, "quay back lane")
		_assert(across.size() >= 3, "quay back lane path bends around the new buildings")

	# Staff agent: hire a skipper and check the NavigationAgent3D on the actor.
	_assert(diorama.get_staff_actor_count() == 0 and diorama.get_staff_agent_count() == 0, "no staff before hiring")
	_assert(diorama._waypoints[4].distance_to(Vector3(0.75, 0.92, 3.1)) > 0.45, "Mid pier station stays clear of the crate prop")
	var pool := sim.get_available_staff()
	_assert(not pool.is_empty(), "available staff pool is not empty")
	if pool.is_empty():
		return
	var hire := sim.hire_staff(str(pool[0]["id"]))
	_assert(bool(hire.get("ok", false)), "hiring a skipper succeeds")
	await process_frame
	_assert(diorama.get_staff_actor_count() == 1, "hired staff appears in the diorama")
	_assert(diorama.get_staff_agent_count() == 1, "hired staff has a NavigationAgent3D")
	var staff_root := diorama.get_node_or_null("HiredStaff")
	_assert(staff_root != null and staff_root.get_child_count() == 1, "HiredStaff holds one actor")
	if staff_root == null or staff_root.get_child_count() == 0:
		return
	var actor := staff_root.get_child(0) as Node3D
	var agent := actor.find_child("NavAgent", true, false) as NavigationAgent3D
	_assert(agent != null, "staff actor has a NavAgent child")
	if agent != null:
		_assert(agent.radius >= 0.22 and agent.radius <= 0.3, "agent radius is 0.22-0.3 (got %.2f)" % agent.radius)
		_assert(is_equal_approx(agent.max_speed, 1.15), "agent max_speed is 1.15")
		_assert(agent.avoidance_enabled, "agent avoidance is enabled")
		_assert(agent.velocity_computed.get_connections().size() > 0, "agent moves through the velocity_computed avoidance callback")
		_assert(agent.target_desired_distance <= 0.3 and agent.path_desired_distance <= 0.3, "agent distances are about 0.25")
		_assert(agent.target_position.distance_to(actor.global_position) > 0.2, "agent has a waypoint target")
	var start_pos := actor.global_position
	_assert(diorama.is_nav_point_walkable(start_pos), "staff starts on a walkable nav point")
	for _i in range(10):
		await physics_frame
		await process_frame
	_assert(actor.global_position.distance_to(start_pos) > 0.01, "staff actor moves toward its waypoint")
	_assert(diorama.is_nav_point_walkable(actor.global_position), "staff stays on walkable navmesh while moving")


# ------------------------------------------ construction + town (new scene) ----

func _check_construction_and_town(packed: PackedScene) -> void:
	var scene := packed.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var sim: HarborSim = scene.sim
	sim.unlocks.open_all()
	var diorama: HarborDiorama = scene.get_node("HarborWorld/HarborDiorama") as HarborDiorama
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	var cam: DioramaCamera = scene.get_node("DioramaCamera") as DioramaCamera
	var harbor_set: HarborSet = scene.get_node("HarborWorld/HarborSet") as HarborSet

	var site := diorama.get_node_or_null("ConstructionSite") as Node3D
	_assert(site != null, "ConstructionSite node exists")
	if site == null:
		scene.queue_free()
		await process_frame
		return
	_assert(not site.visible, "ConstructionSite is hidden while idle")

	var reveals: Array[Dictionary] = []
	hud.tier_reveal_requested.connect(func(info: Dictionary) -> void: reveals.append(info))
	sim.company.money = 3000.0
	sim.company.reputation = 1.5
	sim.story.chapter = ""
	var start := sim.start_tier_upgrade()
	_assert(bool(start.get("ok", false)), "tier 2 Dock construction starts with $3,000 and 1.5 reputation")
	await process_frame
	_assert(site.visible, "ConstructionSite shows during construction")
	_assert(_near(site.position, HarborDiorama.CONSTRUCTION_SPOTS[2], 0.05), "tier 2 works sit on the clear quay spot")
	var plot_rects: Array[Rect2] = _all_footprint_rects(sim, true)
	for raw_tier in HarborDiorama.CONSTRUCTION_SPOTS.keys():
		var tier_key: int = int(raw_tier)
		var spot: Vector3 = HarborDiorama.CONSTRUCTION_SPOTS[raw_tier]
		var site_rect := _construction_rect(spot)
		_assert(is_equal_approx(spot.y, 1.15), "tier %d construction site is grounded at y 1.15" % tier_key)
		for plot_rect: Rect2 in plot_rects:
			_assert(not _rects_overlap(site_rect, plot_rect), "tier %d construction site is clear of plot footprints" % tier_key)
	var workers := site.find_children("Worker*", "Node3D", true, false)
	_assert(workers.size() >= 2, "construction site has builders (got %d)" % workers.size())
	var scaffold := site.find_children("Scaffold*", "MeshInstance3D", true, false)
	_assert(scaffold.size() >= 4, "construction site has timber scaffolding")
	_assert(site.find_child("MaterialPlanks", true, false) != null, "construction site has a materials pile")
	var puff := site.find_child("DustPuff", true, false) as CPUParticles3D
	_assert(puff != null, "construction site has a dust puff emitter")
	var low_fx := false
	var settings := root.get_node_or_null("Settings")
	if settings != null and settings.has_method("is_low_effects"):
		low_fx = bool(settings.is_low_effects())
	if puff != null:
		_assert(puff.emitting == (not low_fx), "dust puff is gated by effects quality")

	for _i in range(4):
		sim.tick_day()
		await process_frame
	_assert(sim.is_constructing() and sim.get_harbor_tier() == 1, "four days leave construction running at tier 1")
	_assert(site.visible, "ConstructionSite stays visible after four days")
	var works_sign := site.find_child("WorksSign", true, false) as Label3D
	if works_sign != null:
		_assert(works_sign.text.contains("Dock") and works_sign.text.contains("1 day left"), "works sign updates with days left: %s" % works_sign.text)
	_assert(reveals.is_empty(), "no tier reveal before the last construction day")

	sim.tick_day()
	await process_frame
	await process_frame
	_assert(sim.get_harbor_tier() == 2 and not sim.is_constructing(), "day 5 completes Dock")
	_assert(not site.visible and not diorama._construction_visible, "ConstructionSite hides after tier completion")
	if puff != null:
		_assert(not puff.emitting, "dust puff stops after tier completion")
	for piece in ["TierPiece_crane", "TierPiece_quay_wall", "TierPiece_berth_2"]:
		var node := harbor_set.find_child(piece, true, false) as Node3D
		_assert(node != null and node.visible, "HarborSet tier piece %s shows on completion" % piece)
	_assert(cam.get_tier() == 2 and cam.get_pan_bounds() == DioramaCamera.TIER_BOUNDS[2], "camera tier bounds update on completion")
	_assert(reveals.size() == 1 and str(reveals[0].get("name", "")) == "Dock", "tier_reveal_requested fires once for Dock")
	_assert(_near(cam.get_pan_target(), Vector3.ZERO, 0.01) and cam.zoom_index == 1, "camera reveal focuses the cove")
	var modal := hud.find_child("EventModal", true, false) as Control
	_assert(modal != null and modal.visible, "HUD tier reveal modal shows")
	var continue_btn := _find_button(modal, "Continue")
	_assert(continue_btn != null, "reveal modal has a Continue button")
	if continue_btn != null:
		continue_btn.pressed.emit()
		await process_frame
	_assert(modal == null or not modal.visible, "Continue closes the reveal modal")

	# Town restoration sync: sim -> HarborSet -> TownSet -> lighthouse beam.
	var town_set := harbor_set.get_town_set()
	_assert(town_set != null, "HarborSet exposes TownSet")
	sim.town.set_project_open("pella_cafe", true)
	await process_frame
	_assert(bool(town_set.call("is_project_open", "pella_cafe")), "town change opens Pella's Cafe in TownSet")
	var pella := town_set.get_node_or_null("Project_pella_cafe")
	_assert(pella != null and (pella.get_node("Open") as Node3D).visible and not (pella.get_node("Closed") as Node3D).visible,
		"Pella's Cafe Open visuals show and Closed hide")
	sim.town.set_project_open("lighthouse", true)
	await process_frame
	_assert(bool(town_set.call("is_project_open", "lighthouse")), "lighthouse project opens in TownSet")
	var lh := town_set.get_node_or_null("Project_lighthouse")
	_assert(lh != null and (lh.get_node("Open") as Node3D).visible, "lighthouse Open visuals show")
	_assert(bool(harbor_set.get("_lighthouse_open")), "HarborSet lighthouse beam/light switches on")
	var beam_mat := harbor_set.get("_lighthouse_beam_mat") as StandardMaterial3D
	if beam_mat != null:
		_assert(beam_mat.albedo_color.a > 0.1, "lighthouse beam brightens when the project opens")
	# Save/load restores town state (from_dict emits upgrades_changed -> sync).
	var saved_town := sim.to_dict()
	sim.town.set_project_open("pella_cafe", false)
	sim.town.set_project_open("lighthouse", false)
	await process_frame
	_assert(not bool(town_set.call("is_project_open", "pella_cafe")), "town change closes Pella's Cafe again")
	_assert(pella != null and not (pella.get_node("Open") as Node3D).visible and (pella.get_node("Closed") as Node3D).visible,
		"Pella's Cafe Open visuals hide and Closed show")
	_assert(not bool(harbor_set.get("_lighthouse_open")), "lighthouse closes when toggled off")
	sim.from_dict(saved_town)
	await process_frame
	_assert(bool(town_set.call("is_project_open", "pella_cafe")) and bool(town_set.call("is_project_open", "lighthouse")),
		"save restore reapplies open town projects")
	_assert(bool(harbor_set.get("_lighthouse_open")), "save restore re-lights the lighthouse")

	# Mid-construction save/load keeps the site visible; debug_set_tier clears it.
	sim.company.money = 20000.0
	sim.company.reputation = 3.0
	sim.story.chapter = ""
	var start3 := sim.start_tier_upgrade()
	_assert(bool(start3.get("ok", false)), "tier 3 Harbor construction starts")
	await process_frame
	_assert(site.visible and _near(site.position, HarborDiorama.CONSTRUCTION_SPOTS[3], 0.05), "tier 3 works show at the Harbor spot")
	var mid_save := sim.to_dict()
	sim.from_dict(mid_save)
	await process_frame
	_assert(sim.is_constructing() and site.visible, "loading a save mid-construction shows the site")
	_assert(_near(site.position, HarborDiorama.CONSTRUCTION_SPOTS[3], 0.05), "restored construction uses the target tier spot")
	sim.debug_set_tier(2)
	await process_frame
	_assert(not site.visible, "debug_set_tier hides the construction site")

	scene.queue_free()
	await process_frame
	await process_frame


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M11 WORLD ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M11_WORLD_OK: all %d checks passed" % _checks)
		quit(0)
	else:
		printerr("M11_WORLD_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		for f in _failures:
			printerr(" - " + f)
		quit(1)

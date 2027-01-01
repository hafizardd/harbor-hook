extends SceneTree
## Renders real 3D Harbor Board previews into game/assets/harbor_board/:
## - map_skarra.png (aerial site plan)
## - tier_1.png .. tier_4.png (harbor tier cards)
## - b_<id>.png (all 11 building thumbnails from real CutawayRoom geometry)
##
## Run hidden (never open a visible window):
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/render_harbor_board_previews.gd game/assets/harbor_board

const BUILDINGS := [
	{"id": "office", "kind": "office", "level": 2, "size": Vector3(5.2, 2.8, 4.4)},
	{"id": "cold_store", "kind": "cold", "level": 2, "size": Vector3(3.2, 2.1, 3.1)},
	{"id": "smoker", "kind": "smoker", "size": Vector3(3.0, 2.1, 2.4)},
	{"id": "net_loft", "kind": "net_loft", "size": Vector3(2.6, 2.1, 2.6)},
	{"id": "bait_station", "kind": "bait_station", "size": Vector3(2.8, 2.0, 2.6)},
	{"id": "crew_mess", "kind": "crew_mess", "size": Vector3(3.4, 2.2, 3.0)},
	{"id": "training_shed", "kind": "training_shed", "size": Vector3(3.4, 2.2, 3.0)},
	{"id": "sales_counter", "kind": "sales_counter", "size": Vector3(3.2, 2.1, 2.8)},
	{"id": "boat_shed", "kind": "boat_shed", "size": Vector3(3.6, 2.3, 3.2)},
	{"id": "aquarium", "kind": "aquarium", "size": Vector3(3.6, 2.3, 3.2)},
	{"id": "cannery", "kind": "cannery", "size": Vector3(3.6, 2.3, 3.2)},
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_arg := args[0] if args.size() > 0 else "game/assets/harbor_board"
	var out_dir := _resolve_dir(out_arg)
	DirAccess.make_dir_recursive_absolute(out_dir)
	SaveGame.save_dir = "user://render_harbor_board_saves"

	root.size = Vector2i(720, 480)
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)

	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	hud.set_speed(0)

	var hud_layer := scene.get_node_or_null("HUD") as CanvasLayer
	if hud_layer != null:
		hud_layer.visible = false
	for lbl in get_nodes_in_group("world_labels"):
		if lbl is CanvasItem:
			(lbl as CanvasItem).visible = false
		elif lbl is Node3D:
			(lbl as Node3D).visible = false

	sim.weather.current_state = "clear"
	scene.call("_apply_weather_visuals", true)
	var tod: TimeOfDay = scene.get("_time_of_day") as TimeOfDay
	if tod != null:
		tod.set_time(11.0)

	var cam := Camera3D.new()
	cam.near = 0.1
	cam.far = 250.0
	scene.add_child(cam)
	cam.current = true

	# 1. Aerial site plan at Tier 2 (Dock) for Skarra Cove
	sim.debug_set_tier(2)
	await _frames(4)
	cam.fov = 34.0
	cam.global_position = Vector3(-0.8, 22.0, 14.5)
	cam.look_at(Vector3(-0.8, 0.9, -2.5), Vector3.UP)
	await _frames(3)
	await _snap_to(out_dir.path_join("map_skarra.png"), 440, 176)

	# 2. Four tier thumbnails
	for t: int in [1, 2, 3, 4]:
		sim.debug_set_tier(t)
		await _frames(4)
		cam.fov = 32.0
		var pos := Vector3(11.0, 11.5, 16.0) if t <= 2 else Vector3(14.0, 13.5, 18.5)
		var look := Vector3(-0.5, 1.0, -1.0) if t <= 2 else Vector3(-1.5, 1.0, -3.0)
		cam.global_position = pos
		cam.look_at(look, Vector3.UP)
		await _frames(3)
		await _snap_to(out_dir.path_join("tier_%d.png" % t), 160, 110)

	# 3. Studio renders of all 11 building rooms
	var studio := Node3D.new()
	studio.position = Vector3(120.0, 20.0, 120.0)
	scene.add_child(studio)

	var bg_plate := HarborArt.box("StudioFloor", Vector3(24.0, 0.2, 24.0), Vector3(0.0, -0.1, 0.0), HarborArt.mat(Color(0.84, 0.90, 0.92), 0.95))
	bg_plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	studio.add_child(bg_plate)

	cam.fov = 30.0
	for spec: Dictionary in BUILDINGS:
		var bid := str(spec["id"])
		var room := CutawayRoom.new()
		room.room_kind = str(spec["kind"])
		room.room_size = spec["size"] as Vector3
		room.level = int(spec.get("level", 1))
		if bid == "office":
			room.floor_texture = load("res://assets/textures/office_oak.png")
			room.wall_texture = load("res://assets/textures/wall_clapboard.png")
		elif bid == "cold_store":
			room.floor_texture = load("res://assets/textures/cold_tile.png")
			room.wall_texture = load("res://assets/textures/wall_cold_metal.png")
			room.wall_tint = Color(0.62, 0.74, 0.82)
			room.interior_light_color = HarborArt.FROST
		studio.add_child(room)
		await _frames(3)
		var rsz: Vector3 = spec["size"] as Vector3
		var dist := maxf(rsz.x, rsz.z) * 2.15
		cam.global_position = studio.global_position + Vector3(dist * 0.72, dist * 0.68, dist * 0.78)
		cam.look_at(studio.global_position + Vector3(0.0, rsz.y * 0.42, 0.0), Vector3.UP)
		await _frames(2)
		await _snap_to(out_dir.path_join("b_%s.png" % bid), 160, 120)
		studio.remove_child(room)
		room.queue_free()
		await _frames(2)

	print("HARBOR_BOARD_PREVIEWS_OK: rendered to %s" % out_dir)
	_quit_clean(scene, 0)


func _snap_to(path: String, w: int, h: int) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		img.resize(w, h, Image.INTERPOLATE_LANCZOS)
		img.save_png(path)


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _resolve_dir(p: String) -> String:
	if p.is_absolute_path():
		return p
	var proj := ProjectSettings.globalize_path("res://").trim_suffix("/").trim_suffix("\\")
	var repo := proj.get_base_dir()
	return repo.path_join(p)


func _quit_clean(scene: Node, code: int) -> void:
	if scene != null and is_instance_valid(scene):
		scene.queue_free()
	await _frames(2)
	var app := root.get_node_or_null("App")
	if app != null:
		app.call("quit", code)
	else:
		quit(code)

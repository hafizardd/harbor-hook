extends Node3D
## M0 Camera Spike scene controller:
## Builds the low-poly harbor diorama, cut-away office room, side water cross-section,
## and wires HUD controls + day/night lighting.

const TEX_DIR := "res://assets/textures/"
const FISHING_SCENE := preload("res://scenes/fishing_session.tscn")

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var camera_rig: DioramaCamera = $DioramaCamera
@onready var harbor_world: Node3D = $HarborWorld
@onready var water_cross_section: Node3D = $WaterCrossSection

# HUD nodes
@onready var top_left_panel: PanelContainer = $HUD/TopLeftPanel
@onready var bottom_bar: PanelContainer = $HUD/BottomBar
@onready var status_label: Label = $HUD/TopLeftPanel/VBox/StatusLabel
@onready var perf_label: Label = $HUD/TopLeftPanel/VBox/PerfLabel
@onready var view_btn: Button = $HUD/BottomBar/HBox/ViewButton
@onready var day_night_btn: Button = $HUD/BottomBar/HBox/DayNightButton
@onready var fishing_bands_overlay: Control = $HUD/FishingBandsOverlay

var sim: HarborSim
var _audio: HarborAudio
var _office_room: CutawayRoom
var _diorama: HarborDiorama
var _harbor_hud: HarborHUD
var _fishing_session: FishingSession
var _owner_body_mat: StandardMaterial3D
var _fishing_is_festival: bool = false
var _last_catch_summary: String = ""
var _sea_mat: StandardMaterial3D
var _caustics_mat: StandardMaterial3D
var _boat_pivot: Node3D
var _lamp_light: OmniLight3D
var _fish_swimmers: Array[Dictionary] = []
var _is_night: bool = false
var _time: float = 0.0

var _tex_water_day: Texture2D
var _tex_water_night: Texture2D


func _ready() -> void:
	_tex_water_day = _load_tex("water_day.png")
	_tex_water_night = _load_tex("water_night.png")

	sim = HarborSim.new(2026)
	_audio = HarborAudio.new()
	_audio.name = "HarborAudio"
	add_child(_audio)
	_apply_pending_launch()
	_setup_environment()
	_build_sea()
	_build_pier_and_props()
	_apply_owner_look()
	_build_office_room()
	_build_diorama_and_hud()
	_build_water_cross_section()
	_build_fishing_session()
	_connect_signals()
	_apply_day_night(false)
	_update_hud()


func _apply_pending_launch() -> void:
	if MainMenu.pending_launch.is_empty():
		return
	var cfg := MainMenu.pending_launch
	MainMenu.pending_launch = {}
	if bool(cfg.get("load_save", false)):
		sim.load_from_file()
	else:
		sim.player_name = str(cfg.get("player_name", "Skipper"))
		sim.player_look = str(cfg.get("player_look", "oilskin"))
	sim.autosave_enabled = true


func _apply_owner_look() -> void:
	if _owner_body_mat == null or sim == null:
		return
	_owner_body_mat.albedo_color = MainMenu.LOOK_COAT_COLORS.get(sim.player_look, Color(0.95, 0.72, 0.18))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_day_night"):
		_apply_day_night(not _is_night)
	elif event is InputEventMouseButton and camera_rig.mode == DioramaCamera.ViewMode.DIORAMA:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and _diorama != null:
			_diorama.try_pick_at_screen_pos(camera_rig.camera, mb.position)


func _process(delta: float) -> void:
	_time += delta

	# Scroll sea surface & caustics subtly
	if _sea_mat != null:
		_sea_mat.uv1_offset.x = fmod(_time * 0.015, 1.0)
		_sea_mat.uv1_offset.y = fmod(_time * 0.010, 1.0)
	if _caustics_mat != null:
		_caustics_mat.uv1_offset.x = fmod(-_time * 0.032, 1.0)
		_caustics_mat.uv1_offset.y = fmod(_time * 0.022, 1.0)

	# Boat bobbing & departure/return are driven by HarborDiorama once attached
	if _boat_pivot != null and _diorama == null:
		_boat_pivot.position.y = 0.15 + sin(_time * 1.9) * 0.08
		_boat_pivot.rotation.z = sin(_time * 1.3) * 0.035

	# Swim placeholder fish in the side water cross-section
	for f in _fish_swimmers:
		var node: Node3D = f["node"]
		var speed: float = f["speed"]
		var min_x: float = f["min_x"]
		var max_x: float = f["max_x"]
		node.position.x += speed * delta
		if speed > 0.0 and node.position.x > max_x:
			node.position.x = min_x
		elif speed < 0.0 and node.position.x < min_x:
			node.position.x = max_x

	# Keep cut-away room walls synced with camera facing
	if _office_room != null:
		var in_fishing := camera_rig.mode == DioramaCamera.ViewMode.FISHING
		_office_room.update_for_camera(camera_rig.camera, in_fishing)

	_update_perf_label()


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.24, 0.56, 0.67)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.80, 0.86)
	env.ambient_light_energy = 0.34
	env.fog_enabled = true
	env.fog_light_color = Color(0.22, 0.50, 0.62)
	env.fog_density = 0.011
	world_env.environment = env

	sun_light.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	sun_light.light_energy = 0.72
	sun_light.shadow_enabled = true


func _build_sea() -> void:
	var sea := MeshInstance3D.new()
	sea.name = "SeaSurface"
	var plane := PlaneMesh.new()
	plane.size = Vector2(110.0, 110.0)
	sea.mesh = plane
	sea.position = Vector3(0.0, 0.0, 0.0)

	_sea_mat = StandardMaterial3D.new()
	_sea_mat.albedo_color = Color(0.30, 0.68, 0.78)
	_sea_mat.roughness = 0.22
	if _tex_water_day != null:
		_sea_mat.albedo_texture = _tex_water_day
		_sea_mat.albedo_color = Color(0.78, 0.90, 0.94)
		_sea_mat.uv1_scale = Vector3(14.0, 14.0, 1.0)
	sea.material_override = _sea_mat
	harbor_world.add_child(sea)

	var caustics := MeshInstance3D.new()
	caustics.name = "SeaCaustics"
	var c_plane := PlaneMesh.new()
	c_plane.size = Vector2(96.0, 96.0)
	caustics.mesh = c_plane
	caustics.position = Vector3(0.0, 0.03, 0.0)
	_caustics_mat = StandardMaterial3D.new()
	_caustics_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_caustics_mat.albedo_color = Color(0.86, 0.98, 1.0, 0.18)
	_caustics_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var tex_caustics := _load_tex("water_caustics.png")
	if tex_caustics != null:
		_caustics_mat.albedo_texture = tex_caustics
		_caustics_mat.uv1_scale = Vector3(11.0, 11.0, 1.0)
	caustics.material_override = _caustics_mat
	harbor_world.add_child(caustics)


func _build_pier_and_props() -> void:
	var pier_tex := _load_tex("pier_planks.png")
	var quay_tex := _load_tex("concrete_quay.png")

	# Main pier slab cut out of the sea
	var pier := _make_box("PierSlab", Vector3(11.0, 0.9, 8.6), Vector3(0.0, 0.45, 0.0), _make_mat(pier_tex, Color(0.60, 0.46, 0.34), Vector3(4.0, 3.0, 1.0), 0.86))
	harbor_world.add_child(pier)

	# Concrete quay edge trim
	var quay_edge := _make_box("QuayEdge", Vector3(11.4, 0.3, 9.0), Vector3(0.0, 0.08, 0.0), _make_mat(quay_tex, Color(0.56, 0.58, 0.57), Vector3(4.0, 4.0, 1.0), 0.92))
	harbor_world.add_child(quay_edge)

	# Fishing finger pier extending toward +Z (where the side-view camera looks)
	var finger := _make_box("FishingPier", Vector3(3.2, 0.45, 4.2), Vector3(4.2, 0.58, 5.4), _make_mat(pier_tex, Color(0.58, 0.44, 0.32), Vector3(1.5, 2.0, 1.0), 0.88))
	harbor_world.add_child(finger)

	# Wooden pilings under the pier
	var piling_mat := _make_mat(null, Color(0.28, 0.21, 0.16), Vector3.ONE, 0.9)
	for pos in [
		Vector3(-5.0, -0.8, -3.8), Vector3(5.0, -0.8, -3.8),
		Vector3(-5.0, -0.8, 3.8), Vector3(5.0, -0.8, 3.8),
		Vector3(3.0, -0.8, 7.1), Vector3(5.4, -0.8, 7.1),
	]:
		var piling := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.22
		cyl.bottom_radius = 0.24
		cyl.height = 2.4
		piling.mesh = cyl
		piling.position = pos
		piling.material_override = piling_mat
		harbor_world.add_child(piling)

	# Live catch crates are spawned dynamically by HarborDiorama inside the Cold Store pad

	# Lamp post with warm light
	var post_mat := _make_mat(null, Color(0.17, 0.22, 0.25), Vector3.ONE, 0.55)
	harbor_world.add_child(_make_box("LampPost", Vector3(0.16, 3.2, 0.16), Vector3(4.6, 2.5, 2.6), post_mat))
	var bulb := _make_box("LampBulb", Vector3(0.36, 0.36, 0.36), Vector3(4.6, 4.15, 2.6), _make_mat(null, Color(1.0, 0.88, 0.58), Vector3.ONE, 0.2))
	harbor_world.add_child(bulb)
	_lamp_light = OmniLight3D.new()
	_lamp_light.name = "LampLight"
	_lamp_light.position = Vector3(4.6, 4.0, 2.6)
	_lamp_light.light_color = Color(1.0, 0.82, 0.48)
	_lamp_light.light_energy = 0.0
	_lamp_light.omni_range = 11.0
	harbor_world.add_child(_lamp_light)

	# Owner character placeholder standing at the fishing pier edge
	var angler := Node3D.new()
	angler.name = "OwnerCharacter"
	angler.position = Vector3(4.2, 0.82, 6.6)
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.26
	cap.height = 1.05
	body.mesh = cap
	body.position = Vector3(0.0, 0.55, 0.0)
	_owner_body_mat = _make_mat(null, Color(0.95, 0.72, 0.18), Vector3.ONE, 0.65)
	body.material_override = _owner_body_mat
	angler.add_child(body)

	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.22
	head.mesh = sph
	head.position = Vector3(0.0, 1.24, 0.0)
	head.material_override = _make_mat(null, Color(0.92, 0.76, 0.64), Vector3.ONE, 0.7)
	angler.add_child(head)

	var rod := _make_box("FishingRod", Vector3(0.06, 0.06, 2.2), Vector3(0.24, 1.25, 0.9), _make_mat(null, Color(0.34, 0.22, 0.14), Vector3.ONE, 0.6))
	rod.rotation_degrees = Vector3(18.0, 0.0, 0.0)
	angler.add_child(rod)
	harbor_world.add_child(angler)

	# Low-poly moored boat placeholder at the west berth
	_boat_pivot = Node3D.new()
	_boat_pivot.name = "HarborBoat"
	_boat_pivot.position = Vector3(-3.0, 0.15, 6.2)
	_boat_pivot.add_child(_make_box("Hull", Vector3(4.2, 0.85, 1.85), Vector3(0.0, 0.32, 0.0), _make_mat(null, Color(0.94, 0.91, 0.84), Vector3.ONE, 0.65)))
	_boat_pivot.add_child(_make_box("TrimStripe", Vector3(4.26, 0.22, 1.90), Vector3(0.0, 0.56, 0.0), _make_mat(null, Color(0.95, 0.40, 0.17), Vector3.ONE, 0.55)))
	_boat_pivot.add_child(_make_box("Cabin", Vector3(1.5, 1.15, 1.35), Vector3(-0.55, 1.22, 0.0), _make_mat(null, Color(0.20, 0.44, 0.54), Vector3.ONE, 0.6)))
	harbor_world.add_child(_boat_pivot)


func _build_office_room() -> void:
	_office_room = CutawayRoom.new()
	_office_room.name = "OfficeRoom"
	_office_room.position = Vector3(-1.4, 0.9, -0.7)
	_office_room.floor_texture = _load_tex("office_oak.png")
	_office_room.wall_texture = _load_tex("wall_clapboard.png")
	harbor_world.add_child(_office_room)
	_office_room.hidden_walls_changed.connect(_on_hidden_walls_changed)


func _build_water_cross_section() -> void:
	# Side-on water cut-away positioned below the fishing pier (x centered at 4.2, z at 6.4)
	water_cross_section.position = Vector3(4.2, 0.0, 6.4)
	water_cross_section.visible = false

	var band_specs := [
		["ShallowBand", Vector3(15.0, 2.0, 0.35), Vector3(0.0, -1.0, -0.4), Color(0.22, 0.64, 0.74, 0.92)],
		["MidBand", Vector3(15.0, 2.0, 0.35), Vector3(0.0, -3.0, -0.4), Color(0.11, 0.42, 0.56, 0.95)],
		["DeepBand", Vector3(15.0, 2.2, 0.35), Vector3(0.0, -5.1, -0.4), Color(0.06, 0.22, 0.35, 0.98)],
	]
	for bs in band_specs:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = bs[3]
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		water_cross_section.add_child(_make_box(bs[0], bs[1], bs[2], mat))

	# Depth band divider lines
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.88, 0.97, 1.0, 0.45)
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for y_pos in [0.0, -2.0, -4.0]:
		water_cross_section.add_child(_make_box("BandLine_%s" % str(y_pos), Vector3(15.0, 0.06, 0.08), Vector3(0.0, y_pos, -0.1), line_mat))

	# Placeholder swimming fish silhouettes across the 3 bands
	var fish_defs := [
		[-0.9, 1.4, Color(0.84, 0.93, 0.96), 0.75],
		[-1.4, -1.1, Color(0.84, 0.93, 0.96), 0.65],
		[-2.8, 1.8, Color(0.95, 0.67, 0.32), 0.95],
		[-3.4, -1.5, Color(0.95, 0.67, 0.32), 0.85],
		[-4.9, 1.2, Color(0.95, 0.40, 0.24), 1.20],
	]
	for i in range(fish_defs.size()):
		var fd: Array = fish_defs[i]
		var fish_mat := StandardMaterial3D.new()
		fish_mat.albedo_color = fd[2]
		fish_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var fish := _make_box("Fish_%d" % i, Vector3(fd[3], fd[3] * 0.42, 0.14), Vector3(-5.0 + float(i) * 2.2, fd[0], 0.1), fish_mat)
		water_cross_section.add_child(fish)
		_fish_swimmers.append({
			"node": fish,
			"speed": fd[1],
			"min_x": -6.8,
			"max_x": 6.8,
		})


func _build_diorama_and_hud() -> void:
	_diorama = HarborDiorama.new()
	_diorama.name = "HarborDiorama"
	harbor_world.add_child(_diorama)
	_diorama.setup(sim, _boat_pivot)

	_harbor_hud = HarborHUD.new()
	_harbor_hud.name = "HarborHUD"
	$HUD.add_child(_harbor_hud)
	_harbor_hud.setup(sim)

	# Hide legacy M0 debug bars now that HarborHUD provides the full polished layout
	top_left_panel.visible = false
	bottom_bar.visible = false

	_diorama.object_clicked.connect(func(action: String) -> void: _harbor_hud.open_panel(action))
	_harbor_hud.go_fishing_requested.connect(func() -> void:
		_fishing_is_festival = false
		camera_rig.set_view_mode(DioramaCamera.ViewMode.FISHING)
	)
	_harbor_hud.festival_fishing_requested.connect(func() -> void:
		_fishing_is_festival = true
		camera_rig.set_view_mode(DioramaCamera.ViewMode.FISHING)
	)
	_harbor_hud.day_night_toggled.connect(func() -> void: _apply_day_night(not _is_night))
	_harbor_hud.rotate_requested.connect(func(dir: int) -> void: camera_rig.rotate_step(dir))
	_harbor_hud.zoom_requested.connect(func(dir: int) -> void: camera_rig.step_zoom(dir))


func _build_fishing_session() -> void:
	_fishing_session = FISHING_SCENE.instantiate() as FishingSession
	_fishing_session.name = "FishingSession"
	_fishing_session.visible = false
	$HUD.add_child(_fishing_session)
	_fishing_session.session_completed.connect(_on_fishing_completed)
	_fishing_session.fish_landed.connect(func(_e: Dictionary) -> void:
		if _audio != null:
			_audio.play_sfx("catch")
	)
	sim.sale_completed.connect(func(_r: Dictionary) -> void:
		if _audio != null:
			_audio.play_sfx("coin")
	)
	_fishing_session.return_requested.connect(func() -> void: camera_rig.set_view_mode(DioramaCamera.ViewMode.DIORAMA))


func _on_fishing_completed(result: CatchResult) -> void:
	if sim != null:
		sim.ingest_catch_result(result)
		if _fishing_is_festival:
			_fishing_is_festival = false
			var outcome := sim.submit_festival_result(result)
			if _harbor_hud != null:
				_harbor_hud.show_festival_outcome(outcome)
		sim.tick_day()
	_last_catch_summary = result.summary_text()
	_update_hud()


func _connect_signals() -> void:
	camera_rig.view_mode_changed.connect(_on_view_mode_changed)
	camera_rig.yaw_step_changed.connect(func(_s: int, _y: float) -> void: _update_hud())
	camera_rig.zoom_step_changed.connect(func(_s: int, _o: float) -> void: _update_hud())

	$HUD/BottomBar/HBox/RotateLeftButton.pressed.connect(func() -> void: camera_rig.rotate_step(-1))
	$HUD/BottomBar/HBox/RotateRightButton.pressed.connect(func() -> void: camera_rig.rotate_step(1))
	$HUD/BottomBar/HBox/ZoomInButton.pressed.connect(func() -> void: camera_rig.step_zoom(-1))
	$HUD/BottomBar/HBox/ZoomOutButton.pressed.connect(func() -> void: camera_rig.step_zoom(1))
	view_btn.pressed.connect(func() -> void: camera_rig.toggle_view_mode())
	day_night_btn.pressed.connect(func() -> void: _apply_day_night(not _is_night))


func _on_view_mode_changed(new_mode: DioramaCamera.ViewMode) -> void:
	var in_fishing := new_mode == DioramaCamera.ViewMode.FISHING
	water_cross_section.visible = in_fishing
	fishing_bands_overlay.visible = in_fishing
	if _fishing_session != null:
		_fishing_session.visible = in_fishing
		if in_fishing:
			_fishing_session.start_session({
				"allowed_bands": ["shallow", "mid", "deep"],
				"season": sim.get_season() if sim != null else "spring",
				"location": "festival" if _fishing_is_festival else "boat",
				"duration": 45.0 if _fishing_is_festival else 65.0,
			})
	if _harbor_hud != null:
		_harbor_hud.visible = not in_fishing
	top_left_panel.visible = false
	bottom_bar.visible = false
	view_btn.text = "Back to Harbor (F)" if in_fishing else "Go Fishing (F)"
	_update_hud()


func _on_hidden_walls_changed(_hidden: PackedStringArray) -> void:
	_update_hud()


func _apply_day_night(night: bool) -> void:
	_is_night = night
	var env := world_env.environment
	if night:
		env.background_color = Color(0.05, 0.15, 0.21)
		env.fog_light_color = Color(0.06, 0.17, 0.24)
		env.ambient_light_color = Color(0.28, 0.42, 0.56)
		env.ambient_light_energy = 0.45
		sun_light.light_color = Color(0.62, 0.76, 1.0)
		sun_light.light_energy = 0.42
		if _lamp_light != null:
			_lamp_light.light_energy = 2.6
		if _sea_mat != null and _tex_water_night != null:
			_sea_mat.albedo_texture = _tex_water_night
		day_night_btn.text = "Day Mode (N)"
	else:
		env.background_color = Color(0.20, 0.48, 0.60)
		env.fog_light_color = Color(0.22, 0.50, 0.62)
		env.ambient_light_color = Color(0.70, 0.82, 0.88)
		env.ambient_light_energy = 0.34
		sun_light.light_color = Color(1.0, 0.95, 0.86)
		sun_light.light_energy = 0.72
		if _lamp_light != null:
			_lamp_light.light_energy = 0.0
		if _sea_mat != null and _tex_water_day != null:
			_sea_mat.albedo_texture = _tex_water_day
			_sea_mat.albedo_color = Color(0.78, 0.90, 0.94)
		day_night_btn.text = "Night Mode (N)"
	if _harbor_hud != null:
		_harbor_hud.set_night_label(night)


func _update_hud() -> void:
	if status_label == null:
		return
	var mode_str := "Fishing Side-View" if camera_rig.mode == DioramaCamera.ViewMode.FISHING else "Harbor Diorama"
	var hidden := ", ".join(_office_room.get_hidden_walls()) if _office_room != null else "-"
	var catch_line := ("\nLast haul: " + _last_catch_summary) if _last_catch_summary != "" else ""
	status_label.text = "View: %s  |  Yaw: %d°  |  Zoom: %d/3\nHidden walls: %s%s" % [
		mode_str,
		int(round(camera_rig.get_canonical_yaw_degrees())),
		camera_rig.zoom_index + 1,
		hidden if hidden != "" else "None",
		catch_line,
	]


func _update_perf_label() -> void:
	if perf_label == null:
		return
	perf_label.text = "FPS: %d  |  WASD/Drag: Pan  |  Q/E: Rotate  |  Wheel: Zoom" % Engine.get_frames_per_second()


func _make_box(node_name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	return mi


func _make_mat(tex: Texture2D, color: Color, uv_scale: Vector3, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	if tex != null:
		mat.albedo_texture = tex
		mat.albedo_color = Color.WHITE
		mat.uv1_scale = uv_scale
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return mat


func _load_tex(filename: String) -> Texture2D:
	var path := TEX_DIR + filename
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null

extends Node3D
## M0 Camera Spike scene controller:
## Builds the low-poly harbor diorama, cut-away office room, side water cross-section,
## and wires HUD controls + day/night lighting.

const TEX_DIR := "res://assets/textures/"
const FISHING_SCENE := preload("res://scenes/fishing_3d.tscn")
const M11BenchScript := preload("res://scripts/m11_bench.gd")

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var camera_rig: DioramaCamera = $DioramaCamera
@onready var harbor_world: Node3D = $HarborWorld

# HUD nodes
@onready var top_left_panel: PanelContainer = $HUD/TopLeftPanel
@onready var bottom_bar: PanelContainer = $HUD/BottomBar
@onready var status_label: Label = $HUD/TopLeftPanel/VBox/StatusLabel
@onready var perf_label: Label = $HUD/TopLeftPanel/VBox/PerfLabel
@onready var view_btn: Button = $HUD/BottomBar/HBox/ViewButton
@onready var day_night_btn: Button = $HUD/BottomBar/HBox/DayNightButton

var sim: HarborSim
var _audio: HarborAudio
var _ambience: HarborAmbience
var _office_room: CutawayRoom
var _diorama: HarborDiorama
## Branch harbors visited this session (kept built), and the one on screen.
var _branch_dioramas: Dictionary = {}
var _branch: BranchDiorama
var _harbor_hud: HarborHUD
var _walk: HarborWalk
var _chapter_closed_at: int = -10000
var _fishing: Fishing3D
var _photo: PhotoMode
var _dev_overlay: DevOverlay
var _photo_hidden: Array = [] # what photo mode put away and gives back
var _angler_root: Node3D
var _owner_body_mat: StandardMaterial3D
var _owner_model: Node3D
var _owner_anim: CharacterAnimator
var _rod_pivot: Node3D
var _pier_rod: Node3D
var _pier_rod_tiers: Vector3i = Vector3i.ZERO
var _fishing_line: MeshInstance3D
var _bobber: MeshInstance3D
var _fishing_is_festival: bool = false
var _dev_spot: Dictionary = {} # dev mode: {ground, legend} to fish anywhere
var _fishing_mode: String = "pier"
var _ending_active: bool = false
var _festival_active: bool = false
var _season_dressings: Dictionary = {} # harbor id -> SeasonDressing
var _last_angler_level: int = 1
var _reel_click_timer: float = 0.0
var _hammer_timer: float = 1.4
var _bench: String = ""
var _autosave_session_allowed: bool = false
var _autosave_elapsed: float = 0.0
var _autosave_due: bool = false
var _is_new_game: bool = false
var _is_loaded_game: bool = false
var _last_catch_summary: String = ""
var _pending_post_catch_grades: Array[String] = []
var _handoff_prepared: bool = false
var _sea_mat: ShaderMaterial
var _boat_pivot: Node3D
var _set: HarborSet
var _time_of_day: TimeOfDay
var _weather_vfx: WeatherVFX
var _is_night: bool = false
var _time: float = 0.0
## Benches and tests turn this off to watch a paused harbor's crew at work.
var pause_freezes_world: bool = true
var _world_paused: bool = false
var _staged_load_requested: bool = false
var _load_complete: bool = false
var _warmup_stats: Dictionary = {}

const CHARACTER_SCALE := 1.75
const TIER_REVEAL_TIME := 4.0


func _ready() -> void:
	sim = HarborSim.new(2026)
	_audio = HarborAudio.new()
	_audio.name = "HarborAudio"
	add_child(_audio)
	_ambience = HarborAmbience.new()
	_ambience.name = "HarborAmbience"
	add_child(_ambience)
	SceneRouter.register_host(self)
	var launch_cfg := SceneRouter.take_params()
	_staged_load_requested = bool(launch_cfg.get("_staged_load", false))
	launch_cfg.erase("_staged_load")
	_apply_launch_params(launch_cfg)
	_setup_environment()
	if _staged_load_requested:
		_time_of_day.paused = true
		camera_rig.set_input_locked(true)
		set_process(false)
		set_process_input(false)
		set_process_unhandled_input(false)
		return
	_build_all_sync()


func _build_all_sync() -> void:
	_build_sea()
	_build_pier_and_props()
	_apply_owner_look()
	_build_office_room()
	_build_diorama_and_hud()
	_build_fishing()
	_build_guide()
	_build_walk()
	_build_photo_mode()
	_build_dev_overlay()
	_finalize_harbor_world()
	_load_complete = true
	_start_post_load_routines()


func _finalize_harbor_world() -> void:
	_connect_signals()
	_setup_weather_vfx()
	_setup_seasons()
	_sync_northgate()
	_time_of_day.set_time(sim.calendar.clock)
	_apply_weather_visuals(true)
	_last_angler_level = sim.angler.level()
	_update_ambience(0.0, true)
	_sync_music_state()
	_update_hud()


func _start_post_load_routines() -> void:
	if _bench == "":
		_harbor_hud.set_speed(1)
	if _bench == "fishing":
		_start_bench.call_deferred()
	elif _bench in ["m11", "m11_night"]:
		_start_m11_bench.call_deferred()
	elif _is_new_game:
		_begin_first_day()


func _begin_first_day() -> void:
	_walk.set_on_foot(true, true) # Gunnar explains the keys
	sim.story.begin_new_game.call_deferred(true)


## A new game is saved at once, so a save can be older than its own first scene.
func _is_untouched() -> bool:
	return not sim.story.has_begun() and sim.calendar.total_days == 0


func is_load_complete() -> bool:
	return _load_complete


func get_last_warmup_stats() -> Dictionary:
	return _warmup_stats.duplicate(true)


## Staged multi-frame harbor build + shader warmup driven by SceneRouter behind LoadingScreen (#248, #249).
func run_staged_load(on_progress: Callable = Callable()) -> void:
	if _load_complete:
		if on_progress.is_valid():
			on_progress.call(1.0, "Ready to cast off!")
		return
	var report := func(frac: float, stage: String) -> void:
		if on_progress.is_valid():
			on_progress.call(frac, stage)

	# Stage 1: Sea & harbor set (pier, island, lighthouse, town, horizon).
	report.call(0.08, "Charting the cove...")
	_build_sea()
	_build_pier_and_props()
	await get_tree().process_frame
	if not is_inside_tree():
		return

	# Stage 2: Owner character, office room, and live diorama buildings/boats/navmesh.
	report.call(0.28, "Setting up the buildings...")
	_apply_owner_look()
	_build_office_room()
	_build_diorama()
	await get_tree().process_frame
	if not is_inside_tree():
		return

	# Stage 3: HUD, 3D fishing scene, guide, photo mode, and dev tools.
	report.call(0.46, "Rigging the lines and crew...")
	_build_hud()
	_build_fishing()
	_build_guide()
	_build_walk()
	_build_photo_mode()
	_build_dev_overlay()
	await get_tree().process_frame
	if not is_inside_tree():
		return

	# Stage 4: Signals, weather VFX, seasons, Northgate, ambience, and initial sync.
	report.call(0.60, "Raising the pier and town...")
	_finalize_harbor_world()
	await get_tree().process_frame
	if not is_inside_tree():
		return

	# Stage 5: Camera-visible shader, material, particle, and fishing HUD icon warmup.
	report.call(0.64, "Warming the lanterns and tide...")
	await _run_shader_warmup(func(w_frac: float) -> void:
		report.call(lerpf(0.64, 0.96, clampf(w_frac, 0.0, 1.0)), "Warming the lanterns and tide...")
	)
	if not is_inside_tree():
		return

	_load_complete = true
	_time_of_day.paused = false
	camera_rig.set_input_locked(false)
	set_process(true)
	set_process_input(true)
	set_process_unhandled_input(true)
	_start_post_load_routines()
	report.call(1.0, "Ready to cast off!")


## Runs the camera-visible shader/material/particle/icon warmup and returns stats (also used by tests).
func run_shader_warmup_now() -> Dictionary:
	await _run_shader_warmup(Callable())
	return get_last_warmup_stats()


func _run_shader_warmup(on_step: Callable) -> void:
	if not is_inside_tree() or camera_rig == null or camera_rig.camera == null:
		_warmup_stats = {"materials": 0, "particles": 0, "icons": 0, "frames": 0, "cleaned": true}
		return
	var cam := camera_rig.camera
	var prev_current := cam.current
	cam.current = true
	var rig := Node3D.new()
	rig.name = "ShaderWarmupRig"
	rig.position = Vector3(0.0, 0.0, -2.6)
	cam.add_child(rig)

	var low_fx := Settings.is_low_effects() if Settings != null else false
	var specs := _collect_warmup_specs(low_fx)
	var icon_specs := Fishing3D.warmup_hud_icon_specs()
	var batch_size := 4
	var icon_batch := 4
	var total_batches := maxi(
		int(ceil(float(specs.size()) / float(batch_size))),
		int(ceil(float(icon_specs.size()) / float(icon_batch)))
	)
	var warmed_mats := 0
	var warmed_particles := 0
	var warmed_icons := 0
	var frames_used := 0

	for b in range(maxi(total_batches, 1)):
		var batch_nodes: Array[Node] = []
		var start_i := b * batch_size
		var end_i := mini(start_i + batch_size, specs.size())
		for i in range(start_i, end_i):
			var spec: Dictionary = specs[i]
			var node := _instantiate_warmup_spec(spec, i - start_i)
			if node != null:
				rig.add_child(node)
				batch_nodes.append(node)
				if str(spec.get("kind", "")) == "particles":
					warmed_particles += 1
				else:
					warmed_mats += 1

		var i_start := b * icon_batch
		var i_end := mini(i_start + icon_batch, icon_specs.size())
		for j in range(i_start, i_end):
			var entry: Array = icon_specs[j]
			HudIcons.get_icon(str(entry[0]), entry[1] as Color)
			warmed_icons += 1

		# Let the renderer draw this small batch so OpenGL/WebGL compiles the shader programs.
		await get_tree().process_frame
		frames_used += 1
		for n in batch_nodes:
			if is_instance_valid(n):
				if n.get_parent() != null:
					n.get_parent().remove_child(n)
				n.queue_free()
		if not is_inside_tree():
			return
		if on_step.is_valid():
			on_step.call(float(b + 1) / float(maxi(total_batches, 1)))

	if is_instance_valid(rig):
		if rig.get_parent() != null:
			rig.get_parent().remove_child(rig)
		rig.queue_free()
	await get_tree().process_frame
	if is_instance_valid(cam):
		cam.current = prev_current
	_warmup_stats = {
		"materials": warmed_mats,
		"particles": warmed_particles,
		"icons": warmed_icons,
		"frames": frames_used,
		"cleaned": cam.get_node_or_null("ShaderWarmupRig") == null if is_instance_valid(cam) else true,
	}


func _collect_warmup_specs(low_fx: bool) -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	var tiny_box := BoxMesh.new()
	tiny_box.size = Vector3(0.05, 0.05, 0.05)

	# 1. Core harbor matte, textured, vertex-colored, emissive, glow-palette, and blob materials.
	specs.append({"kind": "mesh", "name": "WarmupMatte", "mesh": tiny_box, "material": HarborArt.mat(HarborArt.TIMBER), "scale": 1.0})
	specs.append({"kind": "mesh", "name": "WarmupBatch", "mesh": tiny_box, "material": HarborArt.shared_batch_material(), "scale": 1.0})
	var clap_tex := _load_tex("wall_clapboard.png")
	if clap_tex != null:
		specs.append({"kind": "mesh", "name": "WarmupTexMat", "mesh": tiny_box, "material": HarborArt.tex_mat(clap_tex, HarborArt.SHED_RED, Vector3(2.0, 1.5, 1.0)), "scale": 1.0})
	specs.append({"kind": "mesh", "name": "WarmupEmissive", "mesh": tiny_box, "material": HarborArt.mat(HarborArt.LANTERN, 0.9, HarborArt.LANTERN), "scale": 1.0})
	specs.append({"kind": "mesh", "name": "WarmupGlowBatch", "mesh": tiny_box, "material": WorldBatch.glow_material(0.6), "scale": 1.0})
	specs.append({"kind": "mesh", "name": "WarmupBlob", "mesh": tiny_box, "material": HarborArt.blob_shadow_material(0.42), "scale": 1.0})

	# 2. Harbor custom shaders (season_land back & double-sided, wind_sway cloth, lighthouse beam, harbor_water).
	var season_shader := load("res://shaders/season_land.gdshader") as Shader
	if season_shader != null:
		var sm_back := ShaderMaterial.new()
		sm_back.shader = season_shader
		specs.append({"kind": "mesh", "name": "WarmupSeasonBack", "mesh": tiny_box, "material": sm_back, "scale": 1.0})
	if _set != null:
		var grass := _set.find_child("GrassTufts", true, false) as GeometryInstance3D
		if grass != null and grass.material_override != null:
			specs.append({"kind": "mesh", "name": "WarmupSeasonDouble", "mesh": tiny_box, "material": grass.material_override, "scale": 1.0})
	specs.append({"kind": "mesh", "name": "WarmupWindSway", "mesh": tiny_box, "material": WorldBatch.cloth_material(), "scale": 1.0})
	var beam_shader := load("res://shaders/light_beam.gdshader") as Shader
	if beam_shader != null:
		var bm := ShaderMaterial.new()
		bm.shader = beam_shader
		bm.set_shader_parameter("strength", 0.2)
		specs.append({"kind": "mesh", "name": "WarmupLightBeam", "mesh": tiny_box, "material": bm, "scale": 1.0})
	if _sea_mat != null:
		specs.append({"kind": "mesh", "name": "WarmupWater", "mesh": tiny_box, "material": _sea_mat, "scale": 1.0})

	# 3. Weather CPUParticles3D (rain streaks, sea spray puff billboard, seasonal drift).
	if _weather_vfx != null:
		var rain_p := _weather_vfx.get_node_or_null("RainParticles") as CPUParticles3D
		if rain_p != null and rain_p.mesh != null:
			specs.append({"kind": "particles", "name": "WarmupRainParticles", "mesh": rain_p.mesh})
		var spray_p := _weather_vfx.get_node_or_null("SprayParticles") as CPUParticles3D
		if spray_p != null and spray_p.mesh != null:
			specs.append({"kind": "particles", "name": "WarmupSprayParticles", "mesh": spray_p.mesh})
		var drift_p := _weather_vfx.get_node_or_null("SeasonDrift") as CPUParticles3D
		if drift_p != null and drift_p.mesh != null:
			specs.append({"kind": "particles", "name": "WarmupDriftParticles", "mesh": drift_p.mesh})
		else:
			var fallback_quad := QuadMesh.new()
			fallback_quad.size = Vector2(0.08, 0.08)
			var fm := StandardMaterial3D.new()
			fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			fm.vertex_color_use_as_albedo = true
			fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fallback_quad.material = fm
			specs.append({"kind": "particles", "name": "WarmupDriftParticles", "mesh": fallback_quad})

	# 4. Fishing essentials (fish_swim, fish_surface, fish_shadow, rod_bend, gull_flap, line, splash, spray, Label3D).
	specs.append_array(FishingView.collect_warmup_specs(low_fx))
	return specs


func _instantiate_warmup_spec(spec: Dictionary, slot_index: int) -> Node3D:
	var offset := Vector3((float(slot_index) - 1.5) * 0.14, 0.0, 0.0)
	match str(spec.get("kind", "mesh")):
		"particles":
			var p := CPUParticles3D.new()
			p.name = str(spec.get("name", "WarmupParticles"))
			p.amount = 2
			p.lifetime = 0.25
			p.preprocess = 0.1
			p.one_shot = false
			p.emitting = true
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			p.mesh = spec.get("mesh") as Mesh
			p.position = offset
			p.scale = Vector3.ONE * 0.15
			return p
		"label3d":
			var l := Label3D.new()
			l.name = str(spec.get("name", "WarmupLabel"))
			l.text = str(spec.get("text", "? !"))
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.no_depth_test = true
			l.font_size = int(spec.get("font_size", 72))
			l.pixel_size = 0.001
			l.outline_size = int(spec.get("outline_size", 14))
			l.position = offset
			return l
		_:
			var mi := MeshInstance3D.new()
			mi.name = str(spec.get("name", "WarmupMesh"))
			mi.mesh = spec.get("mesh") as Mesh
			mi.material_override = spec.get("material") as Material
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = offset
			mi.scale = Vector3.ONE * float(spec.get("scale", 0.05))
			return mi


## Benchmark (#18): open a boat day and let FishingBench play it.
func _start_bench() -> void:
	for i in 120:
		if SceneRouter.go_to("fishing", {"mode": "boat"}):
			break
		await get_tree().process_frame
	await SceneRouter.transition_finished
	var bench := FishingBench.new()
	bench.name = "FishingBench"
	add_child(bench)
	bench.setup(_fishing)


## M11 diorama benchmark (#53): seeds built tier 4 and samples draw calls / fps.
func _start_m11_bench() -> void:
	var bench := M11BenchScript.new()
	bench.name = "M11Bench"
	add_child(bench)
	bench.setup(self, _bench == "m11_night")


## Launch parameters from the main menu (via SceneRouter.go_to("diorama", ...)).
func _apply_launch_params(cfg: Dictionary) -> void:
	if cfg.is_empty():
		return
	if bool(cfg.get("load_save", false)):
		var path := str(cfg.get("load_path", SaveGame.latest_save_path()))
		if sim.load_from_file(path):
			var slot := SaveGame.slot_for_path(path)
			# Autosave and the legacy v1 file keep saving to a manual slot.
			sim.current_slot = slot if slot in SaveGame.SLOTS else SaveGame.first_free_slot()
			var home := SaveGame.home_slot(slot)
			if home != "":
				sim.current_slot = home # the autosave knows whose it is
			_is_loaded_game = true
			_is_new_game = _is_untouched()
	else:
		sim.player_name = str(cfg.get("player_name", "Skipper"))
		sim.player_look = str(cfg.get("player_look", "oilskin"))
		sim.difficulty.begin(str(cfg.get("difficulty", SimDifficulty.CALM)))
		sim.current_slot = str(cfg.get("slot", sim.current_slot))
		_is_new_game = str(cfg.get("bench", "")) == ""
		if _is_new_game:
			sim.places.begin()
		if _is_new_game and cfg.has("slot"):
			sim.save_slot(sim.current_slot) # the menu asked before taking over this slot
	_bench = str(cfg.get("bench", ""))
	# A benchmark run never writes saves.
	_autosave_session_allowed = _bench == ""
	_sync_autosave_enabled()


func _exit_tree() -> void:
	WorldTime.frozen = false
	if Settings != null:
		if Settings.changed.is_connected(_on_settings_changed):
			Settings.changed.disconnect(_on_settings_changed)
		if Settings.changed.is_connected(_on_video_setting_changed):
			Settings.changed.disconnect(_on_video_setting_changed)


func _on_video_setting_changed(key: String, _value: Variant) -> void:
	if key in ["video/glow", "video/shadows", "video/effects_quality"]:
		var env := world_env.environment if world_env != null else null
		HarborArt.apply_environment_quality(env, sun_light, Settings)
	if key in ["video/simple_water", "video/effects_quality"] and _sea_mat != null:
		_sea_mat.set_shader_parameter("simple_water", 1.0 if Settings.is_simple_water() else 0.0)
	if key in ["video/weather_particles", "video/effects_quality"] and _weather_vfx != null:
		_weather_vfx.set_particles_enabled(Settings.is_weather_particles_enabled())
	if key == "video/effects_quality":
		var low := Settings.is_low_effects()
		if _set != null:
			_set.set_low_effects(low)
		if _diorama != null:
			_diorama.set_low_effects(low)
		if _office_room != null:
			_office_room.set_low_effects(low)


func _on_settings_changed(key: String, _value: Variant) -> void:
	if key == "gameplay/autosave_minutes":
		_sync_autosave_enabled()


func _sync_autosave_enabled() -> void:
	if sim == null:
		return
	var mins: int = Settings.get_autosave_minutes() if Settings != null else 5
	sim.autosave_enabled = _autosave_session_allowed and mins > 0
	if mins <= 0:
		_autosave_elapsed = 0.0
		_autosave_due = false


func _can_autosave_now() -> bool:
	if sim == null or not sim.autosave_enabled:
		return false
	if camera_rig == null or camera_rig.mode != DioramaCamera.ViewMode.DIORAMA:
		return false
	if SceneRouter.is_busy():
		return false
	if _ending_active or _festival_active:
		return false
	if _photo != null and _photo.is_open():
		return false
	if _harbor_hud != null and (_harbor_hud.is_modal_open() or _harbor_hud.is_story_playing()):
		return false
	return true


func _tick_periodic_autosave(delta: float) -> void:
	if sim == null or not sim.autosave_enabled:
		return
	var interval_min: int = Settings.get_autosave_minutes() if Settings != null else 5
	if interval_min <= 0:
		_autosave_elapsed = 0.0
		_autosave_due = false
		return
	var interval_sec: float = float(interval_min) * 60.0
	if not _autosave_due:
		_autosave_elapsed += delta
		if _autosave_elapsed >= interval_sec:
			_autosave_due = true
	if _autosave_due and _can_autosave_now():
		_autosave_due = false
		_autosave_elapsed = 0.0
		sim.autosave("periodic")


func _apply_owner_look() -> void:
	if _owner_model == null or sim == null:
		return
	var model_name: String = sim.company.owner_model()
	var parent := _owner_model.get_parent()
	var xform := _owner_model.transform
	_owner_model.queue_free()
	_owner_model = HarborArt.model("mini-characters", model_name, CHARACTER_SCALE)
	_owner_model.transform = xform
	parent.add_child(_owner_model)
	_owner_anim = CharacterAnimator.attach(_owner_model, 17)
	if _owner_anim != null:
		_owner_anim.set_state("HoldRod", true, 0.6)


# --- SceneRouter view host ---

func can_enter_view(view: String) -> bool:
	return _load_complete and view in ["diorama", "fishing"]


func enter_view(view: String, params: Dictionary = {}) -> void:
	match view:
		"fishing":
			_fishing_is_festival = bool(params.get("festival", false))
			_dev_spot = params.get("dev_spot", {}) as Dictionary
			_fishing_mode = "festival" if _fishing_is_festival else str(params.get("mode", "pier"))
			if _fishing_is_festival:
				sim.set_view_harbor(SimHarbor.HOME) # the contest is held in Skarra Cove
			camera_rig.set_view_mode(DioramaCamera.ViewMode.FISHING, Settings.is_reduce_motion())
		"diorama":
			if params.has("harbor"):
				sim.set_view_harbor(str(params["harbor"]))
			camera_rig.set_view_mode(DioramaCamera.ViewMode.DIORAMA, Settings.is_reduce_motion())


## Smooth POV-to-POV camera swoop for in-host diorama <-> fishing switches.
func run_camera_transition(view: String, params: Dictionary = {}) -> void:
	if view == "fishing":
		_fishing_is_festival = bool(params.get("festival", false))
		_dev_spot = params.get("dev_spot", {}) as Dictionary
		_fishing_mode = "festival" if _fishing_is_festival else str(params.get("mode", "pier"))
		if _fishing_is_festival:
			sim.set_view_harbor(SimHarbor.HOME)
		var spot := "boat" if _fishing_mode in ["boat", "trip"] else "pier"
		_clear_hover()
		camera_rig.set_input_locked(true)
		if _harbor_hud != null:
			_harbor_hud.visible = false
		var from_xf := camera_rig.camera.global_transform
		var from_look := camera_rig.current_look_point()
		var from_fov := camera_rig.camera.fov
		var from_fog := camera_rig.fog_shift()
		var to_xf := camera_rig.fishing_handoff_transform(spot)
		var to_look := camera_rig.fishing_handoff_focus(spot)
		var to_fov := FishingView.FOV
		if _fishing != null:
			_pending_post_catch_grades.clear()
			_fishing.hud.set_summary_options("Fish another day", "")
			_fishing.begin(fishing_config(), true)
			_handoff_prepared = true
			to_xf = _fishing.view.get_cam_base()
			to_look = _fishing.view.get_cam_focus()
		for n in [_angler_root, _fishing_line, _bobber]:
			if n != null:
				n.visible = false
		if _walk != null:
			_walk.set_in_handoff(true)
		await camera_rig.glide_pov(from_xf, from_look, from_fov, to_xf, to_look, to_fov, DioramaCamera.FISHING_HANDOFF_TIME, DioramaCamera.HANDOFF_ARC_LIFT, from_fog, 0.0)
		camera_rig.set_view_mode(DioramaCamera.ViewMode.FISHING, true)
		camera_rig.camera.fov = camera_rig.fov_degrees
		camera_rig.set_input_locked(false)
	elif view == "diorama":
		if params.has("harbor"):
			sim.set_view_harbor(str(params["harbor"]))
		_set_harbor_sleeping_for_fishing(false)
		var from_xf := camera_rig.camera.global_transform
		var from_look := camera_rig.current_look_point()
		var from_fov := FishingView.FOV
		if _fishing != null:
			var snap: Dictionary = _fishing.prepare_exit_handoff()
			if not snap.is_empty():
				from_xf = snap["transform"] as Transform3D
				from_look = snap["look"] as Vector3
				from_fov = float(snap["fov"])
		camera_rig.set_input_locked(true)
		camera_rig.snap_to_transform(from_xf, from_fov)
		camera_rig.camera.current = true
		apply_ground_water(null)
		var to_xf := camera_rig.diorama_handoff_transform()
		var to_look := camera_rig.diorama_handoff_focus()
		var to_fov := camera_rig.fov_degrees
		var to_fog := camera_rig.fog_shift_for(camera_rig.get_view_height())
		await camera_rig.glide_pov(from_xf, from_look, from_fov, to_xf, to_look, to_fov, DioramaCamera.FISHING_HANDOFF_TIME, DioramaCamera.HANDOFF_ARC_LIFT, 0.0, to_fog)
		camera_rig.set_view_mode(DioramaCamera.ViewMode.DIORAMA, true)
		camera_rig.set_input_locked(false)


func skip_camera_transition() -> void:
	if camera_rig != null:
		camera_rig.skip_transition()


# --- Harbor switching (M16 #91) ---

## Sails to another harbor behind a short fade. False when that harbor is not
## open, is already on screen, or a transition is running.
func sail_to(harbor_id: String) -> bool:
	if sim.get_harbor(harbor_id) == null or sim.view_harbor().id == harbor_id:
		return false
	return SceneRouter.go_to("diorama", {"harbor": harbor_id})


func get_branch_diorama() -> BranchDiorama:
	return _branch


## Puts the harbor the sim now shows on screen and the others to sleep.
func _on_harbor_switched(harbor_id: String) -> void:
	_diorama.clear_hover()
	if _branch != null:
		_branch.clear_hover()
		_set_awake(_branch, false)
		_branch = null
	var at_home := harbor_id == SimHarbor.HOME
	if not at_home:
		if not _branch_dioramas.has(harbor_id):
			var fresh := BranchDiorama.new()
			fresh.name = "Branch_" + harbor_id
			harbor_world.add_child(fresh)
			fresh.setup(sim, harbor_id, _time_of_day)
			_dress(harbor_id, fresh.scenery)
			fresh.object_clicked.connect(func(action: String) -> void: _harbor_hud.open_panel(action))
			_branch_dioramas[harbor_id] = fresh
		_branch = _branch_dioramas[harbor_id]
		_set_awake(_branch, true)
		_branch.sync_all(false)
	for n: Node3D in [_set, _boat_pivot, _office_room, _diorama]:
		_set_awake(n, at_home)
	if at_home:
		_apply_shore(TimeOfDay.SHORE_MASK_PATH, TimeOfDay.SHORE_BOUNDS, null, null)
		camera_rig.enter_home(sim.get_harbor_tier())
		_harbor_hud.set_view_names({"cove": ["Cove", "wave"], "town": ["Town", "town"], "headland": ["Headland", "lighthouse"]})
		_diorama.sync_all()
	else:
		var scenery := _branch.scenery
		_apply_shore(scenery.shore_mask_path, scenery.shore_bounds, scenery.foam_rect_a, scenery.foam_rect_b)
		camera_rig.enter_branch(scenery.pan_bounds, scenery.landmark, scenery.landmark_zoom, Vector2(BranchSet.FERRY_DOCK.x - 3.0, BranchSet.FERRY_DOCK.z))
		_harbor_hud.set_view_names({"cove": ["Quay", "wave"], "town": [scenery.landmark_name, scenery.landmark_icon], "headland": ["Ferry stage", "boat"]})
	_sync_world_pause(true)
	_sync_season()
	_sync_northgate()
	_apply_weather_visuals(true)


static func _set_awake(node: Node3D, awake: bool) -> void:
	node.visible = awake
	node.process_mode = Node.PROCESS_MODE_INHERIT if awake else Node.PROCESS_MODE_DISABLED


## Shoreline mask and pier foam of the harbor on screen (null = shader default).
func _apply_shore(mask_path: String, bounds: Vector4, rect_a: Variant, rect_b: Variant) -> void:
	var mask := load(mask_path) as Texture2D if ResourceLoader.exists(mask_path) else null
	_sea_mat.set_shader_parameter("shore_mask", mask)
	_sea_mat.set_shader_parameter("shore_bounds", bounds)
	_sea_mat.set_shader_parameter("use_shore_mask", 1.0 if mask != null else 0.0)
	_sea_mat.set_shader_parameter("rect_a", rect_a)
	_sea_mat.set_shader_parameter("rect_b", rect_b)


# --- Pause and the harbor menu (M19 #134, #136) ---

## True while Pause holds the harbor still. Cutscenes and the fishing view run
## on their own time. The first day stops only the clock: nobody could press Pause
## to go on, and the player has to walk.
func is_world_paused() -> bool:
	return pause_freezes_world and _harbor_hud != null and _harbor_hud.visible \
		and _harbor_hud.is_clock_stopped() and not _harbor_hud.get_cutscene_player().is_playing() \
		and not (_harbor_hud.guide != null and _harbor_hud.guide.holds_clock())


## Pause stops everything that moves in the world (#309): crew, boats, sea,
## flags, birds, smoke and weather. The clock and the light follow
## HarborHUD.is_clock_running(); the camera and the HUD keep real time.
func _sync_world_pause(force: bool = false) -> void:
	var paused := is_world_paused()
	if paused == _world_paused and not force:
		return
	_world_paused = paused
	WorldTime.frozen = paused
	WorldTime.freeze_particles(self, paused)
	_set.set_paused(paused)
	_diorama.set_paused(paused)
	if _walk != null:
		_walk.set_paused(paused)
	if _branch != null:
		_branch.set_paused(paused)
	if _owner_anim != null:
		_owner_anim.set_frozen(paused)


## Dialogue, cutscenes and decisions take the keys first.
func _harbor_takes_keys() -> bool:
	return _harbor_hud != null and _harbor_hud.visible and camera_rig.mode == DioramaCamera.ViewMode.DIORAMA \
		and not _harbor_hud.is_story_playing() and not SceneRouter.is_busy()


## Space pauses. It has to look before the GUI does: the last button clicked
## with the mouse still holds an invisible focus and would swallow the key. A
## button reached with Tab shows its focus ring and keeps Space for itself.
## Enter lets go of that invisible focus, so it never clicks a button nobody sees.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not key.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		return
	if not _harbor_takes_keys() or _harbor_hud.is_modal_open():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and (focus is LineEdit or focus.has_focus(true)):
		return
	if key.physical_keycode != KEY_SPACE:
		get_viewport().gui_release_focus() # and goes on to whoever waits for it
		return
	_harbor_hud.toggle_pause()
	get_viewport().set_input_as_handled()


# --- Photo mode (#110) ---

func _build_photo_mode() -> void:
	_photo = PhotoMode.new()
	add_child(_photo)
	_photo.shutter.connect(func() -> void: _audio.play_sfx("click"))
	_photo.closed.connect(_on_photo_closed)
	_harbor_hud.photo_requested.connect(open_photo_mode)
	_harbor_hud.owner_look_changed.connect(_apply_owner_look)
	_fishing.photo_requested.connect(open_photo_mode)
	# The sea and the shutter are heard while the rest of the world stands still.
	for sound: Node in [_audio, _ambience]:
		sound.process_mode = Node.PROCESS_MODE_ALWAYS


func get_photo_mode() -> PhotoMode:
	return _photo


func get_dev_overlay() -> DevOverlay:
	return _dev_overlay


func _build_dev_overlay() -> void:
	if not DevMode.active():
		return
	_dev_overlay = DevOverlay.new()
	add_child(_dev_overlay)
	_dev_overlay.setup(self)


## K, the harbor menu or the catch card. False while something else has the player.
func open_photo_mode() -> bool:
	if _photo.is_open() or SceneRouter.is_busy():
		return false
	var fishing := camera_rig.mode == DioramaCamera.ViewMode.FISHING
	if fishing:
		if _fishing.controller.state != FishingController.State.RESULT:
			return false
	elif not _harbor_takes_keys() or _harbor_hud.is_modal_open():
		return false
	_clear_hover()
	_photo_hidden.clear()
	var photo_layers: Array[Node] = [$HUD, $GuideLayer, _fishing.hud_layer]
	if _dev_overlay != null:
		photo_layers.append(_dev_overlay)
	for layer: Node in photo_layers:
		_hide_for_photo(layer)
	for label in get_tree().get_nodes_in_group(HarborArt.WORLD_LABELS):
		_hide_for_photo(label)
	if fishing:
		_fishing.view.pose_catch(true)
	_photo.open(_catch_shot() if fishing else _harbor_shot(), _time_of_day)
	return true


func _hide_for_photo(node: Node) -> void:
	if bool(node.get("visible")):
		node.set("visible", false)
		_photo_hidden.append(node)


func _on_photo_closed() -> void:
	for node: Variant in _photo_hidden:
		if is_instance_valid(node):
			(node as Node).set("visible", true)
	_photo_hidden.clear()
	_fishing.view.pose_catch(false)
	_refresh_lighthouse()


func _refresh_lighthouse() -> void:
	if _branch != null:
		_branch.scenery.refresh_lighthouse()
	else:
		_set.refresh_lighthouse()


func _harbor_shot() -> Dictionary:
	return {
		"focus": camera_rig.get_pan_current(), "yaw": camera_rig.get_yaw(), "pitch": camera_rig.get_pitch(),
		"height": camera_rig.get_view_height(), "fov": camera_rig.fov_degrees,
		"keep_inside": camera_rig.clamp_pan, "floor": _photo_floor, "moved": _on_photo_moved,
		"place": sim.view_harbor().name, "caption": sim.calendar.get_date_string(),
	}


## In front of the angler: the harbor behind on the pier, open sea on a boat.
func _catch_shot() -> Dictionary:
	var angler := _fishing.view.angler
	var middle := angler.global_position + Vector3(0.0, 0.85, 0.0)
	var facing := rad_to_deg(angler.rotation.y)
	var fish := _fishing.controller.last_entry
	return {
		"focus": middle, "yaw": facing + 14.0, "pitch": -8.0, "height": 2.6, "fov": 34.0,
		"yaw_range": Vector2(facing - 70.0, facing + 70.0), "pitch_range": Vector2(-50.0, -3.0), "height_range": Vector2(1.6, 7.0),
		"keep_inside": func(at: Vector3) -> Vector3: return middle + (at - middle).limit_length(1.2),
		"moved": _on_photo_moved,
		"place": sim.view_harbor().name,
		"caption": Loc.f("%s, %.1f kg", [str(fish.get("species_name", "Unknown fish")), float(fish.get("weight_kg", 0.0))]),
	}


## The lowest a camera may be over this spot.
func _photo_floor(x: float, z: float) -> float:
	var ground := 0.0
	match sim.view_harbor().id:
		SimHarbor.HOME:
			ground = HarborSet.IslandSetScript.height_at(x, z)
		"saltbridge":
			ground = SaltbridgeSet.height_at(x, z)
	return maxf(ground + 1.2, 2.0)


## What usually follows the camera and the hour by itself, but is paused now.
func _on_photo_moved(cam: Camera3D) -> void:
	var fishing := camera_rig.mode == DioramaCamera.ViewMode.FISHING
	if _branch != null:
		_branch.update_cutaways(cam, fishing)
	else:
		_office_room.update_for_camera(cam, fishing)
		_diorama.update_cutaways(cam, fishing)
	for ring in find_children("DistantIslands", "SeaBackdrop", true, false):
		(ring as SeaBackdrop).show_for(cam, fishing and _fishing_mode in ["boat", "trip"])
	_refresh_lighthouse()
	if not fishing:
		_time_of_day.fog_shift = camera_rig.fog_shift_for(_photo.get_view_height())
		_time_of_day.apply()


func _on_main_menu_requested() -> void:
	if not SceneRouter.go_to("menu"):
		_harbor_hud.show_toast("Hold on, the harbor is still busy. Try again.")


func _pick_at(screen_pos: Vector2) -> void:
	if _harbor_hud != null and _harbor_hud.guide != null and _harbor_hud.guide.is_locked():
		var place := _diorama.pick_name(camera_rig.camera, screen_pos) if _branch == null else ""
		if place != "" and _harbor_hud.guide.allows_place(place):
			_walk.go_and_use(place)
		else:
			_harbor_hud.guide.nudge()
		return
	if _branch != null:
		_branch.try_pick_at_screen_pos(camera_rig.camera, screen_pos)
	elif _diorama != null:
		_diorama.try_pick_at_screen_pos(camera_rig.camera, screen_pos)


func _hover_at(screen_pos: Vector2) -> void:
	if _branch != null:
		_branch.update_hover(camera_rig.camera, screen_pos)
	elif _diorama != null:
		_diorama.update_hover(camera_rig.camera, screen_pos)


func _clear_hover() -> void:
	if _branch != null:
		_branch.clear_hover()
	_diorama.clear_hover()


func _unhandled_input(event: InputEvent) -> void:
	# Tab only moves a focus that is already there, so the first press sets it.
	if (event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev")) \
		and _harbor_takes_keys() and get_viewport().gui_get_focus_owner() == null:
		if _harbor_hud.focus_first():
			get_viewport().set_input_as_handled()
		return
	# Behind a modal only Esc does anything (#164).
	if _harbor_hud != null and _harbor_hud.visible and _harbor_hud.is_modal_open() and not event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo \
		and (event as InputEventKey).physical_keycode == KEY_ESCAPE \
		and _harbor_takes_keys():
		# Esc backs out of whatever is open, then opens the harbor menu. The fishing view keeps its own Esc.
		if _harbor_hud.is_modal_open():
			_harbor_hud.back_from_modal() # other modals wait for their answer
		elif _harbor_hud.is_sea_chart_open():
			_harbor_hud.close_sea_chart()
		elif _harbor_hud.get_active_panel() != "":
			_harbor_hud.close_panel()
		else:
			_harbor_hud.open_harbor_menu()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_fishing_view"):
		# F: pick a fishing spot from the harbor; in the fishing view, end the day or go back.
		if camera_rig.mode == DioramaCamera.ViewMode.DIORAMA:
			if _harbor_hud != null:
				if _harbor_hud.guide != null and not _harbor_hud.guide.allows_key(KEY_F):
					_harbor_hud.guide.nudge()
				else:
					_harbor_hud.use_shortcut("fish")
		elif _fishing != null and _fishing.controller.is_running():
			if _harbor_hud != null and _harbor_hud.guide != null and not _harbor_hud.guide.allows_fishing_finish():
				_harbor_hud.guide.nudge()
			else:
				_fishing.controller.finish()
		else:
			SceneRouter.go_to("diorama")
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo \
		and (event as InputEventKey).physical_keycode == KEY_L \
		and camera_rig.mode == DioramaCamera.ViewMode.DIORAMA and _harbor_hud != null:
		# L: the Net Loft; N stays the day/night toggle.
		if _harbor_hud.guide != null and not _harbor_hud.guide.allows_key(KEY_L):
			_harbor_hud.guide.nudge()
		else:
			_harbor_hud.use_shortcut("netloft")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_day_night"):
		if _harbor_hud != null and _harbor_hud.guide != null and not _harbor_hud.guide.allows_key(KEY_N):
			_harbor_hud.guide.nudge()
			get_viewport().set_input_as_handled()
		else:
			_skip_day_night()
	elif event is InputEventKey:
		# K / Z / X / C / J / P / H / M / G / T / B / V / Y / O: harbor shortcuts, only while not in a cutscene or dialogue.
		var key := event as InputEventKey
		var story_busy := _harbor_hud != null and _harbor_hud.is_story_playing()
		if key.pressed and not key.echo and camera_rig.mode == DioramaCamera.ViewMode.DIORAMA and _harbor_hud != null and not story_busy:
			if key.physical_keycode in [KEY_K, KEY_Z, KEY_X, KEY_C, KEY_J, KEY_P, KEY_H, KEY_M, KEY_G, KEY_T, KEY_B, KEY_V, KEY_Y] \
				and _harbor_hud.guide != null and not _harbor_hud.guide.allows_key(key.physical_keycode):
				_harbor_hud.guide.nudge()
				get_viewport().set_input_as_handled()
				return
			if key.physical_keycode == KEY_K:
				open_photo_mode()
				get_viewport().set_input_as_handled()
			elif key.physical_keycode == KEY_Z:
				_harbor_hud.use_shortcut("trip")
				get_viewport().set_input_as_handled()
			elif key.physical_keycode == KEY_X:
				_harbor_hud.use_shortcut("market")
				get_viewport().set_input_as_handled()
			elif key.physical_keycode == KEY_C:
				_harbor_hud.use_shortcut("staff")
				get_viewport().set_input_as_handled()
			elif key.physical_keycode == KEY_J:
				_harbor_hud.show_journal()
				get_viewport().set_input_as_handled()
			elif key.physical_keycode == KEY_P:
				_harbor_hud.show_angler()
				get_viewport().set_input_as_handled()
			elif key.physical_keycode == KEY_H:
				_harbor_hud.use_shortcut("build")
				get_viewport().set_input_as_handled()
			elif key.physical_keycode == KEY_M:
				_harbor_hud.use_shortcut("chart")
				get_viewport().set_input_as_handled()
			elif key.physical_keycode == KEY_G:
				_harbor_hud.open_panel("quests")
				get_viewport().set_input_as_handled()
			elif key.physical_keycode == KEY_T:
				_harbor_hud.use_shortcut("town")
				get_viewport().set_input_as_handled()
			elif key.physical_keycode == KEY_O:
				_harbor_hud.open_panel("map")
				get_viewport().set_input_as_handled()
			elif key.physical_keycode == KEY_Y:
				_harbor_hud.open_panel("calendar")
				get_viewport().set_input_as_handled()
			elif key.physical_keycode == KEY_B:
				_harbor_hud.open_panel("branch")
				get_viewport().set_input_as_handled()
			elif key.physical_keycode == KEY_V:
				_harbor_hud.sail_to_next_harbor()
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and camera_rig.mode == DioramaCamera.ViewMode.DIORAMA:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_pick_at(mb.position)
	elif event is InputEventMouseMotion and camera_rig.mode == DioramaCamera.ViewMode.DIORAMA:
		_hover_at((event as InputEventMouseMotion).position)


func _process(delta: float) -> void:
	_sync_world_pause()
	_sync_angler()
	_time += WorldTime.scaled(delta)
	_time_of_day.paused = not _harbor_hud.is_clock_running()
	_time_of_day.fog_shift = camera_rig.fog_shift()
	_time_of_day.cycle_seconds = _harbor_hud.day_seconds()
	if _time_of_day.running: # a cutscene borrows the light
		sim.calendar.clock = _time_of_day.time

	# Keep the water foam wrapped around the (moving) boat hull
	if _branch != null:
		var hull := _branch.get_foam_boat_position()
		_sea_mat.set_shader_parameter("boat", Vector4(hull.x, hull.z, 1.7, 1.0))
	elif _sea_mat != null and _boat_pivot != null:
		_sea_mat.set_shader_parameter("boat", Vector4(_boat_pivot.position.x, _boat_pivot.position.z, 1.7, 1.0))
	_update_fishing_line()
	if _harbor_hud != null and _time_of_day != null:
		_harbor_hud.set_clock(_time_of_day.get_clock_string(), _time_of_day.is_night())

	# Boat bobbing & departure/return are driven by HarborDiorama once attached
	if _boat_pivot != null and _diorama == null:
		_boat_pivot.position.y = 0.15 + sin(_time * 1.9) * 0.08
		_boat_pivot.rotation.z = sin(_time * 1.3) * 0.035

	# Keep cut-away room walls synced with camera facing
	if _office_room != null:
		var in_fishing := camera_rig.mode == DioramaCamera.ViewMode.FISHING
		if _branch != null:
			_branch.update_cutaways(camera_rig.camera, in_fishing)
		else:
			_office_room.update_for_camera(camera_rig.camera, in_fishing)
		if _diorama != null and _branch == null:
			_diorama.update_cutaways(camera_rig.camera, in_fishing)

	_update_ambience(delta, false)
	_update_audio_loops(delta)
	_tick_periodic_autosave(delta)
	_update_perf_label()


func _setup_environment() -> void:
	world_env.environment = HarborArt.create_harbor_environment(Settings)
	HarborArt.configure_harbor_sun(sun_light, Settings)
	Settings.changed.connect(_on_video_setting_changed)

	_time_of_day = TimeOfDay.new()
	_time_of_day.name = "TimeOfDay"
	add_child(_time_of_day)


func _build_sea() -> void:
	var sea := MeshInstance3D.new()
	sea.name = "SeaSurface"
	var plane := PlaneMesh.new()
	plane.size = Vector2(220.0, 220.0)
	plane.subdivide_width = 24
	plane.subdivide_depth = 24
	sea.mesh = plane
	sea.position = Vector3(0.0, 0.0, 0.0)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea.layers = 2 # interior room lights exclude this layer (saves full-screen light passes)
	_sea_mat = ShaderMaterial.new()
	_sea_mat.shader = load("res://shaders/harbor_water.gdshader")
	_sea_mat.set_shader_parameter("simple_water", 1.0 if Settings.is_simple_water() else 0.0)
	sea.material_override = _sea_mat
	harbor_world.add_child(sea)
	_time_of_day.setup(sun_light, world_env.environment, _sea_mat)
	_time_of_day.phase_changed.connect(func(night: bool) -> void:
		if _photo != null and _photo.is_open(): # a borrowed hour
			return
		_is_night = night
		if _harbor_hud != null:
			_harbor_hud.set_night_label(night)
		_sync_music_state()
	)


func _build_pier_and_props() -> void:
	_set = HarborSet.new()
	_set.name = "HarborSet"
	harbor_world.add_child(_set)
	_set.build(_time_of_day)
	_set.gull_stole_fish.connect(func(pos: Vector3) -> void:
		if _audio != null and camera_rig.mode == DioramaCamera.ViewMode.DIORAMA:
			_audio.play_sfx("gull_squawk", 0.08)
		HarborArt.popup(harbor_world, pos + Vector3(0.0, 0.9, 0.0), "Squawk!", Color(1.0, 0.94, 0.72))
	)

	# Owner character fishing from the end of the finger pier
	var angler := Node3D.new()
	angler.name = "OwnerCharacter"
	angler.position = Vector3(4.2, HarborSet.FINGER_Y, 6.6)
	harbor_world.add_child(angler)
	_angler_root = angler
	_owner_model = HarborArt.model("mini-characters", "character-worker", CHARACTER_SCALE)
	_owner_model.rotation.y = 0.0
	angler.add_child(_owner_model)
	angler.add_child(HarborArt.blob_shadow(0.45, 0.42))
	_owner_anim = CharacterAnimator.attach(_owner_model, 17)
	if _owner_anim != null:
		_owner_anim.set_state("HoldRod", true, 0.6)
	# Rod + line
	var rod_pivot := Node3D.new()
	rod_pivot.name = "RodPivot"
	rod_pivot.position = Vector3(0.2, 0.62, 0.18)
	rod_pivot.rotation_degrees = Vector3(40.0, 0.0, 0.0)
	angler.add_child(rod_pivot)
	_rod_pivot = rod_pivot
	var line_mat := StandardMaterial3D.new()
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_mat.albedo_color = RodModel.line_color(1)
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fishing_line = HarborArt.box("Line", Vector3(0.012, 1.0, 0.012), Vector3.ZERO, line_mat)
	_fishing_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	harbor_world.add_child(_fishing_line)
	_refresh_pier_rod()
	_bobber = HarborArt.cylinder("Bobber", 0.07, 0.12, Vector3(4.3, 0.05, 9.0), HarborArt.mat(Color(0.95, 0.3, 0.2), 0.5), 8)
	_bobber.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	harbor_world.add_child(_bobber)
	_owner_body_mat = null

	# Fishing boat (Kenney CC0) moored at the west berth; HarborDiorama moves this pivot.
	_boat_pivot = Node3D.new()
	_boat_pivot.name = "HarborBoat"
	_boat_pivot.position = Vector3(-3.0, 0.15, 6.2)
	harbor_world.add_child(_boat_pivot)
	var boat := HarborArt.model("watercraft-kit", "boat-fishing-small", 1.15)
	boat.name = "BoatModel"
	boat.rotation.y = PI * 0.5
	boat.position = Vector3(0.0, -0.32, 0.0)
	_boat_pivot.add_child(boat)


func _build_office_room() -> void:
	var pos := Vector3(-1.4, 0.9, -0.7)
	var rot := 0.0
	var kind := "office"
	if sim != null:
		var plot: Dictionary = sim.get_plot("a")
		if not plot.is_empty():
			var raw_pos: Variant = plot.get("position", [])
			if typeof(raw_pos) == TYPE_ARRAY and (raw_pos as Array).size() >= 3:
				var arr := raw_pos as Array
				pos = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
			rot = float(plot.get("rotation", 0.0))
			var info: Dictionary = sim.get_building_info(str(plot.get("building_id", "office")))
			if not info.is_empty() and str(info.get("room_kind", "")) != "":
				kind = str(info.get("room_kind", "office"))
	_office_room = CutawayRoom.new()
	_office_room.name = "OfficeRoom"
	_office_room.time_of_day = _time_of_day
	_office_room.room_kind = kind
	_office_room.position = pos
	_office_room.rotation.y = rot
	_office_room.floor_texture = _load_tex("office_oak.png")
	_office_room.wall_texture = _load_tex("wall_clapboard.png")
	harbor_world.add_child(_office_room)
	_office_room.hidden_walls_changed.connect(_on_hidden_walls_changed)


func _build_diorama_and_hud() -> void:
	_build_diorama()
	_build_hud()


func _build_diorama() -> void:
	_diorama = HarborDiorama.new()
	_diorama.name = "HarborDiorama"
	harbor_world.add_child(_diorama)
	_diorama.office_room = _office_room
	_diorama.setup(sim, _boat_pivot, _time_of_day)


func _build_hud() -> void:
	_harbor_hud = HarborHUD.new()
	_harbor_hud.name = "HarborHUD"
	$HUD.add_child(_harbor_hud)
	_harbor_hud.setup(sim)
	_harbor_hud.attach_cutscene_rig(camera_rig, func() -> Node: return _owner_model, _time_of_day)

	# Hide legacy M0 debug bars now that HarborHUD provides the full polished layout
	top_left_panel.visible = false
	bottom_bar.visible = false

	_diorama.object_clicked.connect(func(action: String) -> void: _harbor_hud.visit_panel(action))
	_harbor_hud.go_fishing_requested.connect(func(mode: String) -> void: SceneRouter.go_to("fishing", {"festival": false, "mode": mode}))
	_harbor_hud.get_modal().festival_put_off.connect(func() -> void:
		_festival_active = false
		_sync_music_state()
	)
	_harbor_hud.get_modal().oar_sound.connect(func(sfx: String) -> void: _audio.play_sfx(sfx, 0.08, -4.0))
	_harbor_hud.festival_fishing_requested.connect(func() -> void: SceneRouter.go_to("fishing", {"festival": true}))
	_harbor_hud.day_night_toggled.connect(_skip_day_night)
	_time_of_day.midnight_passed.connect(_harbor_hud.advance_day)
	_time_of_day.auction_bell_rung.connect(_on_auction_bell_rung)
	_harbor_hud.rotate_requested.connect(func(dir: int) -> void: camera_rig.rotate_step(dir))
	_harbor_hud.zoom_requested.connect(func(dir: int) -> void: camera_rig.step_zoom(dir))
	_harbor_hud.bookmark_requested.connect(func(bookmark: String) -> void: camera_rig.jump_to_bookmark(bookmark))
	# M11: camera tier bounds + reveal focus, and the HUD reveal signal.
	camera_rig.set_tier(sim.get_harbor_tier(), true)
	sim.upgrades_changed.connect(_sync_camera_tier)
	sim.upgrades_changed.connect(_refresh_pier_rod)
	_refresh_pier_rod()
	sim.harbor_tier_completed.connect(_on_harbor_tier_completed)
	sim.harbor_switched.connect(_on_harbor_switched)
	sim.branch_tier_completed.connect(func(_id: String, _info: Dictionary) -> void: camera_rig.jump_to_bookmark("cove"))
	_harbor_hud.sail_requested.connect(sail_to)
	_harbor_hud.main_menu_requested.connect(_on_main_menu_requested)
	_harbor_hud.tier_reveal_requested.connect(_on_tier_reveal_requested)
	_harbor_hud.new_game_plus_requested.connect(_on_new_game_plus_requested)
	_harbor_hud.modal_open_changed.connect(func(open: bool) -> void:
		camera_rig.set_input_locked(open)
		_clear_hover()
	)
	_harbor_hud.quest_celebrated.connect(_on_quest_celebrated)
	_harbor_hud.cafe_changed.connect(_on_cafe_changed)
	_harbor_hud.harbor_loaded.connect(_on_harbor_loaded)
	if _is_loaded_game:
		_harbor_hud.mark_saved()
		_harbor_hud.get_modal().resume_event()


func _on_auction_bell_rung() -> void:
	if sim == null or camera_rig.mode != DioramaCamera.ViewMode.DIORAMA:
		return
	if _harbor_hud != null and _harbor_hud.is_story_playing():
		return
	var at_risk := 0
	var total_crates := sim.cold_store.size()
	for c: Dictionary in sim.cold_store:
		if int(c.get("days_until_spoil", 99)) <= 1 or str(c.get("grade", "")) == "D":
			at_risk += 1
	var ferry_count := 0
	if sim.freight != null:
		for sh: Dictionary in sim.freight.shipments:
			if str(sh.get("from", "")) == sim.view_harbor().id:
				ferry_count += 1
	if total_crates <= 0 and ferry_count <= 0:
		return
	if _audio != null:
		_audio.play_sfx("bell", 0.02, -2.0)
	if _harbor_hud != null:
		_harbor_hud.show_auction_bell_cue(at_risk, total_crates, ferry_count)
	if at_risk > 0 and _set != null and sim.is_home_view():
		_set.trigger_gull_steal(true)


func _on_quest_celebrated(quest: Dictionary) -> void:
	if str(quest.get("type", "")) == "story":
		if Time.get_ticks_msec() - _chapter_closed_at > 4000: # the chapter has its own fanfare
			_play_stinger("quest_complete")
	else:
		_audio.play_sfx("coin_bag")


func _on_cafe_changed(tier: String) -> void:
	_sync_music_state()
	if tier != "":
		_play_stinger("dish_rough" if tier == "rough" else "dish_done")


## A save loaded from the pause menu: what _ready does after the main menu.
func _on_harbor_loaded() -> void:
	_apply_owner_look()
	_time_of_day.set_time(sim.calendar.clock)
	_last_angler_level = sim.angler.level()
	_festival_active = false
	_ending_active = false
	_sync_season()
	_sync_northgate()
	_apply_weather_visuals(true)
	_sync_camera_tier()
	_sync_music_state()
	_sync_world_pause(true)
	_walk.on_loaded()
	if _is_untouched():
		_begin_first_day()


## Gunnar's first day and tips, above both the harbor and the fishing HUD.
func _build_guide() -> void:
	var layer := CanvasLayer.new()
	layer.name = "GuideLayer"
	layer.layer = 6
	add_child(layer)
	var guide := HarborGuide.new()
	layer.add_child(guide)
	guide.setup(sim, _harbor_hud, _fishing, camera_rig, _diorama)


## The player on foot and the townsfolk (#306).
func _build_walk() -> void:
	_walk = HarborWalk.new()
	add_child(_walk)
	_walk.setup(sim, _harbor_hud, camera_rig, _diorama, _time_of_day, harbor_world, _set.get_town_set())
	_walk.festival.track_changed.connect(_sync_music_state)
	_harbor_hud.set_map_guide(MapGuide.new(_walk, get_branch_diorama))


func get_walk() -> HarborWalk:
	return _walk


## The posed angler on the finger pier is you, seen from above. On foot you are somewhere else.
func _sync_angler() -> void:
	var shown := camera_rig.mode == DioramaCamera.ViewMode.DIORAMA and not (_walk != null and (_walk.is_walking() or _walk.stage.has_actor("owner")))
	if _angler_root == null or _angler_root.visible == shown:
		return
	for n: Node3D in [_angler_root, _fishing_line, _bobber]:
		if n != null:
			n.visible = shown


func _build_fishing() -> void:
	_fishing = FISHING_SCENE.instantiate() as Fishing3D
	_fishing.name = "Fishing3D"
	harbor_world.add_child(_fishing)
	_fishing.hud.set_appraiser(func(e: Dictionary) -> float: return sim.market.appraise(e))
	_fishing.session_completed.connect(_on_fishing_completed)
	_fishing.fish_landed.connect(func(e: Dictionary) -> void:
		if _audio != null:
			_audio.play_sfx("splash", 0.08)
			_audio.play_sfx("legend" if bool(e.get("is_legendary", false)) else "catch")
		if bool(e.get("is_legendary", false)):
			_play_stinger("legendary")
		elif bool(e.get("is_first", false)):
			_play_stinger("first_catch")
		elif bool(e.get("is_record", false)):
			_play_stinger("record")
	)
	_fishing.sfx_requested.connect(func(sfx_name: String, jitter: float, volume_db: float) -> void:
		if _audio != null:
			_audio.play_sfx(sfx_name, jitter, volume_db)
	)
	_fishing.controller.cast_released.connect(func(_f: Vector3, _t: Vector3, _p: float) -> void:
		if _audio != null:
			_audio.play_sfx("cast", 0.05)
	)
	_fishing.controller.cast_landed.connect(func(_at: Vector3, _sp: int) -> void:
		if _audio != null:
			_audio.play_sfx("splash", 0.08)
	)
	_fishing.controller.fish_landed.connect(func(e: Dictionary) -> void:
		if _audio != null:
			_audio.play_sfx("gaff" if float(e.get("weight_kg", 0.0)) >= 4.0 else "net", 0.05)
	)
	_fishing.controller.fish_lost.connect(func(_reason: String) -> void:
		if _audio != null:
			_audio.play_sfx("snap", 0.05)
	)
	_fishing.controller.state_changed.connect(func(_st: int) -> void:
		_sync_music_state()
	)
	_fishing.controller.fish_hooked.connect(func(a: FishAgent, _f: FishFight) -> void:
		if a != null and SpeciesDB.is_legendary(a.species):
			if _audio != null:
				_audio.play_sfx("legend")
			_play_stinger("legendary")
	)
	sim.legend_spotted.connect(func(_leg: Dictionary) -> void:
		_play_stinger("legendary")
	)
	sim.chapter_changed.connect(func(ch: String) -> void:
		_sync_northgate()
		if ch != "" and ch != "prologue":
			_chapter_closed_at = Time.get_ticks_msec()
			_play_stinger("chapter_complete")
	)
	sim.crew_level_up.connect(func(_info: Dictionary) -> void:
		_play_stinger("level_up")
	)
	sim.festival_ready.connect(func(_rivals: Array[Dictionary]) -> void:
		_festival_active = true # until the contest is over or put off
		if _audio != null:
			_audio.play_sfx("crowd")
		_sync_music_state()
	)
	sim.ending_triggered.connect(func(_r: Dictionary) -> void:
		_ending_active = true
		_sync_northgate()
		if _audio != null:
			_audio.play_sfx("ending")
		_sync_music_state()
	)
	_fishing.controller.bite.connect(func(_a: FishAgent) -> void:
		if _audio != null:
			_audio.play_sfx("bite")
	)
	sim.sale_completed.connect(func(_r: Dictionary) -> void:
		if _audio != null:
			_audio.play_sfx("coin")
			_audio.play_sfx("coin_bag", 0.06, -4.0)
	)
	if _harbor_hud != null:
		_harbor_hud.get_dialogue_box().voice.connect(_audio.play_voice)
	var cp := _harbor_hud.get_cutscene_player() if _harbor_hud != null else null
	if cp != null:
		cp.cutscene_started.connect(func(_id: String) -> void: _sync_music_state())
		cp.cutscene_finished.connect(func(_id: String) -> void: _sync_music_state())
		cp.sound_wanted.connect(func(sfx: String) -> void: _audio.play_sfx(sfx, 0.04, -3.0))
	_fishing.again_requested.connect(func() -> void:
		if _fishing_mode == "festival":
			SceneRouter.go_to("diorama")
		elif _fishing_mode == "trip" and (sim == null or not sim.needs_owner_sea_day()):
			SceneRouter.go_to("diorama") # the boat has landed
		else:
			_start_fishing()
	)
	_fishing.exit_requested.connect(func() -> void: SceneRouter.go_to("diorama"))


## Session config for the hand-fishing scene: gear, tackle, perks and the
## boat parts all reach the fight (M10).
func fishing_config() -> Dictionary:
	var mode := _fishing_mode
	var ground := "harbor_shallows"
	var bands: Array = ["shallow"]
	var trip_info: Dictionary = {}
	if mode == "trip":
		trip_info = sim.owner_sea_day_info() if sim != null and sim.needs_owner_sea_day() else {}
		if trip_info.is_empty():
			mode = "boat" # no sea day due (e.g. the trip already landed): plain boat day
		else:
			ground = str(trip_info["ground_id"])
			bands = (trip_info["bands"] as Array).duplicate()
	var parts := {}
	var gear_stats := {}
	var perks := {}
	var tackle_box := {}
	var records := {}
	var discovered := {}
	var unlocked: Array[String] = []
	if sim != null:
		parts = sim.fleet.part_stats()
		gear_stats = sim.gear.stats()
		gear_stats["fish_hp"] = sim.difficulty.factor("fish_hp")
		gear_stats["band_mult"] = sim.difficulty.factor("green_band")
		perks = sim.angler.effects()
		tackle_box = {
			"stock": sim.tackle.stock.duplicate(true),
			"wear": sim.tackle.wear.duplicate(true),
			"bait_cut": sim.tackle.bait_cut,
			"bait_live": sim.tackle.bait_live,
		}
		for sp_id in sim.inventory.species_records.keys():
			records[sp_id] = sim.inventory.get_record_weight(str(sp_id))
		discovered = sim.inventory.discovered_species.duplicate()
		unlocked = sim.company.unlocked_lures.duplicate()
	var at_branch := sim != null and not sim.is_home_view() and mode in ["pier", "boat"]
	if sim != null and mode in ["pier", "boat"]:
		var waters := sim.fleet.hand_waters(mode)
		ground = str(waters["ground"])
		bands = waters["bands"]
	elif sim != null:
		bands = sim.fleet.reachable_bands(bands)
	if not _dev_spot.is_empty():
		ground = str(_dev_spot["ground"])
		bands = (sim.fleet.grounds_by_id[ground]["bands"] as Array).duplicate()
	var spot := "boat" if mode in ["boat", "trip"] else "pier"
	var boat_parts := spot == "boat"
	var duration := 60.0 if mode == "festival" else 120.0
	var weather_tag := "fair"
	var weather_wind := Vector2(0.5, 0.0)
	var weather_rock := 1.0
	var weather_likes := {}
	var weather_dislikes := {}
	var eco_size := 1.0
	var eco_rare := 1.0
	var absent_sp: Array[String] = []
	if sim != null and sim.weather != null:
		weather_tag = sim.weather.catch_weather_tag()
		weather_wind = sim.weather.get_wind_vector(0)
		weather_rock = sim.weather.get_rocking_mult()
		weather_likes = sim.weather.species_likes
		weather_dislikes = sim.weather.species_dislikes
		if mode != "festival":
			duration *= sim.weather.get_day_length_mult()
	if sim != null and sim.ecology != null:
		eco_size = sim.ecology.get_size_mult(ground)
		eco_rare = sim.ecology.get_rare_spawn_mult(ground)
		for st: Dictionary in sim.ecology.get_ground_stocks(ground):
			if bool(st.get("absent", false)):
				absent_sp.append(str(st.get("species_id", "")))
	if boat_parts and sim != null:
		duration += float(parts.get("time_bonus", 0.0))
	var legend := {}
	var spawn_legend_id := ""
	var legend_phases: Array = []
	var tod := "dawn" if (_time_of_day != null and _time_of_day.time < 0.08) else ("night" if _is_night else "day")
	if sim != null:
		var match_leg := sim.story.matching_legend_for({
			"debug_legend_id": str(_dev_spot.get("legend", "")),
			"ground": ground,
			"season": sim.get_season(),
			"weather": weather_tag,
			"night": _is_night,
			"time_of_day": tod,
		})
		if not match_leg.is_empty():
			spawn_legend_id = str(match_leg.get("id", ""))
			legend_phases = match_leg.get("phases", []) as Array
			legend = {
				"species_id": spawn_legend_id,
				"name": str(match_leg.get("name", "")),
				"hint": str(match_leg.get("clue", "")),
				"band": str(match_leg.get("band", "deep")),
			}
			sim.legend_spotted.emit(match_leg)
		elif bool(perks.get("legend_clues", false)):
			legend = _legend_clue_for(ground, bands)
	var water := sim.today.water() if sim != null and sim.is_home_view() else {}
	var cfg := {
		"shoal_species": str(water.get("species", "")),
		"shoal_boost": float(water.get("boost", 1.0)),
		"day_luck": float(water.get("luck", 1.0)),
		"mode": "boat" if mode == "trip" else mode,
		"spot": spot,
		"bands": bands,
		"ground": ground,
		"max_depth": float(FishingLure.BAND_BOTTOM.get(str(bands.back()), 2.0)),
		"unlocked_lures": unlocked,
		"lures": sim.tackle.available_lures() if sim != null else [],
		"gear": gear_stats,
		"perks": perks,
		"tackle": tackle_box,
		"season": sim.get_season() if sim != null else "spring",
		"duration": duration,
		"wind": weather_wind,
		"weather": weather_tag,
		"weather_likes": weather_likes,
		"weather_dislikes": weather_dislikes,
		"ecology_size_mult": eco_size,
		"ecology_rare_mult": eco_rare,
		"absent_species": absent_sp,
		"records": records,
		"discovered": discovered,
		"sonar_tier": int(parts.get("sonar_tier", 1)) if boat_parts else 0,
		"ice_box_tier": int(parts.get("ice_box_tier", 0)) if boat_parts else 0,
		"part_tiers": BoatModel.fleet_tiers(sim.fleet) if sim != null and boat_parts else {},
		"rocking": clampf(float(parts.get("rocking", 1.0)) * weather_rock, 0.2, 2.0) if boat_parts else 1.0,
		"winch": bool(parts.get("winch", false)) and boat_parts,
		"landing_bonus": float(parts.get("landing_bonus", 0.0)) if boat_parts else 0.0,
		"live_well": bool(parts.get("live_well", false)) and boat_parts,
		"lights": bool(parts.get("lights", false)) and boat_parts,
		"night": _is_night,
		"time_of_day": tod,
		"legend_clue": legend,
		"spawn_legend_id": spawn_legend_id,
		"legend_phases": legend_phases,
		"look": sim.company.owner_model() if sim != null else "character-worker",
	}
	if at_branch or not _dev_spot.is_empty():
		cfg["title"] = Loc.f("%s: %s", [sim.view_harbor().name, str((sim.fleet.grounds_by_id[ground] as Dictionary)["name"])])
		cfg["location"] = ground
	if not trip_info.is_empty():
		cfg["title"] = Loc.f("%s (sea day %d/%d)", [trip_info["ground_name"], int(trip_info["day"]), int(trip_info["total_days"])])
		cfg["location"] = trip_info["ground_id"]
		cfg["net_helpers"] = int(trip_info["deckhands"])
	return cfg


## The Instinct branch's Legend Seeker clue: a legendary that lives in this
## ground, season and band, with Solveig's hint.
func _legend_clue_for(ground_id: String, bands: Array) -> Dictionary:
	if sim == null:
		return {}
	var season := sim.get_season()
	for sp in sim.species_db.all_species():
		if not SpeciesDB.is_legendary(sp):
			continue
		var grounds: Array = sp.get("grounds", [])
		if not grounds.is_empty() and not grounds.has(ground_id):
			continue
		var seasons: Array = sp.get("seasons", [])
		if not seasons.is_empty() and not seasons.has(season):
			continue
		var band := str(sp.get("depth_band", "deep"))
		if not bands.is_empty() and not bands.has(band):
			continue
		return {
			"species_id": str(sp.get("id", "")),
			"name": str(sp.get("name", "")),
			"hint": str(sp.get("hint", "")),
			"band": band,
		}
	return {}


func _start_fishing() -> void:
	if _fishing == null:
		return
	_pending_post_catch_grades.clear()
	_fishing.hud.set_summary_options("Fish another day", "")
	_fishing.begin(fishing_config())
	apply_ground_water(_fishing.view.get_backdrop())


func _on_fishing_completed(result: CatchResult) -> void:
	if sim != null:
		# Wear, lost lures and bait leave the box whatever happens to the haul.
		sim.tackle.apply_session(result)
		_fishing.hud.set_summary_advice(sim.gear.advice(result))
		# A sea day on an owner trip: the fish stay in the hold until the boat lands.
		var at_sea := _fishing_mode == "trip" and sim.record_owner_sea_day(result)
		if not at_sea:
			sim.ingest_catch_result(result)
			var landed_grades: Array[String] = []
			for raw_c: Variant in result.catches:
				var entry: Dictionary = raw_c as Dictionary
				if not bool(entry.get("released", false)):
					landed_grades.append(str(entry.get("grade", "B")))
			if not landed_grades.is_empty():
				_pending_post_catch_grades = landed_grades
		if _fishing_is_festival:
			_fishing_is_festival = false
			_festival_active = false
			var outcome := sim.submit_festival_result(result)
			if _harbor_hud != null:
				_harbor_hud.show_festival_outcome(outcome)
			if _audio != null:
				_audio.play_sfx("crowd")
		var new_lv := sim.angler.level()
		if new_lv > _last_angler_level:
			_last_angler_level = new_lv
			_play_stinger("level_up")
		sim.tick_day()
		if at_sea and _fishing != null:
			if sim.needs_owner_sea_day():
				var info := sim.owner_sea_day_info()
				_fishing.hud.set_summary_options(Loc.f("Next sea day (%d/%d)", [int(info["day"]), int(info["total_days"])]),
					"Iced in the hold: it lands with the boat.")
			else:
				_fishing.hud.set_summary_options("", "The boat is home: the whole trip's catch is in the cold store.")
	_last_catch_summary = result.summary_text()
	_update_hud()


func _connect_signals() -> void:
	camera_rig.view_mode_changed.connect(_on_view_mode_changed)
	camera_rig.yaw_step_changed.connect(func(_s: int, _y: float) -> void: _update_hud())
	camera_rig.zoom_step_changed.connect(func(_s: int, _o: float) -> void: _update_hud())
	if Settings != null and not Settings.changed.is_connected(_on_settings_changed):
		Settings.changed.connect(_on_settings_changed)
	if sim != null:
		sim.game_saved.connect(func(_slot: String, _reason: String) -> void:
			_autosave_elapsed = 0.0
			_autosave_due = false
		)
		sim.journal_reward_claimed.connect(_on_journal_reward)
		sim.weather_changed.connect(func(_info: Dictionary) -> void: _apply_weather_visuals(false))
		sim.day_advanced.connect(func(_info: Dictionary) -> void:
			_sync_season()
			_sync_northgate()
			_apply_weather_visuals(false))

	$HUD/BottomBar/HBox/RotateLeftButton.pressed.connect(func() -> void: camera_rig.rotate_step(-1))
	$HUD/BottomBar/HBox/RotateRightButton.pressed.connect(func() -> void: camera_rig.rotate_step(1))
	$HUD/BottomBar/HBox/ZoomInButton.pressed.connect(func() -> void: camera_rig.step_zoom(-1))
	$HUD/BottomBar/HBox/ZoomOutButton.pressed.connect(func() -> void: camera_rig.step_zoom(1))
	view_btn.pressed.connect(func() -> void: camera_rig.toggle_view_mode())
	day_night_btn.pressed.connect(_skip_day_night)


## The fishing ground colors the sea; null goes back to the harbor's own water.
func apply_ground_water(backdrop: SeaBackdrop) -> void:
	var tint := backdrop.water_tint() if backdrop != null else Color.WHITE
	var depth := backdrop.water_depth() if backdrop != null else 1.0
	_sea_mat.set_shader_parameter("water_tint", Vector3(tint.r, tint.g, tint.b))
	_sea_mat.set_shader_parameter("water_depth", depth)
	_sea_mat.set_shader_parameter("open_bed", clampf((1.0 - depth) * 1.6, 0.0, 0.8))


func _on_view_mode_changed(new_mode: DioramaCamera.ViewMode) -> void:
	var in_fishing := new_mode == DioramaCamera.ViewMode.FISHING
	SceneRouter.notify_view("fishing" if in_fishing else "diorama")
	if _fishing != null:
		if in_fishing:
			if _handoff_prepared:
				_handoff_prepared = false
				_fishing.complete_handoff()
				apply_ground_water(_fishing.view.get_backdrop())
			else:
				_start_fishing()
		else:
			_handoff_prepared = false
			_fishing.end()
			apply_ground_water(null)
			camera_rig.camera.current = true
	# Put unseen harbor scenery to sleep while fishing (#252): clock, crew & economy
	# keep running in HarborSim/TimeOfDay, while fishing stops paying for hidden meshes.
	_set_harbor_sleeping_for_fishing(in_fishing)
	# The owner fishes in the fishing scene; hide the harbor's posed angler and walker meanwhile.
	if _walk != null:
		_walk.set_in_handoff(false)
		_walk.sync()
	for n in [_angler_root, _fishing_line, _bobber]:
		if n != null:
			n.visible = not in_fishing
	_sync_angler()
	if _harbor_hud != null:
		_harbor_hud.visible = not in_fishing
	if not in_fishing and sim != null and sim.is_home_view() and _diorama != null:
		_diorama.sync_all()
		if not _pending_post_catch_grades.is_empty():
			_diorama.queue_post_catch_hauls(_pending_post_catch_grades)
			_pending_post_catch_grades.clear()
	top_left_panel.visible = false
	bottom_bar.visible = false
	view_btn.text = "Back to Harbor (F)" if in_fishing else "Go Fishing (F)"
	_sync_music_state()
	_update_hud()


func _set_harbor_sleeping_for_fishing(sleeping: bool) -> void:
	var at_home := sim == null or sim.is_home_view()
	var cam := camera_rig.camera if camera_rig != null else null
	if sleeping:
		for holder: Node3D in [_set, _branch]:
			if holder != null:
				var ring := holder.get_node_or_null("DistantIslands") as SeaBackdrop
				if ring != null and cam != null:
					ring.show_for(cam, true)
		var boat_mode := _fishing_mode in ["boat", "trip"]
		if _branch != null:
			_set_awake(_branch, false)
		if boat_mode:
			for n: Node3D in [_set, _boat_pivot, _office_room, _diorama]:
				if n != null:
					_set_awake(n, false)
		else:
			# Pier fishing: keep the pier deck under the angler, sleep town/island/rooms behind the camera.
			for n: Node3D in [_office_room, _diorama]:
				if n != null:
					_set_awake(n, false)
			if _set != null:
				var town := _set.get_town_set()
				var island := _set.get_island()
				if town != null:
					_set_awake(town, false)
				if island != null:
					_set_awake(island, false)
	else:
		if _set != null:
			var town := _set.get_town_set()
			var island := _set.get_island()
			if town != null:
				_set_awake(town, true)
			if island != null:
				_set_awake(island, true)
		for n: Node3D in [_set, _boat_pivot, _office_room, _diorama]:
			if n != null:
				_set_awake(n, at_home)
		if _branch != null:
			_set_awake(_branch, not at_home)
		for holder: Node3D in [_set, _branch]:
			if holder != null:
				var ring := holder.get_node_or_null("DistantIslands") as SeaBackdrop
				if ring != null and cam != null:
					ring.show_for(cam, false)


func _on_hidden_walls_changed(_hidden: PackedStringArray) -> void:
	_update_hud()


func _sync_camera_tier() -> void:
	if sim == null or camera_rig == null:
		return
	var tier := sim.get_harbor_tier()
	if sim.is_home_view() and camera_rig.get_tier() != tier:
		camera_rig.set_tier(tier, false)


func _on_harbor_tier_completed(tier_info: Dictionary) -> void:
	if _audio != null:
		_audio.play_sfx("crowd")
	if camera_rig == null:
		return
	var default_tier := sim.get_harbor_tier() if sim != null else 1
	_reveal_tier(int(tier_info.get("tier", default_tier)))


func _on_tier_reveal_requested(_tier_info: Dictionary) -> void:
	if camera_rig != null and sim != null:
		_reveal_tier(sim.get_harbor_tier())


## Shows the new harbor from above for a moment; who was walking walks on after it.
func _reveal_tier(tier: int) -> void:
	camera_rig.play_tier_reveal(tier)
	if _walk != null:
		_walk.end_peek_in(TIER_REVEAL_TIME)


func _on_new_game_plus_requested() -> void:
	if sim == null:
		return
	var ng := sim.create_new_game_plus()
	SaveGame.write_file(SaveGame.slot_path(sim.current_slot), ng.to_dict())
	SceneRouter.go_to("diorama", {"load_save": true, "load_path": SaveGame.slot_path(sim.current_slot)})


## The fish journal filled for a ground: tell the player what they earned.
func _on_journal_reward(reward: Dictionary) -> void:
	if _harbor_hud == null:
		return
	var bits: Array[String] = []
	var title := str(reward.get("title", ""))
	if title != "":
		bits.append(Loc.f("title \"%s\"", title))
	var lure := str(reward.get("lure", ""))
	if lure != "":
		bits.append(Loc.f("the %s lure", lure.replace("_", " ")))
	var know_how := int(reward.get("know_how", 0))
	if know_how > 0:
		bits.append(Loc.f("+%d know-how", know_how))
	var reputation := sim.company.reputation_for(float(reward.get("reputation", 0.0)))
	if reputation > 0.0:
		bits.append(Loc.f("+%.2f rep", reputation))
	var suffix := ": " + Loc.join(", ", bits) if not bits.is_empty() else ""
	_harbor_hud.show_toast(Loc.f("%s journal complete%s", [str(reward.get("ground_name", "Ground")), suffix]))


func _setup_weather_vfx() -> void:
	_weather_vfx = WeatherVFX.new()
	_weather_vfx.name = "WeatherVFX"
	harbor_world.add_child(_weather_vfx)
	_weather_vfx.setup(Settings.is_low_effects())


# --- Seasons (#116) ---

func _setup_seasons() -> void:
	_dress(SimHarbor.HOME, _set)
	_diorama.paint_season()
	_sync_season()


## The scenery of a harbor follows the season; its rooms, boats and crew do not.
func _dress(harbor_id: String, scenery: Node3D) -> void:
	SeasonPaint.paint(scenery)
	var dressing := SeasonDressing.new()
	dressing.setup(harbor_id, _time_of_day)
	scenery.add_child(dressing)
	_season_dressings[harbor_id] = dressing


## Only the harbor on screen is dressed; the others catch up when you sail there.
func _sync_season() -> void:
	var season := sim.get_season()
	SeasonPaint.show_season(season)
	(_season_dressings[sim.view_harbor().id] as SeasonDressing).sync(season, sim.calendar.day_of_season)
	_set.set_season(season)
	_weather_vfx.set_season(season)


func _sync_northgate() -> void:
	if _set == null or sim == null:
		return
	var ring := _set.get_node_or_null("DistantIslands") as SeaBackdrop
	if ring != null:
		ring.sync_northgate(SeaBackdrop.compute_northgate_level(sim))


func _apply_weather_visuals(instant: bool = false) -> void:
	if sim == null or sim.weather == null:
		return
	var info := sim.weather.get_state_info()
	var wind := sim.weather.get_wind_vector(0)
	if _time_of_day != null:
		_time_of_day.set_weather(info, instant)
	if _weather_vfx != null:
		_weather_vfx.apply_weather(float(info.get("rain_intensity", 0.0)), float(info.get("spray_intensity", 0.0)), wind)
	if _set != null:
		_set.set_weather_wind(wind, float(info.get("wave_height", 0.07)))
	if _diorama != null:
		_diorama.set_weather_wind(wind, float(info.get("wave_height", 0.07)))
	for dressing: SeasonDressing in _season_dressings.values():
		dressing.set_weather_wind(wind)
	if _walk != null:
		_walk.festival.ground.set_wind(wind)
	if _branch != null:
		_branch.set_weather_wind(wind, float(info.get("wave_height", 0.07)))
	_sync_music_state()


## N: on to tonight, or on to the next morning. Going past midnight is a new
## day for the company too, unless today's sea day still has to be fished.
func _skip_day_night() -> void:
	if _is_night and _time_of_day.is_before_midnight():
		var today := sim.calendar.total_days
		_harbor_hud.advance_day()
		if sim.calendar.total_days == today:
			return
	_apply_day_night(not _is_night)


func _apply_day_night(night: bool) -> void:
	_is_night = night
	if _time_of_day != null:
		if night:
			_time_of_day.skip_to_night()
		else:
			_time_of_day.skip_to_day()
	day_night_btn.text = "Day Mode (N)" if night else "Night Mode (N)"
	if _harbor_hud != null:
		_harbor_hud.set_night_label(night)
	_sync_music_state()


## Computes the active adaptive music state from live gameplay priority (M17 #101).
func desired_music_state() -> String:
	if _ending_active:
		return "ending"
	var cp := _harbor_hud.get_cutscene_player() if _harbor_hud != null else null
	if cp != null and cp.is_playing():
		return "story"
	if _harbor_hud != null and _harbor_hud.is_cafe_open():
		return "cooking"
	if _fishing_is_festival or _festival_active:
		return "festival"
	if camera_rig != null and camera_rig.mode == DioramaCamera.ViewMode.FISHING:
		if _fishing != null and _fishing.controller != null and _fishing.controller.state == FishingController.State.FIGHT:
			var f := _fishing.controller.fight
			return "fishing_legendary" if f != null and f.is_legendary else "fishing_fight"
		return "fishing_calm"
	if _walk != null and _walk.festival.track != "":
		return _walk.festival.track
	if sim != null and sim.weather != null and sim.weather.current_state == "storm":
		return "storm"
	if _is_night:
		return "harbor_night"
	return "harbor_day"


func _sync_music_state() -> void:
	var music := get_node_or_null("/root/Music")
	if music != null and music.has_method("set_state"):
		music.call("set_state", desired_music_state())


func _play_stinger(stinger_name: String) -> void:
	var music := get_node_or_null("/root/Music")
	if music != null and music.has_method("play_stinger"):
		music.call("play_stinger", stinger_name)


func _update_ambience(delta: float, instant: bool) -> void:
	if _ambience == null or sim == null:
		return
	var weather_id := sim.weather.current_state if sim.weather != null else "clear"
	var wind_spd := sim.weather.get_wind_vector(0).length() if sim.weather != null else 0.5
	var open_town := 0
	if sim.town != null:
		for p: Dictionary in sim.town.get_projects():
			if bool(p.get("open", false)):
				open_town += 1
	var in_fishing := camera_rig != null and camera_rig.mode == DioramaCamera.ViewMode.FISHING
	var cam_z := camera_rig.get_pan_current().z if camera_rig != null else 0.0
	var zoom_idx := camera_rig.zoom_index if camera_rig != null else 1
	_ambience.update_mix({
		"zoom_index": zoom_idx,
		"weather_id": weather_id,
		"wind_strength": wind_spd,
		"is_night": _is_night,
		"in_fishing": in_fishing,
		"town_open": open_town,
		"camera_z": cam_z,
	}, delta, instant)


func _update_audio_loops(delta: float) -> void:
	if _audio == null:
		return
	var in_fishing := camera_rig != null and camera_rig.mode == DioramaCamera.ViewMode.FISHING
	if in_fishing and _fishing != null and _fishing.controller != null:
		var c := _fishing.controller
		var reeling_now := (c.state == FishingController.State.FIGHT and c.fight != null and c.fight.reeling) \
			or (c.state == FishingController.State.RETRIEVE and c.lure != null and c.lure.held)
		var taking_line := c.state == FishingController.State.FIGHT and c.fight != null and c.fight.taking_line
		if reeling_now or taking_line:
			_reel_click_timer -= delta
			if _reel_click_timer <= 0.0:
				_audio.play_sfx("reel_click", 0.08, -6.0)
				_reel_click_timer = 0.07 if taking_line else (0.12 if c.state == FishingController.State.FIGHT else 0.20)
		else:
			_reel_click_timer = 0.0
	elif sim != null and sim.is_constructing() and sim.is_home_view() and not _world_paused:
		_hammer_timer -= delta
		if _hammer_timer <= 0.0:
			_audio.play_sfx("hammer", 0.14, -9.0)
			_hammer_timer = randf_range(1.1, 2.0)


func get_ambience() -> HarborAmbience:
	return _ambience


func get_audio() -> HarborAudio:
	return _audio


func _refresh_pier_rod() -> void:
	if _rod_pivot == null:
		return
	var rt := sim.gear.tier("rod") if sim != null else 1
	var rlt := sim.gear.tier("reel") if sim != null else 1
	var lt := sim.gear.tier("line") if sim != null else 1
	var want := Vector3i(rt, rlt, lt)
	if _pier_rod != null and want == _pier_rod_tiers:
		return
	_pier_rod_tiers = want
	if _pier_rod != null:
		_rod_pivot.remove_child(_pier_rod)
		_pier_rod.queue_free()
	_pier_rod = RodModel.build(rt, rlt, lt, false)
	_pier_rod.name = "Rod"
	_rod_pivot.add_child(_pier_rod)
	if _fishing_line != null and _fishing_line.material_override is StandardMaterial3D:
		(_fishing_line.material_override as StandardMaterial3D).albedo_color = RodModel.line_color(lt)


func _update_fishing_line() -> void:
	if _rod_pivot == null or _fishing_line == null or _bobber == null:
		return
	var tip_l: Vector3 = _pier_rod.get_meta("tip_local", Vector3(0.0, 2.05, 0.0)) if _pier_rod != null else Vector3(0.0, 2.05, 0.0)
	var tip := _rod_pivot.global_transform * tip_l
	var bob := Vector3(4.35, 0.04 + sin(_time * 1.8) * 0.05, 9.4)
	_bobber.position = bob
	var mid := (tip + bob) * 0.5
	var length := tip.distance_to(bob)
	_fishing_line.global_position = mid
	var up := (tip - bob).normalized()
	var side := up.cross(Vector3.FORWARD)
	if side.length_squared() < 0.001:
		side = up.cross(Vector3.RIGHT)
	side = side.normalized()
	_fishing_line.global_transform.basis = Basis(side, up * length, side.cross(up))


func _update_hud() -> void:
	if status_label == null:
		return
	var mode_str := "Hand Fishing" if camera_rig.mode == DioramaCamera.ViewMode.FISHING else "Harbor Diorama"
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

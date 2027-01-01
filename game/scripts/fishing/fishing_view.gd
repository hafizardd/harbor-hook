class_name FishingView
extends Node3D
## Draws the fishing controller's state in the 3D harbor: over-the-shoulder
## camera, angler with a rod bent by tension, the line, lure, reticle, the
## code-built 3D fish swimming at their real depth with "?"/"!" interest icons,
## splashes and surface ripples over schools (water-reading clues).

const SHADOW_SHADER := preload("res://shaders/fish_shadow.gdshader")
const ROD_SHADER := preload("res://shaders/rod_bend.gdshader")
const FISHING_ANIMS_PATH := "res://assets/animations/fishing_anims.tres"
const FISHING_STATE_MAP := {
	"FishHoldRod": "fishing/fish_hold_rod",
	"FishCast": "fishing/fish_cast",
	"FishReel": "fishing/fish_reel",
	"FishNet": "fishing/fish_net",
	"FishGaff": "fishing/fish_gaff",
}
const ROD_LENGTH: float = 2.2
const HAND_OFFSET := Vector3(0.2, 0.62, 0.18)
const CATCH_IN_HANDS := Vector3(0.0, 0.50, 0.43) # the fingertips of the Carry pose
const CATCH_MIN_LENGTH: float = 0.62 # a smaller fish would hover between the hands
const CATCH_DROP: float = 0.16 # how far a fish may hang below the hands
const CATCH_TOP: float = 0.72 # and how high it may reach before it hides the face
const CATCH_MAX_TALL: float = 0.5 # a taller fish is shown smaller, or it covers the angler
const PHOTO_STEP: float = 0.42 # onto the thwart, clear of the gunwale
const CHARACTER_SCALE: float = 1.75
const BOAT_DECK_Y: float = 0.25
const FOV: float = 48.0
const FOV_FIGHT: float = 45.0
const FOV_LAST_STAND: float = 41.0
const SPRAY_POOL: int = 3
const FOAM := Color(0.95, 0.99, 1.0)
const GULL_SHADER_PATH := "res://shaders/gull_flap.gdshader"

static var _fishing_lib_cache: AnimationLibrary = null
static var _gull_shader_cache: Shader = null
static var _gull_mesh_cache: ArrayMesh = null
static var _particle_mesh_cache: SphereMesh = null
static var _particle_mat_cache: StandardMaterial3D = null
static var _splash_torus_cache: TorusMesh = null
static var _quad_mesh_cache: Dictionary = {}
static var _line_mat_cache: StandardMaterial3D = null

var controller: FishingController
var camera: Camera3D
var angler: Node3D
var rod_pivot: Node3D
var rod_mat: ShaderMaterial
var _rod_node: Node3D
var _rod_tiers: Vector3i = Vector3i(1, 1, 1)
var _rod_len: float = ROD_LENGTH
var colorblind: bool = false

var _owner_model: Node3D
var _owner_anim: CharacterAnimator
var _net_prop: Node3D
var _gaff_prop: Node3D
## The angler leans against the fish on their own: -1 left, +1 right.
var _lean: float = 0.0
var _last_anim_state: String = ""
var _boat: Node3D
var _backdrop: SeaBackdrop
var _line_mesh: ImmediateMesh
var _line_inst: MeshInstance3D
var _lure_dot: MeshInstance3D
var _lure_dot_mat: ShaderMaterial
var _lure_air: MeshInstance3D
var _reticle: MeshInstance3D
var _power_ring: MeshInstance3D
var _fish_model: MeshInstance3D
var _shadows: Dictionary = {} # FishAgent -> {mesh, mat, icon}
var _ripples: Array[Dictionary] = []
var _splashes: Array[MeshInstance3D] = []
var _splash_i: int = 0
var _flocks: Dictionary = {} # school id -> Array of gull dictionaries
var _gull_mats: Array[Material] = []
var _jump_fish: MeshInstance3D
var _jump_t: float = -1.0
var _jump_from: Vector3
var _jump_to: Vector3
var _next_jump: float = 3.0
var _cam_base: Transform3D
var _cam_focus: Vector3
var _look: Vector3
var _time: float = 0.0
var _rod_pitch: float = -38.0
var _rod_roll: float = 0.0
var _rod_bend: float = 0.0
var _cast_kick: float = 0.0
var _hot_marks: Array[Dictionary] = [] # {ring, bubbles, t}
var _sprays: Array[CPUParticles3D] = []
var _spray_i: int = 0
var _punch: float = 0.0 # quick zoom on impacts, decays
var _shake: float = 0.0
var _rod_kick: float = 0.0
var _tell_splash_t: float = 0.0
var _posing: bool = false
var _calm: bool = false # reduce motion: no zoom punches, no shake
var _live_agents: Dictionary = {}
var _live_flocks: Dictionary = {}


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "FishingCamera"
	camera.fov = FOV
	camera.near = 0.3
	camera.far = 220.0
	add_child(camera)

	angler = Node3D.new()
	angler.name = "Angler"
	add_child(angler)
	angler.add_child(HarborArt.blob_shadow(0.45, 0.42))
	rod_pivot = Node3D.new()
	rod_pivot.name = "RodPivot"
	rod_pivot.position = HAND_OFFSET
	angler.add_child(rod_pivot)
	_rebuild_rod(1, 1, 1)

	_line_mesh = ImmediateMesh.new()
	_line_inst = MeshInstance3D.new()
	_line_inst.name = "Line"
	_line_inst.mesh = _line_mesh
	_line_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_line_inst.material_override = _get_line_material()
	add_child(_line_inst)

	_lure_dot = _flat_quad("LureGlint", 0.5, true)
	_lure_dot_mat = _lure_dot.material_override as ShaderMaterial
	_lure_dot_mat.set_shader_parameter("highlight", 1.0)
	add_child(_lure_dot)
	_lure_air = MeshInstance3D.new()
	_lure_air.name = "LureAir"
	var sm := SphereMesh.new()
	sm.radius = 0.06
	sm.height = 0.12
	sm.radial_segments = 8
	sm.rings = 4
	_lure_air.mesh = sm
	_lure_air.material_override = HarborArt.mat(Color(0.85, 0.88, 0.9), 0.3)
	add_child(_lure_air)

	_reticle = _ring("Reticle", 0.55, Color(1.0, 0.95, 0.75, 0.9))
	add_child(_reticle)
	_power_ring = _ring("PowerRing", 0.3, Color(1.0, 0.55, 0.2, 0.95))
	add_child(_power_ring)
	var splash_mesh := _get_splash_torus()
	for i in 6:
		var s := _ring("Splash%d" % i, 0.5, Color(0.95, 0.99, 1.0, 0.0), splash_mesh)
		s.visible = false
		add_child(s)
		_splashes.append(s)

	for i in SPRAY_POOL:
		var sp := _particles("Spray%d" % i, 26, 0.75)
		sp.one_shot = true
		sp.explosiveness = 0.95
		sp.emitting = false
		sp.direction = Vector3.UP
		sp.spread = 38.0
		sp.gravity = Vector3(0.0, -9.0, 0.0)
		add_child(sp)
		_sprays.append(sp)

	_fish_model = MeshInstance3D.new()
	_fish_model.name = "FishModel"
	_fish_model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fish_model.visible = false
	add_child(_fish_model)

	_jump_fish = MeshInstance3D.new()
	_jump_fish.name = "JumpFish"
	_jump_fish.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_jump_fish.visible = false
	add_child(_jump_fish)


## spot: {angler_pos: Vector3, facing: float (yaw), platform: "pier"|"boat", look: model name}
func setup(p_controller: FishingController, spot: Dictionary) -> void:
	controller = p_controller
	angler.position = spot.get("angler_pos", Vector3(4.2, 0.8, 6.6))
	angler.rotation.y = float(spot.get("facing", 0.0))
	if _owner_model != null:
		_owner_model.queue_free()
		_owner_anim = null
		_net_prop = null
		_gaff_prop = null
	_owner_model = HarborArt.model("mini-characters", str(spot.get("look", "character-worker")), CHARACTER_SCALE)
	angler.add_child(_owner_model)
	_setup_angler_animator()
	if _boat != null:
		_boat.queue_free()
		_boat = null
	if str(spot.get("platform", "pier")) == "boat":
		_boat = HarborArt.model("watercraft-kit", "boat-row-small", 1.5)
		_boat.name = "FishingBoat"
		_boat.rotation.y = angler.rotation.y
		var fittings := BoatModel.build_fishing_fittings(spot.get("part_tiers", {}) as Dictionary)
		if fittings != null:
			fittings.scale = Vector3.ONE / 1.5
			_boat.add_child(fittings)
		add_child(_boat)
	_show_backdrop(p_controller.ground)
	var gear_d: Dictionary = p_controller.gear
	_rebuild_rod(int(gear_d.get("rod_tier", 1)), int(gear_d.get("reel_tier", 1)), int(gear_d.get("line_tier", 1)))
	var base := angler.global_transform
	# Frame the angler comfortably at bottom-right so the hat never overlaps the
	# bottom-left lure card, boat sonar, retrieve chips or fight cluster (#169).
	var eye := base * Vector3(2.2, 4.45, -3.4)
	_cam_focus = base * Vector3(-0.35, -0.55, 10.0)
	_cam_base = Transform3D(Basis.IDENTITY, eye).looking_at(_cam_focus, Vector3.UP)
	_look = _cam_focus
	for k in _shadows.keys():
		_free_shadow(k)
	_shadows.clear()
	for id in _flocks.keys():
		for g in _flocks[id]:
			(g["node"] as Node).queue_free()
	_flocks.clear()
	for r in _ripples:
		(r["mesh"] as Node).queue_free()
	_ripples.clear()
	for h in _hot_marks:
		(h["ring"] as Node).queue_free()
		(h["bubbles"] as Node).queue_free()
	_hot_marks.clear()
	_punch = 0.0
	_shake = 0.0
	_rod_kick = 0.0
	_calm = HudMotion.is_reduced(self)
	camera.fov = FOV
	_jump_t = -1.0
	_next_jump = 3.0
	_jump_fish.visible = false
	_prebuild_session_visuals()
	_connect_controller()


## Pre-builds initial fish shadows, species meshes, clue quads/flocks, hot spots,
## and binds surface-fish materials during setup() so the first retrieve/fight
## frames never hitch on lazy allocations or procedural mesh generation (#249).
func _prebuild_session_visuals() -> void:
	if controller == null or controller.pond == null:
		return
	var sample_sp: Dictionary = {}
	var raw_pool: Variant = controller.pond.get("_pool")
	if typeof(raw_pool) == TYPE_ARRAY:
		for item: Variant in raw_pool as Array:
			if typeof(item) == TYPE_DICTIONARY:
				var sp := item as Dictionary
				FishMeshBuilder.mesh_for(sp, "normal")
				if sample_sp.is_empty():
					sample_sp = sp
	for a in controller.pond.agents:
		if not _shadows.has(a):
			_shadows[a] = _make_shadow(a)
		if sample_sp.is_empty():
			sample_sp = a.species
	if not sample_sp.is_empty():
		var base_len := float(sample_sp.get("base_length_cm", 35.0))
		_set_model_fish(_fish_model, sample_sp, "normal", base_len, 1.0, 0.0, 11.0)
		_fish_model.visible = false
		_set_model_fish(_jump_fish, sample_sp, "normal", base_len, 1.0, 0.0, 15.0)
		_jump_fish.visible = false
	var clues := controller.pond.clue_points()
	while _ripples.size() < clues.size():
		var mi := _flat_quad("Ripple", 1.0, true)
		(mi.material_override as ShaderMaterial).set_shader_parameter("tint", Color(0.9, 0.97, 1.0))
		mi.visible = false
		add_child(mi)
		_ripples.append({"mesh": mi, "t": randf() * 3.0, "is_legend": false})
	for clue in clues:
		if bool(clue.get("birds", false)):
			var id := int(clue["id"])
			if not _flocks.has(id):
				_flocks[id] = _make_flock()
	_ensure_hot_spot_marks(controller.pond.hot_spots.size())


## The horizon of the ground being fished.
func _show_backdrop(ground_id: String) -> void:
	if _backdrop != null and _backdrop.ground == ground_id and _backdrop.position.is_equal_approx(angler.position * Vector3(1.0, 0.0, 1.0)):
		return
	if _backdrop != null:
		_backdrop.queue_free()
	_backdrop = SeaBackdrop.fishing_ground(ground_id)
	SeasonPaint.paint(_backdrop)
	add_child(_backdrop)
	_backdrop.transform = Transform3D(angler.basis, Vector3(angler.position.x, 0.0, angler.position.z))


func get_backdrop() -> SeaBackdrop:
	return _backdrop


func set_backdrop_visible(on: bool) -> void:
	if _backdrop != null:
		_backdrop.visible = on


func get_cam_base() -> Transform3D:
	return _cam_base


func get_cam_focus() -> Vector3:
	return _cam_focus


func get_current_look() -> Vector3:
	return _look


## The shot opens a little higher and further back, then eases in.
## Pass instant = true when a camera handoff already swooped straight to _cam_base.
func make_current(instant: bool = false) -> void:
	camera.current = true
	camera.fov = FOV
	if instant or _calm:
		camera.global_transform = _cam_base
		_look = _cam_focus
		return
	camera.global_transform = _cam_base.translated(Vector3(0.0, 1.6, -2.4))
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(camera, "global_transform", _cam_base, 0.9)


## The face of the angler goes along with the fight.
func _feel(mood: String, seconds: float) -> void:
	var acting := CharacterActing.of(_owner_model)
	if acting != null:
		acting.flash(mood, seconds)


func _connect_controller() -> void:
	if controller.cast_landed.is_connected(_on_cast_landed):
		return
	controller.cast_landed.connect(_on_cast_landed)
	controller.cast_released.connect(func(_f: Vector3, _t: Vector3, _p: float) -> void:
		_cast_kick = 1.0
		if _owner_anim != null:
			_owner_anim.trigger_oneshot("FishCast", "FishHoldRod")
	)
	controller.fake_nibble.connect(func(a: FishAgent) -> void:
		_rod_kick = 0.5
		_splash(Vector3(a.pos.x, 0.0, a.pos.z), 0.25)
	)
	controller.fish_hooked.connect(func(a: FishAgent, _f: FishFight) -> void:
		_impact(1.0)
		_spray(a.pos, 0.8)
		_splash(Vector3(a.pos.x, 0.0, a.pos.z), 1.0)
		_feel("determined", 60.0)
	)
	controller.fight_event.connect(_on_fight_event)
	controller.fish_landed.connect(func(_e: Dictionary) -> void:
		_impact(0.8)
		_splash(_tip() * Vector3(1, 0, 1) + Vector3(0, 0, 0.6), 0.8)
		_spray(_tip() + Vector3(0, 0, 0.6), 0.8)
		if _owner_anim != null:
			_owner_anim.trigger_oneshot("FishGaff" if _lands_with_gaff() else "FishNet", "FishHoldRod")
		_feel("laugh" if str(_e.get("rarity", "common")) in ["epic", "legendary"] else "happy", 4.0)
	)
	controller.fish_lost.connect(func(reason: String) -> void:
		if reason in ["snap", "escaped"]:
			_rod_kick = -1.0
			_impact(0.6)
		if _owner_anim != null:
			_owner_anim.trigger_oneshot("Sad", "FishHoldRod")
		_feel("sad", 2.5)
	)


static func clear_caches() -> void:
	_fishing_lib_cache = null
	_gull_shader_cache = null
	_gull_mesh_cache = null
	_particle_mesh_cache = null
	_particle_mat_cache = null
	_splash_torus_cache = null
	_quad_mesh_cache.clear()
	_line_mat_cache = null


static func _get_gull_shader() -> Shader:
	if _gull_shader_cache == null:
		_gull_shader_cache = load(GULL_SHADER_PATH) as Shader
	return _gull_shader_cache


static func _get_gull_mesh() -> ArrayMesh:
	if _gull_mesh_cache != null:
		return _gull_mesh_cache
	var gb := WorldBatch.new()
	var white := Color(0.96, 0.96, 0.94)
	var grey := Color(0.62, 0.66, 0.70)
	var beak := Color(0.98, 0.72, 0.2)
	gb.box_at(Vector3(0.14, 0.12, 0.4), Vector3.ZERO, white)
	gb.box_at(Vector3(0.045, 0.045, 0.09), Vector3(0, 0.02, -0.24), beak)
	for side: float in [-1.0, 1.0]:
		gb.box_at(Vector3(0.54, 0.03, 0.2), Vector3(0.33 * side, 0.03, 0.02), white)
		gb.box_at(Vector3(0.16, 0.03, 0.14), Vector3(0.55 * side, 0.03, 0.04), grey)
	_gull_mesh_cache = gb.mesh()
	return _gull_mesh_cache


static func _get_line_material() -> StandardMaterial3D:
	if _line_mat_cache != null:
		return _line_mat_cache
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	lm.vertex_color_use_as_albedo = true
	_line_mat_cache = lm
	return _line_mat_cache


static func _get_particle_mesh() -> SphereMesh:
	if _particle_mesh_cache != null:
		return _particle_mesh_cache
	var sm := SphereMesh.new()
	sm.radius = 0.035
	sm.height = 0.07
	sm.radial_segments = 6
	sm.rings = 3
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_BACK
	m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	m.albedo_color = FOAM
	_particle_mat_cache = m
	sm.material = m
	_particle_mesh_cache = sm
	return _particle_mesh_cache


static func _get_splash_torus() -> TorusMesh:
	if _splash_torus_cache != null:
		return _splash_torus_cache
	var tm := TorusMesh.new()
	tm.inner_radius = 0.43
	tm.outer_radius = 0.50
	tm.rings = 24
	tm.ring_segments = 4
	_splash_torus_cache = tm
	return _splash_torus_cache


static func _get_quad_mesh(quad_size: float) -> PlaneMesh:
	var key := "%.2f" % snappedf(quad_size, 0.05)
	if _quad_mesh_cache.has(key):
		return _quad_mesh_cache[key] as PlaneMesh
	var pm := PlaneMesh.new()
	pm.size = Vector2(quad_size, quad_size)
	_quad_mesh_cache[key] = pm
	return pm


## Preloads static fishing meshes, animation library and shaders (called during harbor loading warmup).
static func warmup_resources() -> void:
	if _fishing_lib_cache == null and ResourceLoader.exists(FISHING_ANIMS_PATH):
		_fishing_lib_cache = load(FISHING_ANIMS_PATH) as AnimationLibrary
	_get_gull_shader()
	_get_gull_mesh()
	_get_line_material()
	_get_particle_mesh()
	_get_splash_torus()


## Returns lightweight camera-visible warmup specs for all fishing shaders, materials,
## particles and 3D interest labels so first cast/retrieve/fight stays hitch-free (#248, #249).
static func collect_warmup_specs(low_effects: bool = false) -> Array[Dictionary]:
	warmup_resources()
	var specs: Array[Dictionary] = []
	var sample_sp := {
		"id": "cod",
		"body": "slim",
		"color": "#6d8892",
		"belly_color": "#ebeae2",
		"pattern": "mottled",
		"sheen": 0.55,
	}
	var fish_mesh := FishMeshBuilder.mesh_for(sample_sp, "normal")
	specs.append({
		"kind": "mesh",
		"name": "WarmupFishSwim",
		"mesh": fish_mesh,
		"material": FishMaterials.swim_material(sample_sp, "normal", 0.0, low_effects),
		"scale": 0.02,
	})
	specs.append({
		"kind": "mesh",
		"name": "WarmupFishSurface",
		"mesh": fish_mesh,
		"material": FishMaterials.surface_material(sample_sp, "normal"),
		"scale": 0.02,
	})
	var dot_mat := ShaderMaterial.new()
	dot_mat.shader = SHADOW_SHADER
	dot_mat.set_shader_parameter("dot", true)
	dot_mat.set_shader_parameter("opacity", 0.5)
	specs.append({
		"kind": "mesh",
		"name": "WarmupFishShadowDot",
		"mesh": _get_quad_mesh(0.5),
		"material": dot_mat,
		"scale": 0.04,
	})
	var rod_mat_w := ShaderMaterial.new()
	rod_mat_w.shader = ROD_SHADER
	rod_mat_w.set_shader_parameter("use_vertex_color", 1.0)
	rod_mat_w.set_shader_parameter("rod_length", 2.15)
	rod_mat_w.set_shader_parameter("bend_start", 0.30)
	var rod_box := BoxMesh.new()
	rod_box.size = Vector3(0.02, 0.08, 0.02)
	specs.append({
		"kind": "mesh",
		"name": "WarmupRodBend",
		"mesh": rod_box,
		"material": rod_mat_w,
		"scale": 0.25,
	})
	var gull_mat := ShaderMaterial.new()
	gull_mat.shader = _get_gull_shader()
	gull_mat.set_shader_parameter("hinge_x", 0.06)
	specs.append({
		"kind": "mesh",
		"name": "WarmupGullFlap",
		"mesh": _get_gull_mesh(),
		"material": gull_mat,
		"scale": 0.03,
	})
	specs.append({
		"kind": "mesh",
		"name": "WarmupFishingLine",
		"mesh": _get_quad_mesh(0.5),
		"material": _get_line_material(),
		"scale": 0.03,
	})
	var splash_mat := StandardMaterial3D.new()
	splash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	splash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	splash_mat.albedo_color = Color(0.95, 0.99, 1.0, 0.5)
	specs.append({
		"kind": "mesh",
		"name": "WarmupFishingSplash",
		"mesh": _get_splash_torus(),
		"material": splash_mat,
		"scale": 0.03,
	})
	specs.append({
		"kind": "particles",
		"name": "WarmupFishingSpray",
		"mesh": _get_particle_mesh(),
	})
	specs.append({
		"kind": "label3d",
		"name": "WarmupInterestLabel",
		"text": "? ! ...",
		"font_size": 72,
		"outline_size": 14,
	})
	return specs


func get_angler_animator() -> CharacterAnimator:
	return _owner_anim


func _setup_angler_animator() -> void:
	if _owner_model == null:
		return
	_owner_anim = CharacterAnimator.attach(_owner_model, 1701)
	if _owner_anim == null:
		return
	_owner_anim.set_lod_enabled(false) # hero angler always updates at full rate
	if _fishing_lib_cache == null and ResourceLoader.exists(FISHING_ANIMS_PATH):
		_fishing_lib_cache = load(FISHING_ANIMS_PATH) as AnimationLibrary
	if _fishing_lib_cache != null:
		_owner_anim.mount_library("fishing", _fishing_lib_cache, FISHING_STATE_MAP)
	_owner_anim.set_state("FishHoldRod" if _owner_anim.has_state("FishHoldRod") else "HoldRod", true)
	_last_anim_state = _owner_anim.current_state()
	# Clay-toy landing net and gaff props attached to left hand bone (shown while a fish comes aboard)
	_net_prop = _build_net_prop()
	_gaff_prop = _build_gaff_prop()
	var prop_xf := Transform3D(Basis.from_euler(Vector3(deg_to_rad(-75.0), 0.0, 0.0)), Vector3(0.0, -0.06, 0.14))
	_owner_anim.attach_prop_to_bone(_net_prop, "arm-left", prop_xf)
	_owner_anim.attach_prop_to_bone(_gaff_prop, "arm-left", prop_xf)
	_net_prop.visible = false
	_gaff_prop.visible = false


func _build_net_prop() -> Node3D:
	var root := Node3D.new()
	root.name = "LandingNet"
	var handle := HarborArt.cylinder("Handle", 0.018, 0.65, Vector3(0.0, 0.32, 0.0), HarborArt.mat(HarborArt.TIMBER, 0.88), 6)
	root.add_child(handle)
	var hoop := MeshInstance3D.new()
	hoop.name = "Hoop"
	var tm := TorusMesh.new()
	tm.inner_radius = 0.13
	tm.outer_radius = 0.16
	tm.rings = 14
	tm.ring_segments = 6
	hoop.mesh = tm
	hoop.position = Vector3(0.0, 0.78, 0.0)
	hoop.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	hoop.material_override = HarborArt.mat(HarborArt.IRON, 0.6)
	root.add_child(hoop)
	var bag := HarborArt.cylinder("NetBag", 0.13, 0.22, Vector3(0.0, 0.78, -0.10), HarborArt.mat(Color(0.24, 0.44, 0.38), 0.95), 8)
	bag.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	root.add_child(bag)
	HarborArt.set_cast_shadow(root, false)
	HarborArt.merge_static(root, "LandingNetMesh")
	return root


func _build_gaff_prop() -> Node3D:
	var root := Node3D.new()
	root.name = "GaffHook"
	root.add_child(HarborArt.cylinder("Handle", 0.02, 0.68, Vector3(0.0, 0.34, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.88), 6))
	root.add_child(HarborArt.cylinder("Shaft", 0.012, 0.22, Vector3(0.0, 0.74, 0.0), HarborArt.mat(HarborArt.IRON, 0.45), 6))
	var hook := HarborArt.box("HookTip", Vector3(0.024, 0.12, 0.09), Vector3(0.0, 0.82, 0.045), HarborArt.mat(HarborArt.IRON, 0.4))
	hook.rotation_degrees = Vector3(-35.0, 0.0, 0.0)
	root.add_child(hook)
	HarborArt.set_cast_shadow(root, false)
	HarborArt.merge_static(root, "GaffMesh")
	return root


## Big fish come up on the gaff, the rest in the net.
func _lands_with_gaff() -> bool:
	return float(controller.last_entry.get("weight_kg", 0.0)) >= 4.0


func _update_angler_anim() -> void:
	if _owner_anim == null or controller == null:
		return
	var c := controller
	var S := FishingController.State
	if _net_prop != null:
		_net_prop.visible = c.state == S.RESULT and _owner_anim.current_state() == "FishNet"
	if _gaff_prop != null:
		_gaff_prop.visible = c.state == S.RESULT and _owner_anim.current_state() == "FishGaff"

	# Continuous state sync (one-shots FishCast/FishNet/FishGaff/Celebrate/Sad auto-return)
	var cur := _owner_anim.current_state()
	if cur not in ["FishCast", "FishNet", "FishGaff", "Celebrate", "Sad"]:
		var want := "FishHoldRod"
		if (c.state == S.RETRIEVE and c.lure != null and c.lure.held) \
			or (c.state == S.FIGHT and c.fight != null and c.fight.reeling):
			want = "FishReel"
		if not _owner_anim.has_state(want):
			want = "HoldRod"
		if want != _last_anim_state:
			_owner_anim.set_state(want)
			_last_anim_state = want

	# Procedural bone blending layered smoothly on top of the active clip (PLAN §13.1 fallback + live feel)
	var torso_off := Vector3.ZERO
	var arm_r_off := Vector3.ZERO
	var head_off := Vector3.ZERO
	match c.state:
		S.READ:
			if c.charging:
				var p := clampf(c.power, 0.0, 1.0)
				torso_off = Vector3(deg_to_rad(-18.0 * p), deg_to_rad(-24.0 * p), 0.0)
				arm_r_off = Vector3(deg_to_rad(-55.0 * p), 0.0, deg_to_rad(10.0 * p))
		S.STRIKE:
			torso_off = Vector3(deg_to_rad(-16.0), deg_to_rad(-10.0), 0.0)
			arm_r_off = Vector3(deg_to_rad(-28.0), 0.0, 0.0)
		S.FIGHT:
			var tens := clampf(c.fight.tension, 0.0, 1.2) if c.fight != null else 0.3
			var lean := _lean
			torso_off = Vector3(deg_to_rad(-14.0 * tens), deg_to_rad(-20.0 * lean), deg_to_rad(-12.0 * lean))
			arm_r_off = Vector3(deg_to_rad(-24.0 * tens), deg_to_rad(-12.0 * lean), deg_to_rad(-18.0 * lean))
			head_off = Vector3(deg_to_rad(6.0 * tens), deg_to_rad(14.0 * lean), 0.0)
	_owner_anim.set_procedural_offset("torso", torso_off)
	_owner_anim.set_procedural_offset("arm-right", arm_r_off)
	_owner_anim.set_procedural_offset("head", head_off)


func _on_cast_landed(at: Vector3, _spooked: int) -> void:
	var hard := float(FishingCast.SPLASH[controller.cast_quality])
	_splash(at, hard)
	if controller.cast_quality != "perfect":
		_spray(at, 0.45 * hard)


func _impact(strength: float) -> void:
	if _calm:
		return
	_punch = maxf(_punch, strength)
	_shake = maxf(_shake, strength)


func _on_fight_event(ev: Dictionary) -> void:
	var a := controller.biter
	if a == null:
		return
	match str(ev["kind"]):
		"move":
			_rod_kick = 0.8
			_impact(0.5)
			if str(ev["move"]) in ["jump", "run"]:
				_spray(a.pos, 1.0)
		"answered":
			_rod_kick = 0.3
		"missed":
			_rod_kick = 1.0
			_impact(0.9)
		"last_stand":
			_impact(1.0)
			_spray(a.pos, 1.2)
			_splash(Vector3(a.pos.x, 0.0, a.pos.z), 1.6)


## Where the HUD pins its warnings: just above the hooked or biting fish.
func fish_anchor() -> Vector3:
	var a := controller.biter if controller != null else null
	if a == null:
		return Vector3(_look.x, 0.0, _look.z)
	return Vector3(a.pos.x, 0.9, a.pos.z)


func _rebuild_rod(rod_tier: int, reel_tier: int, line_tier: int) -> void:
	var want := Vector3i(clampi(rod_tier, 1, 4), clampi(reel_tier, 1, 4), clampi(line_tier, 1, 4))
	if _rod_node != null and want == _rod_tiers:
		return
	_rod_tiers = want
	if _rod_node != null:
		rod_pivot.remove_child(_rod_node)
		_rod_node.queue_free()
		_rod_node = null
	_rod_node = RodModel.build(want.x, want.y, want.z, true)
	_rod_node.name = "Rod"
	rod_pivot.add_child(_rod_node)
	_rod_len = float(_rod_node.get_meta("rod_length", ROD_LENGTH))
	rod_mat = _rod_node.get_meta("rod_material", null) as ShaderMaterial


func get_rod_node() -> Node3D:
	return _rod_node


func rod_tip() -> Vector3:
	return _tip()


func _tip() -> Vector3:
	var k := _rod_bend
	var dir := Vector2(0.0, 1.0)
	if rod_mat != null:
		dir = rod_mat.get_shader_parameter("bend_dir")
	var local := Vector3(dir.x * k * _rod_len * 0.45, _rod_len - k * k * _rod_len * 0.12, dir.y * k * _rod_len * 0.45)
	return rod_pivot.global_transform * local


func _process(delta: float) -> void:
	if controller == null or not visible:
		return
	delta *= controller.time_scale
	_time += delta
	var c := controller
	var S := FishingController.State
	if _boat != null:
		# Hull parts cut the rocking (PLAN §8.3).
		var rock := clampf(c.boat_rock, 0.2, 1.0)
		var bob := sin(_time * 1.6) * 0.06 * rock
		_boat.position = Vector3(angler.position.x, bob, angler.position.z + 0.5)
		_boat.rotation.z = sin(_time * 1.2) * 0.03 * rock
		angler.position.y = BOAT_DECK_Y + bob

	_update_rod(delta)
	_update_angler_anim()
	var tip := _tip()

	# Reticle + power preview while reading the water.
	var reading := c.state == S.READ
	_reticle.visible = reading
	_power_ring.visible = reading and c.charging
	if reading:
		var pred := c.predicted_landing()
		_reticle.position = Vector3(pred.x, 0.08, pred.z)
		_reticle.scale = Vector3.ONE * (1.0 + 0.06 * sin(_time * 4.0))
		if c.charging:
			var now := c.predicted_landing(c.power)
			_power_ring.position = Vector3(now.x, 0.1, now.z)

	# Lure in the air or in the water.
	var lure_end := tip + Vector3(0.0, -0.45, 0.05)
	_lure_air.visible = false
	_lure_dot.visible = false
	match c.state:
		S.READ, S.ARRIVE:
			_lure_air.visible = true
			_lure_air.position = lure_end
		S.CAST:
			var p := FishingCast.arc_point(tip, c.cast_to, clampf(c.cast_t, 0.0, 1.0), 2.2 + c.aim_distance() * 0.12)
			_lure_air.visible = true
			_lure_air.position = p
			lure_end = p
		S.RETRIEVE, S.STRIKE:
			lure_end = Vector3(c.lure.pos.x, 0.02, c.lure.pos.z)
			_lure_dot.visible = true
			_lure_dot.position = Vector3(c.lure.pos.x, 0.0, c.lure.pos.z)
			var d := c.lure.depth()
			_lure_dot_mat.set_shader_parameter("opacity", lerpf(0.95, 0.25, clampf(d / 4.0, 0.0, 1.0)))
			_lure_dot.scale = Vector3.ONE * lerpf(0.5, 0.9, clampf(d / 4.0, 0.0, 1.0))
		S.FIGHT:
			if c.biter != null:
				lure_end = Vector3(c.biter.pos.x, 0.02, c.biter.pos.z)
		S.RESULT:
			lure_end = tip + Vector3(0.0, -0.7, 0.0)
	_update_line(tip, lure_end)
	_update_fish(delta)
	_update_ripples(delta)
	_update_hot_spots(delta)
	_update_camera(delta)


func _update_rod(delta: float) -> void:
	var c := controller
	var S := FishingController.State
	var pitch := -38.0
	var roll := 0.0
	var bend := 0.06
	var want_lean := 0.0
	if c.state == S.FIGHT and c.fight != null and c.fight.is_side_run():
		want_lean = 0.8 if c.fight.direction == FishFight.Dir.LEFT else -0.8
	_lean = lerpf(_lean, want_lean, clampf(4.0 * delta, 0.0, 1.0))
	match c.state:
		S.READ:
			if c.charging:
				pitch = lerpf(-38.0, 28.0, c.power)
		S.CAST:
			pitch = -55.0
		S.RETRIEVE:
			bend = 0.16 if c.lure.held else 0.08
			if c.biter != null and c.biter.state == FishAgent.State.NIBBLE:
				bend = 0.18 + 0.12 * absf(sin(_time * 28.0))
		S.STRIKE:
			bend = 0.5 + 0.06 * sin(_time * 40.0)
			pitch = -45.0
		S.FIGHT:
			if c.fight != null:
				bend = clampf(c.fight.tension, 0.0, 1.2) * 0.85
			pitch = -18.0
			roll = -_lean * 32.0
			if c.fight != null and c.fight.move == "shake":
				roll += sin(_time * 34.0) * 7.0
		S.RESULT:
			pitch = -10.0
			bend = 0.3
	_cast_kick = maxf(0.0, _cast_kick - delta * 3.0)
	pitch -= _cast_kick * 25.0
	_rod_kick = move_toward(_rod_kick, 0.0, delta * 2.5)
	bend = clampf(bend + _rod_kick * 0.35, 0.0, 1.15)
	pitch += _rod_kick * 8.0
	var k := clampf(10.0 * delta, 0.0, 1.0)
	_rod_pitch = lerpf(_rod_pitch, pitch, k)
	_rod_roll = lerpf(_rod_roll, roll, k)
	_rod_bend = lerpf(_rod_bend, bend, clampf(14.0 * delta, 0.0, 1.0))
	rod_pivot.rotation_degrees = Vector3(_rod_pitch, 0.0, _rod_roll)
	if rod_mat != null:
		rod_mat.set_shader_parameter("bend", _rod_bend)
		# Bend towards the water (rod-local), leaning with the pull.
		var pull_world := Vector3(0.0, -1.0, 0.6)
		if c.state in [S.RETRIEVE, S.STRIKE] and c.lure != null:
			pull_world = Vector3(c.lure.pos.x, 0.0, c.lure.pos.z) - rod_pivot.global_position
		elif c.biter != null and c.state == S.FIGHT:
			pull_world = Vector3(c.biter.pos.x, 0.0, c.biter.pos.z) - rod_pivot.global_position
		var local := rod_pivot.global_transform.basis.inverse() * pull_world
		var flat := Vector2(local.x, local.z)
		rod_mat.set_shader_parameter("bend_dir", flat.normalized() if flat.length() > 0.01 else Vector2(0.0, 1.0))


func _update_line(tip: Vector3, end: Vector3) -> void:
	if _line_inst == null or not _line_inst.visible:
		return
	var c := controller
	var S := FishingController.State
	var tension := 0.15
	if c.state == S.FIGHT and c.fight != null:
		tension = clampf(c.fight.tension, 0.0, 1.0)
	elif c.state in [S.RETRIEVE, S.STRIKE]:
		tension = 0.55 if c.lure.held or c.state == S.STRIKE else 0.12
	elif c.state == S.CAST:
		tension = 0.9
	var length := tip.distance_to(end)
	var sag := (1.0 - tension) * length * 0.12
	var col := RodModel.line_color(_rod_tiers.z)
	if c.state == S.FIGHT and c.fight != null and c.fight.tension > 0.92:
		col = Color(1.0, 0.75, 0.2, 0.95) if colorblind else Color(1.0, 0.45, 0.35, 0.95)
	var cam_pos := camera.global_position
	var segs := 18
	_line_mesh.clear_surfaces()
	_line_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in segs + 1:
		var t := float(i) / float(segs)
		var p := tip.lerp(end, t)
		p.y -= sag * 4.0 * t * (1.0 - t)
		var nxt := tip.lerp(end, minf(t + 0.05, 1.0))
		var along := (nxt - tip.lerp(end, maxf(t - 0.05, 0.0))).normalized()
		var to_cam := (cam_pos - p).normalized()
		var side := along.cross(to_cam).normalized()
		var w := 0.006 + 0.0011 * cam_pos.distance_to(p)
		_line_mesh.surface_set_color(col)
		_line_mesh.surface_add_vertex(p - side * w)
		_line_mesh.surface_set_color(col)
		_line_mesh.surface_add_vertex(p + side * w)
	_line_mesh.surface_end()


func _is_occluded_by_boat(world_pos: Vector3) -> bool:
	if _boat == null or camera == null:
		return false
	var bp := _boat.global_position
	var bmin := Vector3(bp.x - 2.05, -0.1, bp.z - 1.8)
	var bmax := Vector3(bp.x + 2.05, 1.32, bp.z + 1.85)
	var orig := camera.global_position
	var dir := world_pos - orig
	var tmin := 0.0
	var tmax := 1.0
	for axis in 3:
		var o := orig[axis]
		var d := dir[axis]
		var lo := bmin[axis]
		var hi := bmax[axis]
		if absf(d) < 0.0001:
			if o < lo or o > hi:
				return false
		else:
			var t1 := (lo - o) / d
			var t2 := (hi - o) / d
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return false
	return true


func _update_fish(delta: float) -> void:
	var c := controller
	_live_agents.clear()
	for a in c.pond.agents:
		_live_agents[a] = true
		if not _shadows.has(a):
			_shadows[a] = _make_shadow(a)
		var s: Dictionary = _shadows[a]
		var mi: MeshInstance3D = s["mesh"]
		var mat: ShaderMaterial = s["mat"]
		var depth := maxf(-a.pos.y, 0.0)
		var depth_t := clampf(depth / 6.0, 0.0, 1.0)
		mi.position = a.pos
		# The true length is hard to read at 10-18 m, so every fish gets a
		# 1.65x visual lift with a readable floor and a cap for the legends.
		mi.scale = Vector3.ONE * clampf(a.length_cm / 100.0 * 1.65, 0.38, 2.4)
		if a.heading.length_squared() > 0.001:
			mi.rotation.y = atan2(-a.heading.z, a.heading.x)
		var fade := float(s["fade"])
		var blocked := a.state != FishAgent.State.HOOKED and _is_occluded_by_boat(a.pos)
		if blocked:
			fade = maxf(0.0, fade - delta * 6.0)
		else:
			fade = minf(1.0, fade + delta * 2.0)
		s["fade"] = fade
		var op := lerpf(0.95, 0.80, depth_t) * fade
		if a.state == FishAgent.State.FLEE:
			op *= 0.7
		mi.visible = op > 0.02
		var prev_op := float(s.get("op", -1.0))
		if absf(op - prev_op) > 0.005:
			s["op"] = op
			mat.set_shader_parameter("opacity", op)
		var df := depth_t * 0.38
		if absf(df - float(s.get("df", -1.0))) > 0.005:
			s["df"] = df
			mat.set_shader_parameter("depth_fade", df)
		var rush := 2.0 if a.state in [FishAgent.State.FLEE, FishAgent.State.HOOKED] else 1.0
		var spd := float(a.species.get("swim_speed", 0.8)) * 4.5 * rush
		if absf(spd - float(s.get("spd", -1.0))) > 0.01:
			s["spd"] = spd
			mat.set_shader_parameter("swim_speed", spd)
		var hl := 0.25 if a.state == FishAgent.State.HOOKED else 0.0
		if absf(hl - float(s.get("hl", -1.0))) > 0.005:
			s["hl"] = hl
			mat.set_shader_parameter("highlight", hl)
		var icon: Label3D = s["icon"]
		var which := a.interest_icon()
		icon.visible = which > 0
		if which > 0:
			icon.scale = Vector3.ONE * (lerpf(0.75, 1.25, a.interest) if which == 1 else 1.1)
			var prev_which := int(s.get("icon_which", -1))
			var prev_mood := int(s.get("icon_mood", -99))
			if which != prev_which or a.mood != prev_mood:
				s["icon_which"] = which
				s["icon_mood"] = a.mood
				match which:
					3:
						icon.text = "!"
						icon.modulate = Color(1.0, 0.85, 0.25)
					2:
						icon.text = "..."
						icon.modulate = Color(0.99, 0.96, 0.90)
					_:
						# Grows with interest; pale and small means it is losing interest.
						icon.text = "?"
						icon.modulate = Color(1.0, 0.88, 0.45) if a.mood > 0 else (Color(0.70, 0.78, 0.84) if a.mood < 0 else Color(0.88, 0.95, 1.0))
			match which:
				3:
					icon.position = Vector3(a.pos.x, 0.85 + 0.08 * sin(_time * 12.0), a.pos.z)
				2:
					icon.position = Vector3(a.pos.x, 0.75 + 0.05 * sin(_time * 8.0), a.pos.z)
				_:
					icon.position = Vector3(a.pos.x, 0.72 + 0.04 * sin(_time * 5.0), a.pos.z)
	if _shadows.size() > _live_agents.size():
		for k in _shadows.keys():
			if not _live_agents.has(k):
				_free_shadow(k)
				_shadows.erase(k)

	# Jumping hooked fish and the landed fish on the line.
	var S := FishingController.State
	# A move announces itself on the water before it starts.
	if c.state == S.FIGHT and c.fight != null and c.fight.tell != "" and c.biter != null:
		_tell_splash_t -= delta
		if _tell_splash_t <= 0.0:
			_tell_splash_t = 0.22
			_splash(Vector3(c.biter.pos.x, 0.0, c.biter.pos.z), 0.7)
	_fish_model.visible = false
	if c.state == S.FIGHT and c.fight != null and c.fight.jumping and c.biter != null:
		var ph := 1.0 - c.fight._jump_t / FishFight.JUMP_TIME
		_set_model_fish(_fish_model, c.biter.species, c.biter.morph, c.biter.length_cm, 1.0, 0.095, 16.0)
		_fish_model.visible = true
		_fish_model.position = Vector3(c.biter.pos.x, sin(ph * PI) * 1.35 - 0.1, c.biter.pos.z)
		_fish_model.rotation = Vector3(cos(ph * PI) * 0.9, _time * 0.5, 0.0)
		if ph < 0.05 or ph > 0.95:
			_splash(Vector3(c.biter.pos.x, 0.0, c.biter.pos.z), 0.6)
	elif c.state == S.RESULT and not c.last_entry.is_empty():
		var sp := c.db.get_by_id(str(c.last_entry.get("species_id", "")))
		if not sp.is_empty():
			_set_model_fish(_fish_model, sp, str(c.last_entry.get("morph", "normal")), float(c.last_entry.get("length_cm", 0.0)), 0.85, 0.055, 10.5)
			_fish_model.visible = true
			_fish_model.position = _tip() + Vector3(0.0, -0.7, 0.0)
			_fish_model.rotation = Vector3(PI * 0.5, _time * 1.5, 0.0)


## The angler holds up the fish just landed, for photo mode (#110). The view
## stands still meanwhile, so everything put away here comes back by itself on
## the next frame; only the turn and the pose are given back.
func pose_catch(on: bool) -> void:
	var at_sea := _boat != null
	if on == _posing:
		return
	_posing = on
	if at_sea: # with the open sea behind instead of the bow
		angler.rotation.y += PI if on else -PI
		angler.position.y += PHOTO_STEP if on else -PHOTO_STEP
	rod_pivot.visible = not on
	_line_inst.visible = not on
	if _owner_anim != null:
		_owner_anim.clear_procedural_offsets()
		_owner_anim.set_state("Carry" if on else "FishHoldRod", true)
		_last_anim_state = "FishHoldRod"
		_owner_anim.anim_tree.advance(0.0)
	if not on:
		return
	for prop: Node3D in [_lure_air, _lure_dot, _reticle, _power_ring, _net_prop, _gaff_prop, _jump_fish]:
		if prop != null:
			prop.visible = false
	for shadow: Dictionary in _shadows.values(): # drawn over everything, hulls too
		(shadow["mesh"] as Node3D).visible = false
		(shadow["icon"] as Node3D).visible = false
	var sp := controller.db.get_by_id(str(controller.last_entry.get("species_id", "")))
	if sp.is_empty():
		return
	_set_model_fish(_fish_model, sp, str(controller.last_entry.get("morph", "normal")), float(controller.last_entry.get("length_cm", 0.0)), 0.85, 0.0, 0.0)
	var flat := str(sp.get("body", "")) == "flat"
	var size := _fish_model.mesh.get_aabb().size
	var shown := minf(maxf(_fish_model.scale.x, CATCH_MIN_LENGTH), CATCH_MAX_TALL / maxf(size.z if flat else size.y, 0.01))
	_fish_model.scale = Vector3.ONE * shown
	_fish_model.visible = true
	_fish_model.position = angler.transform * _catch_offset(size * shown, flat)
	_fish_model.rotation = Vector3(0.0, angler.rotation.y, 0.0)
	if flat: # its broad side to the camera
		_fish_model.rotate_object_local(Vector3.RIGHT, PI * 0.5)


## Where a fish of this size rests against the fingertips, seen from the angler.
static func _catch_offset(size: Vector3, flat: bool) -> Vector3:
	var tall := size.z if flat else size.y
	var deep := size.y if flat else size.z
	var lift := minf(maxf(0.0, tall * 0.5 - CATCH_DROP), CATCH_TOP - CATCH_IN_HANDS.y - tall * 0.5)
	return CATCH_IN_HANDS + Vector3(0.0, lift, deep * 0.5)


## Places the generated fish mesh and wet surface shader on a model node, scaled
## to the catch length. Reuses the mesh and ShaderMaterial until species/morph changes.
func _set_model_fish(mi: MeshInstance3D, sp: Dictionary, morph: String, length_cm: float, size: float, flop_amp: float = 0.0, flop_speed: float = 11.0) -> void:
	var key := "%s|%s" % [str(sp.get("id", "fish")), morph]
	var mat := mi.material_override as ShaderMaterial
	if mat == null or str(mi.get_meta("fish_mat_key", "")) != key:
		mi.mesh = FishMeshBuilder.mesh_for(sp, morph)
		mat = FishMaterials.surface_material(sp, morph, true)
		mi.material_override = mat
		mi.set_meta("fish_mat_key", key)
		mi.set_meta("fish_flop_amp", -1.0)
		mi.set_meta("fish_flop_speed", -1.0)
	var body := str(sp.get("body", "slim"))
	var use_flop := 0.0 if (_calm or body in ["lobster", "crab"]) else flop_amp
	if not is_equal_approx(float(mi.get_meta("fish_flop_amp", -1.0)), use_flop):
		mat.set_shader_parameter("flop_amp", use_flop)
		mi.set_meta("fish_flop_amp", use_flop)
	if not is_equal_approx(float(mi.get_meta("fish_flop_speed", -1.0)), flop_speed):
		mat.set_shader_parameter("flop_speed", flop_speed)
		mi.set_meta("fish_flop_speed", flop_speed)
	var metres := clampf(length_cm / 100.0, 0.25, 1.6)
	mi.scale = Vector3.ONE * metres * size


func _is_low_effects() -> bool:
	var settings := get_node_or_null("/root/Settings")
	if settings != null and settings.has_method("is_low_effects"):
		return bool(settings.call("is_low_effects"))
	return false


func _make_shadow(a: FishAgent) -> Dictionary:
	var mi := MeshInstance3D.new()
	mi.name = "Fish"
	mi.mesh = FishMeshBuilder.mesh_for(a.species, a.morph)
	var phase := fposmod(a.pos.x * 3.7 + a.pos.z * 2.3, TAU)
	var mat := FishMaterials.swim_material(a.species, a.morph, phase, _is_low_effects())
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var icon := Label3D.new()
	icon.name = "Interest"
	icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	icon.no_depth_test = true
	icon.font_size = 72
	icon.pixel_size = 0.006
	icon.outline_size = 14
	icon.outline_modulate = Color(0.06, 0.1, 0.14)
	icon.visible = false
	add_child(icon)
	return {"mesh": mi, "mat": mat, "icon": icon, "fade": 0.0}


func _free_shadow(a: Variant) -> void:
	var s: Dictionary = _shadows[a]
	(s["mesh"] as Node).queue_free()
	(s["icon"] as Node).queue_free()


func _update_ripples(delta: float) -> void:
	var clues := controller.pond.clue_points()
	_update_birds(delta, clues)
	_update_jumps(delta, clues)
	# Shallow schools ring the surface now and then.
	while _ripples.size() < clues.size():
		var mi := _flat_quad("Ripple", 1.0, true)
		(mi.material_override as ShaderMaterial).set_shader_parameter("tint", Color(0.9, 0.97, 1.0))
		add_child(mi)
		_ripples.append({"mesh": mi, "t": randf() * 3.0, "is_legend": false})
	for i in _ripples.size():
		var r: Dictionary = _ripples[i]
		var mi: MeshInstance3D = r["mesh"]
		if i >= clues.size():
			mi.visible = false
			continue
		var clue: Dictionary = clues[i]
		var is_legend := bool(clue.get("legend", false))
		var shallow := bool(clue.get("ripples", false)) or is_legend
		r["t"] = float(r["t"]) + delta
		var period := 2.0 if is_legend else 3.2
		var ph := fmod(float(r["t"]), period) / (1.5 if is_legend else 1.4)
		mi.visible = shallow and ph < 1.0
		if mi.visible:
			if bool(r.get("is_legend", false)) != is_legend:
				r["is_legend"] = is_legend
				(mi.material_override as ShaderMaterial).set_shader_parameter("tint", Color(1.0, 0.84, 0.34) if is_legend else Color(0.9, 0.97, 1.0))
			var p: Vector3 = clue["pos"]
			mi.position = Vector3(p.x, 0.0, p.z)
			mi.scale = Vector3.ONE * lerpf(0.4, 1.8, ph) * (0.7 + 0.15 * float(clue["size"]))
			(mi.material_override as ShaderMaterial).set_shader_parameter("opacity", (1.0 - ph) * 0.28)


func _ensure_hot_spot_marks(count: int) -> void:
	while _hot_marks.size() < count:
		var ring := _flat_quad("HotSpotRing", 1.0, true)
		(ring.material_override as ShaderMaterial).set_shader_parameter("tint", FOAM)
		ring.visible = false
		add_child(ring)
		var bubbles := _particles("HotSpotBubbles", 22, 1.3)
		bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
		bubbles.emission_sphere_radius = FishPond.HOT_RADIUS * 0.6
		bubbles.direction = Vector3.UP
		bubbles.spread = 20.0
		bubbles.initial_velocity_min = 0.25
		bubbles.initial_velocity_max = 0.7
		bubbles.gravity = Vector3(0.0, -0.9, 0.0)
		bubbles.scale_amount_min = 0.6
		bubbles.scale_amount_max = 1.5
		bubbles.visible = false
		add_child(bubbles)
		_hot_marks.append({"ring": ring, "bubbles": bubbles, "t": float(_hot_marks.size()) * 0.9})


## Bubbling patches the pond moves around: fish bite faster inside them.
func _update_hot_spots(delta: float) -> void:
	var spots := controller.pond.hot_spots
	_ensure_hot_spot_marks(spots.size())
	var hide := controller.state in [FishingController.State.RESULT, FishingController.State.SUMMARY]
	for i in _hot_marks.size():
		var m := _hot_marks[i]
		var ring: MeshInstance3D = m["ring"]
		var bubbles: CPUParticles3D = m["bubbles"]
		var on := i < spots.size() and not hide
		ring.visible = on
		bubbles.visible = on
		if not on:
			continue
		m["t"] = fmod(float(m["t"]) + delta, 2.4)
		var ph := float(m["t"]) / 2.4
		var p: Vector3 = spots[i]["pos"]
		ring.position = Vector3(p.x, 0.16, p.z) # above the wave crests
		ring.scale = Vector3.ONE * lerpf(1.4, FishPond.HOT_RADIUS * 2.0, ph)
		(ring.material_override as ShaderMaterial).set_shader_parameter("opacity", sin(ph * PI) * 0.2)
		bubbles.position = Vector3(p.x, 0.0, p.z)


# --- Jumping fish (water-reading clue) ---------------------------------------

const JUMP_TIME: float = 0.9
const JUMP_HEIGHT: float = 1.1


## A fish leaps clear of a shallow school now and then, so a splash in open
## water means fish right there.
func _update_jumps(delta: float, clues: Array[Dictionary]) -> void:
	if _jump_fish == null:
		return
	if _jump_t < 0.0:
		_next_jump -= delta
		if _next_jump > 0.0:
			return
		var shallow: Array[Dictionary] = []
		for cl in clues:
			if bool(cl.get("ripples", false)):
				shallow.append(cl)
		if shallow.is_empty():
			_next_jump = 0.5
			return
		var clue: Dictionary = shallow[randi() % shallow.size()]
		var sp := controller.db.get_by_id(str(clue.get("species_id", "")))
		if not sp.is_empty():
			_set_model_fish(_jump_fish, sp, "normal", float(sp.get("base_length_cm", 30.0)), 1.0, 0.085, 15.0)
			_jump_fish.scale = Vector3.ONE * clampf(float(sp.get("base_length_cm", 30.0)) / 100.0, 0.3, 0.9)
		var c: Vector3 = clue["pos"]
		var angle := randf() * TAU
		_jump_from = c + Vector3(cos(angle), 0.0, sin(angle)) * 0.6
		_jump_to = _jump_from + Vector3(cos(angle + PI * 0.5), 0.0, sin(angle + PI * 0.5)) * 1.8
		_jump_t = 0.0
		_jump_fish.visible = true
		_splash(_jump_from, 0.45)
	_jump_t += delta / JUMP_TIME
	if _jump_t >= 1.0:
		_jump_t = -1.0
		_jump_fish.visible = false
		_next_jump = randf_range(4.0, 9.0)
		_splash(_jump_to, 0.45)
		return
	var p := _jump_from.lerp(_jump_to, _jump_t)
	p.y = sin(_jump_t * PI) * JUMP_HEIGHT - 0.1
	_jump_fish.position = p
	# Nose +X follows the arc: yaw along the leap, pitch up on the way out.
	var flat := (_jump_to - _jump_from).normalized()
	_jump_fish.rotation = Vector3(0.0, atan2(-flat.z, flat.x), cos(_jump_t * PI) * 0.7)


# --- Diving birds (water-reading clue) ---------------------------------------

const GULLS_PER_FLOCK: int = 3
const GULL_HEIGHT: float = 2.2 # below the camera (eye ~4.4 m), so flocks read against the water
const DIVE_DOWN: float = 0.55
const DIVE_UP: float = 1.1


## Gulls circle over the schools the pond flags with birds and dive into
## them now and then, so a splash under a gull means fish right there.
func _update_birds(delta: float, clues: Array[Dictionary]) -> void:
	_live_flocks.clear()
	for clue in clues:
		if not bool(clue.get("birds", false)):
			continue
		var id := int(clue["id"])
		_live_flocks[id] = true
		if not _flocks.has(id):
			_flocks[id] = _make_flock()
		var center: Vector3 = clue["pos"]
		for g in _flocks[id]:
			_step_gull(g, center, delta)
	if _flocks.size() > _live_flocks.size():
		for id in _flocks.keys():
			if not _live_flocks.has(id):
				# The school is gone: the birds fly off.
				for g in _flocks[id]:
					var n: Node3D = g["node"]
					var tw := create_tween()
					tw.tween_property(n, "position", n.position + Vector3(randf_range(-6, 6), 6.0, 8.0), 1.6)
					tw.tween_callback(n.queue_free)
				_flocks.erase(id)


func _step_gull(g: Dictionary, center: Vector3, delta: float) -> void:
	var n: Node3D = g["node"]
	g["angle"] = float(g["angle"]) + float(g["speed"]) * delta
	var a := float(g["angle"])
	var circle := Vector3(center.x + cos(a) * float(g["radius"]), GULL_HEIGHT + sin(a * 2.0) * 0.3, center.z + sin(a) * float(g["radius"]))
	var dive_t := float(g["dive_t"])
	var flap := 9.0
	if dive_t < 0.0:
		g["wait"] = float(g["wait"]) - delta
		n.position = circle
		if float(g["wait"]) <= 0.0:
			g["dive_t"] = 0.0
			g["dive_from"] = circle
	else:
		dive_t += delta
		g["dive_t"] = dive_t
		var from: Vector3 = g["dive_from"]
		var hit := Vector3(center.x, 0.05, center.z)
		if dive_t < DIVE_DOWN:
			var t := dive_t / DIVE_DOWN
			n.position = from.lerp(hit, t * t)
			flap = 0.0
		else:
			if not bool(g["splashed"]):
				g["splashed"] = true
				_splash(hit, 0.45)
			var t := clampf((dive_t - DIVE_DOWN) / DIVE_UP, 0.0, 1.0)
			n.position = hit.lerp(circle, 1.0 - pow(1.0 - t, 2.0))
			flap = 14.0
			if t >= 1.0:
				g["dive_t"] = -1.0
				g["splashed"] = false
				g["wait"] = randf_range(3.0, 7.0)
	# Face the direction of travel.
	var prev: Vector3 = g["prev"]
	var vel := n.position - prev
	g["prev"] = n.position
	if vel.length_squared() > 0.000001:
		n.look_at(n.position + vel, Vector3.UP)
	var w := sin(_time * flap + float(g["radius"]) * 3.0) * 0.5 if flap > 0.0 else -0.9
	(g["mat"] as ShaderMaterial).set_shader_parameter("wing_angle", w)


func _make_flock() -> Array:
	# Reuse cached vertex-colored gull mesh & wing-flap shader so new flocks allocate zero meshes/shaders (#249, #252).
	var flap_shader := _get_gull_shader()
	var gull_mesh := _get_gull_mesh()
	var flock: Array = []
	for i in GULLS_PER_FLOCK:
		var mi := MeshInstance3D.new()
		mi.name = "Gull"
		mi.mesh = gull_mesh
		var mat := ShaderMaterial.new()
		mat.shader = flap_shader
		mat.set_shader_parameter("hinge_x", 0.06)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		flock.append({
			"node": mi, "mat": mat,
			"angle": TAU * float(i) / GULLS_PER_FLOCK, "radius": randf_range(1.0, 1.8),
			"speed": randf_range(0.9, 1.3) * (1.0 if i % 2 == 0 else -1.0),
			"dive_t": -1.0, "wait": randf_range(1.0, 5.0) + float(i) * 1.5,
			"dive_from": Vector3.ZERO, "splashed": false, "prev": Vector3.ZERO,
		})
	return flock


func _update_camera(delta: float) -> void:
	if camera == null or not camera.current:
		return
	var c := controller
	var S := FishingController.State
	var target := _cam_focus
	if c.state in [S.RETRIEVE, S.STRIKE]:
		target = _cam_focus.lerp(Vector3(c.lure.pos.x, 0.0, c.lure.pos.z), 0.15)
	elif c.state == S.FIGHT and c.biter != null:
		target = _cam_focus.lerp(Vector3(c.biter.pos.x, 0.0, c.biter.pos.z), 0.25)
	elif c.state == S.READ:
		target = _cam_focus.lerp(c.aim_target, 0.15)
	_punch = move_toward(_punch, 0.0, delta * 2.6)
	_shake = move_toward(_shake, 0.0, delta * 3.2)
	var fov := FOV
	if c.state == S.FIGHT and not _calm:
		fov = FOV_LAST_STAND if c.fight != null and c.fight.last_stand else FOV_FIGHT
	camera.fov = lerpf(camera.fov, fov - _punch * 3.0, clampf(5.0 * delta, 0.0, 1.0))
	_look = _look.lerp(target, clampf(2.5 * delta, 0.0, 1.0))
	if camera.global_position.distance_to(_cam_base.origin) < 0.05:
		var shake := Vector3.ZERO
		var jolt := _shake * 0.035
		if c.state == S.FIGHT and c.fight != null and c.fight.tension > 0.9 and not _calm:
			jolt = maxf(jolt, 0.015)
		if jolt > 0.0:
			shake = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * jolt
		camera.global_transform = Transform3D(Basis.IDENTITY, _cam_base.origin + shake).looking_at(_look, Vector3.UP)


## Droplets thrown up at a spot on the water.
func _spray(at: Vector3, strength: float) -> void:
	var p := _sprays[_spray_i]
	_spray_i = (_spray_i + 1) % _sprays.size()
	p.position = Vector3(at.x, 0.05, at.z)
	p.initial_velocity_min = 1.6 * strength
	p.initial_velocity_max = 4.2 * strength
	p.restart()


func _particles(node_name: String, amount: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = node_name
	p.amount = amount
	p.lifetime = life
	p.mesh = _get_particle_mesh()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _splash(at: Vector3, strength: float) -> void:
	var s := _splashes[_splash_i]
	_splash_i = (_splash_i + 1) % _splashes.size()
	if s.has_meta("_splash_tw"):
		var prev := s.get_meta("_splash_tw") as Tween
		if prev != null and prev.is_valid():
			prev.kill()
	s.visible = true
	s.position = Vector3(at.x, 0.08, at.z)
	s.scale = Vector3.ONE * 0.3
	var m := s.material_override as StandardMaterial3D
	m.albedo_color.a = 0.85
	var tw := create_tween().set_parallel(true)
	s.set_meta("_splash_tw", tw)
	tw.tween_property(s, "scale", Vector3(2.0, 1.0, 2.0) * strength, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.7)


func _flat_quad(node_name: String, size: float, dot: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = _get_quad_mesh(size)
	var m := ShaderMaterial.new()
	m.shader = SHADOW_SHADER
	m.set_shader_parameter("dot", dot)
	m.render_priority = 1
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _ring(node_name: String, radius: float, color: Color, shared_mesh: TorusMesh = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	if shared_mesh != null:
		mi.mesh = shared_mesh
	else:
		var tm := TorusMesh.new()
		tm.inner_radius = radius * 0.86
		tm.outer_radius = radius
		tm.rings = 24
		tm.ring_segments = 4
		mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_BACK
	m.albedo_color = color
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

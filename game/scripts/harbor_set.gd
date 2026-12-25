class_name HarborSet
extends Node3D
## Static + ambient set dressing for the harbor diorama:
## plank-by-plank pier deck, pilings, quay shoreline with pines and rocks, lanterns, lighthouse,
## props (barrels, crates, rope, life ring, flag), and ambient life (buoys, gulls, jumping fish,
## rowboat). Gameplay positions match HarborDiorama / hitboxes; this is purely visual.

signal gull_stole_fish(world_pos: Vector3)

const DECK_Y := 0.90
const FINGER_Y := 0.80
const PIER_RECT := Rect2(-5.5, -4.3, 11.0, 8.6)        # x, z, w, d
const FINGER_RECT := Rect2(2.6, 3.3, 3.2, 4.2)
const IslandSetScript := preload("res://scripts/island_set.gd")
const TownSetScript := preload("res://scripts/town_set.gd")
const LIGHTHOUSE_POS := Vector3(10.4, 0.0, -1.6)
const BEAM_LENGTH := 18.0
const BEAM_TURN := 0.55 # rad/s, a flash about every six seconds
const GULL_PERCH_SPOTS: Array[Vector3] = [
	Vector3(-4.6, 1.38, 3.95),
	Vector3(2.75, 2.02, 6.6),
	Vector3(5.6, 1.56, 7.2),
	Vector3(-1.4, 1.38, 3.95),
]
const GULL_STEAL_SPOT := Vector3(0.2, 1.35, 3.6)
const GULL_STALE_STEAL_SPOT := Vector3(2.4, 1.38, 1.85)
const COLD_STORE_ORBIT := Vector3(3.0, 0.0, 1.2)

var time_of_day: TimeOfDay
var _island: Node3D
var _town: Node3D
var _tier_root: Node3D
var _tier_pieces: Array[Dictionary] = []
var _tier: int = 1
var _lighthouse_light: OmniLight3D
var _lighthouse_glass: StandardMaterial3D
var _lighthouse_beam_mat: ShaderMaterial
var _lighthouse_sweep: SpotLight3D
var _beam_glow: float = 0.0
var _flowers_full: int = -1
var _lighthouse_flare: MeshInstance3D
var _lighthouse_flare_mat: StandardMaterial3D
var _lighthouse_open: bool = false
var _time: float = 0.0
var _rng := RandomNumberGenerator.new()
var _bobbers: Array[Dictionary] = []     # { node, base_y, phase, amp, roll }
var _gulls: Array[Dictionary] = []       # { node, center, radius, height, speed, phase, wings, state, ... }
var _gull_steal_cooldown: float = 34.0
var _stale_crate_count: int = 0
var _d_grade_present: bool = false
var _flags: Array[Node3D] = []
var _flag_mats: Array[ShaderMaterial] = []
var _cranes: Array[Dictionary] = []      # { jib, hook_pivot, base_yaw, amp, speed, phase }
var _wind_vec: Vector2 = Vector2(0.45, 0.08)
var _wave_mult: float = 1.0
var _beam: Node3D
var _jump_fish: Node3D
var _jump_t: float = -1.0
var _jump_from: Vector3
var _jump_to: Vector3
var _next_jump: float = 3.0
var _splash: MeshInstance3D
var _static_blob_shadows: Array[Dictionary] = []


func build(p_time_of_day: TimeOfDay) -> void:
	time_of_day = p_time_of_day
	_rng.seed = 4242
	_static_blob_shadows.clear()
	_build_deck()
	_build_finger_pier()
	_build_pilings()
	_build_island()
	_build_shore()
	_build_lighthouse()
	_build_lanterns()
	_build_props()
	_build_static_blob_shadows()
	_build_water_life()
	_build_gulls()
	_build_town()
	_build_tier_pieces()
	add_child(SeaBackdrop.harbor_ring("skarra"))
	apply_tier(1, false)


## Flowers are gone in winter and nearly over in autumn (#116).
func set_season(season: String) -> void:
	var flowers := find_child("Wildflowers", true, false) as MultiMeshInstance3D
	if _flowers_full < 0:
		var count := flowers.multimesh.visible_instance_count
		_flowers_full = count if count >= 0 else flowers.multimesh.instance_count
	flowers.visible = season != "winter"
	flowers.multimesh.visible_instance_count = int(float(_flowers_full) * (0.25 if season == "autumn" else 1.0))


func _process(delta: float) -> void:
	_time += delta
	for b in _bobbers:
		var n: Node3D = b["node"]
		if not is_instance_valid(n):
			continue
		var ph: float = b["phase"]
		n.position.y = float(b["base_y"]) + sin(_time * 1.7 + ph) * float(b["amp"]) * _wave_mult
		n.rotation.z = sin(_time * 1.3 + ph) * float(b["roll"]) * _wave_mult
		n.rotation.x = cos(_time * 1.1 + ph) * float(b["roll"]) * 0.7 * _wave_mult

	_update_gulls(delta)
	_update_cranes()

	var wind_spd := clampf(_wind_vec.length(), 0.25, 3.5)
	var wind_yaw := atan2(-_wind_vec.y, _wind_vec.x) if _wind_vec.length_squared() > 0.001 else 0.0
	for f in _flags:
		f.rotation.y = wind_yaw + sin(_time * (2.0 + wind_spd * 1.4) + f.position.x) * (0.14 + wind_spd * 0.08)

	_update_lighthouse(delta)
	_update_jump_fish(delta)


## Photo mode changes the hour while the harbor stands still.
func refresh_lighthouse() -> void:
	_update_lighthouse(1.0)


## The beam turns and the lamp flares each time it sweeps past the camera.
func _update_lighthouse(delta: float) -> void:
	if _beam == null or time_of_day == null:
		return
	var lit := time_of_day.is_night() or time_of_day.time >= 0.70 or time_of_day.get_weather_id() in ["fog", "storm"]
	_beam_glow = move_toward(_beam_glow, 1.0 if lit else 0.0, delta * 1.5)
	_beam.visible = lit or _beam_glow > 0.0
	_lighthouse_flare.visible = _beam.visible
	if not _beam.visible:
		return
	_beam.rotation.y = _time * BEAM_TURN
	var toward := 0.0
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var to_cam := cam.global_basis.z
		to_cam.y = 0.0
		toward = pow(absf(_beam.global_basis.x.normalized().dot(to_cam.normalized())), 10.0)
	_lighthouse_beam_mat.set_shader_parameter("strength", _beam_glow * (0.62 if _lighthouse_open else 0.34))
	_lighthouse_flare_mat.albedo_color.a = _beam_glow * (0.42 if _lighthouse_open else 0.26) * (1.0 + 0.9 * toward)
	_lighthouse_flare.scale = Vector3.ONE * (1.0 + 0.5 * toward)
	_lighthouse_sweep.visible = _lighthouse_open and _high_effects()
	_lighthouse_sweep.light_energy = 3.0 * _beam_glow


func _high_effects() -> bool:
	var settings := get_node_or_null("/root/Settings")
	return settings == null or not bool(settings.call("is_low_effects"))


func set_weather_wind(wind_vec: Vector2, wave_height: float = 0.07) -> void:
	_wind_vec = wind_vec
	_wave_mult = clampf(wave_height / 0.07, 0.65, 2.8)
	var strength := clampf(wind_vec.length(), 0.2, 3.5)
	for fm in _flag_mats:
		fm.set_shader_parameter("wind_strength", strength)
		fm.set_shader_parameter("wind_dir", wind_vec.normalized() if wind_vec.length_squared() > 0.001 else Vector2(1.0, 0.0))
	if _town != null and _town.has_method("set_weather_wind"):
		_town.call("set_weather_wind", wind_vec)


# ---------------------------------------------------------------- deck ----

func _build_deck() -> void:
	# Individual planks (MultiMesh with per-plank colour variation)
	var plank_w := 0.40
	var gap := 0.035
	var rows := int(floor(PIER_RECT.size.y / (plank_w + gap)))
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var scales: Array[Vector3] = []
	for r in range(rows):
		var z := PIER_RECT.position.y + (plank_w + gap) * (float(r) + 0.5) + gap * 0.5
		var x := PIER_RECT.position.x
		var stagger := 1.3 if r % 2 == 0 else 2.6
		var seg_len := stagger
		while x < PIER_RECT.end.x - 0.05:
			var len := minf(seg_len, PIER_RECT.end.x - x)
			transforms.append(Transform3D(Basis.IDENTITY, Vector3(x + len * 0.5, DECK_Y - 0.06 + _rng.randf_range(-0.012, 0.012), z)))
			scales.append(Vector3(len - gap, 0.12, plank_w))
			colors.append(_plank_color())
			x += len
			seg_len = _rng.randf_range(2.4, 3.8)
	add_child(_plank_multimesh("DeckPlanks", transforms, scales, colors))


func _build_finger_pier() -> void:
	var r := FINGER_RECT
	var plank_w := 0.36
	var gap := 0.04
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var scales: Array[Vector3] = []
	var cols := int(floor(r.size.x / (plank_w + gap)))
	for c in range(cols):
		var x := r.position.x + (plank_w + gap) * (float(c) + 0.5) + 0.05
		transforms.append(Transform3D(Basis.IDENTITY, Vector3(x, FINGER_Y - 0.05, r.get_center().y + 0.1)))
		scales.append(Vector3(plank_w, 0.1, r.size.y + 0.2))
		colors.append(_plank_color())
	add_child(_plank_multimesh("FingerPlanks", transforms, scales, colors))


func _plank_color() -> Color:
	var base := HarborArt.TIMBER.lerp(HarborArt.TIMBER_LIGHT, _rng.randf_range(0.0, 0.8))
	base = base.lerp(Color(0.52, 0.50, 0.46), _rng.randf_range(0.0, 0.35)) # weathered grey
	return base.darkened(_rng.randf_range(0.0, 0.12))


func _plank_multimesh(node_name: String, transforms: Array[Transform3D], scales: Array[Vector3], colors: Array[Color]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	mm.mesh = bm
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		var t := transforms[i]
		t.basis = Basis.from_scale(scales[i])
		mm.set_instance_transform(i, t)
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.92
	m.metallic_specular = 0.2
	mmi.material_override = m
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


func _build_pilings() -> void:
	var wood := HarborArt.mat(HarborArt.PILING, 0.95)
	var algae := HarborArt.mat(Color(0.20, 0.27, 0.20), 0.95)
	var points: Array[Vector3] = []
	var r := PIER_RECT
	var nx := 6
	var nz := 5
	for i in range(nx + 1):
		var x := lerpf(r.position.x, r.end.x, float(i) / float(nx))
		points.append(Vector3(x, 0.0, r.position.y))
		points.append(Vector3(x, 0.0, r.end.y))
	for j in range(1, nz):
		var z := lerpf(r.position.y, r.end.y, float(j) / float(nz))
		points.append(Vector3(r.position.x, 0.0, z))
		points.append(Vector3(r.end.x, 0.0, z))
	var f := FINGER_RECT
	for j in range(1, 4):
		var z := f.position.y + float(j) * f.size.y / 3.0
		points.append(Vector3(f.position.x, 0.0, z))
		points.append(Vector3(f.end.x, 0.0, z))
	# Batched: two MultiMesh draw calls instead of ~80 separate meshes (WebGL2 draw-call budget).
	var pile_xf: Array[Transform3D] = []
	var algae_xf: Array[Transform3D] = []
	for p in points:
		var top := DECK_Y + 0.22 if p.z <= r.end.y + 0.01 else FINGER_Y + 0.1
		var h := top + 1.6
		pile_xf.append(Transform3D(Basis.from_scale(Vector3(1.0, h, 1.0)), Vector3(p.x, top - h * 0.5, p.z)))
		algae_xf.append(Transform3D(Basis.from_scale(Vector3(1.12, 0.42, 1.12)), Vector3(p.x, 0.02, p.z)))
	var pilings := _cylinder_multimesh("Pilings", pile_xf, 0.17, wood)
	pilings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pilings)
	var algae_mm := _cylinder_multimesh("PilingAlgae", algae_xf, 0.17, algae)
	algae_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(algae_mm)

	# Bollards record contact shadows; geometry is merged in _build_props().
	for bx in [-4.6, -1.4]:
		_static_blob_shadows.append({"pos": Vector3(float(bx), DECK_Y + 0.015, r.end.y - 0.35), "radius": 0.32, "strength": 0.35})


func _cylinder_multimesh(node_name: String, xforms: Array[Transform3D], radius: float, material: Material) -> MultiMeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius * 1.06
	cm.height = 1.0
	cm.radial_segments = 8
	cm.rings = 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cm
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = material
	return mmi


# --------------------------------------------------------------- shore ----

func _build_island() -> void:
	_island = IslandSetScript.new()
	_island.name = "IslandSet"
	add_child(_island)
	_island.call("build", time_of_day)


func _build_shore() -> void:
	# Stone quay face along the headland front; the terrain, beach and headland behind it
	# are built by IslandSet (Skarra Isle), and TownSet builds the lane on the slope.
	var stone_tex := load("res://assets/textures/proc_stone.png") as Texture2D
	var quay := HarborArt.tex_mat(stone_tex, Color(0.78, 0.78, 0.76), Vector3(8.0, 1.0, 1.0), 0.95)
	add_child(HarborArt.box("QuayWall", Vector3(26.0, 2.6, 1.4), Vector3(0.0, -0.14, -4.95), quay))
	# Gangway + pier substructures merged into one shadow-casting WorldBatch (saves 2 draws).
	var mass := WorldBatch.new()
	mass.box_at(Vector3(PIER_RECT.size.x - 0.2, 0.62, PIER_RECT.size.y - 0.2), Vector3(0.0, DECK_Y - 0.43, 0.0), HarborArt.TIMBER_DARK)
	var fr := FINGER_RECT
	mass.box_at(Vector3(fr.size.x - 0.2, 0.4, fr.size.y), Vector3(fr.get_center().x, FINGER_Y - 0.32, fr.get_center().y), HarborArt.TIMBER_DARK)
	mass.box_at(Vector3(1.6, 0.12, 1.9), Vector3(-1.0, 1.035, -5.15), HarborArt.TIMBER, Vector3(7.0, 0.0, 0.0))
	for gx in [-1.78, -0.22]:
		mass.box_at(Vector3(0.06, 0.06, 1.9), Vector3(gx, 1.56, -5.15), HarborArt.TIMBER_DARK, Vector3(7.0, 0.0, 0.0))
		mass.box_at(Vector3(0.08, 0.6, 0.08), Vector3(gx, 1.24, -4.35), HarborArt.TIMBER_DARK)
		mass.box_at(Vector3(0.08, 0.6, 0.08), Vector3(gx, 1.43, -5.95), HarborArt.TIMBER_DARK)
	add_child(mass.node("Gangway", HarborArt.batch_material(0.92), true))


func _build_lighthouse() -> void:
	# Lighthouse headland to the east (PLAN 5.1): moved off the west quay corner onto
	# the rock shelf at LIGHTHOUSE_POS, with its base sitting on the terrain height.
	var lh := Node3D.new()
	lh.name = "Lighthouse"
	lh.position = Vector3(LIGHTHOUSE_POS.x, IslandSetScript.height_at(LIGHTHOUSE_POS.x, LIGHTHOUSE_POS.z) - 0.02, LIGHTHOUSE_POS.z)
	add_child(lh)
	var rock := HarborArt.model("nature-kit", "rock_largeB", 2.6)
	rock.position = Vector3(0.0, -0.32, 0.0)
	lh.add_child(rock)
	HarborArt.set_cast_shadow(rock, false)
	for part in rock.find_children("*", "MeshInstance3D", true, false): # the kit's dirt color turns black away from the sun
		(part as MeshInstance3D).material_override = HarborArt.mat(HarborArt.STONE.darkened(0.12), 0.95)
	var white := HarborArt.mat(HarborArt.CREAM, 0.85)
	var red := HarborArt.mat(HarborArt.SHED_RED, 0.85)
	var stone := HarborArt.mat(HarborArt.STONE, 0.95)
	lh.add_child(HarborArt.cylinder("Plinth", 0.92, 0.95, Vector3(0.0, 0.42, 0.0), stone, 14))
	var y := 0.85
	for i in range(4):
		var seg := HarborArt.cylinder("Band%d" % i, 0.72 - float(i) * 0.075, 1.0, Vector3(0.0, y + 0.5, 0.0), red if i % 2 == 0 else white, 14)
		lh.add_child(seg)
		y += 1.0
	lh.add_child(HarborArt.cylinder("Gallery", 0.66, 0.12, Vector3(0.0, y + 0.06, 0.0), HarborArt.mat(HarborArt.IRON, 0.6), 14))
	_lighthouse_glass = StandardMaterial3D.new()
	_lighthouse_glass.albedo_color = Color(1.0, 0.9, 0.66)
	_lighthouse_glass.roughness = 0.3
	_lighthouse_glass.metallic_specular = 0.25
	_lighthouse_glass.emission_enabled = true
	_lighthouse_glass.emission = Color(1.0, 0.72, 0.36)
	_lighthouse_glass.emission_energy_multiplier = 0.3
	var lamp := HarborArt.cylinder("LampRoom", 0.4, 0.58, Vector3(0.0, y + 0.4, 0.0), _lighthouse_glass, 12)
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lh.add_child(lamp)
	var cap := MeshInstance3D.new()
	cap.name = "Cap"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.56
	cone.height = 0.55
	cone.radial_segments = 12
	cap.mesh = cone
	cap.position = Vector3(0.0, y + 0.95, 0.0)
	cap.material_override = red
	lh.add_child(cap)
	# Gallery rail and lantern bars; they merge into the tower mesh below.
	var iron := HarborArt.mat(HarborArt.IRON, 0.6)
	for i in range(8):
		var a := TAU * float(i) / 8.0
		var out := Vector3(cos(a), 0.0, sin(a))
		lh.add_child(HarborArt.cylinder("RailPost", 0.022, 0.3, out * 0.62 + Vector3(0.0, y + 0.27, 0.0), iron, 5))
		lh.add_child(HarborArt.cylinder("LampBar", 0.022, 0.58, out * 0.405 + Vector3(0.0, y + 0.4, 0.0), iron, 5))
		var rail := HarborArt.box("Rail", Vector3(0.03, 0.03, 0.5), out.rotated(Vector3.UP, TAU / 16.0) * 0.575 + Vector3(0.0, y + 0.42, 0.0), iron)
		rail.rotation.y = -a + TAU / 16.0
		lh.add_child(rail)
	var light := OmniLight3D.new()
	light.name = "LampLight"
	light.position = Vector3(0.0, y + 0.4, 0.0)
	light.light_color = HarborArt.LANTERN
	light.omni_range = 10.0
	lh.add_child(light)
	_lighthouse_light = light
	if time_of_day != null:
		time_of_day.register_lantern(light, 1.3, null)
		time_of_day.register_glow_material(_lighthouse_glass, 0.15, 0.5)
	# Two opposite beams on one turning node; they fade out over land and sea.
	_beam = Node3D.new()
	_beam.name = "Beam"
	_beam.position = Vector3(0.0, y + 0.4, 0.0)
	_beam.visible = false
	lh.add_child(_beam)
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.16
	cone_mesh.bottom_radius = 1.5
	cone_mesh.height = BEAM_LENGTH
	cone_mesh.radial_segments = 24
	cone_mesh.rings = 6
	cone_mesh.cap_top = false
	cone_mesh.cap_bottom = false
	_lighthouse_beam_mat = ShaderMaterial.new()
	_lighthouse_beam_mat.shader = load("res://shaders/light_beam.gdshader")
	_lighthouse_beam_mat.set_shader_parameter("beam_length", BEAM_LENGTH)
	for side: float in [-1.0, 1.0]:
		var beam_mesh := MeshInstance3D.new()
		beam_mesh.name = "BeamCone"
		beam_mesh.mesh = cone_mesh
		beam_mesh.rotation_degrees = Vector3(0.0, 0.0, 90.0 * side) # the narrow end at the lamp
		beam_mesh.position = Vector3(BEAM_LENGTH * 0.5 * side, 0.0, 0.0)
		beam_mesh.material_override = _lighthouse_beam_mat
		beam_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beam.add_child(beam_mesh)
	# The light that sweeps over roofs and rocks (high effects, restored lamp only)
	_lighthouse_sweep = SpotLight3D.new()
	_lighthouse_sweep.name = "SweepLight"
	_lighthouse_sweep.light_color = HarborArt.LANTERN
	_lighthouse_sweep.spot_range = 24.0
	_lighthouse_sweep.spot_angle = 17.0
	_lighthouse_sweep.spot_attenuation = 0.7
	_lighthouse_sweep.rotation_degrees = Vector3(-15.0, -90.0, 0.0)
	_lighthouse_sweep.visible = false
	_beam.add_child(_lighthouse_sweep)
	# Warm additive billboard lens flare at the lamp center
	_lighthouse_flare = MeshInstance3D.new()
	_lighthouse_flare.name = "LampFlare"
	_lighthouse_flare.position = Vector3(0.0, y + 0.4, 0.0)
	var fm := QuadMesh.new()
	fm.size = Vector2(3.0, 3.0)
	_lighthouse_flare.mesh = fm
	_lighthouse_flare_mat = StandardMaterial3D.new()
	_lighthouse_flare_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lighthouse_flare_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lighthouse_flare_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_lighthouse_flare_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_lighthouse_flare_mat.albedo_color = Color(1.0, 0.86, 0.56, 0.22)
	_lighthouse_flare_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var fg := Gradient.new()
	fg.set_color(0, Color(1.0, 0.94, 0.78, 1.0))
	fg.add_point(0.35, Color(1.0, 0.82, 0.48, 0.45))
	fg.set_color(fg.get_point_count() - 1, Color(1.0, 0.75, 0.35, 0.0))
	var fgt := GradientTexture2D.new()
	fgt.gradient = fg
	fgt.fill = GradientTexture2D.FILL_RADIAL
	fgt.fill_from = Vector2(0.5, 0.5)
	fgt.fill_to = Vector2(1.0, 0.5)
	fgt.width = 64
	fgt.height = 64
	_lighthouse_flare_mat.albedo_texture = fgt
	_lighthouse_flare.material_override = _lighthouse_flare_mat
	_lighthouse_flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lighthouse_flare.visible = false
	lh.add_child(_lighthouse_flare)
	# Plinth, bands, gallery, cap -> one vertex-coloured tower mesh (keeps its shadow).
	HarborArt.merge_static(lh, "TowerMesh", true)
	_set_lighthouse_open(false)


# ------------------------------------------------------------ lanterns ----

# The finger pier's post stands at the back, out of the pier fishing camera (M20 #169).
func _build_lanterns() -> void:
	# Merge all 4 lantern posts into 2 meshes total (iron + shared emissive glass) instead of 8.
	var iron_batch := WorldBatch.new()
	var glass_batch := WorldBatch.new()
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(1.0, 0.9, 0.66)
	glass.emission_enabled = true
	glass.emission = HarborArt.LANTERN
	glass.emission_energy_multiplier = 0.3
	glass.roughness = 0.3
	var spots: Array[Vector3] = [Vector3(4.6, DECK_Y, 2.6), Vector3(-5.1, DECK_Y, 4.0), Vector3(0.9, DECK_Y, 4.0), Vector3(5.6, FINGER_Y, 4.7)]
	for i in range(spots.size()):
		var base := spots[i]
		iron_batch.cyl(0.064, 0.06, 2.4, Transform3D(Basis.IDENTITY, base), HarborArt.IRON, 8)
		iron_batch.cyl(0.148, 0.14, 0.18, Transform3D(Basis.IDENTITY, base), HarborArt.IRON, 8)
		iron_batch.box_at(Vector3(0.5, 0.05, 0.05), base + Vector3(0.22, 2.32, 0.0), HarborArt.IRON)
		iron_batch.box_at(Vector3(0.32, 0.06, 0.32), base + Vector3(0.44, 2.26, 0.0), HarborArt.IRON)
		iron_batch.box_at(Vector3(0.28, 0.05, 0.28), base + Vector3(0.44, 1.91, 0.0), HarborArt.IRON)
		glass_batch.box_at(Vector3(0.24, 0.3, 0.24), base + Vector3(0.44, 2.08, 0.0), Color.WHITE)
		_static_blob_shadows.append({"pos": base + Vector3(0.0, 0.015, 0.0), "radius": 0.3, "strength": 0.3})
		var light := OmniLight3D.new()
		light.name = "LanternLight%d" % i
		light.light_color = HarborArt.LANTERN
		light.omni_range = 5.5
		light.omni_attenuation = 1.4
		light.position = base + Vector3(0.44, 1.9, 0.0)
		add_child(light)
		if time_of_day != null:
			time_of_day.register_lantern(light, 1.6, glass if i == 0 else null)
	add_child(iron_batch.node("LanternPosts", HarborArt.batch_material(0.55), false))
	var gm := glass_batch.node("LanternGlass", glass, false)
	add_child(gm)


# --------------------------------------------------------------- props ----

func _build_props() -> void:
	# Merge deck fascia, finger rails, bollards, coiled rope, life ring post, static Kenney props
	# and coastal quay clutter (lobster traps, fish boxes, mooring cleats) into ONE draw call!
	var b := WorldBatch.new()
	var fascia := HarborArt.TIMBER_DARK.lightened(0.08)
	var pw := PIER_RECT.size.x
	var pd := PIER_RECT.size.y
	b.box_at(Vector3(pw + 0.16, 0.34, 0.12), Vector3(0.0, DECK_Y - 0.16, PIER_RECT.position.y - 0.04), fascia)
	b.box_at(Vector3(pw + 0.16, 0.34, 0.12), Vector3(0.0, DECK_Y - 0.16, PIER_RECT.end.y + 0.04), fascia)
	b.box_at(Vector3(0.12, 0.34, pd + 0.16), Vector3(PIER_RECT.end.x + 0.04, DECK_Y - 0.16, 0.0), fascia)
	b.box_at(Vector3(0.12, 0.34, pd + 0.16), Vector3(PIER_RECT.position.x - 0.04, DECK_Y - 0.16, 0.0), fascia)

	var fr := FINGER_RECT
	for side_f: float in [fr.position.x + 0.1, fr.end.x - 0.1]:
		for i in range(4):
			var z := fr.position.y + 0.7 + float(i) * 1.15
			b.box_at(Vector3(0.12, 0.7, 0.12), Vector3(side_f, FINGER_Y + 0.33, z), HarborArt.TIMBER_DARK)
		b.rope(Vector3(side_f, FINGER_Y + 0.6, fr.position.y + 0.7), Vector3(side_f, FINGER_Y + 0.6, fr.position.y + 0.7 + 1.15), 0.05, HarborArt.ROPE, 0.036, 4)
		b.rope(Vector3(side_f, FINGER_Y + 0.6, fr.position.y + 0.7 + 1.15), Vector3(side_f, FINGER_Y + 0.6, fr.position.y + 0.7 + 2.3), 0.05, HarborArt.ROPE, 0.036, 4)
		b.rope(Vector3(side_f, FINGER_Y + 0.6, fr.position.y + 0.7 + 2.3), Vector3(side_f, FINGER_Y + 0.6, fr.position.y + 0.7 + 3.45), 0.05, HarborArt.ROPE, 0.036, 4)

	# Bollards with rope wraps along the boat berth edge
	for bx in [-4.6, -1.4]:
		var bp := Vector3(float(bx), DECK_Y, PIER_RECT.end.y - 0.35)
		b.cyl(0.148, 0.14, 0.42, Transform3D(Basis.IDENTITY, bp), HarborArt.IRON, 10)
		b.cyl(0.20, 0.20, 0.08, Transform3D(Basis.IDENTITY, bp + Vector3(0.0, 0.40, 0.0)), HarborArt.IRON, 10)
		b.cyl(0.165, 0.16, 0.12, Transform3D(Basis.IDENTITY, bp + Vector3(0.0, 0.19, 0.0)), HarborArt.ROPE, 10)

	# Baked Kenney barrels & crates clustered near the berth and quay
	var props := [
		["pirate-kit", "barrel", 0.42, Vector3(-5.0, DECK_Y, 3.4), 0.3],
		["pirate-kit", "barrel", 0.42, Vector3(-4.5, DECK_Y, 3.6), 1.4],
		["pirate-kit", "crate", 0.46, Vector3(0.2, DECK_Y, 3.6), 0.2],
		["pirate-kit", "crate-bottles", 0.42, Vector3(0.75, DECK_Y, 3.1), 1.2],
		["pirate-kit", "crate", 0.42, Vector3(0.2, DECK_Y + 0.35, 3.6), 0.5],
		["survival-kit", "bucket", 1.6, Vector3(3.6, FINGER_Y, 4.0), 0.0],
		["survival-kit", "barrel", 1.7, Vector3(5.2, DECK_Y, -0.9), 0.4],
		["survival-kit", "box-large", 1.7, Vector3(-0.9, DECK_Y, 3.7), 1.57],
		["watercraft-kit", "cargo-pile-a", 0.55, Vector3(-2.2, DECK_Y, -3.7), 0.0],
	]
	for p in props:
		b.model(str(p[0]), str(p[1]), float(p[2]), p[3] as Vector3, float(p[4]))
		if (p[3] as Vector3).y <= DECK_Y + 0.01:
			_static_blob_shadows.append({
				"pos": Vector3((p[3] as Vector3).x, (p[3] as Vector3).y + 0.015, (p[3] as Vector3).z),
				"radius": 0.45,
				"strength": 0.32,
			})

	# Coiled rope on the deck
	b.coil(Vector3(-3.6, DECK_Y, 3.8), 0.26, HarborArt.ROPE, 3)

	# Life ring post on the finger pier
	var rp := Vector3(2.75, FINGER_Y, 6.6)
	b.box_at(Vector3(0.08, 1.2, 0.7), rp + Vector3(0.0, 0.6, 0.0), HarborArt.TIMBER_DARK)
	for i in 12:
		var a0 := TAU * float(i) / 12.0
		var a1 := TAU * float(i + 1) / 12.0
		var ring_col := Color(0.92, 0.30, 0.20) if (i / 2) % 2 == 0 else HarborArt.CREAM
		b.beam(rp + Vector3(-0.08, 0.82 + sin(a0) * 0.26, cos(a0) * 0.26), rp + Vector3(-0.08, 0.82 + sin(a1) * 0.26, cos(a1) * 0.26), 0.09, ring_col)

	# Harbor-edge stacked lobster traps & produce/fish baskets (M20 #173)
	for trap_spec in [[Vector3(4.55, DECK_Y, 3.55), 0.22], [Vector3(4.55, DECK_Y + 0.30, 3.55), -0.18], [Vector3(4.98, DECK_Y, 3.25), 0.65]]:
		var tp := trap_spec[0] as Vector3
		var tx := Transform3D(Basis(Vector3.UP, float(trap_spec[1])), tp)
		b.box(Vector3(0.62, 0.28, 0.42), tx.translated_local(Vector3(0.0, 0.14, 0.0)), HarborArt.TIMBER_LIGHT.darkened(0.18))
		b.box(Vector3(0.64, 0.06, 0.44), tx.translated_local(Vector3(0.0, 0.04, 0.0)), HarborArt.TIMBER_DARK)
		b.box(Vector3(0.64, 0.06, 0.44), tx.translated_local(Vector3(0.0, 0.26, 0.0)), HarborArt.TIMBER_DARK)
		b.cyl(0.07, 0.07, 0.42, tx * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.15, -0.21)), HarborArt.IRON, 6)
	# Stacked fish box near the gangway foot
	b.box_at(Vector3(0.56, 0.26, 0.38), Vector3(-2.3, DECK_Y + 0.13, -3.1), HarborArt.TIMBER_LIGHT)
	b.box_at(Vector3(0.48, 0.10, 0.30), Vector3(-2.3, DECK_Y + 0.25, -3.1), Color(0.84, 0.92, 0.96)) # ice bed
	b.model("food-kit", "fish", 0.36, Vector3(-2.4, DECK_Y + 0.31, -3.1), 0.2)
	b.model("food-kit", "fish", 0.32, Vector3(-2.2, DECK_Y + 0.31, -3.08), 3.0)
	add_child(b.node("HarborPropsMesh", HarborArt.batch_material(0.90), false))

	# Flag pole with pennant at the pier corner
	var pole := Node3D.new()
	pole.position = Vector3(5.1, DECK_Y, -3.9)
	add_child(pole)
	var flag_pole := HarborArt.cylinder("FlagPole", 0.05, 4.2, Vector3(0, 2.1, 0), HarborArt.mat(HarborArt.CREAM, 0.6), 8)
	flag_pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pole.add_child(flag_pole)
	var flag := Node3D.new()
	flag.position = Vector3(0, 3.7, 0)
	pole.add_child(flag)
	var wind_shader := load("res://shaders/wind_sway.gdshader") as Shader
	var flag_parts := Node3D.new()
	flag_parts.name = "PennantParts"
	flag.add_child(flag_parts)
	var cloth_mesh := BoxMesh.new()
	cloth_mesh.size = Vector3(1.0, 0.5, 0.03)
	cloth_mesh.subdivide_width = 8
	cloth_mesh.subdivide_height = 2
	var cloth := MeshInstance3D.new()
	cloth.name = "Pennant"
	cloth.mesh = cloth_mesh
	cloth.position = Vector3(0.5, 0.0, 0.0)
	cloth.material_override = HarborArt.mat(HarborArt.SHED_RED, 0.86)
	flag_parts.add_child(cloth)
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3(1.0, 0.12, 0.035)
	stripe_mesh.subdivide_width = 8
	var stripe := MeshInstance3D.new()
	stripe.name = "PennantStripe"
	stripe.mesh = stripe_mesh
	stripe.position = Vector3(0.5, 0.0, 0.0)
	stripe.material_override = HarborArt.mat(HarborArt.CREAM, 0.86)
	flag_parts.add_child(stripe)
	var merged_flag := HarborArt.merge_static(flag_parts, "PennantMerged", false)
	if merged_flag != null:
		var fm := ShaderMaterial.new()
		fm.shader = wind_shader
		fm.set_shader_parameter("albedo_color", Color.WHITE)
		fm.set_shader_parameter("use_vertex_color", true)
		fm.set_shader_parameter("anchor_x", 0.0)
		merged_flag.material_override = fm
		_flag_mats.append(fm)
	_flags.append(flag)

	# Wind-driven coastal laundry line beside the quay lane (2 draw calls total, shadow-free)
	_build_laundry_line(wind_shader)


func _build_static_blob_shadows() -> void:
	if _static_blob_shadows.is_empty():
		return
	add_child(HarborArt.blob_shadow_multimesh("StaticBlobShadows", _static_blob_shadows))
	_static_blob_shadows.clear()


func _build_laundry_line(wind_shader: Shader) -> void:
	var line_root := Node3D.new()
	line_root.name = "LaundryLine"
	line_root.position = Vector3(-5.8, 1.16, -6.2)
	add_child(line_root)
	var post_mat := HarborArt.mat(HarborArt.TIMBER_DARK, 0.92)
	var rope_mat := HarborArt.mat(HarborArt.ROPE, 0.95)
	line_root.add_child(HarborArt.cylinder("PostL", 0.045, 2.0, Vector3(-1.3, 1.0, 0.0), post_mat, 6))
	line_root.add_child(HarborArt.cylinder("PostR", 0.045, 2.0, Vector3(1.3, 1.0, 0.0), post_mat, 6))
	line_root.add_child(HarborArt.box("Rope", Vector3(2.6, 0.025, 0.025), Vector3(0.0, 1.88, 0.0), rope_mat))
	HarborArt.merge_static(line_root, "LaundryPosts")
	var cloth_holder := Node3D.new()
	cloth_holder.name = "LaundryGarments"
	cloth_holder.set_meta("no_batch", true)
	line_root.add_child(cloth_holder)
	var garment_specs := [
		[Vector3(-0.78, 1.56, 0.0), Vector3(0.42, 0.56, 0.025), HarborArt.SHED_RED],
		[Vector3(-0.24, 1.60, 0.0), Vector3(0.36, 0.48, 0.025), HarborArt.CREAM],
		[Vector3(0.28, 1.54, 0.0), Vector3(0.40, 0.58, 0.025), HarborArt.SHED_OCHRE],
		[Vector3(0.80, 1.62, 0.0), Vector3(0.34, 0.44, 0.025), HarborArt.SHED_SLATE],
	]
	for i in range(garment_specs.size()):
		var gs: Array = garment_specs[i]
		var bm := BoxMesh.new()
		bm.size = gs[1] as Vector3
		bm.subdivide_width = 4
		bm.subdivide_height = 4
		var gmi := MeshInstance3D.new()
		gmi.name = "Garment_%d" % i
		gmi.mesh = bm
		gmi.position = gs[0] as Vector3
		gmi.material_override = HarborArt.mat(gs[2] as Color, 0.88)
		cloth_holder.add_child(gmi)
	var merged_cloth := HarborArt.merge_static(cloth_holder, "GarmentsMerged", false)
	if merged_cloth != null:
		var gm := ShaderMaterial.new()
		gm.shader = wind_shader
		gm.set_shader_parameter("albedo_color", Color.WHITE)
		gm.set_shader_parameter("use_vertex_color", true)
		gm.set_shader_parameter("anchor_x", -1.2)
		gm.set_shader_parameter("flutter_speed", 2.8)
		merged_cloth.material_override = gm
		_flag_mats.append(gm)


# ---------------------------------------------------------- water life ----

func _build_water_life() -> void:
	for spec in [[Vector3(-8.0, 0.0, 9.0), "buoy-flag", 0.55], [Vector3(8.5, 0.0, 9.5), "buoy", 0.55],
			[Vector3(-11.0, 0.0, 2.0), "buoy", 0.5], [Vector3(2.0, 0.0, 12.0), "buoy-flag", 0.5]]:
		var b := HarborArt.model("watercraft-kit", spec[1], spec[2])
		b.position = spec[0]
		add_child(b)
		HarborArt.set_cast_shadow(b, false)
		_bobbers.append({"node": b, "base_y": -0.05, "phase": _rng.randf_range(0.0, TAU), "amp": 0.07, "roll": 0.08})

	# Moored rowboat beside the finger pier, high enough that rain swell stays out of it
	var row := HarborArt.model("watercraft-kit", "boat-row-small", 0.72)
	row.position = Vector3(6.8, 0.0, 5.6)
	row.rotation.y = 0.2
	add_child(row)
	_bobbers.append({"node": row, "base_y": 0.04, "phase": 1.3, "amp": 0.035, "roll": 0.05})

	# Lily-like kelp floats near the rocks
	for p in [Vector3(-8.6, 0.06, -2.6), Vector3(9.4, 0.06, -2.4), Vector3(-10.4, 0.06, -1.6)]:
		var lily := HarborArt.model("nature-kit", "lily_large", 2.2)
		lily.position = p
		add_child(lily)
		HarborArt.set_cast_shadow(lily, false)

	# Jumping fish + splash ring
	_jump_fish = HarborArt.model("food-kit", "fish", 1.4)
	_jump_fish.visible = false
	add_child(_jump_fish)
	HarborArt.set_cast_shadow(_jump_fish, false)
	_splash = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.5
	tm.rings = 20
	tm.ring_segments = 4
	_splash.mesh = tm
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.95, 0.99, 1.0, 0.8)
	_splash.material_override = sm
	_splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_splash.visible = false
	add_child(_splash)


func _update_jump_fish(delta: float) -> void:
	if _jump_fish == null:
		return
	if _jump_t < 0.0:
		_next_jump -= delta
		if _next_jump <= 0.0:
			var angle := _rng.randf_range(0.0, TAU)
			var dist := _rng.randf_range(9.0, 14.0)
			_jump_from = Vector3(cos(angle) * dist, 0.0, sin(angle) * dist + 3.0)
			if _jump_from.z < -4.0:
				_jump_from.z = 8.0
			var dir := Vector3(-sin(angle), 0.0, cos(angle))
			_jump_to = _jump_from + dir * 1.8
			_jump_t = 0.0
			_jump_fish.visible = true
			_spawn_splash(_jump_from)
		return
	_jump_t += delta / 0.9
	if _jump_t >= 1.0:
		_jump_t = -1.0
		_jump_fish.visible = false
		_next_jump = _rng.randf_range(4.0, 9.0)
		_spawn_splash(_jump_to)
		return
	var p := _jump_from.lerp(_jump_to, _jump_t)
	p.y = sin(_jump_t * PI) * 1.2 - 0.1
	_jump_fish.position = p
	var flat_dir := (_jump_to - _jump_from).normalized()
	_jump_fish.look_at(p + flat_dir + Vector3(0.0, cos(_jump_t * PI) * 1.2, 0.0), Vector3.UP)
	_jump_fish.rotate_object_local(Vector3.RIGHT, -PI * 0.5)


func _spawn_splash(pos: Vector3) -> void:
	if _splash == null:
		return
	_splash.visible = true
	_splash.position = pos + Vector3(0.0, 0.08, 0.0)
	_splash.scale = Vector3.ONE * 0.3
	var mat := _splash.material_override as StandardMaterial3D
	mat.albedo_color.a = 0.85
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_splash, "scale", Vector3(2.2, 1.0, 2.2), 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.8)


# --------------------------------------------------------------- gulls ----

func _build_gulls() -> void:
	var white := HarborArt.mat(Color(0.96, 0.96, 0.94), 0.8)
	var grey := HarborArt.mat(Color(0.62, 0.66, 0.70), 0.8)
	var beak := HarborArt.mat(Color(0.98, 0.72, 0.2), 0.7)
	for i in range(4):
		var g := Node3D.new()
		g.name = "Gull%d" % i
		add_child(g)
		g.add_child(HarborArt.box("Body", Vector3(0.16, 0.14, 0.46), Vector3.ZERO, white))
		g.add_child(HarborArt.box("Beak", Vector3(0.05, 0.05, 0.1), Vector3(0, 0.02, -0.27), beak))
		var wings: Array = []
		for side in [-1.0, 1.0]:
			var pivot := Node3D.new()
			pivot.name = "WingPivot"
			pivot.position = Vector3(0.07 * side, 0.03, 0.0)
			pivot.set_meta("no_batch", true)
			g.add_child(pivot)
			pivot.add_child(HarborArt.box("Wing", Vector3(0.62, 0.03, 0.22), Vector3(0.31 * side, 0, 0.02), white))
			pivot.add_child(HarborArt.box("WingTip", Vector3(0.18, 0.035, 0.16), Vector3(0.56 * side, 0, 0.04), grey))
			HarborArt.merge_static(pivot, "WingMesh")
			wings.append(pivot)
		var stolen := HarborArt.model("food-kit", "fish", 0.36)
		stolen.name = "StolenFish"
		stolen.position = Vector3(0.0, -0.02, -0.34)
		stolen.rotation_degrees = Vector3(0.0, 90.0, 0.0)
		stolen.visible = false
		HarborArt.set_cast_shadow(stolen, false)
		g.add_child(stolen)
		HarborArt.merge_static(g, "GullBody")
		_gulls.append({
			"node": g,
			"center": Vector3(_rng.randf_range(-4.0, 6.0), 0.0, _rng.randf_range(-1.0, 6.0)),
			"radius": _rng.randf_range(4.0, 8.0),
			"height": _rng.randf_range(5.0, 7.5),
			"speed": _rng.randf_range(0.25, 0.42) * (1.0 if i % 2 == 0 else -1.0),
			"phase": _rng.randf_range(0.0, TAU),
			"wings": wings,
			"stolen_fish": stolen,
			"state": "circle", # circle | to_perch | perch | steal_dive | steal_escape
			"state_t": _rng.randf_range(6.0, 14.0),
			"perch_idx": i % GULL_PERCH_SPOTS.size(),
			"from_pos": Vector3.ZERO,
			"steal_target": GULL_STEAL_SPOT,
			"base_center": Vector3(_rng.randf_range(-4.0, 6.0), 0.0, _rng.randf_range(-1.0, 6.0)),
		})


## Updates gull attraction based on aging/D-grade Cold Store stock.
func set_crate_interest(stale_count: int, has_d_grade: bool = false) -> void:
	_stale_crate_count = maxi(0, stale_count)
	_d_grade_present = has_d_grade
	if _stale_crate_count > 0 or _d_grade_present:
		_gull_steal_cooldown = minf(_gull_steal_cooldown, get_gull_steal_interval())


func get_gull_interest() -> float:
	if _stale_crate_count <= 0 and not _d_grade_present:
		return 0.0
	return clampf(float(_stale_crate_count) * 0.28 + (0.25 if _d_grade_present else 0.0), 0.0, 1.0)


func get_gull_steal_interval() -> float:
	return lerpf(38.0, 14.0, get_gull_interest())


## Triggers the gull fish-stealing gag immediately (used by tests, captures & aging crates).
func trigger_gull_steal(prefer_stale: bool = false) -> bool:
	var target := GULL_STALE_STEAL_SPOT if (prefer_stale or _stale_crate_count > 0 or _d_grade_present) else GULL_STEAL_SPOT
	for g in _gulls:
		if str(g["state"]) == "circle":
			g["state"] = "steal_dive"
			g["state_t"] = 0.0
			g["from_pos"] = (g["node"] as Node3D).position
			g["steal_target"] = target
			var interval := get_gull_steal_interval()
			_gull_steal_cooldown = _rng.randf_range(interval * 0.82, interval * 1.18)
			return true
	return false


func get_gull_states() -> PackedStringArray:
	var out := PackedStringArray()
	for g in _gulls:
		out.append(str(g["state"]))
	return out


func get_crane_count() -> int:
	return _cranes.size()


func _update_gulls(delta: float) -> void:
	_gull_steal_cooldown -= delta
	if _gull_steal_cooldown <= 0.0:
		trigger_gull_steal()
	var interest := get_gull_interest()
	for idx in range(_gulls.size()):
		var g: Dictionary = _gulls[idx]
		var node: Node3D = g["node"]
		var wings: Array = g["wings"]
		var stolen: Node3D = g["stolen_fish"]
		var st: String = str(g["state"])
		var a := _time * float(g["speed"]) + float(g["phase"])
		var base_c: Vector3 = g.get("base_center", g["center"])
		var want_c := base_c.lerp(COLD_STORE_ORBIT, interest * 0.75) if idx < 2 and interest > 0.0 else base_c
		var c: Vector3 = (g["center"] as Vector3).lerp(want_c, clampf(delta * 0.8, 0.0, 1.0))
		g["center"] = c
		var r: float = float(g["radius"]) * (lerpf(1.0, 0.62, interest) if idx < 2 and interest > 0.0 else 1.0)
		var orbit_h := float(g["height"]) - (interest * 1.35 if idx < 2 else 0.0)
		var orbit_pos := c + Vector3(cos(a) * r, orbit_h + sin(a * 2.0) * 0.35, sin(a) * r)
		var steal_target: Vector3 = g.get("steal_target", GULL_STEAL_SPOT)
		var wing_angle := 0.0
		match st:
			"circle":
				node.position = orbit_pos
				node.rotation.y = -a + (PI if float(g["speed"]) < 0.0 else 0.0)
				node.rotation.z = sin(a) * 0.25 * signf(float(g["speed"]))
				var flap := sin(_time * 9.0 + float(g["phase"]) * 3.0)
				var glide := 0.5 + 0.5 * sin(_time * 0.6 + float(g["phase"]))
				wing_angle = flap * 0.55 * (1.0 - glide * 0.8)
				g["state_t"] = float(g["state_t"]) - delta
				if float(g["state_t"]) <= 0.0:
					g["state"] = "to_perch"
					g["state_t"] = 0.0
					g["from_pos"] = node.position
			"to_perch":
				g["state_t"] = float(g["state_t"]) + delta / 1.8
				var p := clampf(float(g["state_t"]), 0.0, 1.0)
				var dst := GULL_PERCH_SPOTS[int(g["perch_idx"])]
				node.position = (g["from_pos"] as Vector3).lerp(dst, p * p * (3.0 - 2.0 * p))
				node.rotation.z = lerpf(node.rotation.z, 0.0, clampf(delta * 5.0, 0.0, 1.0))
				wing_angle = sin(_time * 12.0) * 0.45 * (1.0 - p)
				if p >= 1.0:
					g["state"] = "perch"
					g["state_t"] = _rng.randf_range(4.0, 8.0)
			"perch":
				var dst := GULL_PERCH_SPOTS[int(g["perch_idx"])]
				node.position = dst + Vector3(0.0, absf(sin(_time * 2.2 + float(g["phase"]))) * 0.02, 0.0)
				node.rotation.y = sin(_time * 1.1 + float(g["phase"])) * 0.7
				node.rotation.z = 0.0
				wing_angle = -0.08
				g["state_t"] = float(g["state_t"]) - delta
				if float(g["state_t"]) <= 0.0:
					g["state"] = "circle"
					g["state_t"] = _rng.randf_range(10.0, 20.0)
			"steal_dive":
				g["state_t"] = float(g["state_t"]) + delta / 1.25
				var p := clampf(float(g["state_t"]), 0.0, 1.0)
				var pos := (g["from_pos"] as Vector3).lerp(steal_target, p)
				pos.y -= sin(p * PI) * 0.4
				node.position = pos
				var flat_v := steal_target - (g["from_pos"] as Vector3)
				if flat_v.length_squared() > 0.01:
					node.rotation.y = atan2(-flat_v.x, -flat_v.z)
				wing_angle = -0.35
				if p >= 1.0:
					stolen.visible = true
					g["state"] = "steal_escape"
					g["state_t"] = 0.0
					g["from_pos"] = steal_target
					gull_stole_fish.emit(steal_target)
			"steal_escape":
				g["state_t"] = float(g["state_t"]) + delta / 2.2
				var p := clampf(float(g["state_t"]), 0.0, 1.0)
				var pos := (g["from_pos"] as Vector3).lerp(orbit_pos, p)
				pos.y += sin(p * PI) * 2.4
				node.position = pos
				wing_angle = sin(_time * 15.0) * 0.65
				if p >= 1.0:
					stolen.visible = false
					g["state"] = "circle"
					g["state_t"] = _rng.randf_range(12.0, 22.0)
		(wings[0] as Node3D).rotation.z = wing_angle
		(wings[1] as Node3D).rotation.z = -wing_angle


func _update_cranes() -> void:
	for cr in _cranes:
		var jib: Node3D = cr["jib"]
		var hook: Node3D = cr["hook"]
		if not is_instance_valid(jib) or not jib.is_visible_in_tree():
			continue
		var phase := float(cr["phase"])
		var spd := float(cr["speed"])
		var slew := sin(_time * spd + phase) * float(cr["amp"])
		jib.rotation.y = float(cr["base_yaw"]) + slew
		if is_instance_valid(hook):
			# Gentle cable hoist + pendulum swing as the jib slews
			hook.position.y = float(cr["hook_y"]) + sin(_time * spd * 2.0 + phase) * 0.24
			hook.rotation.z = cos(_time * spd + phase) * 0.08


# ------------------------------------------------------------------ town ----

func _build_town() -> void:
	_town = TownSetScript.new()
	_town.name = "TownSet"
	add_child(_town)
	_town.call("build", time_of_day)
	_town.connect("project_toggled", _on_town_project_toggled)


func _on_town_project_toggled(project_id: String, open: bool) -> void:
	if project_id == "lighthouse":
		_set_lighthouse_open(open)


func _set_lighthouse_open(open: bool) -> void:
	_lighthouse_open = open
	if time_of_day != null:
		if _lighthouse_light != null:
			time_of_day.set_lantern_energy(_lighthouse_light, 2.6 if open else 1.3)
		if _lighthouse_glass != null:
			if open:
				time_of_day.set_glow_energies(_lighthouse_glass, 0.7, 2.8)
			else:
				time_of_day.set_glow_energies(_lighthouse_glass, 0.2, 1.7)


func get_island() -> Node3D:
	return _island


func set_paused(on: bool) -> void:
	if _town != null:
		_town.call("set_paused", on)


func get_town_set() -> Node3D:
	return _town


func set_project_open(id: String, open: bool) -> bool:
	if _town == null:
		return false
	return bool(_town.call("set_project_open", id, open))


func apply_town_state(open_ids: Array) -> void:
	if _town != null:
		_town.call("set_open_projects", open_ids)


func set_cooking(on: bool) -> void:
	if _town != null:
		_town.call("set_cooking", on)


# ---------------------------------------------------------- tier pieces ----

func apply_tier(tier: int, animate: bool = true) -> void:
	_tier = clampi(tier, 1, 4)
	for piece in _tier_pieces:
		var node: Node3D = piece["node"]
		if not is_instance_valid(node):
			continue
		var show := int(piece["tier"]) <= _tier
		var was := node.visible
		node.visible = show
		if show and not was and animate and is_inside_tree():
			HarborArt.pop_in(node)


func get_tier_piece_ids() -> Array[String]:
	var ids: Array[String] = []
	for piece in _tier_pieces:
		ids.append(str(piece["id"]))
	return ids


func _vc_material(roughness: float = 0.92) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = roughness
	m.metallic_specular = 0.18
	return m


func _add_mmi_node(parent: Node3D, node_name: String, mesh: Mesh, xforms: Array[Transform3D], colors: Array[Color], material: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			# Mesh vertex/instance colors are linear in the Compatibility renderer.
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = material
	parent.add_child(mmi)
	return mmi


func _tier_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, material: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var b := HarborArt.box(node_name, size, pos, material)
	if rot_deg != Vector3.ZERO:
		b.rotation_degrees = rot_deg
	parent.add_child(b)
	return b


func _add_tier_piece(piece_id: String, tier: int, anchor: Vector3) -> Node3D:
	var holder := Node3D.new()
	holder.name = "TierPiece_" + piece_id
	holder.position = anchor
	holder.set_meta("piece_id", piece_id)
	holder.set_meta("tier", tier)
	holder.visible = false
	_tier_root.add_child(holder)
	_tier_pieces.append({"id": piece_id, "tier": tier, "node": holder})
	return holder


func _build_tier_pieces() -> void:
	_tier_root = Node3D.new()
	_tier_root.name = "TierPieces"
	add_child(_tier_root)
	_build_quay_wall_piece()
	_build_berth_2_piece()
	_build_crane_piece()
	_build_breakwater_piece()
	_build_berth_3_piece()
	_build_ferry_pier_piece()
	_build_berth_4_piece()
	_build_big_crane_piece()


func _build_quay_wall_piece() -> void:
	var holder := _add_tier_piece("quay_wall", 2, Vector3(0.0, 1.16, -4.4))
	var xf: Array[Transform3D] = []
	var col: Array[Color] = []
	var cap_mesh := BoxMesh.new()
	cap_mesh.size = Vector3(0.84, 0.14, 0.68)
	var x := -11.65
	while x <= 11.66:
		if absf(x + 1.0) > 1.0:
			xf.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.07, 0.06)))
			var shade := 0.68 + fposmod(sin(x * 4.7) * 913.1, 1.0) * 0.12
			col.append(Color(shade, shade * 0.985, shade * 0.94))
		x += 0.95
	_add_mmi_node(holder, "QuayCap", cap_mesh, xf, col, _vc_material(0.95)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bxf: Array[Transform3D] = []
	var bcol: Array[Color] = []
	var block := BoxMesh.new()
	block.size = Vector3(0.95, 0.55, 0.2)
	for bx in [-11.6, -10.45, -9.3, -8.15, -7.0, -5.85, 5.85, 7.0, 8.15, 9.3, 10.45, 11.6]:
		var bx_f: float = bx
		bxf.append(Transform3D(Basis.IDENTITY, Vector3(bx_f, -0.52, 0.22)))
		var bs := 0.60 + fposmod(sin(bx_f * 3.1 + 1.0) * 4217.3, 1.0) * 0.14
		bcol.append(Color(bs, bs * 0.98, bs * 0.93))
	_add_mmi_node(holder, "QuayBlocks", block, bxf, bcol, _vc_material(0.96)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var stone := HarborArt.mat(HarborArt.STONE, 0.95)
	for bx in [-9.2, 9.2]:
		holder.add_child(HarborArt.cylinder("QuayBollard", 0.25, 0.54, Vector3(float(bx), 0.27, -0.08), stone, 10))
	HarborArt.merge_static(holder, "TierMesh")


func _build_berth_2_piece() -> void:
	var holder := _add_tier_piece("berth_2", 2, Vector3(-2.0, 0.9, 6.0))
	var iron := HarborArt.mat(HarborArt.IRON, 0.55)
	var rope := HarborArt.mat(HarborArt.ROPE, 0.95)
	var cleat := Node3D.new()
	cleat.name = "Cleat"
	cleat.position = Vector3(-3.15, 0.0, -2.15)
	holder.add_child(cleat)
	cleat.add_child(HarborArt.box("Base", Vector3(0.55, 0.08, 0.16), Vector3(0.0, 0.04, 0.0), iron))
	var horn := HarborArt.cylinder("Horn", 0.055, 0.42, Vector3(0.0, 0.13, 0.0), iron, 8)
	horn.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	cleat.add_child(horn)
	var post := Node3D.new()
	post.name = "MooringPost"
	post.position = Vector3(3.9, -0.1, -1.95)
	holder.add_child(post)
	post.add_child(HarborArt.cylinder("Pole", 0.11, 0.64, Vector3(0.0, 0.32, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9), 8))
	post.add_child(HarborArt.cylinder("Wrap", 0.13, 0.12, Vector3(0.0, 0.36, 0.0), rope, 8))
	HarborArt.merge_static(holder, "TierMesh")
	var buoy := HarborArt.model("watercraft-kit", "buoy", 0.5)
	buoy.name = "BerthBuoy"
	buoy.position = Vector3(-3.6, -0.95, 2.2)
	holder.add_child(buoy)
	HarborArt.set_cast_shadow(buoy, false)
	_bobbers.append({"node": buoy, "base_y": -0.95, "phase": 1.1, "amp": 0.06, "roll": 0.07})


func _build_crane_piece() -> void:
	var holder := _add_tier_piece("crane", 2, Vector3(10.6, 1.16, -5.8))
	var timber := HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	var timber_l := HarborArt.mat(HarborArt.TIMBER, 0.9)
	var iron := HarborArt.mat(HarborArt.IRON, 0.55)
	var stone := HarborArt.mat(HarborArt.STONE, 0.95)
	holder.add_child(HarborArt.cylinder("Base", 0.44, 0.3, Vector3(0.0, 0.15, 0.0), stone, 10))
	_tier_box(holder, "Mast", Vector3(0.18, 2.2, 0.18), Vector3(0.0, 1.35, 0.0), timber)
	_tier_box(holder, "Brace", Vector3(0.08, 1.3, 0.08), Vector3(-0.24, 0.72, 0.0), timber, Vector3(0.0, 0.0, 24.0))
	var jib := Node3D.new()
	jib.name = "Jib"
	jib.position = Vector3(0.0, 2.25, 0.0)
	jib.rotation.y = -0.65
	jib.set_meta("no_batch", true)
	holder.add_child(jib)
	_tier_box(jib, "JibBeam", Vector3(1.9, 0.1, 0.1), Vector3(0.78, 0.2, 0.0), timber_l, Vector3(0.0, 0.0, 14.0))
	var pulley := HarborArt.cylinder("Pulley", 0.13, 0.08, Vector3(1.68, 0.41, 0.0), iron, 10)
	pulley.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	jib.add_child(pulley)
	_tier_box(jib, "Counterweight", Vector3(0.42, 0.32, 0.34), Vector3(-0.42, 0.0, 0.0), stone)
	var hook_pivot := Node3D.new()
	hook_pivot.name = "HookPivot"
	hook_pivot.position = Vector3(1.72, 0.40, 0.0)
	hook_pivot.set_meta("no_batch", true)
	jib.add_child(hook_pivot)
	_tier_box(hook_pivot, "Cable", Vector3(0.03, 0.9, 0.03), Vector3(0.0, -0.45, 0.0), iron)
	_tier_box(hook_pivot, "Hook", Vector3(0.14, 0.18, 0.14), Vector3(0.0, -0.92, 0.0), iron)
	_tier_box(hook_pivot, "SwingingCrate", Vector3(0.46, 0.34, 0.38), Vector3(0.0, -1.16, 0.0), HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.88))
	_tier_box(hook_pivot, "CrateBand", Vector3(0.48, 0.08, 0.40), Vector3(0.0, -1.16, 0.0), HarborArt.mat(HarborArt.SHED_OCHRE, 0.8))
	HarborArt.merge_static(hook_pivot, "HookMesh", false)
	HarborArt.merge_static(jib, "JibMesh", false)
	var winch := HarborArt.cylinder("Winch", 0.16, 0.5, Vector3(0.28, 0.82, 0.2), timber_l, 10)
	winch.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	holder.add_child(winch)
	HarborArt.merge_static(holder, "TierMesh", true) # crane tower keeps its shadow
	_cranes.append({"jib": jib, "hook": hook_pivot, "base_yaw": -0.65, "amp": 0.48, "speed": 0.42, "phase": 0.0, "hook_y": 0.40})


func _build_breakwater_piece() -> void:
	var anchor := Vector3(-14.0, 0.0, 11.0)
	var holder := _add_tier_piece("breakwater", 3, anchor)
	var rock_mesh := IslandSetScript.faceted_rock_mesh(7)
	var xf: Array[Transform3D] = []
	var col: Array[Color] = []
	var p0 := Vector2(-17.6, 5.8)
	var p1 := Vector2(-16.2, 12.2)
	var p2 := Vector2(-10.8, 17.4)
	var count := 28
	for i in range(count):
		var t := float(i) / float(count - 1)
		var q := p0.lerp(p1, t).lerp(p1.lerp(p2, t), t)
		var tan := (p1 - p0).lerp(p2 - p1, t).normalized()
		var perp := Vector2(-tan.y, tan.x)
		var side := perp * (0.35 if i % 2 == 0 else -0.35)
		var s := 0.72 + IslandSetScript._hash(float(i) * 1.7, 3.3) * 0.42
		var shade := IslandSetScript._hash(float(i) * 2.3, 7.1)
		var basis := Basis.from_euler(Vector3(shade * 1.4, shade * TAU, shade * 0.8)).scaled(Vector3(s * 1.05, s * 0.86, s))
		var wx := q.x + side.x
		var wz := q.y + side.y
		xf.append(Transform3D(basis, Vector3(wx - anchor.x, 0.06 + shade * 0.16, wz - anchor.z)))
		col.append(Color(0.58, 0.59, 0.56).lerp(Color(0.72, 0.70, 0.65), shade))
	var rocks_mmi := _add_mmi_node(holder, "BreakwaterRocks", rock_mesh, xf, col, _vc_material(0.96))
	rocks_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bx := p2.x - anchor.x
	var bz := p2.y - anchor.z
	holder.add_child(HarborArt.cylinder("BeaconBase", 0.56, 0.9, Vector3(bx, 0.45, bz), HarborArt.mat(HarborArt.STONE, 0.95), 10))
	holder.add_child(HarborArt.cylinder("BeaconTower", 0.3, 0.95, Vector3(bx, 1.3, bz), HarborArt.mat(HarborArt.SHED_RED, 0.9), 10))
	holder.add_child(HarborArt.cylinder("BeaconBand", 0.315, 0.2, Vector3(bx, 1.45, bz), HarborArt.mat(HarborArt.CREAM, 0.88), 10))
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(1.0, 0.86, 0.6)
	glass.roughness = 0.35
	glass.emission_enabled = true
	glass.emission = HarborArt.LANTERN
	glass.emission_energy_multiplier = 0.4
	var beacon_lamp := HarborArt.box("BeaconLamp", Vector3(0.34, 0.34, 0.34), Vector3(bx, 1.9, bz), glass)
	beacon_lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(beacon_lamp)
	var cap := MeshInstance3D.new()
	cap.name = "BeaconCap"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.42
	cone.height = 0.3
	cone.radial_segments = 8
	cap.mesh = cone
	cap.position = Vector3(bx, 2.2, bz)
	cap.material_override = HarborArt.mat(HarborArt.IRON, 0.6)
	holder.add_child(cap)
	HarborArt.merge_static(holder, "TierMesh")
	if time_of_day != null:
		time_of_day.register_glow_material(glass, 0.35, 2.2)


func _build_berth_3_piece() -> void:
	var holder := _add_tier_piece("berth_3", 3, Vector3(4.0, 0.8, 7.6))
	var iron := HarborArt.mat(HarborArt.IRON, 0.55)
	var rope := HarborArt.mat(HarborArt.ROPE, 0.95)
	var cleat := Node3D.new()
	cleat.name = "Cleat"
	cleat.position = Vector3(1.15, 0.0, -0.45)
	holder.add_child(cleat)
	cleat.add_child(HarborArt.box("Base", Vector3(0.55, 0.08, 0.16), Vector3(0.0, 0.04, 0.0), iron))
	var horn := HarborArt.cylinder("Horn", 0.055, 0.42, Vector3(0.0, 0.13, 0.0), iron, 8)
	horn.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	cleat.add_child(horn)
	var post := Node3D.new()
	post.name = "MooringPost"
	post.position = Vector3(-1.05, 0.0, -0.45)
	holder.add_child(post)
	post.add_child(HarborArt.cylinder("Pole", 0.11, 0.66, Vector3(0.0, 0.33, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9), 8))
	post.add_child(HarborArt.cylinder("Wrap", 0.13, 0.12, Vector3(0.0, 0.38, 0.0), rope, 8))
	HarborArt.merge_static(holder, "TierMesh")
	var buoy := HarborArt.model("watercraft-kit", "buoy-flag", 0.5)
	buoy.name = "BerthBuoy3"
	buoy.position = Vector3(3.2, -0.85, 1.3)
	holder.add_child(buoy)
	HarborArt.set_cast_shadow(buoy, false)
	_bobbers.append({"node": buoy, "base_y": -0.85, "phase": 2.4, "amp": 0.06, "roll": 0.07})


func _build_ferry_pier_piece() -> void:
	var holder := _add_tier_piece("ferry_pier", 4, Vector3(16.2, 0.0, 0.0))
	# Deck planks (one MultiMesh)
	var xf: Array[Transform3D] = []
	var col: Array[Color] = []
	var plank_mesh := BoxMesh.new()
	plank_mesh.size = Vector3.ONE
	var z := 0.45
	while z <= 9.56:
		xf.append(Transform3D(Basis.from_scale(Vector3(1.9, 0.1, 0.36)), Vector3(0.0, 0.64, z)))
		var base := HarborArt.TIMBER.lerp(HarborArt.TIMBER_LIGHT, fposmod(sin(z * 3.7) * 841.3, 1.0) * 0.7)
		col.append(base.darkened(fposmod(sin(z * 5.1) * 233.7, 1.0) * 0.1))
		z += 0.42
	_add_mmi_node(holder, "FerryDeck", plank_mesh, xf, col, _vc_material(0.92))
	holder.add_child(HarborArt.box("FerrySubstructure", Vector3(1.8, 0.24, 9.2), Vector3(0.0, 0.5, 5.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.95)))
	# Posts (one MultiMesh)
	var pxf: Array[Transform3D] = []
	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.11
	post_mesh.bottom_radius = 0.12
	post_mesh.height = 1.8
	post_mesh.radial_segments = 7
	post_mesh.rings = 1
	for px in [-0.92, 0.92]:
		for pz in [0.7, 2.1, 3.5, 4.9, 6.3, 7.7, 9.3]:
			pxf.append(Transform3D(Basis.IDENTITY, Vector3(float(px), 0.15, float(pz))))
	var posts_mmi := _add_mmi_node(holder, "FerryPosts", post_mesh, pxf, [], HarborArt.mat(HarborArt.PILING, 0.95))
	posts_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cream := HarborArt.mat(HarborArt.CREAM, 0.88)
	_tier_box(holder, "FerryRailL", Vector3(0.05, 0.06, 8.6), Vector3(-0.93, 1.12, 5.0), cream)
	_tier_box(holder, "FerryRailR", Vector3(0.05, 0.06, 8.6), Vector3(0.93, 1.12, 5.0), cream)
	_tier_box(holder, "FerryRamp", Vector3(1.2, 0.09, 1.5), Vector3(0.0, 0.8, 0.05), HarborArt.mat(HarborArt.TIMBER, 0.9), Vector3(10.0, 0.0, 0.0))
	HarborArt.merge_static(holder, "TierMesh", true) # substructure + rails + ramp, keeps shadow
	var sign := HarborArt.model("survival-kit", "signpost", 1.6)
	sign.name = "FerrySign"
	sign.position = Vector3(-0.66, 0.69, 0.95)
	holder.add_child(sign)
	HarborArt.set_cast_shadow(sign, false)
	var tug := HarborArt.model("watercraft-kit", "boat-tug-a", 0.85)
	tug.name = "FerryTug"
	tug.position = Vector3(2.0, -0.05, 7.2)
	tug.rotation.y = 0.15
	holder.add_child(tug)
	_bobbers.append({"node": tug, "base_y": -0.05, "phase": 0.7, "amp": 0.04, "roll": 0.035})


func _build_berth_4_piece() -> void:
	var holder := _add_tier_piece("berth_4", 4, Vector3(7.0, 0.0, 9.0))
	var timber_l := HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.9)
	var piling := HarborArt.mat(HarborArt.PILING, 0.95)
	var iron := HarborArt.mat(HarborArt.IRON, 0.55)
	holder.add_child(HarborArt.box("Pontoon", Vector3(1.7, 0.12, 1.0), Vector3(0.0, 0.01, 0.0), timber_l))
	for px in [-0.72, 0.72]:
		for pz in [-0.38, 0.38]:
			holder.add_child(HarborArt.cylinder("PontoonPost", 0.09, 1.0, Vector3(float(px), -0.1, float(pz)), piling, 7))
	holder.add_child(HarborArt.box("CleatBase", Vector3(0.4, 0.07, 0.14), Vector3(0.35, 0.11, 0.25), iron))
	var horn := HarborArt.cylinder("CleatHorn", 0.045, 0.34, Vector3(0.35, 0.18, 0.25), iron, 8)
	horn.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	holder.add_child(horn)
	HarborArt.merge_static(holder, "TierMesh")
	var buoy := HarborArt.model("watercraft-kit", "buoy", 0.5)
	buoy.name = "BerthBuoy4"
	buoy.position = Vector3(1.4, -0.05, 0.85)
	holder.add_child(buoy)
	HarborArt.set_cast_shadow(buoy, false)
	_bobbers.append({"node": buoy, "base_y": -0.05, "phase": 3.2, "amp": 0.06, "roll": 0.07})


func _build_big_crane_piece() -> void:
	var holder := _add_tier_piece("big_crane", 4, Vector3(10.2, 1.16, -9.6))
	var iron := HarborArt.mat(HarborArt.IRON, 0.55)
	var slate := HarborArt.mat(HarborArt.SHED_SLATE, 0.9)
	var roof := HarborArt.mat(HarborArt.ROOF_DARK, 0.9)
	var stone := HarborArt.mat(HarborArt.STONE, 0.95)
	holder.add_child(HarborArt.cylinder("Base", 0.58, 0.32, Vector3(0.0, 0.16, 0.0), stone, 10))
	_tier_box(holder, "Cabin", Vector3(0.68, 0.85, 0.68), Vector3(0.0, 0.75, 0.0), slate)
	_tier_box(holder, "CabinRoof", Vector3(0.8, 0.08, 0.8), Vector3(0.0, 1.215, 0.0), roof)
	_tier_box(holder, "CabinWindow", Vector3(0.34, 0.24, 0.04), Vector3(0.0, 0.88, 0.35), iron)
	holder.add_child(HarborArt.cylinder("Mast", 0.15, 2.9, Vector3(0.0, 2.55, 0.0), iron, 10))
	var jib := Node3D.new()
	jib.name = "Jib"
	jib.position = Vector3(0.0, 3.75, 0.0)
	jib.rotation.y = -0.75
	jib.set_meta("no_batch", true)
	holder.add_child(jib)
	_tier_box(jib, "JibBeam", Vector3(2.9, 0.13, 0.16), Vector3(1.25, 0.32, 0.0), iron, Vector3(0.0, 0.0, 17.0))
	_tier_box(jib, "Tie", Vector3(2.6, 0.06, 0.06), Vector3(1.3, 0.86, 0.0), iron)
	_tier_box(jib, "CounterJib", Vector3(0.95, 0.11, 0.14), Vector3(-0.45, 0.12, 0.0), iron)
	_tier_box(jib, "Counterweight", Vector3(0.5, 0.42, 0.4), Vector3(-0.8, -0.05, 0.0), stone)
	var hook_pivot := Node3D.new()
	hook_pivot.name = "HookPivot"
	hook_pivot.position = Vector3(2.62, 0.74, 0.0)
	hook_pivot.set_meta("no_batch", true)
	jib.add_child(hook_pivot)
	_tier_box(hook_pivot, "Cable", Vector3(0.035, 1.5, 0.035), Vector3(0.0, -0.75, 0.0), iron)
	_tier_box(hook_pivot, "Hook", Vector3(0.18, 0.2, 0.18), Vector3(0.0, -1.56, 0.0), iron)
	_tier_box(hook_pivot, "SwingingCrate", Vector3(0.58, 0.42, 0.46), Vector3(0.0, -1.86, 0.0), HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.88))
	_tier_box(hook_pivot, "CrateBand", Vector3(0.60, 0.10, 0.48), Vector3(0.0, -1.86, 0.0), HarborArt.mat(HarborArt.SHED_RED, 0.8))
	HarborArt.merge_static(hook_pivot, "HookMesh", false)
	HarborArt.merge_static(jib, "JibMesh", false)
	HarborArt.merge_static(holder, "TierMesh", true) # big crane tower keeps its shadow
	_cranes.append({"jib": jib, "hook": hook_pivot, "base_yaw": -0.75, "amp": 0.55, "speed": 0.34, "phase": 1.6, "hook_y": 0.74})

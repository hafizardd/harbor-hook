class_name WeatherVFX
extends Node3D
## Lightweight weather particles for the harbor diorama and fishing view (M14 #77):
## rain streaks, wind-driven sea spray mist, and storm gusts. Uses low particle counts
## in gl_compatibility so WebGL2 holds 60 fps.

var _rain: GPUParticles3D
var _spray: GPUParticles3D
var _rain_mat: ParticleProcessMaterial
var _spray_mat: ParticleProcessMaterial
var _rain_draw_mat: StandardMaterial3D
var _spray_draw_mat: StandardMaterial3D
var _rain_intensity: float = 0.0
var _spray_intensity: float = 0.0
var _wind_vec: Vector2 = Vector2(0.5, 0.0)
var _low_fx: bool = false
var _built: bool = false


func setup(low_effects: bool = false) -> void:
	_low_fx = low_effects
	if _built:
		return
	_built = true
	_build_rain()
	_build_spray()
	apply_weather(0.0, 0.0, Vector2(0.4, 0.1))


func _build_rain() -> void:
	_rain = GPUParticles3D.new()
	_rain.name = "RainParticles"
	_rain.amount = 64 if _low_fx else 160
	_rain.lifetime = 0.72
	_rain.preprocess = 0.35
	_rain.local_coords = false
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.visibility_aabb = AABB(Vector3(-22, -4, -22), Vector3(44, 24, 44))
	_rain.emitting = false

	_rain_mat = ParticleProcessMaterial.new()
	_rain_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_rain_mat.emission_box_extents = Vector3(11.5, 0.5, 11.5)
	_rain_mat.direction = Vector3(0.22, -1.0, 0.08)
	_rain_mat.spread = 3.0
	_rain_mat.initial_velocity_min = 17.0
	_rain_mat.initial_velocity_max = 22.0
	_rain_mat.gravity = Vector3(0.0, -4.0, 0.0)
	_rain_mat.scale_min = 0.85
	_rain_mat.scale_max = 1.2
	_rain.process_material = _rain_mat

	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.015, 0.90, 0.015)
	_rain_draw_mat = StandardMaterial3D.new()
	_rain_draw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rain_draw_mat.albedo_color = Color(0.78, 0.88, 0.98, 0.34)
	_rain_draw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = _rain_draw_mat
	_rain.draw_pass_1 = mesh
	_rain.position = Vector3(0.0, 12.0, 1.5)
	add_child(_rain)


func _build_spray() -> void:
	_spray = GPUParticles3D.new()
	_spray.name = "SprayParticles"
	_spray.amount = 20 if _low_fx else 48
	_spray.lifetime = 1.4
	_spray.preprocess = 0.4
	_spray.local_coords = false
	_spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spray.visibility_aabb = AABB(Vector3(-24, -2, -16), Vector3(48, 12, 42))
	_spray.emitting = false

	_spray_mat = ParticleProcessMaterial.new()
	_spray_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_spray_mat.emission_box_extents = Vector3(14.0, 0.25, 10.0)
	_spray_mat.direction = Vector3(1.0, 0.28, 0.25)
	_spray_mat.spread = 22.0
	_spray_mat.initial_velocity_min = 1.6
	_spray_mat.initial_velocity_max = 3.8
	_spray_mat.gravity = Vector3(0.0, -0.4, 0.0)
	_spray_mat.scale_min = 0.7
	_spray_mat.scale_max = 1.5
	_spray.process_material = _spray_mat

	var sm := QuadMesh.new()
	sm.size = Vector2(0.7, 0.46) # the soft edge takes about a third
	_spray_draw_mat = StandardMaterial3D.new()
	_spray_draw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spray_draw_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_spray_draw_mat.albedo_color = Color(0.92, 0.97, 0.99, 0.16)
	_spray_draw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spray_draw_mat.albedo_texture = _soft_puff()
	sm.material = _spray_draw_mat
	_spray.draw_pass_1 = sm
	_spray.position = Vector3(0.0, 0.9, 6.0)
	add_child(_spray)


## White in the middle, clear at the edge, so a droplet cloud has no corners.
static func _soft_puff() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	return tex


func apply_weather(rain_intensity: float, spray_intensity: float, wind_vec: Vector2) -> void:
	_rain_intensity = clampf(rain_intensity, 0.0, 1.0)
	_spray_intensity = clampf(spray_intensity, 0.0, 1.0)
	_wind_vec = wind_vec
	if _rain != null and _rain_mat != null:
		_rain.emitting = _rain_intensity > 0.05
		_rain.amount_ratio = clampf(_rain_intensity, 0.05, 1.0)
		var tilt := Vector3(wind_vec.x * 0.22, -1.0, wind_vec.y * 0.22).normalized()
		_rain_mat.direction = tilt
		_rain_mat.gravity = Vector3(wind_vec.x * 2.2, -5.0, wind_vec.y * 2.2)
		if _rain_draw_mat != null:
			_rain_draw_mat.albedo_color.a = lerpf(0.20, 0.44, _rain_intensity)
	if _spray != null and _spray_mat != null:
		_spray.emitting = _spray_intensity > 0.05
		_spray.amount_ratio = clampf(_spray_intensity, 0.05, 1.0)
		var wd := Vector3(wind_vec.x, 0.22, wind_vec.y)
		if wd.length_squared() < 0.01:
			wd = Vector3(1.0, 0.22, 0.2)
		_spray_mat.direction = wd.normalized()
		_spray_mat.initial_velocity_min = 1.2 + wind_vec.length() * 0.8
		_spray_mat.initial_velocity_max = 2.6 + wind_vec.length() * 1.4
		if _spray_draw_mat != null:
			_spray_draw_mat.albedo_color.a = lerpf(0.08, 0.24, _spray_intensity)


func is_rain_emitting() -> bool:
	return _rain != null and _rain.emitting


func is_spray_emitting() -> bool:
	return _spray != null and _spray.emitting


func get_particle_budget() -> int:
	var n := 0
	if _rain != null:
		n += _rain.amount
	if _spray != null:
		n += _spray.amount
	return n

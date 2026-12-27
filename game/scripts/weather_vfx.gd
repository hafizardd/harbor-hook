class_name WeatherVFX
extends Node3D
## Lightweight weather particles for the harbor diorama and fishing view (M14 #77, #249):
## rain streaks, wind-driven sea spray mist, and seasonal drift. Uses CPUParticles3D
## so the first rain/storm/snowfall never triggers a 2.5 s WebGL2/OpenGL3 GPU particle
## shader compile freeze.

## What drifts down in each season; summer air is clear.
const DRIFTS := {
	"spring": {"amount": 22, "speed": 1.0, "size": Vector2(0.10, 0.07), "from": Color(0.98, 0.80, 0.86), "to": Color(1.0, 0.95, 0.94)},
	"autumn": {"amount": 34, "speed": 1.3, "size": Vector2(0.17, 0.11), "from": Color(0.80, 0.34, 0.10), "to": Color(0.94, 0.70, 0.24)},
	"winter": {"amount": 150, "speed": 1.4, "size": Vector2(0.17, 0.17), "from": Color(1.0, 1.0, 1.0, 0.95), "to": Color(0.94, 0.97, 1.0, 0.85)},
}

static var _puff_tex: Texture2D

var _rain: CPUParticles3D
var _spray: CPUParticles3D
var _rain_draw_mat: StandardMaterial3D
var _spray_draw_mat: StandardMaterial3D
var _rain_intensity: float = 0.0
var _spray_intensity: float = 0.0
var _wind_vec: Vector2 = Vector2(0.5, 0.0)
var _low_fx: bool = false
var _particles_enabled: bool = true
var _built: bool = false
var _drift: CPUParticles3D # snowflakes, leaves or petals (#116)
var _season: String = ""


static func clear_caches() -> void:
	_puff_tex = null


func setup(low_effects: bool = false) -> void:
	_low_fx = low_effects
	var settings := get_node_or_null("/root/Settings")
	if settings != null and settings.has_method("is_weather_particles_enabled"):
		_particles_enabled = bool(settings.call("is_weather_particles_enabled"))
	else:
		_particles_enabled = not low_effects
	if _built:
		return
	_built = true
	_build_rain()
	_build_spray()
	apply_weather(0.0, 0.0, Vector2(0.4, 0.1))


func set_particles_enabled(enabled: bool) -> void:
	_particles_enabled = enabled
	_low_fx = not enabled
	if _rain != null:
		_rain.visible = enabled
	if _spray != null:
		_spray.visible = enabled
	if not enabled and _drift != null:
		_drift.queue_free()
		_drift = null
	elif enabled and _season != "" and _drift == null and DRIFTS.has(_season):
		var s := _season
		_season = ""
		set_season(s)
	apply_weather(_rain_intensity, _spray_intensity, _wind_vec)


func _build_rain() -> void:
	_rain = CPUParticles3D.new()
	_rain.name = "RainParticles"
	_rain.amount = 64 if _low_fx else 140
	_rain.lifetime = 0.72
	_rain.preprocess = 0.35
	_rain.local_coords = false
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.visibility_aabb = AABB(Vector3(-22, -4, -22), Vector3(44, 24, 44))
	_rain.emitting = false
	_rain.visible = _particles_enabled
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(11.5, 0.5, 11.5)
	_rain.direction = Vector3(0.22, -1.0, 0.08)
	_rain.spread = 3.0
	_rain.initial_velocity_min = 17.0
	_rain.initial_velocity_max = 22.0
	_rain.gravity = Vector3(0.0, -4.0, 0.0)
	_rain.scale_amount_min = 0.85
	_rain.scale_amount_max = 1.2

	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.015, 0.90, 0.015)
	_rain_draw_mat = StandardMaterial3D.new()
	_rain_draw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rain_draw_mat.albedo_color = Color(0.78, 0.88, 0.98, 0.34)
	_rain_draw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = _rain_draw_mat
	_rain.mesh = mesh
	_rain.position = Vector3(0.0, 12.0, 1.5)
	add_child(_rain)


func _build_spray() -> void:
	_spray = CPUParticles3D.new()
	_spray.name = "SprayParticles"
	_spray.amount = 20 if _low_fx else 44
	_spray.lifetime = 1.4
	_spray.preprocess = 0.4
	_spray.local_coords = false
	_spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spray.visibility_aabb = AABB(Vector3(-24, -2, -16), Vector3(48, 12, 42))
	_spray.emitting = false
	_spray.visible = _particles_enabled
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_spray.emission_box_extents = Vector3(14.0, 0.25, 10.0)
	_spray.direction = Vector3(1.0, 0.28, 0.25)
	_spray.spread = 22.0
	_spray.initial_velocity_min = 1.6
	_spray.initial_velocity_max = 3.8
	_spray.gravity = Vector3(0.0, -0.4, 0.0)
	_spray.scale_amount_min = 0.7
	_spray.scale_amount_max = 1.5

	var sm := QuadMesh.new()
	sm.size = Vector2(0.7, 0.46) # the soft edge takes about a third
	_spray_draw_mat = StandardMaterial3D.new()
	_spray_draw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spray_draw_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_spray_draw_mat.albedo_color = Color(0.92, 0.97, 0.99, 0.16)
	_spray_draw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spray_draw_mat.albedo_texture = _soft_puff()
	sm.material = _spray_draw_mat
	_spray.mesh = sm
	_spray.position = Vector3(0.0, 0.9, 6.0)
	add_child(_spray)


## White in the middle, clear at the edge, so a droplet cloud has no corners.
static func _soft_puff() -> Texture2D:
	if _puff_tex != null:
		return _puff_tex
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
	_puff_tex = tex
	return _puff_tex


## Snow falls in winter, leaves in autumn and petals in spring. Never on low effects.
func set_season(season: String) -> void:
	if season == _season:
		return
	_season = season
	if _drift != null:
		_drift.queue_free()
		_drift = null
	if _low_fx or not _particles_enabled or not DRIFTS.has(season):
		return
	var look: Dictionary = DRIFTS[season]
	_drift = CPUParticles3D.new()
	_drift.name = "SeasonDrift"
	_drift.amount = int(look["amount"])
	_drift.lifetime = 9.0
	_drift.preprocess = 9.0
	_drift.local_coords = false
	_drift.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drift.visibility_aabb = AABB(Vector3(-24, -14, -26), Vector3(48, 28, 48))
	_drift.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_drift.emission_box_extents = Vector3(16.0, 3.0, 14.0)
	_drift.direction = Vector3.DOWN
	_drift.spread = 25.0
	_drift.initial_velocity_min = float(look["speed"]) * 0.7
	_drift.initial_velocity_max = float(look["speed"])
	_drift.angle_min = -180.0
	_drift.angle_max = 180.0
	_drift.angular_velocity_min = -60.0
	_drift.angular_velocity_max = 60.0
	_drift.scale_amount_min = 0.6
	_drift.scale_amount_max = 1.2
	var tones := Gradient.new()
	tones.set_color(0, look["from"])
	tones.set_color(1, look["to"])
	_drift.color_initial_ramp = tones
	var draw := StandardMaterial3D.new()
	draw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	draw.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	draw.vertex_color_use_as_albedo = true
	draw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if season == "winter":
		draw.albedo_texture = _soft_puff()
		var quad := QuadMesh.new()
		quad.size = look["size"]
		quad.material = draw
		_drift.mesh = quad
	else:
		_drift.mesh = _leaf_mesh(look["size"], draw)
	_drift.position = Vector3(0.0, 10.0, -5.0)
	add_child(_drift)
	_sync_drift()


## A pointed oval, so a leaf or a petal does not fall as a square.
static func _leaf_mesh(leaf_size: Vector2, material: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := PackedVector2Array([Vector2(-0.62, 0.0), Vector2(-0.25, 0.42), Vector2(0.20, 0.40), Vector2(0.62, 0.0), Vector2(0.20, -0.40), Vector2(-0.25, -0.42)])
	for i in rim.size():
		for p: Vector2 in [Vector2.ZERO, rim[(i + 1) % rim.size()], rim[i]]:
			st.set_color(Color.WHITE)
			st.add_vertex(Vector3(p.x * leaf_size.x, p.y * leaf_size.y, 0.0) * 1.15)
	st.set_material(material)
	return st.commit()


## Rain washes the air clear, except in winter, when it comes down as sleet;
## the wind carries what falls.
func _sync_drift() -> void:
	if _drift == null:
		return
	_drift.emitting = _particles_enabled and (_rain_intensity <= 0.05 or _season == "winter")
	_drift.gravity = Vector3(_wind_vec.x * 0.12, -0.05, _wind_vec.y * 0.12)


func is_drift_emitting() -> bool:
	return _drift != null and _drift.emitting


func apply_weather(rain_intensity: float, spray_intensity: float, wind_vec: Vector2) -> void:
	_rain_intensity = clampf(rain_intensity, 0.0, 1.0)
	_spray_intensity = clampf(spray_intensity, 0.0, 1.0)
	_wind_vec = wind_vec
	_sync_drift()
	if _rain != null:
		var rain_on := _particles_enabled and _rain_intensity > 0.05
		_rain.emitting = rain_on
		_rain.visible = rain_on
		var tilt := Vector3(wind_vec.x * 0.22, -1.0, wind_vec.y * 0.22).normalized()
		_rain.direction = tilt
		_rain.gravity = Vector3(wind_vec.x * 2.2, -5.0, wind_vec.y * 2.2)
		if _rain_draw_mat != null:
			_rain_draw_mat.albedo_color.a = lerpf(0.20, 0.44, _rain_intensity)
	if _spray != null:
		var spray_on := _particles_enabled and _spray_intensity > 0.05
		_spray.emitting = spray_on
		_spray.visible = spray_on
		var wd := Vector3(wind_vec.x, 0.22, wind_vec.y)
		if wd.length_squared() < 0.01:
			wd = Vector3(1.0, 0.22, 0.2)
		_spray.direction = wd.normalized()
		_spray.initial_velocity_min = 1.2 + wind_vec.length() * 0.8
		_spray.initial_velocity_max = 2.6 + wind_vec.length() * 1.4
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
	if _drift != null:
		n += _drift.amount
	return n

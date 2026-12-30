class_name TimeOfDay
extends Node
## Continuous harbor lighting cycle: dawn -> bright day -> golden hour -> dusk (lanterns on) -> night.
## Drives the sun, ambient, fog/background, water shader colours, and registered lantern lights.
## `time` is 0..1 over one day. This is the harbor's only clock: `midnight_passed` is what
## turns the calendar page, so the date and the hour on screen always agree. The HUD's speed
## sets `cycle_seconds`; `skip_to_night()` / `skip_to_day()` serve the Night/Day button.

signal phase_changed(is_night: bool)
## The running clock went past 00:00. Not sent by set_time() or the skips.
signal midnight_passed
## The running clock went past the late-afternoon auction bell (~17:00). Not sent by set_time() or the skips.
signal auction_bell_rung

## Baked shoreline distance mask (tools/bake_shore_mask.gd). World XZ bounds: min (-48,-48), size 96x96.
const SHORE_MASK_PATH := "res://assets/textures/shore_mask.png"
const SHORE_BOUNDS := Vector4(-48.0, -48.0, 96.0, 96.0)

## 00:00 on the `time` scale, see get_clock_string().
const MIDNIGHT := 0.92
## Late-afternoon auction bell (~17:05 on get_clock_string()).
const AUCTION_BELL_TIME := 0.61

@export var cycle_seconds: float = 300.0
@export var running: bool = true
## The harbor's Pause (#134): stops the clock and the light, not the weather.
var paused: bool = false

var time: float = 0.30
var sun: DirectionalLight3D
var environment: Environment
var water_material: ShaderMaterial
var _lanterns: Array[Dictionary] = [] # { light: OmniLight3D, energy: float, glow: StandardMaterial3D }
var _glow_materials: Array[Dictionary] = [] # { mat: StandardMaterial3D, day: float, night: float }
var _was_night: bool = false
var _bell_rang_today: bool = false

# Weather visual blending (M14 #77)
var _weather_id: String = "clear"
var _cur_sky_tint: Color = Color(1.0, 1.0, 1.0)
var _tgt_sky_tint: Color = Color(1.0, 1.0, 1.0)
var _cur_fog_tint: Color = Color(1.0, 1.0, 1.0)
var _tgt_fog_tint: Color = Color(1.0, 1.0, 1.0)
var _cur_fog_begin: float = 34.0
var _tgt_fog_begin: float = 34.0
var _cur_fog_end: float = 95.0
var _tgt_fog_end: float = 95.0
## Meters added to the fog's start and end (DioramaCamera.fog_shift).
var fog_shift: float = 0.0
var _cur_sun_mult: float = 1.0
var _tgt_sun_mult: float = 1.0
var _cur_amb_mult: float = 1.0
var _tgt_amb_mult: float = 1.0
var _cur_wave_height: float = 0.07
var _tgt_wave_height: float = 0.07
var _cur_water_speed: float = 1.0
var _tgt_water_speed: float = 1.0
var _lightning_enabled: bool = false
var _lightning_timer: float = 4.5
var _lightning_flash: float = 0.0
var _lightning_rng := RandomNumberGenerator.new()
var _last_fog_shift: float = -9999.0
var _needs_apply: bool = true

# Keyframes: t, sun colour, sun energy, sun pitch, ambient colour, ambient energy, bg/fog colour,
#            water shallow, water deep, water sky, lantern factor
var _keys: Array = [
	[0.00, Color(1.00, 0.70, 0.55), 0.45, -10.0, Color(0.62, 0.62, 0.78), 0.40, Color(0.60, 0.62, 0.72), Color(0.38, 0.55, 0.60), Color(0.15, 0.27, 0.35), Color(0.96, 0.78, 0.74), 0.6],
	[0.10, Color(1.00, 0.88, 0.74), 0.85, -28.0, Color(0.66, 0.74, 0.84), 0.42, Color(0.55, 0.68, 0.74), Color(0.33, 0.58, 0.60), Color(0.12, 0.30, 0.38), Color(0.80, 0.86, 0.90), 0.0],
	[0.40, Color(1.00, 0.96, 0.88), 1.05, -52.0, Color(0.70, 0.80, 0.88), 0.42, Color(0.52, 0.68, 0.76), Color(0.32, 0.58, 0.60), Color(0.11, 0.30, 0.38), Color(0.76, 0.86, 0.92), 0.0],
	[0.62, Color(1.00, 0.84, 0.62), 1.00, -34.0, Color(0.74, 0.74, 0.80), 0.40, Color(0.64, 0.66, 0.70), Color(0.34, 0.60, 0.60), Color(0.12, 0.30, 0.38), Color(0.98, 0.80, 0.62), 0.0],
	[0.72, Color(1.00, 0.62, 0.36), 0.80, -14.0, Color(0.66, 0.56, 0.62), 0.42, Color(0.72, 0.54, 0.50), Color(0.40, 0.54, 0.58), Color(0.16, 0.26, 0.36), Color(1.00, 0.62, 0.40), 0.7],
	[0.80, Color(0.60, 0.58, 0.86), 0.32, -24.0, Color(0.32, 0.36, 0.56), 0.50, Color(0.20, 0.24, 0.38), Color(0.18, 0.32, 0.42), Color(0.06, 0.12, 0.22), Color(0.36, 0.40, 0.62), 1.0],
	[0.92, Color(0.56, 0.68, 1.00), 0.26, -48.0, Color(0.26, 0.34, 0.52), 0.52, Color(0.08, 0.13, 0.22), Color(0.14, 0.28, 0.38), Color(0.04, 0.09, 0.17), Color(0.24, 0.32, 0.50), 1.0],
	[1.00, Color(1.00, 0.70, 0.55), 0.45, -10.0, Color(0.62, 0.62, 0.78), 0.40, Color(0.60, 0.62, 0.72), Color(0.38, 0.55, 0.60), Color(0.15, 0.27, 0.35), Color(0.96, 0.78, 0.74), 0.6],
]


func setup(p_sun: DirectionalLight3D, p_env: Environment, p_water: ShaderMaterial) -> void:
	sun = p_sun
	environment = p_env
	water_material = p_water
	if water_material != null:
		water_material.set_shader_parameter("noise_tex", HarborArt.water_noise_texture())
		if ResourceLoader.exists(SHORE_MASK_PATH):
			var mask := load(SHORE_MASK_PATH) as Texture2D
			if mask != null:
				water_material.set_shader_parameter("shore_mask", mask)
				water_material.set_shader_parameter("shore_bounds", SHORE_BOUNDS)
				water_material.set_shader_parameter("use_shore_mask", 1.0)
			else:
				water_material.set_shader_parameter("use_shore_mask", 0.0)
		else:
			water_material.set_shader_parameter("use_shore_mask", 0.0)
	apply()


func register_lantern(light: OmniLight3D, energy: float, glow_mat: StandardMaterial3D = null) -> void:
	_lanterns.append({"light": light, "energy": energy, "glow": glow_mat})
	apply()


## Registers a shared emissive StandardMaterial3D (windows, lamps) whose emission energy
## blends from day_energy (lantern factor 0) to night_energy (lantern factor 1).
func register_glow_material(mat: StandardMaterial3D, day_energy: float, night_energy: float) -> void:
	if mat == null:
		return
	mat.emission_enabled = true
	_glow_materials.append({"mat": mat, "day": day_energy, "night": night_energy})
	apply()


func set_glow_energies(mat: StandardMaterial3D, day_energy: float, night_energy: float) -> void:
	for g in _glow_materials:
		if g["mat"] == mat:
			g["day"] = day_energy
			g["night"] = night_energy
			break
	apply()


func set_lantern_energy(light: OmniLight3D, energy: float) -> void:
	for l in _lanterns:
		if l["light"] == light:
			l["energy"] = energy
			break
	apply()


func _process(delta: float) -> void:
	var dirty := _needs_apply or not is_equal_approx(_last_fog_shift, fog_shift)
	if not _cur_sky_tint.is_equal_approx(_tgt_sky_tint) \
			or not _cur_fog_tint.is_equal_approx(_tgt_fog_tint) \
			or absf(_cur_fog_begin - _tgt_fog_begin) > 0.01 \
			or absf(_cur_fog_end - _tgt_fog_end) > 0.01 \
			or absf(_cur_sun_mult - _tgt_sun_mult) > 0.001 \
			or absf(_cur_amb_mult - _tgt_amb_mult) > 0.001 \
			or absf(_cur_wave_height - _tgt_wave_height) > 0.0005 \
			or absf(_cur_water_speed - _tgt_water_speed) > 0.001:
		var blend := 1.0 - exp(-2.2 * delta)
		_cur_sky_tint = _cur_sky_tint.lerp(_tgt_sky_tint, blend)
		_cur_fog_tint = _cur_fog_tint.lerp(_tgt_fog_tint, blend)
		_cur_fog_begin = lerpf(_cur_fog_begin, _tgt_fog_begin, blend)
		_cur_fog_end = lerpf(_cur_fog_end, _tgt_fog_end, blend)
		_cur_sun_mult = lerpf(_cur_sun_mult, _tgt_sun_mult, blend)
		_cur_amb_mult = lerpf(_cur_amb_mult, _tgt_amb_mult, blend)
		_cur_wave_height = lerpf(_cur_wave_height, _tgt_wave_height, blend)
		_cur_water_speed = lerpf(_cur_water_speed, _tgt_water_speed, blend)
		dirty = true
	if _lightning_enabled and not WorldTime.frozen:
		_lightning_timer -= delta
		if _lightning_timer <= 0.0:
			_lightning_flash = 1.0
			_lightning_timer = _lightning_rng.randf_range(5.5, 11.5)
			dirty = true
	if _lightning_flash > 0.0:
		_lightning_flash = maxf(0.0, _lightning_flash - delta * 3.8)
		dirty = true
	var turned := false
	var bell_rang := false
	if running and not paused and cycle_seconds > 0.0:
		var next := time + delta / cycle_seconds
		turned = time < MIDNIGHT and next >= MIDNIGHT
		bell_rang = not _bell_rang_today and time < AUCTION_BELL_TIME and next >= AUCTION_BELL_TIME
		if bell_rang:
			_bell_rang_today = true
		if turned:
			_bell_rang_today = false
		time = fposmod(next, 1.0)
		dirty = true
	if dirty:
		apply()
	if bell_rang:
		auction_bell_rung.emit()
	if turned:
		midnight_passed.emit()


func set_weather(info: Dictionary, instant: bool = false) -> void:
	_weather_id = str(info.get("id", info.get("state", "clear")))
	_tgt_sky_tint = _arr_to_color(info.get("sky_tint", [1.0, 1.0, 1.0]))
	_tgt_fog_tint = _arr_to_color(info.get("fog_tint", [1.0, 1.0, 1.0]))
	_tgt_fog_begin = float(info.get("fog_depth_begin", 34.0))
	_tgt_fog_end = float(info.get("fog_depth_end", 95.0))
	_tgt_sun_mult = float(info.get("sun_mult", 1.0))
	_tgt_amb_mult = float(info.get("ambient_mult", 1.0))
	_tgt_wave_height = float(info.get("wave_height", 0.07))
	_tgt_water_speed = float(info.get("water_time_scale", 1.0))
	_lightning_enabled = bool(info.get("lightning", false))
	if not _lightning_enabled:
		_lightning_flash = 0.0
	if instant:
		_cur_sky_tint = _tgt_sky_tint
		_cur_fog_tint = _tgt_fog_tint
		_cur_fog_begin = _tgt_fog_begin
		_cur_fog_end = _tgt_fog_end
		_cur_sun_mult = _tgt_sun_mult
		_cur_amb_mult = _tgt_amb_mult
		_cur_wave_height = _tgt_wave_height
		_cur_water_speed = _tgt_water_speed
	apply()


func get_weather_id() -> String:
	return _weather_id


func get_wave_height() -> float:
	return _cur_wave_height


func get_fog_end() -> float:
	return _cur_fog_end


func trigger_lightning_flash(strength: float = 1.0) -> void:
	_lightning_flash = clampf(strength, 0.0, 1.0)
	apply()


func _arr_to_color(raw: Variant) -> Color:
	if typeof(raw) == TYPE_ARRAY and (raw as Array).size() >= 3:
		var a := raw as Array
		return Color(float(a[0]), float(a[1]), float(a[2]))
	return Color.WHITE


func is_night() -> bool:
	return time >= 0.78 or time < 0.04


## Morning is still tomorrow: true from dawn until 00:00.
func is_before_midnight() -> bool:
	return time < MIDNIGHT


func set_time(t: float) -> void:
	time = fposmod(t, 1.0)
	_bell_rang_today = time >= AUCTION_BELL_TIME and time < MIDNIGHT
	apply()


func skip_to_night() -> void:
	set_time(0.84)


func skip_to_day() -> void:
	set_time(0.18)


func get_clock_string() -> String:
	var hours := hour_at(time)
	return "%02d:%02d" % [int(hours), int(fmod(hours, 1.0) * 60.0)]


## Hour of the day, 0 to 24, for a point on the `time` scale.
static func hour_at(at: float) -> float:
	# Piecewise map: long bright day, short night (0.0 = 05:00 dawn, 0.72 = 19:30 sunset).
	var keys := [[0.0, 5.0], [0.10, 7.0], [0.40, 12.5], [0.72, 19.5], [0.80, 20.75], [0.92, 24.0], [1.0, 29.0]]
	var hours := 5.0
	for i in range(keys.size() - 1):
		if at >= float(keys[i][0]) and at <= float(keys[i + 1][0]):
			var f := (at - float(keys[i][0])) / (float(keys[i + 1][0]) - float(keys[i][0]))
			hours = lerpf(float(keys[i][1]), float(keys[i + 1][1]), f)
			break
	return fposmod(hours, 24.0)


func apply() -> void:
	_needs_apply = false
	_last_fog_shift = fog_shift
	var a: Array = _keys[0]
	var b: Array = _keys[1]
	for i in range(_keys.size() - 1):
		if time >= float(_keys[i][0]) and time <= float(_keys[i + 1][0]):
			a = _keys[i]
			b = _keys[i + 1]
			break
	var span := maxf(float(b[0]) - float(a[0]), 0.0001)
	var f := smoothstep(0.0, 1.0, (time - float(a[0])) / span)

	var sun_col: Color = (a[1] as Color).lerp(b[1], f)
	var sun_energy := lerpf(a[2], b[2], f) * _cur_sun_mult
	var sun_pitch := lerpf(a[3], b[3], f)
	var amb_col: Color = (a[4] as Color).lerp(b[4], f)
	var amb_energy := lerpf(a[5], b[5], f) * _cur_amb_mult
	var bg_col: Color = ((a[6] as Color).lerp(b[6], f)) * _cur_sky_tint
	var fog_col: Color = ((a[6] as Color).lerp(b[6], f)) * _cur_fog_tint
	var w_shallow: Color = (a[7] as Color).lerp(b[7], f)
	var w_deep: Color = (a[8] as Color).lerp(b[8], f)
	var w_sky: Color = ((a[9] as Color).lerp(b[9], f)) * _cur_sky_tint
	var lantern := clampf(lerpf(a[10], b[10], f) + (0.45 if _weather_id in ["storm", "fog"] else 0.0), 0.0, 1.0)
	if _lightning_flash > 0.0:
		var flash := _lightning_flash * _lightning_flash
		sun_energy += flash * 1.4
		amb_energy += flash * 0.65
		bg_col = bg_col.lerp(Color(0.88, 0.94, 1.0), flash * 0.65)
		fog_col = fog_col.lerp(Color(0.85, 0.92, 1.0), flash * 0.55)

	if sun != null:
		sun.light_color = sun_col
		sun.light_energy = sun_energy
		# Sun swings east -> west across the day; moonlight comes from the opposite side.
		var yaw := lerpf(70.0, -40.0, clampf(time / 0.78, 0.0, 1.0))
		sun.rotation_degrees = Vector3(sun_pitch, yaw, 0.0)
	if environment != null:
		environment.background_color = bg_col
		environment.fog_light_color = fog_col
		environment.fog_depth_begin = _cur_fog_begin + fog_shift
		environment.fog_depth_end = _cur_fog_end + fog_shift
		environment.ambient_light_color = amb_col
		environment.ambient_light_energy = amb_energy
	if water_material != null:
		water_material.set_shader_parameter("shallow_color", w_shallow)
		water_material.set_shader_parameter("deep_color", w_deep)
		water_material.set_shader_parameter("sky_color", w_sky)
		water_material.set_shader_parameter("wave_height", _cur_wave_height)
		water_material.set_shader_parameter("time_scale", _cur_water_speed)
	var kept_lanterns: Array[Dictionary] = []
	for l in _lanterns:
		var raw_light: Variant = l["light"]
		if raw_light != null and not is_instance_valid(raw_light):
			continue
		kept_lanterns.append(l)
		if raw_light != null:
			var light := raw_light as OmniLight3D
			light.light_energy = float(l["energy"]) * lantern
			light.visible = lantern > 0.02
		var glow: StandardMaterial3D = l["glow"]
		if glow != null:
			SeasonPaint.set_glow(glow, 0.25 + lantern * 2.2)
	if kept_lanterns.size() != _lanterns.size():
		_lanterns = kept_lanterns
	for g in _glow_materials:
		var gm: StandardMaterial3D = g["mat"]
		if gm != null:
			SeasonPaint.set_glow(gm, lerpf(float(g["day"]), float(g["night"]), lantern))

	var night := is_night()
	if night != _was_night:
		_was_night = night
		phase_changed.emit(night)

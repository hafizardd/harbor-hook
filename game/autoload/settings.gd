extends Node
## Settings autoload: audio volumes per bus, graphics presets (low/medium/high/custom)
## plus individual video toggles (shadows, glow, MSAA, 3D resolution scale, simple water,
## weather particles, VSync, FPS limit), assists and window mode, persisted to
## user://settings.cfg.
##
## Read with get_value()/the typed helpers, write with set_value() (applies
## and saves). Listen to `changed` to react.

signal changed(key: String, value: Variant)

const DEFAULT_PATH := "user://settings.cfg"
## Pre-M7 HarborAudio settings file; migrated once, then left alone.
const LEGACY_AUDIO_PATH := "user://harbor_settings.json"
const BUSES: Array[String] = ["Master", "Music", "Ambience", "SFX", "UI"]
const AUTOSAVE_OPTIONS: Array[int] = [0, 5, 10, 15]
const PRESET_ORDER: Array[String] = ["low", "medium", "high"]
const RESOLUTION_SCALES: Array[float] = [0.75, 0.85, 1.0]
const MSAA_OPTIONS: Array[int] = [0, 1, 2] # Off, 2x, 4x
const FPS_LIMIT_OPTIONS: Array[int] = [30, 60, 0] # 0 = Unlimited

const GRAPHICS_PRESETS: Dictionary = {
	"low": {
		"video/shadows": false,
		"video/glow": false,
		"video/msaa": 0,
		"video/resolution_scale": 0.75,
		"video/simple_water": true,
		"video/weather_particles": false,
	},
	"medium": {
		"video/shadows": true,
		"video/glow": false,
		"video/msaa": 0,
		"video/resolution_scale": 1.0,
		"video/simple_water": false,
		"video/weather_particles": true,
	},
	"high": {
		"video/shadows": true,
		"video/glow": true,
		"video/msaa": 1,
		"video/resolution_scale": 1.0,
		"video/simple_water": false,
		"video/weather_particles": true,
	},
}

const PRESET_KEYS: Array[String] = [
	"video/shadows",
	"video/glow",
	"video/msaa",
	"video/resolution_scale",
	"video/simple_water",
	"video/weather_particles",
]

const DEFAULTS := {
	"audio/master_volume": 0.8, # linear 0..1
	"audio/music_volume": 0.7,
	"audio/ambience_volume": 0.75,
	"audio/sfx_volume": 0.8,
	"audio/ui_volume": 0.8,
	"audio/muted": false,
	"video/effects_quality": "high", # low | medium | high | custom
	"video/shadows": true,
	"video/glow": true,
	"video/msaa": 1, # 0 = Off, 1 = 2x, 2 = 4x
	"video/resolution_scale": 1.0, # 0.75 | 0.85 | 1.0
	"video/simple_water": false,
	"video/weather_particles": true,
	"video/vsync": true,
	"video/fps_limit": 0, # 0 = unlimited, 30, 60
	"video/window_mode": "windowed", # windowed | fullscreen
	"ui/reduce_motion": false,
	"assists/fishing_auto_strike": false,
	"assists/fishing_slow_fight": false,
	"assists/colorblind_cues": false,
	"assists/fishing_wide_band": false,
	"assists/fishing_no_snap": false,
	"assists/fishing_toggle_reel": false,
	"story/skip_cutscenes": false,
	"story/suppressed_cutscenes": "",
	"ui/language": "", # a key of Loc.LANGUAGES; empty follows the computer
	"help/tips": true,
	"help/seen_tips": "", # tip ids from data/tutorial.json, comma separated
	"gameplay/autosave_minutes": 5, # 0 = off; 5, 10, 15 minutes
}

var path: String = DEFAULT_PATH
var _values: Dictionary = {}
var _applying_preset: bool = false


func _ready() -> void:
	_ensure_buses()
	load_settings()
	apply_all()


func get_value(key: String) -> Variant:
	return _values.get(key, DEFAULTS.get(key))


## Sets, applies and (by default) saves one setting.
func set_value(key: String, value: Variant, persist: bool = true) -> void:
	if not DEFAULTS.has(key):
		push_warning("Settings: unknown key %s" % key)
		return
	if key == "video/effects_quality" and not _applying_preset:
		var preset := str(value).to_lower()
		if GRAPHICS_PRESETS.has(preset):
			apply_graphics_preset(preset, persist)
			return
	_values[key] = value
	_apply(key)
	var preset_changed := false
	if key in PRESET_KEYS and not _applying_preset:
		var detected := match_graphics_preset()
		if str(_values.get("video/effects_quality", "")) != detected:
			_values["video/effects_quality"] = detected
			preset_changed = true
	if persist:
		save_settings()
	changed.emit(key, value)
	if preset_changed:
		changed.emit("video/effects_quality", _values["video/effects_quality"])


## Applies a named graphics template (low, medium, high) and updates all
## template-controlled video keys live without touching VSync or FPS limit.
func apply_graphics_preset(preset: String, persist: bool = true) -> void:
	var p := preset.to_lower()
	if not GRAPHICS_PRESETS.has(p):
		push_warning("Settings: unknown graphics preset %s" % preset)
		return
	var spec: Dictionary = GRAPHICS_PRESETS[p]
	_applying_preset = true
	_values["video/effects_quality"] = p
	for k: String in PRESET_KEYS:
		_values[k] = spec[k]
		_apply(k)
	_applying_preset = false
	if persist:
		save_settings()
	for k: String in PRESET_KEYS:
		changed.emit(k, _values[k])
	changed.emit("video/effects_quality", p)


## Returns "low", "medium", or "high" when the current individual video settings
## match a template exactly, otherwise "custom".
func match_graphics_preset() -> String:
	for p: String in PRESET_ORDER:
		var spec: Dictionary = GRAPHICS_PRESETS[p]
		var same := true
		for k: String in PRESET_KEYS:
			var cur: Variant = get_value(k)
			var want: Variant = spec[k]
			if typeof(want) == TYPE_FLOAT:
				if absf(float(cur) - float(want)) > 0.01:
					same = false
					break
			elif cur != want:
				same = false
				break
		if same:
			return p
	return "custom"


## First-run auto-detect (#250): picks a sensible preset for the detected GPU/platform
## without ever overriding a saved user choice.
static func detect_initial_preset() -> String:
	if OS.has_feature("web"):
		return "low"
	if DisplayServer.get_name() == "headless":
		return "high"
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	if gpu == "" or gpu.contains("llvmpipe") or gpu.contains("swiftshader") \
			or gpu.contains("software") or gpu.contains("basic render"):
		return "low"
	if gpu.contains("nvidia") or gpu.contains("geforce") or gpu.contains("rtx") \
			or gpu.contains("gtx") or gpu.contains("radeon rx") or gpu.contains("arc"):
		return "high"
	if gpu.contains("intel") or gpu.contains("uhd") or gpu.contains("iris") \
			or gpu.contains("vega") or gpu.contains("radeon graphics") or gpu.contains("apple"):
		return "medium"
	return "medium"


func is_muted() -> bool:
	return bool(get_value("audio/muted"))


func set_muted(value: bool, persist: bool = true) -> void:
	set_value("audio/muted", value, persist)


## The chosen language, or the computer's own when the game speaks it.
func get_language() -> String:
	var chosen := str(get_value("ui/language"))
	if Loc.LANGUAGES.has(chosen):
		return chosen
	# Tests read English texts, whatever the computer speaks.
	var own := Loc.SOURCE if DisplayServer.get_name() == "headless" else OS.get_locale_language()
	return own if Loc.LANGUAGES.has(own) else Loc.SOURCE


func next_language() -> void:
	var all: Array = Loc.LANGUAGES.keys()
	set_value("ui/language", all[(all.find(get_language()) + 1) % all.size()])


func get_effects_quality() -> String:
	return str(get_value("video/effects_quality"))


func is_low_effects() -> bool:
	return get_effects_quality() == "low"


func is_shadows_enabled() -> bool:
	return bool(get_value("video/shadows"))


func is_glow_enabled() -> bool:
	return bool(get_value("video/glow"))


func get_msaa_level() -> int:
	return clampi(int(get_value("video/msaa")), 0, 2)


func get_viewport_msaa() -> Viewport.MSAA:
	match get_msaa_level():
		1:
			return Viewport.MSAA_2X
		2:
			return Viewport.MSAA_4X
		_:
			return Viewport.MSAA_DISABLED


func get_resolution_scale() -> float:
	return clampf(float(get_value("video/resolution_scale")), 0.5, 1.0)


func is_simple_water() -> bool:
	return bool(get_value("video/simple_water"))


func is_weather_particles_enabled() -> bool:
	return bool(get_value("video/weather_particles"))


func is_vsync_enabled() -> bool:
	return bool(get_value("video/vsync"))


func get_fps_limit() -> int:
	var lim := int(get_value("video/fps_limit"))
	return lim if lim in FPS_LIMIT_OPTIONS else 0


func is_reduce_motion() -> bool:
	return bool(get_value("ui/reduce_motion"))


func set_reduce_motion(value: bool, persist: bool = true) -> void:
	set_value("ui/reduce_motion", value, persist)


func get_autosave_minutes() -> int:
	var mins := int(get_value("gameplay/autosave_minutes"))
	return mins if mins in AUTOSAVE_OPTIONS else 5


func set_autosave_minutes(minutes: int, persist: bool = true) -> void:
	var valid := minutes if minutes in AUTOSAVE_OPTIONS else 5
	set_value("gameplay/autosave_minutes", valid, persist)


func is_cutscene_suppressed(cutscene_id: String) -> bool:
	if bool(get_value("story/skip_cutscenes")):
		return true
	var raw := str(get_value("story/suppressed_cutscenes"))
	if raw == "":
		return false
	for part in raw.split(",", false):
		if part.strip_edges() == cutscene_id:
			return true
	return false


func suppress_cutscene(cutscene_id: String, persist: bool = true) -> void:
	if cutscene_id == "" or is_cutscene_suppressed(cutscene_id):
		return
	var raw := str(get_value("story/suppressed_cutscenes"))
	var items: PackedStringArray = PackedStringArray()
	if raw != "":
		for part in raw.split(",", false):
			var p := part.strip_edges()
			if p != "":
				items.append(p)
	items.append(cutscene_id)
	set_value("story/suppressed_cutscenes", ",".join(items), persist)


func reset_to_defaults() -> void:
	_values = _defaults()
	apply_all()


func _defaults() -> Dictionary:
	var out := DEFAULTS.duplicate(true)
	var preset := detect_initial_preset()
	out["video/effects_quality"] = preset
	var spec: Dictionary = GRAPHICS_PRESETS.get(preset, GRAPHICS_PRESETS["high"])
	for k: String in PRESET_KEYS:
		out[k] = spec[k]
	return out


func save_settings(p_path: String = "") -> bool:
	var cfg := ConfigFile.new()
	for key in DEFAULTS.keys():
		var parts := str(key).split("/", false, 1)
		cfg.set_value(parts[0], parts[1], get_value(key))
	return cfg.save(p_path if p_path != "" else path) == OK


func load_settings(p_path: String = "") -> bool:
	var target := p_path if p_path != "" else path
	var defaults := _defaults()
	_values = defaults.duplicate(true)
	var cfg := ConfigFile.new()
	if cfg.load(target) != OK:
		return _migrate_legacy_audio()
	# Read video/effects_quality first so older configs without individual
	# video/* keys migrate cleanly into that preset's individual flags.
	var saved_quality := str(cfg.get_value("video", "effects_quality", defaults["video/effects_quality"])).to_lower()
	if GRAPHICS_PRESETS.has(saved_quality):
		_values["video/effects_quality"] = saved_quality
		var spec: Dictionary = GRAPHICS_PRESETS[saved_quality]
		for pk: String in PRESET_KEYS:
			_values[pk] = spec[pk]
	for key in DEFAULTS.keys():
		if key == "video/effects_quality":
			continue
		var parts := str(key).split("/", false, 1)
		if not cfg.has_section_key(parts[0], parts[1]):
			continue
		var v: Variant = cfg.get_value(parts[0], parts[1], _values[key])
		if typeof(v) == typeof(DEFAULTS[key]) or (typeof(DEFAULTS[key]) == TYPE_FLOAT and typeof(v) == TYPE_INT):
			_values[key] = float(v) if typeof(DEFAULTS[key]) == TYPE_FLOAT else v
	_values["video/effects_quality"] = match_graphics_preset()
	return true


func apply_all() -> void:
	for key in DEFAULTS.keys():
		_apply(key)


func _apply(key: String) -> void:
	match key:
		"audio/master_volume", "audio/muted":
			_apply_bus("Master", float(get_value("audio/master_volume")), is_muted())
		"audio/music_volume":
			_apply_bus("Music", float(get_value(key)), false)
		"audio/ambience_volume":
			_apply_bus("Ambience", float(get_value(key)), false)
		"audio/sfx_volume":
			_apply_bus("SFX", float(get_value(key)), false)
		"audio/ui_volume":
			_apply_bus("UI", float(get_value(key)), false)
		"ui/language":
			TranslationServer.set_locale(get_language())
		"video/window_mode":
			_apply_window_mode(str(get_value(key)))
		"video/vsync":
			_apply_vsync(is_vsync_enabled())
		"video/fps_limit":
			_apply_fps_limit(get_fps_limit())
		"video/msaa":
			_apply_msaa()
		"video/resolution_scale":
			_apply_resolution_scale()


func _apply_bus(bus_name: String, linear: float, mute: bool) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(clampf(linear, 0.0, 1.0)))
	AudioServer.set_bus_mute(idx, mute)


func _apply_window_mode(mode: String) -> void:
	# Headless runs and the web build manage their own window.
	if DisplayServer.get_name() == "headless" or OS.has_feature("web"):
		return
	var target := DisplayServer.WINDOW_MODE_FULLSCREEN if mode == "fullscreen" else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != target:
		DisplayServer.window_set_mode(target)


func _apply_vsync(enabled: bool) -> void:
	if DisplayServer.get_name() == "headless" or OS.has_feature("web"):
		return
	var mode := DisplayServer.VSYNC_ENABLED if enabled else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != mode:
		DisplayServer.window_set_vsync_mode(mode)


func _apply_fps_limit(limit: int) -> void:
	if DisplayServer.get_name() == "headless" or OS.has_feature("web"):
		return
	Engine.max_fps = maxi(0, limit)


func _apply_msaa() -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport()
	if vp != null:
		vp.msaa_3d = get_viewport_msaa()


func _apply_resolution_scale() -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport()
	if vp == null:
		return
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	var scale := get_resolution_scale()
	# Cap high-DPI 3D render target height so 4K/Retina screens stay smooth while 2D UI stays crisp.
	if DisplayServer.get_name() != "headless":
		var dpi_scale := DisplayServer.screen_get_scale()
		if dpi_scale > 1.25 and scale > 0.75:
			scale = minf(scale, 1.25 / dpi_scale)
	vp.scaling_3d_scale = clampf(scale, 0.5, 1.0)


## Music and SFX buses route into Master so each can be set separately.
func _ensure_buses() -> void:
	for bus_name in BUSES:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")


func _migrate_legacy_audio() -> bool:
	if not FileAccess.file_exists(LEGACY_AUDIO_PATH):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LEGACY_AUDIO_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	_values["audio/muted"] = bool(parsed.get("muted", false))
	_values["audio/sfx_volume"] = clampf(db_to_linear(float(parsed.get("volume_db", -6.0)) + 6.0) * 0.8, 0.0, 1.0)
	save_settings()
	return true

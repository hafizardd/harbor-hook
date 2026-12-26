extends Node
## Settings autoload: audio volumes per bus, effects quality, assists and
## window mode, persisted to user://settings.cfg.
##
## Read with get_value()/the typed helpers, write with set_value() (applies
## and saves). Listen to `changed` to react.

signal changed(key: String, value: Variant)

const DEFAULT_PATH := "user://settings.cfg"
## Pre-M7 HarborAudio settings file; migrated once, then left alone.
const LEGACY_AUDIO_PATH := "user://harbor_settings.json"
const BUSES: Array[String] = ["Master", "Music", "Ambience", "SFX", "UI"]
const AUTOSAVE_OPTIONS: Array[int] = [0, 5, 10, 15]

const DEFAULTS := {
	"audio/master_volume": 0.8, # linear 0..1
	"audio/music_volume": 0.7,
	"audio/ambience_volume": 0.75,
	"audio/sfx_volume": 0.8,
	"audio/ui_volume": 0.8,
	"audio/muted": false,
	"video/effects_quality": "high", # low | high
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
	_values[key] = value
	_apply(key)
	if persist:
		save_settings()
	changed.emit(key, value)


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
	# Web starts on Low effects (shadows and bloom off) so integrated GPUs hold 60 fps.
	if OS.has_feature("web"):
		out["video/effects_quality"] = "low"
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
		var migrated := _migrate_legacy_audio()
		if not migrated and OS.has_feature("web"):
			_values["video/effects_quality"] = "low"
		return migrated
	for key in DEFAULTS.keys():
		var parts := str(key).split("/", false, 1)
		var v: Variant = cfg.get_value(parts[0], parts[1], defaults[key])
		if typeof(v) == typeof(DEFAULTS[key]) or (typeof(DEFAULTS[key]) == TYPE_FLOAT and typeof(v) == TYPE_INT):
			_values[key] = v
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

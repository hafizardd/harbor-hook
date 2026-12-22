class_name HarborAmbience
extends Node
## Six-layer coastal ambience mixer on the Ambience bus (M17 #103, PLAN §14.1):
## waves, gulls, rain, wind, town_chatter, and rope_creak.
## Volumes smoothly respond to camera zoom, camera position, weather, wind,
## time of day, town restoration, and diorama vs fishing view.

const BUS := "Ambience"
const AMB_DIR := "res://assets/audio/ambience/"
const LAYERS: Array[String] = [
	"waves",
	"gulls",
	"rain",
	"wind",
	"town_chatter",
	"rope_creak",
]

var _players: Dictionary = {} # layer -> AudioStreamPlayer
var _gains: Dictionary = {}   # layer -> current linear gain (0..1)
var _targets: Dictionary = {} # layer -> target linear gain (0..1)
var _loaded: bool = false


func _ready() -> void:
	var bus_name := BUS if AudioServer.get_bus_index(BUS) >= 0 else "Master"
	for layer in LAYERS:
		var p := AudioStreamPlayer.new()
		p.name = "Amb_" + layer
		p.bus = bus_name
		p.volume_db = -80.0
		add_child(p)
		_players[layer] = p
		_gains[layer] = 0.0
		_targets[layer] = 0.0
	_load_streams()


func _exit_tree() -> void:
	for raw_p: Variant in _players.values():
		var p := raw_p as AudioStreamPlayer
		if p != null and is_instance_valid(p):
			p.stop()
			p.stream = null
	_players.clear()


func _load_streams() -> void:
	for layer in LAYERS:
		var path := "%s%s.ogg" % [AMB_DIR, layer]
		if not ResourceLoader.exists(path):
			continue
		var stream := load(path) as AudioStream
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		var p := _players[layer] as AudioStreamPlayer
		if p != null and stream != null:
			p.stream = stream
			if AudioServer.get_driver_name() != "Dummy":
				p.play()
	_loaded = true


## Computes and smoothly blends target gains for all 6 coastal ambience layers.
## state: { zoom_index, weather_id, wind_strength, is_night, in_fishing, town_open, camera_z }
func update_mix(state: Dictionary, delta: float, instant: bool = false) -> void:
	var zoom := clampi(int(state.get("zoom_index", 1)), 0, 2)
	var weather := str(state.get("weather_id", "clear"))
	var wind := clampf(float(state.get("wind_strength", 0.5)), 0.0, 4.0)
	var night := bool(state.get("is_night", false))
	var fishing := bool(state.get("in_fishing", false))
	var town_open := clampi(int(state.get("town_open", 0)), 0, 10)
	var cam_z := float(state.get("camera_z", 0.0))

	var zoom_near := 1.0 if zoom == 0 else (0.72 if zoom == 1 else 0.45)
	var zoom_far := 0.55 if zoom == 0 else (0.80 if zoom == 1 else 1.0)
	var is_storm := weather == "storm"
	var is_rain := weather == "rain" or is_storm
	var is_windy := weather == "windy" or is_storm

	# 1. Waves: stronger up close, in fishing view, and during rough weather
	var waves := (0.74 if fishing else 0.58 * zoom_near)
	if is_storm:
		waves += 0.24
	elif is_windy:
		waves += 0.14
	_targets["waves"] = clampf(waves, 0.08, 1.0)

	# 2. Gulls: lively daytime coastal gulls, quiet at night and in heavy storms
	var gulls := 0.42 * (0.85 if fishing else zoom_near)
	if night:
		gulls *= 0.06
	if is_storm:
		gulls *= 0.10
	elif is_rain:
		gulls *= 0.45
	_targets["gulls"] = clampf(gulls, 0.0, 0.85)

	# 3. Rain: silent in dry weather, gentle in rain, heavy in storm
	var rain := 0.0
	if is_storm:
		rain = 0.84 if fishing else (0.78 * (0.85 + 0.15 * zoom_near))
	elif weather == "rain":
		rain = 0.56 if fishing else (0.50 * (0.85 + 0.15 * zoom_near))
	_targets["rain"] = clampf(rain, 0.0, 1.0)

	# 4. Wind: tracks wind vector strength, stronger zoomed out or in storms
	var wind_g := clampf(0.10 + wind * 0.24, 0.10, 0.85) * (0.95 if fishing else zoom_far)
	if is_storm:
		wind_g = maxf(wind_g, 0.82)
	elif weather == "windy":
		wind_g = maxf(wind_g, 0.52)
	_targets["wind"] = clampf(wind_g, 0.05, 1.0)

	# 5. Town chatter: grows with town restoration & panning toward Lyngvik, silent fishing
	var town := 0.0
	if not fishing:
		var town_prox := clampf((-cam_z + 4.0) / 14.0, 0.42, 1.0)
		town = (0.16 + float(town_open) * 0.045) * town_prox * (0.78 + 0.22 * zoom_near)
		if night:
			town *= 0.14
		if is_storm:
			town *= 0.22
		elif is_rain:
			town *= 0.55
	_targets["town_chatter"] = clampf(town, 0.0, 0.80)

	# 6. Rope creak: strongest close to the pier/boats & rises with swell/wind
	var rope := (0.42 if fishing else 0.46 * zoom_near) * clampf(0.75 + wind * 0.22, 0.75, 1.35)
	if not fishing and cam_z < -6.0:
		rope *= 0.35 # quieter when panned inland over town
	_targets["rope_creak"] = clampf(rope, 0.0, 0.80)

	var settings := get_node_or_null("/root/Settings")
	var muted := settings != null and bool(settings.call("is_muted"))
	var k := 1.0 if instant else (1.0 - exp(-2.8 * maxf(delta, 0.001)))
	for layer in LAYERS:
		var tgt: float = 0.0 if muted else float(_targets[layer])
		var cur: float = lerpf(float(_gains[layer]), tgt, k)
		_gains[layer] = cur
		var p := _players.get(layer, null) as AudioStreamPlayer
		if p != null and is_instance_valid(p):
			# Keep ambience subtle under music (-10 dB headroom at 1.0 gain)
			p.volume_db = -80.0 if cur <= 0.004 else (linear_to_db(cur) - 10.0)


func get_layer_names() -> PackedStringArray:
	var out := PackedStringArray()
	for l in LAYERS:
		out.append(l)
	return out


func get_layer_gains() -> Dictionary:
	return _gains.duplicate()


func get_target_gains() -> Dictionary:
	return _targets.duplicate()


func has_all_streams() -> bool:
	for layer in LAYERS:
		var p := _players.get(layer, null) as AudioStreamPlayer
		if p == null or p.stream == null:
			return false
	return _loaded

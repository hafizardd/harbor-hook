class_name FishingLure
extends RefCounted
## A lure in the water and how the player works it (no nodes).
##
## Input: hold = steady retrieve, short taps = twitch, let go = pause (sink).
## Depth comes from how long the lure sinks; bands are shallow 0-2 m,
## mid 2-4 m, deep 4-6 m, and max_depth caps it (seabed, line and winch).

## The one player-facing name per retrieve style (#135).
const STYLE_NAMES := {"steady": "Steady", "twitch": "Twitch", "pause": "Pause"}
const DATA_PATH := "res://data/lures.json"
const TAP_MAX: float = 0.22 # a press shorter than this is a twitch
const TWITCH_MEMORY: float = 1.1 # a twitch keeps the style "twitch" this long
const TWITCH_DART: float = 0.75 # metres a twitch darts the lure towards the rod
const BAND_BOTTOM := {"shallow": 2.0, "mid": 4.0, "deep": 6.0}

var data: Dictionary = {}
var pos: Vector3 = Vector3.ZERO # y = -depth
var max_depth: float = 2.0
var reel_speed: float = 1.6
var style: String = "pause" # steady | twitch | pause
var held: bool = false
var speed: float = 0.0 # current horizontal speed (m/s)
## M10: 0..1 wear draws fewer bites; the bait lure also carries live/cut quality.
var wear: float = 0.0
var bait_quality: String = ""

var _press_t: float = 0.0
var _since_twitch: float = 99.0
var _dart_left: float = 0.0


static func load_all(path: String = DATA_PATH) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(path):
		push_error("FishingLure: missing %s" % path)
		return out
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return out
	for item in parsed.get("lures", []):
		if typeof(item) == TYPE_DICTIONARY and item.has("id"):
			out.append(item)
	return out


static func band_for_depth(depth: float) -> String:
	if depth < BAND_BOTTOM["shallow"]:
		return "shallow"
	if depth < BAND_BOTTOM["mid"]:
		return "mid"
	return "deep"


func _init(p_data: Dictionary = {}) -> void:
	data = p_data


func id() -> String:
	return str(data.get("id", "spoon"))


func is_bait() -> bool:
	return bool(data.get("bait", false)) or id() == "bait"


## The style most fish that like this lure bite on.
static func best_style(lure_data: Dictionary) -> String:
	return str(lure_data.get("best_retrieve", "steady"))


## "Best: Twitch", as shown on every lure card.
static func best_label(lure_data: Dictionary) -> String:
	return "Best: %s" % str(STYLE_NAMES[best_style(lure_data)])


func depth() -> float:
	return -pos.y


func band() -> String:
	return band_for_depth(depth())


func drop_at(p: Vector3) -> void:
	pos = Vector3(p.x, 0.0, p.z)
	style = "pause"
	held = false
	_press_t = 0.0
	_since_twitch = 99.0
	_dart_left = 0.0
	speed = 0.0


func press() -> void:
	held = true
	_press_t = 0.0


func release() -> void:
	if held and _press_t < TAP_MAX:
		_since_twitch = 0.0
		_dart_left = TWITCH_DART
	held = false


## Moves the lure; `toward` is the rod (only x/z are used).
func update(delta: float, toward: Vector3) -> void:
	_since_twitch += delta
	if held:
		_press_t += delta
	var flat := Vector3(toward.x - pos.x, 0.0, toward.z - pos.z)
	var dist := flat.length()
	var dir := flat / dist if dist > 0.001 else Vector3.ZERO
	var move := 0.0

	if held and _press_t >= TAP_MAX:
		style = "steady"
		move = reel_speed * delta
		pos.y = minf(0.0, pos.y + float(data.get("rise_rate", 0.35)) * delta)
	else:
		if _dart_left > 0.0:
			var step := minf(_dart_left, 4.0 * delta)
			_dart_left -= step
			move = step
			pos.y = minf(0.0, pos.y + 0.6 * step)
		style = "twitch" if _since_twitch < TWITCH_MEMORY else "pause"
		if _dart_left <= 0.0:
			pos.y = maxf(-max_depth, pos.y - float(data.get("sink_rate", 1.0)) * delta)

	move = minf(move, dist)
	pos += dir * move
	speed = move / maxf(delta, 0.0001)


## Horizontal distance to the rod (x/z).
func distance_to(p: Vector3) -> float:
	return Vector2(pos.x - p.x, pos.z - p.z).length()

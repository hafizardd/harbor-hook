class_name RowRace
extends RefCounted
## The Blossom Regatta (#307): one button, pressed in time with the oars. The
## blade swings over the water once a stroke; press while it is in the green and
## the boat jumps ahead. Every stroke counts once, early and late ones a little.

const BEAT := 1.55 # seconds for one stroke at the start
const FASTEST := 1.15 # and at the end of the race
const GREEN_AT := 0.72 # where on the stroke the blade is in the water
const GREEN_HALF := 0.10
const GOOD := 1.0
const WEAK := 0.35
const MISSED := 0.15
const STROKES := 15.0 # a race for somebody who hits them all
const COUNTDOWN := 2.4

var phase: float = 0.0 # 0 to 1 along this stroke
var green_half: float = GREEN_HALF
var boats: Array[float] = [0.0, 0.0, 0.0, 0.0] # share of the course; the player is 0
var wait: float = COUNTDOWN
var last: String = "" # "good", "early", "late" or "missed", for the last stroke
var strokes: int = 0
var time: float = 0.0

var _pace: float = 1.0
var _pressed: bool = false
var _speed: float = 0.0
var _push: float = 0.0
var _rivals: Array[float] = []
var _order: Array[int] = [] # boats that are in, first to last
var _forgive: bool = false


func _init(rivals: Array[float], assists: Dictionary = {}) -> void:
	_rivals = rivals
	if bool(assists.get("slow_fish", false)):
		_pace = 0.82
	if bool(assists.get("wide_band", false)):
		green_half = GREEN_HALF * 1.6
	_forgive = bool(assists.get("no_snap", false))


func beat() -> float:
	return lerpf(BEAT, FASTEST, boats[0]) / _pace


func in_green() -> bool:
	return absf(phase - GREEN_AT) <= green_half


func has_rowed() -> bool:
	return _pressed


## The one button.
func press() -> void:
	if wait > 0.0 or _pressed or is_done():
		return
	_pressed = true
	if in_green():
		last = "good"
		_push = GOOD
	else:
		last = "early" if phase < GREEN_AT else "late"
		_push = 0.6 if _forgive else WEAK


func step(delta: float) -> void:
	if is_done():
		return
	if wait > 0.0:
		wait = maxf(0.0, wait - delta)
		return
	time += delta
	phase += delta / beat()
	if phase >= 1.0:
		phase -= 1.0
		strokes += 1
		if not _pressed:
			last = "missed"
			_push = 0.5 if _forgive else MISSED
		_pressed = false
	# A pull shows in the boat over about a stroke, so it surges and glides.
	_speed = lerpf(_speed, _push, 1.0 - exp(-delta * 2.2))
	_advance(0, _speed * delta / beat())
	for i in _rivals.size():
		var surge := 1.0 + 0.16 * sin(time * (3.6 + 0.4 * float(i)) + float(i) * 2.0) + 0.07 * sin(time * 0.7 + float(i) * 1.9)
		_advance(i + 1, _rivals[i] * surge * minf(1.0, time * 0.8) * delta / lerpf(BEAT, FASTEST, boats[i + 1]) * _pace)


func _advance(i: int, strokes_worth: float) -> void:
	if boats[i] >= 1.0:
		return
	boats[i] = minf(1.0, boats[i] + strokes_worth / STROKES)
	if boats[i] >= 1.0:
		_order.append(i)


func is_done() -> bool:
	return boats[0] >= 1.0


## 1 to 4: where the player lies now, or came in.
func place() -> int:
	if _order.has(0):
		return _order.find(0) + 1
	var ahead := 1
	for i in _rivals.size():
		if boats[i + 1] > boats[0]:
			ahead += 1
	return ahead

class_name HeatGauge
extends RefCounted
## The heat under one pot (#111). Hold to raise it, let go to cool it, and keep
## it in the green, which drifts while the dish cooks. The score is the share
## of the time spent in the green. It moves by the same rates as the fishing
## fight, and the fishing assists count here too.

const START_HEAT: float = 0.15
## Nothing counts until the heat has had time to come up.
const WARM_UP: float = 1.6
const BAND_HALF: float = 0.125
const BURN_LEVEL: float = 1.0 # the red zone starts here
## A second in the red costs this many seconds of green.
const BURN_COST: float = 1.0

var heat: float = START_HEAT
var band_center: float = 0.5
var band_half: float = BAND_HALF
var time: float = 0.0
var seconds: float = 12.0
var holding: bool = false
var lit: bool = false

var no_burn: bool = false
var toggle: bool = false

var _center: float = 0.5
var _sway: float = 0.1
var _pace: float = 1.0
var _speed: float = 1.0
var _velocity: float = 0.0
var _green: float = 0.0


func _init(recipe: Dictionary, assists: Dictionary = {}) -> void:
	seconds = float(recipe["seconds"])
	_center = float(recipe["center"])
	_sway = float(recipe["sway"])
	_pace = float(recipe["pace"])
	if bool(assists.get("slow_fish", false)):
		_speed = 0.85
		_pace *= 0.7
	if bool(assists.get("wide_band", false)):
		band_half = minf(BAND_HALF * FishFight.WIDE_BAND_MULT, FishFight.MAX_WIDE_BAND_HALF)
	no_burn = bool(assists.get("no_snap", false))
	toggle = bool(assists.get("toggle_reel", false))
	lit = bool(assists.get("auto_strike", false))
	band_center = _center


## The one button. The first press lights the stove.
func press() -> void:
	lit = true
	holding = not holding if toggle else true


func release() -> void:
	if not toggle:
		holding = false


func step(delta: float) -> void:
	if not lit or is_done():
		return
	time += delta
	band_center = _center + _sway * sin(maxf(0.0, time - WARM_UP) * _pace)
	var speed := (FishFight.FILL_RATE if holding else -FishFight.DRAIN_RATE) * _speed
	_velocity = lerpf(_velocity, speed, clampf(FishFight.GAUGE_RESPONSE * delta, 0.0, 1.0))
	heat = clampf(heat + _velocity * delta, 0.0, FishFight.GAUGE_MAX)
	if (heat <= 0.0 and _velocity < 0.0) or (heat >= FishFight.GAUGE_MAX and _velocity > 0.0):
		_velocity = 0.0
	if time <= WARM_UP:
		return
	if in_band():
		_green += delta
	elif heat >= BURN_LEVEL and not no_burn:
		_green = maxf(0.0, _green - BURN_COST * delta)


func in_band() -> bool:
	return absf(heat - band_center) <= band_half


func is_warming() -> bool:
	return time <= WARM_UP


func is_done() -> bool:
	return time >= seconds + WARM_UP


func progress() -> float:
	return clampf((time - WARM_UP) / seconds, 0.0, 1.0)


## 0 to 1. Counts what is left as missed, so it only grows while in the green.
func score() -> float:
	return clampf(_green / seconds, 0.0, 1.0)

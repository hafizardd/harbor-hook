class_name FishAgent
extends RefCounted
## One fish in view: a small state machine (no nodes).
## Wander -> Notice -> Follow -> Nibble -> Bite, or Flee when spooked.
## A nibble can hold a few fake taps before the real bite, and a following fish
## shows what it thinks of the lure (`mood`).
## The pond moves Hooked fish itself and removes Gone ones.

enum State { WANDER, NOTICE, FOLLOW, NIBBLE, BITE, FLEE, HOOKED, GONE }

const DEPTH_RANGE := {
	"shallow": Vector2(0.4, 1.8),
	"mid": Vector2(2.3, 3.7),
	"deep": Vector2(4.3, 5.7),
}
const INTEREST_DECAY: float = 0.07
const FLEE_TIME: float = 2.2
const FLEE_COOLDOWN: float = 5.0
const FAKE_TIME: float = 0.42 # each fake tap delays the bite this long
const MOOD_LIKES: float = 0.45 # interest rate from which it likes the lure
const MOOD_BORED: float = 0.2

var species: Dictionary
var pos: Vector3 = Vector3.ZERO # y = -depth
var heading: Vector3 = Vector3.FORWARD
var state: State = State.WANDER
var interest: float = 0.0
var weight_kg: float = 1.0
## Size and colour variant of this individual (M9).
var length_cm: float = 0.0
var morph: String = "normal"
var school: Dictionary = {} # shared {center: Vector3, target: Vector3, members: int}
var offset: Vector3 = Vector3.ZERO
var home_depth: float = 1.0
var cooldown: float = 0.0
var state_time: float = 0.0
var nibble_time: float = 0.6
var bite_window: float = 0.7
## Instinct perks: fish notice the lure from farther away.
var notice_radius_mult: float = 1.0
## Weather and time of day: how hungry this species is right now.
var activity: float = 1.0
## What it thinks of the lure as it is being worked: 1 likes it, 0 unsure, -1 bored.
var mood: int = 0
var fakes_left: int = 0
var _next_fake: float = 0.0
var _flee_dir: Vector3 = Vector3.FORWARD


func _init(p_species: Dictionary = {}, p_weight: float = 1.0) -> void:
	species = p_species
	weight_kg = p_weight
	length_cm = float(species.get("base_length_cm", 0.0))


func id() -> String:
	return str(species.get("id", ""))


func band() -> String:
	return str(species.get("depth_band", "shallow"))


func difficulty() -> float:
	return float(species.get("difficulty", 0.4))


func is_interested() -> bool:
	return state in [State.NOTICE, State.FOLLOW, State.NIBBLE, State.BITE]


## 0 = none, 1 = "?" (noticed/following), 2 = "..." (nibbling), 3 = "!" (biting)
func interest_icon() -> int:
	if not is_interested():
		return 0
	if state == State.BITE:
		return 3
	if state == State.NIBBLE:
		return 2
	return 1


func set_state(s: State) -> void:
	state = s
	state_time = 0.0


## How fast this lure, worked this way at this depth, fills the fish's interest (per second).
## `wear` is 0..1 (M10); `bait_quality` is "live" or "cut" for the bait lure.
func interest_rate(lure_id: String, lure_style: String, lure_band: String, wear: float = 0.0, bait_quality: String = "") -> float:
	var rate := 0.10
	if lure_style == str(species.get("preferred_retrieve", "steady")):
		rate += 0.30
	var likes: Array = species.get("lure_likes", [])
	# M9 data used bait_rig; the live/cut bait lure replaces it.
	var likes_bait := likes.has("bait_rig") and lure_id == "bait"
	if likes.has(lure_id) or likes_bait:
		rate += 0.30
	elif lure_id == "bait":
		rate += 0.18
	# Live/cut quality helps even when the species already likes bait.
	if lure_id == "bait":
		if bait_quality == "live":
			rate += 0.16
		elif bait_quality == "cut":
			rate += 0.08
	if lure_band != band():
		# Bait is the least selective choice: it still draws fish off its band.
		rate *= 0.55 if lure_id == "bait" else 0.2
	rate *= 1.0 - 0.30 * clampf(wear, 0.0, 1.0)
	return rate


## lure: {active: bool, pos: Vector3, id: String, style: String, band: String}
## can_bite: false while another fish holds the lure.
## `appeal` (cast quality, hot spot) and `reach` (hot spot) are optional multipliers.
## Returns "" or an event: "nibble", "fake", "bite", "spit".
func update(delta: float, lure: Dictionary, can_bite: bool, rng: RandomNumberGenerator) -> String:
	state_time += delta
	cooldown = maxf(0.0, cooldown - delta)
	var event := ""
	var lure_active := bool(lure.get("active", false))
	var lure_pos: Vector3 = lure.get("pos", Vector3.ZERO)
	var d := _lure_distance(lure_pos) if lure_active else 999.0
	var radius := float(species.get("notice_radius", 3.0)) * notice_radius_mult * float(lure.get("reach", 1.0))
	var swim := float(species.get("swim_speed", 0.8))

	match state:
		State.WANDER:
			_swim_toward(_school_point(), swim * 0.55, delta)
			if lure_active and cooldown <= 0.0 and d < radius:
				set_state(State.NOTICE)
		State.NOTICE, State.FOLLOW:
			if not lure_active:
				interest = 0.0
				set_state(State.WANDER)
			else:
				if state == State.NOTICE and state_time > 0.4:
					set_state(State.FOLLOW)
				var rate := interest_rate(
					str(lure.get("id", "")),
					str(lure.get("style", "")),
					str(lure.get("band", "")),
					float(lure.get("wear", 0.0)),
					str(lure.get("bait_quality", "")))
				mood = 1 if rate >= MOOD_LIKES else (-1 if rate < MOOD_BORED else 0)
				# A keen fish closes in with short darts; a bored one hangs back.
				var gap := lerpf(1.3 if mood >= 0 else 2.0, 0.35, interest)
				var dart := 1.0 + (0.9 * maxf(0.0, sin(state_time * 5.0)) if mood > 0 else 0.0)
				_swim_toward(lure_pos - heading * gap, swim * (1.0 + interest) * dart, delta)
				rate *= activity * float(lure.get("appeal", 1.0))
				rate *= clampf(1.15 - d / maxf(radius * 1.6, 0.1), 0.15, 1.0)
				interest = clampf(interest + (rate - INTEREST_DECAY) * delta, 0.0, 1.0)
				if d > radius * 1.7 or (interest <= 0.0 and state_time > 3.0):
					interest = 0.0
					cooldown = 2.0
					set_state(State.WANDER)
				elif interest >= 1.0 and can_bite and d < 0.9:
					nibble_time = rng.randf_range(0.35, lerpf(1.1, 0.5, difficulty()))
					fakes_left = rng.randi_range(0, max_fakes())
					nibble_time += float(fakes_left) * FAKE_TIME
					_next_fake = FAKE_TIME
					set_state(State.NIBBLE)
					event = "nibble"
		State.NIBBLE:
			_swim_toward(lure_pos, swim, delta)
			if not lure_active:
				_give_up(4.0)
			elif state_time >= nibble_time:
				bite_window = lerpf(0.95, 0.45, difficulty())
				set_state(State.BITE)
				event = "bite"
			elif fakes_left > 0 and state_time >= _next_fake:
				fakes_left -= 1
				_next_fake += FAKE_TIME
				event = "fake"
		State.BITE:
			_swim_toward(lure_pos, swim, delta)
			if state_time >= bite_window:
				_give_up(FLEE_COOLDOWN)
				flee_from(lure_pos)
				event = "spit"
		State.FLEE:
			pos += _flee_dir * swim * 3.2 * delta
			if state_time >= FLEE_TIME:
				cooldown = FLEE_COOLDOWN
				set_state(State.WANDER)
		State.HOOKED, State.GONE:
			pass
	return event


## Easy fish tap once at most; wary ones test the lure up to three times.
func max_fakes() -> int:
	if difficulty() < 0.4:
		return 1
	return 2 if difficulty() < 0.6 else 3


## Too-early strike or lost lure: back off without fleeing hard.
func _give_up(cool: float) -> void:
	interest = 0.0
	cooldown = cool
	set_state(State.WANDER)


func flee_from(p: Vector3) -> void:
	var away := Vector3(pos.x - p.x, 0.0, pos.z - p.z)
	if away.length_squared() < 0.0001:
		away = Vector3(randf_range(-1.0, 1.0), 0.0, 1.0)
	_flee_dir = away.normalized()
	interest = 0.0
	set_state(State.FLEE)


## Depth counts more than distance across the water: fish look up and down less.
func _lure_distance(lure_pos: Vector3) -> float:
	var flat := Vector2(lure_pos.x - pos.x, lure_pos.z - pos.z).length()
	return sqrt(flat * flat + pow((lure_pos.y - pos.y) * 1.4, 2.0))


func _school_point() -> Vector3:
	var c: Vector3 = school.get("center", pos)
	return Vector3(c.x + offset.x, -home_depth, c.z + offset.z)


func _swim_toward(target: Vector3, speed: float, delta: float) -> void:
	var to := target - pos
	var dist := to.length()
	if dist < 0.05:
		return
	var dir := to / dist
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() > 0.0001:
		heading = heading.lerp(flat.normalized(), clampf(4.0 * delta, 0.0, 1.0)).normalized()
	pos += dir * minf(speed * delta, dist)
	pos.y = clampf(pos.y, -6.0, -0.2)

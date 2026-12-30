class_name FishFight
extends RefCounted
## The one-button fight (PLAN §7.3), no nodes.
##
## The gauge (`tension`) starts at zero. Holding the reel fills it, letting go
## drains it, and the player keeps it in the green band:
##   in the green  - the fish loses HP and comes closer
##   below it      - the fish swims away; past the line's capacity it is gone
##   in the red    - the line snaps after snap_time()
## Lost HP never comes back. A fish with less HP comes in faster, pulls less and
## leaves a wider green band. It is caught when it is within `land_distance`,
## whatever HP it has left.
##
## Species moves: each fish has its own (species.json "moves"). A move is
## announced first (`tell`), then runs (`move`):
##   jump - the green drops: let go      run   - it pulls the gauge up: ease off
##   dive - the green rises: hold        shake - the gauge rattles: tap to stay in
## Staying with it costs the fish HP and builds the clean streak. Losing it makes
## the fish bolt away with some line. The view and the HUD read `events`.

enum Dir { AWAY, LEFT, RIGHT, DOWN, TOWARD }

## Gauge speed per second while the reel is held and while it is not.
const FILL_RATE: float = 0.62
const DRAIN_RATE: float = 0.72
## How quickly the gauge changes direction (per second): a little weight, no lag.
const GAUGE_RESPONSE: float = 10.0
const GAUGE_MAX: float = 1.2
const SNAP_LEVEL: float = 1.0 # the red zone starts here
## HP a fish loses per second in the green, before gear and perks.
const BASE_DAMAGE: float = 10.0
## A move the player stays with takes this share of its HP.
const MOVE_DAMAGE: float = 0.05
## Reeled in by default from this close (metres). The net, the winch and
## deckhands reach farther.
const LAND_DISTANCE: float = 0.5
## Line speed in the green for a beaten fish, as a multiple of the reel speed.
## A fresh fish comes in at its rarity's `tow`.
const TIRED_TOW: float = 1.6
## The fish leaves the player this long to get the gauge going.
const START_GRACE: float = 1.2
const JUMP_TIME: float = 1.1
const INK_TIME: float = 1.5
const BASE_BAND_HALF: float = 0.130
const MIN_BAND_HALF: float = 0.050
const WIDE_BAND_MULT: float = 1.85
const MAX_WIDE_BAND_HALF: float = 0.24
## The green of a fish with no HP left, against a fresh one.
const TIRED_BAND_MULT: float = 1.35
const RARITY_BAND_SCALE := {
	"common": 1.00,
	"uncommon": 0.86,
	"rare": 0.72,
	"epic": 0.58,
	"legendary": 0.46,
}
## Where the green sits for each way the fish swims; it glides between them.
const BAND_CENTER := {
	Dir.AWAY: 0.60,
	Dir.LEFT: 0.54,
	Dir.RIGHT: 0.54,
	Dir.DOWN: 0.66,
	Dir.TOWARD: 0.48,
}
const BAND_CENTER_JUMP: float = 0.26
const BAND_CENTER_DIVE: float = 0.80
const BAND_GLIDE: float = 0.30
const BAND_GLIDE_MOVE: float = 0.75
const MOVES: Array[String] = ["jump", "run", "dive", "shake"]
const DEFAULT_MOVES := {
	"steady": ["run"], "darting": ["run"], "heavy": ["dive", "shake"],
	"diver": ["dive"], "jumper": ["jump", "run"], "inker": ["dive"],
}
const MOVE_TIME := {"jump": 1.1, "run": 1.8, "dive": 1.8, "shake": 1.6}
## The first part of a move doesn't count, so a late reaction still passes.
const MOVE_GRACE: float = 0.25
const MOVE_PASS: float = 0.55
## How hard a run pushes the gauge up and a head shake throws it about (per second).
const RUN_PUSH: float = 0.42
const SHAKE_PUSH: float = 0.40
const TUG_PUSH: float = 0.10 # the small pulls of any fish
## wait: seconds between moves. tell: warning time. snap: seconds in the red
## before the line goes. speed: how fast the gauge moves. power: how much the fish shoves it.
## hp: health. tow: how fast a fresh fish comes in. swim: metres per second it takes back.
## Common fish forgive, big ones don't.
const RARITY_RULES := {
	"common": {"wait": Vector2(6.0, 9.0), "tell": 1.1, "snap": 0.60, "speed": 1.0, "power": 0.8, "hp": 1.7, "tow": 0.45, "swim": 1.6},
	"uncommon": {"wait": Vector2(4.5, 7.0), "tell": 1.0, "snap": 0.50, "speed": 1.5, "power": 1.2, "hp": 2.3, "tow": 0.34, "swim": 3.2},
	"rare": {"wait": Vector2(3.6, 5.6), "tell": 0.9, "snap": 0.42, "speed": 1.85, "power": 1.9, "hp": 3.0, "tow": 0.24, "swim": 5.0},
	"epic": {"wait": Vector2(3.2, 5.0), "tell": 0.8, "snap": 0.38, "speed": 2.0, "power": 2.3, "hp": 3.6, "tow": 0.18, "swim": 6.0},
	"legendary": {"wait": Vector2(2.8, 4.6), "tell": 0.75, "snap": 0.35, "speed": 2.1, "power": 2.5, "hp": 4.4, "tow": 0.14, "swim": 6.0},
}
## Line a fish takes when the player loses one of its moves.
const BOLT_SWIM: float = 1.2 # seconds at its swim speed
## A rare or very heavy fish makes one last stand when it is nearly beaten: moves
## come twice as fast. It gets no HP back.
const LAST_STAND_AT: float = 0.3
const LAST_STAND_WEIGHT: float = 8.0
## Too tired for more moves below this HP.
const MOVES_STOP_AT: float = 0.08
## Clean streak: time in the band adds levels, twice as fast in the top part of
## it, close to the limit. Every level shortens the time before a snap.
const STREAK_MAX: int = 5
const STREAK_TIME: float = 5.0
const STREAK_EDGE: float = 0.65
const STREAK_OUT_TIME: float = 1.5

# Setup
var species: Dictionary
var pattern: String = "steady"
var rarity: String = "common"
var difficulty: float = 0.4
var weight_kg: float = 1.0
var max_hp: float = 50.0
var band_half: float = BASE_BAND_HALF
## Line tier: more time in the red and calmer gauge kicks.
var line_strength: float = 1.0
var reel_speed: float = 1.6
var capacity: float = 40.0
## Reel tier: how hard the reel wears the fish down.
var reel_power: float = 1.0
## Rod tier: wider green band. Strength perks: heavy fish lose HP faster.
var band_bonus: float = 0.0
var heavy_drain: float = 1.0
## Difficulty level (#308): the share of the green band that is left.
var band_mult: float = 1.0
var land_distance: float = LAND_DISTANCE
var safe_band: Vector2 = Vector2(0.47, 0.73)
var wide_band: bool = false
var no_snap: bool = false
var slow_fish: bool = false

# Input (set every frame by the controller)
var reeling: bool = false

# State
var stamina: float = 1.0 # share of max_hp left
var direction: Dir = Dir.AWAY
var tension: float = 0.0
var line_out: float = 10.0 # the fish's distance
var taking_line: bool = false # it is swimming away right now
var jumping: bool = false
var inked: float = 0.0 # seconds of ink left on screen
var outcome: String = "" # "" | "ready" | "snap" | "escaped"
var outcome_reason: String = ""

# Handling score inputs
var time: float = 0.0
var band_time: float = 0.0
var spikes: int = 0

# Species moves
var moves: Array[String] = []
var tell: String = "" # move being announced
var tell_t: float = 0.0
var move: String = "" # move under way
var move_t: float = 0.0
var move_side: int = 1 # -1 = the run goes left
var move_result: String = "" # "" | "good" | "bad", for a moment after a move
var moves_answered: int = 0
var moves_missed: int = 0
var last_stand: bool = false
# Clean streak
var streak: int = 0
var best_streak: int = 0
## Things that just happened, for the view, sound and HUD: {kind, ...}.
var events: Array[Dictionary] = []

var _move_wait: float = 3.2
var _move_len: float = 1.0
var _move_good_t: float = 0.0
var _move_count_t: float = 0.0
var _result_t: float = 0.0
var _stand_used: bool = false
var _streak_t: float = 0.0
var _out_t: float = 0.0
var _dir_t: float = 0.0
var _jump_t: float = 0.0
var _over_t: float = 0.0
var _lead_t: float = 0.0 # time before the gauge first reached the green
var _reached_band: bool = false
var _spiking: bool = false
var _side: int = 1
var _band_center: float = 0.6
var _gauge_v: float = 0.0
## M15 #86: multi-phase legendary fight state ("run" | "sulk" | "final_dash").
var is_legendary: bool = false
var phase: String = ""
var pending_phase_banner: String = ""
var phase_labels: Dictionary = {
	"run": "It runs hard!",
	"sulk": "It digs in deep!",
	"final_dash": "Final dash! Hold steady!",
}


func setup(p_species: Dictionary, p_weight: float, line_out_m: float, gear: Dictionary = {}, assists: Dictionary = {}) -> void:
	species = p_species
	pattern = str(species.get("fight_pattern", "steady"))
	rarity = SpeciesDB.rarity_of(species)
	is_legendary = bool(p_species.get("legendary", false))
	difficulty = float(species.get("difficulty", 0.4))
	weight_kg = p_weight
	line_strength = maxf(0.1, float(gear.get("line_strength", 1.0)))
	reel_speed = float(gear.get("reel_speed", 1.6))
	capacity = float(gear.get("capacity", 40.0))
	reel_power = maxf(1.0, float(gear.get("drag", 1.0)))
	band_bonus = float(gear.get("band_bonus", 0.0))
	heavy_drain = float(gear.get("heavy_drain", 1.0))
	band_mult = float(gear.get("band_mult", 1.0))
	land_distance = float(gear.get("land_distance", LAND_DISTANCE))
	line_out = maxf(line_out_m, land_distance + 3.0)
	max_hp = roundf((30.0 + 45.0 * difficulty) * float(_rules()["hp"]) * float(gear.get("fish_hp", 1.0)))
	no_snap = bool(assists.get("no_snap", false))
	slow_fish = bool(assists.get("slow_fish", false))
	wide_band = bool(assists.get("wide_band", false))
	stamina = 1.0
	tension = 0.0
	direction = Dir.AWAY
	_band_center = BAND_CENTER[Dir.AWAY]
	_update_band(0.0)
	_dir_t = 1.2
	outcome = ""
	moves.clear()
	var raw_moves: Variant = p_species.get("moves", DEFAULT_MOVES.get(pattern, ["run"]))
	if typeof(raw_moves) == TYPE_ARRAY:
		for m: Variant in raw_moves:
			if MOVES.has(str(m)):
				moves.append(str(m))
	phase = "run" if is_legendary else ""
	pending_phase_banner = ""
	var raw_phases: Variant = gear.get("legend_phases", [])
	if typeof(raw_phases) == TYPE_ARRAY and not (raw_phases as Array).is_empty():
		for item: Variant in (raw_phases as Array):
			if typeof(item) == TYPE_DICTIONARY:
				var pd: Dictionary = item as Dictionary
				var pid := str(pd.get("id", ""))
				var banner := str(pd.get("banner", ""))
				if pid != "" and banner != "":
					phase_labels[pid] = banner
	if is_legendary:
		pending_phase_banner = str(phase_labels.get("run", "A legend strikes!"))


func _rules() -> Dictionary:
	var key := "legendary" if is_legendary else rarity
	return RARITY_RULES.get(key, RARITY_RULES["common"])


func hp() -> float:
	return stamina * max_hp


## Seconds in the red before the line goes. A clean streak eats into it.
func snap_time() -> float:
	return maxf(0.25, float(_rules()["snap"]) * line_strength - 0.04 * float(streak))


## 0..1: how close the line is to snapping.
func snap_risk() -> float:
	return clampf(_over_t / snap_time(), 0.0, 1.0)


## How long a move is announced before it starts.
func tell_time() -> float:
	return float(_rules()["tell"]) * (1.3 if slow_fish else 1.0)


## True while the player is with this move: in the green, or steering back to it.
func answers(p_move: String) -> bool:
	if in_band():
		return true
	if p_move in ["jump", "dive"]:
		return reeling if tension < safe_band.x else not reeling
	return false


## The announced or running move, "" when the fish is just pulling.
func current_move() -> String:
	return tell if tell != "" else move


func in_band() -> bool:
	return tension >= safe_band.x and tension <= safe_band.y


func in_edge() -> bool:
	return in_band() and tension >= lerpf(safe_band.x, safe_band.y, STREAK_EDGE)


func take_events() -> Array[Dictionary]:
	var out := events.duplicate()
	events.clear()
	return out


func is_side_run() -> bool:
	return direction == Dir.LEFT or direction == Dir.RIGHT


static func band_half_for(p_rarity: String, p_weight_kg: float, p_wide_band: bool = false, p_bonus: float = 0.0) -> float:
	var r_scale: float = float(RARITY_BAND_SCALE.get(p_rarity.to_lower(), 1.0))
	var w_scale: float = clampf(1.0 - 0.10 * sqrt(maxf(p_weight_kg, 0.1)), 0.52, 1.0)
	var half: float = maxf(MIN_BAND_HALF, BASE_BAND_HALF * r_scale * w_scale)
	half *= 1.0 + maxf(p_bonus, 0.0)
	if p_wide_band:
		half = minf(MAX_WIDE_BAND_HALF, half * WIDE_BAND_MULT)
	return half


# --- One step ---------------------------------------------------------------

func step(delta: float, rng: RandomNumberGenerator) -> void:
	if outcome != "":
		return
	time += delta
	inked = maxf(0.0, inked - delta)
	_step_moves(delta, rng)
	_step_behavior(delta, rng)
	_step_legend_phase(rng)
	_step_last_stand()
	_update_band(delta)
	_step_gauge(delta)
	_step_hp(delta)
	_step_distance(delta)
	_step_handling(delta)
	_step_streak(delta)
	_check_outcomes(delta)


## Hold fills, letting go drains, and the fish pushes the gauge about.
func _step_gauge(delta: float) -> void:
	var speed := (FILL_RATE if reeling else -DRAIN_RATE) * gauge_speed()
	if slow_fish:
		speed *= 0.85
	_gauge_v = lerpf(_gauge_v, speed + _fish_push(), clampf(GAUGE_RESPONSE * delta, 0.0, 1.0))
	tension = clampf(tension + _gauge_v * delta, 0.0, GAUGE_MAX)
	if (tension <= 0.0 and _gauge_v < 0.0) or (tension >= GAUGE_MAX and _gauge_v > 0.0):
		_gauge_v = 0.0


## A lively fish makes the gauge quick; a strong line calms it, and so does wearing
## the fish out.
func gauge_speed() -> float:
	return maxf(0.9, float(_rules()["speed"]) * lerpf(0.75, 1.0, stamina) / pow(line_strength, 0.9))


func _fish_push() -> float:
	if time < START_GRACE:
		return 0.0
	var power := float(_rules()["power"]) * (0.45 + 0.55 * stamina) / line_strength
	if slow_fish:
		power *= 0.7
	if last_stand:
		power *= 1.15
	match move:
		"run":
			return RUN_PUSH * power
		"shake":
			return SHAKE_PUSH * power * sin(time * 9.0)
	return TUG_PUSH * power * sin(time * 2.6 + difficulty * 3.0)


## The green glides to where the fish's swimming or its move puts it, and grows
## as the fish tires.
func _update_band(delta: float) -> void:
	band_half = band_half_for(rarity, weight_kg, wide_band, band_bonus) * band_mult * lerpf(TIRED_BAND_MULT, 1.0, stamina)
	var target := float(BAND_CENTER.get(direction, 0.6))
	var glide := BAND_GLIDE
	match current_move():
		"jump":
			target = BAND_CENTER_JUMP
			glide = BAND_GLIDE_MOVE
		"dive":
			target = BAND_CENTER_DIVE
			glide = BAND_GLIDE_MOVE
	# All of the green stays short of the red, and off the empty end.
	target = clampf(target, band_half + 0.06, SNAP_LEVEL - 0.05 - band_half)
	_band_center = target if delta <= 0.0 else move_toward(_band_center, target, glide * delta)
	safe_band = Vector2(maxf(0.05, _band_center - band_half), minf(SNAP_LEVEL - 0.04, _band_center + band_half))


## HP only ever goes down, and only in the green.
func _step_hp(delta: float) -> void:
	if not in_band():
		return
	var damage := BASE_DAMAGE * reel_power * lerpf(1.0, heavy_drain, clampf(weight_kg / 5.0, 0.0, 1.0))
	stamina = maxf(0.0, stamina - damage * delta / max_hp)


func _step_distance(delta: float) -> void:
	var before := line_out
	if in_band():
		line_out -= reel_speed * lerpf(TIRED_TOW, float(_rules()["tow"]), stamina) * delta
	elif tension < safe_band.x and time > START_GRACE:
		# The emptier the gauge, the faster it goes.
		var slack := clampf((safe_band.x - tension) / maxf(safe_band.x, 0.05), 0.0, 1.0)
		line_out += _swim_speed() * lerpf(0.35, 1.0, slack) * delta
	if move == "run":
		line_out += _swim_speed() * 0.45 * delta
	line_out = maxf(line_out, 0.0)
	taking_line = line_out > before


func _swim_speed() -> float:
	return float(_rules()["swim"]) * lerpf(0.3, 1.0, stamina) * (0.75 if slow_fish else 1.0)


func _step_handling(delta: float) -> void:
	if in_band():
		_reached_band = true
		band_time += delta
	elif not _reached_band:
		_lead_t += delta
	var high := tension > SNAP_LEVEL
	if high and not _spiking:
		spikes += 1
		_break_streak()
	_spiking = high


func _check_outcomes(delta: float) -> void:
	if line_out <= land_distance:
		outcome = "ready"
		return
	if tension > SNAP_LEVEL:
		_over_t += delta
		if _over_t >= snap_time():
			if not no_snap:
				_end("snap", "The line snapped! Let go before the red.")
				return
			tension = 0.9
			_gauge_v = 0.0
			line_out += 1.0
			_over_t = 0.0
	else:
		_over_t = 0.0
	if line_out >= capacity:
		_end("escaped", "It got away! Keep the gauge in the green.")


func _end(kind: String, reason: String) -> void:
	outcome = kind
	outcome_reason = reason


# --- Moves ------------------------------------------------------------------

func _begin_tell(p_move: String, rng: RandomNumberGenerator) -> void:
	tell = p_move
	tell_t = tell_time()
	move_side = -1 if rng.randf() < 0.5 else 1
	move_result = ""
	events.append({"kind": "tell", "move": p_move})


func _begin_move() -> void:
	move = tell
	tell = ""
	_move_len = float(MOVE_TIME[move])
	move_t = _move_len
	_move_good_t = 0.0
	_move_count_t = 0.0
	match move:
		"jump":
			jumping = true
			_jump_t = JUMP_TIME
			direction = Dir.AWAY
		"run":
			direction = Dir.LEFT if move_side < 0 else Dir.RIGHT
		"dive":
			direction = Dir.DOWN
		"shake":
			direction = Dir.AWAY
	_dir_t = _move_len
	events.append({"kind": "move", "move": move})


func _end_move(rng: RandomNumberGenerator) -> void:
	var good := _move_count_t <= 0.0 or _move_good_t / _move_count_t >= MOVE_PASS
	var done := move
	move = ""
	move_result = "good" if good else "bad"
	_result_t = 0.9
	_schedule_move(rng)
	if good:
		moves_answered += 1
		stamina = maxf(0.0, stamina - MOVE_DAMAGE)
		events.append({"kind": "answered", "move": done})
		_add_streak()
		return
	moves_missed += 1
	line_out += float(_rules()["swim"]) * BOLT_SWIM * (0.75 if slow_fish else 1.0)
	events.append({"kind": "missed", "move": done})
	_break_streak()


func _schedule_move(rng: RandomNumberGenerator) -> void:
	var wait: Vector2 = _rules()["wait"]
	_move_wait = rng.randf_range(wait.x, wait.y) * (0.5 if last_stand else 1.0) * (1.3 if slow_fish else 1.0)


func _step_moves(delta: float, rng: RandomNumberGenerator) -> void:
	_result_t -= delta
	if _result_t <= 0.0:
		move_result = ""
	if tell != "":
		tell_t -= delta
		if tell_t <= 0.0:
			_begin_move()
	elif move != "":
		move_t -= delta
		if _move_len - move_t > MOVE_GRACE:
			_move_count_t += delta
			if answers(move):
				_move_good_t += delta
		if move_t <= 0.0:
			_end_move(rng)
	elif not moves.is_empty() and stamina > MOVES_STOP_AT:
		_move_wait -= delta
		if _move_wait <= 0.0:
			_begin_tell(moves[rng.randi() % moves.size()], rng)


func _step_last_stand() -> void:
	if _stand_used or is_legendary or stamina > LAST_STAND_AT:
		return
	if not (rarity in ["rare", "epic"] or weight_kg >= LAST_STAND_WEIGHT):
		return
	_stand_used = true
	last_stand = true
	_move_wait = minf(_move_wait, 0.8)
	events.append({"kind": "last_stand"})


func _step_legend_phase(rng: RandomNumberGenerator) -> void:
	if not is_legendary:
		return
	var next_phase := "final_dash" if stamina <= 0.28 else ("sulk" if stamina <= 0.62 else "run")
	if next_phase == phase:
		return
	phase = next_phase
	pending_phase_banner = str(phase_labels.get(phase, ""))
	match phase:
		"sulk":
			direction = Dir.DOWN
			_dir_t = 3.2
		"final_dash":
			last_stand = true
			direction = Dir.AWAY
			_dir_t = 2.0
			events.append({"kind": "last_stand"})
			if moves.has("jump") and tell == "" and move == "":
				_begin_tell("jump", rng)


func consume_phase_banner() -> String:
	var txt := pending_phase_banner
	pending_phase_banner = ""
	return txt


## Which way the fish swims: it moves the green a little and shows in the view.
func _step_behavior(delta: float, rng: RandomNumberGenerator) -> void:
	if jumping:
		_jump_t -= delta
		if _jump_t <= 0.0:
			jumping = false
	if tell != "" or move != "":
		return
	_dir_t -= delta
	if _dir_t > 0.0:
		return
	var slow := 1.3 if slow_fish else 1.0
	match pattern:
		"darting", "inker":
			_side = -_side
			direction = Dir.LEFT if _side < 0 else Dir.RIGHT
			if rng.randf() < 0.2:
				direction = Dir.AWAY
			_dir_t = rng.randf_range(0.8, 1.4) * slow
			if pattern == "inker" and rng.randf() < 0.3:
				inked = INK_TIME
		"heavy", "diver":
			if direction != Dir.DOWN and rng.randf() < 0.55:
				direction = Dir.DOWN
				_dir_t = rng.randf_range(2.0, 3.5) * slow
			else:
				direction = [Dir.AWAY, Dir.LEFT, Dir.RIGHT, Dir.TOWARD][rng.randi() % 4]
				_dir_t = rng.randf_range(1.5, 2.5) * slow
		_:
			direction = [Dir.AWAY, Dir.LEFT, Dir.RIGHT, Dir.TOWARD, Dir.AWAY][rng.randi() % 5]
			_dir_t = rng.randf_range(2.2, 3.6) * slow


# --- Clean streak and score -------------------------------------------------

func _step_streak(delta: float) -> void:
	if in_band():
		_out_t = 0.0
		_streak_t += delta * (2.0 if in_edge() else 1.0)
		if _streak_t >= STREAK_TIME:
			_add_streak()
	elif move == "":
		_out_t += delta
		if _out_t >= STREAK_OUT_TIME:
			_out_t = 0.0
			_break_streak()


func _add_streak() -> void:
	_streak_t = 0.0
	if streak >= STREAK_MAX:
		return
	streak += 1
	best_streak = maxi(best_streak, streak)
	events.append({"kind": "streak", "level": streak})


## A mistake halves the streak instead of wiping it.
func _break_streak() -> void:
	_streak_t = 0.0
	if streak <= 0:
		return
	streak = floori(float(streak) / 2.0)
	events.append({"kind": "streak_lost", "level": streak})


## 0..1: share of time in the green, minus trips into the red. Filling the gauge
## for the first time doesn't count.
func handling() -> float:
	if time <= 0.0:
		return 0.0
	var ratio := band_time / maxf(time - _lead_t, 0.1)
	return clampf(ratio * 1.05 - float(spikes) * 0.08, 0.0, 1.0)

class_name FishFight
extends RefCounted
## The tension fight (PLAN §7.3), no nodes.
##
## Tension (1.0 = the line's limit) = fish pull held by the drag + reel input.
## Above 1.0 for snap_time() the line snaps; below 0.05 for 1.5 s the fish throws
## the hook. Rod angle against the fish's run drains it faster and lowers
## tension; the wrong side raises it. The fight is ready to land when the
## fish is tired and close.
##
## Species moves: each fish has its own (species.json "moves"). A move is
## announced first (`tell`), then runs (`move`), and has one right answer:
##   jump  - let go of the reel       run   - lean the rod against it
##   dive  - hold the reel            shake - keep the rod still
## Right answers tire the fish and build the clean streak; wrong ones cost line,
## give it its breath back and set off a surge, or work the hook loose.
##
## Drag is a trade (#168). High steps tire the fish and keep the line short, but
## put its surges straight on the line and tear a small fish's soft mouth. Low
## steps never snap, but the fish strips line and rests. The view and the HUD read `events`.

enum Dir { AWAY, LEFT, RIGHT, DOWN, TOWARD }

## Drag holds this much pull before the reel gives line (steps 1..5).
const DRAG_HOLD: Array[float] = [0.28, 0.43, 0.58, 0.76, 0.96]
## How fast the drag tires the fish at each step (a slipping spool does little).
const DRAG_DRAIN: Array[float] = [0.72, 0.90, 1.05, 1.16, 1.25]
## Share of the pull above the drag that still reaches the line while it slips.
const SLIP_PULL: float = 0.3
## A light fish's mouth tears above this much held pull; a heavy one's does not.
const MOUTH_HOLD := Vector2(0.60, 1.30)
const MOUTH_WEIGHT: float = 4.0
const TEAR_RATE: float = 2.2
const REEL_TENSION: float = 0.28
const SLACK_LEVEL: float = 0.05
const SLACK_TIME: float = 1.5
const LAND_DISTANCE: float = 2.5
const RUN_SPEED: float = 6.0 # metres of line per second per unit of slipping pull
const JUMP_TIME: float = 1.1
const INK_TIME: float = 1.6
## Half-width of the safe band scales down with rarity and weight.
const BAND_HALF: float = 0.105
const BASE_BAND_HALF: float = 0.130
const MIN_BAND_HALF: float = 0.050
const WIDE_BAND_MULT: float = 1.85
const MAX_WIDE_BAND_HALF: float = 0.24
const RARITY_BAND_SCALE := {
	"common": 1.00,
	"uncommon": 0.86,
	"rare": 0.72,
	"epic": 0.58,
	"legendary": 0.46,
}
## Band centre for each kind of run; the band glides between them.
const BAND_CENTER := {
	Dir.AWAY: 0.6,
	Dir.LEFT: 0.48,
	Dir.RIGHT: 0.48,
	Dir.DOWN: 0.4,
	Dir.TOWARD: 0.68,
}
const BAND_CENTER_JUMP: float = 0.3
const MOVES: Array[String] = ["jump", "run", "dive", "shake"]
const DEFAULT_MOVES := {
	"steady": ["run"], "darting": ["run"], "heavy": ["dive", "shake"],
	"diver": ["dive"], "jumper": ["jump", "run"], "inker": ["dive"],
}
const MOVE_TIME := {"jump": 1.1, "run": 1.8, "dive": 1.8, "shake": 1.4}
## The first part of a move doesn't count, so a late reaction still passes.
const MOVE_GRACE: float = 0.25
const MOVE_PASS: float = 0.55
## Seconds between moves, seconds over the limit before a snap, and how far one
## missed head shake works the hook loose. `power` scales the pull and `grit` how
## long the fish lasts; `grind` is the extra strain of reeling while the drag slips.
## `surge` scales the lunges, `recover` is the stamina a missed answer gives back and
## `rest` what a slack line gives back per second.
## Common fish forgive, big ones don't.
const RARITY_RULES := {
	"common": {"wait": Vector2(6.0, 9.0), "tell": 1.1, "snap": 0.50, "loose": 0.30, "taps": 1, "power": 1.0, "grit": 1.0, "grind": 0.1, "surge": 1.3, "recover": 0.05, "rest": 0.0},
	"uncommon": {"wait": Vector2(4.5, 7.0), "tell": 1.0, "snap": 0.45, "loose": 0.40, "taps": 1, "power": 1.06, "grit": 1.15, "grind": 0.15, "surge": 1.3, "recover": 0.09, "rest": 0.01},
	"rare": {"wait": Vector2(3.8, 6.0), "tell": 0.85, "snap": 0.42, "loose": 0.5, "taps": 2, "power": 1.42, "grit": 1.35, "grind": 0.25, "surge": 1.65, "recover": 0.13, "rest": 0.02},
	"epic": {"wait": Vector2(3.4, 5.3), "tell": 0.75, "snap": 0.38, "loose": 0.5, "taps": 2, "power": 1.62, "grit": 1.5, "grind": 0.3, "surge": 1.9, "recover": 0.16, "rest": 0.03},
	"legendary": {"wait": Vector2(3.0, 5.0), "tell": 0.7, "snap": 0.35, "loose": 0.5, "taps": 3, "power": 1.52, "grit": 1.65, "grind": 0.3, "surge": 1.9, "recover": 0.18, "rest": 0.03},
}
## A rare or very heavy fish makes one last stand when it is nearly beaten.
const LAST_STAND_AT: float = 0.3
const LAST_STAND_STAMINA: float = 0.45
const LAST_STAND_WEIGHT: float = 8.0
## Clean streak: time in the band adds levels, twice as fast in the top part of
## it, close to the limit. Every level shortens the time before a snap.
const STREAK_MAX: int = 5
const STREAK_TIME: float = 5.0
const STREAK_EDGE: float = 0.65
const STREAK_OUT_TIME: float = 1.5
const BAND_GLIDE: float = 0.55 # band centre speed when the run changes (tension units per second)
const SURGE_TIME: float = 0.85
const SURGE_ROLL := Vector2(0.6, 1.4) # no two lunges are the same
const BOLT_TIME: float = 1.0 # the surge after a missed run or dive
## How quickly the line answers the fish and the reel (per second).
const TENSION_RATE: float = 8.0
const BAND_REACH_FLOOR: float = 0.22 # the band centre never drops below this

# Setup
var species: Dictionary
var pattern: String = "steady"
var rarity: String = "common"
var difficulty: float = 0.4
var weight_kg: float = 1.0
var band_half: float = BAND_HALF
var line_strength: float = 1.0
var reel_speed: float = 1.6
var capacity: float = 40.0
## Reel tier: a better drag holds more pull before it slips.
var drag_mult: float = 1.0
## Rod tier: wider safe band. Strength perks: heavy fish drain faster.
var band_bonus: float = 0.0
var heavy_drain: float = 1.0
## The good tension band. It is narrow and moves with what the fish does:
## ease off on dives and jumps, keep it higher when the fish comes in.
var safe_band: Vector2 = Vector2(0.455, 0.705)
var wide_band: bool = false
var no_snap: bool = false
var slow_fish: bool = false

# Inputs (set every frame by the controller)
var reeling: bool = false
var rod: float = 0.0 # -1 = rod to the left, +1 = to the right
var drag_step: int = 3 # 1..5

# State
var stamina: float = 1.0
var pull: float = 0.0
var direction: Dir = Dir.AWAY
var tension: float = 0.3
var line_out: float = 10.0
var slipping: float = 0.0
var jumping: bool = false
var inked: float = 0.0 # seconds of ink left on screen
var foul: float = 0.0 # diver fouling the line in rocks, 0..1
var outcome: String = "" # "" | "ready" | "snap" | "thrown" | "fouled"
var outcome_reason: String = ""

# Handling score inputs
var time: float = 0.0
var band_time: float = 0.0
var spikes: int = 0
var side_time: float = 0.0 # time the fish spent running left or right
var rod_time: float = 0.0 # ... of which the rod was held against the run

# Species moves
var moves: Array[String] = []
var tell: String = "" # move being announced
var tell_t: float = 0.0
var move: String = "" # move under way
var move_t: float = 0.0
var move_side: int = 1 # -1 = the run goes left
var move_result: String = "" # "" | "good" | "bad", for a moment after a move
var hook_loose: float = 0.0 # 1.0 = it shakes the hook out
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
var _jump_reel_t: float = 0.0
var _over_t: float = 0.0
var _slack_t: float = 0.0
var _spiking: bool = false
var _side: int = 1
var _band_center: float = 0.58
var _surge_t: float = 0.0
var _surge_wait: float = 2.5
var _surge_power: float = 1.0
var _tear_warned: bool = false
var surging: bool = false
var _reach: float = 1.0 # tension full reeling can hold right now
## M15 #86: multi-phase legendary fight state ("run" | "sulk" | "final_dash").
var is_legendary: bool = false
var phase: String = ""
var pending_phase_banner: String = ""
var phase_labels: Dictionary = {
	"run": "Run! It strips line hard!",
	"sulk": "Sulk! Pump it off the bottom!",
	"final_dash": "Final Dash! Hold steady!",
}


func setup(p_species: Dictionary, p_weight: float, line_out_m: float, gear: Dictionary = {}, assists: Dictionary = {}) -> void:
	species = p_species
	pattern = str(species.get("fight_pattern", "steady"))
	rarity = SpeciesDB.rarity_of(species)
	difficulty = float(species.get("difficulty", 0.4))
	weight_kg = p_weight
	line_out = maxf(line_out_m, LAND_DISTANCE + 1.0)
	line_strength = float(gear.get("line_strength", 1.0))
	reel_speed = float(gear.get("reel_speed", 1.6))
	capacity = float(gear.get("capacity", 40.0))
	drag_mult = maxf(1.0, float(gear.get("drag", 1.0)))
	band_bonus = float(gear.get("band_bonus", 0.0))
	heavy_drain = float(gear.get("heavy_drain", 1.0))
	no_snap = bool(assists.get("no_snap", false))
	slow_fish = bool(assists.get("slow_fish", false))
	wide_band = bool(assists.get("wide_band", false))
	band_half = band_half_for(rarity, weight_kg, wide_band, band_bonus)
	_band_center = BAND_CENTER[Dir.AWAY]
	_update_band(0.0)
	_surge_wait = 2.5
	stamina = 1.0
	tension = 0.3
	direction = Dir.AWAY
	_dir_t = 1.2
	outcome = ""
	moves.clear()
	var raw_moves: Variant = p_species.get("moves", DEFAULT_MOVES.get(pattern, ["run"]))
	if typeof(raw_moves) == TYPE_ARRAY:
		for m: Variant in raw_moves:
			if MOVES.has(str(m)):
				moves.append(str(m))
	is_legendary = bool(p_species.get("legendary", false))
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


## Seconds of over-tension before the line goes. A clean streak eats into it.
func snap_time() -> float:
	return maxf(0.25, float(_rules()["snap"]) - 0.04 * float(streak))


## How long a move is announced before it starts.
func tell_time() -> float:
	return float(_rules()["tell"]) * (1.3 if slow_fish else 1.0)


## Good taps the net or gaff needs before the fish is aboard.
func land_taps() -> int:
	return int(_rules()["taps"])


## True while the player is doing the right thing for this move.
func answers(p_move: String) -> bool:
	match p_move:
		"jump":
			return not reeling
		"dive":
			return reeling
		"run":
			var against := -rod if move_side > 0 else rod
			return against > 0.3
		"shake":
			return absf(rod) < 0.3
	return true


## The announced or running move, "" when the fish is just pulling.
func current_move() -> String:
	return tell if tell != "" else move


func in_edge() -> bool:
	return in_band() and tension >= lerpf(safe_band.x, safe_band.y, STREAK_EDGE)


func take_events() -> Array[Dictionary]:
	var out := events.duplicate()
	events.clear()
	return out


func _begin_tell(p_move: String, rng: RandomNumberGenerator) -> void:
	tell = p_move
	tell_t = tell_time()
	move_side = -1 if rng.randf() < 0.5 else 1
	move_result = ""
	surging = false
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
			_jump_reel_t = 0.0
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
	_surge_wait = maxf(_surge_wait, 1.2)
	if good:
		moves_answered += 1
		stamina = maxf(0.0, stamina - 0.05)
		events.append({"kind": "answered", "move": done})
		_add_streak()
		return
	moves_missed += 1
	stamina = minf(1.0, stamina + float(_rules()["recover"]))
	match done:
		"run", "dive":
			line_out += 2.0
			_start_surge(BOLT_TIME, rng)
			if pattern == "diver" and done == "dive":
				foul = minf(1.0, foul + 0.35)
		"shake":
			hook_loose += float(_rules()["loose"])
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
	elif not moves.is_empty() and (stamina > 0.15 or last_stand) and stamina > 0.05:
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
	stamina = LAST_STAND_STAMINA
	_move_wait = minf(_move_wait, 0.8)
	events.append({"kind": "last_stand"})


func _step_streak(delta: float) -> void:
	if in_band():
		_out_t = 0.0
		_streak_t += delta * (2.0 if in_edge() else 1.0)
		if _streak_t >= STREAK_TIME:
			_add_streak()
	elif not jumping and move == "":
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


func is_side_run() -> bool:
	return direction == Dir.LEFT or direction == Dir.RIGHT


## +1 when the rod is held against the fish's run, -1 on the wrong side.
func rod_against() -> float:
	if direction == Dir.LEFT:
		return clampf(rod, -1.0, 1.0)
	if direction == Dir.RIGHT:
		return clampf(-rod, -1.0, 1.0)
	return 0.0


static func band_half_for(p_rarity: String, p_weight_kg: float, p_wide_band: bool = false, p_bonus: float = 0.0) -> float:
	var r_scale: float = float(RARITY_BAND_SCALE.get(p_rarity.to_lower(), 1.0))
	var w_scale: float = clampf(1.0 - 0.10 * sqrt(maxf(p_weight_kg, 0.1)), 0.52, 1.0)
	var half: float = maxf(MIN_BAND_HALF, BASE_BAND_HALF * r_scale * w_scale)
	half *= 1.0 + maxf(p_bonus, 0.0)
	if p_wide_band:
		half = minf(MAX_WIDE_BAND_HALF, half * WIDE_BAND_MULT)
	return half


func _update_band(delta: float) -> void:
	band_half = band_half_for(rarity, weight_kg, wide_band, band_bonus)
	var target := BAND_CENTER_JUMP if jumping else float(BAND_CENTER.get(direction, 0.58))
	if move == "dive":
		# The answer is to hold the reel, so the band sits where that puts you.
		target = clampf(_reach - band_half * 0.3, BAND_REACH_FLOOR, 0.84)
	elif not jumping:
		# Never ask for more than full reeling can give: a tired fish, or one
		# swimming at you, pulls too little to reach the designed centre.
		target = minf(target, maxf(_reach - band_half * 0.6, BAND_REACH_FLOOR))
	if delta <= 0.0:
		_band_center = target
	else:
		_band_center = move_toward(_band_center, target, BAND_GLIDE * delta)
	safe_band = Vector2(maxf(SLACK_LEVEL, _band_center - band_half), minf(1.0, _band_center + band_half))


## Sudden lunges every few seconds: the tension jumps unless you stop reeling.
func _step_surge(delta: float, rng: RandomNumberGenerator) -> void:
	if surging:
		_surge_t -= delta
		if _surge_t <= 0.0:
			surging = false
			_surge_wait = rng.randf_range(2.0, 5.0) * (1.3 if slow_fish else 1.0)
		return
	if stamina < 0.1 or tell != "" or move != "":
		return
	_surge_wait -= delta
	if _surge_wait <= 0.0:
		_start_surge(SURGE_TIME, rng)


func _start_surge(seconds: float, rng: RandomNumberGenerator) -> void:
	surging = true
	_surge_t = seconds * lerpf(1.0, float(_rules()["surge"]), 0.5)
	_surge_power = rng.randf_range(SURGE_ROLL.x, SURGE_ROLL.y) * float(_rules()["surge"])


func in_band() -> bool:
	return tension >= safe_band.x and tension <= safe_band.y


func drag_hold() -> float:
	return minf(1.25, DRAG_HOLD[clampi(drag_step, 1, 5) - 1] * drag_mult)


## Held pull this fish's mouth stands before the hook starts to tear out.
func mouth_hold() -> float:
	return lerpf(MOUTH_HOLD.x, MOUTH_HOLD.y, clampf(weight_kg / MOUTH_WEIGHT, 0.0, 1.0)) * drag_mult


func step(delta: float, rng: RandomNumberGenerator) -> void:
	if outcome != "":
		return
	time += delta
	inked = maxf(0.0, inked - delta)
	_step_moves(delta, rng)
	_step_behavior(delta, rng)
	_step_surge(delta, rng)
	_step_legend_phase(rng)
	_step_last_stand()
	_update_band(delta)

	# Fish pull
	var dir_power := 1.0
	match direction:
		Dir.DOWN:
			dir_power = 1.3
		Dir.TOWARD:
			dir_power = 0.35
		Dir.LEFT, Dir.RIGHT:
			dir_power = 0.9
	if move == "dive":
		dir_power = 0.62
	elif move == "run":
		dir_power = 1.1
	if last_stand:
		dir_power *= 1.15
	dir_power *= float(_rules()["power"])
	var base := (0.30 + 0.55 * difficulty) * (0.3 + 0.7 * stamina) * dir_power
	if slow_fish:
		base *= 0.8
	var steady_pull := base
	base *= 1.0 + (0.06 if move == "dive" else 0.18) * sin(time * 7.0 + difficulty * 3.0)
	if surging:
		base += (0.24 + 0.28 * difficulty) * _surge_power * (0.8 if slow_fish else 1.0)
	if jumping:
		base *= 0.15
	elif move == "shake":
		base *= 1.0 + 0.3 * sin(time * 26.0)
	pull = lerpf(pull, base, clampf(8.0 * delta, 0.0, 1.0))

	# Rod angle: against the run = less force on the line, wrong side = more.
	var angle_factor := 1.0 - 0.3 * rod_against()
	var fish_force := pull * angle_factor
	var hold := drag_hold()
	var held := fish_force
	slipping = 0.0
	if fish_force > hold:
		slipping = fish_force - hold
		held = hold + slipping * SLIP_PULL
	# Steady tension full reeling reaches now (no wobble, no surge): caps the band.
	var steady := steady_pull * angle_factor
	if steady > hold:
		steady = hold + (steady - hold) * SLIP_PULL
	_reach = (steady + REEL_TENSION) / maxf(line_strength, 0.1)
	if direction == Dir.TOWARD and not reeling:
		held *= 0.45
	var reel_force := REEL_TENSION + slipping * float(_rules()["grind"])
	var target := (held + (reel_force if reeling else 0.0)) / maxf(line_strength, 0.1)
	if move == "dive" and reeling:
		target = minf(target, 0.94) # obeying "hold the reel" never snaps you mid-dive
	tension = lerpf(tension, target, clampf(TENSION_RATE * delta, 0.0, 1.0))
	_step_tear(held, delta)

	# Line in and out
	if slipping > 0.0 and direction != Dir.TOWARD:
		line_out += slipping * RUN_SPEED * delta
	if reeling:
		line_out -= reel_speed * delta * (1.0 - minf(0.8, slipping * 2.0))
	if direction == Dir.TOWARD and not reeling:
		line_out -= 0.4 * delta
	line_out = maxf(line_out, 0.5)

	# Stamina
	var drain := 0.055 * DRAG_DRAIN[clampi(drag_step, 1, 5) - 1] * drag_mult
	var against := rod_against()
	if is_side_run():
		drain *= 1.8 if against > 0.3 else (0.7 if against < -0.3 else 1.0)
	drain *= 1.3 if in_band() else (0.8 if tension > safe_band.y else 0.6)
	if direction == Dir.DOWN:
		drain *= 1.15
	var heavy := clampf(weight_kg / 5.0, 0.0, 1.0)
	drain *= lerpf(1.0, heavy_drain, heavy)
	drain /= (0.5 + difficulty) * float(_rules()["grit"])
	if tension < safe_band.x and stamina > 0.15:
		drain -= float(_rules()["rest"])
	stamina = clampf(stamina - drain * delta, 0.0, 1.0)

	# Handling
	if in_band():
		band_time += delta
	if is_side_run():
		side_time += delta
		if rod_against() > 0.3:
			rod_time += delta
	if tension > 0.95 and not _spiking:
		spikes += 1
		_break_streak()
	_spiking = tension > 0.95

	_step_streak(delta)
	_check_outcomes(delta)


## Heavy drag on a small fish works the hook out of its mouth.
func _step_tear(held: float, delta: float) -> void:
	var over := held - mouth_hold()
	if over <= 0.0 or no_snap:
		return
	hook_loose += over * TEAR_RATE * delta
	if hook_loose >= 0.4 and not _tear_warned:
		_tear_warned = true
		events.append({"kind": "tearing"})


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
			_start_surge(1.2, rng)
			_dir_t = 2.0
			events.append({"kind": "last_stand"})
			if moves.has("jump") and tell == "" and move == "":
				_begin_tell("jump", rng)


func consume_phase_banner() -> String:
	var txt := pending_phase_banner
	pending_phase_banner = ""
	return txt


func _check_outcomes(delta: float) -> void:
	if tension > 1.0:
		_over_t += delta
		if _over_t >= snap_time():
			if no_snap:
				tension = 0.98
				line_out += 1.0
				_over_t = 0.0
			else:
				_end("snap", "The line snapped!")
				return
	else:
		_over_t = 0.0
	if line_out > capacity:
		_end("snap", "Spooled! The fish took all the line.")
		return
	if tension < SLACK_LEVEL:
		_slack_t += delta
		if _slack_t >= SLACK_TIME:
			_end("thrown", "Slack line. It threw the hook.")
			return
	else:
		_slack_t = 0.0
	if jumping and reeling:
		_jump_reel_t += delta
		if _jump_reel_t >= (0.25 if rarity in ["rare", "epic", "legendary"] else 0.36):
			_end("thrown", "It jumped and threw the hook. Stop reeling when it jumps!")
			return
	if hook_loose >= 1.0:
		_end("thrown", "The hook tore out. Use less drag on small fish!" if _tear_warned and not moves.has("shake")
			else "It shook the hook loose. Keep the rod still when it shakes its head!")
		return
	if foul >= 1.0:
		_end("fouled", "It dived into the rocks and fouled the line.")
		return
	if stamina <= 0.02 and line_out <= LAND_DISTANCE:
		outcome = "ready"


func _end(kind: String, reason: String) -> void:
	outcome = kind
	outcome_reason = reason


func _step_behavior(delta: float, rng: RandomNumberGenerator) -> void:
	if jumping:
		_jump_t -= delta
		if _jump_t <= 0.0:
			jumping = false
	if pattern == "diver" and direction == Dir.DOWN:
		if tension < 0.35:
			foul = minf(1.0, foul + 0.45 * delta)
		else:
			foul = maxf(0.0, foul - 0.2 * delta)
	if tell != "" or move != "":
		return
	_dir_t -= delta
	if _dir_t > 0.0:
		return
	var tired := stamina < 0.15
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
	if tired and direction == Dir.DOWN:
		direction = Dir.TOWARD


## 0..1: share of time in the safe band, minus spikes and dragging it out.
func handling() -> float:
	if time <= 0.0:
		return 0.0
	var ratio := band_time / time
	var rod_ratio := rod_time / side_time if side_time > 0.5 else 1.0
	var expected := (8.0 + 14.0 * difficulty) * float(_rules()["grit"]) + (6.0 if last_stand else 0.0) + 1.5 * float(moves_answered)
	var slow_pen := clampf((time - expected) / expected, 0.0, 1.0) * 0.2
	return clampf(ratio * 0.85 + rod_ratio * 0.2 - float(spikes) * 0.06 - slow_pen, 0.0, 1.0)


## A missed net/gaff: the fish gets its second wind for one more run.
func extra_run() -> void:
	stamina = 0.3
	_stand_used = true
	_break_streak()
	line_out += 5.0
	direction = Dir.AWAY
	_dir_t = 1.5
	outcome = ""


## Landing gear for this fish: "auto" (small), "net" or "gaff" (large).
static func landing_kind(weight: float) -> String:
	if weight < 1.5:
		return "auto"
	if weight < 4.0:
		return "net"
	return "gaff"

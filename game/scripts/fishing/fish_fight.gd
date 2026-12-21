class_name FishFight
extends RefCounted
## The tension fight (PLAN §7.3), no nodes.
##
## Tension (1.0 = the line's limit) = fish pull held by the drag + reel input.
## Above 1.0 for 0.5 s the line snaps; below 0.05 for 1.5 s the fish throws
## the hook. Rod angle against the fish's run drains it faster and lowers
## tension; the wrong side raises it. The fight is ready to land when the
## fish is tired and close.

enum Dir { AWAY, LEFT, RIGHT, DOWN, TOWARD }

## Drag holds this much pull before the reel gives line (steps 1..5).
const DRAG_HOLD: Array[float] = [0.25, 0.4, 0.55, 0.7, 0.85]
const REEL_TENSION: float = 0.28
const SNAP_TIME: float = 0.5
const SLACK_LEVEL: float = 0.05
const SLACK_TIME: float = 1.5
const LAND_DISTANCE: float = 2.5
const RUN_SPEED: float = 6.0 # metres of line per second per unit of slipping pull
const JUMP_TIME: float = 1.1
const INK_TIME: float = 1.6
## Half-width of the safe band scales down with rarity and weight.
const BAND_HALF: float = 0.105
const BASE_BAND_HALF: float = 0.145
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
const BAND_GLIDE: float = 0.55 # band centre speed when the run changes (tension units per second)
const SURGE_TIME: float = 0.7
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
	if not jumping:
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
	if stamina < 0.1:
		return
	_surge_wait -= delta
	if _surge_wait <= 0.0:
		surging = true
		_surge_t = SURGE_TIME


func in_band() -> bool:
	return tension >= safe_band.x and tension <= safe_band.y


func drag_hold() -> float:
	return minf(1.0, DRAG_HOLD[clampi(drag_step, 1, 5) - 1] * drag_mult)


func step(delta: float, rng: RandomNumberGenerator) -> void:
	if outcome != "":
		return
	time += delta
	inked = maxf(0.0, inked - delta)
	_step_behavior(delta, rng)
	_step_surge(delta, rng)
	_step_legend_phase()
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
	var base := (0.30 + 0.55 * difficulty) * (0.3 + 0.7 * stamina) * dir_power
	if slow_fish:
		base *= 0.8
	var steady_pull := base
	base *= 1.0 + 0.18 * sin(time * 7.0 + difficulty * 3.0)
	if surging:
		base += 0.2 + 0.25 * difficulty
	if jumping:
		base *= 0.15
	pull = lerpf(pull, base, clampf(8.0 * delta, 0.0, 1.0))

	# Rod angle: against the run = less force on the line, wrong side = more.
	var angle_factor := 1.0 - 0.3 * rod_against()
	var fish_force := pull * angle_factor
	var hold := drag_hold()
	var held := fish_force
	slipping = 0.0
	if fish_force > hold:
		slipping = fish_force - hold
		held = hold + slipping * 0.3
	# Steady tension full reeling reaches now (no wobble, no surge): caps the band.
	var steady := steady_pull * angle_factor
	if steady > hold:
		steady = hold + (steady - hold) * 0.3
	_reach = (steady + REEL_TENSION) / maxf(line_strength, 0.1)
	if direction == Dir.TOWARD and not reeling:
		held *= 0.45
	var target := (held + (REEL_TENSION if reeling else 0.0)) / maxf(line_strength, 0.1)
	tension = lerpf(tension, target, clampf(6.0 * delta, 0.0, 1.0))

	# Line in and out
	if slipping > 0.0 and direction != Dir.TOWARD:
		line_out += slipping * RUN_SPEED * delta
	if reeling:
		line_out -= reel_speed * delta * (1.0 - minf(0.8, slipping * 2.0))
	if direction == Dir.TOWARD and not reeling:
		line_out -= 0.4 * delta
	line_out = maxf(line_out, 0.5)

	# Stamina
	var drain := 0.055 * (0.5 + hold)
	var against := rod_against()
	if is_side_run():
		drain *= 1.8 if against > 0.3 else (0.7 if against < -0.3 else 1.0)
	drain *= 1.3 if in_band() else 0.75
	if direction == Dir.DOWN:
		drain *= 1.15
	var heavy := clampf(weight_kg / 5.0, 0.0, 1.0)
	drain *= lerpf(1.0, heavy_drain, heavy)
	drain /= 0.5 + difficulty
	stamina = maxf(0.0, stamina - drain * delta)

	# Handling
	if in_band():
		band_time += delta
	if is_side_run():
		side_time += delta
		if rod_against() > 0.3:
			rod_time += delta
	if tension > 0.95 and not _spiking:
		spikes += 1
	_spiking = tension > 0.95

	_check_outcomes(delta)


func _step_legend_phase() -> void:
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
			direction = Dir.AWAY
			surging = true
			_surge_t = 1.2
			_dir_t = 2.0
			if pattern == "jumper" or str(species.get("id", "")) in ["storm_tuna", "silver_widow", "harbor_king"]:
				jumping = true
				_jump_t = JUMP_TIME
				_jump_reel_t = 0.0


func consume_phase_banner() -> String:
	var txt := pending_phase_banner
	pending_phase_banner = ""
	return txt


func _check_outcomes(delta: float) -> void:
	if tension > 1.0:
		_over_t += delta
		if _over_t >= SNAP_TIME:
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
		if _jump_reel_t >= 0.25:
			_end("thrown", "It jumped and threw the hook. Stop reeling when it jumps!")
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
			if pattern == "jumper" and rng.randf() < 0.4:
				jumping = true
				_jump_t = JUMP_TIME
				_jump_reel_t = 0.0
	if tired and direction == Dir.DOWN:
		direction = Dir.TOWARD


## 0..1: share of time in the safe band, minus spikes and dragging it out.
func handling() -> float:
	if time <= 0.0:
		return 0.0
	var ratio := band_time / time
	var rod_ratio := rod_time / side_time if side_time > 0.5 else 1.0
	var expected := 8.0 + 14.0 * difficulty
	var slow_pen := clampf((time - expected) / expected, 0.0, 1.0) * 0.2
	return clampf(ratio * 0.85 + rod_ratio * 0.2 - float(spikes) * 0.06 - slow_pen, 0.0, 1.0)


## A missed net/gaff: the fish gets its second wind for one more run.
func extra_run() -> void:
	stamina = 0.3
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

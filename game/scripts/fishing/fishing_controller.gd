class_name FishingController
extends Node
## Hands-on fishing state machine (PLAN §7.2). Owns the pond, the lure and the
## fight; the 3D view and the HUD only read it and forward input, so tests can
## drive it headless.
##
## Arrive -> Read (aim + charge) -> Cast -> Retrieve (nibble) -> Strike (bite
## window) -> Fight -> Land (net/gaff) -> Result -> back to Read.
## The fishing day ends when the clock runs out (the fish on the line can
## still be landed) -> Summary.

signal state_changed(state: State)
signal message(text: String, kind: String) # kind: info | good | warn | bad
signal cast_released(from: Vector3, to: Vector3, power: float)
signal cast_landed(at: Vector3, spooked: int)
signal nibble(agent: FishAgent)
signal bite(agent: FishAgent)
signal fish_hooked(agent: FishAgent, fight: FishFight)
signal fish_lost(reason: String)
signal landing_started(kind: String)
signal fish_landed(entry: Dictionary)
signal session_completed(result: CatchResult)

enum State { ARRIVE, READ, CAST, RETRIEVE, STRIKE, FIGHT, LAND, RESULT, SUMMARY }

const ARRIVE_TIME: float = 0.8
const RESULT_TIME: float = 5.0
const LAND_TIMEOUT: float = 5.0
const LAND_WINDOW := {"net": 0.16, "gaff": 0.08}
const LAND_SPEED := {"net": 2.6, "gaff": 3.4}
const DEFAULT_GEAR := {
	"cast_range": 14.0, # rod tier 1
	"reel_speed": 1.6,
	"capacity": 40.0,
	"line_strength": 1.0,
}

var state: State = State.ARRIVE
var mode: String = "pier" # pier | boat | festival
var season: String = "spring"
var bands: Array = ["shallow"]
var duration: float = 120.0
var remaining: float = 120.0
var origin: Vector3 = Vector3(4.4, 1.6, 7.4) # rod base, where casts start
var wind: Vector2 = Vector2.ZERO
var gear: Dictionary = DEFAULT_GEAR.duplicate()
var assists: Dictionary = {}
var crew_skill: float = 0.65
var records: Dictionary = {} # species_id -> weight_kg
var discovered: Dictionary = {}
## Boat sonar: 0 = none (pier), 1 = fish arcs, 2 = + species icons, 3 = + sizes.
var sonar_tier: int = 0
## Deckhands aboard on an owner-skippered trip: they help net and gaff big fish (#28).
var net_helpers: int = 0
## HUD heading override, e.g. "Outer Shelf · sea day 2/3". Empty: mode name.
var title: String = ""
## CatchResult.location override (a ground id on trips). Empty: the mode.
var location: String = ""
## Fishing ground id: picks the pond's species pool (M9).
var ground: String = ""
## Non-starter lures the company has earned from the fish journal.
var unlocked_lures: Array[String] = []

var pond := FishPond.new()
var db: SpeciesDB
var lures: Array[Dictionary] = []
var lure: FishingLure
var lure_index: int = 0
var result: CatchResult
## Local playtest log for this day (#31, #23); Fishing3D writes it out.
var play_log := FishingPlayLog.new()

# Read / cast
var aim_target: Vector3 = Vector3(4.4, 0.0, 16.0)
var charging: bool = false
var power: float = 0.0
var _charge_dir: float = 1.0
var cast_from: Vector3
var cast_to: Vector3
var cast_t: float = 0.0
var cast_time: float = 1.0

# Strike / fight / land
var biter: FishAgent
var bite_t: float = 0.0
var fight: FishFight
var land_kind: String = ""
var land_t: float = 0.0
var last_entry: Dictionary = {}
var state_time: float = 0.0
var rod_input: float = 0.0
var reel_held: bool = false
var _reel_toggle: bool = false
var _last_fish_only: bool = false
var _pending_drag: int = 3

var _rng := RandomNumberGenerator.new()


## config: mode, season, bands, duration, origin, region, fish_count,
## max_depth, wind, gear, assists, crew_skill, records, discovered, seed,
## sonar_tier, net_helpers, title, location.
func start(config: Dictionary = {}) -> void:
	if db == null:
		db = SpeciesDB.new()
	if lures.is_empty():
		lures = FishingLure.load_all()
	if config.has("seed"):
		_rng.seed = int(config["seed"])
	else:
		_rng.randomize()
	mode = str(config.get("mode", "pier"))
	season = str(config.get("season", "spring"))
	bands = config.get("bands", ["shallow"] if mode == "pier" else ["shallow", "mid", "deep"])
	duration = float(config.get("duration", 60.0 if mode == "festival" else 120.0))
	remaining = duration
	origin = config.get("origin", origin)
	wind = config.get("wind", Vector2(_rng.randf_range(-1.5, 1.5), _rng.randf_range(-0.5, 0.5)))
	gear = DEFAULT_GEAR.duplicate()
	gear.merge(config.get("gear", {}), true)
	assists = config.get("assists", {})
	crew_skill = float(config.get("crew_skill", 0.65))
	records = config.get("records", {})
	discovered = config.get("discovered", {})
	sonar_tier = int(config.get("sonar_tier", 1 if mode == "boat" else 0))
	net_helpers = maxi(0, int(config.get("net_helpers", 0)))
	title = str(config.get("title", ""))
	location = str(config.get("location", ""))
	ground = str(config.get("ground", ""))
	unlocked_lures.clear()
	var raw_lures: Variant = config.get("unlocked_lures", [])
	if typeof(raw_lures) == TYPE_ARRAY:
		for raw in raw_lures:
			var lure_id := str(raw)
			if lure_id != "" and not unlocked_lures.has(lure_id):
				unlocked_lures.append(lure_id)
	_last_fish_only = false

	result = CatchResult.new()
	play_log.begin(mode, duration)
	result.location = location if location != "" else mode
	result.season = season

	var max_depth := float(config.get("max_depth", FishingLure.BAND_BOTTOM.get(str(bands.back()), 2.0)))
	pond = FishPond.new()
	pond.setup(db, {
		"region": config.get("region", Rect2(-5.0, 9.5, 19.0, 14.0)),
		"fish_count": int(config.get("fish_count", 18)),
		"max_depth": max_depth,
		"bands": bands,
		"season": season,
		"ground": ground,
	}, _rng)
	var lure_list := available_lures()
	lure = FishingLure.new(lure_list[0] if not lure_list.is_empty() else {})
	lure.max_depth = max_depth
	lure.reel_speed = float(gear["reel_speed"])
	lure_index = 0
	biter = null
	fight = null
	charging = false
	power = 0.0
	reel_held = false
	_set_state(State.ARRIVE)


func _starter_lures() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l in lures:
		if bool(l.get("starter", false)):
			out.append(l)
	return out


## Starter lures plus the non-starter lures the company has unlocked, in data order.
func available_lures() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l in lures:
		var lure_id := str(l.get("id", ""))
		if bool(l.get("starter", false)) or unlocked_lures.has(lure_id):
			out.append(l)
	return out


## Lure change is allowed between casts.
func select_lure(index: int) -> bool:
	var list := available_lures()
	if index < 0 or index >= list.size() or state not in [State.READ, State.ARRIVE]:
		return false
	lure_index = index
	var keep_depth := lure.max_depth
	lure = FishingLure.new(list[index])
	lure.max_depth = keep_depth
	lure.reel_speed = float(gear["reel_speed"])
	message.emit("Lure: %s" % str(list[index].get("name", "")), "info")
	return true


func cycle_lure(step: int = 1) -> bool:
	var n := available_lures().size()
	return n > 0 and select_lure(posmod(lure_index + step, n))


func is_running() -> bool:
	return state != State.SUMMARY


func max_range() -> float:
	return float(gear["cast_range"])


func set_aim_target(p: Vector3) -> void:
	var flat := Vector3(p.x - origin.x, 0.0, p.z - origin.z)
	# Only forward over the water (no casting back onto the pier).
	if flat.z < 1.0:
		flat.z = 1.0
	var dist := clampf(flat.length(), FishingCast.MIN_DISTANCE, max_range())
	aim_target = Vector3(origin.x, 0.0, origin.z) + flat.normalized() * dist


## Keyboard aiming: rotate by `turn` radians and move the target in/out.
func nudge_aim(turn: float, distance_delta: float) -> void:
	var flat := Vector3(aim_target.x - origin.x, 0.0, aim_target.z - origin.z)
	var dist := flat.length() + distance_delta
	flat = flat.rotated(Vector3.UP, turn).normalized() * dist
	set_aim_target(Vector3(origin.x, 0.0, origin.z) + flat)


func aim_distance() -> float:
	return Vector2(aim_target.x - origin.x, aim_target.z - origin.z).length()


func sweet_power() -> float:
	return FishingCast.power_for_distance(aim_distance(), max_range())


func predicted_landing(p: float = -1.0) -> Vector3:
	if p < 0.0:
		return FishingCast.predicted_landing(origin, aim_target, max_range(), wind)
	return FishingCast.landing_point(origin, aim_target - origin, p, max_range(), wind)


## Where the sonar beam points: the aim line while reading, else the lure or
## the hooked fish.
func sonar_direction() -> Vector3:
	var target := aim_target
	if state in [State.RETRIEVE, State.STRIKE] and lure != null:
		target = lure.pos
	elif state in [State.FIGHT, State.LAND] and biter != null:
		target = biter.pos
	return Vector3(target.x - origin.x, 0.0, target.z - origin.z)


func sonar_range() -> float:
	return max_range() + 4.0


func sonar_contacts() -> Array[Dictionary]:
	if sonar_tier <= 0:
		return []
	return pond.sonar_contacts(origin, sonar_direction(), sonar_range())


# --- Input ------------------------------------------------------------------

func primary_pressed() -> void:
	match state:
		State.READ:
			charging = true
			power = 0.0
			_charge_dir = 1.0
		State.RETRIEVE:
			if biter != null and biter.state == FishAgent.State.NIBBLE:
				_strike_too_early()
			elif bool(assists.get("toggle_reel", false)):
				_reel_toggle = not _reel_toggle
				if _reel_toggle:
					lure.press()
				else:
					lure.release()
			else:
				lure.press()
		State.STRIKE:
			_strike()
		State.FIGHT:
			if bool(assists.get("toggle_reel", false)):
				_reel_toggle = not _reel_toggle
			else:
				reel_held = true
		State.LAND:
			_try_land()
		State.RESULT:
			_after_result()
	if state != State.FIGHT:
		reel_held = false


func primary_released() -> void:
	match state:
		State.READ:
			if charging:
				charging = false
				release_cast(power)
		State.RETRIEVE:
			if not bool(assists.get("toggle_reel", false)):
				lure.release()
	if not bool(assists.get("toggle_reel", false)):
		reel_held = false


func set_rod_input(axis: float) -> void:
	rod_input = clampf(axis, -1.0, 1.0)


func change_drag(step: int) -> void:
	_pending_drag = clampi(_pending_drag + step, 1, 5)
	if fight != null:
		fight.drag_step = _pending_drag


func get_drag() -> int:
	return _pending_drag


func release_cast(p: float) -> void:
	if state != State.READ:
		return
	cast_from = origin
	cast_to = FishingCast.landing_point(origin, aim_target - origin, p, max_range(), wind)
	cast_time = FishingCast.flight_time(p)
	cast_t = 0.0
	result.bait_used += 1
	cast_released.emit(cast_from, cast_to, p)
	_set_state(State.CAST)


# --- Tick -------------------------------------------------------------------

func _process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	if state == State.SUMMARY:
		return
	state_time += delta
	if state != State.ARRIVE:
		remaining = maxf(0.0, remaining - delta)
		result.duration_sec = duration - remaining

	var lure_info := {
		"active": state in [State.RETRIEVE, State.STRIKE],
		"pos": lure.pos,
		"id": lure.id(),
		"style": lure.style,
		"band": lure.band(),
	}
	var events := pond.update(delta, lure_info)
	if state == State.RETRIEVE or state == State.STRIKE:
		_handle_pond_events(events)

	match state:
		State.ARRIVE:
			if state_time >= ARRIVE_TIME:
				_set_state(State.READ)
				message.emit("Read the water, aim, then hold to cast.", "info")
		State.READ:
			if charging:
				var r := FishingCast.step_charge(power, _charge_dir, delta)
				power = r[0]
				_charge_dir = r[1]
		State.CAST:
			cast_t += delta / cast_time
			if cast_t >= 1.0:
				_land_cast()
		State.RETRIEVE:
			lure.update(delta, origin)
			if lure.distance_to(origin) < 2.2 and -lure.pos.y < 0.6:
				message.emit("Lure back. Cast again.", "info")
				_set_state(State.READ)
		State.STRIKE:
			bite_t += delta
			if bool(assists.get("auto_strike", false)) and bite_t >= 0.15:
				_strike()
			elif biter == null or biter.state != FishAgent.State.BITE:
				result.lost_fish += 1
				result.strike_log.append(-1.0)
				fish_lost.emit("late")
				message.emit("Too late, it spat the lure.", "warn")
				biter = null
				_set_state(State.RETRIEVE)
		State.FIGHT:
			_step_fight(delta)
		State.LAND:
			land_t += delta
			if land_t >= LAND_TIMEOUT:
				_land_miss()
		State.RESULT:
			if state_time >= RESULT_TIME:
				_after_result()

	if remaining <= 0.0 and state in [State.READ, State.CAST, State.RETRIEVE, State.STRIKE, State.ARRIVE]:
		finish()
	elif remaining <= 0.0 and not _last_fish_only and state in [State.FIGHT, State.LAND]:
		_last_fish_only = true
		message.emit("Time's up! Land this last fish.", "warn")


func _handle_pond_events(events: Array[Dictionary]) -> void:
	for ev in events:
		var a: FishAgent = ev["agent"]
		match str(ev["type"]):
			"nibble":
				biter = a
				nibble.emit(a)
			"bite":
				if a == biter and state == State.RETRIEVE:
					bite_t = 0.0
					lure.release()
					_reel_toggle = false
					_set_state(State.STRIKE)
					bite.emit(a)
					message.emit("BITE! Strike now!", "good")


func _land_cast() -> void:
	lure.drop_at(cast_to)
	play_log.on_cast(cast_to, pond) # before the splash scatters the school
	var spooked := pond.splash(cast_to, 1.0)
	cast_landed.emit(cast_to, spooked)
	if spooked > 0:
		message.emit("Splash! You spooked %d fish. Cast beside them, not on them." % spooked, "warn")
	_set_state(State.RETRIEVE)


func _strike_too_early() -> void:
	if biter != null:
		biter._give_up(4.0)
		biter.flee_from(lure.pos)
	biter = null
	result.strike_log.append(-1.0)
	# The lure jumps towards the rod.
	var back := (origin - lure.pos)
	back.y = 0.0
	lure.pos += back.normalized() * minf(1.5, back.length())
	fish_lost.emit("early")
	message.emit("Too early! It was only nibbling.", "warn")


func _strike() -> void:
	if biter == null:
		return
	result.strike_log.append(snappedf(bite_t, 0.01))
	pond.hook(biter)
	fight = FishFight.new()
	fight.setup(biter.species, biter.weight_kg, lure.distance_to(origin) + lure.depth(), gear, assists)
	fight.drag_step = _pending_drag
	_reel_toggle = false
	reel_held = false
	_set_state(State.FIGHT)
	fish_hooked.emit(biter, fight)
	message.emit("Fish on! Keep tension in the green band.", "good")


func _step_fight(delta: float) -> void:
	fight.reeling = _reel_toggle if bool(assists.get("toggle_reel", false)) else reel_held
	fight.rod = rod_input
	fight.step(delta, _rng)
	# Hooked fish follows the line in the pond.
	if biter != null:
		var dir := Vector3(biter.pos.x - origin.x, 0.0, biter.pos.z - origin.z)
		if dir.length_squared() < 0.01:
			dir = Vector3.BACK
		dir = dir.normalized()
		var side := Vector3(dir.z, 0.0, -dir.x)
		var lateral := 0.0
		match fight.direction:
			FishFight.Dir.LEFT:
				lateral = -1.0
			FishFight.Dir.RIGHT:
				lateral = 1.0
		var flat_len := maxf(fight.line_out - biter.home_depth * 0.5, 0.8)
		var target := Vector3(origin.x, 0.0, origin.z) + (dir + side * lateral * 0.35 * delta).normalized() * flat_len
		biter.pos.x = lerpf(biter.pos.x, target.x, clampf(5.0 * delta, 0.0, 1.0))
		biter.pos.z = lerpf(biter.pos.z, maxf(target.z, origin.z + 1.0), clampf(5.0 * delta, 0.0, 1.0))
		var depth_target := -0.3 if fight.jumping else (-minf(lure.max_depth, biter.home_depth + 1.0) if fight.direction == FishFight.Dir.DOWN else -biter.home_depth * 0.6)
		biter.pos.y = lerpf(biter.pos.y, depth_target, clampf(2.0 * delta, 0.0, 1.0))
	match fight.outcome:
		"ready":
			land_kind = FishFight.landing_kind(fight.weight_kg)
			if land_kind == "auto":
				_land_success()
			else:
				land_t = 0.0
				_set_state(State.LAND)
				landing_started.emit(land_kind)
				message.emit("Tap when the marker is in the window to %s it!" % land_kind, "info")
		"snap", "thrown", "fouled":
			if fight.outcome == "snap":
				result.line_snaps += 1
			result.lost_fish += 1
			fish_lost.emit(fight.outcome)
			message.emit(fight.outcome_reason, "bad")
			if biter != null:
				pond.remove(biter)
			biter = null
			fight = null
			_back_to_read()


## 0..1 marker position of the landing meter.
func land_marker() -> float:
	return 0.5 + 0.5 * sin(land_t * float(LAND_SPEED.get(land_kind, 3.0)))


func land_window() -> float:
	var w := float(LAND_WINDOW.get(land_kind, 0.15))
	if bool(assists.get("wide_band", false)):
		w *= 1.4
	# Each deckhand at the rail adds 15% to the net/gaff window, up to +50%.
	w *= minf(1.0 + 0.15 * float(net_helpers), 1.5)
	return w


func _try_land() -> void:
	if absf(land_marker() - 0.5) <= land_window():
		_land_success()
	else:
		_land_miss()


func _land_miss() -> void:
	message.emit("Missed! It makes another run.", "warn")
	fight.extra_run()
	_set_state(State.FIGHT)


func _land_success() -> void:
	var sp := biter.species
	var sp_id := str(sp.get("id", ""))
	var best := float(records.get(sp_id, 0.0))
	var info := {
		"weight_kg": biter.weight_kg,
		"handling": fight.handling(),
		"lure_id": lure.id(),
		"morph": biter.morph,
		"is_first": not discovered.has(sp_id),
		"is_record": discovered.has(sp_id) and biter.weight_kg > best,
		"is_legendary": bool(sp.get("legendary", false)),
	}
	if biter.length_cm > 0.0:
		info["length_cm"] = biter.length_cm
	var entry := result.add_hand_catch(sp, info)
	discovered[sp_id] = true
	records[sp_id] = maxf(best, biter.weight_kg)
	last_entry = entry
	play_log.on_landed(duration - remaining)
	pond.remove(biter)
	biter = null
	fight = null
	_set_state(State.RESULT)
	fish_landed.emit(entry)


func _after_result() -> void:
	_back_to_read()


func _back_to_read() -> void:
	reel_held = false
	_reel_toggle = false
	if remaining <= 0.0:
		finish()
	else:
		_set_state(State.READ)


## Auto-fish the rest: v1 formula (expected haul x crew skill, never hand-only fish).
func auto_fish_rest() -> void:
	if state == State.SUMMARY:
		return
	var expected_count := maxi(1, int(floor((remaining / 16.0) * (0.65 + crew_skill * 0.65))))
	var pool: Array[Dictionary] = []
	for b in bands:
		pool.append_array(db.filter(str(b), season, false, ground))
	if pool.is_empty():
		pool = db.filter("", "", false, ground)
	if pool.is_empty():
		pool = db.filter("", "", false)
	for _i in range(expected_count):
		var sp: Dictionary = pool[_rng.randi() % pool.size()]
		result.bait_used += 1
		result.add_catch(sp, clampf(crew_skill * 0.85, 0.35, 0.72), false, _rng)
	result.auto_fished = true
	var played := duration - remaining
	remaining = 0.0
	_finish(played)


func finish() -> void:
	_finish(duration - remaining)


func _finish(played: float) -> void:
	if state == State.SUMMARY:
		return
	play_log.on_finish(played, result)
	charging = false
	reel_held = false
	if biter != null and state in [State.FIGHT, State.LAND]:
		result.lost_fish += 1
	biter = null
	fight = null
	_set_state(State.SUMMARY)
	session_completed.emit(result)


func _set_state(s: State) -> void:
	state = s
	state_time = 0.0
	state_changed.emit(s)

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
signal fake_nibble(agent: FishAgent)
signal bite(agent: FishAgent)
signal fish_hooked(agent: FishAgent, fight: FishFight)
signal fish_lost(reason: String)
signal landing_started(kind: String)
## The first taps of a big fish: `left` more are needed.
signal land_hit(left: int)
## Moves, streak and last stands, see FishFight.events.
signal fight_event(event: Dictionary)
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
	"band_bonus": 0.0,
	"aim_steady": 0.0,
	"stealth": 0.0,
	"heavy_drain": 1.0,
	"rare_luck": 1.0,
}
## Each good tap on a big fish makes the marker faster and the window smaller.
const LAND_TAP_SPEED: float = 0.18
const LAND_TAP_SHRINK: float = 0.85
const CLUE_AIM_RADIUS: float = 3.0
const FALLBACK_LURE_ID := "spoon"
const WEAR_PER_CAST: float = 0.04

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
## Stretches the strike window while Gunnar teaches the first day.
var bite_patience: float = 1.0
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
## M10 tackle, perks and parts (see harbor_spike.fishing_config()).
var perks: Dictionary = {}
var tackle_stock: Dictionary = {}
var tackle_wear: Dictionary = {}
var bait_cut: int = 0
var bait_live: int = 0
## Legacy sessions without a tackle box (tests, benchmarks) never run dry.
var unlimited_lures: bool = true
var ice_box_tier: int = 0
var boat_rock: float = 1.0
var winch: bool = false
var landing_bonus: float = 0.0
var live_well: bool = false
var lights: bool = false
var night: bool = false
var weather: String = "fair"
var time_of_day: String = "day"
var legend_clue: Dictionary = {}
var _lure_pool: Array[Dictionary] = []
var _lure_counts: Dictionary = {}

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
var cast_quality: String = "good" # perfect | good | poor
var lure_in_hot_spot: bool = false

# Strike / fight / land
var biter: FishAgent
var bite_t: float = 0.0
var fight: FishFight
var land_kind: String = ""
var land_t: float = 0.0
var land_hits: int = 0
var last_entry: Dictionary = {}
var state_time: float = 0.0
var rod_input: float = 0.0
var reel_held: bool = false
var _reel_toggle: bool = false
var _last_fish_only: bool = false
var _pending_drag: int = 3
var _max_depth: float = 2.0

## Short slow motion on big moments. Only _process() uses it, so tick() stays
## exact; the view reads `time_scale` to slow down with it.
var allow_slow_mo: bool = true
var time_scale: float = 1.0
var _slow_t: float = 0.0
var _slow_scale: float = 1.0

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
	var raw_gear: Variant = config.get("gear", {})
	if typeof(raw_gear) == TYPE_DICTIONARY:
		gear.merge(raw_gear, true)
	var raw_perks: Variant = config.get("perks", {})
	perks = (raw_perks as Dictionary).duplicate(true) if typeof(raw_perks) == TYPE_DICTIONARY else {}
	assists = config.get("assists", {})
	crew_skill = float(config.get("crew_skill", 0.65))
	records = config.get("records", {})
	discovered = config.get("discovered", {})
	sonar_tier = int(config.get("sonar_tier", 1 if mode == "boat" else 0))
	net_helpers = maxi(0, int(config.get("net_helpers", 0)))
	title = str(config.get("title", ""))
	location = str(config.get("location", ""))
	ground = str(config.get("ground", ""))
	ice_box_tier = int(config.get("ice_box_tier", 0))
	boat_rock = float(config.get("boat_rock", config.get("rocking", 1.0)))
	winch = bool(config.get("winch", false))
	landing_bonus = float(config.get("landing_bonus", 0.0))
	live_well = bool(config.get("live_well", false))
	lights = bool(config.get("lights", false))
	night = bool(config.get("night", false))
	weather = str(config.get("weather", "fair"))
	time_of_day = str(config.get("time_of_day", "night" if night else "day"))
	var raw_clue: Variant = config.get("legend_clue", {})
	legend_clue = (raw_clue as Dictionary).duplicate(true) if typeof(raw_clue) == TYPE_DICTIONARY else {}
	var spawn_legend_id := str(config.get("spawn_legend_id", config.get("debug_legend_id", "")))
	if spawn_legend_id != "":
		gear["legend_phases"] = config.get("legend_phases", [])
	unlocked_lures.clear()
	var raw_lures: Variant = config.get("unlocked_lures", [])
	if typeof(raw_lures) == TYPE_ARRAY:
		for raw in raw_lures:
			var lure_id := str(raw)
			if lure_id != "" and not unlocked_lures.has(lure_id):
				unlocked_lures.append(lure_id)

	# M10 box: stock, wear and bait come from SimTackle. Without it, the old
	# starter/unlock set stays unlimited so tests and benchmarks still run.
	unlimited_lures = true
	tackle_stock.clear()
	tackle_wear.clear()
	_lure_counts.clear()
	bait_cut = 0
	bait_live = 0
	var raw_tackle: Variant = config.get("tackle", {})
	if typeof(raw_tackle) == TYPE_DICTIONARY and not (raw_tackle as Dictionary).is_empty():
		var box := raw_tackle as Dictionary
		unlimited_lures = false
		tackle_stock = SimModule.copy_dict(box.get("stock", {}))
		tackle_wear = SimModule.copy_dict(box.get("wear", {}))
		bait_cut = int(box.get("bait_cut", 0))
		bait_live = int(box.get("bait_live", 0))
		_lure_counts = tackle_stock.duplicate(true)

	gear["band_bonus"] = float(gear.get("band_bonus", 0.0)) + float(perks.get("band_bonus", 0.0))
	gear["reel_speed"] = float(gear.get("reel_speed", 1.6)) * float(perks.get("reel_speed", 1.0))
	gear["heavy_drain"] = float(perks.get("heavy_drain", 1.0))

	_lure_pool.clear()
	var raw_pool: Variant = config.get("lures", [])
	if typeof(raw_pool) == TYPE_ARRAY and not (raw_pool as Array).is_empty():
		for item: Variant in raw_pool:
			if typeof(item) == TYPE_DICTIONARY:
				_lure_pool.append((item as Dictionary).duplicate(true))
	else:
		for l in lures:
			var id := str(l.get("id", ""))
			if bool(l.get("starter", false)) or unlocked_lures.has(id):
				_lure_pool.append((l as Dictionary).duplicate(true))
	if _lure_pool.is_empty():
		_lure_pool.append(_fallback_lure())

	_last_fish_only = false
	result = CatchResult.new()
	play_log.begin(mode, duration)
	result.location = location if location != "" else mode
	result.season = season

	var max_depth := float(config.get("max_depth", FishingLure.BAND_BOTTOM.get(str(bands.back()), 2.0)))
	_max_depth = max_depth
	var lure_list := available_lures()
	var chosen := lure_list[0] if not lure_list.is_empty() else _fallback_lure()
	lure = _make_lure(chosen)
	lure_index = 0
	pond = FishPond.new()
	pond.setup(db, {
		"region": config.get("region", Rect2(-5.0, 9.5, 19.0, 14.0)),
		"exclusion_rect": config.get("exclusion_rect", Rect2()),
		"rod_keepout_center": config.get("rod_keepout_center", Vector2.ZERO),
		"rod_keepout_radius": float(config.get("rod_keepout_radius", 0.0)),
		"fish_count": int(config.get("fish_count", 18)),
		"max_depth": max_depth,
		"bands": bands,
		"season": season,
		"ground": ground,
		"rare_luck": float(gear.get("rare_luck", 1.0)) * float(perks.get("rare_luck", 1.0)),
		"active_lure_id": lure.id(),
		"notice_radius_mult": float(perks.get("notice_radius", 1.0)),
		"stealth": float(gear.get("stealth", 0.0)),
		"legend_clue": legend_clue,
		"spawn_legend_id": str(config.get("spawn_legend_id", config.get("debug_legend_id", ""))),
		"weather": weather,
		"time_of_day": time_of_day,
		"hot_spots": int(config.get("hot_spots", 2)),
		"weather_likes": config.get("weather_likes", {}),
		"weather_dislikes": config.get("weather_dislikes", {}),
		"ecology_size_mult": float(config.get("ecology_size_mult", 1.0)),
		"ecology_rare_mult": float(config.get("ecology_rare_mult", 1.0)),
		"absent_species": config.get("absent_species", []),
	}, _rng)
	if lure_list.is_empty():
		message.emit("Out of lures: fishing a bare %s." % str(lure.data.get("name", "spoon")), "warn")
	biter = null
	fight = null
	charging = false
	power = 0.0
	cast_quality = "good"
	lure_in_hot_spot = false
	land_hits = 0
	_slow_t = 0.0
	time_scale = 1.0
	reel_held = false
	_set_state(State.ARRIVE)


func _make_lure(p_data: Dictionary) -> FishingLure:
	var made := FishingLure.new(p_data)
	made.max_depth = _max_depth
	made.reel_speed = float(gear["reel_speed"])
	made.wear = float(tackle_wear.get(made.id(), 0.0))
	made.bait_quality = bait_quality() if made.is_bait() else ""
	return made


func _fallback_lure() -> Dictionary:
	for l in lures:
		if str(l.get("id", "")) == FALLBACK_LURE_ID:
			return (l as Dictionary).duplicate(true)
	return (lures[0] as Dictionary).duplicate(true) if not lures.is_empty() else {"id": FALLBACK_LURE_ID, "name": "Silver spoon"}


func _starter_lures() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l in lures:
		if bool(l.get("starter", false)):
			out.append(l)
	return out


## Lures with stock left, in data order, with count and wear merged for the HUD.
func available_lures() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l in _lure_pool:
		var id := str(l.get("id", ""))
		if not _lure_selectable(id):
			continue
		var entry := l.duplicate(true)
		entry["count"] = lure_count(id)
		entry["wear"] = float(tackle_wear.get(id, 0.0))
		out.append(entry)
	return out


func _lure_selectable(lure_id: String) -> bool:
	if lure_id == "bait":
		return bait_cut + bait_live > 0
	if unlimited_lures:
		return true
	return int(_lure_counts.get(lure_id, 0)) > 0


## How many of this lure the box has; -1 when the session is unlimited.
func lure_count(lure_id: String) -> int:
	if lure_id == "bait":
		return bait_cut + bait_live
	if unlimited_lures:
		return -1
	return int(_lure_counts.get(lure_id, 0))


func current_lure_count() -> int:
	return lure_count(lure.id()) if lure != null else 0


func bait_quality() -> String:
	if bait_live > 0:
		return "live"
	if bait_cut > 0:
		return "cut"
	return ""


func _take_bait() -> String:
	if bait_live > 0:
		bait_live -= 1
		return "live"
	if bait_cut > 0:
		bait_cut -= 1
		return "cut"
	return ""


## Records `count` casts of the current lure: bait is eaten, hard lures wear.
func _record_lure_use(count: int) -> void:
	if lure == null or count <= 0:
		return
	var id := lure.id()
	result.lure_uses[id] = int(result.lure_uses.get(id, 0)) + count
	if lure.is_bait():
		for _i in range(count):
			var quality := _take_bait()
			if quality == "live":
				result.bait_used_live += 1
				result.bait_kind = "live"
			elif quality == "cut":
				result.bait_used_cut += 1
				if result.bait_kind == "":
					result.bait_kind = "cut"
		lure.bait_quality = bait_quality()
	else:
		lure.wear = minf(1.0, lure.wear + float(count) * WEAR_PER_CAST)
		tackle_wear[id] = lure.wear


## Lure change is allowed between casts.
func select_lure(index: int) -> bool:
	var list := available_lures()
	if index < 0 or index >= list.size() or state not in [State.READ, State.ARRIVE]:
		return false
	lure_index = index
	lure = _make_lure(list[index])
	if pond != null:
		pond.active_lure_id = lure.id()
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


## Rod aim steadiness strips wind drift from the cast.
func _aim_wind() -> Vector2:
	return wind * (1.0 - clampf(float(gear.get("aim_steady", 0.0)), 0.0, 0.9))


func predicted_landing(p: float = -1.0) -> Vector3:
	if p < 0.0:
		return FishingCast.predicted_landing(origin, aim_target, max_range(), _aim_wind())
	return FishingCast.landing_point(origin, aim_target - origin, p, max_range(), _aim_wind())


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
	cast_quality = FishingCast.quality(p, sweet_power(), float(gear.get("aim_steady", 0.0)))
	cast_from = origin
	cast_to = FishingCast.landing_point(origin, aim_target - origin, p, max_range(), _aim_wind())
	cast_time = FishingCast.flight_time(p)
	cast_t = 0.0
	result.bait_used += 1
	_record_lure_use(1)
	cast_released.emit(cast_from, cast_to, p)
	_set_state(State.CAST)


# --- Tick -------------------------------------------------------------------

func _process(delta: float) -> void:
	time_scale = 1.0
	if _slow_t > 0.0:
		_slow_t -= delta
		time_scale = _slow_scale
	tick(delta * time_scale)


func slow_mo(seconds: float, factor: float = 0.35) -> void:
	if allow_slow_mo:
		_slow_t = seconds
		_slow_scale = factor


func _is_big_fish(a: FishAgent) -> bool:
	return a != null and (SpeciesDB.rarity_of(a.species) in ["rare", "epic", "legendary"] or a.weight_kg >= FishFight.LAST_STAND_WEIGHT)


func tick(delta: float) -> void:
	if state == State.SUMMARY:
		return
	state_time += delta
	if state != State.ARRIVE:
		remaining = maxf(0.0, remaining - delta)
		result.duration_sec = duration - remaining

	lure_in_hot_spot = state in [State.RETRIEVE, State.STRIKE] and pond.in_hot_spot(lure.pos)
	var lure_info := {
		"active": state in [State.RETRIEVE, State.STRIKE],
		"pos": lure.pos,
		"id": lure.id(),
		"style": lure.style,
		"band": lure.band(),
		"wear": lure.wear,
		"bait_quality": lure.bait_quality,
		"appeal": float(FishingCast.APPEAL[cast_quality]) * (FishPond.HOT_APPEAL if lure_in_hot_spot else 1.0),
		"reach": FishPond.HOT_REACH if lure_in_hot_spot else 1.0,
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
			"fake":
				if a == biter and state == State.RETRIEVE:
					fake_nibble.emit(a)
			"bite":
				if a == biter and state == State.RETRIEVE:
					bite_t = 0.0
					# Finesse perks widen the strike window.
					a.bite_window *= float(perks.get("strike_window", 1.0)) * bite_patience
					lure.release()
					_reel_toggle = false
					_set_state(State.STRIKE)
					bite.emit(a)
					message.emit("BITE! Strike now!", "good")


func _land_cast() -> void:
	lure.drop_at(cast_to)
	play_log.on_cast(cast_to, pond) # before the splash scatters the school
	var spooked := pond.splash(cast_to, float(FishingCast.SPLASH[cast_quality]))
	cast_landed.emit(cast_to, spooked)
	if spooked > 0 and cast_quality == "poor":
		message.emit("A hard splash! You scared off %d fish. Let go at the marker." % spooked, "warn")
	elif spooked > 0:
		message.emit("Splash! You spooked %d fish. Cast beside them, not on them." % spooked, "warn")
	elif cast_quality == "perfect":
		message.emit("Perfect cast into a hot spot!" if pond.in_hot_spot(cast_to) else "Perfect cast! It lands without a sound.", "good")
	elif pond.in_hot_spot(cast_to):
		message.emit("Right in the hot spot. They bite faster here.", "good")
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
	if _rng.randf() < float(perks.get("perfect_hook", 0.0)):
		fight.stamina = 0.7
		message.emit("Perfect hook! It starts tired.", "good")
	_reel_toggle = false
	reel_held = false
	_set_state(State.FIGHT)
	if _is_big_fish(biter):
		slow_mo(0.3)
	fish_hooked.emit(biter, fight)
	if fight.is_legendary:
		var pb := fight.consume_phase_banner()
		message.emit(pb if pb != "" else ("Legend on the line: %s!" % str(biter.species.get("name", "Legend"))), "warn")
	elif fight.stamina >= 0.99:
		message.emit("Fish on! Keep tension in the green band.", "good")


func _step_fight(delta: float) -> void:
	fight.reeling = _reel_toggle if bool(assists.get("toggle_reel", false)) else reel_held
	fight.rod = rod_input
	fight.step(delta, _rng)
	if fight.is_legendary:
		var phase_msg := fight.consume_phase_banner()
		if phase_msg != "":
			message.emit(phase_msg, "warn")
	for ev in fight.take_events():
		_on_fight_event(ev)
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
				land_hits = 0
				_set_state(State.LAND)
				landing_started.emit(land_kind)
				var taps := fight.land_taps()
				message.emit(("Tap when the marker is in the window to %s it!" % land_kind) if taps <= 1
					else "It's a strong one: %d good taps to %s it!" % [taps, land_kind], "info")
		"snap", "thrown", "fouled":
			if fight.outcome == "snap":
				result.line_snaps += 1
				slow_mo(0.25)
			result.lost_fish += 1
			fish_lost.emit(fight.outcome)
			message.emit(fight.outcome_reason, "bad")
			if fight.outcome in ["snap", "fouled"]:
				_lose_lure(fight.outcome)
			if biter != null:
				pond.remove(biter)
			biter = null
			fight = null
			_back_to_read()


func _on_fight_event(ev: Dictionary) -> void:
	fight_event.emit(ev)
	match str(ev["kind"]):
		"missed":
			if str(ev["move"]) == "shake":
				message.emit("The hook is working loose. Keep the rod still!", "warn")
		"last_stand":
			slow_mo(0.45)
			if not fight.is_legendary:
				message.emit("Last stand! It fights with all it has.", "warn")


## Taps still needed to bring the fish aboard.
func land_taps_left() -> int:
	return maxi(0, fight.land_taps() - land_hits) if fight != null else 0


## The fish whose habits matter right now: the one on the lure, or the one nearest
## to where you aim.
func clue_fish() -> FishAgent:
	match state:
		State.READ:
			return pond.nearest_to(aim_target, CLUE_AIM_RADIUS)
		State.RETRIEVE, State.STRIKE:
			return biter if biter != null else pond.keenest_follower()
	return null


## Logbook clues for that fish against the lure, depth, weather and time.
## [{id, text, ok}]; empty for a fish that isn't in the Logbook yet.
func match_clues(a: FishAgent) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if a == null or not discovered.has(a.id()):
		return out
	var sp := a.species
	var likes: Array = sp.get("lure_likes", [])
	var names: Array[String] = []
	for l in lures:
		var lid := str(l.get("id", ""))
		if likes.has(lid) or (lid == "bait" and likes.has("bait_rig")):
			names.append(str(l.get("name", lid)))
	var likes_lure := likes.has(lure.id()) or (lure.is_bait() and likes.has("bait_rig"))
	out.append({"id": "lure", "text": " or ".join(names), "ok": likes_lure})
	var style := str(sp.get("preferred_retrieve", "steady"))
	var working := state in [State.RETRIEVE, State.STRIKE]
	out.append({"id": "style", "text": str(FishingLure.STYLE_NAMES.get(style, style)), "ok": working and lure.style == style})
	out.append({"id": "depth", "text": "%s water" % a.band().capitalize(), "ok": working and lure.band() == a.band()})
	var wf := pond.weather_fit(a.id())
	if wf != 0:
		out.append({"id": "weather", "text": "Likes this weather" if wf > 0 else "Dislikes this weather", "ok": wf > 0})
	var tf := pond.time_fit(sp)
	if tf != 0:
		out.append({"id": "time", "text": "Feeds at %s" % str(sp.get("time_of_day", "any")), "ok": tf > 0})
	return out


## 0..1 marker position of the landing meter.
func land_marker() -> float:
	# Starts at the edge, so a held or double press can't land it for free.
	return 0.5 - 0.5 * cos(land_t * float(LAND_SPEED.get(land_kind, 3.0)) * (1.0 + LAND_TAP_SPEED * float(land_hits)))


func land_window() -> float:
	var w := float(LAND_WINDOW.get(land_kind, 0.15)) * pow(LAND_TAP_SHRINK, float(land_hits))
	if bool(assists.get("wide_band", false)):
		w *= 1.4
	# Strength perks and the winch help hold big fish at the rail.
	w *= float(perks.get("land_window", 1.0))
	if winch and biter != null and biter.weight_kg >= 4.0:
		w *= 1.0 + landing_bonus
	# Each deckhand at the rail adds 15% to the net/gaff window, up to +50%.
	w *= minf(1.0 + 0.15 * float(net_helpers), 1.5)
	return w


func _try_land() -> void:
	if absf(land_marker() - 0.5) <= land_window():
		land_hits += 1
		if land_taps_left() <= 0:
			_land_success()
			return
		land_t = 0.0
		land_hit.emit(land_taps_left())
		message.emit("Got a hold! %s" % ("One more!" if land_taps_left() == 1 else "%d more!" % land_taps_left()), "good")
	else:
		_land_miss()


func _land_miss() -> void:
	message.emit("Missed! It makes another run.", "warn")
	fight.extra_run()
	_set_state(State.FIGHT)


## Snaps and snags take the lure with them (PLAN §8.2). Bait was already used.
func _lose_lure(reason: String) -> void:
	if lure == null:
		return
	if lure.is_bait():
		message.emit("The bait and hook are gone.", "bad")
		return
	var id := lure.id()
	result.lures_lost += 1
	result.lost_lure_ids.append(id)
	if not unlimited_lures:
		_lure_counts[id] = maxi(0, int(_lure_counts.get(id, 0)) - 1)
	var lure_name := str(lure.data.get("name", id))
	if reason == "snap":
		message.emit("The line snapped! You lost the %s." % lure_name, "bad")
	else:
		message.emit("Snagged! You lost the %s." % lure_name, "bad")


## After a loss, switch to something the box still has; if the box is empty,
## keep fishing the free fallback spoon rather than blocking the session.
func _ensure_lure_available() -> void:
	if lure != null and _lure_selectable(lure.id()):
		return
	var list := available_lures()
	if not list.is_empty():
		lure = _make_lure(list[0])
		lure_index = 0
		if pond != null:
			pond.active_lure_id = lure.id()
		message.emit("Switched to %s." % str(list[0].get("name", "")), "info")
	else:
		lure = _make_lure(_fallback_lure())
		lure_index = 0
		if pond != null:
			pond.active_lure_id = lure.id()
		message.emit("Out of lures: fishing a bare %s." % str(lure.data.get("name", "spoon")), "warn")


func _land_success() -> void:
	var sp := biter.species
	var sp_id := str(sp.get("id", ""))
	var best := float(records.get(sp_id, 0.0))
	var info := {
		"weight_kg": biter.weight_kg,
		"handling": fight.handling(),
		"clean": fight.streak,
		"lure_id": lure.id(),
		"morph": biter.morph,
		"is_first": not discovered.has(sp_id),
		"is_record": discovered.has(sp_id) and biter.weight_kg > best,
		"is_legendary": bool(sp.get("legendary", false)),
		"ice_box_tier": ice_box_tier,
		"weather": weather,
		"night": night,
		"alive": live_well and mode == "boat",
	}
	if biter.length_cm > 0.0:
		info["length_cm"] = biter.length_cm
	if _is_big_fish(biter):
		slow_mo(0.35)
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
		_ensure_lure_available()
		_set_state(State.READ)


## Auto-fish the rest: v1 formula (expected haul x crew skill, never hand-only fish).
func auto_fish_rest() -> void:
	if state == State.SUMMARY:
		return
	var expected_count := maxi(1, int(floor((remaining / 16.0) * (0.65 + crew_skill * 0.65))))
	_record_lure_use(expected_count)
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

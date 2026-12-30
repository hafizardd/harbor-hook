class_name SimWeather
extends SimModule
## Daily weather states, deterministic multi-day forecast, wind drift and
## weather gameplay/species multipliers (PLAN §12.1, M14 #76 & #78).

const DATA_PATH := "res://data/weather.json"
const DEFAULT_STATE := "clear"
const STATE_ORDER: Array[String] = ["clear", "cloudy", "fog", "rain", "windy", "storm"]

var states: Array[Dictionary] = []
var states_by_id: Dictionary = {}
var seasonal_weights: Dictionary = {}
var ground_bias: Dictionary = {}
var species_likes: Dictionary = {}
var species_dislikes: Dictionary = {}

## Current harbor weather state id ("clear".."storm").
var current_state: String = DEFAULT_STATE
## Current wind direction (unit XZ vector, rotates gradually each day).
var wind_dir: Vector2 = Vector2(0.85, 0.52)
## Optional manual overrides keyed by absolute total_days (int -> String state_id).
var overrides: Dictionary = {}
## True on peak summer clear days that accelerate spoilage for un-upgraded cold stores.
var heat_day: bool = false


func module_id() -> String:
	return "weather"


func load_data() -> void:
	states.clear()
	states_by_id.clear()
	seasonal_weights.clear()
	ground_bias.clear()
	species_likes.clear()
	species_dislikes.clear()
	if not FileAccess.file_exists(DATA_PATH):
		push_error("SimWeather: missing %s" % DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("SimWeather: invalid JSON in %s" % DATA_PATH)
		return
	var root := parsed as Dictionary
	var raw_states: Variant = root.get("states", [])
	if typeof(raw_states) == TYPE_ARRAY:
		for item: Variant in raw_states:
			if typeof(item) == TYPE_DICTIONARY and (item as Dictionary).has("id"):
				var entry := (item as Dictionary).duplicate(true)
				states.append(entry)
				states_by_id[str(entry["id"])] = entry
	seasonal_weights = SimModule.copy_dict(root.get("seasonal_weights", {}))
	ground_bias = SimModule.copy_dict(root.get("ground_bias", {}))
	species_likes = SimModule.copy_dict(root.get("species_likes", {}))
	species_dislikes = SimModule.copy_dict(root.get("species_dislikes", {}))
	_sync_from_calendar()


func _sync_from_calendar() -> void:
	var s := sim()
	var day := s.calendar.total_days if s != null else 0
	current_state = state_for_day(day)
	wind_dir = _wind_dir_for_day(day)
	heat_day = _compute_heat_day(day, current_state)


func get_state_info(state_id: String = "") -> Dictionary:
	var sid := current_state if state_id == "" else state_id
	if not states_by_id.has(sid):
		sid = DEFAULT_STATE
	if not states_by_id.has(sid):
		return {"id": DEFAULT_STATE, "name": "Clear", "icon": "weather_clear", "wind_speed": 0.45}
	return SimModule.copy_dict(states_by_id[sid])


func get_state_name(state_id: String = "") -> String:
	return str(get_state_info(state_id).get("name", "Clear"))


func get_state_icon(state_id: String = "") -> String:
	return str(get_state_info(state_id).get("icon", "weather_clear"))


## Deterministic weather roll for any absolute total_days, so forecasts match reality.
func state_for_day(abs_day: int, ground_id: String = "") -> String:
	if overrides.has(abs_day):
		var forced := str(overrides[abs_day])
		if states_by_id.has(forced):
			return forced
	if abs_day <= 0:
		# Opening day of a new career is always fair Nordic weather.
		return "clear"
	var season := _season_for_abs_day(abs_day)
	var base: Dictionary = seasonal_weights.get(season, {}) as Dictionary
	if base.is_empty():
		return DEFAULT_STATE
	var bias: Dictionary = ground_bias.get(ground_id, {}) as Dictionary
	var storm_mult := float(bias.get("storm_mult", 1.0)) if ground_id != "" else 1.0
	var fog_mult := float(bias.get("fog_mult", 1.0)) if ground_id != "" else 1.0

	var s := sim()
	var seed_val := int(s.rng.seed) if s != null else 2026
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val * 31 + abs_day * 7919 + 1337
	# First roll harbor base weather deterministically.
	var harbor_state := _weighted_pick(base, rng, s.difficulty.factor("storms") if s != null else 1.0, 1.0)
	if s != null and harbor_state in ["storm", "rain", "fog"] and s.events.is_festival_date(season, (abs_day % SimCalendar.DAYS_PER_SEASON) + 1):
		harbor_state = "cloudy" # the town holds its festivals out of doors
	if ground_id == "":
		return harbor_state
	# Offshore grounds can escalate rough days based on their storm/fog bias.
	var g_rng := RandomNumberGenerator.new()
	g_rng.seed = seed_val * 31 + abs_day * 7919 + ground_id.hash()
	if harbor_state == "storm":
		return "storm" if (storm_mult >= 1.0 or g_rng.randf() < storm_mult) else "windy"
	if harbor_state == "windy" and storm_mult > 1.25 and g_rng.randf() < (storm_mult - 1.0) * 0.35:
		return "storm"
	if harbor_state == "rain" and storm_mult > 1.3 and g_rng.randf() < (storm_mult - 1.0) * 0.22:
		return "storm"
	if harbor_state == "cloudy" and fog_mult > 1.15 and g_rng.randf() < (fog_mult - 1.0) * 0.45:
		return "fog"
	return harbor_state


func _weighted_pick(weights: Dictionary, rng: RandomNumberGenerator, storm_mult: float, fog_mult: float) -> String:
	var total := 0.0
	var adjusted: Dictionary = {}
	for sid: String in STATE_ORDER:
		var w := maxf(0.0, float(weights.get(sid, 0.0)))
		if sid == "storm":
			w *= storm_mult
		elif sid == "fog":
			w *= fog_mult
		adjusted[sid] = w
		total += w
	if total <= 0.0:
		return DEFAULT_STATE
	var roll := rng.randf() * total
	for sid: String in STATE_ORDER:
		roll -= float(adjusted[sid])
		if roll <= 0.0:
			return sid
	return DEFAULT_STATE


func _season_for_abs_day(abs_day: int) -> String:
	var idx := int(floor(float(maxi(0, abs_day)) / float(SimCalendar.DAYS_PER_SEASON))) % SimCalendar.SEASONS.size()
	return SimCalendar.SEASONS[idx]


func _wind_dir_for_day(abs_day: int) -> Vector2:
	var s := sim()
	var seed_val := int(s.rng.seed) if s != null else 2026
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val * 17 + abs_day * 1009 + 41
	var angle := rng.randf_range(-PI * 0.75, PI * 0.75)
	return Vector2(cos(angle), sin(angle)).normalized()


func _compute_heat_day(abs_day: int, state_id: String) -> bool:
	if state_id != "clear":
		return false
	if _season_for_abs_day(abs_day) != "summer":
		return false
	return (abs_day % 2) == 0


## Forces weather on a specific absolute day (default: today). Updates visuals on next apply.
func set_override(abs_day: int, state_id: String) -> bool:
	if not states_by_id.has(state_id):
		return false
	overrides[abs_day] = state_id
	var s := sim()
	if s != null and abs_day == s.calendar.total_days:
		current_state = state_id
		heat_day = _compute_heat_day(abs_day, current_state)
		s.weather_changed.emit(get_state_info(current_state))
	return true


func clear_override(abs_day: int) -> void:
	overrides.erase(abs_day)
	var s := sim()
	if s != null and abs_day == s.calendar.total_days:
		_sync_from_calendar()
		s.weather_changed.emit(get_state_info(current_state))


## Forecast window: 1 day (radio), 2 (lighthouse or Old Ebbe 3★), 3 (clerk Forecaster perk or both).
func get_forecast_days() -> int:
	var days := 1
	var s := sim()
	if s != null:
		if s.town != null:
			days = maxi(days, s.town.get_forecast_days())
		if s.home.crew != null:
			var fx := s.home.crew.harbor_perk_effects()
			var perk_days := int(fx.get("forecast_days", 0))
			if perk_days > 0:
				days = maxi(days, perk_days)
	return clampi(days, 1, 3)


func get_forecast(days: int = -1, ground_id: String = "") -> Array[Dictionary]:
	var count := get_forecast_days() if days < 0 else clampi(days, 1, 7)
	var s := sim()
	var today := s.calendar.total_days if s != null else 0
	var out: Array[Dictionary] = []
	for offset in range(1, count + 1):
		var abs_day := today + offset
		var sid := state_for_day(abs_day, ground_id)
		var info := get_state_info(sid)
		out.append({
			"day_offset": offset,
			"total_days": abs_day,
			"state": sid,
			"name": str(info.get("name", sid.capitalize())),
			"icon": str(info.get("icon", "weather_clear")),
			"description": str(info.get("description", "")),
			"wind_speed": float(info.get("wind_speed", 0.5)),
			"wind_vec": _wind_dir_for_day(abs_day) * float(info.get("wind_speed", 0.5)),
			"is_storm": sid == "storm",
		})
	return out


func get_ground_weather(ground_id: String, day_offset: int = 0) -> Dictionary:
	var s := sim()
	var abs_day := (s.calendar.total_days if s != null else 0) + day_offset
	var sid := state_for_day(abs_day, ground_id)
	var info := get_state_info(sid)
	info["state"] = sid
	info["day_offset"] = day_offset
	info["total_days"] = abs_day
	info["is_storm"] = sid == "storm"
	return info


func get_wind_vector(day_offset: int = 0) -> Vector2:
	var s := sim()
	var abs_day := (s.calendar.total_days if s != null else 0) + day_offset
	var sid := state_for_day(abs_day)
	var speed := float(get_state_info(sid).get("wind_speed", 0.5))
	return _wind_dir_for_day(abs_day) * speed


func get_rocking_mult(state_id: String = "") -> float:
	return float(get_state_info(state_id).get("rocking_mult", 1.0))


func get_day_length_mult(state_id: String = "") -> float:
	return float(get_state_info(state_id).get("day_length_mult", 1.0))


func get_storm_risk_mult(state_id: String = "") -> float:
	var s := sim()
	return float(get_state_info(state_id).get("storm_risk_mult", 1.0)) * (s.difficulty.factor("storms") if s != null else 1.0)


func get_visitor_mult(state_id: String = "") -> float:
	return float(get_state_info(state_id).get("visitor_mult", 1.0))


func is_heat_day() -> bool:
	return heat_day


## Returns "storm", "heatwave", or current state name for CatchResult.hand_grade().
func catch_weather_tag() -> String:
	if current_state == "storm":
		return "storm"
	if heat_day:
		return "heatwave"
	return current_state


## Spawn/bite multiplier for a species in the given weather state (1.0 = neutral).
func species_activity_mult(species_id: String, state_id: String = "") -> float:
	var sid := current_state if state_id == "" else state_id
	var likes: Variant = species_likes.get(species_id, [])
	if typeof(likes) == TYPE_ARRAY and (likes as Array).has(sid):
		return 1.45
	var dislikes: Variant = species_dislikes.get(species_id, [])
	if typeof(dislikes) == TYPE_ARRAY and (dislikes as Array).has(sid):
		return 0.55
	return 1.0


## Short human-readable summary of today's weather for trip reports & tooltips.
func summary_line(state_id: String = "") -> String:
	var sid := current_state if state_id == "" else state_id
	var info := get_state_info(sid)
	var tag := str(info.get("name", "Clear"))
	if heat_day and state_id == "":
		return Loc.f("%s (heatwave: unchilled fish spoils faster)", tag)
	return Loc.f("%s: %s", [tag, str(info.get("description", ""))])


func tick_day() -> void:
	var s := sim()
	if s == null:
		return
	var prev := current_state
	var day := s.calendar.total_days
	current_state = state_for_day(day)
	wind_dir = _wind_dir_for_day(day)
	heat_day = _compute_heat_day(day, current_state)
	# Trim stale past overrides so saves stay tiny.
	for k: Variant in overrides.keys():
		if int(k) < day - 2:
			overrides.erase(k)
	if prev != current_state or overrides.has(day):
		s.weather_changed.emit(get_state_info(current_state))


func to_dict() -> Dictionary:
	var ov_out := {}
	for k: Variant in overrides.keys():
		ov_out[str(k)] = str(overrides[k])
	return {
		"current_state": current_state,
		"wind_dir": [wind_dir.x, wind_dir.y],
		"heat_day": heat_day,
		"overrides": ov_out,
	}


func from_dict(data: Dictionary) -> void:
	overrides.clear()
	var raw_ov: Variant = data.get("overrides", {})
	if typeof(raw_ov) == TYPE_DICTIONARY:
		for k: Variant in (raw_ov as Dictionary).keys():
			var day_i := str(k).to_int()
			var st := str((raw_ov as Dictionary)[k])
			if states_by_id.has(st):
				overrides[day_i] = st
	var saved_state := str(data.get("current_state", ""))
	if saved_state != "" and states_by_id.has(saved_state):
		current_state = saved_state
		heat_day = bool(data.get("heat_day", _compute_heat_day(sim().calendar.total_days if sim() != null else 0, current_state)))
	else:
		_sync_from_calendar()
	var raw_wd: Variant = data.get("wind_dir", [])
	if typeof(raw_wd) == TYPE_ARRAY and (raw_wd as Array).size() >= 2:
		var v := Vector2(float((raw_wd as Array)[0]), float((raw_wd as Array)[1]))
		if v.length_squared() > 0.001:
			wind_dir = v.normalized()

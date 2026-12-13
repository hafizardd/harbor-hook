class_name FishingPlayLog
extends RefCounted
## Local play log for the M8 playtest gate (#31) and the clue check (#23).
## One JSON line per fishing day goes to user://playtest/fishing_log.jsonl. It
## never leaves the machine. On web the whole log is also copied to
## `window.harborPlayLog` so a tester can paste it from the browser console.
## Read it with tools/playtest_report.gd.

const LOG_PATH := "user://playtest/fishing_log.jsonl"
## Clues a cast counts as "toward": within these distances (m) of the landing.
const BIRD_RADIUS := 3.5
const RIPPLE_RADIUS := 3.0
const SHADOW_RADIUS := 2.5
const SHADOW_MAX_DEPTH := 2.0
const CLUES := ["birds", "ripples", "shadow"]

var mode: String = ""
var day_length: float = 0.0
var casts: Array[String] = [] # clue kind per cast, in order
var catch_times: Array[float] = [] # seconds into the day of each landed fish
var strikes: int = 0
var strike_hits: int = 0
var played: float = 0.0
var auto_fished: bool = false


func begin(p_mode: String, p_day_length: float) -> void:
	mode = p_mode
	day_length = p_day_length
	casts.clear()
	catch_times.clear()
	strikes = 0
	strike_hits = 0
	played = 0.0
	auto_fished = false


## What the player could have aimed at: the strongest clue near the landing.
static func clue_at(pos: Vector3, pond: FishPond) -> String:
	var flat := Vector2(pos.x, pos.z)
	var best := "none"
	for cl in pond.clue_points():
		var cp: Vector3 = cl["pos"]
		var d := flat.distance_to(Vector2(cp.x, cp.z))
		if bool(cl["birds"]) and d <= BIRD_RADIUS:
			return "birds"
		if bool(cl["ripples"]) and d <= RIPPLE_RADIUS:
			best = "ripples"
	if best != "none":
		return best
	for a in pond.agents:
		if a.state == FishAgent.State.GONE or -a.pos.y > SHADOW_MAX_DEPTH:
			continue
		if flat.distance_to(Vector2(a.pos.x, a.pos.z)) <= SHADOW_RADIUS:
			return "shadow"
	return "none"


func on_cast(pos: Vector3, pond: FishPond) -> void:
	casts.append(clue_at(pos, pond))


func on_landed(elapsed: float) -> void:
	catch_times.append(snappedf(elapsed, 0.1))


func on_finish(elapsed: float, result: CatchResult) -> void:
	played = snappedf(elapsed, 0.1)
	auto_fished = result != null and result.auto_fished
	if result != null:
		strikes = result.strike_log.size()
		strike_hits = result.strike_log.filter(func(t: float) -> bool: return t >= 0.0).size()


func to_dict() -> Dictionary:
	return {
		"v": 1,
		"time": Time.get_datetime_string_from_system(true),
		"mode": mode,
		"day_length": day_length,
		"played_s": played,
		"auto_fished": auto_fished,
		"casts": casts.duplicate(),
		"catch_times": catch_times.duplicate(),
		"strikes": strikes,
		"strike_hits": strike_hits,
	}


## Appends one day to the log file. Returns false if it could not be written.
static func append(entry: Dictionary, path: String = LOG_PATH) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if f == null:
		return false
	f.seek_end()
	f.store_line(JSON.stringify(entry))
	f.close()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.harborPlayLog = %s;" % JSON.stringify(FileAccess.get_file_as_string(path)), true)
	return true


static func read(path: String = LOG_PATH) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(path):
		return out
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var v: Variant = JSON.parse_string(line)
		if v is Dictionary:
			out.append(v)
	return out


## Gate numbers over days in play order: time to first catch and fish landed
## within the first `window_s` seconds of hand fishing, plus clue shares.
static func summarize(days: Array[Dictionary], window_s: float = 300.0) -> Dictionary:
	var clock := 0.0
	var first_catch := -1.0
	var in_window := 0
	var casts := 0
	var clue_casts := 0
	var first_casts := 0
	var first_clue := 0
	var landed := 0
	for d in days:
		var dc: Array = d.get("casts", [])
		for i in dc.size():
			casts += 1
			if str(dc[i]) in CLUES:
				clue_casts += 1
		if not dc.is_empty():
			first_casts += 1
			if str(dc[0]) in CLUES:
				first_clue += 1
		for t in d.get("catch_times", []):
			var at := clock + float(t)
			landed += 1
			if first_catch < 0.0:
				first_catch = at
			if at <= window_s:
				in_window += 1
		clock += float(d.get("played_s", 0.0))
	return {
		"days": days.size(),
		"played_s": snappedf(clock, 0.1),
		"landed": landed,
		"first_catch_s": snappedf(first_catch, 0.1),
		"landed_in_window": in_window,
		"window_s": window_s,
		"casts": casts,
		"clue_cast_share": snappedf(float(clue_casts) / maxf(casts, 1), 0.01),
		"first_cast_clue_share": snappedf(float(first_clue) / maxf(first_casts, 1), 0.01),
	}

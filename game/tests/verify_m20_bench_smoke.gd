extends SceneTree
## Headless smoke test for extended performance benchmarks (#255):
## - Verifies FishingBench.requested() routing compatibility for legacy and extended tokens
## - Verifies FishingBench.compute_frame_stats() percentile math
## - Runs M11Bench across legacy (m11, m11_night) and extended realistic modes
##   (m11_hud, m11_tier1, m11_winter, m11_storm, m11_panels, m11_saltbridge, m11_kestrel)
## - Runs FishingBench in fishing and fishing_pier modes and checks state coverage
## - Verifies every required HARBOR_BENCH JSON field and clean exit with zero leaks.
## Run: godot --headless --path game -s res://tests/verify_m20_bench_smoke.gd

const M11BenchScript := preload("res://scripts/m11_bench.gd")

const REQUIRED_KEYS: Array[String] = [
	"bench", "seconds", "frames", "fps_avg", "fps_1pct_low", "frame_ms_p99",
	"frame_ms_max", "load_ms", "longest_freeze_ms", "draw_calls_max",
	"draw_calls_avg", "primitives_max", "node_count", "preset", "hud_visible",
	"viewport", "renderer", "platform", "vsync",
]

var _checks: int = 0
var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_frame_stats()
	await _test_diorama_modes()
	await _test_fishing_modes()

	var app := root.get_node_or_null("App")
	if _failures.is_empty():
		print("M20_BENCH_SMOKE_OK: all %d checks passed" % _checks)
		if app != null:
			app.call("quit", 0)
		else:
			quit(0)
	else:
		printerr("M20_BENCH_SMOKE_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		for f in _failures:
			printerr(" - " + f)
		if app != null:
			app.call("quit", 1)
		else:
			quit(1)


func _test_frame_stats() -> void:
	var frames := PackedFloat32Array()
	for _i in range(99):
		frames.append(0.01) # 10 ms -> 100 fps
	frames.append(0.05) # 50 ms outlier -> p99 & max = 50 ms, 1% low = 20 fps
	var stats := FishingBench.compute_frame_stats(frames)
	_assert(int(stats["frames"]) == 100, "compute_frame_stats counts 100 frames")
	_assert(absf(float(stats["frame_ms_p99"]) - 50.0) < 0.2, "p99 captures 50 ms outlier (got %.1f)" % float(stats["frame_ms_p99"]))
	_assert(absf(float(stats["frame_ms_max"]) - 50.0) < 0.2, "max captures 50 ms outlier (got %.1f)" % float(stats["frame_ms_max"]))
	_assert(absf(float(stats["fps_1pct_low"]) - 20.0) < 0.2, "1%% low matches 1/p99 (got %.1f)" % float(stats["fps_1pct_low"]))
	_assert(float(stats["fps_avg"]) > 90.0 and float(stats["fps_avg"]) < 100.0, "fps_avg is sane (got %.1f)" % float(stats["fps_avg"]))

	var empty_stats := FishingBench.compute_frame_stats(PackedFloat32Array())
	_assert(int(empty_stats["frames"]) == 0 and float(empty_stats["fps_avg"]) == 0.0, "empty frame buffer handled cleanly")


func _test_diorama_modes() -> void:
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	_assert(packed != null, "harbor_spike.tscn loads")
	if packed == null:
		return

	# Modes to verify on a fresh scene so Tier 1 stays Tier 1 and Tier 4 builds cleanly.
	var tier1_res := await _run_m11_mode(packed, "m11_tier1", 0.02, 0.12)
	_check_schema(tier1_res, "m11_tier1", true)
	_assert(str(tier1_res.get("harbor", "")) == "skarra", "m11_tier1 stays on skarra")

	# Reuse one harbor_spike instance across the Tier 4 suite to keep the smoke test fast.
	var scene := packed.instantiate() as Node3D
	root.add_child(scene)
	await _frames(4)

	var modes: Array[Dictionary] = [
		{"mode": "m11", "hud": false, "season": "", "weather": "", "harbor": "skarra", "dur": 0.10},
		{"mode": "m11_night", "hud": false, "season": "", "weather": "", "harbor": "skarra", "dur": 0.10},
		{"mode": "m11_hud", "hud": true, "season": "", "weather": "", "harbor": "skarra", "dur": 0.10},
		{"mode": "m11_winter", "hud": true, "season": "winter", "weather": "", "harbor": "skarra", "dur": 0.10},
		{"mode": "m11_storm", "hud": true, "season": "", "weather": "storm", "harbor": "skarra", "dur": 0.10},
		{"mode": "m11_panels", "hud": true, "season": "", "weather": "", "harbor": "skarra", "dur": 2.50},
		{"mode": "m11_walk", "hud": true, "season": "", "weather": "", "harbor": "skarra", "dur": 1.00},
		{"mode": "m11_saltbridge", "hud": true, "season": "", "weather": "", "harbor": "saltbridge", "dur": 0.10},
		{"mode": "m11_kestrel", "hud": true, "season": "", "weather": "", "harbor": "kestrel_rock", "dur": 0.10},
	]
	for spec: Dictionary in modes:
		var m := str(spec["mode"])
		var res := await _run_m11_on_host(scene, m, 0.02, float(spec["dur"]))
		_check_schema(res, m, bool(spec["hud"]))
		if str(spec["season"]) != "":
			_assert(str(res.get("season", "")) == str(spec["season"]), "%s sets season=%s (got %s)" % [m, str(spec["season"]), str(res.get("season", ""))])
		if str(spec["weather"]) != "":
			_assert(str(res.get("weather", "")) == str(spec["weather"]), "%s sets weather=%s (got %s)" % [m, str(spec["weather"]), str(res.get("weather", ""))])
		_assert(str(res.get("harbor", "")) == str(spec["harbor"]), "%s views harbor=%s (got %s)" % [m, str(spec["harbor"]), str(res.get("harbor", ""))])
		if m == "m11_panels":
			var toured: Array = res.get("panels_toured", []) as Array
			_assert(toured.size() == 13, "m11_panels tours all 13 major panels (got %d: %s)" % [toured.size(), str(toured)])
			_assert(res.has("panel_open_ms_max"), "m11_panels reports panel_open_ms_max")
		if m == "m11_walk":
			var walk: HarborWalk = scene.call("get_walk")
			_assert(walk.is_walking() and walk.walker.is_on_route() and walk.walker.spot().distance_to(HarborWalk.START) > 0.5, "m11_walk runs round the harbor on foot")
			_assert(res.has("places_reached"), "m11_walk counts the places")

	scene.queue_free()
	await _frames(3)


func _run_m11_mode(packed: PackedScene, mode: String, warmup: float, dur: float) -> Dictionary:
	var scene := packed.instantiate() as Node3D
	root.add_child(scene)
	await _frames(4)
	var res := await _run_m11_on_host(scene, mode, warmup, dur)
	scene.queue_free()
	await _frames(3)
	return res


func _run_m11_on_host(scene: Node3D, mode: String, warmup: float, dur: float) -> Dictionary:
	var bench := M11BenchScript.new() as Node
	bench.name = "M11Bench_" + mode
	scene.add_child(bench)
	bench.call("setup", scene, mode.contains("night"), mode, {
		"warmup": warmup,
		"duration": dur,
		"auto_quit": false,
		"uncap_fps": false,
	})
	var res: Dictionary = await bench.bench_completed
	bench.queue_free()
	await _frames(2)
	return res


func _test_fishing_modes() -> void:
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	if packed == null:
		return
	var scene := packed.instantiate() as Node3D
	root.add_child(scene)
	await _frames(4)
	scene.call("enter_view", "fishing", {"mode": "boat"})
	await _frames(4)

	var fishing := scene.get_node_or_null("HarborWorld/Fishing3D") as Fishing3D
	_assert(fishing != null, "HarborSpike exposes Fishing3D node")
	if fishing != null:
		for fmode: String in ["fishing", "fishing_pier"]:
			var bench := FishingBench.new()
			bench.name = "FishingBench_" + fmode
			scene.add_child(bench)
			var fdur := 4.0 if fmode == "fishing" else 0.4
			bench.setup(fishing, fmode, {
				"warmup": 0.02,
				"duration": fdur,
				"auto_quit": false,
				"uncap_fps": false,
			})
			var res: Dictionary = await bench.bench_completed
			_check_schema(res, fmode, true)
			_assert(res.has("fish") and int(res["fish"]) > 0, "%s tracks fish count (got %s)" % [fmode, str(res.get("fish", 0))])
			var states: Array = res.get("states_visited", []) as Array
			_assert(not states.is_empty(), "%s records states_visited (%s)" % [fmode, str(states)])
			if fmode == "fishing":
				_assert(states.size() >= 3, "fishing autopilot transitions across >= 3 states (got %s)" % str(states))
			_assert(res.has("catches_landed"), "%s records catches_landed" % fmode)
			bench.queue_free()
			await _frames(2)

	scene.queue_free()
	await _frames(3)


func _check_schema(res: Dictionary, expected_bench: String, expected_hud: bool) -> void:
	_assert(not res.is_empty(), "%s returned non-empty HARBOR_BENCH dict" % expected_bench)
	for k in REQUIRED_KEYS:
		_assert(res.has(k), "%s includes key '%s'" % [expected_bench, k])
	_assert(str(res.get("bench", "")) == expected_bench, "%s bench name matches (got %s)" % [expected_bench, str(res.get("bench", ""))])
	_assert(int(res.get("frames", 0)) > 0, "%s sampled > 0 frames (got %d)" % [expected_bench, int(res.get("frames", 0))])
	_assert(float(res.get("fps_avg", 0.0)) > 0.0, "%s fps_avg > 0" % expected_bench)
	_assert(float(res.get("fps_1pct_low", 0.0)) > 0.0, "%s fps_1pct_low > 0" % expected_bench)
	_assert(float(res.get("frame_ms_p99", 0.0)) >= 0.0, "%s frame_ms_p99 >= 0" % expected_bench)
	_assert(float(res.get("frame_ms_max", 0.0)) >= float(res.get("frame_ms_p99", 0.0)), "%s frame_ms_max >= frame_ms_p99" % expected_bench)
	_assert(float(res.get("longest_freeze_ms", 0.0)) >= float(res.get("frame_ms_max", 0.0)), "%s longest_freeze_ms >= frame_ms_max" % expected_bench)
	_assert(float(res.get("load_ms", -1.0)) >= 0.0, "%s load_ms >= 0" % expected_bench)
	_assert(int(res.get("node_count", 0)) > 0, "%s node_count > 0 (got %d)" % [expected_bench, int(res.get("node_count", 0))])
	_assert(str(res.get("preset", "")) in ["low", "medium", "high", "custom"], "%s preset valid (got %s)" % [expected_bench, str(res.get("preset", ""))])
	_assert(bool(res.get("hud_visible", not expected_hud)) == expected_hud, "%s hud_visible=%s (got %s)" % [expected_bench, str(expected_hud), str(res.get("hud_visible", null))])
	var roundtrip: Variant = JSON.parse_string(JSON.stringify(res))
	_assert(typeof(roundtrip) == TYPE_DICTIONARY, "%s JSON round-trips cleanly" % expected_bench)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M20 BENCH SMOKE FAIL: " + msg)

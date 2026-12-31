class_name FishingBench
extends Node
## Performance benchmark for the 3D fishing view (#18 web gate, #255 extended suite).
##
## Start with `index.html?bench=fishing` on web, or `-- --bench=fishing` on desktop.
## Extended fishing modes:
## - `fishing`         default boat day (backward-compatible)
## - `fishing_pier`    pier spot day
## - `fishing_deep`    outer/deep ground ("the_deep") with richer backdrop
## - `fishing_hud_off` boat day with FishingHUD hidden (3D-only comparison)
##
## Optional overrides (desktop `--bench-...=` or web `?bench_...=`):
## - `bench-warmup`    warmup seconds (default 3.0)
## - `bench-duration`  sampling seconds (default 20.0)
## - `bench-preset`    graphics preset override (`low`, `medium`, `high`; non-persistent)
##
## After warmup + duration seconds, emits `bench_completed`, prints one
## `HARBOR_BENCH {json}` line, sets `window.harborBench` on web, and quits
## through App.quit() on desktop.

signal bench_completed(result: Dictionary)

const WARMUP := 3.0
const DURATION := 20.0
const STATE_NAMES: Array[String] = ["ARRIVE", "READ", "CAST", "RETRIEVE", "STRIKE", "FIGHT", "RESULT", "SUMMARY"]

var fishing: Fishing3D
var last_result: Dictionary = {}

var _mode: String = "fishing"
var _warmup: float = WARMUP
var _duration: float = DURATION
var _auto_quit: bool = true
var _preset: String = "high"
var _load_ms: float = 0.0
var _t: float = 0.0
var _frames: PackedFloat32Array = PackedFloat32Array()
var _max_draw_calls: int = 0
var _draw_calls_sum: int = 0
var _primitives_max: int = 0
var _longest_freeze_ms: float = 0.0
var _freeze_at: String = "" # what went on in the longest freeze
var _last_tick_usec: int = 0
var _max_fish: int = 0
var _phase_t: float = 0.0
var _prev_state: int = -1
var _states_visited: Array[String] = []
var _catches_landed: int = 0
var _done: bool = false
var _label: Label


## Exact requested benchmark token (URL ?bench=... on web, --bench=... on desktop).
static func requested_raw() -> String:
	if OS.has_feature("web"):
		var v: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('bench') || ''", true)
		return str(v) if v != null else ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bench="):
			return arg.trim_prefix("--bench=")
	return ""


## Normalized benchmark router target for main_menu.gd / harbor_spike.gd:
## "" | "fishing" | "m11" | "m11_night" (so extended modes like m11_hud, m11_winter,
## m11_panels, fishing_pier route cleanly through HarborSpike without changes there).
static func requested() -> String:
	var raw := requested_raw()
	if raw == "":
		return ""
	if raw == "fishing" or raw.begins_with("fishing_"):
		return "fishing"
	if raw == "m11_night" or (raw.begins_with("m11_") and raw.contains("night")):
		return "m11_night"
	if raw == "m11" or raw.begins_with("m11_"):
		return "m11"
	return raw


## Reads an optional benchmark argument (`--<key>=<val>` on desktop, `?<key>=<val>` on web).
static func arg_value(key: String, fallback: String = "") -> String:
	if OS.has_feature("web"):
		var under := key.replace("-", "_")
		var expr := "(function(){var p=new URLSearchParams(window.location.search);return p.get('%s')||p.get('%s')||'';})()" % [key, under]
		var v: Variant = JavaScriptBridge.eval(expr, true)
		var s := str(v) if v != null else ""
		return s if s != "" else fallback
	var prefix := "--" + key + "="
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback


## Applies a non-persistent graphics preset override when requested, and returns the active preset name.
static func apply_preset_override(tree: SceneTree, preset_override: String = "") -> String:
	var settings := tree.root.get_node_or_null("Settings")
	var want := preset_override if preset_override != "" else arg_value("bench-preset", "")
	if want != "" and settings != null and settings.has_method("apply_graphics_preset"):
		settings.call("apply_graphics_preset", want.to_lower(), false)
	if settings != null and settings.has_method("get_effects_quality"):
		return str(settings.call("get_effects_quality"))
	return "high"


## Shared frame-time statistics for HARBOR_BENCH JSON payloads.
static func compute_frame_stats(frames: PackedFloat32Array) -> Dictionary:
	var n := frames.size()
	if n == 0:
		return {
			"seconds": 0.0,
			"frames": 0,
			"fps_avg": 0.0,
			"fps_1pct_low": 0.0,
			"frame_ms_p99": 0.0,
			"frame_ms_max": 0.0,
		}
	var sorted := frames.duplicate()
	sorted.sort()
	var total := 0.0
	for d in frames:
		total += d
	var p99_s: float = sorted[clampi(int(float(n) * 0.99), 0, n - 1)]
	var max_s: float = sorted[n - 1]
	return {
		"seconds": snappedf(total, 0.01),
		"frames": n,
		"fps_avg": snappedf(float(n) / maxf(total, 0.001), 0.1),
		"fps_1pct_low": snappedf(1.0 / maxf(p99_s, 0.0001), 0.1),
		"frame_ms_p99": snappedf(p99_s * 1000.0, 0.1),
		"frame_ms_max": snappedf(max_s * 1000.0, 0.1),
	}


func setup(p_fishing: Fishing3D, mode_override: String = "", options: Dictionary = {}) -> void:
	var setup_t0 := Time.get_ticks_msec()
	fishing = p_fishing
	var raw := requested_raw()
	if mode_override != "":
		_mode = mode_override
	elif raw == "fishing" or raw.begins_with("fishing_"):
		_mode = raw
	else:
		_mode = "fishing"

	_warmup = float(options.get("warmup", float(arg_value("bench-warmup", str(WARMUP)))))
	_duration = float(options.get("duration", float(arg_value("bench-duration", str(DURATION)))))
	_auto_quit = bool(options.get("auto_quit", not OS.has_feature("web")))
	_preset = apply_preset_override(get_tree(), str(options.get("preset", "")))

	fishing.play_log_path = "" # bench days are not play data
	if _mode == "fishing_pier" or _mode == "fishing_deep":
		fishing.begin(_session_config())
	if fishing.hud_layer != null:
		fishing.hud_layer.visible = _mode != "fishing_hud_off"

	if not OS.has_feature("web") and bool(options.get("uncap_fps", true)):
		# Desktop: uncapped, to show headroom over 60. (Browsers always pace to the display.)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0

	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_label = Label.new()
	_label.visible = false # hidden while sampling so its 2D pass does not skew draw_calls_max
	_label.position = Vector2(16, 120)
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", Color(1, 1, 0.6))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(_label)

	var now_ms := Time.get_ticks_msec()
	_load_ms = snappedf(float(now_ms if raw != "" else (now_ms - setup_t0)), 0.1)
	_last_tick_usec = Time.get_ticks_usec()
	_record_state(int(fishing.controller.state))


func _session_config() -> Dictionary:
	if _mode == "fishing_pier":
		return {"mode": "pier", "spot": "pier", "bands": ["shallow"]}
	if _mode == "fishing_deep":
		return {"mode": "boat", "spot": "boat", "ground": "the_deep", "bands": ["shallow", "mid", "deep"]}
	return {"mode": "boat", "spot": "boat", "bands": ["shallow", "mid"]}


func _record_state(st: int) -> void:
	if st == _prev_state:
		return
	_prev_state = st
	_phase_t = 0.0
	var sname := STATE_NAMES[st] if st >= 0 and st < STATE_NAMES.size() else str(st)
	if not _states_visited.has(sname):
		_states_visited.append(sname)
	if st == int(FishingController.State.RESULT):
		_catches_landed += 1


func _process(delta: float) -> void:
	if fishing == null or _done:
		return
	var now_usec := Time.get_ticks_usec()
	_t += delta
	if _t <= _warmup:
		_last_tick_usec = now_usec
		_drive(delta)
		return
	if _last_tick_usec > 0:
		var wall_ms := float(now_usec - _last_tick_usec) / 1000.0
		if wall_ms > _longest_freeze_ms:
			_longest_freeze_ms = wall_ms
			_freeze_at = "%s +%.2fs, %.1fs in" % [STATE_NAMES[_prev_state] if _prev_state >= 0 else "", _phase_t, _t]
	_last_tick_usec = now_usec

	_drive(delta)
	_frames.append(delta)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	_max_draw_calls = maxi(_max_draw_calls, draws)
	_draw_calls_sum += draws
	_primitives_max = maxi(_primitives_max, prims)
	_max_fish = maxi(_max_fish, fishing.controller.pond.agents.size())
	if _t >= _warmup + _duration:
		_report()


## Autopilot: plays the loop like a decent player so every phase gets rendered.
func _drive(delta: float) -> void:
	var c := fishing.controller
	var S := FishingController.State
	_record_state(int(c.state))
	_phase_t += delta
	match c.state:
		S.READ:
			if not c.charging and _phase_t > 0.5 and not c.pond.agents.is_empty():
				var a: FishAgent = c.pond.agents[randi() % c.pond.agents.size()]
				c.set_aim_target(Vector3(a.pos.x + 1.2, 0.0, a.pos.z))
				c.primary_pressed()
			elif c.charging and c.power >= c.sweet_power():
				c.primary_released()
				_phase_t = 0.0
		S.RETRIEVE:
			c.reel_held = false
			if _phase_t > 0.8 and c.biter == null:
				for a in c.pond.agents:
					if a.state != FishAgent.State.FLEE:
						c.lure.pos.y = -a.home_depth
						a.pos = c.lure.pos + Vector3(0.3, 0, 0.3)
						a.interest = 1.0
						a.set_state(FishAgent.State.FOLLOW)
						break
				_phase_t = 0.0
		S.STRIKE:
			c.primary_pressed()
			c.primary_released()
		S.FIGHT:
			var f := c.fight
			if f != null:
				c.reel_held = f.tension < (f.safe_band.x + f.safe_band.y) * 0.5
		S.RESULT:
			if c.state_time >= FishingController.RESULT_HOLD + 0.1:
				c.primary_pressed()
				_phase_t = 0.0
		S.SUMMARY:
			fishing.begin(_session_config())


func _report() -> void:
	_done = true
	var stats := compute_frame_stats(_frames)
	var n := int(stats["frames"])
	var vp := get_viewport().get_visible_rect().size
	var hud_vis := fishing.hud_layer != null and fishing.hud_layer.visible and fishing.hud != null and fishing.hud.visible
	var node_count := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var longest := maxf(_longest_freeze_ms, float(stats["frame_ms_max"]))
	var result := {
		"bench": _mode,
		"seconds": float(stats["seconds"]),
		"frames": n,
		"fps_avg": float(stats["fps_avg"]),
		"fps_1pct_low": float(stats["fps_1pct_low"]),
		"frame_ms_p99": float(stats["frame_ms_p99"]),
		"frame_ms_max": float(stats["frame_ms_max"]),
		"load_ms": _load_ms,
		"longest_freeze_ms": snappedf(longest, 0.1),
		"freeze_at": _freeze_at,
		"draw_calls_max": _max_draw_calls,
		"draw_calls_avg": snappedf(float(_draw_calls_sum) / float(maxi(n, 1)), 0.1),
		"primitives_max": _primitives_max,
		"node_count": node_count,
		"preset": _preset,
		"hud_visible": hud_vis,
		"fish": _max_fish,
		"states_visited": _states_visited.duplicate(),
		"catches_landed": _catches_landed,
		"viewport": "%dx%d" % [int(vp.x), int(vp.y)],
		"renderer": RenderingServer.get_video_adapter_name(),
		"platform": "web" if OS.has_feature("web") else OS.get_name(),
		"vsync": OS.has_feature("web"),
	}
	last_result = result
	var json := JSON.stringify(result)
	print("HARBOR_BENCH " + json)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.harborBench = %s;" % json, true)
	_label.visible = true
	_label.text = "Fishing Benchmark (%s) done: %.1f fps avg, %.1f fps 1%% low, %d draw calls\n%s" % [
		_mode, float(result["fps_avg"]), float(result["fps_1pct_low"]), _max_draw_calls, str(result["renderer"])]
	bench_completed.emit(result)
	if _auto_quit and not OS.has_feature("web"):
		await get_tree().create_timer(1.0).timeout
		var app := get_node_or_null("/root/App")
		if app != null and app.has_method("quit"):
			app.call("quit")
		else:
			get_tree().quit()

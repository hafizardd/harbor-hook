class_name FishingBench
extends Node
## Performance benchmark for the 3D fishing view (#18 web gate).
##
## Start it with `index.html?bench=fishing` on the web build, or
## `-- --bench=fishing` on desktop. The game skips the menu, opens a boat day
## and plays itself (cast, bite, fight, land, again) while it samples frame
## times. After WARMUP + DURATION seconds the result goes to:
## - the console, as one line: `HARBOR_BENCH {json}`
## - `window.harborBench` in the browser (JSON object)
## - an on-screen label.
## The desktop run turns vsync off and quits when done.

const WARMUP := 3.0
const DURATION := 20.0

var fishing: Fishing3D
var _t: float = 0.0
var _frames: PackedFloat32Array = PackedFloat32Array()
var _max_draw_calls: int = 0
var _max_fish: int = 0
var _phase_t: float = 0.0
var _done: bool = false
var _label: Label


## "" unless a benchmark was asked for (URL ?bench=… on web, --bench=… on desktop).
static func requested() -> String:
	if OS.has_feature("web"):
		var v: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('bench') || ''", true)
		return str(v) if v != null else ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bench="):
			return arg.trim_prefix("--bench=")
	return ""


func setup(p_fishing: Fishing3D) -> void:
	fishing = p_fishing
	fishing.play_log_path = "" # bench days are not play data
	if not OS.has_feature("web"):
		# Desktop: uncapped, to show headroom over 60. (Browsers always pace to the display.)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(16, 120)
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", Color(1, 1, 0.6))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(_label)


func _process(delta: float) -> void:
	if fishing == null or _done:
		return
	_drive(delta)
	_t += delta
	if _t < WARMUP:
		_label.text = "Benchmark: warming up..."
		return
	_frames.append(delta)
	_max_draw_calls = maxi(_max_draw_calls, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	_max_fish = maxi(_max_fish, fishing.controller.pond.agents.size())
	_label.text = "Benchmark: %.0f s left  ·  %d fps" % [WARMUP + DURATION - _t, Engine.get_frames_per_second()]
	if _t >= WARMUP + DURATION:
		_report()


## Autopilot: plays the loop like a decent player so every phase gets rendered.
func _drive(delta: float) -> void:
	var c := fishing.controller
	var S := FishingController.State
	_phase_t += delta
	match c.state:
		S.READ:
			if not c.charging and _phase_t > 0.8 and not c.pond.agents.is_empty():
				var a: FishAgent = c.pond.agents[randi() % c.pond.agents.size()]
				c.set_aim_target(Vector3(a.pos.x + 1.2, 0.0, a.pos.z))
				c.primary_pressed()
			elif c.charging and c.power >= c.sweet_power():
				c.primary_released()
				_phase_t = 0.0
		S.RETRIEVE:
			c.reel_held = false
			if _phase_t > 1.5 and c.biter == null:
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
			c.reel_held = f.tension < (f.safe_band.x + f.safe_band.y) * 0.5 and not f.jumping
			c.set_rod_input(1.0 if f.direction == FishFight.Dir.LEFT else (-1.0 if f.direction == FishFight.Dir.RIGHT else 0.0))
		S.LAND:
			if absf(c.land_marker() - 0.5) < c.land_window() * 0.5:
				c.primary_pressed()
		S.RESULT:
			if _phase_t > 1.0:
				c.primary_pressed()
				_phase_t = 0.0
		S.SUMMARY:
			fishing.begin({"mode": "boat", "spot": "boat", "bands": ["shallow", "mid"]})


func _report() -> void:
	_done = true
	var sorted := _frames.duplicate()
	sorted.sort()
	var total := 0.0
	for d in _frames:
		total += d
	var n := _frames.size()
	var worst_1pct := sorted[clampi(int(n * 0.99), 0, n - 1)] if n > 0 else 0.0
	var vp := get_viewport().get_visible_rect().size
	var result := {
		"bench": "fishing",
		"seconds": snappedf(total, 0.01),
		"frames": n,
		"fps_avg": snappedf(float(n) / maxf(total, 0.001), 0.1),
		"fps_1pct_low": snappedf(1.0 / maxf(worst_1pct, 0.0001), 0.1),
		"frame_ms_max": snappedf((sorted[n - 1] if n > 0 else 0.0) * 1000.0, 0.1),
		"draw_calls_max": _max_draw_calls,
		"fish": _max_fish,
		"viewport": "%dx%d" % [int(vp.x), int(vp.y)],
		"renderer": RenderingServer.get_video_adapter_name(),
		"platform": "web" if OS.has_feature("web") else OS.get_name(),
		"vsync": OS.has_feature("web"),
	}
	var json := JSON.stringify(result)
	print("HARBOR_BENCH " + json)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.harborBench = %s;" % json, true)
	_label.text = "Benchmark done: %.1f fps avg, %.1f fps 1%% low, %d draw calls\n%s" % [
		result["fps_avg"], result["fps_1pct_low"], _max_draw_calls, result["renderer"]]
	if not OS.has_feature("web"):
		await get_tree().create_timer(1.0).timeout
		var app := get_node_or_null("/root/App")
		if app != null and app.has_method("quit"):
			app.call("quit")
		else:
			get_tree().quit()

extends Node
## M11 diorama performance benchmark (#53): seeds a built tier-4 harbor, hides the
## HUD, warms up and samples frame times + draw calls.
## Start with `index.html?bench=m11` on web or `-- --bench=m11` on desktop.
## `m11_night` is the same harbor at night: lamps, lit windows and the lighthouse beam.
## Prints one `HARBOR_BENCH {json}` line, writes `window.harborBench` on web and
## quits through App.quit() on desktop. No class_name: HarborSpike preloads this file.
## No game saves are written (HarborSpike disables autosave whenever bench is set).

const WARMUP := 3.0
const DURATION := 10.0
const OPEN_PROJECTS: Array[String] = ["pella_cafe", "lighthouse", "slipway", "fish_market_hall", "ice_house", "festival_stage"]

var _t: float = 0.0
var _frames: PackedFloat32Array = PackedFloat32Array()
var _max_draw_calls: int = 0
var _done: bool = false
var _label: Label
var _night: bool = false


func setup(host: Node3D, night: bool = false) -> void:
	_night = night
	var sim := host.get("sim") as HarborSim
	var cam := host.get_node_or_null("DioramaCamera") as DioramaCamera
	var tod := host.get("_time_of_day") as TimeOfDay
	var hud := host.get_node_or_null("HUD/HarborHUD") as HarborHUD
	if hud != null:
		hud.visible = false
		hud.set_speed(0)
	if tod != null:
		tod.running = false
		tod.set_time(0.86 if night else 0.42)
	if sim != null:
		sim.debug_set_tier(4)
		sim.company.money = 20000.0
		sim.company.reputation = 3.5
		sim.unlock_smoker()
		sim.upgrade_cold_store()
		sim.upgrade_net_loft()
		sim.build_on_plot("e", "crew_mess")
		sim.build_on_plot("f", "bait_station")
		sim.build_on_plot("g", "aquarium")
		sim.build_on_plot("h", "cannery")
		for pid in OPEN_PROJECTS:
			sim.town.set_project_open(pid, true)
		sim.company.money = 18000.0
		for member in sim.get_available_staff().slice(0, 2):
			sim.hire_staff(str(member["id"]))
	if cam != null:
		cam.set_tier(4, true)
		cam.jump_to_bookmark("headland" if night else "cove")
	if not OS.has_feature("web"):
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


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	if _t < WARMUP:
		return
	_frames.append(delta)
	_max_draw_calls = maxi(_max_draw_calls, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	if _t >= WARMUP + DURATION:
		_report()


func _report() -> void:
	_done = true
	var sorted := _frames.duplicate()
	sorted.sort()
	var total := 0.0
	for d in _frames:
		total += d
	var n := _frames.size()
	var worst_1pct := sorted[clampi(int(float(n) * 0.99), 0, n - 1)] if n > 0 else 0.0
	var vp := get_viewport().get_visible_rect().size
	var result := {
		"bench": "m11_night" if _night else "m11",
		"seconds": snappedf(total, 0.01),
		"frames": n,
		"fps_avg": snappedf(float(n) / maxf(total, 0.001), 0.1),
		"fps_1pct_low": snappedf(1.0 / maxf(worst_1pct, 0.0001), 0.1),
		"frame_ms_max": snappedf((sorted[n - 1] if n > 0 else 0.0) * 1000.0, 0.1),
		"draw_calls_max": _max_draw_calls,
		"viewport": "%dx%d" % [int(vp.x), int(vp.y)],
		"renderer": RenderingServer.get_video_adapter_name(),
		"platform": "web" if OS.has_feature("web") else OS.get_name(),
		"vsync": OS.has_feature("web"),
	}
	var json := JSON.stringify(result)
	print("HARBOR_BENCH " + json)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.harborBench = %s;" % json, true)
	_label.visible = true
	_label.text = "M11 Benchmark done: %.1f fps avg, %.1f fps 1%% low, %d draw calls\n%s" % [
		result["fps_avg"], result["fps_1pct_low"], _max_draw_calls, result["renderer"]]
	if not OS.has_feature("web"):
		await get_tree().create_timer(1.0).timeout
		var app := get_node_or_null("/root/App")
		if app != null and app.has_method("quit"):
			app.call("quit")
		else:
			get_tree().quit()

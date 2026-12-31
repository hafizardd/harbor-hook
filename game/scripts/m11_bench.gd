extends Node
## M11+ diorama performance benchmark (#53, #255): seeds realistic harbor states,
## warms up, and samples frame times, freezes, draw calls, primitives and node counts.
##
## Backward-compatible modes:
## - `m11`            built Tier 4 Skarra, day, HUD hidden (cove)
## - `m11_night`      built Tier 4 Skarra, night, HUD hidden (headland)
##
## Extended realistic modes (#255):
## - `m11_hud`        built Tier 4 Skarra, day, HUD visible
## - `m11_night_hud`  built Tier 4 Skarra, night, HUD visible
## - `m11_tier1`      fresh Tier 1 Skarra, day, HUD visible
## - `m11_spring` / `m11_summer` / `m11_autumn` / `m11_winter`
##                    built Tier 4 Skarra in each season, HUD visible
## - `m11_spring_3d` / `m11_summer_3d` / `m11_autumn_3d` / `m11_winter_3d`
##                    built Tier 4 Skarra in each season, HUD hidden (pure 3D profiling)
## - `m11_storm`      built Tier 4 Skarra in storm weather (rain/spray/waves/lightning), HUD visible
## - `m11_storm_3d`   built Tier 4 Skarra in storm weather, HUD hidden
## - `m11_fog`        built Tier 4 Skarra in thick fog, HUD visible
## - `m11_panels`     built Tier 4 Skarra, HUD visible, tours all major management panels
## - `m11_walk` / `m11_walk_night`
##                    built Tier 4 Skarra on foot, HUD visible: the player runs through
##                    every part of the harbor behind the walking camera (#306)
## - `m11_saltbridge` Saltbridge branch harbor, day, HUD visible
## - `m11_kestrel`    Kestrel Rock branch harbor, day, HUD visible
##
## Start with `index.html?bench=<mode>` on web or `-- --bench=<mode>` on desktop.
## Prints one `HARBOR_BENCH {json}` line, writes `window.harborBench` on web and
## quits through App.quit() on desktop. No class_name: HarborSpike preloads this file.
## No game saves are written (HarborSpike disables autosave whenever bench is set).

signal bench_completed(result: Dictionary)

const WARMUP := 3.0
const DURATION := 10.0
const HUD_WARMUP_MAX := 40.0
const PANEL_TOUR_DURATION := 13.0
const OPEN_PROJECTS: Array[String] = ["pella_cafe", "lighthouse", "slipway", "fish_market_hall", "ice_house", "festival_stage"]
## One round on foot: pier end, quay, headland, green, church, town, beach.
const WALK_DURATION := 45.0
const WALK_TOUR: Array[Vector2] = [
	Vector2(12.1, -2.9), Vector2(15.5, -7.2), Vector2(-0.6, -15.6), Vector2(-0.6, -17.6), Vector2(-3.7, -10.6),
	Vector2(-14.4, 1.4), Vector2(-0.6, -6.0), Vector2(4.2, 6.6),
]
const PANEL_TOUR: Array[String] = [
	"trip", "market", "stock", "staff", "build", "town",
	"journal", "quests", "boatshed", "netloft", "aquarium", "branch", "sea_chart",
]

var last_result: Dictionary = {}

var _mode: String = "m11"
var _spec: Dictionary = {}
var _host: Node3D
var _hud: HarborHUD
var _sim: HarborSim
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
var _warm_until: float = 0.0
var _last_tick_usec: int = 0
var _panel_index: int = -1
var _panels_toured: Array[String] = []
var _panel_open_ms_max: float = 0.0
var _walk: HarborWalk
var _walk_index: int = 0
var _places_reached: int = 0
var _done: bool = false
var _label: Label


static func _mode_spec(mode: String, night_fallback: bool) -> Dictionary:
	var m := mode
	if m == "":
		m = "m11_night" if night_fallback else "m11"
	var base := {
		"mode": m,
		"tier": 4,
		"night": night_fallback,
		"hud": false,
		"season": "",
		"weather": "",
		"harbor": "skarra",
		"panels": false,
		"walk": false,
		"bookmark": "headland" if night_fallback else "cove",
	}
	match m:
		"m11":
			base["night"] = false
			base["hud"] = false
			base["bookmark"] = "cove"
		"m11_night":
			base["night"] = true
			base["hud"] = false
			base["bookmark"] = "headland"
		"m11_hud":
			base["night"] = false
			base["hud"] = true
			base["bookmark"] = "cove"
		"m11_night_hud":
			base["night"] = true
			base["hud"] = true
			base["bookmark"] = "headland"
		"m11_tier1":
			base["tier"] = 1
			base["night"] = false
			base["hud"] = true
			base["bookmark"] = "cove"
		"m11_spring":
			base["hud"] = true
			base["season"] = "spring"
		"m11_summer":
			base["hud"] = true
			base["season"] = "summer"
		"m11_autumn":
			base["hud"] = true
			base["season"] = "autumn"
		"m11_winter":
			base["hud"] = true
			base["season"] = "winter"
		"m11_spring_3d":
			base["hud"] = false
			base["season"] = "spring"
		"m11_summer_3d":
			base["hud"] = false
			base["season"] = "summer"
		"m11_autumn_3d":
			base["hud"] = false
			base["season"] = "autumn"
		"m11_winter_3d":
			base["hud"] = false
			base["season"] = "winter"
		"m11_storm":
			base["hud"] = true
			base["weather"] = "storm"
		"m11_storm_3d":
			base["hud"] = false
			base["weather"] = "storm"
		"m11_fog":
			base["hud"] = true
			base["weather"] = "fog"
		"m11_panels":
			base["hud"] = true
			base["panels"] = true
		"m11_walk", "m11_walk_night":
			base["night"] = m == "m11_walk_night"
			base["hud"] = true
			base["walk"] = true
		"m11_saltbridge":
			base["hud"] = true
			base["harbor"] = "saltbridge"
		"m11_kestrel":
			base["hud"] = true
			base["harbor"] = "kestrel_rock"
		_:
			# Fallback for any custom m11_* token: infer night/hud hints gracefully.
			base["night"] = night_fallback or m.contains("night")
			base["hud"] = m.contains("hud")
			base["bookmark"] = "headland" if bool(base["night"]) else "cove"
	return base


func setup(host: Node3D, night: bool = false, mode_override: String = "", options: Dictionary = {}) -> void:
	var setup_t0 := Time.get_ticks_msec()
	_host = host
	var raw := FishingBench.requested_raw()
	var resolved_mode := mode_override
	if resolved_mode == "" and (raw == "m11" or raw.begins_with("m11_")):
		resolved_mode = raw
	_spec = _mode_spec(resolved_mode, night)
	_mode = str(_spec["mode"])

	var default_dur := PANEL_TOUR_DURATION if bool(_spec["panels"]) else (WALK_DURATION if bool(_spec["walk"]) else DURATION)
	_warmup = float(options.get("warmup", float(FishingBench.arg_value("bench-warmup", str(WARMUP)))))
	_duration = float(options.get("duration", float(FishingBench.arg_value("bench-duration", str(default_dur)))))
	_auto_quit = bool(options.get("auto_quit", not OS.has_feature("web")))
	_preset = FishingBench.apply_preset_override(get_tree(), str(options.get("preset", "")))

	var sim := host.get("sim") as HarborSim
	_sim = sim
	var cam := host.get_node_or_null("DioramaCamera") as DioramaCamera
	var tod := host.get("_time_of_day") as TimeOfDay
	var hud := host.get_node_or_null("HUD/HarborHUD") as HarborHUD
	_hud = hud

	var show_hud := bool(_spec["hud"])
	var is_night := bool(_spec["night"])
	var target_tier := int(_spec["tier"])
	var target_harbor := str(_spec["harbor"])
	var target_season := str(_spec["season"])
	var target_weather := str(_spec["weather"])

	if hud != null:
		if hud.get_dialogue_box() != null:
			hud.get_dialogue_box().finish()
		if hud.guide != null:
			hud.guide.skip()
		hud.visible = show_hud
		hud.set_speed(0)
	if show_hud:
		host.set("pause_freezes_world", false)
	for layer in host.find_children("GuideLayer", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false

	if tod != null:
		tod.running = false
		tod.set_time(0.86 if is_night else 0.42)

	if sim != null:
		if target_tier >= 4:
			sim.unlocks.open_all()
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
		if bool(_spec["panels"]) or target_harbor != "skarra":
			sim.unlocks.open_all()
			if not sim.branches.is_branch_open("saltbridge"):
				sim.branches.unlock_branch("saltbridge")
			if (bool(_spec["panels"]) or target_harbor == "kestrel_rock") and not sim.branches.is_branch_open("kestrel_rock"):
				sim.branches.unlock_branch("kestrel_rock")
		if bool(_spec["panels"]):
			_seed_panel_stock(sim)
		if target_harbor != "skarra":
			sim.set_view_harbor(target_harbor)
			for member in sim.get_available_staff().slice(0, 2):
				sim.hire_staff(str(member["id"]))
		if target_season != "":
			var s_idx := SimCalendar.SEASONS.find(target_season)
			if s_idx >= 0:
				sim.calendar.season_index = s_idx
			if host.has_method("_sync_season"):
				host.call("_sync_season")
			else:
				SeasonPaint.show_season(target_season)
		elif sim.calendar.season_index != SimCalendar.SEASONS.find("spring"):
			# Keep repeated in-process runs deterministic (benchmark processes start in spring).
			sim.calendar.season_index = SimCalendar.SEASONS.find("spring")
			if host.has_method("_sync_season"):
				host.call("_sync_season")
			else:
				SeasonPaint.show_season("spring")
		if sim.weather != null:
			var day := sim.calendar.total_days
			if target_weather != "":
				sim.weather.set_override(day, target_weather)
			elif sim.weather.overrides.has(day):
				sim.weather.clear_override(day)
			if target_weather != "" or sim.weather.current_state != "clear":
				if host.has_method("_apply_weather_visuals"):
					host.call("_apply_weather_visuals", true)
		if tod != null:
			# Re-pin time of day after branch/weather switches so paired runs stay locked.
			tod.running = false
			tod.set_time(0.86 if is_night else 0.42)

	if cam != null:
		if target_harbor == "skarra":
			cam.set_tier(target_tier, true)
		cam.jump_to_bookmark(str(_spec["bookmark"]))
	if bool(_spec["walk"]):
		_walk = host.call("get_walk") as HarborWalk
		_walk.set_on_foot(true, true)
		_walk.walker.place(HarborWalk.START)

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


func _seed_panel_stock(sim: HarborSim) -> void:
	if sim == null or sim.inventory == null or sim.species_db == null:
		return
	var r := CatchResult.new()
	r.location = "outer_shelf"
	r.add_hand_catch(sim.species_db.get_by_id("cod"), {"weight_kg": 4.2, "handling": 0.9, "morph": "normal"})
	r.add_catch(sim.species_db.get_by_id("mackerel"), 0.72, false)
	sim.ingest_catch_result(r)


func _process(delta: float) -> void:
	if _done:
		return
	var now_usec := Time.get_ticks_usec()
	_t += delta
	if _walk != null:
		_step_walk()
	# The HUD builds its panels one by one after loading. In a browser that takes
	# longer than the warmup, and it is not what a harbor costs per frame.
	if _t <= _warmup or (_hud != null and _hud.visible and not _hud.is_warmup_done() and _t < _warmup + HUD_WARMUP_MAX):
		_warm_until = _t
		_last_tick_usec = now_usec
		return
	if _last_tick_usec > 0:
		var wall_ms := float(now_usec - _last_tick_usec) / 1000.0
		_longest_freeze_ms = maxf(_longest_freeze_ms, wall_ms)
	_last_tick_usec = now_usec

	if bool(_spec.get("panels", false)):
		_step_panel_tour(_t - _warm_until)

	_frames.append(delta)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	_max_draw_calls = maxi(_max_draw_calls, draws)
	_draw_calls_sum += draws
	_primitives_max = maxi(_primitives_max, prims)
	if _t >= _warm_until + _duration:
		_report()


## On to the next place of the round, as soon as the last one is reached.
func _step_walk() -> void:
	if _walk.walker.is_on_route() or not _walk.is_walking():
		return
	var to := WALK_TOUR[_walk_index % WALK_TOUR.size()]
	if _walk.walker.spot().distance_to(to) < 1.0:
		_places_reached += 1
		_walk_index += 1
		to = WALK_TOUR[_walk_index % WALK_TOUR.size()]
	_walk.walker.go_to(to, Callable(), true)


func _step_panel_tour(sample_t: float) -> void:
	if _hud == null or PANEL_TOUR.is_empty():
		return
	var next_idx := _panel_index + 1
	if next_idx >= PANEL_TOUR.size():
		return
	var step_len := maxf(_duration / float(PANEL_TOUR.size()), 0.01)
	if _panel_index >= 0 and sample_t < float(next_idx) * step_len:
		return
	_panel_index = next_idx
	var pid := PANEL_TOUR[_panel_index]
	var t0 := Time.get_ticks_usec()
	_hud.close_sea_chart()
	_hud.close_panel()
	if pid == "sea_chart":
		_hud.open_sea_chart()
	else:
		_hud.open_panel(pid)
	var open_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	_panel_open_ms_max = maxf(_panel_open_ms_max, open_ms)
	_longest_freeze_ms = maxf(_longest_freeze_ms, open_ms)
	if not _panels_toured.has(pid):
		_panels_toured.append(pid)


func _report() -> void:
	_done = true
	if bool(_spec.get("panels", false)) and _hud != null:
		_hud.close_sea_chart()
		_hud.close_panel()
	var stats := FishingBench.compute_frame_stats(_frames)
	var n := int(stats["frames"])
	var vp := get_viewport().get_visible_rect().size
	var node_count := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var longest := maxf(_longest_freeze_ms, float(stats["frame_ms_max"]))
	var hud_vis := _hud != null and _hud.visible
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
		"draw_calls_max": _max_draw_calls,
		"draw_calls_avg": snappedf(float(_draw_calls_sum) / float(maxi(n, 1)), 0.1),
		"primitives_max": _primitives_max,
		"node_count": node_count,
		"preset": _preset,
		"hud_visible": hud_vis,
		"season": _sim.get_season() if _sim != null else "",
		"weather": _sim.weather.current_state if _sim != null and _sim.weather != null else "",
		"harbor": _sim.view_harbor().id if _sim != null else "skarra",
		"viewport": "%dx%d" % [int(vp.x), int(vp.y)],
		"renderer": RenderingServer.get_video_adapter_name(),
		"platform": "web" if OS.has_feature("web") else OS.get_name(),
		"vsync": OS.has_feature("web"),
	}
	if bool(_spec.get("panels", false)):
		result["panels_toured"] = _panels_toured.duplicate()
		result["panel_open_ms_max"] = snappedf(_panel_open_ms_max, 0.1)
	if _walk != null:
		result["places_reached"] = _places_reached
	last_result = result
	var json := JSON.stringify(result)
	print("HARBOR_BENCH " + json)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.harborBench = %s;" % json, true)
	_label.visible = true
	_label.text = "M11 Benchmark (%s) done: %.1f fps avg, %.1f fps 1%% low, %d draw calls\n%s" % [
		_mode, float(result["fps_avg"]), float(result["fps_1pct_low"]), _max_draw_calls, str(result["renderer"])]
	bench_completed.emit(result)
	if _auto_quit and not OS.has_feature("web"):
		await get_tree().create_timer(1.0).timeout
		var app := get_node_or_null("/root/App")
		if app != null and app.has_method("quit"):
			app.call("quit")
		else:
			get_tree().quit()

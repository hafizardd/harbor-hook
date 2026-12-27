extends SceneTree
## Headless verification for #249, #250, #251, #252, #253:
## - Low/Medium/High/Custom graphics presets, live individual toggles (shadows, glow,
##   MSAA, 3D resolution scale, simple water, weather particles, VSync, FPS limit),
##   old video/effects_quality config migration, and auto-detect.
## - SettingsPage UI controls reflect presets and individual toggles live.
## - WeatherVFX uses CPUParticles3D (no GPUParticles3D compile freeze) and reacts live.
## - Water shader binds HarborArt.water_noise_texture() and supports simple_water.
## - Fishing sleeps hidden harbor scenery while HarborSim clock/crew/economy keep running,
##   and wakes cleanly on return.
## Run: godot --headless --path game -s res://tests/verify_m20_graphics_perf.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var store := root.get_node("Settings")
	var orig_path: String = str(store.get("path"))
	var tmp_cfg := "user://test_graphics_presets.cfg"
	store.set("path", tmp_cfg)

	# 1. Presets apply all template keys and keep VSync / FPS limit untouched.
	store.call("set_value", "video/vsync", false, false)
	store.call("set_value", "video/fps_limit", 60, false)
	store.call("apply_graphics_preset", "low", false)
	_assert(str(store.call("get_effects_quality")) == "low", "low preset sets effects_quality=low")
	_assert(not bool(store.call("is_shadows_enabled")), "low disables shadows")
	_assert(not bool(store.call("is_glow_enabled")), "low disables glow")
	_assert(int(store.call("get_msaa_level")) == 0, "low disables MSAA")
	_assert(absf(float(store.call("get_resolution_scale")) - 0.75) < 0.01, "low sets 75% 3D resolution")
	_assert(bool(store.call("is_simple_water")), "low enables simple water")
	_assert(not bool(store.call("is_weather_particles_enabled")), "low disables weather particles")
	_assert(not bool(store.call("is_vsync_enabled")), "preset keeps user VSync choice")
	_assert(int(store.call("get_fps_limit")) == 60, "preset keeps user FPS limit")

	store.call("apply_graphics_preset", "medium", false)
	_assert(str(store.call("get_effects_quality")) == "medium", "medium preset sets effects_quality=medium")
	_assert(bool(store.call("is_shadows_enabled")), "medium enables shadows")
	_assert(not bool(store.call("is_glow_enabled")), "medium disables glow")
	_assert(int(store.call("get_msaa_level")) == 0, "medium keeps MSAA off")
	_assert(absf(float(store.call("get_resolution_scale")) - 1.0) < 0.01, "medium sets 100% 3D resolution")
	_assert(not bool(store.call("is_simple_water")), "medium uses full water")
	_assert(bool(store.call("is_weather_particles_enabled")), "medium enables weather particles")

	store.call("apply_graphics_preset", "high", false)
	_assert(str(store.call("get_effects_quality")) == "high", "high preset sets effects_quality=high")
	_assert(bool(store.call("is_shadows_enabled")) and bool(store.call("is_glow_enabled")), "high enables shadows and glow")
	_assert(int(store.call("get_msaa_level")) == 1, "high enables 2x MSAA")

	# 2. Individual toggle switches preset to "custom", and matching back restores preset name.
	store.call("set_value", "video/shadows", false, false)
	_assert(str(store.call("get_effects_quality")) == "custom", "individual toggle switches preset to custom")
	store.call("set_value", "video/shadows", true, false)
	_assert(str(store.call("get_effects_quality")) == "high", "restoring flag matches high preset again")

	# 3. Persistence round-trip + legacy config migration (only effects_quality="low" saved).
	store.call("set_value", "video/glow", false, true)
	store.call("set_value", "video/fps_limit", 30, true)
	store.call("apply_graphics_preset", "low", false) # dirty memory
	_assert(bool(store.call("load_settings", tmp_cfg)), "saved settings reload")
	_assert(bool(store.call("is_shadows_enabled")) and not bool(store.call("is_glow_enabled")), "custom shadow/glow combo survives reload")
	_assert(int(store.call("get_fps_limit")) == 30, "FPS limit survives reload")

	var legacy := ConfigFile.new()
	legacy.set_value("video", "effects_quality", "low")
	legacy.save(tmp_cfg)
	_assert(bool(store.call("load_settings", tmp_cfg)), "legacy effects_quality config loads")
	_assert(str(store.call("get_effects_quality")) == "low", "legacy low stays low")
	_assert(not bool(store.call("is_shadows_enabled")) and bool(store.call("is_simple_water")), "legacy low populates individual video keys")
	_assert(str(store.call("detect_initial_preset")) in ["low", "medium", "high"], "auto-detect returns a valid preset")

	store.call("apply_graphics_preset", "high", false)
	store.call("set_value", "video/vsync", true, false)
	store.call("set_value", "video/fps_limit", 0, false)

	# 4. Harbor scene: live toggles, noise texture, CPUParticles3D weather, and fishing sleep.
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(6)

	var sea := scene.get_node("HarborWorld/SeaSurface") as MeshInstance3D
	var sea_mat := sea.material_override as ShaderMaterial
	_assert(sea_mat.get_shader_parameter("noise_tex") != null, "water shader binds precomputed noise_tex")

	var vfx := scene.get("_weather_vfx") as WeatherVFX
	_assert(vfx != null and vfx.get_node("RainParticles") is CPUParticles3D, "rain uses CPUParticles3D (no GPU shader freeze)")
	_assert(vfx != null and vfx.get_node("SprayParticles") is CPUParticles3D, "spray uses CPUParticles3D")

	# Live video toggles apply directly to sun, env, sea shader, and weather particles.
	store.call("set_value", "video/shadows", false, false)
	_assert(not scene.sun_light.shadow_enabled, "video/shadows applies live")
	store.call("set_value", "video/glow", false, false)
	_assert(not scene.world_env.environment.glow_enabled, "video/glow applies live")
	store.call("set_value", "video/simple_water", true, false)
	_assert(float(sea_mat.get_shader_parameter("simple_water")) > 0.5, "video/simple_water applies live")
	store.call("set_value", "video/weather_particles", false, false)
	_assert(not vfx.is_rain_emitting(), "video/weather_particles turns off particles live")

	# SettingsPage UI reflects presets and custom toggles live.
	var page := SettingsPage.new()
	root.add_child(page)
	page.open()
	await _frames(2)
	var btn_med := page.find_child("Preset_medium", true, false) as Button
	var cb_sh := page.find_child("ShadowsCheck", true, false) as CheckButton
	var cb_gl := page.find_child("GlowCheck", true, false) as CheckButton
	var status_lbl := page.find_child("GraphicsPresetStatus", true, false) as Label
	_assert(btn_med != null and cb_sh != null and cb_gl != null and status_lbl != null, "SettingsPage exposes preset buttons and individual toggles")
	if btn_med != null:
		btn_med.pressed.emit()
		await _frames(1)
		_assert(cb_sh.button_pressed and not cb_gl.button_pressed and not status_lbl.visible, "clicking Medium updates toggles live")
		cb_sh.button_pressed = false
		await _frames(1)
		_assert(status_lbl.visible and str(store.call("get_effects_quality")) == "custom", "toggling a checkbox marks preset Custom")
	page.queue_free()

	# 5. Boat fishing puts hidden harbor scenery to sleep while sim/clock keep running, then wakes cleanly.
	store.call("apply_graphics_preset", "high", false)
	var hset: Node3D = scene.get("_set") as Node3D
	var hdio: Node3D = scene.get("_diorama") as Node3D
	var office: Node3D = scene.get("_office_room") as Node3D
	var sim: HarborSim = scene.sim
	_assert(hset.visible and hdio.visible and office.visible, "harbor starts awake in diorama")
	var start_day := sim.calendar.total_days
	scene.enter_view("fishing", {"mode": "boat"})
	await _frames(4)
	_assert(not hset.visible and hset.process_mode == Node.PROCESS_MODE_DISABLED, "HarborSet sleeps during boat fishing")
	_assert(not hdio.visible and hdio.process_mode == Node.PROCESS_MODE_DISABLED, "HarborDiorama sleeps during boat fishing")
	_assert(not office.visible and office.process_mode == Node.PROCESS_MODE_DISABLED, "OfficeRoom sleeps during boat fishing")
	# Sim economy & clock continue unaffected while harbor scenery sleeps.
	sim.tick_day()
	_assert(sim.calendar.total_days == start_day + 1, "HarborSim continues advancing days while harbor sleeps")
	scene.enter_view("diorama")
	await _frames(4)
	_assert(hset.visible and hset.process_mode == Node.PROCESS_MODE_INHERIT, "HarborSet wakes cleanly after fishing")
	_assert(hdio.visible and hdio.process_mode == Node.PROCESS_MODE_INHERIT, "HarborDiorama wakes cleanly after fishing")
	_assert(office.visible and office.process_mode == Node.PROCESS_MODE_INHERIT, "OfficeRoom wakes cleanly after fishing")

	# Cleanup
	scene.queue_free()
	await _frames(3)
	if FileAccess.file_exists(tmp_cfg):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_cfg))
	store.set("path", orig_path)
	store.call("load_settings")

	var app := root.get_node_or_null("App")
	if _failures.is_empty():
		print("M20_GRAPHICS_PERF_OK: all %d checks passed" % _checks)
		if app != null:
			app.call("quit", 0)
		else:
			quit(0)
	else:
		printerr("M20_GRAPHICS_PERF_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		for f in _failures:
			printerr(" - " + f)
		if app != null:
			app.call("quit", 1)
		else:
			quit(1)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M20 GRAPHICS/PERF FAIL: " + msg)

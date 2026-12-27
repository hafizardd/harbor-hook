extends SceneTree
## Headless verification for #248 (Loading screen & fast startup) and #249 (shader/material
## warmup & permutation reduction):
## - LoadingScreen lifecycle, monotonic real progress, HarborKit fonts/tokens, mouse safety,
##   and responsive 1280x720 / 2560x1440 layout with zero emoji/separator slop.
## - MainMenu fast startup over MenuPoster, Low-preset poster retention, incremental 3D build
##   on High, and shared Environment/Sun configuration matching HarborSpike.
## - SceneRouter staged transition to harbor with advancing real progress stages.
## - HarborArt material deduplication, shader-flag normalization, safe mutable batch_material,
##   and cache clearing.
## - Camera-visible shader warmup covering harbor, weather CPUParticles3D, and fishing
##   essentials with clean zero-leak teardown.
## - Direct harbor_spike.tscn instantiation compatibility for existing tests.
## Run: godot --headless --path game -s res://tests/verify_m20_loading_warmups.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var settings := root.get_node("Settings")
	var router := root.get_node("SceneRouter")
	var orig_path: String = str(settings.get("path"))
	var tmp_cfg := "user://test_loading_warmups.cfg"
	settings.set("path", tmp_cfg)
	settings.call("set_value", "ui/language", "en", false)
	settings.call("apply_graphics_preset", "high", false)

	await _test_harbor_art_material_dedup()
	await _test_loading_screen_lifecycle()
	await _test_main_menu_fast_and_shared_env(settings)
	await _test_direct_harbor_instantiation_compat()
	await _test_scene_router_staged_transition_and_warmup(router, settings)

	if FileAccess.file_exists(tmp_cfg):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_cfg))
	settings.set("path", orig_path)
	settings.call("load_settings")

	var app := root.get_node_or_null("App")
	if _failures.is_empty():
		print("M20_LOADING_WARMUPS_OK: all %d checks passed" % _checks)
		if app != null:
			app.call("quit", 0)
		else:
			quit(0)
	else:
		printerr("M20_LOADING_WARMUPS_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		for f in _failures:
			printerr(" - " + f)
		if app != null:
			app.call("quit", 1)
		else:
			quit(1)


func _test_harbor_art_material_dedup() -> void:
	HarborArt.clear_caches()
	_assert(HarborArt.mat_cache_size() == 0, "HarborArt.clear_caches empties material cache")

	# Roughness quantization deduplicates near-identical clay matte values (0.89 vs 0.91 -> 0.90).
	var m1 := HarborArt.mat(HarborArt.TIMBER, 0.89)
	var m2 := HarborArt.mat(HarborArt.TIMBER, 0.91)
	_assert(m1 == m2, "HarborArt.mat deduplicates near-identical roughness (0.89 vs 0.91)")
	_assert(is_equal_approx(m1.metallic_specular, HarborArt.CLAY_SPECULAR), "HarborArt.mat normalizes metallic_specular")
	_assert(m1.cull_mode == BaseMaterial3D.CULL_BACK, "HarborArt.mat normalizes cull_mode=CULL_BACK")
	_assert(m1.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "opaque HarborArt.mat keeps transparency disabled")
	_assert(not m1.emission_enabled, "opaque HarborArt.mat keeps emission disabled")

	# Zero-alpha black emission must NOT enable emission_enabled shader variant.
	var m_no_em := HarborArt.mat(HarborArt.TIMBER, 0.90, Color(0.0, 0.0, 0.0, 0.0))
	_assert(m_no_em == m1 and not m_no_em.emission_enabled, "Color(0,0,0,0) emission normalizes to non-emissive cached material")

	var m_em := HarborArt.mat(HarborArt.LANTERN, 0.90, HarborArt.LANTERN)
	_assert(m_em.emission_enabled and m_em != m1, "non-black emission creates emissive material")

	# tex_mat caches identical texture + tint + uv_scale + quantized roughness and matches specular.
	var wall_tex := load("res://assets/textures/wall_clapboard.png") as Texture2D
	_assert(wall_tex != null, "wall_clapboard.png loads for tex_mat test")
	if wall_tex != null:
		var t1 := HarborArt.tex_mat(wall_tex, HarborArt.SHED_RED, Vector3(2.0, 1.5, 1.0), 0.89)
		var t2 := HarborArt.tex_mat(wall_tex, HarborArt.SHED_RED, Vector3(2.0, 1.5, 1.0), 0.91)
		_assert(t1 == t2, "HarborArt.tex_mat deduplicates identical texture/tint/uv/roughness")
		_assert(is_equal_approx(t1.metallic_specular, HarborArt.CLAY_SPECULAR), "HarborArt.tex_mat matches CLAY_SPECULAR")
		_assert(t1.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "opaque HarborArt.tex_mat keeps transparency disabled")
	var t_null := HarborArt.tex_mat(null, HarborArt.TIMBER, Vector3.ONE, 0.9)
	_assert(t_null == m1, "HarborArt.tex_mat(null) reuses cached untextured matte material")

	# batch_material returns safe mutable instances, while shared_batch_material returns cached shared instances.
	var b1 := HarborArt.batch_material(0.8)
	var b2 := HarborArt.batch_material(0.8)
	_assert(b1 != b2, "HarborArt.batch_material returns distinct mutable instances")
	b1.cull_mode = BaseMaterial3D.CULL_DISABLED
	_assert(b2.cull_mode == BaseMaterial3D.CULL_BACK, "mutating one batch_material never affects another")
	_assert(is_equal_approx(b2.roughness, 0.8), "batch_material preserves 0.8 roughness step")
	var sb1 := HarborArt.shared_batch_material(0.89)
	var sb2 := HarborArt.shared_batch_material(0.91)
	_assert(sb1 == sb2, "HarborArt.shared_batch_material deduplicates near-identical roughness")

	# blob_shadow shares cached material and PlaneMesh.
	var bs1 := HarborArt.blob_shadow(0.45, 0.42)
	var bs2 := HarborArt.blob_shadow(0.45, 0.41)
	_assert(bs1.material_override == bs2.material_override, "blob_shadow shares cached unshaded material")
	_assert(bs1.mesh == bs2.mesh, "blob_shadow shares cached PlaneMesh")
	bs1.free()
	bs2.free()


func _test_loading_screen_lifecycle() -> void:
	var ls_script := load("res://ui/loading_screen.gd") as Script
	_assert(ls_script != null, "loading_screen.gd loads cleanly")
	var ls := ls_script.new() as Control
	root.add_child(ls)
	await _frames(2)

	_assert(not ls.visible and not bool(ls.call("is_showing")), "LoadingScreen starts hidden")
	_assert(ls.mouse_filter == Control.MOUSE_FILTER_IGNORE, "hidden LoadingScreen ignores mouse")

	ls.call("show_loading", "Skarra Cove", "Preparing the harbor...", 0.0)
	await _frames(2)
	_assert(ls.visible and bool(ls.call("is_showing")), "show_loading makes LoadingScreen visible")
	_assert(ls.mouse_filter == Control.MOUSE_FILTER_STOP, "visible LoadingScreen blocks stray mouse input")

	ls.call("set_progress", 0.35, "Charting the cove...")
	await _frames(2)
	_assert(is_equal_approx(float(ls.call("get_progress")), 0.35), "set_progress advances target progress")
	_assert(str(ls.call("get_stage_text")) == "Charting the cove...", "set_progress updates stage text")

	# Monotonic progress guard: lower value does not regress bar.
	ls.call("set_progress", 0.10, "")
	_assert(is_equal_approx(float(ls.call("get_progress")), 0.35), "LoadingScreen progress is monotonic")

	# Font roles & layout at 1280x720 and 2560x1440.
	var title_lbl := ls.find_child("TitleLabel", true, false) as Label
	var stage_lbl := ls.find_child("StageLabel", true, false) as Label
	var pct_lbl := ls.find_child("PercentLabel", true, false) as Label
	var tip_lbl := ls.find_child("TipLabel", true, false) as Label
	var frame_panel := ls.find_child("LoadingFrame", true, false) as Control
	_assert(title_lbl != null and stage_lbl != null and pct_lbl != null and tip_lbl != null, "LoadingScreen creates title, stage, percent and tip labels")
	_assert(title_lbl.get_theme_font("font") == HarborKit.font_alfa(), "TitleLabel uses Alfa Slab One")
	_assert(pct_lbl.get_theme_font("font") == HarborKit.font_alfa(), "PercentLabel uses Alfa Slab One")
	_assert(tip_lbl.get_theme_font("font") == HarborKit.font_hand(), "TipLabel uses Patrick Hand")
	_assert(stage_lbl.get_theme_font("font") == HarborKit.font_heading(), "StageLabel uses Nunito 800")

	var combined_text := "%s %s %s %s" % [title_lbl.text, stage_lbl.text, pct_lbl.text, tip_lbl.text]
	for bad_char: String in ["|", "•", "—", "·", "★", "✓", "⚓"]:
		_assert(not combined_text.contains(bad_char), "LoadingScreen avoids forbidden glyph '%s'" % bad_char)

	for sz: Vector2i in [Vector2i(1280, 720), Vector2i(2560, 1440)]:
		root.size = sz
		await _frames(2)
		var vp_rect := Rect2(Vector2.ZERO, Vector2(sz))
		_assert(vp_rect.encloses(frame_panel.get_global_rect()), "LoadingScreen card fits inside %s" % [sz])
	root.size = Vector2i(1280, 720)

	ls.call("set_progress", 1.0, "Ready to cast off!")
	await _frames(1)
	_assert(is_equal_approx(float(ls.call("get_displayed_progress")), 1.0), "100% snaps displayed progress cleanly")
	await ls.call("hide_loading", 0.0)
	await _frames(1)
	_assert(not ls.visible and not bool(ls.call("is_showing")), "hide_loading hides LoadingScreen")
	_assert(ls.mouse_filter == Control.MOUSE_FILTER_IGNORE, "hidden LoadingScreen releases mouse filter")

	ls.queue_free()
	await _frames(2)


func _test_main_menu_fast_and_shared_env(settings: Node) -> void:
	var router := root.get_node("SceneRouter")
	var ls := router.call("get_loading_screen") as Control

	# 1. Low preset shows LoadingScreen (no MenuPoster placeholder) while building live 3D backdrop at Low settings.
	settings.call("apply_graphics_preset", "low", false)
	var menu_low := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate() as Control
	root.add_child(menu_low)
	_assert(menu_low.get_node_or_null("MenuPoster") == null, "MainMenu has no 2D MenuPoster placeholder (#263)")
	_assert(bool(menu_low.call("is_menu_loading")), "Low preset shows LoadingScreen while preparing live 3D backdrop")
	_assert(ls != null and ls.visible and bool(ls.call("is_showing")), "SceneRouter LoadingScreen is visible on frame 0")
	_assert(not bool(menu_low.call("is_3d_backdrop_built")), "MainMenu does not synchronously construct heavy Backdrop3D in _ready")
	await _frames(14)
	_assert(bool(menu_low.call("is_3d_backdrop_built")), "Low preset finishes live 3D harbor backdrop incrementally")
	_assert(not bool(menu_low.call("is_menu_loading")), "Low preset clears menu loading state when 3D backdrop is ready")
	_assert(menu_low.get("_preview_model") != null, "Low preset shows the live skipper preview on the pier")
	var low_vp := menu_low.get("_backdrop_vp") as SubViewport
	_assert(low_vp != null and is_equal_approx(low_vp.scaling_3d_scale, 0.75), "Low preset applies 0.75 resolution scale on menu 3D viewport")
	_assert(low_vp != null and low_vp.msaa_3d == Viewport.MSAA_DISABLED, "Low preset disables MSAA on menu 3D viewport")
	menu_low.queue_free()
	await _frames(3)

	# 2. High preset shows LoadingScreen on frame 0, builds live 3D incrementally, then reveals menu.
	settings.call("apply_graphics_preset", "high", false)
	var menu_hi := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate() as Control
	root.add_child(menu_hi)
	_assert(menu_hi.get_node_or_null("MenuPoster") == null, "High preset has no 2D MenuPoster placeholder")
	_assert(bool(menu_hi.call("is_menu_loading")), "High preset shows LoadingScreen immediately on frame 0")
	_assert(not bool(menu_hi.call("is_3d_backdrop_built")), "High preset defers heavy 3D harbor construction out of _ready")
	await _frames(14)
	_assert(bool(menu_hi.call("is_3d_backdrop_built")), "High preset finishes incremental 3D backdrop within a few frames")
	_assert(not bool(menu_hi.call("is_menu_loading")), "High preset reveals menu once 3D backdrop is ready")
	_assert(menu_hi.get("_backdrop_cam") != null and menu_hi.get("_preview_root") != null, "High preset exposes backdrop camera and skipper preview")

	# 3. Menu and Harbor share identical Environment and Sun settings.
	var menu_env := menu_hi.get("_backdrop_env") as Environment
	var menu_sun := menu_hi.get("_backdrop_sun") as DirectionalLight3D
	var ref_env := HarborArt.create_harbor_environment(settings)
	var ref_sun := DirectionalLight3D.new()
	HarborArt.configure_harbor_sun(ref_sun, settings)
	_assert(menu_env != null and menu_sun != null, "MainMenu exposes shared Environment and DirectionalLight3D")
	if menu_env != null and menu_sun != null:
		_assert(menu_env.tonemap_mode == ref_env.tonemap_mode, "menu and harbor share tonemap_mode")
		_assert(is_equal_approx(menu_env.tonemap_exposure, ref_env.tonemap_exposure), "menu and harbor share tonemap_exposure")
		_assert(is_equal_approx(menu_env.tonemap_white, ref_env.tonemap_white), "menu and harbor share tonemap_white")
		_assert(menu_env.adjustment_enabled == ref_env.adjustment_enabled, "menu and harbor share adjustment_enabled")
		_assert(menu_env.glow_enabled == ref_env.glow_enabled, "menu and harbor share glow_enabled")
		_assert(menu_sun.directional_shadow_mode == ref_sun.directional_shadow_mode, "menu and harbor share directional_shadow_mode")
		_assert(is_equal_approx(menu_sun.shadow_bias, ref_sun.shadow_bias), "menu and harbor share shadow_bias")
		_assert(is_equal_approx(menu_sun.shadow_normal_bias, ref_sun.shadow_normal_bias), "menu and harbor share shadow_normal_bias")

	# Quality toggle keeps tonemapping/adjustment path consistent and updates viewport scale live.
	settings.call("apply_graphics_preset", "low", false)
	await _frames(1)
	_assert(menu_env.tonemap_mode == Environment.TONE_MAPPER_FILMIC and menu_env.adjustment_enabled, "Low preset keeps tonemap/adjustment path consistent on menu")
	var hi_vp := menu_hi.get("_backdrop_vp") as SubViewport
	_assert(hi_vp != null and is_equal_approx(hi_vp.scaling_3d_scale, 0.75), "Live Low toggle scales menu 3D viewport to 0.75")
	settings.call("apply_graphics_preset", "high", false)
	await _frames(1)
	_assert(hi_vp != null and is_equal_approx(hi_vp.scaling_3d_scale, 1.0), "Live High toggle restores menu 3D viewport scale to 1.0")
	ref_sun.free()
	menu_hi.queue_free()
	await _frames(3)


func _test_direct_harbor_instantiation_compat() -> void:
	# Existing tests instantiate harbor_spike.tscn directly and access core members after 1-4 frames.
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(1)
	_assert(bool(scene.call("is_load_complete")), "direct harbor_spike.tscn instantiation completes synchronously")
	_assert(scene.get("sim") != null, "direct instantiation exposes scene.sim on frame 1")
	_assert(scene.get("_set") != null, "direct instantiation exposes scene._set on frame 1")
	_assert(scene.get("_diorama") != null, "direct instantiation exposes scene._diorama on frame 1")
	_assert(scene.get_node_or_null("HUD/HarborHUD") != null, "direct instantiation exposes HUD/HarborHUD on frame 1")

	# Shader warmup can run directly and cleans up its rig with zero leftovers.
	var stats: Dictionary = await scene.call("run_shader_warmup_now")
	_assert(int(stats.get("materials", 0)) >= 12, "shader warmup covers harbor + fishing materials (got %d)" % int(stats.get("materials", 0)))
	_assert(int(stats.get("particles", 0)) >= 4, "shader warmup covers weather + fishing CPUParticles3D (got %d)" % int(stats.get("particles", 0)))
	_assert(int(stats.get("icons", 0)) >= 15, "shader warmup pre-warms fishing HUD icons (got %d)" % int(stats.get("icons", 0)))
	var icon_specs := Fishing3D.warmup_hud_icon_specs()
	_assert(icon_specs.size() >= 30, "fishing icon warmup covers clue, fight and result icons (%d pairs)" % icon_specs.size())
	var all_icons_valid := true
	for entry: Array in icon_specs:
		if HudIcons.get_icon(str(entry[0]), entry[1] as Color) == null:
			all_icons_valid = false
	_assert(all_icons_valid, "every fishing icon warmup pair resolves to a cached icon texture")
	_assert(bool(stats.get("cleaned", false)), "shader warmup cleans up ShaderWarmupRig completely")
	_assert(scene.find_child("ShaderWarmupRig", true, false) == null, "no ShaderWarmupRig remains in scene tree")

	scene.queue_free()
	await _frames(3)


func _test_scene_router_staged_transition_and_warmup(router: Node, settings: Node) -> void:
	settings.call("apply_graphics_preset", "high", false)
	var stages: Array[Dictionary] = []
	var saw_loading_visible := [false]
	var ls := router.call("get_loading_screen") as Control
	var on_prog := func(p: float, st: String) -> void:
		stages.append({"p": p, "stage": st})
		if ls != null and ls.visible:
			saw_loading_visible[0] = true
	router.connect("load_progress_changed", on_prog)

	_assert(bool(router.call("go_to", "diorama", {"load_save": false, "player_name": "Warmup Skipper", "player_look": "oilskin"})), "SceneRouter.go_to('diorama') starts staged transition")
	await router.transition_finished
	router.disconnect("load_progress_changed", on_prog)

	_assert(saw_loading_visible[0], "LoadingScreen was visible during SceneRouter transition to harbor")
	_assert(stages.size() >= 6, "SceneRouter reported multiple real progress stages (got %d)" % stages.size())
	var monotonic := true
	var prev_p := -1.0
	for entry in stages:
		var p := float(entry["p"])
		if p < prev_p - 0.0001:
			monotonic = false
			break
		prev_p = p
	_assert(monotonic and is_equal_approx(prev_p, 1.0), "loading progress advanced monotonically to 1.0")
	_assert(ls != null and not ls.visible and not bool(ls.call("is_showing")), "LoadingScreen hides cleanly after transition_finished")

	var cur := current_scene
	_assert(cur != null and cur.get("sim") != null, "staged transition produces active HarborSpike with sim")
	_assert(bool(cur.call("is_load_complete")), "staged transition marks HarborSpike load complete")
	_assert(cur.get("_set") != null and cur.get("_diorama") != null and cur.get_node_or_null("HUD/HarborHUD") != null, "staged transition builds HarborSet, HarborDiorama, and HarborHUD")
	_assert(cur.find_child("ShaderWarmupRig", true, false) == null, "staged transition leaves zero ShaderWarmupRig nodes")
	var wstats: Dictionary = cur.call("get_last_warmup_stats")
	_assert(int(wstats.get("materials", 0)) >= 12 and int(wstats.get("particles", 0)) >= 4 and bool(wstats.get("cleaned", false)), "staged transition executed full shader warmup and cleaned up")

	# Toggling graphics presets keeps tonemapping & adjustment path consistent on HarborSpike.
	var h_env := (cur.get("world_env") as WorldEnvironment).environment
	for preset: String in ["low", "medium", "high"]:
		settings.call("apply_graphics_preset", preset, false)
		await _frames(1)
		_assert(h_env.tonemap_mode == Environment.TONE_MAPPER_FILMIC and h_env.adjustment_enabled, "HarborSpike keeps FILMIC + adjustment active on %s preset" % preset)

	# Clean return to menu so nothing lingers before App.quit().
	_assert(bool(router.call("go_to", "menu")), "SceneRouter returns cleanly to menu")
	await router.transition_finished
	await _frames(3)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M20 LOADING/WARMUP FAIL: " + msg)

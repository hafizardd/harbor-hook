extends SceneTree
## Headless verification for #214 (spoil clock crate visuals, gull bias, daily auction bell)
## and #215 (smooth diorama <-> fishing camera handoff, post-catch ashore hauling).
## Run: godot --headless --path game -s res://tests/verify_usp_diorama.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	var app: Node = root.get_node("App")
	var router: Node = root.get_node("SceneRouter")
	var settings: Node = root.get_node("Settings")
	var was_rm: bool = bool(settings.call("is_reduce_motion"))

	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	_assert(packed != null, "harbor_spike.tscn loads")
	if packed == null:
		app.call("quit", 1)
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(6)

	var sim: HarborSim = scene.sim
	var world := scene.get_node("HarborWorld") as Node3D
	var diorama := world.get_node("HarborDiorama") as HarborDiorama
	var hset := world.get_node("HarborSet") as HarborSet
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	var tod := scene.get_node("TimeOfDay") as TimeOfDay
	var audio: Node = scene.get_node("HarborAudio")
	var cam_rig: DioramaCamera = scene.camera_rig

	_test_crate_freshness_visuals(diorama, hset, sim)
	await _test_auction_bell_and_audio(tod, audio, hud, sim, hset, scene)
	await _test_camera_handoff(router, settings, cam_rig, scene)
	await _test_post_catch_hauling(router, settings, sim, diorama, scene)

	settings.call("set_reduce_motion", was_rm, false)
	scene.queue_free()
	await _frames(4)

	if _failures.is_empty():
		print("USP_DIORAMA_OK: all %d checks passed" % _checks)
		app.call("quit", 0)
	else:
		printerr("USP_DIORAMA_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		for f in _failures:
			printerr(" - " + f)
		app.call("quit", 1)


func _test_crate_freshness_visuals(diorama: HarborDiorama, hset: HarborSet, sim: HarborSim) -> void:
	_assert(HarborDiorama.crate_freshness_state("A", 3) == "fresh", "A-grade 3d crate is fresh")
	_assert(HarborDiorama.crate_freshness_state("B", 3) == "aging", "B-grade 3d crate is aging")
	_assert(HarborDiorama.crate_freshness_state("C", 2) == "aging", "C-grade 2d crate is aging")
	_assert(HarborDiorama.crate_freshness_state("A", 1) == "stale", "A-grade <=1d crate is stale")
	_assert(HarborDiorama.crate_freshness_state("D", 4) == "stale", "D-grade crate is stale")

	var crate_a := HarborDiorama.make_fish_crate("TestFresh", "A", 4, false)
	var crate_b := HarborDiorama.make_fish_crate("TestAgingB", "B", 3, false)
	var crate_c := HarborDiorama.make_fish_crate("TestAgingC", "C", 2, false)
	var crate_d := HarborDiorama.make_fish_crate("TestStaleD", "D", 2, false)
	var crate_exp := HarborDiorama.make_fish_crate("TestExp", "A", 1, false)
	var crate_low := HarborDiorama.make_fish_crate("TestStaleLowFx", "D", 1, true)

	_assert(str(crate_a.get_meta("freshness_state")) == "fresh", "fresh crate metadata set")
	_assert(crate_a.get_node_or_null("SpoilCue") == null, "fresh crate has no spoil particles")
	_assert(str(crate_b.get_meta("freshness_state")) == "aging", "B crate metadata aging")
	_assert(str(crate_c.get_meta("freshness_state")) == "aging", "C crate metadata aging")
	_assert(str(crate_d.get_meta("freshness_state")) == "stale", "D crate metadata stale")
	_assert(crate_d.get_node_or_null("SpoilCue") != null, "stale D crate shows SpoilCue on high effects")
	_assert(str(crate_exp.get_meta("freshness_state")) == "stale", "expiring A crate (<=1d) metadata stale")
	_assert(crate_exp.get_node_or_null("SpoilCue") != null, "expiring crate shows SpoilCue on high effects")
	_assert(crate_low.get_node_or_null("SpoilCue") == null, "low_effects suppresses SpoilCue particles")
	_assert(not bool(crate_low.get_meta("has_spoil_cue")), "low_effects sets has_spoil_cue false")

	for n: Node3D in [crate_a, crate_b, crate_c, crate_d, crate_exp, crate_low]:
		n.free()

	# Sync into diorama and verify gull attraction rises with aging/D-grade crates
	var base_interval := hset.get_gull_steal_interval()
	sim.cold_store.clear()
	sim.cold_store.append({"id": "c_fresh", "species_id": "cod", "species_name": "Cod", "grade": "A", "qty": 1, "days_until_spoil": 4, "days_in_store": 0})
	diorama.sync_crates()
	_assert(diorama.get_stale_crate_count() == 0, "no stale crates for fresh stock")
	_assert(is_equal_approx(hset.get_gull_interest(), 0.0), "gull interest 0 for fresh stock")

	sim.cold_store.append({"id": "c_d", "species_id": "cod", "species_name": "Cod", "grade": "D", "qty": 1, "days_until_spoil": 1, "days_in_store": 2})
	diorama.sync_crates()
	_assert(diorama.get_stale_crate_count() == 1, "stale crate count updates after sync")
	_assert(hset.get_gull_interest() > 0.0, "gull interest rises for stale/D-grade crates")
	_assert(hset.get_gull_steal_interval() < base_interval, "gulls steal more often with stale stock")

	# Gull steal prefers stale spot when aging/D-grade stock is present
	var stole_spots: Array[Vector3] = []
	var cb := func(pos: Vector3) -> void: stole_spots.append(pos)
	hset.gull_stole_fish.connect(cb)
	_assert(hset.trigger_gull_steal(true), "trigger_gull_steal(true) succeeds")
	for _i in range(40):
		hset._update_gulls(0.05)
	_assert(not stole_spots.is_empty() and stole_spots[0].is_equal_approx(HarborSet.GULL_STALE_STEAL_SPOT),
		"gull steal targets Cold Store spot when stale stock is present")
	hset.gull_stole_fish.disconnect(cb)


func _test_auction_bell_and_audio(tod: TimeOfDay, audio: Node, hud: HarborHUD, sim: HarborSim, _hset: HarborSet, _scene: Node) -> void:
	_assert((audio.call("get_stream_names") as PackedStringArray).has("bell"), "HarborAudio includes procedural 'bell' stream")
	_assert(str(audio.call("get_bus_for", "bell")) == "SFX", "bell SFX routes to SFX bus")

	var bells: Array[int] = [0]
	var bell_cb := func() -> void: bells[0] += 1
	tod.auction_bell_rung.connect(bell_cb)

	# Direct set_time past bell must NOT emit
	hud.set_speed(1)
	tod.running = true
	tod.paused = false
	tod.cycle_seconds = 100.0
	tod.set_time(TimeOfDay.AUCTION_BELL_TIME + 0.04)
	await _frames(2)
	_assert(bells[0] == 0, "set_time() past AUCTION_BELL_TIME does not emit auction_bell_rung")

	# Crossing AUCTION_BELL_TIME while running emits once per day
	tod.set_time(TimeOfDay.AUCTION_BELL_TIME - 0.005)
	tod._process(5.0) # crosses AUCTION_BELL_TIME even at 1x (300s/day)
	tod._process(5.0) # still past it; must NOT re-emit
	tod._process(5.0)
	_assert(bells[0] == 1, "auction_bell_rung fires once per running day (got %d)" % bells[0])

	var cue := hud.get_last_auction_cue()
	_assert(str(cue.get("kind", "")) == "risk", "auction bell triggers risk cue when stale crate is held")
	var banner := hud.find_child("QuestBanner", true, false) as PanelContainer
	_assert(banner != null and banner.visible, "auction bell banner becomes visible")
	var bicon := hud.find_child("BannerIcon", true, false) as TextureRect
	_assert(bicon != null and bicon.visible and bicon.texture != null, "auction bell banner shows colorblind-safe icon")

	# Reset after midnight and fire again the next day
	tod.set_time(TimeOfDay.MIDNIGHT - 0.005)
	tod._process(5.0) # crosses midnight, resets _bell_rang_today
	tod.set_time(TimeOfDay.AUCTION_BELL_TIME - 0.005)
	tod._process(5.0)
	_assert(bells[0] == 2, "auction_bell_rung fires again on the next day (got %d)" % bells[0])
	tod.auction_bell_rung.disconnect(bell_cb)

	# Ferry closing cue when no cold store stock exists
	sim.cold_store.clear()
	hud.show_auction_bell_cue(0, 0, 2)
	_assert(str(hud.get_last_auction_cue().get("kind", "")) == "ferry", "ferry closing cue activates for queued shipments")


func _test_camera_handoff(router: Node, settings: Node, cam_rig: DioramaCamera, scene: Node) -> void:
	# 1. Smooth camera handoff (reduce_motion = false)
	settings.call("set_reduce_motion", false, false)
	var views: Array[String] = []
	var view_cb := func(v: String, _p: Dictionary) -> void: views.append(v)
	router.connect("view_changed", view_cb)

	var diorama_origin := cam_rig.camera.global_transform.origin
	var pier_target_origin := cam_rig.fishing_handoff_transform("pier").origin
	_assert(bool(router.call("go_to", "fishing", {"mode": "pier"})), "smooth router transition to fishing starts")
	await _frames(2)
	await create_timer(0.18).timeout
	_assert(cam_rig.is_transitioning(), "camera rig glides smoothly into fishing when reduce_motion is false")
	var mid_to_fish := cam_rig.camera.global_transform.origin
	var mid_enter_fov := cam_rig.camera.fov
	var mid_enter_det := cam_rig.camera.global_transform.basis.determinant()
	_assert(mid_to_fish.distance_to(diorama_origin) > 0.1 and mid_to_fish.distance_to(pier_target_origin) > 0.1,
		"mid-glide diorama->fishing camera moved smoothly away from start (moved %.2fm, remaining %.2fm)" % [mid_to_fish.distance_to(diorama_origin), mid_to_fish.distance_to(pier_target_origin)])
	_assert(mid_enter_fov > cam_rig.fov_degrees and mid_enter_fov < FishingView.FOV,
		"mid-glide diorama->fishing FOV interpolates smoothly (got %.2f)" % mid_enter_fov)
	_assert(absf(mid_enter_det - 1.0) < 0.05,
		"mid-glide diorama->fishing basis stays orthonormal (det=%.3f)" % mid_enter_det)
	cam_rig.skip_transition() # verifies skippability without hanging
	await router.transition_finished
	_assert(str(router.get("current_view")) == "fishing", "router reports fishing view after smooth handoff")
	_assert(cam_rig.mode == DioramaCamera.ViewMode.FISHING, "camera rig enters FISHING mode")
	var fish_cam := scene._fishing.view.camera as Camera3D
	_assert(fish_cam != null and fish_cam.current, "fishing camera is active on arrival")
	_assert(fish_cam.global_transform.origin.distance_to(scene._fishing.view.get_cam_base().origin) < 0.05,
		"fishing camera arrives directly at _cam_base with no double-tween snap")
	_assert(is_equal_approx(fish_cam.fov, FishingView.FOV), "fishing camera FOV matches FishingView.FOV on arrival")

	var fish_origin := fish_cam.global_transform.origin
	_assert(bool(router.call("go_to", "diorama")), "smooth router return to diorama starts")
	await _frames(2)
	await create_timer(0.18).timeout
	_assert(cam_rig.is_transitioning(), "camera rig glides smoothly back to diorama")
	_assert(bool(scene._fishing.visible), "fishing 3D scene stays visible during exit swoop (no frame-0 pop-out)")
	_assert(not bool(scene._fishing.hud.visible), "fishing HUD hides during exit swoop")
	var mid_to_diorama := cam_rig.camera.global_transform.origin
	var mid_exit_fov := cam_rig.camera.fov
	_assert(mid_to_diorama.distance_to(fish_origin) > 0.1 and mid_to_diorama.distance_to(diorama_origin) > 0.1,
		"mid-glide fishing->diorama camera moved smoothly away from fishing pose (moved %.2fm, remaining %.2fm)" % [mid_to_diorama.distance_to(fish_origin), mid_to_diorama.distance_to(diorama_origin)])
	_assert(mid_exit_fov > cam_rig.fov_degrees and mid_exit_fov < FishingView.FOV,
		"mid-glide fishing->diorama FOV interpolates smoothly (got %.2f)" % mid_exit_fov)
	await router.transition_finished
	_assert(str(router.get("current_view")) == "diorama", "router reports diorama view after smooth return")
	_assert(cam_rig.mode == DioramaCamera.ViewMode.DIORAMA, "camera rig returns to DIORAMA mode")
	_assert(not bool(scene._fishing.visible), "fishing 3D scene hides after exit swoop settles")
	_assert(bool(scene._harbor_hud.visible), "harbor HUD restores after exit swoop settles")
	_assert(is_equal_approx(cam_rig.camera.fov, cam_rig.fov_degrees), "diorama camera FOV restores after exit swoop")

	# 2. Fallback path (reduce_motion = true)
	settings.call("set_reduce_motion", true, false)
	_assert(bool(router.call("go_to", "fishing", {"mode": "boat"})), "reduce_motion router transition to fishing starts")
	await router.transition_finished
	_assert(str(router.get("current_view")) == "fishing", "router reaches fishing with reduce_motion = true")
	_assert(not cam_rig.is_transitioning(), "camera does not animate glide with reduce_motion = true")

	_assert(bool(router.call("go_to", "diorama")), "reduce_motion router return to diorama starts")
	await router.transition_finished
	_assert(str(router.get("current_view")) == "diorama", "router returns to diorama with reduce_motion = true")
	_assert(views.size() >= 4, "view_changed fired across both transitions")
	router.disconnect("view_changed", view_cb)


func _test_post_catch_hauling(router: Node, settings: Node, sim: HarborSim, diorama: HarborDiorama, scene: Node) -> void:
	settings.call("set_reduce_motion", true, false)
	sim.unlocks.open_all()
	sim.company.money = 50000.0
	sim.unlock_smoker()
	sim.town.set_project_open("pella_cafe", true)
	# Hire outdoor deckhands so ashore crew are available to haul
	for m: Dictionary in sim.get_available_staff():
		if str(m.get("role", "")) == "deckhand":
			sim.hire_staff(str(m["id"]))
	diorama.sync_all()
	await _frames(3)

	# Enter fishing, finish a session with landed A/B/A catches, then return to diorama
	_assert(bool(router.call("go_to", "fishing", {"mode": "pier"})), "enter fishing for post-catch haul test")
	await router.transition_finished
	await _frames(2)

	var res := CatchResult.new()
	var cod := sim.species_db.get_by_id("cod")
	res.add_catch(cod, 0.98, true) # A
	res.add_catch(cod, 0.55, true) # B/C -> smoker
	res.add_catch(cod, 0.98, true) # A -> cafe lane (odd index when pella_cafe open)
	scene._on_fishing_completed(res)
	await _frames(2)

	_assert(bool(router.call("go_to", "diorama")), "return to diorama after landing catch")
	await router.transition_finished
	await _frames(2)

	_assert(diorama.get_hauling_staff_count() >= 1, "returning with landed catches immediately dispatches ashore hauling")
	var dests := diorama.get_last_haul_destinations()
	_assert(dests.has("cold"), "hauling routes A-grade crate to Cold Store (got %s)" % str(dests))
	_assert(dests.has("smoker"), "hauling routes B/C/D crate to Smoker when unlocked (got %s)" % str(dests))
	_assert(dests.has("cafe_lane"), "hauling routes A-grade crate to Pella's Cafe lane when open (got %s)" % str(dests))
	var tasks := diorama.get_active_haul_tasks()
	_assert(not tasks.is_empty(), "active haul tasks expose grade and destination metadata")


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("USP DIORAMA ASSERT FAILED: " + msg)

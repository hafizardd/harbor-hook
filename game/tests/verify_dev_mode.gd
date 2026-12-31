extends SceneTree
## Issue #220: Opt-in Developer Mode (--dev / F12) overlay for QA and state inspection.
## Verifies zero nodes created when off, demo suppression, F12 toggle, QA state
## actions, Photo Mode hiding, and clean exit via App.quit().
## Run: godot --headless --path game -s res://tests/verify_dev_mode.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("DEV MODE ASSERT FAILED: " + msg)


func _check_saves() -> void:
	var old_dir := SaveGame.save_dir
	var old_v1 := SaveGame.legacy_v1_path
	var base := "user://test_dev_saves"
	SaveGame.save_dir = base + "/real"
	SaveGame.write_file(SaveGame.slot_path("slot_1"), {"version": 2, "meta": {"player_name": "Real"}, "modules": {}})
	DevMode.use_own_saves(base + "/dev")
	_assert(SaveGame.slot_info("slot_1")["player_name"] == "Real", "Dev mode starts with a copy of the real saves")
	SaveGame.write_file(SaveGame.slot_path("slot_1"), {"version": 2, "meta": {"player_name": "Dev"}, "modules": {}})
	_assert(SaveGame.read_file(base + "/real/slot_1.json")["meta"]["player_name"] == "Real", "Saving in dev mode leaves the real save alone")
	SaveGame.save_dir = base + "/real"
	DevMode.use_own_saves(base + "/dev")
	_assert(SaveGame.slot_info("slot_1")["player_name"] == "Dev", "Later starts keep the dev saves")
	for path: String in ["/real/slot_1.json", "/dev/slot_1.json", "/real", "/dev", ""]:
		DirAccess.remove_absolute(base + path)
	SaveGame.save_dir = old_dir
	SaveGame.legacy_v1_path = old_v1


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _run_checks() -> void:
	var app: Node = root.get_node("App")
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	_assert(packed != null, "harbor_spike.tscn loads")
	if packed == null:
		app.call("quit", 1)
		return

	# 1. Off by default: zero dev nodes created.
	DevMode.forced = false
	Demo.forced = false
	_assert(not DevMode.active(), "DevMode is inactive by default")
	var off_scene := packed.instantiate()
	root.add_child(off_scene)
	await _frames(4)
	_assert(off_scene.get_dev_overlay() == null, "no DevOverlay instantiated when --dev is off")
	off_scene.queue_free()
	await _frames(3)

	# 2. Always disabled in Demo mode even if forced.
	DevMode.forced = true
	Demo.forced = true
	_assert(not DevMode.active(), "DevMode stays disabled when Demo.active() is true")
	Demo.forced = false
	_assert(DevMode.active(), "DevMode activates when forced and not in demo")

	# 3. Active in harbor scene: starts collapsed, toggles cleanly, drives all QA states.
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(4)

	var overlay: DevOverlay = scene.get_dev_overlay()
	var sim: HarborSim = scene.sim
	_assert(overlay != null, "DevOverlay instantiated when DevMode is active")
	if overlay != null:
		_assert(not overlay.is_open(), "DevOverlay starts collapsed")
		var ev_tilde := InputEventKey.new()
		ev_tilde.pressed = true
		ev_tilde.keycode = KEY_QUOTELEFT
		ev_tilde.physical_keycode = KEY_QUOTELEFT
		overlay._input(ev_tilde)
		_assert(overlay.is_open(), "DevOverlay opens on backtick/tilde (`) key")
		var ev_f12 := InputEventKey.new()
		ev_f12.pressed = true
		ev_f12.keycode = KEY_F12
		ev_f12.physical_keycode = KEY_F12
		overlay._input(ev_f12)
		_assert(not overlay.is_open(), "DevOverlay closes on F12 key")
		overlay.set_open(true)

		# Economy & harbor
		var start_money := sim.company.money
		overlay.action_add_money()
		_assert(sim.company.money >= start_money + 9999.0, "action_add_money adds $10,000")
		overlay.action_set_tier(3)
		_assert(sim.get_harbor_tier() == 3, "action_set_tier updates harbor tier to 3")
		overlay.action_hire_crew()
		_assert(sim.hired_staff.size() >= 2, "action_hire_crew hires 2 staff")
		overlay.action_toggle_project("pella_cafe")
		_assert(sim.town.is_open("pella_cafe"), "action_toggle_project opens pella_cafe")

		# Crates & spoil
		sim.cold_store.clear()
		overlay.action_spawn_sample_crates()
		_assert(sim.cold_store.size() == 3, "action_spawn_sample_crates spawns 3 sample crates")
		overlay.action_age_crates()
		_assert(int((sim.cold_store[0] as Dictionary).get("days_until_spoil", 4)) == 3, "action_age_crates ages fresh crate by -1d")
		overlay.action_jump_pre_bell()
		var tod := scene.get_node("TimeOfDay") as TimeOfDay
		_assert(tod != null and tod.time > 0.55 and tod.time < 0.65, "action_jump_pre_bell positions clock right before bell")

		# Story, ecology & camera south
		overlay.action_set_story_state("ch3")
		_assert(sim.story.chapter == "ch3", "action_set_story_state sets chapter to ch3")
		overlay.action_set_sea_health(45.0)
		_assert(absf(sim.ecology.get_sea_health() - 45.0) < 0.5, "action_set_sea_health sets sea health to 45%")
		overlay.action_set_story_state("buyout")
		_assert(sim.story.buyout_accepted and sim.story.ending_reached == "C", "buyout preset sets buyout_accepted & ending C")
		overlay.action_set_story_state("ending_a")
		_assert(not sim.story.buyout_accepted and sim.story.ending_reached == "A", "ending_a preset sets ending A")
		overlay.action_look_south()
		_assert(scene.camera_rig.yaw_step == 2, "action_look_south rotates camera to south yaw_step 2")

		# Records, morphs, legendary, special
		overlay.action_add_record_catch()
		_assert(sim.home.inventory.species_records.has("cod"), "action_add_record_catch records cod")
		overlay.action_add_morph_catch()
		_assert(sim.home.inventory.journal.has("mackerel"), "action_add_morph_catch logs mackerel morph")
		overlay.action_mount_legendary()
		_assert(not sim.aquarium.trophies.is_empty(), "action_mount_legendary mounts Old Copperjaw")
		overlay.action_set_cafe_special()
		_assert(sim.kitchen.special == "grilled_mackerel", "action_set_cafe_special sets dish of the week")

		# Season & weather
		overlay.action_set_season(3)
		_assert(sim.get_season() == "winter", "action_set_season switches season to winter")
		overlay.action_set_weather("storm")
		_assert(sim.weather.current_state == "storm", "action_set_weather forces storm weather")

		# Photo mode hides DevOverlay and restores it on close
		var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
		hud.close_panel()
		await _frames(2)
		if scene.open_photo_mode():
			_assert(not overlay.visible, "Photo Mode hides DevOverlay")
			scene.get_photo_mode().close()
			await _frames(2)
			_assert(overlay.visible, "closing Photo Mode restores DevOverlay")

	_check_saves()

	DevMode.forced = false
	scene.queue_free()
	await _frames(4)

	if _failures.is_empty():
		print("DEV_MODE_OK: all %d checks passed" % _checks)
		app.call("quit", 0)
	else:
		printerr("DEV_MODE_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		for f in _failures:
			printerr(" - " + f)
		app.call("quit", 1)

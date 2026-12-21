extends SceneTree
## Headless M5 Polish verification test (procedural audio, main menu, player looks, settings).
## Run with: godot_console --headless --path game -s res://tests/verify_m5_polish.gd

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	# 1. Procedural HarborAudio checks
	# Scripts that use autoloads (Settings, SceneRouter) must be loaded at run
	# time: a -s test script compiles before the autoloads exist.
	var audio: Node = load("res://scripts/harbor_audio.gd").new()
	root.add_child(audio)
	await process_frame

	var names: PackedStringArray = audio.get_stream_names()
	_assert(names.size() >= 6, "Expected at least 6 procedural SFX streams, got %d" % names.size())
	for s in ["cast", "bite", "catch", "snap", "coin", "click"]:
		_assert(names.has(s), "Missing procedural SFX stream: %s" % s)

	# Autoload names do not resolve while a -s test script compiles; fetch the nodes.
	var settings: Node = root.get_node("Settings")
	# Settings autoload owns mute/volumes and round-trips through a ConfigFile (#12)
	var test_settings := "user://test_m5_settings.cfg"
	var was_muted: bool = settings.is_muted()
	audio.set_muted(true, false)
	_assert(audio.muted, "HarborAudio.muted should follow Settings")
	_assert(settings.save_settings(test_settings), "save_settings should succeed")
	settings.set_muted(false, false)
	_assert(settings.load_settings(test_settings), "load_settings should succeed")
	_assert(settings.is_muted(), "Muted setting should round-trip cleanly")
	settings.load_settings()
	settings.set_muted(was_muted, false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_settings))
	audio.queue_free()

	# 2. Main Menu + 3 Looks checks
	var menu_packed := load("res://scenes/main_menu.tscn") as PackedScene
	_assert(menu_packed != null, "main_menu.tscn failed to load")
	if menu_packed != null:
		var menu: Control = menu_packed.instantiate()
		root.add_child(menu)
		await process_frame
		for look in ["oilskin", "knit", "captain"]:
			menu.select_look(look)
			_assert(menu.selected_look == look, "MainMenu should select look '%s'" % look)
		menu.queue_free()

	# 3. HarborSpike applies pending MainMenu look to Owner character
	root.get_node("SceneRouter").set_pending_params({"load_save": false, "player_name": "Captain Test", "player_look": "captain"})
	var harbor_packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	_assert(harbor_packed != null, "harbor_spike.tscn failed to load")
	if harbor_packed != null:
		var harbor := harbor_packed.instantiate()
		root.add_child(harbor)
		await process_frame
		_assert(harbor.sim.player_name == "Captain Test", "HarborSpike should apply pending player_name")
		_assert(harbor.sim.player_look == "captain", "HarborSpike should apply pending player_look")
		harbor.queue_free()

	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("M5 ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M5_POLISH_OK: all checks passed")
		quit(0)
	else:
		printerr("M5_POLISH_FAILED: %d failure(s)" % _failures.size())
		quit(1)

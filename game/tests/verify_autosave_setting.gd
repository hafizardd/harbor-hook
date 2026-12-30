extends SceneTree
## Issue #221 verification: configurable minute-based autosave interval setting
## (Off / 5 min / 10 min / 15 min, default 5 min), periodic autosave timer,
## safe deferral during modals/fishing, SettingsPage UI, and Saves copy.
## Run: godot --headless --path game -s res://tests/verify_autosave_setting.gd

const TEST_SAVE_DIR := "user://test_autosave_setting_saves"
const TEST_SETTINGS_PATH := "user://test_autosave_setting.cfg"

var _checks: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var settings := root.get_node("Settings")
	var old_settings_path: String = str(settings.get("path"))
	var old_save_dir: String = SaveGame.save_dir
	var old_legacy_path: String = SaveGame.legacy_v1_path

	_cleanup_files()
	settings.set("path", TEST_SETTINGS_PATH)
	settings.call("reset_to_defaults")
	settings.call("set_value", "ui/language", "en", false)
	SaveGame.save_dir = TEST_SAVE_DIR
	SaveGame.legacy_v1_path = TEST_SAVE_DIR.path_join("legacy_v1.json")

	_test_settings_persistence(settings)
	await _test_settings_page_ui(settings)
	await _test_periodic_autosave_and_deferral(settings)

	SaveGame.save_dir = old_save_dir
	SaveGame.legacy_v1_path = old_legacy_path
	settings.set("path", old_settings_path)
	settings.call("load_settings")
	settings.call("apply_all")
	_cleanup_files()

	if _failures.is_empty():
		print("AUTOSAVE_SETTING_OK: all %d checks passed" % _checks)
	else:
		for f in _failures:
			printerr("FAIL: ", f)
		print("AUTOSAVE_SETTING_FAILED: %d of %d" % [_failures.size(), _checks])
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _cleanup_files() -> void:
	if DirAccess.dir_exists_absolute(TEST_SAVE_DIR):
		for f in DirAccess.get_files_at(TEST_SAVE_DIR):
			DirAccess.remove_absolute(TEST_SAVE_DIR.path_join(f))
		DirAccess.remove_absolute(TEST_SAVE_DIR)
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(TEST_SETTINGS_PATH)


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _test_settings_persistence(settings: Node) -> void:
	_assert(int(settings.call("get_autosave_minutes")) == 5, "autosave defaults to 5 min")
	settings.call("set_autosave_minutes", 10, true)
	_assert(int(settings.call("get_autosave_minutes")) == 10, "setting 10 min updates value")
	settings.call("reset_to_defaults")
	_assert(int(settings.call("get_autosave_minutes")) == 5, "reset restores 5 min default")
	settings.call("load_settings")
	_assert(int(settings.call("get_autosave_minutes")) == 10, "reloading settings restores persisted 10 min")
	settings.call("set_autosave_minutes", 0, true)
	settings.call("load_settings")
	_assert(int(settings.call("get_autosave_minutes")) == 0, "reloading settings restores persisted Off (0)")
	settings.call("set_autosave_minutes", 99, false)
	_assert(int(settings.call("get_autosave_minutes")) == 5, "invalid interval sanitizes to default 5 min")
	settings.call("set_autosave_minutes", 5, true)


func _test_settings_page_ui(settings: Node) -> void:
	settings.call("set_autosave_minutes", 5, false)
	var page := (load("res://ui/settings_page.gd") as GDScript).new() as Control
	root.add_child(page)
	await _frames(2)
	page.call("open")
	await _frames(2)

	var b0 := page.find_child("Autosave_0", true, false) as Button
	var b5 := page.find_child("Autosave_5", true, false) as Button
	var b10 := page.find_child("Autosave_10", true, false) as Button
	var b15 := page.find_child("Autosave_15", true, false) as Button
	_assert(b0 != null and b5 != null and b10 != null and b15 != null, "SettingsPage shows Off / 5 / 10 / 15 min buttons")
	_assert(b5.button_pressed and not b0.button_pressed, "5 min button is selected by default")
	_assert(b0.text == "Off" and b5.text == "5 min" and b15.text == "15 min", "English autosave labels match (%s, %s, %s)" % [b0.text, b5.text, b15.text])

	b15.pressed.emit()
	_assert(int(settings.call("get_autosave_minutes")) == 15, "clicking 15 min button updates Settings")
	b0.pressed.emit()
	_assert(int(settings.call("get_autosave_minutes")) == 0, "clicking Off button updates Settings")

	# Live language switch updates formatted minute buttons.
	settings.call("set_value", "ui/language", "id", false)
	await _frames(2)
	_assert(b0.text == "Mati" and b5.text == "5 menit", "Indonesian autosave labels update live (%s, %s)" % [b0.text, b5.text])
	settings.call("set_value", "ui/language", "en", false)
	await _frames(2)

	page.queue_free()
	await _frames(2)


func _test_periodic_autosave_and_deferral(settings: Node) -> void:
	settings.call("set_autosave_minutes", 5, false)
	var seed_sim := HarborSim.new(303)
	seed_sim.player_name = "Nora"
	seed_sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED) # a harbor past its first scene
	seed_sim.save_slot("slot_1")
	var router := root.get_node("SceneRouter")
	router.set("_pending_params", {"load_save": true, "load_path": SaveGame.slot_path("slot_1")})

	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	hud.get_dialogue_box().finish()
	await _frames(2)

	var sim: HarborSim = scene.sim
	_assert(sim.autosave_enabled, "autosave is enabled on a normal harbor session with 5 min interval")

	var reasons: Array[String] = []
	sim.game_saved.connect(func(_slot: String, reason: String) -> void: reasons.append(reason))

	# Under threshold: no periodic save yet.
	scene.call("_tick_periodic_autosave", 299.0)
	_assert(reasons.is_empty(), "no periodic autosave before 5 min elapses")

	# Crosses 5 min in diorama: writes autosave and resets elapsed.
	scene.call("_tick_periodic_autosave", 2.0)
	_assert(reasons == ["periodic"], "periodic autosave fires once 5 min elapses (got %s)" % [reasons])
	_assert(FileAccess.file_exists(SaveGame.slot_path(SaveGame.AUTOSAVE_SLOT)), "autosave file exists on disk")
	_assert(is_zero_approx(float(scene.get("_autosave_elapsed"))), "elapsed timer resets after periodic autosave")

	# Manual save resets timer.
	reasons.clear()
	scene.call("_tick_periodic_autosave", 240.0)
	sim.save_slot("slot_1")
	_assert(is_zero_approx(float(scene.get("_autosave_elapsed"))), "manual save resets periodic autosave timer")

	# Defer while pause/modal is open, then save once closed.
	reasons.clear()
	hud.open_harbor_menu()
	await _frames(2)
	scene.call("_tick_periodic_autosave", 305.0)
	_assert(reasons.is_empty() and bool(scene.get("_autosave_due")), "periodic autosave defers while modal is open")
	hud.close_harbor_menu()
	await _frames(2)
	scene.call("_tick_periodic_autosave", 0.1)
	_assert(reasons == ["periodic"], "deferred periodic autosave writes right after modal closes (got %s)" % [reasons])

	# Defer while fishing, then save once back in diorama.
	reasons.clear()
	var cam := scene.get_node("DioramaCamera") as DioramaCamera
	cam.mode = DioramaCamera.ViewMode.FISHING
	scene.call("_tick_periodic_autosave", 305.0)
	_assert(reasons.is_empty() and bool(scene.get("_autosave_due")), "periodic autosave defers while fishing")
	cam.mode = DioramaCamera.ViewMode.DIORAMA
	scene.call("_tick_periodic_autosave", 0.1)
	_assert(reasons == ["periodic"], "deferred periodic autosave writes once back in harbor (got %s)" % [reasons])

	# Turning autosave Off disables periodic and sim autosave, and updates Saves copy.
	reasons.clear()
	settings.call("set_autosave_minutes", 0, false)
	_assert(not sim.autosave_enabled, "setting Off disables sim.autosave_enabled live")
	scene.call("_tick_periodic_autosave", 600.0)
	_assert(reasons.is_empty(), "Off suppresses periodic autosave")
	hud.open_panel("saves")
	await _frames(2)
	var saves_txt := _all_text(hud.get_panel("saves"))
	_assert(saves_txt.contains("Autosave is off"), "SavesPanel reports autosave off (%s)" % saves_txt)
	hud.close_panel()

	# Switching to 10 min re-enables and honors the 10 min interval.
	settings.call("set_autosave_minutes", 10, false)
	_assert(sim.autosave_enabled, "switching back to 10 min re-enables autosave")
	hud.open_panel("saves")
	await _frames(2)
	var saves_txt_10 := _all_text(hud.get_panel("saves"))
	_assert(saves_txt_10.contains("every 10 min"), "SavesPanel reports 10 min interval (%s)" % saves_txt_10)
	hud.close_panel()
	scene.call("_tick_periodic_autosave", 305.0)
	_assert(reasons.is_empty(), "10 min interval does not fire at 5 min")
	scene.call("_tick_periodic_autosave", 300.0)
	_assert(reasons == ["periodic"], "10 min interval fires at 10 min (got %s)" % [reasons])

	scene.queue_free()
	await _frames(3)


func _all_text(node: Node) -> String:
	var out: Array[String] = []
	if node is Label:
		out.append((node as Label).text)
	for c in node.get_children():
		out.append(_all_text(c))
	return " ".join(out)

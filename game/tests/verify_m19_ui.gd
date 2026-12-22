extends SceneTree
## M19 pre-release fixes, UI and world: pause (#134), harbor menu (#136),
## settings page (#133), retrieve chips (#135) and the capped water glints (#150).
## Run: godot --headless --path game -s res://tests/verify_m19_ui.gd

const TEST_SLOT := "slot_3"
const TEST_DIR := "user://test_m19_saves"

var _checks: int = 0
var _failures: Array[String] = []
var _scene: Node
var _hud: HarborHUD


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	SaveGame.save_dir = TEST_DIR # never the player's own saves
	_clear_saves()
	await _test_settings_page()
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(4)
	_hud = _scene.get_node("HUD/HarborHUD") as HarborHUD
	_hud.get_dialogue_box().finish()
	await _frames(2)
	await _test_pause()
	await _test_harbor_menu()
	await _test_retrieve_chips()
	_test_water()
	_scene.queue_free()
	await _frames(3)
	_clear_saves()
	if _failures.is_empty():
		print("M19_UI_OK: all %d checks passed" % _checks)
	else:
		for f in _failures:
			printerr("FAIL: ", f)
		print("M19_UI_FAILED: %d of %d" % [_failures.size(), _checks])
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _clear_saves() -> void:
	if DirAccess.dir_exists_absolute(TEST_DIR):
		for f in DirAccess.get_files_at(TEST_DIR):
			DirAccess.remove_absolute(TEST_DIR.path_join(f))
		DirAccess.remove_absolute(TEST_DIR)


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = down
		root.push_input(ev)
	await _frames(2)


func _test_settings_page() -> void:
	var menu: Node = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await _frames(3)
	var settings := menu.find_child("SettingsBtn", true, false) as Button
	settings.pressed.emit()
	await _frames(4)
	var card := menu.find_child("SubViewCard", true, false) as Control
	var scroll := menu.find_child("SettingsScroll", true, false) as ScrollContainer
	var view := menu.get_viewport().get_visible_rect()
	_assert(view.encloses(card.get_global_rect()), "the settings card fits the window (%s in %s)" % [card.get_global_rect(), view])
	# Tab walks through every setting, and the list scrolls to the focused one.
	var want: Array[Control] = []
	for node in menu.find_child("SettingsBox", true, false).find_children("*", "", true, false):
		if node is CheckButton or node is HSlider:
			want.append(node as Control)
	_assert(want.size() >= 13, "all settings are listed (%d)" % want.size())
	var seen: Array[Control] = []
	var hidden: Array[String] = []
	for _i in want.size() + 4:
		await _key(KEY_TAB)
		var focus := root.gui_get_focus_owner()
		if want.has(focus) and not seen.has(focus):
			seen.append(focus)
			if not scroll.get_global_rect().grow(1.0).encloses(focus.get_global_rect()):
				hidden.append(str(focus))
	_assert(seen.size() == want.size(), "Tab reaches every setting (%d of %d)" % [seen.size(), want.size()])
	_assert(hidden.is_empty(), "a focused setting is scrolled into view: %s" % [hidden])
	await _key(KEY_ESCAPE)
	_assert(not scroll.is_visible_in_tree() and settings.is_visible_in_tree(), "Esc returns to the main page")
	_assert(root.gui_get_focus_owner() == settings, "focus returns to the Settings button")
	menu.queue_free()
	await _frames(3)


func _test_pause() -> void:
	var tod: TimeOfDay = _scene._time_of_day
	var sim: HarborSim = _scene.sim
	_hud.set_speed(1)
	await _frames(2)
	var t := tod.time
	await _frames(10)
	_assert(tod.time != t, "the light moves while the clock runs")
	await _key(KEY_SPACE)
	_assert(_hud.is_clock_stopped() and _scene.is_world_paused(), "Space pauses")
	await _frames(2)
	t = tod.time
	var day := sim.calendar.total_days
	await _frames(40)
	_assert(tod.time == t, "the day-night cycle stands still while paused")
	_assert(sim.calendar.total_days == day, "no day passes while paused")
	var owner_anim: CharacterAnimator = _scene._owner_anim
	_assert(owner_anim.is_frozen(), "the crew hold still while paused")
	_hud.step_day()
	await _frames(2)
	_assert(sim.calendar.total_days == day + 1 and not _scene.is_world_paused(), "+1d plays the step out while paused")
	if _hud.is_modal_open():
		_hud._modal.visible = false
	_hud._step_beat = 0.0
	await _frames(2)
	_assert(_scene.is_world_paused() and owner_anim.is_frozen(), "the harbor holds still again after the step")
	await _key(KEY_SPACE)
	await _frames(2)
	_assert(not _scene.is_world_paused() and not owner_anim.is_frozen(), "Space resumes")


func _test_harbor_menu() -> void:
	_hud.get_dialogue_box().finish()
	_hud.set_speed(1)
	_hud.open_panel("market")
	await _key(KEY_ESCAPE)
	_assert(_hud.get_active_panel() == "" and not _hud.is_modal_open(), "Esc closes a panel first")
	await _key(KEY_ESCAPE)
	_assert(_hud.is_modal_open() and _hud.is_clock_stopped(), "Esc opens the harbor menu and pauses")
	_assert(root.gui_get_focus_owner() != null and root.gui_get_focus_owner().name == "MenuKeepPlaying", "the safe choice has focus")
	await _key(KEY_ESCAPE)
	_assert(not _hud.is_modal_open() and not _hud.is_clock_stopped(), "Esc closes it and the clock runs on")

	# Settings inside the pause menu.
	await _key(KEY_ESCAPE)
	(_hud.find_child("MenuSettings", true, false) as Button).pressed.emit()
	await _frames(3)
	var page := _hud.find_child("SettingsPage", true, false) as SettingsPage
	var modal := _hud._modal as Control
	_assert(page.is_visible_in_tree() and _hud.is_clock_stopped(), "the harbor menu opens the settings, still paused")
	_assert(_hud.get_viewport_rect().encloses(modal.get_global_rect()), "the settings fit the window (%s)" % modal.get_global_rect())
	var store := root.get_node("Settings")
	var quality: Variant = store.call("get_value", "video/effects_quality")
	for level: String in ["low", "high"]:
		store.call("set_value", "video/effects_quality", level, false)
		_assert(_scene.sun_light.shadow_enabled == (level == "high"), "%s effects apply live in the harbor" % level)
	store.call("set_value", "video/effects_quality", quality, false)
	await _key(KEY_ESCAPE)
	_assert(not page.visible and _hud.is_modal_open(), "Esc goes back to the harbor menu")
	_assert(root.gui_get_focus_owner().name == "MenuSettings", "focus returns to its Settings button")
	await _key(KEY_ESCAPE)
	_assert(not _hud.is_modal_open() and not _hud.is_clock_stopped(), "a second Esc plays on")

	_hud.set_speed(0)
	(_hud.find_child("HarborMenuButton", true, false) as Button).pressed.emit()
	await _frames(2)
	_assert(_hud.is_modal_open(), "the top bar button opens it")
	_hud.close_harbor_menu()
	_assert(_hud.is_clock_stopped(), "a paused harbor stays paused after the menu")

	# Leaving: count the requests instead of changing scene.
	_hud.main_menu_requested.disconnect(_scene._on_main_menu_requested)
	var asked: Array[int] = [0]
	_hud.main_menu_requested.connect(func() -> void: asked[0] += 1)
	var sim: HarborSim = _scene.sim
	sim.current_slot = TEST_SLOT
	_hud.open_harbor_menu()
	(_hud.find_child("MenuReturnToTitle", true, false) as Button).pressed.emit()
	(_hud.find_child("MenuLeave", true, false) as Button).pressed.emit()
	_assert(asked[0] == 1 and not bool(SaveGame.slot_info(TEST_SLOT)["exists"]), "Leave Without Saving leaves and writes nothing")
	await _frames(2)
	_hud.open_harbor_menu()
	(_hud.find_child("MenuReturnToTitle", true, false) as Button).pressed.emit()
	(_hud.find_child("MenuSaveAndLeave", true, false) as Button).pressed.emit()
	_assert(asked[0] == 2 and bool(SaveGame.slot_info(TEST_SLOT)["exists"]), "Save and Leave writes the slot, then leaves")
	await _frames(2)


func _test_retrieve_chips() -> void:
	_scene.enter_view("fishing", {"mode": "pier"})
	var c: FishingController = (_scene.get_node("HarborWorld/Fishing3D") as Fishing3D).controller
	var fhud := _scene.find_children("*", "FishingHUD", true, false)[0] as FishingHUD
	for _i in 900:
		if c.state == FishingController.State.READ:
			break
		await process_frame
	c.pond.agents.clear()
	c.release_cast(0.7)
	for _i in 900:
		if c.state == FishingController.State.RETRIEVE:
			break
		await process_frame
	await _frames(3)
	var names: Array[String] = []
	var best: Array[String] = []
	for chip in fhud._ctrl_chips:
		_assert((chip["key_lbl"] as Label).text != "" and (chip["effect_lbl"] as Label).text != "", "each chip names its input and effect")
		names.append((chip["action_lbl"] as Label).text)
		if (chip["best_pill"] as Control).visible:
			best.append((chip["action_lbl"] as Label).text)
	_assert(names == ["Steady", "Twitch", "Pause"], "one name per style: %s" % [names])
	_assert(best.size() == 1 and "Best: %s" % best[0] == fhud._lure_best_lbl.text, "the Best tag matches the lure card (%s, %s)" % [best, fhud._lure_best_lbl.text])
	_assert((fhud._ctrl_chips[0]["key_lbl"] as Label).text.contains("LMB / Space"), "the first chip names the button")
	c.assists["toggle_reel"] = true
	await _frames(3)
	_assert((fhud._ctrl_chips[0]["key_lbl"] as Label).text.begins_with("Click"), "the click-to-reel assist gets its own wording")
	_assert(not fhud._controls_bar.get_global_rect().intersects(fhud._lure_button_card.get_global_rect()), "the chips clear the lure card")
	c.assists["toggle_reel"] = false


## The glare itself needs a renderer (tools/capture_m19.gd); this guards the cap.
func _test_water() -> void:
	var code := (load("res://shaders/harbor_water.gdshader") as Shader).code
	_assert(code.contains("void light()") and not code.contains("specular_schlick_ggx"), "water glints use the capped light, not a full sun mirror")

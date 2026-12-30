extends SceneTree
## M20 stream A verification: main menu (#163), pause menu & modal input lock
## (#164), top-bar button states & clipping (#165), quest complete modal &
## modal queue (#167).
## Run: godot --headless --path game -s res://tests/verify_m20_menus.gd

const TEST_DIR := "user://test_m20_menus_saves"

var _checks: int = 0
var _failures: Array[String] = []
var _scene: Node
var _hud: HarborHUD


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var settings := root.get_node("Settings")
	var old_lang: String = str(settings.call("get_value", "ui/language"))
	settings.call("set_value", "ui/language", "en", false)
	SaveGame.save_dir = TEST_DIR
	SaveGame.legacy_v1_path = TEST_DIR.path_join("legacy_v1.json")
	_clear_saves()

	await _test_main_menu_empty_and_layout()
	_seed_saves()
	await _test_main_menu_flows()

	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(4)
	_hud = _scene.get_node("HUD/HarborHUD") as HarborHUD
	_hud.get_dialogue_box().finish()
	await _frames(2)

	await _test_pause_menu_and_input_lock()
	await _test_topbar_buttons_and_states()
	await _test_levelup_burst_and_guide_vs_chart()
	await _test_quest_complete_and_queue()

	_scene.queue_free()
	await _frames(3)
	_clear_saves()
	settings.call("set_value", "ui/language", old_lang, false)
	if _failures.is_empty():
		print("M20_MENUS_OK: all %d checks passed" % _checks)
	else:
		for f in _failures:
			printerr("FAIL: ", f)
		print("M20_MENUS_FAILED: %d of %d" % [_failures.size(), _checks])
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _clear_saves() -> void:
	if DirAccess.dir_exists_absolute(TEST_DIR):
		for f in DirAccess.get_files_at(TEST_DIR):
			DirAccess.remove_absolute(TEST_DIR.path_join(f))
		DirAccess.remove_absolute(TEST_DIR)


func _seed_saves() -> void:
	var s1 := HarborSim.new(101)
	s1.player_name = "Astrid"
	s1.company.money = 1240.0
	s1.calendar.day_of_season = 9
	s1.save_slot("slot_1")
	var s2 := HarborSim.new(202)
	s2.player_name = "Bjorn"
	s2.company.money = 530.0
	s2.calendar.day_of_season = 4
	s2.save_slot("slot_2")
	s2.autosave("weekly")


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


func _test_main_menu_empty_and_layout() -> void:
	root.size = Vector2i(1280, 720)
	var menu: Control = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate() as Control
	root.add_child(menu)
	await _frames(4)
	_assert(menu.get_node_or_null("Center/Card") == null, "no old centered card on main menu")
	_assert(menu.get_node_or_null("LeftScrim") != null, "left scrim exists for readability across day cycle")
	var nav := menu.find_child("NavColumn", true, false) as Control
	var title := menu.find_child("Title", true, false) as Label
	var cont_btn := menu.get("continue_btn") as Button
	var new_b := menu.get("new_btn") as Button
	_assert(nav != null and title != null, "title and nav column exist")
	_assert(title.get_global_rect().end.x < 640.0 and nav.get_global_rect().end.x < 640.0, "title and nav stay on the left half at 1280x720")
	_assert(cont_btn.disabled, "Continue is disabled when no save exists")
	var hint := menu.find_child("ContinueHint", true, false) as Label
	_assert(hint != null and hint.is_visible_in_tree() and hint.text != "", "disabled Continue explains why")
	_assert(cont_btn.tooltip_text != "", "disabled Continue has a tooltip reason")

	# Check 2560x1440 layout stays left-aligned and uncluttered.
	root.size = Vector2i(2560, 1440)
	await _frames(3)
	_assert(nav.get_global_rect().end.x < 640.0, "nav stays left-aligned at 2560x1440")
	root.size = Vector2i(1280, 720)
	await _frames(2)

	# New Harbor sub-view with no occupied slots.
	var old_reduce_menu := bool(root.get_node("Settings").call("is_reduce_motion"))
	root.get_node("Settings").call("set_value", "ui/reduce_motion", true, false)
	new_b.pressed.emit()
	await _frames(3)
	var card := menu.find_child("SubViewCard", true, false) as Control
	_assert(str(menu.get("current_view")) == "new" and card.visible, "New Harbor opens Skipper Setup sub-view")
	_assert(menu.get_viewport_rect().encloses(card.get_global_rect()), "Skipper Setup fits 1280x720")
	_assert(card.get_global_rect().end.x < 640.0, "Skipper Setup stays on the left, keeping pier clear")
	# Skipper preview stays centered inside the open right area beside the setup card (#222).
	var bcam := menu.get("_backdrop_cam") as Camera3D
	var preview_root := menu.get("_preview_root") as Node3D
	_assert(bcam != null and preview_root != null, "main menu exposes backdrop camera and skipper preview")
	if bcam != null and preview_root != null:
		var skipper_pos := preview_root.global_position
		var vp_size := Vector2(bcam.get_viewport().get_visible_rect().size)
		var feet_pt := bcam.unproject_position(skipper_pos)
		var torso_pt := bcam.unproject_position(skipper_pos + Vector3(0.0, 0.72, 0.0))
		var hat_pt := bcam.unproject_position(skipper_pos + Vector3(0.0, 1.48, 0.0))
		var x_norm := torso_pt.x / maxf(vp_size.x, 1.0)
		var hat_y := hat_pt.y / maxf(vp_size.y, 1.0)
		var feet_y := feet_pt.y / maxf(vp_size.y, 1.0)
		var card_right_norm := card.get_global_rect().end.x / maxf(menu.get_viewport_rect().size.x, 1.0)
		_assert(not bcam.is_position_behind(skipper_pos), "skipper preview sits in front of camera")
		_assert(x_norm > card_right_norm + 0.14 and x_norm < 0.80, "skipper preview is centered in open right half (x_norm=%.3f, card_end=%.3f)" % [x_norm, card_right_norm])
		_assert(hat_y > 0.12 and feet_y < 0.86, "skipper preview stays vertically framed with headroom and feet visible (hat=%.3f, feet=%.3f)" % [hat_y, feet_y])
	root.get_node("Settings").call("set_value", "ui/reduce_motion", old_reduce_menu, false)
	var creator := menu.get("look_creator") as LookCreator
	(creator.find_child("Next_outfit", true, false) as Button).pressed.emit()
	(creator.find_child("skin_4", true, false) as Button).pressed.emit()
	await _frames(2)
	var made := CharacterLook.owner_choice(str(menu.get("selected_look")))
	_assert(made[4] == 1 and made[2] == 4, "the creator changes outfit and skin (%s)" % str(made))
	(menu.get("surprise_btn") as Button).pressed.emit()
	await _frames(2)
	_assert(CharacterLook.owner_choice(str(menu.get("selected_look"))) != made, "Surprise me makes someone else")
	var picker := menu.find_child("NewSlotPicker", true, false) as SaveSlotPicker
	_assert(picker != null and picker.find_child("Slot_autosave", true, false) == null, "New Harbor picker lists slots 1-3 without autosave")
	_assert(picker.selected == "slot_1", "first free slot is pre-selected")
	var confirmed: Array[String] = []
	picker.write_confirmed.connect(func(s: String) -> void: confirmed.append(s))
	# The signal would really start a harbor, whose dialogue then steals focus in later checks.
	picker.write_confirmed.disconnect(Callable(menu, "_launch_new_harbor"))
	picker.request_write("slot_1")
	_assert(confirmed == ["slot_1"] and not picker.is_asking(), "empty slot writes immediately without prompt")
	await _key(KEY_ESCAPE)
	_assert(str(menu.get("current_view")) == "home", "Esc returns from Skipper Setup to home")
	menu.queue_free()
	await _frames(3)


func _test_main_menu_flows() -> void:
	var menu: Control = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate() as Control
	root.add_child(menu)
	await _frames(4)
	var cont_btn := menu.get("continue_btn") as Button
	var new_b := menu.get("new_btn") as Button
	var settings_b := menu.get("settings_btn") as Button
	_assert(not cont_btn.disabled, "Continue is enabled when saves exist")
	var hint := menu.find_child("ContinueHint", true, false) as Label
	_assert(not hint.is_visible_in_tree(), "disabled Continue hint hides when saves exist")

	# Load picker shows Slots 1-3 + Autosave with metadata.
	cont_btn.pressed.emit()
	await _frames(3)
	_assert(str(menu.get("current_view")) == "load", "Continue opens Load Slot Picker")
	var load_picker := menu.find_child("LoadSlotPicker", true, false) as SaveSlotPicker
	for s: String in ["slot_1", "slot_2", "slot_3", "autosave"]:
		_assert(load_picker.find_child("Slot_" + s, true, false) != null, "Load picker lists %s" % s)
	var s1_card := load_picker.find_child("Slot_slot_1", true, false) as Control
	var s1_text := _all_text(s1_card)
	_assert(s1_text.contains("Astrid") and s1_text.contains("$1,240"), "slot card shows skipper name and cash (%s)" % s1_text)
	var s1_time := s1_card.find_child("SlotTime", true, false) as Label
	_assert(s1_time != null and s1_time.text != "", "slot card shows local timestamp")
	var s3_btn := load_picker.find_child("SlotPick_slot_3", true, false) as Button
	_assert(s3_btn != null and s3_btn.disabled, "empty slot is disabled in Load picker")
	await _key(KEY_ESCAPE)
	_assert(str(menu.get("current_view")) == "home" and root.gui_get_focus_owner() == cont_btn, "Esc returns to home and restores Continue focus (view %s, focus %s, continue disabled %s)" % [menu.get("current_view"), root.gui_get_focus_owner(), cont_btn.disabled])

	# Overwrite confirmation on occupied slot in Skipper Setup.
	new_b.pressed.emit()
	await _frames(3)
	var new_picker := menu.find_child("NewSlotPicker", true, false) as SaveSlotPicker
	var sb := menu.get("start_btn") as Button
	_assert(new_picker.selected == "slot_3", "first free slot (slot_3) selected when 1 & 2 occupied")
	(menu.get("next_btn") as Button).pressed.emit()
	await _frames(2)
	_assert(root.gui_get_focus_owner() == sb and not (menu.get("name_input") as Control).is_visible_in_tree(), "Next shows the harbor step")
	new_picker.select("slot_1")
	await _frames(2)
	sb.pressed.emit()
	await _frames(2)
	_assert(new_picker.is_asking(), "occupied slot asks inline confirmation before overwrite")
	_assert(sb.disabled, "Set Sail disables while overwrite confirmation is open")
	_assert(new_picker.find_child("SlotConfirm", true, false) != null, "overwrite confirmation has confirm button")
	await _key(KEY_ESCAPE)
	_assert(str(menu.get("current_view")) == "new" and not new_picker.is_asking(), "first Esc cancels overwrite question without leaving setup")
	_assert(not sb.disabled, "Set Sail re-enables after canceling overwrite question")
	await _key(KEY_ESCAPE)
	_assert(str(menu.get("current_view")) == "new" and (menu.get("name_input") as Control).is_visible_in_tree(), "second Esc goes back to the character")
	await _key(KEY_ESCAPE)
	_assert(str(menu.get("current_view")) == "home", "third Esc leaves setup")

	# Arrow navigation moves between nav buttons.
	cont_btn.grab_focus()
	await _frames(1)
	await _key(KEY_DOWN)
	_assert(root.gui_get_focus_owner() == new_b, "Down arrow moves from Continue to New Harbor (got %s)" % [root.gui_get_focus_owner()])
	await _key(KEY_DOWN)
	_assert(root.gui_get_focus_owner() == settings_b, "Down arrow moves from New Harbor to Settings (got %s)" % [root.gui_get_focus_owner()])
	menu.queue_free()
	await _frames(3)


func _test_pause_menu_and_input_lock() -> void:
	var sim: HarborSim = _scene.sim
	sim.current_slot = "slot_1"
	_hud.set_speed(2)
	await _frames(2)
	var cam := _scene.get_node("DioramaCamera") as DioramaCamera
	var start_yaw := cam._target_yaw_deg
	var start_panel := _hud.get_active_panel()

	_hud.open_harbor_menu()
	await _frames(3)
	_assert(_hud.is_modal_open() and _hud.is_clock_stopped() and _scene.is_world_paused(), "pause menu freezes clock and world")
	var backdrop := _hud.find_child("ModalBackdrop", true, false) as ColorRect
	_assert(backdrop != null and backdrop.visible and backdrop.mouse_filter == Control.MOUSE_FILTER_STOP, "dim input-blocking backdrop is active")
	_assert(not backdrop.mouse_force_pass_scroll_events, "backdrop blocks scroll wheel")
	_assert(cam._input_locked, "camera input is locked while pause menu is up")
	var root_margin := _hud.find_child("RootMargin", true, false) as Control
	if root_margin == null:
		root_margin = _hud._root_margin
	_assert(root_margin.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED, "background HUD layers ignore keyboard focus")

	# Header and layout checks.
	var hdr := _hud.find_child("MenuHeader", true, false) as Control
	_assert(hdr != null and _all_text(hdr).contains(sim.player_name), "pause header shows skipper name")
	var badge := _hud.find_child("MenuSlotBadge", true, false) as Control
	_assert(badge != null and _all_text(badge).contains("Slot 1"), "pause header shows active slot badge")
	var settings_b := _hud.find_child("MenuSettings", true, false) as Button
	var help_b := _hud.find_child("MenuHelp", true, false) as Button
	_assert(is_equal_approx(settings_b.global_position.y, help_b.global_position.y), "Settings and Help sit side by side")

	# Hotkeys behind the modal are blocked. Clear focus first for KEY_SPACE so
	# it tests the pause shortcut rather than pressing the focused Resume button.
	for code: Key in [KEY_F, KEY_M, KEY_G, KEY_B, KEY_J, KEY_H, KEY_Q, KEY_E]:
		await _key(code)
	var old_focus := root.gui_get_focus_owner()
	if old_focus != null:
		old_focus.release_focus()
	await _key(KEY_SPACE)
	_assert(_hud.is_modal_open() and _hud.get_active_panel() == start_panel and not _hud.is_sea_chart_open(), "hotkeys are blocked behind pause menu")
	_assert(is_equal_approx(cam._target_yaw_deg, start_yaw), "camera rotate keys are blocked behind pause menu")

	# Resume restores exact prior speed (2x).
	await _key(KEY_ESCAPE)
	_assert(not _hud.is_modal_open() and _hud._speed_level == 2, "Resume restores exact prior speed (2x)")
	_assert(not cam._input_locked and root_margin.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_INHERITED, "closing restores camera and HUD focus")

	# Paused harbor stays paused after Resume.
	_hud.set_speed(0)
	_hud.open_harbor_menu()
	await _frames(2)
	_hud.close_harbor_menu()
	await _frames(2)
	_assert(_hud._speed_level == 0 and _hud.is_clock_stopped(), "paused harbor stays paused after Resume")

	# Return to Title skips unsaved prompt when cleanly saved.
	_hud.main_menu_requested.disconnect(_scene._on_main_menu_requested)
	var left_count: Array[int] = [0]
	var leave_cb := func() -> void: left_count[0] += 1
	_hud.main_menu_requested.connect(leave_cb)
	_hud.mark_saved()
	_hud.open_harbor_menu()
	await _frames(2)
	(_hud.find_child("MenuReturnToTitle", true, false) as Button).pressed.emit()
	_assert(left_count[0] == 1 and not _hud.is_modal_open(), "clean harbor returns to title without unsaved prompt")

	# Dirty harbor asks with slot picker before leaving.
	sim.company.money += 15.0
	_hud.open_harbor_menu()
	await _frames(2)
	(_hud.find_child("MenuReturnToTitle", true, false) as Button).pressed.emit()
	await _frames(2)
	_assert(left_count[0] == 1 and _hud.find_child("MenuSaveAndLeave", true, false) != null, "dirty harbor prompts Save before you go")
	await _key(KEY_ESCAPE)
	_assert(_hud.is_modal_open() and _hud.find_child("MenuKeepPlaying", true, false) != null, "Esc returns from leave prompt to pause home")
	_hud.close_harbor_menu()
	_hud.main_menu_requested.disconnect(leave_cb)

	# Save / Load inside Pause Menu uses SaveSlotPicker with overwrite prompt.
	_hud.open_harbor_menu()
	await _frames(2)
	(_hud.find_child("MenuSaves", true, false) as Button).pressed.emit()
	await _frames(2)
	var pause_picker := _hud.find_child("SaveSlotPicker", true, false) as SaveSlotPicker
	_assert(pause_picker != null, "pause Save/Load opens shared SaveSlotPicker")
	pause_picker.request_write("slot_1")
	await _frames(2)
	_assert(pause_picker.is_asking(), "saving over occupied slot asks inline confirmation")
	await _key(KEY_ESCAPE)
	_assert(not pause_picker.is_asking(), "Esc cancels overwrite question inside Save/Load")
	_hud.close_harbor_menu()

	# Top-bar SaveLoadButton opens SavesPanel using the same SaveSlotPicker.
	(_hud.find_child("SaveLoadButton", true, false) as Button).pressed.emit()
	await _frames(2)
	var panel := _hud.get_panel("saves")
	_assert(panel != null and panel.find_child("SaveSlotPicker", true, false) != null, "top-bar Save button uses shared SaveSlotPicker")
	_hud.close_panel()


func _test_topbar_buttons_and_states() -> void:
	await _frames(3)
	var icon_only := ["PauseButton", "SaveLoadButton", "HarborMenuButton"]
	var all_btns: Array[Button] = []
	for nm: String in ["PauseButton", "SpeedCycleButton", "StepDayButton", "SaveLoadButton", "HarborMenuButton"]:
		var b := _hud.find_child(nm, true, false) as Button
		if b != null:
			all_btns.append(b)
	if _hud._day_night_btn != null:
		all_btns.append(_hud._day_night_btn)
		icon_only.append(str(_hud._day_night_btn.name))

	var states: Array[String] = ["normal", "hover", "pressed", "hover_pressed", "disabled"]
	for b in all_btns:
		if icon_only.has(str(b.name)) or b.text == "":
			_assert(b.icon_alignment == HORIZONTAL_ALIGNMENT_CENTER, "icon button %s centers its icon" % b.name)
		var base_sb := b.get_theme_stylebox("normal") as StyleBoxFlat
		_assert(base_sb != null, "%s has normal StyleBoxFlat" % b.name)
		if base_sb == null:
			continue
		for st: String in states:
			var sb := b.get_theme_stylebox(st) as StyleBoxFlat
			_assert(sb != null, "%s overrides %s state" % [b.name, st])
			if sb == null:
				continue
			var same_margins := is_equal_approx(sb.content_margin_left, base_sb.content_margin_left) \
				and is_equal_approx(sb.content_margin_right, base_sb.content_margin_right) \
				and is_equal_approx(sb.content_margin_top, base_sb.content_margin_top) \
				and is_equal_approx(sb.content_margin_bottom, base_sb.content_margin_bottom)
			_assert(same_margins, "%s keeps identical margins in %s state" % [b.name, st])
		# Measure live rect & minimum size with normal vs pressed/hover_pressed state swaps.
		var base_rect := b.get_global_rect()
		var base_min := b.get_combined_minimum_size()
		var old_pressed := b.button_pressed
		b.button_pressed = not old_pressed
		await _frames(1)
		_assert(b.get_global_rect().is_equal_approx(base_rect), "%s rect does not shift when toggled" % b.name)
		_assert(b.get_combined_minimum_size().is_equal_approx(base_min), "%s min size does not change when toggled" % b.name)
		b.button_pressed = old_pressed
		await _frames(1)


func _test_levelup_burst_and_guide_vs_chart() -> void:
	# Level-up burst on left-edge pill stays inside viewport bounds.
	var motion := _hud.get_motion()
	var old_reduce := bool(root.get_node("Settings").call("is_reduce_motion"))
	root.get_node("Settings").call("set_value", "ui/reduce_motion", false, false)
	var edge_pill := _hud._money_lbl.get_parent() as Control
	motion.play_level_up_burst(edge_pill, "Lv.5!")
	await _frames(1)
	var vp_rect := _hud.get_viewport_rect()
	for child in motion.get_children():
		if child is Label:
			var r := (child as Control).get_global_rect()
			_assert(vp_rect.encloses(r), "level-up tag stays inside viewport (%s in %s)" % [r, vp_rect])
	root.get_node("Settings").call("set_value", "ui/reduce_motion", old_reduce, false)

	# Gunnar tip pill clears the Sea Chart top border at 1280x720 and 2560x1440.
	var guide := _hud.guide
	guide.skip()
	guide._offer({"id": "test_chart", "title": "Chart", "text": "Pick a ground to see its fish.", "panel": "chart"})
	_hud.open_sea_chart()
	for sz: Vector2i in [Vector2i(1280, 720), Vector2i(2560, 1440)]:
		root.size = sz
		await _frames(5)
		var chart_rect := _hud._sea_chart.get_global_rect()
		var tip_card := guide.find_child("GuideCard", true, false) as Control
		if tip_card != null and tip_card.is_visible_in_tree():
			_assert(tip_card.get_global_rect().end.y <= chart_rect.position.y + 1.0, "Gunnar tip pill clears Sea Chart top edge at %s (%s vs %s)" % [sz, tip_card.get_global_rect().end.y, chart_rect.position.y])
	guide.confirm_tip()
	_hud.close_sea_chart()
	root.size = Vector2i(1280, 720)
	await _frames(2)


func _test_quest_complete_and_queue() -> void:
	_hud.set_speed(2)
	await _frames(2)
	# Quest complete waits behind dialogue.
	var dbox := _hud.get_dialogue_box()
	dbox.start_dialogue("s2_the_shack")
	var q1 := {"id": "q1", "type": "story", "chapter": "ch1", "title": "First Lines Out", "objectives": [{"label": "Catch 3 cod"}]}
	var r1 := {"money": 120.0, "know_how": 5, "reputation": 0.25, "hearts": {"gunnar": 1.0}, "next_quest_title": "Smoke on the Pier", "unlocks": ["Smoker"]}
	var q2 := {"id": "q2", "type": "side", "title": "Dinner for Ingrid", "objectives": [{"label": "Bring 2 herring"}]}
	var r2 := {"money": 65.0, "know_how": 2}
	_hud._on_quest_completed(q1, r1)
	_hud._on_quest_completed(q2, r2)
	await _frames(3)
	_assert(not _hud.is_modal_open(), "quest completion modal waits while dialogue is playing")

	# Dialogue finishes -> first quest card appears in order.
	dbox.finish()
	await _frames(4)
	_assert(_hud.is_modal_open() and _hud.is_clock_stopped(), "first queued quest opens and pauses clock")
	var qcard := _hud.find_child("QuestCompleteCard", true, false) as QuestCompleteCard
	_assert(qcard != null and qcard.visible, "QuestCompleteCard is visible")
	var txt := _all_text(qcard)
	_assert(txt.contains("First Lines Out") and txt.contains("Chapter 1") and txt.contains("+$120") and txt.contains("+5") and txt.contains("Smoke on the Pier"), "story quest card shows title, chapter, rewards and next quest (%s)" % txt)
	_assert(not _hud._banner_panel.visible, "no duplicate completion banner behind quest modal")

	# Continue advances to the second queued completion in FIFO order.
	(_hud.find_child("QuestContinue", true, false) as Button).pressed.emit()
	await _frames(4)
	_assert(_hud.is_modal_open(), "second queued quest opens right after Continue")
	var txt2 := _all_text(qcard)
	_assert(txt2.contains("Dinner for Ingrid") and txt2.contains("Side Quest") and txt2.contains("+$65"), "side quest card shows title, tag and cash (%s)" % txt2)

	# Esc dismisses the final quest card and restores prior speed (2x).
	await _key(KEY_ESCAPE)
	await _frames(3)
	_assert(not _hud.is_modal_open() and _hud._speed_level == 2, "dismissing last quest card restores exact prior speed (2x)")

	# A collection is a side quest the player accepted, so it gets the card too.
	_hud._on_quest_completed({"id": "col1", "type": "collection", "title": "All Trout"}, {"money": 50.0})
	await _frames(4)
	_assert(_hud.is_modal_open() and _all_text(qcard).contains("All Trout"), "accepted collection quest opens the card")
	await _key(KEY_ESCAPE)
	await _frames(3)

	# Milestones only pass by on a banner.
	_hud._on_quest_completed({"id": "m1", "type": "milestone", "title": "First Crate"}, {"money": 50.0})
	await _frames(3)
	_assert(not _hud.is_modal_open() and _hud._banner_panel.visible, "milestone uses banner only, no modal")
	_hud._banner_timer = 0.0
	_hud._banner_panel.visible = false

	# Reduced motion skips quest celebration burst cleanly.
	var old_reduce := bool(root.get_node("Settings").call("is_reduce_motion"))
	var before_bursts := _hud.get_motion().bursts_played
	root.get_node("Settings").call("set_value", "ui/reduce_motion", true, false)
	_hud._on_quest_completed(q2, r2)
	await _frames(4)
	_assert(_hud.get_motion().bursts_played == before_bursts, "QuestCompleteCard respects reduce motion")
	await _key(KEY_ESCAPE)
	root.get_node("Settings").call("set_value", "ui/reduce_motion", old_reduce, false)


func _all_text(node: Node) -> String:
	var out: Array[String] = []
	if node is Label:
		out.append((node as Label).text)
	for c in node.get_children():
		out.append(_all_text(c))
	return " ".join(out)

extends SceneTree
## M19 tutorial (PLAN §0d, PR 5): Gunnar's first day, first-time tips and the
## Help page.
## Run: godot --headless --path game -s res://tests/verify_m19_tutorial.gd

const TEST_DIR := "user://test_m19_tutorial_saves"
const TEST_SETTINGS := "user://test_m19_tutorial.cfg"

var _checks: int = 0
var _failures: Array[String] = []
var _scene: Node
var _hud: HarborHUD
var _guide: HarborGuide
var _sim: HarborSim


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	TranslationServer.set_locale("en")
	SaveGame.save_dir = TEST_DIR
	var settings := root.get_node("Settings")
	settings.set("path", TEST_SETTINGS) # never the player's own settings
	settings.call("reset_to_defaults")
	_test_data()
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(4)
	_hud = _scene.get_node("HUD/HarborHUD") as HarborHUD
	_guide = _hud.guide
	_sim = _scene.sim
	_assert(not _guide.is_running() and not _card().visible, "a harbor that did not start new has no tour")
	await _test_first_day()
	await _test_fishing_hints()
	await _test_skip_and_save()
	await _test_tips()
	await _test_help()
	_scene.queue_free()
	await _frames(3)
	await _test_menu_help()
	for f in ([TEST_SETTINGS] as Array[String]):
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	if DirAccess.dir_exists_absolute(TEST_DIR):
		for f in DirAccess.get_files_at(TEST_DIR):
			DirAccess.remove_absolute(TEST_DIR.path_join(f))
		DirAccess.remove_absolute(TEST_DIR)
	if _failures.is_empty():
		print("M19_TUTORIAL_OK: all %d checks passed" % _checks)
	else:
		for f in _failures:
			printerr("FAIL: ", f)
		print("M19_TUTORIAL_FAILED: %d of %d" % [_failures.size(), _checks])
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


## Long enough for the guide to look for its target again.
func _settle() -> void:
	_guide._scan_t = 0.0
	await _frames(3)
	_guide._scan_t = 0.0
	await _frames(2)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = down
		root.push_input(ev)
	await _frames(2)


func _card() -> Control:
	return _guide.find_child("GuideCard", true, false) as Control


func _text() -> String:
	var words: Array[String] = []
	for part: String in ["GuideTitle", "GuideText", "GuideNote"]:
		var lbl := _guide.find_child(part, true, false) as Label
		if lbl.visible:
			words.append(lbl.text)
	return "\n".join(words)


## The ticked and the open actions on the card, like "x- ".
func _ticks() -> String:
	var out := ""
	for action: Dictionary in _guide.current_step().get("do", []) as Array:
		out += "x" if _guide.is_action_done(action) else "-"
	return out


func _target_name() -> String:
	var t := _guide.get_target()
	return str(t.name) if t != null else ""


func _step() -> String:
	return str(_guide.current_step().get("id", ""))


func _test_data() -> void:
	var data := HarborGuide.load_data()
	var quests: Dictionary = {}
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/quests/prologue.json"))
	for q: Dictionary in file["quests"]:
		quests[str(q["id"])] = true
	var ids: Dictionary = {}
	var banned: Array[String] = ["|", "•", "—", "·", "★", "✓"]
	for entry: Dictionary in (data["steps"] as Array) + (data["tips"] as Array):
		var id := str(entry["id"])
		_assert(not ids.has(id), "%s is listed once" % id)
		ids[id] = true
		_assert(str(entry.get("title", "")) != "" and str(entry.get("text", "")) != "", "%s has a title and a text" % id)
		_assert(not entry.has("quest") or quests.has(str(entry["quest"])), "%s waits for a real quest" % id)
		for b in banned:
			_assert(not str(entry["text"]).contains(b), "%s has no '%s'" % [id, b])
	for step: Dictionary in data["steps"]:
		_assert(str(step["text"]).length() <= 110, "%s is said in one breath (%d)" % [step["id"], str(step["text"]).length()])
		_assert(step.has("do") or not step.has("quest"), "%s says what to do" % step["id"])
		for line: Dictionary in (step.get("fishing", {}) as Dictionary).values():
			_assert(not line.has("demo") or GuideDemo.LOOPS.has(line["demo"]), "%s has a demo" % line["text"])
		_assert(step.has("quest") or step.has("event") or step.has("next"), "%s can end" % step["id"])


func _finish_quest(id: String) -> void:
	if not _sim.quests.is_quest_active(id):
		_sim.quests.activate_quest(id)
	_sim.quests._complete_quest(id)
	_hud.get_dialogue_box().finish()
	await _frames(2)
	if _hud.get_cutscene_player().is_playing():
		_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()
	await _frames(3)
	# Dismiss the quest-complete modal (and any modal queued right behind it).
	while _hud.is_modal_open():
		_hud.back_from_modal()
		await _frames(3)
	await _settle()


func _test_first_day() -> void:
	_sim.story.begin_new_game(false)
	await _settle()
	_assert(_step() == "welcome" and _card().visible, "a new harbor starts with Gunnar")
	_assert(_guide.is_locked(), "a new harbor starts with the mandatory tutorial lock active (#243)")
	_assert(not (_guide.find_child("GuideSkip", true, false) as Control).visible, "no Skip button on the card during mandatory tour")
	var dock_market := _hud.find_child("Dock_market", true, false) as Button
	var lock_icon := HudIcons.get_icon("lock", HarborHUD.INK_MUTED)
	_assert(dock_market != null and dock_market.disabled and dock_market.icon == lock_icon, "locked dock buttons are disabled with a lock for an icon")
	_assert(dock_market.get_child_count() == 0 and dock_market.text == "Market" and dock_market.size.y < 40.0, "the lock covers nothing and the name stays (%s)" % dock_market.size)
	_assert(dock_market.tooltip_text.contains("first day"), "a locked button says why")
	var locked_width := dock_market.size.x
	var dock_chart := _hud.find_child("Dock_chart", true, false) as Button
	_assert(_hud.is_clock_stopped(), "clock is stopped before Let time pass step")
	for button_name: String in ["PauseButton", "SpeedCycleButton", "StepDayButton", "DayNightButton"]:
		_assert((_hud.find_child(button_name, true, false) as Button).disabled, "%s is locked with it" % button_name)
	_assert(_text().contains(_sim.player_name), "he greets the player by name")
	_assert(_ticks() == "--" and _guide.find_child("GuideActions", true, false).get_child_count() == 2, "it lists what to try (%s)" % _ticks())
	(_scene.get("camera_rig") as DioramaCamera).rotate_step(1)
	(_scene.get("camera_rig") as DioramaCamera).rotate_step(-1)
	await _settle()
	_assert(_ticks() == "x-", "turning the view ticks it off (%s)" % _ticks())
	await _key(KEY_ENTER)
	await _settle()
	_assert(_step() == "catch", "Enter goes on")
	_assert(_target_name() == "Dock_fish", "the Fish button is ringed (%s)" % _target_name())
	_assert(_guide._place_point() != null, "the pier is marked in the harbor")
	var dock_fish := _hud.find_child("Dock_fish", true, false) as Button
	_assert(not dock_fish.disabled and dock_fish.icon != lock_icon, "the button to press is open")
	_assert(_guide.has_tag() and _guide.pointer_key() == "F", "the paper tag shows the key (%s)" % _guide.pointer_key())
	var screen := _guide.get_viewport_rect()
	var tag := HarborGuide.tag_rect(dock_fish.get_global_rect(), Vector2(130, 37), screen.size)
	_assert(screen.encloses(tag) and not tag.intersects(dock_fish.get_global_rect()), "the tag hangs over the button and covers none of it (%s)" % tag)
	var top := Rect2(1240, 10, 30, 26)
	tag = HarborGuide.tag_rect(top, Vector2(130, 37), screen.size)
	_assert(screen.encloses(tag) and tag.position.y > top.end.y, "at the top edge it hangs below (%s)" % tag)
	_hud.open_panel("fish")
	await _settle()
	_assert(_target_name() == "FishSpot_pier" and _card().visible, "then the pier choice (%s)" % _target_name())
	_assert(_guide.pointer_key() == "mouse", "which is a click (%s)" % _guide.pointer_key())
	_hud.get_modal().visible = false
	_hud.open_harbor_menu()
	await _settle()
	_assert(not _card().visible, "the card leaves for the harbor menu")
	_hud.close_harbor_menu()
	await _finish_quest("pro_01_catch_three")
	_assert(_step() == "sell" and _target_name() == "Dock_market", "three fish lead to the market (%s, %s)" % [_step(), _target_name()])
	var catch_res := CatchResult.new()
	for _i in 3:
		catch_res.add_hand_catch(_sim.species_db.get_by_id("sardine"), {"weight_kg": 0.2, "handling": 0.9, "lure_id": "spoon"})
	_sim.ingest_catch_result(catch_res)
	_hud.open_panel("market")
	await _settle()
	_assert(_target_name().begins_with("Sell_"), "with the market open a Sell button is ringed (%s)" % _target_name())
	_assert(_ticks() == "x-", "opening the market is ticked off (%s)" % _ticks())
	_assert(_guide.get_target() != null and bool(_guide.get_target().get_meta("guide_pick", false)), "it is the best offer")
	_assert(not _card().get_global_rect().intersects(_hud.get_panel("market").get_global_rect()), "the card stays off the panel")
	_hud.close_panel()
	await _finish_quest("pro_02_first_sale")
	_assert(_step() == "talk", "a sale leads to the town")
	_hud.open_panel("town")
	await _settle()
	_assert(_target_name() == "NpcCard_gunnar", "Gunnar's photo card is ringed before selecting him (%s)" % _target_name())
	var gunnar_hit := _hud.get_panel("town").find_child("NpcHit_gunnar", true, false) as Button
	_assert(gunnar_hit != null, "Gunnar's card button exists")
	if gunnar_hit != null:
		gunnar_hit.pressed.emit()
	await _settle()
	_assert(_target_name() == "TalkBtn_gunnar", "Gunnar's Talk button is ringed once selected (%s)" % _target_name())
	_hud.close_panel()
	await _finish_quest("pro_03_fix_boat")
	_sim.company.money = 500.0
	_hud.open_panel("staff")
	await _settle()
	_assert(_step() == "hire" and (_target_name() == "CrewTab_hire" or _target_name().begins_with("Hire_")), "hiring is ringed (%s)" % _target_name())
	var crew_panel := _hud.get_panel("staff") as CrewPanel
	crew_panel.set_tab("hire")
	await _settle()
	_assert(_guide.allows_hire_candidate("mira_solis") and not _guide.allows_hire_candidate("tomas_reed"), "hire step locks non-Mira candidates without error")
	_hud.close_panel()
	await _finish_quest("pro_04_hire_deckhand")
	_assert(_step() == "sail" and _target_name() == "Dock_trip", "then the boat (%s)" % _target_name())
	await _finish_quest("pro_05_first_trip")
	_assert(_step() == "day" and _target_name() == "PauseButton", "then time (%s, %s)" % [_step(), _target_name()])
	_hud.toggle_pause()
	await _frames(2)
	_hud.toggle_pause()
	await _settle()
	_assert(_ticks() == "x-" and _target_name() == "StepDayButton", "then the next day (%s, %s)" % [_ticks(), _target_name()])
	_sim.tick_day()
	await _settle()
	_assert(_step() == "done", "a day later the tour ends")
	_assert(not _guide.has_tag(), "nothing to click on the last step, so no paper tag")
	_assert(_guide.is_running() and not _guide.is_locked() and _card().visible, "the last step opens everything while Gunnar still talks")
	for node in _hud.find_child("BottomDock", true, false).find_children("Dock_*", "Button", true, false):
		_assert(not (node as Button).disabled and (node as Button).icon != lock_icon, "%s is open on the last step" % node.name)
	for button_name: String in ["PauseButton", "SpeedCycleButton", "StepDayButton", "DayNightButton"]:
		_assert(not (_hud.find_child(button_name, true, false) as Button).disabled, "%s is open on the last step" % button_name)
	await _key(KEY_X)
	await _settle()
	_assert(_hud.get_active_panel() == "market" and _step() == "done", "the player can look around before thanking him (%s)" % _hud.get_active_panel())
	_hud.close_panel()
	(_guide.find_child("GuideNext", true, false) as Button).pressed.emit()
	await _settle()
	_assert(not _guide.is_running() and not _guide.is_locked(), "the last button ends the tour and unlocks everything")
	_assert(dock_market != null and not dock_market.disabled, "dock buttons unlock after tour finishes")
	_assert(dock_market.icon != lock_icon and dock_market.tooltip_text.contains("(X)") and is_equal_approx(dock_market.size.x, locked_width), "with their own icon, tooltip and width")
	_assert(dock_chart != null and dock_chart.tooltip_text.contains("(M)"), "Map dock button exists with M shortcut tooltip (#218)")
	# Map dock button opens and closes Sea Chart directly (#218)
	if dock_chart != null:
		dock_chart.pressed.emit()
		await _frames(2)
		_assert(_hud.is_sea_chart_open(), "clicking Map dock button opens the Sea Chart (#218)")
		dock_chart.pressed.emit()
		await _frames(2)
		_assert(not _hud.is_sea_chart_open(), "clicking Map dock button again closes the Sea Chart")


func _test_fishing_hints() -> void:
	_hud.get_modal().visible = false
	_guide.start(true)
	_guide.next_step()
	_scene.enter_view("fishing", {"mode": "pier"})
	var c: FishingController = (_scene.get_node("HarborWorld/Fishing3D") as Fishing3D).controller
	while c.state != FishingController.State.READ:
		await process_frame
	await _settle()
	var demo := _guide.find_child("GuideDemo", true, false) as GuideDemo
	_assert(_card().visible and _text().contains("aim") and demo.kind == "cast", "the cast is shown")
	demo._t = 1.0
	_assert(demo.is_holding(), "the demo holds the button")
	demo._t = 2.5
	_assert(not demo.is_holding(), "and lets go")
	_assert(c.bite_patience > 1.0, "a learner's bites wait longer")
	c.release_cast(0.7)
	while c.state != FishingController.State.RETRIEVE:
		await process_frame
	await _settle()
	_assert(_text().contains("reel") and demo.kind == "reel", "then the retrieve")
	c.finish()
	_scene.enter_view("diorama")
	await _settle()
	_guide.skip()
	await _settle()
	_assert(is_equal_approx(c.bite_patience, 1.0), "after the tour bites are normal")


func _test_skip_and_save() -> void:
	_guide.start(false)
	_guide.next_step()
	_guide.next_step()
	var saved_step := _guide.step_index()
	var copy := HarborSim.new(5)
	copy.from_dict(JSON.parse_string(JSON.stringify(_sim.to_dict())))
	_assert(int(copy.story.get_flag(SimStory.TUTORIAL_FLAG, -1)) == saved_step and saved_step == 2, "the step is saved with the harbor")
	await _settle()
	_assert(_guide.is_locked(), "mandatory tour stays locked after settle")
	# Skip via Harbor Menu confirmation (#243)
	_hud.open_harbor_menu()
	await _frames(2)
	var skip_menu_btn := _hud.get_modal().find_child("MenuSkipTutorial", true, false) as Button
	_assert(skip_menu_btn != null, "Harbor menu shows Skip Tutorial during mandatory tour")
	if skip_menu_btn != null:
		skip_menu_btn.pressed.emit()
		await _frames(2)
	var confirm_btn := _hud.get_modal().find_child("MenuConfirmSkipTutorial", true, false) as Button
	_assert(confirm_btn != null, "Skip Tutorial asks for confirmation")
	if confirm_btn != null:
		confirm_btn.pressed.emit()
	await _settle()
	_assert(not _guide.is_running() and not _guide.is_locked() and not _card().visible, "confirming skip ends the tour and unlocks everything")


func _test_tips() -> void:
	_guide._shown_tips.clear()
	_guide._tip_queue.clear()
	_guide._drop_tip()
	_hud.open_panel("netloft")
	await _settle()
	_assert(str(_guide.current_tip().get("id", "")) == "netloft" and _card().visible, "the first visit brings a tip (%s)" % _guide.current_tip())
	_hud.close_panel()
	await _settle()
	_assert(_guide.current_tip().is_empty(), "the tip leaves with its panel")
	_guide._shown_tips.clear() # a later visit
	_hud.open_panel("netloft")
	await _settle()
	await _key(KEY_ENTER)
	_assert(_guide.current_tip().is_empty(), "Enter confirms a tip")
	_hud.close_panel()
	await _settle()
	_guide._shown_tips.clear()
	_hud.open_panel("netloft")
	await _settle()
	_assert(_guide.current_tip().is_empty(), "a confirmed tip does not come back")
	_hud.close_panel()
	await _settle()
	# The Logbook fills the screen, so its tip uses the top bar.
	_hud._toast_panel.visible = false
	_hud._banner_panel.visible = false
	_hud._banner_timer = 0.0
	_hud.show_journal()
	await _settle()
	await _frames(20)
	_assert(_card().visible and not _card().get_global_rect().intersects(_hud.get_panel("journal").get_global_rect().grow(-1.0)),
		"the Logbook tip stays off the book (%s, %s)" % [_card().get_global_rect(), _hud.get_panel("journal").get_global_rect()])
	_hud.close_panel()
	await _settle()
	# Indonesian runs longer: the wide panels' tips still fit in the top bar.
	TranslationServer.set_locale("id")
	for wide: String in ["journal", "chart"]:
		_guide._shown_tips.clear()
		if wide == "journal":
			_hud.show_journal()
		else:
			_hud.toggle_sea_chart()
		await _settle()
		_hud._toast_panel.visible = false
		_hud._banner_panel.visible = false
		await _frames(20)
		var panel := _hud.get_panel("journal") as Control if wide == "journal" else _hud.find_child("SeaChartPanel", true, false) as Control
		if panel == null:
			panel = _hud.get("_sea_chart") as Control
		_assert(str(_guide.current_tip().get("id", "")) == wide and _card().visible and not _card().get_global_rect().intersects(panel.get_global_rect().grow(-1.0)),
			"the %s tip fits in Indonesian (%s, %s)" % [wide, _card().get_global_rect(), panel.get_global_rect()])
		_guide.confirm_tip()
		if wide == "journal":
			_hud.close_panel()
		else:
			_hud.toggle_sea_chart()
		await _settle()
	TranslationServer.set_locale("en")
	root.get_node("Settings").call("set_value", "help/tips", false)
	_hud.open_panel("build")
	await _settle()
	_assert(_guide.current_tip().is_empty(), "tips can be turned off")
	root.get_node("Settings").call("set_value", "help/tips", true)
	_hud.close_panel()
	await _settle()


func _test_help() -> void:
	_hud.get_modal().visible = false
	_hud.open_harbor_menu()
	_hud.get_modal().open_help()
	await _frames(4)
	var page := _hud.get_modal().find_child("HelpPage", true, false) as HelpPage
	_assert(page.visible, "Help opens from the harbor menu")
	var data := HarborGuide.load_data()
	for tip: Dictionary in data["tips"]:
		_assert(page.find_child("Topic_%s" % tip["id"], true, false) != null, "Help lists %s" % tip["id"])
	(page.find_child("Topic_fight_moves", true, false) as Button).button_pressed = true
	await _frames(2)
	_assert((page.find_child("TopicText_fight_moves", true, false) as Control).is_visible_in_tree(), "a topic folds out")
	(page.find_child("HelpTipsAgainBtn", true, false) as Button).pressed.emit()
	_assert(str(root.get_node("Settings").call("get_value", "help/seen_tips")) == "", "all tips can come back")
	await _key(KEY_ESCAPE)
	_assert(not page.visible and _hud.is_modal_open(), "Esc returns to the harbor menu")
	_hud.get_modal().open_help()
	(page.find_child("HelpReplayBtn", true, false) as Button).pressed.emit()
	await _settle()
	_assert(not _hud.is_modal_open() and _step() == "welcome" and _card().visible, "the first day can be replayed")
	_guide.next_step()
	await _settle()
	_assert(_step() == "catch" and (_guide.find_child("GuideNext", true, false) as Button).visible and not _guide.is_locked(), "a replay has Next on every step and no lock")
	_guide.skip()


func _test_menu_help() -> void:
	var menu: Node = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await _frames(14)
	(menu.find_child("HelpBtn", true, false) as Button).pressed.emit()
	await _frames(4)
	var card := menu.find_child("SubViewCard", true, false) as Control
	_assert(menu.get_viewport().get_visible_rect().encloses(card.get_global_rect()), "the help card fits the window")
	_assert(not (menu.find_child("HelpReplayBtn", true, false) as Control).visible, "no replay without a harbor")
	await _key(KEY_ESCAPE)
	_assert((menu.find_child("HelpBtn", true, false) as Control).is_visible_in_tree()
		and not (menu.find_child("SettingsPage", true, false) as Control).visible, "Esc returns to the main page")
	menu.queue_free()
	await _frames(3)

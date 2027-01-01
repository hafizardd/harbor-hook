extends SceneTree
## What the second round of test players found (#184): the save badge, stray
## keys, reasons that sent the player the wrong way, and dates in any language.

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0
var _scene: Node
var _sim: HarborSim
var _hud: HarborHUD


func _initialize() -> void:
	call_deferred("_run")


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)
		printerr("FAIL: ", what)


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


func _run() -> void:
	root.size = Vector2i(1280, 720)
	SaveGame.save_dir = "user://verify_m32_saves"
	_test_dates()
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(6)
	_sim = _scene.get("sim")
	_sim.autosave_enabled = false
	_hud = _scene.get_node("HUD/HarborHUD") as HarborHUD
	_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()
	_sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	await _frames(4)
	_test_save_badge()
	await _test_keys()
	await _test_scenes()
	_test_reasons()
	await _test_pots()
	_test_kitchen()
	_test_languages()
	for slot in SaveGame.all_slots():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.slot_path(slot)))
	TranslationServer.set_locale("en")
	print("verify_m32_qa_round2: %d checks, %d failures" % [_checks, _failures.size()])
	root.get_node("App").call("quit", 1 if not _failures.is_empty() else 0)


func _test_dates() -> void:
	var sim := HarborSim.new(5)
	sim.calendar.season_index = 2
	sim.calendar.day_of_season = 15
	sim.save_slot("slot_1")
	_assert(str(SaveGame.slot_info("slot_1")["date"]) == "Year 1, Autumn Day 15", "the slot shows its date (%s)" % SaveGame.slot_info("slot_1")["date"])
	TranslationServer.set_locale("id")
	var shown := str(SaveGame.slot_info("slot_1")["date"])
	_assert(shown == sim.calendar.get_date_string() and not shown.contains("Autumn"), "and in the language of now (%s)" % shown)
	TranslationServer.set_locale("en")


func _test_save_badge() -> void:
	_sim.save_slot("slot_1")
	_assert(not _hud.has_unsaved_progress(), "a save in the player's slot counts as saved")
	_sim.company.add_money(50.0)
	_sim.autosave("weekly")
	_assert(_hud.has_unsaved_progress(), "the autosave does not mark the player's slot as saved")
	var market := _hud.get_panel("market") as MarketPanel
	market.set("_last_bulk_summary", "Sold 3 crates")
	_hud.load_from_slot("slot_1")
	_assert(str(market.get("_last_bulk_summary")) == "", "a loaded harbor does not show another save's last sale")


func _test_keys() -> void:
	var step := _hud.find_child("StepDayButton", true, false) as Button
	var day := _sim.calendar.total_days
	step.grab_focus(true) # as after a mouse click
	await _key(KEY_ENTER)
	_assert(_sim.calendar.total_days == day, "Enter does not press the button that was clicked last")
	step.grab_focus(true)
	_hud.open_panel("market")
	await _frames(2)
	_assert(root.gui_get_focus_owner() != step, "a panel takes the focus away from the bar behind it")
	_hud.close_panel()
	await _frames(2)


func _test_scenes() -> void:
	_sim.branches.unlock_branch("saltbridge")
	_sim.set_view_harbor("saltbridge")
	await _frames(4)
	_hud.get_dialogue_box().finish()
	await _frames(2)
	_sim.set_view_harbor("saltbridge")
	_sim.cutscene_requested.emit("s8_lighthouse_lit")
	await _frames(2)
	_assert(_hud.is_story_playing() and _sim.is_home_view(), "a scene plays on Skarra")
	_hud.open_panel("market")
	_hud.open_sea_chart()
	_assert(_hud.get_active_panel() == "" and not _hud.is_sea_chart_open(), "no panel opens under a scene")
	_hud.get_cutscene_player().skip()
	await _frames(3)
	_assert(_sim.view_harbor().id == "saltbridge", "afterwards the player is back where they were")
	_hud.open_panel("netloft")
	(_hud.get_panel("netloft") as NetLoftPanel).set_tab("pots")
	await _frames(2)
	_assert(_hud.find_child("BuildBaitStation", true, false) == null, "a branch offers no Bait Station it cannot build")
	_hud.close_panel()
	_sim.set_view_harbor(SimHarbor.HOME)
	await _frames(4)


func _test_reasons() -> void:
	_assert(_sim.fleet.ground_lock_reason("widows_drop").contains("Kestrel"), "the chart names the harbor a ground belongs to (%s)" % _sim.fleet.ground_lock_reason("widows_drop"))
	_assert(ColdStorePages.last_day_text("B", 1).contains("grade") and ColdStorePages.last_day_text("D", 1).contains("Spoils"), "only grade D spoils")
	var meters := _hud.get_panel("town")
	_assert(meters != null and not _sim.story.has_flag("buyout_refused"), "no offer was refused yet")


func _test_pots() -> void:
	_sim.unlocks.open_all()
	_sim.pots.owned = 2
	_sim.tackle.bait_cut = 0
	_assert(_sim.pots.set_reason("harbor_shallows", 1).contains("Net Loft"), "no bait: the reason says where to get it")
	_sim.tackle.bait_cut = 2
	_assert(bool(_sim.pots.set_pots("harbor_shallows", 1)["ok"]), "a pot goes out")
	var id := int(_sim.pots.strings_at("harbor_shallows")[0]["id"])
	_hud.open_sea_chart()
	_hud.refresh()
	await _frames(2)
	var btn := _hud.find_child("HaulPots_%d" % id, true, false) as Button
	_assert(btn != null, "the string has a button")
	if btn != null:
		btn.pressed.emit()
		_assert(_sim.pots.strings_at("harbor_shallows").size() == 1, "taking pots in early asks first")
		btn.pressed.emit()
		_assert(_sim.pots.strings_at("harbor_shallows").is_empty(), "and does it the second time")
	_hud.close_sea_chart()
	await _frames(2)


func _test_kitchen() -> void:
	_sim.town.set_project_open(SimKitchen.PROJECT, true)
	_sim.town.add_hearts("pella", 10.0)
	for recipe in _sim.kitchen.known_recipes():
		var picks := _sim.kitchen.suggest_crates(str(recipe["id"]))
		if picks.is_empty():
			continue
		var quote := _sim.kitchen.quote_dish(str(recipe["id"]), picks)
		_assert(float(quote["best_raw"]) >= float(quote["raw"]), "the raw price is the best buyer's")


func _test_languages() -> void:
	TranslationServer.set_locale("id")
	_hud.get_modal().show_trip_report({"ground_name": "Outer Shelf", "lines": ["Storyteller even cracked a grin out of Grumpy."]})
	var seen := false
	for lbl in _hud.get_modal().find_children("*", "Label", true, false):
		seen = seen or Loc.t((lbl as Label).text).contains("cracked a grin")
	_assert(not seen, "the crew's story in the trip report is translated")
	_hud.get_modal().visible = false
	TranslationServer.set_locale("en")

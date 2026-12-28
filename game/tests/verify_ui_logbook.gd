extends SceneTree
## Verifies the Logbook as an open book (#272):
##  - the contents list every ground with its count and a lock while it is closed
##  - every fish has a spread that fits both pages, caught or not, in English and Indonesian
##  - the 3D fish turns while dragged and swings back side-on; at rest it is not drawn again
##  - corners, arrow keys and Backspace turn pages, with a short animation
##  - all 20 perks and their effects show at once; one Learn button says why it can't
##  - legends, pot-only fish, catch and release and a complete set keep their notes

const FORBIDDEN_GLYPHS := ["★", "✓", "✔", "✕", "✖", "⚓", "○", "▶", "|", "•", "—", "·", "■", "□", "→"]

var _failures := PackedStringArray()
var _sim: HarborSim
var _hud: HarborHUD
var _panel: FishJournalPanel


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	SaveGame.save_dir = "user://verify_ui_logbook_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)
	_sim = scene.sim
	_sim.autosave_enabled = false
	_hud = scene.get_node("HUD/HarborHUD") as HarborHUD
	_sim.story.begin_new_game(false)
	_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()
	_hud.guide.skip()
	_hud.set_speed(0)
	_hud.open_panel("journal")
	_panel = _hud.get_panel("journal") as FishJournalPanel
	await _frames(3)
	await _test_contents()
	await _test_turning()
	await _test_fish()
	await _test_special_fish()
	await _test_angler()
	await _test_fit()
	TranslationServer.set_locale("en")
	scene.queue_free()
	await _frames(3)
	if _failures.is_empty():
		print("UI_LOGBOOK_OK")
	else:
		printerr("UI_LOGBOOK_FAILED: %d failure(s)" % _failures.size())
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _test_contents() -> void:
	_catch("sardine", 4, 0.0)
	_catch("sea_trout", 1, 3.42)
	_panel.refresh()
	await _frames(2)
	var left := _text(_find("LeftPage"))
	for ground in _sim.grounds:
		var line := _find("Ground_%s" % ground["id"]).get_parent()
		_assert(left.contains(str(ground["name"])) and _text(line).contains(" of "), "%s is in the contents with its count" % ground["name"])
	_assert(left.contains("2 of 41 fish found") and left.contains("Legends") and left.contains("All fish"), "the contents count all fish")
	var right := _text(_find("RightPage"))
	_assert(right.contains("Harbor Shallows") and right.contains("Caught 4 times") and right.contains("Best 3.42 kg"), "the right page shows the first ground's fish")
	_assert(right.contains("A long needle of a fish"), "a missing fish shows its hint")
	_assert(right.contains("Find all 5 to earn") and _text(_find("SetReward")).contains("Shallows Regular"), "the set's reward is at the bottom")
	_button("CardFilterMissing").grab_focus()
	await _key(KEY_ENTER)
	_assert(_find("Fish_sardine") == null and _find("Fish_garfish") != null, "Missing hides the caught fish")
	_assert(root.gui_get_focus_owner() != null and root.gui_get_focus_owner().name == "CardFilterMissing", "the keyboard stays on the filter")
	_button("CardFilterAll").pressed.emit()
	await _frames(2)
	for sp in _sim.species_db.catchable_species("harbor_shallows"):
		_catch(str(sp["id"]), 1, 0.0)
	_panel.refresh()
	await _frames(2)
	_assert(_text(_find("RightPage")).contains("Complete!"), "a full set says so")


func _test_turning() -> void:
	(_find("Fish_sardine") as Button).grab_focus()
	await _key(KEY_ENTER)
	_assert(_panel._selected == "sardine", "Enter opens a fish")
	var sheet := _panel._sheet
	_assert(sheet.visible or HudMotion.is_reduced(_panel), "a page swings over")
	await create_timer(FishJournalPanel.TURN_TIME + 0.25).timeout
	_assert(not sheet.visible and _find("LeftPage").modulate.a == 1.0 and _find("RightPage").modulate.a == 1.0, "and lies down again")
	await _key(KEY_RIGHT)
	_assert(_panel._selected == "herring", "the Right arrow turns to the next fish")
	_button("PrevPage").pressed.emit()
	_assert(_panel._selected == "sardine", "the left corner turns back")
	await _key(KEY_BACKSPACE)
	_assert(_panel._selected == "", "Backspace opens the contents")
	_button("NextPage").pressed.emit()
	_assert(_panel._selected == "sardine", "the contents turn to the first fish")
	_button("BackToJournal").pressed.emit()
	await _frames(2)
	_assert(_panel._selected == "", "the first fish turns back to the contents")
	var settings := root.get_node("Settings")
	settings.call("set_value", "ui/reduce_motion", true)
	await create_timer(FishJournalPanel.TURN_TIME + 0.2).timeout
	_panel.select_species("herring")
	_assert(not sheet.visible, "reduced motion: no page swings")
	settings.call("set_value", "ui/reduce_motion", false)


func _test_fish() -> void:
	_catch("cod", 2, 4.82)
	_panel.select_species("cod")
	await _frames(3)
	var pivot := _panel.get_detail_turntable()
	var view := _find("FishCardTurntable") as SubViewportContainer
	_assert(pivot != null and view != null and is_zero_approx(pivot.rotation.y), "the fish rests side-on")
	await _frames(4)
	_assert(is_zero_approx(pivot.rotation.y) and _panel._fish_view.render_target_update_mode != SubViewport.UPDATE_ALWAYS, "it does not spin by itself")
	_hud._modal_queue.clear()
	_hud.get_modal().visible = false
	var at := view.get_global_rect().get_center()
	_mouse(at, true)
	var move := InputEventMouseMotion.new()
	move.position = at + Vector2(90, 0)
	move.global_position = move.position
	move.relative = Vector2(90, 0)
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(move)
	await _frames(1)
	_assert(absf(pivot.rotation.y) > 0.5, "dragging turns the fish (%.2f)" % pivot.rotation.y)
	_mouse(at + Vector2(90, 0), false)
	await create_timer(FishJournalPanel.SETTLE_TIME + 0.2).timeout
	_assert(absf(pivot.rotation.y) < 0.01, "it swings back side-on (%.2f)" % pivot.rotation.y)
	var left := _text(_find("LeftPage"))
	for part: String in ["Cod", "Best catch 4.82 kg", "Caught 2 times", "Every winter kitchen", "Solveig", "Rare"]:
		_assert(left.contains(part), "the cod's page shows %s" % part)
	var right := _text(_find("RightPage"))
	for part: String in ["Seal Rocks", "Depth: mid water", "Lead jig", "Colors seen", "Golden 1"]:
		_assert(right.contains(part), "the cod's notes show %s" % part)
	var on := _find("StripSeason").find_children("*", "Control", true, false).filter(func(n: Node) -> bool: return n is LogbookArt.PenWord and (n as LogbookArt.PenWord).on)
	_assert(on.size() == 3, "three seasons are circled")
	_panel.select_species("squid")
	await _frames(2)
	_assert(_text(_find("RightPage")).contains("Catch one to find out") and _find("FishCardTurntable") == null, "a missing fish keeps its secrets")


func _test_special_fish() -> void:
	_panel.select_species("lobster")
	await _frames(2)
	_assert(_text(_panel).contains("Pots only") and _text(_find("HowToCatch")).contains("Baited pots"), "a lobster needs pots")
	_panel.select_species("porbeagle")
	await _frames(2)
	_assert(_text(_panel).contains("Catch & release"), "the shark goes back")
	_panel.select_species("old_copperjaw")
	await _frames(2)
	_assert(_text(_panel).contains("Legend") and _text(_find("LegendClue")).contains("He feeds when the sea is angry."), "a legend shows Solveig's clue")
	_catch("old_copperjaw", 1, 44.0)
	_sim.aquarium.trophies.append({"species_id": "old_copperjaw"})
	_panel.refresh()
	await _frames(2)
	_assert(_text(_find("FishFacts")).contains("Trophy Wall"), "a mounted legend says so")
	_sim.aquarium.trophies.pop_back()
	var page: Dictionary = _sim.inventory.journal["old_copperjaw"]
	page["first"] = true
	_panel.refresh()
	await _frames(2)
	_assert(_find("NewPage") != null, "a first catch gets its New page stamp")


func _test_angler() -> void:
	_sim.company.owner_xp = SimAngler.xp_for_level(2) + 10
	_panel.show_angler()
	await _frames(2)
	for perk in _sim.angler.perks:
		_assert(_text(_find("Perk_%s" % perk["id"])).contains(str(perk["short"])), "%s and its effect show" % perk["name"])
	_assert(_text(_find("AnglerLevel")).contains("2 points to spend"), "the points to spend show")
	_button("PerkPick_fine_tip").grab_focus()
	await _key(KEY_ENTER)
	_assert(_button("PerkBuy_fine_tip").disabled and _text(_find("PerkReason")).contains("Learn Feel the Line first"), "a locked perk says what it needs")
	_button("PerkPick_feel_the_line").pressed.emit()
	await _frames(2)
	_assert(_main_buttons() == 1, "there is one main button")
	_button("PerkBuy_feel_the_line").grab_focus()
	await _key(KEY_ENTER)
	_assert(_sim.angler.perk_rank("feel_the_line") == 1 and _text(_find("PerkChoice")).contains("Learned"), "Enter learns the perk")
	var held := root.gui_get_focus_owner()
	_assert(held != null and _panel.is_ancestor_of(held), "the keyboard keeps its place")
	_sim.angler.ranks["quick_set"] = 1
	_panel.select_perk("strong_arms")
	await _frames(2)
	_assert(_button("PerkBuy_strong_arms").disabled and _text(_find("PerkReason")).contains("Fish to level up"), "without points it says how to get one")
	_button("RespecButton").pressed.emit()
	await _frames(2)
	_assert(_sim.angler.spent_points() == 2 and _button("RespecButton").text.begins_with("Confirm"), "Reset asks a second time")
	_button("RespecCancel").pressed.emit()
	await _frames(2)
	_assert(_button("RespecButton").text.begins_with("Reset"), "Cancel keeps the perks")
	_sim.company.owner_xp = SimAngler.xp_for_level(SimAngler.MAX_LEVEL)
	_panel.refresh()
	await _frames(2)
	_assert(_text(_find("AnglerLevel")).contains("highest level"), "the top level reads right")


## Both pages hold what is on them, for every fish and every list, in both languages.
func _test_fit() -> void:
	root.get_node("Settings").call("set_value", "ui/reduce_motion", true)
	_sim.angler.ranks.clear()
	for lang: String in ["en", "id"]:
		TranslationServer.set_locale(lang)
		_panel.show_journal()
		for line: String in _find("GroundIndex").find_children("Ground_*", "Button", true, false).map(func(n: Node) -> String: return str(n.name)):
			_button(line).pressed.emit()
			await _frames(2)
			_check_pages("%s %s" % [lang, line])
		for sp in _sim.species_db.all_species():
			for known: bool in [false, true]:
				if known:
					_catch(str(sp["id"]), 2, 12.5)
				else:
					_sim.inventory.journal.erase(str(sp["id"]))
				_panel.select_species(str(sp["id"]))
				await _frames(1)
				_check_pages("%s %s %s" % [lang, sp["id"], "caught" if known else "missing"])
		_panel.show_angler()
		for perk in _sim.angler.perks:
			_panel.select_perk(str(perk["id"]))
			await _frames(1)
			_check_pages("%s perk %s" % [lang, perk["id"]])


func _check_pages(where: String) -> void:
	var foot := 0.0
	for page_name: String in ["LeftPage", "RightPage"]:
		var page := _find(page_name)
		var need := page.get_combined_minimum_size()
		_assert(need.x <= page.size.x + 0.5 and need.y <= page.size.y + 0.5 and page.size.x <= FishJournalPanel.PAGE_W + 0.5, "%s: %s holds everything (%s in %s)" % [where, page_name, need, page.size])
		foot = maxf(foot, page.position.y + need.y)
		_check_labels(page, where)
	_assert(foot <= 582.0, "%s stays on the paper (%.0f)" % [where, foot])
	var prev := _find("PrevPage")
	var back := _find("BackToJournal")
	if prev != null and back != null:
		_assert(prev.position.x + prev.size.x <= back.position.x + 1.0, "%s: the corner and Contents do not touch" % where)


func _check_labels(node: Node, where: String) -> void:
	if node is Label and (node as Label).is_visible_in_tree():
		var lbl := node as Label
		for glyph: String in FORBIDDEN_GLYPHS:
			_assert(not lbl.text.contains(glyph), "%s: '%s' has the glyph %s" % [where, lbl.text, glyph])
		if lbl.autowrap_mode == TextServer.AUTOWRAP_OFF:
			var need := lbl.get_theme_font("font").get_string_size(Loc.t(lbl.text), HORIZONTAL_ALIGNMENT_LEFT, -1.0, lbl.get_theme_font_size("font_size")).x
			_assert(need <= lbl.size.x + 1.0, "%s: '%s' is cut off (%.0f in %.0f)" % [where, lbl.text, need, lbl.size.x])
	for child in node.get_children():
		_check_labels(child, where)


# --- Helpers ---

func _catch(sp_id: String, count: int, weight: float) -> void:
	_sim.inventory.journal[sp_id] = {"caught": count, "morphs": {"normal": 1, "golden": count - 1}, "first": false, "best_lure": "jig" if sp_id == "cod" else "", "best_lure_count": 1, "lures": {}}
	_sim.inventory.discovered_species[sp_id] = true
	if weight > 0.0:
		_sim.inventory.species_records[sp_id] = {"weight_kg": weight, "length_cm": 61.4}


func _mouse(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = at
	event.global_position = at
	root.push_input(event)


func _find(node_name: String) -> Control:
	return _panel.find_child(node_name, true, false) as Control


func _button(node_name: String) -> Button:
	return _find(node_name) as Button


func _main_buttons() -> int:
	return _panel.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.theme_type_variation == &"HarborMainButton").size()


func _text(node: Node) -> String:
	var out := ""
	if node is Label:
		out += (node as Label).text + "\n"
	elif node is Button:
		out += (node as Button).text + "\n"
	for child in node.get_children():
		out += _text(child)
	return out


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event)
		await _frames(2)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: " + msg)

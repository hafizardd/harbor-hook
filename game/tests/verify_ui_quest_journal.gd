extends SceneTree
## Verifies the Quest Journal notebook (#271):
##  - Story shows the step, the giver, the to-do list, the hint, the reward and one main button;
##    finished steps stand below, crossed out
##  - Side quests is one list; the taped note shows the chosen quest and accepts, signs or
##    explains why it cannot; the note's buttons keep the keyboard
##  - Unlocks shows the place and progress and opens that place; Awards shows every stamp
##  - the four index tabs work with the keyboard; nothing is cut off in English or Indonesian

const FORBIDDEN_GLYPHS := ["★", "✓", "✔", "✕", "✖", "⚓", "○", "▶", "|", "•", "—", "·", "■", "□", "→"]

var _failures := PackedStringArray()
var _sim: HarborSim
var _hud: HarborHUD
var _panel: QuestPanel


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	SaveGame.save_dir = "user://verify_ui_quest_journal_saves"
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
	_hud.open_panel("quests")
	_panel = _hud.get_panel("quests") as QuestPanel
	await _frames(3)
	await _test_story()
	await _test_side_quests()
	await _test_contracts()
	await _test_unlocks()
	await _test_awards()
	await _test_tabs()
	await _test_freeplay()
	await _test_fit()
	TranslationServer.set_locale("en")
	scene.queue_free()
	await _frames(3)
	if _failures.is_empty():
		print("UI_QUEST_JOURNAL_OK")
	else:
		printerr("UI_QUEST_JOURNAL_FAILED: %d failure(s)" % _failures.size())
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _test_story() -> void:
	_assert(_panel.get_tab() == "story", "the journal opens on the story")
	var haul := CatchResult.new()
	for id: String in ["cod", "mackerel", "sardine"]:
		haul.add_hand_catch(_sim.species_db.get_by_id(id), {"weight_kg": 0.9, "handling": 0.9})
	_sim.ingest_catch_result(haul)
	_quiet()
	_panel.refresh()
	await _frames(2)
	var card := _find("QuestCard_pro_02_first_sale")
	_assert(card != null, "the current story quest is on the page")
	_assert(_find("ChapterName") != null and not _text(_panel).contains("Step 2 of") and _text(_panel).contains("Prologue"), "the page says the chapter, not how long it is")
	_assert(_text(card).contains("$0 of $10") and _find("QuestHint") != null, "goal, progress and hint show")
	_assert(_button("GoQuest_pro_02_first_sale").text == "Go to Market" and _main_buttons() == 1, "one main button says where it goes")
	var done := _find("QuestCard_pro_01_catch_three")
	_assert(done != null and _has_script(done, PaperKit.StruckLabel), "the finished step is crossed out below")
	_button("GoQuest_pro_02_first_sale").pressed.emit()
	await _frames(3)
	_assert(_hud.get_active_panel() == "market", "the main button opens the Market")
	_hud.open_panel("quests")
	await _frames(3)


func _test_side_quests() -> void:
	_panel.set_tab("side")
	await _frames(2)
	var offers := _sim.quests.get_side_quests("available")
	_assert(offers.size() >= 2, "the prologue has offers to test with")
	var first := str(offers[0]["id"])
	var second := str(offers[1]["id"])
	_assert(_panel.get_selected_quest() == first and _find("QuestNote") != null, "the first offer is on the note")
	_assert(_text(_panel.content).contains("Doing") and _text(_panel.content).contains("On offer") and _find("LaterSideQuests") != null, "one list with doing, on offer and what opens later")
	_button("QuestRow_%s" % second).grab_focus()
	await _key(KEY_ENTER)
	_assert(_panel.get_selected_quest() == second and _text(_find("QuestNote")).contains(str(offers[1]["description"])), "Enter on a row puts it on the note")
	var held := root.gui_get_focus_owner()
	_assert(held != null and held.name == "QuestRow_%s" % second, "the keyboard stays on the row")
	_assert(_main_buttons() == 1, "one main button on the page")
	_button("AcceptOffer_%s" % second).grab_focus()
	await _key(KEY_ENTER)
	_quiet()
	await _frames(2)
	_assert(_sim.quests.get_quest_state(second) == "active", "Enter accepts the quest")
	_assert(_find("AcceptOffer_%s" % second) == null and _find("PinQuest_%s" % second) != null, "the note now shows the running quest")
	held = root.gui_get_focus_owner()
	_assert(held != null and _panel.is_ancestor_of(held), "the keyboard stays in the journal after accepting")
	_button("PinQuest_%s" % second).pressed.emit()
	await _frames(2)
	_assert(_sim.quests.is_focused(second) and _button("PinQuest_%s" % second).button_pressed, "the quest can be shown on the harbor screen")
	# The last two days are urgent, and not by color alone.
	var state: Dictionary = _sim.quests.quest_states[second]
	state["deadline_day"] = _sim.calendar.total_days + 1
	_panel.refresh()
	await _frames(2)
	_assert(_text(_find("QuestCard_%s" % second)).contains("1 day left"), "a short deadline is counted")
	_sim.quests._complete_quest(second)
	_quiet()
	_panel.select_quest(second)
	await _frames(2)
	_assert(_text(_panel.content).contains("Finished") and _main_buttons() == 0, "a finished quest has nothing left to press")


func _test_contracts() -> void:
	_sim.story.chapter = "ch4"
	_sim.story.active_chapter = "ch4"
	var open_id := ""
	var shut_id := ""
	for q in _sim.quests.get_side_quests("available"):
		if str(q["type"]) == "contract":
			if str(q["blocked"]) == "" and open_id == "":
				open_id = str(q["id"])
			elif str(q["blocked"]) != "" and shut_id == "":
				shut_id = str(q["id"])
	_assert(shut_id != "", "a contract with a condition is on offer")
	if shut_id != "":
		_panel.select_quest(shut_id)
		await _frames(2)
		var reason := str(_sim.quests.get_offer_view(shut_id)["blocked"])
		_assert(_button("SignContract_%s" % shut_id).disabled and _text(_find("BlockedReason")).contains(reason), "a blocked contract says why next to its button")
	_sim.unlocks.open_all()
	if open_id == "":
		open_id = "ctr_auction_sardine"
	_panel.select_quest(open_id)
	await _frames(2)
	var note := _text(_find("QuestNote"))
	_assert(note.contains("deliveries, one every") and note.contains("Miss a delivery"), "a contract shows its cycles and what a miss costs: %s" % note)
	_button("SignContract_%s" % open_id).pressed.emit()
	await _frames(2)
	_assert(_find("ActiveContract_%s" % open_id) != null and _text(_find("QuestNote")).contains("Delivery 1 of"), "a signed contract moves to Doing")


func _test_unlocks() -> void:
	_sim.unlocks.opened.clear()
	_panel.set_tab("unlocks")
	await _frames(2)
	var next := _sim.unlocks.upcoming()
	_assert(not next.is_empty(), "something opens next")
	for entry in next:
		var row := _find("Unlock_%s" % str(entry["id"]).replace(":", "_"))
		_assert(row != null, "%s has a row" % entry["id"])
		if row != null:
			_assert(_text(row).contains(" of ") and row.find_child("UnlockGo_*", true, false) != null, "%s shows progress and is a button" % entry["id"])
	for d: Dictionary in _sim.unlocks.defs:
		_assert(QuestPanel.PLACES.has(str(d["id"]).get_slice(":", 0)), "%s has a place" % d["id"])
	for entry in next:
		if str(entry["id"]).begins_with("rod:"):
			_button("UnlockGo_%s" % str(entry["id"]).replace(":", "_")).pressed.emit()
			await _frames(3)
			_assert(_hud.get_active_panel() == "netloft", "a rod's row opens the Net Loft")
			_hud.open_panel("quests")
			await _frames(3)
			break


func _test_awards() -> void:
	_sim.quests.unlocked_milestones["ms_golden_morph"] = true
	_panel.set_tab("awards")
	await _frames(2)
	for m in _sim.quests.get_milestones():
		var stamp := _find("Milestone_%s" % m["id"])
		_assert(stamp != null and QuestPanel.STAMPS.has(m["id"]) and str(m.get("label", "")) != "", "%s has a stamp, a picture and a short text" % m["id"])
		if stamp != null:
			_assert(_text(stamp).contains("Earned") == bool(m["unlocked"]) and stamp.tooltip_text == str(m["description"]), "%s says earned or its progress, full text on hover" % m["id"])
	for id: String in QuestPanel.STAMPS:
		_assert(ResourceLoader.exists("res://assets/%s.png" % QuestPanel.STAMPS[id][0]), "the picture for %s exists" % id)


func _test_tabs() -> void:
	for id: String in ["story", "side", "unlocks", "awards"]:
		var tab := _panel.find_child("QuestTab_%s" % id, true, false) as Button
		tab.grab_focus()
		await _key(KEY_ENTER)
		_assert(_panel.get_tab() == id and root.gui_get_focus_owner() == tab, "Enter opens %s and stays on its tab" % id)
	_assert(_panel.get_title() == "Quest Journal", "the title stays the same on every page")


func _test_freeplay() -> void:
	var kept := _sim.quests.quest_states.duplicate(true)
	for id: String in _sim.quests.catalog:
		if str((_sim.quests.catalog[id] as Dictionary).get("type", "")) == "story":
			_sim.quests.quest_states[id] = {"id": id, "state": "completed", "progress": {}}
	_sim.story.chapter = "freeplay"
	_sim.story.active_chapter = ""
	_panel.set_tab("story")
	await _frames(2)
	_assert(_text(_panel).contains("Freeplay") and _text(_panel.content).contains("No story step is active") and _main_buttons() == 0, "after the finale the story page still works")
	_sim.quests.quest_states = kept
	_sim.story.chapter = "ch4"
	_sim.story.active_chapter = "ch4"


## No page is wider than the panel and no line is cut off, in both languages.
func _test_fit() -> void:
	_sim.quests.reset_board()
	for lang: String in ["en", "id"]:
		TranslationServer.set_locale(lang)
		for tab: String in ["story", "side", "unlocks", "awards"]:
			_panel.set_tab(tab)
			await _frames(3)
			var where := "%s %s" % [lang, tab]
			_assert(_panel.get_combined_minimum_size().x <= HarborHUD.DRAWER_WIDTH, "%s is not wider than the drawer (%.0f)" % [where, _panel.get_combined_minimum_size().x])
			_check_labels(_panel, where)
		var bottom := 0.0
		for spec: Array in QuestPanel.TABS:
			var tab := _panel.find_child("QuestTab_%s" % spec[0], true, false) as Control
			_assert(tab.position.y >= bottom, "%s: the tab %s does not cover the one above" % [lang, spec[0]])
			bottom = tab.position.y + tab.size.y
		_assert(bottom <= _panel.size.y, "%s: all four tabs fit on the edge (%.0f in %.0f)" % [lang, bottom, _panel.size.y])
		_panel.set_tab("side")
		for state: String in ["active", "available"]:
			for q in _sim.quests.get_side_quests(state):
				_panel.select_quest(str(q["id"]))
				await _frames(2)
				_assert(_panel.scroll_box.size.y >= 170.0, "%s: the note for %s leaves room for the list (%.0f)" % [lang, q["id"], _panel.scroll_box.size.y])
				_assert(_panel.get_combined_minimum_size().x <= HarborHUD.DRAWER_WIDTH, "%s: the note for %s is not too wide (%.0f)" % [lang, q["id"], _panel.get_combined_minimum_size().x])


func _check_labels(node: Node, where: String) -> void:
	if node is Label and (node as Label).is_visible_in_tree():
		var lbl := node as Label
		for glyph: String in FORBIDDEN_GLYPHS:
			_assert(not lbl.text.contains(glyph), "%s: '%s' has the glyph %s" % [where, lbl.text, glyph])
		# A row in the list may shorten its goal: the note and the tooltip have all of it.
		if lbl.autowrap_mode == TextServer.AUTOWRAP_OFF and not (where.ends_with("side") and lbl.get_theme_font_size("font_size") == 12):
			var need := lbl.get_theme_font("font").get_string_size(Loc.t(lbl.text), HORIZONTAL_ALIGNMENT_LEFT, -1.0, lbl.get_theme_font_size("font_size")).x
			_assert(need <= lbl.size.x + 1.0, "%s: '%s' is cut off (%.0f in %.0f)" % [where, lbl.text, need, lbl.size.x])
	for child in node.get_children():
		_check_labels(child, where)


# --- Helpers ---

func _quiet() -> void:
	_hud._modal_queue.clear()
	_hud.get_modal().visible = false
	_hud.get_dialogue_box().finish()
	_hud.get_cutscene_player().skip()


func _find(node_name: String) -> Control:
	return _panel.find_child(node_name, true, false) as Control


func _button(node_name: String) -> Button:
	return _find(node_name) as Button


func _main_buttons() -> int:
	return _panel.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.theme_type_variation == &"HarborMainButton").size()


func _has_script(node: Node, script: Variant) -> bool:
	return node.find_children("*", "Label", true, false).any(func(n: Node) -> bool: return is_instance_of(n, script))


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

extends SceneTree
## Indonesian (#114). The game is switched to Bahasa Indonesia while it runs:
## nothing on screen may stay English, no text may be cut off at 1280x720, and
## a harbor saved in one language opens in the other.
## tests/verify_m27_language.gd plays far more screens in a made-up language.

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0
var _english: Dictionary = {} # texts of the game whose Indonesian is different
var _found: Dictionary = {}
var _scene: Node
var _sim: HarborSim
var _hud: HarborHUD
var _settings: Node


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


func _run() -> void:
	root.size = Vector2i(1280, 720)
	SaveGame.save_dir = "user://verify_m30_saves"
	_settings = root.get_node("Settings")
	_settings.set("path", "user://verify_m30.cfg")
	_test_setting()
	_read_translation()
	await _look_at_menu()
	await _start_harbor()
	await _switch_in_dialogue()
	await _look_at_harbor()
	await _save_in_both()
	for what: String in _found:
		_assert(false, "%s: %s" % [_found[what], what])
	_settings.call("set_value", "ui/language", "")
	DirAccess.remove_absolute("user://verify_m30.cfg")
	print("verify_m30_indonesian: %d checks, %d failures" % [_checks, _failures.size()])
	root.get_node("App").call("quit", 1 if not _failures.is_empty() else 0)


func _test_setting() -> void:
	_assert(_settings.call("get_language") == "en", "no choice yet: English here")
	_settings.call("next_language")
	_assert(TranslationServer.get_locale() == "id", "the choice works at once")
	_assert(Loc.t("Harbor") == "Pelabuhan", "the translation is loaded")
	_assert(Loc.t("No such text") == "No such text", "a missing text shows in English")
	_settings.call("load_settings")
	_settings.call("apply_all")
	_assert(TranslationServer.get_locale() == "id", "the choice is still there next time")
	_settings.call("set_value", "ui/language", "nonsense")
	_assert(TranslationServer.get_locale() == "en", "an unknown language is English")
	_settings.call("set_value", "ui/language", "en")


func _read_translation() -> void:
	var po := load("res://locale/id.po") as Translation
	_assert(po != null and po.get_message_count() > 2900, "the translation is complete")
	if po == null:
		return
	var translated: Dictionary = {}
	for text in po.get_message_list():
		translated[str(po.get_message(text))] = true
	for text in po.get_message_list():
		var shown := str(po.get_message(text))
		if shown != str(text) and not translated.has(str(text)) and str(text).length() > 3:
			_english[str(text)] = _pattern(str(text)) if str(text).contains("%") else null


func _pattern(text: String) -> RegEx:
	var spec := RegEx.create_from_string("%[-+0-9.]*[sdfx]")
	var words := RegEx.create_from_string("[A-Za-z]{3,}")
	if words.search(spec.sub(text, "", true)) == null:
		return null
	var out := ""
	var from := 0
	for m in spec.search_all(text):
		var plural := m.get_start() > 0 and text[m.get_start() - 1] != " " and text[m.get_start() - 1].to_lower() != text[m.get_start() - 1].to_upper()
		out += _plain(text.substr(from, m.get_start() - from)) + ("(s|es)?" if plural else "[^\\n]*")
		from = m.get_end()
	return RegEx.create_from_string("^" + out + _plain(text.substr(from)) + "$")


func _plain(text: String) -> String:
	var out := ""
	for c in text.replace("%%", "%"):
		out += "\\" + c if "\\^$.|?*+()[]{}".contains(c) else c
	return out


func _look_at_menu() -> void:
	var menu := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate() as Control
	root.add_child(menu)
	await _frames(4)
	var b := menu.find_child("LanguageBtn", true, false) as Button
	_assert(b != null and b.text == "English", "the menu names the language")
	b.pressed.emit()
	await _frames(3)
	_assert(b.text == "Bahasa Indonesia" and TranslationServer.get_locale() == "id", "one click switches it")
	for view: String in ["home", "new", "load", "settings", "help"]:
		menu.call("show_view", view, false)
		await _frames(3)
		_look("main menu " + view)
	menu.queue_free()
	await _frames(3)


func _start_harbor() -> void:
	_settings.call("set_value", "ui/language", "en")
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(4)
	_sim = _scene.get("sim")
	_sim.autosave_enabled = false
	_hud = _scene.get_node("HUD/HarborHUD") as HarborHUD
	_sim.story.begin_new_game(false)
	await _frames(4)
	_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()
	_hud.guide.skip()


func _switch_in_dialogue() -> void:
	var box := _hud.get_dialogue_box()
	var id := str(_sim.story.dialogues.keys()[0])
	box.start_dialogue(id)
	await _frames(2)
	var line := box.find_child("DialogueText", true, false) as Label
	var english := line.text
	_settings.call("set_value", "ui/language", "id")
	await _frames(2)
	_assert(line.text != english and line.text == Loc.t(english), "the line goes on in Indonesian")
	_look("dialogue")
	for dialogue: String in _sim.story.dialogues:
		var lines := (_sim.story.get_dialogue(dialogue).get("lines", []) as Array)
		box.start_dialogue(dialogue)
		for i in lines.size():
			box.call("_show_line", i)
			box.reveal_instant()
			await _frames(1)
			_look("dialogue %s %d" % [dialogue, i])
			_fits_card(box, "%s %d" % [dialogue, i])
	box.finish()
	_settings.call("set_value", "ui/language", "en")


## The card grows with its text; it may not grow over the top of the screen.
func _fits_card(box: DialogueBox, where: String) -> void:
	var card := box.find_child("DialogueCard", true, false) as Control
	if card.get_global_rect().end.y > 721.0 or card.get_global_rect().position.y < 330.0:
		_found[where] = "dialogue card too tall (%s)" % card.get_global_rect()


## Grows the harbor in English, then switches: what was made before must follow.
func _look_at_harbor() -> void:
	_sim.unlocks.open_all()
	_sim.debug_set_tier(3)
	_sim.company.money = 60000.0
	_sim.company.reputation = 4.5
	_sim.company.know_how = 60
	_sim.unlock_smoker()
	for plot: Array in [["e", "crew_mess"], ["f", "boat_shed"], ["g", "aquarium"], ["h", "training_shed"]]:
		_sim.build_on_plot(plot[0], plot[1])
	for staff in _sim.get_available_staff().slice(0, 4):
		_sim.hire_staff(str(staff["id"]))
	var haul := CatchResult.new()
	for id: String in ["cod", "herring", "mackerel", "haddock", "halibut", "crab"]:
		haul.add_hand_catch(_sim.species_db.get_by_id(id), {"weight_kg": 2.0, "handling": 0.9})
	_sim.ingest_catch_result(haul)
	for _i in 9:
		_sim.tick_day()
		_sim.pending_event = {}
	_sim.start_tier_upgrade()
	_hud.refresh()
	await _frames(3)
	_quiet()
	await create_timer(6.0).timeout # toasts and floating numbers fade out in their own language
	_quiet()
	_settings.call("set_value", "ui/language", "id")
	await _frames(4)
	_look("harbor after the switch")
	for spec: Array in [["trip"], ["boatshed", "parts", "fleet", "buy"], ["market", "market", "stock", "smoke", "bait"], ["staff", "roster", "hire", "train"], ["netloft", "gear", "lures", "pots"], ["build"],
			["town", "town", "npcs", "board", "kitchen"], ["quests", "story", "side", "unlocks", "awards"], ["aquarium", "tanks", "trophies", "ledger"], ["branch"], ["journal"]]:
		_quiet()
		_hud.open_panel(str(spec[0]))
		for tab: String in (spec.slice(1) if spec.size() > 1 else [""]):
			if tab != "":
				_hud.get_panel(str(spec[0])).call("set_tab", tab)
			await _frames(3)
			_hud.get_modal().visible = false
			_look("%s %s" % [spec[0], tab])
	_hud.show_angler()
	await _frames(3)
	_look("angler")
	_hud.close_panel()
	_hud.open_sea_chart()
	await _frames(3)
	_look("sea chart")
	_hud.close_sea_chart()
	_quiet()
	await _popups()
	_hud.open_harbor_menu()
	_hud.get_modal().open_settings()
	await _frames(3)
	_look("settings")
	_hud.get_modal().close_pages()
	_hud.get_modal().open_help()
	await _frames(3)
	_look("help")
	_hud.get_modal().close_pages()
	await _frames(3)
	_look("harbor menu")
	_hud.close_harbor_menu()
	_quiet()
	for mode: String in ["pier", "boat"]:
		_scene.call("enter_view", "fishing", {"mode": mode})
		await _frames(6)
		var fishing: Fishing3D = _scene.get("_fishing")
		for state: String in ["READ", "CAST", "RETRIEVE", "STRIKE"]:
			fishing.controller._set_state(FishingController.State[state])
			await _frames(2)
			_look("fishing %s %s" % [mode, state])
		_scene.call("enter_view", "diorama")
		await _frames(4)
		_quiet()


func _popups() -> void:
	var m := _hud.get_modal()
	var shots: Dictionary = {
		"fishing choice": m.show_fishing_choice,
		"sea day": m.show_sea_day.bind({"ground_id": "kelp_trench", "ground_name": "Kelp Trench", "bands": ["mid", "deep"], "day": 1, "total_days": 3, "deckhands": 2}),
		"festival": m.show_festival_invite.bind(_sim.events.get_festival_rivals()),
		"festival won": m.show_festival_outcome.bind({"won": true, "rank": 1, "player_kg": 12.4, "prize": 120.0, "rep_gain": 0.5, "kh_gain": 5}),
		"year": m.show_year_review.bind({"year": 1, "money": 5230.0, "reputation": 2.4, "know_how": 31, "sales_count": 48, "discovered_species": 14, "festival_wins": 1}),
		"perk": m.show_crew_perk_choice.bind(str(_sim.crew.hired_staff[0]["id"]), 3),
		"buyout": m.show_buyout_confirm.bind(12000.0),
		"loan": m.show_bank_loan_offer.bind({}),
		"demo end": m.show_demo_end,
	}
	for tier: Dictionary in _sim.layout.tiers:
		shots["tier %s" % tier["id"]] = m.show_tier_reveal.bind(tier, [])
	for ev: Dictionary in _sim.events.events_pool:
		shots["event %s" % ev["id"]] = m.show_event.bind(ev)
	for def in _sim.quests.get_quests_by_type("story", "active"):
		shots["quest done %s" % def["id"]] = m.show_quest_complete.bind(def, {"money": 50.0, "reputation": 0.2, "know_how": 3})
	for shot: String in shots:
		m.visible = false
		(shots[shot] as Callable).call()
		await _frames(2)
		_look("popup " + shot)
		_sim.pending_event = {}
	_quiet()


func _save_in_both() -> void:
	var money := _sim.company.money
	var crates := _sim.cold_store.size()
	var data := JSON.stringify(_sim.to_dict())
	_assert(not data.contains("Gudang Dingin") and not data.contains("Pelabuhan"), "a save made in Indonesian keeps ids and English names")
	_assert(_hud.save_to_slot("slot_1"), "saved in Indonesian")
	_settings.call("set_value", "ui/language", "en")
	_assert(_hud.load_from_slot("slot_1"), "opens in English")
	await _frames(6)
	_assert(is_equal_approx(_sim.company.money, money) and _sim.cold_store.size() == crates, "with everything in it")


func _quiet() -> void:
	_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()
	_hud.get_modal().visible = false


func _look(where: String) -> void:
	_checks += 1
	for node in root.find_children("*", "", true, false):
		if node is Control and not (node as Control).is_visible_in_tree():
			continue
		if node is Node3D and not (node as Node3D).is_visible_in_tree():
			continue
		if not node.can_auto_translate():
			continue
		if node is Control:
			_judge(node, (node as Control).tooltip_text, where + " tooltip")
		if node is OptionButton:
			for i in (node as OptionButton).item_count:
				_judge(node, (node as OptionButton).get_item_text(i), where)
		elif node is Label or node is Button or node is Label3D:
			_judge(node, str(node.get("text")), where)
		_judge_room(node, where)


func _judge(node: Node, text: String, where: String) -> void:
	var shown := str(node.tr(text))
	if shown.length() < 4 or _found.has(shown.c_escape()):
		return
	var english := _english.has(shown)
	if not english and shown == text:
		for key: String in _english:
			var p := _english[key] as RegEx
			if p != null and p.search(shown) != null:
				english = true
				where += " as '%s'" % key.c_escape()
				break
	if english:
		_found[shown.c_escape()] = "English on %s (%s)" % [where, node.name]


## Cut-off letters: a text wider than a control that can't grow or wrap. Texts
## that end in "..." in English too, such as the Logbook hints, have a tooltip.
func _judge_room(node: Node, where: String) -> void:
	if not (node is Label or node is Button) or node.get_viewport() != root:
		return
	var c := node as Control
	var shown := str(c.tr(str(c.get("text"))))
	if shown == "":
		return
	var cut := false
	if node is Label:
		var l := node as Label
		if l.clip_text or l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
			if l.autowrap_mode == TextServer.AUTOWRAP_OFF:
				cut = _wide(l, shown) > l.size.x + 1.0 and (shown == l.text or _wide(l, l.text) <= l.size.x + 1.0)
			else:
				cut = l.get_visible_line_count() < l.get_line_count()
		elif l.max_lines_visible > 0:
			cut = l.max_lines_visible < l.get_line_count()
	else:
		var b := node as Button
		if (b.clip_text or b.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING) and b.autowrap_mode == TextServer.AUTOWRAP_OFF:
			var inner := b.size.x - b.get_theme_stylebox("normal").get_minimum_size().x
			cut = _wide(b, shown) > inner + 1.0
	if cut:
		_found[shown.c_escape()] = "Cut off on %s (%s, %.0f px)" % [where, node.name, c.size.x]
	var up := c.get_parent()
	while up != null:
		if up is ScrollContainer or (up is Control and (up as Control).clip_contents):
			return
		up = up.get_parent()
	var r := c.get_global_rect()
	if r.position.x < -1.0 or r.end.x > 1281.0 or r.position.y < -1.0 or r.end.y > 721.0:
		_found[shown.c_escape()] = "Outside the screen on %s (%s)" % [where, r]


func _wide(c: Control, text: String) -> float:
	var out := 0.0
	for line in text.split("\n"):
		out = maxf(out, c.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x)
	return out

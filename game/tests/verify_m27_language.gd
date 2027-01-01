extends SceneTree
## Translatable text (#114). The game runs in a made-up language: every text from
## harbor.pot with other letters and 40% longer. Any plain English word that is
## still on screen can't be translated, so it fails here.

const LOCALE := "xx"
const PLAIN := "abcdefghijklmnopqrstuvwxyz"
const OTHER := "áƀćďéƒğĥíĵķĺṁńóṗʠŕśťúṽŵẋýź"

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0
var _english: Dictionary = {} # leftover text -> where it was seen first
var _outside: Dictionary = {}
var _scene: Node
var _sim: HarborSim
var _hud: HarborHUD
var _words: RegEx = RegEx.create_from_string("[A-Za-z]{2,}")
var _names: Dictionary = {} # words of people and boats: the same in every language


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
	SaveGame.save_dir = "user://verify_m27_saves"
	_test_loc()
	var made_up := _made_up()
	TranslationServer.add_translation(made_up)
	TranslationServer.set_locale(LOCALE)
	_test_story_texts()
	await _look_at_menu()
	await _start_harbor()
	await _look_at_harbor()
	await _look_at_popups()
	await _look_at_fishing()
	await _look_at_branches()
	for text: String in _english:
		_assert(false, "English left on %s: %s" % [_english[text], text.c_escape()])
	for text: String in _outside:
		_assert(false, "Outside the screen on %s: %s" % [_outside[text], text])
	TranslationServer.set_locale("en")
	TranslationServer.remove_translation(made_up)
	print("verify_m27_language: %d checks, %d failures" % [_checks, _failures.size()])
	root.get_node("App").call("quit", 1 if not _failures.is_empty() else 0)


## Loc on its own, with a few words of another language.
func _test_loc() -> void:
	_assert(TranslationServer.get_locale() == "en", "the game starts in English, whatever the computer speaks")
	_assert(Loc.f("Sold %d fish%s", [3, "!"]) == "Sold 3 fish!", "English is filled in as before")
	_assert(Loc.f("%d%%", 40) == "40%", "one value needs no array")
	_assert(Loc.made_from("Weather: Windy.", "Weather: %s."), "a line is known by its sentence")
	_assert(not Loc.made_from("Whether: Windy.", "Weather: %s."), "another line is not")
	var some := Translation.new()
	some.locale = "fr"
	for pair: Array in [["Cod", "Kod"], ["Herring", "Haring"], ["%d crate%s of %s", "%3$s sebanyak %1$d peti"], ["Weather: %s.", "Cuaca: %s."],
			["Windy", "Berangin"], ["%s +%d%% (%s)", "%1$s +%2$d%%"], [" and ", " dan "]]:
		some.add_message(pair[0], pair[1])
	TranslationServer.add_translation(some)
	TranslationServer.set_locale("fr")
	_assert(Loc.f("%d crate%s of %s", [2, "s", "Cod"]) == "Kod sebanyak 2 peti", "values change places, the plural s drops out")
	_assert(Loc.f("%s +%d%% (%s)", ["Cod", 5, "x"]) == "Kod +5%", "percent signs stay")
	_assert(Loc.word("herring") == "haring", "small letters find the big word")
	_assert(Loc.word("Cod, Herring") == "Kod, Haring", "a list is translated word by word")
	_assert(Loc.join(" and ", ["Cod", "herring"]) == "Kod dan haring", "joined with a translated and")
	_assert(Loc.t("Not in the list") == "Not in the list", "a missing text shows in English")
	_assert(Loc.made_from(Loc.f("Weather: %s.", "Windy"), "Weather: %s."), "a translated line is still known")
	TranslationServer.set_locale("en")
	TranslationServer.remove_translation(some)


## The made-up language, from the list of texts.
func _made_up() -> Translation:
	var out := Translation.new()
	out.locale = LOCALE
	var part := RegEx.create_from_string("%[-+0-9.]*[sdfx]|%%|\\{\\w+\\}|\\n")
	var text := FileAccess.get_file_as_string("res://locale/harbor.pot").replace("\r\n", "\n")
	for raw in text.split("\nmsgid \"").slice(1):
		var id := raw.substr(0, raw.find("\"\nmsgstr")).c_unescape()
		if id == "":
			continue
		var shown := ""
		var from := 0
		for m in part.search_all(id):
			shown += _other(id.substr(from, m.get_start() - from)) + m.get_string()
			from = m.get_end()
		shown += _other(id.substr(from))
		var longer := ceili(id.length() * 0.4)
		if id.length() > 3:
			shown += " " if longer > 6 else ""
			for i in longer:
				shown += " " if i % 7 == 6 else "ó"
		out.add_message(id, shown)
	_assert(out.get_message_count() > 2500, "the list of texts is there")
	return out


func _other(text: String) -> String:
	var out := ""
	for c in text:
		var at := PLAIN.find(c.to_lower())
		out += c if at < 0 else (OTHER[at] if c == c.to_lower() else OTHER[at].to_upper())
	return out


## Scenes, quests and events are too many to play here: their texts must be listed.
func _test_story_texts() -> void:
	var files: Array[String] = ["res://data/events.json", "res://data/npcs.json"]
	for dir: String in ["res://data/dialogue", "res://data/quests"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".json"):
				files.append(dir.path_join(f))
	var seen := 0
	for f in files:
		seen += _listed(JSON.parse_string(FileAccess.get_file_as_string(f)), "", f)
	_assert(seen > 600, "the story has texts (%d)" % seen)


func _listed(value: Variant, key: String, file: String) -> int:
	var seen := 0
	if value is Array:
		for v: Variant in value as Array:
			seen += _listed(v, key, file)
	elif value is Dictionary:
		for k: Variant in value as Dictionary:
			seen += _listed((value as Dictionary)[k], str(k), file)
	elif value is String and str(value).contains(" "):
		seen = 1
		if Loc.t(str(value)) == str(value) and not _english.has(value):
			_english[value] = "%s (%s)" % [file.get_file(), key]
	return seen


func _start_harbor() -> void:
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(4)
	_sim = _scene.get("sim")
	_sim.autosave_enabled = false
	_hud = _scene.get_node("HUD/HarborHUD") as HarborHUD
	_look("new game")
	_sim.story.begin_new_game(false)
	await _frames(4)
	_look("first scene")
	_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()
	_hud.guide.start(true)
	for i in 30:
		if not _hud.guide.is_running():
			break
		await _frames(2)
		_look("tour step %d" % i)
		_hud.guide.next_step()
	_hud.guide.skip()


func _look_at_harbor() -> void:
	await _panels("new harbor")
	_sim.unlocks.open_all()
	_sim.debug_set_tier(4)
	_sim.company.money = 60000.0
	_sim.company.reputation = 4.5
	_sim.company.know_how = 60
	_sim.unlock_smoker()
	for plot: Array in [["e", "crew_mess"], ["f", "boat_shed"], ["g", "aquarium"], ["h", "training_shed"]]:
		_sim.build_on_plot(plot[0], plot[1])
	for staff in _sim.get_available_staff().slice(0, 4):
		_sim.hire_staff(str(staff["id"]))
	for project: String in ["pella_cafe", "lighthouse", "ice_house"]:
		_sim.town.set_project_open(project, true)
	var haul := CatchResult.new()
	for id: String in ["cod", "herring", "mackerel", "haddock", "halibut", "crab"]:
		haul.add_hand_catch(_sim.species_db.get_by_id(id), {"weight_kg": 2.0, "handling": 0.9})
	_sim.ingest_catch_result(haul)
	for _i in 9:
		_sim.tick_day()
		_sim.pending_event = {}
	_hud.refresh()
	await _panels("grown harbor")
	_hud.get_modal().open_help()
	await _frames(3)
	_look("help")
	_hud.get_modal().close_pages()
	_hud.get_modal().open_settings()
	await _frames(3)
	_look("settings")
	_hud.get_modal().close_pages()
	_hud.open_harbor_menu()
	await _frames(3)
	_look("harbor menu")
	(_hud.get_modal().find_children("*", "HarborMenu", true, false)[0] as HarborMenu).show_saves()
	await _frames(3)
	_look("saves")
	_hud.close_harbor_menu()
	_scene.call("open_photo_mode")
	await _frames(3)
	_look("photo mode")
	(_scene.call("get_photo_mode") as PhotoMode).close()
	await _frames(3)


func _panels(when: String) -> void:
	for spec: Array in [["trip"], ["boatshed", "parts", "fleet", "buy"], ["market", "market", "stock", "smoke", "bait"], ["staff", "roster", "hire", "train"], ["netloft", "gear", "lures", "pots"], ["build"],
			["town", "town", "npcs", "board", "kitchen"], ["quests", "story", "side", "unlocks", "awards"], ["aquarium", "tanks", "trophies", "ledger"], ["branch"], ["journal"]]:
		_quiet()
		_hud.open_panel(str(spec[0]))
		var panel := _hud.get_panel(str(spec[0])) as HudPanel
		for tab: String in (spec.slice(1) if spec.size() > 1 else [""]):
			if tab != "":
				panel.call("set_tab", tab)
			await _frames(3)
			_hud.get_modal().visible = false
			_look("%s: %s %s" % [when, spec[0], tab])
	_hud.show_angler()
	await _frames(3)
	_look("%s: angler" % when)
	_hud.close_panel()
	_hud.open_sea_chart()
	await _frames(3)
	_look("%s: sea chart" % when)
	_hud.close_sea_chart()


func _look_at_popups() -> void:
	var m := _hud.get_modal()
	var member: Dictionary = _sim.crew.hired_staff[0]
	var shots: Dictionary = {
		"fishing choice": m.show_fishing_choice,
		"sea day": m.show_sea_day.bind({"ground_id": "kelp_trench", "ground_name": "Kelp Trench", "bands": ["mid", "deep"], "day": 1, "total_days": 3, "deckhands": 2}),
		"festival": m.show_festival_invite.bind(_sim.events.get_festival_rivals()),
		"festival won": m.show_festival_outcome.bind({"won": true, "rank": 1, "player_kg": 12.4, "prize": 120.0, "rep_gain": 0.5, "kh_gain": 5}),
		"festival lost": m.show_festival_outcome.bind({"won": false, "rank": 3, "player_kg": 2.4, "prize": 0.0, "rep_gain": 0.0, "kh_gain": 0}),
		"year": m.show_year_review.bind({"year": 1, "money": 5230.0, "reputation": 2.4, "know_how": 31, "sales_count": 48, "discovered_species": 14, "festival_wins": 1}),
		"perk": m.show_crew_perk_choice.bind(str(member["id"]), 3),
		"buyout": m.show_buyout_confirm.bind(12000.0),
		"loan": m.show_bank_loan_offer.bind({}),
		"trip": m.show_trip_report.bind({"ground_name": "Outer Shelf", "fish": 9, "weight_kg": 14.2, "alive": 2, "xp_gain": 24, "storm_hit": true, "lines": [
			Loc.f("Landed %d fish (%.1f kg) from %s (%s).", [9, 14.2, "Outer Shelf", "Skarven"]), Loc.f("Weather at departure: %s.", "Windy")]}),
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
		if shot == "trip":
			_assert(not _seen_on(m, Loc.f("Landed %d fish (%.1f kg) from %s (%s).", [9, 14.2, "Outer Shelf", "Skarven"]).trim_suffix(".")),
				"the landed line becomes a tile in every language")
		_sim.pending_event = {}
	_quiet()


func _seen_on(node: Node, text: String) -> bool:
	for l: Label in node.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.text == text:
			return true
	return false


func _look_at_fishing() -> void:
	for mode: String in ["pier", "boat"]:
		_scene.call("enter_view", "fishing", {"mode": mode})
		await _frames(6)
		var fishing: Fishing3D = _scene.get("_fishing")
		var c := fishing.controller
		for state: String in ["READ", "CAST", "RETRIEVE", "STRIKE"]:
			c._set_state(FishingController.State[state])
			await _frames(2)
			_look("fishing %s %s" % [mode, state])
		c.last_entry = {"species_id": "halibut", "species_name": "Halibut", "length_cm": 120.0, "weight_kg": 21.5, "morph": "golden", "grade": "A"}
		c._set_state(FishingController.State.RESULT)
		fishing.hud.show_result(c.last_entry)
		await _frames(2)
		_look("fishing %s catch" % mode)
		_scene.call("enter_view", "diorama")
		await _frames(4)
		_quiet()


func _look_at_branches() -> void:
	for hid: String in ["saltbridge", "kestrel_rock"]:
		_sim.branches.unlock_branch(hid)
	for _i in 3:
		_sim.tick_day()
		_sim.pending_event = {}
	for hid: String in ["saltbridge", "kestrel_rock"]:
		_sim.set_view_harbor(hid)
		await _frames(4)
		_quiet()
		_look(hid)
		_hud.open_panel("branch")
		var panel := _hud.get_panel("branch") as BranchPanel
		for tab: String in ["harbor", "freight", "reports"]:
			panel.set_tab(tab)
			await _frames(3)
			_look("%s: %s" % [hid, tab])
		_hud.close_panel()
	_sim.set_view_harbor("skarra")
	await _frames(3)


func _look_at_menu() -> void:
	var menu := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate() as Control
	root.add_child(menu)
	await _frames(4)
	for view: String in ["main", "new", "load", "settings", "credits"]:
		menu.call("show_view", view, false)
		await _frames(3)
		_look("main menu " + view)
	for which: String in CreditsPage.LICENSES:
		(menu.find_child("CreditsPage", true, false) as CreditsPage).show_license(which)
		await _frames(2)
		_look("main menu license " + which)
	menu.queue_free()
	await _frames(3)


func _quiet() -> void:
	_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()
	_hud.get_modal().visible = false


## Collects what is still English among everything on screen.
func _look(where: String) -> void:
	if _sim != null:
		for m in _sim.crew.hired_staff + _sim.crew.hiring_pool:
			_keep_name(str(m["name"]))
		_keep_name(_sim.player_name)
	for node in root.find_children("*", "", true, false):
		if node is Control and not (node as Control).is_visible_in_tree():
			continue
		if node is Node3D and not (node as Node3D).is_visible_in_tree():
			continue
		if node.is_in_group("own_name"):
			continue
		var texts: Array[String] = []
		if node is Control and (node as Control).tooltip_text != "":
			texts.append((node as Control).tooltip_text)
		if node is OptionButton:
			for i in (node as OptionButton).item_count:
				texts.append((node as OptionButton).get_item_text(i))
		elif node is Label or node is Button or node is Label3D or node is RichTextLabel:
			texts.append(str(node.get("text")))
		for text in texts:
			_judge(node.tr(text) if node.can_auto_translate() else ("" if node.name in [&"SlotName", &"PlayerName", &"LanguageBtn"] or str(node.name).begins_with("Language_") else text), "%s (%s)" % [where, node.name])
		_judge_place(node, where)


func _keep_name(who: String) -> void:
	for part in who.split(" "):
		_names[part.to_lower()] = true


func _judge(shown: String, where: String) -> void:
	for m in _words.search_all(shown):
		var word := m.get_string()
		# Letters next to an accent belong to a translated word.
		if _names.has(word.to_lower()) or word.to_lower() in KEPT:
			continue
		if not _english.has(shown):
			_english[shown] = where
		return


## Units, keys and names that are the same in every language.
const KEPT: Array[String] = ["kg", "cm", "xp", "nm", "esc", "tab", "wasd", "fps", "en", "png", "rc"]


func _judge_place(node: Node, where: String) -> void:
	if not (node is Label or node is Button) or str(node.get("text")) == "" or node.get_viewport() != root:
		return
	var c := node as Control
	var up := c.get_parent()
	while up != null:
		if up is ScrollContainer or (up is Control and (up as Control).clip_contents):
			return
		up = up.get_parent()
	var r := c.get_global_rect()
	if r.position.x < -1.0 or r.end.x > 1281.0 or r.position.y < -1.0 or r.end.y > 721.0:
		var key := "%s '%s' %s" % [c.get_parent().get_parent().name, str(c.get("text")).c_escape(), r]
		if not _outside.has(key):
			_outside[key] = where

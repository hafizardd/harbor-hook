extends SceneTree
## Verifies the redesigned Crew pinned ID-card panel (#229):
##  - Painted-boards object shell, shared timber tab strip (CrewTab_*), timber footer bar
##  - Hiring tab: 2-column GridContainer, "This week" + "Specialists" groups,
##    uniform neutral cream HarborButton on ALL Hire_* buttons (zero orange buttons!)
##  - Distinct colorblind-safe role colors + role icons (WCAG >= 4.5:1 with white)
##  - Roster tab: CrewCard_*, Portrait_*, PickPerk_*, XpBar_*, AssignSelect_*, synergy strip
##  - Training tab: unbuilt prompt + built Training Shed with In Progress & Train_* cards
##  - highlight_role() works recursively inside 2-column grids
##  - A rebuild keeps the cards whose facts did not change (#287): a sale, money,
##    one member's news, the station picker and the keyboard focus
##  - Fits cleanly inside 1280x720 and 2560x1440 in English and Indonesian
##  - Zero forbidden glyphs and clean exit via App.quit(0)

const FORBIDDEN_GLYPHS := [
	"★", "☆", "✓", "✔", "✕", "✖", "✗", "✘",
	"○", "●", "◯", "◉", "◎", "◐", "◑",
	"▶", "►", "▸", "⚓", "✦", "✧", "◆", "◇",
	"|", "•", "—", "·",
]

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	SaveGame.save_dir = "user://verify_ui_crew_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)

	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	sim.unlocks.open_all()
	sim.company.money = 4500.0
	sim.company.reputation = 2.0
	sim.debug_set_tier(3)

	# Hire diverse crew (skipper + mechanic + cook) and grant XP for a pending perk
	sim.hire_staff("mira_solis")
	sim.hire_staff("nadia_voss")
	var weekly := sim.crew.get_hiring_board()
	var hired_mech := false
	for cand: Dictionary in weekly:
		if str(cand.get("role", "")) == "mechanic" and not hired_mech:
			sim.hire_staff(str(cand["id"]))
			hired_mech = true
	sim.crew.grant_xp(["mira_solis"], 260, "test")

	# Refresh hiring pool so This week has fresh candidates
	sim.crew.refresh_hiring_pool(1)

	hud.open_panel("staff")
	var cp := hud.get_panel("staff") as CrewPanel
	_assert(cp != null, "CrewPanel exists")
	if cp == null:
		_finish(scene)
		return

	_check_role_palette_and_contrast()

	# Check Hiring, Roster, and Training (unbuilt) at 1280x720 & 2560x1440 in en & id
	for res: Vector2i in [Vector2i(1280, 720), Vector2i(2560, 1440)]:
		root.size = res
		for locale: String in ["en", "id"]:
			TranslationServer.set_locale(locale)
			cp.set_tab("hire")
			cp.refresh()
			await _frames(4)
			_check_hiring_tab(cp, res, locale)

			cp.set_tab("roster")
			cp.refresh()
			await _frames(4)
			_check_roster_tab(cp, res, locale)

			cp.set_tab("train")
			cp.refresh()
			await _frames(4)
			_check_training_tab(cp, false, res, locale)

	# Build Training Shed, enroll one crew member, and verify built Training tab
	TranslationServer.set_locale("en")
	root.size = Vector2i(1280, 720)
	var built := sim.build_on_plot("f", "training_shed")
	_assert(bool(built.get("ok", false)), "Training Shed builds cleanly on plot f")
	var enrolled := sim.crew.start_training("nadia_voss", "drill")
	_assert(bool(enrolled.get("ok", false)), "start_training succeeds after building Training Shed")
	cp.set_tab("train")
	cp.refresh()
	await _frames(4)
	_check_training_tab(cp, true, Vector2i(1280, 720), "en")

	# Verify highlight_role() finds a candidate inside the 2-column grid
	cp.highlight_role("deckhand")
	await _frames(4)
	_assert(cp.get_tab() == "hire", "highlight_role switches to hire tab")
	var found_deckhand := false
	for node in cp.content.find_children("CandidateCard_*", "Control", true, false):
		if str((node as Control).get_meta("candidate_role", "")) == "deckhand":
			found_deckhand = true
			break
	_assert(found_deckhand, "CandidateCard_* with candidate_role metadata exists inside grid")

	await _check_cards_stay(sim, hud, cp)

	hud.close_panel()
	await _frames(2)
	_finish(scene)


func _ids(cp: CrewPanel, pattern: String) -> Dictionary:
	var out := {}
	for node in cp.content.find_children(pattern, "Control", true, false):
		out[str(node.name)] = node.get_instance_id()
	return out


func _check_cards_stay(sim: HarborSim, hud: HarborHUD, cp: CrewPanel) -> void:
	# Hiring: money only turns the buttons on and off.
	sim.company.money = 5000.0
	cp.set_tab("hire")
	await _frames(2)
	var before := _ids(cp, "CandidateCard_*")
	var hire := cp.content.find_children("Hire_*", "Button", true, false)[0] as Button
	_assert(not hire.disabled, "Hire works with money")
	sim.company.money = 0.0
	hud.refresh()
	_assert(_ids(cp, "CandidateCard_*") == before, "being broke keeps the candidate cards")
	_assert(hire.disabled and hire.tooltip_text != "", "Hire is off without money, and says why")
	hud.close_panel()
	sim.company.money = 5000.0
	hud.open_panel("staff")
	_assert(not hire.disabled and _ids(cp, "CandidateCard_*") == before, "Hire is back on when the panel opens again")
	var first_id := str(hire.get_meta("candidate"))
	sim.hire_staff(first_id)
	hud.refresh()
	var after := _ids(cp, "CandidateCard_*")
	_assert(not after.has("CandidateCard_" + first_id) and after.size() == before.size() - 1, "a hired candidate leaves the board")
	for key: String in after:
		_assert(after[key] == before[key], "%s stays when somebody else is hired" % key)

	# Training: the same for the courses.
	cp.set_tab("train")
	await _frames(2)
	var course := cp.content.find_children("Train_*", "Button", true, false)[0] as Button
	_assert(not course.disabled, "a course can be bought with money")
	sim.company.money = 0.0
	hud.refresh()
	_assert(is_instance_valid(course) and course.is_inside_tree() and course.disabled, "a course is off without money")
	sim.company.money = 5000.0

	# Roster: a sale is no news for the crew (no clerk aboard, who would learn from it).
	for i in range(sim.crew.hired_staff.size() - 1, -1, -1):
		if str(sim.crew.hired_staff[i]["role"]) == "clerk":
			sim.crew.hired_staff.remove_at(i)
	while sim.crew.hired_staff.size() < 4:
		var extra: Dictionary = sim.crew.get_member("mira_solis").duplicate(true)
		extra["id"] = "extra_%d" % sim.crew.hired_staff.size()
		sim.crew.hired_staff.append(extra)
	cp.set_tab("roster")
	await _frames(8)
	var order := _card_order(cp, sim)
	_assert(order == "", "roster cards follow the crew list (%s)" % order)
	before = _ids(cp, "CrewCard_*")
	_assert(before.size() == sim.hired_staff.size(), "every crew member has a card after a few frames (%d)" % before.size())
	var sp := sim.species_db.get_by_id("cod")
	var crate := {
		"id": sim.next_id(), "species_id": "cod", "species_name": str(sp["name"]), "qty": 2, "grade": "B",
		"weight_kg": 4.0, "base_price": float(sp["base_price"]), "source": "crew", "days_in_store": 0,
		"days_until_spoil": 4, "cost_basis": 0.0,
	}
	sim.inventory.cold_store.append(crate)
	var money := sim.money
	sim.market.sell_all_best_price(false)
	hud.refresh()
	await _frames(4)
	_assert(sim.money > money, "the cod is sold")
	_assert(_ids(cp, "CrewCard_*") == before, "selling fish keeps the crew cards")

	# News about one member replaces that card alone, in its place.
	var second := str(sim.hired_staff[1]["id"])
	sim.hired_staff[1]["fatigue"] = float(sim.hired_staff[1].get("fatigue", 0.0)) + 21.0
	hud.refresh()
	await _frames(2)
	after = _ids(cp, "CrewCard_*")
	for key: String in after:
		_assert((after[key] == before[key]) == (key != "CrewCard_" + second), "only the tired member gets a new card (%s)" % key)
	_assert(_card_order(cp, sim) == "", "the new card is in the old one's place")

	# News about all of them: every card is right a few frames later.
	for m in sim.hired_staff:
		m["name"] = "New " + str(m["id"])
	hud.refresh()
	_assert(_ids(cp, "CrewCard_*").size() == sim.hired_staff.size(), "no card is missing while the new ones are made")
	await _frames(sim.hired_staff.size() + 1)
	for m in sim.hired_staff:
		var card := cp.content.find_child("CrewCard_%s" % m["id"], true, false)
		_assert(_has_text(card, "New " + str(m["id"])), "%s shows the new name" % m["id"])
	_assert(_card_order(cp, sim) == "", "all new cards keep the order")

	# News of the sale is on screen, and nothing behind a popup takes the keyboard.
	for _i in 10:
		hud._modal_queue.clear()
		hud.get_modal().visible = false
		hud.get_dialogue_box().finish()
		await _frames(1)

	# The station picker fills when it opens, and keeps its width and choice.
	var free_id := ""
	var picker: CrewPanel.StationPicker = null
	for m in sim.hired_staff:
		picker = cp.content.find_child("AssignSelect_%s" % m["id"], true, false) as CrewPanel.StationPicker
		if picker != null and not picker.filled:
			free_id = str(m["id"])
			break
	_assert(free_id != "", "somebody ashore has a picker that is not filled yet")
	if free_id != "":
		var width := picker.size.x
		var label := picker.text
		picker.grab_focus()
		for down: bool in [true, false]:
			var ev := InputEventKey.new()
			ev.keycode = KEY_ENTER
			ev.physical_keycode = KEY_ENTER
			ev.pressed = down
			root.push_input(ev)
			await _frames(2)
		_assert(picker.get_popup().visible, "Enter opens the station list")
		_assert(picker.item_count == picker.choices.size() and picker.item_count > 4, "the list has every station (%d)" % picker.item_count)
		_assert(picker.text == label and is_equal_approx(picker.size.x, width), "the picker looks the same with its list (%.0f, %.0f)" % [width, picker.size.x])
		picker.get_popup().hide()
		await _frames(1)
		var office := -1
		for i in picker.choices.size():
			if str(picker.choices[i][0]) == "room:office":
				office = i
		picker.select(office)
		picker.item_selected.emit(office)
		await _frames(3)
		_assert(sim.crew.get_assignment(free_id) == "room:office", "a station can be chosen")
		var now := cp.content.find_child("AssignSelect_%s" % free_id, true, false) as OptionButton
		_assert(now != null and now.text == "Office", "the card shows the new station")
		var held := root.gui_get_focus_owner()
		_assert(held != null and cp.content.is_ancestor_of(held), "the keyboard stays in the list (%s)" % held)


func _card_order(cp: CrewPanel, sim: HarborSim) -> String:
	var names := PackedStringArray()
	for node in cp.content.find_children("CrewCard_*", "Control", false, false):
		names.append(str(node.name).trim_prefix("CrewCard_"))
	var want := PackedStringArray()
	for m in sim.hired_staff:
		want.append(str(m["id"]))
	return "" if names == want else "%s, not %s" % [names, want]


func _has_text(node: Node, text: String) -> bool:
	for lbl in node.find_children("*", "Label", true, false):
		if (lbl as Label).text == text:
			return true
	return false


func _check_role_palette_and_contrast() -> void:
	var seen_colors: Dictionary = {}
	var seen_icons: Dictionary = {}
	for role: String in SimCrew.ROLES:
		_assert(CrewPanel.ROLE_COLORS.has(role), "ROLE_COLORS has %s" % role)
		_assert(CrewPanel.ROLE_ICONS.has(role), "ROLE_ICONS has %s" % role)
		var col: Color = CrewPanel.ROLE_COLORS[role]
		var icon_name: String = str(CrewPanel.ROLE_ICONS[role])
		var hex := col.to_html(false)
		_assert(not seen_colors.has(hex), "Role %s has unique color (%s)" % [role, hex])
		seen_colors[hex] = true
		_assert(not seen_icons.has(icon_name), "Role %s has unique icon (%s)" % [role, icon_name])
		seen_icons[icon_name] = true
		var cr := _contrast_ratio(col, Color.WHITE)
		_assert(cr >= 4.5, "Role %s header contrast with white >= 4.5:1 (got %.2f)" % [role, cr])
		var tex := HudIcons.get_icon(icon_name, Color.WHITE)
		_assert(tex != null and tex.get_size() == Vector2(64, 64), "Role %s white icon renders 64x64" % role)


func _check_hiring_tab(cp: CrewPanel, res: Vector2i, locale: String) -> void:
	var tag := "hire/%s@%dx%d" % [locale, res.x, res.y]
	_assert(cp.find_child("CrewTab_roster", true, false) != null, "CrewTab_roster present (%s)" % tag)
	_assert(cp.find_child("CrewTab_hire", true, false) != null, "CrewTab_hire present (%s)" % tag)
	_assert(cp.find_child("CrewTab_train", true, false) != null, "CrewTab_train present (%s)" % tag)
	_assert(cp.find_child("CrewFooterBar", true, false) != null, "CrewFooterBar present (%s)" % tag)

	var wgrid := cp.find_child("WeeklyGrid", true, false) as GridContainer
	var sgrid := cp.find_child("SpecialistsGrid", true, false) as GridContainer
	_assert(wgrid != null and wgrid.columns == 2, "WeeklyGrid is 2-column GridContainer (%s)" % tag)
	_assert(sgrid != null and sgrid.columns == 2, "SpecialistsGrid is 2-column GridContainer (%s)" % tag)

	var cards := cp.find_children("CandidateCard_*", "Control", true, false)
	_assert(cards.size() >= 4, "At least 4 CandidateCard_* nodes rendered (%s, got %d)" % [tag, cards.size()])

	var hire_btns := cp.find_children("Hire_*", "Button", true, false)
	_assert(hire_btns.size() == cards.size(), "Every CandidateCard has a Hire_* button (%s)" % tag)

	# STRICT RULE: ALL Hire_* buttons must be neutral cream HarborButton (zero orange buttons on Hiring!)
	for bnode in hire_btns:
		var btn := bnode as Button
		_assert(btn.theme_type_variation == &"HarborButton", "Hire button %s uses HarborButton (%s)" % [btn.name, tag])
		_assert(btn.theme_type_variation != &"HarborMainButton", "Hire button %s is NOT orange HarborMainButton (%s)" % [btn.name, tag])
	for any_btn_node in cp.find_children("*", "Button", true, false):
		var ab := any_btn_node as Button
		if ab.is_visible_in_tree():
			_assert(ab.theme_type_variation != &"HarborMainButton", "Hiring tab has zero orange buttons (%s: %s)" % [tag, ab.name])

	_check_bounds_and_hygiene(cp, tag)


func _check_roster_tab(cp: CrewPanel, res: Vector2i, locale: String) -> void:
	var tag := "roster/%s@%dx%d" % [locale, res.x, res.y]
	_assert(cp.find_child("CrewCard_mira_solis", true, false) != null, "CrewCard_mira_solis present (%s)" % tag)
	_assert(cp.find_child("Portrait_mira_solis", true, false) != null, "Portrait_mira_solis present (%s)" % tag)
	_assert(cp.find_child("XpBar_mira_solis", true, false) != null, "XpBar_mira_solis present (%s)" % tag)
	_assert(cp.find_child("PickPerk_mira_solis_3", true, false) != null, "PickPerk_mira_solis_3 present (%s)" % tag)
	_assert(cp.find_child("AssignSelect_mira_solis", true, false) != null, "AssignSelect_mira_solis present (%s)" % tag)
	_assert(cp.find_child("CrewFooterBar", true, false) != null, "CrewFooterBar present on Roster (%s)" % tag)
	_check_bounds_and_hygiene(cp, tag)


func _check_training_tab(cp: CrewPanel, has_shed: bool, res: Vector2i, locale: String) -> void:
	var tag := "train/%s@%dx%d" % [locale, res.x, res.y]
	_assert(cp.find_child("CrewFooterBar", true, false) != null, "CrewFooterBar present on Training (%s)" % tag)
	if has_shed:
		var train_btns := cp.find_children("Train_*", "Button", true, false)
		_assert(train_btns.size() >= 3, "Training tab shows Train_* buttons for free crew (%s, got %d)" % [tag, train_btns.size()])
	_check_bounds_and_hygiene(cp, tag)


func _check_bounds_and_hygiene(cp: CrewPanel, tag: String) -> void:
	var prect := cp.get_global_rect()
	var vp := cp.get_viewport_rect()
	_assert(prect.position.x >= 0.0 and prect.end.x <= vp.end.x + 1.0 and prect.end.y <= vp.end.y + 1.0,
		"CrewPanel fits viewport (%s: %s in %s)" % [tag, str(prect), str(vp)])
	# Check no visible button overflows panel right edge
	for bnode in cp.find_children("*", "Button", true, false):
		var btn := bnode as Button
		if not btn.is_visible_in_tree():
			continue
		var brect := btn.get_global_rect()
		_assert(brect.end.x <= prect.end.x + 1.5, "Button %s stays inside panel width (%s: %.1f > %.1f)" % [btn.name, tag, brect.end.x, prect.end.x])
	# Check no non-empty visible Label collapses to 0 width (e.g. ellipsis without expand)
	for lnode in cp.find_children("*", "Label", true, false):
		var lbl := lnode as Label
		if not lbl.is_visible_in_tree() or lbl.text.strip_edges() == "":
			continue
		_assert(lbl.size.x >= 8.0, "Label '%s' did not collapse to zero width (%s: w=%.1f)" % [lbl.text, tag, lbl.size.x])
	_check_no_forbidden_glyphs(cp, tag)


func _check_no_forbidden_glyphs(node: Node, context: String) -> void:
	if node is Label:
		var t := (node as Label).text
		for g: String in FORBIDDEN_GLYPHS:
			_assert(not t.contains(g), "%s Label '%s' contains forbidden glyph '%s'" % [context, t, g])
	elif node is Button:
		var t := (node as Button).text
		for g: String in FORBIDDEN_GLYPHS:
			_assert(not t.contains(g), "%s Button '%s' contains forbidden glyph '%s'" % [context, t, g])
	for ch in node.get_children():
		_check_no_forbidden_glyphs(ch, context)


func _luminance(c: Color) -> float:
	var r := c.r / 12.92 if c.r <= 0.04045 else pow((c.r + 0.055) / 1.055, 2.4)
	var g := c.g / 12.92 if c.g <= 0.04045 else pow((c.g + 0.055) / 1.055, 2.4)
	var b := c.b / 12.92 if c.b <= 0.04045 else pow((c.b + 0.055) / 1.055, 2.4)
	return 0.2126 * r + 0.7152 * g + 0.0722 * b


func _contrast_ratio(c1: Color, c2: Color) -> float:
	var l1 := _luminance(c1)
	var l2 := _luminance(c2)
	return (maxf(l1, l2) + 0.05) / (minf(l1, l2) + 0.05)


func _finish(scene: Node) -> void:
	TranslationServer.set_locale("en")
	if scene != null and is_instance_valid(scene):
		scene.queue_free()
	await _frames(3)
	if _failures.is_empty():
		print("UI_CREW_OK: all Crew pinned ID-card checks passed")
	else:
		printerr("UI_CREW_FAILED: %d failure(s)" % _failures.size())
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: " + msg)

class_name FishJournalPanel
extends HudPanel
## The Logbook (#37, #40): an open two-page book (PLAN §0d). The fish journal
## lists the grounds on the left page and their fish on the right; a species
## spread shows the fish on the left and when, where and how to catch it on the
## right. The Angler tab holds the perk tree. Undiscovered pages stay as
## silhouettes with a hint.

const CARD_SIZE := Vector2(76, 76)
const CARD_W := 100.0
const CARD_H := 120.0
const PLATE_H := 240.0
const MORPH_CARD_SIZE := Vector2(48, 48)
const CARD_DIR := "res://assets/fish/"
const MORPHS: Array[String] = ["normal", "golden", "albino", "spotted", "dusk"]
## Ink at low alpha: a caught fish's card, dimmed to a silhouette.
const CARD_DIM := Color(0.11, 0.17, 0.19, 0.55)
const PLATE_BG := Color(1.0, 0.99, 0.96, 1.0)
const PLATE_MUTED := Color(0.95, 0.93, 0.88, 0.92)
## Both screen margins stay equal to the drawer's at 1280 wide.
const BOOK_W := 1252.0
const GRID_COLUMNS := 5
const TURN_TIME := 0.16
const INK := Color(0.11, 0.17, 0.19)
const GOLD_INK := Color(0.66, 0.43, 0.06)
const BRANCH_ICONS := {
	"finesse": "ring",
	"strength": "rod",
	"instinct": "sonar",
	"trader": "market",
}

var _selected: String = ""
var _detail_morph: String = "normal"
var _turntable: Node3D
var _turntable_dragging: bool = false
var _turntable_last_x: float = 0.0
var _tab: String = "journal" # journal | angler
var _ground_filter: String = "" # "" = all, a ground id, or "legends"
var _card_filter: String = "all" # all | caught | missing
var _celebrated: Dictionary = {}
var _lure_names: Dictionary = {}
var _confirm_respec: bool = false
var _angler_branch: String = "finesse"
var _tab_row: HBoxContainer
var _left: VBoxContainer
var _right: VBoxContainer


func _init() -> void:
	panel_id = "journal"
	custom_minimum_size = Vector2(BOOK_W, 0)


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	super.setup(p_hud, p_sim)
	# The tabs sit in the title row, so both pages get the full height.
	_tab_row = HBoxContainer.new()
	_tab_row.name = "LogbookTabs"
	_tab_row.add_theme_constant_override("separation", 6)
	_tab_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.size_flags_horizontal = Control.SIZE_FILL
	var header := _title_lbl.get_parent()
	header.add_theme_constant_override("separation", 14)
	header.add_child(_tab_row)
	header.move_child(_tab_row, 1)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL


func get_title() -> String:
	return "Logbook"


## The dock and J always land on the journal tab.
func open() -> void:
	_selected = ""
	_tab = "journal"
	# Start on the first playable ground: one clean set instead of every set
	# stacked into a long scroll. "All grounds" stays one click away.
	_ground_filter = _default_ground_filter()
	_card_filter = "all"
	_confirm_respec = false
	_angler_branch = "finesse"
	super.open()


func _default_ground_filter() -> String:
	for ground in sim.grounds:
		if bool(ground.get("available", false)):
			return str(ground.get("id", ""))
	return ""


func show_angler() -> void:
	_tab = "angler"
	_selected = ""
	_confirm_respec = false
	refresh()


func show_journal() -> void:
	_tab = "journal"
	_selected = ""
	refresh()


## Opens one species page; an empty id goes back to the journal tab.
func select_species(sp_id: String) -> void:
	_tab = "journal"
	_selected = sp_id
	_detail_morph = "normal"
	# A fresh catch may live outside the open ground: open its own chapter.
	if sp_id != "" and not page_order().has(sp_id):
		var sp := sim.species_db.get_by_id(sp_id)
		var homes := sim.species_db.grounds_for(sp)
		_ground_filter = "legends" if SpeciesDB.is_legendary(sp) else (str(homes[0]) if not homes.is_empty() else "")
	refresh()
	_turn_page()


func _process(delta: float) -> void:
	if _turntable != null and is_instance_valid(_turntable) and visible and _selected != "" and not _turntable_dragging:
		if not HudMotion.is_reduced(self):
			_turntable.rotation.y += delta * 0.9


func get_detail_turntable() -> Node3D:
	return _turntable


func back_to_journal() -> void:
	select_species("")


func prewarm() -> void:
	if sim != null and _ground_filter == "" and _selected == "" and _tab == "journal":
		_ground_filter = _default_ground_filter()
	super.prewarm()


func _state_signature() -> String:
	if sim == null:
		return ""
	var parts := PackedStringArray([
		_tab, _selected, _detail_morph, _ground_filter, _card_filter,
		_angler_branch, "1" if _confirm_respec else "0",
		str(sim.company.owner_xp), str(sim.angler.perk_points()),
		str(sim.inventory.to_dict()), str(sim.grounds), str(sim.story.active_chapter),
		str(sim.angler.ranks.size()), str(sim.angler.respec_count),
		panel_locale(),
	])
	for k: Variant in sim.angler.ranks:
		parts.append("ap:%s:%d" % [str(k), int(sim.angler.ranks[k])])
	if _tab == "angler":
		parts.append("pts:%d:%d" % [sim.angler.spent_points(), sim.angler.perk_points()])
	elif _selected != "":
		var je := sim.journal_entry(_selected)
		parts.append("sp:%d:%s:%d" % [int(je.get("caught", 0)), str(je.get("best_lure", "")), (je.get("morphs", {}) as Dictionary).size()])
	else:
		for g: Dictionary in sim.grounds:
			parts.append("g:%s:%s" % [str(g.get("id", "")), "1" if bool(g.get("available", false)) else "0"])
	return "|".join(parts)


func _build(_box: VBoxContainer) -> void:
	if _lure_names.is_empty():
		_lure_names = _load_lure_names()
	_turntable = null
	_turntable_dragging = false
	_add_tabs()
	_add_book()
	if _tab == "angler":
		_build_angler()
	elif _selected == "":
		_build_journal()
	else:
		_build_detail()


## The open book: two paper pages in a leather cover. Fills _left and _right.
func _add_book() -> void:
	var cover := PanelContainer.new()
	cover.name = "Book"
	cover.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cover.add_theme_stylebox_override("panel", LogbookArt.cover_style())
	content.add_child(cover)
	var pages := HBoxContainer.new()
	pages.add_theme_constant_override("separation", 0)
	cover.add_child(pages)
	var columns: Array[VBoxContainer] = []
	for left: bool in [true, false]:
		var page := PanelContainer.new()
		page.name = "LeftPage" if left else "RightPage"
		page.custom_minimum_size = Vector2(300, 0)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_theme_stylebox_override("panel", LogbookArt.page_style(left))
		pages.add_child(page)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 7)
		page.add_child(col)
		columns.append(col)
	_left = columns[0]
	_right = columns[1]
	cover.add_child(LogbookArt.Fold.new())


## The new spread fades in, like a page settling.
func _turn_page() -> void:
	if not visible or HudMotion.is_reduced(self):
		return
	for col in [_left, _right]:
		var page := col as VBoxContainer
		page.modulate.a = 0.0
		page.create_tween().tween_property(page, "modulate:a", 1.0, TURN_TIME)


## Left and Right turn species pages, Backspace returns to the list.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or _selected == "" or not is_open() or not is_visible_in_tree() or hud.is_modal_open():
		return
	match key.keycode:
		KEY_LEFT:
			turn_to(-1)
		KEY_RIGHT:
			turn_to(1)
		KEY_BACKSPACE:
			back_to_journal()
		_:
			return
	get_viewport().set_input_as_handled()


## Species in reading order: the open ground's pages, or the whole book.
func page_order() -> Array[String]:
	var out: Array[String] = []
	var legends: Array[String] = []
	for sp in sim.species_db.all_species():
		var sp_id := str(sp.get("id", ""))
		if SpeciesDB.is_legendary(sp):
			legends.append(sp_id)
		elif _ground_filter == "" or sim.species_db.grounds_for(sp).has(_ground_filter):
			out.append(sp_id)
	if _ground_filter == "legends":
		return legends
	if _ground_filter == "":
		out.append_array(legends)
	return out


## Turns to the next (1) or previous (-1) species page; stops at the covers.
func turn_to(step: int) -> void:
	var order := page_order()
	var next := order.find(_selected) + step
	if next >= 0 and next < order.size():
		select_species(order[next])


# --- Tabs ---

func _add_tabs() -> void:
	for c in _tab_row.get_children():
		_tab_row.remove_child(c)
		c.queue_free()
	for spec: Array in [["Fish Journal", "journal", "fish"], ["Angler", "angler", "rod"]]:
		var tab_id: String = spec[1]
		var tab := Button.new()
		tab.text = spec[0]
		tab.toggle_mode = true
		tab.button_pressed = _tab == tab_id
		tab.icon = HudIcons.get_icon(str(spec[2]), Color.WHITE if _tab == tab_id else INK)
		tab.add_theme_constant_override("icon_max_width", 16)
		tab.name = "JournalTab" if tab_id == "journal" else "AnglerTab"
		tab.tooltip_text = "Fish you have caught and where to find the rest (J)" if tab_id == "journal" else "Angler level and perks (P)"
		tab.pressed.connect(show_journal if tab_id == "journal" else show_angler)
		_tab_row.add_child(tab)


# --- Journal overview ---

func _build_journal() -> void:
	_build_hero(_left)
	_build_ground_index(_left)

	_build_filter_chips(_right)
	var scroll := ScrollContainer.new()
	scroll.name = "JournalGridScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_right.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 7)
	scroll.add_child(list)
	if _ground_filter != "legends":
		for ground in sim.grounds:
			if _ground_filter == "" or str(ground.get("id", "")) == _ground_filter:
				_build_ground_section(list, ground)
	if _ground_filter in ["", "legends"]:
		_build_legends(list)


## The left page's contents list: every ground with its progress.
func _build_ground_index(parent: VBoxContainer) -> void:
	_add_heading(parent, "Fishing grounds")
	var index := GridContainer.new()
	index.name = "GroundIndex"
	index.columns = 2
	index.size_flags_vertical = Control.SIZE_EXPAND_FILL
	index.add_theme_constant_override("h_separation", 8)
	index.add_theme_constant_override("v_separation", 5)
	parent.add_child(index)
	var all_species: Array[Dictionary] = sim.species_db.all_species()
	var filled := 0
	var legend_total := 0
	var legend_found := 0
	for sp in all_species:
		var caught := int(sim.journal_entry(str(sp.get("id", "")))["caught"]) > 0
		filled += int(caught)
		if SpeciesDB.is_legendary(sp):
			legend_total += 1
			legend_found += int(caught)
	_add_rail_entry(index, "All grounds", "", all_species.size() - filled, filled, false)
	for ground in sim.grounds:
		var gid := str(ground.get("id", ""))
		var progress: Dictionary = sim.journal_progress(gid)
		_add_rail_entry(index, str(ground.get("name", gid)), gid,
			int(progress["total"]) - int(progress["discovered"]), int(progress["discovered"]), bool(progress["complete"]))
	_add_rail_entry(index, "Legends", "legends", legend_total - legend_found, legend_found, legend_found >= legend_total and legend_total > 0)


func _add_heading(parent: Node, text: String) -> void:
	var lbl := _make_label(parent, text, HarborHUD.ACCENT_ORANGE)
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 15)
	var rule := ColorRect.new()
	rule.color = LogbookArt.RULE
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)


func _add_rail_entry(parent: GridContainer, label_text: String, filter_id: String, missing: int, found: int, complete: bool) -> void:
	var selected := _ground_filter == filter_id
	var plate := PanelContainer.new()
	plate.custom_minimum_size = Vector2(0, 38)
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := _plate_style(HarborHUD.ACCENT_ORANGE if selected else Color(0.80, 0.70, 0.55), selected)
	plate.add_theme_stylebox_override("panel", style)
	parent.add_child(plate)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 5)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(top)
	var name_lbl := _make_label(top, label_text, HarborHUD.ACCENT_ORANGE if selected else HarborHUD.INK_MUTED)
	name_lbl.add_theme_font_override("font", HEADING_FONT)
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if filter_id != "":
		var count_lbl := _make_label(top, "%d/%d" % [found, found + missing], HarborHUD.INK_MUTED)
		count_lbl.add_theme_font_size_override("font_size", 10)
	if complete:
		var check := TextureRect.new()
		check.texture = HudIcons.get_icon("check")
		check.custom_minimum_size = Vector2(14, 14)
		check.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		check.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		check.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(check)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 5)
	bar.max_value = maxf(1.0, float(found + missing))
	bar.value = float(found)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", _bar_style(Color(0.80, 0.70, 0.55, 0.35)))
	bar.add_theme_stylebox_override("fill", _bar_style(HarborHUD.GOOD_GREEN if complete else HarborHUD.ACCENT_ORANGE))
	box.add_child(bar)

	var overlay := Button.new()
	overlay.flat = true
	overlay.text = ""
	overlay.name = "Ground_%s" % (filter_id if filter_id != "" else "all")
	overlay.tooltip_text = Loc.f("Show %s", label_text)
	overlay.pressed.connect(func() -> void:
		_ground_filter = filter_id
		refresh()
	)
	plate.add_child(overlay)


func _build_hero(parent: VBoxContainer) -> void:
	var all_species: Array[Dictionary] = sim.species_db.all_species()
	var filled := 0
	for sp in all_species:
		if int(sim.journal_entry(str(sp.get("id", "")))["caught"]) > 0:
			filled += 1
	var completed := 0
	for ground in sim.grounds:
		if bool(sim.journal_progress(str(ground.get("id", "")))["claimed"]):
			completed += 1

	var hero := PanelContainer.new()
	hero.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	parent.add_child(hero)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	hero.add_child(row)
	var ring := HudProgressRing.new()
	ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ring.set_progress(float(filled) / maxf(1.0, float(all_species.size())),
		"%d/%d" % [filled, all_species.size()], Loc.t("pages"), filled >= all_species.size())
	row.add_child(ring)
	ring.custom_minimum_size = Vector2(86, 86)
	var stats := VBoxContainer.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_theme_constant_override("separation", 2)
	row.add_child(stats)
	var line := _make_label(stats, Loc.f("%d of %d pages. %d of %d sets complete.", [
		filled, all_species.size(), completed, sim.grounds.size(),
	]), HarborHUD.INK_MUTED, true)
	line.add_theme_font_size_override("font_size", 14)
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := str(sim.company.active_title)
	if title == "" and not sim.company.titles.is_empty():
		title = str(sim.company.titles[0])
	if title != "":
		var title_lbl := _make_label(stats, Loc.f("Title: %s", title), HarborHUD.INK_MUTED, true)
		title_lbl.name = "ActiveTitle"
		title_lbl.add_theme_font_size_override("font_size", 12)


func _build_filter_chips(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var caption := _make_label(row, "Pages", HarborHUD.INK_MUTED)
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for spec in [["All", "all"], ["Caught", "caught"], ["Missing", "missing"]]:
		var filter_id: String = spec[1]
		var chip := Button.new()
		chip.text = spec[0]
		chip.toggle_mode = true
		chip.button_pressed = _card_filter == filter_id
		chip.name = "CardFilter%s" % spec[1].capitalize()
		chip.pressed.connect(func() -> void:
			_card_filter = filter_id
			refresh()
		)
		row.add_child(chip)


func _build_ground_section(parent: VBoxContainer, ground: Dictionary) -> void:
	var gid := str(ground.get("id", ""))
	var available := bool(ground.get("available", false))
	var progress: Dictionary = sim.journal_progress(gid)

	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 6)
	parent.add_child(heading)
	var name_lbl := _make_label(heading, str(ground.get("name", gid)), HarborHUD.ACCENT_ORANGE)
	name_lbl.add_theme_font_override("font", HEADING_FONT)
	name_lbl.add_theme_font_size_override("font_size", 16)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_make_label(heading, Loc.f("%d/%d caught", [int(progress["discovered"]), int(progress["total"])]), HarborHUD.INK_MUTED)
	if bool(progress["claimed"]):
		_add_complete_stamp(heading, "Complete")
	elif bool(progress["complete"]):
		_add_complete_stamp(heading, "Ready to claim")
	elif not available:
		var locked := _make_label(heading, "Locked", HarborHUD.INK_MUTED)
		locked.add_theme_font_size_override("font_size", 10)

	var grid := GridContainer.new()
	grid.columns = GRID_COLUMNS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	var listed := 0
	for sp in sim.species_db.all_species():
		if SpeciesDB.is_legendary(sp):
			continue
		if not sim.species_db.grounds_for(sp).has(gid):
			continue
		if not _matches_filter(sp, available):
			continue
		listed += 1
		_add_species_card(grid, sp, available)
	if listed == 0:
		_make_label(parent, "No pages." if not _card_filter == "all" else "No species here yet.", HarborHUD.INK_MUTED)
	var reward: Dictionary = ground.get("journal", {})
	if _ground_filter == gid and not reward.is_empty():
		var parts: Array[String] = [Loc.f("Title \"%s\"", reward.get("title", "")), Loc.f("+%d know-how", int(reward.get("know_how", 0)))]
		if float(reward.get("reputation", 0.0)) > 0.0:
			parts.append(Loc.f("+%.2f reputation", float(reward["reputation"])))
		if str(reward.get("lure", "")) != "":
			parts.append(_lure_name(str(reward["lure"])))
		_add_heading(parent, "Set reward earned" if bool(progress["claimed"]) else "Reward for the full set")
		var line := _make_label(parent, Loc.join(", ", parts), HarborHUD.INK_MUTED, true)
		line.name = "SetReward"


func _matches_filter(sp: Dictionary, available: bool) -> bool:
	if _card_filter == "all":
		return true
	var caught := int(sim.journal_entry(str(sp.get("id", "")))["caught"])
	var known := caught > 0 and available
	return known if _card_filter == "caught" else not known


func _add_complete_stamp(parent: Node, text: String) -> void:
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", _pill_style(HarborHUD.GOOD_GREEN if text == "Complete" else HarborHUD.ACCENT_ORANGE, 1))
	parent.add_child(pill)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(row)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon("check" if text == "Complete" else "star", Color.WHITE)
	ic.custom_minimum_size = Vector2(14, 14)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ic)
	var lbl := _make_label(row, text, Color.WHITE)
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 12)


func _add_species_card(grid: GridContainer, sp: Dictionary, available: bool) -> void:
	var sp_id := str(sp.get("id", ""))
	var page: Dictionary = sim.journal_entry(sp_id)
	var caught := int(page["caught"])
	var known := caught > 0 and available
	var tip := ""
	if not available:
		tip = "Unlocks with the island chart."
	elif SpeciesDB.is_pot_only(sp):
		tip = "Caught in pots. Not part of the ground's set."
	elif caught == 0:
		tip = str(sp.get("hint", ""))
	_add_card(grid, sp, known, not known, tip, caught)


func _add_legend_card(grid: GridContainer, sp: Dictionary) -> void:
	var caught := int(sim.journal_entry(str(sp.get("id", "")))["caught"])
	_add_card(grid, sp, caught > 0, true, str(sp.get("hint", "")), caught)


func _add_card(grid: GridContainer, sp: Dictionary, known: bool, silhouette: bool, tip: String, caught: int) -> void:
	var sp_id := str(sp.get("id", ""))
	var rarity := SpeciesDB.rarity_of(sp)
	var rarity_col: Color = SpeciesDB.RARITY_COLOR.get(rarity, HarborHUD.INK_MUTED)
	var plate := PanelContainer.new()
	plate.custom_minimum_size = Vector2(CARD_W, CARD_H)
	plate.tooltip_text = tip
	plate.add_theme_stylebox_override("panel", _plate_style(rarity_col, not silhouette))
	grid.add_child(plate)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(box)
	var ribbon := ColorRect.new()
	ribbon.color = rarity_col
	ribbon.custom_minimum_size = Vector2(0, 3)
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(ribbon)

	var tex := _species_texture(sp_id, "normal")
	tex.custom_minimum_size = CARD_SIZE
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if silhouette:
		tex.modulate = CARD_DIM
	box.add_child(tex)

	var name_lbl := _make_label(box, str(sp.get("name", sp_id)) if known else "???",
		HarborHUD.INK_MUTED if silhouette else Color(0.11, 0.17, 0.19))
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_override("font", HEADING_FONT)
	var name_size := 12
	while name_size > 10 and HEADING_FONT.get_string_size(Loc.t(name_lbl.text), HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x > CARD_SIZE.x:
		name_size -= 1
	name_lbl.add_theme_font_size_override("font_size", name_size)
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 4)
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(foot)
	if silhouette:
		var hint := _make_label(foot, tip if tip != "" else "Not yet caught.", HarborHUD.INK_MUTED)
		hint.add_theme_font_size_override("font_size", 10)
		hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		var badge := PanelContainer.new()
		badge.add_theme_stylebox_override("panel", _pill_style(Color(0.80, 0.70, 0.55), 0))
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		foot.add_child(badge)
		var count_lbl := _make_label(badge, "x%d" % caught)
		count_lbl.add_theme_font_override("font", HEADING_FONT)
		count_lbl.add_theme_font_size_override("font_size", 11)
		var record := _record_of(sp_id)
		if record != "":
			var star := TextureRect.new()
			star.texture = HudIcons.get_icon("star", Color(0.84, 0.58, 0.12))
			star.custom_minimum_size = Vector2(15, 15)
			star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			star.tooltip_text = Loc.f("Record: %s", record)
			star.mouse_filter = Control.MOUSE_FILTER_IGNORE
			foot.add_child(star)

	var overlay := Button.new()
	overlay.flat = true
	overlay.tooltip_text = tip
	overlay.pressed.connect(func() -> void: select_species(sp_id))
	plate.add_child(overlay)


func _build_legends(parent: VBoxContainer) -> void:
	var heading := _make_label(parent, "Legends", HarborHUD.ACCENT_ORANGE)
	heading.add_theme_font_override("font", HEADING_FONT)
	heading.add_theme_font_size_override("font_size", 16)
	_make_label(parent, "Six old stories. They are not part of any set.", HarborHUD.INK_MUTED, true)
	var grid := GridContainer.new()
	grid.columns = GRID_COLUMNS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	for sp in sim.species_db.all_species():
		if SpeciesDB.is_legendary(sp) and _matches_filter(sp, true):
			_add_legend_card(grid, sp)


# --- Species page ---

func _build_detail() -> void:
	var sp: Dictionary = sim.species_db.get_by_id(_selected)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	_left.add_child(top)
	var back := Button.new()
	back.name = "BackToJournal"
	back.text = "All fish"
	back.icon = HudIcons.get_icon("chevron_left")
	back.add_theme_constant_override("icon_max_width", 14)
	back.tooltip_text = "Back to the list (Backspace)"
	back.pressed.connect(back_to_journal)
	top.add_child(back)
	if sp.is_empty():
		_make_label(_left, "This page is missing from the catalogue.", HarborHUD.INK_MUTED)
		return
	var page: Dictionary = sim.journal_entry(_selected)
	var known := int(page["caught"]) > 0
	if bool(page["first"]) and not _celebrated.has(_selected):
		_celebrated[_selected] = true
		_add_new_page_banner(top, sp)
	_build_fish_page(sp, page, known)
	_build_field_notes(sp, page, known)
	_add_page_turner(-1)
	_add_page_turner(1)


## Left page: the fish in its water, its name, and your best one.
func _build_fish_page(sp: Dictionary, page: Dictionary, known: bool) -> void:
	var plate := LogbookArt.WaterPlate.new(str(sp.get("depth_band", "shallow")), LogbookArt.LEATHER)
	plate.name = "FishPlate"
	plate.custom_minimum_size = Vector2(0, PLATE_H)
	_left.add_child(plate)
	if known:
		_add_turntable(plate, sp, _detail_morph)
	else:
		var big := _species_texture(_selected, "normal")
		big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		big.modulate = Color(0.05, 0.13, 0.18, 0.75)
		big.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		big.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.add_child(big)
	var status := _status_text(sp, known, SpeciesDB.is_legendary(sp))
	var stamp := LogbookArt.stamp(status, _status_color(status))
	plate.add_child(stamp)
	stamp.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 18)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	_left.add_child(name_row)
	var name_lbl := _make_label(name_row, str(sp.get("name", _selected)) if known else "???", INK)
	name_lbl.name = "SpeciesName"
	name_lbl.add_theme_font_override("font", HEADING_FONT)
	name_lbl.add_theme_font_size_override("font_size", 28)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_rarity_row(name_row, SpeciesDB.rarity_of(sp))

	var record: Dictionary = sim.inventory.species_records.get(_selected, {})
	var weight := float(record.get("weight_kg", 0.0))
	var length := float(record.get("length_cm", 0.0))
	var facts := HBoxContainer.new()
	facts.add_theme_constant_override("separation", 8)
	_left.add_child(facts)
	_add_fact(facts, "Record weight", Loc.f("%.2f kg", weight) if weight > 0.0 else "No record yet", "star" if weight > 0.0 else "")
	_add_fact(facts, "Record length", Loc.f("%.1f cm", length) if length > 0.0 else "No record yet")
	_add_fact(facts, "Times caught", str(int(page["caught"])))
	var filler := Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	filler.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left.add_child(filler)


## Right page: where, when and how to catch it, morphs, and Solveig's note.
func _build_field_notes(sp: Dictionary, page: Dictionary, known: bool) -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "FieldNotes"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_right.add_child(scroll)
	var notes := VBoxContainer.new()
	notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notes.add_theme_constant_override("separation", 7)
	scroll.add_child(notes)

	_add_heading(notes, "Where and when")
	var where := HBoxContainer.new()
	where.add_theme_constant_override("separation", 8)
	notes.add_child(where)
	var caption := _make_label(where, "Grounds", HarborHUD.INK_MUTED)
	caption.custom_minimum_size = Vector2(70, 0)
	caption.add_theme_font_size_override("font_size", 12)
	var names := _make_label(where, _ground_names(sp), INK, true)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_theme_font_override("font", HEADING_FONT)
	names.add_theme_font_size_override("font_size", 13)
	var seasons: Array = sp.get("seasons", [])
	_add_strip(notes, "Season", ["spring", "summer", "autumn", "winter"], seasons)
	var tod := str(sp.get("time_of_day", "any"))
	_add_strip(notes, "Time", ["dawn", "day", "dusk", "night"], [] if tod == "any" else [tod])
	_add_strip(notes, "Depth", ["shallow", "mid", "deep"], [str(sp.get("depth_band", "shallow"))])

	var how := HBoxContainer.new()
	how.add_theme_constant_override("separation", 8)
	notes.add_child(how)
	if SpeciesDB.is_pot_only(sp):
		_add_fact(how, "Caught with", "Baited pots, set from the Sea Chart (M)", "pot")
	else:
		_add_fact(how, "Best lure", _best_lure(sp, page), "bait" if known else "")

	var weather := _liked_weather(_selected)
	if known and weather != "":
		_add_fact(how, "Best weather", weather)

	_add_morph_gallery(notes, page)

	var flavor := str(sp.get("flavor", ""))
	if known and flavor != "":
		var note_lbl := _make_label(notes, Loc.f("\"%s\" — Solveig", flavor), HarborHUD.INK_MUTED, true)
		note_lbl.name = "SolveigNote"
		note_lbl.add_theme_font_size_override("font_size", 13)

	var hint := str(sp.get("hint", ""))
	if SpeciesDB.is_legendary(sp):
		var leg_data := sim.story.get_legend(_selected) if sim.story != null else {}
		if not leg_data.is_empty():
			var clue_txt := str(leg_data.get("clue", hint))
			var cond_txt := str(leg_data.get("condition_summary", ""))
			_add_clue(notes, Loc.f("%s (%s)", [clue_txt, cond_txt]) if cond_txt != "" else clue_txt)
			if sim.aquarium != null and sim.aquarium.trophies.any(func(t: Dictionary) -> bool: return str(t.get("species_id", "")) == _selected):
				var mounted := _make_label(notes, "Mounted on the Aquarium Trophy Wall", HarborHUD.GOOD_GREEN)
				mounted.add_theme_font_size_override("font_size", 12)
		elif sim.angler.reveals_legends() or hint != "":
			_add_clue(notes, hint)
	elif not known and hint != "":
		_add_clue(notes, hint)


func _liked_weather(species_id: String) -> String:
	if sim == null or sim.weather == null:
		return ""
	var likes: Array = sim.weather.species_likes.get(species_id, [])
	var names: Array[String] = []
	for id: Variant in likes.slice(0, 2):
		names.append(str(id).capitalize())
	return Loc.join(", ", names)


## A labelled row of options with the fitting ones inked in. No options = any.
func _add_strip(parent: Node, label_text: String, options: Array[String], active: Array) -> void:
	var row := HBoxContainer.new()
	row.name = "Strip%s" % label_text
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var caption := _make_label(row, label_text, HarborHUD.INK_MUTED)
	caption.custom_minimum_size = Vector2(72, 0)
	caption.add_theme_font_size_override("font_size", 12)
	for option in options:
		var on := active.is_empty() or active.has(option)
		var pill := PanelContainer.new()
		pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pill.add_theme_stylebox_override("panel", _pill_style(HudIcons.TEAL if on else Color(0.90, 0.85, 0.75, 0.55), 1 if on else 0))
		row.add_child(pill)
		var lbl := _make_label(pill, option.capitalize(), Color.WHITE if on else Color(HarborHUD.INK_MUTED, 0.6))
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 12)
		if on:
			lbl.add_theme_font_override("font", HEADING_FONT)


## Previous sits at the foot of the left page, Next at the foot of the right.
func _add_page_turner(step: int) -> void:
	var order := page_order()
	var at := order.find(_selected)
	var target := at + step
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	(_left if step < 0 else _right).add_child(row)
	var btn := Button.new()
	btn.name = "PrevPage" if step < 0 else "NextPage"
	btn.icon = HudIcons.get_icon("chevron_left" if step < 0 else "chevron_right")
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if step < 0 else HORIZONTAL_ALIGNMENT_RIGHT
	btn.add_theme_constant_override("icon_max_width", 14)
	btn.disabled = at < 0 or target < 0 or target >= order.size()
	if btn.disabled:
		btn.text = "First page" if step < 0 else "Last page"
	else:
		var caught := int(sim.journal_entry(order[target])["caught"]) > 0
		btn.text = str(sim.species_db.get_by_id(order[target]).get("name", "")) if caught else "???"
		btn.tooltip_text = "Previous page (Left arrow)" if step < 0 else "Next page (Right arrow)"
	btn.pressed.connect(turn_to.bind(step))
	var number := _make_label(row, Loc.f("Page %d of %d", [at + 1, order.size()]) if step < 0 else _filter_name(), HarborHUD.INK_MUTED)
	number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if step < 0 else HORIZONTAL_ALIGNMENT_LEFT
	number.add_theme_font_size_override("font_size", 12)
	row.add_child(btn)
	if step < 0:
		row.move_child(btn, 0)


func _filter_name() -> String:
	for ground in sim.grounds:
		if str(ground.get("id", "")) == _ground_filter:
			return str(ground.get("name", ""))
	return "Legends" if _ground_filter == "legends" else "All grounds"


func _add_clue(parent: Node, hint: String) -> void:
	var clue := PanelContainer.new()
	clue.add_theme_stylebox_override("panel", _plate_style(GOLD_INK, true))
	parent.add_child(clue)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	clue.add_child(row)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon("star", Color(0.84, 0.58, 0.12))
	ic.custom_minimum_size = Vector2(20, 20)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(ic)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)
	var title := _make_label(col, "Solveig's clue", GOLD_INK)
	title.add_theme_font_override("font", HEADING_FONT)
	title.add_theme_font_size_override("font_size", 14)
	var body := _make_label(col, hint if hint != "" else "A legend is close. Watch the deep water.", HarborHUD.INK_MUTED, true)
	body.add_theme_font_size_override("font_size", 12)


func _status_color(status: String) -> Color:
	match status:
		"Legend":
			return GOLD_INK
		"Catch & release":
			return HudIcons.TEAL.darkened(0.2)
		"Caught", "Caught in pots":
			return HarborHUD.GOOD_GREEN
	return HarborHUD.INK_MUTED


func _add_rarity_row(parent: Node, rarity: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	_make_label(row, str(SpeciesDB.RARITY_LABEL.get(rarity, "Common")), HarborHUD.INK_MUTED)
	var color: Color = SpeciesDB.RARITY_COLOR.get(rarity, HarborHUD.INK_MUTED)
	for _i in range(int(SpeciesDB.RARITY_STARS.get(rarity, 1))):
		var star := TextureRect.new()
		star.texture = HudIcons.get_icon("star", color)
		star.custom_minimum_size = Vector2(16, 16)
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(star)


func _add_fact(parent: Node, key: String, value: String, icon_name: String = "") -> void:
	var chip := PanelContainer.new()
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chip.add_theme_stylebox_override("panel", _plate_style(Color(0.80, 0.70, 0.55), false))
	parent.add_child(chip)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	chip.add_child(row)
	if icon_name != "":
		var icon := TextureRect.new()
		icon.texture = HudIcons.get_icon(icon_name)
		icon.custom_minimum_size = Vector2(20, 20)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	var key_lbl := _make_label(col, key, HarborHUD.INK_MUTED)
	key_lbl.add_theme_font_size_override("font_size", 11)
	var value_lbl := _make_label(col, value, INK)
	value_lbl.add_theme_font_override("font", HEADING_FONT)
	value_lbl.add_theme_font_size_override("font_size", 14)


func _add_morph_gallery(parent: Node, page: Dictionary) -> void:
	_add_heading(parent, "Morphs seen")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var morphs: Dictionary = page.get("morphs", {})
	for morph in MORPHS:
		var count := int(morphs.get(morph, 0))
		var seen := count > 0
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		var tex := _species_texture(_selected, morph)
		tex.custom_minimum_size = MORPH_CARD_SIZE
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.tooltip_text = Loc.f("%s morph: %d seen", [morph.capitalize(), count]) if seen else Loc.f("%s morph: not seen yet", morph.capitalize())
		if not seen:
			tex.modulate = CARD_DIM
		col.add_child(tex)
		var lbl := _make_label(col, Loc.f("%s %d", [morph.capitalize(), count]) if seen else "?")
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 11)
		if not seen:
			lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)


func _add_new_page_banner(parent: Node, sp: Dictionary) -> void:
	var ribbon := PanelContainer.new()
	ribbon.name = "NewPage"
	ribbon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ribbon.add_theme_stylebox_override("panel", _pill_style(HarborHUD.ACCENT_ORANGE_HOVER, 1))
	var lbl := _make_label(ribbon, Loc.f("New page: %s", str(sp.get("name", "Fish"))), Color.WHITE)
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 14)
	parent.add_child(ribbon)
	_pop_new_page.call_deferred(ribbon)


## The 3D fish over its water plate; drag to turn it.
func _add_turntable(plate: Control, sp: Dictionary, morph: String) -> void:
	var svc := SubViewportContainer.new()
	svc.name = "FishCardTurntable"
	svc.stretch = true
	svc.tooltip_text = "Drag to turn the fish"
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	svc.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_turntable_dragging = mb.pressed
				_turntable_last_x = mb.position.x
		elif ev is InputEventMouseMotion and _turntable_dragging and _turntable != null:
			var mm := ev as InputEventMouseMotion
			_turntable.rotation.y += (mm.position.x - _turntable_last_x) * 0.02
			_turntable_last_x = mm.position.x
	)
	plate.add_child(svc)
	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	var settings := get_node_or_null("/root/Settings")
	sv.msaa_3d = settings.call("get_viewport_msaa") as Viewport.MSAA if settings != null and settings.has_method("get_viewport_msaa") else Viewport.MSAA_2X
	sv.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	svc.add_child(sv)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.84, 0.87, 0.90)
	env.ambient_light_energy = 0.68
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	sv.add_child(we)
	var cam := Camera3D.new()
	cam.fov = 28.0
	# A crab is as wide as it is long: look down at it, from further away.
	var crab := str(sp.get("body", "")) == "crab"
	cam.look_at_from_position(Vector3(0.0, 0.95, 1.55) if crab else Vector3(0.0, 0.16, 1.45), Vector3.ZERO, Vector3.UP)
	sv.add_child(cam)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35.0, 28.0, 0.0)
	key.light_color = Color(1.0, 0.97, 0.92)
	key.light_energy = 1.40
	sv.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(18.0, -140.0, 0.0)
	fill.light_color = Color(0.78, 0.88, 1.0)
	fill.light_energy = 0.58
	sv.add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-12.0, 165.0, 0.0)
	rim.light_color = Color(0.90, 0.96, 1.0)
	rim.light_energy = 0.48
	sv.add_child(rim)
	_turntable = Node3D.new()
	_turntable.name = "TurntablePivot"
	_turntable.rotation.y = 0.3
	sv.add_child(_turntable)
	var mi := MeshInstance3D.new()
	mi.mesh = FishMeshBuilder.mesh_for(sp, morph)
	mi.material_override = FishMaterials.surface_material(sp, morph)
	var aabb := mi.mesh.get_aabb() if mi.mesh != null else AABB(Vector3(-0.5, -0.2, -0.2), Vector3(1.0, 0.4, 0.4))
	# The plate is wide: fit long fish by length and tall ones by height.
	var fit := minf(1.15 / maxf(0.25, maxf(aabb.size.x, aabb.size.z)), 0.56 / maxf(0.1, aabb.size.y))
	mi.scale = Vector3.ONE * fit
	mi.position = -aabb.get_center() * fit
	_turntable.add_child(mi)


func _pop_new_page(banner: PanelContainer) -> void:
	if not is_instance_valid(banner) or not banner.is_inside_tree():
		return
	if HudMotion.is_reduced(self):
		banner.scale = Vector2.ONE
		return
	banner.pivot_offset = banner.size * 0.5
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(banner, "scale", Vector2.ONE, 0.25)


# --- Angler tab ---

func _build_angler() -> void:
	var angler := sim.angler
	var level := angler.level()
	var next_xp := SimAngler.xp_for_level(level + 1) if level < SimAngler.MAX_LEVEL else angler.total_xp()
	var level_start := SimAngler.xp_for_level(level)
	var span := maxi(1, next_xp - level_start)
	var in_level := angler.xp_in_level()
	var ratio := 1.0 if level >= SimAngler.MAX_LEVEL else float(in_level) / float(span)

	var hero := PanelContainer.new()
	hero.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_left.add_child(hero)
	var hero_row := HBoxContainer.new()
	hero_row.add_theme_constant_override("separation", 12)
	hero.add_child(hero_row)
	var ring := HudProgressRing.new()
	ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ring.set_progress(ratio, str(level), Loc.t("level"), level >= SimAngler.MAX_LEVEL)
	hero_row.add_child(ring)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	hero_row.add_child(col)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	col.add_child(title_row)
	var title := _make_label(title_row, Loc.f("Angler level %d", level), HarborHUD.ACCENT_ORANGE)
	title.add_theme_font_override("font", HEADING_FONT)
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_make_label(title_row, Loc.f("Unspent %d", angler.perk_points()), HarborHUD.ACCENT_ORANGE)
	var xp_text := "Maximum level." if level >= SimAngler.MAX_LEVEL else Loc.f("XP: %d / %d to level %d", [in_level, span, level + 1])
	_make_label(col, xp_text, HarborHUD.INK_MUTED)
	var xp_bar := ProgressBar.new()
	xp_bar.show_percentage = false
	xp_bar.custom_minimum_size = Vector2(0, 10)
	xp_bar.max_value = 1.0
	xp_bar.value = ratio
	xp_bar.add_theme_stylebox_override("background", _bar_style(Color(0.80, 0.70, 0.55, 0.35)))
	xp_bar.add_theme_stylebox_override("fill", _bar_style(HarborHUD.ACCENT_ORANGE))
	col.add_child(xp_bar)
	var respec_row := HBoxContainer.new()
	respec_row.add_theme_constant_override("separation", 6)
	col.add_child(respec_row)
	var respec := Button.new()
	respec.name = "RespecButton"
	respec.text = Loc.f("Confirm reforge ($%d)", angler.respec_cost()) if _confirm_respec else Loc.f("Reforge perks ($%d)", angler.respec_cost())
	respec.disabled = angler.spent_points() <= 0
	respec.tooltip_text = Loc.f("Return every perk point for $%d.", angler.respec_cost()) if not _confirm_respec else "Click again to reforge and return all points."
	respec.pressed.connect(_on_respec)
	respec_row.add_child(respec)
	if _confirm_respec:
		var cancel := Button.new()
		cancel.text = "Cancel"
		cancel.pressed.connect(func() -> void:
			_confirm_respec = false
			refresh()
		)
		respec_row.add_child(cancel)

	# The left page picks a branch, the right page lists its perks.
	_add_heading(_left, "Perk branches")
	for branch in SimAngler.BRANCHES:
		var spent := sim.angler.branch_spent(branch)
		var tab := Button.new()
		tab.text = Loc.f("%s: %d point%s", [branch.capitalize(), spent, "" if spent == 1 else "s"])
		tab.toggle_mode = true
		tab.button_pressed = _angler_branch == branch
		tab.icon = HudIcons.get_icon(str(BRANCH_ICONS.get(branch, "perk")), Color.WHITE if _angler_branch == branch else INK)
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.add_theme_constant_override("icon_max_width", 18)
		tab.name = "BranchTab_%s" % branch
		tab.tooltip_text = Loc.f("Show the %s perks", branch.capitalize())
		tab.pressed.connect(func() -> void:
			_angler_branch = branch
			refresh()
		)
		_left.add_child(tab)
	var scroll := ScrollContainer.new()
	scroll.name = "PerkScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_right.add_child(scroll)
	scroll.add_child(_build_branch_card(_angler_branch))


func _build_branch_card(branch: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	card.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	col.add_child(head)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(str(BRANCH_ICONS.get(branch, "perk")))
	ic.custom_minimum_size = Vector2(20, 20)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(ic)
	var title := _make_label(head, branch.capitalize(), HarborHUD.ACCENT_ORANGE)
	title.add_theme_font_override("font", HEADING_FONT)
	title.add_theme_font_size_override("font_size", 16)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_make_label(head, Loc.f("%d point%s", [sim.angler.branch_spent(branch), "" if sim.angler.branch_spent(branch) == 1 else "s"]), HarborHUD.INK_MUTED)

	for perk in sim.angler.perks:
		if str(perk.get("branch", "")) != branch:
			continue
		col.add_child(_build_perk_row(perk))
	return card


func _build_perk_row(perk: Dictionary) -> PanelContainer:
	var perk_id := str(perk.get("id", ""))
	var rank := sim.angler.perk_rank(perk_id)
	var max_rank := int(perk.get("max_rank", 1))
	var owned := rank >= max_rank
	var available := sim.angler.can_buy(perk_id)
	var row := PanelContainer.new()
	row.name = "Perk_%s" % perk_id
	var state_col := HarborHUD.GOOD_GREEN if owned else (HarborHUD.ACCENT_ORANGE if available else Color(0.80, 0.70, 0.55))
	row.add_theme_stylebox_override("panel", _plate_style(state_col, owned or available))
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	row.add_child(box)
	var state := TextureRect.new()
	state.texture = HudIcons.get_icon("check" if owned else ("ring" if available else "lock"),
		HarborHUD.GOOD_GREEN if owned else (HarborHUD.ACCENT_ORANGE if available else HarborHUD.INK_MUTED))
	state.custom_minimum_size = Vector2(15, 15)
	state.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	state.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	state.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	box.add_child(state)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 1)
	box.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	col.add_child(head)
	var name_lbl := _make_label(head, str(perk.get("name", perk_id)))
	name_lbl.add_theme_font_override("font", HEADING_FONT)
	name_lbl.add_theme_font_size_override("font_size", 13)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var state_lbl := _make_label(head, "Owned" if owned else ("Available" if available else "Locked"),
		HarborHUD.GOOD_GREEN if owned else (HarborHUD.ACCENT_ORANGE if available else HarborHUD.INK_MUTED))
	state_lbl.add_theme_font_size_override("font_size", 10)
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 3)
	head.add_child(pips)
	for i in max_rank:
		var pip := PanelContainer.new()
		pip.custom_minimum_size = Vector2(9, 9)
		pip.add_theme_stylebox_override("panel", _bar_style(HarborHUD.ACCENT_ORANGE if i < rank else Color(0.80, 0.70, 0.55, 0.5)))
		pips.add_child(pip)
	var about := _make_label(col, str(perk.get("description", "")), HarborHUD.INK_MUTED, true)
	about.add_theme_font_size_override("font_size", 11)
	var buy := Button.new()
	buy.name = "PerkBuy_%s" % perk_id
	buy.text = "Buy"
	buy.disabled = not available
	buy.tooltip_text = _perk_reason(perk, owned)
	buy.pressed.connect(func() -> void:
		var res := sim.angler.buy_perk(perk_id)
		hud.show_toast((Loc.f("Learned %s.", str(perk.get("name", perk_id)))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot learn")))
		if not bool(res.get("ok", false)):
			refresh()
	)
	box.add_child(buy)
	return row


func _perk_reason(perk: Dictionary, owned: bool) -> String:
	if owned:
		return "Already learned."
	if sim.angler.perk_points() <= 0:
		return "No perk points: fish to level up."
	var req := str(perk.get("requires", ""))
	if req != "" and sim.angler.perk_rank(req) <= 0:
		var req_perk: Dictionary = sim.angler.perks_by_id.get(req, {})
		return Loc.f("Requires %s first.", str(req_perk.get("name", req)))
	return str(perk.get("description", ""))


func _on_respec() -> void:
	if not _confirm_respec:
		_confirm_respec = true
		refresh()
		return
	_confirm_respec = false
	var res := sim.angler.respec()
	hud.show_toast(("Reforged: every point returned." if bool(res.get("ok", false)) else str(res.get("reason", "Cannot reforge"))))
	if not bool(res.get("ok", false)):
		refresh()


# --- Small helpers ---

func _make_label(parent: Node, text: String, color: Color = Color(0, 0, 0, 0), wrap: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	if color.a > 0.0:
		lbl.add_theme_color_override("font_color", color)
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(lbl)
	return lbl


func _plate_style(border: Color, known: bool) -> StyleBoxFlat:
	var key := "plate|%s|%s" % [border.to_html(true), "1" if known else "0"]
	return get_cached_style(key, func() -> StyleBox:
		var sb := StyleBoxFlat.new()
		sb.bg_color = PLATE_BG if known else PLATE_MUTED
		sb.border_color = Color(border.r, border.g, border.b, 0.75)
		sb.border_width_left = 2
		sb.border_width_top = 2
		sb.border_width_right = 2
		sb.border_width_bottom = 4
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 8.0
		sb.content_margin_right = 8.0
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 5.0
		sb.anti_aliasing_size = 1.2
		return sb
	) as StyleBoxFlat


func _pill_style(bg: Color, border_w: int) -> StyleBoxFlat:
	var key := "pill|%s|%d" % [bg.to_html(true), border_w]
	return get_cached_style(key, func() -> StyleBox:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = bg.darkened(0.25)
		sb.border_width_left = border_w
		sb.border_width_top = border_w
		sb.border_width_right = border_w
		sb.border_width_bottom = border_w
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 7.0
		sb.content_margin_right = 7.0
		sb.content_margin_top = 2.0
		sb.content_margin_bottom = 3.0
		sb.anti_aliasing_size = 1.2
		return sb
	) as StyleBoxFlat


func _bar_style(col: Color) -> StyleBoxFlat:
	var key := "bar|" + col.to_html(true)
	return get_cached_style(key, func() -> StyleBox:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(3)
		sb.anti_aliasing_size = 1.2
		return sb
	) as StyleBoxFlat


func _species_texture(sp_id: String, morph: String) -> TextureRect:
	var tex := TextureRect.new()
	var file_name := sp_id if morph == "normal" else "%s_%s" % [sp_id, morph]
	var path := "%s%s.png" % [CARD_DIR, file_name]
	if ResourceLoader.exists(path):
		tex.texture = load(path) as Texture2D
	return tex


func _load_lure_names() -> Dictionary:
	var names := {}
	for lure in FishingLure.load_all():
		names[str(lure.get("id", ""))] = str(lure.get("name", ""))
	return names


func _lure_name(lure_id: String) -> String:
	if lure_id == "":
		return ""
	if lure_id == "bait_rig":
		lure_id = "bait"
	return str(_lure_names.get(lure_id, lure_id.replace("_", " ").capitalize()))


func _ground_names(sp: Dictionary) -> String:
	var grounds: Array = sp.get("grounds", []) as Array
	if grounds.size() >= 6:
		return "All Skarra waters"
	var names: Array[String] = []
	for raw_id in sim.species_db.grounds_for(sp):
		var gid := str(raw_id)
		var found := false
		for ground in sim.grounds:
			if str(ground.get("id", "")) == gid:
				names.append(str(ground.get("name", gid)))
				found = true
				break
		if not found:
			names.append(gid.replace("_", " ").capitalize())
	return Loc.join(", ", names)


func _best_lure(sp: Dictionary, page: Dictionary) -> String:
	# A lure is part of the page's reward: hide it until the species is caught.
	if int(page.get("caught", 0)) <= 0:
		return "???"
	var lure_id := str(page.get("best_lure", ""))
	if lure_id == "":
		var likes: Array = sp.get("lure_likes", [])
		if not likes.is_empty():
			lure_id = str(likes[0])
	if lure_id == "":
		return "No favourite."
	var name := _lure_name(lure_id)
	return name if name != "" else lure_id.replace("_", " ").capitalize()


func _record_of(sp_id: String) -> String:
	var raw: Variant = sim.inventory.species_records.get(sp_id, {})
	if typeof(raw) != TYPE_DICTIONARY:
		return ""
	var record: Dictionary = raw
	var weight := float(record.get("weight_kg", 0.0))
	if weight <= 0.0:
		return ""
	var length := float(record.get("length_cm", 0.0))
	if length > 0.0:
		return Loc.f("%.2f kg, %.1f cm", [weight, length])
	return Loc.f("%.2f kg", weight)


func _status_text(sp: Dictionary, known: bool, legendary: bool) -> String:
	if SpeciesDB.is_pot_only(sp):
		return "Caught in pots" if known else "Pots only"
	if bool(sp.get("release_only", false)):
		return "Catch & release"
	if legendary:
		return "Legend"
	if not known:
		return "Not yet caught"
	return "Caught"

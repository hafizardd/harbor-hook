class_name FishJournalPanel
extends HudPanel
## The Logbook (#37, #40): the fish journal with its ground rail, completion
## hero, filterable card grid and species pages, plus the angler perk tree.
## Undiscovered pages stay as silhouettes with a hint.

const CARD_SIZE := Vector2(76, 76)
const CARD_W := 100.0
const CARD_H := 120.0
const BIG_CARD_SIZE := Vector2(200, 200)
const MORPH_CARD_SIZE := Vector2(48, 48)
const CARD_DIR := "res://assets/fish/"
const MORPHS: Array[String] = ["normal", "golden", "albino", "spotted", "dusk"]
## Ink at low alpha: a caught fish's card, dimmed to a silhouette.
const CARD_DIM := Color(0.11, 0.17, 0.19, 0.55)
const PLATE_BG := Color(1.0, 0.99, 0.96, 1.0)
const PLATE_MUTED := Color(0.95, 0.93, 0.88, 0.92)
const RAIL_W := 180.0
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


func _init() -> void:
	panel_id = "journal"
	custom_minimum_size = Vector2(560, 0)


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
	if visible:
		refresh()
		if scroll_box != null:
			scroll_box.scroll_vertical = 0


func show_journal() -> void:
	_tab = "journal"
	_selected = ""
	if visible:
		refresh()
		if scroll_box != null:
			scroll_box.scroll_vertical = 0


## Opens one species page; an empty id goes back to the journal tab.
func select_species(sp_id: String) -> void:
	_tab = "journal"
	_selected = sp_id
	_detail_morph = "normal"
	refresh()
	if scroll_box != null:
		scroll_box.scroll_vertical = 0


func _process(delta: float) -> void:
	if _turntable != null and is_instance_valid(_turntable) and visible and _selected != "" and not _turntable_dragging:
		if not HudMotion.is_reduced(self):
			_turntable.rotation.y += delta * 0.9


func get_detail_turntable() -> Node3D:
	return _turntable


func back_to_journal() -> void:
	select_species("")


func _build(_box: VBoxContainer) -> void:
	_lure_names = _load_lure_names()
	var split_view := _tab == "journal" and _selected == ""
	scroll_box.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL if split_view else Control.SIZE_FILL
	_add_tabs()
	if _tab == "angler":
		_build_angler()
	elif _selected == "":
		_build_journal()
	else:
		_build_detail()


# --- Tabs ---

func _add_tabs() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	content.add_child(row)
	for spec in [["Fish Journal", "journal"], ["Angler", "angler"]]:
		var tab_id: String = spec[1]
		var tab := Button.new()
		tab.text = spec[0]
		tab.toggle_mode = true
		tab.button_pressed = _tab == tab_id
		tab.name = "JournalTab" if tab_id == "journal" else "AnglerTab"
		tab.pressed.connect(func() -> void:
			_tab = tab_id
			_selected = ""
			_confirm_respec = false
			refresh()
			if scroll_box != null:
				scroll_box.scroll_vertical = 0
		)
		row.add_child(tab)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)


# --- Journal overview ---

func _build_journal() -> void:
	var split_margin := MarginContainer.new()
	split_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split_margin.add_theme_constant_override("margin_bottom", 6)
	content.add_child(split_margin)
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 8)
	split_margin.add_child(split)
	_build_ground_rail(split)

	var right_scroll := ScrollContainer.new()
	right_scroll.name = "JournalGridScroll"
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	right_scroll.follow_focus = true
	split.add_child(right_scroll)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	right_scroll.add_child(right)

	_build_hero(right)
	_build_filter_chips(right)
	if _ground_filter == "legends":
		_build_legends(right)
	elif _ground_filter == "":
		for ground in sim.grounds:
			_build_ground_section(right, ground)
		_build_legends(right)
	else:
		for ground in sim.grounds:
			if str(ground.get("id", "")) == _ground_filter:
				_build_ground_section(right, ground)
				break
	var tail := Control.new()
	tail.custom_minimum_size = Vector2(0, 8)
	tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(tail)


func _build_ground_rail(parent: HBoxContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "JournalRailScroll"
	scroll.custom_minimum_size = Vector2(RAIL_W, 0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll.follow_focus = true
	parent.add_child(scroll)
	var rail := VBoxContainer.new()
	rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rail.add_theme_constant_override("separation", 3)
	scroll.add_child(rail)

	var header := _make_label(rail, "Fishing grounds", HarborHUD.ACCENT_ORANGE)
	header.add_theme_font_override("font", HEADING_FONT)
	header.add_theme_font_size_override("font_size", 13)
	var all_species: Array[Dictionary] = sim.species_db.all_species()
	var filled := 0
	for sp in all_species:
		if int(sim.journal_entry(str(sp.get("id", "")))["caught"]) > 0:
			filled += 1
	_add_rail_entry(rail, "All grounds", "", all_species.size() - filled, filled, false)
	for ground in sim.grounds:
		var gid := str(ground.get("id", ""))
		var progress: Dictionary = sim.journal_progress(gid)
		_add_rail_entry(rail, str(ground.get("name", gid)), gid,
			int(progress["total"]) - int(progress["discovered"]), int(progress["discovered"]), bool(progress["complete"]))
	var legend_total := 0
	var legend_found := 0
	for sp in sim.species_db.all_species():
		if SpeciesDB.is_legendary(sp):
			legend_total += 1
			if int(sim.journal_entry(str(sp.get("id", "")))["caught"]) > 0:
				legend_found += 1
	_add_rail_entry(rail, "Legends", "legends", legend_total - legend_found, legend_found, legend_found >= legend_total and legend_total > 0)
	var tail := Control.new()
	tail.custom_minimum_size = Vector2(0, 8)
	tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail.add_child(tail)


func _add_rail_entry(parent: VBoxContainer, label_text: String, filter_id: String, missing: int, found: int, complete: bool) -> void:
	var selected := _ground_filter == filter_id
	var plate := PanelContainer.new()
	plate.custom_minimum_size = Vector2(RAIL_W - 20, 38)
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
	overlay.tooltip_text = "Show %s" % label_text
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
	hero.add_theme_stylebox_override("panel", _plate_style(Color(0.93, 0.90, 0.82), false))
	parent.add_child(hero)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	hero.add_child(row)
	var ring := HudProgressRing.new()
	ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ring.set_progress(float(filled) / maxf(1.0, float(all_species.size())),
		"%d/%d" % [filled, all_species.size()], "pages", filled >= all_species.size())
	row.add_child(ring)
	ring.custom_minimum_size = Vector2(86, 86)
	var stats := VBoxContainer.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_theme_constant_override("separation", 2)
	row.add_child(stats)
	var line := _make_label(stats, "%d of %d pages. %d of %d sets complete." % [
		filled, all_species.size(), completed, sim.grounds.size(),
	], HarborHUD.INK_MUTED, true)
	line.add_theme_font_size_override("font_size", 12)
	var title := str(sim.company.active_title)
	if title == "" and not sim.company.titles.is_empty():
		title = str(sim.company.titles[0])
	if title != "":
		var title_lbl := _make_label(stats, "Title: %s" % title, HarborHUD.INK_MUTED, true)
		title_lbl.name = "ActiveTitle"
		title_lbl.add_theme_font_size_override("font_size", 10)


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
	_make_label(heading, "%d/%d caught" % [int(progress["discovered"]), int(progress["total"])], HarborHUD.INK_MUTED)
	if bool(progress["claimed"]):
		_add_complete_stamp(heading, "Complete")
	elif bool(progress["complete"]):
		_add_complete_stamp(heading, "Ready to claim")
	elif not available:
		var locked := _make_label(heading, "Locked", HarborHUD.INK_MUTED)
		locked.add_theme_font_size_override("font_size", 10)

	var grid := GridContainer.new()
	grid.columns = 3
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
	elif not SpeciesDB.is_catchable(sp):
		tip = "Pots, later."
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
	name_lbl.add_theme_font_size_override("font_size", 12)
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
			star.tooltip_text = "Record: %s" % record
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
	grid.columns = 3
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
	content.add_child(top)
	var back := Button.new()
	back.text = "Back to the journal"
	back.pressed.connect(back_to_journal)
	top.add_child(back)
	if sp.is_empty():
		_make_label(content, "This page is missing from the catalogue.", HarborHUD.INK_MUTED)
		return

	var page: Dictionary = sim.journal_entry(_selected)
	var caught := int(page["caught"])
	var known := caught > 0
	var legendary := SpeciesDB.is_legendary(sp)
	if bool(page["first"]) and not _celebrated.has(_selected):
		_celebrated[_selected] = true
		_add_new_page_banner(top, sp)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	content.add_child(body)

	var plate := PanelContainer.new()
	plate.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	plate.add_theme_stylebox_override("panel", _plate_style(
		SpeciesDB.RARITY_COLOR.get(SpeciesDB.rarity_of(sp), HarborHUD.INK_MUTED), known))
	body.add_child(plate)
	_turntable = null
	if known:
		plate.add_child(_build_species_turntable(sp, _detail_morph))
	else:
		var big := _species_texture(_selected, "normal")
		big.custom_minimum_size = BIG_CARD_SIZE
		big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		big.modulate = CARD_DIM
		plate.add_child(big)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	body.add_child(right)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	right.add_child(name_row)
	var name_lbl := _make_label(name_row, str(sp.get("name", _selected)) if known else "???")
	name_lbl.add_theme_font_override("font", HEADING_FONT)
	name_lbl.add_theme_font_size_override("font_size", 24)
	_add_rarity_row(name_row, SpeciesDB.rarity_of(sp))
	_add_status_badge(right, _status_text(sp, known, legendary))

	var chips := GridContainer.new()
	chips.columns = 2
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 6)
	right.add_child(chips)
	_add_fact_chip(chips, "Grounds", _ground_names(sp))
	_add_fact_chip(chips, "Seasons", _season_names(sp))
	_add_fact_chip(chips, "Depth", str(sp.get("depth_band", "shallow")).capitalize())
	_add_fact_chip(chips, "Time of day", _time_label(str(sp.get("time_of_day", "any"))))
	_add_fact_chip(chips, "Best lure", _best_lure(sp, page))
	_add_fact_chip(chips, "Times caught", str(caught))

	var record := _record_of(_selected)
	var record_row := HBoxContainer.new()
	record_row.add_theme_constant_override("separation", 5)
	right.add_child(record_row)
	var star := TextureRect.new()
	star.texture = HudIcons.get_icon("star", Color(0.84, 0.58, 0.12))
	star.custom_minimum_size = Vector2(16, 16)
	star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	record_row.add_child(star)
	var record_lbl := _make_label(record_row, ("Record: %s" % record) if record != "" else "No record yet.",
		Color(0.11, 0.17, 0.19) if record != "" else HarborHUD.INK_MUTED)
	record_lbl.add_theme_font_override("font", HEADING_FONT)
	record_lbl.add_theme_font_size_override("font_size", 13)

	_add_morph_gallery(right, page)

	if known:
		var flavor := str(sp.get("flavor", ""))
		if flavor != "":
			var note := PanelContainer.new()
			note.add_theme_stylebox_override("panel", _plate_style(Color(0.80, 0.70, 0.55), false))
			right.add_child(note)
			var note_lbl := _make_label(note, "\"%s\" — Solveig" % flavor, HarborHUD.INK_MUTED, true)
			note_lbl.add_theme_font_size_override("font_size", 13)

	var hint := str(sp.get("hint", ""))
	if legendary:
		var leg_data := sim.story.get_legend(_selected) if sim != null and sim.story != null else {}
		if not leg_data.is_empty():
			var clue_txt := str(leg_data.get("clue", hint))
			var cond_txt := str(leg_data.get("condition_summary", ""))
			var display := "%s (%s)" % [clue_txt, cond_txt] if cond_txt != "" else clue_txt
			_add_clue(right, display)
			var mounted := false
			if sim.aquarium != null:
				for t: Dictionary in sim.aquarium.trophies:
					if str(t.get("species_id", "")) == _selected:
						mounted = true
						break
			if mounted:
				_add_status_badge(right, "Mounted on Aquarium Trophy Wall")
		elif sim.angler.reveals_legends() or hint != "":
			_add_clue(right, hint)
	elif not known and hint != "":
		_make_label(right, "Hint: %s" % hint, HarborHUD.INK_MUTED, true)


func _add_clue(parent: Node, hint: String) -> void:
	var clue := PanelContainer.new()
	clue.add_theme_stylebox_override("panel", _plate_style(Color(0.84, 0.58, 0.12), true))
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
	var title := _make_label(col, "Solveig's clue", Color(0.84, 0.58, 0.12))
	title.add_theme_font_override("font", HEADING_FONT)
	title.add_theme_font_size_override("font_size", 14)
	var body := _make_label(col, hint if hint != "" else "A legend is close. Watch the deep water.", HarborHUD.INK_MUTED, true)
	body.add_theme_font_size_override("font_size", 12)


func _add_status_badge(parent: Node, status: String) -> void:
	if status == "":
		return
	var col := HarborHUD.INK_MUTED
	var text_col := Color.WHITE
	match status:
		"Legend":
			col = Color(0.84, 0.58, 0.12)
			text_col = Color(0.20, 0.15, 0.05)
		"Catch & release":
			col = Color(0.18, 0.50, 0.54)
		"Caught":
			col = HarborHUD.GOOD_GREEN
	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pill.add_theme_stylebox_override("panel", _pill_style(col, 1))
	parent.add_child(pill)
	var lbl := _make_label(pill, status, text_col)
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 12)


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


func _add_fact_chip(parent: Node, key: String, value: String) -> void:
	var chip := PanelContainer.new()
	chip.custom_minimum_size = Vector2(150, 0)
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chip.add_theme_stylebox_override("panel", _plate_style(Color(0.80, 0.70, 0.55), false))
	parent.add_child(chip)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	chip.add_child(col)
	var key_lbl := _make_label(col, key, HarborHUD.INK_MUTED)
	key_lbl.add_theme_font_size_override("font_size", 11)
	var value_lbl := _make_label(col, value)
	value_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	value_lbl.add_theme_font_override("font", HEADING_FONT)
	value_lbl.add_theme_font_size_override("font_size", 13)


func _add_morph_gallery(parent: Node, page: Dictionary) -> void:
	var title := _make_label(parent, "Morphs seen", HarborHUD.ACCENT_ORANGE)
	title.add_theme_font_override("font", HEADING_FONT)
	title.add_theme_font_size_override("font_size", 14)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var morphs: Dictionary = page.get("morphs", {})
	for morph in MORPHS:
		var count := int(morphs.get(morph, 0))
		var seen := count > 0
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2)
		row.add_child(col)
		var tex := _species_texture(_selected, morph)
		tex.custom_minimum_size = MORPH_CARD_SIZE
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.tooltip_text = "%s morph: %d seen" % [morph.capitalize(), count] if seen else "%s morph: not seen yet" % morph.capitalize()
		if not seen:
			tex.modulate = CARD_DIM
		col.add_child(tex)
		var lbl := _make_label(col, "%s %d" % [morph.capitalize(), count] if seen else "?")
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 11)
		if not seen:
			lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)


func _add_new_page_banner(parent: Node, sp: Dictionary) -> void:
	var banner := PanelContainer.new()
	banner.name = "NewPage"
	banner.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	banner.scale = Vector2(0.85, 0.85)
	var lbl := Label.new()
	lbl.text = "New page: %s" % str(sp.get("name", "Fish"))
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	banner.add_child(lbl)
	parent.add_child(banner)
	_pop_new_page.call_deferred(banner)


func _build_species_turntable(sp: Dictionary, morph: String) -> VBoxContainer:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 2)
	var svc := SubViewportContainer.new()
	svc.name = "FishCardTurntable"
	svc.custom_minimum_size = BIG_CARD_SIZE
	svc.stretch = true
	svc.tooltip_text = "Drag to spin the 3D fish model"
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
	wrap.add_child(svc)
	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	sv.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	svc.add_child(sv)
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 0.14, 1.45)
	cam.fov = 34.0
	cam.look_at_from_position(cam.position, Vector3.ZERO, Vector3.UP)
	sv.add_child(cam)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35.0, 28.0, 0.0)
	key.light_energy = 1.25
	sv.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(20.0, -140.0, 0.0)
	fill.light_energy = 0.45
	sv.add_child(fill)
	_turntable = Node3D.new()
	_turntable.name = "TurntablePivot"
	_turntable.rotation.y = 0.48
	sv.add_child(_turntable)
	var mi := MeshInstance3D.new()
	mi.mesh = FishMeshBuilder.mesh_for(sp, morph)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.86
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	var aabb := mi.mesh.get_aabb() if mi.mesh != null else AABB(Vector3(-0.5, -0.2, -0.2), Vector3(1.0, 0.4, 0.4))
	var max_dim := maxf(0.25, maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z)))
	var fit := 0.86 / max_dim
	mi.scale = Vector3.ONE * fit
	mi.position = -aabb.get_center() * fit
	_turntable.add_child(mi)
	var hint := _make_label(wrap, "Drag to rotate" if not HudMotion.is_reduced(self) else "3D view (drag to turn)", HarborHUD.INK_MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 10)
	return wrap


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
	hero.add_theme_stylebox_override("panel", _plate_style(Color(0.93, 0.90, 0.82), false))
	content.add_child(hero)
	var hero_row := HBoxContainer.new()
	hero_row.add_theme_constant_override("separation", 12)
	hero.add_child(hero_row)
	var ring := HudProgressRing.new()
	ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ring.set_progress(ratio, str(level), "level", level >= SimAngler.MAX_LEVEL)
	hero_row.add_child(ring)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	hero_row.add_child(col)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	col.add_child(title_row)
	var title := _make_label(title_row, "Angler level %d" % level, HarborHUD.ACCENT_ORANGE)
	title.add_theme_font_override("font", HEADING_FONT)
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_make_label(title_row, "Unspent %d" % angler.perk_points(), HarborHUD.ACCENT_ORANGE)
	var xp_text := "Maximum level." if level >= SimAngler.MAX_LEVEL else "XP: %d / %d to level %d" % [in_level, span, level + 1]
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
	respec.text = "Confirm reforge ($%d)" % angler.respec_cost() if _confirm_respec else "Reforge perks ($%d)" % angler.respec_cost()
	respec.disabled = angler.spent_points() <= 0
	respec.tooltip_text = "Return every perk point for $%d." % angler.respec_cost() if not _confirm_respec else "Click again to reforge and return all points."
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

	# One branch at a time keeps the compact drawer readable; the four tabs
	# replace a 2x2 grid that ran past the bottom of the drawer.
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	content.add_child(tabs)
	for branch in SimAngler.BRANCHES:
		var tab := Button.new()
		tab.text = branch.capitalize()
		tab.toggle_mode = true
		tab.button_pressed = _angler_branch == branch
		tab.name = "BranchTab_%s" % branch
		tab.tooltip_text = "%d point%s spent." % [
			sim.angler.branch_spent(branch), "" if sim.angler.branch_spent(branch) == 1 else "s"]
		tab.pressed.connect(func() -> void:
			_angler_branch = branch
			refresh()
		)
		tabs.add_child(tab)
	content.add_child(_build_branch_card(_angler_branch))


func _build_branch_card(branch: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _plate_style(Color(0.93, 0.90, 0.82), false))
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
	_make_label(head, "%d point%s" % [sim.angler.branch_spent(branch), "" if sim.angler.branch_spent(branch) == 1 else "s"], HarborHUD.INK_MUTED)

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
	row.tooltip_text = str(perk.get("description", ""))
	var buy := Button.new()
	buy.name = "PerkBuy_%s" % perk_id
	buy.text = "Buy"
	buy.disabled = not available
	buy.tooltip_text = _perk_reason(perk, owned)
	buy.pressed.connect(func() -> void:
		var res := sim.angler.buy_perk(perk_id)
		hud.show_toast(("Learned %s." % str(perk.get("name", perk_id))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot learn")))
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
		return "Requires %s first." % str(req_perk.get("name", req))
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
	var sb := StyleBoxFlat.new()
	sb.bg_color = PLATE_BG if known else PLATE_MUTED
	sb.border_color = Color(border.r, border.g, border.b, 0.75)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 4.0
	sb.content_margin_right = 4.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 5.0
	sb.anti_aliasing_size = 1.2
	return sb


func _pill_style(bg: Color, border_w: int) -> StyleBoxFlat:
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


func _bar_style(col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(3)
	sb.anti_aliasing_size = 1.2
	return sb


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
	return ", ".join(names)


func _season_names(sp: Dictionary) -> String:
	var seasons: Array = sp.get("seasons", [])
	if seasons.size() >= 4:
		return "All year"
	var names: Array[String] = []
	for season in seasons:
		names.append(str(season).capitalize())
	return ", ".join(names) if not names.is_empty() else "All year"


func _time_label(tod: String) -> String:
	match tod:
		"any":
			return "Any time of day"
		"dawn":
			return "Dawn"
		"day":
			return "Day"
		"dusk":
			return "Dusk"
		"night":
			return "Night"
		_:
			return tod.capitalize()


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
		return "%.2f kg, %.1f cm" % [weight, length]
	return "%.2f kg" % weight


func _status_text(sp: Dictionary, known: bool, legendary: bool) -> String:
	if not SpeciesDB.is_catchable(sp):
		return "Pots, later."
	if bool(sp.get("release_only", false)):
		return "Catch & release"
	if legendary:
		return "Legend"
	if not known:
		return "Not yet caught."
	return "Caught"

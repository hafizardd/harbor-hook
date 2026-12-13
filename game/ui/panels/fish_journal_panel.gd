class_name FishJournalPanel
extends HudPanel
## Fish journal (#37): eight ground sets of species cards, the set rewards, and
## a species page with where/when, the best lure, the record, morphs and
## Solveig's note. Undiscovered pages stay as silhouettes with a hint.

const CARD_SIZE := Vector2(96, 96)
const BIG_CARD_SIZE := Vector2(200, 200)
const MORPH_CARD_SIZE := Vector2(48, 48)
const CARD_DIR := "res://assets/fish/"
const MORPHS: Array[String] = ["normal", "golden", "albino", "spotted", "dusk"]
## Ink at low alpha: a caught fish's card, dimmed to a silhouette.
const CARD_DIM := Color(0.11, 0.17, 0.19, 0.55)

var _selected: String = ""
var _celebrated: Dictionary = {}
var _lure_names: Dictionary = {}


func _init() -> void:
	panel_id = "journal"
	custom_minimum_size = Vector2(760, 520)


func get_title() -> String:
	return "Fish Journal"


## The dock and J always land on the set overview.
func open() -> void:
	_selected = ""
	super.open()


## Opens one species page; an empty id goes back to the set overview.
func select_species(sp_id: String) -> void:
	_selected = sp_id
	refresh()


func back_to_journal() -> void:
	select_species("")


func _build(_box: VBoxContainer) -> void:
	_lure_names = _load_lure_names()
	if _selected == "":
		_build_overview()
	else:
		_build_detail()


# --- Overview ---

func _build_overview() -> void:
	var all_species: Array[Dictionary] = sim.species_db.all_species()
	var filled := 0
	for sp in all_species:
		if int(sim.journal_entry(str(sp.get("id", "")))["caught"]) > 0:
			filled += 1
	var completed := 0
	for ground in sim.grounds:
		if bool(sim.journal_progress(str(ground.get("id", "")))["complete"]):
			completed += 1

	var summary := HBoxContainer.new()
	summary.add_theme_constant_override("separation", 10)
	content.add_child(summary)
	_make_label(summary, "Pages filled: %d of %d" % [filled, all_species.size()], HarborHUD.INK_MUTED)
	summary.add_child(VSeparator.new())
	_make_label(summary, "Ground sets complete: %d of %d" % [completed, sim.grounds.size()], HarborHUD.INK_MUTED)
	if not sim.company.titles.is_empty():
		_make_label(content, "Titles earned: %s" % ", ".join(sim.company.titles), HarborHUD.INK_MUTED, true)

	for ground in sim.grounds:
		_build_ground_section(ground)
	_build_legends()


func _build_ground_section(ground: Dictionary) -> void:
	var gid := str(ground.get("id", ""))
	var available := bool(ground.get("available", false))
	var progress: Dictionary = sim.journal_progress(gid)

	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 8)
	content.add_child(heading)
	var name_lbl := _make_label(heading, str(ground.get("name", gid)), HarborHUD.ACCENT_ORANGE)
	name_lbl.add_theme_font_override("font", HEADING_FONT)
	name_lbl.add_theme_font_size_override("font_size", 16)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_make_label(heading, "%d/%d" % [int(progress["discovered"]), int(progress["total"])], HarborHUD.INK_MUTED)
	if bool(progress["claimed"]):
		var done := _make_label(heading, "Complete", HarborHUD.GOOD_GREEN)
		done.add_theme_font_override("font", HEADING_FONT)

	content.add_child(_reward_label(ground))
	if not available:
		_make_label(content, "Unlocks with the island chart.", HarborHUD.INK_MUTED)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	content.add_child(grid)
	var listed := 0
	for sp in sim.species_db.all_species():
		if SpeciesDB.is_legendary(sp):
			continue
		if not sim.species_db.grounds_for(sp).has(gid):
			continue
		listed += 1
		_add_species_card(grid, sp, available)
	if listed == 0:
		_make_label(content, "No species charted here yet.", HarborHUD.INK_MUTED)


func _reward_label(ground: Dictionary) -> Label:
	var raw: Variant = ground.get("journal", {})
	var reward: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else {}
	var parts: Array[String] = []
	var know_how := int(reward.get("know_how", 0))
	if know_how > 0:
		parts.append("%d know-how" % know_how)
	var reputation := float(reward.get("reputation", 0.0))
	if reputation > 0.0:
		parts.append("+%.2f rep" % reputation)
	var title := str(reward.get("title", ""))
	if title != "":
		parts.append("title %s" % title)
	var lure := str(reward.get("lure", ""))
	if lure != "":
		parts.append("lure %s" % _lure_name(lure))
	var text := "Reward: %s" % ", ".join(parts) if not parts.is_empty() else "Reward: none"
	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	return lbl


func _add_species_card(grid: GridContainer, sp: Dictionary, available: bool) -> void:
	var sp_id := str(sp.get("id", ""))
	var caught := int(sim.journal_entry(sp_id)["caught"])
	var known := caught > 0 and available
	var tip := ""
	if not available:
		tip = "Unlocks with the island chart."
	elif not SpeciesDB.is_catchable(sp):
		tip = "Pots, later."
	elif caught == 0:
		tip = str(sp.get("hint", ""))
	_add_card(grid, sp, known, not known, tip)


func _add_legend_card(grid: GridContainer, sp: Dictionary) -> void:
	var caught := int(sim.journal_entry(str(sp.get("id", "")))["caught"])
	_add_card(grid, sp, caught > 0, true, str(sp.get("hint", "")))


func _add_card(grid: GridContainer, sp: Dictionary, known: bool, silhouette: bool, tip: String) -> void:
	var sp_id := str(sp.get("id", ""))
	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation", 4)
	grid.add_child(card)

	var tex := _species_texture(sp_id, "normal")
	tex.custom_minimum_size = CARD_SIZE
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.tooltip_text = tip
	tex.mouse_filter = Control.MOUSE_FILTER_STOP
	tex.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if silhouette:
		tex.modulate = CARD_DIM
	tex.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			select_species(sp_id)
	)
	card.add_child(tex)

	var btn := Button.new()
	btn.text = str(sp.get("name", sp_id)) if known else "???"
	btn.tooltip_text = tip
	btn.custom_minimum_size = Vector2(CARD_SIZE.x, 0)
	btn.pressed.connect(func() -> void: select_species(sp_id))
	card.add_child(btn)


func _build_legends() -> void:
	add_section("Legends")
	_make_label(content, "Six old stories. They are not part of any set.", HarborHUD.INK_MUTED, true)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	content.add_child(grid)
	for sp in sim.species_db.all_species():
		if SpeciesDB.is_legendary(sp):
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
	body.add_theme_constant_override("separation", 12)
	content.add_child(body)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)
	var big := _species_texture(_selected, "normal")
	big.custom_minimum_size = BIG_CARD_SIZE
	big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	big.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if not known:
		big.modulate = CARD_DIM
	left.add_child(big)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 2)
	body.add_child(right)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	right.add_child(name_row)
	var name_lbl := _make_label(name_row, str(sp.get("name", _selected)) if known else "???")
	name_lbl.add_theme_font_override("font", HEADING_FONT)
	name_lbl.add_theme_font_size_override("font_size", 24)
	_add_rarity_row(name_row, SpeciesDB.rarity_of(sp))
	_add_fact(right, "Grounds", _ground_names(sp))
	_add_fact(right, "Seasons", _season_names(sp))
	_add_fact(right, "Depth", str(sp.get("depth_band", "shallow")).capitalize())
	_add_fact(right, "Time of day", _time_label(str(sp.get("time_of_day", "any"))))
	_add_fact(right, "Best lure", _best_lure(sp, page))
	_add_fact(right, "Record", _record_text())
	_add_fact(right, "Times caught", str(caught))
	_add_morph_gallery(right, page)

	var status := _status_text(sp, known, legendary)
	if status != "":
		var status_color := HarborHUD.INK_MUTED
		if status == "Legend" or status == "Catch & release":
			status_color = Color(0, 0, 0, 0)
		var status_lbl := _make_label(right, status, status_color, true)
		if status == "Legend" or status == "Catch & release":
			status_lbl.add_theme_font_override("font", HEADING_FONT)

	if known:
		var flavor := str(sp.get("flavor", ""))
		if flavor != "":
			_make_label(right, "\"%s\" — Solveig" % flavor, HarborHUD.INK_MUTED, true)
	if not known or legendary:
		var hint := str(sp.get("hint", ""))
		if hint != "":
			_make_label(right, "Hint: %s" % hint, HarborHUD.INK_MUTED, true)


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


func _add_fact(parent: Node, key: String, value: String) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var key_lbl := _make_label(row, key, HarborHUD.INK_MUTED)
	key_lbl.custom_minimum_size = Vector2(96, 0)
	var value_lbl := _make_label(row, value)
	value_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	value_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _add_morph_gallery(parent: Node, page: Dictionary) -> void:
	var title := _make_label(parent, "Morphs seen", HarborHUD.ACCENT_ORANGE)
	title.add_theme_font_override("font", HEADING_FONT)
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
		var lbl := _make_label(col, morph.capitalize() if seen else "?")
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 12)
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


func _pop_new_page(banner: PanelContainer) -> void:
	if not is_instance_valid(banner) or not banner.is_inside_tree():
		return
	banner.pivot_offset = banner.size * 0.5
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(banner, "scale", Vector2.ONE, 0.25)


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
	return str(_lure_names.get(lure_id, lure_id.replace("_", " ").capitalize()))


func _ground_names(sp: Dictionary) -> String:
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


func _record_text() -> String:
	var raw: Variant = sim.inventory.species_records.get(_selected, {})
	if typeof(raw) != TYPE_DICTIONARY:
		return "No record yet."
	var record: Dictionary = raw
	var weight := float(record.get("weight_kg", 0.0))
	if weight <= 0.0:
		return "No record yet."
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
	return ""

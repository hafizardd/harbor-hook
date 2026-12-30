class_name FishJournalPanel
extends HudPanel
## The Logbook (#37, #40, #272): a real open book over the harbor, no panel around it.
## - Contents: the grounds on the left page, the fish of the open one on the right.
## - A fish: its picture in watercolor (drag to turn it), record and Solveig's note on
##   the left; when, where and how to catch it on the right.
## - Angler: all perks in four branches on one spread, with one Learn button.
## Folded corners, the arrow keys and Backspace turn the pages. Fish and Angler are
## index tabs on the right edge. Fish not caught yet stay pencil shadows with a hint.

const BOOK_W := 1252.0
const LEFT_X := 60.0
const RIGHT_X := 652.0
const PAGE_W := 500.0
const PAGE_TOP := 24.0
const PAGE_H := 508.0
const CARD_DIR := "res://assets/fish/"
const MORPHS: Array[String] = ["normal", "golden", "albino", "spotted", "dusk"]
const TURN_TIME := 0.34
const SETTLE_TIME := 0.45
## One spread of All fish shows twelve; every other list fits on its page.
const ALL_PER_PAGE := 12

var _selected: String = ""
var _turntable: Node3D
var _fish_view: SubViewport
var _turntable_dragging: bool = false
var _settle: Tween
var _tab: String = "journal" # journal | angler
var _ground_filter: String = "" # "" = all, a ground id, or "legends"
var _card_filter: String = "all" # all | caught | missing
var _list_page: int = 0 # of All fish
var _perk: String = "" # the perk at the bottom right
var _celebrated: Dictionary = {}
var _lure_names: Dictionary = {}
var _confirm_respec: bool = false
var _tabs: Dictionary = {} # tab id -> PaperKit.IndexTab
var _sheet: LogbookArt.TurningPage
var _turn: Tween
var _spread: Control
var _left: VBoxContainer
var _right: VBoxContainer


func _init() -> void:
	panel_id = "journal"
	custom_minimum_size = Vector2(BOOK_W, 0)


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	super.setup(p_hud, p_sim)
	_bind_book()


func get_title() -> String:
	return "Logbook"


## The dock and J always land on the contents, at the first open ground.
func open() -> void:
	_selected = ""
	_tab = "journal"
	_ground_filter = _default_ground_filter()
	_card_filter = "all"
	_list_page = 0
	_perk = ""
	_confirm_respec = false
	super.open()


func _default_ground_filter() -> String:
	for ground in sim.grounds:
		if bool(ground.get("available", false)):
			return str(ground.get("id", ""))
	return ""


func show_angler() -> void:
	var from := _place()
	_tab = "angler"
	_selected = ""
	_confirm_respec = false
	refresh()
	_turn_page(from)


func show_journal() -> void:
	var from := _place()
	_tab = "journal"
	_selected = ""
	refresh()
	_turn_page(from)


## Opens the contents at one ground (from the Sea Chart).
func show_ground(ground_id: String) -> void:
	_tab = "journal"
	_selected = ""
	_ground_filter = ground_id
	_list_page = 0
	refresh()


## Opens one species page; an empty id goes back to the contents.
func select_species(sp_id: String) -> void:
	var from := _place()
	_tab = "journal"
	_selected = sp_id
	# A fresh catch may live outside the open ground: open its own chapter.
	if sp_id != "" and not page_order().has(sp_id):
		var sp := sim.species_db.get_by_id(sp_id)
		var homes := sim.species_db.grounds_for(sp)
		_ground_filter = "legends" if SpeciesDB.is_legendary(sp) else (str(homes[0]) if not homes.is_empty() else "")
	refresh()
	_turn_page(from)


func back_to_journal() -> void:
	select_species("")


func select_perk(perk_id: String) -> void:
	_perk = perk_id
	_confirm_respec = false
	refresh()


func get_detail_turntable() -> Node3D:
	return _turntable


func prewarm() -> void:
	if sim != null and _ground_filter == "" and _selected == "" and _tab == "journal":
		_ground_filter = _default_ground_filter()
	super.prewarm()


func _state_signature() -> String:
	if sim == null:
		return ""
	return "|".join(PackedStringArray([
		_tab, _selected, _ground_filter, _card_filter, str(_list_page), _perk, "1" if _confirm_respec else "0",
		str(sim.company.owner_xp), str(sim.angler.ranks), str(sim.angler.respec_count),
		str(sim.inventory.to_dict()), str(sim.grounds), str(sim.story.active_chapter),
		str(sim.company.active_title), str(sim.company.titles),
		str(sim.aquarium.trophies.size()) if sim.aquarium != null else "",
		"1" if panel_colorblind() else "0", panel_locale(),
	]))


## The rebuild frees the focused button; the one with the same name takes over.
func refresh() -> void:
	var held := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var held_name := str(held.name) if held != null and held.has_focus(true) and content.is_ancestor_of(held) else ""
	super.refresh()
	if held_name == "":
		return
	var same := content.find_child(held_name, true, false) as Button
	if same != null and not same.disabled:
		same.grab_focus()


func _build(_box: VBoxContainer) -> void:
	if _lure_names.is_empty():
		_lure_names = _load_lure_names()
	_turntable = null
	_fish_view = null
	_turntable_dragging = false
	for id: String in _tabs:
		(_tabs[id] as PaperKit.IndexTab).active = id == _tab
	_place_tabs()
	_spread = Control.new()
	_spread.name = "Spread"
	_spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_spread.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_spread)
	_left = _page("LeftPage", LEFT_X)
	_right = _page("RightPage", RIGHT_X)
	if _tab == "angler":
		_build_angler()
	elif _selected == "":
		_build_contents()
	else:
		_build_fish()


func _page(page_name: String, x: float) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = page_name
	page.add_theme_constant_override("separation", 0)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.position = Vector2(x, PAGE_TOP)
	page.size = Vector2(PAGE_W, PAGE_H)
	_spread.add_child(page)
	return page


# --- The book itself ---

## Takes the plain panel away: only the book, its tabs and the close button are left.
func _bind_book() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var old := get_child(0)
	for node: Control in [_title_lbl, _close_btn, scroll_box]:
		node.get_parent().remove_child(node)
	remove_child(old)
	old.queue_free()

	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var book := LogbookArt.Book.new()
	book.name = "Book"
	holder.add_child(book)
	# A fixed size, in the middle when the window is taller. It reaches a little over
	# the drawer: up to the top bar and down to the dock.
	book.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	book.offset_left = -4.0
	book.offset_right = -4.0 + LogbookArt.SIZE.x
	book.offset_top = -LogbookArt.SIZE.y * 0.5 + 5.0
	book.offset_bottom = LogbookArt.SIZE.y * 0.5 + 5.0

	scroll_box.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	book.add_child(scroll_box)
	_title_lbl.visible = false # the name stands on the page
	book.add_child(_title_lbl)
	_sheet = LogbookArt.TurningPage.new()
	_sheet.visible = false
	book.add_child(_sheet)

	for spec: Array in [["journal", "Fish", "#2F6F86", "JournalTab", "Fish you have caught and where to find the rest (J)"],
			["angler", "Angler", "#A93A28", "AnglerTab", "Angler level and perks (P)"]]:
		var tab := PaperKit.IndexTab.new()
		tab.name = str(spec[3])
		tab.label = str(spec[1])
		tab.color = Color(str(spec[2]))
		tab.tooltip_text = str(spec[4])
		tab.depth = 40.0
		tab.pressed.connect(show_journal if spec[0] == "journal" else show_angler)
		book.add_child(tab)
		_tabs[str(spec[0])] = tab

	_close_btn.theme_type_variation = &"HarborCloseButton"
	_close_btn.icon = HudIcons.get_icon("close", HarborKit.INK_DARK)
	_close_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_close_btn.position = Vector2(LogbookArt.SIZE.x - 34.0, -6.0)
	_close_btn.custom_minimum_size = Vector2(38, 36)
	book.add_child(_close_btn)


func _place_tabs() -> void:
	# "Fish" on the dock is what you do; here it is the animals, another word elsewhere.
	(_tabs["journal"] as PaperKit.IndexTab).label = "Fish" if Loc.is_source() else Loc.t("Fish (the animals)")
	var y := 66.0
	for id: String in ["journal", "angler"]:
		var tab := _tabs[id] as PaperKit.IndexTab
		tab.position = Vector2(LogbookArt.SIZE.x - 13.0, y)
		tab.size = Vector2(tab.depth, maxf(88.0, tab.length()))
		y += tab.size.y + 12.0


# --- Turning pages ---

## Where the open spread stands in the book: contents, then the fish, then the angler.
func _place() -> int:
	if _tab == "angler":
		return 1000
	return _list_page if _selected == "" else 100 + page_order().find(_selected)


## A page swings over and the new spread appears under it.
func _turn_page(from: int) -> void:
	if not visible or _place() == from or HudMotion.is_reduced(self):
		return
	if _turn != null and _turn.is_valid():
		_turn.kill()
	_sheet.forward = _place() > from
	_sheet.turn = 0.0
	_sheet.visible = true
	var first := _right if _sheet.forward else _left
	var second := _left if _sheet.forward else _right
	first.modulate.a = 0.0
	second.modulate.a = 0.0
	_turn = create_tween().set_parallel(true)
	_turn.tween_property(_sheet, "turn", 1.0, TURN_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_turn.tween_property(first, "modulate:a", 1.0, TURN_TIME * 0.5)
	_turn.tween_property(second, "modulate:a", 1.0, TURN_TIME * 0.4).set_delay(TURN_TIME * 0.8)
	_turn.chain().tween_callback(func() -> void: _sheet.visible = false)


## Left and Right turn the fish pages, Backspace returns to the contents.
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


func _turn_list(step: int) -> void:
	var from := _place()
	_list_page += step
	refresh()
	_turn_page(from)


func _corner(node_name: String, label: String, back: bool, tip: String, action: Callable) -> void:
	var corner := LogbookArt.PageCorner.new(label, back)
	corner.name = node_name
	corner.tooltip_text = tip
	corner.pressed.connect(action)
	_spread.add_child(corner)


## The name of a fish on a page corner; "?" while it is missing.
func _corner_name(sp_id: String) -> String:
	return str(sim.species_db.get_by_id(sp_id).get("name", "")) if _caught(sp_id) > 0 else "?"


# --- Contents ---

func _build_contents() -> void:
	var all_species := sim.species_db.all_species()
	var found := 0
	var legends := [0, 0]
	for sp in all_species:
		var got := int(_caught(str(sp["id"])) > 0)
		found += got
		if SpeciesDB.is_legendary(sp):
			legends[0] += got
			legends[1] += 1
	_left.add_child(PaperKit.title("Logbook", 28))
	_left.add_child(PaperKit.hand(Loc.f("%d of %d fish found. Fill a ground to earn its reward.", [found, all_species.size()]), 20, HarborKit.INK_DARK))
	_left.add_child(_gap(9.0))
	var index := VBoxContainer.new()
	index.name = "GroundIndex"
	index.add_theme_constant_override("separation", 0)
	_left.add_child(index)
	for ground in sim.grounds:
		var gid := str(ground.get("id", ""))
		var progress := sim.journal_progress(gid)
		index.add_child(_index_line(str(ground.get("name", gid)), gid, int(progress["discovered"]), int(progress["total"]), bool(ground.get("available", false))))
	index.add_child(_index_line("Legends", "legends", int(legends[0]), int(legends[1]), true))
	index.add_child(PaperKit.rule(HarborKit.INK_DARK, 2.0))
	index.add_child(_gap(3.0))
	index.add_child(_index_line("All fish", "", found, all_species.size(), true))
	var title := str(sim.company.active_title)
	if title == "" and not sim.company.titles.is_empty():
		title = str(sim.company.titles[0])
	if title != "":
		var mine := PaperKit.hand(Loc.f("Your title: %s", title), 20, HarborKit.INK_DARK)
		mine.name = "ActiveTitle"
		_spread.add_child(mine)
		mine.position = Vector2(LEFT_X, 547.0) if _list_page == 0 else Vector2(LEFT_X + 200.0, 547.0)
	_build_fish_list()


func _index_line(text: String, filter_id: String, found: int, total: int, available: bool) -> MarginContainer:
	var chosen := _ground_filter == filter_id
	var ink := HarborKit.INK_DARK if available else LogbookArt.FAINT
	var line := MarginContainer.new()
	line.custom_minimum_size.y = 32.0
	if chosen:
		var marker := PaperKit.Highlighter.new()
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(marker)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(row)
	row.add_child(_gap(0.0))
	if not available:
		row.add_child(make_icon_rect("lock", ink, 14.0))
	row.add_child(PaperKit.bold(text, 16, HarborKit.INK_DARK if chosen else ink))
	var complete := total > 0 and found >= total
	row.add_child(LogbookArt.FoundDots.new(found, total if filter_id != "" else 0, ink))
	if complete:
		row.add_child(make_icon_rect("tick", _good(), 14.0))
	var count := PaperKit.bold(Loc.f("%d of %d", [found, total]), 16, HarborKit.INK_DARK if chosen else ink)
	count.custom_minimum_size.x = 48.0 if not complete else 0.0
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(count)
	row.add_child(_gap(0.0, 18.0))
	if chosen:
		var corner := MarginContainer.new()
		corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		corner.size_flags_horizontal = Control.SIZE_SHRINK_END
		corner.add_child(HarborKit.make_tick_badge(19.0))
		line.add_child(corner)
	var hit := _hit_button()
	hit.name = "Ground_%s" % (filter_id if filter_id != "" else "all")
	hit.tooltip_text = Loc.f("Show %s", text)
	hit.pressed.connect(func() -> void:
		_ground_filter = filter_id
		_list_page = 0
		refresh())
	line.add_child(hit)
	return line


## The right page: the fish of the open ground, straight on the paper.
func _build_fish_list() -> void:
	var ground := _ground(_ground_filter)
	var available := ground.is_empty() or bool(ground.get("available", false))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	_right.add_child(head)
	if not available:
		head.add_child(make_icon_rect("lock", HarborKit.INK_DARK, 20.0))
	var name_lbl := HarborKit.make_fitted_label(_filter_name(), HarborKit.font_alfa(), 28, HarborKit.INK_DARK, 270.0 if available else 218.0, 16)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_lbl)
	for spec: Array in [["All", "all"], ["Caught", "caught"], ["Missing", "missing"]]:
		head.add_child(_filter_link(str(spec[0]), str(spec[1])))

	var shown: Array[Dictionary] = []
	for sp_id in page_order():
		if _card_filter == "all" or (_card_filter == "caught") == (available and _caught(sp_id) > 0):
			shown.append(sim.species_db.get_by_id(sp_id))
	var wide := _ground_filter == ""
	var pages := maxi(1, ceili(shown.size() / float(ALL_PER_PAGE))) if wide else 1
	_list_page = clampi(_list_page, 0, pages - 1)
	if wide:
		shown = shown.slice(_list_page * ALL_PER_PAGE, (_list_page + 1) * ALL_PER_PAGE)
	var grid := GridContainer.new()
	grid.name = "JournalGridScroll" # the name from when this list was scrolled
	grid.columns = 4 if wide else 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 2)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right.add_child(_gap(6.0))
	_right.add_child(grid)
	for sp in shown:
		grid.add_child(_fish_cell(sp, available, wide))
	if shown.is_empty():
		grid.add_child(PaperKit.hand("No fish here.", 20, LogbookArt.FAINT))
	_right.add_child(PaperKit.rule(HarborKit.INK_DARK, 2.0))
	_right.add_child(_gap(6.0))
	_build_set_reward(ground)

	if _list_page > 0:
		_corner("PrevPage", Loc.f("Page %d", _list_page), true, "Previous page", _turn_list.bind(-1))
	var order := page_order()
	if _list_page < pages - 1:
		_corner("NextPage", Loc.f("Page %d", _list_page + 2), false, "Next page", _turn_list.bind(1))
	elif not order.is_empty():
		_corner("NextPage", _corner_name(order[0]), false, "Next page", select_species.bind(order[0]))


func _filter_link(text: String, filter_id: String) -> Button:
	var link := _text_link("CardFilter%s" % filter_id.capitalize(), text, func() -> void:
		_card_filter = filter_id
		_list_page = 0
		refresh())
	link.toggle_mode = true
	link.button_pressed = _card_filter == filter_id
	return link


## Words to click on, underlined in red pen when chosen.
func _text_link(node_name: String, text: String, action: Callable) -> Button:
	var link := Button.new()
	link.name = node_name
	link.text = text
	link.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	link.add_theme_font_override("font", HarborKit.font_heading())
	link.add_theme_font_size_override("font_size", 14)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		link.add_theme_stylebox_override(state, get_cached_style("link|" + state, func() -> StyleBox:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(1, 1, 1, 0)
			sb.border_color = LogbookArt.PEN_RED if state.contains("pressed") else (LogbookArt.FAINT if state == "hover" else Color(1, 1, 1, 0))
			sb.border_width_bottom = 3
			sb.content_margin_left = 0.0
			sb.content_margin_right = 0.0
			sb.content_margin_bottom = 4.0
			return sb))
	link.add_theme_stylebox_override("focus", HarborKit.focus_style(4.0))
	for state: String in ["font_color", "font_hover_color", "font_focus_color"]:
		link.add_theme_color_override(state, LogbookArt.FAINT)
	for state: String in ["font_pressed_color", "font_hover_pressed_color"]:
		link.add_theme_color_override(state, HarborKit.INK_DARK)
	link.pressed.connect(action)
	return link


func _fish_cell(sp: Dictionary, available: bool, small: bool) -> MarginContainer:
	var sp_id := str(sp["id"])
	var known := available and _caught(sp_id) > 0
	var width := (PAGE_W - 18.0) / 4.0 if small else (PAGE_W - 12.0) / 3.0
	var hint := _hint(sp, available)
	var cell := MarginContainer.new()
	cell.custom_minimum_size.x = width
	cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -2)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(col)
	col.add_child(LogbookArt.FishDrawing.new(_picture(sp_id), 104.0 if small else 136.0, 60.0 if small else 94.0, not known))
	var name_lbl := HarborKit.make_fitted_label(str(sp["name"]) if known else "?", HarborKit.font_hand(), 20 if small else 24, HarborKit.INK_DARK, width - 4.0, 14)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(name_lbl)
	if known:
		var best := float((sim.inventory.species_records.get(sp_id, {}) as Dictionary).get("weight_kg", 0.0))
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 4)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(row)
		if best > 0.0:
			row.add_child(make_icon_rect("star", Color(0, 0, 0, 0), 14.0))
		row.add_child(PaperKit.body(Loc.f("%.2f kg" if small else "Best %.2f kg", best) if best > 0.0 else _times(_caught(sp_id)), 14, LogbookArt.FAINT))
	else:
		var lbl := PaperKit.hand(hint, 14 if small else 16, LogbookArt.FAINT, true)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.max_lines_visible = 2 if small else 3
		lbl.custom_minimum_size.y = 31.0 if small else 50.0
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
		lbl.add_theme_constant_override("line_spacing", -4)
		col.add_child(lbl)
	var hit := _hit_button()
	hit.name = "Fish_%s" % sp_id
	hit.tooltip_text = str(sp["name"]) if known else hint
	hit.pressed.connect(select_species.bind(sp_id))
	cell.add_child(hit)
	return cell


func _build_set_reward(ground: Dictionary) -> void:
	if ground.is_empty():
		if _ground_filter == "legends":
			_right.add_child(PaperKit.hand("Six old stories. They are not part of any set.", 20, HarborKit.INK_DARK))
		else:
			var full := sim.grounds.filter(func(g: Dictionary) -> bool: return bool(sim.journal_progress(str(g["id"]))["complete"])).size()
			_right.add_child(PaperKit.hand(Loc.f("%d of %d grounds complete", [full, sim.grounds.size()]), 20, HarborKit.INK_DARK))
		return
	var progress := sim.journal_progress(str(ground["id"]))
	var prize: Dictionary = ground.get("journal", {})
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	_right.add_child(head)
	if bool(progress["complete"]):
		head.add_child(make_icon_rect("tick", _good(), 16.0))
		head.add_child(PaperKit.bold("Complete! You earned", 16, _good()))
	else:
		head.add_child(PaperKit.bold(Loc.f("Find all %d to earn", int(progress["total"])), 16))
	var row := HBoxContainer.new()
	row.name = "SetReward"
	row.add_theme_constant_override("separation", 16)
	_right.add_child(row)
	row.add_child(PaperKit.hand(Loc.f("\"%s\" title", str(prize.get("title", ""))), 20, HarborKit.INK_DARK))
	_prize(row, "book", str(int(prize.get("know_how", 0))), "Know-how")
	if float(prize.get("reputation", 0.0)) > 0.0:
		_prize(row, "star", "+%.2f" % sim.company.reputation_for(float(prize["reputation"])), "Reputation")
	if str(prize.get("lure", "")) != "":
		_prize(row, "bait", _lure_name(str(prize["lure"])), "A lure for your tackle box")


func _prize(row: HBoxContainer, icon: String, text: String, tip: String) -> void:
	var item := HBoxContainer.new()
	item.add_theme_constant_override("separation", 6)
	item.tooltip_text = tip
	item.mouse_filter = Control.MOUSE_FILTER_PASS
	item.add_child(make_icon_rect(icon, Color(0, 0, 0, 0), 15.0))
	item.add_child(PaperKit.bold(text, 14))
	row.add_child(item)


# --- A fish ---

func _build_fish() -> void:
	var sp := sim.species_db.get_by_id(_selected)
	if sp.is_empty():
		_left.add_child(PaperKit.hand("This page is missing from the catalogue.", 20))
		_corner("BackToJournal", "Contents", true, "Back to the contents (Backspace)", back_to_journal)
		return
	var page := sim.journal_entry(_selected)
	var known := int(page["caught"]) > 0
	_build_portrait(sp, page, known)
	_build_field_notes(sp, page, known)

	var order := page_order()
	var at := order.find(_selected)
	if at > 0:
		_corner("PrevPage", _corner_name(order[at - 1]), true, "Previous page (Left arrow)", turn_to.bind(-1))
		var link := _text_link("BackToJournal", "Contents", back_to_journal)
		link.tooltip_text = "Back to the contents (Backspace)"
		_spread.add_child(link)
		link.position = Vector2(LEFT_X + 232.0, 546.0)
	else:
		_corner("BackToJournal", "Contents", true, "Back to the contents (Backspace)", back_to_journal)
	if at < order.size() - 1:
		_corner("NextPage", _corner_name(order[at + 1]), false, "Next page (Right arrow)", turn_to.bind(1))
	var number := PaperKit.hand(Loc.f("Page %d of %d", [at + 1, order.size()]), 20, LogbookArt.FAINT)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_spread.add_child(number)
	number.position = Vector2(LEFT_X + 340.0, 546.0)
	number.size = Vector2(160.0, 26.0)


## Left page: the fish in watercolor, its name, your best one and Solveig's words.
func _build_portrait(sp: Dictionary, page: Dictionary, known: bool) -> void:
	var record: Dictionary = sim.inventory.species_records.get(_selected, {})
	var length := float(record.get("length_cm", 0.0))
	var plate := LogbookArt.FishPlate.new(str(sp.get("depth_band", "shallow")), known, Loc.f("%.1f cm", length) if length > 0.0 else "? cm")
	plate.name = "FishPlate"
	plate.custom_minimum_size = Vector2(PAGE_W, 296.0)
	_left.add_child(plate)
	if known:
		_add_turntable(plate, sp)
	else:
		var shadow := LogbookArt.FishDrawing.new(_picture(_selected), 330.0, 0.0, true)
		plate.add_child(shadow)
		shadow.position = Vector2(0.0, 8.0)
		shadow.size = Vector2(PAGE_W, 256.0)
	var status := _status_text(sp, known)
	var stamp := LogbookArt.stamp(status, _status_color(status))
	plate.add_child(stamp)
	stamp.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 4)
	if bool(page["first"]) and not _celebrated.has(_selected):
		_celebrated[_selected] = true
		_add_new_page(plate, sp)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 4)
	_left.add_child(name_row)
	var name_lbl := HarborKit.make_fitted_label(str(sp.get("name", _selected)) if known else "???", HarborKit.font_alfa(), 28, HarborKit.INK_DARK, 300.0, 24)
	name_lbl.name = "SpeciesName"
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(name_lbl)
	var rarity := SpeciesDB.rarity_of(sp)
	name_row.add_child(PaperKit.bold(str(SpeciesDB.RARITY_LABEL.get(rarity, "Common")), 16))
	var star_color := (SpeciesDB.RARITY_COLOR.get(rarity, HarborKit.INK_DARK) as Color).darkened(0.18)
	for _i in int(SpeciesDB.RARITY_STARS.get(rarity, 1)):
		name_row.add_child(make_icon_rect("star", star_color, 17.0))

	var facts := HBoxContainer.new()
	facts.name = "FishFacts"
	facts.add_theme_constant_override("separation", 8)
	_left.add_child(facts)
	if not known:
		facts.add_child(PaperKit.body("No record yet. Catch one to fill this page.", 14))
	else:
		var weight := float(record.get("weight_kg", 0.0))
		if weight > 0.0:
			facts.add_child(make_icon_rect("star", Color(0, 0, 0, 0), 17.0))
			facts.add_child(PaperKit.bold(Loc.f("Best catch %.2f kg", weight), 16))
			facts.add_child(_gap(0.0, 12.0))
		facts.add_child(PaperKit.bold(_times(int(page["caught"])), 16))
		if sim.aquarium != null and sim.aquarium.trophies.any(func(t: Dictionary) -> bool: return str(t.get("species_id", "")) == _selected):
			facts.add_child(_gap(0.0, 12.0))
			facts.add_child(make_icon_rect("trophy", Color(0, 0, 0, 0), 17.0))
			facts.add_child(PaperKit.bold("On the Trophy Wall", 16))
	_left.add_child(_gap(10.0))
	_build_note(sp, known)


func _build_note(sp: Dictionary, known: bool) -> void:
	var legendary := SpeciesDB.is_legendary(sp)
	var hint := str(sp.get("hint", ""))
	if known and str(sp.get("flavor", "")) != "":
		var note := PaperKit.hand(str(sp["flavor"]), 20 if legendary else 24, PaperKit.PEN_BLUE, true)
		note.name = "SolveigNote"
		_left.add_child(note)
	elif not known and not legendary and hint != "":
		var clue := PaperKit.hand(hint, 24, PaperKit.PEN_BLUE, true)
		clue.name = "SolveigNote"
		_left.add_child(clue)
	if legendary:
		var tale := sim.story.get_legend(_selected) if sim.story != null else {}
		var when := str(tale.get("condition_summary", ""))
		var text := str(tale.get("clue", hint))
		_left.add_child(PaperKit.bold("Solveig's clue", 14))
		var clue := PaperKit.hand(Loc.f("%s (%s)", [text, when]) if when != "" else text, 20, PaperKit.PEN_BLUE, true)
		clue.name = "LegendClue"
		clue.add_theme_constant_override("line_spacing", -3)
		_left.add_child(clue)
	var sign_lbl := PaperKit.hand("Solveig", 20 if legendary else 24, PaperKit.PEN_BLUE)
	sign_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_left.add_child(sign_lbl)


## Right page: where, when and how to catch it, and the colors seen.
func _build_field_notes(sp: Dictionary, page: Dictionary, known: bool) -> void:
	_right.add_child(PaperKit.title("Where and when", 28))
	_right.add_child(PaperKit.rule(HarborKit.INK_DARK, 2.0))
	_right.add_child(_gap(6.0))
	var ground_row := _fact_row("Ground")
	var places := HarborKit.make_fitted_label(_ground_names(sp), HarborKit.font_hand(), 24, HarborKit.INK_DARK, PAGE_W - 92.0, 16)
	places.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ground_row.add_child(places)
	var tod := str(sp.get("time_of_day", "any"))
	for spec: Array in [["Season", ["spring", "summer", "autumn", "winter"], sp.get("seasons", [])], ["Time", ["dawn", "day", "dusk", "night"], [] if tod == "any" else [tod]]]:
		var row := _fact_row(str(spec[0]))
		row.name = "Strip%s" % spec[0]
		for option: String in spec[1]:
			# The caption says "Musim" already, so "Musim Semi" is just "Semi".
			var word := Loc.t(option.capitalize()).trim_prefix(Loc.t(str(spec[0])) + " ")
			row.add_child(LogbookArt.PenWord.new(word, (spec[2] as Array).is_empty() or (spec[2] as Array).has(option)))
	_right.add_child(_gap(8.0))

	var how := HBoxContainer.new()
	how.add_theme_constant_override("separation", 24)
	_right.add_child(how)
	var band := str(sp.get("depth_band", "shallow"))
	var water := VBoxContainer.new()
	water.custom_minimum_size.x = 158.0
	how.add_child(water)
	water.add_child(PaperKit.bold({"shallow": "Depth: shallow water", "mid": "Depth: mid water", "deep": "Depth: deep water"}.get(band, "Depth: shallow water"), 14, LogbookArt.FAINT))
	var cut := LogbookArt.DepthDrawing.new(band, SpeciesDB.is_pot_only(sp))
	cut.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	water.add_child(cut)
	var tackle := VBoxContainer.new()
	tackle.name = "HowToCatch"
	tackle.add_theme_constant_override("separation", 0)
	tackle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	how.add_child(tackle)
	if SpeciesDB.is_pot_only(sp):
		tackle.add_child(PaperKit.bold("Caught with", 14, LogbookArt.FAINT))
		tackle.add_child(_tackle_line("res://assets/gear/pot.png", "Baited pots"))
		tackle.add_child(PaperKit.body("Set them from the Sea Chart (M).", 14, HarborKit.INK_DARK, true))
	else:
		tackle.add_child(PaperKit.bold("Best lure", 14, LogbookArt.FAINT))
		if known:
			var lure := _best_lure(sp, page)
			tackle.add_child(_tackle_line("res://assets/gear/lure_%s.png" % lure, _lure_name(lure) if lure != "" else "No favourite."))
		else:
			tackle.add_child(_unknown())
	tackle.add_child(_gap(7.0))
	var weather := _liked_weather(_selected)
	if not known or weather != "":
		tackle.add_child(PaperKit.bold("Best weather", 14, LogbookArt.FAINT))
		tackle.add_child(PaperKit.hand(weather, 24, HarborKit.INK_DARK, true) if known else _unknown())
	_right.add_child(_gap(18.0))
	_build_colors(page)


func _fact_row(caption: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.custom_minimum_size.y = 40.0
	_right.add_child(row)
	var lbl := PaperKit.bold(caption, 14, LogbookArt.FAINT)
	lbl.custom_minimum_size.x = 80.0
	row.add_child(lbl)
	return row


func _tackle_line(picture: String, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	if ResourceLoader.exists(picture):
		row.add_child(HarborKit.make_picture(load(picture) as Texture2D, Vector2(92, 52)))
	else:
		row.add_child(make_icon_rect("bait", Color(0, 0, 0, 0), 34.0))
	var lbl := PaperKit.hand(text, 24, HarborKit.INK_DARK, true)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl)
	return row


func _unknown() -> Label:
	var lbl := PaperKit.hand("Catch one to find out", 20, LogbookArt.FAINT, true)
	lbl.custom_minimum_size.y = 34.0
	return lbl


func _build_colors(page: Dictionary) -> void:
	_right.add_child(PaperKit.rule(HarborKit.INK_DARK, 2.0))
	_right.add_child(_gap(5.0))
	_right.add_child(PaperKit.bold("Colors seen", 16))
	var row := HBoxContainer.new()
	row.name = "ColorsSeen"
	_right.add_child(row)
	var morphs: Dictionary = page.get("morphs", {})
	for morph in MORPHS:
		var count := int(morphs.get(morph, 0))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.tooltip_text = Loc.f("%s: seen %d times", [morph.capitalize(), count]) if count > 0 else Loc.f("%s: not seen yet", morph.capitalize())
		row.add_child(col)
		col.add_child(LogbookArt.FishDrawing.new(_picture(_selected, morph), 92.0, 62.0, count == 0))
		var lbl := PaperKit.hand(Loc.f("%s %d", [morph.capitalize(), count]) if count > 0 else "?", 16, HarborKit.INK_DARK)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(lbl)


func _add_new_page(plate: Control, sp: Dictionary) -> void:
	var ribbon := LogbookArt.stamp(Loc.f("New page: %s", str(sp.get("name", "Fish"))), LogbookArt.PEN_RED, 16)
	ribbon.name = "NewPage"
	ribbon.rotation_degrees = -3.0
	plate.add_child(ribbon)
	ribbon.position = Vector2(2.0, 12.0)
	if visible and not HudMotion.is_reduced(self):
		ribbon.scale = Vector2(1.5, 1.5)
		ribbon.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(ribbon, "scale", Vector2.ONE, 0.3)


## The 3D fish rests side-on like a drawing. It turns while it is dragged and swings
## back after. It is drawn again only while it moves.
func _add_turntable(plate: Control, sp: Dictionary) -> void:
	var view := SubViewportContainer.new()
	view.name = "FishCardTurntable"
	view.stretch = true
	view.tooltip_text = "Drag to turn the fish"
	view.mouse_default_cursor_shape = Control.CURSOR_DRAG
	plate.add_child(view)
	view.position = Vector2(14.0, 14.0)
	view.size = Vector2(PAGE_W - 28.0, 240.0)
	view.gui_input.connect(_on_fish_input)
	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	var settings := get_node_or_null("/root/Settings")
	sv.msaa_3d = settings.call("get_viewport_msaa") as Viewport.MSAA if settings != null and settings.has_method("get_viewport_msaa") else Viewport.MSAA_2X
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	sv.size_changed.connect(_redraw_fish)
	view.add_child(sv)
	_fish_view = sv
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
	# A crab is as wide as it is long and a flatfish lies flat: look down at them.
	var body := str(sp.get("body", ""))
	cam.look_at_from_position(Vector3(0.0, 1.02, 1.66) if body in ["crab", "flat"] else Vector3(0.0, 0.05, 1.45), Vector3.ZERO, Vector3.UP)
	sv.add_child(cam)
	for spec: Array in [[Vector3(-35, 28, 0), Color(1.0, 0.97, 0.92), 1.40], [Vector3(18, -140, 0), Color(0.78, 0.88, 1.0), 0.58], [Vector3(-12, 165, 0), Color(0.90, 0.96, 1.0), 0.48]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = spec[0]
		light.light_color = spec[1]
		light.light_energy = spec[2]
		sv.add_child(light)
	_turntable = Node3D.new()
	_turntable.name = "TurntablePivot"
	sv.add_child(_turntable)
	var mi := MeshInstance3D.new()
	mi.mesh = FishMeshBuilder.mesh_for(sp, "normal")
	mi.material_override = FishMaterials.surface_material(sp, "normal")
	var aabb := mi.mesh.get_aabb() if mi.mesh != null else AABB(Vector3(-0.5, -0.2, -0.2), Vector3(1.0, 0.4, 0.4))
	# The plate is wide: fit long fish by length and tall ones by height.
	var fit := minf(1.22 / maxf(0.25, maxf(aabb.size.x, aabb.size.z)), 0.56 / maxf(0.1, aabb.size.y))
	mi.scale = Vector3.ONE * fit
	mi.position = -aabb.get_center() * fit
	_turntable.add_child(mi)


func _on_fish_input(event: InputEvent) -> void:
	if _turntable == null:
		return
	var press := event as InputEventMouseButton
	if press != null and press.button_index == MOUSE_BUTTON_LEFT:
		_turntable_dragging = press.pressed
		if _settle != null and _settle.is_valid():
			_settle.kill()
		if not press.pressed:
			_settle_fish()
	var move := event as InputEventMouseMotion
	if move != null and _turntable_dragging:
		_pose_fish(_turntable.rotation.y + move.relative.x * 0.012)


## Swings back side-on the short way round.
func _settle_fish() -> void:
	var from := wrapf(_turntable.rotation.y, -PI, PI)
	if HudMotion.is_reduced(self):
		_pose_fish(0.0)
		return
	_settle = _turntable.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_settle.tween_method(_pose_fish, from, 0.0, SETTLE_TIME)


func _pose_fish(angle: float) -> void:
	_turntable.rotation.y = angle
	_redraw_fish()


func _redraw_fish() -> void:
	if _fish_view != null and is_instance_valid(_fish_view):
		_fish_view.render_target_update_mode = SubViewport.UPDATE_ONCE


# --- Angler ---

func _build_angler() -> void:
	var angler := sim.angler
	if not angler.perks_by_id.has(_perk):
		_perk = _first_perk()
	for page: VBoxContainer in [_left, _right]:
		page.position.y = PAGE_TOP - 6.0
		page.size.y = 560.0
	_build_level()
	for i in SimAngler.BRANCHES.size():
		_build_branch(_left if i < 2 else _right, SimAngler.BRANCHES[i])
	_right.add_child(_gap(3.0))
	_right.add_child(PaperKit.rule(HarborKit.INK_DARK, 2.0))
	_right.add_child(_gap(3.0))
	_build_perk_choice()


## The first perk that can be learned, else the first one still missing.
func _first_perk() -> String:
	for open: bool in [true, false]:
		for perk in sim.angler.perks:
			var id := str(perk["id"])
			if sim.angler.can_buy(id) if open else sim.angler.perk_rank(id) == 0:
				return id
	return str(sim.angler.perks[0]["id"])


func _build_level() -> void:
	var angler := sim.angler
	var level := angler.level()
	var top := level >= SimAngler.MAX_LEVEL
	var span := maxi(1, SimAngler.xp_for_level(level + 1) - SimAngler.xp_for_level(level))
	var row := HBoxContainer.new()
	row.name = "AnglerLevel"
	row.add_theme_constant_override("separation", 16)
	_left.add_child(row)
	var ring := LogbookArt.LevelRing.new()
	row.add_child(ring)
	var inside := VBoxContainer.new()
	inside.add_theme_constant_override("separation", -7)
	inside.alignment = BoxContainer.ALIGNMENT_CENTER
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.add_child(inside)
	for lbl: Label in [PaperKit.title(str(level), 28), PaperKit.bold("Level", 12)]:
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		inside.add_child(lbl)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var title := PaperKit.title("Angler", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var points := angler.perk_points()
	head.add_child(PaperKit.bold("1 point to spend" if points == 1 else Loc.f("%d points to spend", points), 16))
	col.add_child(PaperKit.progress(1.0 if top else float(angler.xp_in_level()), 1.0 if top else float(span), 12.0))
	col.add_child(PaperKit.body("This is the highest level." if top else Loc.f("%d of %d XP to level %d", [angler.xp_in_level(), span, level + 1]), 14))


func _build_branch(page: VBoxContainer, branch: String) -> void:
	var perks := sim.angler.perks.filter(func(p: Dictionary) -> bool: return str(p.get("branch", "")) == branch)
	var learned := perks.filter(func(p: Dictionary) -> bool: return sim.angler.perk_rank(str(p["id"])) > 0).size()
	var head := HBoxContainer.new()
	page.add_child(head)
	var title := PaperKit.title(branch.capitalize(), 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(PaperKit.body(Loc.f("%d of %d learned", [learned, perks.size()]), 14))
	page.add_child(PaperKit.rule(HarborKit.INK_DARK, 2.0))
	page.add_child(_gap(1.0))
	for perk: Dictionary in perks:
		page.add_child(_perk_row(perk))
	page.add_child(_gap(3.0))


func _perk_row(perk: Dictionary) -> MarginContainer:
	var id := str(perk["id"])
	var chosen := id == _perk
	var state := _perk_state(perk)
	var row := MarginContainer.new()
	row.name = "Perk_%s" % id
	row.custom_minimum_size.y = 37.5
	var depth := _perk_depth(perk)
	if chosen:
		var inset := MarginContainer.new()
		inset.add_theme_constant_override("margin_left", int(LogbookArt.PerkBox.STEP * depth))
		inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var marker := PaperKit.Highlighter.new()
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inset.add_child(marker)
		row.add_child(inset)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 4)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	line.add_child(LogbookArt.PerkBox.new(state, depth))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -4)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(words)
	var ink := LogbookArt.FAINT if state == LogbookArt.PerkBox.State.LOCKED and not chosen else HarborKit.INK_DARK
	words.add_child(PaperKit.bold(str(perk["name"]), 14, ink))
	words.add_child(PaperKit.body(str(perk.get("short", perk["description"])), 14, ink))
	if chosen:
		var corner := MarginContainer.new()
		corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		corner.size_flags_horizontal = Control.SIZE_SHRINK_END
		corner.add_child(HarborKit.make_tick_badge(19.0))
		row.add_child(corner)
	var hit := _hit_button()
	hit.name = "PerkPick_%s" % id
	hit.tooltip_text = str(perk["description"])
	hit.pressed.connect(select_perk.bind(id))
	row.add_child(hit)
	return row


func _perk_depth(perk: Dictionary) -> int:
	var depth := 0
	var needs := str(perk.get("requires", ""))
	while needs != "" and depth < 4:
		depth += 1
		needs = str((sim.angler.perks_by_id.get(needs, {}) as Dictionary).get("requires", ""))
	return depth


func _perk_state(perk: Dictionary) -> LogbookArt.PerkBox.State:
	var needs := str(perk.get("requires", ""))
	if sim.angler.perk_rank(str(perk["id"])) > 0:
		return LogbookArt.PerkBox.State.LEARNED
	return LogbookArt.PerkBox.State.OPEN if needs == "" or sim.angler.perk_rank(needs) > 0 else LogbookArt.PerkBox.State.LOCKED


## The chosen perk with the only Learn button, and the way to start over.
func _build_perk_choice() -> void:
	var perk: Dictionary = sim.angler.perks_by_id[_perk]
	var learned := _perk_state(perk) == LogbookArt.PerkBox.State.LEARNED
	var row := HBoxContainer.new()
	row.name = "PerkChoice"
	row.add_theme_constant_override("separation", 16)
	_right.add_child(row)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(PaperKit.title(str(perk["name"]), 20))
	var about := PaperKit.body(str(perk["description"]), 14, HarborKit.INK_DARK, true)
	about.add_theme_constant_override("line_spacing", -2)
	words.add_child(about)
	words.add_child(_gap(3.0))
	var reset := HBoxContainer.new()
	reset.add_theme_constant_override("separation", 6)
	words.add_child(reset)
	var cost := sim.angler.respec_cost()
	var respec := _quiet_button("RespecButton", Loc.f("Confirm reset $%d", cost) if _confirm_respec else Loc.f("Reset perks $%d", cost), _on_respec)
	respec.disabled = sim.angler.spent_points() <= 0
	respec.tooltip_text = "Click again to get every point back." if _confirm_respec else ("Nothing to reset yet: no perk is learned." if respec.disabled else Loc.f("Get every perk point back for $%d.", cost))
	reset.add_child(respec)
	if _confirm_respec:
		reset.add_child(_quiet_button("RespecCancel", "Cancel", func() -> void:
			_confirm_respec = false
			refresh()))

	var act := VBoxContainer.new()
	act.add_theme_constant_override("separation", 4)
	act.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(act)
	if learned:
		var done := HBoxContainer.new()
		done.add_theme_constant_override("separation", 6)
		done.add_child(make_icon_rect("tick", _good(), 18.0))
		done.add_child(PaperKit.bold("Learned", 16, _good()))
		act.add_child(done)
		return
	var learn := Button.new()
	learn.name = "PerkBuy_%s" % _perk
	learn.theme_type_variation = &"HarborMainButton"
	learn.text = "Learn for 1 point"
	learn.disabled = not sim.angler.can_buy(_perk)
	learn.custom_minimum_size = Vector2(190, 42)
	learn.pressed.connect(_on_learn)
	act.add_child(learn)
	if learn.disabled:
		var why := PaperKit.bold(_perk_reason(perk), 14, HarborKit.INK_DARK, true)
		why.name = "PerkReason"
		why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		learn.tooltip_text = why.text
		act.add_child(why)


func _quiet_button(node_name: String, text: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.theme_type_variation = &"HarborButton"
	btn.text = text
	btn.add_theme_font_size_override("font_size", 14)
	HarborKit.compact_button(btn, 16.0, 2.0, 4.0)
	btn.pressed.connect(action)
	return btn


func _on_learn() -> void:
	var perk: Dictionary = sim.angler.perks_by_id[_perk]
	var res := sim.angler.buy_perk(_perk)
	hud.show_toast(Loc.f("Learned %s.", str(perk["name"])) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot learn")))
	refresh()
	# The Learn button is gone now: the keyboard goes on from the perk.
	if get_viewport().gui_get_focus_owner() == null or not (get_viewport().gui_get_focus_owner().name.begins_with("PerkBuy")):
		var pick := content.find_child("PerkPick_%s" % _perk, true, false) as Button
		if pick != null and is_open():
			pick.grab_focus()


func _perk_reason(perk: Dictionary) -> String:
	var needs := str(perk.get("requires", ""))
	if needs != "" and sim.angler.perk_rank(needs) <= 0:
		return Loc.f("Learn %s first", str((sim.angler.perks_by_id.get(needs, {}) as Dictionary).get("name", needs)))
	return "Fish to level up and earn a point"


func _on_respec() -> void:
	if not _confirm_respec:
		_confirm_respec = true
		refresh()
		return
	_confirm_respec = false
	var res := sim.angler.respec()
	hud.show_toast("Every perk point is back." if bool(res.get("ok", false)) else str(res.get("reason", "Cannot reset")))
	refresh()


# --- Small helpers ---

func _gap(height: float, width: float = 0.0) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(width, height)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


## An invisible button over a line or a drawing.
func _hit_button() -> Button:
	var hit := HarborKit.make_hit_button()
	hit.add_theme_stylebox_override("hover", get_cached_style("ink_hover", func() -> StyleBox:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.17, 0.43, 0.49, 0.13)
		sb.set_corner_radius_all(6)
		return sb))
	hit.add_theme_stylebox_override("focus", HarborKit.focus_style(0.0))
	return hit


func _good() -> Color:
	return Color("#1B5A96") if panel_colorblind() else HarborKit.SAFE_GREEN


func _caught(sp_id: String) -> int:
	return int(sim.journal_entry(sp_id)["caught"])


func _times(count: int) -> String:
	return "Caught once" if count == 1 else Loc.f("Caught %d times", count)


func _hint(sp: Dictionary, available: bool) -> String:
	return str(sp.get("hint", "")) if available else "Unlocks with the island chart."


func _picture(sp_id: String, morph: String = "normal") -> Texture2D:
	var path := "%s%s.png" % [CARD_DIR, sp_id if morph == "normal" else "%s_%s" % [sp_id, morph]]
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _ground(ground_id: String) -> Dictionary:
	for ground in sim.grounds:
		if str(ground.get("id", "")) == ground_id:
			return ground
	return {}


func _filter_name() -> String:
	if _ground_filter == "":
		return "All fish"
	return "Legends" if _ground_filter == "legends" else str(_ground(_ground_filter).get("name", ""))


func _load_lure_names() -> Dictionary:
	var names := {}
	for lure in FishingLure.load_all():
		names[str(lure.get("id", ""))] = str(lure.get("name", ""))
	return names


func _lure_name(lure_id: String) -> String:
	return str(_lure_names.get(lure_id, lure_id.replace("_", " ").capitalize()))


## The lure that caught the most of them, else one they like.
func _best_lure(sp: Dictionary, page: Dictionary) -> String:
	var lure_id := str(page.get("best_lure", ""))
	var likes: Array = sp.get("lure_likes", [])
	if lure_id == "" and not likes.is_empty():
		lure_id = str(likes[0])
	return "bait" if lure_id == "bait_rig" else lure_id # its name in old saves


func _liked_weather(species_id: String) -> String:
	if sim.weather == null:
		return ""
	var names: Array[String] = []
	for id: Variant in (sim.weather.species_likes.get(species_id, []) as Array).slice(0, 2):
		names.append(str(id).capitalize())
	return Loc.join(", ", names)


func _ground_names(sp: Dictionary) -> String:
	if (sp.get("grounds", []) as Array).size() >= 6:
		return "All Skarra waters"
	var names: Array[String] = []
	for raw_id in sim.species_db.grounds_for(sp):
		var gid := str(raw_id)
		names.append(str(_ground(gid).get("name", gid.replace("_", " ").capitalize())))
	return Loc.join(", ", names)


func _status_text(sp: Dictionary, known: bool) -> String:
	if SpeciesDB.is_pot_only(sp):
		return "Caught in pots" if known else "Pots only"
	if bool(sp.get("release_only", false)):
		return "Catch & release"
	if SpeciesDB.is_legendary(sp):
		return "Legend"
	return "Caught" if known else "Not caught yet"


func _status_color(status: String) -> Color:
	match status:
		"Legend":
			return Color("#8A5A0A")
		"Catch & release":
			return PaperKit.TEAL
		"Caught", "Caught in pots":
			return _good()
	return LogbookArt.FAINT

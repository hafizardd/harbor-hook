class_name HarborHUD
extends Control
## Polished Harbor Hook HUD using responsive MarginContainer/BoxContainer layout
## (zero overlap at any viewport size):
## - Top-left: Brand + Money + Reputation + Know-how
## - Top-right: Date + Pause/1x/2x/3x/+1d + Save/Load + Day/Night
## - Left: Harbor Goals checklist
## - Right: Stacked live cards (Active Trip, Cold Store & Stock, Market & Buyers)
## - Bottom-center: Main Harbor Toolbar + compact camera controls
## - Center overlays: Slide-out Management Sheet, Event/Festival/Year-End Modal, Toast

signal go_fishing_requested
signal festival_fishing_requested
signal day_night_toggled
signal rotate_requested(dir: int)
signal zoom_requested(dir: int)

const ACCENT_ORANGE := Color(0.949, 0.400, 0.169, 1.0)
const ACCENT_ORANGE_HOVER := Color(0.847, 0.322, 0.114, 1.0)
const INK_MUTED := Color(0.337, 0.408, 0.424, 1.0)
const GOOD_GREEN := Color(0.184, 0.561, 0.384, 1.0)
const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")

var sim: HarborSim
var _speed_level: int = 0 # 0=paused, 1=1x, 2=2x, 3=3x
var _day_accum: float = 0.0
var _active_panel: String = ""

var _money_lbl: Label
var _rep_lbl: Label
var _kh_lbl: Label
var _date_lbl: Label
var _day_night_btn: Button
var _speed_btns: Array[Button] = []
var _trip_card_lbl: Label
var _stock_card_lbl: Label
var _market_card_lbl: Label
var _goals_lbl: Label
var _goals_box: VBoxContainer
var _clock_lbl: Label
var _clock_icon: TextureRect
var _cards: Dictionary = {} # card name -> body Label
var _sheet_panel: PanelContainer
var _sheet_title: Label
var _sheet_content: VBoxContainer
var _modal_panel: PanelContainer
var _modal_title: Label
var _modal_body: Label
var _modal_buttons: VBoxContainer
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_timer: float = 0.0
var _trip_skipper_id: String = ""
var _trip_deckhands: Dictionary = {} # deckhand id -> true when picked


func setup(p_sim: HarborSim) -> void:
	sim = p_sim
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_layout()

	sim.day_advanced.connect(func(_i: Dictionary) -> void: refresh())
	sim.trip_updated.connect(func(_t: Dictionary) -> void: refresh())
	sim.catch_landed.connect(func(crates: Array[Dictionary]) -> void:
		show_toast("Landed %d crate(s) in Cold Store!" % crates.size())
		refresh()
	)
	sim.spoil_occurred.connect(func(ev: Array[Dictionary]) -> void:
		if not ev.is_empty():
			show_toast("Spoil clock: %s dropped to %s" % [ev[0]["species"], ev[0]["to"]])
		refresh()
	)
	sim.sale_completed.connect(func(rep: Dictionary) -> void:
		show_toast("Sold %dx %s for $%.2f (%s)" % [int(rep["qty"]), rep["species_name"], float(rep["net"]), rep["buyer_name"]])
		refresh()
	)
	sim.staff_changed.connect(func(_h: Array[Dictionary]) -> void: refresh())
	sim.upgrades_changed.connect(func() -> void: refresh())
	sim.event_triggered.connect(_on_event_triggered)
	sim.festival_ready.connect(_on_festival_ready)
	sim.year_completed.connect(_on_year_completed)
	refresh()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0 and _toast_panel != null:
			_toast_panel.visible = false

	if not visible or sim == null or _speed_level <= 0:
		return

	var interval := 3.6 if _speed_level == 1 else (1.8 if _speed_level == 2 else 0.9)
	_day_accum += delta
	if _day_accum >= interval:
		_day_accum = 0.0
		sim.tick_day()


func set_speed(level: int) -> void:
	_speed_level = clampi(level, 0, 3)
	_day_accum = 0.0
	for i in range(_speed_btns.size()):
		_speed_btns[i].button_pressed = (i == _speed_level)


func set_night_label(is_night: bool) -> void:
	if _day_night_btn != null:
		_day_night_btn.text = "Morning" if is_night else "Night"
		_day_night_btn.icon = HudIcons.get_icon("sun" if is_night else "moon")


func open_panel(panel_id: String) -> void:
	if panel_id == "fish":
		close_panel()
		go_fishing_requested.emit()
		return
	if _active_panel == panel_id and _sheet_panel.visible:
		close_panel()
		return
	_active_panel = panel_id
	_sheet_panel.visible = true
	_rebuild_panel_content()


func close_panel() -> void:
	_active_panel = ""
	if _sheet_panel != null:
		_sheet_panel.visible = false


func get_active_panel() -> String:
	return _active_panel


func show_toast(msg: String) -> void:
	if _toast_label == null or _toast_panel == null:
		return
	_toast_label.text = msg
	_toast_panel.visible = true
	_toast_timer = 3.2


func refresh() -> void:
	if sim == null or _money_lbl == null:
		return
	_money_lbl.text = "$%.0f" % sim.money
	_rep_lbl.text = "%.1f" % sim.reputation
	_kh_lbl.text = "%d KH" % sim.know_how
	_date_lbl.text = sim.get_date_string()

	if sim.active_trip.is_empty():
		_trip_card_lbl.text = "Idle at berth\nClick Boat or Plan Trip to sail."
	else:
		_trip_card_lbl.text = "%s\n%s — %d day(s) left" % [
			str(sim.active_trip["ground_name"]),
			str(sim.active_trip["phase"]).capitalize(),
			int(sim.active_trip["days_remaining"]),
		]

	var gc := {"A": 0, "B": 0, "C": 0, "D": 0}
	for c in sim.cold_store:
		var g := str(c["grade"])
		gc[g] = int(gc.get(g, 0)) + int(c["qty"])
	_stock_card_lbl.text = "%d fresh crate(s) (A:%d B:%d C:%d D:%d)\nSmoking: %d  •  Smoked: %d" % [
		sim.cold_store.size(),
		gc["A"], gc["B"], gc["C"], gc["D"],
		sim.processing_batches.size(),
		sim.smoked_stock.size(),
	]

	var m_lines: Array[String] = []
	for b in sim.buyers:
		var bid := str(b["id"])
		m_lines.append("%s: %d%%" % [b["name"], int(round(sim.get_buyer_saturation_mult(bid) * 100.0))])
	_market_card_lbl.text = "\n".join(m_lines)

	if _goals_lbl != null:
		var g_lines: Array[String] = []
		for g in sim.get_goals():
			g_lines.append(str(g["label"]))
		_goals_lbl.text = "\n".join(g_lines)
		_rebuild_goal_rows()

	if _sheet_panel.visible and _active_panel != "":
		_rebuild_panel_content()


func _build_layout() -> void:
	var margin := MarginContainer.new()
	margin.name = "RootMargin"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.name = "RootVBox"
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_theme_constant_override("separation", 10)
	margin.add_child(root_vbox)

	# --- TOP BAR (Brand + Stats on left, Date + Time + Save/Load on right) ---
	var top_row := HBoxContainer.new()
	top_row.name = "TopRow"
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 10)
	root_vbox.add_child(top_row)

	var stats_panel := PanelContainer.new()
	stats_panel.name = "TopLeftStats"
	top_row.add_child(stats_panel)
	var stats_hbox := HBoxContainer.new()
	stats_hbox.add_theme_constant_override("separation", 12)
	stats_panel.add_child(stats_hbox)

	var brand := Label.new()
	brand.text = "Harbor Hook"
	brand.add_theme_font_override("font", HEADING_FONT)
	brand.add_theme_font_size_override("font_size", 19)
	brand.add_theme_color_override("font_color", ACCENT_ORANGE)
	stats_hbox.add_child(brand)

	_money_lbl = _make_stat_pill(stats_hbox, "$220", "coin", "Cash")
	_rep_lbl = _make_stat_pill(stats_hbox, "0.6", "star", "Reputation")
	_kh_lbl = _make_stat_pill(stats_hbox, "0 KH", "book", "Know-how")

	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(top_spacer)

	var time_panel := PanelContainer.new()
	time_panel.name = "TopRightTimeBar"
	top_row.add_child(time_panel)
	var tr_box := HBoxContainer.new()
	tr_box.add_theme_constant_override("separation", 6)
	time_panel.add_child(tr_box)

	_date_lbl = Label.new()
	_date_lbl.text = "Year 1, Spring Day 1"
	_date_lbl.add_theme_font_override("font", HEADING_FONT)
	tr_box.add_child(_date_lbl)
	_clock_icon = TextureRect.new()
	_clock_icon.texture = HudIcons.get_icon("sun")
	_clock_icon.custom_minimum_size = Vector2(18, 18)
	_clock_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_clock_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr_box.add_child(_clock_icon)
	_clock_lbl = Label.new()
	_clock_lbl.text = "12:00"
	_clock_lbl.custom_minimum_size = Vector2(44, 0)
	_clock_lbl.add_theme_color_override("font_color", INK_MUTED)
	tr_box.add_child(_clock_lbl)
	tr_box.add_child(VSeparator.new())

	_speed_btns.clear()
	for spec in [["", 0], ["1×", 1], ["2×", 2], ["3×", 3]]:
		var b := Button.new()
		b.text = spec[0]
		if spec[1] == 0:
			b.icon = HudIcons.get_icon("pause")
			b.tooltip_text = "Pause"
		else:
			b.tooltip_text = "Run at %d× speed" % int(spec[1])
		b.toggle_mode = true
		b.button_pressed = (spec[1] == 0)
		var lvl: int = spec[1]
		b.pressed.connect(func() -> void: set_speed(lvl))
		tr_box.add_child(b)
		_speed_btns.append(b)

	var step_btn := Button.new()
	step_btn.text = "+1d"
	step_btn.tooltip_text = "Advance one day"
	step_btn.pressed.connect(func() -> void: sim.tick_day())
	tr_box.add_child(step_btn)

	tr_box.add_child(VSeparator.new())
	var save_btn := Button.new()
	save_btn.icon = HudIcons.get_icon("save")
	save_btn.tooltip_text = "Save harbor"
	save_btn.pressed.connect(func() -> void:
		if sim.save_to_file():
			show_toast("Harbor saved.")
	)
	tr_box.add_child(save_btn)

	var load_btn := Button.new()
	load_btn.icon = HudIcons.get_icon("load")
	load_btn.tooltip_text = "Load harbor"
	load_btn.pressed.connect(func() -> void:
		if sim.load_from_file():
			show_toast("Loaded %s." % sim.get_date_string())
		else:
			show_toast("No saved harbor found yet.")
	)
	tr_box.add_child(load_btn)

	_day_night_btn = Button.new()
	_day_night_btn.text = "Night"
	_day_night_btn.icon = HudIcons.get_icon("moon")
	_day_night_btn.tooltip_text = "Skip ahead to night / morning (N)"
	_day_night_btn.pressed.connect(func() -> void: day_night_toggled.emit())
	tr_box.add_child(_day_night_btn)

	# --- MIDDLE AREA (Goals on left, open 3D diorama in center, stacked cards on right) ---
	var mid_row := HBoxContainer.new()
	mid_row.name = "MiddleRow"
	mid_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_row.add_theme_constant_override("separation", 12)
	root_vbox.add_child(mid_row)

	var left_col := VBoxContainer.new()
	left_col.name = "LeftCol"
	left_col.custom_minimum_size = Vector2(236, 0)
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_row.add_child(left_col)

	_goals_lbl = _add_titled_card(left_col, "GoalsCard", "Harbor Goals")
	_goals_lbl.visible = false
	_goals_box = VBoxContainer.new()
	_goals_box.add_theme_constant_override("separation", 5)
	_goals_lbl.get_parent().add_child(_goals_box)

	var mid_spacer := Control.new()
	mid_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_row.add_child(mid_spacer)

	var right_col := VBoxContainer.new()
	right_col.name = "RightCol"
	right_col.custom_minimum_size = Vector2(264, 0)
	right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_col.add_theme_constant_override("separation", 8)
	mid_row.add_child(right_col)

	_trip_card_lbl = _add_titled_card(right_col, "TripCard", "Active Trip")
	_stock_card_lbl = _add_titled_card(right_col, "StockCard", "Cold Store & Smoker")
	_market_card_lbl = _add_titled_card(right_col, "MarketCard", "Market & Buyers")

	# --- BOTTOM TOOLBAR (centered, single crisp dock) ---
	var bottom_row := HBoxContainer.new()
	bottom_row.name = "BottomRow"
	bottom_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(bottom_row)

	var dock_panel := PanelContainer.new()
	dock_panel.name = "BottomDock"
	bottom_row.add_child(dock_panel)
	var dock_hbox := HBoxContainer.new()
	dock_hbox.add_theme_constant_override("separation", 8)
	dock_panel.add_child(dock_hbox)

	for spec in [
		["Plan Trip", "trip", false, "boat"],
		["Go Fishing (F)", "fish", true, "fish"],
		["Market & Sell", "market", false, "market"],
		["Staff", "staff", false, "staff"],
		["Build", "build", false, "build"],
	]:
		var btn := Button.new()
		btn.text = spec[0]
		btn.icon = HudIcons.get_icon(spec[3], Color.WHITE if bool(spec[2]) else Color(0, 0, 0, 0))
		btn.custom_minimum_size = Vector2(0, 42)
		if bool(spec[2]):
			_style_primary_button(btn)
		var pid: String = spec[1]
		btn.pressed.connect(func() -> void: open_panel(pid))
		dock_hbox.add_child(btn)

	var sep := VSeparator.new()
	dock_hbox.add_child(sep)

	for cam_spec in [
		["rot_left", "Rotate left (Q)", func() -> void: rotate_requested.emit(-1)],
		["rot_right", "Rotate right (E)", func() -> void: rotate_requested.emit(1)],
		["zoom_in", "Zoom in (wheel)", func() -> void: zoom_requested.emit(-1)],
		["zoom_out", "Zoom out (wheel)", func() -> void: zoom_requested.emit(1)],
	]:
		var cb := Button.new()
		cb.icon = HudIcons.get_icon(cam_spec[0])
		cb.tooltip_text = cam_spec[1]
		cb.custom_minimum_size = Vector2(42, 42)
		cb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cb.pressed.connect(cam_spec[2])
		dock_hbox.add_child(cb)

	# --- CENTERED OVERLAYS (Management Sheet, Event/Festival Modal, Toast) ---
	var center_layer := CenterContainer.new()
	center_layer.name = "CenterOverlays"
	center_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center_layer)

	_sheet_panel = PanelContainer.new()
	_sheet_panel.name = "ManagementSheet"
	_sheet_panel.visible = false
	_sheet_panel.custom_minimum_size = Vector2(480, 360)
	center_layer.add_child(_sheet_panel)

	var sheet_vbox := VBoxContainer.new()
	sheet_vbox.add_theme_constant_override("separation", 10)
	_sheet_panel.add_child(sheet_vbox)

	var hdr := HBoxContainer.new()
	_sheet_title = Label.new()
	_sheet_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sheet_title.add_theme_font_override("font", HEADING_FONT)
	_sheet_title.add_theme_font_size_override("font_size", 20)
	hdr.add_child(_sheet_title)
	var close_btn := Button.new()
	close_btn.icon = HudIcons.get_icon("close")
	close_btn.tooltip_text = "Close"
	close_btn.pressed.connect(close_panel)
	hdr.add_child(close_btn)
	sheet_vbox.add_child(hdr)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet_vbox.add_child(scroll)

	_sheet_content = VBoxContainer.new()
	_sheet_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sheet_content.add_theme_constant_override("separation", 8)
	scroll.add_child(_sheet_content)

	_modal_panel = PanelContainer.new()
	_modal_panel.name = "EventModal"
	_modal_panel.visible = false
	_modal_panel.custom_minimum_size = Vector2(460, 0)
	center_layer.add_child(_modal_panel)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 10)
	_modal_panel.add_child(mv)

	_modal_title = Label.new()
	_modal_title.add_theme_font_override("font", HEADING_FONT)
	_modal_title.add_theme_font_size_override("font_size", 22)
	_modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(_modal_title)

	_modal_body = Label.new()
	_modal_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mv.add_child(_modal_body)

	_modal_buttons = VBoxContainer.new()
	_modal_buttons.add_theme_constant_override("separation", 6)
	mv.add_child(_modal_buttons)

	# Toast centered near top
	var toast_wrap := HBoxContainer.new()
	toast_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	toast_wrap.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	toast_wrap.offset_top = 72.0
	add_child(toast_wrap)

	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastPanel"
	_toast_panel.visible = false
	var toast_style := StyleBoxFlat.new()
	toast_style.bg_color = Color(0.11, 0.17, 0.20, 0.92)
	toast_style.set_corner_radius_all(20)
	toast_style.content_margin_left = 18.0
	toast_style.content_margin_right = 18.0
	toast_style.content_margin_top = 8.0
	toast_style.content_margin_bottom = 9.0
	toast_style.shadow_color = Color(0, 0, 0, 0.25)
	toast_style.shadow_size = 8
	toast_style.shadow_offset = Vector2(0, 3)
	_toast_panel.add_theme_stylebox_override("panel", toast_style)
	toast_wrap.add_child(_toast_panel)
	_toast_label = Label.new()
	_toast_label.add_theme_color_override("font_color", Color(0.99, 0.96, 0.90))
	_toast_label.add_theme_font_override("font", HEADING_FONT)
	_toast_panel.add_child(_toast_label)


func _make_stat_pill(parent: HBoxContainer, initial: String, icon_name: String, tip: String) -> Label:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.tooltip_text = tip
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(box)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon_name)
	ic.custom_minimum_size = Vector2(20, 20)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.add_child(ic)
	var lbl := Label.new()
	lbl.text = initial
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 16)
	box.add_child(lbl)
	return lbl


func set_clock(text: String, is_night: bool) -> void:
	if _clock_lbl != null and _clock_lbl.text != text:
		_clock_lbl.text = text
	if _clock_icon != null and bool(_clock_icon.get_meta("night", false)) != is_night:
		_clock_icon.set_meta("night", is_night)
		_clock_icon.texture = HudIcons.get_icon("moon" if is_night else "sun")


func _rebuild_goal_rows() -> void:
	if _goals_box == null:
		return
	for c in _goals_box.get_children():
		c.queue_free()
	for g in sim.get_goals():
		var done := bool(g["done"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = HudIcons.get_icon("check" if done else "ring")
		ic.custom_minimum_size = Vector2(16, 16)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)
		var l := Label.new()
		l.text = str(g["label"])
		l.add_theme_font_size_override("font_size", 13)
		if done:
			l.add_theme_color_override("font_color", INK_MUTED)
		row.add_child(l)
		_goals_box.add_child(row)


func _add_titled_card(parent: VBoxContainer, card_name: String, title: String) -> Label:
	var pc := PanelContainer.new()
	pc.name = card_name
	parent.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	pc.add_child(vb)

	# Title row doubles as a collapse toggle so the diorama can stay the hero.
	var tl := Button.new()
	tl.text = title
	tl.flat = true
	tl.alignment = HORIZONTAL_ALIGNMENT_LEFT
	tl.icon = HudIcons.get_icon("chevron_up", ACCENT_ORANGE)
	tl.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tl.expand_icon = false
	tl.add_theme_font_override("font", HEADING_FONT)
	tl.add_theme_font_size_override("font_size", 15)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		tl.add_theme_color_override(state, ACCENT_ORANGE)
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		tl.add_theme_stylebox_override(st, empty)
	tl.add_theme_constant_override("icon_max_width", 14)
	vb.add_child(tl)

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 13)
	vb.add_child(body)
	var state := {"collapsed": false}
	tl.pressed.connect(func() -> void:
		state["collapsed"] = not bool(state["collapsed"])
		for i in range(1, vb.get_child_count()):
			var ch := vb.get_child(i) as Control
			if ch == body and card_name == "GoalsCard":
				continue # goals use icon rows instead of the plain label
			ch.visible = not bool(state["collapsed"])
		tl.icon = HudIcons.get_icon("chevron_down" if bool(state["collapsed"]) else "chevron_up", ACCENT_ORANGE)
	)
	_cards[card_name] = body
	return body


func _style_primary_button(btn: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = ACCENT_ORANGE
	normal.set_corner_radius_all(10)
	normal.border_width_bottom = 4
	normal.border_color = Color(0.70, 0.27, 0.09)
	normal.content_margin_left = 16.0
	normal.content_margin_right = 16.0
	normal.content_margin_top = 7.0
	normal.content_margin_bottom = 8.0
	normal.anti_aliasing_size = 1.2
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = ACCENT_ORANGE.lightened(0.08)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = ACCENT_ORANGE_HOVER
	pressed.border_width_bottom = 1
	pressed.content_margin_top = 10.0
	pressed.content_margin_bottom = 5.0
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)


func _rebuild_panel_content() -> void:
	for c in _sheet_content.get_children():
		c.queue_free()

	match _active_panel:
		"trip":
			_sheet_title.text = "Plan Boat Trip"
			_build_trip_panel()

		"market":
			_sheet_title.text = "Cold Store & Market"
			if sim.cold_store.is_empty() and sim.smoked_stock.is_empty():
				var empty := Label.new()
				empty.text = "No stock on hand. Press F to fish or launch a crew trip!"
				_sheet_content.add_child(empty)
			for crate in sim.cold_store:
				_sheet_content.add_child(_make_sell_row(crate, false))
			for smoked in sim.smoked_stock:
				_sheet_content.add_child(_make_sell_row(smoked, true))

		"staff":
			_sheet_title.text = "Harbor Staff (Crew Skill: %d%%)" % int(round(sim.crew_skill * 100.0))
			var hired_hdr := Label.new()
			hired_hdr.text = "Hired (%d) — Daily Wages: $%.0f/day" % [sim.hired_staff.size(), sim.get_daily_wages()]
			_sheet_content.add_child(hired_hdr)
			for m in sim.hired_staff:
				var ml := Label.new()
				ml.text = "  • %s (%s, %s, $%d/d)%s" % [m["name"], str(m["role"]).capitalize(), m["trait"], int(m["daily_wage"]), " - at sea" if sim.crew.is_busy(str(m["id"])) else ""]
				_sheet_content.add_child(ml)

			var avail_hdr := Label.new()
			avail_hdr.text = "Available to Hire:"
			_sheet_content.add_child(avail_hdr)
			for cand in sim.get_available_staff():
				var row := HBoxContainer.new()
				var lbl := Label.new()
				lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				lbl.text = "%s — %s (%s, $%d/d)" % [cand["name"], str(cand["role"]).capitalize(), cand["trait"], int(cand["daily_wage"])]
				row.add_child(lbl)
				var hb := Button.new()
				var cid := str(cand["id"])
				hb.text = "Hire ($%d)" % int(cand["hire_cost"])
				hb.disabled = sim.money < float(cand["hire_cost"])
				hb.pressed.connect(func() -> void:
					var r := sim.hire_staff(cid)
					if bool(r.get("ok", false)):
						show_toast("Hired %s!" % cand["name"])
				)
				row.add_child(hb)
				_sheet_content.add_child(row)

		"build":
			_sheet_title.text = "Build & Harbor Upgrades"
			var sm_btn := Button.new()
			sm_btn.text = "Smoker Shed Unlocked" if sim.smoker_unlocked else "Build Smoker Shed ($140)"
			sm_btn.disabled = sim.smoker_unlocked or sim.money < 140.0
			sm_btn.pressed.connect(func() -> void:
				if sim.unlock_smoker():
					show_toast("Built Smoker Shed on the pier!")
			)
			_sheet_content.add_child(sm_btn)

			var cs_btn := Button.new()
			cs_btn.text = "Cold Store Lv.2 (3d/grade)" if sim.cold_store_level >= 2 else "Upgrade Cold Store to Lv.2 ($160)"
			cs_btn.disabled = sim.cold_store_level >= 2 or sim.money < 160.0
			cs_btn.pressed.connect(func() -> void:
				if sim.upgrade_cold_store():
					show_toast("Upgraded Cold Store — fish keeps longer!")
			)
			_sheet_content.add_child(cs_btn)

			var nl_btn := Button.new()
			nl_btn.text = "Net Loft Lv.2 (+Crew Skill)" if sim.net_loft_level >= 2 else "Upgrade Net Loft to Lv.2 ($120)"
			nl_btn.disabled = sim.net_loft_level >= 2 or sim.money < 120.0
			nl_btn.pressed.connect(func() -> void:
				if sim.upgrade_net_loft():
					show_toast("Upgraded Net Loft!")
			)
			_sheet_content.add_child(nl_btn)


func _build_trip_panel() -> void:
	var crew := sim.crew
	var boat_id := SimFleet.DEFAULT_BOAT_ID
	var skippers: Array[Dictionary] = []
	var deckhands: Array[Dictionary] = []
	for m in sim.hired_staff:
		match str(m.get("role", "")):
			"skipper":
				skippers.append(m)
			"deckhand":
				deckhands.append(m)

	# Keep the picked skipper valid: default to the best free one.
	if _trip_skipper_id == "" or not crew.is_hired(_trip_skipper_id) or crew.is_busy(_trip_skipper_id):
		_trip_skipper_id = crew.best_skipper_id(crew.get_available("skipper"))

	var boat_lbl := Label.new()
	boat_lbl.text = "Boat: %s (needs a skipper + %d deckhand%s)" % [
		str(sim.fleet.get_boat(boat_id).get("name", "Boat")),
		sim.fleet.get_min_deckhands(boat_id),
		"" if sim.fleet.get_min_deckhands(boat_id) == 1 else "s",
	]
	boat_lbl.add_theme_color_override("font_color", INK_MUTED)
	_sheet_content.add_child(boat_lbl)

	if skippers.is_empty():
		var none := Label.new()
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.text = "No skipper hired yet. Hire one to send the boat out, or fish yourself with Go Fishing (F)."
		_sheet_content.add_child(none)
		var hire_btn := Button.new()
		hire_btn.text = "Hire crew"
		hire_btn.icon = HudIcons.get_icon("staff")
		hire_btn.pressed.connect(func() -> void: open_panel("staff"))
		_sheet_content.add_child(hire_btn)
	else:
		_sheet_content.add_child(_section_label("Skipper"))
		var sk_row := HBoxContainer.new()
		sk_row.add_theme_constant_override("separation", 6)
		for m in skippers:
			var mid := str(m["id"])
			var b := Button.new()
			b.toggle_mode = true
			var busy := crew.is_busy(mid)
			b.text = "%s (%d%%)%s" % [m["name"], int(round(float(m.get("skill", 0.0)) * 100.0)), " - at sea" if busy else ""]
			b.disabled = busy
			b.button_pressed = (mid == _trip_skipper_id)
			b.pressed.connect(func() -> void:
				_trip_skipper_id = mid
				_rebuild_panel_content()
			)
			sk_row.add_child(b)
		_sheet_content.add_child(sk_row)

		if not deckhands.is_empty():
			_sheet_content.add_child(_section_label("Deckhands"))
			for m in deckhands:
				var mid := str(m["id"])
				var busy := crew.is_busy(mid)
				var cb := CheckBox.new()
				cb.text = "%s%s" % [m["name"], " - at sea" if busy else ""]
				cb.disabled = busy
				cb.button_pressed = bool(_trip_deckhands.get(mid, true)) and not busy
				cb.toggled.connect(func(on: bool) -> void:
					_trip_deckhands[mid] = on
					_rebuild_panel_content()
				)
				_sheet_content.add_child(cb)

	var picked: Array = []
	for m in deckhands:
		var mid := str(m["id"])
		if bool(_trip_deckhands.get(mid, true)) and not crew.is_busy(mid):
			picked.append(mid)
	var check := sim.can_launch_trip(boat_id, _trip_skipper_id, picked)
	var reasons: Array = check["reasons"]

	_sheet_content.add_child(_section_label("Fishing grounds"))
	if not reasons.is_empty():
		var why := Label.new()
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		why.text = "Cannot sail: " + ", ".join(reasons)
		why.add_theme_color_override("font_color", ACCENT_ORANGE_HOVER)
		_sheet_content.add_child(why)

	for g in sim.grounds:
		var gid := str(g["id"])
		var unlocked := sim.is_ground_unlocked(gid)
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s (%dd sea, $%d fuel)%s" % [
			g["name"], int(g["sea_days"]), int(g["fuel_cost"]),
			"" if unlocked else " [Need %d KH]" % int(g["unlock_know_how"]),
		]
		row.add_child(lbl)
		var b := Button.new()
		b.text = "Send"
		b.disabled = (not unlocked) or (not bool(check["ok"]))
		if not unlocked:
			b.tooltip_text = "Needs %d know-how" % int(g["unlock_know_how"])
		elif not bool(check["ok"]):
			b.tooltip_text = "\n".join(reasons)
		var skipper_id := _trip_skipper_id
		b.pressed.connect(func() -> void:
			var res := sim.plan_trip(gid, "", skipper_id, {}, picked, boat_id)
			if bool(res.get("ok", false)):
				show_toast("Crew departed for %s!" % g["name"])
				close_panel()
			else:
				show_toast(str(res.get("reason", "Cannot launch")))
		)
		row.add_child(b)
		_sheet_content.add_child(row)


func _section_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", HEADING_FONT)
	l.add_theme_color_override("font_color", ACCENT_ORANGE)
	return l


func _make_sell_row(item: Dictionary, is_smoked: bool) -> VBoxContainer:
	var box := VBoxContainer.new()
	var lbl := Label.new()
	if is_smoked:
		lbl.text = "[SMOKED] %dx %s (%.1f kg)" % [int(item["qty"]), item["species_name"], float(item["weight_kg"])]
	else:
		lbl.text = "[Grade %s | %dd left] %dx %s" % [item["grade"], int(item["days_until_spoil"]), int(item["qty"]), item["species_name"]]
	box.add_child(lbl)

	var btns := HBoxContainer.new()
	var iid := int(item["id"])
	for b in sim.buyers:
		var bid := str(b["id"])
		var q := sim.quote_sale(iid, bid, is_smoked)
		var btn := Button.new()
		if bool(q.get("ok", false)):
			btn.text = "%s $%.0f" % [bid.capitalize(), float(q["net"])]
			btn.pressed.connect(func() -> void: sim.sell_item(iid, bid, is_smoked))
		else:
			btn.text = "%s (locked)" % bid.capitalize()
			btn.disabled = true
		btns.add_child(btn)

	if not is_smoked and sim.smoker_unlocked:
		var sb := Button.new()
		sb.text = "Smoke ($4)"
		sb.disabled = sim.money < 4.0
		sb.pressed.connect(func() -> void:
			sim.start_smoking(iid)
			refresh()
		)
		btns.add_child(sb)
	box.add_child(btns)
	return box


func show_festival_outcome(outcome: Dictionary) -> void:
	set_speed(0)
	_clear_modal_buttons()
	var won := bool(outcome.get("won", false))
	_modal_title.text = "Harbor Festival — 1st Place!" if won else "Harbor Festival — Rank #%d" % int(outcome.get("rank", 2))
	_modal_body.text = "Your total haul: %.2f kg\nPrize: +$%.0f  |  +%.2f Rep  |  +%d KH" % [
		float(outcome.get("player_kg", 0.0)),
		float(outcome.get("prize", 0.0)),
		float(outcome.get("rep_gain", 0.0)),
		int(outcome.get("kh_gain", 0)),
	]
	var ok_btn := Button.new()
	ok_btn.text = "Continue"
	ok_btn.pressed.connect(func() -> void: _modal_panel.visible = false)
	_modal_buttons.add_child(ok_btn)
	_modal_panel.visible = true
	refresh()


func _on_event_triggered(ev: Dictionary) -> void:
	set_speed(0)
	_clear_modal_buttons()
	_modal_title.text = str(ev.get("title", "Harbor Event"))
	_modal_body.text = str(ev.get("description", ""))
	var choices: Array = ev.get("choices", [])
	for i in range(choices.size()):
		var c: Dictionary = choices[i]
		var btn := Button.new()
		btn.text = str(c.get("label", "Option %d" % (i + 1)))
		var idx := i
		btn.pressed.connect(func() -> void:
			var r := sim.resolve_event(idx)
			_modal_panel.visible = false
			if bool(r.get("ok", false)):
				show_toast("%s: %s" % [r["title"], r["choice_label"]])
			refresh()
		)
		_modal_buttons.add_child(btn)
	_modal_panel.visible = true


func _on_festival_ready(rivals: Array[Dictionary]) -> void:
	set_speed(0)
	_clear_modal_buttons()
	_modal_title.text = "Yearly Harbor Festival!"
	var lines: Array[String] = ["Autumn Day 15 Fishing Contest (45 s). Beat the rivals to win $120 + Harbor Cup:"]
	for rv in rivals:
		lines.append("  • %s: %.1f kg" % [rv["name"], float(rv["weight_kg"])])
	_modal_body.text = "\n".join(lines)

	var enter_btn := Button.new()
	enter_btn.text = "Enter 45s Fishing Contest"
	enter_btn.pressed.connect(func() -> void:
		_modal_panel.visible = false
		festival_fishing_requested.emit()
	)
	_modal_buttons.add_child(enter_btn)

	var skip_btn := Button.new()
	skip_btn.text = "Skip This Year"
	skip_btn.pressed.connect(func() -> void: _modal_panel.visible = false)
	_modal_buttons.add_child(skip_btn)
	_modal_panel.visible = true


func _on_year_completed(summary: Dictionary) -> void:
	set_speed(0)
	_clear_modal_buttons()
	_modal_title.text = "Year %d Complete!" % int(summary.get("year", 1))
	_modal_body.text = "Cash: $%.2f  |  Reputation: %.2f  |  Know-how: %d\nSales completed: %d  |  Species discovered: %d/6  |  Festival wins: %d" % [
		float(summary.get("money", 0.0)),
		float(summary.get("reputation", 0.0)),
		int(summary.get("know_how", 0)),
		int(summary.get("sales_count", 0)),
		int(summary.get("discovered_species", 0)),
		int(summary.get("festival_wins", 0)),
	]
	var ok_btn := Button.new()
	ok_btn.text = "Start Year %d" % (int(summary.get("year", 1)) + 1)
	ok_btn.pressed.connect(func() -> void: _modal_panel.visible = false)
	_modal_buttons.add_child(ok_btn)
	_modal_panel.visible = true


func _clear_modal_buttons() -> void:
	for c in _modal_buttons.get_children():
		c.queue_free()

class_name HarborHUD
extends Control
## Polished Harbor Hook HUD using responsive MarginContainer/BoxContainer layout
## (zero overlap at any viewport size):
## - Top-left: Brand + Money + Reputation + Know-how
## - Top-right: Date + Pause/1x/2x/3x/+1d + Save/Load + Day/Night
## - Left: Harbor Goals checklist
## - Right: Stacked live cards (Active Trip, Harbor, Cold Store & Stock, Market & Buyers, Angler)
## - Bottom-center: Main Harbor Toolbar + compact camera controls
## - Center overlays: management panels (ui/panels/*), event modal (ui/hud_modal.gd), toast
## - Left drawer: management panels, including the Harbor Board ("build")
##
## The HUD owns the bars, cards, toasts and panel routing; each management
## panel is its own HudPanel script.

## mode: "pier", "boat" or "trip" (today's sea day on an owner-skippered trip)
signal go_fishing_requested(mode: String)
signal festival_fishing_requested
signal day_night_toggled
signal rotate_requested(dir: int)
signal zoom_requested(dir: int)
## Mouse path for the camera bookmarks (keys 1-3 do the same).
signal bookmark_requested(bookmark_name: String)
## A harbor tier finished construction (emitted by the sim signal, never on load).
signal tier_reveal_requested(tier_info: Dictionary)

const ACCENT_ORANGE := Color(0.949, 0.400, 0.169, 1.0)
const ACCENT_ORANGE_HOVER := Color(0.847, 0.322, 0.114, 1.0)
const INK_MUTED := Color(0.337, 0.408, 0.424, 1.0)
const GOOD_GREEN := Color(0.184, 0.561, 0.384, 1.0)
const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
## Set-piece ids from data/plots.json -> player-facing names.
const TIER_PIECE_NAMES: Dictionary = {
	"quay_wall": "Quay wall",
	"berth_2": "Berth 2",
	"crane": "Crane",
	"breakwater": "Breakwater",
	"berth_3": "Berth 3",
	"ferry_pier": "Ferry pier",
	"berth_4": "Berth 4",
	"big_crane": "Big crane",
}
const DRAWER_LEFT := 14.0
const DRAWER_TOP := 72.0
## Keep the drawer above the bottom dock so the main navigation stays usable.
const DRAWER_BOTTOM := 84.0
const DRAWER_WIDTH := 560.0
const DRAWER_SLIDE := 18.0
const DRAWER_IN_TIME := 0.16
const DRAWER_OUT_TIME := 0.12

var sim: HarborSim
var _speed_level: int = 0 # 0=paused, 1=1x, 2=2x, 3=3x
var _day_accum: float = 0.0
var _active_panel: String = ""

var _money_lbl: Label
var _rep_lbl: Label
var _kh_lbl: Label
var _level_lbl: Label
var _angler_card_lbl: Label
var _perk_badge: PanelContainer
var _perk_badge_lbl: Label
var _date_lbl: Label
var _day_night_btn: Button
var _speed_btns: Array[Button] = []
var _trip_card_lbl: Label
var _harbor_card_lbl: Label
var _stock_card_lbl: Label
var _market_card_lbl: Label
var _goals_lbl: Label
var _goals_box: VBoxContainer
var _clock_lbl: Label
var _clock_icon: TextureRect
var _cards: Dictionary = {} # card name -> body Label
var _panels: Dictionary = {} # panel id -> HudPanel
var _modal: HudModal
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_timer: float = 0.0
var _pending_tier_reveals: Array[Dictionary] = []
var _drawer_layer: Control
var _drawer_backdrop: ColorRect
var _drawer_box: VBoxContainer
var _drawer_tween: Tween
var _drawer_open: bool = false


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
	sim.harbor_tier_completed.connect(_on_harbor_tier_completed)
	sim.town_changed.connect(func(_project_id: String, _open: bool) -> void: refresh())
	sim.trip_report.connect(func(report: Dictionary) -> void:
		_modal.show_trip_report(report)
		refresh()
	)
	sim.game_saved.connect(func(_slot: String, reason: String) -> void:
		if reason == "weekly":
			show_toast("Autosaved.")
		elif reason == "chapter_start":
			show_toast("Chapter start: autosaved.")
		refresh()
	)
	refresh()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0 and _toast_panel != null:
			_toast_panel.visible = false
	# A tier reveal that landed under an event modal waits until that modal closes.
	if visible and _modal != null and not _modal.visible and not _pending_tier_reveals.is_empty():
		var queued: Dictionary = _pending_tier_reveals.pop_front()
		_modal.show_tier_reveal(queued.get("info", {}) as Dictionary, queued.get("plots", []) as Array)

	if not visible or sim == null or _speed_level <= 0:
		return

	var interval := 3.6 if _speed_level == 1 else (1.8 if _speed_level == 2 else 0.9)
	_day_accum += delta
	if _day_accum >= interval:
		_day_accum = 0.0
		advance_day()


## Ends the day, unless the owner is skippering a trip and today's sea day
## has not been fished: then the clock pauses and asks first (#28).
func advance_day() -> void:
	if sim.needs_owner_sea_day():
		_modal.show_sea_day(sim.owner_sea_day_info())
		return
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
		_modal.show_fishing_choice()
		return
	if not _panels.has(panel_id):
		push_warning("HarborHUD: unknown panel '%s'" % panel_id)
		return
	var panel: HudPanel = _panels[panel_id]
	if _active_panel == panel_id and panel.is_open():
		close_panel()
		return
	if _active_panel != "" and _panels.has(_active_panel):
		(_panels[_active_panel] as HudPanel).close(true)
	_active_panel = panel_id
	panel.open()
	if not _drawer_open:
		_open_drawer()


func close_panel() -> void:
	var had_panel := _active_panel != ""
	if had_panel and _panels.has(_active_panel):
		(_panels[_active_panel] as HudPanel).close()
	_active_panel = ""
	if had_panel and _drawer_open:
		_close_drawer()


func _open_drawer() -> void:
	_drawer_open = true
	_drawer_layer.visible = true
	_drawer_backdrop.visible = true
	_kill_drawer_tween()
	_drawer_box.position.x = DRAWER_LEFT - DRAWER_SLIDE
	_drawer_box.modulate.a = 0.0
	_drawer_backdrop.modulate.a = 0.0
	_drawer_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_drawer_tween.tween_property(_drawer_box, "position:x", DRAWER_LEFT, DRAWER_IN_TIME)
	_drawer_tween.tween_property(_drawer_box, "modulate:a", 1.0, DRAWER_IN_TIME)
	_drawer_tween.tween_property(_drawer_backdrop, "modulate:a", 1.0, DRAWER_IN_TIME)


func _close_drawer() -> void:
	_drawer_open = false
	_kill_drawer_tween()
	_drawer_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_drawer_tween.tween_property(_drawer_box, "position:x", DRAWER_LEFT - DRAWER_SLIDE, DRAWER_OUT_TIME)
	_drawer_tween.tween_property(_drawer_box, "modulate:a", 0.0, DRAWER_OUT_TIME)
	_drawer_tween.tween_property(_drawer_backdrop, "modulate:a", 0.0, DRAWER_OUT_TIME)
	_drawer_tween.chain().tween_callback(_finish_drawer_close)


func _finish_drawer_close() -> void:
	if _drawer_open:
		return
	_drawer_layer.visible = false
	_drawer_backdrop.visible = false
	_drawer_box.position.x = DRAWER_LEFT
	_drawer_box.modulate.a = 1.0
	_drawer_backdrop.modulate.a = 1.0


func _kill_drawer_tween() -> void:
	if _drawer_tween != null and _drawer_tween.is_valid():
		_drawer_tween.kill()
	_drawer_tween = null


func _on_drawer_backdrop_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		close_panel()


func get_panel(panel_id: String) -> HudPanel:
	return _panels.get(panel_id, null)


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

	var level := sim.angler.level()
	var xp_now := sim.angler.xp_in_level()
	var xp_span := SimAngler.xp_for_level(level + 1) - SimAngler.xp_for_level(level) if level < SimAngler.MAX_LEVEL else 0
	_level_lbl.text = "Lv.%d" % level
	(_level_lbl.get_parent() as Control).tooltip_text = "Angler level %d. %s Logbook (J)." % [
		level, "Maximum level." if level >= SimAngler.MAX_LEVEL else "%d/%d XP to level %d." % [xp_now, xp_span, level + 1],
	]
	var xp_line := "Level %d: maximum" % level if level >= SimAngler.MAX_LEVEL else "Level %d: %d/%d XP" % [level, xp_now, xp_span]
	var points := sim.angler.perk_points()
	_angler_card_lbl.text = "%s\n%d unspent perk point%s\nRod T%d, Reel T%d, Line T%d" % [
		xp_line, points, "" if points == 1 else "s",
		sim.gear.tier("rod"), sim.gear.tier("reel"), sim.gear.tier("line"),
	]
	var rod_ready := sim.quests.master_rod_ready() and sim.gear.next_tier("rod") == 4
	_perk_badge.visible = points > 0 or rod_ready
	_perk_badge_lbl.text = str(points) if points > 0 else "!"
	if points > 0:
		_perk_badge.tooltip_text = "%d unspent perk point%s. Open the Logbook (J)." % [points, "" if points == 1 else "s"]
	else:
		_perk_badge.tooltip_text = "Gunnar's master rod is ready to claim in the Net Loft (L)."

	if sim.active_trip.is_empty():
		_trip_card_lbl.text = "Idle at berth\nClick Boat or Plan Trip to sail."
	else:
		_trip_card_lbl.text = "%s\n%s — %d day(s) left" % [
			str(sim.active_trip["ground_name"]),
			str(sim.active_trip["phase"]).capitalize(),
			int(sim.active_trip["days_remaining"]),
		]
		if str(sim.active_trip.get("skipper", "")) == SimFleet.OWNER:
			var held: Array = sim.active_trip.get("sea_catches", [])
			# One extra line at most, so the five right-column cards fit at 720p.
			if sim.needs_owner_sea_day():
				_trip_card_lbl.text += "\nOwner: %d fish — press F to fish" % held.size()
			else:
				_trip_card_lbl.text += "\nOwner skipper (%d fish in hold)" % held.size()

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

	if _harbor_card_lbl != null:
		_harbor_card_lbl.text = _harbor_card_text()

	if _goals_lbl != null:
		var g_lines: Array[String] = []
		for g in sim.get_goals():
			g_lines.append(str(g["label"]))
		_goals_lbl.text = "\n".join(g_lines)
		_rebuild_goal_rows()

	if _active_panel != "" and _panels.has(_active_panel):
		(_panels[_active_panel] as HudPanel).refresh()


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
	_level_lbl = _make_stat_pill(stats_hbox, "Lv.1", "perk", "Angler level 1. Logbook (J).")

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
	step_btn.pressed.connect(advance_day)
	tr_box.add_child(step_btn)

	tr_box.add_child(VSeparator.new())
	var save_btn := Button.new()
	save_btn.name = "SaveLoadButton"
	save_btn.icon = HudIcons.get_icon("save")
	save_btn.tooltip_text = "Save / load (3 slots + autosave)"
	save_btn.pressed.connect(func() -> void: open_panel("saves"))
	tr_box.add_child(save_btn)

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
	_build_views_card(left_col)

	var mid_spacer := Control.new()
	mid_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_row.add_child(mid_spacer)

	var right_col := VBoxContainer.new()
	right_col.name = "RightCol"
	right_col.custom_minimum_size = Vector2(264, 0)
	right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Compact gap so the five live cards fit above the dock at 1280x720.
	right_col.add_theme_constant_override("separation", 6)
	mid_row.add_child(right_col)

	_trip_card_lbl = _add_titled_card(right_col, "TripCard", "Active Trip")
	_harbor_card_lbl = _add_titled_card(right_col, "HarborCard", "Harbor")
	_stock_card_lbl = _add_titled_card(right_col, "StockCard", "Cold Store & Smoker")
	_market_card_lbl = _add_titled_card(right_col, "MarketCard", "Market & Buyers")
	_angler_card_lbl = _add_titled_card(right_col, "AnglerCard", "Angler")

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
	dock_hbox.add_theme_constant_override("separation", 6)
	dock_panel.add_child(dock_hbox)

	for spec in [
		["Plan Trip", "trip", false, "boat"],
		["Go Fishing (F)", "fish", true, "fish"],
		["Market & Sell", "market", false, "market"],
		["Cold Store", "stock", false, "crate"],
		["Logbook (J)", "journal", false, "book"],
		["Staff", "staff", false, "staff"],
		["Net Loft (L)", "netloft", false, "net"],
		["Harbor (H)", "build", false, "harbor"],
	]:
		var btn := Button.new()
		btn.text = spec[0]
		btn.icon = HudIcons.get_icon(spec[3], Color.WHITE if bool(spec[2]) else Color(0, 0, 0, 0))
		btn.custom_minimum_size = Vector2(0, 42)
		btn.add_theme_font_size_override("font_size", 14)
		btn.add_theme_constant_override("icon_max_width", 18)
		if bool(spec[2]):
			_style_primary_button(btn)
		var pid: String = spec[1]
		btn.pressed.connect(func() -> void: open_panel(pid))
		if pid == "journal":
			btn.tooltip_text = "Logbook (J): fish journal and angler perks"
		elif pid == "netloft":
			btn.tooltip_text = "Net Loft (L): gear, lures and bait"
		elif pid == "build":
			btn.tooltip_text = "Harbor (H): harbor tiers, plots and buildings"
		dock_hbox.add_child(btn)
		if pid == "journal":
			_perk_badge = PanelContainer.new()
			_perk_badge.name = "PerkBadge"
			_perk_badge.visible = false
			_perk_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var badge_style := StyleBoxFlat.new()
			badge_style.bg_color = ACCENT_ORANGE
			badge_style.border_color = ACCENT_ORANGE_HOVER
			badge_style.set_border_width_all(1)
			badge_style.set_corner_radius_all(8)
			badge_style.content_margin_left = 6.0
			badge_style.content_margin_right = 6.0
			badge_style.content_margin_top = 1.0
			badge_style.content_margin_bottom = 2.0
			_perk_badge.add_theme_stylebox_override("panel", badge_style)
			_perk_badge_lbl = Label.new()
			_perk_badge_lbl.add_theme_font_override("font", HEADING_FONT)
			_perk_badge_lbl.add_theme_font_size_override("font_size", 11)
			_perk_badge_lbl.add_theme_color_override("font_color", Color.WHITE)
			_perk_badge.add_child(_perk_badge_lbl)
			dock_hbox.add_child(_perk_badge)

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

	# --- LEFT DRAWER (management panels; the top bar stays clear) ---
	_drawer_layer = Control.new()
	_drawer_layer.name = "DrawerLayer"
	_drawer_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawer_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drawer_layer.visible = false
	add_child(_drawer_layer)

	_drawer_backdrop = ColorRect.new()
	_drawer_backdrop.name = "DrawerBackdrop"
	_drawer_backdrop.color = Color(0.11, 0.17, 0.19, 0.08)
	_drawer_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_drawer_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drawer_backdrop.offset_top = DRAWER_TOP
	_drawer_backdrop.offset_bottom = -DRAWER_BOTTOM
	_drawer_backdrop.visible = false
	_drawer_backdrop.gui_input.connect(_on_drawer_backdrop_input)
	_drawer_layer.add_child(_drawer_backdrop)

	_drawer_box = VBoxContainer.new()
	_drawer_box.name = "DrawerBox"
	_drawer_box.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_drawer_box.offset_left = DRAWER_LEFT
	_drawer_box.offset_right = DRAWER_LEFT + DRAWER_WIDTH
	_drawer_box.offset_top = DRAWER_TOP
	_drawer_box.offset_bottom = -DRAWER_BOTTOM
	_drawer_box.add_theme_constant_override("separation", 0)
	_drawer_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawer_layer.add_child(_drawer_box)

	for panel in [PlanTripPanel.new(), MarketPanel.new(), StockPanel.new(), FishJournalPanel.new(), CrewPanel.new(), BuildPanel.new(), SavesPanel.new(), NetLoftPanel.new(), BoatShedPanel.new()]:
		_drawer_box.add_child(panel)
		panel.setup(self, sim)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_panels[panel.panel_id] = panel

	# --- CENTERED MODAL (above the drawer) ---
	var center_layer := CenterContainer.new()
	center_layer.name = "CenterOverlays"
	center_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center_layer)

	_modal = HudModal.new()
	center_layer.add_child(_modal)
	_modal.setup(self, sim)
	_modal.opened.connect(func() -> void: set_speed(0))
	_modal.festival_entry_chosen.connect(func() -> void: festival_fishing_requested.emit())
	_modal.fishing_spot_chosen.connect(choose_fishing)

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


## Mouse controls for the three diorama camera bookmarks (keys 1-3 on the camera).
func _build_views_card(parent: VBoxContainer) -> void:
	var pc := PanelContainer.new()
	pc.name = "ViewsCard"
	parent.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	pc.add_child(vb)
	var title := Label.new()
	title.text = "Camera Views"
	title.add_theme_font_override("font", HEADING_FONT)
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", ACCENT_ORANGE)
	vb.add_child(title)
	for spec in [
		["cove", "Cove", "wave", "1"],
		["town", "Town", "town", "2"],
		["headland", "Headland", "lighthouse", "3"],
	]:
		var bookmark := str(spec[0])
		var btn := Button.new()
		btn.name = "View_%s" % bookmark
		btn.text = "%s (%s)" % [str(spec[1]), str(spec[3])]
		btn.icon = HudIcons.get_icon(str(spec[2]))
		btn.custom_minimum_size = Vector2(0, 42)
		btn.tooltip_text = "Jump the camera to the %s view (%s)" % [bookmark, str(spec[3])]
		btn.pressed.connect(func() -> void: bookmark_requested.emit(bookmark))
		vb.add_child(btn)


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
	body.add_theme_constant_override("line_spacing", 0)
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


## Starts hand fishing at a spot ("pier" or "boat"); the spot modal calls this.
func choose_fishing(mode: String) -> void:
	go_fishing_requested.emit(mode)


## J and the dock: the Fish Journal tab.
func show_journal() -> void:
	_open_logbook(false)


## P: the Angler perk tab.
func show_angler() -> void:
	_open_logbook(true)


func _open_logbook(angler: bool) -> void:
	var panel := get_panel("journal") as FishJournalPanel
	if panel == null:
		return
	if _active_panel == "journal" and panel.is_open():
		if angler:
			panel.show_angler()
		else:
			panel.show_journal()
		return
	open_panel("journal")
	if angler:
		panel.show_angler()
	else:
		panel.show_journal()


func show_festival_outcome(outcome: Dictionary) -> void:
	_modal.show_festival_outcome(outcome)


## Tier construction finished: reveal modal, one toast and a refresh. Only the
## sim signal triggers this, so loading a save never pops the modal.
func _on_harbor_tier_completed(tier_info: Dictionary) -> void:
	tier_reveal_requested.emit(tier_info)
	var opened_plots: Array[String] = []
	var raw_plots: Variant = tier_info.get("unlocks_plots", [])
	if typeof(raw_plots) == TYPE_ARRAY:
		for raw_id in (raw_plots as Array):
			var plot := sim.get_plot(str(raw_id))
			if not plot.is_empty():
				opened_plots.append("Plot %s (%s)" % [str(plot.get("label", "")), str(plot.get("name", ""))])
	if _modal != null and _modal.visible:
		# Do not clobber an event/festival/trip modal that opened earlier in the same day.
		_pending_tier_reveals.append({"info": tier_info.duplicate(true), "plots": opened_plots})
	else:
		_modal.show_tier_reveal(tier_info, opened_plots)
	show_toast("Harbor upgraded to %s!" % str(tier_info.get("name", "the next tier")))
	refresh()


## Two short lines for the live Harbor card: tier and what is happening next.
func _harbor_card_text() -> String:
	var tier_num := sim.get_harbor_tier()
	var tier_count := maxi(sim.get_tiers().size(), tier_num)
	var info := sim.get_tier_info(tier_num)
	var tier_name := str(info.get("name", "Tier %d" % tier_num))
	var lines: Array[String] = ["Tier %d of %d: %s" % [tier_num, tier_count, tier_name]]
	if sim.is_constructing():
		var cons := sim.get_construction()
		var cons_info: Dictionary = {}
		var raw_info: Variant = cons.get("info", {})
		if typeof(raw_info) == TYPE_DICTIONARY:
			cons_info = raw_info as Dictionary
		lines.append("Building %s — %d of %d days left" % [
			str(cons_info.get("name", "tier")), int(cons.get("days_left", 0)), int(cons.get("days_total", 0)),
		])
		return "\n".join(lines)
	var next_info := sim.get_next_tier_info()
	if next_info.is_empty():
		lines.append("Top tier — %s" % tier_name)
	elif bool(sim.can_upgrade_tier().get("ok", false)):
		lines.append("Ready: build the %s" % str(next_info.get("name", "next tier")))
	else:
		lines.append("Next: %s — %s" % [str(next_info.get("name", "next tier")), _tier_shortfall()])
	return "\n".join(lines)


## The first unmet tier requirement in a few words, for the Harbor card.
func _tier_shortfall() -> String:
	for req: Dictionary in sim.get_tier_requirements():
		if bool(req.get("met", false)):
			continue
		var kind := str(req.get("kind", ""))
		if kind == "money":
			var short := maxf(0.0, float(req.get("required", 0.0)) - float(req.get("current", 0.0)))
			return "$%s short" % _with_commas(int(ceil(short)))
		if kind == "reputation":
			return "Rep %s needed" % str(req.get("label", "")).replace("Reputation ", "")
		return "%s needed" % str(req.get("label", "requirement"))
	return "Upgrade available"


func _with_commas(amount: int) -> String:
	var negative := amount < 0
	var digits := str(absi(amount))
	var out := ""
	for i in range(digits.length()):
		if i > 0 and (digits.length() - i) % 3 == 0:
			out += ","
		out += digits.substr(i, 1)
	return ("-" if negative else "") + out

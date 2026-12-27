class_name PlanTripPanel
extends HudPanel
## Plan Trip as a nautical sea chart with a comparison table and a paper trip ticket (#232):
##  - Warm wood-framed harbor-object shell with Alfa Slab One title and shared close button
##  - Top: interactive parchment Mini Sea Chart with clickable numbered ground pins,
##    coastal silhouettes (Lyngvik, Saltbridge, Kestrel Rock), compass rose, curved
##    dashed crimson route, and "Full chart (M)" shortcut
##  - Middle: Compare-First ground table showing Time, Cost, Catch, Storm, Grade and
##    Safest / Most fish marks for every ground without clicking
##  - Bottom: cream paper trip ticket split by a vertical perforated tear line:
##    boat + fitted parts + Skipper/Deckhand portrait tiles on the left,
##    selected ground dispatch + repeat trips + single orange Set sail button on the right.

const TIMBER_WELL := Color("#54351F")
const TIMBER_RIM := Color("#2C190C")
const BADGE_SAFEST := Color("#277270")
const BADGE_SAFEST_CB := Color("#1B5A96")
const BADGE_MOST_FISH := Color("#1E6B47")
const BADGE_MOST_FISH_CB := Color("#1E657A")
const BADGE_LOCKED := Color("#5A6264")
const BADGE_TAG := Color("#3E5863")
const ROW_SELECTED_BG := Color("#FFF8E0")
const ROW_HOVER_BG := Color(0.86, 0.78, 0.62, 0.30)
const ROW_RULE := Color("#DFD1B4")
const CHIP_BG := Color("#FBF5E6")
const CHIP_BORDER := Color("#A89677")
const PORTRAIT_BG := Color("#DCE8EB")
const PORTRAIT_BORDER := Color("#8B999C")
const WARN_CB := Color("#9E4B00")
const GOOD_CB := Color("#1B5A96")

const COL_TIME_W := 48.0
const COL_COST_W := 44.0
const COL_CATCH_W := 74.0
const COL_STORM_W := 40.0
const COL_GRADE_W := 42.0

const SELL_RULES := [
	["best_buyer", "Best buyer"],
	["keep", "Keep stock"],
	["smoke", "Smoke"],
	["auction", "Auction"],
]

var _boat_id: String = SimFleet.DEFAULT_BOAT_ID
var _selected_ground: String = ""
var _skipper_id: String = ""
var _deckhands: Dictionary = {} # deckhand id -> picked (default true)
var _so_sell_rule: String = "best_buyer"


func _init() -> void:
	panel_id = "trip"


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	super.setup(p_hud, p_sim)
	var parts := use_object_shell("wood_frame", "wood_frame", {"frame_pad": 9.0, "body_pad_x": 0.0, "body_pad_y": 0.0})
	_style_timber_well(parts)


func _style_timber_well(parts: Dictionary) -> void:
	var header := parts.get("header") as PanelContainer
	if header != null:
		var hsb := StyleBoxFlat.new()
		hsb.bg_color = TIMBER_WELL
		hsb.border_color = TIMBER_RIM
		hsb.border_width_left = 2
		hsb.border_width_right = 2
		hsb.border_width_top = 2
		hsb.border_width_bottom = 0
		hsb.content_margin_left = 10.0
		hsb.content_margin_right = 10.0
		hsb.content_margin_top = 5.0
		hsb.content_margin_bottom = 3.0
		header.add_theme_stylebox_override("panel", hsb)

	var title_lbl := get_title_label()
	if title_lbl != null:
		title_lbl.add_theme_font_size_override("font_size", 24)
		title_lbl.add_theme_color_override("font_color", HarborKit.PAPER_BG)

	var close_btn := get_close_button()
	if close_btn != null:
		close_btn.custom_minimum_size = Vector2(30, 30)

	var body := parts.get("body") as PanelContainer
	if body != null:
		var bsb := StyleBoxFlat.new()
		bsb.bg_color = TIMBER_WELL
		bsb.border_color = TIMBER_RIM
		bsb.border_width_left = 2
		bsb.border_width_right = 2
		bsb.border_width_top = 0
		bsb.border_width_bottom = 2
		bsb.content_margin_left = 8.0
		bsb.content_margin_right = 8.0
		bsb.content_margin_top = 2.0
		bsb.content_margin_bottom = 8.0
		body.add_theme_stylebox_override("panel", bsb)

	if bottom_slot != null:
		bottom_slot.visible = false


func get_title() -> String:
	return "Plan Trip"


func get_selected_ground() -> String:
	return _selected_ground


## Selects a fishing ground and updates the chart route and trip ticket.
func select_ground(ground_id: String) -> void:
	if ground_id == "":
		return
	_selected_ground = ground_id
	if visible:
		refresh()


## Selects one ground, scrolls to its comparison row, and pulses it briefly (used by QuestJump).
func highlight_ground(ground_id: String) -> void:
	if ground_id == "":
		return
	select_ground(ground_id)
	if visible:
		QuestJump.scroll_and_pulse.call_deferred(self, "GroundCard_%s" % ground_id)


func _state_signature() -> String:
	if sim == null:
		return ""
	var parts := PackedStringArray([
		sim.view_harbor().id, _boat_id, _selected_ground, _skipper_id, _so_sell_rule,
		"%.2f" % sim.money, str(sim.know_how), str(sim.calendar.total_days),
		str(sim.weather.to_dict()) if sim.weather != null else "",
		str(sim.weather.get_forecast()) if sim.weather != null else "",
		"1" if sim.is_owner_at_sea() else "0",
		str(sim.owner_sea_day_info()) if sim.is_owner_at_sea() else "",
		str(sim.fleet.owner_busy_reason()),
		str(sim.fleet.to_dict()), str(sim.crew.to_dict()), str(sim.unlocks.to_dict()),
		str(sim.town.to_dict()) if sim.town != null else "",
		str(sim.pots.to_dict()), "1" if panel_colorblind() else "0", panel_locale(),
	])
	for dk: Variant in _deckhands:
		parts.append("d:%s:%s" % [str(dk), "1" if bool(_deckhands[dk]) else "0"])
	for g: Dictionary in sim.fleet.available_grounds():
		var gid := str(g["id"])
		parts.append("g:%s:%s:%.1f" % [
			gid, "1" if sim.is_ground_unlocked(gid) else "0",
			sim.ecology.get_ground_stock_avg(gid) if sim.ecology != null else 100.0,
		])
	return "|".join(parts)


func _build(_box: VBoxContainer) -> void:
	content.add_theme_constant_override("separation", 5)
	var crew := sim.crew
	if sim.fleet.get_boat(_boat_id).is_empty():
		_boat_id = str(sim.fleet.boats[0]["id"]) if not sim.fleet.boats.is_empty() else SimFleet.DEFAULT_BOAT_ID
	var boat_id := _boat_id
	var boat := sim.fleet.get_boat(boat_id)
	var boat_hull := str(boat.get("hull", "skiff"))

	# Collect eligible skippers and deckhands for the selected boat.
	var skippers: Array[Dictionary] = []
	var deckhands: Array[Dictionary] = []
	var free_skippers: int = 0
	for m in sim.hired_staff:
		var role := str(m.get("role", ""))
		var mid := str(m["id"])
		if role == "skipper" or (role == "deckhand" and crew.can_skipper_hull(mid, boat_hull)):
			skippers.append(m)
			if not crew.is_busy(mid):
				free_skippers += 1
		if role == "deckhand":
			deckhands.append(m)

	if _skipper_id != SimFleet.OWNER and (_skipper_id == "" or not crew.is_hired(_skipper_id) or crew.is_busy(_skipper_id) or not crew.can_skipper_hull(_skipper_id, boat_hull)):
		var avail_sk := crew.get_available("skipper")
		_skipper_id = crew.best_skipper_id(avail_sk)

	var picked := _pick_deckhands(deckhands)
	var check := sim.can_launch_trip(boat_id, _skipper_id, picked)
	var shared_reasons: Array = check.get("reasons", [])

	# Resolve available grounds for the active harbor and validate _selected_ground.
	var grounds := sim.fleet.available_grounds()
	_ensure_selected_ground(grounds)

	# Precompute forecasts and comparison badges across every ground (Compare First).
	var rows: Array[Dictionary] = []
	var safest_gid := ""
	var safest_storm := 999.0
	var most_fish_gid := ""
	var most_fish_yield := -1
	var unlocked_count := 0

	for g in grounds:
		var gid := str(g["id"])
		var unlocked := sim.is_ground_unlocked(gid)
		var forecast: Dictionary = sim.fleet.trip_forecast(gid, _skipper_id, picked, boat_id, {})
		var ground_reasons: Array = (forecast.get("reasons", shared_reasons) as Array).duplicate()
		if not unlocked:
			ground_reasons = [sim.fleet.ground_lock_reason(gid)]
		var can_sail := unlocked and bool(forecast.get("ok", check["ok"]))
		var storm := float(forecast.get("storm_odds", 0.0))
		var exp_yield := int(forecast.get("expected_yield", 0))
		if unlocked:
			unlocked_count += 1
			if storm < safest_storm:
				safest_storm = storm
				safest_gid = gid
			if exp_yield > most_fish_yield:
				most_fish_yield = exp_yield
				most_fish_gid = gid
		rows.append({
			"ground": g,
			"id": gid,
			"name": str(g.get("name", gid)),
			"unlocked": unlocked,
			"forecast": forecast,
			"reasons": ground_reasons,
			"can_sail": can_sail,
		})

	if unlocked_count < 2:
		safest_gid = ""
		most_fish_gid = ""
	elif safest_gid == most_fish_gid:
		most_fish_gid = ""

	# 1. Top: Interactive Mini Sea Chart
	content.add_child(_build_mini_chart_section(rows))

	# 2. Middle: Ground Comparison Table
	content.add_child(_build_comparison_table(rows, safest_gid, most_fish_gid))

	# 3. Bottom: Cream Paper Trip Ticket
	var sel_row: Dictionary = _find_row(rows, _selected_ground)
	content.add_child(_build_trip_ticket(boat_id, boat, crew, skippers, deckhands, free_skippers, picked, sel_row))


func _ensure_selected_ground(grounds: Array[Dictionary]) -> void:
	if grounds.is_empty():
		_selected_ground = ""
		return
	for g in grounds:
		if str(g["id"]) == _selected_ground:
			return
	for g in grounds:
		if sim.is_ground_unlocked(str(g["id"])):
			_selected_ground = str(g["id"])
			return
	_selected_ground = str(grounds[0]["id"])


func _find_row(rows: Array[Dictionary], gid: String) -> Dictionary:
	for r in rows:
		if str(r["id"]) == gid:
			return r
	return rows[0] if not rows.is_empty() else {}


## The deckhands chosen by hand, then free ones until the boat is full.
func _pick_deckhands(deckhands: Array[Dictionary]) -> Array:
	var chosen: Array = []
	var spare: Array = []
	for m in deckhands:
		var mid := str(m["id"])
		if mid == _skipper_id or sim.crew.is_busy(mid):
			continue
		if not _deckhands.has(mid):
			spare.append(mid)
		elif bool(_deckhands[mid]):
			chosen.append(mid)
	return (chosen + spare).slice(0, sim.fleet.get_max_deckhands(_boat_id))


## Picks or drops one deckhand. On a full boat the last one picked makes room.
func _toggle_deckhand(staff_id: String, picked: Array) -> void:
	var next := picked.duplicate()
	if next.has(staff_id):
		next.erase(staff_id)
	else:
		if next.size() >= sim.fleet.get_max_deckhands(_boat_id):
			next.pop_back()
		next.append(staff_id)
	for m in sim.hired_staff:
		if str(m.get("role", "")) == "deckhand":
			_deckhands[str(m["id"])] = next.has(str(m["id"]))
	refresh()


## "Skipper and 1 to 2 deckhands": who the boat needs and how many it takes.
static func crew_need_text(min_dh: int, max_dh: int) -> String:
	if max_dh <= 0:
		return "Takes a skipper"
	if min_dh == 0:
		return Loc.f("Takes a skipper and up to %d deckhand%s", [max_dh, "" if max_dh == 1 else "s"])
	var count := str(min_dh) if min_dh == max_dh else Loc.f("%d to %d", [min_dh, max_dh])
	return Loc.f("Takes a skipper and %s deckhand%s", [count, "" if max_dh == 1 else "s"])


# --- Section 1: Interactive Mini Sea Chart ---

func _build_mini_chart_section(rows: Array[Dictionary]) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.name = "MiniSeaChartFrame"
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = TIMBER_RIM
	fsb.border_color = TIMBER_RIM
	fsb.set_border_width_all(2)
	fsb.set_corner_radius_all(3)
	fsb.content_margin_left = 0.0
	fsb.content_margin_right = 0.0
	fsb.content_margin_top = 0.0
	fsb.content_margin_bottom = 0.0
	frame.add_theme_stylebox_override("panel", fsb)

	var host := Control.new()
	host.custom_minimum_size = Vector2(0, 134)
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.clip_contents = true
	frame.add_child(host)

	var chart := _MiniSeaChart.new()
	chart.name = "MiniSeaChart"
	chart.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	chart.sim = sim
	chart.rows = rows
	chart.selected_ground = _selected_ground
	chart.ground_clicked.connect(func(gid: String) -> void:
		select_ground(gid)
	)
	host.add_child(chart)

	var full_btn := Button.new()
	full_btn.name = "OpenFullChartBtn"
	full_btn.text = "Full chart (M)"
	full_btn.theme_type_variation = &"HarborButton"
	full_btn.add_theme_font_size_override("font_size", 12)
	full_btn.tooltip_text = "Open the full Sea Chart (M)"
	_compact_button_padding(full_btn, 10.0, 3.0, 4.0)
	full_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	full_btn.offset_left = 8.0
	full_btn.offset_bottom = -8.0
	full_btn.offset_top = -34.0
	full_btn.offset_right = 132.0
	full_btn.grow_horizontal = Control.GROW_DIRECTION_END
	full_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	full_btn.pressed.connect(func() -> void: hud.open_sea_chart())
	host.add_child(full_btn)

	return frame


# --- Section 2: Ground Comparison Table ---

func _build_comparison_table(rows: Array[Dictionary], safest_gid: String, most_fish_gid: String) -> PanelContainer:
	var block := _paper_block(0.0, 0.0)
	block.name = "GroundComparisonTable"
	var body := block.get_meta("body") as VBoxContainer
	body.add_theme_constant_override("separation", 0)

	# Header row
	var hdr_wrap := PanelContainer.new()
	hdr_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.95, 0.90, 0.79, 0.45)
	hsb.border_color = ROW_RULE
	hsb.border_width_bottom = 1
	hsb.content_margin_left = 10.0
	hsb.content_margin_right = 14.0
	hsb.content_margin_top = 4.0
	hsb.content_margin_bottom = 4.0
	hdr_wrap.add_theme_stylebox_override("panel", hsb)
	body.add_child(hdr_wrap)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 4)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_wrap.add_child(hdr)

	var spot_hdr := _label(hdr, "", 11, false, HarborKit.INK_MUTED_DARK)
	spot_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_col_header(hdr, "Time", COL_TIME_W)
	_col_header(hdr, "Cost", COL_COST_W)
	_col_header(hdr, "Catch", COL_CATCH_W)
	_col_header(hdr, "Storm", COL_STORM_W)
	_col_header(hdr, "Grade", COL_GRADE_W)

	# Data rows (scrolls cleanly inside table when > 4 grounds so the trip ticket stays in view)
	var rows_host: VBoxContainer = body
	if rows.size() > 4:
		var tscroll := ScrollContainer.new()
		tscroll.name = "GroundTableScroll"
		tscroll.custom_minimum_size = Vector2(0, 114)
		tscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tscroll.follow_focus = true
		body.add_child(tscroll)
		rows_host = VBoxContainer.new()
		rows_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows_host.add_theme_constant_override("separation", 0)
		tscroll.add_child(rows_host)

	var sel_row_ctrl: Control = null
	for i in range(rows.size()):
		var r := rows[i]
		var gid := str(r["id"])
		var badge_kind := ""
		if not bool(r["unlocked"]):
			badge_kind = "locked"
		elif gid == safest_gid:
			badge_kind = "safest"
		elif gid == most_fish_gid:
			badge_kind = "most_fish"
		var row_ctrl := _build_ground_row(i + 1, r, gid == _selected_ground, badge_kind, i == rows.size() - 1)
		rows_host.add_child(row_ctrl)
		if gid == _selected_ground:
			sel_row_ctrl = row_ctrl

	if rows.size() > 4 and sel_row_ctrl != null:
		var tscroll_ref := body.find_child("GroundTableScroll", false, false) as ScrollContainer
		if tscroll_ref != null:
			tscroll_ref.ensure_control_visible.call_deferred(sel_row_ctrl)

	return block


func _col_header(parent: Node, title: String, width: float) -> void:
	var l := _label(parent, title, 11, false, HarborKit.INK_MUTED_DARK)
	l.custom_minimum_size = Vector2(width, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _build_ground_row(index_num: int, row_data: Dictionary, selected: bool, badge_kind: String, is_last: bool) -> PanelContainer:
	var gid := str(row_data["id"])
	var gname := str(row_data["name"])
	var unlocked := bool(row_data["unlocked"])
	var forecast: Dictionary = row_data["forecast"] as Dictionary
	var reasons: Array = row_data["reasons"] as Array

	var outer := PanelContainer.new()
	outer.name = "GroundCard_%s" % gid
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.mouse_filter = Control.MOUSE_FILTER_PASS

	var osb := StyleBoxFlat.new()
	osb.content_margin_left = 0.0
	osb.content_margin_right = 0.0
	osb.content_margin_top = 0.0
	osb.content_margin_bottom = 0.0
	if selected:
		osb.bg_color = HarborKit.SELECT_YELLOW
		osb.border_color = HarborKit.INK_DARK
		osb.set_border_width_all(2)
		osb.set_corner_radius_all(3)
		osb.content_margin_left = 3.0
		osb.content_margin_right = 3.0
		osb.content_margin_top = 3.0
		osb.content_margin_bottom = 3.0
	else:
		osb.bg_color = Color(0, 0, 0, 0)
		osb.draw_center = false
		osb.border_color = ROW_RULE
		osb.border_width_bottom = 0 if is_last else 1
	outer.add_theme_stylebox_override("panel", osb)

	var inner := PanelContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var isb := StyleBoxFlat.new()
	isb.bg_color = ROW_SELECTED_BG if selected else Color(0, 0, 0, 0)
	isb.draw_center = selected
	isb.set_border_width_all(0)
	isb.content_margin_left = 6.0 if selected else 10.0
	isb.content_margin_right = 10.0 if selected else 14.0
	isb.content_margin_top = 2.0 if selected else 4.0
	isb.content_margin_bottom = 2.0 if selected else 4.0
	inner.add_theme_stylebox_override("panel", isb)
	outer.add_child(inner)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(hb)

	var ink := HarborKit.INK_DARK if unlocked else HarborKit.INK_MUTED_DARK

	# Left cell: index + ground name + badge
	var spot_box := HBoxContainer.new()
	spot_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spot_box.add_theme_constant_override("separation", 5)
	spot_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(spot_box)

	var num_lbl := _label(spot_box, str(index_num), 12, true, HarborKit.INK_MUTED_DARK if not selected else HarborKit.INK_DARK)
	num_lbl.custom_minimum_size = Vector2(13, 0)

	var name_lbl := _label(spot_box, gname, 12, true, ink)
	name_lbl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	if badge_kind != "":
		spot_box.add_child(_comparison_badge(badge_kind))

	var spot_spacer := Control.new()
	spot_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spot_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spot_box.add_child(spot_spacer)

	# Metric columns
	var days := int(forecast.get("days", int((row_data["ground"] as Dictionary).get("sea_days", 2))))
	var cost := float(forecast.get("total_cost", 0.0))
	var expected := int(forecast.get("expected_yield", 0))
	var ymin := int(forecast.get("expected_yield_min", expected))
	var ymax := int(forecast.get("expected_yield_max", expected))
	var storm_pct := int(round(float(forecast.get("storm_odds", 0.0)) * 100.0))
	var grade := str(forecast.get("expected_grade", "B"))

	var time_txt := "1 day" if days == 1 else Loc.f("%d days", days)
	_col_value(hb, time_txt, COL_TIME_W, ink, false)
	_col_value(hb, Money.text(cost), COL_COST_W, ink, true)
	_col_value(hb, Loc.f("%d to %d", [ymin, ymax]), COL_CATCH_W, ink, false)
	_col_value(hb, "%d%%" % storm_pct, COL_STORM_W, ink, false)
	_col_value(hb, grade, COL_GRADE_W, ink, true)

	# Clickable / keyboard-focusable row hit button
	var hit := Button.new()
	hit.name = "GroundRowHit_%s" % gid
	hit.text = ""
	hit.focus_mode = Control.FOCUS_ALL
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if not unlocked and not reasons.is_empty():
		hit.tooltip_text = str(reasons[0])
	else:
		hit.tooltip_text = Loc.f("Select %s", gname)
	var empty_sb := StyleBoxFlat.new()
	empty_sb.bg_color = Color(0, 0, 0, 0)
	empty_sb.draw_center = false
	var hov_sb := StyleBoxFlat.new()
	hov_sb.bg_color = Color(0, 0, 0, 0) if selected else ROW_HOVER_BG
	hov_sb.draw_center = not selected
	hit.add_theme_stylebox_override("normal", empty_sb)
	hit.add_theme_stylebox_override("hover", hov_sb)
	hit.add_theme_stylebox_override("pressed", hov_sb)
	hit.add_theme_stylebox_override("hover_pressed", hov_sb)
	hit.add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))
	hit.pressed.connect(func() -> void: select_ground(gid))
	outer.add_child(hit)

	# Selected circular tick badge anchored cleanly inside the right edge
	if selected:
		var badge_layer := Control.new()
		badge_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var tick := HarborKit.make_tick_badge(18.0)
		tick.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
		tick.offset_left = -20.0
		tick.offset_right = -2.0
		tick.offset_top = -9.0
		tick.offset_bottom = 9.0
		badge_layer.add_child(tick)
		outer.add_child(badge_layer)

	return outer


func _col_value(parent: Node, text: String, width: float, color: Color, bold: bool) -> void:
	var l := _label(parent, text, 12, bold, color)
	l.custom_minimum_size = Vector2(width, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func _comparison_badge(kind: String) -> PanelContainer:
	var cb := _is_colorblind()
	var bg := BADGE_TAG
	var text := ""
	var icon_name := ""
	match kind:
		"safest":
			bg = BADGE_SAFEST_CB if cb else BADGE_SAFEST
			text = "Safest"
		"most_fish":
			bg = BADGE_MOST_FISH_CB if cb else BADGE_MOST_FISH
			text = "Most fish"
		"locked":
			bg = BADGE_LOCKED
			text = "Locked"
			icon_name = "lock"
		"deep":
			bg = BADGE_TAG
			text = "Deep"
		"night":
			bg = Color("#3F4C75")
			text = "Night"

	var pill := PanelContainer.new()
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 5.0
	sb.content_margin_right = 5.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	pill.add_theme_stylebox_override("panel", sb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 3)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(hb)

	if icon_name != "":
		var ic := TextureRect.new()
		ic.texture = HudIcons.get_icon(icon_name, Color.WHITE)
		ic.custom_minimum_size = Vector2(10, 10)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(ic)

	_label(hb, text, 11, true, Color.WHITE)
	return pill


# --- Section 3: Cream Paper Trip Ticket ---

func _build_trip_ticket(
	boat_id: String,
	boat: Dictionary,
	crew: SimCrew,
	skippers: Array[Dictionary],
	deckhands: Array[Dictionary],
	free_skippers: int,
	picked: Array,
	sel_row: Dictionary
) -> PanelContainer:
	var block := _paper_block(9.0, 7.0)
	block.name = "TripTicket"
	var body := block.get_meta("body") as VBoxContainer
	body.add_theme_constant_override("separation", 0)

	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 4)
	split.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(split)

	# Left side (~60%): Boat + Parts + Crew
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.56
	left.add_theme_constant_override("separation", 5)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split.add_child(left)

	_build_boat_strip(left, boat_id, boat)
	_build_parts_strip(left)
	_build_crew_strip(left, boat_id, crew, skippers, deckhands, free_skippers, picked)

	# Vertical perforated tear line
	var tear := _VerticalTearLine.new()
	tear.custom_minimum_size = Vector2(10, 24)
	tear.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tear.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split.add_child(tear)

	# Right side (~40%): Selected ground dispatch + Repeat trips + Set sail
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	right.add_theme_constant_override("separation", 3)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split.add_child(right)

	_build_dispatch_column(right, boat_id, crew, picked, sel_row)
	return block


func _build_boat_strip(parent: VBoxContainer, boat_id: String, boat: Dictionary) -> void:
	var cond := int(round(float(boat.get("condition", 100.0))))
	var hold := int(boat.get("hold_size", 8))
	var min_dh := sim.fleet.get_min_deckhands(boat_id)
	var max_dh := sim.fleet.get_max_deckhands(boat_id)

	if sim.fleet.boats.size() > 1:
		var selector := HFlowContainer.new()
		selector.name = "BoatSelectorFlow"
		selector.add_theme_constant_override("h_separation", 4)
		selector.add_theme_constant_override("v_separation", 4)
		parent.add_child(selector)
		for b in sim.fleet.boats:
			var bid := str(b["id"])
			var at_sea := sim.fleet.is_boat_at_sea(bid)
			var bcond := int(round(float(b.get("condition", 100.0))))
			var active := bid == _boat_id
			var btn := Button.new()
			btn.name = "SelectBoat_%s" % bid
			btn.toggle_mode = true
			btn.button_pressed = active
			btn.text = Loc.f("%s %d%%", [str(b.get("name", bid)), bcond])
			btn.icon = HudIcons.get_icon("wave" if at_sea else "boat", HarborKit.INK_DARK if active else (HudIcons.TEAL if at_sea else HarborKit.INK_MUTED_DARK))
			btn.add_theme_constant_override("icon_max_width", 12)
			btn.add_theme_font_override("font", HarborKit.font_heading())
			btn.add_theme_font_size_override("font_size", 11)
			btn.tooltip_text = "Currently at sea" if at_sea else "Ready at berth"
			_style_boat_pill(btn, active)
			btn.pressed.connect(func() -> void:
				if bid != _boat_id:
					_deckhands.clear()
				_boat_id = bid
				refresh()
			)
			selector.add_child(btn)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)

	if sim.fleet.boats.size() == 1:
		var picker := OptionButton.new()
		picker.name = "BoatPicker"
		picker.add_item(str(boat.get("name", "Skiff")), 0)
		picker.select(0)
		picker.custom_minimum_size = Vector2(62, 26)
		picker.add_theme_font_override("font", HarborKit.font_heading())
		picker.add_theme_font_size_override("font_size", 12)
		picker.tooltip_text = crew_need_text(min_dh, max_dh)
		_style_compact_option(picker)
		row.add_child(picker)

	var stats_lbl := _label(row, Loc.f("Hull %d%%, holds %d", [cond, hold]), 11, false, HarborKit.INK_DARK)
	stats_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stats_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	stats_lbl.tooltip_text = crew_need_text(min_dh, max_dh)

	var shed := Button.new()
	shed.name = "OpenBoatShed"
	shed.text = "Boat Shed"
	shed.theme_type_variation = &"HarborButton"
	shed.add_theme_font_size_override("font_size", 11)
	shed.tooltip_text = "Open Boat Shed: fleet, hulls, repair and boat parts"
	_compact_button_padding(shed, 7.0, 2.0, 3.0)
	shed.pressed.connect(func() -> void: hud.open_panel("boatshed"))
	row.add_child(shed)


func _build_parts_strip(parent: VBoxContainer) -> void:
	var p := sim.fleet.part_stats()
	var lines: Array[String] = sim.fleet.part_lines()
	var travel := int(p["engine_travel_days"])
	var sway := int(round((1.0 - float(p["rocking"])) * 100.0))
	var sonar_tier := int(p["sonar_tier"])
	var ice_tier := int(p["ice_box_tier"])

	var short_values: Array[String] = [
		"Same day" if travel <= 0 else Loc.f("%dd travel", travel),
		Loc.f("-%d%% sway", sway) if sway > 0 else "Std hull",
		Loc.f("Sonar %d", sonar_tier),
		Loc.f("Ice +%d", ice_tier) if ice_tier > 0 else "No ice",
		"Deep" if bool(p["winch"]) else "Shallow",
		"Night OK" if bool(p["lights"]) else "Day only",
	]

	var strip := HFlowContainer.new()
	strip.name = "PartsStrip"
	strip.add_theme_constant_override("h_separation", 3)
	strip.add_theme_constant_override("v_separation", 3)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(strip)

	for i in range(SimFleet.PART_SLOTS.size()):
		var slot := str(SimFleet.PART_SLOTS[i])
		var tip := str(lines[i]) if i < lines.size() else slot.capitalize()
		var chip := PanelContainer.new()
		chip.name = "PartChip_%s" % slot
		chip.tooltip_text = tip
		chip.mouse_filter = Control.MOUSE_FILTER_PASS
		var csb := StyleBoxFlat.new()
		csb.bg_color = CHIP_BG
		csb.border_color = CHIP_BORDER
		csb.set_border_width_all(1)
		csb.set_corner_radius_all(3)
		csb.content_margin_left = 4.0
		csb.content_margin_right = 4.0
		csb.content_margin_top = 1.0
		csb.content_margin_bottom = 1.0
		chip.add_theme_stylebox_override("panel", csb)
		_label(chip, short_values[i], 11, false, HarborKit.INK_DARK)
		strip.add_child(chip)


func _build_crew_strip(
	parent: VBoxContainer,
	boat_id: String,
	crew: SimCrew,
	skippers: Array[Dictionary],
	deckhands: Array[Dictionary],
	free_skippers: int,
	picked: Array
) -> void:
	var min_dh := sim.fleet.get_min_deckhands(boat_id)
	var max_dh := sim.fleet.get_max_deckhands(boat_id)
	var side_by_side := max_dh <= 1 and deckhands.size() <= 1 and skippers.size() <= 2

	var crew_box: BoxContainer
	if side_by_side:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		crew_box = hb
	else:
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		crew_box = vb
	crew_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(crew_box)

	# Skipper sub-section
	var sk_col := VBoxContainer.new()
	sk_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sk_col.size_flags_stretch_ratio = 2.1
	sk_col.add_theme_constant_override("separation", 4)
	sk_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crew_box.add_child(sk_col)

	var sk_hdr := HBoxContainer.new()
	sk_hdr.add_theme_constant_override("separation", 5)
	sk_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sk_col.add_child(sk_hdr)

	var sk_title := _label(sk_hdr, "Skipper, pick one", 12, true, HarborKit.INK_DARK)
	sk_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sk_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# Keep SkipperModeCard cleanly integrated for keyboard/quick-pick & tests
	var avail_sk := crew.get_available("skipper")
	var skipper_selected := _skipper_id != SimFleet.OWNER and _skipper_id != ""
	var sk_disabled := free_skippers == 0
	var sk_mode := Button.new()
	sk_mode.name = "SkipperModeCard"
	sk_mode.toggle_mode = true
	sk_mode.button_pressed = skipper_selected
	sk_mode.disabled = sk_disabled
	sk_mode.text = "Hired"
	sk_mode.add_theme_font_override("font", HarborKit.font_heading())
	sk_mode.add_theme_font_size_override("font_size", 11)
	sk_mode.tooltip_text = ("No skipper hired yet." if skippers.is_empty() else "All skippers are busy.") if sk_disabled else "Pick the best available hired skipper."
	_style_tiny_toggle(sk_mode, skipper_selected, sk_disabled)
	sk_mode.pressed.connect(func() -> void:
		var best := crew.best_skipper_id(avail_sk)
		if best == "":
			for m in skippers:
				if not crew.is_busy(str(m["id"])):
					best = str(m["id"])
					break
		if best != "":
			_skipper_id = best
			refresh()
	)
	sk_hdr.add_child(sk_mode)

	var sk_flow := HFlowContainer.new()
	sk_flow.name = "SkipperTiles"
	sk_flow.add_theme_constant_override("h_separation", 6)
	sk_flow.add_theme_constant_override("v_separation", 5)
	sk_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sk_col.add_child(sk_flow)

	# Owner tile ("You / By hand")
	var owner_busy := sim.fleet.owner_busy_reason()
	var owner_model := str(SimCompany.LOOK_MODELS.get(sim.company.player_look, "character-worker"))
	var owner_tex := crew.portrait_texture({"model": owner_model})
	var owner_tile := _make_crew_tile(
		"CrewChip_owner",
		owner_tex,
		"You",
		"At sea" if owner_busy != "" else "By hand",
		_skipper_id == SimFleet.OWNER,
		owner_busy != "",
		"Skipper the trip yourself and fish each sea day by hand." if owner_busy == "" else owner_busy,
		func() -> void:
			_skipper_id = SimFleet.OWNER
			refresh()
	)
	sk_flow.add_child(owner_tile)

	# Hired skipper tiles
	for m in skippers:
		var mid := str(m["id"])
		var busy := crew.is_busy(mid)
		var skill_pct := int(round(float(m.get("skill", 0.0)) * 100.0))
		var first_name := _first_name(str(m.get("name", mid)))
		var sub := crew.assignment_label(crew.get_assignment(mid)) if busy else Loc.f("Skill %d%%", skill_pct)
		var tip := crew.assignment_label(crew.get_assignment(mid)) if busy else Loc.f("%s, Lv.%d, Skill %d%%", [str(m.get("name", mid)), int(m.get("level", 1)), skill_pct])
		var tile := _make_crew_tile(
			"CrewChip_%s" % mid,
			crew.portrait_texture(m),
			first_name,
			sub,
			mid == _skipper_id,
			busy,
			tip,
			func() -> void:
				_skipper_id = mid
				refresh()
		)
		sk_flow.add_child(tile)

	# Direct Crew link when no skipper is hired or free
	if sk_disabled:
		var link_btn := Button.new()
		link_btn.name = "HireCrewWarning" if skippers.is_empty() else "OpenCrewFromTrip"
		link_btn.text = "Hire crew" if skippers.is_empty() else "Open Crew"
		link_btn.theme_type_variation = &"HarborButton"
		link_btn.add_theme_font_size_override("font_size", 11)
		link_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		link_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		link_btn.tooltip_text = "Hire a skipper in Crew -> Hiring." if skippers.is_empty() else "Free or rest a skipper in Crew."
		_compact_button_padding(link_btn, 8.0, 3.0, 4.0)
		link_btn.pressed.connect(func() -> void:
			hud.open_panel("staff")
			var cp := hud.get_panel("staff")
			if cp != null and cp.has_method("set_tab"):
				cp.call("set_tab", "hire" if skippers.is_empty() else "roster")
		)
		sk_flow.add_child(link_btn)

	# Deckhands sub-section
	if max_dh > 0 or not deckhands.is_empty():
		var dh_col := VBoxContainer.new()
		dh_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dh_col.size_flags_stretch_ratio = 1.0
		dh_col.add_theme_constant_override("separation", 4)
		dh_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		crew_box.add_child(dh_col)

		var need_more := picked.size() < min_dh
		var dh_title_txt := Loc.f("Deckhand, %d of %d", [picked.size(), max_dh])
		if need_more:
			dh_title_txt = Loc.f("Deckhand, %d of %d (need %d)", [picked.size(), max_dh, min_dh])
		var warn_col := WARN_CB if _is_colorblind() else HarborKit.WARN_RED
		_label(dh_col, dh_title_txt, 12, true, warn_col if need_more else HarborKit.INK_DARK)

		var dh_flow := HFlowContainer.new()
		dh_flow.name = "DeckhandTiles"
		dh_flow.add_theme_constant_override("h_separation", 6)
		dh_flow.add_theme_constant_override("v_separation", 5)
		dh_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dh_col.add_child(dh_flow)

		var free_unpicked := 0
		for m in deckhands:
			var mid := str(m["id"])
			var busy := crew.is_busy(mid)
			var is_picked := picked.has(mid)
			if not busy and not is_picked and mid != _skipper_id:
				free_unpicked += 1
			var first_name := _first_name(str(m.get("name", mid)))
			var lv := int(m.get("level", 1))
			var sub := crew.assignment_label(crew.get_assignment(mid)) if busy else Loc.f("Lv.%d", lv)
			var tip := crew.assignment_label(crew.get_assignment(mid)) if busy else Loc.f("%s, Deckhand Lv.%d", [str(m.get("name", mid)), lv])
			var dtile := _make_crew_tile(
				"DeckChip_%s" % mid,
				crew.portrait_texture(m),
				first_name,
				sub,
				is_picked,
				busy or mid == _skipper_id,
				tip,
				_toggle_deckhand.bind(mid, picked),
				mid
			)
			dh_flow.add_child(dtile)

		if picked.size() < max_dh and free_unpicked == 0:
			dh_flow.add_child(_make_add_deckhand_slot(need_more))

	# Pair chemistry effects banner
	var sailing: Array = picked.duplicate()
	if _skipper_id != "" and _skipper_id != SimFleet.OWNER:
		sailing.append(_skipper_id)
	var pair := crew.evaluate_pair_effects(sailing)
	for eff: Dictionary in pair.get("effects", []):
		var is_conflict := str(eff.get("kind", "")) == "conflict"
		var cb := _is_colorblind()
		var fg := (WARN_CB if cb else HarborKit.WARN_RED) if is_conflict else (GOOD_CB if cb else HarborKit.SAFE_GREEN)
		var bg := Color(0.99, 0.90, 0.82) if is_conflict else Color(0.86, 0.94, 0.88)
		parent.add_child(_inline_banner(bg, fg, "alert" if is_conflict else "heart", str(eff.get("message", ""))))


func _make_crew_tile(
	node_name: String,
	portrait: Texture2D,
	title_txt: String,
	sub_txt: String,
	selected: bool,
	is_disabled: bool,
	tip: String,
	on_press: Callable,
	crew_meta_id: String = ""
) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.toggle_mode = true
	btn.button_pressed = selected
	btn.disabled = is_disabled
	btn.focus_mode = Control.FOCUS_ALL
	btn.tooltip_text = tip
	btn.custom_minimum_size = Vector2(56, 78)
	if crew_meta_id != "":
		btn.set_meta("crew_id", crew_meta_id)
	btn.mouse_default_cursor_shape = Control.CURSOR_ARROW if is_disabled else Control.CURSOR_POINTING_HAND

	var clear := StyleBoxFlat.new()
	clear.bg_color = Color(0, 0, 0, 0)
	clear.draw_center = false
	clear.set_corner_radius_all(5)
	var hov := StyleBoxFlat.new()
	hov.bg_color = ROW_HOVER_BG if not selected else Color(0, 0, 0, 0)
	hov.draw_center = not selected
	hov.set_corner_radius_all(5)
	btn.add_theme_stylebox_override("normal", clear)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", clear)
	btn.add_theme_stylebox_override("hover_pressed", clear)
	btn.add_theme_stylebox_override("disabled", clear)
	btn.add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))
	btn.pressed.connect(on_press)

	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 2)
	vb.alignment = BoxContainer.ALIGNMENT_BEGIN
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vb)

	# Framed portrait box (50x48)
	var pwrap := PanelContainer.new()
	pwrap.custom_minimum_size = Vector2(52, 48)
	pwrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pwrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := StyleBoxFlat.new()
	psb.bg_color = HarborKit.SELECT_YELLOW if selected else PORTRAIT_BG
	psb.border_color = HarborKit.INK_DARK if selected else PORTRAIT_BORDER
	psb.set_border_width_all(2 if selected else 1)
	psb.set_corner_radius_all(4)
	psb.content_margin_left = 2.0 if selected else 1.0
	psb.content_margin_right = 2.0 if selected else 1.0
	psb.content_margin_top = 2.0 if selected else 1.0
	psb.content_margin_bottom = 2.0 if selected else 1.0
	pwrap.add_theme_stylebox_override("panel", psb)
	vb.add_child(pwrap)

	var pinner := PanelContainer.new()
	pinner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pinner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pinner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pisb := StyleBoxFlat.new()
	pisb.bg_color = PORTRAIT_BG
	pisb.border_color = HarborKit.INK_DARK if selected else Color(0, 0, 0, 0)
	pisb.set_border_width_all(1 if selected else 0)
	pisb.set_corner_radius_all(2)
	pisb.content_margin_left = 1.0
	pisb.content_margin_right = 1.0
	pisb.content_margin_top = 1.0
	pisb.content_margin_bottom = 1.0
	pinner.add_theme_stylebox_override("panel", pisb)
	pwrap.add_child(pinner)

	var pic := TextureRect.new()
	pic.texture = portrait if portrait != null else HudIcons.get_icon("staff", HarborKit.INK_DARK)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pinner.add_child(pic)

	if selected:
		var tlayer := Control.new()
		tlayer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tlayer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var tick := HarborKit.make_tick_badge(16.0)
		tick.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		tick.offset_left = -11.0
		tick.offset_right = 5.0
		tick.offset_top = -5.0
		tick.offset_bottom = 11.0
		tlayer.add_child(tick)
		pwrap.add_child(tlayer)

	var nlbl := _label(vb, title_txt, 11, true, HarborKit.INK_DARK)
	nlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nlbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var slbl := _label(vb, sub_txt, 11, false, HarborKit.INK_MUTED_DARK)
	slbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	if is_disabled:
		vb.modulate.a = 0.55

	return btn


func _make_add_deckhand_slot(needed: bool) -> Button:
	var btn := Button.new()
	btn.name = "AddDeckhandSlot"
	btn.focus_mode = Control.FOCUS_ALL
	btn.custom_minimum_size = Vector2(56, 78)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.tooltip_text = "Hire a deckhand in Crew -> Hiring."
	var clear := StyleBoxFlat.new()
	clear.bg_color = Color(0, 0, 0, 0)
	clear.draw_center = false
	var hov := StyleBoxFlat.new()
	hov.bg_color = ROW_HOVER_BG
	hov.set_corner_radius_all(5)
	btn.add_theme_stylebox_override("normal", clear)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", hov)
	btn.add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))
	btn.pressed.connect(func() -> void:
		hud.open_panel("staff")
		var cp := hud.get_panel("staff")
		if cp != null and cp.has_method("set_tab"):
			cp.call("set_tab", "hire")
	)

	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vb)

	var dash_box := _DashedAddBox.new()
	dash_box.custom_minimum_size = Vector2(50, 48)
	dash_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	dash_box.accent_color = (WARN_CB if _is_colorblind() else HarborKit.WARN_RED) if needed else Color("#7B7262")
	dash_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(dash_box)

	var add_lbl := _label(vb, "Add", 11, true, HarborKit.INK_DARK)
	add_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var opt_lbl := _label(vb, "Needed" if needed else "Optional", 11, false, (WARN_CB if _is_colorblind() else HarborKit.WARN_RED) if needed else HarborKit.INK_MUTED_DARK)
	opt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return btn


func _build_dispatch_column(
	parent: VBoxContainer,
	boat_id: String,
	crew: SimCrew,
	picked: Array,
	sel_row: Dictionary
) -> void:
	var gid := str(sel_row.get("id", _selected_ground))
	var gname := str(sel_row.get("name", ""))
	var unlocked := bool(sel_row.get("unlocked", false))
	var can_sail := bool(sel_row.get("can_sail", false))
	var forecast: Dictionary = sel_row.get("forecast", {}) as Dictionary
	var reasons: Array = sel_row.get("reasons", []) as Array
	var cost := float(forecast.get("total_cost", 0.0))

	# Selected ground title in Alfa Slab One
	var gtitle := Label.new()
	gtitle.name = "SelectedGroundTitle"
	gtitle.text = gname
	gtitle.add_theme_font_override("font", HarborKit.font_alfa())
	gtitle.add_theme_font_size_override("font_size", 17)
	gtitle.add_theme_color_override("font_color", HarborKit.INK_DARK)
	gtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(gtitle)

	# One plain line saying who sails and who fishes
	var who_line := "Pick a skipper to sail."
	if _skipper_id == SimFleet.OWNER:
		who_line = "You skipper and fish each sea day by hand."
	elif _skipper_id != "":
		var sk_m := crew.get_member(_skipper_id)
		var sk_first := _first_name(str(sk_m.get("name", "Skipper")))
		who_line = Loc.f("%s skippers and the crew fishes for you.", sk_first)
	var who_lbl := _label(parent, who_line, 11, false, HarborKit.INK_DARK, true)
	who_lbl.name = "DispatchSummaryLine"

	# Repeat trips (StandingOrderCard)
	_build_repeat_section(parent, boat_id, gid)

	# Push action button to bottom of ticket when compact; keep snug below repeat controls when left column stacks tall (late game).
	var tall_left := sim.fleet.boats.size() > 1 or sim.fleet.get_max_deckhands(boat_id) > 1
	var spacer := Control.new()
	if tall_left:
		spacer.custom_minimum_size = Vector2(0, 6)
	else:
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(spacer)

	# Disabled reason right above Set sail button
	if not can_sail and not reasons.is_empty():
		var cb := _is_colorblind()
		var fg := WARN_CB if cb else HarborKit.WARN_RED
		var rrow := HBoxContainer.new()
		rrow.name = "SailReason_%s" % gid
		rrow.add_theme_constant_override("separation", 4)
		rrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(rrow)
		var ric := TextureRect.new()
		ric.texture = HudIcons.get_icon("lock" if not unlocked else "alert", fg)
		ric.custom_minimum_size = Vector2(12, 12)
		ric.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ric.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ric.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rrow.add_child(ric)
		var rlbl := _label(rrow, str(reasons[0]), 11, true, fg, true)
		rlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# ONE orange Alfa Slab One Set sail button
	var sail := Button.new()
	sail.name = "SetSail_%s" % gid
	sail.theme_type_variation = &"HarborMainButton"
	sail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sail.custom_minimum_size = Vector2(0, 34)
	sail.add_theme_font_size_override("font_size", 15)
	sail.text = Loc.f("Set sail, %s", Money.text(cost)) if unlocked else "Set sail"
	sail.disabled = not can_sail
	sail.tooltip_text = Loc.join("\n", reasons) if not reasons.is_empty() else Loc.f("Sail for %s", gname)
	var captured_skipper := _skipper_id
	var captured_picked := picked.duplicate()
	sail.pressed.connect(func() -> void:
		var res := sim.plan_trip(gid, "", captured_skipper, {}, captured_picked, boat_id)
		if bool(res.get("ok", false)):
			hud.show_toast(Loc.f("Sailing for %s", gname) if captured_skipper == SimFleet.OWNER else Loc.f("Crew departed for %s", gname))
			hud.close_panel()
		else:
			hud.show_toast(str(res.get("reason", "Cannot launch")))
	)
	parent.add_child(sail)


func _build_repeat_section(parent: VBoxContainer, boat_id: String, gid: String) -> void:
	var box := VBoxContainer.new()
	box.name = "StandingOrderCard"
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)

	var order := sim.fleet.get_standing_order(boat_id)
	var active := not order.is_empty() and bool(order.get("enabled", false))

	if active:
		var so_gid := str(order.get("ground_id", ""))
		var so_gname := str(sim.fleet.grounds_by_id.get(so_gid, {}).get("name", so_gid))
		var sell_key := str(order.get("sell_rule", "best_buyer"))
		var sell_label := _sell_rule_label(sell_key)
		var runs := int(order.get("trips_completed", 0))

		var chk := HarborKit.make_checkbox("Repeat this trip", true, false)
		chk.add_theme_font_size_override("font_size", 12)
		chk.pressed.connect(func() -> void:
			sim.fleet.clear_standing_order(boat_id)
			hud.show_toast("Auto-repeat stopped.")
			refresh()
		)
		box.add_child(chk)

		_label(box, Loc.f("%s, %s (%d runs)", [so_gname, sell_label, runs]), 11, true, HarborKit.INK_DARK, true)
		var paused := str(order.get("paused_reason", ""))
		if paused != "":
			_label(box, paused, 11, true, WARN_CB if _is_colorblind() else HarborKit.WARN_RED, true)

		var stop := Button.new()
		stop.name = "CancelStandingOrder"
		stop.text = "Stop repeating"
		stop.theme_type_variation = &"HarborButton"
		stop.add_theme_font_size_override("font_size", 11)
		stop.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_compact_button_padding(stop, 8.0, 2.0, 3.0)
		stop.pressed.connect(func() -> void:
			sim.fleet.clear_standing_order(boat_id)
			hud.show_toast("Auto-repeat stopped.")
			refresh()
		)
		box.add_child(stop)
		return

	var enable_chk := HarborKit.make_checkbox("Repeat this trip", false, false)
	enable_chk.name = "EnableStandingOrder"
	enable_chk.add_theme_font_size_override("font_size", 12)
	enable_chk.pressed.connect(func() -> void:
		var target_gid := gid
		if target_gid == "" and not sim.fleet.available_grounds().is_empty():
			target_gid = str(sim.fleet.available_grounds()[0]["id"])
		var r := sim.fleet.set_standing_order(boat_id, {
			"enabled": true,
			"ground_id": target_gid,
			"skipper_id": "crew",
			"sell_rule": _so_sell_rule,
			"fatigue_limit": 75.0,
			"condition_limit": 30.0,
		})
		hud.show_toast("Auto-repeat enabled" if bool(r.get("ok", false)) else str(r.get("reason", "")))
		refresh()
	)
	box.add_child(enable_chk)

	var sell_row := HBoxContainer.new()
	sell_row.add_theme_constant_override("separation", 5)
	sell_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(sell_row)

	var sell_lbl := _label(sell_row, "Sell:", 11, false, HarborKit.INK_MUTED_DARK)
	sell_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var s_opt := OptionButton.new()
	s_opt.name = "StandingOrderSellRule"
	s_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s_opt.custom_minimum_size = Vector2(0, 22)
	s_opt.add_theme_font_override("font", HarborKit.font_body())
	s_opt.add_theme_font_size_override("font_size", 11)
	_style_compact_option(s_opt)
	var s_sel := 0
	for i in range(SELL_RULES.size()):
		s_opt.add_item(str(SELL_RULES[i][1]), i)
		if str(SELL_RULES[i][0]) == _so_sell_rule:
			s_sel = i
	s_opt.select(s_sel)
	s_opt.item_selected.connect(func(idx: int) -> void:
		_so_sell_rule = str(SELL_RULES[idx][0])
	)
	sell_row.add_child(s_opt)

	_label(box, "Stops if the crew is tired or the hull is under 30%.", 11, false, HarborKit.INK_MUTED_DARK, true)


func _sell_rule_label(key: String) -> String:
	for pair: Array in SELL_RULES:
		if str(pair[0]) == key:
			return str(pair[1])
	return key.replace("_", " ").capitalize()


# --- Shared styling helpers ---

func _paper_block(pad_x: float, pad_y: float) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = TIMBER_RIM
	fsb.border_color = TIMBER_RIM
	fsb.set_border_width_all(2)
	fsb.set_corner_radius_all(3)
	fsb.content_margin_left = 0.0
	fsb.content_margin_right = 0.0
	fsb.content_margin_top = 0.0
	fsb.content_margin_bottom = 0.0
	frame.add_theme_stylebox_override("panel", fsb)

	var paper := PanelContainer.new()
	paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", pad_x, pad_y))
	frame.add_child(paper)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.add_child(body)
	frame.set_meta("body", body)
	return frame


func _inline_banner(bg: Color, fg: Color, icon_name: String, text: String) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(fg.r, fg.g, fg.b, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	pc.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 5)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(hb)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon_name, fg)
	ic.custom_minimum_size = Vector2(12, 12)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ic)
	var lbl := _label(hb, text, 11, true, fg, true)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return pc


func _style_compact_option(opt: OptionButton) -> void:
	var norm := StyleBoxFlat.new()
	norm.bg_color = CHIP_BG
	norm.border_color = CHIP_BORDER
	norm.set_border_width_all(1)
	norm.border_width_bottom = 2
	norm.set_corner_radius_all(4)
	norm.content_margin_left = 7.0
	norm.content_margin_right = 6.0
	norm.content_margin_top = 2.0
	norm.content_margin_bottom = 3.0
	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color.WHITE
	hov.border_color = HarborKit.INK_DARK
	opt.add_theme_stylebox_override("normal", norm)
	opt.add_theme_stylebox_override("hover", hov)
	opt.add_theme_stylebox_override("pressed", norm)
	opt.add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))
	for st: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		opt.add_theme_color_override(st, HarborKit.INK_DARK)


func _style_boat_pill(btn: Button, active: bool) -> void:
	var norm := StyleBoxFlat.new()
	norm.bg_color = HarborKit.SELECT_YELLOW if active else CHIP_BG
	norm.border_color = HarborKit.INK_DARK if active else CHIP_BORDER
	norm.set_border_width_all(2 if active else 1)
	norm.set_corner_radius_all(4)
	norm.content_margin_left = 6.0
	norm.content_margin_right = 7.0
	norm.content_margin_top = 2.0
	norm.content_margin_bottom = 2.0
	var hov := norm.duplicate() as StyleBoxFlat
	if not active:
		hov.bg_color = Color.WHITE
		hov.border_color = HarborKit.INK_DARK
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", norm)
	btn.add_theme_stylebox_override("hover_pressed", norm)
	btn.add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))
	for st: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(st, HarborKit.INK_DARK)


func _style_tiny_toggle(btn: Button, active: bool, is_disabled: bool) -> void:
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color("#EDE2C8") if active else CHIP_BG
	norm.border_color = HarborKit.INK_DARK if active else CHIP_BORDER
	norm.set_border_width_all(1)
	norm.set_corner_radius_all(4)
	norm.content_margin_left = 5.0
	norm.content_margin_right = 5.0
	norm.content_margin_top = 1.0
	norm.content_margin_bottom = 1.0
	var hov := norm.duplicate() as StyleBoxFlat
	if not active:
		hov.bg_color = Color.WHITE
		hov.border_color = HarborKit.INK_DARK
	var dis := norm.duplicate() as StyleBoxFlat
	dis.bg_color = Color(0.89, 0.86, 0.79)
	dis.border_color = Color(0.74, 0.70, 0.63)
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", norm)
	btn.add_theme_stylebox_override("hover_pressed", norm)
	btn.add_theme_stylebox_override("disabled", dis)
	btn.add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))
	for st: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(st, HarborKit.INK_DARK)
	btn.add_theme_color_override("font_disabled_color", HarborKit.INK_MUTED_DARK if is_disabled else HarborKit.INK_DARK)


func _compact_button_padding(btn: Button, px: float, py_top: float, py_bot: float) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var base := btn.get_theme_stylebox(state, "HarborButton")
		if base is StyleBoxFlat:
			var dup := (base as StyleBoxFlat).duplicate() as StyleBoxFlat
			dup.content_margin_left = px
			dup.content_margin_right = px
			dup.content_margin_top = py_top
			dup.content_margin_bottom = py_bot
			btn.add_theme_stylebox_override(state, dup)


func _label(parent: Node, text: String, size: int, heading: bool, color: Color = HarborKit.INK_DARK, wrap: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", HarborKit.font_heading() if heading else HarborKit.font_body())
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl


func _first_name(full: String) -> String:
	var parts := full.strip_edges().split(" ", false)
	return str(parts[0]) if not parts.is_empty() else full


func _is_colorblind() -> bool:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return false
	var s := tree.root.get_node_or_null("Settings")
	return s != null and bool(s.call("get_value", "assists/colorblind_cues"))


# --- Custom drawn controls (zero forbidden glyphs) ---

## Vertical dashed perforated tear line separating the two halves of the trip ticket.
class _VerticalTearLine extends Control:
	var dash_color: Color = Color("#9B896D")
	var dash_len: float = 4.0
	var gap_len: float = 4.0

	func _draw() -> void:
		var x := size.x * 0.5
		var y := 2.0
		var max_y := size.y - 2.0
		while y < max_y:
			var y2 := minf(y + dash_len, max_y)
			draw_line(Vector2(x, y), Vector2(x, y2), dash_color, 1.6, true)
			y += dash_len + gap_len


## Dashed square "+ Add" slot for an open deckhand spot.
class _DashedAddBox extends Control:
	var accent_color: Color = Color("#7B7262")

	func _draw() -> void:
		var r := Rect2(Vector2(2, 2), size - Vector2(4, 4))
		draw_rect(r, Color("#F3EBDA"), true)
		var dash := 4.5
		var gap := 3.5
		_dashed_seg(Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y), dash, gap)
		_dashed_seg(Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y), dash, gap)
		_dashed_seg(Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y), dash, gap)
		_dashed_seg(Vector2(r.position.x, r.end.y), Vector2(r.position.x, r.position.y), dash, gap)
		var c := r.get_center()
		draw_line(c + Vector2(-7, 0), c + Vector2(7, 0), accent_color, 2.2, true)
		draw_line(c + Vector2(0, -7), c + Vector2(0, 7), accent_color, 2.2, true)

	func _dashed_seg(a: Vector2, b: Vector2, dash: float, gap: float) -> void:
		var dist := a.distance_to(b)
		if dist <= 0.1:
			return
		var dir := (b - a) / dist
		var t := 0.0
		while t < dist:
			var t2 := minf(t + dash, dist)
			draw_line(a + dir * t, a + dir * t2, accent_color, 1.3, true)
			t += dash + gap


## Interactive parchment Mini Sea Chart painted directly on the top card.
class _MiniSeaChart extends Control:
	signal ground_clicked(ground_id: String)

	const PARCHMENT_SEA := Color("#E5DABE")
	const BATHY_MID := Color("#D6D3B7")
	const BATHY_SHALLOW := Color("#C7D2BE")
	const LAND_FILL := Color("#EAD6AA")
	const LAND_OUTLINE := Color("#5D462B")
	const ROUTE_CRIMSON := Color("#A82B20")
	const RHUMB_COLOR := Color(0.56, 0.48, 0.36, 0.25)
	const COMPASS_DARK := Color("#6C5033")
	const COMPASS_LIGHT := Color("#A68458")

	const MINI_PORT_UV := {
		"skarra": Vector2(0.45, 0.22),
		"saltbridge": Vector2(0.08, 0.28),
		"kestrel_rock": Vector2(0.90, 0.20),
	}
	const MINI_GROUND_UV := {
		"harbor_shallows": Vector2(0.15, 0.49),
		"outer_shelf": Vector2(0.49, 0.49),
		"kelp_trench": Vector2(0.29, 0.72),
		"seal_rocks": Vector2(0.74, 0.46),
		"northern_banks": Vector2(0.57, 0.72),
		"the_deep": Vector2(0.36, 0.90),
		"saltbridge_waters": Vector2(0.24, 0.56),
		"cannery_deeps": Vector2(0.43, 0.78),
		"kestrel_rock_waters": Vector2(0.66, 0.52),
		"widows_drop": Vector2(0.54, 0.78),
	}

	var sim: HarborSim
	var rows: Array[Dictionary] = []
	var selected_ground: String = ""
	var _hovered_ground: String = ""
	var _hit_rects: Dictionary = {} # ground_id -> Rect2
	var _sel_pill_sb: StyleBoxFlat

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			var pos := (event as InputEventMouseMotion).position
			var hit := _hit_test(pos)
			if hit != _hovered_ground:
				_hovered_ground = hit
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hit != "" else Control.CURSOR_ARROW
				queue_redraw()
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				var gid := _hit_test(mb.position)
				if gid != "":
					ground_clicked.emit(gid)
					accept_event()

	func _hit_test(pos: Vector2) -> String:
		for gid_var: Variant in _hit_rects:
			var gid := str(gid_var)
			var rect: Rect2 = _hit_rects[gid] as Rect2
			if rect.has_point(pos):
				return gid
		return ""

	func _uv(uv: Vector2) -> Vector2:
		return Vector2(uv.x * size.x, uv.y * size.y)

	func _ground_pos(gid: String, idx: int) -> Vector2:
		if MINI_GROUND_UV.has(gid):
			return _uv(MINI_GROUND_UV[gid] as Vector2)
		var fx := 0.24 + float(idx % 3) * 0.26
		var fy := 0.52 + float(int(idx / 3)) * 0.28
		return _uv(Vector2(fx, fy))

	func _route_mid(a: Vector2, b: Vector2) -> Vector2:
		var mid := (a + b) * 0.5
		var perp := Vector2(-(b.y - a.y), b.x - a.x).normalized()
		if perp.y < 0.0:
			perp = -perp
		return mid + perp * minf(a.distance_to(b) * 0.18, 22.0)

	func _bezier(a: Vector2, c: Vector2, b: Vector2, t: float) -> Vector2:
		return a.lerp(c, t).lerp(c.lerp(b, t), t)

	func _draw() -> void:
		if size.x < 20.0 or size.y < 20.0:
			return
		_hit_rects.clear()

		# 1. Parchment sea & bathymetry bands
		draw_rect(Rect2(Vector2.ZERO, size), PARCHMENT_SEA)
		var active_harbor_id := sim.view_harbor().id if sim != null else SimHarbor.HOME
		var home_pt := _uv(MINI_PORT_UV.get(active_harbor_id, MINI_PORT_UV["skarra"]) as Vector2)
		draw_circle(home_pt + Vector2(0, 14), size.x * 0.34, BATHY_MID)
		draw_circle(home_pt + Vector2(0, 8), size.x * 0.22, BATHY_SHALLOW)
		draw_arc(home_pt + Vector2(0, 14), size.x * 0.34, 0.0, TAU, 48, Color(0.54, 0.52, 0.42, 0.24), 1.0)
		draw_arc(home_pt + Vector2(0, 8), size.x * 0.22, 0.0, TAU, 40, Color(0.54, 0.52, 0.42, 0.24), 1.0)

		# 2. Compass rose & radiating rhumb lines
		var compass_c := Vector2(size.x - 38.0, size.y - 26.0)
		for k in range(12):
			var ang := float(k) * TAU / 12.0
			draw_line(compass_c, compass_c + Vector2(cos(ang), sin(ang)) * size.x, RHUMB_COLOR, 1.0, true)

		# 3. Coastal silhouettes for Saltbridge, Lyngvik (Skarra), Kestrel Rock
		_draw_island_saltbridge(active_harbor_id == "saltbridge")
		_draw_island_lyngvik(active_harbor_id == "skarra")
		_draw_island_kestrel(active_harbor_id == "kestrel_rock")

		# 4. Curved dashed crimson route to selected ground
		var sel_idx := -1
		for i in range(rows.size()):
			if str(rows[i]["id"]) == selected_ground:
				sel_idx = i
				break
		if sel_idx >= 0:
			var start := home_pt + Vector2(4, 14)
			var dst := _ground_pos(selected_ground, sel_idx)
			var mid := _route_mid(start, dst)
			var steps := 18
			for s in range(0, steps, 2):
				var p0 := _bezier(start, mid, dst, float(s) / float(steps))
				var p1 := _bezier(start, mid, dst, float(s + 1) / float(steps))
				draw_line(p0, p1, ROUTE_CRIMSON, 2.2, true)

		# 5. Compass rose on top of rhumb lines
		_draw_compass_rose(compass_c, 18.0)

		# 6. Clickable numbered ground pins (draw unselected first, selected on top)
		for i in range(rows.size()):
			var r := rows[i]
			if str(r["id"]) != selected_ground:
				_draw_ground_pin(i, r, false)
		if sel_idx >= 0:
			_draw_ground_pin(sel_idx, rows[sel_idx], true)

	func _draw_island_lyngvik(is_here: bool) -> void:
		var c := _uv(MINI_PORT_UV["skarra"] as Vector2)
		var pts := PackedVector2Array([
			c + Vector2(-24, -12),
			c + Vector2(-10, -18),
			c + Vector2(12, -16),
			c + Vector2(24, -6),
			c + Vector2(20, 10),
			c + Vector2(4, 14),
			c + Vector2(-14, 12),
			c + Vector2(-26, 2),
		])
		_draw_coast_poly(pts, c, is_here)
		var font := HarborKit.font_heading()
		draw_string(font, c + Vector2(29, -2), Loc.t("Lyngvik"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, HarborKit.INK_DARK)

	func _draw_island_saltbridge(is_here: bool) -> void:
		var c := _uv(MINI_PORT_UV["saltbridge"] as Vector2)
		var pts := PackedVector2Array([
			c + Vector2(-22, -10),
			c + Vector2(-6, -15),
			c + Vector2(14, -11),
			c + Vector2(18, 2),
			c + Vector2(8, 12),
			c + Vector2(-10, 13),
			c + Vector2(-24, 4),
		])
		_draw_coast_poly(pts, c, is_here)
		var open := sim != null and sim.get_harbor("saltbridge") != null
		var font := HarborKit.font_heading()
		var tx := c.x + 23.0
		if not open:
			draw_texture_rect(HudIcons.get_icon("lock", HarborKit.INK_MUTED_DARK), Rect2(Vector2(tx, c.y - 10.0), Vector2(10, 10)), false)
			tx += 13.0
		draw_string(font, Vector2(tx, c.y - 1.0), Loc.t("Saltbridge"), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, HarborKit.INK_DARK if open else HarborKit.INK_MUTED_DARK)

	func _draw_island_kestrel(is_here: bool) -> void:
		var c := _uv(MINI_PORT_UV["kestrel_rock"] as Vector2)
		var pts := PackedVector2Array([
			c + Vector2(-14, -6),
			c + Vector2(-4, -14),
			c + Vector2(10, -12),
			c + Vector2(16, -2),
			c + Vector2(12, 10),
			c + Vector2(-2, 12),
			c + Vector2(-14, 6),
		])
		_draw_coast_poly(pts, c, is_here)
		var open := sim != null and sim.get_harbor("kestrel_rock") != null
		var font := HarborKit.font_heading()
		var label_txt := Loc.t("Kestrel Rock")
		var tw := font.get_string_size(label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		var lx := c.x - 18.0 - tw
		var ly := c.y + 4.0
		if not open:
			draw_texture_rect(HudIcons.get_icon("lock", HarborKit.INK_MUTED_DARK), Rect2(Vector2(lx - 13.0, ly - 9.0), Vector2(10, 10)), false)
		draw_string(font, Vector2(lx, ly), label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, HarborKit.INK_DARK if open else HarborKit.INK_MUTED_DARK)

	func _draw_coast_poly(pts: PackedVector2Array, center: Vector2, highlight: bool) -> void:
		var halo := PackedVector2Array()
		for p in pts:
			halo.append(center + (p - center) * 1.24)
		draw_colored_polygon(halo, Color(0.74, 0.80, 0.72, 0.55))
		draw_colored_polygon(pts, LAND_FILL)
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, HarborKit.SELECT_YELLOW.darkened(0.25) if highlight else LAND_OUTLINE, 2.0 if highlight else 1.4, true)

	func _draw_compass_rose(center: Vector2, r: float) -> void:
		draw_arc(center, r * 0.78, 0.0, TAU, 32, Color(COMPASS_DARK.r, COMPASS_DARK.g, COMPASS_DARK.b, 0.45), 1.0, true)
		for i in range(4):
			var a := -PI * 0.5 + float(i) * PI * 0.5 + PI * 0.25
			var tip := center + Vector2(cos(a), sin(a)) * (r * 0.68)
			var side := Vector2(-sin(a), cos(a)) * (r * 0.16)
			draw_colored_polygon(PackedVector2Array([tip, center + side, center]), COMPASS_LIGHT)
			draw_colored_polygon(PackedVector2Array([tip, center - side, center]), COMPASS_DARK)
		for i in range(4):
			var a := -PI * 0.5 + float(i) * PI * 0.5
			var tip := center + Vector2(cos(a), sin(a)) * r
			var side := Vector2(-sin(a), cos(a)) * (r * 0.22)
			draw_colored_polygon(PackedVector2Array([tip, center + side, center]), COMPASS_LIGHT)
			draw_colored_polygon(PackedVector2Array([tip, center - side, center]), COMPASS_DARK)
		draw_circle(center, 2.4, PARCHMENT_SEA)
		draw_arc(center, 2.4, 0.0, TAU, 16, COMPASS_DARK, 1.0, true)

	func _draw_ground_pin(idx: int, row_data: Dictionary, selected: bool) -> void:
		var gid := str(row_data["id"])
		var gname := Loc.t(str(row_data["name"]))
		var unlocked := bool(row_data["unlocked"])
		var hovered := gid == _hovered_ground and not selected
		var pos := _ground_pos(gid, idx)
		var font := HarborKit.font_heading()
		var num_str := str(idx + 1)
		var pin_r := 9.5 if selected else 9.0

		if hovered:
			draw_circle(pos, pin_r + 3.5, Color(1.0, 0.98, 0.92, 0.72))

		# Pin disc
		var disc_col := HarborKit.SELECT_YELLOW if selected else HarborKit.PAPER_BG
		var ring_col := HarborKit.INK_DARK if (selected or unlocked) else HarborKit.INK_MUTED_DARK
		draw_circle(pos, pin_r, disc_col)
		draw_arc(pos, pin_r, 0.0, TAU, 24, ring_col, 1.8 if selected else 1.4, true)
		var nw := font.get_string_size(num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(font, Vector2(pos.x - nw * 0.5, pos.y + 4.0), num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ring_col)

		# Ground name label (yellow pill when selected, crisp text when unselected)
		var fsize := 12 if selected else 11
		var tw := font.get_string_size(gname, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		var lock_w := 12.0 if not unlocked else 0.0
		var lx := pos.x + pin_r + 5.0
		if lx + tw + lock_w + 14.0 > size.x - 4.0:
			lx = pos.x - pin_r - 5.0 - tw - lock_w - (12.0 if selected else 2.0)

		var hit_box := Rect2(pos - Vector2(pin_r + 2.0, pin_r + 2.0), Vector2((pin_r + 2.0) * 2.0, (pin_r + 2.0) * 2.0))
		if selected:
			var pill := Rect2(Vector2(lx, pos.y - 11.0), Vector2(tw + lock_w + 12.0, 22.0))
			if _sel_pill_sb == null:
				_sel_pill_sb = StyleBoxFlat.new()
				_sel_pill_sb.bg_color = HarborKit.SELECT_YELLOW
				_sel_pill_sb.border_color = HarborKit.INK_DARK
				_sel_pill_sb.set_border_width_all(2)
				_sel_pill_sb.set_corner_radius_all(4)
			draw_style_box(_sel_pill_sb, pill)
			var tx := pill.position.x + 6.0
			if not unlocked:
				draw_texture_rect(HudIcons.get_icon("lock", HarborKit.INK_DARK), Rect2(Vector2(tx, pill.position.y + 6.0), Vector2(10, 10)), false)
				tx += 12.0
			draw_string(font, Vector2(tx, pill.position.y + 15.0), gname, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, HarborKit.INK_DARK)
			hit_box = hit_box.merge(pill)
		else:
			var lrect := Rect2(Vector2(lx - 2.0, pos.y - 9.0), Vector2(tw + lock_w + 5.0, 18.0))
			draw_rect(lrect, Color(PARCHMENT_SEA.r, PARCHMENT_SEA.g, PARCHMENT_SEA.b, 0.72), true)
			var tx := lx
			if not unlocked:
				draw_texture_rect(HudIcons.get_icon("lock", HarborKit.INK_MUTED_DARK), Rect2(Vector2(tx, pos.y - 5.0), Vector2(10, 10)), false)
				tx += 12.0
			draw_string(font, Vector2(tx, pos.y + 4.0), gname, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, HarborKit.INK_DARK if unlocked else HarborKit.INK_MUTED_DARK)
			hit_box = hit_box.merge(lrect)

		_hit_rects[gid] = hit_box.grow(2.0)

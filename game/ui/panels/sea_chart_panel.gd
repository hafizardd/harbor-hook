class_name SeaChartPanel
extends PanelContainer
## Stunning 2D nautical parchment Sea Chart overlay (key M, #63):
## Hand-drawn coastal bathymetry contours, compass rose, rhumb lines,
## Skarra Isle silhouette, curved dashed routes, interactive ground pins with
## species-seen progress rings, live animated boat chips gliding along routes,
## a right-side Inspector Card (ground dispatch or active trip card), and a
## bottom Fleet Ribbon. Readable cleanly at 1280x720 and 2560x1440.

signal closed

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const PARCHMENT_BG := Color(0.965, 0.941, 0.882, 0.98)
const CHART_PAPER := Color(0.935, 0.905, 0.828, 1.0)
const SEA_SHALLOW := Color(0.56, 0.78, 0.80, 0.82)
const SEA_MID := Color(0.32, 0.56, 0.64, 0.88)
const SEA_DEEP := Color(0.17, 0.34, 0.44, 0.94)
const LAND_FILL := Color(0.52, 0.61, 0.45, 1.0)
const LAND_EDGE := Color(0.84, 0.78, 0.64, 1.0)
const INK_DARK := Color(0.11, 0.17, 0.19, 1.0)
const ROUTE_INK := Color(0.24, 0.34, 0.38, 0.65)
const BRASS := Color(0.80, 0.55, 0.22, 1.0)
const BAND_COLORS := {
	"shallow": Color(0.36, 0.76, 0.72),
	"mid": Color(0.22, 0.52, 0.64),
	"deep": Color(0.12, 0.26, 0.40),
}

## Normalized (0..1) chart coordinates for Skarra Cove, the branch ports and
## all grounds.
const COVE_UV := Vector2(0.46, 0.24)
const PORT_UV := {
	"skarra": COVE_UV,
	"saltbridge": Vector2(0.075, 0.33),
	"kestrel_rock": Vector2(0.90, 0.17),
}
const GROUND_UV := {
	"harbor_shallows": Vector2(0.33, 0.42),
	"outer_shelf": Vector2(0.56, 0.46),
	"kelp_trench": Vector2(0.40, 0.68),
	"seal_rocks": Vector2(0.70, 0.60),
	"northern_banks": Vector2(0.64, 0.82),
	"the_deep": Vector2(0.32, 0.86),
	"saltbridge_waters": Vector2(0.16, 0.56),
	"kestrel_rock_waters": Vector2(0.88, 0.42),
	"cannery_deeps": Vector2(0.21, 0.33),
	"widows_drop": Vector2(0.74, 0.27),
}

var sim: HarborSim
var hud: HarborHUD

var _canvas: _SeaChartCanvas
var _inspector_box: VBoxContainer
var _inspector_foot: VBoxContainer
var _fleet_ribbon: HBoxContainer
var _header_pills: HBoxContainer
var _selected_ground: String = "harbor_shallows"
var _selected_boat: String = ""
var _selected_port: String = SimHarbor.HOME
var _inspector_mode: String = "ground" # "ground" | "trip" | "port"
var _show_stock_overlay: bool = true
var _time: float = 0.0
var _style_cache: Dictionary = {}
var _built_sig: String = ""


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	hud = p_hud
	sim = p_sim
	name = "SeaChartOverlay"
	visible = false
	mouse_force_pass_scroll_events = false # the wheel stays off the harbor camera
	_apply_panel_style()
	_build_ui()


func _state_signature() -> String:
	if sim == null:
		return ""
	var h := sim.view_harbor()
	var parts := PackedStringArray([
		h.id, _selected_ground, _selected_boat, _selected_port, _inspector_mode,
		"1" if _is_stock_overlay_active() else "0",
		"%.2f" % sim.money, "%.2f" % sim.reputation, str(sim.know_how),
		str(sim.calendar.total_days), str(sim.get_harbors().size()),
		sim.weather.current_state if sim.weather != null else "",
		str(sim.unlocks.opened.size()), str(sim.pots.owned), str(sim.pots.pots_out()),
		str(sim.fleet.boats.size()), str(sim.fleet.trips.size()),
		TranslationServer.get_locale(),
	])
	for b: Dictionary in sim.fleet.boats:
		var bid := str(b["id"])
		var t := sim.fleet.get_trip_for_boat(bid)
		parts.append("b:%s:%.0f:%d" % [bid, float(b.get("condition", 100.0)), int(t.get("days_remaining", -1))])
	return "|".join(parts)


func invalidate_cache() -> void:
	_built_sig = ""


func prewarm() -> void:
	if sim == null or visible:
		return
	var sig := _state_signature()
	if sig != "" and sig == _built_sig and _inspector_box.get_child_count() > 0:
		return
	_rebuild_header_pills()
	_rebuild_inspector()
	_rebuild_fleet_ribbon()
	if _canvas != null:
		_canvas.selected_ground = _selected_ground
		_canvas.selected_boat = _selected_boat
		_canvas.selected_port = _selected_port if _inspector_mode == "port" else ""
		_canvas.show_stock_overlay = _is_stock_overlay_active()
	_built_sig = sig


func refresh_if_dirty() -> void:
	if sim == null or not visible:
		return
	var sig := _state_signature()
	if sig != "" and sig == _built_sig and _inspector_box.get_child_count() > 0:
		if _canvas != null:
			_canvas.queue_redraw()
		return
	refresh()


func open() -> void:
	visible = true
	var here := sim.view_harbor()
	if here.id != _selected_port:
		# Arrive at the chart looking at the harbor on screen.
		_selected_port = here.id
		_selected_boat = ""
		_inspector_mode = "ground"
		_selected_ground = str(sim.fleet.available_grounds()[0]["id"])
	if _selected_ground == "" and sim != null:
		var avail := sim.fleet.available_grounds()
		if not avail.is_empty():
			_selected_ground = str(avail[0]["id"])
	refresh_if_dirty()
	modulate.a = 0.0
	scale = Vector2(0.97, 0.97)
	pivot_offset = size * 0.5
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 1.0, 0.18)
	tw.tween_property(self, "scale", Vector2.ONE, 0.18)


func close() -> void:
	visible = false
	closed.emit()


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if _canvas != null:
		_canvas.anim_time = _time
		_canvas.queue_redraw()


func refresh() -> void:
	if sim == null or not visible:
		return
	_rebuild_header_pills()
	_rebuild_inspector()
	_rebuild_fleet_ribbon()
	if _canvas != null:
		_canvas.selected_ground = _selected_ground
		_canvas.selected_boat = _selected_boat
		_canvas.selected_port = _selected_port if _inspector_mode == "port" else ""
		_canvas.show_stock_overlay = _is_stock_overlay_active()
		_canvas.queue_redraw()
	_built_sig = _state_signature()


func _is_stock_overlay_active() -> bool:
	return _show_stock_overlay and sim != null and sim.town != null and sim.town.is_stock_info_unlocked()


func is_stock_overlay_visible() -> bool:
	return _is_stock_overlay_active()


func set_stock_overlay(enabled: bool) -> void:
	_show_stock_overlay = enabled
	refresh()


func _apply_panel_style() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PARCHMENT_BG
	sb.border_color = Color(0.68, 0.56, 0.40, 0.95)
	sb.set_border_width_all(2)
	sb.border_width_bottom = 5
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 12.0
	sb.shadow_color = Color(0.04, 0.10, 0.14, 0.34)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 6)
	add_theme_stylebox_override("panel", sb)


func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	# --- Header bar ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	root.add_child(header)

	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon("compass")
	ic.custom_minimum_size = Vector2(26, 26)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	header.add_child(ic)

	var title := Label.new()
	title.text = "Sea Chart"
	title.add_theme_font_override("font", HEADING_FONT)
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	header.add_child(title)

	_header_pills = HBoxContainer.new()
	_header_pills.add_theme_constant_override("separation", 6)
	_header_pills.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_header_pills)

	var close_btn := Button.new()
	close_btn.name = "CloseChartButton"
	close_btn.icon = HudIcons.get_icon("close")
	close_btn.tooltip_text = "Close chart (M or Esc)"
	close_btn.custom_minimum_size = Vector2(36, 36)
	close_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	# --- Body split: Interactive Nautical Chart + Right Inspector ---
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	var map_frame := PanelContainer.new()
	map_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var map_sb := StyleBoxFlat.new()
	map_sb.bg_color = SEA_DEEP
	map_sb.border_color = BRASS.darkened(0.18)
	map_sb.set_border_width_all(2)
	map_sb.set_corner_radius_all(12)
	map_sb.content_margin_left = 0.0
	map_sb.content_margin_right = 0.0
	map_sb.content_margin_top = 0.0
	map_sb.content_margin_bottom = 0.0
	map_frame.add_theme_stylebox_override("panel", map_sb)
	body.add_child(map_frame)

	_canvas = _SeaChartCanvas.new()
	_canvas.name = "SeaChartCanvas"
	_canvas.sim = sim
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.clip_contents = true
	_canvas.ground_clicked.connect(_on_ground_clicked)
	_canvas.boat_clicked.connect(_on_boat_clicked)
	_canvas.port_clicked.connect(select_port)
	map_frame.add_child(_canvas)

	var insp_frame := PanelContainer.new()
	insp_frame.name = "ChartInspector"
	insp_frame.custom_minimum_size = Vector2(290, 0)
	var insp_sb := StyleBoxFlat.new()
	insp_sb.bg_color = Color(0.988, 0.969, 0.925, 1.0)
	insp_sb.border_color = Color(0.80, 0.70, 0.55)
	insp_sb.set_border_width_all(1)
	insp_sb.border_width_bottom = 3
	insp_sb.set_corner_radius_all(12)
	insp_sb.content_margin_left = 12.0
	insp_sb.content_margin_right = 12.0
	insp_sb.content_margin_top = 8.0
	insp_sb.content_margin_bottom = 8.0
	insp_frame.add_theme_stylebox_override("panel", insp_sb)
	body.add_child(insp_frame)

	var insp_scroll := ScrollContainer.new()
	insp_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	insp_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var insp_col := VBoxContainer.new()
	insp_col.add_theme_constant_override("separation", 6)
	insp_frame.add_child(insp_col)
	insp_col.add_child(insp_scroll)
	_inspector_foot = VBoxContainer.new()
	_inspector_foot.name = "ChartInspectorFoot"
	insp_col.add_child(_inspector_foot)
	var insp_pad := MarginContainer.new()
	insp_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_pad.add_theme_constant_override("margin_right", 12)
	insp_scroll.add_child(insp_pad)

	_inspector_box = VBoxContainer.new()
	_inspector_box.add_theme_constant_override("separation", 4)
	_inspector_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_pad.add_child(_inspector_box)

	# --- Bottom Fleet Ribbon ---
	var ribbon_frame := PanelContainer.new()
	ribbon_frame.name = "ChartFleetRibbon"
	var rib_sb := StyleBoxFlat.new()
	rib_sb.bg_color = Color(0.945, 0.910, 0.835, 1.0)
	rib_sb.border_color = Color(0.78, 0.68, 0.52)
	rib_sb.set_border_width_all(1)
	rib_sb.set_corner_radius_all(10)
	rib_sb.content_margin_left = 8.0
	rib_sb.content_margin_right = 8.0
	rib_sb.content_margin_top = 6.0
	rib_sb.content_margin_bottom = 6.0
	ribbon_frame.add_theme_stylebox_override("panel", rib_sb)
	root.add_child(ribbon_frame)

	_fleet_ribbon = HBoxContainer.new()
	_fleet_ribbon.add_theme_constant_override("separation", 8)
	ribbon_frame.add_child(_fleet_ribbon)


func _on_ground_clicked(ground_id: String) -> void:
	_selected_ground = ground_id
	_inspector_mode = "ground"
	refresh()


func _on_boat_clicked(boat_id: String) -> void:
	_selected_boat = boat_id
	_inspector_mode = "trip"
	refresh()


## Shows a harbor's port card: who runs it, how it does, and Sail or Charter.
func select_port(harbor_id: String) -> void:
	_selected_port = harbor_id
	_inspector_mode = "port"
	refresh()


func _rebuild_header_pills() -> void:
	for c in _header_pills.get_children():
		_header_pills.remove_child(c)
		c.queue_free()
	var at_sea := sim.fleet.get_trips_count()
	var total := sim.fleet.boats.size()
	var berths := sim.fleet.get_max_berths()
	_header_pills.add_child(_pill("boat", Loc.f("%d/%d at sea", [at_sea, total]), HarborHUD.ACCENT_ORANGE if at_sea > 0 else HarborHUD.INK_MUTED))
	_header_pills.add_child(_pill("harbor", Loc.f("Berths %d/%d", [total, berths]), HudIcons.TEAL))
	if sim.weather != null:
		var w_info := sim.weather.get_state_info()
		var w_pill := _pill(str(w_info.get("icon", "weather_clear")), str(w_info.get("name", "Clear")), INK_DARK)
		var fc := sim.weather.get_forecast()
		var fc_lines: Array[String] = [Loc.f("Today: %s", sim.weather.summary_line())]
		for f: Dictionary in fc:
			fc_lines.append(Loc.f("+%dd: %s", [int(f["day_offset"]), str(f["name"])]))
		w_pill.tooltip_text = Loc.join("\n", fc_lines)
		_header_pills.add_child(w_pill)
		for f: Dictionary in fc:
			var fp := _pill(str(f["icon"]), Loc.f("+%dd", int(f["day_offset"])), HarborHUD.INK_MUTED)
			fp.name = "ForecastPill_%d" % int(f["day_offset"])
			fp.tooltip_text = Loc.f("+%d day%s: %s\n%s", [
				int(f["day_offset"]), "" if int(f["day_offset"]) == 1 else "s",
				str(f["name"]), str(f.get("description", "")),
			])
			_header_pills.add_child(fp)
	var stock_unlocked := sim.town != null and sim.town.is_stock_info_unlocked()
	var stock_btn := Button.new()
	stock_btn.name = "StockOverlayToggle"
	stock_btn.toggle_mode = true
	stock_btn.disabled = not stock_unlocked
	stock_btn.button_pressed = stock_unlocked and _show_stock_overlay
	stock_btn.text = "Stock" if stock_unlocked else "Stock (Locked)"
	stock_btn.icon = HudIcons.get_icon("fish" if stock_unlocked else "lock")
	stock_btn.custom_minimum_size = Vector2(0, 26)
	stock_btn.add_theme_font_size_override("font_size", 11)
	stock_btn.add_theme_constant_override("icon_max_width", 13)
	stock_btn.tooltip_text = "Toggle fish stock ecology bars on the chart" if stock_unlocked else "Reach 2 hearts with Dr. Noor Haddad or finish Chapter 2 to unlock stock survey data."
	stock_btn.pressed.connect(func() -> void:
		_show_stock_overlay = stock_btn.button_pressed
		refresh()
	)
	_header_pills.add_child(stock_btn)
	_header_pills.add_child(_pill("clock", Loc.f("Y%d %s D%d", [sim.year, sim.get_season().capitalize(), sim.day_of_season]), HarborHUD.INK_MUTED))


func _rebuild_inspector() -> void:
	for c in _inspector_foot.get_children():
		_inspector_foot.remove_child(c)
		c.queue_free()
	for c in _inspector_box.get_children():
		_inspector_box.remove_child(c)
		c.queue_free()
	if _inspector_mode == "port":
		_build_port_inspector(_selected_port)
		return
	if _inspector_mode == "trip" and _selected_boat != "":
		var boat := sim.fleet.get_boat(_selected_boat)
		if not boat.is_empty():
			_build_trip_inspector(boat)
			return
	var g: Dictionary = sim.fleet.grounds_by_id.get(_selected_ground, {})
	if g.is_empty():
		_label(_inspector_box, "Select a ground node or boat chip on the chart.", 13, false, HarborHUD.INK_MUTED, true)
		return
	_build_ground_inspector(g)


func _build_port_inspector(harbor_id: String) -> void:
	var h := sim.get_harbor(harbor_id)
	var def := sim.branches.get_def(harbor_id)
	_label(_inspector_box, "HARBOR", 10, true, HarborHUD.INK_MUTED, false, HORIZONTAL_ALIGNMENT_CENTER)
	_label(_inspector_box, str(def.get("name", SimHarbor.HOME_NAME)), 18, true, HarborHUD.ACCENT_ORANGE, false, HORIZONTAL_ALIGNMENT_CENTER)
	_label(_inspector_box, str(def.get("description", "Home. The cove, the town of Lyngvik and the lighthouse on the headland.")), 12, false, HarborHUD.INK_MUTED, true, HORIZONTAL_ALIGNMENT_CENTER)
	_inspector_box.add_child(HSeparator.new())
	if h == null:
		var info := sim.branches.charter_info(harbor_id)
		for reason: Variant in info["reasons"]:
			_label(_inspector_box, str(reason), 12, true, HarborHUD.ACCENT_ORANGE_HOVER, true, HORIZONTAL_ALIGNMENT_CENTER)
		if bool(info["buyable"]):
			var charter := BranchPanel.make_charter_button(hud, sim, harbor_id)
			if not charter.disabled:
				_style_primary_btn(charter)
			_inspector_box.add_child(charter)
		return

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_inspector_box.add_child(grid)
	_stat_kv(grid, "Boats out", "%d/%d" % [h.fleet.trips.size(), h.fleet.boats.size()])
	_stat_kv(grid, "Crew", str(h.crew.hired_staff.size()))
	_stat_kv(grid, "Fish in stock", str(h.fish_in_stock()))
	if not h.is_home():
		var net := SimHarbor.ledger_net(h.week)
		_stat_kv(grid, "This week", Loc.f("%s$%.0f", ["-" if net < 0.0 else "+", absf(net)]))
		var mgr := sim.branches.get_manager(h)
		_label(_inspector_box, Loc.f("%s runs the office.", str(mgr["name"])) if not mgr.is_empty() else "No manager yet.", 12, true, HarborHUD.GOOD_GREEN if not mgr.is_empty() else HarborHUD.ACCENT_ORANGE_HOVER, false, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_stat_kv(grid, "Harbor tier", str(h.layout.tier))
	for sh in sim.freight.shipments:
		if str(sh["to"]) == harbor_id:
			_label(_inspector_box, Loc.f("Ferry in %d day%s: %s", [int(sh["days_left"]), "" if int(sh["days_left"]) == 1 else "s", BranchPanel.describe_load(sh)]), 11, false, HudIcons.TEAL, true, HORIZONTAL_ALIGNMENT_CENTER)
	_inspector_box.add_child(HSeparator.new())
	var here := h == sim.view_harbor()
	var sail := Button.new()
	sail.name = "ChartSailButton"
	sail.text = "You are here" if here else Loc.f("Sail to %s", h.name)
	sail.disabled = here
	sail.tooltip_text = "This harbor is on screen" if here else Loc.f("Switch to %s. V sails to the next harbor.", h.name)
	if not here:
		sail.icon = HudIcons.get_icon("boat", Color.WHITE)
		_style_primary_btn(sail)
	sail.pressed.connect(func() -> void: hud.sail_requested.emit(harbor_id))
	_inspector_box.add_child(sail)
	var office := Button.new()
	office.name = "ChartHarborsButton"
	office.text = "Harbors & Freight (B)"
	office.icon = HudIcons.get_icon("crate")
	office.pressed.connect(func() -> void:
		close()
		hud.open_panel("branch"))
	_inspector_box.add_child(office)


## "" when the ground is fished from the harbor on screen, else that harbor.
func _ground_harbor(g: Dictionary) -> String:
	return str(g.get("harbor", SimHarbor.HOME))


func _build_ground_inspector(g: Dictionary) -> void:
	var gid := str(g["id"])
	var gname := str(g.get("name", gid))
	var available := bool(g.get("available", true))
	var unlocked := sim.is_ground_unlocked(gid)
	var prog := sim.journal_progress(gid)

	_label(_inspector_box, "FISHING GROUND", 10, true, HarborHUD.INK_MUTED, false, HORIZONTAL_ALIGNMENT_CENTER)
	_label(_inspector_box, gname, 18, true, HarborHUD.ACCENT_ORANGE, false, HORIZONTAL_ALIGNMENT_CENTER)

	var badges := HFlowContainer.new()
	badges.alignment = FlowContainer.ALIGNMENT_CENTER
	badges.add_theme_constant_override("h_separation", 4)
	badges.add_theme_constant_override("v_separation", 4)
	_inspector_box.add_child(badges)
	if not available:
		badges.add_child(_pill("lock", "Uncharted", HarborHUD.INK_MUTED))
		if g.has("harbor"):
			badges.add_child(_pill("harbor", Loc.f("From %s", str(sim.branches.get_def(_ground_harbor(g)).get("name", ""))), HudIcons.TEAL))
	elif not unlocked:
		badges.add_child(_pill("lock", "Locked", HarborHUD.ACCENT_ORANGE))
	else:
		badges.add_child(_pill("check", "Open", HarborHUD.GOOD_GREEN))
	for b in g.get("bands", []):
		var bs := str(b)
		var bc: Color = BAND_COLORS.get(bs, HudIcons.TEAL)
		badges.add_child(_pill("wave", bs.capitalize(), bc))

	if available and not unlocked and sim.fleet.is_local_ground(g):
		HudPanel.add_task_rows(_inspector_box, sim, "ground:" + gid)
	_inspector_box.add_child(HSeparator.new())
	var fc := sim.fleet.trip_forecast(gid, "crew", [], SimFleet.DEFAULT_BOAT_ID, {})
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_inspector_box.add_child(grid)
	_stat_kv(grid, "Sea Days", Loc.f("%dd", int(g.get("sea_days", 2))))
	_stat_kv(grid, "Travel", "Same day" if int(fc.get("travel_days", 1)) <= 0 else Loc.f("%dd", int(fc.get("travel_days", 1))))
	_stat_kv(grid, "Fuel & Prep", Money.text(float(fc.get("total_cost", float(g.get("fuel_cost", 20)) + 22.0))))
	_stat_kv(grid, "Storm Odds", "%d%%" % int(round(float(fc.get("storm_odds", g.get("storm_odds", 0.1))) * 100.0)))

	_build_pots_section(gid)

	# Per-ground weather forecast badge (M14 #76)
	if sim.weather != null:
		var gw := sim.weather.get_ground_weather(gid, 0)
		var gw_row := HBoxContainer.new()
		gw_row.alignment = BoxContainer.ALIGNMENT_CENTER
		gw_row.add_theme_constant_override("separation", 4)
		_inspector_box.add_child(gw_row)
		gw_row.add_child(_pill(str(gw.get("icon", "weather_clear")), Loc.f("Weather: %s", str(gw.get("name", "Clear"))), INK_DARK))

	# Fish stock ecology survey overlay (M14 #80, unlocked by Dr. Haddad / Ch2)
	if sim.ecology != null and _is_stock_overlay_active():
		_inspector_box.add_child(HSeparator.new())
		var stocks := sim.ecology.get_ground_stocks(gid)
		var g_avg := sim.ecology.get_ground_stock_avg(gid)
		var resting := sim.ecology.is_resting(gid)
		var st_hdr := HBoxContainer.new()
		st_hdr.name = "StockSurveySection"
		_inspector_box.add_child(st_hdr)
		var st_k := _label(st_hdr, "Fish Stock Survey", 11, true, HarborHUD.INK_MUTED)
		st_k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var st_v_col := _stock_color(g_avg)
		_label(st_hdr, Loc.f("%.0f%% avg", g_avg), 11, true, st_v_col)
		if resting:
			var rest_row := HBoxContainer.new()
			rest_row.alignment = BoxContainer.ALIGNMENT_CENTER
			_inspector_box.add_child(rest_row)
			rest_row.add_child(_pill("check", "Resting (2x regrowth)", HarborHUD.GOOD_GREEN))
		for st: Dictionary in stocks:
			var sp_id := str(st.get("species_id", ""))
			var pct := float(st.get("stock", 100.0))
			var absent := bool(st.get("absent", false))
			var row_vb := VBoxContainer.new()
			row_vb.name = "StockBar_%s_%s" % [gid, sp_id]
			row_vb.add_theme_constant_override("separation", 1)
			_inspector_box.add_child(row_vb)
			var rh := HBoxContainer.new()
			row_vb.add_child(rh)
			var rl := _label(rh, str(st.get("species_name", sp_id)), 10, false, INK_DARK)
			rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var rv_txt := Loc.f("Absent (%.0f%%)", pct) if absent else "%.0f%%" % pct
			_label(rh, rv_txt, 10, true, _stock_color(pct))
			var sbar := ProgressBar.new()
			sbar.max_value = 100.0
			sbar.value = pct
			sbar.show_percentage = false
			sbar.custom_minimum_size = Vector2(0, 6)
			_style_bar(sbar, _stock_color(pct))
			row_vb.add_child(sbar)
		var sea_lbl := _label(_inspector_box, Loc.f("Overall Sea Health: %.0f%%", sim.ecology.get_sea_health()), 10, false, HarborHUD.INK_MUTED, false, HORIZONTAL_ALIGNMENT_CENTER)
		sea_lbl.name = "ChartSeaHealthLabel"

	# Species journal progress bar (justify-between label + count)
	_inspector_box.add_child(HSeparator.new())
	var disc := int(prog.get("discovered", 0))
	var tot := maxi(1, int(prog.get("total", 1)))
	var sp_hdr := HBoxContainer.new()
	_inspector_box.add_child(sp_hdr)
	var sp_k := _label(sp_hdr, "Species Seen", 11, true, HarborHUD.INK_MUTED)
	sp_k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(sp_hdr, "%d / %d" % [disc, int(prog.get("total", 0))], 11, true, INK_DARK)
	var bar := ProgressBar.new()
	bar.max_value = float(tot)
	bar.value = float(disc)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	_style_bar(bar, HudIcons.TEAL)
	_inspector_box.add_child(bar)

	var species := sim.species_db.catchable_species(gid)
	if not species.is_empty():
		var sp_flow := HFlowContainer.new()
		sp_flow.alignment = FlowContainer.ALIGNMENT_CENTER
		sp_flow.add_theme_constant_override("h_separation", 4)
		sp_flow.add_theme_constant_override("v_separation", 3)
		_inspector_box.add_child(sp_flow)
		for sp in species.slice(0, 6):
			var sp_id := str(sp.get("id", ""))
			var seen := int(sim.journal_entry(sp_id).get("caught", 0)) > 0
			var chip_text := str(sp.get("name", sp_id)) if seen else "???"
			sp_flow.add_child(_pill("fish", chip_text, INK_DARK if seen else HarborHUD.INK_MUTED))

	# Actions
	var plan_btn := Button.new()
	plan_btn.name = "ChartPlanTripButton"
	plan_btn.text = "Plan Trip Here"
	plan_btn.icon = HudIcons.get_icon("boat", Color.WHITE)
	plan_btn.disabled = not (available and unlocked)
	plan_btn.tooltip_text = "Open Plan Trip drawer" if available and unlocked else (sim.fleet.ground_lock_reason(gid) if available else "Ground is not yet open")
	var base := _ground_harbor(g)
	var elsewhere := not plan_btn.disabled and base != sim.view_harbor().id
	if elsewhere:
		plan_btn.text = Loc.f("Sail to %s", sim.get_harbor(base).name)
		plan_btn.tooltip_text = Loc.f("Boats reach this ground from %s", sim.get_harbor(base).name)
	if not plan_btn.disabled:
		_style_primary_btn(plan_btn)
	plan_btn.pressed.connect(func() -> void:
		if elsewhere:
			hud.sail_requested.emit(base)
			return
		close()
		hud.open_panel("trip")
	)
	_inspector_foot.add_child(plan_btn)

	var journal_btn := Button.new()
	journal_btn.text = "Open Fish Journal (J)"
	journal_btn.icon = HudIcons.get_icon("book")
	journal_btn.pressed.connect(func() -> void:
		close()
		hud.show_journal()
	)
	_inspector_box.add_child(journal_btn)


## Pots at this ground: the strings in the water, and one row to set more.
func _build_pots_section(gid: String) -> void:
	var species := sim.species_db.pot_species(gid)
	if species.is_empty() or _ground_harbor(sim.fleet.grounds_by_id[gid]) != sim.view_harbor().id or not sim.is_ground_unlocked(gid):
		return
	var pots := sim.pots
	_inspector_box.add_child(HSeparator.new())
	var section := VBoxContainer.new()
	section.name = "PotsSection"
	section.add_theme_constant_override("separation", 5)
	_inspector_box.add_child(section)
	var head := HBoxContainer.new()
	section.add_child(head)
	var title := _label(head, Loc.f("%s pots", str(species[0]["name"])), 12, true, HarborHUD.INK_MUTED)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(head, Loc.f("%d of %d free", [pots.pots_free(), pots.owned]), 12, true, INK_DARK)
	if HudPanel.add_task_rows(section, sim, SimPots.UNLOCK):
		return

	for string in pots.strings_at(gid):
		_add_string_row(section, string)

	var out_at_risk := not pots.strings_at(gid).is_empty() or pots.pots_free() > 0
	var storm := pots.storm_in(gid)
	if out_at_risk and storm > 0:
		_label(section, "Storm tomorrow. It can wreck pots." if storm == 1 else Loc.f("Storm in %d days. It can wreck pots.", storm), 12, true, HudIcons.RED, true)
	if pots.pots_free() == 0 and pots.owned > 0:
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	section.add_child(row)
	var lead := _label(row, "Set", 12, true, INK_DARK)
	lead.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for n in range(1, SimPots.number("max_string") + 1):
		var why := pots.set_reason(gid, n)
		var btn := Button.new()
		btn.name = "SetPots%d" % n
		btn.text = str(n)
		btn.icon = HudIcons.get_icon("pot")
		btn.add_theme_constant_override("icon_max_width", 16)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.disabled = why != ""
		btn.tooltip_text = why if why != "" else Loc.f("Set %d pot%s for %d bait. Ready in %d days.", [n, "" if n == 1 else "s", n, SimPots.number("ready_day")])
		btn.pressed.connect(func() -> void:
			var res := pots.set_pots(gid, n)
			hud.show_toast(Loc.f("%d pot%s set. Ready in %d days.", [n, "" if n == 1 else "s", SimPots.number("ready_day")]) if bool(res["ok"]) else str(res["reason"]))
			refresh())
		row.add_child(btn)
	var why_one := pots.set_reason(gid, 1)
	if why_one != "":
		_label(section, why_one, 12, false, HarborHUD.INK_MUTED, true)


func _add_string_row(section: VBoxContainer, string: Dictionary) -> void:
	var pots := sim.pots
	var id := int(string["id"])
	var state := pots.state(string)
	var left := SimPots.number("ready_day") - pots.days_out(string)
	var notes := {
		"soaking": [Loc.f("Ready in %d day%s", [left, "" if left == 1 else "s"]), HarborHUD.INK_MUTED],
		"best": ["Ready to haul", HarborHUD.GOOD_GREEN],
		"fading": ["Bait running out", HarborHUD.ACCENT_ORANGE_HOVER],
		"empty": ["Bait gone", HudIcons.RED],
	}
	var row := HBoxContainer.new()
	row.name = "PotString_%d" % id
	row.add_theme_constant_override("separation", 6)
	section.add_child(row)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	_label(col, Loc.f("%d pot%s", [int(string["count"]), "" if int(string["count"]) == 1 else "s"]), 13, true, INK_DARK)
	_label(col, str(notes[state][0]), 12, true, notes[state][1] as Color)
	var btn := Button.new()
	btn.name = "HaulPots_%d" % id
	btn.text = "Haul in" if state != "soaking" else "Take in"
	btn.tooltip_text = "Bring the catch to the Cold Store" if state != "soaking" else "Nothing in them yet, and the bait is lost"
	if state == "best":
		_style_primary_btn(btn)
	btn.pressed.connect(func() -> void:
		if state == "soaking" and not btn.has_meta("sure"): # the bait goes with it, so ask once
			btn.set_meta("sure", true)
			btn.text = "Lose the bait?"
			return
		var res := pots.haul(id)
		hud.show_toast(str(res.get("text", res["reason"])) if state != "soaking" else "Pots back on the quay.")
		refresh())
	row.add_child(btn)


func _build_trip_inspector(boat: Dictionary) -> void:
	var boat_id := str(boat["id"])
	var trip := sim.fleet.get_trip_for_boat(boat_id)
	var hull_info := sim.fleet.get_hull_info(str(boat.get("hull", "skiff")))
	var cond := float(boat.get("condition", 100.0))

	_label(_inspector_box, Loc.t(str(hull_info.get("name", "Boat"))).to_upper(), 10, true, HarborHUD.INK_MUTED, false, HORIZONTAL_ALIGNMENT_CENTER)
	_label(_inspector_box, str(boat.get("name", boat_id)), 18, true, HarborHUD.ACCENT_ORANGE, false, HORIZONTAL_ALIGNMENT_CENTER)

	var cond_hdr := HBoxContainer.new()
	_inspector_box.add_child(cond_hdr)
	var cond_k := _label(cond_hdr, "Hull Condition", 11, true, HarborHUD.INK_MUTED)
	cond_k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(cond_hdr, "%d%%" % int(round(cond)), 11, true, INK_DARK)
	var cbar := ProgressBar.new()
	cbar.max_value = 100.0
	cbar.value = cond
	cbar.show_percentage = false
	cbar.custom_minimum_size = Vector2(0, 8)
	_style_bar(cbar, HarborHUD.GOOD_GREEN if cond >= 60.0 else (HudIcons.GOLD if cond >= 35.0 else HudIcons.RED))
	_inspector_box.add_child(cbar)

	_inspector_box.add_child(HSeparator.new())
	if trip.is_empty():
		_label(_inspector_box, Loc.f("Moored at Berth %d", (int(boat.get("berth_index", 0)) + 1)), 13, true, HudIcons.TEAL, false, HORIZONTAL_ALIGNMENT_CENTER)
		_label(_inspector_box, "Ready to sail. Pick a fishing ground or manage standing orders.", 11, false, HarborHUD.INK_MUTED, true, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_label(_inspector_box, Loc.f("Bound for %s", str(trip.get("ground_name", ""))), 13, true, INK_DARK, false, HORIZONTAL_ALIGNMENT_CENTER)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		_inspector_box.add_child(grid)
		_stat_kv(grid, "Phase", str(trip.get("phase", "")).capitalize())
		_stat_kv(grid, "ETA", Loc.f("%d day%s", [int(trip.get("days_remaining", 0)), "" if int(trip.get("days_remaining", 0)) == 1 else "s"]))
		_stat_kv(grid, "Skipper", "Owner" if str(trip.get("skipper", "")) == SimFleet.OWNER else "Crew")
		_stat_kv(grid, "Storm Odds", "%d%%" % int(round(float(trip.get("storm_odds", 0.0)) * 100.0)))

		var crew_ids: Array = trip.get("crew_ids", [])
		if not crew_ids.is_empty():
			_label(_inspector_box, "CREW ABOARD", 10, true, HarborHUD.INK_MUTED, false, HORIZONTAL_ALIGNMENT_CENTER)
			var cf := HFlowContainer.new()
			cf.alignment = FlowContainer.ALIGNMENT_CENTER
			cf.add_theme_constant_override("h_separation", 4)
			cf.add_theme_constant_override("v_separation", 4)
			_inspector_box.add_child(cf)
			for cid in crew_ids:
				var m := sim.crew.get_member(str(cid))
				if not m.is_empty():
					var chip := PanelContainer.new()
					var csb := StyleBoxFlat.new()
					csb.bg_color = Color(0.955, 0.928, 0.875)
					csb.border_color = Color(0.78, 0.70, 0.56, 0.55)
					csb.set_border_width_all(1)
					csb.set_corner_radius_all(8)
					csb.content_margin_left = 4.0
					csb.content_margin_right = 7.0
					csb.content_margin_top = 2.0
					csb.content_margin_bottom = 2.0
					chip.add_theme_stylebox_override("panel", csb)
					var chb := HBoxContainer.new()
					chb.add_theme_constant_override("separation", 4)
					chip.add_child(chb)
					var pt := TextureRect.new()
					var tex := sim.crew.portrait_texture(m)
					pt.texture = tex if tex != null else HudIcons.get_icon("staff", INK_DARK)
					pt.custom_minimum_size = Vector2(20, 20)
					pt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					pt.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					chb.add_child(pt)
					_label(chb, Loc.f("%s Lv.%d", [m["name"], int(m.get("level", 1))]), 11, true, INK_DARK)
					cf.add_child(chip)
		for eff: Dictionary in trip.get("pair_effects", []):
			var kind := str(eff.get("kind", "synergy"))
			var col := HarborHUD.GOOD_GREEN if kind == "synergy" else HarborHUD.ACCENT_ORANGE_HOVER
			var banner := PanelContainer.new()
			var bsb := StyleBoxFlat.new()
			bsb.bg_color = Color(col.r, col.g, col.b, 0.09)
			bsb.set_corner_radius_all(6)
			bsb.content_margin_left = 6.0
			bsb.content_margin_right = 6.0
			bsb.content_margin_top = 3.0
			bsb.content_margin_bottom = 3.0
			banner.add_theme_stylebox_override("panel", bsb)
			_label(banner, str(eff.get("message", "")), 10, true, col, true, HORIZONTAL_ALIGNMENT_CENTER)
			_inspector_box.add_child(banner)

	var order := sim.fleet.get_standing_order(boat_id)
	if not order.is_empty() and bool(order.get("enabled", false)):
		_inspector_box.add_child(HSeparator.new())
		var g_label := str(sim.fleet.grounds_by_id.get(str(order.get("ground_id", "")), {}).get("name", ""))
		var pill_row := HBoxContainer.new()
		pill_row.alignment = BoxContainer.ALIGNMENT_CENTER
		_inspector_box.add_child(pill_row)
		pill_row.add_child(_pill("repeat", Loc.f("Auto: %s (%d done)", [g_label, int(order.get("trips_completed", 0))]), HudIcons.TEAL))
		var paused := str(order.get("paused_reason", ""))
		if paused != "":
			_label(_inspector_box, paused, 11, false, HarborHUD.ACCENT_ORANGE_HOVER, true, HORIZONTAL_ALIGNMENT_CENTER)

	_inspector_box.add_child(HSeparator.new())
	if trip.is_empty() and cond < 99.9:
		var rep_cost := sim.fleet.get_repair_cost(boat_id)
		var rep_btn := Button.new()
		rep_btn.text = Loc.f("Repair Hull ($%.0f)", rep_cost)
		rep_btn.icon = HudIcons.get_icon("wrench")
		rep_btn.disabled = sim.money < rep_cost
		rep_btn.pressed.connect(func() -> void:
			var r := sim.fleet.repair_boat(boat_id)
			hud.show_toast("Hull repaired!" if bool(r.get("ok", false)) else str(r.get("reason", "")))
			refresh()
		)
		_inspector_box.add_child(rep_btn)

	var shed_btn := Button.new()
	shed_btn.text = "Open Boat Shed"
	shed_btn.icon = HudIcons.get_icon("boat")
	shed_btn.custom_minimum_size = Vector2(0, 34)
	shed_btn.pressed.connect(func() -> void:
		close()
		hud.open_panel("boatshed")
	)
	_inspector_box.add_child(shed_btn)


func _rebuild_fleet_ribbon() -> void:
	for c in _fleet_ribbon.get_children():
		_fleet_ribbon.remove_child(c)
		c.queue_free()
	var title := _label(_fleet_ribbon, "FLEET", 11, true, HarborHUD.INK_MUTED)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	for boat in sim.fleet.boats:
		var bid := str(boat["id"])
		var trip := sim.fleet.get_trip_for_boat(bid)
		var cond := int(round(float(boat.get("condition", 100.0))))
		var btn := Button.new()
		btn.name = "FleetChip_%s" % bid
		btn.toggle_mode = true
		btn.button_pressed = (_inspector_mode == "trip" and _selected_boat == bid)
		btn.custom_minimum_size = Vector2(160, 42)
		btn.icon = HudIcons.get_icon("boat")
		btn.add_theme_constant_override("icon_max_width", 18)
		var status := "At berth" if trip.is_empty() else Loc.f("%dd left", int(trip.get("days_remaining", 0)))
		btn.text = Loc.f("%s (%d%%)  %s", [str(boat.get("name", bid)), cond, status])
		btn.tooltip_text = Loc.f("Inspect %s", str(boat.get("name", bid)))
		btn.pressed.connect(func() -> void: _on_boat_clicked(bid))
		_fleet_ribbon.add_child(btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fleet_ribbon.add_child(spacer)

	var buy_btn := Button.new()
	buy_btn.text = "Fleet & Repair"
	buy_btn.icon = HudIcons.get_icon("wrench")
	buy_btn.custom_minimum_size = Vector2(0, 42)
	buy_btn.pressed.connect(func() -> void:
		close()
		hud.open_panel("boatshed")
	)
	_fleet_ribbon.add_child(buy_btn)

	var plan_btn := Button.new()
	plan_btn.text = "Plan Trip"
	plan_btn.icon = HudIcons.get_icon("boat", Color.WHITE)
	plan_btn.custom_minimum_size = Vector2(0, 42)
	_style_primary_btn(plan_btn)
	plan_btn.pressed.connect(func() -> void:
		close()
		hud.open_panel("trip")
	)
	_fleet_ribbon.add_child(plan_btn)


func _label(parent: Node, text: String, size: int, heading: bool, color: Color = INK_DARK, wrap: bool = false, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	if heading:
		l.add_theme_font_override("font", HEADING_FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func _cached_style(key: String, builder: Callable) -> StyleBox:
	if _style_cache.has(key):
		return _style_cache[key] as StyleBox
	var sb: StyleBox = builder.call() as StyleBox
	_style_cache[key] = sb
	return sb


func _stat_kv(grid: GridContainer, k: String, v: String) -> void:
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tsb := _cached_style("stat_kv", func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0.955, 0.928, 0.875)
		s.border_color = Color(0.84, 0.77, 0.65, 0.55)
		s.set_border_width_all(1)
		s.set_corner_radius_all(8)
		s.content_margin_left = 6.0
		s.content_margin_right = 6.0
		s.content_margin_top = 4.0
		s.content_margin_bottom = 5.0
		return s
	)
	tile.add_theme_stylebox_override("panel", tsb)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	tile.add_child(col)
	_label(col, k, 9, true, HarborHUD.INK_MUTED, false, HORIZONTAL_ALIGNMENT_CENTER)
	_label(col, v, 13, true, INK_DARK, false, HORIZONTAL_ALIGNMENT_CENTER)
	grid.add_child(tile)


func _pill(icon_name: String, text: String, color: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := _cached_style("pill|" + color.to_html(true), func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0.95, 0.92, 0.86, 0.96)
		s.border_color = Color(color.r, color.g, color.b, 0.55)
		s.set_border_width_all(1)
		s.set_corner_radius_all(6)
		s.content_margin_left = 6.0
		s.content_margin_right = 6.0
		s.content_margin_top = 2.0
		s.content_margin_bottom = 2.0
		return s
	)
	pc.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	pc.add_child(hb)
	hb.add_child(HudPanel.make_icon_rect(icon_name, color, 12.0))
	_label(hb, text, 11, true, color)
	return pc


func _stock_color(pct: float) -> Color:
	if pct >= 70.0:
		return HarborHUD.GOOD_GREEN
	if pct >= 40.0:
		return Color(0.84, 0.58, 0.16)
	return Color(0.80, 0.28, 0.20)


func _style_bar(bar: ProgressBar, fill_col: Color) -> void:
	var bg := _cached_style("bar_bg", func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0.84, 0.79, 0.70)
		s.set_corner_radius_all(5)
		return s
	)
	var fg := _cached_style("bar_fg|" + fill_col.to_html(true), func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = fill_col
		s.set_corner_radius_all(5)
		return s
	)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)


func _style_primary_btn(btn: Button) -> void:
	var normal := _cached_style("pri_normal", func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = HarborHUD.ACCENT_ORANGE
		s.border_color = Color(0.70, 0.27, 0.09)
		s.border_width_bottom = 3
		s.set_corner_radius_all(9)
		s.content_margin_left = 12.0
		s.content_margin_right = 12.0
		s.content_margin_top = 6.0
		s.content_margin_bottom = 7.0
		return s
	) as StyleBoxFlat
	var hover := _cached_style("pri_hover", func() -> StyleBox:
		var s := normal.duplicate() as StyleBoxFlat
		s.bg_color = HarborHUD.ACCENT_ORANGE.lightened(0.08)
		return s
	)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)


## Inner custom Control that paints the hand-illustrated nautical sea chart.
class _SeaChartCanvas extends Control:
	signal ground_clicked(ground_id: String)
	signal boat_clicked(boat_id: String)
	signal port_clicked(harbor_id: String)

	const PORT_LAND := {
		"saltbridge": Color(0.60, 0.60, 0.46),
		"kestrel_rock": Color(0.50, 0.54, 0.53),
	}

	## Below LAND_FULL_SIZE the land shrinks with the chart: its shapes are drawn
	## in pixels, and a coast wider than the chart crosses itself (#275).
	const LAND_FULL_SIZE := Vector2(640, 360)
	const MIN_DRAW_SIZE := Vector2(100, 100)
	## Pixels from the port. Saltbridge also runs along the left edge of the chart.
	const LAND_OUTLINES := {
		"saltbridge": [Vector2(6, -92), Vector2(-14, -56), Vector2(4, -24), Vector2(-6, 6), Vector2(-26, 24), Vector2(-14, 58), Vector2(-34, 96)],
		"kestrel_rock": [Vector2(-34, 6), Vector2(-28, -14), Vector2(-10, -26), Vector2(14, -24), Vector2(32, -8), Vector2(28, 12), Vector2(6, 18), Vector2(-16, 16)],
		"skarra": [Vector2(-92, -30), Vector2(-72, -68), Vector2(-18, -76), Vector2(54, -72), Vector2(96, -40), Vector2(88, 4), Vector2(44, -6), Vector2(12, 4), Vector2(-24, 2), Vector2(-58, -10)],
	}

	var selected_port: String = ""
	var hovered_port: String = ""
	var sim: HarborSim
	var selected_ground: String = "harbor_shallows"
	var selected_boat: String = ""
	var hovered_ground: String = ""
	var hovered_boat: String = ""
	var show_stock_overlay: bool = false
	var anim_time: float = 0.0

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			var pos := (event as InputEventMouseMotion).position
			hovered_boat = _hit_boat(pos)
			hovered_ground = "" if hovered_boat != "" else _hit_ground(pos)
			hovered_port = "" if hovered_boat != "" or hovered_ground != "" else _hit_port(pos)
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if (hovered_boat + hovered_ground + hovered_port) != "" else Control.CURSOR_ARROW
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				var bid := _hit_boat(mb.position)
				if bid != "":
					boat_clicked.emit(bid)
					accept_event()
					return
				var gid := _hit_ground(mb.position)
				if gid != "":
					ground_clicked.emit(gid)
					accept_event()
					return
				var port := _hit_port(mb.position)
				if port != "":
					port_clicked.emit(port)
					accept_event()

	func _uv(uv: Vector2) -> Vector2:
		return Vector2(uv.x * size.x, uv.y * size.y)

	func _route_mid(a: Vector2, b: Vector2) -> Vector2:
		var mid := (a + b) * 0.5
		var perp := Vector2(-(b.y - a.y), b.x - a.x).normalized()
		return mid + perp * (a.distance_to(b) * 0.14)

	func _bezier(a: Vector2, c: Vector2, b: Vector2, t: float) -> Vector2:
		return a.lerp(c, t).lerp(c.lerp(b, t), t)

	func _port_pos(harbor_id: String) -> Vector2:
		return _uv(SeaChartPanel.PORT_UV.get(harbor_id, SeaChartPanel.COVE_UV))

	func _hit_port(pos: Vector2) -> String:
		for hid: String in SeaChartPanel.PORT_UV:
			if pos.distance_to(_port_pos(hid) + (Vector2(0, -30) if hid == SimHarbor.HOME else Vector2.ZERO)) <= (52.0 if hid == SimHarbor.HOME else 34.0):
				return hid
		return ""

	## Ferries bow the other way than fishing trips, so the lanes stay apart.
	func _ferry_mid(a: Vector2, b: Vector2) -> Vector2:
		return (a + b) * 0.5 + Vector2(0, -size.y * 0.13)

	func _boat_pos(trip: Dictionary, harbor_id: String = "") -> Vector2:
		var a := _port_pos(harbor_id if harbor_id != "" else sim.view_harbor().id)
		var b_uv: Vector2 = SeaChartPanel.GROUND_UV.get(str(trip.get("ground_id", "")), Vector2(0.5, 0.5))
		var b := _uv(b_uv)
		var c := _route_mid(a, b)
		var t := 0.5
		var phase := str(trip.get("phase", "at_sea"))
		if phase == "provision":
			t = 0.22 + sin(anim_time * 1.4) * 0.02
		else:
			var rem := float(trip.get("days_remaining", 1))
			var tot := maxf(1.0, float(trip.get("total_sea_days", 2)))
			t = clampf(0.42 + (1.0 - rem / tot) * 0.48, 0.35, 0.92)
		var p := _bezier(a, c, b, t)
		p.y += sin(anim_time * 2.4 + float(trip.get("id", 1))) * 2.5
		return p

	func _hit_ground(pos: Vector2) -> String:
		if sim == null:
			return ""
		for g in sim.fleet.grounds:
			var gid := str(g["id"])
			var uv: Vector2 = SeaChartPanel.GROUND_UV.get(gid, Vector2(-1, -1))
			if uv.x < 0.0:
				continue
			if pos.distance_to(_uv(uv)) <= 28.0:
				return gid
		return ""

	func _hit_boat(pos: Vector2) -> String:
		if sim == null:
			return ""
		for trip in sim.fleet.trips:
			if pos.distance_to(_boat_pos(trip)) <= 24.0:
				return str(trip.get("boat_id", ""))
		return ""

	func _draw() -> void:
		if size.x < MIN_DRAW_SIZE.x or size.y < MIN_DRAW_SIZE.y:
			return
		# 1. Bathymetry ocean layers (deep -> mid -> shallow coastal shelf)
		draw_rect(Rect2(Vector2.ZERO, size), SeaChartPanel.SEA_DEEP)
		var cove := _uv(SeaChartPanel.COVE_UV)
		draw_circle(cove + Vector2(0, size.y * 0.05), size.y * 0.62, Color(0.22, 0.42, 0.52, 0.55))
		draw_circle(cove + Vector2(0, size.y * 0.02), size.y * 0.43, SeaChartPanel.SEA_MID)
		draw_circle(cove, size.y * 0.27, SeaChartPanel.SEA_SHALLOW)
		# Soft contour rings
		for r in [0.27, 0.43, 0.62, 0.80]:
			draw_arc(cove + Vector2(0, size.y * 0.02), size.y * r, 0.0, TAU, 64, Color(0.92, 0.96, 0.96, 0.14), 1.4)

		# 2. Subtle latitude/longitude grid & rhumb lines
		var grid_col := Color(0.95, 0.92, 0.82, 0.10)
		for i in range(1, 6):
			var gx := size.x * float(i) / 6.0
			draw_line(Vector2(gx, 0), Vector2(gx, size.y), grid_col, 1.0)
		for j in range(1, 5):
			var gy := size.y * float(j) / 5.0
			draw_line(Vector2(0, gy), Vector2(size.x, gy), grid_col, 1.0)

		# 3. Hand-drawn compass rose (lower left)
		_draw_compass_rose(Vector2(size.x * 0.11, size.y * 0.80), minf(size.x, size.y) * 0.095)

		# 4. Skarra Isle silhouette + cove pier + lighthouse star
		_draw_skarra_isle(cove)

		if sim != null:
			_draw_branch_ports()
			_draw_ferry_lanes()

		# 5. Curved dashed routes from each harbor to its grounds
		if sim != null:
			for g in sim.fleet.grounds:
				var gid := str(g["id"])
				var uv: Vector2 = SeaChartPanel.GROUND_UV.get(gid, Vector2(-1, -1))
				if uv.x < 0.0:
					continue
				var dst := _uv(uv)
				var start := _port_pos(str(g.get("harbor", SimHarbor.HOME)))
				var mid := _route_mid(start, dst)
				var active := gid == selected_ground or gid == hovered_ground
				var avail := bool(g.get("available", true))
				var r_col := HarborHUD.ACCENT_ORANGE if active else (Color(0.98, 0.93, 0.78, 0.55) if avail else Color(0.75, 0.82, 0.84, 0.24))
				var r_w := 2.8 if active else 1.5
				var steps := 18
				for s in range(0, steps, 2):
					var p0 := _bezier(start, mid, dst, float(s) / float(steps))
					var p1 := _bezier(start, mid, dst, float(s + 1) / float(steps))
					draw_line(p0, p1, r_col, r_w)

			# 6. Ground node pins with species-seen progress ring
			for g in sim.fleet.grounds:
				_draw_ground_node(g)

			# 7. Animated live boat chips gliding along routes
			for h in sim.get_harbors():
				if h == sim.view_harbor():
					continue
				for trip in h.fleet.trips:
					_draw_remote_boat(_boat_pos(trip, h.id))
			for trip in sim.fleet.trips:
				_draw_boat_chip(trip)

		# 8. Brass chart border inset + scale bar
		draw_rect(Rect2(Vector2(6, 6), size - Vector2(12, 12)), Color(0.95, 0.88, 0.70, 0.35), false, 1.5)
		_draw_scale_bar(Vector2(size.x - 122, size.y - 26))

	func _land_scale() -> float:
		return minf(1.0, minf(size.x / LAND_FULL_SIZE.x, size.y / LAND_FULL_SIZE.y))

	## The outline of the land around a harbor, in canvas pixels.
	func land_outline(harbor_id: String) -> PackedVector2Array:
		var k := _land_scale()
		var pos := _port_pos(harbor_id)
		var pts := PackedVector2Array()
		if harbor_id == "saltbridge":
			pts.append_array([Vector2.ZERO, Vector2(size.x * 0.10, 0)])
		for off: Vector2 in LAND_OUTLINES[harbor_id]:
			pts.append(pos + off * k)
		if harbor_id == "saltbridge":
			pts.append(Vector2(0, pos.y + 128.0 * k))
		return pts

	## The same outline pulled inwards, so a strip of beach shows around the land.
	func land_inner(harbor_id: String, pts: PackedVector2Array) -> PackedVector2Array:
		var pos := _port_pos(harbor_id)
		var center := pos
		var pull := 0.12
		if harbor_id == "saltbridge":
			center = Vector2(0, pos.y * 0.5)
		elif harbor_id == SimHarbor.HOME:
			center = pos + Vector2(0, -36) * _land_scale()
			pull = 0.14
		var inner := PackedVector2Array()
		for p in pts:
			inner.append(p.lerp(center, pull))
		return inner

	func _land(harbor_id: String, fill: Color, edge_width: float) -> void:
		var pts := land_outline(harbor_id)
		draw_colored_polygon(pts, SeaChartPanel.LAND_EDGE)
		draw_colored_polygon(land_inner(harbor_id, pts), fill)
		draw_polyline(pts, Color(0.28, 0.36, 0.24, 0.75), edge_width)

	func _draw_branch_ports() -> void:
		var k := _land_scale()
		# Saltbridge: the mainland coast runs down the left edge.
		var salt := _port_pos("saltbridge")
		draw_circle(salt, size.y * 0.17, Color(SeaChartPanel.SEA_SHALLOW, 0.35))
		_land("saltbridge", PORT_LAND["saltbridge"], 1.6)
		for off: Vector2 in [Vector2(-34, -20), Vector2(-24, -26), Vector2(-14, -18), Vector2(-30, -8), Vector2(-18, -6)]:
			draw_rect(Rect2(salt + off * k, Vector2(8, 7) * k), Color(0.66, 0.28, 0.20))
		draw_rect(Rect2(salt + Vector2(-40, -32) * k, Vector2(4, 14) * k), Color(0.52, 0.24, 0.18)) # cannery stack
		# Kestrel Rock: a bare rock with its lighthouse.
		var rock := _port_pos("kestrel_rock")
		draw_circle(rock, size.y * 0.14, Color(SeaChartPanel.SEA_SHALLOW, 0.35))
		_land("kestrel_rock", PORT_LAND["kestrel_rock"], 1.6)
		draw_rect(Rect2(rock + Vector2(-3, -34) * k, Vector2(7, 20) * k), Color(0.93, 0.90, 0.84))
		draw_rect(Rect2(rock + Vector2(-3, -28) * k, Vector2(7, 5) * k), Color(0.70, 0.22, 0.17))
		var glow := 0.5 + 0.5 * sin(anim_time * 2.2 + 1.0)
		draw_circle(rock + Vector2(0.5, -36) * k, (4.0 + glow * 3.0) * k, Color(1.0, 0.85, 0.45, 0.45))
		for hid: String in SeaChartPanel.PORT_UV:
			_draw_port_tag(hid)

	func _draw_port_tag(hid: String) -> void:
		var home := hid == SimHarbor.HOME
		var pos := _port_pos(hid) + (Vector2(0, 14) if home else Vector2(0, 32))
		var open := sim.get_harbor(hid) != null
		var here := sim.view_harbor().id == hid
		var font := SeaChartPanel.HEADING_FONT
		var text := Loc.t("Skarra Cove" if home else str(sim.branches.get_def(hid)["name"]))
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		pos.x = clampf(pos.x, tw * 0.5 + 24.0, size.x - tw * 0.5 - 24.0)
		var box := Rect2(pos + Vector2(-tw * 0.5 - 18, -11), Vector2(tw + 26, 20))
		var active := hid == selected_port or hid == hovered_port
		var sb := StyleBoxFlat.new()
		sb.bg_color = HarborHUD.ACCENT_ORANGE if active else (SeaChartPanel.CHART_PAPER if open else Color(0.76, 0.80, 0.80, 0.85))
		sb.border_color = SeaChartPanel.INK_DARK if open else HarborHUD.INK_MUTED
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		draw_style_box(sb, box)
		var ink := Color.WHITE if active else (SeaChartPanel.INK_DARK if open else HarborHUD.INK_MUTED)
		draw_texture_rect(HudIcons.get_icon("pin" if here else ("harbor" if open else "lock"), ink), Rect2(box.position + Vector2(4, 4), Vector2(12, 12)), false)
		draw_string(font, box.position + Vector2(18, 14), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ink)

	func _draw_ferry_lanes() -> void:
		for r in sim.freight.routes:
			var a := _port_pos(str(r["a"]))
			var b := _port_pos(str(r["b"]))
			if sim.get_harbor(str(r["a"])) == null or sim.get_harbor(str(r["b"])) == null:
				continue
			var mid := _ferry_mid(a, b)
			# One batched call for the whole dotted lane.
			var dots := PackedVector2Array()
			for i in 40:
				dots.append(_bezier(a, mid, b, float(i) / 40.0))
				dots.append(_bezier(a, mid, b, (float(i) + 0.35) / 40.0))
			draw_multiline(dots, Color(1.0, 0.98, 0.90, 0.6), 2.2)
		for sh in sim.freight.shipments:
			var a := _port_pos(str(sh["from"]))
			var b := _port_pos(str(sh["to"]))
			var total := maxf(1.0, float(sh["days_total"]))
			var t := clampf((total - float(sh["days_left"]) + 0.5) / total, 0.1, 0.9)
			var pos := _bezier(a, _ferry_mid(a, b), b, t) + Vector2(0, sin(anim_time * 2.0 + float(sh["id"])) * 2.0)
			draw_circle(pos, 13.0, HudIcons.TEAL)
			draw_arc(pos, 13.0, 0.0, TAU, 24, SeaChartPanel.CHART_PAPER, 2.0)
			draw_texture_rect(HudIcons.get_icon("crate", Color.WHITE), Rect2(pos - Vector2(8, 8), Vector2(16, 16)), false)

	## Boats of a harbor that is not on screen: small and quiet.
	func _draw_remote_boat(pos: Vector2) -> void:
		draw_circle(pos, 8.0, Color(0.98, 0.95, 0.88, 0.85))
		draw_texture_rect(HudIcons.get_icon("boat"), Rect2(pos - Vector2(6, 6), Vector2(12, 12)), false)

	func _draw_skarra_isle(cove: Vector2) -> void:
		var k := _land_scale()
		_land(SimHarbor.HOME, SeaChartPanel.LAND_FILL, 1.8)
		# Tiny Lyngvik rooftops
		for house_off: Vector2 in [Vector2(-16, -34), Vector2(2, -38), Vector2(18, -32), Vector2(-4, -24)]:
			draw_rect(Rect2(cove + house_off * k, Vector2(9, 7) * k), Color(0.68, 0.22, 0.18))
		# Headland lighthouse marker
		var lh_pos := cove + Vector2(74, -12) * k
		var pulse := 0.5 + 0.5 * sin(anim_time * 3.0)
		var lh_open := sim != null and sim.town != null and sim.town.is_open("lighthouse")
		if lh_open:
			draw_circle(lh_pos, (11.0 + pulse * 5.0) * k, Color(1.0, 0.85, 0.45, 0.28))
		draw_circle(lh_pos, 4.5 * k, Color(1.0, 0.88, 0.55) if lh_open else Color(0.85, 0.82, 0.74))
		# Cove pier tick
		draw_line(cove + Vector2(0, -6) * k, cove + Vector2(0, 8) * k, Color(0.92, 0.80, 0.60), 4.0 * k)
		var font := SeaChartPanel.HEADING_FONT
		draw_string(font, cove + Vector2(-46, -50) * k, Loc.t("SKARRA ISLE"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.98, 0.96, 0.90))

	func _draw_compass_rose(center: Vector2, r: float) -> void:
		var line_col := Color(0.96, 0.90, 0.76, 0.45)
		draw_arc(center, r, 0.0, TAU, 36, line_col, 1.5)
		draw_arc(center, r * 0.72, 0.0, TAU, 32, Color(0.96, 0.90, 0.76, 0.25), 1.0)
		for i in range(4):
			var a := -PI * 0.5 + float(i) * PI * 0.5
			var tip := center + Vector2(cos(a), sin(a)) * (r * 1.15)
			var side_a := a + PI * 0.5
			var l := center + Vector2(cos(side_a), sin(side_a)) * (r * 0.22)
			var rr := center - Vector2(cos(side_a), sin(side_a)) * (r * 0.22)
			var col := HarborHUD.ACCENT_ORANGE if i == 0 else Color(0.96, 0.92, 0.82, 0.82)
			draw_colored_polygon(PackedVector2Array([tip, l, center]), col)
			draw_colored_polygon(PackedVector2Array([tip, rr, center]), col.darkened(0.28))
		draw_string(SeaChartPanel.HEADING_FONT, center + Vector2(-5, -r * 1.24), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, HarborHUD.ACCENT_ORANGE)

	func _draw_ground_node(g: Dictionary) -> void:
		var gid := str(g["id"])
		var uv: Vector2 = SeaChartPanel.GROUND_UV.get(gid, Vector2(-1, -1))
		if uv.x < 0.0:
			return
		var pos := _uv(uv)
		var avail := bool(g.get("available", true))
		var unlocked := sim.is_ground_unlocked(gid)
		var is_sel := gid == selected_ground
		var is_hov := gid == hovered_ground
		var r := 18.0 if (is_sel or is_hov) else 15.0

		if is_sel:
			draw_circle(pos, r + 9.0, Color(0.95, 0.52, 0.20, 0.26))
		elif is_hov:
			draw_circle(pos, r + 6.0, Color(0.98, 0.92, 0.78, 0.20))

		# Node medallion disc
		var fill := SeaChartPanel.CHART_PAPER if avail else Color(0.76, 0.80, 0.80, 0.55)
		var ring_col := HarborHUD.ACCENT_ORANGE if is_sel else (SeaChartPanel.INK_DARK if unlocked else HarborHUD.INK_MUTED)
		draw_circle(pos, r, fill)
		draw_arc(pos, r, 0.0, TAU, 28, ring_col, 2.5 if is_sel else 1.8)

		# Species-seen progress arc around the node (or stock health arc when overlay is on)
		var font := SeaChartPanel.HEADING_FONT
		if show_stock_overlay and sim.ecology != null:
			var g_avg := sim.ecology.get_ground_stock_avg(gid)
			var st_col := HarborHUD.GOOD_GREEN if g_avg >= 70.0 else (Color(0.84, 0.58, 0.16) if g_avg >= 40.0 else Color(0.80, 0.28, 0.20))
			draw_arc(pos, r + 4.5, 0.0, TAU, 24, Color(0.08, 0.14, 0.18, 0.45), 4.0)
			draw_arc(pos, r + 4.5, -PI * 0.5, -PI * 0.5 + TAU * clampf(g_avg / 100.0, 0.0, 1.0), 24, st_col, 3.6)
			var st_txt := "%d%%" % int(round(g_avg))
			var st_w := font.get_string_size(st_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
			draw_rect(Rect2(Vector2(pos.x - st_w * 0.5 - 4.0, pos.y - r - 19.0), Vector2(st_w + 8.0, 13.0)), st_col, true)
			draw_string(font, Vector2(pos.x - st_w * 0.5, pos.y - r - 9.0), st_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
		else:
			var prog := sim.journal_progress(gid)
			var tot := maxf(1.0, float(prog.get("total", 1)))
			var frac := clampf(float(prog.get("discovered", 0)) / tot, 0.0, 1.0)
			if frac > 0.0:
				draw_arc(pos, r + 4.0, -PI * 0.5, -PI * 0.5 + TAU * frac, 24, HarborHUD.GOOD_GREEN, 3.0)

		# Depth band dots inside medallion
		var bands: Array = g.get("bands", ["shallow"])
		for i in range(bands.size()):
			var bx := pos.x + (float(i) - float(bands.size() - 1) * 0.5) * 8.0
			var bc: Color = SeaChartPanel.BAND_COLORS.get(str(bands[i]), HudIcons.TEAL)
			draw_circle(Vector2(bx, pos.y), 3.6, bc)
		_draw_pot_buoys(gid, pos, r)

		# Crisp outlined ground name & travel days pill underneath
		var gname := Loc.t(str(g.get("name", gid)))
		var tw := font.get_string_size(gname, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var label_pos := Vector2(pos.x - tw * 0.5, pos.y + r + 17.0)
		draw_rect(Rect2(label_pos + Vector2(-5, -12), Vector2(tw + 10, 16)), Color(0.08, 0.14, 0.18, 0.78), true)
		draw_string(font, label_pos, gname, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.99, 0.96, 0.90) if avail else Color(0.80, 0.84, 0.84))

	## A buoy beside the ground for every string of pots, gold when ready.
	func _draw_pot_buoys(gid: String, pos: Vector2, r: float) -> void:
		var strings := sim.pots.strings_at(gid)
		for i in strings.size():
			var at := pos + Vector2(r + 13.0, -8.0 + float(i) * 15.0) + Vector2(0, sin(anim_time * 2.0 + float(i)) * 1.5)
			var ready := sim.pots.is_ready(strings[i])
			draw_circle(at, 9.0, HudIcons.GOLD if ready else SeaChartPanel.CHART_PAPER)
			draw_arc(at, 9.0, 0.0, TAU, 20, SeaChartPanel.INK_DARK, 1.4)
			draw_texture_rect(HudIcons.get_icon("pot"), Rect2(at - Vector2(6, 6), Vector2(12, 12)), false)

	func _draw_boat_chip(trip: Dictionary) -> void:
		var pos := _boat_pos(trip)
		var bid := str(trip.get("boat_id", ""))
		var is_sel := bid == selected_boat or bid == hovered_boat
		# Gentle wake rings behind the chip
		var wake_r := 14.0 + fmod(anim_time * 14.0, 10.0)
		draw_arc(pos, wake_r, 0.0, TAU, 16, Color(0.95, 0.98, 1.0, 0.25 * (1.0 - (wake_r - 14.0) / 10.0)), 1.5)
		draw_circle(pos, 15.0 if is_sel else 13.0, HarborHUD.ACCENT_ORANGE if is_sel else Color(0.98, 0.95, 0.88))
		draw_arc(pos, 15.0 if is_sel else 13.0, 0.0, TAU, 20, SeaChartPanel.INK_DARK, 2.0)
		# Mini boat silhouette
		var hull_pts := PackedVector2Array([
			pos + Vector2(-8, 1), pos + Vector2(8, 1), pos + Vector2(5, 6), pos + Vector2(-5, 6)
		])
		var hc := Color.WHITE if is_sel else SeaChartPanel.INK_DARK
		draw_colored_polygon(hull_pts, hc)
		draw_rect(Rect2(pos + Vector2(-3, -4), Vector2(6, 5)), hc)
		# Name tag pill above chip
		var bname := str(trip.get("boat_name", bid))
		var font := SeaChartPanel.HEADING_FONT
		var tw := font.get_string_size(bname, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		draw_rect(Rect2(pos + Vector2(-tw * 0.5 - 4, -29), Vector2(tw + 8, 14)), Color(0.95, 0.40, 0.17, 0.94))
		draw_string(font, pos + Vector2(-tw * 0.5, -18), bname, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)

	func _draw_scale_bar(origin: Vector2) -> void:
		draw_line(origin, origin + Vector2(96, 0), Color(0.96, 0.92, 0.82, 0.68), 2.0)
		draw_line(origin + Vector2(0, -4), origin + Vector2(0, 4), Color(0.96, 0.92, 0.82, 0.68), 2.0)
		draw_line(origin + Vector2(48, -3), origin + Vector2(48, 3), Color(0.96, 0.92, 0.82, 0.68), 1.5)
		draw_line(origin + Vector2(96, -4), origin + Vector2(96, 4), Color(0.96, 0.92, 0.82, 0.68), 2.0)
		draw_string(SeaChartPanel.HEADING_FONT, origin + Vector2(20, 14), "10 nm", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.96, 0.92, 0.82, 0.72))

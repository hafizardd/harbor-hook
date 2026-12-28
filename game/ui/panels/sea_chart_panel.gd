class_name SeaChartPanel
extends Control
## The Sea Chart (key M, #276): a paper chart on a wooden table. Every ground shows its
## days, cost and storm risk, or what still keeps it closed. The slip on the right tells
## more about the chosen ground, boat or harbor and holds the one main action. The tray
## below has a place for every berth. The drawing is in SeaChartArt.

signal closed

## Middle of each mark on the chart, 0..1.
const GROUND_UV := {
	"harbor_shallows": Vector2(316, 198) / SeaChartArt.CHART,
	"outer_shelf": Vector2(566, 196) / SeaChartArt.CHART,
	"kelp_trench": Vector2(414, 286) / SeaChartArt.CHART,
	"seal_rocks": Vector2(640, 318) / SeaChartArt.CHART,
	"northern_banks": Vector2(536, 392) / SeaChartArt.CHART,
	"the_deep": Vector2(284, 386) / SeaChartArt.CHART,
	"saltbridge_waters": Vector2(144, 286) / SeaChartArt.CHART,
	"cannery_deeps": Vector2(214, 130) / SeaChartArt.CHART,
	"kestrel_rock_waters": Vector2(798, 220) / SeaChartArt.CHART,
	"widows_drop": Vector2(680, 117) / SeaChartArt.CHART,
}
const HARBORS: Array[String] = ["skarra", "saltbridge", "kestrel_rock"]
const WATER := {
	"shallow": "Shallow water", "mid": "Mid water", "deep": "Deep water",
	"shallow_mid": "Shallow and mid water", "mid_deep": "Mid and deep water",
}
const BERTH_LOCKED: Array[String] = ["", "Second berth opens\nat %s tier", "Third berth opens\nat %s tier", "Fourth berth opens\nat %s tier"]
const SLIP_WIDTH := 242.0

var sim: HarborSim
var hud: HarborHUD

var _canvas: Control
var _lanes: SeaChartArt.Lanes
var _ground_ink: SeaChartArt.GroundInk
var _marks: Dictionary = {} # ground id -> GroundMark
var _ports: Dictionary = {} # harbor id -> PortTag
var _afloat: Control # everything that bobs
var _title_box: PanelContainer
var _forecast_row: HBoxContainer
var _trips_btn: Button
var _stock_btn: Button
var _slip: VBoxContainer
var _slip_foot: VBoxContainer
var _tray: HBoxContainer
var _selected_ground: String = "harbor_shallows"
var _selected_boat: String = ""
var _selected_port: String = SimHarbor.HOME
var _inspector_mode: String = "ground" # "ground" | "trip" | "port"
var _show_stock_overlay: bool = false
var _time: float = 0.0
var _built_sig: String = ""


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	hud = p_hud
	sim = p_sim
	name = "SeaChartOverlay"
	visible = false
	mouse_force_pass_scroll_events = false # the wheel stays off the harbor camera
	custom_minimum_size = SeaChartArt.TABLE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_build_table()


func _state_signature() -> String:
	if sim == null:
		return ""
	var parts := PackedStringArray([
		sim.view_harbor().id, _selected_ground, _selected_boat, _selected_port, _inspector_mode,
		str(_is_stock_overlay_active()), "%.2f %.2f %d" % [sim.money, sim.reputation, sim.know_how],
		str(sim.calendar.total_days), sim.weather.current_state, str(sim.weather.get_forecast_days()),
		str(sim.pots.to_dict()), str(sim.tackle.bait_total()), str(sim.inventory.journal.size()),
		str(sim.freight.shipments.size()), str(_colorblind()), TranslationServer.get_locale(),
	])
	for g in sim.fleet.grounds:
		var gid := str(g["id"])
		parts.append("%s%.2f" % [_is_open(g), sim.unlocks.progress("ground:" + gid)])
	for h in sim.get_harbors():
		for b: Dictionary in h.fleet.boats:
			var t := h.fleet.get_trip_for_boat(str(b["id"]))
			parts.append("%s %s %.0f %s %s %s" % [b["id"], b["name"], float(b.get("condition", 100.0)), t.get("ground_id", ""), t.get("phase", ""), t.get("days_remaining", -1)])
			parts.append(str(b.get("standing_order", {})))
	return "|".join(parts)


func invalidate_cache() -> void:
	_built_sig = ""


func prewarm() -> void:
	if sim != null and not visible:
		_rebuild_if_dirty()


func refresh_if_dirty() -> void:
	if sim != null and visible:
		_rebuild_if_dirty()


func _rebuild_if_dirty() -> void:
	if _built_sig == "" or _state_signature() != _built_sig:
		_rebuild()


func refresh() -> void:
	if sim != null and visible:
		_rebuild()


func open() -> void:
	visible = true
	var here := sim.view_harbor()
	if here.id != _selected_port:
		# Arrive at the chart looking at the harbor on screen.
		_selected_port = here.id
		_selected_boat = ""
		_inspector_mode = "ground"
		_selected_ground = str(sim.fleet.available_grounds()[0]["id"])
	refresh_if_dirty()
	modulate.a = 1.0
	if not HudMotion.is_reduced(self):
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.18).set_ease(Tween.EASE_OUT)


func close() -> void:
	visible = false
	closed.emit()


func _process(delta: float) -> void:
	if not visible or HudMotion.is_reduced(self):
		return
	_time += delta
	for node: Node in _afloat.get_children():
		var base: Vector2 = node.get("base")
		(node as Control).position.y = base.y + sin(_time * 2.2 + base.x) * 2.0


func _is_stock_overlay_active() -> bool:
	return _show_stock_overlay and sim != null and sim.town != null and sim.town.is_stock_info_unlocked()


func is_stock_overlay_visible() -> bool:
	return _is_stock_overlay_active()


## Shows the fish stock of every ground instead of days, cost and storm risk.
func set_stock_overlay(enabled: bool) -> void:
	_show_stock_overlay = enabled and sim.town.is_stock_info_unlocked()
	refresh()


func select_ground(ground_id: String) -> void:
	_on_ground_clicked(ground_id)


func _on_ground_clicked(ground_id: String) -> void:
	_selected_ground = ground_id
	_inspector_mode = "ground"
	refresh()


func _on_boat_clicked(boat_id: String) -> void:
	_selected_boat = boat_id
	_inspector_mode = "trip"
	refresh()


## Shows a harbor: who runs it, how it does, and Sail or Charter.
func select_port(harbor_id: String) -> void:
	_selected_port = harbor_id
	_inspector_mode = "port"
	refresh()


# --- The table, built once ---

func _build_table() -> void:
	var table := Panel.new()
	table.name = "ChartTable"
	table.add_theme_stylebox_override("panel", HarborKit.surface_style("chart_table"))
	table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(table)

	_canvas = Control.new()
	_canvas.name = "SeaChartCanvas"
	_canvas.position = SeaChartArt.CHART_AT
	_canvas.size = SeaChartArt.CHART
	add_child(_canvas)
	var sheet := SeaChartArt.Sheet.new()
	sheet.size = SeaChartArt.CHART
	_canvas.add_child(sheet)
	_lanes = SeaChartArt.Lanes.new()
	_canvas.add_child(_lanes)
	_build_title_box()
	for hid in HARBORS:
		var tag := SeaChartArt.PortTag.new()
		tag.name = "PortTag_%s" % hid
		tag.middle = SeaChartArt.PORT_TAG[hid]
		tag.hit.name = "ChartPort_%s" % hid
		tag.hit.pressed.connect(select_port.bind(hid))
		_ports[hid] = tag
		_canvas.add_child(tag)
	_ground_ink = SeaChartArt.GroundInk.new()
	_canvas.add_child(_ground_ink)
	for g in sim.fleet.grounds:
		var gid := str(g["id"])
		if not GROUND_UV.has(gid):
			continue
		var mark := SeaChartArt.GroundMark.new()
		mark.name = "GroundMark_%s" % gid
		mark.spot = (GROUND_UV[gid] as Vector2) * SeaChartArt.CHART
		mark.title = str(g["name"])
		mark.number = _marks.size() + 1
		mark.hit.name = "ChartGround_%s" % gid
		mark.hit.pressed.connect(_on_ground_clicked.bind(gid))
		_marks[gid] = mark
		_canvas.add_child(mark)
	_afloat = Control.new()
	_afloat.name = "Afloat"
	_afloat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_afloat)
	_build_switch()
	for corner: Vector2 in [SeaChartArt.CHART_AT, SeaChartArt.CHART_AT + SeaChartArt.CHART]:
		add_child(SeaChartArt.Weight.new(corner))

	_tray = HBoxContainer.new()
	_tray.name = "ChartFleetRibbon"
	_tray.position = SeaChartArt.TRAY.position
	_tray.size = SeaChartArt.TRAY.size
	_tray.add_theme_constant_override("separation", 9)
	add_child(_tray)
	_build_slip()

	var close_btn := Button.new()
	close_btn.name = "CloseChartButton"
	close_btn.theme_type_variation = &"HarborCloseButton"
	close_btn.icon = HudIcons.get_icon("close", HarborKit.INK_DARK)
	close_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_btn.tooltip_text = "Close chart (M or Esc)"
	close_btn.position = Vector2(SeaChartArt.TABLE.x - 34.0, -8.0)
	close_btn.size = Vector2(38, 38)
	close_btn.pressed.connect(close)
	add_child(close_btn)


func _build_title_box() -> void:
	_title_box = PanelContainer.new()
	_title_box.name = "ChartTitleBox"
	_title_box.position = Vector2(18, 17)
	var outer := SeaChartArt.box_style(Color("#F7EBCB"), HarborKit.INK_DARK, 2, 0)
	outer.set_content_margin_all(4.0)
	_title_box.add_theme_stylebox_override("panel", outer)
	_canvas.add_child(_title_box)
	var frame := PanelContainer.new()
	var inner := SeaChartArt.box_style(Color("#F7EBCB"), Color("#6A7372"), 1, 0)
	inner.content_margin_left = 9.0
	inner.content_margin_right = 9.0
	inner.content_margin_top = 0.0
	inner.content_margin_bottom = 6.0
	frame.add_theme_stylebox_override("panel", inner)
	_title_box.add_child(frame)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	frame.add_child(col)
	col.add_child(PaperKit.title("Sea Chart", 28))
	col.add_child(PaperKit.rule(Color("#6A7372"), 1.5))
	_forecast_row = HBoxContainer.new()
	_forecast_row.add_theme_constant_override("separation", 11)
	col.add_child(_forecast_row)


func _build_switch() -> void:
	var row := HBoxContainer.new()
	row.name = "ChartSwitch"
	row.add_theme_constant_override("separation", -2)
	_canvas.add_child(row)
	_trips_btn = _switch_button("ChartTripsButton", "Trips", true)
	_trips_btn.tooltip_text = "Days, cost and storm risk of every ground"
	_trips_btn.pressed.connect(set_stock_overlay.bind(false))
	row.add_child(_trips_btn)
	_stock_btn = _switch_button("StockOverlayToggle", "Fish stock", false)
	_stock_btn.pressed.connect(set_stock_overlay.bind(true))
	row.add_child(_stock_btn)
	row.position = Vector2(20, SeaChartArt.INNER.end.y - 36.0)


func _switch_button(node_name: String, text: String, left: bool) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.text = text
	btn.toggle_mode = true
	btn.custom_minimum_size.y = 30.0
	btn.add_theme_font_override("font", HarborKit.font_heading())
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_constant_override("icon_max_width", 14)
	btn.add_theme_constant_override("h_separation", 6)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var on := state.contains("pressed")
		var sb := SeaChartArt.box_style(HarborKit.SELECT_YELLOW if on else (Color("#FFFFFF") if state == "hover" else Color("#FBF3E0")), HarborKit.INK_DARK, 2, 0)
		sb.content_margin_left = 13.0
		sb.content_margin_right = 13.0
		for corner: String in (["top_left", "bottom_left"] if left else ["top_right", "bottom_right"]):
			sb.set("corner_radius_" + corner, 5)
		btn.add_theme_stylebox_override(state, sb)
	btn.add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))
	btn.add_theme_color_override("icon_disabled_color", Color.WHITE)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		btn.add_theme_color_override(state, HarborKit.INK_DARK)
	return btn


func _build_slip() -> void:
	var slip := SeaChartArt.SlipPaper.new()
	slip.name = "ChartInspector"
	slip.position = SeaChartArt.SLIP.position
	slip.size = SeaChartArt.SLIP.size
	slip.add_theme_constant_override("margin_left", 16)
	slip.add_theme_constant_override("margin_right", 10)
	slip.add_theme_constant_override("margin_top", 20)
	slip.add_theme_constant_override("margin_bottom", 20)
	add_child(slip)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	slip.add_child(col)
	var scroll := ScrollContainer.new()
	scroll.name = "ChartInspectorScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	col.add_child(scroll)
	_slip = VBoxContainer.new()
	_slip.name = "ChartSlip"
	_slip.custom_minimum_size.x = SLIP_WIDTH - 6.0
	_slip.add_theme_constant_override("separation", 0)
	scroll.add_child(_slip)
	var foot_pad := MarginContainer.new()
	foot_pad.add_theme_constant_override("margin_right", 6)
	col.add_child(foot_pad)
	_slip_foot = VBoxContainer.new()
	_slip_foot.name = "ChartInspectorFoot"
	_slip_foot.add_theme_constant_override("separation", 9)
	foot_pad.add_child(_slip_foot)


# --- Filling it in ---

func _rebuild() -> void:
	if _inspector_mode == "trip" and sim.fleet.get_boat(_selected_boat).is_empty():
		_inspector_mode = "ground"
	var held := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var held_name := str(held.name) if held != null and is_ancestor_of(held) else ""
	_fill_title_box()
	_fill_switch()
	_fill_grounds()
	_fill_ports()
	_fill_lanes()
	_fill_afloat()
	_fill_slip()
	_fill_tray()
	_built_sig = _state_signature()
	if held_name != "":
		var again := find_child(held_name, true, false) as Control
		if again != null and again.focus_mode != Control.FOCUS_NONE and not (again is BaseButton and (again as BaseButton).disabled):
			again.grab_focus()
		elif not is_instance_valid(held) or held.is_queued_for_deletion() or not held.is_inside_tree():
			var stops := HudPanel.focus_stops(_slip_foot)
			if not stops.is_empty():
				stops[-1].grab_focus()


func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _fill_title_box() -> void:
	_clear(_forecast_row)
	var today := sim.weather.get_state_info()
	_forecast_row.add_child(_weather_day("ForecastToday", "Today", today, sim.weather.summary_line()))
	for f in sim.weather.get_forecast():
		var ahead := int(f["day_offset"])
		_forecast_row.add_child(_weather_day("ForecastPill_%d" % ahead, "1 day" if ahead == 1 else Loc.f("%d days", ahead), f, str(f["description"])))
	_title_box.reset_size()


func _weather_day(node_name: String, when: String, state: Dictionary, tip: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = node_name
	row.tooltip_text = tip
	row.add_theme_constant_override("separation", 5)
	row.add_child(HarborKit.make_picture(HudIcons.get_icon(str(state.get("icon", "weather_clear"))), Vector2(25, 25)))
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", -4)
	col.add_child(PaperKit.body(when, 13))
	col.add_child(PaperKit.bold(str(state["name"]), 13))
	row.add_child(col)
	return row


func _fill_switch() -> void:
	var unlocked := sim.town.is_stock_info_unlocked()
	var on := _is_stock_overlay_active()
	_trips_btn.set_pressed_no_signal(not on)
	_stock_btn.set_pressed_no_signal(on)
	_stock_btn.disabled = not unlocked
	_stock_btn.icon = null if unlocked else HudIcons.get_icon("lock", HarborKit.INK_DARK)
	_stock_btn.tooltip_text = "How much fish is left on every ground" if unlocked else "Reach 2 hearts with Dr. Noor Haddad or finish Chapter 2 to see the fish stock."


func _fill_grounds() -> void:
	var stock_view := _is_stock_overlay_active()
	for g in sim.fleet.grounds:
		var gid := str(g["id"])
		if not _marks.has(gid):
			continue
		var mark := _marks[gid] as SeaChartArt.GroundMark
		mark.open = _is_open(g)
		mark.chosen = _inspector_mode == "ground" and gid == _selected_ground
		mark.facts = []
		mark.lines = []
		mark.stock = -1.0
		mark.buoys = mini(sim.pots.strings_at(gid).size(), 4)
		if not mark.open:
			mark.lines = _lock_lines(g)
		elif stock_view:
			var avg := sim.ecology.get_ground_stock_avg(gid)
			mark.stock = avg / 100.0
			mark.stock_color = _stock_color(avg)
			mark.stock_text = "%d%% %s" % [roundi(avg), Loc.t(_stock_word(avg))]
		else:
			var fc := _forecast(g)
			mark.facts = [["clock", _days(int(fc["days"]))], ["coin", Money.text(float(fc["total_cost"]))], ["weather_storm", "%d%%" % roundi(float(fc["storm_odds"]) * 100.0)]]
		mark.hit.tooltip_text = str(g["name"])
		mark.arrange()
	_ground_ink.marks = _marks.values()
	_ground_ink.queue_redraw()


func _fill_ports() -> void:
	for hid in HARBORS:
		var tag := _ports[hid] as SeaChartArt.PortTag
		tag.title = _port_name(hid)
		tag.open = sim.get_harbor(hid) != null
		tag.here = tag.open and sim.view_harbor().id == hid
		tag.chosen = _inspector_mode == "port" and hid == _selected_port
		tag.note = ""
		if not tag.open and not (sim.branches.get_def(hid).get("charter", {}) as Dictionary).get("story", false) and _charter_in_reach(hid):
			tag.note = Loc.f("Charter for %s", Money.text(float(sim.branches.charter_info(hid)["cost"])))
		tag.hit.tooltip_text = tag.title
		tag.arrange()


func _fill_lanes() -> void:
	_lanes.quiet = []
	_lanes.ferries = []
	_lanes.chosen = PackedVector2Array()
	var chosen_ground := _selected_ground if _inspector_mode == "ground" else ""
	if _inspector_mode == "trip":
		chosen_ground = str(sim.fleet.get_trip_for_boat(_selected_boat).get("ground_id", ""))
	for g in sim.fleet.grounds:
		var gid := str(g["id"])
		if not _marks.has(gid):
			continue
		var route := _route(gid)
		if gid == chosen_ground:
			_lanes.chosen = SeaChartArt.dashes(route[0], route[1], route[2], 9.0, 5.0)
		else:
			_lanes.quiet.append(SeaChartArt.dashes(route[0], route[1], route[2], 7.0, 6.0))
	for r in sim.freight.routes:
		var a := str(r["a"])
		var b := str(r["b"])
		if sim.get_harbor(a) != null and sim.get_harbor(b) != null:
			var lane := _ferry_lane(a, b)
			_lanes.ferries.append(SeaChartArt.dashes(lane[0], lane[1], lane[2], 2.6, 5.0))
	_lanes.queue_redraw()


## Boats, ferry loads and buoys, each on a free place near where it belongs.
func _fill_afloat() -> void:
	_clear(_afloat)
	var taken: Array[Rect2] = [
		Rect2(_title_box.position, _title_box.get_combined_minimum_size()), Rect2(16, SeaChartArt.INNER.end.y - 40.0, 215, 40),
		Rect2(786, 335, 92, 112), Rect2(700, 428, 110, 28),
	]
	taken.append_array(SeaChartArt.LANDS)
	for tag: SeaChartArt.PortTag in _ports.values():
		taken.append(Rect2(tag.position, tag.size))
	for gid: String in _marks:
		var mark := _marks[gid] as SeaChartArt.GroundMark
		taken.append_array(mark.areas())
		var strings := sim.pots.strings_at(gid)
		for i in mark.buoys:
			var kind := SeaChartArt.Floating.Kind.BUOY_READY if sim.pots.is_ready(strings[i]) else SeaChartArt.Floating.Kind.BUOY
			_float(SeaChartArt.Floating.new(kind), mark.spot + Vector2(20.0 + i * 16.0, -14.0))
	var here := sim.view_harbor()
	for trip in here.fleet.trips:
		var boat := here.fleet.get_boat(str(trip["boat_id"]))
		var bid := str(boat["id"])
		var mark := SeaChartArt.BoatMark.new(_hull_picture(boat), str(boat["name"]), _inspector_mode == "trip" and bid == _selected_boat)
		mark.name = "BoatMark_%s" % bid
		mark.hit.name = "ChartBoat_%s" % bid
		mark.hit.tooltip_text = str(boat["name"])
		mark.hit.pressed.connect(_on_boat_clicked.bind(bid))
		_place_on_route(mark, trip, taken)
	for sh in sim.freight.shipments:
		var lane := _ferry_lane(str(sh["from"]), str(sh["to"]))
		var total := maxf(1.0, float(sh["days_total"]))
		var load_mark := SeaChartArt.Floating.new(SeaChartArt.Floating.Kind.FERRY)
		load_mark.name = "FerryMark_%d" % int(sh["id"])
		var at := SeaChartArt.free_place(lane[0], lane[1], lane[2], clampf((total - float(sh["days_left"]) + 0.5) / total, 0.15, 0.85), load_mark.size, taken)
		taken.append(Rect2(at - load_mark.size * 0.5, load_mark.size))
		_float(load_mark, at - load_mark.size * 0.5)
	for h in sim.get_harbors():
		if h == here:
			continue
		for trip in h.fleet.trips:
			var other := SeaChartArt.Floating.new(SeaChartArt.Floating.Kind.BOAT, _hull_picture(h.fleet.get_boat(str(trip["boat_id"]))))
			other.name = "OtherBoat_%s_%s" % [h.id, trip["boat_id"]]
			_place_on_route(other, trip, taken)


func _place_on_route(mark: Control, trip: Dictionary, taken: Array[Rect2]) -> void:
	var gid := str(trip["ground_id"])
	if not _marks.has(gid):
		mark.free()
		return
	var route := _route(gid)
	var total := maxf(1.0, float(_trip_days(trip)))
	var way := 1.0 - _days_left(trip) / total
	var at := SeaChartArt.free_place(route[0], route[1], route[2], lerpf(0.35, 0.85, way), mark.size, taken)
	taken.append(Rect2(at - mark.size * 0.5, mark.size))
	_float(mark, at - mark.size * 0.5)


func _float(mark: Control, at: Vector2) -> void:
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.position = at.round()
	mark.set("base", mark.position)
	_afloat.add_child(mark)


# --- The slip ---

func _fill_slip() -> void:
	_clear(_slip)
	_clear(_slip_foot)
	match _inspector_mode:
		"port":
			_harbor_slip(_selected_port)
		"trip":
			_boat_slip(sim.fleet.get_boat(_selected_boat))
		_:
			var g: Dictionary = sim.fleet.grounds_by_id.get(_selected_ground, {})
			if _is_open(g) and _is_stock_overlay_active():
				_stock_slip(g)
			else:
				_ground_slip(g)
			_ground_foot(g)


func _ground_slip(g: Dictionary) -> void:
	var gid := str(g["id"])
	var open := _is_open(g)
	_head(str(g["name"]), _water(g))
	if not open:
		var box := _box("Not open yet", "lock")
		var port := _ground_harbor(g)
		if sim.get_harbor(port) == null:
			box.add_child(PaperKit.body(Loc.f("Boats from %s fish here. Open that harbor first.", _port_name(port)), 13, HarborKit.INK_DARK, true))
		else:
			_task_rows(box, _lock_tasks(g))
			if not bool(g.get("available", true)):
				box.add_child(PaperKit.body("Not charted yet. The story takes you here.", 13, HarborKit.INK_DARK, true))
		_gap(6)
	elif _ground_harbor(g) != sim.view_harbor().id:
		_slip.add_child(PaperKit.body(Loc.f("Boats from %s fish here.", _port_name(_ground_harbor(g))), 13, HarborKit.INK_DARK, true))
		_gap(4)
	var fc := _forecast(g)
	_fact("Time at sea", _days(int(fc["days"])), "clock")
	_fact("Fuel and prep", Money.text(float(fc["total_cost"])), "coin")
	var low := int(fc["expected_yield_min"])
	var high := int(fc["expected_yield_max"])
	_fact("Expected catch", Loc.f("%d to %d fish", [low, high]) if high > low else Loc.f("%d fish", high))
	_fact("Storm risk", "%d%%" % roundi(float(fc["storm_odds"]) * 100.0), "weather_storm")
	if open:
		var there := sim.weather.get_ground_weather(gid, 0)
		_fact("Weather there today", str(there["name"]), "", _bad() if bool(there["is_storm"]) else HarborKit.INK_DARK)
	_fish_found(gid)
	_pots(gid)


func _fish_found(gid: String) -> void:
	var prog := sim.journal_progress(gid)
	_gap(8)
	_slip.add_child(_line("Fish found", Loc.f("%d of %d", [int(prog.get("discovered", 0)), int(prog.get("total", 0))]), true))
	var grid := GridContainer.new()
	grid.name = "FishFound"
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 0)
	grid.add_theme_constant_override("v_separation", 0)
	_slip.add_child(grid)
	for sp in sim.species_db.catchable_species(gid):
		var seen := int(sim.journal_entry(str(sp["id"])).get("caught", 0)) > 0
		var fish := LogbookArt.FishDrawing.new(load("res://assets/fish/%s.png" % sp["id"]) as Texture2D, 58.0, 32.0, not seen)
		fish.custom_minimum_size.x = (SLIP_WIDTH - 6.0) / 5.0
		fish.mouse_filter = Control.MOUSE_FILTER_PASS
		fish.tooltip_text = str(sp["name"]) if seen else "Not caught yet"
		grid.add_child(fish)


func _ground_foot(g: Dictionary) -> void:
	var gid := str(g["id"])
	_quiet_button("ChartLogbookButton", "Open in Logbook (J)", func() -> void:
		close()
		hud.show_journal()
		(hud.get_panel("journal") as FishJournalPanel).show_ground(gid))
	var port := _ground_harbor(g)
	var away := _is_open(g) and port != sim.view_harbor().id
	var plan := _main_button("ChartPlanTripButton", Loc.f("Sail to %s", _port_name(port)) if away else "Plan trip here")
	if not _is_open(g):
		plan.disabled = true
		plan.tooltip_text = _lock_reason(g)
	elif away:
		plan.tooltip_text = Loc.f("Boats reach this ground from %s", _port_name(port))
		plan.pressed.connect(func() -> void: hud.sail_requested.emit(port))
	else:
		plan.tooltip_text = "Choose a boat and crew"
		plan.pressed.connect(_plan_trip.bind(gid))


func _plan_trip(gid: String) -> void:
	close()
	hud.open_panel("trip")
	(hud.get_panel("trip") as PlanTripPanel).select_ground(gid)


## Pots at this ground: the strings in the water, and one row to set more.
func _pots(gid: String) -> void:
	var species := sim.species_db.pot_species(gid)
	if species.is_empty() or _ground_harbor(sim.fleet.grounds_by_id[gid]) != sim.view_harbor().id or not sim.is_ground_unlocked(gid):
		return
	var pots := sim.pots
	_gap(8)
	var section := VBoxContainer.new()
	section.name = "PotsSection"
	section.add_theme_constant_override("separation", 5)
	_slip.add_child(section)
	section.add_child(_line(Loc.f("%s pots", str(species[0]["name"])), Loc.f("%d of %d free", [pots.pots_free(), pots.owned]), true))
	if not sim.unlocks.is_open(SimPots.UNLOCK):
		_task_rows(section, sim.unlocks.tasks_for(SimPots.UNLOCK))
		return
	for string in pots.strings_at(gid):
		_pot_string(section, string)
	var storm := pots.storm_in(gid)
	if storm > 0 and (not pots.strings_at(gid).is_empty() or pots.pots_free() > 0):
		section.add_child(PaperKit.bold("Storm tomorrow. It can wreck pots." if storm == 1 else Loc.f("Storm in %d days. It can wreck pots.", storm), 13, _bad(), true))
	if pots.pots_free() == 0 and pots.owned > 0:
		return
	var why_one := pots.set_reason(gid, 1)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	section.add_child(row)
	var lead := PaperKit.body("Set pots, 1 bait each", 13, HarborKit.INK_DARK, true)
	lead.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lead.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lead)
	for n in range(1, SimPots.number("max_string") + 1):
		var why := pots.set_reason(gid, n)
		var btn := _small_button("SetPots%d" % n, str(n))
		btn.disabled = why != ""
		btn.tooltip_text = why if why != "" else Loc.f("Set %d pot%s for %d bait. Ready in %d days.", [n, "" if n == 1 else "s", n, SimPots.number("ready_day")])
		btn.pressed.connect(func() -> void:
			var res := pots.set_pots(gid, n)
			hud.show_toast(Loc.f("%d pot%s set. Ready in %d days.", [n, "" if n == 1 else "s", SimPots.number("ready_day")]) if bool(res["ok"]) else str(res["reason"]))
			refresh())
		row.add_child(btn)
	if why_one != "":
		section.add_child(PaperKit.body(why_one, 13, HarborKit.INK_MUTED_DARK, true))


func _pot_string(section: VBoxContainer, string: Dictionary) -> void:
	var pots := sim.pots
	var id := int(string["id"])
	var state := pots.state(string)
	var count := int(string["count"])
	var s := "" if count == 1 else "s"
	var left := SimPots.number("ready_day") - pots.days_out(string)
	var text := ""
	match state:
		"soaking":
			text = Loc.f("%d pot%s, ready tomorrow", [count, s]) if left == 1 else Loc.f("%d pot%s, ready in %d days", [count, s, left])
		"best":
			text = Loc.f("%d pot%s, ready to haul", [count, s])
		"fading":
			text = Loc.f("%d pot%s, bait running out", [count, s])
		_:
			text = Loc.f("%d pot%s, bait gone", [count, s])
	var row := HBoxContainer.new()
	row.name = "PotString_%d" % id
	row.add_theme_constant_override("separation", 6)
	section.add_child(row)
	var lead := PaperKit.body(text, 13, HarborKit.INK_DARK if state in ["soaking", "best"] else _bad(), true)
	lead.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lead.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lead)
	var btn := _small_button("HaulPots_%d" % id, "Haul in" if state != "soaking" else "Take in")
	btn.tooltip_text = "Bring the catch to the Cold Store" if state != "soaking" else "Nothing in them yet, and the bait is lost"
	btn.pressed.connect(func() -> void:
		if state == "soaking" and not btn.has_meta("sure"): # the bait goes with it, so ask once
			btn.set_meta("sure", true)
			btn.text = "Lose the bait?"
			return
		var res := pots.haul(id)
		hud.show_toast(str(res.get("text", res["reason"])) if state != "soaking" else "Pots back on the quay.")
		refresh())
	row.add_child(btn)


func _stock_slip(g: Dictionary) -> void:
	var gid := str(g["id"])
	var avg := sim.ecology.get_ground_stock_avg(gid)
	_head(str(g["name"]), _water(g))
	var box := _box(_stock_word(avg), "", "%d%%" % roundi(avg))
	box.name = "StockSurveySection"
	box.add_child(SeaChartArt.Bar.new(avg / 100.0, _stock_color(avg), 10.0))
	var advice := "There is plenty of fish here."
	if sim.ecology.is_resting(gid):
		advice = "Resting. The fish grow back twice as fast."
	elif avg < 40.0:
		advice = "Leave it alone for 30 days and it grows back twice as fast."
	elif avg < 70.0:
		advice = "Boats bring home less until it grows back."
	box.add_child(PaperKit.body(advice, 13, HarborKit.INK_DARK, true))
	_gap(4)
	for st in sim.ecology.get_ground_stocks(gid):
		var sp_id := str(st["species_id"])
		var pct := float(st["stock"])
		var row := HBoxContainer.new()
		row.name = "StockBar_%s_%s" % [gid, sp_id]
		row.add_theme_constant_override("separation", 8)
		_slip.add_child(row)
		var fish := LogbookArt.FishDrawing.new(load("res://assets/fish/%s.png" % sp_id) as Texture2D, 58.0, 40.0, false)
		fish.custom_minimum_size.x = 46.0
		row.add_child(fish)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		col.add_theme_constant_override("separation", 2)
		row.add_child(col)
		var words := _line(str(st["species_name"]), _stock_word(pct), false)
		(words.get_child(0) as Label).add_theme_font_override("font", HarborKit.font_heading())
		(words.get_child(1) as Label).add_theme_font_override("font", HarborKit.font_body())
		col.add_child(words)
		col.add_child(SeaChartArt.Bar.new(pct / 100.0, _stock_color(pct), 8.0))
		_slip.add_child(PaperKit.rule(SeaChartArt.RULE))
	_gap(6)
	var sea := _line("Whole sea", "%d%%" % roundi(sim.ecology.get_sea_health()), false)
	sea.name = "ChartSeaHealthLabel"
	_slip.add_child(sea)


func _boat_slip(boat: Dictionary) -> void:
	var bid := str(boat["id"])
	var trip := sim.fleet.get_trip_for_boat(bid)
	var hull := sim.fleet.get_hull_info(str(boat.get("hull", "skiff")))
	var cond := float(boat.get("condition", 100.0))
	_head(str(boat["name"]), Loc.f("%s, holds %d crates", [str(hull["name"]), int(hull["hold_size"])]))
	_slip.add_child(HarborKit.make_picture(_hull_picture(boat), Vector2(0, 100)))
	_gap(6)
	if trip.is_empty():
		_slip.add_child(PaperKit.bold(Loc.f("Moored at berth %d", int(boat.get("berth_index", 0)) + 1), 14))
	else:
		var total := _trip_days(trip)
		var left := _days_left(trip)
		var day := clampi(total - left + 1, 1, total)
		_slip.add_child(PaperKit.bold(Loc.f("Sailing to %s" if str(trip["phase"]) == "provision" else "Fishing at %s", str(trip["ground_name"])), 14, HarborKit.INK_DARK, true))
		_gap(3)
		_slip.add_child(SeaChartArt.Bar.new(float(day) / total, HarborKit.INK_DARK, 13.0, total))
		_gap(2)
		_slip.add_child(_line(Loc.f("Day %d of %d", [day, total]), Loc.f("Home on %s", _date_in(left)), false, 13))
	_gap(6)
	if not trip.is_empty():
		_fact("Storm risk", "%d%%" % roundi(float(trip.get("storm_odds", 0.0)) * 100.0), "weather_storm")
	_fact("Hull", "%d%%" % roundi(cond), "", HarborKit.INK_DARK if cond >= 35.0 else _bad())
	var order := sim.fleet.get_standing_order(bid)
	if bool(order.get("enabled", false)):
		_fact("Repeats this trip", Loc.f("%d done", int(order.get("trips_completed", 0))))
		if trip.is_empty():
			_slip.add_child(PaperKit.body(str(sim.fleet.grounds_by_id.get(str(order.get("ground_id", "")), {}).get("name", "")), 13))
		var paused := str(order.get("paused_reason", ""))
		if paused != "":
			_gap(4)
			_slip.add_child(PaperKit.bold(paused, 13, _bad(), true))
	if not trip.is_empty():
		_crew_aboard(trip)
	if trip.is_empty() and cond < 99.9:
		var cost := sim.fleet.get_repair_cost(bid)
		var repair := _quiet_button("ChartRepairButton", Loc.f("Repair hull, %s", Money.text(cost)), func() -> void:
			var r := sim.fleet.repair_boat(bid)
			hud.show_toast("Hull repaired!" if bool(r.get("ok", false)) else str(r.get("reason", "")))
			refresh())
		repair.disabled = sim.money < cost
		if repair.disabled:
			repair.tooltip_text = "Not enough money"
	_quiet_button("ChartBoatShedButton", "Open Boat Shed", func() -> void:
		close()
		hud.open_panel("boatshed")
		(hud.get_panel("boatshed") as BoatShedPanel).select_boat(bid))


func _crew_aboard(trip: Dictionary) -> void:
	_gap(8)
	_slip.add_child(PaperKit.bold("Crew aboard", 14))
	_gap(4)
	var grid := GridContainer.new()
	grid.name = "CrewAboard"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_slip.add_child(grid)
	if str(trip.get("skipper", "")) == SimFleet.OWNER:
		grid.add_child(_crew_tile(sim.crew.portrait_texture({"model": sim.company.owner_model()}), "You", "Skipper", ""))
	for cid: Variant in trip.get("crew_ids", []):
		var m := sim.crew.get_member(str(cid))
		if not m.is_empty():
			grid.add_child(_crew_tile(sim.crew.portrait_texture(m), str(m["name"]).get_slice(" ", 0), str(m.get("role", "")).capitalize(), Loc.f("Level %d", int(m.get("level", 1)))))
	for eff: Dictionary in trip.get("pair_effects", []):
		_gap(5)
		_slip.add_child(PaperKit.bold(str(eff.get("message", "")), 13, _good() if str(eff.get("kind", "synergy")) == "synergy" else _bad(), true))


func _crew_tile(face: Texture2D, who: String, role: String, level: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.x = (SLIP_WIDTH - 12.0) * 0.5
	row.add_theme_constant_override("separation", 6)
	var frame := PanelContainer.new()
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.add_theme_stylebox_override("panel", SeaChartArt.box_style(Color("#A9CDD6"), HarborKit.INK_DARK, 1, 0))
	frame.add_child(HarborKit.make_picture(face if face != null else HudIcons.get_icon("staff", HarborKit.INK_DARK), Vector2(38, 40)))
	row.add_child(frame)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", -4)
	col.add_child(HarborKit.make_fitted_label(who, HarborKit.font_heading(), 14, HarborKit.INK_DARK, 66.0))
	col.add_child(HarborKit.make_fitted_label(role, HarborKit.font_body(), 13, HarborKit.INK_DARK, 66.0))
	if level != "":
		col.add_child(PaperKit.body(level, 13))
	row.add_child(col)
	return row


func _harbor_slip(harbor_id: String) -> void:
	var h := sim.get_harbor(harbor_id)
	var def := sim.branches.get_def(harbor_id)
	_head(_port_name(harbor_id), str(def.get("description", "Home. The cove, the town of Lyngvik and the lighthouse on the headland.")))
	if h == null:
		_closed_harbor(harbor_id)
		return
	if not h.is_home():
		var mgr := sim.branches.get_manager(h)
		_fact("Manager", str(mgr["name"]) if not mgr.is_empty() else "Nobody yet", "", HarborKit.INK_DARK if not mgr.is_empty() else _bad())
	_fact("Boats out", Loc.f("%d of %d", [h.fleet.trips.size(), h.fleet.boats.size()]))
	_fact("Crew", str(h.crew.hired_staff.size()))
	_fact("Fish in stock", str(h.fish_in_stock()))
	if h.is_home():
		_fact("Harbor tier", str(h.layout.get_tier_info().get("name", "")))
	else:
		var net := SimHarbor.ledger_net(h.week)
		_fact("This week", ("-" if net < 0.0 else "+") + Money.text(absf(net)), "", _bad() if net < 0.0 else HarborKit.INK_DARK)
	var loads := sim.freight.shipments.filter(func(sh: Dictionary) -> bool: return str(sh["to"]) == harbor_id)
	if not loads.is_empty():
		_gap(8)
		_slip.add_child(PaperKit.bold("On the ferry", 14))
		for sh: Dictionary in loads:
			_gap(4)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 9)
			_slip.add_child(row)
			var mark := SeaChartArt.Floating.new(SeaChartArt.Floating.Kind.FERRY)
			mark.custom_minimum_size = mark.size
			mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(mark)
			var days := int(sh["days_left"])
			var text := PaperKit.body(Loc.join("\n", [Loc.f("%s from %s", [BranchPanel.describe_load(sh), _port_name(str(sh["from"]))]), "Arrives tomorrow" if days <= 1 else Loc.f("Arrives in %d days", days)]), 13, HarborKit.INK_DARK, true)
			text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(text)
	_gap(8)
	_slip.add_child(PaperKit.bold("Fished from here", 14))
	for g in sim.fleet.grounds:
		if _ground_harbor(g) == harbor_id:
			_slip.add_child(PaperKit.body(str(g["name"]), 13, HarborKit.INK_DARK if _is_open(g) else HarborKit.INK_MUTED_DARK))
	_quiet_button("ChartHarborsButton", "Harbors and freight (B)", func() -> void:
		close()
		hud.open_panel("branch"))
	var here := h == sim.view_harbor()
	var sail := _main_button("ChartSailButton", "You are here" if here else Loc.f("Sail to %s", h.name))
	sail.disabled = here
	sail.tooltip_text = "This harbor is on screen" if here else Loc.f("Switch to %s. V sails to the next harbor.", h.name)
	sail.pressed.connect(func() -> void: hud.sail_requested.emit(harbor_id))


func _closed_harbor(harbor_id: String) -> void:
	var info := sim.branches.charter_info(harbor_id)
	if not (info["reasons"] as Array).is_empty():
		var box := _box("Not open yet", "lock")
		for reason: Variant in info["reasons"]:
			box.add_child(PaperKit.body(str(reason), 13, HarborKit.INK_DARK, true))
	if bool(info["buyable"]):
		_gap(4)
		_fact("Charter", Money.text(float(info["cost"])), "coin")
		var charter := BranchPanel.make_charter_button(hud, sim, harbor_id)
		charter.theme_type_variation = &"HarborMainButton"
		charter.text = Loc.f("Charter for %s", Money.text(float(info["cost"])))
		charter.custom_minimum_size.y = 46.0
		charter.pressed.connect(func() -> void: refresh.call_deferred())
		_slip_foot.add_child(charter)


# --- Pieces of the slip ---

func _head(title: String, below: String) -> void:
	_slip.add_child(HarborKit.make_fitted_label(title, HarborKit.font_alfa(), 25, HarborKit.INK_DARK, SLIP_WIDTH - 8.0, 16))
	_slip.add_child(PaperKit.body(below, 13, HarborKit.INK_MUTED_DARK, true))
	_gap(8)


func _gap(height: float) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slip.add_child(gap)


func _line(left: String, right: String, bold: bool, px: int = 14) -> HBoxContainer:
	var row := HBoxContainer.new()
	var key := PaperKit.bold(left, px) if bold else PaperKit.body(left, px)
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(key)
	row.add_child(PaperKit.bold(right, px) if px > 13 else PaperKit.body(right, px))
	return row


func _fact(key: String, value: String, icon: String = "", color: Color = HarborKit.INK_DARK) -> void:
	var row := _line(key, value, false)
	row.custom_minimum_size.y = 25.0
	(row.get_child(1) as Label).add_theme_color_override("font_color", color)
	if icon != "":
		var picture := HarborKit.make_picture(HudIcons.get_icon(icon), Vector2(20, 20))
		row.add_child(picture)
		row.move_child(picture, 0)
	_slip.add_child(row)
	_slip.add_child(PaperKit.rule(SeaChartArt.RULE))


## A framed box at the top of the slip, with a heading.
func _box(title: String, icon: String = "", right: String = "") -> VBoxContainer:
	var frame := PanelContainer.new()
	var sb := SeaChartArt.box_style(Color("#FFFDF4"), HarborKit.INK_DARK, 2, 0)
	sb.set_content_margin_all(10.0)
	sb.content_margin_top = 6.0
	frame.add_theme_stylebox_override("panel", sb)
	_slip.add_child(frame)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	frame.add_child(col)
	var row := _line(title, right, true)
	if icon != "":
		var picture := HarborKit.make_picture(HudIcons.get_icon(icon, HarborKit.INK_DARK), Vector2(15, 15))
		row.add_child(picture)
		row.move_child(picture, 0)
	col.add_child(row)
	return col


func _task_rows(parent: Control, tasks: Array[Dictionary]) -> void:
	for task in tasks:
		var row := _line(str(task["label"]), _count(task), false, 14)
		row.name = "TaskRow"
		(row.get_child(0) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		(row.get_child(0) as Label).add_theme_font_size_override("font_size", 13)
		parent.add_child(row, true)
		parent.add_child(SeaChartArt.Bar.new(float(task["current"]) / maxf(float(task["target"]), 0.001), _good() if bool(task["done"]) else HarborKit.INK_DARK))


func _quiet_button(node_name: String, text: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.theme_type_variation = &"HarborButton"
	btn.text = text
	btn.custom_minimum_size.y = 33.0
	btn.pressed.connect(action)
	_slip_foot.add_child(btn)
	return btn


func _main_button(node_name: String, text: String) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.theme_type_variation = &"HarborMainButton"
	btn.text = text
	btn.custom_minimum_size.y = 46.0
	var px := 19
	while px > 13 and SeaChartArt.text_width(HarborKit.font_alfa(), Loc.t(text), px) > SLIP_WIDTH - 36.0:
		px -= 1
	btn.add_theme_font_override("font", HarborKit.font_alfa())
	btn.add_theme_font_size_override("font_size", px)
	_slip_foot.add_child(btn)
	return btn


func _small_button(node_name: String, text: String) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.theme_type_variation = &"HarborButton"
	btn.text = text
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var key := &"HarborButton"
		var sb := hud.get_theme_stylebox(state, key).duplicate() as StyleBoxFlat
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 3.0
		sb.content_margin_bottom = 5.0
		btn.add_theme_stylebox_override(state, sb)
	return btn


# --- The boat tray ---

func _fill_tray() -> void:
	_clear(_tray)
	var layout := sim.view_harbor().layout
	var tiers := layout.get_tiers()
	var open := sim.fleet.get_max_berths()
	var places := maxi(open, sim.fleet.boats.size())
	for tier in tiers:
		places = maxi(places, int(tier.get("berths", 0)))
	for i in places:
		if i < sim.fleet.boats.size():
			_tray.add_child(_boat_slot(sim.fleet.boats[i], places))
		elif i < open:
			_tray.add_child(_empty_slot())
		else:
			_tray.add_child(_locked_slot(i, tiers))


func _boat_slot(boat: Dictionary, places: int) -> MarginContainer:
	var bid := str(boat["id"])
	var trip := sim.fleet.get_trip_for_boat(bid)
	var cond := roundi(float(boat.get("condition", 100.0)))
	var chosen := _inspector_mode == "trip" and bid == _selected_boat
	var slot := _slot()
	var dark := Panel.new()
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := SeaChartArt.box_style(SeaChartArt.TRAY_DARK, Color("#27140A"), 2, 6)
	sb.border_color = Color("#27140A")
	dark.add_theme_stylebox_override("panel", sb)
	slot.add_child(dark)
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 7)
	pad.add_theme_constant_override("margin_right", 6)
	slot.add_child(pad)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 9)
	pad.add_child(row)
	row.add_child(HarborKit.make_picture(_hull_picture(boat), Vector2(74, 53)))
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", -3)
	row.add_child(col)
	var wide := (SeaChartArt.TRAY.size.x - 9.0 * (places - 1)) / places - 98.0
	var state := "At berth"
	var paused := str(sim.fleet.get_standing_order(bid).get("paused_reason", "")) != ""
	if not trip.is_empty():
		var left := _days_left(trip)
		state = "1 day left" if left == 1 else Loc.f("%d days left", left)
	elif paused:
		state = "Repeat trip paused"
	col.add_child(HarborKit.make_fitted_label(str(boat["name"]), HarborKit.font_heading(), 15, Color.WHITE, wide, 12))
	col.add_child(HarborKit.make_fitted_label(state, HarborKit.font_body(), 14, Color("#F7C670") if paused else Color("#F3E6CC"), wide))
	col.add_child(HarborKit.make_fitted_label(Loc.f("Hull %d%%", cond), HarborKit.font_body(), 14, Color("#F3E6CC") if cond >= 35 else Color("#FFB199"), wide))
	if chosen:
		HarborKit.add_selection_frame(slot)
	var hit := HarborKit.make_hit_button(6)
	hit.name = "FleetChip_%s" % bid
	hit.tooltip_text = str(boat["name"])
	hit.pressed.connect(_on_boat_clicked.bind(bid))
	slot.add_child(hit)
	return slot


func _empty_slot() -> MarginContainer:
	var slot := _slot()
	slot.add_child(SeaChartArt.EmptySlot.new())
	slot.add_child(_slot_text("Empty berth\nBuy a boat", "boat"))
	var hit := HarborKit.make_hit_button(6)
	hit.name = "EmptyBerth"
	hit.tooltip_text = "Open Boat Shed"
	hit.pressed.connect(func() -> void:
		close()
		hud.open_panel("boatshed")
		(hud.get_panel("boatshed") as BoatShedPanel).set_tab("buy"))
	slot.add_child(hit)
	return slot


func _locked_slot(index: int, tiers: Array[Dictionary]) -> MarginContainer:
	var slot := _slot()
	slot.name = "LockedBerth_%d" % (index + 1)
	slot.add_child(SeaChartArt.EmptySlot.new())
	for tier in tiers:
		if int(tier.get("berths", 0)) > index:
			slot.add_child(_slot_text(Loc.f(BERTH_LOCKED[index], str(tier["name"])), "lock"))
			break
	return slot


func _slot() -> MarginContainer:
	var slot := MarginContainer.new()
	slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot.size_flags_stretch_ratio = 1.0
	slot.custom_minimum_size = Vector2(10, SeaChartArt.TRAY.size.y)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return slot


func _slot_text(text: String, icon: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.add_child(HarborKit.make_picture(HudIcons.get_icon(icon, Color("#F3E6CC")), Vector2(15, 15)))
	var lbl := PaperKit.bold(text, 13, Color("#F3E6CC"))
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.add_theme_constant_override("line_spacing", -2)
	row.add_child(lbl)
	return row


# --- Facts about grounds, boats and harbors ---

func _ground_harbor(g: Dictionary) -> String:
	return str(g.get("harbor", SimHarbor.HOME))


func _port_name(harbor_id: String) -> String:
	return "Skarra Cove" if harbor_id == SimHarbor.HOME else str(sim.branches.get_def(harbor_id).get("name", ""))


func _is_open(g: Dictionary) -> bool:
	var h := sim.get_harbor(_ground_harbor(g))
	return h != null and h.fleet.is_ground_unlocked(str(g["id"]))


## What its own harbor's first boat would do there today.
func _forecast(g: Dictionary) -> Dictionary:
	var h := sim.get_harbor(_ground_harbor(g))
	if h == null:
		h = sim.home
	var boat_id := str(h.fleet.boats[0]["id"]) if not h.fleet.boats.is_empty() else SimFleet.DEFAULT_BOAT_ID
	return sim.with_harbor(h.id, func() -> Dictionary: return h.fleet.trip_forecast(str(g["id"]), "crew", [], boat_id, {})) as Dictionary


func _lock_tasks(g: Dictionary) -> Array[Dictionary]:
	var tasks := sim.unlocks.tasks_for("ground:" + str(g["id"]))
	if tasks.is_empty():
		var need := float(g.get("unlock_know_how", 0))
		tasks.append({"label": Loc.f("Reach %d know-how", int(need)), "current": minf(sim.know_how, need), "target": need, "done": sim.know_how >= need})
	return tasks


## The lines below the name of a closed ground.
func _lock_lines(g: Dictionary) -> Array:
	var port := _ground_harbor(g)
	if sim.get_harbor(port) == null:
		return [[Loc.f("Fished from %s", _port_name(port)), false]]
	for task in _lock_tasks(g):
		if not bool(task["done"]):
			return [[Loc.t(str(task["label"])), false], [_count(task), true]]
	return [[Loc.t("Not charted yet"), false]]


func _lock_reason(g: Dictionary) -> String:
	return Loc.join("\n", _lock_lines(g).map(func(line: Array) -> String: return str(line[0])))


func _count(task: Dictionary) -> String:
	return Loc.f("%d of %d", [floori(float(task["current"])), roundi(float(task["target"]))])


## A harbor that may open once the ones it needs are there; money and reputation come later.
func _charter_in_reach(harbor_id: String) -> bool:
	var needs := str((sim.branches.get_def(harbor_id).get("charter", {}) as Dictionary).get("requires", ""))
	return needs == "" or sim.get_harbor(needs) != null


func _water(g: Dictionary) -> String:
	return str(WATER.get("_".join(PackedStringArray(g.get("bands", ["shallow"]))), "Deep water"))


func _route(gid: String) -> Array[Vector2]:
	var mark := _marks[gid] as SeaChartArt.GroundMark
	var from: Vector2 = SeaChartArt.PORT_START[_ground_harbor(sim.fleet.grounds_by_id[gid])]
	var bend := SeaChartArt.route_bend(from, mark.spot)
	return [from, bend, mark.spot + (bend - mark.spot).normalized() * 15.0]


func _ferry_lane(from: String, to: String) -> Array[Vector2]:
	return [SeaChartArt.ferry_dock(from, to), SeaChartArt.ferry_bend(from, to), SeaChartArt.ferry_dock(to, from)]


func _trip_days(trip: Dictionary) -> int:
	return int(trip.get("travel_days", 0)) + int(trip.get("total_sea_days", 1))


## Days until the boat is home, the way out included.
func _days_left(trip: Dictionary) -> int:
	var left := int(trip.get("days_remaining", 1))
	return left + int(trip.get("total_sea_days", 1)) if str(trip.get("phase", "")) == "provision" else left


func _date_in(days: int) -> String:
	var day := sim.calendar.season_index * SimCalendar.DAYS_PER_SEASON + sim.calendar.day_of_season - 1 + days
	return Loc.f("%s D%d", [SimCalendar.SEASONS[(day / SimCalendar.DAYS_PER_SEASON) % 4].capitalize(), day % SimCalendar.DAYS_PER_SEASON + 1])


func _days(count: int) -> String:
	return Loc.f("%d day" if count == 1 else "%d days", count)


func _hull_picture(boat: Dictionary) -> Texture2D:
	return HarborKit.picture("res://assets/boats/%s.png" % str(boat.get("hull", "skiff")))


func _stock_word(pct: float) -> String:
	if pct >= 70.0:
		return "Healthy"
	if pct >= 40.0:
		return "Thin"
	return "Overfished" if pct >= SimEcology.ABSENT_THRESHOLD else "Almost gone"


func _stock_color(pct: float) -> Color:
	if pct >= 70.0:
		return _good()
	return Color("#B9770E") if pct >= 40.0 else _bad()


func _colorblind() -> bool:
	return hud.get_panel("trip").panel_colorblind() if is_inside_tree() else false


func _good() -> Color:
	return Color("#1B5A96") if _colorblind() else HarborKit.SAFE_GREEN


func _bad() -> Color:
	return Color("#8A4300") if _colorblind() else HarborKit.WARN_RED

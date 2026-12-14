class_name PlanTripPanel
extends HudPanel
## Plan a boat trip as cards: the boat and its part chips, a compact crew
## picker, and one forecast card per ground. The planning rules stay in the sim.

const PART_ICONS := {
	"engine": "engine",
	"hull": "hull",
	"sonar": "sonar",
	"icebox": "icebox",
	"winch": "winch",
	"lights": "lights",
}
const PART_NAMES := {
	"engine": "Engine",
	"hull": "Hull",
	"sonar": "Sonar",
	"icebox": "Ice box",
	"winch": "Winch",
	"lights": "Lights",
}

var _skipper_id: String = ""
var _deckhands: Dictionary = {} # deckhand id -> picked (default true)


func _init() -> void:
	panel_id = "trip"
	custom_minimum_size = Vector2(600, 0)


func get_title() -> String:
	return "Plan Boat Trip"


func _build(_box: VBoxContainer) -> void:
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

	if _skipper_id != SimFleet.OWNER and (_skipper_id == "" or not crew.is_hired(_skipper_id) or crew.is_busy(_skipper_id)):
		_skipper_id = crew.best_skipper_id(crew.get_available("skipper"))

	var min_dh := sim.fleet.get_min_deckhands(boat_id)
	content.add_child(_boat_card(boat_id, min_dh))

	var picked: Array = []
	for m in deckhands:
		var mid := str(m["id"])
		if bool(_deckhands.get(mid, true)) and not crew.is_busy(mid):
			picked.append(mid)
	var check := sim.can_launch_trip(boat_id, _skipper_id, picked)
	var reasons: Array = check.get("reasons", [])
	content.add_child(_crew_card(crew, skippers, deckhands, reasons))

	add_section("Fishing grounds")

	for g in sim.fleet.available_grounds():
		var gid := str(g["id"])
		var unlocked := sim.is_ground_unlocked(gid)
		var skipper_id := _skipper_id
		var ground_name := str(g["name"])
		var forecast: Dictionary = sim.fleet.trip_forecast(gid, skipper_id, picked, boat_id, {})
		var ground_reasons: Array = forecast.get("reasons", reasons)
		if not unlocked:
			ground_reasons = ["Needs %d know-how" % int(g["unlock_know_how"])]
		var can_sail := unlocked and bool(forecast.get("ok", check["ok"]))
		content.add_child(_ground_card(g, gid, ground_name, skipper_id, picked, boat_id, forecast, can_sail, ground_reasons))


func _boat_card(boat_id: String, min_dh: int) -> PanelContainer:
	var boat := sim.fleet.get_boat(boat_id)
	var p := sim.fleet.part_stats()
	var lines: Array[String] = sim.fleet.part_lines()
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _plate_style(Color(0.80, 0.70, 0.55)))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	card.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 7)
	col.add_child(head)
	var boat_icon := TextureRect.new()
	boat_icon.texture = HudIcons.get_icon("boat")
	boat_icon.custom_minimum_size = Vector2(34, 34)
	boat_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	boat_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	boat_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(boat_icon)
	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 0)
	head.add_child(title_col)
	var title := _label(title_col, 17, true)
	title.text = str(boat.get("name", "Boat"))
	title.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	var sub := _label(title_col, 11, false)
	sub.text = "Skipper + %d deckhand%s" % [min_dh, "" if min_dh == 1 else "s"]
	sub.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	var shed := Button.new()
	shed.name = "OpenBoatShed"
	shed.text = "Open Boat Shed"
	shed.flat = true
	shed.tooltip_text = "Parts, tiers and trip effects"
	shed.add_theme_font_override("font", HEADING_FONT)
	shed.add_theme_font_size_override("font_size", 11)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		shed.add_theme_color_override(state, HarborHUD.ACCENT_ORANGE)
	shed.pressed.connect(func() -> void: hud.open_panel("boatshed"))
	head.add_child(shed)

	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 4)
	chips.add_theme_constant_override("v_separation", 4)
	col.add_child(chips)
	var short_values := [
		"Same day" if int(p["engine_travel_days"]) <= 0 else "%dd" % int(p["engine_travel_days"]),
		"-%d%% rock" % int(round((1.0 - float(p["rocking"])) * 100.0)) if float(p["rocking"]) < 0.999 else "Rock 100%",
		"T%d" % int(p["sonar_tier"]),
		"+%d grade" % int(p["ice_box_tier"]) if int(p["ice_box_tier"]) > 0 else "No ice",
		"Deep" if bool(p["winch"]) else "No deep",
		"Night" if bool(p["lights"]) else "Day",
	]
	for i in SimFleet.PART_SLOTS.size():
		var slot := str(SimFleet.PART_SLOTS[i])
		var tooltip := str(lines[i]) if i < lines.size() else str(PART_NAMES.get(slot, slot))
		var chip := _part_chip(str(PART_ICONS.get(slot, "engine")), str(PART_NAMES.get(slot, slot)), short_values[i], tooltip)
		chip.name = "PartChip_%s" % slot
		chips.add_child(chip)
	return card


func _part_chip(icon: String, name: String, value: String, tooltip: String) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", _pill_style(Color(0.92, 0.88, 0.80)))
	pill.tooltip_text = tooltip
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	pill.add_child(h)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon)
	ic.custom_minimum_size = Vector2(13, 13)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(ic)
	var text := _label(h, 9, true)
	text.text = "%s %s" % [name, value]
	text.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	return pill


func _crew_card(crew: SimCrew, skippers: Array[Dictionary], deckhands: Array[Dictionary], reasons: Array) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _plate_style(Color(0.80, 0.70, 0.55)))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	card.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	col.add_child(head)
	var staff_icon := TextureRect.new()
	staff_icon.texture = HudIcons.get_icon("staff")
	staff_icon.custom_minimum_size = Vector2(18, 18)
	staff_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	staff_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(staff_icon)
	var title := _label(head, 15, true)
	title.text = "Crew"
	title.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 4)
	chips.add_theme_constant_override("v_separation", 4)
	col.add_child(chips)
	var me := Button.new()
	me.name = "CrewChip_owner"
	me.toggle_mode = true
	me.text = "You (hand-fish)"
	me.button_pressed = _skipper_id == SimFleet.OWNER
	me.tooltip_text = "Skipper the trip yourself: fish each sea day by hand, or let the lines work."
	me.pressed.connect(func() -> void:
		_skipper_id = SimFleet.OWNER
		refresh()
	)
	chips.add_child(me)
	for m in skippers:
		var mid := str(m["id"])
		var busy := crew.is_busy(mid)
		var b := Button.new()
		b.name = "CrewChip_%s" % mid
		b.toggle_mode = true
		b.text = "%s (%d%%)%s" % [m["name"], int(round(float(m.get("skill", 0.0)) * 100.0)), " - at sea" if busy else ""]
		b.disabled = busy
		b.button_pressed = mid == _skipper_id
		b.pressed.connect(func() -> void:
			_skipper_id = mid
			refresh()
		)
		chips.add_child(b)
	for m in deckhands:
		var mid := str(m["id"])
		var busy := crew.is_busy(mid)
		var picked := bool(_deckhands.get(mid, true)) and not busy
		var b := Button.new()
		b.name = "DeckChip_%s" % mid
		b.set_meta("crew_id", mid)
		b.toggle_mode = true
		b.text = str(m["name"])
		b.button_pressed = picked
		b.disabled = busy
		b.icon = HudIcons.get_icon("check" if picked else "ring")
		b.tooltip_text = "Deckhand%s" % (" - at sea" if busy else "")
		b.pressed.connect(func() -> void:
			_deckhands[mid] = not bool(_deckhands.get(mid, true))
			refresh()
		)
		chips.add_child(b)

	if not reasons.is_empty():
		var warn := PanelContainer.new()
		warn.add_theme_stylebox_override("panel", _pill_style(Color(0.98, 0.88, 0.80)))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 5)
		warn.add_child(h)
		var reason := _label(h, 11, true)
		reason.text = str(reasons[0])
		reason.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE_HOVER)
		reason.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if skippers.is_empty():
			var hire := Button.new()
			hire.name = "HireCrewWarning"
			hire.text = "Hire crew"
			hire.flat = true
			hire.add_theme_font_override("font", HarborHUD.HEADING_FONT)
			hire.add_theme_font_size_override("font_size", 10)
			hire.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE_HOVER)
			hire.pressed.connect(func() -> void: hud.open_panel("staff"))
			h.add_child(hire)
		col.add_child(warn)
	return card


func _ground_card(g: Dictionary, gid: String, ground_name: String, skipper_id: String, picked: Array, boat_id: String, forecast: Dictionary, can_sail: bool, reasons: Array) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "GroundCard_%s" % gid
	card.add_theme_stylebox_override("panel", _plate_style(Color(0.80, 0.70, 0.55)))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	card.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	col.add_child(head)
	var title := _label(head, 15, true)
	title.text = ground_name
	title.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sail := Button.new()
	sail.name = "SetSail_%s" % gid
	sail.text = "Set Sail"
	sail.disabled = not can_sail
	sail.tooltip_text = "\n".join(reasons) if not reasons.is_empty() else "Sail for %s" % ground_name
	sail.pressed.connect(func() -> void:
		var res := sim.plan_trip(gid, "", skipper_id, {}, picked, boat_id)
		if bool(res.get("ok", false)):
			hud.show_toast(("You set sail for %s!" if skipper_id == SimFleet.OWNER else "Crew departed for %s!") % ground_name)
			hud.close_panel()
		else:
			hud.show_toast(str(res.get("reason", "Cannot launch")))
	)
	head.add_child(sail)

	var expected := int(forecast.get("expected_yield", 0))
	var ymin := int(forecast.get("expected_yield_min", expected))
	var ymax := int(forecast.get("expected_yield_max", expected))
	var days := int(forecast.get("days", int(g.get("sea_days", 0))))
	var cost := float(forecast.get("total_cost", 0.0))
	var facts := HBoxContainer.new()
	facts.add_theme_constant_override("separation", 8)
	col.add_child(facts)
	facts.add_child(_info_chip("clock", "%d day%s" % [days, "" if days == 1 else "s"]))
	facts.add_child(_info_chip("coin", "$%.0f" % cost))
	facts.add_child(_info_chip("fish", "%d-%d fish" % [ymin, ymax]))
	var tags := HFlowContainer.new()
	tags.add_theme_constant_override("h_separation", 4)
	tags.add_theme_constant_override("v_separation", 3)
	col.add_child(tags)
	_tag(tags, "Grade %s" % str(forecast.get("expected_grade", "C")), HarborHUD.ACCENT_ORANGE)
	_tag_with_icon(tags, "storm", "%d%% storm" % int(round(float(forecast.get("storm_odds", 0.0)) * 100.0)), HarborHUD.INK_MUTED)
	if bool(forecast.get("deep_band", false)):
		_tag(tags, "Deep", Color(0.18, 0.50, 0.54))
	if bool(forecast.get("night_trips", false)):
		_tag_with_icon(tags, "moon", "Night", Color(0.42, 0.50, 0.78))
	if not sim.is_ground_unlocked(gid):
		_tag(tags, "Locked", HarborHUD.INK_MUTED)
	return card


func _info_chip(icon: String, text: String) -> PanelContainer:
	var pill := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.94, 0.91, 0.85)
	style.border_color = Color(0.80, 0.70, 0.55, 0.6)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 5.0
	style.content_margin_right = 5.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 1.0
	pill.add_theme_stylebox_override("panel", style)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	pill.add_child(h)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon)
	ic.custom_minimum_size = Vector2(11, 11)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(ic)
	var lbl := _label(h, 9, true)
	lbl.text = text
	lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	return pill


func _tag(parent: Node, text: String, color: Color) -> void:
	var pill := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.94, 0.91, 0.85)
	style.border_color = Color(color.r, color.g, color.b, 0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 5.0
	style.content_margin_right = 5.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 1.0
	pill.add_theme_stylebox_override("panel", style)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(pill)
	var lbl := _label(pill, 9, true)
	lbl.text = text
	lbl.add_theme_color_override("font_color", color)


func _tag_with_icon(parent: Node, icon: String, text: String, color: Color) -> void:
	var pill := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.94, 0.91, 0.85)
	style.border_color = Color(color.r, color.g, color.b, 0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 5.0
	style.content_margin_right = 5.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 1.0
	pill.add_theme_stylebox_override("panel", style)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(pill)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	pill.add_child(h)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon, color)
	ic.custom_minimum_size = Vector2(11, 11)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(ic)
	var lbl := _label(h, 9, true)
	lbl.text = text
	lbl.add_theme_color_override("font_color", color)


func _label(parent: Node, size: int, heading: bool, wrap: bool = false) -> Label:
	var lbl := Label.new()
	if heading:
		lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", size)
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl


func _plate_style(border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.97, 0.95, 0.91, 1.0)
	sb.border_color = Color(border.r, border.g, border.b, 0.55)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 7.0
	sb.anti_aliasing_size = 1.2
	return sb


func _pill_style(bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = bg.darkened(0.15)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 2.0
	sb.anti_aliasing_size = 1.2
	return sb

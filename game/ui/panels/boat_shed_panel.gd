class_name BoatShedPanel
extends HudPanel
## The Boat Shed (#42): six part slots, their next tier and what it does to the
## next trip. The Plan Trip panel opens this; there is no permanent dock button.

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


func _init() -> void:
	panel_id = "boatshed"
	custom_minimum_size = Vector2(560, 0)


func get_title() -> String:
	return "Boat Shed"


func _build(_box: VBoxContainer) -> void:
	_add_trip_forecast()

	add_section("Boat parts")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	content.add_child(grid)
	for slot in SimFleet.PART_SLOTS:
		grid.add_child(_part_card(slot))


func _add_trip_forecast() -> void:
	var grounds := sim.fleet.available_grounds()
	if grounds.is_empty():
		return
	var gid := str(grounds[0].get("id", ""))
	var forecast: Dictionary = sim.fleet.trip_forecast(gid, "crew", [], SimFleet.DEFAULT_BOAT_ID, {})
	if forecast.is_empty():
		return
	var expected := int(forecast.get("expected_yield", 0))
	var ymin := int(forecast.get("expected_yield_min", expected))
	var ymax := int(forecast.get("expected_yield_max", expected))
	var line := "Next trip: %s, %d days, $%.0f, %d-%d fish, Grade %s, %d%% storm." % [
		str(forecast.get("ground_name", gid)), int(forecast.get("days", 0)),
		float(forecast.get("total_cost", 0.0)), ymin, ymax,
		str(forecast.get("expected_grade", "C")), int(round(float(forecast.get("storm_odds", 0.0)) * 100.0)),
	]
	var lbl := _label(content, line, HarborHUD.INK_MUTED, true)
	lbl.add_theme_font_size_override("font_size", 12)


func _part_card(slot: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _plate_style(Color(0.80, 0.70, 0.55)))
	var part_idx := SimFleet.PART_SLOTS.find(slot)
	var part_lines: Array[String] = sim.fleet.part_lines()
	if part_idx >= 0 and part_idx < part_lines.size():
		card.tooltip_text = part_lines[part_idx]
		card.mouse_filter = Control.MOUSE_FILTER_PASS
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	card.add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	col.add_child(head)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(str(PART_ICONS.get(slot, "engine")))
	ic.custom_minimum_size = Vector2(18, 18)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(ic)
	var title := _label(head, str(PART_NAMES.get(slot, slot.capitalize())), HarborHUD.ACCENT_ORANGE)
	title.add_theme_font_override("font", HEADING_FONT)
	title.add_theme_font_size_override("font_size", 15)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(head, "T%d" % sim.fleet.part_tier(slot), HarborHUD.INK_MUTED)

	_label(col, "Now: %s" % sim.fleet.part_name(slot), HarborHUD.INK_MUTED).add_theme_font_size_override("font_size", 12)
	var next := sim.fleet.part_tier(slot) + 1
	if next > sim.fleet.max_part_tier(slot):
		var done := _label(col, "Top tier. Gunnar has nothing better.", HarborHUD.GOOD_GREEN, true)
		done.add_theme_font_size_override("font_size", 12)
		return card

	var next_entry: Dictionary = sim.fleet.part_entry(slot, next)
	_label(col, "Next: %s" % str(next_entry.get("name", slot.capitalize())))
	var effect := _label(col, _part_effect(slot, next_entry), HarborHUD.INK_MUTED, true)
	effect.add_theme_font_size_override("font_size", 11)
	var cost := int(next_entry.get("cost", 0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	col.add_child(row)
	var price := _label(row, "$%d" % cost, HarborHUD.INK_MUTED)
	price.add_theme_font_override("font", HEADING_FONT)
	price.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var install := Button.new()
	install.name = "InstallPart_%s" % slot
	install.text = "Install"
	install.disabled = sim.money < float(cost)
	install.tooltip_text = "Need $%d." % cost if install.disabled else "Install the %s." % str(next_entry.get("name", slot))
	install.pressed.connect(func() -> void:
		var res := sim.fleet.install_part(slot)
		hud.show_toast(("Installed %s." % str(res.get("name", slot))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot install")))
	)
	row.add_child(install)
	return card


func _part_effect(slot: String, entry: Dictionary) -> String:
	match slot:
		"engine":
			var days := int(entry.get("travel_days", 1))
			return "Travel %s, +%d s per hand-fishing day." % ["same-day" if days <= 0 else "%d day" % days, int(entry.get("time_bonus", 0.0))]
		"hull":
			return "Rocking %d%%, hold +%d%%, storm safety +%d%%." % [
				int(round(float(entry.get("rocking", 1.0)) * 100.0)),
				int(round(float(entry.get("hold_bonus", 0.0)) * 100.0)),
				int(round(float(entry.get("storm_safety", 0.0)) * 100.0)),
			]
		"sonar":
			return "Detail tier %d, haul forecast %d%% tighter." % [
				int(entry.get("detail", 1)), int(round((1.0 - float(entry.get("haul_range", 1.0))) * 100.0)),
			]
		"icebox":
			var live := " and a live well" if bool(entry.get("live_well", false)) else ""
			return "Hand grade +%d step%s%s." % [int(entry.get("grade_tier", 0)), "" if int(entry.get("grade_tier", 0)) == 1 else "s", live]
		"winch":
			return "%s, heavy landing +%d%%." % [
				"Deep band" if bool(entry.get("deep_band", false)) else "No deep band",
				int(round(float(entry.get("landing_bonus", 0.0)) * 100.0)),
			]
		"lights":
			var night := "Night trips" if bool(entry.get("night_trips", false)) else "Day trips only"
			return "%s, night haul +%d%%." % [night, int(round(float(entry.get("night_bonus", 0.0)) * 100.0))]
	return ""


func _label(parent: Node, text: String, color: Color = Color(0, 0, 0, 0), wrap: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	if color.a > 0.0:
		lbl.add_theme_color_override("font_color", color)
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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

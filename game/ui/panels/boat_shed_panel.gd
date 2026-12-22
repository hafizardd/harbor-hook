class_name BoatShedPanel
extends HudPanel
## The Boat Shed (M10 + M12 #61):
## Six boat part upgrades (top, keeping InstallPart_* directly visible for tests),
## plus Your Fleet (condition bars & Repair), Buy New Hulls, and Second-Hand Listings.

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
	custom_minimum_size = Vector2(452, 0)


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

	_build_fleet_section()
	_build_buy_hulls_section()
	_build_used_section()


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


func _build_fleet_section() -> void:
	var max_b := sim.fleet.get_max_berths()
	add_section("Your Fleet (%d/%d berths)" % [sim.fleet.boats.size(), max_b])
	var mech := sim.crew.mechanic_effects()
	if bool(mech["has_mechanic"]):
		var m_lbl := _label(content, "Mechanic on duty: repair cost %d%%, breakdown odds %d%%." % [
			int(round(float(mech["repair_cost_mult"]) * 100.0)),
			int(round(float(mech["breakdown_mult"]) * 100.0)),
		], HarborHUD.GOOD_GREEN, true)
		m_lbl.add_theme_font_size_override("font_size", 11)
	if sim.town != null and sim.town.is_open("slipway"):
		var s_lbl := _label(content, "Slipway open: repairs cost half price.", HarborHUD.GOOD_GREEN, true)
		s_lbl.add_theme_font_size_override("font_size", 11)

	for boat in sim.fleet.boats:
		var bid := str(boat["id"])
		var hull := sim.fleet.get_hull_info(str(boat.get("hull", "skiff")))
		var cond := float(boat.get("condition", 100.0))
		var at_sea := sim.fleet.is_boat_at_sea(bid)
		var card := PanelContainer.new()
		card.name = "OwnedBoat_%s" % bid
		card.add_theme_stylebox_override("panel", _plate_style(Color(0.80, 0.70, 0.55)))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)
		var ic := TextureRect.new()
		ic.texture = HudIcons.get_icon("boat")
		ic.custom_minimum_size = Vector2(26, 26)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(ic)

		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 2)
		row.add_child(col)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		col.add_child(head)
		var t := _label(head, str(boat.get("name", bid)))
		t.add_theme_font_override("font", HEADING_FONT)
		var hname := str(hull.get("name", "Skiff"))
		if hname.to_lower() != str(boat.get("name", bid)).to_lower():
			var htag := _label(head, hname, HarborHUD.INK_MUTED)
			htag.add_theme_font_size_override("font_size", 11)
		var berth_lbl := _label(head, "Berth %d" % (int(boat.get("berth_index", 0)) + 1), HudIcons.TEAL)
		berth_lbl.add_theme_font_size_override("font_size", 10)
		var bar := ProgressBar.new()
		bar.max_value = 100.0
		bar.value = cond
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 8)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.84, 0.79, 0.70)
		bg.set_corner_radius_all(4)
		var fg := StyleBoxFlat.new()
		fg.bg_color = HarborHUD.GOOD_GREEN if cond >= 60.0 else (HudIcons.GOLD if cond >= 35.0 else HudIcons.RED)
		fg.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fg)
		col.add_child(bar)
		var stats_row := HBoxContainer.new()
		stats_row.add_theme_constant_override("separation", 8)
		col.add_child(stats_row)
		var c_lbl := _label(stats_row, "%d%% hull" % int(round(cond)), HarborHUD.INK_MUTED)
		c_lbl.add_theme_font_size_override("font_size", 10)
		var h_lbl := _label(stats_row, "Hold %d" % int(boat.get("hold_size", 8)), HarborHUD.INK_MUTED)
		h_lbl.add_theme_font_size_override("font_size", 10)
		var d_lbl := _label(stats_row, "Min %d crew" % int(boat.get("min_deckhands", 0)), HarborHUD.INK_MUTED)
		d_lbl.add_theme_font_size_override("font_size", 10)
		if at_sea:
			var s_lbl := _label(stats_row, "At sea", HudIcons.TEAL)
			s_lbl.add_theme_font_size_override("font_size", 10)

		var rep_cost := sim.fleet.get_repair_cost(bid)
		var rep := Button.new()
		rep.name = "RepairBoat_%s" % bid
		rep.icon = HudIcons.get_icon("wrench")
		rep.add_theme_constant_override("icon_max_width", 14)
		if cond >= 99.9:
			rep.text = "Shipshape"
			rep.disabled = true
		elif at_sea:
			rep.text = "At sea"
			rep.disabled = true
		else:
			rep.text = "Repair ($%.0f)" % rep_cost
			rep.disabled = sim.money < rep_cost
			rep.pressed.connect(func() -> void:
				var r := sim.fleet.repair_boat(bid)
				hud.show_toast("Repaired %s!" % str(boat["name"]) if bool(r.get("ok", false)) else str(r.get("reason", "")))
				refresh()
			)
		row.add_child(rep)
		content.add_child(card)


func _build_buy_hulls_section() -> void:
	add_section("Buy New Hull (Gunnar's Yard)")
	var has_berth := sim.fleet.free_berth_index() >= 0
	if not has_berth:
		var warn := _label(content, "All %d berths are full. Upgrade the harbor tier on the Harbor Board (H) to open another berth." % sim.fleet.get_max_berths(), HarborHUD.ACCENT_ORANGE_HOVER, true)
		warn.add_theme_font_size_override("font_size", 11)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	content.add_child(grid)
	for hull in sim.fleet.get_hulls():
		var hid := str(hull["id"])
		var price := float(hull.get("price", 220.0))
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _plate_style(Color(0.80, 0.70, 0.55)))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 3)
		card.add_child(col)
		var t := _label(col, str(hull.get("name", hid)), HarborHUD.ACCENT_ORANGE)
		t.add_theme_font_override("font", HEADING_FONT)
		var d := _label(col, str(hull.get("description", "")), HarborHUD.INK_MUTED, true)
		d.add_theme_font_size_override("font_size", 11)
		var spec_row := HBoxContainer.new()
		spec_row.add_theme_constant_override("separation", 8)
		col.add_child(spec_row)
		for txt in ["Hold %d" % int(hull.get("hold_size", 8)), "%d-%d crew" % [int(hull.get("min_deckhands", 0)), int(hull.get("max_deckhands", 1))], "%d slots" % int(hull.get("part_slots", 3))]:
			var sl := _label(spec_row, txt, HarborHUD.INK_MUTED)
			sl.add_theme_font_size_override("font_size", 10)
		var buy := Button.new()
		buy.name = "BuyHull_%s" % hid
		buy.text = "Buy ($%.0f)" % price
		buy.disabled = (not has_berth) or sim.money < price
		buy.tooltip_text = "No free berth" if not has_berth else ("Need $%.0f" % price if sim.money < price else "Order a new %s" % str(hull["name"]))
		if HudPanel.add_task_rows(col, sim, "hull:" + hid):
			buy.disabled = true
			buy.tooltip_text = "%s to unlock." % sim.unlocks.reason("hull:" + hid)
		buy.pressed.connect(func() -> void:
			var r := sim.fleet.buy_boat(hid)
			hud.show_toast("Bought %s!" % str((r.get("boat", {}) as Dictionary).get("name", hid)) if bool(r.get("ok", false)) else str(r.get("reason", "")))
			refresh()
		)
		col.add_child(buy)
		grid.add_child(card)


func _build_used_section() -> void:
	if sim.fleet.used_listings.is_empty():
		return
	add_section("Second-Hand Listings")
	var has_berth := sim.fleet.free_berth_index() >= 0
	for item in sim.fleet.used_listings:
		var lid := str(item["id"])
		var price := float(item.get("price", 150.0))
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _plate_style(HudIcons.GOLD.darkened(0.15)))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 1)
		row.add_child(col)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		col.add_child(head)
		var t := _label(head, "%s (%s)" % [str(item["name"]), str(item["hull_name"])], HarborHUD.ACCENT_ORANGE)
		t.add_theme_font_override("font", HEADING_FONT)
		var disc := _label(head, "%d%% off" % int(item["discount_pct"]), HarborHUD.GOOD_GREEN)
		disc.add_theme_font_size_override("font_size", 11)
		var sub := _label(col, "%d%% hull, was $%.0f" % [int(round(float(item["condition"]))), float(item["full_price"])], HarborHUD.INK_MUTED)
		sub.add_theme_font_size_override("font_size", 10)
		var buy := Button.new()
		buy.name = "BuyUsed_%s" % lid
		buy.text = "Buy ($%.0f)" % price
		buy.disabled = (not has_berth) or sim.money < price
		var hull_key := "hull:" + str(item["hull"])
		if HudPanel.add_task_rows(col, sim, hull_key):
			buy.disabled = true
			buy.tooltip_text = "%s to unlock." % sim.unlocks.reason(hull_key)
		buy.pressed.connect(func() -> void:
			var r := sim.fleet.buy_used_boat(lid)
			hud.show_toast("Bought %s!" % str(item["name"]) if bool(r.get("ok", false)) else str(r.get("reason", "")))
			refresh()
		)
		row.add_child(buy)
		content.add_child(card)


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
	var unlock_key := "part:%s:%d" % [slot, next]
	var locked := HudPanel.add_task_rows(col, sim, unlock_key)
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
	if locked:
		install.disabled = true
		install.tooltip_text = "%s to unlock." % sim.unlocks.reason(unlock_key)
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

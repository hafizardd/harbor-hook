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


func get_title() -> String:
	return "Boat Shed"


func _build(_box: VBoxContainer) -> void:
	add_section("Boat parts")
	var list := GridContainer.new()
	list.name = "PartsList"
	list.columns = 2
	list.add_theme_constant_override("h_separation", 10)
	list.add_theme_constant_override("v_separation", 10)
	content.add_child(list)
	for slot in SimFleet.PART_SLOTS:
		list.add_child(_part_card(slot))

	_build_fleet_section()
	_build_buy_hulls_section()
	_build_used_section()


func _build_fleet_section() -> void:
	var max_b := sim.fleet.get_max_berths()
	add_section(Loc.f("Your fleet (%d of %d berths)", [sim.fleet.boats.size(), max_b]))
	var mech := sim.crew.mechanic_effects()
	if bool(mech["has_mechanic"]):
		var m_lbl := _label(content, Loc.f("Mechanic: repairs %d%%, breakdowns %d%%", [
			int(round(float(mech["repair_cost_mult"]) * 100.0)),
			int(round(float(mech["breakdown_mult"]) * 100.0)),
		]), HarborHUD.GOOD_GREEN, true)
		m_lbl.add_theme_font_size_override("font_size", 13)
	if sim.town != null and sim.town.is_open("slipway"):
		var s_lbl := _label(content, "Slipway: repairs at half price", HarborHUD.GOOD_GREEN, true)
		s_lbl.add_theme_font_size_override("font_size", 13)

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
			htag.add_theme_font_size_override("font_size", 13)
		var berth_lbl := _label(head, Loc.f("Berth %d", (int(boat.get("berth_index", 0)) + 1)), HudIcons.TEAL)
		berth_lbl.add_theme_font_size_override("font_size", 12)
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
		var c_lbl := _label(stats_row, Loc.f("%d%% hull", int(round(cond))), HarborHUD.INK_MUTED)
		c_lbl.add_theme_font_size_override("font_size", 12)
		var h_lbl := _label(stats_row, Loc.f("Hold %d", int(boat.get("hold_size", 8))), HarborHUD.INK_MUTED)
		h_lbl.add_theme_font_size_override("font_size", 12)
		var d_lbl := _label(stats_row, Loc.f("Min %d crew", int(boat.get("min_deckhands", 0))), HarborHUD.INK_MUTED)
		d_lbl.add_theme_font_size_override("font_size", 12)
		if at_sea:
			var s_lbl := _label(stats_row, "At sea", HudIcons.TEAL)
			s_lbl.add_theme_font_size_override("font_size", 12)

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
			rep.text = Loc.f("Repair ($%.0f)", rep_cost)
			rep.disabled = sim.money < rep_cost
			rep.pressed.connect(func() -> void:
				var r := sim.fleet.repair_boat(bid)
				hud.show_toast(Loc.f("Repaired %s!", str(boat["name"])) if bool(r.get("ok", false)) else str(r.get("reason", "")))
				refresh()
			)
		row.add_child(rep)
		content.add_child(card)


func _build_buy_hulls_section() -> void:
	add_section("Buy a boat")
	var has_berth := sim.fleet.free_berth_index() >= 0
	if not has_berth:
		var warn := _label(content, "No free berth. Upgrade the harbor to open one.", HarborHUD.ACCENT_ORANGE_HOVER, true)
		warn.add_theme_font_size_override("font_size", 13)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	content.add_child(grid)
	for hull in sim.fleet.get_hulls():
		var hid := str(hull["id"])
		var price := float(hull.get("price", 220.0))
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _plate_style(Color(0.80, 0.70, 0.55)))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 8)
		card.add_child(col)
		var t := _label(col, str(hull.get("name", hid)), HarborHUD.ACCENT_ORANGE)
		t.add_theme_font_override("font", HEADING_FONT)
		card.tooltip_text = str(hull.get("description", ""))
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		var specs := VBoxContainer.new()
		specs.add_theme_constant_override("separation", 5)
		col.add_child(specs)
		for spec: Array in [["crate", Loc.f("Hold %d", int(hull.get("hold_size", 8)))], ["staff", Loc.f("%d to %d crew", [int(hull.get("min_deckhands", 0)), int(hull.get("max_deckhands", 1))])], ["wrench", Loc.f("%d part slots", int(hull.get("part_slots", 3)))]]:
			var spec_row := ChoiceCard.fact_row(str(spec[0]), str(spec[1]))
			spec_row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			specs.add_child(spec_row)
		var buy := Button.new()
		buy.name = "BuyHull_%s" % hid
		buy.text = Loc.f("Buy ($%.0f)", price)
		buy.disabled = (not has_berth) or sim.money < price
		buy.tooltip_text = "No free berth" if not has_berth else (Loc.f("Need $%.0f", price) if sim.money < price else Loc.f("Order a new %s", str(hull["name"])))
		if HudPanel.add_task_rows(col, sim, "hull:" + hid):
			buy.disabled = true
			buy.tooltip_text = Loc.f("%s to unlock.", sim.unlocks.reason("hull:" + hid))
		buy.pressed.connect(func() -> void:
			var r := sim.fleet.buy_boat(hid)
			hud.show_toast(Loc.f("Bought %s!", str((r.get("boat", {}) as Dictionary).get("name", hid))) if bool(r.get("ok", false)) else str(r.get("reason", "")))
			refresh()
		)
		col.add_child(buy)
		grid.add_child(card)


func _build_used_section() -> void:
	if sim.fleet.used_listings.is_empty():
		return
	add_section("Second-hand boats")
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
		var t := _label(head, Loc.f("%s (%s)", [str(item["name"]), str(item["hull_name"])]), HarborHUD.ACCENT_ORANGE)
		t.add_theme_font_override("font", HEADING_FONT)
		var disc := _label(head, Loc.f("%d%% off", int(item["discount_pct"])), HarborHUD.GOOD_GREEN)
		disc.add_theme_font_size_override("font_size", 13)
		var sub := _label(col, Loc.f("%d%% hull, was $%.0f", [int(round(float(item["condition"]))), float(item["full_price"])]), HarborHUD.INK_MUTED)
		sub.add_theme_font_size_override("font_size", 12)
		var buy := Button.new()
		buy.name = "BuyUsed_%s" % lid
		buy.text = Loc.f("Buy ($%.0f)", price)
		buy.disabled = (not has_berth) or sim.money < price
		var hull_key := "hull:" + str(item["hull"])
		if HudPanel.add_task_rows(col, sim, hull_key):
			buy.disabled = true
			buy.tooltip_text = Loc.f("%s to unlock.", sim.unlocks.reason(hull_key))
		buy.pressed.connect(func() -> void:
			var r := sim.fleet.buy_used_boat(lid)
			hud.show_toast(Loc.f("Bought %s!", str(item["name"])) if bool(r.get("ok", false)) else str(r.get("reason", "")))
			refresh()
		)
		row.add_child(buy)
		content.add_child(card)


func _part_card(slot: String) -> PanelContainer:
	var tier := sim.fleet.part_tier(slot)
	var max_tier := sim.fleet.max_part_tier(slot)
	var card := UpgradeCard.make(str(PART_NAMES.get(slot, slot.capitalize())), str(PART_ICONS.get(slot, "engine")), tier, max_tier, "T")
	card.name = "PartCard_%s" % slot
	var part_idx := SimFleet.PART_SLOTS.find(slot)
	var part_lines: Array[String] = sim.fleet.part_lines()
	if part_idx >= 0 and part_idx < part_lines.size():
		card.tooltip_text = part_lines[part_idx]
		card.mouse_filter = Control.MOUSE_FILTER_PASS

	var cur_entry: Dictionary = sim.fleet.part_entry(slot, tier)
	var next := tier + 1
	if next > max_tier:
		card.add_transition_line(sim.fleet.part_name(slot), "", true)
		_add_part_stat_bars(card, slot, cur_entry, cur_entry)
		var done := _label(card.body, "Best there is", HarborHUD.GOOD_GREEN, true)
		done.add_theme_font_size_override("font_size", 13)
		return card

	var next_entry: Dictionary = sim.fleet.part_entry(slot, next)
	card.add_transition_line("New part", str(next_entry.get("name", slot.capitalize())))
	_add_part_stat_bars(card, slot, cur_entry, next_entry)

	var cost := int(next_entry.get("cost", 0))
	var unlock_key := "part:%s:%d" % [slot, next]
	var locked := HudPanel.add_task_rows(card.body, sim, unlock_key)
	var install := Button.new()
	install.name = "InstallPart_%s" % slot
	install.text = "Install"
	install.custom_minimum_size = Vector2(92, 30)
	install.disabled = sim.money < float(cost)
	install.tooltip_text = Loc.f("Need $%d.", cost) if install.disabled else Loc.f("Install the %s.", str(next_entry.get("name", slot)))
	if locked:
		install.disabled = true
		install.tooltip_text = Loc.f("%s to unlock.", sim.unlocks.reason(unlock_key))
	install.pressed.connect(func() -> void:
		var res := sim.fleet.install_part(slot)
		hud.show_toast((Loc.f("Installed %s.", str(res.get("name", slot)))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot install")))
	)
	card.add_action_row(Money.text(cost), install)
	return card


func _add_part_stat_bars(card: UpgradeCard, slot: String, cur: Dictionary, nxt: Dictionary) -> void:
	var only_changes := cur != nxt
	match slot:
		"engine":
			var a_t := float(cur.get("time_bonus", 0.0))
			var b_t := float(nxt.get("time_bonus", 0.0))
			card.add_stat_bar("Trip fishing time", a_t, b_t, 45.0, Loc.f("+%.0fs", a_t), Loc.f("+%.0fs", b_t), only_changes)
			var a_d := int(cur.get("travel_days", 1))
			var b_d := int(nxt.get("travel_days", 1))
			var a_lbl := "Same-day" if a_d <= 0 else Loc.f("%d day", a_d)
			var b_lbl := "Same-day" if b_d <= 0 else Loc.f("%d day", b_d)
			card.add_stat_bar("Travel speed", 1.0 - float(a_d), 1.0 - float(b_d), 1.0, a_lbl, b_lbl, only_changes)
		"hull":
			var a_r := float(cur.get("rocking", 1.0))
			var b_r := float(nxt.get("rocking", 1.0))
			card.add_stat_bar("Stability", 1.0 - a_r, 1.0 - b_r, 0.65, "%d%%" % int(round((1.0 - a_r) * 100.0)), "%d%%" % int(round((1.0 - b_r) * 100.0)), only_changes)
			var a_h := float(cur.get("hold_bonus", 0.0))
			var b_h := float(nxt.get("hold_bonus", 0.0))
			card.add_stat_bar("Hold bonus", a_h, b_h, 0.6, "+%d%%" % int(round(a_h * 100.0)), "+%d%%" % int(round(b_h * 100.0)), only_changes)
			var a_s := float(cur.get("storm_safety", 0.0))
			var b_s := float(nxt.get("storm_safety", 0.0))
			card.add_stat_bar("Storm safety", a_s, b_s, 0.35, "+%d%%" % int(round(a_s * 100.0)), "+%d%%" % int(round(b_s * 100.0)), only_changes)
		"sonar":
			var a_d := float(cur.get("detail", 1))
			var b_d := float(nxt.get("detail", 1))
			card.add_stat_bar("Sonar detail", a_d, b_d, 3.0, Loc.f("Tier %d", int(a_d)), Loc.f("Tier %d", int(b_d)), only_changes)
			var a_f := 1.0 - float(cur.get("haul_range", 1.0))
			var b_f := 1.0 - float(nxt.get("haul_range", 1.0))
			card.add_stat_bar("Sharper forecast", a_f, b_f, 0.75, "%d%%" % int(round(a_f * 100.0)), "%d%%" % int(round(b_f * 100.0)), only_changes)
		"icebox":
			var a_g := float(cur.get("grade_tier", 0))
			var b_g := float(nxt.get("grade_tier", 0))
			card.add_stat_bar("Freshness grade", a_g, b_g, 2.0, "+%d" % int(a_g), "+%d" % int(b_g), only_changes)
			var a_w := 1.0 if bool(cur.get("live_well", false)) else 0.0
			var b_w := 1.0 if bool(nxt.get("live_well", false)) else 0.0
			card.add_stat_bar("Live well", a_w, b_w, 1.0, "On" if a_w > 0.5 else "Off", "On" if b_w > 0.5 else "Off", only_changes)
		"winch":
			var a_dp := 1.0 if bool(cur.get("deep_band", false)) else 0.0
			var b_dp := 1.0 if bool(nxt.get("deep_band", false)) else 0.0
			card.add_stat_bar("Deep band", a_dp, b_dp, 1.0, "Open" if a_dp > 0.5 else "Closed", "Open" if b_dp > 0.5 else "Closed", only_changes)
			var a_lb := float(cur.get("landing_bonus", 0.0))
			var b_lb := float(nxt.get("landing_bonus", 0.0))
			var reach := SimFleet.LAND_REACH
			card.add_stat_bar("Heavy fish reach", a_lb, b_lb, 0.35, Loc.f("+%.1f m", (a_lb * reach)), Loc.f("+%.1f m", (b_lb * reach)), only_changes)
		"lights":
			var a_nt := 1.0 if bool(cur.get("night_trips", false)) else 0.0
			var b_nt := 1.0 if bool(nxt.get("night_trips", false)) else 0.0
			card.add_stat_bar("Night trips", a_nt, b_nt, 1.0, "Open" if a_nt > 0.5 else "Day only", "Open" if b_nt > 0.5 else "Day only", only_changes)
			var a_nb := float(cur.get("night_bonus", 0.0))
			var b_nb := float(nxt.get("night_bonus", 0.0))
			card.add_stat_bar("Night haul", a_nb, b_nb, 0.12, "+%d%%" % int(round(a_nb * 100.0)), "+%d%%" % int(round(b_nb * 100.0)), only_changes)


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
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 13.0
	sb.anti_aliasing_size = 1.2
	return sb

class_name StockPanel
extends HudPanel
## Cold store crates with their spoil clock, smoking batches and smoked stock.
## Eligible crates can also be cut into bait once the Bait Station is built.


func _init() -> void:
	panel_id = "stock"


func get_title() -> String:
	return "Cold Store & Smoker"


func _build(_box: VBoxContainer) -> void:
	add_label("Cold Store Lv.%d: fresh crates drop one grade every %d days." % [
		sim.cold_store_level, sim.get_spoil_interval_days(),
	], HarborHUD.INK_MUTED, true)
	var bait_lbl := "Bait: %d cut, %d live." % [sim.tackle.bait_cut, sim.tackle.bait_live]
	if sim.layout.bait_station_unlocked:
		bait_lbl += " Craft more from eligible crates below."
	else:
		bait_lbl += " Build the Bait Station to craft more."
	add_label(bait_lbl, HarborHUD.INK_MUTED, true)

	add_section("Fresh crates (%d)" % sim.cold_store.size())
	if sim.cold_store.is_empty():
		add_label("Empty. Land a catch to fill it.", HarborHUD.INK_MUTED)
	for crate in sim.cold_store:
		content.add_child(_crate_row(crate))
	if not sim.layout.bait_station_unlocked and _has_bait_crate():
		add_label("Build the Bait Station in Build to turn grade-D or small hand-caught fish into bait.", HarborHUD.INK_MUTED, true)

	add_section("Smoking (%d)" % sim.processing_batches.size())
	if not sim.smoker_unlocked:
		add_label("Build the Smoker Shed to turn crates into stock that never spoils.", HarborHUD.INK_MUTED, true)
	for batch in sim.processing_batches:
		add_label("%dx %s — ready in %d day(s)" % [int(batch["qty"]), _item_name(batch), int(batch["days_remaining"])])

	add_section("Smoked stock (%d)" % sim.smoked_stock.size())
	for smoked in sim.smoked_stock:
		add_label("%dx %s (%.1f kg) — sell in the Market" % [int(smoked["qty"]), _item_name(smoked), float(smoked["weight_kg"])])


func _crate_row(crate: Dictionary) -> HBoxContainer:
	var cid := int(crate["id"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)
	var text := "Grade %s | %dd to next grade | %dx %s (%.1f kg)" % [
		crate["grade"], int(crate["days_until_spoil"]), int(crate["qty"]), _item_name(crate),
		float(crate["weight_kg"]),
	]
	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(lbl)
	var badges := HBoxContainer.new()
	badges.add_theme_constant_override("separation", 4)
	info.add_child(badges)
	if bool(crate.get("hand_caught", false)):
		_badge(badges, "Hand-caught", HarborHUD.ACCENT_ORANGE)
	if bool(crate.get("alive", false)):
		_badge(badges, "Alive", HarborHUD.GOOD_GREEN)
	if sim.smoker_unlocked:
		var smoke := Button.new()
		smoke.text = "Smoke ($%d)" % int(SimInventory.SMOKING_FEE)
		smoke.disabled = sim.money < SimInventory.SMOKING_FEE
		smoke.tooltip_text = "Need $%d." % int(SimInventory.SMOKING_FEE) if smoke.disabled else "Smoke this crate so it never spoils."
		smoke.pressed.connect(func() -> void:
			var r := sim.start_smoking(cid)
			if not bool(r.get("ok", false)):
				hud.show_toast(str(r.get("reason", "Cannot smoke")))
			hud.refresh()
		)
		row.add_child(smoke)
	if sim.layout.bait_station_unlocked:
		if _can_cut(crate):
			var cut := Button.new()
			cut.name = "CraftCut_%d" % cid
			cut.text = "Bait"
			cut.icon = HudIcons.get_icon("bait")
			cut.tooltip_text = "Cut this grade-D or bycatch crate into %d bait." % int(crate["qty"])
			cut.pressed.connect(func() -> void:
				var res := sim.tackle.craft_cut_bait(cid)
				hud.show_toast(("Cut %d bait." % int(res.get("count", 0))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot craft bait")))
				hud.refresh()
			)
			row.add_child(cut)
		elif _can_live(crate):
			var live := Button.new()
			live.name = "CraftLive_%d" % cid
			live.text = "Live bait"
			live.icon = HudIcons.get_icon("fish")
			live.tooltip_text = "Turn this small hand-caught fish into %d live bait." % int(crate["qty"])
			live.pressed.connect(func() -> void:
				var res := sim.tackle.craft_live_bait(cid)
				hud.show_toast(("Live bait: +%d." % int(res.get("count", 0))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot craft bait")))
				hud.refresh()
			)
			row.add_child(live)
	return row


func _badge(parent: Node, text: String, bg: Color) -> void:
	var badge := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = bg.darkened(0.25)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 7.0
	style.content_margin_right = 7.0
	style.content_margin_top = 1.0
	style.content_margin_bottom = 2.0
	style.anti_aliasing_size = 1.2
	badge.add_theme_stylebox_override("panel", style)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(badge)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	badge.add_child(lbl)


func _has_bait_crate() -> bool:
	for crate in sim.cold_store:
		if _can_cut(crate) or _can_live(crate):
			return true
	return false


func _can_cut(crate: Dictionary) -> bool:
	if str(crate.get("grade", "")) == "D":
		return true
	var sp: Dictionary = sim.species_db.get_by_id(str(crate.get("species_id", "")))
	return bool(sp.get("bycatch", false))


func _can_live(crate: Dictionary) -> bool:
	var qty := maxi(1, int(crate.get("qty", 1)))
	return bool(crate.get("hand_caught", false)) and float(crate.get("weight_kg", 0.0)) / float(qty) <= 0.6


## "Golden Mackerel" for a rare morph, plain species name otherwise.
static func _item_name(item: Dictionary) -> String:
	var morph := str(item.get("morph", "normal"))
	var species_name := str(item.get("species_name", "Fish"))
	return "%s %s" % [morph.capitalize(), species_name] if morph != "normal" and morph != "" else species_name

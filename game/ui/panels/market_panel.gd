class_name MarketPanel
extends HudPanel
## Sell fresh crates and smoked stock to the harbor's buyers. Hand-caught
## crates carry a badge and show the premium each buyer pays.

const GRID_COLUMNS := 2


func _init() -> void:
	panel_id = "market"
	custom_minimum_size = Vector2(620, 440)


func get_title() -> String:
	return "Market & Sell"


func _build(_box: VBoxContainer) -> void:
	if sim.cold_store.is_empty() and sim.smoked_stock.is_empty():
		add_label("No stock on hand. Press F to fish or launch a crew trip!", Color(0, 0, 0, 0), true)
		return
	for crate in sim.cold_store:
		content.add_child(_make_sell_row(crate, false))
	for smoked in sim.smoked_stock:
		content.add_child(_make_sell_row(smoked, true))
	if sim.smoker_unlocked and not sim.cold_store.is_empty():
		add_label("Smoke crates in the Cold Store panel to stop the spoil clock.", HarborHUD.INK_MUTED, true)


func _make_sell_row(item: Dictionary, is_smoked: bool) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	box.add_child(head)
	var lbl := Label.new()
	if is_smoked:
		lbl.text = "[SMOKED] %dx %s (%.1f kg)" % [int(item["qty"]), _item_name(item), float(item["weight_kg"])]
	else:
		lbl.text = "[Grade %s | %dd left] %dx %s" % [item["grade"], int(item["days_until_spoil"]), int(item["qty"]), _item_name(item)]
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(lbl)
	if bool(item.get("hand_caught", false)):
		_add_badge(head, "Hand-caught", HarborHUD.ACCENT_ORANGE)
	if bool(item.get("alive", false)):
		_add_badge(head, "Alive", HarborHUD.GOOD_GREEN)

	var grid := GridContainer.new()
	grid.name = "BuyerGrid%d" % int(item["id"])
	grid.columns = GRID_COLUMNS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	var iid := int(item["id"])
	for b in sim.buyers:
		var bid := str(b["id"])
		var buyer_name := str(b.get("name", bid.capitalize()))
		var q := sim.quote_sale(iid, bid, is_smoked)
		var btn := Button.new()
		btn.name = "Sell_%d_%s" % [iid, bid]
		btn.custom_minimum_size = Vector2(0, 42)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if bool(q.get("ok", false)):
			var tags: Array[String] = []
			var hand_premium := float(q.get("hand_caught_premium", 0.0)) + float(q.get("angler_hand_premium", 0.0))
			if hand_premium > 0.0:
				tags.append("hand +%d%%" % int(round(hand_premium * 100.0)))
			var alive_premium := float(q.get("alive_premium", 0.0))
			if alive_premium > 0.0:
				tags.append("alive +%d%%" % int(round(alive_premium * 100.0)))
			btn.text = "%s  $%.0f%s" % [buyer_name, float(q["net"]),
				"  (%s)" % ", ".join(tags) if not tags.is_empty() else ""]
			var why: Array = q.get("why", [])
			btn.tooltip_text = "\n".join(why) + "\n" + str(b.get("description", ""))
			btn.pressed.connect(func() -> void:
				sim.sell_item(iid, bid, is_smoked)
			)
		else:
			btn.text = "%s (locked)" % buyer_name
			btn.tooltip_text = str(q.get("reason", "")) + "\n" + str(b.get("description", ""))
			btn.disabled = true
		grid.add_child(btn)
	return box


func _add_badge(parent: Node, text: String, bg: Color) -> void:
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", _pill_style(bg))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(badge)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	badge.add_child(lbl)


func _pill_style(bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = bg.darkened(0.25)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 3.0
	sb.anti_aliasing_size = 1.2
	return sb


## "Golden Mackerel" for a rare morph, plain species name otherwise.
static func _item_name(item: Dictionary) -> String:
	var morph := str(item.get("morph", "normal"))
	var species_name := str(item.get("species_name", "Fish"))
	return "%s %s" % [morph.capitalize(), species_name] if morph != "normal" and morph != "" else species_name

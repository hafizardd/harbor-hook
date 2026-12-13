class_name MarketPanel
extends HudPanel
## Sell fresh crates and smoked stock; one quote button per buyer.


func _init() -> void:
	panel_id = "market"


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
	var lbl := Label.new()
	if is_smoked:
		lbl.text = "[SMOKED] %dx %s (%.1f kg)" % [int(item["qty"]), _item_name(item), float(item["weight_kg"])]
	else:
		lbl.text = "[Grade %s | %dd left] %dx %s" % [item["grade"], int(item["days_until_spoil"]), int(item["qty"]), _item_name(item)]
	box.add_child(lbl)

	var btns := HBoxContainer.new()
	var iid := int(item["id"])
	for b in sim.buyers:
		var bid := str(b["id"])
		var q := sim.quote_sale(iid, bid, is_smoked)
		var btn := Button.new()
		if bool(q.get("ok", false)):
			btn.text = "%s $%.0f" % [bid.capitalize(), float(q["net"])]
			btn.tooltip_text = "\n".join(q.get("why", []))
			btn.pressed.connect(func() -> void: sim.sell_item(iid, bid, is_smoked))
		else:
			btn.text = "%s (locked)" % bid.capitalize()
			btn.tooltip_text = str(q.get("reason", ""))
			btn.disabled = true
		btns.add_child(btn)
	box.add_child(btns)
	return box


## "Golden Mackerel" for a rare morph, plain species name otherwise.
static func _item_name(item: Dictionary) -> String:
	var morph := str(item.get("morph", "normal"))
	var species_name := str(item.get("species_name", "Fish"))
	return "%s %s" % [morph.capitalize(), species_name] if morph != "normal" and morph != "" else species_name

class_name StockPanel
extends HudPanel
## Cold store crates with their spoil clock, smoking batches and smoked stock.


func _init() -> void:
	panel_id = "stock"


func get_title() -> String:
	return "Cold Store & Smoker"


func _build(_box: VBoxContainer) -> void:
	add_label("Cold Store Lv.%d: fresh crates drop one grade every %d days." % [
		sim.cold_store_level, sim.get_spoil_interval_days(),
	], HarborHUD.INK_MUTED, true)

	add_section("Fresh crates (%d)" % sim.cold_store.size())
	if sim.cold_store.is_empty():
		add_label("Empty. Land a catch to fill it.", HarborHUD.INK_MUTED)
	for crate in sim.cold_store:
		var cid := int(crate["id"])
		var text := "Grade %s | %dd to next grade | %dx %s (%.1f kg)%s" % [
			crate["grade"], int(crate["days_until_spoil"]), int(crate["qty"]), crate["species_name"],
			float(crate["weight_kg"]), " | hand-caught" if bool(crate.get("hand_caught", false)) else "",
		]
		if sim.smoker_unlocked:
			add_row(text, "Smoke ($%d)" % int(SimInventory.SMOKING_FEE), func() -> void:
				var r := sim.start_smoking(cid)
				if not bool(r.get("ok", false)):
					hud.show_toast(str(r.get("reason", "Cannot smoke")))
				hud.refresh()
			, sim.money < SimInventory.SMOKING_FEE)
		else:
			add_label(text)

	add_section("Smoking (%d)" % sim.processing_batches.size())
	if not sim.smoker_unlocked:
		add_label("Build the Smoker Shed to turn crates into stock that never spoils.", HarborHUD.INK_MUTED, true)
	for batch in sim.processing_batches:
		add_label("%dx %s — ready in %d day(s)" % [int(batch["qty"]), batch["species_name"], int(batch["days_remaining"])])

	add_section("Smoked stock (%d)" % sim.smoked_stock.size())
	for smoked in sim.smoked_stock:
		add_label("%dx %s (%.1f kg) — sell in the Market" % [int(smoked["qty"]), smoked["species_name"], float(smoked["weight_kg"])])

class_name SavesPanel
extends HudPanel
## Save and load: three manual slots plus the autosave slot.


func _init() -> void:
	panel_id = "saves"


func get_title() -> String:
	return "Save & Load"


func _build(_box: VBoxContainer) -> void:
	add_label("Playing in %s. The autosave slot is written every 7 days and at each chapter start." % SaveGame.slot_label(sim.current_slot), HarborHUD.INK_MUTED, true)
	for info in SaveGame.list_slots():
		var slot := str(info["slot"])
		var is_auto := slot == SaveGame.AUTOSAVE_SLOT
		add_section(str(info["label"]) + ("  (current)" if slot == sim.current_slot else ""))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.text = _describe(info)
		row.add_child(lbl)
		if not is_auto:
			var save_btn := Button.new()
			save_btn.text = "Save here"
			save_btn.pressed.connect(_on_save.bind(slot))
			row.add_child(save_btn)
		var load_btn := Button.new()
		load_btn.text = "Load"
		load_btn.disabled = not bool(info["exists"])
		load_btn.pressed.connect(_on_load.bind(slot))
		row.add_child(load_btn)
		content.add_child(row)


func _describe(info: Dictionary) -> String:
	if not bool(info["exists"]):
		return "Empty"
	var when := ""
	if int(info.get("saved_at", 0)) > 0:
		# saved_at is UTC; show the player's local time, to the minute.
		var local := int(info["saved_at"]) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60
		when = " — saved " + Time.get_datetime_string_from_unix_time(local, true).left(16)
	return "%s, %s, $%.0f%s" % [info.get("player_name", ""), info.get("date", ""), float(info.get("money", 0.0)), when]


func _on_save(slot: String) -> void:
	if sim.save_slot(slot):
		hud.show_toast("Saved to %s." % SaveGame.slot_label(slot))
	else:
		hud.show_toast("Could not save to %s." % SaveGame.slot_label(slot))
	refresh()


func _on_load(slot: String) -> void:
	if sim.load_slot(slot):
		hud.show_toast("Loaded %s (%s)." % [SaveGame.slot_label(slot), sim.get_date_string()])
		hud.close_panel()
	else:
		hud.show_toast("Could not load %s." % SaveGame.slot_label(slot))

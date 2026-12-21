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
		var card := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.992, 0.978, 0.945)
		sb.border_color = HarborHUD.ACCENT_ORANGE if slot == sim.current_slot else Color(0.84, 0.77, 0.65)
		sb.set_border_width_all(1)
		sb.border_width_bottom = 2
		sb.set_corner_radius_all(9)
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 7.0
		sb.content_margin_bottom = 7.0
		card.add_theme_stylebox_override("panel", sb)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		card.add_child(vb)
		var hdr := HBoxContainer.new()
		vb.add_child(hdr)
		var title := Label.new()
		title.text = str(info["label"])
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.add_theme_font_override("font", HEADING_FONT)
		title.add_theme_font_size_override("font_size", 13)
		hdr.add_child(title)
		if slot == sim.current_slot:
			var cur := Label.new()
			cur.text = "Current"
			cur.add_theme_font_override("font", HEADING_FONT)
			cur.add_theme_font_size_override("font_size", 10)
			cur.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
			hdr.add_child(cur)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		vb.add_child(row)
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		lbl.text = _describe(info)
		row.add_child(lbl)
		if not is_auto:
			var save_btn := Button.new()
			save_btn.text = "Save"
			save_btn.add_theme_font_size_override("font_size", 11)
			save_btn.pressed.connect(_on_save.bind(slot))
			row.add_child(save_btn)
		var load_btn := Button.new()
		load_btn.text = "Load"
		load_btn.add_theme_font_size_override("font_size", 11)
		load_btn.disabled = not bool(info["exists"])
		load_btn.pressed.connect(_on_load.bind(slot))
		row.add_child(load_btn)
		content.add_child(card)


func _describe(info: Dictionary) -> String:
	if not bool(info["exists"]):
		return "Empty"
	var when := ""
	if int(info.get("saved_at", 0)) > 0:
		# saved_at is UTC; show the player's local time, to the minute.
		var local := int(info["saved_at"]) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60
		when = " (" + Time.get_datetime_string_from_unix_time(local, true).left(16) + ")"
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

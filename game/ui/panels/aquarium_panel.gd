class_name AquariumPanel
extends HudPanel
## Trophy Aquarium management panel (PLAN §12.3, M14 #81):
## - Header KPI ledger: Visitors/day, Ticket Income/day, Total Earned, Care %
## - Tabs: Tanks (3 -> 12 slots, live-well stocking/swapping, boredom freshness),
##   Trophy Wall (mounted legendaries), Ledger (daily visitors & ticket revenue)
## - Uses real 3D fish card sprites from game/assets/fish/ and HudIcons only.

const RULE_COLOR := Color(0.82, 0.74, 0.60, 0.75)
const TINT_BG := Color(0.96, 0.92, 0.84, 0.65)
const MORPH_COLORS := {
	"golden": Color(0.86, 0.60, 0.12),
	"albino": Color(0.62, 0.56, 0.66),
	"spotted": Color(0.24, 0.56, 0.62),
	"dusk": Color(0.36, 0.34, 0.64),
}

var _tab: String = "tanks" # "tanks" | "trophies" | "ledger"
var _selected_crate_id: int = -1


func _init() -> void:
	panel_id = "aquarium"


func get_title() -> String:
	return "Trophy Aquarium"


func set_tab(tab_id: String) -> void:
	_tab = tab_id
	if visible:
		refresh()


func get_tab() -> String:
	return _tab


func _state_signature() -> String:
	if sim == null or sim.aquarium == null:
		return ""
	var aq := sim.aquarium
	var parts := PackedStringArray([
		_tab, str(_selected_crate_id), "1" if aq.is_open() else "0",
		str(aq.tank_capacity), str(aq.tanks), str(aq.trophies),
		"%.2f" % aq.care_pct, str(aq.daily_visitors), "%.2f" % aq.daily_income,
		str(aq.total_visitors), "%.2f" % aq.total_income, str(aq.history),
		str(sim.inventory.to_dict()), "%.2f" % sim.money,
		"1" if panel_colorblind() else "0", panel_locale(),
	])
	return "|".join(parts)


func _build(_box: VBoxContainer) -> void:
	if not sim.aquarium.is_open():
		_build_locked()
		return
	_build_kpi_strip()
	_build_tab_bar()
	match _tab:
		"tanks":
			_build_tanks_tab()
		"trophies":
			_build_trophies_tab()
		"ledger":
			_build_ledger_tab()


func _build_locked() -> void:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 8)
	content.add_child(box)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon("aquarium")
	ic.custom_minimum_size = Vector2(56, 56)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(ic)
	var title := _label(box, 16, true, true)
	title.text = "Aquarium Not Built Yet"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub := _label(box, 12, false, true)
	sub.text = "Reach Tier 3 Harbor and build the Aquarium on an open plot in the Harbor Board (H) to showcase live fish and legendary trophies."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	var btn := Button.new()
	btn.text = "Open Harbor Board (H)"
	btn.icon = HudIcons.get_icon("harbor")
	btn.pressed.connect(func() -> void:
		if hud != null:
			hud.open_panel("build")
	)
	box.add_child(btn)


func _build_kpi_strip() -> void:
	var aq := sim.aquarium
	var fc := aq.forecast_visitors()
	var strip := HBoxContainer.new()
	strip.name = "AquariumKpiStrip"
	strip.add_theme_constant_override("separation", 6)
	content.add_child(strip)
	_ledger_stat(strip, "Visitors a day", "%d" % int(fc["visitors"]))
	_vrule(strip)
	_ledger_stat(strip, "Income a day", Money.text(float(fc["income"])))
	_vrule(strip)
	_ledger_stat(strip, "Total Earned", Money.text(aq.total_income))
	_vrule(strip)
	_ledger_stat(strip, "Care", "%d%%" % int(round(aq.care_pct)))
	_hairline(content)


func _build_tab_bar() -> void:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	content.add_child(wrap)
	var row := HBoxContainer.new()
	row.name = "AquariumTabs"
	row.add_theme_constant_override("separation", 6)
	wrap.add_child(row)
	var aq := sim.aquarium
	for spec in [
		["tanks", Loc.f("Tanks (%d/%d)", [aq.filled_tank_count(), aq.tank_capacity])],
		["trophies", Loc.f("Trophies (%d)", aq.trophies.size())],
		["ledger", "Finances"],
	]:
		var tid := str(spec[0])
		var active := (_tab == tid)
		var btn := Button.new()
		btn.name = "AquariumTab_%s" % tid
		btn.text = str(spec[1])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.flat = true
		btn.custom_minimum_size = Vector2(0, 30)
		btn.add_theme_font_override("font", HEADING_FONT)
		btn.add_theme_font_size_override("font_size", 12)
		btn.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE if active else HarborHUD.INK_MUTED)
		btn.add_theme_color_override("font_hover_color", HudIcons.INK)
		btn.add_theme_stylebox_override("normal", _tab_underline(HarborHUD.ACCENT_ORANGE if active else Color.TRANSPARENT))
		btn.add_theme_stylebox_override("hover", _tab_underline(HarborHUD.ACCENT_ORANGE if active else RULE_COLOR))
		btn.add_theme_stylebox_override("pressed", _tab_underline(HarborHUD.ACCENT_ORANGE))
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		btn.pressed.connect(func() -> void: set_tab(tid))
		row.add_child(btn)
	_hairline(wrap)


func _build_tanks_tab() -> void:
	var aq := sim.aquarium
	aq._ensure_tank_slots()

	# Controls bar: Tend Care + Upgrade Capacity
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 6)
	content.add_child(controls)

	var tend_btn := Button.new()
	tend_btn.name = "AquariumTendButton"
	var auto_keeper := aq.has_auto_keeper()
	tend_btn.text = "Auto-kept by Crew" if auto_keeper else (Loc.f("Tend Tanks ($%.0f)", SimAquarium.TEND_COST))
	tend_btn.icon = HudIcons.get_icon("check" if auto_keeper else "wrench")
	tend_btn.add_theme_constant_override("icon_max_width", 14)
	tend_btn.add_theme_font_size_override("font_size", 12)
	tend_btn.custom_minimum_size = Vector2(0, 32)
	tend_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tend_btn.disabled = auto_keeper or aq.care_pct >= 99.5 or sim.money < SimAquarium.TEND_COST
	tend_btn.tooltip_text = "A hired Processor or Cook cleans tanks automatically" if auto_keeper else "Feed fish and scrub glass back to 100%"
	tend_btn.pressed.connect(func() -> void:
		var r := aq.tend_tanks()
		if hud != null:
			hud.show_toast("Tanks fed and sparkling!" if bool(r.get("ok", false)) else str(r.get("reason", "")))
		refresh()
	)
	controls.add_child(tend_btn)

	if aq.tank_capacity < SimAquarium.MAX_TANKS:
		var up_cost := aq.get_next_upgrade_cost()
		var up_btn := Button.new()
		up_btn.name = "AquariumUpgradeButton"
		up_btn.text = Loc.f("+3 Tanks ($%.0f)", up_cost)
		up_btn.icon = HudIcons.get_icon("build")
		up_btn.add_theme_constant_override("icon_max_width", 14)
		up_btn.add_theme_font_size_override("font_size", 12)
		up_btn.custom_minimum_size = Vector2(0, 32)
		up_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		up_btn.disabled = sim.money < up_cost
		up_btn.tooltip_text = Loc.f("Expand from %d to %d display tanks", [aq.tank_capacity, aq.tank_capacity + 3])
		up_btn.pressed.connect(func() -> void:
			var r := aq.upgrade_tanks()
			if hud != null:
				hud.show_toast(Loc.f("Expanded to %d tanks!", int(r.get("capacity", aq.tank_capacity))) if bool(r.get("ok", false)) else str(r.get("reason", "")))
			refresh()
		)
		controls.add_child(up_btn)

	# Live-well crate picker for stocking/swapping
	var live_crates := aq.get_live_crates()
	if not live_crates.is_empty():
		var has_sel := false
		for c: Dictionary in live_crates:
			if int(c.get("id", -1)) == _selected_crate_id:
				has_sel = true
				break
		if not has_sel:
			_selected_crate_id = int(live_crates[0].get("id", -1))
		var pick_lbl := _label(content, 11, true)
		pick_lbl.text = "LIVE-WELL FISH READY TO DISPLAY"
		pick_lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		var picker := OptionButton.new()
		picker.name = "LiveCratePicker"
		picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sel_idx := 0
		for i in range(live_crates.size()):
			var c: Dictionary = live_crates[i]
			var morph := str(c.get("morph", "normal"))
			var mtag := (Loc.f(" (%s)", morph.capitalize())) if morph != "normal" else ""
			picker.add_item(Loc.f("%s%s  x%d", [str(c.get("species_name", "")), mtag, int(c.get("qty", 1))]), int(c.get("id", -1)))
			if int(c.get("id", -1)) == _selected_crate_id:
				sel_idx = i
		picker.selected = sel_idx
		picker.item_selected.connect(func(idx: int) -> void:
			_selected_crate_id = picker.get_item_id(idx)
		)
		content.add_child(picker)
	else:
		var hint := _label(content, 11, false, true)
		hint.text = "No live fish in Cold Store. Install the Live Well boat part so catches arrive alive for the tanks."
		hint.add_theme_color_override("font_color", HarborHUD.INK_MUTED)

	_hairline(content)

	# Tank slots list
	for i in range(aq.tank_capacity):
		var tank: Dictionary = aq.tanks[i]
		_build_tank_card(i, tank, not live_crates.is_empty())


func _build_tank_card(idx: int, tank: Dictionary, has_live: bool) -> void:
	var card := PanelContainer.new()
	card.name = "TankSlot_%d" % idx
	var sb := StyleBoxFlat.new()
	sb.bg_color = TINT_BG if tank.is_empty() else Color(0.985, 0.968, 0.928)
	sb.border_color = RULE_COLOR
	sb.set_border_width_all(1)
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	card.add_theme_stylebox_override("panel", sb)
	content.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)

	if tank.is_empty():
		var empty_ic := TextureRect.new()
		empty_ic.texture = HudIcons.get_icon("aquarium", HarborHUD.INK_MUTED)
		empty_ic.custom_minimum_size = Vector2(36, 36)
		empty_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		empty_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(empty_ic)
		var empty_info := VBoxContainer.new()
		empty_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(empty_info)
		_label(empty_info, 13, true).text = Loc.f("Tank %d", (idx + 1))
		var el := _label(empty_info, 11, false)
		el.text = "Empty display tank"
		el.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		var stock_btn := Button.new()
		stock_btn.name = "StockTankBtn_%d" % idx
		stock_btn.text = "Fill"
		stock_btn.disabled = not has_live or _selected_crate_id < 0
		stock_btn.tooltip_text = "Place selected live fish in this tank" if has_live else "Need a live fish from the Live Well"
		stock_btn.pressed.connect(func() -> void:
			var r := sim.aquarium.stock_tank(idx, _selected_crate_id)
			if hud != null:
				hud.show_toast(Loc.f("Stocked Tank %d!", (idx + 1)) if bool(r.get("ok", false)) else str(r.get("reason", "")))
			refresh()
		)
		row.add_child(stock_btn)
		return

	var sp_id := str(tank.get("species_id", ""))
	var sp := sim.species_db.get_by_id(sp_id)
	var sprite_tex := _fish_card_texture(sp, str(tank.get("morph", "normal")))
	var pic := TextureRect.new()
	pic.texture = sprite_tex if sprite_tex != null else HudIcons.get_icon("fish")
	pic.custom_minimum_size = Vector2(44, 44)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(pic)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	info.add_child(head)
	var nl := _label(head, 13, true)
	nl.text = str(tank.get("species_name", sp_id))
	var morph := str(tank.get("morph", "normal"))
	if morph != "normal" and morph != "":
		var mc: Color = MORPH_COLORS.get(morph, HudIcons.TEAL)
		var m_lbl := _label(head, 10, true)
		m_lbl.text = morph.capitalize()
		m_lbl.add_theme_color_override("font_color", mc)
	var wt := _label(head, 11, false)
	wt.text = Loc.f("%.2f kg", float(tank.get("weight_kg", 0.0)))
	wt.add_theme_color_override("font_color", HarborHUD.INK_MUTED)

	var fresh := sim.aquarium.fish_freshness(tank)
	var fresh_pct := int(round(fresh * 100.0))
	var fresh_row := HBoxContainer.new()
	fresh_row.add_theme_constant_override("separation", 6)
	info.add_child(fresh_row)
	var fl := _label(fresh_row, 10, false)
	fl.text = Loc.f("Appeal %d%%", fresh_pct) if fresh < 0.99 else "Fresh display"
	fl.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN if fresh >= 0.85 else (HudIcons.GOLD if fresh >= 0.65 else HarborHUD.ACCENT_ORANGE_HOVER))
	var bar := ProgressBar.new()
	bar.max_value = 100.0
	bar.value = float(fresh_pct)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(72, 7)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.84, 0.79, 0.70)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = HarborHUD.GOOD_GREEN if fresh >= 0.85 else (HudIcons.GOLD if fresh >= 0.65 else HarborHUD.ACCENT_ORANGE_HOVER)
	fg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	fresh_row.add_child(bar)

	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 4)
	row.add_child(actions)
	if has_live:
		var swap_btn := Button.new()
		swap_btn.text = "Swap"
		swap_btn.custom_minimum_size = Vector2(58, 24)
		swap_btn.add_theme_font_size_override("font_size", 11)
		swap_btn.tooltip_text = "Swap in a fresh fish to cure visitor boredom"
		swap_btn.name = "SwapTankBtn_%d" % idx
		swap_btn.pressed.connect(_ask_swap.bind(idx, tank))
		actions.add_child(swap_btn)
	var rel_btn := Button.new()
	rel_btn.text = "Release"
	rel_btn.custom_minimum_size = Vector2(58, 24)
	rel_btn.add_theme_font_size_override("font_size", 11)
	rel_btn.tooltip_text = "Release fish to free this tank"
	rel_btn.pressed.connect(func() -> void:
		sim.aquarium.release_tank(idx)
		refresh()
	)
	actions.add_child(rel_btn)


func _ask_swap(idx: int, tank: Dictionary) -> void:
	var crate_id := _selected_crate_id
	var crate := {}
	for c in sim.cold_store:
		if int(c.get("id", -1)) == crate_id:
			crate = c
	hud.get_modal().show_tank_swap(tank, crate, func() -> void:
		var r := sim.aquarium.stock_tank(idx, crate_id)
		hud.show_toast(Loc.f("Swapped Tank %d display!", (idx + 1)) if bool(r.get("ok", false)) else str(r.get("reason", "")))
		refresh()
	)


func _build_trophies_tab() -> void:
	var trophies := sim.aquarium.trophies
	if trophies.is_empty():
		var empty := _label(content, 12, false, true)
		empty.text = "The trophy wall is waiting for your first legendary catch. Mounted trophies boost ticket prices and never bore visitors."
		empty.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		return
	for tr: Dictionary in trophies:
		var sp := sim.species_db.get_by_id(str(tr.get("species_id", "")))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		content.add_child(row)
		var pic := TextureRect.new()
		var tex := _fish_card_texture(sp, str(tr.get("morph", "normal")))
		pic.texture = tex if tex != null else HudIcons.get_icon("trophy")
		pic.custom_minimum_size = Vector2(46, 46)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(pic)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		var hl := _label(col, 14, true)
		hl.text = str(tr.get("species_name", ""))
		hl.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
		var dl := _label(col, 11, false)
		dl.text = Loc.f("%.2f kg  %.1f cm", [float(tr.get("weight_kg", 0.0)), float(tr.get("length_cm", 0.0))])
		dl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		var badge := TextureRect.new()
		badge.texture = HudIcons.get_icon("trophy")
		badge.custom_minimum_size = Vector2(22, 22)
		badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(badge)
		_hairline(content)


func _build_ledger_tab() -> void:
	var aq := sim.aquarium
	var summary := VBoxContainer.new()
	summary.name = "AquariumFinanceSummary"
	summary.add_theme_constant_override("separation", 4)
	content.add_child(summary)
	var fc := aq.forecast_visitors()
	_kv_row(summary, "Projected ticket price", Money.text(float(fc["ticket_price"])))
	_kv_row(summary, "Display appeal score", "%.1f" % float(fc["appeal"]))
	_kv_row(summary, "Total visitors hosted", "%d" % aq.total_visitors)
	_kv_row(summary, "Total ticket income", Money.text(aq.total_income))
	_hairline(content)

	var h := _label(content, 11, true)
	h.text = "RECENT DAILY INCOME"
	h.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	if aq.history.is_empty():
		var empty := _label(content, 12, false, true)
		empty.text = "No ticket sales recorded yet. Stock a tank or mount a trophy and advance a day."
		empty.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		return
	for i in range(aq.history.size() - 1, -1, -1):
		var rec: Dictionary = aq.history[i]
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 6)
		content.add_child(r)
		var d_lbl := _label(r, 11, true)
		d_lbl.text = Loc.f("Day %d (%s)", [int(rec.get("day", 0)), str(rec.get("weather", "Clear"))])
		d_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v_lbl := _label(r, 11, false)
		v_lbl.text = Loc.f("%d visitors", int(rec.get("visitors", 0)))
		v_lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		var m_lbl := _label(r, 12, true)
		m_lbl.text = "+" + Money.text(float(rec.get("income", 0.0)))
		m_lbl.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN)


func _fish_card_texture(sp: Dictionary, morph: String) -> Texture2D:
	if sp.is_empty():
		return null
	var base := str(sp.get("sprite", ""))
	if base == "":
		return null
	if morph != "normal" and morph != "":
		var mpath := base.replace(".png", "_%s.png" % morph)
		if ResourceLoader.exists(mpath):
			return load(mpath) as Texture2D
	if ResourceLoader.exists(base):
		return load(base) as Texture2D
	return null


func _label(parent: Node, font_sz: int, heading: bool, wrap: bool = false) -> Label:
	var l := Label.new()
	if heading:
		l.add_theme_font_override("font", HEADING_FONT)
	l.add_theme_font_size_override("font_size", font_sz)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func _ledger_stat(parent: Node, label_txt: String, val_txt: String) -> void:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 0)
	parent.add_child(vb)
	var v := _label(vb, 14, true)
	v.text = val_txt
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	var l := _label(vb, 10, false)
	l.text = label_txt
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", HarborHUD.INK_MUTED)


func _kv_row(parent: Node, k: String, v: String) -> void:
	var h := HBoxContainer.new()
	parent.add_child(h)
	var kl := _label(h, 12, false)
	kl.text = k
	kl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	_label(h, 12, true).text = v


func _hairline(parent: Node) -> void:
	var r := ColorRect.new()
	r.color = RULE_COLOR
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)


func _vrule(parent: Node) -> void:
	var r := ColorRect.new()
	r.color = RULE_COLOR
	r.custom_minimum_size = Vector2(1, 26)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)


func _tab_underline(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.TRANSPARENT
	sb.border_width_bottom = 2
	sb.border_color = color
	sb.content_margin_left = 4.0
	sb.content_margin_right = 4.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 6.0
	return sb

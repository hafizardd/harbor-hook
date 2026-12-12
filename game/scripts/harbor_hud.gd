class_name HarborHUD
extends Control
## M3 Real Harbor HUD overlay:
## Top-right time controls (Pause/1x/2x/3x/+1d), right-side live summary cards
## (Trip, Cold Store, Market), and slide-out management panels (Plan Trip,
## Market & Sell, Staff, Build & Upgrades).

signal go_fishing_requested
signal festival_fishing_requested
signal day_night_toggled

var sim: HarborSim
var _speed_level: int = 0 # 0=paused, 1=1x, 2=2x, 3=3x
var _day_accum: float = 0.0
var _active_panel: String = ""

var _date_label: Label
var _speed_btns: Array[Button] = []
var _cards_vbox: VBoxContainer
var _trip_card_lbl: Label
var _stock_card_lbl: Label
var _market_card_lbl: Label
var _goals_lbl: Label
var _sheet_panel: PanelContainer
var _sheet_title: Label
var _sheet_content: VBoxContainer
var _modal_panel: PanelContainer
var _modal_title: Label
var _modal_body: Label
var _modal_buttons: VBoxContainer
var _toast_label: Label
var _toast_timer: float = 0.0


func setup(p_sim: HarborSim) -> void:
	sim = p_sim
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_layout()

	sim.day_advanced.connect(func(_i: Dictionary) -> void: refresh())
	sim.trip_updated.connect(func(_t: Dictionary) -> void: refresh())
	sim.catch_landed.connect(func(crates: Array[Dictionary]) -> void:
		show_toast("Landed %d crate(s) in Cold Store!" % crates.size())
		refresh()
	)
	sim.spoil_occurred.connect(func(ev: Array[Dictionary]) -> void:
		if not ev.is_empty():
			show_toast("Spoil clock: %s -> %s" % [ev[0]["species"], ev[0]["to"]])
		refresh()
	)
	sim.sale_completed.connect(func(rep: Dictionary) -> void:
		show_toast("Sold %dx %s for $%.2f (%s)" % [int(rep["qty"]), rep["species_name"], float(rep["net"]), rep["buyer_name"]])
		refresh()
	)
	sim.staff_changed.connect(func(_h: Array[Dictionary]) -> void: refresh())
	sim.upgrades_changed.connect(func() -> void: refresh())
	sim.event_triggered.connect(_on_event_triggered)
	sim.festival_ready.connect(_on_festival_ready)
	sim.year_completed.connect(_on_year_completed)
	refresh()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0 and _toast_label != null:
			_toast_label.visible = false

	if not visible or sim == null or _speed_level <= 0:
		return

	var interval := 3.6 if _speed_level == 1 else (1.8 if _speed_level == 2 else 0.9)
	_day_accum += delta
	if _day_accum >= interval:
		_day_accum = 0.0
		sim.tick_day()


func set_speed(level: int) -> void:
	_speed_level = clampi(level, 0, 3)
	_day_accum = 0.0
	for i in range(_speed_btns.size()):
		_speed_btns[i].button_pressed = (i == _speed_level)


func open_panel(panel_id: String) -> void:
	if panel_id == "fish":
		close_panel()
		go_fishing_requested.emit()
		return
	if _active_panel == panel_id and _sheet_panel.visible:
		close_panel()
		return
	_active_panel = panel_id
	_sheet_panel.visible = true
	_rebuild_panel_content()


func close_panel() -> void:
	_active_panel = ""
	if _sheet_panel != null:
		_sheet_panel.visible = false


func get_active_panel() -> String:
	return _active_panel


func show_toast(msg: String) -> void:
	if _toast_label == null:
		return
	_toast_label.text = msg
	_toast_label.visible = true
	_toast_timer = 3.2


func refresh() -> void:
	if sim == null or _date_label == null:
		return
	_date_label.text = "%s  |  $%.0f  |  %.1f★  |  %d KH" % [
		sim.get_date_string(),
		sim.money,
		sim.reputation,
		sim.know_how,
	]

	if sim.active_trip.is_empty():
		_trip_card_lbl.text = "Active Trip: Idle at berth\nClick Office or Plan Trip to launch."
	else:
		_trip_card_lbl.text = "Active Trip: %s\n%s — %d day(s) left" % [
			str(sim.active_trip["ground_name"]),
			str(sim.active_trip["phase"]).capitalize(),
			int(sim.active_trip["days_remaining"]),
		]

	var gc := {"A": 0, "B": 0, "C": 0, "D": 0}
	for c in sim.cold_store:
		var g := str(c["grade"])
		gc[g] = int(gc.get(g, 0)) + int(c["qty"])
	_stock_card_lbl.text = "Cold Store: %d crates (A:%d B:%d C:%d D:%d)\nSmoking: %d  |  Smoked stock: %d" % [
		sim.cold_store.size(),
		gc["A"], gc["B"], gc["C"], gc["D"],
		sim.processing_batches.size(),
		sim.smoked_stock.size(),
	]

	var m_lines: Array[String] = ["Market & Buyers:"]
	for b in sim.buyers:
		var bid := str(b["id"])
		m_lines.append("  %s: %d%% price" % [b["name"], int(round(sim.get_buyer_saturation_mult(bid) * 100.0))])
	_market_card_lbl.text = "\n".join(m_lines)

	if _goals_lbl != null:
		var g_lines: Array[String] = ["Harbor Goals:"]
		for g in sim.get_goals():
			var mark := "[x]" if bool(g["done"]) else "[ ]"
			g_lines.append("%s %s" % [mark, str(g["label"])])
		_goals_lbl.text = "\n".join(g_lines)

	if _sheet_panel.visible and _active_panel != "":
		_rebuild_panel_content()


func _build_layout() -> void:
	# Top-right time & economy bar
	var top_right := PanelContainer.new()
	top_right.name = "TopRightTimeBar"
	top_right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right.offset_left = -560.0
	top_right.offset_top = 14.0
	top_right.offset_right = -14.0
	top_right.offset_bottom = 66.0
	add_child(top_right)

	var tr_box := HBoxContainer.new()
	tr_box.add_theme_constant_override("separation", 6)
	top_right.add_child(tr_box)

	_date_label = Label.new()
	_date_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr_box.add_child(_date_label)

	_speed_btns.clear()
	for spec in [["||", 0], ["1x", 1], ["2x", 2], ["3x", 3]]:
		var b := Button.new()
		b.text = spec[0]
		b.toggle_mode = true
		b.button_pressed = (spec[1] == 0)
		var lvl: int = spec[1]
		b.pressed.connect(func() -> void: set_speed(lvl))
		tr_box.add_child(b)
		_speed_btns.append(b)

	var step_btn := Button.new()
	step_btn.text = "+1d"
	step_btn.pressed.connect(func() -> void: sim.tick_day())
	tr_box.add_child(step_btn)

	var save_btn := Button.new()
	save_btn.text = "Save"
	save_btn.pressed.connect(func() -> void:
		if sim.save_to_file():
			show_toast("Game saved.")
	)
	tr_box.add_child(save_btn)

	var load_btn := Button.new()
	load_btn.text = "Load"
	load_btn.pressed.connect(func() -> void:
		if sim.load_from_file():
			show_toast("Save loaded (%s)." % sim.get_date_string())
		else:
			show_toast("No save file found yet.")
	)
	tr_box.add_child(load_btn)

	# Right stacked live cards
	_cards_vbox = VBoxContainer.new()
	_cards_vbox.name = "RightCards"
	_cards_vbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_cards_vbox.offset_left = -310.0
	_cards_vbox.offset_top = 76.0
	_cards_vbox.offset_right = -14.0
	_cards_vbox.offset_bottom = 380.0
	_cards_vbox.add_theme_constant_override("separation", 8)
	add_child(_cards_vbox)

	_trip_card_lbl = _add_card("TripCard")
	_stock_card_lbl = _add_card("StockCard")
	_market_card_lbl = _add_card("MarketCard")

	# Management quick-action bar (above bottom camera bar or integrated on left)
	var left_bar := PanelContainer.new()
	left_bar.name = "ManagementBar"
	left_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	left_bar.offset_left = 14.0
	left_bar.offset_top = 122.0
	left_bar.offset_right = 210.0
	left_bar.offset_bottom = 338.0
	add_child(left_bar)

	var lb_vbox := VBoxContainer.new()
	lb_vbox.add_theme_constant_override("separation", 6)
	left_bar.add_child(lb_vbox)

	for btn_spec in [
		["Plan Trip", "trip"],
		["Market & Sell", "market"],
		["Staff Roster", "staff"],
		["Build & Upgrades", "build"],
		["Go Fishing (F)", "fish"],
	]:
		var btn := Button.new()
		btn.text = btn_spec[0]
		var pid: String = btn_spec[1]
		btn.pressed.connect(func() -> void: open_panel(pid))
		lb_vbox.add_child(btn)

	# Slide-out management panel (center-right)
	_sheet_panel = PanelContainer.new()
	_sheet_panel.name = "ManagementSheet"
	_sheet_panel.visible = false
	_sheet_panel.set_anchors_preset(Control.PRESET_CENTER)
	_sheet_panel.offset_left = -250.0
	_sheet_panel.offset_top = -220.0
	_sheet_panel.offset_right = 250.0
	_sheet_panel.offset_bottom = 220.0
	add_child(_sheet_panel)

	var sheet_vbox := VBoxContainer.new()
	sheet_vbox.add_theme_constant_override("separation", 8)
	_sheet_panel.add_child(sheet_vbox)

	var hdr := HBoxContainer.new()
	_sheet_title = Label.new()
	_sheet_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sheet_title.add_theme_font_size_override("font_size", 18)
	hdr.add_child(_sheet_title)
	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.pressed.connect(close_panel)
	hdr.add_child(close_btn)
	sheet_vbox.add_child(hdr)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet_vbox.add_child(scroll)

	_sheet_content = VBoxContainer.new()
	_sheet_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sheet_content.add_theme_constant_override("separation", 8)
	scroll.add_child(_sheet_content)

	# Goals checklist panel (left side below ManagementBar)
	var goals_panel := PanelContainer.new()
	goals_panel.name = "GoalsChecklist"
	goals_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	goals_panel.offset_left = 14.0
	goals_panel.offset_top = 348.0
	goals_panel.offset_right = 248.0
	goals_panel.offset_bottom = 548.0
	add_child(goals_panel)

	_goals_lbl = Label.new()
	_goals_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goals_panel.add_child(_goals_lbl)

	# Modal dialog for Events, Festival, and Year-End Review
	_modal_panel = PanelContainer.new()
	_modal_panel.name = "EventModal"
	_modal_panel.visible = false
	_modal_panel.set_anchors_preset(Control.PRESET_CENTER)
	_modal_panel.offset_left = -240.0
	_modal_panel.offset_top = -170.0
	_modal_panel.offset_right = 240.0
	_modal_panel.offset_bottom = 170.0
	add_child(_modal_panel)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 10)
	_modal_panel.add_child(mv)

	_modal_title = Label.new()
	_modal_title.add_theme_font_size_override("font_size", 20)
	_modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(_modal_title)

	_modal_body = Label.new()
	_modal_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mv.add_child(_modal_body)

	_modal_buttons = VBoxContainer.new()
	_modal_buttons.add_theme_constant_override("separation", 6)
	mv.add_child(_modal_buttons)

	# Transient toast at top-center
	_toast_label = Label.new()
	_toast_label.name = "ToastLabel"
	_toast_label.visible = false
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.offset_left = -220.0
	_toast_label.offset_top = 74.0
	_toast_label.offset_right = 220.0
	_toast_label.offset_bottom = 104.0
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_toast_label)


func _add_card(card_name: String) -> Label:
	var pc := PanelContainer.new()
	pc.name = card_name
	_cards_vbox.add_child(pc)
	var lbl := Label.new()
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pc.add_child(lbl)
	return lbl


func _rebuild_panel_content() -> void:
	for c in _sheet_content.get_children():
		c.queue_free()

	match _active_panel:
		"trip":
			_sheet_title.text = "Plan Boat Trip"
			for g in sim.grounds:
				var gid := str(g["id"])
				var unlocked := sim.is_ground_unlocked(gid)
				var row := HBoxContainer.new()
				var lbl := Label.new()
				lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				lbl.text = "%s (%dd sea, $%d fuel)%s" % [
					g["name"], int(g["sea_days"]), int(g["fuel_cost"]),
					"" if unlocked else " [Need %d KH]" % int(g["unlock_know_how"]),
				]
				row.add_child(lbl)
				var b := Button.new()
				b.text = "Send Crew"
				b.disabled = (not unlocked) or (not sim.active_trip.is_empty())
				b.pressed.connect(func() -> void:
					var res := sim.plan_trip(gid, "", "crew")
					if bool(res.get("ok", false)):
						show_toast("Crew departed for %s!" % g["name"])
						close_panel()
					else:
						show_toast(str(res.get("reason", "Cannot launch")))
				)
				row.add_child(b)
				_sheet_content.add_child(row)

		"market":
			_sheet_title.text = "Cold Store & Market"
			if sim.cold_store.is_empty() and sim.smoked_stock.is_empty():
				var empty := Label.new()
				empty.text = "No stock on hand. Go fishing (F) or send a crew trip!"
				_sheet_content.add_child(empty)
			for crate in sim.cold_store:
				_sheet_content.add_child(_make_sell_row(crate, false))
			for smoked in sim.smoked_stock:
				_sheet_content.add_child(_make_sell_row(smoked, true))

		"staff":
			_sheet_title.text = "Harbor Staff (Crew Skill: %d%%)" % int(round(sim.crew_skill * 100.0))
			var hired_hdr := Label.new()
			hired_hdr.text = "Hired (%d) — Daily Wages: $%.0f/day" % [sim.hired_staff.size(), sim.get_daily_wages()]
			_sheet_content.add_child(hired_hdr)
			for m in sim.hired_staff:
				var ml := Label.new()
				ml.text = "  • %s (%s, %s, $%d/d)" % [m["name"], str(m["role"]).capitalize(), m["trait"], int(m["daily_wage"])]
				_sheet_content.add_child(ml)

			var avail_hdr := Label.new()
			avail_hdr.text = "Available to Hire:"
			_sheet_content.add_child(avail_hdr)
			for cand in sim.get_available_staff():
				var row := HBoxContainer.new()
				var lbl := Label.new()
				lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				lbl.text = "%s — %s (%s, $%d/d)" % [cand["name"], str(cand["role"]).capitalize(), cand["trait"], int(cand["daily_wage"])]
				row.add_child(lbl)
				var hb := Button.new()
				var cid := str(cand["id"])
				hb.text = "Hire ($%d)" % int(cand["hire_cost"])
				hb.disabled = sim.money < float(cand["hire_cost"])
				hb.pressed.connect(func() -> void:
					var r := sim.hire_staff(cid)
					if bool(r.get("ok", false)):
						show_toast("Hired %s!" % cand["name"])
				)
				row.add_child(hb)
				_sheet_content.add_child(row)

		"build":
			_sheet_title.text = "Build & Harbor Upgrades"
			var sm_btn := Button.new()
			sm_btn.text = "Smoker Shed Unlocked" if sim.smoker_unlocked else "Build Smoker Shed ($140)"
			sm_btn.disabled = sim.smoker_unlocked or sim.money < 140.0
			sm_btn.pressed.connect(func() -> void:
				if sim.unlock_smoker():
					show_toast("Built Smoker Shed on the pier!")
			)
			_sheet_content.add_child(sm_btn)

			var cs_btn := Button.new()
			cs_btn.text = "Cold Store Lv.2 (3d/grade)" if sim.cold_store_level >= 2 else "Upgrade Cold Store to Lv.2 ($160)"
			cs_btn.disabled = sim.cold_store_level >= 2 or sim.money < 160.0
			cs_btn.pressed.connect(func() -> void:
				if sim.upgrade_cold_store():
					show_toast("Upgraded Cold Store — fish keeps longer!")
			)
			_sheet_content.add_child(cs_btn)

			var nl_btn := Button.new()
			nl_btn.text = "Net Loft Lv.2 (+Crew Skill)" if sim.net_loft_level >= 2 else "Upgrade Net Loft to Lv.2 ($120)"
			nl_btn.disabled = sim.net_loft_level >= 2 or sim.money < 120.0
			nl_btn.pressed.connect(func() -> void:
				if sim.upgrade_net_loft():
					show_toast("Upgraded Net Loft!")
			)
			_sheet_content.add_child(nl_btn)


func _make_sell_row(item: Dictionary, is_smoked: bool) -> VBoxContainer:
	var box := VBoxContainer.new()
	var lbl := Label.new()
	if is_smoked:
		lbl.text = "[SMOKED] %dx %s (%.1f kg)" % [int(item["qty"]), item["species_name"], float(item["weight_kg"])]
	else:
		lbl.text = "[Grade %s | %dd left] %dx %s" % [item["grade"], int(item["days_until_spoil"]), int(item["qty"]), item["species_name"]]
	box.add_child(lbl)

	var btns := HBoxContainer.new()
	var iid := int(item["id"])
	for b in sim.buyers:
		var bid := str(b["id"])
		var q := sim.quote_sale(iid, bid, is_smoked)
		var btn := Button.new()
		if bool(q.get("ok", false)):
			btn.text = "%s $%.0f" % [bid.capitalize(), float(q["net"])]
			btn.pressed.connect(func() -> void: sim.sell_item(iid, bid, is_smoked))
		else:
			btn.text = "%s (locked)" % bid.capitalize()
			btn.disabled = true
		btns.add_child(btn)

	if not is_smoked and sim.smoker_unlocked:
		var sb := Button.new()
		sb.text = "Smoke ($4)"
		sb.disabled = sim.money < 4.0
		sb.pressed.connect(func() -> void:
			sim.start_smoking(iid)
			refresh()
		)
		btns.add_child(sb)
	box.add_child(btns)
	return box


func show_festival_outcome(outcome: Dictionary) -> void:
	set_speed(0)
	_clear_modal_buttons()
	var won := bool(outcome.get("won", false))
	_modal_title.text = "Harbor Festival — 1st Place!" if won else "Harbor Festival — Rank #%d" % int(outcome.get("rank", 2))
	_modal_body.text = "Your total haul: %.2f kg\nPrize: +$%.0f  |  +%.2f★ Rep  |  +%d KH" % [
		float(outcome.get("player_kg", 0.0)),
		float(outcome.get("prize", 0.0)),
		float(outcome.get("rep_gain", 0.0)),
		int(outcome.get("kh_gain", 0)),
	]
	var ok_btn := Button.new()
	ok_btn.text = "Continue"
	ok_btn.pressed.connect(func() -> void: _modal_panel.visible = false)
	_modal_buttons.add_child(ok_btn)
	_modal_panel.visible = true
	refresh()


func _on_event_triggered(ev: Dictionary) -> void:
	set_speed(0)
	_clear_modal_buttons()
	_modal_title.text = str(ev.get("title", "Harbor Event"))
	_modal_body.text = str(ev.get("description", ""))
	var choices: Array = ev.get("choices", [])
	for i in range(choices.size()):
		var c: Dictionary = choices[i]
		var btn := Button.new()
		btn.text = str(c.get("label", "Option %d" % (i + 1)))
		var idx := i
		btn.pressed.connect(func() -> void:
			var r := sim.resolve_event(idx)
			_modal_panel.visible = false
			if bool(r.get("ok", false)):
				show_toast("%s: %s" % [r["title"], r["choice_label"]])
			refresh()
		)
		_modal_buttons.add_child(btn)
	_modal_panel.visible = true


func _on_festival_ready(rivals: Array[Dictionary]) -> void:
	set_speed(0)
	_clear_modal_buttons()
	_modal_title.text = "Yearly Harbor Festival!"
	var lines: Array[String] = ["Autumn Day 15 Fishing Contest (45 s). Beat the rivals to win $120 + Harbor Cup:"]
	for rv in rivals:
		lines.append("  • %s: %.1f kg" % [rv["name"], float(rv["weight_kg"])])
	_modal_body.text = "\n".join(lines)

	var enter_btn := Button.new()
	enter_btn.text = "Enter 45s Fishing Contest"
	enter_btn.pressed.connect(func() -> void:
		_modal_panel.visible = false
		festival_fishing_requested.emit()
	)
	_modal_buttons.add_child(enter_btn)

	var skip_btn := Button.new()
	skip_btn.text = "Skip This Year"
	skip_btn.pressed.connect(func() -> void: _modal_panel.visible = false)
	_modal_buttons.add_child(skip_btn)
	_modal_panel.visible = true


func _on_year_completed(summary: Dictionary) -> void:
	set_speed(0)
	_clear_modal_buttons()
	_modal_title.text = "Year %d Complete!" % int(summary.get("year", 1))
	_modal_body.text = "Cash: $%.2f  |  Reputation: %.2f★  |  Know-how: %d\nSales completed: %d  |  Species discovered: %d/6  |  Festival wins: %d" % [
		float(summary.get("money", 0.0)),
		float(summary.get("reputation", 0.0)),
		int(summary.get("know_how", 0)),
		int(summary.get("sales_count", 0)),
		int(summary.get("discovered_species", 0)),
		int(summary.get("festival_wins", 0)),
	]
	var ok_btn := Button.new()
	ok_btn.text = "Start Year %d" % (int(summary.get("year", 1)) + 1)
	ok_btn.pressed.connect(func() -> void: _modal_panel.visible = false)
	_modal_buttons.add_child(ok_btn)
	_modal_panel.visible = true


func _clear_modal_buttons() -> void:
	for c in _modal_buttons.get_children():
		c.queue_free()

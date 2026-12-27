class_name BranchPanel
extends HudPanel
## Harbors & Freight (M16, key B): switch between harbors, charter new ones,
## appoint a harbor manager and set standing rules (#95), load Juno's ferry
## (#94) and read the weekly branch reports.

const INK := Color(0.11, 0.17, 0.19)
const PLATE_BG := Color(0.97, 0.95, 0.91, 1.0)
const PLATE_BORDER := Color(0.80, 0.70, 0.55)
const GRADE_COLORS: Dictionary = MarketPanel.GRADE_COLORS
const SMOKED_COLOR := Color(0.62, 0.35, 0.22)
const ACTION_NAMES := {"sell": "Sell here", "smoke": "Smoke", "ship": "Ship to Skarra", "hold": "Keep"}
const CASH_STEP: float = 100.0
const PRESETS: Array[Dictionary] = [
	{"id": "sell", "name": "Sell all", "tip": "Sell every grade to the best buyer here.", "grades": {"A": "sell", "B": "sell", "C": "sell", "D": "sell"}, "smoked": "sell"},
	{"id": "smoke", "name": "Smoke C and D", "tip": "Sell A and B fresh, smoke C and D, then sell the smoked fish.", "grades": {"A": "sell", "B": "sell", "C": "smoke", "D": "smoke"}, "smoked": "sell"},
	{"id": "ship", "name": "Best to Skarra", "tip": "Send grade A and smoked fish home by ferry, sell the rest here.", "grades": {"A": "ship", "B": "sell", "C": "sell", "D": "sell"}, "smoked": "ship"},
]

var _tab: String = "harbor" # "harbor" | "freight" | "reports"
var _dest: String = ""
var _picked: Dictionary = {} # crate id -> true
var _picked_smoked: Dictionary = {}
var _picked_crew: Dictionary = {} # staff id -> true


func _init() -> void:
	panel_id = "branch"


func get_title() -> String:
	return "Harbors & Freight"


func set_tab(tab_id: String) -> void:
	_tab = tab_id
	refresh()


func _state_signature() -> String:
	if sim == null:
		return ""
	var h := sim.view_harbor()
	var parts := PackedStringArray([
		h.id, _tab, _dest, "%.2f" % sim.money, "%.2f" % sim.reputation,
		str(sim.calendar.total_days), str(sim.get_harbors().size()),
		h.manager_id, str(h.rules), str(h.log_lines), str(h.reports),
		str(sim.freight.shipments), str(h.inventory.to_dict()), str(h.crew.to_dict()),
		str(_picked), str(_picked_smoked), str(_picked_crew),
		str(sim.unlocks.to_dict()), panel_colorblind(), panel_locale(),
	])
	for other in sim.get_harbors():
		parts.append("%s:%s:%s:%d" % [other.id, other.name, other.manager_id, other.reports.size()])
	return "|".join(parts)


func _build(_box: VBoxContainer) -> void:
	var h := sim.view_harbor()
	_build_harbor_row()
	_build_tabs(h)
	match _tab:
		"freight":
			_build_freight(h)
		"reports":
			_build_reports(h)
		_:
			if h.is_home():
				_build_home()
			else:
				_build_manager(h)
				_build_rules(h)
				_build_log(h)


# --- Harbor switcher and tabs ---

func _build_harbor_row() -> void:
	var row := HBoxContainer.new()
	row.name = "HarborRow"
	row.add_theme_constant_override("separation", 6)
	content.add_child(row)
	var here := sim.view_harbor().id
	for h in sim.get_harbors():
		var hid := h.id
		var b := Button.new()
		b.name = "HarborButton_%s" % hid
		b.text = h.name
		b.icon = HudIcons.get_icon("pin" if hid == here else "boat")
		b.add_theme_constant_override("icon_max_width", 14)
		b.toggle_mode = true
		b.button_pressed = hid == here
		b.disabled = hid == here
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = "You are here" if hid == here else Loc.f("Sail to %s (V for the next harbor)", h.name)
		if hid == here:
			# "You are here" is a state, not a dead button.
			var st := _flat(Color(1.0, 0.97, 0.90), 7, 6.0, 5.0)
			st.border_color = HarborHUD.ACCENT_ORANGE
			st.set_border_width_all(2)
			b.add_theme_stylebox_override("disabled", st)
			b.add_theme_color_override("font_disabled_color", HudIcons.INK)
			b.add_theme_color_override("icon_disabled_color", Color.WHITE)
		b.pressed.connect(func() -> void: hud.sail_requested.emit(hid))
		row.add_child(b)


func _build_tabs(h: SimHarbor) -> void:
	var wrap := PanelContainer.new()
	var sb := _flat(Color(0.925, 0.890, 0.820), 9, 3.0, 3.0)
	wrap.add_theme_stylebox_override("panel", sb)
	content.add_child(wrap)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 3)
	wrap.add_child(tabs)
	for spec: Array in [["harbor", "Overview" if h.is_home() else "Manager"], ["freight", "Freight"], ["reports", "Reports"]]:
		var tid := str(spec[0])
		var active := _tab == tid
		var b := Button.new()
		b.name = "BranchTab_%s" % tid
		b.text = str(spec[1])
		b.toggle_mode = true
		b.button_pressed = active
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 28)
		b.add_theme_font_override("font", HEADING_FONT)
		b.add_theme_font_size_override("font_size", 12)
		var st := _flat(Color(1.0, 0.99, 0.96) if active else Color(0, 0, 0, 0), 7, 6.0, 3.0)
		if active:
			st.border_color = Color(0.82, 0.74, 0.62)
			st.set_border_width_all(1)
			st.border_width_bottom = 2
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(state, st)
		for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, HarborHUD.ACCENT_ORANGE if active else HarborHUD.INK_MUTED)
		b.pressed.connect(func() -> void: set_tab(tid))
		tabs.add_child(b)


# --- Home overview: branches and charters ---

func _build_home() -> void:
	if sim.branches.harbors.is_empty():
		_text(content, "Branch harbors run beside Skarra with their own crew, boats and cold store. The money and the reputation are shared.", 12, HarborHUD.INK_MUTED, false, true)
	for def in sim.branches.defs:
		var bid := str(def["id"])
		var col := _card("BranchCard_%s" % bid)
		var head := _row(col, 6)
		_icon(head, "harbor", 20)
		var titles := VBoxContainer.new()
		titles.add_theme_constant_override("separation", 0)
		titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(titles)
		_text(titles, str(def["name"]), 16, HarborHUD.ACCENT_ORANGE, true)
		_text(titles, str(def["tagline"]), 11, HarborHUD.INK_MUTED)
		var h := sim.get_harbor(bid)
		if h != null:
			_build_open_branch(col, head, h)
		else:
			_build_charter(col, head, def)


func _build_open_branch(col: VBoxContainer, head: HBoxContainer, h: SimHarbor) -> void:
	var sail := _button("Sail there", func() -> void: hud.sail_requested.emit(h.id), Loc.f("Switch to %s (V)", h.name))
	sail.name = "SailTo_%s" % h.id
	head.add_child(sail)
	var net := SimHarbor.ledger_net(h.week)
	_tiles(col, [
		["This week", _signed(net), HarborHUD.GOOD_GREEN if net >= 0.0 else HudIcons.RED],
		["In stock", Loc.f("%d fish", h.fish_in_stock()), INK],
		["Boats", Loc.f("%d/%d out", [h.fleet.trips.size(), h.fleet.boats.size()]), INK],
		["Crew", str(h.crew.hired_staff.size()), INK],
	])
	var mgr := sim.branches.get_manager(h)
	if mgr.is_empty():
		_text(col, "No manager: nobody sells or sails while you are away.", 12, HarborHUD.ACCENT_ORANGE_HOVER, false, true)
	else:
		_text(col, Loc.f("%s runs the office.", str(mgr["name"])), 12, HarborHUD.GOOD_GREEN)


func _build_charter(col: VBoxContainer, head: HBoxContainer, def: Dictionary) -> void:
	var bid := str(def["id"])
	var info := sim.branches.charter_info(bid)
	_text(col, str(def["description"]), 12, HarborHUD.INK_MUTED, false, true)
	for reason: Variant in info["reasons"]:
		var row := _row(col, 5)
		_icon(row, "lock", 13, HarborHUD.INK_MUTED)
		_text(row, str(reason), 12, HarborHUD.INK_MUTED, false, true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if bool(info["buyable"]):
		head.add_child(make_charter_button(hud, sim, bid))


## Shared with the sea chart's port card.
static func make_charter_button(p_hud: HarborHUD, p_sim: HarborSim, branch_id: String) -> Button:
	var info := p_sim.branches.charter_info(branch_id)
	var branch_name := str(p_sim.branches.get_def(branch_id)["name"])
	var b := Button.new()
	b.name = "Charter_%s" % branch_id
	b.text = Loc.f("Open ($%d)", int(info["cost"]))
	b.disabled = not bool(info["ok"])
	b.tooltip_text = Loc.f("Open %s as a branch harbor", branch_name) if bool(info["ok"]) else str((info["reasons"] as Array)[0])
	b.pressed.connect(func() -> void:
		var res := p_sim.branches.buy_charter(branch_id)
		if not bool(res["ok"]):
			p_hud.show_toast(str(res["reason"]))
	)
	return b


# --- Manager ---

func _build_manager(h: SimHarbor) -> void:
	add_section("Harbor manager")
	var mgr := sim.branches.get_manager(h)
	if not mgr.is_empty():
		var row := _row(_card("ManagerCard"), 10)
		_portrait(row, mgr, 48)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		col.add_theme_constant_override("separation", 1)
		row.add_child(col)
		_text(col, Loc.f("%s, Clerk Lv.%d", [str(mgr["name"]), int(mgr["level"])]), 14, INK, true)
		var perk := Loc.f("Harbor Manager perk: sales +%d%%, freight -%d%%.", [
			int(round(SimBranches.MANAGER_SALE_BONUS * 100.0)), int(round(SimFreight.MANAGER_DISCOUNT * 100.0))])
		_text(col, perk if sim.branches.has_qualified_manager(h) else "Follows your rules every day, home or away.", 11, HarborHUD.INK_MUTED, false, true)
		var off := _button("Relieve", func() -> void: sim.branches.dismiss_manager(h.id), "Take them out of the office")
		off.name = "DismissManager"
		row.add_child(off)
		return

	var candidates := sim.branches.manager_candidates(h)
	var card := _card("ManagerCard")
	if candidates.is_empty():
		_text(card, "The desk is empty", 14, INK, true)
		_text(card, Loc.f("A Clerk of level %d or higher can run this harbor by your rules. Hire one here, or send one from another harbor on the ferry.", SimBranches.MANAGER_MIN_LEVEL), 12, HarborHUD.INK_MUTED, false, true)
		var hire := _button("Open the hiring board", func() -> void:
			hud.open_panel("staff")
			(hud.get_panel("staff") as CrewPanel).set_tab("hire"), "Crew: this week's candidates")
		hire.name = "OpenHiringBoard"
		card.add_child(hire)
		return
	for m in candidates:
		var sid := str(m["id"])
		var row := _row(card, 10)
		_portrait(row, m, 40)
		var name_lbl := _text(row, Loc.f("%s, Clerk Lv.%d", [str(m["name"]), int(m["level"])]), 13, INK, true)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var b := _button("Appoint", func() -> void:
			var res := sim.branches.appoint_manager(h.id, sid)
			hud.show_toast(Loc.f("%s now runs %s.", [str(m["name"]), h.name]) if bool(res["ok"]) else str(res["reason"])), "Give them the office and your standing rules")
		b.name = "AppointManager_%s" % sid
		HarborHUD.style_primary(b)
		row.add_child(b)


# --- Standing rules ---

func _build_rules(h: SimHarbor) -> void:
	add_section("Standing rules")
	var presets := _row(content, 6)
	for p in PRESETS:
		var b := _button(str(p["name"]), func() -> void: _apply_preset(h, p), str(p["tip"]))
		b.name = "Preset_%s" % str(p["id"])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		presets.add_child(b)
	var card := _card("RulesCard")
	var grades: Dictionary = h.rules["grades"]
	for g in SimHarbor.GRADES:
		_rule_row(card, h, g, Loc.f("Grade %s", g), GRADE_COLORS[g], grades[g], ["sell", "smoke", "ship", "hold"])
	_rule_row(card, h, "smoked", "Smoked", SMOKED_COLOR, h.rules["smoked"], ["sell", "ship", "hold"])
	if not h.layout.smoker_unlocked and str(grades).contains("smoke"):
		_text(card, "There is no smoker here yet. Build one on the free plot (H).", 12, HarborHUD.ACCENT_ORANGE_HOVER, false, true)
	_text(card, "A crate on its last day is always sold, whatever the rule says.", 11, HarborHUD.INK_MUTED, false, true)

	var ops := _card("OpsCard")
	var sail_row := _row(ops, 8)
	_toggle(sail_row, "KeepSailing", "Keep boats sailing", bool(h.rules["keep_sailing"]), func(on: bool) -> void: _set_rule(h, "keep_sailing", on))
	var ground := OptionButton.new()
	ground.name = "RuleGround"
	ground.tooltip_text = "Where the manager sends idle boats"
	ground.custom_minimum_size = Vector2(170, 0)
	ground.fit_to_longest_item = false
	var ids: Array[String] = ["best"]
	ground.add_item("Healthiest ground")
	for g in h.fleet.available_grounds():
		if h.fleet.is_ground_unlocked(str(g["id"])):
			ids.append(str(g["id"]))
			ground.add_item(str(g["name"]))
	ground.select(maxi(0, ids.find(str(h.rules["ground"]))))
	ground.item_selected.connect(func(i: int) -> void: _set_rule(h, "ground", ids[i]))
	sail_row.add_child(ground)
	_toggle(_row(ops, 8), "AutoRepair", Loc.f("Repair hulls below %d%%", int(SimBranches.REPAIR_BELOW)), bool(h.rules["auto_repair"]), func(on: bool) -> void: _set_rule(h, "auto_repair", on))
	var cash := _row(ops, 6)
	var cash_lbl := _text(cash, "Always keep in the till", 13, INK)
	cash_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cash_lbl.tooltip_text = "The manager stops spending on trips, repairs and freight below this."
	cash_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	var floor_now := float(h.rules["cash_floor"])
	var less := _button("-$100", func() -> void: _set_rule(h, "cash_floor", maxf(0.0, floor_now - CASH_STEP)), "Let the manager spend more")
	less.name = "CashFloorLess"
	less.disabled = floor_now <= 0.0
	cash.add_child(less)
	var amount := _text(cash, Money.text(floor_now), 14, INK, true)
	amount.name = "CashFloor"
	amount.custom_minimum_size = Vector2(54, 0)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var more := _button("+$100", func() -> void: _set_rule(h, "cash_floor", floor_now + CASH_STEP), "Keep more cash safe")
	more.name = "CashFloorMore"
	cash.add_child(more)


func _rule_row(parent: Node, h: SimHarbor, grade: String, title: String, color: Color, rule: Dictionary, actions: Array) -> void:
	var row := _row(parent, 6)
	var tag := _badge(row, title, color)
	tag.custom_minimum_size = Vector2(68, 0)
	var act := OptionButton.new()
	act.name = "RuleAction_%s" % grade
	act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act.fit_to_longest_item = false
	act.tooltip_text = Loc.f("What happens to %s fish", title.to_lower())
	for a: String in actions:
		act.add_item(str(ACTION_NAMES[a]))
	act.select(maxi(0, actions.find(str(rule["action"]))))
	act.item_selected.connect(func(i: int) -> void: sim.branches.set_grade_rule(h.id, grade, str(actions[i]), str(rule["buyer"])))
	row.add_child(act)
	var buyer := OptionButton.new()
	buyer.name = "RuleBuyer_%s" % grade
	buyer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buyer.fit_to_longest_item = false
	buyer.clip_text = true
	buyer.disabled = str(rule["action"]) != "sell"
	buyer.tooltip_text = "Who buys them"
	var ids: Array[String] = ["best"]
	buyer.add_item("Best price")
	for b in sim.market.buyers_at(h.id):
		ids.append(str(b["id"]))
		buyer.add_item(str(b["name"]))
	buyer.select(maxi(0, ids.find(str(rule["buyer"]))))
	buyer.item_selected.connect(func(i: int) -> void: sim.branches.set_grade_rule(h.id, grade, "sell", ids[i]))
	row.add_child(buyer)


func _apply_preset(h: SimHarbor, preset: Dictionary) -> void:
	var next := h.rules.duplicate(true)
	for g in SimHarbor.GRADES:
		next["grades"][g] = {"action": str(preset["grades"][g]), "buyer": "best"}
	next["smoked"] = {"action": str(preset["smoked"]), "buyer": "best"}
	sim.branches.set_rules(h.id, next)


func _set_rule(h: SimHarbor, key: String, value: Variant) -> void:
	var next := h.rules.duplicate(true)
	next[key] = value
	sim.branches.set_rules(h.id, next)


func _build_log(h: SimHarbor) -> void:
	if h.log_lines.is_empty():
		return
	add_section("Office log, today")
	var card := _card("ManagerLog")
	for line in h.log_lines:
		var row := _row(card, 5)
		_icon(row, "check", 12)
		_text(row, line, 12, INK, false, true).size_flags_horizontal = Control.SIZE_EXPAND_FILL


# --- Freight ---

func _build_freight(h: SimHarbor) -> void:
	var dests := sim.freight.destinations(h.id)
	if dests.is_empty():
		_text(content, "The ferry sails between harbors you own. Open a branch harbor first.", 12, HarborHUD.INK_MUTED, false, true)
		return
	_drop_stale_picks(h)
	if sim.get_harbor(_dest) == null or _dest == h.id:
		_dest = dests[0].id
	var to := sim.get_harbor(_dest)
	var route := sim.freight.quote(h.id, _dest, 0)

	add_section("Load the ferry")
	if dests.size() > 1:
		var drow := _row(content, 6)
		for d in dests:
			var b := _button(Loc.f("To %s", d.name), func() -> void:
				_dest = d.id
				refresh())
			b.name = "FreightTo_%s" % d.id
			b.toggle_mode = true
			b.button_pressed = d.id == _dest
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			drow.add_child(b)
	_tiles(content, [
		["To", to.name, INK],
		["Crossing", Loc.f("%d day%s", [int(route["days"]), "" if int(route["days"]) == 1 else "s"]), INK],
		["Per crate", Money.text(float(route["crate_cost"])), INK],
		["Per crew", Money.text(float(route["crew_fare"])), INK],
	])
	if float(route["discount"]) > 0.0:
		_text(content, Loc.f("Friends on board: %d%% off every crossing.", int(round(float(route["discount"]) * 100.0))), 11, HarborHUD.GOOD_GREEN)

	var stock: Array[Dictionary] = []
	stock.append_array(sim.cold_store)
	if stock.is_empty() and sim.smoked_stock.is_empty() and sim.hired_staff.is_empty():
		_text(content, "Nothing to load: the cold store is empty and there is no crew here.", 12, HarborHUD.INK_MUTED, false, true)
	else:
		_build_quick_picks()
		_build_load_list(h)
		_build_manifest(h, to)
	_build_shipments()


func _drop_stale_picks(h: SimHarbor) -> void:
	for pair: Array in [[_picked, h.inventory.cold_store], [_picked_smoked, h.inventory.smoked_stock]]:
		var picks: Dictionary = pair[0]
		for cid: Variant in picks.keys():
			if SimInventory.find_item_index(pair[1], int(cid)) < 0:
				picks.erase(cid)
	for sid: Variant in _picked_crew.keys():
		if h.crew.get_member(str(sid)).is_empty() or h.crew.is_at_sea(str(sid)) or h.crew.is_training(str(sid)):
			_picked_crew.erase(sid)


func _build_quick_picks() -> void:
	var counts := {}
	for c in sim.cold_store:
		counts[str(c["grade"])] = int(counts.get(str(c["grade"]), 0)) + 1
	var row := _row(content, 5)
	for g in SimHarbor.GRADES:
		if not counts.has(g):
			continue
		var b := _button(Loc.f("All %s (%d)", [g, int(counts[g])]), func() -> void:
			for c in sim.cold_store:
				if str(c["grade"]) == g:
					_picked[int(c["id"])] = true
			refresh(), Loc.f("Load every grade %s crate", g))
		b.name = "PickGrade_%s" % g
		row.add_child(b)
	if not sim.smoked_stock.is_empty():
		var s := _button(Loc.f("Smoked (%d)", sim.smoked_stock.size()), func() -> void:
			for c in sim.smoked_stock:
				_picked_smoked[int(c["id"])] = true
			refresh(), "Load all smoked fish")
		s.name = "PickSmoked"
		row.add_child(s)
	if _picked.size() + _picked_smoked.size() + _picked_crew.size() > 0:
		var clear := _button("Unload", func() -> void:
			_picked.clear()
			_picked_smoked.clear()
			_picked_crew.clear()
			refresh(), "Unload everything")
		clear.name = "PickClear"
		row.add_child(clear)


func _build_load_list(h: SimHarbor) -> void:
	var card := _card("FreightList")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 2)
	card.add_child(grid)
	for c in sim.cold_store:
		var name_txt := Loc.f("%d %s, %dd", [int(c["qty"]), str(c["species_name"]), int(c["days_until_spoil"])])
		_pick_box(grid, "PickCrate_%d" % int(c["id"]), name_txt, str(c["grade"]), GRADE_COLORS.get(str(c["grade"]), HudIcons.TEAL), _picked, int(c["id"]))
	for c in sim.smoked_stock:
		_pick_box(grid, "PickSmoked_%d" % int(c["id"]), Loc.f("%d %s", [int(c["qty"]), str(c["species_name"])]), "S", SMOKED_COLOR, _picked_smoked, int(c["id"]))
	for m in h.crew.hired_staff:
		var sid := str(m["id"])
		if h.crew.is_at_sea(sid) or h.crew.is_training(sid):
			continue
		_pick_box(grid, "PickCrew_%s" % sid, Loc.f("%s, %s Lv.%d", [str(m["name"]).split(" ")[0], str(m["role"]).capitalize(), int(m["level"])]), "", HudIcons.TEAL, _picked_crew, sid)


func _pick_box(grid: GridContainer, node_name: String, text: String, tag: String, color: Color, picks: Dictionary, key: Variant) -> void:
	var row := _row(grid, 4)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cb := CheckBox.new()
	cb.name = node_name
	cb.button_pressed = picks.has(key)
	cb.text = text
	cb.clip_text = true
	cb.tooltip_text = text
	cb.add_theme_font_size_override("font_size", 12)
	_soft_check(cb)
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cb.toggled.connect(func(on: bool) -> void:
		if on:
			picks[key] = true
		else:
			picks.erase(key)
		refresh())
	if tag != "":
		_badge(row, tag, color)
	else:
		_icon(row, "staff", 14)
	row.add_child(cb)


func _build_manifest(h: SimHarbor, to: SimHarbor) -> void:
	var boxes := _picked.size() + _picked_smoked.size()
	var q := sim.freight.quote(h.id, _dest, boxes, _picked_crew.size())
	var parts: Array[String] = []
	if boxes > 0:
		parts.append(Loc.f("%d crate%s", [boxes, "" if boxes == 1 else "s"]))
	if not _picked_crew.is_empty():
		parts.append(Loc.f("%d crew", _picked_crew.size()))
	if not _picked.is_empty():
		_text(content, Loc.f("Arrives as: %s.", arrival_text(h, int(q["days"]))), 12, HarborHUD.INK_MUTED, false, true).name = "ArrivalForecast"
	var send := _button(Loc.f("Send %s to %s ($%.0f)", [Loc.join(" and ", parts), to.name, float(q["cost"])]) if bool(q["ok"]) else "Pick crates or crew to send", func() -> void: _send(h))
	send.name = "SendFreight"
	send.disabled = not bool(q["ok"]) or sim.money < float(q["cost"])
	send.tooltip_text = "Loads onto today's ferry" if not send.disabled else (str(q["reason"]) if not bool(q["ok"]) else Loc.f("Need $%.0f for the ferry.", float(q["cost"])))
	if not send.disabled:
		HarborHUD.style_primary(send)
	content.add_child(send)


## Grades the picked crates will have on arrival, e.g. "3 A, 1 B, 2 spoiled".
func arrival_text(h: SimHarbor, days: int) -> String:
	var load_out: Array[Dictionary] = []
	for c in h.inventory.cold_store:
		if _picked.has(int(c["id"])):
			load_out.append(c.duplicate())
	var total := load_out.size()
	for _i in days:
		load_out = SimInventory.age_crates(load_out, 1, SimFreight.HOLD_SPOIL_DAYS)["kept"]
	var bits: Array[String] = []
	for g in SimHarbor.GRADES:
		var n := load_out.filter(func(c: Dictionary) -> bool: return str(c["grade"]) == g).size()
		if n > 0:
			bits.append(Loc.f("%d %s", [n, g]))
	if load_out.size() < total:
		bits.append(Loc.f("%d spoiled", (total - load_out.size())))
	return Loc.join(", ", bits)


func _send(h: SimHarbor) -> void:
	var res := sim.freight.ship(h.id, _dest, _picked.keys(), _picked_smoked.keys(), _picked_crew.keys())
	if not bool(res["ok"]):
		hud.show_toast(str(res["reason"]))
		return
	_picked.clear()
	_picked_smoked.clear()
	_picked_crew.clear()
	hud.show_toast(Loc.f("The ferry sails for %s: %d day%s.", [sim.get_harbor(_dest).name, int(res["days"]), "" if int(res["days"]) == 1 else "s"]))
	refresh()


func _build_shipments() -> void:
	if sim.freight.shipments.is_empty():
		return
	add_section("On the water")
	for sh in sim.freight.shipments:
		var card := _card("Shipment_%d" % int(sh["id"]))
		var head := _row(card, 6)
		_icon(head, "boat", 16)
		_text(head, Loc.f("%s to %s", [sim.get_harbor(str(sh["from"])).name, sim.get_harbor(str(sh["to"])).name]), 13, INK, true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_text(head, Loc.f("%d day%s left", [int(sh["days_left"]), "" if int(sh["days_left"]) == 1 else "s"]), 12, HarborHUD.ACCENT_ORANGE, true)
		card.add_child(_bar(float(int(sh["days_total"]) - int(sh["days_left"])) + 0.35, float(sh["days_total"]), HudIcons.TEAL))
		_text(card, describe_load(sh), 11, HarborHUD.INK_MUTED, false, true)


static func describe_load(sh: Dictionary) -> String:
	var bits: Array[String] = []
	var crates := (sh["crates"] as Array).size()
	var smoked := (sh["smoked"] as Array).size()
	if crates > 0:
		bits.append(Loc.f("%d crate%s", [crates, "" if crates == 1 else "s"]))
	if smoked > 0:
		bits.append(Loc.f("%d smoked", smoked))
	for m: Dictionary in sh["staff"]:
		bits.append(str(m["name"]))
	if int(sh["spoiled"]) > 0:
		bits.append(Loc.f("%d fish spoiled on board", int(sh["spoiled"])))
	return Loc.join(", ", bits) if not bits.is_empty() else "Empty hold"


# --- Reports ---

func _build_reports(h: SimHarbor) -> void:
	var shown: Array[SimHarbor] = []
	if h.is_home():
		for other in sim.get_harbors():
			if not other.is_home():
				shown.append(other)
	else:
		shown.append(h)
	if shown.is_empty():
		_text(content, Loc.f("Branch harbors file a report every %d days.", SimBranches.REPORT_DAYS), 12, HarborHUD.INK_MUTED, false, true)
	for b in shown:
		add_section(Loc.f("%s, this week so far", b.name))
		_ledger_card(b.week, "WeekSoFar_%s" % b.id)
		if b.reports.is_empty():
			_text(content, Loc.f("The first weekly report is due in %d day%s.", [_days_to_report(), "" if _days_to_report() == 1 else "s"]), 12, HarborHUD.INK_MUTED, false, true)
			continue
		var chart_card := _card("NetChart_%s" % b.id)
		_text(chart_card, "Net per week", 12, INK, true)
		var chart := NetChart.new()
		chart.reports = b.reports.slice(-8)
		chart.custom_minimum_size = Vector2(0, 96)
		chart_card.add_child(chart)
		for i in range(b.reports.size() - 1, maxi(-1, b.reports.size() - 4), -1):
			_report_card(b.reports[i])


func _days_to_report() -> int:
	return SimBranches.REPORT_DAYS - sim.total_days % SimBranches.REPORT_DAYS


func _ledger_card(ledger: Dictionary, node_name: String) -> void:
	var card := _card(node_name)
	var net := SimHarbor.ledger_net(ledger)
	var fish: Dictionary = ledger["fish"]
	_tiles(card, [
		["Net", _signed(net), HarborHUD.GOOD_GREEN if net >= 0.0 else HudIcons.RED],
		["Sales", Money.text(float((ledger["money"] as Dictionary)["sales"])), INK],
		["Landed", str(int(fish["landed"])), INK],
		["Spoiled", str(int(fish["spoiled"])), HudIcons.RED if int(fish["spoiled"]) > 0 else INK],
	])


func _report_card(r: Dictionary) -> void:
	var card := _card("Report_%d" % int(r["day"]))
	var head := _row(card, 6)
	_text(head, Loc.f("Week to %s", SimCalendar.date_text(r["date"] as Array) if r["date"] is Array else str(r["date"])), 13, INK, true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var net := float(r["net"])
	_text(head, _signed(net), 15, HarborHUD.GOOD_GREEN if net >= 0.0 else HudIcons.RED, true)
	var fish: Dictionary = r["fish"]
	_tiles(card, [["Trips", str(int(r["trips"])), INK], ["Landed", str(int(fish["landed"])), INK], ["Sold", str(int(fish["sold"])), INK], ["Shipped", str(int(fish["shipped"])), INK]])
	var money: Dictionary = r["money"]
	var costs: Array[String] = []
	for k: Variant in money:
		if str(k) != "sales" and float(money[k]) > 0.0:
			costs.append(Loc.f("%s $%.0f", [str(k), float(money[k])]))
	_text(card, Loc.f("Sales $%.0f. Costs $%.0f: %s.", [float(r["sales"]), float(r["costs"]), ", ".join(costs)]) if not costs.is_empty() else Loc.f("Sales $%.0f, no costs.", float(r["sales"])), 11, HarborHUD.INK_MUTED, false, true)
	if int(fish["shipped"]) > 0:
		_text(card, "Shipped fish earn at the harbor that sells them, so they are not in this net.", 11, HarborHUD.INK_MUTED, false, true)
	for tip: Variant in r["tips"]:
		_text(card, str(tip), 12, INK, false, true)


# --- Small builders ---

func _signed(v: float) -> String:
	return Loc.f("%s$%.0f", ["-" if v < 0.0 else "+", absf(v)])


func _flat(bg: Color, radius: int, pad_x: float, pad_y: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func _card(node_name: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.name = node_name
	var sb := _flat(PLATE_BG, 8, 10.0, 8.0)
	sb.border_color = Color(PLATE_BORDER.r, PLATE_BORDER.g, PLATE_BORDER.b, 0.55)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 3
	card.add_theme_stylebox_override("panel", sb)
	content.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	card.add_child(col)
	return col


func _row(parent: Node, gap: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	parent.add_child(row)
	return row


func _text(parent: Node, text: String, size: int, color: Color, heading: bool = false, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	if heading:
		l.add_theme_font_override("font", HEADING_FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func _icon(parent: Node, icon_name: String, px: int, tint: Color = Color(0, 0, 0, 0)) -> void:
	_picture(parent, HudIcons.get_icon(icon_name, tint), px)


func _portrait(parent: Node, m: Dictionary, px: int) -> void:
	_picture(parent, sim.crew.portrait_texture(m), px)


func _picture(parent: Node, tex: Texture2D, px: int) -> void:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(t)


func _badge(parent: Node, text: String, color: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _flat(color, 6, 6.0, 1.0))
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(pc)
	_text(pc, text, 11, Color.WHITE, true).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return pc


func _button(text: String, on_pressed: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.add_theme_font_size_override("font_size", 12)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(on_pressed)
	return b


func _toggle(parent: Node, node_name: String, text: String, on: bool, changed: Callable) -> void:
	var cb := CheckBox.new()
	cb.name = node_name
	cb.text = text
	cb.button_pressed = on
	cb.add_theme_font_size_override("font_size", 13)
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cb.toggled.connect(changed)
	_soft_check(cb)
	parent.add_child(cb)


## CheckBox inherits the theme's Button plates, which turn orange when checked.
## The tick already says it, so a checked row only gets a soft tint and the
## panel keeps one primary button.
func _soft_check(cb: CheckBox) -> void:
	var clear := _flat(Color(0, 0, 0, 0), 6, 4.0, 2.0)
	var hover := _flat(Color(0.925, 0.890, 0.820), 6, 4.0, 2.0)
	var on := _flat(Color(0.945, 0.915, 0.850), 6, 4.0, 2.0)
	cb.add_theme_stylebox_override("normal", clear)
	cb.add_theme_stylebox_override("disabled", clear)
	cb.add_theme_stylebox_override("hover", hover)
	cb.add_theme_stylebox_override("pressed", on)
	cb.add_theme_stylebox_override("hover_pressed", hover)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		cb.add_theme_color_override(c, HudIcons.INK)


func _bar(value: float, max_value: float, color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = max_value
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	bar.add_theme_stylebox_override("background", _flat(Color(0.84, 0.79, 0.70), 4, 0.0, 0.0))
	bar.add_theme_stylebox_override("fill", _flat(color, 4, 0.0, 0.0))
	return bar


## A row of equal stat tiles: [caption, value, color].
func _tiles(parent: Node, specs: Array) -> void:
	var row := _row(parent, 6)
	for s: Array in specs:
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_theme_stylebox_override("panel", _flat(Color(0.955, 0.928, 0.875), 7, 4.0, 4.0))
		row.add_child(pc)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		pc.add_child(col)
		_text(col, str(s[0]), 10, HarborHUD.INK_MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_text(col, str(s[1]), 13, s[2], true).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## Weekly net as bars around a zero line, latest week on the right.
class NetChart extends Control:
	var reports: Array[Dictionary] = []

	func _draw() -> void:
		var top := 1.0
		var bottom := 0.0
		for r in reports:
			top = maxf(top, float(r["net"]))
			bottom = minf(bottom, float(r["net"]))
		var plot := Rect2(0.0, 16.0, size.x, size.y - 32.0)
		var zero := plot.position.y + plot.size.y * top / (top - bottom)
		var slot := size.x / float(maxi(4, reports.size()))
		var font := HudPanel.HEADING_FONT
		for i in reports.size():
			var net := float(reports[i]["net"])
			var h := maxf(2.0, absf(net) / (top - bottom) * plot.size.y)
			var x := slot * float(i) + slot * 0.2
			var y := zero - h if net >= 0.0 else zero
			draw_rect(Rect2(x, y, slot * 0.6, h), HarborHUD.GOOD_GREEN if net >= 0.0 else HudIcons.RED)
			var label_y := y - 3.0 if net >= 0.0 else y + h + 11.0
			draw_string(font, Vector2(slot * float(i), label_y), Loc.f("%s$%d", ["-" if net < 0.0 else "", absi(roundi(net))]), HORIZONTAL_ALIGNMENT_CENTER, slot, 10, BranchPanel.INK)
		draw_line(Vector2(0, zero), Vector2(size.x, zero), BranchPanel.PLATE_BORDER, 1.0)

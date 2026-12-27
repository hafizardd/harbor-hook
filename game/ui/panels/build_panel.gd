class_name BuildPanel
extends HudPanel
## The Harbor Board: the four-tier harbor ladder with construction progress,
## the hand-drawn cove chart with plot pins A-H, the selected plot's actions
## and the building shelf. Named "build" so the dock and tests keep working.

const PLATE_BG := Color(0.97, 0.95, 0.91, 1.0)
const PLATE_BORDER := Color(0.80, 0.70, 0.55)
const PLATE_SELECTED := Color(1.0, 0.97, 0.90, 1.0)
const BUTTON_BG := Color(0.965, 0.925, 0.845, 1.0)
const MAP_HEIGHT := 196.0
const CHIP_BG := Color(0.92, 0.88, 0.80)

var _selected_plot: String = "a"
var _last_tier_seen: int = 0
var _pending_pop: bool = false


func _init() -> void:
	panel_id = "build"


func get_title() -> String:
	return "Harbor Board"


## Selects a plot tab; the state survives refresh() and reopen.
func select_plot(plot_id: String) -> void:
	if sim == null or sim.get_plot(plot_id).is_empty():
		return
	_selected_plot = plot_id
	if visible:
		refresh()
		_focus_pin.call_deferred(plot_id)


func _focus_pin(plot_id: String) -> void:
	if not visible or content == null or not is_inside_tree():
		return
	var pin := content.find_child("PlotPin_%s" % plot_id, true, false) as Button
	if pin != null and pin.is_visible_in_tree() and not pin.disabled:
		pin.grab_focus()


func _state_signature() -> String:
	if sim == null:
		return ""
	var h := sim.view_harbor()
	var cons := sim.get_construction() if sim.is_constructing() else {}
	var parts := PackedStringArray([
		h.id, _selected_plot, "%.2f" % sim.money, "%.2f" % sim.reputation, str(sim.know_how),
		str(sim.get_harbor_tier()), "1" if sim.is_constructing() else "0",
		str(int(cons.get("days_left", 0))), str(int(cons.get("days_total", 0))),
		str(sim.unlocks.opened.size()), str(sim.story.completed_chapters.size()),
		sim.story.active_chapter, sim.story.chapter,
		str(sim.town.open_count()) if sim.town != null else "0",
		"1" if (sim.town != null and sim.town.is_open("lighthouse")) else "0",
		str(sim.layout.to_dict()), str(sim.unlocks.to_dict()), str(sim.town.to_dict()) if sim.town != null else "",
		panel_locale(),
	])
	if visible and _last_tier_seen != 0 and _last_tier_seen != sim.get_harbor_tier():
		parts.append("pop")
	for plot: Dictionary in sim.get_plots():
		parts.append("%s:%s:%s:%s:%d" % [
			str(plot.get("id", "")),
			"1" if bool(plot.get("unlocked", false)) else "0",
			"1" if bool(plot.get("built", false)) else "0",
			str(plot.get("building_id", "")),
			int(plot.get("level", 0)),
		])
	return "|".join(parts)


func _build(_box: VBoxContainer) -> void:
	var plots := sim.get_plots()
	if plots.is_empty():
		add_label("No harbor plots to show.", HarborHUD.INK_MUTED)
		return
	var selected := _plot_or_empty(plots, _selected_plot)
	if selected.is_empty():
		_selected_plot = str(plots[0].get("id", "a"))
		selected = plots[0]
	_build_tier_banner()
	_build_next_tier()
	_build_map_card(plots)
	_build_plot_card(selected)
	_build_building_shelf()
	if sim.is_home_view():
		_build_town_ribbon()


func _plot_or_empty(plots: Array[Dictionary], plot_id: String) -> Dictionary:
	for plot: Dictionary in plots:
		if str(plot.get("id", "")) == plot_id:
			return plot
	return {}


# --- 1. Current tier banner and medallion ladder ---

func _build_tier_banner() -> void:
	var tier_num := sim.get_harbor_tier()
	var tiers := sim.get_tiers()
	var tier_count := maxi(tiers.size(), 1)
	var info := sim.get_tier_info(tier_num)
	var banner := PanelContainer.new()
	banner.name = "TierBanner"
	banner.add_theme_stylebox_override("panel", _plate_style(PLATE_BORDER))
	content.add_child(banner)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	banner.add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	col.add_child(head)
	var harbor_icon := _icon(head, "harbor", 26)
	harbor_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	head.add_child(titles)
	_label(titles, Loc.f("Tier %d of %d", [tier_num, tier_count]), 13, HarborHUD.INK_MUTED, true)
	var name_lbl := _label(titles, str(info.get("name", "Harbor")), 20, HarborHUD.ACCENT_ORANGE, true)
	name_lbl.name = "CurrentTierName"
	var ladder := HBoxContainer.new()
	ladder.name = "TierLadder"
	ladder.add_theme_constant_override("separation", 4)
	col.add_child(ladder)
	for entry: Dictionary in tiers:
		var t := int(entry.get("tier", 0))
		var state := "done" if t < tier_num else ("current" if t == tier_num else "upcoming")
		ladder.add_child(_tier_medallion(entry, state))

	if visible and _last_tier_seen != 0 and _last_tier_seen != tier_num:
		_last_tier_seen = tier_num
		if not _pending_pop:
			_pending_pop = true
			_play_tier_pop.call_deferred()
	else:
		_last_tier_seen = tier_num


func _tier_medallion(entry: Dictionary, state: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	col.set_meta("tier_state", state)
	var med := PanelContainer.new()
	med.custom_minimum_size = Vector2(32, 32)
	med.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	med.mouse_filter = Control.MOUSE_FILTER_IGNORE
	med.add_theme_stylebox_override("panel", _medallion_style(state))
	col.add_child(med)
	var icon_name := "check" if state == "done" else ("ring" if state == "current" else "lock")
	var ic := _icon(med, icon_name, 18)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var tier_num := int(entry.get("tier", 0))
	var name_color := Color(0, 0, 0, 0)
	if state == "current":
		name_color = HarborHUD.ACCENT_ORANGE
	elif state == "upcoming":
		name_color = HarborHUD.INK_MUTED
	var name_lbl := _label(col, str(entry.get("name", Loc.f("Tier %d", tier_num))), 12, name_color, true)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.name = "LadderName_%d" % tier_num
	var state_lbl := _label(col, "Done" if state == "done" else ("Current" if state == "current" else "Upcoming"), 12, HarborHUD.INK_MUTED)
	state_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	state_lbl.name = "LadderState_%d" % tier_num
	return col


func _medallion_style(state: String) -> StyleBoxFlat:
	return get_cached_style("med|" + state, func() -> StyleBox:
		var sb := StyleBoxFlat.new()
		sb.anti_aliasing_size = 1.2
		sb.set_corner_radius_all(16)
		if state == "current":
			sb.bg_color = PLATE_SELECTED
			sb.border_color = HarborHUD.ACCENT_ORANGE
			sb.set_border_width_all(2)
		elif state == "done":
			sb.bg_color = BUTTON_BG
			sb.border_color = Color(PLATE_BORDER.r, PLATE_BORDER.g, PLATE_BORDER.b, 0.9)
			sb.set_border_width_all(1)
			sb.border_width_bottom = 2
		else:
			sb.bg_color = Color(0.90, 0.88, 0.84, 0.8)
			sb.border_color = Color(0.80, 0.78, 0.74, 0.8)
			sb.set_border_width_all(1)
		return sb
	) as StyleBoxFlat


## One-shot springy pop when the harbor reaches a new tier.
func _play_tier_pop() -> void:
	_pending_pop = false
	await get_tree().process_frame
	if not is_inside_tree() or content == null:
		return
	var banner := content.get_node_or_null("TierBanner") as Control
	if banner == null or not banner.is_inside_tree() or not banner.is_visible_in_tree():
		return
	banner.pivot_offset = banner.size * 0.5
	banner.scale = Vector2(0.94, 0.94)
	var tween := banner.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(banner, "scale", Vector2.ONE, 0.28)


# --- 2. Next-tier card, construction strip and upgrade ---

func _build_next_tier() -> void:
	var next_info := sim.get_next_tier_info()
	if next_info.is_empty():
		_build_top_tier_card()
		return
	var next_name := str(next_info.get("name", "Next tier"))
	var days := int(next_info.get("days", 0))
	var cur_tier := sim.get_harbor_tier()
	var cur_info := sim.get_tier_info(cur_tier)
	var next_tier := int(next_info.get("tier", cur_tier + 1))
	var max_tiers := maxi(sim.get_tiers().size(), next_tier)
	var card := UpgradeCard.make(Loc.f("Next: %s", next_name), "harbor", cur_tier, max_tiers, "T", PLATE_BORDER)
	card.name = "NextTierCard"
	content.add_child(card)
	var col := card.body
	card.header.get_child(1).name = "NextTierTitle"
	card.add_transition_line(str(cur_info.get("name", Loc.f("Tier %d", cur_tier))), next_name)
	var cur_berths := int(cur_info.get("berths", cur_tier))
	var nxt_berths := int(next_info.get("berths", next_tier))
	card.add_stat_bar("Berths", float(cur_berths), float(nxt_berths), 4.0, "%d" % cur_berths, "%d" % nxt_berths)
	var cur_plots := _count_plots_for_tier(cur_tier)
	var nxt_plots := _count_plots_for_tier(next_tier)
	card.add_stat_bar("Open plots", float(cur_plots), float(nxt_plots), float(maxi(1, sim.get_plots().size())), "%d" % cur_plots, "%d" % nxt_plots)
	if days > 0:
		_chip(card.header, Loc.f("%d day%s", [days, "" if days == 1 else "s"]), "hammer").name = "NextTierDaysChip"

	var raw_pieces: Variant = next_info.get("set_pieces", [])
	if typeof(raw_pieces) == TYPE_ARRAY and not (raw_pieces as Array).is_empty():
		var flow := HFlowContainer.new()
		flow.name = "SetPieceChips"
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 4)
		col.add_child(flow)
		for raw_piece in (raw_pieces as Array):
			var piece_key := str(raw_piece)
			var piece_name := str(HarborHUD.TIER_PIECE_NAMES.get(piece_key, piece_key.capitalize()))
			_chip(flow, piece_name, str(HudModal.PIECE_ICONS.get(piece_key, "hammer")))

	var req_box := VBoxContainer.new()
	req_box.name = "TierRequirements"
	req_box.add_theme_constant_override("separation", 4)
	col.add_child(req_box)
	for req: Dictionary in sim.get_tier_requirements():
		_requirement_row(req_box, req)

	var check := sim.can_upgrade_tier()
	var btn := Button.new()
	btn.name = "UpgradeTierButton"
	btn.pressed.connect(_on_upgrade_tier_pressed)
	if sim.is_constructing():
		var cons := sim.get_construction()
		var days_left := int(cons.get("days_left", 0))
		var days_total := int(cons.get("days_total", 1))
		var strip := VBoxContainer.new()
		strip.name = "ConstructionStrip"
		strip.add_theme_constant_override("separation", 4)
		col.add_child(strip)
		var srow := HBoxContainer.new()
		srow.add_theme_constant_override("separation", 6)
		strip.add_child(srow)
		_icon(srow, "hammer", 18)
		var s_lbl := _label(srow, "Builders on site", 14, HarborHUD.ACCENT_ORANGE_HOVER, true)
		s_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var left_lbl := _label(srow, Loc.f("%d of %d days left", [days_left, days_total]), 13, HarborHUD.INK_MUTED, true)
		left_lbl.name = "BuildDaysLeft"
		var bar := ProgressBar.new()
		bar.name = "BuildProgress"
		bar.min_value = 0.0
		bar.max_value = float(maxi(days_total, 1))
		var done_days := clampi(days_total - days_left, 0, maxi(days_total, 1))
		bar.value = float(done_days)
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 10)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.add_theme_stylebox_override("background", _bar_style(Color(PLATE_BORDER.r, PLATE_BORDER.g, PLATE_BORDER.b, 0.35)))
		bar.add_theme_stylebox_override("fill", _bar_style(HarborHUD.ACCENT_ORANGE))
		bar.tooltip_text = Loc.f("%s construction: %d of %d days done.", [next_name, done_days, maxi(days_total, 1)])
		strip.add_child(bar)
		btn.text = Loc.f("Building %s (%d day%s left)", [next_name, days_left, "" if days_left == 1 else "s"])
		btn.disabled = true
		btn.tooltip_text = _reasons_text(check, "Construction is already underway.")
		col.add_child(btn)
		if hud != null:
			hud._style_primary_button(btn)
		return
	btn.text = Loc.f("Upgrade to %s (%s)", [next_name, _money_text(float(next_info.get("cost", 0.0)))])
	btn.disabled = not bool(check.get("ok", false))
	if btn.disabled:
		btn.tooltip_text = _reasons_text(check, "Requirements are not met yet.")
	else:
		btn.tooltip_text = Loc.f("Start construction (%d day%s).", [days, "" if days == 1 else "s"])
	if hud != null:
		hud._style_primary_button(btn)
	col.add_child(btn)


func _requirement_row(parent: VBoxContainer, req: Dictionary) -> void:
	var met := bool(req.get("met", false))
	var row := HBoxContainer.new()
	row.name = "Req_%s" % str(req.get("kind", "req"))
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	_icon(row, "check" if met else "ring", 16)
	var lbl := _label(row, str(req.get("label", "")), 14, HarborHUD.INK_MUTED if met else Color(0, 0, 0, 0))
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ctx := _requirement_context(req)
	if ctx != "":
		var ctx_lbl := _label(row, ctx, 13, HarborHUD.GOOD_GREEN if met else HarborHUD.INK_MUTED)
		ctx_lbl.name = "ReqContext"


func _requirement_context(req: Dictionary) -> String:
	var kind := str(req.get("kind", ""))
	var met := bool(req.get("met", false))
	if kind == "chapter":
		return "Complete" if met else "Not yet"
	if kind == "money":
		return Loc.f("Have %s", _money_text(float(req.get("current", 0.0))))
	if kind == "reputation":
		return Loc.f("Have %s", _number_text(float(req.get("current", 0.0))))
	return "Met" if met else "Not yet"


func _reasons_text(check: Dictionary, fallback: String) -> String:
	var raw: Variant = check.get("reasons", [])
	var parts: Array[String] = []
	if typeof(raw) == TYPE_ARRAY:
		for r in (raw as Array):
			var s := str(r)
			if s != "":
				parts.append(s)
	return Loc.join(" ", parts) if not parts.is_empty() else fallback


func _on_upgrade_tier_pressed() -> void:
	var res := sim.start_tier_upgrade()
	if bool(res.get("ok", false)):
		var info: Dictionary = {}
		var raw_info: Variant = res.get("info", {})
		if typeof(raw_info) == TYPE_DICTIONARY:
			info = raw_info as Dictionary
		hud.show_toast(Loc.f("%s construction started.", str(info.get("name", "Harbor"))))
	else:
		hud.show_toast(str(res.get("reason", "Cannot upgrade the harbor.")))
	hud.refresh()


func _build_top_tier_card() -> void:
	var info := sim.get_tier_info()
	var card := PanelContainer.new()
	card.name = "TopTierCard"
	card.add_theme_stylebox_override("panel", _plate_style(PLATE_BORDER))
	content.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	card.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	col.add_child(head)
	_icon(head, "lighthouse", 20)
	var title := _label(head, Loc.f("Top tier reached: %s", str(info.get("name", "Port"))), 17, HarborHUD.ACCENT_ORANGE, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.name = "TopTierTitle"
	_label(col, "Every plot in the cove is open. Keep the harbor busy." if sim.is_home_view() else Loc.f("%s is fully built out.", sim.view_harbor().name), 13, HarborHUD.INK_MUTED, false, true)


# --- 3. Cove chart card ---

func _build_map_card(plots: Array[Dictionary]) -> void:
	var unlocked := 0
	for plot: Dictionary in plots:
		if bool(plot.get("unlocked", false)):
			unlocked += 1
	var card := PanelContainer.new()
	card.name = "CoveMapCard"
	content.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	card.add_child(col)

	var tier_num := sim.get_harbor_tier()
	var tier_info := sim.get_tier_info(tier_num)
	var map := CoveMap.new()
	map.name = "CoveMap"
	map.custom_minimum_size = Vector2(0, MAP_HEIGHT)
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(map)
	map.harbor_id = sim.view_harbor().id
	map.isle_name = sim.view_harbor().name
	map.configure(plots, _selected_plot, tier_num, str(tier_info.get("name", "")),
		maxi(sim.get_tiers().size(), tier_num), unlocked, sim.town.is_open("lighthouse"))
	map.plot_selected.connect(select_plot)

	var legend := HBoxContainer.new()
	legend.name = "MapLegend"
	legend.add_theme_constant_override("separation", 10)
	col.add_child(legend)
	_add_legend_item(legend, "check", "Built")
	_add_legend_item(legend, "build", "Open plot")
	_add_legend_item(legend, "lock", "Locked")
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.add_child(spacer)
	_label(legend, "Pick a pin", 13, HarborHUD.INK_MUTED)


func _add_legend_item(parent: HBoxContainer, icon_name: String, text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	_icon(row, icon_name, 13)
	_label(row, text, 13, HarborHUD.INK_MUTED)


# --- 4. Selected plot card ---

func _build_plot_card(plot: Dictionary) -> void:
	var pid := str(plot.get("id", ""))
	var label := str(plot.get("label", pid.to_upper()))
	var plot_name := str(plot.get("name", "Plot"))
	var unlocked := bool(plot.get("unlocked", false))
	var built := bool(plot.get("built", false))
	var building_id := str(plot.get("building_id", ""))
	var card := PanelContainer.new()
	card.name = "SelectedPlotCard"
	card.add_theme_stylebox_override("panel", _plate_style(PLATE_BORDER))
	content.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	card.add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	col.add_child(head)
	_icon(head, "plot", 20)
	var title := _label(head, Loc.f("Plot %s: %s", [label, plot_name]), 17, HarborHUD.ACCENT_ORANGE, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.name = "SelectedPlotTitle"
	var status_text := "Locked" if not unlocked else ("Built" if built else "Open plot")
	var status_icon := "lock" if not unlocked else ("check" if built else "build")
	_chip(head, status_text, status_icon).name = "PlotStatusChip"

	if not unlocked:
		_build_locked_plot(col, plot)
		return
	if built:
		_build_built_plot(col, pid, building_id, int(plot.get("level", 1)))
		return
	if building_id == "smoker":
		_build_smoker_plot(col)
		return
	if building_id == "":
		_build_empty_plot_options(col, pid, label)
		return
	_label(col, "Not built yet.", 13, HarborHUD.INK_MUTED)


func _build_locked_plot(col: VBoxContainer, plot: Dictionary) -> void:
	var reason := str(plot.get("locked_reason", "Unlocks at a higher tier"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	col.add_child(row)
	_icon(row, "lock", 16)
	var reason_lbl := _label(row, Loc.f("%s.", reason), 14, Color(0, 0, 0, 0), true)
	reason_lbl.name = "LockedReason"
	var unlock_tier := int(plot.get("unlock_tier", 1))
	var unlock_info := sim.get_tier_info(unlock_tier)
	var tier_name := str(unlock_info.get("name", "a higher tier"))
	var hint := Loc.f("Upgrade the harbor to %s to open this plot.", tier_name)
	if sim.is_constructing():
		var cons := sim.get_construction()
		var cons_info: Dictionary = {}
		var raw_info: Variant = cons.get("info", {})
		if typeof(raw_info) == TYPE_DICTIONARY:
			cons_info = raw_info as Dictionary
		if int(cons_info.get("tier", 0)) == unlock_tier:
			hint = Loc.f("%s is under construction, %d day%s left.", [tier_name, int(cons.get("days_left", 0)), "" if int(cons.get("days_left", 0)) == 1 else "s"])
	_label(col, hint, 13, HarborHUD.INK_MUTED, false, true)


func _build_built_plot(col: VBoxContainer, pid: String, building_id: String, level: int) -> void:
	var info := sim.get_building_info(building_id)
	var bname := str(info.get("name", "Building"))
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 6)
	col.add_child(brow)
	_icon(brow, str(info.get("icon", "build")), 18)
	var bname_lbl := _label(brow, bname, 16, Color(0, 0, 0, 0), true)
	bname_lbl.name = "SelectedBuildingName"
	if level > 0:
		_chip(brow, Loc.f("Lv.%d", level), "")
	var effect := str(info.get("effect", ""))
	if effect != "":
		_label(col, effect, 13, HarborHUD.INK_MUTED, false, true)

	if pid == "b" and building_id == "net_loft":
		_build_upgrade_action(col, "net_loft", level, int(SimHarborLayout.NET_LOFT_COST), "UpgradeNetLoft")
		_add_shortcut(col, "Open Net Loft (L)", "netloft")
	elif pid == "c" and building_id == "cold_store":
		_build_upgrade_action(col, "cold_store", level, int(SimHarborLayout.COLD_STORE_COST), "UpgradeColdStore")
		_add_shortcut(col, "Open Cold Store", "stock")
	elif pid == "a" and building_id == "office":
		_add_shortcut(col, "Open Market & Sell", "market")
	elif building_id == "boat_shed":
		_add_shortcut(col, "Open Boat Shed", "boatshed")
	elif building_id == "bait_station":
		_add_shortcut(col, "Open Net Loft (L)", "netloft")


func _count_plots_for_tier(t: int) -> int:
	var n := 0
	for p: Dictionary in sim.get_plots():
		if int(p.get("unlock_tier", 1)) <= t:
			n += 1
	return n


func _build_upgrade_action(col: VBoxContainer, kind: String, level: int, cost: int, btn_name: String) -> void:
	var is_loft := kind == "net_loft"
	var label_name := "Net Loft" if is_loft else "Cold Store"
	var icon_name := "net" if is_loft else "icebox"
	var up_card := UpgradeCard.make(Loc.f("%s Upgrade", label_name), icon_name, level, 2, "Lv.", PLATE_BORDER)
	up_card.name = "UpgradeCard_%s" % kind
	col.add_child(up_card)
	if is_loft:
		up_card.add_stat_bar("Crew skill bonus", 0.0 if level < 2 else 1.0, 1.0, 1.0, "Base" if level < 2 else "Sharpened", "Sharpened")
	else:
		up_card.add_stat_bar("Fresh shelf life", 2.0 if level < 2 else 3.0, 3.0, 3.0, "2d/grade" if level < 2 else "3d/grade", "3d/grade")
	if level >= 2:
		up_card.add_transition_line("Lv.2", "", true)
		var note_text := "Crew skill sharpened (top level)." if is_loft else "3 days per grade (top level)."
		var note := _label(up_card.body, note_text, 13, HarborHUD.GOOD_GREEN, false, true)
		note.name = "UpgradeDoneNote"
		return
	up_card.add_transition_line("Lv.1", "Lv.2")
	var disabled := sim.money < float(cost)
	var btn := Button.new()
	btn.name = btn_name
	btn.text = "Upgrade to Lv.2"
	btn.disabled = disabled
	if disabled:
		btn.tooltip_text = Loc.f("Need $%d for the %s upgrade (have $%d).", [cost, label_name, int(floor(sim.money))])
	else:
		btn.tooltip_text = Loc.f("Upgrade the %s to Lv.2.", label_name)
	btn.pressed.connect(_on_upgrade_building.bind(kind))
	up_card.add_action_row(Money.text(cost), btn)


func _on_upgrade_building(kind: String) -> void:
	var is_loft := kind == "net_loft"
	var ok := sim.upgrade_net_loft() if is_loft else sim.upgrade_cold_store()
	if ok:
		hud.show_toast("Upgraded the Net Loft: crew skill sharpened!" if is_loft else "Upgraded the Cold Store: fish keeps longer!")
	else:
		var cost := int(SimHarborLayout.NET_LOFT_COST if is_loft else SimHarborLayout.COLD_STORE_COST)
		var label_name := "Net Loft" if is_loft else "Cold Store"
		hud.show_toast(Loc.f("Need $%d for the %s upgrade (have $%d).", [cost, label_name, int(floor(sim.money))]))
	hud.refresh()


func _add_shortcut(col: VBoxContainer, text: String, panel_id: String) -> void:
	var btn := Button.new()
	btn.text = text
	btn.pressed.connect(func() -> void: hud.open_panel(panel_id))
	col.add_child(btn)


func _build_smoker_plot(col: VBoxContainer) -> void:
	var info := sim.get_building_info("smoker")
	_label(col, str(info.get("effect", "")), 13, HarborHUD.INK_MUTED, false, true)
	var cost := int(SimHarborLayout.SMOKER_COST)
	var disabled := sim.money < float(cost)
	var btn := Button.new()
	btn.name = "BuildSmokehouse"
	btn.text = Loc.f("Build Smokehouse ($%d)", cost)
	btn.disabled = disabled
	if disabled:
		btn.tooltip_text = Loc.f("Need $%d for the Smokehouse (have $%d).", [cost, int(floor(sim.money))])
	else:
		btn.tooltip_text = "Build the Smokehouse on plot D so fresh catch can be smoked."
	btn.pressed.connect(_on_build_smoker)
	col.add_child(btn)


func _on_build_smoker() -> void:
	if sim.unlock_smoker():
		hud.show_toast("Built the Smokehouse: fresh catch can be smoked!")
	else:
		hud.show_toast(Loc.f("Need $%d for the Smokehouse (have $%d).", [int(SimHarborLayout.SMOKER_COST), int(floor(sim.money))]))
	hud.refresh()


func _build_empty_plot_options(col: VBoxContainer, pid: String, plot_label: String) -> void:
	_label(col, "Choose a building for this plot.", 14, Color(0, 0, 0, 0), false, true)
	var tier := sim.get_harbor_tier()
	var any := false
	for entry: Dictionary in sim.get_buildings():
		if bool(entry.get("starter", false)):
			continue
		if int(entry.get("unlock_tier", 1)) > tier:
			continue
		var bid := str(entry.get("id", ""))
		var placed := str(entry.get("placed_plot", ""))
		var built := bool(entry.get("built", false))
		var legacy_bait := bid == "bait_station" and sim.layout.bait_station_unlocked and placed == ""
		if built and not legacy_bait:
			continue
		any = true
		var building_name := str(entry.get("name", bid))
		var cost := 0 if legacy_bait else int(entry.get("cost", 0))
		var row := HBoxContainer.new()
		row.name = "BuildOption_%s_%s" % [pid, bid]
		row.add_theme_constant_override("separation", 8)
		col.add_child(row)
		var info_col := VBoxContainer.new()
		info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_col.add_theme_constant_override("separation", 1)
		row.add_child(info_col)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 5)
		info_col.add_child(top)
		_icon(top, str(entry.get("icon", "build")), 16)
		var name_lbl := _label(top, building_name, 14, Color(0, 0, 0, 0), true)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label(top, Money.text(cost), 13, HarborHUD.INK_MUTED, true)
		_label(info_col, str(entry.get("effect", "")), 13, HarborHUD.INK_MUTED, false, true)

		var disabled := sim.money < float(cost)
		var btn := Button.new()
		btn.name = "BuildPlot_%s_%s" % [pid, bid]
		btn.text = "Place here ($0)" if legacy_bait else Loc.f("Build here ($%d)", cost)
		btn.disabled = disabled
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if disabled:
			btn.tooltip_text = Loc.f("Need $%d for the %s (have $%d).", [cost, building_name, int(floor(sim.money))])
		elif legacy_bait:
			btn.tooltip_text = Loc.f("Place the %s here.", building_name)
		else:
			btn.tooltip_text = Loc.f("Build the %s on plot %s.", [building_name, plot_label])
		if not legacy_bait and add_task_rows(info_col, sim, "building:" + bid):
			btn.disabled = true
			btn.tooltip_text = Loc.f("%s to unlock.", sim.unlocks.reason("building:" + bid))
		btn.pressed.connect(_on_build_on_plot.bind(pid, bid))
		row.add_child(btn)
	if not any:
		_label(col, "No new buildings at this tier. Upgrade the harbor to open more.", 13, HarborHUD.INK_MUTED, false, true)


func _on_build_on_plot(plot_id: String, building_id: String) -> void:
	var res := sim.build_on_plot(plot_id, building_id)
	if bool(res.get("ok", false)):
		var info := sim.get_building_info(building_id)
		var plot := sim.get_plot(plot_id)
		hud.show_toast(Loc.f("Built the %s on plot %s!", [str(info.get("name", "building")), str(plot.get("label", plot_id.to_upper()))]))
		_selected_plot = plot_id
	else:
		hud.show_toast(str(res.get("reason", "Cannot build there.")))
	hud.refresh()


# --- 5. Building shelf and town ribbon ---

func _build_building_shelf() -> void:
	var entries := sim.get_buildings()
	var built_count := 0
	for entry: Dictionary in entries:
		if bool(entry.get("built", false)):
			built_count += 1
	var section := add_section(Loc.f("Buildings (%d/%d built)", [built_count, entries.size()]))
	section.name = "BuildingShelfTitle"
	var grid := GridContainer.new()
	grid.name = "BuildingShelf"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	content.add_child(grid)
	var tier := sim.get_harbor_tier()
	for entry: Dictionary in entries:
		grid.add_child(_building_card(entry, tier))


func _building_card(entry: Dictionary, tier: int) -> PanelContainer:
	var bid := str(entry.get("id", ""))
	var card := PanelContainer.new()
	card.name = "BuildingCard_%s" % bid
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _plate_style(PLATE_BORDER))
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	_icon(head, str(entry.get("icon", "build")), 18)
	var name_lbl := _label(head, str(entry.get("name", bid)), 14, Color(0, 0, 0, 0), true)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cost_text := "Starter" if bool(entry.get("starter", false)) else Money.text(float(entry.get("cost", 0)))
	_label(head, cost_text, 13, HarborHUD.INK_MUTED, true)
	var state_text := _building_state(entry, tier)
	var state_lbl := _label(col, state_text, 13, HarborHUD.GOOD_GREEN if bool(entry.get("built", false)) and state_text != "Owned: place on a free plot" else HarborHUD.INK_MUTED, true)
	state_lbl.name = "BuildingState_%s" % bid
	card.tooltip_text = str(entry.get("effect", ""))
	return card


func _building_state(entry: Dictionary, tier: int) -> String:
	var bid := str(entry.get("id", ""))
	var built := bool(entry.get("built", false))
	var placed := str(entry.get("placed_plot", ""))
	if bid == "bait_station" and built and placed == "":
		return "Owned: place on a free plot"
	if built:
		if placed != "":
			return Loc.f("Built on plot %s", placed.to_upper())
		return "Built"
	var unlock_tier := int(entry.get("unlock_tier", 1))
	if unlock_tier > tier:
		var unlock_info := sim.get_tier_info(unlock_tier)
		return Loc.f("Unlocks at %s", str(unlock_info.get("name", Loc.f("Tier %d", unlock_tier))))
	if not sim.unlocks.is_open("building:" + bid):
		return sim.unlocks.reason("building:" + bid)
	if bid == "smoker":
		if not sim.is_home_view():
			return "Pick a free plot"
		return "Build on plot D"
	return "Pick a free plot"


func _build_town_ribbon() -> void:
	var open := sim.town.open_count()
	var total := sim.town.projects.size()
	var ribbon := PanelContainer.new()
	ribbon.name = "TownRibbon"
	ribbon.add_theme_stylebox_override("panel", _plate_style(PLATE_BORDER))
	content.add_child(ribbon)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	ribbon.add_child(row)
	_icon(row, "town", 16)
	var lbl := _label(row, Loc.f("Lyngvik town: %d of %d projects open", [open, total]), 13, HarborHUD.INK_MUTED, false, true)
	lbl.name = "TownRibbonText"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL


# --- Styling and formatting helpers ---

func _plate_style(border: Color) -> StyleBoxFlat:
	return get_cached_style("plate|" + border.to_html(true), func() -> StyleBox:
		var sb := StyleBoxFlat.new()
		sb.bg_color = PLATE_BG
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
	) as StyleBoxFlat


func _pill_style(bg: Color) -> StyleBoxFlat:
	return get_cached_style("pill|" + bg.to_html(true), func() -> StyleBox:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = bg.darkened(0.25)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 6.0
		sb.content_margin_right = 6.0
		sb.content_margin_top = 1.0
		sb.content_margin_bottom = 2.0
		sb.anti_aliasing_size = 1.2
		return sb
	) as StyleBoxFlat


func _bar_style(bg: Color) -> StyleBoxFlat:
	return get_cached_style("bar|" + bg.to_html(true), func() -> StyleBox:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.set_corner_radius_all(4)
		sb.anti_aliasing_size = 1.2
		return sb
	) as StyleBoxFlat


func _icon(parent: Node, icon_name: String, px: int, tint: Color = Color(0, 0, 0, 0)) -> TextureRect:
	var ic := HudPanel.make_icon_rect(icon_name, tint, float(px))
	parent.add_child(ic)
	return ic


func _label(parent: Node, text: String, size: int = 13, color: Color = Color(0, 0, 0, 0), heading: bool = false, wrap: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", size)
	if heading:
		lbl.add_theme_font_override("font", HEADING_FONT)
	if color.a > 0.0:
		lbl.add_theme_color_override("font_color", color)
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl


func _chip(parent: Node, text: String, icon_name: String = "") -> PanelContainer:
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", _pill_style(CHIP_BG))
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(pill)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(row)
	if icon_name != "":
		_icon(row, icon_name, 12)
	_label(row, text, 13, HarborHUD.INK_MUTED, true)
	return pill


func _money_text(value: float) -> String:
	return Money.text(value)


func _number_text(value: float) -> String:
	if is_equal_approx(value, round(value)):
		return str(int(round(value)))
	var text := "%.2f" % value
	while text.ends_with("0"):
		text = text.substr(0, text.length() - 1)
	if text.ends_with("."):
		text = text.substr(0, text.length() - 1)
	return text


# --- Bespoke cove chart ---

## Hand-drawn parchment chart of the cove, with plot pins placed from the
## world x/z of each plot so the map matches the diorama layout.
class CoveMap extends Control:
	signal plot_selected(plot_id: String)

	const HEADING := preload("res://ui/fonts/Nunito-800.ttf")
	const BODY := preload("res://ui/fonts/Nunito-600.ttf")
	const PIN_SIZE := 28.0
	const PIN_BADGE := 12.0
	const WORLD_MIN_X := -14.0
	const WORLD_MAX_X := 14.0
	const WORLD_MIN_Z := -9.8
	const WORLD_MAX_Z := 7.6
	const CHART_INSET_X := 12.0
	const CHART_INSET_Y := 10.0
	const FRAME_OUT := 5.0
	# Map drawing uses the HarborArt palette for sea, land and timber, and the
	# HarborHUD tokens for accents; pin styles reuse the theme button tokens.
	const PIN_BG := Color(0.965, 0.925, 0.845, 1.0)
	const PIN_BG_HOVER := Color(1.0, 0.975, 0.92, 1.0)
	const PIN_SELECTED_BG := Color(1.0, 0.97, 0.90, 1.0)
	const PIN_BORDER := Color(0.78, 0.68, 0.52, 1.0)
	const PIN_DISABLED_BG := Color(0.86, 0.84, 0.80, 0.85)
	const PIN_DISABLED_BORDER := Color(0.74, 0.72, 0.68, 1.0)
	## Coast points in world (x, z), left to right: headlands jut south around the bay.
	const COAST_WORLD: Array[Vector2] = [
		Vector2(-14.0, -3.3), Vector2(-13.3, -4.1), Vector2(-12.3, -4.7), Vector2(-11.2, -4.95),
		Vector2(-5.8, -4.98), Vector2(0.0, -5.02), Vector2(5.8, -4.98),
		Vector2(11.2, -4.95), Vector2(12.3, -4.7), Vector2(13.3, -4.1), Vector2(14.0, -3.3),
	]
	## Water wave marks as (fraction x, fraction y, scale).
	const WAVES: Array[Vector3] = [
		Vector3(0.07, 0.44, 1.0), Vector3(0.10, 0.64, 0.85), Vector3(0.25, 0.56, 0.9),
		Vector3(0.31, 0.86, 1.0), Vector3(0.49, 0.91, 0.85), Vector3(0.78, 0.89, 0.9),
		Vector3(0.71, 0.34, 0.8), Vector3(0.91, 0.55, 0.85),
	]
	## Tiny depth soundings as (fraction x, fraction y, text).
	const SOUNDINGS: Array[Vector3] = [
		Vector3(0.06, 0.55, 8.0), Vector3(0.30, 0.42, 3.0),
		Vector3(0.31, 0.70, 5.0), Vector3(0.60, 0.68, 12.0),
	]
	## Pines on the headland in world (x, z).
	const PINES: Array[Vector2] = [
		Vector2(-12.6, -5.9), Vector2(-5.2, -8.8), Vector2(-1.0, -8.3),
		Vector2(4.9, -8.8), Vector2(12.5, -6.0), Vector2(2.4, -7.4),
	]

	var plots: Array[Dictionary] = []
	var selected_id: String = ""
	var tier: int = 1
	var tier_name: String = ""
	var tier_count: int = 4
	var open_count: int = 0
	var total_plots: int = 0
	var lighthouse_lit: bool = false
	var harbor_id: String = SimHarbor.HOME
	var isle_name: String = ""
	var _pins: Dictionary = {}
	var _pin_styles: Dictionary = {}


	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		resized.connect(_layout_pins)


	func configure(p_plots: Array[Dictionary], p_selected: String, p_tier: int, p_tier_name: String,
			p_tier_count: int, p_open_count: int, p_lighthouse_lit: bool) -> void:
		plots = p_plots
		selected_id = p_selected
		tier = p_tier
		tier_name = p_tier_name
		tier_count = p_tier_count
		open_count = p_open_count
		total_plots = p_plots.size()
		lighthouse_lit = p_lighthouse_lit
		_build_pins()
		queue_redraw()
		_layout_pins.call_deferred()


	func _chart_rect() -> Rect2:
		var w := maxf(size.x, 48.0)
		var h := maxf(size.y, 64.0)
		return Rect2(CHART_INSET_X, CHART_INSET_Y, maxf(w - CHART_INSET_X * 2.0, 24.0), maxf(h - CHART_INSET_Y * 2.0, 40.0))


	func world_to_chart(wx: float, wz: float) -> Vector2:
		var r := _chart_rect()
		var u := clampf((wx - WORLD_MIN_X) / (WORLD_MAX_X - WORLD_MIN_X), 0.0, 1.0)
		var v := clampf((wz - WORLD_MIN_Z) / (WORLD_MAX_Z - WORLD_MIN_Z), 0.0, 1.0)
		return Vector2(r.position.x + u * r.size.x, r.position.y + v * r.size.y)


	func _world_rect(x1: float, z1: float, x2: float, z2: float) -> Rect2:
		var a := world_to_chart(minf(x1, x2), minf(z1, z2))
		var b := world_to_chart(maxf(x1, x2), maxf(z1, z2))
		return Rect2(a, b - a)


	func _plot_world(plot: Dictionary) -> Vector2:
		var raw: Variant = plot.get("position", [])
		if typeof(raw) == TYPE_ARRAY and (raw as Array).size() >= 3:
			var arr := raw as Array
			return Vector2(float(arr[0]), float(arr[2]))
		return Vector2.ZERO


	# --- Pins ---

	func _build_pins() -> void:
		for child in get_children():
			remove_child(child)
			child.queue_free()
		_pins.clear()
		for plot: Dictionary in plots:
			var pid := str(plot.get("id", ""))
			if pid == "":
				continue
			var pin := _make_pin(plot)
			add_child(pin)
			_pins[pid] = pin


	func _make_pin(plot: Dictionary) -> Button:
		var pid := str(plot.get("id", ""))
		var label := str(plot.get("label", pid.to_upper()))
		var plot_name := str(plot.get("name", "Plot"))
		var unlocked := bool(plot.get("unlocked", false))
		var built := bool(plot.get("built", false))
		var selected := pid == selected_id
		var state := "locked" if not unlocked else ("built" if built else "open")
		var icon := "lock" if state == "locked" else ("check" if state == "built" else "build")
		var pin := Button.new()
		pin.name = "PlotPin_%s" % pid
		pin.text = label
		pin.custom_minimum_size = Vector2(PIN_SIZE, PIN_SIZE)
		pin.size = Vector2(PIN_SIZE, PIN_SIZE)
		pin.disabled = not unlocked
		pin.focus_mode = Control.FOCUS_ALL if unlocked else Control.FOCUS_NONE
		pin.add_theme_font_override("font", HEADING)
		pin.add_theme_font_size_override("font_size", 13)
		if state == "locked":
			pin.tooltip_text = Loc.f("Plot %s: %s. Locked: %s.", [label, plot_name, str(plot.get("locked_reason", "Unlocks at a higher tier"))])
		elif state == "built":
			pin.tooltip_text = Loc.f("Plot %s: %s. Built: %s Lv.%d.", [
				label, plot_name, str(plot.get("building_name", "Building")), int(plot.get("level", 1)),
			])
		elif str(plot.get("building_id", "")) == "smoker":
			pin.tooltip_text = Loc.f("Plot %s: %s. Open plot: build the Smokehouse.", [label, plot_name])
		else:
			pin.tooltip_text = Loc.f("Plot %s: %s. Open plot: choose a building.", [label, plot_name])
		pin.set_meta("plot_id", pid)
		pin.set_meta("state", state)
		pin.set_meta("selected", selected)

		var built_border := HarborHUD.GOOD_GREEN
		if selected:
			pin.add_theme_stylebox_override("normal", _pin_style(PIN_SELECTED_BG, HarborHUD.ACCENT_ORANGE, 3))
			pin.add_theme_stylebox_override("hover", _pin_style(PIN_BG_HOVER, HarborHUD.ACCENT_ORANGE, 3))
			pin.add_theme_stylebox_override("pressed", _pin_style(HarborHUD.ACCENT_ORANGE, HarborHUD.ACCENT_ORANGE_HOVER, 1))
			for color_name in ["font_color", "font_hover_color", "font_focus_color"]:
				pin.add_theme_color_override(color_name, HarborHUD.ACCENT_ORANGE_HOVER)
			pin.add_theme_color_override("font_pressed_color", Color.WHITE)
			pin.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
		elif unlocked:
			pin.add_theme_stylebox_override("normal", _pin_style(PIN_BG, built_border if state == "built" else PIN_BORDER, 2))
			pin.add_theme_stylebox_override("hover", _pin_style(PIN_BG_HOVER, HarborHUD.ACCENT_ORANGE, 2))
			pin.add_theme_stylebox_override("pressed", _pin_style(HarborHUD.ACCENT_ORANGE, HarborHUD.ACCENT_ORANGE_HOVER, 1))
		else:
			var locked_style := _pin_style(PIN_DISABLED_BG, PIN_DISABLED_BORDER, 1)
			pin.add_theme_stylebox_override("normal", locked_style)
			pin.add_theme_stylebox_override("disabled", locked_style)
			pin.add_theme_stylebox_override("hover", locked_style)
			pin.add_theme_color_override("font_disabled_color", HarborHUD.INK_MUTED)

		var badge := TextureRect.new()
		badge.name = "PinBadge_%s" % pid
		badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge.texture = HudIcons.get_icon(icon)
		badge.custom_minimum_size = Vector2(PIN_BADGE, PIN_BADGE)
		badge.size = Vector2(PIN_BADGE, PIN_BADGE)
		badge.position = Vector2(PIN_SIZE - PIN_BADGE, PIN_SIZE - PIN_BADGE)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if state == "locked":
			badge.modulate.a = 0.8
		pin.add_child(badge)
		pin.pressed.connect(func() -> void: plot_selected.emit(pid))
		return pin


	func _pin_style(bg: Color, border: Color, width: int) -> StyleBoxFlat:
		var key := "%s|%s|%d" % [bg.to_html(true), border.to_html(true), width]
		if _pin_styles.has(key):
			return _pin_styles[key] as StyleBoxFlat
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.set_border_width_all(width)
		sb.set_corner_radius_all(int(PIN_SIZE * 0.5))
		sb.anti_aliasing_size = 1.2
		_pin_styles[key] = sb
		return sb


	func _layout_pins() -> void:
		if size.x <= 0.0 or size.y <= 0.0:
			return
		for plot: Dictionary in plots:
			var pid := str(plot.get("id", ""))
			if not _pins.has(pid):
				continue
			var pin := _pins[pid] as Button
			if pin == null:
				continue
			var w := _plot_world(plot)
			var pos := world_to_chart(w.x, w.y)
			pin.position = (pos - Vector2(PIN_SIZE, PIN_SIZE) * 0.5).round()
			pin.size = Vector2(PIN_SIZE, PIN_SIZE)


	# --- Drawing ---

	func _ink(alpha: float) -> Color:
		return Color(HudIcons.INK.r, HudIcons.INK.g, HudIcons.INK.b, alpha)


	func _sea(alpha: float) -> Color:
		return Color(HarborArt.SHED_SLATE.r, HarborArt.SHED_SLATE.g, HarborArt.SHED_SLATE.b, alpha)


	func _halo() -> Color:
		return Color(HarborArt.CREAM.r, HarborArt.CREAM.g, HarborArt.CREAM.b, 0.9)


	func _draw() -> void:
		if size.x < 80.0 or size.y < 80.0:
			return
		var chart := _chart_rect()

		# Parchment sea wash and a faint graticule.
		draw_rect(chart, _sea(0.17), true)
		for i in range(1, 8):
			var gx := chart.position.x + chart.size.x * float(i) / 8.0
			draw_line(Vector2(gx, chart.position.y), Vector2(gx, chart.end.y), _ink(0.05), 1.0)
		for j in range(1, 4):
			var gy := chart.position.y + chart.size.y * float(j) / 4.0
			draw_line(Vector2(chart.position.x, gy), Vector2(chart.end.x, gy), _ink(0.05), 1.0)

		var coast_map := PackedVector2Array()
		for wpt in COAST_WORLD:
			coast_map.append(world_to_chart(wpt.x, wpt.y))

		# Water-lining: parallel echoes of the coast fading into the bay.
		var lining: Array[float] = [5.0, 10.0, 15.0, 20.0]
		for i in range(lining.size()):
			var pts := PackedVector2Array()
			for pt in coast_map:
				pts.append(pt + Vector2(0.0, lining[i]))
			draw_polyline(pts, _sea(0.30 - float(i) * 0.06), 1.4, true)

		for wave in WAVES:
			var wp := Vector2(chart.position.x + wave.x * chart.size.x, chart.position.y + wave.y * chart.size.y)
			_draw_wave(wp, 7.5 * wave.z, 2.4 * wave.z)
		for sounding in SOUNDINGS:
			var sp := Vector2(chart.position.x + sounding.x * chart.size.x, chart.position.y + sounding.y * chart.size.y)
			_draw_text_center(BODY, str(int(sounding.z)), sp.x, sp.y, 9, HarborHUD.INK_MUTED, false)

		if harbor_id != SimHarbor.HOME:
			_draw_land(coast_map)
			_draw_branch()
			_draw_boat()
			_draw_compass(chart)
			_draw_cartouche(chart)
			_draw_frame(chart)
			return
		if tier >= 3:
			_draw_breakwater(chart)
		_draw_land(coast_map)
		var isle := world_to_chart(-2.2, -7.4)
		_draw_text_center(BODY, "SKARRA ISLE", isle.x, isle.y, 9, _ink(0.45), false)
		if tier >= 2:
			_draw_quay_wall()
		_draw_pier()
		if tier >= 4:
			_draw_ferry_pier()
		if tier >= 2:
			_draw_crane()
		_draw_pines()
		_draw_lighthouse(world_to_chart(-10.6, -2.2))
		_draw_boat()
		_draw_compass(chart)
		_draw_cartouche(chart)
		_draw_frame(chart)


	## Branch plan: the shared quay and finger pier, one jetty per extra berth,
	## and the landmark that tells the two harbors apart.
	func _draw_branch() -> void:
		var isle := world_to_chart(0.0, -5.4)
		_draw_text_center(BODY, Loc.t(isle_name).to_upper(), isle.x, isle.y, 9, _ink(0.45), false)
		var brick := harbor_id == "saltbridge"
		var d := BranchSet.DECK_RECT
		var f := BranchSet.FINGER_RECT
		_draw_planks(_world_rect(f.position.x, f.position.y, f.end.x, f.end.y), HarborArt.TIMBER_LIGHT)
		_draw_planks(_world_rect(d.position.x, d.position.y, d.end.x, d.end.y), HarborArt.STONE if brick else HarborArt.TIMBER_LIGHT)
		if tier >= 2:
			_draw_planks(_world_rect(-10.8, 1.0, -7.6, 2.4) if not brick else _world_rect(6.4, 2.75, 10.8, 3.9), HarborArt.TIMBER_LIGHT)
		if brick:
			# Town row and the cannery stack behind the quay.
			var walls: Array[Color] = [HarborArt.SHED_RED, HarborArt.SHED_OCHRE, HarborArt.CREAM, HarborArt.SHED_SLATE, HarborArt.SHED_RED]
			for i in walls.size():
				_draw_house(world_to_chart(-11.6 + float(i) * 2.3, -7.4), walls[i])
			var stack := world_to_chart(9.6, -7.2)
			draw_rect(Rect2(stack + Vector2(-13.0, -8.0), Vector2(26.0, 9.0)), HarborArt.SHED_RED, true)
			draw_rect(Rect2(stack + Vector2(-13.0, -8.0), Vector2(26.0, 9.0)), _ink(0.7), false, 1.2)
			draw_rect(Rect2(stack + Vector2(5.0, -17.0), Vector2(4.0, 9.0)), _ink(0.8), true)
		else:
			for spot: Vector2 in [Vector2(-10.8, -6.6), Vector2(-7.4, -8.3), Vector2(9.8, -6.9), Vector2(11.8, -8.0)]:
				var c := world_to_chart(spot.x, spot.y)
				draw_colored_polygon(_ellipse(c, 9.0, 4.2), HarborArt.STONE)
				draw_colored_polygon(_ellipse(c + Vector2(-1.5, -1.5), 5.5, 2.2), HarborArt.STONE.lightened(0.2))
			_draw_lighthouse(world_to_chart(3.9, -6.6))


	func _draw_planks(r: Rect2, col: Color) -> void:
		draw_rect(r, Color(col, 0.76), true)
		var y := r.position.y + 5.0
		while y < r.end.y - 2.0:
			draw_line(Vector2(r.position.x + 1.0, y), Vector2(r.end.x - 1.0, y), Color(HarborArt.TIMBER_DARK, 0.26), 1.0)
			y += 5.0
		draw_rect(r, _ink(0.75), false, 1.4)


	func _draw_house(c: Vector2, wall: Color) -> void:
		var body := Rect2(c + Vector2(-7.0, -6.0), Vector2(14.0, 7.0))
		draw_rect(body, wall, true)
		draw_rect(body, _ink(0.65), false, 1.1)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-8.5, -6.0), c + Vector2(8.5, -6.0), c + Vector2(0.0, -12.0)]), HarborArt.ROOF_DARK)


	func _draw_wave(center: Vector2, half_w: float, amp: float, alpha: float = 0.52) -> void:
		var pts := PackedVector2Array([
			center + Vector2(-half_w, 0.0), center + Vector2(-half_w * 0.5, -amp),
			center, center + Vector2(half_w * 0.5, amp), center + Vector2(half_w, 0.0),
		])
		draw_polyline(pts, _sea(alpha), 1.4, true)


	func _draw_text_left(font: Font, text: String, pos: Vector2, px: int, col: Color, halo: bool = true) -> void:
		text = Loc.t(text)
		if halo:
			draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px, 4, _halo())
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px, col)


	func _draw_text_center(font: Font, text: String, center_x: float, baseline: float, px: int, col: Color, halo: bool = true) -> void:
		text = Loc.t(text)
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x
		var pos := Vector2(center_x - w * 0.5, baseline)
		if halo:
			draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px, 3, _halo())
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px, col)


	func _draw_land(coast_map: PackedVector2Array) -> void:
		var land := PackedVector2Array()
		land.append(world_to_chart(WORLD_MIN_X, WORLD_MIN_Z))
		land.append(world_to_chart(WORLD_MAX_X, WORLD_MIN_Z))
		for i in range(coast_map.size() - 1, -1, -1):
			land.append(coast_map[i])
		draw_colored_polygon(land, HarborArt.CREAM)
		# Sandy lip just inside the shoreline.
		var sand := PackedVector2Array()
		for pt in coast_map:
			sand.append(pt + Vector2(0.0, -3.0))
		draw_polyline(sand, Color(HarborArt.ROPE.r, HarborArt.ROPE.g, HarborArt.ROPE.b, 0.65), 2.6, true)
		draw_polyline(coast_map, _ink(0.8), 1.8, true)


	func _draw_quay_wall() -> void:
		var r := _world_rect(-11.6, -5.45, 11.6, -4.95)
		draw_rect(r, Color(HarborArt.STONE.r, HarborArt.STONE.g, HarborArt.STONE.b, 0.62), true)
		draw_rect(r, _ink(0.55), false, 1.2, true)
		var blocks := 16
		for i in range(1, blocks):
			var x := r.position.x + r.size.x * float(i) / float(blocks)
			draw_line(Vector2(x, r.position.y + 0.6), Vector2(x, r.end.y - 0.6), _ink(0.28), 1.0)


	func _draw_pier() -> void:
		# Gangway from the pier up to the quay.
		var gang := _world_rect(-1.8, -5.05, -0.2, -4.3)
		draw_rect(gang, Color(HarborArt.TIMBER.r, HarborArt.TIMBER.g, HarborArt.TIMBER.b, 0.8), true)
		draw_rect(gang, _ink(0.6), false, 1.0, true)

		var main := _world_rect(-5.5, -4.3, 5.5, 4.3)
		draw_rect(main, Color(HarborArt.TIMBER_LIGHT.r, HarborArt.TIMBER_LIGHT.g, HarborArt.TIMBER_LIGHT.b, 0.68), true)
		var plank := -3.9
		while plank < 4.2:
			var y := world_to_chart(0.0, plank).y
			if y > main.position.y + 1.0 and y < main.end.y - 1.0:
				draw_line(Vector2(main.position.x + 1.0, y), Vector2(main.end.x - 1.0, y), Color(HarborArt.TIMBER_DARK.r, HarborArt.TIMBER_DARK.g, HarborArt.TIMBER_DARK.b, 0.28), 1.0)
			plank += 0.62
		draw_rect(main, _ink(0.75), false, 1.6, true)

		var finger := _world_rect(2.6, 3.3, 5.8, 7.5)
		draw_rect(finger, Color(HarborArt.TIMBER_LIGHT.r, HarborArt.TIMBER_LIGHT.g, HarborArt.TIMBER_LIGHT.b, 0.76), true)
		var fplank := 3.6
		while fplank < 7.4:
			var fy := world_to_chart(0.0, fplank).y
			if fy > finger.position.y + 1.0 and fy < finger.end.y - 1.0:
				draw_line(Vector2(finger.position.x + 1.0, fy), Vector2(finger.end.x - 1.0, fy), Color(HarborArt.TIMBER_DARK.r, HarborArt.TIMBER_DARK.g, HarborArt.TIMBER_DARK.b, 0.28), 1.0)
			fplank += 0.6
		draw_rect(finger, _ink(0.75), false, 1.4, true)

		# Pilings: dark chunky dots along the deck edges.
		for z in [-3.9, -2.4, -0.9, 0.6, 2.1, 3.6]:
			draw_circle(world_to_chart(-5.55, float(z)), 1.8, _ink(0.85))
			draw_circle(world_to_chart(5.55, float(z)), 1.8, _ink(0.85))
		for x in [-4.6, -1.6, 1.4, 4.4]:
			draw_circle(world_to_chart(float(x), 4.35), 1.8, _ink(0.85))
		draw_circle(world_to_chart(2.65, 7.45), 1.7, _ink(0.85))
		draw_circle(world_to_chart(5.75, 7.45), 1.7, _ink(0.85))


	func _draw_crane() -> void:
		var base := world_to_chart(1.2, -5.7)
		draw_line(base, base + Vector2(0.0, -15.0), _ink(0.85), 2.2, true)
		draw_line(base + Vector2(0.0, -15.0), base + Vector2(15.0, -10.0), _ink(0.85), 2.0, true)
		draw_line(base + Vector2(0.0, -15.0), base + Vector2(-6.0, -12.0), _ink(0.8), 1.6, true)
		draw_line(base + Vector2(13.2, -10.5), base + Vector2(13.2, -3.2), _ink(0.6), 1.2, true)
		draw_circle(base + Vector2(13.2, -2.0), 1.9, HarborHUD.ACCENT_ORANGE)


	func _draw_ferry_pier() -> void:
		var pier := _world_rect(9.4, -5.2, 10.9, -0.6)
		draw_rect(pier, Color(HarborArt.TIMBER_LIGHT.r, HarborArt.TIMBER_LIGHT.g, HarborArt.TIMBER_LIGHT.b, 0.74), true)
		var z_plank := -4.4
		while z_plank < -0.8:
			var y := world_to_chart(0.0, z_plank).y
			draw_line(Vector2(pier.position.x + 1.0, y), Vector2(pier.end.x - 1.0, y), Color(HarborArt.TIMBER_DARK.r, HarborArt.TIMBER_DARK.g, HarborArt.TIMBER_DARK.b, 0.28), 1.0)
			z_plank += 0.7
		draw_rect(pier, _ink(0.75), false, 1.4, true)
		# A small ferry at the pier head.
		var p := world_to_chart(10.15, 0.45)
		var hull := PackedVector2Array([p + Vector2(-12.0, 0.0), p + Vector2(12.0, 0.0), p + Vector2(9.0, 5.0), p + Vector2(-9.0, 5.0)])
		draw_colored_polygon(hull, HarborArt.CREAM)
		var outline := PackedVector2Array(hull)
		outline.append(hull[0])
		draw_polyline(outline, _ink(0.8), 1.4, true)
		draw_rect(Rect2(p + Vector2(-5.0, -4.0), Vector2(10.0, 4.0)), HarborArt.SHED_RED, true)
		draw_rect(Rect2(p + Vector2(-1.2, -8.0), Vector2(2.8, 4.0)), _ink(0.85), true)
		draw_line(p + Vector2(0.0, 0.0), p + Vector2(0.0, -6.0), _ink(0.8), 1.2, true)


	func _draw_breakwater(chart: Rect2) -> void:
		var fracs: Array[Vector2] = [
			Vector2(0.965, 0.60), Vector2(0.90, 0.68), Vector2(0.82, 0.73),
			Vector2(0.74, 0.75), Vector2(0.69, 0.76),
		]
		var pts := PackedVector2Array()
		for f in fracs:
			pts.append(Vector2(chart.position.x + f.x * chart.size.x, chart.position.y + f.y * chart.size.y))
		draw_polyline(pts, _ink(0.55), 6.0, true)
		draw_polyline(pts, Color(HarborArt.STONE.r, HarborArt.STONE.g, HarborArt.STONE.b, 0.95), 3.4, true)
		for i in range(pts.size()):
			draw_circle(pts[i], 4.0, Color(HarborArt.STONE.r, HarborArt.STONE.g, HarborArt.STONE.b, 0.95))


	func _ellipse(center: Vector2, rx: float, ry: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in range(14):
			var a := TAU * float(i) / 14.0
			pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
		return pts


	func _draw_lighthouse(c: Vector2) -> void:
		draw_arc(c + Vector2(0.0, 2.0), 16.0, 0.0, TAU, 24, _sea(0.22), 1.0, true)
		draw_arc(c + Vector2(0.0, 2.0), 21.0, 0.0, TAU, 28, _sea(0.13), 1.0, true)
		var rock := _ellipse(c + Vector2(0.0, 2.5), 11.0, 4.6)
		draw_colored_polygon(rock, Color(HarborArt.STONE.r, HarborArt.STONE.g, HarborArt.STONE.b, 0.95))
		var rock_outline := PackedVector2Array(rock)
		rock_outline.append(rock[0])
		draw_polyline(rock_outline, _ink(0.65), 1.2, true)
		var tower := PackedVector2Array([
			c + Vector2(-3.6, 2.0), c + Vector2(3.6, 2.0), c + Vector2(2.2, -11.0), c + Vector2(-2.2, -11.0),
		])
		draw_colored_polygon(tower, HarborArt.CREAM)
		var tower_outline := PackedVector2Array(tower)
		tower_outline.append(tower[0])
		draw_polyline(tower_outline, _ink(0.75), 1.3, true)
		draw_line(c + Vector2(-3.0, -2.6), c + Vector2(3.0, -2.6), HarborArt.SHED_RED, 2.2, true)
		draw_line(c + Vector2(-2.5, -7.0), c + Vector2(2.5, -7.0), HarborArt.SHED_RED, 1.8, true)
		draw_rect(Rect2(c + Vector2(-2.2, -15.2), Vector2(4.4, 4.2)), _ink(0.85), true)
		var lantern := PackedVector2Array([c + Vector2(-2.8, -15.2), c + Vector2(0.0, -19.0), c + Vector2(2.8, -15.2)])
		draw_colored_polygon(lantern, _ink(0.85))
		if lighthouse_lit:
			draw_circle(c + Vector2(0.0, -13.2), 2.0, HarborArt.LANTERN)
			draw_line(c + Vector2(4.0, -13.5), c + Vector2(9.0, -16.5), Color(HarborArt.LANTERN.r, HarborArt.LANTERN.g, HarborArt.LANTERN.b, 0.9), 1.6, true)
			draw_line(c + Vector2(4.0, -12.0), c + Vector2(9.5, -10.5), Color(HarborArt.LANTERN.r, HarborArt.LANTERN.g, HarborArt.LANTERN.b, 0.9), 1.6, true)
		else:
			draw_circle(c + Vector2(0.0, -13.2), 1.6, HarborArt.CREAM)


	func _draw_pines() -> void:
		for spot in PINES:
			var p := world_to_chart(spot.x, spot.y)
			draw_line(p + Vector2(0.0, 1.5), p + Vector2(0.0, -2.0), HarborArt.TIMBER_DARK, 1.8, true)
			var low := PackedVector2Array([p + Vector2(-3.6, -1.5), p + Vector2(3.6, -1.5), p + Vector2(0.0, -7.5)])
			var high := PackedVector2Array([p + Vector2(-2.7, -4.2), p + Vector2(2.7, -4.2), p + Vector2(0.0, -9.6)])
			draw_colored_polygon(low, Color(HarborHUD.GOOD_GREEN.r, HarborHUD.GOOD_GREEN.g, HarborHUD.GOOD_GREEN.b, 0.6))
			draw_colored_polygon(high, Color(HarborHUD.GOOD_GREEN.r * 0.85, HarborHUD.GOOD_GREEN.g * 0.85, HarborHUD.GOOD_GREEN.b * 0.85, 0.75))


	func _draw_boat() -> void:
		var b := world_to_chart(7.6, 1.6)
		_draw_wave(b + Vector2(-16.0, 8.0), 5.0, 1.6, 0.4)
		_draw_wave(b + Vector2(17.0, 6.0), 4.0, 1.3, 0.32)
		var jib := PackedVector2Array([b + Vector2(0.0, -12.0), b + Vector2(0.0, -2.0), b + Vector2(-7.0, -2.0)])
		draw_colored_polygon(jib, HarborArt.CREAM)
		var sail := PackedVector2Array([b + Vector2(2.0, -14.0), b + Vector2(2.0, -2.0), b + Vector2(11.0, -2.0)])
		draw_colored_polygon(sail, HarborArt.CREAM)
		var sail_outline := PackedVector2Array([jib[0], jib[2], jib[1]])
		draw_polyline(sail_outline, _ink(0.7), 1.0, true)
		var main_outline := PackedVector2Array([sail[0], sail[2], sail[1]])
		draw_polyline(main_outline, _ink(0.7), 1.0, true)
		draw_line(b + Vector2(0.5, 0.0), b + Vector2(0.5, -15.0), _ink(0.85), 1.6, true)
		draw_colored_polygon(PackedVector2Array([b + Vector2(0.8, -15.0), b + Vector2(5.2, -13.4), b + Vector2(0.8, -11.8)]), HarborHUD.ACCENT_ORANGE)
		var hull := PackedVector2Array([b + Vector2(-10.0, 0.0), b + Vector2(10.0, 0.0), b + Vector2(7.0, 5.0), b + Vector2(-7.0, 5.0)])
		draw_colored_polygon(hull, HarborArt.SHED_RED)
		var hull_outline := PackedVector2Array(hull)
		hull_outline.append(hull[0])
		draw_polyline(hull_outline, _ink(0.75), 1.3, true)


	func _draw_compass(chart: Rect2) -> void:
		var c := Vector2(chart.end.x - 30.0, chart.end.y - 36.0)
		var r := 16.0
		draw_arc(c, r, 0.0, TAU, 28, _ink(0.45), 1.2, true)
		draw_arc(c, r - 4.0, 0.0, TAU, 24, _ink(0.18), 1.0, true)
		for i in range(8):
			var ang := -PI * 0.5 + float(i) * PI * 0.25
			var dir := Vector2(cos(ang), sin(ang))
			var perp := Vector2(-dir.y, dir.x)
			var is_long := i % 2 == 0
			var length := r - 2.0 if is_long else r * 0.5
			var half := 3.2 if is_long else 2.0
			var ray := PackedVector2Array([c + perp * half, c + dir * length, c - perp * half])
			var col := _ink(0.62)
			if is_long:
				col = HarborHUD.ACCENT_ORANGE if i == 0 else _ink(0.62)
			else:
				col = _ink(0.32)
			draw_colored_polygon(ray, col)
		draw_circle(c, 2.2, HarborArt.CREAM)
		draw_arc(c, 2.2, 0.0, TAU, 12, _ink(0.5), 1.0, true)
		_draw_text_center(HEADING, "N", c.x, c.y - r - 4.0, 10, _ink(0.85), false)


	func _draw_cartouche(chart: Rect2) -> void:
		var x := chart.position.x + 10.0
		var bottom := chart.end.y - 8.0
		_draw_text_left(BODY, Loc.f("Tier %d of %d", [tier, tier_count]), Vector2(x, bottom - 34.0), 11, HarborHUD.INK_MUTED)
		_draw_text_left(HEADING, tier_name, Vector2(x, bottom - 17.0), 16, HarborHUD.ACCENT_ORANGE)
		_draw_text_left(BODY, Loc.f("%d of %d plots open", [open_count, total_plots]), Vector2(x, bottom), 12, HudIcons.INK)


	func _draw_frame(chart: Rect2) -> void:
		var outer := chart.grow(FRAME_OUT)
		var inner := chart.grow(1.5)
		draw_rect(outer, _ink(0.55), false, 1.6, true)
		draw_rect(inner, _ink(0.28), false, 1.0, true)
		var step := 22.0
		var tx := outer.position.x + step
		while tx < outer.end.x - 4.0:
			draw_line(Vector2(tx, outer.position.y), Vector2(tx, outer.position.y + 3.0), _ink(0.4), 1.0)
			draw_line(Vector2(tx, outer.end.y), Vector2(tx, outer.end.y - 3.0), _ink(0.4), 1.0)
			tx += step
		var ty := outer.position.y + step
		while ty < outer.end.y - 4.0:
			draw_line(Vector2(outer.position.x, ty), Vector2(outer.position.x + 3.0, ty), _ink(0.4), 1.0)
			draw_line(Vector2(outer.end.x, ty), Vector2(outer.end.x - 3.0, ty), _ink(0.4), 1.0)
			ty += step

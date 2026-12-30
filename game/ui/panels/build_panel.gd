class_name BuildPanel
extends HudPanel
## Harbor Board redesigned as a builder's sign with pinned plans (#246):
## yellow painted boards framed in wood, shared Alfa Slab One title + timber
## tab strip (Plots | Harbor tier) + close button.
## - Plots tab: rendered harbor site plan with distinct state pins + paper card
##   for the selected plot (free, built, smokehouse, or locked).
## - Harbor tier tab: side-by-side tier comparison table + Next tier / Builders
##   on site / Top tier card.
## Keeps panel_id "build" and stable node names for tests and QuestJump.

const MAP_HEIGHT := 184.0
const PAPER_DIVIDER := Color("#C9B896")
const SELECT_BG := Color("#FFF7DC")
const BUILD_CARD_BG := Color("#F6EFE0")
const BAR_BG := Color("#DFD1B8")
const GOOD_COL := Color("#1E6B47")
const GOOD_COL_CB := Color("#1F5C99")
const WARN_COL := Color("#A92B20")
const WARN_COL_CB := Color("#9A5B00")

var _tab: String = "plots" # "plots" | "tier"
var _selected_plot: String = "a"
var _selected_building: String = ""
var _last_tier_seen: int = 0
var _pending_pop: bool = false


func _init() -> void:
	panel_id = "build"


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	super.setup(p_hud, p_sim)
	use_object_shell("painted_boards", "painted_boards", {"frame_pad": 12.0, "body_pad_x": 12.0, "body_pad_y": 8.0})


func get_title() -> String:
	return "Harbor Board"


func get_tab() -> String:
	return _tab


func set_tab(tab_id: String) -> void:
	if tab_id != "plots" and tab_id != "tier":
		return
	_tab = tab_id
	if visible:
		refresh()


## Selects a plot pin and switches to the Plots tab; persists across refresh/reopen.
func select_plot(plot_id: String) -> void:
	if sim == null or sim.get_plot(plot_id).is_empty():
		return
	_selected_plot = plot_id
	_tab = "plots"
	if visible:
		refresh()
		_focus_pin.call_deferred(plot_id)


## Selects a building option on the current free plot.
func select_building(building_id: String) -> void:
	_selected_building = building_id
	if visible:
		refresh()


func _focus_pin(plot_id: String) -> void:
	if not visible or content == null or not is_inside_tree():
		return
	var pin := content.find_child("PlotPin_%s" % plot_id, true, false) as Button
	if pin != null and pin.is_visible_in_tree() and not pin.disabled and pin.get_focus_mode_with_override() != Control.FOCUS_NONE and get_viewport().gui_get_focus_owner() != pin:
		pin.grab_focus()


func _state_signature() -> String:
	if sim == null:
		return ""
	var h := sim.view_harbor()
	var cons := sim.get_construction() if sim.is_constructing() else {}
	var parts := PackedStringArray([
		h.id, _tab, _selected_plot, _selected_building,
		"%.2f" % sim.money, "%.2f" % sim.reputation, str(sim.know_how),
		str(sim.get_harbor_tier()), "1" if sim.is_constructing() else "0",
		str(int(cons.get("days_left", 0))), str(int(cons.get("days_total", 0))),
		str(sim.unlocks.opened.size()), str(sim.story.completed_chapters.size()),
		sim.story.active_chapter, sim.story.chapter,
		str(sim.layout.to_dict()), str(sim.unlocks.to_dict()),
		"1" if panel_colorblind() else "0", panel_locale(),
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
	_clear_slot(top_slot)
	_clear_slot(bottom_slot)
	if bottom_slot != null:
		bottom_slot.visible = false
	content.add_theme_constant_override("separation", 8)

	var tier_num := sim.get_harbor_tier()
	if visible and _last_tier_seen != 0 and _last_tier_seen != tier_num:
		_last_tier_seen = tier_num
		if not _pending_pop:
			_pending_pop = true
			_play_tier_pop.call_deferred()
	else:
		_last_tier_seen = tier_num

	_build_tabs()
	if _tab == "tier":
		_build_tier_tab()
	else:
		_build_plots_tab()


func _clear_slot(slot: VBoxContainer) -> void:
	if slot == null:
		return
	for c in slot.get_children():
		slot.remove_child(c)
		c.queue_free()


func _build_tabs() -> void:
	var host: VBoxContainer = top_slot if top_slot != null else content
	var tabs := [
		["plots", "Plots"],
		["tier", "Harbor tier"],
	]
	host.add_child(HarborKit.make_tab_strip(tabs, _tab, func(tid: String) -> void:
		_tab = tid
		refresh()
	, "HarborBoardTab"))


func _play_tier_pop() -> void:
	_pending_pop = false
	await get_tree().process_frame
	if not is_inside_tree() or content == null or HudMotion.is_reduced(self):
		return
	var target := content.get_child(0) as Control if content.get_child_count() > 0 else null
	if target == null or not target.is_inside_tree() or not target.is_visible_in_tree():
		return
	target.pivot_offset = target.size * 0.5
	target.scale = Vector2(0.95, 0.95)
	var tw := target.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(target, "scale", Vector2.ONE, 0.26)


# ===========================================================================
# TAB 1: PLOTS (Site plan + Selected plot paper card)
# ===========================================================================

func _build_plots_tab() -> void:
	var plots := sim.get_plots()
	if plots.is_empty():
		add_label("No harbor plots to show.", HarborKit.INK_MUTED_DARK)
		return
	var selected := _plot_or_empty(plots, _selected_plot)
	if selected.is_empty():
		_selected_plot = str(plots[0].get("id", "a"))
		selected = plots[0]

	_build_map_card(plots)
	_build_plot_card(selected)


func _plot_or_empty(plots: Array[Dictionary], plot_id: String) -> Dictionary:
	for plot: Dictionary in plots:
		if str(plot.get("id", "")) == plot_id:
			return plot
	return {}


func _build_map_card(plots: Array[Dictionary]) -> void:
	var built_n := 0
	var free_n := 0
	var locked_n := 0
	for plot: Dictionary in plots:
		if not bool(plot.get("unlocked", false)):
			locked_n += 1
		elif bool(plot.get("built", false)):
			built_n += 1
		else:
			free_n += 1

	var card := PanelContainer.new()
	card.name = "CoveMapCard"
	card.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 8.0, 8.0))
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
	map.bg_texture = _load_board_tex("map_%s.png" % map.harbor_id)
	map.configure(plots, _selected_plot, tier_num, str(tier_info.get("name", "")),
		maxi(sim.get_tiers().size(), tier_num), built_n + free_n,
		sim.town != null and sim.town.is_open("lighthouse"))
	map.plot_selected.connect(select_plot)

	var legend := HBoxContainer.new()
	legend.name = "MapLegend"
	legend.add_theme_constant_override("separation", 12)
	col.add_child(legend)
	_add_legend_item(legend, "check", Loc.f("%d built", built_n))
	_add_legend_item(legend, "build", Loc.f("%d free", free_n))
	_add_legend_item(legend, "lock", Loc.f("%d locked", locked_n))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.add_child(sp)
	_paper_lbl(legend, "Pick a pin", 12, false, HarborKit.INK_MUTED_DARK)


func _add_legend_item(parent: HBoxContainer, icon_name: String, text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	var ic := HudPanel.make_icon_rect(icon_name, HarborKit.INK_DARK, 12.0)
	row.add_child(ic)
	_paper_lbl(row, text, 12, true, HarborKit.INK_DARK)


func _build_plot_card(plot: Dictionary) -> void:
	var pid := str(plot.get("id", ""))
	var label := str(plot.get("label", pid.to_upper()))
	var plot_name := str(plot.get("name", "Plot"))
	var unlocked := bool(plot.get("unlocked", false))
	var built := bool(plot.get("built", false))
	var building_id := str(plot.get("building_id", ""))

	var card := PanelContainer.new()
	card.name = "SelectedPlotCard"
	card.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 16.0, 12.0))
	content.add_child(card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	card.add_child(col)

	if not unlocked:
		_build_locked_plot(col, label, plot_name, plot)
	elif built:
		_build_built_plot(col, pid, label, building_id, int(plot.get("level", 1)))
	elif building_id == "smoker":
		_build_smoker_plot(col, label, plot_name)
	else:
		_build_free_plot(col, pid, label, plot_name)


func _build_locked_plot(col: VBoxContainer, label: String, plot_name: String, plot: Dictionary) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	col.add_child(head)
	head.add_child(HudPanel.make_icon_rect("lock", HarborKit.INK_DARK, 20.0))
	var title := _alfa_lbl(head, Loc.f("Plot %s, %s", [label, plot_name]), 17, HarborKit.INK_DARK)
	title.name = "SelectedPlotTitle"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var reason := str(plot.get("locked_reason", "Unlocks at a higher tier"))
	var rlbl := _paper_lbl(col, Loc.f("%s.", reason), 14, true, HarborKit.INK_DARK, true)
	rlbl.name = "LockedReason"

	var unlock_tier := int(plot.get("unlock_tier", 1))
	var unlock_info := sim.get_tier_info(unlock_tier)
	var tier_name := str(unlock_info.get("name", "a higher tier"))
	var hint := Loc.f("Upgrade the harbor to %s to open this plot.", tier_name)
	if sim.is_constructing():
		var cons := sim.get_construction()
		var cinfo: Dictionary = cons.get("info", {}) as Dictionary if cons.get("info", {}) is Dictionary else {}
		if int(cinfo.get("tier", 0)) == unlock_tier:
			hint = Loc.f("%s is under construction, %d day(s) left.", [tier_name, int(cons.get("days_left", 0))])
	_paper_lbl(col, hint, 13, false, HarborKit.INK_MUTED_DARK, true)

	var row := HBoxContainer.new()
	col.add_child(row)
	var go_btn := Button.new()
	go_btn.name = "OpenHarborTierTabBtn"
	go_btn.text = "View Harbor tier"
	go_btn.theme_type_variation = &"HarborButton"
	go_btn.pressed.connect(func() -> void: set_tab("tier"))
	row.add_child(go_btn)


func _build_built_plot(col: VBoxContainer, pid: String, label: String, building_id: String, level: int) -> void:
	var info := sim.get_building_info(building_id)
	var bname := str(info.get("name", "Building"))
	var upgradable := (pid == "b" and building_id == "net_loft") or (pid == "c" and building_id == "cold_store")
	var max_lv := 2 if upgradable else 1

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	col.add_child(top)

	# Large framed building picture on the left (matching mockup 09b)
	var pic := _building_picture(building_id, str(info.get("icon", "build")), Vector2(132, 104))
	top.add_child(pic)

	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 4)
	top.add_child(detail)

	var title := _alfa_lbl(detail, bname, 20, HarborKit.INK_DARK)
	title.name = "SelectedBuildingName"

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 6)
	detail.add_child(sub_row)
	var lv_text := Loc.f("Plot %s, level %d of %d", [label, maxi(1, level), max_lv]) if upgradable else Loc.f("Plot %s, Lv.%d", [label, maxi(1, level)])
	_paper_lbl(sub_row, lv_text, 13, true, HarborKit.INK_MUTED_DARK)
	if upgradable:
		_add_level_pips(sub_row, level, max_lv)

	var effect := str(info.get("effect", ""))
	if effect != "":
		_paper_lbl(detail, effect, 13, false, HarborKit.INK_DARK, true)

	if upgradable:
		detail.add_child(HarborKit.make_dashed_divider(PAPER_DIVIDER, 5.0, 3.0))
		if building_id == "cold_store":
			_paper_lbl(detail, "Days before a fish loses a grade", 12, false, HarborKit.INK_MUTED_DARK)
			var level_factor := sim.difficulty.factor("spoil_days")
			if level < 2:
				var delta := _alfa_lbl(detail, "2 days -> 3 days" if level_factor >= 1.0 else "1 day -> 2 days", 16, HarborKit.INK_DARK)
				delta.name = "UpgradeStatDelta"
			else:
				var dn := _paper_lbl(detail, "3 days per grade (top level)." if level_factor >= 1.0 else "2 days per grade (top level).", 13, true, _good_col())
				dn.name = "UpgradeDoneNote"
		else:
			_paper_lbl(detail, "Crew skill bonus", 12, false, HarborKit.INK_MUTED_DARK)
			if level < 2:
				var delta := _alfa_lbl(detail, "Base -> Sharpened", 16, HarborKit.INK_DARK)
				delta.name = "UpgradeStatDelta"
			else:
				var dn := _paper_lbl(detail, "Crew skill sharpened (top level).", 13, true, _good_col())
				dn.name = "UpgradeDoneNote"

	col.add_child(HarborKit.make_dashed_divider(PAPER_DIVIDER, 6.0, 4.0))

	# Bottom action bar: quiet Open button on left, ONE orange upgrade button on right (if upgradable & Lv.1)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(actions)

	var shortcut := _shortcut_for_building(pid, building_id)
	if not shortcut.is_empty():
		var open_btn := Button.new()
		open_btn.name = "OpenBuildingShortcut"
		open_btn.text = str(shortcut["text"])
		open_btn.theme_type_variation = &"HarborButton"
		open_btn.pressed.connect(func() -> void: hud.open_panel(str(shortcut["panel"])))
		actions.add_child(open_btn)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_child(sp)

	if upgradable and level < 2:
		var is_loft := building_id == "net_loft"
		var cost := int(SimHarborLayout.NET_LOFT_COST if is_loft else SimHarborLayout.COLD_STORE_COST)
		var btn_name := "UpgradeNetLoft" if is_loft else "UpgradeColdStore"
		var can_afford := sim.money >= float(cost)
		if not can_afford:
			_paper_lbl(actions, Loc.f("Need %s", Money.text(cost)), 12, true, _warn_col())
		var up := Button.new()
		up.name = btn_name
		up.text = Loc.f("Upgrade for %s", Money.text(cost))
		up.theme_type_variation = &"HarborPrimaryButton"
		up.disabled = not can_afford
		up.tooltip_text = Loc.f("Need $%d for the %s upgrade (have $%d).", [cost, bname, int(floor(sim.money))]) if not can_afford else Loc.f("Upgrade the %s to Lv.2.", bname)
		up.pressed.connect(_on_upgrade_building.bind(building_id))
		actions.add_child(up)


func _shortcut_for_building(pid: String, building_id: String) -> Dictionary:
	if pid == "b" and building_id == "net_loft":
		return {"text": "Open Net Loft (L)", "panel": "netloft"}
	if pid == "c" and building_id == "cold_store":
		return {"text": "Open Cold Store", "panel": "stock"}
	if pid == "a" and building_id == "office":
		return {"text": "Open Market", "panel": "market"}
	if building_id == "boat_shed":
		return {"text": "Open Boat Shed", "panel": "boatshed"}
	if building_id == "bait_station":
		return {"text": "Open Net Loft (L)", "panel": "netloft"}
	if building_id == "aquarium":
		return {"text": "Open Aquarium", "panel": "aquarium"}
	if building_id == "sales_counter":
		return {"text": "Open Market", "panel": "market"}
	if building_id == "cannery":
		return {"text": "Open Cold Store", "panel": "stock"}
	return {}


func _build_smoker_plot(col: VBoxContainer, label: String, plot_name: String) -> void:
	var info := sim.get_building_info("smoker")
	var cost := int(SimHarborLayout.SMOKER_COST)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	col.add_child(head)
	var title := _alfa_lbl(head, Loc.f("Plot %s, %s", [label, plot_name]), 17, HarborKit.INK_DARK)
	title.name = "SelectedPlotTitle"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	row.add_child(_building_picture("smoker", "build", Vector2(72, 54)))
	var info_col := VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.add_theme_constant_override("separation", 2)
	row.add_child(info_col)
	_paper_lbl(info_col, str(info.get("name", "Smokehouse")), 15, true, HarborKit.INK_DARK)
	_paper_lbl(info_col, str(info.get("effect", "")), 13, false, HarborKit.INK_MUTED_DARK, true)
	_alfa_lbl(row, Money.text(cost), 18, HarborKit.INK_DARK)

	col.add_child(HarborKit.make_dashed_divider(PAPER_DIVIDER, 6.0, 4.0))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(foot)

	var can_afford := sim.money >= float(cost)
	var keep_lbl := _paper_lbl(
		foot,
		Loc.f("You keep %s", Money.text(sim.money - float(cost))) if can_afford else Loc.f("Need %s", Money.text(cost)),
		13, true, HarborKit.INK_DARK if can_afford else _warn_col()
	)
	keep_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var btn := Button.new()
	btn.name = "BuildSmokehouse"
	btn.text = Loc.f("Build for %s", Money.text(cost))
	btn.theme_type_variation = &"HarborPrimaryButton"
	btn.disabled = not can_afford
	btn.tooltip_text = Loc.f("Need $%d for the Smokehouse (have $%d).", [cost, int(floor(sim.money))]) if not can_afford else "Build the Smokehouse on plot D so fresh catch can be smoked."
	btn.pressed.connect(_on_build_smoker)
	foot.add_child(btn)


func _build_free_plot(col: VBoxContainer, pid: String, label: String, plot_name: String) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	col.add_child(head)
	var title := _alfa_lbl(head, Loc.f("Plot %s, %s", [label, plot_name]), 17, HarborKit.INK_DARK)
	title.name = "SelectedPlotTitle"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_paper_lbl(head, "Free plot, pick one building", 12, false, HarborKit.INK_MUTED_DARK)

	var tier := sim.get_harbor_tier()
	var choices: Array[Dictionary] = []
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
		var cost := 0 if legacy_bait else int(entry.get("cost", 0))
		var task_locked := not legacy_bait and not sim.unlocks.is_open("building:" + bid)
		choices.append({
			"entry": entry,
			"id": bid,
			"name": str(entry.get("name", bid)),
			"effect": str(entry.get("effect", "")),
			"icon": str(entry.get("icon", "build")),
			"cost": cost,
			"legacy_bait": legacy_bait,
			"task_locked": task_locked,
		})

	if choices.is_empty():
		_paper_lbl(col, "No new buildings at this tier. Upgrade the harbor to open more.", 13, false, HarborKit.INK_MUTED_DARK, true)
		return

	# Ensure _selected_building points to one of the valid choices (prefer first unlocked choice).
	var sel_choice: Dictionary = {}
	for ch: Dictionary in choices:
		if str(ch["id"]) == _selected_building:
			sel_choice = ch
			break
	if sel_choice.is_empty():
		for ch: Dictionary in choices:
			if not bool(ch["task_locked"]):
				sel_choice = ch
				break
		if sel_choice.is_empty():
			sel_choice = choices[0]
		_selected_building = str(sel_choice["id"])

	# Compare-first list: picture, name, effect (or unlock task + progress), price (mockup 09a)
	var list_box := VBoxContainer.new()
	list_box.name = "FreePlotOptions"
	list_box.add_theme_constant_override("separation", 4)
	col.add_child(list_box)

	for ch: Dictionary in choices:
		var bid := str(ch["id"])
		var is_sel := bid == _selected_building
		var locked := bool(ch["task_locked"])
		var cost := int(ch["cost"])
		var opt_btn := Button.new()
		opt_btn.name = "BuildOption_%s_%s" % [pid, bid]
		opt_btn.flat = true
		opt_btn.focus_mode = Control.FOCUS_ALL
		opt_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opt_btn.custom_minimum_size = Vector2(0, 52)
		opt_btn.tooltip_text = str(ch["effect"])
		opt_btn.add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))
		if is_sel:
			opt_btn.add_theme_stylebox_override("normal", HarborKit.selected_frame_style(SELECT_BG, 6))
			opt_btn.add_theme_stylebox_override("hover", HarborKit.selected_frame_style(SELECT_BG, 6))
			opt_btn.add_theme_stylebox_override("pressed", HarborKit.selected_frame_style(SELECT_BG, 6))
		else:
			var norm := _flat_row_style(Color(0, 0, 0, 0), PAPER_DIVIDER, 1)
			var hov := _flat_row_style(Color("#F3E8CE"), HarborKit.INK_DARK, 1)
			opt_btn.add_theme_stylebox_override("normal", norm)
			opt_btn.add_theme_stylebox_override("hover", hov)
			opt_btn.add_theme_stylebox_override("pressed", hov)
		opt_btn.pressed.connect(func() -> void: select_building(bid))
		list_box.add_child(opt_btn)

		var row := HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.add_theme_constant_override("separation", 8)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pad := MarginContainer.new()
		pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pad.add_theme_constant_override("margin_left", 8)
		pad.add_theme_constant_override("margin_right", 12)
		pad.add_theme_constant_override("margin_top", 4)
		pad.add_theme_constant_override("margin_bottom", 4)
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		opt_btn.add_child(pad)
		pad.add_child(row)

		var thumb := _building_picture(bid, str(ch["icon"]), Vector2(46, 36))
		if locked:
			thumb.modulate = Color(0.72, 0.72, 0.72, 0.75)
		row.add_child(thumb)

		var text_col := VBoxContainer.new()
		text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_col.add_theme_constant_override("separation", 0)
		text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(text_col)

		_paper_lbl(text_col, str(ch["name"]), 14, true, HarborKit.INK_MUTED_DARK if locked else HarborKit.INK_DARK)
		if locked:
			add_task_rows(text_col, sim, "building:" + bid)
		else:
			_paper_lbl(text_col, str(ch["effect"]), 12, false, HarborKit.INK_MUTED_DARK, true)

		var price_lbl := _alfa_lbl(row, Money.text(cost), 17, HarborKit.INK_MUTED_DARK if locked else HarborKit.INK_DARK)
		price_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER

		if is_sel:
			var tick := HarborKit.make_tick_badge(18.0)
			tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(tick)

	col.add_child(HarborKit.make_dashed_divider(PAPER_DIVIDER, 6.0, 4.0))

	# Single primary orange action row at the bottom (mockup 09a)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(foot)

	var sel_id := str(sel_choice["id"])
	var sel_name := str(sel_choice["name"])
	var sel_cost := int(sel_choice["cost"])
	var sel_legacy := bool(sel_choice["legacy_bait"])
	var sel_locked := bool(sel_choice["task_locked"])
	var can_afford := sim.money >= float(sel_cost)
	var disabled := sel_locked or not can_afford

	var status_msg := ""
	if sel_locked:
		status_msg = Loc.f("%s to unlock.", sim.unlocks.reason("building:" + sel_id))
	elif not can_afford:
		status_msg = Loc.f("Need $%d for the %s (have $%d).", [sel_cost, sel_name, int(floor(sim.money))])
	else:
		status_msg = Loc.f("You keep %s", Money.text(sim.money - float(sel_cost)))

	var keep_lbl := _paper_lbl(foot, status_msg, 13, true, _warn_col() if disabled else HarborKit.INK_DARK, true)
	keep_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var build_btn := Button.new()
	build_btn.name = "BuildPlot_%s_%s" % [pid, sel_id]
	build_btn.text = "Place for $0" if sel_legacy else Loc.f("Build for %s", Money.text(sel_cost))
	build_btn.theme_type_variation = &"HarborPrimaryButton"
	build_btn.disabled = disabled
	build_btn.tooltip_text = status_msg if disabled else (Loc.f("Place the %s here.", sel_name) if sel_legacy else Loc.f("Build the %s on plot %s.", [sel_name, label]))
	build_btn.pressed.connect(_on_build_on_plot.bind(pid, sel_id))
	foot.add_child(build_btn)


# ===========================================================================
# TAB 2: HARBOR TIER (4-column comparison + Next / Building / Top card)
# ===========================================================================

func _build_tier_tab() -> void:
	var tiers := sim.get_tiers()
	var cur_tier := sim.get_harbor_tier()
	var next_info := sim.get_next_tier_info()
	var next_tier := int(next_info.get("tier", -1))
	var constructing := sim.is_constructing()

	# 1. Side-by-side tier comparison paper card (mockups 09c & 09d)
	var comp := PanelContainer.new()
	comp.name = "TierComparisonCard"
	comp.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 12.0, 12.0))
	content.add_child(comp)

	var grid := HBoxContainer.new()
	grid.name = "TierLadder"
	grid.add_theme_constant_override("separation", 4)
	comp.add_child(grid)

	# Row-label column on the left
	var labels_col := VBoxContainer.new()
	labels_col.custom_minimum_size = Vector2(68, 0)
	labels_col.add_theme_constant_override("separation", 4)
	grid.add_child(labels_col)
	var img_spacer := Control.new()
	img_spacer.custom_minimum_size = Vector2(0, 82)
	labels_col.add_child(img_spacer)
	for row_name: String in ["Boats", "Plots", "Build time", "Price"]:
		var rl := _paper_lbl(labels_col, row_name, 12, false, HarborKit.INK_MUTED_DARK)
		rl.custom_minimum_size = Vector2(0, 20)
		rl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	for entry: Dictionary in tiers:
		var t := int(entry.get("tier", 1))
		var tname := str(entry.get("name", Loc.f("Tier %d", t)))
		var state := "done" if t < cur_tier else ("current" if t == cur_tier else "upcoming")
		var is_target := (t == next_tier)

		var col_panel := PanelContainer.new()
		col_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_panel.set_meta("tier_state", state)
		if is_target:
			col_panel.add_theme_stylebox_override("panel", HarborKit.selected_frame_style(SELECT_BG, 6))
		else:
			col_panel.add_theme_stylebox_override("panel", _empty_pad_style(4.0, 4.0))
		grid.add_child(col_panel)

		var tcol := VBoxContainer.new()
		tcol.add_theme_constant_override("separation", 4)
		col_panel.add_child(tcol)

		var pic_wrap := Control.new()
		pic_wrap.custom_minimum_size = Vector2(0, 56)
		pic_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tcol.add_child(pic_wrap)
		var ttex := _load_board_tex("tier_%d.png" % t)
		if ttex != null:
			var tr := TextureRect.new()
			tr.texture = ttex
			tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pic_wrap.add_child(tr)
		else:
			var fallback := PanelContainer.new()
			fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			fallback.add_theme_stylebox_override("panel", _flat_row_style(BUILD_CARD_BG, PAPER_DIVIDER, 1))
			var fic := HudPanel.make_icon_rect("harbor", HarborKit.INK_DARK, 24.0)
			fic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			fic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			fallback.add_child(fic)
			pic_wrap.add_child(fallback)
		if is_target:
			var badge := HarborKit.make_tick_badge(16.0)
			badge.position = Vector2(2, 2)
			pic_wrap.add_child(badge)

		var nlbl := _alfa_lbl(tcol, tname, 12, HarborKit.INK_DARK)
		nlbl.name = "LadderName_%d" % t
		nlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nlbl.custom_minimum_size = Vector2(0, 22)

		var berths_val := int(entry.get("berths", t))
		var plots_val := _count_plots_for_tier(t)
		var days_val := int(entry.get("days", 0))
		var cost_val := float(entry.get("cost", 0.0))

		_tier_cell(tcol, str(berths_val), true)
		_tier_cell(tcol, str(plots_val), false)
		_tier_cell(tcol, Loc.f("%d days", days_val) if days_val > 0 else "Starter", false)

		var price_text := ""
		if state == "done":
			price_text = "Built"
		elif state == "current":
			price_text = "You are here"
		elif is_target and constructing:
			price_text = "Paid"
		else:
			price_text = Money.text(cost_val)
		var pl := _tier_cell(tcol, price_text, state == "upcoming")
		pl.name = "LadderState_%d" % t

	# 2. Bottom detail card: Top tier, Builders on site, or Next tier
	if next_info.is_empty():
		_build_top_tier_card()
	elif constructing:
		_build_constructing_card(next_info)
	else:
		_build_next_tier_card(next_info)


func _tier_cell(parent: VBoxContainer, text: String, bold: bool) -> Label:
	var lbl := _paper_lbl(parent, text, 12, bold, HarborKit.INK_DARK)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.custom_minimum_size = Vector2(0, 20)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return lbl


func _build_next_tier_card(next_info: Dictionary) -> void:
	var next_name := str(next_info.get("name", "Next tier"))
	var next_tier := int(next_info.get("tier", sim.get_harbor_tier() + 1))
	var cost := float(next_info.get("cost", 0.0))
	var days := int(next_info.get("days", 0))

	var card := PanelContainer.new()
	card.name = "NextTierCard"
	card.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 16.0, 12.0))
	content.add_child(card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	card.add_child(col)

	var title := _alfa_lbl(col, Loc.f("Next: %s", next_name), 18, HarborKit.INK_DARK)
	title.name = "NextTierTitle"

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 16)
	col.add_child(cols)

	# Left column: What you get
	var get_col := VBoxContainer.new()
	get_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	get_col.add_theme_constant_override("separation", 4)
	cols.add_child(get_col)
	_populate_what_you_get(get_col, next_info, next_tier)

	# Right column: What you need
	var need_col := VBoxContainer.new()
	need_col.name = "TierRequirements"
	need_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	need_col.add_theme_constant_override("separation", 4)
	cols.add_child(need_col)
	_paper_lbl(need_col, "What you need", 13, true, HarborKit.INK_DARK)
	for req: Dictionary in sim.get_tier_requirements():
		_requirement_row(need_col, req)

	col.add_child(HarborKit.make_dashed_divider(PAPER_DIVIDER, 6.0, 4.0))

	# Bottom bar: "You keep $..." left, ONE orange button right (mockup 09c)
	var check := sim.can_upgrade_tier()
	var can_build := bool(check.get("ok", false))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(foot)

	var status_text := Loc.f("You keep %s", Money.text(sim.money - cost)) if can_build else _reasons_text(check, "Requirements are not met yet.")
	var keep_lbl := _paper_lbl(foot, status_text, 13, true, HarborKit.INK_DARK if can_build else _warn_col(), true)
	keep_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var btn := Button.new()
	btn.name = "UpgradeTierButton"
	btn.text = Loc.f("Build for %s", Money.text(cost))
	btn.theme_type_variation = &"HarborPrimaryButton"
	btn.disabled = not can_build
	btn.tooltip_text = status_text if not can_build else Loc.f("Start construction (%d day(s)).", days)
	btn.pressed.connect(_on_upgrade_tier_pressed)
	foot.add_child(btn)


func _build_constructing_card(next_info: Dictionary) -> void:
	var next_name := str(next_info.get("name", "Next tier"))
	var next_tier := int(next_info.get("tier", sim.get_harbor_tier() + 1))
	var cons := sim.get_construction()
	var days_left := int(cons.get("days_left", 0))
	var days_total := maxi(1, int(cons.get("days_total", 1)))
	var done_days := clampi(days_total - days_left, 0, days_total)

	var card := PanelContainer.new()
	card.name = "NextTierCard"
	card.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 16.0, 12.0))
	content.add_child(card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	card.add_child(col)

	var title := _alfa_lbl(col, Loc.f("Next: %s", next_name), 18, HarborKit.INK_DARK)
	title.name = "NextTierTitle"

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 16)
	col.add_child(cols)

	var get_col := VBoxContainer.new()
	get_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	get_col.add_theme_constant_override("separation", 4)
	cols.add_child(get_col)
	_populate_what_you_get(get_col, next_info, next_tier)

	# Right column: Builders on site + large days left + day bar (mockup 09d)
	var build_col := VBoxContainer.new()
	build_col.name = "ConstructionStrip"
	build_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_col.add_theme_constant_override("separation", 6)
	cols.add_child(build_col)

	_paper_lbl(build_col, "Builders on site", 13, true, HarborKit.INK_DARK)
	var left_lbl := _alfa_lbl(build_col, Loc.f("%d day(s) left", days_left), 22, HarborKit.INK_DARK)
	left_lbl.name = "BuildDaysLeft"
	_paper_lbl(build_col, Loc.f("%d of %d days done", [done_days, days_total]), 13, false, HarborKit.INK_MUTED_DARK)

	var bar := ProgressBar.new()
	bar.name = "BuildProgress"
	bar.min_value = 0.0
	bar.max_value = float(days_total)
	bar.value = float(done_days)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_theme_stylebox_override("background", _bar_style(BAR_BG))
	bar.add_theme_stylebox_override("fill", _bar_style(HarborKit.INK_DARK))
	bar.tooltip_text = Loc.f("%s construction: %d of %d days done.", [next_name, done_days, days_total])
	build_col.add_child(bar)

	col.add_child(HarborKit.make_dashed_divider(PAPER_DIVIDER, 6.0, 4.0))
	var ready_date := _ready_date_text(days_left)
	_paper_lbl(col, Loc.f("Ready on %s", ready_date), 13, true, HarborKit.INK_DARK)


func _populate_what_you_get(parent: VBoxContainer, next_info: Dictionary, next_tier: int) -> void:
	_paper_lbl(parent, "What you get", 13, true, HarborKit.INK_DARK)
	var raw_pieces: Variant = next_info.get("set_pieces", [])
	if typeof(raw_pieces) == TYPE_ARRAY:
		for raw_piece in (raw_pieces as Array):
			var pkey := str(raw_piece)
			var pname := str(HarborHUD.TIER_PIECE_NAMES.get(pkey, pkey.capitalize()))
			_paper_lbl(parent, pname, 12, false, HarborKit.INK_DARK)
	var raw_plots: Variant = next_info.get("unlocks_plots", [])
	if typeof(raw_plots) == TYPE_ARRAY:
		for raw_pid in (raw_plots as Array):
			var p := sim.get_plot(str(raw_pid))
			if not p.is_empty():
				_paper_lbl(parent, Loc.f("Plot %s, %s", [str(p.get("label", "")), str(p.get("name", ""))]), 12, false, HarborKit.INK_DARK)
	# Highlight newly unlocked buildings at this tier
	var unlocked_buildings: Array[Dictionary] = []
	for entry: Dictionary in sim.get_buildings():
		if not bool(entry.get("starter", false)) and int(entry.get("unlock_tier", 1)) == next_tier:
			unlocked_buildings.append(entry)
	if not unlocked_buildings.is_empty():
		var first := unlocked_buildings[0]
		var brow := HBoxContainer.new()
		brow.add_theme_constant_override("separation", 6)
		parent.add_child(brow)
		brow.add_child(_building_picture(str(first["id"]), str(first.get("icon", "build")), Vector2(36, 28)))
		var btxt := str(first.get("name", ""))
		if unlocked_buildings.size() > 1:
			btxt = Loc.f("%s +%d more", [btxt, unlocked_buildings.size() - 1])
		var blbl := _paper_lbl(brow, Loc.f("New building: %s", btxt), 12, true, HarborKit.INK_DARK, true)
		blbl.name = "NewBuildingLabel"
		blbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL # or it wraps after every letter


func _build_top_tier_card() -> void:
	var info := sim.get_tier_info()
	var card := PanelContainer.new()
	card.name = "TopTierCard"
	card.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 16.0, 12.0))
	content.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	card.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	col.add_child(head)
	head.add_child(HudPanel.make_icon_rect("lighthouse", _good_col(), 22.0))
	var title := _alfa_lbl(head, Loc.f("Top tier reached: %s", str(info.get("name", "Port"))), 17, HarborKit.INK_DARK)
	title.name = "TopTierTitle"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_paper_lbl(col, "Every plot in the cove is open. Keep the harbor busy." if sim.is_home_view() else Loc.f("%s is fully built out.", sim.view_harbor().name), 13, false, HarborKit.INK_MUTED_DARK, true)


func _requirement_row(parent: VBoxContainer, req: Dictionary) -> void:
	var met := bool(req.get("met", false))
	var row := HBoxContainer.new()
	row.name = "Req_%s" % str(req.get("kind", "req"))
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	row.add_child(HudPanel.make_icon_rect("check" if met else "ring", _good_col() if met else HarborKit.INK_MUTED_DARK, 14.0))
	var lbl := _paper_lbl(row, str(req.get("label", "")), 12, true, HarborKit.INK_DARK)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ctx := _requirement_context(req)
	if ctx != "":
		var ctx_lbl := _paper_lbl(row, ctx, 12, false, _good_col() if met else HarborKit.INK_MUTED_DARK)
		ctx_lbl.name = "ReqContext"


func _requirement_context(req: Dictionary) -> String:
	var kind := str(req.get("kind", ""))
	var met := bool(req.get("met", false))
	if kind == "chapter":
		return "Reached" if met else "Not yet"
	if kind == "money":
		return Loc.f("You have %s", Money.text(float(req.get("current", 0.0))))
	if kind == "reputation":
		return Loc.f("You have %s", _number_text(float(req.get("current", 0.0))))
	return "Met" if met else "Not yet"


func _ready_date_text(days_left: int) -> String:
	var total := sim.calendar.day_of_season + days_left
	var s_idx := sim.calendar.season_index
	var s_len := SimCalendar.DAYS_PER_SEASON
	while total > s_len:
		total -= s_len
		s_idx = (s_idx + 1) % SimCalendar.SEASONS.size()
	return "%s D%d" % [SimCalendar.SEASONS[s_idx], total]


# ===========================================================================
# ACTIONS
# ===========================================================================

func _on_upgrade_tier_pressed() -> void:
	var res := sim.start_tier_upgrade()
	if bool(res.get("ok", false)):
		var info: Dictionary = res.get("info", {}) as Dictionary if res.get("info", {}) is Dictionary else {}
		hud.show_toast(Loc.f("%s construction started.", str(info.get("name", "Harbor"))))
	else:
		hud.show_toast(str(res.get("reason", "Cannot upgrade the harbor.")))
	hud.refresh()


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


func _on_build_smoker() -> void:
	if sim.unlock_smoker():
		hud.show_toast("Built the Smokehouse: fresh catch can be smoked!")
	else:
		hud.show_toast(Loc.f("Need $%d for the Smokehouse (have $%d).", [int(SimHarborLayout.SMOKER_COST), int(floor(sim.money))]))
	hud.refresh()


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


# ===========================================================================
# HELPERS & TOKENS
# ===========================================================================

func _count_plots_for_tier(t: int) -> int:
	var n := 0
	for p: Dictionary in sim.get_plots():
		if int(p.get("unlock_tier", 1)) <= t:
			n += 1
	return n


func _load_board_tex(filename: String) -> Texture2D:
	var path := "res://assets/harbor_board/%s" % filename
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _building_picture(building_id: String, fallback_icon: String, sz: Vector2) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = sz
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", _flat_row_style(Color("#D8E6EA"), PAPER_DIVIDER, 1))
	var tex := _load_board_tex("b_%s.png" % building_id)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(tr)
	else:
		var ic := HudPanel.make_icon_rect(fallback_icon, HarborKit.INK_DARK, minf(sz.x, sz.y) * 0.52)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		frame.add_child(ic)
	return frame


func _add_level_pips(parent: HBoxContainer, level: int, max_lv: int) -> void:
	var box := HBoxContainer.new()
	box.name = "TierPips"
	box.add_theme_constant_override("separation", 4)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	for i in range(max_lv):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(10, 10)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.color = HarborKit.INK_DARK if i < level else PAPER_DIVIDER
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(pip)


func _good_col() -> Color:
	return GOOD_COL_CB if panel_colorblind() else GOOD_COL


func _warn_col() -> Color:
	return WARN_COL_CB if panel_colorblind() else WARN_COL


func _alfa_lbl(parent: Node, text: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", HarborKit.font_alfa())
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _paper_lbl(parent: Node, text: String, sz: int, bold: bool, col: Color, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", HarborKit.font_heading() if bold else HarborKit.font_body())
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _flat_row_style(bg: Color, border: Color, bw: int) -> StyleBoxFlat:
	var key := "row|%s|%s|%d" % [bg.to_html(true), border.to_html(true), bw]
	return get_cached_style(key, func() -> StyleBox:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.draw_center = bg.a > 0.0
		sb.border_color = border
		sb.set_border_width_all(bw)
		sb.set_corner_radius_all(6)
		return sb
	) as StyleBoxFlat


func _empty_pad_style(px: float, py: float) -> StyleBoxEmpty:
	var key := "epad|%.0f|%.0f" % [px, py]
	return get_cached_style(key, func() -> StyleBox:
		var sb := StyleBoxEmpty.new()
		sb.content_margin_left = px
		sb.content_margin_right = px
		sb.content_margin_top = py
		sb.content_margin_bottom = py
		return sb
	) as StyleBoxEmpty


func _bar_style(bg: Color) -> StyleBoxFlat:
	return get_cached_style("bar|" + bg.to_html(true), func() -> StyleBox:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.set_corner_radius_all(4)
		return sb
	) as StyleBoxFlat


func _reasons_text(check: Dictionary, fallback: String) -> String:
	var raw: Variant = check.get("reasons", [])
	var parts: Array[String] = []
	if typeof(raw) == TYPE_ARRAY:
		for r in (raw as Array):
			var s := str(r)
			if s != "":
				parts.append(s)
	return Loc.join(" ", parts) if not parts.is_empty() else fallback


func _number_text(value: float) -> String:
	if is_equal_approx(value, round(value)):
		return str(int(round(value)))
	var text := "%.2f" % value
	while text.ends_with("0"):
		text = text.substr(0, text.length() - 1)
	if text.ends_with("."):
		text = text.substr(0, text.length() - 1)
	return text


# ===========================================================================
# SITE PLAN MAP WITH DISTINCT PLOT PINS
# ===========================================================================

class CoveMap extends Control:
	signal plot_selected(plot_id: String)

	const PIN_SIZE := 28.0
	const PIN_BADGE := 12.0
	const WORLD_MIN_X := -14.0
	const WORLD_MAX_X := 14.0
	const WORLD_MIN_Z := -9.8
	const WORLD_MAX_Z := 7.6
	const CHART_INSET_X := 10.0
	const CHART_INSET_Y := 8.0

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
	var bg_texture: Texture2D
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

	func _plot_world(plot: Dictionary) -> Vector2:
		var raw: Variant = plot.get("position", [])
		if typeof(raw) == TYPE_ARRAY and (raw as Array).size() >= 3:
			var arr := raw as Array
			return Vector2(float(arr[0]), float(arr[2]))
		return Vector2.ZERO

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
		var psize := PIN_SIZE + (4.0 if selected else 0.0)
		pin.custom_minimum_size = Vector2(psize, psize)
		pin.size = Vector2(psize, psize)
		pin.disabled = not unlocked
		pin.focus_mode = Control.FOCUS_ALL if unlocked else Control.FOCUS_NONE
		pin.add_theme_font_override("font", HarborKit.font_alfa() if selected else HarborKit.font_heading())
		pin.add_theme_font_size_override("font_size", 14 if selected else 13)
		pin.add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))

		if state == "locked":
			pin.tooltip_text = Loc.f("Plot %s: %s. Locked: %s.", [label, plot_name, str(plot.get("locked_reason", "Unlocks at a higher tier"))])
		elif state == "built":
			pin.tooltip_text = Loc.f("Plot %s: %s. Built: %s Lv.%d.", [label, plot_name, str(plot.get("building_name", "Building")), int(plot.get("level", 1))])
		elif str(plot.get("building_id", "")) == "smoker":
			pin.tooltip_text = Loc.f("Plot %s: %s. Open plot: build the Smokehouse.", [label, plot_name])
		else:
			pin.tooltip_text = Loc.f("Plot %s: %s. Open plot: choose a building.", [label, plot_name])

		pin.set_meta("plot_id", pid)
		pin.set_meta("state", state)
		pin.set_meta("selected", selected)

		if selected:
			pin.add_theme_stylebox_override("normal", _pin_style(HarborKit.SELECT_YELLOW, HarborKit.INK_DARK, 3))
			pin.add_theme_stylebox_override("hover", _pin_style(HarborKit.SELECT_YELLOW.lightened(0.08), HarborKit.INK_DARK, 3))
			pin.add_theme_stylebox_override("pressed", _pin_style(HarborKit.ORANGE_MAIN, HarborKit.INK_DARK, 2))
			for cname in ["font_color", "font_hover_color", "font_focus_color"]:
				pin.add_theme_color_override(cname, HarborKit.INK_DARK)
			pin.add_theme_color_override("font_pressed_color", Color.WHITE)
		elif state == "built":
			pin.add_theme_stylebox_override("normal", _pin_style(HarborKit.PAPER_BG, HarborKit.INK_DARK, 2))
			pin.add_theme_stylebox_override("hover", _pin_style(Color.WHITE, HarborKit.ORANGE_MAIN, 2))
			pin.add_theme_stylebox_override("pressed", _pin_style(HarborKit.ORANGE_MAIN, HarborKit.INK_DARK, 2))
			for cname in ["font_color", "font_hover_color", "font_focus_color"]:
				pin.add_theme_color_override(cname, HarborKit.INK_DARK)
		elif state == "open":
			pin.add_theme_stylebox_override("normal", _pin_style(Color("#FFFFFF"), HarborKit.ORANGE_MAIN, 2))
			pin.add_theme_stylebox_override("hover", _pin_style(SELECT_BG, HarborKit.INK_DARK, 2))
			pin.add_theme_stylebox_override("pressed", _pin_style(HarborKit.ORANGE_MAIN, HarborKit.INK_DARK, 2))
			for cname in ["font_color", "font_hover_color", "font_focus_color"]:
				pin.add_theme_color_override(cname, HarborKit.INK_DARK)
		else:
			var lstyle := _pin_style(Color("#36454A"), HarborKit.INK_DARK, 1)
			pin.add_theme_stylebox_override("normal", lstyle)
			pin.add_theme_stylebox_override("disabled", lstyle)
			pin.add_theme_stylebox_override("hover", lstyle)
			pin.add_theme_color_override("font_disabled_color", Color("#E6E2D8"))

		var badge := TextureRect.new()
		badge.name = "PinBadge_%s" % pid
		badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge.texture = HudIcons.get_icon(icon, Color("#E6E2D8") if state == "locked" else HarborKit.INK_DARK)
		badge.custom_minimum_size = Vector2(PIN_BADGE, PIN_BADGE)
		badge.size = Vector2(PIN_BADGE, PIN_BADGE)
		badge.position = Vector2(psize - PIN_BADGE, psize - PIN_BADGE)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
		sb.set_corner_radius_all(99)
		sb.anti_aliasing_size = 1.2
		_pin_styles[key] = sb
		return sb

	func _layout_pins() -> void:
		for plot: Dictionary in plots:
			var pid := str(plot.get("id", ""))
			if not _pins.has(pid):
				continue
			var pin := _pins[pid] as Button
			if pin == null:
				continue
			var wp := _plot_world(plot)
			var pt := world_to_chart(wp.x, wp.y)
			pin.position = pt - pin.size * 0.5

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		if bg_texture != null:
			draw_texture_rect(bg_texture, rect, false)
			draw_rect(rect, HarborKit.INK_DARK, false, 1.5)
		else:
			# Clean coastal fallback for branch harbors or missing textures
			draw_rect(rect, Color(0.24, 0.45, 0.51))
			var land_h := size.y * 0.36
			draw_rect(Rect2(0.0, 0.0, size.x, land_h), Color(0.42, 0.56, 0.38))
			draw_rect(Rect2(size.x * 0.25, land_h - 6.0, size.x * 0.5, 16.0), HarborArt.STONE)
			draw_rect(Rect2(size.x * 0.36, land_h + 10.0, size.x * 0.28, size.y * 0.42), HarborArt.TIMBER)
			draw_rect(rect, HarborKit.INK_DARK, false, 1.5)

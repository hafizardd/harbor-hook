class_name BoatShedPanel
extends HudPanel
## The Boat Shed as a labelled blueprint (#230):
## Wood-frame shell over a Prussian-blue 9-slice blueprint grid with three tabs:
##   - Parts: real 3D BoatModel side-elevation blueprint with callouts 1-6,
##     all 6 parts visible in a single comparison table without scrolling, and
##     a cream-paper Before-to-After detail strip pinned at the bottom.
##   - Your fleet: owned boats on cream paper cards with hull condition & Repair.
##   - Buy a boat: 2-column new hull blueprint cards + second-hand listings.

const PART_NAMES := {
	"engine": "Engine",
	"hull": "Hull",
	"sonar": "Sonar",
	"icebox": "Ice box",
	"winch": "Winch",
	"lights": "Lights",
}
const BLUEPRINT_RULE := Color(0.75, 0.88, 1.0, 0.34)
const BLUEPRINT_GOOD := Color("#9AE6B4")
const BLUEPRINT_GOOD_CB := Color("#8FD3FF")
const BLUEPRINT_WARN := Color("#F7C670")
const BLUEPRINT_VIGNETTE_BG := Color("#19497A")

var _tab: String = "parts" # "parts" | "fleet" | "buy"
var _selected_part: String = "engine"
var _selected_boat_id: String = ""


func _init() -> void:
	panel_id = "boatshed"


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	super.setup(p_hud, p_sim)
	use_object_shell("blueprint", "blueprint", {"frame_pad": 12.0, "body_pad_x": 12.0, "body_pad_y": 8.0})


func get_title() -> String:
	return "Boat Shed"


func get_tab() -> String:
	return _tab


func set_tab(tab_id: String) -> void:
	if tab_id != "parts" and tab_id != "fleet" and tab_id != "buy":
		return
	_tab = tab_id
	if visible:
		refresh()


func select_part(slot: String) -> void:
	if not SimFleet.PART_SLOTS.has(slot):
		return
	_selected_part = slot
	if visible:
		refresh()


func select_boat(boat_id: String) -> void:
	_selected_boat_id = boat_id
	if visible:
		refresh()


func _state_signature() -> String:
	if sim == null:
		return ""
	var parts := PackedStringArray([
		sim.view_harbor().id, _tab, _selected_part, _selected_boat_id,
		"%.2f" % sim.money, str(sim.know_how), str(sim.fleet.get_max_berths()),
		str(sim.fleet.to_dict()), str(sim.unlocks.to_dict()),
		str(sim.crew.to_dict()) if sim.crew != null else "",
		str(sim.town.to_dict()) if sim.town != null else "",
		"1" if (sim.town != null and sim.town.is_open("slipway")) else "0",
		"%.2f" % (sim.town.get_shop_discount() if sim.town != null else 0.0),
		"1" if panel_colorblind() else "0", panel_locale(),
	])
	return "|".join(parts)


func _build(_box: VBoxContainer) -> void:
	_clear_slot(top_slot)
	_clear_slot(bottom_slot)
	_ensure_selected_boat()
	_build_tabs()

	match _tab:
		"fleet":
			if bottom_slot != null:
				bottom_slot.visible = false
			content.add_theme_constant_override("separation", 8)
			_build_fleet_tab()
		"buy":
			if bottom_slot != null:
				bottom_slot.visible = false
			content.add_theme_constant_override("separation", 8)
			_build_buy_tab()
		_:
			content.add_theme_constant_override("separation", 4)
			_build_parts_tab()
			if bottom_slot != null:
				bottom_slot.visible = true
				_build_detail_strip(bottom_slot)


func _clear_slot(slot: VBoxContainer) -> void:
	if slot == null:
		return
	for c in slot.get_children():
		slot.remove_child(c)
		c.queue_free()


func _ensure_selected_boat() -> void:
	if sim == null or sim.fleet.boats.is_empty():
		_selected_boat_id = ""
		return
	for b: Dictionary in sim.fleet.boats:
		if str(b.get("id", "")) == _selected_boat_id:
			return
	_selected_boat_id = str(sim.fleet.boats[0].get("id", ""))


func _current_boat() -> Dictionary:
	if sim == null or sim.fleet.boats.is_empty():
		return {}
	for b: Dictionary in sim.fleet.boats:
		if str(b.get("id", "")) == _selected_boat_id:
			return b
	return sim.fleet.boats[0]


func _build_tabs() -> void:
	var host: VBoxContainer = top_slot if top_slot != null else content
	var tabs := [
		["parts", "Parts"],
		["fleet", Loc.f("Your fleet (%d of %d)", [sim.fleet.boats.size(), sim.fleet.get_max_berths()])],
		["buy", "Buy a boat"],
	]
	host.add_child(HarborKit.make_tab_strip(tabs, _tab, func(tid: String) -> void:
		set_tab(tid)
	, "BoatShedTab"))


# ---------------------------------------------------------------------------
# Tab 1: Parts (labelled blueprint + 6-row comparison table + detail strip)
# ---------------------------------------------------------------------------

func _build_parts_tab() -> void:
	var boat := _current_boat()
	var hull_id := str(boat.get("hull", "skiff"))
	var cond := float(boat.get("condition", 100.0))
	var base_hold := int(boat.get("hold_size", 8))
	var hold_bonus := float(sim.fleet.part_stats().get("hold_bonus", 0.0))
	var effective_hold := int(round(float(base_hold) * (1.0 + hold_bonus)))

	# Top Blueprint Row: left info column + right real-3D BoatBlueprintView
	var top_row := HBoxContainer.new()
	top_row.name = "BlueprintHeaderRow"
	top_row.add_theme_constant_override("separation", 8)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(top_row)

	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(158, 0)
	left_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left_col.add_theme_constant_override("separation", 2)
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(left_col)

	var picker := _make_boat_picker()
	left_col.add_child(picker)

	var hull_lbl := _bp_label(left_col, Loc.f("Hull %d%%", int(round(cond))), 13, true, HarborKit.BLUEPRINT_INK)
	hull_lbl.name = "BlueprintHullCondition"
	var hold_lbl := _bp_label(left_col, Loc.f("Holds %d crates", effective_hold), 13, true, HarborKit.BLUEPRINT_INK)
	hold_lbl.name = "BlueprintHoldCount"

	var legend := _bp_label(left_col, "Solid lines: your boat.\nPale lines: what you can add.", 11, false, HarborKit.BLUEPRINT_MUTED, true)
	legend.add_theme_constant_override("line_spacing", -2)
	var fleet_note := _bp_label(left_col, "Parts fit every boat in your fleet.", 11, true, HarborKit.BLUEPRINT_INK, true)
	fleet_note.add_theme_constant_override("line_spacing", -2)

	var bp := BoatBlueprintView.new()
	bp.name = "BoatBlueprint"
	bp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bp.custom_minimum_size = Vector2(260, 112)
	var tiers_now := BoatModel.fleet_tiers(sim.fleet)
	var tiers_next := _next_tiers(tiers_now)
	bp.configure(hull_id, tiers_now, tiers_next, _selected_part, true)
	bp.part_clicked.connect(func(slot: String) -> void:
		select_part(slot)
	)
	top_row.add_child(bp)

	# Comparison Table Header
	var hdr := HBoxContainer.new()
	hdr.name = "PartsTableHeader"
	hdr.add_theme_constant_override("separation", 6)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(hdr)

	var col_effect := _bp_label(hdr, "What the next level gives you", 12, true, HarborKit.BLUEPRINT_INK)
	col_effect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col_have := _bp_label(hdr, "You have", 12, true, HarborKit.BLUEPRINT_INK)
	col_have.custom_minimum_size = Vector2(58, 0)
	col_have.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var col_price := _bp_label(hdr, "Price", 12, true, HarborKit.BLUEPRINT_INK)
	col_price.custom_minimum_size = Vector2(76, 0)
	col_price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var hdr_pad := Control.new()
	hdr_pad.custom_minimum_size = Vector2(10, 0)
	hdr_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(hdr_pad)

	content.add_child(_blueprint_rule(1.5))

	# All 6 part rows visible simultaneously without scrolling
	var list := VBoxContainer.new()
	list.name = "PartsList"
	list.add_theme_constant_override("separation", 0)
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(list)

	for i in range(SimFleet.PART_SLOTS.size()):
		var slot: String = SimFleet.PART_SLOTS[i]
		list.add_child(_part_row(slot, i + 1))


func _make_boat_picker() -> OptionButton:
	var picker := OptionButton.new()
	picker.name = "BoatBlueprintPicker"
	picker.custom_minimum_size = Vector2(148, 28)
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	picker.clip_text = true
	picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	picker.add_theme_font_override("font", HarborKit.font_heading())
	picker.add_theme_font_size_override("font_size", 12)
	for st: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		picker.add_theme_color_override(st, HarborKit.INK_DARK)

	var normal_sb := get_cached_style("picker_normal", func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = HarborKit.PAPER_BG
		s.border_color = Color("#8A7656")
		s.set_border_width_all(1)
		s.border_width_bottom = 2
		s.set_corner_radius_all(6)
		s.content_margin_left = 8.0
		s.content_margin_right = 6.0
		s.content_margin_top = 4.0
		s.content_margin_bottom = 4.0
		return s
	) as StyleBoxFlat
	var hover_sb := get_cached_style("picker_hover", func() -> StyleBox:
		var s := normal_sb.duplicate() as StyleBoxFlat
		s.bg_color = Color.WHITE
		s.border_color = HarborKit.INK_DARK
		return s
	)
	picker.add_theme_stylebox_override("normal", normal_sb)
	picker.add_theme_stylebox_override("hover", hover_sb)
	picker.add_theme_stylebox_override("pressed", hover_sb)
	picker.add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))

	var sel_idx := 0
	for i in range(sim.fleet.boats.size()):
		var b: Dictionary = sim.fleet.boats[i]
		var bid := str(b.get("id", ""))
		var bname := str(b.get("name", bid))
		var berth := int(b.get("berth_index", i)) + 1
		picker.add_item(Loc.f("%s, berth %d", [bname, berth]), i)
		picker.set_item_metadata(i, bid)
		if bid == _selected_boat_id:
			sel_idx = i
	if picker.item_count > 0:
		picker.select(sel_idx)
	picker.item_selected.connect(func(idx: int) -> void:
		var bid := str(picker.get_item_metadata(idx))
		select_boat(bid)
	)
	return picker


func _part_row(slot: String, num: int) -> PanelContainer:
	var selected := slot == _selected_part
	var tier := sim.fleet.part_tier(slot)
	var max_tier := sim.fleet.max_part_tier(slot)
	var next := tier + 1
	var maxed := next > max_tier
	var unlock_key := "part:%s:%d" % [slot, next]
	var locked := (not maxed) and (not sim.unlocks.is_open(unlock_key))
	var cost := 0 if maxed else _part_price(slot, next)

	var inner := Control.new()
	inner.custom_minimum_size = Vector2(0, 23)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.mouse_filter = Control.MOUSE_FILTER_PASS

	var row_bg := PanelContainer.new()
	row_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = HarborKit.PAPER_BG if selected else Color(0, 0, 0, 0)
	bg_sb.draw_center = selected
	if not selected:
		bg_sb.border_width_bottom = 1
		bg_sb.border_color = Color(0.75, 0.88, 1.0, 0.22)
	bg_sb.content_margin_left = 4.0
	bg_sb.content_margin_right = 16.0
	bg_sb.content_margin_top = 0.0
	bg_sb.content_margin_bottom = 0.0
	row_bg.add_theme_stylebox_override("panel", bg_sb)
	inner.add_child(row_bg)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_bg.add_child(hbox)

	var num_badge := PartNumberBadge.new()
	num_badge.number = num
	num_badge.selected = selected
	num_badge.custom_minimum_size = Vector2(20, 20)
	num_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	num_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(num_badge)

	var name_lbl := Label.new()
	name_lbl.text = str(PART_NAMES.get(slot, slot.capitalize()))
	name_lbl.custom_minimum_size = Vector2(72, 0)
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_override("font", HarborKit.font_alfa())
	name_lbl.add_theme_font_size_override("font_size", 13)
	name_lbl.add_theme_color_override("font_color", HarborKit.INK_DARK if selected else HarborKit.BLUEPRINT_INK)
	name_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(name_lbl)

	var summary_box := HBoxContainer.new()
	summary_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_box.add_theme_constant_override("separation", 4)
	summary_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	summary_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(summary_box)

	if locked:
		var lock_ic := TextureRect.new()
		lock_ic.texture = HudIcons.get_icon("lock", HarborKit.INK_MUTED_DARK if selected else HarborKit.BLUEPRINT_MUTED)
		lock_ic.custom_minimum_size = Vector2(12, 12)
		lock_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lock_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		summary_box.add_child(lock_ic)

	var sum_lbl := Label.new()
	sum_lbl.text = _part_next_summary(slot, tier, max_tier)
	sum_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sum_lbl.add_theme_font_override("font", HarborKit.font_body())
	sum_lbl.add_theme_font_size_override("font_size", 12)
	var sum_col: Color
	if selected:
		sum_col = _good_color_light() if maxed else HarborKit.INK_DARK
	else:
		sum_col = _good_color_bp() if maxed else (HarborKit.BLUEPRINT_MUTED if locked else HarborKit.BLUEPRINT_INK)
	sum_lbl.add_theme_color_override("font_color", sum_col)
	sum_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sum_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	summary_box.add_child(sum_lbl)

	var pips := PartTierPips.new()
	pips.name = "TierPips"
	pips.filled_count = tier
	pips.total_count = max_tier
	pips.dark_ink = selected
	pips.custom_minimum_size = Vector2(40, 14)
	pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(pips)

	var price_lbl := Label.new()
	price_lbl.text = "Max" if maxed else Money.text(cost)
	price_lbl.custom_minimum_size = Vector2(62, 0)
	price_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	price_lbl.add_theme_font_override("font", HarborKit.font_alfa())
	price_lbl.add_theme_font_size_override("font_size", 15)
	var price_col: Color
	if selected:
		price_col = _good_color_light() if maxed else HarborKit.INK_DARK
	else:
		price_col = _good_color_bp() if maxed else (HarborKit.BLUEPRINT_MUTED if locked else HarborKit.BLUEPRINT_INK)
	price_lbl.add_theme_color_override("font_color", price_col)
	price_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	price_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(price_lbl)

	# Full-row interactive button for click + keyboard focus (distinct hover vs selected)
	var hit := Button.new()
	hit.name = "PartHit_%s" % slot
	hit.text = ""
	hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var part_idx := SimFleet.PART_SLOTS.find(slot)
	var part_lines: Array[String] = sim.fleet.part_lines()
	hit.tooltip_text = part_lines[part_idx] if part_idx >= 0 and part_idx < part_lines.size() else str(PART_NAMES.get(slot, slot))
	var clear_sb := StyleBoxFlat.new()
	clear_sb.bg_color = Color(0, 0, 0, 0)
	clear_sb.set_corner_radius_all(4)
	var hover_sb := StyleBoxFlat.new()
	hover_sb.bg_color = Color(0.95, 0.98, 1.0, 0.14) if not selected else Color(0.11, 0.17, 0.19, 0.05)
	hover_sb.border_color = Color(0.95, 0.98, 1.0, 0.55) if not selected else Color(0, 0, 0, 0)
	hover_sb.set_border_width_all(1 if not selected else 0)
	hover_sb.set_corner_radius_all(4)
	hit.add_theme_stylebox_override("normal", clear_sb)
	hit.add_theme_stylebox_override("hover", hover_sb)
	hit.add_theme_stylebox_override("pressed", hover_sb)
	hit.add_theme_stylebox_override("hover_pressed", hover_sb)
	hit.add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))
	hit.pressed.connect(func() -> void:
		select_part(slot)
	)
	inner.add_child(hit)

	var wrapped := HarborKit.make_selection_wrapper(inner, selected, HarborKit.PAPER_BG if selected else Color(0, 0, 0, 0))
	wrapped.name = "PartCard_%s" % slot
	wrapped.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return wrapped


func _build_detail_strip(target: VBoxContainer) -> void:
	var slot := _selected_part if SimFleet.PART_SLOTS.has(_selected_part) else "engine"
	var tier := sim.fleet.part_tier(slot)
	var max_tier := sim.fleet.max_part_tier(slot)
	var next := tier + 1
	var maxed := next > max_tier
	var cur_entry: Dictionary = sim.fleet.part_entry(slot, tier)
	var next_entry: Dictionary = cur_entry if maxed else sim.fleet.part_entry(slot, next)
	var unlock_key := "part:%s:%d" % [slot, next]
	var locked := (not maxed) and (not sim.unlocks.is_open(unlock_key))
	var cost := 0 if maxed else _part_price(slot, next)

	var card := PanelContainer.new()
	card.name = "PartDetailStrip"
	card.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 12.0, 8.0))
	target.add_child(card)

	var outer := HBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	outer.alignment = BoxContainer.ALIGNMENT_CENTER
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(outer)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 4)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(left)

	var stats_row := HBoxContainer.new()
	stats_row.name = "PartDetailStats"
	stats_row.add_theme_constant_override("separation", 16)
	stats_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(stats_row)

	var pairs := _part_stat_pairs(slot, cur_entry, next_entry, maxed)
	for pair: Array in pairs:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stats_row.add_child(col)
		var k_lbl := Label.new()
		k_lbl.text = str(pair[0])
		k_lbl.add_theme_font_override("font", HarborKit.font_body())
		k_lbl.add_theme_font_size_override("font_size", 11)
		k_lbl.add_theme_color_override("font_color", HarborKit.INK_MUTED_DARK)
		k_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(k_lbl)
		var v_lbl := Label.new()
		v_lbl.text = str(pair[1])
		v_lbl.add_theme_font_override("font", HarborKit.font_heading())
		v_lbl.add_theme_font_size_override("font_size", 13)
		v_lbl.add_theme_color_override("font_color", HarborKit.INK_DARK)
		v_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(v_lbl)

	if maxed:
		var done_lbl := Label.new()
		done_lbl.name = "PartMaxedLabel"
		done_lbl.text = "Best there is"
		done_lbl.add_theme_font_override("font", HarborKit.font_heading())
		done_lbl.add_theme_font_size_override("font_size", 12)
		done_lbl.add_theme_color_override("font_color", _good_color_light())
		done_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		left.add_child(done_lbl)
	elif locked:
		var tasks_box := VBoxContainer.new()
		tasks_box.name = "PartUnlockTasks"
		tasks_box.add_theme_constant_override("separation", 2)
		tasks_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if HudPanel.add_task_rows(tasks_box, sim, unlock_key):
			left.add_child(tasks_box)
		else:
			tasks_box.free()

	var install := Button.new()
	install.name = "InstallPart_%s" % slot
	install.theme_type_variation = &"HarborMainButton"
	install.custom_minimum_size = Vector2(150, 38)
	install.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if maxed:
		install.text = "Maxed"
		install.disabled = true
		install.tooltip_text = Loc.f("Already the best %s.", Loc.t(str(PART_NAMES.get(slot, slot))))
	else:
		install.text = Loc.f("Install for %s", Money.text(cost))
		if locked:
			install.disabled = true
			install.tooltip_text = Loc.f("%s to unlock.", sim.unlocks.reason(unlock_key))
		elif sim.money < float(cost):
			install.disabled = true
			install.tooltip_text = Loc.f("Need %s.", Money.text(cost))
		else:
			install.disabled = false
			install.tooltip_text = Loc.f("Install the %s.", Loc.t(str(next_entry.get("name", slot))))
		install.pressed.connect(func() -> void:
			var res := sim.fleet.install_part(slot)
			hud.show_toast(Loc.f("Installed %s.", Loc.t(str(res.get("name", slot)))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot install")))
			refresh()
		)
	outer.add_child(install)


# ---------------------------------------------------------------------------
# Tab 2: Your Fleet
# ---------------------------------------------------------------------------

func _build_fleet_tab() -> void:
	if sim.is_home_view() and sim.layout.has_building("boat_shed"):
		_add_blueprint_notice(
			Loc.t("Boat Shed: repairs -20%, berthed boats recover +2% hull/day"),
			"boat",
			_good_color_bp()
		)
	var mech := sim.crew.mechanic_effects()
	if bool(mech["has_mechanic"]):
		_add_blueprint_notice(
			Loc.f("Mechanic: repairs %d%%, breakdowns %d%%", [
				int(round(float(mech["repair_cost_mult"]) * 100.0)),
				int(round(float(mech["breakdown_mult"]) * 100.0)),
			]),
			"wrench",
			_good_color_bp()
		)
	if sim.town != null and sim.town.is_open("slipway"):
		_add_blueprint_notice(Loc.t("Slipway: repairs at half price"), "wrench", _good_color_bp())

	var hold_bonus := float(sim.fleet.part_stats().get("hold_bonus", 0.0))
	for boat: Dictionary in sim.fleet.boats:
		var bid := str(boat["id"])
		var hull_id := str(boat.get("hull", "skiff"))
		var hull := sim.fleet.get_hull_info(hull_id)
		var cond := float(boat.get("condition", 100.0))
		var at_sea := sim.fleet.is_boat_at_sea(bid)
		var eff_hold := int(round(float(boat.get("hold_size", 8)) * (1.0 + hold_bonus)))

		var card := PanelContainer.new()
		card.name = "OwnedBoat_%s" % bid
		card.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 12.0, 12.0))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(row)

		var badge := PanelContainer.new()
		badge.custom_minimum_size = Vector2(44, 44)
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var badge_sb := StyleBoxFlat.new()
		badge_sb.bg_color = BLUEPRINT_VIGNETTE_BG
		badge_sb.border_color = Color("#0F3255")
		badge_sb.set_border_width_all(1)
		badge_sb.set_corner_radius_all(6)
		badge_sb.content_margin_left = 8.0
		badge_sb.content_margin_right = 8.0
		badge_sb.content_margin_top = 8.0
		badge_sb.content_margin_bottom = 8.0
		badge.add_theme_stylebox_override("panel", badge_sb)
		var ic := TextureRect.new()
		ic.texture = HudIcons.get_icon("boat", HarborKit.BLUEPRINT_INK)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(ic)
		row.add_child(badge)

		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 4)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(col)

		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(head)

		var bname := str(boat.get("name", bid))
		var t := Label.new()
		t.text = bname
		t.add_theme_font_override("font", HarborKit.font_alfa())
		t.add_theme_font_size_override("font_size", 15)
		t.add_theme_color_override("font_color", HarborKit.INK_DARK)
		head.add_child(t)

		var hname := str(hull.get("name", "Skiff"))
		if hname.to_lower() != bname.to_lower():
			var htag := _paper_label(head, hname, 12, false, HarborKit.INK_MUTED_DARK)
			htag.size_flags_vertical = Control.SIZE_SHRINK_CENTER

		var berth_lbl := _paper_label(head, Loc.f("Berth %d", int(boat.get("berth_index", 0)) + 1), 12, true, HudIcons.TEAL)
		berth_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER

		if at_sea:
			var sea_lbl := _paper_label(head, "At sea", 12, true, HarborKit.ORANGE_MAIN)
			sea_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER

		var bar := ProgressBar.new()
		bar.max_value = 100.0
		bar.value = cond
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 8)
		var bar_bg := StyleBoxFlat.new()
		bar_bg.bg_color = Color("#D8CEBC")
		bar_bg.set_corner_radius_all(4)
		var bar_fg := StyleBoxFlat.new()
		bar_fg.bg_color = _cond_color(cond)
		bar_fg.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("background", bar_bg)
		bar.add_theme_stylebox_override("fill", bar_fg)
		col.add_child(bar)

		var stats_row := HBoxContainer.new()
		stats_row.add_theme_constant_override("separation", 12)
		stats_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(stats_row)
		_paper_label(stats_row, Loc.f("%d%% hull", int(round(cond))), 12, true, HarborKit.INK_DARK)
		_paper_label(stats_row, Loc.f("Holds %d crates", eff_hold), 12, false, HarborKit.INK_MUTED_DARK)
		_paper_label(stats_row, Loc.f("Min %d crew", int(boat.get("min_deckhands", 0))), 12, false, HarborKit.INK_MUTED_DARK)

		var rep_cost := sim.fleet.get_repair_cost(bid)
		var rep := Button.new()
		rep.name = "RepairBoat_%s" % bid
		rep.theme_type_variation = &"HarborButton"
		rep.icon = HudIcons.get_icon("wrench", HarborKit.INK_DARK)
		rep.add_theme_constant_override("icon_max_width", 14)
		rep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if cond >= 99.9:
			rep.text = "Shipshape"
			rep.disabled = true
			rep.tooltip_text = "Hull is already at full condition."
		elif at_sea:
			rep.text = "At sea"
			rep.disabled = true
			rep.tooltip_text = "Wait for the boat to return to harbor."
		else:
			rep.text = Loc.f("Repair (%s)", Money.text(rep_cost))
			rep.disabled = sim.money < rep_cost
			rep.tooltip_text = Loc.f("Need %s.", Money.text(rep_cost)) if rep.disabled else Loc.f("Repair %s to 100%% hull.", bname)
			rep.pressed.connect(func() -> void:
				var r := sim.fleet.repair_boat(bid)
				hud.show_toast(Loc.f("Repaired %s!", bname) if bool(r.get("ok", false)) else str(r.get("reason", "")))
				refresh()
			)
		row.add_child(rep)
		content.add_child(card)


# ---------------------------------------------------------------------------
# Tab 3: Buy a Boat
# ---------------------------------------------------------------------------

func _build_buy_tab() -> void:
	var has_berth := sim.fleet.free_berth_index() >= 0
	if not has_berth:
		_add_blueprint_notice(Loc.t("No free berth. Upgrade the harbor to open one."), "alert", BLUEPRINT_WARN)

	var grid := GridContainer.new()
	grid.name = "BuyHullsGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	content.add_child(grid)

	var tiers_base := BoatModel.fleet_tiers(sim.fleet)
	for hull: Dictionary in sim.fleet.get_hulls():
		var hid := str(hull["id"])
		var hname := str(hull.get("name", hid.capitalize()))
		var price := float(hull.get("price", 220.0))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.tooltip_text = str(hull.get("description", ""))
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 12.0, 8.0))

		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(col)

		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(head)
		var t := Label.new()
		t.text = hname
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.add_theme_font_override("font", HarborKit.font_alfa())
		t.add_theme_font_size_override("font_size", 16)
		t.add_theme_color_override("font_color", HarborKit.INK_DARK)
		head.add_child(t)
		var p_lbl := Label.new()
		p_lbl.text = Money.text(price)
		p_lbl.add_theme_font_override("font", HarborKit.font_alfa())
		p_lbl.add_theme_font_size_override("font_size", 15)
		p_lbl.add_theme_color_override("font_color", HarborKit.INK_DARK)
		head.add_child(p_lbl)

		# Mini real-model blueprint silhouette vignette
		var plate := PanelContainer.new()
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var plate_sb := StyleBoxFlat.new()
		plate_sb.bg_color = BLUEPRINT_VIGNETTE_BG
		plate_sb.border_color = Color("#123960")
		plate_sb.set_border_width_all(1)
		plate_sb.set_corner_radius_all(6)
		plate_sb.content_margin_left = 4.0
		plate_sb.content_margin_right = 4.0
		plate_sb.content_margin_top = 2.0
		plate_sb.content_margin_bottom = 2.0
		plate.add_theme_stylebox_override("panel", plate_sb)
		var mini_bp := BoatBlueprintView.new()
		mini_bp.custom_minimum_size = Vector2(120, 52)
		mini_bp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mini_bp.configure(hid, tiers_base, tiers_base, "", false)
		plate.add_child(mini_bp)
		col.add_child(plate)

		var specs := VBoxContainer.new()
		specs.add_theme_constant_override("separation", 4)
		specs.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(specs)
		for spec: Array in [
			["crate", Loc.f("Hold %d", int(hull.get("hold_size", 8)))],
			["staff", Loc.f("%d to %d crew", [int(hull.get("min_deckhands", 0)), int(hull.get("max_deckhands", 1))])],
			["wrench", Loc.f("%d part slots", int(hull.get("part_slots", 3)))],
		]:
			var spec_row := ChoiceCard.fact_row(str(spec[0]), str(spec[1]))
			spec_row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			specs.add_child(spec_row)

		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(spacer)

		var buy := Button.new()
		buy.name = "BuyHull_%s" % hid
		buy.theme_type_variation = &"HarborButton"
		buy.text = Loc.f("Buy (%s)", Money.text(price))
		buy.disabled = (not has_berth) or sim.money < price
		buy.tooltip_text = "No free berth" if not has_berth else (Loc.f("Need %s", Money.text(price)) if sim.money < price else Loc.f("Order a new %s", hname))
		if HudPanel.add_task_rows(col, sim, "hull:" + hid):
			buy.disabled = true
			buy.tooltip_text = Loc.f("%s to unlock.", sim.unlocks.reason("hull:" + hid))
		buy.pressed.connect(func() -> void:
			var r := sim.fleet.buy_boat(hid)
			hud.show_toast(Loc.f("Bought %s!", str((r.get("boat", {}) as Dictionary).get("name", hid))) if bool(r.get("ok", false)) else str(r.get("reason", "")))
			refresh()
		)
		col.add_child(buy)
		grid.add_child(card)

	if sim.fleet.used_listings.is_empty():
		return

	var used_hdr := Label.new()
	used_hdr.text = "Second-hand boats"
	used_hdr.add_theme_font_override("font", HarborKit.font_alfa())
	used_hdr.add_theme_font_size_override("font_size", 16)
	used_hdr.add_theme_color_override("font_color", HarborKit.BLUEPRINT_INK)
	content.add_child(used_hdr)

	for item: Dictionary in sim.fleet.used_listings:
		var lid := str(item["id"])
		var price := float(item.get("price", 150.0))
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 12.0, 8.0))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(row)

		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 2)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(col)

		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(head)
		var t := Label.new()
		t.text = Loc.f("%s (%s)", [str(item["name"]), Loc.t(str(item["hull_name"]))])
		t.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		t.add_theme_font_override("font", HarborKit.font_heading())
		t.add_theme_font_size_override("font_size", 14)
		t.add_theme_color_override("font_color", HarborKit.INK_DARK)
		head.add_child(t)
		_paper_label(head, Loc.f("%d%% off", int(item["discount_pct"])), 12, true, _good_color_light())

		_paper_label(col, Loc.f("%d%% hull, was %s", [int(round(float(item["condition"]))), Money.text(float(item["full_price"]))]), 12, false, HarborKit.INK_MUTED_DARK)

		var buy := Button.new()
		buy.name = "BuyUsed_%s" % lid
		buy.theme_type_variation = &"HarborButton"
		buy.text = Loc.f("Buy (%s)", Money.text(price))
		buy.disabled = (not has_berth) or sim.money < price
		buy.tooltip_text = "No free berth" if not has_berth else (Loc.f("Need %s", Money.text(price)) if sim.money < price else Loc.f("Buy %s", str(item["name"])))
		var hull_key := "hull:" + str(item["hull"])
		if HudPanel.add_task_rows(col, sim, hull_key):
			buy.disabled = true
			buy.tooltip_text = Loc.f("%s to unlock.", sim.unlocks.reason(hull_key))
		buy.pressed.connect(func() -> void:
			var r := sim.fleet.buy_used_boat(lid)
			hud.show_toast(Loc.f("Bought %s!", str(item["name"])) if bool(r.get("ok", false)) else str(r.get("reason", "")))
			refresh()
		)
		row.add_child(buy)
		content.add_child(card)


# ---------------------------------------------------------------------------
# Part summaries, Before -> After stats, prices, and color helpers
# ---------------------------------------------------------------------------

func _part_price(slot: String, tier: int) -> int:
	var entry: Dictionary = sim.fleet.part_entry(slot, tier)
	var price := int(entry.get("cost", 0))
	if sim != null and sim.town != null:
		var disc := sim.town.get_shop_discount()
		if disc > 0.0:
			price = maxi(0, int(round(float(price) * (1.0 - disc))))
	return price


func _next_tiers(tiers_now: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for slot: String in SimFleet.PART_SLOTS:
		var max_t := maxi(1, sim.fleet.max_part_tier(slot))
		out[slot] = mini(int(tiers_now.get(slot, 1)) + 1, max_t)
	return out


func _part_next_summary(slot: String, tier: int, max_tier: int) -> String:
	var next := tier + 1
	if next > max_tier:
		return "Best there is"
	var cur: Dictionary = sim.fleet.part_entry(slot, tier)
	var nxt: Dictionary = sim.fleet.part_entry(slot, next)
	match slot:
		"engine":
			var a_t := float(cur.get("time_bonus", 0.0))
			var b_t := float(nxt.get("time_bonus", 0.0))
			if int(nxt.get("travel_days", 1)) <= 0:
				return Loc.f("Same-day travel, +%d s fishing time", int(round(b_t)))
			return Loc.f("+%d s fishing time per trip", int(round(b_t - a_t)))
		"hull":
			var b_h := int(round(float(nxt.get("hold_bonus", 0.0)) * 100.0))
			return Loc.f("+%d%% hold, steadier, safer in storms", b_h)
		"sonar":
			var b_f := int(round((1.0 - float(nxt.get("haul_range", 1.0))) * 100.0))
			return Loc.f("Clearer sonar, %d%% sharper forecast", b_f)
		"icebox":
			if bool(nxt.get("live_well", false)):
				return "Two grades fresher, live well"
			return "Fish land one grade fresher"
		"winch":
			if not bool(cur.get("deep_band", false)) and bool(nxt.get("deep_band", false)):
				return "Fish in deep water, land heavy fish"
			return Loc.f("Land heavy fish +%.1f m farther", float(nxt.get("landing_bonus", 0.0)) * SimFleet.LAND_REACH)
		"lights":
			var b_n := int(round(float(nxt.get("night_bonus", 0.0)) * 100.0))
			if not bool(cur.get("night_trips", false)) and bool(nxt.get("night_trips", false)):
				return Loc.f("Trips at night, +%d%% night catch", b_n)
			return Loc.f("+%d%% night catch", b_n)
	return str(nxt.get("name", slot.capitalize()))


func _part_stat_pairs(slot: String, cur: Dictionary, nxt: Dictionary, maxed: bool) -> Array[Array]:
	var out: Array[Array] = []
	match slot:
		"engine":
			var a_t := int(round(float(cur.get("time_bonus", 0.0))))
			var b_t := int(round(float(nxt.get("time_bonus", 0.0))))
			out.append(["Fishing time", _val_span(Loc.f("+%d s", a_t), Loc.f("+%d s", b_t), maxed)])
			var a_d := int(cur.get("travel_days", 1))
			var b_d := int(nxt.get("travel_days", 1))
			if maxed or a_d != b_d:
				var a_s := Loc.t("Same-day") if a_d <= 0 else Loc.f("%d day", a_d)
				var b_s := Loc.t("Same-day") if b_d <= 0 else Loc.f("%d day", b_d)
				out.append(["Travel", _val_span(a_s, b_s, maxed)])
		"hull":
			var a_r := int(round((1.0 - float(cur.get("rocking", 1.0))) * 100.0))
			var b_r := int(round((1.0 - float(nxt.get("rocking", 1.0))) * 100.0))
			var a_h := int(round(float(cur.get("hold_bonus", 0.0)) * 100.0))
			var b_h := int(round(float(nxt.get("hold_bonus", 0.0)) * 100.0))
			var a_s := int(round(float(cur.get("storm_safety", 0.0)) * 100.0))
			var b_s := int(round(float(nxt.get("storm_safety", 0.0)) * 100.0))
			out.append(["Steadiness", _val_span("%d%%" % a_r, "%d%%" % b_r, maxed)])
			out.append(["Hold size", _val_span("+%d%%" % a_h, "+%d%%" % b_h, maxed)])
			out.append(["Storm safety", _val_span("+%d%%" % a_s, "+%d%%" % b_s, maxed)])
		"sonar":
			var a_d := int(cur.get("detail", 1))
			var b_d := int(nxt.get("detail", 1))
			var a_f := int(round((1.0 - float(cur.get("haul_range", 1.0))) * 100.0))
			var b_f := int(round((1.0 - float(nxt.get("haul_range", 1.0))) * 100.0))
			out.append(["Detail", _val_span(Loc.f("Tier %d", a_d), Loc.f("Tier %d", b_d), maxed)])
			out.append(["Forecast", _val_span("%d%%" % a_f, "%d%%" % b_f, maxed)])
		"icebox":
			var a_g := int(cur.get("grade_tier", 0))
			var b_g := int(nxt.get("grade_tier", 0))
			out.append(["Freshness", _val_span("+%d" % a_g, "+%d" % b_g, maxed)])
			var a_w := bool(cur.get("live_well", false))
			var b_w := bool(nxt.get("live_well", false))
			if maxed or a_w != b_w:
				out.append(["Live well", _val_span(Loc.t("On" if a_w else "Off"), Loc.t("On" if b_w else "Off"), maxed)])
		"winch":
			var a_dp := bool(cur.get("deep_band", false))
			var b_dp := bool(nxt.get("deep_band", false))
			if maxed or a_dp != b_dp:
				out.append(["Deep water", _val_span(Loc.t("Open" if a_dp else "Closed"), Loc.t("Open" if b_dp else "Closed"), maxed)])
			var a_lb := float(cur.get("landing_bonus", 0.0)) * SimFleet.LAND_REACH
			var b_lb := float(nxt.get("landing_bonus", 0.0)) * SimFleet.LAND_REACH
			out.append(["Heavy fish", _val_span(Loc.f("+%.1f m", a_lb), Loc.f("+%.1f m", b_lb), maxed)])
		"lights":
			var a_nt := bool(cur.get("night_trips", false))
			var b_nt := bool(nxt.get("night_trips", false))
			if maxed or a_nt != b_nt:
				out.append(["Night trips", _val_span(Loc.t("Open" if a_nt else "Day only"), Loc.t("Open" if b_nt else "Day only"), maxed)])
			var a_nb := int(round(float(cur.get("night_bonus", 0.0)) * 100.0))
			var b_nb := int(round(float(nxt.get("night_bonus", 0.0)) * 100.0))
			out.append(["Night catch", _val_span("+%d%%" % a_nb, "+%d%%" % b_nb, maxed)])
	return out


func _val_span(a: String, b: String, maxed: bool) -> String:
	if maxed or a == b:
		return a
	return Loc.f("%s to %s", [a, b])


func _add_blueprint_notice(text: String, icon_name: String, accent: Color) -> void:
	var strip := PanelContainer.new()
	var sb := get_cached_style("bp_notice|" + accent.to_html(true), func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0.06, 0.16, 0.28, 0.78)
		s.border_color = Color(accent.r, accent.g, accent.b, 0.72)
		s.set_border_width_all(1)
		s.set_corner_radius_all(6)
		s.content_margin_left = 12.0
		s.content_margin_right = 12.0
		s.content_margin_top = 6.0
		s.content_margin_bottom = 6.0
		return s
	)
	strip.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(row)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon_name, accent)
	ic.custom_minimum_size = Vector2(14, 14)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ic)
	var lbl := _bp_label(row, text, 12, true, accent, true)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(strip)


func _blueprint_rule(thickness: float = 1.0) -> ColorRect:
	var line := ColorRect.new()
	line.color = BLUEPRINT_RULE
	line.custom_minimum_size = Vector2(0, thickness)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _bp_label(parent: Node, text: String, sz: int, heading: bool, color: Color, wrap: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", HarborKit.font_heading() if heading else HarborKit.font_body())
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", color)
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl


func _paper_label(parent: Node, text: String, sz: int, heading: bool, color: Color, wrap: bool = false) -> Label:
	return _bp_label(parent, text, sz, heading, color, wrap)


func _is_colorblind() -> bool:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return false
	var settings := tree.root.get_node_or_null("Settings")
	return settings != null and bool(settings.call("get_value", "assists/colorblind_cues"))


func _good_color_bp() -> Color:
	return BLUEPRINT_GOOD_CB if _is_colorblind() else BLUEPRINT_GOOD


func _good_color_light() -> Color:
	return Color("#1B5A96") if _is_colorblind() else HarborKit.SAFE_GREEN


func _cond_color(cond: float) -> Color:
	var cb := _is_colorblind()
	if cond >= 60.0:
		return Color("#1B5A96") if cb else HarborKit.SAFE_GREEN
	if cond >= 35.0:
		return HudIcons.GOLD
	return Color("#C86400") if cb else HarborKit.WARN_RED


# ---------------------------------------------------------------------------
# Custom-drawn row widgets (zero Unicode glyphs)
# ---------------------------------------------------------------------------

class PartNumberBadge extends Control:
	var number: int = 1
	var selected: bool = false

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.46
		var fill := HarborKit.SELECT_YELLOW if selected else Color("#F6FAFD")
		draw_circle(c, r, fill)
		if selected:
			draw_arc(c, r, 0.0, TAU, 24, HarborKit.INK_DARK, 1.5, true)
		var font := HarborKit.font_heading()
		var fsz := 12
		var s := str(number)
		var ts := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
		draw_string(font, Vector2(c.x - ts.x * 0.5, c.y + font.get_ascent(fsz) * 0.42), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, HarborKit.INK_DARK)


class PartTierPips extends Control:
	var filled_count: int = 1
	var total_count: int = 3
	var dark_ink: bool = false

	func _draw() -> void:
		var n := maxi(1, total_count)
		var sq := 9.0
		var gap := 4.0
		var total_w := float(n) * sq + float(n - 1) * gap
		var x0 := (size.x - total_w) * 0.5
		var y0 := (size.y - sq) * 0.5
		var fill_col := HarborKit.INK_DARK if dark_ink else HarborKit.BLUEPRINT_INK
		var stroke_col := Color(HarborKit.INK_DARK, 0.78) if dark_ink else Color(HarborKit.BLUEPRINT_INK, 0.78)
		for i in range(n):
			var rect := Rect2(x0 + float(i) * (sq + gap), y0, sq, sq)
			if i < filled_count:
				draw_rect(rect, fill_col, true)
			else:
				draw_rect(rect, stroke_col, false, 1.3)

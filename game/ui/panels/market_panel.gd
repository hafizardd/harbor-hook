class_name MarketPanel
extends HudPanel
## Market & Sell as a two-pane counter: a selectable crate list on the left,
## the selected crate's five buyer offers on the right. Hand-caught and alive
## premiums stay visible as tags; locked buyers keep their reason in a tooltip.

const LEFT_W := 154.0
const RIGHT_W := 240.0
const GRADE_COLORS := {
	"A": Color(0.184, 0.561, 0.384),
	"B": Color(0.18, 0.50, 0.54),
	"C": Color(0.78, 0.54, 0.18),
	"D": Color(0.45, 0.48, 0.50),
}
const BUYER_ICONS := {
	"auction": "market",
	"wholesaler": "crate",
	"cafe": "coin",
	"restaurant": "staff",
	"aquarium": "fish",
	"saltbridge_cannery": "crate",
	"tideway_wholesale": "boat",
	"mainland_auction": "market",
	"grand_hotel": "star",
	"keepers_kitchen": "galley",
	"trophy_broker": "trophy",
}
const PLATE_BG := Color(0.97, 0.95, 0.91, 1.0)
const PLATE_SELECTED := Color(1.0, 0.97, 0.90, 1.0)

var _selected_id: int = 0
var _tab: String = "market" # "market" | "stock"
var _keep_quest_crates: bool = true
var _last_bulk_summary: String = ""


func _init() -> void:
	panel_id = "market"
	custom_minimum_size = Vector2(452, 0)


func get_title() -> String:
	return "Market & Cold Store" if _tab == "stock" else "Market & Sell"


func get_tab() -> String:
	return _tab


func set_tab(tab_id: String) -> void:
	_tab = tab_id
	if visible:
		refresh()


## Switches to Market, picks a crate this buyer can buy if available, and pulses
## that buyer's offer card (used by QuestJump).
func highlight_buyer(buyer_id: String) -> void:
	_tab = "market"
	if buyer_id == "":
		if visible:
			refresh()
		return
	var items := _items()
	var target_item_id := _selected_id
	var found := false
	for item: Dictionary in items:
		var q := sim.quote_sale(int(item["id"]), buyer_id, bool(item.get("_smoked", false)))
		if bool(q.get("ok", false)):
			target_item_id = int(item["id"])
			found = true
			break
	if not found and not items.is_empty():
		target_item_id = int(items[0]["id"])
	_selected_id = target_item_id
	if visible:
		refresh()
		if not items.is_empty():
			QuestJump.scroll_and_pulse.call_deferred(self, "OfferCard_%d_%s" % [target_item_id, buyer_id])


## Pulses the Sell All bar briefly (used by QuestJump on open-buyer sell goals).
func highlight_sell_all() -> void:
	_tab = "market"
	if visible:
		refresh()
		QuestJump.scroll_and_pulse.call_deferred(self, "SellAllBar")


func _build(_box: VBoxContainer) -> void:
	_build_tabs()
	if _tab == "stock":
		StockPanel.build_stock_content(content, sim, hud)
		return
	if _last_bulk_summary != "":
		var res_banner := PanelContainer.new()
		res_banner.name = "SellAllResultBanner"
		res_banner.add_theme_stylebox_override("panel", _pill_style(Color(0.86, 0.94, 0.88)))
		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 6)
		res_banner.add_child(rh)
		var rlbl := _label(rh, 11, true, true)
		rlbl.text = _last_bulk_summary
		rlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rlbl.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN)
		var rclose := Button.new()
		rclose.flat = true
		rclose.icon = HudIcons.get_icon("close", HarborHUD.GOOD_GREEN)
		rclose.custom_minimum_size = Vector2(20, 20)
		rclose.add_theme_constant_override("icon_max_width", 11)
		rclose.tooltip_text = "Dismiss summary"
		rclose.pressed.connect(func() -> void:
			_last_bulk_summary = ""
			refresh()
		)
		rh.add_child(rclose)
		content.add_child(res_banner)
	var items := _items()
	if items.is_empty():
		_build_empty()
		return
	_ensure_selection(items)
	_build_summary(items)
	_build_sell_all_bar()
	if sim.aquarium != null and sim.aquarium.is_open():
		var aq_row := HBoxContainer.new()
		aq_row.name = "MarketAquariumIncome"
		aq_row.add_theme_constant_override("separation", 6)
		content.add_child(aq_row)
		var aq_ic := TextureRect.new()
		aq_ic.texture = HudIcons.get_icon("aquarium", HudIcons.TEAL)
		aq_ic.custom_minimum_size = Vector2(14, 14)
		aq_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		aq_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		aq_row.add_child(aq_ic)
		var aq_lbl := _label(aq_row, 11, false)
		aq_lbl.text = "Aquarium income: +$%.0f/d ($%.0f total)" % [sim.aquarium.daily_income, sim.aquarium.total_income]
		aq_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		aq_lbl.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN)
		var aq_btn := Button.new()
		aq_btn.text = "Aquarium"
		aq_btn.custom_minimum_size = Vector2(0, 22)
		aq_btn.add_theme_font_size_override("font_size", 10)
		aq_btn.pressed.connect(func() -> void:
			if hud != null:
				hud.open_panel("aquarium")
		)
		aq_row.add_child(aq_btn)
	var panes := HBoxContainer.new()
	panes.add_theme_constant_override("separation", 6)
	panes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(panes)
	_build_crate_list(panes, items)
	_build_offers(panes, _selected_item(items))


func _build_tabs() -> void:
	var seg_wrap := PanelContainer.new()
	var seg_sb := StyleBoxFlat.new()
	seg_sb.bg_color = Color(0.925, 0.890, 0.820)
	seg_sb.set_corner_radius_all(9)
	seg_sb.content_margin_left = 3.0
	seg_sb.content_margin_right = 3.0
	seg_sb.content_margin_top = 3.0
	seg_sb.content_margin_bottom = 3.0
	seg_wrap.add_theme_stylebox_override("panel", seg_sb)
	content.add_child(seg_wrap)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 3)
	seg_wrap.add_child(tabs)
	for spec in [
		["market", "Market (%d)" % (sim.cold_store.size() + sim.smoked_stock.size())],
		["stock", "Cold Store (%d)" % sim.cold_store.size()],
	]:
		var tid := str(spec[0])
		var active := _tab == tid
		var b := Button.new()
		b.name = "MarketTab_%s" % tid
		b.text = str(spec[1])
		b.toggle_mode = true
		b.button_pressed = active
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 28)
		b.add_theme_font_override("font", HEADING_FONT)
		b.add_theme_font_size_override("font_size", 11)
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(7)
		if active:
			sb.bg_color = Color(1.0, 0.99, 0.96)
			sb.border_color = Color(0.82, 0.74, 0.62)
			sb.set_border_width_all(1)
			sb.border_width_bottom = 2
			for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				b.add_theme_color_override(st, HarborHUD.ACCENT_ORANGE)
		else:
			sb.bg_color = Color(0, 0, 0, 0)
			for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				b.add_theme_color_override(st, HarborHUD.INK_MUTED)
		for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			b.add_theme_stylebox_override(st, sb)
		b.pressed.connect(func() -> void:
			_tab = tid
			refresh()
		)
		tabs.add_child(b)


func _items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for crate in sim.cold_store:
		var item: Dictionary = (crate as Dictionary).duplicate(true)
		item["_smoked"] = false
		out.append(item)
	for smoked in sim.smoked_stock:
		var item: Dictionary = (smoked as Dictionary).duplicate(true)
		item["_smoked"] = true
		out.append(item)
	return out


func _ensure_selection(items: Array[Dictionary]) -> void:
	for item in items:
		if int(item.get("id", 0)) == _selected_id:
			return
	_selected_id = int(items[0].get("id", 0))


func _selected_item(items: Array[Dictionary]) -> Dictionary:
	for item in items:
		if int(item.get("id", 0)) == _selected_id:
			return item
	return items[0] if not items.is_empty() else {}


func _build_empty() -> void:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 8)
	content.add_child(box)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon("fish")
	ic.custom_minimum_size = Vector2(48, 48)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(ic)
	var title := _label(box, 16, true, true)
	title.text = "No stock. Press F to fish or plan a trip."
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub := _label(box, 12, false, true)
	sub.text = "Land hand-caught fish or send the boat from Plan Trip."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", HarborHUD.INK_MUTED)


func _build_summary(items: Array[Dictionary]) -> void:
	var fish := 0
	for item in items:
		fish += int(item.get("qty", 0))
	var best := 0.0
	var selected := _selected_item(items)
	if not selected.is_empty():
		for buyer in sim.buyers:
			var q := sim.quote_sale(int(selected["id"]), str(buyer["id"]), bool(selected.get("_smoked", false)))
			if bool(q.get("ok", false)):
				best = maxf(best, float(q.get("net", 0.0)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	content.add_child(row)
	row.add_child(_summary_chip("crate", "%d crate%s" % [items.size(), "" if items.size() == 1 else "s"]))
	row.add_child(_summary_chip("fish", "%d fish" % fish))
	row.add_child(_summary_chip("coin", "Best $%d" % int(round(best)) if best > 0.0 else "No offers"))


func _summary_chip(icon: String, text: String) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", _pill_style(Color(0.92, 0.88, 0.80)))
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(h)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon)
	ic.custom_minimum_size = Vector2(14, 14)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var lbl := _label(h, 11, true)
	lbl.text = text
	lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	return pill


func _build_sell_all_bar() -> void:
	var plan := sim.market.plan_sell_all(_keep_quest_crates)
	var count := int(plan.get("total_crates", 0))
	var total := float(plan.get("total_net", 0.0))
	var reserved: Array = plan.get("reserved", []) as Array
	var by_buyer: Dictionary = plan.get("by_buyer", {}) as Dictionary
	var deliver_plan := sim.market.plan_deliver_held() if (count == 0 and not reserved.is_empty()) else {}
	var can_deliver := bool(deliver_plan.get("ok", false))

	var bar := PanelContainer.new()
	bar.name = "SellAllBar"
	bar.add_theme_stylebox_override("panel", _plate_style(HarborHUD.ACCENT_ORANGE if (count > 0 or can_deliver) else Color(0.80, 0.70, 0.55)))
	content.add_child(bar)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	bar.add_child(vb)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	vb.add_child(top)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 1)
	top.add_child(info)
	var title := _label(info, 12, true)
	title.add_theme_color_override("font_color", HudIcons.INK)
	var sub := _label(info, 10, false, true)
	if can_deliver:
		var d_name := str(deliver_plan["buyer_name"])
		var d_count := int(deliver_plan["total_crates"])
		var d_total := float(deliver_plan["total_net"])
		title.text = "Deliver to %s" % d_name
		sub.text = "Preview: $%.2f (%d crate%s held for quest)" % [d_total, d_count, "" if d_count == 1 else "s"]
		sub.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN)
		var deliv_btn := Button.new()
		deliv_btn.name = "DeliverHeldButton"
		deliv_btn.text = "Deliver ($%d)" % int(round(d_total))
		deliv_btn.custom_minimum_size = Vector2(104, 30)
		deliv_btn.add_theme_font_size_override("font_size", 11)
		deliv_btn.tooltip_text = "Delivers the held quest crate%s directly to %s." % ["" if d_count == 1 else "s", d_name]
		HarborHUD.style_primary(deliv_btn)
		var dsb := deliv_btn.get_theme_stylebox("normal") as StyleBoxFlat
		if dsb != null:
			dsb.content_margin_left = 10.0
			dsb.content_margin_right = 10.0
			dsb.content_margin_top = 4.0
			dsb.content_margin_bottom = 5.0
			dsb.border_width_bottom = 2
		deliv_btn.pressed.connect(func() -> void:
			var res := sim.market.deliver_held_crates()
			var sold := int(res.get("sold_count", 0))
			if sold > 0:
				_last_bulk_summary = "Delivered %d crate%s (%d fish) to %s for $%.2f" % [
					sold, "" if sold == 1 else "s", int(res.get("fish_count", 0)),
					str(res.get("buyer_name", d_name)), float(res.get("total_net", 0.0)),
				]
				hud.show_toast("Delivered %d crate%s to %s for $%.2f" % [sold, "" if sold == 1 else "s", str(res.get("buyer_name", d_name)), float(res.get("total_net", 0.0))])
			else:
				hud.show_toast(str(res.get("blocked_reason", "Could not deliver crates.")))
			hud.refresh()
		)
		top.add_child(deliv_btn)
	else:
		title.text = "Sell All (Best Price)"
		if count > 0:
			sub.text = "Preview: $%.2f across %d buyer%s (%d crate%s)" % [total, by_buyer.size(), "" if by_buyer.size() == 1 else "s", count, "" if count == 1 else "s"]
			sub.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN)
		elif not reserved.is_empty():
			var why_blocked := str(deliver_plan.get("blocked_reason", ""))
			sub.text = why_blocked if why_blocked != "" else "Every crate is currently held for an active quest."
			sub.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		else:
			sub.text = "Nothing can be sold right now."
			sub.add_theme_color_override("font_color", HarborHUD.INK_MUTED)

		var sell_all := Button.new()
		sell_all.name = "SellAllBestPriceButton"
		sell_all.text = "Sell All ($%d)" % int(round(total)) if count > 0 else "Sell All"
		sell_all.disabled = count == 0
		sell_all.custom_minimum_size = Vector2(104, 30)
		sell_all.add_theme_font_size_override("font_size", 11)
		sell_all.tooltip_text = "Routes each crate to the buyer paying the most right now, accounting for buyer saturation." if count > 0 else "No eligible crates to sell."
		if not sell_all.disabled:
			HarborHUD.style_primary(sell_all)
			var psb := sell_all.get_theme_stylebox("normal") as StyleBoxFlat
			if psb != null:
				psb.content_margin_left = 10.0
				psb.content_margin_right = 10.0
				psb.content_margin_top = 4.0
				psb.content_margin_bottom = 5.0
				psb.border_width_bottom = 2
		sell_all.pressed.connect(func() -> void:
			var res := sim.market.sell_all_best_price(_keep_quest_crates)
			var sold := int(res.get("sold_count", 0))
			if sold > 0:
				var parts: Array[String] = []
				var bb: Dictionary = res.get("by_buyer", {}) as Dictionary
				for bid_var: Variant in bb:
					var st: Dictionary = bb[bid_var] as Dictionary
					parts.append("%s $%.0f" % [str(st["name"]), float(st["net"])])
				var msg := "Sold %d crate%s (%d fish) for $%.2f: %s" % [
					sold, "" if sold == 1 else "s", int(res.get("fish_count", 0)),
					float(res.get("total_net", 0.0)), ", ".join(parts),
				]
				_last_bulk_summary = msg
				hud.show_toast("Sold %d crates for $%.2f" % [sold, float(res.get("total_net", 0.0))])
			else:
				hud.show_toast("Nothing sold.")
			hud.refresh()
		)
		top.add_child(sell_all)

	var keep_row := HBoxContainer.new()
	keep_row.add_theme_constant_override("separation", 6)
	vb.add_child(keep_row)
	var keep_chk := CheckBox.new()
	keep_chk.name = "KeepQuestCratesCheck"
	keep_chk.text = "Hold crates for active quests"
	keep_chk.button_pressed = _keep_quest_crates
	keep_chk.add_theme_font_size_override("font_size", 10)
	var cb_clear := StyleBoxFlat.new()
	cb_clear.bg_color = Color(0, 0, 0, 0)
	cb_clear.set_corner_radius_all(5)
	cb_clear.content_margin_left = 4.0
	cb_clear.content_margin_right = 4.0
	cb_clear.content_margin_top = 1.0
	cb_clear.content_margin_bottom = 1.0
	var cb_hover := cb_clear.duplicate() as StyleBoxFlat
	cb_hover.bg_color = Color(0.925, 0.890, 0.820)
	keep_chk.add_theme_stylebox_override("normal", cb_clear)
	keep_chk.add_theme_stylebox_override("pressed", cb_clear)
	keep_chk.add_theme_stylebox_override("hover", cb_hover)
	keep_chk.add_theme_stylebox_override("hover_pressed", cb_hover)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		keep_chk.add_theme_color_override(st, HarborHUD.INK_MUTED)
	keep_chk.toggled.connect(func(on: bool) -> void:
		_keep_quest_crates = on
		refresh()
	)
	keep_row.add_child(keep_chk)
	if not reserved.is_empty():
		var q_titles: Array[String] = []
		for r_entry: Variant in reserved:
			var qt := str((r_entry as Dictionary).get("quest_title", ""))
			if qt != "" and not q_titles.has(qt):
				q_titles.append(qt)
		var rnote := _label(vb, 10, false, true)
		rnote.text = "Holding %d crate%s for %s" % [reserved.size(), "" if reserved.size() == 1 else "s", ", ".join(q_titles)]
		rnote.add_theme_color_override("font_color", HudIcons.TEAL)


func _build_crate_list(parent: HBoxContainer, items: Array[Dictionary]) -> void:
	var pane := VBoxContainer.new()
	pane.custom_minimum_size = Vector2(LEFT_W, 0)
	pane.add_theme_constant_override("separation", 5)
	parent.add_child(pane)
	var crates_title := _label(pane, 15, true)
	crates_title.text = "Crates"
	crates_title.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	for item in items:
		pane.add_child(_crate_card(item))


func _crate_card(item: Dictionary) -> PanelContainer:
	var selected := int(item.get("id", 0)) == _selected_id
	var grade := str(item.get("grade", "C"))
	var grade_color: Color = GRADE_COLORS.get(grade, GRADE_COLORS["C"])
	var card := PanelContainer.new()
	card.name = "CrateCard_%d" % int(item.get("id", 0))
	card.set_meta("item_id", int(item.get("id", 0)))
	card.set_meta("selected", selected)
	card.custom_minimum_size = Vector2(LEFT_W, 0)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", _crate_style(grade_color, selected))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(col)
	var ribbon := ColorRect.new()
	ribbon.color = grade_color
	ribbon.custom_minimum_size = Vector2(0, 3)
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(ribbon)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	row.add_child(_fish_texture(str(item.get("species_id", "")), 54))
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 1)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(body)
	var name_lbl := _label(body, 12, true)
	name_lbl.text = _item_name(item)
	name_lbl.add_theme_color_override("font_color", Color(0.11, 0.17, 0.19))
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var smoked := bool(item.get("_smoked", false))
	var meta := _label(body, 10, false)
	meta.text = "Smoked, %d fish, %.1f kg" % [int(item.get("qty", 0)), float(item.get("weight_kg", 0.0))] if smoked \
		else "Grade %s, %d fish, %.1f kg" % [grade, int(item.get("qty", 0)), float(item.get("weight_kg", 0.0))]
	meta.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	var badges := HBoxContainer.new()
	badges.add_theme_constant_override("separation", 3)
	badges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(badges)
	if bool(item.get("hand_caught", false)):
		_add_badge(badges, "Hand-caught", HarborHUD.ACCENT_ORANGE, 9)
	if bool(item.get("alive", false)):
		_add_badge(badges, "Alive", HarborHUD.GOOD_GREEN, 9)
	var foot := _label(body, 9, false)
	var days_left := int(item.get("days_until_spoil", 99))
	if smoked:
		foot.text = "Smoked, keeps"
		foot.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	elif days_left <= 1:
		foot.visible = false
		_add_badge(body, "Spoils today!" if days_left <= 0 else "Spoils tomorrow!", HudIcons.RED, 8)
	else:
		foot.text = "Spoils in %dd" % days_left
		foot.add_theme_color_override("font_color", HarborHUD.INK_MUTED)

	var hit := Button.new()
	hit.name = "CrateHit_%d" % int(item.get("id", 0))
	hit.flat = true
	hit.text = ""
	hit.tooltip_text = "Select this crate"
	hit.pressed.connect(func() -> void: _select_crate(int(item.get("id", 0))))
	card.add_child(hit)
	return card


func _select_crate(item_id: int) -> void:
	_selected_id = item_id
	refresh()


func _build_offers(parent: HBoxContainer, item: Dictionary) -> void:
	var pane := VBoxContainer.new()
	pane.custom_minimum_size = Vector2(RIGHT_W, 0)
	pane.add_theme_constant_override("separation", 5)
	parent.add_child(pane)
	if item.is_empty():
		return
	var smoked := bool(item.get("_smoked", false))
	pane.add_child(_selected_header(item, smoked))
	var best := 0.0
	var best_buyer := ""
	for buyer in sim.buyers:
		var bid := str(buyer["id"])
		var q := sim.quote_sale(int(item["id"]), bid, smoked)
		if bool(q.get("ok", false)) and float(q.get("net", 0.0)) > best:
			best = float(q["net"])
			best_buyer = bid
	for buyer in sim.buyers:
		pane.add_child(_offer_card(item, buyer, best, best_buyer))


func _selected_header(item: Dictionary, smoked: bool) -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", _plate_style(GRADE_COLORS.get(str(item.get("grade", "C")), GRADE_COLORS["C"])))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	row.add_child(_fish_texture(str(item.get("species_id", "")), 56))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var title := _label(col, 15, true)
	title.text = _item_name(item)
	title.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	var meta := _label(col, 11, false)
	meta.text = "Smoked, %d fish, %.1f kg" % [int(item.get("qty", 0)), float(item.get("weight_kg", 0.0))] if smoked \
		else "Grade %s, %d fish, %.1f kg" % [str(item.get("grade", "C")), int(item.get("qty", 0)), float(item.get("weight_kg", 0.0))]
	meta.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	var badges := HBoxContainer.new()
	badges.add_theme_constant_override("separation", 3)
	badges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(badges)
	if bool(item.get("hand_caught", false)):
		_add_badge(badges, "Hand-caught", HarborHUD.ACCENT_ORANGE, 9)
	if bool(item.get("alive", false)):
		_add_badge(badges, "Alive", HarborHUD.GOOD_GREEN, 9)
	return box


func _offer_card(item: Dictionary, buyer: Dictionary, best: float, best_buyer: String) -> PanelContainer:
	var bid := str(buyer["id"])
	var smoked := bool(item.get("_smoked", false))
	var iid := int(item["id"])
	var q := sim.quote_sale(iid, bid, smoked)
	var ok := bool(q.get("ok", false))
	var net := float(q.get("net", 0.0))
	var card := PanelContainer.new()
	card.name = "OfferCard_%d_%s" % [iid, bid]
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_theme_stylebox_override("panel", _plate_style(HarborHUD.GOOD_GREEN if ok and bid == best_buyer else Color(0.80, 0.70, 0.55)))
	if not ok:
		card.modulate = Color(1.0, 1.0, 1.0, 0.62)
		card.tooltip_text = str(q.get("reason", "Locked"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	var icon := TextureRect.new()
	icon.texture = HudIcons.get_icon(str(BUYER_ICONS.get(bid, "market")))
	icon.custom_minimum_size = Vector2(20, 20)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var name_lbl := _label(col, 12, true)
	name_lbl.text = str(buyer.get("name", bid.capitalize()))
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var why: Array = q.get("why", [])
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", 4)
	tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(tags)
	if bool(q.get("locked", false)):
		HudPanel.add_task_rows(col, sim, "buyer:" + bid)
	if ok:
		var hand := float(q.get("hand_caught_premium", 0.0)) + float(q.get("angler_hand_premium", 0.0))
		if hand > 0.0:
			_tag(tags, "hand +%d%%" % int(round(hand * 100.0)), HarborHUD.ACCENT_ORANGE)
		var alive := float(q.get("alive_premium", 0.0))
		if alive > 0.0:
			_tag(tags, "alive +%d%%" % int(round(alive * 100.0)), HarborHUD.GOOD_GREEN)

	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 1)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(right)
	if ok and bid == best_buyer:
		var best_pill := PanelContainer.new()
		best_pill.add_theme_stylebox_override("panel", _pill_style(HarborHUD.GOOD_GREEN))
		best_pill.size_flags_horizontal = Control.SIZE_SHRINK_END
		right.add_child(best_pill)
		var best_lbl := _label(best_pill, 8, true)
		best_lbl.text = "Best"
		best_lbl.add_theme_color_override("font_color", Color.WHITE)
	var price := _label(right, 14, true)
	price.text = "$%d" % int(round(net)) if ok else "Locked"
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	price.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE if ok else HarborHUD.INK_MUTED)
	var sell := Button.new()
	sell.name = "Sell_%d_%s" % [iid, bid]
	sell.text = "Sell"
	sell.disabled = not ok
	sell.set_meta("guide_pick", ok and bid == best_buyer)
	sell.custom_minimum_size = Vector2(58, 30)
	sell.tooltip_text = "\n".join(why) + "\n" + str(buyer.get("description", "")) if ok else str(q.get("reason", "Locked"))
	sell.pressed.connect(func() -> void:
		sim.sell_item(iid, bid, smoked)
	)
	right.add_child(sell)
	return card


func _tag(parent: Node, text: String, bg: Color) -> void:
	var pill := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = bg.darkened(0.25)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 1.0
	pill.add_theme_stylebox_override("panel", style)
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(pill)
	var lbl := _label(pill, 8, true)
	lbl.text = text
	lbl.add_theme_color_override("font_color", Color.WHITE)


func _add_badge(parent: Node, text: String, bg: Color, size: int = 10) -> void:
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", _pill_style(bg))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(badge)
	var lbl := _label(badge, size, true)
	lbl.text = text
	lbl.add_theme_color_override("font_color", Color.WHITE)


func _fish_texture(sp_id: String, px: float) -> TextureRect:
	var rect := TextureRect.new()
	var path := "res://assets/fish/%s.png" % sp_id
	if ResourceLoader.exists(path):
		rect.texture = load(path) as Texture2D
	else:
		rect.texture = HudIcons.get_icon("fish")
	rect.custom_minimum_size = Vector2(px, px)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _label(parent: Node, size: int, heading: bool, wrap: bool = false) -> Label:
	var lbl := Label.new()
	if heading:
		lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", size)
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl


func _crate_style(border: Color, selected: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PLATE_SELECTED if selected else PLATE_BG
	sb.border_color = HarborHUD.ACCENT_ORANGE if selected else Color(border.r, border.g, border.b, 0.55)
	sb.border_width_left = 2 if selected else 1
	sb.border_width_top = 2 if selected else 1
	sb.border_width_right = 2 if selected else 1
	sb.border_width_bottom = 3 if selected else 2
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 5.0
	sb.content_margin_right = 5.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 4.0
	sb.anti_aliasing_size = 1.2
	return sb


func _plate_style(border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PLATE_BG
	sb.border_color = Color(border.r, border.g, border.b, 0.55)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 5.0
	sb.anti_aliasing_size = 1.2
	return sb


func _pill_style(bg: Color) -> StyleBoxFlat:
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


## "Golden Mackerel" for a rare morph, plain species name otherwise.
static func _item_name(item: Dictionary) -> String:
	var morph := str(item.get("morph", "normal"))
	var species_name := str(item.get("species_name", "Fish"))
	return "%s %s" % [morph.capitalize(), species_name] if morph != "normal" and morph != "" else species_name

class_name MarketPanel
extends HudPanel
## Market & Sell as a fish-stall chalkboard (#227):
## wood frame + dark matte chalkboard + shared timber tab strip,
## 4-wide wooden fish crate shelf with pagination, best-price-first dotted-leader
## buyer ledger, and a pinned Sell All bar at the bottom.

const CRATES_PER_PAGE := 4
const GRADE_COLORS := {
	"A": Color(0.184, 0.561, 0.384),
	"B": Color(0.18, 0.50, 0.54),
	"C": Color(0.78, 0.54, 0.18),
	"D": Color(0.45, 0.48, 0.50),
}
const CHALK_GOOD := Color("#8CE3AE")
const CHALK_GOOD_CB := Color("#88C8FF")
const CHALK_WARN := Color("#F9A391")
const CHALK_WARN_CB := Color("#F5BE58")

var _selected_id: int = 0
var _tab: String = "market" # "market" | "stock"
var _crate_page: int = 0
var _stock_page: int = 0
var _keep_quest_crates: bool = true
var _last_bulk_summary: String = ""


func _init() -> void:
	panel_id = "market"


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	super.setup(p_hud, p_sim)
	use_object_shell("chalkboard", "chalkboard", {"frame_pad": 10.0, "body_pad_x": 12.0, "body_pad_y": 8.0})


func get_title() -> String:
	return "Cold Store" if _tab == "stock" else "Today's Catch"


func get_tab() -> String:
	return _tab


func set_tab(tab_id: String) -> void:
	_tab = tab_id
	if visible:
		refresh()


func get_crate_page() -> int:
	return _crate_page


## Switches to Market, picks a crate this buyer can buy if available, flips to its
## page, and pulses that buyer's offer row (used by QuestJump).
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
	_sync_page_to_selected(items)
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


## Another save knows nothing of the last sale.
func forget_sale() -> void:
	_last_bulk_summary = ""


func _state_signature() -> String:
	if sim == null:
		return ""
	var parts := PackedStringArray([
		sim.view_harbor().id, _tab, str(_selected_id), str(_crate_page), str(_stock_page),
		"1" if _keep_quest_crates else "0", _last_bulk_summary,
		"%.2f" % sim.money, "%.2f" % sim.reputation, str(sim.cold_store_level),
		"1" if sim.smoker_unlocked else "0",
		str(sim.inventory.to_dict()), str(sim.tackle.to_dict()), str(sim.unlocks.to_dict()),
		"1" if (sim.aquarium != null and sim.aquarium.is_open()) else "0",
		"%.0f" % (sim.aquarium.daily_income if sim.aquarium != null else 0.0),
		"%.0f" % (sim.aquarium.total_income if sim.aquarium != null else 0.0),
		str(sim.buyers), str(sim.buyer_pressure),
		"1" if panel_colorblind() else "0", panel_locale(),
	])
	if sim.quests != null:
		parts.append("q:%s:%s" % [str(sim.quests.quest_states), str(sim.quests.get_delivery_needs())])
	return "|".join(parts)


func _build(_box: VBoxContainer) -> void:
	_clear_slot(top_slot)
	_clear_slot(bottom_slot)
	_build_tabs()
	if _tab == "stock":
		if bottom_slot != null:
			bottom_slot.visible = false
		content.add_theme_constant_override("separation", 6)
		StockPanel.build_stock_content(content, sim, hud, _stock_page, _on_stock_page_changed)
		return

	content.add_theme_constant_override("separation", 5)
	if _last_bulk_summary != "":
		_build_result_banner()
	if sim.aquarium != null and sim.aquarium.is_open():
		_build_aquarium_strip()
	if sim.is_home_view() and sim.layout.has_building("sales_counter"):
		_build_sales_counter_strip()

	var items := _items()
	if items.is_empty():
		if bottom_slot != null:
			bottom_slot.visible = false
		_build_empty()
		return

	_ensure_selection(items)
	_sync_page_to_selected(items)
	_build_crate_shelf(items)
	_build_buyers_ledger(_selected_item(items))
	if bottom_slot != null:
		bottom_slot.visible = true
		_build_sell_all_bar(bottom_slot)


func _on_stock_page_changed(new_page: int) -> void:
	_stock_page = maxi(0, new_page)
	refresh()


func _clear_slot(slot: VBoxContainer) -> void:
	if slot == null:
		return
	for c in slot.get_children():
		slot.remove_child(c)
		c.queue_free()


func _build_tabs() -> void:
	var host: VBoxContainer = top_slot if top_slot != null else content
	var tabs := [
		["market", Loc.f("Market (%d)", sim.cold_store.size() + sim.smoked_stock.size() + sim.canned_stock.size())],
		["stock", Loc.f("Cold Store (%d)", sim.cold_store.size())],
	]
	host.add_child(HarborKit.make_tab_strip(tabs, _tab, func(tid: String) -> void:
		_tab = tid
		refresh()
	, "MarketTab"))


func _build_result_banner() -> void:
	var cb := _is_colorblind()
	var accent := CHALK_GOOD_CB if cb else CHALK_GOOD
	var res_banner := PanelContainer.new()
	res_banner.name = "SellAllResultBanner"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.16, 0.15, 0.85)
	sb.border_color = accent
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 5.0
	res_banner.add_theme_stylebox_override("panel", sb)
	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 6)
	res_banner.add_child(rh)
	var rlbl := _label(rh, 12, true, true)
	rlbl.text = _last_bulk_summary
	rlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rlbl.add_theme_color_override("font_color", accent)
	var rclose := Button.new()
	rclose.flat = true
	rclose.icon = HudIcons.get_icon("close", accent)
	rclose.custom_minimum_size = Vector2(20, 20)
	rclose.add_theme_constant_override("icon_max_width", 11)
	rclose.tooltip_text = "Dismiss summary"
	rclose.add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))
	rclose.pressed.connect(func() -> void:
		_last_bulk_summary = ""
		refresh()
	)
	rh.add_child(rclose)
	content.add_child(res_banner)


func _build_aquarium_strip() -> void:
	var cb := _is_colorblind()
	var accent := CHALK_GOOD_CB if cb else CHALK_GOOD
	var aq_row := HBoxContainer.new()
	aq_row.name = "MarketAquariumIncome"
	aq_row.add_theme_constant_override("separation", 6)
	content.add_child(aq_row)
	var aq_ic := TextureRect.new()
	aq_ic.texture = HudIcons.get_icon("aquarium", accent)
	aq_ic.custom_minimum_size = Vector2(14, 14)
	aq_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	aq_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	aq_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	aq_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aq_row.add_child(aq_ic)
	var aq_lbl := _label(aq_row, 12, true, false)
	aq_lbl.text = Loc.f("Aquarium income: +$%.0f/d ($%.0f total)", [sim.aquarium.daily_income, sim.aquarium.total_income])
	aq_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aq_lbl.add_theme_color_override("font_color", accent)
	var aq_btn := Button.new()
	aq_btn.text = "Aquarium"
	aq_btn.theme_type_variation = &"HarborButton"
	aq_btn.custom_minimum_size = Vector2(0, 24)
	aq_btn.add_theme_font_size_override("font_size", 12)
	_compact_button_padding(aq_btn, 10.0, 2.0, 3.0)
	aq_btn.pressed.connect(func() -> void:
		if hud != null:
			hud.open_panel("aquarium")
	)
	aq_row.add_child(aq_btn)


func _build_sales_counter_strip() -> void:
	var cb := _is_colorblind()
	var accent := CHALK_GOOD_CB if cb else CHALK_GOOD
	var has_clerk := sim.crew != null and sim.crew.has_clerk_at_sales_counter()
	var quota := SimMarket.WALKIN_QUOTA_CLERK if has_clerk else SimMarket.WALKIN_QUOTA_BASE
	var enabled := sim.is_sales_counter_enabled()

	var sc_row := HBoxContainer.new()
	sc_row.name = "SalesCounterStrip"
	sc_row.add_theme_constant_override("separation", 6)
	sc_row.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(sc_row)

	var sc_ic := TextureRect.new()
	sc_ic.texture = HudIcons.get_icon("coin", accent if enabled else HarborKit.CHALK_MUTED)
	sc_ic.custom_minimum_size = Vector2(14, 14)
	sc_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sc_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sc_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sc_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sc_row.add_child(sc_ic)

	var sc_lbl := _label(sc_row, 12, true, false)
	sc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if enabled:
		sc_lbl.text = Loc.f("Sales Counter: %d fresh fish/d at +30%%", quota)
		sc_lbl.add_theme_color_override("font_color", accent)
	else:
		sc_lbl.text = "Sales Counter: off"
		sc_lbl.add_theme_color_override("font_color", HarborKit.CHALK_MUTED)

	var toggle := CheckBox.new()
	toggle.name = "SalesCounterToggle"
	toggle.text = "On" if enabled else "Off"
	toggle.button_pressed = enabled
	toggle.add_theme_font_size_override("font_size", 12)
	toggle.add_theme_color_override("font_color", HarborKit.CHALK_CREAM)
	toggle.add_theme_color_override("font_pressed_color", HarborKit.CHALK_CREAM)
	toggle.add_theme_color_override("font_hover_color", HarborKit.CHALK_CREAM)
	toggle.add_theme_color_override("font_hover_pressed_color", HarborKit.CHALK_CREAM)
	toggle.add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))
	toggle.tooltip_text = "Walk-ins buy the oldest eligible fresh fish each night (never quest, live or trophy fish)."
	toggle.toggled.connect(func(on: bool) -> void:
		sim.set_sales_counter_enabled(on)
		refresh()
	)
	sc_row.add_child(toggle)


func _items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for crate in sim.cold_store:
		var item: Dictionary = (crate as Dictionary).duplicate(true)
		item["_smoked"] = false
		item["_canned"] = false
		out.append(item)
	for smoked in sim.smoked_stock:
		var item: Dictionary = (smoked as Dictionary).duplicate(true)
		item["_smoked"] = true
		item["_canned"] = false
		out.append(item)
	for tin in sim.canned_stock:
		var item: Dictionary = (tin as Dictionary).duplicate(true)
		item["_smoked"] = false
		item["_canned"] = true
		out.append(item)
	return out


func _ensure_selection(items: Array[Dictionary]) -> void:
	for item in items:
		if int(item.get("id", 0)) == _selected_id:
			return
	_selected_id = int(items[0].get("id", 0))


func _sync_page_to_selected(items: Array[Dictionary]) -> void:
	var total := items.size()
	var page_count := maxi(1, int(ceil(float(total) / float(CRATES_PER_PAGE))))
	for idx in range(total):
		if int(items[idx].get("id", 0)) == _selected_id:
			_crate_page = clampi(int(idx / CRATES_PER_PAGE), 0, page_count - 1)
			return
	_crate_page = clampi(_crate_page, 0, page_count - 1)


func _selected_item(items: Array[Dictionary]) -> Dictionary:
	for item in items:
		if int(item.get("id", 0)) == _selected_id:
			return item
	return items[0] if not items.is_empty() else {}


func _build_empty() -> void:
	var spacer_top := Control.new()
	spacer_top.custom_minimum_size = Vector2(0, 36)
	spacer_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(spacer_top)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(box)

	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon("fish", HarborKit.CHALK_CREAM)
	ic.custom_minimum_size = Vector2(48, 48)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(ic)

	var title := Label.new()
	title.text = "No fish to sell"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_override("font", HarborKit.font_hand())
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", HarborKit.CHALK_CREAM)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(title)

	var sub := _label(box, 14, false, true)
	sub.text = "Go fishing (F) or send the boat out."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", HarborKit.CHALK_MUTED)


func _build_crate_shelf(items: Array[Dictionary]) -> void:
	var total := items.size()
	var page_count := maxi(1, int(ceil(float(total) / float(CRATES_PER_PAGE))))
	_crate_page = clampi(_crate_page, 0, page_count - 1)
	var start_idx := _crate_page * CRATES_PER_PAGE
	var end_idx := mini(start_idx + CRATES_PER_PAGE, total)
	var cb := _is_colorblind()

	var shelf := HBoxContainer.new()
	shelf.name = "CrateShelf"
	shelf.add_theme_constant_override("separation", 6)
	shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(shelf)

	for i in range(start_idx, end_idx):
		var item := items[i]
		var iid := int(item.get("id", 0))
		var display_item := item.duplicate(true)
		display_item["species_name"] = _item_name(item)
		var crate := HarborKit.make_fish_crate(
			display_item,
			iid == _selected_id,
			func(cid: Variant) -> void: _select_crate(int(cid)),
			{
				"width": 106.0,
				"fish_height": 34.0,
				"tooltip": _crate_tooltip(item),
				"colorblind": cb,
			}
		)
		crate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shelf.add_child(crate)

	# Keep 1-3 crates at crisp quarter-shelf width instead of stretching awkwardly.
	var shown := end_idx - start_idx
	for _pad in range(CRATES_PER_PAGE - shown):
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shelf.add_child(gap)

	if total > CRATES_PER_PAGE:
		var pager := HBoxContainer.new()
		pager.name = "MarketCratePager"
		pager.alignment = BoxContainer.ALIGNMENT_CENTER
		pager.add_theme_constant_override("separation", 10)
		pager.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(pager)

		var prev_btn := Button.new()
		prev_btn.name = "MarketCratePrev"
		prev_btn.text = "<"
		prev_btn.theme_type_variation = &"HarborButton"
		prev_btn.custom_minimum_size = Vector2(30, 24)
		prev_btn.disabled = _crate_page <= 0
		prev_btn.tooltip_text = "Previous crates"
		_compact_button_padding(prev_btn, 8.0, 2.0, 3.0)
		prev_btn.pressed.connect(func() -> void: _set_crate_page(_crate_page - 1, items))
		pager.add_child(prev_btn)

		var page_lbl := _label(pager, 13, true, false)
		page_lbl.name = "MarketCratePageLabel"
		page_lbl.text = Loc.f("%d to %d of %d crates", [start_idx + 1, end_idx, total])
		page_lbl.add_theme_color_override("font_color", HarborKit.CHALK_CREAM)

		var next_btn := Button.new()
		next_btn.name = "MarketCrateNext"
		next_btn.text = ">"
		next_btn.theme_type_variation = &"HarborButton"
		next_btn.custom_minimum_size = Vector2(30, 24)
		next_btn.disabled = _crate_page >= page_count - 1
		next_btn.tooltip_text = "Next crates"
		_compact_button_padding(next_btn, 8.0, 2.0, 3.0)
		next_btn.pressed.connect(func() -> void: _set_crate_page(_crate_page + 1, items))
		pager.add_child(next_btn)


func _set_crate_page(page: int, items: Array[Dictionary]) -> void:
	var page_count := maxi(1, int(ceil(float(items.size()) / float(CRATES_PER_PAGE))))
	_crate_page = clampi(page, 0, page_count - 1)
	var first_idx := _crate_page * CRATES_PER_PAGE
	if first_idx < items.size():
		_selected_id = int(items[first_idx].get("id", 0))
	refresh()


func _select_crate(item_id: int) -> void:
	_selected_id = item_id
	refresh()


func _build_buyers_ledger(item: Dictionary) -> void:
	if item.is_empty():
		return
	var smoked := bool(item.get("_smoked", false))
	var canned := bool(item.get("_canned", false))
	var iid := int(item.get("id", 0))
	var days_left := int(item.get("days_until_spoil", 99))
	var cb := _is_colorblind()

	# Subheader: "Who buys your Mackerel?" on left, origin note on right.
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(hdr)

	var prompt := Label.new()
	prompt.text = Loc.f("Who buys your %s?", _item_name(item))
	prompt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prompt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	prompt.add_theme_font_override("font", HarborKit.font_hand())
	prompt.add_theme_font_size_override("font_size", 19)
	prompt.add_theme_color_override("font_color", HarborKit.CHALK_CREAM)
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(prompt)

	var origin_box := HBoxContainer.new()
	origin_box.add_theme_constant_override("separation", 8)
	origin_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	origin_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(origin_box)
	if canned:
		var tin_lbl := _label(origin_box, 13, true, false)
		tin_lbl.text = "Canned tins"
		tin_lbl.add_theme_color_override("font_color", HarborKit.CHALK_GOLD)
	elif smoked:
		var sm_lbl := _label(origin_box, 13, true, false)
		sm_lbl.text = "Smoked"
		sm_lbl.add_theme_color_override("font_color", HarborKit.CHALK_GOLD)
	else:
		if bool(item.get("hand_caught", false)):
			var hc_lbl := _label(origin_box, 13, true, false)
			hc_lbl.text = "Hand-caught"
			hc_lbl.add_theme_color_override("font_color", HarborKit.CHALK_CREAM)
		if bool(item.get("alive", false)):
			var al_lbl := _label(origin_box, 13, true, false)
			al_lbl.text = "Alive"
			al_lbl.add_theme_color_override("font_color", CHALK_GOOD_CB if cb else CHALK_GOOD)

	# Clear last-day warning when the selected crate loses grade / spoils tomorrow.
	if not smoked and not canned and days_left <= 1:
		var warn_col := CHALK_WARN_CB if cb else CHALK_WARN
		var warn_row := HBoxContainer.new()
		warn_row.add_theme_constant_override("separation", 5)
		warn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(warn_row)
		var w_ic := TextureRect.new()
		w_ic.texture = HudIcons.get_icon("alert", warn_col)
		w_ic.custom_minimum_size = Vector2(13, 13)
		w_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		w_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		w_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		w_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		warn_row.add_child(w_ic)
		var w_lbl := _label(warn_row, 12, true, true)
		w_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		w_lbl.text = StockPanel.last_day_text(str(item.get("grade", "D")), days_left)
		w_lbl.add_theme_color_override("font_color", warn_col)

	# Quote every buyer, sort eligible highest-price-first, unavailable/locked last.
	var entries: Array[Dictionary] = []
	var best_net := -1.0
	var best_buyer := ""
	var orig_idx := 0
	for buyer_var: Variant in sim.buyers:
		var buyer: Dictionary = buyer_var as Dictionary
		var bid := str(buyer["id"])
		var q := sim.quote_sale(iid, bid, smoked, canned)
		var ok := bool(q.get("ok", false))
		var net := float(q.get("net", 0.0))
		if ok and net > best_net:
			best_net = net
			best_buyer = bid
		entries.append({
			"buyer": buyer,
			"quote": q,
			"ok": ok,
			"net": net,
			"orig_idx": orig_idx,
		})
		orig_idx += 1

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_ok := bool(a["ok"])
		var b_ok := bool(b["ok"])
		if a_ok != b_ok:
			return a_ok
		if a_ok:
			var a_net := float(a["net"])
			var b_net := float(b["net"])
			if not is_equal_approx(a_net, b_net):
				return a_net > b_net
		return int(a["orig_idx"]) < int(b["orig_idx"])
	)

	var ledger := VBoxContainer.new()
	ledger.name = "BuyersLedger"
	ledger.add_theme_constant_override("separation", 3)
	ledger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(ledger)

	for entry: Dictionary in entries:
		ledger.add_child(_offer_row(item, entry["buyer"] as Dictionary, entry["quote"] as Dictionary, best_buyer))


func _offer_row(item: Dictionary, buyer: Dictionary, q: Dictionary, best_buyer: String) -> VBoxContainer:
	var bid := str(buyer["id"])
	var smoked := bool(item.get("_smoked", false))
	var canned := bool(item.get("_canned", false))
	var iid := int(item["id"])
	var ok := bool(q.get("ok", false))
	var net := float(q.get("net", 0.0))
	var is_best := ok and bid == best_buyer

	var wrap := VBoxContainer.new()
	wrap.name = "OfferCard_%d_%s" % [iid, bid]
	wrap.add_theme_constant_override("separation", 3)
	wrap.mouse_filter = Control.MOUSE_FILTER_PASS

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(row)

	var name_lbl := Label.new()
	name_lbl.text = str(buyer.get("name", bid.capitalize()))
	name_lbl.add_theme_font_override("font", HarborKit.font_hand())
	name_lbl.add_theme_font_size_override("font_size", 19 if ok else 18)
	name_lbl.add_theme_color_override("font_color", HarborKit.CHALK_CREAM if ok else HarborKit.CHALK_MUTED)
	name_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name_lbl)

	if ok:
		var hand := float(q.get("hand_caught_premium", 0.0)) + float(q.get("angler_hand_premium", 0.0))
		if hand > 0.0:
			var h_lbl := Label.new()
			h_lbl.text = Loc.f("hand-caught +%d%%", int(round(hand * 100.0)))
			h_lbl.add_theme_font_override("font", HarborKit.font_hand())
			h_lbl.add_theme_font_size_override("font_size", 15)
			h_lbl.add_theme_color_override("font_color", HarborKit.CHALK_GOLD)
			h_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(h_lbl)
		var alive := float(q.get("alive_premium", 0.0))
		if alive > 0.0:
			var a_lbl := Label.new()
			a_lbl.text = Loc.f("alive +%d%%", int(round(alive * 100.0)))
			a_lbl.add_theme_font_override("font", HarborKit.font_hand())
			a_lbl.add_theme_font_size_override("font_size", 15)
			a_lbl.add_theme_color_override("font_color", CHALK_GOOD_CB if _is_colorblind() else CHALK_GOOD)
			a_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			a_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(a_lbl)

		var leader := HarborKit.make_dotted_leader(Color(HarborKit.CHALK_MUTED, 0.72), 1.1, 6.0)
		leader.custom_minimum_size = Vector2(8, 12)
		row.add_child(leader)

		if is_best:
			row.add_child(HarborKit.make_best_badge(Loc.t("Best")))

		var price := Label.new()
		price.text = Money.text(net)
		price.theme_type_variation = &"HarborPrice"
		price.add_theme_font_size_override("font_size", 19)
		price.add_theme_color_override("font_color", HarborKit.CHALK_GOLD if is_best else HarborKit.CHALK_CREAM)
		price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		price.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(price)

		var why: Array = q.get("why", [])
		var sell := Button.new()
		sell.name = "Sell_%d_%s" % [iid, bid]
		sell.text = "Sell"
		sell.theme_type_variation = &"HarborButton"
		sell.custom_minimum_size = Vector2(58, 28)
		sell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sell.set_meta("guide_pick", is_best)
		sell.tooltip_text = Loc.join("\n", why) + "\n" + Loc.t(str(buyer.get("description", "")))
		_compact_button_padding(sell, 12.0, 3.0, 4.0)
		sell.pressed.connect(func() -> void:
			sim.sell_item(iid, bid, smoked, canned)
		)
		row.add_child(sell)
	else:
		wrap.tooltip_text = str(q.get("reason", "Locked"))
		var leader := HarborKit.make_dotted_leader(Color(HarborKit.CHALK_MUTED, 0.45), 1.1, 6.0)
		leader.custom_minimum_size = Vector2(8, 12)
		row.add_child(leader)

		var needs := str(buyer.get("min_grade", "D"))
		var too_low := not smoked and not canned and SimMarket.GRADE_ORDER.find(str(item.get("grade", "D"))) > SimMarket.GRADE_ORDER.find(needs)
		var reason_short := "Locked" if bool(q.get("locked", false)) else (Loc.f("Grade %s+", needs) if too_low else "Not buying now")

		# Keep disabled Sell_<id>_<bid> button styled cleanly as muted chalk status text
		# so hover tooltips and test selectors work without noisy disabled boxes.
		var status_btn := Button.new()
		status_btn.name = "Sell_%d_%s" % [iid, bid]
		status_btn.text = reason_short
		status_btn.disabled = true
		status_btn.flat = true
		status_btn.focus_mode = Control.FOCUS_NONE
		status_btn.mouse_filter = Control.MOUSE_FILTER_PASS
		status_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		status_btn.tooltip_text = str(q.get("reason", "Locked"))
		status_btn.add_theme_font_override("font", HarborKit.font_hand())
		status_btn.add_theme_font_size_override("font_size", 16)
		status_btn.add_theme_color_override("font_disabled_color", HarborKit.CHALK_MUTED)
		var empty_sb := StyleBoxEmpty.new()
		empty_sb.content_margin_right = 4.0
		status_btn.add_theme_stylebox_override("disabled", empty_sb)
		status_btn.add_theme_stylebox_override("normal", empty_sb)
		row.add_child(status_btn)

		if bool(q.get("locked", false)):
			var tasks := VBoxContainer.new()
			tasks.add_theme_constant_override("separation", 3)
			tasks.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if HudPanel.add_task_rows(tasks, sim, "buyer:" + bid):
				_restyle_chalk_tasks(tasks)
				wrap.add_child(tasks)
			else:
				tasks.free()

	return wrap


func _restyle_chalk_tasks(node: Node) -> void:
	if node is Label:
		var lbl := node as Label
		lbl.add_theme_color_override("font_color", HarborKit.CHALK_CREAM)
	for ch in node.get_children():
		_restyle_chalk_tasks(ch)


func _build_sell_all_bar(target: VBoxContainer) -> void:
	var plan := sim.market.plan_sell_all(_keep_quest_crates)
	var count := int(plan.get("total_crates", 0))
	var total := float(plan.get("total_net", 0.0))
	var reserved: Array = plan.get("reserved", []) as Array
	var by_buyer: Dictionary = plan.get("by_buyer", {}) as Dictionary
	var deliver_plan := sim.market.plan_deliver_held() if (count == 0 and not reserved.is_empty()) else {}
	var can_deliver := bool(deliver_plan.get("ok", false))

	target.add_child(HarborKit.make_dashed_divider(Color(HarborKit.CHALK_MUTED, 0.65), 6.0, 4.0))

	var bar := VBoxContainer.new()
	bar.name = "SellAllBar"
	bar.add_theme_constant_override("separation", 2)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target.add_child(bar)

	var main_row := HBoxContainer.new()
	main_row.add_theme_constant_override("separation", 10)
	main_row.alignment = BoxContainer.ALIGNMENT_CENTER
	main_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(main_row)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 2)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_row.add_child(left)

	var keep_chk := HarborKit.make_checkbox("Keep crates my quests need", _keep_quest_crates, true)
	keep_chk.name = "KeepQuestCratesCheck"
	keep_chk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keep_chk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	keep_chk.toggled.connect(func(on: bool) -> void:
		_keep_quest_crates = on
		refresh()
	)
	left.add_child(keep_chk)

	var sub := _label(left, 12, false, true)
	sub.add_theme_color_override("font_color", HarborKit.CHALK_MUTED)

	if can_deliver:
		var d_name := str(deliver_plan["buyer_name"])
		var d_count := int(deliver_plan["total_crates"])
		var d_total := float(deliver_plan["total_net"])
		sub.text = Loc.f("Delivers %d crate%s to %s for your quest", [d_count, "" if d_count == 1 else "s", d_name])
		sub.add_theme_color_override("font_color", CHALK_GOOD_CB if _is_colorblind() else CHALK_GOOD)

		var deliv_btn := Button.new()
		deliv_btn.name = "DeliverHeldButton"
		deliv_btn.text = Loc.f("Deliver for %s", Money.text(d_total))
		deliv_btn.theme_type_variation = &"HarborMainButton"
		deliv_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		deliv_btn.custom_minimum_size = Vector2(150, 40)
		deliv_btn.tooltip_text = Loc.f("Delivers the held quest crate%s directly to %s.", ["" if d_count == 1 else "s", d_name])
		deliv_btn.pressed.connect(func() -> void:
			var res := sim.market.deliver_held_crates()
			var sold := int(res.get("sold_count", 0))
			if sold > 0:
				_last_bulk_summary = Loc.f("Delivered %d crate%s (%d fish) to %s for $%.2f", [
					sold, "" if sold == 1 else "s", int(res.get("fish_count", 0)),
					str(res.get("buyer_name", d_name)), float(res.get("total_net", 0.0)),
				])
				hud.show_toast(Loc.f("Delivered %d crate%s to %s for $%.2f", [sold, "" if sold == 1 else "s", str(res.get("buyer_name", d_name)), float(res.get("total_net", 0.0))]))
			else:
				hud.show_toast(str(res.get("blocked_reason", "Could not deliver crates.")))
			hud.refresh()
		)
		main_row.add_child(deliv_btn)
	else:
		if count > 0:
			sub.text = Loc.f("Sells %d crate%s to %d buyer%s, best price each", [count, "" if count == 1 else "s", by_buyer.size(), "" if by_buyer.size() == 1 else "s"])
		elif not reserved.is_empty():
			var why_blocked := str(deliver_plan.get("blocked_reason", ""))
			sub.text = why_blocked if why_blocked != "" else "Every crate is held for a quest."
		else:
			sub.text = "Nothing can be sold right now."

		var sell_all := Button.new()
		sell_all.name = "SellAllBestPriceButton"
		sell_all.text = Loc.f("Sell all for %s", Money.text(total)) if count > 0 else "Sell all"
		sell_all.disabled = count == 0
		sell_all.theme_type_variation = &"HarborMainButton"
		sell_all.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sell_all.custom_minimum_size = Vector2(150, 40)
		sell_all.tooltip_text = "Routes each crate to the buyer paying the most right now, accounting for buyer saturation." if count > 0 else "No eligible crates to sell."
		sell_all.pressed.connect(func() -> void:
			var res := sim.market.sell_all_best_price(_keep_quest_crates)
			var sold := int(res.get("sold_count", 0))
			if sold > 0:
				var parts: Array[String] = []
				var bb: Dictionary = res.get("by_buyer", {}) as Dictionary
				for bid_var: Variant in bb:
					var st: Dictionary = bb[bid_var] as Dictionary
					parts.append(Loc.f("%s $%.0f", [str(st["name"]), float(st["net"])]))
				var msg := Loc.f("Sold %d crate%s (%d fish) for $%.2f: %s", [
					sold, "" if sold == 1 else "s", int(res.get("fish_count", 0)),
					float(res.get("total_net", 0.0)), Loc.join(", ", parts),
				])
				_last_bulk_summary = msg
				hud.show_toast(Loc.f("Sold %d crates for $%.2f", [sold, float(res.get("total_net", 0.0))]))
			else:
				hud.show_toast("Nothing sold.")
			hud.refresh()
		)
		main_row.add_child(sell_all)

	if not reserved.is_empty() and not can_deliver:
		var q_titles: Array[String] = []
		for r_entry: Variant in reserved:
			var qt := str((r_entry as Dictionary).get("quest_title", ""))
			if qt != "" and not q_titles.has(qt):
				q_titles.append(qt)
		var rnote := _label(bar, 11, true, true)
		rnote.text = Loc.f("Holding %d crate%s for %s", [reserved.size(), "" if reserved.size() == 1 else "s", Loc.join(", ", q_titles)])
		rnote.add_theme_color_override("font_color", HarborKit.CHALK_GOLD)


func _crate_tooltip(item: Dictionary) -> String:
	var parts: Array[String] = [_item_name(item)]
	var smoked := bool(item.get("_smoked", false))
	var grade := str(item.get("grade", "A"))
	var w := float(item.get("weight_kg", 0.0))
	parts.append(Loc.f("Smoked, %.1f kg", w) if smoked else Loc.f("Grade %s, %.1f kg", [grade, w]))
	if bool(item.get("hand_caught", false)):
		parts.append(Loc.t("Hand-caught"))
	if bool(item.get("alive", false)) and not smoked:
		parts.append(Loc.t("Alive"))
	if smoked:
		parts.append(Loc.t("Never spoils"))
	else:
		var d := int(item.get("days_until_spoil", 2))
		parts.append(StockPanel.last_day_text(grade, d) if d <= 1 else Loc.f("Fresh for %d days", d))
	return "\n".join(parts)


func _compact_button_padding(btn: Button, pad_x: float, pad_top: float, pad_bottom: float) -> void:
	apply_compact_button_padding(btn, pad_x, pad_top, pad_bottom)


func _is_colorblind() -> bool:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return false
	var settings := tree.root.get_node_or_null("Settings")
	return settings != null and bool(settings.call("get_value", "assists/colorblind_cues"))


func _label(parent: Node, font_sz: int, heading: bool, wrap: bool = false) -> Label:
	var lbl := Label.new()
	lbl.add_theme_font_override("font", HarborKit.font_heading() if heading else HarborKit.font_body())
	lbl.add_theme_font_size_override("font_size", font_sz)
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl


## "Golden Mackerel" for a rare morph, plain species name otherwise.
static func _item_name(item: Dictionary) -> String:
	return SpeciesDB.display_name(str(item.get("species_name", "Unknown fish")), str(item.get("morph", "normal")))

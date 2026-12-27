class_name StockPanel
extends HudPanel
## Cold Store & Smokehouse chalkboard view (#227):
## 4-wide wooden fish crate shelf (paginated when > 4), store summary,
## Alfa Slab One bait counts, dashed empty-slot smoker & smoked shelves.

const CRATES_PER_PAGE := 4
const CHALK_WARN := Color("#F9A391")
const CHALK_WARN_CB := Color("#F5BE58")

var _page: int = 0


func _init() -> void:
	panel_id = "stock"


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	super.setup(p_hud, p_sim)
	use_object_shell("chalkboard", "chalkboard", {"frame_pad": 10.0, "body_pad_x": 12.0, "body_pad_y": 8.0})


func get_title() -> String:
	return "Cold Store"


func _build(_box: VBoxContainer) -> void:
	if bottom_slot != null:
		bottom_slot.visible = false
	content.add_theme_constant_override("separation", 6)
	build_stock_content(content, sim, hud, _page, func(new_page: int) -> void:
		_page = maxi(0, new_page)
		refresh()
	)


## Shared chalkboard builder used by both StockPanel and MarketPanel's Cold Store tab.
static func build_stock_content(target: VBoxContainer, p_sim: HarborSim, p_hud: HarborHUD, page: int = 0, on_page_change: Callable = Callable()) -> void:
	var cb := _is_colorblind(target)
	var total := p_sim.cold_store.size()
	var page_count := maxi(1, int(ceil(float(total) / float(CRATES_PER_PAGE))))
	var cur_page := clampi(page, 0, page_count - 1)
	var start_idx := cur_page * CRATES_PER_PAGE
	var end_idx := mini(start_idx + CRATES_PER_PAGE, total)

	# 1. Fresh crate shelf (4-wide wooden crates, matching Market tab alignment)
	if total == 0:
		target.add_child(_empty_slots_row(4, 48.0))
		_chalk_muted(target, "Empty. Land a catch to fill it.")
	else:
		var shelf := HBoxContainer.new()
		shelf.name = "StockCrateShelf"
		shelf.add_theme_constant_override("separation", 6)
		shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
		target.add_child(shelf)

		for i in range(start_idx, end_idx):
			var crate: Dictionary = p_sim.cold_store[i] as Dictionary
			var col := VBoxContainer.new()
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			col.add_theme_constant_override("separation", 4)
			col.mouse_filter = Control.MOUSE_FILTER_IGNORE
			shelf.add_child(col)

			var display_item := crate.duplicate(true)
			display_item["species_name"] = _item_name(crate)
			var card := HarborKit.make_fish_crate(
				display_item,
				false,
				Callable(),
				{
					"width": 106.0,
					"fish_height": 34.0,
					"selectable": false,
					"colorblind": cb,
				}
			)
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			col.add_child(card)
			_add_crate_actions(col, crate, p_sim, p_hud)

		var shown := end_idx - start_idx
		for _pad in range(CRATES_PER_PAGE - shown):
			var gap := Control.new()
			gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			shelf.add_child(gap)

		if total > CRATES_PER_PAGE and on_page_change.is_valid():
			var pager := HBoxContainer.new()
			pager.name = "StockCratePager"
			pager.alignment = BoxContainer.ALIGNMENT_CENTER
			pager.add_theme_constant_override("separation", 10)
			pager.mouse_filter = Control.MOUSE_FILTER_IGNORE
			target.add_child(pager)

			var prev_btn := Button.new()
			prev_btn.name = "StockCratePrev"
			prev_btn.text = "<"
			prev_btn.theme_type_variation = &"HarborButton"
			prev_btn.custom_minimum_size = Vector2(30, 24)
			prev_btn.disabled = cur_page <= 0
			prev_btn.tooltip_text = "Previous crates"
			_compact_button(prev_btn, 8.0, 2.0, 3.0)
			prev_btn.pressed.connect(func() -> void: on_page_change.call(cur_page - 1))
			pager.add_child(prev_btn)

			var plbl := _chalk_label(pager, 13, true)
			plbl.text = Loc.f("%d to %d of %d crates", [start_idx + 1, end_idx, total])

			var next_btn := Button.new()
			next_btn.name = "StockCrateNext"
			next_btn.text = ">"
			next_btn.theme_type_variation = &"HarborButton"
			next_btn.custom_minimum_size = Vector2(30, 24)
			next_btn.disabled = cur_page >= page_count - 1
			next_btn.tooltip_text = "Next crates"
			_compact_button(next_btn, 8.0, 2.0, 3.0)
			next_btn.pressed.connect(func() -> void: on_page_change.call(cur_page + 1))
			pager.add_child(next_btn)

	# Surface any imminent spoil/grade-loss warning clearly on the chalkboard.
	var warn_text := _urgent_spoil_warning(p_sim.cold_store)
	if warn_text != "":
		var warn_col := CHALK_WARN_CB if cb else CHALK_WARN
		var wrow := HBoxContainer.new()
		wrow.add_theme_constant_override("separation", 5)
		wrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		target.add_child(wrow)
		var wic := TextureRect.new()
		wic.texture = HudIcons.get_icon("alert", warn_col)
		wic.custom_minimum_size = Vector2(13, 13)
		wic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		wic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		wic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		wic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrow.add_child(wic)
		var wlbl := _chalk_label(wrow, 12, true)
		wlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		wlbl.text = warn_text
		wlbl.add_theme_color_override("font_color", warn_col)

	# 2. Summary row: "4 crates, all hand-caught" left | "Store level 1" right
	var sum_row := HBoxContainer.new()
	sum_row.add_theme_constant_override("separation", 8)
	sum_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target.add_child(sum_row)

	var sum_left := _chalk_label(sum_row, 13, true)
	sum_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_left.text = _summary_left_text(p_sim.cold_store)

	var sum_right := _chalk_label(sum_row, 13, true)
	sum_right.text = Loc.f("Store level %d", p_sim.cold_store_level)

	# 3. Bait counts section
	target.add_child(HarborKit.make_dashed_divider(Color(HarborKit.CHALK_MUTED, 0.55), 6.0, 4.0))

	var bait_row := HBoxContainer.new()
	bait_row.add_theme_constant_override("separation", 12)
	bait_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target.add_child(bait_row)
	_bait_metric(bait_row, str(p_sim.tackle.bait_cut), "cut bait")
	_bait_metric(bait_row, str(p_sim.tackle.bait_live), "live bait")

	if not p_sim.layout.bait_station_unlocked:
		var bait_hint := _chalk_muted(target, "The Bait Station turns small or grade D fish into bait.")
		bait_hint.mouse_filter = Control.MOUSE_FILTER_PASS

	# 4. In the smoker section
	target.add_child(HarborKit.make_dashed_divider(Color(HarborKit.CHALK_MUTED, 0.55), 6.0, 4.0))
	_section_header(target, "In the smoker", _crates_count_text(p_sim.processing_batches.size()))

	if not p_sim.smoker_unlocked:
		var sm_row := HBoxContainer.new()
		sm_row.add_theme_constant_override("separation", 12)
		sm_row.alignment = BoxContainer.ALIGNMENT_CENTER
		sm_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		target.add_child(sm_row)

		var slots := _empty_slots_row(4, 42.0)
		slots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sm_row.add_child(slots)

		var build_btn := Button.new()
		build_btn.name = "OpenHarborBoardSmokerBtn"
		build_btn.text = Loc.f("Build Smokehouse, %s", Money.text(SimHarborLayout.SMOKER_COST))
		build_btn.theme_type_variation = &"HarborButton"
		build_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		build_btn.custom_minimum_size = Vector2(0, 36)
		build_btn.tooltip_text = "Open the Harbor Board to build the Smokehouse."
		build_btn.pressed.connect(func() -> void:
			p_hud.open_panel("build")
			var bp := p_hud.get_panel("build")
			if bp != null and bp.has_method("select_plot"):
				bp.call("select_plot", "d")
		)
		sm_row.add_child(build_btn)
	elif p_sim.processing_batches.is_empty():
		target.add_child(_empty_slots_row(4, 44.0))
		_chalk_muted(target, "No active batches.")
	else:
		for batch_var: Variant in p_sim.processing_batches:
			target.add_child(_chalk_batch_row(batch_var as Dictionary, false))

	# 5. Smoked, ready to sell section
	target.add_child(HarborKit.make_dashed_divider(Color(HarborKit.CHALK_MUTED, 0.55), 6.0, 4.0))
	_section_header(target, "Smoked, ready to sell", _crates_count_text(p_sim.smoked_stock.size()))

	if p_sim.smoked_stock.is_empty():
		target.add_child(_empty_slots_row(7, 40.0))
		_chalk_muted(target, "Smoked fish never spoils.")
	else:
		var sm_shelf := HBoxContainer.new()
		sm_shelf.add_theme_constant_override("separation", 6)
		sm_shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
		target.add_child(sm_shelf)
		var sm_show := mini(p_sim.smoked_stock.size(), CRATES_PER_PAGE)
		for i in range(sm_show):
			var sm_item := (p_sim.smoked_stock[i] as Dictionary).duplicate(true)
			sm_item["_smoked"] = true
			sm_item["species_name"] = _item_name(sm_item)
			var scard := HarborKit.make_fish_crate(
				sm_item,
				false,
				Callable(),
				{
					"width": 106.0,
					"fish_height": 34.0,
					"selectable": false,
					"colorblind": cb,
				}
			)
			scard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sm_shelf.add_child(scard)
		for _pad in range(CRATES_PER_PAGE - sm_show):
			var sgap := Control.new()
			sgap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sgap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sm_shelf.add_child(sgap)
		if p_sim.smoked_stock.size() > CRATES_PER_PAGE:
			_chalk_muted(target, Loc.f("+%d more smoked crates ready in Market.", p_sim.smoked_stock.size() - CRATES_PER_PAGE))
		else:
			_chalk_muted(target, "Smoked fish never spoils.")

	# 6. Cannery section (shown when built on the home harbor, #245)
	if p_sim.is_home_view() and p_sim.layout.has_building("cannery"):
		target.add_child(HarborKit.make_dashed_divider(Color(HarborKit.CHALK_MUTED, 0.55), 6.0, 4.0))
		_section_header(target, "In the cannery", _crates_count_text(p_sim.canning_batches.size()))

		if not p_sim.cold_store.is_empty():
			var can_n := mini(p_sim.cold_store.size(), SimInventory.CANNING_MAX_CRATES)
			var can_all := Button.new()
			can_all.name = "CanBatchBtn"
			can_all.text = Loc.f("Can %d crate(s), %s", [can_n, Money.text(SimInventory.CANNING_FEE)])
			can_all.theme_type_variation = &"HarborButton"
			can_all.icon = HudIcons.get_icon("crate", HarborKit.INK_DARK)
			can_all.add_theme_font_size_override("font_size", 12)
			can_all.add_theme_constant_override("icon_max_width", 14)
			can_all.disabled = p_sim.money < SimInventory.CANNING_FEE
			can_all.tooltip_text = Loc.f("Need %s.", Money.text(SimInventory.CANNING_FEE)) if can_all.disabled else "Can up to 4 crates into shelf-stable tins (1.5x value, low price pressure)."
			_compact_button(can_all, 10.0, 4.0, 5.0)
			can_all.pressed.connect(func() -> void:
				var ids: Array[int] = []
				for idx in range(mini(p_sim.cold_store.size(), SimInventory.CANNING_MAX_CRATES)):
					ids.append(int(p_sim.cold_store[idx]["id"]))
				var r := p_sim.start_canning(ids)
				if bool(r.get("ok", false)):
					p_hud.show_toast(Loc.f("Canning %d crate(s)!", ids.size()))
				else:
					p_hud.show_toast(str(r.get("reason", "Cannot can")))
				p_hud.refresh()
			)
			target.add_child(can_all)

		if p_sim.canning_batches.is_empty():
			_chalk_muted(target, "No active canning batches.")
		else:
			for batch_var: Variant in p_sim.canning_batches:
				var b: Dictionary = batch_var as Dictionary
				var days_left := int(b.get("days_remaining", 1))
				var c_cnt := int(b.get("crate_count", 1))
				var q_cnt := int(b.get("total_qty", 0))
				var brow := HBoxContainer.new()
				brow.add_theme_constant_override("separation", 8)
				brow.mouse_filter = Control.MOUSE_FILTER_IGNORE
				target.add_child(brow)
				var blbl := _chalk_label(brow, 13, true)
				blbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				blbl.text = Loc.f("%d crate(s) (%d fish) canning", [c_cnt, q_cnt])
				var dlbl := _chalk_label(brow, 13, true)
				dlbl.text = Loc.f("%dd left", days_left)
				dlbl.add_theme_color_override("font_color", HarborKit.CHALK_GOLD)

		if not p_sim.canned_stock.is_empty():
			target.add_child(HarborKit.make_dashed_divider(Color(HarborKit.CHALK_MUTED, 0.55), 6.0, 4.0))
			_section_header(target, "Canned, ready to sell", _crates_count_text(p_sim.canned_stock.size()))
			var tin_shelf := HBoxContainer.new()
			tin_shelf.add_theme_constant_override("separation", 6)
			tin_shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
			target.add_child(tin_shelf)
			var tin_show := mini(p_sim.canned_stock.size(), CRATES_PER_PAGE)
			for i in range(tin_show):
				var tin_item := (p_sim.canned_stock[i] as Dictionary).duplicate(true)
				tin_item["_canned"] = true
				tin_item["species_name"] = _item_name(tin_item)
				var tcard := HarborKit.make_fish_crate(
					tin_item,
					false,
					Callable(),
					{
						"width": 106.0,
						"fish_height": 34.0,
						"selectable": false,
						"colorblind": cb,
					}
				)
				tcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				tin_shelf.add_child(tcard)
			for _pad in range(CRATES_PER_PAGE - tin_show):
				var tgap := Control.new()
				tgap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				tgap.mouse_filter = Control.MOUSE_FILTER_IGNORE
				tin_shelf.add_child(tgap)
			_chalk_muted(target, "Tins never spoil and barely lower buyer prices.")


static func _add_crate_actions(col: VBoxContainer, crate: Dictionary, p_sim: HarborSim, p_hud: HarborHUD) -> void:
	var cid := int(crate["id"])
	if p_sim.smoker_unlocked:
		var smoke := Button.new()
		smoke.name = "SmokeCrate_%d" % cid
		smoke.text = Loc.f("Smoke $%d", int(SimInventory.SMOKING_FEE))
		smoke.theme_type_variation = &"HarborButton"
		smoke.add_theme_font_size_override("font_size", 11)
		smoke.disabled = p_sim.money < SimInventory.SMOKING_FEE
		smoke.tooltip_text = Loc.f("Need $%d.", int(SimInventory.SMOKING_FEE)) if smoke.disabled else "Smoke this crate so it never spoils."
		_compact_button(smoke, 6.0, 2.0, 3.0)
		smoke.pressed.connect(func() -> void:
			var r := p_sim.start_smoking(cid)
			if not bool(r.get("ok", false)):
				p_hud.show_toast(str(r.get("reason", "Cannot smoke")))
			p_hud.refresh()
		)
		col.add_child(smoke)

	if p_sim.is_home_view() and p_sim.layout.has_building("cannery"):
		var can_btn := Button.new()
		can_btn.name = "CanCrate_%d" % cid
		can_btn.text = Loc.f("Can $%d", int(SimInventory.CANNING_FEE))
		can_btn.theme_type_variation = &"HarborButton"
		can_btn.add_theme_font_size_override("font_size", 11)
		can_btn.disabled = p_sim.money < SimInventory.CANNING_FEE
		can_btn.tooltip_text = Loc.f("Need $%d.", int(SimInventory.CANNING_FEE)) if can_btn.disabled else "Can this crate into tins (1.5x value, low price pressure)."
		_compact_button(can_btn, 6.0, 2.0, 3.0)
		can_btn.pressed.connect(func() -> void:
			var r := p_sim.start_canning([cid])
			if not bool(r.get("ok", false)):
				p_hud.show_toast(str(r.get("reason", "Cannot can")))
			p_hud.refresh()
		)
		col.add_child(can_btn)

	if p_sim.layout.bait_station_unlocked:
		if _can_cut_static(crate, p_sim):
			var cut := Button.new()
			cut.name = "CraftCut_%d" % cid
			cut.text = "Cut Bait"
			cut.theme_type_variation = &"HarborButton"
			cut.icon = HudIcons.get_icon("bait", HarborKit.INK_DARK)
			cut.add_theme_font_size_override("font_size", 11)
			cut.add_theme_constant_override("icon_max_width", 12)
			cut.tooltip_text = Loc.f("Cut this grade-D or bycatch crate into %d bait.", int(crate["qty"]))
			_compact_button(cut, 6.0, 2.0, 3.0)
			cut.pressed.connect(func() -> void:
				var res := p_sim.tackle.craft_cut_bait(cid)
				p_hud.show_toast((Loc.f("Cut %d bait.", int(res.get("count", 0)))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot craft bait")))
				p_hud.refresh()
			)
			col.add_child(cut)
		elif _can_live(crate):
			var live := Button.new()
			live.name = "CraftLive_%d" % cid
			live.text = "Live Bait"
			live.theme_type_variation = &"HarborButton"
			live.icon = HudIcons.get_icon("fish", HarborKit.INK_DARK)
			live.add_theme_font_size_override("font_size", 11)
			live.add_theme_constant_override("icon_max_width", 12)
			live.tooltip_text = Loc.f("Turn this small hand-caught fish into %d live bait.", int(crate["qty"]))
			_compact_button(live, 6.0, 2.0, 3.0)
			live.pressed.connect(func() -> void:
				var res := p_sim.tackle.craft_live_bait(cid)
				p_hud.show_toast((Loc.f("Live bait: +%d.", int(res.get("count", 0)))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot craft bait")))
				p_hud.refresh()
			)
			col.add_child(live)


## What the coming night does to a crate: D is thrown out, the rest lose a grade.
static func last_day_text(grade: String, days_left: int) -> String:
	if grade != "D":
		return "Loses a grade today" if days_left <= 0 else "Loses a grade tomorrow"
	return "Spoils today!" if days_left <= 0 else "Spoils tomorrow!"


static func _urgent_spoil_warning(crates: Array) -> String:
	var best_grade := ""
	var best_days := 99
	for c_var: Variant in crates:
		var c: Dictionary = c_var as Dictionary
		var d := int(c.get("days_until_spoil", 99))
		if d <= 1:
			var g := str(c.get("grade", "D"))
			if best_grade == "" or d < best_days or (d == best_days and g == "D"):
				best_grade = g
				best_days = d
	if best_grade == "":
		return ""
	return last_day_text(best_grade, best_days)


static func _summary_left_text(crates: Array) -> String:
	var n := crates.size()
	if n == 0:
		return "0 crates"
	var all_hand := true
	for c_var: Variant in crates:
		if not bool((c_var as Dictionary).get("hand_caught", false)):
			all_hand = false
			break
	if all_hand:
		return Loc.f("%d crate%s, all hand-caught", [n, "" if n == 1 else "s"])
	return _crates_count_text(n)


static func _crates_count_text(n: int) -> String:
	return Loc.f("%d crate%s", [n, "" if n == 1 else "s"])


static func _section_header(parent: Node, title_text: String, count_text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)

	var tl := Label.new()
	tl.text = title_text
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.add_theme_font_override("font", HarborKit.font_hand())
	tl.add_theme_font_size_override("font_size", 19)
	tl.add_theme_color_override("font_color", HarborKit.CHALK_CREAM)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(tl)

	var cl := _chalk_label(row, 13, true)
	cl.text = count_text
	cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER


static func _bait_metric(parent: Node, value_text: String, label_text: String) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)

	var val := Label.new()
	val.text = value_text
	val.theme_type_variation = &"HarborPrice"
	val.add_theme_font_size_override("font_size", 20)
	val.add_theme_color_override("font_color", HarborKit.CHALK_CREAM)
	val.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	val.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(val)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_override("font", HarborKit.font_hand())
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", HarborKit.CHALK_CREAM)
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lbl)


static func _chalk_batch_row(item: Dictionary, ready: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	row.add_child(_fish_thumb(str(item.get("species_id", "")), 28))

	var info := Label.new()
	info.text = Loc.f("%dx %s", [int(item["qty"]), _item_name(item)])
	info.add_theme_font_override("font", HarborKit.font_hand())
	info.add_theme_font_size_override("font_size", 18)
	info.add_theme_color_override("font_color", HarborKit.CHALK_CREAM)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)

	var leader := HarborKit.make_dotted_leader(Color(HarborKit.CHALK_MUTED, 0.55), 1.1, 6.0)
	leader.custom_minimum_size = Vector2(12, 12)
	row.add_child(leader)

	var tag := _chalk_label(row, 13, true)
	tag.text = (Loc.f("%.1f kg ready", float(item["weight_kg"]))) if ready else (Loc.f("%dd left", int(item["days_remaining"])))
	tag.add_theme_color_override("font_color", HarborKit.CHALK_GOLD)
	return row


static func _empty_slots_row(count: int, slot_h: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for _i in range(count):
		var slot := DashedCrateSlot.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.custom_minimum_size = Vector2(36.0, slot_h)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(slot)
	return row


static func _fish_thumb(sp_id: String, px: int) -> TextureRect:
	var rect := TextureRect.new()
	var path := "res://assets/fish/%s.png" % sp_id
	rect.texture = (load(path) as Texture2D) if ResourceLoader.exists(path) else HudIcons.get_icon("fish", HarborKit.CHALK_CREAM)
	rect.custom_minimum_size = Vector2(px, px)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func _chalk_label(parent: Node, font_sz: int, heading: bool) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", HarborKit.font_heading() if heading else HarborKit.font_body())
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", HarborKit.CHALK_CREAM)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


static func _chalk_muted(parent: Node, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", HarborKit.font_body())
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", HarborKit.CHALK_MUTED)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


static func _compact_button(btn: Button, pad_x: float, pad_top: float, pad_bottom: float) -> void:
	var project_theme := ThemeDB.get_project_theme()
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var base: StyleBox = null
		if project_theme != null and project_theme.has_stylebox(st, btn.theme_type_variation):
			base = project_theme.get_stylebox(st, btn.theme_type_variation)
		else:
			base = btn.get_theme_stylebox(st, btn.theme_type_variation)
		if base is StyleBoxFlat:
			var dup := (base as StyleBoxFlat).duplicate() as StyleBoxFlat
			dup.content_margin_left = pad_x
			dup.content_margin_right = pad_x
			dup.content_margin_top = pad_top
			dup.content_margin_bottom = pad_bottom
			btn.add_theme_stylebox_override(st, dup)


static func _is_colorblind(node: Node) -> bool:
	var tree := node.get_tree()
	if tree == null or tree.root == null:
		return false
	var settings := tree.root.get_node_or_null("Settings")
	return settings != null and bool(settings.call("get_value", "assists/colorblind_cues"))


static func _can_cut_static(crate: Dictionary, p_sim: HarborSim) -> bool:
	if str(crate.get("grade", "")) == "D":
		return true
	var sp: Dictionary = p_sim.species_db.get_by_id(str(crate.get("species_id", "")))
	return bool(sp.get("bycatch", false))


static func _can_live(crate: Dictionary) -> bool:
	var qty := maxi(1, int(crate.get("qty", 1)))
	return bool(crate.get("hand_caught", false)) and float(crate.get("weight_kg", 0.0)) / float(qty) <= 0.6


## "Golden Mackerel" for a rare morph, plain species name otherwise.
static func _item_name(item: Dictionary) -> String:
	return SpeciesDB.display_name(str(item.get("species_name", "Unknown fish")), str(item.get("morph", "normal")))


## Custom-drawn dashed chalk outline for an empty smoker/smoked crate slot.
class DashedCrateSlot extends Control:
	const STROKE := Color(0.71, 0.77, 0.75, 0.45)

	func _draw() -> void:
		var r := Rect2(Vector2(1.5, 1.5), size - Vector2(3.0, 3.0))
		if r.size.x <= 4.0 or r.size.y <= 4.0:
			return
		_draw_dashed(Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y))
		_draw_dashed(Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y))
		_draw_dashed(Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y))
		_draw_dashed(Vector2(r.position.x, r.end.y), Vector2(r.position.x, r.position.y))

	func _draw_dashed(a: Vector2, b: Vector2) -> void:
		var dist := a.distance_to(b)
		if dist <= 0.1:
			return
		var dir := (b - a) / dist
		var pos := 0.0
		var dash := 6.0
		var gap := 4.0
		while pos < dist:
			var p2 := minf(pos + dash, dist)
			draw_line(a + dir * pos, a + dir * p2, STROKE, 1.5, true)
			pos += dash + gap

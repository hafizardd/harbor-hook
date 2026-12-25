class_name StockPanel
extends HudPanel
## Cold store crates with fish cards, spoil countdown pips, smoking batches and smoked stock.
## Eligible crates can also be cut into bait once the Bait Station is built.

const GRADE_COLORS := {
	"A": Color(0.184, 0.561, 0.384),
	"B": Color(0.18, 0.50, 0.54),
	"C": Color(0.78, 0.54, 0.18),
	"D": Color(0.45, 0.48, 0.50),
}


func _init() -> void:
	panel_id = "stock"


func get_title() -> String:
	return "Cold Store & Smokehouse"


func _build(_box: VBoxContainer) -> void:
	build_stock_content(content, sim, hud)


## Shared builder used by both StockPanel and MarketPanel's Cold Store tab.
static func build_stock_content(target: VBoxContainer, p_sim: HarborSim, p_hud: HarborHUD) -> void:
	# Balanced 3-tile summary strip (no dash/pipe separators).
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 6)
	target.add_child(stats)
	_stat_tile(stats, "Store", Loc.f("Lv.%d", p_sim.cold_store_level), HudIcons.TEAL)
	_stat_tile(stats, "Bait cut", str(p_sim.tackle.bait_cut), HarborHUD.INK_MUTED)
	_stat_tile(stats, "Live Bait", str(p_sim.tackle.bait_live), HarborHUD.GOOD_GREEN)

	_section_label(target, Loc.f("Fresh crates (%d)", p_sim.cold_store.size()))
	if p_sim.cold_store.is_empty():
		_muted_center(target, "Empty. Land a catch to fill it.")
	for crate in p_sim.cold_store:
		target.add_child(_crate_card(crate, p_sim, p_hud))
	if not p_sim.layout.bait_station_unlocked and _has_bait_crate_static(p_sim):
		var locked := _muted_center(target, "The Bait Station turns small or grade D fish into bait.")
		locked.mouse_filter = Control.MOUSE_FILTER_PASS

	_section_label(target, Loc.f("Smoking (%d)", p_sim.processing_batches.size()))
	if not p_sim.smoker_unlocked:
		var sm_card := _card_box(HarborHUD.ACCENT_ORANGE)
		var sm_row := HBoxContainer.new()
		sm_row.add_theme_constant_override("separation", 8)
		sm_card.add_child(sm_row)
		var sm_lbl := Label.new()
		sm_lbl.text = "Smoked fish never spoils."
		sm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sm_lbl.add_theme_font_size_override("font_size", 13)
		sm_lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		sm_row.add_child(sm_lbl)
		var build_btn := Button.new()
		build_btn.name = "OpenHarborBoardSmokerBtn"
		build_btn.text = "Build Smokehouse"
		build_btn.add_theme_font_size_override("font_size", 12)
		build_btn.custom_minimum_size = Vector2(92, 26)
		build_btn.tooltip_text = "Open the Harbor Board to build the Smokehouse."
		build_btn.pressed.connect(func() -> void:
			p_hud.open_panel("build")
			var bp := p_hud.get_panel("build")
			if bp != null and bp.has_method("select_plot"):
				bp.call("select_plot", "d")
		)
		sm_row.add_child(build_btn)
		target.add_child(sm_card)
	elif p_sim.processing_batches.is_empty():
		_muted_center(target, "No active batches.")
	for batch in p_sim.processing_batches:
		target.add_child(_batch_card(batch, false))

	_section_label(target, Loc.f("Smoked stock (%d)", p_sim.smoked_stock.size()))
	if p_sim.smoked_stock.is_empty():
		_muted_center(target, "None ready yet.")
	for smoked in p_sim.smoked_stock:
		target.add_child(_batch_card(smoked, true))


static func _crate_card(crate: Dictionary, p_sim: HarborSim, p_hud: HarborHUD) -> PanelContainer:
	var cid := int(crate["id"])
	var grade := str(crate.get("grade", "C"))
	var gcol: Color = GRADE_COLORS.get(grade, GRADE_COLORS["C"])
	var card := _card_box(gcol)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	row.add_child(_fish_thumb(str(crate.get("species_id", "")), 56))

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	row.add_child(info)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 5)
	info.add_child(top)
	var name_lbl := Label.new()
	name_lbl.text = _item_name(crate)
	name_lbl.add_theme_font_override("font", HEADING_FONT)
	name_lbl.add_theme_font_size_override("font_size", 13)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(name_lbl)
	_badge(top, Loc.f("Grade %s", grade), gcol)

	var meta := Label.new()
	var days_left := int(crate.get("days_until_spoil", 0))
	meta.text = Loc.f("%d fish, %.1f kg, fresh for %d days", [int(crate["qty"]), float(crate["weight_kg"]), days_left])
	meta.add_theme_font_size_override("font_size", 12)
	meta.add_theme_color_override("font_color", HudIcons.RED if days_left <= 1 else HarborHUD.INK_MUTED)
	info.add_child(meta)

	var badges := HBoxContainer.new()
	badges.add_theme_constant_override("separation", 4)
	info.add_child(badges)
	if days_left <= 1:
		_badge(badges, last_day_text(grade, days_left), HudIcons.RED)
	if bool(crate.get("hand_caught", false)):
		_badge(badges, "Hand-caught", HarborHUD.ACCENT_ORANGE)
	if bool(crate.get("alive", false)):
		_badge(badges, "Alive", HarborHUD.GOOD_GREEN)

	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 3)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(actions)
	if p_sim.smoker_unlocked:
		var smoke := Button.new()
		smoke.text = Loc.f("Smoke $%d", int(SimInventory.SMOKING_FEE))
		smoke.add_theme_font_size_override("font_size", 12)
		smoke.disabled = p_sim.money < SimInventory.SMOKING_FEE
		smoke.tooltip_text = Loc.f("Need $%d.", int(SimInventory.SMOKING_FEE)) if smoke.disabled else "Smoke this crate so it never spoils."
		smoke.pressed.connect(func() -> void:
			var r := p_sim.start_smoking(cid)
			if not bool(r.get("ok", false)):
				p_hud.show_toast(str(r.get("reason", "Cannot smoke")))
			p_hud.refresh()
		)
		actions.add_child(smoke)
	if p_sim.layout.bait_station_unlocked:
		if _can_cut_static(crate, p_sim):
			var cut := Button.new()
			cut.name = "CraftCut_%d" % cid
			cut.text = "Cut Bait"
			cut.icon = HudIcons.get_icon("bait")
			cut.add_theme_font_size_override("font_size", 12)
			cut.add_theme_constant_override("icon_max_width", 12)
			cut.tooltip_text = Loc.f("Cut this grade-D or bycatch crate into %d bait.", int(crate["qty"]))
			cut.pressed.connect(func() -> void:
				var res := p_sim.tackle.craft_cut_bait(cid)
				p_hud.show_toast((Loc.f("Cut %d bait.", int(res.get("count", 0)))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot craft bait")))
				p_hud.refresh()
			)
			actions.add_child(cut)
		elif _can_live(crate):
			var live := Button.new()
			live.name = "CraftLive_%d" % cid
			live.text = "Live Bait"
			live.icon = HudIcons.get_icon("fish")
			live.add_theme_font_size_override("font_size", 12)
			live.add_theme_constant_override("icon_max_width", 12)
			live.tooltip_text = Loc.f("Turn this small hand-caught fish into %d live bait.", int(crate["qty"]))
			live.pressed.connect(func() -> void:
				var res := p_sim.tackle.craft_live_bait(cid)
				p_hud.show_toast((Loc.f("Live bait: +%d.", int(res.get("count", 0)))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot craft bait")))
				p_hud.refresh()
			)
			actions.add_child(live)
	return card


## What the coming night does to a crate: D is thrown out, the rest lose a grade.
static func last_day_text(grade: String, days_left: int) -> String:
	if grade != "D":
		return "Loses a grade today" if days_left <= 0 else "Loses a grade tomorrow"
	return "Spoils today!" if days_left <= 0 else "Spoils tomorrow!"


static func _batch_card(item: Dictionary, ready: bool) -> PanelContainer:
	var card := _card_box(HarborHUD.GOOD_GREEN if ready else HarborHUD.ACCENT_ORANGE)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	row.add_child(_fish_thumb(str(item.get("species_id", "")), 32))
	var info := Label.new()
	info.text = Loc.f("%dx %s", [int(item["qty"]), _item_name(item)])
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_font_override("font", HEADING_FONT)
	info.add_theme_font_size_override("font_size", 13)
	row.add_child(info)
	var tag := Label.new()
	tag.text = (Loc.f("%.1f kg ready", float(item["weight_kg"]))) if ready else (Loc.f("%dd left", int(item["days_remaining"])))
	tag.add_theme_font_override("font", HEADING_FONT)
	tag.add_theme_font_size_override("font_size", 13)
	tag.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN if ready else HarborHUD.ACCENT_ORANGE)
	row.add_child(tag)
	return card


static func _stat_tile(parent: Node, k: String, v: String, col: Color) -> void:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.955, 0.928, 0.875)
	sb.border_color = Color(0.84, 0.77, 0.65, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 5.0
	pc.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	pc.add_child(vb)
	var kl := Label.new()
	kl.text = k
	kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kl.add_theme_font_size_override("font_size", 12)
	kl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	vb.add_child(kl)
	var vl := Label.new()
	vl.text = v
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vl.add_theme_font_override("font", HEADING_FONT)
	vl.add_theme_font_size_override("font_size", 13)
	vl.add_theme_color_override("font_color", col)
	vb.add_child(vl)
	parent.add_child(pc)


static func _fish_thumb(sp_id: String, px: int) -> TextureRect:
	var rect := TextureRect.new()
	var path := "res://assets/fish/%s.png" % sp_id
	rect.texture = (load(path) as Texture2D) if ResourceLoader.exists(path) else HudIcons.get_icon("fish")
	rect.custom_minimum_size = Vector2(px, px)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return rect


static func _card_box(border: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.992, 0.978, 0.945, 1.0)
	sb.border_color = Color(border.r, border.g, border.b, 0.55)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(9)
	sb.content_margin_left = 13.0
	sb.content_margin_right = 13.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 11.0
	pc.add_theme_stylebox_override("panel", sb)
	return pc


static func _section_label(parent: Node, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", HEADING_FONT)
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	parent.add_child(l)


static func _muted_center(parent: Node, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	parent.add_child(l)
	return l


static func _badge(parent: Node, text: String, bg: Color) -> void:
	var badge := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = bg.darkened(0.25)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 5.0
	style.content_margin_right = 5.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 1.0
	style.anti_aliasing_size = 1.2
	badge.add_theme_stylebox_override("panel", style)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(badge)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	badge.add_child(lbl)


static func _has_bait_crate_static(p_sim: HarborSim) -> bool:
	for crate in p_sim.cold_store:
		if _can_cut_static(crate, p_sim) or _can_live(crate):
			return true
	return false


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
	var morph := str(item.get("morph", "normal"))
	var species_name := str(item.get("species_name", "Fish"))
	return Loc.f("%s %s", [morph.capitalize(), species_name]) if morph != "normal" and morph != "" else species_name

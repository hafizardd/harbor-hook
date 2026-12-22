class_name NetLoftPanel
extends HudPanel
## The Net Loft (#41): the owner's rod, reel and line bench, the lure cabinet
## and the Bait Station that turns grade-D or small hand-caught fish into bait.

const GEAR_ICONS := {"rod": "rod", "reel": "winch", "line": "net"}
const GEAR_STAT_LABELS := {
	"cast_range": "m cast",
	"band_bonus": "% band",
	"aim_steady": "% steady aim",
	"reel_speed": "% reel speed",
	"capacity": "% line capacity",
	"drag": "% drag",
	"line_strength": "% strength",
	"stealth": "% stealth",
}
const GEAR_STAT_KEYS := {
	"rod": ["cast_range", "band_bonus", "aim_steady"],
	"reel": ["reel_speed", "capacity", "drag"],
	"line": ["line_strength", "stealth"],
}


func _init() -> void:
	panel_id = "netloft"
	custom_minimum_size = Vector2(452, 0)


func get_title() -> String:
	return "Net Loft"


func _build(_box: VBoxContainer) -> void:
	add_section("Gear bench")
	var gear_row := VBoxContainer.new()
	gear_row.add_theme_constant_override("separation", 6)
	content.add_child(gear_row)
	for slot in SimGear.SLOTS:
		gear_row.add_child(_gear_card(slot))

	add_section("Lure cabinet")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	content.add_child(grid)
	for lure in sim.tackle.catalog():
		grid.add_child(_lure_card(lure))

	_build_bait_station()


# --- Gear bench ---

func _gear_card(slot: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(str(GEAR_ICONS.get(slot, "rod")))
	ic.custom_minimum_size = Vector2(22, 22)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	col.add_child(head)
	var title := _label(head, slot.capitalize(), HarborHUD.ACCENT_ORANGE)
	title.add_theme_font_override("font", HEADING_FONT)
	title.add_theme_font_size_override("font_size", 13)
	_label(head, "T%d" % sim.gear.tier(slot), HarborHUD.INK_MUTED)
	var now_lbl := _label(head, sim.gear.tier_name(slot), HarborHUD.INK_MUTED)
	now_lbl.add_theme_font_size_override("font_size", 11)
	now_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	now_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var next := sim.gear.next_tier(slot)
	if next <= 0:
		var max_lbl := _label(col, "Top tier reached.", HarborHUD.GOOD_GREEN, true)
		max_lbl.add_theme_font_size_override("font_size", 11)
		return card

	var next_lbl := _label(col, "Next: %s (T%d)" % [sim.gear.tier_name(slot, next), next])
	next_lbl.add_theme_font_size_override("font_size", 11)
	var delta_parts := _gear_delta_parts(slot, next)
	var delta_text := ", ".join(delta_parts.slice(0, mini(2, delta_parts.size()))) if not delta_parts.is_empty() else "A little better all round."
	var delta := _label(col, delta_text, HarborHUD.INK_MUTED, true)
	delta.add_theme_font_size_override("font_size", 10)
	delta.tooltip_text = "Then: %s" % ", ".join(delta_parts)
	delta.mouse_filter = Control.MOUSE_FILTER_PASS

	if slot == "rod" and next == 4:
		_gear_master_rod(col)
		return card

	var cost := sim.gear.cost(slot)
	var buy := Button.new()
	buy.name = "GearBuy_%s" % slot
	buy.text = "Buy $%d" % cost
	buy.custom_minimum_size = Vector2(78, 30)
	buy.add_theme_font_size_override("font_size", 11)
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	buy.disabled = sim.money < float(cost)
	buy.tooltip_text = ("Need $%d." % cost if buy.disabled else "Buy the %s." % sim.gear.tier_name(slot, next)) + "\nThen: " + ", ".join(delta_parts)
	var unlock_key := "%s:%d" % [slot, next]
	if add_task_rows(col, sim, unlock_key):
		buy.disabled = true
		buy.tooltip_text = "%s to unlock." % sim.unlocks.reason(unlock_key)
	buy.pressed.connect(func() -> void:
		var res := sim.gear.buy(slot)
		hud.show_toast(("Bought the %s." % str(res.get("name", slot))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot buy")))
	)
	row.add_child(buy)
	return card


func _gear_master_rod(col: VBoxContainer) -> void:
	var found := mini(sim.inventory.discovered_species.size(), SimQuests.MASTER_ROD_SPECIES)
	var ready := sim.quests.master_rod_ready()
	var progress := _label(col, "Gunnar's master rod: %d/%d species" % [found, SimQuests.MASTER_ROD_SPECIES],
		HarborHUD.GOOD_GREEN if ready else HarborHUD.INK_MUTED)
	progress.add_theme_font_size_override("font_size", 12)
	var claim := Button.new()
	claim.name = "GearBuy_rod"
	claim.text = "Claim" if ready else "Locked"
	claim.disabled = not ready
	claim.tooltip_text = "Gunnar builds it free once ten species are in the journal." if not ready else "Claim Gunnar's free master rod."
	claim.pressed.connect(func() -> void:
		var res := sim.gear.buy("rod")
		hud.show_toast("Gunnar's master rod claimed!" if bool(res.get("ok", false)) else str(res.get("reason", "Cannot claim")))
	)
	col.add_child(claim)


func _gear_delta_parts(slot: String, next: int) -> Array[String]:
	var cur: Dictionary = sim.gear.tier_entry(slot)
	var nxt: Dictionary = sim.gear.tier_entry(slot, next)
	var parts: Array[String] = []
	for raw_key in GEAR_STAT_KEYS.get(slot, []):
		var key := str(raw_key)
		var a := float(cur.get(key, 0.0))
		var b := float(nxt.get(key, 0.0))
		if is_equal_approx(a, b):
			continue
		var label := str(GEAR_STAT_LABELS.get(key, key))
		if key in ["cast_range"]:
			parts.append("+%.1f %s" % [b - a, label])
		elif key in ["band_bonus", "aim_steady", "line_strength", "stealth"]:
			parts.append("+%d%s" % [int(round((b - a) * 100.0)), label])
		elif key in ["reel_speed", "drag", "capacity"] and a > 0.0:
			parts.append("+%d%s" % [int(round((b / a - 1.0) * 100.0)), label])
		else:
			parts.append("+%.2f %s" % [b - a, label])
	return parts


# --- Lure cabinet ---

func _lure_card(lure: Dictionary) -> PanelContainer:
	var lure_id := str(lure.get("id", ""))
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _plate_style(Color(0.80, 0.70, 0.55)))
	card.tooltip_text = str(lure.get("description", ""))
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 3)
	card.add_child(stack)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	stack.add_child(row)

	var swatch := PanelContainer.new()
	swatch.custom_minimum_size = Vector2(18, 18)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var swatch_style := StyleBoxFlat.new()
	swatch_style.bg_color = Color.html(str(lure.get("color", "#d9dee2")))
	swatch_style.border_color = swatch_style.bg_color.darkened(0.35)
	swatch_style.set_border_width_all(1)
	swatch_style.set_corner_radius_all(4)
	swatch.add_theme_stylebox_override("panel", swatch_style)
	row.add_child(swatch)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 1)
	row.add_child(col)
	var title := _label(col, str(lure.get("name", lure_id)))
	title.add_theme_font_override("font", HEADING_FONT)
	title.add_theme_font_size_override("font_size", 13)
	var meta := "%s, %s" % [FishingLure.best_label(lure), str(lure.get("depth", "shallow"))]
	_label(col, meta, HarborHUD.INK_MUTED).add_theme_font_size_override("font_size", 11)
	if bool(lure.get("bait", false)):
		var bait := _label(col, "%d cut, %d live. Craft at the Bait Station." % [sim.tackle.bait_cut, sim.tackle.bait_live], HarborHUD.INK_MUTED, true)
		bait.add_theme_font_size_override("font_size", 11)
		return card
	var count := int(lure.get("count", 0))
	var stock := _label(col, "In the box: %d" % count if count > 0 else "Out of stock.", HarborHUD.INK_MUTED if count > 0 else HarborHUD.ACCENT_ORANGE_HOVER)
	stock.add_theme_font_size_override("font_size", 11)
	col.add_child(_wear_row(float(lure.get("wear", 0.0))))

	var cost := int(lure.get("cost", 10))
	var buy := Button.new()
	buy.name = "LureBuy_%s" % lure_id
	buy.text = "Buy ($%d)" % cost
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	buy.disabled = sim.money < float(cost)
	buy.tooltip_text = "Need $%d." % cost if buy.disabled else "Add one to the tackle box."
	if add_task_rows(stack, sim, "lure:" + lure_id):
		buy.disabled = true
		buy.tooltip_text = "%s to unlock." % sim.unlocks.reason("lure:" + lure_id)
	buy.pressed.connect(func() -> void:
		var res := sim.tackle.buy_lure(lure_id)
		hud.show_toast(("Bought a %s." % str(lure.get("name", lure_id))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot buy")))
		hud.refresh()
	)
	row.add_child(buy)
	return card


func _wear_row(wear: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	var cap := _label(row, "Wear", HarborHUD.INK_MUTED)
	cap.add_theme_font_size_override("font_size", 10)
	var filled := int(round(clampf(wear, 0.0, 1.0) * 5.0))
	for i in 5:
		var pip := PanelContainer.new()
		pip.custom_minimum_size = Vector2(9, 6)
		var style := StyleBoxFlat.new()
		style.bg_color = HarborHUD.ACCENT_ORANGE if i < filled else Color(0.80, 0.70, 0.55, 0.4)
		style.set_corner_radius_all(2)
		pip.add_theme_stylebox_override("panel", style)
		row.add_child(pip)
	return row


# --- Bait Station ---

func _build_bait_station() -> void:
	add_section("Bait Station")
	add_label("Stock: %d cut bait, %d live bait." % [sim.tackle.bait_cut, sim.tackle.bait_live], HarborHUD.INK_MUTED)
	if not sim.layout.bait_station_unlocked:
		var build := add_button("Build Bait Station ($%d)" % int(SimHarborLayout.BAIT_STATION_COST), _on_build_station,
			sim.money < SimHarborLayout.BAIT_STATION_COST,
			"Need $%d." % int(SimHarborLayout.BAIT_STATION_COST) if sim.money < SimHarborLayout.BAIT_STATION_COST else "Turns grade-D and small hand-caught fish into bait.")
		build.name = "BuildBaitStation"
		if add_task_rows(content, sim, "building:bait_station"):
			build.disabled = true
			build.tooltip_text = "%s to unlock." % sim.unlocks.reason("building:bait_station")
		return

	var listed := 0
	for crate in sim.cold_store:
		var cid := int(crate["id"])
		if _can_cut(crate):
			listed += 1
			var cut_btn := add_row(_crate_text(crate), "Cut bait", func() -> void:
				var res := sim.tackle.craft_cut_bait(cid)
				hud.show_toast(("Cut %d bait." % int(res.get("count", 0))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot craft bait")))
				hud.refresh()
			)
			cut_btn.name = "CraftCut_%d" % cid
			cut_btn.icon = HudIcons.get_icon("bait")
		elif _can_live(crate):
			listed += 1
			var live_btn := add_row(_crate_text(crate), "Live bait", func() -> void:
				var res := sim.tackle.craft_live_bait(cid)
				hud.show_toast(("Live bait: +%d." % int(res.get("count", 0))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot craft bait")))
				hud.refresh()
			)
			live_btn.name = "CraftLive_%d" % cid
			live_btn.icon = HudIcons.get_icon("fish")
	if listed == 0:
		add_label("No eligible crates.", HarborHUD.INK_MUTED)


func _on_build_station() -> void:
	if sim.unlock_bait_station():
		hud.show_toast("Bait Station built: grade-D fish can become bait.")
	else:
		hud.show_toast("Need $%d for the Bait Station." % int(SimHarborLayout.BAIT_STATION_COST))


func _can_cut(crate: Dictionary) -> bool:
	if str(crate.get("grade", "")) == "D":
		return true
	var sp: Dictionary = sim.species_db.get_by_id(str(crate.get("species_id", "")))
	return bool(sp.get("bycatch", false))


func _can_live(crate: Dictionary) -> bool:
	var qty := maxi(1, int(crate.get("qty", 1)))
	return bool(crate.get("hand_caught", false)) and float(crate.get("weight_kg", 0.0)) / float(qty) <= 0.6


func _crate_text(crate: Dictionary) -> String:
	return "Grade %s: %dx %s (%.1f kg)%s" % [
		str(crate.get("grade", "C")), int(crate.get("qty", 1)), str(crate.get("species_name", "Fish")),
		float(crate.get("weight_kg", 0.0)), " (hand-caught)" if bool(crate.get("hand_caught", false)) else "",
	]


# --- Small helpers ---

func _label(parent: Node, text: String, color: Color = Color(0, 0, 0, 0), wrap: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	if color.a > 0.0:
		lbl.add_theme_color_override("font_color", color)
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(lbl)
	return lbl


func _plate_style(border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.97, 0.95, 0.91, 1.0)
	sb.border_color = Color(border.r, border.g, border.b, 0.55)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 7.0
	sb.anti_aliasing_size = 1.2
	return sb

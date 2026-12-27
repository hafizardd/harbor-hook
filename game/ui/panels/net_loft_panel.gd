class_name NetLoftPanel
extends HudPanel
## The Net Loft (#41): the owner's rod, reel and line bench, the lure cabinet
## and the Bait Station that turns grade-D or small hand-caught fish into bait.

const GEAR_ICONS := {"rod": "rod", "reel": "winch", "line": "net"}
const GEAR_STAT_INFO := {
	"cast_range": {"label": "Cast reach", "max": 24.0, "unit": "m"},
	"band_bonus": {"label": "Green zone", "max": 0.25, "pct": true},
	"aim_steady": {"label": "Steady aim", "max": 0.60, "pct": true},
	"reel_speed": {"label": "Reel speed", "max": 2.6, "ratio_pct": true},
	"capacity": {"label": "Line capacity", "max": 100.0, "unit": "m"},
	"drag": {"label": "Reel power", "max": 1.35, "ratio_pct": true},
	"line_strength": {"label": "Line strength", "max": 1.65, "pct_offset": true},
	"stealth": {"label": "Line stealth", "max": 0.25, "pct": true},
}
const GEAR_STAT_KEYS := {
	"rod": ["cast_range", "band_bonus", "aim_steady"],
	"reel": ["reel_speed", "capacity", "drag"],
	"line": ["line_strength", "stealth"],
}


func _init() -> void:
	panel_id = "netloft"


func get_title() -> String:
	return "Net Loft"


func _state_signature() -> String:
	if sim == null:
		return ""
	var parts := PackedStringArray([
		sim.view_harbor().id, "%.2f" % sim.money, str(sim.know_how),
		str(sim.gear.to_dict()), str(sim.tackle.to_dict()),
		str(sim.inventory.to_dict()), "1" if sim.quests.master_rod_ready() else "0",
		str(sim.pots.to_dict()),
		"1" if sim.layout.bait_station_unlocked else "0",
		str(sim.unlocks.to_dict()),
		"1" if panel_colorblind() else "0", panel_locale(),
	])
	return "|".join(parts)


func _build(_box: VBoxContainer) -> void:
	add_section("Rod, reel and line")
	var gear_row := VBoxContainer.new()
	gear_row.add_theme_constant_override("separation", 10)
	content.add_child(gear_row)
	for slot in SimGear.SLOTS:
		gear_row.add_child(_gear_card(slot))

	add_section("Lures")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	content.add_child(grid)
	for lure in sim.tackle.catalog():
		grid.add_child(_lure_card(lure))

	_build_pots()
	_build_bait_station()


# --- Gear bench ---

func _gear_card(slot: String) -> PanelContainer:
	var tier := sim.gear.tier(slot)
	var max_tier := 4
	var next := sim.gear.next_tier(slot)
	var card := UpgradeCard.make(slot.capitalize(), str(GEAR_ICONS.get(slot, "rod")), tier, max_tier, "T")
	card.name = "GearCard_%s" % slot
	var cur: Dictionary = sim.gear.tier_entry(slot)
	if next <= 0:
		card.add_transition_line(sim.gear.tier_name(slot), "", true)
		_add_gear_stat_bars(card, slot, cur, cur)
		var max_lbl := _label(card.body, "Best there is", HarborHUD.GOOD_GREEN, true)
		max_lbl.add_theme_font_size_override("font_size", 13)
		return card

	var nxt: Dictionary = sim.gear.tier_entry(slot, next)
	card.add_transition_line(sim.gear.tier_name(slot), sim.gear.tier_name(slot, next))
	_add_gear_stat_bars(card, slot, cur, nxt)

	if slot == "rod" and next == 4:
		_gear_master_rod(card)
		return card

	var delta_parts := _gear_delta_parts(slot, next)
	var cost := sim.gear.cost(slot)
	var buy := Button.new()
	buy.name = "GearBuy_%s" % slot
	buy.text = "Buy"
	buy.custom_minimum_size = Vector2(92, 30)
	buy.add_theme_font_size_override("font_size", 13)
	buy.disabled = sim.money < float(cost)
	buy.tooltip_text = (Loc.f("Need $%d.", cost) if buy.disabled else Loc.f("Buy the %s.", sim.gear.tier_name(slot, next))) + ("\n" + Loc.f("Then: %s", Loc.join(", ", delta_parts)) if not delta_parts.is_empty() else "")
	var unlock_key := "%s:%d" % [slot, next]
	if add_task_rows(card.body, sim, unlock_key):
		buy.disabled = true
		buy.tooltip_text = Loc.f("%s to unlock.", sim.unlocks.reason(unlock_key))
	buy.pressed.connect(func() -> void:
		var res := sim.gear.buy(slot)
		hud.show_toast((Loc.f("Bought the %s.", str(res.get("name", slot)))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot buy")))
	)
	card.add_action_row(Money.text(cost), buy)
	return card


func _add_gear_stat_bars(card: UpgradeCard, slot: String, cur: Dictionary, nxt: Dictionary) -> void:
	for raw_key in GEAR_STAT_KEYS.get(slot, []):
		var key := str(raw_key)
		var info: Dictionary = GEAR_STAT_INFO.get(key, {"label": key, "max": 1.0})
		var a := float(cur.get(key, 0.0))
		var b := float(nxt.get(key, 0.0))
		var max_v := float(info.get("max", maxf(1.0, maxf(a, b))))
		var before_txt := ""
		var after_txt := ""
		if key == "cast_range":
			before_txt = Loc.f("%.1f m", a)
			after_txt = Loc.f("%.1f m", b)
		elif key == "capacity":
			before_txt = Loc.f("%.0f m", a)
			after_txt = Loc.f("%.0f m", b)
		elif bool(info.get("pct", false)):
			before_txt = "%d%%" % int(round(a * 100.0))
			after_txt = "%d%%" % int(round(b * 100.0))
		elif bool(info.get("pct_offset", false)):
			before_txt = "%d%%" % int(round(a * 100.0))
			after_txt = "%d%%" % int(round(b * 100.0))
		elif bool(info.get("ratio_pct", false)):
			before_txt = Loc.f("%.2fx", a)
			after_txt = Loc.f("%.2fx", b)
		else:
			before_txt = "%.2f" % a
			after_txt = "%.2f" % b
		card.add_stat_bar(str(info.get("label", key)), a, b, max_v, before_txt, after_txt, cur != nxt)


func _gear_master_rod(card: UpgradeCard) -> void:
	var found := mini(sim.inventory.discovered_species.size(), SimQuests.MASTER_ROD_SPECIES)
	var ready := sim.quests.master_rod_ready()
	var progress := _label(card.body, Loc.f("Gunnar's master rod: %d/%d species", [found, SimQuests.MASTER_ROD_SPECIES]),
		HarborHUD.GOOD_GREEN if ready else HarborHUD.INK_MUTED)
	progress.add_theme_font_size_override("font_size", 13)
	var claim := Button.new()
	claim.name = "GearBuy_rod"
	claim.text = "Claim" if ready else "Locked"
	claim.custom_minimum_size = Vector2(92, 30)
	claim.disabled = not ready
	claim.tooltip_text = "Gunnar builds it free once ten species are in the journal." if not ready else "Claim Gunnar's free master rod."
	claim.pressed.connect(func() -> void:
		var res := sim.gear.buy("rod")
		hud.show_toast("Gunnar's master rod claimed!" if bool(res.get("ok", false)) else str(res.get("reason", "Cannot claim")))
	)
	card.add_action_row("Free reward" if ready else "Journal goal", claim)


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
		var info: Dictionary = GEAR_STAT_INFO.get(key, {"label": key})
		var lbl := str(info.get("label", key)).to_lower()
		if key in ["cast_range"]:
			parts.append(Loc.f("+%.1f m %s", [b - a, lbl]))
		elif key in ["capacity"]:
			parts.append(Loc.f("+%.0f m %s", [b - a, lbl]))
		elif key in ["band_bonus", "aim_steady", "line_strength", "stealth"]:
			parts.append(Loc.f("+%d%% %s", [int(round((b - a) * 100.0)), lbl]))
		elif key in ["reel_speed", "drag"] and a > 0.0:
			parts.append(Loc.f("+%d%% %s", [int(round((b / a - 1.0) * 100.0)), lbl]))
		else:
			parts.append(Loc.f("+%.2f %s", [b - a, lbl]))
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
	stack.add_theme_constant_override("separation", 9)
	card.add_child(stack)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	stack.add_child(row)

	var swatch := PanelContainer.new()
	swatch.custom_minimum_size = Vector2(18, 18)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var sw_hex := str(lure.get("color", "#d9dee2"))
	var swatch_style := get_cached_style("sw|" + sw_hex, func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = Color.html(sw_hex)
		s.border_color = s.bg_color.darkened(0.35)
		s.set_border_width_all(1)
		s.set_corner_radius_all(4)
		return s
	)
	swatch.add_theme_stylebox_override("panel", swatch_style)
	row.add_child(swatch)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3)
	row.add_child(col)
	var title := _label(col, str(lure.get("name", lure_id)))
	title.add_theme_font_override("font", HEADING_FONT)
	title.add_theme_font_size_override("font_size", 14)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var meta := FishingLure.depth_label(lure)
	var meta_lbl := _label(col, meta, HarborHUD.INK_MUTED)
	meta_lbl.add_theme_font_size_override("font_size", 13)
	meta_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if bool(lure.get("bait", false)):
		var bait := _label(col, Loc.f("%d cut and %d live", [sim.tackle.bait_cut, sim.tackle.bait_live]), HarborHUD.INK_MUTED, true)
		bait.add_theme_font_size_override("font_size", 13)
		return card
	var count := int(lure.get("count", 0))
	var stock := _label(col, Loc.f("You have %d", count) if count > 0 else "None left", HarborHUD.INK_MUTED if count > 0 else HarborHUD.ACCENT_ORANGE_HOVER)
	stock.add_theme_font_size_override("font_size", 13)
	if float(lure.get("wear", 0.0)) > 0.0:
		col.add_child(_wear_row(float(lure.get("wear", 0.0))))

	var cost := int(lure.get("cost", 10))
	var buy := Button.new()
	buy.name = "LureBuy_%s" % lure_id
	buy.text = Loc.f("Buy ($%d)", cost)
	buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy.add_theme_font_size_override("font_size", 13)
	buy.disabled = sim.money < float(cost)
	buy.tooltip_text = Loc.f("Need $%d.", cost) if buy.disabled else "Add one to the tackle box."
	if add_task_rows(stack, sim, "lure:" + lure_id):
		buy.disabled = true
		buy.tooltip_text = Loc.f("%s to unlock.", sim.unlocks.reason("lure:" + lure_id))
	buy.pressed.connect(func() -> void:
		var res := sim.tackle.buy_lure(lure_id)
		hud.show_toast((Loc.f("Bought a %s.", str(lure.get("name", lure_id)))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot buy")))
		hud.refresh()
	)
	stack.add_child(buy)
	return card


func _wear_row(wear: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	var cap := _label(row, "Wear", HarborHUD.INK_MUTED)
	cap.add_theme_font_size_override("font_size", 12)
	var filled := int(round(clampf(wear, 0.0, 1.0) * 5.0))
	var pip_on := get_cached_style("wear_on", func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = HarborHUD.ACCENT_ORANGE
		s.set_corner_radius_all(2)
		return s
	)
	var pip_off := get_cached_style("wear_off", func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0.80, 0.70, 0.55, 0.4)
		s.set_corner_radius_all(2)
		return s
	)
	for i in 5:
		var pip := PanelContainer.new()
		pip.custom_minimum_size = Vector2(9, 6)
		pip.add_theme_stylebox_override("panel", pip_on if i < filled else pip_off)
		row.add_child(pip)
	return row


# --- Pots ---

func _build_pots() -> void:
	add_section("Pots")
	var top := SimPots.number("max_per_harbor")
	var text := Loc.f("You have %d of %d pots", [sim.pots.owned, top])
	if sim.pots.pots_out() > 0:
		text += Loc.f(", %d in the water", sim.pots.pots_out())
	var why := sim.pots.buy_reason()
	var buy := add_row(text, Loc.f("Buy ($%d)", SimPots.number("cost")), func() -> void:
		var res := sim.pots.buy()
		hud.show_toast("Bought a pot. Set it from the Sea Chart (M)." if bool(res["ok"]) else str(res["reason"]))
	, why != "", why if why != "" else "Crab and lobster go in pots. Set them from the Sea Chart (M).")
	buy.name = "BuyPot"
	buy.icon = HudIcons.get_icon("pot")
	add_task_rows(content, sim, SimPots.UNLOCK)


# --- Bait Station ---

func _build_bait_station() -> void:
	add_section("Bait Station")
	if not sim.is_home_view():
		add_label(Loc.f("The Bait Station is on %s. Bait is shared by all harbors.", SimHarbor.HOME_NAME), HarborHUD.INK_MUTED)
		return
	if not sim.layout.bait_station_unlocked:
		var build := add_button(Loc.f("Build Bait Station ($%d)", int(SimHarborLayout.BAIT_STATION_COST)), _on_build_station,
			sim.money < SimHarborLayout.BAIT_STATION_COST,
			Loc.f("Need $%d.", int(SimHarborLayout.BAIT_STATION_COST)) if sim.money < SimHarborLayout.BAIT_STATION_COST else "Turns grade-D and small hand-caught fish into bait.")
		build.name = "BuildBaitStation"
		if add_task_rows(content, sim, "building:bait_station"):
			build.disabled = true
			build.tooltip_text = Loc.f("%s to unlock.", sim.unlocks.reason("building:bait_station"))
		return

	var listed := 0
	for crate in sim.cold_store:
		var cid := int(crate["id"])
		if _can_cut(crate):
			listed += 1
			var cut_btn := add_row(_crate_text(crate), "Cut bait", func() -> void:
				var res := sim.tackle.craft_cut_bait(cid)
				hud.show_toast((Loc.f("Cut %d bait.", int(res.get("count", 0)))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot craft bait")))
				hud.refresh()
			)
			cut_btn.name = "CraftCut_%d" % cid
			cut_btn.icon = HudIcons.get_icon("bait")
		elif _can_live(crate):
			listed += 1
			var live_btn := add_row(_crate_text(crate), "Live bait", func() -> void:
				var res := sim.tackle.craft_live_bait(cid)
				hud.show_toast((Loc.f("Live bait: +%d.", int(res.get("count", 0)))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot craft bait")))
				hud.refresh()
			)
			live_btn.name = "CraftLive_%d" % cid
			live_btn.icon = HudIcons.get_icon("fish")
	if listed == 0:
		add_label("Needs grade D or small hand-caught fish.", HarborHUD.INK_MUTED)


func _on_build_station() -> void:
	if sim.unlock_bait_station():
		hud.show_toast("Bait Station built: grade-D fish can become bait.")
	else:
		hud.show_toast(Loc.f("Need $%d for the Bait Station.", int(SimHarborLayout.BAIT_STATION_COST)))


func _can_cut(crate: Dictionary) -> bool:
	if str(crate.get("grade", "")) == "D":
		return true
	var sp: Dictionary = sim.species_db.get_by_id(str(crate.get("species_id", "")))
	return bool(sp.get("bycatch", false))


func _can_live(crate: Dictionary) -> bool:
	var qty := maxi(1, int(crate.get("qty", 1)))
	return bool(crate.get("hand_caught", false)) and float(crate.get("weight_kg", 0.0)) / float(qty) <= 0.6


func _crate_text(crate: Dictionary) -> String:
	return Loc.f("Grade %s: %dx %s (%.1f kg)%s", [
		str(crate.get("grade", "C")), int(crate.get("qty", 1)), str(crate.get("species_name", "Fish")),
		float(crate.get("weight_kg", 0.0)), " (hand-caught)" if bool(crate.get("hand_caught", false)) else "",
	])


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
	return get_cached_style("plate|" + border.to_html(true), func() -> StyleBox:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.97, 0.95, 0.91, 1.0)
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

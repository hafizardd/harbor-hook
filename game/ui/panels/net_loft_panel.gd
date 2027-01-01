class_name NetLoftPanel
extends HudPanel
## The Net Loft (#41, #270): a green pegboard in a wood frame, with three tabs.
## - Rod, reel and line: every level as a picture on a peg with a paper tag. The
##   strip at the bottom compares the chosen one with the one in use and holds
##   the only Buy button.
## - Lures: a red tackle box, one compartment per lure, and the bait bucket.
## - Pots and bait: the harbor's pots, and the Bait Station that turns grade-D or
##   small hand-caught fish into bait.

const TABS := [["gear", "Rod, reel and line"], ["lures", "Lures"], ["pots", "Pots and bait"]]
const STATS := {
	"rod": ["cast_range", "band_bonus", "aim_steady"],
	"reel": ["reel_speed", "capacity", "drag"],
	"line": ["line_strength", "stealth"],
}
const STAT_NAMES := {
	"cast_range": "Cast reach", "band_bonus": "Green zone", "aim_steady": "Steady aim",
	"reel_speed": "Reel speed", "capacity": "Line on reel", "drag": "Reel power",
	"line_strength": "Line strength", "stealth": "Line stealth",
}
const DEPTHS := [["shallow", "Shallow water"], ["mid", "Mid water"], ["deep", "Deep water"]]
const LURES_PER_ROW := 3

const HEADER_GREEN := Color("#86AB91")
const HEADER_EDGE := Color("#4C7560")
const TAG_BG := Color("#FBF3DF")
const TAG_LOCKED_BG := Color("#DDDCC9")
const COMPARTMENT_BG := Color("#EFE4C6")
const TACKLE_EDGE := Color("#4E1510")
const WATER_BLUE := Color("#BEDDE6")
const RULE := Color("#D9C9A6")

var _tab: String = "gear"
## The piece of gear the bottom strip shows; "" picks the first one for sale.
var _slot: String = ""
var _tier: int = 0


func _init() -> void:
	panel_id = "netloft"


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	super.setup(p_hud, p_sim)
	var parts := use_object_shell("pegboard", "pegboard", {"frame_pad": 12.0, "body_pad_x": 12.0, "body_pad_y": 6.0})
	# No peg holes behind the title.
	var plain := _flat(HEADER_GREEN, 0, 16.0, 12.0)
	plain.border_color = HEADER_EDGE
	plain.set_border_width_all(1)
	(parts["header"] as PanelContainer).add_theme_stylebox_override("panel", plain)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 4)


func get_title() -> String:
	return "Net Loft"


func get_tab() -> String:
	return _tab


func set_tab(tab_id: String) -> void:
	if not TABS.any(func(t: Array) -> bool: return t[0] == tab_id):
		return
	_tab = tab_id
	if visible:
		refresh()
		scroll_box.scroll_vertical = 0


## Puts one piece of gear in the bottom strip; without a level, the next one to buy.
func select_gear(slot: String, tier: int = 0) -> void:
	if not SimGear.SLOTS.has(slot):
		return
	_slot = slot
	_tier = tier if tier > 0 else maxi(sim.gear.next_tier(slot), sim.gear.tier(slot))
	_tier = clampi(_tier, 1, sim.gear.max_tier(slot))
	if visible:
		refresh()


func _state_signature() -> String:
	if sim == null:
		return ""
	return "|".join(PackedStringArray([
		_tab, _slot, str(_tier), sim.view_harbor().id, "%.2f" % sim.money,
		str(sim.gear.to_dict()), str(sim.tackle.to_dict()), str(sim.inventory.to_dict()),
		"1" if sim.quests.master_rod_ready() else "0", str(sim.pots.to_dict()),
		"1" if sim.layout.bait_station_unlocked else "0", str(sim.unlocks.to_dict()),
		"%.2f %.2f" % [sim.town.get_gear_discount(), sim.town.get_lure_discount()],
		"1" if panel_colorblind() else "0", panel_locale(),
	]))


func _build(box: VBoxContainer) -> void:
	for old in top_slot.get_children():
		top_slot.remove_child(old)
		old.queue_free()
	top_slot.add_child(HarborKit.make_tab_strip(TABS, _tab, _on_tab, "NetLoftTab"))
	# The frame of a chosen tag in the last column sticks out a little.
	scroll_box.clip_contents = _tab != "gear"
	match _tab:
		"gear":
			_build_gear(box)
		"lures":
			_build_lures(box)
		"pots":
			_build_pots(box)
			_build_bait_station(box)


func _on_tab(tab_id: String) -> void:
	set_tab(tab_id)
	var tab := top_slot.find_child("NetLoftTab_%s" % tab_id, true, false) as Button
	if tab != null:
		tab.grab_focus()


# --- Rod, reel and line ---

func _build_gear(box: VBoxContainer) -> void:
	_pick_default()
	for slot in SimGear.SLOTS:
		var row := HBoxContainer.new()
		row.name = "GearCard_%s" % slot
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)
		for tier in range(1, sim.gear.max_tier(slot) + 1):
			row.add_child(_gear_item(slot, tier))
	_add_spacer(box)
	box.add_child(_gear_strip())


## Without a choice of the player's own: the first piece that can be bought now,
## else the first that is only short of money, else the first one still to come.
func _pick_default() -> void:
	if _slot != "":
		return
	var best := -1
	for slot in SimGear.SLOTS:
		var next := sim.gear.next_tier(slot)
		if next <= 0:
			continue
		var score := 0
		if _lock_task(slot, next).is_empty():
			score = 2 if sim.money >= float(sim.gear.price(slot, next)) else 1
		if score > best:
			best = score
			_slot = slot
			_tier = next
	if _slot == "":
		_slot = "rod"
		_tier = sim.gear.tier("rod")


func _gear_item(slot: String, tier: int) -> Control:
	var owned := sim.gear.tier(slot)
	var locked := tier > owned + 1 or (tier == owned + 1 and not _lock_task(slot, tier).is_empty())
	var chosen := slot == _slot and tier == _tier
	var tile := MarginContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(col)
	col.add_child(HarborKit.make_picture(HarborKit.picture("res://assets/gear/%s_%d.png" % [slot, tier], locked), Vector2(0, 42)))

	var holder := MarginContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(holder)
	var tag := PanelContainer.new()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_stylebox_override("panel", _tag_style(TAG_LOCKED_BG if locked else TAG_BG))
	holder.add_child(tag)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", -3)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_child(lines)
	var ink := HarborKit.INK_MUTED_DARK if locked else HarborKit.INK_DARK
	lines.add_child(HarborKit.make_fitted_label(sim.gear.tier_name(slot, tier), HarborKit.font_heading(), 14, ink, 103.0))
	lines.add_child(HarborKit.make_label(_main_stat(slot, tier), HarborKit.font_body(), 12, HarborKit.INK_DARK))
	lines.add_child(_gear_state_row(slot, tier, locked, ink))
	if chosen:
		HarborKit.add_selection_frame(holder)

	var hit := HarborKit.make_hit_button()
	hit.name = "GearItem_%s_%d" % [slot, tier]
	hit.tooltip_text = sim.gear.tier_name(slot, tier)
	hit.set_meta("selected", chosen)
	hit.pressed.connect(func() -> void: select_gear(slot, tier))
	tile.add_child(hit)
	return tile


## Last line of a tag: in use, replaced, or the price with a lock when it is not open yet.
func _gear_state_row(slot: String, tier: int, locked: bool, ink: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 20.0
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var owned := sim.gear.tier(slot)
	if tier == owned:
		row.add_child(make_icon_rect("tick", _good(), 11.0))
		row.add_child(HarborKit.make_label("In use", HarborKit.font_heading(), 12, _good()))
	elif tier < owned:
		row.add_child(HarborKit.make_label("Replaced", HarborKit.font_heading(), 12, HarborKit.INK_MUTED_DARK))
	else:
		var price := HarborKit.make_label(_price_text(slot, tier), HarborKit.font_alfa(), 16, ink)
		price.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(price)
		if locked:
			row.add_child(make_icon_rect("lock", HarborKit.INK_MUTED_DARK, 12.0))
	return row


func _gear_strip() -> PanelContainer:
	var owned := sim.gear.tier(_slot)
	var next := sim.gear.next_tier(_slot)
	var strip := _paper(12.0, 6.0)
	strip.name = "GearStrip"
	strip.custom_minimum_size.y = 80.0
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	strip.add_child(col)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	col.add_child(top)
	var title := HarborKit.make_label(sim.gear.tier_name(_slot, _tier), HarborKit.font_alfa(), 16, HarborKit.INK_DARK)
	title.name = "GearStripName"
	top.add_child(title)
	_gear_note(top, owned, next)

	var bottom := HBoxContainer.new()
	bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(bottom)
	var stats := HBoxContainer.new()
	stats.name = "GearStats"
	stats.add_theme_constant_override("separation", 12)
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(stats)
	var cur := sim.gear.tier_entry(_slot)
	var entry := sim.gear.tier_entry(_slot, _tier)
	for raw_key: Variant in STATS[_slot]:
		var key := str(raw_key)
		stats.add_child(_stat(key, float(cur.get(key, 0.0)), float(entry.get(key, 0.0))))
	if _tier > owned:
		bottom.add_child(_gear_buy_button(next))
	return strip


## Right side of the strip's first line: the money left, or what is still in the way.
func _gear_note(row: HBoxContainer, owned: int, next: int) -> void:
	var icon := ""
	var tint := HarborKit.INK_DARK
	var text := ""
	if _tier == owned:
		icon = "tick"
		tint = _good()
		text = "In use" if next > 0 else "Best there is"
	elif _tier < owned:
		text = Loc.f("Replaced by the %s", sim.gear.tier_name(_slot))
	elif _tier > next:
		icon = "lock"
		text = Loc.f("Get the %s first", sim.gear.tier_name(_slot, _tier - 1))
	else:
		var task := _lock_task(_slot, _tier)
		var left := sim.money - float(sim.gear.price(_slot, _tier))
		if not task.is_empty():
			icon = "lock"
			text = Loc.f("%s (%d of %d)", [str(task["label"]), int(task["current"]), int(task["target"])])
		elif _is_master_rod(_slot, _tier):
			text = "Gunnar builds it for free"
		elif left < 0.0:
			icon = "alert"
			tint = _bad()
			text = Loc.f("You need %s more", Money.text(ceilf(-left)))
		else:
			text = Loc.f("You keep %s", Money.text(left))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.size_flags_stretch_ratio = 0.01
	row.add_child(gap)
	if icon != "":
		row.add_child(make_icon_rect(icon, HarborKit.INK_MUTED_DARK if icon == "lock" else tint, 13.0))
	var note := HarborKit.make_label(text, HarborKit.font_heading(), 14, tint)
	note.name = "GearStripNote"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# A long task takes a second line instead of running into the name.
	var name_w := HarborKit.font_alfa().get_string_size(Loc.t(sim.gear.tier_name(_slot, _tier)), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16).x
	var room := 480.0 - name_w - 40.0
	if HarborKit.font_heading().get_string_size(Loc.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14).x > room:
		note.add_theme_font_size_override("font_size", 12)
		note.add_theme_constant_override("line_spacing", -4)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size.x = room
	row.add_child(note)


func _gear_buy_button(next: int) -> Button:
	var slot := _slot
	var tier := _tier
	var price := sim.gear.price(slot, tier)
	var master := _is_master_rod(slot, tier)
	var buy := Button.new()
	buy.name = "GearBuy_%s" % slot
	buy.theme_type_variation = &"HarborMainButton"
	buy.text = "Claim" if master else Loc.f("Buy for %s", Money.text(price))
	buy.custom_minimum_size = Vector2(110, 38)
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var task := _lock_task(slot, tier)
	if tier > next:
		buy.disabled = true
		buy.tooltip_text = Loc.f("Get the %s first", sim.gear.tier_name(slot, tier - 1))
	elif not task.is_empty():
		buy.disabled = true
		buy.tooltip_text = Loc.f("%s to unlock.", Loc.f("%s (%s)", [str(task["label"]), str(task["text"])]))
	elif sim.money < float(price):
		buy.disabled = true
		buy.tooltip_text = Loc.f("Need %s.", Money.text(price))
	else:
		buy.tooltip_text = "Claim Gunnar's free master rod." if master else Loc.f("Buy the %s.", sim.gear.tier_name(slot, tier))
	buy.pressed.connect(_on_buy_gear.bind(slot))
	return buy


func _on_buy_gear(slot: String) -> void:
	var held := content.find_child("GearBuy_%s" % slot, true, false) as Button
	var keyboard := held != null and held.has_focus(true)
	var master := _is_master_rod(slot, sim.gear.next_tier(slot))
	var res := sim.gear.buy(slot)
	if not bool(res.get("ok", false)):
		hud.show_toast(str(res.get("reason", "Cannot buy")))
		return
	hud.show_toast("Gunnar's master rod claimed!" if master else Loc.f("Bought the %s.", str(res.get("name", slot))))
	select_gear(slot)
	if keyboard:
		var buy := content.find_child("GearBuy_%s" % slot, true, false) as Button
		var tile := content.find_child("GearItem_%s_%d" % [slot, _tier], true, false) as Button
		(buy if buy != null and not buy.disabled else tile).grab_focus()


## The first open task in front of a level, or {}. Gunnar's rod counts species.
func _lock_task(slot: String, tier: int) -> Dictionary:
	if _is_master_rod(slot, tier):
		if sim.quests.master_rod_ready():
			return {}
		var found := mini(sim.inventory.discovered_species.size(), SimQuests.MASTER_ROD_SPECIES)
		return {"label": "Log 10 species for Gunnar", "current": found, "target": SimQuests.MASTER_ROD_SPECIES, "text": Loc.f("%s/%s", [str(found), str(SimQuests.MASTER_ROD_SPECIES)])}
	return _first_task("%s:%d" % [slot, tier])


func _first_task(key: String) -> Dictionary:
	if sim.unlocks.is_open(key):
		return {}
	for task in sim.unlocks.tasks_for(key):
		if not bool(task["done"]):
			return task
	return {}


func _is_master_rod(slot: String, tier: int) -> bool:
	return slot == "rod" and tier == 4


func _price_text(slot: String, tier: int) -> String:
	return "Gift" if _is_master_rod(slot, tier) else Money.text(sim.gear.price(slot, tier))


func _main_stat(slot: String, tier: int) -> String:
	var entry := sim.gear.tier_entry(slot, tier)
	match slot:
		"rod":
			return Loc.f("%s m cast", _number(float(entry.get("cast_range", 0.0))))
		"reel":
			return Loc.f("%s m of line", _number(float(entry.get("capacity", 0.0))))
	return Loc.f("%d%% strong", roundi(float(entry.get("line_strength", 0.0)) * 100.0))


func _stat(key: String, before: float, after: float) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.name = "Stat_%s" % key
	col.add_theme_constant_override("separation", -1)
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_child(HarborKit.make_label(str(STAT_NAMES[key]), HarborKit.font_body(), 12, HarborKit.INK_MUTED_DARK))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	col.add_child(row)
	row.add_child(HarborKit.make_label(_stat_text(key, before), HarborKit.font_heading(), 14, HarborKit.INK_DARK))
	if not is_equal_approx(before, after):
		row.add_child(make_icon_rect("arrow_right", HarborKit.INK_DARK, 13.0))
		row.add_child(HarborKit.make_label(_stat_text(key, after), HarborKit.font_heading(), 14, HarborKit.INK_DARK))
	return col


func _stat_text(key: String, value: float) -> String:
	match key:
		"cast_range", "capacity":
			return Loc.f("%s m", _number(value))
		"reel_speed", "drag":
			return Loc.f("%.2fx", value)
		"line_strength":
			return "%d%%" % roundi(value * 100.0)
	var pct := roundi(value * 100.0)
	return "+%d%%" % pct if pct > 0 else "0%"


## 14 or 16.5.
func _number(value: float) -> String:
	return "%d" % int(value) if is_equal_approx(value, roundf(value)) else "%.1f" % value


# --- Lures ---

func _build_lures(box: VBoxContainer) -> void:
	var tackle := PanelContainer.new()
	tackle.name = "TackleBox"
	tackle.add_theme_stylebox_override("panel", HarborKit.surface_style("tackle_box", 12.0, 6.0))
	box.add_child(tackle)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	tackle.add_child(rows)

	var cells: Array[Array] = [] # [lure, group heading or ""]
	for depth: Array in DEPTHS:
		var heading := str(depth[1])
		for lure in sim.tackle.catalog():
			if str(lure.get("depth", "")) == str(depth[0]) and not bool(lure.get("bait", false)):
				cells.append([lure, heading])
				heading = ""
	for from in range(0, cells.size(), LURES_PER_ROW):
		var heads := HBoxContainer.new()
		var row := HBoxContainer.new()
		for line: HBoxContainer in [heads, row]:
			line.add_theme_constant_override("separation", 8)
			rows.add_child(line)
		for i in range(from, mini(from + LURES_PER_ROW, cells.size())):
			var head := HarborKit.make_label(str(cells[i][1]), HarborKit.font_heading(), 14, HarborKit.CHALK_CREAM)
			head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			head.clip_text = true
			heads.add_child(head)
			row.add_child(_lure_card(cells[i][0]))
	_add_spacer(box)
	box.add_child(_bait_strip())


func _lure_card(lure: Dictionary) -> PanelContainer:
	var lure_id := str(lure["id"])
	var key := "lure:" + lure_id
	var task := _first_task(key)
	var card := PanelContainer.new()
	card.name = "LureCard_%s" % lure_id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = 137.0
	card.tooltip_text = str(lure.get("description", ""))
	card.add_theme_stylebox_override("panel", get_cached_style("compartment", func() -> StyleBox:
		var sb := _flat(COMPARTMENT_BG, 6, 8.0, 6.0)
		sb.border_color = TACKLE_EDGE
		sb.set_border_width_all(2)
		sb.border_width_top = 3
		return sb))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	card.add_child(col)
	col.add_child(HarborKit.make_picture(HarborKit.picture("res://assets/gear/lure_%s.png" % lure_id, not task.is_empty()), Vector2(0, 42)))
	col.add_child(HarborKit.make_fitted_label(str(lure.get("name", lure_id)), HarborKit.font_alfa(), 16, HarborKit.INK_DARK, 134.0))
	if task.is_empty():
		var fish: Array = []
		for sp_id: Variant in lure.get("good_for", []):
			fish.append(str(sim.species_db.get_by_id(str(sp_id)).get("name", sp_id)))
		var good := HarborKit.make_label(Loc.join(", ", fish), HarborKit.font_body(), 12, HarborKit.INK_DARK, true)
		good.add_theme_constant_override("line_spacing", -3)
		col.add_child(good)
	else:
		col.add_child(_task_line(task))
	_add_spacer(col)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 4)
	col.add_child(foot)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", -3)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(left)
	var count := int(lure.get("count", 0))
	var wear := float(lure.get("wear", 0.0))
	if not task.is_empty():
		left.add_child(HarborKit.make_label(Loc.f("%d of %d", [int(task["current"]), int(task["target"])]), HarborKit.font_heading(), 14, HarborKit.INK_DARK))
	else:
		left.add_child(HarborKit.make_label(Loc.f("%d left", count) if count > 0 else "None left", HarborKit.font_heading(), 12, HarborKit.INK_DARK))
		if count > 0 and wear >= 0.005:
			left.add_child(HarborKit.make_label(Loc.f("%d%% worn", roundi(wear * 100.0)), HarborKit.font_body(), 12, HarborKit.INK_MUTED_DARK))

	var price := sim.tackle.lure_price(lure_id)
	var buy := _quiet_button("LureBuy_%s" % lure_id, Loc.f("Buy %s", Money.text(price)))
	if not task.is_empty():
		buy.disabled = true
		buy.tooltip_text = Loc.f("%s to unlock.", sim.unlocks.reason(key))
	elif sim.money < float(price):
		buy.disabled = true
		buy.tooltip_text = Loc.f("Need %s.", Money.text(price))
	else:
		buy.tooltip_text = "Add one to the tackle box."
	buy.pressed.connect(func() -> void:
		var res := sim.tackle.buy_lure(lure_id)
		hud.show_toast(Loc.f("Bought a %s.", str(lure.get("name", lure_id))) if bool(res.get("ok", false)) else str(res.get("reason", "Cannot buy")))
		hud.refresh())
	foot.add_child(buy)
	return card


func _bait_strip() -> PanelContainer:
	var strip := _paper(12.0, 6.0)
	strip.name = "BaitStrip"
	var row := HBoxContainer.new()
	strip.add_child(row)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	col.add_child(top)
	top.add_child(HarborKit.make_label("Bait", HarborKit.font_alfa(), 16, HarborKit.INK_DARK))
	top.add_child(HarborKit.make_label(Loc.f("%d cut", sim.tackle.bait_cut), HarborKit.font_heading(), 14, HarborKit.INK_DARK))
	top.add_child(HarborKit.make_label(Loc.f("%d live", sim.tackle.bait_live), HarborKit.font_heading(), 14, HarborKit.INK_DARK))
	col.add_child(HarborKit.make_label("Every fish bites it, live bait best of all", HarborKit.font_body(), 12, HarborKit.INK_MUTED_DARK, true))
	var go := _quiet_button("MakeBait", "Make bait")
	go.pressed.connect(func() -> void: _on_tab("pots"))
	row.add_child(go)
	return strip


# --- Pots ---

func _build_pots(box: VBoxContainer) -> void:
	var top := SimPots.number("max_per_harbor")
	var out := sim.pots.pots_out()
	var task := _first_task(SimPots.UNLOCK)
	var why := sim.pots.buy_reason()
	var card := _paper(16.0, 12.0)
	card.name = "PotCard"
	box.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	row.add_child(HarborKit.make_picture(HarborKit.picture("res://assets/gear/pot.png", not task.is_empty()), Vector2(150, 126)))

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	row.add_child(col)
	col.add_child(HarborKit.make_fitted_label("Crab and lobster pots", HarborKit.font_alfa(), 20, HarborKit.INK_DARK, 306.0))
	# Being short of money shows on the button; the rest needs a sentence.
	var blocked := why != "" and task.is_empty() and (sim.pots.owned >= top or sim.pots.pot_grounds().is_empty())
	if blocked:
		col.add_child(HarborKit.make_label(why, HarborKit.font_body(), 14, HarborKit.INK_DARK, true))
	else:
		col.add_child(_pot_steps())
	if task.is_empty():
		var pegs := HBoxContainer.new()
		pegs.name = "PotPlaces"
		pegs.add_theme_constant_override("separation", 4)
		col.add_child(pegs)
		for i in top:
			pegs.add_child(_pot_place(i, out))
	else:
		col.add_child(_task_line(task, 14))

	_add_spacer(col)
	var foot := HBoxContainer.new()
	col.add_child(foot)
	var counts := VBoxContainer.new()
	counts.add_theme_constant_override("separation", -2)
	counts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	counts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(counts)
	var progress := Loc.f("%d of %d pots", [sim.pots.owned, top]) if task.is_empty() else Loc.f("%d of %d", [int(task["current"]), int(task["target"])])
	counts.add_child(HarborKit.make_label(progress, HarborKit.font_heading(), 14, HarborKit.INK_DARK))
	if out > 0:
		counts.add_child(HarborKit.make_label(Loc.f("%d in the water", out), HarborKit.font_body(), 12, HarborKit.INK_MUTED_DARK))
	var buy := _quiet_button("BuyPot", Loc.f("Buy a pot %s", Money.text(SimPots.number("cost"))))
	buy.disabled = why != ""
	buy.tooltip_text = why if why != "" else "Crab and lobster go in pots. Set them from the Sea Chart (M)."
	buy.pressed.connect(func() -> void:
		var res := sim.pots.buy()
		hud.show_toast("Bought a pot. Set it from the Sea Chart (M)." if bool(res["ok"]) else str(res["reason"])))
	if sim.pots.owned > 0 and not sim.pots.pot_grounds().is_empty():
		var go := _quiet_button("PotsToChart", "Chart (M)")
		go.tooltip_text = "Set your pots, or haul them in"
		go.pressed.connect(func() -> void:
			var ground := str(sim.pots.pot_grounds()[0]["id"])
			if not sim.pots.strings.is_empty():
				ground = str(sim.pots.strings[0]["ground_id"])
			hud.visit_panel("chart")
			hud.select_chart_ground(ground))
		foot.add_child(go)
	foot.add_child(buy)


## How a pot works, from bait to money, in three lines.
func _pot_steps() -> VBoxContainer:
	var steps := VBoxContainer.new()
	steps.name = "PotSteps"
	steps.add_theme_constant_override("separation", 0)
	var grounds := sim.pots.pot_grounds()
	var catch_line := "Sell what crawled in"
	if not grounds.is_empty():
		var sp: Dictionary = sim.species_db.pot_species(str(grounds[0]["id"]))[0]
		catch_line = Loc.f("Sell the %s, about %s each", [str(sp["name"]), Money.text(float(sp["base_price"]))])
	var lines: Array[String] = [
		"Set it on the Sea Chart (M), 1 bait each",
		Loc.f("Haul it in after %d to %d days", [SimPots.number("ready_day"), SimPots.number("best_until")]),
		catch_line,
	]
	for i in lines.size():
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		line.add_child(HarborKit.make_label(str(i + 1), HarborKit.font_heading(), 14, HarborKit.ORANGE_MAIN))
		line.add_child(HarborKit.make_label(lines[i], HarborKit.font_body(), 14, HarborKit.INK_DARK))
		steps.add_child(line)
	return steps


## One of the harbor's places for a pot: ashore, in the water, or free.
func _pot_place(index: int, out: int) -> Control:
	var free := index >= sim.pots.owned
	var in_water := not free and index >= sim.pots.owned - out
	var place := PanelContainer.new()
	place.custom_minimum_size = Vector2(42, 34)
	place.tooltip_text = "Free place" if free else ("In the water" if in_water else "On the quay")
	if free:
		place.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		place.add_child(HarborKit.DashedBox.new())
		return place
	place.add_theme_stylebox_override("panel", get_cached_style("pot|%s" % in_water, func() -> StyleBox:
		var sb := _flat(WATER_BLUE if in_water else Color.WHITE, 4, 4.0, 2.0)
		sb.border_color = HarborKit.INK_DARK
		sb.set_border_width_all(1)
		return sb))
	var holder := Control.new()
	place.add_child(holder)
	var pic := HarborKit.make_picture(HarborKit.picture("res://assets/gear/pot.png"), Vector2.ZERO)
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(pic)
	if in_water:
		var wave := make_icon_rect("wave", HarborKit.INK_DARK, 15.0)
		wave.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		wave.offset_left = -1.0
		wave.offset_top = -13.0
		wave.offset_right = 14.0
		wave.offset_bottom = 2.0
		holder.add_child(wave)
	return place


# --- Bait Station ---

func _build_bait_station(box: VBoxContainer) -> void:
	var card := _paper(16.0, 12.0)
	card.name = "BaitStationCard"
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	card.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	col.add_child(head)
	var title := HarborKit.make_label("Bait Station", HarborKit.font_alfa(), 20, HarborKit.INK_DARK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(HarborKit.make_label(Loc.f("%d cut bait", sim.tackle.bait_cut), HarborKit.font_heading(), 14, HarborKit.INK_DARK))
	head.add_child(HarborKit.make_label(Loc.f("%d live bait", sim.tackle.bait_live), HarborKit.font_heading(), 14, HarborKit.INK_DARK))

	if not sim.is_home_view():
		col.add_child(HarborKit.make_label(Loc.f("The Bait Station is on %s. Bait is shared by all harbors.", SimHarbor.HOME_NAME), HarborKit.font_body(), 14, HarborKit.INK_DARK, true))
		return
	if not sim.layout.bait_station_unlocked:
		_build_station_offer(col)
		return
	var listed := 0
	for crate in sim.cold_store:
		if _can_cut(crate) or _can_live(crate):
			listed += 1
			col.add_child(_rule())
			col.add_child(_bait_row(crate, not _can_cut(crate)))
	col.add_child(_rule())
	if listed == 0:
		col.add_child(HarborKit.make_label("No fish for bait in the Cold Store.", HarborKit.font_heading(), 14, HarborKit.INK_DARK, true))
	col.add_child(HarborKit.make_label("Grade D fish become cut bait. Small hand-caught fish become live bait.", HarborKit.font_body(), 12, HarborKit.INK_MUTED_DARK, true))


func _build_station_offer(col: VBoxContainer) -> void:
	var cost := int(SimHarborLayout.BAIT_STATION_COST)
	col.add_child(HarborKit.make_label("Turns grade-D and small hand-caught fish into bait.", HarborKit.font_body(), 14, HarborKit.INK_DARK, true))
	var task := _first_task("building:bait_station")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(left)
	var build := _quiet_button("BuildBaitStation", Loc.f("Build for %s", Money.text(cost)))
	build.tooltip_text = "Turns grade-D and small hand-caught fish into bait."
	if not task.is_empty():
		left.add_child(_task_line(task, 14))
		left.add_child(HarborKit.make_label(Loc.f("%d of %d", [int(task["current"]), int(task["target"])]), HarborKit.font_heading(), 14, HarborKit.INK_DARK))
		build.disabled = true
		build.tooltip_text = Loc.f("%s to unlock.", sim.unlocks.reason("building:bait_station"))
	elif sim.money < float(cost):
		build.disabled = true
		build.tooltip_text = Loc.f("Need $%d.", cost)
	build.pressed.connect(_on_build_station)
	row.add_child(build)


func _bait_row(crate: Dictionary, live: bool) -> HBoxContainer:
	var cid := int(crate["id"])
	var qty := maxi(1, int(crate.get("qty", 1)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(HarborKit.make_picture(load("res://assets/fish/%s.png" % str(crate.get("species_id", ""))) as Texture2D, Vector2(48, 36)))
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", -2)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(names)
	names.add_child(HarborKit.make_label(Loc.f("%d %s", [qty, str(crate.get("species_name", "Fish"))]), HarborKit.font_heading(), 14, HarborKit.INK_DARK))
	var each := float(crate.get("weight_kg", 0.0)) / float(qty)
	var detail := "Bycatch"
	if live:
		detail = Loc.f("Hand-caught, %.1f kg each" if qty > 1 else "Hand-caught, %.1f kg", each)
	elif str(crate.get("grade", "")) == "D":
		detail = "Grade D"
	names.add_child(HarborKit.make_label(detail, HarborKit.font_body(), 12, HarborKit.INK_MUTED_DARK))
	row.add_child(make_icon_rect("arrow_right", HarborKit.INK_DARK, 15.0))
	row.add_child(HarborKit.make_label(Loc.f("%d live bait" if live else "%d cut bait", qty), HarborKit.font_heading(), 14, HarborKit.INK_DARK))
	var make := _quiet_button("%s_%d" % ["CraftLive" if live else "CraftCut", cid], "Keep alive" if live else "Cut")
	make.custom_minimum_size.x = 92.0
	make.pressed.connect(func() -> void:
		var res := sim.tackle.craft_live_bait(cid) if live else sim.tackle.craft_cut_bait(cid)
		var done := Loc.f("Live bait: +%d." if live else "Cut %d bait.", int(res.get("count", 0)))
		hud.show_toast(done if bool(res.get("ok", false)) else str(res.get("reason", "Cannot craft bait")))
		hud.refresh())
	row.add_child(make)
	return row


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


# --- Small helpers ---

func _task_line(task: Dictionary, px: int = 12) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "TaskRow"
	row.add_theme_constant_override("separation", 4)
	var lock := make_icon_rect("lock", HarborKit.INK_MUTED_DARK, 12.0)
	lock.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	lock.custom_minimum_size.y = 17.0
	row.add_child(lock)
	var text := HarborKit.make_label(str(task["label"]), HarborKit.font_body(), px, HarborKit.INK_DARK, true)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("line_spacing", -3)
	row.add_child(text)
	return row


func _quiet_button(node_name: String, text: String) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.text = text
	btn.theme_type_variation = &"HarborButton"
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	HarborKit.compact_button(btn, 12.0, 4.0, 6.0)
	btn.add_theme_font_size_override("font_size", 14)
	return btn


func _paper(pad_x: float, pad_y: float) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", get_cached_style("paper|%.0f|%.0f" % [pad_x, pad_y], func() -> StyleBox:
		return _shadowed(_flat(TAG_BG, 2, pad_x, pad_y))))
	return card


func _tag_style(bg: Color) -> StyleBox:
	return get_cached_style("tag|" + bg.to_html(), func() -> StyleBox: return _shadowed(_flat(bg, 2, 8.0, 4.0)))


func _flat(bg: Color, radius: int, pad_x: float, pad_y: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func _shadowed(sb: StyleBoxFlat) -> StyleBoxFlat:
	sb.shadow_color = Color(0.09, 0.16, 0.12, 0.30)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(1, 2)
	return sb


func _rule() -> ColorRect:
	var line := ColorRect.new()
	line.color = RULE
	line.custom_minimum_size.y = 1.0
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _add_spacer(box: VBoxContainer) -> void:
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(gap)


func _good() -> Color:
	return Color("#1B5A96") if panel_colorblind() else HarborKit.SAFE_GREEN


func _bad() -> Color:
	return Color("#8A4300") if panel_colorblind() else HarborKit.WARN_RED

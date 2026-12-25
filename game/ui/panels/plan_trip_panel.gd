class_name PlanTripPanel
extends HudPanel
## Plan a boat trip (redesigned: crisp compact hierarchy, real mini portraits,
## clean 3-column stat grids, zero text-separator clutter).

const PART_ICONS := {
	"engine": "engine",
	"hull": "hull",
	"sonar": "sonar",
	"icebox": "icebox",
	"winch": "winch",
	"lights": "lights",
}
const PART_NAMES := {
	"engine": "Engine",
	"hull": "Hull",
	"sonar": "Sonar",
	"icebox": "Ice box",
	"winch": "Winch",
	"lights": "Lights",
}

var _boat_id: String = SimFleet.DEFAULT_BOAT_ID
var _skipper_id: String = ""
var _deckhands: Dictionary = {} # deckhand id -> picked (default true)
var _so_ground: String = ""
var _so_sell_rule: String = "best_buyer"


func _init() -> void:
	panel_id = "trip"


func get_title() -> String:
	return "Plan Trip"


## Scrolls to one ground card and pulses it briefly (used by QuestJump).
func highlight_ground(ground_id: String) -> void:
	if ground_id != "" and visible:
		QuestJump.scroll_and_pulse.call_deferred(self, "GroundCard_%s" % ground_id)


func _build(_box: VBoxContainer) -> void:
	var crew := sim.crew
	if sim.fleet.get_boat(_boat_id).is_empty():
		_boat_id = SimFleet.DEFAULT_BOAT_ID
	var boat_id := _boat_id
	var boat_hull := str(sim.fleet.get_boat(boat_id).get("hull", "skiff"))

	var skippers: Array[Dictionary] = []
	var deckhands: Array[Dictionary] = []
	var free_skippers: int = 0
	for m in sim.hired_staff:
		var role := str(m.get("role", ""))
		if role == "skipper" or (role == "deckhand" and crew.can_skipper_hull(str(m["id"]), boat_hull)):
			skippers.append(m)
			if not crew.is_busy(str(m["id"])):
				free_skippers += 1
		if role == "deckhand":
			deckhands.append(m)

	if _skipper_id != SimFleet.OWNER and (_skipper_id == "" or not crew.is_hired(_skipper_id) or crew.is_busy(_skipper_id) or not crew.can_skipper_hull(_skipper_id, boat_hull)):
		var avail_sk := crew.get_available("skipper")
		_skipper_id = crew.best_skipper_id(avail_sk)

	# Step 1: Pick Boat
	content.add_child(_step_header(1, "Boat"))
	if sim.fleet.boats.size() > 1:
		_build_boat_selector()

	var min_dh := sim.fleet.get_min_deckhands(boat_id)
	content.add_child(_boat_card(boat_id, min_dh))

	# Step 2: Skipper & Crew
	content.add_child(_step_header(2, "Crew"))
	var picked := _pick_deckhands(deckhands)
	var check := sim.can_launch_trip(boat_id, _skipper_id, picked)
	var reasons: Array = check.get("reasons", [])
	content.add_child(_crew_card(crew, skippers, deckhands, free_skippers, reasons, picked))

	# Step 3: Ground & Set Sail
	content.add_child(_step_header(3, "Where to"))
	for g in sim.fleet.available_grounds():
		var gid := str(g["id"])
		var unlocked := sim.is_ground_unlocked(gid)
		var skipper_id := _skipper_id
		var ground_name := str(g["name"])
		var forecast: Dictionary = sim.fleet.trip_forecast(gid, skipper_id, picked, boat_id, {})
		var ground_reasons: Array = forecast.get("reasons", reasons)
		if not unlocked:
			ground_reasons = [sim.fleet.ground_lock_reason(gid)]
		var can_sail := unlocked and bool(forecast.get("ok", check["ok"]))
		content.add_child(_ground_card(g, gid, ground_name, skipper_id, picked, boat_id, forecast, can_sail, ground_reasons, reasons))

	_build_standing_orders_card(boat_id)


## The deckhands chosen by hand, then free ones until the boat is full.
func _pick_deckhands(deckhands: Array[Dictionary]) -> Array:
	var chosen: Array = []
	var spare: Array = []
	for m in deckhands:
		var mid := str(m["id"])
		if mid == _skipper_id or sim.crew.is_busy(mid):
			continue
		if not _deckhands.has(mid):
			spare.append(mid)
		elif bool(_deckhands[mid]):
			chosen.append(mid)
	return (chosen + spare).slice(0, sim.fleet.get_max_deckhands(_boat_id))


## Picks or drops one deckhand. On a full boat the last one picked makes room.
func _toggle_deckhand(staff_id: String, picked: Array) -> void:
	var next := picked.duplicate()
	if next.has(staff_id):
		next.erase(staff_id)
	else:
		if next.size() >= sim.fleet.get_max_deckhands(_boat_id):
			next.pop_back()
		next.append(staff_id)
	for m in sim.hired_staff:
		if str(m.get("role", "")) == "deckhand":
			_deckhands[str(m["id"])] = next.has(str(m["id"]))
	refresh()


## "Skipper and 1 to 2 deckhands": who the boat needs and how many it takes.
static func crew_need_text(min_dh: int, max_dh: int) -> String:
	if max_dh <= 0:
		return "Takes a skipper"
	if min_dh == 0:
		return Loc.f("Takes a skipper and up to %d deckhand%s", [max_dh, "" if max_dh == 1 else "s"])
	var count := str(min_dh) if min_dh == max_dh else Loc.f("%d to %d", [min_dh, max_dh])
	return Loc.f("Takes a skipper and %s deckhand%s", [count, "" if max_dh == 1 else "s"])


func _step_header(step_num: int, title_txt: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(22, 22)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = HarborHUD.ACCENT_ORANGE
	bsb.border_color = HarborHUD.ACCENT_ORANGE_HOVER
	bsb.set_border_width_all(1)
	bsb.border_width_bottom = 2
	bsb.set_corner_radius_all(11)
	badge.add_theme_stylebox_override("panel", bsb)
	var num := _label(badge, 13, true, Color.WHITE)
	num.text = str(step_num)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(badge)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	row.add_child(v)
	_label(v, 14, true, HarborHUD.ACCENT_ORANGE).text = title_txt
	return row


func _build_boat_selector() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	content.add_child(row)
	for b in sim.fleet.boats:
		var bid := str(b["id"])
		var at_sea := sim.fleet.is_boat_at_sea(bid)
		var cond := int(round(float(b.get("condition", 100.0))))
		var active := bid == _boat_id
		var btn := Button.new()
		btn.name = "SelectBoat_%s" % bid
		btn.toggle_mode = true
		btn.button_pressed = active
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_text = true
		btn.icon = HudIcons.get_icon("wave" if at_sea else "boat", Color.WHITE if active else (HudIcons.TEAL if at_sea else HudIcons.INK))
		btn.add_theme_constant_override("icon_max_width", 13)
		btn.add_theme_font_size_override("font_size", 13)
		btn.text = Loc.f("%s %d%%", [str(b.get("name", bid)), cond])
		btn.tooltip_text = "Currently at sea" if at_sea else "Ready at berth"
		btn.pressed.connect(func() -> void:
			if bid != _boat_id:
				_deckhands.clear() # another hull, another crew size
			_boat_id = bid
			refresh()
		)
		row.add_child(btn)


func _boat_card(boat_id: String, min_dh: int) -> PanelContainer:
	var boat := sim.fleet.get_boat(boat_id)
	var hull_info := sim.fleet.get_hull_info(str(boat.get("hull", "skiff")))
	var bname := str(boat.get("name", "Boat"))
	var hname := str(hull_info.get("name", "Skiff"))
	var cond := float(boat.get("condition", 100.0))
	var p := sim.fleet.part_stats()
	var lines: Array[String] = sim.fleet.part_lines()

	var card := _plate_card(Color(0.84, 0.77, 0.65))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 11)
	card.add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	col.add_child(head)
	var boat_icon := TextureRect.new()
	boat_icon.texture = HudIcons.get_icon("boat")
	boat_icon.custom_minimum_size = Vector2(26, 26)
	boat_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	boat_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	boat_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(boat_icon)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 1)
	head.add_child(title_col)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 6)
	title_col.add_child(name_row)
	var title := _label(name_row, 17, true, HarborHUD.ACCENT_ORANGE)
	title.text = bname
	if hname.to_lower() != bname.to_lower():
		name_row.add_child(_soft_tag(hname, HarborHUD.INK_MUTED))

	_label(title_col, 12, false, HarborHUD.INK_MUTED).text = crew_need_text(min_dh, sim.fleet.get_max_deckhands(boat_id))

	var chart_btn := _flat_link("Chart (M)", HudIcons.TEAL, func() -> void: hud.open_sea_chart())
	head.add_child(chart_btn)
	var shed := _flat_link("Open Boat Shed", HarborHUD.ACCENT_ORANGE, func() -> void: hud.open_panel("boatshed"))
	shed.name = "OpenBoatShed"
	shed.tooltip_text = "Fleet, hulls, repair and boat parts"
	head.add_child(shed)

	# Clean condition bar
	var cond_row := HBoxContainer.new()
	cond_row.add_theme_constant_override("separation", 8)
	col.add_child(cond_row)
	_label(cond_row, 12, false, HarborHUD.INK_MUTED).text = "Hull"
	var cbar := _thin_bar(cond, 100.0, HarborHUD.GOOD_GREEN if cond >= 60.0 else (HudIcons.GOLD if cond >= 35.0 else HudIcons.RED), 5.0)
	cbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cbar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cond_row.add_child(cbar)
	_label(cond_row, 12, true, Color(0.11, 0.17, 0.19)).text = "%d%%" % int(round(cond))

	# Tidy 3-column part readout grid (zero jargon cramming!)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 10)
	col.add_child(grid)
	var short_values := [
		"Same day" if int(p["engine_travel_days"]) <= 0 else Loc.f("%dd travel", int(p["engine_travel_days"])),
		Loc.f("-%d%% sway", int(round((1.0 - float(p["rocking"])) * 100.0))) if float(p["rocking"]) < 0.999 else "Standard",
		Loc.f("Tier %d", int(p["sonar_tier"])),
		Loc.f("+%d grade", int(p["ice_box_tier"])) if int(p["ice_box_tier"]) > 0 else "None",
		"Deep ready" if bool(p["winch"]) else "Shallow",
		"Night OK" if bool(p["lights"]) else "Day only",
	]
	for i in SimFleet.PART_SLOTS.size():
		var slot := str(SimFleet.PART_SLOTS[i])
		var tooltip := str(lines[i]) if i < lines.size() else str(PART_NAMES.get(slot, slot))
		var cell := _part_cell(str(PART_ICONS.get(slot, "engine")), str(PART_NAMES.get(slot, slot)), short_values[i], tooltip)
		cell.name = "PartChip_%s" % slot
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(cell)
	return card


func _part_cell(icon: String, part_name: String, value: String, tooltip: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.tooltip_text = tooltip
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon, HarborHUD.INK_MUTED)
	ic.custom_minimum_size = Vector2(14, 14)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	row.add_child(v)
	_label(v, 12, false, HarborHUD.INK_MUTED).text = part_name
	_label(v, 12, true, Color(0.11, 0.17, 0.19)).text = value
	return row


func _crew_card(crew: SimCrew, skippers: Array[Dictionary], deckhands: Array[Dictionary], free_skippers: int, reasons: Array, picked_dh: Array) -> PanelContainer:
	var card := _plate_card(Color(0.84, 0.77, 0.65))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 11)
	card.add_child(col)

	var avail_sk := crew.get_available("skipper")
	var skipper_selected := _skipper_id != SimFleet.OWNER and _skipper_id != ""

	# Real clickable mode choice cards (no dead explainer boxes, no redundant title).
	var compare := HBoxContainer.new()
	compare.add_theme_constant_override("separation", 6)
	col.add_child(compare)

	var owner_busy := sim.fleet.owner_busy_reason()
	var me_btn := _mode_choice_btn(
		"You (hand-fish)",
		"Fish each sea day yourself." if owner_busy == "" else owner_busy,
		_skipper_id == SimFleet.OWNER,
		owner_busy != "",
		"Skipper the trip yourself and fish each sea day by hand." if owner_busy == "" else owner_busy,
		func() -> void:
			_skipper_id = SimFleet.OWNER
			refresh()
	)
	me_btn.name = "CrewChip_owner"
	me_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	compare.add_child(me_btn)

	var sk_col := VBoxContainer.new()
	sk_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sk_col.add_theme_constant_override("separation", 3)
	compare.add_child(sk_col)

	var sk_disabled := free_skippers == 0
	var sk_sub := ("No skipper hired yet." if skippers.is_empty() else "All skippers are busy.") if sk_disabled else "The crew fishes for you."
	var sk_btn := _mode_choice_btn(
		"Hired Skipper",
		sk_sub,
		skipper_selected,
		sk_disabled,
		sk_sub if sk_disabled else "Assign a hired skipper to fish automatically.",
		func() -> void:
			var best := crew.best_skipper_id(avail_sk)
			if best == "":
				for m in skippers:
					if not crew.is_busy(str(m["id"])):
						best = str(m["id"])
						break
			if best != "":
				_skipper_id = best
				refresh()
	)
	sk_btn.name = "SkipperModeCard"
	sk_col.add_child(sk_btn)

	if sk_disabled:
		var crew_link := _flat_link("Hire crew" if skippers.is_empty() else "Open Crew", HarborHUD.ACCENT_ORANGE_HOVER, func() -> void:
			hud.open_panel("staff")
			var cp := hud.get_panel("staff")
			if cp != null and cp.has_method("set_tab"):
				cp.call("set_tab", "hire" if skippers.is_empty() else "roster")
		)
		crew_link.name = "HireCrewWarning" if skippers.is_empty() else "OpenCrewFromTrip"
		crew_link.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		crew_link.tooltip_text = "Hire a skipper in Crew -> Hiring." if skippers.is_empty() else "Free or rest a skipper in Crew."
		sk_col.add_child(crew_link)

	# Specific crew chips when skippers or deckhands are on the roster.
	if not skippers.is_empty() or not deckhands.is_empty():
		var chips := HFlowContainer.new()
		chips.alignment = FlowContainer.ALIGNMENT_CENTER
		chips.add_theme_constant_override("h_separation", 5)
		chips.add_theme_constant_override("v_separation", 5)
		col.add_child(chips)

		for m in skippers:
			var mid := str(m["id"])
			var busy := crew.is_busy(mid)
			var b := Button.new()
			b.name = "CrewChip_%s" % mid
			b.toggle_mode = true
			var ptex := crew.portrait_texture(m)
			if ptex != null:
				b.icon = ptex
				b.add_theme_constant_override("icon_max_width", 20)
			b.text = Loc.f("%s Lv.%d", [m["name"], int(m.get("level", 1))])
			b.add_theme_font_size_override("font_size", 13)
			b.disabled = busy
			b.button_pressed = mid == _skipper_id
			b.tooltip_text = crew.assignment_label(crew.get_assignment(mid)) if busy else Loc.f("Skill %d%%", int(round(float(m.get("skill", 0.0)) * 100.0)))
			b.pressed.connect(func() -> void:
				_skipper_id = mid
				refresh()
			)
			chips.add_child(b)

		for m in deckhands:
			var mid := str(m["id"])
			var busy := crew.is_busy(mid)
			var picked := picked_dh.has(mid)
			var b := Button.new()
			b.name = "DeckChip_%s" % mid
			b.set_meta("crew_id", mid)
			b.toggle_mode = true
			var ptex := crew.portrait_texture(m)
			b.icon = ptex if ptex != null else HudIcons.get_icon("check" if picked else "ring")
			b.add_theme_constant_override("icon_max_width", 20)
			b.text = str(m["name"])
			b.add_theme_font_size_override("font_size", 13)
			b.button_pressed = picked
			b.disabled = busy or mid == _skipper_id
			b.tooltip_text = crew.assignment_label(crew.get_assignment(mid)) if busy else Loc.f("Deckhand Lv.%d", int(m.get("level", 1)))
			b.pressed.connect(_toggle_deckhand.bind(mid, picked_dh))
			chips.add_child(b)

	# Pair chemistry banner (#56)
	var sailing: Array = picked_dh.duplicate()
	if _skipper_id != "" and _skipper_id != SimFleet.OWNER:
		sailing.append(_skipper_id)
	var pair := crew.evaluate_pair_effects(sailing)
	for eff: Dictionary in pair.get("effects", []):
		var is_conflict := str(eff.get("kind", "")) == "conflict"
		var c := HarborHUD.ACCENT_ORANGE_HOVER if is_conflict else HarborHUD.GOOD_GREEN
		var banner := _banner(Color(0.99, 0.90, 0.82) if is_conflict else Color(0.86, 0.95, 0.88), c, "alert" if is_conflict else "heart", str(eff.get("message", "")))
		col.add_child(banner)

	# Non-skipper blockers only (skipper absence is already shown right in the Hired Skipper box).
	var other_reasons: Array[String] = []
	for r_var: Variant in reasons:
		var r_txt := str(r_var)
		if sk_disabled and r_txt.to_lower().contains("needs a skipper"):
			continue
		other_reasons.append(r_txt)
	if not other_reasons.is_empty():
		var warn := PanelContainer.new()
		warn.add_theme_stylebox_override("panel", _pill_style(Color(0.99, 0.90, 0.84)))
		var reason := _label(warn, 13, true, HarborHUD.ACCENT_ORANGE_HOVER, true)
		reason.text = other_reasons[0]
		col.add_child(warn)
	return card


func _mode_choice_btn(heading: String, copy: String, active: bool, is_disabled: bool, tip: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = active
	b.disabled = is_disabled
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 64)
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_ALL
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.955, 0.925, 0.865)
	normal.border_color = Color(0.82, 0.75, 0.63)
	normal.set_border_width_all(1)
	normal.border_width_bottom = 2
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 8.0
	normal.content_margin_right = 8.0
	normal.content_margin_top = 6.0
	normal.content_margin_bottom = 6.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(1.0, 0.975, 0.92)
	hover.border_color = HarborHUD.ACCENT_ORANGE
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(1.0, 0.945, 0.875)
	pressed.border_color = HarborHUD.ACCENT_ORANGE
	pressed.set_border_width_all(2)
	pressed.border_width_bottom = 3
	var disabled_sb := normal.duplicate() as StyleBoxFlat
	disabled_sb.bg_color = Color(0.93, 0.90, 0.85, 0.72)
	disabled_sb.border_color = Color(0.82, 0.77, 0.68, 0.65)
	disabled_sb.border_width_bottom = 1
	var focus_sb := StyleBoxFlat.new()
	focus_sb.bg_color = Color(0, 0, 0, 0)
	focus_sb.border_color = Color(0.18, 0.5, 0.54, 0.75)
	focus_sb.set_border_width_all(2)
	focus_sb.set_corner_radius_all(8)
	b.add_theme_stylebox_override("normal", pressed if active else normal)
	b.add_theme_stylebox_override("hover", pressed if active else hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled_sb)
	b.add_theme_stylebox_override("focus", focus_sb)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 9)
	margin.add_theme_constant_override("margin_right", 9)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	b.add_child(margin)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 1)
	margin.add_child(vb)
	var h_col := HarborHUD.INK_MUTED if is_disabled else (HarborHUD.ACCENT_ORANGE if active else HudIcons.INK)
	var hl := _label(vb, 13, true, h_col)
	hl.text = heading
	var cl := _label(vb, 12, false, HarborHUD.INK_MUTED, true)
	cl.text = copy
	if is_disabled:
		hl.modulate.a = 0.75
		cl.modulate.a = 0.85
	b.pressed.connect(on_press)
	return b


func _ground_card(g: Dictionary, gid: String, ground_name: String, skipper_id: String, picked: Array, boat_id: String, forecast: Dictionary, can_sail: bool, reasons: Array, shared: Array) -> PanelContainer:
	var card := _plate_card(Color(0.84, 0.77, 0.65))
	card.name = "GroundCard_%s" % gid
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	card.add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	col.add_child(head)
	var title_box := HBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 6)
	head.add_child(title_box)
	_label(title_box, 16, true, Color(0.11, 0.17, 0.19)).text = ground_name
	title_box.add_child(_soft_tag(Loc.f("Grade %s", str(forecast.get("expected_grade", "C"))), HarborHUD.ACCENT_ORANGE))
	if bool(forecast.get("deep_band", false)):
		title_box.add_child(_soft_tag("Deep", HudIcons.TEAL))
	if bool(forecast.get("night_trips", false)):
		title_box.add_child(_soft_tag("Night", Color(0.36, 0.44, 0.72)))
	if not sim.is_ground_unlocked(gid):
		title_box.add_child(_soft_tag("Locked", HarborHUD.INK_MUTED))

	var sail := Button.new()
	sail.name = "SetSail_%s" % gid
	sail.text = "Set Sail"
	sail.disabled = not can_sail
	sail.add_theme_font_size_override("font_size", 13)
	sail.custom_minimum_size = Vector2(88, 34)
	sail.tooltip_text = Loc.join("\n", reasons) if not reasons.is_empty() else Loc.f("Sail for %s", ground_name)
	sail.pressed.connect(func() -> void:
		var res := sim.plan_trip(gid, "", skipper_id, {}, picked, boat_id)
		if bool(res.get("ok", false)):
			hud.show_toast(Loc.f("Sailing for %s", ground_name) if skipper_id == SimFleet.OWNER else Loc.f("Crew departed for %s", ground_name))
			hud.close_panel()
		else:
			hud.show_toast(str(res.get("reason", "Cannot launch")))
	)
	head.add_child(sail)

	# Clean aligned 4-column metric bar (no pipe or dot separators!)
	var expected := int(forecast.get("expected_yield", 0))
	var ymin := int(forecast.get("expected_yield_min", expected))
	var ymax := int(forecast.get("expected_yield_max", expected))
	var days := int(forecast.get("days", int(g.get("sea_days", 0))))
	var cost := float(forecast.get("total_cost", 0.0))
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 10)
	col.add_child(stats)
	_metric(stats, "Time", Loc.f("%d days", days))
	stats.add_child(VSeparator.new())
	_metric(stats, "Cost", Money.text(cost))
	stats.add_child(VSeparator.new())
	_metric(stats, "Catch", "%d-%d" % [ymin, ymax])
	stats.add_child(VSeparator.new())
	_metric(stats, "Risk", Loc.f("%d%% storm", int(round(float(forecast.get("storm_odds", 0.0)) * 100.0))))

	# What holds every trip back (no skipper, a worn hull) is said once, in step 2.
	var own := reasons.filter(func(r: Variant) -> bool: return not shared.has(r))
	if not can_sail and not own.is_empty():
		var reason_row := _banner(Color(0.99, 0.92, 0.86), HarborHUD.ACCENT_ORANGE_HOVER, "lock" if not sim.is_ground_unlocked(gid) else "alert", str(own[0]))
		reason_row.name = "SailReason_%s" % gid
		col.add_child(reason_row)
	return card


# --- Standing Orders ---

func _build_standing_orders_card(boat_id: String) -> void:
	add_section("Repeat trips")
	var cap := _label(content, 12, false, HarborHUD.INK_MUTED, true)
	cap.text = "Sails again by itself while the crew is rested and the hull is above 30%."
	var card := _plate_card(HudIcons.TEAL)
	card.name = "StandingOrderCard"
	content.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	card.add_child(col)

	var order := sim.fleet.get_standing_order(boat_id)
	var active := not order.is_empty() and bool(order.get("enabled", false))
	if active:
		var gname := str(sim.fleet.grounds_by_id.get(str(order.get("ground_id", "")), {}).get("name", ""))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		col.add_child(row)
		_metric(row, "Ground", gname)
		row.add_child(VSeparator.new())
		_metric(row, "Sell", str(order.get("sell_rule", "keep")).replace("_", " ").capitalize())
		row.add_child(VSeparator.new())
		_metric(row, "Runs", str(int(order.get("trips_completed", 0))))
		var paused := str(order.get("paused_reason", ""))
		if paused != "":
			_label(col, 13, false, HarborHUD.ACCENT_ORANGE_HOVER, true).text = paused
		var stop := Button.new()
		stop.name = "CancelStandingOrder"
		stop.text = "Stop repeating"
		stop.custom_minimum_size = Vector2(0, 28)
		stop.pressed.connect(func() -> void:
			sim.fleet.clear_standing_order(boat_id)
			hud.show_toast("Auto-repeat stopped.")
			refresh()
		)
		col.add_child(stop)
		return

	var avail := sim.fleet.available_grounds()
	if avail.is_empty():
		return
	if _so_ground == "":
		_so_ground = str(avail[0]["id"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	col.add_child(row)
	var g_opt := OptionButton.new()
	g_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var g_sel := 0
	for i in range(avail.size()):
		g_opt.add_item(str(avail[i]["name"]), i)
		if str(avail[i]["id"]) == _so_ground:
			g_sel = i
	g_opt.select(g_sel)
	g_opt.item_selected.connect(func(idx: int) -> void: _so_ground = str(avail[idx]["id"]))
	row.add_child(g_opt)

	var sell_rules := [["best_buyer", "Best buyer"], ["keep", "Keep stock"], ["smoke", "Smoke"], ["auction", "Auction"]]
	var s_opt := OptionButton.new()
	var s_sel := 0
	for i in range(sell_rules.size()):
		s_opt.add_item(str(sell_rules[i][1]), i)
		if str(sell_rules[i][0]) == _so_sell_rule:
			s_sel = i
	s_opt.select(s_sel)
	s_opt.item_selected.connect(func(idx: int) -> void: _so_sell_rule = str(sell_rules[idx][0]))
	row.add_child(s_opt)

	var start := Button.new()
	start.name = "EnableStandingOrder"
	start.text = "Start repeating"
	start.icon = HudIcons.get_icon("repeat")
	start.add_theme_constant_override("icon_max_width", 13)
	start.custom_minimum_size = Vector2(0, 30)
	start.pressed.connect(func() -> void:
		var r := sim.fleet.set_standing_order(boat_id, {
			"enabled": true,
			"ground_id": _so_ground,
			"skipper_id": "crew",
			"sell_rule": _so_sell_rule,
			"fatigue_limit": 75.0,
			"condition_limit": 30.0,
		})
		hud.show_toast("Auto-repeat enabled" if bool(r.get("ok", false)) else str(r.get("reason", "")))
		refresh()
	)
	col.add_child(start)


# --- Helpers ---

func _metric(parent: Node, label_txt: String, val_txt: String) -> void:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	parent.add_child(v)
	var kl := _label(v, 12, false, HarborHUD.INK_MUTED)
	kl.text = label_txt
	kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var vl := _label(v, 13, true, Color(0.11, 0.17, 0.19))
	vl.text = val_txt
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _soft_tag(text: String, color: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color.r, color.g, color.b, 0.12)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 5.0
	sb.content_margin_right = 5.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 1.0
	pc.add_theme_stylebox_override("panel", sb)
	_label(pc, 12, true, color).text = text
	return pc


func _banner(bg: Color, fg: Color, icon_name: String, text: String) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _pill_style(bg))
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 5)
	pc.add_child(bh)
	var bic := TextureRect.new()
	bic.texture = HudIcons.get_icon(icon_name, fg)
	bic.custom_minimum_size = Vector2(13, 13)
	bic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bh.add_child(bic)
	var bl := _label(bh, 12, true, fg, true)
	bl.text = text
	bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return pc


func _flat_link(text: String, color: Color, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.add_theme_font_override("font", HEADING_FONT)
	b.add_theme_font_size_override("font_size", 13)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(st, color)
	b.pressed.connect(on_press)
	return b


func _thin_bar(val: float, max_val: float, fill_col: Color, height: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = max_val
	bar.value = clampf(val, 0.0, max_val)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, height)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.88, 0.84, 0.76)
	bg.set_corner_radius_all(3)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar


func _label(parent: Node, size: int, heading: bool, color: Color = Color(0.11, 0.17, 0.19), wrap: bool = false) -> Label:
	var lbl := Label.new()
	if heading:
		lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl


func _plate_card(border: Color) -> PanelContainer:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.992, 0.978, 0.945, 1.0)
	sb.border_color = Color(border.r, border.g, border.b, 0.65)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 13.0
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", sb)
	return pc


func _pill_style(bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	return sb

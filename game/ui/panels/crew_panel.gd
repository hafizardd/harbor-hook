class_name CrewPanel
extends HudPanel
## Crew 2.0 Roster & Hiring Folio (redesigned: compact, balanced, real 3D portraits,
## clean visual hierarchy, zero text-separator clutter).

const ROLE_COLORS := {
	"skipper": Color(0.16, 0.44, 0.54),
	"deckhand": Color(0.22, 0.52, 0.42),
	"processor": Color(0.62, 0.35, 0.22),
	"clerk": Color(0.28, 0.46, 0.36),
	"mechanic": Color(0.32, 0.39, 0.48),
	"cook": Color(0.68, 0.34, 0.26),
}
const PORTRAIT_BG := {
	"skipper": Color(0.82, 0.90, 0.92),
	"deckhand": Color(0.83, 0.91, 0.87),
	"processor": Color(0.94, 0.87, 0.81),
	"clerk": Color(0.85, 0.90, 0.85),
	"mechanic": Color(0.85, 0.88, 0.91),
	"cook": Color(0.95, 0.86, 0.82),
}

var _tab: String = "roster" # "roster" | "hire" | "train"


func _init() -> void:
	panel_id = "staff"
	custom_minimum_size = Vector2(452, 0)


func get_title() -> String:
	return "Crew"


func set_tab(tab_id: String) -> void:
	_tab = tab_id
	if visible:
		refresh()


## Switches to Hiring and briefly pulses the first candidate matching `role`.
func highlight_role(role: String) -> void:
	_tab = "hire"
	if not visible:
		return
	refresh()
	if role != "":
		_pulse_role.call_deferred(role)


func _pulse_role(role: String) -> void:
	if content == null or not is_inside_tree():
		return
	for ch in content.get_children():
		if ch is Control and str(ch.get_meta("candidate_role", "")) == role:
			if scroll_box != null:
				scroll_box.ensure_control_visible(ch as Control)
			QuestJump.pulse_node(ch as Control)
			return


func _build(_box: VBoxContainer) -> void:
	_build_tab_bar()
	_build_meta_bar()
	match _tab:
		"hire":
			_build_hiring_tab()
		"train":
			_build_training_tab()
		_:
			_build_roster_tab()


func _build_tab_bar() -> void:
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
		["roster", "Roster (%d)" % sim.hired_staff.size()],
		["hire", "Hiring"],
		["train", "Training"],
	]:
		var tid := str(spec[0])
		var active := _tab == tid
		var b := Button.new()
		b.name = "CrewTab_%s" % tid
		b.text = str(spec[1])
		b.toggle_mode = true
		b.button_pressed = active
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 30)
		b.add_theme_font_override("font", HEADING_FONT)
		b.add_theme_font_size_override("font_size", 12)
		if active:
			_style_active_seg(b)
		else:
			_style_idle_seg(b)
		b.pressed.connect(func() -> void:
			_tab = tid
			refresh()
		)
		tabs.add_child(b)


func _build_meta_bar() -> void:
	var free_count := 0
	for m in sim.hired_staff:
		if not sim.crew.is_busy(str(m["id"])):
			free_count += 1
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(row)
	var s1 := _mini_stat_wrap("staff", "%d free" % free_count, HarborHUD.INK_MUTED)
	s1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(s1)
	row.add_child(VSeparator.new())
	var s2 := _mini_stat_wrap("coin", "$%.0f/day" % sim.get_daily_wages(), HarborHUD.INK_MUTED)
	s2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(s2)
	var pending_count := sim.crew.pending_perks.size()
	if pending_count > 0:
		row.add_child(VSeparator.new())
		var s3 := _mini_stat_wrap("perk", "%d perk ready" % pending_count, HarborHUD.ACCENT_ORANGE)
		s3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(s3)


# --- Tab 1: Roster ---

func _build_roster_tab() -> void:
	if sim.hired_staff.is_empty():
		var empty := _card(Color(0.84, 0.77, 0.65))
		content.add_child(empty)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		empty.add_child(col)
		_label(col, "No crew aboard yet", 14, true, Color(0.11, 0.17, 0.19))
		_label(col, "Hire a skipper, deckhands, a mechanic, or a cook from the Hiring tab.", 12, false, HarborHUD.INK_MUTED, true)
		var go := Button.new()
		go.text = "Browse Hiring Board"
		go.custom_minimum_size = Vector2(0, 32)
		go.pressed.connect(func() -> void:
			_tab = "hire"
			refresh()
		)
		col.add_child(go)
		return

	# Subtle role-synergy callout line only when Mechanic or Cook are active.
	var mech := sim.crew.mechanic_effects()
	var cook := sim.crew.cook_effects()
	if bool(mech["has_mechanic"]) or bool(cook["has_cook"]):
		var buff_row := HBoxContainer.new()
		buff_row.alignment = BoxContainer.ALIGNMENT_CENTER
		buff_row.add_theme_constant_override("separation", 8)
		content.add_child(buff_row)
		if bool(mech["has_mechanic"]):
			var mb := _mini_stat_wrap("wrench", "Repairs %d%%" % int(round(float(mech["repair_cost_mult"]) * 100.0)), HudIcons.TEAL)
			mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			buff_row.add_child(mb)
		if bool(cook["has_cook"]):
			var cb := _mini_stat_wrap("galley", "Recovery +%d%%" % int(round(float(cook["fatigue_recovery_mult"]) * 100.0)), HarborHUD.GOOD_GREEN)
			cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			buff_row.add_child(cb)

	for m in sim.hired_staff:
		content.add_child(_member_card(m))


func _member_card(m: Dictionary) -> PanelContainer:
	var sid := str(m["id"])
	var role := str(m.get("role", "deckhand"))
	var rcol: Color = ROLE_COLORS.get(role, HudIcons.TEAL)
	var lv := int(m.get("level", 1))
	var xp_now := sim.crew.xp_in_level(sid)
	var xp_span := sim.crew.xp_span_for_level(lv)
	var morale := float(m.get("morale", 0.85))
	var fatigue := float(m.get("fatigue", 0.0))
	var assignment := sim.crew.get_assignment(sid)
	var pending := sim.crew.get_pending_perks_for(sid)

	var card := _card(HarborHUD.ACCENT_ORANGE if not pending.is_empty() else Color(0.84, 0.77, 0.65))
	card.name = "CrewCard_%s" % sid
	var main_col := VBoxContainer.new()
	main_col.add_theme_constant_override("separation", 6)
	card.add_child(main_col)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	main_col.add_child(top)

	# Real 3D clay-toy portrait with tucked Level badge.
	var portrait := _portrait_frame(m, 56, lv, role)
	portrait.name = "Portrait_" + sid
	top.add_child(portrait)
	var burst_lv := hud.consume_recent_crew_level_up(sid) if hud != null else 0
	if burst_lv > 0 and hud != null and hud.get_motion() != null:
		hud.get_motion().play_level_up_burst.call_deferred(portrait, "Lv.%d!" % burst_lv)

	# Center identity + XP + Skill/Wage columns.
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 4)
	top.add_child(body)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	body.add_child(head)
	_label(head, str(m.get("name", sid)), 14, true, Color(0.11, 0.17, 0.19))
	head.add_child(_role_tag(role.capitalize(), rcol))
	if bool(m.get("is_trainee", false)):
		head.add_child(_role_tag("Trainee", Color(0.68, 0.50, 0.14)))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)

	if not pending.is_empty():
		var p_lv: int = pending[0]
		var pbtn := Button.new()
		pbtn.name = "PickPerk_%s_%d" % [sid, p_lv]
		pbtn.text = "Lv.%d Perk" % p_lv
		pbtn.icon = HudIcons.get_icon("perk", Color.WHITE)
		pbtn.add_theme_constant_override("icon_max_width", 13)
		pbtn.add_theme_font_size_override("font_size", 11)
		_style_orange_pill_btn(pbtn)
		pbtn.pressed.connect(func() -> void: hud.show_crew_perk_choice(sid, p_lv))
		head.add_child(pbtn)
	else:
		var wage_lbl := _label(head, "$%.0f/d" % float(m.get("daily_wage", 4.0)), 11, true, HarborHUD.INK_MUTED)
		wage_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# Clean XP progress row with skill readout aligned right (no pipe separators!).
	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 8)
	body.add_child(xp_row)
	var xp_bar := _thin_bar(float(xp_span if lv >= SimCrew.MAX_LEVEL else xp_now), float(maxi(1, xp_span)), HarborHUD.ACCENT_ORANGE, 5.0)
	xp_bar.name = "XpBar_%s" % sid
	xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xp_row.add_child(xp_bar)
	_label(xp_row, "MAX" if lv >= SimCrew.MAX_LEVEL else "%d/%d XP" % [xp_now, xp_span], 10, false, HarborHUD.INK_MUTED)
	_label(xp_row, "Skill %d%%" % int(round(float(m.get("skill", 0.72)) * 100.0)), 10, true, rcol)

	# Morale & Fatigue clean side-by-side compact meters.
	var meters := HBoxContainer.new()
	meters.add_theme_constant_override("separation", 12)
	body.add_child(meters)
	meters.add_child(_meter_pair("Morale", morale * 100.0, HarborHUD.GOOD_GREEN if morale >= 0.65 else (HudIcons.GOLD if morale >= 0.4 else HudIcons.RED)))
	meters.add_child(_meter_pair("Fatigue", fatigue, Color(0.28, 0.56, 0.58) if fatigue < 40.0 else (HudIcons.GOLD if fatigue < 70.0 else HudIcons.RED)))

	# Footer: traits + active perks on left, station chip/dropdown on right.
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	main_col.add_child(foot)

	var tags := HFlowContainer.new()
	tags.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tags.add_theme_constant_override("h_separation", 4)
	tags.add_theme_constant_override("v_separation", 3)
	foot.add_child(tags)

	var all_traits := sim.crew.get_member_traits(m)
	var vis_traits := sim.crew.get_visible_traits(m)
	for tid in vis_traits:
		var tinfo := sim.crew.get_trait_info(tid)
		var kind := str(tinfo.get("kind", "neutral"))
		var tc := HarborHUD.GOOD_GREEN if kind == "positive" else (HudIcons.RED if kind == "negative" else HarborHUD.INK_MUTED)
		var chip := _soft_pill(str(tinfo.get("name", tid)), tc)
		chip.tooltip_text = str(tinfo.get("description", ""))
		tags.add_child(chip)
	if all_traits.size() > vis_traits.size():
		var hchip := _icon_pill("lock", "Hidden", HarborHUD.INK_MUTED)
		hchip.tooltip_text = "Complete a voyage to reveal this trait."
		tags.add_child(hchip)
	for pid in sim.crew.member_perk_ids(m):
		var pinfo := sim.crew.get_perk_info(role, pid)
		var pchip := _icon_pill("perk", str(pinfo.get("name", pid)), HarborHUD.ACCENT_ORANGE)
		pchip.tooltip_text = str(pinfo.get("description", ""))
		tags.add_child(pchip)

	if sim.crew.is_at_sea(sid) or sim.crew.is_training(sid):
		var st_col := HudIcons.TEAL if sim.crew.is_at_sea(sid) else HarborHUD.ACCENT_ORANGE
		foot.add_child(_icon_pill("boat" if sim.crew.is_at_sea(sid) else "train", sim.crew.assignment_label(assignment), st_col))
	else:
		var opt := OptionButton.new()
		opt.name = "AssignSelect_%s" % sid
		opt.custom_minimum_size = Vector2(118, 24)
		opt.add_theme_font_size_override("font_size", 11)
		var choices: Array[Array] = [
			["", "Free"],
			["rest", "Resting"],
			["room:office", "Office"],
			["room:cold_store", "Cold Store"],
		]
		# Skarra always lists its smoker and net loft; a branch only what it built.
		if sim.is_home_view() or sim.layout.has_building("smoker"):
			choices.append(["room:smoker", "Smoker"])
		if sim.is_home_view():
			choices.append(["room:net_loft", "Net Loft"])
		for bid in ["boat_shed", "crew_mess", "sales_counter", "bait_station", "aquarium", "cannery"]:
			if sim.layout.has_building(bid):
				choices.append(["room:" + bid, bid.replace("_", " ").capitalize()])
		var sel_idx := 0
		for i in range(choices.size()):
			opt.add_item(str(choices[i][1]), i)
			if str(choices[i][0]) == assignment:
				sel_idx = i
		opt.select(sel_idx)
		opt.item_selected.connect(func(idx: int) -> void:
			var target := str(choices[idx][0])
			var r: Dictionary
			if target == "":
				r = sim.crew.clear_assignment(sid)
			elif target == "rest":
				r = sim.crew.assign_to_rest(sid)
			else:
				r = sim.crew.assign_to_room(sid, target.trim_prefix("room:"))
			if not bool(r.get("ok", false)):
				hud.show_toast(str(r.get("reason", "Cannot reassign")))
			refresh()
		)
		foot.add_child(opt)
	return card


# --- Tab 2: Hiring Board ---

func _build_hiring_tab() -> void:
	var hdr := HBoxContainer.new()
	content.add_child(hdr)
	var title := _label(hdr, "This Week", 12, true, HarborHUD.ACCENT_ORANGE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(hdr, "Refreshes in %dd" % maxi(1, sim.crew.days_until_refresh), 11, false, HarborHUD.INK_MUTED)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(8, 0)
	hdr.add_child(pad)

	if sim.town != null and sim.town.is_open("boat_club"):
		_label(content, "Boat Club discount active for trainee deckhands.", 11, false, HarborHUD.GOOD_GREEN)

	var board := sim.crew.get_hiring_board()
	if board.is_empty():
		_label(content, "All candidates recruited for this week.", 12, false, HarborHUD.INK_MUTED)
	else:
		for cand in board:
			content.add_child(_candidate_card(cand))

	add_section("Specialists")
	var specialists := sim.get_available_staff()
	if specialists.is_empty():
		_label(content, "Every harbor specialist is already hired.", 12, false, HarborHUD.INK_MUTED)
	else:
		for cand in specialists:
			content.add_child(_candidate_card(cand))


func _candidate_card(cand: Dictionary) -> PanelContainer:
	var cid := str(cand["id"])
	var role := str(cand.get("role", "deckhand"))
	var rcol: Color = ROLE_COLORS.get(role, HudIcons.TEAL)
	var cost := float(cand.get("hire_cost", 50.0))
	var is_trainee := bool(cand.get("is_trainee", false))
	var card := _card(Color(0.84, 0.68, 0.28) if is_trainee else Color(0.84, 0.77, 0.65))
	card.name = "CandidateCard_%s" % cid
	card.set_meta("candidate_role", role)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	row.add_child(_portrait_frame(cand, 48, int(cand.get("level", 1)) if int(cand.get("level", 1)) > 1 else 0, role))

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 3)
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(info)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	info.add_child(top)
	_label(top, str(cand.get("name", cid)), 13, true, Color(0.11, 0.17, 0.19))
	top.add_child(_role_tag(role.capitalize(), rcol))
	if is_trainee:
		top.add_child(_role_tag("Trainee", Color(0.68, 0.50, 0.14)))

	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 8)
	info.add_child(stats)
	_label(stats, "%d%% skill" % int(round(float(cand.get("skill", 0.7)) * 100.0)), 11, true, rcol)
	_label(stats, "$%d/d" % int(cand.get("daily_wage", 4)), 11, false, HarborHUD.INK_MUTED)
	var t_list: Array = cand.get("traits", [])
	if not t_list.is_empty():
		var tinfo := sim.crew.get_trait_info(str(t_list[0]))
		stats.add_child(_soft_pill(str(tinfo.get("name", str(t_list[0]))), HudIcons.TEAL))
		if t_list.size() > 1:
			var lock_ic := TextureRect.new()
			lock_ic.texture = HudIcons.get_icon("lock", HarborHUD.INK_MUTED)
			lock_ic.custom_minimum_size = Vector2(12, 12)
			lock_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			lock_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			lock_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lock_ic.tooltip_text = "Second trait reveals after first voyage."
			stats.add_child(lock_ic)

	var hire := Button.new()
	hire.name = "Hire_%s" % cid
	hire.text = "Hire $%d" % int(cost)
	hire.disabled = sim.money < cost
	hire.tooltip_text = "Need $%d." % int(cost) if hire.disabled else "Hire %s" % str(cand["name"])
	hire.custom_minimum_size = Vector2(76, 30)
	hire.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hire.add_theme_font_size_override("font_size", 11)
	hire.pressed.connect(func() -> void: _on_hire(cid, str(cand["name"])))
	row.add_child(hire)
	return card


# --- Tab 3: Training Shed ---

func _build_training_tab() -> void:
	if not sim.layout.has_building("training_shed"):
		var box := _card(HarborHUD.ACCENT_ORANGE)
		content.add_child(box)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		box.add_child(col)
		_label(col, "Training Shed required", 14, true, HarborHUD.ACCENT_ORANGE)
		_label(col, "Build the Training Shed on a Dock plot to train free crew for XP ashore.", 12, false, HarborHUD.INK_MUTED, true)
		var open_b := Button.new()
		open_b.text = "Open Harbor Board (H)"
		open_b.custom_minimum_size = Vector2(0, 32)
		open_b.pressed.connect(func() -> void: hud.open_panel("build"))
		col.add_child(open_b)
		return

	if not sim.crew.training_sessions.is_empty():
		add_section("In Progress")
		for ts in sim.crew.training_sessions:
			var m := sim.crew.get_member(str(ts.get("staff_id", "")))
			var card := _card(HudIcons.TEAL)
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 8)
			card.add_child(h)
			h.add_child(_portrait_frame(m, 38, int(m.get("level", 1)), str(m.get("role", "deckhand"))))
			var info := VBoxContainer.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(info)
			_label(info, str(m.get("name", ts["staff_id"])), 13, true, Color(0.11, 0.17, 0.19))
			_label(info, str(ts.get("course_label", "")), 11, false, HarborHUD.INK_MUTED)
			_label(h, "%dd left" % int(ts.get("days_left", 1)), 12, true, HarborHUD.ACCENT_ORANGE)
			content.add_child(card)

	add_section("Enroll Free Crew")
	var any_free := false
	for m in sim.hired_staff:
		var sid := str(m["id"])
		if sim.crew.is_busy(sid):
			continue
		any_free = true
		var card := _card(Color(0.84, 0.77, 0.65))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		card.add_child(col)
		var hdr := HBoxContainer.new()
		hdr.add_theme_constant_override("separation", 8)
		col.add_child(hdr)
		hdr.add_child(_portrait_frame(m, 36, int(m.get("level", 1)), str(m.get("role", "deckhand"))))
		_label(hdr, str(m["name"]), 13, true, Color(0.11, 0.17, 0.19))
		hdr.add_child(_role_tag(str(m.get("role", "")).capitalize(), ROLE_COLORS.get(str(m.get("role", "")), HudIcons.TEAL)))

		var btns := HBoxContainer.new()
		btns.add_theme_constant_override("separation", 5)
		col.add_child(btns)
		for cid in ["drill", "course", "master"]:
			var course: Dictionary = SimCrew.TRAINING_COURSES[cid]
			var cost := float(course["cost"])
			var b := Button.new()
			b.name = "Train_%s_%s" % [sid, cid]
			b.text = "%s\n$%d  +%d XP" % [str(course["label"]).replace(" ", " "), int(cost), int(course["xp"])]
			b.tooltip_text = "%d days" % int(course["days"])
			b.add_theme_font_size_override("font_size", 10)
			b.disabled = sim.money < cost
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.pressed.connect(func() -> void:
				var r := sim.crew.start_training(sid, cid)
				hud.show_toast(("%s started %s" % [m["name"], course["label"]]) if bool(r.get("ok", false)) else str(r.get("reason", "")))
				refresh()
			)
			btns.add_child(b)
		content.add_child(card)
	if not any_free:
		_label(content, "All crew are currently busy.", 12, false, HarborHUD.INK_MUTED)


func _on_hire(staff_id: String, staff_name: String) -> void:
	var r := sim.hire_staff(staff_id)
	hud.show_toast(("Hired %s" % staff_name) if bool(r.get("ok", false)) else str(r.get("reason", "Cannot hire")))


# --- Tactile portrait & mini visual helpers ---

func _portrait_frame(m: Dictionary, px: int, level: int, role: String) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(px, px + (6 if level > 0 else 0))
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var frame := PanelContainer.new()
	frame.size = Vector2(px, px)
	var bg: Color = PORTRAIT_BG.get(role, Color(0.88, 0.86, 0.82))
	var rcol: Color = ROLE_COLORS.get(role, HudIcons.TEAL)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(rcol.r, rcol.g, rcol.b, 0.55)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 2.0
	sb.content_margin_right = 2.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 0.0
	frame.add_theme_stylebox_override("panel", sb)
	frame.clip_contents = true
	holder.add_child(frame)

	var tex := sim.crew.portrait_texture(m)
	var tr := TextureRect.new()
	tr.texture = tex if tex != null else HudIcons.get_icon("staff", rcol)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.add_child(tr)

	if level > 0:
		var lv_pill := PanelContainer.new()
		var lsb := StyleBoxFlat.new()
		lsb.bg_color = rcol
		lsb.border_color = Color(0.99, 0.97, 0.92)
		lsb.set_border_width_all(1)
		lsb.set_corner_radius_all(6)
		lsb.content_margin_left = 5.0
		lsb.content_margin_right = 5.0
		lsb.content_margin_top = 0.0
		lsb.content_margin_bottom = 1.0
		lv_pill.add_theme_stylebox_override("panel", lsb)
		lv_pill.position = Vector2(px * 0.5 - 16, px - 9)
		_label(lv_pill, "Lv.%d" % level, 9, true, Color.WHITE)
		holder.add_child(lv_pill)
	return holder


func _meter_pair(title: String, val: float, color: Color) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	var top := HBoxContainer.new()
	v.add_child(top)
	var t := _label(top, title, 10, false, HarborHUD.INK_MUTED)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(top, "%d%%" % int(round(val)), 10, true, color)
	v.add_child(_thin_bar(val, 100.0, color, 5.0))
	return v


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


func _mini_stat(parent: Node, icon_name: String, text: String, color: Color) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	parent.add_child(h)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon_name, color)
	ic.custom_minimum_size = Vector2(13, 13)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(ic)
	_label(h, text, 11, true, color)


func _role_tag(text: String, color: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color.r, color.g, color.b, 0.12)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 5.0
	sb.content_margin_right = 5.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	pc.add_theme_stylebox_override("panel", sb)
	_label(pc, text, 10, true, color)
	return pc


func _mini_stat_wrap(icon_name: String, text: String, color: Color) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 4)
	_mini_stat(h, icon_name, text, color)
	return h


func _soft_pill(text: String, color: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color.r, color.g, color.b, 0.10)
	sb.border_color = Color(color.r, color.g, color.b, 0.28)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 5.0
	sb.content_margin_right = 5.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	pc.add_theme_stylebox_override("panel", sb)
	_label(pc, text, 10, true, color)
	return pc


func _icon_pill(icon_name: String, text: String, color: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color.r, color.g, color.b, 0.10)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 5.0
	sb.content_margin_right = 5.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	pc.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	pc.add_child(h)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon_name, color)
	ic.custom_minimum_size = Vector2(11, 11)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(ic)
	_label(h, text, 10, true, color)
	return pc


func _card(border: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.992, 0.978, 0.945, 1.0)
	sb.border_color = Color(border.r, border.g, border.b, 0.65)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	pc.add_theme_stylebox_override("panel", sb)
	return pc


func _style_active_seg(btn: Button) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.995, 0.985, 0.96)
	sb.border_color = Color(0.80, 0.72, 0.58, 0.7)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(7)
	sb.shadow_color = Color(0.08, 0.12, 0.14, 0.08)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(0, 1)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	btn.add_theme_color_override("font_pressed_color", HarborHUD.ACCENT_ORANGE)
	btn.add_theme_color_override("font_hover_color", HarborHUD.ACCENT_ORANGE)


func _style_idle_seg(btn: Button) -> void:
	var empty := StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("pressed", empty)
	var hov := StyleBoxFlat.new()
	hov.bg_color = Color(1.0, 1.0, 1.0, 0.35)
	hov.set_corner_radius_all(7)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	btn.add_theme_color_override("font_hover_color", Color(0.11, 0.17, 0.19))


func _style_orange_pill_btn(btn: Button) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = HarborHUD.ACCENT_ORANGE
	sb.border_color = HarborHUD.ACCENT_ORANGE_HOVER
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(7)
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 3.0
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)


func _label(parent: Node, text: String, size: int, heading: bool, color: Color = Color(0.11, 0.17, 0.19), wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	if heading:
		l.add_theme_font_override("font", HEADING_FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

class_name QuestPanel
extends HudPanel
## Quest Journal panel (M13 #67, #71; M20 #175):
## - Four calm tabs: Story, Side Quests (Available / Active / Completed), Unlocks, Awards
## - Clear card hierarchy: header, concise description, bold objective progress,
##   boxed Logbook hint, reward strip, Focus and Go To jump buttons
## - No forbidden glyphs or delimiter clutter; respects reduced motion.

const RULE_COLOR := Color(0.82, 0.74, 0.60, 0.75)
const CARD_BG := Color(0.992, 0.978, 0.945, 1.0)
const FOCUSED_BG := Color(1.0, 0.968, 0.910, 1.0)
const HINT_BG := Color(0.918, 0.955, 0.952, 0.95)
const HINT_BORDER := Color(0.20, 0.49, 0.53, 0.55)
const WARN_BG := Color(0.992, 0.918, 0.855, 1.0)
const BOOKMARK_STORY := Color(0.949, 0.400, 0.169)
const BOOKMARK_OTHER := Color(0.20, 0.49, 0.53)
const BOOKMARK_CONTRACT := Color(0.72, 0.48, 0.16)
## Icons by the unlock's kind, or by boat part where that says more.
const UNLOCK_ICONS := {
	"ground": "chart", "rod": "rod", "reel": "rod", "line": "rod", "lure": "bait", "hull": "boat", "pots": "pot",
	"building": "build", "buyer": "market", "engine": "engine", "sonar": "sonar",
	"icebox": "icebox", "winch": "winch", "lights": "lights",
}
const CHAPTER_LABELS := {
	"prologue": "Prologue",
	"ch1": "Chapter 1",
	"ch1_active": "Chapter 1",
	"ch2": "Chapter 2",
	"ch2_active": "Chapter 2",
	"ch3": "Chapter 3",
	"ch3_active": "Chapter 3",
	"ch4": "Chapter 4",
	"ch4_active": "Chapter 4",
	"finale": "Finale",
	"finale_active": "Finale",
}

var _tab: String = "story" # "story" | "side" | "unlocks" | "awards"
var _side_filter: String = "available" # "available" | "active" | "completed"


func _init() -> void:
	panel_id = "quests"


func get_title() -> String:
	return "Quest Journal"


## Accepts "story", "side", "unlocks", "awards" and maps legacy M13 tab ids cleanly.
func set_tab(tab_id: String) -> void:
	match tab_id:
		"active":
			_tab = "side"
			_side_filter = "active"
		"requests", "atlas", "contracts":
			_tab = "side"
			_side_filter = "available"
		"story", "side", "unlocks", "awards":
			_tab = tab_id
		_:
			_tab = "story"
	if visible:
		refresh()


func set_side_filter(filter_id: String) -> void:
	if filter_id in ["available", "active", "completed"]:
		_side_filter = filter_id
		_tab = "side"
		if visible:
			refresh()


func get_tab() -> String:
	return _tab


func get_side_filter() -> String:
	return _side_filter


func _state_signature() -> String:
	if sim == null or sim.quests == null:
		return ""
	var parts := PackedStringArray([
		_tab, _side_filter, sim.quests.focused_id, str(sim.calendar.total_days),
		sim.story.active_chapter, sim.story.chapter, str(sim.story.flags),
		str(sim.quests.quest_states), str(sim.quests.board_offers),
		str(sim.quests.active_contracts), str(sim.quests.unlocked_milestones),
		str(sim.quests.expired_log), str(sim.quests.stats),
		str(sim.unlocks.to_dict()), str(sim.home.fleet.grounds),
		str(sim.get_harbors().size()), panel_locale(),
	])
	return "|".join(parts)


func _build(_box: VBoxContainer) -> void:
	_build_tab_bar()
	match _tab:
		"story":
			_build_story_tab()
		"side":
			_build_side_tab()
		"unlocks":
			_build_unlocks_tab()
		"awards":
			_build_milestones_tab()


func _build_tab_bar() -> void:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	content.add_child(wrap)
	var row := HBoxContainer.new()
	row.name = "QuestTabs"
	row.add_theme_constant_override("separation", 6)
	wrap.add_child(row)
	var side_active_count := sim.quests.get_side_quests("active").size()
	var side_label := Loc.f("Side (%d)", side_active_count) if side_active_count > 0 else "Side Quests"
	for spec in [
		["story", "Story"],
		["side", side_label],
		["unlocks", "Unlocks"],
		["awards", "Awards"],
	]:
		var tid := str(spec[0])
		var active := (_tab == tid)
		var btn := Button.new()
		btn.name = "QuestTab_%s" % tid
		btn.text = str(spec[1])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.flat = true
		btn.custom_minimum_size = Vector2(0, 32)
		btn.add_theme_font_override("font", HEADING_FONT)
		btn.add_theme_font_size_override("font_size", 12)
		btn.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE if active else HarborHUD.INK_MUTED)
		btn.add_theme_color_override("font_hover_color", HudIcons.INK)
		btn.add_theme_stylebox_override("normal", _tab_underline(HarborHUD.ACCENT_ORANGE if active else Color.TRANSPARENT))
		btn.add_theme_stylebox_override("hover", _tab_underline(HarborHUD.ACCENT_ORANGE if active else RULE_COLOR))
		btn.add_theme_stylebox_override("pressed", _tab_underline(HarborHUD.ACCENT_ORANGE))
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		btn.pressed.connect(func() -> void: set_tab(tid))
		row.add_child(btn)
	_hairline(wrap)


# --- Tab 1: Story ---

func _build_story_tab() -> void:
	var ch_raw := str(sim.story.active_chapter if sim.story.active_chapter != "" else sim.story.chapter)
	var ch_name := str(CHAPTER_LABELS.get(ch_raw, "Freeplay" if ch_raw == "" else ch_raw.replace("_", " ").capitalize()))
	_kv_banner("Current Chapter", ch_name)

	var active := sim.quests.get_quests_by_type("story", "active")
	if active.is_empty():
		var empty := _card(RULE_COLOR, false)
		content.add_child(empty)
		var el := Label.new()
		el.text = "No story step is active right now. Check Side Quests for harbor requests and contracts."
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		el.add_theme_font_size_override("font_size", 12)
		el.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		empty.add_child(el)
	else:
		for q: Dictionary in active:
			_build_quest_card(q, "active")

	var done := sim.quests.get_quests_by_type("story", "completed")
	if not done.is_empty():
		_ledger_heading(Loc.f("Completed Steps (%d)", done.size()))
		for q: Dictionary in done:
			_build_quest_card(q, "completed")


# --- Tab 2: Side Quests (Available / Active / Completed) ---

func _build_side_tab() -> void:
	var avail := sim.quests.get_side_quests("available")
	var active := sim.quests.get_side_quests("active")
	var done := sim.quests.get_side_quests("completed")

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

	var row := HBoxContainer.new()
	row.name = "SideQuestFilters"
	row.add_theme_constant_override("separation", 3)
	seg_wrap.add_child(row)
	for spec in [
		["available", Loc.f("Available (%d)", avail.size())],
		["active", Loc.f("Active (%d)", active.size())],
		["completed", Loc.f("Completed (%d)", done.size())],
	]:
		var fid := str(spec[0])
		var is_sel := (_side_filter == fid)
		var b := Button.new()
		b.name = "SideFilter_%s" % fid
		b.text = str(spec[1])
		b.toggle_mode = true
		b.button_pressed = is_sel
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 28)
		b.add_theme_font_override("font", HEADING_FONT)
		b.add_theme_font_size_override("font_size", 11)
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(7)
		if is_sel:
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
		b.pressed.connect(func() -> void: set_side_filter(fid))
		row.add_child(b)

	match _side_filter:
		"available":
			if avail.is_empty():
				add_label("No side quests are on offer right now. Advance the story or wait for the next Notice Board posting.", HarborHUD.INK_MUTED)
			else:
				for q: Dictionary in avail:
					_build_quest_card(q, "available")
			var locked := sim.quests.locked_side_quest_count()
			if locked > 0:
				var more := Label.new()
				more.text = Loc.f("%d more side quest%s open in later story chapters.", [locked, "" if locked == 1 else "s"])
				more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				more.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				more.add_theme_font_size_override("font_size", 11)
				more.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
				content.add_child(more)
		"active":
			if active.is_empty():
				add_label("No active side quests. Accept a request, atlas or contract from Available to start tracking it.", HarborHUD.INK_MUTED)
			else:
				for q: Dictionary in active:
					_build_quest_card(q, "active")
		"completed":
			if done.is_empty():
				add_label("No completed side quests yet.", HarborHUD.INK_MUTED)
			else:
				for q: Dictionary in done:
					_build_quest_card(q, "completed")


# --- Unified Quest Card (header, description, bold objectives, boxed hint, reward + actions) ---

func _build_quest_card(q: Dictionary, mode: String) -> void:
	var qid := str(q.get("id", ""))
	var qtype := str(q.get("type", "request"))
	var is_done := (mode == "completed")
	var is_avail := (mode == "available")
	var is_active := (mode == "active")
	var is_focused := is_active and sim.quests.is_focused(qid)
	var stripe := _stripe_color(qtype, is_done, is_focused)
	var blocked := str(q.get("blocked", "")) if is_avail else ""

	var pc := _card(stripe, is_focused)
	pc.name = ("ContractOffer_%s" if (is_avail and qtype == "contract") else ("ActiveContract_%s" if (is_active and qtype == "contract") else "QuestCard_%s")) % qid
	if blocked != "":
		pc.modulate = Color(1.0, 1.0, 1.0, 0.78)
	content.add_child(pc)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)

	# 1. Header: icon + title + pills (type / timer / cycle)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	vb.add_child(head)

	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon("check" if is_done else _type_icon(qtype), HarborHUD.GOOD_GREEN if is_done else stripe)
	ic.custom_minimum_size = Vector2(16, 16)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(ic)

	var title := Label.new()
	title.text = str(q.get("title", qid))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_override("font", HEADING_FONT)
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", HarborHUD.INK_MUTED if is_done else HudIcons.INK)
	head.add_child(title)

	if is_done:
		var times := int(q.get("times", 1))
		head.add_child(_pill(Loc.f("Done x%d", times) if times > 1 else "Done", HarborHUD.GOOD_GREEN))
	else:
		if qtype != "story":
			head.add_child(_pill(_type_label(qtype), stripe))
		var days_left := int(q.get("days_left", -1))
		if is_active and days_left >= 0:
			var urgent := days_left <= 2
			head.add_child(_pill(Loc.f("%dd left", days_left), HudIcons.RED if urgent else HarborHUD.INK_MUTED))
		elif is_avail and qtype == "request" and days_left >= 0:
			head.add_child(_pill(Loc.f("Board %dd", days_left), HarborHUD.ACCENT_ORANGE if days_left <= 2 else HarborHUD.INK_MUTED))

	# Compact subtitle for giver / contract cycle / deadline
	var sub_bits: Array[String] = []
	var giver := str(q.get("giver", ""))
	if giver != "" and not is_done:
		if qtype == "contract":
			sub_bits.append(giver)
		else:
			var npc := sim.town.get_npc(giver)
			sub_bits.append(Loc.f("From %s", str(npc.get("name", giver.capitalize()))))
	if qtype == "contract" and not is_done:
		if is_active:
			sub_bits.append(Loc.f("Cycle %d of %d", [int(q.get("cycle", 1)), int(q.get("cycles_total", 1))]))
		else:
			sub_bits.append(Loc.f("%d cycles (%dd each)", [int(q.get("cycles_total", 1)), int(q.get("interval_days", 7))]))
	elif is_avail and int(q.get("deadline_days", 0)) > 0:
		sub_bits.append(Loc.f("%dd to finish after accepting", int(q["deadline_days"])))
	if not sub_bits.is_empty():
		var sub := Label.new()
		sub.text = Loc.join(", ", sub_bits)
		sub.add_theme_font_size_override("font_size", 11)
		sub.add_theme_color_override("font_color", stripe if qtype == "contract" else HudIcons.TEAL)
		vb.add_child(sub)

	# 2. Concise description
	var desc := str(q.get("description", ""))
	if desc != "":
		var dlabel := Label.new()
		dlabel.text = desc
		dlabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dlabel.add_theme_font_size_override("font_size", 12)
		dlabel.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		vb.add_child(dlabel)

	# 3. Bold objective progress rows + chunky segmented tally bar
	for raw_obj: Variant in (q.get("objectives", []) as Array):
		var obj: Dictionary = raw_obj as Dictionary
		var cur := float(obj.get("current", 0.0))
		var tgt := maxf(1.0, float(obj.get("target", 1.0)))
		var obj_done := bool(obj.get("done", false)) or is_done
		var obox := VBoxContainer.new()
		obox.add_theme_constant_override("separation", 3)
		vb.add_child(obox)
		var orow := HBoxContainer.new()
		orow.add_theme_constant_override("separation", 8)
		obox.add_child(orow)
		var ol := Label.new()
		ol.text = str(obj.get("label", "Objective"))
		ol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ol.add_theme_font_override("font", HEADING_FONT)
		ol.add_theme_font_size_override("font_size", 12)
		ol.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN if obj_done else HudIcons.INK)
		orow.add_child(ol)
		var ov := Label.new()
		ov.text = "%d / %d" % [int(floor(tgt if is_done else cur)), int(round(tgt))]
		ov.add_theme_font_override("font", HEADING_FONT)
		ov.add_theme_font_size_override("font_size", 12)
		ov.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN if obj_done else stripe)
		orow.add_child(ov)
		obox.add_child(QuestPanel.make_progress_bar(tgt if is_done else cur, tgt, stripe, obj_done, 10.0, 5))

	# 4. Separated boxed Logbook Hint (tip or offer fairness note)
	if not is_done:
		var tip := str(q.get("tip", ""))
		if is_avail:
			var note := SimQuests.fairness_note(q)
			tip = Loc.join(" ", [tip, note]).strip_edges() if tip != "" else note
		if tip != "":
			vb.add_child(_hint_box("book", "Logbook Hint", tip, HINT_BG, HINT_BORDER, HudIcons.TEAL))
		if blocked != "":
			vb.add_child(_hint_box("lock", "Locked", blocked, WARN_BG, HarborHUD.ACCENT_ORANGE, HarborHUD.ACCENT_ORANGE_HOVER))
		elif is_avail and qtype == "contract":
			var pen := Label.new()
			pen.text = Loc.f("Missed cycle penalty: -%.2f reputation", float(q.get("breach_rep_penalty", 0.2)))
			pen.add_theme_font_size_override("font_size", 10)
			pen.add_theme_color_override("font_color", HudIcons.RED)
			vb.add_child(pen)

	# 5. Tidy reward strip + action buttons
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	vb.add_child(foot)

	var rewards: Dictionary = q.get("rewards", {}) as Dictionary
	var rew_box := HFlowContainer.new()
	rew_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rew_box.add_theme_constant_override("h_separation", 10)
	rew_box.add_theme_constant_override("v_separation", 2)
	foot.add_child(rew_box)
	if not rewards.is_empty():
		_reward_line(rew_box, rewards)

	if is_active:
		var pin_btn := Button.new()
		pin_btn.name = "PinQuest_%s" % qid
		pin_btn.text = "Focused" if is_focused else "Focus"
		pin_btn.icon = HudIcons.get_icon("pin", Color.WHITE if is_focused else HarborHUD.INK_MUTED)
		pin_btn.toggle_mode = true
		pin_btn.button_pressed = is_focused
		pin_btn.custom_minimum_size = Vector2(74, 28)
		pin_btn.add_theme_font_size_override("font_size", 11)
		pin_btn.add_theme_constant_override("icon_max_width", 12)
		pin_btn.tooltip_text = "Shown on the left HUD tracker" if is_focused else "Pin this quest as the HUD's focused quest"
		if is_focused:
			var fsb := StyleBoxFlat.new()
			fsb.bg_color = HINT_BG
			fsb.border_color = HINT_BORDER
			fsb.set_border_width_all(1)
			fsb.border_width_bottom = 2
			fsb.set_corner_radius_all(8)
			fsb.content_margin_left = 8.0
			fsb.content_margin_right = 8.0
			fsb.content_margin_top = 3.0
			fsb.content_margin_bottom = 4.0
			for st in ["normal", "hover", "pressed", "hover_pressed"]:
				pin_btn.add_theme_stylebox_override(st, fsb)
			for st in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
				pin_btn.add_theme_color_override(st, HudIcons.TEAL)
			pin_btn.icon = HudIcons.get_icon("pin", HudIcons.TEAL)
		pin_btn.pressed.connect(func() -> void:
			sim.quests.focus_quest(qid)
			hud.refresh()
		)
		foot.add_child(pin_btn)

		var open_obj := QuestJump.first_open_objective(q)
		if not open_obj.is_empty():
			var jinfo := QuestJump.resolve(sim, open_obj)
			var go_btn := Button.new()
			go_btn.name = "GoQuest_%s" % qid
			go_btn.text = str(jinfo.get("label", "Go"))
			go_btn.custom_minimum_size = Vector2(0, 28)
			go_btn.add_theme_font_size_override("font_size", 11)
			go_btn.tooltip_text = str(jinfo.get("tooltip", "Jump to this objective"))
			if is_focused:
				HarborHUD.style_primary(go_btn)
				var psb := go_btn.get_theme_stylebox("normal") as StyleBoxFlat
				if psb != null:
					psb.content_margin_left = 10.0
					psb.content_margin_right = 10.0
					psb.content_margin_top = 4.0
					psb.content_margin_bottom = 5.0
					psb.border_width_bottom = 2
			go_btn.pressed.connect(func() -> void: QuestJump.perform(hud, open_obj))
			foot.add_child(go_btn)
	elif is_avail:
		var accept_btn := Button.new()
		accept_btn.name = ("SignContract_%s" if qtype == "contract" else "AcceptOffer_%s") % qid
		accept_btn.text = "Sign" if qtype == "contract" else "Accept"
		accept_btn.disabled = blocked != ""
		accept_btn.custom_minimum_size = Vector2(82, 28)
		accept_btn.add_theme_font_size_override("font_size", 11)
		accept_btn.tooltip_text = blocked if blocked != "" else ("Sign this standing contract" if qtype == "contract" else "Accept and start tracking this quest")
		if not accept_btn.disabled:
			HarborHUD.style_primary(accept_btn)
			var asb := accept_btn.get_theme_stylebox("normal") as StyleBoxFlat
			if asb != null:
				asb.content_margin_left = 12.0
				asb.content_margin_right = 12.0
				asb.content_margin_top = 4.0
				asb.content_margin_bottom = 5.0
				asb.border_width_bottom = 2
		accept_btn.pressed.connect(func() -> void:
			var res := sim.quests.accept_side_quest(qid)
			if bool(res.get("ok", false)):
				hud.show_toast(Loc.f("Accepted: %s", str(q.get("title", qid))))
			else:
				hud.show_toast(str(res.get("reason", "Could not accept quest.")))
			hud.refresh()
		)
		foot.add_child(accept_btn)


func _hint_box(icon_name: String, heading: String, text: String, bg: Color, border: Color, fg: Color) -> PanelContainer:
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.set_corner_radius_all(7)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	box.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon_name, fg)
	ic.custom_minimum_size = Vector2(13, 13)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(ic)
	var lbl := Label.new()
	lbl.text = Loc.f("%s: %s", [heading, text])
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", fg)
	row.add_child(lbl)
	return box


func _reward_line(parent: Node, rewards: Dictionary) -> void:
	if float(rewards.get("money", 0.0)) > 0.0:
		_inline_metric(parent, "coin", Money.text(float(rewards["money"])), HarborHUD.GOOD_GREEN)
	if int(rewards.get("know_how", 0)) > 0:
		_inline_metric(parent, "book", Loc.f("%d KH", int(rewards["know_how"])), HudIcons.TEAL)
	if float(rewards.get("reputation", 0.0)) > 0.0:
		_inline_metric(parent, "star", Loc.f("%.2f Rep", float(rewards["reputation"])), HudIcons.GOLD.darkened(0.28))
	var hearts: Variant = rewards.get("hearts", {})
	if typeof(hearts) == TYPE_DICTIONARY:
		for nid_var: Variant in (hearts as Dictionary):
			var nname := sim.town.short_name(str(nid_var))
			_inline_metric(parent, "heart", Loc.f("%s +%.1f", [nname, float((hearts as Dictionary)[nid_var])]), HudIcons.RED)


func _inline_metric(parent: Node, icon_name: String, text: String, col: Color) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	parent.add_child(h)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon_name, col if icon_name in ["heart", "star"] else Color(0, 0, 0, 0))
	ic.custom_minimum_size = Vector2(12, 12)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", HEADING_FONT)
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", col)
	h.add_child(l)


# --- Tab 3: Unlocks ---

func _build_unlocks_tab() -> void:
	var defs := sim.unlocks.defs
	var opened := defs.filter(func(d: Dictionary) -> bool: return sim.unlocks.is_open(str(d["id"]))).size()
	_kv_banner("Unlocked", Loc.f("%d of %d", [opened, defs.size()]))
	var list := sim.unlocks.upcoming()
	if list.is_empty():
		add_label("Everything in reach is open.", HarborHUD.INK_MUTED)
	for entry: Dictionary in list:
		var key := str(entry["id"])
		var card := _card(BOOKMARK_STORY if float(entry["progress"]) >= 0.5 else RULE_COLOR, false)
		card.name = "Unlock_%s" % key.replace(":", "_")
		content.add_child(card)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		card.add_child(col)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 7)
		col.add_child(head)
		var icon := TextureRect.new()
		icon.texture = HudIcons.get_icon(str(UNLOCK_ICONS.get(key.get_slice(":", 1), UNLOCK_ICONS.get(key.get_slice(":", 0), "lock"))))
		icon.custom_minimum_size = Vector2(16, 16)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		head.add_child(icon)
		var title := Label.new()
		title.text = str(entry["name"])
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.add_theme_font_override("font", HEADING_FONT)
		title.add_theme_font_size_override("font_size", 13)
		head.add_child(title)
		add_task_rows(col, sim, key)


# --- Tab 4: Awards (Milestones) ---

func _build_milestones_tab() -> void:
	var list := sim.quests.get_milestones()
	var unlocked_count := 0
	for m: Dictionary in list:
		if bool(m.get("unlocked", false)):
			unlocked_count += 1
	_kv_banner("Milestones Unlocked", Loc.f("%d of %d", [unlocked_count, list.size()]))
	for m: Dictionary in list:
		var unlocked := bool(m.get("unlocked", false))
		var cur := float(m.get("current", 0.0))
		var tgt := maxf(1.0, float(m.get("target", 1.0)))
		var pc := _card(HarborHUD.GOOD_GREEN if unlocked else RULE_COLOR, unlocked)
		pc.name = "Milestone_%s" % str(m.get("id", ""))
		content.add_child(pc)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		pc.add_child(vb)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		vb.add_child(head)
		var ic := TextureRect.new()
		ic.texture = HudIcons.get_icon("trophy", HarborHUD.GOOD_GREEN if unlocked else HarborHUD.INK_MUTED)
		ic.custom_minimum_size = Vector2(16, 16)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		head.add_child(ic)
		var tl := Label.new()
		tl.text = str(m.get("title", ""))
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.add_theme_font_override("font", HEADING_FONT)
		tl.add_theme_font_size_override("font_size", 13)
		head.add_child(tl)
		head.add_child(_pill("Earned" if unlocked else "%d / %d" % [int(floor(cur)), int(round(tgt))], HarborHUD.GOOD_GREEN if unlocked else HarborHUD.INK_MUTED))
		var dl := Label.new()
		dl.text = str(m.get("description", ""))
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.add_theme_font_size_override("font_size", 12)
		dl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		vb.add_child(dl)
		if not unlocked:
			vb.add_child(QuestPanel.make_progress_bar(cur, tgt, HarborHUD.ACCENT_ORANGE, false, 10.0, 5))


# --- Helpers ---

func _kv_banner(label_txt: String, value_txt: String) -> void:
	var row := HBoxContainer.new()
	content.add_child(row)
	var l := Label.new()
	l.text = Loc.t(label_txt).to_upper()
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_override("font", HEADING_FONT)
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	row.add_child(l)
	var v := Label.new()
	v.text = value_txt
	v.add_theme_font_override("font", HEADING_FONT)
	v.add_theme_font_size_override("font_size", 13)
	v.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	row.add_child(v)
	_hairline(content)


func _ledger_heading(text: String) -> void:
	var l := Label.new()
	l.text = Loc.t(text).to_upper()
	l.add_theme_font_override("font", HEADING_FONT)
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	content.add_child(l)
	_hairline(content)


func _stripe_color(qtype: String, is_done: bool, is_focused: bool) -> Color:
	if is_done:
		return HarborHUD.GOOD_GREEN
	if is_focused or qtype == "story":
		return BOOKMARK_STORY
	if qtype == "contract":
		return BOOKMARK_CONTRACT
	return BOOKMARK_OTHER


func _type_label(qtype: String) -> String:
	match qtype:
		"story": return "Story"
		"request": return "Request"
		"collection": return "Atlas"
		"contract": return "Contract"
		"milestone": return "Award"
		_: return "Quest"


func _type_icon(qtype: String) -> String:
	match qtype:
		"story": return "quest"
		"request": return "board"
		"collection": return "book"
		"contract": return "contract"
		"milestone": return "trophy"
		_: return "quest"


func _pill(text: String, color: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color.r, color.g, color.b, 0.14)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 2.0
	pc.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.add_theme_color_override("font_color", color)
	pc.add_child(lbl)
	return pc


func _card(stripe: Color, highlight: bool) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = FOCUSED_BG if highlight else CARD_BG
	sb.border_color = Color(stripe.r, stripe.g, stripe.b, 0.55)
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(9)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	sb.anti_aliasing_size = 1.2
	pc.add_theme_stylebox_override("panel", sb)
	return pc


func _hairline(parent: Node) -> void:
	var r := ColorRect.new()
	r.color = RULE_COLOR
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)


func _tab_underline(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.TRANSPARENT
	sb.border_width_bottom = 2
	sb.border_color = color
	sb.content_margin_left = 4.0
	sb.content_margin_right = 4.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 6.0
	return sb


## Builds Option 1 (Segmented Tally Pips) for countable integer goals up to 10 steps,
## and falls back cleanly to a matching chunky recessed smooth bar above 10 steps.
static func make_progress_bar(current: float, target: float, accent_color: Color, is_done: bool, height: float = 10.0, gap: int = 5) -> Control:
	var tgt := maxf(1.0, target)
	var cur := clampf(current, 0.0, tgt)
	var tgt_int := int(round(tgt))
	var fill_col := HarborHUD.GOOD_GREEN if (is_done or cur >= tgt - 0.001) else accent_color
	var rad := int(ceil(height * 0.5))

	if tgt_int >= 1 and tgt_int <= 10 and absf(tgt - float(tgt_int)) < 0.01:
		var filled := tgt_int if (is_done or cur >= tgt - 0.001) else clampi(int(floor(cur + 0.0001)), 0, tgt_int)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", gap)
		for i in range(tgt_int):
			var seg := Panel.new()
			seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			seg.custom_minimum_size = Vector2(0, height)
			seg.add_theme_stylebox_override("panel", _tally_seg_style(fill_col, i < filled, rad))
			row.add_child(seg)
		return row

	var bar := ProgressBar.new()
	bar.max_value = tgt
	bar.value = cur
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = Vector2(0, height)
	bar.add_theme_stylebox_override("background", _tally_seg_style(fill_col, false, rad))
	bar.add_theme_stylebox_override("fill", _tally_seg_style(fill_col, true, rad))
	return bar


static func _tally_seg_style(fill_color: Color, filled: bool, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if filled:
		sb.bg_color = fill_color
		sb.border_color = fill_color.darkened(0.24)
		sb.border_width_left = 1
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 2
	else:
		sb.bg_color = Color(0.925, 0.886, 0.812, 1.0)
		sb.border_color = Color(0.816, 0.753, 0.647, 1.0)
		sb.border_width_left = 1
		sb.border_width_top = 2
		sb.border_width_right = 1
		sb.border_width_bottom = 1
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing_size = 1.1
	return sb

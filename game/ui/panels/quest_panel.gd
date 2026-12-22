class_name QuestPanel
extends HudPanel
## Quest Journal panel (M13 #67, #71) styled as a calm Nordic harbor ledger:
## - Hairline-ruled entries instead of filled badge soup
## - Underline tabs (Active, Unlocks, Story, Requests, Atlas, Contracts, Awards)
## - Clean inline icon+value reward rows and left-edge bookmark stripes.

const RULE_COLOR := Color(0.82, 0.74, 0.60, 0.75)
const ACTIVE_BG := Color(0.96, 0.92, 0.84, 0.55)
const BOOKMARK_STORY := Color(0.949, 0.400, 0.169)
const BOOKMARK_OTHER := Color(0.20, 0.49, 0.53)
## Icons by the unlock's kind, or by boat part where that says more.
const UNLOCK_ICONS := {
	"ground": "chart", "rod": "rod", "reel": "rod", "line": "rod", "lure": "bait", "hull": "boat",
	"building": "build", "buyer": "market", "engine": "engine", "sonar": "sonar",
	"icebox": "icebox", "winch": "winch", "lights": "lights",
}

var _tab: String = "active"


func _init() -> void:
	panel_id = "quests"
	custom_minimum_size = Vector2(452, 0)


func get_title() -> String:
	return "Quest Journal"


func set_tab(tab_id: String) -> void:
	_tab = tab_id
	if visible:
		refresh()


func get_tab() -> String:
	return _tab


func _build(_box: VBoxContainer) -> void:
	_build_tab_bar()
	match _tab:
		"active":
			_build_quest_list("", "active", "No active quests yet. Check the Notice Board in Town or begin the Prologue.")
			var done_list := sim.quests.get_quests_by_type("", "completed")
			if not done_list.is_empty():
				_ledger_heading("Completed  (%d)" % done_list.size())
				for q: Dictionary in done_list:
					_build_quest_entry(q, true)
		"unlocks":
			_build_unlocks_tab()
		"story":
			var ch_name := str(sim.story.active_chapter if sim.story.active_chapter != "" else sim.story.chapter)
			if ch_name == "":
				ch_name = "Freeplay"
			_kv_banner("Current Chapter", ch_name.replace("_", " ").capitalize())
			_build_quest_list("story", "", "No story quests active right now.")
		"requests":
			_build_quest_list("request", "", "No accepted townsfolk requests. Pick one up on the Town Notice Board.")
			var board_btn := Button.new()
			board_btn.name = "OpenNoticeBoardButton"
			board_btn.text = "Open Notice Board in Town"
			board_btn.icon = HudIcons.get_icon("board")
			board_btn.add_theme_constant_override("icon_max_width", 14)
			board_btn.pressed.connect(func() -> void:
				hud.open_panel("town")
				var tp := hud.get_panel("town") as TownPanel
				if tp != null:
					tp.set_tab("board")
			)
			content.add_child(board_btn)
		"atlas":
			_build_quest_list("collection", "", "No collection quests loaded.")
		"contracts":
			_build_contracts_tab()
		"awards":
			_build_milestones_tab()


func _build_tab_bar() -> void:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	content.add_child(wrap)
	var row := HBoxContainer.new()
	row.name = "QuestTabs"
	row.add_theme_constant_override("separation", 4)
	wrap.add_child(row)
	for spec in [
		["active", "Active"],
		["unlocks", "Unlocks"],
		["story", "Story"],
		["requests", "Requests"],
		["atlas", "Atlas"],
		["contracts", "Contracts"],
		["awards", "Awards"],
	]:
		var tid := str(spec[0])
		var active := (_tab == tid)
		var btn := Button.new()
		btn.name = "QuestTab_%s" % tid
		btn.text = str(spec[1])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.flat = true
		btn.custom_minimum_size = Vector2(0, 30)
		btn.add_theme_font_override("font", HEADING_FONT)
		btn.add_theme_font_size_override("font_size", 11)
		btn.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE if active else HarborHUD.INK_MUTED)
		btn.add_theme_color_override("font_hover_color", HudIcons.INK)
		btn.add_theme_stylebox_override("normal", _tab_underline(HarborHUD.ACCENT_ORANGE if active else Color.TRANSPARENT))
		btn.add_theme_stylebox_override("hover", _tab_underline(HarborHUD.ACCENT_ORANGE if active else RULE_COLOR))
		btn.add_theme_stylebox_override("pressed", _tab_underline(HarborHUD.ACCENT_ORANGE))
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		btn.pressed.connect(func() -> void: set_tab(tid))
		row.add_child(btn)
	_hairline(wrap)


func _kv_banner(label_txt: String, value_txt: String) -> void:
	var row := HBoxContainer.new()
	content.add_child(row)
	var l := Label.new()
	l.text = label_txt.to_upper()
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
	l.text = text.to_upper()
	l.add_theme_font_override("font", HEADING_FONT)
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	content.add_child(l)
	_hairline(content)


func _build_quest_list(qtype: String, state_filter: String, empty_text: String) -> void:
	var items := sim.quests.get_quests_by_type(qtype, state_filter)
	if items.is_empty():
		add_label(empty_text, HarborHUD.INK_MUTED)
		return
	for q: Dictionary in items:
		_build_quest_entry(q, str(q.get("state", "")) == "completed")


func _build_quest_entry(q: Dictionary, is_done: bool) -> void:
	var qid := str(q.get("id", ""))
	var qtype := str(q.get("type", "request"))
	var pinned := bool(q.get("pinned", false))
	var stripe := HarborHUD.GOOD_GREEN if is_done else (BOOKMARK_STORY if (pinned or qtype == "story") else BOOKMARK_OTHER)

	var pc := PanelContainer.new()
	pc.name = "QuestCard_%s" % qid
	pc.add_theme_stylebox_override("panel", _entry_style(stripe, pinned and not is_done))
	content.add_child(pc)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	pc.add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 7)
	vb.add_child(head)

	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon("check" if is_done else _type_icon(qtype))
	ic.custom_minimum_size = Vector2(16, 16)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(ic)

	var title := Label.new()
	title.text = str(q.get("title", qid))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", HEADING_FONT)
	title.add_theme_font_size_override("font_size", 14)
	if is_done:
		title.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	head.add_child(title)

	var days_left := int(q.get("days_left", -1))
	if not is_done and days_left >= 0:
		var dl := Label.new()
		dl.text = "%dd left" % days_left
		dl.add_theme_font_override("font", HEADING_FONT)
		dl.add_theme_font_size_override("font_size", 11)
		dl.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE if days_left <= 2 else HarborHUD.INK_MUTED)
		head.add_child(dl)

	if not is_done and str(q.get("state", "")) == "active":
		var pin_btn := Button.new()
		pin_btn.name = "PinQuest_%s" % qid
		pin_btn.icon = HudIcons.get_icon("pin", HarborHUD.ACCENT_ORANGE if pinned else HarborHUD.INK_MUTED)
		pin_btn.flat = true
		pin_btn.custom_minimum_size = Vector2(24, 24)
		pin_btn.add_theme_constant_override("icon_max_width", 13)
		pin_btn.tooltip_text = "Unpin from tracker" if pinned else "Pin to tracker (max 3)"
		pin_btn.pressed.connect(func() -> void:
			if not sim.quests.toggle_pin(qid) and not sim.quests.is_pinned(qid):
				hud.show_toast("Tracker holds up to 3 pinned quests.")
			hud.refresh()
		)
		head.add_child(pin_btn)

	var desc := str(q.get("description", ""))
	if desc != "":
		var dlabel := Label.new()
		dlabel.text = desc
		dlabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dlabel.add_theme_font_size_override("font_size", 12)
		dlabel.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		vb.add_child(dlabel)

	for raw_obj: Variant in (q.get("objectives", []) as Array):
		var obj: Dictionary = raw_obj as Dictionary
		var cur := float(obj.get("current", 0.0))
		var tgt := maxf(1.0, float(obj.get("target", 1.0)))
		var obj_done := bool(obj.get("done", false))
		var orow := HBoxContainer.new()
		orow.add_theme_constant_override("separation", 8)
		vb.add_child(orow)
		var ol := Label.new()
		ol.text = str(obj.get("label", "Objective"))
		ol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ol.add_theme_font_size_override("font_size", 12)
		if obj_done:
			ol.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN)
		orow.add_child(ol)
		var ov := Label.new()
		ov.text = "%d / %d" % [int(floor(cur)), int(round(tgt))]
		ov.add_theme_font_override("font", HEADING_FONT)
		ov.add_theme_font_size_override("font_size", 11)
		ov.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN if obj_done else HudIcons.TEAL)
		orow.add_child(ov)
		vb.add_child(QuestPanel.make_progress_bar(cur, tgt, stripe, obj_done, 10.0, 5))

	var tip := str(q.get("tip", ""))
	if tip != "" and not is_done:
		var tl := Label.new()
		tl.text = "Logbook: %s" % tip
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.add_theme_font_size_override("font_size", 11)
		tl.add_theme_color_override("font_color", HudIcons.TEAL)
		vb.add_child(tl)

	var rewards: Dictionary = q.get("rewards", {}) as Dictionary
	if not rewards.is_empty():
		_reward_line(vb, rewards)

	_hairline(content)


func _reward_line(parent: Node, rewards: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var lead := Label.new()
	lead.text = "Reward"
	lead.add_theme_font_size_override("font_size", 10)
	lead.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	row.add_child(lead)
	if float(rewards.get("money", 0.0)) > 0.0:
		_inline_metric(row, "coin", "$%.0f" % float(rewards["money"]), HarborHUD.GOOD_GREEN)
	if int(rewards.get("know_how", 0)) > 0:
		_inline_metric(row, "book", "%d KH" % int(rewards["know_how"]), HudIcons.TEAL)
	if float(rewards.get("reputation", 0.0)) > 0.0:
		_inline_metric(row, "star", "%.2f Rep" % float(rewards["reputation"]), HudIcons.GOLD.darkened(0.28))
	var hearts: Variant = rewards.get("hearts", {})
	if typeof(hearts) == TYPE_DICTIONARY:
		for nid_var: Variant in (hearts as Dictionary):
			var npc := sim.town.get_npc(str(nid_var))
			var nname := str(npc.get("name", str(nid_var)))
			_inline_metric(row, "heart", "%s +%.1f" % [nname, float((hearts as Dictionary)[nid_var])], HudIcons.RED)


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


func _build_contracts_tab() -> void:
	var active := sim.quests.get_active_contracts()
	_ledger_heading("Active Contracts (%d)" % active.size())
	if active.is_empty():
		add_label("No active contracts. Sign a standing delivery agreement below for steady payouts.", HarborHUD.INK_MUTED)
	for c: Dictionary in active:
		var cid := str(c.get("id", ""))
		var pc := PanelContainer.new()
		pc.name = "ActiveContract_%s" % cid
		pc.add_theme_stylebox_override("panel", _entry_style(BOOKMARK_STORY, true))
		content.add_child(pc)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		pc.add_child(vb)
		var head := HBoxContainer.new()
		vb.add_child(head)
		var tl := Label.new()
		tl.text = str(c.get("title", cid))
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.add_theme_font_override("font", HEADING_FONT)
		tl.add_theme_font_size_override("font_size", 14)
		head.add_child(tl)
		var dleft := Label.new()
		dleft.text = "%dd left" % int(c.get("days_left", 0))
		dleft.add_theme_font_override("font", HEADING_FONT)
		dleft.add_theme_font_size_override("font_size", 11)
		dleft.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
		head.add_child(dleft)
		var sub := Label.new()
		sub.text = "%s, cycle %d of %d" % [str(c.get("buyer_name", "")), int(c.get("cycles_done", 0)) + 1, int(c.get("cycles_total", 1))]
		sub.add_theme_font_size_override("font_size", 11)
		sub.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		vb.add_child(sub)
		var del := int(c.get("delivered", 0))
		var need := maxi(1, int(c.get("qty_per_cycle", 1)))
		vb.add_child(QuestPanel.make_progress_bar(float(del), float(need), HarborHUD.ACCENT_ORANGE, del >= need, 10.0, 5))
		var ft := Label.new()
		ft.text = "Delivered %d/%d  (payout $%.0f, breach -%.2f rep)" % [del, need, float(c.get("payout_per_cycle", 0.0)), float(c.get("breach_rep_penalty", 0.2))]
		ft.add_theme_font_size_override("font_size", 11)
		ft.add_theme_color_override("font_color", HudIcons.INK)
		vb.add_child(ft)
		_hairline(content)

	_ledger_heading("Available Buyer Contracts")
	var avail := sim.quests.get_available_contracts()
	if avail.is_empty():
		add_label("Every available contract is already signed.", HarborHUD.INK_MUTED)
	for c: Dictionary in avail:
		var cid := str(c.get("id", ""))
		var pc := PanelContainer.new()
		pc.name = "ContractOffer_%s" % cid
		pc.add_theme_stylebox_override("panel", _entry_style(BOOKMARK_OTHER, false))
		content.add_child(pc)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		pc.add_child(vb)
		var head := HBoxContainer.new()
		vb.add_child(head)
		var tl := Label.new()
		tl.text = str(c.get("title", cid))
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.add_theme_font_override("font", HEADING_FONT)
		tl.add_theme_font_size_override("font_size", 13)
		head.add_child(tl)
		var pay := Label.new()
		pay.text = "$%.0f per cycle" % float(c.get("payout_per_cycle", 0.0))
		pay.add_theme_font_override("font", HEADING_FONT)
		pay.add_theme_font_size_override("font_size", 11)
		pay.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN)
		head.add_child(pay)
		var dl := Label.new()
		dl.text = str(c.get("description", ""))
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.add_theme_font_size_override("font_size", 12)
		dl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		vb.add_child(dl)
		var foot := HBoxContainer.new()
		vb.add_child(foot)
		var pen := Label.new()
		pen.text = "Breach penalty: -%.2f rep" % float(c.get("breach_rep_penalty", 0.2))
		pen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pen.add_theme_font_size_override("font_size", 11)
		pen.add_theme_color_override("font_color", HudIcons.RED)
		foot.add_child(pen)
		var sign_btn := Button.new()
		sign_btn.name = "SignContract_%s" % cid
		sign_btn.text = "Sign"
		sign_btn.custom_minimum_size = Vector2(72, 26)
		sign_btn.pressed.connect(func() -> void:
			var r := sim.quests.sign_contract(cid)
			if bool(r.get("ok", false)):
				hud.show_toast("Signed contract: %s" % str(c.get("title", cid)))
			else:
				hud.show_toast(str(r.get("reason", "Could not sign contract.")))
			hud.refresh()
		)
		foot.add_child(sign_btn)
		_hairline(content)


## Gear, boats, buildings, buyers and grounds the player can work toward now.
func _build_unlocks_tab() -> void:
	var defs := sim.unlocks.defs
	var opened := defs.filter(func(d: Dictionary) -> bool: return sim.unlocks.is_open(str(d["id"]))).size()
	_kv_banner("Unlocked", "%d of %d" % [opened, defs.size()])
	var list := sim.unlocks.upcoming()
	if list.is_empty():
		add_label("Everything in reach is open.", HarborHUD.INK_MUTED)
	for entry: Dictionary in list:
		var key := str(entry["id"])
		var card := PanelContainer.new()
		card.name = "Unlock_%s" % key.replace(":", "_")
		card.add_theme_stylebox_override("panel", _entry_style(BOOKMARK_STORY if float(entry["progress"]) >= 0.5 else RULE_COLOR, false))
		content.add_child(card)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 3)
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
		_hairline(content)


func _build_milestones_tab() -> void:
	var list := sim.quests.get_milestones()
	var unlocked_count := 0
	for m: Dictionary in list:
		if bool(m.get("unlocked", false)):
			unlocked_count += 1
	_kv_banner("Milestones Unlocked", "%d of %d" % [unlocked_count, list.size()])
	for m: Dictionary in list:
		var unlocked := bool(m.get("unlocked", false))
		var cur := float(m.get("current", 0.0))
		var tgt := maxf(1.0, float(m.get("target", 1.0)))
		var pc := PanelContainer.new()
		pc.name = "Milestone_%s" % str(m.get("id", ""))
		pc.add_theme_stylebox_override("panel", _entry_style(HarborHUD.GOOD_GREEN if unlocked else RULE_COLOR, unlocked))
		content.add_child(pc)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 3)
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
		var st_lbl := Label.new()
		st_lbl.text = "Earned" if unlocked else "%d/%d" % [int(floor(cur)), int(round(tgt))]
		st_lbl.add_theme_font_override("font", HEADING_FONT)
		st_lbl.add_theme_font_size_override("font_size", 11)
		st_lbl.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN if unlocked else HarborHUD.INK_MUTED)
		head.add_child(st_lbl)
		var dl := Label.new()
		dl.text = str(m.get("description", ""))
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.add_theme_font_size_override("font_size", 12)
		dl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		vb.add_child(dl)
		if not unlocked:
			vb.add_child(QuestPanel.make_progress_bar(cur, tgt, HarborHUD.ACCENT_ORANGE, false, 10.0, 5))
		_hairline(content)


func _type_icon(qtype: String) -> String:
	match qtype:
		"story": return "quest"
		"request": return "board"
		"collection": return "book"
		"contract": return "contract"
		"milestone": return "trophy"
		_: return "quest"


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


func _entry_style(stripe: Color, tint: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = ACTIVE_BG if tint else Color.TRANSPARENT
	sb.border_width_left = 3
	sb.border_color = stripe
	sb.content_margin_left = 10.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 7.0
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

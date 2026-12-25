class_name TownPanel
extends HudPanel
## Lyngvik Town panel (M13 #69, #70) styled as a warm editorial harbor directory:
## - Hairline-ruled rows, real 3D fish card sprites for NPC favorites (no badge slop)
## - Clean underline tabs (Townsfolk, Notice Board, Restoration)
## - Open 4-column standing ledger for ending meters.

const RULE_COLOR := Color(0.82, 0.74, 0.60, 0.75)
const TINT_BG := Color(0.96, 0.92, 0.84, 0.55)

var _tab: String = "npcs"
var _kitchen_choice: Dictionary = {} # see KitchenTab.choice


func _init() -> void:
	panel_id = "town"


func get_title() -> String:
	return "Lyngvik Town"


func set_tab(tab_id: String) -> void:
	_tab = tab_id
	if visible:
		refresh()


func get_tab() -> String:
	return _tab


## Switches to Townsfolk, scrolls to one NPC's card and pulses it briefly.
func focus_npc(npc_id: String) -> void:
	_tab = "npcs"
	if visible:
		refresh()
		if npc_id != "":
			QuestJump.scroll_and_pulse.call_deferred(self, "NpcCard_%s" % npc_id)


## Opens the Kitchen with one recipe's card unfolded.
func focus_recipe(recipe_id: String) -> void:
	_tab = "kitchen"
	_kitchen_choice = {"recipe": recipe_id}
	if visible:
		refresh()
		QuestJump.scroll_and_pulse.call_deferred(self, "Recipe_%s" % recipe_id if recipe_id != "" else "KitchenTab")


## Switches to Restoration, scrolls to one project card and pulses it briefly.
func focus_project(project_id: String) -> void:
	_tab = "town"
	if visible:
		refresh()
		if project_id != "":
			QuestJump.scroll_and_pulse.call_deferred(self, "ProjectCard_%s" % project_id)


func _build(_box: VBoxContainer) -> void:
	_build_tab_bar()
	match _tab:
		"npcs":
			_build_npcs_tab()
		"kitchen":
			var kitchen := KitchenTab.new()
			content.add_child(kitchen)
			kitchen.setup(hud, sim, _kitchen_choice)
		"board":
			_build_board_tab()
		"town":
			_build_town_tab()


func _build_tab_bar() -> void:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	content.add_child(wrap)
	var row := HBoxContainer.new()
	row.name = "TownTabs"
	row.add_theme_constant_override("separation", 6)
	wrap.add_child(row)
	for spec in [
		["npcs", "Townsfolk"],
		["kitchen", "Kitchen"],
		["board", "Notice Board"],
		["town", "Restoration"],
	]:
		var tid := str(spec[0])
		var active := (_tab == tid)
		var btn := Button.new()
		btn.name = "TownTab_%s" % tid
		btn.text = str(spec[1])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.flat = true
		btn.custom_minimum_size = Vector2(0, 30)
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


func _build_npcs_tab() -> void:
	for npc: Dictionary in sim.town.get_npcs(false):
		_build_npc_entry(npc)


func _build_npc_entry(npc: Dictionary) -> void:
	var nid := str(npc.get("id", ""))
	var hearts := float(npc.get("hearts", 0.0))
	var hearts_int := int(floor(hearts))

	var entry := VBoxContainer.new()
	entry.name = "NpcCard_%s" % nid
	entry.add_theme_constant_override("separation", 6)
	content.add_child(entry)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	entry.add_child(top)

	var pframe := PanelContainer.new()
	pframe.custom_minimum_size = Vector2(58, 58)
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color(0.92, 0.87, 0.78)
	fsb.border_color = RULE_COLOR
	fsb.set_border_width_all(1)
	fsb.set_corner_radius_all(29)
	pframe.add_theme_stylebox_override("panel", fsb)
	top.add_child(pframe)
	var pic := TextureRect.new()
	pic.texture = sim.town.npc_portrait_texture(npc)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pframe.add_child(pic)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	top.add_child(info)

	var nhead := HBoxContainer.new()
	nhead.add_theme_constant_override("separation", 8)
	info.add_child(nhead)
	var nl := Label.new()
	nl.text = str(npc.get("name", nid))
	nl.add_theme_font_override("font", HEADING_FONT)
	nl.add_theme_font_size_override("font_size", 15)
	nhead.add_child(nl)
	var role_lbl := Label.new()
	role_lbl.text = str(npc.get("role", ""))
	role_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	role_lbl.add_theme_font_size_override("font_size", 11)
	role_lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	nhead.add_child(role_lbl)

	# Quiet 0-5 heart strip using HudIcons.
	var hrow := HBoxContainer.new()
	hrow.name = "NpcHearts_%s" % nid
	hrow.add_theme_constant_override("separation", 3)
	info.add_child(hrow)
	for i in range(5):
		var hc := TextureRect.new()
		var filled := i < hearts_int
		hc.texture = HudIcons.get_icon("heart", HudIcons.RED if filled else Color(0.80, 0.75, 0.67))
		hc.custom_minimum_size = Vector2(13, 13)
		hc.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hc.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hrow.add_child(hc)
	var hlbl := Label.new()
	hlbl.text = "%.1f" % hearts
	hlbl.add_theme_font_size_override("font_size", 11)
	hlbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	hrow.add_child(hlbl)

	var bonus := Label.new()
	bonus.text = str(npc.get("bonus_active", ""))
	bonus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bonus.add_theme_font_size_override("font_size", 11)
	bonus.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN if hearts_int > 0 else HarborHUD.INK_MUTED)
	info.add_child(bonus)

	var bio := Label.new()
	bio.text = str(npc.get("bio", ""))
	bio.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bio.add_theme_font_size_override("font_size", 12)
	bio.add_theme_color_override("font_color", HudIcons.INK)
	entry.add_child(bio)

	var reaction: String = sim.town.get_npc_catch_reaction(nid)
	if reaction != "":
		var react_box := PanelContainer.new()
		react_box.name = "NpcCatchReaction_%s" % nid
		react_box.add_theme_stylebox_override("panel", _entry_style(HudIcons.TEAL))
		entry.add_child(react_box)
		var react_row := HBoxContainer.new()
		react_row.add_theme_constant_override("separation", 6)
		react_box.add_child(react_row)
		var ric := TextureRect.new()
		ric.texture = HudIcons.get_icon("fish", HudIcons.TEAL)
		ric.custom_minimum_size = Vector2(13, 13)
		ric.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ric.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ric.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		react_row.add_child(ric)
		var rlbl := Label.new()
		rlbl.text = reaction
		rlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rlbl.add_theme_font_size_override("font_size", 11)
		rlbl.add_theme_color_override("font_color", HudIcons.INK)
		react_row.add_child(rlbl)

	# Real 3D fish card sprites for favorite gifts instead of orange pill badges!
	var favs: Array = npc.get("favorite_fish", []) as Array
	if not favs.is_empty():
		var frow := HBoxContainer.new()
		frow.add_theme_constant_override("separation", 8)
		entry.add_child(frow)
		var flbl := Label.new()
		flbl.text = "Loves"
		flbl.add_theme_font_size_override("font_size", 11)
		flbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		frow.add_child(flbl)
		for fsp: Variant in favs:
			var sp := sim.species_db.get_by_id(str(fsp))
			var sp_name := str(sp.get("name", str(fsp).capitalize()))
			var sprite_path := str(sp.get("sprite", ""))
			var fitem := HBoxContainer.new()
			fitem.add_theme_constant_override("separation", 3)
			frow.add_child(fitem)
			if sprite_path != "" and ResourceLoader.exists(sprite_path):
				var ftex := TextureRect.new()
				ftex.texture = load(sprite_path) as Texture2D
				ftex.custom_minimum_size = Vector2(22, 16)
				ftex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				ftex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				fitem.add_child(ftex)
			var fn := Label.new()
			fn.text = sp_name
			fn.add_theme_font_size_override("font_size", 11)
			fn.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
			fitem.add_child(fn)

	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 8)
	entry.add_child(acts)

	var talk_btn := Button.new()
	talk_btn.name = "TalkBtn_%s" % nid
	talk_btn.text = "Talk"
	talk_btn.icon = HudIcons.get_icon("talk")
	talk_btn.custom_minimum_size = Vector2(96, 28)
	talk_btn.add_theme_constant_override("icon_max_width", 13)
	talk_btn.tooltip_text = "You already chatted today. Gifts and requests build friendship faster." \
		if bool(npc.get("talked_today", false)) else "The first chat of the day brings you a little closer."
	talk_btn.pressed.connect(func() -> void:
		var did := str(npc.get("default_dialogue", ""))
		sim.story.record_talk(nid, did)
		if did != "":
			sim.story.request_dialogue(did)
		hud.refresh()
	)
	acts.add_child(talk_btn)

	var gift_btn := Button.new()
	gift_btn.name = "GiftBtn_%s" % nid
	var gifted_today := bool(npc.get("gifted_today", false))
	var gift_crate := _best_gift_crate_for(nid)
	gift_btn.icon = HudIcons.get_icon("gift")
	gift_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gift_btn.custom_minimum_size = Vector2(0, 28)
	gift_btn.add_theme_constant_override("icon_max_width", 13)
	if gifted_today:
		gift_btn.text = "Gifted today"
		gift_btn.disabled = true
		gift_btn.tooltip_text = "Come back tomorrow with another fish."
	elif gift_crate.is_empty():
		gift_btn.text = "No fresh fish to gift"
		gift_btn.disabled = true
		gift_btn.tooltip_text = "Catch a fresh fish for the Cold Store to give a gift."
	else:
		var sp_name := str(gift_crate.get("species_name", "fish"))
		var is_fav := sim.town.is_favorite_fish(nid, str(gift_crate.get("species_id", "")))
		gift_btn.text = Loc.f("Gift %s (Favorite)", sp_name) if is_fav else Loc.f("Gift %s", sp_name)
		gift_btn.tooltip_text = "Favorite fish gives +1.0 heart; other fresh fish give +0.35."
		var cid := int(gift_crate.get("id", -1))
		gift_btn.pressed.connect(func() -> void:
			var r := sim.town.gift_fish(nid, cid)
			if bool(r.get("ok", false)):
				var msg := Loc.f("%s loved the %s (+%.2f heart)", [str(r["npc_name"]), str(r["species_name"]), float(r["delta"])]) if bool(r["favorite"]) else Loc.f("Gifted %s to %s (+%.2f heart)", [str(r["species_name"]), str(r["npc_name"]), float(r["delta"])])
				hud.show_toast(msg)
			else:
				hud.show_toast(str(r.get("reason", "Could not gift fish.")))
			hud.refresh()
		)
	acts.add_child(gift_btn)
	_hairline(content)


func _best_gift_crate_for(npc_id: String) -> Dictionary:
	var fallback: Dictionary = {}
	for c: Dictionary in sim.inventory.cold_store:
		if fallback.is_empty():
			fallback = c
		if sim.town.is_favorite_fish(npc_id, str(c.get("species_id", ""))):
			return c
	return fallback


func _build_board_tab() -> void:
	var offers := sim.quests.get_board_offers()
	var note := Label.new()
	note.text = "Fresh requests post weekly. Missed deadlines expire and rotate back into the harbor board."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 12)
	note.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	content.add_child(note)
	_hairline(content)

	if offers.is_empty():
		add_label("The notice board is quiet today. Advance a few days for fresh requests.", HarborHUD.INK_MUTED)
	for offer: Dictionary in offers:
		var oid := str(offer.get("id", ""))
		var pc := PanelContainer.new()
		pc.name = "BoardOffer_%s" % oid
		pc.add_theme_stylebox_override("panel", _entry_style(HarborHUD.ACCENT_ORANGE))
		content.add_child(pc)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		pc.add_child(vb)

		var head := HBoxContainer.new()
		vb.add_child(head)
		var npc := sim.town.get_npc(str(offer.get("giver", "")))
		var tl := Label.new()
		tl.text = str(offer.get("title", oid))
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.add_theme_font_override("font", HEADING_FONT)
		tl.add_theme_font_size_override("font_size", 14)
		head.add_child(tl)
		var dleft := int(offer.get("days_left", 0))
		var dl := Label.new()
		dl.text = Loc.f("%dd left", dleft)
		dl.add_theme_font_override("font", HEADING_FONT)
		dl.add_theme_font_size_override("font_size", 11)
		dl.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE if dleft <= 2 else HarborHUD.INK_MUTED)
		head.add_child(dl)

		var giver_lbl := Label.new()
		giver_lbl.text = Loc.f("From %s", str(npc.get("name", str(offer.get("giver", "Town")))))
		giver_lbl.add_theme_font_size_override("font_size", 11)
		giver_lbl.add_theme_color_override("font_color", HudIcons.TEAL)
		vb.add_child(giver_lbl)

		var desc := Label.new()
		desc.text = str(offer.get("description", ""))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 12)
		vb.add_child(desc)

		var foot := HBoxContainer.new()
		foot.add_theme_constant_override("separation", 12)
		vb.add_child(foot)
		var rew: Dictionary = offer.get("rewards", {}) as Dictionary
		if float(rew.get("money", 0.0)) > 0.0:
			_inline_metric(foot, "coin", Money.text(float(rew["money"])), HarborHUD.GOOD_GREEN)
		if int(rew.get("know_how", 0)) > 0:
			_inline_metric(foot, "book", Loc.f("%d KH", int(rew["know_how"])), HudIcons.TEAL)
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot.add_child(sp)
		var acc := Button.new()
		acc.name = "AcceptOffer_%s" % oid
		acc.text = "Accept"
		acc.custom_minimum_size = Vector2(78, 26)
		acc.pressed.connect(func() -> void:
			var r := sim.quests.accept_board_offer(oid)
			if bool(r.get("ok", false)):
				hud.show_toast(Loc.f("Accepted request: %s", str(offer.get("title", oid))))
			else:
				hud.show_toast(str(r.get("reason", "Could not accept request.")))
			hud.refresh()
		)
		foot.add_child(acc)
		_hairline(content)

	if not sim.quests.expired_log.is_empty():
		var eh := Label.new()
		eh.text = "RECENTLY EXPIRED"
		eh.add_theme_font_override("font", HEADING_FONT)
		eh.add_theme_font_size_override("font_size", 10)
		eh.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		content.add_child(eh)
		for ex: Dictionary in sim.quests.expired_log:
			var el := Label.new()
			el.text = Loc.f("%s: %s", [str(ex.get("title", "Request")), str(ex.get("reason", "Expired."))])
			el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			el.add_theme_font_size_override("font_size", 11)
			el.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
			content.add_child(el)


func _build_town_tab() -> void:
	var meters := sim.story.get_ending_meters()
	var mh := Label.new()
	mh.text = "LYNGVIK STANDING"
	mh.add_theme_font_override("font", HEADING_FONT)
	mh.add_theme_font_size_override("font_size", 10)
	mh.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	content.add_child(mh)

	# Calm open 4-column standing strip with vertical hairlines (no clunky box grid).
	var grid := HBoxContainer.new()
	grid.name = "EndingMeters"
	grid.add_theme_constant_override("separation", 6)
	content.add_child(grid)
	_ledger_stat(grid, "Reputation", "%.1f/5" % float(meters["reputation"]))
	_vrule(grid)
	_ledger_stat(grid, "Restored", "%d/%d" % [int(meters["restoration"]), int(meters["restoration_max"])])
	_vrule(grid)
	_ledger_stat(grid, "Sea Health", "%d%%" % int(round(float(meters["sea_health"]))))
	_vrule(grid)
	_ledger_stat(grid, "Buyout", "Sold" if bool(meters["buyout_accepted"]) else ("Refused" if sim.story.has_flag("buyout_refused") else "No offer"))

	# Threshold guide / achieved ending banner.
	var ending_id := str(meters.get("ending_reached", ""))
	var guide := Label.new()
	guide.name = "EndingGuide"
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guide.add_theme_font_size_override("font_size", 11)
	if ending_id != "":
		var endless_txt := " (Endless Mode)" if bool(meters.get("endless_mode", false)) else ""
		guide.text = Loc.f("Story complete: Ending %s%s", [ending_id, endless_txt])
		guide.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN if ending_id == "A" else HarborHUD.ACCENT_ORANGE)
	else:
		guide.text = "Best ending: 4.0 rep, 8 restored projects, 60% sea health, buyout refused."
		guide.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	content.add_child(guide)

	# Active bank loan readout if safety net was triggered (M15 #89).
	if sim.company != null and sim.company.has_active_loan():
		var loan_lbl := Label.new()
		loan_lbl.name = "ActiveLoanStatus"
		loan_lbl.text = Loc.f("Bank loan balance: $%.0f remaining", sim.company.get_total_debt())
		loan_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		loan_lbl.add_theme_font_size_override("font_size", 11)
		loan_lbl.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
		content.add_child(loan_lbl)

	# New Game+ badge when continuing a veteran lineage.
	if sim.story != null and sim.story.ng_plus_count > 0:
		var ng_lbl := Label.new()
		ng_lbl.text = Loc.f("New Game+ Cycle %d (journal and perks carried over)", sim.story.ng_plus_count)
		ng_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ng_lbl.add_theme_font_size_override("font_size", 11)
		ng_lbl.add_theme_color_override("font_color", HudIcons.TEAL)
		content.add_child(ng_lbl)

	_hairline(content)

	var ph := Label.new()
	ph.text = "RESTORATION PROJECTS"
	ph.add_theme_font_override("font", HEADING_FONT)
	ph.add_theme_font_size_override("font_size", 10)
	ph.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	content.add_child(ph)

	for proj: Dictionary in sim.town.get_projects():
		var pid := str(proj.get("id", ""))
		var opened := bool(proj.get("open", false))
		var cost := float(proj.get("cost", 0.0))
		var row := VBoxContainer.new()
		row.name = "ProjectCard_%s" % pid
		row.add_theme_constant_override("separation", 2)
		content.add_child(row)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		row.add_child(head)
		if opened:
			var ck := TextureRect.new()
			ck.texture = HudIcons.get_icon("check")
			ck.custom_minimum_size = Vector2(14, 14)
			ck.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ck.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			head.add_child(ck)
		var tl := Label.new()
		tl.text = str(proj.get("name", ""))
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.add_theme_font_override("font", HEADING_FONT)
		tl.add_theme_font_size_override("font_size", 13)
		head.add_child(tl)
		if opened:
			var st := Label.new()
			st.text = "Open"
			st.add_theme_font_size_override("font_size", 11)
			st.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN)
			head.add_child(st)
		else:
			var can_res := sim.town.can_restore_project(pid)
			var rbtn := Button.new()
			rbtn.name = "RestoreBtn_%s" % pid
			rbtn.text = (Loc.f("Restore $%.0f", cost)) if cost > 0.0 else "Quest"
			rbtn.custom_minimum_size = Vector2(96, 24)
			rbtn.disabled = not bool(can_res.get("ok", false))
			rbtn.tooltip_text = Loc.f("Fund and open %s.", str(proj.get("name", pid))) if bool(can_res.get("ok", false)) else str(can_res.get("reason", "Locked."))
			var cap_pid := pid
			rbtn.pressed.connect(func() -> void:
				var res := sim.town.restore_project(cap_pid)
				if bool(res.get("ok", false)):
					hud.show_toast(Loc.f("Restored %s!", str(res.get("name", cap_pid))))
				else:
					hud.show_toast(str(res.get("reason", "Cannot restore.")))
				hud.refresh()
			)
			head.add_child(rbtn)
		var dl := Label.new()
		dl.text = str(proj.get("description", ""))
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.add_theme_font_size_override("font_size", 11)
		dl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		row.add_child(dl)
		var bl := Label.new()
		bl.text = str(proj.get("bonus", ""))
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.add_theme_font_size_override("font_size", 11)
		bl.add_theme_color_override("font_color", HudIcons.TEAL)
		row.add_child(bl)
		_hairline(content)

	# Quiet buyout option when Northgate hasn't acquired the bay yet.
	if not bool(meters["buyout_accepted"]):
		var buyout_row := HBoxContainer.new()
		buyout_row.add_theme_constant_override("separation", 8)
		content.add_child(buyout_row)
		var blbl := Label.new()
		blbl.text = "Northgate Trawling buyout offer"
		blbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		blbl.add_theme_font_size_override("font_size", 11)
		blbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		buyout_row.add_child(blbl)
		var bbtn := Button.new()
		bbtn.name = "BuyoutOfferBtn"
		bbtn.text = "Review Offer"
		bbtn.tooltip_text = "Review Calder Voss's buyout terms (ends story early with Ending C)."
		bbtn.pressed.connect(func() -> void:
			sim.story.request_buyout_offer()
		)
		buyout_row.add_child(bbtn)


func _ledger_stat(parent: Node, label_txt: String, val_txt: String) -> void:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 1)
	parent.add_child(vb)
	var v := Label.new()
	v.text = val_txt
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_theme_font_override("font", HEADING_FONT)
	v.add_theme_font_size_override("font_size", 15)
	v.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	vb.add_child(v)
	var l := Label.new()
	l.text = label_txt
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	vb.add_child(l)


func _inline_metric(parent: Node, icon_name: String, text: String, col: Color) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	parent.add_child(h)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon_name)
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


func _hairline(parent: Node) -> void:
	var r := ColorRect.new()
	r.color = RULE_COLOR
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)


func _vrule(parent: Node) -> void:
	var r := ColorRect.new()
	r.color = RULE_COLOR
	r.custom_minimum_size = Vector2(1, 28)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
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


func _entry_style(stripe: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.TRANSPARENT
	sb.border_width_left = 3
	sb.border_color = stripe
	sb.content_margin_left = 10.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 6.0
	return sb

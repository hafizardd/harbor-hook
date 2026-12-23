class_name HudModal
extends PanelContainer
## Centered modal: harbor events, reports, finished quests and the pause menu.
## While one is up the HUD holds the clock and keeps every other input away; it
## also decides when one may open (HarborHUD.present_modal and queue_modal).

signal opened
signal festival_entry_chosen
signal fishing_spot_chosen(mode: String)
signal new_game_plus_chosen

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const WIDTH := 420.0

var sim: HarborSim
var hud: HarborHUD

var _title: Label
var _body: Label
var _stats: GridContainer
var _buttons: VBoxContainer
var _settings_page: SettingsPage
var _help_page: HelpPage
var _menu: HarborMenu
var _quest: QuestCompleteCard
var _is_harbor_menu: bool = false
## Esc presses this one; null when the modal needs a real answer.
var _dismiss_btn: Button


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	hud = p_hud
	sim = p_sim
	name = "EventModal"
	visible = false
	custom_minimum_size = Vector2(WIDTH, 0)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 10)
	add_child(mv)

	_title = Label.new()
	_title.add_theme_font_override("font", HEADING_FONT)
	_title.add_theme_font_size_override("font_size", 20)
	_title.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(_title)

	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_theme_font_size_override("font_size", 13)
	mv.add_child(_body)

	_stats = GridContainer.new()
	_stats.columns = 3
	_stats.visible = false
	_stats.add_theme_constant_override("h_separation", 6)
	_stats.add_theme_constant_override("v_separation", 6)
	mv.add_child(_stats)

	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 6)
	mv.add_child(_buttons)

	_menu = HarborMenu.new()
	mv.add_child(_menu)
	_menu.setup(self, hud)
	_quest = QuestCompleteCard.new()
	mv.add_child(_quest)
	_quest.setup(hud)

	_settings_page = SettingsPage.new()
	mv.add_child(_settings_page)
	_settings_page.back_pressed.connect(close_pages)
	_help_page = HelpPage.new()
	_help_page.can_replay = true
	mv.add_child(_help_page)
	_help_page.back_pressed.connect(close_pages)
	_help_page.replay_pressed.connect(func() -> void:
		hud.close_harbor_menu()
		hud.guide.start(true)
	)

	sim.event_triggered.connect(func(ev: Dictionary) -> void:
		var id := str(ev.get("id", ""))
		hud.present_modal(func() -> void:
			# It may have been answered or replaced while it waited.
			if str(sim.events.pending_event.get("id", "")) == id:
				show_event(ev)
		)
	)
	sim.festival_ready.connect(func(rivals: Array[Dictionary]) -> void: hud.present_modal(show_festival_invite.bind(rivals)))
	sim.year_completed.connect(func(summary: Dictionary) -> void: hud.present_modal(show_year_review.bind(summary)))
	sim.buyout_offer_requested.connect(func(amount: float) -> void: hud.present_modal(show_buyout_confirm.bind(amount)))
	sim.bank_loan_offered.connect(func(offer: Dictionary) -> void: hud.present_modal(show_bank_loan_offer.bind(offer)))
	sim.ending_triggered.connect(func(result: Dictionary) -> void: hud.present_modal(show_ending_modal.bind(result)))


func show_event(ev: Dictionary) -> void:
	_begin(str(ev.get("title", "Harbor Event")), str(ev.get("description", "")))
	var choices: Array = ev.get("choices", [])
	for i in range(choices.size()):
		var c: Dictionary = choices[i]
		var idx := i
		_add_button(str(c.get("label", "Option %d" % (i + 1))), func() -> void:
			var r := sim.resolve_event(idx)
			visible = false
			if bool(r.get("ok", false)):
				hud.show_toast("%s: %s" % [r["title"], r["choice_label"]])
			hud.refresh()
		)


## The pause menu.
func show_harbor_menu() -> void:
	_begin("", "")
	_is_harbor_menu = true
	_show_menu_parts(false)
	_menu.open()


func is_harbor_menu() -> bool:
	return _is_harbor_menu


## A finished quest: what was done, what it paid and what comes next.
func show_quest_complete(quest: Dictionary, rewards: Dictionary) -> void:
	_begin("", "")
	_show_menu_parts(false)
	custom_minimum_size.x = QuestCompleteCard.CARD_WIDTH
	_dismiss_btn = _quest.open(quest, rewards, func() -> void: visible = false)
	refit()
	_dismiss_btn.grab_focus()
	_quest.celebrate.call_deferred()


## The settings page takes the pause menu's place until Back or Esc.
func open_settings() -> void:
	_open_page(_settings_page.open)


## Gunnar's notes, in the same place.
func open_help() -> void:
	_open_page(_help_page.open)


func _open_page(open_page: Callable) -> void:
	_show_menu_parts(false)
	_menu.close()
	custom_minimum_size.x = WIDTH
	open_page.call()
	refit()


## Back to the pause menu. False when neither settings nor help are open.
func close_pages() -> bool:
	var from := "MenuSettings" if _settings_page.visible else "MenuHelp"
	if _settings_page.visible:
		_settings_page.close()
	elif _help_page.visible:
		_help_page.close()
	else:
		return false
	if _is_harbor_menu:
		_menu.open()
		_menu.show_home(from)
	return true


## Esc: one step back inside the pause menu, or the button that only says
## "I have read it". False when neither fits.
func go_back() -> bool:
	if close_pages() or (_is_harbor_menu and _menu.go_back()):
		return true
	if _dismiss_btn == null:
		return false
	_dismiss_btn.pressed.emit()
	return true


func _show_menu_parts(on: bool) -> void:
	for part: Control in [_title, _body, _buttons]:
		part.visible = on


## Shrinks back after taller content.
func refit() -> void:
	reset_size()
	reset_size.call_deferred()


## Pier or boat for a day of hand fishing.
func show_fishing_choice() -> void:
	if sim.needs_owner_sea_day():
		show_sea_day(sim.owner_sea_day_info())
		return
	if sim.is_owner_at_sea():
		_begin("Go fishing", "You are at sea and today's fishing is done. Advance the day (+1d) to sail on.")
		_dismiss_btn = _add_button("OK", func() -> void: visible = false)
		return
	var boat_free := not sim.fleet.is_boat_at_sea(SimFleet.DEFAULT_BOAT_ID)
	_begin("Go fishing", "Fish a day by hand. The harbor clock waits while you fish, and the day ends when you come back.")
	var pier_text := "Pier: free, shallow water (sardine, herring, flounder)"
	var boat_text := "Boat: open water, shallow and mid"
	if not sim.is_home_view():
		var local := sim.fleet.available_grounds().filter(func(g: Dictionary) -> bool: return sim.is_ground_unlocked(str(g["id"])))
		pier_text = "Pier: free, %s" % str(sim.fleet.available_grounds()[0]["name"])
		if not local.is_empty():
			boat_text = "Boat: %s" % str((local.back() as Dictionary)["name"])
	_add_button(pier_text, func() -> void:
		visible = false
		fishing_spot_chosen.emit("pier")
	).name = "FishSpot_pier"
	var boat_btn := _add_button(boat_text, func() -> void:
		visible = false
		fishing_spot_chosen.emit("boat")
	)
	if not boat_free:
		boat_btn.disabled = true
		boat_btn.text = "Boat: at sea with the crew"
	_dismiss_btn = _add_button("Not now", func() -> void: visible = false)


## The owner skippers the boat: each sea day is a hand-fishing session (#28).
## Either choice ends the day.
func show_sea_day(info: Dictionary) -> void:
	var helpers := int(info.get("deckhands", 0))
	var crew_line := "Your %d deckhand%s work%s a net alongside and help land big fish." % [
		helpers, "" if helpers == 1 else "s", "s" if helpers == 1 else ""] if helpers > 0 else "You sail alone."
	_begin("Sea day %d/%d: %s" % [int(info.get("day", 1)), int(info.get("total_days", 1)), str(info.get("ground_name", ""))],
		"You skipper this trip. Fish today by hand, or let the boat drift-fish while you mend gear. Catches stay iced in the hold until you land. %s" % crew_line)
	_add_button("Fish it", func() -> void:
		visible = false
		fishing_spot_chosen.emit("trip")
	)
	_add_button("Let the lines work (auto)", func() -> void:
		visible = false
		sim.auto_owner_sea_day()
		sim.tick_day()
	)


func show_festival_invite(rivals: Array[Dictionary]) -> void:
	_begin("Yearly Harbor Festival!", "Autumn Day 15 Fishing Contest (60 s). Beat the rivals to win $120 and the Harbor Cup.")
	_show_stat_tiles(rivals.map(func(rv: Dictionary) -> Array: return [str(rv["name"]), "%.1f kg" % float(rv["weight_kg"])]), mini(3, maxi(1, rivals.size())))
	_add_button("Enter the 60 s Fishing Contest", func() -> void:
		visible = false
		festival_entry_chosen.emit()
	)
	_add_button("Skip This Year", func() -> void: visible = false)


func show_festival_outcome(outcome: Dictionary) -> void:
	var won := bool(outcome.get("won", false))
	_begin(
		"Harbor Festival: 1st Place!" if won else "Harbor Festival: Rank #%d" % int(outcome.get("rank", 2)),
		"Total haul: %.2f kg" % float(outcome.get("player_kg", 0.0)))
	_show_stat_tiles([
		["Prize", "+$%.0f" % float(outcome.get("prize", 0.0))],
		["Reputation", "+%.2f" % float(outcome.get("rep_gain", 0.0))],
		["Know-how", "+%d KH" % int(outcome.get("kh_gain", 0))],
	], 3)
	_dismiss_btn = _add_button("Continue", func() -> void: visible = false)
	hud.refresh()


func show_year_review(summary: Dictionary) -> void:
	_begin("Year %d Complete!" % int(summary.get("year", 1)), "Season summary for Skarra Harbor.")
	_show_stat_tiles([
		["Cash", "$%.0f" % float(summary.get("money", 0.0))],
		["Reputation", "%.2f" % float(summary.get("reputation", 0.0))],
		["Know-how", "%d KH" % int(summary.get("know_how", 0))],
		["Sales", str(int(summary.get("sales_count", 0)))],
		["Species", "%d/6" % int(summary.get("discovered_species", 0))],
		["Festivals", str(int(summary.get("festival_wins", 0)))],
	], 3)
	_dismiss_btn = _add_button("Start Year %d" % (int(summary.get("year", 1)) + 1), func() -> void: visible = false)


## The boat is home: the trip's own report lines plus symmetric haul tiles.
func show_trip_report(report: Dictionary) -> void:
	var lines: Array = report.get("lines", [])
	var body := "\n".join(lines) if not lines.is_empty() else "The boat is home."
	if bool(report.get("storm_hit", false)) and not _has_storm_line(lines):
		body += "\nStorm hit: the haul is cut and the crew is soaked."
	_begin("Trip report: %s" % str(report.get("ground_name", "Harbor")), body)
	var tiles: Array = [
		["Fish Landed", str(int(report.get("fish", 0)))],
		["Weight", "%.2f kg" % float(report.get("weight_kg", 0.0))],
	]
	var alive := int(report.get("alive", 0))
	if alive > 0:
		tiles.append(["Alive", str(alive)])
	_show_stat_tiles(tiles, tiles.size())
	_dismiss_btn = _add_button("Continue", func() -> void: visible = false)


## Crew member reached level 3, 6 or 9: choose 1 of 2 role perks (#55).
func show_crew_perk_choice(staff_id: String, level: int) -> void:
	var m := sim.crew.get_member(staff_id)
	if m.is_empty():
		return
	var choices := sim.crew.get_perk_choices(staff_id, level)
	if choices.is_empty():
		return
	_begin("%s reached Level %d!" % [str(m.get("name", staff_id)), level],
		"Choose one %s perk for %s:" % [str(m.get("role", "crew")).capitalize(), str(m.get("name", staff_id))])
	for c in choices:
		var pid := str(c.get("id", ""))
		var pname := str(c.get("name", pid))
		var pdesc := str(c.get("description", ""))
		_add_button("%s\n%s" % [pname, pdesc], func() -> void:
			var r := sim.crew.choose_perk(staff_id, level, pid)
			visible = false
			if bool(r.get("ok", false)):
				hud.show_toast("%s learned %s!" % [str(m["name"]), pname])
			hud.refresh()
		)


## A harbor tier finished: what was built, what opens now and a Continue button.
func show_tier_reveal(info: Dictionary, unlocked_plots: Array = []) -> void:
	var tier_name := str(info.get("name", "New Harbor"))
	var lines: Array[String] = []
	var desc := str(info.get("description", ""))
	if desc != "":
		lines.append(desc)
	var bonus := str(info.get("bonus", ""))
	if bonus != "":
		lines.append("Bonus: %s" % bonus)
	var plot_lines: Array[String] = []
	for raw_plot in unlocked_plots:
		plot_lines.append(str(raw_plot))
	if not plot_lines.is_empty():
		lines.append("New plots open: %s." % ", ".join(plot_lines))
	var raw_pieces: Variant = info.get("set_pieces", [])
	if typeof(raw_pieces) == TYPE_ARRAY and not (raw_pieces as Array).is_empty():
		var piece_names: Array[String] = []
		for raw_piece in (raw_pieces as Array):
			piece_names.append(_tier_piece_name(str(raw_piece)))
		lines.append("New on the harbor: %s." % ", ".join(piece_names))
	_begin("Harbor Upgraded: %s" % tier_name, "\n".join(lines))
	_dismiss_btn = _add_button("Continue", func() -> void: visible = false)


## Calder Voss buyout confirmation dialog showing payout and irreversible Ending C cost (M15 #87).
func show_buyout_confirm(amount: float) -> void:
	_begin("Northgate Buyout Offer",
		"Calder Voss offers $%.0f for exclusive rights to Skarra Bay.\n\nAccepting ends the main story immediately with Ending C: Northgate Bay. You may still continue in Endless Mode or begin New Game+." % amount)
	_show_stat_tiles([
		["Payout", "+$%.0f" % amount],
		["Story Ending", "Ending C"],
		["Afterward", "Endless / NG+"],
	], 3)
	var refuse_btn := _add_button("Refuse Offer (Keep the Bay)", func() -> void:
		sim.story.refuse_buyout()
		visible = false
		hud.show_toast("Refused Northgate's buyout offer.")
		hud.refresh()
	)
	refuse_btn.name = "BuyoutRefuseBtn"
	var accept_btn := _add_button("Accept Buyout ($%.0f, Ending C)" % amount, func() -> void:
		visible = false
		sim.story.accept_buyout(amount)
	)
	accept_btn.name = "BuyoutAcceptBtn"


## Skarra Savings safety-net loan when money stays below -$500 for 30 days (M15 #89).
func show_bank_loan_offer(offer: Dictionary) -> void:
	var principal := float(offer.get("principal", 1500.0))
	var total := float(offer.get("total_owed", 1575.0))
	var days := int(offer.get("days", 60))
	var daily := float(offer.get("daily_payment", 26.25))
	var buyout := float(offer.get("buyout_amount", 12000.0))
	_begin("Skarra Savings Bailout",
		"Your ledger stayed below -$500 for 30 days. Lyngvik stands behind you with a rescue loan so the harbor never closes. Calder Voss also sent a fresh buyout note.")
	_show_stat_tiles([
		["Rescue Loan", "+$%.0f" % principal],
		["Daily Repay", "$%.2f" % daily],
		["Term", "%d days" % days],
	], 3)
	var loan_btn := _add_button("Accept Bank Loan ($%.0f total owed)" % total, func() -> void:
		sim.company.take_bank_loan(principal, days)
		visible = false
		hud.show_toast("Accepted $%.0f Skarra Savings loan." % principal)
		hud.refresh()
	)
	loan_btn.name = "AcceptLoanBtn"
	var buyout_btn := _add_button("Consider Calder's Buyout ($%.0f)" % buyout, func() -> void:
		visible = false
		show_buyout_confirm(buyout)
	)
	buyout_btn.name = "LoanBuyoutBtn"
	_add_button("Keep Working Without Loan", func() -> void:
		sim.company.decline_bank_loan()
		visible = false
	)


## Council Vote & Epilogue modal for Endings A, B, and C with credits, Endless and NG+ (M15 #87, #88).
func show_ending_modal(result: Dictionary) -> void:
	var eid := str(result.get("ending_id", "B"))
	var title := str(result.get("title", "Harbor Epilogue"))
	var subtitle := str(result.get("subtitle", "Ending %s" % eid))
	var epilogue := str(result.get("epilogue", ""))
	var swing_note := "\n\nThe Harbor King swung the undecided council vote in your favor!" if bool(result.get("swing_applied", false)) else ""
	_begin(title,
		"%s\nCouncil lanterns: %d for Lyngvik, %d for Northgate.\n\n%s%s" % [
			subtitle,
			int(result.get("votes_for", 0)),
			int(result.get("votes_against", 0)),
			epilogue,
			swing_note,
		])
	_show_stat_tiles([
		["Reputation", "%.1f/5" % float(result.get("reputation", 0.0))],
		["Restored", "%d/%d" % [int(result.get("restoration", 0)), int(result.get("restoration_max", 10))]],
		["Sea Health", "%d%%" % int(round(float(result.get("sea_health", 0.0))))],
	], 3)
	var credits_btn := _add_button("Credits over Fish Journal", func() -> void:
		visible = false
		hud.show_journal()
		hud.show_toast("Harbor Hook Credits: Created for Skarra Isle. Thank you for playing!")
	)
	credits_btn.name = "EndingCreditsBtn"
	var endless_btn := _add_button("Continue in Endless Mode (Year 6+)", func() -> void:
		sim.story.enter_endless_mode()
		visible = false
		hud.show_toast("Endless Mode active! Festivals, legends and branches await.")
		hud.refresh()
	)
	endless_btn.name = "EndingEndlessBtn"
	if bool(result.get("offers_ng_plus", false)):
		var ng_btn := _add_button("New Game+ (Keep Journal & Perks)", func() -> void:
			visible = false
			new_game_plus_chosen.emit()
		)
		ng_btn.name = "EndingNGPlusBtn"


func _tier_piece_name(piece_key: String) -> String:
	return str(HarborHUD.TIER_PIECE_NAMES.get(piece_key, piece_key.capitalize()))


func _has_storm_line(lines: Array) -> bool:
	for line in lines:
		if str(line).begins_with("Storm hit"):
			return true
	return false


func _begin(title: String, body: String) -> void:
	_is_harbor_menu = false
	_dismiss_btn = null
	close_pages()
	_menu.close()
	_quest.close()
	_show_menu_parts(true)
	custom_minimum_size.x = WIDTH
	refit()
	for c in _buttons.get_children():
		_buttons.remove_child(c)
		c.queue_free()
	if _stats != null:
		for c in _stats.get_children():
			_stats.remove_child(c)
			c.queue_free()
		_stats.visible = false
	_title.text = title
	_body.text = body
	visible = true
	opened.emit()
	_focus_first.call_deferred()


func _show_stat_tiles(pairs: Array, cols: int) -> void:
	if _stats == null or pairs.is_empty():
		return
	_stats.columns = maxi(1, cols)
	_stats.visible = true
	for pair in pairs:
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.955, 0.928, 0.875)
		sb.border_color = Color(0.84, 0.77, 0.65, 0.6)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 8.0
		sb.content_margin_right = 8.0
		sb.content_margin_top = 5.0
		sb.content_margin_bottom = 6.0
		pc.add_theme_stylebox_override("panel", sb)
		var vb := VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 1)
		pc.add_child(vb)
		var kl := Label.new()
		kl.text = str(pair[0])
		kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		kl.add_theme_font_size_override("font_size", 10)
		kl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
		vb.add_child(kl)
		var vl := Label.new()
		vl.text = str(pair[1])
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vl.add_theme_font_override("font", HEADING_FONT)
		vl.add_theme_font_size_override("font_size", 14)
		vb.add_child(vl)
		_stats.add_child(pc)


## Keyboard play (#29): the first usable button takes focus, so arrows pick
## and Enter/Space press it.
func _focus_first() -> void:
	if not visible:
		return
	for c in _buttons.get_children():
		var b := c as Button
		if b != null and b.visible and not b.disabled and not b.is_queued_for_deletion():
			b.grab_focus()
			return


func _add_button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(on_pressed)
	_buttons.add_child(b)
	return b

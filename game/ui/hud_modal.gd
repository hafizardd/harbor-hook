class_name HudModal
extends PanelContainer
## Centered modal for harbor events, the festival and the year-end review.
## Opening one pauses the clock (the HUD does that through `opened`).

signal opened
signal festival_entry_chosen
signal fishing_spot_chosen(mode: String)

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")

var sim: HarborSim
var hud: HarborHUD

var _title: Label
var _body: Label
var _buttons: VBoxContainer


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	hud = p_hud
	sim = p_sim
	name = "EventModal"
	visible = false
	custom_minimum_size = Vector2(460, 0)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 10)
	add_child(mv)

	_title = Label.new()
	_title.add_theme_font_override("font", HEADING_FONT)
	_title.add_theme_font_size_override("font_size", 22)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(_title)

	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mv.add_child(_body)

	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 6)
	mv.add_child(_buttons)

	sim.event_triggered.connect(show_event)
	sim.festival_ready.connect(show_festival_invite)
	sim.year_completed.connect(show_year_review)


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


## Pier or boat for a day of hand fishing.
func show_fishing_choice() -> void:
	if sim.needs_owner_sea_day():
		show_sea_day(sim.owner_sea_day_info())
		return
	if sim.fleet.is_owner_at_sea():
		_begin("Go fishing", "You are at sea and today's fishing is done. Advance the day (+1d) to sail on.")
		_add_button("OK", func() -> void: visible = false)
		return
	var boat_free := not sim.fleet.is_boat_at_sea(SimFleet.DEFAULT_BOAT_ID)
	_begin("Go fishing", "Fish a day by hand. The harbor clock waits while you fish, and the day ends when you come back.")
	_add_button("Pier — free, shallow water (sardine, herring, flounder)", func() -> void:
		visible = false
		fishing_spot_chosen.emit("pier")
	)
	var boat_btn := _add_button("Boat — open water, shallow and mid", func() -> void:
		visible = false
		fishing_spot_chosen.emit("boat")
	)
	if not boat_free:
		boat_btn.disabled = true
		boat_btn.text = "Boat — at sea with the crew"
	_add_button("Not now", func() -> void: visible = false)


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
	var lines: Array[String] = ["Autumn Day 15 Fishing Contest (60 s, heaviest total wins). Beat the rivals to win $120 + Harbor Cup:"]
	for rv in rivals:
		lines.append("  • %s: %.1f kg" % [rv["name"], float(rv["weight_kg"])])
	_begin("Yearly Harbor Festival!", "\n".join(lines))
	_add_button("Enter the 60 s Fishing Contest", func() -> void:
		visible = false
		festival_entry_chosen.emit()
	)
	_add_button("Skip This Year", func() -> void: visible = false)


func show_festival_outcome(outcome: Dictionary) -> void:
	var won := bool(outcome.get("won", false))
	_begin(
		"Harbor Festival — 1st Place!" if won else "Harbor Festival — Rank #%d" % int(outcome.get("rank", 2)),
		"Your total haul: %.2f kg\nPrize: +$%.0f  |  +%.2f Rep  |  +%d KH" % [
			float(outcome.get("player_kg", 0.0)),
			float(outcome.get("prize", 0.0)),
			float(outcome.get("rep_gain", 0.0)),
			int(outcome.get("kh_gain", 0)),
		])
	_add_button("Continue", func() -> void: visible = false)
	hud.refresh()


func show_year_review(summary: Dictionary) -> void:
	_begin("Year %d Complete!" % int(summary.get("year", 1)),
		"Cash: $%.2f  |  Reputation: %.2f  |  Know-how: %d\nSales completed: %d  |  Species discovered: %d/6  |  Festival wins: %d" % [
			float(summary.get("money", 0.0)),
			float(summary.get("reputation", 0.0)),
			int(summary.get("know_how", 0)),
			int(summary.get("sales_count", 0)),
			int(summary.get("discovered_species", 0)),
			int(summary.get("festival_wins", 0)),
		])
	_add_button("Start Year %d" % (int(summary.get("year", 1)) + 1), func() -> void: visible = false)


## The boat is home: the trip's own report lines plus the fish and weight.
func show_trip_report(report: Dictionary) -> void:
	var lines: Array = report.get("lines", [])
	var body := "\n".join(lines) if not lines.is_empty() else "The boat is home."
	var alive := int(report.get("alive", 0))
	body += "\nFish landed: %d    Weight: %.2f kg" % [int(report.get("fish", 0)), float(report.get("weight_kg", 0.0))]
	if alive > 0:
		body += "    Alive: %d" % alive
	if bool(report.get("storm_hit", false)) and not _has_storm_line(lines):
		body += "\nStorm hit: the haul is cut and the crew is soaked."
	_begin("Trip report — %s" % str(report.get("ground_name", "the harbor")), body)
	_add_button("Continue", func() -> void: visible = false)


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
	_begin("Harbor Upgraded — %s" % tier_name, "\n".join(lines))
	_add_button("Continue", func() -> void: visible = false)


func _tier_piece_name(piece_key: String) -> String:
	return str(HarborHUD.TIER_PIECE_NAMES.get(piece_key, piece_key.capitalize()))


func _has_storm_line(lines: Array) -> bool:
	for line in lines:
		if str(line).begins_with("Storm hit"):
			return true
	return false


func _begin(title: String, body: String) -> void:
	for c in _buttons.get_children():
		_buttons.remove_child(c)
		c.queue_free()
	_title.text = title
	_body.text = body
	visible = true
	opened.emit()
	_focus_first.call_deferred()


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

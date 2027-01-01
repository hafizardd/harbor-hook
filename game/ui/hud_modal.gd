class_name HudModal
extends PanelContainer
## Centered modal: harbor events, reports, finished quests and the pause menu.
## While one is up the HUD holds the clock and keeps every other input away; it
## also decides when one may open (HarborHUD.present_modal and queue_modal).

signal opened
signal festival_entry_chosen
signal festival_put_off ## the contest waits at the table on the green
signal oar_sound(sfx: String)
signal fishing_spot_chosen(mode: String)
signal new_game_plus_chosen

const STORM_LINE := "Storm hit: %s (hull & skipper cut impact %d%%)."
const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const WIDTH := 420.0 # settings, help and the pause menu
const POPUP_WIDTH := 580.0
const PAGE_MARGIN := 16
const TILE_GAP := 8
## Under each event's title, so the kind of news is clear before reading.
const EVENT_ICONS := {
	"storm_front": "storm", "engine_sputter": "engine", "record_shoal": "fish",
	"harbor_inspector": "board", "tourist_rush": "town", "crew_raise_request": "coin",
	"crew_bad_trip_mood": "galley", "crew_personal_letter": "gift", "crew_galley_feast": "galley",
	"crew_net_wager": "net", "crew_tool_repair": "winch", "crew_old_song": "talk",
}
const PERK_ICONS := {
	"storm_mult": "storm", "extra_fish": "fish", "grade_acc": "star", "sea_days_delta": "calendar",
	"legend_clues": "compass", "fleet_haul_bonus": "boat", "hold_bonus": "crate",
	"wear_mult": "hull", "night_bonus": "moon",
}
const PIECE_ICONS := {
	"quay_wall": "hammer", "crane": "winch", "big_crane": "winch", "breakwater": "wave", "ferry_pier": "harbor",
	"berth_2": "boat", "berth_3": "boat", "berth_4": "boat",
}

var sim: HarborSim
var hud: HarborHUD

var _page: MarginContainer # everything below, hidden while a menu page shows
var _hero: CenterContainer
var _head: VBoxContainer
var _content: VBoxContainer
var _buttons: BoxContainer
var _footer: HBoxContainer
var _settings_page: SettingsPage
var _help_page: HelpPage
var _credits_page: CreditsPage
var _menu: HarborMenu
var _quest: QuestCompleteCard
var _stage: VBoxContainer # the whole screen, for the stove
var _is_harbor_menu: bool = false
## Esc presses this one; null when the modal needs a real answer.
var _dismiss_btn: Button


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	hud = p_hud
	sim = p_sim
	name = "EventModal"
	visible = false
	custom_minimum_size = Vector2(POPUP_WIDTH, 0)

	var mv := VBoxContainer.new()
	add_child(mv)
	_page = MarginContainer.new()
	for side: String in ["left", "right"]:
		_page.add_theme_constant_override("margin_" + side, PAGE_MARGIN)
	for side: String in ["top", "bottom"]:
		_page.add_theme_constant_override("margin_" + side, 10)
	mv.add_child(_page)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	_page.add_child(col)

	_hero = CenterContainer.new()
	_hero.name = "ModalHero"
	col.add_child(_hero)

	_head = VBoxContainer.new()
	_head.add_theme_constant_override("separation", 6)
	col.add_child(_head)

	_content = VBoxContainer.new()
	_content.name = "ModalContent"
	_content.add_theme_constant_override("separation", 12)
	col.add_child(_content)

	_buttons = BoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 12)
	col.add_child(_buttons)

	_footer = HBoxContainer.new()
	_footer.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(_footer)

	_menu = HarborMenu.new()
	mv.add_child(_menu)
	_menu.setup(self, hud)
	_stage = VBoxContainer.new()
	_stage.name = "ModalStage"
	_stage.visible = false
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mv.add_child(_stage)
	get_viewport().size_changed.connect(func() -> void:
		if _stage.visible:
			custom_minimum_size = get_viewport_rect().size
	)
	_quest = QuestCompleteCard.new()
	mv.add_child(_quest)
	_quest.setup(hud)

	_settings_page = SettingsPage.new()
	_settings_page.sim = sim
	mv.add_child(_settings_page)
	_settings_page.back_pressed.connect(close_pages)
	_credits_page = CreditsPage.new()
	mv.add_child(_credits_page)
	_credits_page.back_pressed.connect(close_pages)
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
	sim.festival_opened.connect(func(fest: Dictionary) -> void: hud.present_modal(show_festival_morning.bind(fest)))
	sim.year_completed.connect(func(summary: Dictionary) -> void: hud.present_modal(show_year_review.bind(summary)))
	sim.buyout_offer_requested.connect(func(amount: float) -> void: hud.present_modal(show_buyout_confirm.bind(amount)))
	sim.bank_loan_offered.connect(func(offer: Dictionary) -> void: hud.present_modal(show_bank_loan_offer.bind(offer)))
	sim.ending_triggered.connect(func(result: Dictionary) -> void: hud.present_modal(show_ending_modal.bind(result)))


## An event that was still open in the save asks again.
func resume_event() -> void:
	if Demo.is_over(sim):
		hud.queue_modal(show_demo_end)
		return
	if not sim.events.pending_event.is_empty():
		sim.event_triggered.emit(sim.events.pending_event)


## Asks before a new fish takes an occupied tank: the old one is gone for good.
func show_tank_swap(tank: Dictionary, crate: Dictionary, on_swap: Callable) -> void:
	var old_name := str(tank.get("species_name", "the old fish"))
	_begin("Swap this fish?", Loc.f("%s leaves the aquarium for good.", old_name), "Aquarium")
	_hero_icon("aquarium")
	_add_tiles([
		["fish", old_name, Loc.f("Leaves (%.2f kg)", float(tank.get("weight_kg", 0.0)))],
		["repeat", str(crate.get("species_name", "New fish")), "Moves in"],
	])
	_add_button(Loc.f("No, keep %s", old_name), _dismiss).name = "TankKeepBtn"
	_add_button("Yes, swap", func() -> void:
		visible = false
		on_swap.call()
	).name = "TankSwapBtn"


func show_event(ev: Dictionary) -> void:
	_begin(str(ev.get("title", "Harbor Event")), str(ev.get("description", "")))
	_hero_icon(str(EVENT_ICONS.get(str(ev.get("id", "")), "alert")))
	var choices: Array = ev.get("choices", [])
	for i in range(choices.size()):
		var c: Dictionary = choices[i]
		var idx := i
		# The label keeps its numbers in brackets; the card shows them as rows.
		var choice_name := Loc.t(str(c.get("label", Loc.f("Option %d", (i + 1))))).get_slice(" (", 0)
		var card := _add_card(choice_name, "", func() -> void:
			var r := sim.resolve_event(idx)
			visible = false
			if bool(r.get("ok", false)):
				hud.show_toast(Loc.f("%s: %s", [r["title"], choice_name]))
			hud.refresh()
		)
		var effects := event_effects(c, sim.home.crew != null and not sim.home.crew.hired_staff.is_empty(), sim.company)
		for e in effects:
			card.add_fact(str(e[0]), str(e[1]), HarborHUD.GOOD_GREEN if bool(e[2]) else HudIcons.RED.darkened(0.2))
		if effects.is_empty():
			card.add_text("Nothing changes")
		var left := sim.money + float(c.get("money", 0.0))
		if left < 0.0 and float(c.get("money", 0.0)) < 0.0:
			card.add_fact("alert", Loc.f("Puts you $%.0f in debt", absf(left)), HudIcons.RED.darkened(0.2))


## What an event choice really does, as [icon, text, is it good]. Crew effects
## only count with a crew to feel them.
static func event_effects(choice: Dictionary, has_crew: bool, company: SimCompany = null) -> Array[Array]:
	var out: Array[Array] = []
	var money := float(choice.get("money", 0.0))
	if not is_zero_approx(money):
		out.append(["coin", Loc.f("%s$%.0f", ["+" if money > 0.0 else "-", absf(money)]), money > 0.0])
	var rep := float(choice.get("reputation", 0.0))
	if company != null:
		rep = company.reputation_for(rep)
	if not is_zero_approx(rep):
		out.append(["star", Loc.f("%+.2f reputation", rep), rep > 0.0])
	var know_how := int(choice.get("know_how", 0))
	if know_how != 0:
		out.append(["book", Loc.f("%+d know-how", know_how), know_how > 0])
	var demand := float(choice.get("demand_boost", 0.0))
	if demand > 0.0:
		out.append(["market", Loc.f("%+.0f%% demand", (demand * 100.0)), true])
	var repair := float(choice.get("repair_all", 0.0))
	if repair > 0.0:
		out.append(["hull", Loc.f("%+.0f%% boat condition", repair), true])
	if has_crew:
		var morale := float(choice.get("morale_delta", 0.0))
		if not is_zero_approx(morale):
			out.append(["heart", Loc.f("%+.0f%% morale", (morale * 100.0)), morale > 0.0])
		var fatigue := float(choice.get("fatigue_delta", 0.0))
		if not is_zero_approx(fatigue):
			out.append(["bolt", Loc.f("%+.0f fatigue", fatigue), fatigue < 0.0])
		var xp := int(choice.get("xp_bonus", 0))
		if xp > 0:
			out.append(["staff", Loc.f("%+d crew XP", xp), true])
	return out


## The pause menu.
func show_harbor_menu() -> void:
	_begin("", "")
	_is_harbor_menu = true
	_show_menu_parts(false)
	_menu.open()


func show_look_page() -> void:
	_menu.show_look()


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


## The credits bring their own noticeboard, wider than any popup.
func _open_credits() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_open_page(_credits_page.open)


func _open_page(open_page: Callable) -> void:
	_show_menu_parts(false)
	_menu.close()
	custom_minimum_size.x = WIDTH
	open_page.call()
	refit()


## Back to the pause menu, or to the ending behind the credits. False when no page
## is open.
func close_pages() -> bool:
	var from := "MenuSettings" if _settings_page.visible else "MenuHelp"
	if _settings_page.visible:
		_settings_page.close()
	elif _help_page.visible:
		_help_page.close()
	elif _credits_page.visible:
		_credits_page.close()
		remove_theme_stylebox_override("panel")
		custom_minimum_size.x = POPUP_WIDTH
		_show_menu_parts(true)
		refit()
		_focus_first.call_deferred()
		return true
	else:
		return false
	if _is_harbor_menu:
		_menu.open()
		_menu.show_home(from)
	return true


## Esc: one step back inside the pause menu, or the button that only says
## "I have read it". False when neither fits.
func go_back() -> bool:
	if _stage.visible:
		for game in _stage.get_children():
			if game.has_method("step_back"):
				return bool(game.call("step_back"))
		return false
	if _credits_page.step_back() or close_pages() or (_is_harbor_menu and _menu.go_back()):
		return true
	if _dismiss_btn == null:
		return false
	_dismiss_btn.pressed.emit()
	return true


func _show_menu_parts(on: bool) -> void:
	_page.visible = on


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
		_begin("Out at sea", "Today's fishing is done. Advance the day (+1d) to sail on.")
		_hero_icon("boat")
		_dismiss_btn = _add_button("OK", _dismiss, true)
		return
	_begin("Go fishing", "A day of fishing takes the whole day.")
	var pier := _add_card("Pier", "", _choose_spot.bind("pier"))
	pier.name = "FishSpot_pier"
	_fill_spot(pier, "pier")
	var boat := _add_card("Boat", "", _choose_spot.bind("boat"))
	boat.name = "FishSpot_boat"
	_fill_spot(boat, "boat")
	if sim.fleet.is_boat_at_sea(SimFleet.DEFAULT_BOAT_ID):
		boat.lock("At sea with the crew")
	_dismiss_btn = _add_quiet("Not now", _dismiss)


func _choose_spot(mode: String) -> void:
	visible = false
	fishing_spot_chosen.emit(mode)


func _fill_spot(card: ChoiceCard, mode: String) -> void:
	var waters := sim.fleet.hand_waters(mode)
	card.add_fish(_fish_in(str(waters["ground"]), waters["bands"] as Array), sim.discovered_species)
	card.add_text(str((sim.fleet.grounds_by_id[waters["ground"]] as Dictionary).get("name", "")))
	card.add_fact("wave", _depth_text(waters["bands"] as Array))


## Up to three fish that live there this season, one per depth first.
func _fish_in(ground: String, bands: Array) -> Array[Dictionary]:
	var pools: Array[Array] = []
	for band: Variant in bands:
		pools.append(sim.species_db.filter(str(band), sim.calendar.get_season(), true, ground))
	var out: Array[Dictionary] = []
	for i in 3:
		for pool in pools:
			if i < pool.size() and out.size() < 3:
				out.append(pool[i] as Dictionary)
	return out


static func _depth_text(bands: Array) -> String:
	var words: Array[String] = []
	for band: Variant in bands:
		words.append(Loc.word(str(band)))
	var line := words[0] if not words.is_empty() else Loc.word("shallow")
	if words.size() > 1:
		line = Loc.f("%s and %s", [", ".join(words.slice(0, -1)), words[-1]])
	return Loc.f("%s water", line.left(1).to_upper() + line.substr(1))


## The owner skippers the boat: each sea day is a hand-fishing session (#28).
## Either choice ends the day.
func show_sea_day(info: Dictionary) -> void:
	_begin(str(info.get("ground_name", "Sea day")), "Catches stay on ice until you land.",
		Loc.f("Sea day %d of %d", [int(info.get("day", 1)), int(info.get("total_days", 1))]))
	var fish := _fish_in(str(info.get("ground_id", "")), sim.fleet.reachable_bands(info.get("bands", ["shallow"]) as Array))
	if not fish.is_empty():
		_content.add_child(ChoiceCard.fish_plate(fish, sim.discovered_species))
	var helpers := int(info.get("deckhands", 0))
	if helpers > 0:
		_add_line("staff", Loc.f("%d deckhand%s aboard to help land big fish", [helpers, "" if helpers == 1 else "s"]))
	_add_card("Fish it", "rod", _choose_spot.bind("trip")).add_text("Fish today by hand")
	_add_card("Let the lines work", "repeat", func() -> void:
		visible = false
		sim.auto_owner_sea_day()
		sim.tick_day()
	).add_text("The boat fishes, you skip the day")


func show_festival_invite(rivals: Array[Dictionary]) -> void:
	var fest := str(sim.events.festival_today().get("name", "Harbor Festival"))
	_begin(fest, "Land the heaviest haul in 60 seconds.", "Fishing contest")
	_hero_icon("trophy", true)
	_add_section("Beat these hauls")
	_add_tiles(rivals.map(func(rv: Dictionary) -> Array: return ["fish", Loc.f("%.1f kg", float(rv["weight_kg"])), str(rv["name"])]))
	_add_line("gift", "First place wins $120 and the Harbor Cup")
	_add_button("Enter the contest", func() -> void:
		visible = false
		festival_entry_chosen.emit()
	, true)
	_dismiss_btn = _add_quiet("Look around first", func() -> void:
		visible = false
		festival_put_off.emit()
		hud.show_toast("The weighing table stands on the green until tonight.")
		hud.walk_requested.emit("festival")
	)


## The morning of a festival: what it is, and the way there.
func show_festival_morning(fest: Dictionary) -> void:
	_begin(str(fest["title"]), str(fest["message"]), str(fest["name"]))
	_hero_icon(str(fest["icon"]), true)
	_add_line("pin", str(fest["place"]))
	_add_button("Go there", func() -> void:
		visible = false
		hud.walk_requested.emit("festival")
	, true).name = "FestivalGoBtn"
	_dismiss_btn = _add_quiet("Later today", _dismiss)


## The boat race on the beach: the harbor stays in view, the oars are below.
func show_race(race: RowRace, show_boats: Callable, on_done: Callable) -> void:
	_begin("", "")
	_show_menu_parts(false)
	_full_screen(true)
	hud.set_backdrop_clear(true)
	var oars := RowGame.new()
	oars.setup(race, bool(get_node("/root/Settings").call("get_value", "assists/colorblind_cues")))
	oars.show_race = show_boats
	oars.sound = func(sfx: String) -> void: oar_sound.emit(sfx)
	oars.done.connect(func(place: int) -> void:
		hud.set_backdrop_clear(false)
		on_done.call(place)
	)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(gap)
	_stage.add_child(oars)
	oars.grab_focus.call_deferred()


func show_race_result(result: Dictionary) -> void:
	if result.is_empty():
		visible = false
		return
	var place := int(result["place"])
	_begin(["You won the regatta!", "Second, by a boat's length", "Third over the line", "Last, and the loudest cheers"][place - 1] as String,
		["The wreath is yours. It drips on your boots.", "Mara's crew is still breathing hard. Good.", "Pella cuts you a piece of the cake with the boat on it.", "The last crew gets the soup. Pella's soup is very good."][place - 1] as String,
		"Blossom Regatta")
	_hero_icon("trophy" if place == 1 else "boat", place == 1)
	var tiles: Array = [["coin", "+" + Money.text(float(result["money"])), "Prize"]]
	if float(result["reputation"]) > 0.0:
		tiles.append(["star", "+%.2f" % float(result["reputation"]), "Reputation"])
	_add_tiles(tiles)
	_dismiss_btn = _add_button("Continue", _dismiss, true)
	hud.refresh()


func show_festival_outcome(outcome: Dictionary) -> void:
	var won := bool(outcome.get("won", false))
	_begin("You won the Harbor Cup!" if won else Loc.f("You placed #%d", int(outcome.get("rank", 2))), "", str(sim.events.festival_today().get("name", "Harbor Festival")))
	_hero_icon("trophy" if won else "fish", won)
	_add_tiles([
		["fish", Loc.f("%.2f kg", float(outcome.get("player_kg", 0.0))), "Your haul"],
		["coin", "+" + Money.text(float(outcome.get("prize", 0.0))), "Prize"],
		["star", "+%.2f" % float(outcome.get("rep_gain", 0.0)), "Reputation"],
		["book", "+%d" % int(outcome.get("kh_gain", 0)), "Know-how"],
	])
	_dismiss_btn = _add_button("Continue", _dismiss, true)
	hud.refresh()


func show_year_review(summary: Dictionary) -> void:
	var year := int(summary.get("year", 1))
	_begin(Loc.f("Year %d complete", year), "")
	_hero_icon("calendar", true)
	_add_tiles([
		["coin", Money.text(float(summary.get("money", 0.0))), "Cash"],
		["star", "%.2f" % float(summary.get("reputation", 0.0)), "Reputation"],
		["book", str(int(summary.get("know_how", 0))), "Know-how"],
		["market", str(int(summary.get("sales_count", 0))), "Sales"],
		["fish", Loc.f("%d of %d", [int(summary.get("discovered_species", 0)), sim.species_db.filter("", "", true, "", true).size()]), "Species found"],
		["trophy", str(int(summary.get("festival_wins", 0))), "Festivals won"],
	], 3)
	_dismiss_btn = _add_button(Loc.f("Start Year %d", (year + 1)), _dismiss, true)


## The boat is home: the haul as tiles, then only the news that is not in them.
func show_trip_report(report: Dictionary) -> void:
	_begin(Loc.f("Trip report: %s", str(report.get("ground_name", "Harbor"))), "", "The boat is home")
	_hero_icon("boat")
	var tiles: Array = [
		["fish", str(int(report.get("fish", 0))), "Fish landed"],
		["crate", Loc.f("%.2f kg", float(report.get("weight_kg", 0.0))), "Weight"],
	]
	var alive := int(report.get("alive", 0))
	if alive > 0:
		tiles.append(["aquarium", str(alive), "Alive"])
	var xp := int(report.get("xp_gain", 0))
	if xp > 0:
		tiles.append(["staff", "+%d" % xp, "Crew XP"])
	_add_tiles(tiles)
	var lines: Array = report.get("lines", [])
	if bool(report.get("storm_hit", false)) and not _has_storm_line(lines):
		_add_line("storm", "Storm hit: the haul is cut and the crew is soaked")
	for raw: Variant in lines:
		var line := str(raw)
		if _is_line(line, "Landed ", "Landed %d fish (%.1f kg) from %s (%s).") or (xp > 0 and _is_line(line, "Crew earned", "Crew earned +%d XP.")):
			continue # already a tile
		_add_line(_report_icon(line), Loc.t(line).trim_suffix("."))
	_dismiss_btn = _add_button("Continue", _dismiss, true)


static func _report_icon(line: String) -> String:
	for spec: Array in [
		["Storm hit", STORM_LINE, "storm"], ["Weather", "Weather at departure: %s.", "weather_cloudy"],
		["Engine", "Engine trouble at sea: hull took extra wear and the haul ran short.", "engine"],
		["Hand-caught", "Hand-caught premium: %s +%d%%", "coin"], ["Skipper", "Skipper's presence: crew morale +10%", "heart"],
		["Trait", "Trait revealed: %s is %s.", "staff"],
	]:
		if _is_line(line, str(spec[0]), str(spec[1])):
			return str(spec[2])
	return "perk" if line.contains("reached level") or Loc.made_from(line, "%s reached level %d!") else "check"


## Trip report lines were written in the player's language, so look for the
## sentence they were made with as well as the English start.
static func _is_line(line: String, start: String, format: String) -> bool:
	return line.begins_with(start) or Loc.made_from(line, format)


## Crew member reached level 3, 6 or 9: choose 1 of 2 role perks (#55).
func show_crew_perk_choice(staff_id: String, level: int) -> void:
	var m := sim.crew.get_member(staff_id)
	if m.is_empty():
		return
	var choices := sim.crew.get_perk_choices(staff_id, level)
	if choices.is_empty():
		return
	_begin(Loc.f("%s reached Level %d!", [str(m.get("name", staff_id)), level]), "Pick one perk. It stays for good.",
		str(m.get("role", "crew")).capitalize())
	_hero_face(sim.crew.portrait_texture(m))
	for c in choices:
		var pid := str(c.get("id", ""))
		var pname := str(c.get("name", pid))
		var icon := "perk"
		for key: Variant in c.get("effects", {}) as Dictionary:
			icon = str(PERK_ICONS.get(str(key), icon))
		_add_card(pname, icon, func() -> void:
			var r := sim.crew.choose_perk(staff_id, level, pid)
			visible = false
			if bool(r.get("ok", false)):
				hud.show_toast(Loc.f("%s learned %s!", [str(m["name"]), pname]))
			hud.refresh()
		).add_text(str(c.get("description", "")))


## A harbor tier finished: one tile for each thing that was built or opened.
func show_tier_reveal(info: Dictionary, unlocked_plots: Array = []) -> void:
	_begin(Loc.f("Harbor Upgraded: %s", str(info.get("name", "New Harbor"))), "")
	_hero_icon("harbor", true)
	var pieces: Array = []
	for piece: Variant in info.get("set_pieces", []) as Array:
		pieces.append([str(PIECE_ICONS.get(str(piece), "hammer")), _tier_piece_name(str(piece)), "Built"])
	if not pieces.is_empty():
		_add_section("New on the harbor")
		_add_tiles(pieces)
	var plots: Array = []
	for raw: Variant in unlocked_plots: # "Plot E (West Quay Plot)"
		var parts := Loc.t(str(raw)).trim_suffix(")").split(" (")
		plots.append(["plot", parts[0], parts[1] if parts.size() > 1 else "Ready to build"])
	if not plots.is_empty():
		_add_section("New plots to build on" if plots.size() > 1 else "New plot to build on")
		_add_tiles(plots)
	_dismiss_btn = _add_button("Continue", _dismiss, true)


## The player at Pella's stove, in her kitchen: the dish on top, the heat below
## and nothing in between. Only the end of the dish or walking away closes this.
## species: the fish that go into the pot.
func show_cooking(dish: Dictionary, species: Array[Dictionary] = []) -> void:
	var recipe: Dictionary = sim.kitchen.recipes_by_id[dish["recipe_id"]]
	_begin("", "")
	var cafe := hud.open_cafe(str(recipe["id"]), species)
	_show_menu_parts(false)
	_full_screen(true)
	var settings := get_node("/root/Settings")
	var assists := {}
	for pair: Array in [["slow_fish", "fishing_slow_fight"], ["wide_band", "fishing_wide_band"], ["no_snap", "fishing_no_snap"],
			["toggle_reel", "fishing_toggle_reel"], ["auto_strike", "fishing_auto_strike"]]:
		assists[pair[0]] = bool(settings.call("get_value", "assists/" + str(pair[1])))
	var stove := CookStove.new()
	stove.setup(recipe, assists, bool(settings.call("get_value", "assists/colorblind_cues")))
	stove.cafe = cafe
	stove.done.connect(func(score: float) -> void: _show_dish_result(sim.kitchen.finish_dish(int(dish["id"]), score)))
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(top)
	var left := Control.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(left)
	top.add_child(_stage_title(str(recipe["name"])))
	var right := MarginContainer.new()
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("margin_right", 12)
	right.add_theme_constant_override("margin_top", 12)
	top.add_child(right)
	var leave := Button.new()
	leave.name = "LeaveStoveBtn"
	leave.text = "Leave the stove"
	leave.tooltip_text = "Pella serves the dish as it is. (Esc)"
	leave.focus_mode = Control.FOCUS_NONE # Space belongs to the stove
	leave.size_flags_horizontal = Control.SIZE_SHRINK_END
	leave.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	leave.pressed.connect(stove.step_back)
	right.add_child(leave)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(gap)
	_stage.add_child(stove)
	stove.grab_focus.call_deferred()


## Takes the whole screen without paper, for what plays in a scene of its own.
func _full_screen(on: bool) -> void:
	for c in _stage.get_children():
		_stage.remove_child(c)
		c.queue_free()
	_stage.visible = on
	if on:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		remove_theme_stylebox_override("panel")
	custom_minimum_size = get_viewport_rect().size if on else Vector2(POPUP_WIDTH, 0)


func _stage_title(text: String) -> PanelContainer:
	var plate := PanelContainer.new()
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	plate.add_child(v)
	for pair: Array in [["Pella's kitchen", 14, HudIcons.TEAL], [text, 24, HarborKit.INK_DARK]]:
		var lbl := Label.new()
		lbl.text = str(pair[0])
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_override("font", HarborKit.title_font(int(pair[1])))
		lbl.add_theme_font_size_override("font_size", int(pair[1]))
		lbl.add_theme_color_override("font_color", pair[2] as Color)
		v.add_child(lbl)
	return plate


func _show_dish_result(result: Dictionary) -> void:
	if not bool(result["ok"]):
		visible = false
		return
	var dish: Dictionary = result["dish"]
	var tier := str(dish["tier"])
	var recipe_id := str(dish["recipe_id"])
	hud.serve_in_cafe(tier)
	_begin(str((sim.kitchen.recipes_by_id[recipe_id] as Dictionary)["name"]), {
		"rough": "A bit rough. Pella says it still eats well.",
		"good": "A good plate. Pella puts it on the menu.",
		"perfect": "Perfect! Pella wants to know how you did that.",
	}[tier] as String, "Pella's kitchen")
	_hero_icon("galley", tier == "perfect")
	_add_tiles([
		["star", str(KitchenTab.TIER_NAMES[tier]), "Cooked"],
		["coin", Money.text(float(dish["pay"])), "Sells tomorrow"],
		["crate", Money.text(float(dish["raw"])), "Pella's raw price"],
	])
	if bool(result["taught"]):
		_add_line("staff", "Pella can cook this one for you now")
	var first := bool(result["first"])
	_dismiss_btn = _add_button("Continue", func() -> void:
		visible = false
		if first:
			sim.story.request_dialogue("pella_first_dish")
		hud.refresh()
	, true)
	_dismiss_btn.name = "DishDoneBtn"


## The season's three goals side by side (#295).
func show_season_goals() -> void:
	var offers := sim.ambitions.get_offers()
	if offers.is_empty() or not sim.ambitions.needs_choice():
		return
	_begin("Choose a season goal", "One goal until the season ends. Every step pays at once.", sim.calendar.get_season().capitalize())
	for offer in offers:
		var id := str(offer["id"])
		var steps: Array = offer["steps"]
		var card := _add_card(str(offer["name"]), str(offer["icon"]), func() -> void:
			var result := sim.ambitions.choose(id)
			visible = false
			hud.show_toast(Loc.f("Season goal: %s", str(offer["name"])) if bool(result["ok"]) else str(result["reason"]))
			hud.refresh()
		)
		card.name = "Goal_%s" % id
		card.add_text(str(offer["text"]))
		for i in 3:
			card.add_fact("star", Loc.f("%s at %s: +%s", [SimAmbitions.MEDALS[i], Money.text(float(steps[i])) if bool(offer["money"]) else Money.digits(float(steps[i])), Money.text(float(sim.ambitions.reward(i)["money"]))]))
	_dismiss_btn = _add_quiet("Decide later in the calendar", _dismiss)


## Calder Voss buyout confirmation dialog (M15 #87): what the player gets and that there
## is no way back. It never says which ending this is.
func show_buyout_confirm(amount: float) -> void:
	_begin("Sell Skarra Bay?", "Calder Voss wants the whole bay for Northgate.", "Northgate buyout offer")
	_hero_face(sim.town.npc_portrait_texture(sim.town.get_npc("calder_voss")))
	_add_tiles([
		["coin", "+" + Money.text(amount), "You get"],
		["boat", "Northgate", "Takes the bay"],
		["lock", "For good", "No way back"],
	])
	_add_line("quest", "The story and all open quests end here")
	_add_button("Keep the bay", func() -> void:
		sim.story.refuse_buyout()
		visible = false
		hud.show_toast("Refused Northgate's buyout offer.")
		hud.refresh()
	).name = "BuyoutRefuseBtn"
	_add_button("Sell the bay", func() -> void:
		visible = false
		sim.story.accept_buyout(amount)
	).name = "BuyoutAcceptBtn"


## Skarra Savings safety-net loan when money stays below -$500 for 30 days (M15 #89).
func show_bank_loan_offer(offer: Dictionary) -> void:
	var principal := float(offer.get("principal", 1500.0))
	var days := int(offer.get("days", 60))
	var buyout := float(offer.get("buyout_amount", 12000.0))
	_begin("A rescue loan", "You have been in debt for 30 days. The bank can keep the harbor open.", "Skarra Savings")
	_hero_icon("coin")
	_add_tiles([
		["coin", "+" + Money.text(principal), "You get now"],
		["calendar", Money.text(float(offer.get("daily_payment", 26.25))), "Paid back each day"],
		["clock", Loc.f("%d days", days), "For"],
		["contract", Money.text(float(offer.get("total_owed", 1575.0))), "In total"],
	])
	_add_button("Take the loan", func() -> void:
		sim.company.take_bank_loan(principal, days)
		visible = false
		hud.show_toast(Loc.f("Accepted $%.0f Skarra Savings loan.", principal))
		hud.refresh()
	, true).name = "AcceptLoanBtn"
	_add_button(Loc.f("See Calder's $%.0f offer", buyout), func() -> void:
		visible = false
		show_buyout_confirm(buyout)
	).name = "LoanBuyoutBtn"
	_add_quiet("No loan, keep working", func() -> void:
		sim.company.decline_bank_loan()
		visible = false
	)


## Council Vote & Epilogue modal with credits, Endless and NG+ (M15 #87, #88).
func show_ending_modal(result: Dictionary) -> void:
	_begin(str(result.get("title", "Harbor Epilogue")), str(result.get("epilogue", "")),
		str(result.get("subtitle", "The council has voted")))
	_hero_icon("lighthouse", true)
	_add_section("Council lanterns")
	_add_tiles([
		["harbor", str(int(result.get("votes_for", 0))), "For Lyngvik"],
		["boat", str(int(result.get("votes_against", 0))), "For Northgate"],
	])
	if bool(result.get("swing_applied", false)):
		_add_line("trophy", "The Harbor King won you the undecided vote")
	_add_section("Your harbor")
	_add_tiles([
		["star", Loc.f("%.1f of 5", float(result.get("reputation", 0.0))), "Reputation"],
		["hammer", Loc.f("%d of %d", [int(result.get("restoration", 0)), int(result.get("restoration_max", 10))]), "Restored"],
		["wave", "%d%%" % int(round(float(result.get("sea_health", 0.0)))), "Sea health"],
	])
	_add_button("Keep playing", func() -> void:
		sim.story.enter_endless_mode()
		visible = false
		hud.show_toast("The harbor is yours to run. Festivals, legends and branches go on.")
		hud.refresh()
	, true).name = "EndingEndlessBtn"
	if bool(result.get("offers_ng_plus", false)):
		var ng_btn := _add_button("New Game+", func() -> void:
			visible = false
			new_game_plus_chosen.emit()
		)
		ng_btn.name = "EndingNGPlusBtn"
		ng_btn.tooltip_text = "Start over and keep your Logbook and perks"
	_add_quiet("Credits", _open_credits).name = "EndingCreditsBtn"


## The demo ends here. No way back to the harbor, only out.
func show_demo_end() -> void:
	_begin("Thank you for playing!", "Lyngvik stands behind you, and Northgate saw it. Four more chapters wait in the full game.", "End of the demo")
	_hero_icon("lighthouse", true)
	_add_section("Your harbor")
	_add_tiles([
		["calendar", str(sim.calendar.total_days), "Days"],
		["coin", Money.text(sim.money), "Money"],
		["star", Loc.f("%.1f of 5", sim.company.reputation), "Reputation"],
		["fish", str(sim.inventory.discovered_species.size()), "Species found"],
	])
	var leave := _add_button("Main Menu", func() -> void:
		hud.set_speed(0)
		hud.main_menu_requested.emit()
	, Demo.STORE_URL == "")
	leave.name = "DemoMenuBtn"
	if Demo.STORE_URL != "":
		_add_button("Get the Full Game", func() -> void: OS.shell_open(Demo.STORE_URL), true).name = "DemoStoreBtn"
	if Demo.FEEDBACK_URL != "":
		_add_quiet("Tell us what you think", func() -> void: OS.shell_open(Demo.FEEDBACK_URL)).name = "DemoFeedbackBtn"
	if OS.has_feature("web"):
		var log_btn := _add_quiet("Save play log", func() -> void: Demo.save_play_log())
		log_btn.name = "DemoLogBtn"
		log_btn.tooltip_text = "A small file about your fishing days. Send it only if a tester asked you to."


func _tier_piece_name(piece_key: String) -> String:
	return str(HarborHUD.TIER_PIECE_NAMES.get(piece_key, piece_key.capitalize()))


func _has_storm_line(lines: Array) -> bool:
	for line in lines:
		if _is_line(str(line), "Storm hit", STORM_LINE):
			return true
	return false


## Clears the popup and writes its head. Then add a hero, tiles, lines, cards and
## buttons; anything left out takes no room.
func _begin(title: String, body: String, tag: String = "") -> void:
	_is_harbor_menu = false
	_dismiss_btn = null
	close_pages()
	_menu.close()
	_quest.close()
	_show_menu_parts(true)
	_full_screen(false)
	for box: Container in [_hero, _head, _content, _buttons, _footer]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
		box.visible = false
	_add_head(tag, 14, HudIcons.TEAL, true)
	_add_head(title, 24, HarborKit.INK_DARK, true)
	_add_head(body, 14, HarborHUD.INK_MUTED, false)
	refit()
	visible = true
	opened.emit()
	_focus_first.call_deferred()


func _dismiss() -> void:
	visible = false


func _add_head(text: String, font_size: int, color: Color, heavy: bool) -> void:
	if text == "":
		return
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	if heavy:
		lbl.add_theme_font_override("font", HarborKit.title_font(font_size))
	_add_to(_head, lbl)


func _add_to(box: Container, node: Control) -> void:
	box.add_child(node)
	box.visible = true


## The round picture at the top. Good news gets the quest card's golden rays.
func _hero_icon(icon: String, festive: bool = false) -> void:
	if not festive:
		_add_to(_hero, _hero_disc(ChoiceCard.icon_rect(icon, 32.0)))
		return
	var rays := QuestCompleteCard.Rays.new()
	rays.custom_minimum_size = Vector2(88, 88)
	rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_add_to(_hero, rays)
	var ic := ChoiceCard.icon_rect(icon, 38.0)
	rays.add_child(ic)
	ic.set_anchors_and_offsets_preset(Control.PRESET_CENTER)


func _hero_disc(inner: Control) -> PanelContainer:
	var disc := PanelContainer.new()
	disc.custom_minimum_size = Vector2(60, 60)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(HudIcons.TEAL, 0.16)
	sb.set_corner_radius_all(99)
	disc.add_theme_stylebox_override("panel", sb)
	disc.add_child(inner)
	return disc


func _hero_face(tex: Texture2D) -> void:
	if tex != null:
		_add_to(_hero, HarborMenu.portrait(tex, 76.0))


func _add_section(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", HudIcons.TEAL)
	_add_to(_content, lbl)


## Equal tiles from [icon, value, caption], up to four in a row.
func _add_tiles(specs: Array, cols: int = 0) -> void:
	if specs.is_empty():
		return
	var grid := GridContainer.new()
	grid.columns = cols if cols > 0 else mini(4, specs.size())
	for axis: String in ["h", "v"]:
		grid.add_theme_constant_override(axis + "_separation", TILE_GAP)
	var room := POPUP_WIDTH - 2.0 * PAGE_MARGIN - 28.0 - float(TILE_GAP * (grid.columns - 1))
	for spec: Array in specs:
		var tile := HarborMenu.fact_tile(str(spec[0]), str(spec[1]), str(spec[2]), HarborHUD.INK_MUTED, 26)
		tile.custom_minimum_size.x = floorf(room / float(grid.columns))
		grid.add_child(tile)
	_add_to(_content, grid)


## One short "icon, words" line; long ones wrap inside the popup.
func _add_line(icon: String, text: String) -> void:
	var row := ChoiceCard.fact_row(icon, text, HudIcons.INK, 14)
	var lbl := row.get_child(1) as Label
	var room := POPUP_WIDTH - 2.0 * PAGE_MARGIN - 60.0
	if lbl.get_theme_font("font").get_string_size(Loc.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > room:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size.x = room
	_add_to(_content, row)


## Keyboard play (#29): the first usable button takes focus, so arrows pick
## and Enter/Space press it.
func _focus_first() -> void:
	if not visible:
		return
	for c in _buttons.get_children() + _footer.get_children():
		var b := c as Button
		if b != null and b.is_visible_in_tree() and not b.disabled and not b.is_queued_for_deletion():
			b.grab_focus()
			return


func _add_card(title: String, icon: String, on_pressed: Callable) -> ChoiceCard:
	var card := ChoiceCard.new()
	_add_to(_buttons, card)
	card.setup(title, icon)
	card.pressed.connect(on_pressed)
	return card


## A plain button under the content. primary marks the one main action.
func _add_button(text: String, on_pressed: Callable, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(200, 44)
	b.pressed.connect(on_pressed)
	_add_to(_buttons, b)
	if primary:
		HarborHUD.style_primary(b)
	return b


## The way out that should not call for attention.
func _add_quiet(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 34
	b.pressed.connect(on_pressed)
	_add_to(_footer, b)
	HarborMenu.quiet(b)
	return b

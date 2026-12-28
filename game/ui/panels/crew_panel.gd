class_name CrewPanel
extends HudPanel
## Crew office wall (#229): coastal painted boards framed in harbor wood,
## shared dark timber tab strip & footer, and pinned paper ID cards with
## colorblind-safe role-colored headers and distinct role icons.

const ROLE_COLORS := {
	"skipper": Color("#225A6D"),
	"deckhand": Color("#2C6B57"),
	"mechanic": Color("#4A5E78"),
	"cook": Color("#9C4532"),
	"clerk": Color("#6C4D7A"),
	"processor": Color("#8A5828"),
}
const ROLE_ICONS := {
	"skipper": "compass",
	"deckhand": "harbor",
	"mechanic": "wrench",
	"cook": "galley",
	"clerk": "book",
	"processor": "crate",
}
const PORTRAIT_BG := {
	"skipper": Color("#D5E6EC"),
	"deckhand": Color("#D6E8DF"),
	"mechanic": Color("#DCE3EC"),
	"cook": Color("#F0DCD6"),
	"clerk": Color("#E4DCEB"),
	"processor": Color("#EFE2D2"),
}
const TRAIT_SHORT := {
	"early_riser": "Clashes with Night Owl",
	"night_watch": "Stronger after dusk",
	"storyteller": "Lifts morale at sea",
	"seasick": "Struggles in rough water",
	"iron_stomach": "Tires slower at sea",
	"steady_hand": "Steady skill boost",
	"sharp_eye": "Finds extra fish",
	"salt_blood": "Rests faster ashore",
	"fast_hands": "Packs crates briskly",
	"grumpy": "Clashes with Stubborn",
	"cheerful": "Keeps spirits high",
	"thrifty": "Slightly lower wage",
	"spendthrift": "Higher daily wage",
	"lucky_charm": "Calmer sea crossings",
	"weather_wise": "Reads cloud bands",
	"stubborn": "Clashes with Grumpy",
}

## New crew cards made at once. The rest follow one a frame, and until then the
## old card (or a gap as high) stays, so a big crew does not stop the game (#287).
const CARDS_AT_ONCE := 2
## Room kept for a card that is still to come, until one has been measured.
const CARD_HEIGHT := 126.0

var _tab: String = "roster" # "roster" | "hire" | "train"
## Cards on screen by key. A rebuild leaves a card alone while its facts are the same.
var _cards: Dictionary = {}
var _used_cards: Dictionary = {}
var _price_sig: String = ""
var _tabs_sig: String = ""
var _footer_sig: String = ""
var _card_height: float = CARD_HEIGHT
## Crew cards still to come: [card key, facts, make].
var _waiting: Array[Array] = []
## Width of a station picker with all its stations, by the list of stations.
var _picker_widths: Dictionary = {}


## A station list that fills itself when it opens. Eleven menu entries on every
## card were half the cost of showing it (#287).
class StationPicker extends OptionButton:
	var choices: Array[Array] = []
	var chosen: int = 0
	var filled: bool = false
	var width_key: String = ""

	func setup(p_choices: Array[Array], p_chosen: int) -> void:
		choices = p_choices
		chosen = p_chosen
		add_item(str(choices[chosen][1]))
		select(0)

	func _pressed() -> void: # runs before the list shows
		fill()

	func fill() -> void:
		if filled:
			return
		filled = true
		clear()
		for i in choices.size():
			add_item(str(choices[i][1]), i)
		select(chosen)


func _init() -> void:
	panel_id = "staff"


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	super.setup(p_hud, p_sim)
	use_object_shell("painted_boards", "painted_boards", {
		"title_dark": true,
		"frame_pad": 10.0,
		"body_pad_x": 10.0,
		"body_pad_y": 8.0,
		"footer_flush": true,
	})


func get_title() -> String:
	return "Crew"


func get_tab() -> String:
	return _tab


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
	for node in content.find_children("CandidateCard_*", "Control", true, false):
		var ctrl := node as Control
		if ctrl != null and str(ctrl.get_meta("candidate_role", "")) == role:
			if scroll_box != null:
				scroll_box.ensure_control_visible(ctrl)
			QuestJump.pulse_node(ctrl)
			return


## Only what the open tab shows. Money is not in it: it decides which buttons
## work, and _sync_prices() sees to those without a rebuild.
func _state_signature() -> String:
	if sim == null:
		return ""
	var crew := sim.crew
	var parts := PackedStringArray([
		sim.view_harbor().id, _tab, _look_sig(), str(crew.hired_staff),
		str(crew.training_sessions), str(crew.pending_perks),
	])
	match _tab:
		"hire":
			parts.append_array([
				str(crew.hiring_pool), str(crew.days_until_refresh), str(sim.get_available_staff()),
				"1" if sim.town != null and sim.town.is_open("boat_club") else "0",
			])
		"train":
			parts.append("1" if sim.layout.has_building("training_shed") else "0")
		_:
			parts.append(str(_station_choices()))
			for m in sim.hired_staff:
				parts.append(crew.assignment_label(str(m.get("assignment", ""))))
	if visible and hud != null and not hud._recent_crew_level_ups.is_empty():
		parts.append("lu:%s" % str(hud._recent_crew_level_ups))
	return "|".join(parts)


func _look_sig() -> String:
	return "%d %s" % [1 if panel_colorblind() else 0, panel_locale()]


func invalidate_cache() -> void:
	super.invalidate_cache()
	for card: Control in _cards.values():
		card.set_meta("card_facts", "stale") # the next build makes every card again
	_price_sig = ""
	_tabs_sig = ""
	_footer_sig = ""


func refresh_if_dirty() -> void:
	super.refresh_if_dirty()
	if is_open() and sim != null:
		_sync_prices()


func _build(_box: VBoxContainer) -> void:
	_waiting.clear()
	_build_tabs()
	content.add_theme_constant_override("separation", 6)
	match _tab:
		"hire":
			_build_hiring_tab()
		"train":
			_build_training_tab()
		_:
			_build_roster_tab()
	_build_footer_bar()
	_drop_unused_cards()
	_price_sig = ""
	_sync_prices()


# --- Cards that outlive a rebuild ---

func _clear_content() -> void:
	_used_cards.clear()
	for c in content.get_children():
		if _cards.get(str(c.get_meta("card_key", ""))) != c:
			content.remove_child(c)
			c.queue_free()


## Puts the card `key` last in `parent`: the one already there when `facts` are
## the same, else a new one from `make`.
func _place_card(parent: Node, key: String, facts: String, make: Callable, force_new: bool = false) -> Control:
	var card := _cards.get(key) as Control
	if not force_new and _is_card_current(parent, key, facts):
		parent.move_child(card, -1)
	else:
		if card != null:
			_free_card(card)
		card = make.call() as Control
		card.set_meta("card_key", key)
		card.set_meta("card_facts", facts)
		parent.add_child(card)
		_cards[key] = card
	_used_cards[key] = true
	return card


func _is_card_current(parent: Node, key: String, facts: String) -> bool:
	var card := _cards.get(key) as Control
	return card != null and card.get_parent() == parent and str(card.get_meta("card_facts")) == facts


## Keeps the old card of a member where the new one will go, or a gap as high.
func _hold_place(key: String) -> void:
	var card := _cards.get(key) as Control
	if card != null and card.get_parent() == content:
		card.set_meta("card_facts", "stale")
		content.move_child(card, -1)
		_used_cards[key] = true
		return
	_place_card(content, key, "stale", func() -> Control:
		var gap := Control.new()
		gap.custom_minimum_size.y = _card_height
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return gap
	, true)


func _process(_delta: float) -> void:
	if not _waiting.is_empty():
		_make_waiting_card()


func _make_waiting_card() -> void:
	var next: Array = _waiting.pop_front()
	var key := str(next[0])
	var old := _cards.get(key) as Control
	if old == null or old.get_parent() != content:
		return
	var at := old.get_index()
	var focus_at := _focus_index()
	var card := _place_card(content, key, str(next[1]), next[2] as Callable)
	content.move_child(card, at)
	_note_picker_width(card)
	_restore_focus(focus_at)
	var first := content.find_child("CrewCard_*", false, false) as Control
	if first != null:
		_card_height = maxf(CARD_HEIGHT, first.size.y)


func _drop_unused_cards() -> void:
	for key: String in _cards.keys():
		if not _used_cards.has(key):
			_free_card(_cards[key] as Control)
			_cards.erase(key)


func _free_card(card: Control) -> void:
	if card.get_parent() != null:
		card.get_parent().remove_child(card)
	card.queue_free()


## Turns Hire and course buttons on or off for the money in hand.
func _sync_prices() -> void:
	if _tab == "roster":
		return
	var guide := hud.guide if hud != null else null
	var sig := "%.2f %s" % [sim.money, guide.step_id() if guide != null and guide.is_locked() else ""]
	if sig == _price_sig:
		return
	_price_sig = sig
	var at := _focus_index()
	for node in content.find_children("*", "Button", true, false):
		var btn := node as Button
		if not btn.has_meta("cost"):
			continue
		var cost := float(btn.get_meta("cost"))
		btn.disabled = sim.money < cost
		if not btn.has_meta("candidate"):
			continue
		if guide != null and not guide.allows_hire_candidate(str(btn.get_meta("candidate"))):
			btn.disabled = true
			btn.tooltip_text = "Gunnar recommends hiring Mira Solis first."
		else:
			btn.tooltip_text = Loc.f("Need $%d.", int(cost)) if btn.disabled else Loc.f("Hire %s", str(btn.get_meta("candidate_name")))
	_restore_focus(at)


func _clear_slot(slot: VBoxContainer) -> void:
	if slot == null:
		return
	for c in slot.get_children():
		slot.remove_child(c)
		c.queue_free()


func _build_tabs() -> void:
	var sig := "%s %d %s" % [_tab, sim.hired_staff.size(), panel_locale()]
	if sig == _tabs_sig:
		return
	_tabs_sig = sig
	_clear_slot(top_slot)
	var host: VBoxContainer = top_slot if top_slot != null else content
	var tabs := [
		["roster", Loc.f("Roster (%d)", sim.hired_staff.size())],
		["hire", "Hiring"],
		["train", "Training"],
	]
	host.add_child(HarborKit.make_tab_strip(tabs, _tab, func(tid: String) -> void:
		_tab = tid
		_tabs_sig = "" # a second press must not leave the open tab unpressed
		refresh()
	, "CrewTab"))


func _build_footer_bar() -> void:
	var host: VBoxContainer = bottom_slot if bottom_slot != null else content
	if bottom_slot != null:
		bottom_slot.visible = true
	var free_count := 0
	for m in sim.hired_staff:
		if not sim.crew.is_busy(str(m["id"])):
			free_count += 1
	var pending_count := sim.crew.pending_perks.size()
	var sig := "%s %d %d %d %.2f %s" % [
		_tab, free_count, pending_count, sim.crew.training_sessions.size(), sim.get_daily_wages(), panel_locale(),
	]
	if sig == _footer_sig:
		return
	_footer_sig = sig
	_clear_slot(bottom_slot)

	var bar := PanelContainer.new()
	bar.name = "CrewFooterBar"
	var sb := get_cached_style("footer_bar", func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = HarborKit.TIMBER_BAR
		s.border_width_top = 2
		s.border_color = Color("#2C190C")
		s.content_margin_left = 12.0
		s.content_margin_right = 12.0
		s.content_margin_top = 7.0
		s.content_margin_bottom = 8.0
		return s
	)
	bar.add_theme_stylebox_override("panel", sb)
	host.add_child(bar)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(col)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)

	var left_hb := HBoxContainer.new()
	left_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_hb.add_theme_constant_override("separation", 5)
	left_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(left_hb)

	var left_icon := "lock"
	var left_tint := HarborKit.CHALK_CREAM
	var left_text := "Second trait, shown after one trip"
	if _tab == "roster":
		if pending_count > 0:
			left_icon = "perk"
			left_tint = HarborKit.CHALK_GOLD
			left_text = Loc.f("%d perk ready", pending_count)
		else:
			left_icon = "staff"
			left_text = "Assign stations or sail with Fleet"
	elif _tab == "train":
		left_icon = "train"
		var active_sessions := sim.crew.training_sessions.size()
		left_text = Loc.f("%d in training", active_sessions) if active_sessions > 0 else "Free crew earn XP ashore"

	var ic := HudPanel.make_icon_rect(left_icon, left_tint, 13.0)
	left_hb.add_child(ic)

	var left_lbl := _label(left_hb, left_text, 12, true, left_tint, true)
	left_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var right_lbl := _label(row, Loc.f("%d idle, wages $%.0f a day", [free_count, sim.get_daily_wages()]), 12, true, HarborKit.CHALK_CREAM)
	right_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	if pending_count > 0 and _tab != "roster":
		var perk_row := HBoxContainer.new()
		perk_row.add_theme_constant_override("separation", 5)
		perk_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(perk_row)
		var pic := TextureRect.new()
		pic.texture = HudIcons.get_icon("perk", HarborKit.CHALK_GOLD)
		pic.custom_minimum_size = Vector2(12, 12)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		perk_row.add_child(pic)
		_label(perk_row, Loc.f("%d perk ready", pending_count), 12, true, HarborKit.CHALK_GOLD)


# --- Tab 1: Roster ---

func _build_roster_tab() -> void:
	if sim.hired_staff.is_empty():
		var pinned := HarborKit.make_pinned_paper(Color(0.95, 0.92, 0.85), 14.0, 12.0)
		var root_node := pinned["root"] as Control
		root_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content.add_child(root_node)
		var col := pinned["body"] as VBoxContainer
		col.add_theme_constant_override("separation", 6)
		_label(col, "No crew aboard yet", 16, true, HarborKit.INK_DARK)
		_label(col, "A skipper is a good first hire.", 13, false, HarborKit.INK_MUTED_DARK, true)
		var go := Button.new()
		go.text = "Browse Hiring Board"
		go.theme_type_variation = &"HarborButton"
		go.custom_minimum_size = Vector2(0, 32)
		go.pressed.connect(func() -> void:
			_tab = "hire"
			refresh()
		)
		col.add_child(go)
		return

	# Role-synergy callout strip when Mechanic or Cook are active.
	var mech := sim.crew.mechanic_effects()
	var cook := sim.crew.cook_effects()
	if bool(mech["has_mechanic"]) or bool(cook["has_cook"]):
		var strip := _wall_callout_panel()
		content.add_child(strip)
		var buff_row := HBoxContainer.new()
		buff_row.alignment = BoxContainer.ALIGNMENT_CENTER
		buff_row.add_theme_constant_override("separation", 12)
		buff_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.add_child(buff_row)
		if bool(mech["has_mechanic"]):
			var mb := _mini_stat_wrap("wrench", Loc.f("Repairs %d%%", int(round(float(mech["repair_cost_mult"]) * 100.0))), ROLE_COLORS["mechanic"])
			mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			buff_row.add_child(mb)
		if bool(mech["has_mechanic"]) and bool(cook["has_cook"]):
			var sep := VSeparator.new()
			sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
			buff_row.add_child(sep)
		if bool(cook["has_cook"]):
			var cb := _mini_stat_wrap("galley", Loc.f("Recovery +%d%%", int(round(float(cook["fatigue_recovery_mult"]) * 100.0))), _good_color())
			cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			buff_row.add_child(cb)

	var choices := _station_choices()
	var stations := str(choices)
	var made := 0
	for m in sim.hired_staff:
		var sid := str(m["id"])
		var facts := "|".join(PackedStringArray([
			_look_sig(), str(m), str(sim.crew.get_pending_perks_for(sid)),
			sim.crew.assignment_label(str(m.get("assignment", ""))), stations,
		]))
		var leveled := visible and hud != null and hud._recent_crew_level_ups.has(sid)
		var key := "member:" + sid
		var make := _member_card.bind(m, choices)
		if leveled or not _is_card_current(content, key, facts):
			made += 1
			if made > CARDS_AT_ONCE and not leveled:
				_hold_place(key)
				_waiting.append([key, facts, make])
				continue
		_note_picker_width(_place_card(content, key, facts, make, leveled))


## The first picker is a full one and tells the others how wide the list makes it.
func _note_picker_width(card: Control) -> void:
	var picker := card.find_child("AssignSelect_*", true, false) as StationPicker
	if picker != null and picker.filled and not _picker_widths.has(picker.width_key):
		_picker_widths[picker.width_key] = picker.get_combined_minimum_size().x


## Where a crew member can work: [assignment, name].
func _station_choices() -> Array[Array]:
	var choices: Array[Array] = [
		["", "Free"],
		["rest", "Resting"],
		["room:office", "Office"],
		["room:cold_store", "Cold Store"],
	]
	# Skarra always lists its smoker and net loft; a branch only what it built.
	if sim.is_home_view() or sim.layout.has_building("smoker"):
		choices.append(["room:smoker", "Smokehouse"])
	if sim.is_home_view():
		choices.append(["room:net_loft", "Net Loft"])
	for bid: String in ["boat_shed", "crew_mess", "sales_counter", "bait_station", "aquarium", "cannery"]:
		if sim.layout.has_building(bid):
			choices.append(["room:" + bid, bid.replace("_", " ").capitalize()])
	return choices


func _member_card(m: Dictionary, choices: Array[Array]) -> Control:
	var sid := str(m["id"])
	var role := str(m.get("role", "deckhand"))
	var rcol: Color = ROLE_COLORS.get(role, ROLE_COLORS["skipper"])
	var lv := int(m.get("level", 1))
	var xp_now := sim.crew.xp_in_level(sid)
	var xp_span := sim.crew.xp_span_for_level(lv)
	var morale := float(m.get("morale", 0.85))
	var fatigue := float(m.get("fatigue", 0.0))
	var assignment := sim.crew.get_assignment(sid)
	var pending := sim.crew.get_pending_perks_for(sid)
	var is_trainee := bool(m.get("is_trainee", false))
	var skill_pct := int(round(float(m.get("skill", 0.72)) * 100.0))

	var border_col := HarborKit.SELECT_YELLOW if not pending.is_empty() else Color("#8E806A")
	var id_card := _make_id_card(role, Loc.f("Skill %d%%", skill_pct), is_trainee, border_col, 10.0, 8.0)
	var root_ctrl := id_card["root"] as Control
	root_ctrl.name = "CrewCard_%s" % sid
	var hdr_right := id_card["header_right"] as HBoxContainer
	var wage_hdr := _label(hdr_right, Loc.f("$%.0f a day", float(m.get("daily_wage", 4.0))), 12, true, Color(1.0, 1.0, 1.0, 0.92))
	wage_hdr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr_right.move_child(wage_hdr, 0)

	var main_col := id_card["body"] as VBoxContainer
	main_col.add_theme_constant_override("separation", 8)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_col.add_child(top)

	# Real 3D clay-toy portrait with tucked Level badge.
	var portrait := _portrait_frame(m, 64, lv, role)
	portrait.name = "Portrait_" + sid
	top.add_child(portrait)
	var burst_lv := hud.consume_recent_crew_level_up(sid) if visible and hud != null else 0
	if burst_lv > 0 and hud != null and hud.get_motion() != null:
		hud.get_motion().play_level_up_burst.call_deferred(portrait, Loc.f("Lv.%d!", burst_lv))

	# Identity + XP + Morale/Fatigue meters.
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(body)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(head)
	var name_lbl := _label(head, str(m.get("name", sid)), 15, true, HarborKit.INK_DARK)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	if not pending.is_empty():
		var p_lv: int = pending[0]
		var pbtn := Button.new()
		pbtn.name = "PickPerk_%s_%d" % [sid, p_lv]
		pbtn.text = Loc.f("Lv.%d Perk", p_lv)
		pbtn.icon = HudIcons.get_icon("perk", HarborKit.INK_DARK)
		pbtn.add_theme_constant_override("icon_max_width", 13)
		pbtn.add_theme_font_override("font", HarborKit.font_heading())
		pbtn.add_theme_font_size_override("font_size", 12)
		_style_perk_btn(pbtn)
		pbtn.pressed.connect(func() -> void: hud.show_crew_perk_choice(sid, p_lv))
		head.add_child(pbtn)

	# Clean XP progress row.
	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 8)
	xp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(xp_row)
	var xp_bar := _thin_bar(float(xp_span if lv >= SimCrew.MAX_LEVEL else xp_now), float(maxi(1, xp_span)), rcol, 6.0)
	xp_bar.name = "XpBar_%s" % sid
	xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xp_row.add_child(xp_bar)
	_label(xp_row, "MAX" if lv >= SimCrew.MAX_LEVEL else Loc.f("%d/%d XP", [xp_now, xp_span]), 12, true, HarborKit.INK_MUTED_DARK)

	# Morale & Fatigue clean side-by-side compact meters (colorblind-aware).
	var meters := HBoxContainer.new()
	meters.add_theme_constant_override("separation", 12)
	meters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(meters)
	var morale_col := _good_color() if morale >= 0.65 else (_warn_color() if morale >= 0.4 else _bad_color())
	var fat_col := ROLE_COLORS["skipper"] if fatigue < 40.0 else (_warn_color() if fatigue < 70.0 else _bad_color())
	meters.add_child(_meter_pair("Morale", morale * 100.0, morale_col))
	meters.add_child(_meter_pair("Fatigue", fatigue, fat_col))

	# Footer: traits + active perks on left, station chip/dropdown on right.
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_col.add_child(foot)

	var tags := HFlowContainer.new()
	tags.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tags.add_theme_constant_override("h_separation", 4)
	tags.add_theme_constant_override("v_separation", 3)
	tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(tags)

	var all_traits := sim.crew.get_member_traits(m)
	var vis_traits := sim.crew.get_visible_traits(m)
	for tid in vis_traits:
		var tinfo := sim.crew.get_trait_info(tid)
		var kind := str(tinfo.get("kind", "neutral"))
		var tc := _good_color() if kind == "positive" else (_bad_color() if kind == "negative" else HarborKit.INK_MUTED_DARK)
		var chip := _soft_pill(str(tinfo.get("name", tid)), tc)
		chip.tooltip_text = str(tinfo.get("description", ""))
		tags.add_child(chip)
	if all_traits.size() > vis_traits.size():
		var hchip := _icon_pill("lock", "Hidden", HarborKit.INK_MUTED_DARK)
		hchip.tooltip_text = "Complete a voyage to reveal this trait."
		tags.add_child(hchip)
	for pid in sim.crew.member_perk_ids(m):
		var pinfo := sim.crew.get_perk_info(role, pid)
		var pchip := _icon_pill("perk", str(pinfo.get("name", pid)), Color("#7B4D0E"))
		pchip.tooltip_text = str(pinfo.get("description", ""))
		tags.add_child(pchip)

	if sim.crew.is_at_sea(sid) or sim.crew.is_training(sid):
		var st_col := ROLE_COLORS["skipper"] if sim.crew.is_at_sea(sid) else Color("#7B4D0E")
		foot.add_child(_icon_pill("boat" if sim.crew.is_at_sea(sid) else "train", sim.crew.assignment_label(assignment), st_col))
	else:
		var opt := StationPicker.new()
		opt.name = "AssignSelect_%s" % sid
		opt.width_key = panel_locale() + str(choices)
		opt.custom_minimum_size = Vector2(maxf(118.0, float(_picker_widths.get(opt.width_key, 0.0))), 26)
		opt.theme_type_variation = &"HarborButton"
		opt.add_theme_font_size_override("font_size", 12)
		_compact_button_padding(opt, 8.0, 2.0, 3.0)
		var sel_idx := 0
		for i in range(choices.size()):
			if str(choices[i][0]) == assignment:
				sel_idx = i
		opt.setup(choices, sel_idx)
		if not _picker_widths.has(opt.width_key):
			opt.fill()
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
				root_ctrl.set_meta("card_facts", "") # a new card shows the station they still have
			refresh()
		)
		foot.add_child(opt)
	return root_ctrl


# --- Tab 2: Hiring Board ---

func _build_hiring_tab() -> void:
	_build_wall_section_header("This week", Loc.f("New faces in %d days", maxi(1, sim.crew.days_until_refresh)))

	if sim.town != null and sim.town.is_open("boat_club"):
		var bc := _wall_callout_panel()
		content.add_child(bc)
		var bc_row := HBoxContainer.new()
		bc_row.add_theme_constant_override("separation", 6)
		bc_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bc.add_child(bc_row)
		var bc_ic := TextureRect.new()
		bc_ic.texture = HudIcons.get_icon("boat", _good_color())
		bc_ic.custom_minimum_size = Vector2(13, 13)
		bc_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bc_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		bc_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bc_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bc_row.add_child(bc_ic)
		_label(bc_row, "Boat Club: trainees cost less", 12, true, _good_color(), true)

	var board := sim.crew.get_hiring_board()
	if board.is_empty():
		_label(content, "You hired everyone this week.", 13, true, HarborKit.INK_DARK, true)
	else:
		_place_candidate_grid("WeeklyGrid", board)

	var sep_gap := Control.new()
	sep_gap.custom_minimum_size = Vector2(0, 2)
	sep_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(sep_gap)

	_build_wall_section_header("Specialists", "Stay until you hire them")
	var specialists := sim.get_available_staff()
	if specialists.is_empty():
		_label(content, "All hired.", 13, true, HarborKit.INK_DARK)
	else:
		_place_candidate_grid("SpecialistsGrid", specialists)


func _place_candidate_grid(grid_name: String, list: Array[Dictionary]) -> void:
	var grid := _place_card(content, grid_name, "", _make_candidate_grid.bind(grid_name))
	for cand in list:
		_place_card(grid, "candidate:" + str(cand["id"]), _look_sig() + str(cand), _candidate_card.bind(cand))
	if list.size() == 1:
		_place_card(grid, grid_name + ":filler", "", func() -> Control:
			var filler := Control.new()
			filler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			filler.mouse_filter = Control.MOUSE_FILTER_IGNORE
			return filler
		)


func _make_candidate_grid(grid_name: String) -> GridContainer:
	var grid := GridContainer.new()
	grid.name = grid_name
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return grid


func _candidate_card(cand: Dictionary) -> Control:
	var cid := str(cand["id"])
	var role := str(cand.get("role", "deckhand"))
	var cost := float(cand.get("hire_cost", 50.0))
	var is_trainee := bool(cand.get("is_trainee", false))
	var skill_pct := int(round(float(cand.get("skill", 0.7)) * 100.0))
	var lv := int(cand.get("level", 1))

	var id_card := _make_id_card(role, Loc.f("Skill %d%%", skill_pct), is_trainee, Color("#8E806A"), 7.0, 6.0)
	var root_ctrl := id_card["root"] as Control
	root_ctrl.name = "CandidateCard_%s" % cid
	root_ctrl.set_meta("candidate_role", role)
	root_ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_ctrl.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var body_vb := id_card["body"] as VBoxContainer
	body_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_vb.add_child(row)

	var portrait := _portrait_frame(cand, 56, lv if lv > 1 else 0, role)
	portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(portrait)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 1)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)

	var name_lbl := _label(info, str(cand.get("name", cid)), 14, true, HarborKit.INK_DARK)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var t_list: Array = cand.get("traits", [])
	if not t_list.is_empty():
		var tid := str(t_list[0])
		var tinfo := sim.crew.get_trait_info(tid)
		var full_desc := str(tinfo.get("description", ""))
		var short_desc := str(TRAIT_SHORT.get(tid, full_desc))

		var trait_row := HBoxContainer.new()
		trait_row.add_theme_constant_override("separation", 4)
		trait_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(trait_row)

		_label(trait_row, str(tinfo.get("name", tid)), 12, true, HarborKit.INK_DARK)

		if t_list.size() > 1:
			var lock_ic := TextureRect.new()
			lock_ic.texture = HudIcons.get_icon("lock", HarborKit.INK_DARK)
			lock_ic.custom_minimum_size = Vector2(12, 12)
			lock_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			lock_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			lock_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lock_ic.tooltip_text = "Second trait, shown after one trip."
			trait_row.add_child(lock_ic)

		if short_desc != "":
			var desc_lbl := _label(info, Loc.t(short_desc), 11, false, HarborKit.INK_MUTED_DARK, true)
			desc_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
			desc_lbl.tooltip_text = full_desc if full_desc != "" else short_desc

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.custom_minimum_size = Vector2(0, 2)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(spacer)

	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 4)
	bottom_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(bottom_row)

	var wage_lbl := _label(bottom_row, Loc.f("$%d a day", int(cand.get("daily_wage", 4))), 12, true, HarborKit.INK_DARK)
	wage_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wage_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	# STRICT RULE: every Hire_* button is the exact same neutral cream HarborButton (no orange!).
	var hire := Button.new()
	hire.name = "Hire_%s" % cid
	hire.text = Loc.f("Hire $%d", int(cost))
	hire.theme_type_variation = &"HarborButton"
	hire.set_meta("cost", cost) # _sync_prices() turns it on or off
	hire.set_meta("candidate", cid)
	hire.set_meta("candidate_name", str(cand["name"]))
	if cid == "mira_solis":
		hire.set_meta("guide_pick", true)
	hire.custom_minimum_size = Vector2(0, 26)
	hire.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hire.add_theme_font_size_override("font_size", 12)
	_compact_button_padding(hire, 8.0, 2.0, 3.0)
	hire.pressed.connect(func() -> void: _on_hire(cid, str(cand["name"])))
	bottom_row.add_child(hire)
	return root_ctrl


# --- Tab 3: Training Shed ---

func _build_training_tab() -> void:
	if not sim.layout.has_building("training_shed"):
		var pinned := HarborKit.make_pinned_paper(Color(0.95, 0.92, 0.85), 14.0, 12.0)
		var root_node := pinned["root"] as Control
		root_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content.add_child(root_node)
		var col := pinned["body"] as VBoxContainer
		col.add_theme_constant_override("separation", 6)
		_label(col, "Build a Training Shed first", 16, true, HarborKit.INK_DARK)
		_label(col, "Free crew earns XP there.", 13, false, HarborKit.INK_MUTED_DARK, true)
		var open_b := Button.new()
		open_b.text = "Open Harbor Board (H)"
		open_b.theme_type_variation = &"HarborButton"
		open_b.custom_minimum_size = Vector2(0, 32)
		open_b.pressed.connect(func() -> void: hud.open_panel("build"))
		col.add_child(open_b)
		return

	if not sim.crew.training_sessions.is_empty():
		_build_wall_section_header("In Progress", "")
		for ts in sim.crew.training_sessions:
			var m := sim.crew.get_member(str(ts.get("staff_id", "")))
			var role := str(m.get("role", "deckhand"))
			var days_left := int(ts.get("days_left", 1))
			var id_card := _make_id_card(role, Loc.f("%dd left", days_left), false, Color("#8E806A"), 10.0, 8.0)
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 10)
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			(id_card["body"] as VBoxContainer).add_child(h)
			h.add_child(_portrait_frame(m, 44, int(m.get("level", 1)), role))
			var info := VBoxContainer.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			info.add_theme_constant_override("separation", 2)
			info.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(info)
			_label(info, str(m.get("name", ts["staff_id"])), 14, true, HarborKit.INK_DARK)
			_label(info, str(ts.get("course_label", "")), 12, false, HarborKit.INK_MUTED_DARK)
			content.add_child(id_card["root"] as Control)

	_build_wall_section_header("Enroll Free Crew", "")
	var any_free := false
	for m in sim.hired_staff:
		var sid := str(m["id"])
		if sim.crew.is_busy(sid):
			continue
		any_free = true
		var role := str(m.get("role", "deckhand"))
		var lv := int(m.get("level", 1))
		var skill_pct := int(round(float(m.get("skill", 0.72)) * 100.0))
		var id_card := _make_id_card(role, Loc.f("Skill %d%%", skill_pct), bool(m.get("is_trainee", false)), Color("#8E806A"), 10.0, 8.0)
		var col := id_card["body"] as VBoxContainer
		col.add_theme_constant_override("separation", 8)

		var hdr := HBoxContainer.new()
		hdr.add_theme_constant_override("separation", 10)
		hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(hdr)
		hdr.add_child(_portrait_frame(m, 44, lv, role))
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info.add_theme_constant_override("separation", 2)
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr.add_child(info)
		_label(info, str(m["name"]), 14, true, HarborKit.INK_DARK)
		var xp_now := sim.crew.xp_in_level(sid)
		var xp_span := sim.crew.xp_span_for_level(lv)
		_label(info, "MAX" if lv >= SimCrew.MAX_LEVEL else Loc.f("%d/%d XP", [xp_now, xp_span]), 12, false, HarborKit.INK_MUTED_DARK)

		var btns := HBoxContainer.new()
		btns.add_theme_constant_override("separation", 6)
		btns.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(btns)
		for cid in ["drill", "course", "master"]:
			var course: Dictionary = SimCrew.TRAINING_COURSES[cid]
			var cost := float(course["cost"])
			var b := Button.new()
			b.name = "Train_%s_%s" % [sid, cid]
			b.text = Loc.f("%s\n$%d  +%d XP", [str(course["label"]).replace(" ", " "), int(cost), int(course["xp"])])
			b.tooltip_text = Loc.f("%d days", int(course["days"]))
			b.theme_type_variation = &"HarborButton"
			b.add_theme_font_size_override("font_size", 12)
			_compact_button_padding(b, 6.0, 4.0, 5.0)
			b.set_meta("cost", cost)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.pressed.connect(func() -> void:
				var r := sim.crew.start_training(sid, cid)
				hud.show_toast((Loc.f("%s started %s", [m["name"], course["label"]])) if bool(r.get("ok", false)) else str(r.get("reason", "")))
				refresh()
			)
			btns.add_child(b)
		content.add_child(id_card["root"] as Control)
	if not any_free:
		_label(content, "Everyone is busy.", 13, true, HarborKit.INK_DARK)


func _on_hire(staff_id: String, staff_name: String) -> void:
	var r := sim.hire_staff(staff_id)
	hud.show_toast((Loc.f("Hired %s", staff_name)) if bool(r.get("ok", false)) else str(r.get("reason", "Cannot hire")))


# --- Pinned ID card & visual helpers ---

func _build_wall_section_header(left_text: String, right_text: String) -> void:
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(hdr)

	var title := Label.new()
	title.text = left_text
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", HarborKit.font_alfa())
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", HarborKit.INK_DARK)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(title)

	if right_text != "":
		var sub := _label(hdr, right_text, 12, true, HarborKit.INK_DARK)
		sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _make_id_card(role: String, right_badge: String, is_trainee: bool, border_col: Color, pad_x: float, pad_y: float) -> Dictionary:
	var rcol: Color = ROLE_COLORS.get(role, ROLE_COLORS["skipper"])
	var icon_name: String = str(ROLE_ICONS.get(role, "staff"))

	var root_m := MarginContainer.new()
	root_m.add_theme_constant_override("margin_top", 6)
	root_m.add_theme_constant_override("margin_bottom", 1)
	root_m.add_theme_constant_override("margin_left", 1)
	root_m.add_theme_constant_override("margin_right", 1)
	root_m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_m.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var shadow_wrap := PanelContainer.new()
	shadow_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shadow_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shadow_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := get_cached_style("id_shadow", func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0, 0, 0, 0)
		s.shadow_color = Color(0.08, 0.07, 0.05, 0.28)
		s.shadow_size = 5
		s.shadow_offset = Vector2(1, 3)
		s.set_corner_radius_all(6)
		return s
	)
	shadow_wrap.add_theme_stylebox_override("panel", sh)
	root_m.add_child(shadow_wrap)

	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_PASS
	var fsb := get_cached_style("id_frame|" + border_col.to_html(true), func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = HarborKit.PAPER_BG
		s.border_color = border_col
		s.set_border_width_all(1)
		s.border_width_bottom = 2
		s.set_corner_radius_all(6)
		s.content_margin_left = 0.0
		s.content_margin_right = 0.0
		s.content_margin_top = 0.0
		s.content_margin_bottom = 0.0
		s.anti_aliasing_size = 1.0
		return s
	)
	frame.add_theme_stylebox_override("panel", fsb)
	shadow_wrap.add_child(frame)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 0)
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(stack)

	# Role-colored header band (WCAG >= 5.99:1 white on every role color)
	var header := PanelContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hsb := get_cached_style("id_hdr|" + rcol.to_html(true), func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = rcol
		s.corner_radius_top_left = 5
		s.corner_radius_top_right = 5
		s.content_margin_left = 8.0
		s.content_margin_right = 8.0
		s.content_margin_top = 3.0
		s.content_margin_bottom = 3.0
		return s
	)
	header.add_theme_stylebox_override("panel", hsb)
	stack.add_child(header)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 5)
	hrow.alignment = BoxContainer.ALIGNMENT_CENTER
	hrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(hrow)

	var ric := HudPanel.make_icon_rect(icon_name, Color.WHITE, 14.0)
	hrow.add_child(ric)

	_label(hrow, role.capitalize(), 12, true, Color.WHITE)

	if is_trainee:
		var tpill := PanelContainer.new()
		tpill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tsb := get_cached_style("trainee_pill", func() -> StyleBox:
			var s := StyleBoxFlat.new()
			s.bg_color = Color(0.0, 0.0, 0.0, 0.28)
			s.set_corner_radius_all(3)
			s.content_margin_left = 4.0
			s.content_margin_right = 4.0
			s.content_margin_top = 0.0
			s.content_margin_bottom = 1.0
			return s
		)
		tpill.add_theme_stylebox_override("panel", tsb)
		_label(tpill, "Trainee", 10, true, Color.WHITE)
		hrow.add_child(tpill)

	var hspacer := Control.new()
	hspacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hspacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hrow.add_child(hspacer)

	var hdr_right := HBoxContainer.new()
	hdr_right.add_theme_constant_override("separation", 8)
	hdr_right.alignment = BoxContainer.ALIGNMENT_END
	hdr_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hrow.add_child(hdr_right)
	if right_badge != "":
		_label(hdr_right, right_badge, 12, true, Color.WHITE)

	# Cream paper card body
	var body_m := MarginContainer.new()
	body_m.add_theme_constant_override("margin_left", int(pad_x))
	body_m.add_theme_constant_override("margin_right", int(pad_x))
	body_m.add_theme_constant_override("margin_top", int(pad_y))
	body_m.add_theme_constant_override("margin_bottom", int(pad_y))
	body_m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(body_m)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_m.add_child(body)

	# Centered 3D pushpin overlapping the top edge of the card
	var pin_layer := Control.new()
	pin_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pin_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pin := HarborKit.make_pin(Color(0.95, 0.92, 0.85), 16.0)
	pin.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pin.offset_left = -8.0
	pin.offset_top = -8.0
	pin.offset_right = 8.0
	pin.offset_bottom = 8.0
	pin_layer.add_child(pin)
	shadow_wrap.add_child(pin_layer)

	return {
		"root": root_m,
		"frame": frame,
		"header": header,
		"header_right": hdr_right,
		"body": body,
		"pin": pin,
	}


func _wall_callout_panel() -> PanelContainer:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := get_cached_style("wall_callout", func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = HarborKit.PAPER_BG
		s.border_color = Color("#8E806A")
		s.set_border_width_all(1)
		s.border_width_bottom = 2
		s.set_corner_radius_all(6)
		s.content_margin_left = 10.0
		s.content_margin_right = 10.0
		s.content_margin_top = 5.0
		s.content_margin_bottom = 5.0
		return s
	)
	pc.add_theme_stylebox_override("panel", sb)
	return pc


func _portrait_frame(m: Dictionary, px: int, level: int, role: String) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(px, px + (6 if level > 0 else 0))
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var frame := PanelContainer.new()
	frame.size = Vector2(px, px)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg: Color = PORTRAIT_BG.get(role, Color("#E5E1D8"))
	var rcol: Color = ROLE_COLORS.get(role, ROLE_COLORS["skipper"])
	var sb := get_cached_style("portrait|" + role, func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = bg
		s.border_color = Color(rcol.r, rcol.g, rcol.b, 0.45)
		s.set_border_width_all(1)
		s.set_corner_radius_all(5)
		s.content_margin_left = 2.0
		s.content_margin_right = 2.0
		s.content_margin_top = 2.0
		s.content_margin_bottom = 0.0
		return s
	)
	frame.add_theme_stylebox_override("panel", sb)
	frame.clip_contents = true
	holder.add_child(frame)

	var tex := sim.crew.portrait_texture(m)
	var tr: TextureRect
	if tex != null:
		tr = TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		tr = HudPanel.make_icon_rect("staff", rcol, float(px))
		tr.custom_minimum_size = Vector2.ZERO
	frame.add_child(tr)

	if level > 0:
		var lv_pill := PanelContainer.new()
		lv_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lsb := get_cached_style("lv_pill|" + role, func() -> StyleBox:
			var s := StyleBoxFlat.new()
			s.bg_color = rcol
			s.border_color = HarborKit.PAPER_BG
			s.set_border_width_all(1)
			s.set_corner_radius_all(5)
			s.content_margin_left = 5.0
			s.content_margin_right = 5.0
			s.content_margin_top = 0.0
			s.content_margin_bottom = 1.0
			return s
		)
		lv_pill.add_theme_stylebox_override("panel", lsb)
		lv_pill.position = Vector2(px * 0.5 - 16, px - 9)
		_label(lv_pill, Loc.f("Lv.%d", level), 11, true, Color.WHITE)
		holder.add_child(lv_pill)
	return holder


func _meter_pair(title: String, val: float, color: Color) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var t := _label(top, title, 12, false, HarborKit.INK_MUTED_DARK)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(top, "%d%%" % int(round(val)), 12, true, color)
	v.add_child(_thin_bar(val, 100.0, color, 5.0))
	return v


func _thin_bar(val: float, max_val: float, fill_col: Color, height: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = max_val
	bar.value = clampf(val, 0.0, max_val)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, height)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := get_cached_style("bar_bg", func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = Color("#DDD3BE")
		s.set_corner_radius_all(3)
		return s
	)
	var fg := get_cached_style("bar_fg|" + fill_col.to_html(true), func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = fill_col
		s.set_corner_radius_all(3)
		return s
	)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar


func _mini_stat(parent: Node, icon_name: String, text: String, color: Color) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(h)
	h.add_child(HudPanel.make_icon_rect(icon_name, color, 13.0))
	_label(h, text, 12, true, color)


func _mini_stat_wrap(icon_name: String, text: String, color: Color) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 4)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mini_stat(h, icon_name, text, color)
	return h


func _soft_pill(text: String, color: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := get_cached_style("soft_pill|" + color.to_html(true), func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(color.r, color.g, color.b, 0.11)
		s.border_color = Color(color.r, color.g, color.b, 0.30)
		s.set_border_width_all(1)
		s.set_corner_radius_all(4)
		s.content_margin_left = 5.0
		s.content_margin_right = 5.0
		s.content_margin_top = 1.0
		s.content_margin_bottom = 1.0
		return s
	)
	pc.add_theme_stylebox_override("panel", sb)
	_label(pc, text, 11, true, color)
	return pc


func _icon_pill(icon_name: String, text: String, color: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := get_cached_style("icon_pill|" + color.to_html(true), func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(color.r, color.g, color.b, 0.11)
		s.border_color = Color(color.r, color.g, color.b, 0.28)
		s.set_border_width_all(1)
		s.set_corner_radius_all(4)
		s.content_margin_left = 5.0
		s.content_margin_right = 5.0
		s.content_margin_top = 1.0
		s.content_margin_bottom = 1.0
		return s
	)
	pc.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(h)
	h.add_child(HudPanel.make_icon_rect(icon_name, color, 11.0))
	_label(h, text, 11, true, color)
	return pc


func _style_perk_btn(btn: Button) -> void:
	var normal := get_cached_style("perk_normal", func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = HarborKit.SELECT_YELLOW
		s.border_color = HarborKit.INK_DARK
		s.set_border_width_all(1)
		s.border_width_bottom = 3
		s.set_corner_radius_all(6)
		s.content_margin_left = 8.0
		s.content_margin_right = 8.0
		s.content_margin_top = 3.0
		s.content_margin_bottom = 4.0
		return s
	) as StyleBoxFlat
	var hover := get_cached_style("perk_hover", func() -> StyleBox:
		var s := normal.duplicate() as StyleBoxFlat
		s.bg_color = Color("#F7D46E")
		return s
	)
	var pressed := get_cached_style("perk_pressed", func() -> StyleBox:
		var s := normal.duplicate() as StyleBoxFlat
		s.bg_color = Color("#DFB13B")
		s.border_width_bottom = 1
		s.content_margin_top = 5.0
		s.content_margin_bottom = 2.0
		return s
	)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("hover_pressed", pressed)
	btn.add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))
	for st: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(st, HarborKit.INK_DARK)


func _compact_button_padding(btn: Button, pad_x: float, pad_top: float, pad_bottom: float) -> void:
	apply_compact_button_padding(btn, pad_x, pad_top, pad_bottom)


func _is_colorblind() -> bool:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return false
	var settings := tree.root.get_node_or_null("Settings")
	return settings != null and bool(settings.call("get_value", "assists/colorblind_cues"))


func _good_color() -> Color:
	return Color("#1B5A96") if _is_colorblind() else HarborKit.SAFE_GREEN


func _warn_color() -> Color:
	return Color("#8A5828")


func _bad_color() -> Color:
	return Color("#B85A00") if _is_colorblind() else HarborKit.WARN_RED


func _label(parent: Node, text: String, font_sz: int, heading: bool, color: Color = HarborKit.INK_DARK, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", HarborKit.font_heading() if heading else HarborKit.font_body())
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

class_name HarborHUD
extends Control
## Polished Harbor Hook HUD using responsive MarginContainer/BoxContainer layout
## (zero overlap at any viewport size):
## - Top-left: Brand + Money + Reputation + Know-how
## - Top-right: Date + Pause/1x/2x/3x/+1d + Save/Load + Day/Night
## - Left: Harbor Goals checklist
## - Right: Stacked live cards (Active Trip, Harbor, Cold Store & Stock, Market & Buyers, Angler)
## - Bottom-center: Main Harbor Toolbar + compact camera controls
## - Center overlays: management panels (ui/panels/*), event modal (ui/hud_modal.gd), toast
## - Left drawer: management panels, including the Harbor Board ("build")
##
## The HUD owns the bars, cards, toasts and panel routing; each management
## panel is its own HudPanel script.

## mode: "pier", "boat" or "trip" (today's sea day on an owner-skippered trip)
signal go_fishing_requested(mode: String)
signal festival_fishing_requested
signal day_night_toggled
signal rotate_requested(dir: int)
signal zoom_requested(dir: int)
## Mouse path for the camera bookmarks (keys 1-3 do the same).
signal bookmark_requested(bookmark_name: String)
## A harbor tier finished construction (emitted by the sim signal, never on load).
signal tier_reveal_requested(tier_info: Dictionary)
## Player chose New Game+ after Ending C (M15 #88).
signal new_game_plus_requested
## The player wants to look at another harbor (M16 #91).
signal sail_requested(harbor_id: String)
## The player leaves for the main menu; saving is already done or declined (M19 #136).
signal main_menu_requested
## Photo mode, from the harbor menu (#110).
signal photo_requested
## A modal opened over the harbor, or the last one closed (M20 #164).
signal modal_open_changed(open: bool)
## The quest-complete card is on screen, not just due.
signal quest_celebrated(quest: Dictionary)
## A save was loaded from inside the harbor.
signal harbor_loaded
## The player put on another look in the pause menu (#303).
signal owner_look_changed
## Walk the harbor, or go back to the view from above (#306).
signal walk_toggled
## Walk to a person ("npc:<id>") or a thing ("find:<quest>:<objective>") and use it.
signal walk_requested(id: String)
## Somebody asked for a panel whose place is not known yet.
signal place_hinted(place_id: String)

const ACCENT_ORANGE := HarborKit.ORANGE_MAIN
const ACCENT_ORANGE_HOVER := Color(0.643, 0.212, 0.047) # pressed, and orange text that must stand out more
const INK_MUTED := Color(0.337, 0.408, 0.424, 1.0)
const GOOD_GREEN := Color(0.184, 0.561, 0.384, 1.0)
const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
## Set-piece ids from data/plots.json -> player-facing names.
const TIER_PIECE_NAMES: Dictionary = {
	"quay_wall": "Quay wall",
	"berth_2": "Berth 2",
	"crane": "Crane",
	"breakwater": "Breakwater",
	"berth_3": "Berth 3",
	"ferry_pier": "Ferry pier",
	"berth_4": "Berth 4",
	"big_crane": "Big crane",
}
## How long the harbor moves after +1d on a stopped clock, so the day's boats
## and crew get to where the new day puts them.
const STEP_BEAT := 2.0
const BUTTON_STATES: Array[String] = ["normal", "hover", "pressed", "hover_pressed"]
const DRAWER_LEFT := 14.0
const DRAWER_TOP := 72.0
## Keep the drawer above the bottom dock so the main navigation stays usable.
const DRAWER_BOTTOM := 84.0
const DRAWER_WIDTH := 568.0
const DRAWER_SLIDE := 18.0
const DRAWER_IN_TIME := 0.16
const DRAWER_OUT_TIME := 0.12

## Real seconds from midnight to midnight at 1x; 2x and 3x divide it.
const DAY_SECONDS := 300.0
const WARMUP_FRAME_GAP := 4

var sim: HarborSim
var _speed_level: int = 0 # 0=paused, 1=1x, 2=2x, 3=3x
var _last_play_speed: int = 1
var _step_beat: float = 0.0
## The clock's speed when the modal on screen opened.
var _resume_speed: int = 0
var _modal_up: bool = false
## Modals waiting for a quiet moment, oldest first.
var _modal_queue: Array[Callable] = []
var _goals_shown_for: int = -1 # season the goal choice popped up in
var _saved_state: int = 0 # fingerprint of the last save; 0 = never saved
var _active_panel: String = ""

var _money_lbl: Label
var _rep_lbl: Label
var _kh_lbl: Label
var _level_lbl: Label
var _angler_card_lbl: Label
var _perk_badge: PanelContainer
var _perk_badge_lbl: Label
var _date_lbl: Label
var _harbor_chip: Button
var _walk_btn: Button
var _view_btns: Dictionary = {} # bookmark name -> Button
var _view_names: Dictionary = {}
var _step_btn: Button
var _weather_icon: TextureRect
var _day_night_btn: Button
var _pause_btn: Button
var _speed_cycle_btn: Button
var _speed_btns: Array[Button] = []
var _trip_card_lbl: Label
var _harbor_card_lbl: Label
var _stock_card_lbl: Label
var _market_card_lbl: Label
var _trip_box: VBoxContainer
var _harbor_box: VBoxContainer
var _stock_box: VBoxContainer
var _market_box: VBoxContainer
var _angler_box: VBoxContainer
var _goals_lbl: Label
var _goals_box: VBoxContainer
var _tracker_card_lbl: Label
var _tracker_box: VBoxContainer
var _dialogue_box: DialogueBox
var _cutscene_player: CutscenePlayer
var talk_stager: Callable = Callable() # dialogue id -> {cast, view} to show, set by HarborWalk
## The harbor the player was in when a story scene took them to Skarra.
var _story_from: String = ""
var _banner_panel: PanelContainer
var _banner_icon: TextureRect
var _banner_title: Label
var _banner_body: Label
var _banner_timer: float = 0.0
var _last_auction_cue: Dictionary = {}
var _pending_unlocks: Array[Dictionary] = []
var _toast_wrap: HBoxContainer
var _stats_panel: PanelContainer
var _time_panel: PanelContainer
var _banner_wrap: HBoxContainer
var _level_burst_pending: bool = false
var _clock_lbl: Label
var _clock_icon: TextureRect
var _cards: Dictionary = {} # card name -> body Label
var _card_summaries: Dictionary = {} # card name -> compact header summary Label
var _panels: Dictionary = {} # panel id -> HudPanel
var _modal: HudModal
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_timer: float = 0.0
var _toast_tween: Tween
var _modal_backdrop: ColorRect
var _center_layer: CenterContainer
var _cafe: CafeKitchen
var _backdrop_tween: Tween
var _sea_chart: SeaChartPanel
var _sea_chart_backdrop: ColorRect
var _root_margin: MarginContainer
var _drawer_layer: Control
var _drawer_backdrop: ColorRect
var _drawer_box: VBoxContainer
var _drawer_tween: Tween
var _drawer_open: bool = false
var _motion: HudMotion
## Set by HarborGuide itself; null in scenes without one.
var guide: HarborGuide
var _last_angler_level: int = 1
var _recent_crew_level_ups: Dictionary = {} # staff_id -> level
var _hud_cache: Dictionary = {} # section key -> last rendered fingerprint
var _style_cache: Dictionary = {} # instance-level StyleBox cache (freed with HUD)
var _last_popup_layout: Array = []
var _warmup_queue: Array[Callable] = []
var _warmup_cooldown: int = WARMUP_FRAME_GAP


func setup(p_sim: HarborSim) -> void:
	sim = p_sim
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_layout()

	sim.day_advanced.connect(func(_i: Dictionary) -> void:
		refresh()
		_announce_dates()
	)
	sim.ambitions_changed.connect(func() -> void: _on_sim_changed())
	sim.ambition_reached.connect(func(medal: String, goal: String, pay: Dictionary) -> void:
		show_toast(Loc.f("%s medal: %s (+%s)", [medal, goal, Money.text(float(pay["money"]))]))
		_on_sim_changed()
	)
	sim.trip_updated.connect(func(_t: Dictionary) -> void: _on_sim_changed())
	sim.catch_landed.connect(func(crates: Array[Dictionary]) -> void:
		show_toast(Loc.f("Landed %d crate%s in the Cold Store!", [crates.size(), "" if crates.size() == 1 else "s"]))
		_on_sim_changed()
	)
	sim.spoil_occurred.connect(func(ev: Array[Dictionary]) -> void:
		if not ev.is_empty():
			show_toast(Loc.f("Spoil clock: %s dropped to %s", [ev[0]["species"], ev[0]["to"]]))
			if _motion != null:
				var anchor := _stock_card_lbl.get_parent().get_parent() as Control if _stock_card_lbl != null else null
				_motion.play_grade_flip(str(ev[0].get("from", "A")), str(ev[0].get("to", "B")), str(ev[0].get("species", "Crate")), anchor)
		_on_sim_changed()
	)
	sim.sale_completed.connect(func(rep: Dictionary) -> void:
		show_toast(Loc.f("Sold %dx %s for $%.2f (%s)", [int(rep["qty"]), rep["species_name"], float(rep["net"]), rep["buyer_name"]]))
		if _motion != null and _money_lbl != null:
			var origin := Vector2(260.0, 280.0) if _drawer_open else get_viewport_rect().size * 0.5
			_motion.play_coin_fly(origin, _money_lbl.get_parent() as Control, float(rep.get("net", 10.0)))
		_on_sim_changed()
	)
	sim.staff_changed.connect(func(_h: Array[Dictionary]) -> void: _on_sim_changed())
	sim.crew_level_up.connect(_on_crew_level_up)
	sim.training_completed.connect(func(info: Dictionary) -> void:
		show_toast(Loc.f("%s finished %s (+%d XP)!", [str(info.get("name", "Crew")), str(info.get("course", "training")), int(info.get("xp", 0))]))
		_on_sim_changed()
	)
	sim.fleet_changed.connect(func() -> void: _on_sim_changed())
	sim.pots_changed.connect(func() -> void: _on_sim_changed())
	sim.pots_ready.connect(func(info: Dictionary) -> void: show_toast(_pots_text(info)))
	sim.kitchen_changed.connect(func() -> void: _on_sim_changed())
	sim.dish_sold.connect(func(info: Dictionary) -> void: show_toast(Loc.f("Pella sold your %s for $%.0f.", [str(info["name"]), float(info["pay"])])))
	sim.pots_wrecked.connect(func(info: Dictionary) -> void: show_toast(_pots_text(info)))
	sim.standing_order_triggered.connect(func(_bid: String, trip: Dictionary) -> void:
		show_toast(Loc.f("Auto-sail: %s departed for %s", [str(trip.get("boat_name", "Boat")), str(trip.get("ground_name", ""))]))
		_on_sim_changed()
	)
	sim.upgrades_changed.connect(func() -> void: _on_sim_changed())
	sim.harbor_tier_completed.connect(_on_harbor_tier_completed)
	sim.town_changed.connect(func(_project_id: String, _open: bool) -> void: _on_sim_changed())
	sim.trip_report.connect(func(report: Dictionary) -> void:
		present_modal(_modal.show_trip_report.bind(report))
		_on_sim_changed()
	)
	sim.game_saved.connect(func(slot: String, reason: String) -> void:
		if slot == sim.current_slot: # the autosave leaves the player's own slot as old as it was
			mark_saved()
		if reason in ["weekly", "periodic"]:
			show_toast("Autosaved.")
		elif reason == "chapter_start":
			show_toast("Chapter start: autosaved.")
		_on_sim_changed()
	)
	sim.quest_accepted.connect(func(_q: Dictionary) -> void: _on_sim_changed())
	sim.quest_updated.connect(func(_q: Dictionary) -> void: _on_sim_changed())
	sim.quest_completed.connect(_on_quest_completed)
	sim.quest_failed.connect(func(q: Dictionary, reason: String) -> void:
		show_toast(Loc.f("%s failed: %s", [str(q.get("title", "Quest")), reason]))
		_on_sim_changed()
	)
	sim.milestone_unlocked.connect(_on_milestone_unlocked)
	# Shown from _process, once the harbor is on screen and no other banner is up.
	sim.unlocks_opened.connect(func(defs: Array[Dictionary]) -> void: _pending_unlocks.append_array(defs))
	sim.npc_hearts_changed.connect(func(_nid: String, _h: int, _d: float) -> void: _on_sim_changed())
	sim.board_changed.connect(func() -> void: _on_sim_changed())
	sim.contract_changed.connect(func() -> void: _on_sim_changed())
	sim.weather_changed.connect(func(_info: Dictionary) -> void: _on_sim_changed())
	sim.aquarium_updated.connect(func() -> void: _on_sim_changed())
	sim.legend_spotted.connect(func(leg: Dictionary) -> void:
		show_toast(Loc.f("A legend stirs nearby: %s", str(leg.get("name", "Legend"))))
	)
	sim.branch_opened.connect(func(hid: String) -> void:
		show_completion_banner(Loc.f("%s is open", sim.get_harbor(hid).name), "Sail there from the Sea Chart (M) or Harbors (B)")
		_on_sim_changed()
	)
	sim.branch_changed.connect(func(_hid: String) -> void: _on_sim_changed())
	sim.branch_tier_completed.connect(func(hid: String, info: Dictionary) -> void:
		show_completion_banner(Loc.f("%s: %s", [sim.get_harbor(hid).name, str(info.get("name", ""))]), str(info.get("bonus", "")))
		_on_sim_changed()
	)
	sim.branch_report.connect(func(r: Dictionary) -> void:
		var net := float(r["net"])
		show_toast(Loc.f("%s this week: %s$%.0f. Full report in Harbors (B).", [str(r["harbor_name"]), "-" if net < 0.0 else "+", absf(net)]))
	)
	sim.freight_departed.connect(func(_sh: Dictionary) -> void: _on_sim_changed())
	sim.freight_arrived.connect(func(sh: Dictionary) -> void:
		show_toast(Loc.f("Ferry in at %s: %s.", [sim.get_harbor(str(sh["to"])).name, BranchPanel.describe_load(sh)]))
	)
	sim.harbor_switched.connect(_on_harbor_switched)
	sim.remote_event.connect(_on_remote_event)
	sim.dialogue_requested.connect(func(dialogue_id: String) -> void:
		if _dialogue_box != null and not _dialogue_box.is_active() and not _play_story_talk(dialogue_id):
			_dialogue_box.start_dialogue(dialogue_id)
	)
	sim.cutscene_requested.connect(func(cutscene_id: String) -> void:
		if _cutscene_player != null and not _cutscene_player.is_playing():
			if _story_from == "":
				_story_from = sim.view_harbor().id
			sim.set_view_harbor(SimHarbor.HOME) # story scenes are staged on Skarra
			if not _cutscene_player.play_cutscene(cutscene_id):
				var cs := sim.story.get_cutscene(cutscene_id)
				var did := str(cs.get("dialogue_id", ""))
				if did != "" and _dialogue_box != null:
					_dialogue_box.start_dialogue(did)
	)
	_init_warmup_queue()
	refresh()


func _on_sim_changed() -> void:
	if sim != null and sim.is_ticking_day:
		return # coalesced into the single day_advanced refresh at the end of tick_day()
	refresh()


func _init_warmup_queue() -> void:
	_warmup_queue.clear()
	var white := Color.WHITE
	var none := Color(0, 0, 0, 0)
	# Interleave icons with panel prewarms (heaviest panels first) so each
	# idle tick does at most one lightweight piece of work.
	var icon_groups: Array[Array] = [
		["staff", [
			["harbor", white], ["compass", white], ["crate", white], ["book", white],
			["staff", white], ["lock", HarborKit.INK_MUTED_DARK], ["wrench", white],
			["galley", white], ["train", white], ["boat", white], ["perk", HarborKit.INK_DARK],
		]],
		["build", [
			["check", none], ["ring", none], ["build", none], ["lock", none],
			["plot", none], ["icebox", none], ["bait", none], ["crate", none],
			["hammer", none], ["chevron_right", white],
		]],
		["netloft", [
			["arrow_right", white], ["alert", HarborKit.WARN_RED], ["wave", white],
		]],
		["town", [
			["talk", HarborKit.INK_DARK], ["gift", HarborKit.INK_DARK],
			["heart_empty", white], ["tick", white], ["heart", white],
		]],
		["market", [
			["alert", white], ["alert", Color("#F9A391")], ["star", HarborKit.INK_DARK],
		]],
		["journal", [
			["rod", HarborKit.INK_DARK], ["sonar", none],
		]],
		["trip", [
			["storm", none], ["lights", none], ["engine", none], ["hull", none],
		]],
		["boatshed", []],
		["quests", [
			["tick", HarborKit.INK_DARK], ["pin", HarborKit.INK_DARK],
			["lock", HarborKit.INK_MUTED_DARK], ["alert", HarborKit.WARN_RED],
		]],
		["aquarium", [["aquarium", none]]],
		["branch", [["pin", none], ["lock", Color("#56686C")]]],
	]
	for group: Array in icon_groups:
		var pid: String = str(group[0])
		var icons: Array = group[1] as Array
		for spec: Array in icons:
			var ic_name: String = str(spec[0])
			var ic_tint: Color = spec[1] as Color
			_warmup_queue.append(func() -> bool:
				var key := ic_name + "|" + ic_tint.to_html()
				if HudIcons._cache.has(key):
					return false
				HudIcons.get_icon(ic_name, ic_tint)
				return true
			)
		if pid == "town":
			for pcol: Color in [Color(0.95, 0.92, 0.85), Color("#3C899A"), Color("#C24412"), Color("#D9A436"), Color("#EDE4CF")]:
				var cap_col: Color = pcol
				_warmup_queue.append(func() -> bool:
					var pk := cap_col.to_html(false)
					if HarborKit._pin_cache.has(pk):
						return false
					var tmp := HarborKit.make_pin(cap_col, 16.0)
					tmp.free()
					return true
				)
		var cap_pid: String = pid
		_warmup_queue.append(func() -> bool:
			var p: HudPanel = _panels.get(cap_pid, null)
			if p == null or p.visible:
				return false
			p.prewarm()
			return true
		)
	# Warm remaining Sea Chart weather icons + prewarm SeaChartPanel last.
	for w_icon: String in ["weather_cloudy", "weather_fog", "weather_rain", "weather_windy", "weather_storm", "compass", "wrench", "repeat", "clock", "fish"]:
		var cap_w: String = w_icon
		_warmup_queue.append(func() -> bool:
			var key := cap_w + "|" + none.to_html()
			if HudIcons._cache.has(key):
				return false
			HudIcons.get_icon(cap_w, none)
			return true
		)
	_warmup_queue.append(func() -> bool:
		if _sea_chart == null or _sea_chart.visible:
			return false
		_sea_chart.prewarm()
		return true
	)


func is_warmup_done() -> bool:
	return _warmup_queue.is_empty()


func _step_warmup() -> void:
	if _warmup_queue.is_empty() or sim == null or not visible:
		return
	if _active_panel != "" or _drawer_open or is_modal_open() or is_sea_chart_open() or is_story_playing():
		return
	if _warmup_cooldown > 0:
		_warmup_cooldown -= 1
		return
	while not _warmup_queue.is_empty():
		var task: Callable = _warmup_queue.pop_front()
		if bool(task.call()):
			_warmup_cooldown = WARMUP_FRAME_GAP
			return


func _process(delta: float) -> void:
	_step_beat = maxf(0.0, _step_beat - delta)
	_place_popups()
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_panel != null:
			if _toast_timer <= 0.0:
				_toast_panel.visible = false
				_toast_panel.modulate.a = 1.0
			elif _toast_timer < 0.25 and not HudMotion.is_reduced(self):
				_toast_panel.modulate.a = clampf(_toast_timer / 0.25, 0.0, 1.0)
	if _banner_timer > 0.0 and _banner_panel.visible:
		_banner_timer = maxf(0.0, _banner_timer - delta)
		if _banner_timer <= 0.0 and _banner_panel != null:
			_banner_panel.visible = false
	elif _banner_timer <= 0.0 and visible and not _pending_unlocks.is_empty() and not is_modal_open() and _modal_queue.is_empty():
		_show_unlocks()
	_pump_modals()
	_step_warmup()


## The hour moves. It holds still behind a modal or a story, while one is
## waiting, and while the owner is out fishing.
func is_clock_running() -> bool:
	return visible and sim != null and _speed_level > 0 and not is_modal_open() \
		and not is_story_playing() and _modal_queue.is_empty()


## Real seconds a full day takes at the speed chosen now.
func day_seconds() -> float:
	return DAY_SECONDS / float(maxi(_speed_level, 1))


## Ends the day, unless the owner is skippering a trip and today's sea day
## has not been fished: then the clock pauses and asks first (#28).
func advance_day() -> void:
	if sim.needs_owner_sea_day():
		present_modal(_modal.show_sea_day.bind(sim.owner_sea_day_info()))
		return
	var info := sim.tick_day()
	var walkin: Dictionary = info.get("walkin_sale", {}) as Dictionary
	if int(walkin.get("qty", 0)) > 0 and str(walkin.get("summary", "")) != "":
		show_toast(str(walkin["summary"]))


## +1d: one day, also while paused.
func step_day() -> void:
	var before := sim.calendar.total_days
	advance_day()
	if sim.calendar.total_days != before:
		_step_beat = STEP_BEAT


func toggle_pause() -> void:
	set_speed(_last_play_speed if _speed_level == 0 else 0)


## Paused, and not playing out a +1d step.
func is_clock_stopped() -> bool:
	return _speed_level == 0 and _step_beat <= 0.0


func is_modal_open() -> bool:
	return _modal != null and _modal.visible


func get_modal() -> HudModal:
	return _modal


## A toast or banner is on screen.
func is_popup_showing() -> bool:
	return _toast_panel.visible or _banner_panel.visible


## Left and right edge of the free space in the top bar.
func top_bar_gap() -> Vector2:
	return Vector2(_stats_panel.get_global_rect().end.x + 10.0, _time_panel.get_global_rect().position.x - 10.0)


## Back to the harbor the scene interrupted, once the last scene is over.
func _leave_story() -> void:
	if _story_from == "" or is_story_playing():
		return
	var back := _story_from
	_story_from = ""
	sim.set_view_harbor(back)


## Story talks bring their people on stage; everyday words only open the card.
func _play_story_talk(dialogue_id: String) -> bool:
	if not talk_stager.is_valid() or _cutscene_player == null or not SimStory.is_story_talk(dialogue_id):
		return false
	return _cutscene_player.play_talk(dialogue_id, talk_stager.call(dialogue_id) as Dictionary)


func is_story_playing() -> bool:
	return (_dialogue_box != null and _dialogue_box.is_active()) or (_cutscene_player != null and _cutscene_player.is_playing())


# --- Modals: one at a time, the harbor holds still behind them (M20 #164, #167) ---

## Runs `show` when no modal, dialogue or cutscene is up, in the order asked.
## `show` opens a modal, or does nothing when its news has gone stale.
func queue_modal(show_modal: Callable) -> void:
	_modal_queue.append(show_modal)


## The same, but right now when nothing is in the way: for what the harbor
## itself wants to say.
func present_modal(show_modal: Callable) -> void:
	if _modal_queue.is_empty() and _can_open_modal():
		show_modal.call()
	else:
		queue_modal(show_modal)


func _can_open_modal() -> bool:
	return visible and not is_modal_open() and not is_story_playing()


func _pump_modals() -> void:
	if _modal_queue.is_empty() or not _can_open_modal() or not is_inside_tree():
		return
	var router := get_node_or_null("/root/SceneRouter")
	if (router != null and bool(router.call("is_busy"))) or (guide != null and guide.is_speaking()):
		return
	while not _modal_queue.is_empty() and not is_modal_open():
		var show_modal: Callable = _modal_queue.pop_front()
		show_modal.call()


func _on_modal_opened() -> void:
	if _modal_up:
		return
	_modal_up = true
	_resume_speed = _speed_level
	_step_beat = 0.0
	set_speed(0)
	_set_reachable(false)
	_fade_backdrop(true)
	modal_open_changed.emit(true)


## Closing gives the clock back the speed it had, paused included.
func _on_modal_visibility_changed() -> void:
	if _modal.visible or not _modal_up:
		return
	_modal_up = false
	close_cafe()
	_set_reachable(true)
	_fade_backdrop(false)
	set_speed(_resume_speed)
	modal_open_changed.emit(false)


## Tab with nothing focused starts at what is on top: the popup, the Sea Chart,
## the open panel, or the dock.
func focus_first() -> bool:
	var tops: Array[Control] = []
	if is_modal_open():
		tops = [_modal]
	elif is_sea_chart_open():
		tops = [_sea_chart]
	elif _active_panel != "":
		tops = [(_panels[_active_panel] as HudPanel).content, _panels[_active_panel]]
	else:
		tops = [find_child("BottomDock", true, false) as Control]
	for top in tops:
		var stops := HudPanel.focus_stops(top)
		if not stops.is_empty():
			stops[0].grab_focus()
			return true
	return false


## Pella's kitchen behind the popup, until that popup closes.
func open_cafe(recipe_id: String, species: Array[Dictionary]) -> CafeKitchen:
	close_cafe()
	_cafe = CafeKitchen.new()
	_cafe.setup(recipe_id, species, sim.company.owner_model(), str(sim.town.get_npc("pella").get("model", "")), _cutscene_player.time_of_day.time if _cutscene_player.time_of_day != null else 0.4)
	add_child(_cafe)
	move_child(_cafe, _modal_backdrop.get_index() + 1)
	return _cafe


## The dish is done: the kitchen makes room for the card on the right.
func serve_in_cafe(tier: String) -> void:
	if _cafe != null:
		_cafe.serve(tier)
		_center_layer.offset_left = size.x * 0.36


## The race is worth looking at: no dimming and no bars behind the oars.
func set_backdrop_clear(on: bool) -> void:
	_modal_backdrop.self_modulate.a = 0.0 if on else 1.0
	_root_margin.modulate.a = 0.0 if on else 1.0


func close_cafe() -> void:
	if _cafe != null:
		_cafe.queue_free()
		_cafe = null
		_center_layer.offset_left = 0.0


## The dimmed bars and panels behind a modal take no keyboard focus either.
func _set_reachable(on: bool) -> void:
	for layer: Control in [_root_margin, _drawer_layer, _sea_chart.get_parent() as Control]:
		layer.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if on else Control.FOCUS_BEHAVIOR_DISABLED


func _fade_backdrop(on: bool) -> void:
	if _backdrop_tween != null:
		_backdrop_tween.kill()
	# It stops the mouse from the first frame and lets go on the last.
	_modal_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
	if HudMotion.is_reduced(self):
		_modal_backdrop.visible = on
		_modal_backdrop.modulate.a = 1.0
		return
	if not _modal_backdrop.visible:
		_modal_backdrop.modulate.a = 0.0
	_modal_backdrop.visible = true
	_backdrop_tween = create_tween()
	_backdrop_tween.tween_property(_modal_backdrop, "modulate:a", 1.0 if on else 0.0, DRAWER_IN_TIME if on else DRAWER_OUT_TIME)
	if not on:
		_backdrop_tween.tween_callback(_modal_backdrop.hide)


## Esc and the menu button: the pause menu (#136, #164).
func open_harbor_menu() -> void:
	if is_modal_open() or is_story_playing():
		return
	close_sea_chart()
	close_panel()
	_modal.show_harbor_menu()


## Closes the pause menu; the clock goes on as it was. Leaves any other modal
## alone.
func close_harbor_menu() -> void:
	if is_modal_open() and _modal.is_harbor_menu():
		_modal.visible = false


## Esc on an open modal: a step back in the pause menu, or "read it, thanks".
## A modal that asks something waits for its answer.
func back_from_modal() -> void:
	if not _modal.go_back():
		close_harbor_menu()


# --- Saving (the slot picker is the same in every place) ---

func save_to_slot(slot: String) -> bool:
	var ok := sim.save_slot(slot)
	if not ok:
		show_toast(Loc.f("Could not save to %s. Your harbor is still here.", SaveGame.slot_label(slot)))
	return ok


## Loads a slot in place. The clock runs at 1x, as after the main menu.
func load_from_slot(slot: String) -> bool:
	if not sim.load_slot(slot):
		show_toast(Loc.f("Could not load %s.", SaveGame.slot_label(slot)))
		return false
	var home := SaveGame.home_slot(slot)
	if home != "":
		sim.current_slot = home
	_modal_queue.clear() # news from the harbor that was left behind
	(_panels["market"] as MarketPanel).forget_sale()
	_pending_unlocks.clear()
	_banner_timer = 0.0
	_banner_panel.visible = false
	_last_angler_level = sim.angler.level()
	_level_burst_pending = false
	_hud_cache.clear()
	for p: HudPanel in _panels.values():
		p.invalidate_cache()
	if _sea_chart != null:
		_sea_chart.invalidate_cache()
	close_panel()
	close_sea_chart()
	_modal.visible = false
	set_speed(1)
	mark_saved()
	refresh()
	harbor_loaded.emit()
	_modal.resume_event()
	show_toast(Loc.f("Loaded %s: %s, %s", [SaveGame.slot_label(slot), sim.player_name, sim.calendar.get_date_string()]))
	return true


## The harbor is on disk as it is now.
func mark_saved() -> void:
	_saved_state = _fingerprint()


func has_unsaved_progress() -> bool:
	return _saved_state == 0 or _saved_state != _fingerprint()


func _fingerprint() -> int:
	var data := sim.to_dict()
	data.erase("saved_at")
	data.erase("meta")
	((data["modules"] as Dictionary)["calendar"] as Dictionary).erase("clock") # a minute later is nothing to lose
	return JSON.stringify(data).hash()


func set_speed(level: int) -> void:
	_speed_level = clampi(level, 0, 3)
	if _speed_level > 0:
		_last_play_speed = _speed_level
	if _pause_btn != null:
		_pause_btn.button_pressed = (_speed_level == 0)
		_pause_btn.icon = HudIcons.get_icon("play", Color.WHITE) if _speed_level == 0 else HudIcons.get_icon("pause")
		_pause_btn.tooltip_text = Loc.f("The harbor is paused. Resume at %d× (Space)", _last_play_speed) if _speed_level == 0 else "Pause (Space)"
	if _speed_cycle_btn != null:
		var shown := _speed_level if _speed_level > 0 else _last_play_speed
		_speed_cycle_btn.text = "%d×" % shown
		_speed_cycle_btn.button_pressed = (_speed_level > 0)
		_speed_cycle_btn.tooltip_text = Loc.f("Speed: %d× (click to cycle 1×, 2×, 3×)", shown)
	for i in range(_speed_btns.size()):
		_speed_btns[i].button_pressed = (i == _speed_level)


func set_night_label(is_night: bool) -> void:
	if _day_night_btn != null:
		_day_night_btn.text = ""
		_day_night_btn.icon = HudIcons.get_icon("sun" if is_night else "moon")
		_day_night_btn.tooltip_text = "Skip ahead to morning (N)" if is_night else "Skip ahead to night (N)"


## V: the next open harbor, round and round.
func sail_to_next_harbor() -> void:
	var all := sim.get_harbors()
	if all.size() < 2:
		show_toast("Skarra is your only harbor so far.")
		return
	sail_requested.emit(all[(all.find(sim.view_harbor()) + 1) % all.size()].id)


func _on_harbor_switched(harbor_id: String) -> void:
	_hud_cache.clear()
	_last_popup_layout.clear()
	close_panel()
	close_sea_chart()
	refresh()
	var h := sim.get_harbor(harbor_id)
	for p in h.crew.pending_perks:
		queue_modal(_modal.show_crew_perk_choice.bind(str(p["staff_id"]), int(p["level"])))
	if h.is_home() or h.visited:
		return
	h.visited = true
	if _dialogue_box != null and not _dialogue_box.is_active():
		_dialogue_box.start_dialogue(str(sim.branches.get_def(harbor_id).get("arrival_dialogue", "")))


## News from a harbor that is not on screen: only what needs the player.
func _on_remote_event(harbor_id: String, event: StringName, args: Array) -> void:
	var where := sim.get_harbor(harbor_id).name
	match event:
		&"crew_level_up":
			var info: Dictionary = args[0]
			if not (info.get("perk_choices", []) as Array).is_empty():
				show_toast(Loc.f("%s at %s reached level %d and can pick a perk.", [str(info["name"]), where, int(info["new_level"])]))
		&"harbor_tier_completed":
			show_toast(Loc.f("%s: %s is finished.", [where, str((args[0] as Dictionary).get("name", "the works"))]))
		&"pots_ready", &"pots_wrecked":
			show_toast(Loc.f("%s: %s", [where, _pots_text(args[0])]))
		&"branch_tier_completed":
			show_toast(Loc.f("%s: %s is finished.", [where, str((args[1] as Dictionary).get("name", "the works"))]))


func _pots_text(info: Dictionary) -> String:
	if info.has("lost"):
		return Loc.f("The storm wrecked %d pot%s at %s.", [int(info["lost"]), "" if int(info["lost"]) == 1 else "s", str(info["ground_name"])])
	return Loc.f("Pots ready at %s. Haul them from the Sea Chart (M).", str(info["ground_name"]))


## Camera view buttons follow the harbor on screen: [name, icon] per bookmark.
func set_view_names(names: Dictionary) -> void:
	_view_names = names
	for bookmark: String in _view_btns:
		var spec: Array = names[bookmark]
		var btn: Button = _view_btns[bookmark]
		btn.icon = HudIcons.get_icon(str(spec[1]))
		btn.tooltip_text = Loc.f("Camera view: %s (%s)", [str(spec[0]), str(btn.get_meta("key"))])


func open_panel(panel_id: String) -> void:
	if is_story_playing():
		return
	if panel_id == "fish":
		close_panel()
		_modal.show_fishing_choice()
		return
	if panel_id == "record_board":
		var highlight: Dictionary = sim.town.get_catch_highlight() if sim != null and sim.town != null else {}
		var sp_id: String = str(highlight.get("species_id", ""))
		var journal := get_panel("journal") as FishJournalPanel
		if journal != null:
			if _active_panel != "journal" or not journal.is_open():
				open_panel("journal")
			if sp_id != "":
				journal.select_species(sp_id)
		return
	var target_id := panel_id
	var market_tab := ""
	if panel_id == "stock":
		target_id = "market"
		market_tab = "stock"
	elif panel_id == "market":
		market_tab = "market"
	if not _panels.has(target_id):
		push_warning("HarborHUD: unknown panel '%s'" % panel_id)
		return
	var panel: HudPanel = _panels[target_id]
	if _active_panel == target_id and panel.is_open():
		if target_id == "market" and market_tab != "" and (panel as MarketPanel).get_tab() != market_tab:
			(panel as MarketPanel).set_tab(market_tab)
			return
		close_panel()
		return
	if _active_panel != "" and _panels.has(_active_panel):
		(_panels[_active_panel] as HudPanel).close(true)
	_active_panel = target_id
	get_viewport().gui_release_focus() # Enter must not press the button behind the panel
	if target_id == "market" and market_tab != "":
		(panel as MarketPanel).set_tab(market_tab)
	panel.open()
	if not _drawer_open:
		_open_drawer()


## A panel of the harbor on screen can be opened from anywhere: the player has
## been at its place. Branch harbors are run from above, so there it always can.
func is_panel_known(panel_id: String) -> bool:
	return sim == null or not sim.is_home_view() or sim.places.is_known("market" if panel_id == "stock" else panel_id)


## A dock button or a key: opens the panel, or says where to walk first.
func use_shortcut(panel_id: String) -> void:
	if not is_panel_known(panel_id):
		if not is_story_playing():
			show_toast(lock_reason(panel_id))
			place_hinted.emit(sim.places.place_for(panel_id))
	elif panel_id == "chart":
		toggle_sea_chart()
	else:
		open_panel(panel_id)


## A link in a panel, a quest button or a click on a building: opens the panel,
## or walks to its place and opens it there.
func visit_panel(panel_id: String) -> void:
	if not is_panel_known(panel_id):
		close_sea_chart()
		walk_requested.emit("%s>%s" % [sim.places.place_for("market" if panel_id == "stock" else panel_id), panel_id])
	elif panel_id == "chart":
		open_sea_chart()
	else:
		open_panel(panel_id)


func lock_reason(panel_id: String) -> String:
	return Loc.f("Walk to %s first. After that this opens from anywhere.", sim.places.place_name(sim.places.place_for(panel_id)))


## What the dock calls these panels.
func dock_names(panel_ids: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for id in panel_ids:
		var btn := find_child("Dock_" + id, true, false) as Button
		if btn != null:
			out.append(Loc.t(btn.text))
	return out


func close_panel() -> void:
	var had_panel := _active_panel != ""
	if had_panel and _panels.has(_active_panel):
		(_panels[_active_panel] as HudPanel).close()
	_active_panel = ""
	if had_panel and _drawer_open:
		_close_drawer()


func _open_drawer() -> void:
	_drawer_open = true
	_drawer_layer.visible = true
	_drawer_backdrop.visible = true
	var left_col := find_child("LeftCol", true, false) as Control
	if left_col != null:
		left_col.visible = false
	_kill_drawer_tween()
	if HudMotion.is_reduced(self):
		_slide_drawer(DRAWER_LEFT)
		_drawer_box.modulate.a = 1.0
		_drawer_backdrop.modulate.a = 1.0
		return
	_slide_drawer(DRAWER_LEFT - DRAWER_SLIDE)
	_drawer_box.modulate.a = 0.0
	_drawer_backdrop.modulate.a = 0.0
	_drawer_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_drawer_tween.tween_method(_slide_drawer, DRAWER_LEFT - DRAWER_SLIDE, DRAWER_LEFT, DRAWER_IN_TIME)
	_drawer_tween.tween_property(_drawer_box, "modulate:a", 1.0, DRAWER_IN_TIME)
	_drawer_tween.tween_property(_drawer_backdrop, "modulate:a", 1.0, DRAWER_IN_TIME)


func _close_drawer() -> void:
	_drawer_open = false
	_kill_drawer_tween()
	if HudMotion.is_reduced(self):
		_finish_drawer_close()
		return
	_drawer_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_drawer_tween.tween_method(_slide_drawer, _drawer_box.offset_left, DRAWER_LEFT - DRAWER_SLIDE, DRAWER_OUT_TIME)
	_drawer_tween.tween_property(_drawer_box, "modulate:a", 0.0, DRAWER_OUT_TIME)
	_drawer_tween.tween_property(_drawer_backdrop, "modulate:a", 0.0, DRAWER_OUT_TIME)
	_drawer_tween.chain().tween_callback(_finish_drawer_close)


func _finish_drawer_close() -> void:
	if _drawer_open:
		return
	_drawer_layer.visible = false
	_drawer_backdrop.visible = false
	var left_col := find_child("LeftCol", true, false) as Control
	if left_col != null:
		left_col.visible = true
	_slide_drawer(DRAWER_LEFT)
	_drawer_box.modulate.a = 1.0
	_drawer_backdrop.modulate.a = 1.0


## Both edges move together. Setting position.x instead would keep the width the
## Logbook stretched the box to, and the next panel would open that wide.
func _slide_drawer(left: float) -> void:
	_drawer_box.offset_left = left
	_drawer_box.offset_right = left + DRAWER_WIDTH


func _kill_drawer_tween() -> void:
	if _drawer_tween != null and _drawer_tween.is_valid():
		_drawer_tween.kill()
	_drawer_tween = null


func _on_drawer_backdrop_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		close_panel()


func get_panel(panel_id: String) -> HudPanel:
	return _panels.get(panel_id, null)


func has_panel(panel_id: String) -> bool:
	return _panels.has(panel_id)


## The mirror on the pier: the harbor menu opened at "Change look".
func open_look() -> void:
	open_harbor_menu()
	if _modal.is_harbor_menu():
		_modal.show_look_page()


## The camera card shows whether you are walking.
func set_walking(on: bool) -> void:
	_walk_btn.set_pressed_no_signal(on)
	_walk_btn.tooltip_text = "See the harbor from above (R)" if on else "Walk around the harbor (R)"


func get_active_panel() -> String:
	return _active_panel


func show_toast(msg: String) -> void:
	if _toast_label == null or _toast_panel == null:
		return
	_toast_label.text = msg
	_toast_panel.visible = true
	_toast_timer = maxf(3.2, float(msg.length()) * 0.055) # long enough to read
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	if HudMotion.is_reduced(self):
		_toast_panel.modulate.a = 1.0
	else:
		_toast_panel.modulate.a = 0.0
		_toast_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_toast_tween.tween_property(_toast_panel, "modulate:a", 1.0, 0.16)


## Something picked up on a walk: what it is and what it was good for.
func show_find(got: Dictionary) -> void:
	var words := Loc.t(str(got["text"]))
	var notes := Loc.join(", ", got["notes"] as Array)
	show_toast(words + (" (%s)" % notes if notes != "" else ""))


## Popups never cover a panel's buttons: the toast always sits in the top bar's
## center channel so it appears in the exact same place whether idle or browsing
## a panel; completion banners move there while a panel or Sea Chart is open.
func _place_popups() -> void:
	if _level_burst_pending and is_visible_in_tree() and _motion != null:
		var pill := _level_lbl.get_parent() as Control
		if pill.get_global_rect().position.x > 40.0:
			_level_burst_pending = false
			_motion.play_level_up_burst(pill, Loc.f("Lv.%d!", sim.angler.level()))
	var modal := is_modal_open()
	var busy := modal or _drawer_open or (_sea_chart != null and _sea_chart.visible)
	var toast_vis := _toast_panel.visible
	var banner_active := _banner_timer > 0.0
	if not toast_vis and not banner_active and _last_popup_layout.size() == 7 and bool(_last_popup_layout[0]) == busy and not bool(_last_popup_layout[3]) and not bool(_last_popup_layout[5]) and is_equal_approx(float(_last_popup_layout[6]), size.x):
		return
	var gap := top_bar_gap()
	var toast_left := gap.x
	var toast_right := gap.y - size.x
	var banner_left := toast_left if busy else 0.0
	var banner_right := toast_right if busy else 0.0
	var toast_txt := _toast_label.text if toast_vis else ""
	var state := [busy, toast_left, toast_right, toast_vis, toast_txt, banner_active, size.x]
	if state == _last_popup_layout:
		return
	_last_popup_layout = state
	_toast_wrap.offset_left = toast_left
	_toast_wrap.offset_right = toast_right
	_toast_wrap.offset_top = 10.0
	_banner_wrap.offset_left = banner_left
	_banner_wrap.offset_right = banner_right
	_banner_wrap.offset_top = 4.0 if busy else 112.0
	if not toast_vis and not banner_active:
		return
	# Long messages wrap instead of running over the bar.
	var text_w := HEADING_FONT.get_string_size(Loc.t(_toast_label.text), HORIZONTAL_ALIGNMENT_LEFT, -1, _toast_label.get_theme_font_size("font_size")).x + 2.0
	var room := maxf(80.0, size.x + toast_right - toast_left - 56.0)
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if text_w > room else TextServer.AUTOWRAP_OFF
	_toast_label.custom_minimum_size.x = minf(text_w, room) if text_w > room else 0.0
	if banner_active:
		_banner_panel.visible = not modal and not (busy and toast_vis)


## Another language: labels follow by themselves, sentences with values are made again.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and sim != null and is_node_ready():
		_on_language_changed.call_deferred()


func _on_language_changed() -> void:
	_hud_cache.clear()
	_last_popup_layout.clear()
	for p: HudPanel in _panels.values():
		p.invalidate_cache()
	if _sea_chart != null:
		_sea_chart.invalidate_cache()
	refresh()
	set_speed(_speed_level)
	_step_btn.text = Loc.t("+1d")
	if not _view_names.is_empty():
		set_view_names(_view_names)


func refresh() -> void:
	if sim == null or _money_lbl == null:
		return
	var aq_open := sim.aquarium != null and sim.aquarium.is_open()
	var money_sig := "%0.2f|%s|%0.1f|%0.1f" % [
		sim.money, str(aq_open),
		sim.aquarium.daily_income if aq_open else 0.0,
		sim.aquarium.total_income if aq_open else 0.0,
	]
	if _hud_cache.get("money", "") != money_sig:
		_hud_cache["money"] = money_sig
		_money_lbl.text = Money.short(sim.money)
		if aq_open:
			(_money_lbl.get_parent() as Control).tooltip_text = Loc.f("Cash: %s\nAquarium: +$%.0f a day, $%.0f in total", [Money.text(sim.money), sim.aquarium.daily_income, sim.aquarium.total_income])
		else:
			(_money_lbl.get_parent() as Control).tooltip_text = Loc.f("Cash: %s", Money.text(sim.money))

	var rep_txt := "%.1f" % sim.reputation
	if _hud_cache.get("rep", "") != rep_txt:
		_hud_cache["rep"] = rep_txt
		_rep_lbl.text = rep_txt

	if int(_hud_cache.get("kh", -1)) != sim.know_how:
		_hud_cache["kh"] = sim.know_how
		_kh_lbl.text = Loc.f("%d KH", sim.know_how)

	var view_h := sim.view_harbor()
	var harbor_chip_sig := "%d|%s|%s" % [sim.get_harbors().size(), view_h.id, view_h.name]
	if _hud_cache.get("harbor_chip", "") != harbor_chip_sig:
		_hud_cache["harbor_chip"] = harbor_chip_sig
		_harbor_chip.visible = sim.get_harbors().size() > 1
		_harbor_chip.text = view_h.name

	var w_state := sim.weather.current_state if sim.weather != null else ""
	var fc_days := sim.weather.get_forecast_days() if sim.weather != null else 0
	var date_sig := "%d|%d|%d|%s|%d" % [sim.year, sim.season_index, sim.day_of_season, w_state, fc_days]
	if _hud_cache.get("date", "") != date_sig:
		_hud_cache["date"] = date_sig
		_date_lbl.text = Loc.f("Y%d %s D%d", [sim.year, sim.get_season().capitalize(), sim.day_of_season])
		if _weather_icon != null and sim.weather != null:
			var w_info := sim.weather.get_state_info()
			_weather_icon.texture = HudIcons.get_icon(str(w_info.get("icon", "weather_clear")))
			var tip_lines: Array[String] = [Loc.f("Today: %s", sim.weather.summary_line())]
			var fc := sim.weather.get_forecast()
			for f: Dictionary in fc:
				tip_lines.append(Loc.f("+%dd: %s", [int(f["day_offset"]), str(f["name"])]))
			_weather_icon.tooltip_text = Loc.join("\n", tip_lines)
			_date_lbl.tooltip_text = Loc.join("\n", ["Open the calendar (Y)", _weather_icon.tooltip_text])

	var level := sim.angler.level()
	if level > _last_angler_level:
		_level_burst_pending = true # played once the pill is laid out on screen
	_last_angler_level = level
	var xp_now := sim.angler.xp_in_level()
	var xp_span := SimAngler.xp_for_level(level + 1) - SimAngler.xp_for_level(level) if level < SimAngler.MAX_LEVEL else 0
	var points := sim.angler.perk_points()
	var rod_t := sim.gear.tier("rod")
	var reel_t := sim.gear.tier("reel")
	var line_t := sim.gear.tier("line")
	var rod_ready := sim.quests.master_rod_ready() and sim.gear.next_tier("rod") == 4
	var angler_sig := "%d|%d|%d|%d|%d|%d|%d|%s" % [level, xp_now, xp_span, points, rod_t, reel_t, line_t, str(rod_ready)]
	if _hud_cache.get("angler", "") != angler_sig:
		_hud_cache["angler"] = angler_sig
		_level_lbl.text = Loc.f("Lv.%d", level)
		(_level_lbl.get_parent() as Control).tooltip_text = Loc.f("Angler level %d. %s Logbook (J).", [
			level, "Maximum level." if level >= SimAngler.MAX_LEVEL else Loc.f("%d/%d XP to level %d.", [xp_now, xp_span, level + 1]),
		])
		var xp_line := Loc.f("Level %d: maximum", level) if level >= SimAngler.MAX_LEVEL else Loc.f("Level %d: %d/%d XP", [level, xp_now, xp_span])
		_angler_card_lbl.text = Loc.f("%s\n%d unspent perk point%s\nRod T%d  Reel T%d  Line T%d", [
			xp_line, points, "" if points == 1 else "s", rod_t, reel_t, line_t,
		])
		_rebuild_angler_card(level, xp_now, xp_span, points)
		_perk_badge.visible = points > 0 or rod_ready
		_perk_badge_lbl.text = str(points) if points > 0 else "!"
		if points > 0:
			_perk_badge.tooltip_text = Loc.f("%d unspent perk point%s. Open the Logbook (J).", [points, "" if points == 1 else "s"])
		else:
			_perk_badge.tooltip_text = "Gunnar's master rod is ready to claim in the Net Loft (L)."
		_set_card_summary("AnglerCard", Loc.f("Lv.%d", level))
		var angler_card := _angler_card_lbl.get_parent().get_parent() as Control
		if angler_card != null:
			angler_card.visible = false

	var needs_sea := sim.needs_owner_sea_day()
	var trip_parts: PackedStringArray = PackedStringArray([view_h.id, str(sim.fleet.boats.size()), str(needs_sea)])
	for ti: Dictionary in sim.fleet.trips:
		trip_parts.append("%s:%s:%s:%d" % [str(ti.get("boat_name", "")), str(ti.get("ground_name", "")), str(ti.get("phase", "")), int(ti.get("days_remaining", 0))])
	var trip_sig := "|".join(trip_parts)
	if _hud_cache.get("trip", "") != trip_sig:
		_hud_cache["trip"] = trip_sig
		if sim.fleet.trips.is_empty():
			_trip_card_lbl.text = "Idle at berth"
		elif sim.fleet.trips.size() == 1:
			var t0: Dictionary = sim.fleet.trips[0]
			_trip_card_lbl.text = Loc.f("%s\n%s (%dd)", [
				str(t0["ground_name"]),
				str(t0["phase"]).capitalize(),
				int(t0["days_remaining"]),
			])
		else:
			_trip_card_lbl.text = Loc.f("%d of %d sailing", [sim.fleet.trips.size(), sim.fleet.boats.size()])
		_rebuild_trip_card()
		_set_card_summary("TripCard", "%d/%d" % [sim.fleet.trips.size(), sim.fleet.boats.size()])
		var trip_card := _trip_card_lbl.get_parent().get_parent() as Control
		if trip_card != null:
			trip_card.visible = (not sim.fleet.trips.is_empty()) or needs_sea

	var gc := {"A": 0, "B": 0, "C": 0, "D": 0}
	var has_spoil_soon := false
	for c in sim.cold_store:
		var g := str(c["grade"])
		gc[g] = int(gc.get(g, 0)) + int(c["qty"])
		if int(c.get("days_until_spoil", 99)) <= 1:
			has_spoil_soon = true
	var stock_sig := "%s|%d|%d|%d|%d|%d|%d|%d|%s" % [
		view_h.id, sim.cold_store.size(), int(gc["A"]), int(gc["B"]), int(gc["C"]), int(gc["D"]),
		sim.processing_batches.size(), sim.smoked_stock.size(), str(has_spoil_soon),
	]
	if _hud_cache.get("stock", "") != stock_sig:
		_hud_cache["stock"] = stock_sig
		_stock_card_lbl.text = Loc.f("%d fresh crates", sim.cold_store.size())
		_rebuild_stock_card(gc)
		_set_card_summary("StockCard", "%d" % sim.cold_store.size())
		var stock_card := _stock_card_lbl.get_parent().get_parent() as Control
		if stock_card != null:
			stock_card.visible = has_spoil_soon

	var market_parts: PackedStringArray = PackedStringArray([view_h.id])
	var m_sum := 0.0
	for b in sim.buyers:
		var bid := str(b["id"])
		var pct := int(round(sim.get_buyer_saturation_mult(bid) * 100.0))
		market_parts.append("%s:%d" % [bid, pct])
		m_sum += float(pct)
	var market_sig := "|".join(market_parts)
	if _hud_cache.get("market", "") != market_sig:
		_hud_cache["market"] = market_sig
		var m_lines: Array[String] = []
		for b in sim.buyers:
			var bid := str(b["id"])
			m_lines.append(Loc.f("%s %d%%", [b["name"], int(round(sim.get_buyer_saturation_mult(bid) * 100.0))]))
		_market_card_lbl.text = Loc.join("\n", m_lines)
		_rebuild_market_card()
		var m_avg := int(round(m_sum / float(sim.buyers.size()))) if not sim.buyers.is_empty() else 100
		_set_card_summary("MarketCard", "%d%%" % m_avg)
		var market_card := _market_card_lbl.get_parent().get_parent() as Control
		if market_card != null:
			market_card.visible = false

	if _harbor_card_lbl != null:
		var h_tier := sim.get_harbor_tier()
		var h_cons := sim.is_constructing()
		var cons_d := sim.get_construction() if h_cons else {}
		var can_up := bool(sim.can_upgrade_tier().get("ok", false))
		var shortfall := "" if (h_cons or can_up or sim.get_next_tier_info().is_empty()) else _tier_shortfall()
		var harbor_sig := "%s|%d|%s|%d|%d|%s|%s" % [
			view_h.id, h_tier, str(h_cons), int(cons_d.get("days_left", 0)),
			int(cons_d.get("days_total", 0)), str(can_up), shortfall,
		]
		if _hud_cache.get("harbor_card", "") != harbor_sig:
			_hud_cache["harbor_card"] = harbor_sig
			_harbor_card_lbl.text = _harbor_card_text()
			_rebuild_harbor_card()
			_set_card_summary("HarborCard", "T%d" % h_tier)
			var harbor_card := _harbor_card_lbl.get_parent().get_parent() as Control
			if harbor_card != null:
				harbor_card.visible = h_cons or can_up

	if _tracker_card_lbl != null:
		var focused := sim.quests.get_focused_quest()
		var tracker_sig := ""
		if not focused.is_empty():
			var open_obj := QuestJump.first_open_objective(focused)
			var jinfo := QuestJump.resolve(sim, open_obj) if not open_obj.is_empty() else {}
			var jlbl := str(jinfo.get("label", ""))
			tracker_sig = "%s|%s|%s|%d|%s|%.2f|%.2f|%s|%s|%s" % [
				str(focused.get("id", "")), str(focused.get("type", "")), str(focused.get("title", "")),
				int(focused.get("days_left", -1)), str(open_obj.get("label", "")),
				float(open_obj.get("current", 0.0)), float(open_obj.get("target", 1.0)),
				str(bool(open_obj.get("done", false))), jlbl, str(jinfo.get("tooltip", "")),
			]
		tracker_sig += str(sim.story.is_over()) + str(sim.ambitions.get_current()) + sim.today.line() + str(sim.quests.waiting_lines())
		if _hud_cache.get("tracker", "__init__") != tracker_sig:
			_hud_cache["tracker"] = tracker_sig
			_rebuild_tracker_card(focused)

	if _active_panel != "" and _panels.has(_active_panel):
		(_panels[_active_panel] as HudPanel).refresh_if_dirty()
	if _sea_chart != null and _sea_chart.visible:
		_sea_chart.refresh_if_dirty()


func _build_layout() -> void:
	var margin := MarginContainer.new()
	margin.name = "RootMargin"
	_root_margin = margin
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.name = "RootVBox"
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_theme_constant_override("separation", 8)
	margin.add_child(root_vbox)

	# --- TOP BAR (slim floating pills, justified left & right) ---
	var top_row := HBoxContainer.new()
	top_row.name = "TopRow"
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 12)
	root_vbox.add_child(top_row)

	var stats_panel := PanelContainer.new()
	stats_panel.name = "TopLeftStats"
	_stats_panel = stats_panel
	stats_panel.add_theme_stylebox_override("panel", _slim_chrome_style(12.0, 4.0))
	top_row.add_child(stats_panel)
	var stats_hbox := HBoxContainer.new()
	stats_hbox.add_theme_constant_override("separation", 12)
	stats_panel.add_child(stats_hbox)

	_money_lbl = _make_stat_pill(stats_hbox, "$220", "coin", "Cash")
	_rep_lbl = _make_stat_pill(stats_hbox, "0.6", "star", "Reputation")
	_kh_lbl = _make_stat_pill(stats_hbox, "0 KH", "book", "Know-how")
	_level_lbl = _make_stat_pill(stats_hbox, "Lv.1", "perk", "Angler level 1. Logbook (J).")

	_harbor_chip = Button.new()
	_harbor_chip.name = "HarborChip"
	_harbor_chip.text = "Skarra"
	_harbor_chip.icon = HudIcons.get_icon("harbor")
	_harbor_chip.tooltip_text = "Harbors & Freight (B). V sails to the next harbor."
	_harbor_chip.custom_minimum_size = Vector2(0, 24)
	_harbor_chip.add_theme_font_override("font", HEADING_FONT)
	_harbor_chip.add_theme_font_size_override("font_size", 12)
	_harbor_chip.add_theme_constant_override("icon_max_width", 13)
	_harbor_chip.visible = false
	_tighten_button_style(_harbor_chip, false, 8.0, 0.0)
	_harbor_chip.pressed.connect(func() -> void: open_panel("branch"))
	stats_hbox.add_child(_harbor_chip)

	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(top_spacer)

	var time_panel := PanelContainer.new()
	time_panel.name = "TopRightTimeBar"
	_time_panel = time_panel
	time_panel.add_theme_stylebox_override("panel", _slim_chrome_style(12.0, 4.0))
	top_row.add_child(time_panel)
	var tr_box := HBoxContainer.new()
	tr_box.add_theme_constant_override("separation", 4)
	time_panel.add_child(tr_box)

	_date_lbl = Label.new()
	_date_lbl.text = "Y1 Spring D1"
	_date_lbl.add_theme_font_override("font", HEADING_FONT)
	_date_lbl.add_theme_font_size_override("font_size", 12)
	_date_lbl.name = "DateLabel"
	_date_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	_date_lbl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_date_lbl.gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			_date_lbl.accept_event()
			if guide != null and not guide.allows_key(KEY_Y):
				guide.nudge()
			else:
				open_panel("calendar")
	)
	tr_box.add_child(_date_lbl)
	_weather_icon = TextureRect.new()
	_weather_icon.name = "WeatherIcon"
	_weather_icon.texture = HudIcons.get_icon("weather_clear")
	_weather_icon.custom_minimum_size = Vector2(15, 15)
	_weather_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_weather_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_weather_icon.mouse_filter = Control.MOUSE_FILTER_PASS
	tr_box.add_child(_weather_icon)
	_clock_icon = TextureRect.new()
	_clock_icon.texture = HudIcons.get_icon("clock")
	_clock_icon.custom_minimum_size = Vector2(14, 14)
	_clock_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_clock_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr_box.add_child(_clock_icon)
	_clock_lbl = Label.new()
	_clock_lbl.text = "12:00"
	_clock_lbl.custom_minimum_size = Vector2(34, 0)
	_clock_lbl.add_theme_font_size_override("font_size", 12)
	_clock_lbl.add_theme_color_override("font_color", INK_MUTED)
	tr_box.add_child(_clock_lbl)
	tr_box.add_child(VSeparator.new())

	_speed_btns.clear()
	_pause_btn = Button.new()
	_pause_btn.name = "PauseButton"
	_pause_btn.toggle_mode = true
	_pause_btn.custom_minimum_size = Vector2(26, 26)
	_pause_btn.add_theme_constant_override("icon_max_width", 12)
	_tighten_button_style(_pause_btn, false, 4.0, 2.0)
	_pause_btn.pressed.connect(toggle_pause)
	tr_box.add_child(_pause_btn)

	_speed_cycle_btn = Button.new()
	_speed_cycle_btn.name = "SpeedCycleButton"
	_speed_cycle_btn.text = "1×"
	_speed_cycle_btn.toggle_mode = true
	_speed_cycle_btn.button_pressed = false
	_speed_cycle_btn.tooltip_text = "Speed: 1× (click to cycle 1×, 2×, 3×)"
	_speed_cycle_btn.custom_minimum_size = Vector2(30, 26)
	_speed_cycle_btn.add_theme_font_size_override("font_size", 12)
	_tighten_button_style(_speed_cycle_btn, false, 4.0, 2.0)
	_speed_cycle_btn.pressed.connect(func() -> void:
		if _speed_level == 0:
			set_speed(_last_play_speed)
		else:
			set_speed(1 if _speed_level >= 3 else _speed_level + 1)
	)
	tr_box.add_child(_speed_cycle_btn)

	var step_btn := Button.new()
	step_btn.name = "StepDayButton"
	step_btn.text = Loc.t("+1d")
	_step_btn = step_btn
	step_btn.tooltip_text = "Advance one day"
	step_btn.custom_minimum_size = Vector2(0, 26)
	step_btn.add_theme_font_size_override("font_size", 12)
	_tighten_button_style(step_btn, false, 6.0, 2.0)
	step_btn.pressed.connect(step_day)
	tr_box.add_child(step_btn)

	tr_box.add_child(VSeparator.new())
	var save_btn := Button.new()
	save_btn.name = "SaveLoadButton"
	save_btn.icon = HudIcons.get_icon("save")
	save_btn.custom_minimum_size = Vector2(26, 26)
	save_btn.add_theme_constant_override("icon_max_width", 13)
	_tighten_button_style(save_btn, false, 4.0, 2.0)
	save_btn.tooltip_text = "Save / load (3 slots + autosave)"
	save_btn.pressed.connect(func() -> void: open_panel("saves"))
	tr_box.add_child(save_btn)

	_day_night_btn = Button.new()
	_day_night_btn.name = "DayNightButton"
	_day_night_btn.text = ""
	_day_night_btn.icon = HudIcons.get_icon("moon")
	_day_night_btn.custom_minimum_size = Vector2(26, 26)
	_day_night_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_day_night_btn.add_theme_constant_override("icon_max_width", 13)
	_tighten_button_style(_day_night_btn, false, 4.0, 2.0)
	_day_night_btn.tooltip_text = "Skip ahead to night (N)"
	_day_night_btn.pressed.connect(func() -> void: day_night_toggled.emit())
	tr_box.add_child(_day_night_btn)

	var menu_btn := Button.new()
	menu_btn.name = "HarborMenuButton"
	menu_btn.icon = HudIcons.get_icon("menu")
	menu_btn.custom_minimum_size = Vector2(26, 26)
	menu_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_btn.add_theme_constant_override("icon_max_width", 13)
	_tighten_button_style(menu_btn, false, 4.0, 2.0)
	menu_btn.tooltip_text = "Harbor menu (Esc): save, settings, help and the title screen"
	menu_btn.pressed.connect(open_harbor_menu)
	tr_box.add_child(menu_btn)
	set_speed(0)

	# --- MIDDLE AREA (collapsed Goals left, contextual alerts right, open 3D hero center) ---
	var mid_row := HBoxContainer.new()
	mid_row.name = "MiddleRow"
	mid_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_row.add_theme_constant_override("separation", 12)
	root_vbox.add_child(mid_row)

	var left_col := VBoxContainer.new()
	left_col.name = "LeftCol"
	left_col.custom_minimum_size = Vector2(180, 0)
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_theme_constant_override("separation", 6)
	mid_row.add_child(left_col)

	_tracker_card_lbl = _add_titled_card(left_col, "TrackerCard", "Quest", false)
	_tracker_card_lbl.visible = false
	_tracker_box = VBoxContainer.new()
	_tracker_box.visible = true
	_tracker_box.add_theme_constant_override("separation", 4)
	_tracker_card_lbl.get_parent().add_child(_tracker_box)

	var mid_spacer := Control.new()
	mid_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_row.add_child(mid_spacer)

	var right_col := VBoxContainer.new()
	right_col.name = "RightCol"
	right_col.custom_minimum_size = Vector2(186, 0)
	right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_col.add_theme_constant_override("separation", 4)
	mid_row.add_child(right_col)

	_trip_card_lbl = _add_titled_card(right_col, "TripCard", "Fleet", false)
	_trip_card_lbl.visible = false
	_trip_box = _attach_card_box(_trip_card_lbl, false)
	_harbor_card_lbl = _add_titled_card(right_col, "HarborCard", "Harbor", false)
	_harbor_card_lbl.visible = false
	_harbor_box = _attach_card_box(_harbor_card_lbl, false)
	_stock_card_lbl = _add_titled_card(right_col, "StockCard", "Spoil Alert", false)
	_stock_card_lbl.visible = false
	_stock_box = _attach_card_box(_stock_card_lbl, false)
	_market_card_lbl = _add_titled_card(right_col, "MarketCard", "Market", true)
	_market_card_lbl.visible = false
	_market_box = _attach_card_box(_market_card_lbl, true)
	_angler_card_lbl = _add_titled_card(right_col, "AnglerCard", "Angler", true)
	_angler_card_lbl.visible = false
	_angler_box = _attach_card_box(_angler_card_lbl, true)

	# --- BOTTOM BAR (centered 7-button dock + translucent bottom-right camera pill) ---
	var bottom_row := HBoxContainer.new()
	bottom_row.name = "BottomRow"
	bottom_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(bottom_row)

	var bot_left_spacer := Control.new()
	bot_left_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_left_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_row.add_child(bot_left_spacer)

	var dock_panel := PanelContainer.new()
	dock_panel.name = "BottomDock"
	dock_panel.add_theme_stylebox_override("panel", _slim_chrome_style(6.0, 4.0))
	bottom_row.add_child(dock_panel)
	var dock_hbox := HBoxContainer.new()
	dock_hbox.add_theme_constant_override("separation", 4)
	dock_panel.add_child(dock_hbox)

	for spec in [
		["Fleet", "trip", false, "boat", "Fleet & Trips (Z)"],
		["Map", "chart", false, "chart", "Sea Chart (M): fishing grounds, weather and routes"],
		["Fish", "fish", true, "fish", "Go Fishing (F)"],
		["Market", "market", false, "market", "Market & Cold Store (X)"],
		["Crew", "staff", false, "staff", "Crew & Roster (C)"],
		["Gear", "netloft", false, "net", "Net Loft (L): gear, lures and bait"],
		["Harbor", "build", false, "harbor", "Harbor (H): harbor tiers, plots and buildings. B: harbors and freight"],
		["Town", "town", false, "town", "Lyngvik Town (T): townsfolk, notice board and restoration"],
		["Logbook", "journal", false, "book", "Logbook (J): fish journal and angler perks"],
	]:
		var btn := Button.new()
		btn.name = "Dock_%s" % str(spec[1])
		btn.text = str(spec[0])
		btn.icon = HudIcons.get_icon(str(spec[3]), Color.WHITE if bool(spec[2]) else Color(0, 0, 0, 0))
		btn.tooltip_text = str(spec[4])
		btn.custom_minimum_size = Vector2(0, 32)
		btn.add_theme_font_size_override("font_size", 12)
		btn.add_theme_constant_override("icon_max_width", 14)
		_tighten_button_style(btn, bool(spec[2]), 12.0, 4.0)
		_style_locked_dock_button(btn)
		var pid: String = str(spec[1])
		btn.pressed.connect(use_shortcut.bind(pid))
		btn.gui_input.connect(func(ev: InputEvent) -> void: # locked, but a click still says why
			var mb := ev as InputEventMouseButton
			if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and btn.disabled:
				if guide != null and not guide.allows_dock(pid):
					guide.nudge()
				else:
					use_shortcut(pid)
		)
		dock_hbox.add_child(btn)
		if pid == "journal":
			_perk_badge = PanelContainer.new()
			_perk_badge.name = "PerkBadge"
			_perk_badge.visible = false
			_perk_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var badge_style := StyleBoxFlat.new()
			badge_style.bg_color = ACCENT_ORANGE
			badge_style.border_color = ACCENT_ORANGE_HOVER
			badge_style.set_border_width_all(1)
			badge_style.set_corner_radius_all(8)
			badge_style.content_margin_left = 6.0
			badge_style.content_margin_right = 6.0
			badge_style.content_margin_top = 0.0
			badge_style.content_margin_bottom = 2.0
			_perk_badge.add_theme_stylebox_override("panel", badge_style)
			_perk_badge_lbl = Label.new()
			_perk_badge_lbl.add_theme_font_override("font", HEADING_FONT)
			_perk_badge_lbl.add_theme_font_size_override("font_size", 12)
			_perk_badge_lbl.add_theme_color_override("font_color", Color.WHITE)
			_perk_badge.add_child(_perk_badge_lbl)
			dock_hbox.add_child(_perk_badge)

	var bot_right_spacer := Control.new()
	bot_right_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_right_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_row.add_child(bot_right_spacer)

	_build_views_card(bottom_row)

	# --- LEFT DRAWER (management panels; the top bar stays clear) ---
	_drawer_layer = Control.new()
	_drawer_layer.name = "DrawerLayer"
	_drawer_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawer_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drawer_layer.visible = false
	add_child(_drawer_layer)

	_drawer_backdrop = ColorRect.new()
	_drawer_backdrop.name = "DrawerBackdrop"
	_drawer_backdrop.color = Color(0.11, 0.17, 0.19, 0.08)
	_drawer_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_drawer_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drawer_backdrop.offset_top = DRAWER_TOP
	_drawer_backdrop.offset_bottom = -DRAWER_BOTTOM
	_drawer_backdrop.visible = false
	_drawer_backdrop.gui_input.connect(_on_drawer_backdrop_input)
	_drawer_layer.add_child(_drawer_backdrop)

	_drawer_box = VBoxContainer.new()
	_drawer_box.name = "DrawerBox"
	_drawer_box.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_drawer_box.offset_left = DRAWER_LEFT
	_drawer_box.offset_right = DRAWER_LEFT + DRAWER_WIDTH
	_drawer_box.offset_top = DRAWER_TOP
	_drawer_box.offset_bottom = -DRAWER_BOTTOM
	_drawer_box.add_theme_constant_override("separation", 0)
	_drawer_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawer_layer.add_child(_drawer_box)

	for panel in [PlanTripPanel.new(), MarketPanel.new(), StockPanel.new(), FishJournalPanel.new(), CrewPanel.new(), BuildPanel.new(), SavesPanel.new(), NetLoftPanel.new(), BoatShedPanel.new(), QuestPanel.new(), TownPanel.new(), AquariumPanel.new(), BranchPanel.new(), CalendarPanel.new()]:
		_drawer_box.add_child(panel)
		panel.setup(self, sim)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_panels[panel.panel_id] = panel

	# --- SEA CHART (a table in the middle over a soft scrim, key M, #276) ---
	_sea_chart_backdrop = ColorRect.new()
	_sea_chart_backdrop.name = "SeaChartBackdrop"
	_sea_chart_backdrop.color = Color(0.05, 0.11, 0.15, 0.62)
	_sea_chart_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_sea_chart_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sea_chart_backdrop.visible = false
	_sea_chart_backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			close_sea_chart()
	)
	add_child(_sea_chart_backdrop)

	var chart_margin := MarginContainer.new()
	chart_margin.name = "SeaChartLayer"
	chart_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chart_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(chart_margin)

	_sea_chart = SeaChartPanel.new()
	chart_margin.add_child(_sea_chart)
	_sea_chart.setup(self, sim)
	_sea_chart.closed.connect(func() -> void:
		if _sea_chart_backdrop != null:
			_sea_chart_backdrop.visible = false
	)

	# --- CENTERED MODAL (above the drawer & chart, over a dimmed harbor) ---
	_modal_backdrop = ColorRect.new()
	_modal_backdrop.name = "ModalBackdrop"
	_modal_backdrop.color = Color(0.05, 0.11, 0.15, 0.55)
	_modal_backdrop.mouse_force_pass_scroll_events = false # the wheel stops here too
	_modal_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.visible = false
	add_child(_modal_backdrop)

	var center_layer := CenterContainer.new()
	center_layer.name = "CenterOverlays"
	center_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center_layer)
	_center_layer = center_layer

	_modal = HudModal.new()
	center_layer.add_child(_modal)
	_modal.setup(self, sim)
	_modal.mouse_force_pass_scroll_events = false
	_modal.opened.connect(_on_modal_opened)
	_modal.visibility_changed.connect(_on_modal_visibility_changed)
	_modal.festival_entry_chosen.connect(func() -> void: festival_fishing_requested.emit())
	_modal.fishing_spot_chosen.connect(choose_fishing)
	_modal.new_game_plus_chosen.connect(func() -> void: new_game_plus_requested.emit())

	# Toast fixed in the top bar's center channel (same place idle or with any panel open)
	var toast_wrap := HBoxContainer.new()
	_toast_wrap = toast_wrap
	toast_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	toast_wrap.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	toast_wrap.offset_top = 10.0
	add_child(toast_wrap)

	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastPanel"
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var toast_style := StyleBoxFlat.new()
	toast_style.bg_color = Color(0.11, 0.17, 0.20, 0.96)
	toast_style.border_color = Color(0.24, 0.35, 0.39, 1.0)
	toast_style.border_width_left = 1
	toast_style.border_width_top = 1
	toast_style.border_width_right = 1
	toast_style.border_width_bottom = 3
	toast_style.set_corner_radius_all(8)
	toast_style.content_margin_left = 12.0
	toast_style.content_margin_right = 16.0
	toast_style.content_margin_top = 6.0
	toast_style.content_margin_bottom = 8.0
	toast_style.shadow_color = Color(0.04, 0.10, 0.14, 0.24)
	toast_style.shadow_size = 8
	toast_style.shadow_offset = Vector2(0, 3)
	toast_style.anti_aliasing_size = 1.2
	_toast_panel.add_theme_stylebox_override("panel", toast_style)
	toast_wrap.add_child(_toast_panel)
	var toast_row := HBoxContainer.new()
	toast_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_row.alignment = BoxContainer.ALIGNMENT_CENTER
	toast_row.add_theme_constant_override("separation", 8)
	_toast_panel.add_child(toast_row)
	var toast_dot := Panel.new()
	toast_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_dot.custom_minimum_size = Vector2(8, 8)
	toast_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var dot_sb := StyleBoxFlat.new()
	dot_sb.bg_color = Color(0.941, 0.769, 0.298, 1.0)
	dot_sb.set_corner_radius_all(4)
	dot_sb.anti_aliasing_size = 1.0
	toast_dot.add_theme_stylebox_override("panel", dot_sb)
	toast_row.add_child(toast_dot)
	_toast_label = Label.new()
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_color_override("font_color", Color(0.99, 0.96, 0.90))
	_toast_label.add_theme_font_override("font", HEADING_FONT)
	_toast_label.add_theme_font_size_override("font_size", 14)
	toast_row.add_child(_toast_label)

	# --- QUEST / MILESTONE COMPLETION BANNER (M13 #67) ---
	var banner_wrap := HBoxContainer.new()
	_banner_wrap = banner_wrap
	banner_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	banner_wrap.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	banner_wrap.offset_top = 112.0
	add_child(banner_wrap)

	_banner_panel = PanelContainer.new()
	_banner_panel.name = "QuestBanner"
	_banner_panel.visible = false
	_banner_panel.custom_minimum_size = Vector2(320, 0)
	banner_wrap.add_child(_banner_panel)
	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 2)
	_banner_panel.add_child(bvb)
	var btitle_row := HBoxContainer.new()
	btitle_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btitle_row.add_theme_constant_override("separation", 6)
	bvb.add_child(btitle_row)
	_banner_icon = TextureRect.new()
	_banner_icon.name = "BannerIcon"
	_banner_icon.custom_minimum_size = Vector2(16, 16)
	_banner_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_banner_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_banner_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_banner_icon.visible = false
	btitle_row.add_child(_banner_icon)
	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_override("font", HEADING_FONT)
	_banner_title.add_theme_font_size_override("font_size", 16)
	_banner_title.add_theme_color_override("font_color", ACCENT_ORANGE)
	btitle_row.add_child(_banner_title)
	_banner_body = Label.new()
	_banner_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_body.add_theme_font_size_override("font_size", 12)
	bvb.add_child(_banner_body)

	# --- DIALOGUE & CUTSCENE OVERLAYS (M13 #68, #73) ---
	_cutscene_player = CutscenePlayer.new()
	add_child(_cutscene_player)
	_dialogue_box = DialogueBox.new()
	add_child(_dialogue_box)
	_dialogue_box.setup(self, sim)
	_cutscene_player.setup(self, sim, null, _dialogue_box)
	_cutscene_player.cutscene_finished.connect(func(_id: String) -> void: _leave_story.call_deferred())
	_dialogue_box.dialogue_finished.connect(func(_id: String) -> void: _leave_story.call_deferred())

	# --- UI MOTION OVERLAY (M17 #100: coins, grade flips, level-up bursts) ---
	_motion = HudMotion.new()
	add_child(_motion)


func get_motion() -> HudMotion:
	return _motion


func consume_recent_crew_level_up(staff_id: String) -> int:
	if not _recent_crew_level_ups.has(staff_id):
		return 0
	var lv: int = int(_recent_crew_level_ups[staff_id])
	_recent_crew_level_ups.erase(staff_id)
	return lv


## Compact translucent icon-only camera pill in the bottom-right corner.
func _build_views_card(parent: HBoxContainer) -> void:
	var pc := PanelContainer.new()
	pc.name = "ViewsCard"
	pc.add_theme_stylebox_override("panel", _slim_chrome_style(4.0, 4.0))
	pc.modulate.a = 0.72
	pc.mouse_entered.connect(func() -> void: pc.modulate.a = 1.0)
	pc.mouse_exited.connect(func() -> void: pc.modulate.a = 0.72)
	parent.add_child(pc)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	pc.add_child(row)
	var names: Dictionary = {}
	for spec in [
		["cove", "Cove", "wave", "1"],
		["town", "Town", "town", "2"],
		["headland", "Headland", "lighthouse", "3"],
	]:
		var bookmark := str(spec[0])
		var btn := Button.new()
		btn.name = "View_%s" % bookmark
		btn.text = ""
		btn.icon = HudIcons.get_icon(str(spec[2]))
		btn.custom_minimum_size = Vector2(26, 28)
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.add_theme_constant_override("icon_max_width", 13)
		_tighten_button_style(btn, false, 4.0, 2.0)
		btn.set_meta("key", spec[3])
		names[bookmark] = [spec[1], spec[2]]
		_view_btns[bookmark] = btn
		btn.mouse_entered.connect(func() -> void: pc.modulate.a = 1.0)
		btn.mouse_exited.connect(func() -> void: pc.modulate.a = 0.72)
		btn.pressed.connect(func() -> void: bookmark_requested.emit(bookmark))
		row.add_child(btn)
	set_view_names(names)
	_walk_btn = Button.new()
	_walk_btn.name = "WalkButton"
	_walk_btn.toggle_mode = true
	_walk_btn.icon = HudIcons.get_icon("staff")
	_walk_btn.custom_minimum_size = Vector2(26, 28)
	_walk_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_walk_btn.add_theme_constant_override("icon_max_width", 13)
	_tighten_button_style(_walk_btn, false, 4.0, 2.0)
	_walk_btn.mouse_entered.connect(func() -> void: pc.modulate.a = 1.0)
	_walk_btn.mouse_exited.connect(func() -> void: pc.modulate.a = 0.72)
	_walk_btn.pressed.connect(func() -> void: walk_toggled.emit())
	row.add_child(_walk_btn)
	row.move_child(_walk_btn, 0)
	set_walking(false)
	row.add_child(VSeparator.new())
	for cam_spec in [
		["rot_left", "Rotate left (Q)", func() -> void: rotate_requested.emit(-1)],
		["rot_right", "Rotate right (E)", func() -> void: rotate_requested.emit(1)],
		["zoom_in", "Zoom in (wheel)", func() -> void: zoom_requested.emit(-1)],
		["zoom_out", "Zoom out (wheel)", func() -> void: zoom_requested.emit(1)],
	]:
		var cb := Button.new()
		cb.icon = HudIcons.get_icon(str(cam_spec[0]))
		cb.tooltip_text = str(cam_spec[1])
		cb.custom_minimum_size = Vector2(26, 28)
		cb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cb.add_theme_constant_override("icon_max_width", 12)
		_tighten_button_style(cb, false, 4.0, 2.0)
		cb.mouse_entered.connect(func() -> void: pc.modulate.a = 1.0)
		cb.mouse_exited.connect(func() -> void: pc.modulate.a = 0.72)
		cb.pressed.connect(cam_spec[2])
		row.add_child(cb)


func _make_stat_pill(parent: HBoxContainer, initial: String, icon_name: String, tip: String) -> Label:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.tooltip_text = tip
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(box)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon_name)
	ic.custom_minimum_size = Vector2(15, 15)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(ic)
	var lbl := Label.new()
	lbl.text = initial
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 14)
	box.add_child(lbl)
	return lbl


func set_clock(text: String, is_night: bool) -> void:
	if _clock_lbl != null and _clock_lbl.text != text:
		_clock_lbl.text = text
	if _clock_icon != null and bool(_clock_icon.get_meta("night", false)) != is_night:
		_clock_icon.set_meta("night", is_night)
		_clock_icon.texture = HudIcons.get_icon("moon" if is_night else "sun")


## Reminders for festivals, three days ahead and on the morning itself, and the
## season goal when none is chosen yet.
func _announce_dates() -> void:
	if sim.today.line() != "" and not _toast_panel.visible: # bigger news stays up; the quest card has this line too
		show_toast(sim.today.line())
	var next := SimAgenda.next_festival(sim)
	if not next.is_empty() and int(next["in_days"]) in [0, 3] and sim.festivals.today().is_empty(): # the day itself has a popup
		show_toast(Loc.f("%s is today!", str(next["title"])) if int(next["in_days"]) == 0 else Loc.f("%s in 3 days.", str(next["title"])))
	for npc: Dictionary in sim.town.get_npcs(false):
		if sim.town.is_birthday(str(npc["id"])) and sim.town.get_hearts_int(str(npc["id"])) > 0:
			show_toast(Loc.f("It is %s's birthday today.", str(npc["short_name"])))
	var season := SimAmbitions.season_number(sim)
	if _goals_shown_for != season and sim.story.active_chapter != "" and sim.ambitions.needs_choice() \
			and int(sim.story.get_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)) == HarborGuide.FINISHED:
		_goals_shown_for = season
		queue_modal(_modal.show_season_goals)


func _rebuild_tracker_card(focused: Dictionary) -> void:
	_build_quest_rows(focused)
	if _tracker_box != null and sim != null:
		for text in sim.quests.waiting_lines():
			var wait := Label.new()
			wait.name = "TrackerWait"
			wait.text = text
			wait.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			wait.add_theme_font_size_override("font_size", 12)
			_tracker_box.add_child(wait)
	if _tracker_box != null and sim != null and sim.today.line() != "":
		var day := Label.new()
		day.name = "TrackerToday"
		day.text = Loc.f("Today: %s", sim.today.line())
		day.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		day.add_theme_font_size_override("font_size", 12)
		day.add_theme_color_override("font_color", INK_MUTED)
		_tracker_box.add_child(day)
	var goal := sim.ambitions.get_current() if sim != null else {}
	if _tracker_box == null or goal.is_empty():
		return
	var line := HBoxContainer.new()
	line.name = "TrackerGoal"
	line.add_theme_constant_override("separation", 4)
	line.tooltip_text = Loc.f("Season goal: %s. Open the calendar with Y.", str(goal["name"]))
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	_tracker_box.add_child(line)
	line.add_child(ChoiceCard.icon_rect(str(goal["icon"]), 14.0))
	var what := Label.new()
	what.text = str(goal["label"])
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	what.add_theme_font_size_override("font_size", 12)
	line.add_child(what)
	var count := Label.new()
	count.text = "%s/%s" % [Money.digits(floorf(float(goal["current"]))), Money.digits(float(goal["target"]))]
	count.add_theme_font_override("font", HEADING_FONT)
	count.add_theme_font_size_override("font_size", 12)
	count.add_theme_color_override("font_color", HudIcons.TEAL)
	line.add_child(count)
	_tracker_box.add_child(QuestPanel.make_progress_bar(float(goal["current"]), float(goal["target"]), HudIcons.TEAL, int(goal["reached"]) >= 3, 5.0, 2))


func _build_quest_rows(focused: Dictionary) -> void:
	if _tracker_box == null:
		return
	_clear_box(_tracker_box)
	var summary := "None"
	var chapter := sim.quests.chapter_info() if sim != null else {}
	if not focused.is_empty():
		match str(focused.get("type", "")):
			"story": summary = str(chapter.get("label", "Story"))
			"contract": summary = "Contract"
			"collection": summary = "Atlas"
			_: summary = "Side"
	_set_card_summary("TrackerCard", summary)
	if focused.is_empty():
		var empty := Label.new()
		empty.text = "The story is told. The harbor is yours." if sim != null and sim.story.is_over() else "No focused quest."
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_font_size_override("font_size", 12)
		empty.add_theme_color_override("font_color", INK_MUTED)
		_tracker_box.add_child(empty)
	else:
		var qtype := str(focused.get("type", ""))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		_tracker_box.add_child(vb)
		if qtype == "story" and not chapter.is_empty():
			var where := Label.new()
			where.name = "TrackerChapter"
			where.text = Loc.f("%s: %s", [str(chapter["label"]), str(chapter["name"])])
			where.tooltip_text = Loc.f("Step %d of %d", [int(chapter["step"]), int(chapter["total"])])
			where.mouse_filter = Control.MOUSE_FILTER_PASS
			where.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			where.add_theme_font_size_override("font_size", 12)
			where.add_theme_color_override("font_color", INK_MUTED)
			var step := Label.new()
			step.text = "%d/%d" % [int(chapter["step"]), int(chapter["total"])]
			step.add_theme_font_override("font", HEADING_FONT)
			step.add_theme_font_size_override("font_size", 12)
			step.add_theme_color_override("font_color", INK_MUTED)
			var chap_row := HBoxContainer.new()
			chap_row.add_child(where)
			where.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			chap_row.add_child(step)
			vb.add_child(chap_row)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		vb.add_child(row)
		var ic := TextureRect.new()
		ic.texture = HudIcons.get_icon("quest" if qtype == "story" else ("contract" if qtype == "contract" else "board"), ACCENT_ORANGE if qtype == "story" else HudIcons.TEAL)
		ic.custom_minimum_size = Vector2(14, 14)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)
		var title := Label.new()
		title.text = str(focused.get("title", "Quest"))
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART # long titles take a second line
		title.add_theme_font_override("font", HEADING_FONT)
		title.add_theme_font_size_override("font_size", 12)
		row.add_child(title)
		var dleft := int(focused.get("days_left", -1))
		if dleft >= 0:
			var dl := Label.new()
			dl.text = Loc.f("%dd", dleft)
			dl.add_theme_font_override("font", HEADING_FONT)
			dl.add_theme_font_size_override("font_size", 12)
			dl.add_theme_color_override("font_color", ACCENT_ORANGE if dleft <= 2 else INK_MUTED)
			row.add_child(dl)

		var open_obj := QuestJump.first_open_objective(focused)
		if not open_obj.is_empty():
			var cur := float(open_obj.get("current", 0.0))
			var tgt := maxf(1.0, float(open_obj.get("target", 1.0)))
			var obj_done := bool(open_obj.get("done", false))
			var orow := HBoxContainer.new()
			orow.add_theme_constant_override("separation", 6)
			vb.add_child(orow)
			var ol := Label.new()
			ol.text = str(open_obj.get("label", ""))
			ol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ol.add_theme_font_size_override("font_size", 12)
			ol.add_theme_color_override("font_color", Color(0.18, 0.24, 0.26))
			orow.add_child(ol)
			var ov := Label.new()
			ov.text = "%d/%d" % [int(floor(cur)), int(round(tgt))]
			ov.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			ov.add_theme_font_override("font", HEADING_FONT)
			ov.add_theme_font_size_override("font_size", 12)
			ov.add_theme_color_override("font_color", GOOD_GREEN if obj_done else HudIcons.TEAL)
			orow.add_child(ov)
			vb.add_child(QuestPanel.make_progress_bar(cur, tgt, ACCENT_ORANGE if qtype == "story" else HudIcons.TEAL, obj_done, 7.0, 3))

			var acts := HBoxContainer.new()
			acts.add_theme_constant_override("separation", 4)
			vb.add_child(acts)
			var jinfo := QuestJump.resolve(sim, open_obj)
			var go_btn := Button.new()
			go_btn.name = "TrackerGoButton"
			go_btn.text = str(jinfo.get("label", "Go"))
			go_btn.tooltip_text = str(jinfo.get("tooltip", "Jump to this objective"))
			go_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			go_btn.custom_minimum_size = Vector2(0, 24)
			go_btn.add_theme_font_size_override("font_size", 12)
			style_primary(go_btn)
			for state_name: String in ["normal", "hover", "pressed", "hover_pressed"]:
				var gsb := go_btn.get_theme_stylebox(state_name) as StyleBoxFlat
				if gsb != null:
					gsb.content_margin_left = 8.0
					gsb.content_margin_right = 8.0
					gsb.content_margin_top = 4.0
					gsb.content_margin_bottom = 4.0
					gsb.border_width_bottom = 1 if state_name in ["pressed", "hover_pressed"] else 2
			go_btn.pressed.connect(func() -> void: QuestJump.perform(self, open_obj))
			acts.add_child(go_btn)

			var open_btn := Button.new()
			open_btn.name = "OpenQuestJournalButton"
			open_btn.text = "Journal"
			open_btn.tooltip_text = "Open Quest Journal (G)"
			open_btn.custom_minimum_size = Vector2(0, 24)
			open_btn.add_theme_font_size_override("font_size", 12)
			open_btn.pressed.connect(func() -> void: open_panel("quests"))
			acts.add_child(open_btn)
			return

	var open_btn := Button.new()
	open_btn.name = "OpenQuestJournalButton"
	open_btn.text = "Quest Journal (G)"
	open_btn.custom_minimum_size = Vector2(0, 24)
	open_btn.add_theme_font_size_override("font_size", 12)
	open_btn.pressed.connect(func() -> void: open_panel("quests"))
	_tracker_box.add_child(open_btn)


func show_completion_banner(title_txt: String, body_txt: String, icon_name: String = "", icon_tint: Color = Color(0, 0, 0, 0)) -> void:
	if _banner_panel == null:
		return
	if _banner_icon != null:
		if icon_name != "":
			_banner_icon.texture = HudIcons.get_icon(icon_name, icon_tint)
			_banner_icon.visible = true
		else:
			_banner_icon.visible = false
	_banner_title.text = title_txt
	_banner_body.text = body_txt
	if _motion != null:
		_motion.animate_banner_in(_banner_panel)
	else:
		_banner_panel.visible = true
	_banner_timer = 3.8


## Subtle late-afternoon auction bell / ferry closing cue (colorblind-safe icon + text).
func show_auction_bell_cue(at_risk: int, total_crates: int, ferry_count: int = 0) -> void:
	if at_risk > 0:
		_last_auction_cue = {"kind": "risk", "at_risk": at_risk, "total_crates": total_crates, "ferry_count": ferry_count}
		var body := Loc.f("%d crate%s at risk before closing", [at_risk, "" if at_risk == 1 else "s"])
		if ferry_count > 0:
			body = Loc.f("%d crate%s at risk, %d ferry load%s queued", [at_risk, "" if at_risk == 1 else "s", ferry_count, "" if ferry_count == 1 else "s"])
		show_completion_banner("Auction Bell", body, "alert", ACCENT_ORANGE)
	elif total_crates > 0:
		_last_auction_cue = {"kind": "stock", "at_risk": 0, "total_crates": total_crates, "ferry_count": ferry_count}
		show_completion_banner("Auction Bell", Loc.f("%d crate%s ready for market", [total_crates, "" if total_crates == 1 else "s"]), "crate", HudIcons.TEAL)
	elif ferry_count > 0:
		_last_auction_cue = {"kind": "ferry", "at_risk": 0, "total_crates": 0, "ferry_count": ferry_count}
		show_completion_banner("Ferry Closing", Loc.f("%d harbor shipment%s queued", [ferry_count, "" if ferry_count == 1 else "s"]), "boat", HudIcons.TEAL)
	if _banner_timer > 0.0:
		_banner_timer = 4.5


func get_last_auction_cue() -> Dictionary:
	return _last_auction_cue.duplicate()


func _show_unlocks() -> void:
	var names: Array[String] = []
	for def in _pending_unlocks:
		names.append(str(def["name"]))
	var single := _pending_unlocks.size() == 1
	var body := str(_pending_unlocks[0]["where"]) if single else Loc.join(", ", names.slice(0, 3)) + ("" if names.size() <= 3 else Loc.f(" and %d more", (names.size() - 3)))
	show_completion_banner(Loc.f("Unlocked: %s", names[0]) if single else Loc.f("%d new unlocks", names.size()), body)
	_pending_unlocks.clear()


## Quests you took on get the quest-complete card, one after another once any
## scene that follows has played. Milestones only pass by on a banner.
func _on_quest_completed(quest: Dictionary, rewards: Dictionary) -> void:
	if str(quest.get("type", "")) == "milestone":
		var parts: Array[String] = []
		for spec in QuestCompleteCard.reward_specs(rewards, sim):
			parts.append(Loc.join(" ", [spec[1], spec[2]]))
		show_completion_banner(Loc.f("Complete: %s", str(quest.get("title", "Quest"))), Loc.join(", ", parts))
	else:
		queue_modal(func() -> void:
			_modal.show_quest_complete(quest, rewards)
			quest_celebrated.emit(quest)
		)
		if Demo.active() and str(quest.get("id", "")) == Demo.LAST_QUEST:
			queue_modal(_modal.show_demo_end)
	_on_sim_changed()


func _on_milestone_unlocked(milestone: Dictionary) -> void:
	show_completion_banner("Milestone Unlocked!", str(milestone.get("title", "Achievement")))
	_on_sim_changed()


func attach_cutscene_rig(camera_rig: DioramaCamera, owner_provider: Callable, p_time_of_day: TimeOfDay = null) -> void:
	if _cutscene_player != null:
		_cutscene_player.camera_rig = camera_rig
		_cutscene_player.owner_model_provider = owner_provider
		_cutscene_player.time_of_day = p_time_of_day


func get_dialogue_box() -> DialogueBox:
	return _dialogue_box


func get_cutscene_player() -> CutscenePlayer:
	return _cutscene_player


func set_cutscene_chrome_hidden(hidden: bool) -> void:
	if hidden: # nothing stays open in front of the scene
		close_sea_chart()
		close_panel()
	if _root_margin != null:
		_root_margin.visible = not hidden
	if _toast_panel != null and hidden:
		_toast_panel.visible = false
		_toast_timer = 0.0
	if _banner_panel != null and hidden:
		_banner_panel.visible = false
		_banner_timer = 0.0


func _rebuild_goal_rows() -> void:
	if _goals_box == null:
		return
	for c in _goals_box.get_children():
		c.queue_free()
	for g in sim.get_goals():
		var done := bool(g["done"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = HudIcons.get_icon("check" if done else "ring")
		ic.custom_minimum_size = Vector2(16, 16)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)
		var l := Label.new()
		l.text = str(g["label"])
		l.add_theme_font_size_override("font_size", 14)
		if done:
			l.add_theme_color_override("font_color", INK_MUTED)
		row.add_child(l)
		_goals_box.add_child(row)


func _add_titled_card(parent: VBoxContainer, card_name: String, title: String, start_collapsed: bool = false) -> Label:
	var pc := PanelContainer.new()
	pc.name = card_name
	pc.add_theme_stylebox_override("panel", _slim_chrome_style(8.0, 4.0))
	parent.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	pc.add_child(vb)

	# Justify-between header button: title left, live summary pill + chevron right.
	var hdr_btn := Button.new()
	hdr_btn.flat = true
	hdr_btn.custom_minimum_size = Vector2(0, 18)
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		hdr_btn.add_theme_stylebox_override(st, empty)
	vb.add_child(hdr_btn)

	var hrow := HBoxContainer.new()
	hrow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hrow.add_theme_constant_override("separation", 4)
	hdr_btn.add_child(hrow)

	var tl := Label.new()
	tl.text = title
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.add_theme_font_override("font", HEADING_FONT)
	tl.add_theme_font_size_override("font_size", 12)
	tl.add_theme_color_override("font_color", ACCENT_ORANGE)
	hrow.add_child(tl)

	var sum_lbl := Label.new()
	sum_lbl.text = ""
	sum_lbl.add_theme_font_override("font", HEADING_FONT)
	sum_lbl.add_theme_font_size_override("font_size", 12)
	sum_lbl.add_theme_color_override("font_color", INK_MUTED)
	hrow.add_child(sum_lbl)
	_card_summaries[card_name] = sum_lbl

	var chev := TextureRect.new()
	chev.texture = HudIcons.get_icon("chevron_down" if start_collapsed else "chevron_up", ACCENT_ORANGE)
	chev.custom_minimum_size = Vector2(12, 12)
	chev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chev.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	chev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(chev)

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 12)
	body.add_theme_constant_override("line_spacing", 0)
	body.visible = not start_collapsed
	vb.add_child(body)
	var state := {"collapsed": start_collapsed}
	hdr_btn.pressed.connect(func() -> void:
		state["collapsed"] = not bool(state["collapsed"])
		for i in range(1, vb.get_child_count()):
			var ch := vb.get_child(i) as Control
			if ch == body and card_name in ["GoalsCard", "TrackerCard", "TripCard", "HarborCard", "StockCard", "MarketCard", "AnglerCard"]:
				continue # these cards use structured rows instead of the plain label
			ch.visible = not bool(state["collapsed"])
		chev.texture = HudIcons.get_icon("chevron_down" if bool(state["collapsed"]) else "chevron_up", ACCENT_ORANGE)
	)
	_cards[card_name] = body
	return body


func _set_card_summary(card_name: String, text: String) -> void:
	var lbl := _card_summaries.get(card_name, null) as Label
	if lbl != null:
		lbl.text = text


func _slim_chrome_style(pad_x: float = 8.0, pad_y: float = 4.0) -> StyleBoxFlat:
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.988, 0.969, 0.925, 0.94)
	csb.border_color = Color(0.80, 0.70, 0.55)
	csb.set_border_width_all(1)
	csb.border_width_bottom = 2
	csb.set_corner_radius_all(8)
	csb.content_margin_left = pad_x
	csb.content_margin_right = pad_x
	csb.content_margin_top = pad_y
	csb.content_margin_bottom = pad_y
	csb.shadow_color = Color(0.04, 0.10, 0.14, 0.14)
	csb.shadow_size = 6
	csb.shadow_offset = Vector2(0, 2)
	csb.anti_aliasing_size = 1.2
	return csb


## The first day opens the dock one button at a time (#243). A locked one lies
## flat, keeps its name and shows a small lock where its icon was.
func lock_dock_button(btn: Button, locked: bool, reason: String = "Finish your first day to open this.") -> void:
	btn.disabled = locked
	if locked and btn.has_meta("open_icon"):
		btn.tooltip_text = reason
	if locked == btn.has_meta("open_icon"):
		return
	if locked:
		btn.set_meta("open_icon", btn.icon)
		btn.set_meta("open_tooltip", btn.tooltip_text)
		btn.icon = HudIcons.get_icon("lock", INK_MUTED)
		btn.tooltip_text = reason
	else:
		btn.icon = btn.get_meta("open_icon") as Texture2D
		btn.tooltip_text = str(btn.get_meta("open_tooltip"))
		btn.remove_meta("open_icon")
		btn.remove_meta("open_tooltip")


## The look of a dock button that is locked: the shape stays, nothing to press.
func _style_locked_dock_button(btn: Button) -> void:
	var flat := (btn.get_theme_stylebox("normal") as StyleBoxFlat).duplicate() as StyleBoxFlat
	flat.bg_color = Color(0.80, 0.70, 0.55, 0.13)
	flat.set_border_width_all(0)
	flat.shadow_size = 0
	btn.add_theme_stylebox_override("disabled", flat)
	btn.add_theme_color_override("font_disabled_color", Color(INK_MUTED, 0.85))
	btn.add_theme_color_override("icon_disabled_color", Color(1.0, 1.0, 1.0, 0.8))


func _tighten_button_style(btn: Button, primary: bool, pad_x: float = 8.0, pad_y: float = -1.0) -> void:
	# Every state keeps the same margins, so nothing moves under the pointer. An
	# icon alone sits in the middle of its button, not at the left edge.
	if btn.text == "":
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if primary:
		_style_primary_button(btn)
		for st in BUTTON_STATES:
			var psb := btn.get_theme_stylebox(st) as StyleBoxFlat
			if psb != null:
				psb.content_margin_left = pad_x
				psb.content_margin_right = pad_x
				if pad_y >= 0.0:
					psb.content_margin_top = pad_y
					psb.content_margin_bottom = pad_y + 2.0
					psb.border_width_bottom = 1 if st.ends_with("pressed") else 2
		return
	var base := get_theme_stylebox("normal", "Button") as StyleBoxFlat
	if base == null:
		return
	for st in BUTTON_STATES + ["disabled"]:
		# The toggled-on look has no hover of its own in the theme.
		var src := get_theme_stylebox("pressed" if st == "hover_pressed" else st, "Button") as StyleBoxFlat
		if src == null:
			continue
		var dup := src.duplicate() as StyleBoxFlat
		dup.content_margin_left = pad_x
		dup.content_margin_right = pad_x
		if pad_y >= 0.0:
			dup.content_margin_top = pad_y
			dup.content_margin_bottom = pad_y + 1.0
			dup.border_width_bottom = 1 if st.ends_with("pressed") else 2
		btn.add_theme_stylebox_override(st, dup)


func _style_primary_button(btn: Button) -> void:
	style_primary(btn)


## The one orange button of a bar or card.
static func style_primary(btn: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = ACCENT_ORANGE
	normal.set_corner_radius_all(8)
	normal.border_width_bottom = 3
	normal.border_color = Color(0.529, 0.169, 0.031)
	normal.content_margin_left = 16.0
	normal.content_margin_right = 16.0
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	normal.anti_aliasing_size = 1.2
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = ACCENT_ORANGE.lightened(0.08)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = ACCENT_ORANGE_HOVER
	pressed.border_width_bottom = 1
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("hover_pressed", pressed)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(state, Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(0.36, 0.39, 0.40, 0.88))
	btn.add_theme_font_override("font", HarborKit.font_alfa())


## Starts hand fishing at a spot ("pier" or "boat"); the spot modal calls this.
## The clock waits while this HUD is hidden and goes on at the same speed after.
func choose_fishing(mode: String) -> void:
	go_fishing_requested.emit(mode)


## J and the dock: the Fish Journal tab.
func show_journal() -> void:
	_open_logbook(false)


## P: the Angler perk tab.
func show_angler() -> void:
	_open_logbook(true)


func _open_logbook(angler: bool) -> void:
	var panel := get_panel("journal") as FishJournalPanel
	if panel == null:
		return
	if _active_panel == "journal" and panel.is_open():
		if angler:
			panel.show_angler()
		else:
			panel.show_journal()
		return
	open_panel("journal")
	if angler:
		panel.show_angler()
	else:
		panel.show_journal()


func show_festival_outcome(outcome: Dictionary) -> void:
	present_modal(_modal.show_festival_outcome.bind(outcome))


func open_sea_chart() -> void:
	if _sea_chart == null or is_story_playing():
		return
	close_panel()
	get_viewport().gui_release_focus()
	if _sea_chart_backdrop != null:
		_sea_chart_backdrop.visible = true
	_sea_chart.open()


func close_sea_chart() -> void:
	if _sea_chart_backdrop != null:
		_sea_chart_backdrop.visible = false
	if _sea_chart != null and _sea_chart.visible:
		_sea_chart.close()


func toggle_sea_chart() -> void:
	if _sea_chart == null:
		return
	if _sea_chart.visible:
		close_sea_chart()
	else:
		open_sea_chart()


func is_sea_chart_open() -> bool:
	return _sea_chart != null and _sea_chart.visible


func show_crew_perk_choice(staff_id: String, level: int) -> void:
	if _modal == null:
		return
	_modal.show_crew_perk_choice(staff_id, level)


func _on_crew_level_up(info: Dictionary) -> void:
	var sid := str(info.get("staff_id", ""))
	var m_name := str(info.get("name", "Crew"))
	var new_lv := int(info.get("new_level", 1))
	if sid != "":
		_recent_crew_level_ups[sid] = new_lv
	show_toast(Loc.f("%s reached Level %d!", [m_name, new_lv]))
	var choices: Array = info.get("perk_choices", [])
	if not choices.is_empty():
		present_modal(_modal.show_crew_perk_choice.bind(sid, new_lv))
	_on_sim_changed()


## Tier construction finished: reveal modal, one toast and a refresh. Only the
## sim signal triggers this, so loading a save never pops the modal.
func _on_harbor_tier_completed(tier_info: Dictionary) -> void:
	tier_reveal_requested.emit(tier_info)
	var opened_plots: Array[String] = []
	var raw_plots: Variant = tier_info.get("unlocks_plots", [])
	if typeof(raw_plots) == TYPE_ARRAY:
		for raw_id in (raw_plots as Array):
			var plot := sim.get_plot(str(raw_id))
			if not plot.is_empty():
				opened_plots.append(Loc.f("Plot %s (%s)", [str(plot.get("label", "")), str(plot.get("name", ""))]))
	present_modal(_modal.show_tier_reveal.bind(tier_info.duplicate(true), opened_plots))
	show_toast(Loc.f("Harbor upgraded to %s!", str(tier_info.get("name", "the next tier"))))
	_on_sim_changed()


func _attach_card_box(hidden_lbl: Label, start_collapsed: bool = false) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.visible = not start_collapsed
	vb.add_theme_constant_override("separation", 4)
	hidden_lbl.get_parent().add_child(vb)
	return vb


func _clear_box(box: VBoxContainer) -> void:
	if box == null:
		return
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _kv_row(parent: Node, left_txt: String, right_txt: String, right_col: Color = Color(0.11, 0.17, 0.19)) -> void:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 4)
	parent.add_child(r)
	var l := Label.new()
	l.text = left_txt
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color(0.18, 0.24, 0.26))
	r.add_child(l)
	var v := Label.new()
	v.text = right_txt
	v.add_theme_font_override("font", HEADING_FONT)
	v.add_theme_font_size_override("font_size", 12)
	v.add_theme_color_override("font_color", right_col)
	r.add_child(v)


func _cached_flat_style(key: String, bg: Color, radius: int, pad_x: float = -1.0, pad_top: float = -1.0, pad_bot: float = -1.0) -> StyleBoxFlat:
	if _style_cache.has(key):
		return _style_cache[key] as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if pad_x >= 0.0:
		sb.content_margin_left = pad_x
		sb.content_margin_right = pad_x
	if pad_top >= 0.0:
		sb.content_margin_top = pad_top
	if pad_bot >= 0.0:
		sb.content_margin_bottom = pad_bot
	_style_cache[key] = sb
	return sb


func _card_bar(parent: Node, val: float, max_val: float, fill_col: Color) -> void:
	var bar := ProgressBar.new()
	bar.max_value = maxf(1.0, max_val)
	bar.value = clampf(val, 0.0, bar.max_value)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 4)
	var bg := _cached_flat_style("bar_bg", Color(0.88, 0.84, 0.76), 4)
	var fg := _cached_flat_style("bar_fg|" + fill_col.to_html(true), fill_col, 4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	parent.add_child(bar)


func _rebuild_trip_card() -> void:
	_clear_box(_trip_box)
	if _trip_box == null:
		return
	if sim.fleet.trips.is_empty():
		var idle := Label.new()
		idle.text = "All boats moored"
		idle.add_theme_font_size_override("font_size", 12)
		idle.add_theme_color_override("font_color", INK_MUTED)
		_trip_box.add_child(idle)
		return
	_kv_row(_trip_box, "At sea", Loc.f("%d of %d", [sim.fleet.trips.size(), sim.fleet.boats.size()]), HudIcons.TEAL)
	for i in range(mini(3, sim.fleet.trips.size())):
		var ti: Dictionary = sim.fleet.trips[i]
		var days_left := int(ti.get("days_remaining", 0))
		_kv_row(_trip_box, str(ti.get("boat_name", "Boat")), Loc.f("%dd", days_left), ACCENT_ORANGE)
	if sim.needs_owner_sea_day():
		var fish_prompt := Label.new()
		fish_prompt.text = "Press F to fish today"
		fish_prompt.add_theme_font_override("font", HEADING_FONT)
		fish_prompt.add_theme_font_size_override("font_size", 12)
		fish_prompt.add_theme_color_override("font_color", ACCENT_ORANGE)
		_trip_box.add_child(fish_prompt)


func _rebuild_harbor_card() -> void:
	_clear_box(_harbor_box)
	if _harbor_box == null:
		return
	var tier_num := sim.get_harbor_tier()
	var tier_count := maxi(sim.get_tiers().size(), tier_num)
	_kv_row(_harbor_box, Loc.f("Tier %d/%d", [tier_num, tier_count]), str(sim.get_tier_info(tier_num).get("name", "")), HudIcons.TEAL)
	if sim.is_constructing():
		var cons := sim.get_construction()
		var left := int(cons.get("days_left", 0))
		var tot := maxi(1, int(cons.get("days_total", 1)))
		var cname := str((cons.get("info", {}) as Dictionary).get("name", "Upgrade"))
		_kv_row(_harbor_box, Loc.f("Building %s", cname), Loc.f("%dd left", left), ACCENT_ORANGE)
		_card_bar(_harbor_box, float(tot - left), float(tot), ACCENT_ORANGE)
		return
	var next_info := sim.get_next_tier_info()
	if next_info.is_empty():
		var top_lbl := Label.new()
		top_lbl.text = "Max tier reached"
		top_lbl.add_theme_font_size_override("font_size", 12)
		top_lbl.add_theme_color_override("font_color", GOOD_GREEN)
		_harbor_box.add_child(top_lbl)
	elif bool(sim.can_upgrade_tier().get("ok", false)):
		_kv_row(_harbor_box, str(next_info.get("name", "Next")), "Ready", GOOD_GREEN)
	else:
		_kv_row(_harbor_box, Loc.f("Next: %s", str(next_info.get("name", "Next"))), _tier_shortfall(), INK_MUTED)


func _rebuild_stock_card(gc: Dictionary) -> void:
	_clear_box(_stock_box)
	if _stock_box == null:
		return
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 4)
	_stock_box.add_child(pips)
	var gcols := {"A": GOOD_GREEN, "B": Color(0.76, 0.56, 0.14), "C": ACCENT_ORANGE, "D": HudIcons.RED}
	for g in ["A", "B", "C", "D"]:
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var c: Color = gcols[g]
		var sb := _cached_flat_style("grade_pip|" + g, Color(c.r, c.g, c.b, 0.12), 6, 4.0, 0.0, 2.0)
		pc.add_theme_stylebox_override("panel", sb)
		var l := Label.new()
		l.text = Loc.f("%s %d", [g, int(gc.get(g, 0))])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_override("font", HEADING_FONT)
		l.add_theme_font_size_override("font_size", 12)
		l.add_theme_color_override("font_color", c)
		pc.add_child(l)
		pips.add_child(pc)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_stock_box.add_child(row)
	var s1 := Label.new()
	s1.text = Loc.f("Smoking %d", sim.processing_batches.size())
	s1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s1.add_theme_font_size_override("font_size", 12)
	s1.add_theme_color_override("font_color", INK_MUTED)
	row.add_child(s1)
	var s2 := Label.new()
	s2.text = Loc.f("Smoked %d", sim.smoked_stock.size())
	s2.add_theme_font_size_override("font_size", 12)
	s2.add_theme_color_override("font_color", INK_MUTED)
	row.add_child(s2)


func _rebuild_market_card() -> void:
	_clear_box(_market_box)
	if _market_box == null:
		return
	for b in sim.buyers:
		var bid := str(b["id"])
		var pct := int(round(sim.get_buyer_saturation_mult(bid) * 100.0))
		var short_name := Loc.t(str(b["name"]))
		_kv_row(_market_box, short_name, "%d%%" % pct, GOOD_GREEN if pct >= 85 else (HudIcons.GOLD.darkened(0.2) if pct >= 60 else HudIcons.RED))


func _rebuild_angler_card(level: int, xp_now: int, xp_span: int, points: int) -> void:
	_clear_box(_angler_box)
	if _angler_box == null:
		return
	_kv_row(_angler_box, Loc.f("Level %d", level), Loc.f("%d/%d XP", [xp_now, xp_span]) if level < SimAngler.MAX_LEVEL else "MAX", ACCENT_ORANGE if points > 0 else Color(0.11, 0.17, 0.19))
	_card_bar(_angler_box, float(xp_span if level >= SimAngler.MAX_LEVEL else xp_now), float(maxi(1, xp_span)), ACCENT_ORANGE)
	var gear_row := HBoxContainer.new()
	gear_row.add_theme_constant_override("separation", 6)
	_angler_box.add_child(gear_row)
	for pair in [["Rod", sim.gear.tier("rod")], ["Reel", sim.gear.tier("reel")], ["Line", sim.gear.tier("line")]]:
		var l := Label.new()
		l.text = Loc.f("%s T%d", [pair[0], int(pair[1])])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 12)
		l.add_theme_color_override("font_color", INK_MUTED)
		gear_row.add_child(l)


## Two short lines for the live Harbor card: tier and what is happening next.
func _harbor_card_text() -> String:
	var tier_num := sim.get_harbor_tier()
	var tier_count := maxi(sim.get_tiers().size(), tier_num)
	var info := sim.get_tier_info(tier_num)
	var tier_name := str(info.get("name", Loc.f("Tier %d", tier_num)))
	var lines: Array[String] = [Loc.f("Tier %d of %d: %s", [tier_num, tier_count, tier_name])]
	if sim.is_constructing():
		var cons := sim.get_construction()
		var cons_info: Dictionary = {}
		var raw_info: Variant = cons.get("info", {})
		if typeof(raw_info) == TYPE_DICTIONARY:
			cons_info = raw_info as Dictionary
		lines.append(Loc.f("Building %s (%d of %d days left)", [
			str(cons_info.get("name", "tier")), int(cons.get("days_left", 0)), int(cons.get("days_total", 0)),
		]))
		return Loc.join("\n", lines)
	var next_info := sim.get_next_tier_info()
	if next_info.is_empty():
		lines.append(Loc.f("Top tier: %s", tier_name))
	elif bool(sim.can_upgrade_tier().get("ok", false)):
		lines.append(Loc.f("Ready: build the %s", str(next_info.get("name", "next tier"))))
	else:
		lines.append(Loc.f("Next: %s (%s)", [str(next_info.get("name", "next tier")), _tier_shortfall()]))
	return Loc.join("\n", lines)


## The first unmet tier requirement in a few words, for the Harbor card.
func _tier_shortfall() -> String:
	for req: Dictionary in sim.get_tier_requirements():
		if bool(req.get("met", false)):
			continue
		var kind := str(req.get("kind", ""))
		if kind == "money":
			var short := maxf(0.0, float(req.get("required", 0.0)) - float(req.get("current", 0.0)))
			return Loc.f("$%d short", ceili(short))
		if kind == "reputation":
			return Loc.f("Rep %s needed", sim.layout.number_text(float(req.get("required", 0.0))))
		return Loc.f("%s needed", str(req.get("label", "requirement")))
	return "Upgrade available"


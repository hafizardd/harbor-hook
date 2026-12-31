class_name DevOverlay
extends CanvasLayer
## Compact opt-in QA / Developer Mode overlay (#220), toggled with F12.
## Only instantiated when DevMode.active() is true; excluded from player i18n
## and hidden automatically while Photo Mode is open.

## Where "Go To" puts the player on Skarra: ground x/z, as in WalkMap.
const SPOTS := {
	"Pier": Vector2(0.6, 3.1), "Town": Vector2(-1.4, -8.0),
	"Beach": Vector2(-14.2, 2.0), "Headland": Vector2(14.0, -5.8),
}
const PANEL_WIDTH := 336.0
const BG_COLOR := Color(0.08, 0.12, 0.15, 0.92)
const CARD_COLOR := Color(0.13, 0.19, 0.23, 0.95)
const BORDER_COLOR := Color(0.95, 0.56, 0.22, 0.85)
const TEXT_COLOR := Color(0.96, 0.95, 0.90)
const MUTED_COLOR := Color(0.70, 0.78, 0.82)
const ACCENT_COLOR := Color(0.98, 0.62, 0.24)
const GOOD_COLOR := Color(0.45, 0.88, 0.62)

var _scene: Node
var _root: Control
var _chip: Button
var _panel: PanelContainer
var _scroll: ScrollContainer
var _stats_lbl: Label
var _status_lbl: Label
var _open: bool = false
var _stats_timer: float = 0.0
var _moving: bool = false # on the way to another view or harbor


func _init() -> void:
	name = "DevOverlay"
	layer = 55
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(harbor_scene: Node) -> void:
	_scene = harbor_scene
	_build_ui()
	set_open(false)
	_refresh_stats()
	print("DevMode: active (press ` / ~ or F12, or click DEV button)")


func is_open() -> bool:
	return _open


func set_open(on: bool) -> void:
	_open = on
	if _panel != null:
		_panel.visible = on
	if _chip != null:
		_chip.text = "DEV [` / F12] v" if not on else "DEV [` / F12] x"
	if on:
		_refresh_stats()


func toggle() -> void:
	set_open(not _open)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	var is_f12 := key.keycode == KEY_F12 or key.physical_keycode == KEY_F12
	var is_tilde := key.keycode == KEY_QUOTELEFT or key.physical_keycode == KEY_QUOTELEFT
	if is_f12 or is_tilde:
		toggle()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible or not _open:
		return
	_stats_timer -= delta
	if _stats_timer <= 0.0:
		_stats_timer = 0.25
		_refresh_stats()


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "DevRoot"
	_root.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var anchor := VBoxContainer.new()
	anchor.name = "DevDock"
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.anchor_left = 1.0
	anchor.anchor_right = 1.0
	anchor.anchor_top = 0.0
	anchor.anchor_bottom = 0.0
	anchor.offset_left = -(PANEL_WIDTH + 14.0)
	anchor.offset_right = -14.0
	anchor.offset_top = 56.0
	anchor.offset_bottom = 680.0
	anchor.add_theme_constant_override("separation", 6)
	_root.add_child(anchor)

	var chip_row := HBoxContainer.new()
	chip_row.alignment = BoxContainer.ALIGNMENT_END
	chip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.add_child(chip_row)

	_chip = _make_btn("DEV [` / F12] v", toggle, true)
	_chip.name = "DevToggleChip"
	_chip.custom_minimum_size = Vector2(126, 28)
	chip_row.add_child(_chip)

	_panel = PanelContainer.new()
	_panel.name = "DevPanel"
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	_panel.add_theme_stylebox_override("panel", _box_style(BG_COLOR, BORDER_COLOR, 10, 10))
	anchor.add_child(_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	_panel.add_child(outer)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	outer.add_child(head)
	var title := Label.new()
	title.text = "Developer Mode (--dev)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", ACCENT_COLOR)
	head.add_child(title)
	var close_btn := _make_btn("Hide", func() -> void: set_open(false))
	close_btn.custom_minimum_size = Vector2(52, 22)
	head.add_child(close_btn)

	_stats_lbl = Label.new()
	_stats_lbl.name = "DevStats"
	_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_lbl.add_theme_font_size_override("font_size", 11)
	_stats_lbl.add_theme_color_override("font_color", MUTED_COLOR)
	outer.add_child(_stats_lbl)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(PANEL_WIDTH - 20.0, 440.0)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_force_pass_scroll_events = false
	outer.add_child(_scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	_scroll.add_child(body)

	_add_section(body, "Unlock", [
		["Unlock Everything", action_unlock_all],
		["Swap Plot Buildings", action_swap_buildings],
	], true)

	var places: Array = [["Skarra Isle", action_sail.bind(SimHarbor.HOME)]]
	for def in _sim().branches.defs:
		places.append([str(def["name"]), action_sail.bind(str(def["id"]))])
	for spot: String in SPOTS:
		places.append(["Walk: " + spot, action_walk_to.bind(spot)])
	_add_section(body, "Go To", places, true)

	var grounds: Array = []
	for ground: Dictionary in _sim().home.fleet.grounds:
		grounds.append([str(ground["name"]), action_fish_at.bind(str(ground["id"]))])
	_add_section(body, "Fish At", grounds, true)

	var legends: Array = []
	for leg in _sim().story.legends:
		legends.append([str(leg["name"]), action_fish_legend.bind(str(leg["id"]))])
	_add_section(body, "Events: Legendary Fish", legends)

	var fests: Array = []
	for fest in _sim().events.festivals:
		fests.append([str(fest["name"]), action_start_festival.bind(str(fest["id"]))])
	_add_section(body, "Events: Festivals", fests)

	var scenes: Array = []
	for cutscene_id: String in _sim().story.cutscenes:
		var full := str((_sim().story.cutscenes[cutscene_id] as Dictionary).get("title", cutscene_id))
		scenes.append([full.get_slice(": ", 1), action_play_cutscene.bind(cutscene_id)])
	_add_section(body, "Events: Story Scenes", scenes)

	_add_section(body, "Story & Endings", [
		["Finish Story Step", action_finish_story_step],
		["Play Ending A", action_play_ending.bind("A")],
		["Play Ending B", action_play_ending.bind("B")],
		["Play Ending C", action_play_ending.bind("C")],
	])

	_add_section(body, "Economy & Harbor", [
		["+$10,000", action_add_money],
		["Tier 1", func() -> void: action_set_tier(1)],
		["Tier 2", func() -> void: action_set_tier(2)],
		["Tier 3", func() -> void: action_set_tier(3)],
		["Tier 4", func() -> void: action_set_tier(4)],
		["Hire 2 Crew", action_hire_crew],
		["Toggle Smoker", action_toggle_smoker],
		["Toggle Cafe", func() -> void: action_toggle_project("pella_cafe")],
		["Toggle Light", func() -> void: action_toggle_project("lighthouse")],
	])

	_add_section(body, "Spoil Clock & Bell (#214)", [
		["Spawn A/B/D Crates", action_spawn_sample_crates],
		["Age Crates -1d", action_age_crates],
		["Jump 16:58 (Pre-Bell)", action_jump_pre_bell],
		["Ring Bell Now", action_ring_bell_now],
		["Gull Swoop", action_trigger_gull_swoop],
		["+1 Day", action_advance_day],
	])

	_add_section(body, "Fishing & Hauling (#215)", [
		["Test Post-Catch Haul", action_trigger_post_catch_haul],
		["Toggle Low Effects", action_toggle_low_effects],
		["Toggle Reduce Motion", action_toggle_reduce_motion],
	])

	_add_section(body, "Northgate & Sea Health (#216)", [
		["Prologue (Lv0)", func() -> void: action_set_story_state("prologue")],
		["Ch2 (Lv1)", func() -> void: action_set_story_state("ch2")],
		["Ch3 (Lv2)", func() -> void: action_set_story_state("ch3")],
		["Buyout (Lv3)", func() -> void: action_set_story_state("buyout")],
		["Ending A (Lv0)", func() -> void: action_set_story_state("ending_a")],
		["Look South Horizon", action_look_south],
		["Sea 100%", func() -> void: action_set_sea_health(100.0)],
		["Sea 70%", func() -> void: action_set_sea_health(70.0)],
		["Sea 45%", func() -> void: action_set_sea_health(45.0)],
	])

	_add_section(body, "Records & Town Life (#217)", [
		["Record: Cod 4.5kg", action_add_record_catch],
		["Morph: Gold Mack.", action_add_morph_catch],
		["Legend: Copperjaw", action_mount_legendary],
		["Set Cafe Special", action_set_cafe_special],
		["Open Town (T)", func() -> void: action_open_panel("town")],
		["Open Logbook (J)", func() -> void: action_open_panel("journal")],
	])

	_add_section(body, "Season & Weather", [
		["Spring", func() -> void: action_set_season(0)],
		["Summer", func() -> void: action_set_season(1)],
		["Autumn", func() -> void: action_set_season(2)],
		["Winter", func() -> void: action_set_season(3)],
		["Clear", func() -> void: action_set_weather("clear")],
		["Rain", func() -> void: action_set_weather("rain")],
		["Fog", func() -> void: action_set_weather("fog")],
		["Storm", func() -> void: action_set_weather("storm")],
	])

	_status_lbl = Label.new()
	_status_lbl.name = "DevStatus"
	_status_lbl.text = "Ready. Press ` (~) or F12 anytime to toggle."
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", GOOD_COLOR)
	outer.add_child(_status_lbl)


## The heading folds its buttons away; only the first sections start open.
func _add_section(parent: VBoxContainer, heading: String, buttons: Array, unfolded: bool = false) -> void:
	var sec := PanelContainer.new()
	sec.add_theme_stylebox_override("panel", _box_style(CARD_COLOR, Color(0.25, 0.34, 0.40, 0.7), 6, 6))
	parent.add_child(sec)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	sec.add_child(vb)

	var head := _make_btn("", Callable())
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.add_theme_color_override("font_color", ACCENT_COLOR)
	vb.add_child(head)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	vb.add_child(grid)
	var fold := func(open: bool) -> void:
		grid.visible = open
		head.text = ("-  " if open else "+  ") + heading
	head.pressed.connect(func() -> void: fold.call(not grid.visible))
	fold.call(unfolded)

	for spec: Variant in buttons:
		var pair := spec as Array
		var btn := _make_btn(str(pair[0]), pair[1] as Callable)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_text = true
		btn.tooltip_text = btn.text
		grid.add_child(btn)


func _make_btn(label_text: String, cb: Callable, accent: bool = false) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(0, 24)
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_color_override("font_color", Color(0.10, 0.14, 0.16) if accent else TEXT_COLOR)
	btn.add_theme_color_override("font_hover_color", Color(0.08, 0.12, 0.14) if accent else Color.WHITE)
	var base_bg := ACCENT_COLOR if accent else Color(0.20, 0.28, 0.33, 0.95)
	var hover_bg := ACCENT_COLOR.lightened(0.14) if accent else Color(0.27, 0.38, 0.44, 1.0)
	btn.add_theme_stylebox_override("normal", _box_style(base_bg, Color(0.35, 0.45, 0.52, 0.7), 5, 4))
	btn.add_theme_stylebox_override("hover", _box_style(hover_bg, ACCENT_COLOR, 5, 4))
	btn.add_theme_stylebox_override("pressed", _box_style(ACCENT_COLOR.darkened(0.1), ACCENT_COLOR, 5, 4))
	if cb.is_valid():
		btn.pressed.connect(cb)
	return btn


func _box_style(bg: Color, border: Color, radius: int, pad: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad)
	sb.content_margin_right = float(pad)
	sb.content_margin_top = float(pad)
	sb.content_margin_bottom = float(pad)
	return sb


func _set_status(msg: String) -> void:
	if _status_lbl != null:
		_status_lbl.text = msg
	_refresh_stats()


func _refresh_stats() -> void:
	if _stats_lbl == null:
		return
	var sim := _sim()
	var tod := _tod()
	var fps := Engine.get_frames_per_second()
	var draws := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var clock_str := tod.get_clock_string() if tod != null else "--:--"
	var ch := sim.story.chapter if sim != null and sim.story != null else "-"
	var sea := int(round(sim.ecology.get_sea_health())) if sim != null and sim.ecology != null else 100
	var crates := sim.cold_store.size() if sim != null else 0
	var tier := sim.get_harbor_tier() if sim != null else 1
	_stats_lbl.text = "FPS: %d  Draws: %d  Clock: %s\nTier %d  Ch: %s  Sea: %d%%  Crates: %d" % [
		fps, draws, clock_str, tier, ch, sea, crates,
	]


# --- Scene accessors ---

func _sim() -> HarborSim:
	return _scene.get("sim") as HarborSim if _scene != null else null


func _tod() -> TimeOfDay:
	return _scene.get_node_or_null("TimeOfDay") as TimeOfDay if _scene != null else null


func _hud() -> HarborHUD:
	return _scene.get_node_or_null("HUD/HarborHUD") as HarborHUD if _scene != null else null


func _diorama() -> HarborDiorama:
	return _scene.get_node_or_null("HarborWorld/HarborDiorama") as HarborDiorama if _scene != null else null


func _harbor_set() -> HarborSet:
	return _scene.get_node_or_null("HarborWorld/HarborSet") as HarborSet if _scene != null else null


func _cam() -> DioramaCamera:
	return _scene.get("camera_rig") as DioramaCamera if _scene != null else null


func _walk() -> HarborWalk:
	return _scene.call("get_walk") as HarborWalk if _scene != null else null


func _settings() -> Node:
	return get_node_or_null("/root/Settings")


# --- QA Actions ---

func action_add_money() -> void:
	var sim := _sim()
	if sim == null:
		return
	sim.company.add_money(10000.0)
	_sync_all("Added $10,000 (cash: $%.0f)" % sim.company.money)


func action_unlock_all() -> void:
	var sim := _sim()
	if sim == null:
		return
	_end_tutorial()
	SimDevUnlock.open_all(sim)
	_sync_places()
	var left := SimDevUnlock.closed(sim)
	_sync_all("Everything is open. Your story stays where it was." if left.is_empty() else "Still closed: " + ", ".join(left))


## Skarra has four plots for seven buildings and a branch has one for three.
func action_swap_buildings() -> void:
	var sim := _sim()
	if sim == null:
		return
	if not SimDevUnlock.closed(sim).is_empty():
		_set_status("Press Unlock Everything first.")
		return
	_sync_all("On the plots now: %s." % ", ".join(SimDevUnlock.show_other_buildings(sim)))


# --- Go anywhere ---

func action_sail(harbor_id: String) -> void:
	if await _go_to_harbor(harbor_id):
		_set_status("You are at %s." % _sim().view_harbor().name)


func action_walk_to(spot: String) -> void:
	if not await _go_to_harbor(SimHarbor.HOME):
		return
	_end_tutorial()
	var walk := _walk()
	var at: Vector2 = SPOTS[spot]
	var stand := walk.map.nearest_stand(at.x, at.y, 3.0)
	walk.set_on_foot(true, true)
	walk.walker.place(stand if stand != Vector2.INF else at)
	walk.sync()
	_set_status("On foot: %s." % spot)


## A day of hand fishing on any ground, all its depths included.
func action_fish_at(ground_id: String, legend_id: String = "") -> void:
	var sim := _sim()
	if sim == null:
		return
	var ground: Dictionary = sim.home.fleet.grounds_by_id[ground_id]
	if not await _go_to_harbor(str(ground.get("harbor", SimHarbor.HOME)), true):
		return
	_end_tutorial()
	if await _go_view("fishing", {"mode": "boat", "dev_spot": {"ground": ground_id, "legend": legend_id}}):
		_set_status("Fishing at %s." % str(ground["name"]))
		set_open(false) # out of the way of what it started


func action_fish_legend(legend_id: String) -> void:
	var sim := _sim()
	if sim == null:
		return
	var leg := sim.story.get_legend(legend_id)
	await action_fish_at(str((leg["grounds"] as Array)[0]), legend_id)


## Closes what is open and brings that harbor on screen. False when it cannot now.
## `passing` keeps the talk of a first visit for the day the player stays.
func _go_to_harbor(harbor_id: String, passing: bool = false) -> bool:
	var sim := _sim()
	var hud := _hud()
	if sim == null or hud == null or _moving:
		return false
	if hud.is_story_playing() or hud.is_modal_open():
		_set_status("Finish the scene or window on screen first.")
		return false
	hud.close_panel()
	hud.close_sea_chart()
	sim.branches.unlock_branch(harbor_id)
	var fishing := _cam().mode == DioramaCamera.ViewMode.FISHING
	if sim.view_harbor().id == harbor_id and not fishing:
		return true
	var harbor := sim.get_harbor(harbor_id)
	var visited := harbor.visited
	harbor.visited = visited or passing
	var there: bool = await _go_view("diorama", {"harbor": harbor_id})
	if passing:
		harbor.visited = visited
	return there


## This file is read before the autoloads exist, so the router comes from the tree.
func _go_view(view: String, params: Dictionary) -> bool:
	var router := get_node("/root/SceneRouter")
	if _moving or not bool(router.call("go_to", view, params)):
		_set_status("Wait until the view stops moving.")
		return false
	_moving = true
	await Signal(router, "transition_finished")
	_moving = false
	return true


func _end_tutorial() -> void:
	var hud := _hud()
	if hud != null and hud.guide != null:
		hud.guide.skip()


# --- Events ---

## Jumps ahead to the festival's day and opens it as a new morning would.
func action_start_festival(festival_id: String) -> void:
	var sim := _sim()
	if sim == null or not await _go_to_harbor(SimHarbor.HOME):
		return
	_end_tutorial()
	var fest := sim.festivals.get_def(festival_id)
	var now := SimAgenda.today(sim)
	var ahead := posmod(SimAgenda.day_number(1, SimCalendar.SEASONS.find(str(fest["season"])), int(fest["day"])) - now, SimAgenda.YEAR_DAYS)
	var date := SimAgenda.date_of(now + ahead)
	sim.calendar.total_days += ahead
	sim.calendar.year = date[0]
	sim.calendar.season_index = date[1]
	sim.calendar.day_of_season = date[2]
	sim.weather._sync_from_calendar()
	sim.weather_changed.emit(sim.weather.get_state_info())
	_scene.call("_sync_season")
	sim.festivals.joined.erase(festival_id)
	sim.upgrades_changed.emit()
	if bool(fest.get("contest", false)):
		sim.festival_ready.emit(sim.get_festival_rivals())
	else:
		sim.festival_opened.emit(sim.festivals.today())
	_sync_all("%s, %s." % [str(fest["name"]), sim.calendar.get_date_string()])
	set_open(false)


func action_play_cutscene(cutscene_id: String) -> void:
	if not await _go_to_harbor(SimHarbor.HOME):
		return
	_end_tutorial()
	_sim().story.request_cutscene(cutscene_id)
	_set_status("Playing %s." % cutscene_id)
	set_open(false)


func action_finish_story_step() -> void:
	if not await _go_to_harbor(SimHarbor.HOME):
		return
	_end_tutorial()
	var title := _sim().quests.debug_finish_story_step()
	_sync_all("No story step is active." if title == "" else "Finished: %s" % title)


## Sets the harbor up for that ending and lets the council vote (or sells the bay).
func action_play_ending(ending_id: String) -> void:
	var sim := _sim()
	if sim == null or not await _go_to_harbor(SimHarbor.HOME):
		return
	_end_tutorial()
	sim.quests.on_hold = true
	sim.story.buyout_accepted = false
	sim.story.ending_reached = ""
	if ending_id == "C":
		sim.story.accept_buyout()
	else:
		for project: Dictionary in sim.town.projects:
			sim.town.set_project_open(str(project["id"]), true)
		sim.company.reputation = SimCompany.MAX_REPUTATION if ending_id == "A" else 3.0
		action_set_sea_health(100.0 if ending_id == "A" else 40.0)
		sim.story.trigger_council_vote()
	sim.quests.on_hold = false
	_sync_all("Ending %s." % sim.story.ending_reached)
	set_open(false)


func action_set_tier(tier: int) -> void:
	var sim := _sim()
	if sim == null:
		return
	sim.debug_set_tier(clampi(tier, 1, 4))
	var cam := _cam()
	if cam != null:
		cam.set_tier(sim.get_harbor_tier(), false)
	_sync_all("Harbor tier set to %d." % sim.get_harbor_tier())


func action_hire_crew() -> void:
	var sim := _sim()
	if sim == null:
		return
	if sim.company.money < 500.0:
		sim.company.add_money(1000.0)
	var hired := 0
	for m: Dictionary in sim.get_available_staff():
		if hired >= 2:
			break
		var r := sim.hire_staff(str(m.get("id", "")))
		if bool(r.get("ok", false)):
			hired += 1
	_sync_all("Hired %d crew (total: %d)." % [hired, sim.hired_staff.size()])


func action_toggle_smoker() -> void:
	var sim := _sim()
	if sim == null:
		return
	if not sim.smoker_unlocked:
		if sim.company.money < 200.0:
			sim.company.add_money(300.0)
		sim.unlock_smoker()
		_sync_all("Smokehouse unlocked.")
	else:
		sim.home.layout.smoker_unlocked = false
		sim.upgrades_changed.emit()
		_sync_all("Smokehouse hidden.")


func action_toggle_project(project_id: String) -> void:
	var sim := _sim()
	if sim == null or sim.town == null:
		return
	var open := sim.town.toggle_project(project_id)
	_sync_all("%s: %s" % [project_id, "OPEN" if open else "CLOSED"])


func action_spawn_sample_crates() -> void:
	var sim := _sim()
	if sim == null:
		return
	var specs: Array = [
		["cod", "Cod", "A", 4, 24.0],
		["mackerel", "Mackerel", "B", 2, 18.0],
		["herring", "Herring", "D", 1, 10.0],
	]
	for spec: Variant in specs:
		var a := spec as Array
		sim.cold_store.append({
			"id": sim.next_id(),
			"species_id": str(a[0]),
			"species_name": str(a[1]),
			"grade": str(a[2]),
			"qty": 2,
			"weight_kg": 3.2,
			"morph": "normal",
			"base_price": int(a[4]),
			"days_until_spoil": int(a[3]),
			"days_in_store": 0,
			"hand_caught": true,
			"alive": false,
			"cost_basis": 0.0,
		})
	var d := _diorama()
	if d != null:
		d.sync_crates()
	_sync_all("Spawned Fresh A (4d), Aging B (2d), Stale D (1d) crates.")


func action_age_crates() -> void:
	var sim := _sim()
	if sim == null:
		return
	var order: Array[String] = ["A", "B", "C", "D"]
	for raw: Variant in sim.cold_store:
		var c: Dictionary = raw as Dictionary
		var days := maxi(1, int(c.get("days_until_spoil", 2)) - 1)
		c["days_until_spoil"] = days
		c["days_in_store"] = int(c.get("days_in_store", 0)) + 1
		if days <= 1:
			var gi := order.find(str(c.get("grade", "B")))
			if gi >= 0 and gi < order.size() - 1:
				c["grade"] = order[gi + 1]
	var d := _diorama()
	if d != null:
		d.sync_crates()
	_sync_all("Aged %d crate(s) by -1d." % sim.cold_store.size())


func action_jump_pre_bell() -> void:
	var tod := _tod()
	var hud := _hud()
	if tod == null:
		return
	var bell_t: float = float(tod.get("AUCTION_BELL_TIME")) if tod.get("AUCTION_BELL_TIME") != null else 0.61
	tod.set_time(bell_t - 0.008)
	if hud != null and hud.is_clock_stopped():
		hud.set_speed(2)
	_set_status("Jumped to %s (pre-bell); wait ~2s for 17:05 bell." % tod.get_clock_string())


func action_ring_bell_now() -> void:
	var tod := _tod()
	var sim := _sim()
	if sim != null and sim.cold_store.is_empty():
		action_spawn_sample_crates()
	if tod != null and tod.has_signal("auction_bell_rung"):
		tod.emit_signal("auction_bell_rung")
		_set_status("Emitted auction_bell_rung.")
	else:
		_set_status("auction_bell_rung signal not present on this branch.")


func action_trigger_gull_swoop() -> void:
	var hs := _harbor_set()
	if hs == null:
		return
	var ok := false
	if hs.has_method("set_crate_interest"):
		ok = bool(hs.call("trigger_gull_steal", true))
	else:
		ok = bool(hs.call("trigger_gull_steal"))
	_set_status("Gull swoop triggered." if ok else "No gull available to swoop right now.")


func action_advance_day() -> void:
	var hud := _hud()
	if hud != null:
		hud.advance_day()
		_set_status("Advanced +1 day.")


func action_trigger_post_catch_haul() -> void:
	var sim := _sim()
	var d := _diorama()
	if sim == null or d == null:
		return
	if sim.hired_staff.is_empty():
		action_hire_crew()
	if d.has_method("queue_post_catch_hauls"):
		var grades: Array[String] = ["A", "B", "A"]
		var n: int = int(d.call("queue_post_catch_hauls", grades))
		_set_status("Queued %d post-catch haul task(s)." % n)
	else:
		_set_status("queue_post_catch_hauls not present on this branch.")


func action_toggle_low_effects() -> void:
	var st := _settings()
	if st == null:
		return
	var next := "high" if bool(st.call("is_low_effects")) else "low"
	st.call("set_value", "video/effects_quality", next, false)
	var d := _diorama()
	if d != null:
		d.sync_crates()
	_set_status("Effects quality: %s" % next.to_upper())


func action_toggle_reduce_motion() -> void:
	var st := _settings()
	if st == null:
		return
	var next := not bool(st.call("is_reduce_motion"))
	st.call("set_reduce_motion", next, false)
	_set_status("Reduce motion: %s" % ("ON" if next else "OFF"))


func action_set_story_state(preset: String) -> void:
	var sim := _sim()
	if sim == null or sim.story == null:
		return
	match preset:
		"prologue":
			sim.story.ending_reached = ""
			sim.story.buyout_accepted = false
			sim.story.chapter = "prologue"
			sim.story.active_chapter = ""
			sim.story.completed_chapters.clear()
		"ch2":
			sim.story.ending_reached = ""
			sim.story.buyout_accepted = false
			sim.story.chapter = "ch2"
			sim.story.active_chapter = "ch2_active"
			sim.story.completed_chapters["ch1"] = true
		"ch3":
			sim.story.ending_reached = ""
			sim.story.buyout_accepted = false
			sim.story.chapter = "ch3"
			sim.story.active_chapter = "ch3_active"
			sim.story.completed_chapters["ch1"] = true
			sim.story.completed_chapters["ch2"] = true
		"buyout":
			sim.story.buyout_accepted = true
			sim.story.ending_reached = "C"
		"ending_a":
			sim.story.buyout_accepted = false
			sim.story.ending_reached = "A"
	if _scene != null and _scene.has_method("_sync_northgate"):
		_scene.call("_sync_northgate")
	_sync_all("Story state -> %s (turn camera south to view horizon)." % preset)


func action_set_sea_health(pct: float) -> void:
	var sim := _sim()
	if sim == null or sim.ecology == null:
		return
	sim.ecology.ensure_initialized()
	for gid: Variant in sim.ecology.stock.keys():
		var gmap: Dictionary = sim.ecology.stock[gid] as Dictionary
		for sp_id: Variant in gmap.keys():
			gmap[sp_id] = clampf(pct, 0.0, 100.0)
	if _scene != null and _scene.has_method("_sync_northgate"):
		_scene.call("_sync_northgate")
	_sync_all("All grounds set to %.0f%% sea health." % pct)


func action_look_south() -> void:
	var cam := _cam()
	if cam == null:
		return
	# Face south (+Z) at far zoom so the open sea horizon and trawlers are centered.
	while cam.yaw_step != 2:
		cam.rotate_step(1)
	while cam.zoom_index < cam.zoom_steps.size() - 1:
		cam.step_zoom(1)
	_set_status("Camera turned south (yaw 225, far zoom).")


func action_add_record_catch() -> void:
	var sim := _sim()
	if sim == null:
		return
	var res := CatchResult.new()
	res.location = "pier"
	res.season = sim.get_season()
	res.catches.append({
		"species_id": "cod",
		"species_name": "Cod",
		"weight_kg": 4.5,
		"length_cm": 72.0,
		"grade": "A",
		"base_price": 24,
		"xp": 15,
		"hand_caught": true,
		"morph": "normal",
		"lure_id": "jig",
	})
	sim.home.inventory.ingest_catch_result(res)
	_sync_all("Logged 4.50 kg Cod record.")


func action_add_morph_catch() -> void:
	var sim := _sim()
	if sim == null:
		return
	var res := CatchResult.new()
	res.location = "pier"
	res.season = sim.get_season()
	res.catches.append({
		"species_id": "mackerel",
		"species_name": "Mackerel",
		"weight_kg": 1.4,
		"length_cm": 42.0,
		"grade": "A",
		"base_price": 18,
		"xp": 18,
		"hand_caught": true,
		"morph": "golden",
		"lure_id": "spoon",
	})
	sim.home.inventory.ingest_catch_result(res)
	_sync_all("Logged Golden Mackerel morph.")


func action_mount_legendary() -> void:
	var sim := _sim()
	if sim == null or sim.aquarium == null:
		return
	sim.aquarium.mount_trophy({
		"species_id": "old_copperjaw",
		"species_name": "Old Copperjaw",
		"weight_kg": 18.4,
		"length_cm": 122.0,
		"morph": "normal",
	})
	_sync_all("Mounted Old Copperjaw (18.40 kg) legendary trophy.")


func action_set_cafe_special() -> void:
	var sim := _sim()
	if sim == null or sim.kitchen == null:
		return
	sim.kitchen.special = "grilled_mackerel"
	_sync_all("Cafe special set to grilled_mackerel.")


func action_open_panel(panel_id: String) -> void:
	var hud := _hud()
	if hud != null:
		hud.open_panel(panel_id)
		_set_status("Opened panel: %s" % panel_id)


func action_set_season(season_idx: int) -> void:
	var sim := _sim()
	if sim == null:
		return
	sim.calendar.season_index = clampi(season_idx, 0, SimCalendar.SEASONS.size() - 1)
	if _scene != null and _scene.has_method("_sync_season"):
		_scene.call("_sync_season")
	_sync_all("Season set to %s." % sim.get_season().capitalize())


func action_set_weather(state_id: String) -> void:
	var sim := _sim()
	if sim == null or sim.weather == null:
		return
	sim.weather.set_override(sim.calendar.total_days, state_id)
	sim.weather._sync_from_calendar()
	sim.weather_changed.emit(sim.weather.get_state_info())
	_sync_all("Weather set to %s." % state_id)


## The camera and the maps learn about new land and places.
func _sync_places() -> void:
	var hud := _hud()
	if hud != null and hud.map_guide != null:
		hud.map_guide.forget()


func _sync_all(msg: String) -> void:
	var d := _diorama()
	if d != null:
		d.sync_all()
	var hud := _hud()
	if hud != null:
		hud.refresh()
	_set_status(msg)

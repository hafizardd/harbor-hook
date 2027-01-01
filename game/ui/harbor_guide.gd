class_name HarborGuide
extends Control
## Gunnar's guide (PLAN §0d, PR 5): walks a new harbor through its first day,
## one step at a time, with a ring around the real button and a marker on the
## real place. Afterwards it shows each first-time tip once.
##
## Steps and tips are data (data/tutorial.json). A step says why in one line and
## lists what to do ("do"): each action has pictures of its keys and is ticked off
## when its "until" is true. While fishing the card shows the moment instead, with
## a moving picture of it (GuideDemo). A step ends when its quest is done, when
## its event happens, or when its button is pressed. The step index
## is a story flag, so it is saved with the harbor. Seen tips are a setting, so
## a second harbor does not repeat them.

const DATA_PATH := "res://data/tutorial.json"
const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const FINISHED := -1
const CARD_WIDTH := 336.0
## Looking up the target again is a tree search, so not every frame.
const SCAN_TIME := 0.15
## The first fish give a learner this much more time to strike.
const LEARNER_BITE_PATIENCE := 2.5
## News waits this long at most for the player to read what Gunnar says.
const SPEAKING_TIME := 6.0
## These panels fill the screen, so the card moves up into the top bar.
const WIDE_PANELS: Array[String] = ["journal", "chart"]
const FISHING_KEYS := {
	FishingController.State.READ: "cast",
	FishingController.State.CAST: "cast",
	FishingController.State.RETRIEVE: "reel",
	FishingController.State.STRIKE: "strike",
	FishingController.State.FIGHT: "fight",
}
const FISH_TO_CATCH := 3
## The panel a step is about.
const PANEL_OF_STEP := {"catch": "fish", "sell": "market", "talk": "town", "hire": "staff", "sail": "trip"}
## The rest of the screen dims this long when the card points at something new.
const SPOT_TIME := 1.8
const SPOT_DIM := 0.42
## From the button to the paper tag, tail included.
const TAG_GAP := 18.0
const BIG_TARGET := 60.0

var sim: HarborSim
var hud: HarborHUD
var fishing: Fishing3D
var camera_rig: DioramaCamera
var diorama: HarborDiorama

## Finds the top of a "place" of a step that is a person ("npc:gunnar"); set by HarborWalk.
var place_finder: Callable = Callable()
var _pointer_turn: float = 0.0
var _steps: Array = []
var _tips: Array = []
## Replayed on request: the quests are long done, so every step has a Next.
var _replay: bool = false
var _tip: Dictionary = {}
var _tip_queue: Array[Dictionary] = []
var _pots_seen: Array[int] = [0, 0] # pots owned, strings in the water
var _shown_tips: Dictionary = {} # once per visit, also when not confirmed
var _last_panel: String = ""
var _target: Control
var _scan_t: float = 0.0
var _time: float = 0.0
var _sig: String = ""
var _said_at: float = 0.0
var _did: Dictionary = {} # "until" -> true for what happens once ("turned", "paused")
var _all_done_t: float = 0.0
var _spot_t: float = 0.0
var _nudge_t: float = 0.0
var _lock_sig: String = ""
var _nudge_tween: Tween

var _wrap: MarginContainer
var _card: PanelContainer
var _portrait_frame: PanelContainer
var _row: HBoxContainer
var _col: VBoxContainer
var _head: HBoxContainer
var _count_lbl: Label
var _title_lbl: Label
var _text_lbl: Label
var _note_lbl: Label
var _actions: VBoxContainer
var _demo: GuideDemo
var _buttons: HBoxContainer
var _next_btn: Button
var _skip_btn: Button


static func load_data() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("HarborGuide: invalid JSON in %s" % DATA_PATH)
		return {}
	return parsed as Dictionary


func setup(p_sim: HarborSim, p_hud: HarborHUD, p_fishing: Fishing3D, p_rig: DioramaCamera, p_diorama: HarborDiorama) -> void:
	sim = p_sim
	hud = p_hud
	fishing = p_fishing
	camera_rig = p_rig
	diorama = p_diorama
	name = "HarborGuide"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var data := load_data()
	_steps = data.get("steps", []) as Array
	_tips = data.get("tips", []) as Array
	_build_card(str(data.get("speaker", "Gunnar")), str(data.get("portrait", "")))
	hud.guide = self
	# "Show all tips again" on the Help page also counts for this visit.
	get_node("/root/Settings").connect("changed", func(key: String, value: Variant) -> void:
		if key == "help/seen_tips" and str(value) == "":
			_shown_tips.clear()
	)

	camera_rig.yaw_step_changed.connect(func(_i: int, _deg: float) -> void: _did["turned"] = true)
	camera_rig.zoom_step_changed.connect(func(_i: int, _height: float) -> void: _did["zoomed"] = true)

	sim.day_advanced.connect(func(_i: Dictionary) -> void:
		on_event("day")
		if is_running() and str(current_step().get("event", "")) == "boat_home" and sim.fleet.trips.is_empty():
			on_event("boat_home")
		if sim.needs_owner_sea_day():
			on_event("sea_day")
		if sim.angler.perk_points() > 0:
			on_event("perk_point")
		if _can_buy_gear():
			on_event("gear")
	)
	sim.spoil_occurred.connect(func(ev: Array[Dictionary]) -> void:
		if not ev.is_empty():
			on_event("spoil")
	)
	sim.unlocks_opened.connect(func(_d: Array[Dictionary]) -> void: on_event("unlocks"))
	sim.crew_level_up.connect(func(_i: Dictionary) -> void: on_event("crew_level"))
	sim.town_changed.connect(func(project_id: String, open: bool) -> void:
		if open and project_id == SimKitchen.PROJECT:
			on_event("kitchen")
	)
	sim.pots_changed.connect(_on_pots_changed)
	sim.pots_ready.connect(func(_i: Dictionary) -> void: on_event("pot_ready"))
	_pots_seen = [sim.pots.owned, sim.pots.strings.size()]
	sim.weather_changed.connect(func(_i: Dictionary) -> void:
		if sim.weather.current_state == "storm":
			on_event("storm")
	)


## The first better piece is open and there is money for it.
func _can_buy_gear() -> bool:
	for slot in SimGear.SLOTS:
		if sim.gear.tier(slot) > 1:
			return false
	return SimGear.SLOTS.any(func(slot: String) -> bool:
		return sim.unlocks.is_open("%s:2" % slot) and sim.company.money >= float(sim.gear.price(slot, 2)))


## The first pot is taught one thing at a time: where it goes, when to come back,
## and what it was worth.
func _on_pots_changed() -> void:
	var now: Array[int] = [sim.pots.owned, sim.pots.strings.size()]
	if now[1] > _pots_seen[1]:
		if str(_tip.get("event", "")) == "pot_bought":
			confirm_tip() # done, so it was read
		on_event("pot_set")
	elif now[0] > _pots_seen[0]:
		on_event("pot_bought")
	elif now[1] < _pots_seen[1] and bool(sim.story.get_flag(SimPots.LEARNED_FLAG, false)):
		on_event("pot_hauled")
	_pots_seen = now


# --- First day ---

func step_index() -> int:
	return int(sim.story.get_flag(SimStory.TUTORIAL_FLAG, FINISHED))


func is_running() -> bool:
	var i := step_index()
	return i >= 0 and i < _steps.size()


func current_step() -> Dictionary:
	return _steps[step_index()] as Dictionary if is_running() else {}


func is_replay() -> bool:
	return _replay


## True during a mandatory first-day tour (never during a Help-page replay). The
## last step says that everything is open, so there it is.
func is_locked() -> bool:
	return is_running() and not _replay and step_index() < _steps.size() - 1


## The first day keeps the clock stopped, and Pause locked, up to the step about time.
func holds_clock() -> bool:
	return is_locked() and step_id() != "day"


func step_id() -> String:
	return str(current_step().get("id", ""))


## Dock button allow-list during the mandatory tour (#243).
func allows_dock(pid: String) -> bool:
	if not is_locked():
		return true
	match step_id():
		"catch":
			return pid == "fish"
		"sell":
			return pid == "market"
		"talk":
			return pid == "town"
		"hire":
			return pid == "staff"
		"sail":
			return pid == "trip" or pid == "chart"
		_:
			return false


## Harbor shortcut allow-list during the mandatory tour (#243).
func allows_key(keycode: Key) -> bool:
	if not is_locked():
		return true
	if keycode == KEY_ESCAPE:
		return true
	match step_id():
		"catch":
			return keycode == KEY_F
		"sell":
			return keycode == KEY_X
		"talk":
			return keycode == KEY_T
		"hire":
			return keycode == KEY_C
		"sail":
			return keycode == KEY_Z or keycode == KEY_M
		"day":
			return keycode == KEY_SPACE
		_:
			return false


## 3D building click allow-list during the mandatory tour (#243).
func allows_place(hitbox_name: String) -> bool:
	if not is_locked():
		return true
	var want := str(current_step().get("place", ""))
	return want != "" and want == hitbox_name


## What the step's place opens: the panel the step waits for, else its own action.
func place_action(action: String) -> String:
	for todo: Dictionary in todo_of(current_step()):
		var until := str(todo.get("until", ""))
		if until.begins_with("panel:"):
			return until.trim_prefix("panel:")
	return action


## The player did something a step may wait for, such as "walked".
func note(what: String) -> void:
	_did[what] = true


## The step is done by walking there: on foot, or because its panel's place is new.
func _on_foot(step: Dictionary) -> bool:
	return sim.talk.on_foot or (step.has("place") and not hud.is_panel_known(str(PANEL_OF_STEP.get(str(step.get("id", "")), ""))))


## What a step asks for; on foot some steps ask for something else.
func todo_of(step: Dictionary) -> Array:
	if _on_foot(step) and step.has("do_foot"):
		return step["do_foot"] as Array
	return step.get("do", []) as Array


## Fishing End Day stays locked during the Catch step until 3 fish are caught (#243).
func allows_fishing_finish() -> bool:
	if not is_locked() or step_id() != "catch":
		return true
	return _fish_in_hand() >= FISH_TO_CATCH


## During Hire, only Mira Solis can be hired unless an older save no longer has her on the board (#243).
func allows_hire_candidate(cand_id: String) -> bool:
	if not is_locked() or step_id() != "hire":
		return true
	if cand_id == "mira_solis":
		return true
	if sim != null and sim.crew != null:
		var mira_available := false
		for c: Dictionary in sim.crew.get_available_staff():
			if str(c.get("id", "")) == "mira_solis":
				mira_available = true
				break
		if not mira_available:
			for c: Dictionary in sim.crew.get_hiring_board():
				if str(c.get("id", "")) == "mira_solis":
					mira_available = true
					break
		if not mira_available:
			return true # older-save safety: never get stuck if Mira is already hired/absent
	return false


## Nudges the guide card and flashes the ring when a blocked input is attempted (#243).
func nudge() -> void:
	_nudge_t = 0.55
	_spot_t = SPOT_TIME
	queue_redraw()
	if _card == null or not _card.visible or HudMotion.is_reduced(self):
		return
	if _nudge_tween != null and _nudge_tween.is_valid():
		_nudge_tween.kill()
	var base_x := _card.position.x
	_nudge_tween = _card.create_tween()
	_nudge_tween.tween_property(_card, "position:x", base_x - 8.0, 0.06)
	_nudge_tween.tween_property(_card, "position:x", base_x + 6.0, 0.06)
	_nudge_tween.tween_property(_card, "position:x", base_x, 0.06)


## Starts the first day from the top. `replay`: on request, in a harbor that is
## past it, so steps no longer wait for their quests.
func start(replay: bool = false) -> void:
	_replay = replay
	_drop_tip()
	_did.clear()
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, 0)
	_lock_sig = ""
	_sync_locks()


func skip() -> void:
	if not is_running():
		return
	var held := holds_clock()
	_finish()
	if held:
		hud.set_speed(1)
	hud.show_toast("Gunnar's notes are in the harbor menu (Esc) under Help.")


func next_step() -> void:
	if not is_running():
		return
	var held := holds_clock()
	var i := step_index() + 1
	if i >= _steps.size():
		_finish()
	else:
		sim.story.set_flag(SimStory.TUTORIAL_FLAG, i)
	if held and not holds_clock():
		hud.set_speed(1) # "Stop the clock" needs a clock that runs
	_did.clear()
	_all_done_t = 0.0
	_scan_t = 0.0
	_lock_sig = ""
	_sync_locks()


func _finish() -> void:
	_replay = false
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, FINISHED)
	_lock_sig = ""
	_sync_locks()


## Syncs dock button locks, lock icons, and clock controls in O(1) when step/lock changes (#243).
func _sync_locks() -> void:
	if hud == null:
		return
	var locked := is_locked()
	var sid := step_id() if locked else ""
	var fish_ok := allows_fishing_finish()
	var sig := "%d|%s|%d|%d|%d|%s" % [1 if locked else 0, sid, 1 if fish_ok else 0, 1 if _in_fishing() else 0,
		sim.places.seen.size() if sim.places.strict else -1, sim.view_harbor().id]
	if sig == _lock_sig:
		return
	_lock_sig = sig

	# 1. Dock buttons: a locked one shows a small lock instead of its icon
	var dock := hud.find_child("BottomDock", true, false)
	if dock != null:
		for btn_node in dock.find_children("Dock_*", "Button", true, false):
			var btn := btn_node as Button
			var pid := str(btn.name).trim_prefix("Dock_")
			if not allows_dock(pid):
				hud.lock_dock_button(btn, true)
			else:
				var known := hud.is_panel_known(pid)
				hud.lock_dock_button(btn, not known, "" if known else hud.lock_reason(pid))

	# 2. Clock controls: stopped and locked before "day", Pause + +1d open during "day", all open after
	var pause_btn := hud.find_child("PauseButton", true, false) as Button
	var speed_btn := hud.find_child("SpeedCycleButton", true, false) as Button
	var step_btn := hud.find_child("StepDayButton", true, false) as Button
	var night_btn := hud.find_child("DayNightButton", true, false) as Button
	if locked:
		if sid != "day":
			if hud._speed_level != 0:
				hud.set_speed(0)
			for cb: Button in [pause_btn, speed_btn, step_btn, night_btn]:
				if cb != null:
					cb.disabled = true
		else:
			if pause_btn != null:
				pause_btn.disabled = false
			if step_btn != null:
				step_btn.disabled = false
			if speed_btn != null:
				speed_btn.disabled = true
			if night_btn != null:
				night_btn.disabled = true
	else:
		for cb: Button in [pause_btn, speed_btn, step_btn, night_btn]:
			if cb != null:
				cb.disabled = false

	# 3. Fishing End Day button lock during catch step until 3 fish caught
	if _in_fishing() and fishing.hud != null:
		var end_btn := fishing.hud.find_child("EndDayButton", true, false) as Button
		if end_btn != null:
			end_btn.disabled = not fish_ok


## Something happened in the harbor: it may end a step or call for a tip.
func on_event(event: String) -> void:
	if is_running():
		if str(current_step().get("event", "")) == event:
			next_step()
		return
	for tip: Dictionary in _tips:
		if str(tip.get("event", "")) == event:
			_offer(tip)


func _advance_done_quests() -> void:
	while is_running() and not _replay:
		var quest := str(current_step().get("quest", ""))
		if quest == "" or not sim.quests.is_quest_completed(quest):
			return
		next_step()


## Has the player done this action of the step? Panels count while they are open.
func is_action_done(action: Dictionary) -> bool:
	var until := str(action.get("until", ""))
	if until == "modal":
		return hud.is_modal_open()
	if until.begins_with("panel:"):
		return hud.get_active_panel() == until.trim_prefix("panel:")
	return until != "" and _did.has(until)


## Hello is over once the player has tried everything in it.
func _advance_tried(delta: float) -> void:
	if is_running() and hud.is_clock_stopped() and not hud.is_modal_open() and not hud.is_story_playing():
		_did["stopped"] = true
	elif _did.has("stopped") and is_running() and not hud.is_modal_open():
		_did["paused"] = true
	var step := current_step()
	if not step.has("next") or not step.has("do") or _is_busy():
		return
	for action: Dictionary in todo_of(step):
		if not is_action_done(action):
			return
	_all_done_t += delta
	if _all_done_t > 0.9:
		next_step()


# --- First-time tips ---

func current_tip() -> Dictionary:
	return _tip


func _offer(tip: Dictionary) -> void:
	var id := str(tip["id"])
	if _shown_tips.has(id) or not bool(_setting("help/tips")) or _seen_tips().has(id):
		return
	_shown_tips[id] = true
	_tip_queue.append(tip)


func _seen_tips() -> PackedStringArray:
	return str(_setting("help/seen_tips")).split(",", false)


## The player read it: never again, unless they ask on the Help page.
func confirm_tip() -> void:
	if _tip.is_empty():
		return
	var seen := _seen_tips()
	var id := str(_tip["id"])
	if not seen.has(id):
		seen.append(id)
		get_node("/root/Settings").call("set_value", "help/seen_tips", ",".join(seen))
	_drop_tip()


func _drop_tip() -> void:
	_tip = {}


func _watch_places() -> void:
	if is_running():
		_last_panel = "" # a tip for the open panel waits until the tour is over
		return
	var here := _open_place()
	if here == _last_panel:
		return
	# A tip about a panel leaves with the panel.
	if not _tip.is_empty() and _place_of(_tip) != "" and _place_of(_tip) == _last_panel:
		if _tip.has("fishing"):
			confirm_tip() # it was there the whole day
		_drop_tip()
	_last_panel = here
	for tip: Dictionary in _tips:
		if here != "" and _place_of(tip) == here:
			_offer(tip)


func _place_of(tip: Dictionary) -> String:
	if tip.has("fishing"):
		return "fishing_" + str(tip["fishing"])
	return str(tip.get("panel", ""))


func _open_place() -> String:
	if _in_fishing():
		return "fishing_" + str(fishing.controller.mode)
	if hud.is_sea_chart_open():
		return "chart"
	return hud.get_active_panel()


# --- Frame ---

var _ring_box: StyleBoxFlat
var _tag_box: StyleBoxFlat
var _was_drawing: bool = false


func _process(delta: float) -> void:
	if sim == null:
		return
	_time += delta
	_advance_done_quests()
	_sync_locks()
	_watch_places()
	_teach_fishing()
	_advance_tried(delta)
	_nudge_t = maxf(0.0, _nudge_t - delta)
	if not is_running() and _tip.is_empty() and not _tip_queue.is_empty() and not _is_busy() \
			and (not _is_wide_open() or _place_of(_tip_queue[0]) != ""): # no room there for news from elsewhere
		_tip = _tip_queue.pop_front()
		# The panel it was about is gone again: offer it next time instead.
		if _place_of(_tip) != "" and _place_of(_tip) != _open_place():
			_shown_tips.erase(str(_tip["id"]))
			_drop_tip()
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = SCAN_TIME
		var found := _find_target()
		if found != _target and found != null:
			_spot_t = SPOT_TIME
		_target = found
	_spot_t = maxf(0.0, _spot_t - delta)
	_card.visible = _wants_card()
	if _card.visible:
		_fill_card()
		_place_card()
	var wants_draw := _card.visible and (is_running() or get_target() != null)
	if wants_draw or _was_drawing:
		_was_drawing = wants_draw
		queue_redraw()


func _in_fishing() -> bool:
	return fishing != null and fishing.active


## Something else has the player's attention.
func _is_busy() -> bool:
	if hud.is_story_playing() or _router_busy():
		return true
	return not _in_fishing() and hud.is_modal_open()


func _router_busy() -> bool:
	var router := get_node_or_null("/root/SceneRouter")
	return router != null and bool(router.call("is_busy"))


func _wants_card() -> bool:
	if hud.is_story_playing() or _router_busy():
		return false
	if _in_fishing():
		if is_running():
			return not _fishing_line().is_empty()
		# The catch card has the screen to itself.
		return not _tip.is_empty() and fishing.controller.is_running() and fishing.controller.state != FishingController.State.RESULT
	if _is_wide_open() and hud.is_banner_showing():
		return false # they share the gap in the top bar
	if is_running():
		return not hud.is_modal_open() or _is_in_modal(_target)
	return not _tip.is_empty() and not hud.is_modal_open()


func _is_in_modal(c: Control) -> bool:
	return is_instance_valid(c) and hud.get_modal().is_ancestor_of(c)


func _is_wide_open() -> bool:
	return not _in_fishing() and WIDE_PANELS.has(_open_place())


## A learner's first bites wait longer.
func _teach_fishing() -> void:
	if fishing != null:
		fishing.controller.bite_patience = LEARNER_BITE_PATIENCE if is_running() and current_step().has("fishing") else 1.0


## What the card says at this moment of the fishing day: {text, note, demo, keys}.
func _fishing_line() -> Dictionary:
	var lines: Dictionary = current_step().get("fishing", {}) as Dictionary
	var c := fishing.controller
	var key := str(FISHING_KEYS.get(c.state, ""))
	if key == "" or lines.is_empty():
		return {}
	if key == "cast" and _fish_in_hand() >= FISH_TO_CATCH:
		key = "enough"
	return lines.get(key, {}) as Dictionary


func _fish_in_hand() -> int:
	var result := fishing.controller.result
	return result.catches.size() if result != null else 0


## The tour is saying something that waits for Next: other modals let it finish.
func is_speaking() -> bool:
	return is_running() and _card.visible and _next_btn.visible and _time - _said_at < SPEAKING_TIME


# --- Card ---

func _build_card(speaker: String, portrait: String) -> void:
	_wrap = MarginContainer.new()
	_wrap.name = "GuideWrap"
	_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_wrap)

	_card = PanelContainer.new()
	_card.name = "GuideCard"
	_card.visible = false
	_wrap.add_child(_card)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 12)
	_card.add_child(_row)

	_portrait_frame = PanelContainer.new()
	_portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_portrait_frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color(0.92, 0.87, 0.78)
	ring.set_corner_radius_all(99)
	_portrait_frame.add_theme_stylebox_override("panel", ring)
	_row.add_child(_portrait_frame)
	var face := TextureRect.new()
	face.texture = load(portrait) as Texture2D
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_frame.add_child(face)

	_col = VBoxContainer.new()
	_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_col.add_theme_constant_override("separation", 4)
	_row.add_child(_col)
	_head = HBoxContainer.new()
	_col.add_child(_head)
	var name_lbl := Label.new()
	name_lbl.text = speaker
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_font_override("font", HEADING_FONT)
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	_head.add_child(name_lbl)
	_count_lbl = Label.new()
	_count_lbl.name = "GuideCount"
	_count_lbl.add_theme_font_size_override("font_size", 12)
	_count_lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	_head.add_child(_count_lbl)
	_title_lbl = Label.new()
	_title_lbl.name = "GuideTitle"
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.add_theme_font_override("font", HarborKit.font_alfa())
	_title_lbl.add_theme_font_size_override("font_size", 16)
	_col.add_child(_title_lbl)
	_text_lbl = Label.new()
	_text_lbl.name = "GuideText"
	_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_lbl.add_theme_font_size_override("font_size", 14)
	_col.add_child(_text_lbl)
	_demo = GuideDemo.new()
	_col.add_child(_demo)
	_note_lbl = Label.new()
	_note_lbl.name = "GuideNote"
	_note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note_lbl.add_theme_font_size_override("font_size", 12)
	_note_lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	_col.add_child(_note_lbl)
	_actions = VBoxContainer.new()
	_actions.name = "GuideActions"
	_actions.add_theme_constant_override("separation", 4)
	_col.add_child(_actions)
	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_END
	_buttons.add_theme_constant_override("separation", 6)
	_col.add_child(_buttons)
	_skip_btn = _card_button("GuideSkip", "Skip the tour", skip)
	_next_btn = _card_button("GuideNext", "Next", press_next)
	hud._style_primary_button(_next_btn)


## No focus: Space stays the pause and cast key. Enter presses the main button.
func _card_button(node_name: String, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 28)
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(on_press)
	_buttons.add_child(b)
	return b


func press_next() -> void:
	if is_running():
		next_step()
	else:
		confirm_tip()


func _fill_card() -> void:
	var title := ""
	var text := ""
	var note := ""
	var demo := ""
	var next_text := ""
	var count := ""
	var actions: Array = []
	if is_running():
		var step := current_step()
		title = str(step["title"])
		count = Loc.f("Step %d of %d", [step_index() + 1, _steps.size()])
		if _in_fishing():
			var line := _fishing_line()
			title = str(line["text"])
			note = str(line.get("note", ""))
			demo = str(line.get("demo", ""))
			count = Loc.f("%d of %d fish", [mini(_fish_in_hand(), FISH_TO_CATCH), FISH_TO_CATCH])
			if line.has("keys"):
				actions = [{"text": "End the day", "keys": line["keys"]}]
		else:
			text = Loc.t(str(step["text"])).replace("{name}", sim.player_name)
			actions = todo_of(step)
		next_text = str(step.get("next", "Next" if _replay else ""))
		if _is_wide_open():
			# No step happens in the Logbook or on the Sea Chart, and a whole step
			# does not fit above them.
			title = ""
			actions = []
			text = "The tour is on hold. Press Esc to go back to it."
			next_text = ""
	else:
		title = str(_tip["title"])
		text = str(_tip.get("wide_text", _tip["text"]) if _is_wide_open() else _tip["text"])
		next_text = "Got it"
	if next_text != "" and not _in_fishing():
		next_text = Loc.f("%s (Enter)", next_text)
	var wide := _is_wide_open()
	var ticks := actions.map(is_action_done)
	var sig := "|".join([title, text, note, count, next_text, wide, size, ticks])
	if sig == _sig:
		return
	if _text_lbl.text != text or _title_lbl.text != title:
		_said_at = _time
	_sig = sig
	_title_lbl.text = title
	_title_lbl.visible = title != "" and not wide
	_text_lbl.text = text
	_text_lbl.visible = text != ""
	_note_lbl.text = note
	_note_lbl.visible = note != ""
	_demo.kind = demo
	_demo.colorblind = bool(_setting("assists/colorblind_cues"))
	_count_lbl.text = count
	_fill_actions(actions, ticks)
	_next_btn.text = next_text
	_next_btn.visible = next_text != ""
	# During a mandatory tour, Skip lives in the harbor menu (Esc) with confirmation (#243).
	_skip_btn.visible = _replay and is_running() and not wide and step_index() < _steps.size() - 1
	_buttons.visible = _next_btn.visible or _skip_btn.visible
	var face := 34.0 if wide else 52.0
	_portrait_frame.custom_minimum_size = Vector2(face, face)
	_text_lbl.add_theme_font_size_override("font_size", 12 if wide else 14)
	# One flat row in the top bar: face, text, button.
	_head.visible = not wide
	if wide:
		_card.add_theme_stylebox_override("panel", hud._slim_chrome_style(12.0, 4.0))
	else:
		_card.remove_theme_stylebox_override("panel")
	_buttons.size_flags_vertical = Control.SIZE_SHRINK_CENTER if wide else Control.SIZE_FILL
	var home: Node = _row if wide else _col
	if _buttons.get_parent() != home:
		_buttons.reparent(home, false)


## One row per action: a tick or its number, the words, the keys. Only the one to
## do now stands out.
func _fill_actions(actions: Array, ticks: Array) -> void:
	for c in _actions.get_children():
		_actions.remove_child(c)
		c.queue_free()
	_actions.visible = not actions.is_empty()
	var now := ticks.find(false)
	for i in actions.size():
		var action: Dictionary = actions[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_actions.add_child(row)
		row.add_child(_action_badge(i + 1, bool(ticks[i]), i == now))
		var words := Label.new()
		words.text = str(action["text"])
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		words.add_theme_font_size_override("font_size", 14)
		words.add_theme_color_override("font_color", HudIcons.INK if i == now else HarborHUD.INK_MUTED)
		if i == now:
			words.add_theme_font_override("font", HEADING_FONT)
		row.add_child(words)
		var hint := KeyHint.new(PackedStringArray(action.get("keys", []) as Array))
		hint.modulate.a = 1.0 if i == now else 0.45
		row.add_child(hint)


func _action_badge(number: int, done: bool, now: bool) -> Control:
	if done:
		var tick := ChoiceCard.icon_rect("check", 22.0)
		tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return tick
	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(22, 22)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = HarborHUD.ACCENT_ORANGE if now else Color(0.93, 0.89, 0.81)
	sb.set_corner_radius_all(12)
	badge.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = str(number)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color.WHITE if now else HarborHUD.INK_MUTED)
	badge.add_child(lbl)
	return badge


## Bottom right above the camera pill; under the day buttons while fishing; in
## the top bar's gap while a panel fills the screen.
func _place_card() -> void:
	var gap := hud.top_bar_gap()
	var wide := _is_wide_open()
	var low := not wide and not _in_fishing()
	_card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if wide else Control.SIZE_SHRINK_END
	_card.size_flags_vertical = Control.SIZE_SHRINK_END if low else Control.SIZE_SHRINK_BEGIN
	_card.custom_minimum_size.x = gap.y - gap.x if wide else CARD_WIDTH
	_wrap.add_theme_constant_override("margin_left", int(gap.x) if wide else 0)
	_wrap.add_theme_constant_override("margin_top", 4 if wide else 126) # fishing: below the event banner
	_wrap.add_theme_constant_override("margin_bottom", 62) # off-scale: clear of the dock
	_wrap.add_theme_constant_override("margin_right", 168 if _in_fishing() else 12) # clear of the wind and depth panels


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not key.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
		return
	if _card.visible and _next_btn.visible and not _in_fishing():
		press_next()
		get_viewport().set_input_as_handled()


# --- Pointing at the real thing ---

func get_target() -> Control:
	return _target if is_instance_valid(_target) else null


## On foot a step with a place in the harbor is done there, not at the dock.
func _walks_there(step: Dictionary) -> bool:
	return _on_foot(step) and step.has("place") and sim.is_home_view()


## The first of the step's targets that is on screen and can be used. Names may
## end in "*"; of several matches, one marked "guide_pick" wins. Fishing points at End day once there is enough fish.
func _find_target() -> Control:
	var step := current_step() if is_running() else _tip
	if step.is_empty() or not (is_running() or _wants_card()):
		return null
	var root_node: Node = hud
	var names: Array = step.get("targets", []) as Array
	for action: Dictionary in todo_of(step):
		if not is_action_done(action):
			names = action.get("targets", names) as Array # the action to do now has its own place
			break
	if _in_fishing():
		root_node = fishing.hud
		var lines: Dictionary = step.get("fishing", {}) as Dictionary if is_running() else {} # a tip only names a mode there
		names = ["EndDayButton"] if not lines.is_empty() and _fishing_line() == lines.get("enough") else []
	for pattern: String in names:
		if pattern == "Dock_" + hud.get_active_panel():
			continue # pressing it again would close the panel
		if pattern.begins_with("Dock_") and _walks_there(step):
			continue # on foot the arrow in the harbor shows the way
		var pick: Control = null
		for node in root_node.find_children(pattern, "Control", true, false):
			var c := node as Control
			if not c.is_visible_in_tree() or (c is BaseButton and (c as BaseButton).disabled):
				continue
			if pattern.contains("Tab_") and c is BaseButton and (c as BaseButton).button_pressed:
				continue # already there
			if hud.is_modal_open() and not _in_fishing() and not _is_in_modal(c):
				continue
			if pick == null or bool(c.get_meta("guide_pick", false)):
				pick = c
		if pick != null:
			if pick != _target:
				_scroll_to(pick)
			return pick
	return null


func _scroll_to(c: Control) -> void:
	var p := c.get_parent()
	while p != null and p != hud:
		if p is ScrollContainer:
			(p as ScrollContainer).ensure_control_visible(c)
			return
		p = p.get_parent()


## On screen, cut to the list it scrolls in. Empty when scrolled away.
func _target_rect() -> Rect2:
	var c := get_target()
	if c == null or not c.is_visible_in_tree():
		return Rect2()
	var r := c.get_global_rect()
	var p := c.get_parent()
	while p is Control:
		if p is ScrollContainer:
			r = r.intersection((p as Control).get_global_rect())
		p = p.get_parent()
	return r


## The spot in the 3D harbor the step is about, or null.
func _place_point() -> Variant:
	var place := str(current_step().get("place", ""))
	if place == "" or _in_fishing() or hud.is_modal_open() or hud.is_sea_chart_open() or hud.get_active_panel() != "" or not sim.is_home_view():
		return null
	var at: Variant = place_finder.call(place) if place_finder.is_valid() else diorama.hitbox_top(place)
	var cam := camera_rig.camera
	if at == null or cam == null:
		return null
	_pointer_turn = 0.0
	if sim.talk.on_foot:
		# Off screen the arrow waits at the edge and points the way.
		var room := get_viewport_rect().grow_individual(-70.0, -110.0, -70.0, -110.0)
		var to_view := cam.global_transform.affine_inverse() * (at as Vector3)
		var q := cam.unproject_position(at as Vector3)
		if to_view.z > -0.5:
			q = room.get_center() + Vector2(to_view.x, -to_view.y - to_view.z).normalized() * 4000.0
		if not room.has_point(q):
			var out := q - room.get_center()
			var shrink := minf(room.size.x * 0.5 / maxf(absf(out.x), 0.001), room.size.y * 0.5 / maxf(absf(out.y), 0.001))
			_pointer_turn = out.angle() - PI * 0.5
			return room.get_center() + out * shrink
		return q
	if cam.is_position_behind(at as Vector3):
		return null
	var p := cam.unproject_position(at as Vector3)
	return p if get_viewport_rect().grow(-40.0).has_point(p) else null


func _draw() -> void:
	if not _card.visible or (not is_running() and get_target() == null):
		return
	var still := HudMotion.is_reduced(self)
	var beat := 0.5 if still else 0.5 + 0.5 * sin(_time * 4.2)
	var r := _target_rect()
	if r.has_area():
		_draw_spot(r.grow(6.0))
		if _ring_box == null:
			_ring_box = StyleBoxFlat.new()
			_ring_box.draw_center = false
			_ring_box.set_corner_radius_all(12)
			_ring_box.set_border_width_all(3)
			_ring_box.border_color = HarborKit.SELECT_YELLOW
			_ring_box.shadow_size = 5
		_ring_box.shadow_color = Color(HarborKit.SELECT_YELLOW, 0.48 if _nudge_t > 0.0 else (0.16 + 0.16 * beat))
		draw_style_box(_ring_box, r.grow(5.0 if _nudge_t > 0.0 else (3.0 + 3.0 * beat)))
		if has_tag():
			_draw_tag(r, beat)
	var at: Variant = _place_point()
	if at != null:
		draw_set_transform(at as Vector2, _pointer_turn)
		_draw_pointer(Vector2(0.0, -6.0 - 8.0 * beat))
		draw_set_transform(Vector2.ZERO)


## Everything but the target goes dark for a moment, so the eye finds it.
func _draw_spot(r: Rect2) -> void:
	var dim := SPOT_DIM * smoothstep(0.0, 0.6, _spot_t)
	if dim <= 0.0 or not is_running():
		return
	var col := Color(0.03, 0.08, 0.12, dim)
	var card := _card.get_global_rect()
	draw_rect(Rect2(0.0, 0.0, size.x, r.position.y), col)
	draw_rect(Rect2(0.0, r.end.y, size.x, size.y - r.end.y), col)
	draw_rect(Rect2(0.0, r.position.y, r.position.x, r.size.y), col)
	draw_rect(Rect2(r.end.x, r.position.y, size.x - r.end.x, r.size.y), col)
	draw_style_box(_card.get_theme_stylebox("panel"), card) # the card itself stays bright


## The key that does the current action, or "" when the guide names none.
func pointer_key() -> String:
	if not is_running():
		return ""
	if _in_fishing():
		return str((_fishing_line().get("keys", [""]) as Array)[0])
	for action: Dictionary in todo_of(current_step()):
		if not is_action_done(action):
			return str((action.get("keys", [""]) as Array)[0])
	return ""


## A ring alone is enough around something Gunnar only mentions.
func has_tag() -> bool:
	return pointer_key() != "" or get_target() is BaseButton


## Where the paper tag hangs: over a button, under a big card (its heading is
## above it), and on the other side when there is no room.
static func tag_rect(target: Rect2, tag: Vector2, screen: Vector2) -> Rect2:
	var above := target.position.y - TAG_GAP - tag.y
	var below := target.end.y + TAG_GAP
	var under := target.size.y > BIG_TARGET and below + tag.y < screen.y - 4.0
	var y := below if under or above < 4.0 else above
	return Rect2(clampf(target.get_center().x - tag.x * 0.5, 4.0, maxf(4.0, screen.x - tag.x - 4.0)), y, tag.x, tag.y)


## A paper tag that points at the target and shows the key for it. A drawn mouse
## arrow looked like a second cursor.
func _draw_tag(r: Rect2, beat: float) -> void:
	var words := Loc.t("Click here")
	var key := pointer_key()
	var words_w := HEADING_FONT.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var key_w := KeyHint.width_of(key) + 8.0 if key != "" else 0.0
	var box := tag_rect(r, Vector2(words_w + key_w + 24.0, 37.0), size)
	var over := box.position.y < r.position.y
	box.position.y += (-3.0 if over else 3.0) * beat
	if _tag_box == null:
		_tag_box = StyleBoxFlat.new()
		_tag_box.bg_color = KeyHint.FACE
		_tag_box.border_color = KeyHint.EDGE
		_tag_box.set_border_width_all(1)
		_tag_box.border_width_bottom = 3
		_tag_box.set_corner_radius_all(8)
		_tag_box.shadow_color = Color(0.04, 0.10, 0.14, 0.30)
		_tag_box.shadow_size = 5
		_tag_box.shadow_offset = Vector2(0, 2)
	draw_style_box(_tag_box, box)
	# The tail: a dark one, and a paper one inside it that opens into the tag.
	var x := clampf(r.get_center().x, box.position.x + 16.0, box.end.x - 16.0)
	var edge := box.end.y - 1.0 if over else box.position.y + 1.0
	var way := 1.0 if over else -1.0
	var inset := 2.2 if over else 0.2
	draw_colored_polygon(PackedVector2Array([Vector2(x - 9.0, edge), Vector2(x + 9.0, edge), Vector2(x, edge + 10.0 * way)]), KeyHint.EDGE)
	draw_colored_polygon(PackedVector2Array([Vector2(x - 7.5, edge - inset * way), Vector2(x + 7.5, edge - inset * way), Vector2(x, edge + 7.0 * way)]), KeyHint.FACE)
	draw_string(HEADING_FONT, box.position + Vector2(12.0, 22.0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HudIcons.INK)
	if key != "":
		KeyHint.draw_key(self, Vector2(box.end.x - 12.0 - KeyHint.width_of(key), box.position.y + 5.0), key, false)


## A chunky arrow over a place in the harbor.
func _draw_pointer(tip: Vector2) -> void:
	for pass_i in 2:
		var g := 3.0 if pass_i == 0 else 0.0
		var col := Color(0.99, 0.96, 0.90) if pass_i == 0 else HarborHUD.ACCENT_ORANGE
		draw_colored_polygon(PackedVector2Array([
			tip + Vector2(0.0, g * 1.5),
			tip + Vector2(-13.0 - g * 1.4, -15.0 - g * 0.6),
			tip + Vector2(-5.0 - g, -15.0 - g * 0.6),
			tip + Vector2(-5.0 - g, -30.0 - g),
			tip + Vector2(5.0 + g, -30.0 - g),
			tip + Vector2(5.0 + g, -15.0 - g * 0.6),
			tip + Vector2(13.0 + g * 1.4, -15.0 - g * 0.6),
		]), col)


func _setting(key: String) -> Variant:
	return get_node("/root/Settings").call("get_value", key)

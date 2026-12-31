extends SceneTree
## The bug-sweep year (#109): Continue loads a save made mid-trip, the boat lands,
## and one full year passes at 3x in the real harbor. Every event, festival, report
## and the year-end review shows up and closes with Esc or Enter, and the clock goes
## on after it.

## A day at 3x is 100 s for the player. Here it is half a second or so.
const HURRY := 200.0
const YEAR := SimCalendar.DAYS_PER_SEASON * 4
const TIMEOUT_SEC := 200.0

var _failures: int = 0
var _seen: Dictionary = {} # what the harbor announced: name -> times
var _shown: Dictionary = {} # which windows came up: method -> times
var scene: Node
var sim: HarborSim
var hud: HarborHUD


func _initialize() -> void:
	call_deferred("_run")


func _assert(cond: bool, message: String) -> bool:
	if not cond:
		_failures += 1
		push_error("FAIL: " + message)
	return cond


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _tap(code: Key) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
		await _frames(2)


func _count(where: Dictionary, what: String) -> void:
	where[what] = int(where.get(what, 0)) + 1


## A running company with its boat a day out, saved the way the panel does it.
func _save_mid_trip() -> void:
	var made := HarborSim.new(109)
	made.company.player_name = "Runa"
	made.story.begin_new_game(false)
	made.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	made.unlocks.open_all()
	made.debug_set_tier(2)
	made.company.money = 8000.0
	made.company.reputation = 2.0
	made.current_slot = "slot_2"
	_assert(bool(made.hire_staff("mira_solis").get("ok", false)), "Mira signs on")
	var trip := made.plan_trip("harbor_shallows", "", "mira_solis")
	_assert(bool(trip.get("ok", false)), "the boat leaves (%s)" % trip.get("reason", ""))
	for _i in 4:
		if str(made.active_trip.get("phase", "")) == "at_sea":
			break
		made.tick_day()
	_assert(str(made.active_trip.get("phase", "")) == "at_sea", "the save is made mid-trip")
	made.pending_event = {}
	_assert(made.save_slot("slot_2"), "slot 2 saves")


func _title() -> String:
	if hud.is_modal_open():
		for lbl in hud.get_modal().find_children("*", "Label", true, false):
			if (lbl as Label).is_visible_in_tree() and (lbl as Label).text != "":
				return (lbl as Label).text
	return ""


## Closes what is on screen the way a player does: Esc when it only wants to be
## read, Enter on the first choice when it wants an answer. False when it stays.
func _close_window() -> bool:
	var title := _title()
	_count(_shown, title)
	for _try in 4:
		await _tap(KEY_ESCAPE)
		if _title() != title:
			return true
		await _tap(KEY_ENTER)
		if _title() != title:
			return true
	push_error("FAIL: '%s' does not close" % title)
	return false


func _run() -> void:
	SaveGame.save_dir = "user://verify_m46_saves"
	root.size = Vector2i(1280, 720)
	seed(109)
	_save_mid_trip()
	# Continue in the main menu asks the router for exactly this.
	root.get_node("SceneRouter").call("set_pending_params", {"load_save": true})
	scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(5)
	sim = scene.sim
	hud = scene.get_node("HUD/HarborHUD") as HarborHUD
	_assert(sim.current_slot == "slot_2", "Continue takes the newest save (%s)" % sim.current_slot)
	_assert(str(sim.active_trip.get("phase", "")) == "at_sea", "the boat is still at sea")
	_assert(sim.crew.is_at_sea("mira_solis"), "Mira is still marked at sea")

	sim.trip_report.connect(func(_r: Dictionary) -> void: _count(_seen, "trip"))
	sim.event_triggered.connect(func(_e: Dictionary) -> void: _count(_seen, "event"))
	sim.festival_ready.connect(func(_r: Array[Dictionary]) -> void: _count(_seen, "contest"))
	sim.festival_opened.connect(func(_f: Dictionary) -> void: _count(_seen, "festival"))
	sim.year_completed.connect(func(_s: Dictionary) -> void: _count(_seen, "year"))
	var first := sim.calendar.total_days
	var last := first
	var end := Time.get_ticks_msec() + int(TIMEOUT_SEC * 1000.0)
	hud.set_speed(3)
	Engine.time_scale = HURRY
	while sim.calendar.total_days < first + YEAR + 5 and Time.get_ticks_msec() < end:
		if hud.is_modal_open():
			if not await _close_window():
				_failures += 1
				break
		elif hud.is_story_playing():
			await _tap(KEY_SPACE)
		elif not hud.is_clock_running() and hud._speed_level == 0:
			_assert(false, "the clock stands still on day %d" % sim.calendar.total_days)
			break
		if sim.calendar.total_days != last:
			last = sim.calendar.total_days
			sim.company.money = maxf(sim.company.money, 4000.0) # nobody sells the catch here
		await process_frame
	Engine.time_scale = 1.0
	var spent := Time.get_ticks_msec() - end + int(TIMEOUT_SEC * 1000.0)
	print("%d s, days %d, announced %s" % [spent / 1000, last - first, _seen])
	print("windows %s" % _shown)

	_assert(last >= first + YEAR, "a full year goes by (%d days)" % (last - first))
	_assert(int(_seen.get("trip", 0)) >= 1 and not sim.crew.is_at_sea("mira_solis"), "the trip of the save lands")
	_assert(int(_seen.get("event", 0)) >= 3, "events come up over the year")
	_assert(int(_seen.get("festival", 0)) + int(_seen.get("contest", 0)) == 4, "all four festivals come up")
	_assert(int(_seen.get("year", 0)) == 1 and _shown.has("Year 1 complete"), "the year-end review comes up")
	_assert(FileAccess.file_exists(SaveGame.slot_path("slot_2")), "the save is still there")
	scene.queue_free()
	await _frames(3)
	print("M46_FULL_YEAR_OK" if _failures == 0 else "M46_FULL_YEAR_FAILED (%d)" % _failures)
	root.get_node("App").call("quit", 0 if _failures == 0 else 1)

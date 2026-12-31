extends SceneTree
## The whole prologue on foot (#306): a new Salty harbor from the ferry to the lit
## café, played with key presses and mouse clicks only. The player never leaves the
## ground, walks to every place with W A S D and uses it with E, and presses the
## buttons where they are on the screen.

const QUESTS: Array[String] = ["pro_01_catch_three", "pro_02_first_sale", "pro_03_fix_boat", "pro_04_hire_deckhand", "pro_05_first_trip"]
const STEER: Array[Key] = [KEY_W, KEY_A, KEY_S, KEY_D]
## Walking, fishing and scenes run this much faster than a player's clock.
const HURRY := 4.0

var _failures: int = 0
var _down: Dictionary = {}
var scene: Node
var sim: HarborSim
var hud: HarborHUD
var walk: HarborWalk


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


## Waits until `ready` says true. False after `seconds` of real time.
func _until(ready: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not bool(ready.call()):
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


# --- The player's hands ---

func _key(code: Key, down: bool) -> void:
	if bool(_down.get(code, false)) == down:
		return
	_down[code] = down
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)


func _tap(code: Key) -> void:
	_key(code, true)
	await _frames(2)
	_key(code, false)
	await _frames(2)


func _let_go() -> void:
	for code: Key in _down.keys():
		_key(code, false)


## Clicks a button where it is on the screen; what covers it gets the click instead.
func _click(btn: Control, what: String) -> bool:
	if not _assert(btn != null and btn.is_visible_in_tree(), "%s is on the screen" % what):
		return false
	var up := btn.get_parent()
	while up != null:
		if up is ScrollContainer:
			(up as ScrollContainer).ensure_control_visible(btn)
		up = up.get_parent()
	await _frames(3)
	var at := btn.get_global_rect().get_center()
	_assert(root.get_visible_rect().has_point(at), "%s is inside the window (%s)" % [what, at])
	_assert(not (btn is BaseButton) or not (btn as BaseButton).disabled, "%s can be pressed" % what)
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	Input.parse_input_event(move)
	await _frames(2)
	for down: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = at
		ev.global_position = at
		ev.pressed = down
		Input.parse_input_event(ev)
		await _frames(2)
	return true


func _named(pattern: String) -> Control:
	for node in hud.find_children(pattern, "Control", true, false):
		if (node as Control).is_visible_in_tree() and not (node is BaseButton and (node as BaseButton).disabled):
			return node as Control
	return null


# --- On foot ---

func _thing(id: String) -> Dictionary:
	for t in walk._people() + walk._places():
		if str(t["id"]) == id:
			return t
	return {}


## Walks with W A S D until E offers `id`, then presses E. Returns the metres walked.
func _walk_and_use(id: String) -> float:
	await _read_on()
	if not _assert(walk.is_walking(), "on foot on the way to %s" % id):
		return 0.0
	var far := 0.0
	var last := walk.walker.spot()
	var way := PackedVector2Array()
	var end := Time.get_ticks_msec() + 45000
	var plan := 0.0
	_key(KEY_SHIFT, true)
	while str(walk._near.get("id", "")) != id and Time.get_ticks_msec() < end:
		var here := walk.walker.spot()
		far += here.distance_to(last)
		last = here
		plan -= root.get_process_delta_time()
		if way.is_empty() or plan <= 0.0:
			plan = 1.0 # people move
			var thing := _thing(id)
			if thing.is_empty():
				await process_frame
				continue
			var goal: Vector2 = (thing["rect"] as Rect2).get_center() if thing.has("rect") else thing["at"]
			if thing.has("rect"):
				goal = here.clamp((thing["rect"] as Rect2).grow(0.35).position, (thing["rect"] as Rect2).grow(0.35).end)
			way = walk.map.route(here, goal)
		while not way.is_empty() and way[0].distance_to(here) < 0.35:
			way.remove_at(0)
		_steer((way[0] - here) if not way.is_empty() else Vector2.ZERO)
		await process_frame
	_let_go()
	if _assert(str(walk._near.get("id", "")) == id, "W A S D leads to %s (near: %s, at %s)" % [id, walk._near.get("id", ""), walk.walker.spot()]):
		await _frames(2)
		_assert(walk._tag.visible, "a label says what E does at %s" % id)
		await _tap(KEY_E)
	return far


## Holds the keys that come closest to a direction in the world.
func _steer(dir: Vector2) -> void:
	var yaw := deg_to_rad(scene.camera_rig.get_yaw())
	var turned := Vector2(dir.dot(Vector2(cos(yaw), -sin(yaw))), dir.dot(Vector2(sin(yaw), cos(yaw)))).normalized()
	_key(KEY_D, turned.x > 0.38)
	_key(KEY_A, turned.x < -0.38)
	_key(KEY_S, turned.y > 0.38)
	_key(KEY_W, turned.y < -0.38)


# --- Scenes, talks and news ---

## Reads on with Space until the player can move again.
func _read_on() -> void:
	var end := Time.get_ticks_msec() + 60000
	var quiet := 0
	while quiet < 12 and Time.get_ticks_msec() < end:
		if hud.is_story_playing():
			quiet = 0
			await _tap(KEY_SPACE)
		elif hud.is_modal_open():
			quiet = 0
			await _tap(KEY_ENTER)
			await _frames(3)
		elif scene.camera_rig.is_transitioning() or root.get_node("SceneRouter").call("is_busy"):
			quiet = 0
		else:
			quiet += 1
		await process_frame
	_assert(quiet >= 12, "Space and Enter lead through every scene and card")


# --- Fishing ---

## Fishes like a learner: points at a shadow, holds and lets go of Space, waits out
## the nibbles and strikes at the gold "!". Ends the day when Gunnar says it is enough.
func _fish() -> void:
	var fishing := scene.get_node("HarborWorld/Fishing3D") as Fishing3D
	var c := fishing.controller
	if not _assert(await _until(func() -> bool: return c.is_running(), 15.0), "the pier session opens"):
		return
	var S := FishingController.State
	var end := Time.get_ticks_msec() + 120000
	var beat := 0.0
	var was := -1
	while hud.guide._fish_in_hand() < HarborGuide.FISH_TO_CATCH and Time.get_ticks_msec() < end:
		beat += root.get_process_delta_time()
		if int(c.state) != was: # a hold does not carry over into the next part
			was = int(c.state)
			_key(KEY_SPACE, false)
			await process_frame
			continue
		match c.state:
			S.READ:
				if not c.charging:
					_point_at_fish(fishing)
				_key(KEY_SPACE, not c.charging or c.power < c.sweet_power())
			S.RETRIEVE:
				_key(KEY_SPACE, c.biter == null and fmod(beat, 1.4) < 0.7)
				if c.biter == null and c.state_time > 12.0: # the splash scared them all: cast again
					await _tap(KEY_R)
			S.STRIKE:
				_key(KEY_SPACE, false)
				await process_frame
				_key(KEY_SPACE, true)
			S.FIGHT:
				_key(KEY_SPACE, c.fight != null and c.fight.tension < (c.fight.safe_band.x + c.fight.safe_band.y) * 0.5)
			S.RESULT, S.SUMMARY: # the next cast, or another day when the light went first
				_key(KEY_SPACE, fmod(beat, 0.8) < 0.4)
			_:
				_key(KEY_SPACE, false)
		await process_frame
	_let_go()
	_assert(hud.guide._fish_in_hand() >= HarborGuide.FISH_TO_CATCH, "three fish on the pier (%d)" % hud.guide._fish_in_hand())
	await _until(func() -> bool:
		_key(KEY_SPACE, c.state == S.RESULT and not bool(_down.get(KEY_SPACE, false)))
		return c.state == S.READ, 10.0)
	_let_go()
	for _i in 6: # Esc ends the day, then leaves the summary
		if scene.camera_rig.mode == DioramaCamera.ViewMode.DIORAMA:
			break
		await _tap(KEY_ESCAPE)
		await create_timer(0.8, true, false, true).timeout
	_assert(await _until(func() -> bool: return scene.camera_rig.mode == DioramaCamera.ViewMode.DIORAMA, 10.0), "Esc leads back to the harbor")


## The mouse points beside the nearest shadow in the water.
func _point_at_fish(fishing: Fishing3D) -> void:
	var c := fishing.controller
	var best := Vector3.INF
	for a: FishAgent in c.pond.agents:
		if a.state != FishAgent.State.FLEE and a.pos.distance_to(c.origin) < best.distance_to(c.origin):
			best = a.pos
	if best == Vector3.INF:
		return
	var move := InputEventMouseMotion.new()
	move.position = fishing.view.camera.unproject_position(Vector3(best.x + 1.0, 0.0, best.z))
	move.global_position = move.position
	Input.parse_input_event(move)


# --- The prologue ---

func _run() -> void:
	SaveGame.save_dir = "user://verify_m45_saves"
	root.size = Vector2i(1280, 720)
	seed(306)
	root.get_node("SceneRouter").call("set_pending_params", {"player_name": "Runa", "player_look": "oilskin", "difficulty": "salty", "slot": "slot_1"})
	scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(5)
	sim = scene.sim
	sim.autosave_enabled = false
	hud = scene.get_node("HUD/HarborHUD") as HarborHUD
	walk = scene.get_walk()
	walk.mode_changed.connect(func(on: bool) -> void: _assert(on, "nothing takes the player off their feet"))
	Engine.time_scale = HURRY
	await _read_on()
	_assert(walk.is_on_foot() and walk.is_walking(), "a new harbor begins on foot")
	_assert(hud.guide.step_id() == "welcome", "Gunnar says hello")
	for code in STEER:
		_key(code, true)
		await _frames(20)
		_key(code, false)
	await _tap(KEY_Q)
	await create_timer(1.0).timeout
	await _tap(KEY_ENTER)
	_assert(hud.guide.step_id() == "catch", "Enter goes on")

	var far := await _walk_and_use("OwnerHitbox")
	await _click(_named("FishSpot_pier"), "the pier choice")
	await _fish()
	await _read_on()
	if not _done(0, "sell"):
		await _end()
		return

	far += await _walk_and_use("ColdStoreHitbox")
	_assert(hud.get_active_panel() == "market", "E opens Market at the Cold Store")
	await _frames(20)
	for _i in 4:
		if sim.quests.is_quest_completed(QUESTS[1]):
			break
		await _click(_named("Sell_*"), "a Sell button")
		await _frames(20)
	await _read_on()
	if not _done(1, "talk"):
		await _end()
		return
	await _leave_panel()

	far += await _walk_and_use("npc:gunnar")
	await _read_on()
	if not _done(2, "hire"):
		await _end()
		return

	far += await _walk_and_use("OfficeHitbox")
	_assert(hud.get_active_panel() == "staff", "E opens Crew at the Harbor Office")
	await _frames(20)
	var hire := _named("Hire_mira_solis")
	if hire == null:
		await _click(_named("CrewTab_hire"), "the Hire tab")
		await _frames(10)
		hire = _named("Hire_mira_solis")
	await _click(hire, "Hire Mira")
	await _frames(20)
	await _read_on()
	if not _done(3, "sail"):
		await _end()
		return
	await _leave_panel()

	far += await _walk_and_use("BoatHitbox")
	_assert(hud.get_active_panel() == "trip", "E opens Fleet at the boat")
	await _frames(20)
	if _named("SetSail_harbor_shallows") == null:
		for chip in hud.find_children("CrewChip_*", "Control", true, false):
			if (chip as Control).is_visible_in_tree() and str(chip.name) != "CrewChip_owner":
				await _click(chip as Control, "Mira's chip")
				break
	await _click(_named("SetSail_*"), "Set Sail")
	await _frames(20)
	await _read_on()
	if not _done(4, "day"):
		await _end()
		return
	await _leave_panel()

	_assert(not hud.is_clock_stopped(), "time runs before the step that stops it")
	await _tap(KEY_SPACE)
	await _frames(20)
	_assert(hud.is_clock_stopped(), "Space stops it")
	await _tap(KEY_SPACE)
	await _frames(5)
	_assert(not hud.is_clock_stopped(), "and starts it again")
	for _i in 8:
		if hud.guide.step_id() != "day":
			break
		await _click(_named("StepDayButton"), "+1d")
		await _frames(20)
		await _read_on()
	_assert(hud.guide.step_id() == "done", "the boat comes home (%s)" % hud.guide.step_id())
	await _click(hud.guide.find_child("GuideNext", true, false) as Control, "Thanks, Gunnar")
	await _frames(10)
	_assert(not hud.guide.is_running() and walk.is_walking(), "the first day ends on foot")
	_assert(sim.story.active_chapter != "prologue", "Chapter 1 has begun (%s)" % sim.story.active_chapter)
	far += await _walk_and_use("npc:pella")
	await _read_on()
	_assert(sim.quests.is_quest_completed("ch1_01_meet_pella") or sim.town.npc_met.has("pella"), "and Pella can be met on foot")
	_assert(far > 40.0, "that was a walk (%.0f m)" % far)
	print("walked %.0f m, day %d, $%.0f" % [far, sim.calendar.total_days, sim.money])
	_end()


func _end() -> void:
	_let_go()
	Engine.time_scale = 1.0
	scene.queue_free()
	await _frames(3)
	print("M45_PROLOGUE_ON_FOOT_OK" if _failures == 0 else "M45_PROLOGUE_ON_FOOT_FAILED (%d)" % _failures)
	root.get_node("App").call("quit", 0 if _failures == 0 else 1)


## A quest that did not end stops the run: nothing after it can work.
func _done(quest: int, next: String) -> bool:
	var ok := _assert(sim.quests.is_quest_completed(QUESTS[quest]), "%s is done" % QUESTS[quest])
	_assert(hud.guide.step_id() == next, "then: %s (%s)" % [next, hud.guide.step_id()])
	print("%s -> %s at %s" % [QUESTS[quest], hud.guide.step_id(), walk.walker.spot()])
	return ok


func _leave_panel() -> void:
	if hud.get_active_panel() != "":
		await _tap(KEY_ESCAPE)
		await _frames(20)
	_assert(hud.get_active_panel() == "" and not hud.is_modal_open(), "Esc closes the panel and nothing else")

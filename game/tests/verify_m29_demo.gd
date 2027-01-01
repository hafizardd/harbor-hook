extends SceneTree
## The free demo (#106) ends on the festival podium, after its scene, also when that harbor is
## loaded again, and the full game never sees any of it.

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _run() -> void:
	SaveGame.save_dir = "user://verify_m29_saves"
	_assert(not Demo.active(), "A normal run is the full game")
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	var sim: HarborSim = scene.get("sim")
	sim.autosave_enabled = false
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	var modal := hud.get_modal()

	var quest: Dictionary = sim.quests.catalog.get(Demo.LAST_QUEST, {})
	_assert(not quest.is_empty(), "The last quest of the demo exists")

	sim.quest_completed.emit(quest, {})
	await _close_all(hud, modal)
	_assert(not _is_end(modal), "The full game goes on after the festival")

	Demo.forced = true
	sim.quest_completed.emit({"id": "ch1_10_stall", "type": "story", "title": "x"}, {})
	await _close_all(hud, modal)
	_assert(not _is_end(modal), "The demo goes on after the stall")

	await _win_the_contest(sim, hud, modal)
	_assert(_is_end(modal), "The demo ends after the festival")
	_assert(hud.is_modal_open(), "The harbor holds still behind the last card")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await _frames(3)
	_assert(_is_end(modal), "Esc does not lead back into the harbor")
	var left: Array[bool] = [false]
	for c: Dictionary in hud.main_menu_requested.get_connections():
		hud.main_menu_requested.disconnect(c["callable"] as Callable)
	hud.main_menu_requested.connect(func() -> void: left[0] = true)
	(modal.find_child("DemoMenuBtn", true, false) as Button).pressed.emit()
	_assert(left[0], "The card leads to the main menu")

	modal.visible = false
	(sim.quests.quest_states[Demo.LAST_QUEST] as Dictionary)["state"] = "active"
	modal.resume_event()
	await _frames(4)
	_assert(not modal.visible, "An unfinished harbor loads as usual in the demo")
	(sim.quests.quest_states[Demo.LAST_QUEST] as Dictionary)["state"] = "completed"
	_assert(Demo.is_over(sim), "A harbor with the contest won is over")
	modal.resume_event()
	await _frames(6)
	_assert(_is_end(modal), "Loading it shows the last card again")
	Demo.forced = false
	_assert(not Demo.is_over(sim), "The full game loads the same harbor and goes on")

	print("verify_m29_demo: %d checks, %d failures" % [_checks, _failures])
	root.get_node("App").call("quit", 1 if _failures > 0 else 0)


## The real way there: a podium, the scene on the slope, the quest card, the end.
func _win_the_contest(sim: HarborSim, hud: HarborHUD, modal: HudModal) -> void:
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	for id: String in sim.quests.chapter_steps("prologue") + sim.quests.chapter_steps("ch1"):
		if id != "ch1_04_unlock_dock" and id != Demo.LAST_QUEST:
			sim.quests.quest_states[id] = {"id": id, "state": "completed", "progress": {}, "accepted_day": 0, "deadline_day": 0, "data": {}}
	sim.quests.activate_quest(Demo.LAST_QUEST)
	_assert(sim.quests.is_quest_active(Demo.LAST_QUEST), "The contest step is open")
	sim.quests.on_festival_result(4)
	_assert(not Demo.is_over(sim), "Fourth place does not end the demo")
	sim.quests.on_festival_result(3)
	_assert(Demo.is_over(sim), "A podium does")
	await _frames(4)
	_assert(hud.is_story_playing() and not modal.visible, "The festival scene plays first")
	for _i in 200:
		if modal.visible:
			break
		if hud.get_cutscene_player().is_playing():
			hud.get_cutscene_player().skip()
		await _frames(3)
	_assert(modal.visible and not _is_end(modal), "Then the quest card")
	_assert(modal.find_child("QuestNext", true, false) == null, "The quest card promises no next step")
	await _close_all(hud, modal)


func _is_end(modal: HudModal) -> bool:
	return modal.visible and modal.find_child("DemoMenuBtn", true, false) != null


## Closes card after card until none is left or the last card shows.
func _close_all(_hud: HarborHUD, modal: HudModal) -> void:
	for _i in 6:
		await _frames(4)
		if _is_end(modal):
			return
		modal.visible = false

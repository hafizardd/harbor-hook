extends SceneTree
## Dev mode opens everything (#220): in a brand-new harbor one press leaves nothing
## shut, the story stays put, and every harbor, ground, festival, scene and ending can
## be reached from the panel. A lock added later has to be opened by SimDevUnlock too,
## or this fails.
## Run: godot --headless --path game -s res://tests/verify_dev_unlock.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0
var scene: Node
var sim: HarborSim
var hud: HarborHUD
var overlay: DevOverlay


func _initialize() -> void:
	_run.call_deferred()


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append("%s [panel says: %s]" % [msg, overlay._status_lbl.text])


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _run() -> void:
	var dir := SaveGame.save_dir
	SaveGame.save_dir = "user://test_dev_unlock"
	DevMode.forced = true
	root.get_node("Settings").call("set_reduce_motion", true, false) # no camera flights to wait for
	root.get_node("SceneRouter").call("set_pending_params", {"player_name": "Tester"})
	scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	sim = scene.get("sim")
	hud = scene.get_node("HUD/HarborHUD") as HarborHUD
	overlay = scene.call("get_dev_overlay")
	await _settle()
	await _check_unlock()
	await _check_travel()
	await _check_events()
	scene.queue_free()
	await _frames(4)
	DevMode.forced = false
	for slot in SaveGame.all_slots():
		SaveGame.delete_slot(slot)
	DirAccess.remove_absolute(SaveGame.save_dir)
	SaveGame.save_dir = dir
	if _failures.is_empty():
		print("DEV_UNLOCK_OK: all %d checks passed" % _checks)
	else:
		printerr("DEV_UNLOCK_FAILED: %d of %d\n - %s" % [_failures.size(), _checks, "\n - ".join(_failures)])
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


## Closes scenes and windows until the harbor is quiet.
func _settle() -> void:
	for i in 60:
		if hud.is_story_playing():
			hud.get_cutscene_player().skip()
			hud.get_dialogue_box().finish()
		elif hud.is_modal_open():
			hud.get_modal().visible = false
		elif i > 3:
			return
		await _frames(2)


func _check_unlock() -> void:
	_assert(hud.guide.is_locked() and not SimDevUnlock.closed(sim).is_empty(), "A new harbor starts locked, in dev mode too")
	var chapter := sim.story.active_chapter
	var step := sim.quests.get_quest_state("pro_01_catch_three")
	var done := sim.quests.quest_states.values().filter(func(q: Dictionary) -> bool: return q["state"] == "completed").size()
	overlay.action_unlock_all()
	await _frames(3)
	_assert(SimDevUnlock.closed(sim).is_empty(), "Unlock Everything leaves nothing closed: %s" % [SimDevUnlock.closed(sim)])
	_assert(not hud.guide.is_running() and not hud.is_clock_stopped(), "The first day is over and the clock runs")
	_assert(sim.story.active_chapter == chapter and sim.quests.get_quest_state("pro_01_catch_three") == step, "The story stays where it was")
	_assert(sim.quests.quest_states.values().filter(func(q: Dictionary) -> bool: return q["state"] == "completed").size() == done, "No quest finishes by itself")
	var hulls := {}
	for b in sim.home.fleet.boats:
		hulls[str(b["hull"])] = true
	_assert(hulls.size() == sim.home.fleet.hulls.size(), "One boat of every type (%s)" % [hulls.keys()])

	for btn: Button in hud.find_children("Dock_*", "Button", true, false):
		_assert(not btn.disabled, "%s is open" % btn.name)
	for id: String in hud._panels:
		hud.open_panel(id)
		await _frames(2)
		_assert(hud.get_active_panel() == ("market" if id == "stock" else id), "Panel %s opens" % id)
		hud.close_panel()

	# Every building is on a plot sooner or later, and none is lost on the way.
	var seen := {}
	for i in 3:
		overlay.action_swap_buildings()
		for pid: String in ["e", "f", "g", "h"]:
			seen[sim.home.layout.get_plot(pid)["building_id"]] = true
	await _frames(3)
	_assert(seen.size() == 7, "Swapping shows all seven buildings (%d)" % seen.size())
	_assert(SimDevUnlock.closed(sim).is_empty(), "Swapping closes nothing")

	_assert(sim.get_harbors().all(func(h: SimHarbor) -> bool: return h.crew.pending_perks.is_empty()), "No perk windows for the new crew")
	var copy := HarborSim.new(1)
	_assert(copy.from_dict(sim.to_dict()) and SimDevUnlock.closed(copy).is_empty(), "It is all open after save and load: %s" % [SimDevUnlock.closed(copy)])
	overlay.action_unlock_all()
	_assert(sim.home.crew.hired_staff.size() == 8 and sim.home.fleet.boats.size() == 4, "Pressing it twice adds nothing twice")


func _check_travel() -> void:
	await _settle()
	for spot: String in DevOverlay.SPOTS:
		await overlay.action_walk_to(spot)
		var walk: HarborWalk = scene.call("get_walk")
		_assert(walk.is_walking() and walk.walker.spot().distance_to(DevOverlay.SPOTS[spot]) < 3.0, "Walks to %s" % spot)
	for def in sim.branches.defs:
		await overlay.action_sail(str(def["id"]))
		_assert(sim.view_harbor().id == str(def["id"]), "Sails to %s" % def["id"])
		await _settle() # the talk of a first visit
	for ground: Dictionary in sim.home.fleet.grounds:
		var gid := str(ground["id"])
		await overlay.action_fish_at(gid)
		await _frames(2)
		var cfg: Dictionary = scene.call("fishing_config")
		_assert((scene.get("camera_rig") as DioramaCamera).mode == DioramaCamera.ViewMode.FISHING and cfg["ground"] == gid and cfg["bands"] == ground["bands"], "Fishes at %s" % gid)
	for leg in sim.story.legends:
		await overlay.action_fish_legend(str(leg["id"]))
		await _frames(2)
		_assert((scene.call("fishing_config") as Dictionary)["spawn_legend_id"] == leg["id"], "%s is in the water" % leg["id"])


func _check_events() -> void:
	for fest in sim.events.festivals:
		await overlay.action_start_festival(str(fest["id"]))
		await _frames(3)
		_assert(str(sim.festivals.today().get("id", "")) == str(fest["id"]) and hud.is_modal_open(), "%s starts" % fest["id"])
		await _settle()
	for cutscene_id: String in sim.story.cutscenes:
		await overlay.action_play_cutscene(cutscene_id)
		await _frames(2)
		_assert(hud.get_cutscene_player().is_playing(), "%s plays" % cutscene_id)
		await _settle()
	await overlay.action_finish_story_step()
	_assert(sim.quests.is_quest_completed("pro_01_catch_three"), "Finish Story Step moves the story on")
	for id: String in ["B", "A", "C"]:
		await _settle()
		await overlay.action_play_ending(id)
		_assert(sim.story.ending_reached == id, "Ending %s plays (%s)" % [id, sim.story.ending_reached])

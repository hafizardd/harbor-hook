extends SceneTree
## One clock for hour and date, 1x from the start, crew at their work, the
## quick reel-in and the lighthouse beam.

var _failures: PackedStringArray = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	SaveGame.save_dir = "user://test_m21/"
	_check_midnight()
	_check_jobs()
	_check_recall()
	await _check_harbor()
	if _failures.is_empty():
		print("M21_HARBOR_OK: all checks passed")
	else:
		for f in _failures:
			printerr("FAIL: ", f)
		print("M21_HARBOR_FAILED: %d" % _failures.size())
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _assert(ok: bool, what: String) -> void:
	if not ok:
		_failures.append(what)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _check_midnight() -> void:
	var tod := TimeOfDay.new()
	tod.cycle_seconds = 120.0
	var hours: Array[String] = []
	tod.midnight_passed.connect(func() -> void: hours.append(tod.get_clock_string()))
	tod.set_time(SimCalendar.MORNING)
	for _i in 1200: # two whole days in 0.2 s steps
		tod._process(0.2)
	_assert(hours.size() == 2, "two days on the clock turn the date twice (%d)" % hours.size())
	for h in hours:
		_assert(h.begins_with("00:0"), "the date turns at midnight, not at %s" % h)
	tod.set_time(0.5)
	tod.set_time(0.95)
	_assert(hours.size() == 2, "setting the light does not turn the date")
	tod.free()


func _member(id: String, role: String, assignment: String = "") -> Dictionary:
	return {"id": id, "role": role, "assignment": assignment}


func _check_jobs() -> void:
	var crew: Array[Dictionary] = [
		_member("c", "clerk"), _member("m", "mechanic"), _member("k", "cook"), _member("d", "deckhand"),
		_member("p", "processor"), _member("t", "deckhand", "training"), _member("r", "skipper", "rest"),
		_member("a", "processor", "room:aquarium"),
	]
	var full := CrewJobs.assign(crew, ["office", "boat_shed", "crew_mess", "training_shed", "aquarium"] as Array[String], true)
	var rooms: Array[String] = []
	for job in full:
		rooms.append(str(job["room"]))
	_assert(rooms == ["office", "boat_shed", "crew_mess", "", "", "training_shed", "crew_mess", "aquarium"], "each job has its room (%s)" % [rooms])
	_assert((full[3]["rounds"] as Array).has("berth") and (full[4]["rounds"] as Array).has("smoker"), "deckhands work the berth, processors the smoker")
	_assert(str((full[6]["post"] as Dictionary)["anim"]) == "Sit", "resting crew sit down")
	var bare := CrewJobs.assign(crew, ["office"] as Array[String], false)
	_assert(not (bare[4]["rounds"] as Array).has("smoker"), "nobody works a smoker that is not built")
	for job in bare:
		_assert(not (job["post"] as Dictionary).is_empty() or (job["rounds"] as Array).size() > 1, "%s has somewhere to be" % job["id"])


func _check_recall() -> void:
	var c := FishingController.new()
	root.add_child(c)
	c.set_process(false)
	c.start({"mode": "pier", "seed": 5, "duration": 120.0, "fish_count": 0})
	c.tick(1.0)
	_assert(not c.recall(), "nothing to reel in before the cast")
	c.set_aim_target(c.origin + Vector3(0.0, 0.0, 13.0))
	c.release_cast(c.sweet_power())
	while c.state == FishingController.State.CAST:
		c.tick(0.05)
	var before := c.remaining
	_assert(c.recall() and not c.can_recall(), "the lure can be called back once")
	while c.state == FishingController.State.RETRIEVE and before - c.remaining < 5.0:
		c.tick(0.02)
	_assert(c.state == FishingController.State.READ and before - c.remaining < 0.8, "and is back in under a second (%.2f s)" % (before - c.remaining))
	c.primary_pressed()
	_assert(c.charging, "the next cast starts right away")
	c.charging = false

	var fish := FishAgent.new(c.db.get_by_id("cod"), 3.0)
	fish.school = {"members": 1}
	fish.pos = c.origin + Vector3(0.0, -2.0, 10.0)
	c.pond.agents.append(fish)
	c.biter = fish
	c._strike()
	_assert(c.recall() and c.state == FishingController.State.READ and c.fight == null, "a hooked fish can be let go")
	_assert(c.result.lures_lost == 0 and c.result.line_snaps == 0, "and the lure stays in the box")
	c.queue_free()


func _check_harbor() -> void:
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	var sim: HarborSim = scene.sim
	var tod: TimeOfDay = scene._time_of_day
	var diorama := scene.get_node("HarborWorld/HarborDiorama") as HarborDiorama
	hud.get_dialogue_box().finish()
	_assert(hud._speed_level == 1 and not hud.is_clock_stopped(), "the harbor starts at 1x")
	_assert(is_equal_approx(tod.cycle_seconds, HarborHUD.DAY_SECONDS), "a day at 1x lasts DAY_SECONDS")

	var day := sim.calendar.total_days
	tod.set_time(TimeOfDay.MIDNIGHT - 0.00002)
	await _frames(20)
	_assert(sim.calendar.total_days == day + 1, "midnight turns the page once (%d days)" % (sim.calendar.total_days - day))
	hud.get_modal().visible = false
	await _frames(2)

	# Out fishing, the harbor clock waits and then goes on at the same speed.
	hud.set_speed(2)
	hud.visible = false
	await _frames(2)
	var t := tod.time
	await _frames(10)
	_assert(tod.time == t, "the clock waits while the owner fishes")
	hud.visible = true
	await _frames(10)
	_assert(tod.time != t and hud._speed_level == 2, "and goes on at the speed it had")
	hud.set_speed(0)

	tod.set_time(0.5)
	day = sim.calendar.total_days
	scene._skip_day_night()
	_assert(tod.is_night() and sim.calendar.total_days == day, "N goes to tonight, same date")
	scene._skip_day_night()
	_assert(not tod.is_night() and sim.calendar.total_days == day + 1, "N again goes to the next morning and date")
	hud.get_modal().visible = false

	tod.set_time(0.61)
	await _frames(2)
	var data := sim.to_dict()
	var again := HarborSim.new(1)
	again.from_dict(data)
	_assert(is_equal_approx(again.calendar.clock, 0.61), "a save keeps the hour (%.2f)" % again.calendar.clock)

	# Crew: the clerk sits in the office, and a new day does not move anybody.
	sim.company.money = 5000.0
	sim.hire_staff("lin_chen")
	sim.hire_staff("tomas_reed")
	hud.set_speed(1)
	await _frames(3)
	var clerk := diorama.find_child("Staff_lin_chen", true, false) as Node3D
	var office: Vector3 = diorama._plot_pos(sim.get_plot("a"))
	_assert(clerk != null and Vector2(clerk.position.x - office.x, clerk.position.z - office.z).length() < 2.0, "the clerk works inside the office")
	sim.tick_day()
	await _frames(2)
	_assert(diorama.find_child("Staff_lin_chen", true, false) == clerk, "a new day leaves the crew where they are")

	# A full outdoor crew never sends two people to the same spot.
	sim.debug_set_tier(4)
	sim.company.money = 50000.0
	for id: String in ["bram_keller", "mira_solis", "nadia_voss", "owen_hale"]:
		sim.hire_staff(id)
	await _frames(2)
	var shared := 0
	Engine.time_scale = 6.0
	for _i in 60:
		var seen: Dictionary = {}
		for actor in diorama._staff_actors:
			if (actor["post"] as Dictionary).is_empty() and str(actor["haul_phase"]) == "":
				shared += int(seen.has(actor["station"]))
				seen[actor["station"]] = true
		await _frames(6)
	Engine.time_scale = 1.0
	_assert(shared == 0, "no two crew share a working spot (%d)" % shared)

	# Lighthouse
	tod.set_time(0.86)
	hud.set_speed(0)
	await _frames(60)
	var beam := scene.find_child("Beam", true, false) as Node3D
	_assert(beam.visible and float((scene.get_node("HarborWorld/HarborSet") as HarborSet)._beam_glow) > 0.0, "the beam lights up at night")
	tod.set_time(0.4)
	for _i in 200:
		(scene.get_node("HarborWorld/HarborSet") as HarborSet)._update_lighthouse(0.05)
	_assert(not beam.visible, "and is off by day")
	scene.queue_free()
	await _frames(3)

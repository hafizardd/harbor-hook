extends SceneTree
## Headless M1 Gray-box Fishing verification test.
## Run with: godot_console --headless --path game -s res://tests/verify_m1_fishing.gd

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	# 1. SpeciesDB checks
	var db := SpeciesDB.new()
	_assert(db.all_species().size() == 6, "Expected 6 species in species.json, got %d" % db.all_species().size())
	_assert(db.filter("deep", "", true).size() == 1, "Expected 1 deep species (hand-only snapper)")
	_assert(db.filter("deep", "", false).is_empty(), "Deep rare species should be hand_only")

	# 2. CatchResult grade checks
	_assert(CatchResult.grade_from_accuracy(0.90) == "A", "0.90 accuracy should be Grade A")
	_assert(CatchResult.grade_from_accuracy(0.70) == "B", "0.70 accuracy should be Grade B")
	_assert(CatchResult.grade_from_accuracy(0.50) == "C", "0.50 accuracy should be Grade C")
	_assert(CatchResult.grade_from_accuracy(0.20) == "D", "0.20 accuracy should be Grade D")

	# 3. FishingSession scene checks
	var packed := load("res://scenes/fishing_session.tscn") as PackedScene
	_assert(packed != null, "fishing_session.tscn failed to load")
	if packed == null:
		_finish()
		return

	var session := packed.instantiate() as FishingSession
	root.add_child(session)
	await process_frame

	# Pier restriction check (shallow only)
	session.start_session({"allowed_bands": ["shallow"], "location": "pier", "seed": 42})
	_assert(session.select_band("shallow"), "Shallow should be selectable on pier")
	_assert(not session.select_band("mid"), "Mid should be locked on pier")
	_assert(not session.select_band("deep"), "Deep should be locked on pier")

	# Full boat session with all 3 bands
	session.start_session({"allowed_bands": ["shallow", "mid", "deep"], "location": "boat", "seed": 77})
	_assert(session.select_band("deep"), "Deep should be selectable on boat")

	var obs := {"landed": 0, "completed": null}
	session.fish_landed.connect(func(_e: Dictionary) -> void: obs["landed"] = int(obs["landed"]) + 1)
	session.session_completed.connect(func(r: CatchResult) -> void: obs["completed"] = r)

	# Cast -> Sink -> Bite -> Hook -> Clean Reel -> Land
	session.begin_cast(0.75)
	_assert(session.phase == FishingSession.Phase.SINKING, "begin_cast should enter SINKING")
	_assert(session.get_result().bait_used == 1, "Cast should consume 1 bait")

	var snapper := db.get_by_id("snapper")
	session._trigger_bite(snapper)
	_assert(session.phase == FishingSession.Phase.BITE, "_trigger_bite should enter BITE")

	session._hook_fish_success()
	_assert(session.phase == FishingSession.Phase.REELING, "_hook_fish_success should enter REELING")

	# Simulate clean reeling by keeping marker aligned with safe zone
	for _step in range(260):
		if session.phase != FishingSession.Phase.REELING:
			break
		session._reel_marker = session._zone_center
		session._reel_vel = 0.0
		session._step_reeling(0.03)

	_assert(int(obs["landed"]) == 1, "Clean reel should land 1 fish, got %d" % int(obs["landed"]))
	_assert(session.get_result().catches.size() == 1, "CatchResult should record 1 catch")
	_assert(session.get_result().catches[0]["grade"] == "A", "Perfect reel should award Grade A")
	_assert(session.phase == FishingSession.Phase.AIM_CAST, "Landing a fish should return to AIM_CAST")

	# Hazard collision check
	session.begin_cast(0.5)
	session._on_hazard_hit("jellyfish")
	_assert(session.get_result().line_snaps == 1, "Hazard hit should increment line_snaps")
	_assert(session.phase == FishingSession.Phase.AIM_CAST, "Hazard hit should reset to AIM_CAST")

	# Auto-fish check
	session.trigger_auto_fish()
	var completed_result: CatchResult = obs["completed"] as CatchResult
	_assert(completed_result != null, "trigger_auto_fish should emit session_completed")
	if completed_result != null:
		_assert(completed_result.auto_fished, "CatchResult.auto_fished should be true")
		_assert(completed_result.catches.size() >= 2, "Auto-fish should add catches to existing haul")
		for i in range(1, completed_result.catches.size()):
			var c: Dictionary = completed_result.catches[i]
			_assert(not bool(c["hand_caught"]), "Auto-fished catches must have hand_caught == false")
			_assert(str(c["species_id"]) != "snapper", "Auto-fish must never catch hand-only species")

	session.queue_free()
	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("M1 ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M1_FISHING_OK: all checks passed")
		quit(0)
	else:
		printerr("M1_FISHING_FAILED: %d failure(s)" % _failures.size())
		quit(1)

extends SceneTree
## Headless core-fishing checks. Started in M1 against the 2D side-view
## session; ported to the 3D FishingController in M8 (#30). The controller is
## driven directly (no rendering), so this stays headless-safe.
## Run with: godot_console --headless --path game -s res://tests/verify_m1_fishing.gd

const S := FishingController.State

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	# 1. SpeciesDB checks
	var db := SpeciesDB.new()
	_assert(db.all_species().size() == 40, "Expected 40 species in species.json, got %d" % db.all_species().size())
	var legendary := 0
	for sp in db.all_species():
		if SpeciesDB.is_legendary(sp):
			legendary += 1
	_assert(legendary == 6 and db.all_species().size() - legendary == 34, "34 catchable roster fish + 6 legendaries")
	_assert(db.filter("deep", "", true).size() == 6, "Expected 6 deep roster fish, got %d" % db.filter("deep", "", true).size())
	var deep_hand_only := db.filter("deep", "", false)
	_assert(deep_hand_only.size() == 3, "Deep hand-only fish: wolffish, halibut, anglerfish (%d)" % deep_hand_only.size())

	# 2. CatchResult grade checks (v1 accuracy grades, still used by auto-fish and crew trips)
	_assert(CatchResult.grade_from_accuracy(0.90) == "A", "0.90 accuracy should be Grade A")
	_assert(CatchResult.grade_from_accuracy(0.70) == "B", "0.70 accuracy should be Grade B")
	_assert(CatchResult.grade_from_accuracy(0.50) == "C", "0.50 accuracy should be Grade C")
	_assert(CatchResult.grade_from_accuracy(0.20) == "D", "0.20 accuracy should be Grade D")

	# 3. Pier restriction: shallow fish only.
	var pier := _new_controller({"mode": "pier", "seed": 42})
	_assert(pier.bands == ["shallow"], "The pier fishes the shallow band only")
	for a in pier.pond.agents:
		_assert(str(a.species.get("depth_band", "")) == "shallow", "Pier fish are shallow (%s)" % str(a.species.get("id")))
	pier.queue_free()

	# 4. Boat with all 3 bands: the deep hand-only wolffish can be met.
	var boat := _new_controller({"mode": "boat", "bands": ["shallow", "mid", "deep"], "seed": 77, "fish_count": 30})
	_assert(boat.bands.has("deep"), "Deep should be fishable from the boat")
	_ensure_species(boat, "wolffish")
	_ensure_species(boat, "mackerel")
	var obs := {"landed": 0, "completed": null}
	boat.fish_landed.connect(func(_e: Dictionary) -> void: obs["landed"] = int(obs["landed"]) + 1)
	boat.session_completed.connect(func(r: CatchResult) -> void: obs["completed"] = r)

	# Cast -> bite -> strike -> clean fight -> land
	_cast(boat)
	_assert(boat.state == S.RETRIEVE, "A cast should land the lure and start the retrieve")
	_assert(boat.result.bait_used == 1, "Cast should consume 1 bait")
	_force_bite(boat, "mackerel")
	_assert(boat.state == S.STRIKE, "A bite should open the strike window")
	boat.tick(0.1)
	boat.primary_pressed()
	boat.primary_released()
	_assert(boat.state == S.FIGHT, "Striking in the window should hook the fish")
	_clean_fight(boat)
	_assert(int(obs["landed"]) == 1, "A clean fight should land 1 fish, got %d" % int(obs["landed"]))
	_assert(boat.result.catches.size() == 1, "CatchResult should record 1 catch")
	if boat.result.catches.size() == 1:
		var e: Dictionary = boat.result.catches[0]
		_assert(str(e["grade"]) == "A", "A clean fight should award Grade A (got %s, handling %.2f)" % [e["grade"], float(e["handling"])])
		_assert(bool(e["hand_caught"]), "Fought fish are hand-caught")
	boat.primary_pressed()
	_assert(boat.state == S.READ, "After the result card the angler is back to reading the water")

	# Line snap (replaces the M1 jellyfish hazard): holding the reel through a big
	# fish's runs breaks the line.
	_cast(boat)
	_force_bite(boat, "wolffish")
	boat.tick(0.1)
	boat.primary_pressed()
	var snaps_before := boat.result.line_snaps
	var steps := 0
	while boat.state == S.FIGHT and steps < 3000:
		boat.reel_held = true
		boat.change_drag(1)
		boat.tick(1.0 / 30.0)
		steps += 1
	_assert(boat.result.line_snaps == snaps_before + 1, "Reeling flat out against a wolffish should snap the line")
	_assert(boat.state == S.READ, "A snap should send the angler back to reading the water (state %d)" % boat.state)

	# Auto-fish the rest: net-caught fish only, never hand-only species.
	boat.auto_fish_rest()
	var done: CatchResult = obs["completed"] as CatchResult
	_assert(done != null, "auto_fish_rest should emit session_completed")
	if done != null:
		_assert(done.auto_fished, "CatchResult.auto_fished should be true")
		_assert(done.catches.size() >= 2, "Auto-fish should add catches to the existing haul")
		for i in range(1, done.catches.size()):
			var c: Dictionary = done.catches[i]
			_assert(not bool(c["hand_caught"]), "Auto-fished catches must have hand_caught == false")
			var auto_sp := db.get_by_id(str(c["species_id"]))
			_assert(not bool(auto_sp.get("hand_only", false)), "Auto-fish must never catch hand-only species (%s)" % str(c["species_id"]))
	_assert(boat.state == S.SUMMARY, "Auto-fish ends the day on the summary")

	boat.queue_free()
	await process_frame
	_finish()


func _new_controller(config: Dictionary) -> FishingController:
	var c := FishingController.new()
	root.add_child(c)
	c.set_process(false)
	c.start(config)
	for i in 40:
		c.tick(1.0 / 30.0)
	return c


## Guarantees one live agent of species_id in the pond (deterministic bite tests).
func _ensure_species(c: FishingController, species_id: String) -> void:
	for a in c.pond.agents:
		if a.id() == species_id:
			return
	var sp := SpeciesDB.new().get_by_id(species_id)
	if sp.is_empty():
		return
	var fish := FishAgent.new(sp, float(sp.get("base_weight_kg", 1.0)))
	fish.home_depth = 4.5
	fish.pos = Vector3(0.0, -4.5, 12.0)
	fish.school = {"center": fish.pos, "target": fish.pos, "members": 1}
	c.pond.agents.append(fish)


func _cast(c: FishingController) -> void:
	c.set_aim_target(c.origin + Vector3(0.0, -c.origin.y, 8.0))
	c.primary_pressed()
	c.power = 0.55
	c.primary_released()
	for i in 120:
		c.tick(1.0 / 30.0)
		if c.state != S.CAST:
			break


## Puts a fish of species_id (or any fish) on the lure and waits for the bite.
func _force_bite(c: FishingController, species_id: String) -> void:
	var biter: FishAgent = null
	for a in c.pond.agents:
		if a.state == FishAgent.State.FLEE:
			continue
		if biter == null or str(a.species.get("id", "")) == species_id:
			biter = a
		if str(a.species.get("id", "")) == species_id:
			break
	if biter == null:
		return
	c.lure.pos.y = -biter.home_depth
	biter.pos = c.lure.pos + Vector3(0.2, 0, 0)
	biter.interest = 1.0
	biter.set_state(FishAgent.State.FOLLOW)
	for i in 240:
		c.tick(1.0 / 30.0)
		if c.state == S.STRIKE:
			return


## A textbook fight: reel while tension is safely inside the band, rod against every side run,
## then tap the net/gaff when the marker is centred.
func _clean_fight(c: FishingController) -> void:
	var steps := 0
	while c.state == S.FIGHT and steps < 6000:
		var f := c.fight
		var mid := (f.safe_band.x + f.safe_band.y) * 0.5
		c.reel_held = f.tension < mid and not f.jumping
		c.set_rod_input(1.0 if f.direction == FishFight.Dir.LEFT else (-1.0 if f.direction == FishFight.Dir.RIGHT else 0.0))
		if f.tension > 0.9 and f.drag_step > 1:
			c.change_drag(-1)
		elif f.tension < 0.3 and f.drag_step < 4:
			c.change_drag(1)
		c.tick(1.0 / 60.0)
		steps += 1
	if c.state == S.LAND:
		var g := 0
		while absf(c.land_marker() - 0.5) > c.land_window() * 0.3 and g < 600:
			c.tick(1.0 / 120.0)
			g += 1
		c.primary_pressed()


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

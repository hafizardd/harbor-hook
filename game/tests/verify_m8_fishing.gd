extends SceneTree
## Headless M8 3D-fishing checks: CatchResult v4 fields and hand grade (#27),
## cast prediction (#19), lure input (#21), fish agents (#22), strike (#24),
## the tension fight (#25), landing (#26), the controller loop and
## owner-skippered sea days (#28).
## Run with: godot --headless --path game -s res://tests/verify_m8_fishing.gd

var _failures: PackedStringArray = PackedStringArray()
var _db: SpeciesDB


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_db = SpeciesDB.new()
	_check_catch_result()
	_check_inventory_records()
	_check_cast()
	_check_lure_input()
	_check_agents()
	_check_fight()
	_check_rarity_and_band()
	_check_clues_and_sonar()
	await _check_jump_clue()
	await _check_controller_loop()
	_check_owner_trip()
	await _check_sea_day_prompt()
	_finish()


func _check_catch_result() -> void:
	# Grade formula: base C at tier 0, +1 at handling 0.45, +2 at 0.80, cap A.
	_assert(CatchResult.hand_grade(0.2) == "C", "poor handling, tier 0 -> C")
	_assert(CatchResult.hand_grade(0.5) == "B", "fair handling -> B")
	_assert(CatchResult.hand_grade(0.9) == "A", "clean fight -> A")
	_assert(CatchResult.hand_grade(0.9, 2) == "A", "grade is capped at A")
	_assert(CatchResult.hand_grade(0.2, 0, "storm") == "D", "storm lowers the base a step")
	_assert(CatchResult.hand_grade(0.5, 1) == "A", "ice box tier 1 + 1 step -> A")

	var res := CatchResult.new()
	var old := res.add_catch(_db.get_by_id("mackerel"), 0.9, true)
	for key in ["length_cm", "morph", "lure_id", "handling", "is_record", "is_legendary", "xp"]:
		_assert(old.has(key), "v1 add_catch entry has default %s" % key)
	_assert(float(old["handling"]) < 0.0, "v1 entries have handling -1")
	_assert(float(old["length_cm"]) > 20.0, "length computed from weight")
	var hand := res.add_hand_catch(_db.get_by_id("cod"), {"weight_kg": 4.2, "handling": 0.85, "lure_id": "jig", "is_first": true})
	_assert(hand["grade"] == "A", "hand catch with 0.85 handling is A")
	_assert(hand["lure_id"] == "jig" and bool(hand["hand_caught"]), "hand catch keeps lure and tag")
	_assert(int(hand["xp"]) > 10, "first catch gives bonus xp (%d)" % int(hand["xp"]))
	var heavier := CatchResult.length_for_weight(_db.get_by_id("cod"), 6.0)
	_assert(heavier > float(hand["length_cm"]), "heavier fish is longer")


func _check_inventory_records() -> void:
	var sim := HarborSim.new(7)
	var res := CatchResult.new()
	res.add_hand_catch(_db.get_by_id("bream"), {"weight_kg": 1.5, "handling": 0.5})
	res.add_catch(_db.get_by_id("bream"), 0.7, false) # grade B, net-caught
	var crates := sim.ingest_catch_result(res)
	_assert(crates.size() == 2, "hand and net fish of the same grade go in separate crates (%d)" % crates.size())
	_assert(is_equal_approx(sim.inventory.get_record_weight("bream"), 1.5), "hand catch sets the species record")
	_assert(sim.company.owner_xp > 0, "owner xp stored")
	var data := sim.to_dict() if sim.has_method("to_dict") else {}
	if not data.is_empty():
		var sim2 := HarborSim.new(8)
		sim2.from_dict(data)
		_assert(is_equal_approx(sim2.inventory.get_record_weight("bream"), 1.5), "records survive save/load")
		_assert(sim2.company.owner_xp == sim.company.owner_xp, "owner xp survives save/load")


func _check_cast() -> void:
	var origin := Vector3(4.4, 1.6, 7.4)
	var wind := Vector2(1.2, -0.4)
	var target := Vector3(7.0, 0.0, 17.0)
	var predicted := FishingCast.predicted_landing(origin, target, 14.0, wind)
	var p := FishingCast.power_for_distance(Vector2(target.x - origin.x, target.z - origin.z).length(), 14.0)
	var actual := FishingCast.landing_point(origin, target - origin, p, 14.0, wind)
	_assert(predicted.distance_to(actual) < 0.05, "cast lands where the reticle predicted")
	_assert(actual.distance_to(target) > 0.1, "wind drifts the cast off the aim point")
	var far := FishingCast.landing_point(origin, Vector3(0, 0, 1), 1.0, 14.0, Vector2.ZERO)
	_assert(absf(Vector2(far.x - origin.x, far.z - origin.z).length() - 14.0) < 0.01, "full power reaches the rod's range")


func _check_lure_input() -> void:
	var lures := FishingLure.load_all()
	_assert(lures.size() >= 4, "lures.json loads")
	var rod := Vector3(0, 1, 0)
	var l := FishingLure.new(lures[0])
	l.max_depth = 4.0
	l.drop_at(Vector3(0, 0, 10))
	for i in 60:
		l.update(1.0 / 30.0, rod)
	_assert(l.depth() > 1.0 and is_equal_approx(l.pos.z, 10.0), "letting go sinks the lure (%.2f m)" % l.depth())
	var z0 := l.pos.z
	var d0 := l.depth()
	l.press()
	for i in 45:
		l.update(1.0 / 30.0, rod)
	_assert(l.pos.z < z0 - 1.5 and l.depth() < d0, "holding reels it in and up")
	l.release()
	l.update(0.1, rod)
	_assert(not l.held and is_equal_approx(l.speed, 0.0), "and letting go stops it")


func _check_agents() -> void:
	var mackerel := _db.get_by_id("mackerel")
	var a := FishAgent.new(mackerel, 1.0)
	var right := a.interest_rate("spoon", "shallow")
	var wrong := a.interest_rate("jig", "shallow")
	var deep := a.interest_rate("spoon", "mid")
	_assert(right > 0.5, "the right lure fills interest fast (%.2f)" % right)
	_assert(wrong < right * 0.5, "the wrong lure takes over twice as long (%.2f)" % wrong)
	_assert(deep < right * 0.3, "wrong depth cuts interest")

	# Right lure: a mackerel next to a spoon bites in < 20 s.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	a.pos = Vector3(0, -1.0, 12)
	a.home_depth = 1.0
	a.school = {"center": Vector3(0, 0, 12), "target": Vector3(0, 0, 12), "members": 1}
	var lure := {"active": true, "pos": Vector3(0.5, -1.0, 12.5), "id": "spoon", "band": "shallow"}
	var t := 0.0
	var bit := false
	while t < 20.0 and not bit:
		var ev := a.update(0.1, lure, true, rng)
		if ev == "bite":
			bit = true
		lure["pos"] = (lure["pos"] as Vector3) + Vector3(0, 0, -0.02)
		t += 0.1
	_assert(bit, "right lure gets a bite within 20 s (t=%.1f)" % t)

	# Wrong lure at the wrong depth: no bite in 20 s.
	var b := FishAgent.new(mackerel, 1.0)
	b.pos = Vector3(0, -1.0, 12)
	b.home_depth = 1.0
	b.school = {"center": Vector3(0, 0, 12), "target": Vector3(0, 0, 12), "members": 1}
	var wrong_lure := {"active": true, "pos": Vector3(0.5, -1.0, 12.5), "id": "jig", "band": "mid"}
	var bites := 0
	for i in 200:
		if b.update(0.1, wrong_lure, true, rng) == "bite":
			bites += 1
	_assert(bites == 0, "wrong lure and depth get no bite in 20 s")

	# Pond: spawns, splash spooks a school, 30 agents update cheaply.
	var pond := FishPond.new()
	pond.setup(_db, {"bands": ["shallow", "mid"], "fish_count": 30, "max_depth": 4.0, "season": "summer"}, rng)
	_assert(pond.agents.size() >= 28, "pond spawns ~30 fish (%d)" % pond.agents.size())
	var target := pond.agents[0]
	var fled := pond.splash(target.pos, 1.0)
	_assert(fled >= 1 and target.state == FishAgent.State.FLEE, "a splash on top of a fish spooks it and its school")
	var t0 := Time.get_ticks_usec()
	for i in 300:
		pond.update(1.0 / 60.0, lure)
	var per_frame_us := float(Time.get_ticks_usec() - t0) / 300.0
	_assert(per_frame_us < 2000.0, "30 agents update in < 2 ms per frame (%.0f us)" % per_frame_us)


## A decent player: hold below the middle of the green, let go above it.
func _fight_policy(f: FishFight) -> void:
	f.reeling = f.tension < (f.safe_band.x + f.safe_band.y) * 0.5


func _new_fight(species_id: String, gear: Dictionary = {}, assists: Dictionary = {}) -> FishFight:
	var sp := _db.get_by_id(species_id)
	var f := FishFight.new()
	f.setup(sp, float(sp["base_weight_kg"]), 12.0, gear, assists)
	return f


func _check_fight() -> void:
	var rng := RandomNumberGenerator.new()
	var fight_gear := {"cod": FishAngler.gear_for(2), "wolffish": FishAngler.gear_for(3)}
	for sp_id: String in ["sardine", "mackerel", "bream", "squid", "cod", "wolffish"]:
		var landed := 0
		var total_time := 0.0
		for trial in 5:
			rng.seed = 100 + trial
			var f := _new_fight(sp_id, fight_gear.get(sp_id, {}))
			var steps := 0
			while f.outcome == "" and steps < 3600:
				_fight_policy(f)
				f.step(1.0 / 30.0, rng)
				steps += 1
			if f.outcome == "ready":
				landed += 1
				total_time += f.time
		_assert(landed >= 4, "%s: a decent player lands it (%d/5)" % [sp_id, landed])
		if landed > 0:
			var avg := total_time / landed
			_assert(avg > 4.0 and avg < 60.0, "%s: fight lasts a sensible time (%.1f s)" % [sp_id, avg])

	# The gauge starts empty; holding fills it and letting go drains it.
	var g := _new_fight("mackerel")
	_assert(is_zero_approx(g.tension), "the gauge starts at zero")
	g.reeling = true
	for i in 15:
		g.step(1.0 / 30.0, rng)
	var filled := g.tension
	_assert(filled > 0.15, "holding fills the gauge (%.2f)" % filled)
	g.reeling = false
	for i in 10:
		g.step(1.0 / 30.0, rng)
	_assert(g.tension < filled, "letting go drains it")

	# Holding too long goes into the red and snaps any line.
	for sp_id: String in ["sardine", "wolffish", "harbor_king"]:
		var f := _new_fight(sp_id)
		var steps := 0
		while f.outcome == "" and steps < 900:
			f.reeling = true
			f.step(1.0 / 30.0, rng)
			steps += 1
		_assert(f.outcome == "snap" and f.time < 5.0, "%s: holding all the way snaps the line (%s, %.1f s)" % [sp_id, f.outcome, f.time])
	var saved := _new_fight("mackerel", {}, {"no_snap": true})
	for i in 300:
		saved.reeling = true
		saved.step(1.0 / 30.0, rng)
	_assert(saved.outcome != "snap", "the no-snap assist keeps the line whole")

	# Not holding at all: the fish swims off with all the line, at full HP.
	var idle := _new_fight("sardine")
	var n := 0
	while idle.outcome == "" and n < 3600:
		idle.step(1.0 / 30.0, rng)
		n += 1
	_assert(idle.outcome == "escaped" and idle.line_out >= idle.capacity, "an idle player loses the fish at the line's end (%s)" % idle.outcome)
	_assert(is_equal_approx(idle.stamina, 1.0), "which costs it no HP")

	# In the green it loses HP and comes closer; below, it swims off and HP stays lost.
	var fish := _new_fight("mackerel")
	fish._move_wait = 99.0
	fish.time = 5.0
	fish.stamina = 0.6
	fish.tension = 0.6
	fish.step(1.0 / 30.0, rng)
	_assert(fish.stamina < 0.6 and fish.line_out < 12.0, "the green band drains HP and distance")
	var left := fish.stamina
	fish.tension = 0.0
	for i in 60:
		fish.step(1.0 / 30.0, rng)
	_assert(fish.line_out > 12.0 and fish.taking_line, "below it the fish takes line")
	_assert(is_equal_approx(fish.stamina, left), "and never gets HP back")

	# The less HP, the faster it comes and the wider the green.
	var pulled := {}
	var width := {}
	for hp: float in [1.0, 0.1]:
		var f := _new_fight("cod")
		f.stamina = hp
		f._stand_used = true
		f._update_band(0.0)
		f.tension = (f.safe_band.x + f.safe_band.y) * 0.5
		width[hp] = f.safe_band.y - f.safe_band.x
		f._step_distance(1.0)
		pulled[hp] = 12.0 - f.line_out
	_assert(float(pulled[0.1]) > float(pulled[1.0]) * 2.0, "a beaten fish comes in much faster (%s)" % pulled)
	_assert(float(width[0.1]) > float(width[1.0]) * 1.2, "and is easier to hold (%s)" % width)

	# Caught close by, with HP to spare.
	var near := _new_fight("cod")
	near.line_out = FishFight.LAND_DISTANCE
	near.step(1.0 / 30.0, rng)
	_assert(near.outcome == "ready" and near.stamina > 0.9, "a fish at the pier is caught whatever its HP")

	var inker := _new_fight("squid")
	var inked := false
	for i in 900:
		_fight_policy(inker)
		inker.line_out = 12.0
		inker.stamina = 1.0
		inker.step(1.0 / 30.0, rng)
		inked = inked or inker.inked > 0.0
	_assert(inked, "squid inks during the fight")

	var hand := _new_fight("mackerel")
	hand.time = 10.0
	hand.band_time = 9.5
	_assert(hand.handling() > 0.8, "a clean fight scores high handling")
	hand.spikes = 8
	_assert(hand.handling() < 0.6, "trips into the red lower handling")

	var band := _new_fight("cod")
	_assert(band.safe_band.y - band.safe_band.x <= 0.26, "the green band is narrow (%.2f wide)" % (band.safe_band.y - band.safe_band.x))
	var wide := _new_fight("cod", {}, {"wide_band": true})
	_assert(wide.safe_band.y - wide.safe_band.x > band.safe_band.y - band.safe_band.x + 0.1, "wide-band assist widens it")


func _check_rarity_and_band() -> void:
	for sp in _db.all_species():
		var r: String = str(sp.get("rarity", ""))
		_assert(SpeciesDB.RARITY_ORDER.has(r), "species %s has valid rarity '%s'" % [str(sp.get("id", "")), r])

	var res := CatchResult.new()
	var old_entry := res.add_catch(_db.get_by_id("bream"), 0.8, true)
	_assert(str(old_entry.get("rarity", "")) == "uncommon", "add_catch records species rarity")
	var epic_entry := res.add_hand_catch(_db.get_by_id("wolffish"), {"weight_kg": 5.0, "handling": 0.9})
	_assert(str(epic_entry.get("rarity", "")) == "epic", "add_hand_catch records epic rarity")
	var leg_entry := res.add_hand_catch(_db.get_by_id("cod"), {"weight_kg": 8.0, "handling": 0.9, "is_legendary": true})
	_assert(str(leg_entry.get("rarity", "")) == "legendary", "is_legendary forces legendary rarity")

	# Higher rarity narrows the green band at equal weight.
	var prev_r := 999.0
	for r_id: String in SpeciesDB.RARITY_ORDER:
		var bw := FishFight.band_half_for(r_id, 2.0, false)
		_assert(bw >= FishFight.MIN_BAND_HALF, "%s band stays above floor (%.3f)" % [r_id, bw])
		_assert(bw < prev_r, "%s band (%.3f) is narrower than previous rarity (%.3f)" % [r_id, bw, prev_r])
		prev_r = bw

	# Heavier weight narrows the green band at equal rarity.
	var prev_w := 999.0
	for wt: float in [0.5, 2.0, 5.0, 10.0]:
		var bw := FishFight.band_half_for("rare", wt, false)
		_assert(bw >= FishFight.MIN_BAND_HALF, "%.1f kg band stays above floor (%.3f)" % [wt, bw])
		_assert(bw < prev_w, "%.1f kg band (%.3f) is narrower than lighter weight (%.3f)" % [wt, bw, prev_w])
		prev_w = bw

	# Wide-band assist widens the scaled band cleanly.
	var normal_half := FishFight.band_half_for("epic", 4.8, false)
	var wide_half := FishFight.band_half_for("epic", 4.8, true)
	_assert(wide_half > normal_half + 0.04, "wide-band assist widens scaled epic band (%.3f -> %.3f)" % [normal_half, wide_half])

	# FishAgent interest icon separates notice/follow (1), nibble (2), and bite (3).
	var ag := FishAgent.new(_db.get_by_id("mackerel"), 1.0)
	_assert(ag.interest_icon() == 0, "wandering fish shows no icon")
	ag.set_state(FishAgent.State.FOLLOW)
	ag.interest = 0.9
	_assert(ag.interest_icon() == 1, "following fish shows '?' even at high interest")
	ag.set_state(FishAgent.State.NIBBLE)
	_assert(ag.interest_icon() == 2, "nibbling fish shows '...' (wait)")
	ag.set_state(FishAgent.State.BITE)
	_assert(ag.interest_icon() == 3, "biting fish shows '!' (strike)")


func _check_clues_and_sonar() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var pond := FishPond.new()
	pond.setup(_db, {"bands": ["shallow", "mid"], "fish_count": 24, "max_depth": 4.0, "season": "summer"}, rng)
	var clues := pond.clue_points()
	_assert(clues.size() == pond.schools.size(), "one clue per live school")
	var any_birds := false
	for clue in clues:
		var sp := _db.get_by_id(str(clue["species_id"]))
		var school: Dictionary = {}
		for s in pond.schools:
			if int(s["id"]) == int(clue["id"]):
				school = s
		_assert((clue["pos"] as Vector3).is_equal_approx(school["center"]), "clue sits on its school")
		if bool(clue["birds"]):
			any_birds = true
			_assert(bool(sp.get("bird_bait", false)) and str(sp["depth_band"]) == "shallow", "birds only over shallow bait fish (%s)" % sp["id"])
		if str(sp["depth_band"]) != "shallow":
			_assert(not bool(clue["ripples"]) and not bool(clue["birds"]), "deep schools give no surface clue")
	# Force a bait-fish school so the birds rule is exercised.
	if not any_birds:
		var forced := FishPond.new()
		forced.setup(_db, {"bands": ["shallow"], "fish_count": 40, "max_depth": 2.0, "season": "summer"}, rng)
		for clue in forced.clue_points():
			any_birds = any_birds or bool(clue["birds"])
	_assert(any_birds, "sardine / mackerel schools draw birds")
	var flocks := 0
	for clue in clues:
		flocks += 1 if bool(clue["birds"]) else 0
	_assert(flocks <= FishPond.MAX_BIRD_FLOCKS, "at most %d bird flocks at once (%d)" % [FishPond.MAX_BIRD_FLOCKS, flocks])

	# Sonar sees fish on the beam, not beside or behind it.
	var origin := Vector3(0, 2, 0)
	var on := pond.agents[0]
	on.pos = Vector3(0.5, -3.0, 9.0)
	var off := pond.agents[1]
	off.pos = Vector3(8.0, -1.0, 9.0)
	var behind := pond.agents[2]
	behind.pos = Vector3(0.0, -1.0, -4.0)
	var contacts := pond.sonar_contacts(origin, Vector3(0, 0, 1), 18.0, 3.0)
	var found_on := false
	for ct in contacts:
		if is_equal_approx(float(ct["dist"]), 9.0) and is_equal_approx(float(ct["depth"]), 3.0):
			found_on = true
		_assert(absf(float(ct["dist"])) <= 18.0, "sonar contact inside range")
	_assert(found_on, "sonar shows the fish on the beam at its distance and depth")
	for ct in contacts:
		_assert(not (is_equal_approx(float(ct["dist"]), 9.0) and is_equal_approx(float(ct["depth"]), 1.0)), "sonar ignores fish off the beam")
	_assert(contacts.size() < 2 or float(contacts[0]["dist"]) <= float(contacts[1]["dist"]), "contacts sorted near to far")
	var ct0 := {"species_name": "Cod", "weight_kg": 3.4}
	_assert(FishPond.sonar_label(ct0, 1)["icon"] == "" and FishPond.sonar_label(ct0, 1)["size"] == "", "tier 1 sonar: arcs only")
	_assert(FishPond.sonar_label(ct0, 2)["icon"] == "C" and FishPond.sonar_label(ct0, 2)["size"] == "", "tier 2 sonar: species icon")
	_assert(FishPond.sonar_label(ct0, 3)["size"] == "3.4 kg", "tier 3 sonar: sizes")


## #23: a shallow school throws a jumping fish, tied to its real position.
func _check_jump_clue() -> void:
	var c := FishingController.new()
	root.add_child(c)
	c.set_process(false)
	c.start({"mode": "pier", "seed": 5, "season": "summer"})
	var view := FishingView.new()
	root.add_child(view)
	view.set_process(false)
	view.setup(c, {"angler_pos": Vector3(4.2, 0.8, 6.6), "platform": "pier"})
	view._next_jump = 0.0
	view._update_ripples(1.0 / 60.0)
	_assert(view._jump_fish.visible, "a shallow school throws a jumping fish now and then")
	var near := false
	for clue in c.pond.clue_points():
		if not bool(clue["ripples"]):
			continue
		var p: Vector3 = clue["pos"]
		if Vector2(view._jump_from.x - p.x, view._jump_from.z - p.z).length() <= 1.0:
			near = true
	_assert(near, "the jumper starts on a live shallow school")
	view._jump_t = 0.5
	view._update_ripples(0.0)
	_assert(view._jump_fish.position.y > 0.5, "the jump arcs above the surface")
	view.queue_free()
	c.queue_free()
	await process_frame


func _check_controller_loop() -> void:
	var c := FishingController.new()
	root.add_child(c)
	c.set_process(false)
	var obs := {"landed": [], "completed": null, "states": []}
	c.fish_landed.connect(func(e: Dictionary) -> void: (obs["landed"] as Array).append(e))
	c.session_completed.connect(func(r: CatchResult) -> void: obs["completed"] = r)
	c.start({"mode": "pier", "seed": 11, "season": "summer", "wind": Vector2(0.5, 0.0)})
	_assert(c.state == FishingController.State.ARRIVE, "session starts in Arrive")
	_assert(c.bands == ["shallow"], "pier fishes the shallow band only")
	_assert(c.sonar_tier == 0 and c.sonar_contacts().is_empty(), "no sonar on the pier")
	for i in 30:
		c.tick(1.0 / 30.0)
	_assert(c.state == FishingController.State.READ, "Arrive -> Read")

	# Aim at a fish, charge to the sweet spot, release.
	var fish := c.pond.agents[0]
	c.set_aim_target(fish.pos + Vector3(1.5, 0, 0))
	c.primary_pressed()
	_assert(c.charging, "press starts charging")
	var guard := 0
	while c.power < c.sweet_power() - 0.02 and guard < 200:
		c.tick(1.0 / 60.0)
		guard += 1
	c.primary_released()
	_assert(c.state == FishingController.State.CAST, "release casts")
	_assert(c.result.bait_used == 1, "a cast uses bait")
	for i in 90:
		c.tick(1.0 / 30.0)
		if c.state != FishingController.State.CAST:
			break
	_assert(c.state == FishingController.State.RETRIEVE, "lure lands and Retrieve starts")
	_assert(c.lure.pos.distance_to(c.predicted_landing()) < 1.2, "lure landed near the reticle")

	# Force a fish onto the lure to test the strike window.
	var biter: FishAgent = null
	for a in c.pond.agents:
		if a.state != FishAgent.State.FLEE:
			biter = a
			break
	biter.pos = c.lure.pos + Vector3(0.2, 0, 0)
	biter.interest = 1.0
	biter.set_state(FishAgent.State.FOLLOW)
	c.lure.pos.y = -biter.home_depth
	var saw_nibble := false
	for i in 120:
		c.tick(1.0 / 30.0)
		if c.biter != null and c.biter.state == FishAgent.State.NIBBLE:
			saw_nibble = true
		if c.state == FishingController.State.STRIKE:
			break
	_assert(saw_nibble, "a nibble comes before the bite")
	_assert(c.state == FishingController.State.STRIKE, "bite opens the strike window")
	c.tick(0.1)
	c.primary_pressed()
	c.primary_released()
	_assert(c.state == FishingController.State.FIGHT, "strike in the window hooks the fish")
	_assert(c.result.strike_log.size() == 1 and c.result.strike_log[0] > 0.0, "strike timing is logged")

	# Fight it out with the decent policy, then land.
	var steps := 0
	while c.state == FishingController.State.FIGHT and steps < 4000:
		var f := c.fight
		c.reel_held = f.tension < (f.safe_band.x + f.safe_band.y) * 0.5
		c.tick(1.0 / 30.0)
		steps += 1
	_assert(c.state == FishingController.State.RESULT, "fish landed and the result card shows (state %d)" % c.state)
	_assert((obs["landed"] as Array).size() == 1, "fish_landed fired once")
	if (obs["landed"] as Array).size() == 1:
		var e: Dictionary = obs["landed"][0]
		_assert(bool(e["hand_caught"]) and float(e["handling"]) >= 0.0, "landed entry is hand-caught with handling")
		_assert(bool(e["is_first"]), "first of a species is flagged")
		_assert(str(e["lure_id"]) == c.lure.id(), "landed entry records the lure")
	# The card holds for 3 s, so a leftover fight click cannot close it, and the day waits.
	var day_left := c.remaining
	for i in 29:
		c.tick(0.1)
		c.primary_pressed()
	_assert(c.state == FishingController.State.RESULT and c.result_hold_left() > 0.0, "clicks do not close the catch card in its first 3 s")
	_assert(is_equal_approx(c.remaining, day_left), "the day waits while the card is locked")
	c.tick(0.15)
	c.primary_pressed()
	_assert(c.state == FishingController.State.READ, "after 3 s a click closes the card")

	# Lure switching only between casts.
	_assert(c.cycle_lure(1), "lure can change in Read")

	# Strike too early: pressing during a nibble loses the fish.
	c.primary_pressed()
	c.power = 0.5
	c.primary_released()
	for i in 90:
		c.tick(1.0 / 30.0)
		if c.state != FishingController.State.CAST:
			break
	var nib: FishAgent = null
	for a in c.pond.agents:
		if a.state == FishAgent.State.WANDER:
			nib = a
			break
	if nib != null and c.state == FishingController.State.RETRIEVE:
		nib.set_state(FishAgent.State.NIBBLE)
		nib.nibble_time = 5.0
		c.biter = nib
		var logged := c.result.strike_log.size()
		c.primary_pressed()
		_assert(c.biter == null and c.result.strike_log.size() == logged + 1, "strike during a nibble is too early")
		c.primary_released()

	# Auto-fish the rest ends the day with net-caught fish only.
	c.auto_fish_rest()
	var done: CatchResult = obs["completed"]
	_assert(done != null and done.auto_fished, "auto-fish completes the session")
	if done != null:
		for e in done.catches:
			if not bool(e["hand_caught"]):
				var auto_sp := _db.get_by_id(str(e["species_id"]))
				_assert(not bool(auto_sp.get("hand_only", false)), "auto-fish never catches hand-only fish (%s)" % str(e["species_id"]))
	_assert(c.state == FishingController.State.SUMMARY, "summary after auto-fish")

	# Day clock: a festival day ends by itself.
	var fest := FishingController.new()
	root.add_child(fest)
	fest.set_process(false)
	fest.start({"mode": "festival", "seed": 3})
	_assert(is_equal_approx(fest.duration, 60.0), "festival day is 60 s")
	var boat := FishingController.new()
	root.add_child(boat)
	boat.set_process(false)
	boat.start({"mode": "boat", "seed": 4})
	_assert(boat.sonar_tier == 1, "the boat has a tier-1 sonar")
	var sf := boat.pond.agents[0]
	boat.set_aim_target(Vector3(sf.pos.x, 0.0, sf.pos.z))
	var seen := false
	for ct in boat.sonar_contacts():
		seen = seen or absf(float(ct["depth"]) - (-sf.pos.y)) < 0.01
	_assert(seen, "aiming at a fish puts it on the sonar")
	boat.queue_free()
	for i in 70 * 10:
		fest.tick(0.1)
		if fest.state == FishingController.State.SUMMARY:
			break
	_assert(fest.state == FishingController.State.SUMMARY, "clock runs out -> summary")
	c.queue_free()
	fest.queue_free()
	await process_frame


## #28: an owner-skippered trip is one hand-fishing session per sea day.
func _check_owner_trip() -> void:
	var sim := HarborSim.new(21)
	sim.company.money = 1000.0
	sim.hire_staff("tomas_reed")
	var plan := sim.plan_trip("outer_shelf", "", SimFleet.OWNER, {}, ["tomas_reed"])
	_assert(bool(plan.get("ok", false)), "owner can skipper a trip with a deckhand (%s)" % str(plan.get("reason", "")))
	_assert(not sim.needs_owner_sea_day(), "no session during provisioning")
	sim.tick_day() # provision -> at sea
	_assert(sim.needs_owner_sea_day(), "first sea day waits for the owner")
	var info := sim.owner_sea_day_info()
	_assert(int(info["day"]) == 1 and int(info["total_days"]) == 3, "sea day 1/3 (%s)" % str(info))
	_assert(info["bands"] == ["shallow", "mid"] and int(info["deckhands"]) == 1, "ground bands and deckhand count reach the session")

	# Day 1: fished by hand. The fish stay in the hold.
	var day1 := CatchResult.new()
	day1.location = "outer_shelf"
	day1.add_hand_catch(_db.get_by_id("cod"), {"weight_kg": 5.1, "handling": 0.9})
	day1.add_hand_catch(_db.get_by_id("mackerel"), {"weight_kg": 0.6, "handling": 0.5})
	day1.lost_fish = 1
	_assert(sim.record_owner_sea_day(day1), "the sea-day session is recorded")
	_assert(not sim.needs_owner_sea_day(), "today is done")
	_assert(not sim.record_owner_sea_day(day1), "a second session the same day is refused")
	_assert(sim.cold_store.is_empty(), "hand catches stay aboard until landing")
	sim.tick_day()
	_assert(sim.needs_owner_sea_day() and int(sim.owner_sea_day_info()["day"]) == 2, "day 2 waits for the owner")

	# Day 2: handed to the lines. Day 3: never answered, the clock auto-fishes it.
	_assert(sim.auto_owner_sea_day(), "auto sea day")
	sim.tick_day()
	_assert(int(sim.owner_sea_day_info()["day"]) == 3, "day 3")
	var held_before := (sim.active_trip["sea_catches"] as Array).size()
	sim.tick_day() # unanswered last day: auto-fished, then the boat lands
	_assert(sim.active_trip.is_empty(), "the boat lands after the last sea day")
	_assert(not sim.crew.is_busy("tomas_reed"), "the deckhand is back ashore")
	_assert(held_before >= 3, "auto days add fish to the hold (%d)" % held_before)
	var hand_a := 0
	var net := 0
	var total := 0
	for crate in sim.cold_store:
		total += int(crate["qty"])
		if bool(crate.get("hand_caught", false)) and str(crate["species_id"]) == "cod" and str(crate["grade"]) == "A":
			hand_a += int(crate["qty"])
		if not bool(crate.get("hand_caught", true)):
			net += int(crate["qty"])
	_assert(hand_a == 1, "the hand-fought cod lands as a hand-caught A crate")
	_assert(net > 0, "the auto days and the deckhand's net land as net-caught fish")
	_assert(total > held_before, "the deckhand's net adds to the haul (%d vs %d held)" % [total, held_before])
	_assert(sim.inventory.get_record_weight("cod") >= 5.1, "the sea-day cod sets the record when landed")

	# Save/load mid-trip keeps the hold.
	var sim2 := HarborSim.new(22)
	sim2.company.money = 1000.0
	sim2.plan_trip("harbor_shallows", "", SimFleet.OWNER, {}, [])
	sim2.tick_day()
	sim2.record_owner_sea_day(day1)
	var sim3 := HarborSim.new(23)
	sim3.from_dict(sim2.to_dict())
	_assert((sim3.active_trip.get("sea_catches", []) as Array).size() == 2 and not sim3.needs_owner_sea_day(),
		"the hold and today's flag survive save/load")

	# Crew-skippered trips are unchanged: no sea-day prompt.
	var sim4 := HarborSim.new(24)
	sim4.company.money = 1000.0
	sim4.hire_staff("mira_solis")
	sim4.plan_trip("harbor_shallows", "", "crew")
	sim4.tick_day()
	_assert(not sim4.needs_owner_sea_day(), "crew trips never ask the owner")

	# Deckhands lift fish aboard from farther out (capped).
	var c := FishingController.new()
	_assert(is_equal_approx(c.land_distance(5.0), FishFight.LAND_DISTANCE), "alone, a fish must come all the way in")
	c.net_helpers = 2
	_assert(is_equal_approx(c.land_distance(5.0), FishFight.LAND_DISTANCE + 1.0), "two deckhands reach a metre farther")
	c.net_helpers = 9
	_assert(is_equal_approx(c.land_distance(5.0), FishFight.LAND_DISTANCE + 1.5), "helpers cap at 1.5 m")
	c.free()


## #28 in the harbor scene: the day clock stops for an unfished sea day,
## "Fish it" opens a boat session on that ground, and finishing it ends the day.
func _check_sea_day_prompt() -> void:
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	var sim: HarborSim = scene.sim
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.company.money = 1000.0
	_assert(bool(sim.plan_trip("outer_shelf", "", SimFleet.OWNER, {}, []).get("ok", false)), "owner trip launches from the harbor")
	sim.tick_day()
	var date := sim.get_date_string()
	hud.advance_day()
	_assert(sim.get_date_string() == date, "the clock waits for an unfished sea day")
	var fish_it := _find_button(hud, "Fish it")
	_assert(fish_it != null and fish_it.is_visible_in_tree(), "the sea-day prompt offers Fish it")
	await process_frame
	_assert(fish_it != null and fish_it.has_focus(), "the modal's first button takes keyboard focus (#29)")
	if fish_it == null:
		scene.queue_free()
		return
	fish_it.pressed.emit()
	await root.get_node("SceneRouter").transition_finished
	var fishing: Fishing3D = scene.get_node("HarborWorld/Fishing3D") as Fishing3D
	var c := fishing.controller
	_assert(c.title.contains("sea day 1/3"), "the session is titled with the sea day (%s)" % c.title)
	_assert(c.bands == ["shallow", "mid"] and c.location == "outer_shelf", "the session fishes the trip's ground")
	_assert(c.sonar_tier == 1, "the boat's sonar is on")
	c.auto_fish_rest()
	_assert(int(sim.owner_sea_day_info().get("day", 0)) == 2, "finishing the session ends the sea day")
	_assert(sim.cold_store.is_empty(), "the session's fish stay in the hold")
	var again := _find_button(fishing.hud, "Next sea day (2/3) (Space)")
	_assert(again != null and again.visible, "the summary offers the next sea day")

	# #29 keyboard: Space on the summary goes on (after a short guard), Q auto-fishes,
	# Esc on the summary goes back to the harbor.
	_key(KEY_SPACE)
	_assert(c.state == FishingController.State.SUMMARY, "a Space press right as the summary opens is ignored")
	await _until_summary_listens(fishing)
	_key(KEY_SPACE)
	_assert(c.state == FishingController.State.ARRIVE and c.title.contains("sea day 2/3"), "Space starts the next sea day (%s)" % c.title)
	_key(KEY_Q)
	_assert(c.state == FishingController.State.SUMMARY, "Q auto-fishes the rest of the day")
	_assert(int(sim.owner_sea_day_info().get("day", 0)) == 3, "the auto-fished day ended too")
	await _until_summary_listens(fishing)
	_key(KEY_ESCAPE)
	await root.get_node("SceneRouter").transition_finished
	_assert(scene.camera_rig.mode == DioramaCamera.ViewMode.DIORAMA, "Esc on the summary returns to the harbor")
	scene.queue_free()
	await process_frame


## The guard runs on the real clock and a timer on frame time, so wait for the guard itself.
func _until_summary_listens(fishing: Fishing3D) -> void:
	for i in 600:
		if fishing.hud.summary_accepts_keys():
			return
		await create_timer(0.02).timeout


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		root.push_input(ev)


func _find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text == text:
		return node as Button
	for ch in node.get_children():
		var b := _find_button(ch, text)
		if b != null:
			return b
	return null


const TEST_LOG := "user://test_m8/fishing_log.jsonl"


## #31/#23: the local play log and the gate numbers it feeds.
func _check_play_log() -> void:
	var days: Array[Dictionary] = [
		{"casts": ["birds", "none"], "catch_times": [40.0, 100.0], "played_s": 120.0},
		{"casts": ["none"], "catch_times": [10.0, 50.0, 130.0, 170.0], "played_s": 200.0},
	]
	var s := FishingPlayLog.summarize(days)
	_assert(is_equal_approx(float(s["first_catch_s"]), 40.0), "time to first catch")
	_assert(int(s["landed_in_window"]) == 6, "fish in the first 5 min count across days (%d)" % int(s["landed_in_window"]))
	_assert(is_equal_approx(float(s["first_cast_clue_share"]), 0.5), "first cast at a clue: 1 of 2 days")
	_assert(is_equal_approx(float(s["clue_cast_share"]), 0.33), "casts at a clue: 1 of 3")

	var c := FishingController.new()
	root.add_child(c)
	c.set_process(false)
	c.start({"mode": "boat", "seed": 4, "season": "summer"})
	var birds := c.pond.clue_points().filter(func(cl: Dictionary) -> bool: return bool(cl["birds"]))
	if not birds.is_empty():
		_assert(FishingPlayLog.clue_at(birds[0]["pos"], c.pond) == "birds", "a cast on a bird flock counts as birds")
	_assert(FishingPlayLog.clue_at(Vector3(500, 0, 500), c.pond) == "none", "open water is no clue")
	c.queue_free()

	DirAccess.remove_absolute(TEST_LOG)
	_assert(FishingPlayLog.append({"casts": ["shadow"]}, TEST_LOG) and FishingPlayLog.append({"casts": []}, TEST_LOG), "log lines append")
	_assert(FishingPlayLog.read(TEST_LOG).size() == 2, "log reads back line by line")
	DirAccess.remove_absolute(TEST_LOG)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("M8 ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M8_FISHING_OK: all checks passed")
		quit(0)
	else:
		printerr("M8_FISHING_FAILED: %d failure(s)" % _failures.size())
		for f in _failures:
			printerr(" - " + f)
		quit(1)

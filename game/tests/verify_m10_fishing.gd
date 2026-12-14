extends SceneTree
## Headless M10 hand-fishing checks: gear changes the fight, lures wear and are
## lost, bait is consumed, every perk has a real effect, and boat parts reach
## the fishing session.
## Run: godot --headless --path game -s res://tests/verify_m10_fishing.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0
var _db: SpeciesDB


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_db = SpeciesDB.new()
	_check_gear_fight()
	_check_lure_roster()
	_check_tackle_session()
	_check_bait()
	_check_perks()
	_check_perk_behaviour()
	await _check_harbor_config()
	_finish()


func _check_gear_fight() -> void:
	# Cast range reaches the rod.
	var c := _controller({"mode": "pier", "seed": 1, "gear": {"cast_range": 22.0}})
	_assert(is_equal_approx(c.max_range(), 22.0), "the rod sets the cast range")
	c.set_aim_target(Vector3(c.origin.x, 0.0, c.origin.z + 60.0))
	_assert(is_equal_approx(c.aim_distance(), 22.0), "aim clamps at the rod's range")
	c.queue_free()

	# Rod aim steadiness strips wind drift.
	var windy := _controller({"mode": "pier", "seed": 2, "wind": Vector2(2.0, 0.0), "gear": {"aim_steady": 0.0}})
	var steady := _controller({"mode": "pier", "seed": 2, "wind": Vector2(2.0, 0.0), "gear": {"aim_steady": 0.5}})
	var target := Vector3(windy.origin.x + 3.0, 0.0, windy.origin.z + 10.0)
	windy.set_aim_target(target)
	steady.set_aim_target(target)
	var drift_windy := windy.predicted_landing(0.7).distance_to(target)
	var drift_steady := steady.predicted_landing(0.7).distance_to(target)
	_assert(drift_steady < drift_windy * 0.7, "aim steadiness cuts wind drift (%.2f -> %.2f)" % [drift_windy, drift_steady])
	windy.queue_free()
	steady.queue_free()

	# Band bonus widens the safe band in the real fight setup.
	var base_band := FishFight.new()
	base_band.setup(_db.get_by_id("cod"), 3.4, 12.0)
	var bonus_band := FishFight.new()
	bonus_band.setup(_db.get_by_id("cod"), 3.4, 12.0, {"band_bonus": 0.2})
	_assert(bonus_band.safe_band.y - bonus_band.safe_band.x > (base_band.safe_band.y - base_band.safe_band.x) * 1.15, "the rod band bonus widens the fight band")

	# A stronger line lowers tension at the same pull.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var mono := FishFight.new()
	mono.setup(_db.get_by_id("cod"), 3.4, 12.0, {"line_strength": 1.0})
	var braid := FishFight.new()
	braid.setup(_db.get_by_id("cod"), 3.4, 12.0, {"line_strength": 1.6})
	mono.step(0.1, rng)
	rng.seed = 4
	braid.step(0.1, rng)
	_assert(braid.tension < mono.tension, "a stronger line runs at lower tension (%.2f < %.2f)" % [braid.tension, mono.tension])

	# A better drag holds more pull before it slips.
	var light_drag := FishFight.new()
	light_drag.setup(_db.get_by_id("cod"), 3.4, 12.0, {"drag": 1.0})
	var big_drag := FishFight.new()
	big_drag.setup(_db.get_by_id("cod"), 3.4, 12.0, {"drag": 1.3})
	_assert(big_drag.drag_hold() > light_drag.drag_hold(), "a big-game drag holds more pull")

	# Reel speed pulls line in faster.
	var slow := FishFight.new()
	slow.setup(_db.get_by_id("cod"), 3.4, 12.0, {"reel_speed": 1.2})
	var fast := FishFight.new()
	fast.setup(_db.get_by_id("cod"), 3.4, 12.0, {"reel_speed": 2.6})
	for f in [slow, fast]:
		f.pull = 0.0
		f.tension = 0.3
		f.reeling = true
	for i in 30:
		slow.direction = FishFight.Dir.AWAY
		slow._dir_t = 99.0
		fast.direction = FishFight.Dir.AWAY
		fast._dir_t = 99.0
		slow.step(1.0 / 30.0, rng)
		fast.step(1.0 / 30.0, rng)
	_assert(fast.line_out < slow.line_out, "a faster reel brings line in sooner (%.2f < %.2f)" % [fast.line_out, slow.line_out])

	# Line capacity: a spooled fish snaps the old reel, not the big-game one.
	var small := FishFight.new()
	small.setup(_db.get_by_id("cod"), 3.4, 12.0, {"capacity": 5.0})
	small.line_out = 6.0
	small.step(0.1, rng)
	var big := FishFight.new()
	big.setup(_db.get_by_id("cod"), 3.4, 12.0, {"capacity": 100.0})
	big.line_out = 6.0
	big.step(0.1, rng)
	_assert(small.outcome == "snap" and big.outcome == "", "capacity decides a spooling snap")

	# Stealth lowers splash spooking.
	var rng_noisy := RandomNumberGenerator.new()
	rng_noisy.seed = 8
	var rng_quiet := RandomNumberGenerator.new()
	rng_quiet.seed = 8
	var noisy := FishPond.new()
	noisy.setup(_db, {"bands": ["shallow"], "fish_count": 30, "max_depth": 2.0, "season": "summer", "stealth": 0.0}, rng_noisy)
	var quiet := FishPond.new()
	quiet.setup(_db, {"bands": ["shallow"], "fish_count": 30, "max_depth": 2.0, "season": "summer", "stealth": 0.7}, rng_quiet)
	var at := noisy.agents[0].pos
	var fled_noisy := noisy.splash(at, 1.0)
	var fled_quiet := quiet.splash(at, 1.0)
	_assert(fled_quiet < fled_noisy, "a fluoro leader spooks fewer fish (%d < %d)" % [fled_quiet, fled_noisy])


func _check_lure_roster() -> void:
	var lures := FishingLure.load_all()
	var ids: Array[String] = []
	var names := {}
	for lure in lures:
		ids.append(str(lure.get("id", "")))
		names[str(lure.get("id", ""))] = str(lure.get("name", ""))
	_assert(lures.size() == 7, "the lure roster is exactly seven (%d)" % lures.size())
	for id: String in ["spoon", "jig", "shad", "popper", "squid_jig", "deep_jig", "bait"]:
		_assert(ids.has(id), "the roster carries %s" % id)
	_assert(not ids.has("bait_rig"), "bait_rig is retired")
	_assert(str(names.get("deep_jig", "")) == "Deep rig", "deep_jig displays Deep rig")
	_assert(str(names.get("bait", "")) == "Live/cut bait", "bait displays Live/cut bait")

	var mackerel := _db.get_by_id("mackerel")
	var a := FishAgent.new(mackerel, 1.0)
	var plain := a.interest_rate("bait", "pause", "shallow", 0.0, "")
	var cut := a.interest_rate("bait", "pause", "shallow", 0.0, "cut")
	var live := a.interest_rate("bait", "pause", "shallow", 0.0, "live")
	_assert(live > cut and cut > plain, "live bait out-fishes cut bait and bare bait (%.2f > %.2f > %.2f)" % [live, cut, plain])
	# Species that already like bait must still get the quality bonus.
	var cod := FishAgent.new(_db.get_by_id("cod"), 1.0)
	var cod_cut := cod.interest_rate("bait", "pause", "mid", 0.0, "cut")
	var cod_live := cod.interest_rate("bait", "pause", "mid", 0.0, "live")
	_assert(cod_live > cod_cut, "cod that likes bait still prefers live bait (%.2f > %.2f)" % [cod_live, cod_cut])
	var bait_deep := a.interest_rate("bait", "pause", "deep", 0.0, "live")
	var spoon_deep := a.interest_rate("spoon", "pause", "deep", 0.0, "")
	_assert(bait_deep > spoon_deep, "bait draws fish outside its depth band better than a lure (%.2f > %.2f)" % [bait_deep, spoon_deep])
	var worn := a.interest_rate("spoon", "steady", "shallow", 0.8, "")
	var fresh := a.interest_rate("spoon", "steady", "shallow", 0.0, "")
	_assert(worn < fresh, "a worn lure draws fewer bites")


func _check_tackle_session() -> void:
	var sim := HarborSim.new(2001)
	sim.company.money = 500.0
	var c := _controller({
		"mode": "pier", "seed": 3,
		"tackle": {"stock": {"spoon": 2, "jig": 1}, "wear": {}, "bait_cut": 0, "bait_live": 0},
		"lures": FishingLure.load_all(),
	})
	var ids := _lure_ids(c)
	_assert(ids.has("spoon") and ids.has("jig"), "stocked lures are selectable")
	_assert(not ids.has("bait"), "bait is hidden with an empty bucket")
	_assert(not ids.has("shad"), "a lure with zero stock is not selectable")
	c.primary_pressed()
	c.power = 0.5
	c.primary_released()
	_assert(int(c.result.lure_uses.get("spoon", 0)) == 1, "a cast records its lure for wear")
	c._lose_lure("snap")
	_assert(c.result.lures_lost == 1 and c.result.lost_lure_ids.has("spoon"), "a snap loses the lure")
	_assert(c.lure_count("spoon") == 1, "the lost lure leaves the box mid-session")
	c._lose_lure("fouled")
	_assert(c.lure_count("spoon") == 0, "a second loss empties the spoon box")
	c._ensure_lure_available()
	_assert(c.lure.id() == "jig", "the session falls back to the next stocked lure")
	c._lose_lure("fouled")
	c._ensure_lure_available()
	_assert(c.lure.id() == "spoon" and c.available_lures().is_empty(), "an empty box falls back to the bare spoon")
	_assert(c.result.summary_text().contains("lure"), "the summary mentions the lost lures (%s)" % c.result.summary_text())

	# Applying the session moves wear and loss into the sim box.
	var before := int(sim.tackle.stock.get("jig", 0))
	sim.tackle.wear["jig"] = 0.4
	c.result.lure_uses = {"jig": 2}
	c.result.lost_lure_ids = ["jig"]
	c.result.lures_lost = 1
	sim.tackle.apply_session(c.result)
	_assert(int(sim.tackle.stock.get("jig", 0)) == before - 1, "session loss reaches SimTackle")
	_assert(float(sim.tackle.wear.get("jig", 0.0)) > 0.4, "a lost lure does not repair the remaining stack")
	c.queue_free()


func _check_bait() -> void:
	var sim := HarborSim.new(2010)
	sim.company.money = 500.0
	sim.tackle.bait_cut = 2
	sim.tackle.bait_live = 1
	var c := _controller({
		"mode": "pier", "seed": 4,
		"tackle": {"stock": sim.tackle.stock.duplicate(), "wear": sim.tackle.wear.duplicate(), "bait_cut": 2, "bait_live": 1},
		"lures": FishingLure.load_all(),
	})
	var ids := _lure_ids(c)
	var bait_index := ids.find("bait")
	_assert(bait_index >= 0, "bait is selectable with live bait in the bucket")
	_assert(c.select_lure(bait_index), "the bait lure selects")
	_assert(c.bait_quality() == "live", "live bait is chosen first")
	c.primary_pressed()
	c.power = 0.4
	c.primary_released()
	_assert(int(c.result.lure_uses.get("bait", 0)) == 1, "a bait cast is recorded")
	_assert(c.bait_live == 0 and c.bait_cut == 2, "a live-bait cast eats live bait")
	_assert(c.result.bait_kind == "live" and c.result.bait_used_live == 1, "the session remembers live bait")
	c.queue_free()

	# A session consumes bait in SimTackle too.
	var res := CatchResult.new()
	res.lure_uses = {"bait": 2}
	res.bait_kind = "cut"
	sim.tackle.apply_session(res)
	_assert(sim.tackle.bait_cut == 0, "cut bait is consumed by the session")


func _check_perks() -> void:
	var base := SimAngler.BASE_EFFECTS
	var probe := SimAngler.new()
	probe.load_data()
	for perk in probe.perks:
		var id := str(perk.get("id", ""))
		var sim := HarborSim.new(2100)
		sim.company.owner_xp = 6080
		_buy_chain(sim, id)
		var fx := sim.angler.effects()
		var raw: Dictionary = perk.get("effects", {})
		for key: Variant in raw.keys():
			var k := str(key)
			var value: Variant = raw[key]
			if typeof(base[k]) == TYPE_BOOL:
				_assert(bool(fx[k]) == true, "%s sets %s" % [id, k])
			else:
				_assert(float(fx[k]) >= float(base[k]) + float(value) - 0.0001, "%s adds %.2f to %s" % [id, float(value), k])


func _check_perk_behaviour() -> void:
	# Strike window: the same bite stays open longer.
	var normal := _bite_controller({})
	var perk := _bite_controller({"strike_window": 2.0})
	var normal_window := normal.biter.bite_window if normal.biter != null else 0.0
	var perk_window := perk.biter.bite_window if perk.biter != null else 0.0
	_assert(perk_window > normal_window * 1.5, "Finesse keeps the strike window open longer (%.2f -> %.2f)" % [normal_window, perk_window])
	normal.queue_free()
	perk.queue_free()

	# Perfect Hook starts the fish at 70% stamina.
	var hook := _bite_controller({"perfect_hook": 1.0})
	hook.primary_pressed()
	_assert(hook.state == FishingController.State.FIGHT, "the perfect-hook strike connects")
	_assert(is_equal_approx(hook.fight.stamina, 0.7), "Perfect Hook starts the fish at 70% stamina")
	hook.queue_free()

	# Finesse band perks widen the real fight's safe band.
	var band_plain := _bite_controller({})
	var band_perk := _bite_controller({"band_bonus": 0.24})
	band_plain.primary_pressed()
	band_perk.primary_pressed()
	_assert(band_plain.state == FishingController.State.FIGHT and band_perk.state == FishingController.State.FIGHT, "both band test strikes connect")
	var plain_width := band_plain.fight.safe_band.y - band_plain.fight.safe_band.x
	var perk_width := band_perk.fight.safe_band.y - band_perk.fight.safe_band.x
	_assert(perk_width > plain_width * 1.15, "Finesse band perks widen the fight band (%.3f -> %.3f)" % [plain_width, perk_width])
	band_plain.queue_free()
	band_perk.queue_free()

	# Reel speed multiplies the reel.
	var reel := _controller({"mode": "pier", "seed": 5, "gear": {"reel_speed": 2.0}, "perks": {"reel_speed": 1.16}})
	_assert(is_equal_approx(reel.lure.reel_speed, 2.32), "Strength multiplies the reel speed")
	reel.queue_free()

	# Heavy-fish drain.
	var rng := RandomNumberGenerator.new()
	var plain := FishFight.new()
	plain.setup(_db.get_by_id("wolffish"), 5.5, 12.0)
	var strong := FishFight.new()
	strong.setup(_db.get_by_id("wolffish"), 5.5, 12.0, {"heavy_drain": 1.3})
	for i in 120:
		for f in [plain, strong]:
			f.direction = FishFight.Dir.AWAY
			f._dir_t = 99.0
			f.reeling = true
			f.step(1.0 / 30.0, rng)
	_assert(strong.stamina < plain.stamina, "Heavy Hauler tires a heavy fish faster")

	# Landing window.
	var land := _controller({"mode": "pier", "seed": 6, "perks": {"land_window": 1.3}})
	land.land_kind = "gaff"
	var land_base := _controller({"mode": "pier", "seed": 6})
	land_base.land_kind = "gaff"
	_assert(land.land_window() > land_base.land_window() * 1.25, "Sure Gaff widens the landing window")
	land.queue_free()
	land_base.queue_free()

	# Notice radius.
	var near := FishAgent.new(_db.get_by_id("mackerel"), 1.0)
	near.pos = Vector3(0.0, -1.0, 4.0)
	near.home_depth = 1.0
	var far := FishAgent.new(_db.get_by_id("mackerel"), 1.0)
	far.pos = Vector3(0.0, -1.0, 4.0)
	far.home_depth = 1.0
	far.notice_radius_mult = 1.3
	var lure := {"active": true, "pos": Vector3(0.0, -1.0, 8.0), "id": "spoon", "style": "steady", "band": "shallow"}
	near.update(0.1, lure, true, rng)
	far.update(0.1, lure, true, rng)
	_assert(near.state == FishAgent.State.WANDER and far.state == FishAgent.State.NOTICE, "Far Sight notices the lure from farther away")

	# Rare morph luck.
	var unlucky := RandomNumberGenerator.new()
	var lucky := RandomNumberGenerator.new()
	unlucky.seed = 77
	lucky.seed = 77
	var morphs_plain := 0
	var morphs_lucky := 0
	for i in 800:
		if CatchResult.roll_morph(unlucky, 1.0) != "normal":
			morphs_plain += 1
		if CatchResult.roll_morph(lucky, 50.0) != "normal":
			morphs_lucky += 1
	_assert(morphs_lucky > morphs_plain + 50, "rare luck finds more colour morphs (%d vs %d)" % [morphs_lucky, morphs_plain])

	# Rare spawn luck.
	var pond_plain := FishPond.new()
	pond_plain.setup(_db, {"bands": ["shallow", "mid"], "season": "summer", "ground": "outer_shelf", "rare_luck": 1.0}, rng)
	var pond_lucky := FishPond.new()
	pond_lucky.setup(_db, {"bands": ["shallow", "mid"], "season": "summer", "ground": "outer_shelf", "rare_luck": 8.0}, rng)
	var rare_plain := 0
	var rare_lucky := 0
	for i in 400:
		if SpeciesDB.rarity_of(pond_plain._pick_species()) in ["rare", "epic"]:
			rare_plain += 1
		if SpeciesDB.rarity_of(pond_lucky._pick_species()) in ["rare", "epic"]:
			rare_lucky += 1
	_assert(rare_lucky > rare_plain, "Lucky Lure spawns more rare fish (%d vs %d)" % [rare_lucky, rare_plain])

	# Legend clue.
	var legend_pond := FishPond.new()
	legend_pond.setup(_db, {"bands": ["deep"], "season": "summer", "ground": "the_deep", "legend_clue": {"species_id": "lantern_queen", "name": "Lantern Queen", "hint": "A light that isn't ours."}}, rng)
	var found_legend := false
	for clue in legend_pond.clue_points():
		if bool(clue.get("legend", false)) and str(clue.get("species_id", "")) == "lantern_queen":
			found_legend = true
	_assert(found_legend, "Legend Seeker puts a legendary clue on the water")


func _check_harbor_config() -> void:
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	var sim: HarborSim = scene.sim
	sim.company.money = 9000.0
	for slot: String in SimFleet.PART_SLOTS:
		sim.fleet.parts[slot] = 3
	sim.gear.tiers["rod"] = 3
	sim.gear.tiers["reel"] = 3
	sim.tackle.stock["popper"] = 2
	scene._fishing_mode = "boat"
	scene._is_night = true
	var cfg: Dictionary = scene.fishing_config()
	_assert(int(cfg["sonar_tier"]) == 3, "parts raise the sonar detail in the session")
	_assert(absf(float(cfg["duration"]) - 160.0) < 0.01, "the engine adds 40 s to a boat day (%.1f)" % float(cfg["duration"]))
	_assert(int(cfg["ice_box_tier"]) == 2, "the ice box raises the hand grade tier")
	_assert(is_equal_approx(float(cfg["rocking"]), 0.45), "the hull reaches the fight as less rocking")
	_assert(bool(cfg["winch"]) and (cfg["bands"] as Array).has("deep"), "the winch opens the deep band")
	_assert(bool(cfg["lights"]) and bool(cfg["night"]), "lights allow night fishing")
	_assert(bool(cfg["live_well"]), "the ice box's live well reaches a boat session")
	var c := FishingController.new()
	root.add_child(c)
	c.set_process(false)
	c.start(cfg)
	_assert(is_equal_approx(c.boat_rock, 0.45), "the controller keeps the hull rocking")
	_assert(c.sonar_tier == 3, "the controller keeps the sonar detail")
	_assert(c.live_well, "the controller keeps the live well")
	_assert(c.tackle_stock.has("popper"), "the tackle box reaches the controller")
	c.queue_free()

	# Pier sessions get none of the boat-only part bonuses.
	scene._fishing_mode = "pier"
	scene._is_night = false
	var pier: Dictionary = scene.fishing_config()
	_assert(int(pier["ice_box_tier"]) == 0, "the ice box does not grade a pier catch")
	_assert(not bool(pier["winch"]), "the winch does not open the deep band from the pier")
	_assert(is_equal_approx(float(pier["landing_bonus"]), 0.0), "the winch does not help a pier landing")
	_assert(not bool(pier["live_well"]), "the live well is a boat-only part")
	_assert(not bool(pier["lights"]), "boat lights are not on the pier")
	_assert(is_equal_approx(float(pier["rocking"]), 1.0), "the hull does not steady the pier")
	_assert(int(pier["sonar_tier"]) == 0, "the pier has no sonar")
	_assert(is_equal_approx(float(pier["duration"]), 120.0), "the engine adds no pier time")

	# The live well marks a boat catch alive; a pier catch stays iced.
	var alive_controller := _controller({"mode": "boat", "live_well": true, "seed": 5})
	alive_controller.biter = FishAgent.new(_db.get_by_id("mackerel"), 1.0)
	alive_controller.biter.length_cm = 34.0
	alive_controller.biter.morph = "normal"
	alive_controller.biter.school = {"members": 1}
	alive_controller.fight = FishFight.new()
	alive_controller.fight.setup(_db.get_by_id("mackerel"), 1.0, 5.0)
	alive_controller._land_success()
	_assert(bool(alive_controller.last_entry.get("alive", false)), "the live well marks a boat catch alive")
	alive_controller.queue_free()
	var iced_controller := _controller({"mode": "pier", "live_well": true, "seed": 5})
	iced_controller.biter = FishAgent.new(_db.get_by_id("mackerel"), 1.0)
	iced_controller.biter.length_cm = 34.0
	iced_controller.biter.morph = "normal"
	iced_controller.biter.school = {"members": 1}
	iced_controller.fight = FishFight.new()
	iced_controller.fight.setup(_db.get_by_id("mackerel"), 1.0, 5.0)
	iced_controller._land_success()
	_assert(not bool(iced_controller.last_entry.get("alive", true)), "a pier catch is never alive")
	iced_controller.queue_free()

	# HarborSpike applies the session to the box when the day ends.
	scene._fishing_mode = "pier"
	var wear_before := float(sim.tackle.wear.get("spoon", 0.0))
	var done := CatchResult.new()
	done.lure_uses = {"spoon": 1}
	scene._on_fishing_completed(done)
	_assert(float(sim.tackle.wear.get("spoon", 0.0)) > wear_before, "the harbor applies session wear to the tackle box")
	scene.queue_free()
	await process_frame


func _buy_chain(sim: HarborSim, perk_id: String) -> void:
	var perk: Dictionary = sim.angler.perks_by_id.get(perk_id, {})
	var req := str(perk.get("requires", ""))
	if req != "":
		_buy_chain(sim, req)
	sim.angler.buy_perk(perk_id)


func _controller(config: Dictionary) -> FishingController:
	var c := FishingController.new()
	root.add_child(c)
	c.set_process(false)
	c.start(config)
	c.tick(1.0)
	return c


## Drives a cast and a forced bite until the strike window opens.
func _bite_controller(perks: Dictionary) -> FishingController:
	var c := _controller({"mode": "pier", "seed": 12, "perks": perks})
	c.primary_pressed()
	c.power = 0.5
	c.primary_released()
	for i in 120:
		c.tick(1.0 / 30.0)
		if c.state == FishingController.State.RETRIEVE:
			break
	var biter: FishAgent = null
	for a in c.pond.agents:
		if a.state != FishAgent.State.FLEE:
			biter = a
			break
	if biter == null:
		return c
	biter.pos = c.lure.pos + Vector3(0.2, 0.0, 0.0)
	biter.interest = 1.0
	biter.set_state(FishAgent.State.FOLLOW)
	c.lure.pos.y = -biter.home_depth
	for i in 240:
		c.tick(1.0 / 30.0)
		if c.state == FishingController.State.STRIKE:
			break
	return c


func _lure_ids(c: FishingController) -> Array[String]:
	var out: Array[String] = []
	for lure in c.available_lures():
		out.append(str(lure.get("id", "")))
	return out


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M10 FISHING ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M10_FISHING_OK: all %d checks passed" % _checks)
		quit(0)
	else:
		printerr("M10_FISHING_FAILED: %d failure(s)" % _failures.size())
		for f in _failures:
			printerr(" - " + f)
		quit(1)

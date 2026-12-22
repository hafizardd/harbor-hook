extends SceneTree
## Headless checks for the fishing rework (PLAN §0d, PR 4): perfect casts, hot
## spots, fake nibbles, Logbook clues, species moves and their answers, last
## stands, the clean streak and its pay, multi-tap landings and the HUD callout.
## Run with: godot --headless --path game -s res://tests/verify_m19_fishing.gd

const DT := 1.0 / 60.0

var _failures: PackedStringArray = PackedStringArray()
var _db: SpeciesDB


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_db = SpeciesDB.new()
	_check_moves_data()
	_check_cast_quality()
	_check_hot_spots()
	_check_activity()
	_check_fakes_and_mood()
	_check_move_answers()
	_check_last_stand()
	_check_streak()
	_check_clean_pay()
	_check_landing_taps()
	_check_clues()
	_check_hud()
	_check_difficulty()
	_finish()


func _fight(species_id: String, weight: float = -1.0) -> FishFight:
	var sp := _db.get_by_id(species_id)
	var f := FishFight.new()
	f.setup(sp, weight if weight > 0.0 else float(sp["base_weight_kg"]), 12.0)
	return f


func _kinds(f: FishFight) -> Array[String]:
	var out: Array[String] = []
	for ev in f.events:
		out.append(str(ev["kind"]))
	return out


func _check_moves_data() -> void:
	for sp in _db.all_species():
		var moves: Array = sp.get("moves", [])
		_assert(not moves.is_empty(), "%s has a species move" % sp["id"])
		for m: Variant in moves:
			_assert(FishFight.MOVES.has(str(m)), "%s move %s is known" % [sp["id"], m])
	_assert((_db.get_by_id("harbor_king")["moves"] as Array).size() == 4, "the Harbor King knows every move")


func _check_cast_quality() -> void:
	_assert(FishingCast.quality(0.51, 0.5) == "perfect", "letting go at the marker is perfect")
	_assert(FishingCast.quality(0.6, 0.5) == "good", "a near miss is a good cast")
	_assert(FishingCast.quality(0.9, 0.5) == "poor", "a wild release is a poor cast")
	_assert(FishingCast.quality(0.55, 0.5, 1.0) == "perfect", "a steady rod widens the perfect window")
	# The same landing spot scares a fish on a poor cast and not on a perfect one.
	var fled := {}
	for quality: String in ["perfect", "poor"]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		var pond := FishPond.new()
		pond.setup(_db, {"bands": ["shallow"], "fish_count": 12, "hot_spots": 0}, rng)
		var a := pond.agents[0]
		fled[quality] = pond.splash(a.pos + Vector3(1.0, 0.0, 0.0), float(FishingCast.SPLASH[quality]))
	_assert(int(fled["perfect"]) == 0 and int(fled["poor"]) > 0, "a perfect cast lands softly, a poor one scares fish (%s)" % str(fled))


func _check_hot_spots() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var pond := FishPond.new()
	pond.setup(_db, {"bands": ["shallow"], "fish_count": 12}, rng)
	_assert(pond.hot_spots.size() == 2, "two hot spots by default")
	var before: Vector3 = pond.hot_spots[0]["pos"]
	for i in 300:
		pond.update(DT, {"active": false})
	var after: Vector3 = pond.hot_spots[0]["pos"]
	_assert(before.distance_to(after) > 0.5, "hot spots drift (%.2f m)" % before.distance_to(after))
	_assert(pond.in_hot_spot(after) and not pond.in_hot_spot(after + Vector3(100, 0, 0)), "in_hot_spot follows the patch")
	for i in 60 * 60:
		pond._move_hot_spots(DT)
		for h in pond.hot_spots:
			_assert(pond.region.grow(0.5).has_point(Vector2((h["pos"] as Vector3).x, (h["pos"] as Vector3).z)), "hot spots stay in the water")
			if not _failures.is_empty():
				return
	# Fish warm to the lure faster in one.
	var gain := {}
	for hot: bool in [false, true]:
		var a := FishAgent.new(_db.get_by_id("mackerel"), 1.0)
		a.pos = Vector3(0, -1, 12)
		a.home_depth = 1.0
		a.school = {"center": Vector3(0, 0, 12), "members": 1}
		for i in 60:
			a.update(DT, {"active": true, "pos": Vector3(0.4, -1, 12), "id": "spoon", "style": "steady", "band": "shallow",
				"appeal": FishPond.HOT_APPEAL if hot else 1.0}, true, rng)
		gain[hot] = a.interest
	_assert(float(gain[true]) > float(gain[false]) * 1.15, "fish in a hot spot bite faster (%s)" % str(gain))


func _check_activity() -> void:
	var rng := RandomNumberGenerator.new()
	var pond := FishPond.new()
	var likes := {"cod": ["rain"]}
	pond.setup(_db, {"bands": ["shallow"], "weather": "rain", "weather_likes": likes, "weather_dislikes": {"mackerel": ["rain"]}, "time_of_day": "night"}, rng)
	_assert(pond.activity_for(_db.get_by_id("cod")) > 1.0, "a fish bites better in weather it likes")
	_assert(pond.activity_for(_db.get_by_id("mackerel")) < 1.0, "and worse in weather it dislikes")
	_assert(pond.activity_for(_db.get_by_id("squid")) > 1.0, "squid feed at night")
	pond.time_of_day = "day"
	_assert(pond.activity_for(_db.get_by_id("squid")) < 1.0, "and are shy by day")


func _check_fakes_and_mood() -> void:
	_assert(FishAgent.new(_db.get_by_id("sardine")).max_fakes() == 1, "easy fish tap at most once")
	_assert(FishAgent.new(_db.get_by_id("wolffish")).max_fakes() == 3, "wary fish tap up to three times")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var a := FishAgent.new(_db.get_by_id("wolffish"), 5.0)
	a.pos = Vector3(0, -4.5, 12)
	a.set_state(FishAgent.State.NIBBLE)
	a.fakes_left = 2
	a._next_fake = FishAgent.FAKE_TIME
	a.nibble_time = 0.4 + 2.0 * FishAgent.FAKE_TIME
	var seen: Array[String] = []
	for i in 180:
		var ev := a.update(DT, {"active": true, "pos": Vector3(0, -4.5, 12)}, true, rng)
		if ev != "":
			seen.append(ev)
		if ev == "bite":
			break
	_assert(seen == ["fake", "fake", "bite"], "fake taps come before the real bite (%s)" % str(seen))
	# Mood shows whether the rhythm works.
	var m := FishAgent.new(_db.get_by_id("mackerel"), 1.0)
	m.pos = Vector3(0, -1, 12)
	m.set_state(FishAgent.State.FOLLOW)
	var lure := {"active": true, "pos": Vector3(0.5, -1, 12), "id": "spoon", "style": "steady", "band": "shallow"}
	m.update(DT, lure, true, rng)
	_assert(m.mood == 1, "the right lure and rhythm please it")
	lure["style"] = "pause"
	lure["id"] = "jig"
	m.update(DT, lure, true, rng)
	_assert(m.mood == -1, "the wrong ones bore it")


## Plays one move with the right or wrong answer and returns the fight.
func _play_move(species_id: String, move: String, right: bool) -> FishFight:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var f := _fight(species_id)
	f._surge_wait = 99.0
	f._begin_tell(move, rng)
	_assert(f.current_move() == move and f.move == "", "%s is announced before it starts" % move)
	for i in 240:
		match move:
			"jump":
				f.reeling = (not right) and f.tell == ""
			"dive":
				f.reeling = right
			"run":
				f.rod = float(-f.move_side) if right else float(f.move_side)
			"shake":
				f.rod = 0.0 if right else 0.9
		f.step(DT, rng)
		if f.move_result != "" or f.outcome != "":
			break
	return f


func _check_move_answers() -> void:
	var with := {"jump": "sea_trout", "run": "mackerel", "dive": "cod", "shake": "cod"}
	for move: String in with:
		var good := _play_move(with[move], move, true)
		_assert(good.move_result == "good" and good.moves_answered == 1, "%s: the right answer counts" % move)
		var bad := _play_move(with[move], move, false)
		_assert(bad.move_result == "bad" or bad.outcome == "thrown", "%s: the wrong answer is a miss" % move)
	var loose := _play_move("cod", "shake", false)
	_assert(is_equal_approx(loose.hook_loose, 0.5), "a missed head shake works a rare fish's hook loose")
	loose.move_result = ""
	loose.hook_loose = 1.0
	loose.step(DT, RandomNumberGenerator.new())
	_assert(loose.outcome == "thrown", "a loose hook comes out")


func _check_last_stand() -> void:
	var rng := RandomNumberGenerator.new()
	var cod := _fight("cod")
	cod.stamina = 0.29
	cod.step(DT, rng)
	_assert(cod.last_stand and cod.stamina > 0.4 and _kinds(cod).has("last_stand"), "a rare fish makes a last stand")
	cod.stamina = 0.2
	cod.step(DT, rng)
	_assert(cod.stamina < 0.21, "but only once")
	var sardine := _fight("sardine")
	sardine.stamina = 0.2
	sardine.step(DT, rng)
	_assert(not sardine.last_stand, "a sardine just gives up")


func _check_streak() -> void:
	var f := _fight("mackerel")
	f.tension = (f.safe_band.x + f.safe_band.y) * 0.5
	for i in int(FishFight.STREAK_TIME * 60.0) + 2:
		f._step_streak(DT)
	_assert(f.streak == 1, "time in the band builds the streak (%d)" % f.streak)
	f.tension = f.safe_band.y - 0.001
	for i in int(FishFight.STREAK_TIME * 30.0) + 2:
		f._step_streak(DT)
	_assert(f.streak == 2, "the gold edge builds it twice as fast (%d)" % f.streak)
	var calm := f.snap_time()
	f.streak = 5
	_assert(f.snap_time() < calm, "a long streak leaves less time before a snap")
	f._break_streak()
	_assert(f.streak == 2, "a mistake halves the streak")
	_assert(_fight("cod").snap_time() < _fight("mackerel").snap_time(), "common fish forgive more")


func _check_clean_pay() -> void:
	var sp := _db.get_by_id("cod")
	var res := CatchResult.new()
	var plain := res.add_hand_catch(sp, {"weight_kg": 3.4, "handling": 0.5})
	var clean := res.add_hand_catch(sp, {"weight_kg": 3.4, "handling": 0.5, "clean": 5})
	_assert(str(plain["grade"]) == "B" and str(clean["grade"]) == "A", "a clean fight lifts the grade a step")
	_assert(int(clean["xp"]) == int(round(float(plain["xp"]) * 1.5)), "level 5 pays half as much XP again")
	_assert(int(clean["base_price"]) == int(round(float(plain["base_price"]) * 1.2)), "and 20% more money")
	# One crate holds the average price.
	var sim := HarborSim.new(4)
	var mixed := CatchResult.new()
	var a := mixed.add_hand_catch(sp, {"weight_kg": 3.0, "handling": 0.9})
	var b := mixed.add_hand_catch(sp, {"weight_kg": 3.0, "handling": 0.9, "clean": 5})
	var crates := sim.ingest_catch_result(mixed)
	_assert(crates.size() == 1 and int(crates[0]["base_price"]) == int(round(float(int(a["base_price"]) + int(b["base_price"])) / 2.0)), "a crate carries the average price")


func _controller(config: Dictionary = {}) -> FishingController:
	var c := FishingController.new()
	root.add_child(c)
	c.set_process(false)
	var cfg := {"mode": "pier", "seed": 6, "season": "summer"}
	cfg.merge(config, true)
	c.start(cfg)
	c.tick(1.0)
	return c


func _hook(c: FishingController, species_id: String) -> void:
	var sp := _db.get_by_id(species_id)
	c.biter = FishAgent.new(sp, float(sp["base_weight_kg"]))
	c.biter.pos = Vector3(4.0, -1.0, 14.0)
	c.biter.school = {"members": 1}
	c._strike()


func _check_landing_taps() -> void:
	_assert(_fight("mackerel").land_taps() == 1 and _fight("cod").land_taps() == 2 and _fight("harbor_king").land_taps() == 3, "bigger prizes need more taps")
	var c := _controller()
	_hook(c, "cod")
	c.fight.outcome = "ready"
	c._step_fight(0.0)
	_assert(c.state == FishingController.State.LAND, "a tired cod goes to the net")
	_assert(absf(c.land_marker() - 0.5) > c.land_window(), "the marker starts outside the window, so mashing misses")
	var wide := c.land_window()
	c.land_t = PI * 0.5 / float(FishingController.LAND_SPEED[c.land_kind])
	c.primary_pressed()
	_assert(c.state == FishingController.State.LAND and c.land_taps_left() == 1 and c.land_window() < wide, "the first tap holds it; the next window is smaller")
	c.land_t = PI * 0.5 / (float(FishingController.LAND_SPEED[c.land_kind]) * (1.0 + FishingController.LAND_TAP_SPEED))
	c.primary_pressed()
	_assert(c.state == FishingController.State.RESULT, "the second tap lands it")
	c.queue_free()


func _check_clues() -> void:
	var c := _controller({"weather": "clear", "weather_likes": {"mackerel": ["clear"]}})
	var fish := FishAgent.new(_db.get_by_id("mackerel"), 1.0)
	_assert(c.match_clues(fish).is_empty(), "an uncaught fish gives no clues")
	c.discovered["mackerel"] = true
	var clues := c.match_clues(fish)
	var ids: Array[String] = []
	for cl in clues:
		ids.append(str(cl["id"]))
	_assert(ids == ["lure", "style", "depth", "weather"], "a known one shows lure, rhythm, depth and weather (%s)" % str(ids))
	_assert(bool(clues[0]["ok"]) and str(clues[0]["text"]).contains("spoon"), "the spoon matches a mackerel")
	c.queue_free()


func _check_hud() -> void:
	var c := _controller()
	var hud := FishingHUD.new()
	root.add_child(hud)
	hud.setup(c)
	_hook(c, "sea_trout")
	var rng := RandomNumberGenerator.new()
	for move: String in FishFight.MOVES:
		c.fight.tell = ""
		c.fight.move = ""
		c.fight._begin_tell(move, rng)
		c.fight.reeling = true
		c.fight.rod = 0.9 * float(c.fight.move_side)
		var info := hud.fight_callout()
		_assert(str(info["answer"]) != "" and str(info["title"]) != "", "%s has a callout" % move)
		_assert((str(info["state"]) == "good") == (move == "dive"), "%s: the callout reacts to what you do" % move)
	hud.show_result({"species_id": "cod", "grade": "A", "clean": 3})
	_assert(hud._badge_clean.visible and hud._badge_clean_lbl.text.contains("12%"), "the result card shows what the clean fight paid")
	hud.show_result({"species_id": "cod", "grade": "A"})
	_assert(not hud._badge_clean.visible, "and hides it otherwise")
	hud.queue_free()
	c.queue_free()


## Easy start, hard late: mashing the reel lands common fish and loses big ones.
func _check_difficulty() -> void:
	var landed := {"common": 0, "legendary": 0}
	for pair: Array in [["mackerel", "common"], ["herring", "common"], ["old_copperjaw", "legendary"], ["greywall", "legendary"]]:
		for trial in 8:
			var rng := RandomNumberGenerator.new()
			rng.seed = 40 + trial
			var f := _fight(str(pair[0]))
			for i in 60 * 90:
				f.reeling = not f.jumping
				f.step(DT, rng)
				if f.outcome != "":
					break
			landed[pair[1]] += 1 if f.outcome == "ready" else 0
	_assert(int(landed["common"]) >= 14, "holding the reel lands common fish (%d/16)" % int(landed["common"]))
	_assert(int(landed["legendary"]) == 0, "but never a legend (%d/16)" % int(landed["legendary"]))


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M19_FISHING_OK: all checks passed")
	else:
		for f in _failures:
			print("- " + f)
	var code := 0 if _failures.is_empty() else 1
	var app := root.get_node_or_null("App")
	if app != null:
		app.call("quit", code)
	else:
		quit(code)

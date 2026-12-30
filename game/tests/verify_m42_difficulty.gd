extends SceneTree
## Difficulty levels (#308): the numbers, prices that go back to the file, saves,
## the fight, and the two places where a player picks one.

var _failures := PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)
		push_error("FAIL: " + what)


func _run() -> void:
	_test_data()
	_test_costs()
	_test_money()
	_test_world()
	_test_saves()
	_test_fight()
	await _test_menu()
	await _test_settings()
	if _failures.is_empty():
		print("verify_m42_difficulty OK (%d checks)" % _checks)
	else:
		print("verify_m42_difficulty FAILED: ", _failures)
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _sim(level: String) -> HarborSim:
	var sim := HarborSim.new(11)
	sim.autosave_enabled = false
	sim.difficulty.begin(level)
	return sim


func _test_data() -> void:
	var levels := SimDifficulty.read_levels()
	_assert(levels.size() == 3, "Three levels")
	var easier: Array[String] = ["sale_price", "spoil_days", "reputation", "green_band"]
	for key: String in levels[0]:
		if key in ["id", "name", "line"]:
			continue
		_assert(float(levels[0][key]) == (0.0 if key == "row_pace" else 1.0), "Calm leaves %s alone" % key)
		var step := -1.0 if easier.has(key) else 1.0
		for i in [1, 2]:
			var harder := (float(levels[i][key]) - float(levels[i - 1][key])) * step
			_assert(harder > 0.0 or (key == "spoil_days" and i == 1 and harder == 0.0), "%s gets harder at level %d" % [key, i])
	_assert(HarborSim.new(3).difficulty.level == "calm", "A sim made in code is Calm")
	var odd := _sim("nonsense")
	_assert(odd.difficulty.level == "calm", "An unknown level is Calm")


func _prices(sim: HarborSim) -> Array[float]:
	return [
		float(sim.fleet.hulls_by_id["cutter"]["price"]), float(sim.gear.price("rod", 2)), float(sim.fleet.part_entry("engine", 2)["cost"]),
		float(sim.layout.tiers_by_id[3]["cost"]), float(sim.layout.buildings_by_id["cannery"]["cost"]),
		float(sim.branches.defs_by_id["kestrel_rock"]["charter"]["cost"]), float(sim.town.projects_by_id[str(sim.town.projects[0]["id"])]["cost"]),
	]


func _test_costs() -> void:
	var calm := _prices(_sim("calm"))
	var sim := _sim("salty")
	var salty := _prices(sim)
	for i in calm.size():
		_assert(salty[i] >= calm[i] and (calm[i] < 50.0 or salty[i] > calm[i] * 1.1), "Cost %d goes up (%.0f to %.0f)" % [i, calm[i], salty[i]])
		_assert(is_zero_approx(fmod(salty[i], 5.0)), "Cost %d is a round number" % i)
	_assert(float(sim.layout.buildings_by_id["smoker"]["cost"]) == SimHarborLayout.SMOKER_COST, "The smokehouse costs what its button says")
	sim.branches.unlock_branch("kestrel_rock")
	var branch := sim.get_harbor("kestrel_rock")
	_assert(float(branch.fleet.hulls_by_id["cutter"]["price"]) == salty[0], "A branch buys boats at the same price")
	_assert(not sim.difficulty.lower_to("stormy") and not sim.difficulty.lower_to("salty"), "A harbor never gets harder")
	var listed := float(sim.home.fleet.used_listings[0]["full_price"])
	_assert(sim.difficulty.lower_to("calm") and _prices(sim) == calm, "Calm prices are the ones in the data again")
	_assert(float(sim.home.fleet.used_listings[0]["full_price"]) < listed, "The used boats follow")
	_assert(float(branch.fleet.hulls_by_id["cutter"]["price"]) == calm[0], "The branch follows too")


func _crate(id: int) -> Dictionary:
	return {"id": id, "species_id": "mackerel", "species_name": "Mackerel", "qty": 4, "grade": "A", "weight_kg": 4.0, "morph": "normal",
		"days_in_store": 0, "days_until_spoil": 3, "base_price": 20, "hand_caught": false, "alive": false, "cost_basis": 0.0}


func _test_money() -> void:
	var calm := _sim("calm")
	var salty := _sim("salty")
	for sim: HarborSim in [calm, salty]:
		sim.cold_store.append(_crate(9001))
	var a := calm.market.quote_sale(9001, "auction")
	var b := salty.market.quote_sale(9001, "auction")
	_assert(bool(a["ok"]) and absf(float(b["net"]) / float(a["net"]) - 0.95) < 0.01, "Buyers pay less on Salty")
	_assert(str(b["why"]).contains("-5%") and not str(a["why"]).contains("Calm"), "And the price says why")
	_assert(salty.inventory.get_spoil_interval_days() == calm.inventory.get_spoil_interval_days(), "A basic store keeps fish two days either way")
	for sim: HarborSim in [calm, salty]:
		sim.layout.cold_store_level = 2
	var stormy := _sim("stormy")
	_assert(stormy.inventory.get_spoil_interval_days() == 1, "Fish spoil sooner on Stormy")
	stormy.layout.cold_store_level = 2
	_assert(stormy.inventory.get_spoil_interval_days() == 2, "And a better store still helps")
	var before := [calm.money, salty.money]
	calm.tick_day()
	salty.tick_day()
	_assert(float(before[1]) - salty.money > float(before[0]) - calm.money, "A day costs more")
	_assert(is_equal_approx(salty.crew.wage_of({"daily_wage": 4}), 4.2), "And so does a deckhand")


func _test_world() -> void:
	var calm := _sim("calm")
	var stormy := _sim("stormy")
	calm.company.reputation = 1.0
	stormy.company.reputation = 1.0
	calm.company.add_reputation(0.1)
	stormy.company.add_reputation(0.1)
	_assert(is_equal_approx(calm.reputation, 1.1) and is_equal_approx(stormy.reputation, 1.075), "Reputation comes slower")
	_assert(is_equal_approx(1.0 + stormy.company.reputation_for(0.1), stormy.reputation), "Screens promise what is given")
	stormy.company.add_reputation(-0.1)
	_assert(is_equal_approx(stormy.reputation, 0.975), "What you lose is the same")
	_assert(float(stormy.get_festival_rivals()[0]["weight_kg"]) > float(calm.get_festival_rivals()[0]["weight_kg"]), "Contest rivals catch more")
	_assert(stormy.festivals.rivals()[0] > calm.festivals.rivals()[0] and stormy.festivals.rivals()[0] < 0.9, "Rowers are faster, not hopeless")
	var storms := [0, 0]
	for day in range(1, 241):
		storms[0] += int(calm.weather.state_for_day(day) == "storm")
		storms[1] += int(stormy.weather.state_for_day(day) == "storm")
	_assert(int(storms[1]) > int(storms[0]), "More storms (%s)" % [storms])


func _test_saves() -> void:
	var sim := _sim("salty")
	var data := sim.to_dict()
	var back := HarborSim.new(1)
	_assert(back.from_dict(data) and back.difficulty.level == "salty" and _prices(back) == _prices(sim), "A save keeps its level and prices")
	var old := data.duplicate(true)
	(old["modules"] as Dictionary).erase("difficulty")
	_assert(back.from_dict(old) and back.difficulty.level == "calm" and _prices(back) == _prices(_sim("calm")), "A save from before the levels is Calm")
	_assert(sim.create_new_game_plus(5).difficulty.level == "salty", "New Game+ stays on its level")


## Average anglers on an average fish: Salty takes longer and loses more, but is fair.
func _test_fight() -> void:
	var species := SpeciesDB.new().get_by_id("mackerel")
	var landed: Dictionary = {}
	var time: Dictionary = {}
	for level: String in ["calm", "salty", "stormy"]:
		var sim := _sim(level)
		var gear := FishAngler.gear_set(1, 1, 1)
		gear["fish_hp"] = sim.difficulty.factor("fish_hp")
		gear["band_mult"] = sim.difficulty.factor("green_band")
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		landed[level] = 0
		time[level] = 0.0
		for _i in 60:
			var fight := FishAngler.play(species, 1.0, "average", gear, rng)
			landed[level] += int(bool(fight["landed"]))
			time[level] += float(fight["time"]) / 60.0
	print("landed of 60: %s, seconds: %s" % [landed, time])
	_assert(float(time["salty"]) > float(time["calm"]) and float(time["stormy"]) > float(time["salty"]), "A stronger fish fights longer")
	_assert(int(landed["salty"]) >= 40, "An average angler still lands most first fish on Salty")


func _test_menu() -> void:
	var menu := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await process_frame
	menu.show_view("new")
	await process_frame
	_assert(str(menu.selected_level) == "salty", "The menu offers Salty")
	for level in SimDifficulty.read_levels():
		var b := menu.find_child("Level_" + str(level["id"]), true, false) as Button
		b.button_pressed = true
		_assert(str(menu.selected_level) == str(level["id"]), "%s can be picked" % level["name"])
		_assert((menu.find_child("LevelLine", true, false) as Label).text == str(level["line"]), "And says what it means")
	menu.queue_free()
	await process_frame


func _test_settings() -> void:
	var page := SettingsPage.new()
	root.add_child(page)
	page.open()
	_assert(page.find_child("DifficultyBox", true, false) == null, "No level to change without a harbor")
	page.sim = _sim("salty")
	page.open()
	var find := func(id: String) -> Button: return page.find_child(id, true, false) as Button
	_assert((find.call("Difficulty_stormy") as Button).disabled, "A harder level cannot be picked")
	(find.call("Difficulty_calm") as Button).pressed.emit()
	_assert(page.sim.difficulty.level == "salty" and find.call("DifficultyChange") != null, "It asks first")
	(find.call("DifficultyKeep") as Button).pressed.emit()
	_assert(page.sim.difficulty.level == "salty" and find.call("Difficulty_salty").button_pressed, "And you can stay")
	(find.call("Difficulty_calm") as Button).pressed.emit()
	(find.call("DifficultyChange") as Button).pressed.emit()
	await process_frame
	_assert(page.sim.difficulty.level == "calm" and (find.call("Difficulty_salty") as Button).disabled, "Lowered for good")
	page.queue_free()
	await process_frame

extends SceneTree
## Crab and lobster pots (#112) and the debt warning on event cards.

const HOME_GROUND := "harbor_shallows"
const LOBSTER_GROUND := "kestrel_rock_waters"

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)
		printerr("FAIL: ", what)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


## Fair weather for a long while, money, bait and six pots.
func _pot_sim(rng_seed: int = 5, pots: int = 6) -> HarborSim:
	var sim := HarborSim.new(rng_seed)
	sim.autosave_enabled = false
	sim.unlocks.open_all()
	sim.company.money = 5000.0
	sim.company.know_how = 60
	sim.tackle.bait_cut = 40
	_weather(sim, "clear")
	for _i in pots:
		sim.pots.buy()
	return sim


func _weather(sim: HarborSim, state: String) -> void:
	for day in 40:
		sim.weather.set_override(sim.calendar.total_days + day, state)


## Average crabs in a string of three after `days` in the water, over 120 hauls.
func _average(days: int, live: int = 0) -> float:
	var sim := _pot_sim()
	var total := 0
	for _i in 120:
		sim.ecology.set_stock(HOME_GROUND, "crab", 100.0)
		sim.tackle.bait_cut = 3 - live
		sim.tackle.bait_live = live
		var string: Dictionary = sim.pots.set_pots(HOME_GROUND, 3)["string"]
		string["set_day"] = sim.calendar.total_days - days
		total += int(sim.pots.haul(int(string["id"]))["caught"])
	return float(total) / 120.0


func _run() -> void:
	SaveGame.save_dir = "user://m23_saves"
	SaveGame.legacy_v1_path = "user://m23_saves/none_v1.json"
	_test_buy()
	_test_set()
	_test_soak()
	_test_haul()
	_test_storm()
	_test_species_stay_apart()
	_test_branch()
	_test_save()
	_test_income()
	await _test_harbor_scene()
	if _failures.is_empty():
		print("M23_POTS_OK (%d checks)" % _checks)
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _test_buy() -> void:
	var sim := HarborSim.new(3)
	sim.company.money = 1000.0
	_assert(not bool(sim.pots.buy()["ok"]) and sim.pots.buy_reason().contains("by hand"), "pots stay locked until the task is done")
	sim.quests.stats["hand_catches"] = 12
	_assert(sim.unlocks.is_open(SimPots.UNLOCK), "twelve hand-caught fish open the pots")
	for i in 6:
		_assert(bool(sim.pots.buy()["ok"]), "pot %d can be bought" % (i + 1))
	_assert(is_equal_approx(sim.money, 760.0), "six pots cost $240")
	_assert(is_equal_approx(float((sim.home.week["money"] as Dictionary)["pots"]), 240.0), "pots show in the weekly figures")
	_assert(not bool(sim.pots.buy()["ok"]) and sim.pots.owned == 6, "a harbor holds six pots")
	sim.pots.owned = 5
	sim.company.money = 39.0
	_assert(sim.pots.buy_reason().contains("$40") and not bool(sim.pots.buy()["ok"]), "no pot without the money")


func _test_set() -> void:
	var sim := _pot_sim(5, 4)
	sim.tackle.bait_cut = 2
	sim.tackle.bait_live = 1
	_assert(not bool(sim.pots.set_pots(HOME_GROUND, 0)["ok"]), "a string needs a pot")
	_assert(not bool(sim.pots.set_pots(HOME_GROUND, 4)["ok"]), "a string holds three pots")
	_assert(not bool(sim.pots.set_pots("kelp_trench", 1)["ok"]), "no pots where nothing goes into them")
	_assert(not bool(sim.pots.set_pots(LOBSTER_GROUND, 1)["ok"]), "Skarra cannot set pots at Kestrel Rock")
	_assert(not bool(sim.pots.set_pots("nowhere", 1)["ok"]), "an unknown ground is refused")
	_assert(sim.pots.strings.is_empty() and sim.tackle.bait_total() == 3, "a refused string costs nothing")
	_assert(bool(sim.pots.set_pots(HOME_GROUND, 3)["ok"]), "three pots go out")
	_assert(sim.tackle.bait_total() == 0 and int(sim.pots.strings[0]["live_bait"]) == 1, "one bait per pot, cut bait first")
	_assert(sim.pots.pots_free() == 1 and sim.pots.set_reason(HOME_GROUND, 1).contains("bait"), "no bait, no string")
	sim.tackle.bait_cut = 5
	_assert(sim.pots.set_reason(HOME_GROUND, 2).contains("free"), "only free pots can go out")


func _test_soak() -> void:
	var want := {2: 0.0, 3: 1.0, 5: 1.0, 6: 0.84, 10: 0.2, 11: 0.0}
	for days: int in want:
		_assert(is_equal_approx(SimPots.soak_factor(days), float(want[days])), "day %d fills %.2f of a pot" % [days, want[days]])
	var best := _average(4)
	_assert(best > 3.4 and best < 4.4, "a full string lands about four crabs (%.2f)" % best)
	_assert(is_zero_approx(_average(2)) and is_zero_approx(_average(11)), "too early or too late lands nothing")
	_assert(_average(8) < best * 0.7, "the catch fades after day five")
	_assert(_average(4, 3) > best * 1.1, "live bait fishes better")


func _test_haul() -> void:
	var sim := _pot_sim()
	var id := int(sim.pots.set_pots(HOME_GROUND, 3)["string"]["id"])
	var ready: Array[Dictionary] = []
	sim.pots_ready.connect(func(info: Dictionary) -> void: ready.append(info))
	for _i in 2:
		sim.tick_day()
	_assert(ready.is_empty() and sim.pots.state(sim.pots.get_string(id)) == "soaking", "not ready on day two")
	sim.tick_day()
	_assert(ready.size() == 1 and sim.pots.state(sim.pots.get_string(id)) == "best", "ready on day three, said once")
	sim.tick_day()
	_assert(ready.size() == 1, "ready is not repeated")
	var hand := int(sim.quests.stats["hand_catches"])
	var stock := sim.ecology.get_stock(HOME_GROUND, "crab")
	var fish_stock := sim.ecology.get_ground_stock_avg(HOME_GROUND)
	var rested := int(sim.ecology.last_fished_day[HOME_GROUND])
	var before := sim.cold_store.size()
	var res := sim.pots.haul(id)
	_assert(bool(res["ok"]) and int(res["caught"]) >= 3 and sim.cold_store.size() > before, "the haul lands in the cold store")
	_assert(str(sim.cold_store.back()["species_id"]) == "crab" and not bool(sim.cold_store.back()["hand_caught"]), "ordinary crab crates")
	_assert(sim.ecology.get_stock(HOME_GROUND, "crab") < stock, "hauling lowers the crab stock")
	_assert(is_equal_approx(sim.ecology.get_ground_stock_avg(HOME_GROUND), fish_stock) and int(sim.ecology.last_fished_day[HOME_GROUND]) == rested, "boats and resting do not notice the pots")
	_assert(int(sim.quests.stats["hand_catches"]) == hand, "pots are not hand fishing")
	_assert(int(sim.journal_entry("crab")["caught"]) == int(res["caught"]), "the Logbook counts them")
	_assert(not bool(sim.pots.haul(id)["ok"]) and sim.pots.pots_free() == 6, "a string is hauled once and the pots come home")
	var money := sim.money
	var sold := sim.sell_item(int(sim.cold_store.back()["id"]), str(sim.buyers[0]["id"]))
	_assert(bool(sold["ok"]) and sim.money > money, "crab sells")
	# Forgotten pots come back empty, never lost.
	id = int(sim.pots.set_pots(HOME_GROUND, 2)["string"]["id"])
	for _i in 25:
		sim.tick_day()
	res = sim.pots.haul(id)
	_assert(bool(res["ok"]) and int(res["caught"]) == 0 and sim.pots.owned == 6, "pots are not lost for waiting")
	# Taken in early: pots back, no catch.
	id = int(sim.pots.set_pots(HOME_GROUND, 2)["string"]["id"])
	res = sim.pots.haul(id)
	_assert(int(res["caught"]) == 0 and sim.pots.pots_free() == 6, "pots can be taken in before a storm")


func _test_storm() -> void:
	var lost := 0
	var warned := 0
	for run in 30:
		var sim := _pot_sim(run)
		_weather(sim, "storm")
		sim.weather.set_override(sim.calendar.total_days, "clear")
		var told: Array[int] = [0]
		sim.pots_wrecked.connect(func(info: Dictionary) -> void: told[0] += int(info["lost"]))
		sim.pots.set_pots(HOME_GROUND, 3)
		warned += int(sim.pots.storm_in(HOME_GROUND) == 1)
		for _i in 3:
			sim.tick_day()
		_assert(sim.pots.owned == 6 - told[0], "every wrecked pot is reported")
		_assert(sim.pots.pots_out() == 3 - told[0], "the rest of the string stays out")
		lost += told[0]
	# 90 pots, three days at 15%: about 39% lost.
	_assert(lost > 18 and lost < 56, "storms wreck about 15%% a day (%d of 90)" % lost)
	_assert(warned == 30, "the forecast warns a day ahead")
	var calm := _pot_sim(9)
	calm.pots.set_pots(HOME_GROUND, 3)
	for _i in 9:
		calm.tick_day()
	_assert(calm.pots.owned == 6, "fair weather takes no pots")


func _test_species_stay_apart() -> void:
	var db := SpeciesDB.new()
	for id: String in ["crab", "lobster"]:
		var sp := db.get_by_id(id)
		_assert(SpeciesDB.is_pot_only(sp) and not SpeciesDB.is_catchable(sp), "%s only goes into pots" % id)
		for gid: Variant in db.grounds_for(sp):
			_assert(not db.catchable_species(str(gid)).has(sp), "%s is not on the %s set" % [id, gid])
			var pond := FishPond.new()
			pond.setup(db, {"bands": ["shallow", "mid", "deep"], "ground": str(gid), "season": "summer", "fish_count": 60}, RandomNumberGenerator.new())
			for agent in pond.agents:
				_assert(agent.id() != id, "%s never takes a hook" % id)
	_assert(db.pot_species(LOBSTER_GROUND).size() == 1 and db.pot_species(HOME_GROUND).size() == 1, "one pot species per ground")
	# Finishing a ground's set needs no crab.
	var sim := HarborSim.new(4)
	for sp in db.catchable_species(HOME_GROUND):
		sim.inventory.record_journal({"species_id": sp["id"], "morph": "normal"})
	_assert(bool(sim.journal_progress(HOME_GROUND)["complete"]), "the Shallows set is complete without crab")


func _test_branch() -> void:
	var sim := _pot_sim()
	sim.branches.unlock_branch("saltbridge")
	sim.branches.unlock_branch("kestrel_rock")
	sim.unlocks.open_all()
	var rock := sim.get_harbor("kestrel_rock")
	var salt := sim.get_harbor("saltbridge")
	_assert(salt.pots.buy_reason().contains("near this harbor"), "Saltbridge has no pot grounds")
	sim.set_view_harbor("kestrel_rock")
	_assert(sim.pots == rock.pots and sim.pots.owned == 0, "each harbor owns its own pots")
	for _i in 3:
		sim.pots.buy()
	_assert(is_equal_approx(float((rock.week["money"] as Dictionary)["pots"]), 120.0), "the branch pays for its pots")
	_assert(not bool(sim.pots.set_pots(HOME_GROUND, 1)["ok"]), "Kestrel Rock cannot set pots in the Shallows")
	var id := int(sim.pots.set_pots(LOBSTER_GROUND, 3)["string"]["id"])
	sim.set_view_harbor("skarra")
	var remote: Array[StringName] = []
	sim.remote_event.connect(func(hid: String, event: StringName, _a: Array) -> void:
		if hid == "kestrel_rock":
			remote.append(event))
	for _i in 4:
		sim.tick_day()
	_assert(remote.has(&"pots_ready"), "a branch says its pots are ready while home is on screen")
	_assert(rock.pots.days_out(rock.pots.get_string(id)) == 4 and sim.pots.owned == 6, "branch pots soak while home is on screen")
	var home_crates := sim.home.inventory.cold_store.size()
	var landed := int(rock.pots.haul(id)["caught"])
	for _i in 10:
		var again: Dictionary = rock.pots.set_pots(LOBSTER_GROUND, 3)["string"]
		again["set_day"] = sim.calendar.total_days - 4
		landed += int(rock.pots.haul(int(again["id"]))["caught"])
	_assert(landed > 5 and not rock.inventory.cold_store.is_empty(), "lobster lands at Kestrel Rock (%d)" % landed)
	_assert(rock.inventory.cold_store.all(func(c: Dictionary) -> bool: return str(c["species_id"]) == "lobster"), "only lobster in those pots")
	_assert(sim.home.inventory.cold_store.size() == home_crates, "nothing lands at the wrong harbor")
	_assert(int(sim.journal_entry("lobster")["caught"]) == landed, "the lobster is in the shared Logbook")

	var copy := HarborSim.new(1)
	rock.pots.set_pots(LOBSTER_GROUND, 2)
	copy.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())) as Dictionary)
	_assert(copy.get_harbor("kestrel_rock").pots.to_dict() == rock.pots.to_dict(), "branch pots are saved")


func _test_save() -> void:
	var sim := _pot_sim()
	sim.tackle.bait_live = 2
	sim.pots.set_pots(HOME_GROUND, 3)
	sim.tick_day()
	sim.pots.set_pots("outer_shelf", 2)
	var copy := HarborSim.new(1)
	copy.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())) as Dictionary)
	_assert(copy.pots.to_dict() == sim.pots.to_dict(), "strings and pots survive a save")
	for _i in 2:
		sim.tick_day()
		copy.tick_day()
	var a := sim.pots.haul(int(sim.pots.strings[0]["id"]))
	var b := copy.pots.haul(int(copy.pots.strings[0]["id"]))
	_assert(a["caught"] == b["caught"] and a["text"] == b["text"], "the same haul after loading")
	# A save from before the pots.
	var old := HarborSim.new(8).to_dict()
	(old["modules"] as Dictionary).erase("pots")
	((old["modules"] as Dictionary)["market"]["demand"] as Dictionary).erase("crab")
	copy.from_dict(old)
	_assert(copy.pots.owned == 0 and copy.pots.strings.is_empty(), "an old save loads with no pots")
	_assert(copy.demand.has("crab"), "an old save learns the crab price")
	copy.tick_day()


## Six pots hauled every fourth day stay a side income (#112: 10 to 20%).
func _test_income() -> void:
	var sim := _pot_sim()
	var value := 0.0
	for day in 60:
		_weather(sim, "clear")
		sim.tick_day()
		if day % 4 == 3:
			for string: Dictionary in sim.pots.strings.duplicate():
				for crate: Dictionary in sim.pots.haul(int(string["id"]))["crates"]:
					value += float(crate["base_price"]) * float(crate["qty"])
		sim.tackle.bait_cut = 6
		for gid: String in [HOME_GROUND, "outer_shelf"]:
			if sim.pots.strings_at(gid).is_empty():
				sim.pots.set_pots(gid, 3)
	print("  six pots bring in about $%.0f a day before grades" % (value / 60.0))
	_assert(value / 60.0 > 12.0 and value / 60.0 < 45.0, "pots earn a side income ($%.1f a day)" % (value / 60.0))
	_assert(sim.ecology.get_stock(HOME_GROUND, "crab") > 45.0, "two worked grounds keep their crabs")


func _test_harbor_scene() -> void:
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	hud.set_speed(0)
	hud.get_modal().visible = false
	var dressing := scene.find_child("PotDressing", true, false) as PotDressing
	_assert(dressing != null and dressing.shown() == Vector2i.ZERO, "no pots on the first day")
	hud.open_panel("netloft")
	(hud.get_panel("netloft") as NetLoftPanel).set_tab("pots")
	await _frames(2)
	var buy := hud.get_panel("netloft").find_child("BuyPot", true, false) as Button
	_assert(buy.disabled, "the Net Loft shows pots locked")
	sim.unlocks.open_all()
	sim.company.money = 500.0
	sim.tackle.bait_cut = 5
	hud.refresh()
	for _i in 4:
		(hud.get_panel("netloft").find_child("BuyPot", true, false) as Button).pressed.emit()
		await _frames(1)
	_assert(sim.pots.owned == 4 and dressing.shown() == Vector2i(4, 0), "bought pots stand on the quay")
	hud.close_panel()

	hud.open_sea_chart()
	await _frames(2)
	var chart := scene.find_child("SeaChartOverlay", true, false) as SeaChartPanel
	chart._on_ground_clicked("kelp_trench")
	_assert(chart.find_child("PotsSection", true, false) == null, "no pots row where nothing goes into them")
	chart._on_ground_clicked(HOME_GROUND)
	(chart.find_child("SetPots3", true, false) as Button).pressed.emit()
	await _frames(1)
	_assert(sim.pots.pots_out() == 3 and dressing.shown() == Vector2i(1, 1), "a string out shows as a buoy")
	_assert((chart.find_child("SetPots2", true, false) as Button).disabled, "one pot left, so no string of two")
	var id := int(sim.pots.strings[0]["id"])
	_assert((chart.find_child("HaulPots_%d" % id, true, false) as Button).text == "Take in", "too early to haul")
	sim.pots.strings[0]["set_day"] = sim.calendar.total_days - 3
	chart.refresh()
	var haul := chart.find_child("HaulPots_%d" % id, true, false) as Button
	_assert(haul.text == "Haul in", "ready to haul")
	haul.pressed.emit()
	await _frames(1)
	_assert(sim.pots.strings.is_empty() and not sim.cold_store.is_empty() and dressing.shown() == Vector2i(4, 0), "hauled from the Sea Chart")
	hud.close_sea_chart()

	# Debt warning (#112 decisions).
	sim.company.money = 50.0
	var event := {"id": "x", "title": "Bill", "description": "", "choices": [
		{"label": "Pay", "money": -80.0}, {"label": "Small", "money": -20.0}, {"label": "None"}]}
	hud.get_modal().show_event(event)
	await _frames(2)
	_assert(_count_text(hud.get_modal(), "Puts you $30 in debt") == 1, "only the choice that costs too much warns about debt")
	hud.get_modal().visible = false
	scene.queue_free()
	await _frames(2)


func _count_text(node: Node, text: String) -> int:
	var total := int(node is Label and (node as Label).text == text)
	for child in node.get_children():
		total += _count_text(child, text)
	return total

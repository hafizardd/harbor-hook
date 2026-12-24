extends SceneTree
## Headless checks for the unlock tasks (PLAN §0d): valid data, every gate
## closed then open and still paid, progress counters, saves and old saves.
## Run: godot --headless --path game -s res://tests/verify_m19_unlocks.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_check_data()
	_check_gear_and_lures()
	_check_boats_and_parts()
	_check_buildings()
	_check_buyers()
	_check_grounds()
	_check_counters()
	_check_signal_and_list()
	_check_saves()
	_finish()


## Every key and task points at something real and reachable.
func _check_data() -> void:
	var sim := _rich(1901)
	for def in sim.unlocks.defs:
		var key := str(def["id"])
		var kind := key.get_slice(":", 0)
		var id := key.get_slice(":", 1)
		var known := false
		match kind:
			"ground": known = sim.home.fleet.grounds_by_id.has(id)
			"rod", "reel", "line": known = int(id) >= 2 and int(id) <= 4
			"gear": known = key == SimPots.UNLOCK
			"lure": known = sim.tackle.lures_by_id.has(id)
			"hull": known = sim.fleet.hulls_by_id.has(id)
			"part": known = id in SimFleet.PART_SLOTS and int(key.get_slice(":", 2)) <= sim.fleet.max_part_tier(id)
			"building": known = sim.layout.buildings_by_id.has(id)
			"buyer": known = sim.market.buyers_by_id.has(id)
		_assert(known, "%s names a real thing" % key)
		_assert(not (def["tasks"] as Array).is_empty() and str(def["name"]) != "" and str(def["where"]) != "", "%s has tasks and texts" % key)
		if id != "aquarium" and kind != "ground":
			_assert(not sim.unlocks.is_open(key), "%s starts locked" % key)
		for task: Dictionary in def["tasks"]:
			var ground := str(task.get("ground", ""))
			_assert(ground == "" or sim.home.fleet.grounds_by_id.has(ground), "%s: ground %s exists" % [key, ground])
			_assert(key != "ground:" + ground, "%s does not wait for itself" % key)
			if str(task["metric"]) == "ground_species":
				_assert(sim.species_db.catchable_species(ground).size() >= int(task["target"]), "%s: enough species at %s" % [key, ground])
			if str(task["metric"]) == "hand_kg":
				_assert(float(task["min_kg"]) in SimUnlocks.KG_STEPS, "%s: weight step is counted" % key)
			if task.has("npc"):
				_assert(not sim.town.get_npc(str(task["npc"])).is_empty(), "%s: npc exists" % key)
			if task.has("lure"):
				_assert(sim.tackle.lures_by_id.has(str(task["lure"])), "%s: lure exists" % key)


func _check_gear_and_lures() -> void:
	var sim := _rich(1902)
	var before := sim.money
	_assert(not bool(sim.gear.buy("rod")["ok"]) and is_equal_approx(sim.money, before), "a locked rod is not sold")
	_assert(str(sim.gear.buy("rod")["reason"]).contains("0/5"), "the refusal names the task and progress")
	_hand(sim, "cod", 5, 1.6)
	_assert(sim.unlocks.is_open("rod:2") and sim.unlocks.is_open("line:2"), "five fish by hand open the rod, a heavy one the line")
	before = sim.money
	_assert(bool(sim.gear.buy("rod")["ok"]) and sim.money < before, "an opened rod still costs money")
	sim.company.money = 0.0
	_assert(not bool(sim.gear.buy("line")["ok"]), "an open line without cash is refused")
	sim.company.money = 9999.0
	_assert(bool(sim.tackle.buy_lure("spoon")["ok"]), "starter lures are always sold")
	_assert(not bool(sim.tackle.buy_lure("popper")["ok"]), "the popper waits for its task")
	_hand(sim, "mackerel", 4, 0.5, "shad")
	_assert(bool(sim.tackle.buy_lure("popper")["ok"]), "four fish on the soft shad open the popper")


func _check_boats_and_parts() -> void:
	var sim := _rich(1903)
	sim.layout.tier = 4
	_assert(not bool(sim.fleet.buy_boat("cutter")["ok"]), "the cutter is locked")
	_assert(not bool(sim.fleet.install_part("engine")["ok"]), "the better engine is locked")
	sim.fleet.used_listings = [{"id": "u", "hull": "cutter", "name": "Old", "hull_name": "Cutter", "price": 10.0, "condition": 60.0}]
	_assert(str(sim.fleet.buy_used_boat("u")["reason"]).contains("trips"), "used boats follow the same task")
	for i in 4:
		sim.unlocks.on_trip_finished()
	_assert(bool(sim.fleet.install_part("engine")["ok"]), "two trips open the engine")
	_assert(sim.unlocks.is_open("hull:cutter"), "four trips open the cutter")
	_assert(not sim.unlocks.is_open("hull:longliner"), "the longliner needs more")
	for i in 8:
		sim.unlocks.on_trip_finished()
	_assert(not sim.unlocks.is_open("hull:longliner"), "trips alone do not open the longliner")
	sim.town.add_hearts("gunnar", 2.0)
	_assert(sim.unlocks.is_open("hull:longliner"), "trips and two hearts do")
	# A real trip counts once it is home.
	var real := _rich(1904)
	real.hire_staff("mira_solis")
	_assert(bool(real.plan_trip("harbor_shallows", "", "crew")["ok"]), "a crew trip sails")
	_assert(not real.unlocks.counts.has("trips"), "a trip at sea does not count yet")
	for i in 12:
		real.tick_day()
	_assert(is_equal_approx(float(real.unlocks.counts.get("trips", 0.0)), 1.0), "a finished trip counts once")


func _check_buildings() -> void:
	var sim := _rich(1905)
	sim.layout.tier = 4
	_assert(not bool(sim.build_on_plot("f", "bait_station")["ok"]) and not sim.unlock_bait_station(), "both ways to the Bait Station are locked")
	_hand(sim, "mackerel", 10, 0.4)
	_assert(sim.unlock_bait_station(), "ten fish by hand open the Bait Station")
	_assert(not bool(sim.build_on_plot("e", "crew_mess")["ok"]), "the Crew Mess is locked")
	sim.hire_staff("mira_solis")
	sim.hire_staff("tomas_reed")
	var res := sim.build_on_plot("e", "crew_mess")
	_assert(bool(res["ok"]), "two crew open the Crew Mess (%s)" % res["reason"])


func _check_buyers() -> void:
	var sim := _rich(1906)
	sim.company.reputation = 5.0
	var crate := _sale_crate(sim, "A", 4)
	var q := sim.quote_sale(crate, "restaurant", false)
	_assert(not bool(q["ok"]) and bool(q.get("locked", false)), "the restaurant waits for Grade A sales")
	_assert(bool(sim.sell_item(crate, "auction", false)["ok"]), "the auction always buys")
	_assert(not sim.unlocks.is_open("buyer:restaurant"), "four Grade A fish are not enough")
	sim.sell_item(_sale_crate(sim, "B", 9), "auction", false)
	_assert(not sim.unlocks.is_open("buyer:restaurant"), "Grade B does not count")
	sim.sell_item(_sale_crate(sim, "A", 1), "auction", false)
	_assert(bool(sim.quote_sale(_sale_crate(sim, "A", 1), "restaurant", false)["ok"]), "five Grade A fish open the restaurant")


func _check_grounds() -> void:
	var sim := _rich(1907)
	_assert(sim.is_ground_unlocked("harbor_shallows") and sim.is_ground_unlocked("outer_shelf"), "starting grounds are open")
	sim.company.know_how = 99
	_assert(not sim.is_ground_unlocked("kelp_trench"), "know-how alone does not open Kelp Trench")
	_assert(sim.fleet.ground_lock_reason("kelp_trench").contains("Outer Shelf"), "its reason names the task")
	var shelf := sim.species_db.catchable_species("outer_shelf")
	for i in 3:
		_hand(sim, str(shelf[i]["id"]), 1, 0.6, "spoon", "outer_shelf")
	_assert(sim.is_ground_unlocked("kelp_trench"), "three shelf species open it")
	_assert(not sim.is_ground_unlocked("seal_rocks"), "an uncharted ground stays closed")
	var poor := _rich(1908)
	poor.company.know_how = 0
	for i in 3:
		poor.inventory.discovered_species[str(shelf[i]["id"])] = true
		poor.inventory.record_journal({"species_id": str(shelf[i]["id"]), "weight_kg": 1.0, "hand_caught": true})
	poor.company.know_how = 0
	_assert(poor.fleet.ground_lock_reason("kelp_trench").contains("know-how"), "know-how is still needed")


func _check_counters() -> void:
	var sim := _rich(1909)
	_hand(sim, "cod", 2, 8.5)
	for step in SimUnlocks.KG_STEPS:
		_assert(is_equal_approx(float(sim.unlocks.counts["kg:%.1f" % step]), 2.0), "8.5 kg fish count over %.1f kg" % step)
	_assert(is_equal_approx(float(sim.unlocks.counts["hand:harbor_shallows"]), 2.0), "a pier fish counts for the shallows")
	_assert(is_equal_approx(float(sim.unlocks.counts["clean"]), 2.0), "clean handling counts")
	var net := CatchResult.new()
	net.location = "seal_rocks"
	net.add_catch(sim.species_db.get_by_id("cod"), 0.9, false)
	sim.ingest_catch_result(net)
	_assert(is_equal_approx(float(sim.unlocks.counts["ground:seal_rocks"]), 1.0), "crew fish count for the ground")
	_assert(not sim.unlocks.counts.has("hand:seal_rocks") and is_equal_approx(float(sim.unlocks.counts["kg:8.0"]), 2.0), "but not for hand tasks")


func _check_signal_and_list() -> void:
	var sim := _rich(1910)
	var seen: Array[String] = []
	sim.unlocks_opened.connect(func(defs: Array[Dictionary]) -> void:
		for def in defs:
			seen.append(str(def["id"]))
	)
	_hand(sim, "mackerel", 5, 0.4)
	sim.unlocks.check()
	_assert(seen.count("rod:2") == 1, "each unlock is announced once (%s)" % str(seen))
	var list := sim.unlocks.upcoming()
	_assert(list.size() > 10, "the list shows what is ahead")
	for i in range(1, list.size()):
		_assert(float(list[i - 1]["progress"]) >= float(list[i]["progress"]), "closest first")
	for entry in list:
		_assert(not str(entry["id"]) in ["ground:seal_rocks", "buyer:trophy_broker", "ground:widows_drop"], "%s is not teased before its chapter" % entry["id"])


func _check_saves() -> void:
	var sim := _rich(1911)
	_hand(sim, "mackerel", 5, 0.4)
	sim.hire_staff("mira_solis")
	sim.hire_staff("tomas_reed")
	sim.unlocks.check()
	_assert(sim.unlocks.is_open("building:crew_mess"), "two crew open the mess")
	sim.crew.hired_staff.pop_back()
	_assert(sim.unlocks.is_open("building:crew_mess"), "an unlock never closes again")
	var data: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var copy := HarborSim.new(1)
	_assert(copy.from_dict(data), "the save loads")
	_assert(copy.unlocks.counts == sim.unlocks.counts and copy.unlocks.opened == sim.unlocks.opened, "tasks round-trip")

	# The same company saved before the tasks existed.
	var old_sim := _rich(1912)
	old_sim.unlocks.open_all()
	old_sim.company.know_how = 20
	old_sim.company.reputation = 5.0
	old_sim.gear.buy("rod")
	old_sim.tackle.buy_lure("popper")
	old_sim.layout.tier = 4
	old_sim.fleet.buy_boat("cutter")
	old_sim.fleet.install_part("sonar")
	old_sim.build_on_plot("e", "crew_mess")
	old_sim.fleet.trips_launched = 6
	old_sim.branches.unlock_branch("saltbridge")
	_hand(old_sim, "cod", 1, 8.4)
	var old: Dictionary = JSON.parse_string(JSON.stringify(old_sim.to_dict()))
	(old["modules"] as Dictionary).erase("unlocks")
	var back := HarborSim.new(2)
	var noise: Array[int] = [0]
	back.unlocks_opened.connect(func(_defs: Array[Dictionary]) -> void: noise[0] += 1)
	_assert(back.from_dict(old), "an older save loads")
	for key: String in ["rod:2", "lure:popper", "hull:cutter", "part:sonar:2", "building:crew_mess", "ground:kelp_trench", "buyer:restaurant", "buyer:grand_hotel"]:
		_assert(back.unlocks.is_open(key), "older saves keep %s" % key)
	_assert(back.unlocks.is_open("reel:4") and back.unlocks.is_open("part:hull:2"), "recorded fish and trips count")
	_assert(not back.unlocks.is_open("buyer:trophy_broker"), "an unopened harbor keeps its tasks")
	_assert(not back.unlocks.is_open("hull:trawler") and not back.unlocks.is_open("rod:3"), "the rest still has tasks")
	_assert(noise[0] == 0, "loading does not announce old progress")

	var ng := old_sim.create_new_game_plus(1913)
	_assert(ng.unlocks.is_open("lure:popper") or not ng.unlocks.opened.has("hull:cutter"), "New Game+ starts the company tasks over")


# --- Helpers ---

func _rich(seed_val: int) -> HarborSim:
	var sim := HarborSim.new(seed_val)
	sim.autosave_enabled = false
	sim.company.money = 9999.0
	return sim


func _hand(sim: HarborSim, species: String, count: int, kg: float, lure: String = "spoon", location: String = "pier") -> void:
	var result := CatchResult.new()
	result.location = location
	for i in count:
		result.add_hand_catch(sim.species_db.get_by_id(species), {"weight_kg": kg, "handling": 0.9, "lure_id": lure})
	sim.ingest_catch_result(result)


func _sale_crate(sim: HarborSim, grade: String, qty: int) -> int:
	var id := 5000 + sim.inventory.cold_store.size() + sim.market.sale_history.size() * 10
	sim.inventory.cold_store.append({
		"id": id, "species_id": "cod", "species_name": "Cod", "grade": grade, "qty": qty, "weight_kg": 2.0 * qty,
		"days_stored": 0, "days_to_spoil": 5, "cost_basis": 0.0, "base_price": 14, "hand_caught": false, "alive": false, "morph": "normal",
	})
	return id


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M19 UNLOCKS ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M19_UNLOCKS_OK: %d checks passed" % _checks)
		quit(0)
	else:
		print("M19_UNLOCKS_FAILED: %d of %d" % [_failures.size(), _checks])
		for f in _failures:
			print("  - " + f)
		quit(1)

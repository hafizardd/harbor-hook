extends SceneTree
## QA logic edges (test-plan rows A1-A13): boundaries, refused actions that must change nothing,
## save/load robustness, data integrity and a compact random-run fuzz.
## Optional args after "--": first_seed last_seed days (the fuzz only), so shards can split it.
## Defects found by this pass live in tests/qa_repro/ and are not asserted here.

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	SaveGame.save_dir = "user://qa_edges_saves"
	SaveGame.legacy_v1_path = "user://qa_edges_saves/none_v1.json"
	_a1_selling()
	_a2_spoilage()
	_a3_crew()
	_a4_trips()
	_a5_building()
	_a6_calendar_events()
	_a7_quests()
	_a8_saves()
	_a9_freight()
	_a10_fishing()
	_a11_world()
	_a12_data()
	_a2b_spoilage_more()
	_a3b_crew_more()
	_a4b_trips_more()
	_a5b_building_more()
	_a7b_quests()
	_a8b_save_states()
	_a10b_fishing_more()
	_a11b_aquarium()
	_a13_fuzz()
	_finish()


# --- Helpers ---

func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		printerr("FAIL: " + msg)


func _rich_sim(seed_val: int = 11) -> HarborSim:
	var sim := HarborSim.new(seed_val)
	sim.autosave_enabled = false
	sim.unlocks.open_all()
	sim.company.money = 20000.0
	sim.company.reputation = 4.0
	sim.company.know_how = 60
	return sim


func _crate(sim: HarborSim, species: String, grade: String, qty: int = 4, days: int = 3) -> Dictionary:
	var sp: Dictionary = sim.species_db.get_by_id(species)
	return {
		"id": sim.next_id(), "species_id": species, "species_name": str(sp["name"]), "qty": qty, "grade": grade,
		"weight_kg": 2.0 * qty, "base_price": float(sp["base_price"]), "source": "crew", "days_in_store": 0,
		"days_until_spoil": days, "cost_basis": 0.0,
	}


func _norm(v: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(v))


func _close(a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_DICTIONARY and typeof(b) == TYPE_DICTIONARY:
		var da: Dictionary = a
		var db: Dictionary = b
		if da.size() != db.size():
			return false
		for k: Variant in da.keys():
			if not db.has(k) or not _close(da[k], db[k]):
				return false
		return true
	if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY:
		var aa: Array = a
		var ab: Array = b
		if aa.size() != ab.size():
			return false
		for i in aa.size():
			if not _close(aa[i], ab[i]):
				return false
		return true
	if (typeof(a) == TYPE_FLOAT or typeof(a) == TYPE_INT) and (typeof(b) == TYPE_FLOAT or typeof(b) == TYPE_INT):
		return absf(float(a) - float(b)) < 1e-6
	return a == b


# --- A1 selling and market ---

func _a1_selling() -> void:
	var sim := _rich_sim()
	var inv: SimInventory = sim.inventory
	inv.cold_store.clear()
	var c: Dictionary = _crate(sim, "cod", "A")
	inv.cold_store.append(c)
	var buyer_id: String = str((sim.market.buyers[0] as Dictionary)["id"])
	var q: Dictionary = sim.market.quote_sale(int(c["id"]), buyer_id)
	var money: float = sim.company.money
	var sold: Dictionary = sim.market.sell_item(int(c["id"]), buyer_id)
	if bool(q.get("ok", false)):
		_assert(bool(sold.get("ok", false)), "A1 quoted sale goes through")
		_assert(absf((sim.company.money - money) - float(q["net"])) < 0.011, "A1 quote equals the payment")
	_assert(inv.cold_store.is_empty(), "A1 the sold crate left the store")
	money = sim.company.money
	var again: Dictionary = sim.market.sell_item(int(c["id"]), buyer_id)
	_assert(not bool(again.get("ok", false)) and sim.company.money == money, "A1 selling the same crate twice pays nothing")

	var c2: Dictionary = _crate(sim, "cod", "B")
	inv.cold_store.append(c2)
	var unknown: Dictionary = sim.market.sell_item(int(c2["id"]), "no_such_buyer")
	_assert(not bool(unknown.get("ok", false)) and inv.cold_store.size() == 1 and sim.company.money == money, "A1 unknown buyer changes nothing")
	var no_item: Dictionary = sim.market.sell_item(999999, buyer_id)
	_assert(not bool(no_item.get("ok", false)), "A1 unknown crate id is refused")
	inv.cold_store.clear()
	var empty_plan: Dictionary = sim.market.sell_all_best_price()
	_assert(not bool(empty_plan.get("ok", false)) and sim.company.money == money, "A1 sell-all on an empty store pays nothing")

	# Buyer reputation gate: refused just under the line, open on it.
	for b: Dictionary in sim.market.all_buyers:
		var min_rep: float = float(b.get("min_reputation", 0.0))
		if min_rep <= 0.0:
			continue
		sim.company.reputation = min_rep - 0.01
		var below: String = sim.market.buyer_lock_reason(str(b["id"]))
		_assert(below.begins_with("Needs"), "A1 %s locked 0.01 under its reputation line" % str(b["id"]))
		sim.company.reputation = min_rep
		var on_line: String = sim.market.buyer_lock_reason(str(b["id"]))
		_assert(not on_line.begins_with("Needs"), "A1 %s not rep-locked exactly on its line" % str(b["id"]))
	sim.company.reputation = 99.0
	sim.company.add_reputation(5.0)
	_assert(sim.company.reputation <= SimCompany.MAX_REPUTATION, "A1 reputation never passes the cap")
	sim.company.reputation = 0.1
	sim.company.add_reputation(-5.0)
	_assert(sim.company.reputation >= 0.0, "A1 reputation never goes below zero")

	# Smoking: needs a smoker and $4; refusals change nothing.
	var poor: HarborSim = _rich_sim(12)
	poor.inventory.cold_store.clear()
	var pc: Dictionary = _crate(poor, "cod", "A")
	poor.inventory.cold_store.append(pc)
	poor.company.money = 3.99
	var smoke_poor: Dictionary = poor.inventory.start_smoking(int(pc["id"])) if poor.inventory.has_method("start_smoking") else {"ok": false}
	_assert(poor.inventory.cold_store.size() == 1 and (not bool(smoke_poor.get("ok", false)) or poor.company.money >= 0.0), "A1 smoking short of money keeps the crate")


# --- A2 spoilage ---

func _a2_spoilage() -> void:
	var sim := _rich_sim(21)
	sim.inventory.cold_store.clear()
	for i in 6:
		sim.inventory.cold_store.append(_crate(sim, "cod", ["A", "B", "C", "D"][i % 4], 3 + i, 1 + i))
	var seen: Dictionary = {}
	for _d in 20:
		sim.tick_day()
		seen.clear()
		for item: Dictionary in sim.inventory.cold_store:
			_assert(not seen.has(int(item["id"])), "A2 crate ids stay unique while spoiling")
			seen[int(item["id"])] = true
			_assert(int(item["qty"]) > 0, "A2 no empty crate is left in the store")
			_assert(int(item["days_until_spoil"]) >= 0, "A2 spoil clock never goes negative in the store")
			_assert(str(item["grade"]) in ["A", "B", "C", "D"], "A2 grade stays a valid letter")
	var total: int = 0
	for item: Dictionary in sim.inventory.cold_store:
		total += int(item["qty"])
	_assert(total <= 3 + 4 + 5 + 6 + 7 + 8, "A2 spoilage never makes fish")


# --- A3 crew ---

func _a3_crew() -> void:
	var sim := _rich_sim(31)
	sim.crew.refresh_hiring_pool(1)
	if sim.crew.hiring_pool.is_empty():
		_assert(false, "A3 a hiring pool exists")
		return
	var cand: Dictionary = sim.crew.hiring_pool[0]
	var cid: String = str(cand["id"])
	var cost: float = float(cand.get("hire_cost", 50))
	sim.company.money = cost - 0.01
	var broke: Dictionary = sim.crew.hire_staff(cid)
	_assert(not bool(broke.get("ok", false)) and sim.crew.hired_staff.is_empty() and sim.company.money == cost - 0.01, "A3 hiring one cent short changes nothing")
	sim.company.money = cost
	var exact: Dictionary = sim.crew.hire_staff(cid)
	_assert(bool(exact.get("ok", false)) and sim.company.money == 0.0, "A3 hiring with exactly the fee works and leaves $0")
	sim.company.money = 1000.0
	var twice: Dictionary = sim.crew.hire_staff(cid)
	_assert(not bool(twice.get("ok", false)) and sim.company.money == 1000.0, "A3 hiring the same person twice is refused for free")
	var ghost: Dictionary = sim.crew.hire_staff("nobody_here")
	_assert(not bool(ghost.get("ok", false)), "A3 unknown candidate is refused")
	for m: Dictionary in sim.crew.hired_staff:
		_assert(float(m["morale"]) >= 0.0 and float(m["morale"]) <= 1.0, "A3 morale stays 0..1")
		_assert(float(m["fatigue"]) >= 0.0 and float(m["fatigue"]) <= 100.0, "A3 fatigue stays 0..100")
	# xp boundary: the level only moves at the threshold
	var m0: Dictionary = sim.crew.hired_staff[0]
	var lvl: int = int(m0["level"])
	_assert(SimCrew.xp_for_level(lvl + 1) > SimCrew.xp_for_level(lvl), "A3 xp thresholds rise with level")
	for _i in 12:
		sim.crew.grant_xp([str(m0["id"])], 100000, "qa")
	_assert(int(sim.crew.get_member(str(m0["id"]))["level"]) <= 10, "A3 level caps at 10")


# --- A4 trips ---

func _a4_trips() -> void:
	var sim := _rich_sim(41)
	var money: float = sim.company.money
	var no_ground: Dictionary = sim.plan_trip("no_such_ground", "", "owner")
	_assert(not bool(no_ground.get("ok", false)) and sim.company.money == money, "A4 unknown ground is refused for free")
	var no_skipper: Dictionary = sim.plan_trip("harbor_shallows", "", "crew")
	_assert(not bool(no_skipper.get("ok", false)) and sim.company.money == money and sim.fleet.trips.is_empty(), "A4 no skipper means no trip and no cost")
	var ghost: Dictionary = sim.plan_trip("harbor_shallows", "", "ghost_skipper")
	_assert(not bool(ghost.get("ok", false)) and sim.fleet.trips.is_empty(), "A4 unknown skipper is refused")
	var first: Dictionary = sim.plan_trip("harbor_shallows", "", "owner")
	_assert(bool(first.get("ok", false)), "A4 owner can sail the first boat")
	var second: Dictionary = sim.plan_trip("harbor_shallows", "", "owner")
	_assert(not bool(second.get("ok", false)) and sim.fleet.trips.size() == 1, "A4 the same boat cannot sail twice")
	var bad_boat: Dictionary = sim.plan_trip("harbor_shallows", "", "owner", {}, [], "boat_999")
	_assert(not bool(bad_boat.get("ok", false)), "A4 unknown boat is refused")
	# Locked ground
	var fresh: HarborSim = HarborSim.new(42)
	fresh.autosave_enabled = false
	fresh.company.money = 5000.0
	var locked: Dictionary = fresh.plan_trip("kelp_trench", "", "owner")
	_assert(not bool(locked.get("ok", false)) and fresh.company.money == 5000.0, "A4 a locked ground cannot be sailed")
	# Buying a boat: unknown hull, no free berth, one dollar short
	var shop: HarborSim = _rich_sim(43)
	var unknown_hull: Dictionary = shop.fleet.buy_boat("rowboat_of_doom")
	_assert(not bool(unknown_hull.get("ok", false)), "A4 unknown hull refused")
	shop.debug_set_tier(3)
	var boats_before: int = shop.fleet.boats.size()
	while bool(shop.fleet.buy_boat("skiff").get("ok", false)):
		if shop.fleet.boats.size() > 20:
			break
	_assert(shop.fleet.boats.size() <= 20 and shop.fleet.free_berth_index() < 0, "A4 boats stop at the berth count")
	var money2: float = shop.company.money
	var full: Dictionary = shop.fleet.buy_boat("skiff")
	_assert(not bool(full.get("ok", false)) and shop.company.money == money2, "A4 buying with full berths costs nothing")
	_assert(shop.fleet.boats.size() > boats_before, "A4 at least one extra boat was bought")


# --- A5 building and tiers ---

func _a5_building() -> void:
	var sim := HarborSim.new(51)
	sim.autosave_enabled = false
	sim.unlocks.open_all()
	sim.company.reputation = 4.0
	sim.company.money = 5.0
	var occupied: Dictionary = sim.layout.build_on_plot("d", "smoker")
	_assert(not bool(occupied.get("ok", false)), "A5 building on an occupied plot is refused")
	var nowhere: Dictionary = sim.layout.build_on_plot("zz", "smoker")
	_assert(not bool(nowhere.get("ok", false)), "A5 an unknown plot is refused")
	var upgrade_cost: float = 0.0
	for req: Dictionary in sim.layout.get_tier_requirements(2):
		if str(req.get("kind", "")) == "money":
			upgrade_cost = float(req.get("required", 0.0))
	sim.company.money = maxf(0.0, upgrade_cost - 0.5)
	var money: float = sim.company.money
	var short: Dictionary = sim.layout.start_tier_upgrade()
	_assert(not bool(short.get("ok", false)) and sim.company.money == money and sim.layout.construction.is_empty(), "A5 an upgrade short of money changes nothing")
	sim.company.money = upgrade_cost
	var forced: Dictionary = sim.layout.start_tier_upgrade()
	if bool(forced.get("ok", false)):
		_assert(sim.company.money == 0.0, "A5 an upgrade with exactly the price leaves $0")
		var again: Dictionary = sim.layout.start_tier_upgrade()
		_assert(not bool(again.get("ok", false)), "A5 a second upgrade while building is refused")


# --- A6 calendar and events ---

func _a6_calendar_events() -> void:
	var cal := SimCalendar.new()
	var rolled: int = 0
	for _i in 120:
		if cal.advance():
			rolled += 1
		_assert(cal.day_of_season >= 1 and cal.day_of_season <= SimCalendar.DAYS_PER_SEASON, "A6 day of season stays 1..30")
	_assert(rolled == 1 and cal.year == 2 and cal.season_index == 0 and cal.day_of_season == 1, "A6 120 days is exactly one year rollover")
	var sim := _rich_sim(61)
	var guard: int = 0
	while sim.events.pending_event.is_empty() and guard < 80:
		sim.tick_day()
		guard += 1
	if not sim.events.pending_event.is_empty():
		var choices: int = (sim.events.pending_event.get("choices", []) as Array).size()
		for bad: int in [-1, choices, 99]:
			var r: Dictionary = sim.events.resolve_event(bad)
			_assert(not bool(r.get("ok", false)) and not sim.events.pending_event.is_empty(), "A6 bad choice index %d keeps the event open" % bad)
		var ok: Dictionary = sim.events.resolve_event(0)
		_assert(bool(ok.get("ok", false)) and sim.events.pending_event.is_empty(), "A6 a valid choice closes the event")
		var twice: Dictionary = sim.events.resolve_event(0)
		_assert(not bool(twice.get("ok", false)), "A6 resolving twice is refused")
	else:
		_assert(false, "A6 an event fires within 80 days")


# --- A7 quests and contracts ---

func _a7_quests() -> void:
	var sim := _rich_sim(71)
	var goals: Variant = sim.quests.get_goals()
	_assert(typeof(goals) == TYPE_ARRAY or typeof(goals) == TYPE_DICTIONARY, "A7 goals can be read at day 0")
	var before: Dictionary = _norm(sim.quests.to_dict())
	var again: Dictionary = _norm(sim.quests.to_dict())
	_assert(_close(before, again), "A7 reading quest state twice gives the same result")
	var money: float = sim.company.money
	for _d in 10:
		sim.tick_day()
	_assert(sim.company.money > -100000.0 and is_finite(sim.company.money) and money > 0.0, "A7 ten quiet days keep money finite")


# --- A8 saves ---

func _a8_saves() -> void:
	_assert(SaveGame.migrate({}).is_empty(), "A8 an empty dictionary is not a save")
	_assert(SaveGame.migrate({"version": 3, "modules": {}}).is_empty(), "A8 a future version is rejected")
	_assert(SaveGame.migrate({"version": 2}).is_empty(), "A8 a v2 save with no modules is rejected")
	_assert(SaveGame.migrate({"version": 2, "modules": "oops"}).is_empty(), "A8 modules of the wrong type are rejected")
	_assert(SaveGame.migrate({"version": 0}).is_empty(), "A8 version 0 is rejected")
	var path: String = SaveGame.save_dir + "/qa_bad.json"
	DirAccess.make_dir_recursive_absolute(SaveGame.save_dir)
	var cases: Dictionary = {"empty": "", "truncated": "{\"version\": 2, \"modules\": {", "array": "[1,2,3]", "number": "42", "text": "hello"}
	for key: String in cases.keys():
		var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		f.store_string(str(cases[key]))
		f.close()
		var sim := HarborSim.new(81)
		sim.autosave_enabled = false
		var money: float = sim.company.money
		var loaded: bool = sim.load_from_file(path)
		_assert(not loaded and sim.company.money == money, "A8 a %s save file is refused and the game is untouched" % key)
	DirAccess.remove_absolute(path)
	var missing: HarborSim = HarborSim.new(82)
	missing.autosave_enabled = false
	_assert(not missing.load_from_file(SaveGame.save_dir + "/does_not_exist.json"), "A8 a missing file is refused")

	var v1: HarborSim = HarborSim.new(83)
	v1.autosave_enabled = false
	_assert(v1.load_from_file("res://tests/fixtures/save_v1_main.json"), "A8 the v1 fixture still loads")

	# Round trip: a played game and its loaded copy stay in step.
	var live: HarborSim = _rich_sim(84)
	live.plan_trip("harbor_shallows", "", "owner")
	for _i in 6:
		live.tick_day()
	live.events.pending_event.clear()
	var data: Dictionary = _norm(live.to_dict())
	var copy: HarborSim = HarborSim.new(5)
	copy.autosave_enabled = false
	copy.unlocks.open_all()
	_assert(copy.from_dict(data), "A8 a played save loads")
	_assert(absf(copy.company.money - live.company.money) < 0.01, "A8 money survives a round trip")
	_assert(copy.calendar.total_days == live.calendar.total_days, "A8 the day survives a round trip")
	_assert(copy.fleet.trips.size() == live.fleet.trips.size(), "A8 a trip at sea survives a round trip")
	for _i in 8:
		live.tick_day()
		copy.tick_day()
	_assert(absf(copy.company.money - live.company.money) < 0.5, "A8 eight days later money still matches (%.2f vs %.2f)" % [copy.company.money, live.company.money])
	_assert(copy.inventory.cold_store.size() == live.inventory.cold_store.size(), "A8 eight days later the store still matches")
	# The slot API
	_assert(live.save_slot("slot_1"), "A8 a slot saves")
	var loaded_slot: HarborSim = HarborSim.new(6)
	loaded_slot.autosave_enabled = false
	_assert(loaded_slot.load_slot("slot_1"), "A8 a slot loads")
	SaveGame.delete_slot("slot_1")


# --- A9 freight and moving between harbors ---

func _a9_freight() -> void:
	var sim := _rich_sim(91)
	sim.branches.unlock_branch("saltbridge")
	sim.inventory.cold_store.clear()
	var c: Dictionary = _crate(sim, "cod", "A")
	sim.inventory.cold_store.append(c)
	var money: float = sim.company.money
	var none: Dictionary = sim.freight.ship("skarra", "saltbridge", [])
	_assert(sim.company.money == money and sim.inventory.cold_store.size() == 1, "A9 shipping zero crates changes nothing")
	var same: Dictionary = sim.freight.ship("skarra", "skarra", [int(c["id"])])
	_assert(not bool(same.get("ok", false)) and sim.inventory.cold_store.size() == 1 and sim.company.money == money, "A9 shipping to the same harbor is refused")
	var dup: Dictionary = sim.freight.ship("skarra", "saltbridge", [int(c["id"]), int(c["id"])])
	_assert(not bool(dup.get("ok", false)) and sim.inventory.cold_store.size() == 1 and sim.company.money == money, "A9 the same crate twice moves nothing")
	var ghost: Dictionary = sim.freight.ship("skarra", "saltbridge", [424242])
	_assert(not bool(ghost.get("ok", false)) and sim.company.money == money, "A9 an unknown crate moves nothing")
	var lost: Dictionary = sim.freight.ship("skarra", "nowhere", [int(c["id"])])
	_assert(not bool(lost.get("ok", false)) and sim.inventory.cold_store.size() == 1, "A9 unknown destination is refused")
	var good: Dictionary = sim.freight.ship("skarra", "saltbridge", [int(c["id"])])
	_assert(bool(good.get("ok", false)) and sim.inventory.cold_store.is_empty(), "A9 a valid shipment leaves the store")
	var in_transit: int = sim.freight.fish_in_transit("saltbridge")
	_assert(in_transit == int(c["qty"]), "A9 the crate is counted in transit")
	for _i in 4:
		sim.tick_day()
	_assert(sim.freight.fish_in_transit("saltbridge") == 0, "A9 freight arrives within 4 days")


# --- A10 fishing ---

func _a10_fishing() -> void:
	var c: FishingController = FishingController.new()
	root.add_child(c)
	c.set_process(false)
	c.start({"mode": "pier", "seed": 5, "duration": 120.0, "fish_count": 0})
	c.tick(1.0)
	_assert(not c.can_recall() and not c.recall(), "A10 nothing to recall before the first cast")
	c.set_aim_target(c.origin + Vector3(0.0, 0.0, 13.0))
	c.release_cast(c.sweet_power())
	var guard: int = 0
	while c.state == FishingController.State.CAST and guard < 400:
		c.tick(0.05)
		guard += 1
	_assert(c.state != FishingController.State.CAST, "A10 a cast always lands")
	_assert(c.can_recall(), "A10 a lure in the water can be recalled")
	c.recall()
	# A hooked fish with the reel held down the whole time must end, and stamina never refills.
	var fish: FishAgent = FishAgent.new(c.db.get_by_id("cod"), 3.0)
	fish.school = {"members": 1}
	fish.pos = c.origin + Vector3(0.0, -2.0, 10.0)
	c.pond.agents.append(fish)
	c.biter = fish
	c._strike()
	var last_stamina: float = 1.0
	var rose: bool = false
	var ticks: int = 0
	while c.state != FishingController.State.READ and c.state != FishingController.State.RESULT and ticks < 60 * 90:
		c.reel_held = true
		c.tick(1.0 / 60.0)
		ticks += 1
		if c.fight != null:
			if c.fight.stamina > last_stamina + 0.0001:
				rose = true
			last_stamina = c.fight.stamina
	_assert(ticks < 60 * 90, "A10 a fight with the reel held ends in under 90 s")
	_assert(not rose, "A10 fish stamina never refills during a fight")
	_assert(c.fight == null and c.result.line_snaps >= 1, "A10 holding the reel snaps the line once and the fight is over")
	_assert(not c.can_recall(), "A10 nothing to recall after the fight")
	c.queue_free()


# --- A11 world: ecology, weather, aquarium ---

func _a11_world() -> void:
	var sim := _rich_sim(111)
	sim.ecology.set_stock("harbor_shallows", "sardine", 0.0)
	for _i in 12:
		sim.tick_day()
	var regrown: float = sim.ecology.get_stock("harbor_shallows", "sardine")
	_assert(regrown >= 0.0 and regrown <= 100.0, "A11 stock stays 0..100 after regrowth from zero")
	sim.ecology.set_stock("harbor_shallows", "sardine", 100.0)
	sim.tick_day()
	_assert(sim.ecology.get_stock("harbor_shallows", "sardine") <= 100.0, "A11 a full stock does not overflow")
	sim.ecology.set_stock("harbor_shallows", "sardine", -50.0)
	_assert(sim.ecology.get_stock("harbor_shallows", "sardine") >= 0.0, "A11 a negative stock reads as zero")
	sim.ecology.set_stock("harbor_shallows", "sardine", 500.0)
	_assert(sim.ecology.get_stock("harbor_shallows", "sardine") <= 100.0, "A11 an oversized stock reads as 100")


# --- A12 data integrity ---

func _read_list(path: String, key: String) -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return []
	var out: Variant = (parsed as Dictionary).get(key, [])
	return out if typeof(out) == TYPE_ARRAY else []


func _a12_data() -> void:
	var grounds: Array = _read_list("res://data/grounds.json", "grounds")
	var species: Array = _read_list("res://data/species.json", "species")
	var buyers: Array = _read_list("res://data/buyers.json", "buyers")
	var hulls: Array = _read_list("res://data/boats.json", "hulls")
	var staff: Array = _read_list("res://data/staff.json", "staff")
	_assert(not grounds.is_empty() and not species.is_empty() and not buyers.is_empty(), "A12 core data files load")
	var ground_ids: Dictionary = {}
	for g: Variant in grounds:
		var gid: String = str((g as Dictionary).get("id", ""))
		_assert(gid != "" and not ground_ids.has(gid), "A12 ground id '%s' is unique and not empty" % gid)
		ground_ids[gid] = true
	var species_ids: Dictionary = {}
	for s: Variant in species:
		var sd: Dictionary = s
		var sid: String = str(sd.get("id", ""))
		_assert(sid != "" and not species_ids.has(sid), "A12 species id '%s' is unique" % sid)
		species_ids[sid] = true
		for gid: Variant in sd.get("grounds", []):
			_assert(ground_ids.has(str(gid)), "A12 %s lists a real ground (%s)" % [sid, str(gid)])
		_assert(float(sd.get("base_price", 0.0)) >= 0.0, "A12 %s has a price" % sid)
		_assert(float(sd.get("base_weight_kg", 1.0)) > 0.0, "A12 %s has a weight" % sid)
		var spr: String = str(sd.get("sprite", ""))
		if spr != "":
			_assert(ResourceLoader.exists(spr), "A12 %s sprite exists" % sid)
	for g: Variant in grounds:
		var gd: Dictionary = g
		for sid: Variant in gd.get("species", []):
			_assert(species_ids.has(str(sid)), "A12 ground %s lists a real species (%s)" % [str(gd.get("id", "")), str(sid)])
	var buyer_ids: Dictionary = {}
	for b: Variant in buyers:
		var bid: String = str((b as Dictionary).get("id", ""))
		_assert(bid != "" and not buyer_ids.has(bid), "A12 buyer id '%s' is unique" % bid)
		buyer_ids[bid] = true
		_assert(float((b as Dictionary).get("price_mult", 1.0)) > 0.0, "A12 buyer %s pays something" % bid)
	var hull_ids: Dictionary = {}
	for h: Variant in hulls:
		var hid: String = str((h as Dictionary).get("id", ""))
		_assert(hid != "" and not hull_ids.has(hid), "A12 hull id '%s' is unique" % hid)
		hull_ids[hid] = true
		_assert(float((h as Dictionary).get("price", 1.0)) > 0.0, "A12 hull %s has a price" % hid)
	var staff_ids: Dictionary = {}
	for m: Variant in staff:
		var mid: String = str((m as Dictionary).get("id", ""))
		_assert(mid != "" and not staff_ids.has(mid), "A12 staff id '%s' is unique" % mid)
		staff_ids[mid] = true


# --- Round 2: gaps closed ---

func _member(sim: HarborSim, id: String, role: String, level: int = 1, xp: int = -1) -> Dictionary:
	var m: Dictionary = {
		"id": id, "name": id.capitalize(), "role": role, "skill": 0.7, "daily_wage": 4.0, "hire_cost": 0.0,
		"level": level, "xp": SimCrew.xp_for_level(level) if xp < 0 else xp, "morale": 0.9, "fatigue": 0.0,
		"assignment": "", "traits": [], "perks": {},
	}
	sim.crew._normalize_member(m)
	sim.crew.hired_staff.append(m)
	return sim.crew.get_member(id)


func _mini(grade: String, until: int, qty: int = 3, id: int = 1) -> Dictionary:
	return {"id": id, "species_name": "Cod", "qty": qty, "grade": grade, "days_in_store": 0, "days_until_spoil": until}


func _a2b_spoilage_more() -> void:
	# Exact grade-drop day: until=2 -> still A after day 1, B on day 2 with the clock reset.
	var list: Array[Dictionary] = [_mini("A", 2)]
	var r1: Dictionary = SimInventory.age_crates(list, 1, 3)
	var k1: Array[Dictionary] = r1["kept"]
	_assert(k1.size() == 1 and str(k1[0]["grade"]) == "A" and int(k1[0]["days_until_spoil"]) == 1 and (r1["events"] as Array).is_empty(), "A2 day 1 of a 2-day crate: still A, no event")
	var r2: Dictionary = SimInventory.age_crates(k1, 1, 3)
	var k2: Array[Dictionary] = r2["kept"]
	_assert(str(k2[0]["grade"]) == "B" and int(k2[0]["days_until_spoil"]) == 3 and (r2["events"] as Array).size() == 1, "A2 day 2: drops to B and the clock resets to the interval")
	_assert(int(k2[0]["days_in_store"]) == 2, "A2 days in store counts both days")
	# D crate: last day, then it spoils and the fish count is reported
	var dl: Array[Dictionary] = [_mini("D", 2, 5)]
	var d1: Dictionary = SimInventory.age_crates(dl, 1, 3)
	_assert((d1["kept"] as Array).size() == 1 and int(d1["spoiled_fish"]) == 0, "A2 a D crate survives its second-to-last day")
	var d2: Dictionary = SimInventory.age_crates(d1["kept"] as Array[Dictionary], 1, 3)
	_assert((d2["kept"] as Array).is_empty() and int(d2["spoiled_fish"]) == 5, "A2 a D crate spoils on its last day, all 5 fish counted")
	# Heatwave: two days of clock per day, but never two grades at once
	var h1: Dictionary = SimInventory.age_crates([_mini("A", 3)] as Array[Dictionary], 2, 3, true)
	_assert(int(((h1["kept"] as Array)[0] as Dictionary)["days_until_spoil"]) == 1 and (h1["events"] as Array).is_empty(), "A2 heat: a 3-day crate loses 2 days and keeps its grade")
	var h2: Dictionary = SimInventory.age_crates([_mini("A", 1)] as Array[Dictionary], 2, 3, true)
	_assert(str(((h2["kept"] as Array)[0] as Dictionary)["grade"]) == "B" and (h2["events"] as Array).size() == 1, "A2 heat overshoot drops exactly one grade")
	# Through the sim: heatwave on cold store level 1 and 2, and with the ice house open
	var sim: HarborSim = _rich_sim(22)
	var inv: SimInventory = sim.inventory
	_assert(sim.layout.cold_store_level >= 1, "A2 cold store level starts at 1")
	var interval1: int = inv.get_spoil_interval_days()
	sim.weather.heat_day = true
	sim.layout.cold_store_level = 1
	inv.cold_store.clear()
	inv.cold_store.append(_crate(sim, "cod", "A", 3, 2))
	var ev1: Array[Dictionary] = inv.tick_spoil_clock()
	_assert(ev1.size() == 1 and bool(ev1[0]["heatwave"]) and str(inv.cold_store[0]["grade"]) == "B", "A2 heatwave on cold store 1 drops a 2-day crate in one day")
	sim.layout.cold_store_level = 2
	inv.cold_store.clear()
	inv.cold_store.append(_crate(sim, "cod", "A", 3, 2))
	var ev2: Array[Dictionary] = inv.tick_spoil_clock()
	_assert(ev2.is_empty() and str(inv.cold_store[0]["grade"]) == "A" and int(inv.cold_store[0]["days_until_spoil"]) == 1, "A2 heatwave on cold store 2 does nothing extra")
	_assert(inv.get_spoil_interval_days() >= interval1, "A2 the better cold store never has a shorter interval")
	sim.layout.cold_store_level = 1
	sim.town.set_project_open("ice_house", true)
	inv.cold_store.clear()
	inv.cold_store.append(_crate(sim, "cod", "A", 3, 2))
	var ev3: Array[Dictionary] = inv.tick_spoil_clock()
	_assert(ev3.is_empty(), "A2 the ice house cancels the heatwave penalty")
	sim.weather.heat_day = false
	sim.town.set_project_open("ice_house", false)

	# Smoker: output equals input, survives a save mid-batch, and smoked stock never ages
	var s2: HarborSim = _rich_sim(23)
	_assert(bool(s2.unlock_smoker()), "A2 the smoker can be bought")
	s2.inventory.cold_store.clear()
	var c: Dictionary = _crate(s2, "cod", "B", 6, 3)
	s2.inventory.cold_store.append(c)
	var money: float = s2.company.money
	var sm: Dictionary = s2.inventory.start_smoking(int(c["id"]))
	_assert(bool(sm.get("ok", false)) and absf(money - s2.company.money - 4.0) < 0.001, "A2 smoking costs exactly $4")
	_assert(s2.inventory.cold_store.is_empty() and s2.inventory.processing_batches.size() == 1, "A2 the crate moved into the smoker")
	s2.events.pending_event.clear()
	var data: Dictionary = _norm(s2.to_dict())
	var copy: HarborSim = HarborSim.new(5)
	copy.autosave_enabled = false
	copy.unlocks.open_all()
	copy.from_dict(data)
	_assert(copy.inventory.processing_batches.size() == 1, "A2 a batch in the smoker survives a save")
	for sm_sim: HarborSim in [s2, copy]:
		sm_sim.inventory.tick_processing()
		_assert(sm_sim.inventory.smoked_stock.size() == 1 and int(sm_sim.inventory.smoked_stock[0]["qty"]) == 6 and str(sm_sim.inventory.smoked_stock[0]["grade"]) == "B", "A2 smoked output equals the crate that went in")
		_assert(absf(float(sm_sim.inventory.smoked_stock[0]["weight_kg"]) - 12.0) < 0.001, "A2 smoked weight equals the input weight")
	for _i in 25:
		s2.inventory.tick_spoil_clock()
	_assert(s2.inventory.smoked_stock.size() == 1 and str(s2.inventory.smoked_stock[0]["grade"]) == "B", "A2 smoked stock does not spoil")
	var broke: HarborSim = _rich_sim(24)
	broke.unlock_smoker()
	var c3: Dictionary = _crate(broke, "cod", "A", 2, 3)
	broke.inventory.cold_store.append(c3)
	broke.company.money = 3.99
	var r: Dictionary = broke.inventory.start_smoking(int(c3["id"]))
	_assert(not bool(r.get("ok", false)) and broke.inventory.cold_store.size() == 1 and broke.company.money == 3.99, "A2 smoking at $3.99 changes nothing")
	broke.company.money = 4.0
	_assert(bool(broke.inventory.start_smoking(int(c3["id"])).get("ok", false)) and broke.company.money == 0.0, "A2 smoking at exactly $4 works")


func _a3b_crew_more() -> void:
	var sim: HarborSim = _rich_sim(32)
	sim.debug_set_tier(2)
	var m: Dictionary = _member(sim, "dh_a", "deckhand", 1, 0)
	_assert(int(m["level"]) == 1, "A3 a new hand starts at level 1")
	sim.crew.grant_xp(["dh_a"], 99, "qa")
	_assert(int(sim.crew.get_member("dh_a")["level"]) == 1, "A3 99 xp is still level 1")
	sim.crew.grant_xp(["dh_a"], 1, "qa")
	_assert(int(sim.crew.get_member("dh_a")["level"]) == 2, "A3 100 xp is level 2")
	sim.crew.grant_xp(["dh_a"], 0, "qa")
	sim.crew.grant_xp(["dh_a"], -50, "qa")
	_assert(int(sim.crew.get_member("dh_a")["xp"]) == 100, "A3 zero or negative xp changes nothing")
	sim.crew.grant_xp(["nobody"], 500, "qa")
	var top: int = SimCrew.xp_for_level(SimCrew.MAX_LEVEL)
	sim.crew.grant_xp(["dh_a"], top - 101, "qa")
	_assert(int(sim.crew.get_member("dh_a")["level"]) == 9, "A3 one xp short of the top is level 9")
	sim.crew.grant_xp(["dh_a"], 1, "qa")
	_assert(int(sim.crew.get_member("dh_a")["level"]) == 10, "A3 exact top xp is level 10")
	sim.crew.grant_xp(["dh_a"], 99999, "qa")
	_assert(int(sim.crew.get_member("dh_a")["level"]) == 10, "A3 the level never passes 10")
	_assert(str(sim.crew.get_pending_perks_for("dh_a")) == "[3, 6, 9]", "A3 a perk is queued at levels 3, 6 and 9 only")
	var bad2: Dictionary = sim.crew.choose_perk("dh_a", 2, "whatever")
	var bad10: Dictionary = sim.crew.choose_perk("dh_a", 10, "whatever")
	var badid: Dictionary = sim.crew.choose_perk("dh_a", 3, "no_such_perk")
	_assert(not bool(bad2.get("ok", false)) and not bool(bad10.get("ok", false)) and not bool(badid.get("ok", false)), "A3 perk levels 2 and 10 and unknown perks are refused")
	_assert(sim.crew.get_pending_perks_for("dh_a").size() == 3, "A3 refused perks leave the queue alone")
	var choices: Array[Dictionary] = sim.crew.get_perk_choices("dh_a", 3)
	if not choices.is_empty():
		var ok3: Dictionary = sim.crew.choose_perk("dh_a", 3, str(choices[0]["id"]))
		_assert(bool(ok3.get("ok", false)) and str(sim.crew.get_pending_perks_for("dh_a")) == "[6, 9]", "A3 choosing the level 3 perk clears only that entry")
	var low: Dictionary = _member(sim, "dh_low", "deckhand", 1, 0)
	_assert(not bool(sim.crew.choose_perk("dh_low", 3, "x").get("ok", false)), "A3 a perk above the current level is refused (%s)" % str(low["id"]))
	_assert(not bool(sim.crew.choose_perk("ghost", 3, "x").get("ok", false)), "A3 a perk for an unknown crew member is refused")

	# Training: Training Shed needed, cost boundary, one course at a time
	var t: HarborSim = _rich_sim(33)
	t.debug_set_tier(2)
	_member(t, "tr_a", "deckhand", 1, 0)
	var no_shed: Dictionary = t.crew.start_training("tr_a", "drill")
	_assert(not bool(no_shed.get("ok", false)), "A3 no training without the Training Shed")
	var built: Dictionary = t.layout.build_on_plot("f", "training_shed")
	_assert(bool(built.get("ok", false)), "A3 the Training Shed can be built at the Dock tier (%s)" % str(built.get("reason", "")))
	var cost: float = float((SimCrew.TRAINING_COURSES["drill"] as Dictionary)["cost"])
	t.company.money = cost - 0.01
	var short: Dictionary = t.crew.start_training("tr_a", "drill")
	_assert(not bool(short.get("ok", false)) and t.company.money == cost - 0.01 and not t.crew.is_training("tr_a"), "A3 training one cent short changes nothing")
	var unknown_course: Dictionary = t.crew.start_training("tr_a", "nope")
	_assert(not bool(unknown_course.get("ok", false)), "A3 an unknown course is refused")
	_assert(not bool(t.crew.start_training("ghost", "drill").get("ok", false)), "A3 training an unknown person is refused")
	t.company.money = cost
	var go: Dictionary = t.crew.start_training("tr_a", "drill")
	_assert(bool(go.get("ok", false)) and t.company.money == 0.0 and t.crew.is_training("tr_a"), "A3 training at exactly the fee works")
	t.company.money = 500.0
	var again: Dictionary = t.crew.start_training("tr_a", "drill")
	_assert(not bool(again.get("ok", false)) and t.company.money == 500.0, "A3 a second course for someone in training is refused for free")
	_assert(not bool(t.crew.assign_to_rest("tr_a").get("ok", false)), "A3 someone in training cannot be sent to rest")
	var xp0: int = int(t.crew.get_member("tr_a")["xp"])
	t.crew.tick_day()
	t.crew.tick_day()
	_assert(not t.crew.is_training("tr_a") and int(t.crew.get_member("tr_a")["xp"]) >= xp0 + 80, "A3 the 2-day drill ends on day 2 and pays its xp")

	# Replacing a manager
	var b: HarborSim = _rich_sim(34)
	b.branches.unlock_branch("saltbridge")
	var h: SimHarbor = b.get_harbor("saltbridge")
	_member_at(h, "clerk_a", "clerk", 5)
	_member_at(h, "clerk_b", "clerk", 5)
	_member_at(h, "clerk_low", "clerk", 4)
	_member_at(h, "deck_x", "deckhand", 9)
	_assert(not bool(b.branches.appoint_manager("skarra", "clerk_a").get("ok", false)), "A3 the home harbor takes no manager")
	_assert(not bool(b.branches.appoint_manager("saltbridge", "clerk_low").get("ok", false)) and h.manager_id == "", "A3 a level 4 clerk cannot manage")
	_assert(not bool(b.branches.appoint_manager("saltbridge", "deck_x").get("ok", false)) and h.manager_id == "", "A3 a deckhand cannot manage")
	_assert(bool(b.branches.appoint_manager("saltbridge", "clerk_a").get("ok", false)) and h.manager_id == "clerk_a", "A3 a level 5 clerk can manage")
	_assert(bool(b.branches.appoint_manager("saltbridge", "clerk_b").get("ok", false)) and h.manager_id == "clerk_b", "A3 appointing another clerk replaces the manager")
	# QA-A-06: the old manager stays in the office; see tests/qa_repro/manager_replace_leaves_old_in_office.gd
	b.branches.dismiss_manager("saltbridge")
	_assert(h.manager_id == "" and str(h.crew.get_member("clerk_b").get("assignment", "x")) == "", "A3 dismissing the manager frees the office")


func _member_at(h: SimHarbor, id: String, role: String, level: int) -> void:
	var m: Dictionary = {
		"id": id, "name": id.capitalize(), "role": role, "skill": 0.7, "daily_wage": 4.0, "hire_cost": 0.0,
		"level": level, "xp": SimCrew.xp_for_level(level), "morale": 0.9, "fatigue": 0.0, "assignment": "", "traits": [], "perks": {},
	}
	h.crew._normalize_member(m)
	h.crew.hired_staff.append(m)


func _a4b_trips_more() -> void:
	var sim: HarborSim = _rich_sim(42)
	sim.debug_set_tier(3)
	_assert(bool(sim.fleet.buy_boat("cutter").get("ok", false)), "A4 a cutter can be bought")
	_assert(bool(sim.fleet.buy_boat("longliner").get("ok", false)), "A4 a longliner can be bought")
	var cutter: String = ""
	var longliner: String = ""
	for bt: Dictionary in sim.fleet.boats:
		if str(bt["hull"]) == "cutter":
			cutter = str(bt["id"])
		if str(bt["hull"]) == "longliner":
			longliner = str(bt["id"])
	for sk: String in ["sk1", "sk2"]:
		_member(sim, sk, "skipper", 5)
	for dh: String in ["dh1", "dh2", "dh3"]:
		_member(sim, dh, "deckhand", 1)
	_member(sim, "clerk1", "clerk", 1)
	var money: float = sim.company.money
	var cases: Array = [
		[cutter, "sk1", [], "cutter with no deckhand"],
		[cutter, "sk1", ["sk1"], "cutter with only the skipper listed as deckhand"],
		[cutter, "sk1", ["clerk1"], "cutter with a clerk as deckhand"],
		[cutter, "sk1", ["ghost"], "cutter with an unknown deckhand"],
		[longliner, "sk1", ["dh1"], "longliner with one deckhand"],
		[longliner, "sk1", ["dh1", "dh1"], "longliner with the same deckhand twice"],
		[longliner, "ghost", ["dh1", "dh2"], "longliner with an unknown skipper"],
		[longliner, "dh1", ["dh2", "dh3"], "longliner skippered by a plain deckhand"],
	]
	for case: Array in cases:
		var res: Dictionary = sim.can_launch_trip(str(case[0]), str(case[1]), case[2] as Array)
		_assert(not bool(res.get("ok", false)), "A4 refused: " + str(case[3]))
		var plan: Dictionary = sim.plan_trip("harbor_shallows", "", str(case[1]), {}, case[2] as Array, str(case[0]))
		_assert(not bool(plan.get("ok", false)) and sim.company.money == money and sim.fleet.trips.is_empty(), "A4 refused plan changes nothing: " + str(case[3]))
	var good1: Dictionary = sim.plan_trip("harbor_shallows", "", "sk1", {}, ["dh1"], cutter)
	_assert(bool(good1.get("ok", false)), "A4 a cutter sails with a skipper and one deckhand (%s)" % str(good1.get("reason", "")))
	var busy: Dictionary = sim.plan_trip("harbor_shallows", "", "sk1", {}, ["dh2"], longliner)
	_assert(not bool(busy.get("ok", false)), "A4 a skipper already at sea cannot sail a second boat")
	var busy2: Dictionary = sim.plan_trip("harbor_shallows", "", "sk2", {}, ["dh1", "dh2"], longliner)
	_assert(not bool(busy2.get("ok", false)), "A4 a deckhand already at sea cannot sail a second boat")
	var good2: Dictionary = sim.plan_trip("harbor_shallows", "", "sk2", {}, ["dh2", "dh3"], longliner)
	_assert(bool(good2.get("ok", false)), "A4 a longliner sails with two deckhands")

	# Trip cost: exact money works, one cent short does not
	var cost_sim: HarborSim = _rich_sim(43)
	var fc: Dictionary = cost_sim.trip_forecast("harbor_shallows", "owner")
	var cost: float = float(fc.get("cost", fc.get("total_cost", 0.0)))
	if cost > 0.0:
		cost_sim.company.money = cost - 0.01
		var short: Dictionary = cost_sim.plan_trip("harbor_shallows", "", "owner")
		_assert(not bool(short.get("ok", false)) and cost_sim.company.money == cost - 0.01, "A4 a trip one cent short is refused")
		cost_sim.company.money = cost
		var exact: Dictionary = cost_sim.plan_trip("harbor_shallows", "", "owner")
		_assert(bool(exact.get("ok", false)) and cost_sim.company.money == 0.0, "A4 a trip at exactly the forecast cost leaves $0")
	else:
		_assert(false, "A4 the trip forecast has a cost")

	# Repairs
	var rep: HarborSim = _rich_sim(44)
	var boat_id: String = str(rep.fleet.boats[0]["id"])
	_assert(not bool(rep.fleet.repair_boat(boat_id).get("ok", false)), "A4 a boat at 100% needs no repair")
	rep.fleet.boats[0]["condition"] = 50.0
	var rcost: float = rep.fleet.get_repair_cost(boat_id)
	rep.company.money = rcost - 0.01
	_assert(not bool(rep.fleet.repair_boat(boat_id).get("ok", false)) and float(rep.fleet.boats[0]["condition"]) == 50.0 and rep.company.money == rcost - 0.01, "A4 a repair one cent short changes nothing")
	rep.company.money = rcost
	_assert(bool(rep.fleet.repair_boat(boat_id).get("ok", false)) and float(rep.fleet.boats[0]["condition"]) == 100.0 and rep.company.money == 0.0, "A4 a repair at exactly the price works")
	rep.company.money = 1000.0
	rep.plan_trip("harbor_shallows", "", "owner")
	rep.fleet.boats[0]["condition"] = 50.0
	_assert(not bool(rep.fleet.repair_boat(boat_id).get("ok", false)), "A4 a boat at sea cannot be repaired")
	_assert(not bool(rep.fleet.repair_boat("boat_404").get("ok", false)), "A4 an unknown boat cannot be repaired")

	# Standing orders: unknown ground, locked ground, broke, tired, damaged
	var so: HarborSim = HarborSim.new(45)
	so.autosave_enabled = false
	so.company.money = 5000.0
	var bid: String = str(so.fleet.boats[0]["id"])
	_assert(not bool(so.fleet.set_standing_order(bid, {"ground_id": "nowhere"}).get("ok", false)), "A4 a standing order needs a real ground")
	_assert(not bool(so.fleet.set_standing_order("boat_404", {"ground_id": "harbor_shallows"}).get("ok", false)), "A4 a standing order needs a real boat")
	_member(so, "so_sk", "skipper", 1)
	_assert(bool(so.fleet.set_standing_order(bid, {"ground_id": "kelp_trench", "skipper_id": "so_sk"}).get("ok", false)), "A4 a standing order can be set for a ground that is still locked")
	var m0: float = so.company.money
	so.fleet.tick_standing_orders()
	var order: Dictionary = so.fleet.get_standing_order(bid)
	_assert(so.fleet.trips.is_empty() and so.company.money == m0 and str(order.get("paused_reason", "")) != "", "A4 a locked ground pauses the order with a reason and costs nothing")
	so.fleet.set_standing_order(bid, {"ground_id": "harbor_shallows", "skipper_id": "so_sk", "fatigue_limit": 40})
	so.crew.get_member("so_sk")["fatigue"] = 40.0
	so.fleet.tick_standing_orders()
	_assert(so.fleet.trips.is_empty() and "tired" in str(so.fleet.get_standing_order(bid).get("paused_reason", "")), "A4 fatigue at the limit pauses the order")
	so.crew.get_member("so_sk")["fatigue"] = 39.0
	so.company.money = 1.0
	so.fleet.tick_standing_orders()
	_assert(so.fleet.trips.is_empty() and so.company.money == 1.0 and str(so.fleet.get_standing_order(bid).get("paused_reason", "")) != "", "A4 a broke order pauses without charging")
	so.company.money = 5000.0
	so.fleet.boats[0]["condition"] = 29.0
	so.fleet.tick_standing_orders()
	_assert(so.fleet.trips.is_empty(), "A4 condition under the limit pauses the order")
	so.fleet.boats[0]["condition"] = 100.0
	so.fleet.tick_standing_orders()
	_assert(so.fleet.trips.size() == 1 and str(so.fleet.get_standing_order(bid).get("paused_reason", "x")) == "", "A4 once everything is fine the order sails and the pause is cleared")
	so.fleet.clear_standing_order(bid)
	_assert(so.fleet.get_standing_order(bid).is_empty(), "A4 a standing order can be cleared")


func _a5b_building_more() -> void:
	var sim: HarborSim = _rich_sim(52)
	sim.debug_set_tier(2)
	var cost: float = 180.0
	sim.company.money = cost - 0.01
	var short: Dictionary = sim.layout.build_on_plot("e", "crew_mess")
	_assert(not bool(short.get("ok", false)) and sim.company.money == cost - 0.01, "A5 building one cent short is refused")
	_assert(sim.layout.plot_buildings.get("e", "") == "", "A5 the plot stays empty after a refused build")
	sim.company.money = cost
	var ok: Dictionary = sim.layout.build_on_plot("e", "crew_mess")
	_assert(bool(ok.get("ok", false)) and sim.company.money == 0.0 and sim.layout.plot_buildings.get("e", "") == "crew_mess", "A5 building at exactly the price works")
	sim.company.money = 1000.0
	var dup: Dictionary = sim.layout.build_on_plot("f", "crew_mess")
	_assert(not bool(dup.get("ok", false)) and sim.company.money == 1000.0, "A5 the same building twice is refused for free")
	var occ: Dictionary = sim.layout.build_on_plot("e", "boat_shed")
	_assert(not bool(occ.get("ok", false)) and sim.company.money == 1000.0, "A5 an occupied plot is refused for free")
	var locked_plot: Dictionary = sim.layout.build_on_plot("g", "boat_shed")
	_assert(not bool(locked_plot.get("ok", false)) and sim.company.money == 1000.0, "A5 plot G is locked at the Dock tier")
	var too_high: Dictionary = sim.layout.build_on_plot("f", "cannery")
	_assert(not bool(too_high.get("ok", false)) and sim.company.money == 1000.0, "A5 a Port building is refused at the Dock tier")
	var starter: Dictionary = sim.layout.build_on_plot("f", "office")
	_assert(not bool(starter.get("ok", false)), "A5 a starter building cannot be built again")

	# Tier upgrade: reputation and chapter boundaries, exact money, berths
	var t: HarborSim = HarborSim.new(53)
	t.autosave_enabled = false
	t.unlocks.open_all()
	var reqs: Array[Dictionary] = t.layout.get_tier_requirements(2)
	var req_chapter: String = ""
	var req_rep: float = 0.0
	var req_money: float = 0.0
	for r: Dictionary in reqs:
		match str(r["kind"]):
			"chapter":
				req_chapter = str(r["required"])
			"reputation":
				req_rep = float(r["required"])
			"money":
				req_money = float(r["required"])
	_assert(req_chapter == "ch1" and req_rep > 0.0 and req_money == 3000.0, "A5 the Dock needs chapter ch1, reputation and $3000 (%s, %.1f, %.0f)" % [req_chapter, req_rep, req_money])
	t.company.money = req_money
	t.company.reputation = req_rep
	t.story.chapter = "prologue"
	_assert(not bool(t.layout.start_tier_upgrade().get("ok", false)) and t.company.money == req_money, "A5 money and reputation without the chapter do not buy the Dock")
	t.story.chapter = req_chapter
	t.company.reputation = req_rep - 0.01
	_assert(not bool(t.layout.start_tier_upgrade().get("ok", false)) and t.company.money == req_money, "A5 reputation 0.01 short does not buy the Dock")
	t.company.reputation = req_rep
	var berths_before: int = t.fleet.get_max_berths()
	var go: Dictionary = t.layout.start_tier_upgrade()
	_assert(bool(go.get("ok", false)) and t.company.money == 0.0 and t.layout.is_constructing(), "A5 the Dock starts with chapter, rep and money exactly on the line")
	var days: int = int(t.layout.get_construction().get("days_left", 0))
	_assert(days > 0, "A5 construction takes days")
	for i in days - 1:
		t.layout.tick_day()
	_assert(t.layout.tier == 1 and t.layout.is_constructing(), "A5 the tier is unchanged one day before the end")
	t.layout.tick_day()
	_assert(t.layout.tier == 2 and not t.layout.is_constructing(), "A5 the Dock opens on the last day")
	_assert(t.fleet.get_max_berths() >= berths_before, "A5 berths never shrink with a tier")
	var again: Dictionary = t.layout.start_tier_upgrade()
	_assert(not bool(again.get("ok", false)) and t.layout.tier == 2, "A5 a second upgrade right after is refused for the missing chapter, rep or money")


func _a7b_quests() -> void:
	var sim: HarborSim = _rich_sim(72)
	sim.story.chapter = "finale"
	sim.inventory.cold_store.clear()
	var def: Dictionary = {
		"id": "qa_q", "type": "request", "title": "QA haddock", "objectives": [
			{"id": "obj", "kind": "deliver", "label": "Sell 5 haddock", "buyer_id": "auction", "species_id": "haddock", "target": 5, "metric": "count", "min_grade": "B"},
		],
		"deadline_days": 3, "rewards": {"money": 100, "know_how": 2, "reputation": 0.0},
	}
	var day0: int = sim.calendar.total_days
	_assert(sim.quests.activate_quest("qa_q", def), "A7 a custom quest activates")
	_assert(not sim.quests.activate_quest("qa_q", def), "A7 the same quest cannot be activated twice")
	var view: Dictionary = sim.quests.get_quest_view("qa_q")
	_assert(int(view["deadline_day"]) == day0 + 3, "A7 the deadline is day0 + 3")
	# wrong buyer / species / grade do not count
	var wrong_buyer: Dictionary = _crate(sim, "haddock", "A", 4, 3)
	sim.inventory.cold_store.append(wrong_buyer)
	sim.market.sell_item(int(wrong_buyer["id"]), "wholesaler")
	var wrong_sp: Dictionary = _crate(sim, "cod", "A", 4, 3)
	sim.inventory.cold_store.append(wrong_sp)
	sim.market.sell_item(int(wrong_sp["id"]), "auction")
	var wrong_grade: Dictionary = _crate(sim, "haddock", "C", 4, 3)
	sim.inventory.cold_store.append(wrong_grade)
	sim.market.sell_item(int(wrong_grade["id"]), "auction")
	var prog: float = float((sim.quests.quest_states["qa_q"] as Dictionary)["progress"]["obj"])
	_assert(prog == 0.0, "A7 wrong buyer, wrong species and too-low grade add no progress (%.1f)" % prog)
	var part: Dictionary = _crate(sim, "haddock", "A", 4, 3)
	sim.inventory.cold_store.append(part)
	sim.market.sell_item(int(part["id"]), "auction")
	_assert(sim.quests.get_quest_state("qa_q") == "active" and float((sim.quests.quest_states["qa_q"] as Dictionary)["progress"]["obj"]) == 4.0, "A7 4 of 5 haddock leaves the quest active")
	var money_before: float = sim.company.money
	var kh_before: int = sim.company.know_how
	var last: Dictionary = _crate(sim, "haddock", "B", 1, 3)
	sim.inventory.cold_store.append(last)
	var sold: Dictionary = sim.market.sell_item(int(last["id"]), "auction")
	_assert(sim.quests.get_quest_state("qa_q") == "completed", "A7 the 5th haddock completes the quest")
	_assert(absf((sim.company.money - money_before) - (float(sold["net"]) + 100.0)) < 0.011 and sim.company.know_how == kh_before + 2, "A7 the reward is exactly $100 and 2 know-how on top of the sale")
	var m2: float = sim.company.money
	var extra: Dictionary = _crate(sim, "haddock", "A", 5, 3)
	sim.inventory.cold_store.append(extra)
	var sold2: Dictionary = sim.market.sell_item(int(extra["id"]), "auction")
	_assert(absf((sim.company.money - m2) - float(sold2["net"])) < 0.011, "A7 the reward is not paid a second time")
	for _i in 6:
		sim.calendar.total_days += 1
		sim.quests.tick_day()
	_assert(sim.quests.get_quest_state("qa_q") == "completed", "A7 a completed quest never expires")

	# Deadline: alive on day n-1 and day n, expired on n+1; nothing counts after expiry
	var d: HarborSim = _rich_sim(73)
	d.story.chapter = "finale"
	var dl_def: Dictionary = def.duplicate(true)
	dl_def["id"] = "qa_dl"
	var t0: int = d.calendar.total_days
	d.quests.activate_quest("qa_dl", dl_def)
	var dl: int = t0 + 3
	d.calendar.total_days = dl - 1
	d.quests.tick_day()
	_assert(d.quests.get_quest_state("qa_dl") == "active", "A7 alive on the day before the deadline")
	d.calendar.total_days = dl
	d.quests.tick_day()
	_assert(d.quests.get_quest_state("qa_dl") == "active", "A7 alive on the deadline day itself")
	d.calendar.total_days = dl + 1
	var mm: float = d.company.money
	d.quests.tick_day()
	_assert(d.quests.get_quest_state("qa_dl") == "expired" and d.company.money == mm, "A7 expired the day after, with no reward and no charge")
	var late: Dictionary = _crate(d, "haddock", "A", 9, 3)
	d.inventory.cold_store.append(late)
	d.market.sell_item(int(late["id"]), "auction")
	_assert(d.quests.get_quest_state("qa_dl") == "expired", "A7 a sale after expiry does not revive the quest")
	_assert(d.quests.activate_quest("qa_dl", dl_def), "A7 an expired request can be taken again")

	# Contracts: sign, deliver, payout on the due day, breach, wrong goods
	var c: HarborSim = _rich_sim(74)
	c.story.chapter = "finale"
	c.inventory.cold_store.clear()
	var cid: String = "ctr_auction_sardine"
	var rule: String = c.quests.contract_block_reason(cid)
	_assert(rule == "", "A7 the sardine contract can be signed (%s)" % rule)
	var signed: Dictionary = c.quests.sign_contract(cid)
	_assert(bool(signed.get("ok", false)), "A7 the contract signs")
	_assert(not bool(c.quests.sign_contract(cid).get("ok", false)) and c.quests.active_contracts.size() == 1, "A7 the same contract cannot be signed twice")
	_assert(not bool(c.quests.sign_contract("ctr_nope").get("ok", false)), "A7 an unknown contract is refused")
	var t_sign: int = c.calendar.total_days
	var due: int = int((c.quests.active_contracts[0] as Dictionary)["due_day"])
	_assert(due == t_sign + 7, "A7 the first delivery is due 7 days after signing")
	var wrong: Dictionary = _crate(c, "herring", "A", 5, 3)
	c.inventory.cold_store.append(wrong)
	c.market.sell_item(int(wrong["id"]), "auction")
	var wrong_b: Dictionary = _crate(c, "sardine", "A", 5, 3)
	c.inventory.cold_store.append(wrong_b)
	c.market.sell_item(int(wrong_b["id"]), "wholesaler")
	_assert(int((c.quests.active_contracts[0] as Dictionary)["delivered"]) == 0, "A7 wrong species or buyer is not a delivery")
	var four: Dictionary = _crate(c, "sardine", "C", 4, 3)
	c.inventory.cold_store.append(four)
	c.market.sell_item(int(four["id"]), "auction")
	_assert(int((c.quests.active_contracts[0] as Dictionary)["delivered"]) == 4, "A7 4 sardines is 4 of 5 delivered (any grade counts)")
	c.calendar.total_days = due - 1
	var rep_a: float = c.company.reputation
	var mon_a: float = c.company.money
	c.quests.tick_day()
	_assert(c.quests.active_contracts.size() == 1 and c.company.money == mon_a, "A7 nothing happens the day before the due day")
	var fifth: Dictionary = _crate(c, "sardine", "A", 1, 3)
	c.inventory.cold_store.append(fifth)
	c.market.sell_item(int(fifth["id"]), "auction")
	c.calendar.total_days = due
	var mon_b: float = c.company.money
	c.quests.tick_day()
	_assert(absf((c.company.money - mon_b) - 95.0) < 0.011, "A7 5 of 5 on the due day pays $95")
	_assert(int((c.quests.active_contracts[0] as Dictionary)["cycles_done"]) == 1 and int((c.quests.active_contracts[0] as Dictionary)["delivered"]) == 0, "A7 the next cycle starts clean")
	_assert(int((c.quests.active_contracts[0] as Dictionary)["due_day"]) == due + 7, "A7 the next delivery is due 7 days later")
	_assert(c.company.reputation >= rep_a, "A7 a delivered cycle never costs reputation")
	# breach: due day passes with 4 of 5
	var part4: Dictionary = _crate(c, "sardine", "A", 4, 3)
	c.inventory.cold_store.append(part4)
	c.market.sell_item(int(part4["id"]), "auction")
	c.calendar.total_days = due + 7
	var rep_b: float = c.company.reputation
	var mon_c: float = c.company.money
	c.quests.tick_day()
	_assert(c.quests.contracts_breached == 1 and c.quests.active_contracts.is_empty(), "A7 4 of 5 on the due day is a breach and ends the contract")
	_assert(absf((rep_b - c.company.reputation) - 0.2) < 0.011 and c.company.money == mon_c, "A7 a breach costs 0.2 reputation and no money")
	_assert(c.quests.contracts_completed == 0, "A7 a breached contract is not counted as completed")
	# A finished contract is paid once more only through its cycles
	_assert(bool(c.quests.sign_contract(cid).get("ok", false)), "A7 a breached contract can be signed again")


func _a8b_save_states() -> void:
	# Save mid-ferry
	var sim: HarborSim = _rich_sim(82)
	sim.branches.unlock_branch("saltbridge")
	sim.inventory.cold_store.clear()
	var c1: Dictionary = _crate(sim, "cod", "A", 4, 6)
	var c2: Dictionary = _crate(sim, "haddock", "B", 3, 6)
	sim.inventory.cold_store.append(c1)
	sim.inventory.cold_store.append(c2)
	var ship: Dictionary = sim.freight.ship("skarra", "saltbridge", [int(c1["id"]), int(c2["id"])])
	_assert(bool(ship.get("ok", false)), "A8 a ferry load leaves")
	sim.events.pending_event.clear()
	var copy: HarborSim = _clone(sim)
	_assert(copy.freight.shipments.size() == sim.freight.shipments.size(), "A8 a ferry in transit survives a save")
	_assert(copy.freight.fish_in_transit("saltbridge") == 7, "A8 the fish in transit are still counted after a load")
	for _i in 5:
		sim.tick_day()
		copy.tick_day()
	var sa: SimHarbor = sim.get_harbor("saltbridge")
	var sb: SimHarbor = copy.get_harbor("saltbridge")
	_assert(sa.inventory.cold_store.size() == sb.inventory.cold_store.size() and sa.inventory.cold_store.size() > 0, "A8 the ferry load arrives in both the live and the loaded game")
	var grades_a: String = ",".join(PackedStringArray(sa.inventory.cold_store.map(func(x: Dictionary) -> String: return "%s%d%d" % [x["grade"], int(x["qty"]), int(x["days_until_spoil"])])))
	var grades_b: String = ",".join(PackedStringArray(sb.inventory.cold_store.map(func(x: Dictionary) -> String: return "%s%d%d" % [x["grade"], int(x["qty"]), int(x["days_until_spoil"])])))
	_assert(grades_a == grades_b, "A8 the crates arrive with the same grade and clock (%s vs %s)" % [grades_a, grades_b])

	# Save mid-build
	var b: HarborSim = _rich_sim(83)
	b.story.chapter = "finale"
	b.company.money = 20000.0
	_assert(bool(b.layout.start_tier_upgrade().get("ok", false)), "A8 a Dock upgrade starts")
	b.tick_day()
	b.events.pending_event.clear()
	var bc: HarborSim = _clone(b)
	_assert(bc.layout.is_constructing() and int(bc.layout.get_construction()["days_left"]) == int(b.layout.get_construction()["days_left"]), "A8 construction in progress survives a save with the same days left")
	for _i in 12:
		b.tick_day()
		bc.tick_day()
	_assert(b.layout.tier == bc.layout.tier and b.layout.tier == 2, "A8 both games finish the Dock")

	# Save from a branch view
	var v: HarborSim = _rich_sim(84)
	v.branches.unlock_branch("saltbridge")
	v.set_view_harbor("saltbridge")
	var bh: SimHarbor = v.get_harbor("saltbridge")
	bh.inventory.cold_store.append(_crate(v, "cod", "A", 2, 4))
	v.events.pending_event.clear()
	var vc: HarborSim = _clone(v)
	_assert(vc.is_home_view(), "A8 a save made from a branch view loads on the home harbor")
	_assert(vc.get_harbor("saltbridge").inventory.cold_store.size() == 1, "A8 the branch keeps its crate")
	_assert(vc.inventory == vc.home.inventory, "A8 the active inventory is the home one after the load")
	for _i in 6:
		v.tick_day()
		vc.tick_day()
	_assert(absf(v.company.money - vc.company.money) < 1.0, "A8 branch-view save and live game agree after 6 days (%.2f vs %.2f)" % [v.company.money, vc.company.money])

	# 30 days live vs loaded
	var live: HarborSim = _rich_sim(85)
	live.branches.unlock_branch("saltbridge")
	for i in 3:
		live.crew.refresh_hiring_pool(i)
		if not live.crew.hiring_pool.is_empty():
			live.crew.hire_staff(str(live.crew.hiring_pool[0]["id"]))
	live.plan_trip("harbor_shallows", "", "crew")
	for _i in 9:
		live.tick_day()
	live.events.pending_event.clear()
	var loaded: HarborSim = _clone(live)
	for day in 30:
		live.events.pending_event.clear()
		loaded.events.pending_event.clear()
		live.tick_day()
		loaded.tick_day()
		if live.needs_owner_sea_day():
			live.auto_owner_sea_day()
		if loaded.needs_owner_sea_day():
			loaded.auto_owner_sea_day()
		if absf(live.company.money - loaded.company.money) > 5.0:
			_assert(false, "A8 live and loaded money diverge on day %d (%.2f vs %.2f)" % [day, live.company.money, loaded.company.money])
			break
	_assert(live.calendar.total_days == loaded.calendar.total_days, "A8 both games are on the same day after 30 days")
	_assert(live.inventory.cold_store.size() == loaded.inventory.cold_store.size(), "A8 the stores match after 30 days (%d vs %d)" % [live.inventory.cold_store.size(), loaded.inventory.cold_store.size()])
	_assert(live.crew.hired_staff.size() == loaded.crew.hired_staff.size(), "A8 the crew sizes match after 30 days")


func _clone(sim: HarborSim) -> HarborSim:
	var data: Dictionary = _norm(sim.to_dict())
	var copy: HarborSim = HarborSim.new(1)
	copy.autosave_enabled = false
	copy.unlocks.open_all()
	copy.from_dict(data)
	return copy


func _a10b_fishing_more() -> void:
	var c: FishingController = FishingController.new()
	root.add_child(c)
	c.set_process(false)
	var sessions: Array[int] = [0]
	c.session_completed.connect(func(_r: CatchResult) -> void: sessions[0] += 1)
	c.start({"mode": "pier", "seed": 9, "duration": 120.0, "fish_count": 0})
	c.tick(1.0)
	c.set_aim_target(c.origin + Vector3(0.0, 0.0, 13.0))
	c.release_cast(c.sweet_power())
	var guard: int = 0
	while c.state == FishingController.State.CAST and guard < 400:
		c.tick(0.05)
		guard += 1
	_assert(c.state == FishingController.State.RETRIEVE, "A10 the cast lands in RETRIEVE")
	# Early strike: pressing while the fish only nibbles
	var fish: FishAgent = FishAgent.new(c.db.get_by_id("cod"), 3.0)
	fish.school = {"members": 1}
	fish.pos = c.origin + Vector3(0.0, -1.0, 8.0)
	c.pond.agents.append(fish)
	c.biter = fish
	fish.set_state(FishAgent.State.NIBBLE)
	var log0: int = c.result.strike_log.size()
	c.primary_pressed()
	_assert(c.result.strike_log.size() == log0 + 1 and float(c.result.strike_log[c.result.strike_log.size() - 1]) == -1.0, "A10 pressing during a nibble logs one early strike")
	_assert(c.biter == null and c.state == FishingController.State.RETRIEVE and c.fight == null, "A10 an early strike loses the fish but not the cast")
	c.lure.release()
	# Late strike: the window closes before the press
	var lost0: int = c.result.lost_fish
	var late_fish: FishAgent = FishAgent.new(c.db.get_by_id("cod"), 3.0)
	late_fish.school = {"members": 1}
	late_fish.pos = c.origin + Vector3(0.0, -1.0, 8.0)
	c.pond.agents.append(late_fish)
	c.biter = late_fish
	late_fish.set_state(FishAgent.State.FOLLOW)
	c._set_state(FishingController.State.STRIKE)
	c.tick(0.05)
	_assert(c.result.lost_fish == lost0 + 1 and c.state == FishingController.State.RETRIEVE, "A10 a missed strike window counts one lost fish and goes back to RETRIEVE")
	# Pressing STRIKE with no fish is harmless
	c._set_state(FishingController.State.STRIKE)
	c.biter = null
	c.primary_pressed()
	_assert(c.fight == null, "A10 striking at nothing starts no fight")
	c._set_state(FishingController.State.RETRIEVE)
	c.queue_free()

	# The day ends in the middle of a fight: the last fish decides, then exactly one summary
	var e: FishingController = FishingController.new()
	root.add_child(e)
	e.set_process(false)
	var done: Array[int] = [0]
	e.session_completed.connect(func(_r: CatchResult) -> void: done[0] += 1)
	e.start({"mode": "pier", "seed": 5, "duration": 120.0, "fish_count": 0})
	e.tick(1.0)
	e.set_aim_target(e.origin + Vector3(0.0, 0.0, 13.0))
	e.release_cast(e.sweet_power())
	while e.state == FishingController.State.CAST:
		e.tick(0.05)
	e.recall()
	var f2: FishAgent = FishAgent.new(e.db.get_by_id("cod"), 3.0)
	f2.school = {"members": 1}
	f2.pos = e.origin + Vector3(0.0, -2.0, 10.0)
	e.pond.agents.append(f2)
	e.biter = f2
	e._strike()
	e.remaining = 0.2
	for _i in 30:
		e.tick(0.02)
	_assert(e._last_fish_only or e.state != FishingController.State.FIGHT, "A10 the time running out mid-fight lets the last fish finish")
	var ticks: int = 0
	while e.state != FishingController.State.SUMMARY and ticks < 60 * 40:
		var fi: FishFight = e.fight
		if e.state == FishingController.State.FIGHT and fi != null:
			e.reel_held = fi.tension < (fi.safe_band.x + fi.safe_band.y) * 0.5
		elif e.state == FishingController.State.RESULT:
			e.primary_pressed()
		e.tick(1.0 / 60.0)
		ticks += 1
	_assert(e.state == FishingController.State.SUMMARY, "A10 the session reaches the summary after the last fish")
	_assert(done[0] == 1, "A10 the session completes exactly once (%d)" % done[0])
	e.tick(1.0)
	e.finish()
	_assert(done[0] == 1, "A10 finishing again does not complete it twice (%d)" % done[0])
	e.queue_free()

	# No lures in the box: the free spoon is used and a cast still works
	var n: FishingController = FishingController.new()
	root.add_child(n)
	n.set_process(false)
	n.start({"mode": "pier", "seed": 5, "duration": 120.0, "fish_count": 0, "tackle": {"stock": {}, "wear": {}}})
	n.tick(1.0)
	_assert(n.lure != null and n.lure.id() == "spoon", "A10 an empty tackle box fishes with the free spoon")
	n.set_aim_target(n.origin + Vector3(0.0, 0.0, 13.0))
	n.release_cast(n.sweet_power())
	_assert(n.state == FishingController.State.CAST, "A10 a cast with an empty box still goes out")
	n.queue_free()


func _a11b_aquarium() -> void:
	var sim: HarborSim = _rich_sim(112)
	var no_aq: Dictionary = sim.aquarium.stock_tank(0, 1)
	_assert(not bool(no_aq.get("ok", false)), "A11 the aquarium must be built before it is stocked")
	_assert(sim.aquarium.forecast_visitors()["income"] == 0.0, "A11 a closed aquarium forecasts no income")
	sim.town.set_project_open("aquarium", true)
	_assert(sim.aquarium.is_open(), "A11 the aquarium is open")
	var m0: float = sim.company.money
	sim.aquarium.tick_day()
	_assert(sim.company.money == m0 and sim.aquarium.daily_income == 0.0 and sim.aquarium.daily_visitors == 0, "A11 empty tanks bring no visitors and no income")
	sim.inventory.cold_store.clear()
	var dead: Dictionary = _crate(sim, "cod", "A", 3, 3)
	sim.inventory.cold_store.append(dead)
	var r_dead: Dictionary = sim.aquarium.stock_tank(0, int(dead["id"]))
	_assert(not bool(r_dead.get("ok", false)) and sim.inventory.cold_store.size() == 1 and int(sim.inventory.cold_store[0]["qty"]) == 3, "A11 a crate that is not alive is refused and keeps its fish")
	var live_crate: Dictionary = _crate(sim, "cod", "A", 3, 3)
	live_crate["alive"] = true
	sim.inventory.cold_store.clear()
	sim.inventory.cold_store.append(live_crate)
	var cap: int = sim.aquarium.tank_capacity
	for bad: int in [-1, cap, cap + 5]:
		var rb: Dictionary = sim.aquarium.stock_tank(bad, int(live_crate["id"]))
		_assert(not bool(rb.get("ok", false)) and int(sim.inventory.cold_store[0]["qty"]) == 3, "A11 tank slot %d is invalid and the fish stay" % bad)
	_assert(not bool(sim.aquarium.stock_tank(0, 424242).get("ok", false)), "A11 an unknown crate is refused")
	var fc0: Dictionary = sim.aquarium.forecast_visitors()
	_assert(float(fc0["income"]) == 0.0 and int(fc0["visitors"]) == 0, "A11 still no visitors with every tank empty")
	var s1: Dictionary = sim.aquarium.stock_tank(0, int(live_crate["id"]))
	_assert(bool(s1.get("ok", false)) and int(sim.inventory.cold_store[0]["qty"]) == 2, "A11 stocking takes exactly one fish from the crate")
	var fc1: Dictionary = sim.aquarium.forecast_visitors()
	_assert(int(fc1["visitors"]) >= 1 and float(fc1["income"]) > 0.0, "A11 one fish in a tank brings visitors")
	var s2: Dictionary = sim.aquarium.stock_tank(0, int(live_crate["id"]))
	_assert(bool(s2.get("ok", false)) and bool(s2.get("swapped", false)) and int(sim.inventory.cold_store[0]["qty"]) == 1, "A11 stocking the same tank again swaps the fish (the first one is gone)")
	var s3: Dictionary = sim.aquarium.stock_tank(1, int(live_crate["id"]))
	_assert(bool(s3.get("ok", false)) and sim.inventory.cold_store.is_empty(), "A11 the last fish removes the empty crate")
	var s4: Dictionary = sim.aquarium.stock_tank(2, int(live_crate["id"]))
	_assert(not bool(s4.get("ok", false)), "A11 the same crate cannot be stocked again once it is gone")
	_assert(sim.aquarium.filled_tank_count() == 2, "A11 two tanks are filled")
	var fc: Dictionary = sim.aquarium.forecast_visitors()
	var before_money: float = sim.company.money
	var before_total: float = sim.aquarium.total_income
	sim.aquarium.tick_day()
	_assert(absf(sim.company.money - before_money - sim.aquarium.daily_income) < 0.011 and sim.aquarium.daily_income > 0.0, "A11 the day's income is exactly what was paid")
	_assert(absf(sim.aquarium.total_income - before_total - sim.aquarium.daily_income) < 0.011, "A11 the lifetime total grows by the same amount")
	var drift: float = absf(float(fc["income"]) - sim.aquarium.daily_income)
	_assert(drift <= float(fc["income"]) * 0.35 + 0.01, "A11 the forecast is within 35%% of the real day (%.2f vs %.2f)" % [float(fc["income"]), sim.aquarium.daily_income])
	_assert(bool(sim.aquarium.release_tank(0).get("ok", false)) and not bool(sim.aquarium.release_tank(0).get("ok", false)), "A11 a tank can be emptied once")
	_assert(not bool(sim.aquarium.release_tank(-1).get("ok", false)) and not bool(sim.aquarium.release_tank(cap).get("ok", false)), "A11 releasing an invalid slot is refused")
	# Forecast and save round trip
	sim.events.pending_event.clear()
	var copy: HarborSim = _clone(sim)
	_assert(absf(float(copy.aquarium.forecast_visitors()["income"]) - float(sim.aquarium.forecast_visitors()["income"])) < 0.01, "A11 a loaded game forecasts the same income")


# --- A13 compact random-run fuzz ---

func _a13_fuzz() -> void:
	var first: int = 1
	var last: int = 3
	var days: int = 40
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() >= 3:
		first = int(args[0])
		last = int(args[1])
		days = int(args[2])
	for seed_val in range(first, last + 1):
		_fuzz_one(seed_val, days)


func _fuzz_one(seed_val: int, days: int) -> void:
	var sim: HarborSim = _rich_sim(seed_val) if seed_val % 2 == 0 else HarborSim.new(seed_val)
	sim.autosave_enabled = false
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val * 7919
	var ground_ids: Array = sim.fleet.grounds_by_id.keys()
	for day in days:
		for _n in 3:
			_fuzz_action(sim, rng, ground_ids)
		sim.tick_day()
		_fuzz_check(sim, seed_val, day)
		if day % 15 == 14:
			sim.events.pending_event.clear()
			var data: Dictionary = _norm(sim.to_dict())
			var copy: HarborSim = HarborSim.new(1)
			copy.autosave_enabled = false
			var ok: bool = copy.from_dict(data)
			_assert(ok and absf(copy.company.money - sim.company.money) < 0.01, "A13 seed %d day %d round trip keeps money" % [seed_val, day])


func _fuzz_action(sim: HarborSim, rng: RandomNumberGenerator, ground_ids: Array) -> void:
	var kind: int = rng.randi() % 9
	var money_before: float = sim.company.money
	match kind:
		0:
			var gid: String = str(ground_ids[rng.randi() % ground_ids.size()])
			var who: String = ["owner", "crew", "ghost"][rng.randi() % 3]
			var r: Dictionary = sim.plan_trip(gid, "", who)
			if not bool(r.get("ok", false)):
				_assert(sim.company.money == money_before, "A13 a refused trip costs nothing")
		1:
			sim.market.sell_all_best_price()
		2:
			if not sim.crew.hiring_pool.is_empty():
				var cand: Dictionary = sim.crew.hiring_pool[rng.randi() % sim.crew.hiring_pool.size()]
				var r2: Dictionary = sim.crew.hire_staff(str(cand["id"]))
				if not bool(r2.get("ok", false)):
					_assert(sim.company.money == money_before, "A13 a refused hire costs nothing")
		3:
			var r3: Dictionary = sim.layout.start_tier_upgrade()
			if not bool(r3.get("ok", false)):
				_assert(sim.company.money == money_before, "A13 a refused upgrade costs nothing")
		4:
			if not sim.events.pending_event.is_empty():
				sim.events.resolve_event(rng.randi() % 3 - 1)
		5:
			var r5: Dictionary = sim.fleet.buy_boat(["skiff", "cutter", "nope"][rng.randi() % 3])
			if not bool(r5.get("ok", false)):
				_assert(sim.company.money == money_before, "A13 a refused boat purchase costs nothing")
		6:
			if not sim.inventory.cold_store.is_empty():
				var item: Dictionary = sim.inventory.cold_store[0]
				var b: Dictionary = sim.market.buyers[rng.randi() % sim.market.buyers.size()]
				sim.market.sell_item(int(item["id"]), str(b["id"]))
		7:
			var r7: Dictionary = sim.freight.ship("skarra", "saltbridge", [rng.randi() % 50])
			if not bool(r7.get("ok", false)):
				_assert(sim.company.money == money_before, "A13 a refused shipment costs nothing")
		_:
			if sim.needs_owner_sea_day():
				sim.auto_owner_sea_day()


func _fuzz_check(sim: HarborSim, seed_val: int, day: int) -> void:
	var tag: String = "A13 seed %d day %d" % [seed_val, day]
	_assert(is_finite(sim.company.money), tag + " money is finite")
	_assert(sim.company.reputation >= 0.0 and sim.company.reputation <= SimCompany.MAX_REPUTATION, tag + " reputation in range")
	var seen: Dictionary = {}
	for h: SimHarbor in sim.get_harbors():
		for list: Array[Dictionary] in [h.inventory.cold_store, h.inventory.smoked_stock]:
			for item: Dictionary in list:
				var cid: int = int(item["id"])
				_assert(not seen.has(cid), tag + " crate id %d is in one place only" % cid)
				seen[cid] = true
				_assert(int(item["qty"]) > 0, tag + " no empty crates")
	var owner_trips: int = 0
	for h: SimHarbor in sim.get_harbors():
		for t: Dictionary in h.fleet.trips:
			if str(t.get("skipper_id", t.get("skipper", ""))) == "owner":
				owner_trips += 1
	# Two owner trips at one harbor is the known defect QA-A-01; only more than the boat count is checked here.
	_assert(owner_trips <= 3, tag + " owner trips stay bounded")


func _finish() -> void:
	DirAccess.remove_absolute(SaveGame.save_dir + "/slot_1.json")
	if _failures.is_empty():
		print("QA_EDGES_OK: %d checks passed" % _checks)
		root.get_node("App").call("quit", 0)
	else:
		print("QA_EDGES_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		for f in _failures:
			print(" - ", f)
		root.get_node("App").call("quit", 1)

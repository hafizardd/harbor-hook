extends SceneTree
## Headless M10 balance gate (#44): a deterministic 30-day mid-game run of
## modeled "good hand" pier sessions against crew trips from the same save.
## Gate: hand earns at least 1.2x the crew's net, and the crew still profits.
## Run: godot --headless --path game -s res://tests/verify_m10_balance.gd

const DAYS: int = 30
const HAND_FISH_PER_DAY: int = 6
const AUTO_GROUND := "kelp_trench"
const HAND_GROUND := "harbor_shallows"

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	var hand := _midgame(3001)
	var auto := _midgame(3002)
	var hand_start := hand.money
	var auto_start := auto.money
	var hand_fish := 0
	var auto_revenue := 0.0
	var hand_revenue := 0.0

	for day in DAYS:
		# --- Hand: one good pier session every day, sold at the best buyer. ---
		var session := _hand_session(hand, day)
		hand_fish += session.catches.size()
		hand.ingest_catch_result(session)
		hand.tackle.apply_session(session)
		if int(hand.tackle.stock.get("spoon", 0)) < 2:
			hand.tackle.buy_lure("spoon")
		hand_revenue += _sell_all(hand)
		hand.tick_day()

		# --- Auto: the crew sails whenever the boat is home. ---
		if auto.active_trip.is_empty():
			var plan := auto.plan_trip(AUTO_GROUND, "", "crew")
			if not bool(plan.get("ok", false)):
				auto.plan_trip("harbor_shallows", "", "crew")
		auto.tick_day()
		auto_revenue += _sell_all(auto)

	hand_revenue += _sell_all(hand)
	auto_revenue += _sell_all(auto)
	var hand_gain := hand.money - hand_start
	var auto_gain := auto.money - auto_start
	var ratio := hand_gain / auto_gain if absf(auto_gain) > 0.001 else 0.0

	print("M10_BALANCE_COMPARISON: hand=$%.2f auto=$%.2f ratio=%.2fx | hand/day=$%.2f auto/day=$%.2f | auto profit=$%.2f trips=%d | hand fish=%d" % [
		hand_gain, auto_gain, ratio, hand_gain / float(DAYS), auto_gain / float(DAYS),
		auto_gain, auto.fleet.trips_launched, hand_fish,
	])
	print("M10_BALANCE_REVENUE: hand sales=$%.2f auto sales=$%.2f | hand cash=$%.2f auto cash=$%.2f" % [
		hand_revenue, auto_revenue, hand.money, auto.money,
	])

	_assert(auto_gain > 0.0, "auto crew trips stay profitable ($%.2f)" % auto_gain)
	_assert(hand_gain > 0.0, "hand sessions earn money ($%.2f)" % hand_gain)
	_assert(hand_gain >= auto_gain * 1.2, "hand earns at least 1.2x auto (%.2fx)" % ratio)
	_assert(ratio < 12.0, "the hand-vs-auto gap stays a sane sanity bound (%.2fx)" % ratio)
	_assert(hand_fish > DAYS * 4, "the modeled hand sessions land a real haul (%d fish)" % hand_fish)
	_finish()


## A mid-game save: three crew, tier-2/3 gear, most boat parts, Trader perks.
func _midgame(seed_val: int) -> HarborSim:
	var sim := HarborSim.new(seed_val)
	sim.unlocks.open_all()
	sim.autosave_enabled = false
	sim.company.money = 1200.0
	sim.company.reputation = 1.5
	sim.know_how = 20
	sim.company.owner_xp = 6080 # level 20: the perk tree is available
	sim.hire_staff("mira_solis")
	sim.hire_staff("tomas_reed")
	sim.hire_staff("owen_hale")
	sim.gear.tiers["rod"] = 3
	sim.gear.tiers["reel"] = 2
	sim.gear.tiers["line"] = 3
	for slot: String in SimFleet.PART_SLOTS:
		sim.fleet.parts[slot] = 2 if slot != "lights" else 1
	sim.layout.bait_station_unlocked = true
	for id: String in ["haggler", "sharp_dealer", "hand_tag", "premium_contact"]:
		sim.angler.buy_perk(id)
	return sim


## A modeled "good hand" session: six pier fish, rarity-weighted like the live
## pond, a mixed handling score and one lure lost every fourth day.
func _hand_session(sim: HarborSim, day: int) -> CatchResult:
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.rng.seed + day * 97
	var pool := sim.species_db.filter("", sim.get_season(), true, HAND_GROUND)
	if pool.is_empty():
		pool = sim.species_db.filter("", "", true, HAND_GROUND)
	var res := CatchResult.new()
	res.location = HAND_GROUND
	res.season = sim.get_season()
	res.bait_used = HAND_FISH_PER_DAY
	for i in HAND_FISH_PER_DAY:
		var sp: Dictionary = _weighted_pick(pool, rng)
		var weight := float(sp.get("base_weight_kg", 1.0)) * rng.randf_range(0.85, 1.25)
		res.add_hand_catch(sp, {
			"weight_kg": weight,
			"handling": rng.randf_range(0.15, 0.95),
			"lure_id": "spoon",
			"ice_box_tier": int(sim.fleet.part_stats()["ice_box_tier"]),
		})
	res.lure_uses = {"spoon": HAND_FISH_PER_DAY}
	if day % 4 == 3:
		res.lures_lost = 1
		res.lost_lure_ids = ["spoon"]
	return res


## The same rarity weighting FishPond uses, so the hand model does not fish a
## uniform catalogue.
func _weighted_pick(pool: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	var total := 0.0
	for sp in pool:
		total += float(FishPond.RARITY_SPAWN_WEIGHT.get(SpeciesDB.rarity_of(sp), 1.0))
	var roll := rng.randf() * total
	for sp in pool:
		roll -= float(FishPond.RARITY_SPAWN_WEIGHT.get(SpeciesDB.rarity_of(sp), 1.0))
		if roll <= 0.0:
			return sp
	return pool.back()


## Sells every cold-store crate to the highest legal quote. Demand and buyer
## pressure are the live market's, so flooding a buyer has its real cost.
func _sell_all(sim: HarborSim) -> float:
	var revenue := 0.0
	var ids: Array[int] = []
	for crate in sim.cold_store:
		ids.append(int(crate["id"]))
	for cid in ids:
		var best_id := ""
		var best_net := -1.0
		for buyer in sim.buyers:
			var bid := str(buyer.get("id", ""))
			var quote := sim.quote_sale(cid, bid, false)
			if bool(quote.get("ok", false)) and float(quote["net"]) > best_net:
				best_net = float(quote["net"])
				best_id = bid
		if best_id != "":
			var sale := sim.sell_item(cid, best_id, false)
			if bool(sale.get("ok", false)):
				revenue += float(sale["net"])
	return revenue


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M10 BALANCE ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M10_BALANCE_OK: all %d checks passed" % _checks)
		quit(0)
	else:
		printerr("M10_BALANCE_FAILED: %d failure(s)" % _failures.size())
		for f in _failures:
			printerr(" - " + f)
		quit(1)

extends SceneTree
## Headless M10 sim checks: gear, tackle/bait, angler perks, boat parts,
## hand-caught premiums, the Bait Station, Gunnar's master rod and saves.
## Run: godot --headless --path game -s res://tests/verify_m10_sim.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0
var _db: SpeciesDB


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_db = SpeciesDB.new()
	_check_gear()
	_check_master_rod()
	_check_tackle()
	_check_angler()
	_check_parts()
	_check_market_premium()
	_check_layout()
	_check_save()
	_finish()


func _check_gear() -> void:
	var sim := HarborSim.new(1001)
	sim.unlocks.open_all()
	sim.company.money = 5000.0
	_assert(sim.gear.tier("rod") == 1 and sim.gear.tier("reel") == 1 and sim.gear.tier("line") == 1, "gear starts at tier 1")
	_assert(sim.gear.next_tier("rod") == 2 and sim.gear.cost("rod") == 150, "rod tier 2 costs $150")
	_assert(sim.gear.cost("reel") == 120 and sim.gear.cost("line") == 60, "reel and line tier 2 costs")

	var base := sim.gear.stats()
	for key in ["cast_range", "reel_speed", "capacity", "drag", "line_strength", "band_bonus", "aim_steady", "stealth"]:
		_assert(base.has(key), "gear stats expose %s" % key)

	var rod_before := float(base["cast_range"])
	var bought := sim.gear.buy("rod")
	_assert(bool(bought.get("ok", false)) and sim.gear.tier("rod") == 2, "rod tier 2 buys (%s)" % str(bought))
	_assert(is_equal_approx(sim.company.money, 4850.0), "rod purchase deducts exactly $150")
	var rod2 := sim.gear.stats()
	_assert(float(rod2["cast_range"]) > rod_before, "tier 2 casts farther")
	_assert(float(rod2["band_bonus"]) > float(base["band_bonus"]), "tier 2 widens the band")

	# Every tier of every slot is measurably better on its own stat.
	for slot in SimGear.SLOTS:
		var prev: Dictionary = {}
		for t in range(1, 5):
			sim.gear.tiers[slot] = t
			var stats := sim.gear.stats()
			if not prev.is_empty():
				match slot:
					"rod":
						_assert(float(stats["cast_range"]) > float(prev["cast_range"]), "rod tier %d casts farther" % t)
						_assert(float(stats["band_bonus"]) > float(prev["band_bonus"]), "rod tier %d widens the band" % t)
						_assert(float(stats["aim_steady"]) > float(prev["aim_steady"]), "rod tier %d steadies aim" % t)
					"reel":
						_assert(float(stats["reel_speed"]) > float(prev["reel_speed"]), "reel tier %d reels faster" % t)
						_assert(float(stats["capacity"]) > float(prev["capacity"]), "reel tier %d holds more line" % t)
						_assert(float(stats["drag"]) > float(prev["drag"]), "reel tier %d has a stronger drag" % t)
					"line":
						_assert(float(stats["line_strength"]) > float(prev["line_strength"]), "line tier %d is stronger" % t)
			prev = stats
		sim.gear.tiers[slot] = 1
	# Only the fluoro leader is stealthy.
	sim.gear.tiers["line"] = 4
	_assert(float(sim.gear.stats()["stealth"]) > 0.1, "the fluoro leader lowers spook")
	sim.gear.tiers["line"] = 1

	# Gunnar's master rod is free once ten species are known.
	sim.gear.tiers["rod"] = 3
	sim.company.money = 5000.0
	var blocked := sim.gear.buy("rod")
	_assert(not bool(blocked.get("ok", false)) and str(blocked["reason"]).contains("10 species"), "rod tier 4 waits for Gunnar")
	_assert(sim.gear.tier("rod") == 3, "the blocked master rod does not buy")
	for sp_id: String in ["sardine", "mackerel", "bream", "cod", "squid", "herring", "flounder", "garfish", "sea_trout", "pollock"]:
		sim.inventory.discovered_species[sp_id] = true
	var claimed := sim.gear.buy("rod")
	_assert(bool(claimed.get("ok", false)) and sim.gear.tier("rod") == 4, "ten species unlock the master rod")
	_assert(is_equal_approx(sim.company.money, 5000.0), "the master rod is free")
	_assert(float(sim.gear.stats()["cast_range"]) > float(rod2["cast_range"]), "the master rod outcasts tier 2")

	# Save round-trip.
	var loaded := HarborSim.new(1002)
	loaded.unlocks.open_all()
	_assert(loaded.from_dict(sim.to_dict()), "gear save loads")
	_assert(loaded.gear.tier("rod") == 4 and loaded.gear.tier("reel") == 1, "gear tiers survive save/load")


func _check_master_rod() -> void:
	var sim := HarborSim.new(1010)
	sim.unlocks.open_all()
	_assert(not sim.quests.master_rod_ready(), "a fresh journal has no master rod")
	var goal := _goal(sim, "master_rod")
	_assert(not goal.is_empty() and not bool(goal.get("done", true)), "the master rod goal starts open")
	_assert(str(goal.get("label", "")).contains("(0/10)"), "the goal counts species (%s)" % str(goal.get("label", "")))

	for i in 9:
		sim.inventory.discovered_species["sp_%d" % i] = true
	sim.quests.get_goals()
	_assert(not sim.quests.master_rod_ready(), "nine species are not enough")
	var nine := _goal(sim, "master_rod")
	_assert(str(nine.get("label", "")).contains("(9/10)"), "the goal tracks progress (%s)" % str(nine.get("label", "")))

	sim.inventory.discovered_species["tenth"] = true
	_assert(sim.quests.master_rod_ready(), "ten species make the master rod ready")
	var done := _goal(sim, "master_rod")
	_assert(bool(done.get("done", false)), "the master rod goal closes at ten species")
	_assert(bool(sim.to_dict()["modules"]["quests"].get("master_rod", false)), "the master rod flag is saved")

	var loaded := HarborSim.new(1011)
	loaded.unlocks.open_all()
	_assert(loaded.from_dict(sim.to_dict()), "master rod save loads")
	_assert(loaded.quests.master_rod_ready(), "the master rod flag survives save/load")


func _check_tackle() -> void:
	var sim := HarborSim.new(1020)
	sim.unlocks.open_all()
	sim.company.money = 1000.0
	_assert(int(sim.tackle.stock.get("spoon", 0)) >= 3, "starter spoons are seeded")
	_assert(sim.tackle.lure_available("spoon") and sim.tackle.lure_available("jig") and sim.tackle.lure_available("shad"), "starter lures are available")
	_assert(not sim.tackle.lure_available("popper"), "the popper is earned, not starter")
	_assert(sim.tackle.bait_quality() == "cut" and sim.tackle.bait_total() >= 2, "a starter cut-bait pack exists")

	var spoon_before := int(sim.tackle.stock["spoon"])
	sim.tackle.wear["spoon"] = 0.6
	var buy := sim.tackle.buy_lure("spoon")
	_assert(bool(buy.get("ok", false)) and int(sim.tackle.stock["spoon"]) == spoon_before + 1, "buying a lure adds stock")
	_assert(is_equal_approx(float(sim.tackle.wear["spoon"]), 0.0), "buying a lure retires the stack's wear")
	_assert(is_equal_approx(sim.company.money, 992.0), "a spoon costs $8")
	_assert(not bool(sim.tackle.buy_lure("bait").get("ok", false)), "bait is crafted, not bought")

	# Bait Station recipes.
	var d := CatchResult.new()
	d.add_catch(_db.get_by_id("mackerel"), 0.1, true) # grade D
	var d_crates := sim.ingest_catch_result(d)
	_assert(not bool(sim.tackle.craft_cut_bait(int(d_crates[0]["id"])).get("ok", false)), "crafting needs the Bait Station")
	_assert(sim.unlock_bait_station(), "the Bait Station unlocks for $90")
	_assert(is_equal_approx(sim.company.money, 902.0), "the Bait Station costs $90")
	var cut_before := sim.tackle.bait_cut
	var cut := sim.tackle.craft_cut_bait(int(d_crates[0]["id"]))
	_assert(bool(cut.get("ok", false)) and sim.tackle.bait_cut == cut_before + 1, "a grade-D crate becomes cut bait")
	_assert(sim.cold_store.is_empty(), "the bait crate leaves the cold store")

	var live_res := CatchResult.new()
	live_res.add_hand_catch(_db.get_by_id("sardine"), {"weight_kg": 0.2, "handling": 0.1})
	var live_crates := sim.ingest_catch_result(live_res)
	var live := sim.tackle.craft_live_bait(int(live_crates[0]["id"]))
	_assert(bool(live.get("ok", false)) and sim.tackle.bait_live > 0, "a small hand-caught fish becomes live bait")
	_assert(sim.tackle.bait_quality() == "live", "live bait is preferred while it lasts")

	# A session wears the used lure, loses the snagged one and eats bait.
	var spoon_wear := float(sim.tackle.wear.get("spoon", 0.0))
	var jig_before := int(sim.tackle.stock.get("jig", 0))
	var live_before := sim.tackle.bait_live
	var res := CatchResult.new()
	res.lure_uses = {"spoon": 2, "bait": 1}
	res.bait_kind = "live"
	res.lures_lost = 1
	res.lost_lure_ids = ["jig"]
	sim.tackle.wear["jig"] = 0.4
	sim.tackle.apply_session(res)
	_assert(float(sim.tackle.wear["spoon"]) > spoon_wear + 0.05, "wear rises per cast")
	_assert(int(sim.tackle.stock["jig"]) == jig_before - 1, "a lost lure leaves the box")
	_assert(is_equal_approx(float(sim.tackle.wear["jig"]), 0.4), "losing one lure does not repair the remaining stack")
	_assert(sim.tackle.bait_live == live_before - 1, "a live-bait cast eats one live bait")

	sim.tackle.stock["spoon"] = 0
	_assert(not sim.tackle.lure_available("spoon"), "a lure at zero stock cannot be selected")
	var ids: Array[String] = []
	for lure in sim.tackle.available_lures():
		ids.append(str(lure.get("id", "")))
	_assert(not ids.has("spoon") and ids.has("jig"), "available_lures filters empty stock")

	# Old saves: bait_rig unlocks and stock become the popper.
	var old := HarborSim.new(1021)
	old.unlocks.open_all()
	_assert(old.from_dict({"version": 2, "modules": {"company": {"unlocked_lures": ["bait_rig"]}}}), "old bail-rig save loads")
	_assert(old.company.unlocked_lures.has("popper") and not old.company.unlocked_lures.has("bait_rig"), "bait_rig unlocks alias to popper")
	_assert(int(old.tackle.stock.get("popper", 0)) >= 1, "the old unlock pays one popper into the box")

	var loaded := HarborSim.new(1022)
	loaded.unlocks.open_all()
	_assert(loaded.from_dict(sim.to_dict()), "tackle save loads")
	_assert(int(loaded.tackle.stock.get("jig", -1)) == int(sim.tackle.stock.get("jig", -2)), "stock survives save/load")
	_assert(is_equal_approx(float(loaded.tackle.wear.get("spoon", 0.0)), float(sim.tackle.wear.get("spoon", 0.0))), "wear survives save/load")

	# A saved empty box is a real state, not a reason to re-seed starters.
	var empty_box := HarborSim.new(1023)
	empty_box.unlocks.open_all()
	empty_box.tackle.unlocked_applied["popper"] = true
	var empty_data := empty_box.to_dict()
	empty_data["modules"]["tackle"]["stock"] = {}
	_assert(empty_box.from_dict(empty_data), "an empty tackle box loads")
	_assert(empty_box.tackle.stock.is_empty(), "an empty tackle box stays empty")
	_assert(bool(empty_box.tackle.unlocked_applied.get("popper", false)), "unlocked_applied survives an empty box")


func _check_angler() -> void:
	_assert(SimAngler.xp_for_level(1) == 0, "level 1 needs 0 XP")
	_assert(SimAngler.xp_for_level(2) == 50, "level 2 needs 50 XP")
	_assert(SimAngler.xp_for_level(3) == 130, "level 3 needs 50 + 80 XP")
	_assert(SimAngler.xp_for_level(20) == 6080, "level 20 needs 6,080 XP")

	var sim := HarborSim.new(1030)
	sim.unlocks.open_all()
	sim.company.money = 2000.0
	_assert(sim.angler.level() == 1 and sim.angler.perk_points() == 1, "a fresh owner has one point at level 1")
	sim.company.owner_xp = 49
	_assert(sim.angler.level() == 1 and sim.angler.xp_to_next() == 1, "49 XP is still level 1")
	sim.company.owner_xp = 50
	_assert(sim.angler.level() == 2 and sim.angler.perk_points() == 2, "50 XP reaches level 2")
	sim.company.owner_xp = 60
	_assert(sim.angler.xp_in_level() == 10 and sim.angler.xp_to_next() == 70, "XP progress inside a level")
	sim.company.owner_xp = 6080
	_assert(sim.angler.level() == 20 and sim.angler.perk_points() == 20, "level 20 caps the tree at 20 points")

	# Prerequisites and branch spending.
	_assert(not sim.angler.can_buy("steady_nerves"), "Steady Nerves needs Quick Set")
	_assert(sim.angler.can_buy("quick_set"), "Quick Set is open")
	_assert(bool(sim.angler.buy_perk("quick_set").get("ok", false)), "Quick Set buys")
	_assert(sim.angler.perk_rank("quick_set") == 1 and sim.angler.can_buy("steady_nerves"), "Quick Set opens Steady Nerves")
	_assert(sim.angler.branch_spent("finesse") == 1, "branch_spent counts the branch")

	for id: String in ["steady_nerves", "feel_the_line", "fine_tip", "perfect_hook"]:
		_assert(bool(sim.angler.buy_perk(id).get("ok", false)), "finesse perk %s buys" % id)
	var fx := sim.angler.effects()
	_assert(is_equal_approx(float(fx["strike_window"]), 1.5), "two Finesse perks widen the strike window to 1.5x")
	_assert(is_equal_approx(float(fx["band_bonus"]), 0.24), "two Finesse perks add +24% band")
	_assert(is_equal_approx(float(fx["perfect_hook"]), 0.25), "Perfect Hook is a 25% chance")
	_assert(sim.angler.branch_spent("finesse") == 5, "Finesse has five perks")

	for id: String in ["strong_arms", "iron_wrist", "heavy_hauler", "big_game_back", "sure_gaff"]:
		sim.angler.buy_perk(id)
	fx = sim.angler.effects()
	_assert(float(fx["reel_speed"]) > 1.15 and float(fx["heavy_drain"]) > 1.29, "Strength raises reel speed and heavy drain")
	_assert(is_equal_approx(float(fx["land_window"]), 1.3), "Sure Gaff widens the landing window by 30%")

	for id: String in ["far_sight", "eagle_eye", "lucky_lure", "morph_hunter", "legend_seeker"]:
		sim.angler.buy_perk(id)
	fx = sim.angler.effects()
	_assert(float(fx["notice_radius"]) > 1.29 and float(fx["rare_luck"]) > 1.49, "Instinct raises notice range and rare luck")
	_assert(sim.angler.reveals_legends(), "Legend Seeker reveals legends")

	for id: String in ["haggler", "sharp_dealer", "hand_tag", "premium_contact", "contract_book"]:
		sim.angler.buy_perk(id)
	fx = sim.angler.effects()
	_assert(is_equal_approx(float(fx["haggle"]), 0.10), "two Trader perks add 10% haggle")
	_assert(is_equal_approx(float(fx["hand_premium"]), 0.10), "two Trader perks add 10% hand premium")
	_assert(sim.angler.contract_slots == 1 and int(fx["contract_slots"]) == 1, "Contract Book adds one slot")
	_assert(sim.angler.perk_points() == 0 and not sim.angler.can_buy("quick_set"), "twenty perks spend all twenty points")

	# The tree itself: four branches, five perks each.
	var branches := {}
	for perk in sim.angler.perks:
		branches[str(perk.get("branch", ""))] = int(branches.get(str(perk.get("branch", "")), 0)) + 1
	for branch: String in SimAngler.BRANCHES:
		_assert(int(branches.get(branch, 0)) == 5, "%s has five perks" % branch)
	var contract: Dictionary = sim.angler.perks_by_id.get("contract_book", {})
	_assert(str(contract.get("description", "")).contains("M13"), "Contract Book is labelled as an M13 hook")

	# Respec costs money and scales.
	var respec := sim.angler.respec()
	_assert(bool(respec.get("ok", false)) and int(respec["cost"]) == 250, "the first respec costs $250")
	_assert(sim.angler.spent_points() == 0 and sim.angler.perk_points() == 20, "respec returns every point")
	_assert(sim.angler.respec_cost() == 375, "the second respec costs $375")
	sim.company.money = 300.0
	_assert(not bool(sim.angler.respec().get("ok", true)), "respec needs the fee")

	# Save round-trip.
	sim.company.money = 2000.0
	sim.angler.buy_perk("quick_set")
	var loaded := HarborSim.new(1031)
	loaded.unlocks.open_all()
	_assert(loaded.from_dict(sim.to_dict()), "angler save loads")
	_assert(loaded.angler.perk_rank("quick_set") == 1 and loaded.angler.respec_count == 1, "perks and respec count survive save/load")


func _check_parts() -> void:
	var sim := HarborSim.new(1040)
	sim.unlocks.open_all()
	sim.company.money = 5000.0
	var base := sim.fleet.part_stats()
	_assert(int(base["engine_travel_days"]) == 1 and int(base["sonar_tier"]) == 1, "parts start at tier 1")
	_assert(not bool(base["winch"]) and not bool(base["lights"]) and int(base["ice_box_tier"]) == 0, "baseline has no winch, lights or ice box")
	_assert(sim.fleet.part_lines().size() == 6, "one forecast line per part")

	var install := sim.fleet.install_part("engine")
	_assert(bool(install.get("ok", false)) and sim.fleet.part_tier("engine") == 2, "engine tier 2 installs")
	_assert(sim.fleet.part_stats()["time_bonus"] == 20.0, "tier 2 engine adds 20 s per hand day")
	sim.fleet.install_part("engine")
	var engine3 := sim.fleet.part_stats()
	_assert(int(engine3["engine_travel_days"]) == 0, "tier 3 engine saves the travel day")

	sim.fleet.install_part("hull")
	var hull2 := sim.fleet.part_stats()
	_assert(float(hull2["rocking"]) < 1.0 and float(hull2["hold_bonus"]) > 0.0 and float(hull2["storm_safety"]) > 0.0, "hull tier 2 cuts rocking, adds hold and storm safety")
	sim.fleet.install_part("sonar")
	_assert(int(sim.fleet.part_stats()["sonar_tier"]) == 2, "sonar tier 2 raises detail")
	sim.fleet.install_part("icebox")
	_assert(int(sim.fleet.part_stats()["ice_box_tier"]) == 1, "ice box tier 2 raises the hand grade")
	sim.fleet.install_part("winch")
	var winch := sim.fleet.part_stats()
	_assert(bool(winch["winch"]) and float(winch["landing_bonus"]) > 0.0, "winch opens the deep band and helps heavy landings")
	sim.fleet.install_part("lights")
	_assert(bool(sim.fleet.part_stats()["lights"]), "lights allow night trips")

	# Forecast: parts show their effects, and the engine shortens the trip.
	sim.know_how = 20
	sim.hire_staff("mira_solis")
	sim.hire_staff("tomas_reed")
	var forecast := sim.fleet.trip_forecast("kelp_trench", "crew", ["tomas_reed"], SimFleet.DEFAULT_BOAT_ID, {})
	_assert(bool(forecast.get("ok", false)), "a valid crew gets a forecast (%s)" % str(forecast.get("reason", "")))
	_assert(int(forecast["travel_days"]) == 0 and int(forecast["sea_days"]) == 4, "the diesel engine sails same-day")
	_assert(int(forecast["days"]) == 4, "trip days = travel + sea days")
	var lines: Array = forecast["lines"]
	var text := "\n".join(lines)
	for part: String in ["Engine", "Hull", "Sonar", "Ice box", "Winch", "Lights"]:
		_assert(text.contains(part), "forecast shows the %s line" % part)
	_assert(float(forecast["storm_odds"]) < 0.18, "the hull lowers the storm odds")
	_assert(bool(forecast["deep_band"]) and bool(forecast["night_trips"]), "forecast exposes the winch and lights")
	_assert(float(forecast["night_bonus"]) > 0.0, "deck lights raise the night haul")
	_assert(text.contains("night haul +5%"), "forecast shows the night haul bonus")

	# Night trips: the flag is on the trip and the bonus only applies at night.
	var light_sim := HarborSim.new(1047)
	light_sim.unlocks.open_all()
	light_sim.company.money = 1500.0
	light_sim.know_how = 20
	light_sim.hire_staff("mira_solis")
	light_sim.hire_staff("tomas_reed")
	light_sim.fleet.parts["lights"] = 1
	var day_forecast: Dictionary = light_sim.trip_forecast("kelp_trench", "crew", ["tomas_reed"], SimFleet.DEFAULT_BOAT_ID, {})
	_assert(not bool(day_forecast["night_trips"]) and is_equal_approx(float(day_forecast["night_bonus"]), 0.0), "no lights means no night bonus")
	light_sim.fleet.parts["lights"] = 2
	var night_forecast: Dictionary = light_sim.trip_forecast("kelp_trench", "crew", ["tomas_reed"], SimFleet.DEFAULT_BOAT_ID, {})
	_assert(bool(night_forecast["night_trips"]) and float(night_forecast["night_bonus"]) > 0.0, "deck lights add the night trip bonus")
	_assert(float(night_forecast["expected_yield"]) >= float(day_forecast["expected_yield"]), "the night bonus reaches the expected haul")
	var light_plan := light_sim.plan_trip("kelp_trench", "", "crew")
	_assert(bool(light_plan.get("ok", false)) and bool(light_plan["trip"]["night"]), "the active trip carries the night flag")

	# Sonar narrows the yield forecast band: ±15% at tier 1, ±5% at tier 3.
	var expected := float(forecast["expected_yield"])
	var range2 := float(forecast["expected_yield_max"]) - float(forecast["expected_yield_min"])
	_assert(float(forecast["expected_yield_min"]) <= expected and expected <= float(forecast["expected_yield_max"]), "the forecast range brackets the expected haul")
	sim.fleet.parts["sonar"] = 1
	var forecast1 := sim.fleet.trip_forecast("kelp_trench", "crew", ["tomas_reed"], SimFleet.DEFAULT_BOAT_ID, {})
	var range1 := float(forecast1["expected_yield_max"]) - float(forecast1["expected_yield_min"])
	_assert(range1 > range2 * 1.3, "better sonar narrows the yield range (%.1f -> %.1f)" % [range1, range2])
	sim.fleet.parts["sonar"] = 3
	var forecast3 := sim.fleet.trip_forecast("kelp_trench", "crew", ["tomas_reed"], SimFleet.DEFAULT_BOAT_ID, {})
	var range3 := float(forecast3["expected_yield_max"]) - float(forecast3["expected_yield_min"])
	_assert(range3 <= range2 and range3 < range1, "tier-3 sonar is the tightest forecast (%.1f <= %.1f, < %.1f)" % [range3, range2, range1])

	# The winch gates deep water: The Deep is blocked without it, mixed
	# grounds fish only their non-deep bands.
	var gate_sim := HarborSim.new(1043)
	gate_sim.unlocks.open_all()
	gate_sim.company.money = 2000.0
	gate_sim.know_how = 100
	gate_sim.hire_staff("mira_solis")
	gate_sim.hire_staff("tomas_reed")
	gate_sim.fleet.grounds_by_id["the_deep"]["available"] = true
	var deep_block := gate_sim.plan_trip("the_deep", "", "crew")
	_assert(not bool(deep_block.get("ok", true)), "The Deep is blocked without the winch")
	_assert(str(deep_block.get("reason", "")).contains("winch"), "the deep block names the winch")
	var deep_forecast: Dictionary = gate_sim.trip_forecast("the_deep", "crew", ["tomas_reed"], SimFleet.DEFAULT_BOAT_ID, {})
	_assert(not bool(deep_forecast.get("ok", true)), "the deep forecast is blocked without the winch")
	gate_sim.fleet.parts["winch"] = 2
	var deep_plan := gate_sim.plan_trip("the_deep", "", "crew")
	_assert(bool(deep_plan.get("ok", false)), "the winch opens The Deep")
	_assert((deep_plan["trip"]["bands"] as Array).has("deep"), "the deep trip carries the deep band")

	var mix_sim := HarborSim.new(1044)
	mix_sim.unlocks.open_all()
	mix_sim.company.money = 1000.0
	mix_sim.know_how = 20
	mix_sim.hire_staff("mira_solis")
	mix_sim.hire_staff("tomas_reed")
	var mix_plan := mix_sim.plan_trip("kelp_trench", "", "crew")
	_assert(bool(mix_plan.get("ok", false)), "a mixed ground sails without a winch")
	_assert((mix_plan["trip"]["bands"] as Array) == ["mid"], "a mixed ground fishes its non-deep band without a winch")
	var mix_forecast: Dictionary = mix_sim.fleet.trip_forecast("harbor_shallows", "crew", ["tomas_reed"], SimFleet.DEFAULT_BOAT_ID, {})
	_assert(not bool(mix_forecast["deep_band"]), "a shallow ground never advertises a deep band")
	var winch_shallow: Dictionary = sim.fleet.trip_forecast("harbor_shallows", "crew", ["tomas_reed"], SimFleet.DEFAULT_BOAT_ID, {})
	_assert(not bool(winch_shallow["deep_band"]), "a winch does not invent a deep band on a shallow ground")
	_assert("\n".join(winch_shallow["lines"]).contains("no deep water here"), "the forecast winch wording stays honest on a shallow ground")

	# Storms: hull tiers change the odds and soften a forced hit.
	var hull1 := HarborSim.new(1045)
	hull1.unlocks.open_all()
	hull1.company.money = 3000.0
	hull1.know_how = 20
	hull1.hire_staff("mira_solis")
	hull1.hire_staff("tomas_reed")
	hull1.fleet.parts["hull"] = 1
	var storm_reports: Array[Dictionary] = []
	hull1.trip_report.connect(func(r: Dictionary) -> void: storm_reports.append(r))
	var storm_plan := hull1.plan_trip("kelp_trench", "", "crew")
	_assert(bool(storm_plan.get("ok", false)), "the storm test trip plans")
	var expected_storm := snappedf(0.18 * (1.0 + float(hull1.crew.evaluate_pair_effects(storm_plan["trip"]["crew_ids"])["storm_mult"])), 0.001)
	_assert(is_equal_approx(float(storm_plan["trip"]["storm_odds"]), expected_storm), "the trip stores the hull- and trait-adjusted storm odds")
	var state_before := hull1.rng.state
	hull1.fleet._storm_roll({"id": 1, "storm_odds": 0.5})
	_assert(hull1.rng.state == state_before, "the storm roll leaves the shared RNG untouched")
	hull1.active_trip["storm_odds"] = 1.0
	var guard := 0
	while not hull1.active_trip.is_empty() and guard < 20:
		hull1.tick_day()
		guard += 1
	_assert(storm_reports.size() == 1 and bool(storm_reports[0]["storm_hit"]), "a forced storm hits")
	_assert("\n".join(storm_reports[0]["lines"]).contains("Storm hit"), "the trip report names the storm")

	var hull3 := HarborSim.new(1046)
	hull3.unlocks.open_all()
	hull3.company.money = 3000.0
	hull3.know_how = 20
	hull3.hire_staff("mira_solis")
	hull3.hire_staff("tomas_reed")
	hull3.fleet.parts["hull"] = 3
	var hull3_reports: Array[Dictionary] = []
	hull3.trip_report.connect(func(r: Dictionary) -> void: hull3_reports.append(r))
	hull3.plan_trip("kelp_trench", "", "crew")
	hull3.active_trip["storm_odds"] = 1.0
	guard = 0
	while not hull3.active_trip.is_empty() and guard < 20:
		hull3.tick_day()
		guard += 1
	_assert(hull3_reports.size() == 1 and int(hull3_reports[0]["fish"]) >= int(storm_reports[0]["fish"]), "a stronger hull softens the storm")
	_assert(float(hull1.fleet.trip_forecast("kelp_trench", "crew", ["tomas_reed"], SimFleet.DEFAULT_BOAT_ID, {})["storm_odds"]) > float(hull3.fleet.trip_forecast("kelp_trench", "crew", ["tomas_reed"], SimFleet.DEFAULT_BOAT_ID, {})["storm_odds"]), "a stronger hull lowers the storm odds")

	# Owner morale +10% and the landing report's lines.
	var morale_sim := HarborSim.new(1041)
	morale_sim.unlocks.open_all()
	morale_sim.company.money = 1000.0
	morale_sim.company.reputation = 0.9
	morale_sim.hire_staff("tomas_reed")
	var morale_before := float(morale_sim.crew.get_member("tomas_reed")["morale"])
	var plan := morale_sim.plan_trip("harbor_shallows", "", SimFleet.OWNER, {}, ["tomas_reed"])
	_assert(bool(plan.get("ok", false)), "owner trip plans with a deckhand")
	_assert(is_equal_approx(float(morale_sim.crew.get_member("tomas_reed")["morale"]), morale_before + 0.10), "the owner's presence lifts crew morale 10%")
	_assert(is_equal_approx(float(morale_sim.active_trip.get("morale_bonus", 0.0)), 0.10), "the trip records the owner's morale bonus")

	# The same deckhand haul is 10% bigger with the morale bonus.
	var net_trip := {
		"ground_id": "kelp_trench",
		"total_sea_days": 2,
		"deckhands": 4,
		"sea_catches": [],
		"ice_budget": 1.0,
		"bait_budget": 1.0,
		"parts": morale_sim.fleet.part_stats(),
		"morale_bonus": 0.0,
		"storm_hit": false,
		"bands": ["mid"],
	}
	morale_sim.rng.seed = 91
	var net_plain: CatchResult = morale_sim.fleet.resolve_owner_trip(net_trip.duplicate(true))
	net_trip["morale_bonus"] = 0.10
	morale_sim.rng.seed = 91
	var net_lifted: CatchResult = morale_sim.fleet.resolve_owner_trip(net_trip.duplicate(true))
	_assert(net_lifted.catches.size() > net_plain.catches.size(), "owner morale raises the deckhands' real haul (%d > %d)" % [net_lifted.catches.size(), net_plain.catches.size()])

	var reports: Array[Dictionary] = []
	morale_sim.trip_report.connect(func(r: Dictionary) -> void: reports.append(r))
	morale_sim.tick_day() # provision -> at sea
	var hand := CatchResult.new()
	hand.location = "harbor_shallows"
	hand.add_hand_catch(_db.get_by_id("mackerel"), {"weight_kg": 1.0, "handling": 0.9})
	_assert(morale_sim.record_owner_sea_day(hand), "a hand sea day is recorded")
	morale_sim.tick_day()
	morale_sim.auto_owner_sea_day()
	morale_sim.tick_day() # lands
	_assert(reports.size() == 1, "landing emits one trip report")
	if reports.size() == 1:
		var report := reports[0]
		var report_text := "\n".join(report["lines"])
		_assert(report_text.contains("Skipper's presence: crew morale +10%"), "report names the skipper's presence")
		_assert(report_text.contains("Hand-caught premium: Pella's Café +15%"), "report names Pella's hand-caught premium")
		_assert(not report_text.contains("Restaurant Contracts") and not report_text.contains("Harbor Aquarium"), "the report only advertises a buyer this reputation can use")
		_assert(int(report["hand_caught"]) == 1, "report counts hand-caught fish")

	# Save round-trip.
	var loaded := HarborSim.new(1042)
	loaded.unlocks.open_all()
	_assert(loaded.from_dict(sim.to_dict()), "parts save loads")
	_assert(loaded.fleet.part_tier("engine") == 3 and bool(loaded.fleet.part_stats()["lights"]), "parts survive save/load")


func _check_market_premium() -> void:
	var sim := HarborSim.new(1050)
	sim.unlocks.open_all()
	sim.company.reputation = 2.0
	var hand_res := CatchResult.new()
	hand_res.add_hand_catch(_db.get_by_id("cod"), {"weight_kg": 8.0, "handling": 0.95})
	var hand_crate := int(sim.ingest_catch_result(hand_res)[0]["id"])
	var net_res := CatchResult.new()
	var net_entry := net_res.add_catch(_db.get_by_id("cod"), 0.95, false)
	net_entry["grade"] = "A"
	var net_crate := int(sim.ingest_catch_result(net_res)[0]["id"])

	var cafe: Dictionary = sim.market.buyers_by_id.get("cafe", {})
	_assert(str(cafe.get("name", "")) == "Pella's Café", "the cafe is Pella's Café")
	_assert(is_equal_approx(float(cafe.get("hand_caught_premium", 0.0)), 0.15), "Pella pays a 15% hand-caught premium")
	_assert(sim.market.buyers_by_id.has("restaurant") and sim.market.buyers_by_id.has("aquarium"), "restaurant and aquarium buyers exist")

	var q_hand := sim.quote_sale(hand_crate, "cafe", false)
	var q_net := sim.quote_sale(net_crate, "cafe", false)
	_assert(bool(q_hand.get("ok", false)) and bool(q_net.get("ok", false)), "both crates quote at Pella's")
	_assert(float(q_hand["net"]) > float(q_net["net"]) * 1.14, "hand-caught earns the premium")
	_assert(bool(q_hand["hand_caught"]) and is_equal_approx(float(q_hand["hand_caught_premium"]), 0.15), "quote exposes the premium")
	var why := "\n".join(q_hand["why"])
	_assert(why.contains("Hand-caught premium: Pella's Café +15%"), "quote explains the hand-caught premium")

	# Angler Trader perks stack on top.
	sim.company.owner_xp = 6080
	for id: String in ["haggler", "sharp_dealer", "hand_tag", "premium_contact"]:
		sim.angler.buy_perk(id)
	var q_perks := sim.quote_sale(hand_crate, "cafe", false)
	_assert(float(q_perks["net"]) > float(q_hand["net"]), "haggle and hand perks raise the quote")
	var why2 := "\n".join(q_perks["why"])
	_assert(why2.contains("Angler haggle: +10%"), "quote shows the angler haggle")
	_assert(why2.contains("Angler hand-catch boost: +10%"), "quote shows the angler hand premium")
	var sale := sim.sell_item(hand_crate, "cafe", false)
	_assert(bool(sale.get("ok", false)) and (sale["why"] as Array).size() > 0, "the sale report keeps its why lines")

	# Smoking keeps the hand-caught tag and still quotes Pella's premium.
	var smoke_sim := HarborSim.new(1051)
	smoke_sim.unlocks.open_all()
	smoke_sim.company.money = 2000.0
	smoke_sim.company.reputation = 2.0
	var smoke_res := CatchResult.new()
	smoke_res.add_hand_catch(_db.get_by_id("cod"), {"weight_kg": 8.0, "handling": 0.95})
	var smoke_crate := int(smoke_sim.ingest_catch_result(smoke_res)[0]["id"])
	_assert(smoke_sim.unlock_smoker(), "the smoker unlocks for the hand-tag check")
	_assert(bool(smoke_sim.start_smoking(smoke_crate).get("ok", false)), "the hand-caught crate smokes")
	smoke_sim.tick_day()
	_assert(smoke_sim.smoked_stock.size() == 1 and bool(smoke_sim.smoked_stock[0]["hand_caught"]), "smoking carries the hand-caught tag")
	var smoked_quote := smoke_sim.quote_sale(int(smoke_sim.smoked_stock[0]["id"]), "cafe", true)
	_assert(bool(smoked_quote.get("ok", false)), "smoked hand-caught stock still quotes at Pella's")
	_assert("\n".join(smoked_quote["why"]).contains("Hand-caught premium: Pella's Café +15%"), "smoked hand-caught stock keeps the premium line")
	var smoked_aquarium := smoke_sim.quote_sale(int(smoke_sim.smoked_stock[0]["id"]), "aquarium", true)
	_assert(not bool(smoked_aquarium.get("ok", true)), "the aquarium rejects smoked stock")
	_assert(str(smoked_aquarium.get("reason", "")).contains("smoked"), "the aquarium rejection says why")

	# The live well's alive tag earns the aquarium premium.
	var alive_sim := HarborSim.new(1052)
	alive_sim.unlocks.open_all()
	alive_sim.company.money = 2000.0
	alive_sim.company.reputation = 2.0
	var alive_res := CatchResult.new()
	var alive_entry := alive_res.add_hand_catch(_db.get_by_id("cod"), {"weight_kg": 8.0, "handling": 0.95, "alive": true})
	_assert(bool(alive_entry["alive"]), "a live-well catch is marked alive")
	var alive_crate: Dictionary = alive_sim.ingest_catch_result(alive_res)[0]
	_assert(bool(alive_crate["alive"]), "the alive tag reaches the crate")
	var alive_quote := alive_sim.quote_sale(int(alive_crate["id"]), "aquarium", false)
	_assert(bool(alive_quote.get("ok", false)) and is_equal_approx(float(alive_quote["alive_premium"]), 0.10), "the aquarium pays the alive premium")
	_assert("\n".join(alive_quote["why"]).contains("Alive delivery: Harbor Aquarium +10%"), "the quote shows the alive premium")
	var iced_res := CatchResult.new()
	iced_res.add_hand_catch(_db.get_by_id("cod"), {"weight_kg": 8.0, "handling": 0.95, "alive": false})
	var iced_crate: Dictionary = alive_sim.ingest_catch_result(iced_res)[0]
	var iced_quote := alive_sim.quote_sale(int(iced_crate["id"]), "aquarium", false)
	_assert(is_equal_approx(float(iced_quote["alive_premium"]), 0.0), "an iced crate gets no alive premium")

	# Smoking ends the live-well chain, and old species data no longer names bait_rig.
	var alive_smoke := HarborSim.new(1053)
	alive_smoke.unlocks.open_all()
	alive_smoke.company.money = 2000.0
	var live_res := CatchResult.new()
	live_res.add_hand_catch(_db.get_by_id("cod"), {"weight_kg": 8.0, "handling": 0.95, "alive": true})
	var live_crate := int(alive_smoke.ingest_catch_result(live_res)[0]["id"])
	alive_smoke.unlock_smoker()
	alive_smoke.start_smoking(live_crate)
	alive_smoke.tick_day()
	_assert(not bool(alive_smoke.smoked_stock[0]["alive"]), "smoking ends the alive tag")
	for sp in _db.all_species():
		_assert(not (sp.get("lure_likes", []) as Array).has("bait_rig"), "%s no longer lists bait_rig" % str(sp.get("id", "")))


func _check_layout() -> void:
	var sim := HarborSim.new(1060)
	sim.unlocks.open_all()
	_assert(not sim.layout.bait_station_unlocked, "the Bait Station starts locked")
	sim.company.money = 100.0
	_assert(sim.unlock_bait_station(), "the Bait Station unlocks")
	_assert(sim.layout.bait_station_unlocked and is_equal_approx(sim.company.money, 10.0), "the Bait Station costs $90")
	_assert(not sim.unlock_bait_station(), "the Bait Station pays once")
	var loaded := HarborSim.new(1061)
	loaded.unlocks.open_all()
	_assert(loaded.from_dict(sim.to_dict()) and loaded.layout.bait_station_unlocked, "the Bait Station survives save/load")


func _check_save() -> void:
	var sim := HarborSim.new(1070)
	sim.unlocks.open_all()
	sim.company.money = 9000.0
	sim.company.owner_xp = 900
	sim.gear.buy("reel")
	sim.tackle.buy_lure("popper")
	sim.tackle.bait_cut = 4
	sim.angler.buy_perk("quick_set")
	sim.fleet.install_part("hull")
	sim.layout.bait_station_unlocked = true
	for i in 10:
		sim.inventory.discovered_species["s%d" % i] = true
	sim.quests.get_goals()
	var data := sim.to_dict()
	_assert(int(data["version"]) == 2 and not data.has("schema_version"), "the save schema stays v2")
	var loaded := HarborSim.new(1071)
	loaded.unlocks.open_all()
	_assert(loaded.from_dict(data), "full M10 save loads")
	_assert(loaded.gear.tier("reel") == 2, "gear loads")
	_assert(int(loaded.tackle.stock.get("popper", 0)) >= 1 and loaded.tackle.bait_cut == 4, "tackle loads")
	_assert(loaded.angler.perk_rank("quick_set") == 1, "angler loads")
	_assert(loaded.fleet.part_tier("hull") == 2, "parts load")
	_assert(loaded.layout.bait_station_unlocked, "layout loads")
	_assert(loaded.quests.master_rod_ready(), "quests load")

	# A pre-M10 v2 save: every new module defaults cleanly.
	var old := HarborSim.new(1072)
	old.unlocks.open_all()
	_assert(old.from_dict({"version": 2, "modules": {}}), "an empty v2 save loads")
	_assert(old.gear.tier("rod") == 1 and old.gear.tier("line") == 1, "old saves get tier-1 gear")
	_assert(int(old.tackle.stock.get("spoon", 0)) > 0 and old.tackle.bait_cut > 0, "old saves get the starter box")
	_assert(old.angler.level() == 1 and old.angler.respec_count == 0, "old saves get a fresh angler")
	_assert(old.fleet.part_tier("engine") == 1 and old.fleet.part_tier("lights") == 1, "old saves get tier-1 parts")
	_assert(not old.layout.bait_station_unlocked and not old.quests.master_rod_ready(), "old saves get no Bait Station or master rod")


func _goal(sim: HarborSim, goal_id: String) -> Dictionary:
	for goal in sim.get_goals():
		if str(goal.get("id", "")) == goal_id:
			return goal
	return {}


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M10 SIM ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M10_SIM_OK: all %d checks passed" % _checks)
		quit(0)
	else:
		printerr("M10_SIM_FAILED: %d failure(s)" % _failures.size())
		for f in _failures:
			printerr(" - " + f)
		quit(1)

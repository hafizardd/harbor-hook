extends SceneTree
## Headless M14 simulation checks (#76, #78, #79, #81):
## - #76 Weather states, seasonal distribution, deterministic forecast accuracy (1/2/3 days)
## - #78 Weather effects: species likes, wind, rocking, day length, heatwave spoil speed,
##       storm risk & consequences mitigated by hull + skipper, trip report mentions weather
## - #79 Ecology: logistic regrowth with species r, farming drops ground < 40%, resting 30d
##       doubles regrowth & recovers, absent threshold, Sea Health feeds ending meter
## - #81 Aquarium: 3 -> 12 tanks, live-well gate, boredom freshness, trophy wall, upkeep,
##       visitors/day formula, ticket income persisted and visible in history.

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_test_weather_states_and_forecast()
	_test_weather_effects_and_storms()
	_test_ecology_overfishing_and_recovery()
	_test_aquarium_full_loop()
	_test_m14_save_roundtrip()
	_finish()


func _test_weather_states_and_forecast() -> void:
	var sim := HarborSim.new(2026)
	sim.unlocks.open_all()
	_assert(sim.weather.states.size() == 6, "6 weather states loaded")
	for sid: String in SimWeather.STATE_ORDER:
		_assert(sim.weather.states_by_id.has(sid), "Weather state '%s' exists" % sid)

	# Forecast length tiers: 1 (radio), 2 (lighthouse or Old Ebbe 3 hearts), 3 (clerk Forecaster)
	_assert(sim.weather.get_forecast_days() == 1, "Base radio forecast is 1 day")
	sim.town.set_project_open("lighthouse", true)
	_assert(sim.weather.get_forecast_days() == 2, "Lighthouse gives 2-day forecast")
	sim.town.add_hearts("old_ebbe", 3.0)
	_assert(sim.weather.get_forecast_days() == 3, "Lighthouse + Old Ebbe 3 hearts gives 3-day forecast")

	# Forecast accuracy test: predict 3 days ahead, advance day by day, verify exact match!
	var predicted := sim.weather.get_forecast(3)
	_assert(predicted.size() == 3, "Forecast returned 3 entries")
	for i in range(predicted.size()):
		var expected_state := str(predicted[i]["state"])
		sim.tick_day()
		_assert(sim.weather.current_state == expected_state, "Forecast accuracy day +%d: predicted %s, got %s" % [i + 1, expected_state, sim.weather.current_state])

	# Clerk Forecaster perk also unlocks 3-day forecast without lighthouse/Ebbe
	var sim2 := HarborSim.new(404)
	sim2.unlocks.open_all()
	_assert(sim2.weather.get_forecast_days() == 1, "Fresh sim2 has 1-day forecast")
	var clerk_id := ""
	for c: Dictionary in sim2.crew.staff_pool:
		if str(c.get("role", "")) == "clerk":
			clerk_id = str(c["id"])
			break
	if clerk_id != "":
		sim2.company.money = 2000.0
		sim2.hire_staff(clerk_id)
		sim2.crew.grant_xp([clerk_id], 1200, "test")
		var picked := sim2.crew.choose_perk(clerk_id, 6, "forecaster")
		if bool(picked.get("ok", false)):
			_assert(sim2.weather.get_forecast_days() == 3, "Clerk Forecaster perk unlocks 3-day forecast")

	# Per-ground seasonal distribution check: winter has more storms than summer
	var winter_storms := 0
	var summer_storms := 0
	for d in range(1, 31):
		if sim.weather.state_for_day(30 + d) == "storm":
			summer_storms += 1
		if sim.weather.state_for_day(90 + d) == "storm":
			winter_storms += 1
	_assert(winter_storms >= summer_storms, "Winter storms (%d) >= Summer storms (%d)" % [winter_storms, summer_storms])


func _test_weather_effects_and_storms() -> void:
	var sim := HarborSim.new(777)
	sim.unlocks.open_all()
	sim.weather.set_override(sim.total_days, "clear")
	var clear_len := sim.weather.get_day_length_mult()
	var clear_rock := sim.weather.get_rocking_mult()
	var clear_wind := sim.weather.get_wind_vector(0).length()
	var clear_mack := sim.weather.species_activity_mult("mackerel", "clear")
	var storm_cod := sim.weather.species_activity_mult("cod", "storm")
	var storm_mack := sim.weather.species_activity_mult("mackerel", "storm")
	sim.weather.set_override(sim.total_days, "storm")
	_assert(sim.weather.get_day_length_mult() < clear_len, "Storm shortens fishing day length")
	_assert(sim.weather.get_rocking_mult() > clear_rock, "Storm increases boat rocking")
	_assert(sim.weather.get_wind_vector(0).length() > clear_wind, "Storm strengthens wind drift")
	_assert(storm_cod > 1.0, "Cod like storms (%.2f)" % storm_cod)
	_assert(clear_mack > storm_mack, "Mackerel prefer clear over storms (%.2f > %.2f)" % [clear_mack, storm_mack])

	# Storm risk multiplier affects trip forecast
	var fc_storm := sim.fleet.trip_forecast("outer_shelf", "owner")
	sim.weather.set_override(sim.total_days, "clear")
	var fc_clear := sim.fleet.trip_forecast("outer_shelf", "owner")
	_assert(float(fc_storm["storm_odds"]) > float(fc_clear["storm_odds"]), "Storm weather raises trip storm odds")

	# Trip report 'why' lines mention weather & storm event mitigation
	sim.company.money = 5000.0
	var boat_a := sim.fleet.get_boat("boat_1")
	var fake_trip := {
		"id": 999,
		"boat_id": "boat_1",
		"boat_name": "Skiff",
		"ground_id": "outer_shelf",
		"ground_name": "Outer Shelf",
		"skipper": "crew",
		"crew_ids": [],
		"crew_skill": 0.5,
		"travel_days": 1,
		"total_sea_days": 2,
		"weather": "storm",
		"storm_hit": true,
		"storm_events": {"extra_wear": 9.0, "gear_loss": 22.0, "injured_name": "Maren", "rest_days": 1, "mitigation": 0.25},
		"breakdown_hit": false,
		"parts": sim.fleet.part_stats(),
	}
	var fake_res := CatchResult.new()
	fake_res.add_catch(sim.species_db.get_by_id("cod"), 0.8, false)
	var rep := sim.fleet._build_trip_report(fake_trip, fake_res, 35, [], [])
	var joined := "\n".join(rep["lines"])
	_assert(joined.find("Weather at departure: Storm") >= 0, "Trip report mentions weather")
	_assert(joined.find("Storm hit:") >= 0, "Trip report mentions storm event consequences")

	# Mitigation check: hull upgrades & Weather Eye reduce storm damage
	var sev_base := sim.fleet._apply_storm_events(fake_trip, boat_a, [], {})
	var upgraded_trip := fake_trip.duplicate(true)
	upgraded_trip["parts"] = {"storm_safety": 0.65}
	var sev_up := sim.fleet._apply_storm_events(upgraded_trip, {"hull": "trawler"}, [], {"storm_mult": -0.3})
	_assert(float(sev_up["extra_wear"]) < float(sev_base["extra_wear"]), "Better hull & Weather Eye cut storm wear")

	# Summer heatwave speeds spoilage on basic cold store
	var sim_h := HarborSim.new(909)
	sim_h.unlocks.open_all()
	sim_h.calendar.season_index = 1 # summer
	sim_h.calendar.day_of_season = 1
	sim_h.calendar.total_days = 30
	sim_h.weather.set_override(30, "clear")
	_assert(sim_h.weather.is_heat_day(), "Summer clear even day is a heatwave")
	var cr := CatchResult.new()
	cr.add_catch(sim_h.species_db.get_by_id("cod"), 0.9, true)
	sim_h.ingest_catch_result(cr)
	var sev := sim_h.inventory.tick_spoil_clock()
	_assert(not sev.is_empty() and bool(sev[0].get("heatwave", false)), "Heatwave accelerates basic cold store spoilage")

	# Cold Store Lv2 protects from heatwave penalty
	var sim_c := HarborSim.new(909)
	sim_c.unlocks.open_all()
	sim_c.calendar.season_index = 1
	sim_c.calendar.day_of_season = 1
	sim_c.calendar.total_days = 30
	sim_c.weather.set_override(30, "clear")
	sim_c.layout.cold_store_level = 2
	var cr2 := CatchResult.new()
	cr2.add_catch(sim_c.species_db.get_by_id("cod"), 0.9, true)
	sim_c.ingest_catch_result(cr2)
	var sev2 := sim_c.inventory.tick_spoil_clock()
	_assert(sev2.is_empty(), "Cold Store Lv2 prevents single-day heatwave drop")


func _test_ecology_overfishing_and_recovery() -> void:
	var sim := HarborSim.new(555)
	sim.unlocks.open_all()
	_assert(is_equal_approx(sim.ecology.get_ground_stock_avg("outer_shelf"), 100.0), "Outer Shelf starts at 100% stock")
	_assert(sim.ecology.regrowth_rate("sardine") > sim.ecology.regrowth_rate("ling"), "Sardine regrows faster than ling")

	# Farm Outer Shelf heavily -> drops below 40%
	for _i in range(28):
		sim.ecology.record_catch("outer_shelf", "mackerel", 4, 3.8, false)
		sim.ecology.record_catch("outer_shelf", "pollock", 3, 3.0, false)
		sim.ecology.record_catch("outer_shelf", "whiting", 3, 2.5, false)
		sim.ecology.record_catch("outer_shelf", "sea_bass", 2, 2.4, false)
		sim.ecology.record_catch("outer_shelf", "john_dory", 2, 2.0, false)
		sim.calendar.total_days += 1
		sim.ecology.tick_day()
	var depleted := sim.ecology.get_ground_stock_avg("outer_shelf")
	_assert(depleted < 40.0, "Heavy farming drops Outer Shelf below 40%% (got %.1f%%)" % depleted)
	_assert(sim.ecology.get_haul_mult("outer_shelf") < 0.75, "Low stock shrinks haul multiplier")
	_assert(sim.ecology.get_size_mult("outer_shelf") < 0.92, "Low stock shrinks fish size multiplier")
	_assert(sim.ecology.get_rare_spawn_mult("outer_shelf") < 0.65, "Low stock reduces rare spawn multiplier")
	_assert(sim.story.get_ending_meters()["sea_health"] < 95.0, "Sea Health ending meter reflects depleted stock")

	# Verify absent threshold
	sim.ecology.set_stock("outer_shelf", "john_dory", 5.0)
	_assert(sim.ecology.is_species_absent("outer_shelf", "john_dory"), "Species below 8% is absent")

	# Compare non-resting vs resting (30+ days) recovery speed
	var sim_a := HarborSim.new(12)
	sim_a.unlocks.open_all()
	var sim_b := HarborSim.new(12)
	sim_b.unlocks.open_all()
	sim_a.ecology.set_stock("outer_shelf", "cod", 25.0)
	sim_b.ecology.set_stock("outer_shelf", "cod", 25.0)
	sim_a.calendar.total_days = 10
	sim_a.ecology.last_fished_day["outer_shelf"] = 9 # active (not resting)
	sim_b.calendar.total_days = 50
	sim_b.ecology.last_fished_day["outer_shelf"] = 10 # rested 40 days (>= 30!)
	_assert(sim_b.ecology.is_resting("outer_shelf"), "Ground unfished 40 days is resting")
	sim_a.ecology.tick_day()
	sim_b.ecology.tick_day()
	var gain_active := sim_a.ecology.get_stock("outer_shelf", "cod") - 25.0
	var gain_rested := sim_b.ecology.get_stock("outer_shelf", "cod") - 25.0
	_assert(is_equal_approx(gain_rested, gain_active * 2.0), "Resting doubles regrowth (%.3f vs %.3f)" % [gain_rested, gain_active])

	# Advance resting 30+ days and confirm clear recovery
	for _d in range(45):
		sim.calendar.total_days += 1
		sim.ecology.tick_day()
	var recovered := sim.ecology.get_ground_stock_avg("outer_shelf")
	_assert(recovered > depleted + 20.0, "Resting visibly recovers Outer Shelf (%.1f%% -> %.1f%%)" % [depleted, recovered])


func _test_aquarium_full_loop() -> void:
	var sim := HarborSim.new(333)
	sim.unlocks.open_all()
	sim.company.money = 5000.0
	sim.debug_set_tier(3)
	_assert(not sim.aquarium.is_open(), "Aquarium starts closed before building")
	var built := sim.build_on_plot("g", "aquarium")
	_assert(bool(built.get("ok", false)), "Built Aquarium on Tier 3 plot G")
	_assert(sim.aquarium.is_open(), "Aquarium is now open")
	_assert(sim.aquarium.tank_capacity == 3, "Aquarium starts with 3 tanks")

	# Live-well gate: non-alive crate must be rejected
	var dead_res := CatchResult.new()
	dead_res.add_catch(sim.species_db.get_by_id("mackerel"), 0.8, true)
	var dead_crates := sim.ingest_catch_result(dead_res)
	var bad_stock := sim.aquarium.stock_tank(0, int(dead_crates[0]["id"]))
	_assert(not bool(bad_stock.get("ok", false)), "Non-alive fish rejected by aquarium")

	# Alive crate stocks cleanly
	var live_res := CatchResult.new()
	var cod := sim.species_db.get_by_id("cod")
	live_res.add_hand_catch(cod, {"weight_kg": 4.2, "handling": 0.9, "morph": "golden", "alive": true})
	var live_crates := sim.ingest_catch_result(live_res)
	var ok_stock := sim.aquarium.stock_tank(0, int(live_crates[0]["id"]))
	_assert(bool(ok_stock.get("ok", false)), "Alive golden cod stocked into Tank 1")
	_assert(sim.aquarium.filled_tank_count() == 1, "1 tank filled")

	# Legendary auto-mounts on Trophy Wall
	var leg := sim.species_db.get_by_id("old_copperjaw")
	if not leg.is_empty():
		var leg_res := CatchResult.new()
		leg_res.add_hand_catch(leg, {"weight_kg": 24.5, "handling": 0.95, "is_legendary": true})
		sim.ingest_catch_result(leg_res)
		_assert(sim.aquarium.trophies.size() == 1, "Legendary auto-mounted to trophy wall")

	# Upgrade tanks 3 -> 6 -> 9 -> 12
	_assert(bool(sim.aquarium.upgrade_tanks()["ok"]), "Upgraded 3 -> 6 tanks")
	_assert(bool(sim.aquarium.upgrade_tanks()["ok"]), "Upgraded 6 -> 9 tanks")
	_assert(bool(sim.aquarium.upgrade_tanks()["ok"]), "Upgraded 9 -> 12 tanks")
	_assert(sim.aquarium.tank_capacity == 12, "Max capacity is 12 tanks")
	_assert(not bool(sim.aquarium.upgrade_tanks()["ok"]), "Cannot upgrade past 12 tanks")

	# Visitors & daily income recorded in finances
	var money_before := sim.money
	var fc := sim.aquarium.forecast_visitors()
	_assert(int(fc["visitors"]) > 0 and float(fc["income"]) > 0.0, "Aquarium projects visitors & income")
	sim.aquarium.tick_day()
	_assert(sim.money > money_before, "Aquarium paid daily ticket revenue")
	_assert(sim.aquarium.total_income > 0.0 and not sim.aquarium.history.is_empty(), "Aquarium income tracked in history")

	# Boredom decay after many days without swapping
	var fresh_before := sim.aquarium.fish_freshness(sim.aquarium.tanks[0])
	sim.aquarium.tanks[0]["days_in_tank"] = 45
	var fresh_stale := sim.aquarium.fish_freshness(sim.aquarium.tanks[0])
	_assert(fresh_stale < fresh_before, "Stale display loses freshness (%.2f < %.2f)" % [fresh_stale, fresh_before])

	# Manual tend restores care_pct
	sim.aquarium.care_pct = 50.0
	_assert(bool(sim.aquarium.tend_tanks()["ok"]), "Manual tend succeeds")
	_assert(is_equal_approx(sim.aquarium.care_pct, 100.0), "Tend restores care to 100%")

	# Auto keeper when Processor or Cook hired
	var proc_id := ""
	for c: Dictionary in sim.crew.staff_pool:
		if str(c.get("role", "")) in ["processor", "cook"]:
			proc_id = str(c["id"])
			break
	if proc_id != "":
		sim.hire_staff(proc_id)
		_assert(sim.aquarium.has_auto_keeper(), "Processor/Cook auto-keeps aquarium tanks")


func _test_m14_save_roundtrip() -> void:
	var sim := HarborSim.new(888)
	sim.unlocks.open_all()
	sim.company.money = 5000.0
	sim.debug_set_tier(3)
	sim.build_on_plot("g", "aquarium")
	sim.weather.set_override(sim.total_days + 2, "storm")
	sim.ecology.set_stock("outer_shelf", "cod", 42.5)
	var live_res := CatchResult.new()
	live_res.add_hand_catch(sim.species_db.get_by_id("mackerel"), {"weight_kg": 1.2, "handling": 0.9, "alive": true})
	var crates := sim.ingest_catch_result(live_res)
	sim.aquarium.stock_tank(0, int(crates[0]["id"]))
	sim.aquarium.tick_day()

	var saved := sim.to_dict()
	var loaded := HarborSim.new(1)
	loaded.unlocks.open_all()
	_assert(loaded.from_dict(saved), "M14 save loads cleanly")
	_assert(loaded.weather.state_for_day(loaded.total_days + 2) == "storm", "Weather override round-trips")
	_assert(is_equal_approx(loaded.ecology.get_stock("outer_shelf", "cod"), 42.5), "Ecology stock round-trips")
	_assert(loaded.aquarium.filled_tank_count() == 1 and loaded.aquarium.total_income > 0.0, "Aquarium state & finances round-trip")


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		print("FAIL: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("VERIFY_M14_SIM_OK (%d checks)" % _checks)
		quit(0)
	else:
		print("VERIFY_M14_SIM_FAILED (%d/%d failed)" % [_failures.size(), _checks])
		quit(1)

extends SceneTree
## Balance pass (#104): festival rivals follow the player, and reputation takes
## a season or more to fill, not two weeks.

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_check_rivals()
	_check_rival_save()
	_check_reputation()
	_check_vote_day()
	_finish()


func _catch(kg: float) -> CatchResult:
	var result := CatchResult.new()
	result.catches.append({"species_id": "cod", "weight_kg": kg, "grade": "B"})
	return result


func _top(sim: HarborSim) -> float:
	return float(sim.events.get_festival_rivals()[0]["weight_kg"])


func _check_rivals() -> void:
	var sim := HarborSim.new(1)
	var start := _top(sim)
	sim.calendar.year = 4
	_assert(is_equal_approx(_top(sim), start), "Years alone do not make rivals heavier")

	var first := sim.events.submit_festival_result(_catch(0.0))
	_assert(int(first["rank"]) == 4, "An empty basket comes last (got %d)" % int(first["rank"]))
	_assert(_top(sim) < start, "Rivals are lighter after a miss")
	for i in range(20):
		sim.events.submit_festival_result(_catch(0.0))
	var last := sim.events.get_festival_rivals()
	_assert(float(last[last.size() - 1]["weight_kg"]) >= 0.5, "Rivals always bring some fish")
	_assert(int(sim.events.submit_festival_result(_catch(0.6))["rank"]) <= 3, "One small fish places after many misses")
	_assert(_top(sim) > start, "Rivals train after you placed")


func _check_rival_save() -> void:
	var sim := HarborSim.new(1)
	sim.events.submit_festival_result(_catch(20.0))
	sim.events.submit_festival_result(_catch(0.0))
	sim.events.submit_festival_result(_catch(0.0))
	var data := sim.events.to_dict()
	var other := HarborSim.new(2)
	other.events.from_dict(data)
	_assert(is_equal_approx(_top(other), _top(sim)), "Rival weights survive a save")
	data.erase("festival_podiums")
	data.erase("festival_misses")
	other.events.from_dict(data)
	_assert(other.events.festival_podiums == 1 and other.events.festival_misses == 0, "An older save counts its wins as places")


func _check_reputation() -> void:
	var sim := HarborSim.new(1)
	_sell_crate(sim) # the first sale also pays a milestone
	sim.company.reputation = 1.0
	_sell_crate(sim)
	var low := sim.company.reputation - 1.0
	_assert(low > 0.0, "A good crate still helps the name (got %.4f)" % low)
	_assert(low < 0.01, "One crate is not a hundredth of a star (got %.4f)" % low)
	sim.company.reputation = 4.0
	_sell_crate(sim)
	_assert(sim.company.reputation - 4.0 < low, "The same crate counts less for a famous harbor")
	sim.company.reputation = 5.0
	_sell_crate(sim)
	_assert(is_equal_approx(sim.company.reputation, 5.0), "Five stars is the top")


## The council votes only when the player calls it, and a festival stays a festival.
func _check_vote_day() -> void:
	var sim := HarborSim.new(3)
	sim.autosave_enabled = false
	var seen := {"festivals": 0, "votes": 0}
	sim.festival_ready.connect(func(_r: Array[Dictionary]) -> void: seen["festivals"] = int(seen["festivals"]) + 1)
	sim.council_vote_ready.connect(func(_r: Dictionary) -> void: seen["votes"] = int(seen["votes"]) + 1)
	sim.calendar.year = 5
	_to_festival(sim)
	_assert(int(seen["votes"]) == 0 and int(seen["festivals"]) == 1, "No vote before the Finale, not even in year 5")
	sim.calendar.year = 2
	sim.quests.activate_quest(SimStory.FINALE_QUEST)
	_to_festival(sim)
	_assert(int(seen["votes"]) == 0 and int(seen["festivals"]) == 2, "The Finale alone calls no vote")
	sim.story.set_flag(SimStory.COUNCIL_FLAG, true)
	sim.events.call_council(0)
	sim.events.tick_day()
	_assert(int(seen["votes"]) == 1 and sim.story.ending_reached != "", "The council votes on the day it was called for")
	_to_festival(sim)
	_assert(int(seen["votes"]) == 1 and int(seen["festivals"]) == 3, "After the vote, the festival is a contest again")


func _to_festival(sim: HarborSim) -> void:
	sim.calendar.season_index = 2
	sim.calendar.day_of_season = 15
	sim.events.tick_day()


func _sell_crate(sim: HarborSim) -> void:
	var result := CatchResult.new()
	result.catches.append({"species_id": "cod", "species_name": "Cod", "weight_kg": 2.0, "grade": "A", "base_price": 20, "hand_caught": true})
	sim.inventory.ingest_catch_result(result)
	var item: Dictionary = sim.inventory.cold_store[sim.inventory.cold_store.size() - 1]
	for buyer: Dictionary in sim.market.buyers:
		if bool(buyer.get("auction", false)):
			continue
		if bool(sim.market.sell_item(int(item["id"]), str(buyer["id"]))["ok"]):
			return
	_assert(false, "Some buyer takes a grade A cod")


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M28 ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M28_BALANCE_OK: all %d checks passed" % _checks)
		var app := root.get_node_or_null("App")
		if app != null:
			app.call("quit", 0)
		else:
			quit(0)
	else:
		printerr("M28_BALANCE_FAILED: %d failure(s)" % _failures.size())
		var app := root.get_node_or_null("App")
		if app != null:
			app.call("quit", 1)
		else:
			quit(1)

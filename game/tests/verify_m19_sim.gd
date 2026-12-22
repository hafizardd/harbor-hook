extends SceneTree
## Headless M19 sim checks: a loaded save plays on exactly like the game it was
## saved from (#152).
## Run: godot --headless --path game -s res://tests/verify_m19_sim.gd

const SAVE_DAYS: Array[int] = [3, 24]
const DAYS_AFTER := 45

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_check_demand_order()
	_check_talk_hearts()
	for day in SAVE_DAYS:
		_check_same_future(day)
	_finish()


## Everyday chats give hearts once a day per person, also across a save.
func _check_talk_hearts() -> void:
	var sim := HarborSim.new(11)
	for npc: Dictionary in sim.town.get_npcs(true):
		var chat := JSON.stringify(sim.story.get_dialogue(str(npc["default_dialogue"])))
		_assert(not chat.contains("change_hearts"), "%s's everyday chat has no unlimited hearts" % npc["id"])
	var effects: Array = [{"type": "talk_hearts", "npc_id": "gunnar"}]
	for _i in 20:
		sim.story.apply_effects(effects)
	_assert(is_equal_approx(sim.town.get_hearts("gunnar"), SimTown.TALK_HEARTS), "20 chats in a day count once")
	var again := HarborSim.new(11)
	again.town.from_dict(sim.town.to_dict())
	_assert(again.story.apply_effects(effects).is_empty(), "loading a save does not reset the daily chat")
	sim.calendar.total_days += 1
	sim.story.apply_effects(effects)
	_assert(is_equal_approx(sim.town.get_hearts("gunnar"), SimTown.TALK_HEARTS * 2.0), "the next day counts again")


## The rolls must not depend on the order the demand dictionary happens to have.
func _check_demand_order() -> void:
	var a := HarborSim.new(11)
	var b := HarborSim.new(11)
	var keys := b.market.demand.keys()
	keys.reverse()
	var flipped := {}
	for k: Variant in keys:
		flipped[k] = b.market.demand[k]
	b.market.demand = flipped
	for i in 5:
		a.market.tick_day()
		b.market.tick_day()
	_assert(_same(a.market.demand, b.market.demand), "demand rolls ignore dictionary order")


## Saves a busy company through real JSON, then plays both copies on.
func _check_same_future(day: int) -> void:
	var live := HarborSim.new(4242)
	live.company.money = 60000.0
	live.company.reputation = 4.0
	live.company.know_how = 90
	live.branches.unlock_branch("saltbridge")
	for i in day:
		_play_day(live)
	var loaded := HarborSim.new(1)
	_assert(loaded.from_dict(JSON.parse_string(JSON.stringify(live.to_dict(), "\t")) as Dictionary), "day %d: the save loads" % day)
	var diverged := ""
	for i in DAYS_AFTER:
		_play_day(live)
		_play_day(loaded)
		diverged = _first_difference(live.to_dict()["modules"], loaded.to_dict()["modules"], "")
		if diverged == "" and live.rng.state != loaded.rng.state:
			diverged = "rng state"
		if diverged != "":
			diverged = "day +%d: %s" % [i + 1, diverged]
			break
	_assert(live.fleet.trips_launched > 1 and live.market.sale_history.size() > 1 and not live.crew.hired_staff.is_empty(),
		"day %d: the test company really hires, sails and sells" % day)
	_assert(diverged == "", "save on day %d plays on like the unsaved game (%s)" % [day, diverged])


## One day of ordinary play: hire, sail, sell and answer events the same way.
func _play_day(sim: HarborSim) -> void:
	if not sim.pending_event.is_empty():
		sim.resolve_event(0)
	if sim.crew.hired_staff.size() < 3 and not sim.crew.hiring_pool.is_empty():
		sim.hire_staff(str(sim.crew.hiring_pool[0]["id"]))
	if sim.fleet.trips.is_empty():
		sim.fleet.plan_trip("harbor_shallows", "", "owner")
	if sim.needs_owner_sea_day():
		sim.auto_owner_sea_day()
	if sim.calendar.total_days % 3 == 0 and not sim.cold_store.is_empty():
		var id := int(sim.cold_store[0]["id"])
		var best := sim.market.best_buyer(id)
		if not best.is_empty():
			sim.market.sell_item(id, str(best["buyer_id"]))
	sim.tick_day()


## Path of the first value that differs, "" when equal. JSON turns ints into
## floats, so numbers compare by value.
func _first_difference(a: Variant, b: Variant, path: String) -> String:
	if a is Dictionary and b is Dictionary:
		var da := a as Dictionary
		var db := b as Dictionary
		for k: Variant in da:
			if not db.has(k):
				return "%s/%s is missing" % [path, str(k)]
			var d := _first_difference(da[k], db[k], "%s/%s" % [path, str(k)])
			if d != "":
				return d
		return "" if da.size() == db.size() else "%s has extra keys" % path
	if a is Array and b is Array:
		var aa := a as Array
		var ab := b as Array
		if aa.size() != ab.size():
			return "%s has %d items, not %d" % [path, ab.size(), aa.size()]
		for i in aa.size():
			var d := _first_difference(aa[i], ab[i], "%s[%d]" % [path, i])
			if d != "":
				return d
		return ""
	if (a is float or a is int) and (b is float or b is int):
		return "" if is_equal_approx(float(a), float(b)) else "%s: %s, not %s" % [path, str(b), str(a)]
	return "" if str(a) == str(b) else "%s: %s, not %s" % [path, str(b), str(a)]


func _same(a: Dictionary, b: Dictionary) -> bool:
	return _first_difference(a, b, "") == ""


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M19 SIM ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M19_SIM_OK: %d checks passed" % _checks)
		quit(0)
	else:
		print("M19_SIM_FAILED: %d of %d" % [_failures.size(), _checks])
		for f in _failures:
			print("  - " + f)
		quit(1)

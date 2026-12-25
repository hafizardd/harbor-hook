extends SceneTree
## QA round 2, rows A8 and A13 (docs/qa/test-plan.md): random players use every
## system together, pots and Pella's kitchen included. Three promises:
##  - a refused action changes nothing in the save;
##  - a saved and loaded game stays equal to the live one, field by field;
##  - stock, pots, dishes and crew always add up.
## Optional args after "--": first_seed last_seed days, so a longer run can be split.

var _failures: PackedStringArray = PackedStringArray()
var _seen: Dictionary = {}
var _checks: int = 0
var _accepted: Dictionary = {}
var _verbs: Array[String] = [
	"buy_pot", "buy_pot", "set_pots", "set_pots", "haul", "haul", "cook", "cook", "cook", "pella", "finish", "smoke", "bait", "gift", "tank",
	"release_tank", "tend", "restore", "board", "side_quest", "contract", "hire", "assign", "rest", "train", "perk",
	"order", "trip", "trip", "owner_day", "boat", "repair", "part", "build", "tier", "ship", "sell", "sell_smoked",
	"sell_all", "deliver", "event", "lure", "hand_catch", "hand_catch", "hand_catch", "view", "manager", "festival",
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	SaveGame.save_dir = "user://m31_saves"
	SaveGame.legacy_v1_path = "user://m31_saves/none_v1.json"
	var first: int = 1
	var last: int = 8
	var days: int = 24
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() >= 3:
		first = int(args[0])
		last = int(args[1])
		days = int(args[2])
	for seed_val in range(first, last + 1):
		_twins(seed_val, days)
	for verb: String in [] if args.size() >= 3 else ["set_pots", "haul", "cook", "finish", "hand_catch", "trip"]:
		_check(int(_accepted.get(verb, 0)) > 0, "the random players really did '%s'" % verb)
	print("accepted: ", _accepted)
	if _failures.is_empty():
		print("M31_TWIN_RUNS_OK: %d checks" % _checks)
	else:
		print("M31_TWIN_RUNS_FAILED: %d of %d checks" % [_failures.size(), _checks])
		for f in _failures:
			print(" - ", f)
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _check(ok: bool, what: String, once: String = "") -> void:
	_checks += 1
	if ok or (once != "" and _seen.has(once)):
		return
	_seen[once] = true
	_failures.append(what)
	printerr("FAIL: " + what)


func _twins(seed_val: int, days: int) -> void:
	var live: HarborSim = _harbor(seed_val)
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_val * 104729
	for day in days:
		_play_day(live, dice, seed_val)
		_adds_up(live, seed_val, day)
	var loaded := HarborSim.new(999)
	loaded.autosave_enabled = false
	_check(loaded.from_dict(JSON.parse_string(SaveGame.to_text(live.to_dict())) as Dictionary), "seed %d: the save loads" % seed_val)
	_same(live, loaded, "seed %d right after loading" % seed_val)
	# The player stands in the home harbor after a load.
	live.set_view_harbor(SimHarbor.HOME)
	var dice_b := RandomNumberGenerator.new()
	dice_b.seed = dice.seed
	dice_b.state = dice.state
	for day in days:
		_play_day(live, dice, seed_val)
		_play_day(loaded, dice_b, seed_val)
		if not _same(live, loaded, "seed %d, %d days after loading" % [seed_val, day + 1]):
			break


## Odd seeds start small, even ones with money, crew, branches and the café.
func _harbor(seed_val: int) -> HarborSim:
	var sim := HarborSim.new(seed_val)
	sim.autosave_enabled = false
	sim.story.begin_new_game(false)
	if seed_val % 2 == 1:
		return sim
	for _i in (seed_val * 17) % 120:
		sim.tick_day()
		sim.pending_event = {}
	sim.unlocks.open_all()
	sim.debug_set_tier(4)
	sim.company.money = 30000.0
	sim.company.reputation = 4.0
	sim.company.know_how = 60
	sim.unlock_smoker()
	sim.unlock_bait_station()
	for plot: Array in [["e", "crew_mess"], ["f", "boat_shed"], ["g", "aquarium"], ["h", "training_shed"]]:
		sim.build_on_plot(str(plot[0]), str(plot[1]))
	for project: String in ["pella_cafe", "lighthouse", "ice_house"]:
		sim.town.set_project_open(project, true)
	sim.town.add_hearts("pella", float(seed_val % 6))
	for id: String in ["saltbridge", "kestrel_rock"]:
		sim.branches.unlock_branch(id)
	sim.tackle.bait_cut += 20
	return sim


func _play_day(sim: HarborSim, dice: RandomNumberGenerator, seed_val: int) -> void:
	for _i in 8:
		var verb: String = _verbs[dice.randi() % _verbs.size()]
		var before: String = _text(sim)
		var ok: bool = _act(sim, dice, verb)
		if ok:
			_accepted[verb] = int(_accepted.get(verb, 0)) + 1
		else:
			var diff := _differences(before, _text(sim))
			_check(diff.is_empty(), "seed %d day %d: refused '%s' changed %s" % [seed_val, sim.total_days, verb, ", ".join(diff)], "refused " + verb)
	sim.tick_day()


func _pick(list: Array, dice: RandomNumberGenerator) -> Variant:
	var roll: int = dice.randi()
	return null if list.is_empty() else list[roll % list.size()]


func _crate(list: Array[Dictionary], dice: RandomNumberGenerator) -> int:
	var c: Variant = _pick(list, dice)
	return -1 if c == null else int((c as Dictionary)["id"])


func _ok(result: Variant) -> bool:
	return bool((result as Dictionary).get("ok", false)) if result is Dictionary else bool(result)


## One random move. True when the game accepted it.
func _act(sim: HarborSim, dice: RandomNumberGenerator, verb: String) -> bool:
	var staff: Variant = _pick(sim.hired_staff, dice)
	var staff_id: String = "ghost" if staff == null else str((staff as Dictionary)["id"])
	var boat_id: String = str((_pick(sim.fleet.boats, dice) as Dictionary)["id"])
	var ground: String = str(_pick(sim.fleet.grounds_by_id.keys(), dice))
	var crate: int = _crate(sim.cold_store, dice)
	var n: int = dice.randi() % 5
	match verb:
		"buy_pot":
			return _ok(sim.pots.buy())
		"set_pots":
			var good: Variant = _pick(sim.pots.pot_grounds(), dice)
			return _ok(sim.pots.set_pots(ground if good == null or n == 0 else str((good as Dictionary)["id"]), n))
		"haul":
			var string: Variant = _pick(sim.pots.strings, dice)
			return _ok(sim.pots.haul(-1 if string == null else int((string as Dictionary)["id"])))
		"cook", "pella":
			var ready: Array = sim.kitchen.recipes_by_id.keys().filter(func(id: String) -> bool: return not sim.kitchen.suggest_crates(id).is_empty())
			var recipe: String = str(_pick(sim.kitchen.recipes_by_id.keys() if ready.is_empty() or n == 0 else ready, dice))
			var by: String = "hand" if verb == "cook" else "pella"
			var started: Dictionary = sim.kitchen.start_dish(recipe, sim.kitchen.suggest_crates(recipe), by)
			if _ok(started) and by == "hand" and n > 1: # the rest walk away from the stove
				_check(_ok(sim.kitchen.finish_dish(int((started["dish"] as Dictionary)["id"]), dice.randf())), "a started dish can be scored", "score")
				_accepted["finish"] = int(_accepted.get("finish", 0)) + 1
			return _ok(started)
		"finish":
			var dish: Variant = _pick(sim.kitchen.dishes, dice)
			return _ok(sim.kitchen.finish_dish(-1 if dish == null else int((dish as Dictionary)["id"]), dice.randf()))
		"smoke":
			return _ok(sim.start_smoking(crate))
		"bait":
			return _ok(sim.tackle.craft_live_bait(crate) if n < 2 else sim.tackle.craft_cut_bait(crate))
		"gift":
			return _ok(sim.town.gift_fish(str(_pick(sim.town.npcs_by_id.keys(), dice)), crate))
		"tank":
			return _ok(sim.aquarium.stock_tank(n, crate))
		"release_tank":
			return _ok(sim.aquarium.release_tank(n))
		"tend":
			return _ok(sim.aquarium.tend_tanks())
		"restore":
			return _ok(sim.town.restore_project(str(_pick(sim.town.projects_by_id.keys(), dice))))
		"board":
			var offer: Variant = _pick(sim.quests.board_offers, dice)
			return _ok(sim.quests.accept_board_offer("none" if offer == null else str((offer as Dictionary)["id"])))
		"side_quest":
			return _ok(sim.quests.accept_side_quest(str(_pick(sim.quests.catalog.keys(), dice))))
		"contract":
			return _ok(sim.quests.sign_contract(str(_pick(sim.quests.contract_by_id.keys(), dice))))
		"hire":
			var candidate: Variant = _pick(sim.crew.hiring_pool, dice)
			return _ok(sim.hire_staff("ghost" if candidate == null else str((candidate as Dictionary)["id"])))
		"assign":
			return _ok(sim.crew.assign_to_room(staff_id, str(_pick(SimCrew.ASSIGNABLE_ROOMS, dice))))
		"rest":
			return _ok(sim.crew.assign_to_rest(staff_id))
		"train":
			return _ok(sim.crew.start_training(staff_id, str(_pick(SimCrew.TRAINING_COURSES.keys(), dice))))
		"perk":
			var due: Variant = _pick(sim.crew.pending_perks, dice)
			if due == null:
				return _ok(sim.crew.choose_perk(staff_id, 3, "nope"))
			var who: String = str((due as Dictionary)["staff_id"])
			var level: int = int((due as Dictionary)["level"])
			var choice: Variant = _pick(sim.crew.get_perk_choices(who, level), dice)
			return choice != null and _ok(sim.crew.choose_perk(who, level, str((choice as Dictionary)["id"])))
		"order":
			return _ok(sim.fleet.set_standing_order(boat_id, {"ground_id": ground, "sell_rule": ["keep", "best_buyer", "auction", "smoke"][n % 4]}))
		"trip":
			return _ok(sim.plan_trip(ground, "", "owner" if n == 0 else "crew", {}, [], boat_id))
		"owner_day":
			return sim.auto_owner_sea_day()
		"boat":
			return _ok(sim.fleet.buy_boat(str(_pick(sim.fleet.hulls_by_id.keys(), dice))))
		"repair":
			return _ok(sim.fleet.repair_boat(boat_id))
		"part":
			return _ok(sim.fleet.install_part(str(_pick(sim.fleet.part_data.keys(), dice))))
		"build":
			var plot: Variant = _pick(sim.get_plots(), dice)
			var building: Variant = _pick(sim.get_buildings(), dice)
			if plot == null or building == null:
				return false
			return _ok(sim.build_on_plot(str((plot as Dictionary)["id"]), str((building as Dictionary)["id"])))
		"tier":
			return _ok(sim.start_tier_upgrade())
		"ship":
			var ids: Array[String] = [SimHarbor.HOME, "saltbridge", "kestrel_rock"]
			var passengers: Array = [staff_id] if n == 0 else []
			return _ok(sim.freight.ship(sim.active_harbor().id, ids[n % 3], [crate], [], passengers))
		"sell":
			return _ok(sim.sell_item(crate, str((_pick(sim.buyers, dice) as Dictionary)["id"])))
		"sell_smoked":
			return _ok(sim.sell_item(_crate(sim.smoked_stock, dice), str((_pick(sim.buyers, dice) as Dictionary)["id"]), true))
		"sell_all":
			return n == 0 and _ok(sim.market.sell_all_best_price())
		"deliver":
			return _ok(sim.market.deliver_held_crates())
		"event":
			return _ok(sim.resolve_event(n - 1))
		"lure":
			return _ok(sim.tackle.buy_lure(str((_pick(sim.tackle.catalog(), dice) as Dictionary)["id"])))
		"hand_catch":
			var result := CatchResult.new()
			result.location = ground
			result.season = sim.get_season()
			for _i in 1 + n:
				var sp: Variant = _pick(sim.species_db.catchable_species(ground), dice)
				if sp != null:
					result.add_catch(sp as Dictionary, dice.randf(), true, dice)
			return not sim.ingest_catch_result(result).is_empty() or result.catches.is_empty() == false
		"view":
			return sim.set_view_harbor([SimHarbor.HOME, "saltbridge", "kestrel_rock"][n % 3])
		"manager":
			return _ok(sim.branches.appoint_manager(sim.active_harbor().id, staff_id))
		"festival":
			if sim.get_season() != "autumn" or sim.day_of_season != 15:
				return false
			sim.submit_festival_result(null)
			return true
	_check(false, "unknown verb " + verb, verb)
	return false


# --- What must always hold ---

func _adds_up(sim: HarborSim, seed_val: int, day: int) -> void:
	var tag: String = "seed %d day %d" % [seed_val, day]
	_check(is_finite(sim.company.money), tag + ": money is a number", "money")
	_check(sim.company.reputation >= 0.0 and sim.company.reputation <= SimCompany.MAX_REPUTATION, tag + ": reputation in range", "rep")
	_check(sim.tackle.bait_cut >= 0 and sim.tackle.bait_live >= 0, tag + ": no negative bait", "bait")
	_check(sim.kitchen.dishes.size() <= sim.kitchen.pots(), tag + ": no more dishes than pots on the stove", "stove")
	for dish in sim.kitchen.dishes:
		_check(float(dish["pay"]) > float(dish["raw"]) and float(dish["raw"]) > 0.0, tag + ": a dish beats its raw fish", "dish")
	var ids: Dictionary = {}
	var people: Dictionary = {}
	for h in sim.get_harbors():
		_check(h.pots.pots_out() <= h.pots.owned and h.pots.owned <= SimPots.number("max_per_harbor"), tag + ": pots add up at " + h.id, "pots")
		for list: Array[Dictionary] in [h.inventory.cold_store, h.inventory.smoked_stock, h.inventory.processing_batches]:
			for item in list:
				_check(not ids.has(int(item["id"])) and int(item["qty"]) > 0 and float(item["weight_kg"]) > 0.0, tag + ": crate %s is real and in one place" % str(item["id"]), "crate")
				ids[int(item["id"])] = true
		for m in h.crew.hired_staff:
			_check(not people.has(str(m["id"])), tag + ": %s is in one place" % str(m["id"]), "crew")
			people[str(m["id"])] = true
		for b in h.fleet.boats:
			_check(float(b["condition"]) >= 0.0 and float(b["condition"]) <= 100.0, tag + ": boat condition in range", "boat")
	for m in sim.freight.staff_in_transit():
		_check(not people.has(str(m["id"])), tag + ": %s is not at sea and ashore" % str(m["id"]), "crew")


# --- Comparing saves ---

func _text(sim: HarborSim) -> String:
	var data := sim.to_dict()
	data.erase("saved_at")
	return JSON.stringify(data, "", true, true)


func _same(a: HarborSim, b: HarborSim, when: String) -> bool:
	var diff := _differences(_text(a), _text(b))
	_check(diff.is_empty(), "%s: live and loaded differ at %s" % [when, "; ".join(diff)])
	return diff.is_empty()


## Up to six places where two saves differ. Equal text is the quick way out.
func _differences(a: String, b: String) -> Array[String]:
	var out: Array[String] = []
	if a != b:
		_diff(JSON.parse_string(a), JSON.parse_string(b), "", out)
	return out


func _diff(a: Variant, b: Variant, path: String, out: Array[String]) -> void:
	if out.size() >= 6:
		return
	if a is Dictionary and b is Dictionary:
		var da: Dictionary = a
		var db: Dictionary = b
		for key: Variant in da:
			if db.has(key):
				_diff(da[key], db[key], path + "/" + str(key), out)
			else:
				out.append("%s/%s only before (%s)" % [path, key, str(da[key]).left(60)])
		for key: Variant in db:
			if not da.has(key):
				out.append("%s/%s only after (%s)" % [path, key, str(db[key]).left(60)])
	elif a is Array and b is Array:
		var aa: Array = a
		var ab: Array = b
		if aa.size() != ab.size():
			out.append("%s has %d and %d" % [path, aa.size(), ab.size()])
			return
		for i in aa.size():
			_diff(aa[i], ab[i], "%s/%d" % [path, i], out)
	elif a is float and b is float:
		if absf(float(a) - float(b)) > 1e-6:
			out.append("%s %s and %s" % [path, a, b])
	elif typeof(a) != typeof(b) or a != b:
		out.append("%s %s and %s" % [path, str(a).left(60), str(b).left(60)])

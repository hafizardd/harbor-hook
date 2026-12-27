class_name SimUnlocks
extends SimModule
## Tasks that open gear, boats, boat parts, buildings, buyers and fishing grounds
## (PLAN §0d). Finishing the tasks makes a thing available; money, harbor tier,
## chapter and reputation needs still apply on top.
##
## Keys are "<kind>:<id>", with the tier last for gear and boat parts:
## "ground:kelp_trench", "rod:2", "lure:popper", "hull:cutter", "part:engine:2",
## "building:aquarium", "buyer:restaurant". A key with no entry in
## data/unlocks.json is always open.

const DATA_PATH := "res://data/unlocks.json"
## `hand_kg` tasks may only use these limits, one counter each.
const KG_STEPS: Array[float] = [1.5, 2.0, 4.0, 8.0]
const CLEAN_HANDLING: float = 0.85
const RARE: Array[String] = ["rare", "epic", "legendary"]

var defs: Array[Dictionary] = []
var defs_by_id: Dictionary = {}
## Keys that are open for good, so later losses never lock them again.
var opened: Dictionary = {}
## Progress nothing else in the sim records.
var counts: Dictionary = {}


func module_id() -> String:
	return "unlocks"


func load_data() -> void:
	SimModule.load_json_list(DATA_PATH, "unlocks", defs, defs_by_id)


func is_open(key: String) -> bool:
	return opened.has(key) or not defs_by_id.has(key) or _tasks_done(key)


## The tasks for one key: {label, current, target, done, text}. Empty when none.
func tasks_for(key: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not defs_by_id.has(key):
		return out
	var tasks: Array = (defs_by_id[key] as Dictionary)["tasks"]
	var know_how := _ground_know_how(key)
	if know_how > 0:
		tasks = tasks + [{"metric": "know_how", "target": know_how, "label": Loc.f("Reach %d know-how", know_how)}]
	for task: Dictionary in tasks:
		var target := float(task["target"])
		var current := minf(_value(task), target)
		out.append({
			"label": str(task["label"]),
			"current": current,
			"target": target,
			"done": current >= target - 0.001,
			"text": Loc.f("%s/%s", [_number(current), _number(target)]),
		})
	return out


## "Land 5 fish by hand (2/5)" for the first open task, or "" when it is open.
func reason(key: String) -> String:
	if is_open(key):
		return ""
	for t in tasks_for(key):
		if not bool(t["done"]):
			return Loc.f("%s (%s)", [t["label"], t["text"]])
	return ""


## 0..1 over all tasks of a key.
func progress(key: String) -> float:
	var tasks := tasks_for(key)
	if is_open(key) or tasks.is_empty():
		return 1.0
	var total := 0.0
	for t in tasks:
		total += float(t["current"]) / float(t["target"])
	return total / float(tasks.size())


## Everything still locked that the player can work on now, closest first.
func upcoming() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for def in defs:
		var key := str(def["id"])
		if is_open(key) or not _in_reach(key):
			continue
		var entry := def.duplicate(true)
		entry["progress"] = progress(key)
		entry["tasks"] = tasks_for(key)
		out.append(entry)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["progress"]) > float(b["progress"]))
	return out


## Latches finished keys and tells the HUD about them in one go.
func check(quiet: bool = false) -> void:
	if opened.size() >= defs.size():
		return
	var fresh: Array[Dictionary] = []
	for def in defs:
		var key := str(def["id"])
		if not opened.has(key) and _in_reach(key) and _tasks_done(key):
			opened[key] = true
			fresh.append(def)
	if not fresh.is_empty() and not quiet:
		sim().unlocks_opened.emit(fresh)
		sim().upgrades_changed.emit()


## Opens everything (tests, captures and benches).
func open_all() -> void:
	for def in defs:
		opened[str(def["id"])] = true


# --- Progress hooks ---

func on_catch(entry: Dictionary, ground_id: String) -> void:
	_add("ground:" + ground_id)
	if bool(entry.get("hand_caught", false)):
		_add("hand:" + ground_id)
		var weight := float(entry.get("weight_kg", 0.0))
		for step in KG_STEPS:
			if weight >= step:
				_add("kg:%.1f" % step)
		if float(entry.get("handling", 0.0)) >= CLEAN_HANDLING:
			_add("clean")
		if str(entry.get("rarity", "")) in RARE:
			_add("rare")
		if _is_night_species(str(entry.get("species_id", ""))) or bool(entry.get("night", false)):
			_add("night")
	check()


func on_trip_finished() -> void:
	_add("trips")
	check()


func on_sale(report: Dictionary) -> void:
	var harbor := str(report.get("harbor_id", SimHarbor.HOME))
	_add("sold_kg:" + harbor, float(report.get("weight_kg", 0.0)))
	if str(report.get("grade", "")) == "A" and not bool(report.get("is_smoked", false)):
		_add("grade_a:" + harbor, float(report.get("qty", 0)))
	check()


# --- Internals ---

func _add(counter: String, amount: float = 1.0) -> void:
	counts[counter] = snappedf(float(counts.get(counter, 0.0)) + amount, 0.01)


func _count(counter: String) -> float:
	return float(counts.get(counter, 0.0))


func _tasks_done(key: String) -> bool:
	if not defs_by_id.has(key):
		return true
	var know_how := _ground_know_how(key)
	if know_how > 0 and float(sim().company.know_how) < float(know_how) - 0.001:
		return false
	var tasks: Array = (defs_by_id[key] as Dictionary)["tasks"]
	for task: Dictionary in tasks:
		var target := float(task["target"])
		if _value(task) < target - 0.001:
			return false
	return true


## Uncharted grounds and harbors that are not open yet stay out of the list.
func _in_reach(key: String) -> bool:
	var s := sim()
	var harbor := str((defs_by_id[key] as Dictionary).get("harbor", SimHarbor.HOME))
	if s.get_harbor(harbor) == null:
		return false
	if not key.begins_with("ground:"):
		return true
	return bool((s.home.fleet.grounds_by_id[key.trim_prefix("ground:")] as Dictionary).get("available", false))


func _ground_know_how(key: String) -> int:
	if not key.begins_with("ground:"):
		return 0
	return int((sim().home.fleet.grounds_by_id[key.trim_prefix("ground:")] as Dictionary).get("unlock_know_how", 0))


func _value(task: Dictionary) -> float:
	var s := sim()
	var ground := str(task.get("ground", ""))
	var harbor := str(task.get("harbor", ""))
	match str(task["metric"]):
		"know_how": return float(s.company.know_how)
		"species": return float(s.home.inventory.discovered_species.size())
		"ground_species": return float(s.home.inventory.journal_progress(ground)["discovered"])
		"ground_fish": return _count("ground:" + ground)
		"hand_fish": return float(s.quests.stats["hand_catches"]) if ground == "" else _count("hand:" + ground)
		"hand_kg": return _count("kg:%.1f" % float(task["min_kg"]))
		"hand_clean": return _count("clean")
		"hand_rare": return _count("rare")
		"hand_night": return _count("night")
		"lure_fish": return _lure_fish(str(task["lure"]))
		"trips": return _count("trips")
		"sold_kg": return float(s.quests.stats["sold_weight_kg"]) if harbor == "" else _count("sold_kg:" + harbor)
		"grade_a":
			if harbor != "":
				return _count("grade_a:" + harbor)
			var total := 0.0
			for h in s.get_harbors():
				total += _count("grade_a:" + h.id)
			return total
		"hearts": return s.town.get_hearts(str(task["npc"]))
		"crew": return float(s.all_staff_ids().size())
		"crew_level":
			var best := 0
			for h in s.get_harbors():
				for m in h.crew.hired_staff:
					best = maxi(best, int(m.get("level", 1)))
			return float(best)
		"part_tier": return float(s.home.fleet.part_tier(str(task["slot"])))
	push_error("SimUnlocks: unknown metric %s" % task["metric"])
	return 0.0


## The journal counts every lure per species, also in saves from before M19.
func _lure_fish(lure_id: String) -> float:
	var total := 0
	for page: Dictionary in sim().home.inventory.journal.values():
		total += int((page.get("lures", {}) as Dictionary).get(lure_id, 0))
	return float(total)


func _is_night_species(species_id: String) -> bool:
	return str(sim().species_db.get_by_id(species_id).get("time_of_day", "")) == "night"


## Whole numbers, except part hearts: 1.4/2.
static func _number(v: float) -> String:
	return "%d" % int(v) if is_equal_approx(v, floorf(v)) or v >= 10.0 else "%.1f" % (floorf(v * 10.0) / 10.0)


# --- Save / load ---

func to_dict() -> Dictionary:
	return {"opened": opened.keys(), "counts": counts.duplicate()}


## Runs after every other module, so an older save can be read back in full.
func from_dict(data: Dictionary) -> void:
	opened.clear()
	counts.clear()
	if data.is_empty():
		_adopt_older_save()
		return
	for key: Variant in data.get("opened", []):
		opened[str(key)] = true
	var saved := SimModule.copy_dict(data.get("counts", {}))
	for key: Variant in saved:
		counts[str(key)] = float(saved[key])


## Saves from before the tasks keep everything they own or could already use,
## and past progress counts wherever the game recorded it.
func _adopt_older_save() -> void:
	var s := sim()
	for h in s.get_harbors():
		_add("trips", float(h.fleet.trips_launched - h.fleet.trips.size()))
		for boat in h.fleet.boats:
			opened["hull:" + str(boat["hull"])] = true
		for building in h.layout.get_built_buildings():
			opened["building:" + building] = true
	for slot: String in SimGear.SLOTS:
		for t in range(2, s.gear.tier(slot) + 1):
			opened["%s:%d" % [slot, t]] = true
	for slot: String in SimFleet.PART_SLOTS:
		for t in range(2, s.home.fleet.part_tier(slot) + 1):
			opened["part:%s:%d" % [slot, t]] = true
	for lure: Variant in s.tackle.unlocked_applied.keys() + s.tackle.stock.keys():
		opened["lure:" + str(lure)] = true
	for ground in s.home.fleet.grounds:
		if bool(ground.get("available", false)) and s.company.know_how >= int(ground.get("unlock_know_how", 0)):
			opened["ground:" + str(ground["id"])] = true
	for buyer in s.market.all_buyers:
		if s.company.reputation >= float(buyer.get("min_reputation", 0.0)) and s.get_harbor(str(buyer.get("harbor", SimHarbor.HOME))) != null:
			opened["buyer:" + str(buyer["id"])] = true
	for sale in s.market.sale_history:
		if str(sale.get("grade", "")) == "A" and not bool(sale.get("is_smoked", false)):
			_add("grade_a:" + str(sale.get("harbor_id", SimHarbor.HOME)), float(sale.get("qty", 0)))
	for sp_id: Variant in s.home.inventory.journal:
		var sp := s.species_db.get_by_id(str(sp_id))
		var caught := float((s.home.inventory.journal[sp_id] as Dictionary).get("caught", 0))
		for ground: Variant in sp.get("grounds", []):
			_add("ground:" + str(ground), caught)
	# A record is always one hand-caught fish.
	for sp_id: Variant in s.home.inventory.species_records:
		var weight := s.home.inventory.get_record_weight(str(sp_id))
		for step in KG_STEPS:
			if weight >= step:
				_add("kg:%.1f" % step)
		if SpeciesDB.rarity_of(s.species_db.get_by_id(str(sp_id))) in RARE:
			_add("rare")
		if _is_night_species(str(sp_id)):
			_add("night")
	check(true)

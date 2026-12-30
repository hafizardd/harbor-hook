class_name SimAmbitions
extends SimModule
## Season ambitions (#295): at the start of a season the player picks one of three
## goals of their own, for the angler, the trader or the neighbour. Each has a
## bronze, a silver and a gold step, paid the moment it is reached. The medal goes
## on the shelf when the season ends.

const DATA_PATH := "res://data/ambitions.json"
const PATHS: Array[String] = ["angler", "trader", "neighbour"]
const MEDALS: Array[String] = ["Bronze", "Silver", "Gold"]

var defs: Array[Dictionary] = []
var defs_by_id: Dictionary = {}
var rules: Dictionary = {}

## This season's three offers: {id, steps: [bronze, silver, gold]}.
var offered: Array[Dictionary] = []
## The chosen one: {id, steps, base, reached}; `base` is the counter on that day.
var current: Dictionary = {}
## Seasons since year 1 that `offered` and `current` belong to, -1 before the first.
var season: int = -1
## Finished seasons: {season, id, reached} with 1 to 3 steps.
var medals: Array[Dictionary] = []
var last_id: String = ""


func module_id() -> String:
	return "ambitions"


func load_data() -> void:
	SimModule.load_json_list(DATA_PATH, "ambitions", defs, defs_by_id)
	rules = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH)) as Dictionary


static func season_number(s: HarborSim) -> int:
	return (s.calendar.year - 1) * SimCalendar.SEASONS.size() + s.calendar.season_index


# --- Choosing ---

## The three offers as views, made up on the first call of a season.
func get_offers() -> Array[Dictionary]:
	_open_season()
	var out: Array[Dictionary] = []
	for offer in offered:
		out.append(_view(str(offer["id"]), offer["steps"] as Array, 0.0, 0))
	return out


## Nothing is chosen yet this season.
func needs_choice() -> bool:
	_open_season()
	return current.is_empty()


func choose(id: String) -> Dictionary:
	_open_season()
	if not current.is_empty():
		return {"ok": false, "reason": "You already have a goal for this season."}
	for offer in offered:
		if str(offer["id"]) == id:
			current = {"id": id, "steps": (offer["steps"] as Array).duplicate(), "base": _counter(str((defs_by_id[id] as Dictionary)["metric"])), "reached": 0}
			sim().ambitions_changed.emit()
			return {"ok": true, "reason": ""}
	return {"ok": false, "reason": "That goal is not on offer this season."}


## The chosen goal: {id, name, icon, label, current, target, reached, steps, rewards}.
## `target` is the next step, or the gold step once everything is reached. {} when none.
func get_current() -> Dictionary:
	if current.is_empty() or season != season_number(sim()):
		return {}
	return _view(str(current["id"]), current["steps"] as Array, progress(), int(current["reached"]))


func progress() -> float:
	return maxf(0.0, _counter(str((defs_by_id[str(current["id"])] as Dictionary)["metric"])) - float(current["base"]))


func reward(step: int) -> Dictionary:
	var out: Dictionary = ((rules["rewards"] as Array)[step] as Dictionary).duplicate()
	out["money"] = snappedf(float(out["money"]) * _scale("money_scale"), 10.0)
	return out


func _view(id: String, steps: Array, now: float, reached: int) -> Dictionary:
	var def: Dictionary = defs_by_id[id]
	var target := float(steps[mini(reached, 2)])
	return {
		"id": id,
		"path": str(def["path"]),
		"name": str(def["name"]),
		"icon": str(def["icon"]),
		"text": str(def["text"]),
		"money": bool(def.get("money", false)),
		"label": Loc.f(str(def["label"]), Money.digits(target)),
		"current": minf(now, target),
		"target": target,
		"reached": reached,
		"steps": steps.duplicate(),
	}


# --- The season's course ---

## Pays every step reached since the last look. Called whenever a counter moves.
func check() -> void:
	if current.is_empty() or season != season_number(sim()):
		return
	var s := sim()
	while int(current["reached"]) < 3 and progress() >= float((current["steps"] as Array)[int(current["reached"])]) - 0.001:
		var step := int(current["reached"])
		current["reached"] = step + 1
		var pay := reward(step)
		s.company.add_money(float(pay["money"]))
		s.company.know_how += int(pay["know_how"])
		s.company.add_reputation(float(pay["reputation"]))
		s.ambition_reached.emit(str(MEDALS[step]), str((defs_by_id[str(current["id"])] as Dictionary)["name"]), pay)


func tick_day() -> void:
	check()
	_open_season()


## Closes the last season and lays out new goals when the season has turned.
func _open_season() -> void:
	var s := sim()
	var now := season_number(s)
	if season == now:
		return
	if not current.is_empty():
		if int(current["reached"]) > 0:
			medals.append({"season": season, "id": str(current["id"]), "reached": int(current["reached"])})
		last_id = str(current["id"])
		current = {}
	season = now
	offered.clear()
	# Own dice from the season, so the offers never shift the harbor's other rolls.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([s.rng.seed, now, "ambitions"])
	for path in PATHS:
		var pool: Array[Dictionary] = []
		for def in defs:
			if str(def["path"]) == path and str(def["id"]) != last_id and _can_offer(def):
				pool.append(def)
		if pool.is_empty():
			continue
		var pick := pool[rng.randi_range(0, pool.size() - 1)]
		offered.append({"id": str(pick["id"]), "steps": _steps(pick)})


func _can_offer(def: Dictionary) -> bool:
	var s := sim()
	match str(def.get("needs", "")):
		"skipper": return s.home.crew.has_role("skipper")
		"story": return s.story != null and not s.story.is_over()
		"kitchen": return s.kitchen.closed_reason() == ""
	if str(def["metric"]) == "species":
		return s.species_db.all_species().size() - s.home.inventory.discovered_species.size() >= int((def["steps"] as Array)[2]) + 4
	if str(def["metric"]) == "hearts":
		var room := 0.0
		for npc: Dictionary in s.town.get_npcs(false):
			room += 5.0 - s.town.get_hearts(str(npc["id"]))
		return room >= float((def["steps"] as Array)[2]) * 2.0
	return true


func _steps(def: Dictionary) -> Array:
	var mult := 1.0 if bool(def.get("flat", false)) else _scale("money_scale" if bool(def.get("money", false)) else "rank_scale")
	var out: Array = []
	for step: Variant in def["steps"] as Array:
		var value := float(step) * mult
		out.append(snappedf(value, 50.0) if value >= 500.0 else (snappedf(value, 5.0) if value >= 50.0 else roundf(value)))
	return out


func _scale(key: String) -> float:
	var list: Array = rules[key]
	return float(list[clampi(sim().quests.chapter_rank(), 0, list.size() - 1)])


## Career counters that only ever grow.
func _counter(metric: String) -> float:
	var s := sim()
	match metric:
		"hand_fish": return float(s.quests.stats.get("hand_catches", 0))
		"species": return float(s.home.inventory.discovered_species.size())
		"sold_money": return float(s.quests.stats.get("sold_money", 0.0))
		"sold_kg": return float(s.quests.stats.get("sold_weight_kg", 0.0))
		"trips": return float(s.unlocks.counts.get("trips", 0.0))
		"grade_a":
			var total := 0.0
			for h in s.get_harbors():
				total += float(s.unlocks.counts.get("grade_a:" + h.id, 0.0))
			return total
		"hearts":
			var hearts := 0.0
			for value: Variant in s.town.npc_hearts.values():
				hearts += float(value)
			return snappedf(hearts, 0.01)
		"requests":
			var done := 0
			for view in s.quests.get_quests_by_type("", "completed"):
				if str(view["type"]) != "story":
					done += 1
			for times: Variant in s.quests.finished_contracts.values():
				done += int(times)
			return float(done)
		"dishes":
			var dishes := 0
			for times: Variant in s.kitchen.cooked.values():
				dishes += int(times)
			return float(dishes)
	push_error("SimAmbitions: unknown metric %s" % metric)
	return 0.0


# --- Save / load ---

func to_dict() -> Dictionary:
	return {
		"season": season,
		"offered": offered.duplicate(true),
		"current": current.duplicate(true),
		"medals": medals.duplicate(true),
		"last_id": last_id,
	}


func from_dict(data: Dictionary) -> void:
	season = int(data.get("season", -1))
	last_id = str(data.get("last_id", ""))
	offered.clear()
	for offer in SimModule.copy_dict_array(data.get("offered", [])):
		if defs_by_id.has(str(offer.get("id", ""))):
			offered.append(offer)
	current = SimModule.copy_dict(data.get("current", {}))
	if not current.is_empty() and not defs_by_id.has(str(current.get("id", ""))):
		current = {}
	medals.clear()
	for medal in SimModule.copy_dict_array(data.get("medals", [])):
		if defs_by_id.has(str(medal.get("id", ""))):
			medals.append(medal)

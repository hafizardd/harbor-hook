class_name SimDifficulty
extends SimModule
## How hard the harbor is (#308): Calm, Salty or Stormy, picked for a new harbor.
## data/difficulty.json holds one row of factors a level, and Calm is 1 in all of
## them, so a sim made in code and a save from before the levels stay as they were.
## The level can be lowered later, never raised.

const DATA_PATH := "res://data/difficulty.json"
const CALM := "calm"
## What the menu offers first.
const SUGGESTED := "salty"

var level: String = CALM
var levels: Array[Dictionary] = []
var levels_by_id: Dictionary = {}


func module_id() -> String:
	return "difficulty"


func load_data() -> void:
	SimModule.load_json_list(DATA_PATH, "levels", levels, levels_by_id)


## The levels in order, for a screen that has no sim yet.
static func read_levels() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	SimModule.load_json_list(DATA_PATH, "levels", out, {})
	return out


func factor(key: String) -> float:
	return float((levels_by_id.get(level, {}) as Dictionary).get(key, 1.0))


func label() -> String:
	return str((levels_by_id.get(level, {}) as Dictionary).get("name", ""))


func rank(id: String) -> int:
	for i in levels.size():
		if str(levels[i]["id"]) == id:
			return i
	return -1


## The level of a new harbor.
func begin(id: String) -> void:
	_set_level(id)


## False for a harder level, an unknown one, or the one you are on.
func lower_to(id: String) -> bool:
	if rank(id) < 0 or rank(id) >= rank(level):
		return false
	_set_level(id)
	sim().upgrades_changed.emit()
	return true


func _set_level(id: String) -> void:
	var before := factor("big_costs")
	level = id if levels_by_id.has(id) else CALM
	apply_costs()
	# The boats already on the used list follow, or the level would be a sale.
	var change := factor("big_costs") / before
	for h in sim().get_harbors():
		for listing in h.fleet.used_listings:
			for key: String in ["price", "full_price"]:
				listing[key] = snappedf(float(listing[key]) * change, 5.0)


## Boats, gear, parts, buildings, tiers, town projects and charters cost more on a
## harder level. The panels read those numbers straight from the loaded data, so
## the data itself is scaled, always from the number in the file.
func apply_costs() -> void:
	var s := sim()
	var by := factor("big_costs")
	for slot: String in SimGear.SLOTS:
		for t in s.gear.max_tier(slot):
			_scale(s.gear.tier_entry(slot, t + 1), "cost", by)
	for project in s.town.projects:
		_scale(project, "cost", factor("town_costs"))
	for def in s.branches.defs:
		if def.has("charter"):
			_scale(def["charter"] as Dictionary, "cost", by)
	for h in s.get_harbors():
		for hull in h.fleet.hulls:
			_scale(hull, "price", by)
		for slot: String in h.fleet.part_data:
			for t in h.fleet.max_part_tier(slot):
				_scale(h.fleet.part_entry(slot, t + 1), "cost", by)
		for building in h.layout.buildings:
			# These two are bought at the fixed price on their own button.
			if str(building["id"]) not in ["smoker", "bait_station"]:
				_scale(building, "cost", by)
		for tier in h.layout.tiers:
			# The first dock closes chapter one, and slow players save for it longest.
			if int(tier.get("tier", 0)) != 2:
				_scale(tier, "cost", by)


static func _scale(row: Dictionary, key: String, by: float) -> void:
	if not row.has(key):
		return
	var base_key := "base_" + key
	if not row.has(base_key):
		row[base_key] = row[key]
	var base := float(row[base_key])
	row[key] = base if is_equal_approx(by, 1.0) else snappedf(base * by, 50.0 if base >= 1000.0 else 5.0)


func to_dict() -> Dictionary:
	return {"level": level}


func from_dict(data: Dictionary) -> void:
	var id := str(data.get("level", CALM))
	level = id if levels_by_id.has(id) else CALM

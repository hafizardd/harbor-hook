class_name SimQuests
extends SimModule
## Tutorial goals today; the full quest system (story, townsfolk requests,
## journal, contracts) arrives in M13. M10 adds Gunnar's master rod.

const MASTER_ROD_SPECIES: int = 10

## Prologue goals completed so far. A goal stays done once reached (and
## migrated v1 saves keep theirs).
var completed: Dictionary = {}
## Gunnar's master rod hook: set once ten species are in the journal.
var master_rod: bool = false


func module_id() -> String:
	return "quests"


## True once ten species have been discovered (or the flag is already in a save).
func master_rod_ready() -> bool:
	if not master_rod:
		var s := sim()
		master_rod = s != null and s.inventory.discovered_species.size() >= MASTER_ROD_SPECIES
	return master_rod


func get_goals() -> Array[Dictionary]:
	var goals := _live_goals()
	for g in goals:
		var id := str(g["id"])
		if bool(g["done"]):
			completed[id] = true
		elif completed.has(id):
			g["done"] = true
	return goals


func _live_goals() -> Array[Dictionary]:
	var s := sim()
	var found := s.inventory.discovered_species.size()
	return [
		{"id": "catch_first", "label": "Catch your first fish (F)", "done": not s.inventory.discovered_species.is_empty()},
		{"id": "first_sale", "label": "Sell catch in Market", "done": not s.market.sale_history.is_empty()},
		{"id": "hire_crew", "label": "Hire a skipper (Staff)", "done": s.crew.has_role("skipper")},
		{"id": "launch_trip", "label": "Send the boat on a crew trip", "done": s.fleet.trips_launched > 0},
		{"id": "build_smoker", "label": "Build Smoker & smoke a crate", "done": s.layout.smoker_unlocked and s.inventory.crates_smoked > 0},
		{"id": "enter_festival", "label": "Enter the Harbor Festival", "done": s.events.festival_entries > 0},
		{
			"id": "master_rod",
			"label": "Gunnar's master rod: catch 10 species (%d/%d)" % [mini(found, MASTER_ROD_SPECIES), MASTER_ROD_SPECIES],
			"done": master_rod_ready(),
		},
	]


func to_dict() -> Dictionary:
	get_goals() # record anything reached since the last check
	var done: Array = completed.keys()
	done.sort()
	return {
		"prologue_goals_done": done,
		"master_rod": master_rod_ready(),
	}


func from_dict(data: Dictionary) -> void:
	completed.clear()
	for id in data.get("prologue_goals_done", []):
		completed[str(id)] = true
	master_rod = bool(data.get("master_rod", false))

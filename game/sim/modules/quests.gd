class_name SimQuests
extends SimModule
## Tutorial goals today; the full quest system (story, townsfolk requests,
## journal, contracts) arrives in M13.

func module_id() -> String:
	return "quests"


func get_goals() -> Array[Dictionary]:
	var s := sim()
	return [
		{"id": "catch_first", "label": "Catch your first fish (F)", "done": not s.inventory.discovered_species.is_empty()},
		{"id": "first_sale", "label": "Sell catch in Market", "done": not s.market.sale_history.is_empty()},
		{"id": "launch_trip", "label": "Send the boat on a crew trip", "done": s.fleet.trips_launched > 0},
		{"id": "hire_crew", "label": "Hire your first crew member", "done": not s.crew.hired_staff.is_empty()},
		{"id": "build_smoker", "label": "Build Smoker & smoke a crate", "done": s.layout.smoker_unlocked and s.inventory.crates_smoked > 0},
		{"id": "enter_festival", "label": "Enter the Harbor Festival", "done": s.events.festival_entries > 0},
	]

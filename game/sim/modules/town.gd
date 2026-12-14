class_name SimTown
extends SimModule
## Town restoration projects (PLAN §4.5). M11 stores the catalog and open/closed
## state; bonuses and friendship arrive in M13 / M15.

const DATA_PATH := "res://data/town_projects.json"

var projects: Array[Dictionary] = []
var projects_by_id: Dictionary = {}
## Project id -> true, only for open projects.
var restoration: Dictionary = {}


func module_id() -> String:
	return "town"


func load_data() -> void:
	SimModule.load_json_list(DATA_PATH, "projects", projects, projects_by_id)


func get_projects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for project: Dictionary in projects:
		var entry: Dictionary = project.duplicate(true)
		entry["open"] = is_open(str(entry.get("id", "")))
		out.append(entry)
	return out


func is_open(project_id: String) -> bool:
	if not projects_by_id.has(project_id):
		return false
	return bool(restoration.get(project_id, false))


## Opens or closes a restoration project. False for an unknown project.
func set_project_open(project_id: String, open: bool) -> bool:
	if not projects_by_id.has(project_id):
		return false
	var was_open := bool(restoration.get(project_id, false))
	if was_open == open:
		return true
	if open:
		restoration[project_id] = true
	else:
		restoration.erase(project_id)
	var s := sim()
	if s != null:
		s.town_changed.emit(project_id, open)
		s.upgrades_changed.emit()
	return true


## Flips a project and returns its new open state. Unknown ids return false.
func toggle_project(project_id: String) -> bool:
	if not projects_by_id.has(project_id):
		return false
	var new_state := not is_open(project_id)
	set_project_open(project_id, new_state)
	return new_state


func open_count() -> int:
	var count := 0
	for project: Dictionary in projects:
		if bool(restoration.get(str(project.get("id", "")), false)):
			count += 1
	return count


func to_dict() -> Dictionary:
	return {"restoration": restoration.duplicate()}


func from_dict(data: Dictionary) -> void:
	restoration.clear()
	var raw: Variant = data.get("restoration", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return
	var saved: Dictionary = raw as Dictionary
	for key: Variant in saved:
		var project_id := str(key)
		if bool(saved[key]) and projects_by_id.has(project_id):
			restoration[project_id] = true

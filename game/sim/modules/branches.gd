class_name SimBranches
extends SimModule
## Branch harbors slot (M15 #85 unlocks Saltbridge route; M16 expands with full
## branch dioramas, rosters, freight and managers).

const KNOWN_BRANCHES := {
	"saltbridge": {"id": "saltbridge", "name": "Saltbridge", "description": "Mainland coast town with deep waters and a cannery buyer."},
	"kestrel_rock": {"id": "kestrel_rock", "name": "Kestrel Rock", "description": "Remote outpost island known for trophy and legendary waters."},
}

var unlocked_branches: Dictionary = {}


func module_id() -> String:
	return "branches"


func unlock_branch(branch_id: String) -> bool:
	if branch_id == "" or not KNOWN_BRANCHES.has(branch_id):
		return false
	if bool(unlocked_branches.get(branch_id, false)):
		return false
	unlocked_branches[branch_id] = true
	var s := sim()
	if s != null:
		s.upgrades_changed.emit()
	return true


func is_branch_open(branch_id: String) -> bool:
	return bool(unlocked_branches.get(branch_id, false))


func get_open_branches() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for bid: String in KNOWN_BRANCHES:
		if is_branch_open(bid):
			out.append((KNOWN_BRANCHES[bid] as Dictionary).duplicate(true))
	return out


func to_dict() -> Dictionary:
	if unlocked_branches.is_empty():
		return {}
	return {"unlocked_branches": unlocked_branches.duplicate()}


func from_dict(data: Dictionary) -> void:
	unlocked_branches.clear()
	var raw: Variant = data.get("unlocked_branches", {})
	if typeof(raw) == TYPE_DICTIONARY:
		for k: Variant in (raw as Dictionary):
			if bool((raw as Dictionary)[k]):
				unlocked_branches[str(k)] = true

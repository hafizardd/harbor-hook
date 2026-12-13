class_name SimCrew
extends SimModule
## Hiring pool, hired staff, wages and crew skill.
## v4 (M12) adds levels, perks, traits, roles and fatigue here.

var staff_pool: Array[Dictionary] = []
var staff_by_id: Dictionary = {}
var hired_staff: Array[Dictionary] = []
var crew_skill: float = 0.68


func module_id() -> String:
	return "crew"


func load_data() -> void:
	SimModule.load_json_list("res://data/staff.json", "staff", staff_pool, staff_by_id)


func get_available_staff() -> Array[Dictionary]:
	var hired_ids: Dictionary = {}
	for s in hired_staff:
		hired_ids[str(s["id"])] = true
	var out: Array[Dictionary] = []
	for s in staff_pool:
		if not hired_ids.has(str(s["id"])):
			out.append(s)
	return out


func hire_staff(staff_id: String) -> Dictionary:
	var s := sim()
	if not staff_by_id.has(staff_id):
		return {"ok": false, "reason": "Unknown candidate."}
	for m in hired_staff:
		if str(m["id"]) == staff_id:
			return {"ok": false, "reason": "Already hired."}
	var cand: Dictionary = staff_by_id[staff_id]
	var cost := float(cand.get("hire_cost", 50))
	if s.company.money < cost:
		return {"ok": false, "reason": "Need $%.0f to hire %s." % [cost, cand["name"]]}
	s.company.add_money(-cost)
	var member := cand.duplicate(true)
	member["morale"] = 0.85
	hired_staff.append(member)
	recompute_crew_skill()
	s.staff_changed.emit(hired_staff)
	return {"ok": true, "member": member}


func recompute_crew_skill() -> void:
	var best_skill := 0.68
	for m in hired_staff:
		var role := str(m.get("role", ""))
		if role == "skipper":
			best_skill = maxf(best_skill, float(m.get("skill", 0.75)))
		elif role == "deckhand":
			best_skill = minf(1.0, best_skill + 0.06)
	if sim().layout.net_loft_level >= 2:
		best_skill = minf(1.0, best_skill + 0.06)
	crew_skill = snappedf(best_skill, 0.01)


func get_daily_wages() -> float:
	var total := 0.0
	for m in hired_staff:
		total += float(m.get("daily_wage", 4))
	return total


func to_dict() -> Dictionary:
	return {
		"crew_skill": crew_skill,
		"hired_staff": hired_staff.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	crew_skill = float(data.get("crew_skill", 0.68))
	hired_staff = SimModule.copy_dict_array(data.get("hired_staff", []))

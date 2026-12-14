class_name SimCrew
extends SimModule
## Hiring pool, hired staff, wages and crew skill.
## v4 (M12) adds levels, perks, traits, roles and fatigue here.

var staff_pool: Array[Dictionary] = []
var staff_by_id: Dictionary = {}
var hired_staff: Array[Dictionary] = []
var crew_skill: float = 0.0

const DECKHAND_BONUS: float = 0.06
const NET_LOFT_BONUS: float = 0.06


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
	member["level"] = 1
	member["xp"] = 0
	member["assignment"] = ""
	hired_staff.append(member)
	recompute_crew_skill()
	s.staff_changed.emit(hired_staff)
	return {"ok": true, "member": member}


## Best crew the company could send right now: the best hired skipper plus
## every hired deckhand. With no hired skipper the crew cannot sail, so 0.
func recompute_crew_skill() -> void:
	var skipper_ids: Array[String] = []
	var deckhand_ids: Array[String] = []
	for m in hired_staff:
		match str(m.get("role", "")):
			"skipper":
				skipper_ids.append(str(m["id"]))
			"deckhand":
				deckhand_ids.append(str(m["id"]))
	var best := best_skipper_id(skipper_ids)
	crew_skill = 0.0 if best == "" else trip_skill(best, deckhand_ids)


## Skill of one boat crew (hired skipper + deckhands), 0..1.
func trip_skill(skipper_id: String, deckhand_ids: Array) -> float:
	var skipper := get_member(skipper_id)
	if skipper.is_empty():
		return 0.0
	var skill := float(skipper.get("skill", 0.75))
	for _id in deckhand_ids:
		skill = minf(1.0, skill + DECKHAND_BONUS)
	if sim().layout.net_loft_level >= 2:
		skill = minf(1.0, skill + NET_LOFT_BONUS)
	return snappedf(skill, 0.01)


func get_member(staff_id: String) -> Dictionary:
	for m in hired_staff:
		if str(m["id"]) == staff_id:
			return m
	return {}


func is_hired(staff_id: String) -> bool:
	return not get_member(staff_id).is_empty()


## Where a hired member is right now: "" when free at the harbor, else a
## boat id while at sea.
func get_assignment(staff_id: String) -> String:
	return str(get_member(staff_id).get("assignment", ""))


func is_busy(staff_id: String) -> bool:
	return get_assignment(staff_id) != ""


func set_assignment(staff_ids: Array, assignment: String) -> void:
	for id in staff_ids:
		var m := get_member(str(id))
		if not m.is_empty():
			m["assignment"] = assignment


## Skipper's presence (PLAN §7.7): the owner sailing with the crew lifts morale.
func adjust_morale(staff_ids: Array, delta: float) -> void:
	for raw_id in staff_ids:
		var m := get_member(str(raw_id))
		if not m.is_empty():
			m["morale"] = clampf(float(m.get("morale", 0.85)) + delta, 0.0, 1.0)


func has_role(role: String) -> bool:
	for m in hired_staff:
		if str(m.get("role", "")) == role:
			return true
	return false


## Hired, free members with the given role.
func get_available(role: String) -> Array[String]:
	var out: Array[String] = []
	for m in hired_staff:
		if str(m.get("role", "")) == role and str(m.get("assignment", "")) == "":
			out.append(str(m["id"]))
	return out


func best_skipper_id(candidate_ids: Array) -> String:
	var best_id := ""
	var best_skill := -1.0
	for id in candidate_ids:
		var skill := float(get_member(str(id)).get("skill", 0.0))
		if skill > best_skill:
			best_skill = skill
			best_id = str(id)
	return best_id


func get_daily_wages() -> float:
	var total := 0.0
	for m in hired_staff:
		total += float(m.get("daily_wage", 4))
	return total


func to_dict() -> Dictionary:
	return {
		"hired_staff": hired_staff.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	hired_staff = SimModule.copy_dict_array(data.get("hired_staff", []))
	for m in hired_staff:
		# Fields added in v2; older members get defaults.
		var cand: Dictionary = staff_by_id.get(str(m.get("id", "")), {})
		for k in ["name", "role", "skill", "trait", "daily_wage"]:
			if not m.has(k) and cand.has(k):
				m[k] = cand[k]
		m["morale"] = float(m.get("morale", 0.85))
		m["level"] = int(m.get("level", 1))
		m["xp"] = int(m.get("xp", 0))
		m["assignment"] = str(m.get("assignment", ""))
	recompute_crew_skill()

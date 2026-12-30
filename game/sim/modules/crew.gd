class_name SimCrew
extends SimModule
## Crew 2.0 (PLAN §10): hiring board + Boat Club trainees, levels 1-10 with XP,
## fatigue & morale, role perks at levels 3/6/9, traits & pair effects,
## Mechanic & Cook support roles, single-place assignments, and Training Shed.

const TRAITS_PATH := "res://data/traits.json"
const PERKS_PATH := "res://data/crew_perks.json"
const ROLES: Array[String] = ["skipper", "deckhand", "processor", "clerk", "mechanic", "cook"]
const ASSIGNABLE_ROOMS: Array[String] = ["office", "cold_store", "smoker", "net_loft", "bait_station", "crew_mess", "training_shed", "sales_counter", "boat_shed", "aquarium", "cannery"]
const PERK_LEVELS: Array[int] = [3, 6, 9]
const MAX_LEVEL: int = 10
const HIRING_REFRESH_DAYS: int = 7

## Total XP required to reach level N (index N, 1-based).
const XP_TABLE: Array[int] = [0, 0, 100, 240, 420, 640, 900, 1200, 1540, 1920, 2340]
const DECKHAND_BONUS: float = 0.06
const NET_LOFT_BONUS: float = 0.06
const BASE_FATIGUE_RECOVERY: float = 12.0
const REST_FATIGUE_RECOVERY: float = 24.0
const SEA_FATIGUE_PER_DAY: float = 10.0

## Training Shed courses: id -> {days, cost, xp, label}
const TRAINING_COURSES := {
	"drill": {"id": "drill", "label": "Quick Drill", "days": 2, "cost": 40.0, "xp": 80},
	"course": {"id": "course", "label": "Deck Course", "days": 4, "cost": 75.0, "xp": 180},
	"master": {"id": "master", "label": "Master Class", "days": 6, "cost": 110.0, "xp": 300},
}

const FIRST_NAMES: Array[String] = [
	"Astrid", "Bjorn", "Cora", "Dahl", "Einar", "Frey", "Greta", "Halvor",
	"Inga", "Jon", "Kari", "Lars", "Maren", "Nils", "Oda", "Per",
	"Runa", "Soren", "Tove", "Ulf", "Viggo", "Ylva", "Sanna", "Keld",
]
const LAST_NAMES: Array[String] = [
	"Berg", "Dahl", "Eide", "Fisk", "Grove", "Holm", "Lund", "Moen",
	"Ness", "Olsen", "Reed", "Strand", "Tide", "Vik", "Wren", "Skow",
]
const COAT_PALETTE: Array[String] = [
	"#3d6b82", "#214e5e", "#7c4734", "#3f6a56", "#4f6d7a", "#475569", "#8f4f3f", "#2e5a5f",
]
const HAT_PALETTE: Array[String] = [
	"#d97b29", "#f2c14e", "#e8dcc8", "#c94c4c", "#f2662b", "#e0a938", "#f5ecd8", "#3d6b82",
]
## First names that get a look from the "f" pool of looks.json, the rest from "m".
const WOMEN: Array[String] = ["Astrid", "Cora", "Frey", "Greta", "Inga", "Kari", "Maren", "Oda", "Runa", "Tove", "Ylva", "Sanna"]

var staff_pool: Array[Dictionary] = []
var staff_by_id: Dictionary = {}
var hired_staff: Array[Dictionary] = []
var hiring_pool: Array[Dictionary] = [] # weekly rotating candidates (#59)
var hiring_week: int = -1
var hiring_pool_count: int = 0 # boards posted at a branch so far
var days_until_refresh: int = HIRING_REFRESH_DAYS
var training_sessions: Array[Dictionary] = [] # {staff_id, course_id, days_left, days_total, xp}
var pending_perks: Array[Dictionary] = [] # {staff_id, level}

var traits_list: Array[Dictionary] = []
var traits_by_id: Dictionary = {}
var trait_pairs: Array[Dictionary] = []
var perk_table: Dictionary = {} # role -> { "3": [...], "6": [...], "9": [...] }
var _perk_effects_by_key: Dictionary = {} # "role|perk_id" -> effects Dictionary (read-only)
var crew_skill: float = 0.0


func module_id() -> String:
	return "crew"


func load_data() -> void:
	SimModule.load_json_list("res://data/staff.json", "staff", staff_pool, staff_by_id)
	_load_traits()
	_load_perks()
	refresh_hiring_pool(0)


func _load_traits() -> void:
	traits_list.clear()
	traits_by_id.clear()
	trait_pairs.clear()
	if not FileAccess.file_exists(TRAITS_PATH):
		push_error("SimCrew: missing %s" % TRAITS_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TRAITS_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("SimCrew: invalid JSON in %s" % TRAITS_PATH)
		return
	for t: Variant in (parsed as Dictionary).get("traits", []):
		if typeof(t) == TYPE_DICTIONARY and (t as Dictionary).has("id"):
			var d: Dictionary = (t as Dictionary).duplicate(true)
			traits_list.append(d)
			traits_by_id[str(d["id"])] = d
	for p: Variant in (parsed as Dictionary).get("pairs", []):
		if typeof(p) == TYPE_DICTIONARY:
			trait_pairs.append((p as Dictionary).duplicate(true))


func _load_perks() -> void:
	perk_table.clear()
	_perk_effects_by_key.clear()
	if not FileAccess.file_exists(PERKS_PATH):
		push_error("SimCrew: missing %s" % PERKS_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PERKS_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("SimCrew: invalid JSON in %s" % PERKS_PATH)
		return
	var raw: Variant = (parsed as Dictionary).get("perks", {})
	if typeof(raw) == TYPE_DICTIONARY:
		perk_table = (raw as Dictionary).duplicate(true)
		for role_key: Variant in perk_table:
			var rname := str(role_key)
			var role_map: Dictionary = perk_table[role_key] as Dictionary
			for lv_key: Variant in role_map:
				for item: Variant in (role_map[lv_key] as Array):
					if typeof(item) == TYPE_DICTIONARY:
						var d: Dictionary = item as Dictionary
						var pid := str(d.get("id", ""))
						if pid != "":
							var eff: Variant = d.get("effects", {})
							if typeof(eff) == TYPE_DICTIONARY:
								_perk_effects_by_key["%s|%s" % [rname, pid]] = eff as Dictionary


# --- Candidates & weekly hiring board (#59) ---

func refresh_hiring_pool(week_index: int) -> void:
	hiring_week = week_index
	days_until_refresh = HIRING_REFRESH_DAYS
	hiring_pool.clear()
	var s := sim()
	var rng := RandomNumberGenerator.new()
	var base_seed := int(s.rng.seed) if s != null else 2026
	rng.seed = base_seed + week_index * 1009 + 7717 + harbor_seed()

	var count := rng.randi_range(3, 5)
	var used_names: Dictionary = {}
	for m in hired_staff:
		used_names[str(m.get("name", ""))] = true

	if harbor_id != SimHarbor.HOME:
		_fill_branch_board(rng, week_index, used_names)
		return

	var guaranteed_roles: Array[String] = ["skipper", "deckhand", "mechanic", "cook"]
	for i in range(count):
		var role: String = guaranteed_roles[i] if i < guaranteed_roles.size() and week_index > 0 else ROLES[rng.randi() % ROLES.size()]
		if i == 0 and week_index == 0:
			role = "mechanic"
		elif i == 1 and week_index == 0:
			role = "cook"
		var cand := _generate_candidate(rng, week_index, i, role, false, used_names)
		hiring_pool.append(cand)

	# Boat Club town project adds 1-2 cheap level-1 trainees (#59).
	if s != null and s.town != null and s.town.is_open("boat_club"):
		var t_count := rng.randi_range(1, 2)
		for j in range(t_count):
			var trainee := _generate_candidate(rng, week_index, 10 + j, "deckhand", true, used_names)
			hiring_pool.append(trainee)


## A branch board always has a skipper, a deckhand and a clerk to start a crew
## with. Every fourth week the clerk is a veteran who can manage the harbor.
func _fill_branch_board(rng: RandomNumberGenerator, week_index: int, used_names: Dictionary) -> void:
	var roles: Array[String] = ["skipper", "deckhand", "clerk", "deckhand", "processor"]
	for i in range(rng.randi_range(4, 5)):
		var cand := _generate_candidate(rng, week_index, i, roles[i], false, used_names)
		cand["id"] = "%s_%s" % [str(cand["id"]), harbor_id]
		if roles[i] == "clerk" and (hiring_pool_count % 4) == 0:
			cand["level"] = 5
			cand["xp"] = XP_TABLE[5]
			cand["hire_cost"] = int(cand["hire_cost"]) + 260
			cand["daily_wage"] = int(cand["daily_wage"]) + 2
		hiring_pool.append(cand)
	hiring_pool_count += 1


## Takes a member off this harbor's books for a ferry trip, with any perk
## choices still waiting.
func release_member(staff_id: String, perks_out: Array) -> Dictionary:
	var m := get_member(staff_id)
	hired_staff.erase(m)
	m["assignment"] = ""
	for i in range(pending_perks.size() - 1, -1, -1):
		if str(pending_perks[i].get("staff_id", "")) == staff_id:
			perks_out.append(pending_perks[i])
			pending_perks.remove_at(i)
	recompute_crew_skill()
	return m


func receive_member(m: Dictionary) -> void:
	hired_staff.append(_normalize_member(m))


func _generate_candidate(rng: RandomNumberGenerator, week_index: int, idx: int, role: String, is_trainee: bool, used_names: Dictionary) -> Dictionary:
	var full_name := ""
	for _attempt in range(12):
		var candidate_name := "%s %s" % [FIRST_NAMES[rng.randi() % FIRST_NAMES.size()], LAST_NAMES[rng.randi() % LAST_NAMES.size()]]
		if not used_names.has(candidate_name):
			full_name = candidate_name
			used_names[full_name] = true
			break
	if full_name == "":
		full_name = "Hand #%d" % (week_index * 10 + idx)

	var base_skill := 0.54 if is_trainee else rng.randf_range(0.68, 0.86)
	var picked_traits: Array[String] = _roll_traits(rng, 2)
	var first_trait_name := trait_name(picked_traits[0]) if not picked_traits.is_empty() else "Steady"
	var hire_cost := 20 if is_trainee else int(round(45.0 + (base_skill - 0.65) * 180.0))
	var daily_wage := 2 if is_trainee else maxi(4, int(round(3.0 + (base_skill - 0.60) * 14.0)))
	return {
		"id": "hire_w%d_%d%s" % [week_index, idx, "_tr" if is_trainee else ""],
		"name": full_name,
		"role": role,
		"skill": snappedf(base_skill, 0.01),
		"trait": first_trait_name,
		"traits": picked_traits,
		"traits_revealed": 1,
		"hire_cost": hire_cost,
		"daily_wage": daily_wage,
		"is_trainee": is_trainee,
		"from_board": true,
		"model": _free_look(full_name, role, idx if role == "mechanic" else rng.randi()),
		"coat_color": COAT_PALETTE[rng.randi() % COAT_PALETTE.size()],
		"hat_color": HAT_PALETTE[rng.randi() % HAT_PALETTE.size()],
	}


func _roll_traits(rng: RandomNumberGenerator, count: int) -> Array[String]:
	var out: Array[String] = []
	if traits_list.is_empty():
		return out
	var pool := traits_list.duplicate()
	for _i in range(mini(count, pool.size())):
		var idx := rng.randi() % pool.size()
		out.append(str((pool[idx] as Dictionary)["id"]))
		pool.remove_at(idx)
	return out


func get_hiring_board() -> Array[Dictionary]:
	var hired_ids := _hired_id_set()
	var out: Array[Dictionary] = []
	for cand in hiring_pool:
		if not hired_ids.has(str(cand["id"])):
			out.append(cand)
	return out


## Returns named available staff (legacy callers & tests expect staff.json entries here).
func get_available_staff() -> Array[Dictionary]:
	var hired_ids := _hired_id_set()
	var out: Array[Dictionary] = []
	for s in staff_pool:
		if not hired_ids.has(str(s["id"])):
			out.append(s)
	return out


func _find_candidate(staff_id: String) -> Dictionary:
	if staff_by_id.has(staff_id):
		return staff_by_id[staff_id]
	for cand in hiring_pool:
		if str(cand.get("id", "")) == staff_id:
			return cand
	return {}


func _hired_id_set() -> Dictionary:
	return sim().all_staff_ids()


func hire_staff(staff_id: String) -> Dictionary:
	var s := sim()
	var cand := _find_candidate(staff_id)
	if cand.is_empty():
		return {"ok": false, "reason": "Unknown candidate."}
	if _hired_id_set().has(staff_id):
		return {"ok": false, "reason": "Already hired."}
	var cost := float(cand.get("hire_cost", 50))
	if s.company.money < cost:
		return {"ok": false, "reason": Loc.f("Need $%.0f to hire %s.", [cost, cand["name"]])}
	s.company.add_money(-cost)
	var member := _normalize_member(cand.duplicate(true))
	member["traits_revealed"] = 1 # reveal 1 before hire; rest revealed after first trip
	hired_staff.append(member)
	s.book("hiring", cost)
	for lv in PERK_LEVELS:
		if int(member["level"]) >= lv:
			_queue_perk_choice(staff_id, lv)
	recompute_crew_skill()
	s.emit_local(&"staff_changed", [hired_staff])
	if s.quests != null:
		s.quests.on_hire(member)
	return {"ok": true, "member": member}


func _normalize_member(m: Dictionary) -> Dictionary:
	var mid := str(m.get("id", ""))
	var cand: Dictionary = staff_by_id.get(mid, {})
	for k in ["name", "role", "skill", "trait", "daily_wage", "model", "coat_color", "hat_color"]:
		if not m.has(k) and cand.has(k):
			m[k] = cand[k]
	_give_look(m)
	if not m.has("base_skill"):
		m["base_skill"] = float(m.get("skill", 0.72))
	if not m.has("base_wage"):
		m["base_wage"] = float(m.get("daily_wage", 4.0))
	m["level"] = clampi(int(m.get("level", 1)), 1, MAX_LEVEL)
	m["xp"] = maxi(0, int(m.get("xp", 0)))
	m["stamina"] = clampf(float(m.get("stamina", 100.0)), 0.0, 100.0)
	m["morale"] = clampf(float(m.get("morale", 0.85)), 0.0, 1.0)
	m["fatigue"] = clampf(float(m.get("fatigue", 0.0)), 0.0, 100.0)
	m["assignment"] = str(m.get("assignment", ""))
	m["trips_completed"] = int(m.get("trips_completed", 0))
	m["is_trainee"] = bool(m.get("is_trainee", false))
	var raw_traits: Variant = m.get("traits", [])
	var trait_ids: Array[String] = []
	if typeof(raw_traits) == TYPE_ARRAY and not (raw_traits as Array).is_empty():
		for rt in (raw_traits as Array):
			trait_ids.append(str(rt))
	elif cand.has("traits"):
		for rt in (cand["traits"] as Array):
			trait_ids.append(str(rt))
	m["traits"] = trait_ids
	m["traits_revealed"] = maxi(1, int(m.get("traits_revealed", 1)))
	var raw_perks: Variant = m.get("perks", {})
	m["perks"] = (raw_perks as Dictionary).duplicate(true) if typeof(raw_perks) == TYPE_DICTIONARY else {}
	_recompute_member_stats(m)
	return m


func _recompute_member_stats(m: Dictionary) -> void:
	var lv := clampi(int(m.get("level", 1)), 1, MAX_LEVEL)
	var base_skill := float(m.get("base_skill", m.get("skill", 0.72)))
	var skill_bonus := 0.0
	for tid in get_member_traits(m):
		var t: Dictionary = traits_by_id.get(tid, {})
		skill_bonus += float((t.get("effects", {}) as Dictionary).get("skill_bonus", 0.0))
	var lv_bonus := float(lv - 1) * 0.025
	m["skill"] = snappedf(clampf(base_skill + lv_bonus + skill_bonus, 0.35, 1.0), 0.01)

	var base_wage := float(m.get("base_wage", m.get("daily_wage", 4.0)))
	var wage_mult := 1.0 + float(lv - 1) * 0.12
	for tid in get_member_traits(m):
		var t: Dictionary = traits_by_id.get(tid, {})
		wage_mult += float((t.get("effects", {}) as Dictionary).get("wage_mult", 0.0))
	m["daily_wage"] = maxf(1.0, snappedf(base_wage * maxf(0.5, wage_mult), 0.5))


# --- Levels & XP (#54) ---

static func xp_for_level(level: int) -> int:
	if level <= 1:
		return 0
	if level >= XP_TABLE.size():
		return XP_TABLE[XP_TABLE.size() - 1]
	return XP_TABLE[level]


func xp_in_level(staff_id: String) -> int:
	var m := get_member(staff_id)
	if m.is_empty():
		return 0
	var lv := int(m.get("level", 1))
	return maxi(0, int(m.get("xp", 0)) - xp_for_level(lv))


func xp_span_for_level(level: int) -> int:
	if level >= MAX_LEVEL:
		return 0
	return maxi(1, xp_for_level(level + 1) - xp_for_level(level))


func grant_xp(staff_ids: Array, amount: int, reason: String = "") -> Array[Dictionary]:
	var leveled: Array[Dictionary] = []
	if amount <= 0:
		return leveled
	var s := sim()
	var changed := false
	for raw_id in staff_ids:
		var m := get_member(str(raw_id))
		if m.is_empty():
			continue
		var old_lv := int(m.get("level", 1))
		var new_xp := int(m.get("xp", 0)) + amount
		m["xp"] = new_xp
		var new_lv := old_lv
		while new_lv < MAX_LEVEL and new_xp >= xp_for_level(new_lv + 1):
			new_lv += 1
		changed = true
		if new_lv > old_lv:
			m["level"] = new_lv
			_recompute_member_stats(m)
			for milestone in range(old_lv + 1, new_lv + 1):
				if milestone in PERK_LEVELS:
					_queue_perk_choice(str(m["id"]), milestone)
			var info := {
				"staff_id": str(m["id"]),
				"name": str(m.get("name", "")),
				"role": str(m.get("role", "")),
				"old_level": old_lv,
				"new_level": new_lv,
				"reason": reason,
				"perk_choices": get_perk_choices(str(m["id"]), new_lv),
			}
			leveled.append(info)
			if s != null:
				s.emit_local(&"crew_level_up", [info])
	if changed:
		recompute_crew_skill()
		if s != null:
			s.emit_local(&"staff_changed", [hired_staff])
	return leveled


# --- Role perks (#55) ---

func _queue_perk_choice(staff_id: String, level: int) -> void:
	for p in pending_perks:
		if str(p.get("staff_id", "")) == staff_id and int(p.get("level", 0)) == level:
			return
	pending_perks.append({"staff_id": staff_id, "level": level})


func get_pending_perks_for(staff_id: String) -> Array[int]:
	var out: Array[int] = []
	for p in pending_perks:
		if str(p.get("staff_id", "")) == staff_id:
			out.append(int(p.get("level", 0)))
	out.sort()
	return out


func get_perk_choices(staff_id: String, level: int) -> Array[Dictionary]:
	var m := get_member(staff_id)
	if m.is_empty():
		return []
	var role := str(m.get("role", ""))
	var role_map: Dictionary = perk_table.get(role, {})
	var raw: Variant = role_map.get(str(level), [])
	return SimModule.copy_dict_array(raw)


func choose_perk(staff_id: String, level: int, perk_id: String) -> Dictionary:
	var m := get_member(staff_id)
	if m.is_empty():
		return {"ok": false, "reason": "Crew member not hired."}
	if int(m.get("level", 1)) < level:
		return {"ok": false, "reason": Loc.f("Not yet level %d.", level)}
	var choices := get_perk_choices(staff_id, level)
	var picked: Dictionary = {}
	for c in choices:
		if str(c.get("id", "")) == perk_id:
			picked = c
			break
	if picked.is_empty():
		return {"ok": false, "reason": "Invalid perk choice."}
	var perks: Dictionary = m.get("perks", {})
	perks[str(level)] = perk_id
	m["perks"] = perks
	for i in range(pending_perks.size() - 1, -1, -1):
		if str(pending_perks[i].get("staff_id", "")) == staff_id and int(pending_perks[i].get("level", 0)) == level:
			pending_perks.remove_at(i)
	recompute_crew_skill()
	var s := sim()
	if s != null:
		s.emit_local(&"staff_changed", [hired_staff])
	return {"ok": true, "perk": picked}


func has_perk(staff_id: String, perk_id: String) -> bool:
	var m := get_member(staff_id)
	if m.is_empty():
		return false
	var perks: Dictionary = m.get("perks", {})
	for k in perks.keys():
		if str(perks[k]) == perk_id:
			return true
	return false


func member_perk_ids(m: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var perks: Dictionary = m.get("perks", {})
	for k in perks.keys():
		var pid := str(perks[k])
		if pid != "":
			out.append(pid)
	return out


func get_perk_info(role: String, perk_id: String) -> Dictionary:
	var role_map: Dictionary = perk_table.get(role, {})
	for lv_key in role_map.keys():
		for item: Variant in (role_map[lv_key] as Array):
			if typeof(item) == TYPE_DICTIONARY and str((item as Dictionary).get("id", "")) == perk_id:
				return (item as Dictionary).duplicate(true)
	return {}


func _empty_perk_effects() -> Dictionary:
	return {
		"storm_mult": 0.0,
		"extra_fish": 0,
		"grade_acc": 0.0,
		"sea_days_delta": 0,
		"legend_clues": false,
		"fleet_haul_bonus": 0.0,
		"hold_bonus": 0.0,
		"wear_mult": 0.0,
		"night_bonus": 0.0,
		"bait_on_land": 0,
		"can_skipper_skiff": false,
		"smoked_value": 0.0,
		"canned_value": 0.0,
		"batch_days_delta": 0,
		"batch_bait": 0,
		"smoked_rep": 0.0,
		"sale_price": 0.0,
		"wage_mult": 0.0,
		"contract_pay": 0.0,
		"forecast_days": 0,
		"can_manage_branch": false,
		"saturation_recovery": 0.0,
		"repair_cost_mult": 0.0,
		"breakdown_mult": 0.0,
		"auto_repair": 0.0,
		"fatigue_recovery_mult": 0.0,
		"daily_morale": 0.0,
		"sea_fatigue_mult": 0.0,
		"morale_decay_mult": 0.0,
		"rest_morale": 0.0,
	}


func _accumulate_member_perks(out: Dictionary, m: Dictionary) -> void:
	var perks: Variant = m.get("perks")
	if typeof(perks) != TYPE_DICTIONARY or (perks as Dictionary).is_empty():
		return
	var role := str(m.get("role", ""))
	for k_lv: Variant in (perks as Dictionary):
		var pid := str((perks as Dictionary)[k_lv])
		if pid == "":
			continue
		var eff_var: Variant = _perk_effects_by_key.get("%s|%s" % [role, pid])
		if typeof(eff_var) != TYPE_DICTIONARY:
			continue
		var eff: Dictionary = eff_var as Dictionary
		for k: Variant in eff:
			if not out.has(k):
				continue
			var cur: Variant = out[k]
			if typeof(cur) == TYPE_BOOL:
				out[k] = bool(cur) or bool(eff[k])
			elif typeof(cur) == TYPE_INT:
				out[k] = int(cur) + int(eff[k])
			else:
				out[k] = float(cur) + float(eff[k])


## Aggregates numeric/bool effects of perks belonging to the given staff list.
func collect_perk_effects(staff_ids: Array) -> Dictionary:
	var out := _empty_perk_effects()
	for raw_id in staff_ids:
		var m := get_member(str(raw_id))
		if not m.is_empty():
			_accumulate_member_perks(out, m)
	return out


func harbor_perk_effects() -> Dictionary:
	var out := _empty_perk_effects()
	for m in hired_staff:
		_accumulate_member_perks(out, m)
	return out


func has_clerk_at_sales_counter() -> bool:
	for m in hired_staff:
		if str(m.get("role", "")) == "clerk" and str(m.get("assignment", "")) == "room:sales_counter":
			return true
	return false


func has_processor_at_cannery() -> bool:
	for m in hired_staff:
		if str(m.get("role", "")) == "processor" and str(m.get("assignment", "")) == "room:cannery":
			return true
	return false


## Mechanic role & perk bonuses (#57): reduces breakdown odds, wear and repair cost.
func mechanic_effects() -> Dictionary:
	var has_mech := false
	var assigned_to_shed := false
	var fx := _empty_perk_effects()
	for m in hired_staff:
		if str(m.get("role", "")) == "mechanic":
			has_mech = true
			if str(m.get("assignment", "")) == "room:boat_shed":
				assigned_to_shed = true
			_accumulate_member_perks(fx, m)
	var base_breakdown := -0.25 if assigned_to_shed else (-0.15 if has_mech else 0.0)
	var base_repair := -0.20 if assigned_to_shed else (-0.10 if has_mech else 0.0)
	return {
		"has_mechanic": has_mech,
		"breakdown_mult": clampf(base_breakdown + float(fx["breakdown_mult"]), -0.80, 0.0),
		"repair_cost_mult": clampf(base_repair + float(fx["repair_cost_mult"]), -0.75, 0.0),
		"wear_mult": clampf(float(fx["wear_mult"]), -0.75, 0.0),
		"auto_repair": float(fx["auto_repair"]),
		"fleet_haul_bonus": float(fx["fleet_haul_bonus"]),
	}


## Cook role & perk bonuses (#57): lifts morale and speeds fatigue recovery.
func cook_effects() -> Dictionary:
	var has_cook := false
	var assigned_to_mess := false
	var fx := _empty_perk_effects()
	for m in hired_staff:
		if str(m.get("role", "")) == "cook":
			has_cook = true
			if str(m.get("assignment", "")) == "room:crew_mess":
				assigned_to_mess = true
			_accumulate_member_perks(fx, m)
	var base_recovery := 0.35 if assigned_to_mess else (0.20 if has_cook else 0.0)
	var base_morale := 0.03 if assigned_to_mess else (0.015 if has_cook else 0.0)
	return {
		"has_cook": has_cook,
		"fatigue_recovery_mult": base_recovery + float(fx["fatigue_recovery_mult"]),
		"daily_morale": base_morale + float(fx["daily_morale"]),
		"sea_fatigue_mult": clampf(float(fx["sea_fatigue_mult"]), -0.60, 0.0),
		"morale_decay_mult": clampf(float(fx["morale_decay_mult"]), -0.80, 0.0),
		"rest_morale": float(fx["rest_morale"]),
	}


# --- Traits & pair effects (#56) ---

func trait_name(trait_id: String) -> String:
	var t: Dictionary = traits_by_id.get(trait_id, {})
	return str(t.get("name", trait_id.capitalize()))


func get_trait_info(trait_id: String) -> Dictionary:
	return SimModule.copy_dict(traits_by_id.get(trait_id, {}))


func get_member_traits(m: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var raw: Variant = m.get("traits", [])
	if typeof(raw) == TYPE_ARRAY:
		for rt in (raw as Array):
			var tid := str(rt)
			if tid != "":
				out.append(tid)
	return out


func get_visible_traits(m: Dictionary) -> Array[String]:
	var all_t := get_member_traits(m)
	var rev := maxi(1, int(m.get("traits_revealed", 1)))
	var out: Array[String] = []
	for i in range(mini(rev, all_t.size())):
		out.append(all_t[i])
	return out


func reveal_all_traits(staff_ids: Array) -> Array[Dictionary]:
	var revealed: Array[Dictionary] = []
	for raw_id in staff_ids:
		var m := get_member(str(raw_id))
		if m.is_empty():
			continue
		var all_t := get_member_traits(m)
		var prev := int(m.get("traits_revealed", 1))
		if prev < all_t.size():
			m["traits_revealed"] = all_t.size()
			for i in range(prev, all_t.size()):
				revealed.append({
					"staff_id": str(m["id"]),
					"name": str(m.get("name", "")),
					"trait_id": all_t[i],
					"trait_name": trait_name(all_t[i]),
				})
	return revealed


func evaluate_pair_effects(staff_ids: Array) -> Dictionary:
	var trait_owners: Dictionary = {} # trait_id -> Array[String] (member names)
	var solo_morale := 0.0
	var storm_mult := 0.0
	var extra_fish := 0
	var night_bonus := 0.0
	var storm_penalty := 0.0
	var sea_fatigue_mult := 0.0

	for raw_id in staff_ids:
		var m := get_member(str(raw_id))
		if m.is_empty():
			continue
		var mname := str(m.get("name", raw_id))
		for tid in get_member_traits(m):
			if not trait_owners.has(tid):
				trait_owners[tid] = []
			(trait_owners[tid] as Array).append(mname)
			var eff: Dictionary = (traits_by_id.get(tid, {}) as Dictionary).get("effects", {})
			solo_morale += float(eff.get("trip_morale", 0.0))
			storm_mult += float(eff.get("storm_mult", 0.0))
			extra_fish += int(eff.get("extra_fish", 0))
			night_bonus += float(eff.get("night_bonus", 0.0))
			sea_fatigue_mult += float(eff.get("sea_fatigue_mult", 0.0))
			if int(m.get("level", 1)) < 5:
				storm_penalty += float(eff.get("storm_skill_penalty", 0.0))

	var pair_morale := 0.0
	var effects: Array[Dictionary] = []
	for p in trait_pairs:
		var a := str(p.get("a", ""))
		var b := str(p.get("b", ""))
		if trait_owners.has(a) and trait_owners.has(b):
			var d := float(p.get("morale_delta", 0.0))
			pair_morale += d
			effects.append({
				"a": a,
				"b": b,
				"kind": str(p.get("kind", "conflict" if d < 0.0 else "synergy")),
				"morale_delta": d,
				"message": str(p.get("message", "")),
			})

	return {
		"morale_delta": snappedf(solo_morale + pair_morale, 0.01),
		"pair_morale": snappedf(pair_morale, 0.01),
		"effects": effects,
		"storm_mult": storm_mult,
		"extra_fish": extra_fish,
		"night_bonus": night_bonus,
		"storm_skill_penalty": storm_penalty,
		"sea_fatigue_mult": sea_fatigue_mult,
	}


# --- Assignment model (#58): strictly one place per crew member ---

func get_assignment(staff_id: String) -> String:
	return str(get_member(staff_id).get("assignment", ""))


func portrait_texture(m: Dictionary) -> Texture2D:
	return CharacterLook.portrait(str(m.get("model", "")))


## A look that suits the name and that nobody on the crew or the board has yet.
func _free_look(full_name: String, role: String, roll: int) -> String:
	var kind := "mechanic" if role == "mechanic" else ("f" if full_name.get_slice(" ", 0) in WOMEN else "m")
	var pool := CharacterLook.crew_pool(kind)
	if pool.is_empty():
		return CharacterLook.FALLBACK
	var taken: Dictionary = {}
	for other: Dictionary in hired_staff + hiring_pool:
		taken[str(other.get("model", ""))] = true
	for step in pool.size():
		var look := str(pool[(absi(roll) + step) % pool.size()])
		if not taken.has(look):
			return look
	return str(pool[absi(roll) % pool.size()])


## Saves from before #302 hold plain kit models that several people shared.
func _give_look(m: Dictionary) -> void:
	if CharacterLook.has_look(str(m.get("model", ""))):
		return
	var known: Dictionary = staff_by_id.get(str(m.get("id", "")), {})
	m["model"] = str(known.get("model", "")) if not known.is_empty() else _free_look(str(m.get("name", "")), str(m.get("role", "")), str(m.get("id", "")).hash())


func assignment_label(assignment: String) -> String:
	if assignment == "":
		return "Free"
	if assignment == "rest":
		return "Resting"
	if assignment == "training":
		return "Training"
	if assignment.begins_with("room:"):
		return assignment.trim_prefix("room:").replace("_", " ").capitalize()
	var s := sim()
	if s != null and s.fleet != null:
		var boat := s.fleet.get_boat(assignment)
		if not boat.is_empty():
			return Loc.f("On %s", str(boat.get("name", assignment)))
	return "At sea"


func is_at_sea(staff_id: String) -> bool:
	var a := get_assignment(staff_id)
	return a != "" and a != "rest" and a != "training" and not a.begins_with("room:")


func is_training(staff_id: String) -> bool:
	return get_assignment(staff_id) == "training"


func is_resting(staff_id: String) -> bool:
	return get_assignment(staff_id) == "rest"


## Busy = unavailable to sail (at sea, training, resting, or assigned to a room).
func is_busy(staff_id: String) -> bool:
	return get_assignment(staff_id) != ""


func set_assignment(staff_ids: Array, assignment: String) -> void:
	for id in staff_ids:
		var m := get_member(str(id))
		if not m.is_empty():
			m["assignment"] = assignment


func assign_to_room(staff_id: String, room_id: String) -> Dictionary:
	var m := get_member(staff_id)
	if m.is_empty():
		return {"ok": false, "reason": "Crew member not hired."}
	if is_at_sea(staff_id):
		return {"ok": false, "reason": Loc.f("%s is at sea.", m["name"])}
	if is_training(staff_id):
		return {"ok": false, "reason": Loc.f("%s is in training.", m["name"])}
	if room_id != "" and not (room_id in ASSIGNABLE_ROOMS):
		return {"ok": false, "reason": "Unknown room."}
	m["assignment"] = ("room:" + room_id) if room_id != "" else ""
	var s := sim()
	if s != null:
		s.emit_local(&"staff_changed", [hired_staff])
	return {"ok": true, "assignment": str(m["assignment"])}


func assign_to_rest(staff_id: String) -> Dictionary:
	var m := get_member(staff_id)
	if m.is_empty():
		return {"ok": false, "reason": "Crew member not hired."}
	if is_at_sea(staff_id):
		return {"ok": false, "reason": Loc.f("%s is at sea.", m["name"])}
	if is_training(staff_id):
		return {"ok": false, "reason": Loc.f("%s is in training.", m["name"])}
	m["assignment"] = "rest"
	var s := sim()
	if s != null:
		s.emit_local(&"staff_changed", [hired_staff])
	return {"ok": true, "assignment": "rest"}


func clear_assignment(staff_id: String) -> Dictionary:
	var m := get_member(staff_id)
	if m.is_empty():
		return {"ok": false, "reason": "Crew member not hired."}
	if is_at_sea(staff_id):
		return {"ok": false, "reason": Loc.f("%s is at sea.", m["name"])}
	if is_training(staff_id):
		return {"ok": false, "reason": Loc.f("%s is in training.", m["name"])}
	m["assignment"] = ""
	var s := sim()
	if s != null:
		s.emit_local(&"staff_changed", [hired_staff])
	return {"ok": true, "assignment": ""}


# --- Training Shed (#60) ---

func start_training(staff_id: String, course_id: String = "drill") -> Dictionary:
	var s := sim()
	if s != null and s.layout != null and not s.layout.has_building("training_shed"):
		return {"ok": false, "reason": "Build the Training Shed on the Harbor Board first."}
	var m := get_member(staff_id)
	if m.is_empty():
		return {"ok": false, "reason": "Crew member not hired."}
	if is_busy(staff_id):
		return {"ok": false, "reason": Loc.f("%s is busy (%s).", [m["name"], assignment_label(get_assignment(staff_id))])}
	if not TRAINING_COURSES.has(course_id):
		return {"ok": false, "reason": "Unknown training course."}
	var course: Dictionary = TRAINING_COURSES[course_id]
	var cost := float(course["cost"])
	if s != null and s.company.money < cost:
		return {"ok": false, "reason": Loc.f("Need $%.0f for %s.", [cost, course["label"]])}
	if s != null:
		s.company.add_money(-cost)
	m["assignment"] = "training"
	var session := {
		"staff_id": staff_id,
		"course_id": course_id,
		"course_label": str(course["label"]),
		"days_left": int(course["days"]),
		"days_total": int(course["days"]),
		"xp": int(course["xp"]),
	}
	training_sessions.append(session)
	if s != null:
		s.emit_local(&"staff_changed", [hired_staff])
	return {"ok": true, "session": session}


func get_training_session(staff_id: String) -> Dictionary:
	for ts in training_sessions:
		if str(ts.get("staff_id", "")) == staff_id:
			return ts
	return {}


# --- Daily tick (fatigue, morale, training, weekly hiring refresh) ---

func tick_day() -> void:
	var s := sim()
	var cook := cook_effects()
	var has_mess := s != null and s.layout != null and s.layout.has_building("crew_mess")
	var mess_mult := 1.35 if has_mess else 1.0
	var rec_mult := mess_mult * (1.0 + float(cook["fatigue_recovery_mult"]))
	var daily_morale := float(cook["daily_morale"])
	var rest_morale := float(cook["rest_morale"])
	var decay_mult := 1.0 + float(cook["morale_decay_mult"])

	for m in hired_staff:
		var a := str(m.get("assignment", ""))
		var fat := float(m.get("fatigue", 0.0))
		var mor := float(m.get("morale", 0.85))
		var raw_traits: Variant = m.get("traits", [])
		var trait_rec := 1.0
		if typeof(raw_traits) == TYPE_ARRAY:
			for rt: Variant in (raw_traits as Array):
				var tid := str(rt)
				if tid != "":
					var tdef: Variant = traits_by_id.get(tid)
					if typeof(tdef) == TYPE_DICTIONARY:
						trait_rec += float(((tdef as Dictionary).get("effects", {}) as Dictionary).get("fatigue_recovery_mult", 0.0))

		if a == "rest":
			fat = maxf(0.0, fat - REST_FATIGUE_RECOVERY * rec_mult * trait_rec)
			mor = minf(1.0, mor + 0.04 + daily_morale + rest_morale)
		elif a == "" or a.begins_with("room:"):
			fat = maxf(0.0, fat - BASE_FATIGUE_RECOVERY * rec_mult * trait_rec)
			mor = minf(1.0, mor + 0.01 + daily_morale)
		elif a == "training":
			fat = clampf(fat + 3.0, 0.0, 100.0)
		else:
			# At sea: accumulate fatigue (softened by Cook perks & Iron Stomach).
			var sea_mult := 1.0 + float(cook["sea_fatigue_mult"])
			if typeof(raw_traits) == TYPE_ARRAY:
				for rt: Variant in (raw_traits as Array):
					var tid := str(rt)
					if tid != "":
						var tdef: Variant = traits_by_id.get(tid)
						if typeof(tdef) == TYPE_DICTIONARY:
							sea_mult += float(((tdef as Dictionary).get("effects", {}) as Dictionary).get("sea_fatigue_mult", 0.0))
			fat = clampf(fat + SEA_FATIGUE_PER_DAY * maxf(0.3, sea_mult), 0.0, 100.0)
			if fat > 65.0:
				mor = maxf(0.1, mor - 0.03 * decay_mult)

		m["fatigue"] = snappedf(fat, 0.1)
		m["morale"] = snappedf(clampf(mor, 0.0, 1.0), 0.01)
		m["stamina"] = snappedf(clampf(100.0 - fat, 0.0, 100.0), 0.1)

	# Advance Training Shed sessions.
	if not training_sessions.is_empty():
		var kept: Array[Dictionary] = []
		for ts in training_sessions:
			var left := int(ts.get("days_left", 0)) - 1
			if left > 0:
				ts["days_left"] = left
				kept.append(ts)
			else:
				var sid := str(ts.get("staff_id", ""))
				var m := get_member(sid)
				if not m.is_empty():
					m["assignment"] = ""
					var xp := int(ts.get("xp", 80))
					grant_xp([sid], xp, "training")
					if s != null:
						s.emit_local(&"training_completed", [{"staff_id": sid, "name": str(m["name"]), "xp": xp, "course": str(ts.get("course_label", ""))}])
		training_sessions = kept

	# Weekly hiring board refresh (#59).
	days_until_refresh -= 1
	if days_until_refresh <= 0:
		var week := maxi(hiring_week + 1, int(floor(float(s.calendar.total_days) / float(HIRING_REFRESH_DAYS))) if s != null else hiring_week + 1)
		refresh_hiring_pool(week)


# --- Skill & wages ---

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


func trip_skill(skipper_id: String, deckhand_ids: Array) -> float:
	var skipper := get_member(skipper_id)
	if skipper.is_empty():
		return 0.0
	var skill := float(skipper.get("skill", 0.75))
	var seen: Dictionary = {skipper_id: true} # nobody counts twice
	for raw_id: Variant in deckhand_ids:
		if not seen.has(str(raw_id)):
			seen[str(raw_id)] = true
			skill = minf(1.0, skill + DECKHAND_BONUS)
	if sim() != null and sim().layout.net_loft_level >= 2:
		skill = minf(1.0, skill + NET_LOFT_BONUS)
	var morale := float(skipper.get("morale", 0.85))
	var fatigue := float(skipper.get("fatigue", 0.0))
	# Mild morale/fatigue shaping so well-rested happy crews outperform exhausted ones.
	var shape := 0.90 + morale * 0.14 - maxf(0.0, fatigue - 50.0) * 0.003
	return snappedf(clampf(skill * shape, 0.25, 1.0), 0.01)


func get_member(staff_id: String) -> Dictionary:
	for m in hired_staff:
		if str(m["id"]) == staff_id:
			return m
	return {}


func is_hired(staff_id: String) -> bool:
	return not get_member(staff_id).is_empty()


func adjust_morale(staff_ids: Array, delta: float) -> void:
	for raw_id in staff_ids:
		var m := get_member(str(raw_id))
		if not m.is_empty():
			m["morale"] = snappedf(clampf(float(m.get("morale", 0.85)) + delta, 0.0, 1.0), 0.01)


func adjust_fatigue(staff_ids: Array, delta: float) -> void:
	for raw_id in staff_ids:
		var m := get_member(str(raw_id))
		if not m.is_empty():
			var fat := clampf(float(m.get("fatigue", 0.0)) + delta, 0.0, 100.0)
			m["fatigue"] = snappedf(fat, 0.1)
			m["stamina"] = snappedf(100.0 - fat, 0.1)


func has_role(role: String) -> bool:
	for m in hired_staff:
		if str(m.get("role", "")) == role:
			return true
	return false


func get_available(role: String) -> Array[String]:
	var out: Array[String] = []
	for m in hired_staff:
		if str(m.get("role", "")) == role and str(m.get("assignment", "")) == "":
			out.append(str(m["id"]))
	return out


func can_skipper_hull(staff_id: String, hull: String) -> bool:
	var m := get_member(staff_id)
	if m.is_empty():
		return false
	if str(m.get("role", "")) == "skipper":
		return true
	# Deckhand with Level 9 Second Skipper perk can skipper a Skiff (#55).
	if str(m.get("role", "")) == "deckhand" and hull == "skiff" and has_perk(staff_id, "second_skipper"):
		return true
	return false


func best_skipper_id(candidate_ids: Array) -> String:
	var best_id := ""
	var best_skill := -1.0
	for id in candidate_ids:
		var skill := float(get_member(str(id)).get("skill", 0.0))
		if skill > best_skill:
			best_skill = skill
			best_id = str(id)
	return best_id


## What one person costs a day at this difficulty, hired or on the board.
func wage_of(m: Dictionary) -> float:
	return snappedf(float(m.get("daily_wage", 4)) * sim().difficulty.factor("running_costs"), 0.01)


func get_daily_wages() -> float:
	var total := 0.0
	for m in hired_staff:
		total += wage_of(m)
	var fx := harbor_perk_effects()
	var mult := maxf(0.5, 1.0 + float(fx["wage_mult"]))
	return snappedf(total * mult, 0.01)


func to_dict() -> Dictionary:
	return {
		"hired_staff": hired_staff.duplicate(true),
		"hiring_pool": hiring_pool.duplicate(true),
		"hiring_week": hiring_week,
		"hiring_pool_count": hiring_pool_count,
		"days_until_refresh": days_until_refresh,
		"training_sessions": training_sessions.duplicate(true),
		"pending_perks": pending_perks.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	hired_staff = SimModule.copy_dict_array(data.get("hired_staff", []))
	for m in hired_staff:
		_normalize_member(m)
	var saved_pool := SimModule.copy_dict_array(data.get("hiring_pool", []))
	if not saved_pool.is_empty():
		hiring_pool = saved_pool
		for cand in hiring_pool:
			_give_look(cand)
	hiring_week = int(data.get("hiring_week", 0))
	hiring_pool_count = int(data.get("hiring_pool_count", 1))
	days_until_refresh = int(data.get("days_until_refresh", HIRING_REFRESH_DAYS))
	training_sessions = SimModule.copy_dict_array(data.get("training_sessions", []))
	pending_perks = SimModule.copy_dict_array(data.get("pending_perks", []))
	recompute_crew_skill()

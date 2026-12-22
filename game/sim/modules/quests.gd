class_name SimQuests
extends SimModule
## Data-driven quest engine (M13 #66, #70, #71):
## - Story, townsfolk requests, collection, contracts and milestones
## - Objective types: catch, deliver, sell_total, build, upgrade, reach_tier,
##   hire, trip, keep_stock, festival_place, journal, talk
## - Pinned tracker (max 3), notice board (2-4 open requests with deadlines),
##   recurring buyer contracts (with breach penalty), and career milestones
## - Preserves legacy get_goals() compatibility for M4/M7/M10 tests.

const MASTER_ROD_SPECIES: int = 10
const MAX_PINNED: int = 3
const BOARD_MIN_OFFERS: int = 2
const BOARD_MAX_OFFERS: int = 4
const BOARD_REFRESH_DAYS: int = 7
const QUEST_FILES: Array[String] = [
	"res://data/quests/prologue.json",
	"res://data/quests/chapter_1.json",
	"res://data/quests/chapter_2.json",
	"res://data/quests/chapter_3.json",
	"res://data/quests/chapter_4.json",
	"res://data/quests/finale.json",
	"res://data/quests/requests.json",
	"res://data/quests/collections.json",
]
const REQUESTS_PATH := "res://data/quests/requests.json"
const CONTRACTS_PATH := "res://data/quests/contracts.json"
const MILESTONES_PATH := "res://data/quests/milestones.json"
const GRADE_RANK: Dictionary = {"A": 4, "B": 3, "C": 2, "D": 1}

## Static catalog loaded from res://data/quests/*.json
var catalog: Dictionary = {} # id -> quest definition Dictionary
var request_pool: Array[String] = [] # hand-written request ids
var request_templates: Array[Dictionary] = []
var contract_catalog: Array[Dictionary] = []
var contract_by_id: Dictionary = {}
var milestone_catalog: Array[Dictionary] = []
var milestone_by_id: Dictionary = {}

## Live quest state: quest_id -> {id, state, progress: Dictionary, accepted_day: int, deadline_day: int, data: Dictionary}
var quest_states: Dictionary = {}
var pinned_ids: Array[String] = []

## Notice board offers: Array[Dictionary] of {id, title, giver, deadline_days, expires_day, quest_data}
var board_offers: Array[Dictionary] = []
var board_last_refresh_day: int = -1
var expired_log: Array[Dictionary] = [] # recent expired requests explanation

## Active & finished contracts: Array[Dictionary]
var active_contracts: Array[Dictionary] = []
var contracts_completed: int = 0
var contracts_breached: int = 0

## Unlocked milestones: milestone_id -> true
var unlocked_milestones: Dictionary = {}
## Unique grounds surveyed per quest_id for `unique_grounds` trip objectives (M15 #84).
var unique_ground_logs: Dictionary = {}
## Career counters feeding milestones
var stats: Dictionary = {
	"hand_catches": 0,
	"sold_weight_kg": 0.0,
	"sold_money": 0.0,
	"clean_trips": 0,
	"golden_morphs": 0,
}

## Legacy Prologue goals completed so far (kept for M4/M7/M10 compatibility).
var completed: Dictionary = {}
## Gunnar's master rod hook: set once ten species are in the journal.
var master_rod: bool = false
var _dyn_seq: int = 1


func module_id() -> String:
	return "quests"


func load_data() -> void:
	catalog.clear()
	request_pool.clear()
	request_templates.clear()
	contract_catalog.clear()
	contract_by_id.clear()
	milestone_catalog.clear()
	milestone_by_id.clear()

	for path in QUEST_FILES:
		if not FileAccess.file_exists(path):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) != TYPE_DICTIONARY:
			push_error("SimQuests: invalid JSON in %s" % path)
			continue
		var raw_list: Variant = (parsed as Dictionary).get("quests", [])
		if typeof(raw_list) == TYPE_ARRAY:
			for item: Variant in (raw_list as Array):
				if typeof(item) == TYPE_DICTIONARY:
					var q: Dictionary = (item as Dictionary).duplicate(true)
					var qid := str(q.get("id", ""))
					if qid != "":
						catalog[qid] = q
						if str(q.get("type", "")) == "request":
							request_pool.append(qid)
		if path == REQUESTS_PATH:
			var raw_tpl: Variant = (parsed as Dictionary).get("templates", [])
			if typeof(raw_tpl) == TYPE_ARRAY:
				for t: Variant in (raw_tpl as Array):
					if typeof(t) == TYPE_DICTIONARY:
						request_templates.append((t as Dictionary).duplicate(true))

	if FileAccess.file_exists(CONTRACTS_PATH):
		var cparsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONTRACTS_PATH))
		if typeof(cparsed) == TYPE_DICTIONARY:
			var raw_c: Variant = (cparsed as Dictionary).get("contracts", [])
			if typeof(raw_c) == TYPE_ARRAY:
				for item: Variant in (raw_c as Array):
					if typeof(item) == TYPE_DICTIONARY:
						var c: Dictionary = (item as Dictionary).duplicate(true)
						var cid := str(c.get("id", ""))
						if cid != "":
							contract_catalog.append(c)
							contract_by_id[cid] = c

	if FileAccess.file_exists(MILESTONES_PATH):
		var mparsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MILESTONES_PATH))
		if typeof(mparsed) == TYPE_DICTIONARY:
			var raw_m: Variant = (mparsed as Dictionary).get("milestones", [])
			if typeof(raw_m) == TYPE_ARRAY:
				for item: Variant in (raw_m as Array):
					if typeof(item) == TYPE_DICTIONARY:
						var m: Dictionary = (item as Dictionary).duplicate(true)
						var mid := str(m.get("id", ""))
						if mid != "":
							milestone_catalog.append(m)
							milestone_by_id[mid] = m

	# Collection quests start active automatically so progress tracks from day 1.
	for qid_var: Variant in catalog:
		var q: Dictionary = catalog[qid_var] as Dictionary
		if str(q.get("type", "")) == "collection":
			_ensure_state(str(qid_var), "active", false)

	refresh_board(true)


# --- Legacy goals API (kept for M4/M7/M10 test compatibility) ---

func master_rod_ready() -> bool:
	if not master_rod:
		var s := sim()
		master_rod = s != null and s.home.inventory.discovered_species.size() >= MASTER_ROD_SPECIES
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
	var found := s.home.inventory.discovered_species.size()
	return [
		{"id": "catch_first", "label": "Catch your first fish (F)", "done": not s.home.inventory.discovered_species.is_empty()},
		{"id": "first_sale", "label": "Sell catch in Market", "done": not s.market.sale_history.is_empty()},
		{"id": "hire_crew", "label": "Hire a skipper (Staff)", "done": s.home.crew.has_role("skipper")},
		{"id": "launch_trip", "label": "Send the boat on a crew trip", "done": s.home.fleet.trips_launched > 0},
		{"id": "build_smoker", "label": "Build Smoker & smoke a crate", "done": s.home.layout.smoker_unlocked and s.home.inventory.crates_smoked > 0},
		{"id": "enter_festival", "label": "Enter the Harbor Festival", "done": s.events.festival_entries > 0},
		{
			"id": "master_rod",
			"label": "Gunnar's master rod: catch 10 species (%d/%d)" % [mini(found, MASTER_ROD_SPECIES), MASTER_ROD_SPECIES],
			"done": master_rod_ready(),
		},
	]


# --- Quest lifecycle ---

func get_quest_def(quest_id: String) -> Dictionary:
	if catalog.has(quest_id):
		return (catalog[quest_id] as Dictionary).duplicate(true)
	if quest_states.has(quest_id):
		var st: Dictionary = quest_states[quest_id] as Dictionary
		if typeof(st.get("data")) == TYPE_DICTIONARY and not (st["data"] as Dictionary).is_empty():
			return (st["data"] as Dictionary).duplicate(true)
	return {}


func get_quest_state(quest_id: String) -> String:
	if not quest_states.has(quest_id):
		return "locked"
	return str((quest_states[quest_id] as Dictionary).get("state", "locked"))


func is_quest_active(quest_id: String) -> bool:
	return get_quest_state(quest_id) == "active"


func is_quest_completed(quest_id: String) -> bool:
	return get_quest_state(quest_id) == "completed"


func activate_quest(quest_id: String, custom_def: Dictionary = {}) -> bool:
	var def: Dictionary = custom_def.duplicate(true) if not custom_def.is_empty() else get_quest_def(quest_id)
	if def.is_empty():
		return false
	if is_quest_active(quest_id) or is_quest_completed(quest_id):
		return false
	var s := sim()
	var today := s.calendar.total_days if s != null else 0
	var deadline_days := int(def.get("deadline_days", 0))
	var progress: Dictionary = {}
	for raw_obj: Variant in (def.get("objectives", []) as Array):
		if typeof(raw_obj) == TYPE_DICTIONARY:
			progress[str((raw_obj as Dictionary).get("id", "obj"))] = 0.0
	quest_states[quest_id] = {
		"id": quest_id,
		"state": "active",
		"progress": progress,
		"accepted_day": today,
		"deadline_day": (today + deadline_days) if deadline_days > 0 else 0,
		"data": def if not catalog.has(quest_id) else {},
	}
	if str(def.get("type", "")) == "story" and pinned_ids.size() < MAX_PINNED:
		pin_quest(quest_id)
	_evaluate_passive_objectives(quest_id)
	if s != null:
		s.quest_accepted.emit(get_quest_view(quest_id))
	_check_completion(quest_id)
	return true


func _ensure_state(quest_id: String, default_state: String, emit_sig: bool) -> void:
	if quest_states.has(quest_id):
		return
	var def := get_quest_def(quest_id)
	if def.is_empty():
		return
	var progress: Dictionary = {}
	for raw_obj: Variant in (def.get("objectives", []) as Array):
		if typeof(raw_obj) == TYPE_DICTIONARY:
			progress[str((raw_obj as Dictionary).get("id", "obj"))] = 0.0
	quest_states[quest_id] = {
		"id": quest_id,
		"state": default_state,
		"progress": progress,
		"accepted_day": 0,
		"deadline_day": 0,
		"data": {},
	}
	if emit_sig and sim() != null:
		sim().quest_accepted.emit(get_quest_view(quest_id))


func pin_quest(quest_id: String) -> bool:
	if quest_id == "" or pinned_ids.has(quest_id):
		return false
	if not is_quest_active(quest_id):
		return false
	if pinned_ids.size() >= MAX_PINNED:
		return false
	pinned_ids.append(quest_id)
	var s := sim()
	if s != null:
		s.quest_updated.emit(get_quest_view(quest_id))
	return true


func unpin_quest(quest_id: String) -> void:
	var idx := pinned_ids.find(quest_id)
	if idx >= 0:
		pinned_ids.remove_at(idx)
		var s := sim()
		if s != null:
			s.quest_updated.emit(get_quest_view(quest_id))


func toggle_pin(quest_id: String) -> bool:
	if pinned_ids.has(quest_id):
		unpin_quest(quest_id)
		return false
	return pin_quest(quest_id)


func is_pinned(quest_id: String) -> bool:
	return pinned_ids.has(quest_id)


func get_pinned_quests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for qid in pinned_ids:
		if is_quest_active(qid):
			out.append(get_quest_view(qid))
	return out


func get_quests_by_type(qtype: String = "", state_filter: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for qid_var: Variant in quest_states:
		var qid := str(qid_var)
		var view := get_quest_view(qid)
		if view.is_empty():
			continue
		if qtype != "" and str(view.get("type", "")) != qtype:
			continue
		if state_filter != "" and str(view.get("state", "")) != state_filter:
			continue
		out.append(view)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta := _type_sort_rank(str(a.get("type", "")))
		var tb := _type_sort_rank(str(b.get("type", "")))
		if ta != tb:
			return ta < tb
		var oa := int(a.get("order", 999))
		var ob := int(b.get("order", 999))
		if oa != ob:
			return oa < ob
		return str(a.get("id", "")) < str(b.get("id", ""))
	)
	return out


func get_quest_view(quest_id: String) -> Dictionary:
	if not quest_states.has(quest_id):
		return {}
	var st: Dictionary = quest_states[quest_id] as Dictionary
	var def := get_quest_def(quest_id)
	if def.is_empty():
		return {}
	var progress: Dictionary = st.get("progress", {}) as Dictionary
	var objs_out: Array[Dictionary] = []
	for raw_obj: Variant in (def.get("objectives", []) as Array):
		if typeof(raw_obj) != TYPE_DICTIONARY:
			continue
		var obj: Dictionary = (raw_obj as Dictionary).duplicate(true)
		var oid := str(obj.get("id", "obj"))
		var target := maxf(1.0, float(obj.get("target", 1.0)))
		var cur := float(progress.get(oid, 0.0))
		obj["current"] = minf(cur, target)
		obj["target"] = target
		obj["done"] = cur >= target
		objs_out.append(obj)
	var s := sim()
	var today := s.calendar.total_days if s != null else 0
	var deadline_day := int(st.get("deadline_day", 0))
	return {
		"id": quest_id,
		"type": str(def.get("type", "request")),
		"chapter": str(def.get("chapter", "")),
		"order": int(def.get("order", 999)),
		"title": str(def.get("title", quest_id)),
		"giver": str(def.get("giver", "")),
		"description": str(def.get("description", "")),
		"tip": str(def.get("tip", "")),
		"state": str(st.get("state", "locked")),
		"objectives": objs_out,
		"rewards": (def.get("rewards", {}) as Dictionary).duplicate(true),
		"deadline_day": deadline_day,
		"days_left": maxi(0, deadline_day - today) if deadline_day > 0 else -1,
		"pinned": pinned_ids.has(quest_id),
	}


func _type_sort_rank(qtype: String) -> int:
	match qtype:
		"story": return 0
		"request": return 1
		"contract": return 2
		"collection": return 3
		"milestone": return 4
		_: return 5


# --- Objective Progression Hooks (12 objective types) ---

func on_catch(catch_entry: Dictionary) -> void:
	var hand := bool(catch_entry.get("hand_caught", false))
	var sp_id := str(catch_entry.get("species_id", ""))
	var grade := str(catch_entry.get("grade", "D"))
	var weight := float(catch_entry.get("weight_kg", 0.0))
	var morph := str(catch_entry.get("morph", "normal"))

	if hand:
		stats["hand_catches"] = int(stats.get("hand_catches", 0)) + 1
	if morph == "golden":
		stats["golden_morphs"] = int(stats.get("golden_morphs", 0)) + 1

	for qid in _active_ids():
		var def := get_quest_def(qid)
		var changed := false
		for raw_obj: Variant in (def.get("objectives", []) as Array):
			if typeof(raw_obj) != TYPE_DICTIONARY:
				continue
			var obj: Dictionary = raw_obj as Dictionary
			if str(obj.get("kind", "")) != "catch":
				continue
			if str(obj.get("species_id", "")) != "" and str(obj.get("species_id", "")) != sp_id:
				continue
			if bool(obj.get("hand_caught", false)) and not hand:
				continue
			if str(obj.get("min_grade", "")) != "" and int(GRADE_RANK.get(grade, 0)) < int(GRADE_RANK.get(str(obj.get("min_grade", "")), 0)):
				continue
			if float(obj.get("min_weight_kg", 0.0)) > 0.0 and weight < float(obj.get("min_weight_kg", 0.0)):
				continue
			if str(obj.get("morph", "")) != "" and str(obj.get("morph", "")) != morph:
				continue
			if bool(obj.get("night_only", false)):
				var caught_night := bool(catch_entry.get("night", false))
				var sp_is_night := false
				var s_c := sim()
				if s_c != null and s_c.species_db != null:
					var sp_d := s_c.species_db.get_by_id(sp_id)
					sp_is_night = str(sp_d.get("time_of_day", "")) == "night"
				if not caught_night and not sp_is_night:
					continue
			changed = _add_progress(qid, str(obj.get("id", "obj")), 1.0) or changed
		if changed:
			_emit_and_check(qid)

	on_journal_updated()
	check_milestones()


func on_sale(report: Dictionary) -> void:
	var buyer_id := str(report.get("buyer_id", ""))
	var sp_id := str(report.get("species_id", ""))
	var qty := int(report.get("qty", 1))
	var grade := str(report.get("grade", "D"))
	var is_smoked := bool(report.get("is_smoked", false))
	var net := float(report.get("net", 0.0))
	var weight_kg := float(report.get("weight_kg", float(qty) * 0.6))

	stats["sold_money"] = float(stats.get("sold_money", 0.0)) + net
	stats["sold_weight_kg"] = snappedf(float(stats.get("sold_weight_kg", 0.0)) + weight_kg, 0.01)

	for qid in _active_ids():
		var def := get_quest_def(qid)
		var changed := false
		for raw_obj: Variant in (def.get("objectives", []) as Array):
			if typeof(raw_obj) != TYPE_DICTIONARY:
				continue
			var obj: Dictionary = raw_obj as Dictionary
			var kind := str(obj.get("kind", ""))
			if kind == "deliver":
				if str(obj.get("buyer_id", "")) != "" and str(obj.get("buyer_id", "")) != buyer_id:
					continue
				if str(obj.get("species_id", "")) != "" and str(obj.get("species_id", "")) != sp_id:
					continue
				if obj.has("is_smoked") and bool(obj.get("is_smoked", false)) != is_smoked:
					continue
				if str(obj.get("min_grade", "")) != "" and not is_smoked and int(GRADE_RANK.get(grade, 0)) < int(GRADE_RANK.get(str(obj.get("min_grade", "")), 0)):
					continue
				var metric := str(obj.get("metric", "count"))
				var add := weight_kg if metric == "weight_kg" else (1.0 if str(obj.get("species_id", "")) == "" and not bool(obj.get("count_qty", false)) else float(qty))
				changed = _add_progress(qid, str(obj.get("id", "obj")), add) or changed
			elif kind == "sell_total":
				if str(obj.get("buyer_id", "")) != "" and str(obj.get("buyer_id", "")) != buyer_id:
					continue
				var s_metric := str(obj.get("metric", "money"))
				var s_add := weight_kg if s_metric == "weight_kg" else net
				changed = _add_progress(qid, str(obj.get("id", "obj")), s_add) or changed
		if changed:
			_emit_and_check(qid)

	_apply_sale_to_contracts(report)
	check_milestones()


func on_build(building_id: String) -> void:
	for qid in _active_ids():
		var def := get_quest_def(qid)
		var changed := false
		for raw_obj: Variant in (def.get("objectives", []) as Array):
			if typeof(raw_obj) != TYPE_DICTIONARY:
				continue
			var obj: Dictionary = raw_obj as Dictionary
			if str(obj.get("kind", "")) == "build":
				var target_bid := str(obj.get("building_id", ""))
				if target_bid == "" or target_bid == building_id:
					changed = _add_progress(qid, str(obj.get("id", "obj")), 1.0) or changed
		if changed:
			_emit_and_check(qid)


func on_upgrade(target_id: String, new_level: int) -> void:
	for qid in _active_ids():
		var def := get_quest_def(qid)
		var changed := false
		for raw_obj: Variant in (def.get("objectives", []) as Array):
			if typeof(raw_obj) != TYPE_DICTIONARY:
				continue
			var obj: Dictionary = raw_obj as Dictionary
			if str(obj.get("kind", "")) != "upgrade":
				continue
			var want := str(obj.get("upgrade_target", ""))
			var min_lv := int(obj.get("min_level", 2))
			if (want == "" or want == target_id) and new_level >= min_lv:
				changed = _set_progress(qid, str(obj.get("id", "obj")), float(obj.get("target", 1.0))) or changed
		if changed:
			_emit_and_check(qid)


func on_tier_reached(new_tier: int) -> void:
	for qid in _active_ids():
		var def := get_quest_def(qid)
		var changed := false
		for raw_obj: Variant in (def.get("objectives", []) as Array):
			if typeof(raw_obj) != TYPE_DICTIONARY:
				continue
			var obj: Dictionary = raw_obj as Dictionary
			if str(obj.get("kind", "")) == "reach_tier":
				var want_t := int(obj.get("tier", 2))
				if new_tier >= want_t:
					changed = _set_progress(qid, str(obj.get("id", "obj")), float(obj.get("target", want_t))) or changed
		if changed:
			_emit_and_check(qid)
	check_milestones()


func on_hire(member: Dictionary) -> void:
	var role := str(member.get("role", ""))
	var lv := int(member.get("level", 1))
	for qid in _active_ids():
		var def := get_quest_def(qid)
		var changed := false
		for raw_obj: Variant in (def.get("objectives", []) as Array):
			if typeof(raw_obj) != TYPE_DICTIONARY:
				continue
			var obj: Dictionary = raw_obj as Dictionary
			if str(obj.get("kind", "")) != "hire":
				continue
			if str(obj.get("role", "")) != "" and str(obj.get("role", "")) != role:
				continue
			if int(obj.get("min_level", 0)) > 0 and lv < int(obj.get("min_level", 0)):
				continue
			changed = _add_progress(qid, str(obj.get("id", "obj")), 1.0) or changed
		if changed:
			_emit_and_check(qid)


func on_trip(ground_id: String, had_spoil: bool = false) -> void:
	if not had_spoil:
		stats["clean_trips"] = int(stats.get("clean_trips", 0)) + 1
	for qid in _active_ids():
		var def := get_quest_def(qid)
		var changed := false
		for raw_obj: Variant in (def.get("objectives", []) as Array):
			if typeof(raw_obj) != TYPE_DICTIONARY:
				continue
			var obj: Dictionary = raw_obj as Dictionary
			if str(obj.get("kind", "")) != "trip":
				continue
			if str(obj.get("ground_id", "")) != "" and str(obj.get("ground_id", "")) != ground_id:
				continue
			if bool(obj.get("no_spoil", false)) and had_spoil:
				continue
			if bool(obj.get("unique_grounds", false)):
				if not unique_ground_logs.has(qid):
					unique_ground_logs[qid] = {}
				var seen_g: Dictionary = unique_ground_logs[qid] as Dictionary
				if seen_g.has(ground_id):
					continue
				seen_g[ground_id] = true
				unique_ground_logs[qid] = seen_g
			changed = _add_progress(qid, str(obj.get("id", "obj")), 1.0) or changed
		if changed:
			_emit_and_check(qid)
	check_milestones()


func on_stock_checked(ground_id: String, stock_pct: float) -> void:
	for qid in _active_ids():
		var def := get_quest_def(qid)
		var changed := false
		for raw_obj: Variant in (def.get("objectives", []) as Array):
			if typeof(raw_obj) != TYPE_DICTIONARY:
				continue
			var obj: Dictionary = raw_obj as Dictionary
			if str(obj.get("kind", "")) != "keep_stock":
				continue
			if str(obj.get("ground_id", "")) != "" and str(obj.get("ground_id", "")) != ground_id:
				continue
			var min_pct := float(obj.get("min_pct", 50.0))
			if stock_pct >= min_pct:
				changed = _set_progress(qid, str(obj.get("id", "obj")), float(obj.get("target", 1.0))) or changed
		if changed:
			_emit_and_check(qid)


func on_festival_result(rank: int) -> void:
	for qid in _active_ids():
		var def := get_quest_def(qid)
		var changed := false
		for raw_obj: Variant in (def.get("objectives", []) as Array):
			if typeof(raw_obj) != TYPE_DICTIONARY:
				continue
			var obj: Dictionary = raw_obj as Dictionary
			if str(obj.get("kind", "")) != "festival_place":
				continue
			var max_rank := int(obj.get("max_rank", 3))
			if rank <= max_rank:
				changed = _set_progress(qid, str(obj.get("id", "obj")), float(obj.get("target", 1.0))) or changed
		if changed:
			_emit_and_check(qid)
	check_milestones()


func on_journal_updated() -> void:
	var s := sim()
	if s == null:
		return
	for qid in _active_ids():
		var def := get_quest_def(qid)
		var changed := false
		for raw_obj: Variant in (def.get("objectives", []) as Array):
			if typeof(raw_obj) != TYPE_DICTIONARY:
				continue
			var obj: Dictionary = raw_obj as Dictionary
			if str(obj.get("kind", "")) != "journal":
				continue
			var gid := str(obj.get("ground_id", ""))
			var count := int(s.home.inventory.journal_progress(gid).get("discovered", 0)) if gid != "" else s.home.inventory.discovered_species.size()
			changed = _set_progress(qid, str(obj.get("id", "obj")), float(count)) or changed
		if changed:
			_emit_and_check(qid)
	check_milestones()


func on_talk(npc_id: String, dialogue_id: String = "") -> void:
	for qid in _active_ids():
		var def := get_quest_def(qid)
		var changed := false
		for raw_obj: Variant in (def.get("objectives", []) as Array):
			if typeof(raw_obj) != TYPE_DICTIONARY:
				continue
			var obj: Dictionary = raw_obj as Dictionary
			if str(obj.get("kind", "")) != "talk":
				continue
			if str(obj.get("npc_id", "")) != "" and str(obj.get("npc_id", "")) != npc_id:
				continue
			if str(obj.get("dialogue_id", "")) != "" and str(obj.get("dialogue_id", "")) != dialogue_id:
				continue
			changed = _add_progress(qid, str(obj.get("id", "obj")), 1.0) or changed
		if changed:
			_emit_and_check(qid)


func on_town_project_opened(project_id: String) -> void:
	for qid in _active_ids():
		var def := get_quest_def(qid)
		var changed := false
		for raw_obj: Variant in (def.get("objectives", []) as Array):
			if typeof(raw_obj) != TYPE_DICTIONARY:
				continue
			var obj: Dictionary = raw_obj as Dictionary
			if str(obj.get("kind", "")) == "restore_project":
				var want := str(obj.get("project_id", ""))
				if want == "" or want == project_id:
					changed = _set_progress(qid, str(obj.get("id", "obj")), float(obj.get("target", 1.0))) or changed
		if changed:
			_emit_and_check(qid)
	check_milestones()


func _evaluate_passive_objectives(quest_id: String) -> void:
	var s := sim()
	if s == null:
		return
	var def := get_quest_def(quest_id)
	for raw_obj: Variant in (def.get("objectives", []) as Array):
		if typeof(raw_obj) != TYPE_DICTIONARY:
			continue
		var obj: Dictionary = raw_obj as Dictionary
		var kind := str(obj.get("kind", ""))
		var oid := str(obj.get("id", "obj"))
		match kind:
			"build":
				var bid := str(obj.get("building_id", ""))
				if bid != "" and s.home.layout.has_building(bid):
					_set_progress(quest_id, oid, float(obj.get("target", 1.0)))
			"upgrade":
				var want := str(obj.get("upgrade_target", ""))
				var min_lv := int(obj.get("min_level", 2))
				var lv := _current_upgrade_level(want)
				if lv >= min_lv:
					_set_progress(quest_id, oid, float(obj.get("target", 1.0)))
			"reach_tier":
				var want_t := int(obj.get("tier", 2))
				if s.home.layout.tier >= want_t:
					_set_progress(quest_id, oid, float(obj.get("target", want_t)))
			"journal":
				var gid := str(obj.get("ground_id", ""))
				var count := int(s.home.inventory.journal_progress(gid).get("discovered", 0)) if gid != "" else s.home.inventory.discovered_species.size()
				_set_progress(quest_id, oid, float(count))
			"keep_stock":
				var k_gid := str(obj.get("ground_id", ""))
				var stock_pct := 100.0
				if s.ecology != null:
					stock_pct = s.ecology.get_ground_stock_avg(k_gid)
				if stock_pct >= float(obj.get("min_pct", 50.0)):
					_set_progress(quest_id, oid, float(obj.get("target", 1.0)))
			"restore_project":
				var p_id := str(obj.get("project_id", ""))
				if s.town != null and p_id != "" and s.town.is_open(p_id):
					_set_progress(quest_id, oid, float(obj.get("target", 1.0)))


func _current_upgrade_level(target: String) -> int:
	var s := sim()
	if s == null:
		return 0
	match target:
		"cold_store": return s.home.layout.cold_store_level
		"net_loft": return s.home.layout.net_loft_level
		"rod", "reel", "line": return s.gear.tier(target)
		_: return s.home.layout.get_plot_level(target)


func _active_ids() -> Array[String]:
	var ids: Array[String] = []
	for qid_var: Variant in quest_states:
		var st: Dictionary = quest_states[qid_var] as Dictionary
		if str(st.get("state", "")) == "active":
			ids.append(str(qid_var))
	return ids


func _add_progress(quest_id: String, obj_id: String, delta: float) -> bool:
	if delta <= 0.0 or not quest_states.has(quest_id):
		return false
	var st: Dictionary = quest_states[quest_id] as Dictionary
	var progress: Dictionary = st.get("progress", {}) as Dictionary
	var cur := float(progress.get(obj_id, 0.0))
	var next_val := snappedf(cur + delta, 0.01)
	progress[obj_id] = next_val
	st["progress"] = progress
	return not is_equal_approx(cur, next_val)


func _set_progress(quest_id: String, obj_id: String, value: float) -> bool:
	if not quest_states.has(quest_id):
		return false
	var st: Dictionary = quest_states[quest_id] as Dictionary
	var progress: Dictionary = st.get("progress", {}) as Dictionary
	var cur := float(progress.get(obj_id, 0.0))
	if value <= cur:
		return false
	progress[obj_id] = snappedf(value, 0.01)
	st["progress"] = progress
	return true


func _emit_and_check(quest_id: String) -> void:
	var s := sim()
	if s != null:
		s.quest_updated.emit(get_quest_view(quest_id))
	_check_completion(quest_id)


func _check_completion(quest_id: String) -> void:
	if not is_quest_active(quest_id):
		return
	var view := get_quest_view(quest_id)
	var objs: Array = view.get("objectives", []) as Array
	if objs.is_empty():
		return
	for raw_obj: Variant in objs:
		if not bool((raw_obj as Dictionary).get("done", false)):
			return
	_complete_quest(quest_id)


func _complete_quest(quest_id: String) -> void:
	var st: Dictionary = quest_states[quest_id] as Dictionary
	st["state"] = "completed"
	var def := get_quest_def(quest_id)
	var rewards: Dictionary = (def.get("rewards", {}) as Dictionary).duplicate(true)
	var s := sim()
	if s != null:
		if float(rewards.get("money", 0.0)) != 0.0:
			s.company.add_money(float(rewards["money"]))
		if float(rewards.get("reputation", 0.0)) != 0.0:
			s.company.add_reputation(float(rewards["reputation"]))
		if int(rewards.get("know_how", 0)) != 0:
			s.company.know_how += int(rewards["know_how"])
		var raw_hearts: Variant = rewards.get("hearts", {})
		if typeof(raw_hearts) == TYPE_DICTIONARY and s.town != null:
			for nid_var: Variant in (raw_hearts as Dictionary):
				s.town.add_hearts(str(nid_var), float((raw_hearts as Dictionary)[nid_var]))
		var open_proj := str(rewards.get("open_project", ""))
		if open_proj != "" and s.town != null:
			s.town.set_project_open(open_proj, true)

	var pin_idx := pinned_ids.find(quest_id)
	if pin_idx >= 0:
		pinned_ids.remove_at(pin_idx)

	var completed_view := get_quest_view(quest_id)
	if s != null:
		s.quest_completed.emit(completed_view, rewards)

	var on_done: Variant = def.get("on_complete", {})
	if typeof(on_done) == TYPE_DICTIONARY:
		var oc: Dictionary = on_done as Dictionary
		if s != null:
			var flag_name := str(oc.get("set_flag", ""))
			if flag_name != "" and s.story != null:
				s.story.set_flag(flag_name, true)
			var cc := str(oc.get("complete_chapter", ""))
			if cc != "" and s.story != null:
				s.story.complete_chapter(cc)
			var sc := str(oc.get("start_chapter", ""))
			if sc != "" and s.story != null:
				s.story.start_chapter(sc)
			var raw_unlock: Variant = oc.get("unlock_quests", [])
			if typeof(raw_unlock) == TYPE_ARRAY:
				for uq: Variant in (raw_unlock as Array):
					activate_quest(str(uq))
			var raw_grounds: Variant = oc.get("unlock_grounds", [])
			if typeof(raw_grounds) == TYPE_ARRAY and s.home.fleet != null:
				for ug: Variant in (raw_grounds as Array):
					s.home.fleet.unlock_ground(str(ug))
			var unlock_branch_id := str(oc.get("unlock_branch", ""))
			if unlock_branch_id != "" and s.branches != null:
				s.branches.unlock_branch(unlock_branch_id)
			var cid := str(oc.get("cutscene_id", ""))
			var did := str(oc.get("dialogue_id", ""))
			if cid != "" and s.story != null:
				s.story.request_cutscene(cid)
			elif did != "" and s.story != null:
				s.story.request_dialogue(did)


# --- Notice Board & Townsfolk Requests (M13 #70) ---

func refresh_board(force: bool = false) -> void:
	var s := sim()
	var today := s.calendar.total_days if s != null else 0
	# Remove expired open board offers.
	var kept: Array[Dictionary] = []
	for offer: Dictionary in board_offers:
		if int(offer.get("expires_day", 0)) > today:
			kept.append(offer)
		else:
			expired_log.append({
				"title": str(offer.get("title", "Request")),
				"reason": "Deadline passed before pickup.",
				"day": today,
			})
	board_offers = kept
	if expired_log.size() > 8:
		expired_log = expired_log.slice(expired_log.size() - 8)

	if not force and board_offers.size() >= BOARD_MIN_OFFERS and (today - board_last_refresh_day) < BOARD_REFRESH_DAYS:
		return

	board_last_refresh_day = today
	var used: Dictionary = {}
	for offer: Dictionary in board_offers:
		used[str(offer.get("id", ""))] = true
	for qid_var: Variant in quest_states:
		if str((quest_states[qid_var] as Dictionary).get("state", "")) in ["active", "completed"]:
			used[str(qid_var)] = true

	var target_count := 3
	var rng := s.rng if s != null else RandomNumberGenerator.new()

	var candidates: Array[String] = []
	for rid in request_pool:
		if not used.has(rid):
			candidates.append(rid)

	while board_offers.size() < target_count and not candidates.is_empty():
		var idx := rng.randi() % candidates.size()
		var rid := candidates[idx]
		candidates.remove_at(idx)
		var qdef := get_quest_def(rid)
		var ddays := maxi(5, int(qdef.get("deadline_days", 7)))
		board_offers.append({
			"id": rid,
			"title": str(qdef.get("title", rid)),
			"giver": str(qdef.get("giver", "")),
			"description": str(qdef.get("description", "")),
			"deadline_days": ddays,
			"expires_day": today + ddays,
			"rewards": (qdef.get("rewards", {}) as Dictionary).duplicate(true),
			"quest_data": {},
		})
		used[rid] = true

	# Fallback to templated requests once hand-written ones are used up.
	while board_offers.size() < BOARD_MAX_OFFERS and board_offers.size() < target_count and not request_templates.is_empty():
		var tpl: Dictionary = request_templates[rng.randi() % request_templates.size()]
		var dyn_id := "req_dyn_%d" % _dyn_seq
		_dyn_seq += 1
		var qty := int(tpl.get("qty", 2))
		var sp_id := str(tpl.get("species_id", "sardine"))
		var min_grade := str(tpl.get("min_grade", "C"))
		var ddays := maxi(5, int(tpl.get("deadline_days", 7)))
		var dyn_def := {
			"id": dyn_id,
			"type": "request",
			"title": str(tpl.get("title", "Harbor Request")),
			"giver": str(tpl.get("giver", "pella")),
			"description": "Deliver %d Grade %s+ %s before the deadline." % [qty, min_grade, sp_id.replace("_", " ")],
			"objectives": [{
				"id": "obj",
				"kind": "deliver",
				"label": "Sell %d Grade %s+ %s" % [qty, min_grade, sp_id.replace("_", " ")],
				"species_id": sp_id,
				"min_grade": min_grade,
				"target": qty,
				"metric": "count",
			}],
			"deadline_days": ddays,
			"rewards": {
				"money": int(tpl.get("money", 85)),
				"know_how": 2,
				"hearts": {str(tpl.get("giver", "pella")): float(tpl.get("hearts", 0.45))},
			},
		}
		board_offers.append({
			"id": dyn_id,
			"title": str(dyn_def["title"]),
			"giver": str(dyn_def["giver"]),
			"description": str(dyn_def["description"]),
			"deadline_days": ddays,
			"expires_day": today + ddays,
			"rewards": (dyn_def["rewards"] as Dictionary).duplicate(true),
			"quest_data": dyn_def,
		})

	if s != null:
		s.board_changed.emit()


func get_board_offers() -> Array[Dictionary]:
	var s := sim()
	var today := s.calendar.total_days if s != null else 0
	var out: Array[Dictionary] = []
	for offer: Dictionary in board_offers:
		var entry: Dictionary = offer.duplicate(true)
		entry["days_left"] = maxi(0, int(entry.get("expires_day", today)) - today)
		out.append(entry)
	return out


func accept_board_offer(offer_id: String) -> Dictionary:
	for i in range(board_offers.size()):
		var offer: Dictionary = board_offers[i]
		if str(offer.get("id", "")) != offer_id:
			continue
		var custom_def: Dictionary = offer.get("quest_data", {}) as Dictionary
		if not activate_quest(offer_id, custom_def):
			return {"ok": false, "reason": "Request is already active or finished."}
		board_offers.remove_at(i)
		var s := sim()
		if s != null:
			s.board_changed.emit()
		return {"ok": true, "quest_id": offer_id}
	return {"ok": false, "reason": "Request is no longer on the board."}


# --- Buyer Contracts (M13 #71) ---

func get_available_contracts() -> Array[Dictionary]:
	var active_ids := {}
	for c: Dictionary in active_contracts:
		active_ids[str(c.get("id", ""))] = true
	var out: Array[Dictionary] = []
	for c: Dictionary in contract_catalog:
		var cid := str(c.get("id", ""))
		if active_ids.has(cid):
			continue
		out.append(c.duplicate(true))
	return out


func get_active_contracts() -> Array[Dictionary]:
	var s := sim()
	var today := s.calendar.total_days if s != null else 0
	var out: Array[Dictionary] = []
	for c: Dictionary in active_contracts:
		var entry: Dictionary = c.duplicate(true)
		entry["days_left"] = maxi(0, int(entry.get("due_day", today)) - today)
		out.append(entry)
	return out


func sign_contract(contract_id: String) -> Dictionary:
	if not contract_by_id.has(contract_id):
		return {"ok": false, "reason": "Unknown contract."}
	for existing: Dictionary in active_contracts:
		if str(existing.get("id", "")) == contract_id:
			return {"ok": false, "reason": "Contract already active."}
	var def: Dictionary = contract_by_id[contract_id] as Dictionary
	var s := sim()
	var today := s.calendar.total_days if s != null else 0
	var interval := int(def.get("interval_days", 7))
	var contract := def.duplicate(true)
	contract["delivered"] = 0
	contract["cycles_done"] = 0
	contract["due_day"] = today + interval
	contract["signed_day"] = today
	contract["status"] = "active"
	active_contracts.append(contract)
	if s != null:
		s.contract_changed.emit()
	return {"ok": true, "contract": contract.duplicate(true)}


func _apply_sale_to_contracts(report: Dictionary) -> void:
	if active_contracts.is_empty():
		return
	var buyer_id := str(report.get("buyer_id", ""))
	var sp_id := str(report.get("species_id", ""))
	var qty := int(report.get("qty", 1))
	var is_smoked := bool(report.get("is_smoked", false))
	var changed := false
	for c: Dictionary in active_contracts:
		if str(c.get("buyer_id", "")) != buyer_id:
			continue
		if str(c.get("species_id", "")) != "" and str(c.get("species_id", "")) != sp_id:
			continue
		if bool(c.get("is_smoked", false)) and not is_smoked:
			continue
		c["delivered"] = int(c.get("delivered", 0)) + qty
		changed = true
	if changed and sim() != null:
		sim().contract_changed.emit()


func _tick_contracts(today: int) -> void:
	var s := sim()
	var remaining: Array[Dictionary] = []
	var changed := false
	for c: Dictionary in active_contracts:
		var due := int(c.get("due_day", 0))
		if today < due:
			remaining.append(c)
			continue
		changed = true
		var need := int(c.get("qty_per_cycle", 1))
		var have := int(c.get("delivered", 0))
		if have >= need:
			var cycles_done := int(c.get("cycles_done", 0)) + 1
			var cycles_total := int(c.get("cycles_total", 1))
			var payout := float(c.get("payout_per_cycle", 0.0))
			var rep := float(c.get("rep_reward", 0.0))
			if s != null:
				s.company.add_money(payout)
				s.company.add_reputation(rep * 0.5)
			if cycles_done >= cycles_total:
				contracts_completed += 1
				if s != null:
					s.company.add_reputation(rep)
					s.quest_completed.emit({
						"id": str(c.get("id", "")),
						"type": "contract",
						"title": str(c.get("title", "Contract")),
					}, {"money": payout, "reputation": rep * 1.5})
			else:
				c["cycles_done"] = cycles_done
				c["delivered"] = 0
				c["due_day"] = today + int(c.get("interval_days", 7))
				remaining.append(c)
		else:
			contracts_breached += 1
			var penalty := float(c.get("breach_rep_penalty", 0.2))
			var reason := "Missed %s delivery (%d/%d delivered)." % [str(c.get("title", "contract")), have, need]
			expired_log.append({"title": str(c.get("title", "Contract")), "reason": reason, "day": today})
			if s != null:
				s.company.add_reputation(-penalty)
				s.quest_failed.emit({
					"id": str(c.get("id", "")),
					"type": "contract",
					"title": str(c.get("title", "Contract")),
				}, reason)
	active_contracts = remaining
	if changed and s != null:
		s.contract_changed.emit()
		check_milestones()


# --- Milestones (future Steam achievements, M13 #71) ---

func get_milestones() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in milestone_catalog:
		var mid := str(m.get("id", ""))
		var metric := str(m.get("metric", ""))
		var target := maxf(1.0, float(m.get("target", 1.0)))
		var cur := _milestone_value(metric)
		var entry: Dictionary = m.duplicate(true)
		entry["current"] = minf(cur, target)
		entry["target"] = target
		entry["unlocked"] = bool(unlocked_milestones.get(mid, false))
		out.append(entry)
	return out


func check_milestones() -> void:
	var s := sim()
	for m: Dictionary in milestone_catalog:
		var mid := str(m.get("id", ""))
		if bool(unlocked_milestones.get(mid, false)):
			continue
		var cur := _milestone_value(str(m.get("metric", "")))
		if cur >= float(m.get("target", 1.0)):
			unlocked_milestones[mid] = true
			var rewards: Dictionary = (m.get("rewards", {}) as Dictionary).duplicate(true)
			if s != null:
				if float(rewards.get("money", 0.0)) > 0.0:
					s.company.add_money(float(rewards["money"]))
				if float(rewards.get("reputation", 0.0)) > 0.0:
					s.company.add_reputation(float(rewards["reputation"]))
				if int(rewards.get("know_how", 0)) > 0:
					s.company.know_how += int(rewards["know_how"])
				var entry: Dictionary = m.duplicate(true)
				entry["unlocked"] = true
				s.milestone_unlocked.emit(entry)


func _milestone_value(metric: String) -> float:
	var s := sim()
	match metric:
		"hand_catches": return float(stats.get("hand_catches", 0))
		"sold_weight_kg": return float(stats.get("sold_weight_kg", 0.0))
		"sold_money": return float(stats.get("sold_money", 0.0))
		"clean_trips": return float(stats.get("clean_trips", 0))
		"golden_morphs": return float(stats.get("golden_morphs", 0))
		"species_count": return float(s.home.inventory.discovered_species.size()) if s != null else 0.0
		"festival_wins": return float(s.events.festival_wins) if s != null else 0.0
		"contracts_completed": return float(contracts_completed)
		"town_projects": return float(s.town.open_count()) if s != null and s.town != null else 0.0
		"harbor_tier": return float(s.home.layout.tier) if s != null and s.home.layout != null else 1.0
		_: return 0.0


# --- Daily Tick ---

func tick_day() -> void:
	var s := sim()
	if s == null:
		return
	var today := s.calendar.total_days

	# Expire active quests past their deadline.
	for qid in _active_ids():
		var st: Dictionary = quest_states[qid] as Dictionary
		var dl := int(st.get("deadline_day", 0))
		if dl > 0 and today > dl:
			st["state"] = "expired"
			var title := str(get_quest_def(qid).get("title", qid))
			var reason := "Deadline expired on day %d." % dl
			expired_log.append({"title": title, "reason": reason, "day": today})
			var pin_idx := pinned_ids.find(qid)
			if pin_idx >= 0:
				pinned_ids.remove_at(pin_idx)
			s.quest_failed.emit(get_quest_view(qid), reason)

	# Re-evaluate keep_stock objectives daily so ecology recovery completes quests cleanly.
	if s.ecology != null:
		for g: Dictionary in s.home.fleet.grounds:
			var gid := str(g.get("id", ""))
			if gid != "":
				on_stock_checked(gid, s.ecology.get_ground_stock_avg(gid))

	_tick_contracts(today)
	refresh_board(false)


# --- Persistence ---

func to_dict() -> Dictionary:
	get_goals() # record anything reached since the last check
	var done: Array = completed.keys()
	done.sort()
	return {
		"prologue_goals_done": done,
		"master_rod": master_rod_ready(),
		"quest_states": quest_states.duplicate(true),
		"pinned_ids": pinned_ids.duplicate(),
		"board_offers": board_offers.duplicate(true),
		"board_last_refresh_day": board_last_refresh_day,
		"expired_log": expired_log.duplicate(true),
		"active_contracts": active_contracts.duplicate(true),
		"contracts_completed": contracts_completed,
		"contracts_breached": contracts_breached,
		"unlocked_milestones": unlocked_milestones.duplicate(),
		"unique_ground_logs": unique_ground_logs.duplicate(true),
		"stats": stats.duplicate(true),
		"dyn_seq": _dyn_seq,
	}


func from_dict(data: Dictionary) -> void:
	completed.clear()
	for id in data.get("prologue_goals_done", []):
		completed[str(id)] = true
	master_rod = bool(data.get("master_rod", false))

	quest_states.clear()
	var raw_qs: Variant = data.get("quest_states", {})
	if typeof(raw_qs) == TYPE_DICTIONARY:
		quest_states = (raw_qs as Dictionary).duplicate(true)
	for qid_var: Variant in catalog:
		var q: Dictionary = catalog[qid_var] as Dictionary
		if str(q.get("type", "")) == "collection":
			_ensure_state(str(qid_var), "active", false)

	pinned_ids.clear()
	var raw_pins: Variant = data.get("pinned_ids", [])
	if typeof(raw_pins) == TYPE_ARRAY:
		for pid: Variant in (raw_pins as Array):
			if pinned_ids.size() < MAX_PINNED:
				pinned_ids.append(str(pid))

	board_offers.clear()
	var raw_board: Variant = data.get("board_offers", [])
	if typeof(raw_board) == TYPE_ARRAY:
		for o: Variant in (raw_board as Array):
			if typeof(o) == TYPE_DICTIONARY:
				board_offers.append((o as Dictionary).duplicate(true))
	board_last_refresh_day = int(data.get("board_last_refresh_day", -1))

	expired_log.clear()
	var raw_exp: Variant = data.get("expired_log", [])
	if typeof(raw_exp) == TYPE_ARRAY:
		for e: Variant in (raw_exp as Array):
			if typeof(e) == TYPE_DICTIONARY:
				expired_log.append((e as Dictionary).duplicate(true))

	active_contracts.clear()
	var raw_ac: Variant = data.get("active_contracts", [])
	if typeof(raw_ac) == TYPE_ARRAY:
		for ac: Variant in (raw_ac as Array):
			if typeof(ac) == TYPE_DICTIONARY:
				active_contracts.append((ac as Dictionary).duplicate(true))
	contracts_completed = int(data.get("contracts_completed", 0))
	contracts_breached = int(data.get("contracts_breached", 0))

	unlocked_milestones.clear()
	var raw_ms: Variant = data.get("unlocked_milestones", {})
	if typeof(raw_ms) == TYPE_DICTIONARY:
		for key: Variant in (raw_ms as Dictionary):
			if bool((raw_ms as Dictionary)[key]):
				unlocked_milestones[str(key)] = true

	var raw_stats: Variant = data.get("stats", {})
	if typeof(raw_stats) == TYPE_DICTIONARY:
		for k: Variant in (raw_stats as Dictionary):
			stats[str(k)] = (raw_stats as Dictionary)[k]
	unique_ground_logs = SimModule.copy_dict(data.get("unique_ground_logs", {}))
	_dyn_seq = int(data.get("dyn_seq", 1))
	if board_offers.is_empty():
		refresh_board(true)

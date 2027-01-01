class_name SimQuests
extends SimModule
## Data-driven quest engine (M13 #66, #70, #71; M20 #166):
## - Story quests start on their own, one after the other
## - Side quests (townsfolk requests, atlases, buyer contracts) are offers: they
##   open chapter by chapter and count only once the player accepts them
## - Objective types: catch, deliver, sell_total, build, upgrade, reach_tier,
##   hire, trip, keep_stock, festival_place, journal, talk, restore_project, cook
## - One focused quest for the HUD, a notice board (offers with deadlines),
##   recurring buyer contracts (with breach penalty), and career milestones
## - Preserves legacy get_goals() compatibility for M4/M7/M10 tests.

const MASTER_ROD_SPECIES: int = 10
## Story order. A side quest's "chapter" names the one it opens in.
const CHAPTERS: Array[String] = ["prologue", "ch1", "ch2", "ch3", "ch4", "finale"]
## What the player reads for each chapter: [short label, name].
const CHAPTER_NAMES := {
	"prologue": ["Prologue", "The Letter"],
	"ch1": ["Chapter 1", "Lights in the Café"],
	"ch2": ["Chapter 2", "The Dark Headland"],
	"ch3": ["Chapter 3", "The Empty Shelf"],
	"ch4": ["Chapter 4", "The Ferry Home"],
	"finale": ["Finale", "The Council Vote"],
}
## Objectives about what the harbor already is or has: earlier work counts on accept.
const RECORDED_KINDS: Array[String] = ["build", "upgrade", "reach_tier", "keep_stock", "journal", "restore_project"]
const BOARD_MIN_OFFERS: int = 1
const BOARD_TARGET_OFFERS: int = 2
## A new chapter adds this many requests to what is on the board already.
const CHAPTER_WAVE_OFFERS: int = 2
const BOARD_REFRESH_DAYS: int = 7
const HEART_STEPS: Array[int] = [3, 4] # hearts at which somebody shares a story of their own
const QUEST_FILES: Array[String] = [
	"res://data/quests/prologue.json",
	"res://data/quests/chapter_1.json",
	"res://data/quests/chapter_2.json",
	"res://data/quests/chapter_3.json",
	"res://data/quests/chapter_4.json",
	"res://data/quests/finale.json",
	"res://data/quests/requests.json",
	"res://data/quests/collections.json",
	"res://data/quests/hearts.json",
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
## Side quest the player put in focus; "" follows the story.
var focused_id: String = ""

## Notice board offers: Array[Dictionary] of {id, title, giver, deadline_days, expires_day, quest_data}
var board_offers: Array[Dictionary] = []
var board_last_refresh_day: int = -1
var expired_log: Array[Dictionary] = [] # recent expired requests explanation

## Active & finished contracts: Array[Dictionary]
var active_contracts: Array[Dictionary] = []
var contracts_completed: int = 0
var contracts_breached: int = 0
## Contracts seen through to the end: contract id -> times.
var finished_contracts: Dictionary = {}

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
	"best_festival_rank": 0,
}

## Legacy Prologue goals completed so far (kept for M4/M7/M10 compatibility).
var completed: Dictionary = {}
## Gunnar's master rod hook: set once ten species are in the journal.
var master_rod: bool = false
var _dyn_seq: int = 1
## Dev mode opens things without playing the story: nothing counts meanwhile.
var on_hold: bool = false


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
			"label": Loc.f("Gunnar's master rod: catch 10 species (%d/%d)", [mini(found, MASTER_ROD_SPECIES), MASTER_ROD_SPECIES]),
			"done": master_rod_ready(),
		},
	]


# --- Quest lifecycle ---

## Read-only internal lookup (no deep copy); callers must never mutate it.
func _quest_def_ref(quest_id: String) -> Dictionary:
	if catalog.has(quest_id):
		return catalog[quest_id] as Dictionary
	if quest_states.has(quest_id):
		var st: Dictionary = quest_states[quest_id] as Dictionary
		var data_val: Variant = st.get("data")
		if typeof(data_val) == TYPE_DICTIONARY and not (data_val as Dictionary).is_empty():
			return data_val as Dictionary
	return {}


func get_quest_def(quest_id: String) -> Dictionary:
	var ref := _quest_def_ref(quest_id)
	return ref.duplicate(true) if not ref.is_empty() else {}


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
	if def.is_empty() or _story_over():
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
	if s != null and s.events != null and def.has("call_festival_days"):
		s.events.keep_called()
	_evaluate_passive_objectives(quest_id)
	if s != null:
		s.quest_accepted.emit(get_quest_view(quest_id))
	_check_completion(quest_id)
	return true


# --- Focus: the one quest on the HUD (M20 #175) ---

## Puts an accepted quest or signed contract in focus. The current story step is
## the default, so choosing it means following the story again.
func focus_quest(quest_id: String) -> bool:
	if not is_tracked(quest_id):
		return false
	focused_id = "" if quest_id == _current_story_id() else quest_id
	var s := sim()
	if s != null:
		s.quest_updated.emit(get_tracked_view(quest_id))
	return true


## Id of the quest in focus: the player's pick, else the story, else any active quest.
func get_focused_id() -> String:
	if focused_id != "" and is_tracked(focused_id):
		return focused_id
	var story_id := _current_story_id()
	if story_id != "":
		return story_id
	var side := get_side_quests("active")
	return str(side[0]["id"]) if not side.is_empty() else ""


func is_focused(quest_id: String) -> bool:
	return quest_id != "" and get_focused_id() == quest_id


func get_focused_quest() -> Dictionary:
	return get_tracked_view(get_focused_id())


## An accepted quest or a signed contract.
func is_tracked(quest_id: String) -> bool:
	return is_quest_active(quest_id) or not _active_contract(quest_id).is_empty()


func get_tracked_view(quest_id: String) -> Dictionary:
	var contract := _active_contract(quest_id)
	return get_quest_view(quest_id) if contract.is_empty() else get_contract_view(contract)


func _current_story_id() -> String:
	var active := get_quests_by_type("story", "active")
	return str(active[0]["id"]) if not active.is_empty() else ""


## Where the player is in the story: {id, label, name, step, total}. `step` counts
## the step being worked on. Empty for harbors without a story and after its end.
func chapter_info() -> Dictionary:
	var s := sim()
	if s == null or s.story == null or _story_over():
		return {}
	var current := _current_story_id()
	var id := str(get_quest_def(current).get("chapter", "")) if current != "" else str(s.story.active_chapter if s.story.active_chapter != "" else s.story.chapter).trim_suffix("_active")
	if not CHAPTER_NAMES.has(id):
		return {}
	var steps := chapter_steps(id)
	var done := steps.filter(is_quest_completed).size()
	return {
		"id": id,
		"label": str((CHAPTER_NAMES[id] as Array)[0]),
		"name": str((CHAPTER_NAMES[id] as Array)[1]),
		"step": mini(done + 1, steps.size()),
		"done": done,
		"total": steps.size(),
	}


## A chapter's story quests in their order.
func chapter_steps(chapter: String) -> Array[String]:
	var ids: Array[String] = []
	for quest_id: String in catalog:
		var def: Dictionary = catalog[quest_id]
		if str(def.get("type", "")) == "story" and str(def.get("chapter", "")) == chapter:
			ids.append(quest_id)
	ids.sort_custom(func(a: String, b: String) -> bool: return int(catalog[a].get("order", 0)) < int(catalog[b].get("order", 0)))
	return ids


# --- After the ending (#296) ---

func _story_over() -> bool:
	var s := sim()
	return s != null and s.story != null and s.story.is_over()


## The story is told: open story steps, requests and collections end with it and
## the Notice Board stays empty. Buyer contracts are trade, so they go on.
func close_for_ending() -> void:
	for qid_var: Variant in quest_states:
		var st: Dictionary = quest_states[qid_var]
		if str(st.get("state", "")) == "active":
			st["state"] = "closed"
	board_offers.clear()
	expired_log.clear()
	if _active_contract(focused_id).is_empty():
		focused_id = ""
	var s := sim()
	if s != null:
		s.board_changed.emit()


# --- Side quests: offers, acceptance and chapter gates (M20 #166) ---

## How far the story has come, as an index in CHAPTERS. Harbors without a story
## (older saves, freeplay) count as past the last chapter.
func chapter_rank() -> int:
	var s := sim()
	if s == null or s.story == null or (s.story.chapter == "" and s.story.active_chapter == ""):
		return CHAPTERS.size()
	var playing := CHAPTERS.find(s.story.active_chapter.trim_suffix("_active"))
	return maxi(0, maxi(playing, CHAPTERS.find(s.story.chapter)))


## A side quest's chapter has been reached.
func is_chapter_open(def: Dictionary) -> bool:
	return CHAPTERS.find(str(def.get("chapter", ""))) <= chapter_rank()


## Side quests as quest views. state: "available", "active" or "completed".
func get_side_quests(state: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match state:
		"available":
			for offer in get_board_offers():
				var view := get_offer_view(str(offer["id"]))
				view["days_left"] = int(offer["days_left"])
				out.append(view)
			for qid_var: Variant in catalog:
				var def: Dictionary = catalog[qid_var] as Dictionary
				if str(def.get("type", "")) == "collection" and get_quest_state(str(qid_var)) == "locked" and is_chapter_open(def) and not _story_over():
					out.append(get_offer_view(str(qid_var)))
			for c in get_available_contracts():
				out.append(get_offer_view(str(c["id"])))
		"active":
			for c in active_contracts:
				out.append(get_contract_view(c))
			for view in get_quests_by_type("", "active"):
				if str(view["type"]) != "story":
					out.append(view)
			out.sort_custom(_sort_by_deadline)
		"completed":
			for view in get_quests_by_type("", "completed"):
				if str(view["type"]) != "story":
					out.append(view)
			for cid_var: Variant in finished_contracts:
				var done := get_offer_view(str(cid_var))
				if not done.is_empty():
					done["state"] = "completed"
					done["times"] = int(finished_contracts[cid_var])
					out.append(done)
	return out


## Side quests the player could take that open in later chapters.
func locked_side_quest_count() -> int:
	var count := 0
	if _story_over():
		return count
	for qid in request_pool:
		count += 0 if is_chapter_open(catalog[qid] as Dictionary) else 1
	for def in contract_catalog:
		count += 0 if is_chapter_open(def) else 1
	for qid_var: Variant in catalog:
		var def: Dictionary = catalog[qid_var] as Dictionary
		if str(def.get("type", "")) == "collection" and get_quest_state(str(qid_var)) == "locked" and not is_chapter_open(def):
			count += 1
	return count


## View of a side quest nobody accepted yet. Progress shows what would count already.
func get_offer_view(quest_id: String) -> Dictionary:
	if contract_by_id.has(quest_id):
		var c := get_contract_view(contract_by_id[quest_id] as Dictionary)
		c["state"] = "available"
		c["blocked"] = contract_block_reason(quest_id)
		return c
	var def := get_quest_def(quest_id)
	for offer in board_offers:
		if str(offer.get("id", "")) == quest_id and not (offer.get("quest_data", {}) as Dictionary).is_empty():
			def = (offer["quest_data"] as Dictionary).duplicate(true)
	if def.is_empty():
		return {}
	var progress: Dictionary = {}
	for raw_obj: Variant in (def.get("objectives", []) as Array):
		var obj: Dictionary = raw_obj as Dictionary
		progress[str(obj.get("id", "obj"))] = recorded_progress(obj)
	return _view_from(quest_id, def, {"state": "available", "progress": progress})


## Accepts any side quest offer: a board request, an atlas or a buyer contract.
func accept_side_quest(quest_id: String) -> Dictionary:
	if contract_by_id.has(quest_id):
		return sign_contract(quest_id)
	for offer in board_offers:
		if str(offer.get("id", "")) == quest_id:
			return accept_board_offer(quest_id)
	var def := get_quest_def(quest_id)
	if not str(def.get("type", "")) in ["collection", "heart"]:
		return {"ok": false, "reason": "This quest is no longer on offer."}
	if not is_chapter_open(def):
		return {"ok": false, "reason": "Opens later in the story."}
	if not activate_quest(quest_id):
		return {"ok": false, "reason": "You already have this quest."}
	return {"ok": true, "quest_id": quest_id}


## One line on what counts when the quest is accepted.
static func fairness_note(view: Dictionary) -> String:
	if str(view.get("type", "")) == "contract":
		return "Deliveries count from the day you sign."
	var recorded := false
	var counted := false
	for raw_obj: Variant in (view.get("objectives", []) as Array):
		var kind := str((raw_obj as Dictionary).get("kind", ""))
		recorded = recorded or RECORDED_KINDS.has(kind)
		counted = counted or not RECORDED_KINDS.has(kind)
	if recorded and not counted:
		return "What you have done already counts."
	return "Counts from the moment you accept."


## A new chapter's requests join the board; nothing already on it is taken down.
func open_chapter_wave() -> void:
	_fill_board(board_offers.size() + CHAPTER_WAVE_OFFERS, CHAPTERS[mini(chapter_rank(), CHAPTERS.size() - 1)])
	var s := sim()
	if s != null:
		s.board_changed.emit()


## Clears the board and posts the current chapter's requests.
func reset_board() -> void:
	board_offers.clear()
	refresh_board(true)


## Repairs what an older or half-written save left out: story steps, grounds and
## routes a finished step should have opened, and progress already on record.
func after_load() -> void:
	var s := sim()
	if _story_over():
		close_for_ending() # saves from before quests ended with the story
		return
	_pass_missed_steps()
	for qid_var: Variant in quest_states.keys():
		var qid := str(qid_var)
		var def := get_quest_def(qid)
		if str(def.get("type", "")) != "story" or not is_quest_completed(qid) or bool((quest_states[qid] as Dictionary).get("held", false)):
			continue
		var after: Dictionary = def.get("on_complete", {}) as Dictionary
		_open_places(after)
		for next: Variant in (after.get("unlock_quests", []) as Array):
			activate_quest(str(next))
	for view in get_quests_by_type("story", "active"):
		_evaluate_passive_objectives(str(view["id"]))
		_check_completion(str(view["id"]))
	if board_offers.is_empty() and s != null:
		refresh_board(true)


## Story steps written after this harbor had already passed them count as done,
## without a reward, so an old save goes on where it was. Their scenes count as
## seen, so the pages in them can be read in "Story so far".
func _pass_missed_steps() -> void:
	var s := sim()
	var steps: Array[String] = []
	for chapter in CHAPTERS:
		steps.append_array(chapter_steps(chapter))
	var last := -1
	for i in steps.size():
		if get_quest_state(steps[i]) != "locked" and not bool((catalog[steps[i]] as Dictionary).get("parallel", false)):
			last = i
	for i in last:
		if get_quest_state(steps[i]) != "locked":
			continue
		var def: Dictionary = catalog[steps[i]]
		# A side step of the chapter being played can still open by itself.
		if bool(def.get("parallel", false)) and str(def["chapter"]) == str((catalog[steps[last]] as Dictionary)["chapter"]):
			continue
		quest_states[steps[i]] = {"id": steps[i], "state": "completed", "progress": {}, "accepted_day": 0, "deadline_day": 0, "data": {}, "passed": true}
		s.story.mark_dialogue_seen(str((def["on_complete"] as Dictionary).get("dialogue_id", "")))
		for obj: Dictionary in def["objectives"] as Array:
			s.story.mark_dialogue_seen(str(obj.get("scene", "")))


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
	var def := _quest_def_ref(quest_id)
	if def.is_empty():
		return {}
	return _view_from(quest_id, def, quest_states[quest_id] as Dictionary)


func _view_from(quest_id: String, def: Dictionary, st: Dictionary) -> Dictionary:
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
		obj["quest_id"] = quest_id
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
		"card_tip": str(def.get("card_tip", "")),
		"state": str(st.get("state", "locked")),
		"objectives": objs_out,
		"rewards": (def.get("rewards", {}) as Dictionary).duplicate(true),
		"deadline_day": deadline_day,
		"deadline_days": int(def.get("deadline_days", 0)),
		"days_left": maxi(0, deadline_day - today) if deadline_day > 0 else -1,
		"accepted_day": int(st.get("accepted_day", 0)),
	}


func _sort_by_deadline(a: Dictionary, b: Dictionary) -> bool:
	var da := int(a.get("days_left", -1))
	var db := int(b.get("days_left", -1))
	return (da if da >= 0 else 9999) < (db if db >= 0 else 9999)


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
		var def := _quest_def_ref(qid)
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
		var def := _quest_def_ref(qid)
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
		var def := _quest_def_ref(qid)
		var changed := false
		for raw_obj: Variant in (def.get("objectives", []) as Array):
			if typeof(raw_obj) != TYPE_DICTIONARY:
				continue
			var obj: Dictionary = raw_obj as Dictionary
			if str(obj.get("kind", "")) == "build":
				var target_bid := str(obj.get("building_id", ""))
				if target_bid == "" or target_bid == building_id:
					changed = _add_progress(qid, str(obj.get("id", "obj")), 1.0) or changed
			elif str(obj.get("or_building_id", "")) == building_id:
				changed = _set_progress(qid, str(obj.get("id", "obj")), float(obj.get("target", 1.0))) or changed
		if changed:
			_emit_and_check(qid)


func on_upgrade(target_id: String, new_level: int) -> void:
	for qid in _active_ids():
		var def := _quest_def_ref(qid)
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
		var def := _quest_def_ref(qid)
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
		var def := _quest_def_ref(qid)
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
		var def := _quest_def_ref(qid)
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
		var def := _quest_def_ref(qid)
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
	var best := int(stats.get("best_festival_rank", 0))
	stats["best_festival_rank"] = rank if best == 0 else mini(best, rank)
	for qid in _active_ids():
		var def := _quest_def_ref(qid)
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
		var def := _quest_def_ref(qid)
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
		var def := _quest_def_ref(qid)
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
			if bool(obj.get("last", false)) and not _is_ready_for_last(qid):
				continue
			changed = _add_progress(qid, str(obj.get("id", "obj")), 1.0) or changed
		if changed:
			_emit_and_check(qid)


## The player gave the answer a step was waiting for.
func on_flag(flag: String) -> void:
	for qid in _active_ids():
		for obj: Dictionary in _quest_def_ref(qid).get("objectives", []) as Array:
			if str(obj.get("kind", "")) == "answer" and str(obj["flag"]) == flag and _set_progress(qid, str(obj["id"]), 1.0):
				_emit_and_check(qid)


## A dish from Pella's kitchen is ready. "min_tier" asks for one cooked that well.
func on_dish_cooked(recipe_id: String, tier: String) -> void:
	for qid in _active_ids():
		var changed := false
		for obj: Dictionary in _quest_def_ref(qid).get("objectives", []) as Array:
			if str(obj.get("kind", "")) != "cook" or not str(obj.get("recipe_id", "")) in ["", recipe_id]:
				continue
			if SimKitchen.TIERS.find(tier) < SimKitchen.TIERS.find(str(obj.get("min_tier", "rough"))):
				continue
			changed = _add_progress(qid, str(obj.get("id", "obj")), 1.0) or changed
		if changed:
			_emit_and_check(qid)


func on_town_project_opened(project_id: String) -> void:
	for qid in _active_ids():
		var def := _quest_def_ref(qid)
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
	if sim() == null:
		return
	for raw_obj: Variant in (_quest_def_ref(quest_id).get("objectives", []) as Array):
		if typeof(raw_obj) == TYPE_DICTIONARY:
			var obj: Dictionary = raw_obj as Dictionary
			_set_progress(quest_id, str(obj.get("id", "obj")), recorded_progress(obj))


## Progress the harbor already has on record for an objective, 0 for plain counters.
## "count_existing" makes a counter look back too, for story steps that would
## otherwise ask for the same thing twice or never finish.
func recorded_progress(obj: Dictionary) -> float:
	var s := sim()
	if s == null:
		return 0.0
	var target := float(obj.get("target", 1.0))
	var met := false
	match str(obj.get("kind", "")):
		"build":
			var bid := str(obj.get("building_id", ""))
			met = bid != "" and s.home.layout.has_building(bid)
		"upgrade":
			met = _current_upgrade_level(str(obj.get("upgrade_target", ""))) >= int(obj.get("min_level", 2))
		"reach_tier":
			met = s.home.layout.tier >= int(obj.get("tier", 2))
		"journal":
			var gid := str(obj.get("ground_id", ""))
			return float(s.home.inventory.journal_progress(gid)["discovered"]) if gid != "" else float(s.home.inventory.discovered_species.size())
		"answer":
			met = s.story.has_flag(str(obj["flag"]))
		"keep_stock":
			met = s.ecology == null or s.ecology.get_ground_stock_avg(str(obj.get("ground_id", ""))) >= float(obj.get("min_pct", 50.0))
		"restore_project":
			var pid := str(obj.get("project_id", ""))
			var other := str(obj.get("or_building_id", ""))
			met = (s.town != null and pid != "" and s.town.is_open(pid)) or (other != "" and s.home.layout.has_building(other))
		"hire":
			if bool(obj.get("count_existing", false)):
				var role := str(obj.get("role", ""))
				return float(s.home.crew.hired_staff.filter(func(m: Dictionary) -> bool: return role == "" or str(m.get("role", "")) == role).size())
		"catch":
			if bool(obj.get("count_existing", false)):
				return float(s.home.inventory.journal_entry(str(obj.get("species_id", "")))["caught"])
		"festival_place":
			if bool(obj.get("count_existing", false)):
				var best := int(stats.get("best_festival_rank", 0))
				met = s.events.festival_wins > 0 or (best > 0 and best <= int(obj.get("max_rank", 3)))
	return target if met else 0.0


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
	if on_hold or delta <= 0.0 or not quest_states.has(quest_id):
		return false
	var st: Dictionary = quest_states[quest_id] as Dictionary
	var progress: Dictionary = st.get("progress", {}) as Dictionary
	var cur := float(progress.get(obj_id, 0.0))
	var next_val := snappedf(cur + delta, 0.01)
	progress[obj_id] = next_val
	st["progress"] = progress
	return not is_equal_approx(cur, next_val)


func _set_progress(quest_id: String, obj_id: String, value: float) -> bool:
	if on_hold or not quest_states.has(quest_id):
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
	st["completed_day"] = sim().calendar.total_days if sim() != null else 0
	var def := get_quest_def(quest_id)
	var rewards: Dictionary = (def.get("rewards", {}) as Dictionary).duplicate(true)
	rewards["money"] = float(rewards.get("money", 0.0))
	rewards["know_how"] = int(rewards.get("know_how", 0))
	rewards["reputation"] = float(rewards.get("reputation", 0.0))
	if typeof(rewards.get("hearts")) != TYPE_DICTIONARY:
		rewards["hearts"] = {}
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

	if focused_id == quest_id:
		focused_id = ""

	var after: Dictionary = def.get("on_complete", {}) as Dictionary
	rewards.merge(_reward_extras(def))
	if s != null:
		s.quest_completed.emit(get_quest_view(quest_id), rewards)
		if _is_chapter_unfinished(quest_id):
			st["held"] = true
		elif not after.is_empty():
			_run_on_complete(after)
		if str(def.get("type", "")) == "story":
			_close_held_chapter(str(def.get("chapter", "")))


## Dev mode: finishes the current story step as if it was played. Returns its title,
## or "" when there is none.
func debug_finish_story_step() -> String:
	var id := _current_story_id()
	if not is_quest_active(id):
		return ""
	var title := str(_quest_def_ref(id).get("title", id))
	_complete_quest(id)
	return title


## What finishing a quest leads to, for the completion card: the next story
## step's title and the names of what opens.
func _reward_extras(def: Dictionary) -> Dictionary:
	var s := sim()
	var after: Dictionary = def.get("on_complete", {}) as Dictionary
	if _is_chapter_unfinished(str(def.get("id", ""))):
		after = {} # what it opens comes with the end of the chapter
	var next_title := ""
	for next: Variant in (after.get("unlock_quests", []) as Array):
		if next_title == "" and get_quest_state(str(next)) == "locked":
			next_title = str(get_quest_def(str(next)).get("title", ""))
	if next_title == "" and str(def.get("type", "")) == "story":
		next_title = str(get_quest_def(_current_story_id()).get("title", ""))
	var opened: Array[String] = []
	if s != null:
		var pid := str((def.get("rewards", {}) as Dictionary).get("open_project", ""))
		if pid != "":
			opened.append(str((s.town.projects_by_id.get(pid, {}) as Dictionary).get("name", pid)))
		for gid: Variant in (after.get("unlock_grounds", []) as Array):
			opened.append(Loc.f("%s on the Sea Chart", str((s.home.fleet.grounds_by_id.get(str(gid), {}) as Dictionary).get("name", gid))))
		var bid := str(after.get("unlock_branch", ""))
		if bid != "":
			opened.append(Loc.f("%s ferry route", str(s.branches.get_def(bid).get("name", bid))))
		var chapter_done := str(after.get("complete_chapter", ""))
		for info in s.home.layout.get_tiers():
			if chapter_done != "" and str(info.get("chapter", "")) == chapter_done and int(info["tier"]) > s.home.layout.tier:
				opened.append(Loc.f("Tier %d %s", [int(info["tier"]), str(info["name"])]))
		if str(after.get("start_chapter", "")) != "":
			opened.append("New side quests")
	return {"next_quest_title": next_title, "unlocks": opened}


## A step that runs beside the others ("parallel") closes its chapter only when
## the rest of the chapter is done as well.
func _is_chapter_unfinished(quest_id: String) -> bool:
	var def := _quest_def_ref(quest_id)
	return bool(def.get("parallel", false)) and (def["on_complete"] as Dictionary).has("complete_chapter") \
		and chapter_steps(str(def["chapter"])).any(func(id: String) -> bool: return id != quest_id and get_quest_state(id) in ["locked", "active"])


func _close_held_chapter(chapter: String) -> void:
	for id in chapter_steps(chapter):
		var st: Dictionary = quest_states.get(id, {})
		if bool(st.get("held", false)) and not _is_chapter_unfinished(id):
			st.erase("held")
			_run_on_complete((catalog[id] as Dictionary)["on_complete"] as Dictionary)


func _run_on_complete(after: Dictionary) -> void:
	var s := sim()
	var chapter_done := str(after.get("complete_chapter", ""))
	var chapter_next := str(after.get("start_chapter", ""))
	# One autosave at the end: an earlier one would miss the next story step.
	var outer_hold := s.story.hold_autosave
	s.story.hold_autosave = true
	s.story.set_flag(str(after.get("set_flag", "")), true)
	s.story.complete_chapter(chapter_done)
	if chapter_next != "":
		s.story.start_chapter(chapter_next)
	_open_places(after)
	for next: Variant in (after.get("unlock_quests", []) as Array):
		activate_quest(str(next))
	if chapter_next != "":
		open_chapter_wave()
	s.story.hold_autosave = outer_hold
	if after.has("call_council_days"):
		s.events.call_council(int(after["call_council_days"]))
	if not outer_hold and (chapter_done != "" or chapter_next != ""):
		s.autosave("chapter_start")
	var cutscene := str(after.get("cutscene_id", ""))
	var dialogue := str(after.get("dialogue_id", ""))
	if cutscene != "":
		s.story.request_cutscene(cutscene)
	elif dialogue != "":
		s.story.request_dialogue(dialogue)


## Grounds and ferry routes a finished story step opens.
func _open_places(after: Dictionary) -> void:
	var s := sim()
	for gid: Variant in (after.get("unlock_grounds", []) as Array):
		s.home.fleet.unlock_ground(str(gid))
	var branch := str(after.get("unlock_branch", ""))
	if branch != "":
		s.branches.unlock_branch(branch)


# --- Notice Board & Townsfolk Requests (M13 #70) ---

func refresh_board(force: bool = false) -> void:
	if _story_over():
		return
	var s := sim()
	var today := s.calendar.total_days if s != null else 0
	var any_expired := false
	for offer: Dictionary in board_offers:
		if int(offer.get("expires_day", 0)) <= today:
			any_expired = true
			break
	if any_expired:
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
	_fill_board(BOARD_TARGET_OFFERS)
	if s != null:
		s.board_changed.emit()


## Posts requests until the board holds `count`. `first_chapter` picks from that
## chapter's own requests before older ones.
func _fill_board(count: int, first_chapter: String = "") -> void:
	var s := sim()
	if s == null or _story_over():
		return
	var used: Dictionary = {}
	for offer: Dictionary in board_offers:
		used[str(offer.get("id", ""))] = true
	for qid_var: Variant in quest_states:
		if str((quest_states[qid_var] as Dictionary).get("state", "")) in ["active", "completed"]:
			used[str(qid_var)] = true

	# Own dice, seeded from the day: the board never shifts the harbor's other
	# rolls, and a loaded save posts the same requests.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([s.rng.seed, s.calendar.total_days, _dyn_seq, used.size()])

	var fresh: Array[String] = []
	var older: Array[String] = []
	for rid in request_pool:
		if used.has(rid) or not _can_offer(catalog[rid] as Dictionary):
			continue
		if first_chapter != "" and str((catalog[rid] as Dictionary).get("chapter", "")) == first_chapter:
			fresh.append(rid)
		else:
			older.append(rid)
	for pool: Array[String] in [fresh, older]:
		while board_offers.size() < count and not pool.is_empty():
			var idx := rng.randi() % pool.size()
			_post_offer(pool[idx], catalog[pool[idx]] as Dictionary, {})
			pool.remove_at(idx)

	# Made-up repeat requests once the written ones run out, one per species.
	var templates: Array[Dictionary] = []
	for tpl in request_templates:
		var def := _template_def(tpl)
		if _can_offer(def) and not board_offers.any(func(o: Dictionary) -> bool: return str(o.get("title", "")) == str(def["title"])):
			templates.append(def)
	# One at a time, so the board is never a list of errands (#306).
	while board_offers.size() < count and not templates.is_empty() and not board_offers.any(func(o: Dictionary) -> bool: return str(o["id"]).begins_with("req_dyn_")):
		var idx := rng.randi() % templates.size()
		var def: Dictionary = templates[idx]
		templates.remove_at(idx)
		def["id"] = "req_dyn_%d" % _dyn_seq
		_dyn_seq += 1
		_post_offer(str(def["id"]), def, def)


func _post_offer(quest_id: String, def: Dictionary, quest_data: Dictionary) -> void:
	var today := sim().calendar.total_days
	var open_days := maxi(5, int(def.get("deadline_days", 7)))
	# Taken on its last day, the request still has to fit into the fish's season.
	open_days = clampi(_season_days(def) - int(def.get("deadline_days", 7)), 2, open_days)
	board_offers.append({
		"id": quest_id,
		"title": str(def.get("title", quest_id)),
		"giver": str(def.get("giver", "")),
		"description": str(def.get("description", "")),
		"deadline_days": int(def.get("deadline_days", 7)),
		"expires_day": today + open_days,
		"rewards": (def.get("rewards", {}) as Dictionary).duplicate(true),
		"quest_data": quest_data,
	})


func _template_def(tpl: Dictionary) -> Dictionary:
	var qty := int(tpl.get("qty", 2))
	var species := str(tpl.get("species_id", "sardine"))
	var grade := str(tpl.get("min_grade", "C"))
	var fish := species.replace("_", " ")
	return {
		"id": "",
		"type": "request",
		"chapter": str(tpl.get("chapter", "")),
		"title": str(tpl.get("title", "Harbor Request")),
		"giver": str(tpl.get("giver", "pella")),
		"description": Loc.f("Deliver %d Grade %s+ %s before the deadline.", [qty, grade, fish]),
		"tip": Loc.f("Any buyer in the Market will do. Smoked %s counts too.", fish),
		"objectives": [{
			"id": "obj",
			"kind": "deliver",
			"label": Loc.f("Sell %d Grade %s+ %s", [qty, grade, fish]),
			"species_id": species,
			"min_grade": grade,
			"target": qty,
			"metric": "count",
		}],
		"deadline_days": maxi(5, int(tpl.get("deadline_days", 7))),
		"rewards": {
			"money": int(tpl.get("money", 85)),
			"know_how": 2,
			"hearts": {str(tpl.get("giver", "pella")): float(tpl.get("hearts", 0.45))},
		},
	}


## A request goes on the board only when its chapter is open, it can be done
## from here before the deadline, and it is not done already.
func _can_offer(def: Dictionary) -> bool:
	if not is_chapter_open(def) or _season_days(def) < int(def.get("deadline_days", 7)) + 2:
		return false
	var all_done := true
	for raw_obj: Variant in (def.get("objectives", []) as Array):
		var obj: Dictionary = raw_obj as Dictionary
		if not is_objective_reachable(obj):
			return false
		all_done = all_done and recorded_progress(obj) >= float(obj.get("target", 1.0))
	return not all_done


## The harbor has what an objective needs: the ground, the buyer, the smoker.
func is_objective_reachable(obj: Dictionary) -> bool:
	var s := sim()
	if str(obj.get("kind", "")) == "cook":
		if s.kitchen.closed_reason() != "" or (obj.has("recipe_id") and not s.kitchen.is_known(str(obj["recipe_id"]))):
			return false
	var species := str(obj.get("species_id", ""))
	if species != "":
		var grounds: Array = s.species_db.get_by_id(species).get("grounds", []) as Array
		if not grounds.any(func(g: Variant) -> bool: return _is_ground_open(str(g))):
			return false
	var ground := str(obj.get("ground_id", ""))
	if ground != "" and not _is_ground_open(ground):
		return false
	var buyer := str(obj.get("buyer_id", ""))
	if buyer != "" and s.market.buyer_lock_reason(buyer) != "":
		return false
	return not bool(obj.get("is_smoked", false)) or s.home.layout.smoker_unlocked


func _is_ground_open(ground_id: String) -> bool:
	for h in sim().get_harbors():
		if h.fleet.is_ground_unlocked(ground_id):
			return true
	return false


## Days until the first fish a quest asks for leaves the water, 0 when it is gone.
func _season_days(def: Dictionary) -> int:
	var days := 9999
	for raw_obj: Variant in (def.get("objectives", []) as Array):
		var species := str((raw_obj as Dictionary).get("species_id", ""))
		if species != "":
			days = mini(days, species_season_days(species))
	return days


func species_season_days(species_id: String) -> int:
	var s := sim()
	var seasons: Array = s.species_db.get_by_id(species_id).get("seasons", SimCalendar.SEASONS) as Array
	if seasons.size() >= SimCalendar.SEASONS.size():
		return 9999
	var index := s.calendar.season_index
	if not seasons.has(SimCalendar.SEASONS[index]):
		return 0
	var days := SimCalendar.DAYS_PER_SEASON - s.calendar.day_of_season + 1
	while seasons.has(SimCalendar.SEASONS[(index + 1) % SimCalendar.SEASONS.size()]):
		days += SimCalendar.DAYS_PER_SEASON
		index += 1
	return days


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


## For the quest card while the story waits for a date, the sea or savings: how long
## it takes, and something to do until then (#298).
func waiting_lines() -> Array[String]:
	var out: Array[String] = []
	var s := sim()
	if _story_over():
		return out
	var kinds: Array = (get_focused_quest().get("objectives", []) as Array).filter(func(o: Dictionary) -> bool: return not bool(o["done"])).map(func(o: Dictionary) -> String: return str(o["kind"]))
	var for_date := "festival_place" in kinds or s.story.is_vote_due()
	if not for_date and not "keep_stock" in kinds and not "reach_tier" in kinds:
		return out
	if for_date:
		var next := SimAgenda.next_festival(s)
		if not next.is_empty():
			var days := int(next["in_days"])
			out.append(Loc.f("%s is today!", str(next["title"])) if days == 0 else (Loc.f("%s is tomorrow.", str(next["title"])) if days == 1 else Loc.f("%s in %d days.", [str(next["title"]), days])))
	for npc: Dictionary in s.town.get_npcs(false):
		if s.talk.mark_of(str(npc["id"])) == "ask":
			out.append(Loc.f("Meanwhile: %s has something to ask you.", str(npc["short_name"])))
			return out
	var goal := s.ambitions.get_current()
	if not goal.is_empty() and int(goal["reached"]) < 3:
		out.append("Meanwhile: work on your season goal.")
	elif not board_offers.is_empty():
		out.append("Meanwhile: look at the Notice Board in Town.")
	return out


## In how many days a story step wants a contest called, -1 when none does.
func contest_wanted_in() -> int:
	for qid in _active_ids():
		var def := _quest_def_ref(qid)
		if def.has("call_festival_days"):
			return int(def["call_festival_days"])
	return -1


# --- Asked in person (#305, #306) ---

## The next personal story somebody has for you: hearts high enough, the one
## before it finished on another day, and nothing in it out of reach.
func next_heart_quest(npc_id: String) -> String:
	if _story_over():
		return ""
	var s := sim()
	for need: int in HEART_STEPS:
		var qid := "heart_%s_%d" % [npc_id, need]
		var def := _quest_def_ref(qid)
		if def.is_empty() or s.town.get_hearts_int(npc_id) < need or not is_chapter_open(def):
			return ""
		match get_quest_state(qid):
			"locked":
				var reachable := (def["objectives"] as Array).all(func(o: Dictionary) -> bool: return is_objective_reachable(o))
				return qid if reachable else ""
			"completed":
				if int((quest_states[qid] as Dictionary).get("completed_day", 0)) >= s.calendar.total_days:
					return ""
			_:
				return ""
	return ""


## The offer on the Notice Board that comes from this person, or {}.
func board_offer_of(npc_id: String) -> Dictionary:
	for offer in board_offers:
		if str(offer.get("giver", "")) == npc_id:
			return offer
	return {}


## The scene somebody is waiting to play with you, "" when there is none.
func awaited_scene(npc_id: String) -> String:
	for qid in _active_ids():
		var def := _quest_def_ref(qid)
		if not str(def.get("type", "")) in ["story", "heart"]:
			continue
		var progress: Dictionary = (quest_states[qid] as Dictionary)["progress"]
		for obj: Dictionary in def["objectives"] as Array:
			var scene := str(obj.get("scene", obj.get("dialogue_id", "")))
			if scene != "" and str(obj["kind"]) in ["talk", "answer"] and str(obj["npc_id"]) == npc_id and float(progress.get(obj["id"], 0.0)) < 1.0 \
					and (not bool(obj.get("last", false)) or _is_ready_for_last(qid)):
				return scene
	return ""


## Everything but the closing talk is done.
func _is_ready_for_last(quest_id: String) -> bool:
	for obj: Dictionary in get_quest_view(quest_id)["objectives"] as Array:
		if not bool(obj.get("last", false)) and not bool(obj["done"]):
			return false
	return true


## Things that lie in the world for a quest: {id, at, prop, thing}.
func open_finds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for qid in _active_ids():
		var progress: Dictionary = (quest_states[qid] as Dictionary)["progress"]
		for obj: Dictionary in _quest_def_ref(qid).get("objectives", []) as Array:
			if str(obj.get("kind", "")) == "find" and float(progress.get(obj["id"], 0.0)) < 1.0:
				out.append({"id": find_id(qid, str(obj["id"])), "at": obj["at"], "prop": str(obj["prop"]), "thing": str(obj["thing"])})
	return out


static func find_id(quest_id: String, obj_id: String) -> String:
	return "find:%s:%s" % [quest_id, obj_id]


## The player picked something up. False when nobody was looking for it.
func on_find(id: String) -> bool:
	var qid := id.get_slice(":", 1)
	if not is_quest_active(qid) or not open_finds().any(func(f: Dictionary) -> bool: return f["id"] == id):
		return false
	_add_progress(qid, id.get_slice(":", 2), 1.0)
	_emit_and_check(qid)
	return true


## A request from this person that what lies in the Cold Store would finish:
## {quest_id, label, species_id, qty}, or {}.
func hand_over_for(npc_id: String) -> Dictionary:
	var s := sim()
	for qid in _active_ids():
		var def := _quest_def_ref(qid)
		if str(def.get("type", "")) != "request" or str(def.get("giver", "")) != npc_id:
			continue
		for obj: Dictionary in get_quest_view(qid)["objectives"] as Array:
			var species := str(obj.get("species_id", ""))
			if str(obj["kind"]) != "deliver" or bool(obj["done"]) or species == "" or str(obj.get("buyer_id", "")) != "" \
					or bool(obj.get("is_smoked", false)) or str(obj.get("metric", "count")) != "count":
				continue
			var need := ceili(float(obj["target"]) - float(obj["current"]))
			var have := 0
			for crate in _crates_for(obj):
				have += int(crate["qty"])
			if have >= need:
				return {"quest_id": qid, "species_id": species, "qty": need, "species_name": str(s.species_db.get_by_id(species).get("name", species))}
	return {}


## Fresh crates that count for a delivery, the oldest and plainest first.
func _crates_for(obj: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for crate in sim().home.inventory.cold_store:
		if str(crate.get("species_id", "")) == str(obj["species_id"]) \
				and int(GRADE_RANK.get(str(crate.get("grade", "D")), 0)) >= int(GRADE_RANK.get(str(obj.get("min_grade", "D")), 1)):
			out.append(crate)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(GRADE_RANK.get(str(a["grade"]), 0)) < int(GRADE_RANK.get(str(b["grade"]), 0)))
	return out


## Gives a person the fish they asked for. They pay what the best buyer would.
func hand_over(npc_id: String) -> bool:
	var s := sim()
	var deal := hand_over_for(npc_id)
	if deal.is_empty():
		return false
	var left := int(deal["qty"])
	var qid := str(deal["quest_id"])
	for obj: Dictionary in _quest_def_ref(qid)["objectives"] as Array:
		if str(obj.get("species_id", "")) != str(deal["species_id"]):
			continue
		for crate in _crates_for(obj):
			if left <= 0:
				break
			var qty := mini(left, int(crate["qty"]))
			left -= qty
			var weight := float(crate.get("weight_kg", 0.0)) * float(qty) / float(crate["qty"])
			var best := s.market.best_buyer(int(crate["id"]))
			var net := float(s.market.quote_part(crate, str(best["buyer_id"]), qty).get("net", 0.0)) if best.has("buyer_id") else 0.0
			s.home.inventory.take_fish(int(crate["id"]), qty)
			s.company.add_money(net)
			s.book("sales", net)
			s.book("sold", float(qty))
			on_sale({"buyer_id": "", "species_id": deal["species_id"], "qty": qty, "grade": str(crate["grade"]), "is_smoked": false, "net": net, "weight_kg": weight})
		break
	s.upgrades_changed.emit()
	return true


# --- Buyer Contracts (M13 #71) ---

func get_available_contracts() -> Array[Dictionary]:
	var active_ids := {}
	for c: Dictionary in active_contracts:
		active_ids[str(c.get("id", ""))] = true
	var out: Array[Dictionary] = []
	for c: Dictionary in contract_catalog:
		var cid := str(c.get("id", ""))
		if active_ids.has(cid) or not is_chapter_open(c):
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
	var blocked := contract_block_reason(contract_id)
	if blocked != "":
		return {"ok": false, "reason": blocked}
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


## What one delivery pays, with the Contract Book perks of the angler and the clerks.
func contract_payout(def: Dictionary) -> float:
	var bonus := 0.0
	var s := sim()
	if s != null:
		bonus = float(s.angler.effects().get("contract_pay", 0.0)) + float(s.home.crew.harbor_perk_effects().get("contract_pay", 0.0))
	var by := s.difficulty.factor("sale_price") if s != null else 1.0
	return snappedf(float(def.get("payout_per_cycle", 0.0)) * (1.0 + bonus) * by, 1.0)


## Why a contract cannot be signed yet, "" when it can. A contract the harbor
## could not deliver on would only cost reputation.
func contract_block_reason(contract_id: String) -> String:
	var def: Dictionary = contract_by_id.get(contract_id, {}) as Dictionary
	if not is_chapter_open(def):
		return "Opens later in the story."
	var s := sim()
	var buyer_lock := s.market.buyer_lock_reason(str(def.get("buyer_id", "")))
	if buyer_lock != "":
		return buyer_lock
	if bool(def.get("is_smoked", false)) and not s.home.layout.smoker_unlocked:
		return "Build the Smoker first."
	var species := str(def.get("species_id", ""))
	if species == "":
		return ""
	if not is_objective_reachable({"species_id": species}):
		return Loc.f("Your boats cannot reach any %s yet.", str(def.get("species_name", species)).to_lower())
	if species_season_days(species) < int(def.get("interval_days", 7)):
		return Loc.f("%s is out of season.", str(def.get("species_name", species)))
	return ""


func _active_contract(contract_id: String) -> Dictionary:
	for c in active_contracts:
		if str(c.get("id", "")) == contract_id:
			return c
	return {}


## A contract in the shape of a quest view. Its objective is the current cycle.
func get_contract_view(c: Dictionary) -> Dictionary:
	var s := sim()
	var today := s.calendar.total_days if s != null else 0
	var signed := c.has("due_day")
	var need := maxi(1, int(c.get("qty_per_cycle", 1)))
	var have := mini(int(c.get("delivered", 0)), need)
	var fish := str(c.get("species_name", "fish")).to_lower()
	return {
		"id": str(c.get("id", "")),
		"type": "contract",
		"chapter": str(c.get("chapter", "")),
		"order": 999,
		"title": str(c.get("title", "Contract")),
		"giver": str(c.get("buyer_name", "")),
		"description": str(c.get("description", "")),
		"tip": str(c.get("tip", "")),
		"state": "active",
		"objectives": [{
			"id": "delivery",
			"kind": "deliver",
			"label": Loc.f("Sell %d %s to %s", [need, fish, str(c.get("buyer_name", ""))]),
			"buyer_id": str(c.get("buyer_id", "")),
			"species_id": str(c.get("species_id", "")),
			"is_smoked": bool(c.get("is_smoked", false)),
			"count_qty": true,
			"current": float(have),
			"target": float(need),
			"done": have >= need,
		}] as Array[Dictionary],
		"rewards": {"money": contract_payout(c), "reputation": float(c.get("rep_reward", 0.0))},
		"deadline_day": int(c.get("due_day", 0)),
		"days_left": maxi(0, int(c["due_day"]) - today) if signed else -1,
		"accepted_day": int(c.get("signed_day", 0)),
		"interval_days": int(c.get("interval_days", 7)),
		"cycle": int(c.get("cycles_done", 0)) + 1,
		"cycles_total": int(c.get("cycles_total", 1)),
		"breach_rep_penalty": float(c.get("breach_rep_penalty", 0.2)),
	}


## Deliveries accepted quests and contracts still want from one buyer, so a big
## sale can leave those crates alone: {title, buyer_id, species_id, is_smoked,
## min_grade, left, by_qty}.
func get_delivery_needs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var views := get_quests_by_type("", "active")
	for c in active_contracts:
		views.append(get_contract_view(c))
	for view in views:
		for obj: Dictionary in (view["objectives"] as Array):
			if str(obj.get("kind", "")) != "deliver" or str(obj.get("buyer_id", "")) == "" or bool(obj["done"]):
				continue
			out.append({
				"title": str(view["title"]),
				"buyer_id": str(obj["buyer_id"]),
				"species_id": str(obj.get("species_id", "")),
				"min_grade": str(obj.get("min_grade", "")),
				"smoked_only": bool(obj.get("is_smoked", false)),
				"fresh_only": str(view["type"]) != "contract" and obj.has("is_smoked") and not bool(obj["is_smoked"]),
				"left": float(obj["target"]) - float(obj["current"]),
				# Requests without a species count sales; everything else counts fish.
				"by_qty": str(obj.get("species_id", "")) != "" or bool(obj.get("count_qty", false)),
				"by_weight": str(obj.get("metric", "count")) == "weight_kg",
			})
	return out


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
			var payout := contract_payout(c)
			var rep := float(c.get("rep_reward", 0.0))
			if s != null:
				s.company.add_money(payout)
				s.company.add_reputation(rep * 0.5)
			if cycles_done >= cycles_total:
				contracts_completed += 1
				var cid := str(c.get("id", ""))
				finished_contracts[cid] = int(finished_contracts.get(cid, 0)) + 1
				if s != null:
					s.company.add_reputation(rep)
					var view := get_contract_view(c)
					view["state"] = "completed"
					var no_unlocks: Array[String] = []
					s.quest_completed.emit(view, {
						"money": payout, "reputation": rep * 1.5, "know_how": 0, "hearts": {},
						"next_quest_title": "", "unlocks": no_unlocks,
					})
			else:
				c["cycles_done"] = cycles_done
				c["delivered"] = 0
				c["due_day"] = today + int(c.get("interval_days", 7))
				remaining.append(c)
		else:
			contracts_breached += 1
			var penalty := float(c.get("breach_rep_penalty", 0.2))
			var reason := Loc.f("Missed %s delivery (%d/%d delivered).", [str(c.get("title", "contract")), have, need])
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
	if on_hold:
		return
	var s := sim()
	if s.ambitions != null:
		s.ambitions.check()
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

	# Expire active quests past their deadline and see whether any active quest
	# tracks fish stock so we avoid scanning all grounds when none do.
	var need_all_grounds := false
	var stock_grounds: Dictionary = {}
	for qid in _active_ids():
		var st: Dictionary = quest_states[qid] as Dictionary
		var dl := int(st.get("deadline_day", 0))
		if dl > 0 and today > dl:
			st["state"] = "expired"
			var title := str(_quest_def_ref(qid).get("title", qid))
			var reason := Loc.f("Deadline expired on day %d.", dl)
			expired_log.append({"title": title, "reason": reason, "day": today})
			s.quest_failed.emit(get_quest_view(qid), reason)
			continue
		if s.ecology != null:
			for raw_obj: Variant in (_quest_def_ref(qid).get("objectives", []) as Array):
				if typeof(raw_obj) != TYPE_DICTIONARY:
					continue
				var obj: Dictionary = raw_obj as Dictionary
				if str(obj.get("kind", "")) == "keep_stock":
					var ogid := str(obj.get("ground_id", ""))
					if ogid == "":
						need_all_grounds = true
					else:
						stock_grounds[ogid] = true

	# Re-evaluate keep_stock objectives daily so ecology recovery completes quests cleanly.
	if s.ecology != null and (need_all_grounds or not stock_grounds.is_empty()):
		for g: Dictionary in s.home.fleet.grounds:
			var gid := str(g.get("id", ""))
			if gid != "" and (need_all_grounds or stock_grounds.has(gid)):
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
		"focused_id": focused_id,
		"board_offers": board_offers.duplicate(true),
		"board_last_refresh_day": board_last_refresh_day,
		"expired_log": expired_log.duplicate(true),
		"active_contracts": active_contracts.duplicate(true),
		"contracts_completed": contracts_completed,
		"contracts_breached": contracts_breached,
		"finished_contracts": finished_contracts.duplicate(),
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
	focused_id = str(data.get("focused_id", ""))
	# Saves from before M20 held up to three pins: a pinned story quest means
	# following the story, otherwise the first pin becomes the focus.
	var pins: Array = data.get("pinned_ids", []) as Array
	if not pins.is_empty() and not pins.any(func(p: Variant) -> bool: return str(get_quest_def(str(p)).get("type", "")) == "story"):
		focused_id = str(pins[0])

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
	finished_contracts = SimModule.copy_dict(data.get("finished_contracts", {}))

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

class_name SimStory
extends SimModule
## Main story: chapters Prologue–Finale, flags, dialogue database & effect runner,
## cutscenes, legends catalog, buyout offers, council vote, 3 endings, endless mode
## and New Game+ (PLAN §4, §9.3, §15.1, M15 #83–#88).

const DIALOGUE_FILES: Array[String] = [
	"res://data/dialogue/prologue.json",
	"res://data/dialogue/chapter_1.json",
	"res://data/dialogue/chapter_2.json",
	"res://data/dialogue/chapter_3.json",
	"res://data/dialogue/chapter_4.json",
	"res://data/dialogue/finale.json",
	"res://data/dialogue/branches.json",
	"res://data/dialogue/hearts.json",
]
const CUTSCENES_PATH := "res://data/cutscenes.json"
const LEGENDS_PATH := "res://data/legends.json"
const DEFAULT_BUYOUT_AMOUNT: float = 12000.0
## The talk in which Calder Voss first names his price.
const OFFER_DIALOGUE := "s7_the_offer"
const COUNCIL_FLAG := "council_called"
const FINALE_QUEST := "fin_01_prepare_vote"
## Step of the first-day guide (HarborGuide); -1 or missing means it is over.
const TUTORIAL_FLAG := "tutorial_step"

## Legacy / highest completed chapter ("" keeps M11 freeplay tests unlocked;
## "prologue" blocks Dock; "ch1" / "ch2" / "ch4" unlock higher tiers).
var chapter: String = ""
## Currently playing chapter label ("prologue", "ch1_active", "ch2_active", ...).
var active_chapter: String = ""
var completed_chapters: Dictionary = {}
var flags: Dictionary = {}
var seen_cutscenes: Dictionary = {}
var seen_dialogues: Dictionary = {}
var buyout_accepted: bool = false
var buyout_amount: float = DEFAULT_BUYOUT_AMOUNT
var ending_reached: String = "" # "" | "A" | "B" | "C"
var endless_mode: bool = false
var ng_plus_count: int = 0
var last_ending_result: Dictionary = {}
## Set while a finished quest opens the next chapter; the quest engine autosaves
## once everything is in place.
var hold_autosave: bool = false

## Loaded JSON catalogs (read-only runtime data).
var dialogues: Dictionary = {}
var cutscenes: Dictionary = {}
var legends: Array[Dictionary] = []
var legends_by_id: Dictionary = {}


func module_id() -> String:
	return "story"


func load_data() -> void:
	dialogues.clear()
	for path in DIALOGUE_FILES:
		if not FileAccess.file_exists(path):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) != TYPE_DICTIONARY:
			push_error("SimStory: invalid JSON in %s" % path)
			continue
		var map: Variant = (parsed as Dictionary).get("dialogues", {})
		if typeof(map) == TYPE_DICTIONARY:
			for key: Variant in (map as Dictionary):
				dialogues[str(key)] = ((map as Dictionary)[key] as Dictionary).duplicate(true)

	cutscenes.clear()
	if FileAccess.file_exists(CUTSCENES_PATH):
		var parsed_cs: Variant = JSON.parse_string(FileAccess.get_file_as_string(CUTSCENES_PATH))
		if typeof(parsed_cs) == TYPE_DICTIONARY:
			var arr: Variant = (parsed_cs as Dictionary).get("cutscenes", [])
			if typeof(arr) == TYPE_ARRAY:
				for item: Variant in (arr as Array):
					if typeof(item) == TYPE_DICTIONARY:
						var entry: Dictionary = (item as Dictionary).duplicate(true)
						var cid := str(entry.get("id", ""))
						if cid != "":
							cutscenes[cid] = entry

	legends.clear()
	legends_by_id.clear()
	if FileAccess.file_exists(LEGENDS_PATH):
		var parsed_lg: Variant = JSON.parse_string(FileAccess.get_file_as_string(LEGENDS_PATH))
		if typeof(parsed_lg) == TYPE_DICTIONARY:
			var raw_lg: Variant = (parsed_lg as Dictionary).get("legends", [])
			if typeof(raw_lg) == TYPE_ARRAY:
				for item: Variant in (raw_lg as Array):
					if typeof(item) == TYPE_DICTIONARY:
						var entry: Dictionary = (item as Dictionary).duplicate(true)
						var lid := str(entry.get("id", ""))
						if lid != "":
							legends.append(entry)
							legends_by_id[lid] = entry


## False only in a new harbor that was saved before its first scene.
func has_begun() -> bool:
	return chapter != "" or active_chapter != "" or not flags.is_empty()


## Starts a brand-new story run in the Prologue (S1 ferry arrival + S2 shack).
func begin_new_game(play_intro_cutscene: bool = true) -> void:
	var s := sim()
	active_chapter = "prologue"
	chapter = "prologue"
	set_flag(TUTORIAL_FLAG, 0) # Gunnar walks a new harbor through day one
	if s != null:
		if s.quests != null:
			s.quests.activate_quest("pro_01_catch_three")
			s.quests.reset_board()
		s.chapter_changed.emit(chapter)
		if play_intro_cutscene:
			s.cutscene_requested.emit("s1_ferry_arrival")


## Enters a chapter and writes the autosave slot (PLAN.md v4 section 15.4).
func start_chapter(chapter_id: String) -> void:
	active_chapter = chapter_id
	if chapter_id == "ch1_active":
		if chapter == "":
			chapter = "prologue"
	elif chapter_id == "ch2_active":
		if not is_chapter_completed("ch1"):
			chapter = "ch1"
	elif chapter_id == "ch3_active":
		# Scripted Northgate trawler crash on Outer Shelf when Ch3 starts (M15 #84).
		var s_ch3 := sim()
		if s_ch3 != null and not has_flag("ch3_northgate_crash_applied"):
			set_flag("ch3_northgate_crash_applied", true)
			if s_ch3.ecology != null:
				s_ch3.ecology.apply_scripted_depletion("outer_shelf", 45.0)
			request_cutscene("s9_empty_nets")
	elif chapter_id == "ch4_active":
		# Ensure Northern Banks unlocks entering Ch4.
		var s_ch4 := sim()
		if s_ch4 != null and s_ch4.fleet != null:
			s_ch4.fleet.unlock_ground("northern_banks")
	elif chapter_id == "finale_active":
		var s_fin := sim()
		if s_fin != null and s_fin.fleet != null:
			s_fin.fleet.unlock_ground("the_deep")
	else:
		chapter = chapter_id
	var s := sim()
	if s != null:
		s.chapter_changed.emit(chapter)
		_autosave_chapter()


## Marks a chapter finished. Completing "ch1"/"ch2"/"ch4" advances `chapter` so tiers unlock.
func complete_chapter(chapter_id: String) -> void:
	if chapter_id == "":
		return
	completed_chapters[chapter_id] = true
	if chapter_id in ["ch1", "ch2", "ch3", "ch4", "finale"]:
		chapter = chapter_id
	elif chapter_id == "prologue" and chapter == "":
		chapter = "prologue"
	var s := sim()
	if s != null:
		s.chapter_changed.emit(chapter)
		s.upgrades_changed.emit()
		_autosave_chapter()


func _autosave_chapter() -> void:
	if not hold_autosave:
		sim().autosave("chapter_start")


func is_chapter_completed(chapter_id: String) -> bool:
	return bool(completed_chapters.get(chapter_id, false))


# --- Flags ---

func set_flag(flag: String, value: Variant = true) -> void:
	if flag == "":
		return
	flags[flag] = value
	var s := sim()
	if s != null:
		s.story_flag_set.emit(flag, value)
		if s.quests != null and value is bool and value:
			s.quests.on_flag(flag)


func get_flag(flag: String, default_value: Variant = null) -> Variant:
	return flags.get(flag, default_value)


func has_flag(flag: String) -> bool:
	return bool(flags.get(flag, false))


# --- Legends Catalog (PLAN §9.3, M15 #86) ---

func get_legends() -> Array[Dictionary]:
	return SimModule.copy_dict_array(legends)


func get_legend(legend_id: String) -> Dictionary:
	if not legends_by_id.has(legend_id):
		return {}
	return (legends_by_id[legend_id] as Dictionary).duplicate(true)


## Returns matching legend entry for the fishing session config, or {}.
func matching_legend_for(config: Dictionary) -> Dictionary:
	var forced_id := str(config.get("debug_legend_id", ""))
	if forced_id != "" and legends_by_id.has(forced_id):
		return get_legend(forced_id)
	var ground_id := str(config.get("ground", ""))
	var season := str(config.get("season", ""))
	var weather_tag := str(config.get("weather", "clear")).to_lower()
	var is_night := bool(config.get("night", false))
	var tod := str(config.get("time_of_day", "night" if is_night else "day")).to_lower()
	var s := sim()
	var lighthouse_open := (s != null and s.town != null and s.town.is_open("lighthouse")) or bool(config.get("lighthouse_open", false))
	var yr := s.calendar.year if s != null else int(config.get("year", 1))
	var rep := s.company.reputation if s != null else float(config.get("reputation", 0.0))

	for leg: Dictionary in legends:
		var lid := str(leg.get("id", ""))
		# Skip already caught legends unless debug-forced.
		if s != null and s.home.inventory != null and int(s.home.inventory.journal_entry(lid).get("caught", 0)) > 0:
			continue
		var grounds: Array = leg.get("grounds", []) as Array
		if not grounds.is_empty() and not grounds.has(ground_id):
			continue
		var seasons: Array = leg.get("seasons", []) as Array
		if not seasons.is_empty() and not seasons.has(season):
			continue
		var req_weather: Array = leg.get("weather", []) as Array
		if not req_weather.is_empty() and not req_weather.has(weather_tag):
			continue
		var req_tod := str(leg.get("time_of_day", "any"))
		if req_tod == "night" and not is_night and tod != "night":
			continue
		if req_tod == "dawn" and tod != "dawn":
			continue
		if bool(leg.get("requires_lighthouse", false)) and not lighthouse_open:
			continue
		if yr < int(leg.get("min_year", 1)):
			continue
		if bool(leg.get("requires_finale", false)) and not is_finale_open():
			continue
		if rep < float(leg.get("min_reputation", 0.0)):
			continue
		return leg.duplicate(true)
	return {}


# --- Dialogues & Cutscenes ---

func get_dialogue(dialogue_id: String) -> Dictionary:
	if not dialogues.has(dialogue_id):
		return {}
	return (dialogues[dialogue_id] as Dictionary).duplicate(true)


func get_cutscene(cutscene_id: String) -> Dictionary:
	if not cutscenes.has(cutscene_id):
		return {}
	return (cutscenes[cutscene_id] as Dictionary).duplicate(true)


func request_dialogue(dialogue_id: String) -> bool:
	if not dialogues.has(dialogue_id):
		return false
	var s := sim()
	if s != null:
		s.dialogue_requested.emit(dialogue_id)
	return true


## Plays a dialogue made up on the spot, such as small talk.
func play_lines(dialogue_id: String, dialogue: Dictionary) -> bool:
	dialogues[dialogue_id] = dialogue
	return request_dialogue(dialogue_id)


func request_cutscene(cutscene_id: String) -> bool:
	if not cutscenes.has(cutscene_id):
		return false
	var s := sim()
	if s != null:
		s.cutscene_requested.emit(cutscene_id)
	return true


func mark_dialogue_seen(dialogue_id: String) -> void:
	if dialogue_id != "" and not dialogue_id.begins_with("_"): # small talk is never the same twice
		seen_dialogues[dialogue_id] = true


func has_seen_dialogue(dialogue_id: String) -> bool:
	return bool(seen_dialogues.get(dialogue_id, false))


func mark_cutscene_seen(cutscene_id: String) -> void:
	if cutscene_id != "":
		seen_cutscenes[cutscene_id] = true


func has_seen_cutscene(cutscene_id: String) -> bool:
	return bool(seen_cutscenes.get(cutscene_id, false))


## Records a talk event with an NPC, advancing any matching `talk` quest objectives.
func record_talk(npc_id: String, dialogue_id: String = "") -> void:
	var s := sim()
	if s == null:
		return
	if s.town != null:
		s.town.record_talk(npc_id)
	if dialogue_id != "":
		mark_dialogue_seen(dialogue_id)
	if s.quests != null:
		s.quests.on_talk(npc_id, dialogue_id)


## Executes dialogue line/choice effects including M15 buyout, ecology & branch hooks.
func apply_effects(effects: Array) -> Array[String]:
	var notes: Array[String] = []
	var s := sim()
	if s == null:
		return notes
	for raw: Variant in effects:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var eff: Dictionary = raw as Dictionary
		var kind := str(eff.get("type", ""))
		match kind:
			"give_quest":
				var qid := str(eff.get("quest_id", ""))
				if s.quests != null and qid != "" and s.quests.activate_quest(qid):
					notes.append("New quest")
			"set_flag":
				set_flag(str(eff.get("flag", "")), eff.get("value", true))
			"change_hearts":
				var nid := str(eff.get("npc_id", ""))
				var delta := float(eff.get("delta", 0.0))
				if s.town != null and nid != "" and not is_zero_approx(delta):
					s.town.add_hearts(nid, delta)
					notes.append(Loc.f("%s%.2f hearts", ["+" if delta >= 0.0 else "", delta]))
			"talk_hearts":
				# Everyday chats: a small gain, once a day per person.
				if s.town != null:
					var gain := s.town.gain_talk_hearts(str(eff.get("npc_id", "")))
					if gain > 0.0:
						notes.append(Loc.f("+%.2f hearts", gain))
			"gift":
				if s.town != null:
					var given := s.town.gift_fish(str(eff.get("npc_id", "")), int(eff.get("crate_id", -1)))
					if bool(given["ok"]):
						notes.append(Loc.f("+%.2f hearts", float(given["delta"])))
			"accept_quest":
				if bool(s.quests.accept_side_quest(str(eff.get("quest_id", ""))).get("ok", false)):
					notes.append("New quest")
			"lure":
				var lure_id := str(eff.get("lure_id", ""))
				s.tackle.add_lure(lure_id, int(eff.get("amount", 1)))
				notes.append(Loc.f("%s x%d", [Loc.t(str(s.tackle.lure_data(lure_id).get("name", lure_id))), int(eff.get("amount", 1))]))
			"float_lantern":
				s.festivals.float_lantern(int(eff.get("choice", 0)))
			"hear_lantern":
				s.festivals.hear(str(eff.get("npc_id", "")))
			"visitor_done":
				s.today.visitor_done()
			"ask_later":
				s.talk.ask_later(str(eff.get("npc_id", "")))
			"hand_over":
				s.quests.hand_over(str(eff.get("npc_id", "")))
			"crew_talk":
				var note := s.talk.do_with_crew(str(eff.get("staff_id", "")), str(eff.get("action", "")))
				if note != "":
					notes.append(note)
			"money":
				var amt := float(eff.get("amount", 0.0))
				if not is_zero_approx(amt):
					s.company.add_money(amt)
					notes.append(("+" if amt >= 0.0 else "") + Money.text(amt))
			"reputation":
				var rep := float(eff.get("amount", 0.0))
				if not is_zero_approx(rep):
					s.company.add_reputation(rep)
					notes.append(Loc.f("%s%.2f rep", ["+" if rep >= 0.0 else "", rep]))
			"know_how":
				var kh := int(eff.get("amount", 0))
				if kh != 0:
					s.company.know_how += kh
					notes.append(Loc.f("%s%d KH", ["+" if kh >= 0 else "", kh]))
			"open_project":
				var pid := str(eff.get("project_id", ""))
				if s.town != null and pid != "":
					s.town.set_project_open(pid, true)
			"start_chapter":
				start_chapter(str(eff.get("chapter_id", "")))
			"complete_chapter":
				complete_chapter(str(eff.get("chapter_id", "")))
			"play_cutscene":
				request_cutscene(str(eff.get("cutscene_id", "")))
			"play_dialogue":
				request_dialogue(str(eff.get("dialogue_id", "")))
			"request_buyout":
				request_buyout_offer(float(eff.get("amount", DEFAULT_BUYOUT_AMOUNT)))
			"deplete_ground":
				var gid := str(eff.get("ground_id", "outer_shelf"))
				var dep := float(eff.get("amount", 15.0))
				if s.ecology != null:
					s.ecology.apply_scripted_depletion(gid, dep)
					notes.append(Loc.f("Stock -%d%%", int(round(dep))))
			"restore_stock":
				var rgid := str(eff.get("ground_id", "outer_shelf"))
				var boost := float(eff.get("amount", 15.0))
				if s.ecology != null:
					s.ecology.apply_scripted_depletion(rgid, -boost)
					notes.append(Loc.f("Stock +%d%%", int(round(boost))))
			"unlock_branch":
				var bid := str(eff.get("branch_id", ""))
				if s.branches != null and bid != "":
					s.branches.unlock_branch(bid)
					notes.append("Branch route opened")
			"unlock_ground":
				var ugid := str(eff.get("ground_id", ""))
				if s.home.fleet != null and ugid != "":
					s.home.fleet.unlock_ground(ugid)
	return notes


# --- Buyout, Council Vote & Three Endings (PLAN §4.4, M15 #87) ---

func request_buyout_offer(amount: float = DEFAULT_BUYOUT_AMOUNT) -> void:
	buyout_amount = maxf(1000.0, amount)
	var s := sim()
	if s != null:
		s.buyout_offer_requested.emit(buyout_amount)


func refuse_buyout() -> void:
	set_flag("buyout_refused", true)
	var s := sim()
	if s != null:
		s.upgrades_changed.emit()


## Accepts Northgate's buyout, pays the buyout cash and ends the story with Ending C.
func accept_buyout(amount: float = -1.0) -> Dictionary:
	var payout := buyout_amount if amount < 0.0 else amount
	buyout_accepted = true
	buyout_amount = payout
	set_flag("buyout_accepted", true)
	var s := sim()
	if s != null:
		s.company.add_money(payout)
		complete_chapter("finale")
	var result := evaluate_ending()
	ending_reached = "C"
	result["ending_id"] = "C"
	last_ending_result = result.duplicate(true)
	if s != null:
		s.quests.close_for_ending()
		s.ending_triggered.emit(result)
		s.upgrades_changed.emit()
	return result


## Evaluates PLAN §4.4 thresholds, including The Harbor King swing vote bonus.
func evaluate_ending() -> Dictionary:
	var meters := get_ending_meters()
	var rep := float(meters["reputation"])
	var restored := int(meters["restoration"])
	var sea_health := float(meters["sea_health"])
	var s := sim()
	var king_caught := s != null and s.home.inventory != null and int(s.home.inventory.journal_entry("harbor_king").get("caught", 0)) > 0

	var eff_rep := rep
	var eff_restored := restored
	var eff_health := sea_health
	var swing_applied := false

	if not buyout_accepted and king_caught:
		var meets_a := rep >= 4.0 and restored >= 8 and sea_health >= 60.0
		if not meets_a:
			eff_rep = minf(5.0, rep + 0.35)
			eff_restored = mini(int(meters["restoration_max"]), restored + 1)
			eff_health = minf(100.0, sea_health + 8.0)
			if eff_rep >= 4.0 and eff_restored >= 8 and eff_health >= 60.0:
				swing_applied = true
			elif eff_rep >= 2.5 and eff_restored >= 5 and (rep < 2.5 or restored < 5):
				swing_applied = true

	var ending_id := "C"
	var title := "Northgate Bay"
	var subtitle := "The council has voted"
	var epilogue := "Steel trawlers fill the bay, keeping the island busy at a quiet cost. You keep Aunt Solveig's shack and fish from the pier at sunset."
	var votes_for := 2
	var votes_against := 5

	if buyout_accepted:
		ending_id = "C"
		title = "Northgate Bay"
		subtitle = "The bay is sold"
		epilogue = "You signed Northgate's offer and closed the ledger. Trawlers now anchor past the breakwater while you cast in peace from Aunt Solveig's old pier."
		votes_for = 0
		votes_against = 7
	elif eff_rep >= 4.0 and eff_restored >= 8 and eff_health >= 60.0:
		ending_id = "A"
		title = "The Lantern Harbor"
		epilogue = "The council grants Skarra Bay to the Lyngvik Harbor Cooperative you lead. Old fleet families return, the lighthouse sweeps a thriving sea, and children fill the aquarium."
		votes_for = 7 if not swing_applied else 5
		votes_against = 0 if not swing_applied else 2
	elif eff_rep >= 2.5 and eff_restored >= 5:
		ending_id = "B"
		title = "Our Little Cove"
		epilogue = "Lyngvik keeps the sheltered cove while Northgate keeps the outer waters. Pella's café glows, boats still land fresh catch, and the harbor stays warm and alive."
		votes_for = 4
		votes_against = 3

	return {
		"ending_id": ending_id,
		"title": title,
		"subtitle": subtitle,
		"epilogue": epilogue,
		"buyout_accepted": buyout_accepted,
		"reputation": rep,
		"restoration": restored,
		"restoration_max": int(meters["restoration_max"]),
		"sea_health": sea_health,
		"harbor_king_caught": king_caught,
		"swing_applied": swing_applied,
		"votes_for": votes_for,
		"votes_against": votes_against,
		"epilogue_cutscene": "s12_epilogue_%s" % ending_id.to_lower(),
		"offers_ng_plus": ending_id == "C",
	}


## The Finale opens with its first quest, in whatever year the player gets there.
func is_finale_open() -> bool:
	var s := sim()
	return s != null and s.quests != null and (is_over() or s.quests.get_quest_state(FINALE_QUEST) in ["active", "completed"])


## The story has had its ending, whichever one. Play goes on without quests.
func is_over() -> bool:
	return ending_reached != ""


## Calder Voss has laid his offer on the table and it still stands.
func is_buyout_open() -> bool:
	return not is_over() and not buyout_accepted and (has_seen_dialogue(OFFER_DIALOGUE) or has_flag("buyout_refused_1") or has_flag("buyout_refused"))


## A talk that carries the story or somebody's own, not everyday words.
static func is_story_talk(dialogue_id: String) -> bool:
	for start: String in ["c1_", "c2_", "c3_", "c4_", "ch3_", "f_", "p_", "heart_"]:
		if dialogue_id.begins_with(start):
			return true
	return false


## The player told the mayor to call the council, and it has not met yet.
func is_vote_due() -> bool:
	return is_finale_open() and has_flag(COUNCIL_FLAG) and ending_reached == "" and not buyout_accepted


## The torn logbook pages the player has read, in order: [{page, text: Array[String]}].
func read_pages() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in dialogues:
		if not has_seen_dialogue(id):
			continue
		var texts: Array[String] = []
		var number := 0
		for line: Dictionary in (dialogues[id] as Dictionary).get("lines", []) as Array:
			if line.has("page"):
				number = int(line["page"])
				texts.append(str(line["text"]))
		if number > 0:
			out.append({"page": number, "text": texts})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["page"]) < int(b["page"]))
	return out


## Triggers the Council Vote & ending evaluation.
func trigger_council_vote() -> Dictionary:
	var result := evaluate_ending()
	ending_reached = str(result["ending_id"])
	last_ending_result = result.duplicate(true)
	complete_chapter("finale")
	var s := sim()
	if s != null:
		s.quests.close_for_ending()
		s.council_vote_ready.emit(result)
		s.ending_triggered.emit(result)
	return result


## Continues play seamlessly into Year 6+ Endless Mode (M15 #88).
func enter_endless_mode() -> void:
	endless_mode = true
	set_flag("endless_mode", true)
	var s := sim()
	if s != null:
		s.upgrades_changed.emit()


## Four ending meters shown in the Town panel (PLAN §4.4).
func get_ending_meters() -> Dictionary:
	var s := sim()
	var rep := s.company.reputation if s != null else 0.0
	var restored := s.town.open_count() if s != null and s.town != null else 0
	var total_projects := s.town.projects.size() if s != null and s.town != null else 10
	var sea_health := s.ecology.get_sea_health() if s != null and s.ecology != null else 100.0
	return {
		"reputation": rep,
		"reputation_max": 5.0,
		"restoration": restored,
		"restoration_max": total_projects,
		"sea_health": sea_health,
		"buyout_accepted": buyout_accepted,
		"ending_reached": ending_reached,
		"endless_mode": endless_mode,
		"ng_plus_count": ng_plus_count,
		"chapter": chapter,
		"active_chapter": active_chapter,
	}


# --- Persistence ---

func to_dict() -> Dictionary:
	var out := {}
	if chapter != "":
		out["chapter"] = chapter
	if active_chapter != "":
		out["active_chapter"] = active_chapter
	if not completed_chapters.is_empty():
		out["completed_chapters"] = completed_chapters.duplicate()
	if not flags.is_empty():
		out["flags"] = flags.duplicate(true)
	if not seen_cutscenes.is_empty():
		out["seen_cutscenes"] = seen_cutscenes.duplicate()
	if not seen_dialogues.is_empty():
		out["seen_dialogues"] = seen_dialogues.duplicate()
	if buyout_accepted:
		out["buyout_accepted"] = true
	if buyout_amount != DEFAULT_BUYOUT_AMOUNT:
		out["buyout_amount"] = buyout_amount
	if ending_reached != "":
		out["ending_reached"] = ending_reached
	if endless_mode:
		out["endless_mode"] = true
	if ng_plus_count > 0:
		out["ng_plus_count"] = ng_plus_count
	if not last_ending_result.is_empty():
		out["last_ending_result"] = last_ending_result.duplicate(true)
	return out


func from_dict(data: Dictionary) -> void:
	chapter = str(data.get("chapter", ""))
	active_chapter = str(data.get("active_chapter", ""))
	completed_chapters.clear()
	var raw_cc: Variant = data.get("completed_chapters", {})
	if typeof(raw_cc) == TYPE_DICTIONARY:
		for key: Variant in (raw_cc as Dictionary):
			if bool((raw_cc as Dictionary)[key]):
				completed_chapters[str(key)] = true
	flags.clear()
	var raw_flags: Variant = data.get("flags", {})
	if typeof(raw_flags) == TYPE_DICTIONARY:
		flags = (raw_flags as Dictionary).duplicate(true)
	seen_cutscenes.clear()
	var raw_cs: Variant = data.get("seen_cutscenes", {})
	if typeof(raw_cs) == TYPE_DICTIONARY:
		for key: Variant in (raw_cs as Dictionary):
			if bool((raw_cs as Dictionary)[key]):
				seen_cutscenes[str(key)] = true
	seen_dialogues.clear()
	var raw_dl: Variant = data.get("seen_dialogues", {})
	if typeof(raw_dl) == TYPE_DICTIONARY:
		for key: Variant in (raw_dl as Dictionary):
			if bool((raw_dl as Dictionary)[key]):
				seen_dialogues[str(key)] = true
	buyout_accepted = bool(data.get("buyout_accepted", false))
	buyout_amount = float(data.get("buyout_amount", DEFAULT_BUYOUT_AMOUNT))
	ending_reached = str(data.get("ending_reached", ""))
	endless_mode = bool(data.get("endless_mode", false))
	ng_plus_count = int(data.get("ng_plus_count", 0))
	last_ending_result = SimModule.copy_dict(data.get("last_ending_result", {}))

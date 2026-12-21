class_name SimStory
extends SimModule
## Main story: chapters, flags, dialogue database & effect runner, cutscenes,
## and the four ending meters shown in the Town panel (PLAN §4, §15.1).

const DIALOGUE_FILES: Array[String] = [
	"res://data/dialogue/prologue.json",
	"res://data/dialogue/chapter_1.json",
]
const CUTSCENES_PATH := "res://data/cutscenes.json"

## Legacy / highest completed chapter ("" keeps M11 freeplay tests unlocked;
## "prologue" blocks Dock; "ch1" / "chapter_1" unlocks Tier 2 Dock).
var chapter: String = ""
## Currently playing chapter label ("prologue", "ch1", ...).
var active_chapter: String = ""
var completed_chapters: Dictionary = {}
var flags: Dictionary = {}
var seen_cutscenes: Dictionary = {}
var seen_dialogues: Dictionary = {}
var buyout_accepted: bool = false

## Loaded JSON catalogs (read-only runtime data).
var dialogues: Dictionary = {}
var cutscenes: Dictionary = {}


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


## Starts a brand-new story run in the Prologue (S1 ferry arrival + S2 shack).
func begin_new_game(play_intro_cutscene: bool = true) -> void:
	var s := sim()
	active_chapter = "prologue"
	chapter = "prologue"
	if s != null:
		if s.quests != null:
			s.quests.activate_quest("pro_01_catch_three")
			s.quests.pin_quest("pro_01_catch_three")
			s.quests.refresh_board(true)
		s.chapter_changed.emit(chapter)
		if play_intro_cutscene:
			s.cutscene_requested.emit("s1_ferry_arrival")


## Enters a chapter and writes the autosave slot (PLAN.md v4 section 15.4).
func start_chapter(chapter_id: String) -> void:
	active_chapter = chapter_id
	if chapter_id == "ch1_active":
		# Keep `chapter` at "prologue" until Ch1 completes so Dock stays gated.
		if chapter == "":
			chapter = "prologue"
	else:
		chapter = chapter_id
	var s := sim()
	if s != null:
		s.chapter_changed.emit(chapter)
		s.autosave("chapter_start")


## Marks a chapter finished. Completing "ch1" advances `chapter` to "ch1" so Tier 2 Dock unlocks.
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
		s.autosave("chapter_start")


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


func get_flag(flag: String, default_value: Variant = null) -> Variant:
	return flags.get(flag, default_value)


func has_flag(flag: String) -> bool:
	return bool(flags.get(flag, false))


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


func request_cutscene(cutscene_id: String) -> bool:
	if not cutscenes.has(cutscene_id):
		return false
	var s := sim()
	if s != null:
		s.cutscene_requested.emit(cutscene_id)
	return true


func mark_dialogue_seen(dialogue_id: String) -> void:
	if dialogue_id != "":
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


## Executes dialogue line/choice effects: give_quest, set_flag, change_hearts,
## money, reputation, know_how, open_project, start_chapter, complete_chapter,
## play_cutscene, play_dialogue.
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
					notes.append("%s%.2f hearts" % ["+" if delta >= 0.0 else "", delta])
			"money":
				var amt := float(eff.get("amount", 0.0))
				if not is_zero_approx(amt):
					s.company.add_money(amt)
					notes.append("+$%.0f" % amt if amt >= 0.0 else "-$%.0f" % absf(amt))
			"reputation":
				var rep := float(eff.get("amount", 0.0))
				if not is_zero_approx(rep):
					s.company.add_reputation(rep)
					notes.append("%s%.2f rep" % ["+" if rep >= 0.0 else "", rep])
			"know_how":
				var kh := int(eff.get("amount", 0))
				if kh != 0:
					s.company.know_how += kh
					notes.append("%s%d KH" % ["+" if kh >= 0 else "", kh])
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
	return notes


## Four ending meters shown in the Town panel (PLAN §4.4).
func get_ending_meters() -> Dictionary:
	var s := sim()
	var rep := s.company.reputation if s != null else 0.0
	var restored := s.town.open_count() if s != null and s.town != null else 0
	var total_projects := s.town.projects.size() if s != null and s.town != null else 10
	# Live fish-stock health across available grounds (M14 #79).
	var sea_health := s.ecology.get_sea_health() if s != null and s.ecology != null else 100.0
	return {
		"reputation": rep,
		"reputation_max": 5.0,
		"restoration": restored,
		"restoration_max": total_projects,
		"sea_health": sea_health,
		"buyout_accepted": buyout_accepted,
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

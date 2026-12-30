class_name SimTalk
extends SimModule
## Small talk (#301, #306): what a townsperson or one of the crew says when the
## player walks up. Lines come from data/talk.json and fit the season, the
## weather, the hour, the story, how well you know each other, and for crew their
## traits and mood. Nobody repeats a line until most of the others were heard.

const DATA_PATH := "res://data/talk.json"
const TALK_ID := "_talk"
const PRAISE_MORALE := 0.04
const HOME_MORALE := 0.03
const MEAL_MORALE := 0.03
const MEAL_REST := 12.0
const MEAL_COST := 15.0
const HOME_STORIES := 3 # what one of the crew has to tell about themselves

var town_lines: Dictionary = {}
var gift_lines: Dictionary = {}
var crew_lines: Array = []
var home_lines: Array = []

## The player walks the harbor instead of looking at it from above.
var on_foot: bool = false
## person -> texts said lately, oldest first.
var said: Dictionary = {}
## "staff_id:action" -> total_days it was last done.
var done: Dictionary = {}
## npc id -> total_days on which the player said "not now".
var later: Dictionary = {}
## The day somebody last came over by themselves.
var visit_day: int = -1
## staff id -> how many of their own stories were told.
var stories: Dictionary = {}


func module_id() -> String:
	return "talk"


func load_data() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH)) as Dictionary
	town_lines = data["town"]
	gift_lines = data["gifts"]
	crew_lines = data["crew"]
	home_lines = data["home"]


# --- Townsfolk ---

## Starts a chat with somebody from town. The first one is the story's own.
func talk_to(npc_id: String) -> bool:
	var s := sim()
	var npc := s.town.get_npc(npc_id)
	if npc.is_empty():
		return false
	var scene := s.quests.awaited_scene(npc_id)
	if scene != "":
		s.story.record_talk(npc_id, scene)
		return s.story.request_dialogue(scene)
	var intro := str(npc.get("default_dialogue", ""))
	if intro != "" and not s.story.has_seen_dialogue(intro):
		s.story.record_talk(npc_id, intro)
		return s.story.request_dialogue(intro)
	s.story.record_talk(npc_id, intro)
	var ask := ask_dialogue(npc_id) if mark_of(npc_id) == "ask" else {}
	return s.story.play_lines(TALK_ID, ask if not ask.is_empty() else town_dialogue(npc_id))


## What shows over somebody's head: "ready" (they wait for something you have),
## "ask" (they want to ask you something), or "".
func mark_of(npc_id: String) -> String:
	var s := sim()
	if s.story.is_over() or int(s.story.get_flag(SimStory.TUTORIAL_FLAG, -1)) >= 0:
		return ""
	if s.quests.awaited_scene(npc_id) != "" or not s.quests.hand_over_for(npc_id).is_empty():
		return "ready"
	if int(later.get(npc_id, -1)) == s.calendar.total_days or not is_known(npc_id):
		return ""
	return "ask" if s.quests.next_heart_quest(npc_id) != "" or not s.quests.board_offer_of(npc_id).is_empty() else ""


## Calder Voss is a stranger until the story brings him.
func is_known(npc_id: String) -> bool:
	return npc_id != "calder_voss" or bool(sim().town.npc_met.get(npc_id, false))


## They ask in their own words; you say yes, or not now and they ask another day.
func ask_dialogue(npc_id: String) -> Dictionary:
	var s := sim()
	var npc := s.town.get_npc(npc_id)
	var quest_id := s.quests.next_heart_quest(npc_id)
	var dialogue: Dictionary
	if quest_id != "":
		dialogue = s.story.get_dialogue(str(s.quests.get_quest_def(quest_id)["ask_dialogue"]))
	else:
		var offer := s.quests.board_offer_of(npc_id)
		if offer.is_empty():
			return {}
		quest_id = str(offer["id"])
		var words := str(s.quests.get_quest_def(quest_id).get("ask", ""))
		if words == "": # a made-up request
			var view := s.quests.get_offer_view(quest_id)
			var obj: Dictionary = (view["objectives"] as Array)[0]
			words = Loc.f("I could use %d %s, Grade %s or better. Would you have a look?", [int(obj["target"]),
				Loc.t(str(s.species_db.get_by_id(str(obj["species_id"])).get("name", ""))), str(obj.get("min_grade", "D"))])
		dialogue = {"title": str(offer["title"]), "lines": [{"speaker": str(npc["name"]), "npc_id": npc_id, "portrait": _portrait(npc), "text": words}]}
	dialogue["id"] = TALK_ID
	var last: Dictionary = (dialogue["lines"] as Array)[-1]
	last.erase("end")
	last["decide"] = true # skipping never says yes for you
	last["choices"] = [
		{"label": "Yes, leave it to me", "effects": [{"type": "accept_quest", "quest_id": quest_id}], "end": true},
		{"label": "Not now", "effects": [{"type": "ask_later", "npc_id": npc_id}], "end": true},
	]
	return dialogue


func ask_later(npc_id: String) -> void:
	later[npc_id] = sim().calendar.total_days
	sim().board_changed.emit()


func town_dialogue(npc_id: String) -> Dictionary:
	var s := sim()
	var npc := s.town.get_npc(npc_id)
	var say := func(text: String, more: Dictionary = {}) -> Dictionary:
		var line := {"speaker": str(npc["name"]), "npc_id": npc_id, "portrait": _portrait(npc), "text": text}
		line.merge(more)
		return line
	var choices: Array = [{"label": "Stay and chat", "effects": [{"type": "talk_hearts", "npc_id": npc_id}], "next_line": 1}]
	var words := s.festivals.lines_of(npc_id) # everybody talks about the festival on its day
	if words.is_empty():
		words = town_lines.get(npc_id, []) as Array
	var lines: Array = [say.call(pick(npc_id, words, _town_context(npc_id)), {"choices": choices})]
	lines.append(say.call(pick(npc_id, words, _town_context(npc_id)), {"end": true}))
	if s.festivals.can_ask(npc_id):
		var fest := s.festivals.today()
		choices.push_front({"label": str(fest["ask"]), "next_line": lines.size(), "effects": [{"type": "hear_lantern", "npc_id": npc_id}]})
		lines.append(say.call(str(((fest["story"] as Dictionary)[npc_id] as Dictionary)["text"]), {"end": true}))
	var deal := s.quests.hand_over_for(npc_id)
	if not deal.is_empty():
		choices.push_front({"label": Loc.f("Hand over %d %s", [int(deal["qty"]), Loc.t(str(deal["species_name"]))]), "next_line": lines.size(),
			"effects": [{"type": "hand_over", "npc_id": npc_id}]})
		lines.append(say.call("You remembered! Here, this is what the best buyer would have paid.", {"end": true}))
	var gift := s.town.best_gift_crate(npc_id)
	if not gift.is_empty() and not s.town.is_gifted_today(npc_id):
		var loved := s.town.is_favorite_fish(npc_id, str(gift["species_id"]))
		choices.append({"label": Loc.f("Give a fish: %s", str(gift["species_name"])), "next_line": lines.size(),
			"effects": [{"type": "gift", "npc_id": npc_id, "crate_id": int(gift["id"])}]})
		lines.append(say.call(str(((gift_lines[npc_id] as Dictionary)["loved" if loved else "liked"] as Dictionary)["text"]), {"end": true}))
	choices.append({"label": "Say goodbye", "effects": [], "end": true})
	return {"id": TALK_ID, "title": str(npc["role"]), "lines": lines}


func _portrait(npc: Dictionary) -> String:
	return str(npc.get("portrait", ""))


func _town_context(npc_id: String) -> Dictionary:
	return {"hearts": sim().town.get_hearts_int(npc_id)}


# --- Crew ---

func talk_to_crew(staff_id: String) -> bool:
	var dialogue := crew_dialogue(staff_id)
	return not dialogue.is_empty() and sim().story.play_lines(TALK_ID, dialogue)


func crew_dialogue(staff_id: String) -> Dictionary:
	var m := sim().home.crew.get_member(staff_id)
	if m.is_empty():
		return {}
	var face := CharacterLook.portrait_path(str(m.get("model", "")))
	var say := func(text: String, more: Dictionary = {}) -> Dictionary:
		var line := {"speaker": str(m["name"]), "npc_id": "", "portrait": face, "text": text}
		line.merge(more)
		return line
	var choices: Array = []
	var lines: Array = [say.call(pick("crew:" + staff_id, crew_lines, crew_context(m)), {"choices": choices})]
	if can_do(staff_id, "praise"):
		choices.append({"label": "Good work this week", "effects": [{"type": "crew_talk", "staff_id": staff_id, "action": "praise"}], "next_line": lines.size()})
		lines.append(say.call("Thanks. That goes a long way, coming from you.", {"end": true}))
	if can_do(staff_id, "meal"):
		choices.append({"label": Loc.f("Bring a hot lunch (%s)", Money.text(MEAL_COST)), "effects": [{"type": "crew_talk", "staff_id": staff_id, "action": "meal"}], "next_line": lines.size()})
		lines.append(say.call("Is that stew? Right. Nobody talk to me for ten minutes.", {"end": true}))
	if can_do(staff_id, "home"):
		choices.append({"label": "Ask about home", "effects": [{"type": "crew_talk", "staff_id": staff_id, "action": "home"}], "next_line": lines.size()})
		lines.append(say.call(next_story(staff_id), {"end": true}))
	choices.append({"label": "Back to work", "effects": [], "end": true})
	return {"id": TALK_ID, "title": str(m.get("role", "")).capitalize(), "lines": lines}


## Each of the crew likes to be asked, but not twice on one day.
func can_do(staff_id: String, action: String) -> bool:
	var s := sim()
	if int(done.get(staff_id + ":" + action, -1)) == s.calendar.total_days:
		return false
	match action:
		"meal":
			return s.company.money >= MEAL_COST
		"home":
			return int(stories.get(staff_id, 0)) < HOME_STORIES
	return true


## Returns the note for the player, or "" when it was already done today.
func do_with_crew(staff_id: String, action: String) -> String:
	var s := sim()
	var m := s.home.crew.get_member(staff_id)
	if m.is_empty() or not can_do(staff_id, action):
		return ""
	done[staff_id + ":" + action] = s.calendar.total_days
	var gain := PRAISE_MORALE
	match action:
		"meal":
			gain = MEAL_MORALE
			s.company.add_money(-MEAL_COST)
			s.book("overhead", MEAL_COST)
			s.home.crew.adjust_fatigue([staff_id], -MEAL_REST)
		"home":
			gain = HOME_MORALE
			stories[staff_id] = int(stories.get(staff_id, 0)) + 1
	s.home.crew.adjust_morale([staff_id], gain)
	s.upgrades_changed.emit()
	var first := str(m["name"]).get_slice(" ", 0)
	if action == "meal":
		return Loc.f("%s: morale +%d%%, less tired", [first, roundi(gain * 100.0)])
	return Loc.f("%s: morale +%d%%", [first, roundi(gain * 100.0)])


## The next thing this person tells about themselves; everyone has their own three.
func next_story(staff_id: String) -> String:
	var at := (absi(staff_id.hash()) + int(stories.get(staff_id, 0)) * 5) % home_lines.size()
	return str((home_lines[at] as Dictionary)["text"])


func crew_context(m: Dictionary) -> Dictionary:
	var mood := "fine"
	if float(m.get("fatigue", 0.0)) >= 60.0:
		mood = "tired"
	elif float(m.get("morale", 0.85)) < 0.55:
		mood = "low"
	elif float(m.get("morale", 0.85)) >= 0.9:
		mood = "happy"
	return {"traits": m.get("traits", []), "role": str(m.get("role", "")), "mood": mood}


# --- Choosing a line ---

## One line that fits, not said lately. What asks for more is more to the point,
## so it is likelier.
func pick(person: String, lines: Array, context: Dictionary) -> String:
	var recent: Array = said.get(person, []) as Array
	var fitting: Array[Dictionary] = []
	for raw: Dictionary in lines:
		if _fits(raw.get("when", {}) as Dictionary, context):
			fitting.append(raw)
	if fitting.is_empty():
		return ""
	var fresh := fitting.filter(func(l: Dictionary) -> bool: return not recent.has(str(l["text"])))
	if fresh.is_empty(): # heard them all: the one from longest ago
		for text: String in recent:
			for l in fitting:
				if str(l["text"]) == text:
					fresh = [l]
					break
			if not fresh.is_empty():
				break
	var total := 0.0
	for l: Dictionary in fresh:
		total += _weight(l)
	var roll := sim().rng.randf() * total
	var text := str((fresh[-1] as Dictionary)["text"])
	for l: Dictionary in fresh:
		roll -= _weight(l)
		if roll <= 0.0:
			text = str(l["text"])
			break
	recent.erase(text)
	recent.append(text)
	said[person] = recent
	return text


static func _weight(line: Dictionary) -> float:
	return 1.0 + 1.5 * float((line.get("when", {}) as Dictionary).size())


func _fits(when: Dictionary, context: Dictionary) -> bool:
	var s := sim()
	for key: String in when:
		var want: Variant = when[key]
		var ok := false
		match key:
			"season":
				ok = s.calendar.get_season() in _list(want)
			"weather":
				ok = s.weather.current_state in _list(want)
			"days":
				ok = _between(s.calendar.day_of_season, want)
			"time":
				ok = day_part(TimeOfDay.hour_at(s.calendar.clock)) == str(want)
			"chapter":
				ok = _between(s.quests.chapter_rank(), want)
			"ended":
				ok = s.story.is_over() == bool(want)
			"open":
				ok = s.town.is_open(str(want))
			"shut":
				ok = not s.town.is_open(str(want))
			"hearts":
				ok = _between(int(context.get("hearts", 0)), want)
			"trait":
				ok = (context.get("traits", []) as Array).has(want)
			"role", "mood":
				ok = str(context.get(key, "")) == str(want)
			_:
				push_error("SimTalk: unknown condition '%s'" % key)
		if not ok:
			return false
	return true


static func day_part(hour: float) -> String:
	if hour < 5.0 or hour >= 18.0:
		return "evening"
	return "morning" if hour < 10.0 else "day"


static func _list(raw: Variant) -> Array:
	return raw as Array if typeof(raw) == TYPE_ARRAY else [raw]


static func _between(value: int, raw: Variant) -> bool:
	var a := raw as Array
	return value >= int(a[0]) and value <= int(a[1])


# --- Save ---

func to_dict() -> Dictionary:
	return {"on_foot": on_foot, "said": said.duplicate(true), "done": done.duplicate(), "later": later.duplicate(), "visit_day": visit_day, "stories": stories.duplicate()}


func from_dict(data: Dictionary) -> void:
	on_foot = bool(data.get("on_foot", false))
	said = SimModule.copy_dict(data.get("said", {}))
	done = SimModule.copy_dict(data.get("done", {}))
	later = SimModule.copy_dict(data.get("later", {}))
	visit_day = int(data.get("visit_day", -1))
	stories = SimModule.copy_dict(data.get("stories", {}))

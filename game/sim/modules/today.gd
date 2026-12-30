class_name SimToday
extends SimModule
## What is different today (#300): one happening a day that does not come back
## within a week, two small things to find on foot, and now and then a bottle with
## a letter from Solveig. Data in data/happenings.json. Own dice, seeded from the
## day, so the harbor's other rolls never shift.

const DATA_PATH := "res://data/happenings.json"
const REST_DAYS := 7
const SMALL_FINDS := 2
const LETTER_EVERY := 4 # days between two bottles
const FIRST_LETTER := 2 # total_days

var defs: Array[Dictionary] = []
var defs_by_id: Dictionary = {}
var rules: Dictionary = {}

## total_days this day was made up for, -1 before the first.
var day: int = -1
var happening: String = ""
## The fish today's shoal or buyer is about.
var species: String = ""
## Things that still lie about: {id, at, prop, thing, small or n}.
var things: Array[Dictionary] = []
## Happening id -> total_days it was last on.
var seen: Dictionary = {}
var letters_read: int = 0
var last_letter_day: int = -99


func module_id() -> String:
	return "today"


func load_data() -> void:
	SimModule.load_json_list(DATA_PATH, "happenings", defs, defs_by_id)
	rules = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH)) as Dictionary


func tick_day() -> void:
	make_up_day()


## Chooses what happens today. Does nothing when today is made up already.
func make_up_day() -> void:
	var s := sim()
	var now := s.calendar.total_days
	if day == now:
		return
	day = now
	things.clear()
	species = ""
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([s.rng.seed, "today", now])
	var pool: Array[Dictionary] = []
	for def in defs:
		if now - int(seen.get(def["id"], -99)) >= REST_DAYS and _fits(def):
			pool.append(def)
	happening = ""
	var spots: Array = (rules["spots"] as Array).duplicate()
	if not pool.is_empty():
		var def: Dictionary = pool[rng.randi() % pool.size()]
		happening = str(def["id"])
		seen[happening] = now
		match str(def["kind"]):
			"water":
				species = str(def.get("species", ""))
			"market":
				var wanted := _sellable_species()
				species = wanted[rng.randi() % wanted.size()]
			"visitor":
				var places: Array = rules["visitor_spots"]
				things.append({"id": _id(0), "at": places[rng.randi() % places.size()], "prop": "person:" + str(def["model"]), "thing": str(def["who"]), "n": 0})
			_:
				var list: Array = def["things"]
				for i in list.size():
					_drop(rng, spots, i, list[i], {"n": i})
	var small: Array = range((rules["small"] as Array).size())
	for i in SMALL_FINDS:
		var pick: int = small.pop_at(rng.randi() % small.size())
		_drop(rng, spots, 10 + i, (rules["small"] as Array)[pick], {"small": pick})
	if now >= FIRST_LETTER and letters_read < (rules["letters"] as Array).size() and now - last_letter_day >= LETTER_EVERY:
		_drop(rng, spots, 20, {"thing": "A bottle with a letter", "prop": "bottle"}, {"letter": letters_read})


func _id(n: int) -> String:
	return "today:%d:%d" % [day, n]


func _drop(rng: RandomNumberGenerator, spots: Array, n: int, what: Dictionary, more: Dictionary) -> void:
	var at: Array = spots.pop_at(rng.randi() % spots.size())
	var item := {"id": _id(n), "at": at, "prop": str(what["prop"]), "thing": str(what["thing"])}
	item.merge(more)
	things.append(item)


func _fits(def: Dictionary) -> bool:
	var s := sim()
	var weathers: Array = (def.get("when", {}) as Dictionary).get("weather", []) as Array
	if not weathers.is_empty() and not weathers.has(s.weather.current_state):
		return false
	if def.has("species") and s.quests.species_season_days(str(def["species"])) <= 0:
		return false
	return str(def["kind"]) != "market" or not _sellable_species().is_empty()


## Fish the player has caught before and can catch now.
func _sellable_species() -> Array[String]:
	var s := sim()
	var out: Array[String] = []
	for id: String in s.home.inventory.discovered_species:
		if s.quests.species_season_days(id) > 0 and not SpeciesDB.is_legendary(s.species_db.get_by_id(id)):
			out.append(id)
	out.sort()
	return out


func current() -> Dictionary:
	return defs_by_id.get(happening, {}) as Dictionary


## The day in one line, for the morning and the quest card.
func line() -> String:
	var fest := sim().festivals.today()
	if not fest.is_empty() and not sim().festivals.is_done():
		return "%s. %s" % [Loc.t(str(fest["name"])), Loc.t(str(fest["place"]))]
	var def := current()
	if def.is_empty() or _is_quiet():
		return ""
	if str(def["kind"]) == "market":
		return Loc.f(str(def["line"]), Loc.t(str(sim().species_db.get_by_id(species).get("name", species))))
	return Loc.t(str(def["line"]))


## Day one belongs to Gunnar.
func _is_quiet() -> bool:
	return int(sim().story.get_flag(SimStory.TUTORIAL_FLAG, -1)) >= 0


# --- What the day does ---

## Extra demand for a fish today, 1.0 for none.
func demand_mult(species_id: String) -> float:
	return 1.0 + float(current().get("bonus", 0.0)) if species_id == species and happening != "" and not _is_quiet() else 1.0


## For a fishing session at home: {species, boost, luck}.
func water() -> Dictionary:
	var def := current()
	if str(def.get("kind", "")) != "water" or _is_quiet():
		return {"species": "", "boost": 1.0, "luck": 1.0}
	return {"species": species, "boost": float(def.get("boost", 1.0)), "luck": float(def.get("luck", 1.0))}


# --- On foot ---

func open_things() -> Array[Dictionary]:
	return [] as Array[Dictionary] if _is_quiet() else things


## Picks a thing up or talks to the visitor. Plays a letter or a talk by itself;
## for the rest it returns {thing, text, notes} to show.
func take(id: String) -> Dictionary:
	for i in things.size():
		if str(things[i]["id"]) == id:
			var item := things[i]
			if str(item["prop"]).begins_with("person:"):
				_talk_to_visitor()
				return {}
			things.remove_at(i)
			if item.has("letter"):
				_read_letter(int(item["letter"]))
				return {}
			var def: Dictionary = (rules["small"] as Array)[int(item["small"])] if item.has("small") else (current()["things"] as Array)[int(item["n"])]
			return {"thing": str(def["thing"]), "text": str(def["text"]), "notes": sim().story.apply_effects(def["effects"] as Array)}
	return {}


func _talk_to_visitor() -> void:
	var def := current()
	var face := CharacterLook.portrait_path(str(def["model"]))
	var line_of := func(text: String) -> Dictionary: return {"speaker": str(def["who"]), "npc_id": "", "portrait": face, "text": text}
	var first: Dictionary = line_of.call(str(def["text"]))
	var lines: Array = [first]
	var choices: Array = []
	for c: Dictionary in def["choices"] as Array:
		choices.append({"label": str(c["label"]), "next_line": lines.size(), "effects": (c["effects"] as Array) + [{"type": "visitor_done"}]})
		var answer: Dictionary = line_of.call(str(c["text"]))
		answer["end"] = true
		lines.append(answer)
	first["choices"] = choices
	sim().story.play_lines(SimTalk.TALK_ID, {"id": SimTalk.TALK_ID, "title": "", "lines": lines})


## The visitor got an answer and goes home.
func visitor_done() -> void:
	things = things.filter(func(t: Dictionary) -> bool: return not str(t["prop"]).begins_with("person:"))


func _read_letter(n: int) -> void:
	letters_read = maxi(letters_read, n + 1)
	last_letter_day = sim().calendar.total_days
	sim().story.play_lines(SimTalk.TALK_ID, {"id": SimTalk.TALK_ID, "title": "", "lines": [
		{"speaker": "Aunt Solveig", "kind": "letter", "source": Loc.f("Letter in a bottle, %d of %d", [n + 1, (rules["letters"] as Array).size()]),
			"text": str(((rules["letters"] as Array)[n] as Dictionary)["text"]), "end": true}]})


# --- Save ---

func to_dict() -> Dictionary:
	return {"day": day, "happening": happening, "species": species, "things": things.duplicate(true), "seen": seen.duplicate(),
		"letters_read": letters_read, "last_letter_day": last_letter_day}


func from_dict(data: Dictionary) -> void:
	day = int(data.get("day", -1))
	happening = str(data.get("happening", ""))
	species = str(data.get("species", ""))
	things.assign((data.get("things", []) as Array).duplicate(true))
	seen = SimModule.copy_dict(data.get("seen", {}))
	letters_read = int(data.get("letters_read", 0))
	last_letter_day = int(data.get("last_letter_day", -99))
	if happening != "" and not defs_by_id.has(happening):
		happening = ""
		things.clear()

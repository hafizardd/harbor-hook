class_name SimFestivals
extends SimModule
## The four festivals (#307), one a season: a rowing race on the beach, a bonfire
## on the headland, the fishing contest on the green and lanterns on the quay.
## The dates, places, people and words are in data/festivals.json, which SimEvents
## loads; the contest itself is still scored there.

const RACE_MONEY: Array[float] = [90.0, 50.0, 30.0, 15.0]
const RACE_REP: Array[float] = [0.06, 0.03, 0.02, 0.0]
const FIRE_HEARTS := 0.1
const FIRE_KNOW_HOW := 3

## Festival id -> day number (SimAgenda.today) of the last time the player took part.
var joined: Dictionary = {}
var race_wins: int = 0
var best_place: int = 0 # in the regatta, 0 for never rowed
## What `wood` and `heard` belong to: a festival day, -1 for none yet.
var day: int = -1
## Bundles carried to the pile today, by index.
var wood: Array[int] = []
## People who told the player who their lantern is for.
var heard: Array[String] = []
var lantern_for: int = -1


func module_id() -> String:
	return "festivals"


## Today's festival, {} when there is none. An evening the mayor calls is held
## where the Harbor Festival is.
func today() -> Dictionary:
	var s := sim()
	if int(s.story.get_flag(SimStory.TUTORIAL_FLAG, -1)) >= 0:
		return {}
	var fest := s.events.festival_today()
	if str(fest.get("id", "")) == str(SimEvents.CALLED["id"]):
		var called := get_def("harbor").duplicate()
		called["name"] = fest["name"]
		return called
	return fest


func get_def(id: String) -> Dictionary:
	for fest in sim().events.festivals:
		if str(fest["id"]) == id:
			return fest
	return {}


func is_done() -> bool:
	return int(joined.get(str(today().get("id", "")), -1)) == SimAgenda.today(sim())


## What somebody says today, [] on an ordinary day.
func lines_of(npc_id: String) -> Array:
	return (today().get("talk", {}) as Dictionary).get(npc_id, []) as Array


## "2 of 5" for the thing to do today, "" when it needs nothing first.
func count_text() -> String:
	var fest := today()
	if not fest.has("need") or is_done():
		return ""
	return Loc.f("%d of %d", [mini(progress(), int(fest["need"])), int(fest["need"])])


func progress() -> int:
	_new_day()
	return wood.size() if str(today().get("activity", "")) == "fire" else heard.size()


func is_ready() -> bool:
	return not today().is_empty() and not is_done() and progress() >= int(today().get("need", 0))


func _new_day() -> void:
	var now := SimAgenda.today(sim())
	if day != now:
		day = now
		wood.clear()
		heard.clear()


func _join(id: String) -> void:
	joined[id] = SimAgenda.today(sim())
	sim().festival_joined.emit(id)


## The contest counts as taken part in, whatever the place.
func contest_done() -> void:
	if not today().is_empty():
		_join(str(today()["id"]))


# --- Midsummer: wood for the fire ---

func open_things() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var fest := today()
	if str(fest.get("activity", "")) != "fire" or is_done():
		return out
	_new_day()
	var spots: Array = fest["wood"]
	for i in spots.size():
		if not wood.has(i) and wood.size() < int(fest["need"]):
			out.append({"id": "fest:%d" % i, "at": spots[i], "prop": "wood", "thing": "Driftwood"})
	return out


func take_wood(id: String) -> bool:
	var i := int(id.get_slice(":", 1))
	_new_day()
	if wood.has(i) or progress() >= int(today().get("need", 0)):
		return false
	wood.append(i)
	sim().board_changed.emit()
	return true


## Everybody on the headland likes you a little more for it.
func light_fire() -> Dictionary:
	if str(today().get("activity", "")) != "fire" or not is_ready():
		return {}
	var s := sim()
	for npc_id: String in today()["pins"] as Dictionary:
		if s.talk.is_known(npc_id):
			s.town.add_hearts(npc_id, FIRE_HEARTS)
	s.company.know_how += FIRE_KNOW_HOW
	_join("midsummer")
	return {"hearts": FIRE_HEARTS, "know_how": FIRE_KNOW_HOW}


# --- Regatta ---

## The other three boats. They learn from being beaten.
func rivals() -> Array[float]:
	var lift := minf(0.03 * float(race_wins), 0.12) + sim().difficulty.factor("row_pace")
	return [0.78 + lift, 0.68 + lift, 0.58 + lift] as Array[float]


func finish_race(place: int) -> Dictionary:
	if str(today().get("activity", "")) != "row" or is_done():
		return {}
	var s := sim()
	var i := clampi(place, 1, 4) - 1
	if place == 1:
		race_wins += 1
	best_place = place if best_place == 0 else mini(best_place, place)
	s.company.add_money(RACE_MONEY[i])
	s.company.add_reputation(RACE_REP[i])
	_join("regatta")
	return {"place": place, "money": RACE_MONEY[i], "reputation": s.company.reputation_for(RACE_REP[i])}


# --- Lantern Night ---

## Who a person's lantern is for; the player hears it once a night.
func can_ask(npc_id: String) -> bool:
	_new_day()
	return str(today().get("activity", "")) == "lanterns" and (today()["story"] as Dictionary).has(npc_id) and not heard.has(npc_id)


func hear(npc_id: String) -> void:
	if can_ask(npc_id):
		heard.append(npc_id)
		sim().board_changed.emit()


## The player's own lantern as a small talk: four people it can be for.
func lantern_dialogue() -> Dictionary:
	if str(today().get("activity", "")) != "lanterns" or not is_ready():
		return {}
	var s := sim()
	var own: Dictionary = today()["own"]
	var first := {"speaker": "", "kind": "thought", "text": str(own["text"]), "decide": true, "choices": []}
	var lines: Array = [first]
	var options: Array = own["choices"]
	for i in options.size():
		var c: Dictionary = options[i]
		(first["choices"] as Array).append({"label": str(c["label"]), "next_line": lines.size(),
			"effects": [{"type": "float_lantern", "choice": i}] + (c["effects"] as Array)})
		var npc := s.town.get_npc(str(c["by"]))
		lines.append({"speaker": str(npc["name"]), "npc_id": str(c["by"]), "portrait": str(npc.get("portrait", "")), "text": str(c["text"]), "end": true})
	return {"id": SimTalk.TALK_ID, "title": "", "lines": lines}


func float_lantern(choice: int) -> void:
	if is_ready():
		lantern_for = choice
		_join("lanterns")


# --- Save ---

func to_dict() -> Dictionary:
	return {"joined": joined.duplicate(), "race_wins": race_wins, "best_place": best_place, "day": day, "wood": wood.duplicate(), "heard": heard.duplicate(), "lantern_for": lantern_for}


func from_dict(data: Dictionary) -> void:
	joined = SimModule.copy_dict(data.get("joined", {}))
	race_wins = int(data.get("race_wins", 0))
	best_place = int(data.get("best_place", 0))
	day = int(data.get("day", -1))
	wood.clear()
	for n: Variant in data.get("wood", []) as Array:
		wood.append(int(n))
	heard.clear()
	for id: Variant in data.get("heard", []) as Array:
		heard.append(str(id))
	lantern_for = int(data.get("lantern_for", -1))

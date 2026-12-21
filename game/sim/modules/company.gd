class_name SimCompany
extends SimModule
## The owner's company: cash, reputation, know-how and the owner profile.

const MAX_REPUTATION: float = 5.0

var money: float = 220.0
var reputation: float = 0.6
var know_how: int = 0
var daily_overhead: float = 6.0
var player_name: String = "Skipper"
var player_look: String = "oilskin" # oilskin | knit | captain
## Owner XP from hand fishing; angler perks spend it from M10.
var owner_xp: int = 0
## Non-starter lures earned from the fish journal.
var unlocked_lures: Array[String] = []
## Journal titles earned, and the one shown on the owner's card.
var titles: Array[String] = []
var active_title: String = ""


func module_id() -> String:
	return "company"


func add_money(delta: float) -> void:
	money = snappedf(money + delta, 0.01)


func add_reputation(delta: float) -> void:
	var adj := delta
	if delta > 0.0:
		var s := sim()
		if s != null and s.town != null:
			adj *= s.town.get_rep_bonus_mult()
	reputation = clampf(snappedf(reputation + adj, 0.01), 0.0, MAX_REPUTATION)


## Adds a lure unlock. False when it was already owned (rewards pay once).
## M10 retired bait_rig; old saves keep the unlock as the popper.
func grant_lure(lure_id: String) -> bool:
	var id := "popper" if lure_id == "bait_rig" else lure_id
	if id == "" or unlocked_lures.has(id):
		return false
	unlocked_lures.append(id)
	return true


## Adds a journal title. False when it was already earned.
func grant_title(title: String) -> bool:
	if title == "" or titles.has(title):
		return false
	titles.append(title)
	if active_title == "":
		active_title = title
	return true


func to_dict() -> Dictionary:
	return {
		"money": money,
		"reputation": reputation,
		"know_how": know_how,
		"daily_overhead": daily_overhead,
		"player_name": player_name,
		"player_look": player_look,
		"owner_xp": owner_xp,
		"unlocked_lures": unlocked_lures.duplicate(),
		"titles": titles.duplicate(),
		"active_title": active_title,
	}


func from_dict(data: Dictionary) -> void:
	money = float(data.get("money", 220.0))
	reputation = float(data.get("reputation", 0.6))
	know_how = int(data.get("know_how", 0))
	daily_overhead = float(data.get("daily_overhead", 6.0))
	player_name = str(data.get("player_name", "Skipper"))
	player_look = str(data.get("player_look", "oilskin"))
	owner_xp = int(data.get("owner_xp", 0))
	unlocked_lures.clear()
	var raw_lures: Variant = data.get("unlocked_lures", [])
	if typeof(raw_lures) == TYPE_ARRAY:
		for raw: Variant in raw_lures:
			var lure_id := "popper" if str(raw) == "bait_rig" else str(raw)
			if lure_id != "" and not unlocked_lures.has(lure_id):
				unlocked_lures.append(lure_id)
	titles.clear()
	var raw_titles: Variant = data.get("titles", [])
	if typeof(raw_titles) == TYPE_ARRAY:
		for raw: Variant in raw_titles:
			var title := str(raw)
			if title != "" and not titles.has(title):
				titles.append(title)
	active_title = str(data.get("active_title", ""))
	if active_title != "" and not titles.has(active_title):
		active_title = ""
	if active_title == "" and not titles.is_empty():
		active_title = titles[0]

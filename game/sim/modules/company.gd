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


func module_id() -> String:
	return "company"


func add_money(delta: float) -> void:
	money = snappedf(money + delta, 0.01)


func add_reputation(delta: float) -> void:
	reputation = clampf(snappedf(reputation + delta, 0.01), 0.0, MAX_REPUTATION)


func to_dict() -> Dictionary:
	return {
		"money": money,
		"reputation": reputation,
		"know_how": know_how,
		"daily_overhead": daily_overhead,
		"player_name": player_name,
		"player_look": player_look,
		"owner_xp": owner_xp,
	}


func from_dict(data: Dictionary) -> void:
	money = float(data.get("money", 220.0))
	reputation = float(data.get("reputation", 0.6))
	know_how = int(data.get("know_how", 0))
	daily_overhead = float(data.get("daily_overhead", 6.0))
	player_name = str(data.get("player_name", "Skipper"))
	player_look = str(data.get("player_look", "oilskin"))
	owner_xp = int(data.get("owner_xp", 0))

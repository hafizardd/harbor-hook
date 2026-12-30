class_name SimCompany
extends SimModule
## The owner's company: cash, reputation, know-how, owner profile, and the
## bank loan safety net (PLAN §4.4, M15 #89) that prevents mid-story game over.

const MAX_REPUTATION: float = 5.0
const DEBT_TRIGGER_MONEY: float = -500.0
const DEBT_TRIGGER_DAYS: int = 30
const DEFAULT_LOAN_AMOUNT: float = 1500.0
const DEFAULT_LOAN_DAYS: int = 60
const DEFAULT_LOAN_INTEREST: float = 0.05
## Outfits of saves from before the character creator (#303). New harbors store a "me:" look.
const LOOK_MODELS := {
	"oilskin": "character-worker",
	"knit": "character-female-c",
	"captain": "character-male-c",
}

var money: float = 220.0
var reputation: float = 0.6
var know_how: int = 0
var daily_overhead: float = 6.0
var player_name: String = "Skipper"
var player_look: String = "oilskin" # a "me:" look (CharacterLook) or a key of LOOK_MODELS
## Owner XP from hand fishing; angler perks spend it from M10.
var owner_xp: int = 0
## Non-starter lures earned from the fish journal.
var unlocked_lures: Array[String] = []
## Journal titles earned, and the one shown on the owner's card.
var titles: Array[String] = []
var active_title: String = ""
## M15 #89: Bank loan safety net instead of game over.
var days_in_debt: int = 0
var loan_offered: bool = false
var loans: Array[Dictionary] = []
var loans_taken: int = 0


func module_id() -> String:
	return "company"


func add_money(delta: float) -> void:
	money = snappedf(money + delta, 0.01)


## 1 for an unknown harbor, 0 at five stars.
func reputation_room() -> float:
	return 1.0 - reputation / MAX_REPUTATION


func add_reputation(delta: float) -> void:
	reputation = clampf(snappedf(reputation + reputation_for(delta), 0.0001), 0.0, MAX_REPUTATION)


## What a reward of `delta` really adds, after the town and the difficulty. Screens
## that promise reputation show this one.
func reputation_for(delta: float) -> float:
	var s := sim()
	if delta <= 0.0 or s == null or s.town == null:
		return delta
	return delta * s.town.get_rep_bonus_mult() * s.difficulty.factor("reputation")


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


# --- Bank loan safety net (M15 #89) ---

func get_total_debt() -> float:
	var total := 0.0
	for loan: Dictionary in loans:
		total += maxf(0.0, float(loan.get("remaining", 0.0)))
	return snappedf(total, 0.01)


func has_active_loan() -> bool:
	return not loans.is_empty()


func take_bank_loan(principal: float = DEFAULT_LOAN_AMOUNT, days: int = DEFAULT_LOAN_DAYS, interest_rate: float = DEFAULT_LOAN_INTEREST) -> Dictionary:
	var s := sim()
	var total_owed := snappedf(principal * (1.0 + interest_rate), 0.01)
	var term := maxi(10, days)
	var daily_pay := snappedf(total_owed / float(term), 0.01)
	var loan_id := s.next_id() if s != null else (loans_taken + 1)
	var loan := {
		"id": loan_id,
		"principal": principal,
		"remaining": total_owed,
		"daily_payment": daily_pay,
		"days_left": term,
		"total_days": term,
		"interest_rate": interest_rate,
	}
	loans.append(loan)
	loans_taken += 1
	loan_offered = false
	days_in_debt = 0
	add_money(principal)
	return {"ok": true, "loan": loan}


func decline_bank_loan() -> void:
	loan_offered = false
	days_in_debt = 0


func tick_day() -> void:
	var s := sim()
	# Repay active loans on schedule.
	if not loans.is_empty():
		var active: Array[Dictionary] = []
		for loan: Dictionary in loans:
			var rem := float(loan.get("remaining", 0.0))
			if rem <= 0.01:
				continue
			var pay := minf(rem, float(loan.get("daily_payment", rem)))
			add_money(-pay)
			loan["remaining"] = maxf(0.0, snappedf(rem - pay, 0.01))
			loan["days_left"] = maxi(0, int(loan.get("days_left", 1)) - 1)
			if float(loan["remaining"]) > 0.01:
				active.append(loan)
		loans = active

	# Track consecutive days below -$500; offer a bank rescue loan & repeat buyout after 30 days.
	if money < DEBT_TRIGGER_MONEY:
		days_in_debt += 1
	else:
		days_in_debt = 0

	if days_in_debt >= DEBT_TRIGGER_DAYS and not loan_offered and (s == null or s.story == null or not s.story.buyout_accepted):
		loan_offered = true
		var offer := {
			"principal": DEFAULT_LOAN_AMOUNT,
			"interest_rate": DEFAULT_LOAN_INTEREST,
			"total_owed": snappedf(DEFAULT_LOAN_AMOUNT * (1.0 + DEFAULT_LOAN_INTEREST), 0.01),
			"days": DEFAULT_LOAN_DAYS,
			"daily_payment": snappedf((DEFAULT_LOAN_AMOUNT * (1.0 + DEFAULT_LOAN_INTEREST)) / float(DEFAULT_LOAN_DAYS), 0.01),
			"buyout_amount": 12000.0,
		}
		if s != null:
			s.bank_loan_offered.emit(offer)


func to_dict() -> Dictionary:
	var out := {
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
	if days_in_debt > 0:
		out["days_in_debt"] = days_in_debt
	if loan_offered:
		out["loan_offered"] = true
	if not loans.is_empty():
		out["loans"] = loans.duplicate(true)
	if loans_taken > 0:
		out["loans_taken"] = loans_taken
	return out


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
	days_in_debt = int(data.get("days_in_debt", 0))
	loan_offered = bool(data.get("loan_offered", false))
	loans = SimModule.copy_dict_array(data.get("loans", []))
	loans_taken = int(data.get("loans_taken", 0))


## The character model of the player's outfit.
func owner_model() -> String:
	if player_look.begins_with(CharacterLook.OWNER_PREFIX):
		return player_look
	return str(LOOK_MODELS.get(player_look, LOOK_MODELS["oilskin"]))


func owner_portrait() -> Texture2D:
	return CharacterLook.portrait(owner_model())

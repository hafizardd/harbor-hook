class_name SimGear
extends SimModule
## The owner's rod, reel and line tiers (PLAN §8.1), loaded from gear.json.
## Stats feed the hand-fishing fight; the shop lives in the Net Loft.

const DATA_PATH := "res://data/gear.json"
const SLOTS: Array[String] = ["rod", "reel", "line"]

## slot -> tier (1..4).
var tiers: Dictionary = {}
## slot -> Array[Dictionary] of tier entries, in data order.
var _data: Dictionary = {}


func module_id() -> String:
	return "gear"


func load_data() -> void:
	_data.clear()
	for slot in SLOTS:
		_data[slot] = []
		tiers[slot] = 1
	if not FileAccess.file_exists(DATA_PATH):
		push_error("SimGear: missing %s" % DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("SimGear: invalid JSON in %s" % DATA_PATH)
		return
	var raw_slots: Variant = (parsed as Dictionary).get("slots", {})
	if typeof(raw_slots) != TYPE_DICTIONARY:
		return
	for slot in SLOTS:
		var raw: Variant = (raw_slots as Dictionary).get(slot, [])
		if typeof(raw) != TYPE_ARRAY:
			continue
		var entries: Array[Dictionary] = []
		for item: Variant in raw:
			if typeof(item) == TYPE_DICTIONARY:
				entries.append((item as Dictionary).duplicate(true))
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("tier", 0)) < int(b.get("tier", 0)))
		_data[slot] = entries


func max_tier(slot: String) -> int:
	var entries: Array = _data.get(slot, [])
	return entries.size()


func tier(slot: String) -> int:
	return int(tiers.get(slot, 1))


## The next tier number, or 0 at the top tier.
func next_tier(slot: String) -> int:
	var t := tier(slot)
	return t + 1 if t < max_tier(slot) else 0


## Cost of the next tier; -1 at the top tier.
func cost(slot: String) -> int:
	var next := next_tier(slot)
	return price(slot, next) if next > 0 else -1


## What a tier costs today, with the town's discount.
func price(slot: String, p_tier: int) -> int:
	var base := int(tier_entry(slot, p_tier).get("cost", 0))
	var s := sim()
	if s != null and s.town != null:
		var disc := s.town.get_gear_discount()
		if disc > 0.0:
			return maxi(0, int(round(float(base) * (1.0 - disc))))
	return base


## The data entry for a slot tier (default: the owned tier).
func tier_entry(slot: String, p_tier: int = -1) -> Dictionary:
	var entries: Array = _data.get(slot, [])
	var want := p_tier if p_tier > 0 else tier(slot)
	for entry: Dictionary in entries:
		if int(entry.get("tier", 0)) == want:
			return entry
	return {}


func tier_name(slot: String, p_tier: int = -1) -> String:
	return str(tier_entry(slot, p_tier).get("name", slot.capitalize()))


## What better gear would have changed about this fishing day, in one line with
## the next piece and its price, or "" when nothing went wrong or nothing is left
## to buy. Gear does not make a fish heavier: it reaches and holds the heavy ones,
## and a wider green zone keeps the fight clean, which raises the grade.
func advice(result: CatchResult) -> String:
	var low := 0
	var heavy := false
	for c in result.catches:
		low += int(str(c["grade"]) in ["C", "D"])
		heavy = heavy or float(c["weight_kg"]) >= 1.0
	var why := ""
	var slot := ""
	if result.line_snaps > 0:
		slot = "line"
		why = "A stronger line holds the heavy fish."
	elif result.lost_fish > 0:
		slot = "reel"
		why = "A better reel brings heavy fish in before they get away."
	elif low * 2 > result.catches.size():
		slot = "rod"
		why = "A better rod makes clean fights easier, and a clean fight raises the grade."
	elif not result.catches.is_empty() and not heavy:
		slot = "rod"
		why = "A better rod casts farther and finds rarer, heavier fish."
	if slot == "" or next_tier(slot) == 0:
		return ""
	var next := next_tier(slot)
	if not sim().unlocks.is_open("%s:%d" % [slot, next]) or price(slot, next) <= 0:
		return why
	return Loc.f("%s Net Loft (L): %s, %s.", [why, tier_name(slot, next), Money.text(price(slot, next))])


## Buy the next tier of a slot. The master rod (rod tier 4) is Gunnar's quest
## reward: free once ten species are in the journal.
func buy(slot: String) -> Dictionary:
	if not _data.has(slot):
		return {"ok": false, "reason": "Unknown gear slot."}
	var next := next_tier(slot)
	if next <= 0:
		return {"ok": false, "reason": Loc.f("Already the best %s.", slot)}
	var s := sim()
	if slot == "rod" and next == 4 and (s == null or not s.quests.master_rod_ready()):
		var found := s.home.inventory.discovered_species.size() if s != null else 0
		return {"ok": false, "reason": Loc.f("Gunnar's master rod: catch 10 species (%d/10).", mini(found, 10))}
	var task := s.unlocks.reason("%s:%d" % [slot, next]) if s != null else ""
	if task != "":
		return {"ok": false, "reason": Loc.f("%s.", task)}
	var due := cost(slot)
	if s == null or s.company.money < float(due):
		return {"ok": false, "reason": Loc.f("Need $%d for the %s.", [due, tier_name(slot, next)])}
	s.company.add_money(-float(due))
	tiers[slot] = next
	s.upgrades_changed.emit()
	if s.quests != null:
		s.quests.on_upgrade(slot, next)
	return {"ok": true, "reason": "", "tier": next, "name": tier_name(slot, next)}


## Everything the fight and the fishing scene need from the three slots.
func stats() -> Dictionary:
	var rod := tier_entry("rod")
	var reel := tier_entry("reel")
	var line := tier_entry("line")
	return {
		"rod_tier": tier("rod"),
		"reel_tier": tier("reel"),
		"line_tier": tier("line"),
		"cast_range": float(rod.get("cast_range", 14.0)),
		"band_bonus": float(rod.get("band_bonus", 0.0)),
		"aim_steady": float(rod.get("aim_steady", 0.0)),
		"reel_speed": float(reel.get("reel_speed", 1.6)),
		"capacity": float(reel.get("capacity", 40.0)),
		"drag": float(reel.get("drag", 1.0)),
		"line_strength": float(line.get("line_strength", 1.0)),
		"stealth": float(line.get("stealth", 0.0)),
		"rare_luck": 1.0 + float(rod.get("rare_luck", 0.0)) + float(reel.get("rare_luck", 0.0)) + float(line.get("rare_luck", 0.0)),
	}


func to_dict() -> Dictionary:
	return {"tiers": tiers.duplicate(true)}


func from_dict(data: Dictionary) -> void:
	var saved: Variant = data.get("tiers", {})
	tiers.clear()
	for slot in SLOTS:
		var t := 1
		if typeof(saved) == TYPE_DICTIONARY:
			t = int((saved as Dictionary).get(slot, 1))
		tiers[slot] = clampi(t, 1, maxi(1, max_tier(slot)))

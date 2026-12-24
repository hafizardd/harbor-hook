class_name SimAngler
extends SimModule
## Owner level and the four angler perk branches (PLAN §8.4). Owner XP is
## stored by SimCompany; this module turns it into levels, points and effects.

const DATA_PATH := "res://data/perks.json"
const MAX_LEVEL: int = 20
const XP_BASE: int = 50
const XP_PER_LEVEL: int = 30
const RESPEC_BASE: float = 250.0
const RESPEC_STEP: float = 0.5
const BRANCHES: Array[String] = ["finesse", "strength", "instinct", "trader"]
const BASE_EFFECTS := {
	"strike_window": 1.0,
	"band_bonus": 0.0,
	"perfect_hook": 0.0,
	"reel_speed": 1.0,
	"heavy_drain": 1.0,
	"land_window": 1.0,
	"notice_radius": 1.0,
	"rare_luck": 1.0,
	"legend_clues": false,
	"haggle": 0.0,
	"hand_premium": 0.0,
	"contract_slots": 0,
}

var perks: Array[Dictionary] = []
var perks_by_id: Dictionary = {}
## perk id -> rank bought.
var ranks: Dictionary = {}
var respec_count: int = 0
## Read by the HUD and by contract systems (M13). Kept in sync with effects().
var contract_slots: int = 0


func module_id() -> String:
	return "angler"


func load_data() -> void:
	SimModule.load_json_list(DATA_PATH, "perks", perks, perks_by_id)
	_recompute()


func total_xp() -> int:
	var s := sim()
	return s.company.owner_xp if s != null else 0


## XP needed to be at `level` (level 1 = 0).
static func xp_for_level(p_level: int) -> int:
	var total := 0
	var top := clampi(p_level, 1, MAX_LEVEL)
	for l in range(1, top):
		total += XP_BASE + XP_PER_LEVEL * (l - 1)
	return total


func level() -> int:
	var xp := total_xp()
	var lvl := 1
	while lvl < MAX_LEVEL and xp >= xp_for_level(lvl + 1):
		lvl += 1
	return lvl


func xp_in_level() -> int:
	return total_xp() - xp_for_level(level())


func xp_to_next() -> int:
	var lvl := level()
	if lvl >= MAX_LEVEL:
		return 0
	return xp_for_level(lvl + 1) - total_xp()


func spent_points() -> int:
	var total := 0
	for raw: Variant in ranks.values():
		total += int(raw)
	return total


func perk_points() -> int:
	return maxi(0, level() - spent_points())


func perk_rank(perk_id: String) -> int:
	return int(ranks.get(perk_id, 0))


func branch_spent(branch: String) -> int:
	var total := 0
	for perk in perks:
		if str(perk.get("branch", "")) != branch:
			continue
		total += perk_rank(str(perk.get("id", "")))
	return total


func can_buy(perk_id: String) -> bool:
	if not perks_by_id.has(perk_id) or perk_points() <= 0:
		return false
	var perk: Dictionary = perks_by_id[perk_id]
	if perk_rank(perk_id) >= int(perk.get("max_rank", 1)):
		return false
	var req := str(perk.get("requires", ""))
	return req == "" or perk_rank(req) > 0


func buy_perk(perk_id: String) -> Dictionary:
	if not perks_by_id.has(perk_id):
		return {"ok": false, "reason": "Unknown perk."}
	var perk: Dictionary = perks_by_id[perk_id]
	var req := str(perk.get("requires", ""))
	if req != "" and perk_rank(req) <= 0:
		var req_perk: Dictionary = perks_by_id.get(req, {})
		return {"ok": false, "reason": Loc.f("Requires %s first.", str(req_perk.get("name", req)))}
	if perk_rank(perk_id) >= int(perk.get("max_rank", 1)):
		return {"ok": false, "reason": "Already learned."}
	if perk_points() <= 0:
		return {"ok": false, "reason": "No perk points: fish to level up."}
	ranks[perk_id] = perk_rank(perk_id) + 1
	_recompute()
	var s := sim()
	if s != null:
		s.upgrades_changed.emit()
	return {"ok": true, "reason": "", "rank": int(ranks[perk_id])}


func respec_cost() -> int:
	return int(round(RESPEC_BASE * (1.0 + RESPEC_STEP * float(respec_count))))


func respec() -> Dictionary:
	var s := sim()
	if s == null:
		return {"ok": false, "reason": "No harbor."}
	if spent_points() <= 0:
		return {"ok": false, "reason": "No perks to reforge."}
	var price := respec_cost()
	if s.company.money < float(price):
		return {"ok": false, "reason": Loc.f("Need $%d to reforge perks.", price)}
	s.company.add_money(-float(price))
	ranks.clear()
	respec_count += 1
	_recompute()
	s.upgrades_changed.emit()
	return {"ok": true, "reason": "", "cost": price, "points": perk_points()}


## The fishing and market multipliers the rest of the game reads.
func effects() -> Dictionary:
	var out := BASE_EFFECTS.duplicate(true)
	for perk in perks:
		var rank := perk_rank(str(perk.get("id", "")))
		if rank <= 0:
			continue
		var raw: Variant = perk.get("effects", {})
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		for key: Variant in (raw as Dictionary).keys():
			var k := str(key)
			var value: Variant = (raw as Dictionary)[key]
			if typeof(out.get(k)) == TYPE_BOOL:
				out[k] = bool(value)
			else:
				out[k] = float(out.get(k, 0.0)) + float(value) * float(rank)
	out["contract_slots"] = int(out.get("contract_slots", 0))
	return out


func reveals_legends() -> bool:
	return bool(effects().get("legend_clues", false))


## The whole tree for the perk panel, with current ranks and availability.
func perk_catalog() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for perk in perks:
		var entry := perk.duplicate(true)
		var id := str(perk.get("id", ""))
		entry["rank"] = perk_rank(id)
		entry["available"] = can_buy(id)
		out.append(entry)
	return out


func _recompute() -> void:
	contract_slots = int(effects().get("contract_slots", 0))


func to_dict() -> Dictionary:
	return {
		"ranks": ranks.duplicate(true),
		"respec_count": respec_count,
	}


func from_dict(data: Dictionary) -> void:
	ranks = SimModule.copy_dict(data.get("ranks", {}))
	respec_count = int(data.get("respec_count", 0))
	_recompute()

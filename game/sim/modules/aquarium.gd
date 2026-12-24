class_name SimAquarium
extends SimModule
## Trophy Aquarium (PLAN §12.3, M14 #81):
## - 3 starter tanks, upgradeable to 12 (3 -> 6 -> 9 -> 12)
## - Stocked with live fish delivered via the live-well (alive == true crates)
## - Trophy wall mounts caught legendaries (never bore visitors)
## - Visitors/day formula: rarity, morphs, freshness (boredom decay), care,
##   town restoration, reputation, weather, season
## - Daily ticket revenue + gentle reputation gain, tracked for finances
## - Upkeep job: manual tend OR automatic by hired Processor/Cook.

const MIN_TANKS: int = 3
const MAX_TANKS: int = 12
const UPGRADE_COSTS: Dictionary = {
	3: 250.0,  # 3 -> 6
	6: 600.0,  # 6 -> 9
	9: 1200.0, # 9 -> 12
}
const TEND_COST: float = 8.0
const MAX_HISTORY: int = 14
const RARITY_SCORE := {
	"common": 1.0,
	"uncommon": 2.0,
	"rare": 3.8,
	"epic": 6.0,
	"legendary": 10.0,
}
const SEASON_VISITOR_MULT := {
	"spring": 1.05,
	"summer": 1.35,
	"autumn": 0.95,
	"winter": 0.72,
}

## Number of display tanks unlocked (3, 6, 9, or 12).
var tank_capacity: int = MIN_TANKS
## Array of Dictionaries (length <= tank_capacity); empty dict {} = empty tank.
var tanks: Array[Dictionary] = []
## Mounted legendary trophies: [{species_id, species_name, weight_kg, length_cm, morph, day_mounted}]
var trophies: Array[Dictionary] = []
## Water cleanliness & fish feeding meter (0..100).
var care_pct: float = 100.0
## Finances tracking.
var daily_visitors: int = 0
var daily_income: float = 0.0
var total_visitors: int = 0
var total_income: float = 0.0
## Recent days: [{day, visitors, income, care_pct, weather}]
var history: Array[Dictionary] = []


func module_id() -> String:
	return "aquarium"


func is_open() -> bool:
	var s := sim()
	if s == null:
		return false
	return s.home.layout.has_building("aquarium") or s.town.is_open("aquarium")


func _ensure_tank_slots() -> void:
	while tanks.size() < tank_capacity:
		tanks.append({})
	if tanks.size() > tank_capacity:
		tanks.resize(tank_capacity)


func get_next_upgrade_cost() -> float:
	if tank_capacity >= MAX_TANKS:
		return 0.0
	return float(UPGRADE_COSTS.get(tank_capacity, 1200.0))


func upgrade_tanks() -> Dictionary:
	var s := sim()
	if s == null:
		return {"ok": false, "reason": "No harbor."}
	if not is_open():
		return {"ok": false, "reason": "Build the Aquarium first (Tier 3 plot)."}
	if tank_capacity >= MAX_TANKS:
		return {"ok": false, "reason": Loc.f("Already at maximum %d tanks.", MAX_TANKS)}
	var cost := get_next_upgrade_cost()
	if s.company.money < cost:
		return {"ok": false, "reason": Loc.f("Need $%.0f to add 3 more tanks.", cost)}
	s.company.add_money(-cost)
	tank_capacity = mini(MAX_TANKS, tank_capacity + 3)
	_ensure_tank_slots()
	s.aquarium_updated.emit()
	s.upgrades_changed.emit()
	return {"ok": true, "capacity": tank_capacity, "cost": cost}


## Freshness factor (1.0 when newly placed, gently decays after 14 days as visitors get bored).
func fish_freshness(tank: Dictionary) -> float:
	if tank.is_empty():
		return 0.0
	var days := int(tank.get("days_in_tank", 0))
	var morph := str(tank.get("morph", "normal"))
	var is_rare_morph := morph != "" and morph != "normal"
	var grace := 24 if is_rare_morph else 14
	if days <= grace:
		return 1.0
	var stale_floor := 0.65 if is_rare_morph else 0.45
	var decay := float(days - grace) / 28.0
	return clampf(1.0 - decay * (1.0 - stale_floor), stale_floor, 1.0)


func tank_appeal(tank: Dictionary) -> float:
	if tank.is_empty():
		return 0.0
	var rarity := str(tank.get("rarity", "common"))
	var base := float(RARITY_SCORE.get(rarity, 1.0))
	var morph := str(tank.get("morph", "normal"))
	var morph_mult := float(CatchResult.MORPH_MULT.get(morph, 1.0))
	return base * morph_mult * fish_freshness(tank)


func filled_tank_count() -> int:
	var n := 0
	for t: Dictionary in tanks:
		if not t.is_empty():
			n += 1
	return n


func has_auto_keeper() -> bool:
	var s := sim()
	if s == null or s.home.crew == null:
		return false
	for m: Dictionary in s.home.crew.hired_staff:
		var role := str(m.get("role", ""))
		if role in ["processor", "cook"] and not s.home.crew.is_at_sea(str(m.get("id", ""))):
			return true
	return false


func tend_tanks() -> Dictionary:
	var s := sim()
	if s == null:
		return {"ok": false, "reason": "No harbor."}
	if not is_open():
		return {"ok": false, "reason": "Build the Aquarium first."}
	if care_pct >= 99.5:
		return {"ok": false, "reason": "Tanks are already spotless and fed."}
	if s.company.money < TEND_COST:
		return {"ok": false, "reason": Loc.f("Need $%.0f for feed and filter salt.", TEND_COST)}
	s.company.add_money(-TEND_COST)
	care_pct = 100.0
	s.aquarium_updated.emit()
	return {"ok": true, "cost": TEND_COST, "care_pct": care_pct}


## Stocks or swaps one tank using one fish from an alive=true cold-store crate.
func stock_tank(tank_index: int, crate_id: int) -> Dictionary:
	var s := sim()
	if s == null:
		return {"ok": false, "reason": "No harbor."}
	if not is_open():
		return {"ok": false, "reason": "Build the Aquarium first."}
	_ensure_tank_slots()
	if tank_index < 0 or tank_index >= tank_capacity:
		return {"ok": false, "reason": "Invalid tank slot."}
	var idx := SimInventory.find_item_index(s.home.inventory.cold_store, crate_id)
	if idx < 0:
		return {"ok": false, "reason": "Crate not found in Cold Store."}
	var crate: Dictionary = s.home.inventory.cold_store[idx]
	if not bool(crate.get("alive", false)):
		return {"ok": false, "reason": "Fish must arrive alive (install the Live Well boat part)."}

	var sp_id := str(crate.get("species_id", ""))
	var sp := s.species_db.get_by_id(sp_id)
	var rarity := SpeciesDB.rarity_of(sp) if not sp.is_empty() else "common"
	var qty := int(crate.get("qty", 1))
	var per_w := float(crate.get("weight_kg", 1.0)) / float(maxi(1, qty))
	var length_cm := CatchResult.length_for_weight(sp, per_w) if not sp.is_empty() else 30.0
	if qty <= 1:
		s.home.inventory.cold_store.remove_at(idx)
	else:
		crate["qty"] = qty - 1
		crate["weight_kg"] = maxf(0.01, snappedf(float(crate.get("weight_kg", per_w)) - per_w, 0.01))

	var entry := {
		"species_id": sp_id,
		"species_name": str(crate.get("species_name", sp_id)),
		"rarity": rarity,
		"morph": str(crate.get("morph", "normal")),
		"weight_kg": snappedf(per_w, 0.01),
		"length_cm": snappedf(length_cm, 0.1),
		"days_in_tank": 0,
		"day_stocked": s.calendar.total_days,
	}
	var swapped := not (tanks[tank_index] as Dictionary).is_empty()
	tanks[tank_index] = entry
	s.aquarium_updated.emit()
	s.upgrades_changed.emit()
	return {"ok": true, "swapped": swapped, "entry": entry, "tank_index": tank_index}


func release_tank(tank_index: int) -> Dictionary:
	_ensure_tank_slots()
	if tank_index < 0 or tank_index >= tank_capacity:
		return {"ok": false, "reason": "Invalid tank slot."}
	if (tanks[tank_index] as Dictionary).is_empty():
		return {"ok": false, "reason": "Tank is already empty."}
	tanks[tank_index] = {}
	var s := sim()
	if s != null:
		s.aquarium_updated.emit()
	return {"ok": true}


func mount_trophy(entry: Dictionary) -> bool:
	var sp_id := str(entry.get("species_id", ""))
	if sp_id == "":
		return false
	for existing: Dictionary in trophies:
		if str(existing.get("species_id", "")) == sp_id:
			if float(entry.get("weight_kg", 0.0)) > float(existing.get("weight_kg", 0.0)):
				existing["weight_kg"] = float(entry.get("weight_kg", 0.0))
				existing["length_cm"] = float(entry.get("length_cm", 0.0))
				existing["morph"] = str(entry.get("morph", "normal"))
				if sim() != null:
					sim().aquarium_updated.emit()
				return true
			return false
	var s := sim()
	trophies.append({
		"species_id": sp_id,
		"species_name": str(entry.get("species_name", sp_id)),
		"weight_kg": snappedf(float(entry.get("weight_kg", 0.0)), 0.01),
		"length_cm": snappedf(float(entry.get("length_cm", 0.0)), 0.1),
		"morph": str(entry.get("morph", "normal")),
		"day_mounted": s.calendar.total_days if s != null else 0,
	})
	if s != null:
		s.aquarium_updated.emit()
	return true


## Projected visitors and ticket income for today (pure read).
func forecast_visitors() -> Dictionary:
	var s := sim()
	if s == null or not is_open():
		return {"visitors": 0, "ticket_price": 0.0, "income": 0.0, "appeal": 0.0, "rep_gain": 0.0}
	var appeal := 0.0
	for t: Dictionary in tanks:
		appeal += tank_appeal(t)
	var trophy_bonus := float(trophies.size()) * 6.5
	var total_appeal := appeal + trophy_bonus
	if total_appeal <= 0.0:
		return {"visitors": 0, "ticket_price": 6.0, "income": 0.0, "appeal": 0.0, "rep_gain": 0.0}
	var care_mult := lerpf(0.35, 1.0, clampf(care_pct / 100.0, 0.0, 1.0))
	var town_mult := 1.0 + float(s.town.open_count()) * 0.08 if s.town != null else 1.0
	var rep_mult := 0.8 + (s.company.reputation / SimCompany.MAX_REPUTATION) * 0.8
	var weather_mult := s.weather.get_visitor_mult() if s.weather != null else 1.0
	var season_mult := float(SEASON_VISITOR_MULT.get(s.calendar.get_season(), 1.0))
	var raw_visitors := (2.0 + total_appeal * 1.45) * care_mult * town_mult * rep_mult * weather_mult * season_mult
	var visitors := maxi(1, int(round(raw_visitors)))
	var ticket_price := snappedf(clampf(6.0 + total_appeal * 0.14, 6.0, 12.0), 0.5)
	var income := snappedf(float(visitors) * ticket_price, 0.01)
	var rep_gain := snappedf(clampf(total_appeal * 0.0012 * care_mult, 0.0, 0.025), 0.001)
	return {
		"visitors": visitors,
		"ticket_price": ticket_price,
		"income": income,
		"appeal": snappedf(total_appeal, 0.1),
		"rep_gain": rep_gain,
	}


func get_live_crates() -> Array[Dictionary]:
	var s := sim()
	var out: Array[Dictionary] = []
	if s == null or s.home.inventory == null:
		return out
	for c: Dictionary in s.home.inventory.cold_store:
		if bool(c.get("alive", false)):
			out.append(c)
	return out


func tick_day() -> void:
	var s := sim()
	if s == null or not is_open():
		daily_visitors = 0
		daily_income = 0.0
		return
	_ensure_tank_slots()
	# Age stocked fish (boredom clock).
	for t: Dictionary in tanks:
		if not t.is_empty():
			t["days_in_tank"] = int(t.get("days_in_tank", 0)) + 1

	# Upkeep: hired Processor or Cook automatically feeds & cleans the tanks.
	var filled := filled_tank_count()
	if has_auto_keeper():
		care_pct = minf(100.0, care_pct + 20.0)
	elif filled > 0:
		care_pct = maxf(0.0, care_pct - (6.0 + float(filled) * 1.2))

	var fc := forecast_visitors()
	daily_visitors = int(fc["visitors"])
	daily_income = float(fc["income"])
	if daily_income > 0.0:
		s.company.add_money(daily_income)
		total_income = snappedf(total_income + daily_income, 0.01)
		total_visitors += daily_visitors
		var rep_gain := float(fc["rep_gain"])
		if rep_gain > 0.0:
			s.company.add_reputation(rep_gain * s.company.reputation_room())
		history.append({
			"day": s.calendar.total_days,
			"visitors": daily_visitors,
			"income": daily_income,
			"care_pct": snappedf(care_pct, 1.0),
			"weather": s.weather.get_state_name() if s.weather != null else "Clear",
		})
		while history.size() > MAX_HISTORY:
			history.pop_front()
		s.aquarium_updated.emit()


func to_dict() -> Dictionary:
	_ensure_tank_slots()
	return {
		"tank_capacity": tank_capacity,
		"tanks": tanks.duplicate(true),
		"trophies": trophies.duplicate(true),
		"care_pct": care_pct,
		"daily_visitors": daily_visitors,
		"daily_income": daily_income,
		"total_visitors": total_visitors,
		"total_income": total_income,
		"history": history.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	tank_capacity = clampi(int(data.get("tank_capacity", MIN_TANKS)), MIN_TANKS, MAX_TANKS)
	tanks = SimModule.copy_dict_array(data.get("tanks", []))
	_ensure_tank_slots()
	trophies = SimModule.copy_dict_array(data.get("trophies", []))
	care_pct = clampf(float(data.get("care_pct", 100.0)), 0.0, 100.0)
	daily_visitors = int(data.get("daily_visitors", 0))
	daily_income = float(data.get("daily_income", 0.0))
	total_visitors = int(data.get("total_visitors", 0))
	total_income = float(data.get("total_income", 0.0))
	history = SimModule.copy_dict_array(data.get("history", []))

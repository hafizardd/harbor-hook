class_name SimEcology
extends SimModule
## Per-ground, per-species fish stock ecology (PLAN §12.2, M14 #79):
## - Logistic regrowth daily: stock += r * stock * (1 - stock / 100)
## - Catches remove stock (crew trips heavier, hand fishing lighter)
## - Low stock shrinks hauls, fish sizes and rare spawns; < 8% makes species absent
## - Resting a ground (no trips for 30 days) doubles regrowth rate (x2)
## - Feeds Sea Health ending meter in SimStory.get_ending_meters().

const MAX_STOCK: float = 100.0
const MIN_SEED_FLOOR: float = 2.0
const ABSENT_THRESHOLD: float = 8.0
const REST_DAYS_THRESHOLD: int = 30

## Regrowth rate r per day by rarity (sardine fast, ling/rare slow).
const RARITY_REGROWTH := {
	"common": 0.09,
	"uncommon": 0.06,
	"rare": 0.035,
	"epic": 0.025,
	"legendary": 0.015,
}
## Specific overrides for iconic fast/slow species.
const SPECIES_REGROWTH := {
	"sardine": 0.11,
	"herring": 0.10,
	"mackerel": 0.085,
	"flounder": 0.075,
	"whiting": 0.08,
	"cod": 0.048,
	"haddock": 0.052,
	"ling": 0.028,
	"halibut": 0.024,
	"monkfish": 0.030,
	"tusk": 0.032,
	"bluefin_tuna": 0.026,
	"bream": 0.06,
	"wrasse": 0.065,
	"squid": 0.07,
}

## ground_id -> { species_id -> float (0..100) }
var stock: Dictionary = {}
## ground_id -> int (absolute total_days when last fished; -100 = never)
var last_fished_day: Dictionary = {}
## Total scripted depletion applied (e.g. Ch3 Northgate trawlers).
var trawler_depletion: float = 0.0
var _initialized: bool = false
var _init_ground_count: int = -1
var _regrowth_cache: Dictionary = {}
var _pot_only_cache: Dictionary = {}


func module_id() -> String:
	return "ecology"


func ensure_initialized() -> void:
	var s := sim()
	if s == null or s.home.fleet == null or s.species_db == null:
		return
	var gcount := s.home.fleet.grounds.size()
	if _initialized and _init_ground_count == gcount:
		return
	for g: Dictionary in s.home.fleet.grounds:
		var gid := str(g.get("id", ""))
		if gid == "":
			continue
		if not stock.has(gid) or typeof(stock[gid]) != TYPE_DICTIONARY:
			stock[gid] = {}
		var gmap: Dictionary = stock[gid] as Dictionary
		for sp: Dictionary in s.species_db.catchable_species(gid):
			var sp_id := str(sp.get("id", ""))
			if sp_id != "" and not gmap.has(sp_id):
				gmap[sp_id] = MAX_STOCK
		for sp: Dictionary in s.species_db.pot_species(gid):
			var sp_id := str(sp.get("id", ""))
			if sp_id != "" and not gmap.has(sp_id):
				gmap[sp_id] = MAX_STOCK
		if not last_fished_day.has(gid):
			last_fished_day[gid] = -100
	_initialized = true
	_init_ground_count = gcount


func regrowth_rate(species_id: String) -> float:
	if _regrowth_cache.has(species_id):
		return float(_regrowth_cache[species_id])
	var rate := 0.055
	if SPECIES_REGROWTH.has(species_id):
		rate = float(SPECIES_REGROWTH[species_id])
	else:
		var s := sim()
		if s != null and s.species_db != null:
			var sp := s.species_db.get_by_id(species_id)
			if not sp.is_empty():
				if sp.has("regrowth_rate"):
					rate = clampf(float(sp["regrowth_rate"]), 0.01, 0.25)
				else:
					var rar := SpeciesDB.rarity_of(sp)
					rate = float(RARITY_REGROWTH.get(rar, 0.055))
	_regrowth_cache[species_id] = rate
	return rate


func _is_pot_only(sp_id: String) -> bool:
	if _pot_only_cache.has(sp_id):
		return bool(_pot_only_cache[sp_id])
	var val := SpeciesDB.is_pot_only(sim().species_db.get_by_id(sp_id))
	_pot_only_cache[sp_id] = val
	return val


func get_stock(ground_id: String, species_id: String) -> float:
	ensure_initialized()
	if not stock.has(ground_id):
		return MAX_STOCK
	var gmap: Dictionary = stock[ground_id] as Dictionary
	if not gmap.has(species_id):
		return MAX_STOCK
	return clampf(float(gmap[species_id]), 0.0, MAX_STOCK)


func set_stock(ground_id: String, species_id: String, value: float) -> void:
	ensure_initialized()
	if not stock.has(ground_id):
		stock[ground_id] = {}
	(stock[ground_id] as Dictionary)[species_id] = clampf(value, 0.0, MAX_STOCK)


## Returns sorted list of {species_id, species_name, stock, absent, regrowth_rate, rarity} for UI.
func get_ground_stocks(ground_id: String) -> Array[Dictionary]:
	ensure_initialized()
	var s := sim()
	var out: Array[Dictionary] = []
	if s == null or s.species_db == null:
		return out
	var gmap: Dictionary = stock.get(ground_id, {}) as Dictionary
	for sp: Dictionary in s.species_db.catchable_species(ground_id) + s.species_db.pot_species(ground_id):
		var sp_id := str(sp.get("id", ""))
		var val := clampf(float(gmap.get(sp_id, MAX_STOCK)), 0.0, MAX_STOCK)
		out.append({
			"species_id": sp_id,
			"species_name": str(sp.get("name", sp_id)),
			"stock": snappedf(val, 0.1),
			"absent": val < ABSENT_THRESHOLD,
			"regrowth_rate": regrowth_rate(sp_id),
			"rarity": SpeciesDB.rarity_of(sp),
		})
	return out


## Fish only: crab and lobster have their own stock and never change a boat's haul.
func get_ground_stock_avg(ground_id: String) -> float:
	ensure_initialized()
	if not stock.has(ground_id):
		return MAX_STOCK
	var gmap: Dictionary = stock[ground_id] as Dictionary
	var total := 0.0
	var count := 0
	for sp_id: Variant in gmap:
		if _is_pot_only(str(sp_id)):
			continue
		total += clampf(float(gmap[sp_id]), 0.0, MAX_STOCK)
		count += 1
	return MAX_STOCK if count == 0 else snappedf(total / float(count), 0.1)


func get_days_since_fished(ground_id: String) -> int:
	ensure_initialized()
	var s := sim()
	var today := s.calendar.total_days if s != null else 0
	var last := int(last_fished_day.get(ground_id, -100))
	if last < 0:
		# Never fished: count from career start if beyond 30, or treat as rested only if actually rested.
		return REST_DAYS_THRESHOLD if today >= REST_DAYS_THRESHOLD else today
	return maxi(0, today - last)


func is_resting(ground_id: String) -> bool:
	return get_days_since_fished(ground_id) >= REST_DAYS_THRESHOLD


func is_species_absent(ground_id: String, species_id: String) -> bool:
	return get_stock(ground_id, species_id) < ABSENT_THRESHOLD


## Average stock across all currently available grounds (0..100). Feeds Ending meter.
func get_sea_health() -> float:
	ensure_initialized()
	var s := sim()
	if s == null or s.home.fleet == null:
		return MAX_STOCK
	var avail := s.home.fleet.all_available_grounds()
	if avail.is_empty():
		return MAX_STOCK
	var sum := 0.0
	for g: Dictionary in avail:
		sum += get_ground_stock_avg(str(g.get("id", "")))
	return snappedf(sum / float(avail.size()), 0.1)


## Multiplier for trip haul yield based on average ground stock (healthy >= 70% = 1.0).
func get_haul_mult(ground_id: String) -> float:
	var avg := get_ground_stock_avg(ground_id)
	if avg >= 70.0:
		return 1.0
	return clampf(0.35 + (avg / 70.0) * 0.65, 0.35, 1.0)


## Multiplier for fish length/weight when stock is strained (healthy >= 70% = 1.0).
func get_size_mult(ground_id: String) -> float:
	var avg := get_ground_stock_avg(ground_id)
	if avg >= 70.0:
		return 1.0
	return clampf(0.72 + (avg / 70.0) * 0.28, 0.72, 1.0)


## Multiplier for rare/epic spawn odds when stock is strained.
func get_rare_spawn_mult(ground_id: String) -> float:
	var avg := get_ground_stock_avg(ground_id)
	if avg >= 70.0:
		return 1.0
	return clampf(0.15 + (avg / 70.0) * 0.85, 0.15, 1.0)


## Records catch pressure on a ground. Crew net trips deplete significantly faster than hand fishing.
func record_catch(ground_id: String, species_id: String, qty: int = 1, weight_kg: float = 0.0, is_hand: bool = false) -> void:
	if ground_id == "" or species_id == "":
		return
	ensure_initialized()
	if not stock.has(ground_id):
		return
	var gmap: Dictionary = stock[ground_id] as Dictionary
	if not gmap.has(species_id):
		return
	var s := sim()
	var today := s.calendar.total_days if s != null else 0
	last_fished_day[ground_id] = today
	# Heavy commercial trip pressure removes ~1.8-4.5% per fish (weighted so repeated farming hurts visibly).
	var pressure := 0.0
	if is_hand:
		pressure = maxf(0.35, float(qty) * 0.35 + weight_kg * 0.12)
	else:
		pressure = maxf(1.5, float(qty) * 2.4 + weight_kg * 0.55)
	var cur := float(gmap[species_id])
	gmap[species_id] = clampf(cur - pressure, MIN_SEED_FLOOR, MAX_STOCK)


## Pots lower their own species' stock. They do not count as fishing the
## ground, so it can still rest.
func record_pot_catch(ground_id: String, species_id: String, pressure: float) -> void:
	set_stock(ground_id, species_id, maxf(get_stock(ground_id, species_id) - pressure, MIN_SEED_FLOOR))


## Scripted depletion hook (e.g. Ch3 Northgate trawlers on Outer Shelf).
func apply_scripted_depletion(ground_id: String, amount_pct: float) -> void:
	ensure_initialized()
	if not stock.has(ground_id):
		return
	var gmap: Dictionary = stock[ground_id] as Dictionary
	for sp_id: Variant in gmap.keys():
		var cur := float(gmap[sp_id])
		gmap[sp_id] = clampf(cur - amount_pct, MIN_SEED_FLOOR, MAX_STOCK)
	trawler_depletion += maxf(0.0, amount_pct)


## Daily logistic regrowth: stock += r_eff * stock * (1 - stock / 100).
## Resting (no trips for >= 30 days) doubles regrowth speed (x2).
func tick_day() -> void:
	ensure_initialized()
	var s := sim()
	var today := s.calendar.total_days if s != null else 0
	for gid: Variant in stock:
		var g_id := str(gid)
		var last := int(last_fished_day.get(g_id, -100))
		var rested := (last >= 0 and (today - last) >= REST_DAYS_THRESHOLD) or (last < 0 and today >= REST_DAYS_THRESHOLD)
		var mult := 2.0 if rested else 1.0
		var gmap: Dictionary = stock[gid] as Dictionary
		for sp_id: Variant in gmap:
			var cur := float(gmap[sp_id])
			if cur >= MAX_STOCK:
				continue
			if cur < MIN_SEED_FLOOR:
				cur = MIN_SEED_FLOOR
			var r := regrowth_rate(str(sp_id)) * mult
			var delta := r * cur * (1.0 - cur / MAX_STOCK)
			gmap[sp_id] = clampf(cur + delta, MIN_SEED_FLOOR, MAX_STOCK)


## Short ecology note for trip reports.
func status_summary(ground_id: String) -> String:
	var avg := get_ground_stock_avg(ground_id)
	if avg < 40.0:
		return Loc.f("Overfished (%.0f%% stock): small hauls; rest this ground to recover.", avg)
	if avg < 70.0:
		return Loc.f("Strained stock (%.0f%%): lighter catch and fewer rares.", avg)
	if is_resting(ground_id):
		return Loc.f("Thriving rested waters (%.0f%% stock).", avg)
	return Loc.f("Healthy stock (%.0f%%).", avg)


func to_dict() -> Dictionary:
	return {
		"stock": stock.duplicate(true),
		"last_fished_day": last_fished_day.duplicate(true),
		"trawler_depletion": trawler_depletion,
	}


func from_dict(data: Dictionary) -> void:
	stock.clear()
	last_fished_day.clear()
	_initialized = false
	_init_ground_count = -1
	trawler_depletion = float(data.get("trawler_depletion", 0.0))
	var raw_stock: Variant = data.get("stock", {})
	if typeof(raw_stock) == TYPE_DICTIONARY:
		for gid: Variant in (raw_stock as Dictionary).keys():
			var g_id := str(gid)
			var raw_map: Variant = (raw_stock as Dictionary)[gid]
			if typeof(raw_map) == TYPE_DICTIONARY:
				var cleaned := {}
				for sp_id: Variant in (raw_map as Dictionary).keys():
					cleaned[str(sp_id)] = clampf(float((raw_map as Dictionary)[sp_id]), 0.0, MAX_STOCK)
				stock[g_id] = cleaned
	var raw_days: Variant = data.get("last_fished_day", {})
	if typeof(raw_days) == TYPE_DICTIONARY:
		for gid: Variant in (raw_days as Dictionary).keys():
			last_fished_day[str(gid)] = int((raw_days as Dictionary)[gid])
	ensure_initialized()

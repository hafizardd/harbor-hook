class_name HarborSim
extends RefCounted
## Plain-data Harbor Hook management simulation (no Node dependencies).
## Owns calendar, trip pipeline, spoil clock, market demand & buyer saturation,
## smoking/processing, and trip/sale reports.

signal day_advanced(day_info: Dictionary)
signal trip_updated(trip: Dictionary)
signal catch_landed(crates: Array[Dictionary])
signal spoil_occurred(events: Array[Dictionary])
signal sale_completed(report: Dictionary)
signal staff_changed(hired: Array[Dictionary])
signal upgrades_changed
signal event_triggered(event_data: Dictionary)
signal festival_ready(rivals: Array[Dictionary])
signal year_completed(summary: Dictionary)

const SCHEMA_VERSION: int = 1
const DEFAULT_SAVE_PATH := "user://harbor_save_v1.json"
const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
const DAYS_PER_SEASON: int = 30
const GRADE_ORDER: Array[String] = ["A", "B", "C", "D"]
const GRADE_MULT := {"A": 1.25, "B": 1.00, "C": 0.72, "D": 0.45}

var species_db: SpeciesDB
var grounds: Array[Dictionary] = []
var buyers: Array[Dictionary] = []
var staff_pool: Array[Dictionary] = []
var events_pool: Array[Dictionary] = []
var festival_rivals: Array[Dictionary] = []
var _grounds_by_id: Dictionary = {}
var _buyers_by_id: Dictionary = {}
var _staff_by_id: Dictionary = {}
var _rng := RandomNumberGenerator.new()

# Calendar
var total_days: int = 0
var year: int = 1
var season_index: int = 0
var day_of_season: int = 1

# Company state
var money: float = 220.0
var reputation: float = 0.6
var know_how: int = 0
var daily_overhead: float = 6.0
var cold_store_level: int = 1
var smoker_unlocked: bool = false
var net_loft_level: int = 1
var crew_skill: float = 0.68
var hired_staff: Array[Dictionary] = []
var player_name: String = "Skipper"
var player_look: String = "oilskin" # oilskin | knit | captain
var trips_launched: int = 0
var crates_smoked: int = 0
var festival_wins: int = 0
var festival_entries: int = 0
var pending_event: Dictionary = {}
var autosave_enabled: bool = false
var _days_since_event: int = 0

# Market & saturation
var demand: Dictionary = {} # species_id -> float
var buyer_pressure: Dictionary = {} # buyer_id -> float

# Pipeline & inventory
var _next_id: int = 1
var active_trip: Dictionary = {}
var cold_store: Array[Dictionary] = []
var processing_batches: Array[Dictionary] = []
var smoked_stock: Array[Dictionary] = []
var discovered_species: Dictionary = {}
var sale_history: Array[Dictionary] = []


func _init(seed_val: int = 2026) -> void:
	_rng.seed = seed_val
	species_db = SpeciesDB.new()
	_load_json_list("res://data/grounds.json", "grounds", grounds, _grounds_by_id)
	_load_json_list("res://data/buyers.json", "buyers", buyers, _buyers_by_id)
	_load_json_list("res://data/staff.json", "staff", staff_pool, _staff_by_id)
	_load_events_data()
	_init_market()


func _load_events_data() -> void:
	events_pool.clear()
	festival_rivals.clear()
	var path := "res://data/events.json"
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for ev in parsed.get("events", []):
		if typeof(ev) == TYPE_DICTIONARY:
			events_pool.append(ev)
	for rv in parsed.get("festival_rivals", []):
		if typeof(rv) == TYPE_DICTIONARY:
			festival_rivals.append(rv)


func _load_json_list(path: String, key: String, out_list: Array[Dictionary], out_map: Dictionary) -> void:
	out_list.clear()
	out_map.clear()
	if not FileAccess.file_exists(path):
		push_error("HarborSim: missing data file %s" % path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has(key):
		push_error("HarborSim: invalid JSON in %s" % path)
		return
	for item in parsed[key]:
		if typeof(item) == TYPE_DICTIONARY and item.has("id"):
			out_list.append(item)
			out_map[str(item["id"])] = item


func _init_market() -> void:
	demand.clear()
	for sp in species_db.all_species():
		demand[str(sp["id"])] = snappedf(_rng.randf_range(0.92, 1.12), 0.01)
	buyer_pressure.clear()
	for b in buyers:
		buyer_pressure[str(b["id"])] = 0.0


func get_season() -> String:
	return SEASONS[season_index]


func get_date_string() -> String:
	return "Year %d, %s Day %d" % [year, get_season().capitalize(), day_of_season]


func get_spoil_interval_days() -> int:
	return 1 + cold_store_level # Level 1 = 2 days/step, Level 2 = 3 days/step


func get_buyer_saturation_mult(buyer_id: String) -> float:
	var buyer: Dictionary = _buyers_by_id.get(buyer_id, {})
	if buyer.is_empty():
		return 1.0
	var k := float(buyer.get("saturation_k", 0.25))
	var p := float(buyer_pressure.get(buyer_id, 0.0))
	return 1.0 / (1.0 + k * p)


func is_ground_unlocked(ground_id: String) -> bool:
	var g: Dictionary = _grounds_by_id.get(ground_id, {})
	if g.is_empty():
		return false
	return know_how >= int(g.get("unlock_know_how", 0))


func unlock_smoker() -> bool:
	if smoker_unlocked or money < 140.0:
		return false
	money = snappedf(money - 140.0, 0.01)
	smoker_unlocked = true
	upgrades_changed.emit()
	return true


func upgrade_cold_store() -> bool:
	if cold_store_level >= 2 or money < 160.0:
		return false
	money = snappedf(money - 160.0, 0.01)
	cold_store_level = 2
	upgrades_changed.emit()
	return true


func upgrade_net_loft() -> bool:
	if net_loft_level >= 2 or money < 120.0:
		return false
	money = snappedf(money - 120.0, 0.01)
	net_loft_level = 2
	crew_skill = minf(1.0, crew_skill + 0.08)
	upgrades_changed.emit()
	return true


func get_available_staff() -> Array[Dictionary]:
	var hired_ids: Dictionary = {}
	for s in hired_staff:
		hired_ids[str(s["id"])] = true
	var out: Array[Dictionary] = []
	for s in staff_pool:
		if not hired_ids.has(str(s["id"])):
			out.append(s)
	return out


func hire_staff(staff_id: String) -> Dictionary:
	if not _staff_by_id.has(staff_id):
		return {"ok": false, "reason": "Unknown candidate."}
	for s in hired_staff:
		if str(s["id"]) == staff_id:
			return {"ok": false, "reason": "Already hired."}
	var cand: Dictionary = _staff_by_id[staff_id]
	var cost := float(cand.get("hire_cost", 50))
	if money < cost:
		return {"ok": false, "reason": "Need $%.0f to hire %s." % [cost, cand["name"]]}
	money = snappedf(money - cost, 0.01)
	var member := cand.duplicate(true)
	member["morale"] = 0.85
	hired_staff.append(member)
	_recompute_crew_skill()
	staff_changed.emit(hired_staff)
	return {"ok": true, "member": member}


func _recompute_crew_skill() -> void:
	var best_skill := 0.68
	for s in hired_staff:
		var role := str(s.get("role", ""))
		if role == "skipper":
			best_skill = maxf(best_skill, float(s.get("skill", 0.75)))
		elif role == "deckhand":
			best_skill = minf(1.0, best_skill + 0.06)
	if net_loft_level >= 2:
		best_skill = minf(1.0, best_skill + 0.06)
	crew_skill = snappedf(best_skill, 0.01)


func get_daily_wages() -> float:
	var total := 0.0
	for s in hired_staff:
		total += float(s.get("daily_wage", 4))
	return total


func plan_trip(ground_id: String, target_species_id: String = "", skipper: String = "crew", budgets: Dictionary = {}) -> Dictionary:
	if not active_trip.is_empty():
		return {"ok": false, "reason": "A trip is already active."}
	if not _grounds_by_id.has(ground_id):
		return {"ok": false, "reason": "Unknown fishing ground."}
	if not is_ground_unlocked(ground_id):
		return {"ok": false, "reason": "Ground locked (need more know-how)."}

	var ground: Dictionary = _grounds_by_id[ground_id]
	var fuel_mult := clampf(float(budgets.get("fuel", 1.0)), 0.7, 1.4)
	var ice_mult := clampf(float(budgets.get("ice", 1.0)), 0.7, 1.4)
	var bait_mult := clampf(float(budgets.get("bait", 1.0)), 0.7, 1.4)

	var fuel_cost := float(ground.get("fuel_cost", 20)) * fuel_mult
	var ice_cost := 10.0 * ice_mult
	var bait_cost := 12.0 * bait_mult
	var total_cost := snappedf(fuel_cost + ice_cost + bait_cost, 0.01)

	if money < total_cost:
		return {"ok": false, "reason": "Not enough funds ($%.2f needed)." % total_cost}

	money = snappedf(money - total_cost, 0.01)
	active_trip = {
		"id": _next_id,
		"ground_id": ground_id,
		"ground_name": str(ground.get("name", ground_id)),
		"target_species_id": target_species_id,
		"skipper": skipper,
		"phase": "provision",
		"days_remaining": 1,
		"total_sea_days": int(ground.get("sea_days", 2)),
		"fuel_budget": fuel_mult,
		"ice_budget": ice_mult,
		"bait_budget": bait_mult,
		"total_cost": total_cost,
	}
	_next_id += 1
	trips_launched += 1
	trip_updated.emit(active_trip)
	return {"ok": true, "trip": active_trip}


func tick_day() -> Dictionary:
	total_days += 1
	day_of_season += 1
	var rolled_year := false
	if day_of_season > DAYS_PER_SEASON:
		day_of_season = 1
		season_index += 1
		if season_index >= SEASONS.size():
			season_index = 0
			year += 1
			rolled_year = true

	# Daily fixed overhead + staff wages
	money = snappedf(money - (daily_overhead + get_daily_wages()), 0.01)

	# Market demand mean reversion + daily drift
	for sp_id in demand.keys():
		var cur := float(demand[sp_id])
		var pull := (1.0 - cur) * 0.14
		var noise := _rng.randf_range(-0.07, 0.07)
		demand[sp_id] = snappedf(clampf(cur + pull + noise, 0.72, 1.38), 0.01)

	# Buyer saturation pressure decays ~10% per day
	for b_id in buyer_pressure.keys():
		var next_p := float(buyer_pressure[b_id]) * 0.90
		buyer_pressure[b_id] = 0.0 if next_p < 0.01 else snappedf(next_p, 0.001)

	# Advance spoil clock on cold-store crates
	var spoil_events := _tick_spoil_clock()

	# Advance smoking batches
	_tick_processing()

	# Advance active trip pipeline
	_tick_trip()

	# Periodic harbor events (roughly every 20 days if none pending)
	_days_since_event += 1
	if pending_event.is_empty() and _days_since_event >= 20 and not events_pool.is_empty():
		_days_since_event = 0
		var ev: Dictionary = events_pool[_rng.randi() % events_pool.size()]
		trigger_event(str(ev["id"]))

	# Yearly Harbor Festival on Autumn Day 15
	if get_season() == "autumn" and day_of_season == 15:
		festival_ready.emit(get_festival_rivals())

	# Year-end review on rollover
	if rolled_year:
		year_completed.emit(get_year_summary(year - 1))

	# Weekly autosave when enabled at runtime
	if autosave_enabled and (total_days % 7 == 0):
		save_to_file()

	var info := {
		"total_days": total_days,
		"year": year,
		"season": get_season(),
		"day_of_season": day_of_season,
		"money": money,
		"spoil_events": spoil_events,
	}
	day_advanced.emit(info)
	return info


func _tick_spoil_clock() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var interval := get_spoil_interval_days()
	var kept: Array[Dictionary] = []

	for crate in cold_store:
		crate["days_in_store"] = int(crate["days_in_store"]) + 1
		crate["days_until_spoil"] = int(crate["days_until_spoil"]) - 1
		if int(crate["days_until_spoil"]) <= 0:
			var g_idx := GRADE_ORDER.find(str(crate["grade"]))
			if g_idx >= 0 and g_idx < GRADE_ORDER.size() - 1:
				var old_g := str(crate["grade"])
				crate["grade"] = GRADE_ORDER[g_idx + 1]
				crate["days_until_spoil"] = interval
				events.append({"id": crate["id"], "species": crate["species_name"], "from": old_g, "to": crate["grade"]})
				kept.append(crate)
			else:
				events.append({"id": crate["id"], "species": crate["species_name"], "from": "D", "to": "spoiled"})
		else:
			kept.append(crate)

	cold_store = kept
	if not events.is_empty():
		spoil_occurred.emit(events)
	return events


func _tick_processing() -> void:
	if processing_batches.is_empty():
		return
	var remaining: Array[Dictionary] = []
	for batch in processing_batches:
		batch["days_remaining"] = int(batch["days_remaining"]) - 1
		if int(batch["days_remaining"]) <= 0:
			smoked_stock.append({
				"id": _next_id,
				"species_id": batch["species_id"],
				"species_name": batch["species_name"],
				"qty": batch["qty"],
				"weight_kg": batch["weight_kg"],
				"grade": batch["grade"],
				"base_price": batch["base_price"],
				"cost_basis": batch["cost_basis"],
			})
			_next_id += 1
		else:
			remaining.append(batch)
	processing_batches = remaining


func _tick_trip() -> void:
	if active_trip.is_empty():
		return
	active_trip["days_remaining"] = int(active_trip["days_remaining"]) - 1
	if int(active_trip["days_remaining"]) > 0:
		trip_updated.emit(active_trip)
		return

	if str(active_trip["phase"]) == "provision":
		active_trip["phase"] = "at_sea"
		active_trip["days_remaining"] = int(active_trip["total_sea_days"])
		trip_updated.emit(active_trip)
	elif str(active_trip["phase"]) == "at_sea":
		var finished := active_trip.duplicate(true)
		active_trip.clear()
		var res := _resolve_crew_trip(finished)
		ingest_catch_result(res, float(finished.get("total_cost", 0.0)))
		trip_updated.emit({})


func _resolve_crew_trip(trip: Dictionary) -> CatchResult:
	var ground: Dictionary = _grounds_by_id.get(str(trip["ground_id"]), grounds[0])
	var res := CatchResult.new()
	res.location = str(trip["ground_id"])
	res.season = get_season()
	res.auto_fished = (str(trip["skipper"]) != "owner")

	var pool: Array[Dictionary] = []
	for band in ground.get("bands", ["shallow"]):
		for sp in species_db.filter(str(band), get_season(), not res.auto_fished):
			pool.append(sp)
	if pool.is_empty():
		pool = species_db.filter("shallow", "", not res.auto_fished)

	var base_yield := float(ground.get("base_yield", 5))
	var bait_mult := float(trip.get("bait_budget", 1.0))
	var skill_mult := 1.15 if str(trip["skipper"]) == "owner" else (0.75 + crew_skill * 0.45)
	var haul_count := maxi(2, int(round(base_yield * bait_mult * skill_mult * _rng.randf_range(0.85, 1.15))))

	var ice_bonus := (float(trip.get("ice_budget", 1.0)) - 1.0) * 0.25
	var base_acc := (0.86 if str(trip["skipper"]) == "owner" else (0.58 + crew_skill * 0.22)) + ice_bonus

	var target_id := str(trip.get("target_species_id", ""))
	for _i in range(haul_count):
		var sp: Dictionary
		if target_id != "" and _rng.randf() < 0.55 and not species_db.get_by_id(target_id).is_empty():
			sp = species_db.get_by_id(target_id)
		else:
			sp = pool[_rng.randi() % pool.size()]
		res.bait_used += 1
		res.add_catch(sp, clampf(base_acc + _rng.randf_range(-0.10, 0.08), 0.35, 0.96), not res.auto_fished, _rng)

	return res


func ingest_catch_result(result: CatchResult, cost_basis: float = 0.0) -> Array[Dictionary]:
	if result == null or result.catches.is_empty():
		return []

	# Group catches by (species_id, grade) into clean cold-store crates
	var grouped: Dictionary = {}
	for c in result.catches:
		var sp_id := str(c["species_id"])
		var grade := str(c["grade"])
		var key := sp_id + "|" + grade
		if not grouped.has(key):
			grouped[key] = {
				"species_id": sp_id,
				"species_name": str(c["species_name"]),
				"grade": grade,
				"qty": 0,
				"weight_kg": 0.0,
				"base_price": int(c["base_price"]),
				"hand_caught": bool(c.get("hand_caught", false)),
			}
		grouped[key]["qty"] = int(grouped[key]["qty"]) + 1
		grouped[key]["weight_kg"] = snappedf(float(grouped[key]["weight_kg"]) + float(c["weight_kg"]), 0.01)

		if not discovered_species.has(sp_id):
			discovered_species[sp_id] = true
			know_how += 3 if bool(c.get("hand_caught", false)) else 1

	know_how += 1
	var total_fish := maxf(1.0, float(result.catches.size()))
	var new_crates: Array[Dictionary] = []
	for g in grouped.values():
		var share_cost := snappedf(cost_basis * (float(g["qty"]) / total_fish), 0.01)
		var crate := {
			"id": _next_id,
			"species_id": g["species_id"],
			"species_name": g["species_name"],
			"qty": g["qty"],
			"weight_kg": g["weight_kg"],
			"grade": g["grade"],
			"days_in_store": 0,
			"days_until_spoil": get_spoil_interval_days(),
			"base_price": g["base_price"],
			"hand_caught": g["hand_caught"],
			"cost_basis": share_cost,
		}
		_next_id += 1
		cold_store.append(crate)
		new_crates.append(crate)

	catch_landed.emit(new_crates)
	return new_crates


func start_smoking(crate_id: int) -> Dictionary:
	if not smoker_unlocked:
		return {"ok": false, "reason": "Smoker not unlocked ($140)."}
	var idx := _find_item_index(cold_store, crate_id)
	if idx < 0:
		return {"ok": false, "reason": "Crate not found in cold store."}
	var fee := 4.0
	if money < fee:
		return {"ok": false, "reason": "Need $4 for smoking wood & salt."}

	var crate: Dictionary = cold_store[idx]
	cold_store.remove_at(idx)
	money = snappedf(money - fee, 0.01)
	var batch := crate.duplicate(true)
	batch["days_remaining"] = 1
	batch["cost_basis"] = snappedf(float(batch.get("cost_basis", 0.0)) + fee, 0.01)
	processing_batches.append(batch)
	crates_smoked += 1
	return {"ok": true, "batch": batch}


func quote_sale(item_id: int, buyer_id: String, is_smoked: bool = false) -> Dictionary:
	var list := smoked_stock if is_smoked else cold_store
	var idx := _find_item_index(list, item_id)
	if idx < 0:
		return {"ok": false, "reason": "Item not found."}
	if not _buyers_by_id.has(buyer_id):
		return {"ok": false, "reason": "Unknown buyer."}

	var item: Dictionary = list[idx]
	var buyer: Dictionary = _buyers_by_id[buyer_id]
	var min_rep := float(buyer.get("min_reputation", 0.0))
	if reputation < min_rep:
		return {"ok": false, "reason": "Requires %.1f★ reputation." % min_rep}

	var min_grade := str(buyer.get("min_grade", "D"))
	if not is_smoked and GRADE_ORDER.find(str(item["grade"])) > GRADE_ORDER.find(min_grade):
		return {"ok": false, "reason": "%s requires Grade %s or better." % [buyer["name"], min_grade]}

	var sp_id := str(item["species_id"])
	var base_p := float(item["base_price"])
	var d_mult := float(demand.get(sp_id, 1.0))
	var s_mult := get_buyer_saturation_mult(buyer_id)
	var g_mult := 1.60 if is_smoked else float(GRADE_MULT.get(str(item["grade"]), 1.0))
	var b_mult := float(buyer.get("price_mult", 1.0)) * (float(buyer.get("smoked_bonus", 1.0)) if is_smoked else 1.0)
	var comm_rate := float(buyer.get("commission", 0.0))

	var qty := int(item["qty"])
	var unit_gross := base_p * d_mult * s_mult * g_mult * b_mult
	var gross := snappedf(unit_gross * float(qty), 0.01)
	var commission := snappedf(gross * comm_rate, 0.01)
	var net := snappedf(gross - commission, 0.01)
	var cost_basis := float(item.get("cost_basis", 0.0))
	var profit := snappedf(net - cost_basis, 0.01)

	var why: Array[String] = []
	if is_smoked:
		why.append("Smoked stock: +45% base value & no spoilage")
	else:
		why.append("Grade %s: ×%.2f" % [item["grade"], g_mult])
	if d_mult >= 1.08:
		why.append("High %s demand (+%d%%)" % [item["species_name"], int(round((d_mult - 1.0) * 100))])
	elif d_mult <= 0.92:
		why.append("Soft %s demand (%d%%)" % [item["species_name"], int(round((d_mult - 1.0) * 100))])
	if s_mult < 0.92:
		why.append("%s saturated (%d%% price)" % [buyer["name"], int(round(s_mult * 100))])
	if comm_rate > 0.0:
		why.append("Broker cut: -%d%% ($%.2f)" % [int(round(comm_rate * 100)), commission])
	if bool(item.get("hand_caught", false)):
		why.append("Hand-caught haul")

	return {
		"ok": true,
		"item_id": item_id,
		"buyer_id": buyer_id,
		"buyer_name": str(buyer["name"]),
		"species_id": sp_id,
		"species_name": str(item["species_name"]),
		"qty": qty,
		"grade": str(item["grade"]),
		"is_smoked": is_smoked,
		"gross": gross,
		"commission": commission,
		"net": net,
		"cost_basis": cost_basis,
		"profit": profit,
		"demand_mult": d_mult,
		"saturation_mult": s_mult,
		"grade_mult": g_mult,
		"why": why,
	}


func sell_item(item_id: int, buyer_id: String, is_smoked: bool = false) -> Dictionary:
	var q := quote_sale(item_id, buyer_id, is_smoked)
	if not bool(q.get("ok", false)):
		return q

	var list := smoked_stock if is_smoked else cold_store
	var idx := _find_item_index(list, item_id)
	list.remove_at(idx)

	money = snappedf(money + float(q["net"]), 0.01)
	buyer_pressure[buyer_id] = snappedf(float(buyer_pressure.get(buyer_id, 0.0)) + float(q["qty"]) * 0.22, 0.001)

	if buyer_id != "auction":
		if is_smoked or str(q["grade"]) == "A":
			reputation = clampf(snappedf(reputation + 0.08, 0.01), 0.0, 5.0)
		elif str(q["grade"]) == "B":
			reputation = clampf(snappedf(reputation + 0.04, 0.01), 0.0, 5.0)
	if str(q["grade"]) == "D":
		reputation = clampf(snappedf(reputation - 0.03, 0.01), 0.0, 5.0)

	q["day"] = total_days
	q["date"] = get_date_string()
	sale_history.append(q)
	sale_completed.emit(q)
	return q


func _find_item_index(list: Array[Dictionary], item_id: int) -> int:
	for i in range(list.size()):
		if int(list[i].get("id", -1)) == item_id:
			return i
	return -1


func trigger_event(event_id: String) -> Dictionary:
	for ev in events_pool:
		if str(ev.get("id", "")) == event_id:
			pending_event = ev.duplicate(true)
			event_triggered.emit(pending_event)
			return pending_event
	return {}


func resolve_event(choice_index: int) -> Dictionary:
	if pending_event.is_empty():
		return {"ok": false, "reason": "No pending event."}
	var choices: Array = pending_event.get("choices", [])
	if choice_index < 0 or choice_index >= choices.size():
		return {"ok": false, "reason": "Invalid choice."}
	var choice: Dictionary = choices[choice_index]
	var resolved_title := str(pending_event.get("title", "Event"))
	pending_event.clear()

	var dm := float(choice.get("money", 0.0))
	var dr := float(choice.get("reputation", 0.0))
	var dk := int(choice.get("know_how", 0))
	var boost := float(choice.get("demand_boost", 0.0))

	money = snappedf(money + dm, 0.01)
	reputation = clampf(snappedf(reputation + dr, 0.01), 0.0, 5.0)
	know_how += dk
	if boost > 0.0:
		for sp_id in demand.keys():
			demand[sp_id] = snappedf(clampf(float(demand[sp_id]) + boost, 0.72, 1.50), 0.01)

	return {
		"ok": true,
		"title": resolved_title,
		"choice_label": str(choice.get("label", "")),
		"money_delta": dm,
		"rep_delta": dr,
		"kh_delta": dk,
	}


func get_festival_rivals() -> Array[Dictionary]:
	var scale := float(maxi(0, year - 1)) * 0.45
	var out: Array[Dictionary] = []
	for rv in festival_rivals:
		out.append({
			"name": str(rv["name"]),
			"weight_kg": snappedf(float(rv["base_weight_kg"]) + scale, 0.1),
		})
	return out


func submit_festival_result(result: CatchResult) -> Dictionary:
	festival_entries += 1
	var player_kg := result.total_weight_kg() if result != null else 0.0
	var rivals := get_festival_rivals()
	var rank := 1
	for rv in rivals:
		if float(rv["weight_kg"]) > player_kg:
			rank += 1

	var won := (rank == 1)
	var prize := 120.0 if won else 40.0
	var rep_gain := 0.50 if won else 0.15
	var kh_gain := 5 if won else 2
	if won:
		festival_wins += 1

	money = snappedf(money + prize, 0.01)
	reputation = clampf(snappedf(reputation + rep_gain, 0.01), 0.0, 5.0)
	know_how += kh_gain

	return {
		"won": won,
		"rank": rank,
		"player_kg": player_kg,
		"prize": prize,
		"rep_gain": rep_gain,
		"kh_gain": kh_gain,
		"rivals": rivals,
	}


func get_year_summary(finished_year: int) -> Dictionary:
	return {
		"year": finished_year,
		"money": money,
		"reputation": reputation,
		"know_how": know_how,
		"sales_count": sale_history.size(),
		"discovered_species": discovered_species.size(),
		"festival_wins": festival_wins,
		"hired_staff": hired_staff.size(),
	}


func get_goals() -> Array[Dictionary]:
	return [
		{"id": "catch_first", "label": "Catch your first fish (F)", "done": not discovered_species.is_empty()},
		{"id": "first_sale", "label": "Sell catch in Market", "done": not sale_history.is_empty()},
		{"id": "launch_trip", "label": "Send the boat on a crew trip", "done": trips_launched > 0},
		{"id": "hire_crew", "label": "Hire your first crew member", "done": not hired_staff.is_empty()},
		{"id": "build_smoker", "label": "Build Smoker & smoke a crate", "done": smoker_unlocked and crates_smoked > 0},
		{"id": "enter_festival", "label": "Enter the Harbor Festival", "done": festival_entries > 0},
	]


func to_dict() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"total_days": total_days,
		"year": year,
		"season_index": season_index,
		"day_of_season": day_of_season,
		"money": money,
		"reputation": reputation,
		"know_how": know_how,
		"cold_store_level": cold_store_level,
		"smoker_unlocked": smoker_unlocked,
		"net_loft_level": net_loft_level,
		"crew_skill": crew_skill,
		"player_name": player_name,
		"player_look": player_look,
		"trips_launched": trips_launched,
		"crates_smoked": crates_smoked,
		"festival_wins": festival_wins,
		"festival_entries": festival_entries,
		"demand": demand.duplicate(true),
		"buyer_pressure": buyer_pressure.duplicate(true),
		"next_id": _next_id,
		"active_trip": active_trip.duplicate(true),
		"cold_store": cold_store.duplicate(true),
		"processing_batches": processing_batches.duplicate(true),
		"smoked_stock": smoked_stock.duplicate(true),
		"hired_staff": hired_staff.duplicate(true),
		"discovered_species": discovered_species.duplicate(true),
		"sale_history": sale_history.duplicate(true),
	}


func from_dict(data: Dictionary) -> bool:
	if int(data.get("schema_version", 0)) != SCHEMA_VERSION:
		return false
	total_days = int(data.get("total_days", 0))
	year = int(data.get("year", 1))
	season_index = clampi(int(data.get("season_index", 0)), 0, SEASONS.size() - 1)
	day_of_season = clampi(int(data.get("day_of_season", 1)), 1, DAYS_PER_SEASON)
	money = float(data.get("money", 220.0))
	reputation = float(data.get("reputation", 0.6))
	know_how = int(data.get("know_how", 0))
	cold_store_level = int(data.get("cold_store_level", 1))
	smoker_unlocked = bool(data.get("smoker_unlocked", false))
	net_loft_level = int(data.get("net_loft_level", 1))
	crew_skill = float(data.get("crew_skill", 0.68))
	player_name = str(data.get("player_name", "Skipper"))
	player_look = str(data.get("player_look", "oilskin"))
	trips_launched = int(data.get("trips_launched", 0))
	crates_smoked = int(data.get("crates_smoked", 0))
	festival_wins = int(data.get("festival_wins", 0))
	festival_entries = int(data.get("festival_entries", 0))
	_next_id = int(data.get("next_id", 1))
	demand = (data.get("demand", {}) as Dictionary).duplicate(true)
	buyer_pressure = (data.get("buyer_pressure", {}) as Dictionary).duplicate(true)
	active_trip = (data.get("active_trip", {}) as Dictionary).duplicate(true)
	discovered_species = (data.get("discovered_species", {}) as Dictionary).duplicate(true)

	cold_store = _copy_dict_array(data.get("cold_store", []))
	processing_batches = _copy_dict_array(data.get("processing_batches", []))
	smoked_stock = _copy_dict_array(data.get("smoked_stock", []))
	hired_staff = _copy_dict_array(data.get("hired_staff", []))
	sale_history = _copy_dict_array(data.get("sale_history", []))
	pending_event.clear()

	upgrades_changed.emit()
	staff_changed.emit(hired_staff)
	trip_updated.emit(active_trip)
	day_advanced.emit({"total_days": total_days, "year": year, "season": get_season(), "day_of_season": day_of_season, "money": money, "spoil_events": []})
	return true


func _copy_dict_array(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if typeof(raw) == TYPE_ARRAY:
		for item in raw:
			if typeof(item) == TYPE_DICTIONARY:
				out.append((item as Dictionary).duplicate(true))
	return out


func save_to_file(path: String = DEFAULT_SAVE_PATH) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict(), "\t"))
	f.close()
	return true


func load_from_file(path: String = DEFAULT_SAVE_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	return from_dict(parsed)

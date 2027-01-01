class_name SimMarket
extends SimModule
## Buyers, species demand, buyer saturation, quotes and sales.

const GRADE_ORDER: Array[String] = ["A", "B", "C", "D"]
## A grade B crate for a buyer; grade A and smoked fish give twice as much, and
## grade D takes that away. Word gets around less the better known you
## already are.
const SALE_REPUTATION: float = 0.0015
const GRADE_MULT := {"A": 1.25, "B": 1.00, "C": 0.72, "D": 0.45}
const WALKIN_QUOTA_BASE: int = 4
const WALKIN_QUOTA_CLERK: int = 8
const WALKIN_PRICE_MULT: float = 1.30

## Buyers of the active harbor; `all_buyers` holds every harbor's.
var buyers: Array[Dictionary]:
	get:
		var s := sim()
		return buyers_at(s.active_harbor().id if s != null else SimHarbor.HOME)
var all_buyers: Array[Dictionary] = []
var buyers_by_id: Dictionary = {}
var _buyers_by_harbor: Dictionary = {}
var demand: Dictionary = {} # species_id -> float
var buyer_pressure: Dictionary = {} # buyer_id -> float
var sale_history: Array[Dictionary] = []
var last_walkin_sale: Dictionary = {}


func module_id() -> String:
	return "market"


func load_data() -> void:
	SimModule.load_json_list("res://data/buyers.json", "buyers", all_buyers, buyers_by_id)
	_buyers_by_harbor.clear()
	for b in all_buyers:
		var hid := str(b.get("harbor", SimHarbor.HOME))
		if not _buyers_by_harbor.has(hid):
			var arr: Array[Dictionary] = []
			_buyers_by_harbor[hid] = arr
		(_buyers_by_harbor[hid] as Array[Dictionary]).append(b)


func buyers_at(harbor: String) -> Array[Dictionary]:
	if _buyers_by_harbor.has(harbor):
		return _buyers_by_harbor[harbor] as Array[Dictionary]
	var empty: Array[Dictionary] = []
	return empty


## The buyer here paying the most for this item: {buyer_id, net}, or {}.
func best_buyer(item_id: int, is_smoked: bool = false, is_canned: bool = false) -> Dictionary:
	var s := sim()
	var list := s.inventory.stock_list(is_smoked, is_canned)
	var idx := SimInventory.find_item_index(list, item_id)
	if idx < 0:
		return {}
	var item: Dictionary = list[idx]
	var best := {}
	var best_net := -1.0
	for b in buyers:
		var bid := str(b["id"])
		var q := _quote_item(item, bid, is_smoked, buyer_pressure, false, is_canned)
		if bool(q.get("ok", false)) and float(q["net"]) > best_net:
			best_net = float(q["net"])
			best = {"buyer_id": bid, "net": best_net}
	return best


## What a catch or a crate brings from its best buyer today, fresh or smoked.
## 0 when nobody takes it.
func appraise(item: Dictionary, smoked: bool = false) -> float:
	var lot := {"id": 0, "qty": int(item.get("qty", 1)), "alive": bool(item.get("alive", false)) and not smoked}
	for key: String in ["species_id", "species_name", "grade", "weight_kg", "base_price", "hand_caught", "morph"]:
		lot[key] = item.get(key)
	if lot["base_price"] == null or lot["weight_kg"] == null:
		return 0.0
	var best := 0.0
	for b in buyers:
		var q := _quote_item(lot, str(b["id"]), smoked, buyer_pressure, false)
		if bool(q.get("ok", false)):
			best = maxf(best, float(q["net"]))
	return best


## Why a buyer does not trade with this company yet, "" when they do.
func buyer_lock_reason(buyer_id: String) -> String:
	var s := sim()
	var buyer: Dictionary = buyers_by_id.get(buyer_id, {})
	if buyer.is_empty():
		return "Unknown buyer."
	var min_rep := float(buyer.get("min_reputation", 0.0))
	if s.company.reputation < min_rep:
		return Loc.f("Needs %.1f reputation (you have %.1f).", [min_rep, floorf(s.company.reputation * 10.0) / 10.0])
	var project := str(buyer.get("requires_project", ""))
	if project != "" and (s.town == null or not s.town.is_open(project)):
		return Loc.f("Restore the %s in Town first.", str((s.town.projects_by_id.get(project, {}) as Dictionary).get("name", project)))
	var task := s.unlocks.reason("buyer:" + buyer_id)
	return "" if task == "" else Loc.f("%s.", task)


func init_market() -> void:
	var s := sim()
	demand.clear()
	for sp in s.species_db.all_species():
		demand[str(sp["id"])] = snappedf(s.rng.randf_range(0.92, 1.12), 0.01)
	buyer_pressure.clear()
	for b in all_buyers:
		buyer_pressure[str(b["id"])] = 0.0


## Daily demand drift (mean-reverting) and ~10% buyer saturation recovery.
func tick_day() -> void:
	var rng := sim().rng
	# Roll in species order: a loaded save has its demand keys in JSON order, and
	# the same rolls must reach the same fish either way (#152).
	for sp in sim().species_db.all_species():
		var sp_id := str(sp["id"])
		if not demand.has(sp_id):
			continue
		var cur := float(demand[sp_id])
		var pull := (1.0 - cur) * 0.14
		var noise := rng.randf_range(-0.07, 0.07)
		demand[sp_id] = snappedf(clampf(cur + pull + noise, 0.72, 1.38), 0.01)

	# Each harbor's clerks speed up recovery for their own buyers.
	var recovery := {}
	for h in sim().get_harbors():
		var bonus := float(h.crew.harbor_perk_effects().get("saturation_recovery", 0.0))
		recovery[h.id] = maxf(0.55, 1.0 - 0.10 * (1.0 + bonus)) if bonus > 0.0 else 0.90
	for b_id in buyer_pressure.keys():
		var where := str((buyers_by_id.get(b_id, {}) as Dictionary).get("harbor", SimHarbor.HOME))
		var next_p := float(buyer_pressure[b_id]) * float(recovery.get(where, 0.90))
		buyer_pressure[b_id] = 0.0 if next_p < 0.01 else snappedf(next_p, 0.001)


func boost_demand(boost: float) -> void:
	for sp_id in demand.keys():
		demand[sp_id] = snappedf(clampf(float(demand[sp_id]) + boost, 0.72, 1.50), 0.01)


func get_buyer_saturation_mult(buyer_id: String) -> float:
	var buyer: Dictionary = buyers_by_id.get(buyer_id, {})
	if buyer.is_empty():
		return 1.0
	var k := float(buyer.get("saturation_k", 0.25)) * sim().difficulty.factor("saturation")
	var p := float(buyer_pressure.get(buyer_id, 0.0))
	return 1.0 / (1.0 + k * p)


func quote_sale(item_id: int, buyer_id: String, is_smoked: bool = false, is_canned: bool = false) -> Dictionary:
	var s := sim()
	var list := s.inventory.stock_list(is_smoked, is_canned)
	var idx := SimInventory.find_item_index(list, item_id)
	if idx < 0:
		return {"ok": false, "reason": "Item not found."}
	return _quote_item(list[idx], buyer_id, is_smoked, buyer_pressure, true, is_canned)


## The price for `qty` fish out of a crate. The crate stays whole.
func quote_part(crate: Dictionary, buyer_id: String, qty: int) -> Dictionary:
	var part := crate.duplicate()
	var share := float(qty) / float(crate["qty"])
	part["qty"] = qty
	part["weight_kg"] = float(crate.get("weight_kg", 0.0)) * share
	part["cost_basis"] = float(crate.get("cost_basis", 0.0)) * share
	return _quote_item(part, buyer_id, false, buyer_pressure)


## A buyer that has taken in `fish` pays less for a while. Tins apply 0.25x pressure.
func add_pressure(buyer_id: String, fish: int, pressure_mult: float = 1.0) -> void:
	buyer_pressure[buyer_id] = snappedf(float(buyer_pressure.get(buyer_id, 0.0)) + float(fish) * 0.22 * pressure_mult, 0.001)


## Shared pricing logic so bulk sell-all previews match real sale payouts exactly.
func _quote_item(item: Dictionary, buyer_id: String, is_smoked: bool, pressure_map: Dictionary, include_why: bool = true, is_canned: bool = false) -> Dictionary:
	var s := sim()
	var item_id := int(item.get("id", 0))
	if not buyers_by_id.has(buyer_id):
		return {"ok": false, "reason": "Unknown buyer."}

	var buyer: Dictionary = buyers_by_id[buyer_id]
	if str(buyer.get("harbor", SimHarbor.HOME)) != s.active_harbor().id:
		return {"ok": false, "reason": Loc.f("%s does not buy at this harbor.", buyer["name"])}
	var lock := buyer_lock_reason(buyer_id)
	if lock != "":
		return {"ok": false, "locked": s.unlocks.reason("buyer:" + buyer_id) == lock.trim_suffix("."), "reason": lock}

	if is_smoked and not is_canned and bool(buyer.get("no_smoked", false)):
		return {"ok": false, "reason": Loc.f("%s does not take smoked stock.", buyer["name"])}
	var min_grade := str(buyer.get("min_grade", "D"))
	if not is_smoked and not is_canned and GRADE_ORDER.find(str(item["grade"])) > GRADE_ORDER.find(min_grade):
		return {"ok": false, "reason": Loc.f("%s requires Grade %s or better.", [buyer["name"], min_grade])}

	var sp_id := str(item["species_id"])
	var base_p := float(item["base_price"])
	var d_mult := float(demand.get(sp_id, 1.0)) * s.today.demand_mult(sp_id)
	var k := float(buyer.get("saturation_k", 0.25)) * s.difficulty.factor("saturation")
	var p := float(pressure_map.get(buyer_id, 0.0))
	var s_mult := 1.0 / (1.0 + k * p)
	var g_mult := 1.50 if is_canned else (1.60 if is_smoked else float(GRADE_MULT.get(str(item["grade"]), 1.0)))
	var floor_mult := float(buyer.get("grade_floor", 0.0))
	if not is_smoked and not is_canned:
		g_mult = maxf(g_mult, floor_mult)
	var b_mult := float(buyer.get("price_mult", 1.0)) * (float(buyer.get("smoked_bonus", 1.0)) if (is_smoked and not is_canned) else 1.0)
	if buyer_id == "cafe" and s.town != null and s.town.is_open("pella_cafe"):
		b_mult *= 1.0 + s.town.get_cafe_bonus_mult()
	var comm_rate := float(buyer.get("commission", 0.0))

	var hand := bool(item.get("hand_caught", false))
	var alive := bool(item.get("alive", false))
	var buyer_premium := float(buyer.get("hand_caught_premium", 0.0)) if hand else 0.0
	if buyer_id == "cafe" and hand and s.town != null:
		buyer_premium += s.town.get_cafe_hand_bonus()
	var alive_premium := float(buyer.get("alive_premium", 0.0)) if alive else 0.0
	var angler_hand := 0.0
	var haggle := 0.0
	if s.angler != null:
		var effects := s.angler.effects()
		angler_hand = float(effects.get("hand_premium", 0.0)) if hand else 0.0
		haggle = float(effects.get("haggle", 0.0))
	var crew_sale_bonus := 0.0
	var crew_smoked_bonus := 0.0
	var crew_canned_bonus := 0.0
	if s.crew != null:
		var cfx := s.crew.harbor_perk_effects()
		crew_sale_bonus = float(cfx.get("sale_price", 0.0))
		crew_smoked_bonus = float(cfx.get("smoked_value", 0.0)) if (is_smoked and not is_canned) else 0.0
		var raw_canned := float(cfx.get("canned_value", 0.0))
		if is_canned:
			crew_canned_bonus = raw_canned
		elif is_smoked and raw_canned > 0.0 and not s.layout.has_building("cannery"):
			# Fair transition for players who chose Cannery Lead before building a Cannery (#245)
			crew_smoked_bonus += raw_canned * 0.5
	var qty := int(item["qty"])
	var trophy := float(buyer.get("trophy_premium", 0.0)) if _is_trophy_crate(item) else 0.0
	var manager_bonus := s.branches.sale_bonus(s.active_harbor())
	var unit_gross := base_p * d_mult * s_mult * g_mult * b_mult
	if buyer_premium > 0.0:
		unit_gross *= 1.0 + buyer_premium
	if alive_premium > 0.0:
		unit_gross *= 1.0 + alive_premium
	if angler_hand > 0.0:
		unit_gross *= 1.0 + angler_hand
	if haggle > 0.0:
		unit_gross *= 1.0 + haggle
	if crew_sale_bonus > 0.0:
		unit_gross *= 1.0 + crew_sale_bonus
	if crew_smoked_bonus > 0.0:
		unit_gross *= 1.0 + crew_smoked_bonus
	if crew_canned_bonus > 0.0:
		unit_gross *= 1.0 + crew_canned_bonus
	var level_price := s.difficulty.factor("sale_price")
	unit_gross *= (1.0 + trophy) * (1.0 + manager_bonus) * level_price
	var gross := snappedf(unit_gross * float(qty), 0.01)
	var commission := snappedf(gross * comm_rate, 0.01)
	var net := snappedf(gross - commission, 0.01)
	var cost_basis := float(item.get("cost_basis", 0.0))
	var profit := snappedf(net - cost_basis, 0.01)

	var why: Array[String] = []
	if include_why:
		if is_canned:
			why.append("Canned tins: 1.5x base value, no spoilage, low price pressure")
		elif is_smoked:
			why.append("Smoked stock: +60% base value & no spoilage")
		else:
			why.append(Loc.f("Grade %s: ×%.2f", [item["grade"], g_mult]))
			if floor_mult > float(GRADE_MULT.get(str(item["grade"]), 1.0)):
				why.append("Tins any grade: pays at least the Grade C rate")
		if trophy > 0.0:
			why.append(Loc.f("Trophy size: +%d%%", int(round(trophy * 100.0))))
		if manager_bonus > 0.0:
			why.append(Loc.f("Harbor manager: +%d%%", int(round(manager_bonus * 100.0))))
		if d_mult >= 1.08:
			why.append(Loc.f("High %s demand (+%d%%)", [item["species_name"], int(round((d_mult - 1.0) * 100))]))
		elif d_mult <= 0.92:
			why.append(Loc.f("Soft %s demand (%d%%)", [item["species_name"], int(round((d_mult - 1.0) * 100))]))
		if s_mult < 0.92:
			why.append(Loc.f("%s saturated (%d%% price)", [buyer["name"], int(round(s_mult * 100))]))
		if comm_rate > 0.0:
			why.append(Loc.f("Broker cut: -%d%% ($%.2f)", [int(round(comm_rate * 100)), commission]))
		if alive and alive_premium > 0.0:
			why.append(Loc.f("Alive delivery: %s +%d%%", [str(buyer["name"]), int(round(alive_premium * 100.0))]))
		if hand:
			if buyer_premium > 0.0:
				why.append(Loc.f("Hand-caught premium: %s +%d%%", [str(buyer["name"]), int(round(buyer_premium * 100.0))]))
			if angler_hand > 0.0:
				why.append(Loc.f("Angler hand-catch boost: +%d%%", int(round(angler_hand * 100.0))))
			if buyer_premium <= 0.0 and angler_hand <= 0.0:
				why.append("Hand-caught haul")
		if haggle > 0.0:
			why.append(Loc.f("Angler haggle: +%d%%", int(round(haggle * 100.0))))
		if crew_sale_bonus > 0.0:
			why.append(Loc.f("Clerk haggling: +%d%%", int(round(crew_sale_bonus * 100.0))))
		if crew_smoked_bonus > 0.0:
			why.append(Loc.f("Processor cure: +%d%%", int(round(crew_smoked_bonus * 100.0))))
		if crew_canned_bonus > 0.0:
			why.append(Loc.f("Cannery Lead: +%d%%", int(round(crew_canned_bonus * 100.0))))
		if level_price < 1.0:
			why.append(Loc.f("%s level: %d%%", [Loc.t(s.difficulty.label()), int(round((level_price - 1.0) * 100.0))]))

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
		"is_canned": is_canned,
		"gross": gross,
		"commission": commission,
		"net": net,
		"cost_basis": cost_basis,
		"profit": profit,
		"demand_mult": d_mult,
		"saturation_mult": s_mult,
		"grade_mult": g_mult,
		"hand_caught": hand,
		"hand_caught_premium": buyer_premium,
		"alive": alive,
		"alive_premium": alive_premium,
		"angler_hand_premium": angler_hand,
		"haggle": haggle,
		"why": why,
	}


## Fish well over their species' usual weight.
func _is_trophy_crate(item: Dictionary) -> bool:
	var usual := float(sim().species_db.get_by_id(str(item["species_id"])).get("base_weight_kg", 0.0))
	return usual > 0.0 and float(item.get("weight_kg", 0.0)) / maxf(1.0, float(item["qty"])) >= usual * 1.1


func sell_item(item_id: int, buyer_id: String, is_smoked: bool = false, is_canned: bool = false) -> Dictionary:
	var q := quote_sale(item_id, buyer_id, is_smoked, is_canned)
	if not bool(q.get("ok", false)):
		return q

	var s := sim()
	var list := s.inventory.stock_list(is_smoked, is_canned)
	var item_idx := SimInventory.find_item_index(list, item_id)
	var sold_weight := float(list[item_idx].get("weight_kg", float(q["qty"]) * 0.6))
	list.remove_at(item_idx)
	q["weight_kg"] = sold_weight

	s.company.add_money(float(q["net"]))
	add_pressure(buyer_id, int(q["qty"]), 0.25 if is_canned else 1.0)

	s.book("sales", float(q["net"]))
	s.book("sold", float(q["qty"]))
	q["harbor_id"] = s.active_harbor().id

	if not bool((buyers_by_id[buyer_id] as Dictionary).get("auction", false)):
		if is_smoked or str(q["grade"]) == "A":
			s.company.add_reputation(SALE_REPUTATION * 2.0 * s.company.reputation_room())
		elif str(q["grade"]) == "B":
			s.company.add_reputation(SALE_REPUTATION * s.company.reputation_room())
	if is_smoked and s.crew != null:
		var rep_bonus := float(s.crew.harbor_perk_effects().get("smoked_rep", 0.0))
		if rep_bonus > 0.0:
			s.company.add_reputation(rep_bonus * s.company.reputation_room())
	if str(q["grade"]) == "D":
		s.company.add_reputation(-SALE_REPUTATION * 2.0)
	if s.crew != null:
		var clerks: Array[String] = []
		for m in s.crew.hired_staff:
			if str(m.get("role", "")) == "clerk":
				clerks.append(str(m["id"]))
		if not clerks.is_empty():
			s.crew.grant_xp(clerks, 14, "sale")

	q["day"] = s.calendar.total_days
	q["date"] = [s.calendar.year, s.calendar.season_index, s.calendar.day_of_season]
	sale_history.append(q)
	s.emit_local(&"sale_completed", [q])
	if s.quests != null:
		s.quests.on_sale(q)
	s.unlocks.on_sale(q)
	return q


## Plans selling every crate (fresh and smoked) at the active harbor to whichever
## buyer pays the most, simulating buyer saturation step-by-step as crates sell.
## When `reserve_for_quests` is true, crates matching active quest or contract
## delivery needs are held back instead of sold off.
func plan_sell_all(reserve_for_quests: bool = true) -> Dictionary:
	var s := sim()
	var pool: Array[Dictionary] = []
	for crate: Dictionary in s.inventory.cold_store:
		var entry: Dictionary = crate.duplicate()
		entry["_is_smoked"] = false
		entry["_is_canned"] = false
		pool.append(entry)
	for smoked: Dictionary in s.inventory.smoked_stock:
		var sentry: Dictionary = smoked.duplicate()
		sentry["_is_smoked"] = true
		sentry["_is_canned"] = false
		pool.append(sentry)
	for tin: Dictionary in s.inventory.canned_stock:
		var tentry: Dictionary = tin.duplicate()
		tentry["_is_smoked"] = false
		tentry["_is_canned"] = true
		pool.append(tentry)

	# Highest base value first claims fresh buyer saturation for top-dollar crates.
	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ma := 1.5 if bool(a.get("_is_canned", false)) else (1.6 if bool(a.get("_is_smoked", false)) else float(GRADE_MULT.get(str(a.get("grade", "C")), 1.0)))
		var mb := 1.5 if bool(b.get("_is_canned", false)) else (1.6 if bool(b.get("_is_smoked", false)) else float(GRADE_MULT.get(str(b.get("grade", "C")), 1.0)))
		var va := float(a.get("base_price", 0.0)) * float(a.get("qty", 1)) * ma
		var vb := float(b.get("base_price", 0.0)) * float(b.get("qty", 1)) * mb
		if not is_equal_approx(va, vb):
			return va > vb
		return int(a.get("id", 0)) < int(b.get("id", 0))
	)

	var needs: Array[Dictionary] = []
	if reserve_for_quests and s.quests != null:
		for n: Dictionary in s.quests.get_delivery_needs():
			needs.append(n.duplicate(true))

	var sim_pressure: Dictionary = buyer_pressure.duplicate()
	var sales: Array[Dictionary] = []
	var reserved: Array[Dictionary] = []
	var skipped: Array[Dictionary] = []
	var by_buyer: Dictionary = {}
	var total_net := 0.0
	var total_fish := 0
	var local_buyers := buyers

	for item: Dictionary in pool:
		var is_smoked := bool(item.get("_is_smoked", false))
		var is_canned := bool(item.get("_is_canned", false))
		var iid := int(item.get("id", 0))
		var qty := int(item.get("qty", 1))
		var sp_name := str(item.get("species_name", "Unknown fish"))
		var matched_need := {} if is_canned else _match_delivery_need(item, is_smoked, needs)
		if not matched_need.is_empty():
			var by_weight := bool(matched_need.get("by_weight", false))
			var by_qty := bool(matched_need.get("by_qty", false))
			var used := float(item.get("weight_kg", 0.0)) if by_weight else (float(qty) if by_qty else 1.0)
			matched_need["left"] = maxf(0.0, float(matched_need.get("left", 0.0)) - used)
			reserved.append({
				"item_id": iid,
				"is_smoked": is_smoked,
				"is_canned": is_canned,
				"species_name": sp_name,
				"qty": qty,
				"quest_title": str(matched_need.get("title", "Quest")),
				"buyer_id": str(matched_need.get("buyer_id", "")),
			})
			continue

		var best_q: Dictionary = {}
		var best_net := -1.0
		for b: Dictionary in local_buyers:
			var bid := str(b["id"])
			var q := _quote_item(item, bid, is_smoked, sim_pressure, false, is_canned)
			if bool(q.get("ok", false)) and float(q["net"]) > best_net:
				best_net = float(q["net"])
				best_q = q
		if best_q.is_empty():
			skipped.append({
				"item_id": iid,
				"is_smoked": is_smoked,
				"is_canned": is_canned,
				"species_name": sp_name,
				"reason": "No buyer accepts this crate right now.",
			})
			continue

		var winner := str(best_q["buyer_id"])
		var winner_name := str(best_q["buyer_name"])
		var net := float(best_q["net"])
		var p_mult := 0.25 if is_canned else 1.0
		sim_pressure[winner] = snappedf(float(sim_pressure.get(winner, 0.0)) + float(qty) * 0.22 * p_mult, 0.001)
		sales.append({
			"item_id": iid,
			"is_smoked": is_smoked,
			"is_canned": is_canned,
			"species_name": sp_name,
			"qty": qty,
			"grade": str(item.get("grade", "C")),
			"buyer_id": winner,
			"buyer_name": winner_name,
			"net": net,
			"days_until_spoil": int(item.get("days_until_spoil", 99)),
		})
		total_net = snappedf(total_net + net, 0.01)
		total_fish += qty
		if not by_buyer.has(winner):
			by_buyer[winner] = {"name": winner_name, "count": 0, "net": 0.0}
		var bstat: Dictionary = by_buyer[winner] as Dictionary
		bstat["count"] = int(bstat["count"]) + 1
		bstat["net"] = snappedf(float(bstat["net"]) + net, 0.01)
		by_buyer[winner] = bstat

	return {
		"sales": sales,
		"reserved": reserved,
		"skipped": skipped,
		"total_net": total_net,
		"total_crates": sales.size(),
		"total_fish": total_fish,
		"by_buyer": by_buyer,
	}


## Executes the planned bulk sale through sell_item() so every signal, quest,
## unlock, reputation and XP hook fires normally.
func sell_all_best_price(reserve_for_quests: bool = true) -> Dictionary:
	var plan := plan_sell_all(reserve_for_quests)
	var planned_sales: Array = plan.get("sales", []) as Array
	var executed: Array[Dictionary] = []
	var by_buyer: Dictionary = {}
	var total_net := 0.0
	var total_fish := 0
	for entry_var: Variant in planned_sales:
		var entry: Dictionary = entry_var as Dictionary
		var res := sell_item(int(entry["item_id"]), str(entry["buyer_id"]), bool(entry["is_smoked"]), bool(entry.get("is_canned", false)))
		if bool(res.get("ok", false)):
			var bid := str(res["buyer_id"])
			var bname := str(res["buyer_name"])
			var net := float(res["net"])
			var qty := int(res["qty"])
			total_net = snappedf(total_net + net, 0.01)
			total_fish += qty
			executed.append(res)
			if not by_buyer.has(bid):
				by_buyer[bid] = {"name": bname, "count": 0, "net": 0.0}
			var bstat: Dictionary = by_buyer[bid] as Dictionary
			bstat["count"] = int(bstat["count"]) + 1
			bstat["net"] = snappedf(float(bstat["net"]) + net, 0.01)
			by_buyer[bid] = bstat
	return {
		"ok": not executed.is_empty(),
		"sold_count": executed.size(),
		"fish_count": total_fish,
		"total_net": total_net,
		"by_buyer": by_buyer,
		"reserved": plan.get("reserved", []),
		"skipped": plan.get("skipped", []),
		"sales": executed,
	}


## Plans delivering quest-held crates when they all belong to one buyer.
func plan_deliver_held() -> Dictionary:
	var plan := plan_sell_all(true)
	var reserved: Array = plan.get("reserved", []) as Array
	if reserved.is_empty():
		return {"ok": false, "blocked_reason": "No crates are held for a quest."}
	var buyer_id := ""
	var quest_titles: Array[String] = []
	for r_var: Variant in reserved:
		var r: Dictionary = r_var as Dictionary
		var bid := str(r.get("buyer_id", ""))
		if bid == "":
			return {"ok": false, "blocked_reason": "Held crates do not target a single buyer."}
		if buyer_id == "":
			buyer_id = bid
		elif buyer_id != bid:
			return {"ok": false, "blocked_reason": "Held crates belong to multiple quest buyers."}
		var qt := str(r.get("quest_title", ""))
		if qt != "" and not quest_titles.has(qt):
			quest_titles.append(qt)

	var buyer_name := str((buyers_by_id.get(buyer_id, {}) as Dictionary).get("name", buyer_id))
	var lock := buyer_lock_reason(buyer_id)
	if lock != "":
		return {
			"ok": false, "buyer_id": buyer_id, "buyer_name": buyer_name,
			"quest_titles": quest_titles, "blocked_reason": lock,
		}

	var s := sim()
	var sim_pressure: Dictionary = buyer_pressure.duplicate(true)
	var sales: Array[Dictionary] = []
	var total_net := 0.0
	var total_fish := 0
	var last_reason := ""
	for r_var: Variant in reserved:
		var r: Dictionary = r_var as Dictionary
		var is_smoked := bool(r.get("is_smoked", false))
		var iid := int(r.get("item_id", 0))
		var list := s.inventory.stock_list(is_smoked)
		var idx := SimInventory.find_item_index(list, iid)
		if idx < 0:
			continue
		var item: Dictionary = list[idx]
		var q := _quote_item(item, buyer_id, is_smoked, sim_pressure)
		if not bool(q.get("ok", false)):
			last_reason = str(q.get("reason", "Buyer cannot take this crate."))
			continue
		var qty := int(q["qty"])
		var net := float(q["net"])
		sim_pressure[buyer_id] = snappedf(float(sim_pressure.get(buyer_id, 0.0)) + float(qty) * 0.22, 0.001)
		total_net = snappedf(total_net + net, 0.01)
		total_fish += qty
		sales.append({
			"item_id": iid,
			"is_smoked": is_smoked,
			"species_name": str(q["species_name"]),
			"qty": qty,
			"grade": str(q["grade"]),
			"buyer_id": buyer_id,
			"buyer_name": buyer_name,
			"net": net,
		})
	return {
		"ok": not sales.is_empty(),
		"buyer_id": buyer_id,
		"buyer_name": buyer_name,
		"quest_titles": quest_titles,
		"sales": sales,
		"total_net": total_net,
		"total_crates": sales.size(),
		"total_fish": total_fish,
		"blocked_reason": last_reason if sales.is_empty() else "",
	}


## Delivers quest-held crates directly to their single quest buyer through sell_item().
func deliver_held_crates() -> Dictionary:
	var plan := plan_deliver_held()
	if not bool(plan.get("ok", false)):
		return plan
	var executed: Array[Dictionary] = []
	var total_net := 0.0
	var total_fish := 0
	for entry_var: Variant in (plan["sales"] as Array):
		var entry: Dictionary = entry_var as Dictionary
		var res := sell_item(int(entry["item_id"]), str(entry["buyer_id"]), bool(entry["is_smoked"]))
		if bool(res.get("ok", false)):
			executed.append(res)
			total_net = snappedf(total_net + float(res["net"]), 0.01)
			total_fish += int(res["qty"])
	return {
		"ok": not executed.is_empty(),
		"sold_count": executed.size(),
		"fish_count": total_fish,
		"total_net": total_net,
		"buyer_id": str(plan["buyer_id"]),
		"buyer_name": str(plan["buyer_name"]),
		"quest_titles": plan["quest_titles"],
		"sales": executed,
	}


## The delivery a fresh crate is wanted for, or {}.
func match_need(crate: Dictionary, needs: Array[Dictionary]) -> Dictionary:
	return _match_delivery_need(crate, false, needs)


func _match_delivery_need(item: Dictionary, is_smoked: bool, needs: Array[Dictionary]) -> Dictionary:
	var sp_id := str(item.get("species_id", ""))
	var grade := str(item.get("grade", "D"))
	for need: Dictionary in needs:
		if float(need.get("left", 0.0)) <= 0.001:
			continue
		if str(need.get("species_id", "")) != "" and str(need.get("species_id", "")) != sp_id:
			continue
		if bool(need.get("smoked_only", false)) and not is_smoked:
			continue
		if bool(need.get("fresh_only", false)) and is_smoked:
			continue
		var min_grade := str(need.get("min_grade", ""))
		if min_grade != "" and not is_smoked and GRADE_ORDER.find(grade) > GRADE_ORDER.find(min_grade):
			continue
		# Only hold the crate back if the buyer actually accepts this item rule.
		var bid := str(need.get("buyer_id", ""))
		if bid != "" and buyers_by_id.has(bid):
			var buyer: Dictionary = buyers_by_id[bid] as Dictionary
			if is_smoked and bool(buyer.get("no_smoked", false)):
				continue
			var bmin := str(buyer.get("min_grade", "D"))
			if not is_smoked and GRADE_ORDER.find(grade) > GRADE_ORDER.find(bmin):
				continue
		return need
	return {}


## Daily walk-in sales at the Sales Counter (#245):
## Buys oldest eligible fresh fish at +30% normal price with no broker cut and
## zero buyer saturation. Skips live fish, trophies, and quest/contract needs.
func run_walkin_sales() -> Dictionary:
	last_walkin_sale = {}
	var s := sim()
	if s == null or not s.is_home_view():
		return {}
	if not s.layout.has_building("sales_counter") or not s.inventory.sales_counter_enabled:
		return {}
	if s.inventory.cold_store.is_empty():
		return {}

	var quota := WALKIN_QUOTA_CLERK if (s.crew != null and s.crew.has_clerk_at_sales_counter()) else WALKIN_QUOTA_BASE
	var needs: Array[Dictionary] = []
	if s.quests != null:
		for n: Dictionary in s.quests.get_delivery_needs():
			needs.append(n.duplicate(true))

	# Oldest fish first: highest days_in_store, then soonest spoil, then lowest id.
	var candidates: Array[Dictionary] = []
	for c: Dictionary in s.inventory.cold_store:
		candidates.append(c)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da := int(a.get("days_in_store", 0))
		var db := int(b.get("days_in_store", 0))
		if da != db:
			return da > db
		var sa := int(a.get("days_until_spoil", 99))
		var sb := int(b.get("days_until_spoil", 99))
		if sa != sb:
			return sa < sb
		return int(a.get("id", 0)) < int(b.get("id", 0))
	)

	var remaining := quota
	var sold_qty := 0
	var total_net := 0.0
	var crew_sale_bonus := 0.0
	if s.crew != null:
		crew_sale_bonus = float(s.crew.harbor_perk_effects().get("sale_price", 0.0))

	for crate: Dictionary in candidates:
		if remaining <= 0:
			break
		if bool(crate.get("alive", false)) or _is_trophy_crate(crate):
			continue
		var matched_need := _match_delivery_need(crate, false, needs)
		if not matched_need.is_empty():
			var by_weight := bool(matched_need.get("by_weight", false))
			var by_qty := bool(matched_need.get("by_qty", false))
			var used := float(crate.get("weight_kg", 0.0)) if by_weight else (float(crate.get("qty", 1)) if by_qty else 1.0)
			matched_need["left"] = maxf(0.0, float(matched_need.get("left", 0.0)) - used)
			continue
		var avail := int(crate.get("qty", 0))
		if avail <= 0:
			continue
		var take := mini(avail, remaining)
		var sp_id := str(crate.get("species_id", ""))
		var base_p := float(crate.get("base_price", 0.0))
		var d_mult := float(demand.get(sp_id, 1.0))
		var g_mult := float(GRADE_MULT.get(str(crate.get("grade", "B")), 1.0))
		var unit := base_p * d_mult * g_mult * WALKIN_PRICE_MULT * (1.0 + crew_sale_bonus) * s.difficulty.factor("sale_price")
		var net := snappedf(unit * float(take), 0.01)
		s.inventory.take_fish(int(crate["id"]), take)
		s.company.add_money(net)
		s.book("sales", net)
		s.book("sold", float(take))
		sold_qty += take
		total_net = snappedf(total_net + net, 0.01)
		remaining -= take

	if sold_qty <= 0:
		return {}
	last_walkin_sale = {
		"qty": sold_qty,
		"net": total_net,
		"quota": quota,
		"summary": Loc.f("Walk-ins bought %d fish for %s", [sold_qty, Money.text(total_net)]),
	}
	return last_walkin_sale


func to_dict() -> Dictionary:
	return {
		"demand": demand.duplicate(true),
		"buyer_pressure": buyer_pressure.duplicate(true),
		"sale_history": sale_history.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	demand = SimModule.copy_dict(data.get("demand", {}))
	if not demand.is_empty():
		for sp in sim().species_db.all_species(): # species added after the save
			demand.get_or_add(str(sp["id"]), 1.0)
	buyer_pressure = SimModule.copy_dict(data.get("buyer_pressure", {}))
	sale_history = SimModule.copy_dict_array(data.get("sale_history", []))

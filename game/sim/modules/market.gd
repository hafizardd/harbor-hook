class_name SimMarket
extends SimModule
## Buyers, species demand, buyer saturation, quotes and sales.

const GRADE_ORDER: Array[String] = ["A", "B", "C", "D"]
const GRADE_MULT := {"A": 1.25, "B": 1.00, "C": 0.72, "D": 0.45}

## Buyers of the active harbor; `all_buyers` holds every harbor's.
var buyers: Array[Dictionary]:
	get:
		var s := sim()
		return buyers_at(s.active_harbor().id if s != null else SimHarbor.HOME)
var all_buyers: Array[Dictionary] = []
var buyers_by_id: Dictionary = {}
var demand: Dictionary = {} # species_id -> float
var buyer_pressure: Dictionary = {} # buyer_id -> float
var sale_history: Array[Dictionary] = []


func module_id() -> String:
	return "market"


func load_data() -> void:
	SimModule.load_json_list("res://data/buyers.json", "buyers", all_buyers, buyers_by_id)


func buyers_at(harbor: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b in all_buyers:
		if str(b.get("harbor", SimHarbor.HOME)) == harbor:
			out.append(b)
	return out


## The buyer here paying the most for this item: {buyer_id, net}, or {}.
func best_buyer(item_id: int, is_smoked: bool = false) -> Dictionary:
	var best := {}
	for b in buyers:
		var q := quote_sale(item_id, str(b["id"]), is_smoked)
		if bool(q.get("ok", false)) and float(q["net"]) > float(best.get("net", -1.0)):
			best = {"buyer_id": str(b["id"]), "net": float(q["net"])}
	return best


## Why a buyer does not trade with this company yet, "" when they do.
func buyer_lock_reason(buyer_id: String) -> String:
	var s := sim()
	var buyer: Dictionary = buyers_by_id.get(buyer_id, {})
	if buyer.is_empty():
		return "Unknown buyer."
	var min_rep := float(buyer.get("min_reputation", 0.0))
	if s.company.reputation < min_rep:
		return "Needs %.1f reputation (you have %.1f)." % [min_rep, floorf(s.company.reputation * 10.0) / 10.0]
	var project := str(buyer.get("requires_project", ""))
	if project != "" and (s.town == null or not s.town.is_open(project)):
		return "Restore the %s in Town first." % str((s.town.projects_by_id.get(project, {}) as Dictionary).get("name", project))
	var task := s.unlocks.reason("buyer:" + buyer_id)
	return "" if task == "" else "%s." % task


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
	var k := float(buyer.get("saturation_k", 0.25))
	var p := float(buyer_pressure.get(buyer_id, 0.0))
	return 1.0 / (1.0 + k * p)


func quote_sale(item_id: int, buyer_id: String, is_smoked: bool = false) -> Dictionary:
	var s := sim()
	var list := s.inventory.stock_list(is_smoked)
	var idx := SimInventory.find_item_index(list, item_id)
	if idx < 0:
		return {"ok": false, "reason": "Item not found."}
	if not buyers_by_id.has(buyer_id):
		return {"ok": false, "reason": "Unknown buyer."}

	var item: Dictionary = list[idx]
	var buyer: Dictionary = buyers_by_id[buyer_id]
	if str(buyer.get("harbor", SimHarbor.HOME)) != s.active_harbor().id:
		return {"ok": false, "reason": "%s does not buy at this harbor." % buyer["name"]}
	var lock := buyer_lock_reason(buyer_id)
	if lock != "":
		return {"ok": false, "locked": s.unlocks.reason("buyer:" + buyer_id) == lock.trim_suffix("."), "reason": lock}

	if is_smoked and bool(buyer.get("no_smoked", false)):
		return {"ok": false, "reason": "%s does not take smoked stock." % buyer["name"]}
	var min_grade := str(buyer.get("min_grade", "D"))
	if not is_smoked and GRADE_ORDER.find(str(item["grade"])) > GRADE_ORDER.find(min_grade):
		return {"ok": false, "reason": "%s requires Grade %s or better." % [buyer["name"], min_grade]}

	var sp_id := str(item["species_id"])
	var base_p := float(item["base_price"])
	var d_mult := float(demand.get(sp_id, 1.0))
	var s_mult := get_buyer_saturation_mult(buyer_id)
	var g_mult := 1.60 if is_smoked else float(GRADE_MULT.get(str(item["grade"]), 1.0))
	var floor_mult := float(buyer.get("grade_floor", 0.0))
	if not is_smoked:
		g_mult = maxf(g_mult, floor_mult)
	var b_mult := float(buyer.get("price_mult", 1.0)) * (float(buyer.get("smoked_bonus", 1.0)) if is_smoked else 1.0)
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
	if s.crew != null:
		var cfx := s.crew.harbor_perk_effects()
		crew_sale_bonus = float(cfx.get("sale_price", 0.0))
		crew_smoked_bonus = float(cfx.get("smoked_value", 0.0)) if is_smoked else 0.0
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
	unit_gross *= (1.0 + trophy) * (1.0 + manager_bonus)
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
		if floor_mult > float(GRADE_MULT.get(str(item["grade"]), 1.0)):
			why.append("Tins any grade: pays at least the Grade C rate")
	if trophy > 0.0:
		why.append("Trophy size: +%d%%" % int(round(trophy * 100.0)))
	if manager_bonus > 0.0:
		why.append("Harbor manager: +%d%%" % int(round(manager_bonus * 100.0)))
	if d_mult >= 1.08:
		why.append("High %s demand (+%d%%)" % [item["species_name"], int(round((d_mult - 1.0) * 100))])
	elif d_mult <= 0.92:
		why.append("Soft %s demand (%d%%)" % [item["species_name"], int(round((d_mult - 1.0) * 100))])
	if s_mult < 0.92:
		why.append("%s saturated (%d%% price)" % [buyer["name"], int(round(s_mult * 100))])
	if comm_rate > 0.0:
		why.append("Broker cut: -%d%% ($%.2f)" % [int(round(comm_rate * 100)), commission])
	if alive and alive_premium > 0.0:
		why.append("Alive delivery: %s +%d%%" % [str(buyer["name"]), int(round(alive_premium * 100.0))])
	if hand:
		if buyer_premium > 0.0:
			why.append("Hand-caught premium: %s +%d%%" % [str(buyer["name"]), int(round(buyer_premium * 100.0))])
		if angler_hand > 0.0:
			why.append("Angler hand-catch boost: +%d%%" % int(round(angler_hand * 100.0)))
		if buyer_premium <= 0.0 and angler_hand <= 0.0:
			why.append("Hand-caught haul")
	if haggle > 0.0:
		why.append("Angler haggle: +%d%%" % int(round(haggle * 100.0)))
	if crew_sale_bonus > 0.0:
		why.append("Clerk haggling: +%d%%" % int(round(crew_sale_bonus * 100.0)))
	if crew_smoked_bonus > 0.0:
		why.append("Processor cure: +%d%%" % int(round(crew_smoked_bonus * 100.0)))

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


func sell_item(item_id: int, buyer_id: String, is_smoked: bool = false) -> Dictionary:
	var q := quote_sale(item_id, buyer_id, is_smoked)
	if not bool(q.get("ok", false)):
		return q

	var s := sim()
	var list := s.inventory.stock_list(is_smoked)
	var item_idx := SimInventory.find_item_index(list, item_id)
	var sold_weight := float(list[item_idx].get("weight_kg", float(q["qty"]) * 0.6))
	list.remove_at(item_idx)
	q["weight_kg"] = sold_weight

	s.company.add_money(float(q["net"]))
	buyer_pressure[buyer_id] = snappedf(float(buyer_pressure.get(buyer_id, 0.0)) + float(q["qty"]) * 0.22, 0.001)

	s.book("sales", float(q["net"]))
	s.book("sold", float(q["qty"]))
	q["harbor_id"] = s.active_harbor().id

	if not bool((buyers_by_id[buyer_id] as Dictionary).get("auction", false)):
		if is_smoked or str(q["grade"]) == "A":
			s.company.add_reputation(0.08)
		elif str(q["grade"]) == "B":
			s.company.add_reputation(0.04)
	if is_smoked and s.crew != null:
		var rep_bonus := float(s.crew.harbor_perk_effects().get("smoked_rep", 0.0))
		if rep_bonus > 0.0:
			s.company.add_reputation(rep_bonus)
	if str(q["grade"]) == "D":
		s.company.add_reputation(-0.03)
	if s.crew != null:
		var clerks: Array[String] = []
		for m in s.crew.hired_staff:
			if str(m.get("role", "")) == "clerk":
				clerks.append(str(m["id"]))
		if not clerks.is_empty():
			s.crew.grant_xp(clerks, 14, "sale")

	q["day"] = s.calendar.total_days
	q["date"] = s.calendar.get_date_string()
	sale_history.append(q)
	s.emit_local(&"sale_completed", [q])
	if s.quests != null:
		s.quests.on_sale(q)
	s.unlocks.on_sale(q)
	return q


func to_dict() -> Dictionary:
	return {
		"demand": demand.duplicate(true),
		"buyer_pressure": buyer_pressure.duplicate(true),
		"sale_history": sale_history.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	demand = SimModule.copy_dict(data.get("demand", {}))
	buyer_pressure = SimModule.copy_dict(data.get("buyer_pressure", {}))
	sale_history = SimModule.copy_dict_array(data.get("sale_history", []))

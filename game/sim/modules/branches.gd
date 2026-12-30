class_name SimBranches
extends SimModule
## Branch harbors (PLAN §5.5, M16): which are open, their daily tick, the
## harbor manager's standing rules (#95) and the weekly branch reports.
## Saltbridge opens through the Chapter 4 story (M15 #85); Kestrel Rock is
## chartered from the sea chart.

const DATA_PATH := "res://data/branches.json"
const MANAGER_MIN_LEVEL: int = 5
const MANAGER_ROOM := "room:office"
const MANAGER_SALE_BONUS: float = 0.06
const REPAIR_BELOW: float = 65.0
const TIRED_AT: float = 60.0
const REPORT_DAYS: int = 7

var defs: Array[Dictionary] = []
var defs_by_id: Dictionary = {}
## branch id -> SimHarbor, in the order they opened.
var harbors: Dictionary = {}


func module_id() -> String:
	return "branches"


func load_data() -> void:
	SimModule.load_json_list(DATA_PATH, "branches", defs, defs_by_id)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if typeof(parsed) == TYPE_DICTIONARY:
		sim().freight.routes = SimModule.copy_dict_array((parsed as Dictionary).get("routes", []))


# --- Opening branches ---

func unlock_branch(branch_id: String) -> bool:
	if not defs_by_id.has(branch_id) or harbors.has(branch_id):
		return false
	var s := sim()
	_create_harbor(branch_id).opened_day = s.calendar.total_days
	s.upgrades_changed.emit()
	s.branch_opened.emit(branch_id)
	return true


func _create_harbor(branch_id: String) -> SimHarbor:
	var s := sim()
	var def: Dictionary = defs_by_id[branch_id]
	var h := SimHarbor.new(s, def)
	harbors[branch_id] = h
	s.with_harbor(branch_id, func() -> void:
		h.layout.load_data()
		h.fleet.load_branch_data(str(def.get("boat_name", "Skiff")))
		h.crew.load_data())
	s.difficulty.apply_costs() # the new harbor loaded its own price lists
	h.fleet.refresh_used_listings(0)
	for gid: Variant in def.get("grounds", []):
		s.home.fleet.unlock_ground(str(gid))
	return h


func is_branch_open(branch_id: String) -> bool:
	return harbors.has(branch_id)


func get_open_branches() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for def in defs:
		if harbors.has(str(def["id"])):
			out.append(def.duplicate(true))
	return out


func get_def(branch_id: String) -> Dictionary:
	return defs_by_id.get(branch_id, {})


## {ok, reasons[], cost, buyable}: what it takes to open a branch by charter.
func charter_info(branch_id: String) -> Dictionary:
	var s := sim()
	var charter: Dictionary = get_def(branch_id).get("charter", {})
	var reasons: Array[String] = []
	if harbors.has(branch_id):
		reasons.append("Already open.")
	elif bool(charter.get("story", false)):
		reasons.append(str(charter.get("hint", "")))
	else:
		var needs := str(charter.get("requires", ""))
		if needs != "" and not harbors.has(needs):
			reasons.append(Loc.f("Open %s first.", str(get_def(needs).get("name", needs))))
		var rep := float(charter.get("reputation", 0.0))
		if s.company.reputation < rep:
			reasons.append(Loc.f("Needs %.1f reputation (have %.1f).", [rep, s.company.reputation]))
		if s.company.money < float(charter.get("cost", 0.0)):
			reasons.append(Loc.f("Needs $%.0f.", float(charter.get("cost", 0.0))))
	return {
		"ok": reasons.is_empty(),
		"reasons": reasons,
		"cost": float(charter.get("cost", 0.0)),
		"buyable": not bool(charter.get("story", false)),
	}


func buy_charter(branch_id: String) -> Dictionary:
	var info := charter_info(branch_id)
	if not bool(info["ok"]):
		return {"ok": false, "reason": str((info["reasons"] as Array)[0])}
	sim().company.add_money(-float(info["cost"]))
	unlock_branch(branch_id)
	return {"ok": true, "cost": float(info["cost"])}


# --- Daily tick ---

func tick_day() -> void:
	var s := sim()
	for h: SimHarbor in harbors.values():
		s.with_harbor(h.id, _tick_harbor.bind(h))
	s.freight.tick_day()
	for h: SimHarbor in harbors.values():
		s.with_harbor(h.id, _run_manager.bind(h))
	if s.calendar.total_days % REPORT_DAYS == 0:
		for h: SimHarbor in harbors.values():
			_file_report(h)


func _tick_harbor(h: SimHarbor) -> void:
	var s := sim()
	h.log_lines.clear()
	var wages := h.crew.get_daily_wages()
	var overhead := float(get_def(h.id).get("overhead", 0.0))
	s.company.add_money(-(wages + overhead))
	h.book("wages", wages)
	h.book("overhead", overhead)
	h.inventory.tick_spoil_clock()
	h.inventory.tick_processing()
	h.crew.tick_day()
	h.fleet.tick_day()
	h.fleet.tick_standing_orders()
	h.pots.tick_day()
	h.layout.tick_day()


# --- Harbor manager (#95) ---

func can_manage(m: Dictionary) -> bool:
	return str(m.get("role", "")) == "clerk" and int(m.get("level", 1)) >= MANAGER_MIN_LEVEL


func manager_candidates(h: SimHarbor) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m in h.crew.hired_staff:
		if can_manage(m):
			out.append(m)
	return out


## The working manager, or {} when nobody holds the office today.
func get_manager(h: SimHarbor) -> Dictionary:
	if h.is_home() or h.manager_id == "":
		return {}
	var m := h.crew.get_member(h.manager_id)
	return m if can_manage(m) and str(m.get("assignment", "")) == MANAGER_ROOM else {}


func appoint_manager(harbor_id_: String, staff_id: String) -> Dictionary:
	var s := sim()
	var h := s.get_harbor(harbor_id_)
	if h == null or h.is_home():
		return {"ok": false, "reason": "Managers run branch harbors."}
	var m := h.crew.get_member(staff_id)
	if m.is_empty():
		return {"ok": false, "reason": "Not on this harbor's crew."}
	if not can_manage(m):
		return {"ok": false, "reason": Loc.f("Needs a Clerk of level %d or higher.", MANAGER_MIN_LEVEL)}
	var res: Dictionary = s.with_harbor(h.id, func() -> Dictionary: return h.crew.assign_to_room(staff_id, "office"))
	if not bool(res.get("ok", false)):
		return res
	var before := h.manager_id
	if before != "" and before != staff_id:
		s.with_harbor(h.id, func() -> void: h.crew.clear_assignment(before))
	h.manager_id = staff_id
	s.branch_changed.emit(h.id)
	return {"ok": true, "manager": m}


func dismiss_manager(harbor_id_: String) -> void:
	var s := sim()
	var h := s.get_harbor(harbor_id_)
	if h == null or h.manager_id == "":
		return
	var staff_id := h.manager_id
	h.manager_id = ""
	s.with_harbor(h.id, func() -> void: h.crew.clear_assignment(staff_id))
	s.branch_changed.emit(h.id)


func has_qualified_manager(h: SimHarbor) -> bool:
	var m := get_manager(h)
	return not m.is_empty() and h.crew.has_perk(str(m["id"]), "harbor_manager")


## Price bonus from a manager with the Harbor Manager perk.
func sale_bonus(h: SimHarbor) -> float:
	return MANAGER_SALE_BONUS if has_qualified_manager(h) else 0.0


func set_rules(harbor_id_: String, rules: Dictionary) -> void:
	var h := sim().get_harbor(harbor_id_)
	if h != null:
		h.rules = SimHarbor.merge_rules(rules)
		sim().branch_changed.emit(h.id)


## grade: A-D or "smoked". action: sell | smoke | ship | hold.
func set_grade_rule(harbor_id_: String, grade: String, action: String, buyer: String = "best") -> void:
	var h := sim().get_harbor(harbor_id_)
	if h == null:
		return
	var next := h.rules.duplicate(true)
	if grade == "smoked":
		next["smoked"] = {"action": action, "buyer": buyer}
	else:
		(next["grades"] as Dictionary)[grade] = {"action": action, "buyer": buyer}
	set_rules(harbor_id_, next)


func _run_manager(h: SimHarbor) -> void:
	if get_manager(h).is_empty():
		return
	_manage_stock(h)
	if bool(h.rules.get("auto_repair", true)):
		_manage_repairs(h)
	if bool(h.rules.get("keep_sailing", true)):
		_manage_boats(h)


func _can_spend(h: SimHarbor, cost: float) -> bool:
	return sim().company.money - cost >= float(h.rules.get("cash_floor", 0.0))


## Works through the cold store by grade. A crate on its last day is always
## sold, whatever the rule says, so nothing rots while the owner is away.
func _manage_stock(h: SimHarbor) -> void:
	var s := sim()
	var grades: Dictionary = h.rules["grades"]
	var sold := 0
	var takings := 0.0
	var smoking := 0
	var to_ship: Array[int] = []
	var danger_days := 1 if h.layout.cold_store_level >= 2 else 2 # heat days age crates twice
	for crate in h.inventory.cold_store.duplicate():
		var cid := int(crate["id"])
		var grade := str(crate["grade"])
		var rule: Dictionary = grades.get(grade, {"action": "sell", "buyer": "best"})
		var last_day := grade == "D" and int(crate["days_until_spoil"]) <= danger_days
		var done := false
		match str(rule["action"]):
			"smoke":
				if h.layout.smoker_unlocked and _can_spend(h, SimInventory.SMOKING_FEE):
					done = bool(h.inventory.start_smoking(cid).get("ok", false))
					smoking += 1 if done else 0
			"ship":
				done = not last_day
				if done:
					to_ship.append(cid)
			"sell":
				var net := _sell(cid, str(rule["buyer"]), false)
				done = net >= 0.0
				if done:
					sold += 1
					takings += net
		if not done and last_day:
			var rescue := _sell(cid, "best", false)
			if rescue >= 0.0:
				sold += 1
				takings += rescue
	var smoked_rule: Dictionary = h.rules["smoked"]
	var ship_smoked: Array[int] = []
	for item in h.inventory.smoked_stock.duplicate():
		var sid := int(item["id"])
		if str(smoked_rule["action"]) == "ship":
			ship_smoked.append(sid)
		elif str(smoked_rule["action"]) == "sell":
			var net := _sell(sid, str(smoked_rule["buyer"]), true)
			if net >= 0.0:
				sold += 1
				takings += net
	if sold > 0:
		h.note(Loc.f("Sold %d crate%s for $%.0f.", [sold, "" if sold == 1 else "s", takings]))
	if smoking > 0:
		h.note(Loc.f("Put %d crate%s in the smoker.", [smoking, "" if smoking == 1 else "s"]))
	if to_ship.size() + ship_smoked.size() > 0:
		var q := s.freight.quote(h.id, SimHarbor.HOME, to_ship.size() + ship_smoked.size())
		if _can_spend(h, float(q["cost"])):
			var res := s.freight.ship(h.id, SimHarbor.HOME, to_ship, ship_smoked, [], "manager")
			if bool(res.get("ok", false)):
				h.note(Loc.f("Shipped %d crates to %s.", [to_ship.size() + ship_smoked.size(), SimHarbor.HOME_NAME]))


## Net takings, or -1 when the buyer refuses. "best" asks every buyer here.
func _sell(item_id: int, buyer_id: String, smoked: bool) -> float:
	var market := sim().market
	var who := buyer_id
	if who == "best":
		who = str(market.best_buyer(item_id, smoked).get("buyer_id", ""))
	if who == "":
		return -1.0
	var res := market.sell_item(item_id, who, smoked)
	return float(res["net"]) if bool(res.get("ok", false)) else -1.0


func _manage_repairs(h: SimHarbor) -> void:
	for boat in h.fleet.boats:
		var bid := str(boat["id"])
		if float(boat["condition"]) >= REPAIR_BELOW or h.fleet.is_boat_at_sea(bid):
			continue
		var cost := h.fleet.get_repair_cost(bid)
		if _can_spend(h, cost) and bool(h.fleet.repair_boat(bid).get("ok", false)):
			h.note(Loc.f("Repaired %s for $%.0f.", [str(boat["name"]), cost]))


## Sends idle boats out with rested crew. Boats on a standing order are left
## to it.
func _manage_boats(h: SimHarbor) -> void:
	var idle: Array[String] = []
	for boat in h.fleet.boats:
		var order: Dictionary = boat.get("standing_order", {})
		if not h.fleet.is_boat_at_sea(str(boat["id"])) and not bool(order.get("enabled", false)):
			idle.append(str(boat["id"]))
	for i in range(idle.size()):
		var bid := idle[i]
		var gid := pick_ground(h)
		if gid == "":
			return
		var skipper := h.crew.best_skipper_id(_rested(h, "skipper"))
		if skipper == "":
			h.note(Loc.f("%s waits for a rested skipper.", str(h.fleet.get_boat(bid)["name"])))
			return
		var hands := _rested(h, "deckhand")
		var share := maxi(h.fleet.get_min_deckhands(bid), ceili(float(hands.size()) / float(idle.size() - i)))
		var crew_ids: Array = hands.slice(0, mini(share, h.fleet.get_max_deckhands(bid)))
		var cost := float(h.fleet.trip_forecast(gid, skipper, crew_ids, bid).get("total_cost", 0.0))
		if not _can_spend(h, cost):
			h.note(Loc.f("Trips paused to keep $%.0f in the till.", float(h.rules["cash_floor"])))
			return
		var res := h.fleet.plan_trip(gid, "", skipper, {}, crew_ids, bid)
		if bool(res.get("ok", false)):
			h.note(Loc.f("%s sailed for %s.", [str(h.fleet.get_boat(bid)["name"]), str(res["trip"]["ground_name"])]))
		else:
			h.note(Loc.f("%s: %s", [str(h.fleet.get_boat(bid)["name"]), str(res.get("reason", ""))]))


func _rested(h: SimHarbor, role: String) -> Array[String]:
	var out: Array[String] = []
	for id in h.crew.get_available(role):
		if float(h.crew.get_member(id).get("fatigue", 0.0)) < TIRED_AT:
			out.append(id)
	return out


## The ruled ground, or with "best" the one whose fish stock is healthiest.
func pick_ground(h: SimHarbor) -> String:
	var wanted := str(h.rules.get("ground", "best"))
	if wanted != "best" and h.fleet.is_ground_unlocked(wanted):
		return wanted
	var best := ""
	var best_stock := -1.0
	for g in h.fleet.available_grounds():
		var gid := str(g["id"])
		if not h.fleet.is_ground_unlocked(gid):
			continue
		var stock := sim().ecology.get_ground_stock_avg(gid)
		if stock > best_stock:
			best = gid
			best_stock = stock
	return best


# --- Weekly report ---

func _file_report(h: SimHarbor) -> void:
	var s := sim()
	var money: Dictionary = h.week["money"]
	var fish: Dictionary = h.week["fish"]
	var mgr := get_manager(h)
	var tips: Array[String] = []
	if int(fish["spoiled"]) > 0:
		tips.append(Loc.f("%d fish spoiled. Sell or smoke lower grades sooner.", int(fish["spoiled"])))
	if mgr.is_empty():
		tips.append("No manager in the office: stock waits for you.")
	elif int(h.week["trips"]) == 0:
		tips.append("No boat landed this week. Check crew, hull and cash floor.")
	if tips.is_empty():
		tips.append("A clean week: nothing spoiled.")
	var report := {
		"harbor_id": h.id,
		"harbor_name": h.name,
		"day": s.calendar.total_days,
		"date": [s.calendar.year, s.calendar.season_index, s.calendar.day_of_season],
		"manager": str(mgr.get("name", "")),
		"sales": float(money["sales"]),
		"costs": SimHarbor.ledger_costs(h.week),
		"net": SimHarbor.ledger_net(h.week),
		"money": money.duplicate(),
		"fish": fish.duplicate(),
		"trips": int(h.week["trips"]),
		"in_stock": h.fish_in_stock(),
		"tips": tips,
	}
	h.reports.append(report)
	while h.reports.size() > SimHarbor.MAX_REPORTS:
		h.reports.pop_front()
	h.week = SimHarbor.new_ledger()
	s.branch_report.emit(report)


# --- Save / load ---

func to_dict() -> Dictionary:
	if harbors.is_empty():
		return {}
	var unlocked := {}
	var saved := {}
	for hid: String in harbors:
		unlocked[hid] = true
		saved[hid] = (harbors[hid] as SimHarbor).to_dict()
	return {"unlocked_branches": unlocked, "harbors": saved}


## Saves from M15 only list `unlocked_branches`: those harbors start fresh.
func from_dict(data: Dictionary) -> void:
	harbors.clear()
	var s := sim()
	var saved := SimModule.copy_dict(data.get("harbors", {}))
	var unlocked := SimModule.copy_dict(data.get("unlocked_branches", {}))
	for hid: Variant in unlocked:
		var bid := str(hid)
		if not bool(unlocked[hid]) or not defs_by_id.has(bid):
			continue
		var h := _create_harbor(bid)
		h.opened_day = s.calendar.total_days
		var raw := SimModule.copy_dict(saved.get(bid, {}))
		if not raw.is_empty():
			s.with_harbor(bid, func() -> void: h.from_dict(raw, s.home))

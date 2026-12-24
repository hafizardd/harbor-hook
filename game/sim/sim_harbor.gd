class_name SimHarbor
extends RefCounted
## One harbor of the company (M16 #91): its own cold store, crew, boats and
## buildings. Money, reputation, the fish journal, boat parts and the calendar
## stay company-wide.
##
## HarborSim points `inventory`, `crew`, `fleet` and `layout` at one of these
## at a time (see HarborSim.with_harbor), so every rule and panel written for
## the home harbor also works at a branch.

const HOME := "skarra"
const HOME_NAME := "Skarra Isle"
const MAX_REPORTS: int = 12
const MAX_LOG: int = 6
const MONEY_KINDS: Array[String] = ["sales", "wages", "overhead", "trips", "smoking", "repairs", "freight", "storms", "building", "hiring", "pots", "dishes"]
## Every other kind of money is a cost.
const INCOME_KINDS: Array[String] = ["sales", "dishes"]
const FISH_KINDS: Array[String] = ["landed", "sold", "smoked", "spoiled", "shipped", "received"]
const GRADES: Array[String] = ["A", "B", "C", "D"]

var id: String = HOME
var name: String = HOME_NAME
var inventory: SimInventory
var crew: SimCrew
var fleet: SimFleet
var layout: SimHarborLayout
var pots: SimPots

## Harbor manager (#95): a hired Clerk of level 5+ who stands in the office.
var manager_id: String = ""
var rules: Dictionary = default_rules()
## What the manager did today, newest last.
var log_lines: Array[String] = []
var opened_day: int = 0
var visited: bool = false
## Running figures: this week (reset by the weekly report) and since opening.
var week: Dictionary = new_ledger()
var totals: Dictionary = new_ledger()
var reports: Array[Dictionary] = []


func _init(p_sim: RefCounted, def: Dictionary = {}) -> void:
	id = str(def.get("id", HOME))
	name = str(def.get("name", HOME_NAME))
	inventory = SimInventory.new(p_sim)
	crew = SimCrew.new(p_sim)
	fleet = SimFleet.new(p_sim)
	pots = SimPots.new(p_sim)
	if def.is_empty():
		layout = SimHarborLayout.new(p_sim)
	else:
		var branch_layout := SimBranchLayout.new(p_sim)
		branch_layout.branch_def = def
		layout = branch_layout
	for m: SimModule in [inventory, crew, fleet, layout, pots]:
		m.harbor_id = id


func is_home() -> bool:
	return id == HOME


## The journal, boat parts and grounds are company-wide: branches hold the
## home harbor's containers by reference.
func share_from(home: SimHarbor) -> void:
	inventory.journal = home.inventory.journal
	inventory.discovered_species = home.inventory.discovered_species
	inventory.species_records = home.inventory.species_records
	inventory.journal_claimed = home.inventory.journal_claimed
	fleet.parts = home.fleet.parts
	fleet.grounds = home.fleet.grounds
	fleet.grounds_by_id = home.fleet.grounds_by_id


static func new_ledger() -> Dictionary:
	var money := {}
	for k in MONEY_KINDS:
		money[k] = 0.0
	var fish := {}
	for k in FISH_KINDS:
		fish[k] = 0
	return {"money": money, "fish": fish, "trips": 0}


static func default_rules() -> Dictionary:
	var grades := {}
	for g in GRADES:
		grades[g] = {"action": "sell", "buyer": "best"}
	return {
		"grades": grades,
		"smoked": {"action": "sell", "buyer": "best"},
		"keep_sailing": true,
		"ground": "best",
		"auto_repair": true,
		"cash_floor": 200.0,
	}


func book(kind: String, amount: float) -> void:
	for ledger: Dictionary in [week, totals]:
		var money: Dictionary = ledger["money"]
		var fish: Dictionary = ledger["fish"]
		if money.has(kind):
			money[kind] = snappedf(float(money[kind]) + amount, 0.01)
		elif fish.has(kind):
			fish[kind] = int(fish[kind]) + int(amount)
		elif kind == "trip_count":
			ledger["trips"] = int(ledger["trips"]) + int(amount)


static func ledger_costs(ledger: Dictionary) -> float:
	var total := 0.0
	var money: Dictionary = ledger.get("money", {})
	for k: Variant in money:
		if not INCOME_KINDS.has(str(k)):
			total += float(money[k])
	return snappedf(total, 0.01)


static func ledger_net(ledger: Dictionary) -> float:
	var income := 0.0
	for k in INCOME_KINDS:
		income += float((ledger.get("money", {}) as Dictionary).get(k, 0.0))
	return snappedf(income - ledger_costs(ledger), 0.01)


## Fish on hand: fresh, in the smoker and smoked.
func fish_in_stock() -> int:
	var total := 0
	for list: Array[Dictionary] in [inventory.cold_store, inventory.processing_batches, inventory.smoked_stock]:
		for crate in list:
			total += int(crate.get("qty", 0))
	return total


func note(line: String) -> void:
	log_lines.append(line)
	while log_lines.size() > MAX_LOG:
		log_lines.pop_front()


# --- Save / load (branches only; the home harbor saves through its modules) ---

func to_dict() -> Dictionary:
	var inv := inventory.to_dict()
	for k: String in ["journal", "discovered_species", "species_records", "journal_claimed"]:
		inv.erase(k)
	var fl := fleet.to_dict()
	for k: String in ["parts", "unlocked_grounds", "active_trip"]:
		fl.erase(k)
	return {
		"inventory": inv,
		"crew": crew.to_dict(),
		"fleet": fl,
		"harbor_layout": layout.to_dict(),
		"pots": pots.to_dict(),
		"manager_id": manager_id,
		"rules": rules.duplicate(true),
		"log": log_lines.duplicate(),
		"opened_day": opened_day,
		"visited": visited,
		"week": week.duplicate(true),
		"totals": totals.duplicate(true),
		"reports": reports.duplicate(true),
	}


## Missing keys keep their defaults, so saves from before M16 load cleanly.
func from_dict(data: Dictionary, home: SimHarbor) -> void:
	if data.has("harbor_layout"):
		layout.from_dict(SimModule.copy_dict(data["harbor_layout"]))
	pots.from_dict(SimModule.copy_dict(data.get("pots", {})))
	if data.has("inventory"):
		inventory.from_dict(SimModule.copy_dict(data["inventory"]))
	if data.has("fleet"):
		fleet.parts = {}
		fleet.from_dict(SimModule.copy_dict(data["fleet"]))
	share_from(home)
	if data.has("crew"):
		crew.from_dict(SimModule.copy_dict(data["crew"]))
	manager_id = str(data.get("manager_id", ""))
	rules = merge_rules(SimModule.copy_dict(data.get("rules", {})))
	log_lines.clear()
	var raw_log: Variant = data.get("log", [])
	if typeof(raw_log) == TYPE_ARRAY:
		for line: Variant in (raw_log as Array):
			log_lines.append(str(line))
	opened_day = int(data.get("opened_day", 0))
	visited = bool(data.get("visited", false))
	week = _merge_ledger(SimModule.copy_dict(data.get("week", {})))
	totals = _merge_ledger(SimModule.copy_dict(data.get("totals", {})))
	reports = SimModule.copy_dict_array(data.get("reports", []))


## Fills gaps in a rule set from the defaults and drops unknown actions.
static func merge_rules(raw: Dictionary) -> Dictionary:
	var out := default_rules()
	var raw_grades: Variant = raw.get("grades", {})
	if typeof(raw_grades) == TYPE_DICTIONARY:
		for g in GRADES:
			out["grades"][g] = _clean_rule((raw_grades as Dictionary).get(g, {}), ["sell", "smoke", "ship", "hold"])
	out["smoked"] = _clean_rule(raw.get("smoked", {}), ["sell", "ship", "hold"])
	out["keep_sailing"] = bool(raw.get("keep_sailing", true))
	out["ground"] = str(raw.get("ground", "best"))
	out["auto_repair"] = bool(raw.get("auto_repair", true))
	out["cash_floor"] = maxf(0.0, float(raw.get("cash_floor", 200.0)))
	return out


static func _clean_rule(raw: Variant, actions: Array[String]) -> Dictionary:
	var rule: Dictionary = raw as Dictionary if typeof(raw) == TYPE_DICTIONARY else {}
	var action := str(rule.get("action", "sell"))
	return {"action": action if action in actions else "sell", "buyer": str(rule.get("buyer", "best"))}


static func _merge_ledger(raw: Dictionary) -> Dictionary:
	var out := new_ledger()
	for part: String in ["money", "fish"]:
		var src: Variant = raw.get(part, {})
		if typeof(src) != TYPE_DICTIONARY:
			continue
		var dst: Dictionary = out[part]
		for k: Variant in dst.keys():
			var v: Variant = (src as Dictionary).get(k, 0)
			dst[k] = float(v) if part == "money" else int(v)
	out["trips"] = int(raw.get("trips", 0))
	return out

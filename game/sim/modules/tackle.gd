class_name SimTackle
extends SimModule
## Lure box and bait store (PLAN §8.2): the seven lures, wear, loss, and the
## Bait Station recipes that turn grade-D or small hand-caught fish into bait.

const DATA_PATH := "res://data/lures.json"
const BAIT_LURE_ID := "bait"
const STARTER_STOCK := {"spoon": 3, "jig": 2, "shad": 2}
const STARTER_CUT_BAIT: int = 2
const WEAR_PER_CAST: float = 0.04
## Old saves and the M9 Seal Rocks reward used bait_rig; the popper replaces it.
const LURE_ALIASES := {"bait_rig": "popper"}

var lures: Array[Dictionary] = []
var lures_by_id: Dictionary = {}
## lure id -> how many are in the box.
var stock: Dictionary = {}
## lure id -> 0..1 wear; a worn lure draws fewer bites.
var wear: Dictionary = {}
var bait_cut: int = 0
var bait_live: int = 0
## Non-starter lures already copied from the company's journal unlocks.
var unlocked_applied: Dictionary = {}


func module_id() -> String:
	return "tackle"


func load_data() -> void:
	SimModule.load_json_list(DATA_PATH, "lures", lures, lures_by_id)
	seed_starters()


## The box a new skipper starts with (also upgrades old saves with no module).
func seed_starters() -> void:
	stock.clear()
	wear.clear()
	unlocked_applied.clear()
	for id: String in STARTER_STOCK:
		if lures_by_id.has(id):
			stock[id] = int(STARTER_STOCK[id])
			wear[id] = 0.0
	bait_cut = STARTER_CUT_BAIT
	bait_live = 0


func lure_data(lure_id: String) -> Dictionary:
	return lures_by_id.get(_alias(lure_id), {})


func is_bait_lure(lure_id: String) -> bool:
	return _alias(lure_id) == BAIT_LURE_ID


## True when the box can put this lure in the water right now.
func lure_available(lure_id: String) -> bool:
	var id := _alias(lure_id)
	if id == BAIT_LURE_ID:
		return bait_cut + bait_live > 0
	return int(stock.get(id, 0)) > 0


## Lures in stock, in data order, with count and wear merged for the strip.
func available_lures() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lure in lures:
		var id := str(lure.get("id", ""))
		if id == "" or not lure_available(id):
			continue
		var entry := lure.duplicate(true)
		entry["count"] = bait_total() if id == BAIT_LURE_ID else int(stock.get(id, 0))
		entry["wear"] = float(wear.get(id, 0.0))
		out.append(entry)
	return out


## Every lure in the data file, in stock or not, for the shop strip.
func catalog() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lure in lures:
		var entry := lure.duplicate(true)
		var id := str(lure.get("id", ""))
		entry["count"] = bait_total() if id == BAIT_LURE_ID else int(stock.get(id, 0))
		entry["wear"] = float(wear.get(id, 0.0))
		out.append(entry)
	return out


func add_lure(lure_id: String, count: int = 1) -> int:
	var id := _alias(lure_id)
	if id == "" or not lures_by_id.has(id) or count <= 0:
		return 0
	if id == BAIT_LURE_ID:
		bait_cut += count
	else:
		stock[id] = int(stock.get(id, 0)) + count
		if not wear.has(id):
			wear[id] = 0.0
	unlocked_applied[id] = true
	return count


## What one lure costs today, with the town's discount.
func lure_price(lure_id: String) -> int:
	var base := int(lure_data(lure_id).get("cost", 10))
	var s := sim()
	var disc := s.town.get_lure_discount() if s != null and s.town != null else 0.0
	return maxi(1, int(round(float(base) * (1.0 - disc)))) if disc > 0.0 else base


## Buy one lure at the Net Loft. Bait is crafted, not bought.
func buy_lure(lure_id: String) -> Dictionary:
	var id := _alias(lure_id)
	if not lures_by_id.has(id):
		return {"ok": false, "reason": "Unknown lure."}
	if id == BAIT_LURE_ID:
		return {"ok": false, "reason": "Craft bait at the Bait Station."}
	var s := sim()
	var task := s.unlocks.reason("lure:" + id) if s != null else ""
	if task != "":
		return {"ok": false, "reason": Loc.f("%s.", task)}
	var price := lure_price(id)
	if s == null or s.company.money < float(price):
		return {"ok": false, "reason": Loc.f("Need $%d for the %s.", [price, str(lure_data(id).get("name", id))])}
	s.company.add_money(-float(price))
	stock[id] = int(stock.get(id, 0)) + 1
	# A fresh lure is a fresh lure: buying also retires the stack's wear.
	wear[id] = 0.0
	return {"ok": true, "reason": "", "count": int(stock[id]), "price": price}


## Restores lure wear (free perk from the restored Net-maker's Cottage).
func repair_all_lures() -> int:
	var repaired := 0
	for k: Variant in wear.keys():
		var w := float(wear[k])
		if w > 0.0:
			wear[k] = 0.0
			repaired += 1
	return repaired


func bait_total() -> int:
	return bait_cut + bait_live


## "live" when live bait is in the bucket, else "cut", else "".
func bait_quality() -> String:
	if bait_live > 0:
		return "live"
	if bait_cut > 0:
		return "cut"
	return ""


## Grade-D or bycatch fish become cut bait; small hand-caught fish become live
## bait. One crate gives one bait per fish and leaves the cold store.
func craft_cut_bait(crate_id: int) -> Dictionary:
	return _craft(crate_id, false)


func craft_live_bait(crate_id: int) -> Dictionary:
	return _craft(crate_id, true)


func _craft(crate_id: int, live: bool) -> Dictionary:
	var s := sim()
	if s == null:
		return {"ok": false, "reason": "No harbor."}
	if not s.home.layout.bait_station_unlocked:
		return {"ok": false, "reason": Loc.f("Build the Bait Station ($%d).", int(SimHarborLayout.BAIT_STATION_COST))}
	var idx := SimInventory.find_item_index(s.home.inventory.cold_store, crate_id)
	if idx < 0:
		return {"ok": false, "reason": "Crate not found in cold store."}
	var crate: Dictionary = s.home.inventory.cold_store[idx]
	var qty := maxi(1, int(crate.get("qty", 1)))
	var weight_each := float(crate.get("weight_kg", 0.0)) / float(qty)
	var ok := false
	if live:
		ok = bool(crate.get("hand_caught", false)) and weight_each <= 0.6
	else:
		var sp := s.species_db.get_by_id(str(crate.get("species_id", "")))
		ok = str(crate.get("grade", "")) == "D" or bool(sp.get("bycatch", false))
	if not ok:
		return {
			"ok": false,
			"reason": "Live bait needs small hand-caught fish; cut bait needs Grade D or bycatch.",
		}
	s.home.inventory.cold_store.remove_at(idx)
	if live:
		bait_live += qty
	else:
		bait_cut += qty
	return {"ok": true, "reason": "", "count": qty, "quality": "live" if live else "cut"}


## Applies a finished session to the box: wear per cast, lost lures, bait used.
func apply_session(result: CatchResult) -> void:
	if result == null:
		return
	var uses: Dictionary = result.lure_uses
	for raw_id: Variant in uses.keys():
		var id := _alias(str(raw_id))
		if id == BAIT_LURE_ID or not lures_by_id.has(id):
			continue
		var casts := int(uses[raw_id])
		wear[id] = minf(1.0, float(wear.get(id, 0.0)) + float(casts) * WEAR_PER_CAST)
	for raw_lost: Variant in result.lost_lure_ids:
		var lost := _alias(str(raw_lost))
		if lost == "" or lost == BAIT_LURE_ID or not lures_by_id.has(lost):
			continue
		stock[lost] = maxi(0, int(stock.get(lost, 0)) - 1)
	var bait_casts := int(uses.get(BAIT_LURE_ID, 0))
	if result.bait_used_live + result.bait_used_cut > 0:
		bait_live = maxi(0, bait_live - result.bait_used_live)
		bait_cut = maxi(0, bait_cut - result.bait_used_cut)
	elif bait_casts > 0:
		if result.bait_kind == "live":
			bait_live = maxi(0, bait_live - bait_casts)
		elif result.bait_kind == "cut":
			bait_cut = maxi(0, bait_cut - bait_casts)


## Copies journal reward lures the company earned before this module existed.
func sync_unlocks() -> void:
	var s := sim()
	if s == null:
		return
	for raw: Variant in s.company.unlocked_lures:
		var id := _alias(str(raw))
		if id == "" or not lures_by_id.has(id) or unlocked_applied.has(id):
			continue
		if id == BAIT_LURE_ID:
			bait_cut += 1
		else:
			stock[id] = int(stock.get(id, 0)) + 1
			if not wear.has(id):
				wear[id] = 0.0
		unlocked_applied[id] = true


func _alias(lure_id: String) -> String:
	return str(LURE_ALIASES.get(lure_id, lure_id))


func to_dict() -> Dictionary:
	return {
		"stock": stock.duplicate(true),
		"wear": wear.duplicate(true),
		"bait_cut": bait_cut,
		"bait_live": bait_live,
		"unlocked_applied": unlocked_applied.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	stock = SimModule.copy_dict(data.get("stock", {}))
	wear = SimModule.copy_dict(data.get("wear", {}))
	bait_cut = int(data.get("bait_cut", 0))
	bait_live = int(data.get("bait_live", 0))
	var saved_applied := SimModule.copy_dict(data.get("unlocked_applied", {}))
	unlocked_applied = saved_applied
	# Only a save with no tackle module gets the starter box: an empty box is
	# a real state (every lure lost) and must stay empty.
	if not data.has("stock"):
		seed_starters()
		unlocked_applied = saved_applied
	var merged_stock: Dictionary = {}
	for raw_id: Variant in stock.keys():
		var id := _alias(str(raw_id))
		merged_stock[id] = int(merged_stock.get(id, 0)) + int(stock[raw_id])
	stock = merged_stock
	var merged_wear: Dictionary = {}
	for raw_id: Variant in wear.keys():
		var id := _alias(str(raw_id))
		merged_wear[id] = maxf(float(merged_wear.get(id, 0.0)), float(wear[raw_id]))
	wear = merged_wear
	for id: String in stock.keys():
		if not wear.has(id):
			wear[id] = 0.0
	sync_unlocks()

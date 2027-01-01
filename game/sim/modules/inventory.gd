class_name SimInventory
extends SimModule
## Cold-store crates (with the spoil clock), smoking batches, smoked stock,
## the species the company has discovered, and the fish-journal collection state.

const SMOKING_FEE: float = 4.0
const CANNING_FEE: float = 10.0
const CANNING_MAX_CRATES: int = 4
const CANNING_DAYS: int = 2

var cold_store: Array[Dictionary] = []
var processing_batches: Array[Dictionary] = []
var smoked_stock: Array[Dictionary] = []
var canning_batches: Array[Dictionary] = []
var canned_stock: Array[Dictionary] = []
var discovered_species: Dictionary = {}
var crates_smoked: int = 0
var crates_canned: int = 0
var sales_counter_enabled: bool = true
## Heaviest hand-caught fish per species: { species_id: {weight_kg, length_cm} }.
var species_records: Dictionary = {}
## Fish journal: species_id -> {caught, morphs, first, best_lure, best_lure_count, lures}.
var journal: Dictionary = {}
## Grounds whose completion reward has been paid: ground_id -> true.
var journal_claimed: Dictionary = {}


func module_id() -> String:
	return "inventory"


func stock_list(is_smoked: bool, is_canned: bool = false) -> Array[Dictionary]:
	if is_canned:
		return canned_stock
	return smoked_stock if is_smoked else cold_store


## Days a crate keeps its grade, in this Cold Store or in one of another level.
func get_spoil_interval_days(level: int = 0) -> int:
	# Level 1 = 2 days/step, Level 2 = 3 days/step; fewer on a harder level.
	var store := level if level > 0 else sim().layout.cold_store_level
	return maxi(1, int(round(float(1 + store) * sim().difficulty.factor("spoil_days"))))


## A hot day ages fish twice as fast in a Cold Store without good walls.
func is_heat_spoiling() -> bool:
	var s := sim()
	return (
		s != null and s.weather != null and s.weather.is_heat_day()
		and s.layout.cold_store_level < 2
		and not (s.town != null and s.town.is_open("ice_house"))
	)


func ingest_catch_result(result: CatchResult, cost_basis: float = 0.0) -> Array[Dictionary]:
	if result == null or result.catches.is_empty():
		return []
	var s := sim()

	# Group sellable catches by (species_id, grade, hand, morph) into clean crates.
	var grouped: Dictionary = {}
	var sellable := 0
	for c in result.catches:
		var sp_id := str(c["species_id"])
		var grade := str(c["grade"])
		var hand := bool(c.get("hand_caught", false))
		var alive := bool(c.get("alive", false))
		var morph := str(c.get("morph", "normal"))
		if morph == "":
			morph = "normal"

		record_journal(c)
		if not discovered_species.has(sp_id):
			discovered_species[sp_id] = true
			s.company.know_how += 3 if hand else 1
		if hand or SpeciesDB.is_pot_only(s.species_db.get_by_id(sp_id)):
			update_record(c)
		s.company.owner_xp += int(c.get("xp", 0))
		if s.quests != null:
			s.quests.on_catch(c)
		var loc_ground := "harbor_shallows" if result.location == "pier" else ("outer_shelf" if result.location == "boat" else result.location)
		s.unlocks.on_catch(c, loc_ground)

		# Catch-and-release fish and legends never reach the cold store.
		if bool(c.get("is_legendary", false)) and s.aquarium != null:
			s.aquarium.mount_trophy(c)
		if bool(c.get("released", false)) or bool(c.get("is_legendary", false)):
			continue
		# Record light ecology pressure for hand-caught fish (crew trips record directly in SimFleet).
		if hand and s.ecology != null and result.location != "":
			s.ecology.record_catch(loc_ground, sp_id, 1, float(c.get("weight_kg", 0.0)), true)

		# Hand-caught fish keep their own crates: some buyers pay a premium for the tag.
		# Live-well fish also keep their own crates for the aquarium's alive chain.
		var key := "%s|%s|%s|%s|%s" % [sp_id, grade, "hand" if hand else "net", "alive" if alive else "iced", morph]
		if not grouped.has(key):
			grouped[key] = {
				"species_id": sp_id,
				"species_name": str(c["species_name"]),
				"grade": grade,
				"qty": 0,
				"weight_kg": 0.0,
				"price_sum": 0,
				"hand_caught": hand,
				"alive": alive,
				"morph": morph,
			}
		grouped[key]["qty"] = int(grouped[key]["qty"]) + 1
		grouped[key]["price_sum"] = int(grouped[key]["price_sum"]) + int(c["base_price"])
		grouped[key]["weight_kg"] = snappedf(float(grouped[key]["weight_kg"]) + float(c["weight_kg"]), 0.01)
		sellable += 1

	s.company.know_how += 1
	var total_fish := maxi(1, sellable)
	var new_crates: Array[Dictionary] = []
	for g in grouped.values():
		var share_cost := snappedf(cost_basis * (float(g["qty"]) / float(total_fish)), 0.01)
		var crate := {
			"id": s.next_id(),
			"species_id": g["species_id"],
			"species_name": g["species_name"],
			"qty": g["qty"],
			"weight_kg": g["weight_kg"],
			"grade": g["grade"],
			"morph": g["morph"],
			"days_in_store": 0,
			"days_until_spoil": get_spoil_interval_days(),
			# Clean fights raise a fish's price, so a crate carries the average.
			"base_price": int(round(float(g["price_sum"]) / float(maxi(1, int(g["qty"]))))),
			"hand_caught": g["hand_caught"],
			"alive": g["alive"],
			"cost_basis": share_cost,
		}
		cold_store.append(crate)
		new_crates.append(crate)

	s.book("landed", float(sellable))
	if not new_crates.is_empty():
		s.emit_local(&"catch_landed", [new_crates])
	return new_crates


## Default journal entry for a species nobody has caught yet.
func _journal_default() -> Dictionary:
	return {
		"caught": 0,
		"morphs": {},
		"first": false,
		"best_lure": "",
		"best_lure_count": 0,
		"lures": {},
	}


## The journal page data for a species; defaults keep the UI simple.
func journal_entry(species_id: String) -> Dictionary:
	var raw: Variant = journal.get(species_id, {})
	if typeof(raw) != TYPE_DICTIONARY or (raw as Dictionary).is_empty():
		return _journal_default()
	var entry: Dictionary = (raw as Dictionary).duplicate(true)
	var defaults := _journal_default()
	for key in defaults.keys():
		if not entry.has(key):
			entry[key] = defaults[key]
	return entry


## Records one catch in the journal: count, morph tally and best lure by count.
func record_journal(catch_entry: Dictionary) -> void:
	var sp_id := str(catch_entry.get("species_id", ""))
	if sp_id == "":
		return
	var page := journal_entry(sp_id)
	var caught := int(page["caught"]) + 1
	page["caught"] = caught
	if caught == 1:
		page["first"] = true

	var morph := str(catch_entry.get("morph", "normal"))
	if morph == "":
		morph = "normal"
	var morphs: Dictionary = page["morphs"]
	morphs[morph] = int(morphs.get(morph, 0)) + 1

	var lure_id := str(catch_entry.get("lure_id", ""))
	if lure_id != "":
		var lures: Dictionary = page["lures"]
		var lure_count := int(lures.get(lure_id, 0)) + 1
		lures[lure_id] = lure_count
		if lure_count > int(page["best_lure_count"]):
			page["best_lure"] = lure_id
			page["best_lure_count"] = lure_count
	journal[sp_id] = page


## {discovered, total, complete, claimed} for one ground's catchable species.
func journal_progress(ground_id: String) -> Dictionary:
	var s := sim()
	var species: Array[Dictionary] = []
	if s != null:
		species = s.species_db.catchable_species(ground_id)
	var discovered := 0
	for sp in species:
		if int(journal_entry(str(sp.get("id", "")))["caught"]) > 0:
			discovered += 1
	var total := species.size()
	return {
		"discovered": discovered,
		"total": total,
		"complete": total > 0 and discovered >= total,
		"claimed": journal_claimed.has(ground_id),
	}


## Grants each newly completed ground's journal reward once and returns them.
func check_ground_rewards() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var s := sim()
	if s == null:
		return out
	for ground in s.fleet.grounds:
		var gid := str(ground.get("id", ""))
		if gid == "" or journal_claimed.has(gid):
			continue
		if not bool(journal_progress(gid)["complete"]):
			continue
		journal_claimed[gid] = true
		var raw: Variant = ground.get("journal", {})
		var reward: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else {}
		var title := str(reward.get("title", ""))
		var lure := str(reward.get("lure", ""))
		var know_how := int(reward.get("know_how", 0))
		var reputation := float(reward.get("reputation", 0.0))
		if title != "":
			s.company.grant_title(title)
		if lure != "":
			s.company.grant_lure(lure)
			s.tackle.add_lure(lure, 1)
		s.company.know_how += know_how
		if reputation != 0.0:
			s.company.add_reputation(reputation)
		out.append({
			"ground_id": gid,
			"ground_name": str(ground.get("name", gid)),
			"title": title,
			"lure": lure,
			"know_how": know_how,
			"reputation": reputation,
		})
	return out


## Stores the catch as the species record if it is the heaviest hand-caught one.
## Returns true when it set a new record.
func update_record(entry: Dictionary) -> bool:
	var sp_id := str(entry.get("species_id", ""))
	var w := float(entry.get("weight_kg", 0.0))
	if sp_id == "" or w <= get_record_weight(sp_id):
		return false
	species_records[sp_id] = {"weight_kg": w, "length_cm": float(entry.get("length_cm", 0.0))}
	return true


## 0.0 when the species has no record yet.
func get_record_weight(species_id: String) -> float:
	return float((species_records.get(species_id, {}) as Dictionary).get("weight_kg", 0.0))


## Takes `qty` fish out of a fresh crate; an emptied crate is gone.
func take_fish(crate_id: int, qty: int) -> void:
	var index := find_item_index(cold_store, crate_id)
	var crate := cold_store[index]
	var had := int(crate["qty"])
	if qty >= had:
		cold_store.remove_at(index)
		return
	var left := float(had - qty) / float(had)
	crate["qty"] = had - qty
	crate["weight_kg"] = snappedf(float(crate.get("weight_kg", 0.0)) * left, 0.01)
	crate["cost_basis"] = snappedf(float(crate.get("cost_basis", 0.0)) * left, 0.01)


func start_smoking(crate_id: int) -> Dictionary:
	var s := sim()
	if not s.layout.smoker_unlocked:
		return {"ok": false, "reason": "Smoker not unlocked ($140)."}
	var idx := find_item_index(cold_store, crate_id)
	if idx < 0:
		return {"ok": false, "reason": "Crate not found in cold store."}
	if s.company.money < SMOKING_FEE:
		return {"ok": false, "reason": "Need $4 for smoking wood & salt."}

	var crate: Dictionary = cold_store[idx]
	cold_store.remove_at(idx)
	s.company.add_money(-SMOKING_FEE)
	s.book("smoking", SMOKING_FEE)
	s.book("smoked", float(crate.get("qty", 0)))
	var batch := crate.duplicate(true)
	var days_needed := 1
	var proc_fx := s.crew.harbor_perk_effects() if s.crew != null else {}
	if int(proc_fx.get("batch_days_delta", 0)) < 0:
		days_needed = 1 # Quick Hands finishes same-day or faster
		batch["quick_hands"] = true
	batch["days_remaining"] = days_needed
	batch["cost_basis"] = snappedf(float(batch.get("cost_basis", 0.0)) + SMOKING_FEE, 0.01)
	processing_batches.append(batch)
	crates_smoked += 1
	if s.crew != null:
		var procs: Array[String] = []
		for m in s.crew.hired_staff:
			if str(m.get("role", "")) == "processor":
				procs.append(str(m["id"]))
		if not procs.is_empty():
			s.crew.grant_xp(procs, 18, "smoking")
	return {"ok": true, "batch": batch}


## Starts a Cannery batch (#245): up to 4 fresh crates of any grade, $10 fee,
## ready in 2 days (1 day with a Processor posted at the Cannery or Quick Hands).
func start_canning(crate_ids: Array) -> Dictionary:
	var s := sim()
	if not s.is_home_view() or not s.layout.has_building("cannery"):
		return {"ok": false, "reason": "Build the Cannery on the Harbor Board first."}
	if crate_ids.is_empty():
		return {"ok": false, "reason": "Pick at least one crate to can."}
	if crate_ids.size() > CANNING_MAX_CRATES:
		return {"ok": false, "reason": Loc.f("A canning batch holds at most %d crates.", CANNING_MAX_CRATES)}
	if s.company.money < CANNING_FEE:
		return {"ok": false, "reason": Loc.f("Need %s for tins and canning supplies.", Money.text(CANNING_FEE))}

	var seen: Dictionary = {}
	var chosen: Array[Dictionary] = []
	for raw_id: Variant in crate_ids:
		var cid := int(raw_id)
		if seen.has(cid):
			continue
		var idx := find_item_index(cold_store, cid)
		if idx < 0:
			return {"ok": false, "reason": "Crate not found in cold store."}
		seen[cid] = true
		chosen.append(cold_store[idx])
	if chosen.is_empty():
		return {"ok": false, "reason": "Crate not found in cold store."}

	# Remove chosen crates from cold_store
	var kept: Array[Dictionary] = []
	for c in cold_store:
		if not seen.has(int(c.get("id", -1))):
			kept.append(c)
	cold_store = kept

	s.company.add_money(-CANNING_FEE)
	s.book("smoking", CANNING_FEE)
	var total_qty := 0
	var items_copy: Array[Dictionary] = []
	var fee_share := snappedf(CANNING_FEE / float(chosen.size()), 0.01)
	for c in chosen:
		var item := c.duplicate(true)
		item["cost_basis"] = snappedf(float(item.get("cost_basis", 0.0)) + fee_share, 0.01)
		total_qty += int(item.get("qty", 0))
		items_copy.append(item)
	s.book("smoked", float(total_qty))

	var days_needed := CANNING_DAYS
	var proc_at_cannery := s.crew != null and s.crew.has_processor_at_cannery()
	var proc_fx := s.crew.harbor_perk_effects() if s.crew != null else {}
	if proc_at_cannery or int(proc_fx.get("batch_days_delta", 0)) < 0:
		days_needed = 1

	var batch := {
		"id": s.next_id(),
		"items": items_copy,
		"crate_count": items_copy.size(),
		"total_qty": total_qty,
		"days_remaining": days_needed,
		"total_days": days_needed,
		"cost_basis": CANNING_FEE,
	}
	canning_batches.append(batch)
	crates_canned += items_copy.size()
	if s.crew != null:
		var procs: Array[String] = []
		for m in s.crew.hired_staff:
			if str(m.get("role", "")) == "processor":
				procs.append(str(m["id"]))
		if not procs.is_empty():
			s.crew.grant_xp(procs, 18, "canning")
	return {"ok": true, "batch": batch}


## Ages every cold-store crate one day; returns the grade drops / spoilages.
func tick_spoil_clock() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var s := sim()
	var interval := get_spoil_interval_days()
	var heat_penalty := is_heat_spoiling() # summer heatwave (M14 #78)
	var aged := age_crates(cold_store, 2 if heat_penalty else 1, interval, heat_penalty)
	cold_store = aged["kept"]
	events = aged["events"]
	s.book("spoiled", float(aged["spoiled_fish"]))
	if not events.is_empty():
		s.emit_local(&"spoil_occurred", [events])
	return events


## One day of the spoil clock for a list of crates: {kept, events, spoiled_fish}.
## Shared by the cold stores and the ferry hold.
static func age_crates(list: Array[Dictionary], step: int, interval: int, heat: bool = false) -> Dictionary:
	var kept: Array[Dictionary] = []
	var events: Array[Dictionary] = []
	var spoiled_fish := 0
	var grades := SimMarket.GRADE_ORDER
	for crate in list:
		crate["days_in_store"] = int(crate["days_in_store"]) + 1
		crate["days_until_spoil"] = int(crate["days_until_spoil"]) - step
		if int(crate["days_until_spoil"]) > 0:
			kept.append(crate)
			continue
		var g_idx := grades.find(str(crate["grade"]))
		if g_idx >= 0 and g_idx < grades.size() - 1:
			var old_g := str(crate["grade"])
			crate["grade"] = grades[g_idx + 1]
			crate["days_until_spoil"] = interval
			events.append({"id": crate["id"], "species": crate["species_name"], "from": old_g, "to": crate["grade"], "heatwave": heat})
			kept.append(crate)
		else:
			spoiled_fish += int(crate.get("qty", 0))
			events.append({"id": crate["id"], "species": crate["species_name"], "from": "D", "to": "spoiled", "heatwave": heat})
	return {"kept": kept, "events": events, "spoiled_fish": spoiled_fish}


func tick_processing() -> void:
	if processing_batches.is_empty() and canning_batches.is_empty():
		return
	var s := sim()
	var remaining: Array[Dictionary] = []
	for batch in processing_batches:
		var step := 2 if bool(batch.get("quick_hands", false)) else 1
		batch["days_remaining"] = int(batch["days_remaining"]) - step
		if int(batch["days_remaining"]) <= 0:
			var smoked_item := {
				"id": s.next_id(),
				"species_id": batch["species_id"],
				"species_name": batch["species_name"],
				"qty": batch["qty"],
				"weight_kg": batch["weight_kg"],
				"grade": batch["grade"],
				"morph": str(batch.get("morph", "normal")),
				"base_price": batch["base_price"],
				"hand_caught": bool(batch.get("hand_caught", false)),
				# Smoking ends the live-well chain.
				"alive": false,
				"cost_basis": batch["cost_basis"],
			}
			smoked_stock.append(smoked_item)
			if s.crew != null and s.tackle != null:
				var pfx := s.crew.harbor_perk_effects()
				var bait_bonus := int(pfx.get("batch_bait", 0))
				if bait_bonus > 0:
					s.tackle.bait_cut += bait_bonus
		else:
			remaining.append(batch)
	processing_batches = remaining

	if not canning_batches.is_empty():
		var still_canning: Array[Dictionary] = []
		for batch in canning_batches:
			batch["days_remaining"] = int(batch["days_remaining"]) - 1
			if int(batch["days_remaining"]) <= 0:
				var items: Array = batch.get("items", []) as Array
				for raw_item: Variant in items:
					if typeof(raw_item) != TYPE_DICTIONARY:
						continue
					var c: Dictionary = raw_item as Dictionary
					var tin_item := {
						"id": s.next_id(),
						"species_id": c["species_id"],
						"species_name": c["species_name"],
						"qty": c["qty"],
						"weight_kg": c["weight_kg"],
						"grade": c["grade"],
						"morph": str(c.get("morph", "normal")),
						"base_price": c["base_price"],
						"hand_caught": bool(c.get("hand_caught", false)),
						"alive": false,
						"is_canned": true,
						"cost_basis": float(c.get("cost_basis", 0.0)),
					}
					canned_stock.append(tin_item)
				if s.crew != null and s.tackle != null:
					var pfx := s.crew.harbor_perk_effects()
					var bait_bonus := int(pfx.get("batch_bait", 0))
					if bait_bonus > 0:
						s.tackle.bait_cut += bait_bonus
			else:
				still_canning.append(batch)
		canning_batches = still_canning


static func find_item_index(list: Array[Dictionary], item_id: int) -> int:
	for i in range(list.size()):
		if int(list[i].get("id", -1)) == item_id:
			return i
	return -1


func to_dict() -> Dictionary:
	return {
		"cold_store": cold_store.duplicate(true),
		"processing_batches": processing_batches.duplicate(true),
		"smoked_stock": smoked_stock.duplicate(true),
		"canning_batches": canning_batches.duplicate(true),
		"canned_stock": canned_stock.duplicate(true),
		"discovered_species": discovered_species.duplicate(true),
		"crates_smoked": crates_smoked,
		"crates_canned": crates_canned,
		"sales_counter_enabled": sales_counter_enabled,
		"species_records": species_records.duplicate(true),
		"journal": journal.duplicate(true),
		"journal_claimed": journal_claimed.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	cold_store = SimModule.copy_dict_array(data.get("cold_store", []))
	processing_batches = SimModule.copy_dict_array(data.get("processing_batches", []))
	smoked_stock = SimModule.copy_dict_array(data.get("smoked_stock", []))
	canning_batches = SimModule.copy_dict_array(data.get("canning_batches", []))
	canned_stock = SimModule.copy_dict_array(data.get("canned_stock", []))
	discovered_species = SimModule.copy_dict(data.get("discovered_species", {}))
	crates_smoked = int(data.get("crates_smoked", 0))
	crates_canned = int(data.get("crates_canned", 0))
	sales_counter_enabled = bool(data.get("sales_counter_enabled", true))
	species_records = SimModule.copy_dict(data.get("species_records", {}))
	# Old saves have no journal: start empty, pages default on read.
	journal = SimModule.copy_dict(data.get("journal", {}))
	journal_claimed = SimModule.copy_dict(data.get("journal_claimed", {}))

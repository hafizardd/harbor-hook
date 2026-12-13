class_name SimInventory
extends SimModule
## Cold-store crates (with the spoil clock), smoking batches, smoked stock and
## the species the company has discovered.

const SMOKING_FEE: float = 4.0

var cold_store: Array[Dictionary] = []
var processing_batches: Array[Dictionary] = []
var smoked_stock: Array[Dictionary] = []
var discovered_species: Dictionary = {}
var crates_smoked: int = 0
## Heaviest hand-caught fish per species: { species_id: {weight_kg, length_cm} }.
var species_records: Dictionary = {}


func module_id() -> String:
	return "inventory"


func stock_list(is_smoked: bool) -> Array[Dictionary]:
	return smoked_stock if is_smoked else cold_store


func get_spoil_interval_days() -> int:
	return 1 + sim().layout.cold_store_level # Level 1 = 2 days/step, Level 2 = 3 days/step


func ingest_catch_result(result: CatchResult, cost_basis: float = 0.0) -> Array[Dictionary]:
	if result == null or result.catches.is_empty():
		return []
	var s := sim()

	# Group catches by (species_id, grade) into clean cold-store crates
	var grouped: Dictionary = {}
	for c in result.catches:
		var sp_id := str(c["species_id"])
		var grade := str(c["grade"])
		var hand := bool(c.get("hand_caught", false))
		# Hand-caught fish keep their own crates: some buyers pay a premium for the tag.
		var key := "%s|%s|%s" % [sp_id, grade, "hand" if hand else "net"]
		if not grouped.has(key):
			grouped[key] = {
				"species_id": sp_id,
				"species_name": str(c["species_name"]),
				"grade": grade,
				"qty": 0,
				"weight_kg": 0.0,
				"base_price": int(c["base_price"]),
				"hand_caught": hand,
			}
		grouped[key]["qty"] = int(grouped[key]["qty"]) + 1
		grouped[key]["weight_kg"] = snappedf(float(grouped[key]["weight_kg"]) + float(c["weight_kg"]), 0.01)

		if not discovered_species.has(sp_id):
			discovered_species[sp_id] = true
			s.company.know_how += 3 if hand else 1
		if hand:
			update_record(c)
		s.company.owner_xp += int(c.get("xp", 0))

	s.company.know_how += 1
	var total_fish := maxf(1.0, float(result.catches.size()))
	var new_crates: Array[Dictionary] = []
	for g in grouped.values():
		var share_cost := snappedf(cost_basis * (float(g["qty"]) / total_fish), 0.01)
		var crate := {
			"id": s.next_id(),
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
		cold_store.append(crate)
		new_crates.append(crate)

	s.catch_landed.emit(new_crates)
	return new_crates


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
	var batch := crate.duplicate(true)
	batch["days_remaining"] = 1
	batch["cost_basis"] = snappedf(float(batch.get("cost_basis", 0.0)) + SMOKING_FEE, 0.01)
	processing_batches.append(batch)
	crates_smoked += 1
	return {"ok": true, "batch": batch}


## Ages every cold-store crate one day; returns the grade drops / spoilages.
func tick_spoil_clock() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var interval := get_spoil_interval_days()
	var kept: Array[Dictionary] = []
	var grades := SimMarket.GRADE_ORDER

	for crate in cold_store:
		crate["days_in_store"] = int(crate["days_in_store"]) + 1
		crate["days_until_spoil"] = int(crate["days_until_spoil"]) - 1
		if int(crate["days_until_spoil"]) <= 0:
			var g_idx := grades.find(str(crate["grade"]))
			if g_idx >= 0 and g_idx < grades.size() - 1:
				var old_g := str(crate["grade"])
				crate["grade"] = grades[g_idx + 1]
				crate["days_until_spoil"] = interval
				events.append({"id": crate["id"], "species": crate["species_name"], "from": old_g, "to": crate["grade"]})
				kept.append(crate)
			else:
				events.append({"id": crate["id"], "species": crate["species_name"], "from": "D", "to": "spoiled"})
		else:
			kept.append(crate)

	cold_store = kept
	if not events.is_empty():
		sim().spoil_occurred.emit(events)
	return events


func tick_processing() -> void:
	if processing_batches.is_empty():
		return
	var s := sim()
	var remaining: Array[Dictionary] = []
	for batch in processing_batches:
		batch["days_remaining"] = int(batch["days_remaining"]) - 1
		if int(batch["days_remaining"]) <= 0:
			smoked_stock.append({
				"id": s.next_id(),
				"species_id": batch["species_id"],
				"species_name": batch["species_name"],
				"qty": batch["qty"],
				"weight_kg": batch["weight_kg"],
				"grade": batch["grade"],
				"base_price": batch["base_price"],
				"cost_basis": batch["cost_basis"],
			})
		else:
			remaining.append(batch)
	processing_batches = remaining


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
		"discovered_species": discovered_species.duplicate(true),
		"crates_smoked": crates_smoked,
		"species_records": species_records.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	cold_store = SimModule.copy_dict_array(data.get("cold_store", []))
	processing_batches = SimModule.copy_dict_array(data.get("processing_batches", []))
	smoked_stock = SimModule.copy_dict_array(data.get("smoked_stock", []))
	discovered_species = SimModule.copy_dict(data.get("discovered_species", {}))
	crates_smoked = int(data.get("crates_smoked", 0))
	species_records = SimModule.copy_dict(data.get("species_records", {}))

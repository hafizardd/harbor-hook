class_name SimFreight
extends SimModule
## Ferry freight between harbors (M16 #94). Routes take 1-2 days, cost money
## per crate and per crew berth, and the spoil clock keeps running on board.
## Juno's hearts and a qualified harbor manager make it cheaper.

const HOLD_SPOIL_DAYS: int = 2 # an iced hold drops one grade every two days
const MANAGER_DISCOUNT: float = 0.10

var routes: Array[Dictionary] = []
## {id, from, to, crates[], smoked[], staff[], perks[], days_left, days_total,
##  cost, departed_day, by, spoiled}
var shipments: Array[Dictionary] = []


func module_id() -> String:
	return "freight"


func get_route(from_id: String, to_id: String) -> Dictionary:
	for r in routes:
		if (str(r["a"]) == from_id and str(r["b"]) == to_id) or (str(r["a"]) == to_id and str(r["b"]) == from_id):
			return r
	return {}


## Other open harbors the ferry reaches from here.
func destinations(from_id: String) -> Array[SimHarbor]:
	var out: Array[SimHarbor] = []
	for h in sim().get_harbors():
		if h.id != from_id and not get_route(from_id, h.id).is_empty():
			out.append(h)
	return out


func discount(from_id: String) -> float:
	var s := sim()
	var d := s.town.get_ferry_discount()
	var h := s.get_harbor(from_id)
	if h != null and s.branches.has_qualified_manager(h):
		d += MANAGER_DISCOUNT
	return d


## {ok, reason, days, crate_cost, crew_fare, discount, cost}
func quote(from_id: String, to_id: String, crate_count: int, crew_count: int = 0) -> Dictionary:
	var route := get_route(from_id, to_id)
	if route.is_empty() or sim().get_harbor(from_id) == null or sim().get_harbor(to_id) == null:
		return {"ok": false, "reason": "No ferry runs that way.", "cost": 0.0, "days": 0}
	var off := discount(from_id)
	var each := snappedf(float(route["crate_cost"]) * (1.0 - off), 0.01)
	var fare := snappedf(float(route["crew_fare"]) * (1.0 - off), 0.01)
	return {
		"ok": crate_count + crew_count > 0,
		"reason": "" if crate_count + crew_count > 0 else "Pick crates or crew to send.",
		"days": int(route["days"]),
		"crate_cost": each,
		"crew_fare": fare,
		"discount": off,
		"cost": snappedf(each * crate_count + fare * crew_count, 0.01),
	}


## Loads crates, smoked stock and free crew onto the next ferry.
func ship(from_id: String, to_id: String, crate_ids: Array, smoked_ids: Array = [], staff_ids: Array = [], by: String = "owner") -> Dictionary:
	var s := sim()
	var q := quote(from_id, to_id, crate_ids.size() + smoked_ids.size(), staff_ids.size())
	if not bool(q["ok"]):
		return q
	if s.company.money < float(q["cost"]):
		return {"ok": false, "reason": Loc.f("Need $%.0f for the ferry.", float(q["cost"]))}
	var from := s.get_harbor(from_id)
	# Check the whole load first so a refused shipment moves nothing.
	for pair: Array in [[crate_ids, from.inventory.cold_store], [smoked_ids, from.inventory.smoked_stock]]:
		var seen: Dictionary = {}
		for cid: Variant in pair[0]:
			if seen.has(int(cid)) or SimInventory.find_item_index(pair[1], int(cid)) < 0:
				return {"ok": false, "reason": "A crate is no longer in the cold store."}
			seen[int(cid)] = true
	var seen_staff: Dictionary = {}
	for sid: Variant in staff_ids:
		var m := from.crew.get_member(str(sid))
		if m.is_empty() or seen_staff.has(str(sid)):
			return {"ok": false, "reason": "That crew member is not here."}
		if from.crew.is_at_sea(str(sid)) or from.crew.is_training(str(sid)):
			return {"ok": false, "reason": Loc.f("%s is %s.", [str(m["name"]), from.crew.assignment_label(from.crew.get_assignment(str(sid))).to_lower()])}
		seen_staff[str(sid)] = true

	var load_out := {
		"id": s.next_id(),
		"from": from_id,
		"to": to_id,
		"crates": _take(from.inventory.cold_store, crate_ids),
		"smoked": _take(from.inventory.smoked_stock, smoked_ids),
		"staff": [],
		"perks": [],
		"days_left": int(q["days"]),
		"days_total": int(q["days"]),
		"cost": float(q["cost"]),
		"departed_day": s.calendar.total_days,
		"by": by,
		"spoiled": 0,
	}
	for sid: Variant in staff_ids:
		(load_out["staff"] as Array).append(from.crew.release_member(str(sid), load_out["perks"]))
		if from.manager_id == str(sid):
			from.manager_id = ""
	s.company.add_money(-float(q["cost"]))
	from.book("freight", float(q["cost"]))
	from.book("shipped", float(count_fish(load_out)))
	shipments.append(load_out)
	if not staff_ids.is_empty():
		s.with_harbor(from_id, func() -> void: s.emit_local(&"staff_changed", [from.crew.hired_staff]))
	s.freight_departed.emit(load_out)
	return {"ok": true, "shipment": load_out, "cost": float(q["cost"]), "days": int(q["days"])}


static func _take(list: Array[Dictionary], ids: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cid: Variant in ids:
		var idx := SimInventory.find_item_index(list, int(cid))
		out.append(list[idx])
		list.remove_at(idx)
	return out


static func count_fish(shipment: Dictionary) -> int:
	var total := 0
	for key: String in ["crates", "smoked"]:
		for crate: Dictionary in shipment.get(key, []):
			total += int(crate.get("qty", 0))
	return total


## Fish currently on the water, heading to `to_id` ("" = anywhere).
func fish_in_transit(to_id: String = "") -> int:
	var total := 0
	for sh in shipments:
		if to_id == "" or str(sh["to"]) == to_id:
			total += count_fish(sh)
	return total


func staff_in_transit() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sh in shipments:
		out.append_array(SimModule.copy_dict_array(sh.get("staff", [])))
	return out


## Runs after the harbors' own spoil clocks, so a crate ages once a day no
## matter where it is.
func tick_day() -> void:
	var s := sim()
	var sailing: Array[Dictionary] = []
	var arrived: Array[Dictionary] = []
	for sh in shipments:
		var crates := SimModule.copy_dict_array(sh.get("crates", []))
		var aged := SimInventory.age_crates(crates, 1, HOLD_SPOIL_DAYS)
		sh["crates"] = aged["kept"]
		var lost := int(aged["spoiled_fish"])
		if lost > 0:
			sh["spoiled"] = int(sh.get("spoiled", 0)) + lost
		sh["days_left"] = int(sh["days_left"]) - 1
		if int(sh["days_left"]) <= 0:
			arrived.append(sh)
		else:
			sailing.append(sh)
	shipments = sailing
	for sh in arrived:
		_deliver(s, sh)


func _deliver(s: HarborSim, sh: Dictionary) -> void:
	var to := s.get_harbor(str(sh["to"]))
	if to == null:
		to = s.home
	to.book("received", float(count_fish(sh)))
	to.inventory.cold_store.append_array(SimModule.copy_dict_array(sh["crates"]))
	to.inventory.smoked_stock.append_array(SimModule.copy_dict_array(sh["smoked"]))
	for m in SimModule.copy_dict_array(sh.get("staff", [])):
		to.crew.receive_member(m)
	for p in SimModule.copy_dict_array(sh.get("perks", [])):
		to.crew.pending_perks.append(p)
	s.with_harbor(to.id, func() -> void:
		to.crew.recompute_crew_skill()
		if not (sh.get("staff", []) as Array).is_empty():
			s.emit_local(&"staff_changed", [to.crew.hired_staff]))
	s.freight_arrived.emit(sh)


func to_dict() -> Dictionary:
	return {} if shipments.is_empty() else {"shipments": shipments.duplicate(true)}


func from_dict(data: Dictionary) -> void:
	shipments = SimModule.copy_dict_array(data.get("shipments", []))
	for sh in shipments:
		for key: String in ["crates", "smoked", "staff", "perks"]:
			sh[key] = SimModule.copy_dict_array(sh.get(key, []))

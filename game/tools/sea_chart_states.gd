extends RefCounted
## Harbors for looking at the Sea Chart (#276): the early game of mockups 13a to 13c,
## the late game of 13d and 13e, and one with every boat and ferry at sea.


static func early(sim: HarborSim) -> void:
	sim.company.money = 2230.0
	sim.company.know_how = 19
	sim.layout.debug_set_tier(2)
	sim.unlocks.opened["ground:kelp_trench"] = true
	sim.unlocks.opened["gear:pots"] = true
	_catch(sim, ["sardine", "herring", "mackerel", "pollock", "bream"])
	sim.crew.hired_staff.append(_hand("nadia_voss", "Nadia Voss", "skipper", 3))
	sim.crew.hired_staff.append(_hand("tomas_reed", "Tomas Reed", "deckhand", 1))
	_add_boat(sim, "boat_2", "Amber Lantern", "cutter", 1, 82.0)
	_sail(sim, "boat_2", "kelp_trench", 3)
	sim.pots.owned = 3
	sim.tackle.bait_cut = 6
	sim.pots.strings.append({"id": 900, "ground_id": "outer_shelf", "count": 2, "live_bait": 0, "set_day": sim.calendar.total_days - 3})


static func late(sim: HarborSim) -> void:
	sim.company.reputation = 3.4
	sim.company.money = 18400.0
	sim.company.know_how = 70
	sim.layout.debug_set_tier(4)
	sim.unlocks.open_all()
	sim.town.add_hearts("noor_haddad", 3.0)
	for gid: String in ["seal_rocks", "northern_banks", "the_deep"]:
		sim.fleet.unlock_ground(gid)
	sim.branches.unlock_branch("saltbridge")
	_add_boat(sim, "boat_3", "Skarra Star", "longliner", 2, 67.0)
	_add_boat(sim, "boat_4", "Kestrel Wing", "trawler", 3, 95.0)
	_sail(sim, "boat_3", "the_deep", 4)
	_sail(sim, "boat_4", "northern_banks", 3)
	var h := sim.get_harbor("saltbridge")
	h.crew.hired_staff.append(_hand("ingrid", "Ingrid Holm", "clerk", 6))
	h.crew.hired_staff[-1]["assignment"] = "room:office"
	h.manager_id = "ingrid"
	h.fleet.trips.append(_trip("ground", str(h.fleet.boats[0]["id"]), "saltbridge_waters", 2, "Saltbridge waters"))
	h.week["money"]["sales"] = 640.0
	_ferry(sim, "skarra", "saltbridge", 1, 1)
	for spec: Array in [["kelp_trench", 31.0], ["outer_shelf", 54.0], ["harbor_shallows", 78.0]]:
		for st in sim.ecology.get_ground_stocks(spec[0]):
			sim.ecology.set_stock(spec[0], str(st["species_id"]), spec[1])
	sim.ecology.set_stock("kelp_trench", "cuttlefish", 5.0)


## All three harbors open, every boat out, ferries on every lane and six pots.
static func crowded(sim: HarborSim, same_ground: String = "") -> void:
	sim.branches.unlock_branch("kestrel_rock")
	sim.fleet.trips.clear()
	var far: Array[String] = ["harbor_shallows", "outer_shelf", "northern_banks", "seal_rocks"]
	for i in sim.fleet.boats.size():
		_sail(sim, str(sim.fleet.boats[i]["id"]), far[i % 4] if same_ground == "" else same_ground, 2)
	var rock := sim.get_harbor("kestrel_rock")
	rock.fleet.trips.clear()
	rock.fleet.trips.append(_trip("rock", str(rock.fleet.boats[0]["id"]), "widows_drop", 3, "Widow's Drop"))
	sim.freight.shipments.clear()
	_ferry(sim, "skarra", "saltbridge", 1, 1)
	_ferry(sim, "kestrel_rock", "skarra", 1, 2)
	_ferry(sim, "saltbridge", "kestrel_rock", 1, 2)
	sim.pots.strings.clear()
	sim.pots.owned = 6
	for i in 4:
		sim.pots.strings.append({"id": 910 + i, "ground_id": "outer_shelf" if i < 2 else "harbor_shallows", "count": 1, "live_bait": 0, "set_day": sim.calendar.total_days - i * 2})


static func _catch(sim: HarborSim, species: Array) -> void:
	for id: String in species:
		sim.inventory.journal[id] = {"caught": 2, "morphs": {"normal": 2}, "first": false, "best_lure": "", "best_lure_count": 0, "lures": {}}
		sim.inventory.discovered_species[id] = true


static func _hand(id: String, who: String, role: String, level: int) -> Dictionary:
	return {"id": id, "name": who, "role": role, "skill": 0.8, "trait": "Steady", "traits": [], "daily_wage": 5, "level": level, "xp": 0, "morale": 0.8, "fatigue": 0.0, "assignment": "", "perks": {}}


static func _add_boat(sim: HarborSim, id: String, title: String, hull: String, berth: int, condition: float) -> void:
	sim.fleet.boats.append({"id": id, "name": title, "hull": hull, "condition": condition, "berth_index": berth, "standing_order": {}})


static func _sail(sim: HarborSim, boat_id: String, ground_id: String, left: int) -> void:
	var g: Dictionary = sim.fleet.grounds_by_id[ground_id]
	sim.fleet.trips.append(_trip("trip_" + boat_id, boat_id, ground_id, left, str(g["name"])))
	(sim.fleet.trips[-1] as Dictionary)["crew_ids"] = ["nadia_voss", "tomas_reed"] if boat_id == "boat_2" else []


static func _trip(id: String, boat_id: String, ground_id: String, left: int, ground_name: String) -> Dictionary:
	return {"id": absi(id.hash()) % 10000, "boat_id": boat_id, "boat_name": boat_id, "ground_id": ground_id, "ground_name": ground_name, "skipper": "crew", "skipper_id": "nadia_voss",
		"crew_ids": [], "phase": "at_sea", "days_remaining": left, "travel_days": 1, "total_sea_days": 4, "storm_odds": 0.15, "pair_effects": [], "bands": ["mid"]}


static func _ferry(sim: HarborSim, from: String, to: String, left: int, total: int) -> void:
	var crates: Array[Dictionary] = []
	for i in 6:
		crates.append({"id": 700 + i, "species_id": "mackerel", "species_name": "Mackerel", "qty": 1, "grade": "B", "weight_kg": 1.0, "days_until_spoil": 3})
	sim.freight.shipments.append({"id": sim.next_id(), "from": from, "to": to, "crates": crates, "smoked": [] as Array[Dictionary], "staff": [], "perks": [],
		"days_left": left, "days_total": total, "cost": 20.0, "departed_day": 0, "by": "owner", "spoiled": 0})

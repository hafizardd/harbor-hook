extends SceneTree
## QA-A-04 (P3, not reachable from the plan-trip UI): repeated or skipper ids in crew_ids
## each add DECKHAND_BONUS to the trip skill (fleet.gd:773 passes the raw list to crew.gd:941).

func _initialize() -> void:
	call_deferred("_run")


func _member(id: String, role: String) -> Dictionary:
	var m := {"id": id, "name": id, "role": role, "skill": 0.6, "daily_wage": 4.0, "hire_cost": 0.0,
		"level": 1, "xp": 0, "morale": 0.9, "fatigue": 0.0, "assignment": "", "traits": [], "perks": {}}
	return m


func _run() -> void:
	var sim := HarborSim.new(9)
	for pair: Array in [["sk1", "skipper"], ["dh1", "deckhand"]]:
		var m: Dictionary = sim.crew._normalize_member(_member(str(pair[0]), str(pair[1])))
		sim.crew.hired_staff.append(m)
	var one: float = sim.crew.trip_skill("sk1", ["dh1"])
	var many: float = sim.crew.trip_skill("sk1", ["dh1", "dh1", "dh1", "sk1"])
	print("trip_skill with one deckhand = ", one, ", with the same deckhand x3 + skipper = ", many)
	print("EXPECTED: equal (each person counts once)")
	print("ACTUAL:   ", "equal" if is_equal_approx(one, many) else "inflated")
	var code: int = 0 if is_equal_approx(one, many) else 1
	print("REPRO_", "STILL_BROKEN" if code != 0 else "FIXED")
	root.get_node("App").call("quit", code)

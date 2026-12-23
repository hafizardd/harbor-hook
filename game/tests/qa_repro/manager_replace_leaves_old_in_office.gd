extends SceneTree
## QA-A-06 (P3): appointing a second manager leaves the previous manager assigned to the office.
## Expected: the old manager is freed (like dismiss_manager does), so one person sits in the office.

func _initialize() -> void:
	call_deferred("_run")


func _clerk(h: SimHarbor, id: String) -> void:
	var m: Dictionary = {"id": id, "name": id, "role": "clerk", "skill": 0.7, "daily_wage": 4.0, "hire_cost": 0.0,
		"level": 5, "xp": SimCrew.xp_for_level(5), "morale": 0.9, "fatigue": 0.0, "assignment": "", "traits": [], "perks": {}}
	h.crew._normalize_member(m)
	h.crew.hired_staff.append(m)


func _run() -> void:
	var sim := HarborSim.new(34)
	sim.autosave_enabled = false
	sim.unlocks.open_all()
	sim.company.money = 20000.0
	sim.branches.unlock_branch("saltbridge")
	var h: SimHarbor = sim.get_harbor("saltbridge")
	_clerk(h, "clerk_a")
	_clerk(h, "clerk_b")
	sim.branches.appoint_manager("saltbridge", "clerk_a")
	sim.branches.appoint_manager("saltbridge", "clerk_b")
	var a: String = str(h.crew.get_member("clerk_a").get("assignment", ""))
	var b: String = str(h.crew.get_member("clerk_b").get("assignment", ""))
	print("manager_id=", h.manager_id, "  clerk_a assignment='", a, "'  clerk_b assignment='", b, "'")
	print("EXPECTED: clerk_a is free ('') once clerk_b is manager")
	print("ACTUAL:   clerk_a assignment='", a, "'")
	var code: int = 1 if a != "" else 0
	print("REPRO_", "STILL_BROKEN" if code != 0 else "FIXED")
	root.get_node("App").call("quit", code)

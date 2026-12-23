extends SceneTree
## QA-A-05 (P2): the Boat Shed card says a skiff takes "0 to 1 crew" (boats.json max_deckhands 1,
## ui/panels/boat_shed_panel.gd:174), but plan_trip never checks the maximum.
## A "crew" trip takes EVERY idle deckhand (fleet.gd auto_crew), and the plan-trip panel picks all by default.

func _initialize() -> void:
	call_deferred("_run")


func _hand(sim: HarborSim, id: String, role: String) -> void:
	var m: Dictionary = {"id": id, "name": id, "role": role, "skill": 0.7, "daily_wage": 4.0, "hire_cost": 0.0,
		"level": 1, "xp": 0, "morale": 0.9, "fatigue": 0.0, "assignment": "", "traits": [], "perks": {}}
	sim.crew._normalize_member(m)
	sim.crew.hired_staff.append(m)


func _run() -> void:
	var sim := HarborSim.new(42)
	sim.autosave_enabled = false
	sim.unlocks.open_all()
	sim.company.money = 20000.0
	_hand(sim, "sk", "skipper")
	for i in 4:
		_hand(sim, "dh%d" % i, "deckhand")
	var boat_id: String = str(sim.fleet.boats[0]["id"])
	var max_dh: int = sim.fleet.get_max_deckhands(boat_id)
	var explicit: Dictionary = sim.can_launch_trip(boat_id, "sk", ["dh0", "dh1", "dh2", "dh3"])
	var auto: Dictionary = sim.plan_trip("harbor_shallows", "", "crew", {}, [], boat_id)
	var sailing: int = ((auto.get("trip", {}) as Dictionary).get("crew_ids", []) as Array).size() - 1
	print("skiff max_deckhands=", max_dh, "  explicit 4 deckhands launch ok=", explicit.get("ok"), "  'crew' trip sailed with ", sailing, " deckhands")
	print("EXPECTED: at most ", max_dh, " deckhand(s) on a skiff; an explicit list of 4 refused")
	print("ACTUAL:   ", sailing, " deckhands sailed; explicit list ok=", explicit.get("ok"))
	var code: int = 1 if (sailing > max_dh or bool(explicit.get("ok", false))) else 0
	print("REPRO_", "STILL_BROKEN" if code != 0 else "FIXED")
	root.get_node("App").call("quit", code)

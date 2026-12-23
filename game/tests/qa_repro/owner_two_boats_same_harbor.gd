extends SceneTree
## QA-A-01: the owner can skipper two boats from the same harbor at the same time.
## Expected (verify_m16_sim._test_owner_trip_from_anywhere): one owner trip at a time.
## Exits non-zero while the bug exists.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var sim := HarborSim.new(11)
	sim.unlocks.open_all()
	sim.company.money = 20000.0
	sim.company.reputation = 4.0
	sim.company.know_how = 60
	sim.debug_set_tier(2)
	var hull_ids: Array = sim.fleet.hulls_by_id.keys()
	var bought: Dictionary = sim.fleet.buy_boat("skiff")
	print("second boat: ", bought)
	var boats: Array = sim.fleet.boats
	var a: String = str(boats[0]["id"])
	var b: String = str(boats[boats.size() - 1]["id"])
	var r1: Dictionary = sim.plan_trip("harbor_shallows", "", "owner", {}, [], a)
	var r2: Dictionary = sim.plan_trip("harbor_shallows", "", "owner", {}, [], b)
	print("hulls=", hull_ids, " boats=", boats.size(), " a=", a, " b=", b)
	print("trip 1 ok=", r1.get("ok"), "  trip 2 ok=", r2.get("ok"))
	print("EXPECTED: the second owner trip is refused (the owner is already at sea)")
	print("ACTUAL:   second owner trip ok=", r2.get("ok"))
	var code: int = 1 if bool(r2.get("ok", false)) else 0
	print("REPRO_", "STILL_BROKEN" if code != 0 else "FIXED")
	root.get_node("App").call("quit", code)

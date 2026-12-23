extends SceneTree
## QA-A-02: loading an earlier save into a running game keeps grounds unlocked after that save.
## Expected: after from_dict(old_save), only the grounds that were unlocked then are open.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var sim := HarborSim.new(3)
	var early: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var closed_at_save: Array[String] = []
	for gid: String in sim.fleet.grounds_by_id.keys():
		if not bool(sim.fleet.grounds_by_id[gid].get("available", false)):
			closed_at_save.append(gid)
	for gid: String in closed_at_save:
		sim.fleet.unlock_ground(gid)
	var ok: bool = sim.from_dict(early)
	var leaked: Array[String] = []
	for gid: String in closed_at_save:
		if bool(sim.fleet.grounds_by_id[gid].get("available", false)):
			leaked.append(gid)
	print("grounds closed at save: ", closed_at_save, " (load ok=%s)" % ok)
	print("EXPECTED: none of them is open after loading the early save")
	print("ACTUAL:   still open: ", leaked)
	var code: int = 1 if not leaked.is_empty() else 0
	print("REPRO_", "STILL_BROKEN" if code != 0 else "FIXED")
	root.get_node("App").call("quit", code)

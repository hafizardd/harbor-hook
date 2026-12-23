extends SceneTree
## QA-A-03: an open harbor event is lost by save/load (events.gd to_dict omits it,
## from_dict clears it), so the choice vanishes and the next event timer is off.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var sim := HarborSim.new(5)
	sim.autosave_enabled = false
	var guard := 0
	while sim.events.pending_event.is_empty() and guard < 80:
		sim.tick_day()
		guard += 1
	if sim.events.pending_event.is_empty():
		print("no event fired in 80 days; cannot test")
		root.get_node("App").call("quit", 2)
		return
	var title: String = str(sim.events.pending_event.get("title", ""))
	var data: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var copy := HarborSim.new(5)
	copy.autosave_enabled = false
	copy.from_dict(data)
	var lost: bool = copy.events.pending_event.is_empty()
	print("day ", guard, ": event open before saving: '", title, "'")
	print("EXPECTED: the loaded game still has the open event (or it was resolved before saving)")
	print("ACTUAL:   pending after load = ", copy.events.pending_event.get("title", "<none>"))
	var code: int = 1 if lost else 0
	print("REPRO_", "STILL_BROKEN" if code != 0 else "FIXED")
	root.get_node("App").call("quit", code)

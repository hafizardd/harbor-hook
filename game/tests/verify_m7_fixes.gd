extends SceneTree
## Headless M7 "Fixes + foundations" verification.
## Run with: godot_console --headless --path game -s res://tests/verify_m7_fixes.gd

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_test_no_crew_no_trip()
	_test_crew_rules()
	_test_goal_order()
	await _test_plan_trip_panel()
	await _test_hud_panels()
	_finish()


# --- B1 (#9): a crew trip cannot launch without crew ---

func _test_no_crew_no_trip() -> void:
	var sim := HarborSim.new(9)
	_assert(sim.crew_skill == 0.0, "No hired skipper means crew_skill 0")
	var res := sim.plan_trip("harbor_shallows", "", "crew")
	_assert(not bool(res.get("ok", true)), "Crew trip with no staff must be refused")
	_assert(str(res.get("reason", "")) == "Needs a skipper", "Refusal reason should be 'Needs a skipper' (got '%s')" % res.get("reason", ""))
	_assert(sim.active_trip.is_empty() and sim.trips_launched == 0, "Refused trip must not start or count")
	_assert(is_equal_approx(sim.money, 220.0), "Refused trip must not charge money")

	# A deckhand alone is still not a crew
	sim.hire_staff("tomas_reed")
	res = sim.plan_trip("harbor_shallows", "", "crew")
	_assert(not bool(res.get("ok", true)), "Deckhand without a skipper must be refused")
	_assert(sim.crew_skill == 0.0, "Deckhand without a skipper keeps crew_skill 0")

	# After hiring a skipper the trip launches and both are at sea
	sim.hire_staff("mira_solis")
	_assert(sim.crew_skill > 0.84, "Skipper + deckhand crew_skill should beat the skipper alone")
	res = sim.plan_trip("harbor_shallows", "", "crew")
	_assert(bool(res.get("ok", false)), "Trip with a hired skipper should launch: %s" % res.get("reason", ""))
	_assert(sim.crew.is_busy("mira_solis") and sim.crew.is_busy("tomas_reed"), "Crew should be marked at sea")
	_assert((res["trip"]["crew_ids"] as Array).size() == 2, "Trip should record both crew members")

	# The skipper at sea cannot be picked for another trip
	var again := sim.can_launch_trip(SimFleet.DEFAULT_BOAT_ID, "mira_solis", [])
	_assert(not bool(again["ok"]), "Busy skipper cannot be picked again")
	_assert(_has_reason(again, "Mira Solis is at sea"), "Reason should name the skipper at sea: %s" % [again["reasons"]])

	# Landing releases the crew
	for _d in range(4):
		sim.tick_day()
	_assert(sim.active_trip.is_empty(), "Trip should land within 4 days")
	_assert(not sim.crew.is_busy("mira_solis") and not sim.crew.is_busy("tomas_reed"), "Crew should be free after landing")
	_assert(not sim.cold_store.is_empty(), "Landed trip should fill the cold store")


func _test_crew_rules() -> void:
	var sim := HarborSim.new(10)
	sim.money = 1000.0
	sim.hire_staff("tomas_reed")
	sim.hire_staff("mira_solis")
	sim.hire_staff("bram_keller")
	var boat := SimFleet.DEFAULT_BOAT_ID

	_assert(not bool(sim.can_launch_trip(boat, "", [])["ok"]), "Empty skipper is refused")
	_assert(_has_reason(sim.can_launch_trip(boat, "tomas_reed", []), "Tomas Reed is not a skipper"), "Deckhand cannot skipper")
	_assert(_has_reason(sim.can_launch_trip(boat, "nadia_voss", []), "Needs a skipper"), "Unhired skipper is refused")
	_assert(_has_reason(sim.can_launch_trip(boat, "mira_solis", ["bram_keller"]), "Bram Keller is not a deckhand"), "Processor cannot crew as deckhand")
	_assert(bool(sim.can_launch_trip(boat, "owner", [])["ok"]), "The owner can skipper the skiff")
	_assert(bool(sim.can_launch_trip(boat, "mira_solis", [])["ok"]), "Skiff needs 0 deckhands")

	# Hull minimums: a cutter needs 1 deckhand
	sim.fleet.boats[0]["hull"] = "cutter"
	var cutter := sim.can_launch_trip(boat, "mira_solis", [])
	_assert(_has_reason(cutter, "Needs 1 more deckhand"), "Cutter with no deckhand is refused: %s" % [cutter["reasons"]])
	_assert(bool(sim.can_launch_trip(boat, "mira_solis", ["tomas_reed"])["ok"]), "Cutter with 1 deckhand may sail")
	sim.fleet.boats[0]["hull"] = "skiff"

	# Explicit skipper + crew; the trip's skill comes from who is on board
	var res := sim.plan_trip("harbor_shallows", "", "mira_solis", {}, [])
	_assert(bool(res.get("ok", false)), "Explicit skipper trip should launch")
	_assert(is_equal_approx(float(res["trip"]["crew_skill"]), 0.84), "Trip skill should be Mira alone (0.84)")
	_assert(not sim.crew.is_busy("tomas_reed"), "Unpicked deckhand stays ashore")
	_assert(not bool(sim.plan_trip("harbor_shallows", "", "crew").get("ok", true)), "Second trip while the boat is at sea is refused")

	# Busy state survives save/load
	var loaded := HarborSim.new(11)
	_assert(loaded.from_dict(sim.to_dict()), "Save with a trip at sea should load")
	_assert(loaded.crew.is_busy("mira_solis"), "Skipper should still be at sea after load")
	for _d in range(4):
		loaded.tick_day()
	_assert(not loaded.crew.is_busy("mira_solis"), "Skipper should be released after the loaded trip lands")


func _test_goal_order() -> void:
	var sim := HarborSim.new(12)
	var ids: Array[String] = []
	for g in sim.get_goals():
		ids.append(str(g["id"]))
	_assert(ids.find("hire_crew") >= 0 and ids.find("hire_crew") < ids.find("launch_trip"), "Hiring crew must come before the crew trip goal")


## The Plan Trip panel disables Send with the reason, and offers a Hire shortcut.
func _test_plan_trip_panel() -> void:
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	var sim: HarborSim = scene.sim
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD

	hud.open_panel("trip")
	await process_frame
	var sends := _find_buttons(hud, "Send")
	_assert(not sends.is_empty(), "Plan Trip panel should list Send buttons")
	for b in sends:
		_assert(b.disabled, "Send must be disabled with no crew")
	_assert(not _find_buttons(hud, "Hire crew").is_empty(), "Plan Trip panel should offer a Hire crew shortcut")
	_assert(sends[0].tooltip_text.contains("Needs a skipper"), "Disabled Send should explain why (tooltip: '%s')" % sends[0].tooltip_text)

	sim.hire_staff("mira_solis")
	hud.open_panel("trip") # toggles closed
	hud.open_panel("trip")
	await process_frame
	sends = _find_buttons(hud, "Send")
	_assert(not sends.is_empty() and not sends[0].disabled, "Send should enable once a skipper is hired")
	sends[0].pressed.emit()
	_assert(not sim.active_trip.is_empty(), "Pressing Send should launch the trip")
	_assert(sim.crew.is_busy("mira_solis"), "The picked skipper should be at sea")
	scene.queue_free()
	await process_frame


# --- #16: HUD panels are separate HudPanel scripts routed by the HUD ---

func _test_hud_panels() -> void:
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	var sim: HarborSim = scene.sim
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.money = 1000.0
	sim.unlock_smoker()
	var res := CatchResult.new()
	res.add_catch(sim.species_db.get_by_id("cod"), 0.9, true)
	sim.ingest_catch_result(res)

	var ids := ["trip", "market", "stock", "staff", "build"]
	for id in ids:
		hud.open_panel(id)
		await process_frame
		var panel := hud.get_panel(id)
		_assert(panel != null and panel is HudPanel, "Panel '%s' should be a HudPanel" % id)
		if panel == null:
			continue
		_assert(panel.is_open() and hud.get_active_panel() == id, "Panel '%s' should open" % id)
		_assert(panel.content.get_child_count() > 0, "Panel '%s' should have content" % id)
		for other in ids:
			if other != id:
				_assert(not hud.get_panel(other).visible, "Only '%s' should be visible, but '%s' is too" % [id, other])

	# Stock panel smokes a crate and stays in sync
	hud.open_panel("stock")
	await process_frame
	var smoke := _find_buttons(hud, "Smoke ($4)")
	_assert(smoke.size() == 1, "Stock panel should offer Smoke for the one crate")
	if smoke.size() == 1:
		smoke[0].pressed.emit()
		_assert(sim.cold_store.is_empty() and sim.processing_batches.size() == 1, "Smoke should move the crate to the smoker")

	# Event modal pauses the clock
	hud.set_speed(2)
	sim.trigger_event("tourist_rush")
	var modal := hud.find_child("EventModal", true, false) as Control
	_assert(modal != null and modal.visible, "Event modal should show")
	_assert(hud._speed_level == 0, "An event should pause the clock")

	hud.close_panel()
	scene.queue_free()
	await process_frame


func _find_buttons(node: Node, text: String) -> Array[Button]:
	var out: Array[Button] = []
	for child in node.find_children("*", "Button", true, false):
		var b := child as Button
		if b.text == text and b.is_visible_in_tree() and not b.is_queued_for_deletion():
			out.append(b)
	return out


func _has_reason(check: Dictionary, reason: String) -> bool:
	return (check.get("reasons", []) as Array).has(reason)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("M7 ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M7_FIXES_OK: all checks passed")
		quit(0)
	else:
		printerr("M7_FIXES_FAILED: %d failure(s)" % _failures.size())
		quit(1)

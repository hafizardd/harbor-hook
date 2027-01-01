extends SceneTree
## Headless M7 "Fixes + foundations" verification.
## Run with: godot_console --headless --path game -s res://tests/verify_m7_fixes.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_test_no_crew_no_trip()
	_test_crew_rules()
	_test_goal_order()
	_test_v1_migration()
	_test_module_round_trip()
	_test_slots_and_autosave()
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
	var solo_skill := sim.crew.trip_skill("mira_solis", [])
	_assert(is_equal_approx(float(res["trip"]["crew_skill"]), solo_skill), "Trip skill should be Mira alone (got %.2f, expected %.2f)" % [float(res["trip"]["crew_skill"]), solo_skill])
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
	var sends := _find_buttons_named(hud, "SetSail_*")
	_assert(not sends.is_empty(), "Plan Trip panel should list Set sail button")
	for b in sends:
		_assert(b.disabled, "Set sail must be disabled with no crew")
	_assert(not _find_buttons(hud, "Hire crew").is_empty(), "Plan Trip panel should offer a Hire crew shortcut")
	_assert(sends[0].tooltip_text.contains("Needs a skipper"), "Disabled Set sail should explain why (tooltip: '%s')" % sends[0].tooltip_text)

	sim.hire_staff("mira_solis")
	hud.open_panel("trip") # toggles closed
	hud.open_panel("trip")
	await process_frame
	sends = _find_buttons_named(hud, "SetSail_*")
	_assert(not sends.is_empty() and not sends[0].disabled, "Set sail should enable once a skipper is hired")
	sends[0].pressed.emit()
	_assert(not sim.active_trip.is_empty(), "Pressing Set sail should launch the trip")
	_assert(sim.crew.is_busy("mira_solis"), "The picked skipper should be at sea")
	scene.queue_free()
	await process_frame


# --- #15: save schema v2, v1 migration, slots ---

const V1_FIXTURE := "res://tests/fixtures/save_v1_main.json"
const TEST_SAVE_DIR := "user://test_m7_saves"


## A v1 save written by main (pre-M7) loads with money, stock, staff and date.
func _test_v1_migration() -> void:
	var v1 := SaveGame.read_file(V1_FIXTURE)
	_assert(SaveGame.version_of(v1) == 1, "Fixture should be a v1 save")
	var sim := HarborSim.new(1)
	_assert(sim.from_dict(v1), "v1 save should load through migration")
	_assert(is_equal_approx(sim.money, float(v1["money"])) and is_equal_approx(sim.money, 244.0), "Money should survive migration (got %.2f)" % sim.money)
	_assert(sim.get_date_string() == "Year 1, Spring Day 15", "Date should survive migration (got %s)" % sim.get_date_string())
	_assert(sim.cold_store.size() == 2 and sim.smoked_stock.size() == 2, "Cold store and smoked stock should survive migration")
	_assert(sim.hired_staff.size() == 2, "Hired staff should survive migration")
	for m in sim.hired_staff:
		_assert(int(m.get("level", 0)) == 1 and int(m.get("xp", -1)) == 0 and str(m.get("assignment", "x")) == "", "v1 staff should become level-1 crew, free at the harbor")
	var expected_skill := sim.crew.trip_skill("mira_solis", ["tomas_reed"])
	_assert(is_equal_approx(sim.crew_skill, expected_skill), "Crew skill should be recomputed (Mira + Tomas = %.2f, got %.2f)" % [expected_skill, sim.crew_skill])
	_assert(sim.fleet.boats.size() == 1 and str(sim.active_trip.get("boat_id", "")) == SimFleet.DEFAULT_BOAT_ID, "The single boat should become boat #1 and own the trip at sea")
	_assert(str(sim.active_trip.get("phase", "")) == "at_sea", "The v1 trip should still be at sea")
	var done := {}
	for g in sim.get_goals():
		done[str(g["id"])] = bool(g["done"])
	_assert(done["catch_first"] and done["first_sale"] and done["hire_crew"] and done["launch_trip"] and done["build_smoker"], "v1 progress should map to Prologue goals: %s" % [done])
	_assert(not done["enter_festival"], "Festival goal was not reached in the fixture")
	var crates_before := sim.cold_store.size()
	for _d in range(4):
		sim.tick_day()
	_assert(sim.active_trip.is_empty() and sim.cold_store.size() > 0, "The migrated trip should land (cold store %d -> %d)" % [crates_before, sim.cold_store.size()])
	_assert(not sim.from_dict({"schema_version": 99}) and not sim.from_dict({"version": 99, "modules": {}}), "Unknown versions must be rejected")


## Every module: to_dict -> from_dict -> to_dict is equal, also through a file.
func _test_module_round_trip() -> void:
	var sim := HarborSim.new(77)
	sim.money = 2000.0
	sim.player_name = "Round Trip"
	sim.hire_staff("mira_solis")
	sim.hire_staff("tomas_reed")
	sim.unlock_smoker()
	sim.upgrade_net_loft()
	sim.story.chapter = "prologue"
	for d in range(25):
		if sim.active_trip.is_empty():
			sim.plan_trip("harbor_shallows", "mackerel", "crew")
		if sim.cold_store.size() > 1:
			sim.start_smoking(int(sim.cold_store[0]["id"]))
			sim.sell_item(int(sim.cold_store[0]["id"]), "wholesaler", false)
		if not sim.pending_event.is_empty():
			sim.resolve_event(0)
		sim.tick_day()
	sim.plan_trip("harbor_shallows", "", "crew")
	sim.tick_day()

	var d1 := sim.to_dict()
	_assert(int(d1["version"]) == 2 and d1["modules"] is Dictionary, "to_dict should write schema v2")
	var copy := HarborSim.new(5)
	_assert(copy.from_dict(d1), "v2 save should load")
	var d2 := copy.to_dict()
	for m in sim.get_modules():
		var id := m.module_id()
		_assert(_norm(d1["modules"].get(id, {})) == _norm(d2["modules"].get(id, {})), "Module '%s' should round-trip unchanged" % id)

	SaveGame.save_dir = TEST_SAVE_DIR
	var path := SaveGame.slot_path("slot_3")
	_assert(sim.save_to_file(path), "save_to_file should write")
	var from_file := HarborSim.new(6)
	_assert(from_file.load_from_file(path), "load_from_file should read")
	var d3 := from_file.to_dict()
	for m in sim.get_modules():
		var id := m.module_id()
		_assert(_norm(d1["modules"].get(id, {})) == _norm(d3["modules"].get(id, {})), "Module '%s' should round-trip through a file" % id)

	# Same RNG state after load: both play out the same next 20 days
	for s in [sim, from_file]:
		for _d in range(20):
			if s.active_trip.is_empty():
				s.plan_trip("outer_shelf", "", "crew")
			if not s.pending_event.is_empty():
				s.resolve_event(1)
			s.tick_day()
	_assert(is_equal_approx(sim.money, from_file.money) and sim.know_how == from_file.know_how, "A loaded game should continue identically (money %.2f vs %.2f)" % [sim.money, from_file.money])
	SaveGame.save_dir = SaveGame.DEFAULT_DIR
	_clean_test_saves()


func _test_slots_and_autosave() -> void:
	SaveGame.save_dir = TEST_SAVE_DIR
	SaveGame.legacy_v1_path = TEST_SAVE_DIR + "/legacy_v1.json"
	_clean_test_saves()
	_assert(not SaveGame.has_any_save(), "Scratch save folder should start empty")
	_assert(SaveGame.list_slots().size() == 4, "3 manual slots + 1 autosave slot")

	# The legacy v1 file is what Continue finds when no slot exists
	var legacy := FileAccess.open(SaveGame.legacy_v1_path, FileAccess.WRITE) if DirAccess.make_dir_recursive_absolute(TEST_SAVE_DIR) == OK else null
	if legacy != null:
		legacy.store_string(FileAccess.get_file_as_string(V1_FIXTURE))
		legacy.close()
	_assert(SaveGame.latest_save_path() == SaveGame.legacy_v1_path, "Continue should fall back to the v1 save")

	var sim := HarborSim.new(3)
	var saved: Array = []
	sim.game_saved.connect(func(slot: String, reason: String) -> void: saved.append("%s:%s" % [slot, reason]))
	_assert(sim.save_slot("slot_2") and sim.current_slot == "slot_2", "Manual save to slot 2")
	_assert(bool(SaveGame.slot_info("slot_2")["exists"]) and not bool(SaveGame.slot_info("slot_1")["exists"]), "Only slot 2 should exist")
	_assert(SaveGame.first_free_slot() == "slot_1", "First free slot should be slot 1")
	_assert(SaveGame.latest_save_path() == SaveGame.slot_path("slot_2"), "Continue should prefer a slot over the legacy file")

	sim.story.start_chapter("chapter_1")
	_assert(saved.has("autosave:chapter_start") and bool(SaveGame.slot_info("autosave")["exists"]), "Starting a chapter should write the autosave slot")
	sim.autosave_enabled = true
	saved.clear()
	for _d in range(7):
		sim.tick_day()
	_assert(saved.has("autosave:weekly"), "Day 7 should autosave")
	_assert(sim.current_slot == "slot_2", "Autosaving should not change the current manual slot")

	var other := HarborSim.new(4)
	_assert(other.load_slot("autosave") and other.total_days == 7 and other.story.chapter == "chapter_1", "Autosave slot should load the latest state")

	_clean_test_saves()
	SaveGame.save_dir = SaveGame.DEFAULT_DIR
	SaveGame.legacy_v1_path = SaveGame.DEFAULT_LEGACY_V1_PATH


func _clean_test_saves() -> void:
	var dir := DirAccess.open(TEST_SAVE_DIR)
	if dir == null:
		return
	for f in dir.get_files():
		dir.remove(f)


## JSON-normalize (ints become floats, keys sorted) so values compare by content.
func _norm(v: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(v)), "", true)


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

	var ids := ["trip", "market", "staff", "build", "saves"]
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

	# Stock route opens the unified Market & Cold Store panel on its Cold Store tab.
	hud.open_panel("stock")
	await process_frame
	_assert(hud.get_active_panel() == "market" and (hud.get_panel("market") as MarketPanel).get_tab() == "stock", "Stock route opens Cold Store tab")
	var smoke := _find_buttons(hud, "Smoke, $4")
	_assert(smoke.size() == 1, "Cold Store tab should offer Smoke for the one crate")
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


func _find_buttons_named(node: Node, pattern: String) -> Array[Button]:
	var out: Array[Button] = []
	for child in node.find_children(pattern, "Button", true, false):
		var b := child as Button
		if b.is_visible_in_tree() and not b.is_queued_for_deletion():
			out.append(b)
	return out


func _has_reason(check: Dictionary, reason: String) -> bool:
	return (check.get("reasons", []) as Array).has(reason)


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M7 ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M7_FIXES_OK: all %d checks passed" % _checks)
		quit(0)
	else:
		printerr("M7_FIXES_FAILED: %d failure(s)" % _failures.size())
		quit(1)

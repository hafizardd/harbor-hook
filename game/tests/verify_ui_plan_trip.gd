extends SceneTree
## Verifies the redesigned Plan Trip sea chart + comparison table + trip ticket (#232):
##  - All unlocked grounds comparable without clicking (Time, Cost, Catch, Storm, Grade + Safest / Most fish marks)
##  - Selecting a ground updates only the route & ticket while keeping all comparison rows visible
##  - Scales cleanly with 4 boats, a full trawler crew, and all 6 unlocked home grounds
##  - Repeat trips (enable, sell rule, cancel), locked grounds & SailReason_*, pair effects, crew warnings
##  - Fits cleanly inside 1280x720 and 2560x1440 in both English and Indonesian with zero forbidden glyphs
##  - Clean exit via App.quit(0) with zero leaks

const FORBIDDEN_GLYPHS := ["★", "✓", "✔", "✕", "✖", "⚓", "○", "▶", "|", "•", "—", "·"]

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	SaveGame.save_dir = "user://verify_ui_plan_trip_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)

	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	sim.company.money = 8000.0
	sim.company.reputation = 2.0

	hud.open_panel("trip")
	var tp := hud.get_panel("trip") as PlanTripPanel
	_assert(tp != null, "PlanTripPanel exists")
	if tp == null:
		_finish(scene)
		return
	await _frames(3)

	# 1. Early game: no skipper hired -> warnings, locked kelp_trench reason, compare-first table
	await _check_early_game_and_locked(sim, tp)

	# 2. Hire skippers + deckhands with pair effect, verify comparison badges & ticket updates
	await _check_compare_first_and_selection(sim, tp)

	# 3. Standing orders (repeat trips: enable, sell rule, cancel)
	await _check_repeat_trips(sim, tp)

	# 4. Late game stress test: 4 boats, full trawler crew, all 6 unlocked home grounds
	await _seed_late_game(sim)
	tp.refresh()
	await _frames(3)
	await _check_late_game_fleet_and_crew(sim, tp)

	# 5. Layout, viewport bounds, and zero forbidden glyphs across 1280x720 & 2560x1440, EN & ID
	for res: Vector2i in [Vector2i(1280, 720), Vector2i(2560, 1440)]:
		root.size = res
		for locale: String in ["en", "id"]:
			TranslationServer.set_locale(locale)
			tp.refresh()
			await _frames(4)
			_check_layout_and_glyphs(tp, res, locale)

	# 6. Full chart button opens SeaChartOverlay
	TranslationServer.set_locale("en")
	root.size = Vector2i(1280, 720)
	tp.refresh()
	await _frames(2)
	var chart_btn := tp.find_child("OpenFullChartBtn", true, false) as Button
	_assert(chart_btn != null, "OpenFullChartBtn exists on mini sea chart")
	if chart_btn != null:
		chart_btn.pressed.emit()
		await _frames(3)
		_assert(hud.is_sea_chart_open(), "Full chart (M) opens Sea Chart overlay")
		hud.close_sea_chart()
		await _frames(2)

	hud.close_panel()
	await _frames(2)
	_finish(scene)


func _check_early_game_and_locked(sim: HarborSim, tp: PlanTripPanel) -> void:
	_assert(tp.find_child("MiniSeaChart", true, false) != null, "MiniSeaChart exists")
	_assert(tp.find_child("GroundComparisonTable", true, false) != null, "GroundComparisonTable exists")
	_assert(tp.find_child("TripTicket", true, false) != null, "TripTicket exists")
	_assert(tp.find_child("HireCrewWarning", true, false) != null, "HireCrewWarning shown with no skippers")

	var sk_mode := tp.find_child("SkipperModeCard", true, false) as Button
	_assert(sk_mode != null and sk_mode.disabled, "SkipperModeCard disabled when no skipper is hired")

	var text := _all_text(tp)
	for hdr: String in ["Time", "Cost", "Catch", "Storm", "Grade"]:
		_assert(text.contains(hdr), "Comparison table shows column header '%s'" % hdr)
	_assert(text.contains("Safest"), "Comparison table marks Safest ground without clicking")
	_assert(text.contains("Most fish"), "Comparison table marks Most fish ground without clicking")

	# Selecting locked Kelp Trench shows SailReason_kelp_trench right on the ticket
	tp.select_ground("kelp_trench")
	await _frames(2)
	var sail_locked := tp.find_child("SetSail_kelp_trench", true, false) as Button
	_assert(sail_locked != null and sail_locked.disabled, "SetSail_kelp_trench is disabled when locked")
	var reason_locked := tp.find_child("SailReason_kelp_trench", true, false)
	_assert(reason_locked != null, "SailReason_kelp_trench shown when locked ground is selected")

	# All 6 PartChip_* exist with tooltips
	for slot: String in SimFleet.PART_SLOTS:
		var chip := tp.find_child("PartChip_%s" % slot, true, false) as Control
		_assert(chip != null and chip.tooltip_text != "", "PartChip_%s present with tooltip" % slot)

	# Pair chemistry test: add two crew with a known conflict/synergy pair if defined in traits.json
	if not sim.crew.trait_pairs.is_empty():
		var pair_def: Dictionary = sim.crew.trait_pairs[0]
		var ta := str(pair_def.get("a", ""))
		var tb := str(pair_def.get("b", ""))
		sim.crew.hired_staff.append({
			"id": "pair_sk", "name": "Astrid Holm", "role": "skipper",
			"skill": 0.85, "level": 2, "xp": 100, "traits": [ta], "perks": {},
			"fatigue": 0.0, "morale": 85.0, "daily_wage": 10.0, "assignment": "",
		})
		sim.crew.hired_staff.append({
			"id": "pair_dh", "name": "Bjorn Eide", "role": "deckhand",
			"skill": 0.72, "level": 1, "xp": 0, "traits": [tb], "perks": {},
			"fatigue": 0.0, "morale": 85.0, "daily_wage": 6.0, "assignment": "",
		})
		tp.select_ground("harbor_shallows")
		tp.refresh()
		await _frames(2)
		var sk_btn := tp.find_child("CrewChip_pair_sk", true, false) as Button
		if sk_btn != null:
			sk_btn.pressed.emit()
			await _frames(2)
		var pair_txt := _all_text(tp)
		var expected_msg := str(pair_def.get("message", ""))
		if expected_msg != "":
			_assert(pair_txt.contains(expected_msg), "Pair chemistry banner displays '%s'" % expected_msg)
		sim.crew.hired_staff.clear()


func _check_compare_first_and_selection(sim: HarborSim, tp: PlanTripPanel) -> void:
	sim.hire_staff("mira_solis")
	sim.hire_staff("nadia_voss")
	tp.select_ground("harbor_shallows")
	tp.refresh()
	await _frames(2)

	# All available grounds remain visible in comparison table when switching selection
	var avail_count := sim.fleet.available_grounds().size()
	_assert(tp.find_children("GroundCard_*", "PanelContainer", true, false).size() == avail_count,
		"All %d grounds remain in comparison table" % avail_count)

	var row_hit := tp.find_child("GroundRowHit_outer_shelf", true, false) as Button
	_assert(row_hit != null, "GroundRowHit_outer_shelf clickable")
	if row_hit != null:
		row_hit.pressed.emit()
		await _frames(2)
	_assert(tp.get_selected_ground() == "outer_shelf", "Clicking row selects Outer Shelf")
	var title_lbl := tp.find_child("SelectedGroundTitle", true, false) as Label
	_assert(title_lbl != null and title_lbl.text == "Outer Shelf", "Ticket title updates to Outer Shelf")
	_assert(tp.find_children("GroundCard_*", "PanelContainer", true, false).size() == avail_count,
		"All comparison rows stay visible after selecting Outer Shelf")
	var os_card := tp.find_child("GroundCard_outer_shelf", true, false)
	var found_name_lbl := false
	if os_card != null:
		for ch in os_card.find_children("*", "Label", true, false):
			var l := ch as Label
			if l.text == "Outer Shelf" and l.size.x > 20.0:
				found_name_lbl = true
				break
	_assert(found_name_lbl, "Outer Shelf ground name renders with visible width in comparison table")
	var early_sail := tp.find_child("SetSail_outer_shelf", true, false) as Button
	if early_sail != null:
		var srect := early_sail.get_global_rect()
		var screct := tp.scroll_box.get_global_rect()
		_assert(srect.end.y <= screct.end.y + 1.0, "Early-game Set sail button fits inside 1280x720 without scrolling (%s <= %s)" % [str(srect.end.y), str(screct.end.y)])

	# Switch between hired skipper and owner ("You") and verify plain summary line updates
	var summary := tp.find_child("DispatchSummaryLine", true, false) as Label
	_assert(summary != null and summary.text.contains("skippers and the crew fishes"),
		"Hired skipper dispatch summary shown (%s)" % (summary.text if summary != null else "null"))
	var owner_btn := tp.find_child("CrewChip_owner", true, false) as Button
	if owner_btn != null:
		owner_btn.pressed.emit()
		await _frames(2)
	summary = tp.find_child("DispatchSummaryLine", true, false) as Label
	_assert(summary != null and summary.text.contains("by hand"),
		"Owner dispatch summary shown (%s)" % (summary.text if summary != null else "null"))


func _check_repeat_trips(sim: HarborSim, tp: PlanTripPanel) -> void:
	var sell_opt := tp.find_child("StandingOrderSellRule", true, false) as OptionButton
	_assert(sell_opt != null, "StandingOrderSellRule exists")
	if sell_opt != null:
		sell_opt.select(2)
		sell_opt.item_selected.emit(2) # "smoke"
	var enable := tp.find_child("EnableStandingOrder", true, false) as Button
	_assert(enable != null, "EnableStandingOrder exists")
	if enable != null:
		enable.pressed.emit()
		await _frames(2)
	var order := sim.fleet.get_standing_order(SimFleet.DEFAULT_BOAT_ID)
	_assert(bool(order.get("enabled", false)) and str(order.get("sell_rule", "")) == "smoke",
		"Standing order enabled with chosen sell rule (%s)" % str(order))
	var cancel := tp.find_child("CancelStandingOrder", true, false) as Button
	_assert(cancel != null, "CancelStandingOrder appears once repeating is active")
	if cancel != null:
		cancel.pressed.emit()
		await _frames(2)
	order = sim.fleet.get_standing_order(SimFleet.DEFAULT_BOAT_ID)
	_assert(order.is_empty() or not bool(order.get("enabled", false)), "CancelStandingOrder clears standing order")


func _seed_late_game(sim: HarborSim) -> void:
	sim.unlocks.open_all()
	sim.company.money = 25000.0
	sim.company.know_how = 60
	sim.debug_set_tier(4)
	for gid: String in ["harbor_shallows", "outer_shelf", "kelp_trench", "seal_rocks", "northern_banks", "the_deep"]:
		sim.fleet.unlock_ground(gid)
	for slot: String in SimFleet.PART_SLOTS:
		while sim.fleet.part_tier(slot) < sim.fleet.max_part_tier(slot):
			sim.fleet.install_part(slot)
	# Ensure 4 boats including a Trawler
	for hull_id: String in ["cutter", "longliner", "trawler"]:
		if sim.fleet.boats.size() < 4:
			sim.fleet.buy_boat(hull_id)
	# Ensure full trawler crew (3 skippers + 5 deckhands)
	for i in range(5):
		var cid := "dh_late_%d" % i
		if sim.crew.get_member(cid).is_empty():
			sim.crew.hired_staff.append({
				"id": cid, "name": "Hand %d" % (i + 1), "role": "deckhand",
				"skill": 0.78, "level": 3, "xp": 240, "traits": [], "perks": {},
				"fatigue": 10.0, "morale": 90.0, "daily_wage": 8.0, "assignment": "",
			})


func _check_late_game_fleet_and_crew(sim: HarborSim, tp: PlanTripPanel) -> void:
	_assert(sim.fleet.boats.size() == 4, "Late game has 4 boats")
	var boat_btns := tp.find_children("SelectBoat_*", "Button", true, false)
	_assert(boat_btns.size() == 4, "All 4 SelectBoat_* buttons rendered (got %d)" % boat_btns.size())

	# Select the Trawler (4th boat) and verify full trawler deckhand slots & 6 grounds
	var trawler_id := ""
	for b in sim.fleet.boats:
		if str(b.get("hull", "")) == "trawler":
			trawler_id = str(b["id"])
			break
	_assert(trawler_id != "", "Trawler exists in fleet")
	var trawler_btn := tp.find_child("SelectBoat_%s" % trawler_id, true, false) as Button
	if trawler_btn != null:
		trawler_btn.pressed.emit()
		await _frames(3)

	var max_dh := sim.fleet.get_max_deckhands(trawler_id)
	var picked_count := 0
	for node in tp.find_children("DeckChip_*", "Button", true, false):
		if (node as Button).button_pressed:
			picked_count += 1
	_assert(picked_count == max_dh, "Trawler auto-picks full deckhand crew (%d of %d)" % [picked_count, max_dh])

	var ground_rows := tp.find_children("GroundCard_*", "PanelContainer", true, false)
	_assert(ground_rows.size() == 6, "All 6 unlocked home grounds shown in table (got %d)" % ground_rows.size())

	# Highlight ground selects & keeps panel valid
	tp.highlight_ground("the_deep")
	await _frames(2)
	_assert(tp.get_selected_ground() == "the_deep", "highlight_ground selects the_deep")
	var deep_sail := tp.find_child("SetSail_the_deep", true, false) as Button
	_assert(deep_sail != null and not deep_sail.disabled, "SetSail_the_deep is enabled with winch & full trawler crew")


func _check_layout_and_glyphs(tp: PlanTripPanel, res: Vector2i, locale: String) -> void:
	var tag := "%s@%dx%d" % [locale, res.x, res.y]
	var prect := tp.get_global_rect()
	var vp := tp.get_viewport_rect()
	_assert(prect.end.x <= vp.end.x + 1.0 and prect.end.y <= vp.end.y + 1.0,
		"PlanTripPanel fits viewport (%s: %s in %s)" % [tag, str(prect), str(vp)])

	var sail := tp.find_child("SetSail_%s" % tp.get_selected_ground(), true, false) as Button
	_assert(sail != null, "SetSail button present (%s)" % tag)
	if sail != null:
		var srect := sail.get_global_rect()
		_assert(srect.end.x <= prect.end.x + 2.0,
			"SetSail button fits within panel width (%s: %s > %s)" % [tag, str(srect.end.x), str(prect.end.x)])

	_check_no_forbidden_glyphs(tp, "PlanTrip " + tag)


func _all_text(node: Node) -> String:
	var out := ""
	if node is Label:
		out += (node as Label).text + "\n"
	elif node is Button:
		out += (node as Button).text + "\n"
	for ch in node.get_children():
		out += _all_text(ch)
	return out


func _check_no_forbidden_glyphs(node: Node, context: String) -> void:
	if node is Label:
		var t := (node as Label).text
		for g: String in FORBIDDEN_GLYPHS:
			_assert(not t.contains(g), "%s Label '%s' contains forbidden glyph '%s'" % [context, t, g])
	elif node is Button:
		var t := (node as Button).text
		for g: String in FORBIDDEN_GLYPHS:
			_assert(not t.contains(g), "%s Button '%s' contains forbidden glyph '%s'" % [context, t, g])
	for ch in node.get_children():
		_check_no_forbidden_glyphs(ch, context)


func _finish(scene: Node) -> void:
	TranslationServer.set_locale("en")
	if scene != null and is_instance_valid(scene):
		scene.queue_free()
	await _frames(3)
	if _failures.is_empty():
		print("UI_PLAN_TRIP_OK: all Plan Trip sea chart & ticket checks passed")
	else:
		printerr("UI_PLAN_TRIP_FAILED: %d failure(s)" % _failures.size())
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: " + msg)

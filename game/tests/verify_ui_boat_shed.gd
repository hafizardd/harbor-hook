extends SceneTree
## Verifies the redesigned Boat Shed labelled blueprint panel (#230):
##  - Blueprint projects real 3D BoatModel geometry for ALL FOUR hulls (skiff, cutter, longliner, trawler)
##    with non-empty solid & pale edges and non-overlapping 1-6 callout badges
##  - All 6 parts visible simultaneously without scrolling at 1280x720 (English & Indonesian)
##  - Selecting each part updates only the detail strip (InstallPart_<slot>) while keeping all 6 rows visible
##  - Locked part displays unlock task rows; maxed part displays "Best there is"
##  - Your fleet tab repairs boats; Buy a boat tab buys new hulls & second-hand boats
##  - Zero forbidden glyphs (including Unicode squares/arrows) and clean exit via App.quit(0)

const FORBIDDEN_GLYPHS := ["★", "✓", "✔", "✕", "✖", "⚓", "○", "▶", "|", "•", "—", "·", "■", "□", "→"]

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	SaveGame.save_dir = "user://verify_ui_boat_shed_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)

	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	sim.company.money = 12000.0
	sim.debug_set_tier(4)

	# 1. Open Boat Shed with unlocks still locked first to verify locked task rows
	hud.open_panel("boatshed")
	var shed := hud.get_panel("boatshed") as BoatShedPanel
	_assert(shed != null, "BoatShedPanel exists")
	if shed == null:
		_finish(scene)
		return
	await _frames(3)
	_assert(shed.get_tab() == "parts", "Boat Shed defaults to parts tab")
	var locked_btn := shed.find_child("InstallPart_engine", true, false) as Button
	_assert(locked_btn != null and locked_btn.disabled, "Locked engine install button is disabled")
	_assert(shed.find_child("PartUnlockTasks", true, false) != null, "Locked engine shows unlock tasks in detail strip")

	# 2. Open all unlocks and buy all 4 hull classes to test blueprint projection on every hull
	sim.unlocks.open_all()
	for hid: String in ["cutter", "longliner", "trawler"]:
		var buy_res := sim.fleet.buy_boat(hid)
		_assert(bool(buy_res.get("ok", false)), "Bought %s for blueprint test" % hid)
	shed.refresh()
	await _frames(3)

	# 3. Verify real 3D blueprint geometry & non-overlapping callouts for ALL FOUR hulls
	for boat: Dictionary in sim.fleet.boats:
		var bid := str(boat["id"])
		var hid := str(boat["hull"])
		shed.select_boat(bid)
		await _frames(2)
		var bp := shed.find_child("BoatBlueprint", true, false) as BoatBlueprintView
		_assert(bp != null, "BoatBlueprintView present for %s" % hid)
		if bp != null:
			_assert(bp.get_solid_edge_count() >= 25, "%s blueprint has >= 25 solid edges (got %d)" % [hid, bp.get_solid_edge_count()])
			_assert(bp.get_pale_edge_count() >= 10, "%s blueprint has >= 10 pale upgrade edges (got %d)" % [hid, bp.get_pale_edge_count()])
			var rects := bp.get_callout_rects()
			_assert(rects.size() == 6, "%s blueprint has 6 callout badges" % hid)
			var keys := rects.keys()
			for i in range(keys.size()):
				for j in range(i + 1, keys.size()):
					var r1: Rect2 = rects[keys[i]] as Rect2
					var r2: Rect2 = rects[keys[j]] as Rect2
					_assert(not r1.intersects(r2), "%s callout badges %s and %s do not overlap" % [hid, str(keys[i]), str(keys[j])])

	shed.select_boat(str(sim.fleet.boats[0]["id"]))
	await _frames(2)

	# 4. Layout fit & no-scroll visibility check in English & Indonesian at 1280x720 and 2560x1440
	for res: Vector2i in [Vector2i(1280, 720), Vector2i(2560, 1440)]:
		root.size = res
		for locale: String in ["en", "id"]:
			TranslationServer.set_locale(locale)
			for tab_id: String in ["parts", "fleet", "buy"]:
				shed.set_tab(tab_id)
				shed.refresh()
				await _frames(3)
				var tag := "%s/%s@%dx%d" % [tab_id, locale, res.x, res.y]
				var prect := shed.get_global_rect()
				var vp := shed.get_viewport_rect()
				_assert(prect.end.x <= vp.end.x + 1.0 and prect.end.y <= vp.end.y + 1.0, "Boat Shed fits viewport (%s: %s in %s)" % [tag, str(prect), str(vp)])
				_check_no_forbidden_glyphs(shed, tag)
				if tab_id == "parts":
					_check_all_six_parts_visible(shed, tag)

	# Restore English at 1280x720 for behavioral assertions
	TranslationServer.set_locale("en")
	root.size = Vector2i(1280, 720)
	shed.set_tab("parts")
	shed.refresh()
	await _frames(3)

	# 5. Selecting each part updates only the detail strip (InstallPart_<slot>) while keeping all 6 rows visible
	for slot: String in SimFleet.PART_SLOTS:
		var hit := shed.find_child("PartHit_%s" % slot, true, false) as Button
		_assert(hit != null, "PartHit_%s exists" % slot)
		if hit != null:
			hit.pressed.emit()
			await _frames(2)
		var list := shed.find_child("PartsList", true, false)
		_assert(list != null and list.get_child_count() == 6, "All 6 part rows stay visible after selecting %s" % slot)
		var install := shed.find_child("InstallPart_%s" % slot, true, false) as Button
		_assert(install != null and not install.disabled, "InstallPart_%s active in detail strip" % slot)
		for other: String in SimFleet.PART_SLOTS:
			if other != slot:
				_assert(shed.find_child("InstallPart_%s" % other, true, false) == null, "Only InstallPart_%s shown in detail strip" % slot)

	# 6. Install engine to max tier and verify maxed message + disabled button
	shed.select_part("engine")
	await _frames(2)
	while sim.fleet.part_tier("engine") < sim.fleet.max_part_tier("engine"):
		var inst := shed.find_child("InstallPart_engine", true, false) as Button
		_assert(inst != null and not inst.disabled, "InstallPart_engine clickable before max")
		if inst != null:
			inst.pressed.emit()
			await _frames(2)
	var max_lbl := shed.find_child("PartMaxedLabel", true, false) as Label
	var max_btn := shed.find_child("InstallPart_engine", true, false) as Button
	_assert(max_lbl != null and max_lbl.text == "Best there is", "Maxed part displays 'Best there is'")
	_assert(max_btn != null and max_btn.disabled, "Maxed part button is disabled")

	# 7. Fleet tab repair works
	var boat_id := str(sim.fleet.boats[0]["id"])
	(sim.fleet.boats[0] as Dictionary)["condition"] = 60.0
	shed.set_tab("fleet")
	await _frames(2)
	_assert(shed.find_child("OwnedBoat_%s" % boat_id, true, false) != null, "Fleet tab shows OwnedBoat_%s" % boat_id)
	var rep := shed.find_child("RepairBoat_%s" % boat_id, true, false) as Button
	_assert(rep != null and not rep.disabled, "RepairBoat_%s enabled for worn boat" % boat_id)
	if rep != null:
		rep.pressed.emit()
		await _frames(2)
	_assert(float(sim.fleet.get_boat(boat_id).get("condition", 0.0)) >= 99.9, "RepairBoat restores boat to 100%% hull")

	# 8. Buy tab: verify BuyHull_* and BuyUsed_* work when a free berth is open
	sim.fleet.boats.resize(1)
	sim.fleet.refresh_used_listings(1)
	shed.set_tab("buy")
	await _frames(2)
	var buy_hull := shed.find_child("BuyHull_cutter", true, false) as Button
	_assert(buy_hull != null and not buy_hull.disabled, "BuyHull_cutter enabled when berth is free")
	var boats_before := sim.fleet.boats.size()
	if buy_hull != null:
		buy_hull.pressed.emit()
		await _frames(2)
	_assert(sim.fleet.boats.size() == boats_before + 1, "BuyHull_cutter adds a boat to the fleet")

	if not sim.fleet.used_listings.is_empty():
		var lid := str(sim.fleet.used_listings[0]["id"])
		var buy_used := shed.find_child("BuyUsed_%s" % lid, true, false) as Button
		_assert(buy_used != null and not buy_used.disabled, "BuyUsed_%s enabled when berth is free" % lid)
		var count_before := sim.fleet.boats.size()
		if buy_used != null:
			buy_used.pressed.emit()
			await _frames(2)
		_assert(sim.fleet.boats.size() == count_before + 1, "BuyUsed_%s adds second-hand boat to fleet" % lid)

	hud.close_panel()
	await _frames(2)
	_finish(scene)


func _check_all_six_parts_visible(shed: BoatShedPanel, tag: String) -> void:
	var list := shed.find_child("PartsList", true, false) as Control
	_assert(list != null and list.get_child_count() == 6, "PartsList has 6 rows (%s)" % tag)
	if list == null:
		return
	var vbar := shed.scroll_box.get_v_scroll_bar()
	_assert(vbar == null or not vbar.visible, "Parts tab needs no vertical scrollbar (%s)" % tag)
	var srect := shed.scroll_box.get_global_rect()
	for slot: String in SimFleet.PART_SLOTS:
		var row := list.find_child("PartCard_%s" % slot, true, false) as Control
		_assert(row != null, "PartCard_%s exists (%s)" % [slot, tag])
		if row != null:
			var rrect := row.get_global_rect()
			_assert(rrect.position.y >= srect.position.y - 1.0 and rrect.end.y <= srect.end.y + 1.5,
				"PartCard_%s visible without scrolling (%s: row=%s scroll=%s)" % [slot, tag, str(rrect), str(srect)])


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
		print("UI_BOAT_SHED_OK: all Boat Shed blueprint checks passed")
	else:
		printerr("UI_BOAT_SHED_FAILED: %d failure(s)" % _failures.size())
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: " + msg)

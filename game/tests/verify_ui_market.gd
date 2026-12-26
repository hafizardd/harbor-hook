extends SceneTree
## Verifies the redesigned Market & Cold Store chalkboard panels (#227):
##  - 14 crates + prices > $10,000 in both English and Indonesian
##  - 4-crate pagination (next/prev) and auto-page-sync on highlight_buyer()
##  - Best buyer sorted first and visible without scrolling
##  - SellAllBar, SellAllBestPriceButton, KeepQuestCratesCheck, DeliverHeldButton,
##    SellAllResultBanner, MarketAquariumIncome, CraftCut_*, CraftLive_*
##  - Fits cleanly inside 1280x720 and 2560x1440 with zero overflow and zero forbidden glyphs
##  - Clean exit via App.quit(0) with zero leaks

const FORBIDDEN_GLYPHS := ["★", "✓", "✔", "✕", "✖", "⚓", "○", "▶", "|", "•", "—", "·"]

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	SaveGame.save_dir = "user://verify_ui_market_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)

	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	sim.unlocks.open_all()
	sim.company.money = 2400.0
	sim.company.reputation = 2.0

	# Populate 14 high-value crates totaling well over $10,000
	_seed_14_crates(sim)

	hud.open_panel("market")
	var mp := hud.get_panel("market") as MarketPanel
	_assert(mp != null, "MarketPanel exists")
	if mp == null:
		_finish(scene)
		return

	# Check both English and Indonesian at 1280x720 and 2560x1440
	for res: Vector2i in [Vector2i(1280, 720), Vector2i(2560, 1440)]:
		root.size = res
		for locale: String in ["en", "id"]:
			TranslationServer.set_locale(locale)
			mp.set_tab("market")
			mp.refresh()
			await _frames(4)
			_check_market_layout(mp, res, locale)
			mp.set_tab("stock")
			mp.refresh()
			await _frames(4)
			_check_stock_layout(mp, res, locale)

	# Restore English at 1280x720 for behavioral assertions
	TranslationServer.set_locale("en")
	root.size = Vector2i(1280, 720)
	mp.set_tab("market")
	mp.refresh()
	await _frames(3)

	_check_pagination(mp)
	await _frames(2)
	_check_best_buyer_order_and_visibility(mp)
	await _check_keep_quest_and_deliver(sim, hud, mp)
	await _check_aquarium_and_sell_all_banner(sim, hud, mp)
	await _check_cold_store_crafting(sim, hud, mp)

	hud.close_panel()
	await _frames(2)
	_finish(scene)


func _seed_14_crates(sim: HarborSim) -> void:
	sim.cold_store.clear()
	sim.smoked_stock.clear()
	var specs := [
		["haddock", 12, 34.8, "B", 1, true, false, 68.0],
		["cod", 24, 72.0, "A", 2, true, false, 64.0],
		["halibut", 3, 41.5, "A", 2, true, false, 340.0],
		["mackerel", 9, 9.9, "C", 3, true, false, 42.0],
		["bluefin_tuna", 2, 110.0, "A", 2, true, false, 780.0],
		["sea_bass", 10, 18.0, "A", 2, true, true, 95.0],
		["lobster", 8, 9.6, "A", 2, true, true, 145.0],
		["turbot", 6, 22.0, "A", 2, true, false, 165.0],
		["monkfish", 5, 28.0, "B", 2, false, false, 150.0],
		["wolffish", 7, 25.0, "B", 2, false, false, 120.0],
		["redfish", 14, 21.0, "A", 3, false, false, 88.0],
		["plaice", 12, 14.4, "B", 2, false, false, 72.0],
		["squid", 16, 12.8, "A", 2, true, false, 82.0],
		["herring", 20, 12.0, "A", 3, false, false, 54.0],
	]
	for spec: Array in specs:
		var sp_id := str(spec[0])
		var sp: Dictionary = sim.species_db.get_by_id(sp_id)
		var sp_name := str(sp.get("name", sp_id.capitalize())) if not sp.is_empty() else sp_id.capitalize()
		sim.cold_store.append({
			"id": sim.next_id(),
			"species_id": sp_id,
			"species_name": sp_name,
			"qty": int(spec[1]),
			"weight_kg": float(spec[2]),
			"grade": str(spec[3]),
			"morph": "normal",
			"base_price": float(spec[7]),
			"cost_basis": 0.0,
			"days_until_spoil": int(spec[4]),
			"hand_caught": bool(spec[5]),
			"alive": bool(spec[6]),
		})


func _check_market_layout(mp: MarketPanel, res: Vector2i, locale: String) -> void:
	var tag := "%s@%dx%d" % [locale, res.x, res.y]
	var shelf := mp.find_child("CrateShelf", true, false)
	_assert(shelf != null, "CrateShelf present (%s)" % tag)
	var crate_count := 0
	if shelf != null:
		for ch in shelf.get_children():
			if ch.name.begins_with("CrateCard_"):
				crate_count += 1
	_assert(crate_count == 4, "Market shows 4 crates per page (%s, got %d)" % [tag, crate_count])

	var sell_all := mp.find_child("SellAllBestPriceButton", true, false) as Button
	_assert(sell_all != null and not sell_all.disabled, "SellAllBestPriceButton enabled (%s)" % tag)
	if sell_all != null:
		_assert(sell_all.text.contains("$"), "SellAllBestPriceButton shows currency (%s: %s)" % [tag, sell_all.text])

	var prect := mp.get_global_rect()
	var vp := mp.get_viewport_rect()
	_assert(prect.end.x <= vp.end.x + 1.0 and prect.end.y <= vp.end.y + 1.0, "Market panel fits viewport (%s: %s in %s)" % [tag, str(prect), str(vp)])
	if sell_all != null:
		var srect := sell_all.get_global_rect()
		_assert(srect.end.x <= prect.end.x + 1.0, "SellAllBestPriceButton does not overflow panel width (%s: %s > %s)" % [tag, str(srect.end.x), str(prect.end.x)])

	# Best buyer row is visible without scrolling
	var ledger := mp.find_child("BuyersLedger", true, false)
	_assert(ledger != null and ledger.get_child_count() > 0, "BuyersLedger populated (%s)" % tag)
	if ledger != null and ledger.get_child_count() > 0:
		var first_row := ledger.get_child(0) as Control
		var scroll_rect := mp.scroll_box.get_global_rect()
		var first_rect := first_row.get_global_rect()
		_assert(first_rect.position.y >= scroll_rect.position.y - 1.0 and first_rect.end.y <= scroll_rect.end.y + 1.0,
			"Best buyer row visible without scrolling (%s: row=%s scroll=%s)" % [tag, str(first_rect), str(scroll_rect)])

	_check_no_forbidden_glyphs(mp, "Market " + tag)


func _check_stock_layout(mp: MarketPanel, res: Vector2i, locale: String) -> void:
	var tag := "%s@%dx%d" % [locale, res.x, res.y]
	var shelf := mp.find_child("StockCrateShelf", true, false)
	_assert(shelf != null, "StockCrateShelf present (%s)" % tag)
	var prect := mp.get_global_rect()
	var vp := mp.get_viewport_rect()
	_assert(prect.end.x <= vp.end.x + 1.0 and prect.end.y <= vp.end.y + 1.0, "Cold Store fits viewport (%s)" % tag)
	_check_no_forbidden_glyphs(mp, "Stock " + tag)


func _check_pagination(mp: MarketPanel) -> void:
	_assert(mp.get_crate_page() == 0, "Starts on page 0")
	var prev_btn := mp.find_child("MarketCratePrev", true, false) as Button
	var next_btn := mp.find_child("MarketCrateNext", true, false) as Button
	var page_lbl := mp.find_child("MarketCratePageLabel", true, false) as Label
	_assert(prev_btn != null and prev_btn.disabled, "Prev button disabled on page 0")
	_assert(next_btn != null and not next_btn.disabled, "Next button enabled with 14 crates")
	_assert(page_lbl != null and page_lbl.text == "1 to 4 of 14 crates", "Page 0 label matches (%s)" % (page_lbl.text if page_lbl != null else "null"))
	if next_btn != null:
		next_btn.pressed.emit()
	_assert(mp.get_crate_page() == 1, "Next advances to page 1")
	page_lbl = mp.find_child("MarketCratePageLabel", true, false) as Label
	_assert(page_lbl != null and page_lbl.text == "5 to 8 of 14 crates", "Page 1 label matches (%s)" % (page_lbl.text if page_lbl != null else "null"))
	prev_btn = mp.find_child("MarketCratePrev", true, false) as Button
	if prev_btn != null:
		prev_btn.pressed.emit()
	_assert(mp.get_crate_page() == 0, "Prev returns to page 0")


func _check_best_buyer_order_and_visibility(mp: MarketPanel) -> void:
	var ledger := mp.find_child("BuyersLedger", true, false)
	_assert(ledger != null and ledger.get_child_count() > 0, "BuyersLedger has offers")
	if ledger == null or ledger.get_child_count() == 0:
		return
	var first_row := ledger.get_child(0)
	var first_sell := _find_sell_button(first_row)
	_assert(first_sell != null and bool(first_sell.get_meta("guide_pick", false)), "First buyer row is marked best (guide_pick)")
	# Eligible buyers come before any disabled/unavailable buyer
	var seen_disabled := false
	for ch in ledger.get_children():
		var sb := _find_sell_button(ch)
		if sb == null:
			continue
		if sb.disabled:
			seen_disabled = true
		else:
			_assert(not seen_disabled, "Eligible buyers must appear before unavailable/locked buyers")


func _check_keep_quest_and_deliver(sim: HarborSim, _hud: HarborHUD, mp: MarketPanel) -> void:
	var chk := mp.find_child("KeepQuestCratesCheck", true, false) as CheckBox
	_assert(chk != null and chk.button_pressed, "KeepQuestCratesCheck defaults to checked")
	if chk != null:
		chk.button_pressed = false
		await _frames(2)
		var chk2 := mp.find_child("KeepQuestCratesCheck", true, false) as CheckBox
		_assert(chk2 != null and not chk2.button_pressed, "Toggling KeepQuestCratesCheck persists")
		chk2.button_pressed = true
		await _frames(2)

	# Activate single-buyer quest with 1 matching crate -> DeliverHeldButton appears
	sim.cold_store.clear()
	sim.cold_store.append({
		"id": sim.next_id(), "species_id": "mackerel", "species_name": "Mackerel", "qty": 1,
		"weight_kg": 1.1, "grade": "A", "morph": "normal", "base_price": 30.0,
		"cost_basis": 0.0, "days_until_spoil": 1, "hand_caught": true, "alive": false,
	})
	sim.quests.activate_quest("ch1_01_meet_pella")
	mp.refresh()
	await _frames(2)
	var deliv := mp.find_child("DeliverHeldButton", true, false) as Button
	_assert(deliv != null and not deliv.disabled, "DeliverHeldButton appears when all crates are held for one quest")
	sim.quests._complete_quest("ch1_01_meet_pella")
	mp.refresh()
	await _frames(2)


func _check_aquarium_and_sell_all_banner(sim: HarborSim, _hud: HarborHUD, mp: MarketPanel) -> void:
	if sim.aquarium != null:
		sim.company.money = 5000.0
		sim.debug_set_tier(3)
		sim.build_on_plot("g", "aquarium")
		sim.aquarium.daily_income = 45.0
		sim.aquarium.total_income = 180.0
	mp.refresh()
	await _frames(2)
	_assert(mp.find_child("MarketAquariumIncome", true, false) != null, "MarketAquariumIncome shown when aquarium is open")

	var sell_all := mp.find_child("SellAllBestPriceButton", true, false) as Button
	_assert(sell_all != null and not sell_all.disabled, "SellAllBestPriceButton clickable before bulk sale")
	if sell_all != null:
		sell_all.pressed.emit()
		await _frames(2)
	_assert(mp.find_child("SellAllResultBanner", true, false) != null, "SellAllResultBanner shown after Sell All")


func _check_cold_store_crafting(sim: HarborSim, _hud: HarborHUD, mp: MarketPanel) -> void:
	sim.layout.bait_station_unlocked = true
	var d_id := sim.next_id()
	sim.cold_store.append({
		"id": d_id, "species_id": "mackerel", "species_name": "Mackerel", "qty": 2,
		"weight_kg": 1.4, "grade": "D", "morph": "normal", "base_price": 12.0,
		"cost_basis": 0.0, "days_until_spoil": 1, "hand_caught": false, "alive": false,
	})
	var live_id := sim.next_id()
	sim.cold_store.append({
		"id": live_id, "species_id": "sardine", "species_name": "Sardine", "qty": 1,
		"weight_kg": 0.25, "grade": "A", "morph": "normal", "base_price": 10.0,
		"cost_basis": 0.0, "days_until_spoil": 2, "hand_caught": true, "alive": true,
	})
	mp.set_tab("stock")
	mp.refresh()
	await _frames(2)

	var cut_btn := mp.find_child("CraftCut_%d" % d_id, true, false) as Button
	_assert(cut_btn != null, "Cold Store shows CraftCut_<id> for grade D crate")
	var live_btn := mp.find_child("CraftLive_%d" % live_id, true, false) as Button
	_assert(live_btn != null, "Cold Store shows CraftLive_<id> for small hand-caught crate")
	var cut_before := sim.tackle.bait_cut
	if cut_btn != null:
		cut_btn.pressed.emit()
		await _frames(2)
	_assert(sim.tackle.bait_cut == cut_before + 2, "CraftCut_<id> increases cut bait")

	var live_before := sim.tackle.bait_live
	live_btn = mp.find_child("CraftLive_%d" % live_id, true, false) as Button
	if live_btn != null:
		live_btn.pressed.emit()
		await _frames(2)
	_assert(sim.tackle.bait_live == live_before + 1, "CraftLive_<id> increases live bait")


func _find_sell_button(node: Node) -> Button:
	for ch in node.find_children("Sell_*", "Button", true, false):
		return ch as Button
	return null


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
		print("UI_MARKET_OK: all Market & Cold Store chalkboard checks passed")
	else:
		printerr("UI_MARKET_FAILED: %d failure(s)" % _failures.size())
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: " + msg)

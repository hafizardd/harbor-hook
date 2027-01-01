extends SceneTree
## Headless M10 HUD checks (#38-#44): the Logbook's journal and angler tabs,
## species pages and silhouettes, perk buying and reforging, the Net Loft's
## gear/lure/bait bench, the Boat Shed, Plan Trip's forecast, the market's
## hand-caught premiums, the trip report modal and the fishing lure strip.
## Run: godot --headless --path game -s res://tests/verify_m10_hud.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	root.size = Vector2i(1280, 720)
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	_assert(packed != null, "harbor_spike.tscn loads")
	if packed == null:
		_finish()
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var sim: HarborSim = scene.sim
	sim.unlocks.open_all()
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.company.money = 5000.0
	sim.company.owner_xp = 200
	sim.company.reputation = 2.0
	hud.refresh()

	_assert(hud._level_lbl.text == "Lv.3", "the top bar shows the angler level")
	_assert((hud._level_lbl.get_parent() as Control).tooltip_text.contains("Logbook (J)"), "the level pill points at the Logbook")
	_assert(hud.find_child("AnglerCard", true, false) != null, "the right column has an Angler card")
	_assert(_find_button(hud, "Gear") != null, "the dock has a Gear button")
	_assert(hud._perk_badge.visible, "unspent perk points show a badge on the Logbook")

	await _check_drawer(sim, hud)
	await _check_book(sim, hud)
	await _check_logbook(sim, hud)
	await _check_net_loft(sim, hud)
	await _check_boat_shed(sim, hud)
	await _check_plan_trip(sim, hud)
	await _check_market(sim, hud)
	await _check_trip_report(sim, hud)
	await _check_shortcuts(scene, hud)
	await _check_lure_bag(sim, scene)

	scene.queue_free()
	await process_frame
	_finish()


func _check_drawer(sim: HarborSim, hud: HarborHUD) -> void:
	hud.open_panel("netloft")
	await create_timer(0.22).timeout
	var panel := hud.get_panel("netloft")
	var layer := hud.find_child("DrawerLayer", true, false) as Control
	var backdrop := hud.find_child("DrawerBackdrop", true, false) as ColorRect
	_assert(layer != null and layer.visible, "the drawer layer opens")
	_assert(panel != null and panel.is_open(), "the Net Loft opens in the drawer")
	if panel == null:
		return
	var rect := panel.get_global_rect()
	_assert(rect.position.x < 100.0, "drawer panel left edge < 100")
	_assert(rect.size.x <= 620.0, "drawer panel width <= 620")
	_assert(rect.position.x + rect.size.x < 640.0, "drawer right edge < 640 at 1280")
	_assert(rect.position.y >= 70.0, "drawer panel starts below the top bar")
	_assert(rect.position.y + rect.size.y <= 640.0, "drawer panel ends above the dock")
	var dock := hud.find_child("BottomDock", true, false) as Control
	_assert(dock != null and not rect.intersects(dock.get_global_rect()), "drawer does not cover the dock")
	var top_row := hud.find_child("TopRow", true, false) as Control
	var right_col := hud.find_child("RightCol", true, false) as Control
	_assert(top_row != null and not rect.intersects(top_row.get_global_rect()), "the drawer does not cover the top bar")
	_assert(right_col != null and rect.position.x + rect.size.x < right_col.get_global_rect().position.x, "the drawer leaves the right column clear")
	_assert(backdrop != null and backdrop.visible, "the drawer backdrop shows")
	if backdrop != null:
		_assert(backdrop.mouse_filter == Control.MOUSE_FILTER_STOP, "the backdrop catches clicks")
		_assert(backdrop.color.a <= 0.12, "the backdrop is subtle")
		_assert(backdrop.position.y >= 70.0, "the backdrop starts below the top bar")
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT
		click.pressed = true
		backdrop.gui_input.emit(click)
		await create_timer(0.2).timeout
		_assert(hud.get_active_panel() == "", "clicking the backdrop closes the drawer")
		_assert(layer == null or not layer.visible, "the backdrop click hides the drawer layer")
	else:
		hud.close_panel()
		await create_timer(0.2).timeout
		_assert(layer == null or not layer.visible, "closing the drawer hides its layer")


## The open book: between the top bar and the dock, two pages, page turning.
func _check_book(sim: HarborSim, hud: HarborHUD) -> void:
	var panel := hud.get_panel("journal") as FishJournalPanel
	hud.open_panel("journal")
	await create_timer(0.22).timeout
	var rect := panel.get_global_rect()
	_assert(rect.position.x >= 0.0 and rect.end.x <= 1280.0, "the book fits the screen (%s)" % rect)
	for bar: String in ["TopRow", "BottomDock"]:
		_assert(not rect.intersects((hud.find_child(bar, true, false) as Control).get_global_rect()), "the book leaves %s clear" % bar)
	var book := (panel.find_child("Book", true, false) as Control).get_global_rect()
	_assert(book.position.y > 46.0 and book.end.y < (hud.find_child("BottomDock", true, false) as Control).get_global_rect().position.y, "the cover stays between the bars (%s)" % book)
	var left := panel.find_child("LeftPage", true, false) as Control
	var right := panel.find_child("RightPage", true, false) as Control
	_assert(left != null and right != null and absf(left.size.x - right.size.x) < 2.0, "both pages are equally wide")
	(panel.find_child("Ground_all", true, false) as Button).pressed.emit()
	await process_frame
	await process_frame
	var seen := {}
	for i in 4: # all fish together take four pages, without a scroll bar
		for cell in panel.find_child("JournalGridScroll", true, false).find_children("Fish_*", "Button", true, false):
			seen[cell.name] = true
		if i < 3:
			(panel.find_child("NextPage", true, false) as Button).pressed.emit()
	_assert(seen.size() == sim.species_db.all_species().size(), "All fish shows every fish on its pages (%d)" % seen.size())
	(panel.find_child("PrevPage", true, false) as Button).pressed.emit()
	_assert(panel._list_page == 2, "and turns back")

	panel._ground_filter = "outer_shelf"
	var order := panel.page_order()
	_assert(order.size() == int(sim.journal_progress("outer_shelf")["total"]) or order.size() > 2, "a ground has its own pages")
	for sp_id in order: # every page fits, caught or not
		sim.inventory.journal[sp_id] = _page(1)
		panel.select_species(sp_id)
		await process_frame
		await process_frame
		var turn := panel.find_child("NextPage", true, false) as Control
		_assert(panel.get_global_rect().size.is_equal_approx(rect.size) and (turn == null or turn.get_global_rect().end.y < book.end.y), "%s's spread keeps the book's size" % sp_id)
		sim.inventory.journal.erase(sp_id)
	panel.select_species(order[0])
	_assert(panel.find_child("PrevPage", true, false) == null and panel.find_child("BackToJournal", true, false) != null, "the first page turns back to the contents")
	(panel.find_child("NextPage", true, false) as Button).pressed.emit()
	_assert(panel._selected == order[1], "Next turns the page")
	panel._input(_key_event(KEY_LEFT))
	_assert(panel._selected == order[0], "the Left arrow turns back")
	panel._input(_key_event(KEY_LEFT))
	_assert(panel._selected == order[0], "and stops at the cover")
	panel.select_species(order[-1])
	_assert(panel.find_child("NextPage", true, false) == null, "the last page has no next page")
	panel._input(_key_event(KEY_BACKSPACE))
	_assert(panel._selected == "", "Backspace returns to the list")

	panel._ground_filter = "outer_shelf"
	panel.select_species("cod")
	_assert(panel.page_order().has("cod"), "a fish from another ground opens in its own chapter")
	panel.back_to_journal()

	# A toast lies in the middle over the open panel; the banner waits in the top bar.
	hud.show_toast("Landed 2 crate(s) in Cold Store!")
	hud.show_completion_banner("Quest Complete: Three for the Pan", "+$40, +2 KH")
	await create_timer(0.4).timeout
	var toast := hud.find_child("ToastPanel", true, false) as Control
	var banner := hud.find_child("QuestBanner", true, false) as Control
	var mid := hud.size.x * 0.5
	_assert(toast.visible and absf(toast.get_global_rect().get_center().x - mid) < 2.0 and toast.get_global_rect().position.y > 80.0, "a toast is centered, below the top bar (%s)" % toast.get_global_rect())
	_assert(hud._toast_wrap.z_index > hud.get_modal().z_index and toast.mouse_filter == Control.MOUSE_FILTER_IGNORE, "over everything, and clicks go through")
	hud._toast_timer = 0.01
	await create_timer(0.1).timeout
	_assert(banner.visible and not banner.get_global_rect().intersects(rect), "the banner shows in the top bar (%s)" % banner.get_global_rect())
	hud.show_toast("Old Ebbe says the herring run early this year, so set the nets before the ferry comes in on Thursday morning.")
	await create_timer(0.4).timeout
	_assert(toast.size.x < 520.0 and absf(toast.get_global_rect().get_center().x - mid) < 2.0, "a long toast wraps (%s)" % toast.get_global_rect())
	hud._toast_timer = 0.01
	hud._banner_timer = 0.01
	hud.close_panel()
	await create_timer(0.2).timeout


func _check_logbook(sim: HarborSim, hud: HarborHUD) -> void:
	var panel := hud.get_panel("journal") as FishJournalPanel
	_assert(panel != null, "the Logbook is registered as the journal panel")
	if panel == null:
		return
	_assert(panel.get_title() == "Logbook", "the panel title is Logbook")
	hud.open_panel("journal")
	await process_frame
	var text := _text_of(panel)
	_assert(panel.find_child("JournalTab", true, false) != null and panel.find_child("AnglerTab", true, false) != null, "Logbook shows the Journal and Angler tabs")
	_assert(text.contains("of 41 fish found"), "the first page shows one compact completion line")
	_assert(text.contains("All fish") and text.contains("Legends"), "the ground rail has All fish and Legends")
	_assert(panel.find_child("TitlesLine", true, false) == null, "the long all-titles line is gone")
	for ground in sim.grounds:
		_assert(text.contains(str(ground.get("name", ""))), "the rail lists %s" % ground.get("name", ""))

	sim.inventory.journal["sardine"] = _page(2)
	sim.inventory.discovered_species["sardine"] = true
	panel.refresh()
	await process_frame
	_assert(_text_of(panel).contains("Sardine"), "a caught card shows its species name")

	var missing := _find_button(panel, "Missing")
	_assert(missing != null, "the card grid has a Missing filter")
	if missing != null:
		missing.pressed.emit()
		await process_frame
		_assert(not _text_of(panel).contains("Sardine"), "Missing hides caught pages")
	var caught_filter := _find_button(panel, "Caught")
	_assert(caught_filter != null, "the card grid has a Caught filter")
	if caught_filter != null:
		caught_filter.pressed.emit()
		await process_frame
		_assert(_text_of(panel).contains("Sardine"), "Caught shows only caught pages")
	var all_filter := _find_button(panel, "All")
	if all_filter != null:
		all_filter.pressed.emit()
		await process_frame

	var cod_page := _page(2)
	cod_page["morphs"] = {"normal": 1, "golden": 1}
	cod_page["first"] = true
	cod_page["best_lure"] = "jig"
	cod_page["best_lure_count"] = 1
	cod_page["lures"] = {"jig": 1}
	sim.inventory.journal["cod"] = cod_page
	sim.inventory.discovered_species["cod"] = true
	panel.select_species("cod")
	await process_frame
	var detail := _text_of(panel)
	_assert(detail.contains("Cod"), "the species page shows the name")
	_assert(detail.contains("Lead jig"), "the species page shows the best lure")
	_assert(detail.contains("Golden 1"), "the morph gallery shows seen counts")
	_assert(detail.contains("Caught 2 times"), "the species page shows times caught")
	_assert(detail.contains("New page: Cod"), "a first catch shows the NewPage banner")
	panel.back_to_journal()
	await process_frame
	_assert(not _text_of(panel).contains("New page: Cod"), "back_to_journal leaves the species page")

	panel.select_species("halibut")
	await process_frame
	var unknown := _text_of(panel)
	var halibut := sim.species_db.get_by_id("halibut")
	_assert(unknown.contains("???"), "an undiscovered page keeps the name hidden")
	_assert(unknown.contains(str(halibut.get("hint", ""))), "an undiscovered page shows the hint")
	panel.select_species("lobster")
	await process_frame
	_assert(_text_of(panel).contains("Pots only"), "Lobster's page says it needs pots")

	# Complete the shallows set: the rail and section mark it.
	for sp in sim.species_db.catchable_species("harbor_shallows"):
		sim.inventory.journal[str(sp["id"])] = _page(1)
		sim.inventory.discovered_species[str(sp["id"])] = true
	sim.inventory.check_ground_rewards()
	panel.back_to_journal()
	panel.refresh()
	await process_frame
	(panel.find_child("Ground_harbor_shallows", true, false) as Button).pressed.emit()
	await process_frame
	var completed := _text_of(panel)
	_assert(completed.contains("Complete"), "the Logbook marks a completed set")
	_assert(completed.contains("Shallows Regular"), "the Logbook shows the active title")
	_assert(panel.find_child("TitlesLine", true, false) == null, "the long all-titles line stays gone")

	# Old journal pages that name the retired bait_rig still read clearly.
	var bream_page := _page(1)
	bream_page["best_lure"] = "bait_rig"
	bream_page["best_lure_count"] = 1
	sim.inventory.journal["bream"] = bream_page
	panel.select_species("bream")
	await process_frame
	_assert(_text_of(panel).contains("Live/cut bait"), "bait_rig aliases to the live/cut bait name")
	panel.back_to_journal()
	await process_frame

	# Angler tab: buy a perk, then confirm the reset.
	panel.show_angler()
	await process_frame
	var angler_text := _text_of(panel)
	for branch: String in ["Finesse", "Strength", "Instinct", "Trader"]:
		_assert(angler_text.contains(branch), "the Angler tab shows the %s branch" % branch)
	_assert(angler_text.contains("to spend"), "the Angler tab shows unspent points")
	var points_before := sim.angler.perk_points()
	panel.select_perk("quick_set")
	var buy := _find_button_named(panel, "PerkBuy_quick_set")
	_assert(buy != null and not buy.disabled, "Quick Set is available to buy")
	if buy != null:
		buy.pressed.emit()
		await process_frame
	_assert(sim.angler.perk_rank("quick_set") == 1, "pressing Learn learns the perk")
	_assert(sim.angler.perk_points() == points_before - 1, "a perk costs one point")
	_assert(_text_of(panel).contains("Learned") and _find_button_named(panel, "PerkBuy_quick_set") == null, "the learned perk shows its state")

	var money_before := sim.company.money
	var reset := _find_button_named(panel, "RespecButton")
	_assert(reset != null and not reset.disabled, "reset is offered once a perk is learned")
	if reset != null:
		reset.pressed.emit()
		await process_frame
	reset = _find_button_named(panel, "RespecButton")
	_assert(reset != null and reset.text == "Confirm reset $250", "reset asks for a second click")
	if reset != null:
		reset.pressed.emit()
		await process_frame
	_assert(sim.angler.spent_points() == 0 and sim.angler.perk_points() == points_before, "reset returns every point")
	_assert(is_equal_approx(sim.company.money, money_before - 250.0), "reset charges its fee")

	# Legend Seeker turns a legendary's hint into Solveig's clue.
	panel.show_journal()
	sim.angler.ranks["legend_seeker"] = 1
	panel.select_species("lantern_queen")
	await process_frame
	var legend_text := _text_of(panel)
	var queen := sim.species_db.get_by_id("lantern_queen")
	_assert(sim.angler.reveals_legends(), "the seeded Legend Seeker reveals legends")
	_assert(legend_text.contains("Solveig's clue"), "a revealed legend shows Solveig's clue")
	_assert(legend_text.contains(str(queen.get("hint", ""))), "the clue carries the legend's hint")
	sim.angler.ranks.erase("legend_seeker")
	panel.back_to_journal()
	await process_frame


func _check_net_loft(sim: HarborSim, hud: HarborHUD) -> void:
	hud.open_panel("netloft")
	await process_frame
	var panel := hud.get_panel("netloft") as NetLoftPanel
	_assert(panel != null and panel.get_title() == "Net Loft", "Net Loft opens")
	if panel == null:
		return
	for part: Array in [["gear", "Fiberglass rod"], ["lures", "Silver spoon"], ["lures", "Deep rig"], ["pots", "Bait Station"]]:
		panel.set_tab(str(part[0]))
		_assert(_text_of(panel).contains(str(part[1])), "the Net Loft shows %s" % part[1])
	panel.set_tab("gear")
	panel.select_gear("rod")
	await process_frame

	var rod_before := sim.gear.tier("rod")
	var rod := _find_button_named(panel, "GearBuy_rod")
	_assert(rod != null and not rod.disabled, "the rod tier is for sale")
	if rod != null:
		rod.pressed.emit()
		await process_frame
	_assert(sim.gear.tier("rod") == rod_before + 1, "Buying the rod raises its tier")

	panel.set_tab("lures")
	await process_frame
	var shad_before := int(sim.tackle.stock.get("shad", 0))
	var shad := _find_button_named(panel, "LureBuy_shad")
	_assert(shad != null and not shad.disabled, "a lure can be bought")
	if shad != null:
		shad.pressed.emit()
		await process_frame
	_assert(int(sim.tackle.stock.get("shad", 0)) == shad_before + 1, "buying a lure adds stock")

	panel.set_tab("pots")
	await process_frame
	_assert(not sim.layout.bait_station_unlocked, "the Bait Station starts locked")
	var build := _find_button_named(panel, "BuildBaitStation")
	_assert(build != null and not build.disabled, "the Net Loft offers the Bait Station")
	if build != null:
		build.pressed.emit()
		await process_frame
	_assert(sim.layout.bait_station_unlocked, "building the Bait Station unlocks it")

	var grade_d := CatchResult.new()
	grade_d.add_catch(sim.species_db.get_by_id("mackerel"), 0.1, true)
	var d_crates := sim.ingest_catch_result(grade_d)
	var d_id := int(d_crates[0]["id"])
	panel.refresh()
	await process_frame
	var cut_before := sim.tackle.bait_cut
	var cut := _find_button_named(panel, "CraftCut_%d" % d_id)
	_assert(cut != null, "a grade-D crate offers Cut bait")
	if cut != null:
		cut.pressed.emit()
		await process_frame
	_assert(sim.tackle.bait_cut == cut_before + 1, "cutting a crate adds cut bait")

	var live_res := CatchResult.new()
	live_res.add_hand_catch(sim.species_db.get_by_id("sardine"), {"weight_kg": 0.2, "handling": 0.1})
	var live_crates := sim.ingest_catch_result(live_res)
	var live_id := int(live_crates[0]["id"])
	panel.refresh()
	await process_frame
	var live_before := sim.tackle.bait_live
	var live := _find_button_named(panel, "CraftLive_%d" % live_id)
	_assert(live != null, "a small hand-caught crate offers Live bait")
	if live != null:
		live.pressed.emit()
		await process_frame
	_assert(sim.tackle.bait_live == live_before + 1, "live bait is crafted")

	# A live refresh keeps the reader's place; a fresh open starts at the top.
	var store_before := sim.cold_store.duplicate(true)
	for _i in 8:
		var extra := CatchResult.new()
		extra.add_catch(sim.species_db.get_by_id("mackerel"), 0.1, true)
		sim.ingest_catch_result(extra)
	panel.refresh()
	await process_frame
	await process_frame
	var scroll := panel.scroll_box
	_assert(scroll.get_child_count() > 0 and scroll.get_child(0).size.y > scroll.size.y, "a full Cold Store makes the bait list taller than the panel")
	scroll.scroll_vertical = 80
	await process_frame
	var kept := scroll.scroll_vertical
	_assert(kept > 0, "the Net Loft content scrolls")
	panel.refresh()
	await process_frame
	await process_frame
	_assert(scroll.scroll_vertical == kept, "refresh preserves the Net Loft scroll position")
	hud.close_panel()
	hud.open_panel("netloft")
	await process_frame
	await process_frame
	_assert(scroll.scroll_vertical == 0, "opening the Net Loft resets its scroll")
	sim.home.inventory.cold_store.assign(store_before)


func _check_boat_shed(sim: HarborSim, hud: HarborHUD) -> void:
	hud.open_panel("boatshed")
	await process_frame
	var panel := hud.get_panel("boatshed")
	_assert(panel != null and panel.get_title() == "Boat Shed", "Boat Shed opens")
	if panel == null:
		return
	var text := _text_of(panel)
	for part: String in ["Engine", "Hull", "Sonar", "Ice box", "Winch", "Lights"]:
		_assert(text.contains(part), "the Boat Shed shows %s" % part)
	var engine_before := sim.fleet.part_tier("engine")
	var install := _find_button_named(panel, "InstallPart_engine")
	_assert(install != null and not install.disabled, "a boat part can be installed")
	if install != null:
		install.pressed.emit()
		await process_frame
	_assert(sim.fleet.part_tier("engine") == engine_before + 1, "installing raises the part tier")


func _check_plan_trip(sim: HarborSim, hud: HarborHUD) -> void:
	hud.open_panel("trip")
	await process_frame
	var panel := hud.get_panel("trip")
	_assert(panel != null, "Plan Trip opens")
	if panel == null:
		return
	var text := _text_of(panel)
	_assert(text.contains("Skiff"), "Plan Trip shows the boat card")
	_assert(text.contains("Boat Shed"), "Plan Trip links to the Boat Shed")
	_assert(text.contains("Skipper"), "Plan Trip shows the skipper picker")
	_assert(text.contains("By hand") and panel.find_child("CrewChip_owner", true, false) != null, "Plan Trip offers the owner skipper chip")
	_assert(text.contains("Harbor Shallows") and text.contains("Set sail"), "Plan Trip lists ground rows with Set sail")
	_assert(text.contains("Grade") and text.contains("Storm"), "ground comparison table shows Grade and Storm columns")
	_assert(not text.contains(str(sim.fleet.part_lines()[0])), "Plan Trip keeps the part_lines paragraph in tooltips")
	for slot in ["engine", "hull", "sonar", "icebox", "winch", "lights"]:
		var chip := panel.find_child("PartChip_%s" % slot, true, false) as Control
		_assert(chip != null and chip.tooltip_text != "", "the %s part chip has its full tooltip" % slot)
	var sail := _find_button_named(panel, "SetSail_harbor_shallows")
	_assert(sail != null and sail.disabled, "Set sail is disabled with no crew")
	if sail != null:
		_assert(sail.tooltip_text.contains("Needs a skipper"), "the disabled Set sail explains why")
	_assert(_find_button(panel, "Hire crew") != null, "Plan Trip offers the Hire crew shortcut")
	var shed := _find_button_named(panel, "OpenBoatShed")
	_assert(shed != null, "the Boat Shed button exists")
	if shed != null:
		shed.pressed.emit()
		await process_frame
	_assert(hud.get_active_panel() == "boatshed", "Open Boat Shed switches to the Boat Shed")


func _check_market(sim: HarborSim, hud: HarborHUD) -> void:
	var hand := CatchResult.new()
	hand.add_hand_catch(sim.species_db.get_by_id("cod"), {"weight_kg": 8.0, "handling": 0.95})
	var hand_id := int(sim.ingest_catch_result(hand)[0]["id"])
	var alive := CatchResult.new()
	alive.add_hand_catch(sim.species_db.get_by_id("bream"), {"weight_kg": 1.0, "handling": 0.9, "alive": true})
	var alive_id := int(sim.ingest_catch_result(alive)[0]["id"])
	hud.open_panel("market")
	await process_frame
	var panel := hud.get_panel("market")
	_assert(panel != null, "Market opens")
	if panel == null:
		return
	var text := _text_of(panel)
	_assert(text.contains("Pella's Café"), "the market shows buyer display names")
	_assert(not text.contains("cafe "), "the market does not use buyer ids")
	_assert(text.contains("Hand-caught"), "a hand crate carries the hand-caught badge")
	_assert(text.contains("Alive"), "an alive crate carries the Alive badge")
	_assert(text.contains("hand-caught +") or text.contains("hand +"), "premium offers carry a hand tag")
	_assert(panel.find_child("CrateCard_%d" % hand_id, true, false) != null, "the hand crate has a crate card")
	_assert(panel.find_child("CrateCard_%d" % alive_id, true, false) != null, "the alive crate has a crate card")
	_assert(panel.find_child("OfferCard_%d_cafe" % hand_id, true, false) != null, "the selected crate has buyer offer cards")
	var cafe := _find_button_named(panel, "Sell_%d_cafe" % hand_id)
	_assert(cafe != null, "the hand crate has a Pella's Sell button")
	if cafe != null:
		_assert(cafe.tooltip_text.contains("Hand-caught premium: Pella's Café +15%"), "the offer explains the premium")
		_assert(cafe.tooltip_text.contains("Hand-caught haul") or cafe.tooltip_text.contains("premium"), "the offer explains why")

	# Selecting a crate changes the five offers.
	var alive_hit := _find_button_named(panel, "CrateHit_%d" % alive_id)
	_assert(alive_hit != null, "the alive crate card is selectable")
	if alive_hit != null:
		alive_hit.pressed.emit()
		await process_frame
	_assert(bool((panel.find_child("CrateCard_%d" % alive_id, true, false) as Control).get_meta("selected", false)), "selecting the alive crate marks it")
	var aquarium := _find_button_named(panel, "Sell_%d_aquarium" % alive_id)
	_assert(aquarium != null, "the alive crate has an aquarium offer")
	if aquarium != null:
		_assert(_text_of(panel).contains("alive +10%"), "the alive offer carries its premium tag")
		_assert(aquarium.tooltip_text.contains("Alive delivery"), "the alive offer explains the delivery")

	# Selling updates cash and moves the selection to a remaining crate.
	var hand_hit := _find_button_named(panel, "CrateHit_%d" % hand_id)
	if hand_hit != null:
		hand_hit.pressed.emit()
		await process_frame
	var cash_before := sim.money
	var sell_hand := _find_button_named(panel, "Sell_%d_cafe" % hand_id)
	_assert(sell_hand != null and not sell_hand.disabled, "the hand crate can be sold")
	if sell_hand != null:
		sell_hand.pressed.emit()
		await process_frame
	_assert(sim.money > cash_before, "selling a crate pays the player")
	_assert(panel.find_child("CrateCard_%d" % hand_id, true, false) == null, "the sold crate leaves the list")
	var next_card := panel.find_child("CrateCard_%d" % alive_id, true, false) as Control
	_assert(next_card != null and bool(next_card.get_meta("selected", false)), "selling selects the next crate")

	# Smoked stock keeps the buyer's own rejection reason in its tooltip.
	var smoked_id := sim.next_id()
	sim.smoked_stock.append({
		"id": smoked_id, "species_id": "cod", "species_name": "Cod", "qty": 1,
		"weight_kg": 2.0, "grade": "A", "morph": "normal", "base_price": 50,
		"cost_basis": 0.0, "hand_caught": false, "alive": false,
	})
	hud.refresh()
	await process_frame
	var smoked_hit := _find_button_named(panel, "CrateHit_%d" % smoked_id)
	_assert(smoked_hit != null, "the smoked crate is selectable")
	if smoked_hit != null:
		smoked_hit.pressed.emit()
		await process_frame
	var smoked_aq := _find_button_named(panel, "Sell_%d_aquarium" % smoked_id)
	_assert(smoked_aq != null and smoked_aq.disabled, "the aquarium rejects smoked stock")
	if smoked_aq != null:
		_assert(smoked_aq.tooltip_text.contains("does not take smoked stock"), "the rejected offer keeps the buyer reason")

	hud.open_panel("stock")
	await process_frame
	var stock := hud.get_panel("market")
	_assert(stock != null and _text_of(stock).contains("Alive"), "the cold store tab shows the Alive badge")


func _check_trip_report(sim: HarborSim, hud: HarborHUD) -> void:
	hud.close_panel()
	hud.set_speed(2)
	sim.trip_report.emit({
		"ground_name": "Harbor Shallows",
		"lines": ["Landed 3 fish (4.20 kg) from Harbor Shallows.", "Hand-caught premium: Pella's Café +15%"],
		"fish": 3,
		"weight_kg": 4.2,
		"alive": 2,
		"storm_hit": true,
	})
	await process_frame
	var modal := hud.find_child("EventModal", true, false) as Control
	_assert(modal != null and modal.visible, "the trip report modal shows")
	if modal != null:
		var text := _text_of(modal)
		_assert(text.contains("Trip report: Harbor Shallows"), "the modal title names the ground")
		_assert(text.contains("Pella's Café +15%") and not text.contains("Landed 3 fish"), "the modal keeps the news and leaves out what the tiles show")
		_assert(text.contains("Fish landed") and text.contains("3") and text.contains("4.20 kg"), "the modal shows fish and weight")
		_assert(text.contains("Alive") and text.contains("2"), "the modal shows alive fish")
		_assert(text.contains("Storm hit"), "the modal adds a missing storm line")
	_assert(hud._speed_level == 0, "opening the trip report pauses the clock")
	var cont := _find_button(modal, "Continue") if modal != null else null
	_assert(cont != null, "the trip report has one Continue button")
	if cont != null:
		cont.pressed.emit()
		await process_frame
	_assert(modal == null or not modal.visible, "Continue closes the trip report")


func _check_shortcuts(scene: Node, hud: HarborHUD) -> void:
	hud.close_panel()
	scene._unhandled_input(_key_event(KEY_P))
	await process_frame
	var panel := hud.get_panel("journal") as FishJournalPanel
	_assert(hud.get_active_panel() == "journal", "P opens the Logbook")
	_assert(panel != null and _text_of(panel).contains("XP to level"), "P lands on the Angler tab")
	hud.close_panel()
	scene._unhandled_input(_key_event(KEY_L))
	await process_frame
	_assert(hud.get_active_panel() == "netloft", "L opens the Net Loft")
	scene._unhandled_input(_key_event(KEY_ESCAPE))
	await process_frame
	_assert(hud.get_active_panel() == "", "Esc closes the drawer")
	await create_timer(0.2).timeout
	var was_night: bool = scene._is_night
	scene._unhandled_input(_key_event(KEY_N))
	await process_frame
	_assert(scene._is_night != was_night, "N still toggles day/night")


func _key_event(code: Key) -> InputEventKey:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.keycode = code
	key.pressed = true
	return key


func _check_lure_bag(sim: HarborSim, scene: Node) -> void:
	sim.tackle.stock["spoon"] = 2
	sim.tackle.stock["jig"] = 1
	sim.tackle.stock["shad"] = 0
	sim.tackle.bait_cut = 2
	sim.tackle.bait_live = 1
	sim.tackle.wear["spoon"] = 0.4
	scene._fishing_mode = "pier"
	scene._start_fishing()
	await process_frame
	await process_frame
	var fishing: Fishing3D = scene.get_node("HarborWorld/Fishing3D") as Fishing3D
	fishing.controller.tick(1.0)
	await process_frame
	var hud := fishing.hud
	_assert(hud.find_child("LureStrip", true, false) == null, "the old lure strip is gone")
	_assert(hud.find_child("LurePanel", true, false) == null, "the old bottom-left lure card is gone")
	var button := hud.find_child("LureButton", true, false) as Button
	var card := hud.find_child("LureButtonCard", true, false) as Control
	var bag := hud.find_child("LureBag", true, false) as Control
	_assert(button != null and card != null and card.visible, "the compact current-lure button shows")
	_assert(button != null and button.focus_mode == Control.FOCUS_NONE, "the lure button keeps Space as a game key")
	_assert(card != null and card.size.x >= 200.0 and card.size.y >= 42.0, "the lure button is about 220x48")
	_assert(hud._lure_name_lbl.text == "Silver spoon", "the button names the current lure")
	_assert(hud._lure_count_lbl.text == "x2", "the button shows the current stock")
	_assert(bag != null and not bag.visible, "the bag starts closed")
	if button == null or bag == null:
		return
	button.pressed.emit()
	await process_frame
	_assert(bag.visible, "clicking the lure button opens the tackle bag")
	var rows := bag.find_child("LureBagRows", true, false)
	_assert(rows != null and rows.get_child_count() == 7, "the bag has seven lure rows")
	var spoon_row := hud.find_child("LureBagRowCard_spoon", true, false) as Control
	var spoon_hit := hud.find_child("LureBagRow_spoon", true, false) as Button
	_assert(spoon_row != null and bool(spoon_row.get_meta("selected", false)), "the current lure is selected in the bag")
	_assert(spoon_hit != null and spoon_hit.focus_mode == Control.FOCUS_NONE, "bag rows keep Space as a game key")
	_assert(hud.find_child("LureBagRowCard_shad", true, false) != null and
		not bool((hud.find_child("LureBagRowCard_shad", true, false) as Control).get_meta("available", true)),
		"an empty bag row is disabled")
	var shad_hit := hud.find_child("LureBagRow_shad", true, false) as Button
	_assert(shad_hit != null and shad_hit.disabled, "an empty bag row cannot be clicked")
	_assert(hud.find_child("LureBagRowCard_shad", true, false) != null and
		str((hud.find_child("LureBagRowCard_shad", true, false) as Control).get_meta("key", "")) == "-",
		"an empty bag row has no number key")
	var bait_row := hud.find_child("LureBagRowCard_bait", true, false) as Control
	_assert(bait_row != null and str(bait_row.get_meta("count_text", "")) == "LIVE 3", "the bag summarizes LIVE bait")
	_assert(spoon_row != null and str(spoon_row.get_meta("count_text", "")) == "x2", "the bag shows lure stock")
	_assert(spoon_row != null and is_equal_approx(float(spoon_row.get_meta("wear", 0.0)), 0.4), "the bag shows lure wear")
	_assert(spoon_row != null and int(spoon_row.get_meta("pip_count", 0)) == 5, "the bag rows have five wear pips")
	_assert(bag.get_global_rect().end.x < hud.size.x * 0.5 - 160.0, "the bag clears the cast power bar")
	var updates := hud._lure_ui_updates
	await process_frame
	await process_frame
	_assert(hud._lure_ui_updates == updates, "the lure button skips unchanged frames")
	var jig_hit := _find_button_named(hud, "LureBagRow_jig")
	_assert(jig_hit != null, "the jig bag row is present")
	if jig_hit != null:
		jig_hit.pressed.emit()
		await process_frame
	_assert(fishing.controller.lure.id() == "jig", "clicking a bag row selects that lure")
	_assert(not bag.visible, "clicking a bag row closes the bag")

	fishing._unhandled_input(_key_event(KEY_TAB))
	await process_frame
	_assert(bag.visible, "Tab opens the tackle bag")
	fishing._unhandled_input(_key_event(KEY_3))
	await process_frame
	_assert(fishing.controller.lure.id() == "bait", "keys 1-7 select a lure")
	_assert(not bag.visible, "a number key closes the bag")

	button.pressed.emit()
	await process_frame
	_assert(bag.visible, "the bag reopens for the cast test")
	fishing.controller.primary_pressed()
	fishing.controller.power = 0.5
	fishing.controller.primary_released()
	await process_frame
	_assert(not bag.visible, "starting a cast closes the bag")

	fishing.controller.fish_lost.emit("early")
	_assert(is_zero_approx(hud._lure_flash), "early and late strikes do not flash the lure button")
	fishing.controller.fish_lost.emit("snap")
	_assert(hud._lure_flash > 0.0, "a snapped lure flashes the lure button")
	hud._lure_flash = 0.0
	fishing.controller.set_process(false)
	fishing.controller.state = FishingController.State.FIGHT
	await process_frame
	_assert(not card.visible, "the lure button hides during a fight")
	fishing.controller.state = FishingController.State.READ
	fishing.controller.set_process(true)
	await process_frame
	_assert(card.visible, "the lure button returns when reading again")

	fishing.controller._lure_counts = {}
	fishing.controller.bait_cut = 0
	fishing.controller.bait_live = 0
	await process_frame
	_assert(hud._lure_name_lbl.text == "Out of lures", "an empty box reads Out of lures")
	_assert(hud._lure_count_lbl.text == "Bare spoon", "an empty box names the bare spoon")


func _page(caught: int) -> Dictionary:
	return {
		"caught": caught,
		"morphs": {"normal": caught},
		"first": false,
		"best_lure": "",
		"best_lure_count": 0,
		"lures": {},
	}


func _text_of(node: Node) -> String:
	var parts: Array[String] = []
	var lbl := node as Label
	if lbl != null:
		parts.append(lbl.text)
	var btn := node as Button
	if btn != null:
		parts.append(btn.text)
	for child in node.get_children():
		var child_text := _text_of(child)
		if child_text != "":
			parts.append(child_text)
	return "\n".join(parts)


func _find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text == text and (node as Button).is_visible_in_tree():
		return node as Button
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null:
			return found
	return null


func _find_button_named(node: Node, name: String) -> Button:
	var found := node.find_child(name, true, false) as Button
	if found != null and found.is_visible_in_tree() and not found.is_queued_for_deletion():
		return found
	return null


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M10 HUD ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M10_HUD_OK: all %d checks passed" % _checks)
		quit(0)
	else:
		printerr("M10_HUD_FAILED: %d failure(s)" % _failures.size())
		for f in _failures:
			printerr(" - " + f)
		quit(1)

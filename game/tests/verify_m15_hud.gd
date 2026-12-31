extends SceneTree
## Headless M15 HUD test:
## - TownPanel Restoration tab: ending meters, threshold guide, Restore buttons, active loan, buyout button
## - FishJournalPanel Legends clues & Aquarium Trophy Wall status
## - HudModal: buyout confirm, bank loan bailout, Ending A/B/C modal with Credits/Endless/NG+.

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	var sim := HarborSim.new(1520)
	sim.company.money = 10000.0
	sim.company.reputation = 3.2
	var hud_script: GDScript = load("res://scripts/harbor_hud.gd")
	var hud: Control = hud_script.new()
	root.add_child(hud)
	hud.call("setup", sim)
	await process_frame

	# 1. TownPanel Restoration tab
	hud.call("open_panel", "town")
	var town_panel := hud.call("get_panel", "town") as TownPanel
	_assert(town_panel != null, "TownPanel exists")
	if town_panel != null:
		town_panel.set_tab("town")
		await process_frame
		_assert(town_panel.find_child("EndingMeters", true, false) != null, "EndingMeters visible in TownPanel")
		_assert(town_panel.find_child("EndingGuide", true, false) == null, "EndingGuide hidden before ending is reached")
		_assert(town_panel.find_child("BuyoutOfferBtn", true, false) == null, "No buyout button before Calder Voss made his offer")
		sim.story.mark_dialogue_seen(SimStory.OFFER_DIALOGUE)
		town_panel.refresh()
		await process_frame
		_assert(town_panel.find_child("BuyoutOfferBtn", true, false) != null, "BuyoutOfferBtn visible in TownPanel")
		town_panel.select_project("lighthouse")
		await process_frame
		var restore_lh := town_panel.find_child("RestoreBtn_lighthouse", true, false) as Button
		_assert(restore_lh != null and not restore_lh.disabled, "Lighthouse Restore button enabled with $10k")
		if restore_lh != null:
			restore_lh.pressed.emit()
			await process_frame
			_assert(sim.town.is_open("lighthouse"), "Clicking RestoreBtn_lighthouse opens Lighthouse")

		# Active loan displays cleanly
		sim.company.take_bank_loan(1500.0, 60, 0.05)
		hud.call("refresh")
		await process_frame
		_assert(town_panel.find_child("ActiveLoanStatus", true, false) != null, "ActiveLoanStatus shows when loan active")

	# 2. Buyout confirm modal
	var modal := hud.find_child("EventModal", true, false) as HudModal
	_assert(modal != null, "EventModal exists")
	if modal != null:
		sim.story.request_buyout_offer(12000.0)
		await process_frame
		_assert(modal.visible, "Buyout confirm modal opens")
		_assert(modal.find_child("BuyoutRefuseBtn", true, false) != null, "BuyoutRefuseBtn exists")
		_assert(modal.find_child("BuyoutAcceptBtn", true, false) != null, "BuyoutAcceptBtn exists")
		(modal.find_child("BuyoutRefuseBtn", true, false) as Button).pressed.emit()
		await process_frame
		_assert(not modal.visible and not sim.story.buyout_accepted, "Refusing buyout closes modal safely")

		# 3. Bank loan modal
		sim.bank_loan_offered.emit({"principal": 1500.0, "total_owed": 1575.0, "days": 60, "daily_payment": 26.25, "buyout_amount": 12000.0})
		await process_frame
		_assert(modal.visible and modal.find_child("AcceptLoanBtn", true, false) != null, "Bank loan modal shows AcceptLoanBtn")
		_assert(modal.find_child("LoanBuyoutBtn", true, false) != null, "Bank loan modal repeats Calder buyout option")

		# 4. Ending C modal shows NG+ option + Endless + Credits
		# Through the buttons, as a player gets there: loan, Calder's offer, accept.
		(modal.find_child("LoanBuyoutBtn", true, false) as Button).pressed.emit()
		await process_frame
		(modal.find_child("BuyoutAcceptBtn", true, false) as Button).pressed.emit()
		await process_frame
		_assert(sim.story.buyout_accepted, "Accepting from the loan modal takes the buyout")
		_assert(modal.visible, "Ending modal opens on buyout accept")
		_assert(modal.find_child("EndingCreditsBtn", true, false) != null, "EndingCreditsBtn exists")
		_assert(modal.find_child("EndingEndlessBtn", true, false) != null, "EndingEndlessBtn exists")
		_assert(modal.find_child("EndingNGPlusBtn", true, false) != null, "EndingNGPlusBtn exists for Ending C")
		(modal.find_child("EndingCreditsBtn", true, false) as Button).pressed.emit()
		await process_frame
		_assert((modal.find_child("CreditsPage", true, false) as Control).visible, "Credits open over the ending")
		await _test_credits(modal)
		_assert(modal.go_back() and modal.visible and (modal.find_child("EndingNGPlusBtn", true, false) as Button).is_visible_in_tree(), "and Esc leads back to its choices")

		# After ending is reached, EndingGuide IS shown in TownPanel Restoration tab
		modal.visible = false
		if town_panel != null:
			town_panel.set_tab("town")
			town_panel.refresh()
			await process_frame
			_assert(town_panel.find_child("EndingGuide", true, false) != null, "EndingGuide visible after ending is reached")

	# 5. FishJournalPanel Legends clues
	hud.call("show_journal")
	var jpanel := hud.call("get_panel", "journal") as FishJournalPanel
	if jpanel != null:
		jpanel.select_species("harbor_king")
		await process_frame
		_assert(jpanel.visible, "FishJournalPanel opens on Harbor King clue page")

	hud.queue_free()
	await process_frame
	_finish()


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M15 HUD ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M15_HUD_OK: all %d checks passed" % _checks)
		var app := root.get_node_or_null("App")
		if app != null:
			app.call("quit", 0)
		else:
			quit(0)
	else:
		printerr("M15_HUD_FAILED: %d failure(s)" % _failures.size())
		var app := root.get_node_or_null("App")
		if app != null:
			app.call("quit", 1)
		else:
			quit(1)


## The noticeboard: both makers, everything on it inside its note, and the licenses
## one step deeper.
func _test_credits(modal: HudModal) -> void:
	await process_frame
	await process_frame
	var page := modal.find_child("CreditsPage", true, false) as CreditsPage
	var texts: PackedStringArray = []
	for lbl: Label in page.find_children("*", "Label", true, false):
		texts.append(lbl.text)
	for who: String in ["hafizardd", "Andhiki", "Kenney", "Quaternius", "Nunito", "Godot Engine"]:
		_assert(who in texts, "The credits name %s" % who)
	_assert(page.size.is_equal_approx(CreditsPage.BOARD), "The noticeboard keeps its size, it is %s" % page.size)
	for note in page.find_child("CreditsNotes", true, false).get_children():
		for col in note.find_children("*", "VBoxContainer", false, false):
			_assert((col as Control).size.y <= (note as Control).size.y - 36.0 + 0.5, "Text stays on its note: %s" % str((col.get_child(0) as Control).get("text")))
	(page.find_child("LicensesBtn", true, false) as Button).pressed.emit()
	await process_frame
	var legal := page.find_child("LicenseText", true, false) as Label
	_assert(legal != null and legal.text.contains("SIL OPEN FONT LICENSE"), "The font license is there in full")
	(page.find_child("License_engine", true, false) as Button).pressed.emit()
	await process_frame
	await process_frame
	legal = page.find_child("LicenseText", true, false) as Label
	_assert(legal != null and legal.text.contains("Permission is hereby granted"), "and the engine license")
	var scroll := page.find_child("CreditsScroll", true, false) as ScrollContainer
	var key := InputEventAction.new()
	key.action = "ui_down"
	key.pressed = true
	page._input(key)
	_assert(scroll.scroll_vertical > 0, "The keyboard scrolls it")
	_assert(modal.go_back() and page.visible and (page.find_child("CreditsNotes", true, false) as Control).visible, "Esc leads from the licenses to the notes")

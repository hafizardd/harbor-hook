extends SceneTree
## Headless M9 fish journal UI verification (#37): the panel opens from the
## dock and J, the eight ground sets list, species pages show their facts,
## undiscovered pages stay hidden, completion pays once, and the first-catch
## banner appears.
## Run: godot --console --headless --path game -s res://tests/verify_m9_journal.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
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
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	var panel := hud.get_panel("journal") as FishJournalPanel
	_assert(panel != null, "HarborHUD should register the journal panel")
	if panel == null:
		scene.queue_free()
		await process_frame
		_finish()
		return
	_assert(panel.custom_minimum_size == Vector2(FishJournalPanel.BOOK_W, 0), "HudPanel.setup keeps the Logbook's book size")

	hud.open_panel("journal")
	await process_frame
	_assert(hud.get_active_panel() == "journal" and panel.is_open(), "open_panel('journal') opens the journal")

	var overview := _text_of(panel)
	for ground in sim.grounds:
		_assert(overview.contains(str(ground.get("name", ""))), "Overview lists ground '%s'" % ground.get("name", ""))

	# A discovered card shows its species name.
	sim.inventory.journal["sardine"] = _page(2)
	sim.inventory.discovered_species["sardine"] = true
	panel.refresh()
	await process_frame
	_assert(_text_of(panel).contains("Sardine"), "A discovered card shows its species name")

	# Detail page: name, best lure, Solveig's note, first-catch banner.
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
	var cod := sim.species_db.get_by_id("cod")
	_assert(detail.contains("Cod"), "Species page shows the name")
	_assert(detail.contains("Lead jig"), "Species page shows the journal's best lure")
	_assert(detail.contains(str(cod.get("flavor", ""))), "Species page shows Solveig's flavor note")
	_assert(detail.contains("New page: Cod"), "A first catch shows the NewPage banner")

	# Undiscovered page: ???, no flavor, hint.
	panel.select_species("halibut")
	await process_frame
	var unknown := _text_of(panel)
	var halibut := sim.species_db.get_by_id("halibut")
	_assert(unknown.contains("???"), "Undiscovered page keeps the name hidden")
	_assert(unknown.contains(str(halibut.get("hint", ""))), "Undiscovered page shows the hint")
	_assert(not unknown.contains(str(halibut.get("flavor", ""))), "Undiscovered page hides the flavor note")
	_assert(unknown.contains("Best lure\nCatch one to find out"), "Undiscovered page hides the best lure")

	panel.select_species("lobster")
	await process_frame
	_assert(_text_of(panel).contains("Pots only"), "Lobster's page says it needs pots")

	# Completing a set pays its reward once and the overview marks it.
	for sp in sim.species_db.catchable_species("harbor_shallows"):
		sim.inventory.journal[str(sp["id"])] = _page(1)
		sim.inventory.discovered_species[str(sp["id"])] = true
	var rewards := sim.inventory.check_ground_rewards()
	_assert(rewards.size() == 1 and str(rewards[0]["ground_id"]) == "harbor_shallows", "Finishing the shallows pays one set reward")
	_assert(sim.company.titles.has("Shallows Regular"), "The shallows reward grants its title")
	var titles_before := sim.company.titles.size()
	var again := sim.inventory.check_ground_rewards()
	_assert(again.is_empty() and sim.company.titles.size() == titles_before, "A set reward is never granted twice")
	panel.back_to_journal()
	hud.refresh()
	await process_frame
	(panel.find_child("Ground_harbor_shallows", true, false) as Button).pressed.emit()
	await process_frame
	var completed := _text_of(panel)
	_assert(completed.contains("Complete"), "Overview marks the completed set")
	_assert(completed.contains("Shallows Regular"), "Overview shows the earned title")

	# Dock button and the J key.
	var dock_btns := _find_buttons(hud, "Logbook")
	_assert(dock_btns.size() == 1, "Dock has one Logbook button")
	if not dock_btns.is_empty():
		_assert(dock_btns[0].tooltip_text.begins_with("Logbook (J)"), "Logbook dock button shows its shortcut")
	hud.close_panel()
	await process_frame
	var key := InputEventKey.new()
	key.physical_keycode = KEY_J
	key.keycode = KEY_J
	key.pressed = true
	scene._unhandled_input(key)
	_assert(hud.get_active_panel() == "journal" and panel.is_open(), "J opens the journal from the harbor")

	hud.close_panel()
	scene.queue_free()
	await process_frame
	_finish()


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


func _find_buttons(node: Node, text: String) -> Array[Button]:
	var out: Array[Button] = []
	for child in node.find_children("*", "Button", true, false):
		var btn := child as Button
		if btn != null and btn.text == text and btn.is_visible_in_tree() and not btn.is_queued_for_deletion():
			out.append(btn)
	return out


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M9 JOURNAL ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M9_JOURNAL_OK: all %d checks passed" % _checks)
		quit(0)
	else:
		printerr("M9_JOURNAL_FAILED: %d failure(s)" % _failures.size())
		quit(1)

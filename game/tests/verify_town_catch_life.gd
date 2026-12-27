extends SceneTree
## Issue #217: Record and legendary catches tied visibly into Lyngvik town life.
## Verifies SimTown highlight/reaction helpers, RecordBoard 3D sign + hitbox wiring,
## Logbook species jump on click, TownPanel reaction rendering, and clean save/load.
## Run: godot --headless --path game -s res://tests/verify_town_catch_life.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0
var _prev_lang: String = ""


func _initialize() -> void:
	call_deferred("_run_checks")


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("TOWN CATCH LIFE ASSERT FAILED: " + msg)


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _run_checks() -> void:
	var settings := root.get_node_or_null("Settings")
	if settings != null:
		_prev_lang = str(settings.call("get_value", "ui/language"))
		settings.call("set_value", "ui/language", "en", false)
	SaveGame.save_dir = "user://verify_town_catch_life_saves"
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	_assert(packed != null, "harbor_spike.tscn loads")
	if packed == null:
		_finish()
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(4)

	var sim: HarborSim = scene.sim
	var world := scene.get_node_or_null("HarborWorld") as Node3D
	var diorama := world.get_node_or_null("HarborDiorama") as HarborDiorama
	var hud := scene.get_node_or_null("HUD/HarborHUD") as HarborHUD
	_assert(sim != null and diorama != null and hud != null, "scene exposes sim, HarborDiorama and HarborHUD")
	if sim == null or diorama == null or hud == null:
		scene.queue_free()
		await _frames(2)
		_finish()
		return

	hud.set_speed(0)

	# --- 1. Empty state ---
	_assert(sim.town.get_catch_highlight().is_empty(), "highlight empty before first catch")
	_assert(sim.town.get_npc_catch_reaction("pella") == "", "Pella quiet before any catch or special")
	_assert(sim.town.get_npc_catch_reaction("gunnar") == "", "Gunnar quiet before any catch")
	_assert(sim.town.get_npc_catch_reaction("unknown_npc") == "", "unknown NPC returns empty reaction")

	var board := diorama.get_record_board()
	_assert(board != null, "RecordBoard instantiated in HarborDiorama")
	var hb := diorama.get_hitbox(RecordBoard.HITBOX_NAME)
	_assert(hb != null, "RecordBoardHitbox registered in HarborDiorama")
	if hb != null:
		_assert(str(hb.get_meta("diorama_action", "")) == "record_board", "hitbox action is record_board")
	if board != null:
		var empty_txt := board.get_display_text()
		_assert(empty_txt.contains("Pier Records") and empty_txt.contains("Cast a line!"),
			"empty board prompts player to cast a line (got: %s)" % empty_txt.replace("\n", " / "))

	# Clicking record board before first catch opens the Logbook index cleanly.
	hud.open_panel("record_board")
	await _frames(2)
	_assert(hud.get_active_panel() == "journal", "record_board opens journal when empty")
	var journal := hud.get_panel("journal") as FishJournalPanel
	_assert(journal != null and journal._selected == "", "empty record_board opens journal index")
	hud.close_panel()
	await _frames(2)

	# --- 2. Normal catch & heaviest record ---
	var cod_res := CatchResult.new()
	cod_res.location = "pier"
	cod_res.season = "spring"
	cod_res.catches.append({
		"species_id": "cod",
		"species_name": "Cod",
		"weight_kg": 4.5,
		"length_cm": 72.0,
		"grade": "A",
		"base_price": 24,
		"xp": 15,
		"hand_caught": true,
		"morph": "normal",
		"lure_id": "jig",
	})
	sim.home.inventory.ingest_catch_result(cod_res)
	await _frames(3)

	var hl := sim.town.get_catch_highlight()
	_assert(str(hl.get("species_id", "")) == "cod", "highlight picks caught cod")
	_assert(is_equal_approx(float(hl.get("weight_kg", 0.0)), 4.5), "highlight keeps 4.5 kg weight")
	_assert(not bool(hl.get("is_legendary", true)), "cod highlight is not legendary")
	if board != null:
		var cod_txt := board.get_display_text()
		_assert(cod_txt.contains("Cod") and cod_txt.contains("4.50 kg"),
			"RecordBoard updates sign on catch_landed (got: %s)" % cod_txt.replace("\n", " / "))

	# Clicking record_board now opens the Logbook straight to cod.
	hud.open_panel("record_board")
	await _frames(2)
	_assert(hud.get_active_panel() == "journal", "record_board opens journal")
	_assert(journal != null and journal._selected == "cod", "record_board jumps to highlighted species 'cod'")
	hud.close_panel()
	await _frames(2)

	# Rare morph + favorite fish reactions.
	var mac_res := CatchResult.new()
	mac_res.location = "pier"
	mac_res.season = "spring"
	mac_res.catches.append({
		"species_id": "mackerel",
		"species_name": "Mackerel",
		"weight_kg": 1.2,
		"length_cm": 40.0,
		"grade": "A",
		"base_price": 18,
		"xp": 12,
		"hand_caught": true,
		"morph": "golden",
		"lure_id": "spoon",
	})
	sim.home.inventory.ingest_catch_result(mac_res)
	await _frames(2)

	# Heavier cod remains the pier record highlight.
	_assert(str(sim.town.get_catch_highlight().get("species_id", "")) == "cod", "heaviest record stays highlighted")
	var pella_fav := sim.town.get_npc_catch_reaction("pella")
	_assert(pella_fav.contains("Mackerel"), "Pella reacts to favorite mackerel record (got: %s)" % pella_fav)
	var noor_morph := sim.town.get_npc_catch_reaction("noor_haddad")
	_assert(noor_morph.contains("Golden Mackerel"), "Dr. Noor logs golden morph (got: %s)" % noor_morph)
	var gunnar_rec := sim.town.get_npc_catch_reaction("gunnar")
	_assert(gunnar_rec.contains("Cod"), "Gunnar reacts to favorite cod record (got: %s)" % gunnar_rec)

	# Dish of the week only applies while Pella's Café is open.
	sim.kitchen.special = "grilled_mackerel"
	var pella_closed := sim.town.get_npc_catch_reaction("pella")
	_assert(not pella_closed.contains("Grilled Mackerel"),
		"Pella ignores dish of the week while café is closed (got: %s)" % pella_closed)
	sim.town.set_project_open("pella_cafe", true)
	var pella_dish := sim.town.get_npc_catch_reaction("pella")
	_assert(pella_dish.contains("Grilled Mackerel"), "Pella highlights dish of the week once café is open (got: %s)" % pella_dish)

	# Town panel renders catch reaction line without breaking node names.
	hud.open_panel("town")
	await _frames(2)
	var town_panel := hud.get_panel("town") as TownPanel
	_assert(town_panel != null, "TownPanel exists")
	if town_panel != null:
		town_panel.set_tab("npcs")
		await _frames(2)
		_assert(town_panel.find_child("NpcCard_pella", true, false) != null, "NpcCard_pella kept")
		_assert(town_panel.find_child("TalkBtn_pella", true, false) != null, "TalkBtn_pella kept")
		_assert(town_panel.find_child("GiftBtn_pella", true, false) != null, "GiftBtn_pella kept")
		_assert(town_panel.find_child("NpcCatchReaction_pella", true, false) != null, "Pella reaction row rendered")
		town_panel.select_npc("noor_haddad")
		await _frames(2)
		_assert(town_panel.find_child("NpcCatchReaction_noor_haddad", true, false) != null, "Noor reaction row rendered")
	hud.close_panel()
	await _frames(2)

	# --- 3. Legendary catch overrides normal record ---
	sim.aquarium.mount_trophy({
		"species_id": "old_copperjaw",
		"species_name": "Old Copperjaw",
		"weight_kg": 18.4,
		"length_cm": 122.0,
		"morph": "normal",
	})
	diorama.sync_all()
	await _frames(2)

	var leg_hl := sim.town.get_catch_highlight()
	_assert(str(leg_hl.get("species_id", "")) == "old_copperjaw", "legendary overrides heavier/earlier normal record")
	_assert(bool(leg_hl.get("is_legendary", false)), "legendary flag set")
	if board != null:
		var leg_txt := board.get_display_text()
		_assert(leg_txt.contains("Legend Catch") and leg_txt.contains("Old Copperjaw"),
			"RecordBoard shows Legend Catch header (got: %s)" % leg_txt.replace("\n", " / "))
		var crest := board.get_node_or_null("LegendCrest") as Node3D
		_assert(crest != null and crest.visible, "LegendCrest visible for legendary")
	for nid: String in ["pella", "gunnar", "old_ebbe", "noor_haddad", "mayor_moen", "juno_park", "mara_quinn", "captain_hal", "calder_voss"]:
		var line := sim.town.get_npc_catch_reaction(nid)
		_assert(line != "" and line.contains("Old Copperjaw"), "%s reacts to legendary catch (got: %s)" % [nid, line])

	# Clicking record board opens legend page.
	hud.open_panel("record_board")
	await _frames(2)
	_assert(journal != null and journal._selected == "old_copperjaw", "record_board jumps to legendary species page")
	hud.close_panel()
	await _frames(2)

	# --- 4. Save / load round-trip integrity ---
	var saved_ok := sim.save_slot("slot_1")
	_assert(saved_ok, "save_slot succeeds")
	var fresh := HarborSim.new(1234)
	var loaded_ok := fresh.load_slot("slot_1")
	_assert(loaded_ok, "load_slot succeeds")
	var fresh_hl := fresh.town.get_catch_highlight()
	_assert(str(fresh_hl.get("species_id", "")) == "old_copperjaw", "highlight survives save/load round-trip")
	_assert(bool(fresh_hl.get("is_legendary", false)), "legendary highlight flag survives round-trip")
	_assert(fresh.town.get_npc_catch_reaction("pella").contains("Old Copperjaw"),
		"Pella legendary reaction survives round-trip")

	scene.queue_free()
	await _frames(3)
	_finish()


func _finish() -> void:
	var settings := root.get_node_or_null("Settings")
	if settings != null:
		settings.call("set_value", "ui/language", _prev_lang, false)
	if _failures.is_empty():
		print("TOWN_CATCH_LIFE_OK: all %d checks passed" % _checks)
		root.get_node("App").call("quit", 0)
	else:
		printerr("TOWN_CATCH_LIFE_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		for f in _failures:
			printerr(" - " + f)
		root.get_node("App").call("quit", 1)

extends SceneTree
## Captures Market & Cold Store screenshots for issue #227 / #228 visual review and playtest packet.
## Run hidden:
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_market_redesign.gd <out_dir> <w> <h> [mode]
## Modes:
##   basic    -> market_<w>x<h>.png and cold_store_<w>x<h>.png (exact capture_panels.gd harbor state)
##   extended -> basic + market_14crates_id_<w>x<h>.png + market_colorblind_<w>x<h>.png

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "C:/tmp/issue228_playtest/out"
	var w := int(args[1]) if args.size() > 1 else 1280
	var h := int(args[2]) if args.size() > 2 else 720
	var mode := args[3] if args.size() > 3 else "basic"
	root.size = Vector2i(w, h)
	DirAccess.make_dir_recursive_absolute(out)
	SaveGame.save_dir = "user://capture_market_saves"

	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)

	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	sim.unlocks.open_all()
	sim.company.money = 2400.0
	sim.company.reputation = 1.8
	hud.get_dialogue_box().finish()
	for id: String in ["mira_solis", "nadia_voss"]:
		sim.hire_staff(id)
	var haul := CatchResult.new()
	for spec: Array in [["mackerel", 1.1], ["sardine", 0.4], ["cod", 3.2], ["herring", 0.6], ["cod", 2.8]]:
		haul.add_hand_catch(sim.species_db.get_by_id(spec[0]), {"weight_kg": spec[1], "handling": 0.9})
	sim.ingest_catch_result(haul)
	await _frames(4)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	await _frames(4)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.get_modal().visible = false
	var toast := hud.find_child("Toast", true, false) as Control
	if toast != null:
		toast.visible = false

	# 1. Market tab
	hud.open_panel("market")
	var panel := hud.get_panel("market") as MarketPanel
	panel.set_tab("market")
	await _frames(14)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.get_modal().visible = false
	if toast != null:
		toast.visible = false
	await _frames(2)
	var m_path := out.path_join("market_%dx%d.png" % [w, h])
	root.get_texture().get_image().save_png(m_path)
	print("SAVED: %s (%dx%d)" % [m_path, root.get_texture().get_image().get_width(), root.get_texture().get_image().get_height()])

	# 2. Cold Store tab
	panel.set_tab("stock")
	await _frames(10)
	hud.get_modal().visible = false
	await _frames(2)
	var cs_path := out.path_join("cold_store_%dx%d.png" % [w, h])
	root.get_texture().get_image().save_png(cs_path)
	print("SAVED: %s" % cs_path)

	if mode == "extended":
		# 3. Colorblind mode with 1-day warning + alive crate
		var settings := root.get_node_or_null("Settings")
		if settings != null:
			settings.call("set_value", "assists/colorblind_cues", true)
		if not sim.cold_store.is_empty():
			(sim.cold_store[0] as Dictionary)["days_until_spoil"] = 1
			(sim.cold_store[0] as Dictionary)["alive"] = true
		panel.set_tab("market")
		panel.refresh()
		await _frames(10)
		var cb_path := out.path_join("market_colorblind_%dx%d.png" % [w, h])
		root.get_texture().get_image().save_png(cb_path)
		print("SAVED: %s" % cb_path)
		if settings != null:
			settings.call("set_value", "assists/colorblind_cues", false)

		# 4. Late-game Indonesian: 14 crates, prices > $10,000 total, 1-day warning crate
		TranslationServer.set_locale("id")
		sim.cold_store.clear()
		sim.smoked_stock.clear()
		var late_specs := [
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
		for spec: Array in late_specs:
			var sp_id: String = str(spec[0])
			var sp: Dictionary = sim.species_db.get_by_id(sp_id)
			var sp_name: String = str(sp.get("name", sp_id.capitalize())) if not sp.is_empty() else sp_id.capitalize()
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
		panel.set_tab("market")
		panel.refresh()
		await _frames(10)
		var id_path := out.path_join("market_14crates_id_%dx%d.png" % [w, h])
		root.get_texture().get_image().save_png(id_path)
		print("SAVED: %s" % id_path)
		TranslationServer.set_locale("en")

	print("MARKET_CAPTURE_OK")
	scene.queue_free()
	await _frames(3)
	root.get_node("App").call("quit", 0)


func _frames(n: int) -> void:
	for i in n:
		await process_frame

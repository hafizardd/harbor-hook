extends SceneTree
## Captures M12 visual review screenshots at 1280x720 with a real renderer.
## Run: godot --path game --rendering-driver opengl3 -s res://tools/capture_m12.gd -- <out_dir>

var _out_dir: String = ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out_dir = args[0] if not args.is_empty() else "user://m12_shots"
	if not DirAccess.dir_exists_absolute(_out_dir):
		DirAccess.make_dir_recursive_absolute(_out_dir)
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	var scene := packed.instantiate()
	root.add_child(scene)
	scene.pause_freezes_world = false # film the crew at work on a stopped clock
	await _wait_frames(8)

	var sim: HarborSim = scene.sim
	sim.unlocks.open_all()
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.company.money = 9500.0
	sim.company.reputation = 2.6
	sim.company.know_how = 16
	sim.debug_set_tier(3)
	sim.town.set_project_open("lighthouse", true)
	sim.town.set_project_open("boat_club", true)
	sim.build_on_plot("e", "training_shed")
	sim.build_on_plot("f", "crew_mess")
	var b2 := str((sim.fleet.buy_boat("cutter", "Fjord Wren")["boat"] as Dictionary)["id"])
	var b3 := str((sim.fleet.buy_boat("skiff", "Skarra Star")["boat"] as Dictionary)["id"])
	sim.fleet.boats[0]["condition"] = 68.0
	sim.hire_staff("mira_solis")
	sim.hire_staff("nadia_voss")
	sim.hire_staff("tomas_reed")
	sim.hire_staff("owen_hale")
	sim.hire_staff("henrik_dahl")
	sim.hire_staff("freja_holm")
	sim.crew.grant_xp(["mira_solis"], 280, "demo")
	sim.crew.assign_to_room("henrik_dahl", "boat_shed")
	sim.crew.assign_to_room("freja_holm", "crew_mess")
	sim.crew.reveal_all_traits(["tomas_reed", "owen_hale"])
	sim.crew.refresh_hiring_pool(1)

	# Dismiss the level-up modal for the clean panel screenshots (still keep pending perk badge visible!).
	var modal := hud.find_child("EventModal", true, false) as Control
	await _wait_frames(3)
	if modal != null:
		modal.visible = false
	hud._pending_crew_perks.clear()
	hud._toast_timer = 0.0
	if hud._toast_panel != null:
		hud._toast_panel.visible = false

	# Put 2 boats at sea and 1 moored so diorama + sea chart show live fleet!
	var r1 := sim.plan_trip("outer_shelf", "", "mira_solis", {}, ["tomas_reed", "owen_hale"], b2)
	var r2 := sim.plan_trip("harbor_shallows", "", "nadia_voss", {}, [], b3)
	if not bool(r1.get("ok", false)):
		push_warning("capture r1: %s" % str(r1.get("reason", "")))
	if not bool(r2.get("ok", false)):
		push_warning("capture r2: %s" % str(r2.get("reason", "")))
	for i in range(sim.fleet.trips.size()):
		sim.fleet.trips[i]["phase"] = "at_sea"
		sim.fleet.trips[i]["days_remaining"] = maxi(1, 2 - i)
	sim.inventory.record_journal({"species_id": "sardine", "morph": "normal"})
	sim.inventory.record_journal({"species_id": "herring", "morph": "normal"})
	sim.inventory.record_journal({"species_id": "mackerel", "morph": "normal"})
	hud.refresh()
	await _wait_frames(12)

	# 1. Sea Chart overlay (select Fjord Wren trip card so crew portraits show!)
	hud.open_sea_chart()
	hud._sea_chart._on_boat_clicked(b2)
	await _wait_frames(20)
	await _save("m12_sea_chart.png")
	hud.close_sea_chart()

	# 2. Crew 2.0 Roster tab
	hud.open_panel("staff")
	await _wait_frames(20)
	await _save("m12_crew_roster.png")

	# 3. Crew 2.0 Hiring Board tab
	(hud.get_panel("staff") as CrewPanel).set_tab("hire")
	await _wait_frames(10)
	await _save("m12_crew_hiring.png")
	hud.close_panel()

	# 4. Plan Trip with fleet selector & pair chemistry
	hud.open_panel("trip")
	await _wait_frames(20)
	await _save("m12_plan_trip.png")
	hud.close_panel()

	# 5. Boat Shed (parts + fleet + buy hulls)
	hud.open_panel("boatshed")
	await _wait_frames(15)
	await _save("m12_boat_shed.png")
	hud.close_panel()

	# 6. Unified Market & Cold Store tabs (seed a couple crates so fish sprites show!)
	var hand := CatchResult.new()
	hand.add_hand_catch(sim.species_db.get_by_id("cod"), {"weight_kg": 4.2, "handling": 0.92})
	hand.add_hand_catch(sim.species_db.get_by_id("mackerel"), {"weight_kg": 1.1, "handling": 0.88, "alive": true})
	sim.ingest_catch_result(hand)
	hud.open_panel("market")
	await _wait_frames(15)
	await _save("m12_market.png")
	(hud.get_panel("market") as MarketPanel).set_tab("stock")
	await _wait_frames(10)
	await _save("m12_cold_store.png")
	hud.close_panel()

	# 7. Net Loft at 452px width
	hud.open_panel("netloft")
	await _wait_frames(12)
	await _save("m12_net_loft.png")
	hud.close_panel()

	# 8. Diorama with 3 boats & contextual right rail
	await _wait_frames(15)
	await _save("m12_diorama_fleet.png")

	scene.queue_free()
	await _wait_frames(3)
	print("M12_CAPTURE_OK -> %s" % _out_dir)
	root.get_node("App").call("quit", 0)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _save(filename: String) -> void:
	var path := _out_dir.path_join(filename)
	var err := root.get_texture().get_image().save_png(path)
	if err != OK:
		push_error("Failed to save %s (%d)" % [path, err])
	else:
		print("SAVED: %s" % path)

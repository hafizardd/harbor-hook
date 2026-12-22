extends SceneTree
## Dev-only: renders the M10 HUD screens from a seeded mid-game save.
## Usage: godot --path game --rendering-driver opengl3 -s res://tools/capture_m10.gd -- <out_dir> [WxH]

var _out_dir := "user://"
var _res := "1280x720"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out_dir = args[0] if args.size() > 0 else "user://"
	_res = args[1] if args.size() > 1 else "1280x720"
	var parts := _res.split("x")
	root.size = Vector2i(int(parts[0]), int(parts[1])) if parts.size() == 2 else Vector2i(1280, 720)
	if not DirAccess.dir_exists_absolute(_out_dir):
		DirAccess.make_dir_recursive_absolute(_out_dir)

	var scene: Node = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for _i in range(6):
		await process_frame
	scene._time_of_day.running = false
	scene._time_of_day.set_time(0.32)

	var sim: HarborSim = scene.sim
	sim.unlocks.open_all()
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	_seed(sim)
	hud.refresh()
	await _frames(4)
	hud._toast_timer = 0.0
	hud._toast_panel.visible = false
	await _frames(1)
	_save("hud_overview")

	hud.open_panel("journal")
	await _frames(12)
	_save("hud_drawer_journal")

	var panel := hud.get_panel("journal") as FishJournalPanel
	panel.show_angler()
	await _frames(10)
	_save("drawer_angler")
	var angler_scroll := panel.scroll_box
	angler_scroll.scroll_vertical = 10000
	await _frames(4)
	_save("drawer_angler_lower")
	angler_scroll.scroll_vertical = 0
	panel.show_journal()
	await _frames(2)
	panel.scroll_box.scroll_vertical = 0
	panel.select_species("cod")
	await _frames(10)
	_save("drawer_journal_species")

	hud.open_panel("netloft")
	await _frames(10)
	_save("drawer_netloft")
	var net_panel := hud.get_panel("netloft")
	if net_panel != null:
		net_panel.scroll_box.scroll_vertical = 10000
		await _frames(4)
		_save("drawer_netloft_bait")

	hud.open_panel("boatshed")
	await _frames(10)
	_save("drawer_boatshed")

	hud.open_panel("trip")
	await _frames(10)
	_save("drawer_plan_trip")
	var trip_panel := hud.get_panel("trip")
	if trip_panel != null:
		trip_panel.scroll_box.scroll_vertical = 10000
		await _frames(4)
		_save("drawer_plan_trip_grounds")

	hud.open_panel("market")
	await _frames(10)
	_save("drawer_market")
	var market_panel := hud.get_panel("market")
	if market_panel != null:
		market_panel.scroll_box.scroll_vertical = 10000
		await _frames(4)
		_save("drawer_market_lower")

	hud.open_panel("stock")
	await _frames(10)
	_save("stock")

	hud.open_panel("build")
	await _frames(10)
	_save("build")

	hud.close_panel()
	hud._modal.show_trip_report({
		"ground_name": "Harbor Shallows",
		"lines": [
			"Landed 4 fish (8.60 kg) from Harbor Shallows.",
			"Hand-caught premium: Pella's Café +15%",
		],
		"fish": 4,
		"weight_kg": 8.6,
		"alive": 2,
		"storm_hit": true,
	})
	await _frames(8)
	_save("trip_report")
	hud._modal.visible = false

	scene._fishing_mode = "pier"
	scene._start_fishing()
	await _frames(4)
	scene._fishing.controller.tick(1.0)
	scene._harbor_hud.visible = false
	await _frames(8)
	_save("fishing_lure_bag_closed")
	scene._fishing.hud.toggle_lure_bag()
	await _frames(6)
	_save("fishing_lure_bag_open")
	scene._fishing.hud.close_lure_bag()
	scene._fishing.controller.primary_pressed()
	await _frames(2)
	_save("fishing_charging")

	var app := root.get_node_or_null("App")
	if app != null and app.has_method("quit"):
		app.call("quit")
	else:
		quit()


func _seed(sim: HarborSim) -> void:
	sim.company.money = 4800.0
	sim.company.reputation = 1.8
	sim.company.know_how = 24
	sim.company.owner_xp = 340
	var pages := {
		"sardine": _page(6, {"normal": 4, "dusk": 1, "golden": 1}, true, "spoon", 4),
		"herring": _page(3, {"normal": 3}, false, "bait", 2),
		"flounder": _page(2, {"normal": 1, "spotted": 1}, false, "bait", 1),
		"garfish": _page(2, {"normal": 1, "spotted": 1}, false, "shad", 1),
		"sea_trout": _page(1, {"golden": 1}, false, "spoon", 1),
		"mackerel": _page(4, {"normal": 2, "golden": 1}, true, "spoon", 3),
		"bream": _page(2, {"normal": 2}, false, "shad", 2),
		"wrasse": _page(1, {"normal": 1}, false, "bait", 1),
		"cod": _page(3, {"normal": 2, "golden": 1}, true, "jig", 2),
		"pollock": _page(1, {"normal": 1}, false, "jig", 1),
	}
	sim.inventory.journal = pages
	sim.inventory.discovered_species = {}
	for raw_id in pages.keys():
		sim.inventory.discovered_species[str(raw_id)] = true
	sim.inventory.species_records = {
		"cod": {"weight_kg": 8.42, "length_cm": 79.4},
		"sea_trout": {"weight_kg": 3.42, "length_cm": 58.2},
		"mackerel": {"weight_kg": 1.12, "length_cm": 37.0},
	}
	sim.inventory.check_ground_rewards()

	sim.gear.tiers = {"rod": 2, "reel": 2, "line": 2}
	sim.fleet.parts = {"engine": 2, "hull": 2, "sonar": 1, "icebox": 2, "winch": 1, "lights": 2}
	sim.tackle.stock = {"spoon": 3, "jig": 2, "shad": 1, "popper": 1}
	sim.tackle.wear = {"spoon": 0.45, "jig": 0.2, "shad": 0.0, "popper": 0.0}
	sim.tackle.bait_cut = 4
	sim.tackle.bait_live = 2
	sim.layout.bait_station_unlocked = true
	sim.angler.buy_perk("quick_set")

	var hand := CatchResult.new()
	hand.add_hand_catch(sim.species_db.get_by_id("cod"), {"weight_kg": 6.4, "handling": 0.95})
	sim.ingest_catch_result(hand)
	var net := CatchResult.new()
	net.add_catch(sim.species_db.get_by_id("bream"), 0.9, false)
	sim.ingest_catch_result(net)
	var d := CatchResult.new()
	d.add_catch(sim.species_db.get_by_id("mackerel"), 0.1, true)
	sim.ingest_catch_result(d)
	var alive := CatchResult.new()
	alive.add_hand_catch(sim.species_db.get_by_id("cod"), {"weight_kg": 2.0, "handling": 0.9, "alive": true})
	sim.ingest_catch_result(alive)
	var eight_titles: Array[String] = [
		"Shallows Regular", "Shelf Hand", "Reef Runner", "Kelp Guide",
		"Deep Diver", "Night Owl", "Net Whisperer", "Harbor Legend",
	]
	sim.company.titles = eight_titles


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _save(shot: String) -> void:
	root.get_texture().get_image().save_png("%s/%s_%s.png" % [_out_dir, shot, _res])
	print("saved ", shot)


func _page(caught: int, morphs: Dictionary, first: bool, best_lure: String, best_count: int) -> Dictionary:
	var lures := {}
	if best_lure != "":
		lures[best_lure] = best_count
	return {
		"caught": caught,
		"morphs": morphs,
		"first": first,
		"best_lure": best_lure,
		"best_lure_count": best_count,
		"lures": lures,
	}

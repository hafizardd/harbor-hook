extends SceneTree
## Dev-only: renders the fish journal overview, a caught species page and an
## undiscovered (silhouette) page. Saves PNGs to the given temp folder.
## Usage: godot --path game --rendering-driver opengl3 -s res://tools/capture_journal.gd -- <out_dir> [WxH]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://"
	var res_str: String = args[1] if args.size() > 1 else "1280x720"
	var parts := res_str.split("x")
	root.size = Vector2i(int(parts[0]), int(parts[1])) if parts.size() == 2 else Vector2i(1280, 720)
	if not DirAccess.dir_exists_absolute(out_dir):
		DirAccess.make_dir_recursive_absolute(out_dir)

	var scene: Node = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for _i in range(5):
		await process_frame
	scene._time_of_day.running = false
	scene._time_of_day.set_time(0.32)

	var sim: HarborSim = scene.sim
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	_seed(sim)
	hud.open_panel("journal")
	for _i in range(20):
		await process_frame
	_save(out_dir, "journal_overview_%s" % res_str)

	var panel := hud.get_panel("journal") as FishJournalPanel
	panel.select_species("cod")
	for _i in range(30):
		await process_frame
	_save(out_dir, "journal_detail_%s" % res_str)

	panel.select_species("halibut")
	for _i in range(10):
		await process_frame
	_save(out_dir, "journal_silhouette_%s" % res_str)

	panel.back_to_journal()
	(panel.find_child("Ground_all", true, false) as Button).pressed.emit()
	for _i in range(20):
		await process_frame
	_save(out_dir, "journal_all_%s" % res_str)
	panel.select_species("harbor_king")
	hud.show_completion_banner("Quest Complete: Three for the Pan", "+$40, +2 KH")
	for _i in range(20):
		await process_frame
	_save(out_dir, "journal_legend_%s" % res_str)
	sim.company.owner_xp = 900
	hud.refresh()
	panel.show_angler()
	for _i in range(20):
		await process_frame
	_save(out_dir, "journal_angler_%s" % res_str)

	var app := root.get_node_or_null("App")
	if app != null and app.has_method("quit"):
		app.call("quit")
	else:
		quit()


## A readable mix for screenshots: a complete harbor set with its reward paid,
## several half-filled sets, a golden cod with a record (first catch) and a
## locked ground's card.
func _seed(sim: HarborSim) -> void:
	var pages := {
		"sardine": _page(4, {"normal": 3, "dusk": 1}, true, "spoon", 3),
		"herring": _page(2, {"normal": 2}, false, "bait", 2),
		"flounder": _page(1, {"normal": 1}, false, "bait", 1),
		"garfish": _page(2, {"normal": 1, "spotted": 1}, false, "shad", 1),
		"sea_trout": _page(1, {"golden": 1}, false, "spoon", 1),
		"mackerel": _page(3, {"normal": 2, "golden": 1}, true, "spoon", 3),
		"bream": _page(2, {"normal": 2}, false, "shad", 2),
		"wrasse": _page(1, {"normal": 1}, false, "bait", 1),
		"cod": _page(2, {"normal": 1, "golden": 1}, true, "jig", 1),
	}
	sim.inventory.journal = pages
	sim.inventory.discovered_species = {}
	for raw_id in pages.keys():
		sim.inventory.discovered_species[str(raw_id)] = true
	sim.inventory.species_records = {
		"cod": {"weight_kg": 4.82, "length_cm": 61.4},
		"sea_trout": {"weight_kg": 3.42, "length_cm": 58.2},
	}
	sim.inventory.check_ground_rewards()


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


func _save(out_dir: String, shot: String) -> void:
	root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, shot])
	print("saved ", shot)

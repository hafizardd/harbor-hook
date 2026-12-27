extends SceneTree
## Captures Plan Trip screenshots for issue #232 visual review.
## Run hidden:
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_plan_trip_redesign.gd <out_dir> <w> <h> [mode]
## Modes:
##   early    -> plan_trip_<w>x<h>.png (and plan_trip_id_<w>x<h>.png when 1280x720)
##   lategame -> plan_trip_lategame_<w>x<h>.png (4 boats, full trawler crew, all 6 unlocked spots)
##   all      -> both early (EN + ID) and lategame

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "C:/tmp/ui_shots_232"
	var w := int(args[1]) if args.size() > 1 else 1280
	var h := int(args[2]) if args.size() > 2 else 720
	var mode := args[3] if args.size() > 3 else "all"
	root.size = Vector2i(w, h)
	DirAccess.make_dir_recursive_absolute(out)
	SaveGame.save_dir = "user://capture_plan_trip_saves"

	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)

	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	sim.company.money = 2230.0
	sim.company.reputation = 1.9
	sim.company.know_how = 19
	for id: String in ["mira_solis", "nadia_voss"]:
		sim.hire_staff(id)
	await _frames(4)
	_quiet_overlays(hud)

	hud.open_panel("trip")
	var tp := hud.get_panel("trip") as PlanTripPanel
	tp.select_ground("outer_shelf")
	await _frames(14)
	_quiet_overlays(hud)
	await _frames(2)

	if mode == "early" or mode == "all":
		var en_path := out.path_join("plan_trip_%dx%d.png" % [w, h])
		root.get_texture().get_image().save_png(en_path)
		print("SAVED: %s" % en_path)

		if w == 1280:
			TranslationServer.set_locale("id")
			tp.refresh()
			await _frames(8)
			_quiet_overlays(hud)
			var id_path := out.path_join("plan_trip_id_%dx%d.png" % [w, h])
			root.get_texture().get_image().save_png(id_path)
			print("SAVED: %s" % id_path)
			TranslationServer.set_locale("en")
			tp.refresh()
			await _frames(4)

	if mode == "lategame" or mode == "all":
		sim.unlocks.open_all()
		sim.company.money = 24500.0
		sim.company.know_how = 65
		sim.debug_set_tier(4)
		for gid: String in ["harbor_shallows", "outer_shelf", "kelp_trench", "seal_rocks", "northern_banks", "the_deep"]:
			sim.fleet.unlock_ground(gid)
		for slot: String in SimFleet.PART_SLOTS:
			while sim.fleet.part_tier(slot) < sim.fleet.max_part_tier(slot):
				sim.fleet.install_part(slot)
		for hull_id: String in ["cutter", "longliner", "trawler"]:
			if sim.fleet.boats.size() < 4:
				sim.fleet.buy_boat(hull_id)
		var extra_hands := [
			["dh_l1", "Astrid Holm", "character-female-a"],
			["dh_l2", "Bjorn Eide", "character-male-b"],
			["dh_l3", "Kari Lund", "character-female-d"],
			["dh_l4", "Soren Vik", "character-male-d"],
		]
		for spec: Array in extra_hands:
			sim.crew.hired_staff.append({
				"id": str(spec[0]), "name": str(spec[1]), "role": "deckhand",
				"model": str(spec[2]), "skill": 0.80, "level": 4, "xp": 420,
				"traits": [], "perks": {}, "fatigue": 8.0, "morale": 92.0,
				"daily_wage": 9.0, "assignment": "",
			})
		tp.refresh()
		await _frames(4)
		# Select the Trawler so full trawler crew (4 deckhands) is shown
		var trawler_id := ""
		for b in sim.fleet.boats:
			if str(b.get("hull", "")) == "trawler":
				trawler_id = str(b["id"])
				break
		if trawler_id != "":
			var tb := tp.find_child("SelectBoat_%s" % trawler_id, true, false) as Button
			if tb != null:
				tb.pressed.emit()
		tp.select_ground("northern_banks")
		await _frames(10)
		_quiet_overlays(hud)
		await _frames(2)
		var lg_path := out.path_join("plan_trip_lategame_%dx%d.png" % [w, h])
		root.get_texture().get_image().save_png(lg_path)
		print("SAVED: %s" % lg_path)

	print("PLAN_TRIP_CAPTURE_OK")
	scene.queue_free()
	await _frames(3)
	root.get_node("App").call("quit", 0)


func _quiet_overlays(hud: HarborHUD) -> void:
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.get_modal().visible = false
	var toast := hud.find_child("Toast", true, false) as Control
	if toast != null:
		toast.visible = false


func _frames(n: int) -> void:
	for _i in n:
		await process_frame

extends SceneTree
## Dev-only: every harbor building at every level, seen from two sides.
## godot_hidden.ps1 res://tools/capture_building_levels.gd <out_dir> [names, comma separated]

const SHOTS := [["office", 1], ["office", 2], ["office", 3], ["cold", 1], ["cold", 2], ["smoker", 1], ["net_loft", 1], ["net_loft", 2],
	["bait_station", 1], ["crew_mess", 1], ["training_shed", 1], ["sales_counter", 1], ["boat_shed", 1], ["cannery", 1],
	["aquarium", 1], ["aquarium", 2], ["aquarium", 4]]
const PLOTS := {"office": "a", "net_loft": "b", "cold": "c", "smoker": "d"}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var wanted := args[1].split(",") if args.size() > 1 else PackedStringArray()
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(800, 600)
	SaveGame.save_dir = "user://capture_levels"
	var scene: Node = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await create_timer(0.6).timeout
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	sim.story.begin_new_game(true)
	await create_timer(0.3).timeout
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	hud.set_speed(0)
	(scene.get_node("HUD") as CanvasLayer).visible = false
	scene._time_of_day.running = false
	scene._time_of_day.set_time(0.42)
	sim.debug_set_tier(4)
	var haul := CatchResult.new()
	for spec: Array in [["cod", 2.6], ["sardine", 0.1], ["herring", 0.3], ["mackerel", 0.6]]:
		haul.add_hand_catch(sim.species_db.get_by_id(spec[0]), {"weight_kg": spec[1], "handling": 0.9})
	sim.ingest_catch_result(haul)
	var cam := Camera3D.new()
	cam.fov = 30.0
	scene.add_child(cam)
	for shot: Array in SHOTS:
		var id := str(shot[0])
		var level := int(shot[1])
		if not wanted.is_empty() and not wanted.has(id):
			continue
		var plot := str(PLOTS.get(id, "f"))
		if plot == "f":
			sim.layout.plot_buildings["f"] = id
			sim.layout.plot_levels["f"] = 1
			sim.aquarium.tank_capacity = level * 3
		sim.layout.tier = level if id == "office" else 4
		sim.layout.cold_store_level = level if id == "cold" else 2
		sim.layout.net_loft_level = level if id == "net_loft" else 1
		sim.layout.smoker_unlocked = true
		sim.upgrades_changed.emit()
		await create_timer(0.9).timeout
		var at: Array = sim.get_plot(plot)["position"]
		var focus := Vector3(float(at[0]), float(at[1]) + 1.15, float(at[2]))
		var far := 1.25 if id == "office" else 0.92
		for yaw: float in [45.0, 225.0]:
			cam.look_at_from_position(focus + Vector3(0, 7.2, 10.5).rotated(Vector3.UP, deg_to_rad(yaw)) * far, focus, Vector3.UP)
			cam.current = true
			scene._office_room.update_for_camera(cam)
			scene._diorama.update_cutaways(cam, false)
			scene.set_process(false)
			for _i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("%s_%d_%s.png" % [id, level, "back" if yaw > 90.0 else "front"]))
			scene.set_process(true)
	print("LEVELS_CAPTURE_OK")
	root.get_node("App").call("quit", 0)

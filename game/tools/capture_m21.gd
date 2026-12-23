extends SceneTree
## Dev-only: lighthouse at night, crew at their stations, clue card and the
## reel-in button. Run hidden:
## powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m21.gd <out_dir> [w h]

var _out := "user://"
var _scene: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://"
	root.size = Vector2i(int(args[1]), int(args[2])) if args.size() > 2 else Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.save_dir = "user://capture_m21/"
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(5)
	var hud := _scene.get_node("HUD/HarborHUD") as HarborHUD
	var sim: HarborSim = _scene.sim
	var tod: TimeOfDay = _scene._time_of_day
	var cam := _scene.get_node("DioramaCamera") as DioramaCamera
	hud.get_dialogue_box().finish()
	for layer in _scene.find_children("GuideLayer", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	tod.running = false
	_scene.pause_freezes_world = false
	hud.set_speed(0)
	cam.pan_bounds = Rect2(-60, -60, 120, 120)

	# The first-day lamp, then the restored one, at two points of the sweep.
	tod.set_time(0.88)
	_look(cam, Vector2(6.0, -4.0), 24.0)
	await _frames(70)
	await _beam_shot("lighthouse_old", 0.4)
	sim.unlocks.open_all()
	sim.debug_set_tier(4)
	sim.company.money = 90000.0
	sim.unlock_smoker()
	for plot: Array in [["e", "crew_mess"], ["f", "boat_shed"], ["g", "sales_counter"], ["h", "training_shed"]]:
		sim.build_on_plot(plot[0], plot[1])
	sim.town.set_project_open("lighthouse", true)
	for id: String in ["tomas_reed", "bram_keller", "lin_chen", "henrik_dahl", "freja_holm", "mira_solis", "owen_hale", "nadia_voss"]:
		sim.hire_staff(id)
	sim.crew.assign_to_rest("nadia_voss")
	sim.crew.start_training("owen_hale")
	hud.get_modal().visible = false
	await _frames(70)
	await _beam_shot("lighthouse_a", 0.4)
	for angle: float in [1.2, 1.9, 2.6]:
		await _beam_shot("lighthouse_%.1f" % angle, angle)

	tod.set_time(0.36)
	hud.visible = false
	for shot: Array in [["crew_pier", Vector2(-0.5, 0.5), 11.0], ["crew_quay_w", Vector2(-7.0, -6.0), 9.0], ["crew_quay_e", Vector2(4.5, -6.0), 9.0]]:
		_look(cam, shot[1], shot[2])
		await _frames(40)
		await _shot(shot[0])
	hud.visible = true

	for id: String in ["sardine", "cod", "herring"]:
		sim.inventory.discovered_species[id] = true
	_scene.enter_view("fishing", {"mode": "pier"})
	var f := _scene.get_node("HarborWorld/Fishing3D") as Fishing3D
	var c := f.controller
	while c.state != FishingController.State.READ:
		await process_frame
	c.pond.agents.clear()
	c.release_cast(c.sweet_power())
	while c.state != FishingController.State.RETRIEVE:
		await process_frame
	c.set_process(false)
	var fish := FishAgent.new(sim.species_db.get_by_id("sardine"), 0.4)
	fish.school = {"members": 1}
	fish.pos = c.lure.pos
	c.pond.agents.append(fish)
	c.biter = fish
	for mood: int in [1, -1]:
		if mood < 0:
			c.lure = c._make_lure(c.lures[1])
			c.lure.drop_at(fish.pos)
		fish.mood = mood
		await _shot("clue_%s" % ("likes" if mood > 0 else "bored"))
	c.discovered.erase("sardine")
	await _shot("clue_unknown")
	c._strike()
	await _shot("fight_let_go")
	c._land_success()
	c.tick(0.5)
	await _frames(40)
	await _shot("catch_locked")
	c.tick(3.0)
	await _shot("catch_ready")
	_scene.queue_free()
	await _frames(4)
	print("M21_CAPTURE_OK")
	root.get_node("App").call("quit", 0)


func _look(cam: DioramaCamera, at: Vector2, height: float) -> void:
	cam._target_pan = Vector3(at.x, 0.0, at.y)
	cam._current_pan = cam._target_pan
	cam._target_view_height = height
	cam._current_view_height = height


## Holds the beam at a fixed angle for the shot.
func _beam_shot(shot_name: String, angle: float) -> void:
	(_scene.get_node("HarborWorld/HarborSet") as HarborSet)._time = angle / HarborSet.BEAM_TURN
	await _frames(2)
	await _shot(shot_name)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(shot_name: String) -> void:
	await _frames(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))
	print("SHOT %s draws=%d" % [shot_name, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])

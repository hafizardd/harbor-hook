extends SceneTree
## Screens of walking the harbor, the townsfolk and small talk (#301, #306).
## Usage: tools/godot_hidden.ps1 res://tools/capture_m36.gd <out_dir> <w> <h> [locale]

var _out := ""


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(id: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_out, id])


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = Vector2i(int(args[1]), int(args[2]))
	if args.size() > 3:
		TranslationServer.set_locale(args[3])
	SaveGame.save_dir = "user://capture_m36_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	var walk: HarborWalk = scene.get_walk()
	sim.story.begin_new_game(false)
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	sim.player_look = "me:4,3,1,1,2,1,2"
	hud.owner_look_changed.emit()
	for npc: Dictionary in sim.town.get_npcs():
		sim.town.npc_met[str(npc["id"])] = true
		sim.story.mark_dialogue_seen(str(npc["default_dialogue"]))
	sim.town.npc_hearts["pella"] = 3.0
	for id: String in ["tomas_reed", "mira_solis", "bram_keller"]:
		sim.crew.hire_staff(id)
	hud.set_speed(1)
	await _frames(40)
	await _shot("above")
	walk.set_on_foot(true)
	for spec: Array in [
		["pier", Vector2(0.6, 3.0), 0.25], ["mirror", Vector2(-2.3, 2.3), 0.25], ["pier_end", Vector2(4.2, 6.2), 0.25],
		["quay", Vector2(-0.6, -7.0), 0.2], ["cafe", Vector2(-3.4, -10.4), 0.13], ["mid_street", Vector2(-3.0, -14.42), 0.3],
		["green", Vector2(0.0, -15.4), 0.4], ["church", Vector2(0.9, -17.8), 0.4], ["beach", Vector2(-14.0, -2.6), 0.2],
		["headland", Vector2(13.0, -5.2), 0.35], ["night", Vector2(-0.7, -11.6), 0.76],
	]:
		scene._time_of_day.set_time(float(spec[2]))
		walk.walker.place(spec[1] as Vector2, 0.6)
		await create_timer(0.9).timeout
		await _shot(str(spec[0]))
	scene._time_of_day.set_time(0.12)
	await _frames(4)
	walk.walker.place(walk.folk.spot_of("pella") + Vector2(0.95, 0.05))
	sim.home.inventory.cold_store.append({"id": 9001, "species_id": "mackerel", "species_name": "Mackerel", "grade": "A", "qty": 2, "weight_kg": 1.0, "days_until_spoil": 3})
	await _frames(20)
	walk.use(walk._find_near())
	await create_timer(1.3).timeout
	hud.get_dialogue_box().reveal_instant()
	await _frames(4)
	await _shot("talk_town")
	hud.get_dialogue_box().finish()
	await _frames(5)
	for c in scene._diorama.get_staff_about():
		var at := (c["node"] as Node3D).position
		walk.walker.place(Vector2(at.x + 0.7, at.z + 0.7))
		walk._talk("crew:" + str(c["id"]))
		break
	await create_timer(1.3).timeout
	hud.get_dialogue_box().reveal_instant()
	await _frames(3)
	await _shot("talk_crew")
	print("M36_CAPTURE_OK")
	root.get_node("App").call("quit", 0)

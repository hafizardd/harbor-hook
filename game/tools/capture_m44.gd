extends SceneTree
## Dev-only: the quest card, the minimap, the big map and the locked dock.
## godot_hidden.ps1 res://tools/capture_m44.gd <out_dir> <w> <h> [locale]

var scene: Node
var out: String


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	root.size = Vector2i(int(args[1]), int(args[2]))
	if args.size() > 3:
		TranslationServer.set_locale(args[3])
	SaveGame.save_dir = "user://capture_m44"
	scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await create_timer(0.6).timeout
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	var walk: HarborWalk = scene.get_walk()
	var hud := walk.hud
	sim.places.begin()
	sim.story.begin_new_game(true)
	await create_timer(0.3).timeout
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	walk.set_on_foot(true, true)
	hud.guide.next_step()
	await create_timer(1.6).timeout
	await _shot("1_tutorial")
	hud.guide.skip()
	await create_timer(4.5).timeout
	walk.go_and_use("OfficeHitbox")
	await create_timer(3.0).timeout
	hud.close_panel()
	await create_timer(0.8).timeout
	await _shot("2_office")
	hud.use_shortcut("market")
	await create_timer(0.6).timeout
	await _shot("3_locked")
	walk.walker.place(Vector2(-0.7, -11.5))
	await create_timer(1.6).timeout
	await _shot("4_town")
	hud.open_panel("map")
	await create_timer(0.6).timeout
	await _shot("5_map")
	(hud.get_panel("map") as MapPanel).pick("npc:pella")
	await create_timer(0.3).timeout
	await _shot("5b_map")
	hud.close_panel()
	walk.set_on_foot(false, true)
	await create_timer(1.0).timeout
	await _shot("6_above")
	for id: String in ["saltbridge", "kestrel_rock"]:
		sim.branches.unlock_branch(id)
		sim.set_view_harbor(id)
		await create_timer(0.5).timeout
		hud.get_dialogue_box().finish()
		await create_timer(1.0).timeout
		await _shot("7_" + id)
		hud.open_panel("map")
		await create_timer(0.5).timeout
		await _shot("8_map_" + id)
		hud.close_panel()
	print("M44_CAPTURE_OK")
	root.get_node("App").call("quit", 0)


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, shot_name])

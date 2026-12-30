extends SceneTree
## Dev-only: today's happenings, visitors and finds (#300).
## godot_hidden.ps1 res://tools/capture_m38.gd <out_dir> [w] [h] [locale]

const PROPS: Array[String] = ["shell", "plank", "herbs", "coin", "feather", "letter", "bottle", "float", "hat", "glasses", "scarf", "tool", "box", "key", "bowl", "cup", "book", "look"]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[1]) if args.size() > 1 else 1280, int(args[2]) if args.size() > 2 else 720)
	if args.size() > 3:
		TranslationServer.set_locale(args[3])
	DirAccess.make_dir_recursive_absolute(args[0])
	SaveGame.save_dir = "user://capture_m38"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await create_timer(0.4).timeout
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	var walk: HarborWalk = scene.get_walk()
	walk.hud.guide.visible = false
	walk.time_of_day.set_time(0.40)
	walk.set_on_foot(true, true)
	var shot := func(shot_name: String) -> void:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(str(args[0]).path_join(shot_name + ".png"))
	# Everybody and everything in rows on the festival green and the square.
	var all: Array[Dictionary] = []
	var n := 0
	for def in sim.today.defs:
		if str(def["kind"]) == "visitor":
			all.append({"id": "p%d" % n, "at": [-3.0 + 0.95 * float(n), -15.2], "prop": "person:" + str(def["model"]), "thing": str(def["who"])})
			n += 1
	for i in PROPS.size():
		all.append({"id": "t%d" % i, "at": [-3.2 + 0.7 * float(i % 9), -14.6 + 0.55 * float(i / 9)], "prop": PROPS[i], "thing": PROPS[i]})
	walk.walker.place(Vector2(0.4, -13.9))
	await create_timer(1.2).timeout
	walk.finds.show_things(all)
	await create_timer(0.5).timeout
	await shot.call("everything")
	sim.today.happening = "old_sailor"
	sim.today.things = [{"id": "today:0:0", "at": [0.4, -11.2], "prop": "person:visitor_old_sailor", "thing": "Old sailor", "n": 0},
		{"id": "today:0:10", "at": [-0.6, -12.2], "prop": "shell", "thing": "A fan shell", "small": 1},
		{"id": "today:0:20", "at": [0.0, -12.6], "prop": "bottle", "thing": "A bottle with a letter", "letter": 0}] as Array[Dictionary]
	walk._mark_stale()
	walk.walker.place(Vector2(-0.2, -11.9))
	walk.hud.refresh()
	await create_timer(1.2).timeout
	await shot.call("street")
	walk.use(walk.finds.list()[1])
	await create_timer(0.6).timeout
	await shot.call("found")
	walk.use(walk.finds.list()[1])
	walk.hud.get_dialogue_box().reveal_instant()
	await create_timer(0.8).timeout
	await shot.call("letter")
	walk.hud.get_dialogue_box().finish()
	await create_timer(0.4).timeout
	walk.use(walk.finds.list()[0])
	walk.hud.get_dialogue_box().reveal_instant()
	await create_timer(1.4).timeout
	await shot.call("visitor")
	print("M38_CAPTURE_OK")
	root.get_node("App").call("quit", 0)

extends SceneTree
## Dev-only: the four festivals (#307): the morning, the place, taking part.
## godot_hidden.ps1 res://tools/capture_m41.gd <out_dir> <w> <h> <regatta,midsummer,harbor,lanterns> [locale]

const DATES := {"regatta": [0, 18], "midsummer": [1, 15], "harbor": [2, 15], "lanterns": [3, 20]}

var _dir := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[1]), int(args[2]))
	_dir = args[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	SaveGame.save_dir = "user://capture_m41"
	if args.size() > 4:
		TranslationServer.set_locale(args[4])
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await create_timer(0.4).timeout
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	var walk: HarborWalk = scene.get_walk()
	var hud: HarborHUD = walk.hud
	hud.guide.visible = false
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	for npc: Dictionary in sim.town.get_npcs(false):
		sim.story.seen_dialogues[str(npc.get("default_dialogue", ""))] = true
	sim.town.npc_met["calder_voss"] = true
	for id in args[3].split(","):
		var date: Array = DATES[id]
		sim.calendar.season_index = int(date[0])
		sim.calendar.day_of_season = int(date[1])
		sim.calendar.total_days = int(date[0]) * 30 + int(date[1]) - 1
		sim.weather.call("_sync_from_calendar")
		sim.day_advanced.emit(sim._day_info())
		walk.time_of_day.set_time(0.86 if id == "lanterns" else 0.4)
		sim.events.tick_day()
		await create_timer(1.0).timeout
		await _shot(id + "_1_morning")
		hud.get_modal().visible = false
		walk.go_and_use("festival")
		await create_timer(2.2).timeout
		await _shot(id + "_2_place")
		var spot := walk.festival.place()
		walk.walker.place(spot["at"] as Vector2)
		await create_timer(1.0).timeout
		match id:
			"regatta":
				walk.festival.join()
				await create_timer(1.6).timeout
				await _shot(id + "_3_start")
				var oars := hud.get_modal().find_child("RowGame", true, false) as RowGame
				var n := 0
				while is_instance_valid(oars) and n < 6000:
					n += 1
					if oars.race.in_green() and not oars.race.has_rowed():
						oars.pull()
					if n % 700 == 0:
						await _shot("%s_4_race%d" % [id, n / 700])
					await process_frame
				await create_timer(0.4).timeout
				await _shot(id + "_5_result")
				hud.get_modal().visible = false
			"midsummer":
				for i in 5:
					sim.festivals.take_wood("fest:%d" % i)
				await create_timer(0.6).timeout
				await _shot(id + "_3_pile")
				walk.festival.join()
				await create_timer(2.5).timeout
				walk.festival.join()
				await create_timer(2.5).timeout
				await _shot(id + "_4_dance")
			"harbor":
				await _shot(id + "_3_table")
			"lanterns":
				await _shot(id + "_3_edge")
				for who: String in ["pella", "gunnar", "juno_park"]:
					sim.festivals.hear(who)
				walk.festival.join()
				await create_timer(1.0).timeout
				hud.get_dialogue_box().reveal_instant()
				await create_timer(0.3).timeout
				await _shot(id + "_4_choice")
				hud.get_dialogue_box().choose(0)
				await create_timer(3.0).timeout
				hud.get_dialogue_box().finish()
				await create_timer(9.0).timeout
				await _shot(id + "_5_water")
	print("M41_CAPTURE_OK")
	root.get_node("App").call("quit", 0)


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join(shot_name + ".png"))

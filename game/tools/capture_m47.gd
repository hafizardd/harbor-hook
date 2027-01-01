extends SceneTree
## Dev-only: what the playtest of 2027-01-01 asked for.
## godot_hidden.ps1 res://tools/capture_m47.gd <out_dir> <w> <h> [shots, comma separated] [locale]

var scene: Node
var sim: HarborSim
var hud: HarborHUD
var walk: HarborWalk
var out: String
var wanted: PackedStringArray


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(int(args[1]), int(args[2]))
	wanted = args[3].split(",") if args.size() > 3 else PackedStringArray()
	if args.size() > 4:
		TranslationServer.set_locale(args[4])
	SaveGame.save_dir = "user://capture_m47"
	scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await create_timer(0.6).timeout
	sim = scene.sim
	sim.autosave_enabled = false
	walk = scene.get_walk()
	hud = walk.hud
	sim.story.begin_new_game(true)
	await create_timer(0.3).timeout
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	sim.unlocks.open_all()
	sim.company.money = 900.0
	var haul := CatchResult.new()
	for spec: Array in [["whiting", 0.5], ["sardine", 0.1], ["herring", 0.3], ["garfish", 0.5], ["mackerel", 0.6], ["cod", 2.6]]:
		haul.add_hand_catch(sim.species_db.get_by_id(spec[0]), {"weight_kg": spec[1], "handling": 0.9})
	sim.ingest_catch_result(haul)
	await _quiet()
	hud.set_speed(0)
	sim.company.player_look = "me:1,1,1,0,1,1,0"
	hud.owner_look_changed.emit()
	scene.pause_freezes_world = false
	walk.set_on_foot(true, true)
	await create_timer(1.5).timeout
	for shot: String in ["toast", "journal", "hints", "pots", "summary", "talk", "scene"]:
		if wanted.is_empty() or wanted.has(shot):
			await call("_shoot_" + shot)
	print("M47_CAPTURE_OK")
	root.get_node("App").call("quit", 0)


## Ends every scene, talk and popup the staging set off.
func _quiet() -> void:
	for _i in 6:
		hud._modal_queue.clear()
		hud.get_modal().visible = false
		if hud.get_cutscene_player().is_playing():
			hud.get_cutscene_player().skip()
		hud.get_dialogue_box().finish()
		await create_timer(0.2).timeout


func _shoot_toast() -> void:
	hud.show_toast("Crew departed for Harbor Shallows", "boat")
	await _shot("toast_idle")
	hud.open_panel("market")
	await create_timer(0.3).timeout
	hud.show_toast("Landed 2 crates in the Cold Store!", "crate")
	await _shot("toast_panel")
	hud.close_panel()
	hud.open_sea_chart()
	await create_timer(0.3).timeout
	hud.show_toast("Old Ebbe says the herring run early this year, so set the nets before the ferry comes in on Thursday morning.", "alert")
	await _shot("toast_chart")
	hud.close_sea_chart()
	hud._toast_timer = 0.01


func _shoot_journal() -> void:
	hud.open_panel("quests")
	await _shot("journal")
	hud.close_panel()
	await create_timer(0.3).timeout


## The quest card with the skill point, pot and heavy fish hints.
func _shoot_hints() -> void:
	sim.company.owner_xp = SimAngler.xp_for_level(3)
	sim.tackle.bait_cut = 5
	sim.pots.buy()
	sim.quests.activate_quest("ch1_09_practice")
	sim.quests.focus_quest("ch1_09_practice")
	hud.refresh()
	hud._toast_timer = 0.01
	await create_timer(0.6).timeout
	hud.guide.on_event("perk_point")
	await _shot("hints_card")
	hud.guide.confirm_tip()


func _shoot_pots() -> void:
	(hud.get_panel("netloft") as NetLoftPanel).set_tab("pots")
	hud.open_panel("netloft")
	await create_timer(0.5).timeout
	hud.guide.confirm_tip()
	(hud.find_child("BuyPot", true, false) as Button).pressed.emit()
	await _shot("pots_shop")
	(hud.find_child("PotsToChart", true, false) as Button).pressed.emit()
	await create_timer(1.0).timeout
	await _shot("pots_chart")
	(hud.find_child("SetPots1", true, false) as Button).pressed.emit()
	await create_timer(0.3).timeout
	hud.close_sea_chart()
	for _i in 4:
		await create_timer(0.3).timeout
		if str(hud.guide.current_tip().get("id", "")) in ["pot_set", ""]:
			break
		hud.guide.confirm_tip()
	await _shot("pots_soak")
	hud.guide.confirm_tip()


func _shoot_summary() -> void:
	var fishing_hud := FishingHUD.new()
	root.add_child(fishing_hud)
	await create_timer(0.3).timeout
	var r := CatchResult.new()
	r.add_hand_catch(sim.species_db.get_by_id("herring"), {"weight_kg": 0.3, "handling": 0.9})
	r.lost_fish = 2
	r.line_snaps = 1
	r.bait_used = 6
	fishing_hud.set_summary_options("Fish another day", "")
	fishing_hud.set_summary_advice(sim.gear.advice(r))
	fishing_hud.show_summary(r)
	await _shot("summary")
	fishing_hud.queue_free()


## Face to face on foot, and a scene with a cast.
func _shoot_talk() -> void:
	await _quiet()
	for who: String in ["gunnar", "pella"]:
		var at := walk.folk.spot_of(who)
		walk.walker.place(at + Vector2(0.9, 0.9), 0.0)
		walk._talk("npc:" + who)
		await create_timer(1.1).timeout
		await _shot("talk_" + who)
		hud.get_dialogue_box().choose(0)
		await create_timer(1.0).timeout
		await _shot("talk_%s_2" % who)
		await _quiet()


func _shoot_scene() -> void:
	sim.story.request_dialogue("heart_captain_hal_4_end")
	await create_timer(1.6).timeout
	await _shot("scene_1")
	hud.get_dialogue_box().reveal_instant()
	hud.get_dialogue_box().advance()
	await create_timer(1.2).timeout
	await _shot("scene_2")
	hud.get_dialogue_box().reveal_instant()
	hud.get_dialogue_box().advance()
	await create_timer(0.8).timeout
	await _shot("scene_3")
	await _quiet()


func _shot(shot_name: String) -> void:
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, shot_name])

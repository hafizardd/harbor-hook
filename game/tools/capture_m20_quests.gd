extends SceneTree
## Captures M20 Stream B (quests, Plan Trip, Market Sell All) screenshots.
## Run via: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 -TimeoutSec 180 res://tools/capture_m20_quests.gd <out_dir> [w h] [prefix]

var _out_dir: String = ""
var _w: int = 1280
var _h: int = 720
var _prefix: String = ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out_dir = args[0] if not args.is_empty() else "user://m20_quests_shots"
	if args.size() >= 3:
		_w = int(args[1])
		_h = int(args[2])
	if args.size() >= 4:
		_prefix = args[3]
	if not DirAccess.dir_exists_absolute(_out_dir):
		DirAccess.make_dir_recursive_absolute(_out_dir)
	call_deferred("_run")


func _run() -> void:
	SaveGame.save_dir = "user://capture_m20_quests_saves"
	root.size = Vector2i(_w, _h)
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	var scene := packed.instantiate()
	root.add_child(scene)
	await _wait_frames(8)

	var sim: HarborSim = scene.sim
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD

	# Seed a lively Chapter 1 harbor with stock (one spoiling tomorrow!), quests and offers.
	sim.story.begin_new_game(false)
	sim.story.seen_cutscenes["s3_first_catch"] = true
	sim.company.money = 420.0
	sim.company.reputation = 1.4
	sim.unlocks.open_all()
	sim.quests._complete_quest("pro_01_catch_three")
	sim.quests._complete_quest("pro_02_first_sale")
	sim.quests._complete_quest("pro_03_fix_boat")
	sim.quests._complete_quest("pro_04_hire_deckhand")
	sim.quests._complete_quest("pro_05_first_trip")
	sim.quests.accept_side_quest("col_harbor_shallows")

	var cr := CatchResult.new()
	cr.add_hand_catch(sim.species_db.get_by_id("mackerel"), {"weight_kg": 1.1, "handling": 0.92})
	cr.add_hand_catch(sim.species_db.get_by_id("sardine"), {"weight_kg": 0.45, "handling": 0.88})
	cr.add_hand_catch(sim.species_db.get_by_id("herring"), {"weight_kg": 0.65, "handling": 0.82})
	sim.ingest_catch_result(cr)
	if not sim.cold_store.is_empty():
		(sim.cold_store[0] as Dictionary)["days_until_spoil"] = 1
		(sim.cold_store[0] as Dictionary)["grade"] = "A"
	if hud.guide != null:
		hud.guide.skip()
	hud.refresh()
	var cs := hud.get_cutscene_player()
	if cs != null and cs.is_playing():
		cs.skip()
	var dlg := hud.get_dialogue_box()
	if dlg != null and dlg.is_active():
		dlg.skip_dialogue()
	hud._modal_queue.clear()
	if hud.get_modal() != null:
		hud.get_modal().visible = false
	await _wait_frames(10)
	if hud.guide != null:
		hud.guide.skip()
	await _wait_frames(4)

	# 1. Idle HUD with expanded TrackerCard + Go button
	await _save("tracker_idle.png")

	# 2. Quest Journal: Story, Side Available, Side Active
	hud.open_panel("quests")
	var qp := hud.get_panel("quests") as QuestPanel
	qp.set_tab("story")
	await _wait_frames(14)
	await _save("quests_story.png")

	qp.set_tab("side")
	await _wait_frames(10)
	await _save("quests_side_avail.png")

	qp.select_quest(str(sim.quests.get_side_quests("active")[0]["id"]) if not sim.quests.get_side_quests("active").is_empty() else "")
	await _wait_frames(10)
	await _save("quests_side_active.png")

	# 3. Market with Sell All bar visible (no jump scroll) + Spoils tomorrow! badge
	hud.open_panel("market")
	var mp := hud.get_panel("market") as MarketPanel
	mp.set_tab("market")
	await _wait_frames(10)
	await _save("market_sell_all.png")

	# 3b. QuestJump from Lights in the Café -> Market highlighting Pella's Café
	var ch1_obj: Dictionary = ((sim.quests.catalog["ch1_01_meet_pella"] as Dictionary)["objectives"] as Array)[0] as Dictionary
	QuestJump.perform(hud, ch1_obj)
	await _wait_frames(14)
	await _save("market_jump_pella.png")

	# 4. Cold Store tab with Spoils tomorrow! badge & Build Smoker link
	mp.set_tab("stock")
	await _wait_frames(10)
	await _save("cold_store_spoil_smoker.png")

	# 5. Plan Trip 3-step flow (no skipper hired yet -> Crew link + inline lock reasons)
	hud.open_panel("trip")
	await _wait_frames(14)
	await _save("plan_trip_steps.png")
	var tp := hud.get_panel("trip") as PlanTripPanel
	if tp.scroll_box != null:
		tp.scroll_box.scroll_vertical = 9999
	await _wait_frames(8)
	await _save("plan_trip_grounds.png")

	hud.close_panel()
	print("M20_QUESTS_CAPTURE_OK: saved shots to %s" % _out_dir)
	scene.queue_free()
	await _wait_frames(2)
	var app := root.get_node_or_null("App")
	if app != null:
		app.call("quit", 0)
	else:
		quit(0)


func _save(filename: String) -> void:
	await _wait_frames(4)
	var img := root.get_texture().get_image()
	if img != null and not img.is_empty():
		var name := ("%s_%s" % [_prefix, filename]) if _prefix != "" else filename
		img.save_png(_out_dir.path_join(name))


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame

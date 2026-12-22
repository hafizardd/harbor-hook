extends SceneTree
## Captures M13 visual review screenshots at 1280x720 with a real renderer.
## Run: godot --path game --rendering-driver opengl3 -s res://tools/capture_m13.gd -- <out_dir>

var _out_dir: String = ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out_dir = args[0] if not args.is_empty() else "user://m13_shots"
	if not DirAccess.dir_exists_absolute(_out_dir):
		DirAccess.make_dir_recursive_absolute(_out_dir)
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	var scene := packed.instantiate()
	root.add_child(scene)
	await _wait_frames(8)

	var sim: HarborSim = scene.sim
	sim.unlocks.open_all()
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD

	# Seed a lively Prologue / Ch1 state.
	sim.story.begin_new_game(false)
	sim.town.add_hearts("pella", 2.0)
	sim.town.add_hearts("gunnar", 1.5)
	sim.town.add_hearts("old_ebbe", 3.0)
	sim.town.set_project_open("pella_cafe", true)
	var catch_r := CatchResult.new()
	catch_r.add_hand_catch(sim.species_db.get_by_id("mackerel"), {"weight_kg": 1.1, "handling": 0.9})
	catch_r.add_hand_catch(sim.species_db.get_by_id("sardine"), {"weight_kg": 0.45, "handling": 0.88})
	sim.ingest_catch_result(catch_r)
	sim.quests.sign_contract("ctr_auction_sardine")
	hud.refresh()
	await _wait_frames(10)

	# 1. Idle HUD with expanded TrackerCard + quest completion banner
	hud.show_completion_banner("Quest Complete: First Lines Out", "+$35, +4 KH, +0.10 Rep")
	await _wait_frames(12)
	await _save("m13_tracker_banner.png")
	hud._banner_timer = 0.0
	if hud._banner_panel != null:
		hud._banner_panel.visible = false

	# 2. Quest Journal (Active & Contracts & Awards)
	hud.open_panel("quests")
	await _wait_frames(16)
	await _save("m13_quests_active.png")
	(hud.get_panel("quests") as QuestPanel).set_tab("contracts")
	await _wait_frames(8)
	await _save("m13_quests_contracts.png")
	(hud.get_panel("quests") as QuestPanel).set_tab("awards")
	await _wait_frames(8)
	await _save("m13_quests_awards.png")
	hud.close_panel()

	# 3. Town Panel (Townsfolk, Notice Board, Restoration & Ending Meters)
	hud.open_panel("town")
	await _wait_frames(16)
	await _save("m13_town_npcs.png")
	(hud.get_panel("town") as TownPanel).set_tab("board")
	await _wait_frames(8)
	await _save("m13_town_board.png")
	(hud.get_panel("town") as TownPanel).set_tab("town")
	await _wait_frames(8)
	await _save("m13_town_restoration.png")
	hud.close_panel()

	# 4. S2 Cutscene with letterbox + branching dialogue choices
	var cs := hud.get_cutscene_player()
	var dlg := hud.get_dialogue_box()
	cs.play_cutscene("s2_the_shack", true)
	await _wait_frames(18)
	dlg.reveal_instant()
	dlg.advance()
	dlg.reveal_instant()
	dlg.advance()
	dlg.reveal_instant()
	await _wait_frames(10)
	await _save("m13_cutscene_s2_dialogue.png")
	cs.skip()
	await _wait_frames(6)

	print("M13_CAPTURE_OK: saved shots to %s" % _out_dir)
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
		img.save_png(_out_dir.path_join(filename))


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame

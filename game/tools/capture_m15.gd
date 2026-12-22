extends SceneTree
## OpenGL screenshot capture script for Milestone 15 visual verification.
## Run: godot --path game --rendering-driver opengl3 -s res://tools/capture_m15.gd -- <out_dir>

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir := args[0] if not args.is_empty() else "C:/tmp/hh_m15_shots"
	DirAccess.make_dir_recursive_absolute(out_dir)

	var scene: PackedScene = load("res://scenes/harbor_spike.tscn")
	var inst := scene.instantiate()
	root.add_child(inst)
	inst.pause_freezes_world = false # film the crew at work on a stopped clock
	await _frames(15)

	var sim: HarborSim = inst.sim
	var hud: HarborHUD = inst.find_child("HarborHUD", true, false) as HarborHUD
	sim.company.money = 12500.0
	sim.company.reputation = 4.2
	for pid in ["pella_cafe", "lighthouse", "slipway", "fish_market_hall", "ice_house"]:
		sim.town.set_project_open(pid, true)
	sim.aquarium.mount_trophy({"species_id": "harbor_king", "species_name": "The Harbor King", "weight_kg": 82.0, "length_cm": 230.0, "morph": "normal"})
	hud.refresh()
	await _frames(8)

	# 1. Town Panel Restoration tab (meters + threshold guide + restore buttons)
	hud.open_panel("town")
	var tp := hud.get_panel("town") as TownPanel
	if tp != null:
		tp.set_tab("town")
	await _frames(10)
	await _save_shot(out_dir + "/m15_town_panel.png")

	# 2. Fish Journal Legends Clue Page (Harbor King + Aquarium Trophy badge)
	hud.show_journal()
	var jp := hud.get_panel("journal") as FishJournalPanel
	if jp != null:
		jp.select_species("harbor_king")
	await _frames(10)
	await _save_shot(out_dir + "/m15_legend_clue.png")

	# 3. Council Vote Ending A Epilogue Modal
	hud.close_panel()
	for pid in ["net_makers_cottage", "ferry_pier", "aquarium"]:
		sim.town.set_project_open(pid, true)
	sim.story.trigger_council_vote()
	await _frames(10)
	await _save_shot(out_dir + "/m15_ending_a_modal.png")

	inst.queue_free()
	await _frames(4)
	print("M15_CAPTURE_OK: saved shots to " + out_dir)
	var app := root.get_node_or_null("App")
	if app != null:
		app.call("quit", 0)
	else:
		quit(0)


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _save_shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(path)
	print("Saved " + path)

extends SceneTree
## Captures the Net Loft pegboard (#270) for visual review.
## Run hidden:
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_net_loft_redesign.gd <out_dir> <w> <h> [en|id] [colorblind]

var _out := ""
var _tag := ""
var _hud: HarborHUD


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	root.size = Vector2i(int(args[1]), int(args[2]))
	var lang := args[3] if args.size() > 3 else "en"
	_tag = "%s_%s" % [args[2], lang]
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.save_dir = "user://capture_net_loft_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	TranslationServer.set_locale(lang)
	root.get_node("Settings").call("set_value", "assists/colorblind_cues", args.size() > 4)
	if args.size() > 4:
		_tag += "_cb"
	var sim: HarborSim = scene.sim
	_hud = scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()
	_hud.guide.skip()
	_hud.guide.visible = false
	sim.company.money = 60.0
	_hud.open_panel("netloft")
	var panel := _hud.get_panel("netloft") as NetLoftPanel
	await _shot("new_gear")
	panel.set_tab("lures")
	await _shot("new_lures")
	panel.set_tab("pots")
	await _shot("new_pots")

	for key: String in ["rod:2", "reel:2", "line:2", "lure:popper", "gear:pots", "building:bait_station"]:
		sim.unlocks.opened[key] = true
	sim.company.money = 2230.0
	sim.tackle.wear["spoon"] = 0.4
	sim.tackle.stock["popper"] = 0
	sim.pots.owned = 2
	sim.pots.strings.append({"id": 1, "ground_id": "harbor_shallows", "count": 1, "live_bait": false, "set_day": 0})
	sim.home.layout.bait_station_unlocked = true
	var haul := CatchResult.new()
	for spec: Array in [["sardine", 0.4], ["sardine", 0.4], ["herring", 0.6]]:
		haul.add_hand_catch(sim.species_db.get_by_id(spec[0]), {"weight_kg": spec[1], "handling": 0.9})
	for _i in 3:
		haul.add_catch(sim.species_db.get_by_id("mackerel"), 0.1, true)
	sim.ingest_catch_result(haul)
	await _frames(90)
	_hud.get_modal().visible = false
	_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()
	_hud.open_panel("netloft")
	panel._slot = ""
	panel.set_tab("gear")
	await _shot("gear")
	sim.gear.tiers = {"rod": 2, "reel": 2, "line": 1}
	panel.select_gear("reel")
	await _shot("locked")
	panel.set_tab("lures")
	await _shot("lures")
	panel.set_tab("pots")
	await _shot("pots")
	sim.gear.tiers = {"rod": 3, "reel": 4, "line": 3}
	panel.set_tab("gear")
	panel.select_gear("rod", 4)
	await _shot("master")
	panel.select_gear("reel", 4)
	await _shot("best")
	print("NET_LOFT_CAPTURE_OK")
	scene.queue_free()
	await _frames(3)
	root.get_node("App").call("quit", 0)


func _shot(shot: String) -> void:
	await _frames(8)
	_hud.get_modal().visible = false
	_hud.get_dialogue_box().finish()
	var toast := _hud.find_child("Toast", true, false) as Control
	if toast != null:
		toast.visible = false
	var panel := _hud.get_panel("netloft")
	var bar := panel.scroll_box.get_v_scroll_bar()
	print("%s: %d px of content in %d, panel min %s" % [shot, int(bar.max_value), int(bar.page), panel.get_combined_minimum_size()])
	await _frames(2)
	root.get_texture().get_image().save_png(_out.path_join("%s_%s.png" % [shot, _tag]))


func _frames(n: int) -> void:
	for i in n:
		await process_frame

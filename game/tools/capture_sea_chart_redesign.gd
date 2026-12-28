extends SceneTree
## Captures the Sea Chart (#276) in the states of the mockups 13a to 13e and with
## everything at sea at once.
## Run hidden:
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_sea_chart_redesign.gd <out_dir> <w> <h> [en|id] [colorblind]

const States := preload("res://tools/sea_chart_states.gd")

var _out := ""
var _tag := ""
var _hud: HarborHUD
var _sim: HarborSim
var _chart: SeaChartPanel


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	root.size = Vector2i(int(args[1]), int(args[2]))
	var lang := args[3] if args.size() > 3 else "en"
	_tag = "%s_%s%s" % [args[2], lang, "_cb" if args.size() > 4 else ""]
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.save_dir = "user://capture_sea_chart_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	TranslationServer.set_locale(lang)
	root.get_node("Settings").call("set_value", "assists/colorblind_cues", args.size() > 4)
	_sim = scene.sim
	_sim.autosave_enabled = false
	_hud = scene.get_node("HUD/HarborHUD") as HarborHUD
	_sim.story.begin_new_game(false)
	_hud.guide.skip()
	_hud.guide.visible = false
	_hud.set_speed(0)
	States.early(_sim)
	_hud.open_sea_chart()
	_chart = _hud.find_child("SeaChartOverlay", true, false) as SeaChartPanel
	_chart._on_ground_clicked("outer_shelf")
	await _shot("a_ground")
	_chart._on_ground_clicked("seal_rocks")
	await _shot("b_locked")
	_chart._on_boat_clicked("boat_2")
	await _shot("c_boat")
	_chart._on_boat_clicked("boat_1")
	await _shot("c2_berth")
	_chart.select_port("kestrel_rock")
	await _shot("d0_closed_harbor")
	States.late(_sim)
	_chart.select_port("saltbridge")
	await _shot("d_harbor")
	_chart.set_stock_overlay(true)
	_chart._on_ground_clicked("kelp_trench")
	await _shot("e_stock")
	_chart.set_stock_overlay(false)
	States.crowded(_sim)
	_chart._on_ground_clicked("cannery_deeps")
	await _shot("f_crowded")
	print("draw calls with the chart open: %d" % Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_hud.close_sea_chart()
	await _frames(5)
	print("draw calls without it: %d" % Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	print("SEA_CHART_CAPTURE_OK")
	scene.queue_free()
	await _frames(3)
	root.get_node("App").call("quit", 0)


func _shot(shot: String) -> void:
	await create_timer(0.3).timeout
	_hud._modal_queue.clear()
	_hud.get_modal().visible = false
	_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()
	await _frames(3)
	root.get_texture().get_image().save_png(_out.path_join("%s_%s.png" % [shot, _tag]))


func _frames(n: int) -> void:
	for i in n:
		await process_frame

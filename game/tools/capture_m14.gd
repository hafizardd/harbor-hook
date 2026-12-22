extends SceneTree
## Visual screenshot capture for M14: weather states (clear, fog, storm),
## Sea Chart with forecast & stock overlay, Aquarium panel & 3D aquarium room.
## Usage: godot --path game --rendering-driver opengl3 -s res://tools/capture_m14.gd -- <out_dir>

var _out_dir: String = ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out_dir = args[0] if args.size() > 0 else "res://../tmp_m14"
	DirAccess.make_dir_recursive_absolute(_out_dir)
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	var scene := packed.instantiate()
	root.add_child(scene)
	scene.pause_freezes_world = false # film the crew at work on a stopped clock
	for _i in range(6):
		await process_frame

	var sim: HarborSim = scene.sim
	sim.unlocks.open_all()
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	var diorama: HarborDiorama = scene.get_node("HarborWorld/HarborDiorama") as HarborDiorama

	# Seed a rich Tier 3 harbor with aquarium + ecology data + forecast unlocks
	sim.company.money = 9500.0
	sim.company.reputation = 2.8
	sim.debug_set_tier(3)
	sim.town.set_project_open("lighthouse", true)
	sim.town.set_project_open("pella_cafe", true)
	sim.town.add_hearts("old_ebbe", 3.0)
	sim.town.add_hearts("noor_haddad", 2.0)
	sim.build_on_plot("g", "aquarium")
	var live_res := CatchResult.new()
	live_res.add_hand_catch(sim.species_db.get_by_id("cod"), {"weight_kg": 4.8, "handling": 0.92, "morph": "golden", "alive": true})
	live_res.add_hand_catch(sim.species_db.get_by_id("mackerel"), {"weight_kg": 1.1, "handling": 0.85, "morph": "spotted", "alive": true})
	var crates := sim.ingest_catch_result(live_res)
	for i in range(crates.size()):
		sim.aquarium.stock_tank(i, int(crates[i]["id"]))
	var leg := sim.species_db.get_by_id("old_copperjaw")
	if not leg.is_empty():
		var leg_res := CatchResult.new()
		leg_res.add_hand_catch(leg, {"weight_kg": 26.4, "handling": 0.96, "is_legendary": true})
		sim.ingest_catch_result(leg_res)
	sim.ecology.set_stock("outer_shelf", "mackerel", 34.0)
	sim.ecology.set_stock("outer_shelf", "pollock", 52.0)
	sim.ecology.set_stock("outer_shelf", "john_dory", 6.0)
	sim.ecology.set_stock("harbor_shallows", "sardine", 88.0)
	sim.aquarium.tick_day()
	diorama.sync_all()
	hud.refresh()
	# Dismiss toast/banner before capturing clean UI screenshots.
	var toast := hud.find_child("ToastPanel", true, false) as Control
	if toast != null:
		toast.visible = false
	var banner := hud.find_child("QuestBanner", true, false) as Control
	if banner != null:
		banner.visible = false

	# 1. Clear day diorama
	sim.weather.set_override(sim.total_days, "clear")
	scene._apply_weather_visuals(true)
	await _settle(8)
	await _shot("m14_weather_clear.png")

	# 2. Fog diorama
	sim.weather.set_override(sim.total_days, "fog")
	scene._apply_weather_visuals(true)
	await _settle(8)
	await _shot("m14_weather_fog.png")

	# 3. Storm diorama
	sim.weather.set_override(sim.total_days, "storm")
	scene._apply_weather_visuals(true)
	await _settle(14)
	await _shot("m14_weather_storm.png")

	# 4. Sea Chart with forecast pills & fish stock overlay
	sim.weather.set_override(sim.total_days, "rain")
	scene._apply_weather_visuals(true)
	hud.open_sea_chart()
	await _settle(14)
	var chart := hud.find_child("SeaChartOverlay", true, false) as SeaChartPanel
	chart._on_ground_clicked("outer_shelf")
	await _settle(6)
	await _shot("m14_sea_chart_stock.png")
	hud.close_sea_chart()

	# 5. Aquarium panel (Tanks tab)
	hud.open_panel("aquarium")
	await _settle(14)
	await _shot("m14_aquarium_panel.png")
	hud.close_panel()

	scene.queue_free()
	await process_frame
	var app := root.get_node_or_null("App")
	if app != null and app.has_method("quit"):
		app.call("quit", 0)
	else:
		quit(0)


func _settle(frames: int) -> void:
	for _i in range(frames):
		await process_frame


func _shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := _out_dir.path_join(filename)
	img.save_png(path)
	print("Saved " + path)

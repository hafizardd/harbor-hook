extends SceneTree
## Dev-only: Pella's kitchen (#111): the Kitchen tab, the stove, the result and the terrace.
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m24.gd <out_dir> [width height]

var _out := "user://m24"


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))


func _stock(sim: HarborSim, species_id: String, qty: int, grade: String) -> void:
	var sp := sim.species_db.get_by_id(species_id)
	sim.home.inventory.cold_store.append({
		"id": sim.next_id(), "species_id": species_id, "species_name": str(sp["name"]), "qty": qty,
		"weight_kg": float(sp["base_weight_kg"]) * qty, "grade": grade, "morph": "", "days_in_store": 0, "days_until_spoil": 5,
		"base_price": int(sp["base_price"]), "hand_caught": false, "alive": false, "cost_basis": 0.0,
	})


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	root.size = Vector2i(int(args[1]), int(args[2])) if args.size() > 2 else Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.save_dir = "user://capture_m24_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	hud.get_dialogue_box().finish()
	hud.set_speed(0)
	hud.get_modal().visible = false
	hud.open_panel("town")
	var town := hud.get_panel("town") as TownPanel
	town.set_tab("kitchen")
	await _frames(20)
	await _shot("closed")
	sim.unlocks.open_all()
	sim.company.money = 900.0
	sim.company.reputation = 2.0
	sim.town.set_project_open("pella_cafe", true)
	sim.town.npc_hearts["pella"] = 3.0
	for row: Array in [["herring", 9, "B"], ["sardine", 4, "A"], ["mackerel", 5, "B"], ["flounder", 6, "A"], ["crab", 4, "B"], ["haddock", 3, "C"]]:
		_stock(sim, str(row[0]), int(row[1]), str(row[2]))
	sim.kitchen.special = "grilled_mackerel"
	sim.kitchen.learned["fish_soup"] = true
	sim.kitchen.start_dish("grilled_mackerel", sim.kitchen.suggest_crates("grilled_mackerel"))
	hud.refresh()
	await _frames(20)
	await _shot("list")
	(town.find_child("Pick_fish_soup", true, false) as Button).pressed.emit()
	await _frames(40)
	await _shot("order")
	(town.find_child("Cook_hand", true, false) as Button).pressed.emit()
	await _frames(20)
	await _shot("stove_unlit")
	var stove := hud.get_modal().find_child("CookStove", true, false) as CookStove
	stove.gauge.press()
	while stove.gauge.progress() < 0.6:
		if stove.gauge.heat < stove.gauge.band_center:
			stove.gauge.press()
		else:
			stove.gauge.release()
		stove.gauge.step(1.0 / 60.0)
	await _shot("stove")
	stove.gauge.press()
	while stove.gauge.heat < 1.1:
		stove.gauge.step(1.0 / 60.0)
	stove.colorblind = true
	stove.queue_redraw()
	await _frames(2)
	await _shot("stove_burning_colorblind")
	stove.finish()
	await _frames(20)
	await _shot("result")
	hud.get_modal().visible = false
	hud.close_panel()
	hud.visible = false
	var close_up := Camera3D.new()
	scene.add_child(close_up)
	close_up.look_at_from_position(Vector3(1.6, 6.4, -5.5), Vector3(-3.9, 3.9, -12.4))
	close_up.fov = 40.0
	close_up.make_current()
	await _frames(90)
	await _shot("cafe")
	root.get_node("App").call("quit")

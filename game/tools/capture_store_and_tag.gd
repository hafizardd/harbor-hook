extends SceneTree
## Captures the Cold Store tabs and the catch tag for review. Run hidden:
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_store_and_tag.gd <out_dir> <w> <h> [store,tag] [locale]

var _out: String
var _scene: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://"
	root.size = Vector2i(int(args[1]), int(args[2])) if args.size() > 2 else Vector2i(1280, 720)
	var groups: PackedStringArray = args[3].split(",") if args.size() > 3 else PackedStringArray(["store", "tag"])
	if args.size() > 4:
		root.get_node("Settings").call("set_value", "ui/language", args[4])
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.save_dir = "user://capture_store_saves"
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(6)
	var sim: HarborSim = _scene.sim
	var hud := _scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	sim.unlocks.open_all()
	sim.company.money = 400.0
	sim.layout.smoker_unlocked = true
	sim.layout.bait_station_unlocked = true
	var haul := CatchResult.new()
	for spec: Array in [["cod", 2.6], ["mackerel", 0.9], ["herring", 0.3], ["sardine", 0.1], ["cod", 2.8]]:
		haul.add_hand_catch(sim.species_db.get_by_id(spec[0]), {"weight_kg": spec[1], "handling": 0.9})
	sim.ingest_catch_result(haul)
	await _frames(4)
	_quiet(hud)
	if "store" in groups:
		await _store(sim, hud)
	if "tag" in groups:
		await _tag(sim)
	_scene.queue_free()
	await _frames(2)
	root.get_node("/root/App").call("quit")


func _store(sim: HarborSim, hud: HarborHUD) -> void:
	var grades := [["A", 2], ["A", 1], ["B", 1], ["D", 1], ["C", 2]]
	for i in mini(grades.size(), sim.cold_store.size()):
		sim.cold_store[i]["grade"] = grades[i][0]
		sim.cold_store[i]["days_until_spoil"] = grades[i][1]
	hud.open_panel("stock")
	var panel := hud.get_panel("market") as MarketPanel
	for _i in 120:
		_quiet(hud)
		await _frames(1)
	await _shot("store_guide")
	hud.guide.visible = false
	await _shot("store_fresh")
	(panel.find_child("ColdStoreLesson", true, false) as Button).pressed.emit()
	await _shot("store_lesson")
	var extra := CatchResult.new()
	for id: String in ["whiting", "mackerel"]:
		extra.add_hand_catch(sim.species_db.get_by_id(id), {"weight_kg": 1.4, "handling": 0.9})
	var ids: Array[int] = []
	sim.ingest_catch_result(extra)
	for i in 2:
		ids.append(int(sim.cold_store[-1 - i]["id"]))
	sim.start_smoking(ids[0])
	sim.inventory.tick_processing()
	sim.start_smoking(ids[1])
	sim.layout.plot_buildings["h"] = "cannery"
	sim.layout.plot_levels["h"] = 1
	_quiet(hud)
	for tab: String in ["smoke", "bait", "cans", "market"]:
		panel.set_tab(tab)
		await _shot("store_" + tab)
	sim.layout.smoker_unlocked = false
	sim.layout.bait_station_unlocked = false
	for tab: String in ["smoke", "bait"]:
		panel.set_tab(tab)
		await _shot("store_%s_locked" % tab)
	hud.close_panel()


func _tag(sim: HarborSim) -> void:
	_scene.call("enter_view", "fishing", {"mode": "boat"})
	var f := _scene.get_node("HarborWorld/Fishing3D") as Fishing3D
	await _frames(200)
	for spec: Array in [["mackerel", 2.44, "A", 1.7, false, true, 2, "normal"], ["cod", 3.1, "B", 0.0, true, false, 0, "normal"],
			["sardine", 0.12, "C", 0.3, false, false, 0, "normal"], ["halibut", 31.0, "A", 20.0, false, true, 3, "golden"]]:
		var sp := sim.species_db.get_by_id(spec[0])
		if sp.is_empty():
			continue
		f.controller.last_best = spec[3]
		f.hud.show_result({"species_id": spec[0], "species_name": sp["name"], "rarity": sp["rarity"], "weight_kg": spec[1],
			"length_cm": 31.5, "grade": spec[2], "is_first": spec[4], "is_record": spec[5], "clean": spec[6], "morph": spec[7],
			"handling": 0.94, "xp": 28, "qty": 1, "base_price": sp.get("base_price", 12.0), "hand_caught": true, "alive": true})
		f.hud._card.set_hold(0.0)
		f.hud.set_process(false)
		await _frames(50)
		await _shot("tag_" + str(spec[0]))
	f.hud.set_process(true)


func _quiet(hud: HarborHUD) -> void:
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.get_modal().visible = false


func _shot(shot: String) -> void:
	await _frames(12)
	var hud := _scene.get_node("HUD/HarborHUD") as HarborHUD
	_quiet(hud)
	var toast := hud.find_child("ToastLabel", true, false) as Control
	if toast != null:
		toast.visible = false
	await _frames(2)
	root.get_texture().get_image().save_png(_out.path_join(shot + ".png"))
	print("SAVED: ", shot)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame

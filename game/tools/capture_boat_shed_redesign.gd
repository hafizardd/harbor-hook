extends SceneTree
## Captures Boat Shed blueprint screenshots for issue #230 visual review.
## Run hidden:
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_boat_shed_redesign.gd <out_dir> <w> <h> [mode]
## Modes:
##   basic    -> parts_<w>x<h>.png, fleet_<w>x<h>.png, buy_<w>x<h>.png
##   extended -> basic + parts_id_<w>x<h>.png + parts_skiff/cutter/longliner/trawler_<w>x<h>.png + parts_hulls_<w>x<h>.png

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "C:/tmp/ui_shots_230"
	var w := int(args[1]) if args.size() > 1 else 1280
	var h := int(args[2]) if args.size() > 2 else 720
	var mode := args[3] if args.size() > 3 else "extended"
	root.size = Vector2i(w, h)
	DirAccess.make_dir_recursive_absolute(out)
	SaveGame.save_dir = "user://capture_boat_shed_saves"

	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)

	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	sim.unlocks.open_all()
	sim.company.money = 8500.0
	sim.company.reputation = 2.0
	sim.debug_set_tier(4)
	sim.fleet.refresh_used_listings(1)
	await _frames(4)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.get_modal().visible = false
	var toast := hud.find_child("Toast", true, false) as Control
	if toast != null:
		toast.visible = false

	hud.open_panel("boatshed")
	var panel := hud.get_panel("boatshed") as BoatShedPanel
	panel.set_tab("parts")
	panel.select_part("hull")
	await _frames(12)
	hud.get_modal().visible = false
	if hud.guide != null:
		hud.guide.visible = false
	if toast != null:
		toast.visible = false
	await _frames(2)

	# 1. Parts tab (Skiff, Hull selected to match 06-boat-shed.png)
	_save(out.path_join("parts_%dx%d.png" % [w, h]))

	# Add a worn cutter for rich fleet screenshot
	sim.fleet.buy_boat("cutter", "Salt Sparrow")
	(sim.fleet.boats[1] as Dictionary)["condition"] = 68.0
	panel.set_tab("fleet")
	await _frames(8)
	if hud.guide != null:
		hud.guide.visible = false
	if toast != null:
		toast.visible = false
	_save(out.path_join("fleet_%dx%d.png" % [w, h]))

	# 3. Buy a boat tab
	panel.set_tab("buy")
	await _frames(8)
	if hud.guide != null:
		hud.guide.visible = false
	if toast != null:
		toast.visible = false
	_save(out.path_join("buy_%dx%d.png" % [w, h]))

	if mode == "extended":
		# 4. Indonesian Parts tab
		TranslationServer.set_locale("id")
		panel.set_tab("parts")
		panel.select_part("hull")
		panel.refresh()
		await _frames(8)
		if hud.guide != null:
			hud.guide.visible = false
		if toast != null:
			toast.visible = false
		_save(out.path_join("parts_id_%dx%d.png" % [w, h]))
		TranslationServer.set_locale("en")

		# 5. All 4 hulls (skiff, cutter, longliner, trawler) individually + 2x2 montage
		sim.fleet.buy_boat("longliner", "Fjord Gull")
		sim.fleet.buy_boat("trawler", "North Star")
		panel.set_tab("parts")
		panel.select_part("hull")
		var hull_imgs: Array[Image] = []
		for i in range(mini(4, sim.fleet.boats.size())):
			var b: Dictionary = sim.fleet.boats[i]
			var hid := str(b["hull"])
			panel.select_boat(str(b["id"]))
			await _frames(6)
			var img := root.get_texture().get_image()
			var p := out.path_join("parts_%s_%dx%d.png" % [hid, w, h])
			img.save_png(p)
			print("SAVED: %s" % p)
			# Crop the Boat Shed drawer region (left 592 px) for clean 2x2 comparison sheet
			var crop := img.get_region(Rect2i(0, 56, mini(600, img.get_width()), mini(img.get_height() - 56, 610)))
			hull_imgs.append(crop)

		if hull_imgs.size() == 4:
			var cw := hull_imgs[0].get_width()
			var ch := hull_imgs[0].get_height()
			var sheet := Image.create(cw * 2, ch * 2, false, Image.FORMAT_RGBA8)
			sheet.blit_rect(hull_imgs[0], Rect2i(0, 0, cw, ch), Vector2i(0, 0))
			sheet.blit_rect(hull_imgs[1], Rect2i(0, 0, cw, ch), Vector2i(cw, 0))
			sheet.blit_rect(hull_imgs[2], Rect2i(0, 0, cw, ch), Vector2i(0, ch))
			sheet.blit_rect(hull_imgs[3], Rect2i(0, 0, cw, ch), Vector2i(cw, ch))
			var mp := out.path_join("parts_hulls_%dx%d.png" % [w, h])
			sheet.save_png(mp)
			print("SAVED: %s" % mp)

	print("BOAT_SHED_CAPTURE_OK")
	scene.queue_free()
	await _frames(3)
	root.get_node("App").call("quit", 0)


func _save(path: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("SAVED: %s (%dx%d)" % [path, img.get_width(), img.get_height()])


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame

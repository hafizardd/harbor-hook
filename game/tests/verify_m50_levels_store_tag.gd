extends SceneTree
## Playtest round 2027-01: building levels that look different, one Cold Store
## tab per job, and the catch tag.

var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	SaveGame.save_dir = "user://verify_m50_saves"
	root.size = Vector2i(1280, 720)
	_check_levels()
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(5)
	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	sim.unlocks.open_all()
	sim.company.money = 300.0
	await _check_store(sim, hud)
	hud.close_panel()
	await _check_tag(scene, sim)
	scene.queue_free()
	await _frames(3)
	if _failed == 0:
		print("PASS: M50 levels, Cold Store tabs and catch tag")
	root.get_node("/root/App").call("quit", 1 if _failed > 0 else 0)


func _check_levels() -> void:
	_assert(RoomDecor.office_level(1) == 1 and RoomDecor.office_level(2) == 2 and RoomDecor.office_level(4) == 3, "the office follows the harbor tier")
	for kind: String in RoomDecor.MAX_LEVEL:
		var looks: Array[String] = []
		for level in range(1, int(RoomDecor.MAX_LEVEL[kind]) + 1):
			var room := CutawayRoom.new()
			room.room_kind = kind
			room.level = level
			root.add_child(room)
			var box := AABB()
			var verts := 0
			for mesh: MeshInstance3D in room.find_children("*", "MeshInstance3D", true, false):
				if mesh.mesh != null:
					box = box.merge(mesh.transform * mesh.get_aabb())
					for s in mesh.mesh.get_surface_count():
						verts += (mesh.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var look := "%d %s" % [verts, str(box)]
			_assert(not look in looks, "%s level %d looks different from the levels before" % [kind, level])
			looks.append(look)
			room.free()


func _check_store(sim: HarborSim, hud: HarborHUD) -> void:
	sim.cold_store.clear()
	for spec: Array in [["cod", "A", 2], ["mackerel", "D", 1], ["herring", "B", 1], ["cod", "C", 2], ["cod", "C", 2]]:
		var sp := sim.species_db.get_by_id(spec[0])
		sim.cold_store.append({"id": sim.next_id(), "species_id": spec[0], "species_name": sp["name"], "qty": 1, "weight_kg": 2.0,
			"grade": spec[1], "morph": "normal", "base_price": 20.0, "cost_basis": 0.0, "days_until_spoil": spec[2],
			"days_in_store": 0, "hand_caught": false, "alive": false})
	hud.open_panel("stock")
	var panel := hud.get_panel("market") as MarketPanel
	await _frames(3)
	_assert(panel.find_child("PageExplains", true, false) != null, "the fresh page says what happens to fish")
	_assert(_has_text(panel, "1 crate is thrown out tonight"), "it warns of what is lost tonight")
	_assert(_has_text(panel, "Keeps each grade 2 days. Level 2 keeps it 3."), "it compares the store levels")
	await _press(panel, "ColdStoreLesson")
	_assert(_has_text(panel, "3. Or smoke them"), "How it works opens the lesson")
	await _press(panel, "LessonDoneBtn")
	_assert(panel.find_child("StockCrateShelf", true, false) != null, "Got it goes back to the crates")

	panel.set_tab("smoke")
	await _frames(2)
	_assert(panel.find_child("OpenHarborBoardSmokerBtn", true, false) != null, "without a Smokehouse the page offers to build one")
	sim.layout.smoker_unlocked = true
	panel.refresh()
	await _frames(2)
	var crate := sim.cold_store[1]
	_assert(is_equal_approx(sim.market.appraise(sim.cold_store[0], true), sim.market.appraise(sim.cold_store[3], true)), "smoked fish of every grade sells for the same")
	_assert(sim.market.appraise(sim.cold_store[0]) > sim.market.appraise(sim.cold_store[3]), "fresh fish of a lower grade sells for less")
	_assert((panel.find_child("SmokeChosenBtn", true, false) as Button).text.contains("Mackerel"), "the lowest grade is offered first")
	await _press(panel, "SmokeChosenBtn")
	_assert(sim.processing_batches.size() == 1 and sim.inventory.find_item_index(sim.cold_store, int(crate["id"])) < 0, "the button smokes the picked crate")
	_assert(_has_text(panel, "Ready tomorrow"), "and the page says when it is ready")

	panel.set_tab("cans")
	_assert(panel.get_tab() == "stock", "no Cannery, no tab for it")
	sim.layout.tier = 4
	sim.company.money = 50000.0
	_assert(bool(sim.layout.build_on_plot("h", "cannery").get("ok", false)) or sim.layout.has_building("cannery"), "the Cannery is built")
	sim.company.money = 300.0
	panel.set_tab("cans")
	await _frames(2)
	var can := panel.find_child("CanBatchBtn", true, false) as Button
	_assert(can.disabled, "nothing is canned before a crate is picked")
	await _press(panel, "CrateHit_%d" % int(sim.cold_store[1]["id"]))
	await _press(panel, "CanBatchBtn")
	_assert(sim.canning_batches.size() == 1 and sim.cold_store.size() == 3, "only the picked crate is canned")


func _check_tag(scene: Node, sim: HarborSim) -> void:
	scene.call("enter_view", "fishing", {"mode": "boat"})
	var f := scene.get_node("HarborWorld/Fishing3D") as Fishing3D
	var c := f.controller
	for _i in 600:
		if c.state == FishingController.State.READ:
			break
		await process_frame
	var sp := sim.species_db.get_by_id("mackerel")
	c.discovered["mackerel"] = true
	c.records["mackerel"] = 1.0
	c.biter = FishAgent.new(sp, 1.5)
	c.pond.agents.append(c.biter)
	c._strike()
	c.fight.outcome = "ready"
	c._step_fight(0.0)
	await _frames(3)
	var tag := f.hud.get_node("ResultCard") as CatchTag
	_assert(c.state == FishingController.State.RESULT and tag.visible, "a landed fish shows its tag")
	_assert(_has_text(tag, "New record!") and _has_text(tag, "0.50 kg heavier than your old best"), "a record says by how much")
	_assert(tag._worth_row.visible and tag._worth.text.begins_with("$"), "the tag says what the fish is worth")
	var next := tag.find_child("ContinueButton", true, false) as Button
	_assert(next.disabled, "the button waits while the tag must be read")
	c.state_time = FishingController.RESULT_HOLD + 0.1
	await _frames(2)
	_assert(not next.disabled, "then it can be pressed")
	next.pressed.emit()
	await _frames(2)
	_assert(c.state != FishingController.State.RESULT and not tag.visible, "and goes back to fishing")


func _press(node: Node, button: String) -> void:
	var btn := node.find_child(button, true, false) as Button
	_assert(btn != null, "%s is there" % button)
	if btn != null:
		btn.pressed.emit()
	await _frames(2)


func _has_text(node: Node, text: String) -> bool:
	for lbl: Label in node.find_children("*", "Label", true, false):
		if lbl.is_visible_in_tree() and lbl.text.contains(text):
			return true
	return false


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _assert(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		printerr("FAIL: %s" % what)

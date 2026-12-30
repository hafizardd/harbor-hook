extends SceneTree
## M35: a look of their own for every person (#302) and the character creator (#303).

var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_looks()
	_test_crew()
	_test_owner()
	await _test_creator()
	print("M35_PEOPLE_OK" if _failures == 0 else "M35_PEOPLE_FAILED (%d)" % _failures)
	root.get_node("App").call("quit", 0 if _failures == 0 else 1)


func _assert(cond: bool, message: String) -> void:
	if not cond:
		_failures += 1
		push_error("FAIL: " + message)


func _test_looks() -> void:
	var looks: Dictionary = CharacterLook.data()["looks"]
	var seen: Dictionary = {}
	for id: String in looks:
		var key := JSON.stringify(looks[id])
		_assert(not seen.has(key), "%s has a look of their own" % id)
		seen[key] = true
		var person := HarborArt.model("mini-characters", id, 0.9)
		var meshes := person.find_children("*", "MeshInstance3D", true, false)
		_assert(meshes.size() == 1, "%s is one mesh, so one draw" % id)
		if meshes.size() == 1:
			var mi := meshes[0] as MeshInstance3D
			_assert(mi.mesh.get_surface_count() == 1 and mi.skin != null, "%s has one skinned surface" % id)
			var box := mi.mesh.get_aabb()
			_assert(box.size.y > 0.6 and box.size.y < 1.0, "%s has the size of a person (%.2f)" % [id, box.size.y])
		var anim := CharacterAnimator.attach(person, 3)
		_assert(anim != null, "%s can move" % id)
		person.free()
	var sim := HarborSim.new()
	var used: Dictionary = {}
	for person: Dictionary in sim.town.npcs_by_id.values() + sim.crew.staff_pool:
		var model := str(person["model"])
		_assert(looks.has(model) and not used.has(model), "%s shares a face with nobody" % str(person["name"]))
		used[model] = true
		_assert(CharacterLook.portrait(model) != null, "%s has a portrait" % str(person["name"]))
	for npc: Dictionary in sim.town.npcs_by_id.values():
		_assert(sim.town.npc_portrait_texture(npc) == CharacterLook.portrait(str(npc["model"])), "card and figure of %s match" % str(npc["name"]))


func _test_crew() -> void:
	var sim := HarborSim.new()
	for week in range(1, 6):
		sim.crew.refresh_hiring_pool(week)
		var on_board: Dictionary = {}
		for cand in sim.crew.hiring_pool:
			var look := str(cand["model"])
			_assert(CharacterLook.has_look(look) and sim.crew.portrait_texture(cand) != null, "%s has a look and a portrait" % str(cand["name"]))
			_assert(not on_board.has(look), "nobody on the board looks alike (week %d)" % week)
			on_board[look] = true
			if str(cand["role"]) != "mechanic":
				var woman := str(cand["name"]).get_slice(" ", 0) in SimCrew.WOMEN
				_assert(look.begins_with("crew_f") == woman, "%s suits %s" % [look, str(cand["name"])])
	# A crew from before the looks: shared kit models turn into their own.
	var old := {"id": "tomas_reed", "name": "Tomas Reed", "role": "deckhand", "model": "character-male-a"}
	_assert(str(sim.crew._normalize_member(old)["model"]) == "tomas_reed", "an old save gives Tomas his own face")
	var board_hand := {"id": "hire_w2_1", "name": "Inga Berg", "role": "deckhand", "model": "character-male-a"}
	_assert(str(sim.crew._normalize_member(board_hand)["model"]).begins_with("crew_f"), "and a hired hand one that suits the name")


func _test_owner() -> void:
	var sim := HarborSim.new()
	_assert(sim.company.owner_model() == "character-worker", "an old save keeps its outfit")
	sim.player_look = "me:4,3,2,1,5,0,2"
	_assert(sim.company.owner_model() == sim.player_look, "a made character is the owner's model")
	_assert(sim.company.owner_portrait() != null, "and has a portrait")
	var copy := HarborSim.new()
	copy.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())) as Dictionary)
	_assert(copy.player_look == sim.player_look, "the look is saved with the harbor")
	_assert(CharacterLook.owner_choice("me:99,-4,x") == ([7, 0, 0, 0, 0, 0, 0] as Array[int]), "odd numbers fall back to something that exists")
	for row_index in CharacterLook.OWNER_ROWS.size():
		var row := CharacterLook.OWNER_ROWS[row_index]
		for i in CharacterLook.owner_options(row).size():
			var choice: Array[int] = [0, 0, 0, 0, 0, 0, 0]
			choice[row_index] = i
			var person := HarborArt.model("mini-characters", CharacterLook.owner_id(choice))
			_assert(person.find_children("*", "MeshInstance3D", true, false).size() == 1, "%s %d builds" % [row, i])
			person.free()


func _test_creator() -> void:
	var creator := LookCreator.new()
	creator.setup(LookCreator.STARTER)
	root.add_child(creator)
	await process_frame
	var seen: Array[String] = []
	creator.changed.connect(func(id: String) -> void: seen.append(id))
	(creator.find_child("Prev_hat", true, false) as Button).pressed.emit()
	(creator.find_child("hair_color_5", true, false) as Button).pressed.emit()
	_assert(seen.size() == 2 and seen[1] == "me:0,5,1,0,0,0,2", "arrows and colours change the look (%s)" % str(seen))
	for i in 9:
		creator.pick("hat", CharacterLook.owner_choice(creator.look_id)[6] + 1)
	_assert(CharacterLook.owner_choice(creator.look_id)[6] == 3, "the arrows go round")
	var before := creator.look_id
	creator.surprise()
	_assert(creator.look_id != before, "Surprise me never repeats the look on show")
	for b: Button in creator.find_children("*", "Button", true, false):
		_assert(b.focus_mode == Control.FOCUS_ALL, "%s works from the keyboard" % b.name)
	creator.queue_free()
	await process_frame

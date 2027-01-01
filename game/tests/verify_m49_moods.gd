extends SceneTree
## Feelings in a talk: every written line names one, and face and body follow it.

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)
		printerr("FAIL: ", what)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _run() -> void:
	SaveGame.save_dir = "user://m49_saves"
	SaveGame.legacy_v1_path = "user://m49_saves/none_v1.json"
	_test_lines()
	await _test_faces()
	await _test_talk()
	if _failures.is_empty():
		print("M49_MOODS_OK checks=%d" % _checks)
	else:
		print("M49_MOODS_FAILED %d of %d" % [_failures.size(), _checks])
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _test_lines() -> void:
	var used := {}
	for file in DirAccess.get_files_at("res://data/dialogue"):
		if not file.ends_with(".json"):
			continue
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/dialogue/" + file))
		for id: String in data["dialogues"]:
			var i := 0
			for line: Dictionary in data["dialogues"][id]["lines"]:
				_assert(str(line.get("mood", "")) in Mood.ALL, "%s line %d has a feeling (%s)" % [id, i, line.get("mood", "none")])
				used[str(line.get("mood", ""))] = true
				i += 1
	_assert(used.size() == Mood.ALL.size(), "every feeling is used somewhere (%d)" % used.size())
	for mood in Mood.ALL:
		_assert(CharacterLook.FACES.has(mood), "%s has a face" % mood)
		_assert(Mood.answer(mood) in Mood.ALL, "%s has an answer" % mood)
	_assert(Mood.of_text("I got my license at nineteen. The examiner was seasick the whole way, so he passed me quickly.") == "laugh", "small talk knows its feeling")
	_assert(Mood.of_text("Is this a line nobody wrote?") == "thinking", "other lines get one from their words")


func _test_faces() -> void:
	var person := HarborArt.model("mini-characters", "gunnar", 1.0)
	root.add_child(person)
	await _frames(2)
	var body := person.find_child("body-mesh", true, false) as MeshInstance3D
	var plain := body.mesh
	var acting := CharacterActing.of(person)
	_assert(acting == CharacterActing.of(person), "one acting for one person")
	var seen := {}
	for mood in Mood.ALL:
		acting.feel(mood, true)
		await _frames(2)
		_assert(body.mesh != plain and body.mesh.get_surface_count() == 1, "%s changes the face in one draw call" % mood)
		seen[body.mesh] = true
	_assert(seen.size() == Mood.ALL.size(), "no two feelings look the same (%d)" % seen.size())
	var anim := CharacterAnimator.attach(person)
	_assert(not anim.limb_blends.is_empty(), "the arms take part")
	var said := [0]
	acting.voice = func() -> bool:
		said[0] += 1
		return true
	acting.feel("happy", true)
	await create_timer(0.4).timeout
	_assert(said[0] > 0, "the mouth follows the voice")
	acting.rest()
	await create_timer(0.6).timeout
	_assert(body.mesh == plain and anim.limb_blends.is_empty() and person.position.y == 0.0, "afterwards everything is as before")
	_assert(anim.is_lod_enabled(), "and far away it saves work again")
	person.queue_free()
	await _frames(2)


func _test_talk() -> void:
	var scene: Node = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(20)
	var sim := scene.get("sim") as HarborSim
	sim.autosave_enabled = false
	var walk := scene.call("get_walk") as HarborWalk
	walk.hud.guide.skip()
	for _i in 4:
		walk.hud.get_cutscene_player().skip()
		walk.hud.get_dialogue_box().finish()
		await _frames(4)
	sim.company.player_look = "me:1,1,1,0,1,1,0"
	walk.hud.owner_look_changed.emit()
	walk.set_on_foot(true, true)
	await _frames(20)
	walk.call("_talk", "npc:gunnar")
	await _frames(4)
	var him := CharacterActing.of(walk.folk.node_of("gunnar"))
	var me := CharacterActing.of(walk.walker)
	_assert(him.is_acting() and him.leads and me.is_acting() and not me.leads, "he talks and the player listens")
	_assert(me.mood == Mood.answer(him.mood), "the player takes it as he means it (%s, %s)" % [him.mood, me.mood])
	walk.hud.get_dialogue_box().finish()
	await _frames(6)
	_assert(not him.is_acting() and not me.is_acting(), "both stop when the talk ends")
	scene.queue_free()
	await _frames(4)

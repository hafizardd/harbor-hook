extends SceneTree
## Dialogue (#184): a letter, a thought and a person look and sound different,
## the text types with a sound, and skipping a scene skips all of it without
## losing what it gives.

var _failures: int = 0
var _checks: int = 0
var _sounds: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _run() -> void:
	root.size = Vector2i(1280, 720)
	SaveGame.save_dir = "user://verify_m34_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	var sim: HarborSim = scene.get("sim")
	sim.autosave_enabled = false
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	var box := hud.get_dialogue_box()
	var player := hud.get_cutscene_player()
	player.skip()
	box.finish()
	await _frames(3)

	# Every line in the data has a kind the box knows.
	for id: String in sim.story.dialogues:
		for line: Dictionary in sim.story.get_dialogue(id)["lines"]:
			_assert(str(line.get("kind", "speech")) in ["speech"] + DialogueBox.PAPER_KINDS + DialogueBox.HEAD_KINDS, "%s: known kind" % id)
			_assert(str(line.get("npc_id", "")) != "solveig" or line.has("kind"), "%s: Solveig is not there, so she never just speaks" % id)

	# Looks and sounds.
	box.voice.connect(func(sound: String, _pitch: float) -> void: _sounds[sound] = int(_sounds.get(sound, 0)) + 1)
	var card := box.find_child("DialogueCard", true, false) as PanelContainer
	var looks := {}
	box.start_dialogue("s1_ferry_arrival")
	for kind: String in ["speech", "speech", "speech", "letter", "thought"]:
		for _i in 40:
			box._process(0.05)
		looks[kind] = card.get_theme_stylebox("panel")
		_assert(str(box.get("_kind")) == kind, "the line is a %s (%s)" % [kind, box.get("_kind")])
		if kind != "thought":
			box.reveal_instant()
			box.advance()
	_assert(looks["speech"] != looks["letter"] and (looks["letter"] as StyleBoxFlat).bg_color != (looks["thought"] as StyleBoxFlat).bg_color, "each has its own card")
	_assert(int(_sounds.get("speech", 0)) > 10 and int(_sounds.get("page", 0)) > 5 and int(_sounds.get("thought", 0)) > 5, "each has its own sound (%s)" % _sounds)
	box.finish()
	box.start_dialogue("gunnar_chat")
	_assert(card.get_theme_stylebox("panel") != looks["thought"], "the next person gets the normal card back")
	var silent := int(_sounds["speech"])
	box.reveal_instant()
	box._process(0.2)
	_assert(int(_sounds["speech"]) == silent, "shown at once, it is quiet")
	box.finish()

	# One skip ends the ferry and the desk, and Gunnar's day can start.
	var learned := sim.know_how
	_assert(player.play_cutscene("s1_ferry_arrival", true), "the ferry arrives")
	player.skip()
	_assert(not player.is_playing() and not box.is_active(), "one skip ends the whole intro")
	_assert(sim.story.has_seen_cutscene("s2_the_shack") and str(sim.story.get_flag("prologue_promise", "")) == "warm", "the second scene counts as seen")
	_assert(sim.know_how == learned + 2, "and still gives what it gives")
	_assert(not hud.is_story_playing(), "the harbor is free again")

	# Skipping a chat keeps its reward; a real decision is still the player's.
	var hearts := sim.town.get_hearts("old_ebbe")
	box.start_dialogue("ebbe_chat")
	box.skip_dialogue()
	_assert(not box.is_active() and sim.town.get_hearts("old_ebbe") > hearts, "a skipped chat still warms the friendship")
	box.start_dialogue("ch3_rest_choice")
	_assert(not box.skip_dialogue() and box.is_active(), "resting the Shelf is not decided by a skip")
	_assert(not sim.story.has_flag("ch3_chose_rest") and not sim.story.has_flag("ch3_chose_fish"), "nothing was chosen")
	box.choose(0)
	_assert(sim.story.has_flag("ch3_chose_rest"), "the player chooses")
	box.finish()

	print("verify_m34_dialogue: %d checks, %d failures" % [_checks, _failures])
	root.get_node("App").call("quit", 1 if _failures > 0 else 0)

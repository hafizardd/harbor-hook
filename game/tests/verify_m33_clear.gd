extends SceneTree
## "Clear and honest" (#292, #293, #296, #297, #299, #309): no ending letters, the
## chapter on the quest card, quests that end with the story, unlocks that say what
## they give, a kitchen that says what to do, and a pause that stops the world.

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
	SaveGame.save_dir = "user://m33_saves"
	SaveGame.legacy_v1_path = "user://m33_saves/none_v1.json"
	_test_no_ending_letters()
	_test_chapter_info()
	_test_quests_end()
	_test_unlock_texts()
	_test_shopping()
	await _test_scene()
	if _failures.is_empty():
		print("M33_CLEAR_OK (%d checks)" % _checks)
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _story_sim(rng_seed: int = 3) -> HarborSim:
	var sim := HarborSim.new(rng_seed)
	sim.autosave_enabled = false
	sim.story.begin_new_game(false)
	return sim


## Nothing the player can read may name an ending by its letter.
func _test_no_ending_letters() -> void:
	var letter := RegEx.create_from_string("Ending [ABC]\\b|[Bb]est [Ee]nding")
	for path: String in ["res://data/dialogue/chapter_2.json", "res://data/dialogue/finale.json", "res://data/quests/finale.json", "res://locale/harbor.pot"]:
		var found := letter.search(FileAccess.get_file_as_string(path))
		_assert(found == null, "%s names an ending (%s)" % [path, found.get_string() if found != null else ""])
	var sim := _story_sim()
	_assert(not sim.story.is_buyout_open(), "no buyout button before Calder has made his offer")
	sim.story.mark_dialogue_seen(SimStory.OFFER_DIALOGUE)
	_assert(sim.story.is_buyout_open(), "the offer can be read again after that")
	for sold: bool in [true, false]:
		var s := _story_sim()
		var result := s.story.accept_buyout(12000.0) if sold else s.story.trigger_council_vote()
		_assert(letter.search(str(result)) == null, "the ending result has no letter text")
		_assert(not s.story.is_buyout_open(), "nothing to sell after the ending")


func _test_chapter_info() -> void:
	var sim := _story_sim()
	var info := sim.quests.chapter_info()
	_assert(str(info["label"]) == "Prologue" and int(info["step"]) == 1 and int(info["total"]) >= 5, "a new game is at step 1 of the Prologue (%s)" % str(info))
	for id in SimQuests.CHAPTERS:
		_assert(SimQuests.CHAPTER_NAMES.has(id) and not sim.quests.chapter_steps(id).is_empty(), "%s has a name and steps" % id)
	var bare := HarborSim.new(3)
	_assert(bare.quests.chapter_info().is_empty(), "a harbor without a story shows no chapter")


func _test_quests_end() -> void:
	for sold: bool in [true, false]:
		var sim := _story_sim()
		sim.quests.refresh_board(true)
		var offers := sim.quests.get_side_quests("available").filter(func(q: Dictionary) -> bool: return str(q["type"]) == "request")
		_assert(not offers.is_empty() and bool(sim.quests.accept_side_quest(str(offers[0]["id"]))["ok"]), "a request is running before the ending")
		if sold:
			sim.story.accept_buyout(12000.0)
		else:
			sim.story.trigger_council_vote()
		_assert(sim.quests.get_quests_by_type("", "active").is_empty(), "no quest is open after the ending")
		_assert(sim.quests.get_board_offers().is_empty(), "the Notice Board is empty after the ending")
		_assert(sim.quests.locked_side_quest_count() == 0, "no side quest waits for a later chapter")
		_assert(sim.quests.chapter_info().is_empty(), "no chapter runs after the ending")
		for i in 16:
			sim.tick_day()
		_assert(sim.quests.get_board_offers().is_empty() and sim.quests.get_quests_by_type("", "active").is_empty(), "nothing new turns up in the weeks after")
		_assert(not sim.quests.activate_quest("ch1_01_lights_in_cafe") and sim.quests.get_quests_by_type("story", "active").is_empty(), "story steps stay shut")
		# An older save with quests still open is cleaned up when it loads.
		var data := sim.to_dict()
		((data["modules"] as Dictionary)["quests"] as Dictionary)["quest_states"] = {"pro_01_catch_three": {"id": "pro_01_catch_three", "state": "active", "progress": {}, "accepted_day": 0, "deadline_day": 0, "data": {}}}
		var loaded := HarborSim.new(3)
		loaded.from_dict(data)
		_assert(loaded.quests.get_quests_by_type("", "active").is_empty(), "an old save closes its quests on load")


func _test_unlock_texts() -> void:
	var sim := HarborSim.new(3)
	for def in sim.unlocks.defs:
		var gives := str(def.get("gives", ""))
		_assert(gives.length() >= 10 and gives.length() <= 60, "%s says what it gives" % str(def["id"]))


func _test_shopping() -> void:
	var sim := HarborSim.new(5)
	sim.autosave_enabled = false
	sim.company.reputation = 2.0
	sim.town.set_project_open("pella_cafe", true)
	_assert(sim.kitchen.stock_for("pan_herring", 0) == {"best": 0, "need": 3, "poor": false}, "an empty store holds none of three")
	_assert(not sim.kitchen.is_ready("pan_herring"), "not ready without fish")
	var spot := sim.kitchen.where_to_catch("pan_herring", 0)
	_assert(str(spot.get("ground", "")) == "Harbor Shallows", "the kitchen says where herring lives (%s)" % str(spot))
	_crate(sim, "herring", 2, "D")
	_assert(bool(sim.kitchen.stock_for("pan_herring", 0)["poor"]), "a poor grade is told apart from no fish")
	_crate(sim, "herring", 2, "B")
	_assert(int(sim.kitchen.stock_for("pan_herring", 0)["best"]) == 2, "two of three")
	_crate(sim, "herring", 3, "A")
	_assert(sim.kitchen.is_ready("pan_herring"), "ready with three good fish")


func _crate(sim: HarborSim, species_id: String, qty: int, grade: String) -> void:
	var sp := sim.species_db.get_by_id(species_id)
	sim.home.inventory.cold_store.append({
		"id": sim.next_id(), "species_id": species_id, "species_name": str(sp["name"]), "qty": qty,
		"weight_kg": float(sp["base_weight_kg"]) * qty, "grade": grade, "morph": "", "days_in_store": 0, "days_until_spoil": 5,
		"base_price": int(sp["base_price"]), "hand_caught": false, "alive": false, "cost_basis": 0.0,
	})


func _test_scene() -> void:
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate() as Node3D
	root.add_child(scene)
	current_scene = scene
	await _frames(4)
	var hud := scene.get("_harbor_hud") as HarborHUD
	var sim := scene.get("sim") as HarborSim
	sim.autosave_enabled = false
	sim.story.begin_new_game(false)
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, -1)
	hud.refresh()
	await _frames(2)
	var line := hud.find_child("TrackerChapter", true, false) as Label
	_assert(line != null and line.text.contains("Prologue"), "the quest card names the chapter")

	# Pause: the clock of the world and every particle cloud stand still.
	if hud.is_clock_stopped():
		hud.toggle_pause()
	await _frames(3)
	var before := WorldTime.seconds
	await _frames(3)
	_assert(not WorldTime.frozen and WorldTime.seconds > before, "world time runs while the clock runs")
	hud.toggle_pause()
	await _frames(3)
	before = WorldTime.seconds
	var gulls := scene.find_child("TownSet", true, false)
	var life := float(gulls.get("_life_time")) if gulls != null else 0.0
	await _frames(5)
	_assert(WorldTime.frozen and is_equal_approx(WorldTime.seconds, before), "the sea stands still while paused")
	_assert(gulls == null or is_equal_approx(float(gulls.get("_life_time")), life), "smoke and gulls stand still while paused")
	for cloud in scene.find_children("*", "CPUParticles3D", true, false):
		_assert((cloud as CPUParticles3D).speed_scale == 0.0, "%s stands still while paused" % cloud.name)
	hud.toggle_pause()
	await _frames(3)
	_assert(not WorldTime.frozen and WorldTime.seconds > before, "the world moves on after the pause")

	# The kitchen: a missing dish has one button that leads to the fish.
	sim.story.mark_dialogue_seen(TownPanel.KITCHEN_TALK)
	sim.company.reputation = 2.0
	sim.town.set_project_open("pella_cafe", true)
	sim.home.inventory.cold_store.clear()
	hud.open_panel("town")
	var town := hud.get_panel("town") as TownPanel
	town.set_tab("kitchen")
	await _frames(2)
	_assert(town.find_child("KitchenSteps", true, false) != null, "the steps show before the first dish")
	_assert(town.find_child("Shelf_missing", true, false) != null and town.find_child("Shelf_ready", true, false) == null, "dishes sit under what they lack")
	(town.find_child("Pick_pan_herring", true, false) as Button).pressed.emit()
	await _frames(2)
	_assert(town.find_child("KitchenGoFish", true, false) != null and town.find_child("Cook_hand", true, false) == null, "a dish without fish leads to the water")
	_crate(sim, "herring", 4, "A")
	town.refresh()
	await _frames(2)
	var cook := town.find_child("Cook_hand", true, false) as Button
	_assert(town.find_child("Shelf_ready", true, false) != null and cook != null and not cook.disabled, "with the fish there it can be cooked")

	# After the ending the journal says so.
	hud.open_panel("quests")
	sim.story.trigger_council_vote()
	await _frames(2)
	hud.get_modal().visible = false
	hud.get_panel("quests").refresh()
	await _frames(2)
	_assert(hud.get_panel("quests").find_child("StoryTold", true, false) != null, "the journal says the story is told")
	scene.queue_free()
	await _frames(3)
	_assert(not WorldTime.frozen, "leaving the harbor frees the world clock")

extends SceneTree
## A different day every day (#300).

var _failures: Array[String] = []
var _checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)
		printerr("FAIL: ", what)


func _run() -> void:
	SaveGame.save_dir = "user://verify_m38_saves"
	_test_days()
	_test_effects()
	_test_save()
	await _test_in_the_harbor()
	print("verify_m38_today: %d checks, %d failures" % [_checks, _failures.size()])
	root.get_node("App").call("quit", 1 if not _failures.is_empty() else 0)


func _sim(p_seed: int = 7) -> HarborSim:
	var sim := HarborSim.new(p_seed)
	sim.autosave_enabled = false
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	return sim


func _test_days() -> void:
	for p_seed in [3, 11, 42]:
		var sim := _sim(p_seed)
		var last: Dictionary = {}
		var kinds: Dictionary = {}
		var letters := 0
		for i in 60:
			var id := sim.today.happening
			_assert(id != "" and sim.today.line() != "", "seed %d day %d has something of its own" % [p_seed, i])
			_assert(sim.today.open_things().size() >= SimToday.SMALL_FINDS, "seed %d day %d has things to do on foot" % [p_seed, i])
			_assert(not last.has(id) or i - int(last[id]) >= SimToday.REST_DAYS, "%s does not come back within a week" % id)
			_assert(not sim.today.line().contains("%s"), "the line is whole: %s" % sim.today.line())
			last[id] = i
			kinds[str(sim.today.current()["kind"])] = true
			var spots: Dictionary = {}
			for t in sim.today.open_things():
				_assert(not spots.has(str(t["at"])), "two things never share a spot")
				spots[str(t["at"])] = true
				if t.has("letter"):
					_assert(int(t["letter"]) == letters, "the letters come in order")
					sim.today.take(str(t["id"]))
					letters += 1
			if i % 9 == 4:
				sim.home.inventory.discovered_species["cod"] = true
			sim.tick_day()
		_assert(letters == (sim.today.rules["letters"] as Array).size(), "every letter turns up in 60 days (%d)" % letters)
		_assert(kinds.size() == 5, "all kinds of day turn up (%s)" % str(kinds.keys()))


func _test_effects() -> void:
	var sim := _sim()
	sim.today.happening = "wedding"
	sim.today.species = "cod"
	sim.home.inventory.cold_store.append({"id": 9001, "species_id": "cod", "species_name": "Cod", "qty": 2, "grade": "B", "weight_kg": 2.0, "base_price": 10.0, "days_in_grade": 0})
	var up := float(sim.market.best_buyer(9001)["net"])
	sim.today.happening = "glass_sea"
	sim.today.species = ""
	var plain := float(sim.market.best_buyer(9001)["net"])
	_assert(up > plain * 1.2, "a wedding pays more ($%.0f, else $%.0f)" % [up, plain])
	_assert(float(sim.today.water()["luck"]) > 1.0, "a still sea is good for rare fish")
	sim.today.happening = "shoal_herring"
	sim.today.species = "herring"
	var counts: Dictionary = {}
	for boost: bool in [false, true]:
		var n := 0
		for i in 20:
			var rng := RandomNumberGenerator.new()
			rng.seed = i
			var pond := FishPond.new()
			var w := sim.today.water() if boost else {"species": "", "boost": 1.0}
			pond.setup(sim.species_db, {"ground": "harbor_shallows", "bands": ["shallow"], "season": "spring", "shoal_species": w["species"], "shoal_boost": w["boost"]}, rng)
			for s: Dictionary in pond.schools:
				n += 1 if str(s["species_id"]) == "herring" else 0
		counts[boost] = n
	_assert(int(counts[true]) > int(counts[false]) * 2, "a shoal fills the water (%s)" % str(counts))
	for def in sim.today.defs:
		if str(def["kind"]) == "visitor":
			sim.today.happening = str(def["id"])
			sim.today.things = [{"id": "today:0:0", "at": [0, 0], "prop": "person:" + str(def["model"]), "thing": str(def["who"]), "n": 0}] as Array[Dictionary]
			_assert(CharacterLook.has_look(str(def["model"])) and ResourceLoader.exists(CharacterLook.portrait_path(str(def["model"]))), "%s has a face" % def["id"])
			sim.today.take("today:0:0")
			var lines: Array = sim.story.get_dialogue(SimTalk.TALK_ID)["lines"]
			_assert(sim.today.things.size() == 1, "the visitor waits for an answer")
			sim.story.apply_effects(((lines[0]["choices"] as Array)[1] as Dictionary)["effects"])
			_assert(sim.today.things.is_empty(), "%s goes home after the talk" % def["id"])
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, 2)
	_assert(sim.today.line() == "" and sim.today.open_things().is_empty(), "the first day belongs to Gunnar")


func _test_save() -> void:
	var sim := _sim()
	for i in 5:
		sim.tick_day()
	sim.today.take(str(sim.today.things[-1]["id"]))
	var copy := HarborSim.new(99)
	copy.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())) as Dictionary)
	_assert(copy.today.happening == sim.today.happening and copy.today.things.size() == sim.today.things.size(), "today is saved")
	copy.tick_day()
	sim.tick_day()
	_assert(copy.today.happening == sim.today.happening, "and tomorrow is the same tomorrow")


func _test_in_the_harbor() -> void:
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await create_timer(0.4).timeout
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	var walk: HarborWalk = scene.get_walk()
	for raw: Array in (sim.today.rules["spots"] as Array) + (sim.today.rules["visitor_spots"] as Array):
		var want := Vector2(float(raw[0]), float(raw[1]))
		var at := walk.map.nearest_stand(want.x, want.y, 3.0)
		_assert(at != Vector2.INF and at.distance_to(want) < 0.8 and not walk.map.route(HarborWalk.START, at).is_empty(), "%s can be walked to (nearest %s)" % [want, at])
	# Every thing there is has a shape.
	var all: Array[Dictionary] = []
	for list: Array in [sim.today.rules["small"]] + sim.today.defs.map(func(d: Dictionary) -> Array: return d.get("things", [])):
		for t: Dictionary in list:
			all.append({"id": "x%d" % all.size(), "at": [-0.6, -12.2], "prop": t["prop"], "thing": t["thing"]})
	walk.finds.show_things(all)
	_assert(walk.finds.list().size() == all.size(), "all %d things can be built" % all.size())
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, HarborGuide.FINISHED)
	await create_timer(0.1).timeout
	_assert(walk.finds.list().size() == sim.today.open_things().size(), "today's things lie about")
	var small := walk.finds.list().filter(func(t: Dictionary) -> bool: return str(t["id"]).get_slice(":", 2).to_int() in [10, 11])
	var before := walk.finds.list().size()
	walk.use(small[0])
	await create_timer(0.1).timeout
	_assert(walk.finds.list().size() == before - 1, "picking one up takes it away")
	scene.queue_free()
	await process_frame

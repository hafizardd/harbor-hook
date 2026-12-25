extends SceneTree
## Seasons in the harbors (#116): the land, the decorations, the festival days,
## a new year, loading and coming back from a branch.

const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
const MAX_EXTRA_NODES := 6 # a season is a mesh and a cloth, the festival one more of each

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0
var _scene: Node
var _sim: HarborSim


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


func _dressing(harbor_id: String = "skarra") -> SeasonDressing:
	return (_scene.get("_season_dressings") as Dictionary)[harbor_id] as SeasonDressing


func _visible_groups(d: SeasonDressing) -> String:
	var out := PackedStringArray()
	for c in d.get_children():
		if (c as Node3D).visible:
			out.append(str(c.name).to_lower())
	return ",".join(out)


func _set_date(season: int, day: int) -> void:
	_sim.calendar.season_index = season
	_sim.calendar.day_of_season = day
	_scene.call("_sync_season")


## One real day through the sim, with the events of the day put away.
func _next_day() -> void:
	_sim.pending_event = {}
	_sim.tick_day()
	_sim.pending_event = {}


func _run() -> void:
	SaveGame.save_dir = "user://verify_m25_saves"
	_test_paint()
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(4)
	_sim = _scene.get("sim")
	_sim.autosave_enabled = false
	_sim.unlocks.open_all()
	(_scene.get_node("HUD/HarborHUD") as HarborHUD).set_speed(0)
	_test_dates()
	await _test_days_roll()
	_test_flowers_and_drift()
	await _test_load()
	await _test_branches()
	_test_glow()
	print("verify_m25_seasons: %d checks, %d failures" % [_checks, _failures.size()])
	root.get_node("App").call("quit", 1 if not _failures.is_empty() else 0)


## The stand-in material keeps the look of the original and leaves the rest alone.
func _test_paint() -> void:
	var top := Node3D.new()
	var mats: Dictionary = {}
	for part: String in ["IslandSet", "GullBody", "Water", "Window", "Plain"]:
		var mi := MeshInstance3D.new()
		mi.name = part
		var m := HarborArt.batch_material(0.8)
		if part == "Water":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		elif part == "Window":
			m = WorldBatch.glow_material(0.3)
		mi.material_override = m
		mats[part] = m
		top.add_child(mi)
	var both := MeshInstance3D.new()
	both.name = "Leaf"
	var leaf := HarborArt.batch_material()
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	both.material_override = leaf
	top.add_child(both)
	_assert(SeasonPaint.paint(top) == 4, "island, window, plain and leaf are painted")
	var island := (top.get_node("IslandSet") as MeshInstance3D).material_override as ShaderMaterial
	_assert(island != null and float(island.get_shader_parameter("plants")) == 1.0, "the island's greens follow the season")
	_assert(is_equal_approx(float(island.get_shader_parameter("rough")), 0.8), "roughness is kept")
	var plain := (top.get_node("Plain") as MeshInstance3D).material_override as ShaderMaterial
	_assert(plain != null and float(plain.get_shader_parameter("plants")) == 0.0, "painted wood keeps its green")
	_assert((top.get_node("GullBody") as MeshInstance3D).material_override == mats["GullBody"], "no snow on a gull")
	_assert((top.get_node("Water") as MeshInstance3D).material_override == mats["Water"], "see-through things keep their material")
	_assert((both.material_override as ShaderMaterial).shader != plain.shader, "a leaf is drawn from both sides")
	var window := (top.get_node("Window") as MeshInstance3D).material_override as ShaderMaterial
	SeasonPaint.set_glow(mats["Window"], 1.7)
	_assert(is_equal_approx(float(window.get_shader_parameter("glow_energy")), 1.7), "windows still light up at night")
	_assert(SeasonPaint.paint(top) == 0, "painting twice changes nothing")
	top.free()


func _test_dates() -> void:
	for s in 4:
		for day: int in [1, 30]:
			_set_date(s, day)
			_assert(_visible_groups(_dressing()) == SEASONS[s], "%s day %d shows only its own things" % [SEASONS[s], day])
	for row: Array in [[9, false], [10, true], [15, true], [16, true], [17, false]]:
		_set_date(2, int(row[0]))
		_assert(("festival" in _visible_groups(_dressing())) == bool(row[1]), "festival lanterns on autumn day %d: %s" % [row[0], row[1]])
	_set_date(1, 15)
	_assert(_visible_groups(_dressing()) == "summer", "the festival is only in autumn")
	var nodes := 0
	for g in _dressing().get_children():
		_assert(g.get_child_count() <= 2, "%s is at most two draws" % g.name)
		nodes += g.get_child_count() if (g as Node3D).visible else 0
	_assert(nodes <= MAX_EXTRA_NODES, "few extra draws")
	_assert(_dressing().get_child_count() == 5, "each season is built once")


func _test_days_roll() -> void:
	_set_date(3, 30)
	var year := _sim.calendar.year
	_next_day()
	await _frames(1)
	_assert(_sim.calendar.year == year + 1 and _sim.get_season() == "spring", "a new year starts in spring")
	_assert(_visible_groups(_dressing()) == "spring", "winter things are put away on the first day")
	_set_date(2, 9)
	_next_day()
	_assert("festival" in _visible_groups(_dressing()), "the lanterns go up on day 10")


func _test_flowers_and_drift() -> void:
	var flowers := (_scene.get("_set") as Node).find_child("Wildflowers", true, false) as MultiMeshInstance3D
	var vfx := _scene.get("_weather_vfx") as WeatherVFX
	vfx.setup(false)
	_set_date(1, 5)
	var full := flowers.multimesh.visible_instance_count
	_assert(flowers.visible and full > 0, "summer has flowers")
	_set_date(2, 5)
	_assert(flowers.visible and flowers.multimesh.visible_instance_count < full, "fewer flowers in autumn")
	_set_date(3, 5)
	_assert(not flowers.visible, "no flowers in the snow")
	_set_date(0, 5)
	_assert(flowers.visible and flowers.multimesh.visible_instance_count == full, "they are all back in spring")
	var own := WeatherVFX.new()
	root.add_child(own)
	own.setup(false)
	own.set_season("winter")
	_assert(own.is_drift_emitting(), "snow falls in winter")
	own.apply_weather(0.8, 0.0, Vector2(1, 0))
	_assert(own.is_drift_emitting() and own.is_rain_emitting(), "winter rain falls as sleet")
	own.set_season("autumn")
	_assert(not own.is_drift_emitting() and own.is_rain_emitting(), "no leaves while it rains")
	own.apply_weather(0.0, 0.0, Vector2.ZERO)
	own.set_season("summer")
	_assert(not own.is_drift_emitting(), "clear summer air")
	own.free()
	var low := WeatherVFX.new()
	root.add_child(low)
	low.setup(true)
	low.set_season("winter")
	_assert(not low.is_drift_emitting(), "low effects skips the snowfall")
	low.free()


func _test_load() -> void:
	for s in 4:
		_set_date(s, 12)
		var data := _sim.to_dict()
		_set_date((s + 2) % 4, 3)
		_sim.from_dict(data)
		_scene.call("_on_harbor_loaded")
		await _frames(1)
		_assert(SEASONS[s] in _visible_groups(_dressing()) and not SEASONS[(s + 2) % 4] in _visible_groups(_dressing()), "loading a %s save dresses for it" % SEASONS[s])


func _test_branches() -> void:
	_sim.company.money = 90000.0
	_sim.company.reputation = 5.0
	for id: String in ["saltbridge", "kestrel_rock"]:
		_sim.branches.unlock_branch(id)
		_set_date(0, 4)
		_sim.set_view_harbor(id)
		await _frames(2)
		_assert(_visible_groups(_dressing(id)) == "spring", "%s is dressed on arrival" % id)
		var painted := 0
		for n in (_scene.get("_branch") as BranchDiorama).scenery.find_children("*", "GeometryInstance3D", true, false):
			var m := (n as GeometryInstance3D).material_override as ShaderMaterial
			if m != null and m.get_shader_parameter("plants") != null:
				painted += 1
		_assert(painted >= 6, "%s land follows the season (%d meshes)" % [id, painted])
		# The season turns while you are away from home.
		_set_date(3, 1)
		_assert(_visible_groups(_dressing(id)) == "winter", "%s changes while you are there" % id)
		_assert(_visible_groups(_dressing()) != "winter", "home waits until it is seen")
		_sim.set_view_harbor("skarra")
		await _frames(1)
		_assert(_visible_groups(_dressing()) == "winter", "home caught up after %s" % id)


## The string lights brighten with the lamps.
func _test_glow() -> void:
	_set_date(3, 5)
	var tod := _scene.get("_time_of_day") as TimeOfDay
	var lights := (_dressing().get_node("Winter/Things") as MeshInstance3D).material_override as StandardMaterial3D
	tod.set_time(0.45)
	var day := lights.emission_energy_multiplier
	tod.set_time(0.9)
	_assert(lights.emission_energy_multiplier > day + 1.0, "string lights shine at night")

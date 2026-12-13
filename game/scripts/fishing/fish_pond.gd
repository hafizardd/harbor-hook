class_name FishPond
extends RefCounted
## All fish in view (no nodes): spawn table, schools that move together,
## spooking, and which fish holds the lure. Also feeds water-reading clues.

var agents: Array[FishAgent] = []
var schools: Array[Dictionary] = []
var region: Rect2 = Rect2(-5.0, 9.5, 19.0, 14.0) # x, z, w, d of open water
var target_count: int = 18
var max_depth: float = 2.0

var _db: SpeciesDB
var _rng: RandomNumberGenerator
var _pool: Array[Dictionary] = []
var _respawn_t: float = 0.0


func setup(db: SpeciesDB, config: Dictionary, rng: RandomNumberGenerator) -> void:
	_db = db
	_rng = rng
	region = config.get("region", region)
	target_count = int(config.get("fish_count", target_count))
	max_depth = float(config.get("max_depth", max_depth))
	var bands: Array = config.get("bands", ["shallow"])
	var season := str(config.get("season", ""))
	_pool.clear()
	for b in bands:
		var list := db.filter(str(b), season, true)
		if list.is_empty():
			list = db.filter(str(b), "", true)
		_pool.append_array(list)
	agents.clear()
	schools.clear()
	var guard := 0
	while agents.size() < target_count and not _pool.is_empty() and guard < 100:
		guard += 1
		_spawn_school()


## Weighted towards common, small fish: weight ~ 1 / difficulty.
func _pick_species() -> Dictionary:
	var total := 0.0
	for sp in _pool:
		total += 1.0 / maxf(float(sp.get("difficulty", 0.5)), 0.15)
	var roll := _rng.randf() * total
	for sp in _pool:
		roll -= 1.0 / maxf(float(sp.get("difficulty", 0.5)), 0.15)
		if roll <= 0.0:
			return sp
	return _pool.back()


func _spawn_school() -> void:
	var sp := _pick_species()
	var size := clampi(int(sp.get("school_size", 1)), 1, maxi(1, target_count - agents.size()))
	var center := Vector3(
		_rng.randf_range(region.position.x + 1.0, region.end.x - 1.0), 0.0,
		_rng.randf_range(region.position.y + 1.0, region.end.y - 1.0))
	var school := {"center": center, "target": center, "members": size, "species_id": str(sp["id"])}
	schools.append(school)
	var dr: Vector2 = FishAgent.DEPTH_RANGE.get(str(sp.get("depth_band", "shallow")), Vector2(0.4, 1.8))
	for i in range(size):
		var w := float(sp.get("base_weight_kg", 1.0)) * _rng.randf_range(0.75, 1.35)
		var a := FishAgent.new(sp, snappedf(w, 0.01))
		a.school = school
		a.offset = Vector3(_rng.randf_range(-0.9, 0.9), 0.0, _rng.randf_range(-0.9, 0.9)) * (1.0 if size > 1 else 0.0)
		a.home_depth = minf(_rng.randf_range(dr.x, dr.y), maxf(max_depth - 0.2, 0.3))
		a.pos = Vector3(center.x + a.offset.x, -a.home_depth, center.z + a.offset.z)
		a.heading = Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)).normalized()
		agents.append(a)


## Returns events: [{type: "nibble" | "bite" | "spit", agent: FishAgent}].
func update(delta: float, lure: Dictionary) -> Array[Dictionary]:
	_move_schools(delta)
	var events: Array[Dictionary] = []
	var holder := lure_holder()
	for a in agents:
		if a.state == FishAgent.State.HOOKED or a.state == FishAgent.State.GONE:
			continue
		var can_bite := holder == null or holder == a
		var ev := a.update(delta, lure, can_bite, _rng)
		if ev != "":
			events.append({"type": ev, "agent": a})
			if ev == "nibble":
				holder = a
			elif ev == "spit":
				_spook_school(a, a.pos)
		_keep_in_region(a)
	_respawn_t -= delta
	if _respawn_t <= 0.0:
		_respawn_t = 4.0
		_cull_and_respawn()
	return events


## The fish that is nibbling or biting the lure, if any.
func lure_holder() -> FishAgent:
	for a in agents:
		if a.state == FishAgent.State.NIBBLE or a.state == FishAgent.State.BITE:
			return a
	return null


## A lure landing near fish may spook them (and their school).
## Returns how many fish fled.
func splash(at: Vector3, strength: float = 1.0) -> int:
	var fled := 0
	for a in agents:
		if a.state in [FishAgent.State.HOOKED, FishAgent.State.GONE, FishAgent.State.FLEE]:
			continue
		var d := Vector2(a.pos.x - at.x, a.pos.z - at.z).length()
		var radius := (0.9 + float(a.species.get("spook", 0.5)) * 1.4) * strength
		# Deep fish notice a splash less.
		radius *= clampf(1.2 - (-a.pos.y) * 0.15, 0.4, 1.2)
		if d < radius:
			fled += _spook_school(a, at)
	return fled


func _spook_school(a: FishAgent, from: Vector3) -> int:
	var n := 0
	for other in agents:
		if other.school == a.school and other.state not in [FishAgent.State.HOOKED, FishAgent.State.GONE, FishAgent.State.FLEE]:
			other.flee_from(from)
			n += 1
	return n


func hook(a: FishAgent) -> void:
	a.set_state(FishAgent.State.HOOKED)
	a.interest = 0.0


## Hooked fish was landed or lost: take it out of the pond.
func remove(a: FishAgent) -> void:
	a.set_state(FishAgent.State.GONE)
	agents.erase(a)
	a.school["members"] = int(a.school.get("members", 1)) - 1


## Strongest clue spots for the water-reading layer: school centres with
## species and depth (deep schools give weaker clues).
func clue_points() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in schools:
		if int(s.get("members", 0)) <= 0:
			continue
		var c: Vector3 = s["center"]
		out.append({"pos": c, "species_id": s.get("species_id", ""), "size": int(s["members"])})
	return out


func _move_schools(delta: float) -> void:
	for s in schools:
		var c: Vector3 = s["center"]
		var t: Vector3 = s["target"]
		if c.distance_to(t) < 0.5:
			s["target"] = Vector3(
				clampf(c.x + _rng.randf_range(-4.0, 4.0), region.position.x + 1.0, region.end.x - 1.0), 0.0,
				clampf(c.z + _rng.randf_range(-4.0, 4.0), region.position.y + 1.0, region.end.y - 1.0))
		else:
			s["center"] = c.move_toward(t, 0.45 * delta)


func _keep_in_region(a: FishAgent) -> void:
	if a.state == FishAgent.State.FLEE:
		var out := a.pos.x < region.position.x - 3.0 or a.pos.x > region.end.x + 3.0 or a.pos.z > region.end.y + 3.0 or a.pos.z < region.position.y - 1.0
		if out:
			a.pos.x = clampf(a.pos.x, region.position.x - 3.0, region.end.x + 3.0)
			a.pos.z = clampf(a.pos.z, region.position.y - 1.0, region.end.y + 3.0)
		return
	a.pos.x = clampf(a.pos.x, region.position.x, region.end.x)
	a.pos.z = clampf(a.pos.z, region.position.y, region.end.y)


func _cull_and_respawn() -> void:
	var live := 0
	for s in schools.duplicate():
		if int(s.get("members", 0)) <= 0:
			schools.erase(s)
	for a in agents:
		if a.state != FishAgent.State.GONE:
			live += 1
	if live < target_count - 2 and not _pool.is_empty():
		_spawn_school()

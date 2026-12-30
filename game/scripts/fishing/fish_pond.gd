class_name FishPond
extends RefCounted
## All fish in view (no nodes): spawn table, schools that move together,
## spooking, and which fish holds the lure. Also feeds water-reading clues.

var agents: Array[FishAgent] = []
var schools: Array[Dictionary] = []
var region: Rect2 = Rect2(-5.0, 9.5, 19.0, 14.0) # x, z, w, d of open water
## Keep-out volume (boat hull / pier end) and rod-tip zone that non-hooked fish
## (including fleeing fish and their body length) never enter (#169).
var exclusion_rect: Rect2 = Rect2()
var rod_keepout_center: Vector2 = Vector2.ZERO
var rod_keepout_radius: float = 0.0
var target_count: int = 18
var max_depth: float = 2.0
## Instinct perks (M10): rare spawn/morph luck, notice range, line stealth.
var rare_luck: float = 1.0
var notice_radius_mult: float = 1.0
var stealth: float = 0.0
## M14 weather & ecology multipliers.
var weather_likes: Dictionary = {}
var weather_dislikes: Dictionary = {}
var weather_state: String = "clear"
var ecology_size_mult: float = 1.0
var ecology_rare_mult: float = 1.0
var absent_species: Array[String] = []
## Legend Seeker perk: one revealed legendary feeding clue, if any.
var legend_clue: Dictionary = {}

## Bubbling patches that drift around: fish gather there, notice the lure from
## farther away and bite faster. {pos, target, life}
var hot_spots: Array[Dictionary] = []
var time_of_day: String = "day"

var _hot_rng := RandomNumberGenerator.new() # its own stream, so spawns stay put
var _db: SpeciesDB
var _rng: RandomNumberGenerator
var _pool: Array[Dictionary] = []
var _respawn_t: float = 0.0
var _next_school_id: int = 1

const MAX_BIRD_FLOCKS: int = 2
const HOT_RADIUS: float = 2.4
const HOT_SPEED: float = 0.4
const HOT_LIFE := Vector2(28.0, 45.0)
const HOT_APPEAL: float = 1.35
const HOT_REACH: float = 1.3
const HOT_PULL: float = 0.5 # chance that a school heads for a hot spot next
const LIKED_WEATHER: float = 1.25
const DISLIKED_WEATHER: float = 0.8
const RIGHT_TIME: float = 1.35
const WRONG_TIME: float = 0.6
const RARITY_SPAWN_WEIGHT := {
	"common": 6.2,
	"uncommon": 2.6,
	"rare": 0.72,
	"epic": 0.35,
	"legendary": 0.15,
}
## Occasional surprise visitors from outside a ground's checklist (Year-1 rare/uncommon odds).
const VISITOR_WEIGHT: float = 0.55
## Multiplier when the player's equipped lure matches a non-common species' favorite lures.
const LURE_MATCH_WEIGHT: float = 1.25
## How strongly rare_luck also boosts uncommon fish (rare/epic get the full multiplier).
const UNCOMMON_LUCK_SHARE: float = 0.35

var active_lure_id: String = ""
var _visitor_ids: Dictionary = {}
## Today's shoal (#300): this species comes that many times as often.
var shoal_species: String = ""
var shoal_boost: float = 1.0


func setup(db: SpeciesDB, config: Dictionary, rng: RandomNumberGenerator) -> void:
	_db = db
	_rng = rng
	region = config.get("region", region)
	exclusion_rect = config.get("exclusion_rect", Rect2())
	rod_keepout_center = config.get("rod_keepout_center", Vector2.ZERO)
	rod_keepout_radius = float(config.get("rod_keepout_radius", 0.0))
	target_count = int(config.get("fish_count", target_count))
	max_depth = float(config.get("max_depth", max_depth))
	rare_luck = maxf(1.0, float(config.get("rare_luck", 1.0)))
	shoal_species = str(config.get("shoal_species", ""))
	shoal_boost = float(config.get("shoal_boost", 1.0))
	active_lure_id = str(config.get("active_lure_id", ""))
	notice_radius_mult = maxf(1.0, float(config.get("notice_radius_mult", 1.0)))
	stealth = clampf(float(config.get("stealth", 0.0)), 0.0, 0.8)
	weather_state = str(config.get("weather", "clear"))
	time_of_day = str(config.get("time_of_day", "day"))
	var raw_wl: Variant = config.get("weather_likes", {})
	weather_likes = (raw_wl as Dictionary).duplicate(true) if typeof(raw_wl) == TYPE_DICTIONARY else {}
	var raw_wd: Variant = config.get("weather_dislikes", {})
	weather_dislikes = (raw_wd as Dictionary).duplicate(true) if typeof(raw_wd) == TYPE_DICTIONARY else {}
	ecology_size_mult = clampf(float(config.get("ecology_size_mult", 1.0)), 0.5, 1.2)
	ecology_rare_mult = clampf(float(config.get("ecology_rare_mult", 1.0)), 0.1, 1.5)
	absent_species.clear()
	var raw_abs: Variant = config.get("absent_species", [])
	if typeof(raw_abs) == TYPE_ARRAY:
		for item: Variant in raw_abs:
			absent_species.append(str(item))
	legend_clue = config.get("legend_clue", {}).duplicate(true) if typeof(config.get("legend_clue", {})) == TYPE_DICTIONARY else {}
	if not legend_clue.is_empty() and not legend_clue.has("pos"):
		legend_clue["pos"] = Vector3(region.position.x + 2.0, 0.0, region.end.y - 2.0)
	var bands: Array = config.get("bands", ["shallow"])
	var season := str(config.get("season", ""))
	var ground_id := str(config.get("ground", ""))
	_pool.clear()
	if ground_id != "":
		_pool = _ground_pool(ground_id, bands, season)
	else:
		for b in bands:
			var list := db.filter(str(b), season, true)
			if list.is_empty():
				list = db.filter(str(b), "", true)
			_pool.append_array(list)
	_setup_hot_spots(int(config.get("hot_spots", 2)))
	agents.clear()
	schools.clear()
	var guard := 0
	while agents.size() < target_count and not _pool.is_empty() and guard < 100:
		guard += 1
		_spawn_school()
	var legend_id := str(config.get("spawn_legend_id", config.get("debug_legend_id", "")))
	if legend_id != "" and _db != null:
		spawn_legend(legend_id)


## Weather this species likes (+1), dislikes (-1) or doesn't mind (0).
func weather_fit(species_id: String) -> int:
	var likes: Variant = weather_likes.get(species_id, [])
	if typeof(likes) == TYPE_ARRAY and (likes as Array).has(weather_state):
		return 1
	var dislikes: Variant = weather_dislikes.get(species_id, [])
	if typeof(dislikes) == TYPE_ARRAY and (dislikes as Array).has(weather_state):
		return -1
	return 0


## +1 at its hour, -1 outside it, 0 for fish that bite all day.
func time_fit(sp: Dictionary) -> int:
	var want := str(sp.get("time_of_day", "any"))
	if want == "any":
		return 0
	return 1 if want == time_of_day else -1


func activity_for(sp: Dictionary) -> float:
	var out := 1.0
	match weather_fit(str(sp.get("id", ""))):
		1:
			out *= LIKED_WEATHER
		-1:
			out *= DISLIKED_WEATHER
	match time_fit(sp):
		1:
			out *= RIGHT_TIME
		-1:
			out *= WRONG_TIME
	return out


func _setup_hot_spots(count: int) -> void:
	hot_spots.clear()
	_hot_rng.seed = hash(Loc.f("%d %s", [_rng.seed, region]))
	for i in maxi(0, count):
		hot_spots.append(_new_hot_spot())


func _hot_point() -> Vector3:
	# The near two thirds of the water, so a starter rod reaches it.
	return Vector3(
		_hot_rng.randf_range(region.position.x + 2.0, region.end.x - 2.0), 0.0,
		_hot_rng.randf_range(region.position.y + 1.5, region.position.y + region.size.y * 0.66))


func _new_hot_spot() -> Dictionary:
	return {"pos": _hot_point(), "target": _hot_point(), "life": _hot_rng.randf_range(HOT_LIFE.x, HOT_LIFE.y)}


func _move_hot_spots(delta: float) -> void:
	for i in hot_spots.size():
		var h := hot_spots[i]
		h["life"] = float(h["life"]) - delta
		if float(h["life"]) <= 0.0:
			hot_spots[i] = _new_hot_spot()
			continue
		var pos: Vector3 = h["pos"]
		var target: Vector3 = h["target"]
		if pos.distance_to(target) < 0.3:
			h["target"] = _hot_point()
		h["pos"] = pos.move_toward(target, HOT_SPEED * delta)


func in_hot_spot(at: Vector3) -> bool:
	for h in hot_spots:
		var pos: Vector3 = h["pos"]
		if Vector2(pos.x - at.x, pos.z - at.z).length() <= HOT_RADIUS:
			return true
	return false


## The keenest fish that has noticed the lure, if any.
func keenest_follower() -> FishAgent:
	var best: FishAgent = null
	for a in agents:
		if a.is_interested() and (best == null or a.interest > best.interest):
			best = a
	return best


func nearest_to(at: Vector3, radius: float) -> FishAgent:
	var best: FishAgent = null
	var best_d := radius
	for a in agents:
		if a.state in [FishAgent.State.HOOKED, FishAgent.State.GONE, FishAgent.State.FLEE]:
			continue
		var d := Vector2(a.pos.x - at.x, a.pos.z - at.z).length()
		if d <= best_d:
			best = a
			best_d = d
	return best


## Spawns one named legendary fish into the pond and binds its golden ripple clue (M15 #86).
func spawn_legend(legend_id: String) -> FishAgent:
	if _db == null:
		return null
	var sp := _db.get_by_id(legend_id)
	if sp.is_empty() or not SpeciesDB.is_legendary(sp):
		return null
	var center := Vector3(
		region.get_center().x,
		0.0,
		region.get_center().y
	)
	var school := {"id": _next_school_id, "center": center, "target": center, "members": 1, "species_id": legend_id, "legend": true}
	_next_school_id += 1
	schools.append(school)
	var length := snappedf(float(sp.get("base_length_cm", 120.0)), 0.1)
	var a := FishAgent.new(sp, float(sp.get("base_weight_kg", 10.0)))
	a.length_cm = length
	a.morph = "normal"
	a.notice_radius_mult = maxf(1.25, notice_radius_mult)
	a.school = school
	a.offset = Vector3.ZERO
	var dr: Vector2 = FishAgent.DEPTH_RANGE.get(str(sp.get("depth_band", "mid")), Vector2(0.5, 1.6))
	a.home_depth = minf(lerpf(dr.x, dr.y, 0.5), maxf(max_depth - 0.2, 0.4))
	a.pos = Vector3(center.x, -a.home_depth, center.z)
	a.heading = Vector3(1.0, 0.0, 0.0)
	agents.append(a)
	legend_clue = {
		"species_id": legend_id,
		"name": str(sp.get("name", legend_id)),
		"hint": str(sp.get("hint", "")),
		"band": str(sp.get("depth_band", "deep")),
		"pos": center,
	}
	return a


## The ground's catchable species in the session's bands and season, plus any
## species tagged with `visitor_grounds` for surprise encounters (#168) without
## altering the ground's Logbook checklist. Legends and locked lobster stay out.
func _ground_pool(ground_id: String, bands: Array, season: String) -> Array[Dictionary]:
	_visitor_ids.clear()
	var out: Array[Dictionary] = []
	var seen: Dictionary = {}
	for sp in _db.catchable_species(ground_id):
		var sp_id := str(sp.get("id", ""))
		if absent_species.has(sp_id):
			continue
		if not bands.is_empty() and not bands.has(str(sp.get("depth_band", ""))):
			continue
		var seasons: Array = sp.get("seasons", [])
		if season != "" and not seasons.is_empty() and not seasons.has(season):
			continue
		out.append(sp)
		seen[sp_id] = true
	if out.is_empty():
		out = _db.catchable_species(ground_id)
		for sp in out:
			seen[str(sp.get("id", ""))] = true
	for sp in _db.all_species():
		if not SpeciesDB.is_catchable(sp) or SpeciesDB.is_legendary(sp):
			continue
		var sp_id := str(sp.get("id", ""))
		if seen.has(sp_id) or absent_species.has(sp_id):
			continue
		var vgrounds: Variant = sp.get("visitor_grounds", [])
		if typeof(vgrounds) == TYPE_ARRAY and (vgrounds as Array).has(ground_id):
			out.append(sp)
			seen[sp_id] = true
			_visitor_ids[sp_id] = true
	return out


## Weighted by rarity: common fish appear most often, epic and legendary rarely.
func _pick_species() -> Dictionary:
	var total := 0.0
	for sp in _pool:
		total += _spawn_weight(sp)
	var roll := _rng.randf() * total
	for sp in _pool:
		roll -= _spawn_weight(sp)
		if roll <= 0.0:
			return sp
	return _pool.back()


func _spawn_weight(sp: Dictionary) -> float:
	var rarity := SpeciesDB.rarity_of(sp)
	var sp_id := str(sp.get("id", ""))
	var weight := float(RARITY_SPAWN_WEIGHT.get(rarity, 1.0))
	if _visitor_ids.has(sp_id):
		weight *= VISITOR_WEIGHT
	if sp_id == shoal_species:
		weight *= shoal_boost
	if rarity == "uncommon":
		weight *= 1.0 + (rare_luck - 1.0) * UNCOMMON_LUCK_SHARE
	elif rarity in ["rare", "epic"]:
		weight *= rare_luck * ecology_rare_mult
	if active_lure_id != "" and rarity in ["uncommon", "rare", "epic"]:
		var likes: Array = sp.get("lure_likes", [])
		if likes.has(active_lure_id) or (active_lure_id == "bait" and likes.has("bait_rig")):
			weight *= LURE_MATCH_WEIGHT
	match weather_fit(sp_id):
		1:
			weight *= 1.45
		-1:
			weight *= 0.55
	return weight


func _spawn_school() -> void:
	var sp := _pick_species()
	var size := clampi(int(sp.get("school_size", 1)), 1, maxi(1, target_count - agents.size()))
	var center := _safe_water_point(Vector3(
		_rng.randf_range(region.position.x + 1.0, region.end.x - 1.0), 0.0,
		_rng.randf_range(region.position.y + 1.0, region.end.y - 1.0)), 1.0)
	var school := {"id": _next_school_id, "center": center, "target": center, "members": size, "species_id": str(sp["id"])}
	_next_school_id += 1
	schools.append(school)
	var dr: Vector2 = FishAgent.DEPTH_RANGE.get(str(sp.get("depth_band", "shallow")), Vector2(0.4, 1.8))
	for i in range(size):
		var length := snappedf(CatchResult.roll_length(sp, _rng) * ecology_size_mult, 0.1)
		var a := FishAgent.new(sp, CatchResult.weight_for_length(sp, length))
		a.length_cm = length
		a.morph = CatchResult.roll_morph(_rng, rare_luck)
		a.notice_radius_mult = notice_radius_mult
		a.activity = activity_for(sp)
		a.school = school
		a.offset = Vector3(_rng.randf_range(-0.9, 0.9), 0.0, _rng.randf_range(-0.9, 0.9)) * (1.0 if size > 1 else 0.0)
		a.home_depth = minf(_rng.randf_range(dr.x, dr.y), maxf(max_depth - 0.2, 0.3))
		a.pos = Vector3(center.x + a.offset.x, -a.home_depth, center.z + a.offset.z)
		_keep_in_region(a)
		a.heading = Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)).normalized()
		agents.append(a)


## Returns events: [{type: "nibble" | "fake" | "bite" | "spit", agent: FishAgent}].
func update(delta: float, lure: Dictionary) -> Array[Dictionary]:
	_move_hot_spots(delta)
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
		# Deep fish notice a splash less; a stealthy fluoro leader less still.
		radius *= clampf(1.2 - (-a.pos.y) * 0.15, 0.4, 1.2) * (1.0 - stealth)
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


## Water-reading clues (PLAN §7.2 step 2), one per live school, always at
## the school's real position:
##   ripples - shallow schools ring the surface
##   birds   - gulls work shallow schools of bait fish (sardine, mackerel)
## {id, pos, species_id, band, size, ripples, birds}
func clue_points() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in schools:
		var members := int(s.get("members", 0))
		if members <= 0:
			continue
		var sp := _db.get_by_id(str(s.get("species_id", ""))) if _db != null else {}
		var band := str(sp.get("depth_band", "shallow"))
		out.append({
			"id": int(s.get("id", 0)),
			"pos": s["center"],
			"species_id": str(s.get("species_id", "")),
			"band": band,
			"size": members,
			"ripples": band == "shallow",
			"birds": band == "shallow" and bool(sp.get("bird_bait", false)) and members >= 2,
		})
	# Only the biggest few bait schools draw birds, so a flock stays a strong clue.
	var flagged: Array[Dictionary] = out.filter(func(cl: Dictionary) -> bool: return bool(cl["birds"]))
	flagged.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x["size"]) > int(y["size"]))
	for i in range(MAX_BIRD_FLOCKS, flagged.size()):
		flagged[i]["birds"] = false
	if not legend_clue.is_empty():
		out.append({
			"id": -1,
			"pos": legend_clue.get("pos", Vector3(region.get_center().x, 0.0, region.get_center().y)),
			"species_id": str(legend_clue.get("species_id", "")),
			"band": str(legend_clue.get("band", "deep")),
			"size": 1,
			"ripples": false,
			"birds": false,
			"legend": true,
			"name": str(legend_clue.get("name", "Legend")),
			"hint": str(legend_clue.get("hint", "")),
		})
	return out


## Fish under a sonar beam from `origin` along `dir` (x/z), out to `range` m
## and `half_width` m to each side. Sorted near to far.
## {dist, depth, species_id, species_name, weight_kg, color}
func sonar_contacts(origin: Vector3, dir: Vector3, range_m: float, half_width: float = 3.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return out
	flat = flat.normalized()
	var side := Vector3(flat.z, 0.0, -flat.x)
	for a in agents:
		if a.state == FishAgent.State.GONE:
			continue
		var rel := Vector3(a.pos.x - origin.x, 0.0, a.pos.z - origin.z)
		var along := rel.dot(flat)
		if along < 0.0 or along > range_m or absf(rel.dot(side)) > half_width:
			continue
		out.append({
			"dist": along,
			"depth": -a.pos.y,
			"species_id": a.id(),
			"species_name": str(a.species.get("name", "")),
			"weight_kg": a.weight_kg,
			"length_cm": a.length_cm,
			"morph": a.morph,
			"color": str(a.species.get("color", "#9bc0d1")),
		})
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["dist"]) < float(y["dist"]))
	return out


## What a sonar of this tier shows for a contact: tier 1 = arc only,
## tier 2 = + species icon, tier 3 = + size. {icon, size}
static func sonar_label(contact: Dictionary, tier: int) -> Dictionary:
	var sp_name := str(contact.get("species_name", ""))
	return {
		"icon": sp_name.substr(0, 1).to_upper() if tier >= 2 and sp_name != "" else "",
		"size": (Loc.f("%.1f kg", float(contact.get("weight_kg", 0.0)))) if tier >= 3 else "",
	}


func _move_schools(delta: float) -> void:
	for s in schools:
		var c: Vector3 = s["center"]
		var t: Vector3 = s["target"]
		if c.distance_to(t) < 0.5:
			var next := Vector3(
				clampf(c.x + _rng.randf_range(-4.0, 4.0), region.position.x + 1.0, region.end.x - 1.0), 0.0,
				clampf(c.z + _rng.randf_range(-4.0, 4.0), region.position.y + 1.0, region.end.y - 1.0))
			if not hot_spots.is_empty() and _hot_rng.randf() < HOT_PULL:
				next = (hot_spots[_hot_rng.randi() % hot_spots.size()] as Dictionary)["pos"]
			s["target"] = _safe_water_point(next, 1.0)
		else:
			s["center"] = _safe_water_point(c.move_toward(t, 0.45 * delta), 1.0)


## Conservative visual half-length of a fish in metres (matches FishingView scaling).
static func body_half_length(a: FishAgent) -> float:
	return clampf(a.length_cm / 100.0 * 1.65, 0.38, 2.4) * 0.55


## True when a point (with body margin) overlaps the boat/pier hull or rod-tip keepout.
func is_in_keepout(at: Vector3, margin: float = 0.0) -> bool:
	var p := Vector2(at.x, at.z)
	if exclusion_rect.has_area() and exclusion_rect.grow(margin).has_point(p):
		return true
	if rod_keepout_radius > 0.0 and p.distance_to(rod_keepout_center) < rod_keepout_radius + margin:
		return true
	return false


func _safe_water_point(p: Vector3, margin: float) -> Vector3:
	var out := p
	var min_z := region.position.y + margin
	out.x = clampf(out.x, region.position.x + margin, region.end.x - margin)
	out.z = clampf(out.z, min_z, region.end.y - margin)
	if exclusion_rect.has_area():
		var ex := exclusion_rect.grow(margin)
		if ex.has_point(Vector2(out.x, out.z)):
			# Always clear forward toward open water (+Z) unless outside on the side.
			out.z = maxf(out.z, ex.end.y)
	if rod_keepout_radius > 0.0:
		var r := rod_keepout_radius + margin
		var delta := Vector2(out.x, out.z) - rod_keepout_center
		if delta.length() < r:
			var push := Vector2(0.0, 1.0) if delta.length_squared() < 0.0001 else delta.normalized()
			if push.y < 0.0:
				push.y = -push.y
			var moved := rod_keepout_center + push.normalized() * r
			out.x = moved.x
			out.z = maxf(moved.y, min_z)
	return out


func _keep_in_region(a: FishAgent) -> void:
	var half := body_half_length(a)
	var near_z := region.position.y + half
	if a.state == FishAgent.State.FLEE:
		a.pos.x = clampf(a.pos.x, region.position.x - 3.0, region.end.x + 3.0)
		a.pos.z = clampf(a.pos.z, near_z, region.end.y + 3.0)
	else:
		a.pos.x = clampf(a.pos.x, region.position.x + half, region.end.x - half)
		a.pos.z = clampf(a.pos.z, near_z, region.end.y - half)
	var safe := _safe_water_point(Vector3(a.pos.x, 0.0, a.pos.z), half)
	if a.state == FishAgent.State.FLEE:
		a.pos.x = clampf(safe.x, region.position.x - 3.0, region.end.x + 3.0)
		a.pos.z = clampf(safe.z, near_z, region.end.y + 3.0)
	else:
		a.pos.x = safe.x
		a.pos.z = safe.z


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

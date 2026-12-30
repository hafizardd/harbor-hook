class_name FestivalGround
extends Node3D
## The place of today's festival, dressed for the day (#307): boats at the start
## line on the beach, a pile of wood on the headland, tables on the green, paper
## lanterns on the quay. HarborWalk opens and steps it; the words, the people and
## the prizes are the sim's (SimFestivals).

const FLOWERS: Array[Color] = [Color(0.96, 0.72, 0.78), Color(0.99, 0.95, 0.90), Color(0.90, 0.50, 0.58), Color(0.98, 0.84, 0.42)]
const LEAVES := Color(0.36, 0.52, 0.30)
const PAPER := Color(1.0, 0.86, 0.60)
const HULLS: Array[Color] = [HarborArt.SHED_OCHRE, HarborArt.SHED_RED, HarborArt.SHED_SLATE, Color(0.40, 0.56, 0.40)]
const ROWERS: Array[String] = ["", "villager_2", "villager_5", "villager_8"]
const START := Vector3(-18.6, 0.06, 6.4)
const COURSE := 13.0
const LANE := 1.15
const FLOATS := 18
const DANCE_SPEED := 0.55 # radians a second round the fire

var map: WalkMap
var time_of_day: TimeOfDay
var place: String = "" # ground id, "" while no festival is on
## What the camera follows during the race.
var race_view: Node3D
## And while the lanterns drift out.
var lantern_view: Node3D

var _groups: Dictionary = {} # ground id -> Node3D, built once
var _cloth: Array[ShaderMaterial] = []
var _t: float = 0.0
var _boats: Array[Node3D] = []
var _wood: Node3D
var _fire: Node3D
var _fire_light: OmniLight3D
var _burning: bool = false
var _floats: MultiMeshInstance3D
var _float_t: float = -1.0 # seconds since the lanterns went on the water, -1 before
var _rower: Node3D


func setup(p_map: WalkMap, p_tod: TimeOfDay) -> void:
	name = "FestivalGround"
	map = p_map
	time_of_day = p_tod
	race_view = Node3D.new()
	race_view.name = "RaceView"
	add_child(race_view)
	lantern_view = Node3D.new()
	lantern_view.name = "LanternView"
	lantern_view.position = Vector3(1.6, 0.0, 7.6)
	add_child(lantern_view)


## Dresses the place for this festival, or clears it for {}.
func show_festival(fest: Dictionary, wood_carried: int, done: bool, owner_look: String) -> void:
	var want := str(fest.get("ground", ""))
	if want != place:
		place = want
		if want != "" and not _groups.has(want):
			var group := Node3D.new()
			group.name = want.capitalize()
			add_child(group)
			_groups[want] = group
			call("_put_" + want, group, fest)
		for id: String in _groups:
			(_groups[id] as Node3D).visible = id == want
		_burning = false
		_float_t = -1.0
	match want:
		"headland":
			for i in _wood.get_child_count():
				(_wood.get_child(i) as Node3D).visible = done or i <= wood_carried
			if done and not _burning:
				light(true)
			_fire.visible = _burning
		"beach":
			_seat_owner(owner_look)
		"quay":
			if done and _float_t < 0.0:
				_float_t = 60.0 # already far out, e.g. after loading
			_floats.visible = _float_t >= 0.0


func set_wind(wind: Vector2) -> void:
	for m in _cloth:
		m.set_shader_parameter("wind_strength", clampf(wind.length(), 0.2, 3.5))
		m.set_shader_parameter("wind_dir", wind.normalized() if wind.length_squared() > 0.001 else Vector2.RIGHT)


func step(delta: float) -> void:
	if place == "" or delta <= 0.0:
		return
	_t += delta
	match place:
		"beach":
			for i in _boats.size():
				_boats[i].position.y = START.y + 0.035 * sin(_t * 1.6 + float(i) * 1.7)
				_boats[i].rotation.z = 0.03 * sin(_t * 1.2 + float(i))
		"headland":
			if _burning:
				_flicker()
		"quay":
			if _float_t >= 0.0:
				_float_t += delta
				_drift()


# --- Beach: the regatta ---

## Moves the four boats; the first is the player's.
func follow_race(race: RowRace) -> void:
	var lead := 0.0
	for i in _boats.size():
		_boats[i].position.x = START.x + COURSE * race.boats[i]
		lead = maxf(lead, race.boats[i])
	race_view.position = Vector3(START.x + COURSE * (race.boats[0] * 0.75 + lead * 0.25) + 0.6, 0.0, START.z + LANE * 1.5 + 2.6) # the oars cover the foot of the screen
	var pull := sin(race.phase * TAU)
	for i in _boats.size():
		for side in 2:
			var oar := _boats[i].get_node("Oar%d" % side) as Node3D
			oar.rotation.y = (0.5 * pull) * (1.0 if side == 0 else -1.0)


## The boats go back to the start line.
func end_race() -> void:
	for i in _boats.size():
		_boats[i].position.x = START.x


func _seat_owner(look: String) -> void:
	if _rower != null and str(_rower.get_meta("look")) == look:
		return
	if _rower != null:
		_rower.queue_free()
	_rower = _add_rower(_boats[0], look)
	_rower.set_meta("look", look)
	_rower.visible = false


func show_rower(on: bool) -> void:
	if _rower != null:
		_rower.visible = on


func _add_rower(boat: Node3D, look: String) -> Node3D:
	var who := HarborArt.model("mini-characters", look, 0.92)
	HarborArt.set_cast_shadow(who, false)
	who.position = Vector3(0.0, 0.02, 0.05)
	boat.add_child(who)
	CharacterAnimator.attach(who, 700 + boat.get_index()).set_state("Sit")
	return who


func _put_beach(root: Node3D, _fest: Dictionary) -> void:
	for i in 4:
		var boat := Node3D.new()
		boat.name = "Boat%d" % i
		root.add_child(boat)
		boat.position = START + Vector3(0.0, 0.0, LANE * float(i))
		boat.rotation.y = PI * 0.5 # bow to the east
		var b := WorldBatch.new()
		var tint := HULLS[i]
		b.model("watercraft-kit", "boat-row-small", 0.5, Vector3.ZERO)
		b.beam(Vector3(0.0, 0.2, -0.62), Vector3(0.0, 1.05, -0.62), 0.03, HarborArt.TIMBER)
		b.box_at(Vector3(0.03, 0.2, 0.3), Vector3(0.0, 0.93, -0.79), tint)
		for k in 6: # a garland along the side, in the boat's own color
			var z := lerpf(-0.6, 0.6, float(k) / 5.0)
			for x: float in [-0.36, 0.36]:
				b.blob(Vector3(0.10, 0.10, 0.10), Transform3D(Basis(), Vector3(x * (1.0 - 0.35 * absf(z)), 0.26, z)), tint if k % 2 == 0 else FLOWERS[1], 5, 3)
		boat.add_child(b.node("Hull"))
		for side in 2:
			var oar := Node3D.new()
			oar.name = "Oar%d" % side
			oar.position = Vector3(-0.3 if side == 0 else 0.3, 0.3, 0.0)
			boat.add_child(oar)
			var o := WorldBatch.new()
			var out := -1.0 if side == 0 else 1.0
			o.beam(Vector3(-0.2 * out, 0.08, 0.0), Vector3(0.75 * out, -0.24, 0.0), 0.035, HarborArt.TIMBER_LIGHT)
			o.box_at(Vector3(0.26, 0.03, 0.12), Vector3(0.82 * out, -0.27, 0.0), HarborArt.CREAM)
			oar.add_child(o.node("Blade"))
		if i > 0:
			_add_rower(boat, ROWERS[i])
		_boats.append(boat)
	var b := WorldBatch.new()
	var c := WorldBatch.new()
	# Start and finish: two pairs of buoys with a flag.
	for x: float in [START.x + 0.9, START.x + COURSE + 0.9]:
		for z: float in [START.z - 0.8, START.z + LANE * 3.0 + 0.8]:
			b.cyl(0.18, 0.2, 0.26, Transform3D(Basis(), Vector3(x, -0.05, z)), HarborArt.SHED_RED, 8)
			b.beam(Vector3(x, 0.2, z), Vector3(x, 1.15, z), 0.035, HarborArt.CREAM)
			b.box_at(Vector3(0.4, 0.24, 0.03), Vector3(x + 0.2, 1.03, z), FLOWERS[3] if x < -10.0 else HarborArt.SHED_RED)
	_garland(b, c, [Vector2(-17.6, 3.4), Vector2(-15.0, 0.9), Vector2(-13.0, 3.3)], FLOWERS, 1.75)
	_table(b, Vector2(-13.7, 2.3), 0.4)
	var top := _floor(Vector2(-13.7, 2.3)) + 0.62
	b.cyl(0.24, 0.24, 0.14, Transform3D(Basis(), Vector3(-13.7, top, 2.3)), FLOWERS[1], 12)
	b.box_at(Vector3(0.16, 0.06, 0.08), Vector3(-13.7, top + 0.17, 2.3), HarborArt.SHED_RED) # the boat on the cake
	for spot: Vector2 in [Vector2(-17.6, 1.3), Vector2(-14.0, 0.9), Vector2(-16.8, 0.8)]:
		_flower_tub(b, spot)
	_finish(root, b, c)


# --- Headland: the midsummer fire ---

func _put_headland(root: Node3D, fest: Dictionary) -> void:
	var raw: Array = fest["center"]
	var mid := Vector3(float(raw[0]), map.floor_at(float(raw[0]), float(raw[1])), float(raw[1]))
	_wood = Node3D.new()
	_wood.name = "Wood"
	_wood.position = mid
	root.add_child(_wood)
	for layer in 6: # the first is there already, one more for every bundle
		var b := WorldBatch.new()
		for k in 5:
			var a := TAU * (float(k) / 5.0) + float(layer) * 0.52
			var r := 0.62 - 0.05 * float(layer)
			var foot := Vector3(cos(a) * r, 0.02, sin(a) * r)
			b.beam(foot, Vector3(-cos(a) * 0.06, 0.75 + 0.12 * float(layer), -sin(a) * 0.06), 0.07,
				[HarborArt.TIMBER, HarborArt.TIMBER_LIGHT, HarborArt.PILING][(k + layer) % 3])
		_wood.add_child(b.node("Layer%d" % layer))
	_fire = Node3D.new()
	_fire.name = "Fire"
	_fire.position = mid
	root.add_child(_fire)
	for spec: Array in [[0.50, 1.55, Color(0.95, 0.36, 0.10)], [0.34, 1.20, Color(1.0, 0.62, 0.16)], [0.19, 0.80, Color(1.0, 0.90, 0.52)]]:
		for k in 3:
			var cone := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.0
			mesh.bottom_radius = float(spec[0]) * (1.0 - 0.18 * float(k))
			mesh.height = float(spec[1]) * (1.0 - 0.22 * float(k))
			mesh.radial_segments = 7
			mesh.rings = 0
			cone.mesh = mesh
			var col: Color = spec[2]
			cone.material_override = HarborArt.mat(col, 0.9, col)
			cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var a := TAU * float(k) / 3.0 + float(spec[0]) * 5.0
			cone.position = Vector3(cos(a) * 0.16, 0.12 + mesh.height * 0.5, sin(a) * 0.16)
			_fire.add_child(cone)
	var sparks := CPUParticles3D.new()
	sparks.amount = 22
	sparks.lifetime = 2.2
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.3
	sparks.direction = Vector3.UP
	sparks.spread = 18.0
	sparks.gravity = Vector3(0.15, 0.35, 0.0)
	sparks.initial_velocity_min = 0.7
	sparks.initial_velocity_max = 1.5
	sparks.scale_amount_min = 0.5
	sparks.scale_amount_max = 1.0
	var dot := BoxMesh.new()
	dot.size = Vector3.ONE * 0.045
	dot.material = HarborArt.mat(Color(1.0, 0.70, 0.30), 0.9, Color(1.0, 0.62, 0.2))
	sparks.mesh = dot
	sparks.position.y = 1.1
	_fire.add_child(sparks)
	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.62, 0.28)
	_fire_light.omni_range = 7.5
	_fire_light.shadow_enabled = false
	_fire_light.position.y = 1.5
	_fire.add_child(_fire_light)

	var b := WorldBatch.new()
	var c := WorldBatch.new()
	for k in 11: # a ring of stones
		var a := TAU * float(k) / 11.0
		var at := Vector2(mid.x + cos(a) * 0.88, mid.z + sin(a) * 0.88)
		b.blob(Vector3(0.16, 0.12, 0.13), Transform3D(Basis(Vector3.UP, a), Vector3(at.x, map.floor_at(at.x, at.y) + 0.06, at.y)), HarborArt.STONE.darkened(0.08 * float(k % 3)), 6, 3)
	# The midsummer pole, dressed in leaves, with its two rings.
	var pole := Vector2(12.75, -5.3)
	var foot := Vector3(pole.x, _floor(pole), pole.y)
	b.beam(foot, foot + Vector3(0.0, 3.1, 0.0), 0.09, HarborArt.TIMBER_LIGHT)
	b.beam(foot + Vector3(-0.7, 2.45, 0.0), foot + Vector3(0.7, 2.45, 0.0), 0.07, HarborArt.TIMBER_LIGHT)
	for k in 9:
		b.blob(Vector3(0.2, 0.24, 0.2), Transform3D(Basis(), foot + Vector3(0.0, 0.5 + 0.3 * float(k), 0.0)), LEAVES.lightened(0.05 * float(k % 3)), 6, 3)
	for x: float in [-0.62, 0.62]:
		for k in 10:
			var a := TAU * float(k) / 10.0
			b.blob(Vector3(0.13, 0.13, 0.13), Transform3D(Basis(), foot + Vector3(x + cos(a) * 0.24, 2.12 + sin(a) * 0.24, 0.0)), LEAVES if k % 3 != 0 else FLOWERS[(k / 3) % 4], 5, 3)
	_garland(b, c, [Vector2(12.6, -7.0), Vector2(15.6, -6.6), Vector2(16.6, -3.2)], [LEAVES, FLOWERS[3], FLOWERS[1]], 1.7)
	_table(b, Vector2(16.2, -5.0), 1.2)
	for spot: Vector2 in [Vector2(13.0, -6.3), Vector2(16.3, -1.6)]:
		_flower_tub(b, spot)
	_finish(root, b, c)


func light(at_once: bool = false) -> void:
	_burning = true
	_fire.visible = true
	if not at_once:
		HarborArt.pop_in(_fire)
	_flicker()


func is_burning() -> bool:
	return _burning


func _flicker() -> void:
	for i in 9:
		var cone := _fire.get_child(i) as Node3D
		var wave := sin(_t * (6.0 + float(i % 4)) + float(i) * 1.3)
		cone.scale = Vector3(1.0 + 0.06 * wave, 1.0 + 0.16 * wave, 1.0 - 0.05 * wave)
	_fire_light.light_energy = 2.6 + 0.35 * sin(_t * 9.0) + 0.25 * sin(_t * 5.3)


## Where the dancers are now: place `i` of `n` in the ring, as [spot, yaw].
func dance_place(fest: Dictionary, i: int, n: int) -> Array:
	var raw: Array = fest["center"]
	var a := _t * DANCE_SPEED + TAU * float(i) / float(n)
	var at := Vector2(float(raw[0]) + cos(a) * float(fest["radius"]), float(raw[1]) + sin(a) * float(fest["radius"]))
	return [at, atan2(-sin(a), cos(a))]


# --- Green: the harbor festival ---

func _put_green(root: Node3D, _fest: Dictionary) -> void:
	var b := WorldBatch.new()
	var c := WorldBatch.new()
	var at := Vector2(-2.5, -16.0)
	_table(b, at, 0.0, 1.5)
	var top := Vector3(at.x, _floor(at) + 0.62, at.y)
	b.box_at(Vector3(0.34, 0.12, 0.24), top + Vector3(-0.35, 0.06, 0.0), HarborArt.IRON) # the scales
	b.beam(top + Vector3(-0.35, 0.1, 0.0), top + Vector3(-0.35, 0.62, 0.0), 0.04, Color(0.80, 0.62, 0.28))
	b.beam(top + Vector3(-0.65, 0.6, 0.0), top + Vector3(-0.05, 0.6, 0.0), 0.04, Color(0.80, 0.62, 0.28))
	for x: float in [-0.62, -0.08]:
		b.cyl(0.13, 0.09, 0.04, Transform3D(Basis(), top + Vector3(x, 0.32, 0.0)), Color(0.80, 0.62, 0.28), 10)
	b.cyl(0.07, 0.11, 0.05, Transform3D(Basis(), top + Vector3(0.4, 0.01, 0.0)), Color(0.86, 0.68, 0.30), 10) # and the Cup
	b.cyl(0.13, 0.05, 0.24, Transform3D(Basis(), top + Vector3(0.4, 0.07, 0.0)), Color(0.94, 0.78, 0.40), 10)
	_garland(b, c, [Vector2(-3.4, -17.0), Vector2(-3.4, -14.9), Vector2(0.9, -14.9), Vector2(0.9, -16.8)], [HarborArt.SHED_RED, HarborArt.CREAM, HarborArt.SHED_OCHRE], 1.9)
	for spot: Vector2 in [Vector2(-1.9, -17.0), Vector2(0.8, -16.6)]:
		_flower_tub(b, spot)
	_finish(root, b, c)


# --- Quay: lantern night ---

func _put_quay(root: Node3D, _fest: Dictionary) -> void:
	var b := WorldBatch.new()
	var c := WorldBatch.new()
	_table(b, Vector2(2.3, 3.2), 0.0, 1.1)
	var top := _floor(Vector2(2.3, 3.2)) + 0.62
	for k in 5: # folded lanterns waiting on the table
		_lantern(b, Vector3(1.9 + 0.2 * float(k), top, 3.1 + 0.16 * float(k % 2)), 0.6)
	var posts: Array[Vector2] = [Vector2(-2.8, 4.1), Vector2(0.0, 4.15), Vector2(2.9, 4.15), Vector2(5.8, 4.1)]
	for i in posts.size():
		var p := Vector3(posts[i].x, _floor(posts[i]), posts[i].y)
		b.post(p, 0.05, 1.7, HarborArt.TIMBER_DARK)
		_lantern(b, p + Vector3(0.0, 1.7, 0.0), 0.9)
		if i > 0:
			var last := Vector3(posts[i - 1].x, _floor(posts[i - 1]) + 1.62, posts[i - 1].y)
			var here := p + Vector3(0.0, 1.62, 0.0)
			b.rope(last, here, 0.28, HarborArt.ROPE)
			for k in [1, 2, 3]:
				_lantern(b, WorldBatch.sag_point(last, here, 0.28, float(k) / 4.0) + Vector3(0.0, -0.24, 0.0), 0.62)
	_finish(root, b, c, 1.6)

	var one := WorldBatch.new()
	_lantern(one, Vector3.ZERO, 1.25)
	one.box_at(Vector3(0.34, 0.05, 0.34), Vector3(0.0, 0.0, 0.0), HarborArt.TIMBER_LIGHT)
	_floats = MultiMeshInstance3D.new()
	_floats.name = "Floats"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = one.mesh()
	mm.instance_count = FLOATS
	_floats.multimesh = mm
	_floats.material_override = WorldBatch.glow_material(2.2)
	_floats.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_floats.custom_aabb = AABB(Vector3(-8.0, -1.0, 2.0), Vector3(20.0, 3.0, 22.0))
	_floats.visible = false
	root.add_child(_floats)


## The player's lantern goes first, the others follow from along the quay.
func float_lanterns() -> void:
	_float_t = 0.0
	_floats.visible = true
	_drift()


func _drift() -> void:
	for i in FLOATS:
		var t := maxf(0.0, _float_t - (0.0 if i == 0 else 1.5 + 0.55 * float(i)))
		var out := 11.0 * (1.0 - exp(-t * 0.045)) + (0.5 if i == 0 else 0.9 * float(i % 5))
		var x := 1.6 if i == 0 else -2.6 + 9.4 * fposmod(float(i) * 0.381, 1.0)
		if x > 3.2 and x < 6.2 and i > 0:
			x += 3.4 # round the jetty
		var p := Vector3(x + 0.35 * sin(_t * 0.3 + float(i)) + 0.05 * t * (1.0 if i % 2 == 0 else -0.4), 0.05 + 0.03 * sin(_t * 1.4 + float(i) * 2.1), 4.9 + out)
		var size := smoothstep(0.0, 0.8, t) if i > 0 or t < 0.8 else 1.0
		_floats.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, _t * 0.15 + float(i)).scaled(Vector3.ONE * maxf(0.001, size)), p))


func _lantern(b: WorldBatch, at: Vector3, size: float) -> void:
	b.glow(WorldBatch.GLOW_WARM)
	b.cyl(0.11 * size, 0.14 * size, 0.27 * size, Transform3D(Basis(Vector3.UP, PI * 0.25), at), PAPER, 4)
	b.glow(WorldBatch.GLOW_NONE)
	b.box_at(Vector3(0.17, 0.02, 0.17) * size, at + Vector3(0.0, 0.28 * size, 0.0), HarborArt.TIMBER_DARK)


# --- Shared pieces ---

func _floor(at: Vector2) -> float:
	var y := map.floor_at(at.x, at.y)
	if y > -50.0:
		return y
	var near := map.nearest_stand(at.x, at.y, 2.0)
	return map.floor_at(near.x, near.y) if near != Vector2.INF else 0.9


## Poles with a line of little flags between them.
func _garland(b: WorldBatch, c: WorldBatch, posts: Array, colors: Array, high: float) -> void:
	var last := Vector3.INF
	for raw: Vector2 in posts:
		var foot := Vector3(raw.x, _floor(raw), raw.y)
		b.post(foot, 0.045, high + 0.1, HarborArt.TIMBER_LIGHT)
		b.blob(Vector3(0.15, 0.15, 0.15), Transform3D(Basis(), foot + Vector3(0.0, high + 0.14, 0.0)), colors[0] as Color, 6, 3)
		var top := foot + Vector3(0.0, high, 0.0)
		if last != Vector3.INF:
			b.rope(last, top, 0.22, HarborArt.ROPE, 0.02)
			var n := maxi(4, int(last.distance_to(top) / 0.34))
			for k in n:
				var from := WorldBatch.sag_point(last, top, 0.22, (float(k) + 0.2) / float(n))
				var to := WorldBatch.sag_point(last, top, 0.22, (float(k) + 0.8) / float(n))
				c.cloth(from, to, 0.24, colors[k % colors.size()] as Color, 0.1)
		last = top


func _table(b: WorldBatch, at: Vector2, yaw: float, wide: float = 1.0) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var foot := Vector3(at.x, _floor(at), at.y)
	b.slab(Vector3(wide, 0.06, 0.56), Transform3D(turn, foot + Vector3(0.0, 0.58, 0.0)), HarborArt.TIMBER_LIGHT)
	b.slab(Vector3(wide * 0.94, 0.02, 0.4), Transform3D(turn, foot + Vector3(0.0, 0.615, 0.0)), HarborArt.CREAM)
	for x: float in [-0.42, 0.42]:
		for z: float in [-0.2, 0.2]:
			b.post(foot + turn * Vector3(x * wide, 0.0, z), 0.03, 0.56, HarborArt.TIMBER)


func _flower_tub(b: WorldBatch, at: Vector2) -> void:
	var foot := Vector3(at.x, _floor(at), at.y)
	b.cyl(0.2, 0.16, 0.26, Transform3D(Basis(), foot), HarborArt.TIMBER, 9)
	b.blob(Vector3(0.23, 0.12, 0.23), Transform3D(Basis(), foot + Vector3(0.0, 0.28, 0.0)), LEAVES, 7, 3)
	for k in 7:
		var a := TAU * float(k) / 7.0
		b.blob(Vector3(0.06, 0.06, 0.06), Transform3D(Basis(), foot + Vector3(cos(a) * 0.13, 0.37 + 0.03 * float(k % 2), sin(a) * 0.13)), FLOWERS[k % 4], 5, 3)


func _finish(root: Node3D, b: WorldBatch, c: WorldBatch, day_glow: float = 0.2) -> void:
	var paint := WorldBatch.glow_material(day_glow)
	root.add_child(b.node("Things", paint, true))
	if time_of_day != null:
		time_of_day.register_glow_material(paint, day_glow, 2.4)
	if not c.is_empty():
		var cloth := WorldBatch.cloth_material()
		_cloth.append(cloth)
		root.add_child(c.node("Cloth", cloth, false))

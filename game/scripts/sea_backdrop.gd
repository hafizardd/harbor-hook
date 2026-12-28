class_name SeaBackdrop
extends Node3D
## Land on the horizon (PLAN §0d, PR 6): the islands around each harbor and the
## backdrop of every fishing ground. Terraced clay landforms in one vertex-colour
## mesh per quarter, plus one MultiMesh of pines, so a view costs a handful of
## draw calls. Distance haze is the scene's own depth fog.
##
## Harbor rings sit in world space. A ground backdrop sits in the angler's
## frame: +z is out to sea, the angler at the origin.

const IslandSetScript := preload("res://scripts/island_set.gd")
const FISHING_CAMERA := &"FishingCamera"

const SURF := Color(0.80, 0.91, 0.90)
const SNOW := Color(0.92, 0.95, 0.97)
const ICE := Color(0.70, 0.86, 0.92)
const SAND := Color(0.80, 0.72, 0.55)

## Landform looks: cliff colors low to high, top colors, terrace count, how
## steep the sides are (lower = steeper), share of the top that grows pines.
const STYLES: Dictionary = {
	"green": {"rock": [Color(0.44, 0.46, 0.44), Color(0.60, 0.58, 0.53)], "top": [Color(0.37, 0.50, 0.30), Color(0.50, 0.61, 0.36)], "steps": 5, "power": 1.0, "pines": 0.5},
	"low": {"rock": [Color(0.50, 0.50, 0.46), Color(0.66, 0.64, 0.58)], "top": [Color(0.45, 0.55, 0.33), Color(0.60, 0.62, 0.42)], "steps": 3, "power": 0.8, "pines": 0.16},
	"slate": {"rock": [Color(0.28, 0.33, 0.37), Color(0.48, 0.48, 0.46)], "top": [Color(0.36, 0.45, 0.28), Color(0.52, 0.54, 0.34)], "steps": 5, "power": 0.55, "pines": 0.0},
	"stack": {"rock": [Color(0.30, 0.34, 0.37), Color(0.52, 0.51, 0.47)], "top": [Color(0.46, 0.50, 0.33), Color(0.60, 0.59, 0.48)], "steps": 4, "power": 0.28, "pines": 0.0},
	"snow": {"rock": [Color(0.36, 0.42, 0.48), Color(0.56, 0.61, 0.66)], "top": [Color(0.66, 0.74, 0.78), SNOW], "steps": 6, "power": 1.15, "pines": 0.0},
	"ice": {"rock": [Color(0.50, 0.74, 0.84), Color(0.80, 0.91, 0.95)], "top": [Color(0.88, 0.94, 0.97), SNOW], "steps": 3, "power": 0.32, "pines": 0.0},
	"dark": {"rock": [Color(0.17, 0.21, 0.26), Color(0.32, 0.35, 0.39)], "top": [Color(0.28, 0.34, 0.30), Color(0.38, 0.42, 0.36)], "steps": 6, "power": 0.4, "pines": 0.0},
}

## Islands around a harbor: x, z, radius x, radius z, height, style. All further
## out than any harbor camera, clear of the shore masks' foam.
const RINGS: Dictionary = {
	"skarra": [
		[-46, -30, 9, 7, 7.5, "green"], [-39, -44, 6, 5, 5.0, "slate"], [-60, -14, 12, 9, 10, "green"], [-43, -8, 3.4, 2.8, 4.5, "stack"],
		[-20, -50, 9, 6, 6.5, "green"], [-66, -48, 17, 12, 15, "slate"], [-30, -76, 20, 12, 16, "green"],
		[12, -48, 6, 5, 5.0, "low"], [36, -44, 9, 7, 8.5, "slate"], [52, -28, 8, 10, 7.5, "green"], [44, -9, 3.6, 3, 5.0, "stack"], [30, -78, 22, 12, 17, "slate"], [74, -46, 16, 14, 15, "green"],
		[48, 26, 7, 6, 5.0, "low"], [64, 8, 10, 12, 10, "green"], [34, 56, 8, 5, 5.0, "low"], [70, 50, 18, 13, 15, "slate"],
		[-48, 24, 7, 6, 6.0, "slate"], [-44, 46, 6, 7, 4.5, "low"], [-18, 62, 10, 6, 6.0, "green"], [-72, 40, 16, 14, 14, "green"], [-10, 90, 26, 12, 16, "slate"],
	],
	"saltbridge": [
		[-62, -40, 16, 14, 12, "green"], [-34, -62, 20, 12, 13, "green"], [-52, -10, 7, 9, 6, "green"],
		[14, -62, 24, 12, 14, "green"], [48, -46, 14, 12, 11, "green"], [58, -14, 9, 12, 7.5, "low"], [82, -40, 18, 16, 17, "slate"],
		[52, 24, 8, 6, 5.0, "low"], [40, 50, 9, 7, 6.0, "green"], [74, 44, 18, 14, 15, "green"],
		[-50, 22, 7, 7, 5.0, "low"], [-36, 48, 8, 6, 6.5, "green"], [-74, 36, 18, 15, 14, "slate"], [2, 84, 26, 12, 15, "green"],
	],
	"kestrel_rock": [
		[-46, -20, 4.5, 4, 8, "stack"], [-40, -38, 6, 5, 7, "slate"], [-68, -40, 15, 11, 15, "dark"], [-20, -52, 5, 4, 9, "stack"],
		[18, -48, 5, 4.4, 7, "stack"], [40, -36, 8, 6, 8, "slate"], [48, -10, 4, 3.4, 7.5, "stack"], [60, -56, 18, 12, 17, "dark"], [0, -86, 26, 12, 16, "slate"],
		[46, 22, 6, 5, 5, "slate"], [36, 46, 4, 3.6, 7, "stack"], [74, 34, 16, 13, 15, "dark"],
		[-46, 26, 7, 5, 6, "slate"], [-34, 50, 4, 3.4, 8, "stack"], [-76, 42, 18, 13, 16, "dark"],
	],
}

## Backdrops by fishing ground, same columns as RINGS but in the angler's frame.
## "extra" names the builders that add what makes the place itself, "tint" and
## "depth" color the water (1 = the harbor's own), "kelp" adds floating fronds.
const GROUNDS: Dictionary = {
	"harbor_shallows": {"tint": Color(1.04, 1.06, 1.0), "depth": 0.55, "extra": ["cottages", "jetty"], "land": [
		[-46, 62, 26, 9, 7.5, "green"], [-10, 74, 24, 8, 6.0, "green"], [30, 66, 18, 8, 5.0, "low"], [62, 72, 24, 12, 9.5, "green"], [-80, 84, 26, 12, 14, "green"], [18, 100, 44, 12, 15, "slate"],
		[-20, 38, 3.4, 2.4, 1.3, "low"], [25, 42, 2.6, 2.0, 1.1, "low"]]},
	"outer_shelf": {"tint": Color(0.98, 1.0, 1.02), "depth": 1.0, "extra": ["sail", "beacon"], "land": [
		[-36, 56, 9, 5, 3.4, "low"], [-19, 62, 5, 3.4, 2.2, "low"], [33, 60, 11, 5, 4.2, "low"], [58, 80, 16, 8, 8, "green"], [-74, 86, 24, 10, 11, "green"], [6, 104, 34, 10, 11, "slate"],
		[24, 36, 2.6, 2.0, 1.4, "slate"]]},
	"kelp_trench": {"tint": Color(0.80, 0.98, 0.88), "depth": 1.15, "kelp": true, "extra": [], "land": [
		[-31, 48, 7, 6, 7.5, "slate"], [-46, 60, 14, 9, 11, "slate"], [36, 56, 10, 7, 8.5, "slate"], [55, 70, 16, 10, 13, "slate"], [23, 40, 2.4, 2.0, 2.6, "stack"], [-4, 98, 30, 10, 11, "green"], [-19, 39, 2.0, 1.7, 1.7, "stack"]]},
	"seal_rocks": {"tint": Color(0.95, 0.99, 1.0), "depth": 0.95, "extra": ["seals"], "land": [
		[-17, 35, 4.6, 2.8, 1.5, "slate"], [-28, 46, 6, 4, 4.0, "slate"], [19, 38, 5.0, 3.0, 1.6, "slate"], [31, 48, 5, 4, 5.5, "stack"], [38, 53, 4, 3.4, 8.0, "stack"], [2, 60, 8, 4, 2.4, "slate"], [-44, 66, 9, 6, 9.0, "stack"], [56, 84, 18, 9, 10, "slate"], [-12, 104, 34, 10, 10, "slate"]]},
	"northern_banks": {"tint": Color(0.90, 1.03, 1.10), "depth": 0.9, "extra": ["floes"], "land": [
		[-29, 48, 6, 4.6, 7.0, "ice"], [26, 52, 5, 4, 5.0, "ice"], [35, 60, 8, 5, 9.5, "ice"], [3, 66, 4, 3, 3.4, "ice"], [-52, 80, 22, 10, 17, "snow"], [-14, 92, 26, 10, 14, "snow"], [30, 94, 28, 11, 19, "snow"], [72, 88, 26, 12, 15, "snow"]]},
	"the_deep": {"tint": Color(0.70, 0.80, 0.94), "depth": 1.7, "extra": ["arch", "whale"], "land": [
		[34, 66, 6, 5, 17, "dark"], [43, 72, 5, 4.4, 11, "dark"], [-52, 96, 9, 7, 15, "dark"]]},
	"saltbridge_waters": {"tint": Color(1.0, 1.03, 1.0), "depth": 0.75, "extra": ["town"], "land": [
		[-8, 72, 34, 9, 2.6, "low"], [-52, 74, 22, 11, 9, "green"], [44, 78, 24, 12, 10, "green"], [0, 104, 50, 12, 15, "green"], [27, 44, 3, 2.2, 1.3, "low"]]},
	"kestrel_rock_waters": {"tint": Color(0.90, 0.96, 1.0), "depth": 1.1, "extra": ["light"], "land": [
		[-25, 56, 10, 7, 7.5, "slate"], [-33, 60, 5, 4, 10.5, "stack"], [-13, 52, 3, 2.4, 3.0, "stack"], [27, 50, 4, 3.2, 6.5, "stack"], [34, 58, 3, 2.6, 4.0, "stack"], [54, 86, 18, 9, 11, "slate"], [-74, 94, 24, 10, 13, "dark"]]},
	"cannery_deeps": {"tint": Color(0.90, 0.97, 0.94), "depth": 1.25, "extra": ["cannery"], "land": [
		[20, 68, 24, 9, 2.4, "slate"], [-36, 70, 16, 9, 8, "slate"], [62, 76, 20, 12, 12, "slate"], [-6, 102, 50, 11, 13, "green"], [-22, 42, 2.4, 2.0, 1.6, "stack"]]},
	"widows_drop": {"tint": Color(0.76, 0.86, 0.94), "depth": 1.5, "extra": ["wreck"], "land": [
		[-38, 50, 13, 12, 17, "dark"], [-26, 62, 6, 5, 9, "stack"], [42, 56, 14, 11, 19, "dark"], [29, 66, 4, 3.6, 8, "stack"], [-60, 84, 20, 12, 21, "dark"], [70, 90, 22, 12, 22, "dark"]]},
}

var ground: String = ""

var _rng := RandomNumberGenerator.new()
var _quarters: Array[Node3D] = [] # harbor rings: NE, SE, SW, NW
var _pines: Array[Transform3D] = []
var _pine_colors: Array[Color] = []
var _northgate_fleet: Node3D
var _northgate_tiers: Array[MeshInstance3D] = []
var _northgate_level: int = 0
var _northgate_fishing: bool = false
var _last_cam_fwd := Vector3.ZERO
var _last_fishing: bool = false
var _vis_primed: bool = false

## Distant industrial Northgate trawlers moored off Skarra's open south/southeast
## horizon, clear of RINGS["skarra"] islands and shore mask foam.
## Grouped by tier index (0 -> level 1, 1 -> level 2, 2 -> level 3): [x, z, yaw, scale].
const NORTHGATE_TIERS: Array = [
	[[16.0, 44.0, 0.18, 1.0]],
	[[4.0, 54.0, -0.22, 1.08], [28.0, 38.0, 0.40, 0.95]],
	[[-8.0, 48.0, 0.10, 1.15], [-24.0, 42.0, -0.35, 1.05]],
]


## Computes Northgate trawler presence (0..3) from story progress, buyout, ending and sea health.
static func compute_northgate_level(sim: HarborSim) -> int:
	if sim == null:
		return 0
	var story: SimStory = sim.story
	if story != null:
		if story.ending_reached == "A":
			return 0
		if story.buyout_accepted or story.ending_reached == "C":
			return 3
	var sea_health: float = sim.ecology.get_sea_health() if sim.ecology != null else 100.0
	var act: String = story.active_chapter if story != null else ""
	var ch: String = story.chapter if story != null else ""
	var ch3_or_later: bool = act in ["ch3_active", "ch4_active", "finale_active"] \
		or ch in ["ch3", "ch4", "finale"] \
		or (story != null and story.is_chapter_completed("ch3"))
	if ch3_or_later or sea_health < 55.0:
		return 2
	var ch2_reached: bool = act == "ch2_active" \
		or ch == "ch2" \
		or (story != null and story.is_chapter_completed("ch1"))
	if ch2_reached or sea_health < 75.0:
		return 1
	return 0


## The islands around a harbor. Returns null when the harbor has none.
static func harbor_ring(harbor_id: String) -> SeaBackdrop:
	if not RINGS.has(harbor_id):
		return null
	var s := SeaBackdrop.new()
	s.name = "DistantIslands"
	s._rng.seed = hash(harbor_id)
	var by_quarter: Array[Array] = [[], [], [], []]
	for spec: Array in RINGS[harbor_id]:
		by_quarter[(0 if float(spec[1]) < 0.0 else 1) if float(spec[0]) >= 0.0 else (3 if float(spec[1]) < 0.0 else 2)].append(spec)
	for q in 4:
		var part := Node3D.new()
		part.name = "Quarter%d" % q
		s.add_child(part)
		s._quarters.append(part)
		var b := KestrelSet.Batch.new()
		for spec: Array in by_quarter[q]:
			s._land(b, spec)
		s._commit(part, b)
	if harbor_id == "skarra":
		s._build_northgate_fleet()
	return s


static func fishing_ground(ground_id: String) -> SeaBackdrop:
	var s := SeaBackdrop.new()
	s.name = "GroundBackdrop"
	s.ground = ground_id if GROUNDS.has(ground_id) else "outer_shelf"
	s._rng.seed = hash(s.ground)
	var spec: Dictionary = GROUNDS[s.ground]
	var b := KestrelSet.Batch.new()
	for land: Array in spec["land"]:
		s._land(b, land)
	for extra: String in spec["extra"]:
		s.call("_add_" + extra, b)
	s._commit(s, b)
	if bool(spec.get("kelp", false)):
		s._add_kelp()
	s.set_process(false)
	return s


func water_tint() -> Color:
	return (GROUNDS[ground] as Dictionary)["tint"] as Color if ground != "" else Color.WHITE


func water_depth() -> float:
	return float((GROUNDS[ground] as Dictionary)["depth"]) if ground != "" else 1.0


## Only the far side of a ring is drawn: the camera stands among the near ones.
## Fishing has its own backdrop.
func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var fishing := cam.name == FISHING_CAMERA
	var fwd := -cam.global_basis.z
	if _vis_primed and fishing == _last_fishing and fwd.dot(_last_cam_fwd) > 0.9995:
		return
	_vis_primed = true
	_last_fishing = fishing
	_last_cam_fwd = fwd
	show_for(cam, fishing)


func show_for(cam: Camera3D, fishing: bool) -> void:
	if _northgate_fleet != null:
		_northgate_fishing = fishing
		_northgate_fleet.visible = not fishing and _northgate_level > 0
	if _quarters.is_empty():
		return
	var look := -cam.global_basis.z
	for q in 4:
		var side := Vector3(1.0 if q < 2 else -1.0, 0.0, -1.0 if q in [0, 3] else 1.0)
		_quarters[q].visible = not fishing and side.normalized().dot(Vector3(look.x, 0.0, look.z).normalized()) > -0.25


## Updates which Northgate trawler silhouette tiers are visible (0..3) without rebuilding meshes.
func sync_northgate(level: int) -> void:
	_northgate_level = clampi(level, 0, 3)
	if _northgate_fleet == null:
		return
	_northgate_fleet.visible = _northgate_level > 0 and not _northgate_fishing
	for i in _northgate_tiers.size():
		_northgate_tiers[i].visible = _northgate_level > i


func _build_northgate_fleet() -> void:
	_northgate_fleet = Node3D.new()
	_northgate_fleet.name = "NorthgateFleet"
	_northgate_fleet.visible = false
	add_child(_northgate_fleet)
	_northgate_tiers.clear()
	for ti in NORTHGATE_TIERS.size():
		var b := KestrelSet.Batch.new()
		var specs: Array = NORTHGATE_TIERS[ti]
		for spec: Array in specs:
			var yaw: float = float(spec[2])
			var sc: float = float(spec[3])
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), Vector3(float(spec[0]), 0.0, float(spec[1])))
			_add_trawler(b, xf)
		var mi := MeshInstance3D.new()
		mi.name = "NorthgateTier%d" % (ti + 1)
		mi.mesh = b.mesh()
		mi.material_override = HarborArt.batch_material(0.92)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		_northgate_fleet.add_child(mi)
		_northgate_tiers.append(mi)


## Low-poly matte industrial stern trawler silhouette (local +X = bow, +Y = up).
func _add_trawler(b: KestrelSet.Batch, xf: Transform3D) -> void:
	var hull_col: Color = HarborArt.ROOF_DARK
	var iron_col: Color = HarborArt.IRON
	var stripe_col: Color = HarborArt.SHED_RED
	var house_col: Color = HarborArt.STONE.darkened(0.18)
	var window_col: Color = HarborArt.IRON.darkened(0.25)

	# Waterline boot-top and main steel hull.
	b.box(Vector3(9.4, 0.55, 2.7), xf.translated_local(Vector3(0.0, 0.12, 0.0)), iron_col)
	b.box(Vector3(9.2, 1.35, 2.95), xf.translated_local(Vector3(-0.2, 0.98, 0.0)), hull_col)
	# Muted rust/red industrial belt stripe along both hull sides.
	b.box(Vector3(8.8, 0.34, 3.05), xf.translated_local(Vector3(-0.1, 1.16, 0.0)), stripe_col)
	# Tapered prow block and raised forecastle deck.
	b.box(Vector3(2.2, 1.55, 2.4), xf.translated_local(Vector3(4.5, 1.12, 0.0)), hull_col)
	b.prism(1.55, 2.4, 1.75, xf * Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), Vector3(5.6, 1.12, 0.0)), hull_col)
	b.box(Vector3(2.4, 0.30, 2.48), xf.translated_local(Vector3(4.45, 1.32, 0.0)), stripe_col)
	# Low stern bulwark edge around working deck.
	b.box(Vector3(0.35, 0.55, 2.85), xf.translated_local(Vector3(-4.65, 1.85, 0.0)), hull_col)
	for side: float in [-1.32, 1.32]:
		b.box(Vector3(4.6, 0.45, 0.22), xf.translated_local(Vector3(-2.3, 1.80, side)), hull_col)

	# Forward-mid wheelhouse superstructure.
	b.box(Vector3(3.1, 1.65, 2.35), xf.translated_local(Vector3(1.5, 2.45, 0.0)), house_col)
	b.box(Vector3(2.3, 1.15, 2.05), xf.translated_local(Vector3(1.65, 3.78, 0.0)), house_col.lightened(0.06))
	b.box(Vector3(2.55, 0.22, 2.25), xf.translated_local(Vector3(1.65, 4.44, 0.0)), hull_col)
	# Dark bridge window band across front and sides.
	b.box(Vector3(2.38, 0.42, 2.13), xf.translated_local(Vector3(1.65, 3.92, 0.0)), window_col)

	# Heavy funnel with muted red industrial band.
	b.box(Vector3(1.15, 2.35, 1.05), xf.translated_local(Vector3(-0.35, 3.15, 0.0)), iron_col)
	b.box(Vector3(1.21, 0.48, 1.11), xf.translated_local(Vector3(-0.35, 3.65, 0.0)), stripe_col)

	# Tall central mast and radar crossbar.
	b.beam(xf * Vector3(1.65, 4.5, 0.0), xf * Vector3(1.65, 7.6, 0.0), 0.16, iron_col)
	b.beam(xf * Vector3(1.65, 6.2, -1.15), xf * Vector3(1.65, 6.2, 1.15), 0.11, iron_col)
	b.box(Vector3(0.24, 0.16, 1.05), xf.translated_local(Vector3(1.65, 4.95, 0.0)), hull_col)

	# Twin stern trawling gantry A-frames + heavy crossbeam.
	for side: float in [-1.18, 1.18]:
		b.beam(xf * Vector3(-4.2, 1.6, side), xf * Vector3(-3.3, 5.4, side), 0.22, iron_col)
		b.beam(xf * Vector3(-2.1, 1.6, side), xf * Vector3(-3.3, 5.4, side), 0.18, hull_col)
	b.beam(xf * Vector3(-3.3, 5.35, -1.35), xf * Vector3(-3.3, 5.35, 1.35), 0.24, iron_col)

	# Trawl winch blocks on the aft working deck.
	for side: float in [-0.55, 0.55]:
		b.box(Vector3(1.1, 0.65, 0.65), xf.translated_local(Vector3(-2.2, 1.92, side)), iron_col)


# ------------------------------------------------------------- landforms ----

## A terraced island: rings of facets from the waterline to the top, cliff on
## the steps and growth on the treads.
func _land(b: KestrelSet.Batch, spec: Array) -> void:
	var c := Vector3(float(spec[0]), 0.0, float(spec[1]))
	var rx := float(spec[2])
	var rz := float(spec[3])
	var h := float(spec[4])
	var style: Dictionary = STYLES[str(spec[5])]
	var n := clampi(int((rx + rz) * 1.5), 10, 34)
	var steps: int = style["steps"]
	var rings := clampi(steps * 2 + 1, 5, 13)
	var salt := _rng.randf() * 100.0
	var pts: Array[PackedVector3Array] = []
	for k in rings + 1:
		var f := 1.0 - float(k) / float(rings) # 1 at the shore, 0 at the summit
		var ring := PackedVector3Array()
		for i in n:
			var a := TAU * float(i) / float(n)
			var d := Vector2(cos(a), sin(a))
			var wobble := 0.78 + 0.44 * IslandSetScript._vnoise(d.x * 1.7 + salt, d.y * 1.7 + salt)
			var p := Vector2(d.x * rx, d.y * rz) * f * lerpf(1.0, wobble, 0.9)
			var y := -0.5
			if k > 0:
				var lump := 0.62 + 0.76 * IslandSetScript._vnoise(p.x * 2.6 / rx + salt * 1.3, p.y * 2.6 / rz + 7.0)
				var slope := pow(1.0 - pow(f, 1.0 / maxf(float(style["power"]), 0.05)), 0.85)
				y = maxf(_terrace(h * slope * lump, h / float(steps)), 0.32)
			ring.append(c + Vector3(p.x, y, p.y))
		pts.append(ring)
	var rock: Array = style["rock"]
	var top: Array = style["top"]
	var beach := str(spec[5]) in ["green", "low"]
	for k in rings:
		for i in n:
			var j := (i + 1) % n
			for tri: Array in [[pts[k][i], pts[k][j], pts[k + 1][i]], [pts[k][j], pts[k + 1][j], pts[k + 1][i]]]:
				var p0: Vector3 = tri[0]
				var p1: Vector3 = tri[1]
				var p2: Vector3 = tri[2]
				var nn := (p1 - p0).cross(p2 - p0)
				if nn.length_squared() < 0.00001:
					continue
				var flat := absf(nn.normalized().y)
				var mid := (p0 + p1 + p2) / 3.0
				var up := clampf(mid.y / h, 0.0, 1.0)
				var v := _rng.randf()
				var col: Color = (rock[0] as Color).lerp(rock[1], clampf(up + v * 0.3, 0.0, 1.0))
				if flat > 0.72 and mid.y > 0.5:
					col = (top[0] as Color).lerp(top[1], v)
				elif beach and mid.y < 0.7:
					col = SAND.darkened(v * 0.12)
				b.tri(p0, p1, p2, col, col, col, Vector3(mid.x - c.x, absf(nn.normalized().y) * 40.0 + 0.5, mid.z - c.z))
				if flat > 0.72 and mid.y > 0.9 and _rng.randf() < float(style["pines"]) * 0.45:
					var s := _rng.randf_range(0.9, 1.7)
					_pines.append(Transform3D(Basis(Vector3.UP, v * TAU).scaled(Vector3(s, s, s)), mid - Vector3(0.0, 0.7 * s, 0.0)))
					_pine_colors.append(Color(0.18, 0.33, 0.25).lerp(Color(0.30, 0.45, 0.31), _rng.randf()))
	# Surf where the sea meets the rock.
	for i in n:
		var j := (i + 1) % n
		var o0 := (pts[0][i] - c) * Vector3(1.0, 0.0, 1.0)
		var o1 := (pts[0][j] - c) * Vector3(1.0, 0.0, 1.0)
		var lift := Vector3(0.0, 0.10, 0.0)
		var wide := 0.35 + _rng.randf() * 0.5
		b.tri(c + o0 * 0.95 + lift, c + o1 * 0.95 + lift, c + o0 + o0.normalized() * wide + lift, SURF, SURF, SURF, Vector3.UP)
		b.tri(c + o1 * 0.95 + lift, c + o1 + o1.normalized() * wide + lift, c + o0 + o0.normalized() * wide + lift, SURF, SURF, SURF, Vector3.UP)


static func _terrace(y: float, step: float) -> float:
	var k := floorf(y / step)
	return (k + smoothstep(0.45, 0.95, y / step - k)) * step


func _commit(parent: Node3D, b: KestrelSet.Batch) -> void:
	if not b.verts.is_empty():
		var mi := MeshInstance3D.new()
		mi.name = "Land"
		mi.mesh = b.mesh()
		mi.material_override = HarborArt.batch_material(0.95)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
	if not _pines.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = IslandSetScript.pine_canopy_mesh()
		mm.instance_count = _pines.size()
		for i in _pines.size():
			mm.set_instance_transform(i, _pines[i])
			mm.set_instance_color(i, _pine_colors[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Pines"
		mmi.multimesh = mm
		mmi.material_override = HarborArt.batch_material(0.95)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)
		_pines.clear()
		_pine_colors.clear()


# --------------------------------------------------- what makes each place ----

func _at(x: float, y: float, z: float, yaw: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))


## A gabled house, ridge along local x.
func _house(b: KestrelSet.Batch, xf: Transform3D, size: Vector3, wall: Color, roof: Color) -> void:
	b.box(size, xf.translated_local(Vector3(0.0, size.y * 0.5, 0.0)), wall)
	b.prism(size.x + 0.4, size.z + 0.5, size.z * 0.62, xf.translated_local(Vector3(0.0, size.y, 0.0)), roof)
	var glass := Color(0.24, 0.31, 0.35)
	for wx: float in [-0.28, 0.28]:
		b.box(Vector3(size.x * 0.16, size.y * 0.32, 0.1), xf.translated_local(Vector3(size.x * wx, size.y * 0.55, -size.z * 0.5 - 0.02)), glass)
	b.box(Vector3(size.x * 0.16, size.y * 0.55, 0.1), xf.translated_local(Vector3(0.0, size.y * 0.28, -size.z * 0.5 - 0.02)), HarborArt.CREAM)


func _add_cottages(b: KestrelSet.Batch) -> void:
	var walls: Array[Color] = [HarborArt.SHED_RED, HarborArt.SHED_OCHRE, HarborArt.CREAM, HarborArt.SHED_SLATE]
	for i in 7:
		var x := -27.0 + float(i) * 6.2 + _rng.randf_range(-1.0, 1.0)
		_house(b, _at(x, 0.7, 64.5 + _rng.randf() * 2.0, _rng.randf_range(-0.25, 0.25)), Vector3(3.2, 2.0, 2.4), walls[i % 4], HarborArt.ROOF_DARK)


func _add_jetty(b: KestrelSet.Batch) -> void:
	for i in 8:
		b.box_at(Vector3(1.5, 0.12, 0.9), Vector3(-9.0, 0.95, 62.0 - float(i)), HarborArt.TIMBER.darkened(_rng.randf() * 0.15))
		if i % 2 == 0:
			for side: float in [-0.7, 0.7]:
				b.post(Vector3(-9.0 + side, -0.6, 62.0 - float(i)), 0.12, 2.0, HarborArt.PILING)


## A gaff-rigged boat working the shelf.
func _add_sail(b: KestrelSet.Batch) -> void:
	var o := Vector3(13.0, 0.0, 58.0)
	b.box(Vector3(5.0, 0.8, 1.5), _at(o.x, 0.45, o.z, 0.2), HarborArt.SHED_SLATE)
	b.box(Vector3(5.3, 0.14, 1.6), _at(o.x, 0.9, o.z, 0.2), HarborArt.CREAM)
	b.post(o + Vector3(0.0, 0.8, 0.0), 0.09, 6.4, HarborArt.TIMBER_DARK)
	b.tri(o + Vector3(0.15, 1.6, 0.0), o + Vector3(3.1, 1.6, -0.4), o + Vector3(0.15, 6.8, 0.0), HarborArt.CREAM, HarborArt.CREAM, HarborArt.CREAM, Vector3.FORWARD)
	b.tri(o + Vector3(-0.15, 1.6, 0.0), o + Vector3(-2.6, 1.4, 0.4), o + Vector3(-0.15, 6.2, 0.0), HarborArt.SHED_RED, HarborArt.SHED_RED, HarborArt.SHED_RED, Vector3.FORWARD)


## Striped iron daymark on the near skerry.
func _add_beacon(b: KestrelSet.Batch) -> void:
	var o := Vector3(24.0, 1.1, 36.0)
	for i in 5:
		b.frustum(0.42 - 0.05 * float(i), 0.37 - 0.05 * float(i), 0.7, _at(o.x, o.y + 0.7 * float(i), o.z), HarborArt.SHED_RED if i % 2 == 0 else HarborArt.CREAM)
	b.frustum(0.5, 0.0, 0.7, _at(o.x, o.y + 3.5, o.z), HarborArt.IRON)


func _add_seals(b: KestrelSet.Batch) -> void:
	for spec: Array in [[-18.4, 34.4, 0.5], [-16.4, 34.2, 2.4], [-14.9, 35.0, 0.2], [17.4, 37.2, 2.7], [19.2, 36.9, 0.4], [21.0, 37.5, 2.2], [1.0, 58.4, 0.6], [3.6, 58.6, 2.6]]:
		var coat := Color(0.36, 0.37, 0.39).lerp(Color(0.62, 0.58, 0.52), _rng.randf())
		var xf := _at(float(spec[0]), 1.65, float(spec[1]), float(spec[2]))
		var body := xf * Transform3D(Basis(Vector3.BACK, -PI * 0.5 + 0.12), Vector3(-0.9, 0.3, 0.0))
		b.frustum(0.10, 0.34, 0.7, body, coat, 8)
		b.frustum(0.34, 0.36, 0.6, body.translated_local(Vector3(0.0, 0.7, 0.0)), coat, 8)
		b.frustum(0.36, 0.2, 0.45, body.translated_local(Vector3(0.0, 1.3, 0.0)), coat, 8)
		var head := xf * Transform3D(Basis(Vector3.BACK, -0.5), Vector3(0.78, 0.42, 0.0))
		b.frustum(0.22, 0.2, 0.36, head, coat, 8)
		b.frustum(0.2, 0.08, 0.16, head.translated_local(Vector3(0.0, 0.36, 0.0)), coat, 8)
		b.box(Vector3(0.18, 0.12, 0.16), head.translated_local(Vector3(0.2, 0.26, 0.0)), coat.darkened(0.35))
		b.box(Vector3(0.45, 0.05, 0.2), xf.translated_local(Vector3(0.4, 0.08, 0.36)), coat.darkened(0.2))


## Flat pans of drift ice.
func _add_floes(b: KestrelSet.Batch) -> void:
	for i in 26:
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := _rng.randf_range(26.0, 62.0)
		var x := side * _rng.randf_range(14.0 if z < 40.0 else 3.0, 12.0 + z * 0.6)
		var r := _rng.randf_range(0.7, 2.4)
		b.frustum(r, r * 0.9, 0.3, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(1.0, 1.0, _rng.randf_range(0.6, 0.95))), Vector3(x, 0.02, z)), ICE.lerp(SNOW, _rng.randf_range(0.5, 1.0)), 7)


## A sea arch, far out over the drop.
func _add_arch(b: KestrelSet.Batch) -> void:
	var c0: Color = STYLES["dark"]["rock"][0]
	var c1: Color = STYLES["dark"]["rock"][1]
	var o := Vector3(-24.0, 0.0, 68.0)
	var prev := Vector3.ZERO
	for i in 13:
		var a := PI * float(i) / 12.0
		var p := o + Vector3(-cos(a) * 7.0, sin(a) * 9.5 - 0.6, sin(a) * 0.8)
		if i > 0:
			b.beam(prev, p + (p - prev) * 0.25, _rng.randf_range(2.6, 3.6), c0.lerp(c1, _rng.randf()), _rng.randf_range(2.4, 3.6))
		prev = p


## A whale's back and tail, resting at the surface.
func _add_whale(b: KestrelSet.Batch) -> void:
	var skin := Color(0.20, 0.26, 0.32)
	var o := _at(12.0, -0.5, 52.0, 0.35)
	b.frustum(1.0, 1.25, 2.6, o * Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(-2.6, 0.0, 0.0)), skin, 10)
	b.frustum(1.25, 0.6, 2.8, o * Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(0.0, 0.0, 0.0)), skin, 10)
	b.prism(1.0, 0.3, 0.5, o.translated_local(Vector3(1.4, 1.1, 0.0)), skin)
	b.frustum(0.42, 0.2, 1.9, o * Transform3D(Basis(Vector3.BACK, 0.35), Vector3(-6.0, 0.0, 0.0)), skin, 8)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(0.55, 0.14, 1.5), o * Transform3D(Basis(Vector3.RIGHT, side * 0.3), Vector3(-6.75, 1.95, side * 0.75)), skin)


## Saltbridge from the sea: tall houses, the clock tower and the cannery stack.
func _add_town(b: KestrelSet.Batch) -> void:
	var walls: Array[Color] = [Color(0.80, 0.46, 0.36), HarborArt.SHED_OCHRE, HarborArt.CREAM, Color(0.62, 0.32, 0.25), HarborArt.SHED_SLATE]
	for row in 2:
		for i in 11:
			var x := -34.0 + float(i) * 4.3 + float(row) * 2.0
			_house(b, _at(x, 0.8 + float(row) * 1.6, 65.6 + float(row) * 4.0), Vector3(3.5, _rng.randf_range(3.0, 4.6), 3.0), walls[(i * 2 + row) % 5], Color(0.55, 0.26, 0.20) if (i + row) % 3 == 0 else HarborArt.ROOF_DARK)
	b.box_at(Vector3(27.0 * 2.0, 1.6, 1.2), Vector3(-10.0, 0.3, 63.4), HarborArt.STONE)
	b.box_at(Vector3(2.8, 9.5, 2.8), Vector3(-3.0, 5.4, 68.0), HarborArt.CREAM)
	b.frustum(2.3, 0.0, 3.6, _at(-3.0, 10.1, 68.0, PI * 0.25), Color(0.29, 0.45, 0.42), 4)
	b.frustum(1.0, 1.0, 0.12, _at(-3.0, 8.4, 66.5) * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO), HarborArt.IRON, 12)
	b.frustum(1.0, 0.7, 11.0, _at(11.0, 1.0, 71.0), Color(0.62, 0.32, 0.25))


## Kestrel's lighthouse on its rock.
func _add_light(b: KestrelSet.Batch) -> void:
	var o := Vector3(-24.0, 6.0, 55.0)
	for i in 4:
		b.frustum(1.25 - 0.13 * float(i), 1.12 - 0.13 * float(i), 1.7, _at(o.x, o.y + 1.7 * float(i), o.z), HarborArt.CREAM if i % 2 == 0 else HarborArt.SHED_RED, 10)
	b.frustum(1.2, 1.2, 0.25, _at(o.x, o.y + 6.8, o.z), HarborArt.IRON, 10)
	b.frustum(0.6, 0.6, 1.1, _at(o.x, o.y + 7.05, o.z), HarborArt.LANTERN, 10)
	b.frustum(0.95, 0.0, 0.9, _at(o.x, o.y + 8.15, o.z), HarborArt.SHED_RED, 10)
	_house(b, _at(o.x + 4.0, 5.0, o.z - 1.0), Vector3(3.2, 1.8, 2.2), HarborArt.CREAM, HarborArt.ROOF_DARK)


## The old cannery: saw-tooth sheds on piles, two stacks and a loading crane.
func _add_cannery(b: KestrelSet.Batch) -> void:
	var brick := Color(0.55, 0.30, 0.25)
	for i in 4:
		_house(b, _at(8.0 + float(i) * 6.4, 1.6, 62.0, PI * 0.5 if i % 2 == 0 else 0.0), Vector3(5.8, 3.4 + float(i % 2), 5.6), brick if i % 2 == 0 else HarborArt.SHED_SLATE, HarborArt.ROOF_DARK)
	b.box_at(Vector3(30.0, 0.3, 4.0), Vector3(17.0, 1.5, 57.6), HarborArt.TIMBER)
	for i in 11:
		b.post(Vector3(3.0 + float(i) * 2.8, -0.6, 56.0), 0.2, 2.2, HarborArt.PILING)
	for spec: Array in [[12.5, 13.0], [24.0, 10.0]]:
		b.frustum(1.0, 0.65, float(spec[1]), _at(float(spec[0]), 1.6, 66.0), brick.darkened(0.1), 9)
		b.frustum(0.8, 0.8, 0.5, _at(float(spec[0]), 1.4 + float(spec[1]), 66.0), HarborArt.IRON, 9)
	b.post(Vector3(1.6, 1.6, 57.6), 0.25, 6.0, HarborArt.IRON)
	b.beam(Vector3(2.8, 6.4, 57.6), Vector3(-5.0, 9.4, 55.6), 0.3, HarborArt.SHED_OCHRE)
	b.beam(Vector3(-4.8, 9.3, 55.6), Vector3(-4.8, 4.4, 55.6), 0.07, HarborArt.ROPE)


## The wreck that gave Widow's Drop its name.
func _add_wreck(b: KestrelSet.Batch) -> void:
	var o := Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.BACK, 0.28) * Basis(Vector3.RIGHT, 0.3), Vector3(-13.0, 0.4, 44.0))
	var hull := Color(0.27, 0.23, 0.21)
	b.box(Vector3(8.0, 0.35, 0.4), o, hull)
	for i in 7:
		var x := -3.4 + float(i) * 1.15
		var tall := 2.6 - absf(float(i) - 2.6) * 0.3
		for side: float in [-1.0, 1.0]:
			b.beam(o * Vector3(x, 0.1, 0.0), o * Vector3(x, tall * 0.5, side * 1.4), 0.2, hull)
			b.beam(o * Vector3(x, tall * 0.5, side * 1.4), o * Vector3(x, tall, side * 1.5), 0.18, hull.lightened(0.06))
	b.beam(o * Vector3(-0.6, 0.2, 0.0), o * Vector3(-0.6, 7.6, 0.0), 0.24, HarborArt.TIMBER_DARK)
	b.beam(o * Vector3(-2.4, 5.6, 0.0), o * Vector3(1.3, 5.9, 0.0), 0.15, HarborArt.TIMBER_DARK)
	b.tri(o * Vector3(-2.2, 5.5, 0.0), o * Vector3(0.6, 5.7, 0.0), o * Vector3(-1.4, 3.2, 0.2), HarborArt.CREAM.darkened(0.3), HarborArt.CREAM.darkened(0.3), HarborArt.CREAM.darkened(0.4), Vector3.FORWARD)


## Rafts of kelp at the surface. They frame the
## water and leave the casting lane open.
func _add_kelp() -> void:
	var b := KestrelSet.Batch.new()
	for i in 5: # one plant: arched blades around a float
		var a := TAU * float(i) / 5.0
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := out.cross(Vector3.UP) * 0.13
		var c0 := Color(0.24, 0.29, 0.13)
		var c1 := Color(0.44, 0.43, 0.18)
		var m := out * 0.55 + Vector3(0.0, 0.32, 0.0)
		b.tri(side, -side, m + side, c0, c0, c1, Vector3.UP)
		b.tri(-side, m - side, m + side, c0, c1, c1, Vector3.UP)
		b.tri(m + side, m - side, out * 1.25, c1, c1, c0, Vector3.UP)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = b.mesh()
	mm.instance_count = 150
	for i in mm.instance_count:
		var raft := i / 10
		var side := -1.0 if raft % 2 == 0 else 1.0
		var z := 11.0 + float(raft) * 2.7
		var x := side * (9.0 + z * 0.32 + float(raft % 3) * 2.2)
		var s := _rng.randf_range(0.7, 1.3)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s)),
			Vector3(x + _rng.randfn(0.0, 1.5), 0.03, z + _rng.randfn(0.0, 1.0))))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Kelp"
	mmi.multimesh = mm
	var mat := HarborArt.batch_material(0.8).duplicate() as StandardMaterial3D
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

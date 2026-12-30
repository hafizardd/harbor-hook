extends RefCounted
## Ground plan of Skarra Isle (M20 #171): terrace walls, stairs, footpaths and the
## footprints nothing may grow in. Plain data and maths, no nodes, so the terrain,
## the scatter, the town and its villagers all agree on where a path runs.
## No class_name: preload it. Heights come from island_set.gd.

## Dry-stone terrace walls: [z of the face, ground below, ground above].
const WALLS: Array = [[-10.3, 1.15, 1.85], [-13.9, 1.85, 3.05], [-17.35, 3.05, 4.25]]
const WALL_HALF_X := 12.35
const WALL_THICK := 0.16 # the ground behind a face rises over this depth, inside the stones
## Stone stairs up the terraces: [centre x, width, z of the top, z of the foot, ground below, ground above].
const STAIRS: Array = [
	[-0.7, 1.7, -10.3, -9.15, 1.15, 1.85],   # quay to the square
	[-0.7, 1.5, -13.9, -12.5, 1.85, 3.05],   # square to the festival green
	[-0.6, 1.3, -17.35, -15.95, 3.05, 4.25], # green to the church
	[-5.55, 0.8, -13.9, -12.5, 1.85, 3.05],  # alley beside the cafe
	[5.02, 0.86, -13.9, -12.5, 1.85, 3.05],  # alley beside the old boathouse
	[9.0, 0.8, -17.35, -15.95, 3.05, 4.25],  # alley beside the boat club
	[-8.2, 0.9, -17.35, -15.95, 3.05, 4.25], # alley beside the net-maker's
]
const RISER := 0.2

## Footpaths as polylines on the ground plan. kind: "cobble" (stone kerbs and
## setts), "gravel" (kerb stones, log steps where it is steep) or "boards" (sand).
const PATHS: Array = [
	{"id": "quay_lane", "kind": "cobble", "width": 1.7, "points": [Vector2(-1.0, -5.9), Vector2(-0.9, -7.6), Vector2(-0.7, -9.15)]},
	{"id": "square", "kind": "cobble", "width": 1.7, "points": [Vector2(-0.7, -10.36), Vector2(-0.7, -12.5)]},
	{"id": "green_lane", "kind": "cobble", "width": 1.5, "points": [Vector2(-0.7, -13.96), Vector2(-0.6, -15.95)]},
	{"id": "low_street", "kind": "cobble", "width": 0.72, "points": [Vector2(-12.0, -10.8), Vector2(12.1, -10.8)]},
	{"id": "mid_street", "kind": "cobble", "width": 0.62, "points": [Vector2(-11.9, -14.42), Vector2(12.0, -14.42)]},
	{"id": "high_street", "kind": "cobble", "width": 0.6, "points": [Vector2(-11.7, -17.82), Vector2(11.4, -17.82)]},
	{"id": "cafe_alley", "kind": "cobble", "width": 0.66, "points": [Vector2(-5.55, -10.8), Vector2(-5.55, -12.5)]},
	{"id": "boathouse_alley", "kind": "cobble", "width": 0.7, "points": [Vector2(5.02, -10.8), Vector2(5.02, -12.5)]},
	{"id": "club_alley", "kind": "cobble", "width": 0.62, "points": [Vector2(9.0, -14.42), Vector2(9.0, -15.95)]},
	{"id": "net_alley", "kind": "cobble", "width": 0.66, "points": [Vector2(-8.2, -14.42), Vector2(-8.2, -15.95)]},
	{"id": "headland", "kind": "gravel", "width": 0.86, "points": [Vector2(12.1, -10.8), Vector2(12.1, -9.0), Vector2(12.6, -8.2), Vector2(13.75, -7.6), Vector2(13.7, -6.4), Vector2(13.1, -4.4), Vector2(12.1, -2.9)]},
	{"id": "keeper", "kind": "gravel", "width": 0.7, "points": [Vector2(13.75, -7.3), Vector2(14.7, -7.05), Vector2(15.55, -7.3)]},
	{"id": "ferry", "kind": "gravel", "width": 0.86, "points": [Vector2(13.7, -5.9), Vector2(14.7, -3.9), Vector2(15.7, -1.9), Vector2(16.2, -0.55)]},
	{"id": "beach", "kind": "gravel", "width": 0.86, "points": [Vector2(-12.0, -10.8), Vector2(-12.05, -9.4), Vector2(-12.05, -5.8), Vector2(-13.2, -5.5), Vector2(-14.45, -5.0)]},
	{"id": "sand", "kind": "boards", "width": 0.86, "points": [Vector2(-14.45, -5.0), Vector2(-14.6, -3.4), Vector2(-15.1, -1.6), Vector2(-15.0, 0.4), Vector2(-14.3, 1.7)]},
	{"id": "slipway", "kind": "boards", "width": 0.7, "points": [Vector2(-14.6, -3.4), Vector2(-14.35, -2.1)]},
	{"id": "boathouse", "kind": "boards", "width": 0.7, "points": [Vector2(-15.1, -1.6), Vector2(-16.4, -1.0), Vector2(-17.5, -0.45)]},
	{"id": "ridge", "kind": "gravel", "width": 0.7, "points": [Vector2(-3.0, -17.82), Vector2(-3.15, -19.8), Vector2(-2.75, -21.2), Vector2(-1.5, -22.0)]},
]

## Plots a-h of data/plots.json: x, z, width, depth.
const PLOTS: Array = [
	Rect2(-4.0, -2.9, 5.2, 4.4), Rect2(-5.4, 1.0, 2.4, 2.8), Rect2(1.65, -1.1, 3.2, 3.1), Rect2(1.8, -3.95, 3.0, 2.4),
	Rect2(-7.5, -8.0, 3.4, 3.2), Rect2(1.1, -8.0, 3.4, 3.2), Rect2(-11.5, -8.0, 3.4, 3.2), Rect2(5.1, -8.65, 3.4, 3.2),
]
## Everything else that stands on the island (houses, projects, church, cranes).
const BUILDINGS: Array = [
	Rect2(-12.4, -13.75, 3.0, 2.95), Rect2(-9.2, -13.75, 3.1, 2.95), Rect2(-5.2, -13.5, 3.0, 2.7), Rect2(1.65, -13.45, 2.7, 2.6),
	Rect2(5.8, -13.95, 3.1, 3.15), Rect2(9.4, -13.75, 3.0, 2.95),
	Rect2(-11.6, -17.05, 2.6, 2.4), Rect2(-7.4, -17.0, 3.6, 2.2), Rect2(1.15, -17.35, 3.1, 2.65), Rect2(5.4, -17.5, 3.0, 2.8), Rect2(9.45, -17.0, 2.5, 2.3),
	Rect2(-11.7, -20.95, 3.2, 2.85), Rect2(-7.4, -20.7, 3.4, 2.6), Rect2(-1.9, -21.0, 2.6, 3.1), Rect2(2.8, -20.7, 3.0, 2.6), Rect2(7.5, -20.7, 3.2, 2.6),
	Rect2(-5.2, -10.3, 2.8, 2.4), Rect2(2.65, -10.3, 2.3, 2.1), Rect2(15.0, -9.4, 2.0, 2.1), Rect2(9.5, -10.3, 1.4, 1.4), Rect2(10.0, -6.4, 1.2, 1.2),
	Rect2(-14.9, -2.0, 2.4, 2.9), Rect2(-20.3, -1.1, 2.8, 2.4), Rect2(-14.4, 1.7, 2.4, 1.6), Rect2(14.9, -0.6, 2.6, 2.4),
]
const LIGHTHOUSE := Vector2(10.4, -1.6)

## Flattened path segments [a, b, half width, kind, id], built once per run.
static var _segments: Array = []


static func segments() -> Array:
	if _segments.is_empty():
		for path: Dictionary in PATHS:
			var pts: Array = path["points"]
			for i in pts.size() - 1:
				_segments.append([pts[i], pts[i + 1], float(path["width"]) * 0.5, str(path["kind"]), str(path["id"])])
	return _segments


static func _to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	return p.distance_to(a + ab * clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0))


## Metres from the edge of the nearest path of [param kind] ("" = any); below 0 on it.
static func path_distance(x: float, z: float, kind: String = "") -> float:
	var p := Vector2(x, z)
	var best := 99.0
	for s: Array in segments():
		if kind == "" or str(s[3]) == kind:
			best = minf(best, _to_segment(p, s[0], s[1]) - float(s[2]))
	return best


static func rect_distance(r: Rect2, p: Vector2) -> float:
	var d := (p - r.get_center()).abs() - r.size * 0.5
	return Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length() + minf(maxf(d.x, d.y), 0.0)


## Metres to the nearest plot or building; below 0 inside one.
static func footprint_distance(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := p.distance_to(LIGHTHOUSE) - 1.5
	for r: Rect2 in PLOTS:
		best = minf(best, rect_distance(r, p))
	for r: Rect2 in BUILDINGS:
		best = minf(best, rect_distance(r, p))
	return best


## Metres to the nearest stair; below 0 on one.
static func stair_distance(x: float, z: float) -> float:
	var best := 99.0
	for s: Array in STAIRS:
		best = minf(best, rect_distance(stair_rect(s), Vector2(x, z)))
	return best


static func stair_rect(s: Array) -> Rect2:
	return Rect2(float(s[0]) - float(s[1]) * 0.5, float(s[2]), float(s[1]), float(s[3]) - float(s[2]))


## True where a plant or stone of [param radius] may stand: off the plots, the
## buildings, the stairs, the walls and the paths.
static func is_open_ground(x: float, z: float, radius: float = 0.1) -> bool:
	if absf(x) <= WALL_HALF_X + 0.1:
		for w: Array in WALLS:
			if absf(z - float(w[0])) < 0.2 + radius:
				return false
	return path_distance(x, z) > radius and footprint_distance(x, z) > radius and stair_distance(x, z) > radius


## Height of a stair tread at (x, z), or -99 where there is no stair.
static func tread_height(x: float, z: float) -> float:
	for s: Array in STAIRS:
		if stair_rect(s).has_point(Vector2(x, z)):
			var steps := roundi((float(s[5]) - float(s[4])) / RISER)
			var t := (float(s[3]) - z) / (float(s[3]) - float(s[2]))
			return float(s[4]) + (float(s[5]) - float(s[4])) * clampf(ceilf(t * steps) / steps, 0.0, 1.0)
	return -99.0


# ------------------------------------------------------------------- noise ----

static func hash2(x: float, y: float) -> float:
	return fposmod(sin(x * 12.9898 + y * 78.233) * 43758.5453, 1.0)


## Smooth 2D value noise (0..1) so terrain colours blend instead of checkering.
static func vnoise(x: float, z: float) -> float:
	var ix := floorf(x)
	var iz := floorf(z)
	var fx := x - ix
	var fz := z - iz
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uz := fz * fz * (3.0 - 2.0 * fz)
	return lerpf(lerpf(hash2(ix, iz), hash2(ix + 1.0, iz), ux), lerpf(hash2(ix, iz + 1.0), hash2(ix + 1.0, iz + 1.0), ux), uz)


## Ground cover fields, 0..1. The terrain colours and the scatter read the same
## ones, so heather grows on heather ground and flowers stand in drifts.
static func heather_field(x: float, z: float) -> float:
	return smoothstep(0.56, 0.74, vnoise(x * 0.31 + 31.0, z * 0.31 + 5.0) * 0.72 + vnoise(x * 0.9 + 2.0, z * 0.9 + 8.0) * 0.28)


static func dry_field(x: float, z: float) -> float:
	return smoothstep(0.52, 0.80, vnoise(x * 0.26 + 14.0, z * 0.26 + 40.0) * 0.7 + vnoise(x * 0.8 + 6.0, z * 0.8 + 1.0) * 0.3)


static func moss_field(x: float, z: float) -> float:
	return smoothstep(0.46, 0.76, vnoise(x * 0.38 + 55.0, z * 0.38 + 21.0))


static func flower_field(x: float, z: float) -> float:
	return smoothstep(0.60, 0.80, vnoise(x * 0.62 + 77.0, z * 0.62 + 13.0))


# ---------------------------------------------------------- rendered ground ----

## Vertex grid of the rendered terrain, filled by island_set.gd: columns and rows,
## height, shore distance, and coarse distance to paths and footprints.
static var grid_x := PackedFloat32Array()
static var grid_z := PackedFloat32Array()
static var grid_h := PackedFloat32Array()
static var grid_sd := PackedFloat32Array()
static var grid_path := PackedFloat32Array()
static var grid_foot := PackedFloat32Array()


## Fills the coarse path and footprint distances (exact within 1.4 m, 9 beyond).
static func fill_masks() -> void:
	var count := grid_x.size() * grid_z.size()
	grid_path.resize(count)
	grid_path.fill(9.0)
	grid_foot.resize(count)
	grid_foot.fill(9.0)
	for s: Array in segments():
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var half := float(s[2])
		var box := Rect2(a, Vector2.ZERO).expand(b).grow(half + 1.4)
		for j in range(grid_z.bsearch(box.position.y), mini(grid_z.bsearch(box.end.y), grid_z.size())):
			for i in range(grid_x.bsearch(box.position.x), mini(grid_x.bsearch(box.end.x), grid_x.size())):
				var at := j * grid_x.size() + i
				grid_path[at] = minf(grid_path[at], _to_segment(Vector2(grid_x[i], grid_z[j]), a, b) - half)
	var solids: Array = BUILDINGS + [Rect2(LIGHTHOUSE - Vector2(1.3, 1.3), Vector2(2.6, 2.6))]
	for r: Rect2 in solids:
		var box := r.grow(1.4)
		for j in range(grid_z.bsearch(box.position.y), mini(grid_z.bsearch(box.end.y), grid_z.size())):
			for i in range(grid_x.bsearch(box.position.x), mini(grid_x.bsearch(box.end.x), grid_x.size())):
				var at := j * grid_x.size() + i
				grid_foot[at] = minf(grid_foot[at], rect_distance(r, Vector2(grid_x[i], grid_z[j])))


## Height of the terrain as drawn (the two triangles of the grid cell), so props,
## path stones and feet sit on it exactly.
static func surface_at(x: float, z: float) -> float:
	return _sample(grid_h, x, z)


static func shore_at(x: float, z: float) -> float:
	return _sample(grid_sd, x, z)


## Metres to the nearest path, from the coarse grid (9 far away).
static func path_near(x: float, z: float) -> float:
	return _sample(grid_path, x, z)


static func _sample(values: PackedFloat32Array, x: float, z: float) -> float:
	var cols := grid_x.size()
	if cols < 2:
		return 0.0
	var i := clampi(grid_x.bsearch(x, false) - 1, 0, cols - 2)
	var j := clampi(grid_z.bsearch(z, false) - 1, 0, grid_z.size() - 2)
	var u := clampf((x - grid_x[i]) / (grid_x[i + 1] - grid_x[i]), 0.0, 1.0)
	var v := clampf((z - grid_z[j]) / (grid_z[j + 1] - grid_z[j]), 0.0, 1.0)
	var at := j * cols + i
	var b := values[at + 1]
	var c := values[at + cols]
	if u + v <= 1.0:
		return values[at] + u * (b - values[at]) + v * (c - values[at])
	var d := values[at + cols + 1]
	return d + (1.0 - u) * (c - d) + (1.0 - v) * (b - d)


## Where feet go: the stair tread, or the ground with its paving.
static func walk_height(x: float, z: float) -> float:
	var tread := tread_height(x, z)
	return tread if tread > -50.0 else surface_at(x, z) + 0.03

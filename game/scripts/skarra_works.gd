extends RefCounted
## Stonework and footpaths of Skarra Isle (M20 #171): dry-stone terrace walls,
## stairs with cheeks and rails, cobbled streets, gravel trails with log steps and
## the boardwalk over the sand. Everything goes into one WorldBatch, on the ground
## as it is drawn (skarra_ground.gd surface_at), so nothing floats or sinks.
## No class_name: island_set.gd preloads it after filling the ground grid.

const Ground := preload("res://scripts/skarra_ground.gd")

const STONES: Array[Color] = [Color(0.60, 0.58, 0.54), Color(0.67, 0.64, 0.58), Color(0.54, 0.54, 0.52), Color(0.63, 0.59, 0.51)]
const SETTS: Array[Color] = [Color(0.66, 0.63, 0.57), Color(0.72, 0.68, 0.61), Color(0.60, 0.58, 0.54), Color(0.69, 0.63, 0.54)]
const MORTAR := Color(0.47, 0.44, 0.38)
const EARTH := Color(0.66, 0.56, 0.41)
const MOSS := Color(0.42, 0.51, 0.31)
const LOG := Color(0.44, 0.32, 0.22)
const PLANK := Color(0.68, 0.55, 0.40)
const PATH_LIFT := 0.022


static func build(b: WorldBatch) -> void:
	for w: Array in Ground.WALLS:
		_wall(b, float(w[0]), float(w[1]), float(w[2]))
	for s: Array in Ground.STAIRS:
		_stair(b, s)
	var paths := Ground.PATHS
	for i in paths.size():
		var path: Dictionary = paths[i]
		var kind := str(path["kind"])
		var line := _resample(path["points"] as Array, 0.46 if kind == "cobble" else 0.40)
		var half := float(path["width"]) * 0.5
		match kind:
			"cobble":
				_ribbon(b, line, half + 0.06, MORTAR, i, 0.0)
				_setts(b, line, half, i)
			"gravel":
				_ribbon(b, line, half, EARTH, i, 0.10)
				_gravel_edges(b, line, half, i)
			_:
				_boards(b, line, half)
	_fences(b)


static func _stone(seed_a: float, seed_b: float, mossy: float = 0.0) -> Color:
	var pick := int(Ground.hash2(seed_a, seed_b) * 3.99)
	var c := STONES[pick].darkened(Ground.hash2(seed_b, seed_a) * 0.12)
	return c.lerp(MOSS, mossy * 0.55 * Ground.hash2(seed_a + 3.0, seed_b + 1.0))


# ------------------------------------------------------------------- walls ----

## Courses of uneven stones with a cap; the cap opens where a stair arrives.
static func _wall(b: WorldBatch, face: float, low: float, high: float) -> void:
	var courses := 2 if high - low < 0.9 else 3
	var tall := (high - low) / float(courses)
	for c in courses:
		var x := -Ground.WALL_HALF_X - float(c % 2) * 0.2
		var y := low + tall * float(c)
		while x < Ground.WALL_HALF_X:
			var w := 0.54 + Ground.hash2(x, face + float(c)) * 0.44
			var out := 0.05 + Ground.hash2(x + 2.0, face) * 0.07
			var at := Transform3D(Basis(Vector3.RIGHT, -0.05), Vector3(x + w * 0.5, y - 0.02, face - 0.16 + out - float(c) * 0.02))
			b.slab(Vector3(w - 0.03, tall - 0.015, 0.34), at, _stone(x, face + float(c), 1.0 if c == 0 else 0.35), 0.05)
			x += w
	var cx := -Ground.WALL_HALF_X - 0.1
	while cx < Ground.WALL_HALF_X:
		var w := 0.55 + Ground.hash2(cx, face + 9.0) * 0.4
		if Ground.stair_distance(cx + w * 0.5, face + 0.05) > w * 0.35:
			b.slab(Vector3(w - 0.03, 0.15, 0.42), Transform3D(Basis(Vector3.UP, (Ground.hash2(cx, 4.0) - 0.5) * 0.06), Vector3(cx + w * 0.5, high - 0.04, face - 0.17)), _stone(cx, face + 5.0, 0.8).lightened(0.05), 0.05)
		cx += w


# ------------------------------------------------------------------ stairs ----

static func _stair(b: WorldBatch, s: Array) -> void:
	var x := float(s[0])
	var width := float(s[1])
	var z_top := float(s[2])
	var z_foot := float(s[3])
	var low := float(s[4])
	var high := float(s[5])
	var steps := roundi((high - low) / Ground.RISER)
	var deep := (z_foot - z_top) / float(steps)
	for k in steps:
		var y := low + (high - low) * float(k + 1) / float(steps)
		var z := z_foot - deep * (float(k) + 0.5)
		# Two or three slabs a step, joints staggered.
		var parts := 3 if width > 1.4 else (2 if width > 1.0 else 1)
		var left := x - width * 0.5
		for p in parts:
			var share := width / float(parts)
			if parts > 1:
				share += (0.12 if (k + p) % 2 == 0 else -0.12) * (1.0 if p < 2 else 0.0) * width / 1.5
			if p == parts - 1:
				share = x + width * 0.5 - left
			b.slab(Vector3(share - 0.015, y - low + 0.12, deep + 0.05), Transform3D(Basis.IDENTITY, Vector3(left + share * 0.5, low - 0.12, z)),
				SETTS[(k + p) % SETTS.size()].darkened(Ground.hash2(x + float(p), z) * 0.08), 0.035)
			left += share
	# Threshold flag between the cap stones
	b.slab(Vector3(width + 0.06, 0.12, 0.42), Transform3D(Basis.IDENTITY, Vector3(x, high - 0.095, z_top - 0.2)), SETTS[1], 0.03)
	# Cheek walls follow the flight; a stout stone ends each of them.
	for side: float in [-1.0, 1.0]:
		var sx := x + side * (width * 0.5 + 0.08)
		b.beam(Vector3(sx, low + 0.02, z_foot + 0.02), Vector3(sx, high + 0.02, z_top - 0.02), 0.17, _stone(sx, z_top, 0.4), 0.36)
		b.slab(Vector3(0.26, 0.42, 0.28), Transform3D(Basis.IDENTITY, Vector3(sx, low - 0.04, z_foot + 0.08)), _stone(sx, z_foot, 0.7).lightened(0.04), 0.05)
		b.slab(Vector3(0.24, 0.30, 0.26), Transform3D(Basis.IDENTITY, Vector3(sx, high - 0.04, z_top - 0.12)), _stone(sx, z_foot + 3.0, 0.3).lightened(0.06), 0.05)
	# Iron handrail on the main flights
	if width > 1.2:
		var hx := x + width * 0.5 + 0.08
		var a := Vector3(hx, low + 0.92, z_foot + 0.04)
		var c := Vector3(hx, high + 0.82, z_top - 0.1)
		b.beam(a, c, 0.05, HarborArt.IRON)
		for t: float in [0.0, 0.5, 1.0]:
			var top := a.lerp(c, t)
			b.beam(top - Vector3(0.0, 0.66, 0.0), top, 0.045, HarborArt.IRON)


# ------------------------------------------------------------------- paths ----

## [point, tangent] every [param step] metres along a polyline.
static func _resample(points: Array, step: float) -> Array:
	var out: Array = []
	for i in points.size() - 1:
		var a: Vector2 = points[i]
		var c: Vector2 = points[i + 1]
		var count := maxi(1, roundi(a.distance_to(c) / step))
		var dir := (c - a).normalized()
		for k in count:
			var t := float(k) / float(count)
			var tangent := dir
			if k == 0 and i > 0:
				tangent = (dir + (a - (points[i - 1] as Vector2)).normalized()).normalized()
			out.append([a.lerp(c, t), tangent])
		if i == points.size() - 2:
			out.append([c, dir])
	return out


static func _on_ground(p: Vector2, lift: float) -> Vector3:
	return Vector3(p.x, Ground.surface_at(p.x, p.y) + lift, p.y)


## Bed of the path: a strip draped over the terrain. [param ragged] frays its edge.
static func _ribbon(b: WorldBatch, line: Array, half: float, col: Color, index: int, ragged: float) -> void:
	var lift := PATH_LIFT + float(index) * 0.0011 # crossing paths must not flicker
	var last: Array[Vector3] = []
	for i in line.size():
		var p: Vector2 = line[i][0]
		var side := (line[i][1] as Vector2).orthogonal()
		var row: Array[Vector3] = []
		var wl := half + (Ground.hash2(p.x, p.y) - 0.4) * ragged
		var wr := half + (Ground.hash2(p.y, p.x) - 0.4) * ragged
		for k in 5:
			var t := float(k) / 4.0
			var q := p + side * lerpf(-wl, wr, t)
			row.append(_on_ground(q, lift - (0.05 if k == 0 or k == 4 else 0.0)))
		if not last.is_empty():
			for k in 4:
				var tone := col.darkened(0.10 * Ground.hash2(p.x + float(k), p.y)) if k == 0 or k == 3 else col.lightened(0.05 * Ground.hash2(p.x, p.y + float(k)))
				var up := (row[k + 1] - row[k]).cross(last[k] - row[k])
				if up.y > 0.0:
					b.quad(row[k], row[k + 1], last[k + 1], last[k], tone)
				else:
					b.quad(last[k], last[k + 1], row[k + 1], row[k], tone)
		last = row


## True where an earlier path, a stair or the gangway already covers the spot.
static func _covered(p: Vector2, index: int) -> bool:
	if Ground.stair_distance(p.x, p.y) < 0.05:
		return true
	for s: Array in Ground.segments():
		if str(s[4]) == str(Ground.PATHS[index]["id"]):
			return false
		if Ground._to_segment(p, s[0], s[1]) - float(s[2]) < 0.0:
			return true
	return false


static func _setts(b: WorldBatch, line: Array, half: float, index: int) -> void:
	var across := maxi(2, roundi(half * 2.0 / 0.42))
	var flush := str(Ground.PATHS[index]["id"]) == "quay_lane" # crew walk here, keep it level
	for i in line.size() - 1:
		var p: Vector2 = line[i][0]
		var next: Vector2 = line[i + 1][0]
		var dir := (next - p).normalized()
		var side := dir.orthogonal()
		var step := p.distance_to(next)
		var yaw := atan2(dir.x, dir.y)
		for k in across:
			var w := half * 2.0 / float(across)
			var salt := Ground.hash2(p.x * 3.1 + float(k), p.y * 2.3)
			var q := p + side * (-half + w * (float(k) + 0.5)) + dir * (step * (0.5 if k % 2 == 0 else 0.15) + (salt - 0.5) * 0.05)
			if _covered(q, index):
				continue
			var size := Vector3(w - 0.045 - salt * 0.02, 0.07, step - 0.05 - salt * 0.03)
			var pos := _on_ground(q, (-0.040 if flush else -0.018) + salt * 0.008) + Vector3(0.0, size.y * 0.5, 0.0)
			b.box(size, Transform3D(Basis(Vector3.UP, yaw + (salt - 0.5) * 0.16), pos), SETTS[int(salt * 3.99)].darkened(Ground.hash2(q.x, q.y) * 0.12))
		# Kerb stones, a little proud of the setts
		for edge: float in [-1.0, 1.0]:
			var q := p + side * edge * (half + 0.05) + dir * step * 0.5
			if _covered(q, index) or Ground.footprint_distance(q.x, q.y) < 0.0:
				continue
			var salt := Ground.hash2(q.x, q.y)
			var ksize := Vector3(0.13 + salt * 0.04, 0.12, step - 0.03)
			var kpos := _on_ground(q, -0.052 if flush else -0.03) + Vector3(0.0, ksize.y * 0.5, 0.0)
			b.box(ksize, Transform3D(Basis(Vector3.UP, yaw + (salt - 0.5) * 0.1), kpos), _stone(q.x, q.y, 0.6))


## Loose kerb stones, and log steps wherever the trail is steep.
static func _gravel_edges(b: WorldBatch, line: Array, half: float, index: int) -> void:
	for i in line.size() - 1:
		var p: Vector2 = line[i][0]
		var dir: Vector2 = line[i][1]
		var side := dir.orthogonal()
		var here := _on_ground(p, 0.0)
		for edge: float in [-1.0, 1.0]:
			var salt := Ground.hash2(p.x * 1.7 + edge, p.y)
			var q := p + side * edge * (half + 0.03 + salt * 0.09)
			if salt < 0.18 or _covered(q, index) or Ground.path_distance(q.x, q.y) < -0.12:
				continue
			var size := 0.13 + salt * 0.13
			var gsize := Vector3(size, 0.09 + salt * 0.07, size * 1.25)
			b.box(gsize, Transform3D(Basis(Vector3.UP, salt * 9.0), _on_ground(q, -0.035) + Vector3(0.0, gsize.y * 0.5, 0.0)), _stone(q.x, q.y, 0.7))
		var ahead := _on_ground(line[i + 1][0] as Vector2, 0.0)
		var run := p.distance_to(line[i + 1][0] as Vector2)
		if absf(ahead.y - here.y) / maxf(run, 0.01) > 0.28 and not _covered(p, index):
			var l := _on_ground(p - side * (half - 0.05), 0.005)
			var r := _on_ground(p + side * (half - 0.05), 0.005)
			b.pipe(l, r, 0.058, LOG.lightened(Ground.hash2(p.x, p.y) * 0.1), 6)
			for end: Vector3 in [l, r]:
				b.post(end - Vector3(0.0, 0.12, 0.0), 0.035, 0.24, LOG.darkened(0.15), 5)


static func _boards(b: WorldBatch, line: Array, half: float) -> void:
	for i in line.size() - 1:
		var p: Vector2 = line[i][0]
		var next: Vector2 = line[i + 1][0]
		var side := (line[i][1] as Vector2).orthogonal()
		var mid := (p + next) * 0.5
		var salt := Ground.hash2(mid.x, mid.y)
		var a := _on_ground(p, 0.0)
		var c := _on_ground(next, 0.0)
		var top := maxf((a.y + c.y) * 0.5, maxf(_on_ground(mid + side * half, 0.0).y, _on_ground(mid - side * half, 0.0).y))
		var along := (c - a).normalized()
		var right := Vector3(side.x, 0.0, side.y)
		var up := along.cross(right).normalized()
		if up.y < 0.0:
			up = -up
		var xf := Transform3D(Basis(right, up, right.cross(up)).rotated(Vector3.UP, (salt - 0.5) * 0.07), Vector3(mid.x, top + 0.045, mid.y))
		b.box(Vector3(half * 2.0 + (salt - 0.5) * 0.12, 0.055, a.distance_to(c) - 0.05), xf, PLANK.darkened(salt * 0.18))
		if i % 3 == 0: # bearers show at the edges
			for edge: float in [-1.0, 1.0]:
				b.post(Vector3(mid.x, top - 0.12, mid.y) + right * edge * (half - 0.08), 0.045, 0.16, LOG, 5)


# ------------------------------------------------------------------ fences ----

## Rope and post rails where a trail runs above a drop.
static func _fences(b: WorldBatch) -> void:
	var runs: Array = [
		[Vector2(14.5, -9.6), Vector2(14.45, -8.5), Vector2(14.35, -7.75)],
		[Vector2(-12.5, -10.4), Vector2(-12.5, -9.2), Vector2(-12.5, -7.9), Vector2(-12.5, -6.8)],
		[Vector2(-2.0, -22.75), Vector2(-0.9, -22.8), Vector2(0.1, -22.5)],
	]
	for run: Array in runs:
		var last := Vector3.INF
		for p: Vector2 in run:
			var foot := _on_ground(p, -0.12)
			b.post(foot, 0.055, 0.82, LOG.lightened(0.06), 6)
			var top := foot + Vector3(0.0, 0.72, 0.0)
			if last != Vector3.INF:
				b.rope(last, top, 0.09, HarborArt.ROPE, 0.04, 5)
				b.rope(last - Vector3(0.0, 0.26, 0.0), top - Vector3(0.0, 0.26, 0.0), 0.07, HarborArt.ROPE, 0.03, 4)
			last = top

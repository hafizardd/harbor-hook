extends RefCounted
## Plants, stones and shells of Skarra Isle (M20 #171), one MultiMesh per kind.
## Each spot is chosen from the same ground-cover fields that colour the terrain,
## and dropped on the terrain as it is drawn. No class_name: island_set.gd preloads it.

const Ground := preload("res://scripts/skarra_ground.gd")
const KINDS: Array[String] = ["GrassTufts", "Wildflowers", "Ferns", "HeatherBushes", "MossyRocks", "ShorePebbles"]
## How much room each kind keeps from paths, plots and walls (metres).
const ROOM := {"GrassTufts": 0.10, "Wildflowers": 0.12, "Ferns": 0.22, "HeatherBushes": 0.34, "MossyRocks": 0.32, "ShorePebbles": 0.2}
const PETALS: Array[Color] = [Color(0.97, 0.95, 0.88), Color(0.96, 0.80, 0.36), Color(0.89, 0.55, 0.60), Color(0.66, 0.60, 0.84), Color(0.93, 0.62, 0.38)]

## Kind -> {"xf": Array[Transform3D], "col": PackedColorArray}. Plain data, kept
## between visits because choosing the spots costs more than drawing them.
static var _placed: Dictionary = {}


## Adds the MultiMeshes to [param parent]; low effects draws a third of them.
static func build(parent: Node3D, low_effects: bool) -> void:
	if _placed.is_empty():
		_place_all()
	for kind in KINDS:
		var spots: Array[Transform3D] = _placed[kind]["xf"]
		var tints: PackedColorArray = _placed[kind]["col"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _mesh(kind)
		mm.instance_count = spots.size()
		for i in spots.size():
			mm.set_instance_transform(i, spots[i])
			mm.set_instance_color(i, tints[i])
		if low_effects:
			mm.visible_instance_count = int(ceilf(float(spots.size()) / 3.0))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = kind
		mmi.multimesh = mm
		var mat := HarborArt.batch_material(0.95)
		if kind == "GrassTufts" or kind == "Ferns" or kind == "Wildflowers":
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)
	apply_low_effects(parent, low_effects)


## Live graphics preset update (#250): thins dense flora and drops minor ground clutter on Low.
static func apply_low_effects(parent: Node3D, low_effects: bool) -> void:
	for kind: String in KINDS:
		var mmi := parent.get_node_or_null(kind) as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			continue
		var total := mmi.multimesh.instance_count
		if low_effects and kind in ["ShorePebbles", "Ferns"]:
			mmi.visible = false
		else:
			if kind != "Wildflowers":
				mmi.visible = true
			mmi.multimesh.visible_instance_count = int(ceilf(float(total) / 3.0)) if low_effects else total


# -------------------------------------------------------------- the choosing ----

static func _place_all() -> void:
	for kind in KINDS:
		var xf: Array[Transform3D] = []
		_placed[kind] = {"xf": xf, "col": PackedColorArray()}
	_scatter(0.62, 0.0)
	_wall_feet()
	_shoreline()
	# Shuffled, so a cut-back count thins the whole island evenly.
	for kind in KINDS:
		var xf: Array[Transform3D] = _placed[kind]["xf"]
		var col: PackedColorArray = _placed[kind]["col"]
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in range(xf.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var t := xf[i]
			xf[i] = xf[j]
			xf[j] = t
			var c := col[i]
			col[i] = col[j]
			col[j] = c
		_placed[kind]["col"] = col


static func _add(kind: String, x: float, z: float, scale: Vector3, col: Color, sink: float = 0.02) -> void:
	if not Ground.is_open_ground(x, z, float(ROOM[kind]) * maxf(scale.x, 0.7)):
		return
	var lean := (Ground.hash2(x * 3.0, z) - 0.5) * 0.2
	var basis := Basis.from_euler(Vector3(lean, Ground.hash2(x, z * 3.0) * TAU, -lean)).scaled_local(scale)
	(_placed[kind]["xf"] as Array[Transform3D]).append(Transform3D(basis, Vector3(x, Ground.surface_at(x, z) - sink, z)))
	var tints: PackedColorArray = _placed[kind]["col"]
	tints.append(col)
	_placed[kind]["col"] = tints


## Walks a jittered grid over the island and asks the cover fields what grows there.
static func _scatter(step: float, salt: float) -> void:
	var nx := int(44.0 / step)
	var nz := int(36.0 / step)
	for i in nx:
		for j in nz:
			var h1 := Ground.hash2(float(i) * 1.31 + salt, float(j) * 0.77)
			var h2 := Ground.hash2(float(j) * 1.73, float(i) * 0.59 + salt)
			var x := -24.6 + (float(i) + h1) * step
			var z := -30.0 + (float(j) + h2) * step
			var sd := Ground.shore_at(x, z)
			if sd < 0.5:
				continue
			var y := Ground.surface_at(x, z)
			var rise := maxf(absf(Ground.surface_at(x + 0.3, z) - y), absf(Ground.surface_at(x, z + 0.3) - y))
			if rise > 0.24:
				continue # nothing holds on a cliff
			var roll := Ground.hash2(x * 2.7, z * 3.9)
			var size := 0.78 + Ground.hash2(z, x) * 0.5
			var sand := x < -12.4 and z > -7.4 and y < 1.25 and x > -18.6
			var quay := absf(x) < 12.5 and z > -10.2
			if quay:
				# Short grass only: this is where the crew walks and the plots are.
				if roll < 0.16:
					_add("GrassTufts", x, z, Vector3.ONE * size * 0.62, Color(0.86, 0.92, 0.72))
				elif roll > 0.95:
					_add("Wildflowers", x, z, Vector3.ONE * size * 0.7, PETALS[0])
				continue
			if sand:
				if roll < 0.07 + 0.22 * smoothstep(1.6, 3.2, sd):
					_add("GrassTufts", x, z, Vector3(size, size * 1.35, size), Color(1.0, 0.92, 0.66)) # marram
				elif roll > 0.985:
					_add("MossyRocks", x, z, Vector3.ONE * size * 0.3, Color(1.0, 0.94, 0.86))
				continue
			var heather := Ground.heather_field(x, z) * (1.0 if y > 2.2 or x > 12.0 else 0.35)
			var flowers := Ground.flower_field(x, z)
			var dry := Ground.dry_field(x, z)
			var wood := z < -20.8 or absf(x) > 13.0 and z < -9.0
			if roll < 0.50 * heather:
				var mauve := Color(0.62, 0.44, 0.54).lerp(Color(0.50, 0.36, 0.44), Ground.hash2(x, z))
				_add("HeatherBushes", x, z, Vector3(size, size * 0.72, size), mauve)
			elif roll < 0.50 * heather + 0.62 * flowers:
				var bed := int(Ground.hash2(floorf(x * 0.33), floorf(z * 0.33)) * 4.99)
				_add("Wildflowers", x, z, Vector3.ONE * size * 1.08, PETALS[bed])
			elif roll > 0.955:
				_add("MossyRocks", x, z, Vector3(size, size * 0.8, size * 0.9) * 0.42, Color.WHITE)
			elif roll > 0.915 and wood:
				_add("HeatherBushes", x, z, Vector3.ONE * size * 1.1, Color(0.56, 0.72, 0.42)) # juniper
			elif roll > 0.80 and wood and Ground.moss_field(x, z) > 0.25:
				_add("Ferns", x, z, Vector3.ONE * size, Color(0.92, 1.0, 0.84))
			elif roll < 0.50 * heather + 0.62 * flowers + 0.17:
				_add("GrassTufts", x, z, Vector3.ONE * size, Color(0.92, 1.0, 0.78).lerp(Color(1.12, 0.98, 0.62), dry))


## Ferns, moss stones and flowers in the damp corner under each terrace wall.
static func _wall_feet() -> void:
	for w: Array in Ground.WALLS:
		var face := float(w[0])
		var x := -12.0
		while x < 12.2:
			var h := Ground.hash2(x * 2.1, face)
			var z := face + 0.42 + h * 0.12
			if h < 0.34:
				_add("Ferns", x, z, Vector3.ONE * (0.62 + h * 0.6), Color(0.9, 1.0, 0.82))
			elif h < 0.58:
				_add("Wildflowers", x, z, Vector3.ONE * (0.75 + h * 0.4), PETALS[int(Ground.hash2(floorf(x * 0.4), face) * 4.99)])
			elif h < 0.72:
				_add("GrassTufts", x, z, Vector3.ONE * h, Color(0.9, 1.0, 0.78))
			# Tufts hang over the cap stones as well.
			if h > 0.45:
				_add("GrassTufts", x + 0.2, face - 0.56, Vector3.ONE * (0.5 + h * 0.3), Color(0.92, 1.0, 0.78))
			x += 0.36


## Pebbles and tide rocks along the water, thicker in the coves.
static func _shoreline() -> void:
	var i := 0
	var x := -24.6
	while x < 20.0:
		var z := -29.8
		while z < 6.4:
			i += 1
			var px := x + (Ground.hash2(x, z) - 0.5) * 0.7
			var pz := z + (Ground.hash2(z, x) - 0.5) * 0.7
			var sd := Ground.shore_at(px, pz)
			var quay := absf(px) <= 13.0 and pz > -6.4 and pz < -4.0
			if sd > 0.06 and sd < 1.35 and not quay and not (px > 14.8 and px < 17.6 and pz > -1.0):
				var y := Ground.surface_at(px, pz)
				var roll := Ground.hash2(px * 1.9, pz * 2.7)
				var sand := px < -12.4 and pz > -7.4 and px > -18.6
				var thick := 0.62 * smoothstep(0.35, 0.7, Ground.vnoise(px * 0.5 + 3.0, pz * 0.5 + 66.0))
				if y < 1.0 and roll < (0.12 if sand else 0.16) + thick * (0.5 if sand else 1.0):
					_add("ShorePebbles", px, pz, Vector3.ONE * (0.8 + Ground.hash2(px, pz) * 0.6), Color.WHITE.darkened(0.16 * Ground.hash2(pz, px) + 0.14 * (1.0 - smoothstep(0.1, 0.5, y))))
				elif roll > (0.955 if sand else 0.84):
					var s := 0.30 + Ground.hash2(pz * 2.0, px) * 0.46
					_add("MossyRocks", px, pz, Vector3(s, s * 0.8, s * 0.92), Color(0.92, 0.94, 0.94).darkened(0.18 * (1.0 - smoothstep(0.1, 0.7, y))), 0.05)
			z += 0.72
		x += 0.72


# ---------------------------------------------------------------- the meshes ----

static func _mesh(kind: String) -> ArrayMesh:
	var b := WorldBatch.new()
	match kind:
		"GrassTufts":
			for i in 7:
				var a := TAU * float(i) / 7.0 + float(i % 3) * 0.3
				var out := Vector3(cos(a), 0.0, sin(a))
				var reach := 0.10 + 0.05 * float(i % 3)
				_blade(b, out * 0.03, out * reach + Vector3(0.0, 0.24 + 0.05 * float(i % 2), 0.0), 0.06, Color(0.38, 0.50, 0.28), Color(0.58, 0.68, 0.38))
		"Wildflowers":
			for i in 5:
				var a := TAU * float(i) / 5.0 + 0.4
				var at := Vector3(cos(a), 0.0, sin(a)) * (0.10 + 0.05 * float(i % 2))
				var top := at * 1.35 + Vector3(0.0, 0.20 + 0.05 * float(i % 3), 0.0)
				_blade(b, at * 0.5, top, 0.03, Color(0.36, 0.50, 0.28), Color(0.44, 0.58, 0.32))
				_blade(b, at * 0.4, at * 2.0 + Vector3(0.0, 0.11, 0.0), 0.05, Color(0.36, 0.50, 0.28), Color(0.50, 0.62, 0.36))
				b.blob(Vector3(0.058, 0.040, 0.058), Transform3D(Basis.IDENTITY, top + Vector3(0.0, 0.01, 0.0)), Color(1.04, 1.04, 1.04), 5, 3)
		"Ferns":
			for i in 7:
				var a := TAU * float(i) / 7.0
				var out := Vector3(cos(a), 0.0, sin(a))
				_frond(b, out, 0.34 + 0.05 * float(i % 2), 0.20 + 0.05 * float(i % 3))
		"HeatherBushes":
			for spec: Array in [[Vector3(0, 0.10, 0), 0.24], [Vector3(0.17, 0.07, 0.09), 0.17], [Vector3(-0.13, 0.08, 0.13), 0.18], [Vector3(-0.02, 0.06, -0.18), 0.16]]:
				var r := float(spec[1])
				b.blob(Vector3(r, r * 0.92, r), Transform3D(Basis(Vector3.UP, r * 20.0), spec[0]), Color(0.86, 0.88, 0.82), 6, 4)
		"MossyRocks":
			_rock(b)
		_:
			for i in 5:
				var a := TAU * float(i) / 5.0 + 0.6 * float(i % 2)
				var r := 0.075 + 0.028 * float((i * 7) % 3)
				var at := Vector3(cos(a), 0.0, sin(a)) * (0.05 + 0.055 * float(i))
				b.cyl(r, r * 0.55, r * 0.75, Transform3D(Basis(Vector3.UP, a).scaled(Vector3(1.25, 1.0, 0.9)), at), [Color(0.76, 0.74, 0.69), Color(0.62, 0.63, 0.62), Color(0.84, 0.79, 0.70)][i % 3] as Color, 6)
	return b.mesh()


## Broad, blunt leaf bent once: reads as clay, not as a sprite.
static func _blade(b: WorldBatch, root: Vector3, tip: Vector3, width: float, low: Color, high: Color) -> void:
	var dir := Vector3(tip.x - root.x, 0.0, tip.z - root.z)
	var side := (dir.normalized() if dir.length() > 0.001 else Vector3.RIGHT).cross(Vector3.UP) * width * 0.5
	var mid := root.lerp(tip, 0.55) + Vector3(0.0, (tip.y - root.y) * 0.12, 0.0) - dir * 0.18
	var up := (Vector3.UP + dir.normalized() * 0.35).normalized()
	for t: Array in [[root - side, root + side, mid + side * 0.9, low], [root - side, mid + side * 0.9, mid - side * 0.9, low], [mid - side * 0.9, mid + side * 0.9, tip, high]]:
		for k in 3:
			b.verts.append(t[k])
			b.normals.append(up)
			b.colors.append(t[3])
			b.uvs.append(Vector2.ZERO)


static func _frond(b: WorldBatch, out: Vector3, reach: float, lift: float) -> void:
	var side := out.cross(Vector3.UP)
	var spine: Array[Vector3] = [Vector3.ZERO, out * reach * 0.45 + Vector3(0.0, lift, 0.0), out * reach * 0.85 + Vector3(0.0, lift * 0.82, 0.0), out * reach * 1.12 + Vector3(0.0, lift * 0.34, 0.0)]
	var widths: Array[float] = [0.02, 0.075, 0.055, 0.0]
	for i in 3:
		var tone := Color(0.32, 0.48, 0.28).lerp(Color(0.48, 0.63, 0.35), float(i) / 2.0)
		var a := spine[i]
		var c := spine[i + 1]
		for t: Array in [[a - side * widths[i], a + side * widths[i], c + side * widths[i + 1]], [a - side * widths[i], c + side * widths[i + 1], c - side * widths[i + 1]]]:
			for k in 3:
				b.verts.append(t[k])
				b.normals.append((Vector3.UP + out * 0.3 * float(i)).normalized())
				b.colors.append(tone)
				b.uvs.append(Vector2.ZERO)


## Faceted boulder, moss on the faces that look at the sky.
static func _rock(b: WorldBatch) -> void:
	var rings: Array = [[0.62, -0.12, 0.0], [0.98, 0.18, 0.25], [0.78, 0.56, 0.6], [0.36, 0.80, 0.2]]
	var sides := 7
	var pts: Array = []
	for r in rings.size():
		var row: Array[Vector3] = []
		for i in sides:
			var a := TAU * (float(i) + float(rings[r][2])) / float(sides)
			var wob := 0.86 + 0.26 * Ground.hash2(float(i) * 1.7 + 3.0, float(r) * 2.3)
			row.append(Vector3(cos(a) * float(rings[r][0]) * wob, float(rings[r][1]) * (0.9 + 0.2 * Ground.hash2(float(r), float(i))), sin(a) * float(rings[r][0]) * wob))
		pts.append(row)
	var top := Vector3(0.05, 0.86, 0.02)
	for r in rings.size():
		for i in sides:
			var a: Vector3 = pts[r][i]
			var c: Vector3 = pts[r][(i + 1) % sides]
			if r == rings.size() - 1:
				_rock_tri(b, a, top, c)
				continue
			var d: Vector3 = pts[r + 1][i]
			var e: Vector3 = pts[r + 1][(i + 1) % sides]
			_rock_tri(b, a, d, e)
			_rock_tri(b, a, e, c)


static func _rock_tri(b: WorldBatch, p0: Vector3, p1: Vector3, p2: Vector3) -> void:
	var n := (p1 - p0).cross(p2 - p0).normalized()
	if n.dot((p0 + p1 + p2) / 3.0 - Vector3(0.0, 0.3, 0.0)) < 0.0:
		var t := p1
		p1 = p2
		p2 = t
		n = -n
	var stone := Color(0.58, 0.58, 0.55).lerp(Color(0.70, 0.68, 0.62), Ground.hash2(p0.x + p1.z, p2.x))
	var mossy := smoothstep(0.62, 0.86, n.y + (Ground.hash2(p1.x, p0.z) - 0.5) * 0.3)
	b.tri(p0, p1, p2, stone.lerp(Color(0.46, 0.56, 0.32), mossy))

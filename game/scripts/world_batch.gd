class_name WorldBatch
extends RefCounted
## Builds many small clay-toy parts into one vertex-coloured mesh, so a whole
## building, wall or street costs a single draw call (M20 #171 #172 #173).
## - Solid parts: box, slab (chamfered), quad, beam, cyl, blob, gable_roof, rope.
## - Kenney models: model() bakes a .glb into the batch, palette colours included.
## - Glow: parts take a GLOW_* row; glow_material() lights only those, so windows
##   and lanterns share the mesh of the wall they sit in.
## - Cloth: cloth() stores how far each vertex may swing in UV (wind_sway.gdshader).

## Rows of the emission palette. NONE parts never light up.
enum { GLOW_NONE, GLOW_WARM, GLOW_FROST, GLOW_EMBER, GLOW_DIM }
const GLOW_COLORS: Array[Color] = [Color.BLACK, Color(1.0, 0.64, 0.30), Color(0.50, 0.80, 1.0), Color(1.0, 0.42, 0.16),
	Color(0.34, 0.21, 0.10), Color.BLACK, Color.BLACK, Color.BLACK]

## Baked triangles of each Kenney model used so far (plain arrays, no Resource).
static var _baked: Dictionary = {}

var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var uvs := PackedVector2Array()
var _uv := Vector2(0.0625, 0.5)


## Parts added after this call glow with palette row [param row] (GLOW_NONE = matte).
func glow(row: int) -> void:
	_uv = Vector2((float(row) + 0.5) / 8.0, 0.5)


func is_empty() -> bool:
	return verts.is_empty()


## Adds everything another batch holds, moved by [param by].
func append(other: WorldBatch, by := Vector3.ZERO) -> void:
	verts.append_array(other.verts if by == Vector3.ZERO else Transform3D(Basis.IDENTITY, by) * other.verts)
	normals.append_array(other.normals)
	colors.append_array(other.colors)
	uvs.append_array(other.uvs)


# ------------------------------------------------------------------ solids ----

## Four corners, counter-clockwise seen from the front.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var n := (b - a).cross(d - a)
	if n.length_squared() < 0.00000001:
		n = (c - b).cross(d - b)
	n = n.normalized()
	verts.append_array([a, c, b, a, d, c]) # Godot front faces wind clockwise
	normals.append_array([n, n, n, n, n, n])
	colors.append_array([col, col, col, col, col, col])
	uvs.append_array([_uv, _uv, _uv, _uv, _uv, _uv])


## One triangle, counter-clockwise seen from the front.
func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	verts.append_array([a, c, b])
	normals.append_array([n, n, n])
	colors.append_array([col, col, col])
	uvs.append_array([_uv, _uv, _uv])


## Box centred on xf.
func box(size: Vector3, xf: Transform3D, col: Color) -> void:
	_hexa(size.x * 0.5, size.z * 0.5, size.x * 0.5, size.z * 0.5, -size.y * 0.5, size.y * 0.5, xf, col, true)


func box_at(size: Vector3, pos: Vector3, col: Color, rot_deg := Vector3.ZERO) -> void:
	var basis := Basis.IDENTITY
	if rot_deg != Vector3.ZERO:
		basis = Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	box(size, Transform3D(basis, pos), col)


## Stone, plank or cushion with a chamfered top, standing on the origin of xf.
func slab(size: Vector3, xf: Transform3D, col: Color, bevel: float = 0.04) -> void:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var b := minf(bevel, minf(size.y, minf(hx, hz)) * 0.9)
	if size.y - b > 0.005:
		_hexa(hx, hz, hx, hz, 0.0, size.y - b, xf, col, false, false)
	_hexa(hx, hz, hx - b, hz - b, size.y - b, size.y, xf, col.lightened(0.03), false)


func _hexa(bx: float, bz: float, tx: float, tz: float, y0: float, y1: float, xf: Transform3D, col: Color, bottom: bool, top: bool = true) -> void:
	var a := xf * Vector3(-bx, y0, bz)
	var b := xf * Vector3(bx, y0, bz)
	var c := xf * Vector3(bx, y0, -bz)
	var d := xf * Vector3(-bx, y0, -bz)
	var e := xf * Vector3(-tx, y1, tz)
	var f := xf * Vector3(tx, y1, tz)
	var g := xf * Vector3(tx, y1, -tz)
	var h := xf * Vector3(-tx, y1, -tz)
	quad(a, b, f, e, col)
	quad(b, c, g, f, col)
	quad(c, d, h, g, col)
	quad(d, a, e, h, col)
	if top:
		quad(e, f, g, h, col)
	if bottom:
		quad(d, c, b, a, col)


## Square beam between two points.
func beam(a: Vector3, b: Vector3, thick: float, col: Color, height: float = -1.0) -> void:
	var dir := b - a
	if dir.length() < 0.001:
		return
	var up := Vector3.UP if absf(dir.normalized().y) < 0.98 else Vector3.RIGHT
	box(Vector3(thick, thick if height < 0.0 else height, dir.length()), Transform3D(Basis.looking_at(dir, up), (a + b) * 0.5), col)


## Rounded post, barrel, pipe or cone standing on the origin of xf (smooth sides).
func cyl(r0: float, r1: float, h: float, xf: Transform3D, col: Color, sides: int = 8, capped: bool = true) -> void:
	var slope := (r0 - r1) / maxf(h, 0.01)
	var top := xf * Vector3(0.0, h, 0.0)
	var up := xf.basis.y.normalized()
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var b0 := xf * (d0 * r0)
		var b1 := xf * (d1 * r0)
		var t0 := xf * (d0 * r1 + Vector3(0.0, h, 0.0))
		var t1 := xf * (d1 * r1 + Vector3(0.0, h, 0.0))
		var n0 := (xf.basis * Vector3(d0.x, slope, d0.z)).normalized()
		var n1 := (xf.basis * Vector3(d1.x, slope, d1.z)).normalized()
		verts.append_array([b0, b1, t1, b0, t1, t0])
		normals.append_array([n0, n1, n1, n0, n1, n0])
		colors.append_array([col, col, col, col, col, col])
		uvs.append_array([_uv, _uv, _uv, _uv, _uv, _uv])
		if capped and r1 > 0.01:
			verts.append_array([t0, t1, top])
			normals.append_array([up, up, up])
			colors.append_array([col, col, col])
			uvs.append_array([_uv, _uv, _uv])


func post(pos: Vector3, r: float, h: float, col: Color, sides: int = 7) -> void:
	cyl(r * 1.06, r, h, Transform3D(Basis.IDENTITY, pos), col, sides)


## Lying cylinder between two points (pipes, logs, rolled nets).
func pipe(a: Vector3, b: Vector3, r: float, col: Color, sides: int = 7) -> void:
	var dir := b - a
	if dir.length() < 0.001:
		return
	var up := dir.normalized()
	var side := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
	var xf := Transform3D(Basis(side, up, side.cross(up)), a)
	cyl(r, r, dir.length(), xf, col, sides)
	cyl(r, r, 0.004, Transform3D(Basis(side, -up, -side.cross(up)), a), col, sides)


## Soft lump (bushes, buoys, sacks, baskets of fruit), centred on xf.
func blob(size: Vector3, xf: Transform3D, col: Color, sides: int = 7, rings: int = 4) -> void:
	for j in rings:
		var p0 := PI * float(j) / float(rings)
		var p1 := PI * float(j + 1) / float(rings)
		for i in sides:
			var a0 := TAU * float(i) / float(sides)
			var a1 := TAU * float(i + 1) / float(sides)
			var u := Vector3(sin(p0) * cos(a0), cos(p0), sin(p0) * sin(a0))
			var v := Vector3(sin(p0) * cos(a1), cos(p0), sin(p0) * sin(a1))
			var s := Vector3(sin(p1) * cos(a1), cos(p1), sin(p1) * sin(a1))
			var t := Vector3(sin(p1) * cos(a0), cos(p1), sin(p1) * sin(a0))
			if j > 0:
				_ball_tri(u, s, v, size, xf, col)
			if j < rings - 1:
				_ball_tri(u, t, s, size, xf, col)


func _ball_tri(a: Vector3, b: Vector3, c: Vector3, size: Vector3, xf: Transform3D, col: Color) -> void:
	for p: Vector3 in [a, b, c]:
		verts.append(xf * (p * size))
		normals.append((xf.basis * (p / size)).normalized())
		colors.append(col.darkened(0.16 * (0.5 - p.y * 0.5))) # softly shaded underside
		uvs.append(_uv)


## Coil of rope lying on the ground.
func coil(pos: Vector3, r: float, col: Color, turns: int = 3) -> void:
	for k in turns:
		var y := float(k) * 0.055
		var ring := r - float(k % 2) * 0.02
		for i in 10:
			var a0 := TAU * float(i) / 10.0
			var a1 := TAU * float(i + 1) / 10.0
			beam(pos + Vector3(cos(a0) * ring, y + 0.03, sin(a0) * ring), pos + Vector3(cos(a1) * ring, y + 0.03, sin(a1) * ring), 0.055, col.darkened(0.06 * float(k % 2)))


## Rope sagging between two points.
func rope(a: Vector3, b: Vector3, sag: float, col: Color, thick: float = 0.03, segments: int = 6) -> void:
	var prev := a
	for i in range(1, segments + 1):
		var p := sag_point(a, b, sag, float(i) / float(segments))
		beam(prev, p, thick, col)
		prev = p


static func sag_point(a: Vector3, b: Vector3, sag: float, t: float) -> Vector3:
	return a.lerp(b, t) - Vector3(0.0, sag * 4.0 * t * (1.0 - t), 0.0)


## Gable roof with the ridge along local x: overlapping shingle rows, ridge cap,
## barge boards and gable walls. The origin of xf is the middle of the wall top.
func gable(width: float, depth: float, rise: float, xf: Transform3D, roof: Color, wall: Color, trim: Color, over: float = 0.16, rows: int = 4) -> void:
	var hw := width * 0.5
	var hd := depth * 0.5
	for side: float in [-1.0, 1.0]: # gable triangles
		var p := Vector3(hw * side, 0.0, 0.0)
		if side > 0.0:
			tri(xf * (p + Vector3(0, 0, hd)), xf * (p + Vector3(0, 0, -hd)), xf * (p + Vector3(0, rise, 0)), wall)
		else:
			tri(xf * (p + Vector3(0, 0, -hd)), xf * (p + Vector3(0, 0, hd)), xf * (p + Vector3(0, rise, 0)), wall)
	var pitch := atan2(rise, hd)
	var length := Vector2(rise, hd).length() + over
	var step := length / float(rows)
	for side: float in [-1.0, 1.0]:
		var slope := xf * Transform3D(Basis(Vector3.RIGHT, pitch * side), Vector3(0.0, rise, 0.0))
		for k in rows:
			var tone := roof.lightened(0.05) if k % 2 == 0 else roof.darkened(0.05)
			var at := Vector3(0.0, 0.03 - 0.012 * float(k % 2), side * (step * (float(k) + 0.5)))
			box(Vector3(width + over * 2.0, 0.07, step + 0.03), slope * Transform3D(Basis(Vector3.RIGHT, 0.05 * side), at), tone)
		for end: float in [-1.0, 1.0]: # barge boards
			box(Vector3(0.06, 0.13, length), slope * Transform3D(Basis.IDENTITY, Vector3(end * (hw + over), -0.01, side * length * 0.5)), trim)
	box(Vector3(width + over * 2.0 + 0.06, 0.09, 0.16), xf * Transform3D(Basis.IDENTITY, Vector3(0.0, rise + 0.07, 0.0)), roof.darkened(0.12))


# ------------------------------------------------------------------ models ----

## Bakes a Kenney model into the batch. [param recolor] maps its palette colours.
func model(kit: String, model_name: String, scale: float, pos: Vector3, yaw: float = 0.0, recolor := Callable()) -> void:
	model_xf(kit, model_name, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), pos), recolor)


func model_xf(kit: String, model_name: String, xf: Transform3D, recolor := Callable()) -> void:
	var src := _bake(kit, model_name)
	var sv: PackedVector3Array = src["v"]
	var sn: PackedVector3Array = src["n"]
	var sc: PackedColorArray = src["c"]
	var nb := xf.basis.inverse().transposed()
	for i in sv.size():
		verts.append(xf * sv[i])
		normals.append((nb * sn[i]).normalized())
		colors.append(sc[i] if recolor.is_null() else recolor.call(sc[i]) as Color)
		uvs.append(_uv)


## Moves a HarborArt.merge_static() result into this batch and drops its node.
func absorb(merged: MeshInstance3D) -> void:
	if merged == null:
		return
	var arrays := merged.mesh.surface_get_arrays(0)
	verts.append_array(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	normals.append_array(arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	colors.append_array(arrays[Mesh.ARRAY_COLOR] as PackedColorArray)
	while uvs.size() < verts.size():
		uvs.append(_uv)
	merged.get_parent().remove_child(merged)
	merged.queue_free()


static func clear_cache() -> void:
	_baked = {}


## Vertex-coloured mesh of one model, for a MultiMesh of moving copies.
static func model_mesh(kit: String, model_name: String) -> ArrayMesh:
	var b := WorldBatch.new()
	b.model(kit, model_name, 1.0, Vector3.ZERO)
	return b.mesh()


static func _bake(kit: String, model_name: String) -> Dictionary:
	var key := kit + "/" + model_name
	if _baked.has(key):
		return _baked[key]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var root := HarborArt.model(kit, model_name, 1.0)
	var images: Dictionary = {}
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node := item[0] as Node
		var xf := item[1] as Transform3D
		for child in node.get_children():
			if child is Node3D:
				stack.append([child, xf * (child as Node3D).transform])
		if not (node is MeshInstance3D):
			continue
		var mesh := (node as MeshInstance3D).mesh
		var nb := xf.basis.inverse().transposed()
		for s in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(s)
			var sv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var sn: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var suv := PackedVector2Array()
			if arrays[Mesh.ARRAY_TEX_UV] != null:
				suv = arrays[Mesh.ARRAY_TEX_UV]
			var idx := PackedInt32Array()
			if arrays[Mesh.ARRAY_INDEX] != null:
				idx = arrays[Mesh.ARRAY_INDEX]
			else:
				idx = PackedInt32Array(range(sv.size()))
			var m := mesh.surface_get_material(s) as BaseMaterial3D
			var tint := m.albedo_color if m != null else Color.WHITE
			var img: Image = null
			if m != null and m.albedo_texture != null and suv.size() == sv.size():
				img = _palette_image(m.albedo_texture, images)
			for i in idx:
				v.append(xf * sv[i])
				n.append((nb * sn[i]).normalized())
				if img != null:
					var px := clampi(int(fposmod(suv[i].x, 1.0) * float(img.get_width())), 0, img.get_width() - 1)
					var py := clampi(int(fposmod(suv[i].y, 1.0) * float(img.get_height())), 0, img.get_height() - 1)
					var t := img.get_pixel(px, py)
					c.append(Color(t.r * tint.r, t.g * tint.g, t.b * tint.b))
				else:
					c.append(Color(tint.r, tint.g, tint.b))
	root.free()
	_baked[key] = {"v": v, "n": n, "c": c}
	return _baked[key]


static func _palette_image(tex: Texture2D, images: Dictionary) -> Image:
	if not images.has(tex):
		var img := tex.get_image()
		if img != null and img.is_compressed() and img.decompress() != OK:
			img = null
		images[tex] = img
	return images[tex]


# ------------------------------------------------------------------- cloth ----

## Hanging cloth from a to b, [param drop] metres deep (tip < 1 narrows the hem:
## 0 makes a pennant). Needs cloth_material(): UV is (swing, phase).
func cloth(a: Vector3, b: Vector3, drop: float, col: Color, tip: float = 1.0, stripe := Color(0, 0, 0, 0), segments: int = 3) -> void:
	var phase := fposmod(a.x * 0.37 + a.z * 0.61, 1.0)
	var mid := (a + b) * 0.5
	var out := (b - a).cross(Vector3.DOWN).normalized()
	for j in segments:
		var t0 := float(j) / float(segments)
		var t1 := float(j + 1) / float(segments)
		var w0 := lerpf(1.0, tip, t0)
		var w1 := lerpf(1.0, tip, t1)
		var y0 := Vector3(0.0, -drop * t0, 0.0)
		var y1 := Vector3(0.0, -drop * t1, 0.0)
		var p := [mid + (a - mid) * w0 + y0, mid + (b - mid) * w0 + y0, mid + (b - mid) * w1 + y1, mid + (a - mid) * w1 + y1]
		var tone := stripe if stripe.a > 0.0 and j % 2 == 1 else col
		var f := [t0 * drop, t0 * drop, t1 * drop, t1 * drop]
		for i: int in [0, 1, 2, 0, 2, 3]:
			verts.append(p[i])
			normals.append(out)
			colors.append(tone)
			uvs.append(Vector2(f[i], phase))


## Flag flying from a pole: [param pole] is the top of the hoist, [param dir] the fly.
func flag(pole: Vector3, dir: Vector3, height: float, col: Color, cross := Color(0, 0, 0, 0), segments: int = 5) -> void:
	var phase := fposmod(pole.x * 0.41 + pole.z * 0.73, 1.0)
	var out := dir.cross(Vector3.UP).normalized()
	var len := dir.length()
	for i in segments:
		var t0 := float(i) / float(segments)
		var t1 := float(i + 1) / float(segments)
		for band in 3:
			var y0 := -height * float(band) / 3.0
			var y1 := -height * float(band + 1) / 3.0
			var tone := cross if cross.a > 0.0 and (band == 1 or i == 1) else col
			var p := [pole + dir * t0 + Vector3(0, y0, 0), pole + dir * t1 + Vector3(0, y0, 0), pole + dir * t1 + Vector3(0, y1, 0), pole + dir * t0 + Vector3(0, y1, 0)]
			var f := [t0 * len, t1 * len, t1 * len, t0 * len]
			for k: int in [0, 1, 2, 0, 2, 3]:
				verts.append(p[k])
				normals.append(out)
				colors.append(tone)
				uvs.append(Vector2(f[k], phase))


static func cloth_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/wind_sway.gdshader") as Shader
	m.set_shader_parameter("albedo_color", Color.WHITE)
	m.set_shader_parameter("use_vertex_color", true)
	m.set_shader_parameter("uv_swing", true)
	return m


# ------------------------------------------------------------------ output ----

func mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	if verts.is_empty():
		return m
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func node(node_name: String, material: Material = null, shadow: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh()
	mi.material_override = material if material != null else HarborArt.batch_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Matte vertex colours plus the glow palette. Drive it with
## TimeOfDay.register_glow_material(), or set emission_energy_multiplier.
static func glow_material(energy: float = 0.2) -> StandardMaterial3D:
	var img := Image.create(8, 1, false, Image.FORMAT_RGB8)
	for i in 8:
		img.set_pixel(i, 0, GLOW_COLORS[i])
	var m := HarborArt.batch_material()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.emission_enabled = true
	m.emission = Color.WHITE
	m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	m.emission_texture = ImageTexture.create_from_image(img)
	m.emission_energy_multiplier = energy
	return m

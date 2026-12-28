extends SceneTree
## Renders the Net Loft pictures (#270) into game/assets/gear/: four rods (from
## RodModel), four reels, four line spools, six lures and the lobster pot. Everything
## except the rods is a small model built here from code. Transparent background,
## soft studio light and a baked drop shadow, so a picture sits on any surface.
##
## Run hidden, then import the new files:
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/render_gear_pictures.gd game/assets/gear
##   godot --headless --path game --import
## Args: <output_dir> [name-prefix]

const SUPER := 4 ## Rendered this much larger, then scaled down for clean edges.
const STEEL := Color(0.62, 0.65, 0.67)
const BRASS := Color(0.86, 0.64, 0.24)
const WHITE := Color(0.96, 0.95, 0.91)
const EYE_BLACK := Color(0.07, 0.08, 0.10)

## First part of the name -> picture size.
const SIZES := {
	"rod": Vector2i(224, 112), "reel": Vector2i(104, 104), "line": Vector2i(104, 104),
	"lure": Vector2i(184, 104), "pot": Vector2i(300, 240),
}

var _vp: SubViewport
var _cam: Camera3D
var _holder: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := _resolve_dir(args[0])
	var only := args[1] if args.size() > 1 else ""
	DirAccess.make_dir_recursive_absolute(dir)
	_build_studio()

	var jobs := _jobs()
	for id: String in jobs:
		if only != "" and not id.begins_with(only):
			continue
		for c in _holder.get_children():
			_holder.remove_child(c)
			c.free()
		var model: Node3D = (jobs[id] as Callable).call()
		_holder.add_child(model)
		var kind := id.get_slice("_", 0)
		var px := _size(kind)
		_vp.size = px * SUPER
		_frame(model, _view(kind), Vector2(px))
		for _i in 3:
			await RenderingServer.frame_post_draw
		var img := _vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		img = _with_shadow(img)
		img.resize(px.x, px.y, Image.INTERPOLATE_LANCZOS)
		img.save_png(dir.path_join(id + ".png"))
		print("SAVED: %s" % id)
	_vp.queue_free()
	await process_frame
	print("RENDER_PICTURES_OK")
	root.get_node("App").call("quit", 0)


## Picture name -> a Callable that builds its model.
func _jobs() -> Dictionary:
	var jobs: Dictionary = {}
	for tier in range(1, 5):
		jobs["rod_%d" % tier] = _rod.bind(tier)
		jobs["reel_%d" % tier] = _reel.bind(tier)
		jobs["line_%d" % tier] = _line_spool.bind(tier)
	jobs["lure_spoon"] = _spoon
	jobs["lure_shad"] = _shad
	jobs["lure_popper"] = _popper
	jobs["lure_jig"] = _jig
	jobs["lure_squid_jig"] = _squid_jig
	jobs["lure_deep_jig"] = _deep_rig
	jobs["pot"] = _pot
	return jobs


func _size(kind: String) -> Vector2i:
	return SIZES[kind]


## Where the camera looks from.
func _view(kind: String) -> Vector3:
	match kind:
		"reel": return Vector3(-0.42, 0.24, 1.0)
		"line": return Vector3(0.0, 0.52, 1.0)
		"lure": return Vector3(0.10, 0.16, 1.0)
		"pot": return Vector3(-0.62, 0.52, 1.0)
	return Vector3(0.0, 0.0, 1.0)


func _build_studio() -> void:
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.msaa_3d = Viewport.MSAA_4X
	root.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.90, 0.91, 0.92)
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world := WorldEnvironment.new()
	world.environment = env
	_vp.add_child(world)
	for spec: Array in [[Color(1.0, 0.97, 0.91), 0.95, Vector3(-48, -32, 0)], [Color(0.80, 0.90, 1.0), 0.28, Vector3(-10, 60, 0)]]:
		var light := DirectionalLight3D.new()
		light.light_color = spec[0]
		light.light_energy = spec[1]
		light.rotation_degrees = spec[2]
		_vp.add_child(light)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.near = 0.01
	_cam.far = 60.0
	_cam.current = true
	_vp.add_child(_cam)
	_holder = Node3D.new()
	_vp.add_child(_holder)


## Fits the model into the picture by its corners on screen, not by its box.
func _frame(model: Node3D, dir: Vector3, px: Vector2) -> void:
	_cam.position = dir.normalized() * 20.0
	_cam.look_at(Vector3.ZERO, Vector3.UP)
	var to_cam := _cam.global_transform.affine_inverse()
	var lo := Vector2(INF, INF)
	var hi := -lo
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				var p := to_cam * (mi.global_transform * v)
				lo = lo.min(Vector2(p.x, p.y))
				hi = hi.max(Vector2(p.x, p.y))
	var mid := (lo + hi) * 0.5
	_cam.position += _cam.global_basis.x * mid.x + _cam.global_basis.y * mid.y
	var room := Vector2(1.0, 1.0) - Vector2(12.0, 12.0) / px # the shadow needs some air
	var span := (hi - lo) / room
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.size = maxf(span.y, span.x * px.y / px.x)


## A soft shadow down and to the right, baked into the picture.
func _with_shadow(img: Image) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var soft := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var off := 3 * SUPER
	for y in range(off, h):
		for x in range(off / 2, w):
			var a := img.get_pixel(x - off / 2, y - off).a
			if a > 0.0:
				soft.set_pixel(x, y, Color(0.08, 0.10, 0.09, a * 0.34))
	soft.resize(w / 12, h / 12, Image.INTERPOLATE_BILINEAR)
	soft.resize(w, h, Image.INTERPOLATE_CUBIC)
	soft.blend_rect(img, Rect2i(0, 0, w, h), Vector2i.ZERO)
	return soft


# ---- Shapes ----

func _mat(color: Color, rough: float = 0.62, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	m.metallic_specular = 0.42
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _add(to: Node3D, mesh: Mesh, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, size := Vector3.ONE, rough := 0.62) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(color, rough)
	mi.position = pos
	mi.rotation_degrees = rot
	mi.scale = size
	to.add_child(mi)
	return mi


func _ball(to: Node3D, color: Color, pos: Vector3, size: Vector3, rot := Vector3.ZERO, rough := 0.5) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 40
	s.rings = 20
	return _add(to, s, color, pos, rot, size, rough)


## A cylinder along Z (towards the camera).
func _disc(to: Node3D, color: Color, radius: float, depth: float, pos := Vector3.ZERO, sides := 48) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = depth
	c.radial_segments = sides
	return _add(to, c, color, pos, Vector3(90, 0, 0))


func _ring(to: Node3D, color: Color, inner: float, outer: float, pos := Vector3.ZERO, rot := Vector3(90, 0, 0)) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 48
	t.ring_segments = 14
	return _add(to, t, color, pos, rot)


## Turned on a lathe around X: each point is (x, radius).
func _lathe(to: Node3D, profile: Array, color: Color, flat := 1.0, color_b := Color(0, 0, 0, 0)) -> MeshInstance3D:
	const SIDES := 32
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for i in profile.size() - 1:
		for s in SIDES:
			var ring: Array[Vector3] = []
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var p: Vector2 = profile[i + corner.x]
				var a := TAU * float(s + corner.y) / float(SIDES)
				ring.append(Vector3(p.x, cos(a) * p.y, sin(a) * p.y * flat))
			for k: int in [0, 1, 2, 0, 2, 3]:
				if color_b.a > 0.0:
					# Back over belly: the colour changes a little above the middle.
					st.set_color(color.lerp(color_b, smoothstep(0.02, -0.05, ring[k].y)))
				st.add_vertex(ring[k])
	st.index()
	st.generate_normals()
	var mi := _add(to, st.commit(), color)
	if color_b.a > 0.0:
		var m := mi.material_override as StandardMaterial3D
		m.albedo_color = Color.WHITE
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
	return mi


## A round wire or rope through the points.
func _tube(to: Node3D, points: Array, radius: float, color: Color, closed := false, tip := false) -> MeshInstance3D:
	const SIDES := 12
	var curve := Curve3D.new()
	curve.bake_interval = 0.01
	for i in points.size():
		var p: Vector3 = points[i]
		var prev: Vector3 = points[maxi(i - 1, 0)]
		var next: Vector3 = points[mini(i + 1, points.size() - 1)]
		var tan := (next - prev) / 6.0
		curve.add_point(p, -tan, tan)
	if closed:
		curve.add_point(points[0] as Vector3)
	var path := curve.tessellate_even_length(4, 0.02)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var rings: Array = []
	for i in path.size():
		var ahead := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := ahead.cross(Vector3(0.013, 0.021, 1.0)).normalized()
		var up := side.cross(ahead).normalized()
		var r := radius
		if tip and i > path.size() - 6:
			r *= float(path.size() - 1 - i) / 5.0 + 0.05
		var ring: Array[Vector3] = []
		for s in SIDES + 1:
			var a := TAU * float(s) / float(SIDES)
			ring.append(path[i] + (side * cos(a) + up * sin(a)) * r)
		rings.append(ring)
	for i in rings.size() - 1:
		for s in SIDES:
			for v: Vector3 in [rings[i][s], rings[i + 1][s], rings[i + 1][s + 1], rings[i][s], rings[i + 1][s + 1], rings[i][s + 1]]:
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	return _add(to, st.commit(), color)


## A fish hook hanging from `at`, with the point curling back up. `turn` around Y.
func _hook(to: Node3D, at: Vector3, size: float, turn: float = 0.0, color := STEEL) -> void:
	var h := Node3D.new()
	h.position = at
	h.rotation_degrees.y = turn
	to.add_child(h)
	_tube(h, [Vector3(0, 0, 0), Vector3(0.02, -0.55, 0) * size, Vector3(0.10, -0.95, 0) * size, Vector3(0.36, -1.08, 0) * size,
		Vector3(0.58, -0.88, 0) * size, Vector3(0.60, -0.52, 0) * size], 0.055 * size, color, false, true)
	_tube(h, [Vector3(0.60, -0.54, 0) * size, Vector3(0.50, -0.66, 0) * size], 0.04 * size, color, false, true)


func _treble(to: Node3D, at: Vector3, size: float) -> void:
	_ring(to, STEEL, 0.05 * size, 0.13 * size, at)
	for turn: float in [0.0, 180.0, 70.0]:
		_hook(to, at + Vector3(0, -0.08 * size, 0), size, turn)


func _eye(to: Node3D, at: Vector3, size: float) -> void:
	_ball(to, WHITE, at, Vector3(size, size, size * 0.5))
	_ball(to, EYE_BLACK, at + Vector3(0, 0, size * 0.18), Vector3(size * 0.55, size * 0.55, size * 0.35), Vector3.ZERO, 0.25)


# ---- Rods ----

func _rod(tier: int) -> Node3D:
	var out := Node3D.new()
	var rod := RodModel.build(tier, tier, tier)
	out.add_child(rod)
	# Thicker than life across the blank, or a rod this small is one pixel wide.
	rod.scale = Vector3(2.5, 1.0, 2.5)
	rod.rotation_degrees = Vector3(0.0, 118.0, 0.0)
	out.rotation_degrees = Vector3(0.0, 0.0, -62.0)
	return out


# ---- Reels ----

func _reel(tier: int) -> Node3D:
	var body: Color = [Color(0.55, 0.58, 0.60), Color(0.24, 0.50, 0.58), Color(0.25, 0.28, 0.32), Color(0.44, 0.27, 0.16)][tier - 1]
	var plate: Color = [Color(0.74, 0.76, 0.76), Color(0.93, 0.90, 0.82), Color(0.76, 0.42, 0.20), BRASS][tier - 1]
	var knob: Color = [HarborArt.TIMBER_DARK, HarborArt.TIMBER, Color(0.88, 0.36, 0.18), Color(0.30, 0.16, 0.10)][tier - 1]
	var line_col := RodModel.line_color(tier)
	var r := [0.86, 0.94, 1.02, 1.10][tier - 1] as float
	var out := Node3D.new()
	_disc(out, body.darkened(0.25), r, 0.10, Vector3(0, 0, -0.42))
	_disc(out, Color(line_col.r, line_col.g, line_col.b), r * 0.72, 0.66, Vector3(0, 0, -0.08))
	_ring(out, body, r * 0.86, r * 1.06, Vector3(0, 0, -0.42))
	_ring(out, body, r * 0.86, r * 1.06, Vector3(0, 0, 0.26))
	for a: float in [0.35, 1.75, 3.6, 5.2]: # the cage bars
		var bar := _disc(out, body, 0.07, 0.70, Vector3(cos(a), sin(a), 0) * r * 0.96 + Vector3(0, 0, -0.08), 12)
		bar.name = "Bar"
	_disc(out, plate, r * 0.88, 0.09, Vector3(0, 0, 0.27))
	var holes: int = [5, 6, 7, 8][tier - 1]
	for i in holes:
		var a := TAU * float(i) / float(holes) + 0.3
		_disc(out, body.darkened(0.45), r * (0.17 if tier < 4 else 0.14), 0.02, Vector3(cos(a) * r * 0.56, sin(a) * r * 0.56, 0.32), 24)
	_disc(out, body, r * 0.24, 0.16, Vector3(0, 0, 0.34), 24)
	_ball(out, plate.lightened(0.15), Vector3(0, 0, 0.43), Vector3(0.16, 0.16, 0.08))
	# Crank and knob
	var arm := BoxMesh.new()
	arm.size = Vector3(r * 0.86, 0.15, 0.06)
	_add(out, arm, body.lightened(0.12), Vector3(r * 0.38, -r * 0.30, 0.40), Vector3(0, 0, -38))
	_disc(out, knob, 0.13 + 0.015 * tier, 0.34, Vector3(r * 0.72, -r * 0.57, 0.56), 20)
	# Foot that clamps under the rod
	var stem := BoxMesh.new()
	stem.size = Vector3(0.18, 0.34, 0.24)
	_add(out, stem, body, Vector3(0, r + 0.10, -0.08))
	var foot := BoxMesh.new()
	foot.size = Vector3(1.05, 0.10, 0.26)
	_add(out, foot, body.lightened(0.08), Vector3(0, r + 0.28, -0.08))
	return out


# ---- Line spools ----

func _line_spool(tier: int) -> Node3D:
	var flange: Color = [Color(0.36, 0.64, 0.70), Color(0.92, 0.46, 0.22), Color(0.26, 0.30, 0.34), Color(0.88, 0.72, 0.38)][tier - 1]
	var line: Color = [Color(0.95, 0.95, 0.92), Color(0.70, 0.86, 0.95), Color(0.34, 0.66, 0.48), Color(0.88, 0.93, 0.92)][tier - 1]
	var out := Node3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.16
	disc.radial_segments = 56
	_add(out, disc, flange, Vector3(0, -0.74, 0))
	_add(out, disc, flange.lightened(0.06), Vector3(0, 0.74, 0))
	var core := CylinderMesh.new()
	core.top_radius = 0.80
	core.bottom_radius = 0.80
	core.height = 1.40
	core.radial_segments = 56
	_add(out, core, line)
	for i in 9: # turns of line catch the light
		_ring(out, line.darkened(0.10) if i % 2 == 0 else line.lightened(0.05), 0.76, 0.86, Vector3(0, -0.58 + 0.145 * i, 0), Vector3.ZERO)
	var label := CylinderMesh.new()
	label.top_radius = 0.66
	label.bottom_radius = 0.66
	label.height = 0.02
	label.radial_segments = 48
	_add(out, label, flange.darkened(0.12), Vector3(0, 0.83, 0))
	var hole := CylinderMesh.new()
	hole.top_radius = 0.24
	hole.bottom_radius = 0.24
	hole.height = 0.02
	_add(out, hole, Color(0.16, 0.15, 0.15), Vector3(0, 0.85, 0))
	# The loose end
	_tube(out, [Vector3(0.62, 0.34, 0.56), Vector3(0.95, 0.10, 0.60), Vector3(1.10, -0.40, 0.42), Vector3(1.02, -0.72, 0.45)], 0.025, line.darkened(0.05))
	return out


# ---- Lures (they swim to the left) ----

func _spoon() -> Node3D:
	var out := Node3D.new()
	_ball(out, Color(0.72, 0.76, 0.79), Vector3.ZERO, Vector3(2.5, 0.86, 0.26), Vector3(0, 0, -3), 0.3)
	_ball(out, Color(0.90, 0.93, 0.95), Vector3(-0.05, 0.04, 0.07), Vector3(1.8, 0.50, 0.20), Vector3(0, 0, -3), 0.25)
	_ring(out, STEEL, 0.07, 0.15, Vector3(-1.34, 0.08, 0))
	_ring(out, STEEL, 0.07, 0.15, Vector3(1.32, -0.08, 0))
	_treble(out, Vector3(1.46, -0.16, 0), 0.72)
	return out


func _shad() -> Node3D:
	var out := Node3D.new()
	var back := Color(0.36, 0.62, 0.42)
	_lathe(out, [Vector2(-1.30, 0.02), Vector2(-1.18, 0.22), Vector2(-0.90, 0.38), Vector2(-0.45, 0.46), Vector2(0.05, 0.40), Vector2(0.55, 0.26), Vector2(0.95, 0.13), Vector2(1.15, 0.09)], back, 0.62, Color(0.80, 0.90, 0.72))
	_ball(out, back, Vector3(1.36, 0.02, 0), Vector3(0.26, 0.86, 0.30), Vector3(0, 0, -14))
	_ball(out, back.darkened(0.12), Vector3(-0.15, 0.46, 0), Vector3(0.66, 0.34, 0.10), Vector3(0, 0, -16))
	_eye(out, Vector3(-0.92, 0.14, 0.18), 0.24)
	_ring(out, STEEL, 0.05, 0.12, Vector3(-1.38, 0.06, 0))
	_hook(out, Vector3(-0.50, -0.34, 0), 0.62)
	_hook(out, Vector3(0.36, -0.24, 0), 0.62)
	return out


func _popper() -> Node3D:
	var out := Node3D.new()
	var orange := Color(0.92, 0.42, 0.22)
	_lathe(out, [Vector2(-0.86, 0.50), Vector2(-0.50, 0.46), Vector2(0.0, 0.42), Vector2(0.50, 0.34), Vector2(0.86, 0.20), Vector2(1.0, 0.03)], orange, 0.85, Color(0.99, 0.80, 0.62))
	_lathe(out, [Vector2(-1.22, 0.28), Vector2(-1.20, 0.52), Vector2(-1.10, 0.57), Vector2(-0.82, 0.505)], WHITE, 0.85)
	_lathe(out, [Vector2(-1.02, 0.02), Vector2(-1.20, 0.50)], Color(0.80, 0.24, 0.16), 0.85)
	_eye(out, Vector3(-0.56, 0.16, 0.34), 0.28)
	for f: Array in [[24.0, Color(0.80, 0.20, 0.14)], [4.0, WHITE], [-14.0, Color(0.88, 0.30, 0.16)], [-30.0, Color(0.80, 0.20, 0.14)]]:
		_ball(out, f[1], Vector3(1.32, 0.0 + float(f[0]) * 0.009, 0), Vector3(0.88, 0.15, 0.07), Vector3(0, 0, f[0]))
	_treble(out, Vector3(-0.32, -0.46, 0), 0.52)
	_treble(out, Vector3(0.66, -0.34, 0), 0.52)
	return out


func _jig() -> Node3D:
	var out := Node3D.new()
	_tube(out, [Vector3(-0.35, 0.0, -0.1), Vector3(0.7, 0.02, -0.1), Vector3(1.15, -0.06, -0.1), Vector3(1.36, -0.36, -0.1), Vector3(1.20, -0.66, -0.1), Vector3(0.88, -0.62, -0.1)], 0.05, STEEL, false, true)
	for i in 9: # the skirt
		var a := deg_to_rad(-26.0 + 6.5 * i)
		var end := Vector3(1.45 * cos(a), 1.45 * sin(a) * 0.95, 0.10 * sin(i * 2.4))
		var col := [Color(0.95, 0.52, 0.16), Color(0.98, 0.76, 0.24), Color(0.86, 0.36, 0.14)][i % 3] as Color
		_tube(out, [Vector3(-0.10, 0, 0.05), end * 0.5 + Vector3(0, 0.04, 0.06), end], 0.055, col, false, true)
	_ball(out, Color(0.93, 0.68, 0.20), Vector3(-0.42, 0.02, 0.05), Vector3(0.98, 0.94, 0.90), Vector3.ZERO, 0.4)
	_ring(out, Color(0.70, 0.46, 0.12), 0.26, 0.38, Vector3(0.02, 0.0, 0.05), Vector3(0, 0, 90))
	_eye(out, Vector3(-0.62, 0.10, 0.42), 0.34)
	_ring(out, STEEL, 0.06, 0.15, Vector3(-0.42, 0.58, 0))
	return out


func _squid_jig() -> Node3D:
	var out := Node3D.new()
	var pink := Color(0.91, 0.50, 0.62)
	_lathe(out, [Vector2(-1.45, 0.02), Vector2(-1.32, 0.12), Vector2(-0.90, 0.24), Vector2(-0.30, 0.34), Vector2(0.30, 0.33), Vector2(0.72, 0.22), Vector2(0.92, 0.12)], pink, 0.9, Color(0.99, 0.88, 0.86))
	for side: float in [-1.0, 1.0]:
		_ball(out, pink.darkened(0.10), Vector3(-1.02, 0.20 * side, 0), Vector3(0.62, 0.26, 0.08), Vector3(0, 0, 24.0 * side))
	_eye(out, Vector3(0.44, 0.10, 0.28), 0.27)
	_ring(out, STEEL, 0.05, 0.12, Vector3(-1.52, 0, 0))
	for i in 6: # the crown of barbless pins
		var a := deg_to_rad(-62.0 + 25.0 * i)
		var out_dir := Vector3(cos(a) * 0.52, sin(a) * 0.62, 0.12 * cos(i * 2.0))
		_tube(out, [Vector3(0.90, 0, 0), Vector3(1.22, 0, 0) + out_dir * 0.18, Vector3(1.10, 0, 0) + out_dir * 0.80, Vector3(0.98, 0, 0) + out_dir], 0.045, STEEL, false, true)
	return out


func _deep_rig() -> Node3D:
	var out := Node3D.new()
	var copper := Color(0.74, 0.42, 0.24)
	_lathe(out, [Vector2(-1.30, 0.03), Vector2(-1.20, 0.14), Vector2(-0.80, 0.28), Vector2(-0.20, 0.33), Vector2(0.40, 0.27), Vector2(0.95, 0.15), Vector2(1.20, 0.06)], copper, 0.7, Color(0.90, 0.66, 0.44))
	for x: float in [-0.35, 0.05, 0.42]:
		_ring(out, copper.darkened(0.30), 0.27, 0.345, Vector3(x, 0, 0), Vector3(0, 0, 90)).scale = Vector3(1, 0.6, 0.72)
	_eye(out, Vector3(-0.86, 0.08, 0.17), 0.22)
	_ring(out, STEEL, 0.06, 0.14, Vector3(-1.40, 0, 0))
	_ring(out, STEEL, 0.06, 0.14, Vector3(1.32, 0, 0))
	_hook(out, Vector3(-0.90, -0.24, 0), 0.58)
	_hook(out, Vector3(1.42, -0.06, 0), 0.86)
	return out


# ---- Pot ----

func _pot() -> Node3D:
	var out := Node3D.new()
	var wood := Color(0.62, 0.40, 0.25)
	var lath := Color(0.86, 0.64, 0.42)
	var teal := Color(0.40, 0.66, 0.66)
	const HALF := Vector3(1.60, 0.0, 0.78)
	for z in 7: # floor boards
		_beam(out, Vector3(-HALF.x, 0.0, lerpf(-HALF.z, HALF.z, z / 6.0)), Vector3(HALF.x, 0.0, lerpf(-HALF.z, HALF.z, z / 6.0)), 0.12, lath)
	for x: float in [-HALF.x, 0.0, HALF.x]: # frames
		var pts := [Vector3(x, 0, HALF.z), Vector3(x, 1.05, HALF.z), Vector3(x, 1.50, 0.34), Vector3(x, 1.50, -0.34), Vector3(x, 1.05, -HALF.z), Vector3(x, 0, -HALF.z)]
		for i in pts.size() - 1:
			_beam(out, pts[i], pts[i + 1], 0.13, wood)
		_beam(out, pts[0], pts[5], 0.13, wood)
	for spot: Vector2 in [Vector2(0.26, 0.80), Vector2(0.52, 0.80), Vector2(0.78, 0.80), Vector2(1.04, 0.80), Vector2(1.30, 0.58), Vector2(1.52, 0.34), Vector2(1.55, 0.0)]:
		for side: float in [1.0, -1.0]:
			_beam(out, Vector3(-HALF.x - 0.06, spot.x, spot.y * side), Vector3(HALF.x + 0.06, spot.x, spot.y * side), 0.065, teal)
	# The way in, on the right end
	_ring(out, WHITE, 0.32, 0.44, Vector3(HALF.x * 0.52, 0.66, HALF.z + 0.10), Vector3(90, 0, 0))
	_ball(out, Color(0.10, 0.15, 0.16), Vector3(HALF.x * 0.52, 0.66, HALF.z + 0.02), Vector3(0.64, 0.64, 0.04), Vector3.ZERO, 0.9)
	# Float and its rope
	_tube(out, [Vector3(0.85, 0.05, 0.86), Vector3(1.2, -0.08, 1.35), Vector3(1.75, -0.02, 1.45), Vector3(2.05, 0.28, 1.30)], 0.035, Color(0.93, 0.88, 0.74))
	_ball(out, Color(0.88, 0.25, 0.18), Vector3(2.15, 0.12, 1.30), Vector3(0.62, 0.70, 0.62), Vector3.ZERO, 0.4)
	_ball(out, WHITE, Vector3(2.15, 0.48, 1.30), Vector3(0.16, 0.14, 0.16))
	return out


func _beam(to: Node3D, a: Vector3, b: Vector3, thick: float, color: Color) -> void:
	var m := BoxMesh.new()
	m.size = Vector3(thick, thick, a.distance_to(b) + thick * 0.5)
	var mi := _add(to, m, color, (a + b) * 0.5)
	mi.look_at_from_position((a + b) * 0.5, b, Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.RIGHT)


func _resolve_dir(arg: String) -> String:
	var dir := arg
	if dir.begins_with("res://") or dir.begins_with("user://"):
		dir = ProjectSettings.globalize_path(dir)
	elif not dir.is_absolute_path():
		dir = ProjectSettings.globalize_path("res://").trim_suffix("/").path_join(dir.trim_prefix("game/"))
	return dir.trim_suffix("/")

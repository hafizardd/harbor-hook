class_name BoatModel
extends Node3D
## One moored or sailing boat (#170): a Kenney hull recoloured per hull class,
## its own superstructure and rigging, and every fitted boat part. Everything is
## baked into a single vertex-coloured mesh, so a fully fitted boat costs one
## draw, plus one additive mesh for the floodlight beams at night.
##
## The bow points along +X. The node sits on the same pivot as the old kit model:
## y = 0 is the pivot, the keel hangs `draft` below it.

const HULLS: Dictionary = {
	# scale: kit units to metres. k: how large fittings are drawn on this hull.
	# The remaining spots are in kit units, bow = +Z.
	"skiff": {
		"model": "boat-fishing-small", "scale": Vector3(1.02, 0.98, 1.05), "k": 0.94,
		"hull": Color(0.93, 0.89, 0.80), "keel": Color(0.24, 0.40, 0.45), "trim": Color(0.31, 0.53, 0.60),
		"deck": Color(0.72, 0.55, 0.38), "keep_cabin": false,
		"dome": Vector3(-0.44, 0.8, -0.12), "dome_pole": 1.30, "lamps": Vector3(0.0, 0.8, 0.02), "lamp_pole": 1.08, "lamp_w": 0.5,
		"icebox": Vector3(0.0, 0.8, -0.62), "tub": Vector3(0.36, 0.8, 1.0), "stern_z": -1.45, "gantry_h": 1.25, "gantry_x": 0.62,
	},
	"cutter": {
		"model": "boat-fishing-small", "scale": Vector3(1.24, 1.22, 1.30), "k": 1.12,
		"hull": Color(0.95, 0.93, 0.87), "keel": Color(0.24, 0.27, 0.31), "trim": Color(0.72, 0.23, 0.18),
		"deck": Color(0.66, 0.50, 0.35), "keep_cabin": true,
		"dome": Vector3(0.22, 1.78, 0.34), "dome_pole": 0.34, "lamps": Vector3(0.0, 1.78, 0.92), "lamp_pole": 0.16, "lamp_w": 0.42,
		"icebox": Vector3(-0.26, 0.8, -0.72), "tub": Vector3(0.36, 0.8, -0.66), "stern_z": -1.5, "gantry_h": 1.15, "gantry_x": 0.62,
	},
	"longliner": {
		"model": "boat-tug-a", "scale": Vector3(1.32, 1.34, 1.66), "k": 1.26,
		"hull": Color(0.19, 0.31, 0.41), "keel": Color(0.58, 0.22, 0.17), "trim": Color(0.87, 0.65, 0.27),
		"deck": Color(0.60, 0.46, 0.33), "keep_cabin": false,
		"dome": Vector3(0.0, 1.98, -0.52), "dome_pole": 0.34, "lamps": Vector3(0.0, 1.98, -0.14), "lamp_pole": 0.14, "lamp_w": 0.42,
		"icebox": Vector3(-0.22, 0.8, -1.02), "tub": Vector3(0.42, 0.8, -1.02), "stern_z": -1.42, "gantry_h": 1.12, "gantry_x": 0.60,
	},
	"trawler": {
		"model": "boat-tug-a", "scale": Vector3(1.68, 1.62, 1.80), "k": 1.44,
		"hull": Color(0.93, 0.88, 0.77), "keel": Color(0.60, 0.27, 0.17), "trim": Color(0.18, 0.41, 0.36),
		"deck": Color(0.52, 0.44, 0.36), "keep_cabin": false,
		"dome": Vector3(0.18, 2.18, 0.42), "dome_pole": 0.30, "lamps": Vector3(0.0, 2.18, 0.72), "lamp_pole": 0.14, "lamp_w": 0.46,
		"icebox": Vector3(-0.36, 0.8, -0.30), "tub": Vector3(0.42, 0.8, -0.30), "stern_z": -1.46, "gantry_h": 1.22, "gantry_x": 0.62,
	},
}
## The harbor boat's hitch: how deep a kit unit of hull hangs under the pivot.
const DRAFT: float = 0.28
const SEAT: float = 0.8 # deck height of both kit hulls, in kit units

const STEEL := Color(0.55, 0.60, 0.64)
const RUBBER := Color(0.13, 0.14, 0.16)
const COPPER := Color(0.78, 0.45, 0.27)
const GLASS := Color(0.55, 0.78, 0.88)
const LENS := Color(1.0, 0.94, 0.74)
const BUOY := Color(0.95, 0.47, 0.18)
const NET_GREEN := Color(0.24, 0.50, 0.42)
const ICE_BLUE := Color(0.36, 0.62, 0.78)
const WHITE := Color(0.96, 0.95, 0.91)

static var _mesh_cache: Dictionary = {} # signature -> [hull ArrayMesh, beam ArrayMesh or null]

var signature: String = ""
var time_of_day: TimeOfDay
var _beam_mat: StandardMaterial3D
var _beam: float = -1.0

# Build buffers, only alive while a mesh is being put together.
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _s := Vector3.ONE
var _k: float = 1.0


## Drops the cached boat meshes (App.clear_caches).
static func clear_caches() -> void:
	_mesh_cache = {}


static func signature_for(hull_id: String, tiers: Dictionary) -> String:
	var bits: Array[String] = [hull_id]
	for slot in SimFleet.PART_SLOTS:
		bits.append(str(clampi(int(tiers.get(slot, 1)), 1, 3)))
	return "/".join(bits)


## The tier of every part fitted in a harbor's fleet.
static func fleet_tiers(fleet: SimFleet) -> Dictionary:
	var out: Dictionary = {}
	for slot in SimFleet.PART_SLOTS:
		out[slot] = fleet.part_tier(slot)
	return out


static func create(hull_id: String, tiers: Dictionary, tod: TimeOfDay = null) -> BoatModel:
	var boat := BoatModel.new()
	boat.name = "BoatModel"
	boat.time_of_day = tod
	boat.refit(hull_id, tiers)
	return boat


## Half the hull length and width in metres, fittings included.
static func half_extents(hull_id: String) -> Vector2:
	var spec: Dictionary = HULLS.get(hull_id, HULLS["skiff"])
	var sc: Vector3 = spec["scale"]
	return Vector2((1.935 if str(spec["model"]) == "boat-fishing-small" else 1.735) * sc.z, 0.8925 * sc.x)


## Height of the mast top above the pivot, for labels.
static func label_height(hull_id: String) -> float:
	return {"skiff": 2.2, "cutter": 3.1, "longliner": 3.35, "trawler": 4.0}.get(hull_id, 2.4) as float


## Swaps the meshes for this hull and these parts. True when anything changed.
func refit(hull_id: String, tiers: Dictionary) -> bool:
	var want := signature_for(hull_id, tiers)
	if want == signature:
		return false
	signature = want
	if not _mesh_cache.has(want):
		_mesh_cache[want] = _bake(hull_id if HULLS.has(hull_id) else "skiff", tiers)
	var meshes: Array = _mesh_cache[want]
	_show_mesh("Hull", meshes[0] as ArrayMesh)
	_show_mesh("LightBeams", meshes[1] as ArrayMesh)
	set_process(meshes[1] != null)
	return true


func _show_mesh(node_name: String, mesh: ArrayMesh) -> void:
	var mi := get_node_or_null(node_name) as MeshInstance3D
	if mesh == null:
		if mi != null:
			remove_child(mi)
			mi.queue_free()
		return
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = node_name
		add_child(mi)
		if node_name == "Hull":
			mi.material_override = HarborArt.batch_material(0.82)
		else:
			_beam_mat = StandardMaterial3D.new()
			_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			_beam_mat.vertex_color_use_as_albedo = true
			_beam_mat.disable_fog = true
			mi.material_override = _beam_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_beam = -1.0
	mi.mesh = mesh


## The floodlights come on at dusk and fade out again at dawn.
func _process(delta: float) -> void:
	var goal := 1.0 if time_of_day != null and time_of_day.is_night() else 0.0
	var was := _beam
	_beam = goal if _beam < 0.0 else move_toward(_beam, goal, delta * 1.4)
	if is_equal_approx(was, _beam) or _beam_mat == null:
		return
	_beam_mat.albedo_color = Color(1, 1, 1, _beam)
	(get_node("LightBeams") as MeshInstance3D).visible = _beam > 0.01


# ------------------------------------------------------------- baking ----

func _bake(hull_id: String, tiers: Dictionary) -> Array:
	var spec: Dictionary = HULLS[hull_id]
	_s = spec["scale"]
	_k = float(spec["k"])
	_begin()
	_bake_kit_hull(spec)
	call("_dress_" + hull_id, spec, tiers)
	_fit_hull(hull_id, spec, int(tiers.get("hull", 1)))
	_fit_sonar(spec, int(tiers.get("sonar", 1)))
	_fit_lights(spec, int(tiers.get("lights", 1)))
	_fit_icebox(spec, int(tiers.get("icebox", 1)))
	_fit_winch(spec, int(tiers.get("winch", 1)))
	var hull := _commit()
	var beams: ArrayMesh = null
	if int(tiers.get("lights", 1)) >= 2:
		_begin()
		_bake_beams(hull_id, spec, int(tiers.get("lights", 1)))
		beams = _commit()
	_begin()
	return [hull, beams]


func _begin() -> void:
	_v = PackedVector3Array()
	_n = PackedVector3Array()
	_c = PackedColorArray()


## Kit space (bow +Z) to boat space (bow +X), sunk to its draft.
func _commit() -> ArrayMesh:
	var turn := Basis(Vector3.UP, PI * 0.5)
	var drop := Vector3(0.0, -DRAFT * _s.y, 0.0)
	for i in _v.size():
		_v[i] = turn * _v[i] + drop
		_n[i] = turn * _n[i]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_COLOR] = _c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Copies the kit hull, painting each palette cell of its colour map in this
## class's colours and leaving out the parts that get their own shape here.
func _bake_kit_hull(spec: Dictionary) -> void:
	var kit := HarborArt.model("watercraft-kit", str(spec["model"]))
	var found := kit.find_children("*", "MeshInstance3D", true, false)
	if found.is_empty():
		kit.free()
		return
	var arrays := (found[0] as MeshInstance3D).mesh.surface_get_arrays(0)
	var sv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var sn: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	kit.free()
	var keep_cabin := bool(spec["keep_cabin"])
	var hull: Color = spec["hull"]
	var trim: Color = spec["trim"]
	var deck: Color = spec["deck"]
	var keel: Color = spec["keel"]
	for t in range(0, idx.size(), 3):
		var mid := (sv[idx[t]] + sv[idx[t + 1]] + sv[idx[t + 2]]) / 3.0
		var cell := uv[idx[t]]
		var col := hull
		if cell.x < 0.2: # windows
			if not keep_cabin:
				continue
			col = GLASS
		elif cell.x < 0.4 and cell.y > 0.78 and cell.y < 0.85: # deck
			col = deck
		elif cell.x < 0.6: # funnels
			continue
		elif cell.x > 0.8 or cell.y < 0.7: # painted gunwale and roof
			col = trim
			if mid.y > 1.42:
				if not keep_cabin:
					continue
				col = trim.darkened(0.08)
		elif minf(sv[idx[t]].y, minf(sv[idx[t + 1]].y, sv[idx[t + 2]].y)) > 0.75: # cabin and masts
			if not keep_cabin or mid.z < 0.0:
				continue
			col = WHITE
		elif mid.y < 0.42:
			col = keel
		for k in 3:
			var i := idx[t + k]
			_v.append(sv[i] * _s)
			_n.append((sn[i] / _s).normalized())
			_c.append(col)


# --- Shapes. Spots are kit units, sizes are metres times the hull's k. ---

func _at(p: Vector3) -> Vector3:
	return p * _s


func _prim(mesh: PrimitiveMesh, xf: Transform3D, col: Color) -> void:
	HarborArt._append_primitive(mesh, xf, col, _v, _n, _c)


func _box(size: Vector3, center: Vector3, col: Color, rot: Vector3 = Vector3.ZERO) -> void:
	var m := BoxMesh.new()
	m.size = size
	_prim(m, Transform3D(Basis.from_euler(rot), center), col)


func _tube(radius: float, height: float, center: Vector3, col: Color, rot: Vector3 = Vector3.ZERO, top: float = -1.0, sides: int = 10) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = radius
	m.top_radius = radius if top < 0.0 else top
	m.height = height
	m.radial_segments = sides
	m.rings = 0
	_prim(m, Transform3D(Basis.from_euler(rot), center), col)


func _ball(radius: float, center: Vector3, col: Color, squash: float = 1.0, half: bool = false) -> void:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius if half else radius * 2.0
	m.is_hemisphere = half
	m.radial_segments = 12
	m.rings = 5 if half else 6
	_prim(m, Transform3D(Basis.from_scale(Vector3(1.0, squash, 1.0)), center), col)


## A round bar between two points (masts, stays, booms).
func _bar(from: Vector3, to: Vector3, radius: float, col: Color, sides: int = 7) -> void:
	var dir := to - from
	var axis := Vector3.UP.cross(dir.normalized())
	var turn := Basis.IDENTITY if axis.length() < 0.001 else Basis(axis.normalized(), Vector3.UP.angle_to(dir))
	var m := CylinderMesh.new()
	m.bottom_radius = radius
	m.top_radius = radius
	m.height = dir.length()
	m.radial_segments = sides
	m.rings = 0
	_prim(m, Transform3D(turn, (from + to) * 0.5), col)


## A block with cut corners, like the kit's cabins: `size` at the foot, `taper`
## the size of its top, standing on `foot`.
func _block(size: Vector3, foot: Vector3, col: Color, taper: Vector2 = Vector2.ONE, cut: float = 0.12, lean: float = 0.0) -> void:
	var c := minf(cut, minf(size.x, size.z) * 0.4)
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var ring: Array[Vector2] = [Vector2(-hx + c, -hz), Vector2(hx - c, -hz), Vector2(hx, -hz + c), Vector2(hx, hz - c),
		Vector2(hx - c, hz), Vector2(-hx + c, hz), Vector2(-hx, hz - c), Vector2(-hx, -hz + c)]
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	for p in ring:
		low.append(foot + Vector3(p.x, 0.0, p.y))
		high.append(foot + Vector3(p.x * taper.x, size.y, p.y * taper.y + lean))
	for i in 8:
		var j := (i + 1) % 8
		_quad(low[i], high[i], high[j], low[j], col)
	for i in range(1, 7):
		_tri(high[0], high[i + 1], high[i], col)
		_tri(low[0], low[i], low[i + 1], col.darkened(0.2))


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(a, b, c, col)
	_tri(a, c, d, col)


func _tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	for p: Vector3 in [a, b, c]:
		_v.append(p)
		_n.append(normal)
		_c.append(col)


## A slim pennant flying aft from a mast top.
func _pennant(top: Vector3, length: float, col: Color) -> void:
	var a := top
	var b := top + Vector3(0.0, -length * 0.34, 0.0)
	var tip := top + Vector3(0.05, -length * 0.20, -length)
	_tri(a, b, tip, col)
	_tri(a, tip, b, col)


func _ring_buoy(center: Vector3, radius: float, facing: float) -> void:
	for i in 8:
		var a := TAU * float(i) / 8.0
		var b := TAU * float(i + 1) / 8.0
		var side := Basis(Vector3.UP, facing)
		_bar(center + side * Vector3(cos(a), sin(a), 0.0) * radius, center + side * Vector3(cos(b), sin(b), 0.0) * radius,
			radius * 0.3, BUOY if i % 2 == 0 else WHITE, 6)


# --- Hull classes ---

## Open day boat: benches, a steering stand with a windscreen, an outboard.
func _dress_skiff(spec: Dictionary, tiers: Dictionary) -> void:
	var wood := HarborArt.TIMBER_LIGHT
	for z: float in [0.86, -0.98]:
		_box(Vector3(1.22, 0.07, 0.30), _at(Vector3(0.0, 0.98, z)), wood)
		_box(Vector3(0.09, 0.16, 0.24), _at(Vector3(0.0, 0.88, z)), HarborArt.TIMBER_DARK)
	_block(Vector3(0.56, 0.50, 0.36), _at(Vector3(0.0, SEAT, 0.2)), WHITE, Vector2(0.92, 0.8), 0.07)
	_box(Vector3(0.50, 0.28, 0.035), _at(Vector3(0.0, 1.42, 0.33)), GLASS, Vector3(-0.35, 0.0, 0.0))
	_box(Vector3(0.56, 0.035, 0.05), _at(Vector3(0.0, 1.55, 0.28)), spec["trim"] as Color, Vector3(-0.35, 0.0, 0.0))
	_wheel(_at(Vector3(0.0, 1.27, 0.0)), 0.13)
	# Coiled rope and a fender on the bow
	_tube(0.17, 0.07, _at(Vector3(0.0, 1.03, 1.42)), HarborArt.ROPE)
	_tube(0.09, 0.09, _at(Vector3(0.0, 1.05, 1.42)), HarborArt.ROPE.darkened(0.2))
	# A short flag staff at the quarter
	var staff := _at(Vector3(0.72, 1.0, -1.55))
	_bar(staff, staff + Vector3(0.05, 0.85, -0.12), 0.022, HarborArt.TIMBER_DARK)
	_pennant(staff + Vector3(0.05, 0.85, -0.12), 0.42, HarborArt.SHED_RED)
	_outboards(int(tiers.get("engine", 1)))


func _wheel(center: Vector3, radius: float) -> void:
	_tube(radius, 0.03, center, HarborArt.TIMBER_DARK, Vector3(PI * 0.5 - 0.4, 0.0, 0.0))
	_tube(radius * 0.72, 0.035, center, WHITE, Vector3(PI * 0.5 - 0.4, 0.0, 0.0))


## The skiff has no engine room, so its engine tiers hang on the transom.
func _outboards(tier: int) -> void:
	var spots: Array[float] = [0.0]
	if tier >= 3:
		spots = [-0.24, 0.24]
	var cowl: Color = [Color(0.42, 0.46, 0.50), HarborArt.SHED_RED, Color(0.16, 0.20, 0.25)][tier - 1]
	var size := 0.82 if tier == 1 else 1.0
	for x in spots:
		var p := _at(Vector3(x, 1.0, -1.86))
		_block(Vector3(0.28, 0.30, 0.34) * size, p + Vector3(0.0, 0.06, -0.06), cowl, Vector2(0.86, 0.8), 0.07)
		_box(Vector3(0.29, 0.05, 0.35) * size, p + Vector3(0.0, 0.10, -0.06), COPPER if tier >= 3 else WHITE)
		_box(Vector3(0.11, 0.85, 0.14) * size, p + Vector3(0.0, -0.36, -0.08), STEEL)


## Coastal runner: the kit wheelhouse, a mast with a furled sail and shrouds.
func _dress_cutter(spec: Dictionary, tiers: Dictionary) -> void:
	var red: Color = spec["trim"]
	var foot := _at(Vector3(0.0, SEAT, -0.16))
	var top := _at(Vector3(0.0, 2.72, -0.16))
	_bar(foot, top, 0.055, HarborArt.TIMBER_LIGHT, 8)
	_ball(0.075, top, HarborArt.SHED_OCHRE)
	_pennant(top - Vector3(0.0, 0.08, 0.0), 0.62, HarborArt.SHED_OCHRE)
	# Boom with its sail furled along it
	var boom_a := _at(Vector3(0.0, 1.62, -0.2))
	var boom_b := _at(Vector3(0.0, 1.70, -1.42))
	_bar(boom_a, boom_b, 0.04, HarborArt.TIMBER, 7)
	for i in 5:
		var f := lerpf(0.10, 0.84, float(i) / 4.0)
		_bar(boom_a.lerp(boom_b, f - 0.09) + Vector3(0, 0.09, 0), boom_a.lerp(boom_b, f + 0.10) + Vector3(0, 0.09, 0), 0.105 - 0.008 * float(i), Color(0.90, 0.83, 0.68), 8)
		_tube(0.115 - 0.008 * float(i), 0.03, boom_a.lerp(boom_b, f) + Vector3(0, 0.09, 0), red, Vector3(PI * 0.5, 0, 0), -1.0, 8)
	# Shrouds and forestay
	for x: float in [-0.78, 0.78]:
		_bar(top - Vector3(0, 0.12, 0), _at(Vector3(x, 1.0, -0.42)), 0.014, HarborArt.IRON, 4)
	_bar(top - Vector3(0, 0.12, 0), _at(Vector3(0.0, 1.05, 1.78)), 0.014, HarborArt.IRON, 4)
	_bar(top - Vector3(0, 0.12, 0), boom_b, 0.012, HarborArt.ROPE, 4)
	_ring_buoy(_at(Vector3(0.60, 1.24, 0.42)), 0.15, PI * 0.5)
	_ring_buoy(_at(Vector3(-0.60, 1.24, 0.42)), 0.15, PI * 0.5)
	_stacks(_at(Vector3(-0.34, 1.78, 0.18)), int(tiers.get("engine", 1)), 0.75)


## Offshore longliner: wheelhouse aft, a long line shelter forward, two masts
## with a derrick, and a rack of dan buoys.
func _dress_longliner(spec: Dictionary, tiers: Dictionary) -> void:
	var ochre: Color = spec["trim"]
	var slate: Color = spec["hull"]
	_wheelhouse(Vector3(0.0, SEAT, -0.46), Vector3(1.10, 1.32, 1.12), slate.lerp(ROOF_BLUE, 0.4))
	# Line shelter: a low rounded house running to the foredeck, with hatches
	_block(Vector3(1.24, 0.52, 1.70), _at(Vector3(0.0, SEAT, 0.42)), WHITE, Vector2(0.94, 0.96), 0.12)
	_block(Vector3(1.34, 0.11, 1.80), _at(Vector3(0.0, SEAT, 0.42)) + Vector3(0, 0.52, 0), ochre, Vector2(0.92, 0.94), 0.14)
	for z: float in [0.14, 0.62]:
		_block(Vector3(0.50, 0.07, 0.42), _at(Vector3(0.0, SEAT, z)) + Vector3(0, 0.63, 0), HarborArt.TIMBER, Vector2(0.94, 0.94), 0.05)
	for x: float in [-1.0, 1.0]:
		for z: float in [0.08, 0.42, 0.76]:
			_tube(0.085, 0.05, _at(Vector3(0.0, SEAT, z)) + Vector3(x * 0.605, 0.28, 0), GLASS, Vector3(0, 0, PI * 0.5), -1.0, 10)
	# Foremast and derrick, stayed to the bow and the wheelhouse
	var foot := _at(Vector3(0.0, SEAT, 1.02))
	var top := _at(Vector3(0.0, 2.36, 0.98))
	_bar(foot, top, 0.06, ochre, 8)
	_bar(foot + Vector3(0, 0.62, 0), _at(Vector3(0.0, 2.02, 0.16)), 0.04, ochre, 7)
	_bar(top, _at(Vector3(0.0, 2.02, 0.16)), 0.014, HarborArt.IRON, 4)
	_bar(top, _at(Vector3(0.0, 1.05, 1.60)), 0.014, HarborArt.IRON, 4)
	_bar(_at(Vector3(0.0, 2.02, 0.16)), _at(Vector3(0.0, 1.62, 0.16)), 0.012, HarborArt.ROPE, 4)
	for x: float in [-0.70, 0.70]:
		_bar(top, _at(Vector3(x, 1.0, 0.86)), 0.014, HarborArt.IRON, 4)
	_box(Vector3(0.62, 0.05, 0.06), top - Vector3(0, 0.22, 0), ochre)
	# Line hauler wheel on the starboard rail
	_tube(0.20, 0.10, _at(Vector3(-0.86, 1.16, 0.10)) + Vector3(0.10, 0.08, 0), STEEL, Vector3(0, 0, PI * 0.5))
	_tube(0.09, 0.14, _at(Vector3(-0.86, 1.16, 0.10)) + Vector3(0.10, 0.08, 0), BUOY, Vector3(0, 0, PI * 0.5))
	# Dan buoys racked along the port quarter
	for i in 3:
		var p := _at(Vector3(0.62, 1.0, -0.86 - 0.17 * float(i)))
		_bar(p, p + Vector3(0.0, 1.0, 0.0), 0.018, HarborArt.TIMBER_LIGHT, 5)
		_ball(0.115, p + Vector3(0, 0.28, 0), BUOY)
		_pennant(p + Vector3(0, 1.0, 0), 0.26, HarborArt.SHED_RED if i != 1 else ochre)
	_stacks(_at(Vector3(-0.26, 1.98, -0.78)), int(tiers.get("engine", 1)), 0.85)


const ROOF_BLUE := Color(0.22, 0.25, 0.28)


## Flagship: whaleback bow, a tall two-storey bridge, a banded funnel, a
## goalpost mast with outrigger booms and a net drum full of green net.
func _dress_trawler(spec: Dictionary, tiers: Dictionary) -> void:
	var rust := Color(0.80, 0.40, 0.22)
	var green: Color = spec["trim"]
	var cream: Color = spec["hull"]
	# Whaleback: the closed foredeck
	_block(Vector3(2.02, 0.42, 1.05), _at(Vector3(0.0, 0.92, 1.12)), green, Vector2(0.80, 0.72), 0.42, -0.02)
	_block(Vector3(1.66, 0.06, 0.80), _at(Vector3(0.0, 0.92, 1.12)) + Vector3(0, 0.42, -0.02), cream, Vector2(0.96, 0.96), 0.32)
	_tube(0.12, 0.16, _at(Vector3(0.0, 0.92, 1.14)) + Vector3(0, 0.55, 0), HarborArt.IRON)
	# Bridge: lower house, then the wheelhouse with its window band
	_block(Vector3(1.74, 0.86, 1.36), _at(Vector3(0.0, SEAT, 0.48)), WHITE, Vector2(0.96, 0.96), 0.16)
	_block(Vector3(1.86, 0.08, 1.50), _at(Vector3(0.0, SEAT, 0.48)) + Vector3(0, 0.86, 0), rust, Vector2(0.98, 0.98), 0.18)
	for x: float in [-1.0, 1.0]:
		for z: float in [-0.34, 0.0, 0.34]:
			_tube(0.11, 0.05, _at(Vector3(0.0, SEAT, 0.48)) + Vector3(x * 0.85, 0.48, z), GLASS, Vector3(0, 0, PI * 0.5), -1.0, 10)
	_wheelhouse(Vector3(0.0, SEAT + 0.58, 0.54), Vector3(1.44, 1.06, 0.98), rust)
	# Funnel
	_stacks(_at(Vector3(0.0, SEAT + 0.58, 0.14)), int(tiers.get("engine", 1)), 1.25)
	# Goalpost mast and the two outrigger booms, folded up
	var post_z := -0.52
	for x: float in [-0.60, 0.60]:
		_bar(_at(Vector3(x, SEAT, post_z)), _at(Vector3(x * 0.72, 2.10, post_z)), 0.075, cream, 8)
		var heel := _at(Vector3(x * 1.12, 1.02, post_z))
		var tip := _at(Vector3(x * 1.34, 2.42, post_z - 0.30))
		_bar(heel, tip, 0.055, rust, 7)
		_bar(tip, _at(Vector3(x * 0.72, 2.10, post_z)), 0.014, HarborArt.IRON, 4)
		_bar(_at(Vector3(x * 0.72, 2.10, post_z)), _at(Vector3(x * 0.5, 1.86, 0.30)), 0.014, HarborArt.IRON, 4)
		_ball(0.085, tip, BUOY)
	_bar(_at(Vector3(-0.46, 2.08, post_z)), _at(Vector3(0.46, 2.08, post_z)), 0.07, cream, 8)
	_bar(_at(Vector3(0.0, 2.08, post_z)), _at(Vector3(0.0, 2.52, post_z)), 0.04, cream, 7)
	_pennant(_at(Vector3(0.0, 2.52, post_z)), 0.6, rust)
	# Net drum
	var drum := _at(Vector3(0.0, SEAT, -0.92)) + Vector3(0, 0.44, 0)
	_tube(0.33, 1.12, drum, NET_GREEN, Vector3(0, 0, PI * 0.5), -1.0, 12)
	for x: float in [-0.60, 0.60]:
		_tube(0.44, 0.07, drum + Vector3(x, 0, 0), HarborArt.IRON, Vector3(0, 0, PI * 0.5), -1.0, 12)
	for i in 4:
		_ball(0.085, drum + Vector3(-0.39 + 0.26 * float(i), 0.30, 0.12 - 0.08 * float(i % 2)), BUOY)
	_ring_buoy(_at(Vector3(0.0, SEAT, 0.48)) + Vector3(0.93, 0.50, -0.42), 0.16, PI * 0.5)


## A cabin with a wrap-around window band and an overhanging roof.
func _wheelhouse(foot_kit: Vector3, size: Vector3, roof: Color) -> void:
	var foot := _at(foot_kit)
	_block(size, foot, WHITE, Vector2(0.94, 0.94), 0.14)
	var band_y := size.y * 0.58
	var w := lerpf(1.0, 0.94, 0.72)
	# Panes sit a little proud of the wall, with the corner posts left white.
	for side: float in [-1.0, 1.0]:
		_box(Vector3(0.03, size.y * 0.27, size.z * 0.62), foot + Vector3(side * size.x * 0.5 * w, band_y + size.y * 0.13, 0), GLASS)
	for x: float in [-0.5, 0.5]:
		_box(Vector3(size.x * 0.34, size.y * 0.27, 0.03), foot + Vector3(x * size.x * 0.40, band_y + size.y * 0.13, size.z * 0.5 * w), GLASS)
	_box(Vector3(size.x * 0.30, size.y * 0.62, 0.03), foot + Vector3(0, size.y * 0.33, -size.z * 0.5 * 0.985), HarborArt.TIMBER)
	_block(Vector3(size.x * 1.16, 0.12, size.z * 1.18), foot + Vector3(0, size.y, 0), roof, Vector2(0.90, 0.90), 0.18)


## Engine: a plain vent, a banded exhaust stack, then a copper-topped pair.
func _stacks(foot: Vector3, tier: int, size: float) -> void:
	var spots: Array[float] = [0.0]
	if tier >= 3:
		spots = [-0.19 * size, 0.19 * size]
	var high := [0.30, 0.52, 0.66][tier - 1] as float * size
	for x in spots:
		var p := foot + Vector3(x, 0, 0)
		var r := (0.10 if tier != 2 else 0.14) * size
		_tube(r * 1.1, high, p + Vector3(0, high * 0.5, 0), Color(0.30, 0.33, 0.37), Vector3.ZERO, r)
		if tier >= 2:
			_tube(r * 1.18, high * 0.24, p + Vector3(0, high * 0.60, 0), HarborArt.SHED_RED if tier == 2 else COPPER)
		_tube(r * 1.25, 0.05, p + Vector3(0, high, 0), HarborArt.IRON)


# --- Fitted parts ---

## Hull: copper sheathing along the waterline, then rubber fenders and a steel rail.
func _fit_hull(hull_id: String, _spec: Dictionary, tier: int) -> void:
	if tier < 2:
		return
	var half := half_extents(hull_id)
	var long := half.x * 0.62
	for side: float in [-1.0, 1.0]:
		var x := side * 0.845 * _s.x
		_box(Vector3(0.07, 0.13, long * 2.0), Vector3(x, 0.60 * _s.y, -half.x * 0.32), COPPER)
		_box(Vector3(0.09, 0.05, long * 2.0), Vector3(x, 0.72 * _s.y, -half.x * 0.32), COPPER.darkened(0.18))
		if tier < 3:
			continue
		for i in 3:
			var z := lerpf(-half.x * 0.72, half.x * 0.12, float(i) / 2.0)
			_tube(0.17 * _k, 0.11, Vector3(side * (0.8925 * _s.x), 0.66 * _s.y, z), RUBBER, Vector3(0, 0, PI * 0.5), -1.0, 12)
			_tube(0.08 * _k, 0.13, Vector3(side * (0.8925 * _s.x), 0.66 * _s.y, z), STEEL, Vector3(0, 0, PI * 0.5), -1.0, 10)
	_box(Vector3(1.5 * _s.x, 0.13, 0.07), Vector3(0, 0.60 * _s.y, -half.x + 0.02), COPPER)


## Sonar: a radar dome on a post, then a bigger dome with a scanner bar and whips.
func _fit_sonar(spec: Dictionary, tier: int) -> void:
	if tier < 2:
		return
	var foot := _at(spec["dome"] as Vector3)
	var pole := float(spec["dome_pole"]) * _k
	var r := (0.21 if tier == 2 else 0.25) * _k
	_bar(foot, foot + Vector3(0, pole, 0), 0.035 * _k, STEEL, 8)
	var top := foot + Vector3(0, pole, 0)
	_tube(r * 0.78, 0.07 * _k, top, STEEL, Vector3.ZERO, r)
	_tube(r, 0.10 * _k, top + Vector3(0, 0.07 * _k, 0), NET_GREEN if tier == 2 else ICE_BLUE, Vector3.ZERO, -1.0, 12)
	_ball(r, top + Vector3(0, 0.11 * _k, 0), WHITE, 0.95, true)
	if tier < 3:
		return
	var up := top + Vector3(0, 0.11 * _k + r * 0.95, 0)
	_bar(up, up + Vector3(0, 0.13 * _k, 0), 0.03 * _k, STEEL, 6)
	_box(Vector3(0.62, 0.09, 0.09) * _k, up + Vector3(0, 0.16 * _k, 0), HarborArt.SHED_RED, Vector3(0, 0.5, 0))
	for x: float in [-0.12, 0.12]:
		_bar(foot + Vector3(x * 1.6 * _k, 0, -0.10), foot + Vector3(x * 2.0 * _k, pole + 0.62 * _k, -0.22), 0.012, WHITE, 4)


func _lamp_spots(spec: Dictionary, tier: int) -> Array[Vector3]:
	var foot := _at(spec["lamps"] as Vector3)
	var y := float(spec["lamp_pole"]) * _k + (0.05 if tier == 2 else 0.20) * _k
	var wide := float(spec["lamp_w"]) * _s.x
	var out: Array[Vector3] = []
	for x: float in ([-0.5, 0.5] if tier == 2 else [-1.0, -0.36, 0.36, 1.0]):
		out.append(foot + Vector3(x * wide, y, 0.05))
	return out


## Lights: a pair of deck lamps, then a tall rack of four floodlights.
func _fit_lights(spec: Dictionary, tier: int) -> void:
	if tier < 2:
		return
	var foot := _at(spec["lamps"] as Vector3)
	var wide := float(spec["lamp_w"]) * _s.x
	var spots := _lamp_spots(spec, tier)
	var bar_y := spots[0].y - 0.10 * _k
	var reach := wide * (0.62 if tier == 2 else 1.12)
	_bar(Vector3(-reach, bar_y, foot.z), Vector3(reach, bar_y, foot.z), 0.035 * _k, HarborArt.IRON, 7)
	for x: float in [-reach * 0.8, reach * 0.8]:
		_bar(Vector3(x, foot.y, foot.z), Vector3(x, bar_y, foot.z), 0.03 * _k, HarborArt.IRON, 6)
	for p in spots:
		var tilt := Vector3(PI * 0.5 + 0.35, 0, 0)
		_tube(0.075 * _k, 0.15 * _k, p, Color(0.93, 0.70, 0.24), tilt, 0.125 * _k, 10)
		_tube(0.105 * _k, 0.02, p + Vector3(0, -0.030, 0.076) * _k, LENS, tilt, -1.0, 10)


## Ice box: a cream insulated chest with a blue lid, then a second, live-well tub.
func _fit_icebox(spec: Dictionary, tier: int) -> void:
	if tier < 2:
		return
	var foot := _at(spec["icebox"] as Vector3)
	var size := Vector3(0.66, 0.38, 0.46) * _k * (1.0 if tier == 2 else 1.12)
	_block(size, foot, WHITE, Vector2(0.96, 0.96), 0.05)
	_block(Vector3(size.x * 1.08, 0.09 * _k, size.z * 1.10), foot + Vector3(0, size.y, 0), ICE_BLUE, Vector2(0.94, 0.92), 0.06)
	_box(Vector3(size.x * 1.01, 0.05 * _k, size.z * 1.01), foot + Vector3(0, size.y * 0.45, 0), ICE_BLUE)
	for x: float in [-0.28, 0.28]:
		_box(Vector3(0.05, 0.12, 0.03) * _k, foot + Vector3(x * size.x, size.y * 0.9, -size.z * 0.5), STEEL)
	if tier < 3:
		return
	# Live well: a round blue tub, brim-full, with an air hose
	var tub := _at(spec["tub"] as Vector3)
	var r := 0.25 * _k
	_tube(r, 0.36 * _k, tub + Vector3(0, 0.18 * _k, 0), ICE_BLUE.darkened(0.15), Vector3.ZERO, r * 1.06, 12)
	_tube(r * 1.12, 0.05 * _k, tub + Vector3(0, 0.36 * _k, 0), WHITE, Vector3.ZERO, -1.0, 12)
	_tube(r * 0.94, 0.02, tub + Vector3(0, 0.39 * _k, 0), Color(0.60, 0.88, 0.95), Vector3.ZERO, -1.0, 12)
	_bar(tub + Vector3(r, 0.42 * _k, 0), tub + Vector3(r * 1.1, 0.05, -r), 0.02, HarborArt.IRON, 5)


## Winch: an A-frame over the stern with a warp drum, then a taller double frame.
func _fit_winch(spec: Dictionary, tier: int) -> void:
	if tier < 2:
		return
	var z := float(spec["stern_z"]) * _s.z
	var deck := SEAT * _s.y
	var half := float(spec["gantry_x"]) * _s.x
	var high := float(spec["gantry_h"]) * _k * (1.0 if tier == 2 else 1.18)
	var frame := Color(0.90, 0.60, 0.20)
	var legs: Array[float] = [0.0]
	if tier >= 3:
		legs = [0.0, 0.34 * _k]
	for dz in legs:
		for side: float in [-1.0, 1.0]:
			_bar(Vector3(side * half, deck, z + dz + 0.12), Vector3(side * half * 0.78, deck + high, z + dz - 0.10), 0.055 * _k, frame, 8)
		_bar(Vector3(-half * 0.86, deck + high, z + dz - 0.10), Vector3(half * 0.86, deck + high, z + dz - 0.10), 0.065 * _k, frame, 8)
	if tier >= 3:
		for side: float in [-1.0, 1.0]:
			_bar(Vector3(side * half * 0.78, deck + high, z - 0.10), Vector3(side * half * 0.78, deck + high, z + legs[1] - 0.10), 0.045 * _k, frame, 7)
	# Hanging block and hook
	for x: float in ([0.0] if tier == 2 else [-half * 0.42, half * 0.42]):
		var hang := Vector3(x, deck + high, z - 0.10)
		_bar(hang, hang + Vector3(0, -0.30 * _k, 0), 0.014, HarborArt.IRON, 4)
		_tube(0.085 * _k, 0.06 * _k, hang + Vector3(0, -0.34 * _k, 0), HarborArt.SHED_RED, Vector3(0, 0, PI * 0.5), -1.0, 10)
	# Warp drum between the legs
	var drum := Vector3(0, deck + 0.24 * _k, z + 0.16)
	_tube(0.13 * _k, half * 1.05, drum, HarborArt.ROPE, Vector3(0, 0, PI * 0.5), -1.0, 10)
	for side: float in [-1.0, 1.0]:
		_tube(0.21 * _k, 0.05 * _k, drum + Vector3(side * half * 0.55, 0, 0), STEEL, Vector3(0, 0, PI * 0.5), -1.0, 12)


# --- Night beams ---

## Additive glow: a halo on every lamp, a soft wedge of light ahead of the bow and
## the pool it leaves on the water. Alpha carries the fade.
func _bake_beams(hull_id: String, spec: Dictionary, tier: int) -> void:
	var strong := 0.26 if tier == 2 else 0.34
	var spots := _lamp_spots(spec, tier)
	var bow := half_extents(hull_id).x
	var sea := DRAFT * _s.y - 0.11
	var warm := Color(1.0, 0.84, 0.52)
	var reach := bow + (2.6 if tier == 2 else 3.8)
	for p in spots:
		_halo(p + Vector3(0, -0.03, 0.10) * _k, 0.30 * _k, Color(warm, 0.85))
		var spread := 0.75 * _k
		var far := Vector3(p.x * 1.7, sea + 0.05, reach)
		var hot := Color(warm, strong * 0.55)
		var none := Color(warm, 0.0)
		_fade_tri(p, far + Vector3(-spread, 0, 0), far + Vector3(spread, 0, 0), hot, none, none)
		_fade_tri(p, far + Vector3(0, 0, spread), far + Vector3(0, 0, -spread * 1.6), hot, none, none)
	var center := Vector3(0, sea, bow + (1.3 if tier == 2 else 1.9))
	var pool := Vector2(1.5 * _k, 1.5 if tier == 2 else 2.2)
	for i in 20:
		var a := TAU * float(i) / 20.0
		var b := TAU * float(i + 1) / 20.0
		_fade_tri(center, center + Vector3(cos(a) * pool.x, 0, sin(a) * pool.y), center + Vector3(cos(b) * pool.x, 0, sin(b) * pool.y),
			Color(warm, strong * 1.5), Color(warm, 0.0), Color(warm, 0.0))


func _halo(center: Vector3, radius: float, col: Color) -> void:
	# Three crossed discs read as a round glow from every camera turn.
	for turn: Basis in [Basis.IDENTITY, Basis(Vector3.UP, PI * 0.5), Basis(Vector3.RIGHT, PI * 0.5)]:
		for i in 12:
			var a := TAU * float(i) / 12.0
			var b := TAU * float(i + 1) / 12.0
			_fade_tri(center, center + turn * Vector3(cos(a), sin(a), 0) * radius, center + turn * Vector3(cos(b), sin(b), 0) * radius,
				col, Color(col, 0.0), Color(col, 0.0))


## Compact low-profile boat fittings for the 3D fishing view (baked to 1 draw)
## so upgrades show without blocking the camera behind the angler.
static func build_fishing_fittings(tiers: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "BoatFittings"
	var sonar := clampi(int(tiers.get("sonar", 1)), 1, 3)
	var lights := clampi(int(tiers.get("lights", 1)), 1, 3)
	var icebox := clampi(int(tiers.get("icebox", 1)), 1, 3)
	var winch := clampi(int(tiers.get("winch", 1)), 1, 3)
	var built := false
	if icebox >= 2:
		built = true
		var chest := HarborArt.box("IceBox", Vector3(0.56, 0.28, 0.38), Vector3(-0.42, 0.36, -0.58), HarborArt.mat(WHITE, 0.7))
		root.add_child(chest)
		var lid := HarborArt.box("IceLid", Vector3(0.60, 0.07, 0.42), Vector3(-0.42, 0.52, -0.58), HarborArt.mat(ICE_BLUE, 0.7))
		root.add_child(lid)
		if icebox >= 3:
			var tub := HarborArt.cylinder("LiveWell", 0.20, 0.26, Vector3(0.46, 0.35, -0.52), HarborArt.mat(ICE_BLUE.darkened(0.15), 0.7), 10)
			root.add_child(tub)
	if sonar >= 2:
		built = true
		var post := HarborArt.cylinder("RadarPost", 0.03, 0.42, Vector3(0.56, 0.58, 0.32), HarborArt.mat(STEEL, 0.6), 7)
		root.add_child(post)
		var dome := HarborArt.cylinder("RadarDome", 0.16 if sonar == 2 else 0.20, 0.12, Vector3(0.56, 0.80, 0.32), HarborArt.mat(WHITE, 0.55), 10)
		root.add_child(dome)
		var band := HarborArt.cylinder("RadarBand", 0.17 if sonar == 2 else 0.21, 0.04, Vector3(0.56, 0.77, 0.32), HarborArt.mat(NET_GREEN if sonar == 2 else ICE_BLUE, 0.6), 10)
		root.add_child(band)
	if winch >= 2:
		built = true
		var frame_col := HarborArt.mat(Color(0.90, 0.60, 0.20), 0.65)
		var side_x := 0.56
		root.add_child(HarborArt.cylinder("WinchLegA", 0.035, 0.52, Vector3(side_x, 0.52, 0.86), frame_col, 7))
		root.add_child(HarborArt.cylinder("WinchLegB", 0.035, 0.52, Vector3(side_x - 0.34, 0.52, 0.86), frame_col, 7))
		var bar := HarborArt.cylinder("WinchBar", 0.03, 0.40, Vector3(side_x - 0.17, 0.76, 0.86), frame_col, 7)
		bar.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		root.add_child(bar)
		var drum := HarborArt.cylinder("WinchDrum", 0.09, 0.28, Vector3(side_x - 0.17, 0.42, 0.82), HarborArt.mat(HarborArt.ROPE, 0.85), 8)
		drum.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		root.add_child(drum)
	if lights >= 2:
		built = true
		var lamp_col := HarborArt.mat(HarborArt.IRON, 0.7)
		var bar_w := 1.16 if lights >= 3 else 1.0
		root.add_child(HarborArt.box("LightBar", Vector3(bar_w, 0.04, 0.04), Vector3(0.0, 0.62, 1.08), lamp_col))
		var glow_mat := HarborArt.mat(LENS, 0.4, HarborArt.LANTERN)
		var strip := HarborArt.box("LightStrip", Vector3(bar_w - 0.14, 0.08, 0.07), Vector3(0.0, 0.66, 1.12), glow_mat)
		strip.set_meta("no_batch", true)
		root.add_child(strip)
	if not built:
		root.free()
		return null
	HarborArt.set_cast_shadow(root, false)
	HarborArt.merge_static(root, "FittingsMesh", false)
	return root


func _fade_tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	_v.append_array([a, b, c])
	_n.append_array([Vector3.UP, Vector3.UP, Vector3.UP])
	_c.append_array([ca, cb, cc])

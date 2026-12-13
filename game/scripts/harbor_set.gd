class_name HarborSet
extends Node3D
## Static + ambient set dressing for the harbor diorama:
## plank-by-plank pier deck, pilings, quay shoreline with pines and rocks, lanterns, lighthouse,
## props (barrels, crates, rope, life ring, flag), and ambient life (buoys, gulls, jumping fish,
## rowboat). Gameplay positions match HarborDiorama / hitboxes; this is purely visual.

const DECK_Y := 0.90
const FINGER_Y := 0.80
const PIER_RECT := Rect2(-5.5, -4.3, 11.0, 8.6)        # x, z, w, d
const FINGER_RECT := Rect2(2.6, 3.3, 3.2, 4.2)

var time_of_day: TimeOfDay
var _time: float = 0.0
var _rng := RandomNumberGenerator.new()
var _bobbers: Array[Dictionary] = []     # { node, base_y, phase, amp, roll }
var _gulls: Array[Dictionary] = []       # { node, center, radius, height, speed, phase, wings }
var _flags: Array[Node3D] = []
var _beam: Node3D
var _jump_fish: Node3D
var _jump_t: float = -1.0
var _jump_from: Vector3
var _jump_to: Vector3
var _next_jump: float = 3.0
var _splash: MeshInstance3D


func build(p_time_of_day: TimeOfDay) -> void:
	time_of_day = p_time_of_day
	_rng.seed = 4242
	_build_deck()
	_build_finger_pier()
	_build_pilings()
	_build_shore()
	_build_lighthouse()
	_build_lanterns()
	_build_props()
	_build_water_life()
	_build_gulls()


func _process(delta: float) -> void:
	_time += delta
	for b in _bobbers:
		var n: Node3D = b["node"]
		if not is_instance_valid(n):
			continue
		var ph: float = b["phase"]
		n.position.y = float(b["base_y"]) + sin(_time * 1.7 + ph) * float(b["amp"])
		n.rotation.z = sin(_time * 1.3 + ph) * float(b["roll"])
		n.rotation.x = cos(_time * 1.1 + ph) * float(b["roll"]) * 0.7

	for g in _gulls:
		var node: Node3D = g["node"]
		var a := _time * float(g["speed"]) + float(g["phase"])
		var c: Vector3 = g["center"]
		var r: float = g["radius"]
		node.position = c + Vector3(cos(a) * r, float(g["height"]) + sin(a * 2.0) * 0.35, sin(a) * r)
		node.rotation.y = -a + (PI if float(g["speed"]) < 0.0 else 0.0)
		node.rotation.z = sin(a) * 0.25 * signf(float(g["speed"]))
		var flap := sin(_time * 9.0 + float(g["phase"]) * 3.0)
		var glide := 0.5 + 0.5 * sin(_time * 0.6 + float(g["phase"]))
		var wing_angle := flap * 0.55 * (1.0 - glide * 0.8)
		var wings: Array = g["wings"]
		(wings[0] as Node3D).rotation.z = wing_angle
		(wings[1] as Node3D).rotation.z = -wing_angle

	for f in _flags:
		f.rotation.y = sin(_time * 2.3 + f.position.x) * 0.25

	if _beam != null:
		_beam.rotation.y = _time * 0.9
		_beam.visible = time_of_day != null and time_of_day.is_night()

	_update_jump_fish(delta)


# ---------------------------------------------------------------- deck ----

func _build_deck() -> void:
	# Solid dark substructure so the pier reads as a thick 3D slab
	add_child(HarborArt.box("PierSubstructure", Vector3(PIER_RECT.size.x - 0.2, 0.62, PIER_RECT.size.y - 0.2),
		Vector3(0.0, DECK_Y - 0.43, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.95)))

	# Individual planks (MultiMesh with per-plank colour variation)
	var plank_w := 0.40
	var gap := 0.035
	var rows := int(floor(PIER_RECT.size.y / (plank_w + gap)))
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var scales: Array[Vector3] = []
	for r in range(rows):
		var z := PIER_RECT.position.y + (plank_w + gap) * (float(r) + 0.5) + gap * 0.5
		var x := PIER_RECT.position.x
		var stagger := 1.3 if r % 2 == 0 else 2.6
		var seg_len := stagger
		while x < PIER_RECT.end.x - 0.05:
			var len := minf(seg_len, PIER_RECT.end.x - x)
			transforms.append(Transform3D(Basis.IDENTITY, Vector3(x + len * 0.5, DECK_Y - 0.06 + _rng.randf_range(-0.012, 0.012), z)))
			scales.append(Vector3(len - gap, 0.12, plank_w))
			colors.append(_plank_color())
			x += len
			seg_len = _rng.randf_range(2.4, 3.8)
	add_child(_plank_multimesh("DeckPlanks", transforms, scales, colors))

	# Fascia boards around the deck edge
	var fascia := HarborArt.mat(HarborArt.TIMBER_DARK.lightened(0.08), 0.92)
	var w := PIER_RECT.size.x
	var d := PIER_RECT.size.y
	add_child(HarborArt.box("FasciaN", Vector3(w + 0.16, 0.34, 0.12), Vector3(0.0, DECK_Y - 0.16, PIER_RECT.position.y - 0.04), fascia))
	add_child(HarborArt.box("FasciaS", Vector3(w + 0.16, 0.34, 0.12), Vector3(0.0, DECK_Y - 0.16, PIER_RECT.end.y + 0.04), fascia))
	add_child(HarborArt.box("FasciaE", Vector3(0.12, 0.34, d + 0.16), Vector3(PIER_RECT.end.x + 0.04, DECK_Y - 0.16, 0.0), fascia))
	add_child(HarborArt.box("FasciaW", Vector3(0.12, 0.34, d + 0.16), Vector3(PIER_RECT.position.x - 0.04, DECK_Y - 0.16, 0.0), fascia))


func _build_finger_pier() -> void:
	var r := FINGER_RECT
	add_child(HarborArt.box("FingerSubstructure", Vector3(r.size.x - 0.2, 0.4, r.size.y),
		Vector3(r.get_center().x, FINGER_Y - 0.32, r.get_center().y), HarborArt.mat(HarborArt.TIMBER_DARK, 0.95)))
	var plank_w := 0.36
	var gap := 0.04
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var scales: Array[Vector3] = []
	var cols := int(floor(r.size.x / (plank_w + gap)))
	for c in range(cols):
		var x := r.position.x + (plank_w + gap) * (float(c) + 0.5) + 0.05
		transforms.append(Transform3D(Basis.IDENTITY, Vector3(x, FINGER_Y - 0.05, r.get_center().y + 0.1)))
		scales.append(Vector3(plank_w, 0.1, r.size.y + 0.2))
		colors.append(_plank_color())
	add_child(_plank_multimesh("FingerPlanks", transforms, scales, colors))
	# Railing posts + rope along both long sides
	var post_mat := HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	var rope_mat := HarborArt.mat(HarborArt.ROPE, 0.95)
	for side in [r.position.x + 0.1, r.end.x - 0.1]:
		for i in range(4):
			var z := r.position.y + 0.7 + float(i) * 1.15
			add_child(HarborArt.box("RailPost", Vector3(0.12, 0.7, 0.12), Vector3(side, FINGER_Y + 0.33, z), post_mat))
		add_child(HarborArt.box("RailRope", Vector3(0.04, 0.04, 3.45), Vector3(side, FINGER_Y + 0.6, r.position.y + 0.7 + 1.72), rope_mat))


func _plank_color() -> Color:
	var base := HarborArt.TIMBER.lerp(HarborArt.TIMBER_LIGHT, _rng.randf_range(0.0, 0.8))
	base = base.lerp(Color(0.52, 0.50, 0.46), _rng.randf_range(0.0, 0.35)) # weathered grey
	return base.darkened(_rng.randf_range(0.0, 0.12))


func _plank_multimesh(node_name: String, transforms: Array[Transform3D], scales: Array[Vector3], colors: Array[Color]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	mm.mesh = bm
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		var t := transforms[i]
		t.basis = Basis.from_scale(scales[i])
		mm.set_instance_transform(i, t)
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.92
	m.metallic_specular = 0.2
	mmi.material_override = m
	return mmi


func _build_pilings() -> void:
	var wood := HarborArt.mat(HarborArt.PILING, 0.95)
	var algae := HarborArt.mat(Color(0.20, 0.27, 0.20), 0.95)
	var points: Array[Vector3] = []
	var r := PIER_RECT
	var nx := 6
	var nz := 5
	for i in range(nx + 1):
		var x := lerpf(r.position.x, r.end.x, float(i) / float(nx))
		points.append(Vector3(x, 0.0, r.position.y))
		points.append(Vector3(x, 0.0, r.end.y))
	for j in range(1, nz):
		var z := lerpf(r.position.y, r.end.y, float(j) / float(nz))
		points.append(Vector3(r.position.x, 0.0, z))
		points.append(Vector3(r.end.x, 0.0, z))
	var f := FINGER_RECT
	for j in range(1, 4):
		var z := f.position.y + float(j) * f.size.y / 3.0
		points.append(Vector3(f.position.x, 0.0, z))
		points.append(Vector3(f.end.x, 0.0, z))
	# Batched: two MultiMesh draw calls instead of ~80 separate meshes (WebGL2 draw-call budget).
	var pile_xf: Array[Transform3D] = []
	var algae_xf: Array[Transform3D] = []
	for p in points:
		var top := DECK_Y + 0.22 if p.z <= r.end.y + 0.01 else FINGER_Y + 0.1
		var h := top + 1.6
		pile_xf.append(Transform3D(Basis.from_scale(Vector3(1.0, h, 1.0)), Vector3(p.x, top - h * 0.5, p.z)))
		algae_xf.append(Transform3D(Basis.from_scale(Vector3(1.12, 0.42, 1.12)), Vector3(p.x, 0.02, p.z)))
	add_child(_cylinder_multimesh("Pilings", pile_xf, 0.17, wood))
	add_child(_cylinder_multimesh("PilingAlgae", algae_xf, 0.17, algae))

	# Bollards with rope wraps along the boat berth edge
	var iron := HarborArt.mat(HarborArt.IRON, 0.55)
	var rope := HarborArt.mat(HarborArt.ROPE, 0.95)
	for bx in [-4.6, -1.4]:
		var b := Node3D.new()
		b.name = "Bollard"
		b.position = Vector3(bx, DECK_Y, r.end.y - 0.35)
		b.add_child(HarborArt.cylinder("Post", 0.14, 0.42, Vector3(0, 0.21, 0), iron, 10))
		b.add_child(HarborArt.cylinder("Cap", 0.2, 0.08, Vector3(0, 0.44, 0), iron, 10))
		b.add_child(HarborArt.cylinder("Wrap", 0.16, 0.12, Vector3(0, 0.25, 0), rope, 10))
		b.add_child(HarborArt.blob_shadow(0.32, 0.35))
		add_child(b)


func _cylinder_multimesh(node_name: String, xforms: Array[Transform3D], radius: float, material: Material) -> MultiMeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius * 1.06
	cm.height = 1.0
	cm.radial_segments = 8
	cm.rings = 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cm
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = material
	return mmi


# --------------------------------------------------------------- shore ----

func _build_shore() -> void:
	# Grassy headland behind the pier with a stone quay face
	var stone_tex := load("res://assets/textures/proc_stone.png") as Texture2D
	var quay := HarborArt.tex_mat(stone_tex, Color(0.78, 0.78, 0.76), Vector3(8.0, 1.0, 1.0), 0.95)
	add_child(HarborArt.box("QuayWall", Vector3(26.0, 2.6, 1.4), Vector3(0.0, -0.1, -5.0), quay))
	var grass := HarborArt.mat(Color(0.42, 0.55, 0.32), 1.0)
	add_child(HarborArt.box("Headland", Vector3(26.0, 2.4, 9.0), Vector3(0.0, -0.05, -10.0), grass))
	add_child(HarborArt.box("GrassLip", Vector3(26.0, 0.12, 0.5), Vector3(0.0, 1.2, -5.6), HarborArt.mat(Color(0.48, 0.62, 0.36), 1.0)))
	# Gangway from the pier up onto the headland + gravel footpath
	var gang := HarborArt.box("Gangway", Vector3(1.6, 0.12, 1.9), Vector3(-1.0, 1.03, -5.15), HarborArt.mat(HarborArt.TIMBER, 0.9))
	gang.rotation_degrees = Vector3(-7.0, 0.0, 0.0)
	add_child(gang)
	for gx in [-1.78, -0.22]:
		add_child(HarborArt.box("GangRail", Vector3(0.06, 0.06, 1.9), Vector3(gx, 1.62, -5.15), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))
		add_child(HarborArt.box("GangPost", Vector3(0.08, 0.6, 0.08), Vector3(gx, 1.33, -4.35), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))
		add_child(HarborArt.box("GangPost", Vector3(0.08, 0.6, 0.08), Vector3(gx, 1.43, -5.95), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))
	var gravel := HarborArt.mat(Color(0.62, 0.58, 0.50), 1.0)
	for k in range(6):
		var stone := HarborArt.box("PathStone", Vector3(0.7, 0.05, 0.55), Vector3(-1.0 + sin(float(k) * 1.3) * 0.25, 1.18, -6.6 - float(k) * 0.8), gravel)
		stone.rotation.y = float(k) * 0.4
		add_child(stone)

	var pine_spots := [
		Vector3(-9.0, 1.15, -7.4), Vector3(-7.2, 1.15, -8.8), Vector3(-10.6, 1.15, -9.6), Vector3(-5.5, 1.15, -10.4),
		Vector3(6.4, 1.15, -7.6), Vector3(8.6, 1.15, -8.4), Vector3(10.4, 1.15, -7.0), Vector3(4.2, 1.15, -10.2),
		Vector3(11.8, 1.15, -10.0), Vector3(-12.0, 1.15, -7.2), Vector3(1.8, 1.15, -11.6), Vector3(-2.8, 1.15, -12.0),
	]
	for i in range(pine_spots.size()):
		var kind := "tree_pineDefaultA" if i % 3 != 1 else "tree_pineRoundA"
		var tree := HarborArt.model("nature-kit", kind, _rng.randf_range(2.6, 3.6))
		tree.position = pine_spots[i]
		tree.rotation.y = _rng.randf_range(0.0, TAU)
		add_child(tree)
	for i in range(14):
		var bush := HarborArt.model("nature-kit", "plant_bush" if i % 2 == 0 else "grass_large", _rng.randf_range(1.6, 2.6))
		bush.position = Vector3(_rng.randf_range(-12.0, 12.0), 1.15, _rng.randf_range(-12.0, -6.2))
		if absf(bush.position.x + 1.0) < 1.4:
			bush.position.x += 3.0
		add_child(bush)
	# Rocks tumbling into the water at both ends of the quay
	for spec in [[-9.4, -4.1, "rock_largeA", 2.4], [-11.2, -3.6, "rock_largeB", 2.0], [-7.8, -3.9, "rock_smallA", 2.4],
			[8.4, -4.0, "rock_largeB", 2.6], [10.2, -3.4, "rock_largeA", 2.2], [7.2, -4.2, "rock_smallC", 3.0],
			[12.0, -4.4, "stone_tallA", 1.2]]:
		var rock := HarborArt.model("nature-kit", spec[2], spec[3])
		rock.position = Vector3(spec[0], -0.05, spec[1])
		rock.rotation.y = _rng.randf_range(0.0, TAU)
		add_child(rock)
	var logs := HarborArt.model("nature-kit", "log_stack", 2.4)
	logs.position = Vector3(-4.0, 1.15, -6.6)
	add_child(logs)


func _build_lighthouse() -> void:
	var lh := Node3D.new()
	lh.name = "Lighthouse"
	lh.position = Vector3(-10.6, 0.0, -2.2)
	add_child(lh)
	var rock := HarborArt.model("nature-kit", "rock_largeB", 4.2)
	rock.position = Vector3(0.0, -0.3, 0.0)
	lh.add_child(rock)
	var white := HarborArt.mat(HarborArt.CREAM, 0.85)
	var red := HarborArt.mat(HarborArt.SHED_RED, 0.85)
	var y := 1.2
	for i in range(4):
		var seg := HarborArt.cylinder("Band%d" % i, 0.78 - float(i) * 0.08, 1.0, Vector3(0.0, y + 0.5, 0.0), red if i % 2 == 0 else white, 14)
		lh.add_child(seg)
		y += 1.0
	lh.add_child(HarborArt.cylinder("Gallery", 0.72, 0.12, Vector3(0.0, y + 0.06, 0.0), HarborArt.mat(HarborArt.IRON, 0.6), 14))
	var glass := HarborArt.mat(Color(1.0, 0.92, 0.7), 0.3, HarborArt.LANTERN)
	var lamp := HarborArt.cylinder("LampRoom", 0.42, 0.6, Vector3(0.0, y + 0.42, 0.0), glass, 12)
	lh.add_child(lamp)
	var cap := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.6
	cone.height = 0.55
	cone.radial_segments = 12
	cap.mesh = cone
	cap.position = Vector3(0.0, y + 1.0, 0.0)
	cap.material_override = red
	lh.add_child(cap)
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, y + 0.42, 0.0)
	light.light_color = HarborArt.LANTERN
	light.omni_range = 9.0
	lh.add_child(light)
	if time_of_day != null:
		time_of_day.register_lantern(light, 2.2, glass)
	# Rotating beam (unshaded additive wedge)
	_beam = Node3D.new()
	_beam.position = Vector3(0.0, y + 0.42, 0.0)
	lh.add_child(_beam)
	var beam_mesh := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.15
	bm.bottom_radius = 1.6
	bm.height = 14.0
	bm.radial_segments = 10
	beam_mesh.mesh = bm
	beam_mesh.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	beam_mesh.position = Vector3(-7.0, 0.0, 0.0)
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.albedo_color = Color(1.0, 0.85, 0.55, 0.10)
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mesh.material_override = beam_mat
	beam_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.add_child(beam_mesh)
	_beam.visible = false


# ------------------------------------------------------------ lanterns ----

func _build_lanterns() -> void:
	for p in [Vector3(4.6, DECK_Y, 2.6), Vector3(-5.1, DECK_Y, 4.0), Vector3(0.9, DECK_Y, 4.0), Vector3(5.6, FINGER_Y, 7.2)]:
		_add_lantern_post(p)


func _add_lantern_post(base: Vector3) -> void:
	var post := Node3D.new()
	post.name = "LanternPost"
	post.position = base
	add_child(post)
	var iron := HarborArt.mat(HarborArt.IRON, 0.5)
	post.add_child(HarborArt.cylinder("Pole", 0.06, 2.4, Vector3(0, 1.2, 0), iron, 8))
	post.add_child(HarborArt.cylinder("Foot", 0.14, 0.18, Vector3(0, 0.09, 0), iron, 8))
	post.add_child(HarborArt.box("Arm", Vector3(0.5, 0.05, 0.05), Vector3(0.22, 2.32, 0), iron))
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(1.0, 0.9, 0.66)
	glass.emission_enabled = true
	glass.emission = HarborArt.LANTERN
	glass.emission_energy_multiplier = 0.3
	glass.roughness = 0.3
	var lamp := Node3D.new()
	lamp.position = Vector3(0.44, 2.08, 0)
	post.add_child(lamp)
	lamp.add_child(HarborArt.box("Glass", Vector3(0.24, 0.3, 0.24), Vector3.ZERO, glass))
	lamp.add_child(HarborArt.box("Cap", Vector3(0.32, 0.06, 0.32), Vector3(0, 0.18, 0), iron))
	lamp.add_child(HarborArt.box("Base", Vector3(0.28, 0.05, 0.28), Vector3(0, -0.17, 0), iron))
	post.add_child(HarborArt.blob_shadow(0.3, 0.3))
	var light := OmniLight3D.new()
	light.name = "LanternLight"
	light.light_color = HarborArt.LANTERN
	light.omni_range = 5.5
	light.omni_attenuation = 1.4
	light.position = Vector3(0.44, 1.9, 0)
	post.add_child(light)
	if time_of_day != null:
		time_of_day.register_lantern(light, 1.6, glass)


# --------------------------------------------------------------- props ----

func _build_props() -> void:
	# Barrels & crates clustered near the berth and the cold store
	var props := [
		["pirate-kit", "barrel", 0.42, Vector3(-5.0, DECK_Y, 3.4), 0.3],
		["pirate-kit", "barrel", 0.42, Vector3(-4.5, DECK_Y, 3.6), 1.4],
		["pirate-kit", "crate", 0.46, Vector3(0.2, DECK_Y, 3.6), 0.2],
		["pirate-kit", "crate-bottles", 0.42, Vector3(0.75, DECK_Y, 3.1), 1.2],
		["pirate-kit", "crate", 0.42, Vector3(0.2, DECK_Y + 0.35, 3.6), 0.5],
		["survival-kit", "bucket", 1.6, Vector3(3.6, FINGER_Y, 4.0), 0.0],
		["survival-kit", "barrel", 1.7, Vector3(5.2, DECK_Y, -0.9), 0.4],
		["survival-kit", "box-large", 1.7, Vector3(-0.9, DECK_Y, 3.7), 1.57],
		["watercraft-kit", "cargo-pile-a", 0.55, Vector3(-2.2, DECK_Y, -3.7), 0.0],
	]
	for p in props:
		var m := HarborArt.model(p[0], p[1], p[2])
		m.position = p[3]
		m.rotation.y = p[4]
		add_child(m)
		# Only props standing on the deck get a contact shadow. Build it only
		# then: an unparented node is never freed and leaks at exit (#10).
		if p[3].y <= DECK_Y + 0.01:
			var shadow := HarborArt.blob_shadow(0.45, 0.32)
			shadow.position = Vector3(p[3].x, p[3].y + 0.01, p[3].z)
			add_child(shadow)

	# Coiled rope and life ring
	var rope := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.16
	tm.outer_radius = 0.34
	tm.rings = 16
	tm.ring_segments = 8
	rope.mesh = tm
	rope.position = Vector3(-3.6, DECK_Y + 0.07, 3.8)
	rope.scale = Vector3(1.0, 0.7, 1.0)
	rope.material_override = HarborArt.mat(HarborArt.ROPE, 0.95)
	add_child(rope)

	var ring_post := Node3D.new()
	ring_post.position = Vector3(2.75, FINGER_Y, 6.6)
	add_child(ring_post)
	ring_post.add_child(HarborArt.box("RingBoard", Vector3(0.08, 1.2, 0.7), Vector3(0, 0.6, 0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))
	var ring := MeshInstance3D.new()
	var rtm := TorusMesh.new()
	rtm.inner_radius = 0.2
	rtm.outer_radius = 0.32
	rtm.rings = 18
	rtm.ring_segments = 8
	ring.mesh = rtm
	ring.rotation_degrees = Vector3(0, 0, 90)
	ring.position = Vector3(-0.08, 0.82, 0)
	ring.material_override = HarborArt.mat(Color(0.92, 0.30, 0.20), 0.7)
	ring_post.add_child(ring)

	# Flag pole with pennant at the pier corner
	var pole := Node3D.new()
	pole.position = Vector3(5.1, DECK_Y, -3.9)
	add_child(pole)
	pole.add_child(HarborArt.cylinder("FlagPole", 0.05, 4.2, Vector3(0, 2.1, 0), HarborArt.mat(HarborArt.CREAM, 0.6), 8))
	var flag := Node3D.new()
	flag.position = Vector3(0, 3.7, 0)
	pole.add_child(flag)
	var cloth := HarborArt.box("Pennant", Vector3(1.0, 0.5, 0.03), Vector3(0.5, 0, 0), HarborArt.mat(HarborArt.SHED_RED, 0.8))
	flag.add_child(cloth)
	flag.add_child(HarborArt.box("PennantStripe", Vector3(1.0, 0.12, 0.035), Vector3(0.5, 0, 0), HarborArt.mat(HarborArt.CREAM, 0.8)))
	_flags.append(flag)


# ---------------------------------------------------------- water life ----

func _build_water_life() -> void:
	for spec in [[Vector3(-8.0, 0.0, 9.0), "buoy-flag", 0.55], [Vector3(8.5, 0.0, 9.5), "buoy", 0.55],
			[Vector3(-11.0, 0.0, 2.0), "buoy", 0.5], [Vector3(2.0, 0.0, 12.0), "buoy-flag", 0.5]]:
		var b := HarborArt.model("watercraft-kit", spec[1], spec[2])
		b.position = spec[0]
		add_child(b)
		_bobbers.append({"node": b, "base_y": -0.05, "phase": _rng.randf_range(0.0, TAU), "amp": 0.07, "roll": 0.08})

	# Moored rowboat beside the finger pier
	var row := HarborArt.model("watercraft-kit", "boat-row-small", 0.62)
	row.position = Vector3(6.8, 0.0, 5.6)
	row.rotation.y = 0.2
	add_child(row)
	_bobbers.append({"node": row, "base_y": 0.0, "phase": 1.3, "amp": 0.05, "roll": 0.05})

	# Lily-like kelp floats near the rocks
	for p in [Vector3(-8.6, 0.06, -2.6), Vector3(9.4, 0.06, -2.4), Vector3(-10.4, 0.06, -1.6)]:
		var lily := HarborArt.model("nature-kit", "lily_large", 2.2)
		lily.position = p
		add_child(lily)

	# Jumping fish + splash ring
	_jump_fish = HarborArt.model("food-kit", "fish", 1.4)
	_jump_fish.visible = false
	add_child(_jump_fish)
	_splash = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.5
	tm.rings = 20
	tm.ring_segments = 4
	_splash.mesh = tm
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.95, 0.99, 1.0, 0.8)
	_splash.material_override = sm
	_splash.visible = false
	add_child(_splash)


func _update_jump_fish(delta: float) -> void:
	if _jump_fish == null:
		return
	if _jump_t < 0.0:
		_next_jump -= delta
		if _next_jump <= 0.0:
			var angle := _rng.randf_range(0.0, TAU)
			var dist := _rng.randf_range(9.0, 14.0)
			_jump_from = Vector3(cos(angle) * dist, 0.0, sin(angle) * dist + 3.0)
			if _jump_from.z < -4.0:
				_jump_from.z = 8.0
			var dir := Vector3(-sin(angle), 0.0, cos(angle))
			_jump_to = _jump_from + dir * 1.8
			_jump_t = 0.0
			_jump_fish.visible = true
			_spawn_splash(_jump_from)
		return
	_jump_t += delta / 0.9
	if _jump_t >= 1.0:
		_jump_t = -1.0
		_jump_fish.visible = false
		_next_jump = _rng.randf_range(4.0, 9.0)
		_spawn_splash(_jump_to)
		return
	var p := _jump_from.lerp(_jump_to, _jump_t)
	p.y = sin(_jump_t * PI) * 1.2 - 0.1
	_jump_fish.position = p
	var flat_dir := (_jump_to - _jump_from).normalized()
	_jump_fish.look_at(p + flat_dir + Vector3(0.0, cos(_jump_t * PI) * 1.2, 0.0), Vector3.UP)
	_jump_fish.rotate_object_local(Vector3.RIGHT, -PI * 0.5)


func _spawn_splash(pos: Vector3) -> void:
	if _splash == null:
		return
	_splash.visible = true
	_splash.position = pos + Vector3(0.0, 0.08, 0.0)
	_splash.scale = Vector3.ONE * 0.3
	var mat := _splash.material_override as StandardMaterial3D
	mat.albedo_color.a = 0.85
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_splash, "scale", Vector3(2.2, 1.0, 2.2), 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.8)


# --------------------------------------------------------------- gulls ----

func _build_gulls() -> void:
	var white := HarborArt.mat(Color(0.96, 0.96, 0.94), 0.8)
	var grey := HarborArt.mat(Color(0.62, 0.66, 0.70), 0.8)
	var beak := HarborArt.mat(Color(0.98, 0.72, 0.2), 0.7)
	for i in range(4):
		var g := Node3D.new()
		g.name = "Gull%d" % i
		add_child(g)
		g.add_child(HarborArt.box("Body", Vector3(0.16, 0.14, 0.46), Vector3.ZERO, white))
		g.add_child(HarborArt.box("Beak", Vector3(0.05, 0.05, 0.1), Vector3(0, 0.02, -0.27), beak))
		var wings: Array = []
		for side in [-1.0, 1.0]:
			var pivot := Node3D.new()
			pivot.position = Vector3(0.07 * side, 0.03, 0.0)
			g.add_child(pivot)
			pivot.add_child(HarborArt.box("Wing", Vector3(0.62, 0.03, 0.22), Vector3(0.31 * side, 0, 0.02), white))
			pivot.add_child(HarborArt.box("WingTip", Vector3(0.18, 0.035, 0.16), Vector3(0.56 * side, 0, 0.04), grey))
			wings.append(pivot)
		_gulls.append({
			"node": g,
			"center": Vector3(_rng.randf_range(-4.0, 6.0), 0.0, _rng.randf_range(-1.0, 6.0)),
			"radius": _rng.randf_range(4.0, 8.0),
			"height": _rng.randf_range(5.0, 7.5),
			"speed": _rng.randf_range(0.25, 0.42) * (1.0 if i % 2 == 0 else -1.0),
			"phase": _rng.randf_range(0.0, TAU),
			"wings": wings,
		})

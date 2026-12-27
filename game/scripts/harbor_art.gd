class_name HarborArt
extends RefCounted
## Shared art-direction helpers for the "cozy Nordic harbor, soft clay toy" look:
## palette, matte materials, CC0 Kenney model loading, blob shadows, and juice tweens.
## Everything here is WebGL2 / gl_compatibility safe.

const MODEL_DIR := "res://assets/models/"

# --- Palette: weathered timber, red/ochre sheds, slate-teal water, warm lantern glow ---
const TIMBER := Color(0.55, 0.40, 0.28)
const TIMBER_LIGHT := Color(0.70, 0.54, 0.38)
const TIMBER_DARK := Color(0.30, 0.21, 0.15)
const PILING := Color(0.26, 0.19, 0.14)
const SHED_RED := Color(0.66, 0.20, 0.16)
const SHED_OCHRE := Color(0.83, 0.62, 0.27)
const SHED_SLATE := Color(0.29, 0.42, 0.48)
const CREAM := Color(0.93, 0.89, 0.80)
const ROOF_DARK := Color(0.22, 0.25, 0.28)
const STONE := Color(0.58, 0.58, 0.56)
const IRON := Color(0.17, 0.19, 0.21)
const ROPE := Color(0.78, 0.68, 0.48)
const LANTERN := Color(1.0, 0.78, 0.42)
const FROST := Color(0.62, 0.86, 1.0)
const EMBER := Color(1.0, 0.52, 0.22)

static var _model_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}
static var _blob_tex: Texture2D
static var _water_noise_tex: Texture2D


## Drops the cached models, materials and textures. App.quit() calls this so
## no GPU resource outlives the RenderingServer (#10).
static func clear_caches() -> void:
	_model_cache = {}
	_mat_cache = {}
	_blob_tex = null
	_water_noise_tex = null


## Seamless 128x128 RGBA8 noise texture for harbor_water.gdshader (replaces ~21
## per-pixel procedural sin-hash noise evaluations with bilinear texture fetches):
## R, G = decorrelated smooth value noise; B, A = pre-baked 3-octave FBM.
static func water_noise_texture() -> Texture2D:
	if _water_noise_tex != null:
		return _water_noise_tex
	const SIZE := 128
	var n_r := FastNoiseLite.new()
	n_r.noise_type = FastNoiseLite.TYPE_VALUE
	n_r.fractal_type = FastNoiseLite.FRACTAL_NONE
	n_r.frequency = 0.0625
	n_r.seed = 1337
	var img_r := n_r.get_seamless_image(SIZE, SIZE, false, false, 0.25)

	var n_g := FastNoiseLite.new()
	n_g.noise_type = FastNoiseLite.TYPE_VALUE
	n_g.fractal_type = FastNoiseLite.FRACTAL_NONE
	n_g.frequency = 0.0625
	n_g.seed = 4219
	var img_g := n_g.get_seamless_image(SIZE, SIZE, false, false, 0.25)

	var n_b := FastNoiseLite.new()
	n_b.noise_type = FastNoiseLite.TYPE_VALUE
	n_b.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_b.fractal_octaves = 3
	n_b.fractal_gain = 0.48
	n_b.fractal_lacunarity = 2.0
	n_b.frequency = 0.0625
	n_b.seed = 7919
	var img_b := n_b.get_seamless_image(SIZE, SIZE, false, false, 0.25)

	var n_a := FastNoiseLite.new()
	n_a.noise_type = FastNoiseLite.TYPE_VALUE
	n_a.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_a.fractal_octaves = 3
	n_a.fractal_gain = 0.48
	n_a.fractal_lacunarity = 2.0
	n_a.frequency = 0.0625
	n_a.seed = 9871
	var img_a := n_a.get_seamless_image(SIZE, SIZE, false, false, 0.25)

	var br := img_r.get_data()
	var bg := img_g.get_data()
	var bb := img_b.get_data()
	var ba := img_a.get_data()
	var pixels := SIZE * SIZE
	var out := PackedByteArray()
	out.resize(pixels * 4)
	for i in range(pixels):
		var o := i * 4
		out[o] = br[i]
		out[o + 1] = bg[i]
		out[o + 2] = bb[i]
		out[o + 3] = ba[i]
	var combined := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, out)
	_water_noise_tex = ImageTexture.create_from_image(combined)
	return _water_noise_tex


## Matte clay-like material (cached by colour + roughness).
static func mat(color: Color, roughness: float = 0.9, emission: Color = Color.BLACK) -> StandardMaterial3D:
	var key := "%s|%.2f|%s" % [color.to_html(), roughness, emission.to_html()]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic_specular = 0.25
	if emission != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 1.0
	_mat_cache[key] = m
	return m


static func tex_mat(tex: Texture2D, tint: Color, uv_scale: Vector3, roughness: float = 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = roughness
	m.metallic_specular = 0.2
	if tex != null:
		m.albedo_texture = tex
		m.uv1_scale = uv_scale
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func box(node_name: String, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = material
	return mi


static func cylinder(node_name: String, radius: float, height: float, pos: Vector3, material: Material, sides: int = 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius * 1.06
	cm.height = height
	cm.radial_segments = sides
	cm.rings = 1
	mi.mesh = cm
	mi.position = pos
	mi.material_override = material
	return mi


## Gabled roof prism (ridge along X) as a single mesh.
static func gable_roof(node_name: String, width: float, depth: float, rise: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var pm := PrismMesh.new()
	pm.size = Vector3(depth, rise, width)
	mi.mesh = pm
	mi.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	mi.position = pos
	mi.material_override = material
	return mi


## Instantiate a CC0 Kenney model (kit/name without extension), scaled uniformly.
static func model(kit: String, model_name: String, scale: float = 1.0) -> Node3D:
	var path := "%s%s/%s.glb" % [MODEL_DIR, kit, model_name]
	var ps: PackedScene = _model_cache.get(path, null)
	if ps == null:
		if not ResourceLoader.exists(path):
			push_warning("HarborArt: missing model %s" % path)
			return Node3D.new()
		ps = load(path)
		_model_cache[path] = ps
	var inst := ps.instantiate() as Node3D
	inst.scale = Vector3.ONE * scale
	inst.set_meta("no_batch", true) # imported models keep their own meshes/materials
	return inst


## Turns shadows on/off for every GeometryInstance3D in a subtree.
static func set_cast_shadow(root: Node, enabled: bool) -> void:
	if root == null:
		return
	if root is GeometryInstance3D:
		(root as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in root.get_children():
		set_cast_shadow(child, enabled)


## Shared matte vertex-colour material for batched static meshes (new instance per mesh).
static func batch_material(roughness: float = 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = roughness
	m.metallic_specular = 0.25
	return m


## Albedo colour when the mesh can be flattened into a vertex-colour batch;
## alpha 0 is the not-batchable sentinel (valid albedo is always opaque).
static func _batchable_color(mi: MeshInstance3D) -> Color:
	if mi.mesh == null or not (mi.mesh is PrimitiveMesh):
		return Color(0, 0, 0, 0)
	var mat: Material = mi.material_override
	if mat == null and mi.mesh.get_surface_count() > 0:
		mat = mi.mesh.surface_get_material(0)
	if not (mat is StandardMaterial3D):
		return Color(0, 0, 0, 0)
	var s := mat as StandardMaterial3D
	if s.albedo_texture != null or s.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return Color(0, 0, 0, 0)
	if s.emission_enabled or s.vertex_color_use_as_albedo:
		return Color(0, 0, 0, 0)
	if s.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL or s.blend_mode != BaseMaterial3D.BLEND_MODE_MIX:
		return Color(0, 0, 0, 0)
	if s.cull_mode != BaseMaterial3D.CULL_BACK or s.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
		return Color(0, 0, 0, 0)
	if s.albedo_color.a < 0.999:
		return Color(0, 0, 0, 0)
	# Raw sRGB matches StandardMaterial3D.albedo_color in this Compatibility setup.
	return s.albedo_color


static func _append_primitive(mesh: PrimitiveMesh, xf: Transform3D, color: Color,
		verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray) -> void:
	var arrays := mesh.get_mesh_arrays()
	var sv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var sn: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var nb := xf.basis.inverse().transposed()
	var indices := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		indices = arrays[Mesh.ARRAY_INDEX]
	if indices.size() > 0:
		for idx in indices:
			var i: int = idx
			verts.append(xf * sv[i])
			normals.append((nb * sn[i]).normalized())
			colors.append(color)
	else:
		for i in range(sv.size()):
			verts.append(xf * sv[i])
			normals.append((nb * sn[i]).normalized())
			colors.append(color)


static func _collect_batch(node: Node, xf: Transform3D,
		verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		consumed: Array[MeshInstance3D]) -> void:
	for child in node.get_children():
		if child.has_meta("no_batch"):
			continue
		if not (child is Node3D):
			continue
		var c3 := child as Node3D
		if not c3.visible:
			continue
		if child is MultiMeshInstance3D:
			continue
		var cx := xf * c3.transform
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.get_child_count() == 0:
				var col := _batchable_color(mi)
				if col.a > 0.0:
					_append_primitive(mi.mesh as PrimitiveMesh, cx, col, verts, normals, colors)
					consumed.append(mi)
					continue
		_collect_batch(child, cx, verts, normals, colors, consumed)


## Merges solid matte primitive MeshInstance3D descendants of `parent` into one
## vertex-coloured ArrayMesh (one draw call). Textured, emissive, transparent, unshaded
## meshes, MultiMeshes and anything marked meta "no_batch" (models) stay untouched.
## Hidden nodes are skipped. Returns the new MeshInstance3D or null if nothing merged.
static func merge_static(parent: Node3D, merged_name: String = "MergedMesh", cast_shadow: bool = false) -> MeshInstance3D:
	if parent == null:
		return null
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var consumed: Array[MeshInstance3D] = []
	_collect_batch(parent, Transform3D.IDENTITY, verts, normals, colors, consumed)
	if verts.is_empty():
		return null
	for mi in consumed:
		var p := mi.get_parent()
		if p != null:
			p.remove_child(mi)
		mi.queue_free()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var merged := MeshInstance3D.new()
	merged.name = merged_name
	merged.mesh = mesh
	merged.material_override = batch_material()
	merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(merged)
	return merged


## Soft radial "contact" shadow quad (no Decals in gl_compatibility).
static func _ensure_blob_tex() -> Texture2D:
	if _blob_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 1))
		g.set_color(1, Color(0, 0, 0, 0))
		g.add_point(0.55, Color(0, 0, 0, 0.55))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 64
		gt.height = 64
		_blob_tex = gt
	return _blob_tex


static func blob_shadow(radius: float, strength: float = 0.42) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "BlobShadow"
	var qm := PlaneMesh.new()
	qm.size = Vector2(radius * 2.0, radius * 2.0)
	mi.mesh = qm
	mi.position = Vector3(0.0, 0.015, 0.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = _ensure_blob_tex()
	m.albedo_color = Color(0.05, 0.08, 0.12, strength)
	m.no_depth_test = false
	m.render_priority = -1
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Batches static contact shadows into a single MultiMesh draw call.
## Each entry is { "pos": Vector3, "radius": float, "strength": float }.
static func blob_shadow_multimesh(node_name: String, entries: Array[Dictionary]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var qm := PlaneMesh.new()
	qm.size = Vector2.ONE
	mm.mesh = qm
	mm.instance_count = entries.size()
	for i in range(entries.size()):
		var entry: Dictionary = entries[i]
		var diam := float(entry.get("radius", 0.4)) * 2.0
		var pos: Vector3 = entry.get("pos", Vector3.ZERO) as Vector3
		var strength := float(entry.get("strength", 0.35))
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(diam, 1.0, diam)), pos))
		mm.set_instance_color(i, Color(0.05, 0.08, 0.12, strength))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _ensure_blob_tex()
	m.no_depth_test = false
	m.render_priority = -1
	mmi.material_override = m
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


## Squash-and-stretch pop when something appears.
static func pop_in(node: Node3D, delay: float = 0.0) -> void:
	if node == null or not node.is_inside_tree():
		return
	var base := _reset_scale_tween(node)
	node.scale = Vector3(base.x * 1.25, base.y * 0.2, base.z * 1.25)
	var tw := node.create_tween()
	node.set_meta("_art_scale_tw", tw)
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(node, "scale", Vector3(base.x * 0.86, base.y * 1.18, base.z * 0.86), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", base, 0.34).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Small bounce on an existing node (feedback for clicks / sales).
static func bounce(node: Node3D, amount: float = 0.12) -> void:
	if node == null or not node.is_inside_tree():
		return
	var base := _reset_scale_tween(node)
	var tw := node.create_tween()
	node.set_meta("_art_scale_tw", tw)
	tw.tween_property(node, "scale", Vector3(base.x * (1.0 + amount), base.y * (1.0 - amount), base.z * (1.0 + amount)), 0.08)
	tw.tween_property(node, "scale", base, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


static func _reset_scale_tween(node: Node3D) -> Vector3:
	if node.has_meta("_art_scale_tw"):
		var prev := node.get_meta("_art_scale_tw") as Tween
		if prev != null and prev.is_valid():
			prev.kill()
	if node.has_meta("_art_base_scale"):
		var base := node.get_meta("_art_base_scale") as Vector3
		node.scale = base
		return base
	node.set_meta("_art_base_scale", node.scale)
	return node.scale


## Every floating label is in this group, so photo mode can put them all away.
const WORLD_LABELS := &"world_labels"


## Billboard world label used for floating popups / badges.
static func world_label(text: String, font_size: int, color: Color, outline: Color = Color(0.08, 0.12, 0.16)) -> Label3D:
	var l := Label3D.new()
	l.add_to_group(WORLD_LABELS)
	l.text = text
	l.font_size = font_size
	l.pixel_size = 0.006
	l.outline_size = maxi(4, font_size / 4)
	l.outline_modulate = outline
	l.modulate = color
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.render_priority = 10
	l.outline_render_priority = 9
	var f := load("res://ui/fonts/Nunito-800.ttf") as Font
	if f != null:
		l.font = f
	return l


## Rising "+$120" popup that floats up and fades.
static func popup(parent: Node3D, world_pos: Vector3, text: String, color: Color) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var l := world_label(text, 56, color)
	parent.add_child(l)
	l.global_position = world_pos
	l.scale = Vector3.ONE * 0.3
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "global_position", world_pos + Vector3(0.0, 1.6, 0.0), 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(1.1)
	tw.tween_property(l, "outline_modulate:a", 0.0, 0.5).set_delay(1.1)
	tw.chain().tween_callback(l.queue_free)


## Plays a named animation on the first AnimationPlayer inside a Kenney model, looping.
static func play_anim(model_root: Node, anim: String, speed: float = 1.0, blend: float = 0.2) -> void:
	var ap := find_anim_player(model_root)
	if ap == null or not ap.has_animation(anim):
		return
	var a := ap.get_animation(anim)
	if anim in ["idle", "walk", "sprint", "holding-both", "holding-right", "sit", "drive"]:
		a.loop_mode = Animation.LOOP_LINEAR
	if ap.current_animation != anim:
		ap.play(anim, blend, speed)
	else:
		ap.speed_scale = speed


static func find_anim_player(model_root: Node) -> AnimationPlayer:
	if model_root == null:
		return null
	var found := model_root.find_children("*", "AnimationPlayer", true, false)
	return found[0] as AnimationPlayer if not found.is_empty() else null

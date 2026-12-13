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


## Drops the cached models, materials and textures. App.quit() calls this so
## no GPU resource outlives the RenderingServer (#10).
static func clear_caches() -> void:
	_model_cache = {}
	_mat_cache = {}
	_blob_tex = null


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
	return inst


## Soft radial "contact" shadow quad (no Decals in gl_compatibility).
static func blob_shadow(radius: float, strength: float = 0.42) -> MeshInstance3D:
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
	var mi := MeshInstance3D.new()
	mi.name = "BlobShadow"
	var qm := PlaneMesh.new()
	qm.size = Vector2(radius * 2.0, radius * 2.0)
	mi.mesh = qm
	mi.position = Vector3(0.0, 0.015, 0.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = _blob_tex
	m.albedo_color = Color(0.05, 0.08, 0.12, strength)
	m.no_depth_test = false
	m.render_priority = -1
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Squash-and-stretch pop when something appears.
static func pop_in(node: Node3D, delay: float = 0.0) -> void:
	if node == null or not node.is_inside_tree():
		return
	var base := node.scale
	node.scale = Vector3(base.x * 1.25, base.y * 0.2, base.z * 1.25)
	var tw := node.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(node, "scale", Vector3(base.x * 0.86, base.y * 1.18, base.z * 0.86), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", base, 0.34).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Small bounce on an existing node (feedback for clicks / sales).
static func bounce(node: Node3D, amount: float = 0.12) -> void:
	if node == null or not node.is_inside_tree():
		return
	var base := node.scale
	var tw := node.create_tween()
	tw.tween_property(node, "scale", Vector3(base.x * (1.0 + amount), base.y * (1.0 - amount), base.z * (1.0 + amount)), 0.08)
	tw.tween_property(node, "scale", base, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Billboard world label used for floating popups / badges.
static func world_label(text: String, font_size: int, color: Color, outline: Color = Color(0.08, 0.12, 0.16)) -> Label3D:
	var l := Label3D.new()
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

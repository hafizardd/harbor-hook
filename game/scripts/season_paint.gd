class_name SeasonPaint
extends RefCounted
## Lets static scenery follow the season (#116). paint() swaps the matte
## StandardMaterial3D of each mesh under a node for shaders/season_land.gdshader
## with the same look; show_season() moves the four global shader values. Works
## on Skarra and both branches, and adds no draw calls.

const SHADER := "res://shaders/season_land.gdshader"
## Meshes that must keep their own material: they move, or never lie in the snow.
const SKIP: Array[String] = ["Gull", "Bird", "JumpFish", "Villager"]
## season -> [leaves, snow, fresh, bare]
const LOOKS := {
	"spring": [0.0, 0.0, 1.0, 0.0],
	"summer": [0.0, 0.0, -1.0, 0.0],
	"autumn": [1.0, 0.0, 0.0, 0.0],
	"winter": [0.0, 1.0, 0.0, 1.0],
}
## Node name -> (how far greens turn, how much snow lies, how much blossoms in spring). Children inherit it;
## everything else is (0, 1, 0): painted wood keeps its green in autumn.
const RULES := {
	"IslandSet": Vector3(1.0, 1.0, 0.0), "DistantIslands": Vector3(1.0, 1.0, 0.0), "GroundBackdrop": Vector3(1.0, 1.0, 0.0),
	"HillLife": Vector3(0.2, 1.0, 0.0), "Birches": Vector3(1.0, 0.6, 1.0),
	"PineCanopies": Vector3(0.2, 1.0, 0.0), "Pines": Vector3(0.2, 1.0, 0.0),
	"Wildflowers": Vector3(1.0, 0.3, 0.0), "GrassTufts": Vector3(1.0, 0.55, 0.0), "Tufts": Vector3(1.0, 0.55, 0.0),
	"DeckPlanks": Vector3(0.0, 0.55, 0.0), "FingerPlanks": Vector3(0.0, 0.55, 0.0), "Planks": Vector3(0.0, 0.55, 0.0),
	"FerryDeck": Vector3(0.0, 0.55, 0.0), "EdgeBoardwalk": Vector3(0.0, 0.55, 0.0), "JettyPlanks": Vector3(0.0, 0.55, 0.0),
	# Saltbridge, then Kestrel Rock
	"Mainland": Vector3(1.0, 1.0, 0.0), "Broadleaf": Vector3(1.0, 0.6, 1.0), "Bushes": Vector3(1.0, 0.8, 0.0),
	"Crags": Vector3(1.0, 1.0, 0.0), "Structures": Vector3(1.0, 1.0, 0.0), "Dressing": Vector3(1.0, 1.0, 0.0),
}
const PARAMS: Array[StringName] = [&"season_leaves", &"season_snow", &"season_fresh", &"season_bare"]

## Two shaders at most: the file, and a copy that draws both sides of a leaf.
static var _shaders: Dictionary = {}


static func clear_caches() -> void:
	_shaders = {}


static func show_season(season: String) -> void:
	var look: Array = LOOKS.get(season, LOOKS["summer"])
	for i in PARAMS.size():
		RenderingServer.global_shader_parameter_set(PARAMS[i], float(look[i]))


## Returns how many meshes now follow the season.
static func paint(root: Node) -> int:
	var done: Dictionary = {}
	return _paint(root, Vector3(0.0, 1.0, 0.0), done)


static func _paint(node: Node, rule: Vector3, done: Dictionary) -> int:
	var count := 0
	for part in SKIP:
		if str(node.name).contains(part):
			return 0
	if RULES.has(str(node.name)):
		rule = RULES[str(node.name)]
	var geometry := node as GeometryInstance3D
	if geometry != null and geometry.material_override is StandardMaterial3D:
		var twin := _twin(geometry.material_override as StandardMaterial3D, rule, done)
		if twin != null:
			geometry.material_override = twin
			count += 1
	for child in node.get_children():
		count += _paint(child, rule, done)
	return count


static func _twin(from: StandardMaterial3D, rule: Vector3, done: Dictionary) -> ShaderMaterial:
	if from.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or from.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL \
			or from.blend_mode != BaseMaterial3D.BLEND_MODE_MIX or from.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED \
			or (from.emission_enabled and from.emission_texture == null):
		return null
	var key := "%d|%s" % [from.get_instance_id(), rule]
	if done.has(key):
		return done[key]
	var m := ShaderMaterial.new()
	m.shader = _shader(from.cull_mode == BaseMaterial3D.CULL_DISABLED)
	m.set_shader_parameter("albedo", from.albedo_color)
	m.set_shader_parameter("use_vertex_color", from.vertex_color_use_as_albedo)
	if from.albedo_texture != null:
		m.set_shader_parameter("albedo_tex", from.albedo_texture)
	m.set_shader_parameter("uv_scale", from.uv1_scale)
	m.set_shader_parameter("rough", from.roughness)
	m.set_shader_parameter("spec", from.metallic_specular)
	m.set_shader_parameter("plants", rule.x)
	m.set_shader_parameter("snow", rule.y)
	m.set_shader_parameter("blossom", rule.z)
	if from.emission_enabled:
		m.set_shader_parameter("glow_tex", from.emission_texture)
		m.set_shader_parameter("glow_energy", from.emission_energy_multiplier)
		# TimeOfDay dims the original; set_glow() passes it on.
		var twins: Array = from.get_meta("season_twins", [])
		twins.append(m)
		from.set_meta("season_twins", twins)
	done[key] = m
	return m


## Sets the glow of a material and of what stands in for it.
static func set_glow(mat: StandardMaterial3D, energy: float) -> void:
	mat.emission_energy_multiplier = energy
	if mat.has_meta("season_twins"):
		for twin: ShaderMaterial in mat.get_meta("season_twins") as Array:
			twin.set_shader_parameter("glow_energy", energy)


static func _shader(both_sides: bool) -> Shader:
	if not _shaders.has(both_sides):
		var shader := load(SHADER) as Shader
		if both_sides:
			var code := shader.code.replace("render_mode specular_schlick_ggx;", "render_mode specular_schlick_ggx, cull_disabled;")
			shader = Shader.new()
			shader.code = code
		_shaders[both_sides] = shader
	return _shaders[both_sides]

class_name FishMaterials
extends RefCounted
## Central shader-material factory for Harbor Hook's 3D fish.
##
## Keeps visual parity between journal cards, catch turntables, the Logbook 3D
## view, landed/jumping/photo-mode fish, cafe kitchen dishes, and underwater
## swimmers. Static surface materials are cached by `id|morph` and released by
## App.clear_caches() (#10).

const SURFACE_SHADER_PATH := "res://shaders/fish_surface.gdshader"
const SWIM_SHADER_PATH := "res://shaders/fish_swim.gdshader"

const PATTERN_INDEX := {
	"none": 0,
	"stripes": 1,
	"spots": 2,
	"bands": 3,
	"mottled": 4,
	"speckles": 5,
}
const ACCENT_INDEX := {
	"none": 0,
	"lateral_stripe": 1,
	"tiger_back": 2,
	"thumbprint": 3,
	"orange_spots": 4,
	"bioluminescent": 5,
	"porbeagle_mark": 6,
	"copper_scales": 7,
}

static var _surface_shader: Shader = null
static var _swim_shader: Shader = null
static var _surface_cache: Dictionary = {}


static func _get_surface_shader() -> Shader:
	if _surface_shader == null:
		_surface_shader = load(SURFACE_SHADER_PATH) as Shader
	return _surface_shader


static func _get_swim_shader() -> Shader:
	if _swim_shader == null:
		_swim_shader = load(SWIM_SHADER_PATH) as Shader
	return _swim_shader


## Cached lit wet-organic material for static showcase/surface fish
## (cards, turntables, photo mode, kitchen). Set `unique = true` when a caller
## animates per-instance uniforms like `flop_amp`.
static func surface_material(species: Dictionary, morph: String = "normal", unique: bool = false) -> ShaderMaterial:
	var sp_id := str(species.get("id", "fish"))
	var use_morph := morph if FishMeshBuilder.MORPHS.has(morph) else "normal"
	var key := "%s|%s" % [sp_id, use_morph]
	if not unique:
		var cached: ShaderMaterial = _surface_cache.get(key, null)
		if cached != null:
			return cached
	var mat := ShaderMaterial.new()
	mat.shader = _get_surface_shader()
	_apply_common(mat, species, use_morph)
	mat.set_shader_parameter("scale_size", float(species.get("scale_size", _default_scale_size(species))))
	mat.set_shader_parameter("flop_amp", 0.0)
	mat.set_shader_parameter("flop_speed", 11.0)
	if not unique:
		_surface_cache[key] = mat
	return mat


## Per-instance underwater swim material (each fish agent drives its own phase,
## opacity, depth_fade, speed and highlight).
static func swim_material(species: Dictionary, morph: String = "normal", phase: float = 0.0, low_effects: bool = false) -> ShaderMaterial:
	var use_morph := morph if FishMeshBuilder.MORPHS.has(morph) else "normal"
	var mat := ShaderMaterial.new()
	mat.shader = _get_swim_shader()
	mat.render_priority = 1
	_apply_common(mat, species, use_morph)
	mat.set_shader_parameter("use_palette", 1.0)
	mat.set_shader_parameter("swim_mode", swim_mode_for(species))
	mat.set_shader_parameter("swim_amp", swim_amp_for(species))
	mat.set_shader_parameter("swim_phase", phase)
	mat.set_shader_parameter("opacity", 0.9)
	mat.set_shader_parameter("caustic_strength", 0.0 if low_effects else 0.22)
	return mat


## Kinematics mode for fish_swim.gdshader:
## 0 carangiform, 1 flatfish, 2 squid, 3 thunniform, 4 anguilliform, 5 crustacean.
static func swim_mode_for(species: Dictionary) -> int:
	match str(species.get("body", "slim")):
		"flat":
			return 1
		"squid":
			return 2
		"tuna", "shark":
			return 3
		"eel":
			return 4
		"lobster", "crab":
			return 5
		_:
			return 0


static func swim_amp_for(species: Dictionary) -> float:
	match str(species.get("body", "slim")):
		"eel":
			return 0.11
		"squid":
			return 0.09
		"flat":
			return 0.085
		"tuna", "shark":
			return 0.075
		"lobster", "crab":
			return 0.04
		"angler", "blob":
			return 0.075
		"round":
			return 0.08
		_:
			return 0.095


static func clear_caches() -> void:
	_surface_cache.clear()
	_surface_shader = null
	_swim_shader = null


static func _apply_common(mat: ShaderMaterial, species: Dictionary, morph: String) -> void:
	var pal := FishMeshBuilder.palette_for(species, morph)
	var pat_name := FishMeshBuilder.pattern_for(species, morph)
	var accent_name := str(species.get("accent", "none"))
	if morph == "spotted" and accent_name == "tiger_back":
		accent_name = "none"
	var body := str(species.get("body", "slim"))
	var sheen_val := float(species.get("sheen", 0.50))
	if morph == "golden":
		sheen_val = maxf(sheen_val, 0.78)
	elif morph == "albino":
		sheen_val = minf(sheen_val, 0.42)
	var sp_id := str(species.get("id", "fish"))
	var seed_f := float(posmod(absi(sp_id.hash()), 1000)) / 1000.0
	mat.set_shader_parameter("back_color", pal["back"] as Color)
	mat.set_shader_parameter("belly_color", pal["belly"] as Color)
	mat.set_shader_parameter("fin_color", pal["fin"] as Color)
	mat.set_shader_parameter("pattern_color", pal["pattern"] as Color)
	mat.set_shader_parameter("iris_color", pal["iris"] as Color)
	mat.set_shader_parameter("esca_color", pal["esca"] as Color)
	mat.set_shader_parameter("pattern_type", int(PATTERN_INDEX.get(pat_name, 0)))
	mat.set_shader_parameter("accent_type", int(ACCENT_INDEX.get(accent_name, 0)))
	mat.set_shader_parameter("head_u", FishMeshBuilder.head_u_for(species))
	mat.set_shader_parameter("sheen", sheen_val)
	mat.set_shader_parameter("pattern_seed", seed_f)
	mat.set_shader_parameter("is_flat", 1.0 if body == "flat" else 0.0)


static func _default_scale_size(species: Dictionary) -> float:
	match str(species.get("body", "slim")):
		"shark", "eel", "squid", "lobster", "crab", "angler", "blob":
			return 0.0
		_:
			return 30.0

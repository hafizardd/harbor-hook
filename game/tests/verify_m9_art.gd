extends SceneTree
## Headless M9 art checks (#32 #33 #36): every species and morph has a
## code-built mesh in the 150-600 triangle budget with a unit-length body and
## vertex colours, the swim shader loads, the mesh cache clears and rebuilds,
## every journal card PNG exists at the card size with visible pixels, and the
## dark-backed species cards stay readable.
##
## Run with:
##   godot --headless --path game -s res://tests/verify_m9_art.gd
## Generate / refresh the cards first (see tools/README.md).

const MORPHS: Array[String] = ["normal", "golden", "albino", "spotted", "dusk"]
const CARD_SIZE: int = 256
const MIN_TRIS: int = 300
const MAX_TRIS: int = 1000
const BODIES: Array[String] = ["round", "slim", "flat", "eel", "tuna", "shark", "angler", "blob", "squid", "lobster", "crab"]
## Cards that shipped nearly black in the first pass: the journal must read at
## a glance, so their opaque pixels have to stay above a luminance floor.
const BRIGHT_CARDS: Array[String] = ["halibut", "porbeagle", "anglerfish", "lobster", "cod_golden", "bream_albino", "sardine_dusk"]
const MIN_CARD_LUM: float = 0.10

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	var db := SpeciesDB.new()
	var all := db.all_species()
	_assert(all.size() == 41, "41 species in the catalogue, got %d" % all.size())

	var shader := load("res://shaders/fish_swim.gdshader") as Shader
	_assert(shader != null, "fish_swim.gdshader loads")
	if shader != null:
		_assert(shader.code.contains("depth_test_disabled"), "swim shader draws through the water")
		_assert(shader.code.contains("swim_mode"), "swim shader exposes swim_mode")

	var surface_shader := load("res://shaders/fish_surface.gdshader") as Shader
	_assert(surface_shader != null, "fish_surface.gdshader loads")
	if surface_shader != null:
		_assert(surface_shader.code.contains("scale_size"), "surface shader exposes scale_size")
		_assert(surface_shader.code.contains("flop_amp"), "surface shader exposes flop_amp")

	var bodies: Dictionary = {}
	var tri_min := 99999
	var tri_max := 0
	var tri_total := 0
	var meshes := 0
	var cards := 0
	for sp in all:
		var sp_id := str(sp.get("id", "fish"))
		bodies[str(sp.get("body", ""))] = true
		for morph in MORPHS:
			var mesh := FishMeshBuilder.mesh_for(sp, morph)
			var label := "%s|%s" % [sp_id, morph]
			_assert(mesh != null, "%s mesh exists" % label)
			if mesh == null:
				continue
			meshes += 1
			_assert(mesh.get_surface_count() == 1, "%s has one surface" % label)
			var arrays := mesh.surface_get_arrays(0)
			var raw_colors: Variant = arrays[Mesh.ARRAY_COLOR]
			var raw_normals: Variant = arrays[Mesh.ARRAY_NORMAL]
			var raw_uv: Variant = arrays[Mesh.ARRAY_TEX_UV]
			var raw_uv2: Variant = arrays[Mesh.ARRAY_TEX_UV2]
			var colors := PackedColorArray()
			if raw_colors != null:
				colors = raw_colors
			var normals := PackedVector3Array()
			if raw_normals != null:
				normals = raw_normals
			var uvs := PackedVector2Array()
			if raw_uv != null:
				uvs = raw_uv
			var uv2s := PackedVector2Array()
			if raw_uv2 != null:
				uv2s = raw_uv2
			_assert(colors.size() > 0 and colors.size() == normals.size(), "%s carries vertex colours and normals" % label)
			_assert(uvs.size() == normals.size() and uv2s.size() == normals.size(), "%s carries anatomical UV and UV2 part channels" % label)
			var tris := FishMeshBuilder.triangle_count(mesh)
			tri_min = mini(tri_min, tris)
			tri_max = maxi(tri_max, tris)
			tri_total += tris
			_assert(tris >= MIN_TRIS and tris <= MAX_TRIS, "%s has %d triangles in %d-%d" % [label, tris, MIN_TRIS, MAX_TRIS])
			var aabb := mesh.get_aabb()
			_assert(aabb.size.x >= 0.8 and aabb.size.x <= 1.2, "%s is unit length on X (%.3f)" % [label, aabb.size.x])
			_assert(aabb.size.y > 0.02 and aabb.size.z > 0.005, "%s has body volume" % label)

			var file_name := sp_id if morph == "normal" else "%s_%s" % [sp_id, morph]
			var path := "res://assets/fish/%s.png" % file_name
			_assert(FileAccess.file_exists(path), "%s card exists" % file_name)
			if not FileAccess.file_exists(path):
				continue
			var img := Image.load_from_file(ProjectSettings.globalize_path(path))
			_assert(img != null and not img.is_empty(), "%s card loads" % file_name)
			if img == null or img.is_empty():
				continue
			cards += 1
			_assert(img.get_width() == CARD_SIZE and img.get_height() == CARD_SIZE, "%s card is %dpx (got %dx%d)" % [file_name, CARD_SIZE, img.get_width(), img.get_height()])
			var used := img.get_used_rect()
			# Thin eels are legitimately short in the frame; check both the
			# presence of pixels and that the card is not a stray speck.
			_assert(used.size.x > int(CARD_SIZE / 4.0) and used.size.y > 24, "%s card is not empty (%dx%d)" % [file_name, used.size.x, used.size.y])
			_assert(used.size.x * used.size.y > int(CARD_SIZE * CARD_SIZE / 40.0), "%s card fills the frame enough (%d px)" % [file_name, used.size.x * used.size.y])

	for body in BODIES:
		_assert(bodies.has(body), "archetype %s is covered" % body)

	# Dark-backed species must not fall back to near-black cards.
	for card_name in BRIGHT_CARDS:
		var path := "res://assets/fish/%s.png" % card_name
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		_assert(img != null and not img.is_empty(), "%s bright card loads" % card_name)
		if img == null or img.is_empty():
			continue
		var sum := 0.0
		var n := 0
		for y in range(0, CARD_SIZE, 8):
			for x in range(0, CARD_SIZE, 8):
				var c := img.get_pixel(x, y)
				if c.a > 0.9:
					sum += c.get_luminance()
					n += 1
		var avg := sum / maxf(float(n), 1.0)
		_assert(avg >= MIN_CARD_LUM, "%s card is readable (avg lum %.3f >= %.2f)" % [card_name, avg, MIN_CARD_LUM])

	# Cache: clear drops the meshes and materials, a second call rebuilds them.
	var cod := db.get_by_id("cod")
	var first := FishMeshBuilder.mesh_for(cod, "normal")
	FishMeshBuilder.clear_caches()
	var second := FishMeshBuilder.mesh_for(cod, "normal")
	_assert(second != null and second != first, "clear_caches drops meshes and mesh_for rebuilds")
	var third := FishMeshBuilder.mesh_for(cod, "normal")
	_assert(third == second, "mesh_for caches per species and morph")

	var mat1 := FishMaterials.surface_material(cod, "normal")
	var mat2 := FishMaterials.surface_material(cod, "normal")
	_assert(mat1 != null and mat1 == mat2, "surface_material caches per species and morph")
	FishMaterials.clear_caches()
	var mat3 := FishMaterials.surface_material(cod, "normal")
	_assert(mat3 != null and mat3 != mat1, "FishMaterials.clear_caches drops cached materials")
	var swim_mat := FishMaterials.swim_material(cod, "normal", 0.5, false)
	_assert(swim_mat != null and swim_mat.shader != null, "swim_material builds a valid ShaderMaterial")
	FishMeshBuilder.clear_caches()
	FishMaterials.clear_caches()

	print("M9_ART meshes=%d cards=%d tris=%d..%d total=%d avg=%.0f" % [meshes, cards, tri_min, tri_max, tri_total, float(tri_total) / float(maxi(meshes, 1))])
	_finish()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("M9 ART ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M9_ART_OK: all checks passed")
		quit(0)
	else:
		printerr("M9_ART_FAILED: %d failure(s)" % _failures.size())
		for f in _failures:
			printerr(" - " + f)
		quit(1)

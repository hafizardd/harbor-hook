extends SceneTree
## Dev-only: renders the journal fish cards from the code-built M9 meshes.
##
## One PNG per species and morph (40 x 5 = 200): `<id>.png` for normal and
## `<id>_<morph>.png` for the four morphs, straight into `game/assets/fish/`.
## Transparent background, soft studio key + ambient, front three-quarter.
##
## Usage, from the repo root (real renderer, not headless):
##   godot --path game --rendering-driver opengl3 -s res://tools/render_fish_cards.gd -- game/assets/fish 256
## Then import the new PNGs so their .import files exist:
##   godot --headless --path game --import
## Args: [output_dir] [card_size] [species_id]; defaults res://assets/fish, 256
## and every species.

const MORPHS: Array[String] = ["normal", "golden", "albino", "spotted", "dusk"]

var _out_dir: String = "res://assets/fish"
var _card: int = 256
var _vp: SubViewport
var _cam: Camera3D
var _model: MeshInstance3D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0].strip_edges() != "":
		_out_dir = args[0]
	if args.size() > 1:
		_card = maxi(64, int(args[1]))
	var dir := _out_dir
	if dir.begins_with("res://") or dir.begins_with("user://"):
		dir = ProjectSettings.globalize_path(dir)
	elif not dir.is_absolute_path():
		# The documented command runs from the repo root: game/assets/fish.
		var project := ProjectSettings.globalize_path("res://").trim_suffix("/")
		dir = project.path_join(dir.trim_prefix("game/"))
	dir = dir.trim_suffix("/")
	if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
		printerr("render_fish_cards: cannot create ", dir)
		_quit(1)
		return
	print("render_fish_cards: %d px cards -> %s" % [_card, dir])

	_vp = SubViewport.new()
	_vp.size = Vector2i(_card, _card)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.msaa_3d = Viewport.MSAA_4X
	root.add_child(_vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.88, 0.90)
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.12
	var world := WorldEnvironment.new()
	world.environment = env
	_vp.add_child(world)

	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.97, 0.92)
	key.light_energy = 1.55
	key.shadow_enabled = false
	key.rotation_degrees = Vector3(-40.0, 26.0, 0.0)
	_vp.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.78, 0.88, 1.0)
	fill.light_energy = 0.68
	fill.shadow_enabled = false
	fill.rotation_degrees = Vector3(-16.0, -142.0, 0.0)
	_vp.add_child(fill)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.92, 0.97, 1.0)
	rim.light_energy = 0.58
	rim.shadow_enabled = false
	rim.rotation_degrees = Vector3(-14.0, 162.0, 0.0)
	_vp.add_child(rim)

	_cam = Camera3D.new()
	_cam.fov = 34.0
	_cam.near = 0.02
	_cam.far = 40.0
	_cam.current = true
	_vp.add_child(_cam)

	_model = MeshInstance3D.new()
	_model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vp.add_child(_model)

	var db := SpeciesDB.new()
	var all := db.all_species()
	if args.size() > 2:
		all = all.filter(func(sp: Dictionary) -> bool: return str(sp["id"]) == args[2])
	var done := 0
	var failed := 0
	for sp in all:
		var sp_id := str(sp.get("id", "fish"))
		var length_m := maxf(float(sp.get("base_length_cm", 30.0)) / 100.0, 0.02)
		for morph in MORPHS:
			var mesh := FishMeshBuilder.mesh_for(sp, morph)
			_model.mesh = mesh
			_model.material_override = FishMaterials.surface_material(sp, morph)
			_model.scale = Vector3.ONE * length_m
			_frame_camera(mesh, length_m, str(sp.get("body", "")), str(sp.get("sub_body", "")))
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var img := _vp.get_texture().get_image()
			var file_name := sp_id if morph == "normal" else "%s_%s" % [sp_id, morph]
			var path := "%s/%s.png" % [dir, file_name]
			if img == null or img.is_empty() or img.save_png(path) != OK:
				failed += 1
				printerr("  failed: ", path)
			else:
				done += 1
			if done % 20 == 0:
				print("  %d/%d" % [done, all.size() * MORPHS.size()])
	print("render_fish_cards: %d cards written, %d failed" % [done, failed])
	_quit(0 if failed == 0 else 1)


func _frame_camera(mesh: ArrayMesh, length_m: float, body: String, sub_body: String = "") -> void:
	var aabb := mesh.get_aabb()
	var center := aabb.get_center() * length_m
	var radius := maxf(aabb.size.length() * 0.5 * length_m, 0.05)
	var dist := radius / tan(deg_to_rad(_cam.fov * 0.5)) * 1.08 + radius * 0.35
	# Flatfish, monkfish and lobster read from a higher three-quarter; swimmers from the side.
	var dir := Vector3(0.62, 0.38, 1.50).normalized()
	if body == "flat":
		dir = Vector3(0.45, 1.05, 0.95).normalized()
	elif body == "lobster":
		dir = Vector3(0.70, 0.70, 1.10).normalized()
	elif sub_body == "monkfish":
		dir = Vector3(0.58, 0.74, 1.18).normalized()
	elif body == "crab":
		dir = Vector3(1.20, 0.85, 0.55).normalized()
		dist *= 0.72 # the legs make its bounds roomier than it looks
	elif body == "squid":
		dir = Vector3(0.32, 0.42, 1.48).normalized()
	_cam.position = center + dir * dist
	_cam.look_at(center, Vector3.UP)


func _quit(code: int) -> void:
	var app := root.get_node_or_null("App")
	if app != null and app.has_method("quit"):
		app.call("quit", code)
	else:
		quit(code)

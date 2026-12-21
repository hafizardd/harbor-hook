extends SceneTree
## Renders crisp 3D clay-toy bust portraits for every Kenney Mini Character
## into game/assets/crew/<model_id>.png (transparent bg, soft warm studio light,
## gentle 3/4 portrait framing).
##
## Usage:
##   godot --path game --rendering-driver opengl3 -s res://tools/render_crew_portraits.gd -- game/assets/crew 160

const MODELS: Array[String] = [
	"character-female-a",
	"character-female-b",
	"character-female-c",
	"character-female-d",
	"character-male-a",
	"character-male-b",
	"character-male-c",
	"character-male-d",
	"character-male-e",
	"character-worker",
]

var _out_dir: String = "res://assets/crew"
var _size: int = 160


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0].strip_edges() != "":
		_out_dir = args[0]
	if args.size() > 1:
		_size = maxi(64, int(args[1]))
	var dir := _out_dir
	if dir.begins_with("res://") or dir.begins_with("user://"):
		dir = ProjectSettings.globalize_path(dir)
	elif not dir.is_absolute_path():
		var project := ProjectSettings.globalize_path("res://").trim_suffix("/")
		dir = project.path_join(dir.trim_prefix("game/"))
	dir = dir.trim_suffix("/")
	if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
		printerr("render_crew_portraits: cannot create ", dir)
		_quit(1)
		return

	var vp := SubViewport.new()
	vp.size = Vector2i(_size, _size)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	root.add_child(vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.95, 0.90, 0.82)
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	var world := WorldEnvironment.new()
	world.environment = env
	vp.add_child(world)

	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.95, 0.87)
	key.light_energy = 1.05
	key.shadow_enabled = false
	key.rotation_degrees = Vector3(-28.0, 32.0, 0.0)
	vp.add_child(key)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.76, 0.88, 0.98)
	rim.light_energy = 0.42
	rim.shadow_enabled = false
	rim.rotation_degrees = Vector3(-16.0, -140.0, 0.0)
	vp.add_child(rim)

	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.near = 0.05
	cam.far = 20.0
	cam.current = true
	vp.add_child(cam)

	var holder := Node3D.new()
	vp.add_child(holder)

	var done := 0
	for model_id in MODELS:
		for c in holder.get_children():
			holder.remove_child(c)
			c.queue_free()
		var inst := HarborArt.model("mini-characters", model_id, 1.0)
		holder.add_child(inst)
		HarborArt.play_anim(inst, "idle", 0.0)
		# Gentle three-quarter turn so faces & hats read with charm.
		inst.rotation_degrees = Vector3(0.0, 22.0, 0.0)
		for _i in range(3):
			await process_frame
		# Compute visual AABB of the character to frame head & shoulders cleanly.
		var bounds := _compute_aabb(inst)
		var top_y := bounds.end.y
		var height := maxf(0.4, bounds.size.y)
		# Bust target sits near upper 58% of the model with comfy headroom.
		var target := Vector3(bounds.get_center().x, bounds.position.y + height * 0.59, bounds.get_center().z)
		var dist := height * 1.88
		cam.position = target + Vector3(0.0, height * 0.08, dist)
		cam.look_at(target + Vector3(0.0, (top_y - target.y) * 0.06, 0.0), Vector3.UP)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		var path := "%s/%s.png" % [dir, model_id]
		if img == null or img.is_empty() or img.save_png(path) != OK:
			printerr("render_crew_portraits: failed ", path)
		else:
			print("SAVED PORTRAIT: %s" % path)
			done += 1

	vp.queue_free()
	await process_frame
	print("CREW_PORTRAITS_OK (%d/%d)" % [done, MODELS.size()])
	_quit(0)


func _compute_aabb(node: Node) -> AABB:
	var result := AABB()
	var has := false
	for child in _all_nodes(node):
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh == null:
				continue
			var a := mi.global_transform * mi.get_aabb()
			if not has:
				result = a
				has = true
			else:
				result = result.merge(a)
	return result if has else AABB(Vector3(-0.3, 0.0, -0.3), Vector3(0.6, 0.8, 0.6))


func _all_nodes(n: Node) -> Array[Node]:
	var out: Array[Node] = [n]
	for c in n.get_children():
		out.append_array(_all_nodes(c))
	return out


func _quit(code: int) -> void:
	var app := root.get_node_or_null("App")
	if app != null:
		app.call("quit", code)
	else:
		quit(code)

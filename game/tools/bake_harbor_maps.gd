extends SceneTree
## Bakes the picture under the harbor maps (HarborMap) from straight above, one a
## harbor, into assets/textures/map_<id>.png. Run it again when land, houses or
## paths change:
## godot_hidden.ps1 res://tools/bake_harbor_maps.gd

const PX_PER_M := 16
const OVERSAMPLE := 2
const SUN := Vector3(-62.0, 38.0, 0.0)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	SaveGame.save_dir = "user://bake_harbor_maps"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await create_timer(0.5).timeout
	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	scene.get_walk().hud.get_cutscene_player().skip()
	(scene.get_node("HUD") as CanvasLayer).visible = false
	for b in sim.branches.defs:
		sim.branches.unlock_branch(str(b["id"]))
	for id: String in HarborMap.AREAS:
		sim.set_view_harbor(id)
		await create_timer(0.3).timeout
		await _bake(scene, id)
	print("HARBOR_MAPS_BAKED")
	root.get_node("App").call("quit", 0)


func _bake(scene: Node, id: String) -> void:
	var area: Rect2 = HarborMap.AREAS[id]
	var world := scene.harbor_world as Node3D
	var hidden: Array[Node3D] = []
	for pattern: String in ["SeaSurface", "Walker", "Townsfolk", "WalkFinds", "OwnerCharacter", "HarborBoat", "Staff*", "WorldLabels*", "Line", "Bobber", "*Gull*", "*Villager*", "DistantIslands", "Boat*", "*Ferry*", "*Smoke", "*Cloud*", "*Crew*", "FleetBoat*", "Horizon*", "*Bunting*", "*Flags*"]:
		for node in world.find_children(pattern, "Node3D", true, false):
			if (node as Node3D).visible:
				(node as Node3D).visible = false
				hidden.append(node)
	var view := SubViewport.new()
	view.size = Vector2i(area.size) * PX_PER_M * OVERSAMPLE
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.world_3d = root.world_3d
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = area.size.y
	cam.far = 90.0
	cam.position = Vector3(area.get_center().x, 60.0, area.get_center().y)
	cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.9, 1.0)
	env.ambient_light_energy = 0.75
	cam.environment = env
	view.add_child(cam)
	cam.current = true
	var tod: TimeOfDay = scene._time_of_day
	tod.set_time(0.3)
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := view.get_texture().get_image()
	img.resize(int(area.size.x) * PX_PER_M, int(area.size.y) * PX_PER_M, Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height(): # calmer than the view itself, so the signs stand out
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var soft := c.lerp(Color(c.get_luminance(), c.get_luminance(), c.get_luminance()), 0.18) * 0.86
			img.set_pixel(x, y, Color(soft.r, soft.g, soft.b, c.a).lerp(Color(0.98, 0.95, 0.87, c.a), 0.12))
	img.save_png(ProjectSettings.globalize_path(HarborMap.PICTURE % id))
	view.queue_free()
	for node in hidden:
		node.visible = true

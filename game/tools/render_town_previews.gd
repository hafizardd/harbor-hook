extends SceneTree
## Renders the real 3D Lyngvik town map and before/after restoration thumbnails
## directly from Skarra Isle (harbor_spike.tscn) into game/assets/town/.
##
## Run hidden (never open a visible window):
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/render_town_previews.gd game/assets/town

const PROJECT_IDS: Array[String] = [
	"pella_cafe",
	"lighthouse",
	"slipway",
	"fish_market_hall",
	"ice_house",
	"net_makers_cottage",
	"ferry_pier",
	"aquarium",
	"festival_stage",
	"boat_club",
]

## Local-space [target_offset, cam_offset, fov] per project for unobstructed 3/4 framing.
const SHOT_SPECS := {
	"pella_cafe": [Vector3(0.0, 0.95, 0.55), Vector3(-2.1, 2.35, 4.4), 38.0],
	"lighthouse": [Vector3(0.0, 0.85, 0.1), Vector3(2.4, 2.2, 4.1), 34.0],
	"slipway": [Vector3(0.0, 0.55, 0.8), Vector3(2.9, 2.6, 4.6), 36.0],
	"fish_market_hall": [Vector3(0.0, 1.0, 0.3), Vector3(2.9, 2.7, 4.9), 34.0],
	"ice_house": [Vector3(0.0, 1.05, 0.3), Vector3(2.7, 2.6, 4.7), 34.0],
	"net_makers_cottage": [Vector3(0.0, 0.95, 0.55), Vector3(1.5, 1.75, 2.35), 58.0],
	"ferry_pier": [Vector3(0.0, -0.15, 1.45), Vector3(3.1, 2.5, 4.7), 38.0],
	"aquarium": [Vector3(0.05, 0.95, 0.35), Vector3(2.3, 2.2, 4.4), 36.0],
	"festival_stage": [Vector3(0.0, 1.0, 0.1), Vector3(1.6, 2.0, 4.2), 46.0],
	"boat_club": [Vector3(0.0, 1.15, 0.4), Vector3(2.2, 2.25, 3.9), 42.0],
}

## Foreground project node temporarily hidden while photographing a hillside neighbor behind it.
const HIDE_OCCLUDER := {
	"pella_cafe": "fish_market_hall",
	"aquarium": "ice_house",
	"festival_stage": "pella_cafe",
}

const MAP_OUT_SIZE := Vector2i(360, 240)
const THUMB_OUT_SIZE := Vector2i(160, 120)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_arg := args[0] if args.size() > 0 else "game/assets/town"
	var out_dir := _resolve_dir(out_arg)
	DirAccess.make_dir_recursive_absolute(out_dir)
	SaveGame.save_dir = "user://render_town_previews_saves"

	root.size = Vector2i(720, 480)
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)

	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	hud.set_speed(0)

	# Hide all HUD and floating labels so renders are pure 3D diorama.
	var hud_layer := scene.get_node_or_null("HUD") as CanvasLayer
	if hud_layer != null:
		hud_layer.visible = false
	for lbl in get_nodes_in_group("world_labels"):
		if lbl is CanvasItem:
			(lbl as CanvasItem).visible = false
		elif lbl is Node3D:
			(lbl as Node3D).visible = false

	# Bright, clear late-morning Nordic sunlight.
	sim.weather.current_state = "clear"
	scene.call("_apply_weather_visuals", true)
	var tod: TimeOfDay = scene.get("_time_of_day") as TimeOfDay
	if tod != null:
		tod.set_time(11.2)
	var harbor_set: HarborSet = scene.get("_set") as HarborSet
	var town_set: Node3D = harbor_set.get_town_set() if harbor_set != null else null
	if town_set == null:
		printerr("render_town_previews: TownSet not found")
		_quit_clean(scene, 1)
		return

	# Ensure all projects start closed for the map and initial captures.
	for pid in PROJECT_IDS:
		town_set.call("set_project_open", pid, false)
	await _frames(4)

	var cam := Camera3D.new()
	cam.near = 0.1
	cam.far = 250.0
	scene.add_child(cam)
	cam.current = true

	# 1. Overhead angled daytime map of Lyngvik town, cove, pier, and lighthouse headland.
	cam.fov = 38.0
	var map_target := Vector3(0.4, 1.0, -6.5)
	cam.global_position = Vector3(0.4, 35.5, 18.0)
	cam.look_at(map_target, Vector3.UP)
	await _frames(4)
	await RenderingServer.frame_post_draw

	var vp_size := cam.get_viewport().get_visible_rect().size
	print("MAP_VP_SIZE: %s" % str(vp_size))
	print("PROJECT_PIN_UVS_BEGIN")
	for pid in PROJECT_IDS:
		var node: Node3D = town_set.call("get_project_node", pid) as Node3D
		if node == null:
			continue
		var world_pt := node.global_position + Vector3(0.0, 1.2, 0.0)
		var screen_pt := cam.unproject_position(world_pt)
		var uv := Vector2(screen_pt.x / vp_size.x, screen_pt.y / vp_size.y)
		print("  \"%s\": Vector2(%.4f, %.4f)," % [pid, uv.x, uv.y])
	var lh_tower := harbor_set.find_child("Lighthouse", true, false) as Node3D
	if lh_tower != null:
		var lh_pt := cam.unproject_position(lh_tower.global_position + Vector3(0.0, 2.2, 0.0))
		print("  # lighthouse_tower: Vector2(%.4f, %.4f)" % [lh_pt.x / vp_size.x, lh_pt.y / vp_size.y])
	print("PROJECT_PIN_UVS_END")

	var map_img := root.get_texture().get_image()
	map_img.resize(MAP_OUT_SIZE.x, MAP_OUT_SIZE.y, Image.INTERPOLATE_LANCZOS)
	var map_path := out_dir.path_join("lyngvik_map.png")
	map_img.save_png(map_path)
	print("SAVED MAP: %s (%dx%d)" % [map_path, map_img.get_width(), map_img.get_height()])

	# Hide drifting chimney smoke & villagers during close-up building shots for crisp readability.
	for hide_name: String in ["ChimneySmoke", "TownVillagers", "TownGulls"]:
		var n := town_set.find_child(hide_name, true, false) as Node3D
		if n != null:
			n.visible = false

	# 2. Compact 3/4 before/after shots for each of the 10 restoration projects.
	root.size = Vector2i(320, 240)
	await _frames(3)
	for pid in PROJECT_IDS:
		var node: Node3D = town_set.call("get_project_node", pid) as Node3D
		if node == null:
			printerr("render_town_previews: missing project node ", pid)
			continue
		var spec: Array = SHOT_SPECS.get(pid, [Vector3(0.0, 1.0, 0.0), Vector3(3.0, 2.6, 4.8), 34.0]) as Array
		var target_local: Vector3 = spec[0]
		var cam_local: Vector3 = spec[1]
		cam.fov = float(spec[2])
		var xf := node.global_transform
		cam.global_position = xf * cam_local
		cam.look_at(xf * target_local, Vector3.UP)

		var occ_id := str(HIDE_OCCLUDER.get(pid, ""))
		var occ_node: Node3D = town_set.call("get_project_node", occ_id) as Node3D if occ_id != "" else null
		if occ_node != null:
			occ_node.visible = false

		town_set.call("set_project_open", pid, false)
		await _frames(3)
		await RenderingServer.frame_post_draw
		var now_img := root.get_texture().get_image()
		now_img.resize(THUMB_OUT_SIZE.x, THUMB_OUT_SIZE.y, Image.INTERPOLATE_LANCZOS)
		var now_path := out_dir.path_join("%s_now.png" % pid)
		now_img.save_png(now_path)

		town_set.call("set_project_open", pid, true)
		await _frames(3)
		await RenderingServer.frame_post_draw
		var rest_img := root.get_texture().get_image()
		rest_img.resize(THUMB_OUT_SIZE.x, THUMB_OUT_SIZE.y, Image.INTERPOLATE_LANCZOS)
		var rest_path := out_dir.path_join("%s_restored.png" % pid)
		rest_img.save_png(rest_path)
		town_set.call("set_project_open", pid, false)
		if occ_node != null:
			occ_node.visible = true
		print("SAVED PAIR: %s" % pid)

	cam.queue_free()
	print("RENDER_TOWN_PREVIEWS_OK")
	_quit_clean(scene, 0)


func _resolve_dir(arg: String) -> String:
	var dir := arg
	if dir.begins_with("res://") or dir.begins_with("user://"):
		dir = ProjectSettings.globalize_path(dir)
	elif not dir.is_absolute_path():
		var project := ProjectSettings.globalize_path("res://").trim_suffix("/")
		dir = project.path_join(dir.trim_prefix("game/"))
	return dir.trim_suffix("/")


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _quit_clean(scene: Node, code: int) -> void:
	if scene != null and is_instance_valid(scene):
		scene.queue_free()
	await _frames(3)
	var app := root.get_node_or_null("App")
	if app != null:
		app.call("quit", code)
	else:
		quit(code)

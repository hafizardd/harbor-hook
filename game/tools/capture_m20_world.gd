extends SceneTree
## Dev-only: M20 world screenshots (#171 #172 #173) and the draw-call report.
## Shots are "state:time:focus:zoom:turn", for example "t4:dusk:town:1:2":
##   state t1 (new harbor) | t4 (tier 4, every project open) | t4s (tier 4, town shuttered)
##   time  day | dusk | night | 0..1
##   focus cove | town | headland | x,z     zoom 0..2 or h<view height>     turn 0..3
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m20_world.gd <out_dir> [WxH] [shots separated by spaces or ;] [audit]

const TIMES := {"day": 0.34, "dusk": 0.70, "night": 0.88}
const FOCUS := {"cove": Vector2(0.0, 0.0), "town": Vector2(0.0, -11.0), "headland": Vector2(9.5, -2.0)}
const PLOTS := {"e": "crew_mess", "f": "bait_station", "g": "aquarium", "h": "cannery"}
const DEFAULT_SHOTS := "t1:day:cove:1:0;t1:day:town:1:0;t1:night:town:1:0;t4:day:cove:1:0;t4:day:town:1:0;t4:day:town:2:0;t4:day:town:2:1;t4:day:town:2:2;t4:day:town:2:3;t4:dusk:town:1:0;t4:night:town:1:0;t4s:day:town:2:0"

var _out := "user://"
var _scene: Node
var _cam: DioramaCamera
var _state := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://"
	var wh := (args[1] if args.size() > 1 else "1280x720").split("x")
	root.size = Vector2i(int(wh[0]), int(wh[1]))
	var shots := (args[2] if args.size() > 2 else DEFAULT_SHOTS).replace(";", " ").split(" ", false)
	var audit := args.size() > 3 and args[3] == "audit"
	DirAccess.make_dir_recursive_absolute(_out)
	for shot in shots:
		var p := shot.split(":")
		await _enter_state(p[0])
		_scene._time_of_day.set_time(float(TIMES.get(p[1], p[1].to_float())))
		await _aim(p[2], p[3], int(p[4]))
		var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var file := "%s_%s_%s_z%s_r%s" % [p[0], p[1], p[2].replace(",", "_"), p[3], p[4]]
		root.get_texture().get_image().save_png(_out.path_join(file + ".png"))
		print("SHOT %s draws=%d tris=%dk" % [file, draws, prims / 1000])
	if audit:
		_audit()
	_scene.queue_free()
	await _frames(3)
	print("M20_WORLD_CAPTURE_OK")
	root.get_node("App").call("quit", 0)


func _enter_state(state: String) -> void:
	if state == _state:
		return
	_state = state
	if _scene != null:
		_scene.queue_free()
		await _frames(3)
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	_scene.pause_freezes_world = false # crew and villagers walk while the clock stands still
	await _frames(3)
	_cam = _scene.get_node("DioramaCamera") as DioramaCamera
	var sim: HarborSim = _scene.sim
	var hud := _scene.get_node("HUD/HarborHUD") as HarborHUD
	hud.get_dialogue_box().finish()
	if state != "t1":
		sim.unlocks.open_all()
		sim.debug_set_tier(4)
		sim.company.money = 20000.0
		sim.company.reputation = 3.5
		sim.unlock_smoker()
		sim.upgrade_cold_store()
		sim.upgrade_net_loft()
		for plot: String in PLOTS:
			sim.build_on_plot(plot, str(PLOTS[plot]))
		if state == "t4":
			for id: String in (_scene.get_node("HarborWorld/HarborSet") as HarborSet).get_town_set().call("get_project_ids"):
				sim.town.set_project_open(id, true)
		for member in sim.get_available_staff().slice(0, 2):
			sim.hire_staff(str(member["id"]))
	hud.visible = false
	for layer in _scene.find_children("GuideLayer", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	_scene._time_of_day.running = false
	_cam.pan_bounds = Rect2(-60, -60, 120, 120)
	await _frames(90)


func _aim(focus: String, zoom: String, turn: int) -> void:
	var xz: Vector2 = FOCUS.get(focus, Vector2.ZERO)
	if focus.contains(","):
		xz = Vector2(focus.split(",")[0].to_float(), focus.split(",")[1].to_float())
	_cam.pan_bounds = Rect2(-60, -60, 120, 120)
	_cam._target_pan = Vector3(xz.x, 0.0, xz.y)
	_cam._current_pan = _cam._target_pan
	_cam._target_yaw_deg = _cam.base_yaw_degrees + 90.0 * float(turn)
	_cam._current_yaw_deg = _cam._target_yaw_deg
	var height := zoom.substr(1).to_float() if zoom.begins_with("h") else _cam.zoom_steps[int(zoom)]
	_cam._target_view_height = height
	_cam._current_view_height = height
	await _frames(4)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


## Visible meshes per part of the harbor: where the draw calls go.
func _audit() -> void:
	for path: String in ["HarborSet", "HarborSet/IslandSet", "HarborSet/TownSet", "HarborSet/TierPieces", "HarborDiorama", "OfficeRoom", "."]:
		var node := _scene.get_node("HarborWorld/" + path)
		print("AUDIT %s total=%d" % [path, _geo(node)])
		if path == ".":
			continue
		var parts: PackedStringArray = []
		for c in node.get_children():
			var n := _geo(c)
			if n > 0:
				parts.append("%s:%d" % [c.name, n])
		print("   ", " ".join(parts))


func _geo(node: Node) -> int:
	if node is Node3D and not (node as Node3D).is_visible_in_tree():
		return 0
	var n := 1 if node is MeshInstance3D or node is MultiMeshInstance3D else 0
	for c in node.get_children():
		n += _geo(c)
	return n

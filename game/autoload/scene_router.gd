extends Node
## SceneRouter autoload: switches between the menu and the game views with a
## short fade.
##
## Views:
## - "menu"      main menu scene
## - "diorama"   harbor scene (loads it from the menu, or returns from fishing)
## - "fishing"   hands-on fishing over the harbor scene
## - "sea_chart" fleet chart (M12)
## - "cutscene"  story scenes (M13)
##
## Views that live inside the harbor scene are handled by the registered view
## host (the harbor scene), so the HarborSim stays alive while switching.
## The host implements can_enter_view(view) -> bool and
## enter_view(view, params).

signal view_changed(view: String, params: Dictionary)
signal transition_finished(view: String)
signal load_progress_changed(progress: float, stage: String)

const VIEWS: Array[String] = ["menu", "diorama", "fishing", "sea_chart", "cutscene"]
const SCENES := {
	"menu": "res://scenes/main_menu.tscn",
	"diorama": "res://scenes/harbor_spike.tscn",
}
const LOADING_SCREEN_SCRIPT := preload("res://ui/loading_screen.gd")
const FADE_TIME: float = 0.22

var current_view: String = ""
var _host: Node
var _pending_params: Dictionary = {}
var _busy: bool = false
var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _loading_screen: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "FadeLayer"
	_fade_layer.layer = 100
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.05, 0.09, 0.12, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_fade_rect)
	_loading_screen = LOADING_SCREEN_SCRIPT.new() as Control
	_loading_screen.name = "LoadingScreen"
	_fade_layer.add_child(_loading_screen)


## The scene that hosts in-game views calls this in _ready (and it is
## unregistered automatically when it leaves the tree).
func register_host(host: Node) -> void:
	_host = host
	host.tree_exiting.connect(func() -> void:
		if _host == host:
			_host = null
	, CONNECT_ONE_SHOT)


func get_host() -> Node:
	return _host


func is_busy() -> bool:
	return _busy


## Switches to a view. Returns false if the view cannot be entered now.
## The switch itself runs over the next frames; await transition_finished.
func go_to(view: String, params: Dictionary = {}) -> bool:
	if not VIEWS.has(view):
		push_warning("SceneRouter: unknown view '%s'" % view)
		return false
	if _busy:
		return false
	var in_host := _host != null and is_instance_valid(_host) and _host.has_method("can_enter_view") and bool(_host.can_enter_view(view))
	if not in_host and not SCENES.has(view):
		push_warning("SceneRouter: view '%s' is not available yet" % view)
		return false
	_run_transition(view, params, in_host)
	return true


## Parameters passed to go_to() for a scene change; the new scene reads them
## once in _ready. Returns {} when there are none.
func take_params() -> Dictionary:
	var p := _pending_params
	_pending_params = {}
	return p


## Lets tests and tools hand launch parameters to a scene they instantiate.
func set_pending_params(params: Dictionary) -> void:
	_pending_params = params.duplicate(true)


## Host notifies the router of view changes it made itself (e.g. the F key).
func notify_view(view: String, params: Dictionary = {}) -> void:
	if current_view == view:
		return
	current_view = view
	view_changed.emit(view, params)


func get_loading_screen() -> Control:
	return _loading_screen


func clear() -> void:
	_pending_params = {}
	_host = null
	if _loading_screen != null and _loading_screen.has_method("hide_immediate"):
		_loading_screen.call("hide_immediate")


func _uses_camera_transition(view: String, params: Dictionary, in_host: bool) -> bool:
	if not in_host or _is_reduce_motion():
		return false
	if params.has("harbor"):
		return false
	if not (view in ["diorama", "fishing"]):
		return false
	if current_view == view:
		return false
	return _host.has_method("run_camera_transition")


func _uses_loading_screen(view: String, in_host: bool) -> bool:
	return not in_host and view == "diorama" and _loading_screen != null


func _is_reduce_motion() -> bool:
	var settings := get_node_or_null("/root/Settings")
	return settings != null and settings.has_method("is_reduce_motion") and bool(settings.call("is_reduce_motion"))


func _run_transition(view: String, params: Dictionary, in_host: bool) -> void:
	_busy = true
	if _uses_camera_transition(view, params, in_host):
		if _fade_rect != null:
			_fade_rect.color.a = 0.0
			_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		await _host.run_camera_transition(view, params)
		notify_view(view, params)
		_busy = false
		transition_finished.emit(view)
		return
	if _uses_loading_screen(view, in_host):
		await _run_loading_transition(view, params)
		return
	await _fade(1.0, FADE_TIME * (0.6 if in_host else 1.0))
	if in_host:
		_host.enter_view(view, params)
	else:
		_pending_params = params.duplicate(true)
		_host = null
		get_tree().change_scene_to_file(SCENES[view])
		await get_tree().process_frame
		await get_tree().process_frame
	notify_view(view, params)
	await _fade(0.0, FADE_TIME)
	_busy = false
	transition_finished.emit(view)


func _run_loading_transition(view: String, params: Dictionary) -> void:
	if _fade_rect != null:
		_fade_rect.color.a = 0.0
		_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := str(params.get("loading_title", "Skarra Cove"))
	var initial_stage := "Preparing the harbor..."
	_loading_screen.call("show_loading", title, initial_stage, 0.12)
	_report_load_progress(0.04, initial_stage)
	# Render two frames so the loading screen is visibly on screen before heavy work starts.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		_busy = false
		return

	var scene_path: String = str(SCENES[view])
	# Load the scene resource synchronously: it is tiny compared with the staged
	# harbor build below, and avoids Godot's threaded loader leaving internal
	# RefCounted task objects behind at exit (#10).
	_report_load_progress(0.14, "Preparing the harbor...")
	var packed := load(scene_path) as PackedScene

	var staged_params := params.duplicate(true)
	staged_params["_staged_load"] = true
	_pending_params = staged_params
	_host = null
	if packed != null:
		get_tree().change_scene_to_packed(packed)
	else:
		get_tree().change_scene_to_file(scene_path)

	# Wait for the new scene to become current_scene and finish _ready().
	var new_scene: Node = null
	for _i in range(12):
		await get_tree().process_frame
		if not is_inside_tree():
			_busy = false
			return
		var cur := get_tree().current_scene
		if cur != null and cur.has_method("run_staged_load"):
			new_scene = cur
			break

	if new_scene != null:
		var on_progress := func(frac: float, stage: String) -> void:
			var mapped := lerpf(0.16, 0.98, clampf(frac, 0.0, 1.0))
			_report_load_progress(mapped, stage)
		await new_scene.call("run_staged_load", on_progress)
		if not is_inside_tree():
			_busy = false
			return

	_report_load_progress(1.0, "Ready to cast off!")
	await get_tree().process_frame
	if not is_inside_tree():
		_busy = false
		return
	notify_view(view, params)
	await _loading_screen.call("hide_loading", FADE_TIME)
	_busy = false
	transition_finished.emit(view)


func _report_load_progress(fraction: float, stage: String) -> void:
	if _loading_screen != null and _loading_screen.has_method("set_progress"):
		_loading_screen.call("set_progress", fraction, stage)
	load_progress_changed.emit(fraction, stage)


func _fade(to_alpha: float, duration: float) -> void:
	if _fade_rect == null:
		return
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP if to_alpha > 0.0 else Control.MOUSE_FILTER_IGNORE
	if _is_reduce_motion():
		_fade_rect.color.a = to_alpha
		await get_tree().process_frame
		return
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", to_alpha, duration)
	await tw.finished


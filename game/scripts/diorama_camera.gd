class_name DioramaCamera
extends Node3D
## Narrow-FOV perspective diorama camera (keeps the isometric silhouette but adds parallax),
## bounded pan, 3 zoom steps (framed view heights), 90-degree rotation, zoom-coupled pitch,
## and a smooth transition to the side-on fishing view.

signal view_mode_changed(mode: ViewMode)
signal transition_completed(mode: ViewMode)
signal zoom_step_changed(step_index: int, view_height: float)
## The player asked for a view of the harbor while the camera walked along with them.
signal follow_dropped
signal yaw_step_changed(step_index: int, yaw_degrees: float)

enum ViewMode {
	DIORAMA,
	FISHING,
}

@export var pitch_degrees: float = -38.0
@export var fov_degrees: float = 30.0
## Pitch used at the closest / farthest zoom step (zoom-coupled tilt).
@export var pitch_near_degrees: float = -31.0
@export var pitch_far_degrees: float = -29.0
@export var base_yaw_degrees: float = 45.0
## Framed view height (world units) at the focus point for each zoom step.
@export var zoom_steps: Array[float] = [10.0, 16.5, 25.0]
@export var pan_speed: float = 11.0
@export var pan_bounds: Rect2 = Rect2(-7.5, -7.5, 15.0, 14.0)
@export var transition_duration: float = 0.65
const FISHING_HANDOFF_TIME: float = 0.72
const HANDOFF_ARC_LIFT: float = 1.4
## Matches Fishing3D.SPOTS opening shoulder poses for a seamless camera handoff.
const FISHING_HANDOFF_SPOTS: Dictionary = {
	"pier": Vector3(4.2, 0.8, 6.6),
	"boat": Vector3(1.0, 0.25, 21.0),
}

@export var fishing_focus: Vector3 = Vector3(4.2, -2.2, 6.4)
@export var fishing_camera_offset: Vector3 = Vector3(0.0, 0.0, 18.0)
@export var fishing_view_height: float = 9.4

## Per-tier pan bounds (x, z, w, d): each tier widens the reachable cove, quay and
## headland, always staying inside Skarra Isle (x -20..20, z -30.25..6.55).
const TIER_BOUNDS: Dictionary = {
	1: Rect2(-7.5, -7.5, 15.0, 14.0),
	2: Rect2(-10.0, -9.0, 20.0, 15.5),
	3: Rect2(-12.0, -11.0, 24.0, 17.5),
	4: Rect2(-14.0, -13.0, 28.0, 19.5),
}
## Camera bookmarks for keys 1-3: cove, Lyngvik town and the lighthouse headland.
const BOOKMARKS: Dictionary = {
	"cove": {"center": Vector2(0.0, 0.0), "yaw": 45.0, "zoom": 1},
	"town": {"center": Vector2(0.0, -11.0), "yaw": 45.0, "zoom": 1},
	"headland": {"center": Vector2(9.5, -2.0), "yaw": 45.0, "zoom": 0},
}
const BOOKMARK_ORDER: Array[String] = ["cove", "town", "headland"]

## On foot (#306) the camera walks along: closer, and steeper to look over the roofs.
const WALK_HEIGHTS: Array[float] = [6.5, 9.0, 12.5]
const WALK_PITCH := -43.0

var mode: ViewMode = ViewMode.DIORAMA
var walk_zoom: int = 1
var _follow: Node3D
var _talking: bool = false
var _talk_focus := Vector3.ZERO
var _talk_height: float = 4.4
var _yaw_before_talk: float = 45.0
var _watch_height: float = 0.0 # while watching something else than the walker
var zoom_index: int = 1
var yaw_step: int = 0
var _tier: int = 1
## Bookmarks of the branch harbor on screen (same three names); empty at home.
var _branch_bookmarks: Dictionary = {}

var _target_pan: Vector3 = Vector3.ZERO
var _current_pan: Vector3 = Vector3.ZERO
var _target_yaw_deg: float = 45.0
var _current_yaw_deg: float = 45.0
var _target_pitch_deg: float = -38.0
var _current_pitch_deg: float = -38.0
var _target_view_height: float = 15.0
var _current_view_height: float = 15.0
## Something on top of the harbor (a modal) has the player: no keys, wheel or drag.
var _input_locked: bool = false
var _dragging: bool = false
var _last_mouse_pos: Vector2 = Vector2.ZERO
var _transition_tween: Tween = null
var _transition_target: Transform3D = Transform3D.IDENTITY
var _transition_target_fov: float = 30.0
var _handoff_fog_shift: float = -1.0
var _transition_skippable: bool = false

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = fov_degrees
	camera.near = 0.5
	camera.far = 260.0
	_tier = clampi(_tier, 1, 4)
	pan_bounds = TIER_BOUNDS.get(_tier, pan_bounds)
	_target_yaw_deg = base_yaw_degrees
	_current_yaw_deg = base_yaw_degrees
	_target_view_height = zoom_steps[zoom_index]
	_current_view_height = _target_view_height
	_target_pitch_deg = _pitch_for_zoom(zoom_index)
	_current_pitch_deg = _target_pitch_deg
	_apply_diorama_transform()


func _exit_tree() -> void:
	if _transition_tween != null and _transition_tween.is_valid():
		_transition_tween.kill()
	_transition_tween = null
	_transition_skippable = false
	_handoff_fog_shift = -1.0


func _unhandled_input(event: InputEvent) -> void:
	if is_transitioning() and _transition_skippable:
		if event is InputEventKey:
			var tk := event as InputEventKey
			if tk.pressed and not tk.echo and tk.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
				skip_transition()
				get_viewport().set_input_as_handled()
				return
		elif event is InputEventMouseButton:
			var tmb := event as InputEventMouseButton
			if tmb.pressed and tmb.button_index == MOUSE_BUTTON_LEFT:
				skip_transition()
				get_viewport().set_input_as_handled()
				return
	# F (toggle_fishing_view) is handled by the harbor scene: it opens the
	# fishing spot picker and goes through SceneRouter.
	if mode != ViewMode.DIORAMA or _input_locked:
		return

	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			var bookmark := ""
			if key.physical_keycode == KEY_1:
				bookmark = "cove"
			elif key.physical_keycode == KEY_2:
				bookmark = "town"
			elif key.physical_keycode == KEY_3:
				bookmark = "headland"
			if bookmark != "" and jump_to_bookmark(bookmark):
				get_viewport().set_input_as_handled()
				return

	if event.is_action_pressed("cam_rotate_left"):
		rotate_step(-1)
	elif event.is_action_pressed("cam_rotate_right") and _follow == null: # E talks and opens doors on foot
		rotate_step(1)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			step_zoom(-1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			step_zoom(1)
		elif mb.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT] and _follow == null:
			_dragging = mb.pressed
			_last_mouse_pos = mb.position
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var delta_px := mm.position - _last_mouse_pos
		_last_mouse_pos = mm.position
		var units_per_px := _current_view_height / maxf(get_viewport().get_visible_rect().size.y, 1.0)
		_pan_by_screen_delta(Vector2(-delta_px.x, -delta_px.y) * units_per_px * 1.15)


func _process(delta: float) -> void:
	if is_transitioning():
		return
	if mode == ViewMode.DIORAMA:
		if _follow != null and is_instance_valid(_follow):
			_target_pan = _talk_focus if _talking else _follow.global_position + Vector3(0.0, 0.7, 0.0)
		var move_input := Vector2.ZERO if _input_locked or _follow != null else Vector2(
			Input.get_axis("cam_pan_left", "cam_pan_right"),
			Input.get_axis("cam_pan_up", "cam_pan_down")
		)
		if move_input.length_squared() > 0.001:
			_pan_by_screen_delta(move_input.normalized() * pan_speed * delta)

		var smooth := 1.0 - exp(-10.0 * delta)
		_target_pan = clamp_pan(_target_pan)
		_current_pan = clamp_pan(_current_pan.lerp(_target_pan, smooth))
		_current_yaw_deg = lerpf(_current_yaw_deg, _target_yaw_deg, smooth)
		_current_pitch_deg = lerpf(_current_pitch_deg, _target_pitch_deg, smooth)
		_current_view_height = lerpf(_current_view_height, _target_view_height, smooth)
		_apply_diorama_transform()


## Ends a drag too: its button-up would go to whatever is on top.
func set_input_locked(locked: bool) -> void:
	_input_locked = locked
	_dragging = false


## Walks along with a person, or lets go of them (null) and frames the harbor again.
func follow(node: Node3D) -> void:
	_follow = node
	_talking = false
	_dragging = false
	if node == null:
		_target_yaw_deg = snappedf(_target_yaw_deg - base_yaw_degrees, 90.0) + base_yaw_degrees
		_target_pan.y = 0.0
		_target_pan = clamp_pan(_target_pan)
	_target_view_height = _height_now()
	_target_pitch_deg = _pitch_for_zoom(zoom_index)


## Follows something on the move from one side, like the boats of a race. Follow
## the walker again after it; null only forgets the view.
func watch(node: Node3D, yaw_deg: float = 0.0, height: float = 0.0) -> void:
	_watch_height = height if node != null else 0.0
	if node == null:
		_target_yaw_deg = _yaw_before_talk
		return
	_yaw_before_talk = _target_yaw_deg
	follow(node)
	_target_yaw_deg = _current_yaw_deg + wrapf(yaw_deg - _current_yaw_deg, -180.0, 180.0)


func is_following() -> bool:
	return _follow != null


## Cuts to two people who talk, and back. `shot` is what SightLine.two_shot() found:
## {yaw, pitch, height, focus}. A cut, because a camera that swings there would fly
## through the houses in between.
func set_talking(on: bool, shot: Dictionary = {}) -> void:
	if _follow == null or _talking == on:
		return
	_talking = on
	if on:
		_talk_focus = shot["focus"]
		_talk_height = float(shot["height"])
		_yaw_before_talk = _target_yaw_deg
		_target_yaw_deg = float(shot["yaw"])
		_target_pitch_deg = float(shot["pitch"])
		_target_pan = _talk_focus
	else:
		_target_yaw_deg = _yaw_before_talk
		_target_pitch_deg = WALK_PITCH
		_target_pan = _follow.global_position + Vector3(0.0, 0.7, 0.0)
	_target_view_height = _height_now()
	_current_yaw_deg = _target_yaw_deg
	_current_pitch_deg = _target_pitch_deg
	_current_view_height = _target_view_height
	_current_pan = _target_pan
	if mode == ViewMode.DIORAMA:
		_apply_diorama_transform()


func _height_now() -> float:
	if _follow == null:
		return zoom_steps[zoom_index]
	if _watch_height > 0.0:
		return _watch_height
	return _talk_height if _talking else WALK_HEIGHTS[walk_zoom]


func rotate_step(direction: int) -> void:
	if mode != ViewMode.DIORAMA or _talking:
		return
	yaw_step = posmod(yaw_step + direction, 4)
	_target_yaw_deg += float(direction) * 90.0
	yaw_step_changed.emit(yaw_step, get_canonical_yaw_degrees())


func step_zoom(delta_step: int) -> void:
	if mode != ViewMode.DIORAMA:
		return
	if _follow != null:
		walk_zoom = clampi(walk_zoom + delta_step, 0, WALK_HEIGHTS.size() - 1)
		_target_view_height = _height_now()
		zoom_step_changed.emit(walk_zoom, _target_view_height)
		return
	var next_index := clampi(zoom_index + delta_step, 0, zoom_steps.size() - 1)
	if next_index == zoom_index:
		return
	zoom_index = next_index
	_target_view_height = zoom_steps[zoom_index]
	_target_pitch_deg = _pitch_for_zoom(zoom_index)
	zoom_step_changed.emit(zoom_index, _target_view_height)


func toggle_view_mode() -> void:
	if mode == ViewMode.DIORAMA:
		set_view_mode(ViewMode.FISHING)
	else:
		set_view_mode(ViewMode.DIORAMA)


func set_view_mode(next_mode: ViewMode, instant: bool = false) -> void:
	if next_mode == mode and not instant:
		return
	mode = next_mode
	_dragging = false
	_transition_skippable = false
	_handoff_fog_shift = -1.0
	if _transition_tween != null and _transition_tween.is_valid():
		_transition_tween.kill()
	_transition_tween = null

	var target_transform: Transform3D
	if mode == ViewMode.FISHING:
		var eye := fishing_focus + fishing_camera_offset.normalized() * _distance_for_height(fishing_view_height)
		target_transform = Transform3D(Basis.IDENTITY, eye).looking_at(fishing_focus, Vector3.UP)
	else:
		_target_pan = clamp_pan(_target_pan)
		_current_pan = clamp_pan(_current_pan)
		_current_view_height = _target_view_height
		camera.fov = fov_degrees
		target_transform = _compute_diorama_transform(_target_pan, _target_yaw_deg, _target_pitch_deg, _target_view_height)

	_transition_target = target_transform
	_transition_target_fov = camera.fov
	if instant:
		camera.global_transform = target_transform
	else:
		_transition_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_transition_tween.tween_property(camera, "global_transform", target_transform, transition_duration)

	view_mode_changed.emit(mode)


## Exact final frame of FishingView._cam_base for the given spot.
func fishing_handoff_transform(spot: String = "pier") -> Transform3D:
	var angler_pos: Vector3 = FISHING_HANDOFF_SPOTS.get(spot, FISHING_HANDOFF_SPOTS["pier"])
	var base := Transform3D(Basis.IDENTITY, angler_pos)
	var eye := base * Vector3(2.2, 4.45, -3.4)
	var focus := base * Vector3(-0.35, -0.55, 10.0)
	return Transform3D(Basis.IDENTITY, eye).looking_at(focus, Vector3.UP)


func fishing_handoff_focus(spot: String = "pier") -> Vector3:
	var angler_pos: Vector3 = FISHING_HANDOFF_SPOTS.get(spot, FISHING_HANDOFF_SPOTS["pier"])
	var base := Transform3D(Basis.IDENTITY, angler_pos)
	return base * Vector3(-0.35, -0.55, 10.0)


func diorama_handoff_focus() -> Vector3:
	return clamp_pan(_target_pan)


func current_look_point() -> Vector3:
	var dist := maxf(camera.global_transform.origin.distance_to(_current_pan), 1.0)
	return camera.global_transform.origin + (-camera.global_transform.basis.z).normalized() * dist


func diorama_handoff_transform() -> Transform3D:
	_target_pan = clamp_pan(_target_pan)
	_current_pan = _target_pan
	_current_yaw_deg = _target_yaw_deg
	_current_pitch_deg = _target_pitch_deg
	_current_view_height = _target_view_height
	return _compute_diorama_transform(_target_pan, _target_yaw_deg, _target_pitch_deg, _target_view_height)


func snap_to_transform(xf: Transform3D, p_fov: float = -1.0) -> void:
	if _transition_tween != null and _transition_tween.is_valid():
		_transition_tween.kill()
	_transition_tween = null
	_transition_skippable = false
	_handoff_fog_shift = -1.0
	_transition_target = xf
	camera.global_transform = xf
	if p_fov > 0.0:
		camera.fov = p_fov
	_transition_target_fov = camera.fov


## Leaves FISHING without snapping the camera away from the fishing shot.
func begin_diorama_handoff(from_xf: Transform3D) -> void:
	mode = ViewMode.DIORAMA
	_dragging = false
	snap_to_transform(from_xf)
	view_mode_changed.emit(mode)


func is_transitioning() -> bool:
	return _transition_tween != null and _transition_tween.is_valid() and _transition_tween.is_running()


func skip_transition() -> void:
	if not is_transitioning():
		return
	if _transition_tween != null and _transition_tween.is_valid():
		_transition_tween.kill()
	_transition_tween = null
	_transition_skippable = false
	_handoff_fog_shift = -1.0
	camera.global_transform = _transition_target
	camera.fov = _transition_target_fov
	_emit_transition_completed.call_deferred(mode)


func _emit_transition_completed(completed_mode: ViewMode) -> void:
	transition_completed.emit(completed_mode)


## Smooth, skippable POV-to-POV camera swoop interpolating eye position (with a
## gentle arc), look target, FOV and optional fog shift without basis warping.
func glide_pov(from_xf: Transform3D, from_look: Vector3, from_fov: float, to_xf: Transform3D, to_look: Vector3, to_fov: float, duration: float = FISHING_HANDOFF_TIME, arc_lift: float = HANDOFF_ARC_LIFT, from_fog: float = -1.0, to_fog: float = -1.0) -> void:
	if _transition_tween != null and _transition_tween.is_valid():
		_transition_tween.kill()
	_transition_tween = null
	_dragging = false
	_transition_target = to_xf
	_transition_target_fov = to_fov
	camera.global_transform = from_xf
	camera.fov = from_fov
	if duration <= 0.0:
		_transition_skippable = false
		_handoff_fog_shift = -1.0
		camera.global_transform = to_xf
		camera.fov = to_fov
		transition_completed.emit(mode)
		return
	_transition_skippable = true
	if from_fog >= 0.0 and to_fog >= 0.0:
		_handoff_fog_shift = from_fog
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_transition_tween = tw
	var fallback_dir := (-to_xf.basis.z).normalized()
	tw.tween_method(func(u: float) -> void:
		var pos := from_xf.origin.lerp(to_xf.origin, u) + Vector3(0.0, sin(u * PI) * arc_lift, 0.0)
		var look := from_look.lerp(to_look, u)
		var dir := look - pos
		if dir.length_squared() < 0.0001:
			dir = fallback_dir
		var up := Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) <= 0.995 else Vector3.FORWARD
		camera.global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(pos + dir, up)
		camera.fov = lerpf(from_fov, to_fov, u)
		if from_fog >= 0.0 and to_fog >= 0.0:
			_handoff_fog_shift = lerpf(from_fog, to_fog, u)
	, 0.0, 1.0, duration)
	tw.finished.connect(func() -> void:
		if _transition_tween != tw:
			return
		_transition_tween = null
		_transition_skippable = false
		_handoff_fog_shift = -1.0
		camera.global_transform = to_xf
		camera.fov = to_fov
		transition_completed.emit(mode)
	)
	await transition_completed


## Smooth, skippable camera glide kept for backwards compatibility.
func glide_handoff(target_xf: Transform3D, duration: float = FISHING_HANDOFF_TIME) -> void:
	var from_xf := camera.global_transform
	var dist := maxf(from_xf.origin.distance_to(target_xf.origin), 10.0)
	var from_look := from_xf.origin + (-from_xf.basis.z).normalized() * dist
	var to_look := target_xf.origin + (-target_xf.basis.z).normalized() * dist
	await glide_pov(from_xf, from_look, camera.fov, target_xf, to_look, camera.fov, duration, HANDOFF_ARC_LIFT)


func get_canonical_yaw_degrees() -> float:
	return fposmod(base_yaw_degrees + float(yaw_step) * 90.0, 360.0)


func _pan_by_screen_delta(screen_delta: Vector2) -> void:
	var yaw_rad := deg_to_rad(_current_yaw_deg)
	var right := Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))
	var forward := Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad))
	_target_pan = clamp_pan(_target_pan + right * screen_delta.x - forward * screen_delta.y)


func clamp_pan(pan: Vector3) -> Vector3:
	if _follow != null:
		return pan
	return Vector3(
		clampf(pan.x, pan_bounds.position.x, pan_bounds.end.x),
		pan.y,
		clampf(pan.z, pan_bounds.position.y, pan_bounds.end.y))


func set_tier(tier: int, instant: bool = false) -> void:
	var t := clampi(tier, 1, 4)
	if not TIER_BOUNDS.has(t):
		return
	_tier = t
	pan_bounds = TIER_BOUNDS[t]
	_target_pan = clamp_pan(_target_pan)
	_current_pan = clamp_pan(_current_pan)
	if instant and mode == ViewMode.DIORAMA:
		_apply_diorama_transform()


## Frames a branch harbor: its own pan bounds, and keys 1-3 go to the quay,
## its landmark and the ferry stage.
func enter_branch(bounds: Rect2, landmark: Vector2, landmark_zoom: int, ferry: Vector2) -> void:
	_branch_bookmarks = {
		"cove": {"center": Vector2.ZERO, "yaw": 45.0, "zoom": 1},
		"town": {"center": landmark, "yaw": 45.0, "zoom": landmark_zoom},
		"headland": {"center": ferry, "yaw": 45.0, "zoom": 1},
	}
	pan_bounds = bounds
	_snap_to_bookmark("cove")


## Back to Skarra Cove at its current tier.
func enter_home(tier: int) -> void:
	_branch_bookmarks = {}
	set_tier(tier, true)
	_snap_to_bookmark("cove")


## Harbors change behind the fade, so the camera must not glide across.
func _snap_to_bookmark(bookmark_name: String) -> void:
	jump_to_bookmark(bookmark_name)
	_current_pan = _target_pan
	_current_yaw_deg = _target_yaw_deg
	_current_pitch_deg = _target_pitch_deg
	_current_view_height = _target_view_height
	if mode == ViewMode.DIORAMA:
		_apply_diorama_transform()


func _bookmark_data(bookmark_name: String) -> Dictionary:
	var all: Dictionary = BOOKMARKS if _branch_bookmarks.is_empty() else _branch_bookmarks
	return all.get(bookmark_name, {})


func get_tier() -> int:
	return _tier


func get_pan_bounds() -> Rect2:
	return pan_bounds


func get_pan_target() -> Vector3:
	return _target_pan


func get_pan_current() -> Vector3:
	return _current_pan


func get_bookmark_names() -> Array[String]:
	return BOOKMARK_ORDER.duplicate()


func get_bookmark(bookmark_name: String) -> Dictionary:
	var data := _bookmark_data(bookmark_name)
	if data.is_empty():
		return {}
	var center: Vector2 = data["center"]
	return {
		"name": bookmark_name,
		"center": center,
		"pan": Vector3(center.x, 0.0, center.y),
		"yaw": float(data["yaw"]),
		"zoom": int(data["zoom"]),
	}


## Smoothly pans, turns and zooms to a named bookmark; pan stays inside the tier bounds.
func jump_to_bookmark(bookmark_name: String) -> bool:
	var data := _bookmark_data(bookmark_name)
	if data.is_empty():
		return false
	if _follow != null:
		follow(null)
		follow_dropped.emit()
	var center: Vector2 = data["center"]
	_target_pan = clamp_pan(Vector3(center.x, 0.0, center.y))
	var target_yaw := float(data["yaw"])
	yaw_step = posmod(int(round((target_yaw - base_yaw_degrees) / 90.0)), 4)
	_target_yaw_deg = base_yaw_degrees + float(yaw_step) * 90.0
	zoom_index = clampi(int(data["zoom"]), 0, zoom_steps.size() - 1)
	_target_view_height = zoom_steps[zoom_index]
	_target_pitch_deg = _pitch_for_zoom(zoom_index)
	yaw_step_changed.emit(yaw_step, get_canonical_yaw_degrees())
	zoom_step_changed.emit(zoom_index, _target_view_height)
	return true


## Tier finished: widen the bounds and focus the cove for the reveal moment.
func play_tier_reveal(tier: int) -> void:
	set_tier(tier, false)
	jump_to_bookmark("cove")


func get_yaw() -> float:
	return _current_yaw_deg


func get_pitch() -> float:
	return _current_pitch_deg


## Glides the view from above over to a spot.
func look_at_spot(at: Vector2) -> void:
	_target_pan = clamp_pan(Vector3(at.x, _target_pan.y, at.y))


func get_view_height() -> float:
	return _current_view_height


func _pitch_for_zoom(index: int) -> float:
	if _follow != null:
		return WALK_PITCH
	if zoom_steps.size() <= 1:
		return pitch_degrees
	var t := float(index) / float(zoom_steps.size() - 1)
	return lerpf(pitch_near_degrees, pitch_far_degrees, t)


func _distance_for_height(view_height: float) -> float:
	return view_height / (2.0 * tan(deg_to_rad(fov_degrees) * 0.5))


## How much farther the camera stands than at the middle zoom. The fog starts
## that much later, so bad weather is as thick zoomed out as in the usual view.
func fog_shift() -> float:
	if _handoff_fog_shift >= 0.0:
		return _handoff_fog_shift
	if mode != ViewMode.DIORAMA or not is_processing(): # fishing, or a cutscene has the camera
		return 0.0
	return fog_shift_for(_current_view_height)


func fog_shift_for(view_height: float) -> float:
	return maxf(0.0, _distance_for_height(view_height) - _distance_for_height(zoom_steps[1]))


func _apply_diorama_transform() -> void:
	if _transition_tween != null and _transition_tween.is_running():
		return
	camera.global_transform = _compute_diorama_transform(_current_pan, _current_yaw_deg, _current_pitch_deg, _current_view_height)


func _compute_diorama_transform(focus: Vector3, yaw_deg: float, pitch_deg: float, view_height: float) -> Transform3D:
	var rot := Basis.from_euler(Vector3(deg_to_rad(pitch_deg), deg_to_rad(yaw_deg), 0.0))
	var offset := rot * Vector3(0.0, 0.0, _distance_for_height(view_height))
	var eye := focus + offset
	return Transform3D(Basis.IDENTITY, eye).looking_at(focus, Vector3.UP)

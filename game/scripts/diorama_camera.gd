class_name DioramaCamera
extends Node3D
## Orthographic diorama camera with bounded pan, 3 zoom steps, 90-degree rotation,
## and smooth transition to the side-on fishing water cross-section view.

signal view_mode_changed(mode: ViewMode)
signal zoom_step_changed(step_index: int, ortho_size: float)
signal yaw_step_changed(step_index: int, yaw_degrees: float)

enum ViewMode {
	DIORAMA,
	FISHING,
}

@export var pitch_degrees: float = -30.0
@export var base_yaw_degrees: float = 45.0
@export var camera_distance: float = 26.0
@export var zoom_steps: Array[float] = [11.0, 16.0, 22.0]
@export var pan_speed: float = 11.0
@export var pan_bounds: Rect2 = Rect2(-7.5, -7.5, 15.0, 15.0)
@export var transition_duration: float = 0.65

@export var fishing_focus: Vector3 = Vector3(4.2, -2.2, 6.4)
@export var fishing_camera_offset: Vector3 = Vector3(0.0, 0.0, 18.0)
@export var fishing_ortho_size: float = 9.4

var mode: ViewMode = ViewMode.DIORAMA
var zoom_index: int = 1
var yaw_step: int = 0

var _target_pan: Vector3 = Vector3.ZERO
var _current_pan: Vector3 = Vector3.ZERO
var _target_yaw_deg: float = 45.0
var _current_yaw_deg: float = 45.0
var _target_pitch_deg: float = -30.0
var _current_pitch_deg: float = -30.0
var _target_ortho_size: float = 16.0
var _dragging: bool = false
var _last_mouse_pos: Vector2 = Vector2.ZERO
var _transition_tween: Tween = null

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.1
	camera.far = 140.0
	_target_yaw_deg = base_yaw_degrees
	_current_yaw_deg = base_yaw_degrees
	_target_pitch_deg = pitch_degrees
	_current_pitch_deg = pitch_degrees
	_target_ortho_size = zoom_steps[zoom_index]
	camera.size = _target_ortho_size
	_apply_diorama_transform()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fishing_view"):
		toggle_view_mode()
		return

	if mode != ViewMode.DIORAMA:
		return

	if event.is_action_pressed("cam_rotate_left"):
		rotate_step(-1)
	elif event.is_action_pressed("cam_rotate_right"):
		rotate_step(1)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			step_zoom(-1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			step_zoom(1)
		elif mb.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			_dragging = mb.pressed
			_last_mouse_pos = mb.position
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var delta_px := mm.position - _last_mouse_pos
		_last_mouse_pos = mm.position
		var units_per_px := camera.size / maxf(get_viewport().get_visible_rect().size.y, 1.0)
		_pan_by_screen_delta(Vector2(-delta_px.x, -delta_px.y) * units_per_px * 1.15)


func _process(delta: float) -> void:
	if mode == ViewMode.DIORAMA:
		var move_input := Vector2(
			Input.get_axis("cam_pan_left", "cam_pan_right"),
			Input.get_axis("cam_pan_up", "cam_pan_down")
		)
		if move_input.length_squared() > 0.001:
			_pan_by_screen_delta(move_input.normalized() * pan_speed * delta)

		var smooth := 1.0 - exp(-10.0 * delta)
		_current_pan = _current_pan.lerp(_target_pan, smooth)
		_current_yaw_deg = lerpf(_current_yaw_deg, _target_yaw_deg, smooth)
		_current_pitch_deg = lerpf(_current_pitch_deg, _target_pitch_deg, smooth)
		camera.size = lerpf(camera.size, _target_ortho_size, smooth)
		_apply_diorama_transform()


func rotate_step(direction: int) -> void:
	if mode != ViewMode.DIORAMA:
		return
	yaw_step = posmod(yaw_step + direction, 4)
	_target_yaw_deg += float(direction) * 90.0
	yaw_step_changed.emit(yaw_step, get_canonical_yaw_degrees())


func step_zoom(delta_step: int) -> void:
	if mode != ViewMode.DIORAMA:
		return
	var next_index := clampi(zoom_index + delta_step, 0, zoom_steps.size() - 1)
	if next_index == zoom_index:
		return
	zoom_index = next_index
	_target_ortho_size = zoom_steps[zoom_index]
	zoom_step_changed.emit(zoom_index, _target_ortho_size)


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
	if _transition_tween != null and _transition_tween.is_valid():
		_transition_tween.kill()

	var target_transform: Transform3D
	var target_size: float
	if mode == ViewMode.FISHING:
		var eye := fishing_focus + fishing_camera_offset
		target_transform = Transform3D(Basis.IDENTITY, eye).looking_at(fishing_focus, Vector3.UP)
		target_size = fishing_ortho_size
	else:
		target_transform = _compute_diorama_transform(_target_pan, _target_yaw_deg, _target_pitch_deg)
		target_size = _target_ortho_size

	if instant:
		camera.global_transform = target_transform
		camera.size = target_size
	else:
		_transition_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_transition_tween.tween_property(camera, "global_transform", target_transform, transition_duration)
		_transition_tween.tween_property(camera, "size", target_size, transition_duration)

	view_mode_changed.emit(mode)


func get_canonical_yaw_degrees() -> float:
	return fposmod(base_yaw_degrees + float(yaw_step) * 90.0, 360.0)


func _pan_by_screen_delta(screen_delta: Vector2) -> void:
	var yaw_rad := deg_to_rad(_current_yaw_deg)
	var right := Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))
	var forward := Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad))
	_target_pan += right * screen_delta.x - forward * screen_delta.y
	_target_pan.x = clampf(_target_pan.x, pan_bounds.position.x, pan_bounds.end.x)
	_target_pan.z = clampf(_target_pan.z, pan_bounds.position.y, pan_bounds.end.y)


func _apply_diorama_transform() -> void:
	camera.global_transform = _compute_diorama_transform(_current_pan, _current_yaw_deg, _current_pitch_deg)


func _compute_diorama_transform(focus: Vector3, yaw_deg: float, pitch_deg: float) -> Transform3D:
	var rot := Basis.from_euler(Vector3(deg_to_rad(pitch_deg), deg_to_rad(yaw_deg), 0.0))
	var offset := rot * Vector3(0.0, 0.0, camera_distance)
	var eye := focus + offset
	return Transform3D(Basis.IDENTITY, eye).looking_at(focus, Vector3.UP)

class_name Walker
extends Node3D
## The player on foot (#306). Walks where the keys point or along a route to a
## clicked spot, slides along walls and never leaves the WalkMap.

const WALK_SPEED := 2.3 # metres a second for a body of scale 1
const RUN_SPEED := 4.1
const TURN_RATE := 14.0
const PACE := 9.0 # how fast the speed itself changes

var map: WalkMap
var velocity := Vector2.ZERO

var _model: Node3D
var _shadow: Node3D
var _anim: CharacterAnimator
var _marker: MeshInstance3D
var _route := PackedVector2Array()
var _arrived: Callable = Callable()
var _run_route: bool = false
var _look := ""
var _state := "Idle"


## Bodies are drawn larger on the pier, where the rooms are, than among the houses.
static func body_scale(x: float, z: float) -> float:
	var up := smoothstep(-6.2, -10.2, z)
	var out := smoothstep(11.6, 13.2, absf(x))
	return lerpf(1.5, 1.02, maxf(up, out))


func setup(p_map: WalkMap, look: String) -> void:
	map = p_map
	_shadow = HarborArt.blob_shadow(0.32, 0.42)
	add_child(_shadow)
	_marker = _make_marker()
	add_child(_marker)
	set_look(look)


func set_look(look: String) -> void:
	if look == _look:
		return
	_look = look
	if _model != null:
		_model.queue_free()
	_model = HarborArt.model("mini-characters", look, 1.0)
	add_child(_model)
	_anim = CharacterAnimator.attach(_model, 41)


func place(at: Vector2, yaw: float = 0.0) -> void:
	stop()
	var p := map.nearest_stand(at.x, at.y, 6.0)
	if p == Vector2.INF:
		p = at
	position = Vector3(p.x, map.floor_at(p.x, p.y), p.y)
	rotation.y = yaw
	scale = Vector3.ONE * body_scale(p.x, p.y)


func spot() -> Vector2:
	return Vector2(position.x, position.z)


func is_moving() -> bool:
	return velocity.length() > 0.15


func is_on_route() -> bool:
	return not _route.is_empty()


## Walks to a place and then calls back. False when there is no way.
func go_to(to: Vector2, arrived: Callable = Callable(), run: bool = false) -> bool:
	_route = map.route(spot(), to)
	_arrived = arrived
	_run_route = run
	return not _route.is_empty()


func stop() -> void:
	_route.clear()
	_arrived = Callable()
	velocity = Vector2.ZERO
	_state = "Idle"
	if _anim != null:
		_anim.set_state("Idle")


func face(at: Vector2) -> void:
	var d := at - spot()
	if d.length() > 0.05:
		rotation.y = atan2(d.x, d.y)


func set_frozen(on: bool) -> void:
	if _anim != null:
		_anim.set_frozen(on)


## The arrow over the head, put away while the two of you talk.
func show_marker(on: bool) -> void:
	_marker.visible = on


func pick_up() -> void:
	if _anim != null:
		_anim.trigger_oneshot("PickUp", "Idle")


func celebrate() -> void:
	if _anim != null:
		_anim.set_state("Celebrate")


## One frame. `want` is the direction asked for by the keys, in world x and z.
func step(delta: float, want: Vector2, run: bool) -> void:
	if want.length_squared() > 0.01:
		_route.clear()
		_arrived = Callable()
	elif not _route.is_empty():
		run = _run_route
		want = _route[0] - spot()
		if want.length() < (0.12 if _route.size() == 1 else 0.3):
			_route.remove_at(0)
			if _route.is_empty():
				var then := _arrived
				stop()
				if then.is_valid():
					then.call()
				return
			want = _route[0] - spot()
	var body := body_scale(position.x, position.z)
	var top := (RUN_SPEED if run else WALK_SPEED) * body
	if not _route.is_empty():
		velocity = want.normalized() * minf(top, want.length() / maxf(delta, 0.0001)) # never past the way point
	else:
		velocity = velocity.lerp(want.limit_length(1.0) * top, 1.0 - exp(-PACE * delta))
	_move(velocity * delta)
	if velocity.length() > 0.2:
		rotation.y = lerp_angle(rotation.y, atan2(velocity.x, velocity.y), 1.0 - exp(-TURN_RATE * delta))
	scale = Vector3.ONE * lerpf(scale.x, body, 1.0 - exp(-6.0 * delta))
	position.y = lerpf(position.y, map.floor_at(position.x, position.z), 1.0 - exp(-18.0 * delta))
	if _anim != null:
		var state := "Idle"
		if velocity.length() > 0.2:
			state = "Sprint" if run else "Walk"
		if state != _state:
			_state = state
			_anim.set_state(state)


## Led round in a ring: walks to where the dance is this frame.
func dance_to(at: Vector2, yaw: float, delta: float) -> void:
	var p := spot().move_toward(at, RUN_SPEED * delta)
	position = Vector3(p.x, lerpf(position.y, map.floor_at(p.x, p.y), 1.0 - exp(-18.0 * delta)), p.y)
	rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-TURN_RATE * delta))
	if _state != "Walk":
		_state = "Walk"
		_anim.set_state(_state)


## Straight on, or along the wall when the way is blocked.
func _move(by: Vector2) -> void:
	var left := by.length()
	while left > 0.0001: # small steps, so a slow frame cannot jump a wall
		var part := by.normalized() * minf(left, 0.12)
		left -= 0.12
		var p := spot()
		if map.can_stand(p.x + part.x, p.y + part.y):
			p += part
		elif map.can_stand(p.x + part.x, p.y) and absf(part.x) > 0.001:
			p.x += part.x
		elif map.can_stand(p.x, p.y + part.y) and absf(part.y) > 0.001:
			p.y += part.y
		else:
			if not _route.is_empty():
				stop()
			velocity = Vector2.ZERO
			return
		position.x = p.x
		position.z = p.y


## A small arrow over the head that shows through houses, so you never lose yourself.
func _make_marker() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = "YouMarker"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.1
	cone.bottom_radius = 0.0
	cone.height = 0.16
	cone.radial_segments = 4
	cone.rings = 0
	m.mesh = cone
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = HarborArt.CREAM
	mat.no_depth_test = true
	mat.disable_fog = true
	mat.render_priority = 20
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = Vector3(0.0, 1.12, 0.0)
	return m

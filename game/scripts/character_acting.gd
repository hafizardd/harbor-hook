class_name CharacterActing
extends Node
## Plays a feeling on a person from CharacterLook: a face that blinks and talks, and
## a body that hops, slumps, shrugs or crosses its arms. Sits on the model next to
## its CharacterAnimator and only works while somebody talks; rest() gives the plain
## face and the everyday animation back.

const EASE := 7.0 # how fast a pose comes and goes
const MOUTH_STEP := 0.085
const BLINK := 0.12
## Arms are given as [lift, forward] in degrees: lift 0 is level, forward 90 points ahead.
const ARMS_DOWN := Vector2(-45.0, 0.0)

var mood := "calm"
var leads := false # speaks, and does not just listen
## Says whether the voice is heard right now.
var voice: Callable
var still := false # reduced motion: the pose, without the movement

var _model: Node3D
var _body: MeshInstance3D
var _plain: Mesh
var _look := ""
var _anim: CharacterAnimator
var _on := false
var _t := 0.0
var _weight := 0.0
var _blink_t := 2.0
var _mouth := 0
var _mouth_t := 0.0
var _rest_in := 0.0
var _had_lod := true
var _was_frozen := false
var _shown := ""
var _pose: Dictionary = {} # part -> eased value
var _rng := RandomNumberGenerator.new()


## The acting of a model, made on first use. Null for anything but a person with a look.
static func of(node: Node) -> CharacterActing:
	if node == null:
		return null
	var body := node.find_child("body-mesh", true, false) as MeshInstance3D
	if body == null or not body.has_meta("look_id"):
		return null
	var host := body.get_meta("person").get_ref() as Node3D
	var found := host.get_node_or_null("CharacterActing") as CharacterActing
	if found != null:
		return found
	var made := CharacterActing.new()
	made.name = "CharacterActing"
	made._model = host
	made._body = body
	made._plain = body.mesh
	made._look = str(body.get_meta("look_id"))
	made._anim = CharacterAnimator.attach(host)
	made.process_priority = 5 # before the animator puts the pose on the bones
	made._rng.seed = hash(made._look)
	made.set_process(false)
	host.add_child(made)
	return made


func is_acting() -> bool:
	return _on


func feel(p_mood: String, p_leads: bool) -> void:
	mood = p_mood if p_mood in Mood.ALL else "calm"
	leads = p_leads
	_rest_in = 0.0
	_t = 0.0
	_blink_t = _rng.randf_range(0.8, 2.6)
	_on = true
	if not is_processing(): # not still fading out of the last one
		_was_frozen = _anim.is_frozen()
		_had_lod = _anim.is_lod_enabled()
		_anim.set_frozen(false)
		_anim.set_lod_enabled(false)
		set_process(true)
	_show_face()


## A feeling that passes by itself, for a moment without words.
func flash(p_mood: String, seconds: float) -> void:
	feel(p_mood, true)
	_rest_in = seconds


## Back to everyday life, softly.
func rest() -> void:
	_on = false


func _finish() -> void:
	set_process(false)
	_pose.clear()
	_shown = ""
	_mouth = 0
	_body.mesh = _plain
	_model.position.y = 0.0
	for bone: String in ["head", "torso"]:
		_anim.set_procedural_offset(bone, Vector3.ZERO)
	_anim.limb_blends.clear()
	_anim.set_lod_enabled(_had_lod)
	if _was_frozen:
		_anim.set_frozen(true)


func _process(delta: float) -> void:
	_t += delta
	if _rest_in > 0.0:
		_rest_in -= delta
		if _rest_in <= 0.0:
			_on = false
	_weight = move_toward(_weight, 1.0 if _on else 0.0, delta * 4.0)
	if not _on and _weight <= 0.0:
		_finish()
		return
	var heard := leads and _on and voice.is_valid() and bool(voice.call())
	_mouth_t -= delta
	if _mouth_t <= 0.0:
		_mouth_t = MOUTH_STEP
		_mouth = (_mouth + 1 + _rng.randi() % 2) % 3 if heard else 0
	_blink_t -= delta
	if _blink_t < -BLINK:
		_blink_t = _rng.randf_range(1.8, 4.5)
	_show_face()
	_move(delta, heard)


func _show_face() -> void:
	var key := "%s|%d|%d" % [mood, int(_blink_t < 0.0), _mouth]
	if key != _shown:
		_shown = key
		_body.mesh = CharacterLook.face_mesh(_look, mood, _blink_t < 0.0, _mouth)


# --- Body ---

func _move(delta: float, heard: bool) -> void:
	var busy := _anim.current_state() not in ["Idle", "Sit"]
	var want := _body_of(mood, 0.35 if still else _t, heard and not still)
	var size := (1.0 if leads else 0.55) * (0.35 if busy else 1.0)
	var k := 1.0 - exp(-EASE * delta * (2.0 if mood in ["surprised", "angry", "laugh"] else 1.0))
	for part: String in ["head", "torso"]:
		_pose[part] = (_pose.get(part, Vector3.ZERO) as Vector3).lerp(want.get(part, Vector3.ZERO) as Vector3 * size, k)
		_anim.set_procedural_offset(part, _pose[part] * _weight)
	for side: String in ["left", "right"]:
		var goal: Vector2 = want.get(side, ARMS_DOWN)
		_pose[side] = (_pose.get(side, ARMS_DOWN) as Vector2).lerp(ARMS_DOWN.lerp(goal, 1.0 if leads else 0.6), k)
		var arm: Vector2 = _pose[side]
		var way := -1.0 if side == "left" else 1.0
		var turn := Quaternion.from_euler(Vector3(0.0, deg_to_rad(arm.y) * way, deg_to_rad(arm.x) * -way))
		_anim.limb_blends["arm-" + side] = [turn, 0.0 if busy else _weight]
	_model.position.y = 0.0 if still or busy else float(want.get("hop", 0.0)) * size * _weight


## Where head, torso and arms go `t` seconds into a feeling. Head and torso in radians:
## x bows, y turns, z tilts.
static func _body_of(feeling: String, t: float, heard: bool) -> Dictionary:
	var beat := sin(t * 5.2) if heard else 0.0 # the hands talk along
	var slow := sin(t * 1.5)
	match feeling:
		"happy":
			return {
				"hop": absf(sin(t * 8.0)) * 0.055 if t < 0.79 else 0.0,
				"head": Vector3(-0.06 + 0.05 * beat, 0.08 * slow, 0.07 * sin(t * 2.4)), "torso": Vector3(-0.04, 0.0, 0.05 * sin(t * 2.4)),
				"left": Vector2(20.0, 25.0) if t < 0.8 else Vector2(-22.0 + 10.0 * beat, 30.0),
				"right": Vector2(20.0, 25.0) if t < 0.8 else Vector2(-14.0 - 12.0 * beat, 38.0),
			}
		"laugh":
			var shake := sin(t * 17.0) * exp(-0.5 * t)
			return {
				"hop": absf(shake) * 0.025, "head": Vector3(-0.24 + 0.07 * shake, 0.0, 0.08 * slow), "torso": Vector3(-0.10 + 0.07 * shake, 0.0, 0.0),
				"left": Vector2(-30.0, 85.0), "right": Vector2(-22.0 + 6.0 * shake, 88.0),
			}
		"sad":
			return {
				"head": Vector3(0.10, 0.10 * slow, 0.09), "torso": Vector3(0.12, 0.0, 0.02 * slow),
				"left": Vector2(-74.0, 12.0), "right": Vector2(-74.0 + 8.0 * maxf(0.0, beat), 14.0),
			}
		"worried":
			var rub := sin(t * 6.0) * 7.0
			return {
				"head": Vector3(0.08, 0.14 * sin(t * 2.1), 0.08), "torso": Vector3(0.09, 0.05 * slow, 0.0),
				"left": Vector2(-20.0 + rub, 92.0), "right": Vector2(-20.0 - rub, 92.0),
			}
		"angry":
			return {
				"hop": maxf(0.0, sin(t * 11.0)) * 0.04 if t < 0.28 else 0.0,
				"head": Vector3(0.05, 0.05 * beat, 0.0), "torso": Vector3(0.17, 0.0, 0.0),
				"left": Vector2(-62.0, 0.0), "right": Vector2(8.0 + 24.0 * sin(t * 11.0), 72.0) if heard else Vector2(-62.0, 0.0),
			}
		"surprised":
			if t < 0.55:
				return {
					"hop": sin(t / 0.55 * PI) * 0.09, "head": Vector3(-0.16, 0.0, 0.0), "torso": Vector3(-0.20, 0.0, 0.0),
					"left": Vector2(34.0, 30.0), "right": Vector2(34.0, 30.0),
				}
			return {
				"head": Vector3(-0.06, 0.05 * slow, 0.06), "torso": Vector3(-0.06, 0.0, 0.0),
				"left": Vector2(-18.0 + 8.0 * beat, 42.0), "right": Vector2(-10.0 - 10.0 * beat, 48.0),
			}
		"thinking":
			return {
				"head": Vector3(-0.07, 0.16 + 0.06 * slow, 0.15), "torso": Vector3(0.0, 0.06, 0.0),
				"left": Vector2(-36.0, 72.0), "right": Vector2(4.0 + 4.0 * sin(t * 3.0), 102.0),
			}
		"smug":
			return {
				"head": Vector3(-0.13, 0.10 * slow, -0.10), "torso": Vector3(-0.09, 0.0, 0.04 * slow),
				"left": Vector2(-22.0, 98.0), "right": Vector2(-10.0 + 10.0 * maxf(0.0, beat), 98.0),
			}
		"tender":
			return {
				"head": Vector3(0.07, 0.05 * slow, 0.15), "torso": Vector3(0.05, 0.0, 0.04 * slow),
				"left": Vector2(-50.0, 20.0), "right": Vector2(-20.0, 104.0),
			}
		"determined":
			return {
				"head": Vector3(0.10 * sin(t * 7.0) * exp(-1.6 * t), 0.0, 0.0), "torso": Vector3(-0.05 + 0.03 * beat, 0.0, 0.0),
				"left": Vector2(-58.0, 0.0), "right": Vector2((28.0 if t < 0.5 else -4.0) + 10.0 * beat, 78.0),
			}
	return {
		"head": Vector3(0.05 * beat, 0.07 * slow, 0.0), "torso": Vector3.ZERO,
		"left": Vector2(-45.0, 8.0), "right": Vector2(-20.0 + 12.0 * beat, 50.0) if heard else ARMS_DOWN,
	}

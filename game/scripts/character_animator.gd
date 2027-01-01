class_name CharacterAnimator
extends Node
## State-machine character animator for CC0 Kenney Mini Characters (M17 #96).
##
## Wraps an AnimationTree (AnimationNodeStateMachine) around the 32 clips in each
## mini-character .glb (plus optional custom libraries such as fishing_anims.tres),
## providing smooth crossfades, idle variety every 8-15 s, distance-based LOD,
## bone attachments for props (crates, tools, rod), and procedural bone blending.

signal state_changed(new_state: String)
signal idle_variety_played(kind: String)

const STATES: Dictionary = {
	"Idle": "idle",
	"Walk": "walk",
	"Sprint": "sprint",
	"Carry": "holding-both",
	"Work": "interact-right",
	"WorkLeft": "interact-left",
	"PickUp": "pick-up",
	"Sit": "sit",
	"Celebrate": "emote-yes",
	"Jump": "jump",
	"Sad": "emote-no",
	"Drive": "drive",
	"HoldRod": "holding-right",
}

const LOOPING_STATES: Array[String] = [
	"Idle", "Walk", "Sprint", "Carry", "Work", "WorkLeft", "Sit", "Drive", "HoldRod",
	"FishHoldRod", "FishReel",
]

const ONESHOT_STATES: Array[String] = [
	"Celebrate", "Jump", "Sad", "PickUp", "FishCast", "FishNet", "FishGaff",
]

const XFADE_DEFAULT: float = 0.20
const XFADE_FAST: float = 0.12
const IDLE_VARIETY_MIN: float = 8.0
const IDLE_VARIETY_MAX: float = 15.0
const LOD_MID_DIST: float = 18.0
const LOD_FAR_DIST: float = 30.0
const LOD_MID_STEP: float = 0.05   # 20 Hz
const LOD_FAR_STEP: float = 0.125  # 8 Hz

var model_root: Node3D
var anim_player: AnimationPlayer
var anim_tree: AnimationTree
var skeleton: Skeleton3D
var state_machine: AnimationNodeStateMachine
var playback: AnimationNodeStateMachinePlayback

var _current_state: String = "Idle"
var _desired_state: String = "Idle"
var _return_state: String = "Idle"
var _oneshot_remaining: float = 0.0
var _speed_scale: float = 1.0
var _lod_level: int = 0
var _lod_accum: float = 0.0
var _lod_enabled: bool = true
var _rng := RandomNumberGenerator.new()

# Idle variety (gentle head look / torso stretch every 8-15 s in Idle)
var _idle_timer: float = 10.0
var _idle_var_active: String = ""
var _idle_var_t: float = 0.0
var _idle_var_dur: float = 1.6
var idle_variety_count: int = 0
var _frozen: bool = false

# Procedural additive bone offsets (radians), cleared or updated externally (e.g. FishingView)
var procedural_bone_offsets: Dictionary = {} # bone_name -> Vector3 euler radians
## Bones led to a turn of their own over the clip: bone_name -> [Quaternion, weight] (CharacterActing).
var limb_blends: Dictionary = {}
var _bone_indices: Dictionary = {} # bone_name -> int
var _bone_attachments: Dictionary = {} # bone_name -> BoneAttachment3D
var _registered_states: Dictionary = {} # state_name -> anim_name
var _extra_libraries: Array[String] = []


## Factory helper: attaches a CharacterAnimator to any Kenney mini-character model.
static func attach(p_model: Node3D, p_seed: int = 0) -> CharacterAnimator:
	if p_model == null:
		return null
	var existing := p_model.get_node_or_null("CharacterAnimator") as CharacterAnimator
	if existing != null:
		return existing
	var ctrl := CharacterAnimator.new()
	ctrl.name = "CharacterAnimator"
	if p_seed != 0:
		ctrl._rng.seed = p_seed
	else:
		ctrl._rng.randomize()
	p_model.add_child(ctrl)
	ctrl.setup(p_model)
	return ctrl


func setup(p_model: Node3D) -> void:
	model_root = p_model
	process_priority = 10 # run after AnimationTree updates bone poses
	anim_player = HarborArt.find_anim_player(model_root)
	var skels := model_root.find_children("*", "Skeleton3D", true, false)
	if not skels.is_empty():
		skeleton = skels[0] as Skeleton3D
		_cache_bone_indices()
	_idle_timer = _rng.randf_range(IDLE_VARIETY_MIN, IDLE_VARIETY_MAX)
	_build_tree()
	set_state("Idle", true)


func _exit_tree() -> void:
	if anim_tree != null and is_instance_valid(anim_tree):
		anim_tree.active = false
	playback = null
	state_machine = null
	_bone_attachments.clear()
	_bone_indices.clear()
	procedural_bone_offsets.clear()


func _cache_bone_indices() -> void:
	_bone_indices.clear()
	if skeleton == null:
		return
	for i in range(skeleton.get_bone_count()):
		_bone_indices[skeleton.get_bone_name(i)] = i


func _build_tree() -> void:
	if anim_player == null:
		return
	var host := anim_player.get_parent()
	if host == null:
		host = model_root

	# Configure looping on clips in the default library
	for st_name: String in STATES.keys():
		var clip: String = str(STATES[st_name])
		if anim_player.has_animation(clip):
			var anim := anim_player.get_animation(clip)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR if st_name in LOOPING_STATES else Animation.LOOP_NONE

	state_machine = AnimationNodeStateMachine.new()
	_registered_states.clear()
	for st_name: String in STATES.keys():
		var clip: String = str(STATES[st_name])
		if anim_player.has_animation(clip):
			_add_state_node(st_name, clip)

	# Connect Start -> Idle
	if _registered_states.has("Idle"):
		var start_tr := AnimationNodeStateMachineTransition.new()
		start_tr.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
		state_machine.add_transition("Start", "Idle", start_tr)

	_wire_transitions()

	anim_tree = AnimationTree.new()
	anim_tree.name = "CharacterAnimTree"
	anim_tree.tree_root = state_machine
	host.add_child(anim_tree)
	anim_tree.anim_player = NodePath("../" + str(anim_player.name))
	anim_tree.active = true
	playback = anim_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback


func _add_state_node(state_name: String, anim_name: String) -> void:
	if state_machine == null:
		return
	if state_machine.has_node(state_name):
		return
	var node := AnimationNodeAnimation.new()
	node.animation = anim_name
	state_machine.add_node(state_name, node)
	_registered_states[state_name] = anim_name


func _wire_transitions() -> void:
	if state_machine == null:
		return
	# Wire smooth bidirectional crossfades between core locomotion/work/emote states
	var names: Array[String] = []
	for k: Variant in _registered_states.keys():
		names.append(str(k))
	for a in names:
		for b in names:
			if a == b:
				continue
			if state_machine.has_transition(a, b):
				continue
			var tr := AnimationNodeStateMachineTransition.new()
			tr.xfade_time = XFADE_FAST if (a in ONESHOT_STATES or b in ONESHOT_STATES) else XFADE_DEFAULT
			tr.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
			state_machine.add_transition(a, b, tr)


## Mounts an extra AnimationLibrary (e.g. fishing_anims.tres) and registers state aliases.
## Retargets skeleton track paths automatically so one AnimationLibrary works across
## every Kenney Mini Character variant (character-worker, character-female-c, etc.).
## state_map: { "FishCast": "fishing/fish_cast", ... }
func mount_library(lib_name: String, library: AnimationLibrary, state_map: Dictionary) -> bool:
	if anim_player == null or library == null or state_machine == null:
		return false
	if not anim_player.has_animation_library(lib_name):
		var mounted_lib := _retarget_library(library)
		if anim_player.add_animation_library(lib_name, mounted_lib) != OK:
			return false
		_extra_libraries.append(lib_name)
	for st_name: Variant in state_map.keys():
		var st := str(st_name)
		var clip := str(state_map[st_name])
		if anim_player.has_animation(clip):
			var anim := anim_player.get_animation(clip)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR if st in LOOPING_STATES else Animation.LOOP_NONE
			_add_state_node(st, clip)
	_wire_transitions()
	return true


func _retarget_library(source: AnimationLibrary) -> AnimationLibrary:
	if skeleton == null or anim_player == null:
		return source
	var anim_root: Node = anim_player.get_parent()
	if anim_root == null:
		return source
	var target_skel_path := str(anim_root.get_path_to(skeleton))
	var out := AnimationLibrary.new()
	for anim_name in source.get_animation_list():
		var src_anim := source.get_animation(anim_name)
		if src_anim == null:
			continue
		var dup := src_anim.duplicate(true) as Animation
		for t_idx in range(dup.get_track_count()):
			var p := str(dup.track_get_path(t_idx))
			var colon := p.find(":")
			if colon >= 0:
				var bone := p.substr(colon + 1)
				dup.track_set_path(t_idx, NodePath("%s:%s" % [target_skel_path, bone]))
		out.add_animation(anim_name, dup)
	return out


## Transitions smoothly to a named state (Idle, Walk, Sprint, Carry, Work, Sit, Celebrate, Sad, Drive, HoldRod, Fish*).
func set_state(state_name: String, force_instant: bool = false, speed: float = 1.0) -> void:
	if not _registered_states.has(state_name):
		# Map lowercase clip names cleanly when callers pass legacy names
		var mapped := _map_clip_to_state(state_name)
		if mapped != "":
			state_name = mapped
		else:
			return
	_desired_state = state_name
	_speed_scale = maxf(0.1, speed)
	if state_name not in ONESHOT_STATES:
		_return_state = state_name
		_oneshot_remaining = 0.0
	if _lod_level >= 2 and state_name not in ["Idle", "Drive"] and not force_instant:
		# Distant LOD stays in Idle until closer
		_apply_tree_state("Idle", false)
		return
	_apply_tree_state(state_name, force_instant)


## Plays a one-shot animation (Celebrate, Sad, Jump, PickUp, FishCast, FishNet, FishGaff)
## and automatically blends back to `after_state` (defaults to current persistent state).
func trigger_oneshot(state_name: String, after_state: String = "", speed: float = 1.0) -> void:
	if not _registered_states.has(state_name):
		return
	if after_state != "" and _registered_states.has(after_state):
		_return_state = after_state
	elif _current_state not in ONESHOT_STATES:
		_return_state = _current_state
	var clip := str(_registered_states[state_name])
	var dur := 0.8
	if anim_player != null and anim_player.has_animation(clip):
		var a := anim_player.get_animation(clip)
		if a != null and a.length > 0.05:
			dur = a.length / maxf(0.1, speed)
	_oneshot_remaining = dur
	_desired_state = state_name
	_speed_scale = maxf(0.1, speed)
	_apply_tree_state(state_name, false)


func _apply_tree_state(target: String, instant: bool) -> void:
	var changed := _current_state != target
	_current_state = target
	if anim_tree != null and playback != null:
		if instant:
			playback.start(target)
		else:
			playback.travel(target)
	elif anim_player != null and _registered_states.has(target):
		var clip := str(_registered_states[target])
		anim_player.play(clip, 0.0 if instant else XFADE_DEFAULT, _speed_scale)
	if changed:
		state_changed.emit(target)


func _map_clip_to_state(clip: String) -> String:
	for st: String in _registered_states.keys():
		if str(_registered_states[st]) == clip:
			return st
	return ""


func current_state() -> String:
	return _current_state


func desired_state() -> String:
	return _desired_state


func has_state(state_name: String) -> bool:
	return _registered_states.has(state_name)


func get_registered_states() -> PackedStringArray:
	var out := PackedStringArray()
	for k: Variant in _registered_states.keys():
		out.append(str(k))
	return out


func get_lod_level() -> int:
	return _lod_level


func is_lod_enabled() -> bool:
	return _lod_enabled


func set_lod_enabled(enabled: bool) -> void:
	_lod_enabled = enabled
	if not enabled:
		_set_lod_level(0)


## Attaches a 3D prop (crate, hammer, net, rod) to a named bone via BoneAttachment3D.
func attach_prop_to_bone(prop: Node3D, bone_name: String, local_xform: Transform3D = Transform3D.IDENTITY) -> BoneAttachment3D:
	if prop == null:
		return null
	if skeleton == null or not _bone_indices.has(bone_name):
		# Graceful fallback: parent under model_root
		if prop.get_parent() != model_root:
			if prop.get_parent() != null:
				prop.get_parent().remove_child(prop)
			model_root.add_child(prop)
		prop.transform = local_xform
		return null
	var att: BoneAttachment3D = _bone_attachments.get(bone_name, null) as BoneAttachment3D
	if att == null or not is_instance_valid(att):
		att = BoneAttachment3D.new()
		att.name = "BoneAttach_" + bone_name
		att.bone_name = bone_name
		skeleton.add_child(att)
		_bone_attachments[bone_name] = att
	if prop.get_parent() != null:
		prop.get_parent().remove_child(prop)
	att.add_child(prop)
	prop.transform = local_xform
	return att


func get_bone_attachment(bone_name: String) -> BoneAttachment3D:
	return _bone_attachments.get(bone_name, null) as BoneAttachment3D


func set_procedural_offset(bone_name: String, euler_rad: Vector3) -> void:
	if euler_rad.is_zero_approx():
		procedural_bone_offsets.erase(bone_name)
	else:
		procedural_bone_offsets[bone_name] = euler_rad


func clear_procedural_offsets() -> void:
	procedural_bone_offsets.clear()


func update_lod_for_distance(dist: float) -> int:
	if not _lod_enabled:
		_set_lod_level(0)
		return 0
	var next_lod := 0
	if dist > LOD_FAR_DIST:
		next_lod = 2
	elif dist > LOD_MID_DIST:
		next_lod = 1
	_set_lod_level(next_lod)
	return _lod_level


func _set_lod_level(level: int) -> void:
	if _lod_level == level:
		return
	var prev := _lod_level
	_lod_level = level
	if anim_tree != null and is_instance_valid(anim_tree):
		if level == 0:
			anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		else:
			anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			_lod_accum = 0.0
	if level >= 2 and _current_state not in ["Idle", "Drive"]:
		_apply_tree_state("Idle", false)
	elif prev >= 2 and level < 2 and _desired_state != _current_state:
		_apply_tree_state(_desired_state, false)


## Holds the current pose while the harbor is paused (#134). Only the animation
## stops: tweens on the model (pop-ins) still finish.
func set_frozen(on: bool) -> void:
	if on == _frozen:
		return
	_frozen = on
	if anim_tree != null and is_instance_valid(anim_tree):
		if on:
			anim_tree.advance(0.0) # a figure made while paused still gets a pose
		anim_tree.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


func is_frozen() -> bool:
	return _frozen


func _process(delta: float) -> void:
	if _frozen or model_root == null or not model_root.is_visible_in_tree():
		return

	# Auto-update LOD from active 3D camera
	if _lod_enabled and is_inside_tree():
		var vp := get_viewport()
		if vp != null:
			var cam := vp.get_camera_3d()
			if cam != null:
				update_lod_for_distance(cam.global_position.distance_to(model_root.global_position))

	# Manual AnimationTree stepping for mid/far LOD
	if anim_tree != null and is_instance_valid(anim_tree) and _lod_level > 0:
		var step := LOD_FAR_STEP if _lod_level >= 2 else LOD_MID_STEP
		_lod_accum += delta
		if _lod_accum >= step:
			anim_tree.advance(_lod_accum * _speed_scale)
			_lod_accum = 0.0

	# One-shot return timer
	if _oneshot_remaining > 0.0:
		_oneshot_remaining -= delta
		if _oneshot_remaining <= 0.0:
			_oneshot_remaining = 0.0
			if _return_state != "" and _registered_states.has(_return_state):
				set_state(_return_state)

	# Idle variety every 8-15 s (only when close and idling)
	var variety_head := Vector3.ZERO
	var variety_torso := Vector3.ZERO
	if _current_state == "Idle" and _lod_level == 0:
		if _idle_var_active == "":
			_idle_timer -= delta
			if _idle_timer <= 0.0:
				_start_idle_variety()
		else:
			_idle_var_t += delta
			var p := clampf(_idle_var_t / _idle_var_dur, 0.0, 1.0)
			var env := sin(p * PI)
			match _idle_var_active:
				"look":
					variety_head.y = sin(p * TAU) * 0.42 * env
				"stretch":
					variety_torso.x = -0.14 * env
					variety_head.x = -0.12 * env
				"nod":
					variety_head.x = sin(p * TAU * 1.5) * 0.16 * env
			if p >= 1.0:
				_idle_var_active = ""
				_idle_timer = _rng.randf_range(IDLE_VARIETY_MIN, IDLE_VARIETY_MAX)
	else:
		_idle_var_active = ""

	# Apply additive procedural offsets (idle variety + external fishing/fight pose)
	if skeleton != null and (not procedural_bone_offsets.is_empty() or not variety_head.is_zero_approx() or not variety_torso.is_zero_approx()):
		var combined: Dictionary = procedural_bone_offsets.duplicate()
		if not variety_head.is_zero_approx():
			combined["head"] = (combined.get("head", Vector3.ZERO) as Vector3) + variety_head
		if not variety_torso.is_zero_approx():
			combined["torso"] = (combined.get("torso", Vector3.ZERO) as Vector3) + variety_torso
		for bname: Variant in combined.keys():
			var bn := str(bname)
			if not _bone_indices.has(bn):
				continue
			var bidx: int = int(_bone_indices[bn])
			var euler: Vector3 = combined[bname] as Vector3
			var base_rot: Quaternion = skeleton.get_bone_pose_rotation(bidx)
			var add_rot := Quaternion.from_euler(euler)
			skeleton.set_bone_pose_rotation(bidx, (base_rot * add_rot).normalized())
	if not limb_blends.is_empty():
		_blend_limbs()


func _blend_limbs() -> void:
	if skeleton == null:
		return
	for bone: String in limb_blends:
		if _bone_indices.has(bone):
			var at := int(_bone_indices[bone])
			var to: Array = limb_blends[bone]
			skeleton.set_bone_pose_rotation(at, skeleton.get_bone_pose_rotation(at).slerp(to[0] as Quaternion, float(to[1])))


func _start_idle_variety() -> void:
	var kinds: Array[String] = ["look", "stretch", "nod"]
	_idle_var_active = kinds[_rng.randi() % kinds.size()]
	_idle_var_t = 0.0
	_idle_var_dur = _rng.randf_range(1.4, 2.1)
	idle_variety_count += 1
	idle_variety_played.emit(_idle_var_active)


## Lets tests trigger an idle variety beat immediately.
func force_idle_variety() -> void:
	if _current_state == "Idle":
		_start_idle_variety()

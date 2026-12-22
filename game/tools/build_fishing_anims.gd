extends SceneTree
## Generates res://assets/animations/fishing_anims.tres (M17 #97):
## An AnimationLibrary authored specifically for the 7-bone CC0 Kenney Mini
## Characters skeleton (root, leg-left, leg-right, torso, arm-left, arm-right, head).
##
## Clips:
## - fish_hold_rod : looping stance holding the rod with gentle breathing sway
## - fish_cast     : wind-up back swing -> crisp whip forward -> settle
## - fish_reel     : looping rod hold (right arm) + cranking reel (left arm)
## - fish_net      : lean over water + sweeping net scoop with left arm
## - fish_gaff     : sharp gaff strike down + upward haul
##
## Run: godot_console --headless --path game -s res://tools/build_fishing_anims.gd

const OUT_PATH := "res://assets/animations/fishing_anims.tres"
const MODEL_PATH := "res://assets/models/mini-characters/character-worker.glb"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var ps := load(MODEL_PATH) as PackedScene
	if ps == null:
		printerr("build_fishing_anims: missing model ", MODEL_PATH)
		quit(1)
		return
	var inst := ps.instantiate() as Node3D
	root.add_child(inst)
	await process_frame

	var skels := inst.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		printerr("build_fishing_anims: no Skeleton3D found")
		inst.queue_free()
		quit(1)
		return
	var skel := skels[0] as Skeleton3D
	var ap := HarborArt.find_anim_player(inst)
	var anim_root: Node = ap.get_parent() if ap != null else inst
	var skel_path := str(anim_root.get_path_to(skel))
	print("build_fishing_anims: skeleton path = ", skel_path)

	# Capture rest rotations of every bone so our poses are exact offsets from Kenney's rig rest pose.
	var rest: Dictionary = {}
	for i in range(skel.get_bone_count()):
		var bname := skel.get_bone_name(i)
		rest[bname] = skel.get_bone_rest(i).basis.get_rotation_quaternion()

	var lib := AnimationLibrary.new()
	lib.add_animation(&"fish_hold_rod", _make_hold_rod(skel_path, rest))
	lib.add_animation(&"fish_cast", _make_cast(skel_path, rest))
	lib.add_animation(&"fish_reel", _make_reel(skel_path, rest))
	lib.add_animation(&"fish_net", _make_net(skel_path, rest))
	lib.add_animation(&"fish_gaff", _make_gaff(skel_path, rest))

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/animations"))
	var err := ResourceSaver.save(lib, OUT_PATH)
	inst.queue_free()
	await process_frame
	if err != OK:
		printerr("build_fishing_anims: failed to save ", OUT_PATH, " err=", err)
		quit(1)
		return
	print("build_fishing_anims: saved ", OUT_PATH, " with ", lib.get_animation_list())
	quit(0)


func _add_rot_track(anim: Animation, skel_path: String, bone: String, rest: Dictionary, keys: Array) -> void:
	var track := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(track, NodePath("%s:%s" % [skel_path, bone]))
	anim.track_set_interpolation_type(track, Animation.INTERPOLATION_CUBIC)
	var base: Quaternion = rest.get(bone, Quaternion.IDENTITY)
	for k in keys:
		var t: float = float(k[0])
		var euler_deg: Vector3 = k[1] as Vector3
		var offset := Quaternion.from_euler(Vector3(deg_to_rad(euler_deg.x), deg_to_rad(euler_deg.y), deg_to_rad(euler_deg.z)))
		anim.rotation_track_insert_key(track, t, (base * offset).normalized())


func _make_hold_rod(skel_path: String, rest: Dictionary) -> Animation:
	var a := Animation.new()
	a.length = 2.0
	a.loop_mode = Animation.LOOP_LINEAR
	_add_rot_track(a, skel_path, "torso", rest, [
		[0.0, Vector3(4.0, -6.0, 0.0)],
		[1.0, Vector3(7.0, -4.0, 1.5)],
		[2.0, Vector3(4.0, -6.0, 0.0)],
	])
	_add_rot_track(a, skel_path, "arm-right", rest, [
		[0.0, Vector3(-52.0, 8.0, 8.0)],
		[1.0, Vector3(-56.0, 10.0, 6.0)],
		[2.0, Vector3(-52.0, 8.0, 8.0)],
	])
	_add_rot_track(a, skel_path, "arm-left", rest, [
		[0.0, Vector3(-34.0, -24.0, -10.0)],
		[1.0, Vector3(-38.0, -22.0, -8.0)],
		[2.0, Vector3(-34.0, -24.0, -10.0)],
	])
	_add_rot_track(a, skel_path, "head", rest, [
		[0.0, Vector3(4.0, 4.0, 0.0)],
		[1.0, Vector3(2.0, 2.0, 0.0)],
		[2.0, Vector3(4.0, 4.0, 0.0)],
	])
	return a


func _make_cast(skel_path: String, rest: Dictionary) -> Animation:
	var a := Animation.new()
	a.length = 0.65
	a.loop_mode = Animation.LOOP_NONE
	_add_rot_track(a, skel_path, "torso", rest, [
		[0.00, Vector3(-14.0, -26.0, -4.0)],
		[0.14, Vector3(-18.0, -32.0, -6.0)],
		[0.34, Vector3(22.0, 18.0, 4.0)],
		[0.50, Vector3(12.0, 4.0, 1.0)],
		[0.65, Vector3(5.0, -5.0, 0.0)],
	])
	_add_rot_track(a, skel_path, "arm-right", rest, [
		[0.00, Vector3(-125.0, -8.0, 16.0)],
		[0.14, Vector3(-145.0, -12.0, 20.0)],
		[0.34, Vector3(-28.0, 16.0, 4.0)],
		[0.50, Vector3(-48.0, 10.0, 8.0)],
		[0.65, Vector3(-52.0, 8.0, 8.0)],
	])
	_add_rot_track(a, skel_path, "arm-left", rest, [
		[0.00, Vector3(-20.0, -10.0, -16.0)],
		[0.14, Vector3(-10.0, -16.0, -22.0)],
		[0.34, Vector3(-42.0, -28.0, -6.0)],
		[0.65, Vector3(-34.0, -24.0, -10.0)],
	])
	_add_rot_track(a, skel_path, "head", rest, [
		[0.00, Vector3(-6.0, 14.0, 0.0)],
		[0.34, Vector3(10.0, -8.0, 0.0)],
		[0.65, Vector3(4.0, 4.0, 0.0)],
	])
	return a


func _make_reel(skel_path: String, rest: Dictionary) -> Animation:
	var a := Animation.new()
	a.length = 0.56
	a.loop_mode = Animation.LOOP_LINEAR
	_add_rot_track(a, skel_path, "torso", rest, [
		[0.00, Vector3(-10.0, -10.0, -3.0)],
		[0.28, Vector3(-14.0, -4.0, 2.0)],
		[0.56, Vector3(-10.0, -10.0, -3.0)],
	])
	_add_rot_track(a, skel_path, "arm-right", rest, [
		[0.00, Vector3(-68.0, 12.0, 10.0)],
		[0.28, Vector3(-74.0, 14.0, 8.0)],
		[0.56, Vector3(-68.0, 12.0, 10.0)],
	])
	# Left arm cranks in a circular reel motion
	_add_rot_track(a, skel_path, "arm-left", rest, [
		[0.00, Vector3(-62.0, -32.0, -4.0)],
		[0.14, Vector3(-42.0, -36.0, -16.0)],
		[0.28, Vector3(-26.0, -28.0, -10.0)],
		[0.42, Vector3(-48.0, -22.0, 4.0)],
		[0.56, Vector3(-62.0, -32.0, -4.0)],
	])
	_add_rot_track(a, skel_path, "head", rest, [
		[0.00, Vector3(6.0, 6.0, 0.0)],
		[0.28, Vector3(8.0, 2.0, 0.0)],
		[0.56, Vector3(6.0, 6.0, 0.0)],
	])
	return a


func _make_net(skel_path: String, rest: Dictionary) -> Animation:
	var a := Animation.new()
	a.length = 0.72
	a.loop_mode = Animation.LOOP_NONE
	_add_rot_track(a, skel_path, "torso", rest, [
		[0.00, Vector3(8.0, -8.0, 0.0)],
		[0.26, Vector3(30.0, 14.0, -8.0)],
		[0.52, Vector3(16.0, -18.0, 6.0)],
		[0.72, Vector3(4.0, -6.0, 0.0)],
	])
	_add_rot_track(a, skel_path, "arm-right", rest, [
		[0.00, Vector3(-68.0, 10.0, 10.0)],
		[0.26, Vector3(-108.0, 18.0, 18.0)],
		[0.52, Vector3(-92.0, 14.0, 12.0)],
		[0.72, Vector3(-52.0, 8.0, 8.0)],
	])
	_add_rot_track(a, skel_path, "arm-left", rest, [
		[0.00, Vector3(-32.0, -22.0, -10.0)],
		[0.26, Vector3(-76.0, 14.0, -28.0)],
		[0.52, Vector3(-110.0, -34.0, 10.0)],
		[0.72, Vector3(-36.0, -22.0, -8.0)],
	])
	_add_rot_track(a, skel_path, "head", rest, [
		[0.00, Vector3(10.0, 4.0, 0.0)],
		[0.26, Vector3(20.0, -8.0, 0.0)],
		[0.52, Vector3(4.0, 10.0, 0.0)],
		[0.72, Vector3(4.0, 4.0, 0.0)],
	])
	return a


func _make_gaff(skel_path: String, rest: Dictionary) -> Animation:
	var a := Animation.new()
	a.length = 0.68
	a.loop_mode = Animation.LOOP_NONE
	_add_rot_track(a, skel_path, "torso", rest, [
		[0.00, Vector3(-10.0, 16.0, 4.0)],
		[0.22, Vector3(34.0, -12.0, -8.0)],
		[0.46, Vector3(-18.0, 20.0, 6.0)],
		[0.68, Vector3(4.0, -6.0, 0.0)],
	])
	_add_rot_track(a, skel_path, "arm-right", rest, [
		[0.00, Vector3(-84.0, 14.0, 12.0)],
		[0.22, Vector3(-96.0, 18.0, 16.0)],
		[0.46, Vector3(-72.0, 8.0, 10.0)],
		[0.68, Vector3(-52.0, 8.0, 8.0)],
	])
	_add_rot_track(a, skel_path, "arm-left", rest, [
		[0.00, Vector3(-135.0, -16.0, -20.0)],
		[0.22, Vector3(-42.0, 18.0, -12.0)],
		[0.46, Vector3(-124.0, -28.0, 14.0)],
		[0.68, Vector3(-34.0, -24.0, -10.0)],
	])
	_add_rot_track(a, skel_path, "head", rest, [
		[0.00, Vector3(4.0, -10.0, 0.0)],
		[0.22, Vector3(22.0, 6.0, 0.0)],
		[0.46, Vector3(-8.0, -8.0, 0.0)],
		[0.68, Vector3(4.0, 4.0, 0.0)],
	])
	return a

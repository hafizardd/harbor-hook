class_name CutsceneStage
extends Node3D
## Puts people and things on stage for a scene (#304). The cast walks in, turns to
## each other and is gone when the scene ends; the everyday townsfolk, the walker and
## the passers-by step aside meanwhile. Data: `cast`, `props` and `shots` of a
## scene in data/cutscenes.json; a story talk without a scene gets a cast of its own.

const WALK := 1.9 # metres a second for a body of scale 1
const CLOSE_FOV := 30.0
const CLEAR := 4.2 # metres around the cast without passers-by
const GAP := 0.95 # between two people talking, for a body of scale 1
const SIDES: Array[float] = [28.0, -28.0, 48.0, -48.0, 12.0, -12.0, 70.0, -70.0, 95.0, -95.0]

var sim: HarborSim
var map: WalkMap
var folk: Townsfolk
var town: Node3D

var _cast: Dictionary = {} # who -> {node, anim, route, goal, face, do, line}
var _props: Array[Dictionary] = []
var _hidden: Array[Node3D] = []
var _t: float = 0.0
var _speaking: String = ""
var voice: Callable # is the line being said right now?
var _still: bool = false
var _eye: Vector2 = Vector2.INF # where the camera stands
var _sight: SightLine # what stands around the cast


func setup(p_sim: HarborSim, p_map: WalkMap, p_folk: Townsfolk, p_town: Node3D) -> void:
	name = "CutsceneStage"
	sim = p_sim
	map = p_map
	folk = p_folk
	town = p_town


func is_open() -> bool:
	return not _cast.is_empty() or not _props.is_empty()


func has_actor(who: String) -> bool:
	return _cast.has(who)


func actor(who: String) -> Node3D:
	return (_cast[who] as Dictionary)["node"] as Node3D if _cast.has(who) else null


## Sets the stage. With `still` (reduced motion) everybody and everything is in
## place from the start.
func open(data: Dictionary, still: bool = false) -> void:
	clear()
	_t = 0.0
	_still = still
	for spec: Dictionary in data.get("cast", []) as Array:
		_add_actor(spec, still)
	for spec: Dictionary in data.get("props", []) as Array:
		_add_prop(spec, still)
	if _cast.is_empty():
		return
	_hidden.append(folk)
	if town != null and town.has_method("villagers_near"):
		for who: String in _cast:
			for node: Node3D in town.call("villagers_near", _cast[who]["goal"], CLEAR) as Array[Node3D]:
				if not _hidden.has(node):
					_hidden.append(node)
	for node in _hidden:
		node.visible = false
	for who: String in _cast:
		_aim(_cast[who])
	_look_around()


func clear() -> void:
	for node in _hidden:
		if is_instance_valid(node):
			node.visible = true
	_hidden.clear()
	_cast.clear()
	_props.clear()
	_sight = null
	_speaking = ""
	_eye = Vector2.INF
	for c in get_children():
		remove_child(c)
		c.queue_free()


func _add_actor(spec: Dictionary, still: bool) -> void:
	var who := str(spec["who"])
	var node := Node3D.new()
	node.name = "Actor_" + who
	add_child(node)
	var model := HarborArt.model("mini-characters", _model_of(who), 1.0)
	HarborArt.set_cast_shadow(model, false)
	node.add_child(model)
	node.add_child(HarborArt.blob_shadow(0.3, 0.45))
	var at := _vec2(spec["at"])
	var on_stage := not still and spec.has("from")
	var a := {
		"node": node, "anim": CharacterAnimator.attach(model, 700 + _cast.size()), "goal": at, "face": spec.get("face", ""),
		"do": str(spec.get("do", "Idle")), "route": PackedVector2Array(), "state": "", "line": int(spec.get("line", 0)),
	}
	if on_stage:
		var from := _vec2(spec["from"])
		var way := map.route(from, at)
		a["route"] = way if not way.is_empty() else PackedVector2Array([at])
		at = from
	_cast[who] = a
	_stand(a, at)
	node.visible = still or int(a["line"]) == 0
	_play(a, str(a["do"]))


func _model_of(who: String) -> String:
	if who == "owner":
		return sim.company.owner_model()
	var npc := sim.town.get_npc(who)
	return str(npc["model"]) if not npc.is_empty() else who


static func _vec2(raw: Variant) -> Vector2:
	if raw is Vector2:
		return raw
	var a := raw as Array
	return Vector2(float(a[0]), float(a[1]))


func _stand(a: Dictionary, at: Vector2) -> void:
	var node := a["node"] as Node3D
	node.position = Vector3(at.x, map.floor_at(at.x, at.y), at.y)
	node.scale = Vector3.ONE * Walker.body_scale(at.x, at.y)


func _spot(a: Dictionary) -> Vector2:
	var p := (a["node"] as Node3D).position
	return Vector2(p.x, p.z)


## Turns somebody to who, or what, they look at.
func _aim(a: Dictionary, turn: float = 1.0) -> void:
	var face: Variant = a["face"]
	var at := Vector2.INF
	if face is Array:
		at = _vec2(face)
	elif _cast.has(str(face)):
		at = _spot(_cast[str(face)])
	if at == Vector2.INF:
		return
	var d := at - _spot(a)
	if d.length() > 0.05:
		var node := a["node"] as Node3D
		if _eye != Vector2.INF and _cast.has(_speaking) and a == _cast[_speaking]: # half to the audience, as on any stage
			d = d.normalized() + (_eye - _spot(a)).normalized() * 0.9
		node.rotation.y = lerp_angle(node.rotation.y, atan2(d.x, d.y), turn)


func _play(a: Dictionary, state: String) -> void:
	if str(a["state"]) == state:
		return
	a["state"] = state
	var anim := a["anim"] as CharacterAnimator
	if state in CharacterAnimator.ONESHOT_STATES:
		anim.trigger_oneshot(state)
	else:
		anim.set_state(state)


## A line begins: who comes in now does, the speaker turns to the player, the
## others look at the speaker.
func on_line(index: int, speaker: String, emote: String = "", mood: String = "calm", aloud: bool = true) -> void:
	_speaking = speaker
	for who: String in _cast:
		var a: Dictionary = _cast[who]
		if int(a["line"]) <= index:
			(a["node"] as Node3D).visible = true
		if speaker != "" and _cast.has(speaker) and not a["face"] is Array:
			if who != speaker:
				a["face"] = speaker
			elif _cast.has("owner") and who != "owner":
				a["face"] = "owner"
	for who: String in _cast:
		var acting := CharacterActing.of(_cast[who]["node"] as Node)
		if acting == null:
			continue
		acting.still = _still
		acting.voice = voice if aloud and who == speaker else Callable()
		acting.feel(mood if who == speaker else Mood.answer(mood), who == speaker)
	if emote != "" and _cast.has(speaker):
		var s: Dictionary = _cast[speaker]
		if (s["route"] as PackedVector2Array).is_empty():
			(s["anim"] as CharacterAnimator).trigger_oneshot(emote)


func step(delta: float) -> void:
	_t += delta
	for who: String in _cast:
		var a: Dictionary = _cast[who]
		var node := a["node"] as Node3D
		if not node.visible:
			continue
		var route := a["route"] as PackedVector2Array
		if route.is_empty():
			_play(a, str(a["do"]))
			_aim(a, 1.0 - exp(-8.0 * delta))
			continue
		var at := _spot(a)
		var d := route[0] - at
		var go := WALK * node.scale.x * delta
		if d.length() <= go:
			at = route[0]
			route.remove_at(0)
			a["route"] = route
		else:
			at += d.normalized() * go
			node.rotation.y = lerp_angle(node.rotation.y, atan2(d.x, d.y), 1.0 - exp(-9.0 * delta))
		_stand(a, at)
		_play(a, "Walk")
	for p in _props:
		_step_prop(p, delta)


## Everybody where they are going: a cut never shows an empty spot.
func arrive(who: String) -> void:
	if not _cast.has(who):
		return
	var a: Dictionary = _cast[who]
	(a["node"] as Node3D).visible = true
	if not (a["route"] as PackedVector2Array).is_empty():
		a["route"] = PackedVector2Array()
		_stand(a, a["goal"])
		_play(a, str(a["do"]))
		_aim(a)


# --- Camera ---

## Reads what stands around the places the cast ends up.
func _look_around() -> void:
	var around := AABB()
	for who: String in _cast:
		var goal: Vector2 = _cast[who]["goal"]
		var at := Vector3(goal.x, map.floor_at(goal.x, goal.y), goal.y)
		around = AABB(at, Vector3.ZERO) if around.size == Vector3.ZERO and around.position == Vector3.ZERO else around.expand(at)
	var extras: Array[Node] = [self, folk]
	if town != null and town.has_method("villagers_near"):
		for node: Node in town.call("villagers_near", Vector2.ZERO, 99.0) as Array[Node3D]:
			extras.append(node)
	_sight = SightLine.new()
	_sight.gather(get_parent() as Node3D, around.grow(9.0), extras)


## Nothing built hides somebody's face from there. A thin post beside it may.
func can_see(who: String, eye: Vector3) -> bool:
	if _sight == null or not _cast.has(who):
		return true
	var node := _cast[who]["node"] as Node3D
	var head := node.position + Vector3(0.0, SightLine.HEAD * node.scale.x, 0.0)
	return _sight.is_clear(eye, head) and _cuts(who, eye) <= 2


## How many of the lines to a face and a chest are cut.
func _cuts(who: String, eye: Vector3) -> int:
	if _sight == null:
		return 0
	var node := _cast[who]["node"] as Node3D
	var side := Vector3.UP.cross(eye - node.position).normalized()
	return _sight.blocked(eye, side, [node.position + Vector3(0.0, SightLine.HEAD * node.scale.x, 0.0), node.position + Vector3(0.0, 0.45 * node.scale.x, 0.0)], node.scale.x)


## Tells the speaker where the camera is.
func look_from(pos: Vector3) -> void:
	_eye = Vector2(pos.x, pos.z)
	if _cast.has(_speaking) and ((_cast[_speaking] as Dictionary)["route"] as PackedVector2Array).is_empty():
		_aim(_cast[_speaking])


## A shot close on somebody, from the side with nothing in the way: {pos, look_at, fov}.
## `view` may fix it: {yaw, pitch, dist} in degrees and body heights, for places where
## walls and stairs stand around.
func close_shot(who: String, view: Dictionary = {}) -> Dictionary:
	if not _cast.has(who):
		return {}
	var a: Dictionary = _cast[who]
	var node := a["node"] as Node3D
	var size := node.scale.x
	var at := node.position
	var facing := node.rotation.y
	if view.has("yaw"):
		var dir := Vector3.BACK.rotated(Vector3.RIGHT, -deg_to_rad(float(view.get("pitch", 20.0)))).rotated(Vector3.UP, deg_to_rad(float(view["yaw"])))
		var aim := at + Vector3(0.0, 0.34 * size, 0.0)
		var eye := aim + dir * float(view.get("dist", 3.6)) * size
		if can_see(who, eye): # else something was built there since
			return {"pos": eye, "look_at": aim, "fov": CLOSE_FOV}
	var best := {}
	var best_cost := 1e9
	# The dialogue card covers the lower third, so the head sits above the middle.
	var aim := at + Vector3(0.0, 0.34 * size, 0.0)
	for rise: float in [11.0, 24.0, 40.0, 58.0]:
		for i in SIDES.size():
			var yaw := facing + deg_to_rad(SIDES[i])
			var out := Vector2(sin(yaw), cos(yaw))
			var cost := 0.12 * float(i) + 0.03 * rise
			for other: String in _cast:
				if other == who or not (_cast[other]["node"] as Node3D).visible:
					continue
				var to := _spot(_cast[other]) - Vector2(at.x, at.z)
				var along := to.dot(out)
				if along > 0.0 and along < 3.6 * size and absf(to.cross(out)) < 0.62 * size:
					cost += 2.0
			if cost >= best_cost:
				continue
			var dir := Vector3.BACK.rotated(Vector3.RIGHT, -deg_to_rad(rise)).rotated(Vector3.UP, yaw)
			var eye := aim + dir * 3.36 * size
			cost += 1.5 * float(_cuts(who, eye)) + (0.0 if can_see(who, eye) else 10.0)
			if cost < best_cost:
				best_cost = cost
				best = {"pos": eye, "look_at": aim, "fov": CLOSE_FOV}
	return best


# --- Things ---

## {kind, at: [x, y, z], from?: [x, y, z], yaw?, seconds?, line?}
func _add_prop(spec: Dictionary, still: bool) -> void:
	var node := _make_prop(str(spec["kind"]), float(spec.get("size", 1.0)))
	node.name = "Prop_" + str(spec["kind"])
	add_child(node)
	var at := _vec3(spec["at"])
	var p := {
		"node": node, "kind": str(spec["kind"]), "at": at, "from": _vec3(spec["from"]) if spec.has("from") else at,
		"seconds": maxf(0.1, float(spec.get("seconds", 4.0))), "wait": float(spec.get("wait", 0.0)), "still": still, "t": 0.0,
	}
	node.rotation.y = deg_to_rad(float(spec.get("yaw", 0.0)))
	_props.append(p)
	_step_prop(p, 1000.0 if still else 0.0)


static func _vec3(raw: Variant) -> Vector3:
	var a := raw as Array
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _make_prop(kind: String, size: float) -> Node3D:
	match kind:
		"ferry":
			return HarborArt.model("watercraft-kit", "boat-tug-a", 1.05 * size)
		"trawler":
			var hull := BoatModel.create("trawler", {})
			hull.scale = Vector3.ONE * size
			return hull
		"crate":
			return HarborArt.model("watercraft-kit", "cargo-pile-a", 0.5 * size)
		"tarp":
			return _tarp(size)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.72, 0.38)
	glow.omni_range = 5.0 * size
	glow.shadow_enabled = false
	return glow


## A sheet that hangs over a hull and billows as it is pulled away.
func _tarp(size: float) -> Node3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 10
	var nz := 14
	var point := func(i: int, j: int) -> Vector3:
		var u := float(i) / float(nx) * 2.0 - 1.0
		var v := float(j) / float(nz) * 2.0 - 1.0
		var drop := 0.62 * pow(absf(u), 2.6) + 0.3 * pow(absf(v), 4.0)
		var fold := 0.045 * sin(float(j) * 2.1 + float(i)) * absf(u)
		return Vector3(u * 0.78 * (1.0 - 0.35 * pow(absf(v), 3.0)), 0.92 - drop + fold, v * 1.45) * size
	for j in nz:
		for i in nx:
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				st.add_vertex(point.call(i + q.x, j + q.y))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var cloth := HarborArt.mat(Color(0.42, 0.50, 0.44), 0.95).duplicate() as StandardMaterial3D
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = cloth
	var root := Node3D.new()
	root.add_child(mi)
	return root


func _step_prop(p: Dictionary, delta: float) -> void:
	p["t"] = float(p["t"]) + delta
	var node := p["node"] as Node3D
	var k := clampf((float(p["t"]) - float(p["wait"])) / float(p["seconds"]), 0.0, 1.0)
	var from: Vector3 = p["from"]
	var at: Vector3 = p["at"]
	var bob := 0.0 if bool(p["still"]) else sin(_t * 1.5) * 0.035
	match str(p["kind"]):
		"tarp":
			var pull := k * k * (3.0 - 2.0 * k)
			node.position = from.lerp(at, pull) + Vector3(0.0, sin(pull * PI) * 1.5, 0.0)
			node.rotation.z = pull * 1.1
			node.rotation.x = sin(pull * 9.0) * 0.2 * pull
			node.scale = Vector3(1.0, 1.0, lerpf(1.0, 0.35, pull))
			node.visible = k < 1.0
		"glow":
			node.position = at
			(node as OmniLight3D).light_energy = 2.4 * k
		"crate":
			node.position = at
		_: # boats come in and slow down
			node.position = from.lerp(at, 1.0 - pow(1.0 - k, 2.4)) + Vector3(0.0, bob, 0.0)
			node.rotation.z = bob * 0.6

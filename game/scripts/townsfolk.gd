class_name Townsfolk
extends Node3D
## The named people of Lyngvik in the flesh (#306): each has a day of their own
## (data/townsfolk.json), walks it on the WalkMap and goes home at night.

const DATA_PATH := "res://data/townsfolk.json"
const SPEED := 1.25
const JUMP_HOURS := 0.6 # the clock moved this far in one frame: nobody walks that, they are just there
const VISIT_SPEED := 1.9 # times SPEED, for someone coming over to you
const VISIT_SECONDS := 16.0
const MARKS := {"ask": "!", "ready": "?"}
const WAIT_NEAR := 1.9 # metres; someone you stand beside waits a moment before leaving

var sim: HarborSim
var map: WalkMap
## Someone who stays in one place whatever the hour, e.g. Gunnar on the first day: id -> [x, z].
var pinned: Dictionary = {}

var _people: Dictionary = {} # id -> {node, anim, days, home, until, stop, route, state, away}
var _hour: float = -10.0
var _held: String = ""
var _visiting: String = "" # who is on the way to the player
var _visit_t: float = 0.0
var _reroute_t: float = 0.0
var _bob: float = 0.0
var _show_marks: bool = true
var _paused: bool = false
var _dance: Dictionary = {} # id -> [spot, yaw], for the ring round the midsummer fire


func setup(p_sim: HarborSim, p_map: WalkMap, labels: WorldLabels = null) -> void:
	sim = p_sim
	map = p_map
	name = "Townsfolk"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH)) as Dictionary
	var people: Dictionary = data["people"]
	var seed_id := 300
	for id: String in people:
		var info: Dictionary = people[id]
		var npc := sim.town.get_npc(id)
		var node := Node3D.new()
		node.name = "Npc_" + id
		add_child(node)
		var model := HarborArt.model("mini-characters", str(npc["model"]), 1.0)
		HarborArt.set_cast_shadow(model, false)
		node.add_child(model)
		node.add_child(HarborArt.blob_shadow(0.3, 0.45))
		seed_id += 1
		var asleep := VisibleOnScreenEnabler3D.new() # nobody animates out of sight
		asleep.aabb = AABB(Vector3(-0.6, 0.0, -0.6), Vector3(1.2, 1.2, 1.2))
		node.add_child(asleep)
		asleep.enable_node_path = asleep.get_path_to(model)
		if labels != null:
			var tag := labels.add("Nameplate", WorldLabels.Kind.NAME, "Npc_" + id, node, node, 1.02)
			tag.text = sim.town.short_name(id)
		var mark := HarborArt.world_label("", 96, HarborHUD.ACCENT_ORANGE, Color(0.99, 0.96, 0.90))
		mark.font = load("res://ui/fonts/AlfaSlabOne-Regular.ttf") as Font
		mark.outline_size = 34
		mark.fixed_size = true
		mark.pixel_size = 0.00034
		mark.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		mark.offset = Vector2(0.0, 62.0) # clear of the name below it
		mark.name = "Mark"
		mark.visible = false
		node.add_child(mark)
		_people[id] = {
			"mark": mark,
			"node": node, "anim": CharacterAnimator.attach(model, seed_id), "stops": info["stops"],
			"home": _vec(info["home"]), "until": float(info["until"]), "stop": -9,
			"route": PackedVector2Array(), "state": "Idle",
		}


static func _vec(raw: Variant) -> Vector2:
	var a := raw as Array
	return Vector2(float(a[0]), float(a[1]))


func ids() -> Array[String]:
	var out: Array[String] = []
	out.assign(_people.keys())
	return out


func node_of(id: String) -> Node3D:
	return (_people[id] as Dictionary)["node"] as Node3D if _people.has(id) else null


## On the island and out of doors.
func is_about(id: String) -> bool:
	var n := node_of(id)
	return n != null and n.visible


func spot_of(id: String) -> Vector2:
	var n := node_of(id)
	return Vector2(n.position.x, n.position.z) if n != null else Vector2.INF


## The one nearest to a place, within reach; "" when nobody is.
func nearest(at: Vector2, reach: float) -> String:
	var best := ""
	for id: String in _people:
		if is_about(id):
			var d := spot_of(id).distance_to(at)
			if d < reach:
				reach = d
				best = id
	return best


## Stops where they are and turns to somebody; "" lets them go on.
func hold(id: String, toward: Vector2 = Vector2.INF) -> void:
	_held = id
	if id == "" or not _people.has(id):
		return
	var p: Dictionary = _people[id]
	_set_state(p, "Idle")
	if toward != Vector2.INF:
		var d := toward - spot_of(id)
		(p["node"] as Node3D).rotation.y = atan2(d.x, d.y)


## "!" for a question, "?" for something they wait for, "" for nothing (#305).
func set_mark(id: String, kind: String) -> void:
	var mark := (_people[id] as Dictionary)["mark"] as Label3D
	mark.text = str(MARKS.get(kind, ""))
	mark.visible = mark.text != "" and _show_marks


## Away while people talk, so nothing hangs over the scene.
func show_marks(on: bool) -> void:
	if on == _show_marks:
		return
	_show_marks = on
	for id: String in _people:
		var mark := (_people[id] as Dictionary)["mark"] as Label3D
		mark.visible = on and mark.text != ""


## Somebody walks up to the player. False when there is no way there.
func visit(id: String, at: Vector2) -> bool:
	if not is_about(id) or _visiting != "" or map.route(spot_of(id), at).is_empty():
		return false
	_visiting = id
	_visit_t = 0.0
	_reroute_t = 0.0
	return true


func visitor_id() -> String:
	return _visiting


## Back to what they were doing.
func end_visit() -> void:
	if _visiting != "":
		(_people[_visiting] as Dictionary)["stop"] = -2 # finds the way back by itself
	_visiting = ""


func _step_visit(delta: float, player: Vector2) -> void:
	var p: Dictionary = _people[_visiting]
	_visit_t += delta
	_reroute_t -= delta
	if player == Vector2.INF or _visit_t > VISIT_SECONDS:
		end_visit()
		return
	if spot_of(_visiting).distance_to(player) < 1.15:
		p["route"] = PackedVector2Array()
		_set_state(p, "Idle")
		return
	if _reroute_t <= 0.0:
		_reroute_t = 0.5
		p["route"] = map.route(spot_of(_visiting), player)
	if not (p["route"] as PackedVector2Array).is_empty():
		_walk(p, delta * VISIT_SPEED)


func emote(id: String, state: String) -> void:
	if _people.has(id):
		(_people[id]["anim"] as CharacterAnimator).trigger_oneshot(state)


## Keeps people in one place whatever the hour; they are there at once.
func pin(where: Dictionary) -> void:
	if where == pinned:
		return
	for id: String in where:
		(_people[id] as Dictionary)["stop"] = -9
	pinned = where


## These people follow the ring, wherever it is this frame; {} ends the dance.
func dance(where: Dictionary) -> void:
	for id: String in _dance:
		if not where.has(id) and int((_people[id] as Dictionary)["stop"]) != -9:
			(_people[id] as Dictionary)["stop"] = -2
	_dance = where


func set_paused(on: bool) -> void:
	_paused = on
	for id: String in _people:
		(_people[id]["anim"] as CharacterAnimator).set_frozen(on)


## One frame. `visitor` is where the player stands, or INF in the company view.
func step(delta: float, hour: float, visitor: Vector2 = Vector2.INF) -> void:
	var jumped := absf(hour - _hour) > JUMP_HOURS
	_hour = hour
	_bob += delta
	for id: String in _people:
		var mark := (_people[id] as Dictionary)["mark"] as Label3D
		if mark.visible:
			mark.position.y = 1.44 + 0.05 * absf(sin(_bob * 2.6))
	if _paused and not jumped:
		return
	if jumped:
		end_visit()
	for id: String in _people:
		var p: Dictionary = _people[id]
		var node := p["node"] as Node3D
		if not _is_known(id):
			node.visible = false
			continue
		var stop := -1 if not pinned.has(id) else 100
		if stop < 0:
			var stops: Array = p["stops"]
			for i in stops.size():
				if hour >= float(stops[i]["from"]) and hour < float(p["until"]):
					stop = i
		if jumped or int(p["stop"]) == -9:
			p["stop"] = stop
			_put(p, id, _goal(p, id, stop))
			node.visible = stop >= 0
			_settle(p, stop)
			continue
		if id == _held:
			continue
		if _dance.has(id):
			var to: Vector2 = _dance[id][0]
			var at := spot_of(id).move_toward(to, SPEED * 2.4 * delta)
			node.position = Vector3(at.x, map.floor_at(at.x, at.y), at.y)
			node.rotation.y = lerp_angle(node.rotation.y, float(_dance[id][1]), 1.0 - exp(-9.0 * delta))
			_set_state(p, "Walk")
			continue
		if id == _visiting:
			_step_visit(delta, visitor)
			continue
		if stop != int(p["stop"]):
			if visitor != Vector2.INF and node.visible and spot_of(id).distance_to(visitor) < WAIT_NEAR:
				continue
			p["stop"] = stop
			if not node.visible:
				_put(p, id, p["home"])
				node.visible = true
			p["route"] = map.route(spot_of(id), _goal(p, id, stop))
			if (p["route"] as PackedVector2Array).is_empty():
				_put(p, id, _goal(p, id, stop))
				_settle(p, stop)
		elif not (p["route"] as PackedVector2Array).is_empty():
			_walk(p, delta)
			if (p["route"] as PackedVector2Array).is_empty():
				_settle(p, stop)


## Strangers only show up once the story brought them.
func _is_known(id: String) -> bool:
	return id != "calder_voss" or bool(sim.town.npc_met.get(id, false))


func _goal(p: Dictionary, id: String, stop: int) -> Vector2:
	if pinned.has(id):
		return _vec(pinned[id])
	return p["home"] if stop < 0 else _vec((p["stops"] as Array)[stop]["at"])


func _put(p: Dictionary, _id: String, at: Vector2) -> void:
	var node := p["node"] as Node3D
	var to := map.nearest_stand(at.x, at.y, 4.0)
	if to == Vector2.INF:
		to = at
	p["route"] = PackedVector2Array()
	node.position = Vector3(to.x, map.floor_at(to.x, to.y), to.y)
	node.scale = Vector3.ONE * Walker.body_scale(to.x, to.y)


## Arrived: gets on with what is done here, or goes in through the door.
func _settle(p: Dictionary, stop: int) -> void:
	var node := p["node"] as Node3D
	if stop < 0:
		node.visible = false
		return
	if stop >= (p["stops"] as Array).size():
		var raw: Array = pinned.get(str(node.name).trim_prefix("Npc_"), []) as Array
		node.rotation.y = deg_to_rad(float(raw[2])) if raw.size() > 2 else 0.6
		_set_state(p, "Idle")
		return
	var info: Dictionary = (p["stops"] as Array)[stop]
	node.rotation.y = deg_to_rad(float(info["yaw"]))
	_set_state(p, str(info["do"]))


func _walk(p: Dictionary, delta: float) -> void:
	var node := p["node"] as Node3D
	var route := p["route"] as PackedVector2Array
	var at := Vector2(node.position.x, node.position.z)
	var body := Walker.body_scale(at.x, at.y)
	var left := SPEED * body * delta
	while left > 0.0 and not route.is_empty():
		var d := route[0] - at
		if d.length() <= left:
			left -= d.length()
			at = route[0]
			route.remove_at(0)
		else:
			at += d.normalized() * left
			node.rotation.y = lerp_angle(node.rotation.y, atan2(d.x, d.y), 1.0 - exp(-9.0 * delta))
			left = 0.0
	p["route"] = route
	node.position = Vector3(at.x, lerpf(node.position.y, map.floor_at(at.x, at.y), 1.0 - exp(-16.0 * delta)), at.y)
	node.scale = Vector3.ONE * body
	_set_state(p, "Walk")


func _set_state(p: Dictionary, state: String) -> void:
	if str(p["state"]) != state:
		p["state"] = state
		(p["anim"] as CharacterAnimator).set_state(state)

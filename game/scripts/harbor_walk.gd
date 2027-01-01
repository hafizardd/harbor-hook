class_name HarborWalk
extends Node
## Walking the harbor (#306). Owns the player's Walker and the Townsfolk, moves
## them, finds what is within reach and offers it as a paper tag: E, or a click,
## talks to a person or uses a place. R changes between walking and the company
## view from above. Only Skarra can be walked; branch harbors keep the view from above.

signal mode_changed(on_foot: bool)

const Ground := preload("res://scripts/skarra_ground.gd")
const START := Vector2(0.6, 3.1)
const TOWN_EDGE := -9.6 # up the stairs from the quay: this is Lyngvik
## Where a scene shows somebody ("" = everybody else): open ground the camera sees well.
const MEETINGS := {
	"": {"owner": [1.5, -8.5], "spots": [[0.4, -8.0], [-0.6, -7.2], [0.0, -9.2]], "view": {"yaw": 45.0, "pitch": 20.0, "dist": 3.7}},
	"old_ebbe": {"owner": [13.7, -5.6], "spots": [[14.4, -6.2], [13.4, -6.6]], "view": {}},
	"juno_park": {"owner": [-13.7, 0.7], "spots": [[-14.6, 1.0], [-14.4, 0.1]], "view": {"yaw": 50.0, "pitch": 18.0, "dist": 3.9}},
}
const PERSON_REACH := 1.7
const PLACE_REACH := 0.95
const CLICK_PX := 34.0 # at 720p, from the pointer to a person
const SAME_LEVEL := 0.55
const LOOK_EVERY := 0.12
const VISIT_RANGE := Vector2(3.0, 15.0) # from how far somebody comes over by themselves
const VISIT_AFTER := 14.0 # seconds of walking about before anyone does
const MIRROR := Vector2(-2.35, 1.78)
## What a restored town building opens, once it stands.
const OPEN_BUILDINGS := {
	"pella_cafe": ["town:kitchen", "Cook something"],
	"fish_market_hall": ["market", "Buy and sell"],
	"ferry_pier": ["branch", "See other harbors"],
	"aquarium": ["aquarium", "Tanks and trophies"],
	"slipway": ["boatshed", "Boats and parts"],
	"net_makers_cottage": ["netloft", "Rods and nets"],
}
## Where one stands to use a town building: its front, not its middle.
const BUILDING_FRONTS := {
	"pella_cafe": Vector2(-3.7, -10.5), "aquarium": Vector2(3.0, -10.6), "net_makers_cottage": Vector2(-10.3, -14.4),
	"festival_stage": Vector2(-5.6, -14.5), "boat_club": Vector2(10.7, -14.4), "fish_market_hall": Vector2(-3.8, -7.7),
	"ice_house": Vector2(3.8, -8.0), "ferry_pier": Vector2(-14.6, 2.0), "slipway": Vector2(-15.1, -1.0), "lighthouse": Vector2(15.6, -7.2),
}

var sim: HarborSim
var hud: HarborHUD
var rig: DioramaCamera
var diorama: HarborDiorama
var time_of_day: TimeOfDay
var town: Node3D
var world: Node3D
var map: WalkMap
var walker: Walker
var folk: Townsfolk
var finds: WalkFinds
var stage: CutsceneStage
var festival: FestivalDay

var _on: bool = false
var _in_handoff: bool = false
var _spots: Array[Dictionary] = [] # places that never move: {id, at, name, detail, action}
var _near: Dictionary = {}
var _look_t: float = 0.0
var _tag: PanelContainer
var _tag_name: Label
var _tag_detail: Label
var _partner: Node3D = null # who the player talks to face to face
var _talking: String = "" # "npc:<id>" or "crew:<id>"
var _paused: bool = false
var _hinted_pause: bool = false
var _told_keys: bool = false
var _stale: bool = true # marks and things to find need another look
var _roam_t: float = 0.0
var _peek: bool = false # a look from above that W A S D ends
var _peek_left: float = 0.0 # seconds until it ends by itself; 0 = it waits for a key


func setup(p_sim: HarborSim, p_hud: HarborHUD, p_rig: DioramaCamera, p_diorama: HarborDiorama, p_tod: TimeOfDay, p_world: Node3D, p_town: Node3D) -> void:
	name = "HarborWalk"
	world = p_world
	sim = p_sim
	hud = p_hud
	rig = p_rig
	diorama = p_diorama
	time_of_day = p_tod
	town = p_town
	map = diorama.get_walk_map()
	walker = Walker.new()
	walker.name = "Walker"
	world.add_child(walker)
	walker.setup(map, sim.company.owner_model())
	walker.place(START)
	walker.visible = false
	folk = Townsfolk.new()
	town.add_child(folk)
	folk.setup(sim, map, diorama.get_world_labels())
	finds = WalkFinds.new()
	finds.setup(map)
	world.add_child(finds)
	stage = CutsceneStage.new()
	stage.setup(sim, map, folk, town)
	world.add_child(stage)
	festival = FestivalDay.new()
	add_child(festival)
	festival.setup(self, world)
	hud.get_cutscene_player().stage = stage
	hud.talk_stager = _stage_talk
	hud.get_dialogue_box().line_shown.connect(func(_i: int, line: Dictionary) -> void: _act(line))
	for sig: Signal in [sim.quest_accepted, sim.quest_updated, sim.quest_completed, sim.quest_failed, sim.board_changed, sim.catch_landed, sim.sale_completed,
			sim.npc_hearts_changed, sim.day_advanced, sim.upgrades_changed, sim.story_flag_set, sim.ending_triggered, sim.festival_joined]:
		var args := _signal_args(sig)
		sig.connect(_mark_stale.unbind(args) if args > 0 else _mark_stale)
	hud.walk_requested.connect(go_and_use)
	_build_mirror()
	_build_tag()
	rig.follow_dropped.connect(_start_peek)
	hud.walk_toggled.connect(toggle)
	hud.get_dialogue_box().dialogue_finished.connect(_on_dialogue_finished)
	hud.owner_look_changed.connect(func() -> void: walker.set_look(sim.company.owner_model()))
	if hud.guide != null:
		hud.guide.place_finder = _place_top
	set_on_foot(sim.talk.on_foot)


static func _signal_args(sig: Signal) -> int:
	for info: Dictionary in sig.get_object().get_signal_list():
		if str(info["name"]) == str(sig.get_name()):
			return (info["args"] as Array).size()
	return 0


func _mark_stale() -> void:
	_stale = true


## The "!" and "?" over people's heads, and what lies about.
func _refresh_marks() -> void:
	_stale = false
	for id in folk.ids():
		folk.set_mark(id, sim.talk.mark_of(id))
	finds.show_things(sim.quests.open_finds() + sim.today.open_things() + sim.festivals.open_things())
	festival.refresh()


func is_on_foot() -> bool:
	return _on


## Walking is on, wanted and possible: at home, outside, no scene playing.
func is_walking() -> bool:
	return _on and walker.visible


func toggle() -> void:
	if hud.is_story_playing():
		return
	if not _on and not sim.is_home_view():
		hud.show_toast("You can walk around at home, on Skarra Isle.")
		return
	set_on_foot(not _on)


func set_on_foot(on: bool, quiet: bool = false) -> void:
	var changed := on != _on
	_peek = false
	_peek_left = 0.0
	_on = on
	sim.talk.on_foot = on
	sync()
	if changed:
		mode_changed.emit(on)
		hud.set_walking(on)
	if on and changed and not quiet and not _told_keys and not (hud.guide != null and hud.guide.is_running()):
		_told_keys = true
		hud.show_toast("Walk with W A S D or a click, hold Shift to run, press E to talk. R goes back to the view from above.")


## The camera jumped to a view from above (keys 1-3, a finished upgrade). Only R
## leaves walking for good: here the next step goes back to the walker.
func _start_peek() -> void:
	set_on_foot(false, true)
	sim.talk.on_foot = true # saved as walking
	_peek = true


## The harbor shows something by itself, then the player has their feet back.
func end_peek_in(seconds: float) -> void:
	if _peek:
		_peek_left = seconds


func _step_peek(delta: float) -> void:
	if not _peek or not sim.is_home_view() or not _may_move():
		return
	var over := false
	if _peek_left > 0.0:
		_peek_left -= delta
		over = _peek_left <= 0.0
	if over or _wanted_direction() != Vector2.ZERO:
		set_on_foot(true, true)


## Hides the walker while the camera is still swooping into the fishing view.
func set_in_handoff(on: bool) -> void:
	if _in_handoff == on:
		return
	_in_handoff = on
	sync()


## Shows the right one of the walker and the camera's own view. Call it when the
## view, the harbor or a scene changes.
func sync() -> void:
	if festival.is_racing():
		return # in the boat
	var here := _on and not _in_handoff and sim.is_home_view() and rig.mode == DioramaCamera.ViewMode.DIORAMA and not hud.get_cutscene_player().is_playing()
	if here == walker.visible and here == rig.is_following():
		return
	walker.visible = here
	walker.stop()
	if here:
		rig.follow(walker)
	elif rig.is_following() and not hud.get_cutscene_player().is_playing() and rig.mode == DioramaCamera.ViewMode.DIORAMA:
		rig.follow(null)
	_near = {}
	_tag.visible = false


## A save was loaded over this one.
func on_loaded() -> void:
	walker.set_look(sim.company.owner_model())
	walker.place(START)
	_stale = true
	set_on_foot(sim.talk.on_foot)


func set_paused(on: bool) -> void:
	_paused = on
	_hinted_pause = false
	walker.set_frozen(on)
	folk.set_paused(on)
	finds.set_paused(on)


# --- Every frame ---

func _process(delta: float) -> void:
	if rig.mode == DioramaCamera.ViewMode.FISHING:
		sync()
		if _tag.visible:
			_tag.visible = false
		return # nobody sees the town from the water
	sync()
	if _stale:
		_refresh_marks()
	finds.visible = sim.is_home_view() and not stage.is_open()
	folk.show_marks(not hud.is_story_playing())
	finds.step(WorldTime.scaled(delta))
	folk.pin({"gunnar": [-0.1, -6.3]} if hud.guide != null and hud.guide.is_locked() else festival.pins())
	_step_peek(delta)
	var step := WorldTime.scaled(delta)
	festival.step(step)
	folk.step(step, TimeOfDay.hour_at(time_of_day.time), walker.spot() if is_walking() else Vector2.INF)
	if not is_walking():
		_tag.visible = false
		return
	var free := _may_move()
	var want := Vector2.ZERO
	if free:
		want = _wanted_direction()
		if _paused and want != Vector2.ZERO and not _hinted_pause:
			_hinted_pause = true
			hud.show_toast("Time stands still. Press Space to go on.")
	elif walker.is_on_route():
		walker.stop()
	if festival.is_dancing() and want == Vector2.ZERO and not walker.is_on_route():
		_near = {}
	elif not _paused:
		if festival.is_dancing():
			festival.stop_dancing()
		walker.step(minf(delta, 0.1), want, Input.is_physical_key_pressed(KEY_SHIFT))
		if want != Vector2.ZERO and hud.guide != null:
			hud.guide.note("walked")
	if want != Vector2.ZERO:
		festival.look_away()
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = LOOK_EVERY
		if free and walker.spot().y < TOWN_EDGE:
			_visit(SimPlaces.TOWN)
		_near = _find_near() if free and not festival.is_dancing() else {}
	_step_visits(step if free else 0.0)
	_place_tag()


## Now and then somebody with a question comes over by themselves (#305).
func _step_visits(delta: float) -> void:
	var guest := folk.visitor_id()
	if guest != "":
		if delta > 0.0 and folk.spot_of(guest).distance_to(walker.spot()) < 1.2:
			folk.end_visit()
			walker.stop()
			_talk("npc:" + guest)
		return
	_roam_t += delta
	if _roam_t < VISIT_AFTER or sim.talk.visit_day == sim.calendar.total_days or walker.is_on_route():
		return
	_roam_t = 0.0
	for id in folk.ids():
		var d := folk.spot_of(id).distance_to(walker.spot())
		if folk.is_about(id) and d > VISIT_RANGE.x and d < VISIT_RANGE.y and sim.talk.mark_of(id) == "ask" and folk.visit(id, walker.spot()):
			sim.talk.visit_day = sim.calendar.total_days
			return


func _may_move() -> bool:
	return not hud.is_story_playing() and not hud.is_modal_open() and hud.get_active_panel() == "" \
		and not hud.is_sea_chart_open() and hud.visible and not _is_travelling() and not rig.is_transitioning() \
		and not (get_viewport().gui_get_focus_owner() is LineEdit)


func _wanted_direction() -> Vector2:
	var keys := Vector2(Input.get_axis("cam_pan_left", "cam_pan_right"), Input.get_axis("cam_pan_up", "cam_pan_down"))
	if keys.length_squared() < 0.01:
		return Vector2.ZERO
	var yaw := deg_to_rad(rig.get_yaw())
	var right := Vector2(cos(yaw), -sin(yaw))
	var back := Vector2(sin(yaw), cos(yaw))
	return (right * keys.x + back * keys.y).limit_length(1.0)


# --- What is within reach ---

## {id, at: Vector2, node or top, name, detail, act: Callable}
func _find_near() -> Dictionary:
	var here := walker.spot()
	var best: Dictionary = {}
	var best_d := 99.0
	for thing in _people() + _places():
		var d: float
		if thing.has("rect"):
			d = maxf(0.0, Ground.rect_distance(thing["rect"], here)) + 0.6
		else:
			var at: Vector2 = thing["at"]
			d = at.distance_to(here)
			if d <= float(thing["reach"]) and absf(map.floor_at(at.x, at.y) - map.floor_at(here.x, here.y)) > SAME_LEVEL:
				continue # up on the next terrace
		if d <= float(thing["reach"]) and thing.has("action"):
			_visit(str(thing["id"]))
		if d > float(thing["reach"]) or d >= best_d or not _allowed(str(thing["id"])):
			continue
		best_d = d
		best = thing
	return best


func _people() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in folk.ids():
		if folk.is_about(id):
			out.append({"id": "npc:" + id, "at": folk.spot_of(id), "node": folk.node_of(id), "height": 1.25, "reach": PERSON_REACH,
				"name": sim.town.short_name(id), "detail": "Talk"})
	out.append_array(finds.list())
	for c in diorama.get_staff_about():
		var node := c["node"] as Node3D
		var member := sim.home.crew.get_member(str(c["id"]))
		if not member.is_empty():
			out.append({"id": "crew:" + str(c["id"]), "at": Vector2(node.position.x, node.position.z), "node": node, "height": 1.9,
				"reach": PERSON_REACH, "name": str(member["name"]).get_slice(" ", 0), "detail": "Talk"})
	return out


func _places() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for hb in diorama.get_hitbox_names():
		var sb := diorama.get_hitbox(hb)
		if sb == null or not sb.is_inside_tree() or hb.begins_with("Project"):
			continue
		var box := (sb.get_child(0) as CollisionShape3D).shape as BoxShape3D
		if box == null:
			continue
		var size := Vector2(box.size.x, box.size.z)
		var text := Loc.t(str(sb.get_meta("hover_text", HarborDiorama.HOVER_TEXT.get(hb, hb))))
		if hb == "OwnerHitbox":
			text = Loc.t("End of the pier\nGo fishing")
		out.append({"id": hb, "rect": Rect2(Vector2(sb.position.x, sb.position.z) - size * 0.5, size), "reach": PLACE_REACH + 0.6,
			"top": sb.position + Vector3(0.0, box.size.y * 0.5 if hb != "OwnerHitbox" else 0.6, 0.0),
			"name": text.get_slice("\n", 0), "detail": text.get_slice("\n", 1) if text.contains("\n") else "", "action": str(sb.get_meta("diorama_action"))})
	for project: Dictionary in sim.town.get_projects():
		var pid := str(project["id"])
		if not BUILDING_FRONTS.has(pid):
			continue
		var open := sim.town.is_open(pid)
		if open and not OPEN_BUILDINGS.has(pid):
			continue
		var use: Array = OPEN_BUILDINGS[pid] if open else ["town:town", "Closed. See what it needs"]
		if open and not hud.has_panel(str(use[0]).get_slice(":", 0)):
			continue
		var front: Vector2 = BUILDING_FRONTS[pid]
		out.append({"id": "Project_" + pid, "at": front, "reach": 1.3, "top": Vector3(front.x, map.floor_at(front.x, front.y) + 1.5, front.y),
			"name": str(project["name"]), "detail": str(use[1]), "action": str(use[0])})
	var fest := festival.place()
	if not fest.is_empty():
		out.append(fest)
	out.append({"id": "NoticeBoard", "at": Vector2(-1.4, -8.8), "reach": 1.1, "top": Vector3(-1.4, 2.7, -9.25),
		"name": "Notice Board", "detail": "Who needs what", "action": "town:board"})
	out.append({"id": "Mirror", "at": MIRROR + Vector2(0.0, 0.4), "reach": 0.8, "top": Vector3(MIRROR.x, 2.5, MIRROR.y),
		"name": "Mirror", "detail": "Change your look", "action": "look"})
	return out


## The player got to a place: its buttons and keys work from now on.
func _visit(id: String) -> void:
	var opened := sim.places.visit(id)
	if hud.map_guide != null:
		hud.map_guide.forget()
	if opened.is_empty():
		return
	_stale = true
	if hud.guide != null and hud.guide.is_running():
		return # Gunnar says what is next
	hud.show_toast(Loc.f("You know the way now. Open on the bar below: %s", Loc.join(", ", hud.dock_names(opened))))


## Every place one can walk to and use, for the maps.
func list_places() -> Array[Dictionary]:
	return _places()


## During the first day only the person or place of the step answers.
func _allowed(id: String) -> bool:
	return hud.guide == null or hud.guide.allows_place(id)


func use(thing: Dictionary) -> void:
	if thing.is_empty() or not _allowed(str(thing["id"])):
		return
	var id := str(thing["id"])
	if not id.begins_with("crew:"):
		_visit(id)
	if id.begins_with("npc:") or id.begins_with("crew:"):
		_talk(id)
		return
	if id.begins_with("find:") or id.begins_with("today:") or id.begins_with("fest:"):
		_pick_up(thing)
		return
	var action := str(thing["action"])
	if hud.guide != null and hud.guide.is_locked():
		action = hud.guide.place_action(action)
	if walker.visible:
		if thing.has("rect"):
			walker.face((thing["rect"] as Rect2).get_center())
	if action == "festival":
		festival.join()
	elif action == "look":
		hud.open_look()
	elif action.begins_with("town:"):
		(hud.get_panel("town") as TownPanel).set_tab(action.trim_prefix("town:"))
		hud.open_panel("town")
	else:
		hud.open_panel(action)


func _pick_up(thing: Dictionary) -> void:
	var id := str(thing["id"])
	if walker.visible:
		walker.face(thing["at"])
		if str(thing["detail"]) != "Talk":
			walker.pick_up()
	if id.begins_with("today:"):
		var got := sim.today.take(id)
		if not got.is_empty():
			hud.show_find(got)
		if str(thing["detail"]) == "Talk" and hud.is_story_playing():
			_talking = id
			_watch_talk(thing["at"])
	elif id.begins_with("fest:"):
		if sim.festivals.take_wood(id):
			hud.show_toast(Loc.f("Driftwood for the fire: %s", sim.festivals.count_text()) if not sim.festivals.is_ready() else "That is enough wood. Go and light the fire on the headland.")
	elif sim.quests.on_find(id):
		hud.show_toast(Loc.f("Found: %s", str(thing["name"])))
	_near = {}
	_stale = true


## Walks to a person or a thing by name and uses it: the quest card's button.
## "OfficeHitbox>staff" opens that panel there and not the place's own.
func go_and_use(wish: String) -> void:
	var id := wish.get_slice(">", 0)
	if not sim.is_home_view():
		hud.show_toast("You can walk around at home, on Skarra Isle.")
		return
	hud.close_panel()
	set_on_foot(true, true)
	_refresh_marks()
	if id == "festival":
		festival.go_there()
		return
	for thing in _people() + _places():
		if str(thing["id"]) == id:
			if wish.contains(">"):
				thing["action"] = wish.get_slice(">", 1)
			_approach(thing, true)
			return
	if id.begins_with("npc:"):
		hud.show_toast(Loc.f("%s is at home now. Try again by day.", sim.town.short_name(id.get_slice(":", 1))))


func _talk(id: String) -> void:
	var who := id.get_slice(":", 1)
	_talking = id
	var from := walker.position
	folk.end_visit()
	if id.begins_with("npc:"):
		if walker.visible:
			walker.face(folk.spot_of(who))
			folk.hold(who, walker.spot())
		else:
			folk.hold(who)
		sim.talk.talk_to(who)
	else:
		if walker.visible:
			var mate := _staff_node(who)
			if mate != null:
				walker.face(Vector2(mate.position.x, mate.position.z))
			diorama.hold_staff(who, from)
		sim.talk.talk_to_crew(who)
	if hud.is_story_playing():
		_tag.visible = false
		var other := folk.node_of(who) if id.begins_with("npc:") else _staff_node(who)
		_partner = other
		_act(hud.get_dialogue_box().current_line())
		if walker.visible:
			_watch_talk(Vector2(other.position.x, other.position.z), other)
	else:
		_end_talk()


## Cuts to the player and the person standing at a spot, from a side where nothing
## built hides either of them, and gives the picture to the two (no bars, no labels).
func _watch_talk(at: Vector2, other: Node3D = null) -> void:
	_tag.visible = false
	if not walker.visible:
		return
	var seen := Vector3(at.x, map.floor_at(at.x, at.y), at.y)
	rig.set_talking(true, talk_shot(seen, other))
	walker.show_marker(false)
	hud.set_cutscene_chrome_hidden(true)
	diorama.get_world_labels().set_muted(true)


## The view on the player and somebody who stands at `seen`.
func talk_shot(seen: Vector3, other: Node3D) -> Dictionary:
	var body := walker.scale.x
	var sight := SightLine.new()
	sight.gather(world, AABB(walker.position, Vector3.ZERO).expand(seen).grow(maxf(9.0 * body, 9.0)), _extras(other))
	sight.crowd = _crowd(seen)
	return sight.two_shot(seen, walker.position, body, rig.get_yaw(), rig.fov_degrees)


## Everybody else who stands around.
func _crowd(seen: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for node in _extras(null).slice(4) + folk.ids().map(folk.node_of):
		var person := node as Node3D
		if person != null and person.is_visible_in_tree() and person.global_position.distance_to(seen) > 0.3:
			out.append(person.global_position + Vector3(0.0, 0.6 * person.scale.x, 0.0))
	return out


## Who walks about and does not count as something in the way.
func _extras(other: Node3D) -> Array[Node]:
	var out: Array[Node] = [walker, folk, finds, stage]
	if other != null:
		out.append(other)
	for node in town.call("villagers_near", walker.spot(), 99.0) as Array[Node3D]:
		out.append(node)
	for c in diorama.get_staff_about():
		out.append(c["node"] as Node)
	return out


func _on_dialogue_finished(_id: String) -> void:
	if _talking != "":
		_end_talk.call_deferred()


func _end_talk() -> void:
	if hud.is_story_playing():
		return
	folk.hold("")
	diorama.hold_staff("")
	rig.set_talking(false)
	hud.set_cutscene_chrome_hidden(false)
	diorama.get_world_labels().set_muted(false)
	walker.show_marker(true)
	_talking = ""
	for person: Node3D in [_partner, walker]:
		if is_instance_valid(person):
			var acting := CharacterActing.of(person)
			if acting != null:
				acting.rest()
	_partner = null


## Both play the line: who says it, and who hears it.
func _act(line: Dictionary) -> void:
	if not is_instance_valid(_partner) or line.is_empty():
		return
	var mood := Mood.of_line(line)
	var mine := str(line.get("kind", "speech")) != "speech" # the player reads, thinks or remembers
	for person: Node3D in [_partner, walker]:
		if not person.visible:
			continue
		var acting := CharacterActing.of(person)
		if acting == null:
			continue
		var leads := mine == (person == walker)
		acting.voice = hud.get_dialogue_box().is_voicing if leads and not mine else Callable()
		acting.still = HudMotion.is_reduced(hud)
		acting.feel(mood if leads else Mood.answer(mood), leads)


func _staff_node(staff_id: String) -> Node3D:
	for c in diorama.get_staff_about():
		if str(c["id"]) == staff_id:
			return c["node"] as Node3D
	return null


## The scene for a story talk that begins by itself, or from above: its people meet
## in one of a few open places. Empty when the talk needs no stage: face to face on
## foot, or while the camera is somewhere else.
func _stage_talk(dialogue_id: String) -> Dictionary:
	if not sim.is_home_view() or rig.mode != DioramaCamera.ViewMode.DIORAMA or (_talking != "" and walker.visible):
		return {}
	var who: Array[String] = []
	for line: Dictionary in sim.story.get_dialogue(dialogue_id).get("lines", []) as Array:
		var id := CutscenePlayer.seen_in(line)
		if id != "" and id != "owner" and not who.has(id) and folk.node_of(id) != null:
			who.append(id)
	if who.is_empty():
		return {}
	var place: Dictionary = MEETINGS.get(who[0], MEETINGS[""])
	var cast: Array[Dictionary] = [{"who": "owner", "at": place["owner"], "face": who[0]}]
	for i in who.size():
		cast.append({"who": who[i], "at": (place["spots"] as Array)[mini(i, (place["spots"] as Array).size() - 1)], "face": "owner"})
	return {"cast": cast, "view": place["view"]}


# --- Keys and clicks ---

func _unhandled_input(event: InputEvent) -> void:
	if not hud.visible or rig.mode != DioramaCamera.ViewMode.DIORAMA or hud.is_story_playing() or hud.is_modal_open() or _is_travelling():
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_R:
			toggle()
			get_viewport().set_input_as_handled()
		elif key.physical_keycode == KEY_E and is_walking() and _may_move():
			use(_near)
			get_viewport().set_input_as_handled()
		return
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed or not sim.is_home_view():
		return
	var person := person_at(mb.position)
	if not is_walking():
		if not person.is_empty() and _allowed(str(person["id"])):
			use(person)
			get_viewport().set_input_as_handled()
		return
	if hud.get_active_panel() != "":
		return
	get_viewport().set_input_as_handled()
	_click(mb.position, person, mb.double_click)


## Walks to what was clicked and uses it, or just walks there.
func _click(at: Vector2, person: Dictionary, run: bool) -> void:
	var thing := person
	if thing.is_empty():
		var hit := diorama.pick_name(rig.camera, at)
		for place in _places():
			if str(place["id"]) == hit:
				thing = place
	if thing.is_empty():
		var ground := ground_at(at)
		if ground != Vector2.INF:
			walker.go_to(ground, Callable(), run)
		return
	if not _allowed(str(thing["id"])):
		hud.guide.nudge()
		return
	_approach(thing, run)


func _approach(thing: Dictionary, run: bool) -> void:
	var target: Vector2
	if thing.has("rect"):
		var r: Rect2 = (thing["rect"] as Rect2).grow(0.35)
		target = walker.spot().clamp(r.position, r.end)
	else:
		target = thing["at"]
	var away := walker.spot() - target
	if away.length() < 1.2 and not thing.has("rect"):
		use(thing)
		return
	if thing.has("node"):
		target += away.normalized() * 0.85
	if not walker.go_to(target, use.bind(thing), run):
		use(thing)


## Somebody under the pointer, or {}.
func person_at(screen_pos: Vector2) -> Dictionary:
	var cam := rig.camera
	var reach := CLICK_PX * get_viewport().get_visible_rect().size.y / 720.0
	var best: Dictionary = {}
	for p in _people():
		var node := p["node"] as Node3D
		var chest := node.global_position + Vector3(0.0, float(p["height"]) * 0.4 * node.scale.x, 0.0)
		if cam.is_position_behind(chest):
			continue
		var d := cam.unproject_position(chest).distance_to(screen_pos)
		if d < reach:
			reach = d
			best = p
	return best


## Where a click meets the ground, or INF.
func ground_at(screen_pos: Vector2) -> Vector2:
	var from := rig.camera.project_ray_origin(screen_pos)
	var dir := rig.camera.project_ray_normal(screen_pos)
	if dir.y > -0.05:
		return Vector2.INF
	var t := maxf(0.0, (from.y - 5.5) / -dir.y)
	for _i in 400:
		var p := from + dir * t
		var floor_y := map.floor_at(p.x, p.z)
		if p.y <= maxf(floor_y, 0.0):
			return Vector2(p.x, p.z) if floor_y > -50.0 else map.nearest_stand(p.x, p.z, 1.5)
		t += 0.1
	return Vector2.INF


# --- The paper tag over what is within reach ---

func _build_tag() -> void:
	_tag = PanelContainer.new()
	_tag.name = "WalkTag"
	_tag.visible = false
	_tag.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.985, 0.955, 0.885)
	sb.border_color = Color(0.62, 0.52, 0.40)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(7.0)
	sb.content_margin_right = 12.0
	_tag.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag.add_child(row)
	row.add_child(KeyHint.new(PackedStringArray(["E"])))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -3)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	_tag_name = Label.new()
	_tag_name.theme_type_variation = &"HeaderSmall"
	_tag_name.add_theme_font_size_override("font_size", 15)
	words.add_child(_tag_name)
	_tag_detail = Label.new()
	_tag_detail.add_theme_font_size_override("font_size", 13)
	_tag_detail.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	words.add_child(_tag_detail)
	_tag.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			use(_near)
	)
	hud.add_child(_tag)
	hud.move_child(_tag, 0)


func _place_tag() -> void:
	_tag.visible = not _near.is_empty() and _talking == ""
	if not _tag.visible:
		return
	_tag_name.text = str(_near["name"])
	_tag_detail.text = str(_near["detail"])
	_tag_detail.visible = _tag_detail.text != ""
	var top: Vector3
	if _near.has("node"):
		var node := _near["node"] as Node3D
		if not is_instance_valid(node):
			_near = {}
			_tag.visible = false
			return
		top = node.global_position + Vector3(0.0, float(_near["height"]) * node.scale.y, 0.0)
	else:
		top = _near["top"]
	_tag.reset_size()
	var view := hud.size
	var scale_px := view.y / get_viewport().get_visible_rect().size.y
	var p := rig.camera.unproject_position(top) * scale_px - Vector2(_tag.size.x * 0.5, _tag.size.y + 6.0)
	_tag.position = p.clamp(Vector2(12.0, 78.0), view - _tag.size - Vector2(12.0, 78.0)).round()


## The top of a person or place, for the guide's pointer.
func _place_top(id: String) -> Variant:
	if _tag.visible and str(_near.get("id", "")) == id:
		return null # the tag is there already
	if id.begins_with("npc:"):
		var n := folk.node_of(id.get_slice(":", 1))
		return n.global_position + Vector3(0.0, 1.3 * n.scale.y, 0.0) if n != null and n.visible else null
	return diorama.hitbox_top(id)


## A dressing mirror by the office wall.
func _build_mirror() -> void:
	var root := Node3D.new()
	root.name = "DressingMirror"
	root.position = Vector3(MIRROR.x, 0.92, MIRROR.y)
	root.rotation.y = 0.35
	root.add_child(HarborArt.box("Frame", Vector3(0.62, 1.3, 0.07), Vector3(0.0, 0.78, 0.0), HarborArt.mat(HarborArt.TIMBER, 0.9)))
	root.add_child(HarborArt.box("Glass", Vector3(0.48, 1.14, 0.03), Vector3(0.0, 0.79, 0.035), HarborArt.mat(Color(0.74, 0.86, 0.88), 0.25)))
	for x: float in [-0.24, 0.24]:
		root.add_child(HarborArt.box("Foot", Vector3(0.07, 0.07, 0.42), Vector3(x, 0.05, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))
	HarborArt.merge_static(root, "MirrorMesh", false)
	world.add_child(root)


## A fade between two views is running.
func _is_travelling() -> bool:
	var router := get_node_or_null("/root/SceneRouter")
	return router != null and bool(router.call("is_busy"))

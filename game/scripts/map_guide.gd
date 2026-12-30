class_name MapGuide
extends RefCounted
## What the harbor maps show (minimap and big map): where you are, the places, the
## people and the goal of the quest, for whichever harbor is on screen. Reads the
## live harbor, so a map never tells another story than the view.

const BASE_ICONS := {
	"OfficeHitbox": "harbor", "ColdStoreHitbox": "market", "SmokerHitbox": "crate", "NetLoftHitbox": "net",
	"OwnerHitbox": "fish", "BoatHitbox": "boat", "NoticeBoard": "board", "PlotHitbox": "hammer",
	"Project_pella_cafe": "galley", "Project_aquarium": "aquarium", "Project_net_makers_cottage": "net",
	"Project_festival_stage": "star", "Project_boat_club": "trophy", "Project_fish_market_hall": "market",
	"Project_ice_house": "icebox", "Project_ferry_pier": "boat", "Project_slipway": "wrench", "Project_lighthouse": "lighthouse",
}
const ACTION_ICONS := {"market": "market", "boatshed": "wrench", "netloft": "net", "aquarium": "aquarium", "build": "hammer", "crew": "staff"}
const PLACES_EVERY := 1000 # ms; buildings do not run away

var sim: HarborSim
var hud: HarborHUD
var rig: DioramaCamera
var walk: HarborWalk
var branch: Callable # -> BranchDiorama or null

var _places: Array[Dictionary] = []
var _places_at: int = -99999
var _places_of: String = ""


func _init(p_walk: HarborWalk, p_branch: Callable) -> void:
	walk = p_walk
	sim = walk.sim
	hud = walk.hud
	rig = walk.rig
	branch = p_branch


func harbor_id() -> String:
	return sim.view_harbor().id


func title() -> String:
	return Loc.f("Map of %s", "Skarra Isle" if sim.is_home_view() else sim.view_harbor().name)


## The spot in the middle of the minimap.
func focus() -> Vector2:
	if walk.is_walking():
		return walk.walker.spot()
	var pan := rig.get_pan_current()
	return Vector2(pan.x, pan.z)


## You on foot: {at, facing: Vector2}, or {} in the view from above.
func you() -> Dictionary:
	if not walk.is_walking():
		return {}
	var turn := walk.walker.rotation.y
	return {"at": walk.walker.spot(), "facing": Vector2(sin(turn), cos(turn))}


func turn() -> float:
	return deg_to_rad(rig.get_yaw())


func area_name(at: Vector2) -> String:
	if not sim.is_home_view():
		return sim.view_harbor().name if at.y > -4.4 else (branch.call() as BranchDiorama).scenery.landmark_name
	if at.x < -11.9 and at.y > -10.2:
		return "The Beach"
	if at.x > 9.5 and at.y > -10.2:
		return "The Headland"
	if at.y < -8.6:
		return "Lyngvik Town"
	return "The Pier" if at.y > 1.6 else "Skarra Harbor"


## {id, name, detail, at, icon, seen, walk}
func places() -> Array[Dictionary]:
	var now := Time.get_ticks_msec()
	if now - _places_at < PLACES_EVERY and _places_of == harbor_id():
		return _places
	_places_at = now
	_places_of = harbor_id()
	_places = _home_places() if sim.is_home_view() else _branch_places()
	return _places


## Something was just visited or built.
func forget() -> void:
	_places_at = -99999


func _home_places() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for thing in walk.list_places():
		var id := str(thing["id"])
		var icon := str(BASE_ICONS.get(id, ""))
		if icon == "" and id.begins_with("Plot"):
			icon = str(ACTION_ICONS.get(str(thing["action"]), "hammer"))
		if icon == "":
			continue # a mirror, a second boat, the record board
		var at: Vector2 = (thing["rect"] as Rect2).get_center() if thing.has("rect") else thing["at"]
		out.append({"id": id, "name": str(thing["name"]), "detail": str(thing["detail"]), "at": at, "icon": icon, "seen": sim.places.is_seen(id), "walk": true})
	for project: Dictionary in sim.town.get_projects(): # a finished one with nothing to do inside is still a landmark
		var id := "Project_" + str(project["id"])
		if HarborWalk.BUILDING_FRONTS.has(str(project["id"])) and not out.any(func(p: Dictionary) -> bool: return p["id"] == id):
			out.append({"id": id, "name": str(project["name"]), "detail": "", "at": HarborWalk.BUILDING_FRONTS[str(project["id"])], "icon": str(BASE_ICONS.get(id, "pin")), "seen": true, "walk": true})
	return out


func _branch_places() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var there := branch.call() as BranchDiorama
	for spec: Dictionary in there.map_places():
		var id := str(spec["id"])
		var icon := str(BASE_ICONS.get(id, ""))
		if id == "PlotHitbox":
			icon = str(ACTION_ICONS.get(str(spec["action"]), "crate"))
		spec["icon"] = str(spec.get("icon", icon))
		spec["seen"] = true
		spec["walk"] = false
		out.append(spec)
	return out


## {id, name, at, picture, mark}
func people() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not sim.is_home_view():
		return out
	for id in walk.folk.ids():
		if walk.folk.is_about(id):
			out.append({"id": "npc:" + id, "name": sim.town.short_name(id), "at": walk.folk.spot_of(id), "picture": "res://assets/crew/%s.png" % id, "mark": sim.talk.mark_of(id)})
	return out


## Where the first day or else the quest on the card sends you: {id, at, where}, or {}.
func goal() -> Dictionary:
	if hud.guide != null and hud.guide.is_running():
		return _find(str(hud.guide.current_step().get("place", "")))
	return quest_goal()


## The place of the quest on the card. `where` names it: a house, or the part of
## the island a person or thing is in.
func quest_goal() -> Dictionary:
	var obj := QuestJump.first_open_objective(sim.quests.get_focused_quest())
	return {} if obj.is_empty() else _find(_place_of(obj))


func _find(id: String) -> Dictionary:
	if id == "" or not sim.is_home_view():
		return {}
	if id.begins_with("npc:"):
		var who := id.trim_prefix("npc:")
		if not walk.folk.ids().has(who) or not walk.folk.is_about(who):
			return {}
		var spot := walk.folk.spot_of(who)
		return {"id": id, "at": spot, "where": area_name(spot)}
	for place in places():
		if str(place["id"]) == id:
			return {"id": id, "at": place["at"], "where": str(place["name"])}
	for thing in walk.finds.list():
		if str(thing["id"]) == id:
			return {"id": id, "at": thing["at"], "where": area_name(thing["at"])}
	return {}


func _place_of(obj: Dictionary) -> String:
	var to := QuestJump.resolve(sim, obj)
	var target := str(to["target_id"])
	match str(obj.get("kind", "")):
		"talk", "answer":
			return "npc:" + target
		"find":
			return target
		"restore_project":
			return "Project_" + target
		"cook":
			return "Project_" + SimKitchen.PROJECT
	return sim.places.place_for(str(to["panel"]))


## Walks to a place or person; from above, and in a branch harbor, the view moves.
func go(id: String) -> void:
	hud.close_panel()
	if hud.guide != null and not hud.guide.allows_place(id):
		hud.guide.nudge()
	elif sim.is_home_view():
		walk.go_and_use(id)
	else:
		for place in places():
			if str(place["id"]) == id:
				rig.look_at_spot(place["at"])

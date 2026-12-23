class_name CrewJobs
extends RefCounted
## Where each crew member works in the harbor: their job title or the station
## the player gave them decides it, so a cook stands at the stove and a
## deckhand walks between the boats and the cold store. Plain rules, no nodes.

## Working spots on the Skarra pier: where to stand, which way to face, what to do.
const STATIONS: Dictionary = {
	"office": {"pos": Vector3(0.0, 0.92, 2.3), "yaw": 0.0, "anim": "Idle"},
	"cold": {"pos": Vector3(3.75, 0.92, 2.7), "yaw": PI, "anim": "PickUp"},
	"smoker": {"pos": Vector3(5.12, 0.92, -2.4), "yaw": -PI * 0.5, "anim": "Work"},
	"berth": {"pos": Vector3(-2.4, 0.92, 4.1), "yaw": 0.0, "anim": "PickUp"},
	"boat_work": {"pos": Vector3(-1.6, 0.92, 3.9), "yaw": -0.5, "anim": "Work"},
	"midpier": {"pos": Vector3(0.8, 0.92, 2.1), "yaw": 0.0, "anim": "Idle"},
	"finger": {"pos": Vector3(4.1, 0.82, 5.6), "yaw": 0.0, "anim": "Work"},
	"netloft": {"pos": Vector3(-2.5, 0.92, 2.6), "yaw": -PI * 0.5, "anim": "Work"},
}
## Outdoor rounds per job, for crew without a room of their own.
const ROUNDS: Dictionary = {
	"skipper": ["berth", "office", "finger"],
	"deckhand": ["berth", "cold", "netloft", "finger"],
	"processor": ["smoker", "cold"],
	"mechanic": ["boat_work", "netloft", "finger"],
	"clerk": ["office", "cold"],
	"cook": ["cold", "midpier"],
}
## Rooms a job works in when they are built and free, best first.
const ROLE_ROOMS: Dictionary = {
	"clerk": ["office", "sales_counter"],
	"mechanic": ["boat_shed"],
	"cook": ["crew_mess"],
}
## Spots inside each cut-away room, from its center.
const ROOM_POSTS: Dictionary = {
	"office": [
		{"pos": Vector3(0.4, 0.16, 0.0), "yaw": PI, "anim": "Sit"},
		{"pos": Vector3(-1.2, 0.16, 0.5), "yaw": 0.6, "anim": "Idle"},
	],
	"sales_counter": [{"pos": Vector3(0.1, 0.16, 0.0), "yaw": 0.0, "anim": "Idle"}],
	"boat_shed": [
		{"pos": Vector3(0.3, 0.16, 1.05), "yaw": PI, "anim": "Work"},
		{"pos": Vector3(-1.15, 0.16, 0.1), "yaw": PI * 0.5, "anim": "Work"},
	],
	"crew_mess": [
		{"pos": Vector3(-1.0, 0.16, -0.25), "yaw": PI, "anim": "Work"},
	],
	"training_shed": [
		{"pos": Vector3(0.4, 0.16, 0.35), "yaw": PI, "anim": "HoldRod"},
		{"pos": Vector3(-0.35, 0.16, 0.05), "yaw": 2.5, "anim": "HoldRod"},
	],
	"bait_station": [{"pos": Vector3(0.5, 0.16, 0.0), "yaw": PI, "anim": "Work"}],
	"aquarium": [{"pos": Vector3(0.6, 0.16, 0.58), "yaw": PI, "anim": "Work"}],
	"cannery": [
		{"pos": Vector3(0.2, 0.16, 0.12), "yaw": PI, "anim": "Work"},
		{"pos": Vector3(-0.7, 0.16, 0.12), "yaw": PI, "anim": "Work"},
	],
}
## Resting crew: at the mess table, else sitting on the open deck.
const MESS_SEATS: Array[Dictionary] = [
	{"pos": Vector3(-0.35, 0.16, 0.7), "yaw": PI, "anim": "Sit"},
	{"pos": Vector3(0.35, 0.16, 0.7), "yaw": PI, "anim": "Sit"},
	{"pos": Vector3(0.0, 0.16, -0.36), "yaw": 0.0, "anim": "Sit"},
]
const DECK_SEATS: Array[Dictionary] = [
	{"pos": Vector3(0.8, 0.92, 2.1), "yaw": 0.0, "anim": "Sit"},
	{"pos": Vector3(1.55, 0.92, 2.2), "yaw": 0.2, "anim": "Sit"},
	{"pos": Vector3(-0.8, 0.92, 2.1), "yaw": -0.2, "anim": "Sit"},
]


## One job per member, in order:
## {"id", "room": room kind or "", "post": spot or {}, "rounds": station ids}.
## A post means standing still there (in "room", or on the deck when it is "").
static func assign(members: Array[Dictionary], rooms: Array[String], smoker_open: bool) -> Array[Dictionary]:
	var used := {} # room kind -> posts taken
	var jobs: Array[Dictionary] = []
	jobs.resize(members.size())
	# Stations the player picked come before the ones a job picks for itself.
	for own_choice: bool in [false, true]:
		for i in members.size():
			var assignment := str(members[i].get("assignment", ""))
			var fixed := assignment in ["rest", "training"] or assignment.begins_with("room:")
			if fixed != own_choice:
				jobs[i] = _job(members[i], assignment, rooms, smoker_open, used)
	return jobs


static func _job(member: Dictionary, assignment: String, rooms: Array[String], smoker_open: bool, used: Dictionary) -> Dictionary:
	var out := {"id": str(member["id"]), "room": "", "post": {}, "rounds": []}
	var role := str(member.get("role", "deckhand"))
	if assignment == "rest":
		if rooms.has("crew_mess") and _take(out, "crew_mess", "seat", MESS_SEATS, used):
			return out
		if _take(out, "", "deck", DECK_SEATS, used):
			return out
	var wanted: Array = ROLE_ROOMS.get(role, [])
	if assignment == "training":
		wanted = ["training_shed"]
	elif assignment.begins_with("room:"):
		wanted = [assignment.trim_prefix("room:")]
	for kind: String in wanted:
		if rooms.has(kind) and ROOM_POSTS.has(kind) and _take(out, kind, kind, ROOM_POSTS[kind], used):
			return out
	var rounds: Array = (ROUNDS.get(role, ROUNDS["deckhand"]) as Array).duplicate()
	if assignment in ["room:cold_store", "room:smoker", "room:net_loft"]:
		rounds = {"room:cold_store": ["cold", "berth"], "room:smoker": ["smoker", "cold"], "room:net_loft": ["netloft", "berth"]}[assignment]
	if not smoker_open and rounds.has("smoker"):
		rounds = ["cold", "berth"]
	out["rounds"] = rounds
	return out


static func _take(out: Dictionary, room: String, key: String, posts: Array, used: Dictionary) -> bool:
	var n := int(used.get(key, 0))
	if n >= posts.size():
		return false
	used[key] = n + 1
	out["room"] = room
	out["post"] = posts[n]
	return true

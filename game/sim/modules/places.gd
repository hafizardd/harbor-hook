class_name SimPlaces
extends SimModule
## Which places on Skarra the player has walked up to. A panel's button and key
## open only after one of its places was visited, so a new player learns where
## things are before the shortcuts take over. Only a new harbor starts closed:
## saves from before this, New Game+ and sims made in code know every place.

## Panel -> the places that open it. The first one is where the player is sent.
const PLACES_OF := {
	"fish": ["OwnerHitbox"],
	"market": ["ColdStoreHitbox", "Project_fish_market_hall"],
	"trip": ["OfficeHitbox", "BoatHitbox"],
	"chart": ["OfficeHitbox", "BoatHitbox"],
	"staff": ["OfficeHitbox"],
	"build": ["OfficeHitbox"],
	"netloft": ["NetLoftHitbox", "Project_net_makers_cottage"],
	"town": ["NoticeBoard", TOWN],
}
const PLACE_NAMES := {
	"OwnerHitbox": "the end of the pier",
	"ColdStoreHitbox": "the Cold Store",
	"OfficeHitbox": "the Harbor Office",
	"BoatHitbox": "your boat",
	"NetLoftHitbox": "the Net Loft",
	"NoticeBoard": "the Notice Board in Lyngvik",
}
## Everybody and everything in Lyngvik counts as having been in town.
const TOWN := "Town"

var strict: bool = false
var seen: Dictionary = {} # place id -> true


func module_id() -> String:
	return "places"


## A new harbor: nothing is known yet.
func begin() -> void:
	strict = true
	seen.clear()


func is_seen(place_id: String) -> bool:
	return not strict or seen.has(place_id)


func is_known(panel_id: String) -> bool:
	if not strict or not PLACES_OF.has(panel_id):
		return true
	for place: String in PLACES_OF[panel_id]:
		if seen.has(place):
			return true
	return false


## The player is there. Returns the panels this opens for the first time.
func visit(place_id: String) -> Array[String]:
	var opened: Array[String] = []
	if is_seen(place_id):
		return opened
	var before := PLACES_OF.keys().filter(is_known)
	seen[place_id] = true
	if place_id.begins_with("npc:") or place_id.begins_with("Project_"):
		seen[TOWN] = true
	for panel: String in PLACES_OF:
		if is_known(panel) and not before.has(panel):
			opened.append(panel)
	return opened


## Where to go for a panel: the place's id, and its name in a sentence.
func place_for(panel_id: String) -> String:
	return str((PLACES_OF[panel_id] as Array)[0]) if PLACES_OF.has(panel_id) else ""


func place_name(place_id: String) -> String:
	return Loc.t(str(PLACE_NAMES.get(place_id, "")))


func to_dict() -> Dictionary:
	return {"strict": strict, "seen": seen.keys()}


func from_dict(data: Dictionary) -> void:
	strict = bool(data.get("strict", false))
	seen.clear()
	for id: Variant in data.get("seen", []) as Array:
		seen[str(id)] = true

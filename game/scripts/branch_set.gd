class_name BranchSet
extends Node3D
## Base for the static scenery of a branch harbor (M16). SaltbridgeSet and
## KestrelSet build the land, quay, piers, houses and set pieces; everything
## live (rooms, crates, boats, crew, ferry) belongs to BranchDiorama, which
## reads the anchors below. All branches share one ground plan so the hand
## fishing spots and the crew paths work everywhere:
##   land and houses at z < -4, working deck at DECK_Y for z -4.4..2.6,
##   finger pier to z 7.4 at x 2.6..5.8, open sea towards +z.

const DECK_Y: float = 1.0
const FINGER_Y: float = 0.8
const DECK_RECT := Rect2(-7.6, -4.4, 15.2, 7.0) # x, z, w, d
const FINGER_RECT := Rect2(2.6, 2.6, 3.2, 4.8)
const ANGLER_POS := Vector3(4.2, FINGER_Y, 6.6)
const PLOT_CENTERS: Dictionary = {
	"a": Vector3(-4.6, DECK_Y, -1.7),
	"b": Vector3(0.1, DECK_Y, -1.7),
	"c": Vector3(4.9, DECK_Y, -1.7),
}
## Boats lie parallel to x. Berth 1 needs a boat length clear either side.
const BERTHS: Array[Vector3] = [Vector3(-3.2, 0.15, 4.6), Vector3(-7.6, 0.15, 6.8), Vector3(8.6, 0.15, 5.0)]
const SEA_SPOTS: Array[Vector3] = [Vector3(-9.0, 0.15, 14.5), Vector3(-13.0, 0.15, 17.0), Vector3(10.0, 0.15, 17.5)]
const FERRY_DOCK := Vector3(13.6, 0.1, 3.4)
const FERRY_AWAY := Vector3(34.0, 0.1, 30.0)
## Clear standing spots on the deck; crew walk straight between neighbours.
const WAYPOINTS: Array[Vector3] = [
	Vector3(-6.4, DECK_Y, 1.6), Vector3(-3.2, DECK_Y, 1.9), Vector3(-0.9, DECK_Y, 1.4),
	Vector3(1.9, DECK_Y, 1.7), Vector3(4.2, DECK_Y, 1.9), Vector3(6.6, DECK_Y, 1.4),
]

## Water shader input: two foam rectangles (center x, z, half x, z), and the
## branch's own baked shoreline mask ("" = none).
var foam_rect_a := Vector4(0.0, -0.9, 7.6, 3.5)
var foam_rect_b := Vector4(4.2, 5.0, 1.6, 2.4)
var shore_mask_path: String = ""
var shore_bounds := Vector4(-48.0, -48.0, 96.0, 96.0)
var pan_bounds := Rect2(-10.0, -11.0, 22.0, 17.0)
## Second camera bookmark (key 2): the town or the lighthouse.
var landmark := Vector2(0.0, -9.0)
## Where it really stands, when the camera looks at another spot to show it.
var landmark_on_map := Vector2.INF
var landmark_zoom: int = 1
var landmark_name: String = "Town"
var landmark_icon: String = "town"
var time_of_day: TimeOfDay


func build(p_time_of_day: TimeOfDay) -> void:
	time_of_day = p_time_of_day


## Shows the set pieces of a branch tier (tier 2 adds a berth jetty).
func apply_tier(_tier: int, _animate: bool = true) -> void:
	pass


## Photo mode changes the hour while the harbor stands still.
func refresh_lighthouse() -> void:
	pass


func set_weather_wind(_wind: Vector2, _wave_height: float = 0.07) -> void:
	pass

class_name SimHarborLayout
extends SimModule
## Harbor buildings and their upgrade levels.
## v4 (M11) adds tiers, plots and construction here.

const SMOKER_COST: float = 140.0
const COLD_STORE_COST: float = 160.0
const NET_LOFT_COST: float = 120.0
const BAIT_STATION_COST: float = 90.0

var cold_store_level: int = 1
var smoker_unlocked: bool = false
var net_loft_level: int = 1
var bait_station_unlocked: bool = false


func module_id() -> String:
	return "harbor_layout"


func unlock_smoker() -> bool:
	var s := sim()
	if smoker_unlocked or s.company.money < SMOKER_COST:
		return false
	s.company.add_money(-SMOKER_COST)
	smoker_unlocked = true
	s.upgrades_changed.emit()
	return true


func upgrade_cold_store() -> bool:
	var s := sim()
	if cold_store_level >= 2 or s.company.money < COLD_STORE_COST:
		return false
	s.company.add_money(-COLD_STORE_COST)
	cold_store_level = 2
	s.upgrades_changed.emit()
	return true


func upgrade_net_loft() -> bool:
	var s := sim()
	if net_loft_level >= 2 or s.company.money < NET_LOFT_COST:
		return false
	s.company.add_money(-NET_LOFT_COST)
	net_loft_level = 2
	s.crew.recompute_crew_skill()
	s.upgrades_changed.emit()
	return true


## The Bait Station turns grade-D and small hand-caught fish into bait (§8.2).
func unlock_bait_station() -> bool:
	var s := sim()
	if bait_station_unlocked or s.company.money < BAIT_STATION_COST:
		return false
	s.company.add_money(-BAIT_STATION_COST)
	bait_station_unlocked = true
	s.upgrades_changed.emit()
	return true


func to_dict() -> Dictionary:
	return {
		"cold_store_level": cold_store_level,
		"smoker_unlocked": smoker_unlocked,
		"net_loft_level": net_loft_level,
		"bait_station_unlocked": bait_station_unlocked,
	}


func from_dict(data: Dictionary) -> void:
	cold_store_level = int(data.get("cold_store_level", 1))
	smoker_unlocked = bool(data.get("smoker_unlocked", false))
	net_loft_level = int(data.get("net_loft_level", 1))
	bait_station_unlocked = bool(data.get("bait_station_unlocked", false))

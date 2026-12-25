class_name SimCalendar
extends SimModule
## Day / season / year clock.

const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
const DAYS_PER_SEASON: int = 30

## Hour of the day on TimeOfDay's 0..1 scale, kept so a loaded harbor goes on
## where it stopped. The harbor scene writes it; the rules never read it.
const MORNING: float = 0.18

var total_days: int = 0
var year: int = 1
var season_index: int = 0
var day_of_season: int = 1
var clock: float = MORNING


func module_id() -> String:
	return "calendar"


## Moves the clock one day. Returns true when the year rolled over.
func advance() -> bool:
	total_days += 1
	day_of_season += 1
	if day_of_season > DAYS_PER_SEASON:
		day_of_season = 1
		season_index += 1
		if season_index >= SEASONS.size():
			season_index = 0
			year += 1
			return true
	return false


func get_season() -> String:
	return SEASONS[season_index]


func get_date_string() -> String:
	return date_text([year, season_index, day_of_season])


## Saves keep a date as [year, season, day], so it reads in any language.
static func date_text(date: Array) -> String:
	return Loc.f("Year %d, %s Day %d", [int(date[0]), SEASONS[int(date[1])].capitalize(), int(date[2])])


func to_dict() -> Dictionary:
	return {
		"total_days": total_days,
		"year": year,
		"season_index": season_index,
		"day_of_season": day_of_season,
		"clock": clock,
	}


func from_dict(data: Dictionary) -> void:
	total_days = int(data.get("total_days", 0))
	year = int(data.get("year", 1))
	season_index = clampi(int(data.get("season_index", 0)), 0, SEASONS.size() - 1)
	day_of_season = clampi(int(data.get("day_of_season", 1)), 1, DAYS_PER_SEASON)
	clock = clampf(float(data.get("clock", MORNING)), 0.0, 1.0)

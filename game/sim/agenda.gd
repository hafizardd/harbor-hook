class_name SimAgenda
extends RefCounted
## Everything with a date (#291), read from the sim for the calendar: festivals,
## the council vote, birthdays, quest and contract deadlines, boats and freight on
## their way, works in progress and the season's end. It keeps nothing itself.

const YEAR_DAYS := SimCalendar.DAYS_PER_SEASON * 4
## Icons on a day, most important first.
const ORDER: Array[String] = ["festival", "vote", "quest", "contract", "birthday", "boat", "freight", "works", "season"]


## Days since Year 1, Spring Day 1.
static func day_number(year: int, season_index: int, day: int) -> int:
	return (year - 1) * YEAR_DAYS + season_index * SimCalendar.DAYS_PER_SEASON + day - 1


static func today(sim: HarborSim) -> int:
	return day_number(sim.calendar.year, sim.calendar.season_index, sim.calendar.day_of_season)


## [year, season index, day] for a day number.
static func date_of(number: int) -> Array[int]:
	var in_year := number % YEAR_DAYS
	return [number / YEAR_DAYS + 1, in_year / SimCalendar.DAYS_PER_SEASON, in_year % SimCalendar.DAYS_PER_SEASON + 1]


## Dated things from `first` to `last` (day numbers), sorted:
## {day, kind, icon, title, text, panel}.
static func items(sim: HarborSim, first: int, last: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var now := today(sim)
	for year in range(first / YEAR_DAYS + 1, last / YEAR_DAYS + 2):
		for fest in sim.events.festivals:
			var day := day_number(year, SimCalendar.SEASONS.find(str(fest["season"])), int(fest["day"]))
			_add(out, day, "festival", str(fest["icon"]), str(fest["name"]), str(fest["text"]), "")
		for npc: Dictionary in sim.town.get_npcs(false):
			var born: Array = npc.get("birthday", []) as Array
			if born.size() == 2:
				_add(out, day_number(year, SimCalendar.SEASONS.find(str(born[0])), int(born[1])), "birthday", "gift",
					Loc.f("%s's birthday", str(npc["short_name"])), "A gift counts three times on this day.", "town")
		for season in SimCalendar.SEASONS.size():
			_add(out, day_number(year, season, 1), "season", "calendar", Loc.f("%s begins", SimCalendar.SEASONS[season].capitalize()), "Time to choose a new season goal.", "")
	if sim.events.called_contest >= 0:
		_add(out, sim.events.called_contest, "festival", str(SimEvents.CALLED["icon"]), str(SimEvents.CALLED["name"]), str(SimEvents.CALLED["text"]), "")
	if sim.events.called_vote >= 0:
		_add(out, sim.events.called_vote, "vote", "town", "The Council Vote", "Lyngvik chooses who looks after the bay.", "town")
	for quest in sim.quests.get_quests_by_type("", "active"):
		if int(quest["days_left"]) >= 0:
			_add(out, now + int(quest["days_left"]), "quest", "quest", str(quest["title"]), "Last day for this quest.", "quests")
	for contract in sim.quests.active_contracts:
		var view := sim.quests.get_contract_view(contract)
		_add(out, now + maxi(0, int(view["days_left"])), "contract", "contract", str(view["title"]), "The delivery is due.", "quests")
	for h in sim.get_harbors():
		for trip: Dictionary in h.fleet.trips:
			var days := int(trip.get("days_remaining", 0))
			if str(trip.get("phase", "")) == "provision":
				days += int(trip.get("total_sea_days", 0))
			_add(out, now + maxi(1, days), "boat", "boat", Loc.f("%s comes home", str(h.fleet.get_boat(str(trip.get("boat_id", ""))).get("name", "The boat"))), str(trip.get("ground_name", "")), "trip")
		var works := h.layout.get_construction()
		if not works.is_empty():
			_add(out, now + int(works["days_left"]), "works", "hammer", Loc.f("%s is finished", str((works["info"] as Dictionary).get("name", "Harbor"))), h.name, "build")
	for load_out in sim.freight.shipments:
		_add(out, now + int(load_out["days_left"]), "freight", "crate", Loc.f("Ferry to %s arrives", sim.get_harbor(str(load_out["to"])).name), "", "")
	out = out.filter(func(it: Dictionary) -> bool: return int(it["day"]) >= first and int(it["day"]) <= last)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["day"]) != int(b["day"]):
			return int(a["day"]) < int(b["day"])
		return ORDER.find(str(a["kind"])) < ORDER.find(str(b["kind"])))
	return out


## The next festival or vote after today: the item plus "in_days".
static func next_festival(sim: HarborSim) -> Dictionary:
	var now := today(sim)
	for it in items(sim, now, now + YEAR_DAYS):
		if str(it["kind"]) in ["festival", "vote"]:
			it["in_days"] = int(it["day"]) - now
			return it
	return {}


static func _add(out: Array[Dictionary], day: int, kind: String, icon: String, title: String, text: String, panel: String) -> void:
	out.append({"day": day, "kind": kind, "icon": icon, "title": title, "text": text, "panel": panel})

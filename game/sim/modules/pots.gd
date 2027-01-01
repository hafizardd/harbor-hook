class_name SimPots
extends SimModule
## Crab and lobster pots (#112). Each harbor owns up to six. A string of one to
## three goes out at one of the harbor's grounds, needs no boat, and costs one
## bait per pot. It is ready after three days and best until day five; after
## that the catch thins out, and from day eleven the pots are empty. Waiting never
## loses a pot, a storm over the ground can.

const DATA_PATH := "res://data/pots.json"
const UNLOCK := "gear:pots"
## Set after the first haul: from then on the player knows where pots go.
const LEARNED_FLAG := "pots_learned"

static var _data: Dictionary = {}

## Pots this harbor owns, in the water or not.
var owned: int = 0
## Strings in the water: {id, ground_id, count, live_bait, set_day}.
var strings: Array[Dictionary] = []


func module_id() -> String:
	return "pots"


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH)) as Dictionary
	return _data


static func number(key: String) -> int:
	return int(data()[key])


# --- What there is ---

func pots_out() -> int:
	var total := 0
	for s in strings:
		total += int(s["count"])
	return total


func pots_free() -> int:
	return maxi(0, owned - pots_out())


func strings_at(ground_id: String) -> Array[Dictionary]:
	return strings.filter(func(s: Dictionary) -> bool: return str(s["ground_id"]) == ground_id)


func get_string(string_id: int) -> Dictionary:
	for s in strings:
		if int(s["id"]) == string_id:
			return s
	return {}


## Grounds of this harbor where pots catch something.
func pot_grounds() -> Array[Dictionary]:
	return sim().home.fleet.grounds.filter(func(g: Dictionary) -> bool:
		return str(g.get("harbor", SimHarbor.HOME)) == harbor_id and not sim().species_db.pot_species(str(g["id"])).is_empty())


func days_out(string: Dictionary) -> int:
	return sim().calendar.total_days - int(string["set_day"])


func is_ready(string: Dictionary) -> bool:
	return days_out(string) >= number("ready_day")


## Share of a full catch after that many days in the water.
static func soak_factor(days: int) -> float:
	if days < number("ready_day") or days > number("empty_after"):
		return 0.0
	return 1.0 - float(data()["fade_per_day"]) * float(maxi(0, days - number("best_until")))


## What the pots wait for, in one line for the quest card, or "".
func status_line() -> String:
	var ready := 0
	var soonest := 0
	for s in strings:
		if is_ready(s):
			ready += int(s["count"])
		else:
			var left := number("ready_day") - days_out(s)
			soonest = left if soonest == 0 else mini(soonest, left)
	if ready > 0:
		return "1 pot ready to haul in. Open the Sea Chart (M)." if ready == 1 else Loc.f("%d pots ready to haul in. Open the Sea Chart (M).", ready)
	if soonest > 0:
		return "Your pots are ready tomorrow." if soonest == 1 else Loc.f("Your pots are ready in %d days.", soonest)
	if owned > 0 and not bool(sim().story.get_flag(LEARNED_FLAG, false)):
		return "Your pot is still on the quay. Set it on the Sea Chart (M)."
	return ""


## "soaking", "best", "fading" or "empty".
func state(string: Dictionary) -> String:
	var days := days_out(string)
	if days < number("ready_day"):
		return "soaking"
	if days <= number("best_until"):
		return "best"
	return "fading" if days <= number("empty_after") else "empty"


## Days until the next storm in the forecast at a ground, or -1.
func storm_in(ground_id: String) -> int:
	var forecast := sim().weather.get_forecast(-1, ground_id)
	for i in forecast.size():
		if bool(forecast[i]["is_storm"]):
			return int(forecast[i]["day_offset"])
	return -1


# --- Buy, set, haul ---

func buy_reason() -> String:
	var s := sim()
	var task := s.unlocks.reason(UNLOCK)
	if task != "":
		return Loc.f("%s.", task)
	if pot_grounds().is_empty():
		return "No crab or lobster grounds near this harbor."
	if owned >= number("max_per_harbor"):
		return Loc.f("This harbor has room for %d pots.", number("max_per_harbor"))
	if s.company.money < float(number("cost")):
		return Loc.f("Need $%d for a pot.", number("cost"))
	return ""


func buy() -> Dictionary:
	var why := buy_reason()
	if why != "":
		return {"ok": false, "reason": why}
	var s := sim()
	var cost := float(number("cost"))
	s.company.add_money(-cost)
	s.get_harbor(harbor_id).book("pots", cost)
	owned += 1
	_changed()
	return {"ok": true, "reason": "", "owned": owned}


## Why `count` pots cannot go out at a ground, or "".
func set_reason(ground_id: String, count: int = 1) -> String:
	var s := sim()
	var ground: Dictionary = s.home.fleet.grounds_by_id.get(ground_id, {})
	if ground.is_empty() or s.species_db.pot_species(ground_id).is_empty():
		return "Nothing here goes into a pot."
	if str(ground.get("harbor", SimHarbor.HOME)) != harbor_id:
		return "Another harbor sets pots here."
	if not bool(ground.get("available", false)) or not s.get_harbor(harbor_id).fleet.is_ground_unlocked(ground_id):
		return "This ground is not open yet."
	if count < 1 or count > number("max_string"):
		return Loc.f("A string holds 1 to %d pots.", number("max_string"))
	if pots_free() < count:
		return "No pots yet. The Net Loft (L) sells them." if owned == 0 else Loc.f("Only %d of %d pots free.", [pots_free(), owned])
	if s.tackle.bait_total() < count:
		return Loc.f("Needs %d bait, you have %d. The Net Loft (L) makes bait from fish.", [count, s.tackle.bait_total()])
	return ""


func set_pots(ground_id: String, count: int) -> Dictionary:
	var why := set_reason(ground_id, count)
	if why != "":
		return {"ok": false, "reason": why}
	var s := sim()
	# Cut bait goes first; live bait is worth more on a hook.
	var cut := mini(count, s.tackle.bait_cut)
	s.tackle.bait_cut -= cut
	s.tackle.bait_live -= count - cut
	var string := {
		"id": s.next_id(),
		"ground_id": ground_id,
		"count": count,
		"live_bait": count - cut,
		"set_day": s.calendar.total_days,
	}
	strings.append(string)
	_changed()
	return {"ok": true, "reason": "", "string": string}


## Lifts a string. Too early or too late brings the pots home empty.
func haul(string_id: int) -> Dictionary:
	var string := get_string(string_id)
	if string.is_empty():
		return {"ok": false, "reason": "Those pots are already ashore."}
	var s := sim()
	var ground_id := str(string["ground_id"])
	var result := CatchResult.new()
	result.location = ground_id
	result.season = s.get_season()
	var factor := soak_factor(days_out(string))
	var fresh := state(string) == "best"
	if factor > 0.0:
		for sp in s.species_db.pot_species(ground_id):
			_fill(result, sp, string, factor, fresh)
	strings.erase(string)
	if factor > 0.0:
		s.story.set_flag(LEARNED_FLAG, true)
	var crates: Array = s.with_harbor(harbor_id, func() -> Array[Dictionary]: return s.inventory.ingest_catch_result(result))
	_changed()
	return {"ok": true, "reason": "", "caught": result.catches.size(), "crates": crates, "text": _haul_text(result)}


func _fill(result: CatchResult, sp: Dictionary, string: Dictionary, factor: float, fresh: bool) -> void:
	var s := sim()
	var sp_id := str(sp["id"])
	var ground_id := str(string["ground_id"])
	var per_pot := float((data()["per_pot"] as Dictionary)[sp_id]) * factor
	per_pot *= clampf(s.ecology.get_stock(ground_id, sp_id) / 70.0, 0.1, 1.0)
	for i in int(string["count"]):
		var expected := per_pot * (float(data()["live_bait_mult"]) if i < int(string["live_bait"]) else 1.0)
		for _n in int(expected + s.rng.randf()):
			result.add_catch(sp, 0.7 if fresh else 0.5, false, s.rng)
			s.ecology.record_pot_catch(ground_id, sp_id, float(data()["stock_pressure"]))


static func _haul_text(result: CatchResult) -> String:
	if result.catches.is_empty():
		return "The pots came up empty."
	var counts := {}
	for c in result.catches:
		var fish := str(c["species_name"])
		counts[fish] = int(counts.get(fish, 0)) + 1
	var parts: Array[String] = []
	for fish: String in counts:
		parts.append(Loc.f("%dx %s", [int(counts[fish]), fish]))
	return Loc.f("Hauled %s.", Loc.join(", ", parts))


# --- Days ---

func tick_day() -> void:
	if strings.is_empty():
		return
	var s := sim()
	for string: Dictionary in strings.duplicate():
		var ground_id := str(string["ground_id"])
		var ground_name := str((s.home.fleet.grounds_by_id[ground_id] as Dictionary)["name"])
		if bool(s.weather.get_ground_weather(ground_id)["is_storm"]):
			var lost := 0
			for _i in int(string["count"]):
				lost += int(s.rng.randf() < float(data()["storm_wreck_chance"]))
			if lost > 0:
				owned -= lost
				string["count"] = int(string["count"]) - lost
				string["live_bait"] = mini(int(string["live_bait"]), int(string["count"]))
				if int(string["count"]) == 0:
					strings.erase(string)
				s.emit_local(&"pots_wrecked", [{"ground_name": ground_name, "lost": lost}])
		if int(string["count"]) > 0 and days_out(string) == number("ready_day"):
			s.emit_local(&"pots_ready", [{"ground_name": ground_name, "count": int(string["count"])}])
	_changed()


func _changed() -> void:
	sim().emit_local(&"pots_changed")


# --- Save / load ---

func to_dict() -> Dictionary:
	return {"owned": owned, "strings": strings.duplicate(true)}


## Saves from before the pots load with none.
func from_dict(data_in: Dictionary) -> void:
	strings.clear()
	for raw in SimModule.copy_dict_array(data_in.get("strings", [])):
		if sim().home.fleet.grounds_by_id.has(str(raw.get("ground_id", ""))) and int(raw.get("count", 0)) > 0:
			strings.append({
				"id": int(raw.get("id", 0)),
				"ground_id": str(raw["ground_id"]),
				"count": int(raw["count"]),
				"live_bait": int(raw.get("live_bait", 0)),
				"set_day": int(raw.get("set_day", 0)),
			})
	owned = maxi(int(data_in.get("owned", 0)), pots_out())

class_name SimEvents
extends SimModule
## Random harbor events with choices, and the yearly Harbor Festival.

const RIVAL_GROWTH: float = 0.6 # kg a year
const EVENT_INTERVAL_DAYS: int = 20
const FESTIVALS_PATH := "res://data/festivals.json"
## The festival at which Lyngvik votes.
const VOTE_FESTIVAL := "harbor"

var events_pool: Array[Dictionary] = []
var festival_rivals: Array[Dictionary] = []
var festivals: Array[Dictionary] = [] # {id, name, season, day, icon, text}
var pending_event: Dictionary = {}
var days_since_event: int = 0
var festival_wins: int = 0
var festival_entries: int = 0
var festival_podiums: int = 0
## Contests without a place since the last one with.
var festival_misses: int = 0


func module_id() -> String:
	return "events"


func load_data() -> void:
	SimModule.load_json_list(FESTIVALS_PATH, "festivals", festivals, {})
	events_pool.clear()
	festival_rivals.clear()
	var path := "res://data/events.json"
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for ev in parsed.get("events", []):
		if typeof(ev) == TYPE_DICTIONARY:
			events_pool.append(ev)
	for rv in parsed.get("festival_rivals", []):
		if typeof(rv) == TYPE_DICTIONARY:
			festival_rivals.append(rv)


## Rolls a harbor event roughly every 20 days and opens the festival on Autumn Day 15.
func tick_day() -> void:
	var s := sim()
	days_since_event += 1
	if pending_event.is_empty() and days_since_event >= EVENT_INTERVAL_DAYS and not events_pool.is_empty():
		days_since_event = 0
		var ev: Dictionary = events_pool[s.rng.randi() % events_pool.size()]
		trigger_event(str(ev["id"]))

	if str(festival_today().get("id", "")) == VOTE_FESTIVAL:
		if s.story != null and s.story.is_vote_due():
			s.story.trigger_council_vote()
		else:
			s.festival_ready.emit(get_festival_rivals())


## The festival on this date, or {}.
func festival_today() -> Dictionary:
	for fest in festivals:
		if str(fest["season"]) == sim().calendar.get_season() and int(fest["day"]) == sim().calendar.day_of_season:
			return fest
	return {}


func trigger_event(event_id: String) -> Dictionary:
	for ev in events_pool:
		if str(ev.get("id", "")) == event_id:
			pending_event = ev.duplicate(true)
			sim().event_triggered.emit(pending_event)
			return pending_event
	return {}


func resolve_event(choice_index: int) -> Dictionary:
	if pending_event.is_empty():
		return {"ok": false, "reason": "No pending event."}
	var choices: Array = pending_event.get("choices", [])
	if choice_index < 0 or choice_index >= choices.size():
		return {"ok": false, "reason": "Invalid choice."}
	var s := sim()
	var choice: Dictionary = choices[choice_index]
	var resolved_title := str(pending_event.get("title", "Event"))
	pending_event.clear()

	var dm := float(choice.get("money", 0.0))
	var dr := float(choice.get("reputation", 0.0))
	var dk := int(choice.get("know_how", 0))
	var boost := float(choice.get("demand_boost", 0.0))
	var morale_d := float(choice.get("morale_delta", 0.0))
	var fatigue_d := float(choice.get("fatigue_delta", 0.0))
	var xp_bonus := int(choice.get("xp_bonus", 0))
	var repair_all := float(choice.get("repair_all", 0.0))

	s.company.add_money(dm)
	s.company.add_reputation(dr)
	s.company.know_how += dk
	if boost > 0.0:
		s.market.boost_demand(boost)
	if s.home.crew != null and not s.home.crew.hired_staff.is_empty():
		var all_ids: Array[String] = []
		for m in s.home.crew.hired_staff:
			all_ids.append(str(m["id"]))
		if not is_zero_approx(morale_d):
			s.home.crew.adjust_morale(all_ids, morale_d)
		if not is_zero_approx(fatigue_d):
			s.home.crew.adjust_fatigue(all_ids, fatigue_d)
		if xp_bonus > 0:
			s.home.crew.grant_xp(all_ids, xp_bonus, "event")
	if repair_all > 0.0 and s.home.fleet != null:
		for b in s.home.fleet.boats:
			b["condition"] = clampf(float(b.get("condition", 100.0)) + repair_all, 0.0, 100.0)
		s.fleet_changed.emit()

	return {
		"ok": true,
		"title": resolved_title,
		"choice_label": str(choice.get("label", "")),
		"money_delta": dm,
		"rep_delta": dr,
		"kh_delta": dk,
		"morale_delta": morale_d,
		"fatigue_delta": fatigue_d,
		"quest_hook": str(choice.get("quest_hook", "")),
	}


func get_festival_rivals() -> Array[Dictionary]:
	# They get better once you have shown what you can do, and never before: the
	# story waits for a place in the top 3.
	var scale := float(festival_podiums) * RIVAL_GROWTH - float(festival_misses) * RIVAL_GROWTH
	var out: Array[Dictionary] = []
	for rv in festival_rivals:
		out.append({
			"name": str(rv["name"]),
			"weight_kg": snappedf(maxf(0.5, float(rv["base_weight_kg"]) + scale), 0.1),
		})
	return out


func submit_festival_result(result: CatchResult) -> Dictionary:
	var s := sim()
	festival_entries += 1
	var player_kg := result.total_weight_kg() if result != null else 0.0
	var rivals := get_festival_rivals()
	var rank := 1
	for rv in rivals:
		if float(rv["weight_kg"]) > player_kg:
			rank += 1

	if rank <= 3:
		festival_podiums += 1
		festival_misses = 0
	else:
		festival_misses += 1
	var won := (rank == 1)
	var prize := 120.0 if won else 40.0
	var rep_gain := 0.50 if won else 0.15
	var kh_gain := 5 if won else 2
	var stage_bonus := 0.0
	if s.town != null and s.town.is_open("festival_stage"):
		prize = snappedf(prize * s.town.get_festival_prize_mult(), 1.0)
		rep_gain = snappedf(rep_gain + 0.15, 0.01)
		if player_kg >= 3.0:
			stage_bonus = 60.0
			prize += stage_bonus
	if won:
		festival_wins += 1

	s.company.add_money(prize)
	s.company.add_reputation(rep_gain)
	s.company.know_how += kh_gain
	if s.quests != null:
		s.quests.on_festival_result(rank)

	return {
		"won": won,
		"rank": rank,
		"player_kg": player_kg,
		"prize": prize,
		"stage_bonus": stage_bonus,
		"rep_gain": rep_gain,
		"kh_gain": kh_gain,
		"rivals": rivals,
	}


func to_dict() -> Dictionary:
	return {
		"festival_wins": festival_wins,
		"festival_entries": festival_entries,
		"festival_podiums": festival_podiums,
		"festival_misses": festival_misses,
		"days_since_event": days_since_event,
		"pending_event": str(pending_event.get("id", "")),
	}


func from_dict(data: Dictionary) -> void:
	festival_wins = int(data.get("festival_wins", 0))
	festival_entries = int(data.get("festival_entries", 0))
	festival_podiums = int(data.get("festival_podiums", festival_wins))
	festival_misses = int(data.get("festival_misses", 0))
	days_since_event = int(data.get("days_since_event", 0))
	pending_event = {}
	var open_id := str(data.get("pending_event", ""))
	for ev in events_pool:
		if open_id != "" and str(ev.get("id", "")) == open_id:
			pending_event = ev.duplicate(true)

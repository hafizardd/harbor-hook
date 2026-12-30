class_name SimEvents
extends SimModule
## Random harbor events with choices, and the yearly Harbor Festival.

const RIVAL_GROWTH: float = 0.6 # kg a year
const EVENT_INTERVAL_DAYS: int = 20
const FESTIVALS_PATH := "res://data/festivals.json"
## The story never waits longer than this for a contest; the mayor calls one.
const LONGEST_WAIT := 7

const CALLED := {"id": "called", "name": "Harbor Evening", "icon": "trophy", "contest": true, "text": "The mayor calls the harbor together: land the heaviest catch."}

var events_pool: Array[Dictionary] = []
var festival_rivals: Array[Dictionary] = []
var festivals: Array[Dictionary] = [] # see data/festivals.json
var pending_event: Dictionary = {}
var days_since_event: int = 0
var festival_wins: int = 0
var festival_entries: int = 0
var festival_podiums: int = 0
## Contests without a place since the last one with.
var festival_misses: int = 0
## Day numbers (SimAgenda.today) of a contest and a vote the mayor called, -1 for none.
var called_contest: int = -1
var called_vote: int = -1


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


## Rolls a harbor event roughly every 20 days, opens the day's festival and holds
## the council vote on the evening the mayor called it for.
func tick_day() -> void:
	var s := sim()
	days_since_event += 1
	if pending_event.is_empty() and days_since_event >= EVENT_INTERVAL_DAYS and not events_pool.is_empty():
		days_since_event = 0
		var ev: Dictionary = events_pool[s.rng.randi() % events_pool.size()]
		trigger_event(str(ev["id"]))

	keep_called()
	var fest := festival_today()
	if called_vote >= 0 and SimAgenda.today(s) >= called_vote:
		called_vote = -1
		if s.story.is_vote_due():
			s.story.trigger_council_vote()
	elif bool(fest.get("contest", false)):
		s.festival_ready.emit(get_festival_rivals())
	elif not s.festivals.today().is_empty():
		s.festival_opened.emit(s.festivals.today())


## A story step that needs a contest never waits for the calendar: when none is
## near, the mayor calls one (#298).
func keep_called() -> void:
	var s := sim()
	var now := SimAgenda.today(s)
	if called_contest >= 0 and called_contest < now:
		called_contest = -1
	var days := s.quests.contest_wanted_in()
	if days < 0 or called_contest >= 0 or _days_to_contest() <= LONGEST_WAIT:
		return
	called_contest = now + days


## The council meets in so many days, wherever the calendar stands.
func call_council(days: int) -> void:
	called_vote = SimAgenda.today(sim()) + days


func _days_to_contest() -> int:
	var now := SimAgenda.today(sim())
	var best := SimAgenda.YEAR_DAYS
	for fest in festivals:
		if bool(fest.get("contest", false)):
			var day := SimAgenda.day_number(1, SimCalendar.SEASONS.find(str(fest["season"])), int(fest["day"]))
			best = mini(best, posmod(day - now, SimAgenda.YEAR_DAYS))
	return best


## The festival on this date, or {}.
func festival_today() -> Dictionary:
	if called_contest == SimAgenda.today(sim()):
		return CALLED
	for fest in festivals:
		if str(fest["season"]) == sim().calendar.get_season() and int(fest["day"]) == sim().calendar.day_of_season:
			return fest
	return {}


## Whether a festival of every year falls on this date.
func is_festival_date(season: String, day: int) -> bool:
	return festivals.any(func(fest: Dictionary) -> bool: return str(fest["season"]) == season and int(fest["day"]) == day)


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
	var tough := sim().difficulty.factor("rivals")
	var out: Array[Dictionary] = []
	for rv in festival_rivals:
		out.append({
			"name": str(rv["name"]),
			"weight_kg": snappedf(maxf(0.5, (float(rv["base_weight_kg"]) + scale) * tough), 0.1),
		})
	return out


func submit_festival_result(result: CatchResult) -> Dictionary:
	var s := sim()
	festival_entries += 1
	s.festivals.contest_done()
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
		"rep_gain": s.company.reputation_for(rep_gain),
		"kh_gain": kh_gain,
		"rivals": rivals,
	}


func to_dict() -> Dictionary:
	return {
		"festival_wins": festival_wins,
		"festival_entries": festival_entries,
		"festival_podiums": festival_podiums,
		"festival_misses": festival_misses,
		"called_contest": called_contest,
		"called_vote": called_vote,
		"days_since_event": days_since_event,
		"pending_event": str(pending_event.get("id", "")),
	}


func from_dict(data: Dictionary) -> void:
	festival_wins = int(data.get("festival_wins", 0))
	festival_entries = int(data.get("festival_entries", 0))
	festival_podiums = int(data.get("festival_podiums", festival_wins))
	festival_misses = int(data.get("festival_misses", 0))
	called_contest = int(data.get("called_contest", -1))
	called_vote = int(data.get("called_vote", -1))
	days_since_event = int(data.get("days_since_event", 0))
	pending_event = {}
	var open_id := str(data.get("pending_event", ""))
	for ev in events_pool:
		if open_id != "" and str(ev.get("id", "")) == open_id:
			pending_event = ev.duplicate(true)

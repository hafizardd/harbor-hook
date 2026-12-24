class_name SimHarborLayout
extends SimModule
## Harbor buildings, coast plots and harbor tiers (PLAN §5).
## v4 (M11) adds tiers, plots and construction here while keeping the old
## smoker / cold store / net loft / bait station API intact.

const DATA_PATH := "res://data/plots.json"
const SMOKER_COST: float = 140.0
const COLD_STORE_COST: float = 160.0
const NET_LOFT_COST: float = 120.0
const BAIT_STATION_COST: float = 90.0
const CHAPTER_RANKS: Dictionary = {
	"prologue": 0,
	"ch1": 1,
	"chapter_1": 1,
	"ch2": 2,
	"chapter_2": 2,
	"ch3": 3,
	"ch4": 4,
	"chapter_4": 4,
	"finale": 5,
}
const STARTER_PLOTS: Dictionary = {
	"a": "office",
	"b": "net_loft",
	"c": "cold_store",
	"d": "smoker",
}

var cold_store_level: int = 1
var smoker_unlocked: bool = false
var net_loft_level: int = 1
var bait_station_unlocked: bool = false

var tier: int = 1
var construction: Dictionary = {}
var plot_buildings: Dictionary = {}
var plot_levels: Dictionary = {}

var plots: Array[Dictionary] = []
var plots_by_id: Dictionary = {}
var buildings: Array[Dictionary] = []
var buildings_by_id: Dictionary = {}
var tiers: Array[Dictionary] = []
var tiers_by_id: Dictionary = {}


func module_id() -> String:
	return "harbor_layout"


func load_data() -> void:
	SimModule.load_json_list(DATA_PATH, "plots", plots, plots_by_id)
	SimModule.load_json_list(DATA_PATH, "buildings", buildings, buildings_by_id)
	tiers.clear()
	tiers_by_id.clear()
	if FileAccess.file_exists(DATA_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if typeof(parsed) == TYPE_DICTIONARY:
			var raw_tiers: Variant = (parsed as Dictionary).get("tiers", [])
			if typeof(raw_tiers) == TYPE_ARRAY:
				for item: Variant in raw_tiers:
					if typeof(item) == TYPE_DICTIONARY and (item as Dictionary).has("tier"):
						var entry: Dictionary = (item as Dictionary).duplicate(true)
						tiers.append(entry)
						tiers_by_id[int(entry.get("tier", 0))] = entry
		else:
			push_error("SimHarborLayout: invalid JSON in %s" % DATA_PATH)
	else:
		push_error("SimHarborLayout: missing %s" % DATA_PATH)
	tiers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("tier", 0)) < int(b.get("tier", 0)))
	_ensure_starter_plots()
	_sync_starter_levels()


# --- Legacy room upgrades (kept on the old API) ---

func unlock_smoker() -> bool:
	var s := sim()
	if smoker_unlocked or s.company.money < SMOKER_COST:
		return false
	s.company.add_money(-SMOKER_COST)
	smoker_unlocked = true
	plot_levels["d"] = maxi(int(plot_levels.get("d", 1)), 1)
	s.emit_local(&"upgrades_changed")
	if s.quests != null:
		s.quests.on_build("smoker")
	return true


func upgrade_cold_store() -> bool:
	var s := sim()
	if cold_store_level >= 2 or s.company.money < COLD_STORE_COST:
		return false
	s.company.add_money(-COLD_STORE_COST)
	cold_store_level = 2
	plot_levels["c"] = 2
	s.emit_local(&"upgrades_changed")
	if s.quests != null:
		s.quests.on_upgrade("cold_store", 2)
	return true


func upgrade_net_loft() -> bool:
	var s := sim()
	if net_loft_level >= 2 or s.company.money < NET_LOFT_COST:
		return false
	s.company.add_money(-NET_LOFT_COST)
	net_loft_level = 2
	plot_levels["b"] = 2
	s.crew.recompute_crew_skill()
	s.emit_local(&"upgrades_changed")
	if s.quests != null:
		s.quests.on_upgrade("net_loft", 2)
	return true


## The Bait Station turns grade-D and small hand-caught fish into bait (§8.2).
func unlock_bait_station() -> bool:
	var s := sim()
	if bait_station_unlocked or s.company.money < BAIT_STATION_COST or not s.unlocks.is_open("building:bait_station"):
		return false
	s.company.add_money(-BAIT_STATION_COST)
	bait_station_unlocked = true
	s.emit_local(&"upgrades_changed")
	if s.quests != null:
		s.quests.on_build("bait_station")
	return true


# --- Tiers, plots and buildings ---

func get_tiers() -> Array[Dictionary]:
	return SimModule.copy_dict_array(tiers)


func get_tier_info(p_tier: int = -1) -> Dictionary:
	var want := tier if p_tier < 0 else p_tier
	if not tiers_by_id.has(want):
		return {}
	return SimModule.copy_dict(tiers_by_id.get(want, {}))


func get_next_tier_info() -> Dictionary:
	return get_tier_info(tier + 1)


func get_tier_requirements(p_tier: int = -1) -> Array[Dictionary]:
	var target := p_tier if p_tier >= 0 else mini(tier + 1, _max_tier())
	if not tiers_by_id.has(target):
		return []
	var info: Dictionary = SimModule.copy_dict(tiers_by_id.get(target, {}))
	# Once construction starts the cost is already paid, so its requirement is met.
	var under_construction := (not construction.is_empty()) and target == int(construction.get("to_tier", -1))
	var achieved := target <= tier or under_construction
	var s := sim()
	var req_chapter := str(info.get("chapter", ""))
	var cur_chapter := ""
	var money := 0.0
	var reputation := 0.0
	if s != null:
		cur_chapter = s.story.chapter
		money = s.company.money
		reputation = s.company.reputation
	var cost := float(info.get("cost", 0.0))
	var req_rep := float(info.get("reputation", 0.0))
	var out: Array[Dictionary] = []
	out.append({
		"kind": "chapter",
		"label": _chapter_label(req_chapter),
		"required": req_chapter,
		"current": cur_chapter,
		"met": achieved or _chapter_met(req_chapter, cur_chapter),
	})
	out.append({
		"kind": "money",
		"label": _format_money(cost),
		"required": cost,
		"current": money,
		"met": achieved or money >= cost,
	})
	out.append({
		"kind": "reputation",
		"label": Loc.f("Reputation %s", number_text(req_rep)),
		"required": req_rep,
		"current": reputation,
		"met": achieved or reputation >= req_rep,
	})
	return out


func can_upgrade_tier() -> Dictionary:
	var max_t := _max_tier()
	var at_top := tier >= max_t
	var to_tier := mini(tier + 1, max_t)
	var info := get_tier_info(tier if at_top else to_tier)
	var reasons: Array[String] = []
	if at_top:
		reasons.append("Already the top harbor tier.")
	if not construction.is_empty():
		reasons.append("Construction is already underway.")
	if not at_top:
		var target_name := str(info.get("name", "tier"))
		for req: Dictionary in get_tier_requirements(to_tier):
			if bool(req.get("met", false)):
				continue
			var kind := str(req.get("kind", ""))
			if kind == "chapter":
				reasons.append(Loc.f("Needs %s complete.", str(req.get("label", ""))))
			elif kind == "money":
				reasons.append(_need_money_reason(target_name, float(req.get("required", 0.0)), float(req.get("current", 0.0))))
			elif kind == "reputation":
				var rep_req := float(req.get("required", 0.0))
				var rep_have := float(req.get("current", 0.0))
				reasons.append(Loc.f("Needs %s reputation (have %s).", [number_text(rep_req), number_text(rep_have)]))
	return {
		"ok": reasons.is_empty(),
		"reasons": reasons,
		"from_tier": tier,
		"to_tier": to_tier,
		"info": info,
	}


func start_tier_upgrade() -> Dictionary:
	var check := can_upgrade_tier()
	if not bool(check.get("ok", false)):
		var reason := ""
		var raw_reasons: Variant = check.get("reasons", [])
		if typeof(raw_reasons) == TYPE_ARRAY and not (raw_reasons as Array).is_empty():
			reason = str((raw_reasons as Array)[0])
		return {
			"ok": false,
			"reason": reason,
			"tier": tier,
			"info": SimModule.copy_dict(check.get("info", {})),
		}
	var next_tier := int(check.get("to_tier", tier + 1))
	var info: Dictionary = SimModule.copy_dict(check.get("info", {}))
	var s := sim()
	if s == null:
		return {"ok": false, "reason": "No harbor.", "tier": tier, "info": info}
	var cost := float(info.get("cost", 0.0))
	var days := int(info.get("days", 0))
	s.company.add_money(-cost)
	construction = {"to_tier": next_tier, "days_left": days, "days_total": days}
	s.book("building", cost)
	_on_tier_begun(info)
	s.emit_local(&"upgrades_changed")
	return {"ok": true, "reason": "", "tier": next_tier, "info": info}


func tick_day() -> void:
	if construction.is_empty():
		return
	var remaining := int(construction.get("days_left", 0)) - 1
	if remaining > 0:
		construction["days_left"] = remaining
		return
	tier = clampi(int(construction.get("to_tier", tier)), 1, _max_tier())
	construction = {}
	_ensure_starter_plots()
	var s := sim()
	if s != null:
		_on_tier_finished()
		s.emit_local(&"upgrades_changed")


func _on_tier_begun(info: Dictionary) -> void:
	sim().emit_local(&"harbor_tier_started", [info])


func _on_tier_finished() -> void:
	var s := sim()
	s.emit_local(&"harbor_tier_completed", [get_tier_info(tier)])
	if s.quests != null:
		s.quests.on_tier_reached(tier)


func is_constructing() -> bool:
	return not construction.is_empty()


func get_construction() -> Dictionary:
	if construction.is_empty():
		return {}
	var out: Dictionary = construction.duplicate(true)
	out["info"] = get_tier_info(int(out.get("to_tier", 0)))
	return out


func debug_set_tier(p_tier: int) -> void:
	tier = clampi(p_tier, 1, _max_tier())
	construction = {}
	_ensure_starter_plots()
	var s := sim()
	if s != null:
		s.emit_local(&"upgrades_changed")


func get_plots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for plot: Dictionary in plots:
		out.append(get_plot(str(plot.get("id", ""))))
	return out


func get_plot(plot_id: String) -> Dictionary:
	if not plots_by_id.has(plot_id):
		return {}
	var raw: Dictionary = (plots_by_id[plot_id] as Dictionary).duplicate(true)
	var unlock_tier := int(raw.get("unlock_tier", 1))
	var unlocked := tier >= unlock_tier
	var building_id := str(plot_buildings.get(plot_id, ""))
	var building_info := get_building_info(building_id)
	var built := _is_plot_built(building_id)
	var level := 0
	if built:
		level = int(plot_levels.get(plot_id, 1))
	var locked_reason := ""
	if not unlocked:
		var unlock_info := get_tier_info(unlock_tier)
		locked_reason = Loc.f("Unlocks at %s", str(unlock_info.get("name", Loc.f("Tier %d", unlock_tier))))
	raw["unlocked"] = unlocked
	raw["building_id"] = building_id
	raw["building_name"] = str(building_info.get("name", ""))
	raw["level"] = level
	raw["built"] = built
	raw["locked_reason"] = locked_reason
	return raw


func get_building_info(building_id: String) -> Dictionary:
	if not buildings_by_id.has(building_id):
		return {}
	return SimModule.copy_dict(buildings_by_id.get(building_id, {}))


func get_buildings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for building: Dictionary in buildings:
		var entry: Dictionary = building.duplicate(true)
		var building_id := str(entry.get("id", ""))
		entry["built"] = _is_building_built(building_id)
		entry["placed_plot"] = _placed_plot_for(building_id)
		out.append(entry)
	return out


func get_plot_level(plot_id: String) -> int:
	if not plots_by_id.has(plot_id):
		return 0
	var building_id := str(plot_buildings.get(plot_id, ""))
	if not _is_plot_built(building_id):
		return 0
	return int(plot_levels.get(plot_id, 1))


func has_building(building_id: String) -> bool:
	return _is_building_built(building_id)


func get_built_buildings() -> Array[String]:
	var out: Array[String] = []
	for building: Dictionary in buildings:
		var building_id := str(building.get("id", ""))
		if _is_building_built(building_id):
			out.append(building_id)
	return out


func build_on_plot(plot_id: String, building_id: String) -> Dictionary:
	var result: Dictionary = {"ok": false, "reason": "", "plot_id": plot_id, "building_id": building_id}
	if not plots_by_id.has(plot_id):
		result["reason"] = "Unknown plot."
		return result
	if not buildings_by_id.has(building_id):
		result["reason"] = "Unknown building."
		return result
	var plot_info := get_plot(plot_id)
	var label := str(plot_info.get("label", plot_id.to_upper()))
	if not bool(plot_info.get("unlocked", false)):
		var unlock_info := get_tier_info(int(plot_info.get("unlock_tier", 1)))
		var unlock_name := str(unlock_info.get("name", "a higher tier"))
		result["reason"] = Loc.f("Plot %s unlocks at %s.", [label, unlock_name])
		return result
	if str(plot_buildings.get(plot_id, "")) != "":
		result["reason"] = Loc.f("Plot %s is occupied.", label)
		return result
	var building := get_building_info(building_id)
	var building_name := str(building.get("name", building_id))
	if bool(building.get("starter", false)):
		result["reason"] = Loc.f("%s is a starter building and cannot be rebuilt.", building_name)
		return result
	var building_tier := int(building.get("unlock_tier", 1))
	if building_tier > tier:
		var tier_info := get_tier_info(building_tier)
		var tier_name := str(tier_info.get("name", "a higher tier"))
		result["reason"] = Loc.f("%s unlocks at %s.", [building_name, tier_name])
		return result
	var placed := _placed_plot_for(building_id)
	var already := _is_building_built(building_id)
	if building_id == "bait_station" and bait_station_unlocked and placed == "":
		already = false
	if already:
		result["reason"] = Loc.f("%s is already built.", building_name)
		return result
	var s := sim()
	if s == null:
		result["reason"] = "No harbor."
		return result
	var task := s.unlocks.reason("building:" + building_id)
	if task != "" and not (building_id == "bait_station" and bait_station_unlocked):
		result["reason"] = Loc.f("%s.", task)
		return result
	if building_id == "bait_station":
		if not bait_station_unlocked:
			if s.company.money < BAIT_STATION_COST:
				result["reason"] = _need_money_reason(building_name, BAIT_STATION_COST, s.company.money)
				return result
			s.company.add_money(-BAIT_STATION_COST)
			bait_station_unlocked = true
	else:
		var cost := float(building.get("cost", 0.0))
		if s.company.money < cost:
			result["reason"] = _need_money_reason(building_name, cost, s.company.money)
			return result
		s.company.add_money(-cost)
		s.book("building", cost)
	plot_buildings[plot_id] = building_id
	plot_levels[plot_id] = 1
	s.emit_local(&"upgrades_changed")
	if s.quests != null:
		s.quests.on_build(building_id)
	result["ok"] = true
	result["reason"] = ""
	return result


# --- Save / load ---

func to_dict() -> Dictionary:
	return {
		"cold_store_level": cold_store_level,
		"smoker_unlocked": smoker_unlocked,
		"net_loft_level": net_loft_level,
		"bait_station_unlocked": bait_station_unlocked,
		"tier": tier,
		"construction": construction.duplicate(true),
		"plot_buildings": plot_buildings.duplicate(true),
		"plot_levels": plot_levels.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	cold_store_level = int(data.get("cold_store_level", 1))
	smoker_unlocked = bool(data.get("smoker_unlocked", false))
	net_loft_level = int(data.get("net_loft_level", 1))
	bait_station_unlocked = bool(data.get("bait_station_unlocked", false))
	tier = clampi(int(data.get("tier", 1)), 1, _max_tier())

	var raw_construction: Variant = data.get("construction", {})
	construction = SimModule.copy_dict(raw_construction)
	if not construction.is_empty():
		construction["to_tier"] = int(construction.get("to_tier", mini(tier + 1, _max_tier())))
		construction["days_total"] = int(construction.get("days_total", construction.get("days_left", 0)))
		construction["days_left"] = int(construction.get("days_left", 0))

	plot_buildings.clear()
	var raw_buildings: Variant = data.get("plot_buildings", {})
	if typeof(raw_buildings) == TYPE_DICTIONARY:
		var saved_buildings: Dictionary = raw_buildings as Dictionary
		for key: Variant in saved_buildings:
			var pid := str(key)
			var bid := str(saved_buildings[key])
			if pid != "" and bid != "":
				plot_buildings[pid] = bid
	_ensure_starter_plots()

	plot_levels.clear()
	var raw_levels: Variant = data.get("plot_levels", {})
	if typeof(raw_levels) == TYPE_DICTIONARY:
		var saved_levels: Dictionary = raw_levels as Dictionary
		for key: Variant in saved_levels:
			var level_plot := str(key)
			var level := int(saved_levels[key])
			if level_plot != "" and level > 0:
				plot_levels[level_plot] = level
	_sync_starter_levels()
	cold_store_level = int(plot_levels.get("c", cold_store_level))
	net_loft_level = int(plot_levels.get("b", net_loft_level))
	if smoker_unlocked:
		plot_levels["d"] = maxi(int(plot_levels.get("d", 1)), 1)


# --- Internals ---

func _max_tier() -> int:
	var top := 1
	for entry: Dictionary in tiers:
		top = maxi(top, int(entry.get("tier", 1)))
	return top


func _ensure_starter_plots() -> void:
	for plot: Dictionary in plots:
		var pid := str(plot.get("id", ""))
		var starter := str(plot.get("starter_building", ""))
		if pid != "" and starter != "" and str(plot_buildings.get(pid, "")) == "":
			plot_buildings[pid] = starter
	for pid: String in STARTER_PLOTS:
		if str(plot_buildings.get(pid, "")) == "":
			plot_buildings[pid] = str(STARTER_PLOTS[pid])


func _sync_starter_levels() -> void:
	if not plot_levels.has("a"):
		plot_levels["a"] = 1
	if not plot_levels.has("b"):
		plot_levels["b"] = net_loft_level
	if not plot_levels.has("c"):
		plot_levels["c"] = cold_store_level
	if smoker_unlocked and not plot_levels.has("d"):
		plot_levels["d"] = 1


func _placed_plot_for(building_id: String) -> String:
	if building_id == "":
		return ""
	for plot: Dictionary in plots:
		var pid := str(plot.get("id", ""))
		if pid != "" and str(plot_buildings.get(pid, "")) == building_id:
			return pid
	for key: Variant in plot_buildings:
		if str(plot_buildings[key]) == building_id:
			var plot_key := str(key)
			if plot_key != "":
				return plot_key
	return ""


func _is_plot_built(building_id: String) -> bool:
	if building_id == "":
		return false
	if building_id == "smoker":
		return smoker_unlocked
	return true


func _is_building_built(building_id: String) -> bool:
	if not buildings_by_id.has(building_id):
		return false
	if building_id == "smoker":
		return smoker_unlocked
	if building_id == "bait_station":
		return bait_station_unlocked or _placed_plot_for(building_id) != ""
	return _placed_plot_for(building_id) != ""


func _chapter_met(required: String, current: String) -> bool:
	if required == "" or current == "":
		return true
	var s := sim()
	if s != null and s.story != null and s.story.is_chapter_completed(required):
		return true
	if not CHAPTER_RANKS.has(current) or not CHAPTER_RANKS.has(required):
		return false
	return int(CHAPTER_RANKS[current]) >= int(CHAPTER_RANKS[required])


func _chapter_label(chapter_id: String) -> String:
	if chapter_id == "":
		return "No chapter required"
	if chapter_id == "ch1" or chapter_id == "chapter_1":
		return "Chapter 1"
	if chapter_id == "ch2" or chapter_id == "chapter_2":
		return "Chapter 2"
	if chapter_id == "ch3" or chapter_id == "chapter_3":
		return "Chapter 3"
	if chapter_id == "ch4" or chapter_id == "chapter_4":
		return "Chapter 4"
	if chapter_id == "prologue":
		return "Prologue"
	if chapter_id == "finale":
		return "Finale"
	return chapter_id.capitalize()


func number_text(value: float) -> String:
	if is_equal_approx(value, round(value)):
		return str(int(round(value)))
	var text := "%.2f" % value
	if text.ends_with("0"):
		text = text.substr(0, text.length() - 1)
	if text.ends_with("0"):
		text = text.substr(0, text.length() - 1)
	return text


func _format_money(value: float) -> String:
	if not is_equal_approx(value, round(value)):
		return "$%.2f" % value
	return "$" + _with_commas(int(round(value)))


func _with_commas(amount: int) -> String:
	var negative := amount < 0
	var digits := str(absi(amount))
	var out := ""
	for i in range(digits.length()):
		if i > 0 and (digits.length() - i) % 3 == 0:
			out += ","
		out += digits.substr(i, 1)
	return ("-" if negative else "") + out


func _need_money_reason(building_name: String, cost: float, have: float) -> String:
	return Loc.f("Need $%s for the %s (have $%s).", [number_text(cost), building_name, number_text(have)])

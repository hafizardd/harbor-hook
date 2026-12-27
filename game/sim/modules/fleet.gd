class_name SimFleet
extends SimModule
## Fleet management (#61), fishing grounds, boat parts, concurrent trips (#62),
## crew 2.0 perk/trait/mechanic/cook wiring, and standing orders (#64).

## Metres a winch bonus of 1.0 adds to how far out a fish can be lifted aboard.
const LAND_REACH: float = 5.0
const HULL_MIN_DECKHANDS := {"skiff": 0, "cutter": 1, "longliner": 2, "trawler": 3}
const BOATS_PATH := "res://data/boats.json"
const PARTS_PATH := "res://data/parts.json"
const PART_SLOTS: Array[String] = ["engine", "hull", "sonar", "icebox", "winch", "lights"]
const DEFAULT_BOAT_ID := "boat_1"
const OWNER := "owner"
const NET_SHARE_PER_DAY := 0.3
const CREW_HAUL_MULT: float = 1.5
const USED_REFRESH_DAYS: int = 7

const BOAT_NAMES: Array[String] = [
	"Nordic Wren", "Salt Sparrow", "Fjord Gull", "Amber Lantern",
	"Skarra Star", "Kestrel Wing", "Silver Tide", "Harbor Tern",
	"Copper Keel", "North Star", "Breeze Runner", "Pine Mist",
]

var hulls: Array[Dictionary] = []
var hulls_by_id: Dictionary = {}
var boats: Array[Dictionary] = [{"id": DEFAULT_BOAT_ID, "name": "Skiff", "hull": "skiff", "condition": 100.0, "berth_index": 0, "standing_order": {}}]
var used_listings: Array[Dictionary] = []
var used_week: int = -1
var grounds: Array[Dictionary] = []
var grounds_by_id: Dictionary = {}
var _charted_at_start: Dictionary = {} # ground id -> true: open in a new game
## Concurrent active trips, at most one per boat_id (#62).
var trips: Array[Dictionary] = []
var trips_launched: int = 0
## Part slot -> tier (1..3).
var parts: Dictionary = {}
var part_data: Dictionary = {}
var _next_boat_num: int = 2

## Backward-compatible facade for single-boat callers and legacy tests.
var active_trip: Dictionary:
	get:
		return trips[0] if not trips.is_empty() else {}
	set(v):
		trips.clear()
		if not v.is_empty():
			trips.append(v)


func module_id() -> String:
	return "fleet"


func load_data() -> void:
	SimModule.load_json_list("res://data/grounds.json", "grounds", grounds, grounds_by_id)
	for row: Dictionary in grounds:
		if bool(row.get("available", false)):
			_charted_at_start[str(row.get("id", ""))] = true
	if not grounds_by_id.has("deep_trench") and grounds_by_id.has("kelp_trench"):
		grounds_by_id["deep_trench"] = grounds_by_id["kelp_trench"]
	SimModule.load_json_list(BOATS_PATH, "hulls", hulls, hulls_by_id)
	load_parts()
	_normalize_boats()
	refresh_used_listings(0)


## A branch starts with one named skiff; grounds and parts are the company's.
func load_branch_data(boat_name: String) -> void:
	SimModule.load_json_list(BOATS_PATH, "hulls", hulls, hulls_by_id)
	var shared := parts
	parts = {}
	load_parts()
	parts = shared
	boats[0]["name"] = boat_name
	_normalize_boats()
	refresh_used_listings(0)


func load_parts() -> void:
	part_data.clear()
	for slot in PART_SLOTS:
		part_data[slot] = []
		parts[slot] = 1
	if not FileAccess.file_exists(PARTS_PATH):
		push_error("SimFleet: missing %s" % PARTS_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PARTS_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("SimFleet: invalid JSON in %s" % PARTS_PATH)
		return
	var raw_slots: Variant = (parsed as Dictionary).get("slots", {})
	if typeof(raw_slots) != TYPE_DICTIONARY:
		return
	for slot in PART_SLOTS:
		var raw: Variant = (raw_slots as Dictionary).get(slot, [])
		if typeof(raw) != TYPE_ARRAY:
			continue
		var entries: Array[Dictionary] = []
		for item: Variant in raw:
			if typeof(item) == TYPE_DICTIONARY:
				entries.append((item as Dictionary).duplicate(true))
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("tier", 0)) < int(b.get("tier", 0)))
		part_data[slot] = entries


func _normalize_boats() -> void:
	for i in range(boats.size()):
		var b: Dictionary = boats[i]
		var hull_id := str(b.get("hull", "skiff"))
		var h: Dictionary = hulls_by_id.get(hull_id, {})
		b["hull"] = hull_id
		b["condition"] = clampf(float(b.get("condition", 100.0)), 10.0, 100.0)
		b["berth_index"] = int(b.get("berth_index", i))
		b["hold_size"] = int(b.get("hold_size", int(h.get("hold_size", 8))))
		b["min_deckhands"] = int(h.get("min_deckhands", int(HULL_MIN_DECKHANDS.get(hull_id, 0))))
		b["max_deckhands"] = int(h.get("max_deckhands", maxi(1, int(b["min_deckhands"]) + 1)))
		b["part_slots"] = int(h.get("part_slots", 3))
		if not (b.get("standing_order", {}) is Dictionary):
			b["standing_order"] = {}
		elif not b.has("standing_order"):
			b["standing_order"] = {}


# --- Fleet hull classes, purchase, condition and repair (#61) ---

func get_hulls() -> Array[Dictionary]:
	return SimModule.copy_dict_array(hulls)


func get_hull_info(hull_id: String) -> Dictionary:
	return SimModule.copy_dict(hulls_by_id.get(hull_id, {}))


func get_max_berths() -> int:
	var s := sim()
	if s == null or s.layout == null:
		return 1
	var info := s.layout.get_tier_info()
	return maxi(1, int(info.get("berths", s.layout.tier)))


func free_berth_index() -> int:
	var used: Dictionary = {}
	for b in boats:
		used[int(b.get("berth_index", 0))] = true
	var max_b := get_max_berths()
	for i in range(max_b):
		if not used.has(i):
			return i
	return -1


func _generate_boat_name(idx: int) -> String:
	var used: Dictionary = {}
	for b in boats:
		used[str(b.get("name", ""))] = true
	for i in range(BOAT_NAMES.size()):
		var candidate := BOAT_NAMES[(idx + i) % BOAT_NAMES.size()]
		if not used.has(candidate):
			return candidate
	return Loc.f("Boat %d", idx)


func buy_boat(hull_id: String, custom_name: String = "") -> Dictionary:
	if not hulls_by_id.has(hull_id):
		return {"ok": false, "reason": "Unknown hull class."}
	var berth := free_berth_index()
	if berth < 0:
		return {"ok": false, "reason": "No free berth (upgrade the harbor for more berths)."}
	var hull: Dictionary = hulls_by_id[hull_id]
	var price := float(hull.get("price", 220.0))
	var s := sim()
	var task := s.unlocks.reason("hull:" + hull_id) if s != null else ""
	if task != "":
		return {"ok": false, "reason": Loc.f("%s.", task)}
	if s == null or s.company.money < price:
		return {"ok": false, "reason": Loc.f("Need $%.0f for a %s.", [price, str(hull.get("name", hull_id))])}
	s.company.add_money(-price)
	s.book("building", price)
	var b_id := "boat_%d" % _next_boat_num
	_next_boat_num += 1
	var b_name := custom_name.strip_edges() if custom_name.strip_edges() != "" else _generate_boat_name(_next_boat_num)
	var boat := {
		"id": b_id,
		"name": b_name,
		"hull": hull_id,
		"condition": 100.0,
		"berth_index": berth,
		"hold_size": int(hull.get("hold_size", 8)),
		"min_deckhands": int(hull.get("min_deckhands", 0)),
		"max_deckhands": int(hull.get("max_deckhands", 1)),
		"part_slots": int(hull.get("part_slots", 3)),
		"standing_order": {},
		"second_hand": false,
	}
	boats.append(boat)
	s.emit_local(&"fleet_changed")
	s.emit_local(&"upgrades_changed")
	return {"ok": true, "boat": boat}


func refresh_used_listings(week_index: int) -> void:
	used_week = week_index
	used_listings.clear()
	if hulls.is_empty():
		return
	var s := sim()
	var rng := RandomNumberGenerator.new()
	rng.seed = (int(s.rng.seed) if s != null else 2026) + week_index * 2311 + 551 + harbor_seed()
	var count := rng.randi_range(1, 2)
	for i in range(count):
		var hull: Dictionary = hulls[rng.randi() % mini(3, hulls.size())]
		var cond := snappedf(rng.randf_range(52.0, 78.0), 1.0)
		var discount := rng.randf_range(0.22, 0.36)
		var price := maxf(80.0, snappedf(float(hull.get("price", 220.0)) * (1.0 - discount), 5.0))
		used_listings.append({
			"id": "used_w%d_%d" % [week_index, i],
			"name": BOAT_NAMES[(week_index * 3 + i + 4) % BOAT_NAMES.size()],
			"hull": str(hull["id"]),
			"hull_name": str(hull["name"]),
			"condition": cond,
			"price": price,
			"full_price": float(hull.get("price", 220.0)),
			"discount_pct": int(round(discount * 100.0)),
		})


func buy_used_boat(listing_id: String) -> Dictionary:
	var idx := -1
	for i in range(used_listings.size()):
		if str(used_listings[i].get("id", "")) == listing_id:
			idx = i
			break
	if idx < 0:
		return {"ok": false, "reason": "Listing is no longer available."}
	var berth := free_berth_index()
	if berth < 0:
		return {"ok": false, "reason": "No free berth (upgrade the harbor for more berths)."}
	var listing: Dictionary = used_listings[idx]
	var price := float(listing.get("price", 200.0))
	var s := sim()
	var task := s.unlocks.reason("hull:" + str(listing.get("hull", "skiff"))) if s != null else ""
	if task != "":
		return {"ok": false, "reason": Loc.f("%s.", task)}
	if s == null or s.company.money < price:
		return {"ok": false, "reason": Loc.f("Need $%.0f for %s.", [price, str(listing.get("name", "boat"))])}
	var hull_id := str(listing.get("hull", "skiff"))
	var hull: Dictionary = hulls_by_id.get(hull_id, {})
	s.company.add_money(-price)
	s.book("building", price)
	var b_id := "boat_%d" % _next_boat_num
	_next_boat_num += 1
	var boat := {
		"id": b_id,
		"name": str(listing.get("name", "Used Boat")),
		"hull": hull_id,
		"condition": float(listing.get("condition", 65.0)),
		"berth_index": berth,
		"hold_size": int(hull.get("hold_size", 8)),
		"min_deckhands": int(hull.get("min_deckhands", 0)),
		"max_deckhands": int(hull.get("max_deckhands", 1)),
		"part_slots": int(hull.get("part_slots", 3)),
		"standing_order": {},
		"second_hand": true,
	}
	boats.append(boat)
	used_listings.remove_at(idx)
	s.emit_local(&"fleet_changed")
	s.emit_local(&"upgrades_changed")
	return {"ok": true, "boat": boat}


func get_repair_cost(boat_id: String) -> float:
	var b := get_boat(boat_id)
	if b.is_empty():
		return 0.0
	var missing := maxf(0.0, 100.0 - float(b.get("condition", 100.0)))
	if missing <= 0.1:
		return 0.0
	var hull: Dictionary = hulls_by_id.get(str(b.get("hull", "skiff")), {})
	var base := float(hull.get("repair_base", 40.0))
	var cost := base * (missing / 100.0)
	var s := sim()
	if s != null:
		if s.layout != null and s.layout.has_building("boat_shed"):
			cost *= 0.80
		if s.town != null and s.town.is_open("slipway"):
			cost *= 0.50
		if s.crew != null:
			var mech := s.crew.mechanic_effects()
			cost *= maxf(0.25, 1.0 + float(mech["repair_cost_mult"]))
	return maxf(5.0, snappedf(cost, 1.0))


func repair_boat(boat_id: String) -> Dictionary:
	var b := get_boat(boat_id)
	if b.is_empty():
		return {"ok": false, "reason": "Unknown boat."}
	if is_boat_at_sea(boat_id):
		return {"ok": false, "reason": "Cannot repair while at sea."}
	if float(b.get("condition", 100.0)) >= 99.9:
		return {"ok": false, "reason": Loc.f("%s is already shipshape.", b["name"])}
	var cost := get_repair_cost(boat_id)
	var s := sim()
	if s == null or s.company.money < cost:
		return {"ok": false, "reason": Loc.f("Need $%.0f to repair %s.", [cost, b["name"]])}
	s.company.add_money(-cost)
	s.book("repairs", cost)
	b["condition"] = 100.0
	s.emit_local(&"fleet_changed")
	return {"ok": true, "cost": cost, "boat_id": boat_id}


# --- Boat parts (PLAN §8.3) ---

func part_tier(slot: String) -> int:
	return int(parts.get(slot, 1))


func max_part_tier(slot: String) -> int:
	var entries: Array = part_data.get(slot, [])
	return entries.size()


func part_entry(slot: String, p_tier: int = -1) -> Dictionary:
	var entries: Array = part_data.get(slot, [])
	var want := p_tier if p_tier > 0 else part_tier(slot)
	for entry: Dictionary in entries:
		if int(entry.get("tier", 0)) == want:
			return entry
	return {}


func part_name(slot: String, p_tier: int = -1) -> String:
	return str(part_entry(slot, p_tier).get("name", slot.capitalize()))


func install_part(slot: String) -> Dictionary:
	if not part_data.has(slot):
		return {"ok": false, "reason": "Unknown boat part."}
	var next := part_tier(slot) + 1
	if next > max_part_tier(slot):
		return {"ok": false, "reason": Loc.f("Already the best %s.", slot)}
	var entry := part_entry(slot, next)
	var price := int(entry.get("cost", 0))
	var s := sim()
	var task := s.unlocks.reason("part:%s:%d" % [slot, next]) if s != null else ""
	if task != "":
		return {"ok": false, "reason": Loc.f("%s.", task)}
	if s != null and s.town != null:
		var disc := s.town.get_shop_discount()
		if disc > 0.0:
			price = maxi(0, int(round(float(price) * (1.0 - disc))))
	if s == null or s.company.money < float(price):
		return {"ok": false, "reason": Loc.f("Need $%d for the %s.", [price, str(entry.get("name", slot))])}
	s.company.add_money(-float(price))
	parts[slot] = next
	s.emit_local(&"upgrades_changed")
	if s.quests != null:
		s.quests.on_upgrade(slot, next)
	return {"ok": true, "reason": "", "tier": next, "name": str(entry.get("name", slot))}


func part_stats() -> Dictionary:
	var engine := part_entry("engine")
	var hull := part_entry("hull")
	var sonar := part_entry("sonar")
	var icebox := part_entry("icebox")
	var winch := part_entry("winch")
	var lights := part_entry("lights")
	return {
		"engine_travel_days": int(engine.get("travel_days", 1)),
		"time_bonus": float(engine.get("time_bonus", 0.0)),
		"rocking": float(hull.get("rocking", 1.0)),
		"hold_bonus": float(hull.get("hold_bonus", 0.0)),
		"storm_safety": float(hull.get("storm_safety", 0.0)),
		"sonar_tier": int(sonar.get("detail", 1)),
		"haul_range": float(sonar.get("haul_range", 1.0)),
		"ice_box_tier": int(icebox.get("grade_tier", 0)),
		"live_well": bool(icebox.get("live_well", false)),
		"winch": bool(winch.get("deep_band", false)),
		"landing_bonus": float(winch.get("landing_bonus", 0.0)),
		"lights": bool(lights.get("night_trips", false)),
		"night_bonus": float(lights.get("night_bonus", 0.0)),
	}


func part_lines(bands: Array = []) -> Array[String]:
	var lines: Array[String] = []
	var engine := part_entry("engine")
	var travel := int(engine.get("travel_days", 1))
	lines.append(Loc.f("Engine %s: %s travel, +%d s per hand-fishing day", [
		str(engine.get("name", "Outboard")),
		"same-day" if travel <= 0 else Loc.f("%d day", travel),
		int(engine.get("time_bonus", 0.0)),
	]))
	var hull := part_entry("hull")
	lines.append(Loc.f("Hull %s: rocking %d%%, hold +%d%%, storm safety +%d%%", [
		str(hull.get("name", "Hull")),
		int(round((1.0 - float(hull.get("rocking", 1.0))) * 100.0)),
		int(round(float(hull.get("hold_bonus", 0.0)) * 100.0)),
		int(round(float(hull.get("storm_safety", 0.0)) * 100.0)),
	]))
	var sonar := part_entry("sonar")
	lines.append(Loc.f("Sonar %s: detail tier %d, haul forecast %d%% tighter", [
		str(sonar.get("name", "Sonar")),
		int(sonar.get("detail", 1)),
		int(round((1.0 - float(sonar.get("haul_range", 1.0))) * 100.0)),
	]))
	var icebox := part_entry("icebox")
	lines.append(Loc.f("Ice box %s: hand grade +%d step%s", [
		str(icebox.get("name", "Ice")),
		int(icebox.get("grade_tier", 0)),
		"" if int(icebox.get("grade_tier", 0)) == 1 else "s",
	]))
	var winch := part_entry("winch")
	var winch_ready := bool(winch.get("deep_band", false))
	var has_deep := winch_ready and (bands.is_empty() or bands.has("deep"))
	var winch_text := "deep band" if has_deep else ("deep-ready, no deep water here" if winch_ready else "no deep band")
	lines.append(Loc.f("Winch %s: %s, heavy fish landed %.1f m farther out", [
		str(winch.get("name", "Winch")),
		winch_text,
		float(winch.get("landing_bonus", 0.0)) * LAND_REACH,
	]))
	var lights := part_entry("lights")
	var night_bonus := float(lights.get("night_bonus", 0.0))
	lines.append(Loc.f("Lights %s: %s%s", [
		str(lights.get("name", "Lights")),
		"night trips" if bool(lights.get("night_trips", false)) else "day trips only",
		Loc.f(", night haul +%d%%", int(round(night_bonus * 100.0))) if night_bonus > 0.0 else "",
	]))
	return lines


func _bands_for_ground(ground: Dictionary, p: Dictionary) -> Array:
	var bands: Array = (ground.get("bands", ["shallow"]) as Array).duplicate()
	if not bool(p.get("winch", false)):
		bands = bands.filter(func(b: Variant) -> bool: return str(b) != "deep")
	return bands


func trip_forecast(ground_id: String, skipper: String = "crew", crew_ids: Array = [], boat_id: String = DEFAULT_BOAT_ID, budgets: Dictionary = {}) -> Dictionary:
	var s := sim()
	var ground: Dictionary = grounds_by_id.get(ground_id, {})
	var p := part_stats()
	var ground_bands := _bands_for_ground(ground, p) if not ground.is_empty() else []
	var lines := part_lines(ground_bands)
	if ground.is_empty():
		return {"ok": false, "reason": "Unknown fishing ground.", "lines": lines}
	var skipper_id := skipper
	var deckhand_ids: Array = crew_ids.duplicate()
	if skipper == "crew" and s != null:
		var picked := auto_crew(boat_id)
		skipper_id = str(picked["skipper_id"])
		deckhand_ids = picked["crew_ids"]
	var check := can_launch_trip(boat_id, skipper_id, deckhand_ids)
	var boat := get_boat(boat_id)
	var hull_info := get_hull_info(str(boat.get("hull", "skiff")))
	var hull_mult := float(hull_info.get("hold_mult", 1.0))
	var cond_mult := 1.0 if float(boat.get("condition", 100.0)) >= 50.0 else 0.80

	var bands := ground_bands
	var fuel_mult := clampf(float(budgets.get("fuel", 1.0)), 0.7, 1.4)
	var ice_mult := clampf(float(budgets.get("ice", 1.0)), 0.7, 1.4)
	var bait_mult := clampf(float(budgets.get("bait", 1.0)), 0.7, 1.4)
	var ice_disc := 0.70 if (s != null and s.town != null and s.town.is_open("ice_house")) else 1.0
	var total_cost := snappedf(float(ground.get("fuel_cost", 20)) * fuel_mult + 10.0 * ice_mult * ice_disc + 12.0 * bait_mult, 0.01)
	var is_owner := skipper_id == OWNER
	var sailing: Array[String] = []
	if not is_owner and skipper_id != "":
		sailing.append(skipper_id)
	for id in deckhand_ids:
		if not sailing.has(str(id)):
			sailing.append(str(id))
	var pfx := s.crew.collect_perk_effects(sailing) if s != null else {}
	var pair := s.crew.evaluate_pair_effects(sailing) if s != null else {"storm_mult": 0.0, "extra_fish": 0, "night_bonus": 0.0, "effects": []}
	var skill := 1.0 if is_owner else (s.crew.trip_skill(skipper_id, deckhand_ids) if s != null and skipper_id != "" else 0.0)
	var skill_mult := 1.15 if is_owner else 0.75 + skill * 0.45
	var night := bool(p["lights"])
	var night_bonus := (float(p["night_bonus"]) + float(pfx.get("night_bonus", 0.0)) + float(pair.get("night_bonus", 0.0))) if night else 0.0
	var hold_bonus := float(p["hold_bonus"]) * 0.5 + float(pfx.get("hold_bonus", 0.0))
	if s != null and s.town != null:
		hold_bonus += s.town.get_hull_hold_bonus()
	var expected := maxi(2, int(round(float(ground.get("base_yield", 5)) * bait_mult * skill_mult * hull_mult * cond_mult * (1.0 + hold_bonus) * (1.0 + night_bonus))))
	expected += int(pfx.get("extra_fish", 0)) + int(pair.get("extra_fish", 0))
	var spread := 0.15 * float(p["haul_range"])
	var accuracy := (0.86 if is_owner else 0.58 + skill * 0.22) + float(p["ice_box_tier"]) * 0.04 + float(pfx.get("grade_acc", 0.0))
	var storm_mod := maxf(0.1, 1.0 + float(pfx.get("storm_mult", 0.0)) + float(pair.get("storm_mult", 0.0)))
	var w_state := s.weather.current_state if s != null and s.weather != null else "clear"
	var w_storm_mult := s.weather.get_storm_risk_mult(w_state) if s != null and s.weather != null else 1.0
	var storm := clampf(float(ground.get("storm_odds", 0.1)) * (1.0 - float(p["storm_safety"])) * storm_mod * w_storm_mult, 0.0, 1.0)
	var eco_mult := s.ecology.get_haul_mult(ground_id) if s != null and s.ecology != null else 1.0
	expected = maxi(1, int(round(float(expected) * eco_mult)))
	var sea_days := maxi(1, int(ground.get("sea_days", 2)) + int(pfx.get("sea_days_delta", 0)))
	var reasons: Array = check.get("reasons", [])
	if bands.is_empty():
		reasons.append("Needs the winch to fish the deep.")
	return {
		"ok": bool(check.get("ok", false)) and not bands.is_empty(),
		"reason": str(reasons[0]) if not reasons.is_empty() else "",
		"reasons": reasons,
		"ground_id": ground_id,
		"ground_name": str(ground.get("name", ground_id)),
		"skipper": skipper_id,
		"bands": bands,
		"travel_days": int(p["engine_travel_days"]),
		"sea_days": sea_days,
		"days": int(p["engine_travel_days"]) + sea_days,
		"fuel_cost": snappedf(float(ground.get("fuel_cost", 20)) * fuel_mult, 0.01),
		"total_cost": total_cost,
		"expected_yield": expected,
		"expected_yield_min": maxi(1, int(round(float(expected) * (1.0 - spread)))),
		"expected_yield_max": int(round(float(expected) * (1.0 + spread))),
		"expected_grade": "B" if accuracy >= 0.65 else "C",
		"storm_odds": snappedf(storm, 0.01),
		"hand_grade_tier": int(p["ice_box_tier"]),
		"deep_band": bands.has("deep"),
		"night_trips": night,
		"night_bonus": night_bonus,
		"pair_effects": pair.get("effects", []),
		"lines": lines,
	}


func unlock_ground(ground_id: String) -> bool:
	if not grounds_by_id.has(ground_id):
		return false
	var g: Dictionary = grounds_by_id[ground_id] as Dictionary
	var was := bool(g.get("available", false))
	g["available"] = true
	for row: Dictionary in grounds:
		if str(row.get("id", "")) == ground_id:
			row["available"] = true
	var s := sim()
	if not was and s != null:
		if s.ecology != null:
			s.ecology.ensure_initialized()
		s.emit_local(&"fleet_changed")
		s.emit_local(&"upgrades_changed")
	return not was


func is_ground_unlocked(ground_id: String) -> bool:
	var g: Dictionary = grounds_by_id.get(ground_id, {})
	if g.is_empty() or not bool(g.get("available", true)) or not is_local_ground(g):
		return false
	var s := sim()
	# Grounds without a task only need know-how; the others list it with their tasks.
	if s.unlocks.defs_by_id.has("ground:" + ground_id):
		return s.unlocks.is_open("ground:" + ground_id)
	return s.company.know_how >= int(g.get("unlock_know_how", 0))


## Why a charted ground is still closed, "" when it is open.
func ground_lock_reason(ground_id: String) -> String:
	if is_ground_unlocked(ground_id):
		return ""
	var g: Dictionary = grounds_by_id.get(ground_id, {})
	if not is_local_ground(g):
		var port := sim().get_harbor(str(g["harbor"]))
		return Loc.f("Only boats from %s reach this ground.", port.name if port != null else str(sim().branches.get_def(str(g["harbor"])).get("name", "")))
	var task := sim().unlocks.reason("ground:" + ground_id)
	return task if task != "" else Loc.f("Reach %d know-how", int(g.get("unlock_know_how", 0)))


## Boats only reach the grounds of their own harbor.
func is_local_ground(g: Dictionary) -> bool:
	return str(g.get("harbor", SimHarbor.HOME)) == harbor_id


## Open grounds this harbor's boats can sail to.
func available_grounds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g in all_available_grounds():
		if is_local_ground(g):
			out.append(g)
	return out


## Where a day of hand fishing goes in this harbor: {ground, bands}. mode is
## "pier" or "boat".
func hand_waters(mode: String) -> Dictionary:
	var ground := "harbor_shallows"
	var bands: Array = ["shallow"]
	if sim().is_home_view():
		if mode == "boat":
			ground = "outer_shelf"
			bands = ["shallow", "mid"]
	else:
		# Branch waters: the pier fishes the near ground's top band, the boat
		# reaches the outer ground once it is charted.
		var local := available_grounds()
		var spot: Dictionary = local[0]
		if mode == "boat":
			for g in local:
				if is_ground_unlocked(str(g["id"])):
					spot = g
		ground = str(spot["id"])
		bands = (spot["bands"] as Array).duplicate()
		if mode == "pier":
			bands = [bands[0]]
	if mode == "boat" and not bands.has("deep"):
		bands.append("deep")
	return {"ground": ground, "bands": reachable_bands(bands)}


## The winch opens the deep band; without it, a deep ground fishes its mid water.
func reachable_bands(bands: Array) -> Array:
	if bool(part_stats().get("winch", false)) or not bands.has("deep"):
		return bands
	var out := bands.filter(func(b: Variant) -> bool: return str(b) != "deep")
	return out if not out.is_empty() else ["mid"]


## Open grounds of every harbor.
func all_available_grounds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g in grounds:
		if bool(g.get("available", true)):
			out.append(g)
	return out


func get_boat(boat_id: String) -> Dictionary:
	for b in boats:
		if str(b["id"]) == boat_id:
			return b
	return {}


func get_min_deckhands(boat_id: String) -> int:
	return int(HULL_MIN_DECKHANDS.get(str(get_boat(boat_id).get("hull", "skiff")), 0))


func get_max_deckhands(boat_id: String) -> int:
	var b := get_boat(boat_id)
	var hull: Dictionary = hulls_by_id.get(str(b.get("hull", "skiff")), {})
	return int(b.get("max_deckhands", int(hull.get("max_deckhands", get_min_deckhands(boat_id) + 1))))


func get_trip_for_boat(boat_id: String) -> Dictionary:
	for t in trips:
		if str(t.get("boat_id", DEFAULT_BOAT_ID)) == boat_id:
			return t
	return {}


func is_boat_at_sea(boat_id: String) -> bool:
	return not get_trip_for_boat(boat_id).is_empty()


func get_trips_count() -> int:
	return trips.size()


## Crew rules for sailing (PLAN §10.1): enforced in sim so UI cannot bypass them.
func can_launch_trip(boat_id: String, skipper_id: String, crew_ids: Array = []) -> Dictionary:
	var crew := sim().crew
	var reasons: Array[String] = []
	var boat := get_boat(boat_id)
	if boat.is_empty():
		reasons.append("Unknown boat.")
		return {"ok": false, "reasons": reasons}
	if is_boat_at_sea(boat_id):
		reasons.append("The boat is already at sea.")
	var hull := str(boat.get("hull", "skiff"))

	if skipper_id == OWNER:
		var busy := owner_busy_reason()
		if busy != "" and not is_boat_at_sea(boat_id):
			reasons.append(busy)
	if skipper_id == "":
		reasons.append("Needs a skipper")
	elif skipper_id != OWNER:
		var skipper := crew.get_member(skipper_id)
		if skipper.is_empty():
			reasons.append("Needs a skipper")
		elif not crew.can_skipper_hull(skipper_id, hull):
			reasons.append(Loc.f("%s is not a skipper", skipper["name"]))
		elif crew.is_busy(skipper_id):
			reasons.append((Loc.f("%s is at sea", skipper["name"])) if crew.is_at_sea(skipper_id) else (Loc.f("%s is busy (%s)", [skipper["name"], crew.assignment_label(crew.get_assignment(skipper_id))])))

	var deckhands := 0
	var seen: Dictionary = {}
	for raw_id in crew_ids:
		var id := str(raw_id)
		if seen.has(id) or id == skipper_id:
			continue
		seen[id] = true
		var m := crew.get_member(id)
		if m.is_empty():
			reasons.append(Loc.f("%s is not hired", id))
		elif str(m.get("role", "")) != "deckhand":
			reasons.append(Loc.f("%s is not a deckhand", m["name"]))
		elif crew.is_busy(id):
			reasons.append((Loc.f("%s is at sea", m["name"])) if crew.is_at_sea(id) else (Loc.f("%s is busy (%s)", [m["name"], crew.assignment_label(crew.get_assignment(id))])))
		else:
			deckhands += 1
	var missing := get_min_deckhands(boat_id) - deckhands
	if missing > 0:
		reasons.append(Loc.f("Needs %d more deckhand%s", [missing, "" if missing == 1 else "s"]))
	var room := get_max_deckhands(boat_id)
	if deckhands > room:
		reasons.append(Loc.f("Takes at most %d deckhand%s", [room, "" if room == 1 else "s"]))

	return {"ok": reasons.is_empty(), "reasons": reasons}


## Why the owner cannot skipper another trip now, or "" when free. The owner
## sails one trip at a time, whichever harbor it left from.
func owner_busy_reason() -> String:
	for h in sim().get_harbors():
		var t := h.fleet._owner_trip()
		if t.is_empty():
			continue
		if h.id == harbor_id:
			return Loc.f("You are already at sea on %s.", str(t.get("boat_name", "another boat")))
		return Loc.f("You are already sailing from %s.", h.name)
	return ""


## The best free skipper, and the most rested deckhands that fit on the boat.
func auto_crew(boat_id: String) -> Dictionary:
	var crew := sim().crew
	var skipper_id := crew.best_skipper_id(crew.get_available("skipper"))
	var hands: Array = crew.get_available("deckhand")
	var order := hands.duplicate()
	hands.sort_custom(func(a: String, b: String) -> bool:
		var fa := float(crew.get_member(a).get("fatigue", 0.0))
		var fb := float(crew.get_member(b).get("fatigue", 0.0))
		return fa < fb if not is_equal_approx(fa, fb) else order.find(a) < order.find(b)
	)
	return {"skipper_id": skipper_id, "crew_ids": hands.slice(0, get_max_deckhands(boat_id))}


func plan_trip(ground_id: String, target_species_id: String = "", skipper: String = "crew", budgets: Dictionary = {}, crew_ids: Array = [], boat_id: String = DEFAULT_BOAT_ID) -> Dictionary:
	var s := sim()
	if is_boat_at_sea(boat_id):
		return _blocked(["A trip is already active on this boat."])
	if not grounds_by_id.has(ground_id):
		return _blocked(["Unknown fishing ground."])
	if not is_local_ground(grounds_by_id[ground_id]):
		return _blocked([Loc.f("%s is out of reach from this harbor.", str((grounds_by_id[ground_id] as Dictionary).get("name", ground_id)))])
	if not is_ground_unlocked(ground_id):
		return _blocked([Loc.f("%s.", ground_lock_reason(ground_id))])

	var ground: Dictionary = grounds_by_id[ground_id]
	var p := part_stats()
	var bands := _bands_for_ground(ground, p)
	if bands.is_empty():
		return _blocked([Loc.f("The %s is deep water: install the winch first.", str(ground.get("name", ground_id)))])

	var skipper_id := skipper
	var deckhand_ids: Array = crew_ids.duplicate()
	if skipper == "crew":
		var picked := auto_crew(boat_id)
		skipper_id = str(picked["skipper_id"])
		deckhand_ids = picked["crew_ids"]
	var check := can_launch_trip(boat_id, skipper_id, deckhand_ids)
	if not bool(check["ok"]):
		return _blocked(check["reasons"])

	var fuel_mult := clampf(float(budgets.get("fuel", 1.0)), 0.7, 1.4)
	var ice_mult := clampf(float(budgets.get("ice", 1.0)), 0.7, 1.4)
	var bait_mult := clampf(float(budgets.get("bait", 1.0)), 0.7, 1.4)

	var fuel_cost := float(ground.get("fuel_cost", 20)) * fuel_mult
	var ice_disc := 0.70 if (s != null and s.town != null and s.town.is_open("ice_house")) else 1.0
	var ice_cost := 10.0 * ice_mult * ice_disc
	var bait_cost := 12.0 * bait_mult
	var total_cost := snappedf(fuel_cost + ice_cost + bait_cost, 0.01)

	if s.company.money < total_cost:
		return _blocked([Loc.f("Not enough funds ($%.2f needed).", total_cost)])

	var is_owner := skipper_id == OWNER
	var sailing: Array[String] = []
	if not is_owner:
		sailing.append(skipper_id)
	for id in deckhand_ids:
		if not sailing.has(str(id)):
			sailing.append(str(id))

	var pfx := s.crew.collect_perk_effects(sailing)
	var pair := s.crew.evaluate_pair_effects(sailing)
	var travel_days := int(p["engine_travel_days"])
	var sea_days := maxi(1, int(ground.get("sea_days", 2)) + int(pfx.get("sea_days_delta", 0)))
	var weather_state := s.weather.current_state if s.weather != null else "clear"
	var w_storm_mult := s.weather.get_storm_risk_mult(weather_state) if s.weather != null else 1.0
	var storm_mod := maxf(0.1, 1.0 + float(pfx.get("storm_mult", 0.0)) + float(pair.get("storm_mult", 0.0)))
	var storm_odds := snappedf(clampf(float(ground.get("storm_odds", 0.1)) * (1.0 - float(p["storm_safety"])) * storm_mod * w_storm_mult, 0.0, 1.0), 0.001)
	s.company.add_money(-total_cost)
	s.book("trips", total_cost)

	var trip := {
		"id": s.next_id(),
		"boat_id": boat_id,
		"boat_name": str(get_boat(boat_id).get("name", boat_id)),
		"ground_id": ground_id,
		"ground_name": str(ground.get("name", ground_id)),
		"target_species_id": target_species_id,
		"skipper": OWNER if is_owner else "crew",
		"skipper_id": skipper_id,
		"crew_ids": sailing,
		"crew_skill": 0.0 if is_owner else s.crew.trip_skill(skipper_id, deckhand_ids),
		"phase": "provision" if travel_days > 0 else "at_sea",
		"days_remaining": travel_days if travel_days > 0 else sea_days,
		"travel_days": travel_days,
		"total_sea_days": sea_days,
		"bands": bands,
		"weather": weather_state,
		"storm_odds": storm_odds,
		"storm_hit": false,
		"storm_events": {},
		"breakdown_hit": false,
		"night": bool(p["lights"]),
		"morale_bonus": 0.0,
		"fuel_budget": fuel_mult,
		"ice_budget": ice_mult,
		"bait_budget": bait_mult,
		"parts": p,
		"pair_effects": pair.get("effects", []),
		"total_cost": total_cost,
	}
	if is_owner:
		trip["deckhands"] = deckhand_ids.size()
		trip["day_fished"] = false
		trip["sea_catches"] = []
		trip["sea_lost"] = 0
		trip["sea_snaps"] = 0
		trip["sea_bait"] = 0
		if deckhand_ids.size() > 0:
			trip["morale_bonus"] = 0.10
		s.crew.adjust_morale(sailing, 0.10)
	if not is_zero_approx(float(pair.get("morale_delta", 0.0))):
		s.crew.adjust_morale(sailing, float(pair["morale_delta"]))
	s.crew.set_assignment(sailing, boat_id)
	trips.append(trip)
	trips_launched += 1
	s.emit_local(&"trip_updated", [trip])
	if s.quests != null:
		s.quests.on_trip(ground_id, false)
	return {"ok": true, "trip": trip}


func _blocked(reasons: Array) -> Dictionary:
	return {"ok": false, "reason": str(reasons[0]), "reasons": reasons}


# --- Standing orders (#64): repeat trips unattended ---

func set_standing_order(boat_id: String, order: Dictionary) -> Dictionary:
	var b := get_boat(boat_id)
	if b.is_empty():
		return {"ok": false, "reason": "Unknown boat."}
	var gid := str(order.get("ground_id", ""))
	if gid == "" or not grounds_by_id.has(gid):
		return {"ok": false, "reason": "Pick a valid fishing ground."}
	var normalized := {
		"enabled": bool(order.get("enabled", true)),
		"ground_id": gid,
		"skipper_id": str(order.get("skipper_id", "crew")),
		"crew_ids": order.get("crew_ids", []).duplicate(),
		"budgets": (order.get("budgets", {}) as Dictionary).duplicate(true) if order.get("budgets", {}) is Dictionary else {},
		"sell_rule": str(order.get("sell_rule", "keep")), # keep | best_buyer | auction | smoke
		"fatigue_limit": clampf(float(order.get("fatigue_limit", 75.0)), 20.0, 100.0),
		"condition_limit": clampf(float(order.get("condition_limit", 30.0)), 10.0, 90.0),
		"trips_completed": int(order.get("trips_completed", 0)),
		"paused_reason": "",
	}
	b["standing_order"] = normalized
	sim().emit_local(&"fleet_changed")
	return {"ok": true, "order": normalized}


func clear_standing_order(boat_id: String) -> void:
	var b := get_boat(boat_id)
	if not b.is_empty():
		b["standing_order"] = {}
		sim().emit_local(&"fleet_changed")


func get_standing_order(boat_id: String) -> Dictionary:
	var b := get_boat(boat_id)
	var raw: Variant = b.get("standing_order", {})
	return raw as Dictionary if typeof(raw) == TYPE_DICTIONARY else {}


func tick_standing_orders() -> void:
	var s := sim()
	for b in boats:
		var order: Dictionary = b.get("standing_order", {})
		if order.is_empty() or not bool(order.get("enabled", false)):
			continue
		var boat_id := str(b["id"])
		if is_boat_at_sea(boat_id):
			continue
		if float(b.get("condition", 100.0)) < float(order.get("condition_limit", 30.0)):
			order["paused_reason"] = Loc.f("Condition below %.0f%% — repair needed.", float(order.get("condition_limit", 30.0)))
			continue
		var skipper_id := str(order.get("skipper_id", "crew"))
		var crew_ids: Array = order.get("crew_ids", [])
		if skipper_id == "crew":
			var picked := auto_crew(boat_id)
			skipper_id = str(picked["skipper_id"])
			crew_ids = picked["crew_ids"]
		else:
			# Orders saved before the limit held may name more hands than fit.
			crew_ids = crew_ids.slice(0, get_max_deckhands(boat_id))
		var too_tired := ""
		var check_ids: Array = crew_ids.duplicate()
		if skipper_id != "" and skipper_id != OWNER:
			check_ids.append(skipper_id)
		var f_lim := float(order.get("fatigue_limit", 75.0))
		for cid in check_ids:
			var m := s.crew.get_member(str(cid))
			if not m.is_empty() and float(m.get("fatigue", 0.0)) >= f_lim:
				too_tired = str(m.get("name", cid))
				break
		if too_tired != "":
			order["paused_reason"] = Loc.f("%s is too tired (fatigue limit %.0f%%).", [too_tired, f_lim])
			continue
		var res := plan_trip(str(order.get("ground_id", "")), "", skipper_id, order.get("budgets", {}), crew_ids, boat_id)
		if bool(res.get("ok", false)):
			order["paused_reason"] = ""
			s.emit_local(&"standing_order_triggered", [boat_id, res.get("trip", {})])
		else:
			order["paused_reason"] = str(res.get("reason", "Standing order paused."))


func _apply_sell_rule(sell_rule: String, new_crates: Array[Dictionary]) -> void:
	if sell_rule == "keep" or new_crates.is_empty():
		return
	var s := sim()
	for crate in new_crates:
		var cid := int(crate.get("id", -1))
		if cid < 0:
			continue
		if sell_rule == "smoke":
			if s.layout.smoker_unlocked and s.company.money >= SimInventory.SMOKING_FEE:
				s.inventory.start_smoking(cid)
		elif sell_rule == "auction":
			for b in s.market.buyers:
				if bool(b.get("auction", false)):
					s.market.sell_item(cid, str(b["id"]), false)
					break
		elif sell_rule == "best_buyer":
			var best_id := str(s.market.best_buyer(cid).get("buyer_id", ""))
			if best_id != "":
				s.market.sell_item(cid, best_id, false)


# --- Daily tick (all concurrent trips, wear, breakdowns, auto-repair, used boats) ---

func tick_day() -> void:
	var s := sim()
	# Boat Shed (+2%/day) and Mechanic's Quick Patch auto-repair berthed boats (#245).
	var auto_rep := 2.0 if (s.layout != null and s.layout.has_building("boat_shed")) else 0.0
	if s.crew != null:
		var mech := s.crew.mechanic_effects()
		auto_rep += float(mech.get("auto_repair", 0.0))
	if auto_rep > 0.0:
		for b in boats:
			if not is_boat_at_sea(str(b["id"])) and float(b.get("condition", 100.0)) < 100.0:
				b["condition"] = minf(100.0, float(b.get("condition", 100.0)) + auto_rep)

	# Refresh second-hand boat listings weekly.
	var week := int(floor(float(s.calendar.total_days) / float(USED_REFRESH_DAYS)))
	if week != used_week:
		refresh_used_listings(week)

	if trips.is_empty():
		return

	var finished_trips: Array[Dictionary] = []
	var still_sailing: Array[Dictionary] = []

	for trip in trips:
		var is_owner_trip := str(trip.get("skipper", "")) == OWNER and str(trip.get("phase", "")) == "at_sea"
		if is_owner_trip:
			if not bool(trip.get("day_fished", false)):
				_record_sea_day_on(trip, _auto_sea_day(trip))
			trip["day_fished"] = false
		trip["days_remaining"] = int(trip["days_remaining"]) - 1
		if int(trip["days_remaining"]) > 0:
			still_sailing.append(trip)
			s.emit_local(&"trip_updated", [trip])
			continue
		if str(trip["phase"]) == "provision":
			trip["phase"] = "at_sea"
			trip["days_remaining"] = int(trip["total_sea_days"])
			still_sailing.append(trip)
			s.emit_local(&"trip_updated", [trip])
		elif str(trip["phase"]) == "at_sea":
			finished_trips.append(trip.duplicate(true))

	trips = still_sailing

	for finished in finished_trips:
		var boat_id := str(finished.get("boat_id", DEFAULT_BOAT_ID))
		var crew_ids: Array = finished.get("crew_ids", [])
		s.crew.set_assignment(crew_ids, "")
		finished["storm_hit"] = _storm_roll(finished)
		finished["breakdown_hit"] = _breakdown_roll(finished, boat_id)

		# Condition wear per trip (softened by Knot Master / Hull Wright).
		var boat := get_boat(boat_id)
		var hull: Dictionary = hulls_by_id.get(str(boat.get("hull", "skiff")), {})
		var pfx := s.crew.collect_perk_effects(crew_ids)
		var mech := s.crew.mechanic_effects()
		var wear_mult := maxf(0.2, 1.0 + float(pfx.get("wear_mult", 0.0)) + float(mech.get("wear_mult", 0.0)))
		var base_wear := float(hull.get("wear_per_trip", 8.0))
		var storm_events := {}
		if bool(finished["storm_hit"]):
			storm_events = _apply_storm_events(finished, boat, crew_ids, pfx)
			finished["storm_events"] = storm_events
			base_wear += float(storm_events.get("extra_wear", 6.0))
		if bool(finished["breakdown_hit"]):
			base_wear += 8.0
		if not boat.is_empty():
			boat["condition"] = snappedf(clampf(float(boat.get("condition", 100.0)) - base_wear * wear_mult, 10.0, 100.0), 0.1)

		var res := resolve_owner_trip(finished) if str(finished.get("skipper", "")) == OWNER else resolve_crew_trip(finished)
		# Record fish-stock ecology depletion for every fish landed by the trip (M14 #79).
		if s.ecology != null:
			var t_gid := str(finished.get("ground_id", ""))
			for c: Dictionary in res.catches:
				var is_h := bool(c.get("hand_caught", false))
				if not is_h:
					s.ecology.record_catch(t_gid, str(c.get("species_id", "")), 1, float(c.get("weight_kg", 0.0)), false)
		# Grant crew XP and reveal hidden traits after first voyage (#54, #56).
		var xp_gain := 35 + int(finished.get("total_sea_days", 1)) * 12 + (10 if bool(finished["storm_hit"]) else 0)
		var leveled := s.crew.grant_xp(crew_ids, xp_gain, "trip")
		var revealed := s.crew.reveal_all_traits(crew_ids)
		for cid in crew_ids:
			var m := s.crew.get_member(str(cid))
			if not m.is_empty():
				m["trips_completed"] = int(m.get("trips_completed", 0)) + 1
		# Deckhand Steady Hands perk turns bycatch into cut bait.
		var bait_gain := int(pfx.get("bait_on_land", 0))
		if bait_gain > 0 and s.tackle != null:
			s.tackle.bait_cut += bait_gain

		s.book("trip_count", 1.0)
		s.unlocks.on_trip_finished()
		var report := _build_trip_report(finished, res, xp_gain, leveled, revealed)
		var new_crates := s.ingest_catch_result(res, float(finished.get("total_cost", 0.0)))
		# Standing orders sell rule & counter (#64).
		var order: Dictionary = boat.get("standing_order", {}) if not boat.is_empty() else {}
		if not order.is_empty() and bool(order.get("enabled", false)):
			order["trips_completed"] = int(order.get("trips_completed", 0)) + 1
			_apply_sell_rule(str(order.get("sell_rule", "keep")), new_crates)
			report["standing_order_count"] = int(order["trips_completed"])
		s.emit_local(&"trip_report", [report])
		s.emit_local(&"trip_updated", [active_trip])


func _storm_roll(trip: Dictionary) -> bool:
	var s := sim()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(s.rng.seed) + int(trip.get("id", 0)) * 7919 + s.calendar.total_days * 104729
	return rng.randf() < float(trip.get("storm_odds", 0.0))


func _breakdown_roll(trip: Dictionary, boat_id: String) -> bool:
	var s := sim()
	var b := get_boat(boat_id)
	var cond := float(b.get("condition", 100.0))
	if cond >= 80.0:
		return false
	var base_odds := clampf((80.0 - cond) * 0.004, 0.0, 0.25)
	var mech := s.crew.mechanic_effects()
	var odds := base_odds * maxf(0.15, 1.0 + float(mech.get("breakdown_mult", 0.0)))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(s.rng.seed) + int(trip.get("id", 0)) * 3571 + s.calendar.total_days * 1299709
	return rng.randf() < odds


# --- Owner-skippered trips (#28) ---

func _owner_trip() -> Dictionary:
	for t in trips:
		if str(t.get("skipper", "")) == OWNER:
			return t
	return {}


func is_owner_at_sea() -> bool:
	var t := _owner_trip()
	return not t.is_empty() and str(t.get("phase", "")) == "at_sea"


func needs_owner_sea_day() -> bool:
	var t := _owner_trip()
	return is_owner_at_sea() and not bool(t.get("day_fished", false))


func owner_sea_day_info() -> Dictionary:
	var t := _owner_trip()
	if t.is_empty() or str(t.get("phase", "")) != "at_sea":
		return {}
	var ground: Dictionary = grounds_by_id.get(str(t["ground_id"]), {})
	var total := int(t.get("total_sea_days", 1))
	return {
		"ground_id": str(t["ground_id"]),
		"ground_name": str(t.get("ground_name", "")),
		"bands": (t.get("bands", ground.get("bands", ["shallow"])) as Array).duplicate(),
		"day": clampi(total - int(t.get("days_remaining", total)) + 1, 1, total),
		"total_days": total,
		"deckhands": int(t.get("deckhands", 0)),
		"boat_id": str(t.get("boat_id", DEFAULT_BOAT_ID)),
	}


func record_owner_sea_day(result: CatchResult) -> bool:
	if not needs_owner_sea_day() or result == null:
		return false
	var t := _owner_trip()
	_record_sea_day_on(t, result)
	t["day_fished"] = true
	sim().emit_local(&"trip_updated", [t])
	return true


func auto_owner_sea_day() -> bool:
	if not needs_owner_sea_day():
		return false
	var t := _owner_trip()
	_record_sea_day_on(t, _auto_sea_day(t))
	t["day_fished"] = true
	sim().emit_local(&"trip_updated", [t])
	return true


func _record_sea_day_on(trip: Dictionary, result: CatchResult) -> void:
	var stored: Array = trip.get("sea_catches", [])
	for c in result.catches:
		stored.append(c.duplicate(true))
	trip["sea_catches"] = stored
	trip["sea_lost"] = int(trip.get("sea_lost", 0)) + result.lost_fish
	trip["sea_snaps"] = int(trip.get("sea_snaps", 0)) + result.line_snaps
	trip["sea_bait"] = int(trip.get("sea_bait", 0)) + result.bait_used


func _auto_sea_day(trip: Dictionary) -> CatchResult:
	var s := sim()
	var rng := s.rng
	var ground: Dictionary = grounds_by_id.get(str(trip["ground_id"]), grounds[0])
	var res := CatchResult.new()
	res.location = str(trip["ground_id"])
	res.season = s.calendar.get_season()
	res.auto_fished = true
	var p := _trip_parts(trip)
	var pool := _ground_pool(ground, res.season, false, trip.get("bands", []))
	var days := maxi(1, int(trip.get("total_sea_days", 1)))
	var per_day := float(ground.get("base_yield", 5)) * float(trip.get("bait_budget", 1.0)) * 1.15 / float(days)
	var count := maxi(1, int(round(per_day * (1.0 + float(p["hold_bonus"]) * 0.5) * rng.randf_range(0.85, 1.15))))
	var acc := 0.80 + (float(trip.get("ice_budget", 1.0)) - 1.0) * 0.25 + float(p["ice_box_tier"]) * 0.04
	for _i in range(count):
		var sp := _pick_species(pool, str(trip.get("target_species_id", "")), rng)
		res.bait_used += 1
		res.add_catch(sp, clampf(acc + rng.randf_range(-0.10, 0.08), 0.35, 0.96), false, rng)
	return res


func resolve_owner_trip(trip: Dictionary) -> CatchResult:
	var s := sim()
	var rng := s.rng
	var ground: Dictionary = grounds_by_id.get(str(trip["ground_id"]), grounds[0])
	var res := CatchResult.new()
	res.location = str(trip["ground_id"])
	res.season = s.calendar.get_season()
	res.auto_fished = false
	for c in trip.get("sea_catches", []):
		res.catches.append((c as Dictionary).duplicate(true))
	res.lost_fish = int(trip.get("sea_lost", 0))
	res.line_snaps = int(trip.get("sea_snaps", 0))
	res.bait_used = int(trip.get("sea_bait", 0))

	var p := _trip_parts(trip)
	var storm_hit := bool(trip.get("storm_hit", false))
	var storm_safety := float(p["storm_safety"])
	var storm_haul := 1.0 - (0.30 * (1.0 - storm_safety) if storm_hit else 0.0)
	var storm_acc := (-0.12 * (1.0 - storm_safety)) if storm_hit else 0.0
	var morale := float(trip.get("morale_bonus", 0.0))
	var deckhands := int(trip.get("deckhands", 0))
	if deckhands > 0:
		var pool := _ground_pool(ground, res.season, false, trip.get("bands", []))
		var days := maxi(1, int(trip.get("total_sea_days", 1)))
		var per_hand := float(ground.get("base_yield", 5)) * NET_SHARE_PER_DAY
		var count := int(round(per_hand * days * deckhands * (1.0 + float(p["hold_bonus"]) * 0.5) * (1.0 + morale) * storm_haul * rng.randf_range(0.85, 1.15)))
		var acc := 0.62 + (float(trip.get("ice_budget", 1.0)) - 1.0) * 0.25 + float(p["ice_box_tier"]) * 0.04 + storm_acc
		for _i in range(count):
			var sp := _pick_species(pool, "", rng)
			res.add_catch(sp, clampf(acc + rng.randf_range(-0.10, 0.08), 0.35, 0.96), false, rng)
	return res


func _apply_storm_events(trip: Dictionary, boat: Dictionary, crew_ids: Array, pfx: Dictionary) -> Dictionary:
	var s := sim()
	var parts_map := _trip_parts(trip)
	var hull_safety := float(parts_map.get("storm_safety", 0.0))
	var hull_class := str(boat.get("hull", "skiff"))
	var class_mitigation := 0.0 if hull_class == "skiff" else (0.15 if hull_class == "cutter" else (0.28 if hull_class == "longliner" else 0.40))
	var skipper_skill := 0.85 if str(trip.get("skipper", "")) == OWNER else float(trip.get("crew_skill", 0.0))
	var perk_mit := 0.25 if float(pfx.get("storm_mult", 0.0)) < 0.0 else 0.0
	var mitigation := clampf(hull_safety * 0.65 + class_mitigation + skipper_skill * 0.25 + perk_mit, 0.0, 0.80)

	var srng := RandomNumberGenerator.new()
	srng.seed = int(s.rng.seed) + int(trip.get("id", 0)) * 5521 + s.calendar.total_days * 2971
	var extra_wear := snappedf(maxf(3.0, 12.0 * (1.0 - mitigation)), 0.5)
	var gear_loss := 0.0
	if srng.randf() < (0.55 * (1.0 - mitigation)):
		var wear_perk := maxf(0.4, 1.0 + float(pfx.get("wear_mult", 0.0)))
		gear_loss = snappedf(maxf(8.0, 32.0 * (1.0 - mitigation) * wear_perk), 1.0)
		s.company.add_money(-gear_loss)
		s.book("storms", gear_loss)
	var injured_name := ""
	var rest_days := 0
	if not crew_ids.is_empty() and srng.randf() < (0.45 * (1.0 - mitigation)):
		var cid := str(crew_ids[srng.randi() % crew_ids.size()])
		var member := s.crew.get_member(cid)
		if not member.is_empty():
			injured_name = str(member.get("name", cid))
			rest_days = 1 if mitigation > 0.45 else 2
			s.crew.adjust_fatigue([cid], 28.0 * float(rest_days) * 0.6)
			s.crew.adjust_morale([cid], -0.10)
	return {
		"extra_wear": extra_wear,
		"gear_loss": gear_loss,
		"injured_name": injured_name,
		"rest_days": rest_days,
		"mitigation": snappedf(mitigation, 0.01),
	}


func _ground_pool(ground: Dictionary, season: String, include_hand_only: bool, bands_override: Array = []) -> Array[Dictionary]:
	var s := sim()
	var ground_id := str(ground.get("id", ""))
	var bands: Array = bands_override if not bands_override.is_empty() else ground.get("bands", ["shallow"])
	var pool: Array[Dictionary] = []
	for band in bands:
		for sp in s.species_db.filter(str(band), season, include_hand_only, ground_id):
			if s.ecology != null and s.ecology.is_species_absent(ground_id, str(sp.get("id", ""))):
				continue
			pool.append(sp)
	if pool.is_empty():
		for sp in s.species_db.filter("", season, include_hand_only, ground_id):
			if s.ecology != null and s.ecology.is_species_absent(ground_id, str(sp.get("id", ""))):
				continue
			pool.append(sp)
	if pool.is_empty():
		pool = s.species_db.filter("shallow", "", include_hand_only)
	return pool


func _pick_species(pool: Array[Dictionary], target_id: String, rng: RandomNumberGenerator, weather_state: String = "") -> Dictionary:
	var s := sim()
	if target_id != "" and rng.randf() < 0.55 and not s.species_db.get_by_id(target_id).is_empty():
		return s.species_db.get_by_id(target_id)
	if weather_state == "" or s.weather == null:
		return pool[rng.randi() % pool.size()]
	var total := 0.0
	for sp: Dictionary in pool:
		total += s.weather.species_activity_mult(str(sp.get("id", "")), weather_state)
	if total <= 0.0:
		return pool[rng.randi() % pool.size()]
	var roll := rng.randf() * total
	for sp: Dictionary in pool:
		roll -= s.weather.species_activity_mult(str(sp.get("id", "")), weather_state)
		if roll <= 0.0:
			return sp
	return pool.back()


func resolve_crew_trip(trip: Dictionary) -> CatchResult:
	var s := sim()
	var rng := s.rng
	var season := s.calendar.get_season()
	var crew_skill := float(trip.get("crew_skill", s.crew.crew_skill))
	var ground: Dictionary = grounds_by_id.get(str(trip["ground_id"]), grounds[0])
	var boat := get_boat(str(trip.get("boat_id", DEFAULT_BOAT_ID)))
	var hull_info := get_hull_info(str(boat.get("hull", "skiff")))
	var crew_ids: Array = trip.get("crew_ids", [])
	var pfx := s.crew.collect_perk_effects(crew_ids)
	var fleet_fx := s.crew.harbor_perk_effects()
	var pair := s.crew.evaluate_pair_effects(crew_ids)

	var res := CatchResult.new()
	res.location = str(trip["ground_id"])
	res.season = season
	res.auto_fished = (str(trip["skipper"]) != "owner")

	var pool := _ground_pool(ground, season, not res.auto_fished, trip.get("bands", []))
	var p := _trip_parts(trip)
	var base_yield := float(ground.get("base_yield", 5))
	var bait_mult := float(trip.get("bait_budget", 1.0))
	var skill_mult := 1.15 if str(trip["skipper"]) == "owner" else (0.75 + crew_skill * 0.45)
	var hull_mult := float(hull_info.get("hold_mult", 1.0))
	var cond_mult := 1.0 if float(boat.get("condition", 100.0)) >= 50.0 else 0.80
	var hold_mult := 1.0 + float(p["hold_bonus"]) * 0.5 + float(pfx.get("hold_bonus", 0.0))
	var fleet_mult := 1.0 + float(fleet_fx.get("fleet_haul_bonus", 0.0))
	var night := bool(trip.get("night", bool(p["lights"])))
	var night_mult := 1.0 + ((float(p["night_bonus"]) + float(pfx.get("night_bonus", 0.0)) + float(pair.get("night_bonus", 0.0))) if night else 0.0)
	var storm_hit := bool(trip.get("storm_hit", false))
	var storm_safety := float(p["storm_safety"])
	var storm_haul := 1.0 - (0.30 * (1.0 - storm_safety) if storm_hit else 0.0)
	var breakdown_haul := 0.82 if bool(trip.get("breakdown_hit", false)) else 1.0
	var storm_acc := (-0.12 * (1.0 - storm_safety)) if storm_hit else 0.0
	if storm_hit:
		storm_acc -= float(pair.get("storm_skill_penalty", 0.0))
	var g_id := str(trip["ground_id"])
	var eco_haul := s.ecology.get_haul_mult(g_id) if s.ecology != null else 1.0
	var eco_size := s.ecology.get_size_mult(g_id) if s.ecology != null else 1.0
	var w_state := str(trip.get("weather", s.weather.current_state if s.weather != null else "clear"))
	var extra_fish := int(pfx.get("extra_fish", 0)) + int(pair.get("extra_fish", 0))
	var haul_count := maxi(1, int(round(base_yield * bait_mult * skill_mult * hull_mult * cond_mult * hold_mult * fleet_mult * night_mult * storm_haul * breakdown_haul * eco_haul * CREW_HAUL_MULT * rng.randf_range(0.85, 1.15)))) + extra_fish

	var ice_bonus := (float(trip.get("ice_budget", 1.0)) - 1.0) * 0.25 + float(p["ice_box_tier"]) * 0.04 + float(pfx.get("grade_acc", 0.0))
	var base_acc := (0.86 if str(trip["skipper"]) == "owner" else (0.58 + crew_skill * 0.22)) + ice_bonus + storm_acc

	var target_id := str(trip.get("target_species_id", ""))
	for _i in range(haul_count):
		var sp := _pick_species(pool, target_id, rng, w_state)
		res.bait_used += 1
		var entry := res.add_catch(sp, clampf(base_acc + rng.randf_range(-0.10, 0.08), 0.35, 0.96), not res.auto_fished, rng)
		if eco_size < 0.99:
			entry["weight_kg"] = maxf(0.05, snappedf(float(entry.get("weight_kg", 0.5)) * eco_size, 0.01))
			entry["length_cm"] = CatchResult.length_for_weight(sp, float(entry["weight_kg"]))

	return res


func _trip_parts(trip: Dictionary) -> Dictionary:
	var raw: Variant = trip.get("parts", {})
	if typeof(raw) == TYPE_DICTIONARY and not (raw as Dictionary).is_empty():
		return raw as Dictionary
	return part_stats()


func _build_trip_report(trip: Dictionary, result: CatchResult, xp_gain: int = 0, leveled: Array = [], revealed: Array = []) -> Dictionary:
	var hand := 0
	var alive := 0
	var weight := 0.0
	for c in result.catches:
		weight += float(c.get("weight_kg", 0.0))
		if bool(c.get("hand_caught", false)):
			hand += 1
		if bool(c.get("alive", false)):
			alive += 1
	var s := sim()
	var lines: Array[String] = []
	lines.append(Loc.f("Landed %d fish (%.1f kg) from %s (%s).", [
		result.catches.size(), weight,
		str(trip.get("ground_name", trip.get("ground_id", "the sea"))),
		str(trip.get("boat_name", trip.get("boat_id", "boat"))),
	]))
	var w_id := str(trip.get("weather", s.weather.current_state if s.weather != null else "clear"))
	var w_name := s.weather.get_state_name(w_id) if s.weather != null else w_id.capitalize()
	lines.append(Loc.f("Weather at departure: %s.", w_name))
	if str(trip.get("skipper", "")) == OWNER and not (trip.get("crew_ids", []) as Array).is_empty():
		lines.append("Skipper's presence: crew morale +10%")
	if bool(trip.get("storm_hit", false)):
		var sev: Dictionary = trip.get("storm_events", {}) as Dictionary
		var bits: Array[String] = [Loc.f("hull -%.0f%%", float(sev.get("extra_wear", 6.0)))]
		if float(sev.get("gear_loss", 0.0)) > 0.0:
			bits.append(Loc.f("lost $%.0f rigging", float(sev["gear_loss"])))
		if str(sev.get("injured_name", "")) != "":
			bits.append(Loc.f("%s resting %dd", [str(sev["injured_name"]), int(sev.get("rest_days", 1))]))
		var mit_pct := int(round(float(sev.get("mitigation", 0.0)) * 100.0))
		lines.append(Loc.f("Storm hit: %s (hull & skipper cut impact %d%%).", [Loc.join(", ", bits), mit_pct]))
	if s.ecology != null:
		var g_id := str(trip.get("ground_id", ""))
		var g_avg := s.ecology.get_ground_stock_avg(g_id)
		if g_avg < 70.0:
			lines.append(s.ecology.status_summary(g_id))
	if bool(trip.get("breakdown_hit", false)):
		lines.append("Engine trouble at sea: hull took extra wear and the haul ran short.")
	if xp_gain > 0 and not (trip.get("crew_ids", []) as Array).is_empty():
		lines.append(Loc.f("Crew earned +%d XP.", xp_gain))
	for eff: Dictionary in trip.get("pair_effects", []):
		var msg := str(eff.get("message", ""))
		if msg != "":
			lines.append(msg)
	for rev: Dictionary in revealed:
		lines.append(Loc.f("Trait revealed: %s is %s.", [str(rev.get("name", "")), str(rev.get("trait_name", ""))]))
	for lv_info: Dictionary in leveled:
		lines.append(Loc.f("%s reached level %d!", [str(lv_info.get("name", "")), int(lv_info.get("new_level", 1))]))
	if hand > 0:
		var best_buyer: Dictionary = {}
		var best_premium := 0.0
		for buyer in s.market.buyers:
			var premium := float(buyer.get("hand_caught_premium", 0.0))
			if premium <= best_premium:
				continue
			if float(buyer.get("min_reputation", 0.0)) > s.company.reputation:
				continue
			best_buyer = buyer
			best_premium = premium
		if not best_buyer.is_empty():
			lines.append(Loc.f("Hand-caught premium: %s +%d%%", [str(best_buyer.get("name", best_buyer.get("id", ""))), int(round(best_premium * 100.0))]))
	return {
		"trip_id": int(trip.get("id", 0)),
		"harbor_id": harbor_id,
		"boat_id": str(trip.get("boat_id", DEFAULT_BOAT_ID)),
		"boat_name": str(trip.get("boat_name", DEFAULT_BOAT_ID)),
		"ground_id": str(trip.get("ground_id", "")),
		"ground_name": str(trip.get("ground_name", "")),
		"skipper": str(trip.get("skipper", "")),
		"days": int(trip.get("travel_days", 0)) + int(trip.get("total_sea_days", 0)),
		"fish": result.catches.size(),
		"weight_kg": snappedf(weight, 0.01),
		"hand_caught": hand,
		"alive": alive,
		"weather": w_id,
		"storm_odds": float(trip.get("storm_odds", 0.0)),
		"storm_hit": bool(trip.get("storm_hit", false)),
		"storm_events": trip.get("storm_events", {}),
		"breakdown_hit": bool(trip.get("breakdown_hit", false)),
		"xp_gain": xp_gain,
		"pair_effects": trip.get("pair_effects", []),
		"lost": result.lost_fish,
		"snaps": result.line_snaps,
		"lines": lines,
	}


func to_dict() -> Dictionary:
	var unlocked_g: Array[String] = []
	for g: Dictionary in grounds:
		if bool(g.get("available", false)):
			unlocked_g.append(str(g.get("id", "")))
	return {
		"boats": boats.duplicate(true),
		"used_listings": used_listings.duplicate(true),
		"used_week": used_week,
		"next_boat_num": _next_boat_num,
		"trips": trips.duplicate(true),
		"active_trip": active_trip.duplicate(true),
		"trips_launched": trips_launched,
		"parts": parts.duplicate(true),
		"unlocked_grounds": unlocked_g,
	}


func from_dict(data: Dictionary) -> void:
	var saved_boats := SimModule.copy_dict_array(data.get("boats", []))
	if not saved_boats.is_empty():
		boats = saved_boats
	_normalize_boats()
	_next_boat_num = maxi(boats.size() + 1, int(data.get("next_boat_num", boats.size() + 1)))
	var saved_used := SimModule.copy_dict_array(data.get("used_listings", []))
	if not saved_used.is_empty():
		used_listings = saved_used
	used_week = int(data.get("used_week", 0))

	# Migration: prefer trips[] array, fall back to single active_trip dict (#62).
	trips.clear()
	var saved_trips := SimModule.copy_dict_array(data.get("trips", []))
	if not saved_trips.is_empty():
		for t in saved_trips:
			if not t.has("boat_id"):
				t["boat_id"] = DEFAULT_BOAT_ID
			trips.append(t)
	else:
		var legacy := SimModule.copy_dict(data.get("active_trip", {}))
		if not legacy.is_empty():
			if not legacy.has("boat_id"):
				legacy["boat_id"] = DEFAULT_BOAT_ID
			trips.append(legacy)

	trips_launched = int(data.get("trips_launched", 0))
	var saved_parts: Variant = data.get("parts", {})
	parts.clear()
	for slot in PART_SLOTS:
		var t := 1
		if typeof(saved_parts) == TYPE_DICTIONARY:
			t = int((saved_parts as Dictionary).get(slot, 1))
		parts[slot] = clampi(t, 1, maxi(1, max_part_tier(slot)))
	var saved_grounds: Variant = data.get("unlocked_grounds", [])
	if typeof(saved_grounds) == TYPE_ARRAY:
		# Loading into a running game: chart only what this save had charted.
		# Branches share the home harbor's grounds and must not wipe them.
		if harbor_id == SimHarbor.HOME:
			for row: Dictionary in grounds + grounds_by_id.values():
				row["available"] = _charted_at_start.has(str(row.get("id", "")))
		for raw_gid: Variant in (saved_grounds as Array):
			var gid := str(raw_gid)
			if grounds_by_id.has(gid):
				(grounds_by_id[gid] as Dictionary)["available"] = true
				for g: Dictionary in grounds:
					if str(g.get("id", "")) == gid:
						g["available"] = true

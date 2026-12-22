class_name SimTown
extends SimModule
## Town restoration projects (PLAN §4.5) and named townsfolk NPCs with
## 0-5 hearts, favorite fish gifts, and heart bonuses (PLAN §4.2, §11.3).

const DATA_PATH := "res://data/town_projects.json"
const NPCS_PATH := "res://data/npcs.json"
const MAX_HEARTS: float = 5.0
const FAVORITE_GIFT_HEARTS: float = 1.0
const NORMAL_GIFT_HEARTS: float = 0.35
const TALK_HEARTS: float = 0.05

var projects: Array[Dictionary] = []
var projects_by_id: Dictionary = {}
## Project id -> true, only for open projects.
var restoration: Dictionary = {}

var npcs: Array[Dictionary] = []
var npcs_by_id: Dictionary = {}
## NPC id -> float hearts (0.0 .. 5.0)
var npc_hearts: Dictionary = {}
## NPC id -> last total_days when gifted (-1 = never)
var npc_gifted_day: Dictionary = {}
## NPC id -> last total_days when a chat gave hearts (-1 = never)
var npc_talked_day: Dictionary = {}
## NPC id -> true once met/talked to
var npc_met: Dictionary = {}
## NPC id -> int count of talks
var npc_talk_count: Dictionary = {}


func module_id() -> String:
	return "town"


func load_data() -> void:
	SimModule.load_json_list(DATA_PATH, "projects", projects, projects_by_id)
	SimModule.load_json_list(NPCS_PATH, "npcs", npcs, npcs_by_id)


# --- Town Restoration Projects ---

func get_projects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for project: Dictionary in projects:
		var entry: Dictionary = project.duplicate(true)
		entry["open"] = is_open(str(entry.get("id", "")))
		out.append(entry)
	return out


func is_open(project_id: String) -> bool:
	if not projects_by_id.has(project_id):
		return false
	return bool(restoration.get(project_id, false))


## Opens or closes a restoration project. False for an unknown project.
func set_project_open(project_id: String, open: bool) -> bool:
	if not projects_by_id.has(project_id):
		return false
	var was_open := bool(restoration.get(project_id, false))
	if was_open == open:
		return true
	if open:
		restoration[project_id] = true
	else:
		restoration.erase(project_id)
	var s := sim()
	if s != null:
		s.town_changed.emit(project_id, open)
		s.upgrades_changed.emit()
		if open and s.quests != null:
			s.quests.on_town_project_opened(project_id)
	return true


## Flips a project and returns its new open state. Unknown ids return false.
func toggle_project(project_id: String) -> bool:
	if not projects_by_id.has(project_id):
		return false
	var new_state := not is_open(project_id)
	set_project_open(project_id, new_state)
	return new_state


func open_count() -> int:
	var count := 0
	for project: Dictionary in projects:
		if bool(restoration.get(str(project.get("id", "")), false)):
			count += 1
	return count


## Checks whether a restoration project can be funded directly from the Town panel.
func can_restore_project(project_id: String) -> Dictionary:
	if not projects_by_id.has(project_id):
		return {"ok": false, "reason": "Unknown project."}
	if is_open(project_id):
		return {"ok": false, "reason": "Already restored."}
	var proj: Dictionary = projects_by_id[project_id] as Dictionary
	var cost := float(proj.get("cost", 0.0))
	var s := sim()
	if s == null:
		return {"ok": false, "reason": "No harbor."}
	if cost <= 0.0:
		var qlabel := str(proj.get("quest_label", "complete its story quest"))
		return {"ok": false, "reason": "Unlock through quest: %s" % qlabel}
	if s.company.money < cost:
		return {"ok": false, "reason": "Need $%.0f to restore %s." % [cost, str(proj.get("name", project_id))]}
	return {"ok": true, "cost": cost}


## Funds and opens a town restoration project, toggling the 3D town art & bonuses.
func restore_project(project_id: String) -> Dictionary:
	var check := can_restore_project(project_id)
	if not bool(check.get("ok", false)):
		return check
	var s := sim()
	var cost := float(check.get("cost", 0.0))
	s.company.add_money(-cost)
	set_project_open(project_id, true)
	var pname := str((projects_by_id[project_id] as Dictionary).get("name", project_id))
	return {"ok": true, "project_id": project_id, "name": pname, "cost": cost}


## Daily passive town income & upkeep bonuses from restored projects.
func tick_day() -> void:
	var s := sim()
	if s == null:
		return
	if is_open("ferry_pier"):
		s.company.add_money(18.0)
	if is_open("pella_cafe"):
		s.company.add_money(12.0)
	if is_open("net_makers_cottage") and s.tackle != null:
		s.tackle.repair_all_lures()


## Project bonus helpers (PLAN §4.5, M15 #82).
func night_fishing_unlocked() -> bool:
	if is_open("lighthouse"):
		return true
	var s := sim()
	return s != null and s.story != null and s.story.has_flag("night_fishing_unlocked")


func is_ferry_route_open() -> bool:
	return is_open("ferry_pier")


func get_cafe_bonus_mult() -> float:
	return 0.10 if is_open("pella_cafe") else 0.0


func get_hull_hold_bonus() -> float:
	return 0.15 if is_open("slipway") else 0.0


func get_gear_discount() -> float:
	var d := get_shop_discount()
	if is_open("net_makers_cottage"):
		d += 0.10
	return minf(0.30, d)


func get_lure_discount() -> float:
	return 0.15 if is_open("net_makers_cottage") else 0.0


func get_festival_prize_mult() -> float:
	return 1.50 if is_open("festival_stage") else 1.0


# --- Named Townsfolk & Friendship (M13 #69) ---

func get_npcs(include_hidden: bool = false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for npc: Dictionary in npcs:
		if not include_hidden and not bool(npc.get("in_town_panel", true)):
			continue
		out.append(get_npc(str(npc.get("id", ""))))
	return out


func get_npc(npc_id: String) -> Dictionary:
	if not npcs_by_id.has(npc_id):
		return {}
	var raw: Dictionary = npcs_by_id[npc_id] as Dictionary
	var entry: Dictionary = raw.duplicate(true)
	var hearts := get_hearts(npc_id)
	entry["short_name"] = short_name(npc_id)
	entry["hearts"] = hearts
	entry["hearts_int"] = int(floor(hearts))
	entry["met"] = bool(npc_met.get(npc_id, false))
	entry["talk_count"] = int(npc_talk_count.get(npc_id, 0))
	entry["gifted_today"] = is_gifted_today(npc_id)
	entry["talked_today"] = is_talked_today(npc_id)
	entry["bonus_active"] = get_heart_bonus_summary(npc_id)
	return entry


## Friendly short name for compact heart badges, reward tiles and jump labels.
func short_name(npc_id: String) -> String:
	var raw: Dictionary = npcs_by_id.get(npc_id, {}) as Dictionary
	var sn := str(raw.get("short_name", ""))
	if sn != "":
		return sn
	return str(raw.get("name", npc_id.capitalize())).get_slice(" ", 0)


func get_hearts(npc_id: String) -> float:
	return clampf(float(npc_hearts.get(npc_id, 0.0)), 0.0, MAX_HEARTS)


func get_hearts_int(npc_id: String) -> int:
	return int(floor(get_hearts(npc_id)))


func add_hearts(npc_id: String, delta: float) -> float:
	if not npcs_by_id.has(npc_id):
		return 0.0
	var old_val := get_hearts(npc_id)
	var new_val := clampf(snappedf(old_val + delta, 0.01), 0.0, MAX_HEARTS)
	npc_hearts[npc_id] = new_val
	var s := sim()
	if s != null and not is_equal_approx(old_val, new_val):
		s.npc_hearts_changed.emit(npc_id, int(floor(new_val)), new_val - old_val)
	return new_val


func is_gifted_today(npc_id: String) -> bool:
	var s := sim()
	if s == null:
		return false
	var last_day := int(npc_gifted_day.get(npc_id, -1))
	return last_day == s.calendar.total_days


func is_talked_today(npc_id: String) -> bool:
	var s := sim()
	return s != null and int(npc_talked_day.get(npc_id, -1)) == s.calendar.total_days


## Hearts for an everyday chat, once per day per person. Returns what was gained.
func gain_talk_hearts(npc_id: String) -> float:
	var s := sim()
	if s == null or not npcs_by_id.has(npc_id) or is_talked_today(npc_id):
		return 0.0
	npc_talked_day[npc_id] = s.calendar.total_days
	var before := get_hearts(npc_id)
	return add_hearts(npc_id, TALK_HEARTS) - before


func is_favorite_fish(npc_id: String, species_id: String) -> bool:
	if not npcs_by_id.has(npc_id):
		return false
	var raw: Dictionary = npcs_by_id[npc_id] as Dictionary
	var favs: Variant = raw.get("favorite_fish", [])
	if typeof(favs) != TYPE_ARRAY:
		return false
	for item: Variant in (favs as Array):
		if str(item) == species_id:
			return true
	return false


## Gifts one fresh fish from a cold-store crate to an NPC (once per day per NPC).
func gift_fish(npc_id: String, crate_id: int) -> Dictionary:
	if not npcs_by_id.has(npc_id):
		return {"ok": false, "reason": "Unknown townsfolk."}
	var s := sim()
	if s == null:
		return {"ok": false, "reason": "No harbor."}
	if is_gifted_today(npc_id):
		return {"ok": false, "reason": "Already gifted today."}
	var idx := SimInventory.find_item_index(s.home.inventory.cold_store, crate_id)
	if idx < 0:
		return {"ok": false, "reason": "Crate not found in Cold Store."}
	var crate: Dictionary = s.home.inventory.cold_store[idx]
	var sp_id := str(crate.get("species_id", ""))
	var sp_name := str(crate.get("species_name", sp_id))
	var fav := is_favorite_fish(npc_id, sp_id)
	var delta := FAVORITE_GIFT_HEARTS if fav else NORMAL_GIFT_HEARTS

	var qty := int(crate.get("qty", 1))
	if qty <= 1:
		s.home.inventory.cold_store.remove_at(idx)
	else:
		var per_fish_w := float(crate.get("weight_kg", 0.0)) / float(qty)
		crate["qty"] = qty - 1
		crate["weight_kg"] = maxf(0.0, snappedf(float(crate.get("weight_kg", 0.0)) - per_fish_w, 0.01))

	npc_gifted_day[npc_id] = s.calendar.total_days
	npc_met[npc_id] = true
	var new_hearts := add_hearts(npc_id, delta)
	var npc_name := str((npcs_by_id[npc_id] as Dictionary).get("name", npc_id))
	s.upgrades_changed.emit()
	return {
		"ok": true,
		"npc_id": npc_id,
		"npc_name": npc_name,
		"species_id": sp_id,
		"species_name": sp_name,
		"favorite": fav,
		"delta": delta,
		"hearts": new_hearts,
	}


func record_talk(npc_id: String) -> void:
	if not npcs_by_id.has(npc_id):
		return
	npc_met[npc_id] = true
	npc_talk_count[npc_id] = int(npc_talk_count.get(npc_id, 0)) + 1


## Direct ResourceLoader portrait helper (no static Resource cache, exit-leak safe).
func npc_portrait_texture(npc: Dictionary) -> Texture2D:
	var path := str(npc.get("portrait", ""))
	if path == "" and npc.has("model"):
		path = "res://assets/crew/%s.png" % str(npc.get("model", ""))
	if path != "" and ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


# --- Heart Bonuses (PLAN §11.3) ---

func get_cafe_hand_bonus() -> float:
	return float(get_hearts_int("pella")) * 0.04


func get_shop_discount() -> float:
	return minf(0.15, float(get_hearts_int("gunnar")) * 0.03)


func get_forecast_days() -> int:
	var days := 1
	if is_open("lighthouse"):
		days += 1
	if get_hearts_int("old_ebbe") >= 3:
		days += 1
	return days


func is_stock_info_unlocked() -> bool:
	if get_hearts_int("noor_haddad") >= 2:
		return true
	var s := sim()
	return s != null and s.story != null and s.story.is_chapter_completed("ch2")


func get_ferry_discount() -> float:
	return minf(0.25, float(get_hearts_int("juno_park")) * 0.05)


func get_rep_bonus_mult() -> float:
	return 1.0 + float(get_hearts_int("mayor_moen")) * 0.02


func get_heart_bonus_summary(npc_id: String) -> String:
	var h := get_hearts_int(npc_id)
	match npc_id:
		"pella":
			return "+%d%% hand-caught price at cafe" % int(round(get_cafe_hand_bonus() * 100.0)) if h > 0 else "Earn hearts for higher cafe prices"
		"gunnar":
			return "-%d%% gear and boat parts" % int(round(get_shop_discount() * 100.0)) if h > 0 else "Earn hearts for workshop discounts"
		"old_ebbe":
			return "%d-day weather forecast" % get_forecast_days()
		"noor_haddad":
			return "Stock survey data unlocked" if is_stock_info_unlocked() else "Unlocks stock data at 2 hearts"
		"juno_park":
			return "-%d%% ferry freight cost" % int(round(get_ferry_discount() * 100.0)) if h > 0 else "Earn hearts for cheaper ferry freight"
		"mayor_moen":
			return "+%d%% reputation gains" % int(round((get_rep_bonus_mult() - 1.0) * 100.0)) if h > 0 else "Earn hearts for council backing"
		_:
			return str((npcs_by_id.get(npc_id, {}) as Dictionary).get("heart_bonus_short", ""))


# --- Persistence ---

func to_dict() -> Dictionary:
	return {
		"restoration": restoration.duplicate(),
		"npc_hearts": npc_hearts.duplicate(),
		"npc_gifted_day": npc_gifted_day.duplicate(),
		"npc_talked_day": npc_talked_day.duplicate(),
		"npc_met": npc_met.duplicate(),
		"npc_talk_count": npc_talk_count.duplicate(),
	}


func from_dict(data: Dictionary) -> void:
	restoration.clear()
	npc_hearts.clear()
	npc_gifted_day.clear()
	npc_talked_day.clear()
	npc_met.clear()
	npc_talk_count.clear()

	var raw_rest: Variant = data.get("restoration", {})
	if typeof(raw_rest) == TYPE_DICTIONARY:
		var saved: Dictionary = raw_rest as Dictionary
		for key: Variant in saved:
			var project_id := str(key)
			if bool(saved[key]) and projects_by_id.has(project_id):
				restoration[project_id] = true

	var raw_hearts: Variant = data.get("npc_hearts", {})
	if typeof(raw_hearts) == TYPE_DICTIONARY:
		for key: Variant in (raw_hearts as Dictionary):
			var nid := str(key)
			if npcs_by_id.has(nid):
				npc_hearts[nid] = clampf(float((raw_hearts as Dictionary)[key]), 0.0, MAX_HEARTS)

	var raw_gift: Variant = data.get("npc_gifted_day", {})
	if typeof(raw_gift) == TYPE_DICTIONARY:
		for key: Variant in (raw_gift as Dictionary):
			npc_gifted_day[str(key)] = int((raw_gift as Dictionary)[key])

	var raw_talked: Variant = data.get("npc_talked_day", {})
	if typeof(raw_talked) == TYPE_DICTIONARY:
		for key: Variant in (raw_talked as Dictionary):
			npc_talked_day[str(key)] = int((raw_talked as Dictionary)[key])

	var raw_met: Variant = data.get("npc_met", {})
	if typeof(raw_met) == TYPE_DICTIONARY:
		for key: Variant in (raw_met as Dictionary):
			if bool((raw_met as Dictionary)[key]):
				npc_met[str(key)] = true

	var raw_talk: Variant = data.get("npc_talk_count", {})
	if typeof(raw_talk) == TYPE_DICTIONARY:
		for key: Variant in (raw_talk as Dictionary):
			npc_talk_count[str(key)] = int((raw_talk as Dictionary)[key])

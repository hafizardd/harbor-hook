class_name SimTown
extends SimModule
## Town restoration projects (PLAN §4.5) and named townsfolk NPCs with
## 0-5 hearts, favorite fish gifts, and heart bonuses (PLAN §4.2, §11.3).

const DATA_PATH := "res://data/town_projects.json"
const NPCS_PATH := "res://data/npcs.json"
const MAX_HEARTS: float = 5.0
const BIRTHDAY_GIFT_MULT: float = 3.0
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
		return {"ok": false, "reason": Loc.f("Unlock through quest: %s", qlabel)}
	if s.company.money < cost:
		return {"ok": false, "reason": Loc.f("Need $%.0f to restore %s.", [cost, str(proj.get("name", project_id))])}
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


## A crate to give somebody: a fish they love if there is one, else the first.
func best_gift_crate(npc_id: String) -> Dictionary:
	var store := sim().home.inventory.cold_store
	for c: Dictionary in store:
		if is_favorite_fish(npc_id, str(c.get("species_id", ""))):
			return c
	return store[0] if not store.is_empty() else {}


func is_birthday(npc_id: String) -> bool:
	var born: Array = (npcs_by_id.get(npc_id, {}) as Dictionary).get("birthday", []) as Array
	var today := sim().calendar
	return born.size() == 2 and str(born[0]) == today.get_season() and int(born[1]) == today.day_of_season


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
	var birthday := is_birthday(npc_id)
	if birthday:
		delta *= BIRTHDAY_GIFT_MULT

	s.home.inventory.take_fish(crate_id, 1)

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
		"birthday": birthday,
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
		return CharacterLook.portrait(str(npc["model"]))
	if path != "" and ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


# --- Catch Recognition & Pier Record Board (#217) ---

## Top showcase catch for the pier record board. Prioritizes the latest
## (tie-break: heaviest) caught legendary, else the heaviest species record.
## Returns {} when nothing has been recorded yet.
func get_catch_highlight() -> Dictionary:
	var s := sim()
	if s == null or s.home == null or s.home.inventory == null:
		return {}
	var leg := _best_legendary_catch(s)
	if not leg.is_empty():
		return leg
	var rec := _heaviest_record(s.home.inventory, s)
	if rec.is_empty():
		return {}
	return rec


## Concise, warm in-character line when a notable catch, rare morph, legendary,
## or Pella's dish of the week applies. Returns "" when nothing notable applies.
func get_npc_catch_reaction(npc_id: String) -> String:
	if not npcs_by_id.has(npc_id):
		return ""
	var s := sim()
	if s == null or s.home == null or s.home.inventory == null:
		return ""
	var inv := s.home.inventory
	var leg := _best_legendary_catch(s)
	var rec := _heaviest_record(inv, s)
	var fav_rec := _favorite_record(npc_id, inv, s)
	var morph_info := _best_rare_morph(inv, s)

	match npc_id:
		"pella":
			if not leg.is_empty():
				return Loc.f("Everyone in the café is talking about %s.", str(leg["species_name"]))
			if is_open("pella_cafe") and s.kitchen != null and s.kitchen.special != "" and s.kitchen.recipes_by_id.has(s.kitchen.special):
				var recipe: Dictionary = s.kitchen.recipes_by_id[s.kitchen.special] as Dictionary
				return Loc.f("This week's board features %s.", str(recipe.get("name", "")))
			if not fav_rec.is_empty():
				return Loc.f("A %.1f kg %s would make the lunch board shine.", [float(fav_rec["weight_kg"]), str(fav_rec["species_name"])])
			if not rec.is_empty():
				return Loc.f("Heard you landed a %.1f kg %s off the pier.", [float(rec["weight_kg"]), str(rec["species_name"])])
		"gunnar":
			if not leg.is_empty():
				return Loc.f("Solveig's old skiff held against %s. Good timber.", str(leg["species_name"]))
			if not fav_rec.is_empty():
				return Loc.f("Solid %.1f kg %s. That's honest harbor work.", [float(fav_rec["weight_kg"]), str(fav_rec["species_name"])])
			if not rec.is_empty() and float(rec["weight_kg"]) >= 2.0:
				return Loc.f("A %.1f kg %s will test any reel on this quay.", [float(rec["weight_kg"]), str(rec["species_name"])])
		"old_ebbe":
			if not leg.is_empty():
				return Loc.f("Kept the lamp clean for nights like %s.", str(leg["species_name"]))
			if not morph_info.is_empty():
				return Loc.f("Rare to spot a %s on these tides.", SpeciesDB.display_name(str(morph_info["species_name"]), str(morph_info["morph"])))
			if not fav_rec.is_empty():
				return Loc.f("A %.1f kg %s pairs well with my stove soup.", [float(fav_rec["weight_kg"]), str(fav_rec["species_name"])])
		"noor_haddad":
			if not leg.is_empty():
				return Loc.f("Your %s sighting reshapes our Skarra bank chart.", str(leg["species_name"]))
			if not morph_info.is_empty():
				return Loc.f("Logged your %s in my cove survey notes.", SpeciesDB.display_name(str(morph_info["species_name"]), str(morph_info["morph"])))
			if not rec.is_empty():
				return Loc.f("That %.1f kg %s is strong stock data.", [float(rec["weight_kg"]), str(rec["species_name"])])
		"mayor_moen":
			if not leg.is_empty():
				return Loc.f("Landing %s puts Lyngvik back on the map.", str(leg["species_name"]))
			if not rec.is_empty():
				return Loc.f("The council heard about your %.1f kg %s.", [float(rec["weight_kg"]), str(rec["species_name"])])
		"juno_park":
			if not leg.is_empty():
				return Loc.f("Mainland deckhands won't believe you landed %s.", str(leg["species_name"]))
			if not morph_info.is_empty():
				return Loc.f("Wait till the ferry crew hears about that %s.", SpeciesDB.display_name(str(morph_info["species_name"]), str(morph_info["morph"])))
			if not fav_rec.is_empty():
				return Loc.f("A %.1f kg %s? Worth an extra mug of tea.", [float(fav_rec["weight_kg"]), str(fav_rec["species_name"])])
		"mara_quinn":
			if not leg.is_empty():
				return Loc.f("You landed %s? Now the festival is a real race.", str(leg["species_name"]))
			if not rec.is_empty():
				return Loc.f("A %.1f kg %s? I'll beat that weight next tide.", [float(rec["weight_kg"]), str(rec["species_name"])])
		"captain_hal":
			if not leg.is_empty():
				return Loc.f("Forty years out, and you're the one who landed %s.", str(leg["species_name"]))
			if not rec.is_empty():
				return Loc.f("Proper %.1f kg %s. Reminds me of old Seal Rocks.", [float(rec["weight_kg"]), str(rec["species_name"])])
		"calder_voss":
			if not leg.is_empty():
				return Loc.f("Northgate's ledger didn't price in %s.", str(leg["species_name"]))
			if not rec.is_empty():
				return Loc.f("A %.1f kg %s draws eyes to this quay.", [float(rec["weight_kg"]), str(rec["species_name"])])
	return ""


func _best_legendary_catch(s: HarborSim) -> Dictionary:
	var best_id: String = ""
	var best_name: String = ""
	var best_weight: float = -1.0
	var best_day: int = -1
	var best_morph: String = "normal"

	if s.aquarium != null:
		for trophy: Dictionary in s.aquarium.trophies:
			var sp_id := str(trophy.get("species_id", ""))
			if sp_id == "":
				continue
			var day := int(trophy.get("day_mounted", 0))
			var weight := float(trophy.get("weight_kg", 0.0))
			var take := best_id == "" or day > best_day or (day == best_day and weight > best_weight)
			if take:
				best_id = sp_id
				var sp := s.species_db.get_by_id(sp_id)
				best_name = str(trophy.get("species_name", sp.get("name", sp_id)))
				best_weight = weight
				best_day = day
				var m := str(trophy.get("morph", "normal"))
				best_morph = m if m != "" else "normal"

	if best_id == "" and s.home != null and s.home.inventory != null:
		for raw_id: Variant in s.home.inventory.species_records:
			var sp_id := str(raw_id)
			var sp := s.species_db.get_by_id(sp_id)
			if not SpeciesDB.is_legendary(sp):
				continue
			var entry: Dictionary = s.home.inventory.species_records[raw_id] as Dictionary
			var weight := float(entry.get("weight_kg", 0.0))
			if best_id == "" or weight > best_weight:
				best_id = sp_id
				best_name = str(sp.get("name", sp_id))
				best_weight = weight
				best_morph = _species_rare_morph(s.home.inventory, sp_id)

	if best_id == "":
		return {}
	return {
		"species_id": best_id,
		"species_name": best_name,
		"weight_kg": snappedf(best_weight, 0.01),
		"is_legendary": true,
		"morph": best_morph,
	}


func _heaviest_record(inv: SimInventory, s: HarborSim) -> Dictionary:
	var best_id: String = ""
	var best_weight: float = -1.0
	for raw_id: Variant in inv.species_records:
		var sp_id := str(raw_id)
		var entry: Dictionary = inv.species_records[raw_id] as Dictionary
		var weight := float(entry.get("weight_kg", 0.0))
		if weight <= 0.0:
			continue
		if best_id == "" or weight > best_weight or (is_equal_approx(weight, best_weight) and sp_id < best_id):
			best_id = sp_id
			best_weight = weight
	if best_id == "":
		return {}
	var sp := s.species_db.get_by_id(best_id)
	return {
		"species_id": best_id,
		"species_name": str(sp.get("name", best_id)),
		"weight_kg": snappedf(best_weight, 0.01),
		"is_legendary": SpeciesDB.is_legendary(sp),
		"morph": _species_rare_morph(inv, best_id),
	}


func _favorite_record(npc_id: String, inv: SimInventory, s: HarborSim) -> Dictionary:
	var best_id: String = ""
	var best_weight: float = -1.0
	for raw_id: Variant in inv.species_records:
		var sp_id := str(raw_id)
		if not is_favorite_fish(npc_id, sp_id):
			continue
		var entry: Dictionary = inv.species_records[raw_id] as Dictionary
		var weight := float(entry.get("weight_kg", 0.0))
		if weight <= 0.0:
			continue
		if best_id == "" or weight > best_weight:
			best_id = sp_id
			best_weight = weight
	if best_id == "":
		return {}
	var sp := s.species_db.get_by_id(best_id)
	return {
		"species_id": best_id,
		"species_name": str(sp.get("name", best_id)),
		"weight_kg": snappedf(best_weight, 0.01),
		"is_legendary": SpeciesDB.is_legendary(sp),
		"morph": _species_rare_morph(inv, best_id),
	}


func _species_rare_morph(inv: SimInventory, sp_id: String) -> String:
	var page: Dictionary = inv.journal_entry(sp_id)
	var morphs: Dictionary = page.get("morphs", {}) as Dictionary
	for m: String in ["golden", "albino", "spotted", "dusk"]:
		if int(morphs.get(m, 0)) > 0:
			return m
	return "normal"


func _best_rare_morph(inv: SimInventory, s: HarborSim) -> Dictionary:
	var best_id: String = ""
	var best_morph: String = ""
	var best_mult: float = 0.0
	for raw_id: Variant in inv.journal:
		var sp_id := str(raw_id)
		var m := _species_rare_morph(inv, sp_id)
		if m == "normal":
			continue
		var mult := float(CatchResult.MORPH_MULT.get(m, 1.0))
		if best_id == "" or mult > best_mult or (is_equal_approx(mult, best_mult) and sp_id < best_id):
			best_id = sp_id
			best_morph = m
			best_mult = mult
	if best_id == "":
		return {}
	var sp := s.species_db.get_by_id(best_id)
	return {
		"species_id": best_id,
		"species_name": str(sp.get("name", best_id)),
		"morph": best_morph,
	}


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
			return Loc.f("+%d%% hand-caught price at café", int(round(get_cafe_hand_bonus() * 100.0))) if h > 0 else "Earn hearts for higher café prices"
		"gunnar":
			return Loc.f("-%d%% gear and boat parts", int(round(get_shop_discount() * 100.0))) if h > 0 else "Earn hearts for workshop discounts"
		"old_ebbe":
			return Loc.f("%d-day weather forecast", get_forecast_days())
		"noor_haddad":
			return "Stock survey data unlocked" if is_stock_info_unlocked() else "Unlocks stock data at 2 hearts"
		"juno_park":
			return Loc.f("-%d%% ferry freight cost", int(round(get_ferry_discount() * 100.0))) if h > 0 else "Earn hearts for cheaper ferry freight"
		"mayor_moen":
			return Loc.f("+%d%% reputation gains", int(round((get_rep_bonus_mult() - 1.0) * 100.0))) if h > 0 else "Earn hearts for council backing"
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

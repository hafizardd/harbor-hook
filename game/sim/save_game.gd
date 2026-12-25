class_name SaveGame
extends RefCounted
## Save files: schema v2, migration from v1, save slots.
##
## v2 layout (JSON):
##   {
##     "version": 2,
##     "saved_at": <unix seconds>,
##     "meta": {"player_name", "date": [year, season, day], "money", "slot"},   # for slot lists
##     "next_id": <int>,
##     "rng": {"seed", "state"},
##     "modules": {"<module id>": <module.to_dict()>, ...}
##   }
## v1 was one flat dictionary with "schema_version": 1 (pre-M7).

const VERSION: int = 2
const SLOTS: Array[String] = ["slot_1", "slot_2", "slot_3"]
const AUTOSAVE_SLOT := "autosave"
const DEFAULT_DIR := "user://saves"
const DEFAULT_LEGACY_V1_PATH := "user://harbor_save_v1.json"

## Tests point these at scratch paths.
static var save_dir: String = DEFAULT_DIR
## Where the v3 game saved; Continue still finds it and migrates it on load.
static var legacy_v1_path: String = DEFAULT_LEGACY_V1_PATH


static func all_slots() -> Array[String]:
	var out: Array[String] = SLOTS.duplicate()
	out.append(AUTOSAVE_SLOT)
	return out


static func slot_path(slot: String) -> String:
	return "%s/%s.json" % [save_dir, slot]


static func slot_label(slot: String) -> String:
	if slot == AUTOSAVE_SLOT:
		return "Autosave"
	return Loc.f("Slot %s", slot.trim_prefix("slot_"))


## The manual slot a save belongs to. The autosave remembers whose it is; ""
## when it does not (older saves).
static func home_slot(slot: String) -> String:
	if slot in SLOTS:
		return slot
	var meta: Variant = read_file(slot_path(slot)).get("meta", {})
	var home := str((meta as Dictionary).get("slot", "")) if typeof(meta) == TYPE_DICTIONARY else ""
	return home if home in SLOTS else ""


# --- Reading and writing ---

## Keys keep their order and numbers all their digits, so a loaded game goes on
## exactly like the one that was saved.
static func to_text(data: Dictionary) -> String:
	return JSON.stringify(data, "\t", false, true)


static func write_file(path: String, data: Dictionary) -> bool:
	var dir := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		if DirAccess.make_dir_recursive_absolute(dir) != OK:
			return false
	# The web build keeps user:// in IndexedDB and syncs a file when it is
	# closed, so write in place there; elsewhere write a temp file and swap it
	# in, so a crash mid-write keeps the old save.
	if OS.has_feature("web"):
		var wf := FileAccess.open(path, FileAccess.WRITE)
		if wf == null:
			return false
		wf.store_string(to_text(data))
		wf.close()
		return true
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(to_text(data))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(tmp, path) == OK


static func read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


static func delete_slot(slot: String) -> bool:
	var path := slot_path(slot)
	return FileAccess.file_exists(path) and DirAccess.remove_absolute(path) == OK


# --- Versions and migration ---

## Version of a save dictionary: 2, 1, or 0 when unknown.
static func version_of(data: Dictionary) -> int:
	if data.has("version"):
		return int(data["version"])
	if data.has("schema_version"):
		return int(data["schema_version"])
	return 0


## Returns the save as v2, migrating older versions. {} when unsupported.
static func migrate(data: Dictionary) -> Dictionary:
	match version_of(data):
		VERSION:
			return data if typeof(data.get("modules")) == TYPE_DICTIONARY else {}
		1:
			return migrate_v1_to_v2(data)
		_:
			return {}


## v1 (flat) -> v2 (per module). Staff become level-1 crew, the single boat
## becomes boat #1, the tutorial goals become Prologue quest progress, and
## anything missing gets its default.
static func migrate_v1_to_v2(v1: Dictionary) -> Dictionary:
	var crew: Array = []
	for raw in v1.get("hired_staff", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var m: Dictionary = (raw as Dictionary).duplicate(true)
		m["level"] = int(m.get("level", 1))
		m["xp"] = int(m.get("xp", 0))
		m["assignment"] = "" # v1 trips did not record who sailed
		crew.append(m)

	var trip: Dictionary = (v1.get("active_trip", {}) as Dictionary).duplicate(true) if typeof(v1.get("active_trip")) == TYPE_DICTIONARY else {}
	if not trip.is_empty():
		trip["boat_id"] = SimFleet.DEFAULT_BOAT_ID
		trip["skipper_id"] = "owner" if str(trip.get("skipper", "crew")) == "owner" else ""
		trip["crew_ids"] = []
		trip["crew_skill"] = float(v1.get("crew_skill", 0.68))

	var goals_done: Array = []
	if not (v1.get("discovered_species", {}) as Dictionary).is_empty():
		goals_done.append("catch_first")
	if not (v1.get("sale_history", []) as Array).is_empty():
		goals_done.append("first_sale")
	if not crew.is_empty():
		goals_done.append("hire_crew")
	if int(v1.get("trips_launched", 0)) > 0:
		goals_done.append("launch_trip")
	if bool(v1.get("smoker_unlocked", false)) and int(v1.get("crates_smoked", 0)) > 0:
		goals_done.append("build_smoker")
	if int(v1.get("festival_entries", 0)) > 0:
		goals_done.append("enter_festival")

	return {
		"version": VERSION,
		"saved_at": 0,
		"migrated_from": 1,
		"meta": {
			"player_name": str(v1.get("player_name", "Skipper")),
			"money": float(v1.get("money", 220.0)),
			"date": "",
		},
		"next_id": int(v1.get("next_id", 1)),
		"modules": {
			"calendar": _pick(v1, ["total_days", "year", "season_index", "day_of_season"]),
			"company": _pick(v1, ["money", "reputation", "know_how", "player_name", "player_look"]),
			"harbor_layout": _pick(v1, ["cold_store_level", "smoker_unlocked", "net_loft_level"]),
			"crew": {"hired_staff": crew},
			"market": _pick(v1, ["demand", "buyer_pressure", "sale_history"]),
			"inventory": _pick(v1, ["cold_store", "processing_batches", "smoked_stock", "discovered_species", "crates_smoked"]),
			"fleet": {
				"boats": [{"id": SimFleet.DEFAULT_BOAT_ID, "name": "Skiff", "hull": "skiff", "condition": 100.0, "berth_index": 0, "standing_order": {}}],
				"trips": [trip] if not trip.is_empty() else [],
				"active_trip": trip,
				"trips_launched": int(v1.get("trips_launched", 0)),
			},
			"events": _pick(v1, ["festival_wins", "festival_entries"]),
			"quests": {"prologue_goals_done": goals_done},
		},
	}


static func _pick(src: Dictionary, keys: Array) -> Dictionary:
	var out := {}
	for k in keys:
		if src.has(k):
			var v: Variant = src[k]
			out[k] = v.duplicate(true) if (v is Dictionary or v is Array) else v
	return out


# --- Slot listing ---

## Summary for menus: {slot, label, exists, version, saved_at, player_name, date, money, path}.
static func slot_info(slot: String) -> Dictionary:
	var path := slot_path(slot)
	var info := {"slot": slot, "label": slot_label(slot), "exists": false, "path": path}
	var data := read_file(path)
	if data.is_empty():
		return info
	var meta: Dictionary = data.get("meta", {}) if typeof(data.get("meta")) == TYPE_DICTIONARY else {}
	info["exists"] = version_of(data) in [1, VERSION]
	info["version"] = version_of(data)
	info["saved_at"] = int(data.get("saved_at", 0))
	info["player_name"] = str(meta.get("player_name", data.get("player_name", "")))
	var date: Variant = meta.get("date", "")
	info["date"] = SimCalendar.date_text(date as Array) if date is Array else str(date)
	info["money"] = float(meta.get("money", data.get("money", 0.0)))
	return info


static func list_slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot in all_slots():
		out.append(slot_info(slot))
	return out


## Path of the save Continue should load: the newest slot, else the legacy
## v1 file. "" when there is none.
static func latest_save_path() -> String:
	var best := ""
	var best_time := -1
	for info in list_slots():
		if bool(info["exists"]) and int(info.get("saved_at", 0)) > best_time:
			best_time = int(info.get("saved_at", 0))
			best = str(info["path"])
	if best == "" and FileAccess.file_exists(legacy_v1_path):
		best = legacy_v1_path
	return best


static func has_any_save() -> bool:
	return latest_save_path() != ""


## First manual slot with no save, else slot 1.
static func first_free_slot() -> String:
	for slot in SLOTS:
		if not bool(slot_info(slot)["exists"]):
			return slot
	return SLOTS[0]


## Slot a loaded path belongs to ("" for the legacy file), so the game keeps
## saving there.
static func slot_for_path(path: String) -> String:
	for slot in all_slots():
		if slot_path(slot) == path:
			return slot
	return ""

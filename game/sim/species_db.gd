class_name SpeciesDB
extends RefCounted
## Plain-data species catalogue loader (no Node dependencies).

const DATA_PATH := "res://data/species.json"

var _species: Array[Dictionary] = []
var _by_id: Dictionary = {}


func _init(path: String = DATA_PATH) -> void:
	load_from_file(path)


func load_from_file(path: String = DATA_PATH) -> bool:
	_species.clear()
	_by_id.clear()
	if not FileAccess.file_exists(path):
		push_error("SpeciesDB: missing data file %s" % path)
		return false
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("species"):
		push_error("SpeciesDB: invalid JSON format in %s" % path)
		return false
	for item in parsed["species"]:
		if typeof(item) == TYPE_DICTIONARY and item.has("id"):
			_species.append(item)
			_by_id[str(item["id"])] = item
	return not _species.is_empty()


func all_species() -> Array[Dictionary]:
	return _species


func get_by_id(species_id: String) -> Dictionary:
	return _by_id.get(species_id, {})


func filter(depth_band: String = "", season: String = "", allow_hand_only: bool = true) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sp in _species:
		if depth_band != "" and str(sp.get("depth_band", "")) != depth_band:
			continue
		if not allow_hand_only and bool(sp.get("hand_only", false)):
			continue
		if season != "":
			var seasons: Array = sp.get("seasons", [])
			if not seasons.is_empty() and not seasons.has(season):
				continue
		out.append(sp)
	return out

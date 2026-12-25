class_name SpeciesDB
extends RefCounted
## Plain-data species catalogue loader (no Node dependencies).

const DATA_PATH := "res://data/species.json"
const RARITY_ORDER: Array[String] = ["common", "uncommon", "rare", "epic", "legendary"]
const RARITY_LABEL := {
	"common": "Common",
	"uncommon": "Uncommon",
	"rare": "Rare",
	"epic": "Epic",
	"legendary": "Legendary",
}
const RARITY_STARS := {
	"common": 1,
	"uncommon": 2,
	"rare": 3,
	"epic": 4,
	"legendary": 5,
}
const RARITY_COLOR := {
	"common": Color(0.56, 0.66, 0.72),
	"uncommon": Color(0.22, 0.72, 0.52),
	"rare": Color(0.29, 0.60, 0.96),
	"epic": Color(0.77, 0.48, 0.96),
	"legendary": Color(0.96, 0.72, 0.19),
}

var _species: Array[Dictionary] = []
var _by_id: Dictionary = {}


## "Golden Mackerel" for a rare morph, the plain name otherwise. Whole phrases,
## because other languages put the color behind the fish.
static func display_name(species_name: String, morph: String) -> String:
	match morph:
		"golden":
			return Loc.f("Golden %s", species_name)
		"albino":
			return Loc.f("Albino %s", species_name)
		"melanistic":
			return Loc.f("Melanistic %s", species_name)
		"giant":
			return Loc.f("Giant %s", species_name)
	return species_name


static func rarity_of(species: Dictionary) -> String:
	if bool(species.get("legendary", false)):
		return "legendary"
	var r: String = str(species.get("rarity", "common")).to_lower()
	return r if RARITY_STARS.has(r) else "common"


## A species the player can actually catch (all legendaries are catchable;
## crab and lobster only come up in pots).
static func is_catchable(species: Dictionary) -> bool:
	return not species.is_empty() and bool(species.get("catchable", true))


## Caught in pots (SimPots), never on a rod or in a net.
static func is_pot_only(species: Dictionary) -> bool:
	return bool(species.get("pot_only", false))


static func is_legendary(species: Dictionary) -> bool:
	return bool(species.get("legendary", false))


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


## Ground ids a species is tagged to, in data order.
func grounds_for(species: Dictionary) -> Array:
	var raw: Variant = species.get("grounds", [])
	var out: Array = []
	if typeof(raw) == TYPE_ARRAY:
		out = raw
	return out


## The old three-argument call still works: filter(band, season, allow_hand_only).
## Non-catchable species and legendaries stay out unless asked for.
func filter(depth_band: String = "", season: String = "", allow_hand_only: bool = true, ground_id: String = "", include_legendary: bool = false, time_of_day: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sp in _species:
		if not is_catchable(sp):
			continue
		if is_legendary(sp) and not include_legendary:
			continue
		if depth_band != "" and str(sp.get("depth_band", "")) != depth_band:
			continue
		if not allow_hand_only and bool(sp.get("hand_only", false)):
			continue
		if ground_id != "" and not grounds_for(sp).has(ground_id):
			continue
		if time_of_day != "":
			var tod := str(sp.get("time_of_day", "any"))
			if tod != "any" and tod != time_of_day:
				continue
		if season != "":
			var seasons: Array = sp.get("seasons", [])
			if not seasons.is_empty() and not seasons.has(season):
				continue
		out.append(sp)
	return out


## Catchable, non-legendary species (hand-only ones included) for a ground.
func catchable_species(ground_id: String = "") -> Array[Dictionary]:
	return filter("", "", true, ground_id, false)


## What the pots catch at a ground.
func pot_species(ground_id: String) -> Array[Dictionary]:
	return _species.filter(func(sp: Dictionary) -> bool: return is_pot_only(sp) and grounds_for(sp).has(ground_id))

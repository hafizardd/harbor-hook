class_name CatchResult
extends RefCounted
## Plain-data result returned by a fishing session (hand-fished or auto-fished) to Sim.
##
## Each entry in `catches` is a Dictionary:
##   species_id, species_name, weight_kg, grade, base_price, hand_caught,
##   depth_band                      (v1 fields, always present)
##   length_cm, morph, lure_id, handling, is_record, is_first, is_legendary,
##   rarity, xp                      (v4 / M8 fields; defaults for old producers)
## `handling` is -1.0 when the fish was not fought by hand.

const GRADE_ORDER: Array[String] = ["A", "B", "C", "D"]
## Handling score needed for +1 and +2 grade steps (PLAN §7.6).
const HANDLING_STEP_1: float = 0.45
const HANDLING_STEP_2: float = 0.80

var location: String = "pier"
var season: String = "spring"
var catches: Array[Dictionary] = []
var bait_used: int = 0
var line_snaps: int = 0
var lost_fish: int = 0
var auto_fished: bool = false
var duration_sec: float = 0.0
## Strike timing per bite, for tuning (seconds from bite to click; -1 = missed).
var strike_log: Array[float] = []


static func grade_from_accuracy(ratio: float) -> String:
	if ratio >= 0.82:
		return "A"
	if ratio >= 0.62:
		return "B"
	if ratio >= 0.42:
		return "C"
	return "D"


## Grade of a hand-fought fish: base(ice box tier, weather) + handling bonus
## (0 to +2 steps), capped at A. Tier 0 with no weather penalty starts at C.
static func hand_grade(handling: float, ice_box_tier: int = 0, weather: String = "fair") -> String:
	var steps := 1 + clampi(ice_box_tier, 0, 2) # 0 = D, 1 = C, 2 = B, 3 = A
	if weather in ["storm", "heatwave"]:
		steps -= 1
	steps += handling_bonus(handling)
	steps = clampi(steps, 0, 3)
	return GRADE_ORDER[3 - steps]


static func handling_bonus(handling: float) -> int:
	if handling >= HANDLING_STEP_2:
		return 2
	if handling >= HANDLING_STEP_1:
		return 1
	return 0


## Body length from weight with a cube-root rule around the species' base size.
static func length_for_weight(species: Dictionary, weight_kg: float) -> float:
	var base_w := maxf(float(species.get("base_weight_kg", 1.0)), 0.01)
	var base_len := float(species.get("base_length_cm", 20.0 + 18.0 * pow(base_w, 1.0 / 3.0)))
	return snappedf(base_len * pow(maxf(weight_kg, 0.01) / base_w, 1.0 / 3.0), 0.1)


## v1 producer API (auto-fish, crew trips, old tests). Fills v4 fields with defaults.
func add_catch(species: Dictionary, accuracy: float, hand_caught: bool = true, rng: RandomNumberGenerator = null) -> Dictionary:
	var base_w: float = float(species.get("base_weight_kg", 1.0))
	var jitter := 1.0
	if rng != null:
		jitter = rng.randf_range(0.84, 1.24)
	var weight := snappedf(base_w * jitter, 0.01)
	var grade := grade_from_accuracy(accuracy) if hand_caught else ("B" if accuracy >= 0.65 else "C")
	var entry := _make_entry(species, weight, grade, hand_caught)
	catches.append(entry)
	return entry


## v4 hand-fishing API: the fish was fought and landed by the owner.
## info: weight_kg, handling (0..1), lure_id, morph, is_record, is_first,
## is_legendary, ice_box_tier, weather.
func add_hand_catch(species: Dictionary, info: Dictionary) -> Dictionary:
	var weight := snappedf(float(info.get("weight_kg", species.get("base_weight_kg", 1.0))), 0.01)
	var handling := clampf(float(info.get("handling", 0.0)), 0.0, 1.0)
	var grade := hand_grade(handling, int(info.get("ice_box_tier", 0)), str(info.get("weather", "fair")))
	var entry := _make_entry(species, weight, grade, true)
	entry["handling"] = snappedf(handling, 0.01)
	entry["lure_id"] = str(info.get("lure_id", ""))
	entry["morph"] = str(info.get("morph", "normal"))
	entry["is_record"] = bool(info.get("is_record", false))
	entry["is_first"] = bool(info.get("is_first", false))
	entry["is_legendary"] = bool(info.get("is_legendary", false))
	if bool(entry["is_legendary"]):
		entry["rarity"] = "legendary"
	entry["xp"] = xp_for(entry)
	catches.append(entry)
	return entry


## Owner XP for one catch (stored now, spent on angler perks in M10).
static func xp_for(entry: Dictionary) -> int:
	if not bool(entry.get("hand_caught", false)):
		return 0
	var xp := 4 + int(round(float(entry.get("weight_kg", 0.0)) * 2.0))
	xp += int(round(maxf(float(entry.get("handling", 0.0)), 0.0) * 6.0))
	if bool(entry.get("is_first", false)):
		xp += 10
	if bool(entry.get("is_record", false)):
		xp += 5
	if bool(entry.get("is_legendary", false)):
		xp += 50
	return xp


func _make_entry(species: Dictionary, weight: float, grade: String, hand_caught: bool) -> Dictionary:
	return {
		"species_id": str(species.get("id", "mackerel")),
		"species_name": str(species.get("name", "Mackerel")),
		"weight_kg": weight,
		"grade": grade,
		"base_price": int(species.get("base_price", 12)),
		"hand_caught": hand_caught,
		"depth_band": str(species.get("depth_band", "shallow")),
		"length_cm": length_for_weight(species, weight),
		"morph": "normal",
		"lure_id": "",
		"handling": -1.0,
		"is_record": false,
		"is_first": false,
		"is_legendary": bool(species.get("legendary", false)),
		"rarity": SpeciesDB.rarity_of(species),
		"xp": 0,
	}


func total_weight_kg() -> float:
	var total := 0.0
	for c in catches:
		total += float(c.get("weight_kg", 0.0))
	return snappedf(total, 0.01)


func total_xp() -> int:
	var total := 0
	for c in catches:
		total += int(c.get("xp", 0))
	return total


func grade_counts() -> Dictionary:
	var counts := {"A": 0, "B": 0, "C": 0, "D": 0}
	for c in catches:
		var g := str(c.get("grade", "C"))
		counts[g] = int(counts.get(g, 0)) + 1
	return counts


func summary_text() -> String:
	if catches.is_empty():
		return "No fish landed (bait used: %d, snaps: %d)." % [bait_used, line_snaps]
	var gc := grade_counts()
	var mode_tag := " [Auto-fished]" if auto_fished else ""
	return "Landed %d fish (%.2f kg) — A:%d B:%d C:%d D:%d%s" % [
		catches.size(),
		total_weight_kg(),
		gc["A"],
		gc["B"],
		gc["C"],
		gc["D"],
		mode_tag,
	]

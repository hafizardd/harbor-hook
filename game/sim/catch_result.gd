class_name CatchResult
extends RefCounted
## Plain-data result returned by a fishing session (hand-fished or auto-fished) to Sim.
##
## Each entry in `catches` is a Dictionary:
##   species_id, species_name, weight_kg, grade, base_price, hand_caught,
##   depth_band                      (v1 fields, always present)
##   length_cm, morph, lure_id, handling, is_record, is_first, is_legendary,
##   rarity, released, clean, xp     (M8/M9 fields; defaults for old producers)
## `handling` is -1.0 when the fish was not fought by hand.
## `released` is true for catch-and-release species: no crate, but it still
## counts towards the journal and the record list.

const GRADE_ORDER: Array[String] = ["A", "B", "C", "D"]
## Handling score needed for +1 and +2 grade steps (PLAN §7.6).
const HANDLING_STEP_1: float = 0.45
const HANDLING_STEP_2: float = 0.80
## A clean fight (FishFight.streak, 0-5) pays: +10% XP and +4% price per level,
## and one grade step from CLEAN_GRADE_LEVEL up.
const CLEAN_MAX: int = 5
const CLEAN_GRADE_LEVEL: int = 4
const CLEAN_XP: float = 0.10
const CLEAN_PRICE: float = 0.04
## Rare colorings: ~1/150 of catches, worth 2-3x at the market (PLAN §9.1).
const MORPH_ONE_IN: float = 150.0
const MORPH_MULT := {
	"golden": 3.0,
	"albino": 2.6,
	"spotted": 2.2,
	"dusk": 2.0,
}
const MORPH_WEIGHTS := {
	"golden": 1.0,
	"albino": 1.5,
	"spotted": 2.5,
	"dusk": 3.0,
}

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
## Lures lost to snags and snaps this session (M10).
var lures_lost: int = 0
var lost_lure_ids: Array[String] = []
## Lure id -> casts, for wear. Bait uses are keyed under "bait".
var lure_uses: Dictionary = {}
## "live", "cut" or "" for the bait lure; the box consumes this at session end.
## The per-kind counters make a mixed live/cut session exact.
var bait_kind: String = ""
var bait_used_live: int = 0
var bait_used_cut: int = 0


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


static func _base_length(species: Dictionary) -> float:
	var base_w := maxf(float(species.get("base_weight_kg", 1.0)), 0.01)
	return maxf(float(species.get("base_length_cm", 20.0 + 18.0 * pow(base_w, 1.0 / 3.0))), 0.1)


## Body length from weight with a cube-root rule around the species' base size.
static func length_for_weight(species: Dictionary, weight_kg: float) -> float:
	var base_w := maxf(float(species.get("base_weight_kg", 1.0)), 0.01)
	return snappedf(_base_length(species) * pow(maxf(weight_kg, 0.01) / base_w, 1.0 / 3.0), 0.1)


## Weight from body length: the inverse cube of length_for_weight.
static func weight_for_length(species: Dictionary, length_cm: float) -> float:
	var base_w := maxf(float(species.get("base_weight_kg", 1.0)), 0.01)
	return snappedf(base_w * pow(maxf(length_cm, 0.1) / _base_length(species), 3.0), 0.01)


## A catch's size variant: 0.72-1.28 of the species' base length.
static func roll_length(species: Dictionary, rng: RandomNumberGenerator) -> float:
	if rng == null:
		return snappedf(_base_length(species), 0.1)
	return snappedf(_base_length(species) * rng.randf_range(0.72, 1.28), 0.1)


## "normal" almost always; otherwise a weighted rare coloring. `luck` > 1 is
## the Instinct branch's rare-colour perk.
static func roll_morph(rng: RandomNumberGenerator, luck: float = 1.0) -> String:
	if rng == null or rng.randf() >= luck / MORPH_ONE_IN:
		return "normal"
	var total := 0.0
	for w in MORPH_WEIGHTS.values():
		total += float(w)
	var roll := rng.randf() * total
	for morph: String in MORPH_WEIGHTS:
		roll -= float(MORPH_WEIGHTS[morph])
		if roll <= 0.0:
			return morph
	return "dusk"


## Price of one fish after its morph multiplier.
static func price_for(species: Dictionary, morph: String) -> int:
	return int(round(float(species.get("base_price", 12)) * float(MORPH_MULT.get(morph, 1.0))))


## v1 producer API (auto-fish, crew trips, old tests). Fills v4 fields with defaults.
## With an rng it rolls a size variant (length -> weight) and a rare morph.
func add_catch(species: Dictionary, accuracy: float, hand_caught: bool = true, rng: RandomNumberGenerator = null) -> Dictionary:
	var length := _base_length(species)
	var weight := float(species.get("base_weight_kg", 1.0))
	var morph := "normal"
	if rng != null:
		length = roll_length(species, rng)
		weight = weight_for_length(species, length)
		morph = roll_morph(rng)
	var grade := grade_from_accuracy(accuracy) if hand_caught else ("B" if accuracy >= 0.65 else "C")
	var entry := _make_entry(species, weight, grade, hand_caught, length, morph)
	catches.append(entry)
	return entry


## v4 hand-fishing API: the fish was fought and landed by the owner.
## info: weight_kg, length_cm, handling (0..1), lure_id, morph, is_record,
## is_first, is_legendary, ice_box_tier, weather, clean (0..5 clean-play level).
func add_hand_catch(species: Dictionary, info: Dictionary) -> Dictionary:
	var length := float(info.get("length_cm", 0.0))
	var weight := float(info.get("weight_kg", 0.0))
	if length <= 0.0 and weight > 0.0:
		length = length_for_weight(species, weight)
	if weight <= 0.0:
		weight = weight_for_length(species, length) if length > 0.0 else float(species.get("base_weight_kg", 1.0))
	weight = snappedf(weight, 0.01)
	var handling := clampf(float(info.get("handling", 0.0)), 0.0, 1.0)
	var grade := hand_grade(handling, int(info.get("ice_box_tier", 0)), str(info.get("weather", "fair")))
	var clean := clampi(int(info.get("clean", 0)), 0, CLEAN_MAX)
	if clean >= CLEAN_GRADE_LEVEL:
		grade = GRADE_ORDER[maxi(0, GRADE_ORDER.find(grade) - 1)]
	var entry := _make_entry(species, weight, grade, true, length, str(info.get("morph", "normal")))
	entry["clean"] = clean
	entry["base_price"] = int(round(float(entry["base_price"]) * (1.0 + CLEAN_PRICE * float(clean))))
	entry["handling"] = snappedf(handling, 0.01)
	entry["lure_id"] = str(info.get("lure_id", ""))
	entry["is_record"] = bool(info.get("is_record", false))
	entry["is_first"] = bool(info.get("is_first", false))
	entry["is_legendary"] = bool(info.get("is_legendary", bool(species.get("legendary", false))))
	if bool(entry["is_legendary"]):
		entry["rarity"] = "legendary"
	entry["alive"] = bool(info.get("alive", false))
	if bool(info.get("night", false)):
		entry["night"] = true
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
	return int(round(float(xp) * (1.0 + CLEAN_XP * float(int(entry.get("clean", 0))))))


func _make_entry(species: Dictionary, weight: float, grade: String, hand_caught: bool, length_cm: float = -1.0, morph: String = "normal") -> Dictionary:
	var use_morph := morph if MORPH_MULT.has(morph) else "normal"
	var length := length_cm if length_cm > 0.0 else length_for_weight(species, weight)
	return {
		"species_id": str(species.get("id", "mackerel")),
		"species_name": str(species.get("name", "Mackerel")),
		"weight_kg": weight,
		"grade": grade,
		"base_price": price_for(species, use_morph),
		"hand_caught": hand_caught,
		"depth_band": str(species.get("depth_band", "shallow")),
		"length_cm": length,
		"morph": use_morph,
		"lure_id": "",
		"handling": -1.0,
		"is_record": false,
		"is_first": false,
		"is_legendary": bool(species.get("legendary", false)),
		"rarity": SpeciesDB.rarity_of(species),
		"released": bool(species.get("release_only", false)),
		"alive": false,
		"clean": 0,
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


func released_count() -> int:
	var n := 0
	for c in catches:
		if bool(c.get("released", false)):
			n += 1
	return n


func hand_caught_count() -> int:
	var n := 0
	for c in catches:
		if bool(c.get("hand_caught", false)):
			n += 1
	return n


func grade_counts() -> Dictionary:
	var counts := {"A": 0, "B": 0, "C": 0, "D": 0}
	for c in catches:
		var g := str(c.get("grade", "C"))
		counts[g] = int(counts.get(g, 0)) + 1
	return counts


func summary_text() -> String:
	var lost_lures := ""
	if lures_lost > 0:
		lost_lures = Loc.f(" — %d lure%s lost", [lures_lost, "" if lures_lost == 1 else "s"])
	if catches.is_empty():
		return Loc.f("No fish landed (bait used: %d, snaps: %d)%s.", [bait_used, line_snaps, lost_lures])
	var gc := grade_counts()
	var mode_tag := " [Auto-fished]" if auto_fished else ""
	var text := Loc.f("Landed %d fish (%.2f kg) — A:%d B:%d C:%d D:%d%s", [
		catches.size(),
		total_weight_kg(),
		gc["A"],
		gc["B"],
		gc["C"],
		gc["D"],
		mode_tag,
	])
	var released := released_count()
	if released > 0:
		text += Loc.f(" — %d released", released)
	if lures_lost > 0:
		text += Loc.f(" — %d lure%s lost", [lures_lost, "" if lures_lost == 1 else "s"])
	return text

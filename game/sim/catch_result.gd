class_name CatchResult
extends RefCounted
## Plain-data result returned by a fishing session (hand-fished or auto-fished) to Sim.

var location: String = "pier"
var season: String = "spring"
var catches: Array[Dictionary] = [] # { species_id, species_name, weight_kg, grade, base_price, hand_caught, depth_band }
var bait_used: int = 0
var line_snaps: int = 0
var lost_fish: int = 0
var auto_fished: bool = false
var duration_sec: float = 0.0


static func grade_from_accuracy(ratio: float) -> String:
	if ratio >= 0.82:
		return "A"
	if ratio >= 0.62:
		return "B"
	if ratio >= 0.42:
		return "C"
	return "D"


func add_catch(species: Dictionary, accuracy: float, hand_caught: bool = true, rng: RandomNumberGenerator = null) -> Dictionary:
	var base_w: float = float(species.get("base_weight_kg", 1.0))
	var jitter := 1.0
	if rng != null:
		jitter = rng.randf_range(0.84, 1.24)
	var weight := snappedf(base_w * jitter, 0.01)
	var grade := grade_from_accuracy(accuracy) if hand_caught else ("B" if accuracy >= 0.65 else "C")
	var entry := {
		"species_id": str(species.get("id", "mackerel")),
		"species_name": str(species.get("name", "Mackerel")),
		"weight_kg": weight,
		"grade": grade,
		"base_price": int(species.get("base_price", 12)),
		"hand_caught": hand_caught,
		"depth_band": str(species.get("depth_band", "shallow")),
	}
	catches.append(entry)
	return entry


func total_weight_kg() -> float:
	var total := 0.0
	for c in catches:
		total += float(c.get("weight_kg", 0.0))
	return snappedf(total, 0.01)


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

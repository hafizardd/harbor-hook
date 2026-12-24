class_name FishAngler
extends RefCounted
## Simulated anglers for tuning fights, no nodes. Three skills play the same
## FishFight with human-sized flaws: they see the gauge late, aim for a spot in
## the green with some slop, and now and then freeze on a move.
##
## tools/fight_bench.gd prints the tables; tests/verify_m20_fishing.gd holds them.

const SKILLS: Array[String] = ["novice", "average", "good"]
const DT: float = 1.0 / 30.0
const MAX_TIME: float = 150.0
## react: seconds the angler sees the gauge late. slop: how far past its goal it
## lets the gauge drift before acting. lead: how much of the gauge's speed it
## allows for. misread: chance to ignore a move and carry on as before.
const SKILL := {
	"novice": {"react": 0.32, "slop": 0.07, "lead": 0.35, "misread": 0.40},
	"average": {"react": 0.24, "slop": 0.04, "lead": 0.60, "misread": 0.18},
	"good": {"react": 0.17, "slop": 0.02, "lead": 0.85, "misread": 0.05},
}


## The gear stats of a full set at `tier`, as the harbor hands them to a day.
static func gear_for(tier: int) -> Dictionary:
	return gear_set(tier, tier, tier)


static func gear_set(rod: int, reel: int, line: int) -> Dictionary:
	var g := SimGear.new()
	g.load_data()
	g.tiers = {"rod": rod, "reel": reel, "line": line}
	return g.stats()


## One whole fight. {landed, end, time, handling}
static func play(sp: Dictionary, weight: float, skill: String, gear: Dictionary, rng: RandomNumberGenerator, assists: Dictionary = {}) -> Dictionary:
	var k: Dictionary = SKILL[skill]
	var f := FishFight.new()
	f.setup(sp, weight, rng.randf_range(9.0, 14.0), gear, assists)
	var lag := maxi(1, int(round(float(k["react"]) / DT)))
	var seen: Array[Vector2] = [] # gauge, middle of the green
	var frozen := false
	var last_goal := 0.6
	var seen_move := ""
	while f.time < MAX_TIME:
		if f.outcome == "ready":
			return {"landed": true, "end": "landed", "time": f.time, "handling": f.handling()}
		if f.outcome != "":
			return {"landed": false, "end": f.outcome, "time": f.time, "handling": 0.0}
		# What the angler sees is `react` old.
		seen.append(Vector2(f.tension, (f.safe_band.x + f.safe_band.y) * 0.5))
		var at := maxi(0, seen.size() - lag)
		var speed := (seen[at].x - seen[maxi(0, at - 1)].x) / DT
		if f.current_move() != seen_move:
			seen_move = f.current_move()
			frozen = seen_move != "" and rng.randf() < float(k["misread"])
		if not frozen:
			last_goal = seen[at].y
		var guess := seen[at].x + speed * float(k["react"]) * float(k["lead"])
		if guess < last_goal - float(k["slop"]) * 0.5:
			f.reeling = true
		elif guess > last_goal + float(k["slop"]):
			f.reeling = false
		f.step(DT, rng)
		f.events.clear()
	return {"landed": false, "end": "timeout", "time": f.time, "handling": 0.0}


## Many fights with one species. {landed: share, time: mean of the landed, ends: {}}
static func run_species(sp: Dictionary, skill: String, gear: Dictionary, trials: int, assists: Dictionary = {}) -> Dictionary:
	var landed := 0
	var time := 0.0
	var handling := 0.0
	var ends := {}
	for i in trials:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Loc.f("%s %d", [sp["id"], i]))
		var weight := float(sp["base_weight_kg"]) * pow(rng.randf_range(0.8, 1.2), 3.0)
		var r := play(sp, weight, skill, gear, rng, assists)
		if bool(r["landed"]):
			landed += 1
			time += float(r["time"])
			handling += float(r["handling"])
		else:
			ends[r["end"]] = int(ends.get(r["end"], 0)) + 1
	return {"landed": float(landed) / maxf(float(trials), 1.0), "time": time / maxf(float(landed), 1.0),
		"handling": handling / maxf(float(landed), 1.0), "ends": ends}


## The same over every fish of a rarity the player can hook.
static func run_class(db: SpeciesDB, rarity: String, skill: String, gear: Dictionary, trials: int, assists: Dictionary = {}) -> Dictionary:
	var landed := 0.0
	var time := 0.0
	var n := 0
	for sp in class_species(db, rarity):
		var r := run_species(sp, skill, gear, trials, assists)
		landed += float(r["landed"])
		time += float(r["time"]) * float(r["landed"])
		n += 1
	return {"landed": landed / maxf(float(n), 1.0), "time": time / maxf(landed, 0.001)}


static func class_species(db: SpeciesDB, rarity: String) -> Array[Dictionary]:
	return db.all_species().filter(func(sp: Dictionary) -> bool:
		return SpeciesDB.rarity_of(sp) == rarity and SpeciesDB.is_catchable(sp))


## Share of the pond's spawns by rarity for a water, season and gear.
static func spawn_odds(db: SpeciesDB, ground: String, bands: Array, season: String, gear: Dictionary, lure: Dictionary = {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var pond := FishPond.new()
	pond.setup(db, {
		"bands": bands,
		"season": season,
		"ground": ground,
		"fish_count": 1,
		"rare_luck": float(gear.get("rare_luck", 1.0)),
		"active_lure_id": str(lure.get("id", "")),
	}, rng)
	var out := {"common": 0.0, "uncommon": 0.0, "rare": 0.0, "epic": 0.0}
	for sp in pond._pool:
		out[SpeciesDB.rarity_of(sp)] += pond._spawn_weight(sp)
	var total := 0.0
	for r: String in out:
		total += float(out[r])
	for r: String in out:
		out[r] = float(out[r]) / maxf(total, 0.001)
	return out

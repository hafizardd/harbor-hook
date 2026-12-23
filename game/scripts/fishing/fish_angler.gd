class_name FishAngler
extends RefCounted
## Simulated anglers for tuning fights (#168), no nodes. Three skills play the
## same FishFight with human-sized flaws: they see the tension late, misread a
## move now and then and set the drag better or worse.
##
## tools/fight_bench.gd prints the tables; tests/verify_m20_fishing.gd holds them.

const SKILLS: Array[String] = ["novice", "average", "good"]
const DT: float = 1.0 / 30.0
const MAX_TIME: float = 150.0
## react: seconds the angler sees the fight late. misread: chance to answer a
## move wrong. aim: where in the band it holds the needle (0 low, 1 high).
## slop: how far past that it drifts before acting. lean: how often it leans
## against a plain side run. ease: how often it lets go in a surge instead of
## freezing on the reel.
## drag: tends it to keep the pull just under the drag. taps: chance per tap at
## the net to hit the window.
const SKILL := {
	"novice": {"react": 0.40, "misread": 0.34, "aim": 0.85, "slop": 0.09, "lean": 0.35, "ease": 0.45, "drag": false, "tap": 0.72},
	"average": {"react": 0.28, "misread": 0.16, "aim": 0.65, "slop": 0.05, "lean": 0.70, "ease": 0.8, "drag": true, "tap": 0.85},
	"good": {"react": 0.18, "misread": 0.05, "aim": 0.50, "slop": 0.025, "lean": 0.95, "ease": 0.95, "drag": true, "tap": 0.95},
}


## The gear stats of a full set at `tier`, as the harbor hands them to a day.
static func gear_for(tier: int) -> Dictionary:
	return gear_set(tier, tier, tier)


static func gear_set(rod: int, reel: int, line: int) -> Dictionary:
	var g := SimGear.new()
	g.load_data()
	g.tiers = {"rod": rod, "reel": reel, "line": line}
	return g.stats()


## One whole fight, net included. {landed, end, time, handling}
static func play(sp: Dictionary, weight: float, skill: String, gear: Dictionary, rng: RandomNumberGenerator,
		fixed_drag: int = 0, assists: Dictionary = {}) -> Dictionary:
	var k: Dictionary = SKILL[skill]
	var f := FishFight.new()
	f.setup(sp, weight, rng.randf_range(9.0, 14.0), gear, assists)
	if fixed_drag > 0:
		f.drag_step = fixed_drag
	var lag := maxi(1, int(round(float(k["react"]) / DT)))
	var seen: Array[float] = []
	var want := ""
	var seen_move := ""
	var move_age := 0.0
	var wrong := false
	var lean_dir := FishFight.Dir.AWAY
	var leaning := false
	var surge_seen := 0.0
	var eases := true
	var drag_t := 0.0
	var reeling := false
	while f.time < MAX_TIME:
		if f.outcome == "ready":
			var taps := 1 if FishFight.landing_kind(weight) == "auto" else f.land_taps()
			var missed := false
			if FishFight.landing_kind(weight) != "auto":
				for i in taps:
					if rng.randf() > float(k["tap"]):
						missed = true
						break
			if not missed:
				return {"landed": true, "end": "landed", "time": f.time, "handling": f.handling()}
			f.extra_run()
		elif f.outcome != "":
			return {"landed": false, "end": f.outcome if f.outcome_reason.find("Spooled") < 0 else "spooled", "time": f.time, "handling": 0.0}
		# What the angler sees is `react` old.
		seen.append(f.tension)
		var t := seen[maxi(0, seen.size() - lag)]
		want = f.current_move()
		if want != seen_move:
			seen_move = want
			move_age = 0.0
			wrong = want != "" and rng.randf() < float(k["misread"])
		move_age += DT
		if f.direction != lean_dir:
			lean_dir = f.direction
			leaning = rng.randf() < float(k["lean"])
		surge_seen = surge_seen + DT if f.surging else 0.0
		if surge_seen > 0.0 and surge_seen <= DT:
			eases = rng.randf() < float(k["ease"])
		var goal := lerpf(f.safe_band.x, f.safe_band.y, float(k["aim"]))
		var slop := float(k["slop"])
		if t < goal - slop * 0.5:
			reeling = true
		elif t > goal + slop:
			reeling = false
		f.reeling = reeling
		f.rod = 0.0
		if f.is_side_run() and leaning:
			f.rod = 0.9 if f.direction == FishFight.Dir.LEFT else -0.9
		if surge_seen > 0.0 and not eases:
			f.reeling = true # froze with a hand on the reel
		elif surge_seen > float(k["react"]):
			f.reeling = false
		if want != "" and move_age >= float(k["react"]):
			match want:
				"jump":
					f.reeling = wrong
				"dive":
					f.reeling = not wrong and t < 0.93
				"run":
					f.rod = float(f.move_side if wrong else -f.move_side) * 0.9
				"shake":
					f.rod = 0.8 if wrong else 0.0
		if bool(k["drag"]) and fixed_drag == 0:
			drag_t -= DT
			if drag_t <= 0.0:
				# Back it off when the needle nears the snap, tighten it when the fish strips line.
				if t > 0.88:
					f.drag_step = maxi(2, f.drag_step - 1)
					drag_t = 2.0
				elif f.slipping > 0.05 and t < 0.72 and f.mouth_hold() > f.drag_hold():
					f.drag_step = mini(4, f.drag_step + 1)
					drag_t = 2.0
		f.step(DT, rng)
		f.events.clear()
	return {"landed": false, "end": "timeout", "time": f.time, "handling": 0.0}


## Many fights with one species. {landed: share, time: mean of the landed, ends: {}}
static func run_species(sp: Dictionary, skill: String, gear: Dictionary, trials: int, fixed_drag: int = 0, assists: Dictionary = {}) -> Dictionary:
	var landed := 0
	var time := 0.0
	var handling := 0.0
	var ends := {}
	for i in trials:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%s %d" % [sp["id"], i])
		var weight := float(sp["base_weight_kg"]) * pow(rng.randf_range(0.8, 1.2), 3.0)
		var r := play(sp, weight, skill, gear, rng, fixed_drag, assists)
		if bool(r["landed"]):
			landed += 1
			time += float(r["time"])
			handling += float(r["handling"])
		else:
			ends[r["end"]] = int(ends.get(r["end"], 0)) + 1
	return {"landed": float(landed) / maxf(float(trials), 1.0), "time": time / maxf(float(landed), 1.0),
		"handling": handling / maxf(float(landed), 1.0), "ends": ends}


## The same over every fish of a rarity the player can hook.
static func run_class(db: SpeciesDB, rarity: String, skill: String, gear: Dictionary, trials: int, fixed_drag: int = 0, assists: Dictionary = {}) -> Dictionary:
	var landed := 0.0
	var time := 0.0
	var n := 0
	for sp in class_species(db, rarity):
		var r := run_species(sp, skill, gear, trials, fixed_drag, assists)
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

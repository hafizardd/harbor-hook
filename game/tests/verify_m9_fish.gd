extends SceneTree
## Headless M9 fish-catalogue checks (#34 #35 #37): 40 species, 10 grounds,
## size/morph variants, catch-and-release, journal progress and rewards.
## Run with: godot --headless --path game -s res://tests/verify_m9_fish.gd

const REQUIRED: Array[String] = [
	"id", "name", "rarity", "depth_band", "seasons", "fight_pattern", "difficulty",
	"base_weight_kg", "base_price", "hand_only", "color", "belly_color", "fin_color",
	"pattern", "pattern_color", "sprite", "base_length_cm", "notice_radius",
	"preferred_retrieve", "lure_likes", "spook", "school_size", "swim_speed",
	"bird_bait", "grounds", "body", "time_of_day", "catchable", "release_only",
	"legendary", "flavor", "hint",
]
const BODIES: Array[String] = ["round", "slim", "flat", "eel", "tuna", "shark", "angler", "blob", "squid", "lobster"]
const PATTERNS: Array[String] = ["none", "stripes", "spots", "bands", "mottled", "speckles"]
const FIGHTS: Array[String] = ["steady", "darting", "heavy", "inker", "diver", "jumper"]
const RETRIEVES: Array[String] = ["steady", "twitch", "pause"]
const TIMES: Array[String] = ["any", "night", "dawn"]
const GROUND_IDS: Array[String] = [
	"harbor_shallows", "outer_shelf", "kelp_trench", "seal_rocks",
	"northern_banks", "the_deep", "saltbridge_waters", "kestrel_rock_waters",
	"cannery_deeps", "widows_drop",
]

var _failures: PackedStringArray = PackedStringArray()
var _db: SpeciesDB
var _lures: Array[Dictionary] = []


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_db = SpeciesDB.new()
	_lures = FishingLure.load_all()
	_check_catalogue()
	_check_grounds()
	_check_filter()
	_check_sizes_and_morphs()
	_check_catch_entries()
	_check_journal()
	_check_rewards()
	_check_save_round_trip()
	_check_all_catchable()
	_check_ponds()
	_finish()


func _check_catalogue() -> void:
	var all := _db.all_species()
	_assert(all.size() == 40, "40 species in species.json, got %d" % all.size())
	var legendary := 0
	var seen: Dictionary = {}
	for sp in all:
		var sp_id := str(sp.get("id", ""))
		_assert(not seen.has(sp_id), "species id %s is unique" % sp_id)
		seen[sp_id] = true
		if _db.is_legendary(sp):
			legendary += 1
		for key in REQUIRED:
			_assert(sp.has(key), "%s has field %s" % [sp_id, key])
		_assert(str(sp.get("sprite", "")) == "res://assets/fish/%s.png" % sp_id, "%s sprite path" % sp_id)
		_assert(BODIES.has(str(sp.get("body", ""))), "%s has a valid body (%s)" % [sp_id, str(sp.get("body", ""))])
		_assert(PATTERNS.has(str(sp.get("pattern", ""))), "%s has a valid pattern" % sp_id)
		_assert(FIGHTS.has(str(sp.get("fight_pattern", ""))), "%s has a valid fight pattern" % sp_id)
		_assert(RETRIEVES.has(str(sp.get("preferred_retrieve", ""))), "%s has a valid retrieve" % sp_id)
		_assert(TIMES.has(str(sp.get("time_of_day", ""))), "%s has a valid time of day" % sp_id)
		_assert(str(sp.get("flavor", "")) != "" and str(sp.get("hint", "")) != "", "%s has flavor and hint" % sp_id)
		_assert(not _hint_names_itself(sp), "%s hint hides the name" % sp_id)
		var ground_ids := _db.grounds_for(sp)
		_assert(not ground_ids.is_empty(), "%s is tagged to a ground" % sp_id)
		for gid in ground_ids:
			_assert(GROUND_IDS.has(str(gid)), "%s ground %s is valid" % [sp_id, str(gid)])
		var likes: Array = sp.get("lure_likes", [])
		_assert(not likes.is_empty(), "%s likes at least one lure" % sp_id)
		for lure_id in likes:
			# M10 retired bait_rig; the seven-lure roster aliases it to bait.
			var want := "bait" if str(lure_id) == "bait_rig" else str(lure_id)
			var known := false
			for lure in _lures:
				known = known or str(lure.get("id", "")) == want
			_assert(known, "%s lure_like %s exists as %s" % [sp_id, str(lure_id), want])
		_assert(float(sp.get("base_weight_kg", 0.0)) > 0.0, "%s has weight" % sp_id)
		_assert(float(sp.get("base_length_cm", 0.0)) > 0.0, "%s has length" % sp_id)
		_assert(int(sp.get("base_price", -1)) >= 0, "%s has a price" % sp_id)

	_assert(legendary == 6, "6 legendaries, got %d" % legendary)
	_assert(all.size() - legendary == 34, "34 roster fish")
	_assert(not seen.has("snapper") and not seen.has("jellyfish"), "snapper is replaced and jellyfish stays a hazard")
	_assert(str(_db.get_by_id("bream").get("name", "")) == "Black Bream", "bream is renamed Black Bream")
	_assert(str(_db.get_by_id("squid").get("time_of_day", "")) == "night", "squid is a night fish")
	_assert(str(_db.get_by_id("conger_eel").get("time_of_day", "")) == "night", "conger eel is a night fish")
	_assert(str(_db.get_by_id("silver_widow").get("time_of_day", "")) == "dawn", "the silver widow is a dawn legend")

	# The five carried-over ids keep their economy numbers.
	var kept := {
		"sardine": [0.45, 18.0, 8],
		"mackerel": [0.95, 32.0, 14],
		"bream": [1.35, 36.0, 22],
		"squid": [1.8, 40.0, 34],
		"cod": [3.4, 62.0, 46],
	}
	for sp_id: String in kept:
		var sp := _db.get_by_id(sp_id)
		var want: Array = kept[sp_id]
		_assert(is_equal_approx(float(sp.get("base_weight_kg", 0.0)), float(want[0])), "%s keeps its weight" % sp_id)
		_assert(is_equal_approx(float(sp.get("base_length_cm", 0.0)), float(want[1])), "%s keeps its length" % sp_id)
		_assert(int(sp.get("base_price", 0)) == int(want[2]), "%s keeps its price" % sp_id)

	# 32 ordinary rod fish + porbeagle (release-only) + locked lobster.
	var rod := 0
	for sp in all:
		if _db.is_legendary(sp) or not _db.is_catchable(sp):
			continue
		if bool(sp.get("release_only", false)):
			continue
		rod += 1
	_assert(rod == 32, "32 ordinary rod-catchable fish, got %d" % rod)
	_assert(bool(_db.get_by_id("porbeagle").get("release_only", false)), "porbeagle is catch-and-release only")
	_assert(not _db.is_catchable(_db.get_by_id("lobster")), "lobster is locked")
	for sp in all:
		if _db.is_legendary(sp):
			_assert(bool(sp.get("hand_only", false)), "%s is hand-only" % str(sp.get("id", "")))


func _check_grounds() -> void:
	var text := FileAccess.get_file_as_string("res://data/grounds.json")
	var parsed: Variant = JSON.parse_string(text)
	_assert(typeof(parsed) == TYPE_DICTIONARY, "grounds.json parses")
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var grounds: Array = parsed.get("grounds", [])
	_assert(grounds.size() == 10, "10 grounds, got %d" % grounds.size())
	var available: Array[String] = []
	var rewarded := 0
	for raw in grounds:
		var g: Dictionary = raw
		var gid := str(g.get("id", ""))
		_assert(GROUND_IDS.has(gid), "ground %s has the expected id" % gid)
		if bool(g.get("available", false)):
			available.append(gid)
		var journal: Dictionary = g.get("journal", {})
		_assert(str(journal.get("title", "")) != "", "%s has a journal title" % gid)
		var kh := int(journal.get("know_how", 0))
		var rep := float(journal.get("reputation", 0.0))
		_assert(kh >= 6 and kh <= 10, "%s reward know-how in 6-10 (%d)" % [gid, kh])
		_assert(rep >= 0.10 and rep <= 0.20, "%s reward reputation in 0.10-0.20 (%.2f)" % [gid, rep])
		var lure := str(journal.get("lure", ""))
		if lure != "":
			_assert(_has_lure(lure), "%s reward lure %s exists" % [gid, lure])
		rewarded += 1
	_assert(rewarded == 10, "every ground has a journal reward")
	_assert(available.size() == 3, "3 grounds are available now, got %d" % available.size())
	_assert(available.has("harbor_shallows") and available.has("outer_shelf") and available.has("kelp_trench"), "the three starter grounds are open")

	var sim := HarborSim.new(11)
	var tagged := 0
	for gid in GROUND_IDS:
		var progress := sim.journal_progress(gid)
		var total := int(progress["total"])
		_assert(total > 0, "%s has catchable species" % gid)
		tagged += total
	_assert(tagged == 44, "33 catchable roster fish, 11 of them on a branch's outer ground too (%d)" % tagged)
	_assert(sim.is_ground_unlocked("harbor_shallows") and not sim.is_ground_unlocked("seal_rocks"), "availability gates the unlock check")
	_assert(sim.fleet.available_grounds().size() == 3, "fleet lists only available grounds")
	_assert(not bool(sim.plan_trip("seal_rocks", "", "crew").get("ok", true)), "planning a locked ground is refused")
	var alias: Dictionary = sim.fleet.grounds_by_id.get("deep_trench", {})
	_assert(str(alias.get("id", "")) == "kelp_trench", "old deep_trench trips resolve to kelp_trench")


func _check_filter() -> void:
	var shallows := _db.catchable_species("harbor_shallows")
	_assert(shallows.size() == 5, "Harbor Shallows has 5 catchable species (%d)" % shallows.size())
	_assert(_ids(shallows).has("sea_trout"), "hand-only sea trout is in the shallows pool")
	_assert(not _ids(shallows).has("silver_widow"), "legendaries stay out of the shallows pool")

	var kestrel := _ids(_db.catchable_species("kestrel_rock_waters"))
	_assert(kestrel.has("porbeagle"), "catch-and-release porbeagle is in its ground pool")
	_assert(not kestrel.has("lobster"), "locked lobster is out of the pool")

	var seal := _ids(_db.filter("", "", true, "seal_rocks"))
	_assert(not seal.has("old_copperjaw"), "legendaries are filtered by default")
	var seal_legends := _ids(_db.filter("", "", true, "seal_rocks", true))
	_assert(seal_legends.has("old_copperjaw"), "include_legendary admits the legend")

	_assert(_db.filter("deep", "", true).size() == 6, "6 deep roster fish")
	_assert(_db.filter("deep", "", false).size() == 3, "3 deep hand-only fish")
	var spring_net := _db.filter("shallow", "spring", false)
	_assert(not spring_net.is_empty(), "old three-argument filter still works")
	for sp in spring_net:
		_assert(not bool(sp.get("hand_only", false)) and _db.is_catchable(sp), "filter honours hand-only and catchable")
	_assert(_db.filter("", "", true, "", false, "night").size() > 0 and _ids(_db.filter("", "", true, "", false, "night")).has("squid"), "night filter keeps a night fish")
	_assert(not _ids(_db.filter("", "", true, "", false, "dawn")).has("squid"), "dawn filter drops a night fish")

	_assert(_db.is_catchable(_db.get_by_id("cod")) and not _db.is_catchable(_db.get_by_id("lobster")), "is_catchable follows the data")
	_assert(_db.is_legendary(_db.get_by_id("harbor_king")) and not _db.is_legendary(_db.get_by_id("cod")), "is_legendary follows the data")
	_assert(SpeciesDB.rarity_of(_db.get_by_id("harbor_king")) == "legendary", "rarity_of returns legendary")
	_assert(_db.grounds_for(_db.get_by_id("cod")).has("seal_rocks"), "grounds_for cod")


func _check_sizes_and_morphs() -> void:
	var cod := _db.get_by_id("cod")
	var base_w := float(cod["base_weight_kg"])
	for length: float in [40.0, 62.0, 90.0]:
		var weight := CatchResult.weight_for_length(cod, length)
		var back := CatchResult.length_for_weight(cod, weight)
		_assert(absf(back - length) < 0.2, "length %.1f -> %.2f kg -> %.1f cm" % [length, weight, back])
	_assert(CatchResult.weight_for_length(cod, 62.0) < CatchResult.weight_for_length(cod, 70.0), "longer means heavier")
	_assert(CatchResult.length_for_weight(cod, base_w) > 61.0 and CatchResult.length_for_weight(cod, base_w) < 63.0, "base weight gives the base length")

	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var rare := 0
	var morphs: Dictionary = {}
	var rolls := 200000
	for _i in range(rolls):
		var morph := CatchResult.roll_morph(rng)
		if morph != "normal":
			rare += 1
			morphs[morph] = int(morphs.get(morph, 0)) + 1
	var rate := float(rare) / float(rolls)
	_assert(rate >= 0.0045 and rate <= 0.0090, "morph rate ~1/150 (%.4f)" % rate)
	_assert(morphs.size() == 4, "all four morphs appear (%d)" % morphs.size())
	for key in CatchResult.MORPH_MULT:
		var mult := float(CatchResult.MORPH_MULT[key])
		_assert(mult >= 2.0 and mult <= 3.0, "%s morph multiplier in 2-3x (%.2f)" % [str(key), mult])
	_assert(CatchResult.roll_morph(null) == "normal", "no rng, no morph")

	var length_rng := RandomNumberGenerator.new()
	length_rng.seed = 99
	var base_len := float(cod["base_length_cm"])
	for _i in range(500):
		var length := CatchResult.roll_length(cod, length_rng)
		_assert(length >= base_len * 0.71 and length <= base_len * 1.29, "rolled length stays in the variant range (%.1f)" % length)


func _check_catch_entries() -> void:
	var sp := _db.get_by_id("cod")
	var res := CatchResult.new()
	var entry := res.add_hand_catch(sp, {
		"weight_kg": 5.0, "length_cm": 78.0, "handling": 0.9,
		"lure_id": "jig", "morph": "golden", "is_first": true,
	})
	_assert(is_equal_approx(float(entry["length_cm"]), 78.0), "hand entry keeps its length")
	_assert(str(entry["morph"]) == "golden", "hand entry keeps its morph")
	_assert(int(entry["base_price"]) == int(round(float(sp["base_price"]) * 3.0)), "golden prices at 3x")
	_assert(not bool(entry["released"]), "an ordinary fish is not released")
	_assert(str(entry["rarity"]) == "rare" and bool(entry["hand_caught"]), "hand entry carries rarity")
	_assert(int(entry["xp"]) > 10, "first catch pays owner xp")

	var derived := res.add_hand_catch(sp, {"weight_kg": 4.0, "handling": 0.5})
	_assert(float(derived["length_cm"]) > 60.0, "length follows weight when only weight is given")

	var por := res.add_hand_catch(_db.get_by_id("porbeagle"), {"weight_kg": 30.0, "handling": 0.9})
	_assert(bool(por["released"]), "a release-only catch is marked released")
	_assert(str(res.summary_text()).contains("released"), "summary mentions the release")

	var legend := res.add_hand_catch(_db.get_by_id("old_copperjaw"), {"weight_kg": 28.0, "handling": 0.9})
	_assert(bool(legend["is_legendary"]) and str(legend["rarity"]) == "legendary", "legend entry is legendary")

	var auto_res := CatchResult.new()
	var auto_entry := auto_res.add_catch(sp, 0.9, false, RandomNumberGenerator.new())
	_assert(not bool(auto_entry["hand_caught"]) and float(auto_entry["weight_kg"]) > 0.0, "auto catch has a rolled size")
	_assert(str(auto_entry["morph"]) != "", "auto catch records a morph")


func _check_journal() -> void:
	var sim := HarborSim.new(901)
	var kh_before := sim.know_how
	var xp_before := sim.company.owner_xp
	var res := CatchResult.new()
	res.add_hand_catch(_db.get_by_id("porbeagle"), {"weight_kg": 30.0, "length_cm": 130.0, "handling": 0.9, "lure_id": "spoon"})
	var crates := sim.ingest_catch_result(res)
	_assert(crates.is_empty(), "a released porbeagle makes no crate")
	var page := sim.journal_entry("porbeagle")
	_assert(int(page["caught"]) == 1 and bool(page["first"]), "released catch still fills the journal page")
	_assert(int((page["morphs"] as Dictionary).get("normal", 0)) == 1, "journal counts the morph")
	_assert(str(page["best_lure"]) == "spoon" and int(page["best_lure_count"]) == 1, "journal records the best lure")
	_assert(is_equal_approx(sim.inventory.get_record_weight("porbeagle"), 30.0), "released catch sets the weight record")
	_assert(is_equal_approx(float((sim.inventory.species_records["porbeagle"] as Dictionary).get("length_cm", 0.0)), 130.0), "the record keeps the length")
	_assert(sim.know_how > kh_before and sim.company.owner_xp > xp_before, "released catch still pays know-how and xp")

	var legend_res := CatchResult.new()
	legend_res.add_hand_catch(_db.get_by_id("old_copperjaw"), {"weight_kg": 28.0, "handling": 0.9})
	_assert(sim.ingest_catch_result(legend_res).is_empty(), "a legendary catch makes no crate")
	_assert(int(sim.journal_entry("old_copperjaw")["caught"]) == 1, "a legendary catch fills the journal page")

	var mackerel := _db.get_by_id("mackerel")
	var res2 := CatchResult.new()
	res2.add_hand_catch(mackerel, {"weight_kg": 1.0, "handling": 0.9, "lure_id": "spoon", "morph": "normal"})
	res2.add_hand_catch(mackerel, {"weight_kg": 1.1, "handling": 0.9, "lure_id": "spoon", "morph": "golden"})
	res2.add_hand_catch(mackerel, {"weight_kg": 0.9, "handling": 0.9, "lure_id": "bait", "morph": "normal"})
	var mixed := sim.ingest_catch_result(res2)
	_assert(mixed.size() == 2, "morphs split crates (%d)" % mixed.size())
	var morph_crate: Dictionary = {}
	for crate in mixed:
		if str(crate.get("morph", "")) == "golden":
			morph_crate = crate
	_assert(not morph_crate.is_empty(), "a crate keeps its morph")
	_assert(int(morph_crate.get("base_price", 0)) == int(round(float(mackerel["base_price"]) * 3.0)), "a golden crate prices at 3x")
	var m_page := sim.journal_entry("mackerel")
	_assert(int(m_page["caught"]) == 3, "journal counts all catches")
	_assert(int((m_page["morphs"] as Dictionary).get("golden", 0)) == 1, "journal tallies golden")
	_assert(str(m_page["best_lure"]) == "spoon" and int(m_page["best_lure_count"]) == 2, "best lure by count")

	# Heavier hand fish replace the record; net fish and lighter ones do not.
	var lighter := CatchResult.new()
	lighter.add_hand_catch(mackerel, {"weight_kg": 0.8, "handling": 0.9})
	sim.ingest_catch_result(lighter)
	_assert(is_equal_approx(sim.inventory.get_record_weight("mackerel"), 1.1), "a lighter hand catch keeps the record")
	var net := CatchResult.new()
	net.add_catch(mackerel, 0.9, false)
	sim.ingest_catch_result(net)
	_assert(is_equal_approx(sim.inventory.get_record_weight("mackerel"), 1.1), "a net catch never sets the record")


func _check_rewards() -> void:
	var sim := HarborSim.new(902)
	var rewards: Array[Dictionary] = []
	sim.journal_reward_claimed.connect(func(r: Dictionary) -> void: rewards.append(r))

	var harbor_species: Array[String] = ["sardine", "herring", "flounder", "garfish", "sea_trout"]
	var base := sim.journal_progress("harbor_shallows")
	_assert(int(base["total"]) == 5 and int(base["discovered"]) == 0 and not bool(base["complete"]), "a fresh ground is incomplete")
	for i in range(harbor_species.size()):
		var sp := sim.species_db.get_by_id(harbor_species[i])
		var kh := sim.know_how
		var rep := sim.reputation
		var res := CatchResult.new()
		res.add_hand_catch(sp, {"weight_kg": float(sp["base_weight_kg"]), "handling": 0.8})
		sim.ingest_catch_result(res)
		var progress := sim.journal_progress("harbor_shallows")
		if i < harbor_species.size() - 1:
			_assert(not bool(progress["complete"]), "harbor journal still open after %d species" % (i + 1))
		else:
			_assert(bool(progress["complete"]) and bool(progress["claimed"]), "harbor journal completes and is claimed")
			_assert(sim.know_how >= kh + 6 + 1, "harbor reward pays know-how")
			_assert(sim.reputation >= rep + 0.10 - 0.001, "harbor reward pays reputation")
			_assert(sim.company.titles.has("Shallows Regular"), "harbor reward grants its title")
			_assert(sim.company.active_title == "Shallows Regular", "the first title becomes active")
	_assert(rewards.size() == 1 and str(rewards[0]["ground_id"]) == "harbor_shallows", "one reward signal for the shallows")
	_assert(str(rewards[0]["lure"]) == "", "the shallows reward is a title, not a lure")

	# A second catch on a completed ground pays nothing again.
	var again := CatchResult.new()
	again.add_catch(sim.species_db.get_by_id("sardine"), 0.9, true)
	sim.ingest_catch_result(again)
	_assert(rewards.size() == 1, "a completed ground's reward is granted once")

	var reef := HarborSim.new(903)
	var kelp_rewards: Array[Dictionary] = []
	reef.journal_reward_claimed.connect(func(r: Dictionary) -> void: kelp_rewards.append(r))
	for sp_id: String in ["bream", "wrasse", "squid", "cuttlefish"]:
		var sp := reef.species_db.get_by_id(sp_id)
		var res := CatchResult.new()
		res.add_hand_catch(sp, {"weight_kg": float(sp["base_weight_kg"]), "handling": 0.8})
		reef.ingest_catch_result(res)
	_assert(kelp_rewards.size() == 1, "kelp trench pays one reward")
	_assert(reef.company.unlocked_lures.has("squid_jig"), "kelp trench grants the squid jig")
	_assert(not reef.company.grant_lure("squid_jig"), "an earned lure cannot be granted twice")
	_assert(reef.company.titles.has("Trench Diver"), "kelp trench grants its title")

	var c := FishingController.new()
	root.add_child(c)
	c.set_process(false)
	c.start({"mode": "boat", "seed": 8, "ground": "kelp_trench", "unlocked_lures": ["squid_jig"]})
	var lure_ids: Array[String] = []
	for lure in c.available_lures():
		lure_ids.append(str(lure.get("id", "")))
	_assert(lure_ids.has("squid_jig"), "an unlocked lure is selectable")
	_assert(not lure_ids.has("deep_jig"), "unearned lures stay locked")
	c.free()


func _check_save_round_trip() -> void:
	var sim := HarborSim.new(904)
	for sp_id: String in ["bream", "wrasse", "squid", "cuttlefish"]:
		var sp := sim.species_db.get_by_id(sp_id)
		var res := CatchResult.new()
		res.add_hand_catch(sp, {"weight_kg": float(sp["base_weight_kg"]), "handling": 0.8, "lure_id": "squid_jig", "morph": "dusk"})
		sim.ingest_catch_result(res)
	var data := sim.to_dict()
	var loaded := HarborSim.new(905)
	_assert(loaded.from_dict(data), "M9 save data loads")
	var page := loaded.journal_entry("squid")
	_assert(int(page["caught"]) == 1 and int((page["morphs"] as Dictionary).get("dusk", 0)) == 1, "journal survives save/load")
	_assert(str(page["best_lure"]) == "squid_jig", "best lure survives save/load")
	_assert(bool(loaded.journal_progress("kelp_trench")["claimed"]), "claimed grounds survive save/load")
	_assert(loaded.company.unlocked_lures.has("squid_jig"), "lure unlocks survive save/load")
	_assert(loaded.company.titles.has("Trench Diver") and loaded.company.active_title == "Trench Diver", "titles survive save/load")

	# A v2 save from before M9 has no journal or unlocks: defaults must hold.
	var old := HarborSim.new(906)
	_assert(old.from_dict({"version": 2, "modules": {}}), "an empty old save still loads")
	var empty := old.journal_entry("cod")
	_assert(int(empty["caught"]) == 0 and not bool(empty["first"]) and str(empty["best_lure"]) == "", "journal defaults on read")
	_assert(old.company.unlocked_lures.is_empty() and old.company.titles.is_empty(), "unlocks default empty on old saves")


func _check_all_catchable() -> void:
	var sim := HarborSim.new(907)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var species := sim.species_db.catchable_species()
	_assert(species.size() == 33, "33 catchable roster fish (32 + porbeagle), got %d" % species.size())
	for sp in species:
		var sp_id := str(sp["id"])
		var res := CatchResult.new()
		res.add_catch(sp, 0.9, true, rng)
		var crates := sim.ingest_catch_result(res)
		_assert(int(sim.journal_entry(sp_id)["caught"]) >= 1, "%s can be caught and journalled" % sp_id)
		if bool(sp.get("release_only", false)):
			_assert(crates.is_empty(), "%s is never crated" % sp_id)
		else:
			_assert(not crates.is_empty(), "%s lands in a crate" % sp_id)
	_assert(sim.inventory.journal_claimed.size() == 10, "every ground's journal reward was paid (%d)" % sim.inventory.journal_claimed.size())
	_assert(sim.company.titles.size() == 10, "every ground grants a title")
	_assert(sim.company.unlocked_lures.has("squid_jig") and sim.company.unlocked_lures.has("popper") and sim.company.unlocked_lures.has("deep_jig"), "all three reward lures are unlocked")


func _check_ponds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 55
	var pond := FishPond.new()
	pond.setup(_db, {"bands": ["shallow"], "fish_count": 30, "max_depth": 2.0, "season": "spring", "ground": "harbor_shallows"}, rng)
	_assert(pond.agents.size() == 30, "a 30-agent ground pond spawns (%d)" % pond.agents.size())
	var allowed := _ids(_db.catchable_species("harbor_shallows"))
	for sp in _db.all_species():
		var vg: Variant = sp.get("visitor_grounds", [])
		if typeof(vg) == TYPE_ARRAY and (vg as Array).has("harbor_shallows"):
			allowed[str(sp["id"])] = true
	for agent in pond.agents:
		_assert(allowed.has(agent.id()), "harbor pond only spawns its own species (%s)" % agent.id())
		_assert(agent.length_cm > 0.0 and agent.morph != "", "spawned fish carry a size and morph")

	var deep := FishPond.new()
	deep.setup(_db, {"bands": ["deep"], "fish_count": 30, "max_depth": 6.0, "season": "summer", "ground": "the_deep"}, rng)
	_assert(deep.agents.size() == 30, "a 30-agent deep pond spawns")
	var deep_allowed := _ids(_db.catchable_species("the_deep"))
	for agent in deep.agents:
		_assert(deep_allowed.has(agent.id()), "deep pond only spawns its own species (%s)" % agent.id())
		_assert(not _db.is_legendary(agent.species), "no legend spawns in a normal pond (%s)" % agent.id())

	var reef := FishPond.new()
	reef.setup(_db, {"bands": ["mid"], "fish_count": 30, "max_depth": 4.0, "season": "summer", "ground": "kestrel_rock_waters"}, rng)
	var kestrel_allowed := _ids(_db.catchable_species("kestrel_rock_waters"))
	for agent in reef.agents:
		_assert(kestrel_allowed.has(agent.id()), "kestrel pond only spawns its own species (%s)" % agent.id())
		_assert(agent.id() != "lobster", "the locked lobster never spawns")


func _ids(list: Array[Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for sp in list:
		out[str(sp.get("id", ""))] = true
	return out


## True when a hint repeats a whole word of the species name ("patrolling" is
## not the ling, but "ling" inside it must not trip the check).
func _hint_names_itself(sp: Dictionary) -> bool:
	var words: Array[String] = []
	for raw in str(sp.get("hint", "")).to_lower().replace(",", " ").replace(".", " ").split(" ", false):
		words.append(str(raw).strip_edges())
	for raw in str(sp.get("name", "")).to_lower().split(" ", false):
		var word := str(raw).strip_edges()
		if word.length() >= 4 and words.has(word):
			return true
	return false


func _has_lure(lure_id: String) -> bool:
	for lure in _lures:
		if str(lure.get("id", "")) == lure_id:
			return true
	return false


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("M9 ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M9_FISH_OK: all checks passed")
		quit(0)
	else:
		printerr("M9_FISH_FAILED: %d failure(s)" % _failures.size())
		for f in _failures:
			printerr(" - " + f)
		quit(1)

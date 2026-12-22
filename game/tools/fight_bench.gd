extends SceneTree
## Simulated anglers against every rarity and gear tier (#168): landing rate,
## fight time and what ended the lost fights. Also hook odds in the Year-1 waters.
## Usage: godot --headless --path game -s res://tools/fight_bench.gd -- [trials] [fights|drag|odds ...]
##
## The anglers live in FishAngler, so verify_m20_fishing holds the same numbers.

const PATTERNS: Array[String] = ["steady", "darting", "heavy", "diver", "jumper", "inker"]

var _db: SpeciesDB
var _trials: int = 40


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_trials = int(args[0])
	var parts := args.slice(1) if args.size() > 1 else PackedStringArray(["fights", "drag", "odds"])
	_db = SpeciesDB.new()
	if parts.has("fights"):
		_fights()
	if parts.has("species"):
		_per_species()
	if parts.has("drag"):
		_drag()
	if parts.has("odds"):
		_odds()
	var app := root.get_node_or_null("App")
	if app != null:
		app.call("quit")
	else:
		quit()


## Runs `cells` on four worker threads: each is [rarity, tier, skill, drag].
func _run_cells(cells: Array[Array]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.resize(cells.size())
	var gears: Array[Dictionary] = []
	for tier in range(1, 5):
		gears.append(FishAngler.gear_for(tier))
	var id := WorkerThreadPool.add_group_task(func(i: int) -> void:
		var c := cells[i]
		out[i] = FishAngler.run_class(_db, str(c[0]), str(c[2]), gears[int(c[1]) - 1], _trials, int(c[3])), cells.size(), 4)
	WorkerThreadPool.wait_for_group_task_completion(id)
	return out


## rarity x tier x skill: share landed, mean seconds of the landed fights.
func _fights() -> void:
	print("LANDING RATE (mean seconds of landed fights), %d fights per species" % _trials)
	print("%-10s %-8s %14s %14s %14s %14s" % ["rarity", "angler", "T1", "T2", "T3", "T4"])
	var cells: Array[Array] = []
	for rarity: String in SpeciesDB.RARITY_ORDER:
		for skill: String in FishAngler.SKILLS:
			for tier in range(1, 5):
				cells.append([rarity, tier, skill, 0])
	var res := _run_cells(cells)
	for i in range(0, cells.size(), 4):
		var row := "%-10s %-8s" % [cells[i][0], cells[i][2]]
		for t in 4:
			row += " %6.0f%% (%3.0fs)" % [float(res[i + t]["landed"]) * 100.0, float(res[i + t]["time"])]
		print(row)


func _per_species() -> void:
	print("PER SPECIES on tier 1 / tier 3: novice, average, good")
	for sp in _db.all_species():
		var row := "%-14s %-10s %5.1fkg" % [sp["id"], SpeciesDB.rarity_of(sp), float(sp["base_weight_kg"])]
		for tier: int in [1, 3]:
			for skill: String in FishAngler.SKILLS:
				var r := FishAngler.run_species(sp, skill, FishAngler.gear_for(tier), _trials)
				row += " %4.0f%%" % (float(r["landed"]) * 100.0)
			row += "  |"
		var ends := FishAngler.run_species(sp, "good", FishAngler.gear_for(1), _trials)
		print(row, "  good T1 ", ends["ends"], " %.0fs" % float(ends["time"]))


## Fixed drag 1..5 per rarity on gear of about the right tier.
func _drag() -> void:
	print("FIXED DRAG, average angler: landed% / seconds")
	var cells: Array[Array] = []
	for pair: Array in [["common", 1], ["uncommon", 1], ["rare", 2], ["epic", 3], ["legendary", 4]]:
		for d in range(1, 6):
			cells.append([pair[0], pair[1], "average", d])
	var res := _run_cells(cells)
	for i in range(0, cells.size(), 5):
		var row := "%-10s T%d" % [cells[i][0], cells[i][1]]
		for d in 5:
			row += "  D%d %3.0f%% %3.0fs" % [d + 1, float(res[i + d]["landed"]) * 100.0, float(res[i + d]["time"])]
		print(row)


## Share of bites by rarity in the waters open in Year 1, per season and tier.
func _odds() -> void:
	print("HOOK ODDS, share of fish in the pond (uncommon / rare / epic)")
	for water: Array in [["harbor_shallows", ["shallow"]], ["outer_shelf", ["shallow", "mid"]]]:
		for season: String in ["spring", "summer", "autumn", "winter"]:
			var row := "%-16s %-7s" % [water[0], season]
			for tier in range(1, 5):
				var o := FishAngler.spawn_odds(_db, str(water[0]), water[1], season, FishAngler.gear_for(tier))
				row += "  T%d %4.1f/%4.1f/%4.1f" % [tier, float(o["uncommon"]) * 100.0, float(o["rare"]) * 100.0, float(o["epic"]) * 100.0]
			print(row)
	print("MATCHING LURE BONUS (outer_shelf spring, no lure vs jig vs shad):")
	for lid: String in ["", "jig", "shad"]:
		var row := "  lure=%-6s" % (lid if lid != "" else "(none)")
		for tier in range(1, 5):
			var o := FishAngler.spawn_odds(_db, "outer_shelf", ["shallow", "mid"], "spring", FishAngler.gear_for(tier), {"id": lid})
			row += "  T%d %4.1f/%4.1f/%4.1f" % [tier, float(o["uncommon"]) * 100.0, float(o["rare"]) * 100.0, float(o["epic"]) * 100.0]
		print(row)

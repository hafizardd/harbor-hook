extends SceneTree
## Dev-only: three auto-players run the whole story by the real rules (#104): no
## opened locks, no free money. Prints when each chapter ends and writes one CSV
## row a day (money, stock, XP, reputation, quests, sea health).
## Run: godot --headless --path game -s res://tools/balance_run.gd -- [out_dir] [strategy|all] [seed] [days] [calm|salty|stormy]
##
## angler:  fishes by hand every day, one or two boats, buys rods first
## captain: fishes by hand every third day, buys boats and crew first
## casual:  fishes every other day, catches less, sells to the first buyer that pays

const STYLES: Dictionary = {
	"angler": {"every": 1, "fish": 6, "skill": 0.75, "boats": 2, "reserve": 150.0},
	"captain": {"every": 3, "fish": 5, "skill": 0.6, "boats": 4, "reserve": 300.0},
	"casual": {"every": 2, "fish": 4, "skill": 0.5, "boats": 1, "reserve": 200.0},
}
const MINUTES_PER_DAY := 5.0

var _sim: HarborSim
var _level := SimDifficulty.CALM
var _style: Dictionary
var _queue: Array[String] = []
var _rng := RandomNumberGenerator.new()
var _income: Dictionary = {}
var _rep: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://balance"
	var which := args[1] if args.size() > 1 else "all"
	var seed_val := int(args[2]) if args.size() > 2 else 2026
	var days := int(args[3]) if args.size() > 3 else 600
	_level = args[4] if args.size() > 4 else SimDifficulty.CALM
	DirAccess.make_dir_recursive_absolute(out)
	for style: String in STYLES:
		if which == "all" or which == style:
			_play(style, seed_val, days, out)
	print("BALANCE_RUN_OK")
	root.get_node("App").call("quit", 0)


func _play(style: String, seed_val: int, days: int, out: String) -> void:
	_style = STYLES[style]
	_rng.seed = seed_val
	_queue.clear()
	_income.clear()
	_rep.clear()
	_sim = HarborSim.new(seed_val)
	_sim.difficulty.begin(_level)
	_sim.autosave_enabled = false
	_sim.dialogue_requested.connect(func(id: String) -> void: _queue.append(id))
	_sim.cutscene_requested.connect(func(id: String) -> void: _queue.append(str(_sim.story.get_cutscene(id).get("dialogue_id", ""))))
	_sim.buyout_offer_requested.connect(func(_a: float) -> void: _sim.story.refuse_buyout())
	_sim.festival_ready.connect(func(_r: Array[Dictionary]) -> void: _festival())
	_sim.quest_completed.connect(func(q: Dictionary, rewards: Dictionary) -> void:
		var kind := str(q.get("type", ""))
		_rep[kind] = snappedf(float(_rep.get(kind, 0.0)) + float(rewards.get("reputation", 0.0)), 0.01)
	)
	_sim.story.begin_new_game(false)
	var csv := FileAccess.open(out.path_join("%s_%s_%d.csv" % [style, _level, seed_val]), FileAccess.WRITE)
	csv.store_line("day,year,season,money,reputation,know_how,angler_level,species,crates,boats,crew,tier,projects,quests_done,story,sea_health")
	print("=== %s, seed %d, %s" % [style, seed_val, _level])
	var done: Dictionary = {}
	var low := 1e9
	for day in days:
		_read_dialogues()
		_one_day(day)
		_read_dialogues()
		var before := _sim.money
		_sim.tick_day()
		_count("days", _sim.money - before)
		low = minf(low, _sim.money)
		for q in _sim.quests.get_quests_by_type("story", "completed"):
			var id := str(q["id"])
			if not done.has(id):
				done[id] = true
				if id in ["ch1_03_festival_place", "ch2_04_the_offer"]:
					print("  reputation by quest kind so far: %s" % [_rep])
				print("  day %3d (%4.1f h) %-26s money $%-7.0f rep %.2f  tier %d  level %d  boats %d" % [
					_sim.calendar.total_days, _hours(), id, _sim.money, _sim.company.reputation, _sim.get_harbor_tier(), _sim.angler.level(), _sim.home.fleet.boats.size()])
		csv.store_line(",".join(PackedStringArray([str(_sim.calendar.total_days), str(_sim.calendar.year), _sim.get_season(), "%.0f" % _sim.money,
			"%.2f" % _sim.company.reputation, str(_sim.company.know_how), str(_sim.angler.level()), str(_sim.inventory.discovered_species.size()),
			str(_sim.cold_store.size()), str(_sim.home.fleet.boats.size()), str(_sim.crew.hired_staff.size()), str(_sim.get_harbor_tier()),
			str(_sim.town.open_count()), str(_sim.quests.get_quests_by_type("", "completed").size()), str(done.size()), "%.0f" % _sim.ecology.get_sea_health()])))
		if _sim.story.ending_reached != "":
			print("  day %3d (%4.1f h) ENDING %s" % [_sim.calendar.total_days, _hours(), _sim.story.ending_reached])
			break
	csv.close()
	var waiting: Array[String] = []
	for q in _sim.quests.get_quests_by_type("story", "active"):
		waiting.append(str(q["id"]))
	print("  end: money $%.0f (lowest $%.0f)  rep %.2f  tier %d  level %d  species %d  projects %d  sea %.0f%%  waiting for %s" % [_sim.money, low,
		_sim.company.reputation, _sim.get_harbor_tier(), _sim.angler.level(), _sim.inventory.discovered_species.size(), _sim.town.open_count(), _sim.ecology.get_sea_health(), waiting])
	print("  money by source: %s" % [_income])


func _hours() -> float:
	return float(_sim.calendar.total_days) * MINUTES_PER_DAY / 60.0


func _count(what: String, amount: float) -> void:
	_income[what] = roundi(float(_income.get(what, 0.0)) + amount)


## Plays the lines of a scene and always takes the first answer.
func _read_dialogues() -> void:
	while not _queue.is_empty():
		var id: String = _queue.pop_front()
		var lines: Array = _sim.story.get_dialogue(id).get("lines", [])
		var i := 0
		while i < lines.size():
			var line: Dictionary = lines[i]
			_sim.story.apply_effects(line.get("effects", []) as Array)
			var choices: Array = line.get("choices", [])
			if not choices.is_empty():
				var choice: Dictionary = choices[0]
				_sim.story.apply_effects(choice.get("effects", []) as Array)
				if bool(choice.get("end", false)):
					break
				i = int(choice.get("next_line", i + 1))
			elif bool(line.get("end", false)):
				break
			else:
				i += 1
		_sim.story.mark_dialogue_seen(id)


func _one_day(day: int) -> void:
	if not _sim.events.pending_event.is_empty():
		_sim.resolve_event(0)
	if _sim.needs_owner_sea_day():
		_sim.auto_owner_sea_day()
	_take_side_quests()
	_talk()
	if day % int(_style["every"]) == 0:
		_fish_by_hand()
	_pots()
	_cook()
	var before := _sim.money
	_sell()
	_count("sales", _sim.money - before)
	before = _sim.money
	_spend()
	_count("spent", _sim.money - before)
	_sail()


func _story_objectives() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for q in _sim.quests.get_quests_by_type("story", "active"):
		for obj: Dictionary in q.get("objectives", []):
			if not bool(obj.get("done", false)):
				out.append(obj)
	return out


func _wants(what: String) -> bool:
	return _story_objectives().any(func(obj: Dictionary) -> bool: return bool(obj.get(what, false)) or str(obj.get("kind", "")) == what)


func _talk() -> void:
	for obj in _story_objectives():
		match str(obj.get("kind", "")):
			"talk", "answer":
				_sim.talk.talk_to(str(obj["npc_id"]))
				_read_dialogues()
			"find":
				_sim.quests.on_find(SimQuests.find_id(str(obj["quest_id"]), str(obj["id"])))


func _take_side_quests() -> void:
	for q in _sim.quests.get_side_quests("available"):
		if _sim.quests.get_side_quests("active").size() < 4:
			_sim.quests.accept_side_quest(str(q["id"]))


func _session(ground: String, count: int, where: String) -> CatchResult:
	var pool := _sim.species_db.filter("", _sim.get_season(), true, ground)
	var res := CatchResult.new()
	res.location = where
	res.season = _sim.get_season()
	if pool.is_empty():
		return res
	var skill := float(_style["skill"]) * _sim.difficulty.factor("green_band")
	var night := _sim.town.night_fishing_unlocked() and _wants("night_only")
	for i in count:
		var total := 0.0
		for sp in pool:
			total += float(FishPond.RARITY_SPAWN_WEIGHT.get(SpeciesDB.rarity_of(sp), 1.0))
		var roll := _rng.randf() * total
		var pick: Dictionary = pool.back()
		for sp in pool:
			roll -= float(FishPond.RARITY_SPAWN_WEIGHT.get(SpeciesDB.rarity_of(sp), 1.0))
			if roll <= 0.0:
				pick = sp
				break
		res.add_hand_catch(pick, {
			"weight_kg": float(pick.get("base_weight_kg", 1.0)) * _rng.randf_range(0.7, 1.25),
			"handling": clampf(skill + _rng.randf_range(-0.3, 0.25), 0.05, 1.0),
			"night": night, "lure_id": "spoon", "ice_box_tier": int(_sim.fleet.part_stats()["ice_box_tier"]),
		})
	res.lure_uses = {"spoon": count}
	return res


func _fish_by_hand() -> void:
	# From the second week on, half of the days go to the boat's waters.
	var boat := _sim.calendar.total_days > 7 and _rng.randf() < 0.5 and _sim.home.fleet.is_ground_unlocked("outer_shelf") and not _wants("keep_stock")
	# Better rods land a little more.
	var count := int(_style["fish"]) + (_sim.gear.tier("rod") - 1) / 2
	var res := _session("outer_shelf" if boat else "harbor_shallows", count, "boat" if boat else "pier")
	if _rng.randf() < 0.25:
		res.lures_lost = 1
		res.lost_lure_ids = ["spoon"]
	_sim.ingest_catch_result(res)
	_sim.tackle.apply_session(res)
	if int(_sim.tackle.stock.get("spoon", 0)) < 2:
		_sim.tackle.buy_lure("spoon")


func _festival() -> void:
	_sim.submit_festival_result(_session("harbor_shallows", int(_style["fish"]), "pier"))


func _pots() -> void:
	if not _sim.unlocks.is_open("gear:pots"):
		return
	for string in _sim.pots.strings.duplicate():
		if _sim.pots.is_ready(string):
			_sim.pots.haul(int(string["id"]))
	if _sim.pots.owned < 4 and _sim.money > float(_style["reserve"]) + 100.0:
		_sim.pots.buy()
	if _sim.tackle.bait_total() < 4:
		for crate in _sim.cold_store.duplicate():
			if str(crate["grade"]) == "D":
				_sim.tackle.craft_cut_bait(int(crate["id"]))
	for g in _sim.pots.pot_grounds():
		var n := mini(_sim.pots.pots_free(), _sim.tackle.bait_total())
		if n > 0 and _sim.pots.set_reason(str(g["id"]), mini(n, 4)) == "":
			_sim.pots.set_pots(str(g["id"]), mini(n, 4))


func _cook() -> void:
	if _sim.kitchen.closed_reason() != "":
		return
	for r in _sim.kitchen.known_recipes():
		var id := str(r["id"])
		if _sim.kitchen.pots_free() < 1:
			return
		var crates := _sim.kitchen.suggest_crates(id)
		if not crates.is_empty() and _sim.kitchen.start_reason(id, crates, "hand") == "":
			var res := _sim.kitchen.start_dish(id, crates)
			if bool(res.get("ok", false)) and res.has("dish"):
				_sim.kitchen.finish_dish(int((res["dish"] as Dictionary)["id"]), float(_style["skill"]))


func _sell() -> void:
	var wanted := ""
	for obj in _story_objectives():
		if str(obj.get("kind", "")) == "deliver" and str(obj.get("buyer_id", "")) != "":
			wanted = str(obj["buyer_id"])
	for smoked: bool in [false, true]:
		var stock: Array = (_sim.inventory.smoked_stock if smoked else _sim.cold_store).duplicate()
		for item: Dictionary in stock:
			var id := int(item["id"])
			if not smoked and _sim.layout.smoker_unlocked and str(item["grade"]) in ["C", "D"] and _sim.inventory.processing_batches.size() < 2 \
					and bool(_sim.start_smoking(id).get("ok", false)):
				continue
			var best := ""
			var best_net := 0.0
			for b in _sim.buyers:
				var q := _sim.quote_sale(id, str(b["id"]), smoked)
				if not bool(q.get("ok", false)):
					continue
				var net := float(q["net"]) + (1000.0 if str(b["id"]) == wanted else 0.0)
				if net > best_net:
					best_net = net
					best = str(b["id"])
				if _style == STYLES["casual"] and best != "" and str(b["id"]) != "auction" and wanted == "":
					break
			if best != "":
				_sim.sell_item(id, best, smoked)


## Story needs first, then the things this player likes.
func _spend() -> void:
	var keep := float(_style["reserve"])
	for obj in _story_objectives():
		match str(obj.get("kind", "")):
			"hire":
				_hire("")
			"build":
				_sim.unlock_smoker()
			"upgrade":
				_sim.upgrade_cold_store()
			"restore_project":
				if float((_sim.town.projects_by_id[str(obj["project_id"])] as Dictionary)["cost"]) <= _sim.money - 50.0:
					_sim.town.restore_project(str(obj["project_id"]))
				keep = maxf(keep, float((_sim.town.projects_by_id[str(obj["project_id"])] as Dictionary)["cost"]) + 100.0)
			"reach_tier":
				if not _sim.is_constructing():
					_sim.start_tier_upgrade()
				keep = maxf(keep, 3100.0)
	if _sim.calendar.total_days < 6:
		return
	_crew(keep)
	var boats_first := int(_style["boats"]) > 2
	if boats_first:
		_boats(keep)
	for slot: String in ["rod", "line", "reel"]:
		if _sim.money > keep + float(_sim.gear.cost(slot)):
			_sim.gear.buy(slot)
	for slot: String in ["engine", "hull", "winch", "icebox", "sonar", "lights"]:
		var tier := _sim.home.fleet.part_tier(slot)
		if tier < _sim.home.fleet.max_part_tier(slot) and _sim.money > keep + float(_sim.home.fleet.part_entry(slot, tier + 1).get("cost", 0)):
			_sim.home.fleet.install_part(slot)
	if not boats_first:
		_boats(keep)
	for p in _sim.angler.perk_catalog():
		_sim.angler.buy_perk(str(p["id"]))
	if not _sim.is_constructing() and _sim.money > keep + float(_sim.get_next_tier_info().get("cost", 1e9)):
		_sim.start_tier_upgrade()
	for b: Array in [["e", "crew_mess"], ["f", "boat_shed"], ["g", "aquarium"], ["h", "training_shed"]]:
		if _sim.money > keep + 400.0:
			_sim.build_on_plot(b[0], b[1])
	for p in _sim.town.get_projects():
		if not _sim.town.is_open(str(p["id"])) and float(p["cost"]) > 0.0 and _sim.money > keep + 600.0 + float(p["cost"]):
			_sim.town.restore_project(str(p["id"]))
			break


func _hire(role: String) -> void:
	var best := ""
	var cost := 1e9
	for c in _sim.get_available_staff():
		if (role == "" or str(c.get("role", "")) == role) and float(c.get("hire_cost", 50)) < cost:
			best = str(c["id"])
			cost = float(c.get("hire_cost", 50))
	if best != "" and _sim.money >= cost:
		_sim.hire_staff(best)


func _crew(keep: float) -> void:
	var have := {"skipper": 0, "deckhand": 0}
	for m in _sim.home.crew.hired_staff:
		have[str(m["role"])] = int(have.get(str(m["role"]), 0)) + 1
		for level in _sim.home.crew.get_pending_perks_for(str(m["id"])):
			_sim.home.crew.choose_perk(str(m["id"]), level, str(_sim.home.crew.get_perk_choices(str(m["id"]), level)[0]["id"]))
	var boats := _sim.home.fleet.boats.size()
	if int(have["skipper"]) < boats and _sim.money > keep:
		_hire("skipper")
	var hands := 0
	for b: Dictionary in _sim.home.fleet.boats:
		hands += maxi(1, _sim.home.fleet.get_min_deckhands(str(b["id"])))
	if int(have["deckhand"]) < hands and _sim.money > keep + 100.0:
		_hire("deckhand")


func _boats(keep: float) -> void:
	var fleet := _sim.home.fleet
	for b: Dictionary in fleet.boats:
		if float(b.get("condition", 100.0)) < 50.0 and _sim.money > 80.0:
			fleet.repair_boat(str(b["id"]))
	if fleet.boats.size() >= mini(int(_style["boats"]), fleet.get_max_berths()):
		return
	for hull: String in ["trawler", "longliner", "cutter"]:
		if _sim.unlocks.is_open("hull:" + hull) and _sim.money > keep + float(fleet.get_hull_info(hull)["price"]):
			fleet.buy_boat(hull)
			return


func _sail() -> void:
	var fleet := _sim.home.fleet
	for b: Dictionary in fleet.boats:
		var id := str(b["id"])
		if fleet.is_boat_at_sea(id):
			continue
		var grounds: Array[String] = []
		for g in fleet.available_grounds():
			if fleet.is_ground_unlocked(str(g["id"])):
				grounds.append(str(g["id"]))
		if _wants("keep_stock"):
			grounds.erase("outer_shelf")
		if _wants("unique_grounds") or _sim.calendar.total_days % 4 == 0:
			grounds = [grounds[_rng.randi() % grounds.size()]]
		else:
			grounds.sort_custom(func(x: String, y: String) -> bool: return _sim.ecology.get_ground_stock_avg(x) > _sim.ecology.get_ground_stock_avg(y))
		for g in grounds:
			# Tired waters rest, as the harbor keeps telling a real skipper.
			if _sim.ecology.get_ground_stock_avg(g) < 55.0 and not _wants("unique_grounds"):
				continue
			if bool(_sim.plan_trip(g, "", "crew", {}, [], id).get("ok", false)):
				break

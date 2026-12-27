extends SceneTree
## Headless M11 sim checks: coast plots, harbor tiers and construction,
## building catalog, town restoration state and save compatibility.
## Run: godot --headless --path game -s res://tests/verify_m11_sim.gd

const TEST_SAVE_PATH := "user://test_m11_save.json"

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_check_catalog()
	_check_tier_flow()
	_check_build_on_plot()
	_check_town()
	_check_save()
	_check_debug_tier()
	_finish()


func _check_catalog() -> void:
	var sim := HarborSim.new(1101)
	sim.unlocks.open_all()
	var plots := sim.get_plots()
	_assert(plots.size() == 8, "expected 8 plots, got %d" % plots.size())

	var plot_ids: Array[String] = ["a", "b", "c", "d", "e", "f", "g", "h"]
	var plot_names: Dictionary = {
		"a": "Office Plot",
		"b": "Net Loft Plot",
		"c": "Cold Store Plot",
		"d": "Smokehouse Plot",
		"e": "West Quay Plot",
		"f": "East Quay Plot",
		"g": "Market Plot",
		"h": "Harbor End Plot",
	}
	var plot_positions: Dictionary = {
		"a": [-1.4, 0.9, -0.7],
		"b": [-4.2, 0.95, 2.4],
		"c": [3.25, 0.9, 0.45],
		"d": [3.3, 0.96, -2.75],
		"e": [-5.8, 1.15, -6.4],
		"f": [2.8, 1.15, -6.4],
		"g": [-9.8, 1.15, -6.4],
		"h": [6.8, 1.15, -7.05],
	}
	var plot_footprints: Dictionary = {
		"a": [5.2, 4.4],
		"b": [2.4, 2.8],
		"c": [3.2, 3.1],
		"d": [3.0, 2.4],
		"e": [3.4, 3.2],
		"f": [3.4, 3.2],
		"g": [3.4, 3.2],
		"h": [3.4, 3.2],
	}
	var plot_tiers: Dictionary = {"a": 1, "b": 1, "c": 1, "d": 1, "e": 2, "f": 2, "g": 3, "h": 4}
	var plot_starters: Dictionary = {"a": "office", "b": "net_loft", "c": "cold_store", "d": "smoker", "e": "", "f": "", "g": "", "h": ""}

	for i in range(plot_ids.size()):
		var pid := plot_ids[i]
		if i >= plots.size():
			break
		var p: Dictionary = plots[i]
		_assert(str(p.get("id", "")) == pid, "plot %d id should be %s" % [i, pid])
		_assert(str(p.get("label", "")) == pid.to_upper(), "plot %s label should be uppercase" % pid)
		_assert(str(p.get("name", "")) == str(plot_names[pid]), "plot %s name" % pid)
		var pos: Array = plot_positions[pid]
		var got_pos: Array = p.get("position", []) as Array
		_assert(got_pos.size() == 3, "plot %s has 3 position components" % pid)
		if got_pos.size() == 3:
			_assert(is_equal_approx(float(got_pos[0]), float(pos[0])) and is_equal_approx(float(got_pos[1]), float(pos[1])) and is_equal_approx(float(got_pos[2]), float(pos[2])), "plot %s position matches existing layout (%s)" % [pid, str(got_pos)])
		var fp: Array = plot_footprints[pid]
		var got_fp: Array = p.get("footprint", []) as Array
		_assert(got_fp.size() == 2 and is_equal_approx(float(got_fp[0]), float(fp[0])) and is_equal_approx(float(got_fp[1]), float(fp[1])), "plot %s footprint" % pid)
		_assert(int(p.get("rotation", -1)) == 0, "plot %s rotation is 0" % pid)
		_assert(int(p.get("unlock_tier", 0)) == int(plot_tiers[pid]), "plot %s unlock tier" % pid)
		_assert(str(p.get("starter_building", "?")) == str(plot_starters[pid]), "plot %s starter building" % pid)

	# The four coast plots sit inside the flat quay zone and never overlap each other.
	var new_ids: Array[String] = ["e", "f", "g", "h"]
	var new_rects: Array[Rect2] = []
	for pid2: String in new_ids:
		var pos2: Array = plot_positions[pid2]
		var fp2: Array = plot_footprints[pid2]
		var center2 := Vector2(float(pos2[0]), float(pos2[2]))
		var size2 := Vector2(float(fp2[0]), float(fp2[1]))
		var rect2 := Rect2(center2 - size2 * 0.5, size2)
		_assert(rect2.position.x >= -12.45 and rect2.end.x <= 12.45 and rect2.position.y >= -9.7 and rect2.end.y <= -4.62,
			"new plot %s sits inside the flat quay zone" % pid2)
		new_rects.append(rect2)
	for i in range(new_rects.size()):
		for j in range(i + 1, new_rects.size()):
			var ra := new_rects[i]
			var rb := new_rects[j]
			var overlap_x := minf(ra.end.x, rb.end.x) - maxf(ra.position.x, rb.position.x)
			var overlap_z := minf(ra.end.y, rb.end.y) - maxf(ra.position.y, rb.position.y)
			_assert(not (overlap_x > 0.0 and overlap_z > 0.0), "new plots %s and %s do not overlap" % [new_ids[i], new_ids[j]])

	var buildings := sim.get_buildings()
	_assert(buildings.size() == 11, "expected 11 buildings, got %d" % buildings.size())
	var expected_buildings: Dictionary = {
		"office": {"cost": 0.0, "tier": 1, "room_kind": "office", "starter": true},
		"cold_store": {"cost": 0.0, "tier": 1, "room_kind": "cold", "starter": true},
		"smoker": {"cost": 140.0, "tier": 1, "room_kind": "smoker", "starter": true},
		"net_loft": {"cost": 0.0, "tier": 1, "room_kind": "net_loft", "starter": true},
		"bait_station": {"cost": 90.0, "tier": 2, "room_kind": "bait_station", "starter": false},
		"crew_mess": {"cost": 180.0, "tier": 2, "room_kind": "crew_mess", "starter": false},
		"training_shed": {"cost": 160.0, "tier": 2, "room_kind": "training_shed", "starter": false},
		"sales_counter": {"cost": 140.0, "tier": 2, "room_kind": "sales_counter", "starter": false},
		"boat_shed": {"cost": 150.0, "tier": 2, "room_kind": "boat_shed", "starter": false},
		"aquarium": {"cost": 380.0, "tier": 3, "room_kind": "aquarium", "starter": false},
		"cannery": {"cost": 450.0, "tier": 4, "room_kind": "cannery", "starter": false},
	}
	var seen_buildings: Array[String] = []
	for b: Dictionary in buildings:
		var bid := str(b.get("id", ""))
		seen_buildings.append(bid)
		_assert(expected_buildings.has(bid), "unexpected building id %s" % bid)
		if expected_buildings.has(bid):
			var exp: Dictionary = expected_buildings[bid]
			_assert(is_equal_approx(float(b.get("cost", -1.0)), float(exp["cost"])), "%s cost is %s" % [bid, str(exp["cost"])])
			_assert(int(b.get("unlock_tier", 0)) == int(exp["tier"]), "%s unlock tier is %d" % [bid, int(exp["tier"])])
			_assert(str(b.get("room_kind", "")) == str(exp["room_kind"]), "%s room_kind is %s" % [bid, str(exp["room_kind"])])
			_assert(bool(b.get("starter", false)) == bool(exp["starter"]), "%s starter flag" % bid)
			_assert(str(b.get("name", "")) != "" and str(b.get("description", "")) != "" and str(b.get("effect", "")) != "", "%s has name, description and effect" % bid)
			if not bool(exp["starter"]):
				_assert(str(b.get("room_kind", "")) == bid, "new building %s room_kind equals its id" % bid)
			if bid == "bait_station":
				_assert(str(b.get("effect", "")).contains("bait"), "Bait Station effect mentions bait")
			if bid == "aquarium":
				_assert(str(b.get("effect", "")).contains("ticket"), "Aquarium effect mentions ticket income")
			if bid == "sales_counter":
				_assert(str(b.get("effect", "")).contains("Walk-ins") and not str(b.get("effect", "")).contains("later"), "Sales Counter effect describes walk-in sales")
			if bid == "cannery":
				_assert(str(b.get("effect", "")).contains("Tins") and not str(b.get("effect", "")).contains("later"), "Cannery effect describes canned tins")
	_assert(seen_buildings.size() == expected_buildings.size(), "every catalog building is listed once")

	var tiers := sim.get_tiers()
	_assert(tiers.size() == 4, "expected 4 harbor tiers, got %d" % tiers.size())
	var expected_tiers: Array[Dictionary] = [
		{"tier": 1, "id": "pier_shack", "name": "Pier Shack", "cost": 0.0, "reputation": 0.0, "chapter": "", "days": 0, "berths": 1, "set_pieces": [], "unlocks_plots": []},
		{"tier": 2, "id": "dock", "name": "Dock", "cost": 3000.0, "reputation": 1.5, "chapter": "ch1", "days": 5, "berths": 2, "set_pieces": ["quay_wall", "berth_2", "crane"], "unlocks_plots": ["e", "f"]},
		{"tier": 3, "id": "harbor", "name": "Harbor", "cost": 12000.0, "reputation": 2.5, "chapter": "ch2", "days": 7, "berths": 3, "set_pieces": ["breakwater", "berth_3"], "unlocks_plots": ["g"]},
		{"tier": 4, "id": "port", "name": "Port", "cost": 35000.0, "reputation": 3.5, "chapter": "ch4", "days": 10, "berths": 4, "set_pieces": ["ferry_pier", "berth_4", "big_crane"], "unlocks_plots": ["h"]},
	]
	for i in range(expected_tiers.size()):
		if i >= tiers.size():
			break
		var got: Dictionary = tiers[i]
		var exp_t: Dictionary = expected_tiers[i]
		_assert(int(got.get("tier", 0)) == int(exp_t["tier"]) and str(got.get("id", "")) == str(exp_t["id"]) and str(got.get("name", "")) == str(exp_t["name"]), "tier %d identity" % (i + 1))
		_assert(is_equal_approx(float(got.get("cost", -1.0)), float(exp_t["cost"])), "tier %d cost" % (i + 1))
		_assert(is_equal_approx(float(got.get("reputation", -1.0)), float(exp_t["reputation"])), "tier %d reputation requirement" % (i + 1))
		_assert(str(got.get("chapter", "?")) == str(exp_t["chapter"]), "tier %d chapter requirement" % (i + 1))
		_assert(int(got.get("days", -1)) == int(exp_t["days"]) and int(got.get("berths", 0)) == int(exp_t["berths"]), "tier %d days and berths" % (i + 1))
		_assert(_same_strings(got.get("set_pieces", []) as Array, exp_t["set_pieces"] as Array), "tier %d set pieces" % (i + 1))
		_assert(_same_strings(got.get("unlocks_plots", []) as Array, exp_t["unlocks_plots"] as Array), "tier %d unlocked plots" % (i + 1))
		_assert(str(got.get("description", "")) != "" and str(got.get("bonus", "")) != "", "tier %d has description and bonus" % (i + 1))

	_assert(int(sim.get_tier_info(-1).get("tier", 0)) == 1 and str(sim.get_tier_info(-1).get("name", "")) == "Pier Shack", "get_tier_info() returns the current tier")
	_assert(str(sim.get_next_tier_info().get("name", "")) == "Dock", "get_next_tier_info returns Dock from tier 1")
	_assert(sim.get_tier_info(0).is_empty() and sim.get_tier_info(99).is_empty(), "unknown tier info is empty")


func _check_tier_flow() -> void:
	var sim := HarborSim.new(1110)
	sim.unlocks.open_all()
	_assert(sim.get_harbor_tier() == 1, "a fresh sim starts at tier 1")
	var reqs := sim.get_tier_requirements()
	_assert(reqs.size() == 3, "tier 2 has three requirements")
	var kinds: Array[String] = []
	for r: Dictionary in reqs:
		kinds.append(str(r.get("kind", "")))
	_assert(kinds == ["chapter", "money", "reputation"], "requirements are ordered chapter, money, reputation")

	var req_ch := _req(reqs, "chapter")
	var req_money := _req(reqs, "money")
	var req_rep := _req(reqs, "reputation")
	_assert(str(req_ch.get("label", "")) == "Chapter 1" and bool(req_ch.get("met", false)), "chapter requirement is met while chapters are absent (%s)" % str(req_ch))
	_assert(str(req_money.get("label", "")) == "$3,000" and is_equal_approx(float(req_money.get("required", 0.0)), 3000.0) and is_equal_approx(float(req_money.get("current", 0.0)), 220.0) and not bool(req_money.get("met", true)), "money requirement shows $3,000 vs $220")
	_assert(str(req_rep.get("label", "")) == "Reputation 1.5" and is_equal_approx(float(req_rep.get("required", 0.0)), 1.5) and is_equal_approx(float(req_rep.get("current", 0.0)), 0.6) and not bool(req_rep.get("met", true)), "reputation requirement shows 1.5 vs 0.6")
	var current_reqs := sim.get_tier_requirements(1)
	_assert(current_reqs.size() == 3, "current tier requirements are listed")
	for r: Dictionary in current_reqs:
		_assert(bool(r.get("met", false)), "current tier requirement %s is met" % str(r.get("kind", "")))

	var blocked := sim.can_upgrade_tier()
	_assert(not bool(blocked.get("ok", true)) and int(blocked.get("from_tier", 0)) == 1 and int(blocked.get("to_tier", 0)) == 2, "fresh sim cannot upgrade to Dock")
	var blocked_reasons: Array = blocked.get("reasons", []) as Array
	_assert(blocked_reasons.size() == 2, "fresh sim has two unmet requirements (%s)" % str(blocked_reasons))
	_assert(blocked_reasons.has("Need $3,000 for the Dock (have $220)."), "money refusal wording: %s" % str(blocked_reasons))
	_assert(blocked_reasons.has("Needs 1.5 reputation (have 0.6)."), "reputation refusal wording: %s" % str(blocked_reasons))
	_assert(str((blocked.get("info", {}) as Dictionary).get("name", "")) == "Dock", "can_upgrade_tier exposes target tier info")

	var started: Array[Dictionary] = []
	var completed: Array[Dictionary] = []
	var order: Array[String] = []
	sim.harbor_tier_started.connect(func(info: Dictionary) -> void: started.append(info))
	sim.harbor_tier_completed.connect(func(info: Dictionary) -> void: completed.append(info))
	sim.upgrades_changed.connect(func() -> void: order.append("upgrades"))
	sim.day_advanced.connect(func(_info: Dictionary) -> void: order.append("day"))
	sim.harbor_tier_started.connect(func(_info: Dictionary) -> void: order.append("started"))
	sim.harbor_tier_completed.connect(func(_info: Dictionary) -> void: order.append("completed"))

	var failed_start := sim.start_tier_upgrade()
	_assert(not bool(failed_start.get("ok", true)) and str(failed_start.get("reason", "")) != "", "start_tier_upgrade refuses when requirements are unmet")
	_assert(is_equal_approx(sim.company.money, 220.0) and not sim.is_constructing(), "refused upgrade changes nothing")
	_assert(started.is_empty() and completed.is_empty() and order.is_empty(), "refused upgrade emits nothing")

	sim.company.money = 3000.0
	sim.company.reputation = 1.5
	sim.story.chapter = ""
	var allowed := sim.can_upgrade_tier()
	_assert(bool(allowed.get("ok", false)) and (allowed.get("reasons", []) as Array).is_empty(), "tier 2 unlocks with $3000, 1.5 rep and no chapter (M11 compatibility)")

	order.clear()
	var res := sim.start_tier_upgrade()
	_assert(bool(res.get("ok", false)) and str(res.get("reason", "?")) == "" and int(res.get("tier", 0)) == 2, "start_tier_upgrade succeeds for Dock (%s)" % str(res))
	_assert(is_equal_approx(sim.company.money, 0.0), "Dock deducts exactly $3000")
	_assert(sim.get_harbor_tier() == 1 and sim.is_constructing(), "tier stays 1 while Dock is under construction")
	var cons := sim.get_construction()
	_assert(int(cons.get("to_tier", 0)) == 2 and int(cons.get("days_left", 0)) == 5 and int(cons.get("days_total", 0)) == 5, "Dock construction takes 5 days (%s)" % str(cons))
	_assert(started.size() == 1 and str(started[0].get("name", "")) == "Dock", "harbor_tier_started carries Dock info")
	_assert(order == ["started", "upgrades"], "start emits harbor_tier_started then upgrades_changed (%s)" % str(order))

	var during := sim.can_upgrade_tier()
	var during_reasons: Array = during.get("reasons", []) as Array
	_assert(not bool(during.get("ok", true)) and during_reasons.has("Construction is already underway."), "upgrade refused while construction is underway")
	_assert(during_reasons.size() == 1, "paid cost is not listed as an unmet requirement while building (%s)" % str(during_reasons))
	for req_during: Dictionary in sim.get_tier_requirements():
		_assert(bool(req_during.get("met", false)), "target requirement %s reads met once construction started" % str(req_during.get("kind", "")))

	sim.tick_day()
	_assert(sim.get_harbor_tier() == 1 and sim.is_constructing() and int(sim.get_construction().get("days_left", 0)) == 4, "first construction day leaves 4 days")
	for _i in range(3):
		sim.tick_day()
	_assert(sim.get_harbor_tier() == 1 and sim.is_constructing() and int(sim.get_construction().get("days_left", 0)) == 1, "four construction days leave 1 day")
	_assert(completed.is_empty(), "tier 2 does not complete before day 5")
	order.clear()
	sim.tick_day()
	_assert(sim.get_harbor_tier() == 2 and not sim.is_constructing() and sim.get_construction().is_empty(), "day 5 completes Dock")
	_assert(completed.size() == 1 and int(completed[0].get("tier", 0)) == 2 and str(completed[0].get("name", "")) == "Dock", "harbor_tier_completed carries Dock info")
	_assert(order == ["completed", "upgrades", "day"], "completion and upgrades emit before day_advanced (%s)" % str(order))
	_assert(bool(sim.get_plot("e").get("unlocked", false)) and bool(sim.get_plot("f").get("unlocked", false)), "Dock unlocks plots E and F")
	_assert(not bool(sim.get_plot("g").get("unlocked", true)) and not bool(sim.get_plot("h").get("unlocked", true)), "Dock leaves G and H locked")
	_assert(str(sim.get_next_tier_info().get("name", "")) == "Harbor", "next tier is Harbor")

	# Chapter gating for tier 2 -> 3.
	sim.company.money = 10000.0
	sim.company.reputation = 2.5
	sim.story.chapter = "ch1"
	var req3 := sim.get_tier_requirements(3)
	_assert(str(_req(req3, "chapter").get("label", "")) == "Chapter 2" and not bool(_req(req3, "chapter").get("met", true)), "tier 3 requires Chapter 2")
	_assert(str(_req(req3, "money").get("label", "")) == "$12,000" and str(_req(req3, "reputation").get("label", "")) == "Reputation 2.5", "tier 3 requirement labels")
	_assert(not bool(_req(req3, "money").get("met", true)) and bool(_req(req3, "reputation").get("met", false)), "tier 3 requirement flags track money and reputation")
	sim.company.money = 12000.0
	var ch1_blocks := sim.can_upgrade_tier()
	_assert(not bool(ch1_blocks.get("ok", true)) and (ch1_blocks.get("reasons", []) as Array) == ["Needs Chapter 2 complete."], "ch1 blocks Harbor: %s" % str(ch1_blocks.get("reasons", [])))
	var req3_money := sim.get_tier_requirements(3)
	_assert(bool(_req(req3_money, "money").get("met", false)) and bool(_req(req3_money, "reputation").get("met", false)) and not bool(_req(req3_money, "chapter").get("met", true)), "tier 3 shows only chapter unmet")
	sim.story.chapter = "mystery"
	_assert(not bool(sim.can_upgrade_tier().get("ok", true)), "unknown non-empty chapter blocks tier 3")
	sim.story.chapter = "chapter_2"
	_assert(bool(sim.can_upgrade_tier().get("ok", false)), "chapter_2 alias passes the Chapter 2 gate")
	sim.story.chapter = "ch2"
	_assert(bool(sim.can_upgrade_tier().get("ok", false)), "ch2 passes the Chapter 2 gate")

	started.clear()
	completed.clear()
	order.clear()
	var res3 := sim.start_tier_upgrade()
	_assert(bool(res3.get("ok", false)) and int(res3.get("tier", 0)) == 3, "Harbor upgrade starts")
	_assert(is_equal_approx(sim.company.money, 0.0), "Harbor deducts exactly $12000")
	_assert(int(sim.get_construction().get("days_left", 0)) == 7 and int(sim.get_construction().get("days_total", 0)) == 7, "Harbor construction takes 7 days")
	_assert(started.size() == 1 and int(started[0].get("tier", 0)) == 3 and str(started[0].get("name", "")) == "Harbor", "harbor_tier_started carries Harbor info")
	for _i in range(6):
		sim.tick_day()
	_assert(sim.get_harbor_tier() == 2 and sim.is_constructing() and completed.is_empty(), "Harbor is still building after 6 days")
	sim.tick_day()
	_assert(sim.get_harbor_tier() == 3 and not sim.is_constructing(), "day 7 completes Harbor")
	_assert(completed.size() == 1 and int(completed[0].get("tier", 0)) == 3 and str(completed[0].get("name", "")) == "Harbor", "harbor_tier_completed carries Harbor info")
	_assert(bool(sim.get_plot("g").get("unlocked", false)) and not bool(sim.get_plot("h").get("unlocked", true)), "Harbor unlocks G only")

	# Chapter gating for tier 3 -> 4.
	sim.company.money = 35000.0
	sim.company.reputation = 3.5
	sim.story.chapter = "ch2"
	var req4 := sim.get_tier_requirements()
	_assert(str(_req(req4, "chapter").get("label", "")) == "Chapter 4" and str(_req(req4, "money").get("label", "")) == "$35,000" and str(_req(req4, "reputation").get("label", "")) == "Reputation 3.5", "tier 4 requirement labels")
	var ch2_blocks := sim.can_upgrade_tier()
	_assert(not bool(ch2_blocks.get("ok", true)) and (ch2_blocks.get("reasons", []) as Array) == ["Needs Chapter 4 complete."], "ch2 blocks Port: %s" % str(ch2_blocks.get("reasons", [])))
	sim.story.chapter = "ch3"
	_assert(not bool(sim.can_upgrade_tier().get("ok", true)), "ch3 blocks Port")
	sim.story.chapter = "ch4"
	_assert(bool(sim.can_upgrade_tier().get("ok", false)), "ch4 passes the Chapter 4 gate")

	started.clear()
	completed.clear()
	var res4 := sim.start_tier_upgrade()
	_assert(bool(res4.get("ok", false)) and int(res4.get("tier", 0)) == 4, "Port upgrade starts")
	_assert(is_equal_approx(sim.company.money, 0.0), "Port deducts exactly $35000")
	_assert(int(sim.get_construction().get("days_left", 0)) == 10 and int(sim.get_construction().get("days_total", 0)) == 10, "Port construction takes 10 days")
	_assert(started.size() == 1 and int(started[0].get("tier", 0)) == 4 and str(started[0].get("name", "")) == "Port", "harbor_tier_started carries Port info")
	for _i in range(9):
		sim.tick_day()
	_assert(sim.get_harbor_tier() == 3 and sim.is_constructing() and completed.is_empty(), "Port is still building after 9 days")
	sim.tick_day()
	_assert(sim.get_harbor_tier() == 4 and not sim.is_constructing(), "day 10 completes Port")
	_assert(completed.size() == 1 and int(completed[0].get("tier", 0)) == 4 and str(completed[0].get("name", "")) == "Port", "harbor_tier_completed carries Port info")
	_assert((completed[0].get("set_pieces", []) as Array).has("big_crane"), "Port completion carries its set pieces")
	_assert(bool(sim.get_plot("h").get("unlocked", false)), "Port unlocks H")
	_assert(sim.get_next_tier_info().is_empty(), "max tier has no next tier")

	var top := sim.can_upgrade_tier()
	_assert(not bool(top.get("ok", true)) and int(top.get("from_tier", 0)) == 4 and int(top.get("to_tier", 0)) == 4, "max tier reports itself as from/to tier")
	_assert((top.get("reasons", []) as Array) == ["Already the top harbor tier."], "max tier refusal wording: %s" % str(top.get("reasons", [])))
	var top_start := sim.start_tier_upgrade()
	_assert(not bool(top_start.get("ok", true)) and str(top_start.get("reason", "")) == "Already the top harbor tier.", "start_tier_upgrade refuses at max tier")

	# Chapter rank map checks for the tier 2 gate.
	var ch_sim := HarborSim.new(1111)
	ch_sim.unlocks.open_all()
	ch_sim.company.money = 5000.0
	ch_sim.company.reputation = 2.0
	ch_sim.story.chapter = "prologue"
	var pro_block := ch_sim.can_upgrade_tier()
	_assert(not bool(pro_block.get("ok", true)) and (pro_block.get("reasons", []) as Array) == ["Needs Chapter 1 complete."], "prologue blocks Dock: %s" % str(pro_block.get("reasons", [])))
	ch_sim.story.chapter = "mystery"
	_assert(not bool(ch_sim.can_upgrade_tier().get("ok", true)), "unknown chapter blocks Dock")
	ch_sim.story.chapter = "ch1"
	_assert(bool(ch_sim.can_upgrade_tier().get("ok", false)), "ch1 passes the Chapter 1 gate")
	ch_sim.story.chapter = "chapter_1"
	_assert(bool(ch_sim.can_upgrade_tier().get("ok", false)), "chapter_1 alias passes the Chapter 1 gate")
	ch_sim.story.chapter = ""
	_assert(bool(ch_sim.can_upgrade_tier().get("ok", false)), "empty chapter stays compatible in M11")


func _check_build_on_plot() -> void:
	var sim := HarborSim.new(1120)
	sim.unlocks.open_all()
	var plot_a := sim.get_plot("a")
	_assert(bool(plot_a.get("unlocked", false)) and str(plot_a.get("building_id", "")) == "office" and str(plot_a.get("building_name", "")) == "Office" and bool(plot_a.get("built", false)) and int(plot_a.get("level", 0)) == 1 and str(plot_a.get("locked_reason", "?")) == "", "plot A is the built Office")
	var plot_d := sim.get_plot("d")
	_assert(str(plot_d.get("building_id", "")) == "smoker" and not bool(plot_d.get("built", true)) and int(plot_d.get("level", -1)) == 0, "plot D starts unbuilt until the Smoker unlocks")
	var plot_e := sim.get_plot("e")
	_assert(not bool(plot_e.get("unlocked", true)) and str(plot_e.get("building_id", "?")) == "" and not bool(plot_e.get("built", true)) and int(plot_e.get("level", -1)) == 0 and str(plot_e.get("locked_reason", "")) == "Unlocks at Dock", "locked plot E at tier 1")
	_assert(sim.get_plot("z").is_empty(), "unknown plot returns an empty dictionary")
	_assert(sim.get_plot_level("a") == 1 and sim.get_plot_level("e") == 0 and sim.get_plot_level("z") == 0, "plot levels default by built state")
	var built_ids := sim.get_built_buildings()
	_assert(built_ids.size() == 3 and built_ids.has("office") and built_ids.has("cold_store") and built_ids.has("net_loft"), "starter built buildings are office, cold_store and net_loft (%s)" % str(built_ids))
	_assert(not sim.has_building("smoker") and not sim.has_building("bait_station") and not sim.has_building("nope"), "smoker, bait station and unknown are not built initially")
	var smoker_entry := _building(sim.get_buildings(), "smoker")
	_assert(not bool(smoker_entry.get("built", true)) and str(smoker_entry.get("placed_plot", "")) == "d", "smoker shows placed on D but not yet built")
	var bait_entry := _building(sim.get_buildings(), "bait_station")
	_assert(not bool(bait_entry.get("built", true)) and str(bait_entry.get("placed_plot", "?")) == "", "bait station starts unbuilt and unplaced")
	var copy_a := sim.get_plot("a")
	copy_a["name"] = "Changed"
	_assert(str(sim.get_plot("a").get("name", "")) == "Office Plot", "get_plot returns a copy")

	sim.company.money = 1000.0
	_assert(sim.upgrade_cold_store(), "cold store upgrade still works")
	_assert(sim.cold_store_level == 2 and int(sim.layout.plot_levels.get("c", 0)) == 2 and int(sim.get_plot("c").get("level", 0)) == 2 and sim.get_plot_level("c") == 2, "cold store upgrade syncs plot C to level 2")
	_assert(sim.upgrade_net_loft(), "net loft upgrade still works")
	_assert(sim.net_loft_level == 2 and int(sim.layout.plot_levels.get("b", 0)) == 2 and int(sim.get_plot("b").get("level", 0)) == 2 and sim.get_plot_level("b") == 2, "net loft upgrade syncs plot B to level 2")
	_assert(sim.unlock_smoker(), "smoker unlock still works")
	_assert(bool(sim.get_plot("d").get("built", false)) and sim.get_plot_level("d") == 1 and sim.has_building("smoker"), "smoker unlock marks plot D built")
	_assert(bool(_building(sim.get_buildings(), "smoker").get("built", false)), "smoker catalog entry updates built")

	var money_before := sim.company.money
	var locked_res := sim.build_on_plot("e", "crew_mess")
	_assert(not bool(locked_res.get("ok", true)) and str(locked_res.get("reason", "")) == "Plot E unlocks at Dock.", "locked plot refusal: %s" % str(locked_res))
	_assert(str(locked_res.get("plot_id", "")) == "e" and str(locked_res.get("building_id", "")) == "crew_mess", "build result carries plot and building ids")
	var unknown_plot := sim.build_on_plot("z", "crew_mess")
	_assert(not bool(unknown_plot.get("ok", true)) and str(unknown_plot.get("reason", "")) == "Unknown plot.", "unknown plot refused")
	var unknown_building := sim.build_on_plot("e", "nope")
	_assert(not bool(unknown_building.get("ok", true)) and str(unknown_building.get("reason", "")) == "Unknown building.", "unknown building refused")
	_assert(is_equal_approx(sim.company.money, money_before), "refused builds charge nothing")

	sim.debug_set_tier(2)
	var build_log: Array[String] = []
	sim.upgrades_changed.connect(func() -> void: build_log.append("u"))
	var starter_res := sim.build_on_plot("e", "office")
	_assert(not bool(starter_res.get("ok", true)) and str(starter_res.get("reason", "")).contains("starter"), "starter buildings cannot be built on new plots: %s" % str(starter_res))
	var occupied_starter := sim.build_on_plot("a", "office")
	_assert(not bool(occupied_starter.get("ok", true)) and str(occupied_starter.get("reason", "")) == "Plot A is occupied.", "starter plot is occupied")

	sim.company.money = 1000.0
	var built := sim.build_on_plot("e", "crew_mess")
	_assert(bool(built.get("ok", false)) and str(built.get("reason", "?")) == "", "crew mess builds on plot E at tier 2 (%s)" % str(built))
	_assert(is_equal_approx(sim.company.money, 820.0), "crew mess costs $180")
	_assert(build_log.size() == 1, "building on a plot emits upgrades_changed once")
	var plot_e_built := sim.get_plot("e")
	_assert(bool(plot_e_built.get("unlocked", false)) and str(plot_e_built.get("building_id", "")) == "crew_mess" and str(plot_e_built.get("building_name", "")) == "Crew Mess" and bool(plot_e_built.get("built", false)) and int(plot_e_built.get("level", 0)) == 1 and str(plot_e_built.get("locked_reason", "?")) == "", "plot E reflects Crew Mess")
	_assert(sim.get_plot_level("e") == 1 and sim.has_building("crew_mess"), "crew mess is built and level 1")
	var crew_entry := _building(sim.get_buildings(), "crew_mess")
	_assert(bool(crew_entry.get("built", false)) and str(crew_entry.get("placed_plot", "")) == "e", "building catalog reflects placed Crew Mess")
	_assert(sim.get_built_buildings().has("crew_mess"), "built list includes Crew Mess")
	var saved_layout: Dictionary = sim.to_dict()["modules"]["harbor_layout"]
	_assert(str((saved_layout.get("plot_buildings", {}) as Dictionary).get("e", "")) == "crew_mess", "plot building mapping is in to_dict")
	_assert(int((saved_layout.get("plot_levels", {}) as Dictionary).get("e", 0)) == 1, "plot level is in to_dict")

	var occupied := sim.build_on_plot("e", "training_shed")
	_assert(not bool(occupied.get("ok", true)) and str(occupied.get("reason", "")) == "Plot E is occupied.", "occupied plot refusal")
	_assert(is_equal_approx(sim.company.money, 820.0), "occupied plot charge nothing")
	var duplicate := sim.build_on_plot("f", "crew_mess")
	_assert(not bool(duplicate.get("ok", true)) and str(duplicate.get("reason", "")) == "Crew Mess is already built.", "one instance per new building type: %s" % str(duplicate))

	sim.company.money = 10.0
	var poor := sim.build_on_plot("f", "training_shed")
	_assert(not bool(poor.get("ok", true)) and str(poor.get("reason", "")) == "Need $160 for the Training Shed (have $10).", "insufficient money refusal: %s" % str(poor))
	_assert(is_equal_approx(sim.company.money, 10.0) and not sim.has_building("training_shed") and str(sim.get_plot("f").get("building_id", "?")) == "", "failed build leaves money and plot untouched")

	sim.company.money = 1000.0
	var early_aquarium := sim.build_on_plot("f", "aquarium")
	_assert(not bool(early_aquarium.get("ok", true)) and str(early_aquarium.get("reason", "")) == "Aquarium unlocks at Harbor.", "aquarium rejected at tier 2: %s" % str(early_aquarium))
	_assert(is_equal_approx(sim.company.money, 1000.0) and not sim.has_building("aquarium"), "rejected aquarium charges nothing")

	sim.debug_set_tier(3)
	_assert(bool(sim.get_plot("g").get("unlocked", false)), "tier 3 unlocks plot G")
	var aquarium_built := sim.build_on_plot("g", "aquarium")
	_assert(bool(aquarium_built.get("ok", false)) and is_equal_approx(sim.company.money, 620.0), "aquarium builds at tier 3 and costs $380 (%s)" % str(aquarium_built))
	_assert(sim.has_building("aquarium") and str(sim.get_plot("g").get("building_id", "")) == "aquarium" and sim.get_plot_level("g") == 1, "aquarium is placed on G")

	sim.debug_set_tier(4)
	sim.company.money = 1000.0
	_assert(bool(sim.get_plot("h").get("unlocked", false)), "tier 4 unlocks plot H")
	var cannery_built := sim.build_on_plot("h", "cannery")
	_assert(bool(cannery_built.get("ok", false)) and is_equal_approx(sim.company.money, 550.0), "cannery builds at tier 4 and costs $450 (%s)" % str(cannery_built))
	_assert(sim.has_building("cannery") and str(sim.get_plot("h").get("building_id", "")) == "cannery", "cannery is placed on H")

	# Legacy $90 bait station unlock works at tier 1 with no free plot.
	var bait_legacy := HarborSim.new(1121)
	bait_legacy.unlocks.open_all()
	bait_legacy.company.money = 100.0
	var legacy_log: Array[String] = []
	bait_legacy.upgrades_changed.connect(func() -> void: legacy_log.append("u"))
	_assert(not bait_legacy.has_building("bait_station"), "bait station starts locked")
	_assert(bait_legacy.unlock_bait_station(), "legacy unlock_bait_station works at tier 1")
	_assert(bait_legacy.layout.bait_station_unlocked and is_equal_approx(bait_legacy.company.money, 10.0), "legacy bait station costs $90")
	_assert(not bait_legacy.unlock_bait_station(), "legacy bait station pays once")
	_assert(bait_legacy.has_building("bait_station") and legacy_log.size() == 1, "legacy bait station marks built and emits upgrades_changed")
	var legacy_entry := _building(bait_legacy.get_buildings(), "bait_station")
	_assert(bool(legacy_entry.get("built", false)) and str(legacy_entry.get("placed_plot", "?")) == "", "legacy bait station is built without a plot")
	_assert(bait_legacy.get_built_buildings().has("bait_station"), "legacy bait station appears in built list")
	_assert(str(bait_legacy.get_plot("e").get("building_id", "?")) == "", "legacy unlock does not place on a locked plot")

	bait_legacy.debug_set_tier(2)
	var money_free := bait_legacy.company.money
	var free_place := bait_legacy.build_on_plot("e", "bait_station")
	_assert(bool(free_place.get("ok", false)) and is_equal_approx(bait_legacy.company.money, money_free), "already-unlocked bait station places on a plot for free (%s)" % str(free_place))
	_assert(str(bait_legacy.get_plot("e").get("building_id", "")) == "bait_station" and bait_legacy.get_plot_level("e") == 1, "free bait station placement maps plot E")
	_assert(str(_building(bait_legacy.get_buildings(), "bait_station").get("placed_plot", "")) == "e", "placed plot updates after free placement")
	var bait_again := bait_legacy.build_on_plot("f", "bait_station")
	_assert(not bool(bait_again.get("ok", true)) and str(bait_again.get("reason", "")) == "Bait Station is already built.", "bait station cannot be built twice")

	# Fresh tier-2 sim: building the bait station on plot E charges $90 and sets the flag.
	var bait_plot := HarborSim.new(1122)
	bait_plot.unlocks.open_all()
	bait_plot.debug_set_tier(2)
	bait_plot.company.money = 300.0
	var bait_plot_log: Array[String] = []
	bait_plot.upgrades_changed.connect(func() -> void: bait_plot_log.append("u"))
	_assert(not bait_plot.has_building("bait_station"), "tier-2 bait station starts unbuilt")
	var bait_built := bait_plot.build_on_plot("e", "bait_station")
	_assert(bool(bait_built.get("ok", false)), "bait station builds on plot E (%s)" % str(bait_built))
	_assert(bait_plot.layout.bait_station_unlocked and is_equal_approx(bait_plot.company.money, 210.0), "plot build charges $90 and sets bait_station_unlocked")
	_assert(str(bait_plot.get_plot("e").get("building_id", "")) == "bait_station" and bait_plot.get_plot_level("e") == 1, "bait station occupies plot E")
	_assert(bait_plot_log.size() == 1, "plot-built bait station emits upgrades_changed once")
	var bait_dup := bait_plot.build_on_plot("f", "bait_station")
	_assert(not bool(bait_dup.get("ok", true)) and str(bait_dup.get("reason", "")) == "Bait Station is already built.", "plot-built bait station is limited to one")

	var bait_poor := HarborSim.new(1123)
	bait_poor.unlocks.open_all()
	bait_poor.debug_set_tier(2)
	bait_poor.company.money = 50.0
	var bait_refused := bait_poor.build_on_plot("e", "bait_station")
	_assert(not bool(bait_refused.get("ok", true)) and is_equal_approx(bait_poor.company.money, 50.0) and not bait_poor.layout.bait_station_unlocked and str(bait_poor.get_plot("e").get("building_id", "?")) == "", "bait station refuses without $90")


func _check_town() -> void:
	var sim := HarborSim.new(1130)
	sim.unlocks.open_all()
	var expected_ids: Array[String] = ["pella_cafe", "lighthouse", "slipway", "fish_market_hall", "ice_house", "net_makers_cottage", "ferry_pier", "aquarium", "festival_stage", "boat_club"]
	var expected_names: Array[String] = ["Pella's Café", "Lighthouse", "Slipway", "Fish Market Hall", "Ice House", "Net-maker's Cottage", "Ferry Pier", "Aquarium", "Festival Stage", "Boat Club"]
	var expected_bonuses: Array[String] = [
		"Restaurant buyer, daily small orders.",
		"Night fishing, storm warnings 2 days ahead.",
		"Boat repairs at half cost, and room for bigger boats.",
		"New buyer with high saturation limit.",
		"Ice budget -30%.",
		"Cheaper gear, net repair.",
		"Branch harbor route, tourists.",
		"Tourist income, trophy display.",
		"Bigger festival prizes, extra contest.",
		"Trainee deckhands (cheap, low level).",
	]
	var projects := sim.town.get_projects()
	_assert(projects.size() == 10 and sim.town.projects.size() == 10, "town has 10 restoration projects")
	for i in range(expected_ids.size()):
		if i >= projects.size():
			break
		var p: Dictionary = projects[i]
		_assert(str(p.get("id", "")) == expected_ids[i] and str(p.get("name", "")) == expected_names[i], "project %d id and name" % i)
		_assert(str(p.get("bonus", "")) == expected_bonuses[i], "project %s bonus text" % expected_ids[i])
		_assert(str(p.get("description", "")) != "", "project %s has a description" % expected_ids[i])
		_assert(not bool(p.get("open", true)), "project %s starts closed" % expected_ids[i])

	var fresh_town: Dictionary = sim.to_dict()["modules"].get("town", {}) if typeof(sim.to_dict()["modules"]) == TYPE_DICTIONARY else {}
	_assert((fresh_town.get("restoration", null) as Variant) is Dictionary and ((fresh_town.get("restoration", {}) as Dictionary).is_empty()), "town saves an empty restoration dictionary")
	var town_log: Array[String] = []
	var upgrade_log: Array[String] = []
	sim.town_changed.connect(func(project_id: String, open: bool) -> void: town_log.append("%s:%s" % [project_id, str(open)]))
	sim.upgrades_changed.connect(func() -> void: upgrade_log.append("u"))
	_assert(not sim.town.is_open("pella_cafe") and not sim.town.is_open("nope") and sim.town.open_count() == 0, "all town projects start closed")
	_assert(not sim.town.set_project_open("nope", true), "unknown project set returns false")
	_assert(town_log.is_empty() and upgrade_log.is_empty(), "unknown project emits nothing")

	_assert(sim.town.set_project_open("pella_cafe", true), "known project opens")
	_assert(sim.town.is_open("pella_cafe") and sim.town.open_count() == 1, "Pella's Café opens and counts")
	_assert(town_log == ["pella_cafe:true"] and upgrade_log.size() == 1, "opening emits town_changed and upgrades_changed")
	var with_pella := sim.town.get_projects()
	_assert(bool(with_pella[0].get("open", false)) and not bool(with_pella[1].get("open", true)), "get_projects exposes open flags")
	var town_dict: Dictionary = sim.to_dict()["modules"]["town"]
	_assert((town_dict.get("restoration", {}) as Dictionary).has("pella_cafe") and (town_dict.get("restoration", {}) as Dictionary).size() == 1, "only open projects are stored")
	_assert(sim.town.set_project_open("pella_cafe", true), "setting same state is still valid")
	_assert(town_log.size() == 1 and upgrade_log.size() == 1, "unchanged set emits no signals")

	_assert(sim.town.toggle_project("lighthouse"), "toggle opens a closed project and returns true")
	_assert(sim.town.is_open("lighthouse") and sim.town.open_count() == 2, "toggle open state")
	_assert(town_log.size() == 2 and town_log[1] == "lighthouse:true" and upgrade_log.size() == 2, "toggle open emits signals")
	_assert(not sim.town.toggle_project("lighthouse"), "toggle closes an open project and returns false")
	_assert(not sim.town.is_open("lighthouse") and sim.town.open_count() == 1, "toggle closed state")
	_assert(town_log.size() == 3 and town_log[2] == "lighthouse:false" and upgrade_log.size() == 3, "toggle close emits signals")
	_assert(not sim.town.toggle_project("nope") and town_log.size() == 3 and upgrade_log.size() == 3, "unknown toggle returns false silently")
	var after_toggle: Dictionary = sim.to_dict()["modules"]["town"]
	_assert(not (after_toggle.get("restoration", {}) as Dictionary).has("lighthouse") and (after_toggle.get("restoration", {}) as Dictionary).size() == 1, "closed projects are removed from restoration")

	var loaded := HarborSim.new(1131)
	loaded.unlocks.open_all()
	_assert(loaded.from_dict(sim.to_dict()), "town save loads")
	_assert(loaded.town.is_open("pella_cafe") and not loaded.town.is_open("lighthouse") and loaded.town.open_count() == 1, "town restoration survives save/load")
	_assert((loaded.to_dict()["modules"]["town"]["restoration"] as Dictionary).has("pella_cafe"), "loaded town saves its open project")


func _check_save() -> void:
	var sim := HarborSim.new(1140)
	sim.unlocks.open_all()
	sim.company.money = 50000.0
	sim.company.reputation = 4.0
	sim.story.chapter = "ch4"
	sim.debug_set_tier(2)
	_assert(sim.upgrade_cold_store() and sim.upgrade_net_loft() and sim.unlock_smoker(), "legacy upgrades apply")
	_assert(sim.unlock_bait_station(), "legacy bait station applies")
	_assert(bool(sim.build_on_plot("e", "crew_mess").get("ok", false)), "crew mess builds before save")
	_assert(bool(sim.build_on_plot("f", "training_shed").get("ok", false)), "training shed builds before save")
	sim.debug_set_tier(3)
	_assert(bool(sim.build_on_plot("g", "aquarium").get("ok", false)), "aquarium builds before save")
	sim.company.money = 50000.0
	sim.company.reputation = 4.0
	sim.story.chapter = "ch4"
	var started := sim.start_tier_upgrade()
	_assert(bool(started.get("ok", false)) and sim.get_harbor_tier() == 3 and sim.is_constructing(), "Port construction starts before save")

	var data := sim.to_dict()
	_assert(int(data.get("version", 0)) == 2, "M11 keeps the v2 save schema")
	var layout_data: Dictionary = data["modules"]["harbor_layout"]
	for key: String in ["cold_store_level", "smoker_unlocked", "net_loft_level", "bait_station_unlocked", "tier", "construction", "plot_buildings", "plot_levels"]:
		_assert(layout_data.has(key), "layout save includes %s" % key)
	_assert(int(layout_data.get("tier", 0)) == 3 and int((layout_data.get("construction", {}) as Dictionary).get("to_tier", 0)) == 4, "layout save stores tier and construction")
	_assert(str((layout_data.get("plot_buildings", {}) as Dictionary).get("e", "")) == "crew_mess" and str((layout_data.get("plot_buildings", {}) as Dictionary).get("g", "")) == "aquarium", "layout save stores plot buildings")
	_assert(int((layout_data.get("plot_levels", {}) as Dictionary).get("c", 0)) == 2 and int((layout_data.get("plot_levels", {}) as Dictionary).get("g", 0)) == 1, "layout save stores plot levels")
	_assert(JSON.stringify(sim.layout.to_dict(), "", true) == JSON.stringify(layout_data, "", true), "layout to_dict is deterministic")

	var loaded := HarborSim.new(1141)
	loaded.unlocks.open_all()
	_assert(loaded.from_dict(data), "M11 save loads")
	_assert(loaded.get_harbor_tier() == 3 and loaded.is_constructing(), "tier and construction survive save/load")
	var loaded_cons := loaded.get_construction()
	_assert(int(loaded_cons.get("to_tier", 0)) == 4 and int(loaded_cons.get("days_left", 0)) == 10 and int(loaded_cons.get("days_total", 0)) == 10, "construction countdown survives save/load")
	_assert(str((loaded_cons.get("info", {}) as Dictionary).get("name", "")) == "Port", "construction exposes target tier info")
	_assert(str(loaded.get_plot("e").get("building_id", "")) == "crew_mess" and str(loaded.get_plot("f").get("building_id", "")) == "training_shed" and str(loaded.get_plot("g").get("building_id", "")) == "aquarium", "plot buildings survive save/load")
	_assert(loaded.get_plot_level("c") == 2 and loaded.get_plot_level("b") == 2 and loaded.get_plot_level("d") == 1 and loaded.get_plot_level("g") == 1, "plot levels survive save/load")
	_assert(loaded.cold_store_level == 2 and loaded.net_loft_level == 2 and loaded.smoker_unlocked and loaded.layout.bait_station_unlocked, "legacy layout fields survive save/load")
	_assert(loaded.has_building("crew_mess") and loaded.has_building("training_shed") and loaded.has_building("aquarium") and loaded.has_building("bait_station") and loaded.has_building("smoker"), "built buildings survive save/load")
	_assert(str(_building(loaded.get_buildings(), "bait_station").get("placed_plot", "?")) == "", "unplaced legacy bait flag survives save/load")
	_assert(JSON.stringify(layout_data, "", true) == JSON.stringify(loaded.to_dict()["modules"]["harbor_layout"], "", true), "layout round-trips through to_dict/from_dict")
	for _i in range(9):
		loaded.tick_day()
	_assert(loaded.get_harbor_tier() == 3 and loaded.is_constructing(), "loaded construction continues counting down")
	loaded.tick_day()
	_assert(loaded.get_harbor_tier() == 4 and not loaded.is_constructing() and bool(loaded.get_plot("h").get("unlocked", false)), "loaded construction finishes Port")

	_assert(sim.save_to_file(TEST_SAVE_PATH), "save_to_file writes the scratch M11 save")
	var from_file := HarborSim.new(1142)
	from_file.unlocks.open_all()
	_assert(from_file.load_from_file(TEST_SAVE_PATH), "load_from_file reads the scratch M11 save")
	_assert(from_file.get_harbor_tier() == 3 and from_file.is_constructing() and int(from_file.get_construction().get("days_left", 0)) == 10, "tier and construction survive file round-trip")
	_assert(str(from_file.get_plot("e").get("building_id", "")) == "crew_mess" and int(from_file.get_plot_level("c")) == 2, "plots and levels survive file round-trip")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
	_assert(not FileAccess.file_exists(TEST_SAVE_PATH), "scratch M11 save removed")

	# A pre-M11 layout dictionary has none of the new fields.
	var old_sim := HarborSim.new(1143)
	old_sim.unlocks.open_all()
	var old_data := old_sim.to_dict()
	old_data["modules"]["harbor_layout"] = {
		"cold_store_level": 2,
		"smoker_unlocked": true,
		"net_loft_level": 2,
		"bait_station_unlocked": true,
	}
	_assert(old_sim.from_dict(old_data), "old-style layout save loads")
	_assert(old_sim.get_harbor_tier() == 1 and not old_sim.is_constructing() and old_sim.get_construction().is_empty(), "old layout saves default to tier 1 with no construction")
	_assert(old_sim.cold_store_level == 2 and old_sim.net_loft_level == 2 and old_sim.smoker_unlocked and old_sim.layout.bait_station_unlocked, "old layout levels and flags are preserved")
	_assert(str(old_sim.get_plot("a").get("building_id", "")) == "office" and str(old_sim.get_plot("b").get("building_id", "")) == "net_loft" and str(old_sim.get_plot("c").get("building_id", "")) == "cold_store" and str(old_sim.get_plot("d").get("building_id", "")) == "smoker", "old saves get starter plot mappings")
	_assert(int(old_sim.get_plot("b").get("level", 0)) == 2 and int(old_sim.get_plot("c").get("level", 0)) == 2 and int(old_sim.get_plot("d").get("level", 0)) == 1, "old save plot levels sync from legacy fields")
	_assert(bool(old_sim.get_plot("d").get("built", false)) and old_sim.has_building("smoker") and old_sim.has_building("bait_station"), "old save flags mark smoker and bait station built")
	_assert(int(old_sim.layout.plot_levels.get("b", 0)) == 2 and int(old_sim.layout.plot_levels.get("c", 0)) == 2, "old save fills plot_levels defaults")
	_assert(str(_building(old_sim.get_buildings(), "bait_station").get("placed_plot", "?")) == "", "old bait station flag has no plot placement")

	var old_empty := HarborSim.new(1144)
	old_empty.unlocks.open_all()
	_assert(old_empty.from_dict({"version": 2, "modules": {}}), "empty v2 save loads")
	_assert(old_empty.get_harbor_tier() == 1 and old_empty.cold_store_level == 1 and old_empty.net_loft_level == 1 and not old_empty.smoker_unlocked, "empty save gets tier 1 defaults")
	_assert(str(old_empty.get_plot("a").get("building_id", "")) == "office" and str(old_empty.get_plot("b").get("building_id", "")) == "net_loft" and str(old_empty.get_plot("c").get("building_id", "")) == "cold_store" and str(old_empty.get_plot("d").get("building_id", "")) == "smoker", "empty save gets all starter plot mappings")
	_assert(int(old_empty.get_plot("b").get("level", 0)) == 1 and int(old_empty.get_plot("c").get("level", 0)) == 1 and not bool(old_empty.get_plot("d").get("built", true)), "empty save gets level-1 starter rooms and a locked smoker")
	_assert(old_empty.town.open_count() == 0, "empty save gets a closed town restoration board")


func _check_debug_tier() -> void:
	var sim := HarborSim.new(1150)
	sim.unlocks.open_all()
	var log: Array[String] = []
	sim.upgrades_changed.connect(func() -> void: log.append("u"))
	sim.debug_set_tier(4)
	_assert(sim.get_harbor_tier() == 4 and log.size() == 1, "debug_set_tier sets tier and emits upgrades_changed")
	var plots := sim.get_plots()
	_assert(plots.size() == 8, "debug_set_tier keeps all 8 plots")
	for p: Dictionary in plots:
		_assert(bool(p.get("unlocked", false)) and str(p.get("locked_reason", "?")) == "", "tier 4 unlocks plot %s" % str(p.get("id", "")))
	_assert(sim.get_next_tier_info().is_empty(), "tier 4 has no next tier")
	var top := sim.can_upgrade_tier()
	_assert(not bool(top.get("ok", true)) and (top.get("reasons", []) as Array) == ["Already the top harbor tier."], "debug tier 4 is treated as max tier")
	sim.debug_set_tier(0)
	_assert(sim.get_harbor_tier() == 1 and bool(sim.get_plot("d").get("unlocked", false)) and not bool(sim.get_plot("e").get("unlocked", true)), "debug_set_tier clamps low values to tier 1")
	sim.debug_set_tier(99)
	_assert(sim.get_harbor_tier() == 4, "debug_set_tier clamps high values to tier 4")
	sim.debug_set_tier(-5)
	_assert(sim.get_harbor_tier() == 1, "debug_set_tier clamps negative values to tier 1")
	sim.debug_set_tier(1)
	sim.company.money = 3000.0
	sim.company.reputation = 1.5
	sim.story.chapter = ""
	_assert(bool(sim.start_tier_upgrade().get("ok", false)) and sim.is_constructing(), "construction starts before debug tier change")
	sim.debug_set_tier(4)
	_assert(sim.get_harbor_tier() == 4 and not sim.is_constructing() and sim.get_construction().is_empty(), "debug_set_tier clears construction")


func _req(reqs: Array[Dictionary], kind: String) -> Dictionary:
	for r: Dictionary in reqs:
		if str(r.get("kind", "")) == kind:
			return r
	return {}


func _building(entries: Array[Dictionary], building_id: String) -> Dictionary:
	for entry: Dictionary in entries:
		if str(entry.get("id", "")) == building_id:
			return entry
	return {}


func _same_strings(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		if str(a[i]) != str(b[i]):
			return false
	return true


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M11 SIM ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M11_SIM_OK: all %d checks passed" % _checks)
		quit(0)
	else:
		printerr("M11_SIM_FAILED: %d failure(s)" % _failures.size())
		for f: String in _failures:
			printerr(" - " + f)
		quit(1)

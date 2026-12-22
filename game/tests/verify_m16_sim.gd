extends SceneTree
## Headless M16 sim checks:
## - #91 per-harbor stock, crew, boats and plots; shared money; both harbors
##       tick whichever one is on screen; save round trip and M15 save migration
## - #92/#93 both branches are playable: grounds, buyers, tiers, charter
## - #94 freight takes 1-2 days, costs per crate, and the spoil clock runs
## - #95 manager rules, weekly report, and a full season unattended in which
##       every landed fish is accounted for

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_test_data()
	_test_separate_harbors()
	_test_charter_and_tiers()
	_test_freight()
	_test_crew_transfer()
	_test_manager_rules()
	_test_owner_trip_from_anywhere()
	_test_save_and_migration()
	for seed_val: int in [7, 2026]:
		_test_unattended_season("saltbridge", seed_val)
		_test_unattended_season("kestrel_rock", seed_val)
	_finish()


# --- Helpers ---

func _rich_sim(seed_val: int = 11) -> HarborSim:
	var sim := HarborSim.new(seed_val)
	sim.unlocks.open_all()
	sim.company.money = 20000.0
	sim.company.reputation = 4.0
	sim.company.know_how = 60
	sim.branches.unlock_branch("saltbridge")
	return sim


func _crate(sim: HarborSim, species: String, grade: String, qty: int = 4, days: int = 3) -> Dictionary:
	var sp := sim.species_db.get_by_id(species)
	return {
		"id": sim.next_id(), "species_id": species, "species_name": str(sp["name"]), "qty": qty, "grade": grade,
		"weight_kg": 2.0 * qty, "base_price": float(sp["base_price"]), "source": "crew", "days_in_store": 0, "days_until_spoil": days, "cost_basis": 0.0,
	}


## Hires someone at a branch by hand, with a set role and level.
func _hire(h: SimHarbor, id: String, role: String, level: int) -> Dictionary:
	var m := {
		"id": id, "name": id.capitalize(), "role": role, "skill": 0.8, "daily_wage": 4.0, "hire_cost": 0.0,
		"level": level, "xp": SimCrew.xp_for_level(level), "morale": 0.9, "fatigue": 0.0, "assignment": "", "traits": [], "perks": {},
	}
	h.crew._normalize_member(m)
	h.crew.hired_staff.append(m)
	return m


func _staff_branch(sim: HarborSim, hid: String) -> SimHarbor:
	var h := sim.get_harbor(hid)
	_hire(h, hid + "_boss", "clerk", 5)
	_hire(h, hid + "_skip", "skipper", 3)
	_hire(h, hid + "_skip2", "skipper", 3)
	_hire(h, hid + "_hand", "deckhand", 2)
	_assert(bool(sim.branches.appoint_manager(hid, hid + "_boss")["ok"]), "%s: manager appointed" % hid)
	return h


# --- Checks ---

func _test_data() -> void:
	var sim := HarborSim.new(1)
	sim.unlocks.open_all()
	for bid: String in ["saltbridge", "kestrel_rock"]:
		var def := sim.branches.get_def(bid)
		_assert((def["plots"] as Array).size() == 3, "%s has 3 plots" % bid)
		_assert((def["grounds"] as Array).size() == 2, "%s has 2 grounds" % bid)
		_assert(sim.market.buyers_at(bid).size() >= 2, "%s has buyers" % bid)
		_assert(not sim.story.get_dialogue(str(def["arrival_dialogue"])).is_empty(), "%s has an arrival scene" % bid)
		for gid: Variant in def["grounds"]:
			_assert(sim.species_db.catchable_species(str(gid)).size() >= 3, "%s has its own species set" % gid)
			_assert(not sim.fleet.is_ground_unlocked(str(gid)), "%s is closed before the branch opens" % gid)
		var route := sim.freight.get_route("skarra", bid)
		_assert(int(route["days"]) in [1, 2] and float(route["crate_cost"]) > 0.0, "%s ferry: 1-2 days, paid per crate" % bid)
	_assert(sim.get_harbors().size() == 1 and sim.is_home_view(), "a new game has Skarra only")
	_assert(not sim.set_view_harbor("saltbridge"), "a closed branch cannot be shown")


func _test_separate_harbors() -> void:
	var sim := _rich_sim()
	var branch := sim.get_harbor("saltbridge")
	_assert(branch != null and branch.crew.hired_staff.is_empty() and branch.inventory.cold_store.is_empty(), "a new branch starts empty")
	_assert(branch.fleet.boats.size() == 1 and str(branch.fleet.boats[0]["name"]) == "Bridge Tern", "a new branch owns one boat")
	sim.home.inventory.cold_store.append(_crate(sim, "sardine", "A"))
	branch.inventory.cold_store.append(_crate(sim, "haddock", "B", 6, 2))
	_assert(sim.cold_store.size() == 1 and str(sim.cold_store[0]["species_id"]) == "sardine", "home shows home stock")
	var switched: Array[String] = []
	sim.harbor_switched.connect(func(id: String) -> void: switched.append(id))
	_assert(sim.set_view_harbor("saltbridge") and switched == ["saltbridge"], "switching emits harbor_switched")
	_assert(sim.cold_store.size() == 1 and str(sim.cold_store[0]["species_id"]) == "haddock", "the branch shows its own stock")
	for b in sim.buyers:
		_assert(str(b["harbor"]) == "saltbridge", "only local buyers at the branch (%s)" % str(b["id"]))
	_assert(sim.fleet.available_grounds().all(func(g: Dictionary) -> bool: return str(g.get("harbor", "")) == "saltbridge"), "only local grounds at the branch")
	var before := sim.money
	var home_days := int(sim.home.inventory.cold_store[0]["days_until_spoil"])
	sim.tick_day()
	_assert(int(sim.home.inventory.cold_store[0]["days_until_spoil"]) < home_days, "the home cold store ages while the branch is on screen")
	_assert(int(branch.inventory.cold_store[0]["days_in_store"]) == 1, "the branch cold store ages exactly once a day")
	_assert(sim.view_harbor() == branch and sim.active_harbor() == branch, "the view survives a day")
	_assert(sim.money < before, "both harbors draw on one till")
	var remote: Array = []
	sim.remote_event.connect(func(hid: String, event: StringName, _a: Array) -> void: remote.append([hid, event]))
	var local := [0]
	sim.sale_completed.connect(func(_r: Dictionary) -> void: local[0] += 1)
	sim.with_harbor("skarra", func() -> void: sim.sell_item(int(sim.cold_store[0]["id"]), str(sim.buyers[0]["id"])))
	_assert(local[0] == 0 and remote.has(["skarra", &"sale_completed"]), "a sale at a hidden harbor is a remote event (%s)" % str(remote))
	sim.set_view_harbor("skarra")
	sim.tick_day()
	_assert(int(branch.inventory.cold_store[0]["days_in_store"]) == 2, "the branch ticks while home is on screen")


func _test_charter_and_tiers() -> void:
	var sim := HarborSim.new(3)
	sim.unlocks.open_all()
	_assert(not bool(sim.branches.buy_charter("saltbridge")["ok"]), "Saltbridge opens through the story, not by charter")
	sim.company.money = 9000.0
	sim.company.reputation = 4.0
	_assert(not bool(sim.branches.buy_charter("kestrel_rock")["ok"]), "Kestrel Rock needs Saltbridge first")
	sim.branches.unlock_branch("saltbridge")
	_assert(bool(sim.branches.buy_charter("kestrel_rock")["ok"]) and is_equal_approx(sim.money, 5800.0), "the Kestrel charter costs $3200")
	var rock := sim.get_harbor("kestrel_rock")
	_assert(rock.fleet.get_max_berths() == 1, "Kestrel Rock starts with one berth")
	sim.set_view_harbor("kestrel_rock")
	_assert(bool(sim.layout.start_tier_upgrade().get("ok", false)), "the branch tier works start")
	_assert(sim.home.layout.tier == 1 and not sim.home.layout.is_constructing(), "the home tier is untouched")
	var done := [""]
	sim.branch_tier_completed.connect(func(hid: String, _i: Dictionary) -> void: done[0] = hid)
	for _i in 5:
		sim.tick_day()
	_assert(rock.layout.tier == 2 and rock.fleet.get_max_berths() == 2 and done[0] == "kestrel_rock", "the second berth opens after 5 days")
	_assert(bool(sim.layout.build_on_plot("c", "smoker")["ok"]) and sim.smoker_unlocked and not sim.home.layout.smoker_unlocked, "a smoker on the free plot works at that branch only")


func _test_freight() -> void:
	var sim := _rich_sim()
	var branch := sim.get_harbor("saltbridge")
	sim.branches.unlock_branch("kestrel_rock")
	var fresh := _crate(sim, "haddock", "A", 5, 3)
	var turning := _crate(sim, "haddock", "B", 5, 1)
	var dying := _crate(sim, "haddock", "D", 5, 1)
	branch.inventory.cold_store.append_array([fresh, turning, dying] as Array[Dictionary])
	var before := sim.money
	var res := sim.freight.ship("saltbridge", "skarra", [fresh["id"], turning["id"], dying["id"]])
	_assert(bool(res["ok"]) and is_equal_approx(before - sim.money, 12.0), "three crates to Skarra cost $12")
	_assert(branch.inventory.cold_store.is_empty() and sim.freight.fish_in_transit() == 15, "the crates leave the cold store")
	_assert(not bool(sim.freight.ship("saltbridge", "skarra", [fresh["id"]])["ok"]), "a crate cannot be shipped twice")
	sim.tick_day()
	var got := {}
	for c in sim.home.inventory.cold_store:
		got[int(c["id"])] = c
	_assert(got.size() == 2 and not got.has(int(dying["id"])), "a D crate on its last day spoils on board")
	_assert(str(got[int(fresh["id"])]["grade"]) == "A" and int(got[int(fresh["id"])]["days_until_spoil"]) == 2, "a fresh A arrives as A, one day older")
	_assert(str(got[int(turning["id"])]["grade"]) == "C", "a B on its last day arrives as C")
	# Two days out to the Rock.
	var far := _crate(sim, "cod", "A", 4, 2)
	sim.home.inventory.cold_store.append(far)
	sim.freight.ship("skarra", "kestrel_rock", [far["id"]])
	sim.tick_day()
	_assert(sim.get_harbor("kestrel_rock").inventory.cold_store.is_empty(), "the Rock is two days away")
	sim.tick_day()
	var rock_store := sim.get_harbor("kestrel_rock").inventory.cold_store
	_assert(rock_store.size() == 1 and str(rock_store[0]["grade"]) == "B", "A with two days left arrives at the Rock as B")
	var full := float(sim.freight.quote("skarra", "saltbridge", 10)["cost"])
	sim.town.add_hearts("juno_park", 4.0)
	_assert(is_equal_approx(float(sim.freight.quote("skarra", "saltbridge", 10)["cost"]), full * 0.8), "4 hearts with Juno take 20% off")
	sim.company.money = 1.0
	sim.home.inventory.cold_store.append(_crate(sim, "cod", "A"))
	var broke := sim.freight.ship("skarra", "saltbridge", sim.home.inventory.cold_store.map(func(c: Dictionary) -> int: return int(c["id"])))
	_assert(not bool(broke["ok"]) and not sim.home.inventory.cold_store.is_empty(), "a shipment that cannot be paid moves nothing")


func _test_crew_transfer() -> void:
	var sim := _rich_sim()
	var m := _hire(sim.home, "mover", "clerk", 5)
	m["traits"] = ["loyal"]
	_assert(bool(sim.freight.ship("skarra", "saltbridge", [], [], ["mover"])["ok"]), "crew can take the ferry")
	_assert(sim.home.crew.get_member("mover").is_empty() and str(sim.all_staff_ids().get("mover", "")) == "ferry", "a traveler is on no roster")
	sim.tick_day()
	var arrived := sim.get_harbor("saltbridge").crew.get_member("mover")
	_assert(not arrived.is_empty() and int(arrived["level"]) == 5, "the traveler arrives with their level")
	_assert(sim.branches.manager_candidates(sim.get_harbor("saltbridge")).size() == 1, "and can run the office")


func _test_manager_rules() -> void:
	var sim := _rich_sim()
	var h := _staff_branch(sim, "saltbridge")
	h.rules["keep_sailing"] = false
	_hire(h, "green", "clerk", 4)
	_assert(not bool(sim.branches.appoint_manager("saltbridge", "green")["ok"]), "a level 4 clerk cannot manage")
	h.layout.build_on_plot("c", "smoker")
	sim.branches.set_grade_rule("saltbridge", "A", "ship")
	sim.branches.set_grade_rule("saltbridge", "B", "sell", "tideway_wholesale")
	sim.branches.set_grade_rule("saltbridge", "C", "smoke")
	sim.branches.set_grade_rule("saltbridge", "D", "hold")
	for spec: Array in [["A", 3], ["B", 3], ["C", 3], ["D", 5]]:
		h.inventory.cold_store.append(_crate(sim, "haddock", str(spec[0]), 4, int(spec[1])))
	var last_buyer := [""]
	sim.remote_event.connect(func(_h: String, e: StringName, a: Array) -> void:
		if e == &"sale_completed":
			last_buyer[0] = str((a[0] as Dictionary).get("buyer_id", "")))
	sim.tick_day()
	_assert(last_buyer[0] == "tideway_wholesale", "B went to the wholesaler (%s)" % last_buyer[0])
	_assert(h.inventory.processing_batches.size() == 1, "C went into the smoker")
	_assert(sim.freight.shipments.size() == 1 and str(sim.freight.shipments[0]["by"]) == "manager", "A went onto the ferry")
	_assert(h.inventory.cold_store.size() == 1 and str(h.inventory.cold_store[0]["grade"]) == "D", "D was kept")
	h.inventory.cold_store[0]["days_until_spoil"] = 2
	sim.tick_day()
	_assert(not h.inventory.cold_store.any(func(c: Dictionary) -> bool: return str(c["grade"]) == "D"), "a crate on its last day is sold anyway")
	_assert(not h.log_lines.is_empty(), "the manager keeps a log")
	h.crew.assign_to_rest("saltbridge_boss")
	h.inventory.cold_store.append(_crate(sim, "haddock", "B"))
	sim.tick_day()
	_assert(h.inventory.cold_store.size() == 1, "nobody sells while the manager is away from the desk")
	sim.branches.set_rules("saltbridge", {"grades": {"A": {"action": "explode"}}, "cash_floor": -5})
	_assert(str(h.rules["grades"]["A"]["action"]) == "sell" and float(h.rules["cash_floor"]) == 0.0, "bad rules fall back to safe ones")


func _test_owner_trip_from_anywhere() -> void:
	var sim := _rich_sim()
	sim.set_view_harbor("saltbridge")
	_assert(bool(sim.plan_trip("saltbridge_waters", "", "owner")["ok"]), "the owner can skipper from a branch")
	sim.set_view_harbor("skarra")
	_assert(not bool(sim.can_launch_trip(SimFleet.DEFAULT_BOAT_ID, "owner")["ok"]), "but not from two harbors at once")
	for _i in 4:
		if sim.needs_owner_sea_day():
			break
		sim.tick_day()
	_assert(sim.needs_owner_sea_day() and str(sim.owner_sea_day_info()["ground_id"]) == "saltbridge_waters", "the sea day is asked for from any view")
	_assert(sim.auto_owner_sea_day() and not sim.needs_owner_sea_day(), "and can be fished from any view")
	_assert(sim.active_harbor() == sim.home, "the view is unchanged afterwards")


func _test_save_and_migration() -> void:
	var sim := _rich_sim()
	var h := _staff_branch(sim, "saltbridge")
	h.inventory.cold_store.append(_crate(sim, "haddock", "A"))
	sim.home.inventory.cold_store.append(_crate(sim, "cod", "A"))
	sim.freight.ship("skarra", "saltbridge", [sim.home.inventory.cold_store[0]["id"]])
	sim.branches.set_grade_rule("saltbridge", "C", "ship")
	sim.set_view_harbor("saltbridge")
	for _i in 9:
		sim.tick_day()
	var data: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var copy := HarborSim.new(5)
	copy.unlocks.open_all()
	_assert(copy.from_dict(data), "a two-harbor save loads")
	var ch := copy.get_harbor("saltbridge")
	_assert(copy.is_home_view(), "loading starts on Skarra")
	var again: Dictionary = JSON.parse_string(JSON.stringify(copy.to_dict()))
	for key: String in data["modules"]:
		var was := JSON.stringify(data["modules"][key])
		var now := JSON.stringify((again["modules"] as Dictionary).get(key))
		var at := 0
		while at < mini(was.length(), now.length()) and was[at] == now[at]:
			at += 1
		_assert(was == now, "%s round-trips unchanged: ...%s / ...%s" % [key, was.substr(maxi(0, at - 60), 120), now.substr(maxi(0, at - 60), 120)])
	_assert(ch != null and str(ch.rules["grades"]["C"]["action"]) == "ship" and ch.manager_id == "saltbridge_boss", "rules and manager survive")
	copy.tick_day()
	sim.tick_day()
	_assert(str(ch.totals["fish"]) == str(sim.get_harbor("saltbridge").totals["fish"]) and ch.fleet.trips.size() == h.fleet.trips.size(), "the loaded branch plays on the same")

	# An M15 save only knows the flag.
	var old: Dictionary = JSON.parse_string(JSON.stringify(HarborSim.new(9).to_dict()))
	(old["modules"] as Dictionary)["branches"] = {"unlocked_branches": {"saltbridge": true}}
	var migrated := HarborSim.new(9)
	migrated.unlocks.open_all()
	_assert(migrated.from_dict(old) and migrated.get_harbor("saltbridge") != null, "an M15 save opens Saltbridge")
	_assert(migrated.get_harbor("saltbridge").fleet.boats.size() == 1, "with its boat")
	migrated.tick_day()
	_assert(migrated.is_ground_unlocked("saltbridge_waters") or migrated.know_how < 16, "and its grounds")


## The epic's gate: 30 days with nobody looking. Every fish landed must be
## sold, smoked, shipped, in stock or booked as spoiled.
func _test_unattended_season(hid: String, seed_val: int) -> void:
	var sim := _rich_sim(seed_val)
	if hid != "saltbridge":
		sim.branches.unlock_branch(hid)
	var h := _staff_branch(sim, hid)
	h.layout.build_on_plot("c", "smoker")
	sim.branches.set_rules(hid, {
		"grades": {"A": {"action": "ship"}, "B": {"action": "ship" if hid == "saltbridge" else "sell"}, "C": {"action": "smoke"}, "D": {"action": "sell"}},
		"smoked": {"action": "sell"}, "cash_floor": 100.0,
	})
	var reports: Array[Dictionary] = []
	sim.branch_report.connect(func(r: Dictionary) -> void:
		if str(r["harbor_id"]) == hid:
			reports.append(r))
	var bad_days := 0
	for _d in SimCalendar.DAYS_PER_SEASON + 5:
		sim.tick_day()
		var f: Dictionary = h.totals["fish"]
		var out := int(f["sold"]) + int(f["shipped"]) + int(f["spoiled"]) + h.fish_in_stock()
		if int(f["landed"]) + int(f["received"]) != out:
			bad_days += 1
	var fish: Dictionary = h.totals["fish"]
	var label := "%s, seed %d" % [hid, seed_val]
	print("  season %s: %s trips=%d net=$%.0f" % [label, str(fish), int(h.totals["trips"]), SimHarbor.ledger_net(h.totals)])
	_assert(bad_days == 0, "%s: every fish is accounted for on every day (%d bad days)" % [label, bad_days])
	_assert(int(h.totals["trips"]) >= 3 and int(fish["landed"]) > 0, "%s: the boats kept sailing" % label)
	_assert(int(fish["sold"]) > 0, "%s: the manager sold fish" % label)
	_assert(int(fish["spoiled"]) == 0, "%s: nothing spoiled unattended" % label)
	_assert(reports.size() >= 4, "%s: a report every week (%d)" % [label, reports.size()])
	_assert(h.crew.hired_staff.size() == 4, "%s: nobody was lost" % label)
	var received := int((sim.home.totals["fish"] as Dictionary)["received"]) + sim.freight.fish_in_transit("skarra")
	for sh in sim.freight.shipments:
		received += int(sh["spoiled"])
	_assert(received <= int(fish["shipped"]), "%s: the ferry never makes fish" % label)
	_assert(received == int(fish["shipped"]), "%s: everything shipped arrived (%d of %d)" % [label, received, int(fish["shipped"])])


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		printerr("  FAIL: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M16_SIM_OK: %d checks passed" % _checks)
		root.get_node("App").call("quit", 0)
	else:
		print("M16_SIM_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		root.get_node("App").call("quit", 1)

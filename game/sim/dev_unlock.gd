class_name SimDevUnlock
extends RefCounted
## Dev mode's "Unlock Everything": opens every feature and place of the company and
## leaves the story where it is. `closed()` lists what is still shut, so a new lock
## that this file does not know fails verify_dev_mode.

const TUTORIAL_DONE := -1 # HarborGuide.FINISHED, which the sim cannot see
const MONEY: float = 250000.0
const CREW_LEVEL: int = 5 # enough to manage a branch harbor
const HOME_CREW: Array[String] = ["skipper", "deckhand", "deckhand", "deckhand", "processor", "clerk", "mechanic", "cook"]
const BRANCH_CREW: Array[String] = ["skipper", "deckhand", "clerk"]
const LURES_EACH: int = 10
## There are fewer plots than buildings. The rest work from the panels under plot ids
## with this prefix, which no harbor draws; show_other_buildings() swaps them in.
const OFF_PLOT := "dev_"


static func open_all(sim: HarborSim) -> void:
	# Quests on hold: owning everything must not play the story by itself.
	sim.quests.on_hold = true
	sim.story.set_flag(SimStory.TUTORIAL_FLAG, TUTORIAL_DONE)
	sim.places.strict = false
	sim.unlocks.open_all()
	sim.company.money = maxf(sim.company.money, MONEY)
	sim.company.reputation = SimCompany.MAX_REPUTATION
	sim.company.owner_xp = maxi(sim.company.owner_xp, SimAngler.xp_for_level(SimAngler.MAX_LEVEL))
	for ground: Dictionary in sim.home.fleet.grounds:
		sim.company.know_how = maxi(sim.company.know_how, int(ground.get("unlock_know_how", 0)))
	for project: Dictionary in sim.town.projects:
		sim.town.set_project_open(str(project["id"]), true)
	for npc_id: String in sim.town.npcs_by_id:
		sim.town.add_hearts(npc_id, SimTown.MAX_HEARTS)
	for def in sim.branches.defs:
		sim.branches.unlock_branch(str(def["id"]))
	for ground: Dictionary in sim.home.fleet.grounds:
		sim.home.fleet.unlock_ground(str(ground["id"]))
	_fill_gear(sim)
	for h in sim.get_harbors():
		sim.with_harbor(h.id, _fill_harbor.bind(sim, h))
	sim.company.money = maxf(sim.company.money, MONEY)
	sim.quests.on_hold = false
	sim.upgrades_changed.emit()


static func _fill_gear(sim: HarborSim) -> void:
	for slot in SimGear.SLOTS:
		sim.gear.tiers[slot] = sim.gear.max_tier(slot)
	for slot in SimFleet.PART_SLOTS:
		sim.home.fleet.parts[slot] = sim.home.fleet.max_part_tier(slot) # shared by every harbor
	for lure in sim.tackle.lures:
		var id := str(lure["id"])
		sim.company.grant_lure(id)
		sim.tackle.add_lure(id, maxi(0, LURES_EACH - int(sim.tackle.stock.get(id, 0))))


static func _fill_harbor(sim: HarborSim, h: SimHarbor) -> void:
	h.layout.debug_set_tier(h.layout.get_tiers().size())
	h.layout.smoker_unlocked = true
	h.layout.cold_store_level = 2
	if h.id == SimHarbor.HOME:
		h.layout.net_loft_level = 2
		h.layout.bait_station_unlocked = true
		h.layout.plot_levels.merge({"b": 2, "c": 2, "d": 1}, true)
	else:
		h.layout.plot_levels["b"] = 2
	var plots := _free_plots(h.layout).filter(func(pid: String) -> bool: return not h.layout.plot_buildings.has(pid))
	for bid in _extra_buildings(h.layout):
		if _is_placed(h.layout, bid):
			continue
		var pid: String = plots.pop_front() if not plots.is_empty() else OFF_PLOT + bid
		_place(h.layout, pid, bid)
	# The biggest hulls first: a branch has fewer berths than there are boat types.
	for i in range(h.fleet.hulls.size() - 1, -1, -1):
		var hull := str(h.fleet.hulls[i]["id"])
		if not h.fleet.boats.any(func(b: Dictionary) -> bool: return str(b["hull"]) == hull):
			sim.company.money = maxf(sim.company.money, MONEY)
			h.fleet.buy_boat(hull)
	_fill_crew(sim, h)


static func _fill_crew(sim: HarborSim, h: SimHarbor) -> void:
	var roles: Array[String] = (HOME_CREW if h.id == SimHarbor.HOME else BRANCH_CREW).duplicate()
	var names := {}
	for m in h.crew.hired_staff:
		roles.erase(str(m["role"]))
		names[str(m["name"])] = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 220 + h.crew.harbor_seed()
	for role in roles:
		var cand := h.crew._generate_candidate(rng, h.crew.hiring_week, 90, role, false, names)
		cand["id"] = "dev_%s_%d" % [h.id, sim.next_id()]
		cand["level"] = CREW_LEVEL
		cand["xp"] = SimCrew.XP_TABLE[CREW_LEVEL]
		h.crew.hiring_pool.append(cand)
		h.crew.hire_staff(str(cand["id"]))
		h.crew.hiring_pool.erase(cand)
		for level in h.crew.get_pending_perks_for(str(cand["id"])): # else a window per hand asks
			h.crew.choose_perk(str(cand["id"]), level, str(h.crew.get_perk_choices(str(cand["id"]), level)[0]["id"]))


# --- Buildings and plots ---

## Buildings a player chooses for a plot, in shop order.
static func _extra_buildings(layout: SimHarborLayout) -> Array[String]:
	var out: Array[String] = []
	for b in layout.buildings:
		if not bool(b.get("starter", false)):
			out.append(str(b["id"]))
	return out


static func _free_plots(layout: SimHarborLayout) -> Array[String]:
	var out: Array[String] = []
	for plot in layout.plots:
		if str(plot.get("starter_building", "")) == "":
			out.append(str(plot["id"]))
	return out


static func _is_placed(layout: SimHarborLayout, building_id: String) -> bool:
	return layout.plot_buildings.values().has(building_id)


static func _place(layout: SimHarborLayout, plot_id: String, building_id: String) -> void:
	layout.plot_buildings[plot_id] = building_id
	layout.plot_levels[plot_id] = 1


## Puts the next buildings on the plots of the harbor on screen, so each one can be
## looked at. Returns their names.
static func show_other_buildings(sim: HarborSim) -> Array[String]:
	var layout := sim.view_harbor().layout
	var all := _extra_buildings(layout)
	var plots := _free_plots(layout)
	var last := all.find(str(layout.plot_buildings.get(plots.back(), "")))
	for key: Variant in layout.plot_buildings.keys():
		if plots.has(str(key)) or str(key).begins_with(OFF_PLOT):
			layout.plot_buildings.erase(key)
			layout.plot_levels.erase(key)
	var shown: Array[String] = []
	for i in all.size():
		var bid := all[(last + 1 + i) % all.size()]
		if i < plots.size():
			_place(layout, plots[i], bid)
			shown.append(str(layout.get_building_info(bid)["name"]))
		else:
			_place(layout, OFF_PLOT + bid, bid)
	layout.smoker_unlocked = true
	sim.upgrades_changed.emit()
	return shown


# --- What is still shut ---

static func closed(sim: HarborSim) -> Array[String]:
	var out: Array[String] = []
	if int(sim.story.get_flag(SimStory.TUTORIAL_FLAG, TUTORIAL_DONE)) != TUTORIAL_DONE:
		out.append("tutorial")
	for panel: String in SimPlaces.PLACES_OF:
		_note(out, sim.places.is_known(panel), "panel:" + panel)
	for def in sim.unlocks.defs:
		_note(out, sim.unlocks.is_open(str(def["id"])), "unlock:" + str(def["id"]))
	for def in sim.branches.defs:
		_note(out, sim.branches.is_branch_open(str(def["id"])), "harbor:" + str(def["id"]))
	for project: Dictionary in sim.town.projects:
		_note(out, sim.town.is_open(str(project["id"])), "project:" + str(project["id"]))
	for ground: Dictionary in sim.home.fleet.grounds:
		var port := sim.get_harbor(str(ground.get("harbor", SimHarbor.HOME)))
		_note(out, port != null and port.fleet.is_ground_unlocked(str(ground["id"])), "ground:" + str(ground["id"]))
	for h in sim.get_harbors():
		for plot in h.layout.get_plots():
			_note(out, bool(plot["unlocked"]), "plot:%s:%s" % [h.id, plot["id"]])
		for b in h.layout.get_buildings():
			_note(out, bool(b["built"]), "building:%s:%s" % [h.id, b["id"]])
		_note(out, h.layout.tier >= h.layout.get_tiers().size(), "tier:" + h.id)
		for role: String in HOME_CREW if h.id == SimHarbor.HOME else BRANCH_CREW:
			_note(out, h.crew.hired_staff.any(func(m: Dictionary) -> bool: return str(m["role"]) == role), "crew:%s:%s" % [h.id, role])
	for slot in SimGear.SLOTS:
		_note(out, sim.gear.next_tier(slot) == 0, "gear:" + slot)
	for slot in SimFleet.PART_SLOTS:
		_note(out, sim.home.fleet.part_tier(slot) >= sim.home.fleet.max_part_tier(slot), "part:" + slot)
	for lure in sim.tackle.lures:
		_note(out, sim.tackle.lure_available(str(lure["id"])), "lure:" + str(lure["id"]))
	for buyer in sim.market.all_buyers:
		_note(out, sim.market.buyer_lock_reason(str(buyer["id"])) == "", "buyer:" + str(buyer["id"]))
	for recipe in sim.kitchen.recipes:
		_note(out, sim.kitchen.is_known(str(recipe["id"])), "recipe:" + str(recipe["id"]))
	return out


static func _note(out: Array[String], open: bool, what: String) -> void:
	if not open:
		out.append(what)

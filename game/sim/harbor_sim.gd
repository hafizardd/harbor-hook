class_name HarborSim
extends RefCounted
## Plain-data Harbor Hook management simulation (no Node dependencies).
##
## Thin facade over the modules in `sim/modules/`. It owns the modules, the
## shared RNG and id counter, and the public signals; the HUD, diorama and
## tests keep using the same fields and methods as before the split (they are
## forwarded to the owning module).

signal day_advanced(day_info: Dictionary)
signal trip_updated(trip: Dictionary)
signal catch_landed(crates: Array[Dictionary])
signal spoil_occurred(events: Array[Dictionary])
signal sale_completed(report: Dictionary)
signal staff_changed(hired: Array[Dictionary])
signal crew_level_up(info: Dictionary)
signal training_completed(info: Dictionary)
signal fleet_changed
## Pots bought, set, hauled or lost at the harbor on screen.
signal pots_changed
## A string has soaked long enough: {ground_name, count}.
signal pots_ready(info: Dictionary)
## A storm took pots: {ground_name, lost}.
signal pots_wrecked(info: Dictionary)
signal standing_order_triggered(boat_id: String, trip: Dictionary)
signal upgrades_changed
signal harbor_tier_started(tier_info: Dictionary)
signal harbor_tier_completed(tier_info: Dictionary)
signal town_changed(project_id: String, open: bool)
## A boat trip came home: {trip_id, ground_id, ground_name, skipper, days,
## fish, weight_kg, hand_caught, lost, snaps, lines: Array[String]}.
signal trip_report(report: Dictionary)
signal event_triggered(event_data: Dictionary)
signal festival_ready(rivals: Array[Dictionary])
## A festival without a contest begins (#307), and the player took part in one.
signal festival_opened(fest: Dictionary)
signal festival_joined(festival_id: String)
signal year_completed(summary: Dictionary)
signal game_saved(slot: String, reason: String)
## One per ground whose fish journal just filled up: {ground_id, ground_name,
## title, lure, know_how, reputation}.
signal journal_reward_claimed(reward: Dictionary)
## M13 story, quests, dialogue, cutscenes, friendship, board, contracts, milestones.
signal quest_accepted(quest: Dictionary)
signal quest_updated(quest: Dictionary)
signal quest_completed(quest: Dictionary, rewards: Dictionary)
signal quest_failed(quest: Dictionary, reason: String)
signal dialogue_requested(dialogue_id: String)
signal cutscene_requested(cutscene_id: String)
signal npc_hearts_changed(npc_id: String, hearts: int, delta: float)
signal board_changed
signal contract_changed
signal milestone_unlocked(milestone: Dictionary)
## Finished unlock tasks: entries of data/unlocks.json.
signal unlocks_opened(defs: Array[Dictionary])
signal chapter_changed(chapter_id: String)
signal story_flag_set(flag: String, value: Variant)
## Pella's kitchen (#111). A sold dish is {recipe_id, name, tier, pay}.
signal kitchen_changed
## Season goals (#295): one was chosen, or a bronze, silver or gold step was paid.
signal ambitions_changed
signal ambition_reached(medal: String, goal: String, pay: Dictionary)
signal dish_sold(info: Dictionary)
## M14 weather, ecology & aquarium.
signal weather_changed(info: Dictionary)
signal aquarium_updated
## M15 story chapters 2-4, buyout, council vote, endings, bank loan & legends.
signal buyout_offer_requested(amount: float)
signal council_vote_ready(result: Dictionary)
signal ending_triggered(result: Dictionary)
signal bank_loan_offered(offer: Dictionary)
signal legend_spotted(legend: Dictionary)
## M16 branch harbors, ferry freight and managers.
signal branch_opened(harbor_id: String)
signal branch_changed(harbor_id: String)
signal branch_tier_completed(harbor_id: String, tier_info: Dictionary)
signal branch_report(report: Dictionary)
signal harbor_switched(harbor_id: String)
signal freight_departed(shipment: Dictionary)
signal freight_arrived(shipment: Dictionary)
## A per-harbor signal fired at a harbor the player is not looking at.
signal remote_event(harbor_id: String, event: StringName, args: Array)

const SCHEMA_VERSION: int = SaveGame.VERSION
## Manual slot 1 in the default save folder (see SaveGame for slots).
const DEFAULT_SAVE_PATH := "user://saves/slot_1.json"
const SEASONS: Array[String] = SimCalendar.SEASONS
const DAYS_PER_SEASON: int = SimCalendar.DAYS_PER_SEASON
const GRADE_ORDER: Array[String] = SimMarket.GRADE_ORDER
const GRADE_MULT := SimMarket.GRADE_MULT

var species_db: SpeciesDB
var rng := RandomNumberGenerator.new()
var autosave_enabled: bool = false
## True while tick_day() is running so HUD listeners can coalesce into one refresh on day_advanced.
var is_ticking_day: bool = false
## Manual slot this game saves to (set when started or loaded from a slot).
var current_slot: String = SaveGame.SLOTS[0]
var _next_id: int = 1

# --- Modules (tick order is fixed in tick_day) ---
var calendar: SimCalendar
var company: SimCompany
var gear: SimGear
var tackle: SimTackle
var angler: SimAngler
var market: SimMarket
var events: SimEvents
var quests: SimQuests
var story: SimStory
var town: SimTown
var ecology: SimEcology
var weather: SimWeather
var aquarium: SimAquarium
var branches: SimBranches
var freight: SimFreight
var unlocks: SimUnlocks
var kitchen: SimKitchen
var ambitions: SimAmbitions
var today: SimToday
var festivals: SimFestivals
var difficulty: SimDifficulty
var places: SimPlaces
var talk: SimTalk

# --- Harbors (M16 #91) ---
## The home harbor. Company-wide modules (quests, town, events...) use it.
var home: SimHarbor
## Harbor whose modules are active right now, and the one on screen. They only
## differ while a day ticks or inside with_harbor().
var _active: SimHarbor
var _view: SimHarbor

var layout: SimHarborLayout:
	get: return _active.layout
var crew: SimCrew:
	get: return _active.crew
var inventory: SimInventory:
	get: return _active.inventory
var fleet: SimFleet:
	get: return _active.fleet
var pots: SimPots:
	get: return _active.pots


func _init(seed_val: int = 2026) -> void:
	rng.seed = seed_val
	species_db = SpeciesDB.new()
	calendar = SimCalendar.new(self)
	company = SimCompany.new(self)
	home = SimHarbor.new(self)
	_active = home
	_view = home
	gear = SimGear.new(self)
	tackle = SimTackle.new(self)
	angler = SimAngler.new(self)
	market = SimMarket.new(self)
	events = SimEvents.new(self)
	quests = SimQuests.new(self)
	story = SimStory.new(self)
	town = SimTown.new(self)
	ecology = SimEcology.new(self)
	weather = SimWeather.new(self)
	aquarium = SimAquarium.new(self)
	freight = SimFreight.new(self)
	branches = SimBranches.new(self)
	unlocks = SimUnlocks.new(self)
	kitchen = SimKitchen.new(self)
	ambitions = SimAmbitions.new(self)
	talk = SimTalk.new(self)
	today = SimToday.new(self)
	festivals = SimFestivals.new(self)
	difficulty = SimDifficulty.new(self)
	difficulty.load_data()
	places = SimPlaces.new(self)

	layout.load_data()
	town.load_data()
	gear.load_data()
	tackle.load_data()
	angler.load_data()
	fleet.load_data()
	market.load_data()
	crew.load_data()
	events.load_data()
	quests.load_data()
	story.load_data()
	weather.load_data()
	branches.load_data()
	kitchen.load_data()
	unlocks.load_data()
	ambitions.load_data()
	talk.load_data()
	today.load_data()
	ecology.ensure_initialized()
	market.init_market()
	quests.refresh_board(true) # needs every module: grounds, buyers, season
	today.make_up_day()


## Every module in save / tick order.
func get_modules() -> Array[SimModule]:
	return [difficulty, calendar, company, home.layout, gear, tackle, angler, home.crew, market, home.inventory, home.fleet, home.pots, events, quests, story, town, ecology, weather, aquarium, branches, freight, kitchen, unlocks, ambitions, talk, today, festivals, places]


# --- Harbors: context and view (M16 #91) ---

## Home first, then branches in the order they opened.
func get_harbors() -> Array[SimHarbor]:
	var out: Array[SimHarbor] = [home]
	for h: SimHarbor in branches.harbors.values():
		out.append(h)
	return out


## null when that branch is not open.
func get_harbor(id: String) -> SimHarbor:
	return home if id == SimHarbor.HOME else branches.harbors.get(id) as SimHarbor


func active_harbor() -> SimHarbor:
	return _active


func view_harbor() -> SimHarbor:
	return _view


func is_home_view() -> bool:
	return _view == home


## Runs `action` with that harbor's inventory, crew, fleet and layout active,
## then switches back. Returns what the action returned.
func with_harbor(id: String, action: Callable) -> Variant:
	var h := get_harbor(id)
	if h == null:
		return null
	var before := _active
	_enter(h)
	var result: Variant = action.call()
	_enter(before)
	return result


## Shows another harbor. The one left behind keeps ticking.
func set_view_harbor(id: String) -> bool:
	var h := get_harbor(id)
	if h == null:
		return false
	if h == _view:
		return true
	_view = h
	_enter(h)
	harbor_switched.emit(id)
	return true


func _enter(h: SimHarbor) -> void:
	_active = h
	if h != home:
		h.share_from(home)


## Emits a per-harbor signal, but only when that harbor is on screen, so the
## HUD and diorama never show another harbor's crates or crew.
func emit_local(signal_name: StringName, args: Array = []) -> void:
	if _active == _view:
		callv("emit_signal", [signal_name] + args)
	else:
		remote_event.emit(_active.id, signal_name, args)


## Books money or fish against the active harbor's ledger (see SimHarbor).
func book(kind: String, amount: float) -> void:
	_active.book(kind, amount)


## Every hired person at any harbor or on a ferry, by id.
func all_staff_ids() -> Dictionary:
	var ids := {}
	for h in get_harbors():
		for m in h.crew.hired_staff:
			ids[str(m["id"])] = h.id
	for m in freight.staff_in_transit():
		ids[str(m["id"])] = "ferry"
	return ids


func get_total_daily_wages() -> float:
	var total := 0.0
	for h in get_harbors():
		total += h.crew.get_daily_wages()
	return total


## Shared id counter for crates, batches, stock and trips.
func next_id() -> int:
	var id := _next_id
	_next_id += 1
	return id


# --- Forwarded state (kept for the HUD, diorama, tools and tests) ---

var grounds: Array[Dictionary]:
	get: return fleet.grounds
var buyers: Array[Dictionary]:
	get: return market.buyers
var staff_pool: Array[Dictionary]:
	get: return crew.staff_pool
var events_pool: Array[Dictionary]:
	get: return events.events_pool
var festival_rivals: Array[Dictionary]:
	get: return events.festival_rivals

var total_days: int:
	get: return calendar.total_days
	set(v): calendar.total_days = v
var year: int:
	get: return calendar.year
	set(v): calendar.year = v
var season_index: int:
	get: return calendar.season_index
	set(v): calendar.season_index = v
var day_of_season: int:
	get: return calendar.day_of_season
	set(v): calendar.day_of_season = v

var money: float:
	get: return company.money
	set(v): company.money = v
var reputation: float:
	get: return company.reputation
	set(v): company.reputation = v
var know_how: int:
	get: return company.know_how
	set(v): company.know_how = v
var daily_overhead: float:
	get: return company.daily_overhead
	set(v): company.daily_overhead = v
var player_name: String:
	get: return company.player_name
	set(v): company.player_name = v
var player_look: String:
	get: return company.player_look
	set(v): company.player_look = v

var cold_store_level: int:
	get: return layout.cold_store_level
	set(v): layout.cold_store_level = v
var smoker_unlocked: bool:
	get: return layout.smoker_unlocked
	set(v): layout.smoker_unlocked = v
var net_loft_level: int:
	get: return layout.net_loft_level
	set(v): layout.net_loft_level = v

var crew_skill: float:
	get: return crew.crew_skill
	set(v): crew.crew_skill = v
var hired_staff: Array[Dictionary]:
	get: return crew.hired_staff
	set(v): crew.hired_staff = v

var demand: Dictionary:
	get: return market.demand
	set(v): market.demand = v
var buyer_pressure: Dictionary:
	get: return market.buyer_pressure
	set(v): market.buyer_pressure = v
var sale_history: Array[Dictionary]:
	get: return market.sale_history
	set(v): market.sale_history = v

var cold_store: Array[Dictionary]:
	get: return inventory.cold_store
	set(v): inventory.cold_store = v
var processing_batches: Array[Dictionary]:
	get: return inventory.processing_batches
	set(v): inventory.processing_batches = v
var smoked_stock: Array[Dictionary]:
	get: return inventory.smoked_stock
	set(v): inventory.smoked_stock = v
var canning_batches: Array[Dictionary]:
	get: return inventory.canning_batches
	set(v): inventory.canning_batches = v
var canned_stock: Array[Dictionary]:
	get: return inventory.canned_stock
	set(v): inventory.canned_stock = v
var discovered_species: Dictionary:
	get: return inventory.discovered_species
	set(v): inventory.discovered_species = v
var crates_smoked: int:
	get: return inventory.crates_smoked
	set(v): inventory.crates_smoked = v
var crates_canned: int:
	get: return inventory.crates_canned
	set(v): inventory.crates_canned = v
var sales_counter_enabled: bool:
	get: return inventory.sales_counter_enabled
	set(v): inventory.sales_counter_enabled = v

var active_trip: Dictionary:
	get: return fleet.active_trip
	set(v): fleet.active_trip = v
var trips_launched: int:
	get: return fleet.trips_launched
	set(v): fleet.trips_launched = v

var pending_event: Dictionary:
	get: return events.pending_event
	set(v): events.pending_event = v
var festival_wins: int:
	get: return events.festival_wins
	set(v): events.festival_wins = v
var festival_entries: int:
	get: return events.festival_entries
	set(v): events.festival_entries = v


# --- Forwarded API ---

func get_season() -> String:
	return calendar.get_season()


func get_date_string() -> String:
	return calendar.get_date_string()


func get_spoil_interval_days() -> int:
	return inventory.get_spoil_interval_days()


func get_buyer_saturation_mult(buyer_id: String) -> float:
	return market.get_buyer_saturation_mult(buyer_id)


func is_ground_unlocked(ground_id: String) -> bool:
	return fleet.is_ground_unlocked(ground_id)


func unlock_smoker() -> bool:
	return layout.unlock_smoker()


func unlock_bait_station() -> bool:
	return layout.unlock_bait_station()


func upgrade_cold_store() -> bool:
	return layout.upgrade_cold_store()


func upgrade_net_loft() -> bool:
	return layout.upgrade_net_loft()


func get_harbor_tier() -> int:
	return layout.tier


func get_tiers() -> Array[Dictionary]:
	return layout.get_tiers()


func get_tier_info(p_tier: int = -1) -> Dictionary:
	return layout.get_tier_info(p_tier)


func get_next_tier_info() -> Dictionary:
	return layout.get_next_tier_info()


func get_tier_requirements(p_tier: int = -1) -> Array[Dictionary]:
	return layout.get_tier_requirements(p_tier)


func can_upgrade_tier() -> Dictionary:
	return layout.can_upgrade_tier()


func start_tier_upgrade() -> Dictionary:
	return layout.start_tier_upgrade()


func is_constructing() -> bool:
	return layout.is_constructing()


func get_construction() -> Dictionary:
	return layout.get_construction()


func debug_set_tier(p_tier: int) -> void:
	layout.debug_set_tier(p_tier)


func get_plots() -> Array[Dictionary]:
	return layout.get_plots()


func get_plot(plot_id: String) -> Dictionary:
	return layout.get_plot(plot_id)


func get_buildings() -> Array[Dictionary]:
	return layout.get_buildings()


func get_building_info(building_id: String) -> Dictionary:
	return layout.get_building_info(building_id)


func build_on_plot(plot_id: String, building_id: String) -> Dictionary:
	return layout.build_on_plot(plot_id, building_id)


func get_plot_level(plot_id: String) -> int:
	return layout.get_plot_level(plot_id)


func has_building(building_id: String) -> bool:
	return layout.has_building(building_id)


func get_built_buildings() -> Array[String]:
	return layout.get_built_buildings()


func get_available_staff() -> Array[Dictionary]:
	return crew.get_available_staff()


func hire_staff(staff_id: String) -> Dictionary:
	return crew.hire_staff(staff_id)


func get_daily_wages() -> float:
	return crew.get_daily_wages()


## skipper: "crew" (auto-pick free hired crew), "owner", or a hired skipper id.
func plan_trip(ground_id: String, target_species_id: String = "", skipper: String = "crew", budgets: Dictionary = {}, crew_ids: Array = [], boat_id: String = SimFleet.DEFAULT_BOAT_ID) -> Dictionary:
	return fleet.plan_trip(ground_id, target_species_id, skipper, budgets, crew_ids, boat_id)


## Pre-sail numbers for the Plan Trip panel (see SimFleet.trip_forecast).
func trip_forecast(ground_id: String, skipper: String = "crew", crew_ids: Array = [], boat_id: String = SimFleet.DEFAULT_BOAT_ID, budgets: Dictionary = {}) -> Dictionary:
	return fleet.trip_forecast(ground_id, skipper, crew_ids, boat_id, budgets)


## {ok, reasons[]} for sailing boat_id with this skipper and deckhands.
func can_launch_trip(boat_id: String, skipper_id: String, crew_ids: Array = []) -> Dictionary:
	return fleet.can_launch_trip(boat_id, skipper_id, crew_ids)


## Owner-skippered trips: one hand-fishing session per sea day (#28).
## The owner may be sailing from any harbor, whichever one is on screen.
func owner_harbor() -> SimHarbor:
	for h in get_harbors():
		if h.fleet.is_owner_at_sea():
			return h
	return null


func is_owner_at_sea() -> bool:
	return owner_harbor() != null


func needs_owner_sea_day() -> bool:
	var h := owner_harbor()
	return h != null and h.fleet.needs_owner_sea_day()


func owner_sea_day_info() -> Dictionary:
	var h := owner_harbor()
	return h.fleet.owner_sea_day_info() if h != null else {}


func record_owner_sea_day(result: CatchResult) -> bool:
	var h := owner_harbor()
	return h != null and bool(with_harbor(h.id, func() -> bool: return h.fleet.record_owner_sea_day(result)))


func auto_owner_sea_day() -> bool:
	var h := owner_harbor()
	return h != null and bool(with_harbor(h.id, func() -> bool: return h.fleet.auto_owner_sea_day()))


func ingest_catch_result(result: CatchResult, cost_basis: float = 0.0) -> Array[Dictionary]:
	var crates := inventory.ingest_catch_result(result, cost_basis)
	for reward in inventory.check_ground_rewards():
		journal_reward_claimed.emit(reward)
	return crates


## One species' journal page (defaults for an undiscovered one).
func journal_entry(species_id: String) -> Dictionary:
	return inventory.journal_entry(species_id)


## {discovered, total, complete, claimed} for one ground.
func journal_progress(ground_id: String) -> Dictionary:
	return inventory.journal_progress(ground_id)


func start_smoking(crate_id: int) -> Dictionary:
	return inventory.start_smoking(crate_id)


func start_canning(crate_ids: Array) -> Dictionary:
	return inventory.start_canning(crate_ids)


func set_sales_counter_enabled(enabled: bool) -> void:
	inventory.sales_counter_enabled = enabled


func is_sales_counter_enabled() -> bool:
	return inventory.sales_counter_enabled


func quote_sale(item_id: int, buyer_id: String, is_smoked: bool = false, is_canned: bool = false) -> Dictionary:
	return market.quote_sale(item_id, buyer_id, is_smoked, is_canned)


func sell_item(item_id: int, buyer_id: String, is_smoked: bool = false, is_canned: bool = false) -> Dictionary:
	return market.sell_item(item_id, buyer_id, is_smoked, is_canned)


func trigger_event(event_id: String) -> Dictionary:
	return events.trigger_event(event_id)


func resolve_event(choice_index: int) -> Dictionary:
	return events.resolve_event(choice_index)


func get_festival_rivals() -> Array[Dictionary]:
	return events.get_festival_rivals()


func submit_festival_result(result: CatchResult) -> Dictionary:
	return events.submit_festival_result(result)


func get_goals() -> Array[Dictionary]:
	return quests.get_goals()


# --- Day loop ---

func tick_day() -> Dictionary:
	# The company day runs from the home harbor; branches tick right after it.
	is_ticking_day = true
	_enter(home)
	var rolled_year := calendar.advance()

	# Daily weather rolls deterministically so forecasts stay accurate (M14 #76)
	weather.tick_day()

	# Daily fixed overhead + staff wages
	var daily_wages := crew.get_daily_wages()
	var overhead := snappedf(company.daily_overhead * difficulty.factor("running_costs"), 0.01)
	company.add_money(-(overhead + daily_wages))
	book("wages", daily_wages)
	book("overhead", overhead)

	# Loan repayment & bank loan safety net (M15 #89)
	company.tick_day()

	# Daily town restoration passive income & free lure repairs (M15 #82)
	town.tick_day()

	# Market demand drift + buyer saturation recovery
	market.tick_day()

	# Spoil clock on cold-store crates, then smoking & canning batches
	var spoil_events := inventory.tick_spoil_clock()
	inventory.tick_processing()

	# Sales Counter walk-in customers buy oldest eligible fresh fish at +30% (#245)
	var walkin_sale := market.run_walkin_sales()

	# Crew recovery, training and weekly hiring refresh (M12)
	crew.tick_day()

	# Active trips pipeline (concurrent boats)
	fleet.tick_day()

	# Standing orders re-launch idle boats whose crew are rested (M12 #64)
	fleet.tick_standing_orders()

	# Crab and lobster pots soak; a storm can wreck them
	pots.tick_day()

	# Dishes from Pella's kitchen sell
	kitchen.tick_day()

	# Fish stock logistic regrowth (M14 #79)
	ecology.tick_day()

	# Aquarium upkeep, boredom, visitors and ticket revenue (M14 #81)
	aquarium.tick_day()

	# Harbor events + yearly festival
	events.tick_day()

	# Harbor construction: tier upgrades finish before the day closes
	layout.tick_day()

	# Branch harbors, their managers and the ferries (M16)
	branches.tick_day()

	# Quests, notice board refresh, deadlines and buyer contracts (M13)
	quests.tick_day()
	unlocks.check()
	ambitions.tick_day()
	today.tick_day()

	# Year-end review on rollover
	if rolled_year:
		year_completed.emit(get_year_summary(calendar.year - 1))

	# Weekly autosave when enabled at runtime
	if autosave_enabled and (calendar.total_days % 7 == 0):
		autosave("weekly")

	var info := _day_info()
	info["spoil_events"] = spoil_events
	info["walkin_sale"] = walkin_sale
	_enter(_view)
	is_ticking_day = false
	day_advanced.emit(info)
	return info


func _day_info() -> Dictionary:
	return {
		"total_days": calendar.total_days,
		"year": calendar.year,
		"season": calendar.get_season(),
		"day_of_season": calendar.day_of_season,
		"money": company.money,
		"spoil_events": [],
	}


func get_year_summary(finished_year: int) -> Dictionary:
	return {
		"year": finished_year,
		"money": company.money,
		"reputation": company.reputation,
		"know_how": company.know_how,
		"sales_count": market.sale_history.size(),
		"discovered_species": home.inventory.discovered_species.size(),
		"festival_wins": events.festival_wins,
		"hired_staff": all_staff_ids().size(),
	}


## Creates a New Game+ HarborSim preserving the fish journal, records, owner XP,
## angler perks, titles and unlocked lures (PLAN §4.4, M15 #88).
func create_new_game_plus(new_seed: int = -1) -> HarborSim:
	var ng := HarborSim.new(new_seed if new_seed >= 0 else int(rng.randi()))
	ng.difficulty.begin(difficulty.level)
	ng.company.player_name = company.player_name
	ng.company.player_look = company.player_look
	ng.company.owner_xp = company.owner_xp
	ng.company.unlocked_lures = company.unlocked_lures.duplicate()
	ng.company.titles = company.titles.duplicate()
	ng.company.active_title = company.active_title
	ng.inventory.journal = home.inventory.journal.duplicate(true)
	ng.inventory.discovered_species = home.inventory.discovered_species.duplicate(true)
	ng.inventory.species_records = home.inventory.species_records.duplicate(true)
	ng.inventory.journal_claimed = home.inventory.journal_claimed.duplicate(true)
	ng.angler.from_dict(angler.to_dict())
	ng.tackle.sync_unlocks()
	ng.unlocks.check(true) # the carried journal counts
	ng.story.ng_plus_count = story.ng_plus_count + 1
	ng.story.begin_new_game(false)
	return ng


# --- Save / load (schema v2, see SaveGame) ---

func to_dict() -> Dictionary:
	var modules := {}
	for m in get_modules():
		var d := m.to_dict()
		if not d.is_empty():
			modules[m.module_id()] = d
	return {
		"version": SaveGame.VERSION,
		"saved_at": int(Time.get_unix_time_from_system()),
		"meta": {
			"player_name": company.player_name,
			"date": [calendar.year, calendar.season_index, calendar.day_of_season],
			"money": company.money,
			"slot": current_slot,
		},
		"next_id": _next_id,
		# 64-bit values as strings: JSON numbers are doubles and would round them.
		"rng": {"seed": str(rng.seed), "state": str(rng.state)},
		"modules": modules,
	}


## Loads a v2 save, or migrates a v1 save first. False when unsupported.
func from_dict(data: Dictionary) -> bool:
	var v2 := SaveGame.migrate(data)
	if v2.is_empty():
		return false
	_next_id = int(v2.get("next_id", 1))
	var rng_data: Variant = v2.get("rng", {})
	if typeof(rng_data) == TYPE_DICTIONARY and rng_data.has("seed"):
		rng.seed = str(rng_data["seed"]).to_int()
		if rng_data.has("state"):
			rng.state = str(rng_data["state"]).to_int()
	var was_away := _view != home
	_view = home
	_enter(home)
	if was_away:
		harbor_switched.emit(SimHarbor.HOME)
	var modules: Dictionary = v2["modules"]
	for m in get_modules():
		var md: Variant = modules.get(m.module_id(), {})
		m.from_dict(md if typeof(md) == TYPE_DICTIONARY else {})
	difficulty.apply_costs()
	quests.after_load()
	today.make_up_day() # saves from before #300 have none
	_emit_all_changed()
	return true


func _emit_all_changed() -> void:
	upgrades_changed.emit()
	staff_changed.emit(crew.hired_staff)
	trip_updated.emit(fleet.active_trip)
	day_advanced.emit(_day_info())


## Writes to a file path ("" = this game's current slot).
func save_to_file(path: String = "") -> bool:
	return SaveGame.write_file(path if path != "" else SaveGame.slot_path(current_slot), to_dict())


## Reads a v1 or v2 save file ("" = this game's current slot).
func load_from_file(path: String = "") -> bool:
	var data := SaveGame.read_file(path if path != "" else SaveGame.slot_path(current_slot))
	return not data.is_empty() and from_dict(data)


func save_slot(slot: String) -> bool:
	var ok := SaveGame.write_file(SaveGame.slot_path(slot), to_dict())
	if ok:
		if slot != SaveGame.AUTOSAVE_SLOT:
			current_slot = slot
		game_saved.emit(slot, "manual")
	return ok


func load_slot(slot: String) -> bool:
	if not load_from_file(SaveGame.slot_path(slot)):
		return false
	if slot != SaveGame.AUTOSAVE_SLOT:
		current_slot = slot
	return true


## Writes the autosave slot. reason: "weekly", "chapter_start", ...
func autosave(reason: String = "weekly") -> bool:
	var ok := SaveGame.write_file(SaveGame.slot_path(SaveGame.AUTOSAVE_SLOT), to_dict())
	if ok:
		game_saved.emit(SaveGame.AUTOSAVE_SLOT, reason)
	return ok

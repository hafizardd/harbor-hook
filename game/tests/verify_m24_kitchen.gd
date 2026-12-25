extends SceneTree
## Pella's kitchen (#111): recipes, prices, the heat gauge, days and the panel.

const ASSISTS: Array[String] = ["", "slow_fish", "wide_band", "no_snap", "toggle_reel", "auto_strike"]

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _assert(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(what)
		printerr("FAIL: ", what)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


## An open café, good standing and Pella's hearts.
func _kitchen_sim(rng_seed: int = 5, hearts: float = 0.0) -> HarborSim:
	var sim := HarborSim.new(rng_seed)
	_open_kitchen(sim, hearts)
	return sim


func _open_kitchen(sim: HarborSim, hearts: float) -> void:
	sim.autosave_enabled = false
	sim.unlocks.open_all()
	sim.company.money = 1000.0
	sim.company.reputation = 2.0
	sim.town.set_project_open("pella_cafe", true)
	sim.town.npc_hearts["pella"] = hearts


func _stock(sim: HarborSim, species_id: String, qty: int, grade: String = "B") -> int:
	var sp := sim.species_db.get_by_id(species_id)
	var id := sim.next_id()
	sim.home.inventory.cold_store.append({
		"id": id, "species_id": species_id, "species_name": str(sp["name"]), "qty": qty,
		"weight_kg": float(sp["base_weight_kg"]) * qty, "grade": grade, "morph": "", "days_in_store": 0, "days_until_spoil": 5,
		"base_price": int(sp["base_price"]), "hand_caught": false, "alive": false, "cost_basis": 0.0,
	})
	return id


## One crate per ingredient of a recipe, just big enough.
func _stock_for(sim: HarborSim, recipe: Dictionary, grade: String = "A") -> Array[int]:
	var ids: Array[int] = []
	for need: Dictionary in recipe["ingredients"] as Array:
		ids.append(_stock(sim, str((need["species"] as Array)[0]), int(need["qty"]), grade))
	return ids


func _run() -> void:
	SaveGame.save_dir = "user://m24_saves"
	SaveGame.legacy_v1_path = "user://m24_saves/none_v1.json"
	_test_closed()
	_test_every_recipe()
	_test_refusals()
	_test_prices()
	_test_repeats_and_special()
	_test_pella()
	_test_abandoned()
	_test_gauge()
	_test_quests()
	_test_save()
	_test_income()
	await _test_harbor_scene()
	if _failures.is_empty():
		print("M24_KITCHEN_OK (%d checks)" % _checks)
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _test_closed() -> void:
	var sim := HarborSim.new(3)
	sim.unlocks.open_all()
	sim.company.reputation = 2.0
	var ids: Array[int] = [_stock(sim, "herring", 3)]
	_assert(not bool(sim.kitchen.start_dish("pan_herring", ids)["ok"]) and sim.kitchen.closed_reason().contains("Café"), "nobody cooks in a closed café")
	sim.tick_day()
	_assert(sim.kitchen.special == "", "a closed café has no dish of the week")
	sim.town.set_project_open("pella_cafe", true)
	sim.company.reputation = 0.0
	_assert(sim.kitchen.closed_reason().contains("reputation"), "the café's own needs count here too")
	sim.company.reputation = 2.0
	_assert(sim.kitchen.closed_reason() == "", "the reopened café cooks")
	_assert(sim.kitchen.recipes.size() == 8 and sim.kitchen.known_recipes().size() == 3, "eight recipes, three known")
	for hearts in range(1, 6):
		sim.town.npc_hearts["pella"] = float(hearts)
		_assert(sim.kitchen.known_recipes().size() == 3 + hearts, "%d hearts teach recipe %d" % [hearts, 3 + hearts])


func _test_every_recipe() -> void:
	var sim := _kitchen_sim(5, 5.0)
	for recipe in sim.kitchen.recipes:
		var id := str(recipe["id"])
		for need: Dictionary in recipe["ingredients"] as Array:
			for sp: String in need["species"] as Array:
				_assert(not sim.species_db.get_by_id(sp).is_empty(), "%s: %s is a real fish" % [id, sp])
		var ids := _stock_for(sim, recipe)
		var quote := sim.kitchen.quote_dish(id, ids)
		_assert(bool(quote["ok"]), "%s has a price (%s)" % [id, quote["reason"]])
		_assert(float(quote["raw"]) < float(quote["rough"]) and float(quote["rough"]) < float(quote["pella"]) \
			and float(quote["pella"]) < float(quote["good"]) and float(quote["good"]) < float(quote["perfect"]), "%s: raw, rough, Pella, good, perfect" % id)
		_assert(not bool(quote["special"]) and float(quote["perfect"]) <= float(quote["raw"]) * 1.601, "%s pays at most 60%% over raw" % id)
		var best := 0.0
		for crate_id in ids:
			best += float(sim.market.best_buyer(crate_id)["net"])
		_assert(float(quote["perfect"]) <= best * 1.601, "%s: at most 60%% over the best buyer" % id)
		var made := sim.kitchen.start_dish(id, ids)
		_assert(bool(made["ok"]) and sim.home.inventory.cold_store.is_empty(), "%s takes its fish" % id)
		var dish: Dictionary = made["dish"]
		sim.kitchen.finish_dish(int(dish["id"]), 0.95)
		_assert(is_equal_approx(float(dish["pay"]), float(quote["perfect"])), "%s pays what the quote said" % id)
		var before := sim.money
		sim.kitchen.tick_day()
		_assert(is_equal_approx(sim.money, before), "%s does not sell the same day" % id)
		sim.calendar.advance()
		sim.kitchen.tick_day()
		_assert(is_equal_approx(sim.money - before, float(quote["perfect"])) and sim.kitchen.dishes.is_empty(), "%s sells the next day for the quoted price" % id)
		sim.market.buyer_pressure["cafe"] = 0.0
		sim.kitchen.special = ""
	var money: Dictionary = sim.home.week["money"]
	_assert(float(money["dishes"]) > 0.0 and is_equal_approx(SimHarbor.ledger_net(sim.home.week), float(money["dishes"])), "dishes count as income")


func _test_refusals() -> void:
	var sim := _kitchen_sim()
	var none: Array[int] = []
	_assert(sim.kitchen.suggest_crates("pan_herring").is_empty() and not bool(sim.kitchen.start_dish("pan_herring", none)["ok"]), "no crate, no dish")
	var poor: Array[int] = [_stock(sim, "herring", 5, "C")]
	_assert(str(sim.kitchen.start_dish("pan_herring", poor)["reason"]).contains("Grade B"), "a low grade is refused")
	var few: Array[int] = [_stock(sim, "herring", 2)]
	_assert(str(sim.kitchen.start_dish("pan_herring", few)["reason"]).contains("3 fish"), "too few fish are refused")
	var wrong: Array[int] = [_stock(sim, "cod", 5)]
	_assert(str(sim.kitchen.start_dish("pan_herring", wrong)["reason"]).contains("herring"), "the wrong fish is refused")
	_assert(not bool(sim.kitchen.quote_dish("nothing", wrong)["ok"]), "an unknown recipe is refused")
	_assert(str(sim.kitchen.start_dish("crab_toast", [_stock(sim, "crab", 2)] as Array[int])["reason"]).contains("1 heart"), "an untaught recipe is refused")
	var gone: Array[int] = [_stock(sim, "herring", 3)]
	_assert(sim.kitchen.start_reason("pan_herring", gone, "hand") == "", "a good crate is fine")
	sim.sell_item(gone[0], "cafe")
	var stock := sim.home.inventory.cold_store.size()
	_assert(str(sim.kitchen.start_dish("pan_herring", gone)["reason"]).contains("no longer"), "a crate sold after picking is refused")
	_assert(sim.home.inventory.cold_store.size() == stock and sim.kitchen.dishes.is_empty(), "a refusal costs nothing")
	var spoils: Array[int] = [_stock(sim, "herring", 3)]
	sim.home.inventory.cold_store[-1]["grade"] = "C"
	_assert(str(sim.kitchen.start_dish("pan_herring", spoils)["reason"]).contains("Grade"), "a crate that lost its grade is refused")
	var big: Array[int] = [_stock(sim, "herring", 10)]
	_assert(bool(sim.kitchen.start_dish("pan_herring", big)["ok"]), "a big crate works")
	var rest: Dictionary = sim.home.inventory.cold_store[-1]
	_assert(int(rest["qty"]) == 7 and is_equal_approx(float(rest["weight_kg"]), snappedf(float(sim.species_db.get_by_id("herring")["base_weight_kg"]) * 7.0, 0.01)), "the rest of the crate stays")
	_assert(str(sim.kitchen.start_dish("pan_herring", big)["reason"]).contains("full"), "one pot on the stove")
	sim.town.npc_hearts["pella"] = 3.0
	_assert(bool(sim.kitchen.start_dish("pan_herring", big)["ok"]) and sim.kitchen.pots_free() == 0, "three hearts bring a second pot")


func _test_prices() -> void:
	var sim := _kitchen_sim()
	var ids: Array[int] = [_stock(sim, "mackerel", 2)]
	var raw := float(sim.quote_sale(ids[0], "cafe")["net"])
	_assert(is_equal_approx(float(sim.kitchen.quote_dish("grilled_mackerel", ids)["raw"]), raw), "raw is the café's own price")
	sim.town.npc_hearts["pella"] = 5.0
	raw = float(sim.quote_sale(ids[0], "cafe")["net"])
	_assert(is_equal_approx(float(sim.kitchen.quote_dish("grilled_mackerel", ids)["raw"]), raw), "bonuses count once")
	var pressure := float(sim.buyer_pressure["cafe"])
	sim.kitchen.start_dish("grilled_mackerel", ids)
	_assert(float(sim.buyer_pressure["cafe"]) > pressure, "a dish fills the café like a sale does")
	for pair: Array in [[0.0, "rough"], [0.49, "rough"], [0.5, "good"], [0.79, "good"], [0.8, "perfect"], [1.0, "perfect"]]:
		_assert(sim.kitchen.tier_for(float(pair[0])) == str(pair[1]), "%.2f cooks a %s dish" % pair)


func _test_repeats_and_special() -> void:
	var sim := _kitchen_sim()
	var pays: Array[float] = []
	for _i in 4:
		sim.market.buyer_pressure["cafe"] = 0.0
		sim.kitchen.special = ""
		var quote := sim.kitchen.quote_dish("pan_herring", [_stock(sim, "herring", 3)] as Array[int])
		pays.append(float(quote["perfect"]) / float(quote["raw"]))
		_assert(float(quote["rough"]) > float(quote["raw"]), "a repeated dish never pays under the raw fish")
		sim.kitchen.start_dish("pan_herring", sim.kitchen.suggest_crates("pan_herring"))
		sim.kitchen.dishes.clear()
	_assert(absf(pays[0] - 1.40) < 0.01 and absf(pays[1] - 1.19) < 0.01 and absf(pays[2] - 1.02) < 0.01, "each repeat pays 15%% less (%s)" % str(pays))
	for _d in 7:
		sim.calendar.advance()
	_assert(sim.kitchen.repeats("pan_herring") == 0, "after a week the dish is new again")
	sim.kitchen.tick_day()
	_assert(sim.kitchen.special != "" and sim.kitchen.is_known(sim.kitchen.special), "the dish of the week is one you can make")
	var last := sim.kitchen.special
	var draws := 0
	for _d in 28:
		sim.calendar.advance()
		sim.kitchen.tick_day()
		if sim.kitchen.special != last:
			draws += 1
			last = sim.kitchen.special
	_assert(draws == 4, "a new dish of the week every seven days (%d in 28)" % draws)
	sim.market.buyer_pressure["cafe"] = 0.0
	sim.kitchen.special = "grilled_mackerel"
	var quote := sim.kitchen.quote_dish("grilled_mackerel", [_stock(sim, "mackerel", 2)] as Array[int])
	_assert(bool(quote["special"]) and absf(float(quote["perfect"]) / float(quote["raw"]) - 1.68) < 0.01, "the dish of the week pays 20% more")


func _test_pella() -> void:
	var sim := _kitchen_sim(5, 3.0)
	sim.kitchen.special = ""
	var hearts := sim.town.get_hearts("pella")
	var ids: Array[int] = [_stock(sim, "herring", 12)]
	_assert(sim.kitchen.start_reason("pan_herring", ids, "pella").contains("once"), "Pella only cooks what she has learned")
	var rough: Dictionary = sim.kitchen.start_dish("pan_herring", ids)["dish"]
	_assert(not bool(sim.kitchen.finish_dish(int(rough["id"]), 0.2)["taught"]) and not sim.kitchen.learned.has("pan_herring"), "a rough dish teaches nothing")
	_assert(is_equal_approx(sim.town.get_hearts("pella"), hearts + 0.1), "a new dish warms Pella")
	var good: Dictionary = sim.kitchen.start_dish("pan_herring", ids)["dish"]
	_assert(bool(sim.kitchen.finish_dish(int(good["id"]), 0.6)["taught"]), "a good dish teaches Pella")
	_assert(is_equal_approx(sim.town.get_hearts("pella"), hearts + 0.1), "the hearts come once per recipe")
	_assert(not bool(sim.kitchen.finish_dish(int(good["id"]), 1.0)["ok"]), "a dish is scored once")
	sim.kitchen.dishes.clear()
	var quote := sim.kitchen.quote_dish("pan_herring", ids)
	var hers: Dictionary = sim.kitchen.start_dish("pan_herring", ids, "pella")["dish"]
	_assert(is_equal_approx(float(hers["pay"]), float(quote["pella"])) and str(hers["tier"]) == "good", "Pella's dish pays her quote")
	_assert(not bool(sim.kitchen.finish_dish(int(hers["id"]), 1.0)["ok"]), "nobody else scores Pella's dish")


func _test_abandoned() -> void:
	var sim := _kitchen_sim()
	sim.kitchen.special = ""
	var ids: Array[int] = [_stock(sim, "herring", 3)]
	var quote := sim.kitchen.quote_dish("pan_herring", ids)
	sim.kitchen.start_dish("pan_herring", ids)
	# The game closes here: the save holds the pot, not the cooking.
	var copy := HarborSim.new(1)
	copy.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())) as Dictionary)
	_assert(copy.kitchen.dishes.size() == 1 and copy.home.inventory.cold_store.is_empty(), "the dish is still on the stove after a restart")
	_assert(not bool(copy.kitchen.finish_dish(int(copy.kitchen.dishes[0]["id"]), 1.0)["ok"]), "an old pot cannot be scored later")
	copy.calendar.advance()
	var before := copy.money
	copy.kitchen.tick_day()
	_assert(is_equal_approx(copy.money - before, float(quote["rough"])) and float(quote["rough"]) > float(quote["raw"]), "an abandoned dish still beats the raw fish")


## Plays a gauge the way a careful player would, or holds or never touches it.
func _play(recipe: Dictionary, assist: String, style: String, step: float = 1.0 / 60.0) -> float:
	var gauge := HeatGauge.new(recipe, {} if assist == "" else {assist: true})
	if style != "nothing" and not gauge.lit:
		gauge.press()
	var guard := 0
	while not gauge.is_done() and guard < 4000:
		guard += 1
		gauge.step(step)
		var want := gauge.heat < gauge.band_center if style == "careful" else style == "hold"
		if want != gauge.holding:
			if gauge.toggle or want:
				gauge.press()
			else:
				gauge.release()
	return gauge.score()


func _test_gauge() -> void:
	var sim := HarborSim.new(2)
	for recipe in sim.kitchen.recipes:
		var total := float(recipe["seconds"]) + HeatGauge.WARM_UP
		_assert(total >= 10.0 and total <= 20.0, "%s cooks in 10 to 20 seconds" % recipe["id"])
		for assist in ASSISTS:
			_assert(_play(recipe, assist, "careful") >= 0.9, "%s can be perfect with %s" % [recipe["id"], assist if assist != "" else "no assist"])
		_assert(_play(recipe, "", "careful", 1.0 / 20.0) >= 0.8, "%s can be perfect at 20 fps" % recipe["id"])
		_assert(_play(recipe, "", "hold") < 0.2, "%s: holding on burns it" % recipe["id"])
	var soup: Dictionary = sim.kitchen.recipes_by_id["fish_soup"]
	_assert(is_zero_approx(_play(soup, "", "nothing")), "an unlit stove cooks nothing")
	_assert(_play(soup, "auto_strike", "nothing") < 0.2, "auto start lights the stove but does not cook")
	var wide := HeatGauge.new(soup, {"wide_band": true})
	_assert(wide.band_half > HeatGauge.new(soup).band_half, "the wide band is wider")
	var toggled := HeatGauge.new(soup, {"toggle_reel": true})
	toggled.press()
	toggled.release()
	_assert(toggled.holding, "toggle keeps the heat on after letting go")
	# Red costs green, unless the assist says otherwise.
	for no_burn: bool in [false, true]:
		var gauge := HeatGauge.new(soup, {"no_snap": no_burn})
		gauge.press()
		while gauge.is_warming() or gauge.score() < 0.2:
			var up := gauge.heat < gauge.band_center
			if up != gauge.holding:
				if up:
					gauge.press()
				else:
					gauge.release()
			gauge.step(1.0 / 60.0)
		gauge.press()
		while gauge.heat < HeatGauge.BURN_LEVEL:
			gauge.step(1.0 / 60.0)
		var peak := gauge.score()
		for _i in 30:
			gauge.step(1.0 / 60.0)
		_assert(is_equal_approx(gauge.score(), peak) == no_burn, "burning costs score: %s" % str(not no_burn))


func _test_quests() -> void:
	var sim := _kitchen_sim()
	sim.quests.activate_quest("req_pella_soup_1")
	sim.quests.activate_quest("req_moen_dinner_1")
	_assert(sim.quests.is_quest_active("req_pella_soup_1") and sim.quests.is_quest_active("req_moen_dinner_1"), "both dish requests start")
	_stock(sim, "flounder", 8)
	_stock(sim, "herring", 8)
	for score: float in [0.1, 0.6, 0.9]:
		var dish: Dictionary = sim.kitchen.start_dish("fish_soup", sim.kitchen.suggest_crates("fish_soup"))["dish"]
		sim.kitchen.finish_dish(int(dish["id"]), score)
		sim.kitchen.dishes.clear()
	_assert(sim.quests.is_quest_completed("req_pella_soup_1"), "one soup fills Pella's request")
	var dinner: Dictionary = (sim.quests.get_quest_view("req_moen_dinner_1")["objectives"] as Array)[0]
	_assert(is_equal_approx(float(dinner["current"]), 2.0), "only good dishes count for the council")
	var jump := QuestJump.resolve(sim, dinner)
	_assert(bool(jump["ok"]) and str(jump["tab"]) == "kitchen", "the quest leads to the kitchen")
	var closed := HarborSim.new(4)
	_assert(not closed.quests.is_objective_reachable({"kind": "cook"}) and sim.quests.is_objective_reachable({"kind": "cook", "recipe_id": "fish_soup"}), "dish requests wait for the café")
	_assert(not sim.quests.is_objective_reachable({"kind": "cook", "recipe_id": "lantern_supper"}), "and for the recipe")


func _test_save() -> void:
	var sim := _kitchen_sim(9, 3.0)
	_stock(sim, "herring", 30)
	_stock(sim, "mackerel", 30)
	var dish: Dictionary = sim.kitchen.start_dish("pan_herring", sim.kitchen.suggest_crates("pan_herring"))["dish"]
	sim.kitchen.finish_dish(int(dish["id"]), 0.9)
	sim.tick_day()
	sim.kitchen.start_dish("pan_herring", sim.kitchen.suggest_crates("pan_herring"), "pella")
	var copy := HarborSim.new(1)
	copy.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())) as Dictionary)
	_assert(copy.kitchen.special == sim.kitchen.special and copy.kitchen.special != "", "the dish of the week survives a save")
	_assert(copy.kitchen.learned == sim.kitchen.learned and copy.kitchen.repeats("pan_herring") == 2, "what Pella learned and the week's menu survive")
	for _d in 9:
		sim.tick_day()
		copy.tick_day()
	_assert(is_equal_approx(copy.money, sim.money) and copy.kitchen.special == sim.kitchen.special, "the same money and the same next dish after loading")
	var old := HarborSim.new(8).to_dict()
	(old["modules"] as Dictionary).erase("kitchen")
	copy.from_dict(old)
	_assert(copy.kitchen.dishes.is_empty() and copy.kitchen.learned.is_empty() and copy.kitchen.special == "", "an old save loads with a clean stove")


## What a month of daily cooking adds over selling the same fish raw.
func _test_income() -> void:
	var sim := _kitchen_sim(12, 3.0)
	var extra := 0.0
	var pay := 0.0
	for _d in 28:
		for sp: String in ["herring", "mackerel", "flounder", "crab", "haddock"]:
			_stock(sim, sp, 4)
		for _pot in 2:
			var best := ""
			var top := 0.0
			for recipe in sim.kitchen.known_recipes():
				var ids := sim.kitchen.suggest_crates(str(recipe["id"]))
				if ids.is_empty():
					continue
				var quote := sim.kitchen.quote_dish(str(recipe["id"]), ids)
				if float(quote["perfect"]) - float(quote["raw"]) > top:
					top = float(quote["perfect"]) - float(quote["raw"])
					best = str(recipe["id"])
			if best == "":
				continue
			var dish: Dictionary = sim.kitchen.start_dish(best, sim.kitchen.suggest_crates(best))["dish"]
			sim.kitchen.finish_dish(int(dish["id"]), 0.9)
			extra += float(dish["pay"]) - float(dish["raw"])
			pay += float(dish["pay"])
		sim.home.inventory.cold_store.clear()
		sim.calendar.advance()
		sim.kitchen.tick_day()
		sim.market.tick_day()
	print("  two perfect dishes a day: $%.0f a day, $%.0f of it over raw fish" % [pay / 28.0, extra / 28.0])
	_assert(extra / 28.0 > 3.0 and extra / 28.0 < 60.0, "cooking is a side income")


func _test_harbor_scene() -> void:
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)
	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	hud.get_dialogue_box().finish()
	hud.set_speed(0)
	hud.get_modal().visible = false
	hud.open_panel("town")
	var town := hud.get_panel("town") as TownPanel
	town.set_tab("kitchen")
	await _frames(2)
	_assert(town.find_child("KitchenTab", true, false) != null and town.find_child("Pick_pan_herring", true, false) == null, "a closed café offers no dishes")
	_open_kitchen(sim, 1.0)
	_stock(sim, "herring", 9)
	hud.refresh()
	await _frames(2)
	_assert(town.find_child("Pick_lantern_supper", true, false) == null, "an unknown recipe cannot be picked")
	(town.find_child("Pick_pan_herring", true, false) as Button).pressed.emit()
	await _frames(2)
	_assert(town.find_child("DishPrices", true, false) != null and town.find_child("Cook_pella", true, false) == null, "the price shows before cooking")
	var plates := scene.find_child("TerraceDishes", true, false) as Node3D
	_assert(plates != null and not plates.visible, "an empty terrace table")
	(town.find_child("Cook_hand", true, false) as Button).pressed.emit()
	await _frames(3)
	var stove := hud.get_modal().find_child("CookStove", true, false) as CookStove
	_assert(stove != null and stove.has_focus() and hud.is_modal_open(), "the stove takes the keyboard")
	_assert(plates.visible, "a dish stands on the terrace")
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	root.push_input(key)
	_assert(stove.gauge.holding and stove.gauge.lit, "Space lights the stove")
	key = key.duplicate() as InputEventKey
	key.pressed = false
	root.push_input(key)
	_assert(not stove.gauge.holding and hud.get_modal().visible, "letting go cools it")
	var cafe := hud.find_child("CafeKitchen", true, false) as CafeKitchen
	_assert(cafe != null and cafe.fish.size() == 3 and root.disable_3d, "cooking happens in Pella's kitchen, with the fish from the crate")
	hud.back_from_modal()
	_assert(hud.is_modal_open() and stove.held, "Esc does not throw the dish away")
	var held_at := stove.gauge.time
	await _frames(3)
	_assert(stove.gauge.time == held_at, "the pot waits while on hold")
	var leave := hud.get_modal().find_child("LeaveStoveBtn", true, false) as Button
	_assert(leave != null and leave.focus_mode == Control.FOCUS_NONE, "the mouse can leave, Space cannot")
	key.pressed = true
	root.push_input(key)
	key = key.duplicate() as InputEventKey
	key.pressed = false
	root.push_input(key)
	_assert(not stove.held, "Space cooks on")
	stove.gauge.time = 999.0
	await _frames(3)
	var done := hud.get_modal().find_child("DishDoneBtn", true, false) as Button
	_assert(done != null and bool(sim.kitchen.dishes[0]["finished"]), "the dish is scored when time is up")
	done.pressed.emit()
	await _frames(2)
	_assert(not hud.is_modal_open() and hud.get_dialogue_box().is_active(), "Pella has a word about the first dish")
	_assert(hud.find_child("CafeKitchen", true, false) == null and not root.disable_3d, "the harbor is back")
	hud.get_dialogue_box().finish()
	sim.tick_day()
	await _frames(1)
	_assert(sim.kitchen.dishes.is_empty() and not plates.visible, "the table is clear once it is sold")
	scene.queue_free()
	await _frames(2)

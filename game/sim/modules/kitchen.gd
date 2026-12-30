class_name SimKitchen
extends SimModule
## Pella's kitchen (#111). In the reopened café, fish from the home Cold Store
## becomes a dish that sells the next day for more than the raw fish. The
## player cooks it (ui/cook_stove.gd scores it), or Pella does once the player
## has cooked that recipe well.
##
## The fish leaves the Cold Store when the pot goes on, and the dish starts out
## "rough". So a dish that is never finished, by a closed game or a walk away
## from the stove, is still served and still pays more than the raw fish.

const DATA_PATH := "res://data/recipes.json"
const PROJECT := "pella_cafe"
const BUYER := "cafe"
const COOK := "pella"
const TIERS: Array[String] = ["rough", "good", "perfect"]

var recipes: Array[Dictionary] = []
var recipes_by_id: Dictionary = {}
var rules: Dictionary = {}

## Pots on the stove: {id, recipe_id, by, tier, raw, repeat, special, pay, day}.
var dishes: Array[Dictionary] = []
## recipe_id -> dishes made, by anyone.
var cooked: Dictionary = {}
## Recipes the player has cooked well, so Pella can make them alone.
var learned: Dictionary = {}
## {recipe_id, day} for every dish of the last week.
var recent: Array[Dictionary] = []
## This week's dish that pays more, "" before the first draw.
var special: String = ""


func module_id() -> String:
	return "kitchen"


func load_data() -> void:
	SimModule.load_json_list(DATA_PATH, "recipes", recipes, recipes_by_id)
	rules = (JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH)) as Dictionary)["rules"]


# --- What there is ---

## Why nobody can cook yet, "" when the kitchen is open.
func closed_reason() -> String:
	if not sim().town.is_open(PROJECT):
		return "Restore Pella's Café first."
	return sim().market.buyer_lock_reason(BUYER)


func pots() -> int:
	return 2 if sim().town.get_hearts_int(COOK) >= int(rules["second_pot_hearts"]) else 1


func pots_free() -> int:
	return maxi(0, pots() - dishes.size())


func is_known(recipe_id: String) -> bool:
	return cooked.has(recipe_id) or sim().town.get_hearts_int(COOK) >= int((recipes_by_id[recipe_id] as Dictionary)["hearts"])


func known_recipes() -> Array[Dictionary]:
	return recipes.filter(func(r: Dictionary) -> bool: return is_known(str(r["id"])))


## How often this dish was made in the last seven days.
func repeats(recipe_id: String) -> int:
	return recent.filter(func(r: Dictionary) -> bool: return str(r["recipe_id"]) == recipe_id and _in_window(r)).size()


func days_left(dish: Dictionary) -> int:
	return maxi(0, int(dish["day"]) + int(rules["days_to_sell"]) - sim().calendar.total_days)


# --- Crates ---

## Home crates that fit one ingredient, the cheapest first: {crate, reserved}.
## Reserved crates are wanted by a quest or a contract and come last.
func crates_for(recipe_id: String, slot: int) -> Array[Dictionary]:
	var s := sim()
	var needs := s.quests.get_delivery_needs()
	var out: Array[Dictionary] = []
	for crate in s.home.inventory.cold_store:
		if crate_reason(recipe_id, slot, crate) == "":
			out.append({"crate": crate, "reserved": not s.market.match_need(crate, needs).is_empty()})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a["reserved"]) != bool(b["reserved"]):
			return bool(b["reserved"])
		return _unit_price(a["crate"] as Dictionary) < _unit_price(b["crate"] as Dictionary)
	)
	return out


## Why a crate does not go into this recipe, or "".
func crate_reason(recipe_id: String, slot: int, crate: Dictionary) -> String:
	var need: Dictionary = (recipes_by_id[recipe_id]["ingredients"] as Array)[slot]
	if not (need["species"] as Array).has(str(crate["species_id"])):
		return Loc.f("This dish needs %s.", str(need["label"]).to_lower())
	if SimMarket.GRADE_ORDER.find(str(crate["grade"])) > SimMarket.GRADE_ORDER.find(str(need["min_grade"])):
		return Loc.f("This dish needs Grade %s or better.", str(need["min_grade"]))
	if int(crate["qty"]) < int(need["qty"]):
		return Loc.f("This dish needs %d fish from one crate.", int(need["qty"]))
	return ""


func _unit_price(crate: Dictionary) -> float:
	return float(crate["base_price"]) * float(SimMarket.GRADE_MULT[str(crate["grade"])])


## The first fitting crate for every ingredient, or [] when one is missing.
func suggest_crates(recipe_id: String) -> Array[int]:
	var out: Array[int] = []
	for slot in (recipes_by_id[recipe_id]["ingredients"] as Array).size():
		var pick := -1
		for option in crates_for(recipe_id, slot):
			var id := int((option["crate"] as Dictionary)["id"])
			if not out.has(id):
				pick = id
				break
		if pick < 0:
			return []
		out.append(pick)
	return out


## What the Cold Store holds for one ingredient, for the shopping list:
## {best, need, poor}. `best` is the fullest crate of a good enough grade (a dish
## takes its fish from one crate), `poor` says the right fish is there in a low grade.
func stock_for(recipe_id: String, slot: int) -> Dictionary:
	var need: Dictionary = (recipes_by_id[recipe_id]["ingredients"] as Array)[slot]
	var best := 0
	var poor := false
	for crate in sim().home.inventory.cold_store:
		if not (need["species"] as Array).has(str(crate["species_id"])):
			continue
		if SimMarket.GRADE_ORDER.find(str(crate["grade"])) > SimMarket.GRADE_ORDER.find(str(need["min_grade"])):
			poor = true
		else:
			best = maxi(best, int(crate["qty"]))
	return {"best": best, "need": int(need["qty"]), "poor": poor}


## All the fish for this dish is in the Cold Store.
func is_ready(recipe_id: String) -> bool:
	return is_known(recipe_id) and not suggest_crates(recipe_id).is_empty()


## Where one ingredient can be caught now: {species, ground} names, or {} when
## none of its fish are in season at an open ground.
func where_to_catch(recipe_id: String, slot: int) -> Dictionary:
	var s := sim()
	var need: Dictionary = (recipes_by_id[recipe_id]["ingredients"] as Array)[slot]
	for species_id: String in need["species"] as Array:
		if s.quests.species_season_days(species_id) <= 0:
			continue
		var fish := s.species_db.get_by_id(species_id)
		for ground_id: String in fish.get("grounds", []) as Array:
			if s.home.fleet.grounds_by_id.has(ground_id) and s.home.fleet.is_ground_unlocked(ground_id):
				return {"species": str(fish["name"]), "ground": str((s.home.fleet.grounds_by_id[ground_id] as Dictionary)["name"])}
	return {}


# --- Prices ---

## What a dish from these crates pays: {ok, reason, raw, rough, good, perfect,
## pella, repeat, special}. `raw` is what the café pays for the same fish uncooked,
## `best_raw` what the best buyer does.
func quote_dish(recipe_id: String, crate_ids: Array[int]) -> Dictionary:
	var why := closed_reason()
	if why != "":
		return {"ok": false, "reason": why}
	if not recipes_by_id.has(recipe_id):
		return {"ok": false, "reason": "Unknown recipe."}
	if not is_known(recipe_id):
		return {"ok": false, "reason": Loc.f("Pella teaches this at %d heart%s.", [int(recipes_by_id[recipe_id]["hearts"]), "" if int(recipes_by_id[recipe_id]["hearts"]) == 1 else "s"])}
	var ingredients: Array = recipes_by_id[recipe_id]["ingredients"]
	if crate_ids.size() != ingredients.size():
		return {"ok": false, "reason": "Pick a crate for every ingredient."}
	var s := sim()
	var raw := 0.0
	var best := 0.0
	for slot in ingredients.size():
		var id := crate_ids[slot]
		var index := SimInventory.find_item_index(s.home.inventory.cold_store, id)
		if index < 0 or crate_ids.count(id) > 1:
			return {"ok": false, "reason": "That crate is no longer in the Cold Store."}
		var crate := s.home.inventory.cold_store[index]
		why = crate_reason(recipe_id, slot, crate)
		if why != "":
			return {"ok": false, "reason": why}
		var quote: Dictionary = s.with_harbor(SimHarbor.HOME, s.market.quote_part.bind(crate, BUYER, int((ingredients[slot] as Dictionary)["qty"])))
		if not bool(quote["ok"]):
			return quote
		raw += float(quote["net"])
		best += _best_raw(crate, int((ingredients[slot] as Dictionary)["qty"]))
	var out := {"ok": true, "reason": "", "raw": snappedf(raw, 0.01), "best_raw": snappedf(best, 0.01), "repeat": repeats(recipe_id), "special": recipe_id == special}
	for tier in TIERS:
		out[tier] = pay_for(recipe_id, raw, tier, "hand", int(out["repeat"]), bool(out["special"]))
	out["pella"] = pay_for(recipe_id, raw, "good", COOK, int(out["repeat"]), bool(out["special"]))
	return out


## What any buyer at home pays for this much of the crate, uncooked.
func _best_raw(crate: Dictionary, qty: int) -> float:
	var s := sim()
	var best := 0.0
	for buyer in s.market.buyers:
		var quote: Dictionary = s.with_harbor(SimHarbor.HOME, s.market.quote_part.bind(crate, str(buyer["id"]), qty))
		if bool(quote["ok"]):
			best = maxf(best, float(quote["net"]))
	return best


## The café's price for the fish, times the dish. Never under the raw price.
func pay_for(recipe_id: String, raw: float, tier: String, by: String, repeat: int, is_special: bool) -> float:
	var mult := float(rules["rough_mult"])
	if tier != "rough":
		mult = float(recipes_by_id[recipe_id]["mult"])
		if by == "hand":
			mult += float((rules["hand_bonus"] as Dictionary)[tier])
	mult *= pow(1.0 - float(rules["repeat_cut"]), repeat)
	if is_special:
		mult *= 1.0 + float(rules["special_bonus"])
	return snappedf(raw * maxf(float(rules["floor_mult"]), mult), 0.01)


# --- Cooking ---

## Why this dish cannot be started, or "".
func start_reason(recipe_id: String, crate_ids: Array[int], by: String) -> String:
	var quote := quote_dish(recipe_id, crate_ids)
	if not bool(quote["ok"]):
		return str(quote["reason"])
	if by == COOK and not learned.has(recipe_id):
		return "Cook it well once and Pella can make it too."
	if pots_free() == 0:
		return "The stove is full until tomorrow."
	return ""


## Puts a dish on the stove. `by` is "hand" or "pella". A dish by hand waits for
## finish_dish() and stays "rough" without it.
func start_dish(recipe_id: String, crate_ids: Array[int], by: String = "hand") -> Dictionary:
	var why := start_reason(recipe_id, crate_ids, by)
	if why != "":
		return {"ok": false, "reason": why}
	var s := sim()
	var quote := quote_dish(recipe_id, crate_ids)
	var ingredients: Array = recipes_by_id[recipe_id]["ingredients"]
	var fish := 0
	for slot in ingredients.size():
		var qty := int((ingredients[slot] as Dictionary)["qty"])
		s.home.inventory.take_fish(crate_ids[slot], qty)
		fish += qty
	var tier := "rough" if by == "hand" else "good"
	var dish := {
		"id": s.next_id(),
		"recipe_id": recipe_id,
		"by": by,
		"tier": tier,
		"raw": float(quote["raw"]),
		"repeat": int(quote["repeat"]),
		"special": bool(quote["special"]),
		"pay": float(quote["rough"] if by == "hand" else quote["pella"]),
		"day": s.calendar.total_days,
	}
	dishes.append(dish)
	recent.append({"recipe_id": recipe_id, "day": s.calendar.total_days})
	# The café has bought this fish: more of it pays less for a while.
	s.market.add_pressure(BUYER, fish)
	s.home.book("sold", float(fish))
	if not cooked.has(recipe_id):
		s.town.add_hearts(COOK, float(rules["first_dish_hearts"]))
	cooked[recipe_id] = int(cooked.get(recipe_id, 0)) + 1
	if by == COOK:
		s.quests.on_dish_cooked(recipe_id, tier)
	s.kitchen_changed.emit()
	return {"ok": true, "reason": "", "dish": dish}


## Scores a dish cooked by hand. `score` is the share of time in the green.
func finish_dish(dish_id: int, score: float) -> Dictionary:
	for dish in dishes:
		if int(dish["id"]) != dish_id or str(dish["by"]) != "hand" or bool(dish.get("finished", false)):
			continue
		var tier := tier_for(score)
		var recipe_id := str(dish["recipe_id"])
		var taught := tier != "rough" and not learned.has(recipe_id)
		# The very first dish ever gets a word from Pella.
		var first := cooked.size() == 1 and int(cooked[recipe_id]) == 1
		dish["finished"] = true
		dish["tier"] = tier
		dish["pay"] = pay_for(recipe_id, float(dish["raw"]), tier, "hand", int(dish["repeat"]), bool(dish["special"]))
		if tier != "rough":
			learned[recipe_id] = true
		sim().quests.on_dish_cooked(recipe_id, tier)
		sim().kitchen_changed.emit()
		return {"ok": true, "reason": "", "dish": dish, "taught": taught, "first": first}
	return {"ok": false, "reason": "That dish is already served."}


func tier_for(score: float) -> String:
	if score >= float(rules["perfect_at"]):
		return "perfect"
	return "good" if score >= float(rules["good_at"]) else "rough"


# --- Days ---

func tick_day() -> void:
	var s := sim()
	if closed_reason() == "" and (special == "" or s.calendar.total_days % int(rules["week_days"]) == 0):
		_draw_special()
	recent = recent.filter(_in_window)
	if dishes.is_empty():
		return
	for dish: Dictionary in dishes.duplicate():
		if days_left(dish) > 0:
			continue
		dishes.erase(dish)
		s.company.add_money(float(dish["pay"]))
		s.home.book("dishes", float(dish["pay"]))
		var reputation := float((rules["reputation"] as Dictionary)[str(dish["tier"])])
		if reputation > 0.0:
			s.company.add_reputation(reputation * s.company.reputation_room())
		s.dish_sold.emit({"recipe_id": str(dish["recipe_id"]), "name": str(recipes_by_id[dish["recipe_id"]]["name"]), "tier": str(dish["tier"]), "pay": float(dish["pay"])})
	s.kitchen_changed.emit()


## Never the same dish two weeks in a row.
func _draw_special() -> void:
	var ids: Array[String] = []
	for r in known_recipes():
		if str(r["id"]) != special:
			ids.append(str(r["id"]))
	special = ids[sim().rng.randi_range(0, ids.size() - 1)]


func _in_window(entry: Dictionary) -> bool:
	return sim().calendar.total_days - int(entry["day"]) < int(rules["repeat_days"])


# --- Save / load ---

func to_dict() -> Dictionary:
	return {
		"dishes": dishes.duplicate(true),
		"cooked": cooked.duplicate(),
		"learned": learned.keys(),
		"recent": recent.duplicate(true),
		"special": special,
	}


## Saves from before the kitchen load with a clean stove.
func from_dict(data: Dictionary) -> void:
	dishes.clear()
	for raw in SimModule.copy_dict_array(data.get("dishes", [])):
		if recipes_by_id.has(str(raw.get("recipe_id", ""))):
			raw["id"] = int(raw["id"])
			raw["repeat"] = int(raw["repeat"])
			raw["day"] = int(raw["day"])
			# Nobody stands at the stove after a load.
			raw["finished"] = true
			dishes.append(raw)
	cooked.clear()
	var made: Dictionary = data.get("cooked", {})
	for id: String in made:
		if recipes_by_id.has(id):
			cooked[id] = int(made[id])
	learned.clear()
	for id: Variant in data.get("learned", []) as Array:
		if recipes_by_id.has(str(id)):
			learned[str(id)] = true
	recent.clear()
	for raw in SimModule.copy_dict_array(data.get("recent", [])):
		recent.append({"recipe_id": str(raw["recipe_id"]), "day": int(raw["day"])})
	special = str(data.get("special", ""))
	if not recipes_by_id.has(special):
		special = ""

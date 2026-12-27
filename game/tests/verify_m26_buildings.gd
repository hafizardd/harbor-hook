extends SceneTree
## Headless verification for #245: Sales Counter, Cannery, and Boat Shed real benefits.
## Covers walk-in sales (4/day, 8/day with Clerk, oldest-first, quest/live/trophy skip,
## on/off switch, zero buyer saturation), Cannery (up to 4 crates, $10, 2d / 1d with
## Processor, 1.5x any grade, 0.25x buyer pressure, Cannery Lead perk), Boat Shed
## (20% repair discount + 2%/day berth recovery), and save/load including old saves.
## Run: godot --headless --path game -s res://tests/verify_m26_buildings.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_sales_counter()
	_test_cannery_and_perks()
	_test_boat_shed()
	_test_save_load_and_old_save()
	_test_plot_texts_no_placeholder()

	var app := root.get_node_or_null("App")
	if _failures.is_empty():
		print("M26_BUILDINGS_OK: all %d checks passed" % _checks)
		if app != null:
			app.call("quit", 0)
		else:
			quit(0)
	else:
		printerr("M26_BUILDINGS_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		for f in _failures:
			printerr(" - " + f)
		if app != null:
			app.call("quit", 1)
		else:
			quit(1)


func _new_sim(seed_val: int = 245) -> HarborSim:
	var sim := HarborSim.new(seed_val)
	sim.autosave_enabled = false
	sim.unlocks.open_all()
	sim.company.money = 50000.0
	sim.company.reputation = 4.0
	return sim


func _add_crate(sim: HarborSim, sp_id: String, qty: int, grade: String = "B", base_price: int = 10, days_in_store: int = 0, alive: bool = false, weight_kg: float = -1.0) -> Dictionary:
	var sp := sim.species_db.get_by_id(sp_id)
	var sp_name := str(sp.get("name", sp_id.capitalize()))
	var w := weight_kg if weight_kg > 0.0 else float(sp.get("base_weight_kg", 0.5)) * float(qty) * 0.85
	var crate := {
		"id": sim.next_id(),
		"species_id": sp_id,
		"species_name": sp_name,
		"qty": qty,
		"weight_kg": w,
		"grade": grade,
		"morph": "normal",
		"days_in_store": days_in_store,
		"days_until_spoil": 4,
		"base_price": base_price,
		"hand_caught": false,
		"alive": alive,
		"cost_basis": 0.0,
	}
	sim.cold_store.append(crate)
	return crate


func _test_sales_counter() -> void:
	var sim := _new_sim(101)
	sim.layout.tier = 2
	var bres := sim.layout.build_on_plot("e", "sales_counter")
	_assert(bool(bres.get("ok", false)), "can build Sales Counter on plot E")

	# Oldest crate should sell first; live and trophy crates must never be sold.
	var old_crate := _add_crate(sim, "cod", 3, "B", 10, 3, false)
	var new_crate := _add_crate(sim, "mackerel", 4, "B", 10, 0, false)
	var live_crate := _add_crate(sim, "cod", 2, "A", 20, 5, true)
	var trophy_crate := _add_crate(sim, "cod", 1, "A", 20, 5, false, 99.0) # way above base_weight_kg

	var pressure_before := sim.buyer_pressure.duplicate(true)
	var day_info := sim.tick_day()
	var walkin: Dictionary = day_info.get("walkin_sale", {}) as Dictionary
	_assert(int(walkin.get("qty", 0)) == 4, "Sales Counter sells 4 fish/day without Clerk (got %d)" % int(walkin.get("qty", 0)))
	_assert(float(walkin.get("net", 0.0)) > 0.0, "Sales Counter generates positive walk-in revenue")
	_assert(SimInventory.find_item_index(sim.cold_store, int(old_crate["id"])) < 0, "Sales Counter sells oldest crate first")
	var new_idx := SimInventory.find_item_index(sim.cold_store, int(new_crate["id"]))
	_assert(new_idx >= 0 and int(sim.cold_store[new_idx]["qty"]) == 3, "Sales Counter takes only 1 remaining fish from newer crate")
	_assert(SimInventory.find_item_index(sim.cold_store, int(live_crate["id"])) >= 0, "Sales Counter never sells live fish")
	_assert(SimInventory.find_item_index(sim.cold_store, int(trophy_crate["id"])) >= 0, "Sales Counter never sells trophy fish")
	for bid in pressure_before.keys():
		_assert(float(sim.buyer_pressure.get(bid, 0.0)) <= float(pressure_before[bid]), "Sales Counter adds zero buyer saturation")

	# On/off switch stops walk-in sales.
	sim.set_sales_counter_enabled(false)
	var day_off := sim.tick_day()
	_assert(int((day_off.get("walkin_sale", {}) as Dictionary).get("qty", 0)) == 0, "Sales Counter switch-off stops walk-in sales")

	# Clerk posted at room:sales_counter doubles quota to 8 fish/day.
	sim.set_sales_counter_enabled(true)
	sim.cold_store.clear()
	_add_crate(sim, "cod", 10, "B", 10, 1, false)
	sim.crew.hired_staff.append({"id": "clerk_test", "name": "Test Clerk", "role": "clerk", "assignment": "room:sales_counter", "wage": 5.0, "level": 1, "xp": 0, "morale": 0.9, "fatigue": 0.0, "perks": {}})
	var day_clerk := sim.tick_day()
	_assert(int((day_clerk.get("walkin_sale", {}) as Dictionary).get("qty", 0)) == 8, "Clerk at Sales Counter raises walk-in quota to 8 fish/day (got %d)" % int((day_clerk.get("walkin_sale", {}) as Dictionary).get("qty", 0)))


func _test_cannery_and_perks() -> void:
	var sim := _new_sim(202)
	sim.layout.tier = 4
	var bres := sim.layout.build_on_plot("h", "cannery")
	_assert(bool(bres.get("ok", false)), "can build Cannery on plot H")

	# 4 crates of grade D become 4 tins in 2 days for $10.
	var ids: Array[int] = []
	for _i in range(4):
		ids.append(int(_add_crate(sim, "cod", 5, "D", 10, 0).get("id", 0)))
	var money_before := sim.money
	var res := sim.start_canning(ids)
	_assert(bool(res.get("ok", false)), "start_canning accepts up to 4 crates")
	_assert(is_equal_approx(money_before - sim.money, SimInventory.CANNING_FEE), "start_canning charges $10 fee")
	_assert(sim.cold_store.is_empty() and sim.canning_batches.size() == 1, "crates moved from cold store into canning batch")
	_assert(int(sim.canning_batches[0]["days_remaining"]) == 2, "canning takes 2 days without Processor")

	sim.tick_day()
	_assert(sim.canning_batches.size() == 1 and sim.canned_stock.is_empty(), "batch still canning after 1 day")
	sim.tick_day()
	_assert(sim.canning_batches.is_empty() and sim.canned_stock.size() == 4, "batch finishes on day 2 into 4 canned tins")

	# Tins pay 1.5x regardless of original grade D and apply 0.25x buyer pressure.
	var buyer_id := str(sim.buyers[0]["id"])
	var tin_id := int(sim.canned_stock[0]["id"])
	var q_tin := sim.quote_sale(tin_id, buyer_id, false, true)
	_assert(bool(q_tin.get("ok", false)), "buyer quotes canned tins (%s)" % str(q_tin.get("reason", "")))
	_assert(is_equal_approx(float(q_tin.get("grade_mult", 0.0)), 1.50), "canned tins pay 1.5x base grade multiplier regardless of grade D")

	sim.buyer_pressure[buyer_id] = 0.0
	var sold_tin := sim.sell_item(tin_id, buyer_id, false, true)
	_assert(bool(sold_tin.get("ok", false)), "sell_item sells canned tins cleanly")
	var tin_pressure := float(sim.buyer_pressure.get(buyer_id, 0.0))
	_assert(is_equal_approx(tin_pressure, 5.0 * 0.22 * 0.25), "canned tins add 0.25x buyer pressure (got %.4f)" % tin_pressure)

	# Processor at room:cannery finishes canning in 1 day.
	sim.crew.hired_staff.append({
		"id": "proc_test", "name": "Test Proc", "role": "processor",
		"assignment": "room:cannery", "wage": 5.0, "level": 9, "xp": 0,
		"morale": 0.9, "fatigue": 0.0, "perks": {"9": "cannery_lead"},
	})
	var c5 := _add_crate(sim, "cod", 2, "C", 10, 0)
	var res2 := sim.start_canning([int(c5["id"])])
	_assert(bool(res2.get("ok", false)) and int(res2["batch"]["days_remaining"]) == 1, "Processor at Cannery cuts canning time to 1 day")

	# Cannery Lead perk adds +20% to canned tins.
	var tin2_id := int(sim.canned_stock[0]["id"])
	var q_with_perk := sim.quote_sale(tin2_id, buyer_id, false, true)
	sim.crew.hired_staff.clear()
	var q_no_perk := sim.quote_sale(tin2_id, buyer_id, false, true)
	_assert(float(q_with_perk.get("net", 0.0)) > float(q_no_perk.get("net", 0.0)) * 1.15, "Cannery Lead perk raises canned tin price by +20%%")


func _test_boat_shed() -> void:
	var sim := _new_sim(303)
	sim.fleet.boats[0]["condition"] = 50.0
	var cost_without := sim.fleet.get_repair_cost(SimFleet.DEFAULT_BOAT_ID)
	sim.layout.tier = 2
	var bres := sim.layout.build_on_plot("e", "boat_shed")
	_assert(bool(bres.get("ok", false)), "can build Boat Shed on plot E")
	var cost_with := sim.fleet.get_repair_cost(SimFleet.DEFAULT_BOAT_ID)
	_assert(cost_with < cost_without, "Boat Shed reduces repair cost by 20%% (%.0f -> %.0f)" % [cost_without, cost_with])
	_assert(is_equal_approx(cost_with, snappedf(cost_without * 0.80, 1.0)), "Boat Shed repair discount is 20%%")

	sim.tick_day()
	var cond_after := float(sim.fleet.boats[0]["condition"])
	_assert(is_equal_approx(cond_after, 52.0), "Boat Shed recovers +2%% hull condition/day at berth (got %.1f)" % cond_after)


func _test_save_load_and_old_save() -> void:
	var sim := _new_sim(404)
	sim.layout.tier = 4
	sim.layout.build_on_plot("e", "sales_counter")
	sim.layout.build_on_plot("h", "cannery")
	sim.set_sales_counter_enabled(false)
	var c := _add_crate(sim, "cod", 3, "B", 12, 0)
	sim.start_canning([int(c["id"])])
	var saved := sim.to_dict()

	var loaded := HarborSim.new()
	loaded.from_dict(saved)
	_assert(not loaded.is_sales_counter_enabled(), "save/load preserves sales_counter_enabled=false")
	_assert(loaded.canning_batches.size() == 1, "save/load preserves active canning batches")

	# Old save missing new keys defaults sales_counter_enabled to true so existing owners get the benefit immediately.
	var mods: Dictionary = saved.get("modules", {}) as Dictionary
	var old_inv: Dictionary = (mods.get("inventory", {}) as Dictionary).duplicate(true)
	old_inv.erase("sales_counter_enabled")
	old_inv.erase("canning_batches")
	old_inv.erase("canned_stock")
	old_inv.erase("crates_canned")
	mods["inventory"] = old_inv
	saved["modules"] = mods
	var old_loaded := HarborSim.new()
	old_loaded.from_dict(saved)
	_assert(old_loaded.is_sales_counter_enabled(), "old save defaults sales_counter_enabled to true")
	_assert(old_loaded.canning_batches.is_empty() and old_loaded.canned_stock.is_empty(), "old save initializes empty cannery arrays cleanly")


func _test_plot_texts_no_placeholder() -> void:
	var raw := FileAccess.get_file_as_string("res://data/plots.json")
	_assert(not raw.to_lower().contains("later update"), "plots.json has zero 'later update' placeholder texts")


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M26 BUILDINGS FAIL: " + msg)

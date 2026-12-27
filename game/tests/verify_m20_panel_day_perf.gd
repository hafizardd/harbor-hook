extends SceneTree
## M20 performance checks (#253): management panels open without a hitch,
## a new day ticks fast on a populated multi-harbor company, the sim and save
## stay deterministic, and repeated panel open/close cycles do not leak nodes.
## Run: godot --headless --path game -s res://tests/verify_m20_panel_day_perf.gd

const PANEL_IDS: Array[String] = [
	"staff", "build", "netloft", "town", "journal", "quests",
	"market", "boatshed", "trip", "branch", "aquarium",
]
const FIRST_OPEN_BUDGET_MS: float = 50.0
const TICK_DAY_BUDGET_MS: float = 16.0
const DETERMINISM_DAYS: int = 30

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_sim_determinism()
	_test_tick_day_perf()
	await _test_panels_and_nodes()
	_finish()


# --- Populated company helpers ---

func _make_company(seed_val: int) -> HarborSim:
	var sim := HarborSim.new(seed_val)
	sim.autosave_enabled = false
	sim.story.begin_new_game(false)
	_populate(sim)
	return sim


func _populate(sim: HarborSim) -> void:
	sim.autosave_enabled = false
	sim.unlocks.open_all()
	sim.debug_set_tier(4)
	sim.unlock_smoker()
	sim.unlock_bait_station()
	sim.company.money = 50000.0
	sim.company.reputation = 4.0
	sim.company.know_how = 60
	for pair: Array in [["e", "crew_mess"], ["f", "boat_shed"], ["g", "aquarium"], ["h", "training_shed"]]:
		sim.build_on_plot(str(pair[0]), str(pair[1]))
	for project: String in ["pella_cafe", "lighthouse", "slipway", "fish_market_hall", "ice_house", "festival_stage"]:
		sim.town.set_project_open(project, true)
	sim.town.add_hearts("pella", 5.0)
	sim.tackle.bait_cut = 20
	sim.tackle.bait_live = 12
	for bid: String in ["saltbridge", "kestrel_rock"]:
		sim.branches.unlock_branch(bid)

	# A busy crew and cold store at every harbor.
	_staff_harbor(sim, SimHarbor.HOME, "home")
	for bid: String in ["saltbridge", "kestrel_rock"]:
		_staff_harbor(sim, bid, bid)
		sim.branches.appoint_manager(bid, bid + "_clerk_0")
	for hid: String in [SimHarbor.HOME, "saltbridge", "kestrel_rock"]:
		var h := sim.get_harbor(hid)
		if h == null:
			continue
		for i in 4:
			h.inventory.cold_store.append(_crate(sim, _species_at(i), "A" if i % 2 == 0 else "B", 4, 2 + i))
			h.inventory.cold_store.append(_crate(sim, _species_at(i + 2), "C", 3, 4))
		for gid: Variant in h.fleet.available_grounds():
			if h.fleet.is_ground_unlocked(str(gid)):
				var res := sim.with_harbor(hid, func() -> Dictionary:
					return sim.plan_trip(str(gid), "", hid + "_skipper_0", {}, [hid + "_hand_0"], str((h.fleet.boats[0] as Dictionary)["id"]))
				) as Dictionary
				if bool(res.get("ok", false)):
					break
	var home := sim.home
	if not home.inventory.cold_store.is_empty():
		sim.start_smoking(int((home.inventory.cold_store[0] as Dictionary)["id"]))
	sim.pots.buy()
	sim.pots.set_pots("harbor_shallows", 2)


func _species_at(index: int) -> String:
	var ids: Array[String] = ["sardine", "herring", "cod", "haddock", "mackerel", "flounder"]
	return ids[index % ids.size()]


func _staff_harbor(sim: HarborSim, hid: String, prefix: String) -> void:
	var h := sim.get_harbor(hid)
	if h == null:
		return
	_hire(h, prefix + "_clerk_0", "clerk", 5)
	_hire(h, prefix + "_skipper_0", "skipper", 4)
	_hire(h, prefix + "_hand_0", "deckhand", 2)
	_hire(h, prefix + "_cook_0", "cook", 3)
	_hire(h, prefix + "_mech_0", "mechanic", 3)
	h.crew.recompute_crew_skill()


func _hire(h: SimHarbor, id: String, role: String, level: int) -> void:
	var m := {
		"id": id, "name": id.capitalize(), "role": role, "skill": 0.8, "daily_wage": 4.0, "hire_cost": 0.0,
		"level": level, "xp": SimCrew.xp_for_level(level), "morale": 0.9, "fatigue": 0.0,
		"assignment": "", "traits": [], "perks": {},
	}
	h.crew._normalize_member(m)
	h.crew.hired_staff.append(m)


func _crate(sim: HarborSim, species: String, grade: String, qty: int, days: int) -> Dictionary:
	var sp := sim.species_db.get_by_id(species)
	return {
		"id": sim.next_id(), "species_id": species, "species_name": str(sp["name"]), "qty": qty, "grade": grade,
		"weight_kg": 2.0 * qty, "base_price": float(sp["base_price"]), "source": "crew", "days_in_store": 0,
		"days_until_spoil": days, "cost_basis": 0.0,
	}


# --- Determinism ---

func _test_sim_determinism() -> void:
	var a := _make_company(4242)
	var b := _make_company(4242)
	for _day in DETERMINISM_DAYS:
		a.tick_day()
		b.tick_day()
		a.pending_event = {}
		b.pending_event = {}
	var snap_a := a.to_dict()
	var snap_b := b.to_dict()
	snap_a.erase("saved_at")
	snap_b.erase("saved_at")
	var text_a := SaveGame.to_text(snap_a)
	var text_b := SaveGame.to_text(snap_b)
	_assert(text_a == text_b, "two identical seeds produce identical snapshots after %d days" % DETERMINISM_DAYS)
	_assert(a.rng.seed == b.rng.seed and a.rng.state == b.rng.state, "RNG stays in lockstep after %d days" % DETERMINISM_DAYS)
	var reloaded := HarborSim.new(999)
	reloaded.autosave_enabled = false
	_assert(reloaded.from_dict(a.to_dict()), "determinism snapshot loads")
	var snap_r := reloaded.to_dict()
	snap_r.erase("saved_at")
	_assert(SaveGame.to_text(snap_r) == text_a, "save round-trip keeps the sim state bit for bit")
	print("PERF determinism: %d days, snapshot %.1f KB, identical=%s" % [DETERMINISM_DAYS, float(text_a.length()) / 1024.0, str(text_a == text_b)])
	_assert(a.get_harbors().size() == 3, "determinism company has three harbors")


# --- tick_day() timing ---

func _test_tick_day_perf() -> void:
	var sim := _make_company(777)
	var start_crates := 0
	var start_boats := _boat_count(sim)
	for h in sim.get_harbors():
		start_crates += h.inventory.cold_store.size()
	# Let lazy daily caches settle once, then time a month of normal days.
	sim.tick_day()
	sim.pending_event = {}
	var samples: Array[float] = []
	for _day in 20:
		var t0 := Time.get_ticks_usec()
		sim.tick_day()
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		samples.append(ms)
		sim.pending_event = {}
	var sorted: Array[float] = samples.duplicate()
	sorted.sort()
	var total := 0.0
	for ms in samples:
		total += ms
	var avg_ms: float = total / float(samples.size())
	var median_ms: float = float(sorted[samples.size() / 2])
	var max_ms: float = float(sorted[sorted.size() - 1])
	print("PERF tick_day (3 harbors, %d staff, %d boats, %d crates at start): avg %.2f ms, median %.2f ms, max %.2f ms" % [
		sim.all_staff_ids().size(), start_boats, start_crates,
		avg_ms, median_ms, max_ms,
	])
	_assert(avg_ms <= TICK_DAY_BUDGET_MS, "tick_day average %.2f ms is within %.0f ms" % [avg_ms, TICK_DAY_BUDGET_MS])
	_assert(median_ms <= TICK_DAY_BUDGET_MS, "tick_day median %.2f ms is within %.0f ms" % [median_ms, TICK_DAY_BUDGET_MS])


func _boat_count(sim: HarborSim) -> int:
	var total := 0
	for h in sim.get_harbors():
		total += h.fleet.boats.size()
	return total


# --- Panels, timing and node count ---

func _test_panels_and_nodes() -> void:
	root.size = Vector2i(1280, 720)
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	_assert(packed != null, "harbor_spike.tscn loads")
	if packed == null:
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(2)
	var sim: HarborSim = scene.get("sim") as HarborSim
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	_assert(sim != null and hud != null, "harbor scene exposes sim and HUD")
	if sim == null or hud == null:
		scene.queue_free()
		await _frames(2)
		return
	hud.set_speed(0)
	hud.guide.skip()
	_populate(sim)
	hud.refresh()
	await _frames(2)
	_clear_modals(hud)
	await _finish_warmup(hud)
	_assert(hud.is_warmup_done(), "idle warmup finishes")

	# First open must already carry the panel's content synchronously.
	for pid: String in PANEL_IDS:
		await _clear_modal_loop(hud)
		var panel := hud.get_panel(pid)
		_assert(panel != null, "%s panel exists" % pid)
		if panel == null:
			continue
		var t0 := Time.get_ticks_usec()
		hud.open_panel(pid)
		var first_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		var children := panel.content.get_child_count()
		_assert(children > 0, "%s has content synchronously on first open" % pid)
		await _frames(1)
		_close_instant(hud, pid)
		await _frames(1)
		var repeats: Array[float] = []
		for _i in 3:
			var r0 := Time.get_ticks_usec()
			hud.open_panel(pid)
			var rms := float(Time.get_ticks_usec() - r0) / 1000.0
			repeats.append(rms)
			_close_instant(hud, pid)
			await _frames(1)
		repeats.sort()
		var repeat_ms := repeats[repeats.size() / 2]
		# A state change after warmup forces a synchronous rebuild: it must also stay fast.
		panel.invalidate_cache()
		var b0 := Time.get_ticks_usec()
		hud.open_panel(pid)
		var rebuild_ms := float(Time.get_ticks_usec() - b0) / 1000.0
		_assert(panel.content.get_child_count() > 0, "%s has content synchronously after a dirty rebuild" % pid)
		_close_instant(hud, pid)
		await _frames(1)
		print("PERF panel %-8s first %.2f ms, repeat %.2f ms, rebuild %.2f ms (%d children)" % [pid, first_ms, repeat_ms, rebuild_ms, children])
		_assert(first_ms <= FIRST_OPEN_BUDGET_MS, "%s first open %.2f ms is within %.0f ms" % [pid, first_ms, FIRST_OPEN_BUDGET_MS])
		_assert(repeat_ms <= FIRST_OPEN_BUDGET_MS, "%s repeat open %.2f ms is within %.0f ms" % [pid, repeat_ms, FIRST_OPEN_BUDGET_MS])
		_assert(rebuild_ms <= FIRST_OPEN_BUDGET_MS, "%s dirty rebuild open %.2f ms is within %.0f ms" % [pid, rebuild_ms, FIRST_OPEN_BUDGET_MS])

	# Sea Chart overlay uses the same prewarm path.
	await _frames(2)
	var chart_t0 := Time.get_ticks_usec()
	hud.open_sea_chart()
	var chart_ms := float(Time.get_ticks_usec() - chart_t0) / 1000.0
	_assert(hud.is_sea_chart_open(), "Sea Chart opens")
	hud.close_sea_chart()
	await _frames(1)
	print("PERF panel %-8s first %.2f ms" % ["chart", chart_ms])
	_assert(chart_ms <= FIRST_OPEN_BUDGET_MS, "Sea Chart first open %.2f ms is within %.0f ms" % [chart_ms, FIRST_OPEN_BUDGET_MS])

	# Repeated open/close and rebuilds must not leave nodes behind.
	_close_instant(hud, hud.get_active_panel())
	await _frames(3)
	var baseline_nodes := _count_nodes(scene)
	var baseline_objects := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	for _cycle in 4:
		for pid: String in PANEL_IDS:
			hud.open_panel(pid)
			await _frames(1)
			var panel := hud.get_panel(pid)
			if panel != null:
				panel.refresh()
			await _frames(1)
			_close_instant(hud, pid)
		await _frames(2)
	await _frames(3)
	var final_nodes := _count_nodes(scene)
	var final_objects := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	print("PERF nodes: scene %d -> %d, engine node count %d -> %d" % [baseline_nodes, final_nodes, baseline_objects, final_objects])
	_assert(final_nodes <= baseline_nodes + 4, "scene node count does not grow after repeated panel cycles (%d -> %d)" % [baseline_nodes, final_nodes])
	_assert(final_objects <= baseline_objects + 16, "engine node count does not grow after repeated panel cycles (%d -> %d)" % [baseline_objects, final_objects])

	scene.queue_free()
	await _frames(3)


func _finish_warmup(hud: HarborHUD) -> void:
	for _i in 600:
		if hud.is_warmup_done():
			return
		await process_frame


func _clear_modals(hud: HarborHUD) -> void:
	if hud.is_modal_open():
		hud.get_modal().visible = false


func _clear_modal_loop(hud: HarborHUD) -> void:
	for _i in 4:
		if not hud.is_modal_open():
			return
		hud.get_modal().visible = false
		await _frames(1)


func _close_instant(hud: HarborHUD, panel_id: String) -> void:
	if panel_id == "":
		return
	var panel := hud.get_panel(panel_id)
	if panel != null and panel.visible:
		panel.close(true)
	if hud.get_active_panel() == panel_id:
		hud.close_panel()


func _count_nodes(node: Node) -> int:
	var total := 1
	for child in node.get_children():
		total += _count_nodes(child)
	return total


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		printerr("FAIL: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M20_PANEL_DAY_PERF_OK: %d checks passed" % _checks)
		root.get_node("App").call("quit", 0)
	else:
		print("M20_PANEL_DAY_PERF_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		for f in _failures:
			printerr("  - " + f)
		root.get_node("App").call("quit", 1)

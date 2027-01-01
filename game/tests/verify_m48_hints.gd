extends SceneTree
## The hints the playtest of 2027-01-01 asked for: skill points, heavy fish,
## better gear, and the first pot from the shop to the Market.

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0
var _scene: Node
var _sim: HarborSim
var _hud: HarborHUD
var _guide: HarborGuide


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


func _run() -> void:
	SaveGame.save_dir = "user://m48_saves"
	SaveGame.legacy_v1_path = "user://m48_saves/none_v1.json"
	_test_advice()
	_test_status_line()
	var settings := root.get_node("Settings")
	settings.call("set_value", "help/tips", true)
	settings.call("set_value", "help/seen_tips", "")
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(20)
	_sim = _scene.get("sim") as HarborSim
	_sim.autosave_enabled = false
	_hud = (_scene.call("get_walk") as HarborWalk).hud
	_guide = _hud.guide
	_guide.skip()
	_sim.unlocks.open_all()
	_sim.company.money = 5000.0
	_hud.set_speed(0)
	await _quiet()
	await _test_notes()
	await _test_pots()
	await _test_gear_tip()
	_scene.queue_free()
	await _frames(4)
	if _failures.is_empty():
		print("M48_HINTS_OK checks=%d" % _checks)
	else:
		print("M48_HINTS_FAILED %d of %d" % [_failures.size(), _checks])
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _quiet() -> void:
	for _i in 6:
		_hud._modal_queue.clear()
		_hud.get_modal().visible = false
		if _hud.get_cutscene_player().is_playing():
			_hud.get_cutscene_player().skip()
		_hud.get_dialogue_box().finish()
		await _frames(4)


func _tip() -> String:
	return str(_guide.current_tip().get("id", ""))


func _result(sim: HarborSim, kilos: Array, grade: String = "A") -> CatchResult:
	var r := CatchResult.new()
	for kg: float in kilos:
		r.add_hand_catch(sim.species_db.get_by_id("flounder"), {"weight_kg": kg, "handling": 0.9})
	for c in r.catches:
		c["grade"] = grade
	return r


func _test_advice() -> void:
	var sim := HarborSim.new(3)
	sim.autosave_enabled = false
	sim.unlocks.open_all()
	_assert(sim.gear.advice(_result(sim, [1.4, 1.2])) == "", "a good day needs no advice")
	_assert(sim.gear.advice(CatchResult.new()) == "", "nor does a day without a bite")
	var snapped_line := _result(sim, [1.4])
	snapped_line.line_snaps = 1
	snapped_line.lost_fish = 1
	_assert(sim.gear.advice(snapped_line).contains("Mono 12 kg") and sim.gear.advice(snapped_line).contains("$60"), "a snapped line names the next line and its price")
	var lost := _result(sim, [1.4])
	lost.lost_fish = 2
	_assert(sim.gear.advice(lost).contains("Smooth reel"), "a lost fish asks for a reel")
	_assert(sim.gear.advice(_result(sim, [1.4, 1.2], "C")).contains("grade"), "low grades ask for a better rod")
	_assert(sim.gear.advice(_result(sim, [0.3])).contains("heavier"), "small fish ask for a longer cast")
	for slot in SimGear.SLOTS:
		sim.gear.tiers[slot] = sim.gear.max_tier(slot)
	_assert(sim.gear.advice(snapped_line) == "", "the best gear has nothing left to buy")


func _test_status_line() -> void:
	var sim := HarborSim.new(4)
	sim.autosave_enabled = false
	sim.unlocks.open_all()
	sim.company.money = 500.0
	sim.tackle.bait_cut = 5
	for day in 20:
		sim.weather.set_override(sim.calendar.total_days + day, "clear")
	_assert(sim.pots.status_line() == "", "no pots, no line")
	sim.pots.buy()
	_assert(sim.pots.status_line().contains("quay"), "a new pot waits on the quay")
	var string: Dictionary = sim.pots.set_pots("harbor_shallows", 1)["string"]
	_assert(sim.pots.status_line().contains("3 days"), "a set pot counts down")
	string["set_day"] = sim.calendar.total_days - 3
	_assert(sim.pots.status_line().contains("haul in"), "a full pot asks to be hauled")
	sim.pots.haul(int(string["id"]))
	_assert(sim.pots.status_line() == "", "after the first haul the quay is no news")


func _test_notes() -> void:
	var tracker := _hud.find_child("QuestTracker", true, false) as QuestTracker
	_sim.company.owner_xp = SimAngler.xp_for_level(3)
	tracker.rebuild()
	_assert(tracker.find_child("TrackerPerk", true, false) != null, "the quest card tells about skill points")
	_sim.quests.activate_quest("ch1_09_practice")
	_sim.quests.focus_quest("ch1_09_practice")
	tracker.rebuild()
	_assert(tracker.find_child("TrackerTip", true, false) != null, "the heavy fish quest shows its hint on the card")
	_guide.on_event("perk_point")
	await _frames(20)
	_assert(_tip() == "perk_point", "the first skill point is explained (%s)" % _tip())
	_guide.confirm_tip()


func _test_pots() -> void:
	_sim.tackle.bait_cut = 5
	_sim.company.know_how = 60
	for day in 20:
		_sim.weather.set_override(_sim.calendar.total_days + day, "clear")
	(_hud.get_panel("netloft") as NetLoftPanel).set_tab("pots")
	_hud.open_panel("netloft")
	await _frames(20)
	_guide.confirm_tip()
	var panel := _hud.get_panel("netloft")
	_assert(panel.find_child("PotSteps", true, false).get_child_count() == 3, "the card says how a pot works in three steps")
	_assert(panel.find_child("PotsToChart", true, false) == null, "no way to the chart without a pot")
	(panel.find_child("BuyPot", true, false) as Button).pressed.emit()
	await _frames(20)
	_assert(_tip() == "pot_bought", "a new pot is explained (%s)" % _tip())
	var go := panel.find_child("PotsToChart", true, false) as Button
	_assert(go != null and _guide.get_target() == go, "the ring is on the way to the chart (%s)" % _guide.get_target())
	go.pressed.emit()
	await _frames(20)
	_assert(_hud.is_sea_chart_open(), "the button opens the chart")
	var one := _hud.find_child("SetPots1", true, false) as Button
	_assert(one != null and not one.disabled and _guide.get_target() == one, "then the ring is on the button that sets a pot (%s)" % _guide.get_target())
	one.pressed.emit()
	await _frames(20)
	_assert(_tip() != "pot_bought", "a set pot ends the first lesson")
	_hud.close_sea_chart()
	await _frames(20)
	_assert(_tip() == "pot_set" or _tip() == "chart", "the second lesson follows ashore (%s)" % _tip())
	if _tip() == "chart":
		_guide.confirm_tip()
		await _frames(20)
	_assert(_tip() == "pot_set", "it says when to come back (%s)" % _tip())
	_guide.confirm_tip()
	_sim.pots.strings[0]["set_day"] = _sim.calendar.total_days - 3
	_sim.pots_ready.emit({"ground_name": "Harbor Shallows", "count": 1})
	await _frames(20)
	_assert(_tip() == "pot_ready", "a ready pot is explained (%s)" % _tip())
	_guide.confirm_tip()
	_sim.pots.haul(int(_sim.pots.strings[0]["id"]))
	await _frames(20)
	_assert(_tip() == "pot_hauled", "the haul is explained (%s)" % _tip())
	_guide.confirm_tip()


func _test_gear_tip() -> void:
	_assert(bool(_guide.call("_can_buy_gear")), "the next rod is in reach")
	_guide.on_event("gear")
	await _frames(20)
	_assert(_tip() == "gear", "better gear is explained once (%s)" % _tip())
	_guide.confirm_tip()
	_sim.gear.tiers["rod"] = 2
	_assert(not bool(_guide.call("_can_buy_gear")), "a player who bought gear knows it")

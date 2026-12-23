extends SceneTree
## Dev-only: writes a mid-game save (slot 2) and a late-game save (slot 3) so a
## tester can reach later screens. Slot 1 stays free for a fresh start.
## Money, tiers and unlocks are staged, so don't judge pacing or balance on them.
## Run by `node tools/qa_play.mjs seed <session_dir>`, with that session's profile.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not OS.get_environment("APPDATA").replace("\\", "/").ends_with("/profile"):
		printerr("QA_SEED_FAILED: not a QA profile, refusing to touch real saves")
		root.get_node("App").call("quit", 1)
		return
	var mid := _harbor(2, 3500.0, 2.0, 40, "slot_2")
	_hire(mid, 2)
	mid.build_on_plot("e", "crew_mess")
	_stock(mid)
	var ok := mid.save_slot("slot_2")

	var late := _harbor(4, 60000.0, 4.5, 175, "slot_3") # late summer of year 2
	for plot: Array in [["e", "crew_mess"], ["f", "boat_shed"], ["g", "aquarium"], ["h", "training_shed"]]:
		late.build_on_plot(plot[0], plot[1])
	_hire(late, 6)
	for project: String in ["pella_cafe", "lighthouse", "ice_house"]:
		late.town.set_project_open(project, true)
	for id: String in ["saltbridge", "kestrel_rock"]:
		late.branches.unlock_branch(id)
	_stock(late)
	ok = late.save_slot("slot_3") and ok
	print("QA_SEED_OK" if ok else "QA_SEED_FAILED")
	root.get_node("App").call("quit", 0 if ok else 1)


func _harbor(tier: int, money: float, reputation: float, days: int, slot: String) -> HarborSim:
	var sim := HarborSim.new(4100 + tier)
	sim.current_slot = slot
	sim.company.player_name = "QA %s" % slot
	sim.story.begin_new_game(false)
	for i in days:
		sim.company.money = money # wages and loans must not sink the staged harbor
		sim.tick_day()
		sim.pending_event = {}
	sim.unlocks.open_all()
	sim.debug_set_tier(tier)
	sim.company.money = money
	sim.company.reputation = reputation
	sim.company.know_how = 40
	sim.unlock_smoker()
	return sim


func _hire(sim: HarborSim, count: int) -> void:
	for staff in sim.get_available_staff().slice(0, count):
		var r := sim.hire_staff(str(staff["id"]))
		if not bool(r.get("ok", false)):
			print("not hired: %s (%s)" % [staff["id"], r.get("reason", "")])


func _stock(sim: HarborSim) -> void:
	var result := CatchResult.new()
	for id: String in ["cod", "herring", "mackerel", "haddock", "pollack"]:
		result.add_catch(sim.species_db.get_by_id(id), 0.95 if id != "cod" else 0.5)
	sim.ingest_catch_result(result)

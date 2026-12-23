extends SceneTree
## Dev-only: one shot of every popup in HudModal.
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_popups.gd <out_dir> [width height]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if not args.is_empty() else "user://popups"
	root.size = Vector2i(int(args[1]), int(args[2])) if args.size() > 2 else Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(out)
	SaveGame.save_dir = "user://capture_popups_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	sim.company.money = 5000.0
	sim.inventory.discovered_species["sardine"] = true
	sim.inventory.discovered_species["mackerel"] = true
	var hired := sim.crew.hired_staff
	if hired.is_empty():
		sim.hire_staff(str(sim.crew.hiring_pool[0]["id"]))
	var m := hud.get_modal()
	var tier: Dictionary = {}
	for t: Dictionary in sim.layout.tiers:
		if str(t["id"]) == "dock":
			tier = t
	var member: Dictionary = sim.crew.hired_staff[0]
	var events: Dictionary = {}
	for ev: Dictionary in sim.events.events_pool:
		events[str(ev["id"])] = ev
	var shots: Dictionary = {
		"fishing": m.show_fishing_choice,
		"tier": m.show_tier_reveal.bind(tier, ["Plot E (West Quay Plot)", "Plot F (East Quay Plot)"]),
		"sea_day": m.show_sea_day.bind({"ground_id": "kelp_trench", "ground_name": "Kelp Trench", "bands": ["mid", "deep"], "day": 1, "total_days": 3, "deckhands": 2}),
		"trip": m.show_trip_report.bind({"ground_name": "Outer Shelf", "fish": 9, "weight_kg": 14.2, "alive": 2, "xp_gain": 24, "storm_hit": true, "lines": [
			"Landed 9 fish (14.2 kg) from Outer Shelf (Skarven).", "Weather: Windy.", "Storm hit: hull -6%, lost $12 rigging (hull & skipper cut impact 20%).",
			"Crew earned +24 XP.", "Trait revealed: Finn is Early Riser.", "Hand-caught premium: Pella's Café +15%"]}),
		"festival": m.show_festival_invite.bind(sim.events.get_festival_rivals()),
		"festival_won": m.show_festival_outcome.bind({"won": true, "rank": 1, "player_kg": 12.4, "prize": 120.0, "rep_gain": 0.5, "kh_gain": 5}),
		"year": m.show_year_review.bind({"year": 1, "money": 5230.0, "reputation": 2.4, "know_how": 31, "sales_count": 48, "discovered_species": 14, "festival_wins": 1}),
		"event": m.show_event.bind(events["crew_galley_feast"]),
		"event2": m.show_event.bind(events["crew_personal_letter"]),
		"perk": m.show_crew_perk_choice.bind(str(member["id"]), 3),
		"buyout": m.show_buyout_confirm.bind(12000.0),
		"loan": m.show_bank_loan_offer.bind({}),
		"ending": m.show_ending_modal.bind({"ending_id": "C", "title": "Northgate Bay", "subtitle": "Ending C", "votes_for": 3, "votes_against": 4, "swing_applied": true, "offers_ng_plus": true,
			"epilogue": "You signed Northgate's offer and closed the ledger. Trawlers now anchor past the breakwater while you cast in peace from Aunt Solveig's old pier.",
			"reputation": 3.4, "restoration": 6, "restoration_max": 10, "sea_health": 71.0}),
	}
	for shot: String in shots:
		m.visible = false
		await _frames(3)
		(shots[shot] as Callable).call()
		await _frames(12)
		root.get_texture().get_image().save_png(out.path_join("popup_%s.png" % shot))
		print("%s %s" % [shot, m.size])
	print("POPUPS_CAPTURE_OK")
	scene.queue_free()
	await _frames(3)
	root.get_node("App").call("quit", 0)


func _frames(n: int) -> void:
	for i in n:
		await process_frame

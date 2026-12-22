extends SceneTree
## Headless M20 fishing verification (#168, #169, #177, #170 RodModel).
## Run: godot --headless --path game -s res://tests/verify_m20_fishing.gd

const DT: float = 1.0 / 30.0

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0
var _db: SpeciesDB


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_db = SpeciesDB.new()
	_check_fight_tuning()
	_check_year1_odds_and_gear_luck()
	_check_assists()
	_check_hud_hints_and_banners()
	_check_hull_and_pier_exclusion()
	_check_rod_model()
	await _check_pier_rod_refresh()
	_finish()


func _check_fight_tuning() -> void:
	var g1 := FishAngler.gear_for(1)
	var g2 := FishAngler.gear_for(2)
	var g3 := FishAngler.gear_for(3)
	var g4 := FishAngler.gear_for(4)

	var c_nov := float(FishAngler.run_class(_db, "common", "novice", g1, 12)["landed"])
	var u_nov := float(FishAngler.run_class(_db, "uncommon", "novice", g1, 12)["landed"])
	_assert(c_nov >= 0.85, "common on T1 lands >= 85%% for novice (got %.0f%%)" % (c_nov * 100.0))
	_assert(u_nov < c_nov - 0.15, "uncommon on T1 is clearly harder than common for novice (%.0f%% vs %.0f%%)" % [u_nov * 100.0, c_nov * 100.0])

	var r_g1 := float(FishAngler.run_class(_db, "rare", "good", g1, 12)["landed"])
	var r_g2 := float(FishAngler.run_class(_db, "rare", "good", g2, 12)["landed"])
	var r_g4 := float(FishAngler.run_class(_db, "rare", "good", g4, 12)["landed"])
	_assert(r_g1 >= 0.30 and r_g1 <= 0.65, "rare on T1 is landable by good player ~35-50%% (got %.0f%%)" % (r_g1 * 100.0))
	_assert(r_g2 > r_g1 + 0.15 and r_g4 > r_g2, "rare landing rate rises with gear tier (T1 %.0f%% -> T2 %.0f%% -> T4 %.0f%%)" % [r_g1 * 100.0, r_g2 * 100.0, r_g4 * 100.0])

	var e_g1 := float(FishAngler.run_class(_db, "epic", "good", g1, 10)["landed"])
	var e_g4 := float(FishAngler.run_class(_db, "epic", "good", g4, 10)["landed"])
	var l_g1 := float(FishAngler.run_class(_db, "legendary", "good", g1, 10)["landed"])
	var l_g4 := float(FishAngler.run_class(_db, "legendary", "good", g4, 10)["landed"])
	_assert(e_g4 > e_g1 + 0.40, "epic needs gear (T1 %.0f%% -> T4 %.0f%%)" % [e_g1 * 100.0, e_g4 * 100.0])
	_assert(l_g1 <= 0.25 and l_g4 >= 0.65, "legendary needs gear (T1 %.0f%% -> T4 %.0f%%)" % [l_g1 * 100.0, l_g4 * 100.0])

	# Drag 1..5 tradeoff on rare fish (T2, average angler).
	var d1 := FishAngler.run_class(_db, "rare", "average", g2, 12, 1)
	var d3 := FishAngler.run_class(_db, "rare", "average", g2, 12, 3)
	var d5 := FishAngler.run_class(_db, "rare", "average", g2, 12, 5)
	_assert(float(d3["landed"]) > float(d1["landed"]) + 0.10, "balanced drag beats too-light drag on rare (%.0f%% vs %.0f%%)" % [float(d3["landed"]) * 100.0, float(d1["landed"]) * 100.0])
	_assert(float(d3["landed"]) > float(d5["landed"]) + 0.10, "balanced drag beats maxed drag on rare (%.0f%% vs %.0f%%)" % [float(d3["landed"]) * 100.0, float(d5["landed"]) * 100.0])
	_assert(float(d1["time"]) > float(d5["time"]), "low drag drags fights out longer than high drag (%.0fs vs %.0fs)" % [float(d1["time"]), float(d5["time"])])


func _check_year1_odds_and_gear_luck() -> void:
	var g1 := FishAngler.gear_for(1)
	var g4 := FishAngler.gear_for(4)
	_assert(is_equal_approx(float(g1["rare_luck"]), 1.0), "T1 gear rare_luck is 1.0")
	_assert(float(g4["rare_luck"]) > 2.0, "T4 gear rare_luck > 2.0 (got %.2f)" % float(g4["rare_luck"]))
	_assert(int(g1["rod_tier"]) == 1 and int(g4["rod_tier"]) == 4, "SimGear.stats exposes tier ints")

	for water: Array in [["harbor_shallows", ["shallow"]], ["outer_shelf", ["shallow", "mid"]]]:
		for season: String in ["spring", "summer", "autumn", "winter"]:
			var o1 := FishAngler.spawn_odds(_db, str(water[0]), water[1], season, g1)
			var o4 := FishAngler.spawn_odds(_db, str(water[0]), water[1], season, g4)
			_assert(float(o1["uncommon"]) >= 0.08, "%s %s T1 has uncommon odds (%.1f%%)" % [water[0], season, float(o1["uncommon"]) * 100.0])
			_assert(float(o1["rare"]) >= 0.02, "%s %s T1 has rare odds (%.1f%%)" % [water[0], season, float(o1["rare"]) * 100.0])
			_assert(float(o4["rare"]) > float(o1["rare"]) * 1.5, "%s %s T4 boosts rare odds (%.1f%% -> %.1f%%)" % [water[0], season, float(o1["rare"]) * 100.0, float(o4["rare"]) * 100.0])

	var bare := FishAngler.spawn_odds(_db, "outer_shelf", ["shallow", "mid"], "spring", g1, {})
	var jig := FishAngler.spawn_odds(_db, "outer_shelf", ["shallow", "mid"], "spring", g1, {"id": "jig"})
	_assert(float(jig["rare"]) > float(bare["rare"]), "matching lure (jig) boosts rare odds in outer_shelf spring (%.1f%% -> %.1f%%)" % [float(bare["rare"]) * 100.0, float(jig["rare"]) * 100.0])


func _check_assists() -> void:
	var g1 := FishAngler.gear_for(1)
	var plain := float(FishAngler.run_class(_db, "rare", "average", g1, 8)["landed"])
	var assisted := float(FishAngler.run_class(_db, "rare", "average", g1, 8, 0, {"no_snap": true, "wide_band": true, "slow_fish": true})["landed"])
	_assert(assisted > plain + 0.25, "fishing assists still help markedly (%.0f%% -> %.0f%%)" % [plain * 100.0, assisted * 100.0])


func _check_hud_hints_and_banners() -> void:
	var c := FishingController.new()
	root.add_child(c)
	c.set_process(false)
	c.start({"mode": "boat", "seed": 5, "season": "spring", "gear": FishAngler.gear_for(3)})
	c.tick(1.0)
	var hud := FishingHUD.new()
	root.add_child(hud)
	hud.setup(c)
	hud._refresh_lure_ui()
	_assert(hud._lure_luck_lbl.visible and hud._lure_luck_lbl.text.contains("+"), "lure card shows gear rare-luck boost (%s)" % hud._lure_luck_lbl.text)
	_assert(hud._bag_gear_lbl.visible, "tackle bag shows gear rare-luck line")

	# Contextual tip: hot_spot first in READ, then birds_ripples after shown.
	var t1 := hud.contextual_tip()
	_assert(str(t1.get("id", "")) == "hot_spot", "READ shows hot_spot tip first")
	hud._shown_tips["hot_spot"] = true
	var t2 := hud.contextual_tip()
	_assert(str(t2.get("id", "")) in ["birds_ripples", ""], "READ advances to birds_ripples after hot_spot")
	hud._shown_tips["birds_ripples"] = true
	_assert(hud.contextual_tip().is_empty(), "seen tips do not repeat forever")

	# Clue card verdict pill.
	c.discovered["mackerel"] = true
	var fish := FishAgent.new(_db.get_by_id("mackerel"), 1.0)
	fish.pos = c.aim_target + Vector3(0.0, -1.0, 0.0)
	c.pond.agents.append(fish)
	hud._refresh_clue_panel()
	_assert(hud._clue_verdict_pill.visible and hud._clue_verdict_lbl.text == "Match", "clue card highlights lure match (%s)" % hud._clue_verdict_lbl.text)
	c.select_lure(1) # jig != mackerel
	hud._refresh_clue_panel()
	_assert(hud._clue_verdict_lbl.text == "Switch", "clue card prompts Switch on wrong lure (%s)" % hud._clue_verdict_lbl.text)
	for row in hud._clue_rows:
		if (row["row"] as Control).visible:
			_assert((row["icon"] as TextureRect).texture != null, "clue row uses HudIcons texture")

	# Result turntable scaled up.
	var svc := hud._card.find_children("*", "SubViewportContainer", true, false)
	_assert(not svc.is_empty() and (svc[0] as Control).custom_minimum_size.y >= 200.0, "result card 3D turntable is enlarged")

	# Banner source of truth: LAND -> RESULT clears immediately (fish >= 1.5 kg goes to net).
	fish.weight_kg = 2.5
	c.biter = fish
	c._strike()
	c.fight.outcome = "ready"
	c._step_fight(0.0)
	_assert(c.state == FishingController.State.LAND, "2.5 kg fish enters LAND state")
	hud.show_message("Tap when the marker is in the window to net it!", "info")
	_assert(hud.banner_text() != "", "land banner shows")
	c._land_success()
	_assert(c.state == FishingController.State.RESULT and hud.banner_text() == "", "LAND -> RESULT clears stale banner immediately")

	# Expired move warning clears when an active move starts.
	c._back_to_read()
	c.biter = fish
	c._strike()
	hud.show_message("The hook is working loose. Keep the rod still!", "warn")
	_assert(hud.banner_text() != "", "move warning banner shows")
	var rng := RandomNumberGenerator.new()
	c.fight._begin_tell("jump", rng)
	hud._process(0.016)
	_assert(hud.banner_text() == "", "active callout clears expired move warning banner")

	# SUMMARY clears banner immediately.
	hud.show_message("Last stand!", "warn")
	c.finish()
	_assert(hud.banner_text() == "", "SUMMARY clears banner immediately")

	hud.queue_free()
	c.queue_free()


func _check_hull_and_pier_exclusion() -> void:
	for mode: String in ["boat", "pier"]:
		var spot: Dictionary = Fishing3D.SPOTS[mode]
		var rng := RandomNumberGenerator.new()
		rng.seed = 99 if mode == "boat" else 77
		var pond := FishPond.new()
		pond.setup(_db, {
			"region": spot["region"],
			"exclusion_rect": spot["exclusion_rect"],
			"rod_keepout_center": spot["rod_keepout_center"],
			"rod_keepout_radius": spot["rod_keepout_radius"],
			"bands": ["shallow", "mid"] if mode == "boat" else ["shallow"],
			"ground": "outer_shelf" if mode == "boat" else "harbor_shallows",
			"fish_count": 24,
			"max_depth": 4.0 if mode == "boat" else 2.0,
			"season": "spring",
		}, rng)
		var violations := 0
		for tick_i in 3600: # 120 simulated seconds
			if tick_i % 90 == 0 and not pond.agents.is_empty():
				# Force-spook a fish from ahead so fleeing drives straight toward the hull/pier.
				var victim := pond.agents[tick_i % pond.agents.size()]
				victim.flee_from(victim.pos + Vector3(0.0, 0.0, 2.0))
			pond.update(DT, {"active": false})
			for a in pond.agents:
				if a.state in [FishAgent.State.HOOKED, FishAgent.State.GONE]:
					continue
				var half := FishPond.body_half_length(a)
				if pond.is_in_keepout(a.pos, half - 0.01):
					violations += 1
				if a.pos.z - half < pond.region.position.y - 0.02:
					violations += 1
		_assert(violations == 0, "%s: zero fish (incl. body length) enter hull/pier or rod tip over 120 s (violations=%d)" % [mode, violations])

		# Hooked fish is exempt so it can be landed right up to the angler.
		if not pond.agents.is_empty():
			var h := pond.agents[0]
			pond.hook(h)
			h.pos = Vector3(spot["origin"].x, -0.5, spot["origin"].z + 0.8)
			pond.update(DT, {"active": false})
			_assert(h.pos.z < pond.region.position.y, "%s: hooked fish may approach the angler to be landed" % mode)


func _check_rod_model() -> void:
	var prev_col := Color(-1, -1, -1)
	for tier in range(1, 5):
		var rod := RodModel.build(tier, tier, tier, false)
		var meshes := rod.find_children("*", "MeshInstance3D", true, false)
		_assert(meshes.size() == 1, "RodModel T%d merges to 1 draw call (got %d)" % [tier, meshes.size()])
		var mi := meshes[0] as MeshInstance3D
		_assert(mi.mesh != null and mi.mesh.get_surface_count() == 1, "RodModel T%d has 1 surface" % tier)
		_assert(is_equal_approx((rod.get_meta("tip_local") as Vector3).y, RodModel.rod_length(tier)), "RodModel T%d tip_local matches rod_length" % tier)
		_assert(not RodModel.line_color(tier).is_equal_approx(prev_col), "RodModel T%d has distinct line color" % tier)
		prev_col = RodModel.line_color(tier)
		rod.free()

	var bendable := RodModel.build(4, 4, 4, true)
	var sm := bendable.get_meta("rod_material", null) as ShaderMaterial
	_assert(sm != null and is_equal_approx(float(sm.get_shader_parameter("use_vertex_color")), 1.0), "bendable RodModel attaches rod_bend shader with vertex color")
	bendable.free()


func _check_pier_rod_refresh() -> void:
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	var pier_rod: Node3D = scene._pier_rod
	_assert(pier_rod != null and int(pier_rod.get_meta("rod_tier", 0)) == 1, "pier angler starts with RodModel T1")
	scene.sim.gear.tiers["rod"] = 4
	scene.sim.gear.tiers["reel"] = 4
	scene.sim.gear.tiers["line"] = 4
	scene.sim.upgrades_changed.emit()
	await process_frame
	pier_rod = scene._pier_rod
	_assert(pier_rod != null and int(pier_rod.get_meta("rod_tier", 0)) == 4, "pier angler refreshes to RodModel T4 on upgrades_changed")
	_assert(int(pier_rod.get_meta("reel_tier", 0)) == 4 and int(pier_rod.get_meta("line_tier", 0)) == 4, "pier angler refreshes reel and line tiers")
	var line_mat: StandardMaterial3D = scene._fishing_line.material_override as StandardMaterial3D
	_assert(line_mat != null and line_mat.albedo_color.is_equal_approx(RodModel.line_color(4)), "pier fishing line adopts T4 line color")
	scene.queue_free()
	await process_frame


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M20 FISHING ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M20_FISHING_OK: all %d checks passed" % _checks)
	else:
		printerr("M20_FISHING_FAILED: %d failure(s)" % _failures.size())
		for f in _failures:
			printerr(" - " + f)
	var code := 0 if _failures.is_empty() else 1
	var app := root.get_node_or_null("App")
	if app != null:
		app.call("quit", code)
	else:
		quit(code)

extends SceneTree
## Verification for Issue #216: Northgate trawler silhouettes on Skarra's horizon.
## Run: godot --headless --path game -s res://tests/verify_northgate_horizon.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	var app: Node = root.get_node("App")
	_check_threat_levels()
	_check_backdrop_tiers()
	await _check_scene_integration()

	if _failures.is_empty():
		print("NORTHGATE_HORIZON_OK: all %d checks passed" % _checks)
	else:
		printerr("NORTHGATE_HORIZON_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		for f: String in _failures:
			printerr(" - " + f)
	app.quit(0 if _failures.is_empty() else 1)


func _check_threat_levels() -> void:
	_assert(SeaBackdrop.compute_northgate_level(null) == 0, "null sim returns level 0")

	var sim := HarborSim.new(2026)
	sim.story.active_chapter = "prologue"
	sim.story.chapter = "prologue"
	_set_all_stock(sim, 100.0)
	_assert(SeaBackdrop.compute_northgate_level(sim) == 0, "prologue with healthy sea returns 0")

	# Threshold at 75.0 stays 0; below 75.0 bumps to 1.
	_set_all_stock(sim, 75.0)
	_assert(SeaBackdrop.compute_northgate_level(sim) == 0, "sea_health exactly 75% stays 0")
	_set_all_stock(sim, 70.0)
	_assert(SeaBackdrop.compute_northgate_level(sim) == 1, "sea_health below 75% returns 1")

	# Healthy sea in Ch2 still returns 1.
	_set_all_stock(sim, 95.0)
	sim.story.start_chapter("ch2_active")
	_assert(SeaBackdrop.compute_northgate_level(sim) == 1, "ch2_active with healthy sea returns 1")

	# Low sea_health (< 55%) bumps even Ch1 to 2.
	var sim_low := HarborSim.new(2026)
	sim_low.story.active_chapter = "ch1_active"
	sim_low.story.chapter = "prologue"
	_set_all_stock(sim_low, 55.0)
	_assert(SeaBackdrop.compute_northgate_level(sim_low) == 1, "sea_health exactly 55% returns 1")
	_set_all_stock(sim_low, 50.0)
	_assert(SeaBackdrop.compute_northgate_level(sim_low) == 2, "sea_health below 55% returns 2")

	# Ch3+ with buyout refused returns 2.
	sim.story.refuse_buyout()
	sim.story.active_chapter = "ch3_active"
	_assert(SeaBackdrop.compute_northgate_level(sim) == 2, "ch3_active with buyout refused returns 2")
	sim.story.active_chapter = "finale_active"
	sim.story.chapter = "ch4"
	_assert(SeaBackdrop.compute_northgate_level(sim) == 2, "finale_active without buyout/ending returns 2")

	# Buyout accepted returns 3.
	var sim_buy := HarborSim.new(2026)
	sim_buy.story.buyout_accepted = true
	_set_all_stock(sim_buy, 100.0)
	_assert(SeaBackdrop.compute_northgate_level(sim_buy) == 3, "buyout accepted returns 3")

	# Ending C returns 3.
	var sim_c := HarborSim.new(2026)
	sim_c.story.ending_reached = "C"
	_set_all_stock(sim_c, 100.0)
	_assert(SeaBackdrop.compute_northgate_level(sim_c) == 3, "ending C returns 3")

	# Ending A clears Northgate back to 0 even with lowered sea health or finale chapter.
	sim.story.ending_reached = "A"
	_set_all_stock(sim, 40.0)
	_assert(SeaBackdrop.compute_northgate_level(sim) == 0, "ending A clears level back to 0")


func _check_backdrop_tiers() -> void:
	var ring: SeaBackdrop = SeaBackdrop.harbor_ring("skarra")
	_assert(ring != null, "skarra harbor_ring builds")
	if ring == null:
		return
	root.add_child(ring)

	var fleet := ring.get_node_or_null("NorthgateFleet") as Node3D
	_assert(fleet != null, "NorthgateFleet exists under Skarra DistantIslands")
	var t1 := ring.get_node_or_null("NorthgateFleet/NorthgateTier1") as MeshInstance3D
	var t2 := ring.get_node_or_null("NorthgateFleet/NorthgateTier2") as MeshInstance3D
	var t3 := ring.get_node_or_null("NorthgateFleet/NorthgateTier3") as MeshInstance3D
	_assert(t1 != null and t2 != null and t3 != null, "all 3 Northgate tier MeshInstance3Ds exist")
	if fleet != null and t1 != null and t2 != null and t3 != null:
		for ti: MeshInstance3D in [t1, t2, t3]:
			_assert(ti.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s disables shadow casting" % ti.name)
			_assert(ti.mesh != null and ti.mesh.get_surface_count() == 1, "%s has 1 batched surface" % ti.name)

		_assert(not fleet.visible, "NorthgateFleet starts hidden at level 0")
		ring.sync_northgate(1)
		_assert(fleet.visible and t1.visible and not t2.visible and not t3.visible, "level 1 shows tier 1 only")
		ring.sync_northgate(2)
		_assert(fleet.visible and t1.visible and t2.visible and not t3.visible, "level 2 shows tiers 1-2")
		ring.sync_northgate(3)
		_assert(fleet.visible and t1.visible and t2.visible and t3.visible, "level 3 shows tiers 1-3")
		ring.sync_northgate(0)
		_assert(not fleet.visible and not t1.visible and not t2.visible and not t3.visible, "level 0 hides fleet and all tiers")

		# Boat fishing hides NorthgateFleet without losing the threat level.
		var cam := Camera3D.new()
		ring.add_child(cam)
		cam.look_at_from_position(Vector3(0.0, 4.0, 0.0), Vector3(0.0, 4.0, 40.0), Vector3.UP)
		ring.sync_northgate(2)
		ring.show_for(cam, true)
		_assert(not fleet.visible, "show_for hides NorthgateFleet during boat fishing")
		ring.show_for(cam, false)
		_assert(fleet.visible and t1.visible and t2.visible and not t3.visible, "show_for restores NorthgateFleet after fishing")

	# Branch rings do not spawn Skarra's Northgate fleet.
	var sb: SeaBackdrop = SeaBackdrop.harbor_ring("saltbridge")
	_assert(sb != null and sb.get_node_or_null("NorthgateFleet") == null, "saltbridge has no NorthgateFleet")
	if sb != null:
		sb.queue_free()

	ring.queue_free()
	await _frames(2)


func _check_scene_integration() -> void:
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	_assert(packed != null, "harbor_spike.tscn loads")
	if packed == null:
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(4)

	var sim: HarborSim = scene.sim
	sim.autosave_enabled = false
	var ring := scene.get_node_or_null("HarborWorld/HarborSet/DistantIslands") as SeaBackdrop
	var fleet := ring.get_node_or_null("NorthgateFleet") as Node3D if ring != null else null
	var t1 := fleet.get_node_or_null("NorthgateTier1") as MeshInstance3D if fleet != null else null
	var t2 := fleet.get_node_or_null("NorthgateTier2") as MeshInstance3D if fleet != null else null
	var t3 := fleet.get_node_or_null("NorthgateTier3") as MeshInstance3D if fleet != null else null
	_assert(ring != null and fleet != null and t1 != null and t2 != null and t3 != null, "harbor_spike exposes Skarra NorthgateFleet")
	if fleet != null and t1 != null and t2 != null and t3 != null:
		_assert(not fleet.visible, "fresh harbor starts with NorthgateFleet hidden")

		# Chapter 2 shows tier 1.
		sim.story.start_chapter("ch2_active")
		await _frames(2)
		_assert(fleet.visible and t1.visible and not t2.visible and not t3.visible, "ch2_active updates scene fleet to level 1")

		# Chapter 3 shows tiers 1-2.
		sim.story.active_chapter = "ch3_active"
		sim.chapter_changed.emit("ch2")
		await _frames(2)
		_assert(fleet.visible and t1.visible and t2.visible and not t3.visible, "ch3_active updates scene fleet to level 2")

		# Buyout / Ending C shows tiers 1-3.
		sim.story.accept_buyout()
		await _frames(2)
		_assert(fleet.visible and t1.visible and t2.visible and t3.visible, "accept_buyout updates scene fleet to level 3")

		# Ending A clears back to 0.
		sim.story.buyout_accepted = false
		sim.story.ending_reached = "A"
		sim.ending_triggered.emit({"ending_id": "A"})
		await _frames(2)
		_assert(not fleet.visible, "ending A clears scene NorthgateFleet")

		# Day advance reacts to dropped sea_health without changing chapter.
		sim.story.ending_reached = ""
		sim.story.active_chapter = "ch1_active"
		sim.story.chapter = "prologue"
		_set_all_stock(sim, 50.0)
		sim.day_advanced.emit({})
		await _frames(2)
		_assert(fleet.visible and t1.visible and t2.visible and not t3.visible, "day_advanced updates scene fleet from sea_health")

	scene.queue_free()
	await _frames(3)


func _set_all_stock(sim: HarborSim, value: float) -> void:
	sim.ecology.ensure_initialized()
	for gid: Variant in sim.ecology.stock.keys():
		var gmap: Dictionary = sim.ecology.stock[gid] as Dictionary
		for sp_id: Variant in gmap.keys():
			gmap[sp_id] = value


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("NORTHGATE HORIZON ASSERT FAILED: " + msg)

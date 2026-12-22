extends SceneTree
## Headless M17 Animation & UI Motion verification (#96, #97, #98, #99, #100).
## Run: godot_console --headless --path game -s res://tests/verify_m17_anim.gd

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	await _test_character_animator()
	await _test_fishing_anims_library()
	await _test_harbor_world_and_ui_motion()
	_finish()


# --- #96: CharacterAnimator state machine, idle variety, LOD ---

func _test_character_animator() -> void:
	var model := HarborArt.model("mini-characters", "character-worker", 1.6)
	root.add_child(model)
	await _frames(2)
	var anim := CharacterAnimator.attach(model, 96)
	_assert(anim != null, "CharacterAnimator attaches to Kenney mini-character")
	if anim == null:
		model.queue_free()
		return
	_assert(anim.anim_tree != null and anim.anim_tree.active, "AnimationTree is created and active")
	_assert(anim.state_machine != null, "AnimationNodeStateMachine is built")
	for st in ["Idle", "Walk", "Sprint", "Carry", "Work", "Sit", "Celebrate", "Sad", "Drive", "HoldRod"]:
		_assert(anim.has_state(st), "CharacterAnimator registers PLAN 13.1 state '%s'" % st)
		anim.set_state(st)
		_assert(anim.current_state() == st, "CharacterAnimator transitions to '%s' (got '%s')" % [st, anim.current_state()])

	# Idle variety
	anim.set_state("Idle", true)
	var variety_hits: Array[String] = []
	anim.idle_variety_played.connect(func(kind: String) -> void: variety_hits.append(kind))
	anim.force_idle_variety()
	_assert(anim.idle_variety_count >= 1 and not variety_hits.is_empty(), "Idle variety triggers in Idle state")

	# Distance LOD
	anim.set_state("Walk", true)
	_assert(anim.update_lod_for_distance(8.0) == 0, "Near distance uses LOD 0")
	_assert(anim.update_lod_for_distance(22.0) == 1, "Mid distance uses LOD 1")
	_assert(anim.update_lod_for_distance(36.0) == 2, "Far distance uses LOD 2")
	_assert(anim.current_state() == "Idle", "Distant LOD 2 drops character to Idle")
	_assert(anim.update_lod_for_distance(8.0) == 0, "Returning close restores LOD 0")
	_assert(anim.current_state() == "Walk", "Returning close restores desired state Walk")

	# Bone attachment
	var prop := Node3D.new()
	prop.name = "TestCrateProp"
	var att := anim.attach_prop_to_bone(prop, "arm-right")
	_assert(att != null and att.bone_name == "arm-right", "Prop attaches to arm-right BoneAttachment3D")
	_assert(prop.get_parent() == att, "Crate prop is parented under BoneAttachment3D")

	# One-shot return
	anim.set_state("Work", true)
	anim.trigger_oneshot("Celebrate", "Work", 4.0)
	_assert(anim.current_state() == "Celebrate", "One-shot Celebrate enters Celebrate")

	model.queue_free()
	await _frames(2)


# --- #97: Fishing animations AnimationLibrary & retargeting across all 3 looks ---

func _test_fishing_anims_library() -> void:
	var lib := load("res://assets/animations/fishing_anims.tres") as AnimationLibrary
	_assert(lib != null, "fishing_anims.tres loads as AnimationLibrary")
	if lib == null:
		return
	for clip in ["fish_hold_rod", "fish_cast", "fish_reel", "fish_net", "fish_gaff"]:
		_assert(lib.has_animation(StringName(clip)), "fishing_anims.tres contains '%s'" % clip)

	# Verify retargeting works on all 3 player looks (different root/skeleton names!)
	for look_model in ["character-worker", "character-female-c", "character-male-c"]:
		var m := HarborArt.model("mini-characters", look_model, 1.75)
		root.add_child(m)
		await _frames(1)
		var ca := CharacterAnimator.attach(m, 97)
		var ok := ca.mount_library("fishing", lib, FishingView.FISHING_STATE_MAP)
		_assert(ok, "Fishing AnimationLibrary mounts cleanly on %s" % look_model)
		for st in ["FishHoldRod", "FishCast", "FishReel", "FishNet", "FishGaff"]:
			_assert(ca.has_state(st), "%s exposes fishing state '%s'" % [look_model, st])
		m.queue_free()
	await _frames(2)


# --- #98, #99, #100: Diorama crate hauling, world animations, UI motion & reduce_motion ---

func _test_harbor_world_and_ui_motion() -> void:
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	_assert(packed != null, "harbor_spike.tscn loads")
	if packed == null:
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(4)

	var sim: HarborSim = scene.sim
	var world := scene.get_node("HarborWorld") as Node3D
	var hset := world.get_node("HarborSet") as HarborSet
	var diorama := world.get_node("HarborDiorama") as HarborDiorama
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	var settings := root.get_node("Settings")

	# #98: Hire crew, land catch, verify bone-attached crate + haul dispatch
	sim.company.money = 50000.0
	sim.company.reputation = 4.0
	sim.hire_staff("mira_solis")
	sim.hire_staff("tomas_reed")
	await _frames(4)
	_assert(diorama.get_staff_actor_count() >= 2, "Hired staff spawn in diorama")
	var anim0 := diorama.get_staff_animator(0)
	_assert(anim0 != null, "Staff actor owns a CharacterAnimator")
	_assert(anim0.get_bone_attachment("arm-right") != null, "Staff carried crate attaches to arm-right bone")

	var catch_res := CatchResult.new()
	catch_res.add_catch(sim.species_db.get_by_id("cod"), 0.92, true)
	sim.ingest_catch_result(catch_res)
	await _frames(3)
	_assert(diorama.get_hauling_staff_count() >= 1, "Landing a catch dispatches ashore staff to haul crates to Cold Store")

	# #99: World animation pass
	_assert(diorama.get_mooring_rope() != null and diorama.get_mooring_rope().visible, "Mooring rope is visible when boat is berthed")
	_assert(diorama.get_boat_wake() != null, "Boat wake mesh exists")
	_assert(hset.get_crane_count() == 2, "HarborSet animates both Tier 2 and Tier 4 swinging cranes")
	_assert(hset.find_child("LaundryLine", true, false) != null, "Wind-driven laundry line exists")
	_assert(diorama.find_child("NetRack", true, false) != null, "Wind-driven Net Loft net exists")

	# Tier 3+ quay cargo cart
	sim.debug_set_tier(4)
	await _frames(4)
	_assert(diorama.get_quay_cart() != null and diorama.get_quay_cart().visible, "Quay cargo cart is visible at Tier 3+")

	# Gull fish-stealing gag
	var stole_hits: Array[Vector3] = []
	hset.gull_stole_fish.connect(func(p: Vector3) -> void: stole_hits.append(p))
	var triggered := hset.trigger_gull_steal()
	_assert(triggered, "trigger_gull_steal() initiates gull swoop")
	var states := hset.get_gull_states()
	_assert(states.has("steal_dive"), "Gull enters steal_dive state")

	# Lighthouse beam & flare at night
	scene._apply_day_night(true)
	await _frames(3)
	var flare := hset.find_child("LampFlare", true, false) as Node3D
	_assert(flare != null and flare.visible, "Lighthouse warm flare lights up at night")
	scene._apply_day_night(false)

	# Construction hammering workers
	sim.debug_set_tier(1)
	sim.company.money = 50000.0
	sim.company.reputation = 4.0
	var upg: Dictionary = sim.start_tier_upgrade()
	_assert(bool(upg.get("ok", false)), "Tier upgrade starts construction site")
	await _frames(3)
	var csite := diorama.find_child("ConstructionSite", true, false) as Node3D
	_assert(csite != null and csite.visible, "Construction site appears")
	_assert(csite.find_child("BuilderHammer", true, false) != null, "Construction workers hold bone-attached hammers")

	# #100: UI motion pass + reduce_motion setting
	var motion := hud.get_motion()
	_assert(motion != null, "HarborHUD owns HudMotion overlay")
	var was_rm: bool = bool(settings.call("is_reduce_motion"))
	settings.call("set_reduce_motion", false, false)

	# Sale -> coin fly-to-counter
	var coins_before := motion.coins_spawned
	var cid := int(sim.cold_store[0]["id"])
	sim.sell_item(cid, "wholesaler", false)
	await _frames(2)
	_assert(motion.coins_spawned > coins_before, "Sale triggers coin fly-to-counter chips")

	# Spoil -> crate grade flip
	var flips_before := motion.flips_played
	motion.play_grade_flip("A", "B", "Atlantic Cod", null)
	_assert(motion.flips_played == flips_before + 1, "Grade flip plays on spoil")

	# Quest banner animation
	var banners_before := motion.banners_animated
	hud.show_completion_banner("Quest Complete", "+$50")
	_assert(motion.banners_animated == banners_before + 1, "Quest banner animates through HudMotion")

	# Level-up burst on crew portrait
	var bursts_before := motion.bursts_played
	hud.open_panel("staff")
	await _frames(2)
	sim.crew_level_up.emit({"staff_id": "mira_solis", "name": "Mira Solis", "new_level": 2, "perk_choices": []})
	await _frames(3)
	_assert(motion.bursts_played > bursts_before, "Crew level-up triggers golden burst on portrait")

	# Fish Journal 3D turntable on species page
	hud.open_panel("journal")
	await _frames(2)
	var jpanel := hud.get_panel("journal") as FishJournalPanel
	jpanel.select_species("cod")
	await _frames(3)
	_assert(jpanel.get_detail_turntable() != null, "Discovered Fish Journal species page shows 3D fish turntable")

	# Reduce motion suppresses flying coins and round-trips through Settings
	settings.call("set_reduce_motion", true, false)
	var test_cfg := "user://test_m17_rm.cfg"
	_assert(bool(settings.call("save_settings", test_cfg)), "Settings saves reduce_motion")
	settings.call("set_reduce_motion", false, false)
	_assert(bool(settings.call("load_settings", test_cfg)), "Settings loads reduce_motion")
	_assert(bool(settings.call("is_reduce_motion")), "reduce_motion round-trips cleanly")
	var c_rm := motion.coins_spawned
	motion.play_coin_fly(Vector2(200, 200), hud, 50.0)
	_assert(motion.coins_spawned == c_rm, "reduce_motion suppresses coin fly particles")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_cfg))
	settings.call("load_settings")
	settings.call("set_reduce_motion", was_rm, false)

	# Fishing view: verify angler animator & clips run cleanly
	var fishing := scene.get_node("HarborWorld/Fishing3D") as Fishing3D
	fishing.begin(scene.fishing_config())
	await _frames(3)
	var f_anim := fishing.view.get_angler_animator()
	_assert(f_anim != null and f_anim.has_state("FishCast") and f_anim.has_state("FishReel") and f_anim.has_state("FishNet") and f_anim.has_state("FishGaff"),
		"FishingView mounts all fishing clips onto angler CharacterAnimator")
	fishing.end()

	hud.close_panel()
	scene.queue_free()
	await _frames(4)
	root.get_node("App").call("clear_caches")
	await _frames(2)


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M17 ANIM ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M17_ANIM_OK: all %d checks passed" % _checks)
		quit(0)
	else:
		printerr("M17_ANIM_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		for f in _failures:
			printerr(" - " + f)
		quit(1)

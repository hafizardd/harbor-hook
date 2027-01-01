class_name HarborDiorama
extends Node3D
## M3 Live Diorama controller (visual overhaul):
## Cold Store cut-away building with live grade-tagged crates, brick Smokehouse with chimney smoke
## and ember glow, Net Loft shelter, fishing boat departure/return + berth chip, animated staff
## (CC0 Kenney Mini Characters) walking/carrying between stations on a navigation mesh, floating
## world popups, hover labels, and 3D click-to-open hitboxes synced with HarborSim.
## M11 adds plot-driven starter rooms, tier construction sites, HarborSet tier/town sync and
## cut-away rooms for the new harbor buildings on plots E-H.

signal object_clicked(action: String)

const TEX_DIR := "res://assets/textures/"
const GRADE_COLORS := {
	"A": Color(0.24, 0.66, 0.44),
	"B": Color(0.90, 0.72, 0.24),
	"C": Color(0.90, 0.46, 0.20),
	"D": Color(0.80, 0.26, 0.24),
}
const STAFF_SCALE := 1.6
const HOVER_TEXT := {
	"OfficeHitbox": "Harbor Office\nPlan a trip",
	"ColdStoreHitbox": "Cold Store\nCrates & smoker",
	"SmokerHitbox": "Smokehouse\nBuild & smoke",
	"NetLoftHitbox": "Net Loft\nUpgrades",
	"OwnerHitbox": "You\nGo fishing",
	"BoatHitbox": "Fishing boat\nPlan a trip",
}
const STARTER_PLOTS: Array[String] = ["a", "b", "c", "d"]
const ROOM_HOVER_TEXT := {
	"bait_station": "Bait Station\nNet Loft",
	"crew_mess": "Crew Mess\nHarbor board",
	"training_shed": "Training Shed\nHarbor board",
	"sales_counter": "Sales Counter\nMarket & Sell",
	"boat_shed": "Boat Shed\nBoat parts",
	"aquarium": "Aquarium\nTanks & trophies",
	"cannery": "Cannery\nHarbor board",
}
const ROOM_ACTION := {
	"sales_counter": "market",
	"boat_shed": "boatshed",
	"bait_station": "netloft",
	"aquarium": "aquarium",
}
## Clear quay spots for the tier works, chosen off the plot footprints, gangway,
## town lane, cranes and the town restoration project spots.
const CONSTRUCTION_SPOTS := {
	2: Vector3(-2.95, 1.15, -6.4),
	3: Vector3(9.65, 1.15, -7.55),
	4: Vector3(9.9, 1.15, -7.55),
}
## Compact footprint (x width, z depth) of the tier works, kept clear of the plots.
const CONSTRUCTION_FOOTPRINT := Vector2(1.8, 1.86)
const NAV_CELL := 0.25
const NAV_OBSTACLE_MARGIN := 0.12
const NAV_PIER_Y := 0.92
const NAV_FINGER_Y := 0.82
const NAV_QUAY_Y := 1.16
## Free pots stand in the net loft's shade; their buoys float west of the pier.
const POT_STACK := Vector3(-3.55, 0.99, 1.75)
const POT_BUOYS: Array[Vector3] = [
	Vector3(-9.6, 0.05, 3.6), Vector3(-10.9, 0.05, 5.4), Vector3(-9.3, 0.05, 6.6),
	Vector3(-11.6, 0.05, 2.8), Vector3(-10.7, 0.05, 7.8), Vector3(-12.4, 0.05, 4.6),
]
const STAFF_SPEED := 1.15
const STAFF_SPRINT_SPEED := 1.55
const MOORING_BOLLARD := Vector3(-4.6, 1.15, 3.95)
const RECORD_BOARD_POS := Vector3(0.75, 0.90, -3.95)
const CAFE_LANE_POS := Vector3(-3.7, NAV_QUAY_Y, -9.1)
const CAFE_LANE_YAW := PI

var sim: HarborSim
var time_of_day: TimeOfDay
var _boat_pivot: Node3D
var _crates_root: Node3D
var _staff_root: Node3D
var _smoker_built_group: Node3D
var _smoker_unbuilt_group: Node3D
var _smoke: CPUParticles3D
var _ember_light: OmniLight3D
var _ember_mat: StandardMaterial3D
var office_room: CutawayRoom # built by the host, which also owns the pier it stands on
var _net_loft_upgrade_node: Node3D
var _net_loft_first_node: Node3D
var _net_loft_xf: Transform3D = Transform3D.IDENTITY
var _berth_chip: Label3D
var _labels: WorldLabels
var _dressing: UpgradeDressing
var _pots: PotDressing
var _record_board: RecordBoard
var _primary_boat_model: BoatModel
var _primary_hull_id: String = "skiff"
var _staff_actors: Array[Dictionary] = []
var _staff_signature: String = ""
var _held_staff: String = "" # talking to the player
var _cold_room: CutawayRoom
var _plot_rooms: Dictionary = {} # plot id -> CutawayRoom
var _hovered: String = ""
var _hitboxes: Dictionary = {} # name -> StaticBody3D
var _last_crate_count: int = 0
var _stale_crate_count: int = 0
var _has_d_grade: bool = false
var _hanging_fish: Array[Node3D] = []
var _harbor_set: HarborSet
var _last_tier: int = 0
var _town_signature: String = ""
var _construction_site: Node3D
var _construction_label: Label3D
var _construction_workers: Array[Dictionary] = []
var _construction_particles: CPUParticles3D
var _construction_visible: bool = false
var _nav_region: NavigationRegion3D
var _nav_signature: String = ""
var _walk_map: WalkMap
var _low_fx: bool = false

var _berth_pos: Vector3 = BERTH_SPOTS[0]
var _sea_pos: Vector3 = SEA_SPOTS[0]
var _boat_target_pos: Vector3 = BERTH_SPOTS[0]
var _boat_wake: MeshInstance3D
var _boat_wake_mat: StandardMaterial3D
var _mooring_rope: MeshInstance3D
var _net_rack_mat: ShaderMaterial
var _quay_cart: Node3D
var _wave_mult: float = 1.0
var _haul_queue: Array[Dictionary] = [] # queued {grade, dest} crate hauls from berth
var _last_haul_destinations: Array[String] = []
var _fleet_root: Node3D
var _extra_boats: Dictionary = {} # boat_id -> {node, model, chip, hitbox, berth_pos, sea_pos, target_pos, phase, hull, wake, wake_mat}
var _time: float = 0.0
var _work_time: float = 0.0 # like _time, but stops while the harbor is paused
var _paused: bool = false

## Spaced so even four trawlers with T3 fenders clear each other, the pier,
## the finger pier, the berth 4 pontoon, the breakwater and the ferry pier.
const BERTH_SPOTS: Array[Vector3] = [
	Vector3(-2.6, 0.15, 6.2),
	Vector3(-6.2, 0.15, 9.9),
	Vector3(2.4, 0.15, 10.2),
	Vector3(9.6, 0.15, 11.5),
]
const SEA_SPOTS: Array[Vector3] = [
	Vector3(-4.0, 0.15, 17.0),
	Vector3(-7.0, 0.15, 22.0),
	Vector3(3.2, 0.15, 19.0),
	Vector3(10.5, 0.15, 19.5),
]


func setup(p_sim: HarborSim, boat_pivot: Node3D, p_time_of_day: TimeOfDay = null) -> void:
	sim = p_sim
	_boat_pivot = boat_pivot
	time_of_day = p_time_of_day
	_low_fx = _low_effects()
	var parent := get_parent()
	if parent != null:
		_harbor_set = parent.get_node_or_null("HarborSet") as HarborSet
	_labels = WorldLabels.new()
	add_child(_labels)
	_dressing = UpgradeDressing.new()
	add_child(_dressing)
	if _boat_pivot != null:
		_boat_pivot.position = _berth_pos
		_ensure_primary_boat_model(false)
	_build_rooms()
	_build_boat_fx()
	_build_quay_cart()
	_pots = PotDressing.new()
	add_child(_pots)
	_pots.setup(Transform3D(Basis.IDENTITY, POT_STACK), POT_BUOYS)
	_build_construction_site()
	_build_nav_region()
	_build_berth_chip()
	_build_click_hitboxes()
	_build_record_board()
	_build_hover_label()

	sim.day_advanced.connect(func(_i: Dictionary) -> void: sync_all())
	sim.trip_updated.connect(func(_t: Dictionary) -> void:
		sync_boat_and_chip()
		sync_staff_visibility()
	)
	sim.catch_landed.connect(func(c: Array[Dictionary]) -> void:
		if not is_live():
			return
		sync_crates()
		if _record_board != null:
			_record_board.sync()
		_queue_crate_hauls(c)
		HarborArt.popup(self, _berth_pos + Vector3(0.0, 2.6, -1.0), Loc.f("+%d crate%s", [c.size(), "" if c.size() == 1 else "s"]), Color(0.62, 0.88, 1.0))
	)
	sim.spoil_occurred.connect(func(ev: Array[Dictionary]) -> void:
		if not is_live():
			return
		sync_crates()
		if not ev.is_empty():
			_emote_ashore_staff("Sad")
			HarborArt.popup(self, _cold_popup_pos(), "Spoiling!", Color(1.0, 0.62, 0.32))
	)
	sim.sale_completed.connect(func(r: Dictionary) -> void:
		if not is_live():
			return
		sync_crates()
		if float(r.get("net", 0.0)) >= 25.0:
			_emote_ashore_staff("Celebrate")
		HarborArt.popup(self, _cold_popup_pos(), "+" + Money.text(float(r.get("net", 0.0))), Color(1.0, 0.86, 0.36))
		if _cold_room != null:
			HarborArt.bounce(_cold_room, 0.05)
	)
	sim.staff_changed.connect(func(_h: Array[Dictionary]) -> void: sync_staff())
	sim.fleet_changed.connect(func() -> void: sync_fleet_boats())
	sim.pots_changed.connect(sync_pots)
	sim.kitchen_changed.connect(sync_kitchen)
	sim.upgrades_changed.connect(func() -> void: sync_upgrades())
	if sim.town != null:
		sim.town_changed.connect(func(project_id: String, open: bool) -> void:
			if _harbor_set != null:
				_harbor_set.set_project_open(project_id, open)
			_town_signature = _compute_town_signature()
		)
	if sim.aquarium != null:
		sim.aquarium_updated.connect(sync_aquarium_display)

	sync_all()
	if _dressing != null:
		_dressing.mark_primed()


## False while a branch harbor is on screen: the sim's crew, boats and crates
## are then the branch's, so nothing here may sync (sync_all on return).
func is_live() -> bool:
	return sim != null and sim.is_home_view()


func set_weather_wind(wind_vec: Vector2, wave_height: float = 0.07) -> void:
	_wave_mult = clampf(wave_height / 0.07, 0.65, 2.6)
	var speed := clampf(wind_vec.length(), 0.2, 3.5)
	if _net_rack_mat != null:
		_net_rack_mat.set_shader_parameter("wind_strength", speed)
		_net_rack_mat.set_shader_parameter("wind_dir", wind_vec.normalized() if wind_vec.length_squared() > 0.001 else Vector2(1.0, 0.0))
	if _smoke == null:
		return
	_smoke.direction = Vector3(0.2 + wind_vec.x * 0.42, 0.92, wind_vec.y * 0.42).normalized()
	_smoke.gravity = Vector3(wind_vec.x * 0.32, 0.14, wind_vec.y * 0.28)
	_smoke.initial_velocity_min = 0.5 + speed * 0.18
	_smoke.initial_velocity_max = 0.8 + speed * 0.28


func sync_aquarium_display() -> void:
	if sim == null or sim.aquarium == null:
		return
	var aq_room: CutawayRoom = null
	for pid: Variant in _plot_rooms:
		var r: CutawayRoom = _plot_rooms[pid] as CutawayRoom
		if r != null and is_instance_valid(r) and r.room_kind == "aquarium":
			aq_room = r
			break
	if aq_room == null:
		return
	var holder := aq_room.get_node_or_null("LiveTankFish") as Node3D
	if holder == null:
		holder = Node3D.new()
		holder.name = "LiveTankFish"
		aq_room.add_child(holder)
	for child in holder.get_children():
		holder.remove_child(child)
		child.queue_free()
	var settings_node := get_node_or_null("/root/Settings")
	var low_fx := settings_node != null and settings_node.has_method("is_low_effects") and bool(settings_node.call("is_low_effects"))
	var shown := 0
	for t: Dictionary in sim.aquarium.tanks:
		if t.is_empty() or shown >= 6:
			continue
		var sp := sim.species_db.get_by_id(str(t.get("species_id", "")))
		if sp.is_empty():
			continue
		var morph := str(t.get("morph", "normal"))
		var mesh: ArrayMesh = FishMeshBuilder.mesh_for(sp, morph)
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "TankFish_%d" % shown
		mi.mesh = mesh
		var sm := FishMaterials.swim_material(sp, morph, float(shown) * 1.1, low_fx)
		sm.set_shader_parameter("swim_speed", 2.6 + float(shown) * 0.25)
		sm.set_shader_parameter("swim_amp", minf(FishMaterials.swim_amp_for(sp), 0.06))
		mi.material_override = sm
		mi.scale = Vector3.ONE * 0.42
		var fx := -0.75 + float(shown % 3) * 0.72
		var fy := 0.92 + float(shown / 3) * 0.42
		var fz := -0.34 + (-0.18 if (shown % 2 == 0) else 0.16)
		mi.position = Vector3(fx, fy, fz)
		mi.rotation.y = PI * 0.5 if (shown % 2 == 0) else -PI * 0.5
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
		shown += 1


## Pause (#134): crew, boats, the cart and the builders hold still. The sea and
## everything floating on it keep moving, so a paused harbor still looks alive.
func set_paused(on: bool) -> void:
	_paused = on
	for figure in _staff_actors + _construction_workers:
		var anim := figure["anim"] as CharacterAnimator
		if anim != null:
			anim.set_frozen(on)


func _process(real_delta: float) -> void:
	var delta := WorldTime.scaled(real_delta)
	_time += delta
	var work_delta := 0.0 if _paused else delta
	_work_time += work_delta

	# Boat glides between berth and sea, turning to face its heading, bobbing on the swell,
	# leaving a wake trail while underway and pulling its mooring rope taut while berthed.
	if _boat_pivot != null:
		var target := _boat_target_pos
		target.y = 0.15 + sin(_time * 1.9) * 0.08 * _wave_mult
		var prev := _boat_pivot.position
		_boat_pivot.position = _glide(prev, target, 1.2, delta, work_delta)
		var vel := _boat_pivot.position - prev
		vel.y = 0.0
		var speed := vel.length() / maxf(delta, 0.0001)
		var heading := 0.0
		if vel.length() > 0.004:
			heading = atan2(vel.x, vel.z) - PI * 0.5
		_boat_pivot.rotation.y = lerp_angle(_boat_pivot.rotation.y, heading, 1.0 - exp(-2.0 * work_delta))
		_boat_pivot.rotation.z = sin(_time * 1.3) * 0.04 * _wave_mult
		_boat_pivot.rotation.x = sin(_time * 1.7 + 0.6) * 0.025 * _wave_mult
		if not _paused:
			_update_wake(_boat_wake, _boat_wake_mat, speed)
		_update_mooring_rope()
		var p_hb := _hitboxes.get("BoatHitbox", null) as StaticBody3D
		if p_hb != null:
			p_hb.position = Vector3(_boat_pivot.position.x, p_hb.position.y, _boat_pivot.position.z)

	# Additional fleet boats (#61/#62) glide independently between their berths and sea.
	for raw_bid in _extra_boats:
		var entry: Dictionary = _extra_boats[raw_bid]
		var bnode: Node3D = entry["node"]
		if not is_instance_valid(bnode):
			continue
		var ph := float(entry["phase"])
		var b_tgt: Vector3 = entry["target_pos"]
		b_tgt.y = 0.15 + sin(_time * 1.7 + ph) * 0.07 * _wave_mult
		var b_prev := bnode.position
		bnode.position = _glide(b_prev, b_tgt, 1.1, delta, work_delta)
		var b_vel := bnode.position - b_prev
		b_vel.y = 0.0
		var b_spd := b_vel.length() / maxf(delta, 0.0001)
		var b_head := 0.0
		if b_vel.length() > 0.004:
			b_head = atan2(b_vel.x, b_vel.z) - PI * 0.5
		bnode.rotation.y = lerp_angle(bnode.rotation.y, b_head, 1.0 - exp(-2.0 * work_delta))
		bnode.rotation.z = sin(_time * 1.2 + ph) * 0.035 * _wave_mult
		bnode.rotation.x = sin(_time * 1.6 + ph + 0.5) * 0.02 * _wave_mult
		if not _paused:
			_update_wake(entry.get("wake", null) as MeshInstance3D, entry.get("wake_mat", null) as StandardMaterial3D, b_spd)
		var e_hb := entry.get("hitbox", null) as StaticBody3D
		if e_hb != null and is_instance_valid(e_hb):
			e_hb.position = Vector3(bnode.position.x, e_hb.position.y, bnode.position.z)

	# Tier 3+ quay cargo cart shuttles gently along the quay lane.
	if _quay_cart != null and _quay_cart.visible:
		var cart_t := 0.5 + 0.5 * sin(_work_time * 0.28)
		var cx := lerpf(-7.8, 7.6, cart_t)
		var moving_right := cos(_work_time * 0.28) >= 0.0
		_quay_cart.position = Vector3(cx, NAV_QUAY_Y, -6.15)
		_quay_cart.rotation.y = lerp_angle(_quay_cart.rotation.y, 0.0 if moving_right else PI, clampf(6.0 * work_delta, 0.0, 1.0))

	# Smokehouse: smoke + flickering ember glow while a batch is processing
	var smoking_now := sim != null and sim.smoker_unlocked and not sim.processing_batches.is_empty()
	if _smoke != null:
		_smoke.emitting = sim != null and sim.smoker_unlocked
		if not WorldTime.frozen:
			_smoke.speed_scale = 1.0 if smoking_now else 0.4
		_smoke.scale_amount_max = 1.0 if smoking_now else 0.55
	if _ember_light != null:
		var ember_on := sim != null and sim.smoker_unlocked and (smoking_now or (time_of_day != null and time_of_day.is_night()))
		_ember_light.visible = ember_on
		if ember_on:
			var flicker := 0.75 + 0.25 * sin(_time * 13.0) * sin(_time * 7.3 + 1.0)
			_ember_light.light_energy = (1.6 if smoking_now else 0.35) * flicker
	if _ember_mat != null:
		_ember_mat.emission_energy_multiplier = (2.4 if smoking_now else 0.5) * (0.8 + 0.2 * sin(_time * 11.0))
	for i in range(_hanging_fish.size()):
		_hanging_fish[i].rotation.z = sin(_time * 1.6 + float(i)) * 0.12

	# Tier works: builders hammer in rhythm and the dust puff runs with high effects.
	if _construction_particles != null:
		_construction_particles.emitting = _construction_visible and not _low_fx
	if _construction_visible:
		for w in _construction_workers:
			var wm: Node3D = w["model"]
			if is_instance_valid(wm):
				wm.position.y = absf(sin(_work_time * 5.0 + float(w["phase"]))) * 0.035

	# Staff walk the navmesh between stations; haul landed catch from berth -> cold store
	# with bone-attached crates; play CharacterAnimator clips (Walk, Sprint, Carry, Work, Sit, Idle).
	if _paused:
		return
	_dispatch_haul_tasks()
	for actor in _staff_actors:
		var node: Node3D = actor["node"]
		var model: Node3D = actor["model"]
		var anim: CharacterAnimator = actor.get("anim", null) as CharacterAnimator
		if not is_instance_valid(node) or not is_instance_valid(model):
			continue
		if not node.visible or not (actor["post"] as Dictionary).is_empty() or str(actor["id"]) == _held_staff:
			continue
		var agent: NavigationAgent3D = actor["agent"]
		var station := str(actor["station"])
		var spot: Dictionary = _station_info(station)
		var target_wp: Vector3 = spot["pos"]
		var flat_to := target_wp - node.position
		flat_to.y = 0.0
		var haul_phase := str(actor.get("haul_phase", "")) # "" | "to_berth" | "to_cold"
		var move_speed := STAFF_SPRINT_SPEED if haul_phase == "to_berth" else STAFF_SPEED
		if not bool(actor["arrived"]):
			if str(actor.get("nav_target_key", "")) != station:
				agent.target_position = target_wp
				agent.max_speed = move_speed
				actor["nav_target_key"] = station
			var dist := flat_to.length()
			if dist < 0.26:
				actor["arrived"] = true
				model.position.y = 0.0
				_on_staff_arrived(actor, station, anim)
			elif dist > 0.001:
				var next_pt := agent.get_next_path_position()
				var dir := next_pt - node.position
				dir.y = 0.0
				if agent.is_navigation_finished() or dir.length() < 0.02 or next_pt.distance_to(node.position) > 4.0:
					agent.set_velocity(Vector3.ZERO)
				else:
					dir = dir.normalized()
					node.rotation.y = lerp_angle(node.rotation.y, atan2(dir.x, dir.z), 1.0 - exp(-10.0 * delta))
					actor["last_delta"] = delta
					agent.set_velocity(dir * move_speed)
		else:
			node.rotation.y = lerp_angle(node.rotation.y, float(spot["yaw"]), 1.0 - exp(-6.0 * delta))
			actor["wait"] = float(actor["wait"]) - delta
			if float(actor["wait"]) <= 0.0:
				_start_next_staff_leg(actor, anim)
		node.position.y = _floor_y_at(node.position.x, node.position.z)


## Boats travel on the harbor's time but bob on the sea's.
static func _glide(from: Vector3, to: Vector3, rate: float, delta: float, work_delta: float) -> Vector3:
	var out := from.lerp(to, 1.0 - exp(-rate * work_delta))
	out.y = lerpf(from.y, to.y, 1.0 - exp(-rate * delta))
	return out


## Another language: name tags and signs with values in them are made again.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and sim != null and is_node_ready():
		sync_all.call_deferred()


func sync_all() -> void:
	sync_crates()
	sync_upgrades()
	sync_fleet_boats()
	sync_boat_and_chip()
	sync_staff()
	sync_aquarium_display()
	sync_pots()
	sync_kitchen()
	if _record_board != null:
		_record_board.sync()


func sync_kitchen() -> void:
	if _harbor_set != null:
		_harbor_set.set_cooking(not sim.kitchen.dishes.is_empty())


func sync_pots() -> void:
	if is_live():
		_pots.sync(sim.pots)


func _ensure_primary_boat_model(animate: bool) -> void:
	if _boat_pivot == null or sim == null:
		return
	var primary: Dictionary = sim.fleet.get_boat(SimFleet.DEFAULT_BOAT_ID)
	var hull_id := str(primary.get("hull", "skiff"))
	var tiers := BoatModel.fleet_tiers(sim.fleet)
	if _primary_boat_model == null or not is_instance_valid(_primary_boat_model):
		var old := _boat_pivot.get_node_or_null("BoatModel")
		if old != null:
			_boat_pivot.remove_child(old)
			old.queue_free()
		_primary_boat_model = BoatModel.create(hull_id, tiers, time_of_day)
		_primary_hull_id = hull_id
		_boat_pivot.add_child(_primary_boat_model)
		if animate:
			HarborArt.pop_in(_boat_pivot)
	else:
		_primary_boat_model.time_of_day = time_of_day
		var changed := _primary_boat_model.refit(hull_id, tiers)
		_primary_hull_id = hull_id
		if changed and animate:
			HarborArt.bounce(_boat_pivot, 0.08)
	if _labels != null and _berth_chip != null:
		_labels.set_height(_berth_chip, BoatModel.label_height(hull_id))


func _boat_hover_text(boat: Dictionary, trip: Dictionary) -> String:
	var bname := str(boat.get("name", "Fishing boat"))
	if trip.is_empty():
		return Loc.f("%s\nPlan a trip", bname)
	var gname := str(trip.get("ground_name", "At sea"))
	var phase := str(trip.get("phase", "")).capitalize()
	var days := int(trip.get("days_remaining", 0))
	return Loc.f("%s\n%s, %s (%dd)", [bname, gname, phase, days])


func sync_fleet_boats() -> void:
	if not is_live():
		return
	_ensure_primary_boat_model(_dressing != null and _dressing._primed)
	var tiers := BoatModel.fleet_tiers(sim.fleet)
	if _fleet_root == null:
		_fleet_root = Node3D.new()
		_fleet_root.name = "FleetBoats"
		add_child(_fleet_root)
	var want: Dictionary = {}
	for b in sim.fleet.boats:
		var bid := str(b.get("id", ""))
		if bid == "" or bid == SimFleet.DEFAULT_BOAT_ID:
			continue
		want[bid] = b
	for raw_old in _extra_boats.keys():
		var old_id := str(raw_old)
		if not want.has(old_id):
			var old_entry: Dictionary = _extra_boats[old_id]
			var old_chip := old_entry.get("chip", null) as Label3D
			if old_chip != null and _labels != null:
				_labels.forget(old_chip)
			var hb_name := "FleetBoatHitbox_" + old_id
			var old_hb := _hitboxes.get(hb_name, null) as Node
			_hitboxes.erase(hb_name)
			if old_hb != null and is_instance_valid(old_hb):
				if _hovered == hb_name:
					clear_hover()
				remove_child(old_hb)
				old_hb.queue_free()
			var n: Node3D = old_entry["node"]
			if is_instance_valid(n):
				_fleet_root.remove_child(n)
				n.queue_free()
			_extra_boats.erase(old_id)
	for raw_bid in want:
		var bid := str(raw_bid)
		var b: Dictionary = want[raw_bid]
		var berth_idx := clampi(int(b.get("berth_index", 1)), 0, BERTH_SPOTS.size() - 1)
		var b_pos := BERTH_SPOTS[berth_idx]
		var s_pos := SEA_SPOTS[berth_idx]
		var trip := sim.fleet.get_trip_for_boat(bid)
		var at_sea := not trip.is_empty() and str(trip.get("phase", "")) == "at_sea"
		var hull_id := str(b.get("hull", "skiff"))
		if _extra_boats.has(bid):
			var existing: Dictionary = _extra_boats[bid]
			existing["target_pos"] = s_pos if at_sea else b_pos
			existing["hull"] = hull_id
			var bm := existing.get("model", null) as BoatModel
			if bm != null and is_instance_valid(bm):
				bm.time_of_day = time_of_day
				if bm.refit(hull_id, tiers) and _dressing != null and _dressing._primed:
					HarborArt.bounce(existing["node"] as Node3D, 0.08)
			var e_chip := existing.get("chip", null) as Label3D
			if e_chip != null and _labels != null:
				_labels.set_height(e_chip, BoatModel.label_height(hull_id))
			continue
		var pivot := Node3D.new()
		pivot.name = "FleetBoat_" + bid
		pivot.position = s_pos if at_sea else b_pos
		var model := BoatModel.create(hull_id, tiers, time_of_day)
		pivot.add_child(model)
		var w_built := _make_wake_mesh("FleetWake_" + bid)
		pivot.add_child(w_built["mesh"])
		_fleet_root.add_child(pivot)
		var hb_name := "FleetBoatHitbox_" + bid
		var ext := BoatModel.half_extents(hull_id)
		var sb := StaticBody3D.new()
		sb.name = hb_name
		sb.position = Vector3(pivot.position.x, 1.1, pivot.position.z)
		sb.set_meta("diorama_action", "trip")
		sb.set_meta("hover_text", _boat_hover_text(b, trip))
		sb.set_meta("follow_node", pivot)
		sb.set_meta("hover_height", BoatModel.label_height(hull_id))
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(maxf(3.8, ext.x * 2.0), 2.2, maxf(1.9, ext.y * 2.0))
		cs.shape = shape
		sb.add_child(cs)
		add_child(sb)
		_hitboxes[hb_name] = sb
		var chip: Label3D = null
		if _labels != null:
			chip = _labels.add("TripChip_" + bid, WorldLabels.Kind.CHIP, hb_name, pivot, pivot, BoatModel.label_height(hull_id))
		HarborArt.pop_in(pivot)
		_extra_boats[bid] = {
			"node": pivot,
			"model": model,
			"chip": chip,
			"hitbox": sb,
			"berth_pos": b_pos,
			"sea_pos": s_pos,
			"target_pos": s_pos if at_sea else b_pos,
			"phase": float(berth_idx) * 1.4,
			"hull": hull_id,
			"wake": w_built["mesh"],
			"wake_mat": w_built["mat"],
		}
	sync_boat_and_chip()


func get_fleet_boat_count() -> int:
	return (1 if _boat_pivot != null else 0) + _extra_boats.size()


func get_boat_model(boat_id: String = SimFleet.DEFAULT_BOAT_ID) -> BoatModel:
	if boat_id == SimFleet.DEFAULT_BOAT_ID:
		return _primary_boat_model
	var entry: Dictionary = _extra_boats.get(boat_id, {})
	return entry.get("model", null) as BoatModel


func get_world_labels() -> WorldLabels:
	return _labels


func get_record_board() -> RecordBoard:
	return _record_board


func get_upgrade_dressing() -> UpgradeDressing:
	return _dressing


func get_hitbox_names() -> Array[String]:
	var out: Array[String] = []
	for k in _hitboxes.keys():
		out.append(str(k))
	out.sort()
	return out


func get_hitbox(hitbox_name: String) -> StaticBody3D:
	return _hitboxes.get(hitbox_name, null) as StaticBody3D


func sync_crates() -> void:
	if _crates_root == null or not is_live():
		return
	_low_fx = _low_effects()
	for c in _crates_root.get_children():
		_crates_root.remove_child(c)
		c.queue_free()

	# Up to 12 live crates: 3 columns x 2 rows x 2 high inside the Cold Store (local to plot C).
	_stale_crate_count = 0
	_has_d_grade = false
	for raw_crate in sim.cold_store:
		var c_data: Dictionary = raw_crate
		var c_grade := str(c_data.get("grade", "B"))
		var c_days := int(c_data.get("days_until_spoil", 3))
		if c_grade == "D":
			_has_d_grade = true
		if crate_freshness_state(c_grade, c_days) == "stale":
			_stale_crate_count += 1
	if _harbor_set != null and is_instance_valid(_harbor_set):
		_harbor_set.set_crate_interest(_stale_crate_count, _has_d_grade)

	var max_crates := mini(sim.cold_store.size(), 12)
	for i in range(max_crates):
		var crate_data: Dictionary = sim.cold_store[i]
		var grade := str(crate_data.get("grade", "B"))
		var days_left := int(crate_data.get("days_until_spoil", 3))
		var layer := i / 6
		var slot := i % 6
		var row := slot / 3
		var col_i := slot % 3
		var pos := Vector3(-0.95 + float(col_i) * 0.62, 0.16 + float(layer) * 0.40, -0.20 + float(row) * 0.78)
		var crate := make_fish_crate("LiveCrate_%d" % i, grade, days_left, _low_fx)
		crate.position = pos
		crate.rotation.y = randf_range(-0.08, 0.08)
		_crates_root.add_child(crate)
		if i >= _last_crate_count:
			HarborArt.pop_in(crate, 0.06 * float(i - _last_crate_count))
	_last_crate_count = max_crates


func get_stale_crate_count() -> int:
	return _stale_crate_count


static func crate_freshness_state(grade: String, days_until_spoil: int) -> String:
	if grade == "D" or days_until_spoil <= 1:
		return "stale"
	if grade in ["B", "C"] or days_until_spoil <= 2:
		return "aging"
	return "fresh"


static func make_fish_crate(node_name: String, grade: String, days_until_spoil: int = 3, low_effects: bool = false) -> Node3D:
	var state := crate_freshness_state(grade, days_until_spoil)
	var root := Node3D.new()
	root.name = node_name
	root.set_meta("grade", grade)
	root.set_meta("days_until_spoil", days_until_spoil)
	root.set_meta("freshness_state", state)
	var crate := HarborArt.model("pirate-kit", "crate", 0.44)
	root.add_child(crate)
	var base_col: Color = GRADE_COLORS.get(grade, GRADE_COLORS["B"])
	var tag_col := base_col
	var tag_pos := Vector3(0.0, 0.18, 0.3)
	var tag_rot := Vector3.ZERO
	var ice_size := Vector3(0.42, 0.06, 0.52)
	var ice_pos := Vector3(0.0, 0.33, 0.0)
	var ice_col := Color(0.88, 0.97, 1.0)
	var ice_rough := 0.20
	var fish_y := 0.34
	var fish_rot := Vector3(0.0, 0.0, 90.0)
	match state:
		"fresh":
			# Crisp frosted A-grade look with tiny faceted ice glints (merged into CrateDressing).
			var glint_mat := HarborArt.mat(HarborArt.FROST.lightened(0.42), 0.15)
			var g1 := HarborArt.box("FrostGlintA", Vector3(0.11, 0.04, 0.11), Vector3(-0.12, 0.36, -0.15), glint_mat)
			g1.rotation_degrees = Vector3(12.0, 40.0, -8.0)
			root.add_child(g1)
			var g2 := HarborArt.box("FrostGlintB", Vector3(0.09, 0.035, 0.09), Vector3(0.14, 0.355, 0.14), glint_mat)
			g2.rotation_degrees = Vector3(-10.0, 28.0, 14.0)
			root.add_child(g2)
		"aging":
			# Duller/yellowing tag & thinner melting ice.
			tag_col = base_col.lerp(Color(0.76, 0.68, 0.42), 0.30)
			tag_rot = Vector3(0.0, 0.0, -3.5)
			ice_size = Vector3(0.36, 0.03, 0.44)
			ice_pos = Vector3(0.0, 0.318, 0.0)
			ice_col = Color(0.80, 0.84, 0.78)
			ice_rough = 0.55
			fish_y = 0.32
			fish_rot = Vector3(0.0, 6.0, 90.0)
		"stale":
			# Clearly tired look: tilted faded tag, sparse slush, dark melt patch.
			tag_col = base_col.lerp(Color(0.48, 0.34, 0.24), 0.45)
			tag_pos = Vector3(0.0, 0.165, 0.302)
			tag_rot = Vector3(4.0, 0.0, -13.0)
			ice_size = Vector3(0.24, 0.02, 0.28)
			ice_pos = Vector3(-0.04, 0.305, -0.02)
			ice_col = Color(0.62, 0.60, 0.50)
			ice_rough = 0.85
			fish_y = 0.295
			fish_rot = Vector3(12.0, -10.0, 96.0)
			root.add_child(HarborArt.box("MeltPatch", Vector3(0.34, 0.014, 0.40), Vector3(0.03, 0.292, 0.02), HarborArt.mat(Color(0.42, 0.38, 0.30), 0.92)))
	var tag := HarborArt.box("GradeTag", Vector3(0.22, 0.14, 0.02), tag_pos, HarborArt.mat(tag_col, 0.62 if state == "fresh" else 0.82))
	tag.rotation_degrees = tag_rot
	root.add_child(tag)
	root.add_child(HarborArt.box("Ice", ice_size, ice_pos, HarborArt.mat(ice_col, ice_rough)))
	var fish := HarborArt.model("food-kit", "fish", 0.55)
	fish.position = Vector3(0.0, fish_y, 0.0)
	fish.rotation_degrees = fish_rot
	root.add_child(fish)
	HarborArt.set_cast_shadow(fish, false)
	HarborArt.merge_static(root, "CrateDressing")
	var show_cue := state == "stale" and not low_effects
	root.set_meta("has_spoil_cue", show_cue)
	if show_cue:
		var cue := CPUParticles3D.new()
		cue.name = "SpoilCue"
		cue.position = Vector3(0.0, 0.48, 0.0)
		cue.amount = 3
		cue.lifetime = 1.2
		cue.preprocess = 0.5
		cue.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		cue.emission_box_extents = Vector3(0.18, 0.05, 0.20)
		cue.direction = Vector3(0.0, 1.0, 0.0)
		cue.spread = 55.0
		cue.initial_velocity_min = 0.12
		cue.initial_velocity_max = 0.24
		cue.gravity = Vector3(0.0, -0.10, 0.0)
		cue.scale_amount_min = 0.8
		cue.scale_amount_max = 1.2
		var speck := BoxMesh.new()
		speck.size = Vector3(0.032, 0.032, 0.032)
		var speck_mat := StandardMaterial3D.new()
		speck_mat.albedo_color = Color(0.24, 0.22, 0.15)
		speck_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		speck.material = speck_mat
		cue.mesh = speck
		cue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cue.emitting = true
		root.add_child(cue)
	return root


func sync_upgrades() -> void:
	if not is_live():
		return
	if _smoker_built_group != null:
		var was := _smoker_built_group.visible
		_smoker_built_group.visible = sim.smoker_unlocked
		if sim.smoker_unlocked and not was:
			HarborArt.pop_in(_smoker_built_group)
	if _smoker_unbuilt_group != null:
		_smoker_unbuilt_group.visible = not sim.smoker_unlocked
	if _net_loft_upgrade_node != null:
		var was_up := _net_loft_upgrade_node.visible
		_net_loft_upgrade_node.visible = sim.net_loft_level >= 2
		_net_loft_first_node.visible = sim.net_loft_level < 2
		if _net_loft_upgrade_node.visible and not was_up:
			HarborArt.pop_in(_net_loft_upgrade_node)
	sync_plot_rooms()
	if _dressing != null:
		_dressing.sync_room_level(office_room, RoomDecor.office_level(sim.get_harbor_tier()))
		_dressing.sync_cold_store(_cold_room, sim.cold_store_level)
		_dressing.sync_net_loft(_net_loft_xf, sim.net_loft_level)
		for plot in sim.get_plots():
			var pid := str(plot.get("id", ""))
			if pid in STARTER_PLOTS:
				continue
			var room := _plot_rooms.get(pid, null) as CutawayRoom
			if room != null:
				if room.room_kind == "aquarium" and sim.aquarium != null:
					_dressing.sync_room_level(room, RoomDecor.aquarium_level(sim.aquarium.tank_capacity))
				_dressing.sync_plot_room(pid, room, str(plot.get("building_id", "")), int(plot.get("level", 1)))
	sync_fleet_boats()
	_sync_tier()
	_sync_town_state()
	sync_construction()
	_sync_nav()
	sync_staff() # a new building may be somebody's workplace


func sync_boat_and_chip() -> void:
	if not is_live():
		return
	var primary_boat: Dictionary = sim.fleet.get_boat(SimFleet.DEFAULT_BOAT_ID)
	var primary_trip := sim.fleet.get_trip_for_boat(SimFleet.DEFAULT_BOAT_ID)
	var at_sea := (not primary_trip.is_empty()) and (str(primary_trip.get("phase", "")) == "at_sea")
	_boat_target_pos = _sea_pos if at_sea else _berth_pos
	var p_hover := _boat_hover_text(primary_boat, primary_trip)
	var p_hb := _hitboxes.get("BoatHitbox", null) as StaticBody3D
	if p_hb != null:
		p_hb.set_meta("hover_text", p_hover)
		p_hb.set_meta("hover_height", BoatModel.label_height(_primary_hull_id))
	if _hovered == "BoatHitbox" and _labels != null:
		_labels.set_hover_text(p_hover)
	if _berth_chip != null:
		if primary_trip.is_empty():
			_berth_chip.text = ""
			if _labels != null:
				_labels.want(_berth_chip, false)
			else:
				_berth_chip.visible = false
		else:
			_berth_chip.text = Loc.f("%s\n%s (%dd)", [
				str(primary_trip["ground_name"]),
				str(primary_trip["phase"]).capitalize(),
				int(primary_trip["days_remaining"]),
			])
			if _labels != null:
				_labels.set_height(_berth_chip, BoatModel.label_height(_primary_hull_id))
				_labels.want(_berth_chip, true)
			else:
				_berth_chip.visible = true

	for raw_bid in _extra_boats:
		var bid := str(raw_bid)
		var entry: Dictionary = _extra_boats[raw_bid]
		var b_data: Dictionary = sim.fleet.get_boat(bid)
		var tr := sim.fleet.get_trip_for_boat(bid)
		var b_sea := (not tr.is_empty()) and (str(tr.get("phase", "")) == "at_sea")
		entry["target_pos"] = entry["sea_pos"] if b_sea else entry["berth_pos"]
		var hb_name := "FleetBoatHitbox_" + bid
		var e_hover := _boat_hover_text(b_data, tr)
		var e_hb := entry.get("hitbox", null) as StaticBody3D
		if e_hb != null and is_instance_valid(e_hb):
			e_hb.set_meta("hover_text", e_hover)
			e_hb.set_meta("hover_height", BoatModel.label_height(str(entry.get("hull", "skiff"))))
		if _hovered == hb_name and _labels != null:
			_labels.set_hover_text(e_hover)
		var e_chip := entry.get("chip", null) as Label3D
		if e_chip != null and is_instance_valid(e_chip):
			if tr.is_empty():
				e_chip.text = ""
				if _labels != null:
					_labels.want(e_chip, false)
			else:
				e_chip.text = Loc.f("%s\n%s (%dd)", [
					str(tr["ground_name"]),
					str(tr["phase"]).capitalize(),
					int(tr["days_remaining"]),
				])
				if _labels != null:
					_labels.want(e_chip, true)


## Puts everyone where their job is. Crew already at work stay where they are:
## figures are only rebuilt when somebody joins, leaves or changes station.
func sync_staff() -> void:
	if _staff_root == null or not is_live():
		return
	var members: Array[Dictionary] = []
	for raw in sim.hired_staff:
		members.append(raw as Dictionary)
	var jobs := CrewJobs.assign(members, _built_room_kinds(), sim.smoker_unlocked)
	var signature := str(jobs)
	if signature == _staff_signature and _staff_actors.size() == members.size():
		sync_staff_visibility()
		return
	_staff_signature = signature
	var known := {} # id -> where they stood
	for actor in _staff_actors:
		var old: Node3D = actor["node"]
		known[str(actor["id"])] = old.position if (actor["post"] as Dictionary).is_empty() else null
	if _labels != null:
		_labels.forget_kind(WorldLabels.Kind.NAME, "Staff_")
	for c in _staff_root.get_children():
		_staff_root.remove_child(c)
		c.queue_free()
	_staff_actors.clear()

	for i in range(members.size()):
		var member := members[i]
		var job := jobs[i]
		var sid := str(member["id"])
		var post: Dictionary = job["post"]
		var rounds: Array = job["rounds"]
		var built := _build_staff_figure(member, i)
		var actor_node: Node3D = built["root"]
		_staff_root.add_child(actor_node)
		var anim: CharacterAnimator = built["anim"] as CharacterAnimator
		var actor := {
			"id": sid,
			"role": str(member.get("role", "deckhand")),
			"node": actor_node,
			"model": built["model"],
			"anim": anim,
			"crate": built["crate"],
			"crate_tag": built["crate_tag"],
			"agent": null,
			"post": post,
			"rounds": rounds,
			"nav_target_key": "",
			"station": "",
			"wait": 0.8 + float(i) * 0.5,
			"arrived": false,
			"carrying": false,
			"haul_phase": "",
			"haul_grade": "B",
			"haul_dest": "cold",
			"last_delta": 0.0,
		}
		_staff_actors.append(actor)
		if not known.has(sid):
			HarborArt.pop_in(actor_node, 0.1 * float(i))
		if not post.is_empty():
			var room_xf := _room_xform(str(job["room"]))
			actor_node.position = room_xf * (post["pos"] as Vector3)
			actor_node.rotation.y = room_xf.basis.get_euler().y + float(post["yaw"])
			if anim != null:
				anim.set_state(str(post["anim"]), true)
			continue
		var at := i % rounds.size()
		var from: Variant = known.get(sid, null)
		var start_pos: Vector3 = from if from != null else CrewJobs.STATIONS[rounds[at]]["pos"]
		start_pos.y = _floor_y_at(start_pos.x, start_pos.z)
		actor_node.position = start_pos
		actor["station"] = _first_station(actor, at + 1)
		var agent := NavigationAgent3D.new()
		agent.name = "NavAgent"
		agent.radius = 0.26
		agent.height = 1.5
		agent.max_speed = STAFF_SPEED
		agent.avoidance_enabled = true
		agent.target_desired_distance = 0.25
		agent.path_desired_distance = 0.25
		agent.path_max_distance = 2.0
		actor_node.add_child(agent)
		agent.target_position = CrewJobs.STATIONS[actor["station"]]["pos"]
		actor["agent"] = agent
		if anim != null:
			anim.set_state("Walk", true)
		agent.velocity_computed.connect(_on_staff_velocity_computed.bind(actor))
	if _paused:
		set_paused(true) # new hires hold still too
	sync_staff_visibility()


## Cut-away rooms standing on Skarra now, the office included.
func _built_room_kinds() -> Array[String]:
	var kinds: Array[String] = ["office"]
	for raw_room: Variant in _plot_rooms.values():
		kinds.append((raw_room as CutawayRoom).room_kind)
	return kinds


## A room's place in the harbor; the harbor itself for "".
func _room_xform(kind: String) -> Transform3D:
	if kind == "office":
		return _plot_xform(sim.get_plot("a"))
	for raw_room: Variant in _plot_rooms.values():
		var room := raw_room as CutawayRoom
		if room.room_kind == kind:
			return Transform3D(Basis(Vector3.UP, room.rotation.y), room.position)
	return Transform3D.IDENTITY


func _station_info(station: String) -> Dictionary:
	if station == "cafe_lane":
		return {"pos": CAFE_LANE_POS, "yaw": CAFE_LANE_YAW, "anim": "PickUp"}
	return CrewJobs.STATIONS.get(station, CrewJobs.STATIONS["cold"])


func _choose_haul_destination(grade: String, a_idx: int) -> String:
	if sim != null and sim.smoker_unlocked and grade in ["B", "C", "D"]:
		return "smoker"
	if sim != null and sim.town != null and sim.town.is_open("pella_cafe") and grade == "A" and a_idx % 2 == 1:
		return "cafe_lane"
	return "cold"


## Enqueues crate-hauling runs when a trip or catch lands (M17 #98).
func _queue_crate_hauls(crates: Array[Dictionary]) -> void:
	var grades: Array[String] = []
	for i in range(mini(crates.size(), 6)):
		grades.append(str(crates[i].get("grade", "B")))
	queue_post_catch_hauls(grades)


## Queues visible ashore crew hauling with grade-tagged crates toward Cold Store,
## Smokehouse (when unlocked), or Pella's Cafe lane (when open).
func queue_post_catch_hauls(grades: Array[String]) -> int:
	var count := mini(grades.size(), 6)
	_last_haul_destinations.clear()
	var a_seen := 0
	for i in range(count):
		var g := grades[i]
		var dest := _choose_haul_destination(g, a_seen)
		if g == "A":
			a_seen += 1
		_haul_queue.append({"grade": g, "dest": dest})
		_last_haul_destinations.append(dest)
	_dispatch_haul_tasks()
	return count


func get_last_haul_destinations() -> Array[String]:
	return _last_haul_destinations.duplicate()


func get_active_haul_tasks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for actor in _staff_actors:
		var phase := str(actor.get("haul_phase", ""))
		if phase != "":
			out.append({
				"id": str(actor.get("id", "")),
				"phase": phase,
				"grade": str(actor.get("haul_grade", "B")),
				"dest": str(actor.get("haul_dest", "cold")),
			})
	return out


func _dispatch_haul_tasks() -> void:
	if _haul_queue.is_empty():
		return
	if not _staff_actors.any(func(a: Dictionary) -> bool: return (a["post"] as Dictionary).is_empty() and (a["node"] as Node3D).visible):
		_haul_queue.clear() # nobody on the pier to carry them
		return
	for actor in _staff_actors:
		if _haul_queue.is_empty():
			break
		var node: Node3D = actor["node"]
		if not is_instance_valid(node) or not node.visible:
			continue
		if str(actor.get("haul_phase", "")) != "" or not (actor["post"] as Dictionary).is_empty():
			continue
		var task: Dictionary = _haul_queue.pop_front()
		actor["haul_phase"] = "to_berth"
		actor["haul_grade"] = str(task.get("grade", "B"))
		actor["haul_dest"] = str(task.get("dest", "cold"))
		actor["carrying"] = false
		(actor["crate"] as Node3D).visible = false
		actor["station"] = "berth"
		actor["arrived"] = false
		actor["nav_target_key"] = ""
		var anim: CharacterAnimator = actor.get("anim", null) as CharacterAnimator
		if anim != null:
			anim.set_state("Sprint")


func _on_staff_arrived(actor: Dictionary, station: String, anim: CharacterAnimator) -> void:
	var haul_phase := str(actor.get("haul_phase", ""))
	var haul_dest := str(actor.get("haul_dest", "cold"))
	if haul_phase == "to_berth" and station == "berth":
		# Picked up a landed crate at the berth -> carry it to its destination.
		actor["haul_phase"] = "to_dest"
		actor["carrying"] = true
		_set_crate_tag_grade(actor.get("crate_tag", null) as MeshInstance3D, str(actor.get("haul_grade", "B")))
		(actor["crate"] as Node3D).visible = true
		actor["wait"] = 0.45
		if anim != null:
			anim.trigger_oneshot("PickUp", "Carry")
		return
	if haul_phase in ["to_cold", "to_dest"] and station == haul_dest:
		# Delivered crate to Cold Store, Smoker, or Pella's Cafe lane!
		var was_grade_a := str(actor.get("haul_grade", "B")) == "A"
		actor["haul_phase"] = ""
		actor["carrying"] = false
		(actor["crate"] as Node3D).visible = false
		actor["wait"] = 1.0
		if haul_dest == "cold" and _cold_room != null:
			HarborArt.bounce(_cold_room, 0.03)
		elif haul_dest == "smoker" and _smoker_built_group != null and _smoker_built_group.visible:
			HarborArt.bounce(_smoker_built_group, 0.03)
		if anim != null:
			anim.trigger_oneshot("Celebrate" if (was_grade_a or haul_dest == "cafe_lane") else "PickUp", "Idle")
		return
	# At work: deckhands take a crate from the berth along to the cold store.
	actor["carrying"] = station == "berth" and str(actor["role"]) == "deckhand" and sim != null and not sim.cold_store.is_empty()
	(actor["crate"] as Node3D).visible = false
	var st := str(_station_info(station)["anim"])
	if anim != null:
		if st == "PickUp":
			anim.trigger_oneshot("PickUp", "Idle")
		else:
			anim.set_state(st)


func _start_next_staff_leg(actor: Dictionary, anim: CharacterAnimator) -> void:
	var haul_phase := str(actor.get("haul_phase", ""))
	if haul_phase in ["to_cold", "to_dest"]:
		actor["station"] = str(actor.get("haul_dest", "cold"))
		actor["wait"] = 0.8
		actor["arrived"] = false
		actor["nav_target_key"] = ""
		(actor["crate"] as Node3D).visible = true
		if anim != null:
			anim.set_state("Carry")
		return
	var next := _next_station(actor)
	if bool(actor["carrying"]):
		next = "" if _station_taken(actor, "cold") else "cold"
	if next == "":
		actor["wait"] = 2.0 # every other spot on the round is taken
		return
	actor["station"] = next
	actor["wait"] = randf_range(5.0, 9.0)
	actor["arrived"] = false
	actor["nav_target_key"] = ""
	var carrying := bool(actor["carrying"])
	if carrying:
		_set_crate_tag_grade(actor.get("crate_tag", null) as MeshInstance3D, "A" if sim != null and not sim.cold_store.is_empty() else "B")
	(actor["crate"] as Node3D).visible = carrying
	if anim != null:
		anim.set_state("Carry" if carrying else "Walk")


## The next stop on the round that nobody else is at or heading for.
func _next_station(actor: Dictionary) -> String:
	var rounds: Array = actor["rounds"]
	var at := rounds.find(str(actor["station"]))
	for step in range(1, rounds.size() + 1):
		var station := str(rounds[(at + step) % rounds.size()])
		if station == str(actor["station"]):
			continue
		if not _station_taken(actor, station):
			return station
	return ""


## Where a new arrival heads: a free stop on their round, else any free spot.
func _first_station(actor: Dictionary, from: int) -> String:
	var rounds: Array = actor["rounds"]
	var choices: Array = []
	for step in rounds.size():
		choices.append(rounds[(from + step) % rounds.size()])
	choices.append_array(CrewJobs.STATIONS.keys())
	for station: String in choices:
		if not _station_taken(actor, station):
			return station
	return str(choices[0])


func _station_taken(actor: Dictionary, station: String) -> bool:
	for other in _staff_actors:
		if not is_same(other, actor) and str(other["station"]) == station and (other["node"] as Node3D).visible:
			return true
	return false


func _emote_ashore_staff(state_name: String) -> void:
	for actor in _staff_actors:
		var node: Node3D = actor["node"]
		if not is_instance_valid(node) or not node.visible:
			continue
		if bool(actor.get("carrying", false)) or str(actor.get("haul_phase", "")) != "" or not (actor["post"] as Dictionary).is_empty():
			continue
		var anim: CharacterAnimator = actor.get("anim", null) as CharacterAnimator
		if anim != null:
			anim.trigger_oneshot(state_name)


func _set_crate_tag_grade(tag: MeshInstance3D, grade: String) -> void:
	if tag == null or not is_instance_valid(tag):
		return
	var col: Color = GRADE_COLORS.get(grade, GRADE_COLORS["B"])
	tag.material_override = HarborArt.mat(col, 0.6)


func get_staff_animator(index: int) -> CharacterAnimator:
	if index < 0 or index >= _staff_actors.size():
		return null
	return _staff_actors[index].get("anim", null) as CharacterAnimator


func get_hauling_staff_count() -> int:
	var n := 0
	for actor in _staff_actors:
		if str(actor.get("haul_phase", "")) != "" or bool(actor.get("carrying", false)):
			n += 1
	return n


func get_mooring_rope() -> MeshInstance3D:
	return _mooring_rope


func get_boat_wake() -> MeshInstance3D:
	return _boat_wake


func get_quay_cart() -> Node3D:
	return _quay_cart


## RVO safe velocity callback: move the actor on the XZ deck by the computed step.
func _on_staff_velocity_computed(safe_velocity: Vector3, actor: Dictionary) -> void:
	if _paused or bool(actor.get("arrived", false)) or str(actor["id"]) == _held_staff:
		return
	var node: Variant = actor.get("node", null)
	if not (node is Node3D) or not is_instance_valid(node):
		return
	var step_delta := float(actor.get("last_delta", 0.0))
	if step_delta <= 0.0:
		return
	var step := Vector3(safe_velocity.x, 0.0, safe_velocity.z).limit_length(STAFF_SPEED) * step_delta
	(node as Node3D).position.x += step.x
	(node as Node3D).position.z += step.z


## Crew on the pier right now: {id, node}. The player can walk up to them (#301).
func get_staff_about() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for actor in _staff_actors:
		var node := actor["node"] as Node3D
		if is_instance_valid(node) and node.visible:
			out.append({"id": str(actor["id"]), "node": node})
	return out


## One of the crew stops and turns to somebody; "" sends them back to work.
func hold_staff(staff_id: String, toward: Vector3 = Vector3.ZERO) -> void:
	if staff_id == "" and _held_staff != "":
		for actor in _staff_actors:
			if str(actor["id"]) == _held_staff and actor["anim"] != null:
				var post: Dictionary = actor["post"]
				(actor["anim"] as CharacterAnimator).set_state(str(actor.get("held_state", post.get("anim", "Idle"))))
				(actor["node"] as Node3D).rotation.y = float(actor.get("held_yaw", 0.0))
	_held_staff = staff_id
	for actor in _staff_actors:
		if str(actor["id"]) != staff_id:
			continue
		var node := actor["node"] as Node3D
		actor["held_yaw"] = node.rotation.y
		node.rotation.y = atan2(toward.x - node.position.x, toward.z - node.position.z)
		var anim := actor["anim"] as CharacterAnimator
		if anim != null:
			actor["held_state"] = anim.desired_state()
			anim.set_state("Idle")


## Crew at sea are off the pier; trainees show only inside the training shed.
func sync_staff_visibility() -> void:
	if not is_live():
		return
	for actor in _staff_actors:
		var node: Node3D = actor["node"]
		if is_instance_valid(node):
			var sid := str(actor["id"])
			var in_class := sim.crew.is_training(sid) and (actor["post"] as Dictionary).is_empty()
			node.visible = not sim.crew.is_at_sea(sid) and not in_class


func get_live_crate_count() -> int:
	return _crates_root.get_child_count() if _crates_root != null else 0


func get_staff_actor_count() -> int:
	return _staff_actors.size()


func get_staff_agent_count() -> int:
	var count := 0
	for actor in _staff_actors:
		var raw: Variant = actor.get("agent", null)
		if raw != null and is_instance_valid(raw) and raw is NavigationAgent3D:
			count += 1
	return count


func get_plot_room(plot_id: String) -> Node3D:
	return _plot_rooms.get(plot_id, null) as Node3D


func update_cutaways(camera: Camera3D, force_show_all: bool) -> void:
	if _cold_room != null:
		_cold_room.update_for_camera(camera, force_show_all)
	for pid in _plot_rooms:
		var room: CutawayRoom = _plot_rooms[pid] as CutawayRoom
		if room != null and is_instance_valid(room):
			room.update_for_camera(camera, force_show_all)


func try_pick_at_screen_pos(camera: Camera3D, screen_pos: Vector2) -> String:
	var hit_name := _pick_hitbox(camera, screen_pos)
	if hit_name == "":
		return ""
	var sb: StaticBody3D = _hitboxes[hit_name]
	var action := str(sb.get_meta("diorama_action"))
	object_clicked.emit(action)
	return action


## The clickable place under the pointer, "" for none.
func pick_name(camera: Camera3D, screen_pos: Vector2) -> String:
	return _pick_hitbox(camera, screen_pos)


## The middle of a clickable place's top, for the guide's marker. Null if the
## place is not there.
func hitbox_top(hitbox_name: String) -> Variant:
	var sb := _hitboxes.get(hitbox_name, null) as StaticBody3D
	if sb == null or sb.get_child_count() == 0:
		return null
	var cs := sb.get_child(0) as CollisionShape3D
	var box := cs.shape as BoxShape3D if cs != null else null
	return sb.global_position + Vector3(0.0, box.size.y * 0.5 if box != null else 1.0, 0.0)


## Hover affordance: one managed floating label over the thing under the mouse.
func update_hover(camera: Camera3D, screen_pos: Vector2) -> void:
	if _labels != null:
		_labels.set_pointer(screen_pos)
	var hit_name := _pick_hitbox(camera, screen_pos)
	if hit_name == _hovered:
		return
	_hovered = hit_name
	if _labels == null:
		return
	if hit_name == "":
		_labels.clear_hover()
		_labels.set_pointer(screen_pos)
		_labels.arrange()
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
		return
	var sb: StaticBody3D = _hitboxes[hit_name]
	var shape := (sb.get_child(0) as CollisionShape3D).shape as BoxShape3D
	var text := str(sb.get_meta("hover_text", HOVER_TEXT.get(hit_name, hit_name)))
	var follow: Node3D = sb.get_meta("follow_node") as Node3D if sb.has_meta("follow_node") else null
	if follow != null and is_instance_valid(follow):
		var h := float(sb.get_meta("hover_height")) if sb.has_meta("hover_height") else shape.size.y
		_labels.show_hover(hit_name, text, Vector3(0.0, h, 0.0), follow)
	else:
		var top_pos := sb.position + Vector3(0.0, shape.size.y * 0.5, 0.0)
		_labels.show_hover(hit_name, text, top_pos, null)
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)


func clear_hover() -> void:
	_hovered = ""
	if _labels != null:
		_labels.clear_hover()
		_labels.arrange()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _pick_hitbox(camera: Camera3D, screen_pos: Vector2) -> String:
	if camera == null or get_world_3d() == null:
		return ""
	var from := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 200.0)
	query.collide_with_bodies = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return ""
	var collider: Object = hit.get("collider")
	if collider is Node and (collider as Node).has_meta("diorama_action"):
		return str((collider as Node).name)
	return ""


# ---------------------------------------------------------- plot rooms ----

func sync_plot_rooms() -> void:
	if sim == null:
		return
	var want: Dictionary = {}
	for plot in sim.get_plots():
		var pid := str(plot.get("id", ""))
		if pid == "" or pid in STARTER_PLOTS:
			continue
		if not _is_plot_room_built(plot):
			continue
		var building_id := str(plot.get("building_id", ""))
		var info := sim.get_building_info(building_id)
		want[pid] = {"plot": plot, "kind": str(info.get("room_kind", "")), "building": building_id}
	for raw_pid in _plot_rooms.keys():
		var old_pid := str(raw_pid)
		if not want.has(old_pid):
			_remove_plot_room(old_pid)
	for raw_pid in want:
		var pid := str(raw_pid)
		var entry: Dictionary = want[raw_pid]
		var kind := str(entry["kind"])
		if not CutawayRoom.KIND_SIZES.has(kind):
			continue
		if _plot_rooms.has(pid):
			var existing: CutawayRoom = _plot_rooms[pid] as CutawayRoom
			if existing != null and existing.room_kind == kind:
				continue
			_remove_plot_room(pid)
		_spawn_plot_room(pid, entry)


func _is_plot_room_built(plot: Dictionary) -> bool:
	if not bool(plot.get("built", false)) or not bool(plot.get("unlocked", false)):
		return false
	var building_id := str(plot.get("building_id", ""))
	if building_id == "":
		return false
	var info := sim.get_building_info(building_id)
	return str(info.get("room_kind", "")) != ""


func _spawn_plot_room(plot_id: String, entry: Dictionary) -> void:
	var plot: Dictionary = entry["plot"]
	var kind := str(entry["kind"])
	var pos := _plot_pos(plot)
	var room := CutawayRoom.new()
	room.name = "PlotRoom_" + plot_id
	room.time_of_day = time_of_day
	room.room_kind = kind
	room.room_size = CutawayRoom.default_room_size(kind)
	room.position = pos
	room.rotation.y = _plot_rotation(plot)
	add_child(room)
	_plot_rooms[plot_id] = room
	var fp := _plot_size(plot)
	var hitbox_name := "PlotHitbox_" + plot_id
	var sb := StaticBody3D.new()
	sb.name = hitbox_name
	sb.position = pos + Vector3(0.0, room.room_size.y * 0.5, 0.0)
	sb.set_meta("diorama_action", str(ROOM_ACTION.get(kind, "build")))
	sb.set_meta("hover_text", str(ROOM_HOVER_TEXT.get(kind, str(entry["building"]).capitalize())))
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(fp.x, maxf(room.room_size.y, 1.8), fp.y)
	cs.shape = shape
	sb.add_child(cs)
	add_child(sb)
	_hitboxes[hitbox_name] = sb
	HarborArt.pop_in(room)


func _remove_plot_room(plot_id: String) -> void:
	if _dressing != null:
		_dressing.remove_entry("plot_" + plot_id)
	var raw_room: Variant = _plot_rooms.get(plot_id, null)
	_plot_rooms.erase(plot_id)
	var room := raw_room as Node
	if room != null and is_instance_valid(room):
		if _hovered == str(room.name):
			clear_hover()
		remove_child(room)
		room.queue_free()
	var hitbox_name := "PlotHitbox_" + plot_id
	var raw_sb: Variant = _hitboxes.get(hitbox_name, null)
	_hitboxes.erase(hitbox_name)
	var sb := raw_sb as Node
	if sb != null and is_instance_valid(sb):
		if _hovered == hitbox_name:
			clear_hover()
		remove_child(sb)
		sb.queue_free()


# ------------------------------------------------- tier / town / works ----

func _sync_tier() -> void:
	if sim == null or _harbor_set == null:
		return
	var tier := sim.get_harbor_tier()
	if _quay_cart != null:
		_quay_cart.visible = tier >= 3
	if tier == _last_tier:
		return
	var first := _last_tier == 0
	_last_tier = tier
	_harbor_set.apply_tier(tier, not first)


func _compute_town_signature() -> String:
	if sim == null or sim.town == null:
		return ""
	var ids: Array[String] = []
	for project in sim.town.get_projects():
		if bool(project.get("open", false)):
			ids.append(str(project.get("id", "")))
	ids.sort()
	return ",".join(ids)


func _sync_town_state() -> void:
	if _harbor_set == null or sim == null or sim.town == null:
		return
	var sig := _compute_town_signature()
	if sig == _town_signature:
		return
	_town_signature = sig
	var open_ids: Array = []
	if sig != "":
		for raw_id in sig.split(",", false):
			open_ids.append(str(raw_id))
	_harbor_set.apply_town_state(open_ids)


func sync_construction() -> void:
	if _construction_site == null or sim == null:
		return
	if not sim.is_constructing():
		if _construction_visible:
			_construction_visible = false
			_construction_site.visible = false
			if _construction_particles != null:
				_construction_particles.emitting = false
			if _labels != null and _construction_label != null:
				_labels.want(_construction_label, false)
		return
	var cons := sim.get_construction()
	var target_tier := clampi(int(cons.get("to_tier", sim.get_harbor_tier() + 1)), 1, 4)
	var spot: Vector3 = CONSTRUCTION_SPOTS.get(target_tier, CONSTRUCTION_SPOTS[2])
	_construction_site.position = spot
	var was := _construction_visible
	_construction_visible = true
	_construction_site.visible = true
	if not was:
		HarborArt.pop_in(_construction_site)
	if _construction_particles != null:
		_construction_particles.emitting = not _low_fx
	if _construction_label != null:
		var info := sim.get_tier_info(target_tier)
		var days_left := int(cons.get("days_left", 0))
		var days_total := maxi(1, int(cons.get("days_total", 5)))
		var progress := clampf(1.0 - float(days_left) / float(days_total), 0.15, 1.0)
		var scaffold := _construction_site.get_node_or_null("ScaffoldGroup") as Node3D
		if scaffold != null:
			scaffold.scale.y = lerpf(0.55, 1.0, progress)
		_construction_label.text = Loc.f("%s works\n%d day%s left", [
			str(info.get("name", "Harbor")),
			days_left,
			"" if days_left == 1 else "s",
		])
		if _labels != null:
			_labels.want(_construction_label, true)


func _build_boat_fx() -> void:
	if _boat_pivot != null:
		var built := _make_wake_mesh("BoatWake")
		_boat_wake = built["mesh"] as MeshInstance3D
		_boat_wake_mat = built["mat"] as StandardMaterial3D
		_boat_pivot.add_child(_boat_wake)
	# Mooring rope connecting pier bollard to moored boat bow (hidden while at sea)
	_mooring_rope = HarborArt.box("MooringRope", Vector3(0.032, 0.032, 1.0), Vector3.ZERO, HarborArt.mat(HarborArt.ROPE, 0.95))
	_mooring_rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mooring_rope)


func _make_wake_mesh(node_name: String) -> Dictionary:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.9, 3.6)
	mi.mesh = pm
	mi.position = Vector3(-2.3, -0.08, 0.0)
	mi.rotation.y = PI * 0.5
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.95, 0.99, 1.0, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 1.0, 1.0, 0.72))
	g.add_point(0.55, Color(0.92, 0.98, 1.0, 0.32))
	g.set_color(g.get_point_count() - 1, Color(0.92, 0.98, 1.0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.2)
	gt.fill_to = Vector2(0.5, 1.0)
	gt.width = 64
	gt.height = 64
	m.albedo_texture = gt
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	return {"mesh": mi, "mat": m}


func _update_wake(wake: MeshInstance3D, wake_mat: StandardMaterial3D, speed: float) -> void:
	if wake == null or wake_mat == null:
		return
	var alpha := clampf((speed - 0.15) * 0.45, 0.0, 0.68)
	wake.visible = alpha > 0.02
	if wake.visible:
		wake_mat.albedo_color.a = alpha
		wake.scale = Vector3(1.0 + alpha * 0.35, 1.0, 0.8 + alpha * 0.7)


func _update_mooring_rope() -> void:
	if _mooring_rope == null or _boat_pivot == null:
		return
	var dist_berth := _boat_pivot.position.distance_to(_berth_pos)
	var moored := dist_berth < 1.35
	_mooring_rope.visible = moored
	if not moored:
		return
	var ext := BoatModel.half_extents(_primary_hull_id)
	var bow := _boat_pivot.global_position + _boat_pivot.global_transform.basis * Vector3(-ext.x * 0.72, 0.42, -ext.y * 0.42)
	var from_pt := MOORING_BOLLARD
	var delta_v := bow - from_pt
	var length := maxf(delta_v.length(), 0.05)
	_mooring_rope.global_position = (from_pt + bow) * 0.5
	var dir := delta_v / length
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	_mooring_rope.global_transform.basis = Basis.looking_at(dir, up).scaled(Vector3(1.0, 1.0, length))


func _build_quay_cart() -> void:
	_quay_cart = Node3D.new()
	_quay_cart.name = "QuayCargoCart"
	_quay_cart.position = Vector3(-4.0, NAV_QUAY_Y, -6.15)
	_quay_cart.visible = false
	add_child(_quay_cart)
	var wood := HarborArt.mat(HarborArt.TIMBER, 0.9)
	var iron := HarborArt.mat(HarborArt.IRON, 0.55)
	var crate_col := HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.88)
	var accent := HarborArt.mat(HarborArt.SHED_OCHRE, 0.85)
	_quay_cart.add_child(HarborArt.box("Bed", Vector3(1.05, 0.10, 0.62), Vector3(0.0, 0.24, 0.0), wood))
	_quay_cart.add_child(HarborArt.box("Handle", Vector3(0.06, 0.55, 0.56), Vector3(-0.52, 0.50, 0.0), iron))
	for wx: float in [-0.36, 0.36]:
		for wz: float in [-0.30, 0.30]:
			var wh := HarborArt.cylinder("Wheel", 0.13, 0.07, Vector3(wx, 0.13, wz), iron, 8)
			wh.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			_quay_cart.add_child(wh)
	_quay_cart.add_child(HarborArt.box("CargoA", Vector3(0.42, 0.30, 0.44), Vector3(-0.18, 0.44, 0.0), crate_col))
	_quay_cart.add_child(HarborArt.box("CargoB", Vector3(0.36, 0.26, 0.42), Vector3(0.24, 0.42, 0.0), accent))
	HarborArt.merge_static(_quay_cart, "CartMesh", false)


func _build_construction_site() -> void:
	_construction_site = Node3D.new()
	_construction_site.name = "ConstructionSite"
	_construction_site.position = CONSTRUCTION_SPOTS[2]
	_construction_site.visible = false
	add_child(_construction_site)
	var timber := HarborArt.mat(HarborArt.TIMBER, 0.9)
	var timber_l := HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.88)
	var dark := HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	var scaffold := Node3D.new()
	scaffold.name = "ScaffoldGroup"
	_construction_site.add_child(scaffold)
	# Scaffold posts, beams and a plank deck (compact 1.34m wide frame for the quay gap)
	for px in [-0.55, 0.55]:
		for pz in [-0.42, 0.42]:
			scaffold.add_child(HarborArt.box("ScaffoldPost", Vector3(0.1, 1.5, 0.1), Vector3(px, 0.75, pz), dark))
	for pz in [-0.42, 0.42]:
		scaffold.add_child(HarborArt.box("ScaffoldBeam", Vector3(1.24, 0.09, 0.09), Vector3(0.0, 0.72, pz), timber))
		scaffold.add_child(HarborArt.box("ScaffoldBeam", Vector3(1.24, 0.09, 0.09), Vector3(0.0, 1.42, pz), timber))
	for px in [-0.55, 0.55]:
		scaffold.add_child(HarborArt.box("ScaffoldBeam", Vector3(0.09, 0.09, 0.94), Vector3(px, 1.42, 0.0), timber))
	for k in range(3):
		scaffold.add_child(HarborArt.box("ScaffoldPlank", Vector3(1.34, 0.05, 0.24), Vector3(0.0, 1.5, -0.28 + float(k) * 0.28), timber_l))
	var brace := HarborArt.box("ScaffoldBrace", Vector3(0.07, 1.6, 0.07), Vector3(-0.1, 0.69, -0.54), timber)
	brace.rotation_degrees = Vector3(0.0, 0.0, 38.0)
	scaffold.add_child(brace)
	# Ladder leaning on the front
	for lx in [0.0, 0.26]:
		var rail := HarborArt.box("LadderRail", Vector3(0.05, 1.45, 0.05), Vector3(lx, 0.72, 0.56), timber_l)
		rail.rotation_degrees = Vector3(-13.0, 0.0, 0.0)
		scaffold.add_child(rail)
	for k in range(4):
		var rung := HarborArt.box("LadderRung", Vector3(0.26, 0.05, 0.05), Vector3(0.13, 0.3 + float(k) * 0.33, 0.60 - float(k) * 0.075), timber_l)
		rung.rotation_degrees = Vector3(-13.0, 0.0, 0.0)
		scaffold.add_child(rung)
	# Materials pile (stored under the scaffold deck)
	var planks := HarborArt.model("survival-kit", "resource-planks", 1.25)
	planks.name = "MaterialPlanks"
	planks.position = Vector3(0.0, 0.02, 0.0)
	planks.rotation.y = 0.2
	_construction_site.add_child(planks)
	var crate := HarborArt.model("pirate-kit", "crate", 0.36)
	crate.name = "MaterialCrate"
	crate.position = Vector3(0.64, 0.02, -0.68)
	crate.rotation.y = PI * 0.5
	_construction_site.add_child(crate)
	var barrel := HarborArt.model("pirate-kit", "barrel", 0.32)
	barrel.name = "MaterialBarrel"
	barrel.position = Vector3(-0.68, 0.02, -0.68)
	_construction_site.add_child(barrel)
	# Builders hammering the scaffold (CharacterAnimator Work/PickUp + bone-attached hammer props)
	var worker_specs := [
		["mech_m", Vector3(-0.52, 0.0, 0.68), 0.0, "Work"],
		["villager_9", Vector3(0.56, 0.0, 0.68), 1.1, "PickUp"],
		["mech_f", Vector3(0.0, 0.0, -0.68), 2.3, "Work"],
	]
	for i in range(worker_specs.size()):
		var spec: Array = worker_specs[i]
		var wroot := Node3D.new()
		wroot.name = "Worker%d" % i
		wroot.position = spec[1]
		wroot.rotation.y = float([0.2, -0.2, 3.1][i])
		_construction_site.add_child(wroot)
		wroot.add_child(HarborArt.blob_shadow(0.34, 0.38))
		var wmodel := HarborArt.model("mini-characters", str(spec[0]), 1.5)
		wmodel.name = "Model"
		wroot.add_child(wmodel)
		var wanim := CharacterAnimator.attach(wmodel, 400 + i)
		if wanim != null:
			wanim.set_state(str(spec[3]), true, 0.9)
			if str(spec[3]) == "Work":
				var hammer := _make_hammer_prop()
				wanim.attach_prop_to_bone(hammer, "arm-right", Transform3D(Basis.IDENTITY, Vector3(0.0, -0.05, 0.14)))
		_construction_workers.append({"root": wroot, "model": wmodel, "anim": wanim, "phase": float(spec[2])})
	# Wood-chip / dust puff, off when effects quality is low
	_construction_particles = CPUParticles3D.new()
	_construction_particles.name = "DustPuff"
	_construction_particles.position = Vector3(0.1, 0.28, 0.6)
	_construction_particles.amount = 10
	_construction_particles.lifetime = 1.2
	_construction_particles.preprocess = 0.6
	_construction_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_construction_particles.emission_box_extents = Vector3(0.55, 0.08, 0.35)
	_construction_particles.direction = Vector3(0.2, 1.0, 0.1)
	_construction_particles.spread = 32.0
	_construction_particles.initial_velocity_min = 0.25
	_construction_particles.initial_velocity_max = 0.5
	_construction_particles.gravity = Vector3(0.05, 0.12, 0.0)
	_construction_particles.scale_amount_min = 0.5
	_construction_particles.scale_amount_max = 0.9
	var grad := Gradient.new()
	grad.set_color(0, Color(0.86, 0.78, 0.62, 0.0))
	grad.add_point(0.15, Color(0.82, 0.72, 0.54, 0.75))
	grad.set_color(grad.get_point_count() - 1, Color(0.86, 0.80, 0.68, 0.0))
	_construction_particles.color_ramp = grad
	var puff := SphereMesh.new()
	puff.radius = 0.06
	puff.height = 0.12
	puff.radial_segments = 6
	puff.rings = 3
	var pm := StandardMaterial3D.new()
	pm.vertex_color_use_as_albedo = true
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.roughness = 1.0
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	puff.material = pm
	_construction_particles.mesh = puff
	_construction_particles.emitting = false
	_construction_site.add_child(_construction_particles)
	if _labels != null:
		_construction_label = _labels.add("WorksSign", WorldLabels.Kind.SIGN, "ConstructionSite", _construction_site, _construction_site, 1.95)
	else:
		_construction_label = HarborArt.world_label("", 34, Color(1.0, 0.97, 0.90))
		_construction_label.name = "WorksSign"
		_construction_label.position = Vector3(0.0, 2.25, 0.0)
		_construction_label.pixel_size = 0.007
		_construction_site.add_child(_construction_label)
	_disable_shadows(_construction_site)


func set_low_effects(low: bool) -> void:
	_low_fx = low
	if _cold_room != null:
		_cold_room.set_low_effects(low)
	for raw_room: Variant in _plot_rooms.values():
		var r := raw_room as CutawayRoom
		if r != null and is_instance_valid(r):
			r.set_low_effects(low)
	if _construction_particles != null:
		_construction_particles.emitting = _construction_visible and not low
		_construction_particles.visible = not low


func _low_effects() -> bool:
	var s := get_node_or_null("/root/Settings")
	if s != null and s.has_method("is_low_effects"):
		return bool(s.call("is_low_effects"))
	return false


# ------------------------------------------------------------- navmesh ----

func _build_nav_region() -> void:
	_nav_region = NavigationRegion3D.new()
	_nav_region.name = "NavRegion"
	_nav_region.enabled = true
	add_child(_nav_region)


func _sync_nav() -> void:
	if sim == null or _nav_region == null:
		return
	var rooms := _built_plot_room_ids()
	var sig := "%d|%s" % [sim.get_harbor_tier(), ",".join(rooms)]
	if sig == _nav_signature:
		return
	_nav_signature = sig
	rebuild_navmesh()
	if _walk_map != null:
		_walk_map.set_rooms(_nav_obstacles())


## The walkable ground of the whole isle, made the first time someone needs it.
func get_walk_map() -> WalkMap:
	if _walk_map == null:
		_walk_map = WalkMap.new()
		_walk_map.build(_nav_zones(), _nav_zone_y)
		_walk_map.set_rooms(_nav_obstacles())
	return _walk_map


func _built_plot_room_ids() -> Array[String]:
	var ids: Array[String] = []
	for key in _plot_rooms.keys():
		ids.append(str(key))
	ids.sort()
	return ids


func rebuild_navmesh() -> void:
	if _nav_region == null:
		return
	var nav_mesh := NavigationMesh.new()
	nav_mesh.cell_size = NAV_CELL
	nav_mesh.cell_height = NAV_CELL
	nav_mesh.agent_radius = 0.26
	nav_mesh.agent_height = 1.5
	nav_mesh.agent_max_climb = 0.3
	var obstacles := _nav_obstacles()
	var verts := PackedVector3Array()
	var vert_index: Dictionary = {}
	var polys: Array[PackedInt32Array] = []
	for zone in _nav_zones():
		var rect: Rect2 = zone["rect"]
		var kind := str(zone["kind"])
		var ix0 := int(round(rect.position.x / NAV_CELL))
		var ix1 := int(round(rect.end.x / NAV_CELL))
		var iz0 := int(round(rect.position.y / NAV_CELL))
		var iz1 := int(round(rect.end.y / NAV_CELL))
		var w := ix1 - ix0
		var h := iz1 - iz0
		if w <= 0 or h <= 0:
			continue
		var walk := PackedByteArray()
		walk.resize(w * h)
		for j in range(h):
			for i in range(w):
				var cx := (float(ix0 + i) + 0.5) * NAV_CELL
				var cz := (float(iz0 + j) + 0.5) * NAV_CELL
				var ok := true
				for o in obstacles:
					if o.has_point(Vector2(cx, cz)):
						ok = false
						break
				walk[j * w + i] = 1 if ok else 0
		# One quad per walkable cell, sharing grid vertices with its neighbours so the
		# navigation region stitches cells and zones into one connected graph.
		for j in range(h):
			for i in range(w):
				if walk[j * w + i] == 0:
					continue
				var x0 := float(ix0 + i) * NAV_CELL
				var x1 := x0 + NAV_CELL
				var z0 := float(iz0 + j) * NAV_CELL
				var z1 := z0 + NAV_CELL
				var p0 := Vector3(x0, _nav_zone_y(kind, z0), z0)
				var p1 := Vector3(x1, _nav_zone_y(kind, z0), z0)
				var p2 := Vector3(x1, _nav_zone_y(kind, z1), z1)
				var p3 := Vector3(x0, _nav_zone_y(kind, z1), z1)
				var poly := PackedInt32Array()
				for p in [p0, p1, p2, p3]:
					var key := "%.3f|%.3f|%.3f" % [p.x, p.y, p.z]
					if not vert_index.has(key):
						vert_index[key] = verts.size()
						verts.append(p)
					poly.append(int(vert_index[key]))
				polys.append(poly)
	nav_mesh.vertices = verts
	for poly in polys:
		nav_mesh.add_polygon(poly)
	_nav_region.navigation_mesh = nav_mesh
	for actor in _staff_actors:
		actor["nav_target_key"] = ""


func _nav_zones() -> Array[Dictionary]:
	# All rect edges sit on the NAV_CELL (0.25 m) grid so shared zone edges use the
	# same vertices and the navigation map stitches piers, gangway, quay and boardwalk.
	return [
		{"name": "pier", "rect": Rect2(-5.5, -4.25, 11.0, 8.5), "kind": "pier"},
		{"name": "finger", "rect": Rect2(2.75, 4.25, 3.0, 3.25), "kind": "finger"},
		{"name": "quay", "rect": Rect2(-12.5, -9.75, 25.0, 4.5), "kind": "quay"},
		{"name": "gangway", "rect": Rect2(-1.75, -5.25, 1.5, 1.0), "kind": "ramp"},
		{"name": "boardwalk_link", "rect": Rect2(5.5, -5.25, 1.0, 1.0), "kind": "quay"},
		{"name": "boardwalk_ramp", "rect": Rect2(5.5, -4.25, 1.0, 0.75), "kind": "boardwalk_ramp"},
		{"name": "boardwalk", "rect": Rect2(5.5, -3.5, 1.0, 7.75), "kind": "pier"},
	]


func _nav_zone_y(kind: String, z: float) -> float:
	match kind:
		"quay":
			return NAV_QUAY_Y
		"ramp":
			return lerpf(NAV_PIER_Y, NAV_QUAY_Y, clampf((-4.25 - z) / 1.0, 0.0, 1.0))
		"boardwalk_ramp":
			return lerpf(NAV_QUAY_Y, NAV_PIER_Y, clampf((z + 4.25) / 0.75, 0.0, 1.0))
		"finger":
			return lerpf(NAV_PIER_Y, NAV_FINGER_Y, clampf((z - 4.25) / 0.5, 0.0, 1.0))
	return NAV_PIER_Y


func _nav_obstacles() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if sim == null:
		return out
	for plot in sim.get_plots():
		var pid := str(plot.get("id", ""))
		var include := pid in STARTER_PLOTS
		if not include and sim != null:
			include = _is_plot_room_built(plot)
		if not include:
			continue
		var center := _plot_pos(plot)
		var size := _plot_size(plot)
		out.append(Rect2(
			center.x - size.x * 0.5 - NAV_OBSTACLE_MARGIN,
			center.z - size.y * 0.5 - NAV_OBSTACLE_MARGIN,
			size.x + NAV_OBSTACLE_MARGIN * 2.0,
			size.y + NAV_OBSTACLE_MARGIN * 2.0))
	return out


func _floor_y_at(x: float, z: float) -> float:
	if x >= -1.75 and x <= -0.25 and z > -5.25 and z < -4.25:
		return _nav_zone_y("ramp", z)
	if x >= 5.5 and x <= 6.5:
		if z > -5.25 and z <= -4.25:
			return NAV_QUAY_Y
		if z > -4.25 and z < -3.5:
			return _nav_zone_y("boardwalk_ramp", z)
		if z >= -3.5 and z <= 4.25:
			return NAV_PIER_Y
	if x >= 2.75 and x <= 5.75 and z > 4.25:
		return _nav_zone_y("finger", z)
	if absf(x) <= 12.5 and z >= -9.75 and z <= -5.25:
		return NAV_QUAY_Y
	return NAV_PIER_Y


func get_nav_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	if not is_inside_tree():
		return PackedVector3Array()
	var map := get_world_3d().navigation_map
	if map.get_id() == 0:
		return PackedVector3Array()
	return NavigationServer3D.map_get_path(map, from, to, true)


func is_nav_point_walkable(pos: Vector3) -> bool:
	if sim == null:
		return false
	var xz := Vector2(pos.x, pos.z)
	var zone_kind := ""
	for zone in _nav_zones():
		var rect: Rect2 = zone["rect"]
		if xz.x >= rect.position.x - 0.001 and xz.x <= rect.end.x + 0.001 and xz.y >= rect.position.y - 0.001 and xz.y <= rect.end.y + 0.001:
			zone_kind = str(zone["kind"])
			break
	if zone_kind == "":
		return false
	if absf(pos.y - _nav_zone_y(zone_kind, pos.z)) > 0.35:
		return false
	for o in _nav_obstacles():
		if o.has_point(xz):
			return false
	return true


# -------------------------------------------------------------- build ----

func _plot_pos(plot: Dictionary) -> Vector3:
	var raw: Variant = plot.get("position", [])
	if typeof(raw) == TYPE_ARRAY and (raw as Array).size() >= 3:
		var arr := raw as Array
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3.ZERO


func _plot_size(plot: Dictionary) -> Vector2:
	var raw: Variant = plot.get("footprint", [])
	if typeof(raw) == TYPE_ARRAY and (raw as Array).size() >= 2:
		var arr := raw as Array
		return Vector2(float(arr[0]), float(arr[1]))
	return Vector2(3.0, 3.0)


func _plot_rotation(plot: Dictionary) -> float:
	return float(plot.get("rotation", 0.0))


func _plot_xform(plot: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _plot_rotation(plot)), _plot_pos(plot))


func _cold_popup_pos() -> Vector3:
	var plot: Dictionary = sim.get_plot("c") if sim != null else {}
	var pos := _plot_pos(plot) if not plot.is_empty() else Vector3(3.25, 0.9, 0.45)
	return pos + Vector3(0.0, 2.5, 0.0)


func _build_rooms() -> void:
	# 1. Cold Store (plot C): slate-blue metal-clad cut-away building with frosty interior light
	var plot_c: Dictionary = sim.get_plot("c")
	var cold_xf := _plot_xform(plot_c) if not plot_c.is_empty() else Transform3D(Basis.IDENTITY, Vector3(3.25, 0.9, 0.45))
	_cold_room = CutawayRoom.new()
	_cold_room.name = "ColdStore"
	_cold_room.time_of_day = time_of_day
	_cold_room.room_kind = "cold"
	_cold_room.room_size = Vector3(3.2, 2.1, 3.1)
	_cold_room.wall_thickness = 0.18
	_cold_room.floor_texture = _load_tex("cold_tile.png")
	_cold_room.wall_texture = _load_tex("wall_cold_metal.png")
	_cold_room.wall_tint = Color(0.62, 0.74, 0.82)
	_cold_room.interior_light_color = HarborArt.FROST
	_cold_room.interior_light_energy = 0.8
	_cold_room.door_wall = "South"
	_cold_room.position = cold_xf.origin
	_cold_room.rotation.y = cold_xf.basis.get_euler().y
	add_child(_cold_room) # builds itself in _ready()

	_crates_root = Node3D.new()
	_crates_root.name = "LiveCrates"
	_crates_root.position = cold_xf.origin
	_crates_root.rotation.y = cold_xf.basis.get_euler().y
	add_child(_crates_root)

	# 2. Smokehouse pad + building (plot D)
	var plot_d: Dictionary = sim.get_plot("d")
	var d_xf := _plot_xform(plot_d) if not plot_d.is_empty() else Transform3D(Basis.IDENTITY, Vector3(3.3, 0.96, -2.75))
	var d_fp := _plot_size(plot_d) if not plot_d.is_empty() else Vector2(3.0, 2.4)
	var d_rot := d_xf.basis.get_euler().y
	var smoker_pad := HarborArt.box("SmokerPad", Vector3(d_fp.x, 0.12, d_fp.y), d_xf.origin,
		HarborArt.tex_mat(_load_tex("proc_stone.png"), Color(0.80, 0.78, 0.74), Vector3(2.0, 2.0, 1.0), 0.92))
	smoker_pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(smoker_pad)

	_smoker_unbuilt_group = Node3D.new()
	_smoker_unbuilt_group.name = "SmokerUnbuilt"
	_smoker_unbuilt_group.position = d_xf.origin
	_smoker_unbuilt_group.rotation.y = d_rot
	add_child(_smoker_unbuilt_group)
	var planks := HarborArt.model("survival-kit", "resource-planks", 2.6)
	planks.position = Vector3(-0.3, 0.06, -0.05)
	planks.rotation.y = 0.4
	_smoker_unbuilt_group.add_child(planks)
	var planks2 := HarborArt.model("survival-kit", "resource-planks", 2.6)
	planks2.position = Vector3(-0.3, 0.29, 0.0)
	planks2.rotation.y = 0.2
	_smoker_unbuilt_group.add_child(planks2)
	var sign := HarborArt.model("survival-kit", "signpost", 2.8)
	sign.position = Vector3(1.0, 0.06, 0.85)
	sign.rotation.y = -0.4
	_smoker_unbuilt_group.add_child(sign)
	var stake_mat := HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.9)
	for sp in [Vector3(-1.3, 0.34, -1.05), Vector3(1.3, 0.34, -1.05), Vector3(-1.3, 0.34, 1.05), Vector3(1.3, 0.34, 1.05)]:
		_smoker_unbuilt_group.add_child(HarborArt.box("Stake", Vector3(0.07, 0.6, 0.07), sp, stake_mat))
	var tape := HarborArt.mat(Color(0.95, 0.62, 0.2), 0.8)
	_smoker_unbuilt_group.add_child(HarborArt.box("Tape", Vector3(2.6, 0.03, 0.03), Vector3(0.0, 0.54, -1.05), tape))
	_smoker_unbuilt_group.add_child(HarborArt.box("Tape", Vector3(2.6, 0.03, 0.03), Vector3(0.0, 0.54, 1.05), tape))
	var shovel := HarborArt.model("survival-kit", "tool-shovel", 3.0)
	shovel.position = Vector3(0.7, 0.06, -0.55)
	shovel.rotation = Vector3(0.0, 0.6, 0.35)
	_smoker_unbuilt_group.add_child(shovel)
	HarborArt.set_cast_shadow(_smoker_unbuilt_group, false)
	HarborArt.merge_static(_smoker_unbuilt_group, "UnbuiltTrim")

	_smoker_built_group = Node3D.new()
	_smoker_built_group.name = "SmokerBuilt"
	_smoker_built_group.position = d_xf.origin
	_smoker_built_group.rotation.y = d_rot
	_smoker_built_group.visible = false
	add_child(_smoker_built_group)
	var brick := HarborArt.tex_mat(_load_tex("brick_smoker.png"), Color(0.92, 0.70, 0.60), Vector3(1.5, 1.5, 1.0), 0.9)
	_smoker_built_group.add_child(HarborArt.box("SmokerBody", Vector3(1.8, 1.6, 1.5), Vector3(0.0, 0.86, -0.15), brick))
	_smoker_built_group.add_child(HarborArt.box("RoofEaves", Vector3(2.1, 0.08, 1.8), Vector3(0.0, 1.70, -0.15), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))
	_smoker_built_group.add_child(HarborArt.gable_roof("SmokerRoof", 2.1, 1.8, 0.7, Vector3(0.0, 2.08, -0.15), HarborArt.mat(HarborArt.ROOF_DARK, 0.85)))
	_smoker_built_group.add_child(HarborArt.box("SmokerChimney", Vector3(0.42, 1.5, 0.42), Vector3(0.45, 2.24, -0.45), brick))
	_smoker_built_group.add_child(HarborArt.box("ChimneyCap", Vector3(0.52, 0.08, 0.52), Vector3(0.45, 3.02, -0.45), HarborArt.mat(HarborArt.IRON, 0.6)))
	# Firebox door with ember glow
	_ember_mat = StandardMaterial3D.new()
	_ember_mat.albedo_color = Color(0.25, 0.1, 0.05)
	_ember_mat.emission_enabled = true
	_ember_mat.emission = HarborArt.EMBER
	_ember_mat.emission_energy_multiplier = 0.6
	_smoker_built_group.add_child(HarborArt.box("FireDoorFrame", Vector3(0.8, 0.7, 0.06), Vector3(0.0, 0.54, 0.62), HarborArt.mat(HarborArt.IRON, 0.5)))
	_smoker_built_group.add_child(HarborArt.box("FireGlow", Vector3(0.6, 0.5, 0.08), Vector3(0.0, 0.54, 0.63), _ember_mat))
	_ember_light = OmniLight3D.new()
	_ember_light.position = Vector3(0.0, 0.54, 1.05)
	_ember_light.light_color = HarborArt.EMBER
	_ember_light.omni_range = 3.5
	_ember_light.light_cull_mask = 1
	_smoker_built_group.add_child(_ember_light)
	# Drying rack with smoked fish swinging gently
	var rack_mat := HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	_smoker_built_group.add_child(HarborArt.box("RackPostA", Vector3(0.08, 1.4, 0.08), Vector3(1.25, 0.74, -0.85), rack_mat))
	_smoker_built_group.add_child(HarborArt.box("RackPostB", Vector3(0.08, 1.4, 0.08), Vector3(1.25, 0.74, 0.75), rack_mat))
	_smoker_built_group.add_child(HarborArt.box("RackBar", Vector3(0.06, 0.06, 1.7), Vector3(1.25, 1.39, -0.05), rack_mat))
	# Four hanging smoked fish batched into one swaying mesh (-3 draw calls).
	var fish_hang := Node3D.new()
	fish_hang.name = "SmokerFish"
	fish_hang.position = Vector3(1.25, 1.37, -0.05)
	fish_hang.set_meta("no_batch", true)
	_smoker_built_group.add_child(fish_hang)
	var fb := WorldBatch.new()
	var fish_rot := Basis.from_euler(Vector3(deg_to_rad(90.0), 0.0, 0.0)).scaled(Vector3.ONE * 0.7)
	for k in range(4):
		fb.model_xf("food-kit", "fish", Transform3D(fish_rot, Vector3(0.0, -0.05, -0.60 + float(k) * 0.4)))
	fish_hang.add_child(fb.node("HangingFishMesh", HarborArt.batch_material(0.86), false))
	_hanging_fish.append(fish_hang)
	# Chimney smoke (CPU particles are WebGL2-safe)
	_smoke = CPUParticles3D.new()
	_smoke.name = "ChimneySmoke"
	_smoke.position = Vector3(0.45, 3.09, -0.45)
	_smoke.amount = 18
	_smoke.lifetime = 3.6
	_smoke.preprocess = 2.0
	_smoke.direction = Vector3(0.25, 1.0, 0.1)
	_smoke.spread = 12.0
	_smoke.initial_velocity_min = 0.6
	_smoke.initial_velocity_max = 0.9
	_smoke.gravity = Vector3(0.18, 0.12, 0.0)
	_smoke.damping_min = 0.1
	_smoke.damping_max = 0.2
	_smoke.scale_amount_min = 0.7
	_smoke.scale_amount_max = 1.0
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.35))
	sc.add_point(Vector2(1.0, 1.6))
	_smoke.scale_amount_curve = sc
	var grad := Gradient.new()
	grad.set_color(0, Color(0.80, 0.78, 0.76, 0.0))
	grad.add_point(0.12, Color(0.78, 0.76, 0.74, 0.75))
	grad.set_color(grad.get_point_count() - 1, Color(0.85, 0.85, 0.86, 0.0))
	_smoke.color_ramp = grad
	var puff := SphereMesh.new()
	puff.radius = 0.32
	puff.height = 0.58
	puff.radial_segments = 8
	puff.rings = 4
	var pm := StandardMaterial3D.new()
	pm.vertex_color_use_as_albedo = true
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.roughness = 1.0
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	puff.material = pm
	_smoke.mesh = puff
	_smoke.emitting = false
	_smoker_built_group.add_child(_smoke)
	_smoker_built_group.add_child(RoomDecor.smokehouse().node("SmokerYard", HarborArt.shared_batch_material()))
	# Trim, roof, eaves and racks -> one mesh (keeps shadow); brick body, ember glow and fish stay.
	for fish_root in _hanging_fish:
		HarborArt.set_cast_shadow(fish_root, false)
	HarborArt.merge_static(_smoker_built_group, "SmokerTrim", true)
	(_smoker_built_group.get_node("FireGlow") as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 3. Net Loft (plot B): open timber shelter with ochre roof, draped nets and floats
	var plot_b: Dictionary = sim.get_plot("b")
	var b_xf := _plot_xform(plot_b) if not plot_b.is_empty() else Transform3D(Basis.IDENTITY, Vector3(-4.2, 0.95, 2.4))
	_net_loft_xf = b_xf
	var b_fp := _plot_size(plot_b) if not plot_b.is_empty() else Vector2(2.4, 2.8)
	var b_rot := b_xf.basis.get_euler().y
	var loft_pad := HarborArt.box("NetLoftPad", Vector3(b_fp.x, 0.1, b_fp.y), b_xf.origin,
		HarborArt.tex_mat(_load_tex("loft_timber.png"), Color(0.9, 0.8, 0.68), Vector3(2.0, 2.0, 1.0), 0.88))
	loft_pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(loft_pad)
	var loft_frame := Node3D.new()
	loft_frame.name = "NetLoftFrame"
	add_child(loft_frame)
	var post_mat := HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	for px in [-1.1, 1.1]:
		for pz in [-1.3, 1.3]:
			loft_frame.add_child(HarborArt.box("LoftPost", Vector3(0.14, 2.1, 0.14), b_xf * Vector3(px, 1.05, pz), post_mat))
	for pz in [-1.3, 1.3]:
		var beam := HarborArt.box("LoftBeam", Vector3(2.5, 0.12, 0.14), b_xf * Vector3(0.0, 2.10, pz), post_mat)
		beam.rotation.y = b_rot
		loft_frame.add_child(beam)
	var roof := HarborArt.gable_roof("LoftRoof", 2.8, 3.1, 0.8, b_xf * Vector3(0.0, 2.55, 0.0), HarborArt.mat(HarborArt.SHED_OCHRE, 0.85))
	roof.rotation_degrees = Vector3(0.0, 0.0, 0.0)
	roof.rotation.y = b_rot
	loft_frame.add_child(roof)
	var wind_shader := load("res://shaders/wind_sway.gdshader") as Shader
	var net_bm := BoxMesh.new()
	net_bm.size = Vector3(0.06, 1.5, 2.4)
	net_bm.subdivide_height = 6
	net_bm.subdivide_depth = 6
	var net_rack := MeshInstance3D.new()
	net_rack.name = "NetRack"
	net_rack.mesh = net_bm
	net_rack.position = b_xf * Vector3(-1.05, 1.20, 0.0)
	net_rack.rotation.y = b_rot
	_net_rack_mat = ShaderMaterial.new()
	_net_rack_mat.shader = wind_shader
	_net_rack_mat.set_shader_parameter("albedo_color", Color(0.22, 0.40, 0.36, 0.92))
	_net_rack_mat.set_shader_parameter("anchor_x", -0.03)
	_net_rack_mat.set_shader_parameter("flutter_speed", 2.2)
	net_rack.material_override = _net_rack_mat
	net_rack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(net_rack)
	var float_mat := HarborArt.mat(Color(0.95, 0.50, 0.18), 0.6)
	for k in range(6):
		var fl := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.09
		sm.height = 0.18
		sm.radial_segments = 8
		sm.rings = 4
		fl.mesh = sm
		fl.position = b_xf * Vector3(-1.0, 1.93, -1.0 + float(k) * 0.4)
		fl.material_override = float_mat
		loft_frame.add_child(fl)
	# Posts, beams, roof and the six floats -> one vertex-coloured mesh (keeps shadow).
	HarborArt.merge_static(loft_frame, "NetLoftMesh", true)
	var lobster := HarborArt.model("pirate-kit", "crate", 0.32)
	lobster.position = b_xf * Vector3(0.6, 0.05, -0.8)
	lobster.rotation.y = b_rot
	add_child(lobster)
	HarborArt.set_cast_shadow(lobster, false)

	_net_loft_first_node = _add_loft_decor("NetLoftFirstGear", 1, b_xf)
	_net_loft_upgrade_node = _add_loft_decor("NetLoftGearBox", 2, b_xf)
	_net_loft_upgrade_node.visible = false

	_build_edge_boardwalk()

	_staff_root = Node3D.new()
	_staff_root.name = "HiredStaff"
	add_child(_staff_root)


func _add_loft_decor(node_name: String, level: int, xf: Transform3D) -> Node3D:
	var holder := Node3D.new()
	holder.name = node_name
	holder.transform = xf
	add_child(holder)
	var glow := WorldBatch.glow_material(0.35)
	if time_of_day != null:
		time_of_day.register_glow_material(glow, 0.25, 1.6)
	holder.add_child(RoomDecor.net_loft(level).node("LoftDecorMesh", glow))
	return holder


## The parts of the diorama that stand outdoors follow the season (#116).
func paint_season() -> void:
	for part: String in ["SmokerBuilt", "NetLoftFrame", "EdgeBoardwalk"]:
		SeasonPaint.paint(get_node(part))


## East edge boardwalk: a real staff lane from the quay to the finger pier around the
## starter buildings (the pier deck itself is too tight for a nav route).
func _build_edge_boardwalk() -> void:
	var holder := Node3D.new()
	holder.name = "EdgeBoardwalk"
	add_child(holder)
	var timber := HarborArt.mat(HarborArt.TIMBER, 0.9)
	var timber_l := HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.9)
	var dark := HarborArt.mat(HarborArt.TIMBER_DARK, 0.92)
	var piling := HarborArt.mat(HarborArt.PILING, 0.95)
	# Flat deck along the pier east edge
	holder.add_child(HarborArt.box("BoardwalkDeck", Vector3(1.0, 0.12, 7.75), Vector3(6.0, 0.86, 0.375), timber_l))
	holder.add_child(HarborArt.box("BoardwalkFasciaE", Vector3(0.1, 0.2, 7.75), Vector3(6.45, 0.82, 0.375), dark))
	holder.add_child(HarborArt.box("BoardwalkFasciaW", Vector3(0.08, 0.18, 7.75), Vector3(5.54, 0.82, 0.375), dark))
	# Ramp from the quay top (z = -4.25, y = 1.16) down to the deck (z = -3.5, y = 0.92)
	var ramp := HarborArt.box("BoardwalkRamp", Vector3(1.0, 0.1, 0.82), Vector3(6.0, 0.99, -3.875), timber)
	ramp.rotation_degrees = Vector3(17.7, 0.0, 0.0)
	holder.add_child(ramp)
	for rx in [5.56, 6.44]:
		var rail := HarborArt.box("BoardwalkRampRail", Vector3(0.06, 0.07, 0.84), Vector3(rx, 1.06, -3.875), dark)
		rail.rotation_degrees = Vector3(17.7, 0.0, 0.0)
		holder.add_child(rail)
	# Support posts in the water
	for pz in [-3.2, -0.6, 2.0, 3.8]:
		holder.add_child(HarborArt.box("BoardwalkPost", Vector3(0.14, 1.5, 0.14), Vector3(6.36, 0.18, pz), piling))
	# Fence rope posts along the outer edge
	for pz in [-2.6, -0.2, 2.2, 4.0]:
		holder.add_child(HarborArt.box("BoardwalkRailPost", Vector3(0.08, 0.55, 0.08), Vector3(6.4, 1.18, pz), dark))
	holder.add_child(HarborArt.box("BoardwalkRailRope", Vector3(0.04, 0.04, 6.7), Vector3(6.4, 1.38, 0.7), HarborArt.mat(HarborArt.ROPE, 0.95)))
	# Deck, ramp, posts and rails -> one vertex-coloured mesh (keeps its shadow).
	HarborArt.merge_static(holder, "BoardwalkMesh", true)


func _disable_shadows(node: Node) -> void:
	HarborArt.set_cast_shadow(node, false)


func _build_berth_chip() -> void:
	if _labels != null:
		_berth_chip = _labels.add("BerthTripChip", WorldLabels.Kind.CHIP, "BoatHitbox", self, _boat_pivot, BoatModel.label_height(_primary_hull_id))
	else:
		_berth_chip = HarborArt.world_label("", 34, Color(1.0, 0.97, 0.90))
		_berth_chip.name = "BerthTripChip"
		_berth_chip.position = _berth_pos + Vector3(0.0, 3.2, 0.0)
		_berth_chip.pixel_size = 0.008
		_berth_chip.visible = false
		add_child(_berth_chip)


func _build_record_board() -> void:
	_record_board = RecordBoard.new()
	_record_board.position = RECORD_BOARD_POS
	add_child(_record_board)
	_record_board.setup(sim)
	var rb_hb := _record_board.get_hitbox()
	if rb_hb != null:
		_hitboxes[RecordBoard.HITBOX_NAME] = rb_hb


func _build_hover_label() -> void:
	pass # Managed by WorldLabels


func _build_click_hitboxes() -> void:
	var pa: Dictionary = sim.get_plot("a") if sim != null else {}
	var pb: Dictionary = sim.get_plot("b") if sim != null else {}
	var pc: Dictionary = sim.get_plot("c") if sim != null else {}
	var pd: Dictionary = sim.get_plot("d") if sim != null else {}
	var pos_a := (_plot_pos(pa) if not pa.is_empty() else Vector3(-1.4, 0.9, -0.7)) + Vector3(0.0, 1.4, 0.0)
	var pos_b := (_plot_pos(pb) if not pb.is_empty() else Vector3(-4.2, 0.95, 2.4)) + Vector3(0.0, 0.85, 0.0)
	var pos_c := (_plot_pos(pc) if not pc.is_empty() else Vector3(3.25, 0.9, 0.45)) + Vector3(0.0, 1.0, 0.0)
	var pos_d := (_plot_pos(pd) if not pd.is_empty() else Vector3(3.3, 0.96, -2.75)) + Vector3(0.0, 1.04, 0.0)
	var fp_a := _plot_size(pa) if not pa.is_empty() else Vector2(5.2, 4.4)
	var fp_b := _plot_size(pb) if not pb.is_empty() else Vector2(2.4, 2.8)
	var fp_c := _plot_size(pc) if not pc.is_empty() else Vector2(3.2, 3.1)
	var fp_d := _plot_size(pd) if not pd.is_empty() else Vector2(3.0, 2.4)
	var boxes := [
		["OfficeHitbox", Vector3(fp_a.x, 2.8, fp_a.y), pos_a, "trip"],
		["ColdStoreHitbox", Vector3(fp_c.x, 2.0, fp_c.y), pos_c, "stock"],
		["SmokerHitbox", Vector3(fp_d.x, 2.2, fp_d.y), pos_d, "build"],
		["NetLoftHitbox", Vector3(fp_b.x, 1.8, fp_b.y), pos_b, "netloft"],
		["OwnerHitbox", Vector3(1.2, 2.0, 1.2), Vector3(4.2, 1.8, 6.6), "fish"],
		["BoatHitbox", Vector3(4.5, 2.2, 2.2), Vector3(_berth_pos.x, 1.1, _berth_pos.z), "trip"],
	]
	for b in boxes:
		var sb := StaticBody3D.new()
		sb.name = b[0]
		sb.position = b[2]
		sb.set_meta("diorama_action", b[3])
		if b[0] == "BoatHitbox" and _boat_pivot != null:
			sb.set_meta("follow_node", _boat_pivot)
			sb.set_meta("hover_height", BoatModel.label_height(_primary_hull_id))
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = b[1]
		cs.shape = shape
		sb.add_child(cs)
		add_child(sb)
		_hitboxes[b[0]] = sb


func _make_hammer_prop() -> Node3D:
	var root := Node3D.new()
	root.name = "BuilderHammer"
	root.add_child(HarborArt.cylinder("Handle", 0.014, 0.22, Vector3(0.0, 0.11, 0.0), HarborArt.mat(HarborArt.TIMBER, 0.9), 6))
	root.add_child(HarborArt.box("Head", Vector3(0.045, 0.045, 0.11), Vector3(0.0, 0.22, 0.0), HarborArt.mat(HarborArt.IRON, 0.5)))
	HarborArt.set_cast_shadow(root, false)
	HarborArt.merge_static(root, "HammerMesh", false)
	return root


func _build_staff_figure(member: Dictionary, index: int) -> Dictionary:
	var root := Node3D.new()
	root.name = "Staff_" + str(member["id"])
	var model_name: String = str(member.get("model", CharacterLook.FALLBACK))
	var model := HarborArt.model("mini-characters", model_name, STAFF_SCALE)
	root.add_child(model)
	root.add_child(HarborArt.blob_shadow(0.4, 0.4))
	var anim := CharacterAnimator.attach(model, 200 + index)
	# Carried crate attached to the hand bone via BoneAttachment3D (M17 #98)
	var crate := Node3D.new()
	crate.name = "CarriedCrate"
	var crate_mesh := HarborArt.model("pirate-kit", "crate", 0.16)
	crate.add_child(crate_mesh)
	var tag := HarborArt.box("CarryGradeTag", Vector3(0.11, 0.07, 0.015), Vector3(0.0, 0.08, 0.11), HarborArt.mat(GRADE_COLORS["B"], 0.6))
	crate.add_child(tag)
	crate.visible = false
	HarborArt.set_cast_shadow(crate, false)
	if anim != null:
		anim.attach_prop_to_bone(crate, "arm-right", Transform3D(Basis.IDENTITY, Vector3(-0.08, 0.04, 0.16)))
	else:
		crate.position = Vector3(0.0, 0.55, 0.32)
		root.add_child(crate)
	var first_name := str(member.get("name", "Crew")).split(" ")[0]
	var sid := str(member.get("id", ""))
	if _labels != null:
		var lbl := _labels.add("Nameplate", WorldLabels.Kind.NAME, "Staff_" + sid, root, root, 1.55)
		lbl.text = first_name
	else:
		var lbl := HarborArt.world_label(first_name, 26, WorldLabels.CREAM, WorldLabels.INK)
		lbl.outline_size = 18
		lbl.position = Vector3(0.0, 1.62, 0.0)
		lbl.pixel_size = 0.006
		lbl.no_depth_test = false
		root.add_child(lbl)
	return {"root": root, "model": model, "anim": anim, "crate": crate, "crate_tag": tag}


func _load_tex(filename: String) -> Texture2D:
	var path := TEX_DIR + filename
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null

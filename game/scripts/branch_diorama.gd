class_name BranchDiorama
extends Node3D
## Live diorama of a branch harbor (M16): its scenery set, the prebuilt rooms
## on three plots, grade-tagged crates, boats at their berths, crew, the
## harbor manager in the office and the ferry. The host shows one of these
## instead of HarborDiorama while the player looks at a branch.

signal object_clicked(action: String)

const SETS: Dictionary = {
	"saltbridge": "res://scripts/saltbridge_set.gd",
	"kestrel_rock": "res://scripts/kestrel_set.gd",
}
const MAX_CRATES: int = 12
const MAX_WALKERS: int = 6
const WALK_SPEED: float = 1.1
## First and last BranchSet.WAYPOINTS of each job's stretch of the deck: the
## office is west, the cold store in the middle, plot C east.
const ROLE_BEATS: Dictionary = {
	"skipper": Vector2i(0, 1), "clerk": Vector2i(0, 1), "mechanic": Vector2i(0, 2),
	"deckhand": Vector2i(1, 4), "processor": Vector2i(2, 3), "cook": Vector2i(4, 5),
}
const FERRY_SPEED: float = 5.0
const MANAGER_SPOT := Vector3(-0.6, 0.12, 0.9) # inside the office, by the desk
## Non-clipping berths clearing each other, the deck, finger pier and ferry for all hulls.
const BRANCH_BERTHS: Array[Vector3] = [
	Vector3(-3.2, 0.15, 4.6),
	Vector3(-7.4, 0.15, 8.6),
	Vector3(9.6, 0.15, 7.8),
]
const BRANCH_SEA_SPOTS: Array[Vector3] = [
	Vector3(-9.0, 0.15, 14.5),
	Vector3(-13.0, 0.15, 18.0),
	Vector3(10.5, 0.15, 17.5),
]

const POT_STACK := Vector3(6.6, 1.0, 1.6)
const POT_BUOYS: Array[Vector3] = [
	Vector3(-10.4, 0.05, 3.2), Vector3(-11.6, 0.05, 5.0), Vector3(-10.2, 0.05, 6.4),
	Vector3(-12.6, 0.05, 3.4), Vector3(-11.8, 0.05, 7.2), Vector3(-13.2, 0.05, 5.4),
]

var sim: HarborSim
var harbor_id: String = ""
var scenery: BranchSet
var time_of_day: TimeOfDay

var _rooms: Dictionary = {} # plot id -> CutawayRoom
var _smokehouse: Node3D
var _smoke: CPUParticles3D
var _ember_mat: StandardMaterial3D
var _plot_sign: Node3D
var _plot_c_building: String = "unset"
var _crates_root: Node3D
var _crate_count: int = 0
var _boats: Dictionary = {} # boat id -> {node, model, chip, berth, phase, hull}
var _staff_root: Node3D
var _walkers: Array[Dictionary] = []
var _figures: Array[Dictionary] = [] # the walkers and the manager
var _staff_signature: String = ""
var _ferry: Node3D
var _ferry_cargo: Node3D
var _ferry_target := BranchSet.FERRY_DOCK
var _ferry_message: String = ""
var _hitboxes: Dictionary = {} # name -> StaticBody3D
var _labels: WorldLabels
var _dressing: UpgradeDressing
var _pots: PotDressing
var _hovered: String = ""
var _time: float = 0.0
var _paused: bool = false


func setup(p_sim: HarborSim, p_harbor_id: String, p_time_of_day: TimeOfDay) -> void:
	sim = p_sim
	harbor_id = p_harbor_id
	time_of_day = p_time_of_day
	scenery = (load(str(SETS[harbor_id])) as GDScript).new() as BranchSet
	scenery.name = "BranchSet"
	add_child(scenery)
	scenery.build(time_of_day)
	_labels = WorldLabels.new()
	add_child(_labels)
	_dressing = UpgradeDressing.new()
	add_child(_dressing)
	_pots = PotDressing.new()
	add_child(_pots)
	_pots.setup(Transform3D(Basis.IDENTITY, POT_STACK), POT_BUOYS)
	_build_rooms()
	_staff_root = _group("Staff")
	_build_ferry()
	_connect_sim()
	sync_all(false)
	_dressing.mark_primed()


## True while this harbor is the one on screen; every sync reads the sim's
## active harbor, so nothing may run while another harbor is shown.
func is_live() -> bool:
	return sim != null and sim.view_harbor().id == harbor_id


func _connect_sim() -> void:
	sim.day_advanced.connect(func(_i: Dictionary) -> void: sync_all())
	sim.trip_updated.connect(func(_t: Dictionary) -> void:
		sync_boats()
		sync_staff())
	sim.fleet_changed.connect(sync_boats)
	sim.pots_changed.connect(sync_pots)
	sim.staff_changed.connect(func(_h: Array[Dictionary]) -> void: sync_staff())
	sim.branch_changed.connect(func(_id: String) -> void: sync_staff())
	sim.upgrades_changed.connect(func() -> void:
		sync_plot_c()
		sync_boats()
		_sync_tier(true)
		_sync_upgrade_dressing())
	sim.catch_landed.connect(func(c: Array[Dictionary]) -> void:
		if is_live():
			sync_crates()
			_popup(BranchSet.BERTHS[0] + Vector3(0, 2.4, -1), Loc.f("+%d crate%s", [c.size(), "" if c.size() == 1 else "s"]), Color(0.62, 0.88, 1.0)))
	sim.spoil_occurred.connect(func(_e: Array[Dictionary]) -> void:
		if is_live():
			sync_crates()
			_popup(_cold_top(), "Spoiling!", Color(1.0, 0.62, 0.32)))
	sim.sale_completed.connect(func(r: Dictionary) -> void:
		if is_live():
			sync_crates()
			_popup(_cold_top(), "+" + Money.text(float(r.get("net", 0.0))), Color(1.0, 0.86, 0.36)))
	sim.freight_departed.connect(_on_freight_departed)
	sim.freight_arrived.connect(_on_freight_arrived)


## Another language: name tags and signs with values in them are made again.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and sim != null and is_node_ready():
		sync_all.call_deferred()


func sync_all(animate: bool = true) -> void:
	if not is_live():
		return
	_sync_tier(animate)
	sync_plot_c()
	_sync_upgrade_dressing()
	sync_crates()
	sync_boats()
	sync_staff()
	sync_pots()


func sync_pots() -> void:
	if is_live():
		_pots.sync(sim.pots)


func _sync_upgrade_dressing() -> void:
	if _dressing == null or not is_live():
		return
	var cold := _rooms.get("b", null) as CutawayRoom
	if cold != null:
		_dressing.sync_cold_store(cold, sim.cold_store_level)
	_dressing.sync_room_level(_rooms.get("a", null) as CutawayRoom, RoomDecor.office_level(sim.get_harbor_tier()))
	var room_c := _rooms.get("c", null) as CutawayRoom
	if room_c != null:
		_dressing.sync_plot_room("c", room_c, str(sim.layout.plot_buildings.get("c", "")), int(sim.layout.plot_levels.get("c", 1)))
	else:
		_dressing.remove_entry("plot_c")


func set_weather_wind(wind: Vector2, wave_height: float = 0.07) -> void:
	scenery.set_weather_wind(wind, wave_height)
	if _smoke != null:
		_smoke.gravity = Vector3(wind.x * 0.32, 0.14, wind.y * 0.28)


func update_cutaways(camera: Camera3D, force_show_all: bool) -> void:
	for room: CutawayRoom in _rooms.values():
		room.update_for_camera(camera, force_show_all)


## What the maps show here: {id, name, detail, at, action}.
func map_places() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in _hitboxes:
		if not id in ["OfficeHitbox", "ColdStoreHitbox", "OwnerHitbox", "PlotHitbox"]:
			continue
		var sb := _hitboxes[id] as StaticBody3D
		var text := Loc.t(str(sb.get_meta("hover_text")))
		if id == "OwnerHitbox":
			text = Loc.t("End of the pier\nGo fishing")
		out.append({"id": id, "name": text.get_slice("\n", 0), "detail": text.get_slice("\n", 1) if text.contains("\n") else "",
			"at": Vector2(sb.position.x, sb.position.z), "action": str(sb.get_meta("diorama_action"))})
	out.append({"id": "Ferry", "name": "Ferry stage", "detail": "Freight and crew", "at": Vector2(BranchSet.FERRY_DOCK.x, BranchSet.FERRY_DOCK.z), "icon": "boat", "action": ""})
	out.append({"id": "Landmark", "name": scenery.landmark_name, "detail": "", "at": scenery.landmark if scenery.landmark_on_map == Vector2.INF else scenery.landmark_on_map, "icon": scenery.landmark_icon, "action": ""})
	return out


func get_crate_count() -> int:
	return _crate_count


## Where the water shader wraps foam around a hull: the boat at berth 1.
func get_foam_boat_position() -> Vector3:
	for raw: Variant in _boats:
		var entry: Dictionary = _boats[raw]
		if int(entry["berth"]) == 0:
			return (entry["node"] as Node3D).position
	return Vector3(200.0, 0.0, 200.0)


func get_boat_count() -> int:
	return _boats.size()


func get_staff_count() -> int:
	return _staff_root.get_child_count()


# --- Rooms ---

func _group(node_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	add_child(n)
	return n


func _build_rooms() -> void:
	_add_room("a", "office")
	var cold := _add_room("b", "cold")
	_crates_root = Node3D.new()
	_crates_root.name = "LiveCrates"
	cold.add_child(_crates_root)
	_add_hitbox("OfficeHitbox", _plot_pos("a") + Vector3(0, 1.4, 0), Vector3(5.2, 2.8, 4.4), "branch", "Harbor Office\nManager & freight")
	_add_hitbox("ColdStoreHitbox", _plot_pos("b") + Vector3(0, 1.0, 0), Vector3(3.2, 2.0, 3.1), "stock", "Cold Store\nCrates & stock")
	_add_hitbox("OwnerHitbox", BranchSet.ANGLER_POS + Vector3(0, 1.0, 0), Vector3(1.2, 2.0, 1.2), "fish", "You\nGo fishing")
	_add_hitbox("PlotHitbox", _plot_pos("c") + Vector3(0, 0.9, 0), Vector3(3.4, 1.8, 3.2), "build", "Free plot\nBuild here")


func _plot_pos(plot_id: String) -> Vector3:
	return BranchSet.PLOT_CENTERS[plot_id]


func _cold_top() -> Vector3:
	return _plot_pos("b") + Vector3(0, 2.6, 0)


func _add_room(plot_id: String, kind: String) -> CutawayRoom:
	var room := CutawayRoom.new()
	room.name = "PlotRoom_" + plot_id
	room.room_kind = kind
	room.room_size = CutawayRoom.default_room_size(kind)
	room.position = _plot_pos(plot_id)
	if kind == "office":
		room.floor_texture = load("res://assets/textures/office_oak.png") as Texture2D
		room.wall_texture = load("res://assets/textures/wall_clapboard.png") as Texture2D
		room.wall_tint = HarborArt.SHED_SLATE if harbor_id == "saltbridge" else HarborArt.SHED_OCHRE
	add_child(room)
	_rooms[plot_id] = room
	return room


## Plot C: a staked-out free plot, the smokehouse, or a room.
func sync_plot_c() -> void:
	if not is_live():
		return
	var building := str(sim.layout.plot_buildings.get("c", ""))
	if building == _plot_c_building:
		return
	var animate := _plot_c_building != "unset"
	_plot_c_building = building
	for old: Node3D in [_plot_sign, _smokehouse, _rooms.get("c")]:
		if old != null:
			remove_child(old)
			old.queue_free()
	_rooms.erase("c")
	_plot_sign = null
	_smokehouse = null
	_smoke = null
	_ember_mat = null
	var action := "build"
	var label := "Free plot\nBuild here"
	var fresh: Node3D
	if building == "":
		_plot_sign = _build_free_plot()
		fresh = _plot_sign
	elif building == "smoker":
		_smokehouse = _build_smokehouse()
		fresh = _smokehouse
		action = "stock"
		label = "Smokehouse\nSmoke crates"
	else:
		var info := sim.get_building_info(building)
		fresh = _add_room("c", str(info.get("room_kind", building)))
		action = "crew" if building in ["crew_mess", "training_shed"] else "build"
		label = Loc.f("%s\nCrew", str(info.get("name", building))) if action == "crew" else str(info.get("name", building))
	var sb: StaticBody3D = _hitboxes["PlotHitbox"]
	sb.set_meta("diorama_action", action)
	sb.set_meta("hover_text", label)
	if animate:
		HarborArt.pop_in(fresh)


func _build_free_plot() -> Node3D:
	var root := Node3D.new()
	root.name = "FreePlot"
	root.position = _plot_pos("c")
	add_child(root)
	var wood := HarborArt.mat(HarborArt.TIMBER_LIGHT)
	var dark := HarborArt.mat(HarborArt.TIMBER_DARK)
	for x: float in [-1.5, 1.5]:
		for z: float in [-1.4, 1.4]:
			root.add_child(HarborArt.cylinder("Stake", 0.05, 0.55, Vector3(x, 0.27, z), dark, 6))
	for z: float in [-1.4, 1.4]:
		root.add_child(HarborArt.box("RopeX", Vector3(3.0, 0.035, 0.035), Vector3(0, 0.45, z), HarborArt.mat(HarborArt.ROPE)))
	for x: float in [-1.5, 1.5]:
		root.add_child(HarborArt.box("RopeZ", Vector3(0.035, 0.035, 2.8), Vector3(x, 0.45, 0), HarborArt.mat(HarborArt.ROPE)))
	root.add_child(HarborArt.box("SignPost", Vector3(0.09, 1.0, 0.09), Vector3(0, 0.5, 0.35), dark))
	root.add_child(HarborArt.box("SignBoard", Vector3(1.25, 0.5, 0.07), Vector3(0, 1.0, 0.38), wood))
	HarborArt.merge_static(root, "FreePlotMesh")
	var planks := HarborArt.model("survival-kit", "resource-planks", 1.2)
	planks.position = Vector3(-0.8, 0.0, -0.6)
	root.add_child(planks)
	var text := SignLabel.make("TO LET", 44, 0.006, 1.25)
	text.position = Vector3(0, 1.0, 0.43)
	root.add_child(text)
	return root


func _build_smokehouse() -> Node3D:
	var root := Node3D.new()
	root.name = "Smokehouse"
	root.position = _plot_pos("c")
	add_child(root)
	var brick := HarborArt.tex_mat(load("res://assets/textures/brick_smoker.png") as Texture2D, Color(0.95, 0.88, 0.84), Vector3(1.6, 1.2, 1.0))
	var walls := HarborArt.box("SmokeWalls", Vector3(2.5, 1.7, 2.1), Vector3(0, 0.85, -0.25), brick)
	root.add_child(walls)
	root.add_child(HarborArt.gable_roof("SmokeRoof", 3.0, 2.6, 0.95, Vector3(0, 1.7, -0.25), HarborArt.mat(HarborArt.ROOF_DARK)))
	var stack := HarborArt.box("SmokeStack", Vector3(0.55, 1.5, 0.55), Vector3(0.7, 2.6, -0.6), brick)
	root.add_child(stack)
	var trim := Node3D.new()
	trim.name = "SmokeTrim"
	root.add_child(trim)
	var dark := HarborArt.mat(HarborArt.TIMBER_DARK)
	var wood := HarborArt.mat(HarborArt.TIMBER)
	trim.add_child(HarborArt.box("Plinth", Vector3(2.7, 0.18, 2.3), Vector3(0, 0.09, -0.25), HarborArt.mat(HarborArt.STONE)))
	trim.add_child(HarborArt.box("StackCap", Vector3(0.72, 0.12, 0.72), Vector3(0.7, 3.4, -0.6), HarborArt.mat(HarborArt.STONE)))
	trim.add_child(HarborArt.box("DoorFrame", Vector3(1.0, 1.35, 0.1), Vector3(-0.55, 0.72, 0.82), dark))
	trim.add_child(HarborArt.box("Door", Vector3(0.82, 1.2, 0.08), Vector3(-0.55, 0.68, 0.88), wood))
	trim.add_child(HarborArt.box("Rack", Vector3(1.3, 0.07, 0.07), Vector3(0.6, 1.35, 1.25), wood))
	for x: float in [-0.02, 1.22]:
		trim.add_child(HarborArt.box("RackPost", Vector3(0.07, 1.4, 0.07), Vector3(x, 0.7, 1.25), wood))
	HarborArt.merge_static(trim, "SmokeTrimMesh")
	for i in 4:
		var fish := HarborArt.model("food-kit", "fish", 0.42)
		fish.position = Vector3(0.18 + float(i) * 0.28, 1.12, 1.25)
		fish.rotation_degrees = Vector3(90, 0, 0)
		HarborArt.set_cast_shadow(fish, false)
		root.add_child(fish)
	_ember_mat = HarborArt.mat(Color(0.35, 0.12, 0.06), 0.8, HarborArt.EMBER).duplicate() as StandardMaterial3D
	var hatch := HarborArt.box("EmberHatch", Vector3(0.5, 0.32, 0.06), Vector3(0.62, 0.45, 0.82), _ember_mat)
	hatch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(hatch)
	SeasonPaint.paint(root)
	_smoke = CPUParticles3D.new()
	_smoke.name = "Smoke"
	_smoke.amount = 8 if _low_effects() else 18
	_smoke.lifetime = 3.2
	_smoke.position = Vector3(0.7, 3.5, -0.6)
	_smoke.direction = Vector3(0.15, 1, 0)
	_smoke.spread = 10.0
	_smoke.initial_velocity_min = 0.4
	_smoke.initial_velocity_max = 0.7
	_smoke.gravity = Vector3(0.1, 0.14, 0.0)
	_smoke.scale_amount_min = 0.5
	_smoke.scale_amount_max = 1.0
	var puff := SphereMesh.new()
	puff.radius = 0.22
	puff.height = 0.44
	puff.radial_segments = 8
	puff.rings = 4
	var puff_mat := StandardMaterial3D.new()
	puff_mat.albedo_color = Color(0.86, 0.86, 0.88, 0.32)
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material = puff_mat
	_smoke.mesh = puff
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(_smoke)
	return root


## Reads the autoload through the tree, so -s test scripts can compile this.
func _low_effects() -> bool:
	var settings := get_node_or_null("/root/Settings")
	return settings != null and bool(settings.call("is_low_effects"))


func _sync_tier(animate: bool) -> void:
	if is_live():
		scenery.apply_tier(sim.layout.tier, animate)


# --- Crates ---

func sync_crates() -> void:
	if not is_live():
		return
	for c in _crates_root.get_children():
		_crates_root.remove_child(c)
		c.queue_free()
	var count := mini(sim.cold_store.size(), MAX_CRATES)
	for i in count:
		var crate_data: Dictionary = sim.cold_store[i]
		var crate := HarborDiorama.make_fish_crate(
			"LiveCrate_%d" % i,
			str(crate_data.get("grade", "B")),
			int(crate_data.get("days_until_spoil", 3)),
			_low_effects()
		)
		var slot := i % 6
		crate.position = Vector3(-0.95 + float(slot % 3) * 0.62, 0.16 + float(i / 6) * 0.40, -0.20 + float(slot / 3) * 0.78)
		crate.rotation.y = sin(float(i) * 12.9) * 0.08
		_crates_root.add_child(crate)
		if i >= _crate_count:
			HarborArt.pop_in(crate, 0.06 * float(i - _crate_count))
	_crate_count = count


# --- Boats ---

func sync_boats() -> void:
	if not is_live():
		return
	var tiers := BoatModel.fleet_tiers(sim.fleet)
	var seen: Dictionary = {}
	for b in sim.fleet.boats:
		var bid := str(b["id"])
		seen[bid] = true
		if not _boats.has(bid):
			_boats[bid] = _make_boat(b, tiers)
		var entry: Dictionary = _boats[bid]
		var hull_id := str(b.get("hull", "skiff"))
		var bm := entry.get("model", null) as BoatModel
		if bm != null and is_instance_valid(bm):
			bm.time_of_day = time_of_day
			if bm.refit(hull_id, tiers) and _dressing != null and _dressing._primed:
				HarborArt.bounce(entry["node"] as Node3D, 0.08)
		entry["hull"] = hull_id
		var trip := sim.fleet.get_trip_for_boat(bid)
		var at_sea := str(trip.get("phase", "")) == "at_sea"
		var berth: int = entry["berth"]
		entry["target"] = BRANCH_SEA_SPOTS[berth] if at_sea else BRANCH_BERTHS[berth]
		var hb_name := "Boat_" + bid
		var hover := _boat_hover_text(b, trip)
		var sb := _hitboxes.get(hb_name, null) as StaticBody3D
		if sb != null:
			sb.set_meta("hover_text", hover)
			sb.set_meta("hover_height", BoatModel.label_height(hull_id))
		if _hovered == hb_name and _labels != null:
			_labels.set_hover_text(hover)
		var chip: Label3D = entry["chip"]
		if trip.is_empty():
			chip.text = ""
			_labels.want(chip, false)
		else:
			chip.text = Loc.f("%s\n%s (%dd)", [str(trip["ground_name"]), str(trip["phase"]).capitalize(), int(trip["days_remaining"])])
			_labels.set_height(chip, BoatModel.label_height(hull_id))
			_labels.want(chip, true)
	for raw: Variant in _boats.keys():
		if not seen.has(raw):
			var old_entry: Dictionary = _boats[raw]
			var old_chip := old_entry.get("chip", null) as Label3D
			if old_chip != null and _labels != null:
				_labels.forget(old_chip)
			var gone: Node3D = old_entry["node"]
			remove_child(gone)
			gone.queue_free()
			_remove_hitbox("Boat_" + str(raw))
			_boats.erase(raw)


func _boat_hover_text(b: Dictionary, trip: Dictionary) -> String:
	var bname := str(b.get("name", "Boat"))
	if trip.is_empty():
		return Loc.f("%s\nPlan a trip", bname)
	return Loc.f("%s\n%s, %s (%dd)", [bname, str(trip.get("ground_name", "At sea")), str(trip.get("phase", "")).capitalize(), int(trip.get("days_remaining", 0))])


func _make_boat(b: Dictionary, tiers: Dictionary) -> Dictionary:
	var berth := clampi(int(b.get("berth_index", 0)), 0, BRANCH_BERTHS.size() - 1)
	var hull_id := str(b.get("hull", "skiff"))
	var node := Node3D.new()
	node.name = "Boat_" + str(b["id"])
	node.position = BRANCH_BERTHS[berth]
	add_child(node)
	var model := BoatModel.create(hull_id, tiers, time_of_day)
	node.add_child(model)
	var hb_name := "Boat_" + str(b["id"])
	var chip := _labels.add("TripChip_" + str(b["id"]), WorldLabels.Kind.CHIP, hb_name, node, node, BoatModel.label_height(hull_id))
	var ext := BoatModel.half_extents(hull_id)
	_add_hitbox(hb_name, BRANCH_BERTHS[berth] + Vector3(0, 0.9, 0), Vector3(maxf(3.8, ext.x * 2.0), 2.0, maxf(1.9, ext.y * 2.0)), "trip", _boat_hover_text(b, {}))
	var sb := _hitboxes.get(hb_name, null) as StaticBody3D
	if sb != null:
		sb.set_meta("follow_node", node)
		sb.set_meta("hover_height", BoatModel.label_height(hull_id))
	return {"node": node, "model": model, "chip": chip, "berth": berth, "phase": float(berth) * 1.7, "target": BRANCH_BERTHS[berth], "hull": hull_id}


func get_world_labels() -> WorldLabels:
	return _labels


func get_upgrade_dressing() -> UpgradeDressing:
	return _dressing


func get_boat_model(boat_id: String) -> BoatModel:
	var entry: Dictionary = _boats.get(boat_id, {})
	return entry.get("model", null) as BoatModel


# --- Crew ---

func sync_staff() -> void:
	if not is_live():
		return
	var manager := sim.branches.get_manager(sim.view_harbor())
	var manager_id := str(manager.get("id", ""))
	var shown: Array[Dictionary] = []
	for m in sim.crew.hired_staff:
		if not sim.crew.is_at_sea(str(m["id"])):
			shown.append(m)
	var signature := manager_id
	for m in shown:
		signature += "|%s:%s" % [m["id"], m.get("assignment", "")]
	if signature == _staff_signature:
		return
	_staff_signature = signature
	if _labels != null:
		_labels.forget_kind(WorldLabels.Kind.NAME)
	for c in _staff_root.get_children():
		_staff_root.remove_child(c)
		c.queue_free()
	_walkers.clear()
	_figures.clear()
	for m in shown:
		if str(m["id"]) != manager_id and _walkers.size() >= MAX_WALKERS:
			continue
		var figure := _make_figure(m, str(m["id"]) == manager_id)
		_figures.append(figure)
		var anim: CharacterAnimator = figure["anim"] as CharacterAnimator
		if str(m["id"]) == manager_id:
			(figure["root"] as Node3D).position = _plot_pos("a") + MANAGER_SPOT
			if anim != null:
				anim.set_state("Sit", true)
			continue
		var beat: Vector2i = ROLE_BEATS.get(str(m.get("role", "")), ROLE_BEATS["deckhand"])
		var resting := sim.crew.is_resting(str(m["id"]))
		var at := beat.x + _walkers.size() % (beat.y - beat.x + 1)
		(figure["root"] as Node3D).position = BranchSet.WAYPOINTS[at]
		if anim != null:
			anim.set_state("Sit" if resting else "Idle", true)
		figure["at"] = at
		figure["beat"] = Vector2i(at, at) if resting else beat
		figure["wait"] = 0.6 + float(at) * 0.7
		figure["step"] = 1 if at % 2 == 0 else -1
		_walkers.append(figure)
	if _paused:
		set_paused(true) # new hires hold still too


func _make_figure(m: Dictionary, is_manager: bool) -> Dictionary:
	var root := Node3D.new()
	root.name = ("Manager_" if is_manager else "Staff_") + str(m["id"])
	_staff_root.add_child(root)
	var model := HarborArt.model("mini-characters", str(m.get("model", CharacterLook.FALLBACK)), HarborDiorama.STAFF_SCALE)
	root.add_child(model)
	root.add_child(HarborArt.blob_shadow(0.4, 0.4))
	var anim := CharacterAnimator.attach(model, absi(hash(str(m["id"]))) % 997 + 1)
	var crate := HarborArt.model("pirate-kit", "crate", 0.16)
	crate.visible = false
	HarborArt.set_cast_shadow(crate, false)
	if anim != null:
		anim.attach_prop_to_bone(crate, "arm-right", Transform3D(Basis.IDENTITY, Vector3(-0.08, 0.04, 0.16)))
	else:
		crate.position = Vector3(0, 0.55, 0.32)
		root.add_child(crate)
	var text := str(m.get("name", "Crew")).split(" ")[0]
	var sid := str(m.get("id", ""))
	if _labels != null:
		var tag := _labels.add("Nameplate", WorldLabels.Kind.NAME, "Staff_" + sid, root, root, 1.75 if is_manager else 1.55)
		tag.text = Loc.f("%s\nHarbor manager", text) if is_manager else text
	else:
		var tag := HarborArt.world_label(Loc.f("%s\nHarbor manager", text) if is_manager else text, 26, WorldLabels.CREAM, WorldLabels.INK)
		tag.outline_size = 18
		tag.position = Vector3(0, 1.75 if is_manager else 1.62, 0)
		tag.pixel_size = 0.006
		tag.no_depth_test = is_manager
		root.add_child(tag)
	return {"root": root, "model": model, "anim": anim, "crate": crate}


## Crew walk their own stretch of the deck front between neighbouring
## waypoints, some of the legs with a crate.
func _walk(w: Dictionary, delta: float) -> void:
	var root: Node3D = w["root"]
	var anim: CharacterAnimator = w.get("anim", null) as CharacterAnimator
	var beat: Vector2i = w["beat"]
	if beat.x == beat.y:
		return # resting
	if float(w["wait"]) > 0.0:
		w["wait"] = float(w["wait"]) - delta
		if float(w["wait"]) <= 0.0:
			var next := int(w["at"]) + int(w["step"])
			if next < beat.x or next > beat.y:
				w["step"] = -int(w["step"])
				next = int(w["at"]) + int(w["step"])
			w["at"] = next
			var carrying := next % 3 == 0
			(w["crate"] as Node3D).visible = carrying
			if anim != null:
				anim.set_state("Carry" if carrying else "Walk")
		return
	var to := BranchSet.WAYPOINTS[int(w["at"])] - root.position
	var reach := WALK_SPEED * delta
	if to.length() <= reach:
		root.position += to
		w["wait"] = 4.0 + fmod(_time, 3.0)
		(w["crate"] as Node3D).visible = false
		if anim != null:
			if int(w["at"]) % 2 == 0:
				anim.trigger_oneshot("PickUp", "Idle")
			else:
				anim.set_state("Work")
		return
	root.position += to.normalized() * reach
	root.rotation.y = lerp_angle(root.rotation.y, atan2(to.x, to.z), 1.0 - exp(-10.0 * delta))


# --- Ferry ---

func _build_ferry() -> void:
	_ferry = Node3D.new()
	_ferry.name = "Ferry"
	_ferry.position = BranchSet.FERRY_DOCK
	add_child(_ferry)
	var hull := HarborArt.model("watercraft-kit", "boat-tug-a", 1.35)
	hull.position = Vector3(0, -0.3, 0)
	_ferry.add_child(hull)
	_ferry_cargo = HarborArt.model("watercraft-kit", "cargo-pile-a", 0.7)
	_ferry_cargo.position = Vector3(0, 0.55, -1.2)
	_ferry_cargo.visible = false
	_ferry.add_child(_ferry_cargo)
	_add_hitbox("FerryHitbox", BranchSet.FERRY_DOCK + Vector3(0, 1.0, 0), Vector3(2.6, 2.4, 4.6), "branch", "Juno's ferry\nSend freight")


func _on_freight_departed(shipment: Dictionary) -> void:
	if not is_live() or str(shipment["from"]) != harbor_id:
		return
	sync_crates()
	sync_staff()
	_ferry_cargo.visible = true
	_ferry_target = BranchSet.FERRY_AWAY
	_ferry_message = ""


func _on_freight_arrived(shipment: Dictionary) -> void:
	if not is_live() or str(shipment["to"]) != harbor_id:
		return
	var crates := (shipment["crates"] as Array).size() + (shipment["smoked"] as Array).size()
	var crew := (shipment["staff"] as Array).size()
	_ferry_message = Loc.f("+%d crate%s by ferry", [crates, "" if crates == 1 else "s"]) if crates > 0 else Loc.f("+%d crew by ferry", crew)
	_ferry.position = BranchSet.FERRY_AWAY
	_ferry_cargo.visible = crates > 0
	_ferry_target = BranchSet.FERRY_DOCK


func _move_ferry(delta: float) -> void:
	var goal := _ferry_target
	var to := goal - _ferry.position
	to.y = 0.0
	var dist := to.length()
	if dist > 0.15:
		var speed := minf(FERRY_SPEED, 0.5 + dist * 0.8)
		_ferry.position += to.normalized() * minf(dist, speed * delta)
		if dist > 1.5:
			_ferry.rotation.y = lerp_angle(_ferry.rotation.y, atan2(to.x, to.z), 1.0 - exp(-2.0 * delta))
	elif _ferry_target == BranchSet.FERRY_AWAY:
		_ferry_cargo.visible = false
		_ferry_target = BranchSet.FERRY_DOCK
	elif _ferry_message != "":
		_popup(_ferry.position + Vector3(0, 2.6, 0), _ferry_message, Color(0.62, 0.88, 1.0))
		_ferry_message = ""
		_ferry_cargo.visible = false
	else:
		_ferry.rotation.y = lerp_angle(_ferry.rotation.y, 0.0, 1.0 - exp(-1.5 * delta))
	_ferry.position.y = BranchSet.FERRY_DOCK.y + sin(_time * 1.3) * 0.05
	_ferry.rotation.z = sin(_time * 1.1) * 0.02


# --- Frame ---

## Pause (#134): crew, boats and the ferry hold still.
func set_paused(on: bool) -> void:
	_paused = on
	for figure in _figures:
		var anim := figure["anim"] as CharacterAnimator
		if anim != null:
			anim.set_frozen(on)


func _process(real_delta: float) -> void:
	var delta := WorldTime.scaled(real_delta)
	_time += delta
	var work_delta := 0.0 if _paused else delta
	for raw: Variant in _boats:
		var entry: Dictionary = _boats[raw]
		var node: Node3D = entry["node"]
		var phase: float = entry["phase"]
		var target: Vector3 = entry["target"]
		target.y = 0.15 + sin(_time * 1.8 + phase) * 0.07
		var before := node.position
		node.position = HarborDiorama._glide(before, target, 1.2, delta, work_delta)
		var move := node.position - before
		move.y = 0.0
		var heading := atan2(move.x, move.z) - PI * 0.5 if move.length() > 0.004 else 0.0
		node.rotation.y = lerp_angle(node.rotation.y, heading, 1.0 - exp(-2.0 * work_delta))
		node.rotation.z = sin(_time * 1.25 + phase) * 0.035
		var hb := _hitboxes.get("Boat_" + str(raw), null) as StaticBody3D
		if hb != null and is_instance_valid(hb):
			hb.position = Vector3(node.position.x, hb.position.y, node.position.z)
	if not _paused:
		for w in _walkers:
			_walk(w, delta)
	_move_ferry(work_delta)
	if _smoke != null and is_live():
		var busy := not sim.processing_batches.is_empty()
		if not WorldTime.frozen:
			_smoke.speed_scale = 1.0 if busy else 0.4
		_ember_mat.emission_energy_multiplier = (2.4 if busy else 0.5) * (0.8 + 0.2 * sin(_time * 11.0))


# --- Picking ---

func _add_hitbox(box_name: String, pos: Vector3, size: Vector3, action: String, hover: String) -> void:
	var sb := StaticBody3D.new()
	sb.name = box_name
	sb.position = pos
	sb.set_meta("diorama_action", action)
	sb.set_meta("hover_text", hover)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)
	add_child(sb)
	_hitboxes[box_name] = sb


func _remove_hitbox(box_name: String) -> void:
	var sb: StaticBody3D = _hitboxes.get(box_name)
	_hitboxes.erase(box_name)
	if _hovered == box_name:
		clear_hover()
	if sb != null:
		remove_child(sb)
		sb.queue_free()


func _pick(camera: Camera3D, screen_pos: Vector2) -> String:
	if camera == null or get_world_3d() == null:
		return ""
	var from := camera.project_ray_origin(screen_pos)
	var query := PhysicsRayQueryParameters3D.create(from, from + camera.project_ray_normal(screen_pos) * 200.0)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var collider := hit.get("collider") as Node
	return str(collider.name) if collider != null and _hitboxes.has(str(collider.name)) else ""


func try_pick_at_screen_pos(camera: Camera3D, screen_pos: Vector2) -> String:
	var hit := _pick(camera, screen_pos)
	if hit == "":
		return ""
	var action := str((_hitboxes[hit] as StaticBody3D).get_meta("diorama_action"))
	object_clicked.emit(action)
	return action


func update_hover(camera: Camera3D, screen_pos: Vector2) -> void:
	if _labels != null:
		_labels.set_pointer(screen_pos)
	var hit := _pick(camera, screen_pos)
	if hit == _hovered:
		return
	_hovered = hit
	if _labels == null:
		return
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if hit != "" else Input.CURSOR_ARROW)
	if hit == "":
		_labels.clear_hover()
		_labels.set_pointer(screen_pos)
		_labels.arrange()
		return
	var sb: StaticBody3D = _hitboxes[hit]
	var shape := (sb.get_child(0) as CollisionShape3D).shape as BoxShape3D
	var text := str(sb.get_meta("hover_text"))
	var follow: Node3D = sb.get_meta("follow_node") as Node3D if sb.has_meta("follow_node") else null
	if follow != null and is_instance_valid(follow):
		var h := float(sb.get_meta("hover_height")) if sb.has_meta("hover_height") else shape.size.y
		_labels.show_hover(hit, text, Vector3(0.0, h, 0.0), follow)
	else:
		_labels.show_hover(hit, text, sb.position + Vector3(0.0, shape.size.y * 0.5, 0.0), null)


func clear_hover() -> void:
	_hovered = ""
	if _labels != null:
		_labels.clear_hover()
		_labels.arrange()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _popup(at: Vector3, text: String, color: Color) -> void:
	HarborArt.popup(self, at, text, color)

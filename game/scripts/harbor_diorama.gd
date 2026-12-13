class_name HarborDiorama
extends Node3D
## M3 Live Diorama controller (visual overhaul):
## Cold Store cut-away building with live grade-tagged crates, brick Smokehouse with chimney smoke
## and ember glow, Net Loft shelter, fishing boat departure/return + berth chip, animated staff
## (CC0 Kenney Mini Characters) walking/carrying between stations, floating world popups,
## hover labels, and 3D click-to-open hitboxes synced with HarborSim.

signal object_clicked(action: String)

const TEX_DIR := "res://assets/textures/"
const GRADE_COLORS := {
	"A": Color(0.24, 0.66, 0.44),
	"B": Color(0.90, 0.72, 0.24),
	"C": Color(0.90, 0.46, 0.20),
	"D": Color(0.80, 0.26, 0.24),
}
const STAFF_MODELS := ["character-male-a", "character-female-a", "character-male-b", "character-female-b",
	"character-male-d", "character-female-d", "character-male-e"]
const STAFF_SCALE := 1.6
const HOVER_TEXT := {
	"OfficeHitbox": "Harbor Office  ·  Plan a trip",
	"ColdStoreHitbox": "Cold Store  ·  Crates & smoker",
	"SmokerHitbox": "Smokehouse  ·  Build & smoke",
	"NetLoftHitbox": "Net Loft  ·  Upgrades",
	"OwnerHitbox": "You  ·  Go fishing",
	"BoatHitbox": "Fishing boat  ·  Plan a trip",
}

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
var _net_loft_upgrade_node: Node3D
var _berth_chip: Label3D
var _staff_actors: Array[Dictionary] = []
var _cold_room: CutawayRoom
var _hover_label: Label3D
var _hovered: String = ""
var _hitboxes: Dictionary = {} # name -> StaticBody3D
var _last_crate_count: int = 0
var _hanging_fish: Array[Node3D] = []

var _berth_pos: Vector3 = Vector3(-3.0, 0.15, 6.2)
var _sea_pos: Vector3 = Vector3(-9.5, 0.15, 13.5)
var _boat_target_pos: Vector3 = Vector3(-3.0, 0.15, 6.2)
var _time: float = 0.0

var _waypoints: Array[Vector3] = [
	Vector3(-1.2, 0.92, 1.8),  # Front of Office
	Vector3(3.1, 0.92, 2.4),   # Cold Store door
	Vector3(3.2, 0.92, -1.35), # Smoker pad
	Vector3(-3.0, 0.92, 3.6),  # Boat berth edge
	Vector3(0.8, 0.92, 2.6),   # Mid pier
]


func setup(p_sim: HarborSim, boat_pivot: Node3D, p_time_of_day: TimeOfDay = null) -> void:
	sim = p_sim
	_boat_pivot = boat_pivot
	time_of_day = p_time_of_day
	_build_rooms()
	_build_berth_chip()
	_build_click_hitboxes()
	_build_hover_label()

	sim.day_advanced.connect(func(_i: Dictionary) -> void: sync_all())
	sim.trip_updated.connect(func(_t: Dictionary) -> void:
		sync_boat_and_chip()
		sync_staff_visibility()
	)
	sim.catch_landed.connect(func(c: Array[Dictionary]) -> void:
		sync_crates()
		HarborArt.popup(self, _berth_pos + Vector3(0.0, 2.6, -1.0), "+%d crate%s" % [c.size(), "" if c.size() == 1 else "s"], Color(0.62, 0.88, 1.0))
	)
	sim.spoil_occurred.connect(func(ev: Array[Dictionary]) -> void:
		sync_crates()
		if not ev.is_empty():
			HarborArt.popup(self, Vector3(3.25, 3.4, 0.45), "Spoiling!", Color(1.0, 0.62, 0.32))
	)
	sim.sale_completed.connect(func(r: Dictionary) -> void:
		sync_crates()
		HarborArt.popup(self, Vector3(3.25, 3.4, 0.45), "+$%d" % int(round(float(r.get("net", 0.0)))), Color(1.0, 0.86, 0.36))
		if _cold_room != null:
			HarborArt.bounce(_cold_room, 0.05)
	)
	sim.staff_changed.connect(func(_h: Array[Dictionary]) -> void: sync_staff())
	sim.upgrades_changed.connect(func() -> void: sync_upgrades())

	sync_all()


func _process(delta: float) -> void:
	_time += delta

	# Boat glides between berth and sea, turning to face its heading, bobbing on the swell.
	if _boat_pivot != null:
		var target := _boat_target_pos
		target.y = 0.15 + sin(_time * 1.9) * 0.08
		var prev := _boat_pivot.position
		_boat_pivot.position = _boat_pivot.position.lerp(target, 1.0 - exp(-1.2 * delta))
		var vel := _boat_pivot.position - prev
		vel.y = 0.0
		var heading := 0.0
		if vel.length() > 0.004:
			heading = atan2(vel.x, vel.z) - PI * 0.5
		_boat_pivot.rotation.y = lerp_angle(_boat_pivot.rotation.y, heading, 1.0 - exp(-2.0 * delta))
		_boat_pivot.rotation.z = sin(_time * 1.3) * 0.04
		_boat_pivot.rotation.x = sin(_time * 1.7 + 0.6) * 0.025

	# Smokehouse: smoke + flickering ember glow while a batch is processing
	var smoking_now := sim != null and sim.smoker_unlocked and not sim.processing_batches.is_empty()
	if _smoke != null:
		_smoke.emitting = sim != null and sim.smoker_unlocked
		_smoke.speed_scale = 1.0 if smoking_now else 0.4
		_smoke.scale_amount_max = 1.0 if smoking_now else 0.55
	if _ember_light != null:
		var flicker := 0.75 + 0.25 * sin(_time * 13.0) * sin(_time * 7.3 + 1.0)
		_ember_light.light_energy = (1.6 if smoking_now else 0.35) * flicker
		_ember_light.visible = sim != null and sim.smoker_unlocked
	if _ember_mat != null:
		_ember_mat.emission_energy_multiplier = (2.4 if smoking_now else 0.5) * (0.8 + 0.2 * sin(_time * 11.0))
	for i in range(_hanging_fish.size()):
		_hanging_fish[i].rotation.z = sin(_time * 1.6 + float(i)) * 0.12

	# Staff walk between stations; idle/work when they arrive; carry a crate after the berth.
	for actor in _staff_actors:
		var node: Node3D = actor["node"]
		var model: Node3D = actor["model"]
		var wp_idx: int = int(actor["wp_idx"])
		var target_wp: Vector3 = _waypoints[wp_idx] + (actor["offset"] as Vector3)
		var to_wp := target_wp - node.position
		to_wp.y = 0.0
		if to_wp.length() < 0.18:
			if not bool(actor["arrived"]):
				actor["arrived"] = true
				var work_anim := "pick-up" if wp_idx in [1, 3] else ("interact-right" if wp_idx == 2 else "idle")
				HarborArt.play_anim(model, work_anim, 1.0)
				actor["carrying"] = wp_idx in [3, 1]
				(actor["crate"] as Node3D).visible = false
			actor["wait"] = float(actor["wait"]) - delta
			if float(actor["wait"]) <= 0.0:
				actor["wp_idx"] = (wp_idx + 1) % _waypoints.size()
				actor["wait"] = randf_range(1.2, 2.6)
				actor["arrived"] = false
				var carrying := bool(actor["carrying"])
				(actor["crate"] as Node3D).visible = carrying
				HarborArt.play_anim(model, "holding-both" if carrying else "walk", 1.0)
		else:
			var dir := to_wp.normalized()
			node.position += dir * 1.15 * delta
			node.rotation.y = lerp_angle(node.rotation.y, atan2(dir.x, dir.z), 1.0 - exp(-10.0 * delta))
			# little walking bounce for extra life
			model.position.y = absf(sin(_time * 9.0 + float(actor["phase"]))) * 0.04


func sync_all() -> void:
	sync_crates()
	sync_upgrades()
	sync_boat_and_chip()
	sync_staff()


func sync_crates() -> void:
	if _crates_root == null or sim == null:
		return
	for c in _crates_root.get_children():
		_crates_root.remove_child(c)
		c.queue_free()

	# Up to 12 live crates: 3 columns x 2 rows x 2 high inside the Cold Store.
	var max_crates := mini(sim.cold_store.size(), 12)
	for i in range(max_crates):
		var crate_data: Dictionary = sim.cold_store[i]
		var grade := str(crate_data.get("grade", "B"))
		var layer := i / 6
		var slot := i % 6
		var row := slot / 3
		var col_i := slot % 3
		var pos := Vector3(2.3 + float(col_i) * 0.62, 1.06 + float(layer) * 0.40, 0.25 + float(row) * 0.78)
		var crate := _make_fish_crate("LiveCrate_%d" % i, grade)
		crate.position = pos
		crate.rotation.y = randf_range(-0.08, 0.08)
		_crates_root.add_child(crate)
		if i >= _last_crate_count:
			HarborArt.pop_in(crate, 0.06 * float(i - _last_crate_count))
	_last_crate_count = max_crates


func _make_fish_crate(node_name: String, grade: String) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	var crate := HarborArt.model("pirate-kit", "crate", 0.44)
	root.add_child(crate)
	var col: Color = GRADE_COLORS.get(grade, GRADE_COLORS["B"])
	# Grade tag on the front + ice and fish on top
	root.add_child(HarborArt.box("GradeTag", Vector3(0.22, 0.14, 0.02), Vector3(0.0, 0.18, 0.3), HarborArt.mat(col, 0.6)))
	root.add_child(HarborArt.box("Ice", Vector3(0.40, 0.04, 0.50), Vector3(0.0, 0.33, 0.0), HarborArt.mat(Color(0.88, 0.96, 1.0), 0.25)))
	var fish := HarborArt.model("food-kit", "fish", 0.55)
	fish.position = Vector3(0.0, 0.33, 0.0)
	fish.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	root.add_child(fish)
	return root


func sync_upgrades() -> void:
	if sim == null:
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
		if _net_loft_upgrade_node.visible and not was_up:
			HarborArt.pop_in(_net_loft_upgrade_node)


func sync_boat_and_chip() -> void:
	if sim == null:
		return
	var at_sea := (not sim.active_trip.is_empty()) and (str(sim.active_trip.get("phase", "")) == "at_sea")
	_boat_target_pos = _sea_pos if at_sea else _berth_pos

	if _berth_chip != null:
		if sim.active_trip.is_empty():
			_berth_chip.visible = false
		else:
			_berth_chip.visible = true
			_berth_chip.text = "%s\n%s (%dd)" % [
				str(sim.active_trip["ground_name"]),
				str(sim.active_trip["phase"]).capitalize(),
				int(sim.active_trip["days_remaining"]),
			]


func sync_staff() -> void:
	if _staff_root == null or sim == null:
		return
	for c in _staff_root.get_children():
		_staff_root.remove_child(c)
		c.queue_free()
	_staff_actors.clear()

	for i in range(sim.hired_staff.size()):
		var member: Dictionary = sim.hired_staff[i]
		var built := _build_staff_figure(member, i)
		var actor_node: Node3D = built["root"]
		var start_wp := i % _waypoints.size()
		var offset := Vector3(randf_range(-0.35, 0.35), 0.0, randf_range(-0.3, 0.3))
		actor_node.position = _waypoints[start_wp] + offset
		_staff_root.add_child(actor_node)
		HarborArt.play_anim(built["model"], "walk", 1.0)
		HarborArt.pop_in(actor_node, 0.1 * float(i))
		_staff_actors.append({
			"id": str(member["id"]),
			"node": actor_node,
			"model": built["model"],
			"crate": built["crate"],
			"wp_idx": (start_wp + 1) % _waypoints.size(),
			"wait": 0.8 + float(i) * 0.5,
			"arrived": false,
			"carrying": false,
			"offset": offset,
			"phase": float(i) * 1.7,
		})
	sync_staff_visibility()


## Crew who are out at sea are not on the pier.
func sync_staff_visibility() -> void:
	if sim == null:
		return
	for actor in _staff_actors:
		var node: Node3D = actor["node"]
		if is_instance_valid(node):
			node.visible = not sim.crew.is_busy(str(actor["id"]))


func get_live_crate_count() -> int:
	return _crates_root.get_child_count() if _crates_root != null else 0


func get_staff_actor_count() -> int:
	return _staff_actors.size()


func update_cutaways(camera: Camera3D, force_show_all: bool) -> void:
	if _cold_room != null:
		_cold_room.update_for_camera(camera, force_show_all)


func try_pick_at_screen_pos(camera: Camera3D, screen_pos: Vector2) -> String:
	var hit_name := _pick_hitbox(camera, screen_pos)
	if hit_name == "":
		return ""
	var sb: StaticBody3D = _hitboxes[hit_name]
	var action := str(sb.get_meta("diorama_action"))
	object_clicked.emit(action)
	return action


## Hover affordance: floating label over the building/actor under the mouse.
func update_hover(camera: Camera3D, screen_pos: Vector2) -> void:
	var hit_name := _pick_hitbox(camera, screen_pos)
	if hit_name == _hovered:
		return
	_hovered = hit_name
	if _hover_label == null:
		return
	if hit_name == "":
		_hover_label.visible = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
		return
	var sb: StaticBody3D = _hitboxes[hit_name]
	var shape := (sb.get_child(0) as CollisionShape3D).shape as BoxShape3D
	_hover_label.text = str(HOVER_TEXT.get(hit_name, hit_name))
	_hover_label.position = sb.position + Vector3(0.0, shape.size.y * 0.5 + 0.9, 0.0)
	_hover_label.visible = true
	_hover_label.scale = Vector3.ONE * 0.7
	var tw := _hover_label.create_tween()
	tw.tween_property(_hover_label, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)


func clear_hover() -> void:
	_hovered = ""
	if _hover_label != null:
		_hover_label.visible = false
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


# ------------------------------------------------------------------ build ----

func _build_rooms() -> void:
	# 1. Cold Store: slate-blue metal-clad cut-away building with frosty interior light
	_cold_room = CutawayRoom.new()
	_cold_room.name = "ColdStore"
	_cold_room.room_kind = "cold"
	_cold_room.room_size = Vector3(3.2, 2.1, 3.1)
	_cold_room.wall_thickness = 0.18
	_cold_room.floor_texture = _load_tex("cold_tile.png")
	_cold_room.wall_texture = _load_tex("wall_cold_metal.png")
	_cold_room.wall_tint = Color(0.62, 0.74, 0.82)
	_cold_room.interior_light_color = HarborArt.FROST
	_cold_room.interior_light_energy = 0.8
	_cold_room.door_wall = "South"
	_cold_room.position = Vector3(3.25, 0.9, 0.45)
	add_child(_cold_room) # builds itself in _ready()

	_crates_root = Node3D.new()
	_crates_root.name = "LiveCrates"
	add_child(_crates_root)

	# 2. Smokehouse pad + building
	add_child(HarborArt.box("SmokerPad", Vector3(3.0, 0.12, 2.4), Vector3(3.3, 0.96, -2.75),
		HarborArt.tex_mat(_load_tex("proc_stone.png"), Color(0.80, 0.78, 0.74), Vector3(2.0, 2.0, 1.0), 0.92)))

	_smoker_unbuilt_group = Node3D.new()
	_smoker_unbuilt_group.name = "SmokerUnbuilt"
	add_child(_smoker_unbuilt_group)
	var planks := HarborArt.model("survival-kit", "resource-planks", 2.6)
	planks.position = Vector3(3.0, 1.02, -2.8)
	planks.rotation.y = 0.4
	_smoker_unbuilt_group.add_child(planks)
	var planks2 := HarborArt.model("survival-kit", "resource-planks", 2.6)
	planks2.position = Vector3(3.0, 1.25, -2.75)
	planks2.rotation.y = 0.2
	_smoker_unbuilt_group.add_child(planks2)
	var sign := HarborArt.model("survival-kit", "signpost", 2.8)
	sign.position = Vector3(4.3, 1.02, -1.9)
	sign.rotation.y = -0.4
	_smoker_unbuilt_group.add_child(sign)
	var stake_mat := HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.9)
	for sp in [Vector3(2.0, 0, -3.8), Vector3(4.6, 0, -3.8), Vector3(2.0, 0, -1.7), Vector3(4.6, 0, -1.7)]:
		_smoker_unbuilt_group.add_child(HarborArt.box("Stake", Vector3(0.07, 0.6, 0.07), Vector3(sp.x, 1.3, sp.z), stake_mat))
	var tape := HarborArt.mat(Color(0.95, 0.62, 0.2), 0.8)
	_smoker_unbuilt_group.add_child(HarborArt.box("Tape", Vector3(2.6, 0.03, 0.03), Vector3(3.3, 1.5, -3.8), tape))
	_smoker_unbuilt_group.add_child(HarborArt.box("Tape", Vector3(2.6, 0.03, 0.03), Vector3(3.3, 1.5, -1.7), tape))
	var shovel := HarborArt.model("survival-kit", "tool-shovel", 3.0)
	shovel.position = Vector3(4.0, 1.02, -3.3)
	shovel.rotation = Vector3(0.0, 0.6, 0.35)
	_smoker_unbuilt_group.add_child(shovel)

	_smoker_built_group = Node3D.new()
	_smoker_built_group.name = "SmokerBuilt"
	_smoker_built_group.visible = false
	add_child(_smoker_built_group)
	var brick := HarborArt.tex_mat(_load_tex("brick_smoker.png"), Color(0.92, 0.70, 0.60), Vector3(1.5, 1.5, 1.0), 0.9)
	_smoker_built_group.add_child(HarborArt.box("SmokerBody", Vector3(1.8, 1.6, 1.5), Vector3(3.3, 1.82, -2.9), brick))
	_smoker_built_group.add_child(HarborArt.box("RoofEaves", Vector3(2.1, 0.08, 1.8), Vector3(3.3, 2.66, -2.9), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))
	_smoker_built_group.add_child(HarborArt.gable_roof("SmokerRoof", 2.1, 1.8, 0.7, Vector3(3.3, 3.04, -2.9), HarborArt.mat(HarborArt.ROOF_DARK, 0.85)))
	_smoker_built_group.add_child(HarborArt.box("SmokerChimney", Vector3(0.42, 1.5, 0.42), Vector3(3.75, 3.2, -3.2), brick))
	_smoker_built_group.add_child(HarborArt.box("ChimneyCap", Vector3(0.52, 0.08, 0.52), Vector3(3.75, 3.98, -3.2), HarborArt.mat(HarborArt.IRON, 0.6)))
	# Firebox door with ember glow
	_ember_mat = StandardMaterial3D.new()
	_ember_mat.albedo_color = Color(0.25, 0.1, 0.05)
	_ember_mat.emission_enabled = true
	_ember_mat.emission = HarborArt.EMBER
	_ember_mat.emission_energy_multiplier = 0.6
	_smoker_built_group.add_child(HarborArt.box("FireDoorFrame", Vector3(0.8, 0.7, 0.06), Vector3(3.3, 1.5, -2.13), HarborArt.mat(HarborArt.IRON, 0.5)))
	_smoker_built_group.add_child(HarborArt.box("FireGlow", Vector3(0.6, 0.5, 0.08), Vector3(3.3, 1.5, -2.12), _ember_mat))
	_ember_light = OmniLight3D.new()
	_ember_light.position = Vector3(3.3, 1.5, -1.7)
	_ember_light.light_color = HarborArt.EMBER
	_ember_light.omni_range = 3.5
	_ember_light.light_cull_mask = 1
	_smoker_built_group.add_child(_ember_light)
	# Drying rack with smoked fish swinging gently
	var rack_mat := HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	_smoker_built_group.add_child(HarborArt.box("RackPostA", Vector3(0.08, 1.4, 0.08), Vector3(4.55, 1.7, -3.6), rack_mat))
	_smoker_built_group.add_child(HarborArt.box("RackPostB", Vector3(0.08, 1.4, 0.08), Vector3(4.55, 1.7, -2.0), rack_mat))
	_smoker_built_group.add_child(HarborArt.box("RackBar", Vector3(0.06, 0.06, 1.7), Vector3(4.55, 2.35, -2.8), rack_mat))
	for k in range(4):
		var hang := Node3D.new()
		hang.position = Vector3(4.55, 2.33, -3.4 + float(k) * 0.4)
		_smoker_built_group.add_child(hang)
		var f := HarborArt.model("food-kit", "fish", 0.7)
		f.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		f.position = Vector3(0.0, -0.05, 0.0)
		hang.add_child(f)
		_hanging_fish.append(hang)
	# Chimney smoke (CPU particles are WebGL2-safe)
	_smoke = CPUParticles3D.new()
	_smoke.name = "ChimneySmoke"
	_smoke.position = Vector3(3.75, 4.05, -3.2)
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

	# 3. Net Loft: open timber shelter with ochre roof, draped nets and floats
	add_child(HarborArt.box("NetLoftPad", Vector3(2.4, 0.1, 2.8), Vector3(-4.2, 0.95, 2.4),
		HarborArt.tex_mat(_load_tex("loft_timber.png"), Color(0.9, 0.8, 0.68), Vector3(2.0, 2.0, 1.0), 0.88)))
	var post_mat := HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	for px in [-5.3, -3.1]:
		for pz in [1.1, 3.7]:
			add_child(HarborArt.box("LoftPost", Vector3(0.14, 2.1, 0.14), Vector3(px, 2.0, pz), post_mat))
	add_child(HarborArt.box("LoftBeam", Vector3(2.5, 0.12, 0.14), Vector3(-4.2, 3.05, 1.1), post_mat))
	add_child(HarborArt.box("LoftBeam", Vector3(2.5, 0.12, 0.14), Vector3(-4.2, 3.05, 3.7), post_mat))
	var roof := HarborArt.gable_roof("LoftRoof", 2.8, 3.1, 0.8, Vector3(-4.2, 3.5, 2.4), HarborArt.mat(HarborArt.SHED_OCHRE, 0.85))
	roof.rotation_degrees = Vector3(0.0, 0.0, 0.0)
	add_child(roof)
	var net_mat := StandardMaterial3D.new()
	net_mat.albedo_color = Color(0.22, 0.40, 0.36, 0.85)
	net_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	net_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	net_mat.roughness = 1.0
	add_child(HarborArt.box("NetRack", Vector3(0.06, 1.5, 2.4), Vector3(-5.25, 2.15, 2.4), net_mat))
	var float_mat := HarborArt.mat(Color(0.95, 0.50, 0.18), 0.6)
	for k in range(6):
		var fl := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.09
		sm.height = 0.18
		sm.radial_segments = 8
		sm.rings = 4
		fl.mesh = sm
		fl.position = Vector3(-5.2, 2.88, 1.4 + float(k) * 0.4)
		fl.material_override = float_mat
		add_child(fl)
	var lobster := HarborArt.model("pirate-kit", "crate", 0.32)
	lobster.position = Vector3(-3.6, 1.0, 1.6)
	add_child(lobster)

	_net_loft_upgrade_node = Node3D.new()
	_net_loft_upgrade_node.name = "NetLoftGearBox"
	_net_loft_upgrade_node.position = Vector3(-3.9, 1.0, 2.6)
	_net_loft_upgrade_node.visible = false
	add_child(_net_loft_upgrade_node)
	var gear_a := HarborArt.model("pirate-kit", "barrel", 0.36)
	gear_a.position = Vector3(0.3, 0.0, 0.5)
	_net_loft_upgrade_node.add_child(gear_a)
	var gear_b := HarborArt.model("pirate-kit", "crate-bottles", 0.36)
	gear_b.position = Vector3(0.0, 0.0, -0.3)
	_net_loft_upgrade_node.add_child(gear_b)
	var reel := HarborArt.cylinder("NetReel", 0.35, 0.5, Vector3(0.4, 0.4, -0.4), HarborArt.mat(Color(0.22, 0.40, 0.36), 0.9), 12)
	reel.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_net_loft_upgrade_node.add_child(reel)

	_staff_root = Node3D.new()
	_staff_root.name = "HiredStaff"
	add_child(_staff_root)


func _build_berth_chip() -> void:
	_berth_chip = HarborArt.world_label("", 34, Color(1.0, 0.97, 0.90))
	_berth_chip.name = "BerthTripChip"
	_berth_chip.position = Vector3(-3.0, 3.2, 6.2)
	_berth_chip.pixel_size = 0.008
	_berth_chip.visible = false
	add_child(_berth_chip)


func _build_hover_label() -> void:
	_hover_label = HarborArt.world_label("", 40, Color(1.0, 0.98, 0.92))
	_hover_label.name = "HoverLabel"
	_hover_label.pixel_size = 0.007
	_hover_label.visible = false
	add_child(_hover_label)


func _build_click_hitboxes() -> void:
	var boxes := [
		["OfficeHitbox", Vector3(5.2, 2.8, 4.4), Vector3(-1.4, 2.3, -0.7), "trip"],
		["ColdStoreHitbox", Vector3(3.2, 2.0, 3.1), Vector3(3.25, 1.9, 0.45), "stock"],
		["SmokerHitbox", Vector3(3.0, 2.2, 2.4), Vector3(3.3, 2.0, -2.75), "build"],
		["NetLoftHitbox", Vector3(2.4, 1.8, 2.8), Vector3(-4.2, 1.8, 2.4), "build"],
		["OwnerHitbox", Vector3(1.2, 2.0, 1.2), Vector3(4.2, 1.8, 6.6), "fish"],
		["BoatHitbox", Vector3(4.5, 2.0, 2.2), Vector3(-3.0, 1.1, 6.2), "trip"],
	]
	for b in boxes:
		var sb := StaticBody3D.new()
		sb.name = b[0]
		sb.position = b[2]
		sb.set_meta("diorama_action", b[3])
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = b[1]
		cs.shape = shape
		sb.add_child(cs)
		add_child(sb)
		_hitboxes[b[0]] = sb


func _build_staff_figure(member: Dictionary, index: int) -> Dictionary:
	var root := Node3D.new()
	root.name = "Staff_" + str(member["id"])
	var model_name: String = STAFF_MODELS[absi(hash(str(member["id"]))) % STAFF_MODELS.size()]
	var model := HarborArt.model("mini-characters", model_name, STAFF_SCALE)
	root.add_child(model)
	root.add_child(HarborArt.blob_shadow(0.4, 0.4))
	# Carried crate (shown while hauling catch)
	var crate := HarborArt.model("pirate-kit", "crate", 0.26)
	crate.position = Vector3(0.0, 0.55, 0.32)
	crate.visible = false
	root.add_child(crate)
	var role_col := Color.html(str(member.get("hat_color", "#f2c14e")))
	var tag := HarborArt.world_label(str(member.get("name", "Crew")).split(" ")[0], 26, Color(1.0, 0.98, 0.92), role_col.darkened(0.55))
	tag.position = Vector3(0.0, 1.62, 0.0)
	tag.pixel_size = 0.006
	tag.no_depth_test = false
	root.add_child(tag)
	return {"root": root, "model": model, "crate": crate}


func _load_tex(filename: String) -> Texture2D:
	var path := TEX_DIR + filename
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null

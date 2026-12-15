class_name CutawayRoom
extends Node3D
## Dollhouse cut-away building: the two walls facing the diorama camera drop to low stubs so the
## interior stays readable (Two Point style), while the far walls keep windows, trim and wall art.
## `room_kind` picks the interior set: starter rooms "office" / "cold" and the M11 plot
## buildings "bait_station", "crew_mess", "training_shed", "sales_counter", "boat_shed",
## "aquarium" and "cannery".

signal hidden_walls_changed(hidden_names: PackedStringArray)

const TEX_DIR := "res://assets/textures/"
const KIND_SIZES: Dictionary = {
	"office": Vector3(5.2, 2.8, 4.4),
	"cold": Vector3(3.2, 2.1, 3.1),
	"bait_station": Vector3(2.8, 2.0, 2.4),
	"crew_mess": Vector3(3.2, 2.2, 2.8),
	"training_shed": Vector3(3.0, 2.0, 2.6),
	"sales_counter": Vector3(3.0, 2.0, 2.6),
	"boat_shed": Vector3(3.2, 2.4, 3.0),
	"aquarium": Vector3(3.2, 2.4, 3.0),
	"cannery": Vector3(3.2, 2.4, 3.0),
}
const KIND_LABELS: Dictionary = {
	"office": "HARBOR OFFICE",
	"cold": "COLD STORE",
	"bait_station": "BAIT STATION",
	"crew_mess": "CREW MESS",
	"training_shed": "TRAINING SHED",
	"sales_counter": "SALES COUNTER",
	"boat_shed": "BOAT SHED",
	"aquarium": "AQUARIUM",
	"cannery": "CANNERY",
}

@export var room_size: Vector3 = Vector3(5.2, 2.8, 4.4)
@export var wall_thickness: float = 0.22
@export var floor_texture: Texture2D
@export var wall_texture: Texture2D
@export var room_kind: String = "office"
@export var wall_tint: Color = HarborArt.SHED_RED
@export var interior_light_color: Color = Color(1.0, 0.80, 0.55)
@export var interior_light_energy: float = 0.9
@export var door_wall: String = "South"

var time_of_day: TimeOfDay
var _walls: Dictionary = {} # name -> { node: Node3D, stub: Node3D, normal: Vector3 }
var _hidden_walls: PackedStringArray = PackedStringArray()


static func default_room_size(kind: String) -> Vector3:
	return KIND_SIZES.get(kind, KIND_SIZES["office"])


static func kind_label(kind: String) -> String:
	return str(KIND_LABELS.get(kind, kind.to_upper()))


static func _style(kind: String) -> Dictionary:
	match kind:
		"cold":
			return {"floor": "cold_tile.png", "wall": "wall_cold_metal.png", "tint": Color(0.62, 0.74, 0.82),
				"light": HarborArt.FROST, "floor_tint": Color(0.86, 0.93, 0.96), "door": Color(0.82, 0.86, 0.88)}
		"bait_station":
			return {"floor": "pier_planks.png", "wall": "loft_timber.png", "tint": HarborArt.SHED_SLATE,
				"light": HarborArt.LANTERN, "floor_tint": Color(0.88, 0.80, 0.68), "door": HarborArt.TIMBER}
		"crew_mess":
			return {"floor": "office_oak.png", "wall": "wall_clapboard.png", "tint": HarborArt.SHED_OCHRE,
				"light": HarborArt.LANTERN, "floor_tint": Color(0.95, 0.88, 0.76), "door": HarborArt.SHED_RED}
		"training_shed":
			return {"floor": "loft_timber.png", "wall": "wall_clapboard.png", "tint": HarborArt.TIMBER,
				"light": HarborArt.LANTERN, "floor_tint": Color(0.88, 0.82, 0.72), "door": HarborArt.SHED_SLATE}
		"sales_counter":
			return {"floor": "pier_planks.png", "wall": "wall_clapboard.png", "tint": HarborArt.CREAM,
				"light": HarborArt.LANTERN, "floor_tint": Color(0.92, 0.86, 0.74), "door": HarborArt.SHED_OCHRE}
		"boat_shed":
			return {"floor": "pier_planks.png", "wall": "loft_timber.png", "tint": HarborArt.SHED_SLATE,
				"light": HarborArt.LANTERN, "floor_tint": Color(0.86, 0.80, 0.70), "door": HarborArt.TIMBER}
		"aquarium":
			return {"floor": "cold_tile.png", "wall": "wall_cold_metal.png", "tint": HarborArt.SHED_SLATE,
				"light": HarborArt.FROST, "floor_tint": Color(0.84, 0.92, 0.96), "door": HarborArt.SHED_OCHRE}
		"cannery":
			return {"floor": "concrete_quay.png", "wall": "wall_clapboard.png", "tint": HarborArt.STONE,
				"light": HarborArt.LANTERN, "floor_tint": Color(0.84, 0.82, 0.78), "door": HarborArt.SHED_SLATE}
		_:
			return {"floor": "office_oak.png", "wall": "wall_clapboard.png", "tint": HarborArt.SHED_RED,
				"light": Color(1.0, 0.80, 0.55), "floor_tint": Color(0.95, 0.88, 0.78), "door": HarborArt.SHED_SLATE}


func _ready() -> void:
	if _walls.is_empty():
		build_room()


func _apply_kind_defaults() -> void:
	var style := _style(room_kind)
	if room_kind != "office" and room_size.is_equal_approx(KIND_SIZES["office"]):
		room_size = default_room_size(room_kind)
	if floor_texture == null:
		floor_texture = _load_tex(str(style.get("floor", "")))
	if wall_texture == null:
		wall_texture = _load_tex(str(style.get("wall", "")))
	if room_kind != "office" and wall_tint.is_equal_approx(HarborArt.SHED_RED):
		wall_tint = style.get("tint", wall_tint)
	if room_kind != "office" and interior_light_color.is_equal_approx(Color(1.0, 0.80, 0.55)):
		interior_light_color = style.get("light", interior_light_color)


func _load_tex(filename: String) -> Texture2D:
	if filename == "":
		return null
	var path := TEX_DIR + filename
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func build_room() -> void:
	_apply_kind_defaults()
	for child in get_children():
		child.queue_free()
	_walls.clear()

	var w := room_size.x
	var h := room_size.y
	var d := room_size.z
	var t := wall_thickness
	var style := _style(room_kind)

	# Floor slab (slightly proud of the walls so the base reads as a plinth)
	var floor_tint: Color = style.get("floor_tint", Color(0.95, 0.88, 0.78))
	var floor_node := HarborArt.box("Floor", Vector3(w + 0.12, 0.16, d + 0.12), Vector3(0.0, 0.08, 0.0),
		HarborArt.tex_mat(floor_texture, floor_tint, Vector3(2.0, 2.0, 1.0), 0.8))
	add_child(floor_node)
	add_child(HarborArt.box("Skirting", Vector3(w + 0.16, 0.08, d + 0.16), Vector3(0.0, 0.02, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))

	var outer := HarborArt.tex_mat(wall_texture, wall_tint, Vector3(2.0, 1.5, 1.0), 0.9)
	var trim := HarborArt.mat(HarborArt.CREAM, 0.8)
	var cap_mat := HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	var wall_defs := [
		["North", Vector3(w, h, t), Vector3(0.0, 0.0, -d * 0.5 + t * 0.5), Vector3(0.0, 0.0, -1.0)],
		["South", Vector3(w, h, t), Vector3(0.0, 0.0, d * 0.5 - t * 0.5), Vector3(0.0, 0.0, 1.0)],
		["East", Vector3(t, h, d), Vector3(w * 0.5 - t * 0.5, 0.0, 0.0), Vector3(1.0, 0.0, 0.0)],
		["West", Vector3(t, h, d), Vector3(-w * 0.5 + t * 0.5, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0)],
	]
	for wd in wall_defs:
		var wall_name: String = wd[0]
		var size: Vector3 = wd[1]
		var pos: Vector3 = wd[2]
		var normal: Vector3 = wd[3]
		var along_x := size.x > size.z
		var span := size.x if along_x else size.z

		# Full wall group (body + cap + corner posts + window/door)
		var wall := Node3D.new()
		wall.name = "Wall" + wall_name
		wall.position = pos
		wall.set_meta("no_batch", true)
		add_child(wall)
		wall.add_child(HarborArt.box("Body", size, Vector3(0.0, h * 0.5 + 0.16, 0.0), outer))
		var cap_size := Vector3(size.x + 0.06, 0.1, size.z + 0.06) if along_x else Vector3(size.x + 0.06, 0.1, size.z + 0.06)
		wall.add_child(HarborArt.box("Cap", cap_size, Vector3(0.0, h + 0.21, 0.0), cap_mat))
		for end in [-1.0, 1.0]:
			var post_pos := Vector3(end * (span * 0.5), h * 0.5 + 0.16, 0.0) if along_x else Vector3(0.0, h * 0.5 + 0.16, end * (span * 0.5))
			wall.add_child(HarborArt.box("CornerPost", Vector3(t + 0.08, h + 0.02, t + 0.08), post_pos, trim))
		if wall_name == door_wall:
			_add_door(wall, along_x, normal, h, t)
		else:
			_add_window(wall, along_x, normal, h, t, wall_name)
		_add_wall_art(wall, wall_name, along_x, normal, h, t)
		# Cap, posts, frames, mullions, wall art and flower boxes -> one vertex-coloured mesh
		# per wall; the textured body and emissive window glass stay separate.
		HarborArt.merge_static(wall, "TrimMesh")

		# Low stub shown while the wall is cut away
		var stub := Node3D.new()
		stub.name = "Stub" + wall_name
		stub.position = pos
		stub.visible = false
		stub.set_meta("no_batch", true)
		add_child(stub)
		var stub_h := 0.42
		var stub_body := HarborArt.box("StubBody", Vector3(size.x, stub_h, size.z), Vector3(0.0, stub_h * 0.5 + 0.16, 0.0), outer)
		stub_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stub.add_child(stub_body)
		var stub_cap := HarborArt.box("StubCap", Vector3(cap_size.x, 0.08, cap_size.z), Vector3(0.0, stub_h + 0.2, 0.0), cap_mat)
		stub_cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stub.add_child(stub_cap)

		_walls[wall_name] = {"node": wall, "stub": stub, "normal": normal}

	var lamp := OmniLight3D.new()
	lamp.name = "InteriorLight"
	lamp.position = Vector3(0.0, h - 0.4, 0.0)
	lamp.light_color = interior_light_color
	lamp.light_energy = interior_light_energy
	lamp.omni_range = maxf(w, d) * 0.95
	lamp.omni_attenuation = 1.2
	lamp.light_cull_mask = 1 # don't light the sea (layer 2)
	add_child(lamp)

	match room_kind:
		"office":
			_add_office_props()
		"cold":
			_add_cold_props()
		"bait_station":
			_add_bait_station_props()
		"crew_mess":
			_add_crew_mess_props()
		"training_shed":
			_add_training_shed_props()
		"sales_counter":
			_add_sales_counter_props()
		"boat_shed":
			_add_boat_shed_props()
		"aquarium":
			_add_aquarium_props()
		"cannery":
			_add_cannery_props()
	# Skirting + every solid matte prop -> one vertex-coloured mesh per room.
	HarborArt.merge_static(self, "PropsMesh")


func _add_window(wall: Node3D, along_x: bool, normal: Vector3, h: float, t: float, wall_name: String) -> void:
	var frame := HarborArt.mat(HarborArt.CREAM, 0.8)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.55, 0.72, 0.80)
	glass.roughness = 0.15
	glass.emission_enabled = true
	glass.emission = interior_light_color
	glass.emission_energy_multiplier = 0.3
	var count := 2 if (along_x and room_size.x > 4.0) or (not along_x and room_size.z > 4.0) else 1
	for i in range(count):
		var off := 0.0 if count == 1 else (-0.9 if i == 0 else 0.9)
		var c := Vector3(off, h * 0.58 + 0.16, 0.0) if along_x else Vector3(0.0, h * 0.58 + 0.16, off)
		var fsize := Vector3(0.9, 0.9, t + 0.06) if along_x else Vector3(t + 0.06, 0.9, 0.9)
		var gsize := Vector3(0.74, 0.74, t + 0.08) if along_x else Vector3(t + 0.08, 0.74, 0.74)
		wall.add_child(HarborArt.box("WindowFrame", fsize, c, frame))
		var glass_box := HarborArt.box("WindowGlass", gsize, c, glass)
		glass_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wall.add_child(glass_box)
		var bar_v := Vector3(0.05, 0.74, t + 0.1) if along_x else Vector3(t + 0.1, 0.74, 0.05)
		var bar_h := Vector3(0.74, 0.05, t + 0.1) if along_x else Vector3(t + 0.1, 0.05, 0.74)
		wall.add_child(HarborArt.box("Mullion", bar_v, c, frame))
		wall.add_child(HarborArt.box("Transom", bar_h, c, frame))
		# Flower box under the office windows
		if room_kind == "office":
			var sill_pos := c + normal * (t * 0.5 + 0.12) + Vector3(0.0, -0.52, 0.0)
			var box_size := Vector3(0.8, 0.18, 0.22) if along_x else Vector3(0.22, 0.18, 0.8)
			wall.add_child(HarborArt.box("FlowerBox", box_size, sill_pos, HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))
			for k in range(3):
				var fp := sill_pos + (Vector3(-0.25 + 0.25 * k, 0.14, 0.0) if along_x else Vector3(0.0, 0.14, -0.25 + 0.25 * k))
				var bloom := MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = 0.09
				sm.height = 0.16
				sm.radial_segments = 8
				sm.rings = 4
				bloom.mesh = sm
				bloom.position = fp
				bloom.material_override = HarborArt.mat([Color(0.95, 0.42, 0.45), Color(0.98, 0.85, 0.35), Color(0.55, 0.42, 0.85)][k], 0.8)
				wall.add_child(bloom)
	wall.set_meta("glass", glass)


func _add_door(wall: Node3D, along_x: bool, normal: Vector3, h: float, t: float) -> void:
	var style := _style(room_kind)
	var door_col: Color = style.get("door", HarborArt.SHED_SLATE)
	var c := Vector3(0.6, 0.16 + 1.0, 0.0) if along_x else Vector3(0.0, 0.16 + 1.0, 0.6)
	var dsize := Vector3(0.95, 2.0, t + 0.06) if along_x else Vector3(t + 0.06, 2.0, 0.95)
	wall.add_child(HarborArt.box("DoorFrame", dsize + Vector3(0.14, 0.1, 0.0) if along_x else dsize + Vector3(0.0, 0.1, 0.14), c, HarborArt.mat(HarborArt.CREAM, 0.8)))
	wall.add_child(HarborArt.box("Door", dsize + Vector3(0.0, 0.0, 0.02) if along_x else dsize + Vector3(0.02, 0.0, 0.0), c, HarborArt.mat(door_col, 0.75)))
	var knob_pos := c + normal * (t * 0.5 + 0.04) + (Vector3(0.32, 0.0, 0.0) if along_x else Vector3(0.0, 0.0, 0.32))
	wall.add_child(HarborArt.box("Knob", Vector3(0.07, 0.07, 0.07), knob_pos, HarborArt.mat(Color(0.85, 0.68, 0.28), 0.35)))
	# Name board above the door
	var label_text := kind_label(room_kind)
	var label := Label3D.new()
	label.text = label_text
	var sign_pos := c + normal * (t * 0.5 + 0.03) + Vector3(0.0, 1.22, 0.0)
	var board_len := maxf(1.4, 0.125 * float(label_text.length()))
	var sign_size := Vector3(board_len, 0.34, 0.06) if along_x else Vector3(0.06, 0.34, board_len)
	wall.add_child(HarborArt.box("NameBoard", sign_size, sign_pos, HarborArt.mat(HarborArt.CREAM, 0.8)))
	label.font_size = 40 if label_text.length() <= 11 else 32
	label.pixel_size = 0.005
	label.modulate = HarborArt.TIMBER_DARK
	label.outline_size = 0
	var f := load("res://ui/fonts/Nunito-800.ttf") as Font
	if f != null:
		label.font = f
	label.position = sign_pos + normal * 0.04
	label.basis = Basis.looking_at(-normal, Vector3.UP)
	wall.add_child(label)


func _add_wall_art(wall: Node3D, wall_name: String, along_x: bool, normal: Vector3, h: float, t: float) -> void:
	# Interior decor hangs on the inside face (-normal side) of the far walls.
	var inside := -normal * (t * 0.5 + 0.03)
	if room_kind == "office" and wall_name == "North":
		var board := HarborArt.box("ChartBoard", Vector3(1.5, 0.9, 0.05), inside + Vector3(-1.4, h * 0.55, 0.0), HarborArt.mat(Color(0.86, 0.80, 0.62), 0.9))
		wall.add_child(board)
		wall.add_child(HarborArt.box("ChartSea", Vector3(1.2, 0.6, 0.06), inside + Vector3(-1.4, h * 0.55, 0.0), HarborArt.mat(Color(0.45, 0.66, 0.74), 0.9)))
		wall.add_child(HarborArt.box("ChartIsland", Vector3(0.3, 0.2, 0.07), inside + Vector3(-1.5, h * 0.57, 0.0), HarborArt.mat(Color(0.56, 0.66, 0.40), 0.9)))
		wall.add_child(HarborArt.box("Shelf", Vector3(1.4, 0.06, 0.3), inside * 2.0 + Vector3(1.3, h * 0.62, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))
		for k in range(4):
			wall.add_child(HarborArt.box("Book", Vector3(0.12, 0.3, 0.22), inside * 2.0 + Vector3(0.85 + k * 0.16, h * 0.62 + 0.18, 0.0),
				HarborArt.mat([HarborArt.SHED_RED, HarborArt.SHED_SLATE, HarborArt.SHED_OCHRE, Color(0.36, 0.52, 0.36)][k], 0.85)))
	elif room_kind == "cold" and (wall_name == "North" or wall_name == "East"):
		# Steel racking with ice trays
		var rack := HarborArt.mat(Color(0.70, 0.76, 0.80), 0.45)
		for level in [0.7, 1.35]:
			var size := Vector3(room_size.x - 0.6, 0.05, 0.4) if along_x else Vector3(0.4, 0.05, room_size.z - 0.6)
			wall.add_child(HarborArt.box("Rack", size, -normal * (t * 0.5 + 0.26) + Vector3(0.0, level, 0.0), rack))
			var ice := Vector3(size.x * 0.9, 0.08, size.z * 0.9)
			wall.add_child(HarborArt.box("IceTray", ice, -normal * (t * 0.5 + 0.26) + Vector3(0.0, level + 0.07, 0.0), HarborArt.mat(Color(0.86, 0.95, 1.0), 0.3)))
	elif wall_name == "North" and room_kind in ["bait_station", "crew_mess", "training_shed", "sales_counter", "boat_shed", "aquarium", "cannery"]:
		_add_new_kind_wall_art(wall, room_kind, along_x, inside, h, t)


func _add_new_kind_wall_art(wall: Node3D, kind: String, along_x: bool, inside: Vector3, h: float, _t: float) -> void:
	var x_off := -0.15 if along_x else 0.0
	match kind:
		"bait_station":
			# Knife board beside the bait bench
			wall.add_child(HarborArt.box("KnifeBoard", Vector3(0.72, 0.46, 0.05), inside + Vector3(x_off - 0.35, h * 0.55, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))
			for k in range(3):
				wall.add_child(HarborArt.box("Knife", Vector3(0.05, 0.3, 0.045), inside + Vector3(x_off - 0.62 + k * 0.24, h * 0.53, 0.0), HarborArt.mat(HarborArt.CREAM if k == 1 else HarborArt.STONE, 0.45)))
		"crew_mess":
			# Spice shelf with jars
			wall.add_child(HarborArt.box("SpiceShelf", Vector3(0.95, 0.06, 0.24), inside * 2.0 + Vector3(x_off - 0.75, h * 0.62, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))
			for k in range(3):
				wall.add_child(HarborArt.cylinder("Jar", 0.08, 0.18, inside * 2.0 + Vector3(x_off - 1.05 + k * 0.28, h * 0.62 + 0.12, 0.0), HarborArt.mat([HarborArt.SHED_RED, HarborArt.SHED_OCHRE, HarborArt.SHED_SLATE][k], 0.6), 8))
		"training_shed":
			# Knot board with practice pegs
			wall.add_child(HarborArt.box("KnotBoard", Vector3(0.85, 0.52, 0.05), inside + Vector3(x_off - 0.65, h * 0.55, 0.0), HarborArt.mat(HarborArt.ROPE, 0.95)))
			for k in range(4):
				wall.add_child(HarborArt.cylinder("Knot", 0.05, 0.07, inside + Vector3(x_off - 0.92 + k * 0.18, h * 0.55, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK if k % 2 == 0 else HarborArt.CREAM, 0.8), 6))
		"sales_counter":
			# Jar shelf behind the counter
			wall.add_child(HarborArt.box("JarShelf", Vector3(0.95, 0.06, 0.26), inside * 2.0 + Vector3(x_off - 0.55, h * 0.66, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))
			for k in range(3):
				wall.add_child(HarborArt.cylinder("Jar", 0.09, 0.2, inside * 2.0 + Vector3(x_off - 0.86 + k * 0.3, h * 0.66 + 0.13, 0.0), HarborArt.mat([HarborArt.SHED_OCHRE, HarborArt.SHED_RED, HarborArt.CREAM][k], 0.55), 8))
		"boat_shed":
			wall.add_child(HarborArt.box("PegBoard", Vector3(0.85, 0.46, 0.05), inside + Vector3(x_off - 0.65, h * 0.6, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))
			wall.add_child(HarborArt.cylinder("RopeCoil", 0.15, 0.06, inside * 2.0 + Vector3(x_off - 0.72, h * 0.6, 0.0), HarborArt.mat(HarborArt.ROPE, 0.95), 10))
			wall.add_child(HarborArt.box("Saw", Vector3(0.06, 0.36, 0.04), inside + Vector3(x_off - 0.55, h * 0.6, 0.0), HarborArt.mat(HarborArt.STONE, 0.5)))
		"aquarium":
			# Brass valve pipe on the wall above the tank
			var brass := HarborArt.mat(HarborArt.ROPE, 0.45)
			wall.add_child(HarborArt.box("TankPipe", Vector3(1.4, 0.06, 0.06), inside + Vector3(x_off + 0.15, h * 0.86, 0.0), brass))
			wall.add_child(HarborArt.cylinder("Valve", 0.09, 0.16, inside * 2.0 + Vector3(x_off - 0.5, h * 0.86, -0.05), brass, 8))
		"cannery":
			wall.add_child(HarborArt.box("CanShelf", Vector3(1.1, 0.06, 0.26), inside * 2.0 + Vector3(x_off - 0.3, h * 0.7, 0.0), HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)))
			for k in range(4):
				wall.add_child(HarborArt.cylinder("ShelfCan", 0.07, 0.16, inside * 2.0 + Vector3(x_off - 0.68 + k * 0.24, h * 0.7 + 0.11, 0.0), HarborArt.mat(HarborArt.STONE if k % 2 == 0 else HarborArt.CREAM, 0.5), 8))


func _add_office_props() -> void:
	var wood := HarborArt.mat(HarborArt.TIMBER, 0.85)
	var dark := HarborArt.mat(HarborArt.TIMBER_DARK, 0.85)
	# Rug
	add_child(HarborArt.box("Rug", Vector3(2.4, 0.03, 1.7), Vector3(0.2, 0.175, 0.3), HarborArt.mat(Color(0.62, 0.26, 0.22), 1.0)))
	add_child(HarborArt.box("RugBorder", Vector3(2.0, 0.035, 1.3), Vector3(0.2, 0.18, 0.3), HarborArt.mat(Color(0.86, 0.70, 0.42), 1.0)))
	# Desk with legs
	var desk := Node3D.new()
	desk.name = "Desk"
	desk.position = Vector3(0.6, 0.16, -0.7)
	add_child(desk)
	desk.add_child(HarborArt.box("Top", Vector3(1.8, 0.1, 0.9), Vector3(0, 0.8, 0), wood))
	for lx in [-0.82, 0.82]:
		for lz in [-0.38, 0.38]:
			desk.add_child(HarborArt.box("Leg", Vector3(0.09, 0.76, 0.09), Vector3(lx, 0.38, lz), dark))
	desk.add_child(HarborArt.box("Drawers", Vector3(0.5, 0.5, 0.8), Vector3(0.6, 0.5, 0), wood))
	desk.add_child(HarborArt.box("Ledger", Vector3(0.5, 0.06, 0.36), Vector3(-0.3, 0.88, 0.05), HarborArt.mat(Color(0.20, 0.38, 0.30), 0.8)))
	desk.add_child(HarborArt.box("LedgerPages", Vector3(0.46, 0.04, 0.32), Vector3(-0.3, 0.9, 0.05), HarborArt.mat(HarborArt.CREAM, 0.9)))
	var mug := HarborArt.cylinder("Mug", 0.06, 0.12, Vector3(0.35, 0.91, -0.2), HarborArt.mat(HarborArt.SHED_RED, 0.6), 8)
	desk.add_child(mug)
	# Desk lamp
	desk.add_child(HarborArt.cylinder("LampBase", 0.1, 0.04, Vector3(0.7, 0.87, -0.25), dark, 8))
	desk.add_child(HarborArt.box("LampArm", Vector3(0.03, 0.4, 0.03), Vector3(0.7, 1.07, -0.25), dark))
	var shade := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.05
	cone.bottom_radius = 0.14
	cone.height = 0.14
	shade.mesh = cone
	shade.position = Vector3(0.7, 1.27, -0.2)
	shade.material_override = HarborArt.mat(Color(0.28, 0.45, 0.38), 0.6, Color(0.3, 0.25, 0.1))
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	desk.add_child(shade)
	# Chair
	var chair := Node3D.new()
	chair.name = "Chair"
	chair.position = Vector3(0.4, 0.16, 0.1)
	add_child(chair)
	chair.add_child(HarborArt.box("Seat", Vector3(0.55, 0.08, 0.55), Vector3(0, 0.48, 0), wood))
	chair.add_child(HarborArt.box("Back", Vector3(0.55, 0.6, 0.07), Vector3(0, 0.8, 0.25), wood))
	for lx in [-0.23, 0.23]:
		for lz in [-0.23, 0.23]:
			chair.add_child(HarborArt.box("Leg", Vector3(0.06, 0.46, 0.06), Vector3(lx, 0.23, lz), dark))
	# Filing cabinet
	var cab := Node3D.new()
	cab.position = Vector3(-2.1, 0.16, -1.6)
	add_child(cab)
	cab.add_child(HarborArt.box("Cabinet", Vector3(0.75, 1.5, 0.6), Vector3(0, 0.75, 0), HarborArt.mat(HarborArt.SHED_SLATE, 0.6)))
	for k in range(3):
		cab.add_child(HarborArt.box("Handle", Vector3(0.22, 0.04, 0.04), Vector3(0, 0.35 + k * 0.45, 0.32), HarborArt.mat(Color(0.85, 0.68, 0.28), 0.35)))
	# Potted plant & barrel stool
	var pot := HarborArt.cylinder("Pot", 0.2, 0.32, Vector3(-2.1, 0.32, 1.5), HarborArt.mat(Color(0.72, 0.40, 0.26), 0.9), 10)
	add_child(pot)
	var plant := HarborArt.model("nature-kit", "plant_bush", 1.6)
	plant.position = Vector3(-2.1, 0.46, 1.5)
	add_child(plant)
	var barrel := HarborArt.model("pirate-kit", "barrel", 0.38)
	barrel.position = Vector3(1.9, 0.16, 1.4)
	add_child(barrel)
	# Pendant lamp over the desk
	add_child(HarborArt.box("PendantCord", Vector3(0.02, 0.9, 0.02), Vector3(0.6, room_size.y - 0.3, -0.4), dark))
	var pendant := MeshInstance3D.new()
	var pc := CylinderMesh.new()
	pc.top_radius = 0.08
	pc.bottom_radius = 0.28
	pc.height = 0.22
	pendant.mesh = pc
	pendant.position = Vector3(0.6, room_size.y - 0.85, -0.4)
	pendant.material_override = HarborArt.mat(Color(0.20, 0.36, 0.30), 0.6, Color(0.5, 0.35, 0.15))
	pendant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pendant)
	for n in [desk, chair, cab]:
		var sh := HarborArt.blob_shadow(0.7, 0.3)
		sh.position = (n as Node3D).position + Vector3(0.0, 0.01, 0.0)
		add_child(sh)


func _add_cold_props() -> void:
	# Drain grate & ice chest; crates are spawned live by HarborDiorama.
	add_child(HarborArt.box("Drain", Vector3(0.6, 0.02, 0.6), Vector3(0.9, 0.17, 0.9), HarborArt.mat(Color(0.35, 0.40, 0.44), 0.5)))
	var chest := HarborArt.box("IceChest", Vector3(0.9, 0.55, 0.6), Vector3(-0.9, 0.44, 1.05), HarborArt.mat(Color(0.88, 0.93, 0.96), 0.4))
	add_child(chest)
	add_child(HarborArt.box("IceChestLid", Vector3(0.94, 0.06, 0.64), Vector3(-0.9, 0.74, 1.05), HarborArt.mat(HarborArt.SHED_SLATE, 0.5)))
	# Cold mist drifting low over the floor
	var mist := CPUParticles3D.new()
	mist.name = "ColdMist"
	mist.amount = 14
	mist.lifetime = 4.0
	mist.preprocess = 4.0
	mist.position = Vector3(0.0, 0.3, 0.0)
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(room_size.x * 0.4, 0.05, room_size.z * 0.4)
	mist.direction = Vector3(1, 0.2, 0)
	mist.spread = 180.0
	mist.initial_velocity_min = 0.05
	mist.initial_velocity_max = 0.15
	mist.gravity = Vector3.ZERO
	mist.scale_amount_min = 0.6
	mist.scale_amount_max = 1.1
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.2))
	curve.add_point(Vector2(0.5, 1.0))
	curve.add_point(Vector2(1.0, 0.3))
	mist.scale_amount_curve = curve
	var qm := QuadMesh.new()
	qm.size = Vector2(0.9, 0.5)
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mm.albedo_color = Color(0.9, 0.97, 1.0, 0.16)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	mm.albedo_texture = gt
	qm.material = mm
	mist.mesh = qm
	add_child(mist)


func update_for_camera(camera: Camera3D, force_show_all: bool = false) -> void:
	if camera == null or _walls.is_empty():
		return

	# Direction from room center toward the camera on the XZ plane
	var cam_back := camera.global_transform.basis.z
	var to_cam_xz := Vector3(cam_back.x, 0.0, cam_back.z)
	if to_cam_xz.length_squared() < 0.0001:
		return
	to_cam_xz = to_cam_xz.normalized()

	var newly_hidden := PackedStringArray()
	for wall_name in ["North", "South", "East", "West"]:
		var entry: Dictionary = _walls[wall_name]
		var wall_node: Node3D = entry["node"]
		var stub: Node3D = entry["stub"]
		var local_normal: Vector3 = entry["normal"]
		var world_normal := (global_transform.basis * local_normal)
		world_normal.y = 0.0
		world_normal = world_normal.normalized()

		var should_hide := (not force_show_all) and (world_normal.dot(to_cam_xz) > 0.15)
		wall_node.visible = not should_hide
		stub.visible = should_hide
		if should_hide:
			newly_hidden.append(wall_name)

	if newly_hidden != _hidden_walls:
		_hidden_walls = newly_hidden
		hidden_walls_changed.emit(_hidden_walls)


func get_hidden_walls() -> PackedStringArray:
	return _hidden_walls


## Window glass materials (for night glow).
func get_window_materials() -> Array[StandardMaterial3D]:
	var out: Array[StandardMaterial3D] = []
	for wn in _walls:
		var n: Node3D = _walls[wn]["node"]
		if n.has_meta("glass"):
			out.append(n.get_meta("glass"))
	return out


# ------------------------------------------------------- M11 plot room props ----

func _p_box(node_name: String, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var mi := HarborArt.box(node_name, size, pos, mat)
	if rot_deg != Vector3.ZERO:
		mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _p_cyl(node_name: String, radius: float, height: float, pos: Vector3, mat: Material, sides: int = 10, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var mi := HarborArt.cylinder(node_name, radius, height, pos, mat, sides)
	if rot_deg != Vector3.ZERO:
		mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _p_shadow(radius: float, pos: Vector3, strength: float = 0.3) -> void:
	var sh := HarborArt.blob_shadow(radius, strength)
	sh.position = Vector3(pos.x, 0.17, pos.z)
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sh)


func _p_model(kit: String, model_name: String, scale_f: float, pos: Vector3, rot_y: float = 0.0, shadow_radius: float = 0.0) -> void:
	var m := HarborArt.model(kit, model_name, scale_f)
	m.position = pos
	m.rotation.y = rot_y
	add_child(m)
	for gi in m.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if shadow_radius > 0.0:
		_p_shadow(shadow_radius, pos)


func _add_bait_station_props() -> void:
	var timber := HarborArt.mat(HarborArt.TIMBER, 0.88)
	var dark := HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	var water := HarborArt.mat(HarborArt.SHED_SLATE.lightened(0.38), 0.25)
	var iron := HarborArt.mat(HarborArt.IRON, 0.55)
	# Bait tank with small fish
	_p_box("BaitTank", Vector3(0.85, 0.5, 0.55), Vector3(-0.5, 0.41, -0.5), timber)
	_p_box("BaitTankRim", Vector3(0.93, 0.07, 0.63), Vector3(-0.5, 0.69, -0.5), dark)
	_p_box("BaitWater", Vector3(0.74, 0.04, 0.46), Vector3(-0.5, 0.735, -0.5), water)
	_p_model("food-kit", "fish", 0.34, Vector3(-0.56, 0.77, -0.46), 0.4)
	_p_model("food-kit", "fish", 0.3, Vector3(-0.34, 0.77, -0.58), 2.1)
	# Prep bench with cutting board and knife
	_p_box("BaitBenchTop", Vector3(0.75, 0.08, 0.5), Vector3(0.55, 0.72, -0.6), timber)
	for lx in [0.25, 0.85]:
		for lz in [-0.8, -0.4]:
			_p_box("BaitBenchLeg", Vector3(0.07, 0.56, 0.07), Vector3(lx, 0.44, lz), dark)
	_p_box("CuttingBoard", Vector3(0.4, 0.05, 0.3), Vector3(0.5, 0.785, -0.6), HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.85))
	_p_box("BaitKnife", Vector3(0.26, 0.025, 0.05), Vector3(0.62, 0.83, -0.55), iron, Vector3(0.0, 24.0, 0.0))
	_p_model("survival-kit", "bucket", 0.5, Vector3(-0.92, 0.16, 0.55), 0.3)
	_p_shadow(0.5, Vector3(0.55, 0.17, -0.6), 0.26)
	# Rod rack on the east wall
	_p_box("RodRackPostA", Vector3(0.07, 1.3, 0.07), Vector3(1.08, 0.81, -0.25), dark)
	_p_box("RodRackPostB", Vector3(0.07, 1.3, 0.07), Vector3(1.08, 0.81, 0.55), dark)
	_p_box("RodRackBar", Vector3(0.07, 0.07, 0.9), Vector3(1.08, 1.35, 0.15), dark)
	for k in range(3):
		_p_cyl("PracticeRod", 0.02, 1.25, Vector3(1.0, 0.95, -0.05 + float(k) * 0.2), timber, 6, Vector3(0.0, 0.0, 6.0))
		_p_cyl("RodReel", 0.065, 0.045, Vector3(0.96, 0.6, -0.05 + float(k) * 0.2), iron, 8, Vector3(0.0, 0.0, 90.0))


func _add_crew_mess_props() -> void:
	var timber := HarborArt.mat(HarborArt.TIMBER, 0.88)
	var dark := HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	var iron := HarborArt.mat(HarborArt.IRON, 0.55)
	var cream := HarborArt.mat(HarborArt.CREAM, 0.88)
	# Table, benches and mugs
	_p_box("MessRug", Vector3(1.7, 0.025, 1.1), Vector3(0.0, 0.175, 0.15), HarborArt.mat(HarborArt.SHED_RED.darkened(0.12), 1.0))
	_p_box("MessTableTop", Vector3(1.35, 0.1, 0.8), Vector3(0.0, 0.86, 0.15), timber)
	for lx in [-0.55, 0.55]:
		for lz in [-0.15, 0.45]:
			_p_box("MessTableLeg", Vector3(0.09, 0.66, 0.09), Vector3(lx, 0.49, lz), dark)
	for bz in [-0.38, 0.68]:
		_p_box("MessBench", Vector3(1.35, 0.08, 0.28), Vector3(0.0, 0.55, bz), HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.88))
		for lx in [-0.5, 0.5]:
			_p_box("MessBenchLeg", Vector3(0.09, 0.35, 0.22), Vector3(lx, 0.335, bz), dark)
	_p_cyl("MessMugA", 0.07, 0.12, Vector3(-0.25, 0.97, 0.1), HarborArt.mat(HarborArt.SHED_RED, 0.6), 8)
	_p_cyl("MessMugB", 0.07, 0.12, Vector3(0.22, 0.97, 0.24), HarborArt.mat(HarborArt.SHED_OCHRE, 0.6), 8)
	# Stove with pot and flue
	_p_box("StoveBody", Vector3(0.72, 0.85, 0.55), Vector3(-1.0, 0.585, -0.90), iron)
	_p_box("StoveTop", Vector3(0.78, 0.06, 0.6), Vector3(-1.0, 1.03, -0.90), HarborArt.mat(HarborArt.STONE, 0.6))
	_p_box("StoveDoor", Vector3(0.36, 0.3, 0.04), Vector3(-1.0, 0.56, -0.61), HarborArt.mat(HarborArt.EMBER, 0.5, HarborArt.EMBER))
	_p_cyl("CookingPot", 0.18, 0.22, Vector3(-1.08, 1.17, -0.90), HarborArt.mat(HarborArt.STONE, 0.65), 10)
	_p_cyl("CookingPotLid", 0.19, 0.04, Vector3(-1.08, 1.3, -0.90), dark, 10)
	_p_cyl("StoveFlue", 0.07, 1.0, Vector3(-1.28, 1.62, -0.98), iron, 8)
	# Two-tier bunk on the east side
	for bx in [1.04]:
		for lz in [-1.12, 0.14]:
			_p_box("BunkPost", Vector3(0.07, 1.45, 0.07), Vector3(bx - 0.3, 0.885, lz), dark)
			_p_box("BunkPost", Vector3(0.07, 1.45, 0.07), Vector3(bx + 0.3, 0.885, lz), dark)
	for level in [0.5, 1.3]:
		_p_box("BunkFrame", Vector3(0.66, 0.1, 1.35), Vector3(1.04, level, -0.49), timber)
		_p_box("BunkMattress", Vector3(0.58, 0.12, 1.25), Vector3(1.04, level + 0.11, -0.49), cream)
		_p_box("BunkPillow", Vector3(0.38, 0.1, 0.26), Vector3(1.04, level + 0.22, -0.99), cream)
		_p_box("BunkBlanket", Vector3(0.6, 0.06, 0.6), Vector3(1.04, level + 0.2, -0.19), HarborArt.mat(HarborArt.SHED_SLATE, 0.9))
	_p_model("pirate-kit", "crate", 0.32, Vector3(-1.08, 0.16, 0.78), 0.3)
	_p_shadow(0.85, Vector3(0.0, 0.17, 0.15), 0.28)
	_p_shadow(0.5, Vector3(1.04, 0.17, -0.49), 0.24)


func _add_training_shed_props() -> void:
	var timber := HarborArt.mat(HarborArt.TIMBER, 0.88)
	var dark := HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	var slate := HarborArt.mat(HarborArt.SHED_SLATE, 0.85)
	var cream := HarborArt.mat(HarborArt.CREAM, 0.88)
	# Locker at the back left
	_p_box("LockerBody", Vector3(0.9, 1.5, 0.45), Vector3(-0.68, 0.91, -0.8), slate)
	_p_box("LockerTop", Vector3(0.96, 0.07, 0.5), Vector3(-0.68, 1.69, -0.8), dark)
	for k in range(2):
		_p_box("LockerDoor", Vector3(0.38, 1.3, 0.04), Vector3(-0.9 + float(k) * 0.44, 0.92, -0.56), HarborArt.mat(HarborArt.SHED_SLATE.lightened(0.08), 0.85))
		_p_box("LockerHandle", Vector3(0.05, 0.14, 0.04), Vector3(-0.76 + float(k) * 0.44, 0.92, -0.53), HarborArt.mat(HarborArt.STONE, 0.45))
	# Practice rod rack
	_p_box("TrainingRackPostA", Vector3(0.07, 1.4, 0.07), Vector3(1.14, 0.86, -0.5), dark)
	_p_box("TrainingRackPostB", Vector3(0.07, 1.4, 0.07), Vector3(1.14, 0.86, 0.5), dark)
	_p_box("TrainingRackBar", Vector3(0.07, 0.07, 1.05), Vector3(1.14, 1.46, 0.0), dark)
	for k in range(4):
		var rz := -0.35 + float(k) * 0.23
		_p_cyl("PracticeRod", 0.018, 1.25, Vector3(1.03, 1.0, rz), timber, 6, Vector3(0.0, 0.0, -5.0))
		_p_cyl("PracticeReel", 0.06, 0.04, Vector3(1.08, 0.62, rz), HarborArt.mat(HarborArt.IRON, 0.5), 8, Vector3(0.0, 0.0, 90.0))
	# Target on a stand
	_p_box("TargetPost", Vector3(0.08, 0.9, 0.08), Vector3(0.42, 0.61, -0.56), dark)
	_p_box("TargetFoot", Vector3(0.55, 0.07, 0.38), Vector3(0.42, 0.2, -0.52), dark)
	_p_cyl("TargetOuter", 0.32, 0.06, Vector3(0.42, 1.1, -0.5), cream, 14, Vector3(90.0, 0.0, 0.0))
	_p_cyl("TargetInner", 0.2, 0.07, Vector3(0.42, 1.1, -0.48), HarborArt.mat(HarborArt.SHED_RED, 0.8), 14, Vector3(90.0, 0.0, 0.0))
	_p_cyl("TargetBull", 0.08, 0.08, Vector3(0.42, 1.1, -0.46), cream, 12, Vector3(90.0, 0.0, 0.0))
	# Low tackle bench
	_p_box("TackleBenchTop", Vector3(0.8, 0.06, 0.35), Vector3(-0.62, 0.56, 0.58), HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.88))
	for lx in [-0.95, -0.3]:
		for lz in [0.45, 0.71]:
			_p_box("TackleBenchLeg", Vector3(0.07, 0.4, 0.07), Vector3(lx, 0.36, lz), dark)
	_p_box("TackleBox", Vector3(0.3, 0.16, 0.2), Vector3(-0.62, 0.67, 0.58), HarborArt.mat(HarborArt.SHED_OCHRE, 0.8))
	_p_model("survival-kit", "bucket", 0.45, Vector3(0.82, 0.16, 0.62), 0.5)
	_p_model("pirate-kit", "crate", 0.3, Vector3(-1.05, 0.16, -0.2), 1.1)
	_p_shadow(0.5, Vector3(-0.62, 0.17, 0.58), 0.25)


func _add_sales_counter_props() -> void:
	var timber := HarborArt.mat(HarborArt.TIMBER, 0.88)
	var dark := HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	var cream := HarborArt.mat(HarborArt.CREAM, 0.88)
	var red := HarborArt.mat(HarborArt.SHED_RED, 0.85)
	# Counter along the north side with panelled front
	_p_box("CounterTop", Vector3(2.0, 0.09, 0.48), Vector3(0.0, 0.86, -0.72), HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.86))
	for k in range(3):
		_p_box("CounterPanel", Vector3(0.6, 0.62, 0.07), Vector3(-0.66 + float(k) * 0.66, 0.49, -0.49), timber)
	_p_box("CounterKick", Vector3(2.0, 0.08, 0.1), Vector3(0.0, 0.2, -0.49), dark)
	_p_box("CounterTrim", Vector3(2.06, 0.06, 0.56), Vector3(0.0, 0.92, -0.72), cream)
	# Striped awning over the counter
	for k in range(4):
		_p_box("CounterAwning", Vector3(0.5, 0.04, 0.62), Vector3(-0.75 + float(k) * 0.5, 1.62, -0.36), red if k % 2 == 0 else cream, Vector3(22.0, 0.0, 0.0))
	# Scale on the counter
	_p_box("ScaleBody", Vector3(0.24, 0.18, 0.2), Vector3(-0.42, 0.99, -0.72), HarborArt.mat(HarborArt.STONE, 0.55))
	_p_cyl("ScalePost", 0.025, 0.24, Vector3(-0.42, 1.2, -0.72), HarborArt.mat(HarborArt.IRON, 0.5), 6)
	_p_cyl("ScalePan", 0.16, 0.04, Vector3(-0.42, 1.33, -0.72), HarborArt.mat(HarborArt.STONE, 0.5), 12)
	# Cash box and a fish crate for display
	_p_box("CashBox", Vector3(0.3, 0.14, 0.2), Vector3(0.42, 0.97, -0.7), dark)
	_p_box("CashBoxLid", Vector3(0.33, 0.04, 0.23), Vector3(0.42, 1.06, -0.7), HarborArt.mat(HarborArt.SHED_OCHRE, 0.7))
	_p_box("CashBoxHandle", Vector3(0.12, 0.04, 0.04), Vector3(0.42, 1.01, -0.58), HarborArt.mat(HarborArt.IRON, 0.5))
	_p_model("pirate-kit", "crate", 0.34, Vector3(-0.85, 0.16, 0.3), 0.25)
	_p_model("food-kit", "fish", 0.42, Vector3(-0.85, 0.5, 0.3), 1.8)
	_p_model("pirate-kit", "barrel", 0.32, Vector3(0.95, 0.16, 0.35), 0.4)
	_p_model("food-kit", "fish", 0.34, Vector3(0.55, 0.98, -0.66), 0.9)
	_p_shadow(0.6, Vector3(0.0, 0.17, -0.45), 0.22)


func _add_boat_shed_props() -> void:
	var timber := HarborArt.mat(HarborArt.TIMBER, 0.88)
	var dark := HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	var light_wood := HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.88)
	var iron := HarborArt.mat(HarborArt.IRON, 0.55)
	# Hull on trestle stands
	_p_model("watercraft-kit", "boat-row-small", 0.82, Vector3(0.0, 0.52, 0.1), PI * 0.5)
	for sx in [-0.68, 0.68]:
		_p_box("BoatStandBeam", Vector3(0.14, 0.12, 0.95), Vector3(sx, 0.44, 0.1), dark)
		for sz in [-0.32, 0.52]:
			_p_box("BoatStandLeg", Vector3(0.1, 0.34, 0.1), Vector3(sx, 0.25, sz), timber, Vector3(14.0, 0.0, 0.0))
	_p_shadow(0.95, Vector3(0.0, 0.17, 0.1), 0.32)
	# Workbench along the back wall
	_p_box("BoatBenchTop", Vector3(1.5, 0.09, 0.46), Vector3(0.25, 0.88, -1.02), light_wood)
	for bx in [-0.4, 0.9]:
		for bz in [-1.21, -0.83]:
			_p_box("BoatBenchLeg", Vector3(0.08, 0.72, 0.08), Vector3(bx, 0.52, bz), dark)
	_p_box("BenchVise", Vector3(0.18, 0.16, 0.18), Vector3(-0.2, 1.0, -0.99), iron)
	_p_box("BenchMallet", Vector3(0.08, 0.1, 0.3), Vector3(0.42, 0.97, -0.99), timber, Vector3(0.0, 18.0, 0.0))
	_p_box("BenchSaw", Vector3(0.4, 0.06, 0.14), Vector3(0.75, 0.95, -1.02), HarborArt.mat(HarborArt.STONE, 0.5), Vector3(0.0, -12.0, 0.0))
	_p_model("pirate-kit", "crate", 0.3, Vector3(0.45, 0.16, -1.05), 0.1)
	# Oars leaning on the east wall
	for k in range(2):
		var oz := 0.45 + float(k) * 0.26
		_p_cyl("OarShaft", 0.03, 1.65, Vector3(1.22, 1.05, oz), light_wood, 6, Vector3(0.0, 0.0, 8.0))
		_p_box("OarBlade", Vector3(0.05, 0.42, 0.2), Vector3(1.11, 0.35, oz), light_wood, Vector3(0.0, 0.0, 8.0))
	# Barrels, crate and rope coil near the door side
	_p_model("pirate-kit", "barrel", 0.36, Vector3(-1.12, 0.16, 0.95), 0.2)
	_p_model("pirate-kit", "crate-bottles", 0.34, Vector3(-0.78, 0.16, 0.95), 1.2)
	_p_cyl("BoatShedRope", 0.16, 0.09, Vector3(1.15, 0.21, 1.0), HarborArt.mat(HarborArt.ROPE, 0.95), 12)


func _add_aquarium_props() -> void:
	var dark := HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	var light_wood := HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.88)
	var iron := HarborArt.mat(HarborArt.IRON, 0.55)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.62, 0.86, 0.94, 0.18)
	glass.roughness = 0.12
	glass.metallic_specular = 0.5
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.emission_enabled = true
	glass.emission = HarborArt.FROST
	glass.emission_energy_multiplier = 0.15
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.28, 0.56, 0.68, 0.48)
	water.roughness = 0.2
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Plinth and tank frame
	_p_box("TankPlinth", Vector3(2.7, 0.36, 1.3), Vector3(0.0, 0.34, -0.34), dark)
	_p_box("TankRimTop", Vector3(2.66, 0.1, 1.26), Vector3(0.0, 1.96, -0.34), dark)
	for cx in [-1.3, 1.3]:
		for cz in [-0.9, 0.22]:
			_p_box("TankPost", Vector3(0.09, 1.45, 0.09), Vector3(cx, 1.21, cz), light_wood)
	# Water volume, then the glass shell around it
	_p_box("TankWater", Vector3(2.42, 0.98, 0.98), Vector3(0.0, 1.14, -0.34), water)
	_p_box("TankGlass", Vector3(2.62, 1.4, 1.16), Vector3(0.0, 1.21, -0.34), glass)
	# Rocks, plants and fish inside the tank
	_p_model("nature-kit", "rock_smallA", 0.85, Vector3(-0.62, 0.52, -0.4), 0.4)
	_p_model("nature-kit", "rock_smallC", 0.8, Vector3(0.58, 0.52, -0.28), 1.1)
	_p_model("nature-kit", "plant_bush", 0.75, Vector3(-0.98, 0.52, -0.05), 0.2)
	_p_model("nature-kit", "plant_bush", 0.68, Vector3(0.92, 0.52, -0.55), 1.4)
	_p_model("food-kit", "fish", 0.34, Vector3(-0.42, 1.0, -0.25), 0.3)
	_p_model("food-kit", "fish", 0.38, Vector3(0.36, 1.28, -0.48), 2.2)
	_p_model("food-kit", "fish", 0.3, Vector3(0.68, 0.92, -0.12), -0.7)
	_p_model("food-kit", "fish", 0.32, Vector3(-0.78, 1.34, -0.56), 1.6)
	# Viewing bench and plaque
	_p_box("ViewingBenchTop", Vector3(1.5, 0.09, 0.38), Vector3(0.0, 0.62, 0.95), light_wood)
	for bx in [-0.6, 0.6]:
		_p_box("ViewingBenchLeg", Vector3(0.09, 0.4, 0.32), Vector3(bx, 0.36, 0.95), dark)
	_p_box("AquariumPlaquePost", Vector3(0.06, 0.8, 0.06), Vector3(-1.2, 0.56, 1.05), iron)
	_p_box("AquariumPlaque", Vector3(0.4, 0.26, 0.05), Vector3(-1.2, 1.02, 1.05), HarborArt.mat(HarborArt.CREAM, 0.8), Vector3(-20.0, 0.0, 0.0))
	_p_shadow(0.55, Vector3(0.0, 0.17, 0.95), 0.26)


func _add_cannery_props() -> void:
	var timber := HarborArt.mat(HarborArt.TIMBER, 0.88)
	var dark := HarborArt.mat(HarborArt.TIMBER_DARK, 0.9)
	var iron := HarborArt.mat(HarborArt.IRON, 0.55)
	var stone := HarborArt.mat(HarborArt.STONE, 0.6)
	var cream := HarborArt.mat(HarborArt.CREAM, 0.8)
	# Conveyor belt along the middle
	_p_box("ConveyorBelt", Vector3(2.6, 0.08, 0.5), Vector3(0.0, 0.84, -0.55), HarborArt.mat(HarborArt.IRON.lightened(0.18), 0.75))
	for sz in [-0.82, -0.28]:
		_p_box("ConveyorRail", Vector3(2.62, 0.13, 0.06), Vector3(0.0, 0.78, sz), dark)
	for lx in [-1.1, 0.0, 1.1]:
		for lz in [-0.78, -0.32]:
			_p_box("ConveyorLeg", Vector3(0.08, 0.62, 0.08), Vector3(lx, 0.47, lz), dark)
	for k in range(4):
		_p_cyl("ConveyorRoller", 0.075, 0.46, Vector3(-0.9 + float(k) * 0.6, 0.9, -0.55), stone, 8, Vector3(90.0, 0.0, 0.0))
	# Cans standing on the belt
	for k in range(6):
		var cx := -0.95 + float(k) * 0.36
		var cz := -0.64 if k % 2 == 0 else -0.46
		_p_cyl("TinCan", 0.085, 0.2, Vector3(cx, 0.99, cz), cream if k % 3 != 0 else stone, 10)
		_p_cyl("TinBand", 0.088, 0.05, Vector3(cx, 0.99, cz), HarborArt.mat(HarborArt.SHED_RED, 0.75), 10)
	# Cooking pots at the back left
	for spec in [[-1.06, -0.98, 0.28], [-0.56, -0.98, 0.25]]:
		var px: float = spec[0]
		var pz: float = spec[1]
		var pr: float = spec[2]
		_p_cyl("CanneryPot", pr, 0.55, Vector3(px, 0.435, pz), iron, 12)
		_p_cyl("CanneryPotLid", pr + 0.02, 0.05, Vector3(px, 0.74, pz), stone, 12)
		_p_cyl("CannerySteamPipe", 0.05, 0.95, Vector3(px, 1.24, pz), iron, 8)
	# Overhead pipe above the belt
	_p_cyl("CanneryPipe", 0.06, 2.4, Vector3(0.0, 1.72, -0.55), iron, 8, Vector3(0.0, 0.0, 90.0))
	_p_box("PipeHanger", Vector3(0.06, 0.28, 0.06), Vector3(-0.8, 1.86, -0.55), dark)
	_p_box("PipeHanger", Vector3(0.06, 0.28, 0.06), Vector3(0.8, 1.86, -0.55), dark)
	# Crate stack and shelf on the east wall
	_p_model("pirate-kit", "crate", 0.38, Vector3(1.08, 0.16, 0.72), 0.2)
	_p_model("pirate-kit", "crate", 0.34, Vector3(1.08, 0.56, 0.72), -0.25)
	_p_model("food-kit", "fish", 0.4, Vector3(1.08, 0.96, 0.72), 0.8)
	_p_box("CanRackShelf", Vector3(0.32, 0.05, 1.3), Vector3(1.18, 1.25, 0.15), timber)
	_p_box("CanRackShelf", Vector3(0.32, 0.05, 1.3), Vector3(1.18, 1.72, 0.15), timber)
	for k in range(4):
		_p_cyl("RackCan", 0.075, 0.18, Vector3(1.18, 1.365, -0.35 + float(k) * 0.3), cream if k % 2 == 0 else stone, 8)
		_p_cyl("RackCan", 0.075, 0.18, Vector3(1.18, 1.835, -0.2 + float(k) * 0.3), stone if k % 2 == 0 else cream, 8)
	_p_shadow(0.42, Vector3(1.05, 0.17, 0.72), 0.24)

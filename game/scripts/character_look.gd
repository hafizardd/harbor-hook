class_name CharacterLook
extends RefCounted
## Builds a person from the CC0 Kenney Mini Characters (#302, #303): any head on any body,
## recoloured part by part, with code-built hats, beards, aprons and coats. A look is one
## skinned mesh on the kit's own skeleton, so every clip still works and each person
## costs one draw call. data/looks.json holds the townsfolk, crew and villagers.
##
## Use it through HarborArt.model("mini-characters", "<look id>"): an id that does not
## start with "character-" lands here. The player's own look is "me:" plus one number per
## row of the character creator.

const LOOKS_PATH := "res://data/looks.json"
const KIT := "res://assets/models/mini-characters/"
const OWNER_PREFIX := "me:"
const EYES := Color("#33333a")
const SOLES := Color("#d9d5cb")
const FALLBACK := "villager_1"
## Rows of the creator, in the order the "me:" numbers are stored.
const OWNER_ROWS: Array[String] = ["hair", "hair_color", "skin", "face", "outfit", "outfit_color", "hat"]

## Bones of the kit skeleton.
const LEGS: Array[int] = [1, 2]
const TORSO := 3
const ARMS: Array[int] = [4, 5]
const HEAD := 6

## Which part each colour swatch of a mesh paints ("column,row" of the kit's atlas).
## "legs", "torso" and "arms" in front limit a rule to those bones.
const HEAD_PARTS := {
	"female-a": {"3,2": "skin", "7,3": "hair"},
	"female-b": {"5,2": "skin", "1,2": "hair", "1,3": "band"},
	"female-c": {"1,2": "skin", "3,3": "hair", "15,2": "band"},
	"female-d": {"5,2": "skin", "1,2": "hair", "15,3": "earring"},
	"male-a": {"3,2": "skin", "7,3": "hair", "15,3": "lens", "5,3": "frame"},
	"male-b": {"5,2": "skin", "1,2": "beard", "3,2": "beard"},
	"male-c": {"5,2": "skin", "1,2": "hair", "1,1": "cap", "1,3": "badge", "7,3": "peak"},
	"male-d": {"5,2": "skin", "1,2": "hair"},
	"male-e": {"5,2": "skin", "3,2": "hair", "15,3": "lens", "5,3": "frame"},
	"worker": {"3,2": "skin", "7,3": "hair", "0,3": "cap", "1,3": "cap"},
}
const BODY_PARTS := {
	"female-a": {"arms:1,1": "tool", "1,1": "bottom", "1,2": "belt", "15,3": "sole", "2,2": "skin", "3,2": "skin", "5,1": "top", "5,2": "shoes", "5,3": "tool"},
	"female-b": {"1,3": "top", "15,3": "sole", "4,2": "skin", "5,1": "bottom", "torso:5,2": "top", "5,2": "skin", "7,3": "shoes"},
	"female-c": {"0,2": "skin", "1,1": "top", "legs:1,2": "skin", "1,2": "skin", "15,2": "belt", "15,3": "trim", "3,3": "bottom", "5,2": "sole"},
	"female-d": {"15,3": "trim", "legs:3,3": "bottom", "3,3": "top", "5,2": "skin", "7,3": "shoes"},
	"male-a": {"1,1": "bottom", "1,2": "belt", "1,3": "shoes", "15,3": "sole", "2,2": "skin", "3,2": "skin", "9,2": "top"},
	"male-b": {"1,1": "bottom", "legs:1,2": "shoes", "1,2": "belt", "15,2": "top", "4,2": "skin", "legs:5,2": "sole", "5,2": "skin"},
	"male-c": {"1,1": "top", "1,3": "badge", "3,3": "sole", "5,2": "skin", "legs:7,3": "bottom", "arms:7,3": "belt", "7,3": "belt"},
	"male-d": {"15,2": "tie", "15,3": "trim", "5,2": "skin", "legs:7,3": "bottom", "7,3": "top"},
	"male-e": {"legs:1,3": "shoes", "1,3": "apron", "legs:15,3": "bottom", "15,3": "top", "3,3": "sole", "legs:7,3": "shoes", "7,3": "gloves"},
	"worker": {"legs:1,1": "bottom", "1,1": "top", "1,2": "belt", "1,3": "shoes", "14,3": "trim", "15,3": "sole", "3,2": "skin", "5,3": "trim"},
}
## Extras that cover the top of the head.
const HATS: Array[String] = ["beanie", "souwester", "flat_cap", "captain_cap", "straw_hat", "headscarf"]
## Colours a look does not name.
const DEFAULTS := {
	"skin": "#e9b08a", "hair": "#5b3a29", "top": "#3d6b82", "bottom": "#4a4f63", "belt": "#5a4030",
	"shoes": "#4b372b", "trim": "#eee4d0", "tie": "#a33b34", "badge": "#e0b04a", "lens": "#e8f0f0",
	"frame": "#4a4038", "earring": "#e8dcc0", "gloves": "#6b4a33",
}

static var _data: Dictionary = {}
static var _meshes: Dictionary = {}
static var _parts: Dictionary = {}
static var _material: StandardMaterial3D = null
static var _portraits: Dictionary = {}

var _p := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _b := PackedInt32Array()
var _w := PackedFloat32Array()
var _bone := HEAD
var _hat := false
## Hats sit a little wider over a fringe.
var _wide := 1.0
var _look: Dictionary = {}


static func clear_caches() -> void:
	_data.clear()
	_meshes.clear()
	_parts.clear()
	_portraits.clear()
	_material = null


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOOKS_PATH))
		if parsed is Dictionary:
			_data = parsed as Dictionary
	return _data


static func has_look(id: String) -> bool:
	return id.begins_with(OWNER_PREFIX) or (data().get("looks", {}) as Dictionary).has(id)


## Head, body, colours and extras of one look.
static func get_look(id: String) -> Dictionary:
	if id.begins_with(OWNER_PREFIX):
		return _owner_look(id)
	var looks: Dictionary = data().get("looks", {})
	return looks.get(id, looks.get(FALLBACK, {}))


## Ids of the crew looks that suit a first name on the hiring board.
static func crew_pool(kind: String) -> Array:
	return (data().get("crew_pools", {}) as Dictionary).get(kind, [])


static func build(id: String) -> Node3D:
	var look := get_look(id)
	var scene := _scene(str(look.get("body", "male-a")))
	if scene == null:
		return Node3D.new()
	var inst := scene.instantiate() as Node3D
	var body := inst.find_child("body-mesh", true, false) as MeshInstance3D
	var head := inst.find_child("head-mesh", true, false) as MeshInstance3D
	if body == null or head == null:
		return inst
	head.get_parent().remove_child(head)
	head.free()
	if not _meshes.has(id):
		var maker := CharacterLook.new()
		_meshes[id] = maker._make_mesh(look)
	body.mesh = _meshes[id]
	return inst


# --- The player's own look ---

static func owner_options(row: String) -> Array:
	return (data().get("owner", {}) as Dictionary).get(row, [])


static func owner_id(choice: Array[int]) -> String:
	var parts: PackedStringArray = []
	for v in choice:
		parts.append(str(v))
	return OWNER_PREFIX + ",".join(parts)


## The numbers in an owner look, clamped to what the creator offers.
static func owner_choice(id: String) -> Array[int]:
	var raw := id.trim_prefix(OWNER_PREFIX).split(",") if id.begins_with(OWNER_PREFIX) else PackedStringArray()
	var out: Array[int] = []
	for i in OWNER_ROWS.size():
		var count := owner_options(OWNER_ROWS[i]).size()
		out.append(clampi(int(raw[i]) if i < raw.size() else 0, 0, maxi(0, count - 1)))
	return out


static func random_owner(rng: RandomNumberGenerator) -> String:
	var choice: Array[int] = []
	for row in OWNER_ROWS:
		choice.append(rng.randi() % maxi(1, owner_options(row).size()))
	return owner_id(choice)


static func _owner_look(id: String) -> Dictionary:
	var choice := owner_choice(id)
	var pick := {}
	for i in OWNER_ROWS.size():
		var options := owner_options(OWNER_ROWS[i])
		pick[OWNER_ROWS[i]] = options[choice[i]] if not options.is_empty() else {}
	var hair: Dictionary = pick["hair"]
	var outfit: Dictionary = pick["outfit"]
	var shade: Dictionary = pick["outfit_color"]
	var look := {"head": hair.get("head", "male-a"), "body": outfit.get("body", "male-a")}
	look["skin"] = (pick["skin"] as Dictionary).get("color", DEFAULTS["skin"])
	look["hair"] = (pick["hair_color"] as Dictionary).get("color", DEFAULTS["hair"])
	look["top"] = shade.get("color", DEFAULTS["top"])
	look["accent"] = shade.get("accent", "#e0b04a")
	for key: String in ["bottom", "shoes", "trim", "belt", "apron", "gloves", "badge"]:
		if outfit.has(key):
			look[key] = outfit[key]
	var hide: Array = []
	var extras: Array = []
	for part: String in ["hair", "outfit", "face", "hat"]:
		hide.append_array((pick[part] as Dictionary).get("hide", []))
		extras.append_array((pick[part] as Dictionary).get("extras", []))
	look["hide"] = hide
	look["extras"] = extras
	return look


# --- Portraits ---

## A face for cards and dialogue. Townsfolk and crew have a picture in assets/crew. The
## player's face is drawn once by a small viewport and fills in a frame or two later.
static func portrait_path(id: String) -> String:
	return "res://assets/crew/%s.png" % id


static func portrait(id: String) -> Texture2D:
	var path := portrait_path(id)
	if not id.begins_with(OWNER_PREFIX):
		return load(path) as Texture2D if ResourceLoader.exists(path) else null
	if _portraits.has(id):
		return _portraits[id]
	var tex := ImageTexture.create_from_image(Image.create_empty(LookStudio.SIZE, LookStudio.SIZE, false, Image.FORMAT_RGBA8))
	_portraits[id] = tex
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and DisplayServer.get_name() != "headless":
		var studio := LookStudio.new()
		studio.setup(id, tex)
		tree.root.add_child.call_deferred(studio)
	return tex


# --- Mesh ---

static func _scene(part: String) -> PackedScene:
	var path := "%scharacter-%s.glb" % [KIT, part]
	return load(path) as PackedScene if ResourceLoader.exists(path) else null


## Vertices of one kit mesh with its swatch and light-to-dark shade, read once per file.
static func _part(part: String, mesh_name: String) -> Dictionary:
	var key := part + "/" + mesh_name
	if _parts.has(key):
		return _parts[key]
	var out := {}
	var scene := _scene(part)
	if scene == null:
		return out
	var inst := scene.instantiate()
	var mi := inst.find_child(mesh_name, true, false) as MeshInstance3D
	var arrays := mi.mesh.surface_get_arrays(0)
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var step := bones.size() / points.size()
	var swatches: PackedStringArray = []
	var shades := PackedFloat32Array()
	var lead := PackedInt32Array()
	for i in points.size():
		var row := int(uvs[i].y * 4.0)
		swatches.append("%d,%d" % [int(uvs[i].x * 16.0), row])
		# Odd columns fade from light to dark down the swatch: keep that as a soft shade.
		var fade := uvs[i].y * 4.0 - row
		shades.append(lerpf(1.08, 0.84, fade) if int(uvs[i].x * 16.0) % 2 == 1 else 1.0)
		lead.append(bones[i * step])
	out = {"p": points, "n": arrays[Mesh.ARRAY_NORMAL], "i": arrays[Mesh.ARRAY_INDEX], "s": swatches, "f": shades, "b": lead}
	inst.free()
	_parts[key] = out
	return out


func _make_mesh(look: Dictionary) -> ArrayMesh:
	_look = look
	_hat = HATS.any(func(h: String) -> bool: return h in look.get("extras", []))
	_add_part(str(look.get("body", "male-a")), "body-mesh", BODY_PARTS)
	_add_part(str(look.get("head", "male-a")), "head-mesh", HEAD_PARTS)
	for extra: Variant in look.get("extras", []):
		_bone = HEAD
		_wide = 1.12 if str(extra) in HATS and str(look.get("head", "")).begins_with("female") else 1.0
		_add_extra(str(extra))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _p
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_BONES] = _b
	arrays[Mesh.ARRAY_WEIGHTS] = _w
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if _material == null:
		_material = HarborArt.batch_material()
		_material.vertex_color_is_srgb = true
	mesh.surface_set_material(0, _material)
	return mesh


func _color(role: String) -> Color:
	match role:
		"eyes":
			return EYES
		"sole":
			return Color(str(_look.get("sole", SOLES.to_html())))
		"beard":
			return Color(str(_look.get("beard", _look.get("hair", DEFAULTS["hair"]))))
		"band", "cap", "peak", "scarf", "apron", "accent":
			return Color(str(_look.get(role, _look.get("accent", _look.get("top", DEFAULTS["top"])))))
	return Color(str(_look.get(role, DEFAULTS.get(role, "#888888"))))


func _add_part(part: String, mesh_name: String, table: Dictionary) -> void:
	var src := _part(part, mesh_name)
	if src.is_empty():
		return
	var rules: Dictionary = table.get(part, {})
	var hide: Array = _look.get("hide", [])
	var points: PackedVector3Array = src["p"]
	var normals: PackedVector3Array = src["n"]
	var index: PackedInt32Array = src["i"]
	var swatches: PackedStringArray = src["s"]
	var shades: PackedFloat32Array = src["f"]
	var bones: PackedInt32Array = src["b"]
	for t in range(0, index.size(), 3):
		var i := index[t]
		var role := _role(rules, swatches[i], bones[i])
		if mesh_name == "head-mesh" and swatches[i] == "7,3" and _is_face(points[i], points[index[t + 1]], points[index[t + 2]]):
			role = "eyes"
		if role == "tool" or role in hide:
			continue
		if _hat and role in ["hair", "band"] and _under_hat((points[i] + points[index[t + 1]] + points[index[t + 2]]) / 3.0):
			continue
		var base := _color(role)
		for k in 3:
			var v := index[t + k]
			_p.append(points[v])
			_n.append(normals[v])
			_c.append(Color(base.r * shades[v], base.g * shades[v], base.b * shades[v]).clamp() if role != "eyes" else base)
			_b.append_array([bones[v], 0, 0, 0])
			_w.append_array([1.0, 0.0, 0.0, 0.0])


func _role(rules: Dictionary, swatch: String, bone: int) -> String:
	var limb := "legs:" if bone in LEGS else ("arms:" if bone in ARMS else "torso:")
	return str(rules.get(limb + swatch, rules.get(swatch, "accent")))


## Hair that would poke through a hat: the crown, side buns and a high bun.
func _under_hat(p: Vector3) -> bool:
	return p.y > 0.655 or (p.y > 0.54 and absf(p.x) > 0.19) or (p.y > 0.58 and p.z < -0.19)


## Eyes and mouth lie flat on the front of the head, hair of the same colour does not.
func _is_face(a: Vector3, b: Vector3, c: Vector3) -> bool:
	for v: Vector3 in [a, b, c]:
		if absf(v.z - 0.163) > 0.006 or absf(v.x) > 0.13 or v.y < 0.395 or v.y > 0.525:
			return false
	return true


# --- Code-built extras, in the kit's own chunky, chamfered style ---

func _add_extra(extra: String) -> void:
	match extra:
		"beanie":
			var cap := _color("cap")
			_loft([_ring(0.196, 0.196, 0.55), _ring(0.205, 0.205, 0.565), _ring(0.205, 0.205, 0.625), _ring(0.196, 0.196, 0.635)], cap.darkened(0.14))
			_loft([_ring(0.19, 0.19, 0.62), _ring(0.185, 0.185, 0.70), _ring(0.14, 0.14, 0.775), _ring(0.06, 0.06, 0.805)], cap)
		"pompom":
			_loft([_ring(0.03, 0.03, 0.795), _ring(0.05, 0.05, 0.82), _ring(0.05, 0.05, 0.85), _ring(0.03, 0.03, 0.875)], _color("trim"))
		"souwester":
			var cap := _color("cap")
			_loft([_ring(0.255, 0.27, 0.545, -0.03), _ring(0.26, 0.275, 0.56, -0.03), _ring(0.195, 0.20, 0.625), _ring(0.185, 0.185, 0.70), _ring(0.13, 0.13, 0.775), _ring(0.05, 0.05, 0.80)], cap)
			_loft([_ring(0.20, 0.205, 0.612), _ring(0.20, 0.205, 0.64)], cap.darkened(0.2))
		"flat_cap":
			var cap := _color("cap")
			_loft([_ring(0.185, 0.185, 0.60), _ring(0.205, 0.215, 0.64, 0.01), _ring(0.20, 0.21, 0.69, 0.01), _ring(0.12, 0.12, 0.725, -0.02)], cap)
			_box(Vector3(0, 0.612, 0.225), Vector3(0.27, 0.022, 0.11), cap.darkened(0.2), Vector3(0.22, 0, 0))
		"captain_cap":
			_loft([_ring(0.186, 0.186, 0.595), _ring(0.188, 0.188, 0.655)], _color("peak"))
			_loft([_ring(0.19, 0.19, 0.65), _ring(0.235, 0.235, 0.71), _ring(0.225, 0.225, 0.745), _ring(0.14, 0.14, 0.765)], _color("cap"))
			_box(Vector3(0, 0.605, 0.225), Vector3(0.28, 0.02, 0.10), _color("peak").darkened(0.2), Vector3(0.28, 0, 0))
			_box(Vector3(0, 0.675, 0.215), Vector3(0.055, 0.06, 0.02), _color("badge"), Vector3(-0.45, 0, 0.785))
		"straw_hat":
			var straw := Color(str(_look.get("cap", "#dcb667")))
			_loft([_ring(0.32, 0.32, 0.585, 0.0, 0.12), _ring(0.32, 0.32, 0.603, 0.0, 0.12), _ring(0.20, 0.20, 0.635)], straw)
			_loft([_ring(0.19, 0.19, 0.61), _ring(0.19, 0.19, 0.66)], _color("band"))
			_loft([_ring(0.183, 0.183, 0.655), _ring(0.17, 0.17, 0.735), _ring(0.11, 0.11, 0.765)], straw.lightened(0.06))
		"headscarf":
			var cloth := _color("scarf")
			_loft([_ring(0.18, 0.10, 0.39, -0.105), _ring(0.196, 0.115, 0.55, -0.095), _ring(0.194, 0.185, 0.625, -0.02), _ring(0.185, 0.185, 0.67, -0.01), _ring(0.13, 0.13, 0.735)], cloth)
			_box(Vector3(0, 0.45, -0.235), Vector3(0.13, 0.07, 0.06), cloth.darkened(0.12), Vector3(0.3, 0, 0))
			_box(Vector3(0, 0.375, -0.225), Vector3(0.10, 0.12, 0.025), cloth.darkened(0.06), Vector3(0.15, 0, 0))
		"headband":
			_loft([_ring(0.182, 0.182, 0.575), _ring(0.186, 0.186, 0.585), _ring(0.186, 0.186, 0.625), _ring(0.182, 0.182, 0.635)], _color("band"))
		"beard":
			_loft([_ring(0.10, 0.045, 0.285, 0.15, 0.03), _ring(0.15, 0.06, 0.335, 0.145, 0.03), _ring(0.168, 0.06, 0.40, 0.128, 0.03)], _color("beard"))
			_mustache()
		"long_beard":
			_loft([_ring(0.03, 0.025, 0.155, 0.185, 0.01), _ring(0.09, 0.045, 0.235, 0.17, 0.03), _ring(0.15, 0.062, 0.335, 0.148, 0.03), _ring(0.17, 0.062, 0.405, 0.128, 0.03)], _color("beard"))
			_mustache()
		"mustache":
			_mustache()
		"goatee":
			_loft([_ring(0.03, 0.02, 0.305, 0.16, 0.01), _ring(0.05, 0.022, 0.365, 0.155, 0.01)], _color("beard"))
		"brows":
			for side: float in [-1.0, 1.0]:
				_box(Vector3(0.082 * side, 0.545, 0.168), Vector3(0.075, 0.022, 0.02), _color("beard"), Vector3(0, 0, -0.14 * side))
		"glasses":
			_glasses()
		"blush":
			for side: float in [-1.0, 1.0]:
				_box(Vector3(0.125 * side, 0.425, 0.1625), Vector3(0.045, 0.026, 0.004), _color("skin").lerp(Color("#d8543f"), 0.42))
		"freckles":
			for spot: Vector2 in [Vector2(0.10, 0.44), Vector2(0.13, 0.43), Vector2(0.115, 0.415)]:
				for side: float in [-1.0, 1.0]:
					_box(Vector3(spot.x * side, spot.y, 0.1625), Vector3(0.011, 0.011, 0.004), _color("skin").lerp(Color("#8a3f22"), 0.55))
		"pipe":
			_box(Vector3(0.075, 0.405, 0.205), Vector3(0.016, 0.016, 0.09), Color("#3b2a20"))
			_box(Vector3(0.075, 0.425, 0.25), Vector3(0.04, 0.055, 0.04), Color("#6b4128"))
		"pencil":
			_box(Vector3(0.205, 0.565, 0.03), Vector3(0.018, 0.018, 0.17), Color("#e0a938"), Vector3(-0.35, 0, 0))
		"flower":
			for a in 5:
				var turn := TAU * a / 5.0
				_box(Vector3(0.155 + 0.028 * cos(turn), 0.615 + 0.028 * sin(turn), 0.165), Vector3(0.034, 0.034, 0.016), _color("band"), Vector3(0, 0, turn))
			_box(Vector3(0.155, 0.615, 0.175), Vector3(0.026, 0.026, 0.016), Color("#f0c24b"))
		"scarf":
			_bone = TORSO
			var cloth := _color("scarf")
			_loft([_ring(0.135, 0.125, 0.30, 0.0, 0.05), _ring(0.158, 0.145, 0.32, 0.0, 0.05), _ring(0.158, 0.145, 0.355, 0.0, 0.05), _ring(0.12, 0.11, 0.37, 0.0, 0.05)], cloth)
			_box(Vector3(0.06, 0.245, 0.125), Vector3(0.06, 0.14, 0.025), cloth.darkened(0.08), Vector3(-0.08, 0, 0.05))
			_box(Vector3(0.06, 0.18, 0.131), Vector3(0.06, 0.02, 0.026), _color("trim"), Vector3(-0.08, 0, 0.05))
		"neckerchief":
			_bone = TORSO
			var cloth := _color("scarf")
			_loft([_ring(0.12, 0.112, 0.315, 0.0, 0.05), _ring(0.135, 0.125, 0.33, 0.0, 0.05), _ring(0.11, 0.10, 0.355, 0.0, 0.05)], cloth)
			_box(Vector3(0, 0.305, 0.112), Vector3(0.05, 0.05, 0.03), cloth.darkened(0.1), Vector3(0, 0, 0.785))
		"apron":
			_bone = TORSO
			var cloth := _color("apron")
			_loft([_ring(0.105, 0.012, 0.055, 0.145, 0.005), _ring(0.115, 0.012, 0.20, 0.122, 0.005), _ring(0.095, 0.012, 0.215, 0.11, 0.005), _ring(0.075, 0.012, 0.305, 0.095, 0.005)], cloth)
			_loft([_ring(0.158, 0.148, 0.19, -0.02, 0.04), _ring(0.158, 0.148, 0.212, -0.02, 0.04)], cloth.darkened(0.12))
			_box(Vector3(0.0, 0.135, 0.146), Vector3(0.12, 0.05, 0.012), cloth.darkened(0.1), Vector3(-0.14, 0, 0))
		"coat":
			_bone = TORSO
			var cloth := _color("top")
			_loft([_ring(0.195, 0.175, 0.075, -0.015, 0.05), _ring(0.195, 0.175, 0.09, -0.015, 0.05), _ring(0.162, 0.148, 0.215, -0.015, 0.05)], cloth.darkened(0.06))
			_box(Vector3(0, 0.15, 0.151), Vector3(0.02, 0.13, 0.012), cloth.darkened(0.3), Vector3(-0.19, 0, 0))
			for y: float in [0.12, 0.17]:
				_box(Vector3(0.035, y, 0.158 - (y - 0.12) * 0.2), Vector3(0.022, 0.022, 0.012), _color("trim"), Vector3(-0.19, 0, 0))
		"skirt":
			_bone = TORSO
			var cloth := _color("bottom")
			_loft([_ring(0.20, 0.18, 0.045, -0.01, 0.06), _ring(0.20, 0.18, 0.06, -0.01, 0.06), _ring(0.152, 0.138, 0.205, -0.015, 0.05)], cloth)
			_loft([_ring(0.197, 0.177, 0.075, -0.01, 0.06), _ring(0.193, 0.173, 0.09, -0.01, 0.06)], cloth.lightened(0.18))
		"shawl":
			_bone = TORSO
			var cloth := _color("scarf")
			_loft([_ring(0.215, 0.165, 0.245, -0.02, 0.06), _ring(0.215, 0.165, 0.262, -0.02, 0.06), _ring(0.15, 0.13, 0.345, 0.0, 0.05), _ring(0.12, 0.11, 0.36, 0.0, 0.05)], cloth)
			_box(Vector3(0, 0.285, 0.142), Vector3(0.036, 0.036, 0.02), _color("badge"), Vector3(-0.4, 0, 0.785))
		"chain":
			_bone = TORSO
			for k in 7:
				var at := (k - 3) / 3.0
				_box(Vector3(at * 0.105, 0.225 + 0.10 * absf(at), 0.128 - 0.022 * absf(at)), Vector3(0.032, 0.024, 0.014), _color("badge"), Vector3(0, 0, 0.9 * at))
			_box(Vector3(0, 0.195, 0.132), Vector3(0.05, 0.05, 0.016), _color("badge").lightened(0.1), Vector3(0, 0, 0.785))
		"stripes":
			_bone = TORSO
			for y: float in [0.232, 0.272]:
				_loft([_ring(0.152, 0.122, y, -0.012, 0.04), _ring(0.150, 0.120, y + 0.018, -0.012, 0.04)], _color("trim"))
		"life_vest":
			_bone = TORSO
			var foam := _color("accent")
			_loft([_ring(0.166, 0.138, 0.195, -0.012, 0.04), _ring(0.176, 0.148, 0.21, -0.012, 0.04), _ring(0.172, 0.144, 0.30, -0.012, 0.04), _ring(0.13, 0.11, 0.335, -0.012, 0.04)], foam)
			_loft([_ring(0.179, 0.151, 0.235, -0.012, 0.04), _ring(0.178, 0.150, 0.255, -0.012, 0.04)], _color("trim"))
			_box(Vector3(0, 0.245, 0.142), Vector3(0.03, 0.03, 0.014), Color("#3a3a40"))
		_:
			push_warning("CharacterLook: unknown extra '%s'" % extra)


func _mustache() -> void:
	for side: float in [-1.0, 1.0]:
		_box(Vector3(0.04 * side, 0.432, 0.178), Vector3(0.085, 0.03, 0.03), _color("beard").darkened(0.06), Vector3(0, 0, -0.32 * side))


func _glasses() -> void:
	var rim := _color("frame")
	for side: float in [-1.0, 1.0]:
		var mid := 0.082 * side
		for edge: float in [-1.0, 1.0]:
			_box(Vector3(mid, 0.487 + 0.042 * edge, 0.176), Vector3(0.10, 0.013, 0.014), rim)
			_box(Vector3(mid + 0.047 * edge, 0.487, 0.176), Vector3(0.013, 0.084, 0.014), rim)
		_box(Vector3(0.176 * side, 0.495, 0.09), Vector3(0.012, 0.014, 0.18), rim)
	_box(Vector3(0, 0.495, 0.176), Vector3(0.07, 0.013, 0.014), rim)


## Eight corners of a box with cut-off corners, the shape of the kit's heads and helmets.
func _ring(half_x: float, half_z: float, y: float, shift_z: float = 0.0, cut: float = 0.07) -> PackedVector3Array:
	half_x *= _wide
	half_z *= _wide
	var c := minf(cut, minf(half_x, half_z) * 0.6)
	var out := PackedVector3Array()
	for corner: Vector2 in [
		Vector2(half_x, half_z - c), Vector2(half_x - c, half_z), Vector2(c - half_x, half_z), Vector2(-half_x, half_z - c),
		Vector2(-half_x, c - half_z), Vector2(c - half_x, -half_z), Vector2(half_x - c, -half_z), Vector2(half_x, c - half_z),
	]:
		out.append(Vector3(corner.x, y, corner.y + shift_z))
	return out


## Skin over a stack of rings, closed at both ends.
func _loft(rings: Array, color: Color) -> void:
	var first: PackedVector3Array = rings[0]
	var last: PackedVector3Array = rings[rings.size() - 1]
	for k in rings.size() - 1:
		var lo: PackedVector3Array = rings[k]
		var hi: PackedVector3Array = rings[k + 1]
		var mid := Vector3.ZERO
		for v in lo:
			mid += v / 16.0
		for v in hi:
			mid += v / 16.0
		for i in 8:
			var j := (i + 1) % 8
			_quad(lo[i], lo[j], hi[j], hi[i], mid, color)
	for i in range(1, 7):
		_tri(first[0], first[i], first[i + 1], Vector3.DOWN, color.darkened(0.1))
		_tri(last[0], last[i], last[i + 1], Vector3.UP, color)


func _box(at: Vector3, size: Vector3, color: Color, turn: Vector3 = Vector3.ZERO) -> void:
	var basis := Basis.from_euler(turn)
	var h := size * 0.5
	for axis in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = 1.0
			var corners: Array[Vector3] = []
			for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				corners.append(at + basis * ((n + u * q.x + v * q.y) * h))
			_quad(corners[0], corners[1], corners[2], corners[3], at, color)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, inside: Vector3, color: Color) -> void:
	var out := (a + b + c + d) * 0.25 - inside
	_tri(a, b, c, out, color)
	_tri(a, c, d, out, color)


func _tri(a: Vector3, b: Vector3, c: Vector3, out: Vector3, color: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	var flip := n.dot(out) < 0.0
	if flip:
		n = -n
	# Godot shows the side whose corners run clockwise.
	for v: Vector3 in ([a, b, c] if flip else [a, c, b]):
		_p.append(v)
		_n.append(n)
		_c.append(color)
		_b.append_array([_bone, 0, 0, 0])
		_w.append_array([1.0, 0.0, 0.0, 0.0])

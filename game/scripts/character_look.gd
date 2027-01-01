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
static var _bare: Dictionary = {} # look id -> CharacterLook with everything but the face
static var _faces: Dictionary = {}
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
var _faceless := false


static func clear_caches() -> void:
	_data.clear()
	_meshes.clear()
	_parts.clear()
	_bare.clear()
	_faces.clear()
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
	body.set_meta("look_id", id)
	body.set_meta("person", weakref(inst))
	return inst


## The same person with a feeling on the face (CharacterActing): eyes shut or not, and
## a mouth that is closed (0), half open (1) or open (2).
static func face_mesh(id: String, mood: String, shut: bool, mouth: int) -> Mesh:
	var key := "%s|%s|%d|%d" % [id, mood, int(shut), mouth]
	if not _faces.has(key):
		if not _bare.has(id):
			var bare := CharacterLook.new()
			bare._faceless = true
			bare._make_mesh(get_look(id))
			_bare[id] = bare
		var maker := (_bare[id] as CharacterLook)._copy()
		maker._draw_face(mood, shut, mouth)
		_faces[key] = maker._commit()
	return _faces[key]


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
		if _faceless and str(extra) == "brows":
			continue # the face brings its own
		_add_extra(str(extra))
	return null if _faceless else _commit()


func _commit() -> ArrayMesh:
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
		if role == "tool" or role in hide or (_faceless and role == "eyes"):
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


# --- Faces ---

## Per feeling: brow height and tilt (+ lifts the inner end), eye width and height, what
## cuts the eye ("arc" for eyes closed in joy, a number for a sloping lid), and the
## mouth's width, curve (+ smiles), opening and lean to one side.
const FACES := {
	"calm": {"brow": [0.0, 0.0], "eye": [1.0, 1.0], "mouth": [0.045, 0.010, 0.0, 0.0]},
	"happy": {"brow": [0.010, 0.05], "eye": [1.05, 1.05], "mouth": [0.058, 0.022, 0.35, 0.0], "blush": true},
	"laugh": {"brow": [0.014, 0.10], "eye": [1.0, 1.0], "lid": "arc", "mouth": [0.062, 0.022, 1.0, 0.0], "blush": true},
	"sad": {"brow": [0.004, 0.42], "eye": [1.0, 0.92], "lid": 0.45, "mouth": [0.040, -0.018, 0.0, 0.0]},
	"worried": {"brow": [0.010, 0.34], "eye": [1.08, 1.10], "mouth": [0.034, -0.010, 0.25, 0.0]},
	"angry": {"brow": [-0.012, -0.42], "eye": [1.05, 0.95], "lid": -0.5, "mouth": [0.046, -0.016, 0.15, 0.0]},
	"surprised": {"brow": [0.026, 0.08], "eye": [1.22, 1.30], "mouth": [0.022, 0.0, 1.1, 0.0]},
	"thinking": {"brow": [0.006, 0.0], "eye": [1.0, 0.85], "lid": 0.0, "mouth": [0.026, 0.002, 0.0, 0.016], "odd": 0.022},
	"smug": {"brow": [0.0, -0.10], "eye": [1.05, 0.72], "lid": -0.12, "mouth": [0.044, 0.012, 0.0, 0.014], "odd": 0.020},
	"tender": {"brow": [0.006, 0.22], "eye": [1.05, 1.0], "lid": "arc", "mouth": [0.046, 0.018, 0.0, 0.0], "blush": true},
	"determined": {"brow": [-0.008, -0.24], "eye": [1.05, 1.0], "lid": -0.22, "mouth": [0.046, 0.004, 0.0, 0.0]},
}
const FACE_Z := 0.1612
const EYE_AT := Vector2(0.072, 0.487)
const EYE_SIZE := Vector2(0.028, 0.0255)
const MOUTH_Y := 0.415
const MOUTH_INSIDE := Color("#5a2029")
const TONGUE := Color("#d9736b")


func _copy() -> CharacterLook:
	var c := CharacterLook.new()
	c._look = _look
	c._p = _p.duplicate()
	c._n = _n.duplicate()
	c._c = _c.duplicate()
	c._b = _b.duplicate()
	c._w = _w.duplicate()
	return c


func _draw_face(mood: String, shut: bool, mouth: int) -> void:
	_bone = HEAD
	var f: Dictionary = FACES.get(mood, FACES["calm"])
	var extras: Array = _look.get("extras", [])
	var lid: Variant = f.get("lid", null)
	var size := Vector2(EYE_SIZE.x * float(f["eye"][0]), EYE_SIZE.y * float(f["eye"][1]))
	for side: float in [-1.0, 1.0]:
		var at := Vector2(EYE_AT.x * side, EYE_AT.y)
		if shut or lid is String:
			# A closed eye is a line: it smiles in joy and hangs when it only blinks.
			var bow := 0.016 if lid is String else -0.006
			_band(at - Vector2(0.0, 0.006), EYE_SIZE.x * 1.08, bow, 0.011, EYES)
		else:
			_eye(at, size, 9.0 if lid == null else size.y * 0.42, 0.0 if lid == null else float(lid) * side)
		var lift := float(f["brow"][0]) + (float(f.get("odd", 0.0)) if side > 0.0 else 0.0)
		var hair := _color("beard")
		_brow(Vector2(0.074 * side, 0.533 + lift), float(f["brow"][1]) * -side, 0.019 if "brows" in extras else 0.014, hair.darkened(0.22 if hair.get_luminance() > 0.25 else 0.0))
		if bool(f.get("blush", false)) and not "blush" in extras:
			_patch(Vector2(0.122 * side, 0.437), Vector2(0.021, 0.012), _color("skin").lerp(Color("#d8543f"), 0.34), FACE_Z - 0.0006)
	var m: Array = f["mouth"]
	var open := float(m[2])
	if mouth > 0:
		open = maxf(open * (0.6 if mouth == 1 else 1.0), 0.42 if mouth == 1 else 0.85)
	elif mood != "surprised" and mood != "laugh":
		open = open * 0.6
	_mouth(Vector2(float(m[3]), MOUTH_Y), float(m[0]) * (1.0 if mouth == 0 else 0.92), float(m[1]), open)


func _point(at: Vector2, z: float, color: Color) -> void:
	_p.append(Vector3(at.x, at.y, z))
	_n.append(Vector3.BACK)
	_c.append(color)
	_b.append_array([_bone, 0, 0, 0])
	_w.append_array([1.0, 0.0, 0.0, 0.0])


## Points go clockwise as seen from the front.
func _flat(a: Vector2, b: Vector2, c: Vector2, z: float, color: Color) -> void:
	if (b - a).cross(c - a) > 0.0:
		var swap := b
		b = c
		c = swap
	_point(a, z, color)
	_point(b, z, color)
	_point(c, z, color)


func _fan(points: PackedVector2Array, z: float, color: Color) -> void:
	for i in range(1, points.size() - 1):
		_flat(points[0], points[i], points[i + 1], z, color)


## An eye, cut off above by a lid `top` over its middle that slopes.
func _eye(at: Vector2, size: Vector2, top: float, slope: float) -> void:
	var points := PackedVector2Array()
	for i in 10:
		var a := TAU * (float(i) + 0.5) / 10.0
		var p := Vector2(cos(a) * size.x, sin(a) * size.y)
		p.y = minf(p.y, top - slope * p.x)
		points.append(at + p)
	_fan(points, FACE_Z, EYES)
	_patch(at + Vector2(0.009, minf(0.010, top - 0.008)), Vector2(0.0062, 0.0062), Color("#f4f1ea"), FACE_Z + 0.0006)


func _patch(at: Vector2, half: Vector2, color: Color, z: float) -> void:
	var points := PackedVector2Array()
	for i in 8:
		var a := TAU * (float(i) + 0.5) / 8.0
		points.append(at + Vector2(cos(a) * half.x, sin(a) * half.y))
	_fan(points, z, color)


func _brow(at: Vector2, tilt: float, thick: float, color: Color) -> void:
	var out := Vector2(cos(tilt), sin(tilt)) * 0.033
	var up := Vector2(-sin(tilt), cos(tilt)) * thick * 0.5
	_fan(PackedVector2Array([at - out - up * 0.7, at - out + up * 0.7, at + up * 1.3, at + out + up * 0.7, at + out - up * 0.7, at - up * 0.6]), FACE_Z + 0.0012, color)


## A bent line: `bow` > 0 arches up in the middle.
func _band(at: Vector2, half: float, bow: float, thick: float, color: Color, z: float = FACE_Z) -> void:
	const STEPS := 6
	var top := PackedVector2Array()
	var low := PackedVector2Array()
	for i in STEPS + 1:
		var u := float(i) / STEPS * 2.0 - 1.0
		var mid := at + Vector2(u * half, bow * (1.0 - u * u))
		var h := thick * (0.35 + 0.65 * sqrt(maxf(0.0, 1.0 - u * u * u * u)))
		top.append(mid + Vector2(0.0, h * 0.5))
		low.append(mid - Vector2(0.0, h * 0.5))
	for i in STEPS:
		_flat(top[i], top[i + 1], low[i], z, color)
		_flat(top[i + 1], low[i + 1], low[i], z, color)


func _mouth(at: Vector2, half: float, curve: float, open: float) -> void:
	if open <= 0.05:
		_band(at + Vector2(0.0, curve * 0.5), half, -curve, 0.012, EYES)
		return
	# The upper lip keeps the curve, the lower one drops.
	const STEPS := 8
	var top := PackedVector2Array()
	var low := PackedVector2Array()
	var drop := 0.014 + 0.034 * open
	for i in STEPS + 1:
		var u := float(i) / STEPS * 2.0 - 1.0
		var y := curve * 0.5 - curve * (1.0 - u * u) + 0.006
		top.append(at + Vector2(u * half, y + 0.006 * (1.0 - u * u)))
		low.append(at + Vector2(u * half, y - drop * sqrt(maxf(0.0, 1.0 - u * u))))
	for i in STEPS:
		_flat(top[i], top[i + 1], low[i], FACE_Z, MOUTH_INSIDE)
		_flat(top[i + 1], low[i + 1], low[i], FACE_Z, MOUTH_INSIDE)
	if open > 0.5:
		var floor_y := (at.y + curve * 0.5 - curve + 0.006) - drop
		_patch(Vector2(at.x, floor_y + drop * 0.24), Vector2(half * 0.52, drop * 0.2), TONGUE, FACE_Z + 0.0006)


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

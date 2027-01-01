class_name RoomDecor
extends RefCounted
## What stands in a harbor building at each level, and how each level differs.
## The office grows with the harbor tier, the Cold Store and the Aquarium with
## their own upgrades; other buildings have one look.
##
## Parts go into one batch per wall plus one for the floor. CutawayRoom folds
## each wall's batch into that wall, so a shelf hides together with the wall it
## leans on when the camera turns. Positions are room coordinates; y 0.16 is the
## floor.

const BRASS := Color(0.87, 0.68, 0.30)
const ICE := Color(0.80, 0.93, 1.0)
const STEEL := Color(0.72, 0.79, 0.83)
const FROST_BLUE := Color(0.36, 0.62, 0.78)
const GREEN := Color(0.24, 0.46, 0.38)
const PAPER := Color(0.86, 0.80, 0.62)
const SEA := Color(0.45, 0.66, 0.74)
const LAND := Color(0.56, 0.66, 0.40)
const MAHOGANY := Color(0.42, 0.26, 0.17)
const COPPER := Color(0.78, 0.45, 0.27)
const OILSKIN := Color(0.93, 0.72, 0.20)
const LAMP_LIGHT := Color(1.0, 0.86, 0.55)
const FLOOR_Y := 0.16

const DARK := HarborArt.TIMBER_DARK
const WOOD := HarborArt.TIMBER
const LIGHT := HarborArt.TIMBER_LIGHT
const CREAM := HarborArt.CREAM
const IRON := HarborArt.IRON
const RED := HarborArt.SHED_RED
const SLATE := HarborArt.SHED_SLATE
const OCHRE := HarborArt.SHED_OCHRE

const MAX_LEVEL: Dictionary = {"office": 3, "cold": 2, "aquarium": 4}

## "Floor", "North", "South", "East", "West" -> WorldBatch in room coordinates.
var parts: Dictionary = {}
var _b: WorldBatch
var _n: float # inner face of the north wall
var _w: float # inner face of the west wall
var _top: float # top of the walls
var _high: float


## Levels above the best one a building knows look like the best one.
static func clamp_level(kind: String, level: int) -> int:
	return clampi(level, 1, int(MAX_LEVEL.get(kind, 1)))


## The office shows how far the harbor has come: Pier Shack, Dock, then Harbor.
static func office_level(tier: int) -> int:
	return clamp_level("office", tier)


## Three tanks more, one level up.
static func aquarium_level(tank_capacity: int) -> int:
	return clamp_level("aquarium", int(tank_capacity / 3.0))


## Textures and tint of a level; empty keys keep what the room was given.
static func shell(kind: String, level: int, tint: Color) -> Dictionary:
	if kind == "office":
		if level <= 1:
			return {"floor": "pier_planks.png", "floor_tint": Color(0.84, 0.76, 0.66), "tint": tint.lerp(HarborArt.TIMBER_LIGHT, 0.32)}
		if level >= 3:
			return {"floor_tint": Color(0.86, 0.72, 0.58)}
	elif kind == "cold" and level <= 1:
		return {"floor": "pier_planks.png", "floor_tint": Color(0.90, 0.84, 0.74), "wall": "loft_timber.png",
			"tint": Color(0.72, 0.66, 0.56), "light": Color(1.0, 0.90, 0.74)}
	return {}


static func dress(kind: String, level: int, size: Vector3, wall: float) -> RoomDecor:
	var d := RoomDecor.new()
	d._n = -size.z * 0.5 + wall
	d._w = -size.x * 0.5 + wall
	d._high = size.y
	d._top = size.y + 0.25
	for side: String in ["Floor", "North", "South", "East", "West"]:
		d.parts[side] = WorldBatch.new()
	d._on("Floor")
	match kind:
		"office":
			[d._office_shack, d._office_dock, d._office_house][clamp_level(kind, level) - 1].call()
		"cold":
			[d._ice_shed, d._chill_room][clamp_level(kind, level) - 1].call()
		"bait_station":
			d._bait_station()
		"crew_mess":
			d._crew_mess()
		"training_shed":
			d._training_shed()
		"sales_counter":
			d._sales_counter()
		"boat_shed":
			d._boat_shed()
		"aquarium":
			d._aquarium(clamp_level(kind, level))
		"cannery":
			d._cannery()
	return d


# ------------------------------------------------------------------ tools ----

func _on(side: String) -> void:
	_b = parts[side]
	_b.glow(WorldBatch.GLOW_NONE)


func _box(size: Vector3, pos: Vector3, col: Color, rot := Vector3.ZERO) -> void:
	_b.box_at(size, pos, col, rot)


func _cyl(r0: float, r1: float, h: float, pos: Vector3, col: Color, rot := Vector3.ZERO, sides := 10) -> void:
	_b.cyl(r0, r1, h, Transform3D(Basis.from_euler(rot * PI / 180.0), pos), col, sides)


func _ball(size: float, pos: Vector3, col: Color) -> void:
	_b.blob(Vector3.ONE * size, Transform3D(Basis.IDENTITY, pos), col, 10, 7)


func _glow(row: int, draw: Callable) -> void:
	_b.glow(row)
	draw.call()
	_b.glow(WorldBatch.GLOW_NONE)


func _warm_box(size: Vector3, pos: Vector3, col := LAMP_LIGHT) -> void:
	_glow(WorldBatch.GLOW_WARM, _box.bind(size, pos, col))


func _lamp(pos: Vector3, r: float, col: Color) -> void:
	_box(Vector3(0.02, _high + 0.1 - pos.y, 0.02), Vector3(pos.x, (pos.y + _high + 0.1) * 0.5, pos.z), IRON)
	_cyl(r, r * 0.35, r * 0.8, pos, col)
	_glow(WorldBatch.GLOW_WARM, _cyl.bind(r * 0.55, r * 0.55, 0.05, pos - Vector3(0, r * 0.42, 0), LAMP_LIGHT))


func _table(pos: Vector3, w: float, d: float, top: Color, leg: Color) -> void:
	_box(Vector3(w, 0.09, d), pos + Vector3(0, 0.8, 0), top)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(Vector3(0.09, 0.76, 0.09), pos + Vector3(sx * (w * 0.5 - 0.08), 0.38, sz * (d * 0.5 - 0.08)), leg)


func _chair(pos: Vector3, col: Color, back: float, facing: float) -> void:
	_box(Vector3(0.52, 0.09, 0.52), pos + Vector3(0, 0.48, 0), col)
	_box(Vector3(0.52, back, 0.08), pos + Vector3(0, 0.5 + back * 0.5, 0.24 * facing), col)
	for sx: float in [-0.2, 0.2]:
		for sz: float in [-0.2, 0.2]:
			_box(Vector3(0.06, 0.46, 0.06), pos + Vector3(sx, 0.23, sz), DARK)


func _rug(pos: Vector3, size: Vector2, col: Color, edge: Color) -> void:
	for ring: Array in [[0.0, 0.03, edge], [0.24, 0.036, col], [0.7, 0.042, edge], [0.8, 0.048, col.lightened(0.08)]]:
		_box(Vector3(size.x - float(ring[0]), float(ring[1]), size.y - float(ring[0])), pos + Vector3(0, float(ring[1]) * 0.5, 0), ring[2])


func _desk_things(pos: Vector3) -> void:
	_box(Vector3(0.52, 0.05, 0.38), pos + Vector3(-0.3, 0.02, 0.05), GREEN)
	_box(Vector3(0.48, 0.05, 0.34), pos + Vector3(-0.3, 0.05, 0.05), CREAM)
	_cyl(0.06, 0.06, 0.12, pos + Vector3(0.3, 0.06, 0.15), RED)
	_cyl(0.1, 0.1, 0.04, pos + Vector3(0.75, 0.02, -0.2), DARK)
	_box(Vector3(0.03, 0.34, 0.03), pos + Vector3(0.75, 0.2, -0.2), BRASS)
	_glow(WorldBatch.GLOW_WARM, _cyl.bind(0.15, 0.06, 0.15, pos + Vector3(0.75, 0.4, -0.2), LAMP_LIGHT))


func _chart(pos: Vector3, w: float, h: float) -> void:
	_box(Vector3(w, h, 0.05), pos, PAPER)
	_box(Vector3(w - 0.14, h - 0.14, 0.06), pos, SEA)
	_box(Vector3(w * 0.28, 0.2, 0.07), pos + Vector3(-w * 0.14, 0.12, 0), LAND, Vector3(0, 0, 12))
	_box(Vector3(w * 0.18, 0.13, 0.07), pos + Vector3(w * 0.22, -0.16, 0), LAND, Vector3(0, 0, -20))
	_box(Vector3(w * 0.36, 0.025, 0.075), pos + Vector3(w * 0.06, -0.04, 0), RED, Vector3(0, 0, -28))


func _bookcase(pos: Vector3, w: float, h: float, rows: int) -> void:
	_box(Vector3(w, h, 0.05), pos + Vector3(0, h * 0.5, -0.14), DARK)
	for sx: float in [-1.0, 1.0]:
		_box(Vector3(0.07, h, 0.34), pos + Vector3(sx * w * 0.5, h * 0.5, 0), WOOD)
	for i in rows + 1:
		var y := (h - 0.06) * float(i) / float(rows)
		_box(Vector3(w, 0.06, 0.34), pos + Vector3(0, y + 0.03, 0), WOOD)
		if i == rows:
			continue
		for k in int(w / 0.1) - 2 - (i % 3):
			var tall := 0.24 + 0.04 * float((k * 7 + i) % 3)
			var col: Color = [RED, SLATE, OCHRE, GREEN, CREAM][(k * 3 + i) % 5]
			_box(Vector3(0.08, tall, 0.18), pos + Vector3(-w * 0.5 + 0.12 + 0.1 * float(k), y + 0.06 + tall * 0.5, 0.02), col)


func _ice_block(pos: Vector3, s: float, turn := 0.0) -> void:
	_box(Vector3(s, s * 0.7, s * 0.8), pos + Vector3(0, s * 0.35, 0), ICE, Vector3(0, turn, 0))


## A fan in a round guard on a face that looks south.
func _fan(pos: Vector3, r: float) -> void:
	_cyl(r, r, 0.05, pos, IRON, Vector3(90, 0, 0), 14)
	for k in 3:
		_box(Vector3(r * 1.6, r * 0.28, 0.03), pos + Vector3(0, 0, 0.04), STEEL, Vector3(0, 0, 60.0 * float(k) + 15.0))


func _fish(pos: Vector3, scale: float, yaw: float, col: Color) -> void:
	_b.model("food-kit", "fish", scale, pos, yaw, func(_c: Color) -> Color: return col)


## A round plate that faces south.
func _disc(pos: Vector3, r: float, col: Color, thick := 0.06) -> void:
	_cyl(r, r, thick, pos, col, Vector3(90, 0, 0), 18)


## A painted board standing on the north wall, with two posts.
func _crest_board(w: float, h: float, col: Color) -> Vector3:
	_on("North")
	var z := _n - 0.1
	for sx: float in [-1.0, 1.0]:
		_box(Vector3(0.09, h + 0.24, 0.12), Vector3(sx * w * 0.42, _top + h * 0.5, z), DARK)
	_box(Vector3(w + 0.1, h + 0.1, 0.1), Vector3(0, _top + 0.1 + h * 0.5, z), DARK)
	_box(Vector3(w, h, 0.14), Vector3(0, _top + 0.1 + h * 0.5, z), col)
	return Vector3(0, _top + 0.1 + h * 0.5, z + 0.1)


# ----------------------------------------------------------------- office ----

## Tier 1: a door on two barrels, one lamp and a stove.
func _office_shack() -> void:
	var f := FLOOR_Y
	_box(Vector3(1.7, 0.08, 0.8), Vector3(0.8, f + 0.86, -0.9), LIGHT)
	for sx: float in [-0.6, 0.6]:
		_b.model("survival-kit", "barrel", 2.1, Vector3(0.8 + sx, f, -0.9))
	_box(Vector3(0.44, 0.03, 0.32), Vector3(0.5, f + 0.92, -0.85), CREAM, Vector3(0, 12, 0))
	_box(Vector3(0.36, 0.03, 0.28), Vector3(1.05, f + 0.92, -0.95), PAPER, Vector3(0, -18, 0))
	_cyl(0.07, 0.07, 0.12, Vector3(1.45, f + 0.96, -0.75), RED)
	_b.model("pirate-kit", "crate", 0.42, Vector3(0.7, f, 0.05), 0.3)
	_lamp(Vector3(0.8, 1.95, -0.7), 0.16, IRON)
	# Pot-belly stove on a stone plate, firewood beside it
	var stove := Vector3(_w + 0.62, f, _n + 0.62)
	_box(Vector3(1.0, 0.06, 0.95), stove + Vector3(0, 0.03, 0), HarborArt.STONE)
	_cyl(0.24, 0.32, 0.62, stove + Vector3(0, 0.5, 0), IRON)
	_cyl(0.32, 0.2, 0.16, stove + Vector3(0, 0.89, 0), IRON)
	_cyl(0.08, 0.08, 1.95, stove + Vector3(0, 1.9, 0), IRON, Vector3.ZERO, 8)
	_glow(WorldBatch.GLOW_EMBER, _box.bind(Vector3(0.22, 0.18, 0.05), stove + Vector3(0, 0.48, 0.31), HarborArt.EMBER))
	for i in 3:
		_cyl(0.09, 0.09, 0.5, stove + Vector3(0.8, 0.1 + 0.17 * float(i), -0.25), WOOD, Vector3(0, 0, 90), 7)
	_b.coil(Vector3(_w + 0.45, f + 0.05, 1.4), 0.3, HarborArt.ROPE)
	_b.model("survival-kit", "bucket", 2.2, Vector3(-_w - 0.45, f, 1.2))
	# Oilskins between the west windows, tide tables pinned to the boards
	_on("West")
	_box(Vector3(0.06, 0.08, 0.84), Vector3(_w + 0.02, 1.95, 0.0), DARK)
	_box(Vector3(0.14, 0.85, 0.36), Vector3(_w + 0.1, 1.5, -0.2), OILSKIN)
	_box(Vector3(0.14, 0.78, 0.34), Vector3(_w + 0.1, 1.53, 0.21), SLATE)
	_on("North")
	_box(Vector3(0.5, 0.62, 0.03), Vector3(0.0, 1.78, _n + 0.01), CREAM, Vector3(0, 0, -3))
	_box(Vector3(0.34, 0.26, 0.03), Vector3(1.8, 1.62, _n + 0.01), PAPER, Vector3(0, 0, 5))
	_on("East")
	_box(Vector3(0.05, 0.5, 0.64), Vector3(-_w - 0.02, 1.7, 0.0), LIGHT)
	_b.coil(Vector3(-_w - 0.35, f + 0.05, -0.1), 0.24, HarborArt.ROPE)


## Tier 2: a real desk, a chart, ledgers and a bench for visitors.
func _office_dock() -> void:
	var f := FLOOR_Y
	_rug(Vector3(0.3, f, 0.1), Vector2(3.0, 2.3), RED, OCHRE)
	_table(Vector3(0.7, f, -0.75), 2.0, 0.95, WOOD, DARK)
	_box(Vector3(0.5, 0.55, 0.8), Vector3(1.38, f + 0.48, -0.75), WOOD)
	_desk_things(Vector3(0.7, f + 0.85, -0.75))
	_chair(Vector3(0.6, f, 0.05), WOOD, 0.62, 1.0)
	_lamp(Vector3(0.7, 2.0, -0.6), 0.28, GREEN)
	_cyl(0.17, 0.22, 0.34, Vector3(-_w - 0.4, f + 0.17, _n + 0.45), Color(0.72, 0.40, 0.26))
	_b.model("nature-kit", "plant_bush", 1.7, Vector3(-_w - 0.4, f + 0.3, _n + 0.45))
	_on("North")
	_bookcase(Vector3(_w + 0.52, f, _n + 0.2), 0.94, 1.9, 4)
	_chart(Vector3(0.0, 1.78, _n + 0.02), 0.84, 0.86)
	_box(Vector3(0.5, 0.64, 0.04), Vector3(1.87, 1.76, _n + 0.01), BRASS)
	_box(Vector3(0.42, 0.56, 0.05), Vector3(1.87, 1.76, _n + 0.01), SEA)
	_box(Vector3(0.24, 0.1, 0.06), Vector3(1.87, 1.66, _n + 0.01), RED)
	_on("West")
	_box(Vector3(0.62, 1.15, 0.66), Vector3(_w + 0.33, f + 0.58, -0.95), SLATE)
	for k in 3:
		_box(Vector3(0.05, 0.04, 0.24), Vector3(_w + 0.66, f + 0.28 + 0.34 * float(k), -0.95), BRASS)
	_box(Vector3(0.6, 0.42, 1.5), Vector3(_w + 0.34, f + 0.22, 0.95), DARK)
	_box(Vector3(0.62, 0.14, 1.52), Vector3(_w + 0.35, f + 0.48, 0.95), GREEN)
	_box(Vector3(0.14, 0.5, 1.52), Vector3(_w + 0.08, f + 0.78, 0.95), GREEN)
	_cyl(0.2, 0.2, 0.06, Vector3(_w + 0.03, 1.85, 0.0), BRASS, Vector3(0, 0, 90), 16)
	_cyl(0.15, 0.15, 0.08, Vector3(_w + 0.03, 1.85, 0.0), CREAM, Vector3(0, 0, 90), 16)
	_on("East")
	_box(Vector3(0.05, 0.7, 0.6), Vector3(-_w - 0.01, 1.75, 0.0), PAPER)
	_box(Vector3(0.06, 0.16, 0.44), Vector3(-_w - 0.01, 1.92, 0.0), GREEN)


## Tier 3 and up: a company house with a fireplace and a clock on the wall top.
func _office_house() -> void:
	var f := FLOOR_Y
	_rug(Vector3(0.35, f, 0.05), Vector2(3.5, 2.7), Color(0.15, 0.33, 0.42), BRASS)
	_table(Vector3(0.8, f, -0.65), 2.3, 1.05, MAHOGANY, DARK)
	_box(Vector3(2.1, 0.6, 0.08), Vector3(0.8, f + 0.46, -0.2), MAHOGANY)
	for sx: float in [-0.66, 0.0, 0.66]:
		_box(Vector3(0.52, 0.42, 0.04), Vector3(0.8 + sx, f + 0.46, -0.15), WOOD)
	_box(Vector3(2.2, 0.03, 0.95), Vector3(0.8, f + 0.86, -0.65), GREEN)
	_desk_things(Vector3(0.8, f + 0.88, -0.65))
	_chair(Vector3(0.8, f, -1.45), RED, 0.95, -1.0)
	# Globe
	_cyl(0.05, 0.16, 0.5, Vector3(-_w - 0.45, f + 0.25, 0.6), DARK)
	_ball(0.46, Vector3(-_w - 0.45, f + 0.74, 0.6), SEA.darkened(0.12))
	_box(Vector3(0.26, 0.16, 0.06), Vector3(-_w - 0.45, f + 0.82, 0.82), LAND, Vector3(-15, 0, 20))
	_cyl(0.27, 0.27, 0.04, Vector3(-_w - 0.45, f + 0.74, 0.6), BRASS, Vector3.ZERO, 16)
	# Brass ring lamp
	_box(Vector3(0.03, _high - 2.0, 0.03), Vector3(0.7, _high * 0.5 + 1.1, -0.2), BRASS)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var a2 := TAU * float(i + 1) / 6.0
		var p := Vector3(0.7 + cos(a) * 0.44, 2.1, -0.2 + sin(a) * 0.44)
		_b.beam(p, Vector3(0.7 + cos(a2) * 0.44, 2.1, -0.2 + sin(a2) * 0.44), 0.05, BRASS)
		_b.beam(p, Vector3(0.7, 2.1, -0.2), 0.03, BRASS)
		_glow(WorldBatch.GLOW_WARM, _cyl.bind(0.05, 0.08, 0.16, p + Vector3(0, 0.11, 0), LAMP_LIGHT))
	_on("West")
	_wainscot_z()
	_box(Vector3(0.44, 1.12, 1.3), Vector3(_w + 0.21, f + 0.56, 0.0), HarborArt.STONE)
	_box(Vector3(0.56, 0.12, 1.5), Vector3(_w + 0.26, f + 1.14, 0.0), DARK)
	_box(Vector3(0.06, 0.7, 0.82), Vector3(_w + 0.42, f + 0.4, 0.0), IRON)
	_glow(WorldBatch.GLOW_EMBER, _box.bind(Vector3(0.05, 0.32, 0.56), Vector3(_w + 0.44, f + 0.25, 0.0), HarborArt.EMBER))
	_warm_box(Vector3(0.05, 0.22, 0.28), Vector3(_w + 0.46, f + 0.46, 0.0))
	var hub := Vector3(_w + 0.07, 1.98, 0.0)
	for i in 8:
		var a := TAU * float(i) / 8.0
		var a2 := TAU * float(i + 1) / 8.0
		var d := Vector3(0, sin(a), cos(a))
		_b.beam(hub, hub + d * 0.42, 0.045, WOOD)
		_b.beam(hub + d * 0.3, hub + Vector3(0, sin(a2), cos(a2)) * 0.3, 0.06, MAHOGANY)
	_cyl(0.08, 0.08, 0.1, hub + Vector3(0.02, 0, 0), BRASS, Vector3(0, 0, 90))
	_armchair(Vector3(_w + 0.52, f, 1.4))
	_on("North")
	_wainscot_x()
	_bookcase(Vector3(_w + 0.54, f, _n + 0.22), 0.98, 2.35, 5)
	_box(Vector3(0.98, 1.02, 0.04), Vector3(1.86, 1.78, _n + 0.02), BRASS)
	_chart(Vector3(1.86, 1.78, _n + 0.05), 0.86, 0.9)
	_box(Vector3(0.84, 0.44, 0.05), Vector3(0.0, 1.8, _n + 0.02), MAHOGANY)
	_fish(Vector3(0.0, 1.74, _n + 0.1), 0.62, PI * 0.5, STEEL)
	_box(Vector3(0.3, 0.07, 0.06), Vector3(0.0, 1.52, _n + 0.02), BRASS)
	_clock_gable()
	_on("East")
	_box(Vector3(0.05, 0.9, 0.6), Vector3(-_w - 0.01, 1.78, 0.0), BRASS)
	_box(Vector3(0.06, 0.8, 0.5), Vector3(-_w - 0.01, 1.78, 0.0), SLATE)
	_ball(0.26, Vector3(-_w - 0.03, 1.88, 0.0), Color(0.90, 0.72, 0.58))


func _wainscot_x() -> void:
	var count := int(-2.0 * _w / 0.42)
	for i in count:
		_box(Vector3(0.42, 0.82, 0.05), Vector3((float(i) - float(count - 1) * 0.5) * 0.42, FLOOR_Y + 0.41, _n), CREAM if i % 2 == 0 else CREAM.darkened(0.07))
	_box(Vector3(-2.0 * _w, 0.07, 0.09), Vector3(0, FLOOR_Y + 0.86, _n + 0.01), BRASS)


func _wainscot_z() -> void:
	var count := int(-2.0 * _n / 0.42)
	for i in count:
		_box(Vector3(0.05, 0.82, 0.42), Vector3(_w, FLOOR_Y + 0.41, (float(i) - float(count - 1) * 0.5) * 0.42), CREAM if i % 2 == 0 else CREAM.darkened(0.07))
	_box(Vector3(0.09, 0.07, -2.0 * _n), Vector3(_w + 0.01, FLOOR_Y + 0.86, 0), BRASS)


func _armchair(pos: Vector3) -> void:
	_box(Vector3(0.8, 0.4, 0.74), pos + Vector3(0, 0.24, 0), GREEN)
	_box(Vector3(0.18, 0.85, 0.78), pos + Vector3(-0.38, 0.55, 0), GREEN.darkened(0.1))
	for sz: float in [-0.36, 0.36]:
		_box(Vector3(0.8, 0.28, 0.14), pos + Vector3(0, 0.52, sz), GREEN.darkened(0.1))


func _clock_gable() -> void:
	var g := _top
	var z := _n - 0.1
	_box(Vector3(1.5, 0.75, 0.34), Vector3(0, g + 0.36, z), RED)
	_box(Vector3(0.9, 0.3, 0.3), Vector3(0, g + 0.85, z), RED)
	for sx: float in [-1.0, 1.0]:
		_box(Vector3(0.12, 0.8, 0.4), Vector3(sx * 0.78, g + 0.38, z), CREAM)
		_b.beam(Vector3(sx * 0.95, g + 0.74, z), Vector3(0, g + 1.3, z), 0.46, DARK, 0.12)
	# The clock can be read from the town and from the pier.
	for side: float in [-1.0, 1.0]:
		var face := z + side * 0.19
		_disc(Vector3(0, g + 0.55, face), 0.34, BRASS)
		_disc(Vector3(0, g + 0.55, face + side * 0.02), 0.28, CREAM)
		_box(Vector3(0.035, 0.2, 0.03), Vector3(0, g + 0.64, face + side * 0.05), IRON)
		_box(Vector3(0.15, 0.035, 0.03), Vector3(side * 0.06, g + 0.55, face + side * 0.05), IRON)
	_b.post(Vector3(0, g + 1.3, z), 0.03, 0.8, BRASS)
	_ball(0.14, Vector3(0, g + 2.1, z), BRASS)


# ------------------------------------------------------------- cold store ----

## Level 1: lake ice in sawdust. Live crates stand at x -1.2..0.55, z -0.5..0.85.
func _ice_shed() -> void:
	var f := FLOOR_Y
	for i in 30:
		_box(Vector3(0.16, 0.02, 0.07), Vector3(sin(float(i) * 2.3) * 1.25, f + 0.012, cos(float(i) * 1.7) * 1.15), Color(0.86, 0.72, 0.46), Vector3(0, float(i * 47), 0))
	_b.model("survival-kit", "barrel", 2.0, Vector3(-_w - 0.34, f, 1.05))
	_box(Vector3(0.46, 0.04, 0.46), Vector3(-_w - 0.34, f + 0.7, 1.05), WOOD)
	_on("North")
	for i in 3:
		_ice_block(Vector3(_w + 0.3 + 0.46 * float(i), f, _n + 0.26), 0.42, float(i * 7))
	for i in 2:
		_ice_block(Vector3(_w + 0.5 + 0.46 * float(i), f + 0.3, _n + 0.26), 0.4, float(i * -9))
	_box(Vector3(1.2, 0.07, 0.42), Vector3(0.78, f + 0.6, _n + 0.22), LIGHT)
	_box(Vector3(0.84, 0.07, 0.36), Vector3(0.97, f + 1.2, _n + 0.19), LIGHT)
	for shelf: Vector2 in [Vector2(0.3, 0.6), Vector2(1.26, 0.6), Vector2(0.66, 1.2), Vector2(1.28, 1.2)]:
		_box(Vector3(0.07, 0.12, 0.34), Vector3(shelf.x, f + shelf.y - 0.09, _n + 0.18), DARK)
	_ice_block(Vector3(0.62, f + 0.63, _n + 0.22), 0.26, 8)
	_ice_block(Vector3(1.0, f + 0.63, _n + 0.22), 0.28, -12)
	_cyl(0.1, 0.1, 0.2, Vector3(1.1, f + 1.33, _n + 0.19), OCHRE)
	_on("West")
	_box(Vector3(0.08, 0.08, 2.1), Vector3(_w + 0.03, 1.98, 0.0), DARK)
	for z: float in [-0.95, -0.7, 0.7, 0.95]:
		_box(Vector3(0.03, 0.2, 0.03), Vector3(_w + 0.1, 1.86, z), IRON)
	_fish(Vector3(_w + 0.12, 1.5, -0.82), 0.5, 0.0, STEEL)
	_fish(Vector3(_w + 0.12, 1.5, 0.82), 0.5, 0.0, Color(0.62, 0.70, 0.66))
	_on("East")
	_box(Vector3(0.05, 1.3, 0.06), Vector3(-_w - 0.06, f + 0.72, -0.9), WOOD, Vector3(6, 0, 0))
	_box(Vector3(0.05, 0.3, 0.24), Vector3(-_w - 0.06, f + 0.2, -0.97), STEEL)


## Level 2: steel racks, a wall blower, a big dial and a chiller on the roof edge.
func _chill_room() -> void:
	var f := FLOOR_Y
	_box(Vector3(0.66, 0.06, 0.56), Vector3(1.0, f + 0.2, 0.95), STEEL)
	for sx: float in [-0.26, 0.26]:
		for sz: float in [-0.2, 0.2]:
			_cyl(0.08, 0.08, 0.06, Vector3(1.0 + sx, f + 0.09, 0.95 + sz), IRON, Vector3(90, 0, 0))
	_box(Vector3(0.05, 0.75, 0.52), Vector3(1.31, f + 0.55, 0.95), FROST_BLUE)
	_ice_block(Vector3(0.86, f + 0.23, 0.95), 0.26, 10)
	_ice_block(Vector3(1.12, f + 0.23, 0.93), 0.24, -14)
	_on("North")
	for y: float in [0.5, 1.02]:
		_box(Vector3(2.5, 0.06, 0.42), Vector3(0.0, f + y, _n + 0.23), STEEL)
		_box(Vector3(2.5, 0.09, 0.03), Vector3(0.0, f + y, _n + 0.45), FROST_BLUE)
		_box(Vector3(2.4, 0.07, 0.34), Vector3(0.0, f + y + 0.06, _n + 0.23), ICE)
	for px: float in [-1.24, 0.0, 1.24]:
		_box(Vector3(0.06, 1.3, 0.06), Vector3(px, f + 0.65, _n + 0.43), STEEL)
	_box(Vector3(1.9, 0.5, 0.36), Vector3(0.3, 1.84, _n + 0.18), CREAM)
	_box(Vector3(1.96, 0.06, 0.42), Vector3(0.3, 2.11, _n + 0.2), FROST_BLUE)
	for sx: float in [-0.48, 0.48]:
		_fan(Vector3(0.3 + sx, 1.84, _n + 0.37), 0.21)
	_glow(WorldBatch.GLOW_FROST, _box.bind(Vector3(1.8, 0.05, 0.05), Vector3(0.3, 1.56, _n + 0.32), ICE))
	_box(Vector3(1.15, 0.62, 0.7), Vector3(-0.85, _top + 0.34, _n + 0.14), CREAM)
	_box(Vector3(1.22, 0.07, 0.78), Vector3(-0.85, _top + 0.68, _n + 0.14), FROST_BLUE)
	_fan(Vector3(-0.85, _top + 0.35, _n + 0.51), 0.24)
	_b.pipe(Vector3(-0.3, _top + 0.2, _n - 0.06), Vector3(1.3, _top + 0.2, _n - 0.06), 0.05, COPPER)
	_b.pipe(Vector3(-0.3, _top + 0.36, _n - 0.06), Vector3(1.3, _top + 0.36, _n - 0.06), 0.05, FROST_BLUE)
	_on("West")
	_cyl(0.24, 0.24, 0.06, Vector3(_w + 0.03, 1.72, -0.86), BRASS, Vector3(0, 0, 90), 18)
	_cyl(0.19, 0.19, 0.08, Vector3(_w + 0.04, 1.72, -0.86), CREAM, Vector3(0, 0, 90), 18)
	_box(Vector3(0.02, 0.15, 0.03), Vector3(_w + 0.09, 1.77, -0.9), RED, Vector3(35, 0, 0))
	_box(Vector3(0.3, 0.05, 0.62), Vector3(_w + 0.16, 1.3, 0.92), STEEL)
	_ice_block(Vector3(_w + 0.17, 1.33, 0.78), 0.2, 4)
	_ice_block(Vector3(_w + 0.17, 1.33, 1.05), 0.2, -8)
	_glow(WorldBatch.GLOW_FROST, _box.bind(Vector3(0.05, 0.05, 2.2), Vector3(_w + 0.04, 2.08, 0.0), ICE))
	_on("East")
	_box(Vector3(0.3, 0.05, 1.9), Vector3(-_w - 0.16, 1.9, 0.0), STEEL)
	_glow(WorldBatch.GLOW_FROST, _box.bind(Vector3(0.05, 0.05, 2.2), Vector3(-_w - 0.04, 2.08, 0.0), ICE))


# ---------------------------------------------------------- other buildings ----

func _bait_station() -> void:
	var c := _crest_board(1.5, 0.5, GREEN)
	_fish(c + Vector3(-0.16, -0.1, 0.02), 0.5, PI * 0.5, CREAM)
	_cyl(0.035, 0.035, 0.34, c + Vector3(0.52, 0.02, 0.0), BRASS, Vector3.ZERO, 7)
	_box(Vector3(0.2, 0.05, 0.05), c + Vector3(0.43, -0.16, 0.0), BRASS)
	_box(Vector3(0.05, 0.14, 0.05), c + Vector3(0.34, -0.1, 0.0), BRASS)
	_on("West")
	_box(Vector3(0.22, 0.05, 1.9), Vector3(_w + 0.11, 1.92, 0.0), DARK)
	for i in 6:
		_cyl(0.08, 0.08, 0.18, Vector3(_w + 0.12, 2.03, -0.8 + 0.32 * float(i)), [RED, OCHRE, CREAM][i % 3], Vector3.ZERO, 8)
	_box(Vector3(0.05, 0.4, 0.34), Vector3(_w + 0.01, 1.35, 0.78), PAPER)
	_on("Floor")
	_lamp(Vector3(0.1, 1.62, -0.35), 0.18, GREEN)
	_box(Vector3(0.9, 0.02, 0.6), Vector3(0.1, FLOOR_Y + 0.01, 0.45), HarborArt.ROPE)


func _crew_mess() -> void:
	var c := _crest_board(1.3, 0.48, OCHRE)
	_cyl(0.17, 0.13, 0.24, c + Vector3(0, -0.04, 0.03), CREAM, Vector3.ZERO, 12)
	_box(Vector3(0.05, 0.14, 0.05), c + Vector3(0.2, -0.03, 0.03), CREAM)
	for i in 3:
		_box(Vector3(0.03, 0.1, 0.03), c + Vector3(-0.08 + 0.08 * float(i), 0.15, 0.03), CREAM, Vector3(0, 0, 12 if i % 2 == 0 else -12))
	_on("West")
	_box(Vector3(0.05, 0.07, 0.9), Vector3(_w + 0.02, 2.0, 0.95), DARK)
	for i in 3:
		var z := 0.66 + 0.28 * float(i)
		_box(Vector3(0.03, 0.18, 0.03), Vector3(_w + 0.06, 1.88, z), IRON)
		_cyl(0.12, 0.12, 0.05, Vector3(_w + 0.07, 1.7, z), [COPPER, IRON, COPPER][i], Vector3(0, 0, 90), 12)
	_on("East")
	for i in 3:
		_box(Vector3(0.05, 0.26, 0.2), Vector3(-_w - 0.01, 1.72 + 0.05 * float(i % 2), 0.66 + 0.26 * float(i)), [CREAM, PAPER, SEA][i])
	_on("Floor")
	_lamp(Vector3(0.0, 1.78, 0.15), 0.26, RED)
	_cyl(0.14, 0.09, 0.07, Vector3(0.0, 0.95, 0.12), CREAM)
	for p: Vector3 in [Vector3(-0.04, 1.0, 0.1), Vector3(0.05, 1.0, 0.15), Vector3(0.0, 1.03, 0.16)]:
		_ball(0.08, p, RED)


func _training_shed() -> void:
	var c := _crest_board(1.3, 0.5, SLATE)
	_disc(c, 0.2, CREAM)
	_disc(c + Vector3(0, 0, 0.02), 0.13, RED)
	_disc(c + Vector3(0, 0, 0.04), 0.06, CREAM)
	_b.beam(c + Vector3(-0.5, -0.18, 0.02), c + Vector3(0.5, 0.18, 0.02), 0.035, LIGHT)
	_on("West")
	for i in 5:
		var z := -0.9 + 0.45 * float(i)
		_b.tri(Vector3(_w + 0.04, 2.02, z - 0.16), Vector3(_w + 0.04, 2.02, z + 0.16), Vector3(_w + 0.05, 1.74, z), [RED, OCHRE, GREEN, CREAM, SLATE][i])
		_b.tri(Vector3(_w + 0.04, 2.02, z + 0.16), Vector3(_w + 0.04, 2.02, z - 0.16), Vector3(_w + 0.05, 1.74, z), [RED, OCHRE, GREEN, CREAM, SLATE][i])
	_box(Vector3(0.03, 0.03, 2.2), Vector3(_w + 0.03, 2.03, 0.0), HarborArt.ROPE)
	_box(Vector3(0.05, 0.62, 0.5), Vector3(_w + 0.01, 1.3, 0.86), Color(0.13, 0.25, 0.24))
	for i in 3:
		_box(Vector3(0.06, 0.03, 0.34 - 0.07 * float(i)), Vector3(_w + 0.01, 1.46 - 0.15 * float(i), 0.84), CREAM)
	_on("Floor")
	_box(Vector3(1.5, 0.03, 1.0), Vector3(0.2, FLOOR_Y + 0.015, 0.3), GREEN)
	_lamp(Vector3(0.1, 1.62, 0.1), 0.18, SLATE)


func _sales_counter() -> void:
	var c := _crest_board(1.9, 0.52, RED)
	_fish(c + Vector3(-0.3, -0.12, 0.03), 0.62, PI * 0.5, CREAM)
	_disc(c + Vector3(0.62, 0, 0.0), 0.17, BRASS)
	_box(Vector3(0.05, 0.2, 0.04), c + Vector3(0.62, 0, 0.05), DARK)
	_on("West")
	for y: float in [0.72, 1.98]:
		_box(Vector3(0.3, 0.05, 1.7), Vector3(_w + 0.15, y, 0.0), DARK)
	for i in 5:
		_cyl(0.085, 0.085, 0.2, Vector3(_w + 0.15, 0.84, -0.64 + 0.32 * float(i)), [OCHRE, RED, CREAM, GREEN, OCHRE][i], Vector3.ZERO, 8)
	_on("Floor")
	# Ice bed with the day's fish in front of the counter
	_box(Vector3(1.15, 0.34, 0.56), Vector3(0.1, FLOOR_Y + 0.17, 0.35), WOOD)
	_box(Vector3(1.05, 0.08, 0.46), Vector3(0.1, FLOOR_Y + 0.36, 0.35), ICE)
	for i in 4:
		_fish(Vector3(-0.27 + 0.25 * float(i), FLOOR_Y + 0.4, 0.35), 0.3, 0.25, [STEEL, FROST_BLUE, Color(0.85, 0.52, 0.42), STEEL][i])


func _boat_shed() -> void:
	var c := _crest_board(1.5, 0.5, FROST_BLUE.darkened(0.2))
	_b.beam(c + Vector3(-0.55, -0.16, 0.02), c + Vector3(0.55, 0.16, 0.02), 0.05, LIGHT)
	_b.beam(c + Vector3(-0.55, 0.16, 0.05), c + Vector3(0.55, -0.16, 0.05), 0.05, LIGHT)
	_disc(c + Vector3(0, 0, 0.06), 0.17, RED)
	_disc(c + Vector3(0, 0, 0.08), 0.1, FROST_BLUE.darkened(0.2))
	_on("West")
	_box(Vector3(0.05, 0.5, 0.7), Vector3(_w + 0.01, 1.72, 0.92), SEA.darkened(0.35))
	_box(Vector3(0.06, 0.03, 0.5), Vector3(_w + 0.01, 1.64, 0.92), CREAM)
	_box(Vector3(0.06, 0.16, 0.03), Vector3(_w + 0.01, 1.74, 0.92), CREAM)
	for i in 3:
		_box(Vector3(0.14, 0.07, 1.5), Vector3(_w + 0.1, 0.5 + 0.11 * float(i), -0.3), LIGHT if i % 2 == 0 else WOOD)
	_on("Floor")
	for i in 10:
		_box(Vector3(0.14, 0.015, 0.05), Vector3(sin(float(i) * 2.1) * 0.8, FLOOR_Y + 0.01, 0.15 + cos(float(i) * 1.9) * 0.6), LIGHT, Vector3(0, float(i * 53), 0))
	for sx: float in [-0.9, 0.9]:
		_cyl(0.1, 0.1, 0.16, Vector3(sx, FLOOR_Y + 0.08, 1.12), [RED, FROST_BLUE][0 if sx < 0.0 else 1], Vector3.ZERO, 10)
	_lamp(Vector3(0.0, 1.95, 0.0), 0.24, IRON)


## The glass hall in the middle is built by CutawayRoom; each tank upgrade adds
## a lit tank, and the last one a brass pump and coral.
func _aquarium(level: int) -> void:
	var c := _crest_board(1.6, 0.5, Color(0.12, 0.34, 0.45))
	for i in 5:
		_ball(0.16, c + Vector3(-0.6 + 0.3 * float(i), -0.2, 0.0), FROST_BLUE)
	_glow(WorldBatch.GLOW_FROST, _fish.bind(c + Vector3(0, -0.02, 0.03), 0.5, PI * 0.5, ICE))
	if level >= 2:
		_on("West")
		_side_tank(_w + 0.2, 1.0, 1.0)
	if level >= 3:
		_on("East")
		_side_tank(-_w - 0.2, 1.0, -1.0)
	if level >= 4:
		_on("Floor")
		for spec: Array in [[-0.3, Color(0.90, 0.42, 0.38)], [0.15, Color(0.95, 0.66, 0.30)], [-0.95, Color(0.72, 0.46, 0.72)]]:
			for k in 3:
				_cyl(0.05, 0.02, 0.34, Vector3(float(spec[0]) + 0.07 * float(k - 1), 0.72, -0.2), spec[1], Vector3(0, 0, -18.0 * float(k - 1)), 6)
		_cyl(0.34, 0.1, 0.24, Vector3(0, 2.14, -0.34), BRASS, Vector3.ZERO, 14)
		_ball(0.14, Vector3(0, 2.32, -0.34), BRASS)
		for sx: float in [-1.3, 1.3]:
			_ball(0.14, Vector3(sx, 2.06, 0.22), BRASS)


func _side_tank(x: float, z: float, facing: float) -> void:
	_box(Vector3(0.4, 0.5, 0.86), Vector3(x, FLOOR_Y + 0.25, z), DARK)
	_glow(WorldBatch.GLOW_FROST, _box.bind(Vector3(0.34, 0.62, 0.78), Vector3(x, FLOOR_Y + 0.8, z), Color(0.34, 0.66, 0.80)))
	_box(Vector3(0.42, 0.06, 0.88), Vector3(x, FLOOR_Y + 1.13, z), BRASS)
	for i in 3:
		_fish(Vector3(x + facing * 0.19, FLOOR_Y + 0.6 + 0.16 * float(i), z - 0.18 + 0.18 * float(i)), 0.2, 0.0, [OCHRE, RED, CREAM][i])


func _cannery() -> void:
	_on("North")
	var p := Vector3(0, _top + 0.5, _n - 0.05)
	_cyl(0.42, 0.42, 0.84, p, STEEL, Vector3.ZERO, 16)
	_cyl(0.43, 0.43, 0.46, p, RED, Vector3.ZERO, 16)
	_cyl(0.45, 0.45, 0.06, p + Vector3(0, 0.42, 0), CREAM, Vector3.ZERO, 16)
	_fish(p + Vector3(0, -0.12, 0.42), 0.46, PI * 0.5, CREAM)
	_on("West")
	_cyl(0.2, 0.2, 0.06, Vector3(_w + 0.03, 1.78, 0.9), BRASS, Vector3(0, 0, 90), 14)
	_cyl(0.15, 0.15, 0.08, Vector3(_w + 0.03, 1.78, 0.9), CREAM, Vector3(0, 0, 90), 14)
	_b.pipe(Vector3(_w + 0.1, 0.3, 0.9), Vector3(_w + 0.1, 1.58, 0.9), 0.05, COPPER)
	_b.pipe(Vector3(_w + 0.1, 0.3, 0.9), Vector3(_w + 0.1, 0.3, 0.3), 0.05, COPPER)
	_on("Floor")
	for i in 3:
		for k in 3 - i:
			_cyl(0.12, 0.12, 0.24, Vector3(-0.95 + 0.25 * float(k) + 0.125 * float(i), FLOOR_Y + 0.12 + 0.24 * float(i), 0.95), [CREAM, RED, CREAM][i], Vector3.ZERO, 10)
	_lamp(Vector3(0.0, 1.98, 0.3), 0.24, IRON)


# ------------------------------------------------------------ open buildings ----

## Smokehouse extras, in the plot's own space (#D pad is 3.0 x 2.4).
static func smokehouse() -> WorldBatch:
	var d := RoomDecor.new()
	d._b = WorldBatch.new()
	d._box(Vector3(1.96, 0.34, 1.66), Vector3(0.0, 0.17, -0.15), HarborArt.STONE)
	for sx: float in [-0.92, 0.92]:
		for i in 3:
			d._box(Vector3(0.14, 0.2, 0.14), Vector3(sx, 0.5 + 0.42 * float(i), 0.6), HarborArt.STONE.lightened(0.08))
	# Split alder under a lean-to
	for row in 4:
		for k in 5 - row % 2:
			d._cyl(0.085, 0.085, 0.42, Vector3(-1.2, 0.15 + 0.16 * float(row), -0.85 + 0.18 * float(k) + 0.09 * float(row % 2)), WOOD if (row + k) % 2 == 0 else LIGHT, Vector3(0, 0, 90), 7)
	d._box(Vector3(0.62, 0.06, 1.1), Vector3(-1.2, 0.98, -0.5), DARK, Vector3(0, 0, 14))
	for z: float in [-1.0, 0.0]:
		d._box(Vector3(0.07, 0.9, 0.07), Vector3(-1.42, 0.5, z), DARK)
	# Chopping block with an axe
	d._cyl(0.2, 0.22, 0.32, Vector3(-1.05, 0.22, 0.78), WOOD, Vector3.ZERO, 9)
	d._box(Vector3(0.05, 0.5, 0.05), Vector3(-0.98, 0.58, 0.78), LIGHT, Vector3(0, 0, -24))
	d._box(Vector3(0.2, 0.12, 0.04), Vector3(-1.06, 0.42, 0.78), HarborArt.IRON, Vector3(0, 0, -24))
	# Fish sign over the fire door
	d._box(Vector3(1.0, 0.36, 0.07), Vector3(0.0, 1.3, 0.66), DARK)
	d._box(Vector3(0.92, 0.28, 0.1), Vector3(0.0, 1.3, 0.66), CREAM)
	d._fish(Vector3(0.0, 1.24, 0.74), 0.42, PI * 0.5, RED)
	return d._b


## Net Loft extras: a mending table and floats; level 2 doubles the shop.
static func net_loft(level: int) -> WorldBatch:
	var d := RoomDecor.new()
	d._b = WorldBatch.new()
	if level < 2:
		d._table(Vector3(0.55, 0.05, 0.75), 1.0, 0.5, LIGHT, DARK)
		d._box(Vector3(0.7, 0.05, 0.36), Vector3(0.55, 0.92, 0.75), GREEN)
		d._cyl(0.05, 0.05, 0.16, Vector3(0.9, 0.98, 0.7), CREAM, Vector3.ZERO, 7)
		d._b.coil(Vector3(-0.5, 0.08, 0.9), 0.24, HarborArt.ROPE)
		return d._b
	# A striped roof with a vane: the upgrade shows from the pier, not only from inside
	for side: float in [-1.0, 1.0]:
		for z: float in [-1.16, -0.39, 0.39, 1.16]:
			d._box(Vector3(1.6, 0.05, 0.38), Vector3(side * 0.7, 2.62, z), CREAM, Vector3(0, 0, -29.7 * side))
	d._b.post(Vector3(0, 2.95, 0.0), 0.025, 0.62, HarborArt.IRON)
	d._fish(Vector3(0.0, 3.5, 0.0), 0.6, 0.6, BRASS)
	# Shelf wall with tackle boxes, a proper bench, a pot stack and lamps
	d._box(Vector3(2.0, 0.07, 0.34), Vector3(0.0, 0.95, -1.18), LIGHT)
	d._box(Vector3(2.0, 0.07, 0.34), Vector3(0.0, 1.5, -1.18), LIGHT)
	for i in 5:
		d._box(Vector3(0.28, 0.22, 0.24), Vector3(-0.76 + 0.38 * float(i), 1.1, -1.18), [RED, OCHRE, FROST_BLUE, GREEN, CREAM][i])
		d._ball(0.22, Vector3(-0.76 + 0.38 * float(i), 1.65, -1.18), [BRASS, FROST_BLUE, RED, CREAM, OCHRE][i])
	d._table(Vector3(0.62, 0.05, 1.0), 0.9, 0.46, MAHOGANY, DARK)
	d._box(Vector3(0.6, 0.05, 0.32), Vector3(0.62, 0.92, 1.0), GREEN)
	for i in 2:
		var y := 0.24 + 0.34 * float(i)
		d._box(Vector3(0.5, 0.05, 0.42), Vector3(-0.45, y - 0.15, 0.85), WOOD)
		d._box(Vector3(0.5, 0.05, 0.42), Vector3(-0.45, y + 0.14, 0.85), WOOD)
		for sx: float in [-0.22, 0.0, 0.22]:
			for sz: float in [-0.18, 0.18]:
				d._box(Vector3(0.04, 0.28, 0.04), Vector3(-0.45 + sx, y, 0.85 + sz), HarborArt.ROPE)
	for z: float in [-0.6, 0.6]:
		d._box(Vector3(0.02, 0.4, 0.02), Vector3(0.0, 2.4, z), HarborArt.IRON)
		d._cyl(0.17, 0.06, 0.14, Vector3(0.0, 2.16, z), GREEN)
		d._glow(WorldBatch.GLOW_WARM, d._cyl.bind(0.1, 0.1, 0.04, Vector3(0.0, 2.09, z), LAMP_LIGHT))
	return d._b

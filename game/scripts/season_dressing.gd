class_name SeasonDressing
extends Node3D
## What people put out for the season (#116): flower tubs and pennants in spring,
## parasols and sunflowers in summer, pumpkins and corn in autumn with lanterns
## around the festival, a lit tree and string lights in winter. The land itself
## changes through SeasonPaint. Each season is built the first time it is shown
## and is one mesh plus at most one cloth.

const Ground := preload("res://scripts/skarra_ground.gd")
## The festival is on autumn day 15 (events.gd); the town dresses up before it.
const FESTIVAL_DAYS := Vector2i(10, 16)
const PENNANTS := {
	"spring": [Color(0.94, 0.62, 0.68), Color(0.96, 0.92, 0.82), Color(0.58, 0.74, 0.50), Color(0.97, 0.80, 0.38)],
	"summer": [Color(0.96, 0.92, 0.82), Color(0.28, 0.55, 0.66), Color(0.96, 0.92, 0.82), Color(0.94, 0.74, 0.28)],
	"festival": [Color(0.84, 0.36, 0.14), Color(0.95, 0.74, 0.30), Color(0.62, 0.20, 0.14), Color(0.94, 0.88, 0.76)],
}
const PETALS: Array[Color] = [Color(0.94, 0.52, 0.62), Color(0.97, 0.82, 0.34), Color(0.95, 0.93, 0.88), Color(0.64, 0.54, 0.84)]
const LEAF := Color(0.30, 0.50, 0.26)
const PUMPKIN := Color(0.90, 0.42, 0.10)
const STRAW := Color(0.86, 0.68, 0.32)
const SPRUCE := Color(0.13, 0.32, 0.22)
const SNOW := Color(0.90, 0.93, 0.97)

## Where things go in each harbor.
## lines: [from, to, sag, ground height of its own posts or -1 when it hangs on lamps].
## spots: open ground, the first is the best seen. posts: lamp posts to decorate.
const PLACES := {
	"skarra": {
		"lines": [
			[Vector3(-5.1, 3.28, 4.0), Vector3(0.9, 3.28, 4.0), 0.34, -1.0],
			[Vector3(0.9, 3.28, 4.0), Vector3(4.6, 3.28, 2.6), 0.24, -1.0],
			[Vector3(-2.1, 3.5, -9.9), Vector3(0.9, 3.5, -9.9), 0.2, -1.0],
			[Vector3(4.9, 3.5, -9.0), Vector3(8.1, 3.5, -9.0), 0.24, 1.1],
		],
		# Ropes the town keeps up all year: lights and lanterns hang on them too.
		"ropes": [[Vector3(-2.6, 3.25, -10.8), Vector3(1.8, 3.25, -10.8), 0.24], [Vector3(-2.2, 4.35, -14.2), Vector3(2.2, 4.35, -14.2), 0.24]],
		"spots": [Vector3(-2.7, 3.05, -16.2), Vector3(5.3, 1.15, -9.1), Vector3(7.7, 1.15, -9.1), Vector3(-6.4, 1.15, -9.1), Vector3(-9.6, 1.15, -9.1),
			Vector3(6.5, 1.15, -9.1), Vector3(0.8, 4.25, -18.9), Vector3(13.4, 1.15, -9.4)],
		"posts": [Vector3(-5.1, 0.9, 4.0), Vector3(0.9, 0.9, 4.0), Vector3(4.6, 0.9, 2.6), Vector3(5.6, 0.8, 4.7), Vector3(-2.1, 1.15, -9.9), Vector3(0.9, 1.15, -9.9), Vector3(0.6, 3.05, -16.5)],
	},
	"saltbridge": {
		"lines": [
			[Vector3(-8.7, 3.3, -9.6), Vector3(-4.6, 3.3, -9.6), 0.3, -1.0],
			[Vector3(-4.6, 3.3, -9.6), Vector3(0.5, 3.3, -9.6), 0.34, -1.0],
		],
		"spots": [Vector3(8.8, 1.0, -7.9), Vector3(11.7, 1.0, -7.9), Vector3(14.6, 1.0, -7.6), Vector3(-2.4, 1.0, -9.7), Vector3(-9.0, 1.0, -6.0)],
		"posts": [Vector3(-8.7, 1.0, -9.6), Vector3(-4.6, 1.0, -9.6), Vector3(0.5, 1.0, -9.6), Vector3(11.7, 1.0, -4.9), Vector3(-9.1, 1.0, -4.8), Vector3(-9.1, 1.0, -1.0)],
	},
	"kestrel_rock": {
		"lines": [
			[Vector3(-4.4, 5.1, -7.75), Vector3(2.35, 5.1, -5.95), 0.4, 2.6],
		],
		"spots": [Vector3(0.9, 2.6, -6.9), Vector3(-5.2, 2.6, -7.2), Vector3(-2.4, 2.6, -7.7)],
		"hook": 0.85, # lower lamps than in the towns
		"posts": [Vector3(-7.25, 1.0, 1.35), Vector3(5.55, 0.8, 7.15), Vector3(7.35, 1.0, 2.35)],
	},
}

var _place: Dictionary = {}
var _on_skarra: bool = false
var _tod: TimeOfDay
var _groups: Dictionary = {}
var _cloth: Array[ShaderMaterial] = []
var _shown: Array[String] = []


func setup(harbor_id: String, time_of_day: TimeOfDay) -> void:
	name = "SeasonDressing"
	_place = PLACES[harbor_id]
	_on_skarra = harbor_id == "skarra"
	_tod = time_of_day


static func is_festival_time(season: String, day: int) -> bool:
	return season == "autumn" and day >= FESTIVAL_DAYS.x and day <= FESTIVAL_DAYS.y


func sync(season: String, day: int) -> void:
	_shown.assign([season])
	if is_festival_time(season, day):
		_shown.append("festival")
	for part in _shown:
		if not _groups.has(part):
			_groups[part] = _build(part)
	for part: String in _groups:
		(_groups[part] as Node3D).visible = part in _shown


## What is on display now: the season, and "festival" around the festival.
func shown() -> Array[String]:
	return _shown


func set_weather_wind(wind: Vector2) -> void:
	for m in _cloth:
		m.set_shader_parameter("wind_strength", clampf(wind.length(), 0.2, 3.5))
		m.set_shader_parameter("wind_dir", wind.normalized() if wind.length_squared() > 0.001 else Vector2.RIGHT)


func _build(part: String) -> Node3D:
	var group := Node3D.new()
	group.name = part.capitalize()
	add_child(group)
	var b := WorldBatch.new()
	var c := WorldBatch.new()
	call("_put_" + part, b, c)
	var paint := WorldBatch.glow_material(0.2)
	group.add_child(b.node("Things", paint, false))
	if _tod != null:
		_tod.register_glow_material(paint, 0.35, 2.4)
	if not c.is_empty():
		var cloth := WorldBatch.cloth_material()
		_cloth.append(cloth)
		group.add_child(c.node("Cloth", cloth, false))
	return group


# ---------------------------------------------------------------- seasons ----

func _put_spring(b: WorldBatch, c: WorldBatch) -> void:
	_pennants(b, c, PENNANTS["spring"])
	var spots := _spots()
	for i in spots.size():
		_tub(b, spots[i], i)
	for i in _posts().size():
		_basket(b, _posts()[i], i)


func _put_summer(b: WorldBatch, c: WorldBatch) -> void:
	_pennants(b, c, PENNANTS["summer"])
	var spots := _spots()
	var cols: Array[Color] = [HarborArt.SHED_RED, HarborArt.SHED_SLATE, HarborArt.SHED_OCHRE]
	for i in spots.size():
		if i % 2 == 0:
			_parasol(b, spots[i], cols[(i / 2) % cols.size()])
		else:
			_sunflowers(b, spots[i], i)
	for p in _posts():
		var top := p + Vector3(-0.05, float(_place.get("hook", 1.5)) + 0.42, 0.0)
		b.beam(top, top + Vector3.LEFT * 0.46, 0.03, HarborArt.TIMBER)
		c.cloth(top + Vector3.LEFT * 0.42, top + Vector3.LEFT * 0.06, 0.78, Color(0.28, 0.55, 0.66), 1.0, HarborArt.CREAM, 6)


func _put_autumn(b: WorldBatch, _c: WorldBatch) -> void:
	var spots := _spots()
	for i in spots.size():
		if i % 2 == 0:
			_pumpkins(b, spots[i], i)
		else:
			_sheaf(b, spots[i] + Vector3(0.0, 0.0, -0.1), 1.0)
			_pumpkin(b, spots[i] + Vector3(0.42, 0.0, 0.22), 0.17)
	for p in _posts():
		_sheaf(b, p + Vector3(-0.16, 0.0, 0.0), 0.62)


## Lanterns between the lamps for the days around the festival.
func _put_festival(b: WorldBatch, c: WorldBatch) -> void:
	_pennants(b, c, PENNANTS["festival"])
	for line: Array in _place["lines"] + _place.get("ropes", []):
		var n := maxi(2, int((line[0] as Vector3).distance_to(line[1]) / 1.5))
		for i in n:
			var p := WorldBatch.sag_point(line[0], line[1], line[2], (float(i) + 0.5) / float(n))
			b.beam(p, p + Vector3.DOWN * 0.14, 0.02, HarborArt.TIMBER_DARK)
			b.glow(WorldBatch.GLOW_WARM)
			b.blob(Vector3(0.13, 0.15, 0.13), Transform3D(Basis.IDENTITY, p + Vector3.DOWN * 0.28), Color(0.95, 0.52, 0.20) if i % 2 == 0 else Color(0.97, 0.80, 0.44), 8, 5)
			b.glow(WorldBatch.GLOW_NONE)


func _put_winter(b: WorldBatch, _c: WorldBatch) -> void:
	for line: Array in _place["lines"]:
		_posts_of(b, line)
		var a: Vector3 = line[0]
		var z: Vector3 = line[1]
		b.rope(a, z, line[2], Color(0.14, 0.20, 0.18), 0.022, 10)
		_bulbs(b, a, z, line[2], int(a.distance_to(z) / 0.42))
	for line: Array in _place.get("ropes", []):
		_bulbs(b, line[0], line[1], line[2], int((line[0] as Vector3).distance_to(line[1]) / 0.42))
	var spots := _spots()
	_lit_tree(b, spots[0], 1.0)
	for i in range(1, spots.size()):
		if i == 1:
			_snowman(b, spots[i])
		else:
			_snow_pile(b, spots[i], i)
	for p in _posts():
		_wreath(b, p + Vector3(0.0, float(_place.get("hook", 1.5)), 0.1), 0.2)


# ----------------------------------------------------------------- pieces ----

func _spots() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p: Vector3 in _place["spots"]:
		out.append(Vector3(p.x, Ground.surface_at(p.x, p.z), p.z) if _on_skarra else p)
	return out


func _posts() -> Array[Vector3]:
	var out: Array[Vector3] = []
	out.assign(_place["posts"])
	return out


func _posts_of(b: WorldBatch, line: Array) -> void:
	var ground: float = line[3]
	if ground < 0.0:
		return
	for end: Vector3 in [line[0], line[1]]:
		b.post(Vector3(end.x, ground - 0.1, end.z), 0.045, end.y - ground + 0.16, HarborArt.TIMBER_DARK, 6)


func _pennants(b: WorldBatch, c: WorldBatch, cols: Array) -> void:
	for line: Array in _place["lines"]:
		_posts_of(b, line)
		var a: Vector3 = line[0]
		var z: Vector3 = line[1]
		b.rope(a, z, line[2], HarborArt.ROPE, 0.025, 8)
		var n := int(a.distance_to(z) / 0.48)
		for i in n:
			var t := (float(i) + 0.5) / float(n)
			var half := 0.13 / a.distance_to(z)
			c.cloth(WorldBatch.sag_point(a, z, line[2], t - half), WorldBatch.sag_point(a, z, line[2], t + half), 0.30, cols[i % cols.size()], 0.0)


func _bulbs(b: WorldBatch, a: Vector3, z: Vector3, sag: float, n: int) -> void:
	b.glow(WorldBatch.GLOW_WARM)
	for i in n:
		var p := WorldBatch.sag_point(a, z, sag, (float(i) + 0.5) / float(n))
		b.blob(Vector3(0.05, 0.065, 0.05), Transform3D(Basis.IDENTITY, p + Vector3.DOWN * 0.06), Color(1.0, 0.86, 0.56), 5, 3)
	b.glow(WorldBatch.GLOW_NONE)


## Half barrel full of flowers.
func _tub(b: WorldBatch, p: Vector3, seed_i: int) -> void:
	b.cyl(0.28, 0.34, 0.34, Transform3D(Basis.IDENTITY, p), HarborArt.TIMBER, 9)
	b.cyl(0.335, 0.345, 0.05, Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.24), HarborArt.IRON, 9)
	b.blob(Vector3(0.32, 0.17, 0.32), Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.38), LEAF, 8, 4)
	for k in 11:
		var turn := float(k) * 2.4
		var r := 0.29 * sqrt(float(k) / 11.0)
		_flower(b, p + Vector3(cos(turn) * r, 0.58 - r * 0.35, sin(turn) * r), PETALS[(k + seed_i) % 4], 0.075)


## Hanging basket on a lamp post.
func _basket(b: WorldBatch, post: Vector3, seed_i: int) -> void:
	var hook: float = _place.get("hook", 1.5)
	var p := post + Vector3(-0.26, hook + 0.12, 0.0)
	b.beam(post + Vector3(0.0, hook + 0.48, 0.0), p + Vector3(0.0, 0.36, 0.0), 0.03, HarborArt.IRON)
	b.beam(p + Vector3(0.0, 0.36, 0.0), p, 0.018, HarborArt.IRON)
	b.cyl(0.07, 0.17, 0.15, Transform3D(Basis.IDENTITY, p + Vector3.DOWN * 0.13), HarborArt.TIMBER, 7)
	b.blob(Vector3(0.19, 0.11, 0.19), Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.04), LEAF, 7, 4)
	for k in 6:
		_flower(b, p + Vector3(cos(float(k) * 1.05) * 0.15, 0.08, sin(float(k) * 1.05) * 0.15), PETALS[(k + seed_i) % 4], 0.06)


func _flower(b: WorldBatch, p: Vector3, col: Color, r: float) -> void:
	b.blob(Vector3(r, r * 0.62, r), Transform3D(Basis.IDENTITY, p), col, 6, 3)


## Striped parasol over a round table.
func _parasol(b: WorldBatch, p: Vector3, col: Color) -> void:
	b.post(p, 0.035, 1.95, HarborArt.CREAM, 6)
	b.cyl(0.34, 0.34, 0.05, Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.56), HarborArt.TIMBER_LIGHT, 10)
	var top := p + Vector3.UP * 2.05
	for k in 10:
		var a0 := TAU * float(k) / 10.0
		var a1 := TAU * float(k + 1) / 10.0
		var e0 := p + Vector3(cos(a0) * 0.86, 1.64, sin(a0) * 0.86)
		var e1 := p + Vector3(cos(a1) * 0.86, 1.64, sin(a1) * 0.86)
		var tone := col if k % 2 == 0 else HarborArt.CREAM
		b.tri(top, e1, e0, tone)
		b.tri(top + Vector3.DOWN * 0.03, e0, e1, tone.darkened(0.25))
		b.quad(e1, e0, e0 + Vector3.DOWN * 0.12, e1 + Vector3.DOWN * 0.12, tone)
	for s: float in [-0.48, 0.48]:
		b.cyl(0.14, 0.16, 0.3, Transform3D(Basis.IDENTITY, p + Vector3(s, 0.0, 0.18)), HarborArt.TIMBER, 7)


func _sunflowers(b: WorldBatch, p: Vector3, seed_i: int) -> void:
	b.box(Vector3(0.9, 0.26, 0.36), Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.13), HarborArt.TIMBER)
	for k in 4:
		var foot := p + Vector3(-0.33 + 0.22 * float(k), 0.24, 0.05 * float(k % 2))
		var h := 0.72 + 0.15 * float((k * 3 + seed_i) % 4)
		b.pipe(foot, foot + Vector3.UP * h, 0.022, LEAF, 5)
		b.blob(Vector3(0.12, 0.03, 0.06), Transform3D(Basis(Vector3.BACK, 0.5), foot + Vector3(0.09, h * 0.5, 0.0)), LEAF, 5, 3)
		# The heads face the sun, a little up.
		var head := Transform3D(Basis(Vector3.RIGHT, 1.1) * Basis(Vector3.BACK, -0.3), foot + Vector3(0.0, h, 0.04))
		b.cyl(0.17, 0.15, 0.03, head, Color(0.97, 0.74, 0.16), 9)
		b.cyl(0.085, 0.07, 0.03, head.translated_local(Vector3.UP * 0.03), Color(0.36, 0.22, 0.12), 8)


func _pumpkin(b: WorldBatch, p: Vector3, r: float) -> void:
	var col := PUMPKIN.lerp(Color(0.94, 0.62, 0.22), fposmod(p.x * 3.7 + p.z * 1.9, 1.0) * 0.6)
	for k in 5:
		var a := TAU * float(k) / 5.0
		b.blob(Vector3(r * 0.66, r * 0.72, r * 0.66), Transform3D(Basis.IDENTITY, p + Vector3(cos(a) * r * 0.42, r * 0.68, sin(a) * r * 0.42)), col, 7, 4)
	b.cyl(0.03, 0.02, r * 0.5, Transform3D(Basis(Vector3.BACK, 0.25), p + Vector3.UP * r * 1.2), Color(0.34, 0.40, 0.18), 5)


func _pumpkins(b: WorldBatch, p: Vector3, seed_i: int) -> void:
	b.box(Vector3(0.62, 0.34, 0.42), Transform3D(Basis(Vector3.UP, 0.2), p + Vector3(-0.2, 0.17, -0.1)), HarborArt.TIMBER_LIGHT)
	_pumpkin(b, p + Vector3(-0.2, 0.34, -0.1), 0.24)
	_pumpkin(b, p + Vector3(0.36, 0.0, 0.0), 0.27)
	_pumpkin(b, p + Vector3(0.06, 0.0, 0.3), 0.16 + 0.03 * float(seed_i % 3))


## Bound corn stalks, wide at the foot and the tassels.
func _sheaf(b: WorldBatch, p: Vector3, s: float) -> void:
	for k in 9:
		var a := TAU * float(k) / 9.0
		var out := Vector3(cos(a), 0.0, sin(a))
		var waist := p + Vector3.UP * 0.72 * s + out * 0.05 * s
		b.beam(p + out * 0.2 * s, waist, 0.05 * s, STRAW.darkened(0.08 * float(k % 3)))
		b.beam(waist, p + Vector3.UP * (1.28 + 0.08 * float(k % 2)) * s + out * 0.2 * s, 0.06 * s, STRAW.lightened(0.10 * float(k % 2)))
	b.cyl(0.09 * s, 0.09 * s, 0.08 * s, Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.68 * s), HarborArt.SHED_RED, 8)


## The midwinter spruce of the town, with lights all the way up.
func _lit_tree(b: WorldBatch, p: Vector3, s: float) -> void:
	b.cyl(0.10 * s, 0.09 * s, 0.4 * s, Transform3D(Basis.IDENTITY, p), HarborArt.TIMBER_DARK, 7)
	var tiers: Array = [[0.34, 0.78, 0.95], [0.92, 0.62, 0.85], [1.46, 0.46, 0.75], [1.94, 0.31, 0.66]]
	for t: Array in tiers:
		var foot := p + Vector3.UP * float(t[0]) * s
		var r := float(t[1]) * s
		b.cyl(r, 0.03, float(t[2]) * s, Transform3D(Basis(Vector3.UP, r), foot), SPRUCE, 10)
		b.cyl(r * 0.52, 0.02, float(t[2]) * 0.52 * s, Transform3D(Basis(Vector3.UP, r), foot + Vector3.UP * float(t[2]) * 0.52 * s), SNOW, 10)
		b.glow(WorldBatch.GLOW_WARM)
		for k in 8:
			var a := TAU * (float(k) + r) / 8.0
			b.blob(Vector3.ONE * 0.055 * s, Transform3D(Basis.IDENTITY, foot + Vector3(cos(a) * r * 0.92, 0.09 * s, sin(a) * r * 0.92)), Color(1.0, 0.82, 0.46), 5, 3)
		b.glow(WorldBatch.GLOW_NONE)
	b.glow(WorldBatch.GLOW_WARM)
	b.blob(Vector3(0.13, 0.17, 0.13) * s, Transform3D(Basis.IDENTITY, p + Vector3.UP * 2.68 * s), Color(1.0, 0.84, 0.40), 4, 2)
	b.glow(WorldBatch.GLOW_NONE)


func _snowman(b: WorldBatch, p: Vector3) -> void:
	for ball: Array in [[0.24, 0.30], [0.66, 0.22], [0.99, 0.16]]:
		var r: float = ball[1]
		b.blob(Vector3(r, r * 0.92, r), Transform3D(Basis.IDENTITY, p + Vector3.UP * float(ball[0])), SNOW, 10, 6)
	b.cyl(0.18, 0.18, 0.07, Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.80), HarborArt.SHED_RED, 9)
	b.cyl(0.2, 0.2, 0.03, Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.12), HarborArt.IRON, 9)
	b.cyl(0.13, 0.12, 0.17, Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.14), HarborArt.IRON, 9)
	var front := Vector3(0.45, 0.0, 0.89)
	b.beam(p + Vector3.UP * 0.99 + front * 0.13, p + Vector3.UP * 0.97 + front * 0.32, 0.045, Color(0.92, 0.46, 0.14))
	for s: float in [-0.065, 0.065]:
		b.blob(Vector3.ONE * 0.024, Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.04 + front * 0.145 + Vector3(front.z, 0.0, -front.x) * s), HarborArt.IRON, 5, 3)
	for s: float in [-1.0, 1.0]:
		var side := Vector3(front.z, 0.0, -front.x) * s
		b.beam(p + Vector3.UP * 0.70 + side * 0.18, p + Vector3.UP * 0.92 + side * 0.52, 0.03, HarborArt.TIMBER_DARK)


func _snow_pile(b: WorldBatch, p: Vector3, seed_i: int) -> void:
	b.blob(Vector3(0.52, 0.30, 0.40), Transform3D(Basis(Vector3.UP, float(seed_i)), p), SNOW, 9, 5)
	b.blob(Vector3(0.32, 0.22, 0.30), Transform3D(Basis.IDENTITY, p + Vector3(0.36, 0.0, 0.16)), SNOW, 8, 4)
	if seed_i % 2 == 0:
		# The shovel someone left in it.
		b.beam(p + Vector3(-0.08, 0.1, 0.0), p + Vector3(-0.30, 0.98, -0.06), 0.035, HarborArt.TIMBER_LIGHT)
		b.beam(p + Vector3(-0.40, 0.98, -0.06), p + Vector3(-0.20, 1.0, -0.06), 0.04, HarborArt.TIMBER)


func _wreath(b: WorldBatch, p: Vector3, r: float) -> void:
	for k in 10:
		var a := TAU * float(k) / 10.0
		b.blob(Vector3.ONE * r * 0.36, Transform3D(Basis.IDENTITY, p + Vector3(cos(a) * r, sin(a) * r, 0.0)), SPRUCE.lightened(0.06 * float(k % 2)), 6, 4)
		if k % 3 == 0:
			b.blob(Vector3.ONE * 0.03, Transform3D(Basis.IDENTITY, p + Vector3(cos(a) * r, sin(a) * r, r * 0.36)), HarborArt.SHED_RED, 5, 3)
	b.box(Vector3(0.16, 0.09, 0.05), Transform3D(Basis.IDENTITY, p + Vector3(0.0, -r, r * 0.34)), HarborArt.SHED_RED)

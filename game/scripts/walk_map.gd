class_name WalkMap
extends RefCounted
## Where feet can go on Skarra Isle (#306): the pier decks and the island in one
## 0.25 m grid, with routes that prefer the footpaths. The player and the
## townsfolk share it. Plain data, no nodes.

const Ground := preload("res://scripts/skarra_ground.gd")
const CELL := 0.25
const AREA := Rect2(-20.0, -24.0, 40.0, 32.0)
const MAX_STEP := 0.45 # a higher ledge between two cells is a wall
const DRY := 0.24 # ground lower than this is wet
const BODY := 0.12 # room kept between a body and a house
const LIGHTHOUSE_RADIUS := 1.45

var cols: int = int(AREA.size.x / CELL)
var rows: int = int(AREA.size.y / CELL)

var _height := PackedFloat32Array() # -99 where there is no floor
var _ground_open := PackedByteArray() # 1 where one can stand before rooms are built
var _astar := AStarGrid2D.new()
var _rooms: Array[Rect2] = []
var _decks: Array[Dictionary] = [] # {rect, height: Callable(z)}


## decks: the pier zones of HarborDiorama, which lie above the terrain.
func build(decks: Array[Dictionary], deck_y: Callable) -> void:
	_decks.clear()
	for d in decks:
		_decks.append({"rect": d["rect"], "kind": str(d["kind"])})
	_height.resize(cols * rows)
	_ground_open.resize(cols * rows)
	for j in rows:
		for i in cols:
			var p := _center(i, j)
			var y := _deck_height(p, deck_y)
			if y < -50.0:
				y = Ground.walk_height(p.x, p.y)
				if y < DRY:
					y = -99.0
			_height[j * cols + i] = y
	_astar.region = Rect2i(0, 0, cols, rows)
	_astar.cell_size = Vector2(CELL, CELL)
	_astar.offset = AREA.position + Vector2(CELL, CELL) * 0.5
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()
	_ground_open.fill(0)
	for j in range(1, rows - 1):
		for i in range(1, cols - 1):
			if _height[j * cols + i] < -50.0:
				continue
			var p := _center(i, j)
			var on_way := _way_at(p) < 0.05 or _deck_height(p, deck_y) > -50.0
			_ground_open[j * cols + i] = 1 if _is_level(i, j, on_way) else 0
			_astar.set_point_weight_scale(Vector2i(i, j), 1.0 if on_way else 2.2)
	for r: Rect2 in Ground.BUILDINGS:
		_close(r.grow(BODY))
	var tower := Rect2(Ground.LIGHTHOUSE, Vector2.ZERO).grow(LIGHTHOUSE_RADIUS)
	_close(tower)
	_rooms = [AREA]
	set_rooms([])


## Rooms standing on the plots; called again whenever one is built.
func set_rooms(rooms: Array[Rect2]) -> void:
	for old in _rooms:
		var cells := _cells_in(old)
		for j in range(cells.position.y, cells.end.y):
			for i in range(cells.position.x, cells.end.x):
				_astar.set_point_solid(Vector2i(i, j), _ground_open[j * cols + i] == 0)
	_rooms = rooms.duplicate()
	for r in _rooms:
		_astar.fill_solid_region(_cells_in(r))


func _close(r: Rect2) -> void:
	var cells := _cells_in(r)
	for j in range(cells.position.y, cells.end.y):
		for i in range(cells.position.x, cells.end.x):
			_ground_open[j * cols + i] = 0


## The cells whose middle lies in a rectangle.
func _cells_in(r: Rect2) -> Rect2i:
	var a := Vector2i(((r.position - AREA.position) / CELL).round())
	var b := Vector2i(((r.end - AREA.position) / CELL).round())
	return Rect2i(a, b - a).intersection(Rect2i(0, 0, cols, rows))


## Metres to the nearest footpath or stair.
func _way_at(p: Vector2) -> float:
	return -1.0 if Ground.stair_distance(p.x, p.y) < 0.0 else Ground.path_near(p.x, p.y)


func is_built() -> bool:
	return not _height.is_empty()


func can_stand(x: float, z: float) -> bool:
	var id := _cell(x, z)
	return _astar.is_in_boundsv(id) and not _astar.is_point_solid(id)


## Floor height, or -99 off the map.
func floor_at(x: float, z: float) -> float:
	var id := _cell(x, z)
	if not _astar.is_in_boundsv(id):
		return -99.0
	# On a deck the cell is exact; on the ground feet follow the drawn surface.
	var y := _height[id.y * cols + id.x]
	for d in _decks:
		if (d["rect"] as Rect2).has_point(Vector2(x, z)):
			return y
	return Ground.walk_height(x, z) if y > -50.0 else y


## How high something stands in the way at a point: a house, a room or the ground itself.
func obstacle_at(x: float, z: float) -> float:
	var p := Vector2(x, z)
	for r: Rect2 in Ground.BUILDINGS:
		if r.grow(0.25).has_point(p): # the eaves
			return Ground.surface_at(x, z) + 3.4
	for r in _rooms:
		if r.has_point(p):
			return 3.0
	if p.distance_to(Ground.LIGHTHOUSE) < LIGHTHOUSE_RADIUS:
		return 8.0
	return floor_at(x, z)


## The nearest place to stand within reach metres of a point, or Vector2.INF.
func nearest_stand(x: float, z: float, reach: float = 3.0) -> Vector2:
	if can_stand(x, z):
		return Vector2(x, z)
	var from := _cell(x, z)
	var best := Vector2.INF
	var best_d := reach
	var n := ceili(reach / CELL)
	for dj in range(-n, n + 1):
		for di in range(-n, n + 1):
			var id := from + Vector2i(di, dj)
			if not _astar.is_in_boundsv(id) or _astar.is_point_solid(id):
				continue
			var p := _center(id.x, id.y)
			var d := p.distance_to(Vector2(x, z))
			if d < best_d:
				best_d = d
				best = p
	return best


## Way points from one place to another, corners cut short; empty when there is no way.
func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := nearest_stand(from.x, from.y)
	var b := nearest_stand(to.x, to.y)
	if a == Vector2.INF or b == Vector2.INF:
		return PackedVector2Array()
	var raw := _astar.get_point_path(_cell(a.x, a.y), _cell(b.x, b.y))
	if raw.is_empty():
		return raw
	var out := PackedVector2Array()
	var at := 0
	while at < raw.size() - 1:
		var next := at + 1
		for k in range(mini(at + 24, raw.size() - 1), at + 1, -1):
			if _is_clear(raw[at], raw[k], _way_cost(raw, at, k)):
				next = k
				break
		out.append(raw[next])
		at = next
	if out.is_empty():
		out.append(b)
	else:
		out[out.size() - 1] = b
	return out


## A straight line that crosses nothing solid and no dearer ground than the way it replaces.
func _is_clear(a: Vector2, b: Vector2, worst: float) -> bool:
	var steps := ceili(a.distance_to(b) / (CELL * 0.5))
	for s in range(1, steps):
		var p := a.lerp(b, float(s) / float(steps))
		var id := _cell(p.x, p.y)
		if _astar.is_point_solid(id) or _astar.get_point_weight_scale(id) > worst:
			return false
	return true


func _way_cost(raw: PackedVector2Array, a: int, b: int) -> float:
	var worst := 1.0
	for k in range(a, b + 1):
		worst = maxf(worst, _astar.get_point_weight_scale(_cell(raw[k].x, raw[k].y)))
	return worst


## No ledge beside this cell. Stairs and paths may be steep.
func _is_level(i: int, j: int, on_way: bool) -> bool:
	if on_way:
		return true
	var at := j * cols + i
	var y := _height[at]
	for near: int in [at + 1, at - 1, at + cols, at - cols]:
		if _height[near] > -50.0 and absf(_height[near] - y) > MAX_STEP:
			return false
	return true


func _deck_height(p: Vector2, deck_y: Callable) -> float:
	for d in _decks:
		if (d["rect"] as Rect2).has_point(p):
			return float(deck_y.call(str(d["kind"]), p.y))
	return -99.0


func _center(i: int, j: int) -> Vector2:
	return AREA.position + Vector2(i + 0.5, j + 0.5) * CELL


func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(((Vector2(x, z) - AREA.position) / CELL).floor())

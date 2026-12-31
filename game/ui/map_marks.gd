class_name MapMarks
extends RefCounted
## The round marks of the harbor maps (places and people), painted once each onto
## one shared sheet. Drawn as pieces of the same picture they reach the GPU as one
## draw call; as circles and lines they took about 140, a third of the web budget.

const CELL := 64 # pixels for 32 units, so a mark stays sharp on a 1440p screen
const SCALE := 2.0
const COLUMNS := 12
const ROWS := 8
const PLACE_RADIUS := 11.0
const PERSON_RADIUS := 9.0
const PAPER := Color("#FFFEF8")
const INK := Color("#1C2B30")
const TEAL := Color("#2B6F7C")
const CENTER := Vector2(CELL, CELL) * 0.5

static var _sheet: Image
static var _texture: ImageTexture
static var _cells: Dictionary = {} # key -> number of the cell


## Called by App.clear_caches().
static func clear_cache() -> void:
	_sheet = null
	_texture = null
	_cells.clear()


## Paints what is missing before anything is drawn: the sheet changes only then.
static func prepare(places: Array[Dictionary], people: Array[Dictionary], picked: String) -> void:
	var fresh := false
	for place in places:
		var key := place_key(place, picked)
		if not _cells.has(key):
			_add(key, _paint_place(str(place["icon"]), bool(place["seen"]), str(place["id"]) == picked))
			fresh = true
	for person in people:
		var key := person_key(person)
		if not _cells.has(key):
			_add(key, _paint_person(str(person["picture"]), str(person["mark"]) != ""))
			fresh = true
	if fresh:
		_texture.update(_sheet)


static func place_key(place: Dictionary, picked: String) -> String:
	return "%s|%s|%s" % [place["icon"], place["seen"], str(place["id"]) == picked]


static func person_key(person: Dictionary) -> String:
	return "%s|%s" % [person["picture"], str(person["mark"]) != ""]


## `size_by`: 1 for the big map, less for the minimap.
static func draw(on: CanvasItem, key: String, at: Vector2, size_by: float) -> void:
	var cell := int(_cells.get(key, -1))
	if cell < 0:
		return
	var room := Vector2(CELL, CELL)
	var side := room / SCALE * size_by
	@warning_ignore("integer_division")
	var from := Vector2(cell % COLUMNS, cell / COLUMNS) * room
	on.draw_texture_rect_region(_texture, Rect2(at - side * 0.5, side), Rect2(from, room))


static func _add(key: String, mark: Image) -> void:
	if _sheet == null:
		_sheet = Image.create_empty(CELL * COLUMNS, CELL * ROWS, false, Image.FORMAT_RGBA8)
		_texture = ImageTexture.create_from_image(_sheet)
	if _cells.size() >= COLUMNS * ROWS: # never in one harbor; start over rather than stop
		_cells.clear()
	var cell := _cells.size()
	_cells[key] = cell
	@warning_ignore("integer_division")
	_sheet.blit_rect(mark, Rect2i(0, 0, CELL, CELL), Vector2i(cell % COLUMNS, cell / COLUMNS) * CELL)


static func _blank() -> Image:
	return Image.create_empty(CELL, CELL, false, Image.FORMAT_RGBA8)


static func _paint_place(icon: String, seen: bool, picked: bool) -> Image:
	var img := _blank()
	var r := PLACE_RADIUS * SCALE
	_disc(img, CENTER + Vector2(0.0, 1.5) * SCALE, r, Color(INK, 0.35))
	_disc(img, CENTER, r, PAPER if seen else Color("#E4DCC8"))
	var ring := HarborKit.SELECT_YELLOW if picked else (TEAL if seen else Color(INK, 0.45))
	_disc(img, CENTER, r, ring, (2.0 if picked else 1.5) * SCALE)
	var half := int(r * 0.66)
	var pic := HudIcons.get_icon(icon).get_image()
	pic.clear_mipmaps()
	pic.resize(half * 2, half * 2, Image.INTERPOLATE_LANCZOS)
	if not seen:
		for y in half * 2:
			for x in half * 2:
				var c := pic.get_pixel(x, y)
				pic.set_pixel(x, y, Color(c, c.a * 0.4))
	@warning_ignore("integer_division")
	img.blend_rect(pic, Rect2i(0, 0, half * 2, half * 2), Vector2i(CELL / 2 - half, CELL / 2 - half))
	if not seen: # not been there yet
		_disc(img, CENTER + Vector2(r, -r) * 0.72, 4.4 * SCALE, PAPER)
		_disc(img, CENTER + Vector2(r, -r) * 0.72, 3.2 * SCALE, HarborKit.ORANGE_MAIN)
	return img


static func _paint_person(picture: String, marked: bool) -> Image:
	var img := _blank()
	var r := PERSON_RADIUS * SCALE
	_disc(img, CENTER, r + SCALE, Color("#EBDFC7"))
	var tex := load(picture) as Texture2D if ResourceLoader.exists(picture) else null
	if tex != null:
		var face := tex.get_image()
		if face.is_compressed():
			face.decompress()
		face.clear_mipmaps()
		face.convert(Image.FORMAT_RGBA8)
		var side := int(r * 2.0 / 0.76) # the circle shows the middle 76 % of the picture
		face.resize(side, side, Image.INTERPOLATE_LANCZOS)
		var cut := _blank()
		_disc(cut, CENTER, r, Color.WHITE)
		var framed := _blank()
		framed.blit_rect(face, Rect2i(0, 0, side, side), Vector2i(CENTER - Vector2(0.5, 0.42) * float(side)))
		img.blend_rect_mask(framed, cut, Rect2i(0, 0, CELL, CELL), Vector2i.ZERO)
	_disc(img, CENTER, r, Color("#8A6A45"), 1.5 * SCALE)
	if marked:
		var at := CENTER + Vector2(r, -r) * 0.75
		_disc(img, at, 5.8 * SCALE, HarborKit.ORANGE_MAIN)
		for i in 5: # the stroke of the "!"
			_disc(img, at + Vector2(0.0, lerpf(-2.6, 0.4, float(i) / 4.0)) * SCALE, 0.8 * SCALE, Color.WHITE)
		_disc(img, at + Vector2(0.0, 2.7) * SCALE, 0.9 * SCALE, Color.WHITE)
	return img


## A disc with soft edges, or only its rim when `line` is its width.
static func _disc(img: Image, at: Vector2, r: float, color: Color, line: float = 0.0) -> void:
	var out := r + line * 0.5
	var box := Rect2i(Vector2i((at - Vector2(out, out)).floor()) - Vector2i.ONE, Vector2i.ONE * (int(out * 2.0) + 4)).intersection(Rect2i(0, 0, CELL, CELL))
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(at)
			var cover := clampf(out + 0.5 - d, 0.0, 1.0)
			if line > 0.0:
				cover *= clampf(d - (r - line * 0.5) + 0.5, 0.0, 1.0)
			if cover > 0.0:
				img.set_pixel(x, y, img.get_pixel(x, y).blend(Color(color, color.a * cover)))

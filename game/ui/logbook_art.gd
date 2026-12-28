class_name LogbookArt
extends RefCounted
## Drawn parts of the Logbook (#272): the leather book with its curved pages and
## ribbon, the turning page, folded corners, and the drawings on a fish's pages.
## Shapes are drawn once from code; the paper and the watercolor wash are baked
## textures (tools/build_logbook_textures.gd). No shaders.

## The book's size. Its coordinates are used by everything on the pages.
const SIZE := Vector2(1232, 594)
const SPINE := 615.0
const LEFT_EDGE := 26.0
const RIGHT_EDGE := 1204.0
const PAPER := Color("#FDF4DE")
const LEATHER := Color("#6E4126")
const LEATHER_DARK := Color("#40250F")
const STITCH := Color("#D0A373")
const BRASS := Color("#DBA63C")
const PEN_RED := Color("#B4302A")
const FAINT := Color("#6A5F4C") ## Handwriting that is not chosen; still readable.
const PENCIL := Color(0.23, 0.25, 0.26, 0.30)
## The tint of the watercolor wash, by the water the fish lives in.
const WASH := {"shallow": Color("#A9E0DC"), "mid": Color("#93CDD0"), "deep": Color("#8FB6CE")}
const BANDS := {"shallow": Color("#5CB2C0"), "mid": Color("#2C7F92"), "deep": Color("#1F5470")}
const PAPER_TEX := "res://assets/logbook/paper.png"
const WASH_TEX := "res://assets/logbook/watercolor.png"


## The upper and lower edge of a page; `t` runs from its outer edge (0) to the fold (1).
static func page_top(t: float) -> float:
	return 13.0 - 4.0 * sin(PI * t) + 13.0 * pow(t, 12.0)


static func page_bottom(t: float) -> float:
	return 581.0 - 2.0 * sin(PI * t) + 8.0 * pow(t, 12.0)


## An ink stamp, a little crooked. Give it a plain Control as parent.
static func stamp(text: String, color: Color, px: int = 18) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "PageStamp"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PAPER, 0.82)
	sb.border_color = color
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 13.0
	sb.content_margin_right = 13.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 4.0
	panel.add_theme_stylebox_override("panel", sb)
	panel.rotation_degrees = -7.0
	panel.add_child(PaperKit.title(text, px, color))
	return panel


## The closed parts: cover, stitches, brass corners, page edges, both pages, ribbon.
class Book extends Control:
	var _pages: Array[ArrayMesh] = []
	var _paper: Texture2D

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		_paper = load(PAPER_TEX) as Texture2D
		_pages = [_page_mesh(LEFT_EDGE), _page_mesh(RIGHT_EDGE)]

	func _draw() -> void:
		var cover := StyleBoxFlat.new()
		cover.bg_color = LEATHER
		cover.border_color = LEATHER_DARK
		cover.set_border_width_all(2)
		cover.set_corner_radius_all(11)
		cover.shadow_color = Color(0, 0, 0, 0.30)
		cover.shadow_size = 9
		cover.shadow_offset = Vector2(0, 4)
		draw_style_box(cover, Rect2(Vector2.ZERO, SIZE))
		var seam := Rect2(Vector2.ZERO, SIZE).grow(-6.0)
		var ends := [seam.position, Vector2(seam.end.x, seam.position.y), seam.end, Vector2(seam.position.x, seam.end.y)]
		for i in 4:
			draw_dashed_line(ends[i], ends[(i + 1) % 4], STITCH, 1.6, 7.0)
		draw_rect(Rect2(SPINE - 18.0, 1.0, 36.0, SIZE.y - 2.0), LEATHER_DARK)
		for outer: float in [LEFT_EDGE, RIGHT_EDGE]:
			var away := -1.0 if outer < SPINE else 1.0
			for i in range(5, 0, -1): # the edges of the pages below
				draw_colored_polygon(_outline(outer + away * 1.9 * i, 0.9 * i), PAPER.darkened(0.24 if i % 2 == 1 else 0.07))
		for mesh in _pages:
			draw_mesh(mesh, _paper)
		_draw_brass()
		_draw_ribbon()

	func _outline(outer: float, drop: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in 25:
			var t := i / 24.0
			pts.append(Vector2(lerpf(outer, SPINE, t), LogbookArt.page_top(t) + drop))
		for i in range(24, -1, -1):
			var t := i / 24.0
			pts.append(Vector2(lerpf(outer, SPINE, t), LogbookArt.page_bottom(t) + drop))
		return pts

	## A page in narrow strips, darker toward the fold.
	func _page_mesh(outer: float) -> ArrayMesh:
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		var uvs := PackedVector2Array()
		var order := PackedInt32Array()
		var steps := 48
		for i in steps + 1:
			var t := float(i) / steps
			var shade := PAPER.lerp(Color("#8A6238"), 0.72 * pow(t, 11.0) + 0.05 * pow(1.0 - t, 20.0))
			for y: float in [LogbookArt.page_top(t), LogbookArt.page_bottom(t)]:
				var p := Vector2(lerpf(outer, SPINE, t), y)
				points.append(p)
				colors.append(shade)
				uvs.append(p / 512.0)
			if i < steps:
				var a := i * 2
				order.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = order
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh

	func _draw_brass() -> void:
		var reach := 40.0
		for corner: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2.ONE, Vector2(0, 1)]:
			var at := corner * SIZE
			var into := Vector2.ONE - corner * 2.0
			var shape := PackedVector2Array([at + into * Vector2(1, 6), at + into * Vector2(6, 1), at + into * Vector2(reach, 1)])
			for i in 9: # a hollow curve back to the side
				var a := PI * 0.5 * i / 8.0
				shape.append(at + into * (Vector2(reach, reach) - Vector2(sin(a), cos(a)) * (reach - 13.0)))
			shape.append(at + into * Vector2(1, reach))
			draw_colored_polygon(shape, BRASS)
			var rim := shape.duplicate()
			rim.append(shape[0])
			draw_polyline(rim, Color("#8A6019"), 1.5, true)
			draw_circle(at + into * Vector2(11, 11), 3.0, Color("#8A6019"), true, -1.0, true)

	func _draw_ribbon() -> void:
		var strip := PackedVector2Array([
			Vector2(SPINE - 4.0, 18.0), Vector2(SPINE + 4.0, 18.0), Vector2(SPINE + 5.0, 300.0), Vector2(SPINE + 7.5, 610.0),
			Vector2(SPINE, 601.0), Vector2(SPINE - 7.5, 610.0), Vector2(SPINE - 5.0, 300.0),
		])
		draw_colored_polygon(strip, PEN_RED)
		strip.append(strip[0])
		draw_polyline(strip, Color("#7A1C18"), 1.4, true)


## The page in the air while the book turns to another spread.
class TurningPage extends Control:
	var forward := true
	var turn := 0.0:
		set(value):
			turn = value
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var swing := PI * (turn if forward else 1.0 - turn)
		var reach := cos(swing) * (RIGHT_EDGE - SPINE)
		var lift := sin(swing)
		var steps := 10
		for i in steps:
			var pts := PackedVector2Array()
			var colors := PackedColorArray()
			for corner: Array in [[i, true], [i + 1, true], [i + 1, false], [i, false]]:
				var s := float(corner[0]) / steps
				var rise := lift * 30.0 * s * s
				var y: float = LogbookArt.page_top(1.0 - s) - rise if bool(corner[1]) else LogbookArt.page_bottom(1.0 - s) - rise * 0.35
				pts.append(Vector2(SPINE + reach * s, y))
				colors.append(PAPER.lerp(Color("#A07A4C"), 0.08 + 0.30 * lift * (1.0 - s * 0.6) + 0.25 * pow(1.0 - s, 6.0)))
			if absf(reach) > 2.0:
				draw_polygon(pts, colors)


## A folded page corner with the name of the page it turns to.
class PageCorner extends Button:
	const FOLD := 62.0
	var label := ""
	var back := false ## The left page's corner.

	func _init(text_: String, back_: bool) -> void:
		label = text_
		back = back_
		var empty := StyleBoxEmpty.new()
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			add_theme_stylebox_override(state, empty)
		add_theme_stylebox_override("focus", HarborKit.focus_style(-2.0))
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var wide := HarborKit.font_hand().get_string_size(Loc.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20).x
		size = Vector2(FOLD + 40.0 + wide + 8.0, FOLD + 2.0)
		position = Vector2(LEFT_EDGE + 2.0 if back else RIGHT_EDGE - 2.0 - size.x, 516.0)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var hot := is_hovered() or has_focus(true)
		var fold := FOLD if hot else FOLD - 7.0
		var out := 0.0 if back else size.x
		var side := 1.0 if back else -1.0
		var foot := size.y
		var tip := Vector2(out, foot - fold)
		var toe := Vector2(out + side * fold, foot)
		draw_colored_polygon(PackedVector2Array([tip, Vector2(out, foot), toe]), PAPER.darkened(0.17))
		var flap := PackedVector2Array([tip])
		for i in range(1, 12): # the paper bends over, so its edge is round
			var t := i / 12.0
			flap.append(tip.lerp(toe, t) + Vector2(side, -1.0) * sin(PI * t) * fold * 0.27)
		flap.append(toe)
		draw_colored_polygon(flap, Color("#FFF9E9") if hot else Color("#F6E9CB"))
		flap.append(tip)
		draw_polyline(flap, Color("#A98D5E"), 1.2, true)
		var ink := HarborKit.INK_DARK
		var font := HarborKit.font_hand()
		var text := Loc.t(label)
		var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20).x
		var y := 41.0
		var arrow := FOLD + 10.0
		var from := Vector2(out + side * arrow, y)
		var to := from + Vector2(side * 14.0, 0.0)
		draw_line(from, to, ink, 1.9, true)
		draw_polyline(PackedVector2Array([from + Vector2(side * 5.0, -5.0), from, from + Vector2(side * 5.0, 5.0)]), ink, 1.9, true)
		var at := arrow + 21.0 if back else size.x - arrow - 21.0 - wide
		draw_string(font, Vector2(at, y + 6.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, ink)


## The watercolor behind the fish, with a measuring line under it.
class FishPlate extends Control:
	var band := "shallow"
	var known := false
	var length := "" ## "61.4 cm"
	var _wash: Texture2D

	func _init(band_: String, known_: bool, length_: String) -> void:
		band = band_ if WASH.has(band_) else "shallow"
		known = known_
		length = length_
		_wash = load(WASH_TEX) as Texture2D

	func _draw() -> void:
		draw_texture_rect(_wash, Rect2(4.0, 0.0, size.x - 8.0, 282.0), false, Color(WASH[band], 1.0 if known else 0.55))
		var y := 275.0
		var left := Vector2(28.0, y)
		var right := Vector2(size.x - 28.0, y)
		var ink := HarborKit.INK_DARK
		draw_line(left, right, ink, 1.6, true)
		for end: Array in [[left, 1.0], [right, -1.0]]:
			var p: Vector2 = end[0]
			var into: float = end[1]
			draw_line(p + Vector2(0, -7), p + Vector2(0, 7), ink, 1.6, true)
			draw_polyline(PackedVector2Array([p + Vector2(10.0 * into, -5), p + Vector2(into, 0), p + Vector2(10.0 * into, 5)]), ink, 1.6, true)
		var font := HarborKit.font_hand()
		var wide := font.get_string_size(length, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 23).x
		var pill := StyleBoxFlat.new()
		pill.bg_color = PaperKit.TEAL if known else Color("#B9D3CE")
		pill.set_corner_radius_all(9)
		draw_style_box(pill, Rect2(size.x * 0.5 - maxf(62.0, wide * 0.5 + 16.0), y - 15.0, maxf(124.0, wide + 32.0), 30.0))
		draw_string(font, Vector2((size.x - wide) * 0.5, y + 8.0), length, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 23, Color.WHITE if known else ink)


## A fish straight on the paper; a pencil shadow while it is missing.
class FishDrawing extends Control:
	var tex: Texture2D
	var shadow := false
	var side := 100.0 ## The pictures are square with a lot of air above and below the fish.

	func _init(tex_: Texture2D, side_: float, height: float, shadow_: bool) -> void:
		tex = tex_
		side = side_
		shadow = shadow_
		custom_minimum_size = Vector2(0, height)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if tex != null:
			draw_texture_rect(tex, Rect2(size * 0.5 - Vector2(side, side) * 0.5, Vector2(side, side)), false, PENCIL if shadow else Color.WHITE)


## A written word, circled in red pen when it counts.
class PenWord extends Control:
	var word := ""
	var on := false

	func _init(word_: String, on_: bool) -> void:
		word = word_
		on = on_
		custom_minimum_size = Vector2(0, 36)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var font := HarborKit.font_hand()
		var text := Loc.t(word)
		var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20).x
		draw_string(font, Vector2((size.x - wide) * 0.5, size.y * 0.5 + 7.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, HarborKit.INK_DARK if on else FAINT)
		if not on:
			return
		var ring := PackedVector2Array()
		for i in 41: # once around and a little further, like a quick pen
			var a := -PI * 0.62 + (TAU + 0.35) * i / 40.0
			var grow := 1.0 - 0.06 * i / 40.0
			ring.append(size * 0.5 + Vector2(cos(a) * (size.x * 0.5 - 3.0), sin(a) * (size.y * 0.5 - 2.5)) * grow)
		draw_polyline(ring, PEN_RED, 2.0, true)


## A cut through the water with the hook where the fish is.
class DepthDrawing extends Control:
	var band := "shallow"
	var pot := false ## Caught in pots: a pot on a rope instead of a hook.

	func _init(band_: String, pot_: bool) -> void:
		band = band_
		pot = pot_
		custom_minimum_size = Vector2(146, 118)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var ids := BANDS.keys()
		var step := (size.y - 10.0) / 3.0
		for i in 3:
			var color: Color = BANDS[ids[i]] if ids[i] == band else PAPER.lerp(BANDS[ids[i]], 0.24)
			var pts := PackedVector2Array()
			for x in 25:
				pts.append(Vector2(size.x * x / 24.0, 5.0 + step * i + (_wave(x) if i == 0 else 0.0)))
			for x in range(24, -1, -1):
				pts.append(Vector2(size.x * x / 24.0, 5.0 + step * (i + 1) + (_wave(x + 5) if i == 2 else 0.0)))
			draw_colored_polygon(pts, color)
		for edge: Array in [[5.0, 0], [size.y - 5.0, 5]]:
			var line := PackedVector2Array()
			for x in 25:
				line.append(Vector2(size.x * x / 24.0, float(edge[0]) + _wave(x + int(edge[1]))))
			draw_polyline(line, HarborKit.INK_DARK, 1.8, true)
		var deep := 5.0 + step * (maxi(0, ids.find(band)) + 0.62)
		var hook := PackedVector2Array([Vector2(size.x * 0.78, 0.0), Vector2(size.x * 0.78, deep)])
		if pot:
			var top := hook[-1]
			hook.append_array([top + Vector2(13, 0), top + Vector2(13, 13), top + Vector2(-13, 13), top + Vector2(-13, 0), top, top + Vector2(0, 13)])
		else:
			for i in 9:
				var a := PI * i / 8.0
				hook.append(Vector2(size.x * 0.78 - 8.0 + cos(a) * 8.0, deep + sin(a) * 8.0))
			hook.append(hook[-1] + Vector2(1.5, -5.0))
		draw_polyline(hook, Color.WHITE, 5.0, true)
		draw_polyline(hook, PEN_RED, 2.6, true)

	func _wave(x: int) -> float:
		return sin(x * 0.85) * 2.6


## Dotted leader and one circle for every fish of a ground.
class FoundDots extends Control:
	const STEP := 15.0
	var found := 0
	var total := 0
	var ink := HarborKit.INK_DARK

	func _init(found_: int, total_: int, ink_: Color) -> void:
		found = found_
		total = total_
		ink = ink_
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var y := size.y * 0.5 + 1.0
		var start := size.x - STEP * 6.0 if total > 0 else size.x
		var x := 4.0
		while x < start - 8.0:
			draw_circle(Vector2(x, y + 4.0), 0.9, Color(ink, 0.75))
			x += 4.0
		for i in total:
			var at := Vector2(start + STEP * i + 6.0, y)
			draw_circle(at, 5.0, ink if i < found else Color("#FFFCF1"), true, -1.0, true)
			draw_arc(at, 5.0, 0.0, TAU, 24, ink, 1.3, true)


## The angler level in a double ring.
class LevelRing extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(84, 84)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_circle(size * 0.5, 41.0, Color("#FFFCF1"), true, -1.0, true)
		draw_arc(size * 0.5, 41.0, 0.0, TAU, 64, HarborKit.INK_DARK, 1.6, true)
		draw_arc(size * 0.5, 36.0, 0.0, TAU, 64, HarborKit.INK_DARK, 2.6, true)


## A perk's box: ticked, empty or locked, tied to the perk it needs.
class PerkBox extends Control:
	enum State { LEARNED, OPEN, LOCKED }
	const STEP := 22.0
	var state := State.OPEN
	var depth := 0

	func _init(state_: State, depth_: int) -> void:
		state = state_
		depth = depth_
		custom_minimum_size = Vector2(STEP * depth + 30.0, 0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var x := STEP * depth + 4.0
		var box := Rect2(x, size.y * 0.5 - 10.0, 20.0, 20.0)
		if depth > 0:
			var from := Vector2(x - 12.0, -size.y * 0.5 + 10.0)
			draw_polyline(PackedVector2Array([from, Vector2(from.x, box.get_center().y), Vector2(box.position.x, box.get_center().y)]), Color("#7C6A4F"), 1.6)
		var sb := StyleBoxFlat.new()
		sb.bg_color = HarborKit.INK_DARK if state == State.LEARNED else (Color("#EFE3C6") if state == State.LOCKED else Color("#FFFDF5"))
		sb.border_color = Color("#7C6A4F") if state == State.LOCKED else HarborKit.INK_DARK
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(3)
		draw_style_box(sb, box)
		if state == State.LEARNED:
			PaperKit.draw_tick(self, box.grow(-2.0), Color.WHITE, 2.8)
		elif state == State.LOCKED:
			draw_texture_rect(HudIcons.get_icon("lock", FAINT), box.grow(-4.0), false)

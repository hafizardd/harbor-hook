class_name SeaChartArt
extends RefCounted
## The drawn parts of the Sea Chart (#276): a wooden table with a folded paper chart,
## a paper slip and a boat tray. The water, coasts, folds and compass are one baked
## picture (tools/build_ui_kit_textures.gd). Everything here is drawn once and then
## only moved: boats, ferries and buoys bob by changing their position.

const TABLE := Vector2(1240, 596)
const CHART := Vector2(906, 475)
const CHART_AT := Vector2(19, 18)
const SLIP := Rect2(943, 12, 274, 578)
const TRAY := Rect2(19, 505, 906, 80)
const INNER := Rect2(13, 13, 880, 449) ## Inside the border of the chart.

const PICTURE := "res://assets/textures/ui/sea_chart.png"
const HALO := Color("#EFEAD3")
const SLIP_PAPER := Color("#FBF3DE")
const RULE := Color("#DCCBA6")
const ROUTE_RED := Color("#B02A20")
const TRAY_DARK := Color("#3C2315")
const TRAY_LINE := Color("#B8926B")
const LOCKED_PAPER := Color("#DDD2B2")
const MUTED := Color("#43535A")

## Where boats leave each harbor, the middle of its name tag and the land around it.
const PORT_START := {"skarra": Vector2(473, 102), "saltbridge": Vector2(133, 166), "kestrel_rock": Vector2(816, 106)}
const PORT_TAG := {"skarra": Vector2(490, 128), "saltbridge": Vector2(80, 212), "kestrel_rock": Vector2(818, 126)}
const LANDS: Array[Rect2] = [Rect2(361, 17, 228, 94), Rect2(11, 12, 115, 210), Rect2(779, 40, 78, 64)]
const SOUNDINGS := {
	Vector2(266, 22): "69", Vector2(280, 109): "67", Vector2(676, 27): "62", Vector2(676, 72): "60", Vector2(716, 62): "81",
	Vector2(520, 160): "29", Vector2(486, 162): "23", Vector2(688, 200): "83", Vector2(870, 172): "145", Vector2(880, 214): "161",
	Vector2(460, 262): "70", Vector2(508, 316): "91", Vector2(538, 358): "115", Vector2(320, 334): "118", Vector2(370, 365): "126",
	Vector2(464, 378): "121", Vector2(426, 396): "132", Vector2(434, 422): "145", Vector2(446, 454): "153", Vector2(648, 436): "162",
	Vector2(698, 376): "150", Vector2(826, 318): "164", Vector2(818, 296): "153", Vector2(230, 372): "157", Vector2(76, 356): "195",
	Vector2(127, 377): "181", Vector2(64, 406): "215", Vector2(234, 196): "101", Vector2(266, 302): "119",
}


# --- Lines on the water ---

static func route_bend(a: Vector2, b: Vector2) -> Vector2:
	if a.distance_to(b) < 120.0: # a short hop goes around the top, clear of the name
		return Vector2(a.x + 20.0, b.y - 8.0)
	var across := Vector2(-(b.y - a.y), b.x - a.x).normalized()
	return (a + b) * 0.5 + across * a.distance_to(b) * 0.10


## Ferries bow away from the fishing routes: north of the island, or south of the
## grounds between the two far harbors.
static func ferry_bend(from: String, to: String) -> Vector2:
	var pair := [from, to]
	if not pair.has("skarra"):
		return Vector2(480, 330)
	return Vector2(300, 60) if pair.has("saltbridge") else Vector2(700, 78)


static func ferry_dock(harbor_id: String, other: String) -> Vector2:
	match harbor_id:
		"skarra":
			return Vector2(368, 94) if other == "saltbridge" else Vector2(586, 90)
		"saltbridge":
			return Vector2(136, 158)
	return Vector2(782, 92)


static func on_curve(a: Vector2, c: Vector2, b: Vector2, t: float) -> Vector2:
	return a.lerp(c, t).lerp(c.lerp(b, t), t)


static func dashes(a: Vector2, c: Vector2, b: Vector2, dash: float, gap: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var length := 0.0
	var last := a
	for i in range(1, 25):
		var p := on_curve(a, c, b, i / 24.0)
		length += last.distance_to(p)
		last = p
	var steps := maxi(1, int(length / (dash + gap)))
	for i in steps:
		out.append(on_curve(a, c, b, float(i) / steps))
		out.append(on_curve(a, c, b, (i + dash / (dash + gap)) / steps))
	return out


## The free place nearest to `want`: along the route first, then beside it.
## `t` runs from 0 to 1 over the curve a, c, b; `taken` are places to keep free.
static func free_place(a: Vector2, c: Vector2, b: Vector2, want: float, box: Vector2, taken: Array[Rect2]) -> Vector2:
	var best := on_curve(a, c, b, want)
	var best_cost := INF
	var across := (b - a).orthogonal().normalized()
	var goal := best
	for i in 30:
		var t := 0.06 + i * 0.047 # past the end too, when the way there is full
		var on_route := on_curve(a, c, b, t)
		for k in range(-18, 19):
			var at := (on_route + across * k * 12.0).clamp(INNER.position + box * 0.5, INNER.end - box * 0.5)
			var area := Rect2(at - box * 0.5, box).grow(-2.0)
			var cost := at.distance_to(goal) + at.distance_to(on_route)
			for other in taken:
				cost += area.intersection(other).get_area() * 20.0
			if cost < best_cost:
				best_cost = cost
				best = at
	return best


## Many soft-edged discs in one draw: [middle, radius, color] each.
static func draw_discs(on: CanvasItem, discs: Array) -> void:
	if discs.is_empty():
		return
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for disc: Array in discs:
		var first := points.size()
		var color: Color = disc[2]
		points.append(disc[0])
		colors.append(color)
		for i in 28:
			var way := Vector2.from_angle(TAU * i / 28.0)
			points.append((disc[0] as Vector2) + way * (float(disc[1]) - 0.5))
			points.append((disc[0] as Vector2) + way * (float(disc[1]) + 0.5))
			colors.append(color)
			colors.append(Color(color, 0.0))
			var here := first + 1 + i * 2
			var next := first + 1 + (i + 1) % 28 * 2
			indices.append_array([first, here, next, here, here + 1, next, next, here + 1, next + 1])
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), indices, points, colors)


static func halo_text(on: CanvasItem, font: Font, at: Vector2, text: String, px: int, color: Color) -> void:
	on.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px, 5, HALO)
	on.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px, color)


static func text_width(font: Font, text: String, px: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x


static func box_style(bg: Color, border: Color, width: int = 2, radius: int = 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	return sb


# --- The table ---

## Paper chart, brass weights, depth numbers and the scale. Never drawn again.
class Sheet extends Control:
	var _picture: Texture2D

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_picture = load(SeaChartArt.PICTURE) as Texture2D

	func _draw() -> void:
		var shadow := StyleBoxFlat.new()
		shadow.bg_color = Color("#F0E2BC")
		shadow.shadow_color = Color(0.08, 0.04, 0.02, 0.45)
		shadow.shadow_size = 5
		shadow.shadow_offset = Vector2(1, 3)
		draw_style_box(shadow, Rect2(Vector2.ZERO, SeaChartArt.CHART))
		draw_texture_rect(_picture, Rect2(Vector2.ZERO, SeaChartArt.CHART), false)
		var pen := HarborKit.font_hand()
		for at: Vector2 in SeaChartArt.SOUNDINGS:
			draw_string(pen, at, SeaChartArt.SOUNDINGS[at], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, Color(0.20, 0.34, 0.36, 0.55))
		var bold := HarborKit.font_heading()
		var alfa := HarborKit.font_alfa()
		SeaChartArt.halo_text(self, alfa, Vector2(832.0 - SeaChartArt.text_width(alfa, "N", 15) * 0.5, 350), "N", 15, HarborKit.INK_DARK)
		var miles := Loc.t("10 nautical miles")
		SeaChartArt.halo_text(self, bold, Vector2(754.0 - SeaChartArt.text_width(bold, miles, 12) * 0.5, 442), miles, 12, HarborKit.INK_DARK)
		draw_multiline(PackedVector2Array([Vector2(706, 448), Vector2(802, 448), Vector2(706, 444), Vector2(706, 452), Vector2(754, 445), Vector2(754, 451), Vector2(802, 444), Vector2(802, 452)]), HarborKit.INK_DARK, 1.6)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED:
			queue_redraw()


## A brass weight that keeps the chart flat.
class Weight extends Control:
	func _init(at: Vector2) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		position = at - Vector2(14, 14)
		size = Vector2(28, 28)

	func _draw() -> void:
		var mid := size * 0.5
		for ring: Array in [[Vector2(1, 3), 14.0, Color(0.08, 0.04, 0.02, 0.35)], [Vector2.ZERO, 13.5, Color("#5E4115")], [Vector2.ZERO, 12.4, Color("#A87B26")],
				[Vector2(-1, -1.5), 10.5, Color("#CFA23C")], [Vector2(-2, -3), 6.5, Color("#E8C566")], [Vector2.ZERO, 6.5, Color("#8A6320")], [Vector2(-0.6, -0.8), 5.2, Color("#D6AA45")]]:
			draw_circle(mid + (ring[0] as Vector2), ring[1], ring[2], true, -1.0, true)


## Paper with a punched top and bottom edge.
class SlipPaper extends MarginContainer:
	func _draw() -> void:
		var shadow := StyleBoxFlat.new()
		shadow.bg_color = SeaChartArt.SLIP_PAPER
		shadow.shadow_color = Color(0.08, 0.04, 0.02, 0.40)
		shadow.shadow_size = 5
		shadow.shadow_offset = Vector2(1, 2)
		draw_style_box(shadow, Rect2(0, 6, size.x, size.y - 12.0))
		var edge := PackedVector2Array()
		var teeth := int(size.x / 12.0)
		var step := size.x / teeth
		for i in teeth * 6 + 1:
			var x := i * step / 6.0
			edge.append(Vector2(x, 4.0 * absf(sin(PI * x / step))))
		for i in range(teeth * 6, -1, -1):
			var x := i * step / 6.0
			edge.append(Vector2(x, size.y - 4.0 * absf(sin(PI * x / step))))
		draw_colored_polygon(edge, SeaChartArt.SLIP_PAPER)


## Routes and ferry lanes. Drawn again only when the choice or the open harbors change.
class Lanes extends Control:
	var quiet: Array[PackedVector2Array] = []
	var ferries: Array[PackedVector2Array] = []
	var chosen := PackedVector2Array()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for line in quiet:
			draw_multiline(line, Color(0.17, 0.27, 0.30, 0.42), 1.3)
		for line in ferries:
			draw_multiline(line, Color(HarborKit.INK_DARK, 0.9), 2.6)
		if not chosen.is_empty():
			draw_multiline(chosen, SeaChartArt.ROUTE_RED, 3.4)


# --- Things on the chart ---

## One fishing ground: a numbered disc or a lock, its name and one or two lines.
class GroundMark extends Control:
	const DISC := 13.0
	const NAME_PX := 17
	const LINE_PX := 13
	var spot := Vector2.ZERO ## The middle of the disc on the chart.
	var number := 0
	var title := ""
	var open := false
	var chosen := false
	var facts: Array = [] ## [icon, text] pairs on one line.
	var lines: Array = [] ## [text, bold] below the name of a closed ground.
	var stock := -1.0
	var stock_text := ""
	var stock_color := Color.WHITE
	var buoys := 0
	var hit: Button
	var _tick: Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		hit = HarborKit.make_hit_button(6)
		hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(hit)
		_tick = HarborKit.make_tick_badge(20.0)
		_tick.size = Vector2(20, 20)
		add_child(_tick)

	## Measures the texts and takes its place on the chart.
	func arrange() -> void:
		var name_wide := SeaChartArt.text_width(HarborKit.font_alfa(), Loc.t(title), NAME_PX) + (22.0 if chosen else 0.0)
		var wide := maxf(name_wide, 40.0)
		if stock >= 0.0:
			wide = maxf(wide, 58.0 + SeaChartArt.text_width(HarborKit.font_heading(), stock_text, LINE_PX))
		elif not facts.is_empty():
			wide = maxf(wide, _facts_width())
		for line: Array in lines:
			wide = maxf(wide, SeaChartArt.text_width(_line_font(line), str(line[0]), LINE_PX))
		wide = ceilf(wide) + 6.0
		var below := 26.0 + (18.0 if open else 16.0 * lines.size())
		var left := clampf(spot.x - wide * 0.5, SeaChartArt.INNER.position.x, SeaChartArt.INNER.end.x - wide)
		position = Vector2(left, spot.y - 15.0)
		size = Vector2(wide, 30.0 + below)
		_tick.visible = chosen
		_tick.position = Vector2((size.x + name_wide) * 0.5 - 11.0, 20.0)

	## What a boat on the way must not cover: disc and buoys, name, and the lines below.
	func areas() -> Array[Rect2]:
		var name_box := plate()
		var out: Array[Rect2] = [Rect2(spot - Vector2(15, 15), Vector2(30.0 + (4.0 + buoys * 16.0 if buoys > 0 else 0.0), 32)), name_box]
		if size.y > 56.0:
			out.append(Rect2(position.x, position.y + 55.0, size.x, size.y - 55.0))
		return out

	func _facts_width() -> float:
		var wide := -6.0
		for fact: Array in facts:
			wide += 23.0 + SeaChartArt.text_width(HarborKit.font_heading(), str(fact[1]), LINE_PX)
		return wide

	func _line_font(line: Array) -> Font:
		return HarborKit.font_heading() if bool(line[1]) else HarborKit.font_body()

	func ink() -> Color:
		return HarborKit.INK_DARK if open else SeaChartArt.MUTED

	## Every text as [font, size, place on the chart, text, color, halo].
	func texts() -> Array:
		var out: Array = []
		var bold := HarborKit.font_heading()
		var alfa := HarborKit.font_alfa()
		if open:
			out.append([bold, 15, spot + Vector2(-SeaChartArt.text_width(bold, str(number), 15) * 0.5, 5.5), str(number), HarborKit.INK_DARK, false])
		var text := Loc.t(title)
		out.append([alfa, NAME_PX, position + Vector2((size.x - SeaChartArt.text_width(alfa, text, NAME_PX)) * 0.5, 49.0), text, HarborKit.INK_DARK if chosen else ink(), not chosen])
		var y := _line_y()
		if stock >= 0.0:
			out.append([bold, LINE_PX, position + Vector2(_bar_x() + 58.0, y), stock_text, HarborKit.INK_DARK, true])
		elif not facts.is_empty():
			var x := (size.x - _facts_width()) * 0.5
			for fact: Array in facts:
				out.append([bold, LINE_PX, position + Vector2(x + 17.0, y), str(fact[1]), HarborKit.INK_DARK, true])
				x += 23.0 + SeaChartArt.text_width(bold, str(fact[1]), LINE_PX)
		for line: Array in lines:
			var font := _line_font(line)
			out.append([font, LINE_PX, position + Vector2((size.x - SeaChartArt.text_width(font, str(line[0]), LINE_PX)) * 0.5, y), str(line[0]), ink(), true])
			y += 16.0
		return out

	func _line_y() -> float:
		return 70.0 if open or chosen else 67.0

	func _bar_x() -> float:
		return (size.x - 58.0 - SeaChartArt.text_width(HarborKit.font_heading(), stock_text, LINE_PX)) * 0.5

	func bar() -> Rect2:
		return Rect2(position + Vector2(_bar_x(), _line_y() - 10.0), Vector2(52, 10))

	## The yellow plate behind the chosen name.
	func plate() -> Rect2:
		var wide := SeaChartArt.text_width(HarborKit.font_alfa(), Loc.t(title), NAME_PX) + 22.0
		return Rect2(position + Vector2((size.x - wide) * 0.5, 31.0), Vector2(wide, 24.0))

	## Middle of the icon in front of fact `index`.
	func icon_at(index: int) -> Vector2:
		var x := (size.x - _facts_width()) * 0.5
		for i in index:
			x += 23.0 + SeaChartArt.text_width(HarborKit.font_heading(), str(facts[i][1]), LINE_PX)
		return position + Vector2(x + 7.5, _line_y() - 4.5)


## Draws all ground marks at once, like with like, so the chart costs few draw calls.
class GroundInk extends Control:
	var marks: Array = [] ## GroundMark

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var discs: Array = []
		var ring := PackedVector2Array()
		var icons := {} # icon -> middles
		var texts: Array = []
		for mark: GroundMark in marks:
			if mark.open:
				discs.append([mark.spot, GroundMark.DISC, HarborKit.INK_DARK])
				discs.append([mark.spot, GroundMark.DISC - 2.0, HarborKit.SELECT_YELLOW if mark.chosen else Color("#FFFDF5")])
			else:
				discs.append([mark.spot, GroundMark.DISC - 1.5, SeaChartArt.LOCKED_PAPER])
				for i in 28:
					ring.append(mark.spot + Vector2.from_angle(TAU * i / 28.0) * (GroundMark.DISC - 1.5))
			if mark.stock < 0.0:
				for i in mark.facts.size():
					var icon := str(mark.facts[i][0])
					discs.append([mark.icon_at(i), 9.5, Color(SeaChartArt.HALO, 0.75)])
					icons[icon] = (icons.get(icon, []) as Array) + [mark.icon_at(i)]
			texts.append_array(mark.texts())
		SeaChartArt.draw_discs(self, discs)
		if not ring.is_empty():
			draw_multiline(ring, SeaChartArt.MUTED, 1.6)
		for mark: GroundMark in marks:
			if mark.chosen:
				draw_style_box(SeaChartArt.box_style(HarborKit.SELECT_YELLOW, HarborKit.INK_DARK), mark.plate())
			if mark.stock >= 0.0:
				SeaChartArt.draw_bar(self, mark.bar(), mark.stock, mark.stock_color)
			if not mark.open:
				draw_texture_rect(HudIcons.get_icon("lock", SeaChartArt.MUTED), Rect2(mark.spot - Vector2(7, 7), Vector2(14, 14)), false)
		for icon: String in icons:
			for at: Vector2 in icons[icon]:
				draw_texture_rect(HudIcons.get_icon(icon), Rect2(at - Vector2(8.5, 8.5), Vector2(17, 17)), false)
		texts.sort_custom(func(a: Array, b: Array) -> bool: return hash([a[0], a[1]]) < hash([b[0], b[1]]))
		for text: Array in texts:
			if text[5]:
				draw_string_outline(text[0], text[2], text[3], HORIZONTAL_ALIGNMENT_LEFT, -1.0, text[1], 5, SeaChartArt.HALO)
		for text: Array in texts:
			draw_string(text[0], text[2], text[3], HORIZONTAL_ALIGNMENT_LEFT, -1.0, text[1], text[4])


## The name of a harbor on a paper tag, with a lock while it is closed.
class PortTag extends Control:
	const PX := 14
	var middle := Vector2.ZERO
	var title := ""
	var open := false
	var here := false
	var chosen := false
	var note := "" ## "Charter for $3,200"
	var hit: Button
	var _tick: Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		hit = HarborKit.make_hit_button(4)
		add_child(hit)
		_tick = HarborKit.make_tick_badge(20.0)
		_tick.size = Vector2(20, 20)
		add_child(_tick)

	func arrange() -> void:
		var bold := HarborKit.font_heading()
		var tag := SeaChartArt.text_width(bold, Loc.t(title), PX) + (40.0 if here or not open else 20.0)
		var wide := maxf(tag, SeaChartArt.text_width(bold, note, 12))
		size = Vector2(ceilf(wide), 25.0 + (17.0 if note != "" else 0.0))
		position = Vector2(clampf(middle.x - size.x * 0.5, SeaChartArt.INNER.position.x + 4.0, SeaChartArt.INNER.end.x - size.x - 4.0), middle.y - 12.0)
		hit.position = Vector2((size.x - tag) * 0.5, 0)
		hit.size = Vector2(tag, 25)
		_tick.visible = chosen
		_tick.position = Vector2(hit.position.x + tag - 9.0, -9.0)
		queue_redraw()

	func _draw() -> void:
		var ink := HarborKit.INK_DARK
		var box := Rect2(hit.position, hit.size)
		draw_style_box(SeaChartArt.box_style(HarborKit.SELECT_YELLOW if chosen else (Color("#FFFAEC") if open else SeaChartArt.LOCKED_PAPER), ink), box)
		var x := box.position.x + 10.0
		if here or not open:
			draw_texture_rect(HudIcons.get_icon("pin" if here else "lock", ink), Rect2(x - 1.0, 5.0, 15.0, 15.0), false)
			x += 20.0
		var bold := HarborKit.font_heading()
		draw_string(bold, Vector2(x, 17.5), Loc.t(title), HORIZONTAL_ALIGNMENT_LEFT, -1.0, PX, ink)
		if note != "":
			SeaChartArt.halo_text(self, bold, Vector2((size.x - SeaChartArt.text_width(bold, note, 12)) * 0.5, 39.0), note, 12, ink)


## A boat at sea: its picture on two waves, with its name on a flag.
class BoatMark extends Control:
	const PX := 13
	var title := ""
	var chosen := false
	var hit: Button
	var base := Vector2.ZERO
	var _picture: Texture2D

	func _init(picture: Texture2D, title_: String, chosen_: bool) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_picture = picture
		title = Loc.t(title_)
		chosen = chosen_
		size = Vector2(maxf(66.0, ceilf(SeaChartArt.text_width(HarborKit.font_heading(), title, PX)) + 16.0), 74.0)
		hit = HarborKit.make_hit_button(5)
		hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(hit)

	func _draw() -> void:
		var bold := HarborKit.font_heading()
		var tag := SeaChartArt.text_width(bold, title, PX) + 16.0
		var mid := size.x * 0.5
		var ground := HarborKit.SELECT_YELLOW if chosen else HarborKit.INK_DARK
		draw_colored_polygon(PackedVector2Array([Vector2(mid - 6, 19), Vector2(mid + 6, 19), Vector2(mid, 26)]), HarborKit.INK_DARK)
		draw_style_box(SeaChartArt.box_style(ground, HarborKit.INK_DARK), Rect2(mid - tag * 0.5, 0, tag, 21))
		draw_string(bold, Vector2(mid - tag * 0.5 + 8.0, 15.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, PX, HarborKit.INK_DARK if chosen else Color.WHITE)
		draw_texture_rect(_picture, Rect2(mid - 29.0, 25.0, 58.0, 41.4), false)
		var wave := PackedVector2Array()
		for i in 25:
			wave.append(Vector2(mid - 32.0 + i * 64.0 / 24.0, 68.0 + sin(i * 0.75) * 2.0))
		draw_polyline(wave, Color("#5FA5AC"), 5.0, true)
		draw_polyline(wave, Color.WHITE, 3.0, true)


## A small picture that floats: a ferry load, a pot buoy or another harbor's boat.
class Floating extends Control:
	enum Kind { FERRY, BUOY, BUOY_READY, BOAT }
	var kind := Kind.BUOY
	var base := Vector2.ZERO
	var _picture: Texture2D

	func _init(kind_: Kind, picture: Texture2D = null) -> void:
		kind = kind_
		_picture = picture
		size = {Kind.FERRY: Vector2(32, 28), Kind.BOAT: Vector2(38, 30)}.get(kind, Vector2(15, 26))

	func _draw() -> void:
		var ink := HarborKit.INK_DARK
		match kind:
			Kind.FERRY:
				draw_style_box(SeaChartArt.box_style(PaperKit.TEAL, ink), Rect2(Vector2.ZERO, size))
				draw_texture_rect(HudIcons.get_icon("crate"), Rect2(6, 4, 20, 20), false)
			Kind.BOAT:
				draw_texture_rect(_picture, Rect2(1, 1, 36, 25.7), false)
				draw_line(Vector2(4, 28), Vector2(34, 28), Color.WHITE, 2.0)
			_:
				var ready := kind == Kind.BUOY_READY
				draw_line(Vector2(7.5, 2), Vector2(7.5, 9), ink, 1.6)
				if ready: # a flag as well as a color
					draw_colored_polygon(PackedVector2Array([Vector2(7.5, 0), Vector2(14, 3), Vector2(7.5, 6)]), SeaChartArt.ROUTE_RED)
				var float_shape := PackedVector2Array([Vector2(5, 9), Vector2(10, 9), Vector2(14, 20), Vector2(12, 24), Vector2(3, 24), Vector2(1, 20)])
				draw_colored_polygon(float_shape, HarborKit.SELECT_YELLOW if ready else Color("#F8F0DA"))
				draw_line(Vector2(2.4, 17), Vector2(12.6, 17), Color.WHITE if ready else SeaChartArt.ROUTE_RED, 2.6)
				float_shape.append(float_shape[0])
				draw_polyline(float_shape, ink, 1.4, true)


static func draw_bar(on: CanvasItem, area: Rect2, share: float, color: Color) -> void:
	on.draw_rect(area, HarborKit.INK_DARK)
	on.draw_rect(area.grow(-1.0), Color("#FFFDF5"))
	if share > 0.0:
		on.draw_rect(Rect2(area.position + Vector2.ONE, Vector2(maxf(2.0, (area.size.x - 2.0) * clampf(share, 0.0, 1.0)), area.size.y - 2.0)), color)


## A bar in one color, or `parts` boxes of which the first ones are filled.
class Bar extends Control:
	var share := 0.0
	var color := HarborKit.INK_DARK
	var parts := 0

	func _init(share_: float, color_: Color, height: float = 9.0, parts_: int = 0) -> void:
		share = share_
		color = color_
		parts = parts_
		custom_minimum_size.y = height
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if parts < 2:
			SeaChartArt.draw_bar(self, Rect2(Vector2.ZERO, size), share, color)
			return
		var wide := size.x / parts
		for i in parts:
			SeaChartArt.draw_bar(self, Rect2(i * wide + 0.5, 0, wide - 1.0, size.y), 1.0 if i < roundi(share * parts) else 0.0, color)


## An empty or locked place in the boat tray.
class EmptySlot extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.08, 0.04, 0.35))
		var r := Rect2(Vector2.ZERO, size).grow(-1.0)
		for side: Array in [[r.position, Vector2(r.end.x, r.position.y)], [Vector2(r.position.x, r.end.y), r.end], [r.position, Vector2(r.position.x, r.end.y)], [Vector2(r.end.x, r.position.y), r.end]]:
			draw_dashed_line(side[0], side[1], SeaChartArt.TRAY_LINE, 1.6, 5.0)

class_name PaperKit
extends RefCounted
## Paper things for the two books, the Quest Journal (#271) and the Logbook (#272):
## tape, taped-in photos, taped notes, check boxes, crossed-out lines, index tabs
## and progress bars. All of it is drawn from code, so it needs no download.

const PAGE := Color("#FBF7E9")
const PAGE_EDGE := Color("#CFC3A3")
const NOTE_WHITE := Color("#FFFEF8")
const NOTE_BLUE := Color("#CDE0E6")
const PEN_BLUE := Color("#20406F")
const RULE := Color("#B9CBD0")
const MARGIN_RED := Color("#D98A80")
const TAPE := Color(0.93, 0.84, 0.60, 0.86)
const PHOTO_BACK := Color("#BFD8D6")
const TEAL := Color("#2B6F7C")


# --- Handwriting ---

static func hand(text: String, px: int, color: Color = PEN_BLUE, wrap: bool = false) -> Label:
	var lbl := HarborKit.make_label(text, HarborKit.font_hand(), px, color, wrap)
	lbl.add_theme_constant_override("line_spacing", 0)
	return lbl


static func body(text: String, px: int = 12, color: Color = HarborKit.INK_DARK, wrap: bool = false) -> Label:
	return HarborKit.make_label(text, HarborKit.font_body(), px, color, wrap)


static func bold(text: String, px: int = 13, color: Color = HarborKit.INK_DARK, wrap: bool = false) -> Label:
	return HarborKit.make_label(text, HarborKit.font_heading(), px, color, wrap)


static func title(text: String, px: int, color: Color = HarborKit.INK_DARK) -> Label:
	return HarborKit.make_label(text, HarborKit.font_alfa(), px, color)


## A line of handwriting, crossed out.
static func struck(text: String, px: int) -> Label:
	var lbl := StruckLabel.new()
	lbl.text = text
	lbl.add_theme_font_override("font", HarborKit.font_hand())
	lbl.add_theme_font_size_override("font_size", px)
	lbl.add_theme_color_override("font_color", HarborKit.INK_MUTED_DARK)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl


## "Done" on the left, "3 of 5" on the right and a line below.
static func heading(text: String, right: String = "") -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	var left := title(text, 17)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	if right != "":
		row.add_child(bold(right, 13))
	col.add_child(rule(HarborKit.INK_DARK, 2.0))
	return col


static func rule(color: Color = Color("#A9BAC0"), height: float = 1.0) -> ColorRect:
	var line := ColorRect.new()
	line.color = color
	line.custom_minimum_size.y = height
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


# --- Things on the page ---

static func check(checked: bool, px: float = 20.0) -> CheckMark:
	var box := CheckMark.new()
	box.checked = checked
	box.custom_minimum_size = Vector2(px, px)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box


## A photo with a white border, a little crooked, with tape and a written name.
static func photo(tex: Texture2D, caption: String, picture_px: Vector2, tilt_deg: float = 3.0, taped: bool = true) -> Control:
	var frame := Photo.new()
	frame.tex = tex
	frame.caption = caption
	frame.picture_px = picture_px
	frame.taped = taped
	frame.tilt = deg_to_rad(tilt_deg)
	var size := frame.card_size()
	frame.custom_minimum_size = size + Vector2(8.0, 10.0 if taped else 6.0)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return frame


## A note held by strips of tape. The paper is a little crooked, its text is straight.
static func note(color: Color, tapes: int, pad: Vector2, tilt_deg: float = -0.5) -> NoteCard:
	var card := NoteCard.new()
	card.paper = color
	card.tapes = tapes
	card.tilt = deg_to_rad(tilt_deg)
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = pad.x
	sb.content_margin_right = pad.x
	sb.content_margin_top = pad.y + (5.0 if tapes > 0 else 0.0)
	sb.content_margin_bottom = pad.y
	card.add_theme_stylebox_override("panel", sb)
	return card


static func progress(current: float, target: float, height: float = 10.0) -> Control:
	var bar := InkBar.new()
	bar.share = clampf(current / maxf(target, 0.001), 0.0, 1.0)
	bar.custom_minimum_size = Vector2(0, height)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar


# --- Drawing ---

static func draw_tape(on: CanvasItem, center: Vector2, size: Vector2, angle: float) -> void:
	on.draw_set_transform(center, angle)
	var half := size * 0.5
	var edge := PackedVector2Array()
	var teeth := 4
	for i in teeth + 1:
		edge.append(Vector2(-half.x + (1.6 if i % 2 == 0 else 0.0), lerpf(-half.y, half.y, float(i) / teeth)))
	for i in teeth + 1:
		edge.append(Vector2(half.x - (1.6 if i % 2 == 0 else 0.0), lerpf(half.y, -half.y, float(i) / teeth)))
	on.draw_colored_polygon(edge, TAPE)
	on.draw_line(Vector2(-half.x + 2.0, -half.y * 0.45), Vector2(half.x - 2.0, -half.y * 0.45), Color(1, 1, 1, 0.22), 1.0)
	on.draw_set_transform(Vector2.ZERO)


## A tilted sheet with a soft shadow, drawn around the middle of `area`.
static func draw_sheet(on: CanvasItem, area: Rect2, angle: float, color: Color) -> void:
	var half := area.size * 0.5
	for step: Array in [[3.0, 0.05], [2.0, 0.07], [1.0, 0.09]]:
		on.draw_set_transform(area.get_center() + Vector2(1.5, 2.5), angle)
		on.draw_rect(Rect2(-half, area.size).grow(float(step[0])), Color(0.16, 0.12, 0.06, float(step[1])))
	on.draw_set_transform(area.get_center(), angle)
	on.draw_rect(Rect2(-half, area.size), color, true, -1.0, true)
	on.draw_set_transform(Vector2.ZERO)


static func draw_tick(on: CanvasItem, area: Rect2, color: Color, width: float) -> void:
	on.draw_polyline(PackedVector2Array([
		area.position + area.size * Vector2(0.18, 0.54), area.position + area.size * Vector2(0.42, 0.78), area.position + area.size * Vector2(0.84, 0.22),
	]), color, width, true)


class StruckLabel extends Label:
	func _draw() -> void:
		var font := get_theme_font("font")
		var width := font.get_string_size(Loc.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1.0, get_theme_font_size("font_size")).x
		var y := size.y * 0.56
		draw_line(Vector2(-3.0, y + 1.0), Vector2(minf(width, size.x) + 3.0, y - 1.0), HarborKit.INK_DARK, 1.6, true)


class CheckMark extends Control:
	var checked := false

	func _draw() -> void:
		var side := minf(size.x, size.y)
		var area := Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side)).grow(-1.0)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#FFFDF5")
		sb.border_color = HarborKit.INK_DARK
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(4)
		draw_style_box(sb, area)
		if checked:
			PaperKit.draw_tick(self, area.grow(-1.0), HarborKit.SAFE_GREEN, 3.0)


class Photo extends Control:
	var tex: Texture2D
	var caption := ""
	var picture_px := Vector2(80, 80)
	var tilt := 0.0
	var taped := true

	func card_size() -> Vector2:
		var edge := 5.0 if picture_px.x > 50.0 else 2.0
		return picture_px + Vector2(edge * 2.0, edge + (22.0 if caption != "" else edge))

	func _draw() -> void:
		var card := card_size()
		var edge := (card.x - picture_px.x) * 0.5
		var center := size * 0.5 + Vector2(0.0, 3.0 if taped else 0.0)
		PaperKit.draw_sheet(self, Rect2(center - card * 0.5, card), tilt, PaperKit.NOTE_WHITE)
		draw_set_transform(center, tilt)
		var shot := Rect2(-card * 0.5 + Vector2(edge, edge), picture_px)
		draw_rect(shot, PaperKit.PHOTO_BACK)
		if tex != null:
			var share := minf(picture_px.x / tex.get_width(), picture_px.y / tex.get_height())
			var shown := tex.get_size() * share
			draw_texture_rect(tex, Rect2(shot.get_center() - shown * 0.5, shown), false)
		if caption != "":
			var font := HarborKit.font_hand()
			var text := Loc.t(caption)
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16).x
			draw_string(font, Vector2(-width * 0.5, card.y * 0.5 - 6.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, HarborKit.INK_DARK)
		draw_set_transform(Vector2.ZERO)
		if taped:
			PaperKit.draw_tape(self, center + Vector2(0.0, -card.y * 0.5).rotated(tilt), Vector2(minf(56.0, card.x * 0.6), 17.0), tilt - 0.10)


class NoteCard extends PanelContainer:
	var paper := PaperKit.NOTE_WHITE
	var tapes := 1
	var tilt := 0.0

	func _draw() -> void:
		var area := Rect2(0.0, 5.0 if tapes > 0 else 0.0, size.x, size.y - (5.0 if tapes > 0 else 0.0))
		PaperKit.draw_sheet(self, area.grow_individual(-1.0, 0.0, -1.0, -2.0), tilt, paper)
		for i in tapes:
			var x := size.x * (0.5 if tapes == 1 else (0.13 if i == 0 else 0.75))
			PaperKit.draw_tape(self, Vector2(x, 6.0), Vector2(58.0, 17.0), -0.05 if i == 0 else 0.05)


## A streak of yellow marker over the chosen line.
class Highlighter extends Control:
	func _draw() -> void:
		draw_colored_polygon(PackedVector2Array([
			Vector2(-3.0, 1.0), Vector2(size.x - 6.0, 1.0), Vector2(size.x - 1.0, size.y * 0.4), Vector2(size.x - 5.0, size.y - 1.0), Vector2(0.0, size.y - 1.0),
		]), HarborKit.SELECT_YELLOW)


class InkBar extends Control:
	var share := 0.0

	func _draw() -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#FFFDF5")
		sb.border_color = HarborKit.INK_DARK
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		if share > 0.0:
			var fill := StyleBoxFlat.new()
			fill.bg_color = PaperKit.TEAL
			fill.set_corner_radius_all(2)
			draw_style_box(fill, Rect2(1.0, 1.0, maxf(3.0, (size.x - 2.0) * share), size.y - 2.0))


## A colored tab on the edge of a book. On the right edge the name runs down; on the
## top edge (`upright`) it is level. The open page's tab is yellow and longer.
class IndexTab extends Button:
	const PAD := 17.0
	var label := ""
	var color := Color("#2F6F86")
	var active := false:
		set(value):
			active = value
			queue_redraw()
	var depth := 34.0

	func _init() -> void:
		var empty := StyleBoxEmpty.new()
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			add_theme_stylebox_override(state, empty)
		add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func length() -> float:
		return HarborKit.font_heading().get_string_size(Loc.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14).x + PAD * 2.0

	func _draw() -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = HarborKit.SELECT_YELLOW if active else (color.lightened(0.14) if is_hovered() else color)
		sb.border_color = HarborKit.INK_DARK
		sb.set_border_width_all(2)
		sb.corner_radius_top_right = 8
		sb.corner_radius_bottom_right = 8
		sb.shadow_color = Color(0, 0, 0, 0.20)
		sb.shadow_size = 3
		sb.shadow_offset = Vector2(1, 2)
		draw_style_box(sb, Rect2(-3.0, 0.0, size.x + (3.0 if active else -2.0), size.y))
		var font := HarborKit.font_heading()
		var ink := HarborKit.INK_DARK if active else Color.WHITE
		var middle := Vector2(size.x * 0.5 - 1.0, size.y * 0.5)
		draw_set_transform(middle, PI * 0.5)
		var text := Loc.t(label)
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14).x
		draw_string(font, Vector2(-width * 0.5, 5.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, ink)
		draw_set_transform(Vector2.ZERO)

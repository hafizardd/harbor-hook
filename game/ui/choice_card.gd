class_name ChoiceCard
extends Button
## A big button with a picture or an icon, a name and a few short rows, for
## choices inside HudModal. The whole card is one click and one keyboard stop.

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const PAD := 14
const MAX_WIDTH := 240.0
const FISH_PX := 74.0
const PLATE_HEIGHT := 92.0
## Fish nobody has landed yet stay a dark shape.
const SILHOUETTE := Color(0.10, 0.20, 0.25, 0.55)

var _inner: MarginContainer
var _col: VBoxContainer


func setup(title: String, icon_name: String = "") -> void:
	# The button keeps its text for keyboard tools and tests, the rows show it.
	text = title
	clip_text = true
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		add_theme_color_override(state, Color.TRANSPARENT)
	# A pressed card stays paper: its rows are ink and would not read on orange.
	add_theme_stylebox_override("pressed", get_theme_stylebox("hover", "Button"))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inner = MarginContainer.new()
	_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		_inner.add_theme_constant_override("margin_" + side, PAD)
	add_child(_inner)
	_inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_col = VBoxContainer.new()
	_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_col.add_theme_constant_override("separation", 8)
	_inner.add_child(_col)
	_inner.minimum_size_changed.connect(_fit)
	if icon_name != "":
		_col.add_child(icon_rect(icon_name, 34.0))
	var lbl := _label(title, 16, HudIcons.INK, true)
	lbl.name = "CardTitle"


## Grows with its rows, so a longer language never runs over the edge.
func _fit() -> void:
	var need := _inner.get_combined_minimum_size()
	custom_minimum_size = Vector2(minf(need.x, MAX_WIDTH), need.y)


## Fish on a plate of water above the name.
func add_fish(fish: Array[Dictionary], discovered: Dictionary) -> void:
	var plate := fish_plate(fish, discovered)
	_col.add_child(plate)
	_col.move_child(plate, 0)


func add_text(line: String) -> void:
	_label(line, 14, HarborHUD.INK_MUTED, false)


## One "icon, words" row, centred under the name.
func add_fact(icon_name: String, line: String, color: Color = HudIcons.INK) -> void:
	_col.add_child(fact_row(icon_name, line, color))


## Greys out the card and says why, on the card and in the tooltip.
func lock(reason: String) -> void:
	disabled = true
	tooltip_text = reason
	add_fact("lock", reason, HarborHUD.INK_MUTED)
	_col.modulate.a = 0.6


func _label(line: String, font_size: int, color: Color, heavy: bool) -> Label:
	var lbl := Label.new()
	lbl.text = line
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	if heavy:
		lbl.add_theme_font_override("font", HEADING_FONT)
	_col.add_child(lbl)
	return lbl


static func icon_rect(icon_name: String, px: float) -> TextureRect:
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon_name)
	ic.custom_minimum_size = Vector2(px, px)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic


static func fact_row(icon_name: String, line: String, color: Color = HudIcons.INK, font_size: int = 14) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.add_theme_constant_override("separation", 8)
	row.add_child(icon_rect(icon_name, 16.0))
	var lbl := Label.new()
	lbl.text = line
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	row.add_child(lbl)
	return row


static func fish_plate(fish: Array[Dictionary], discovered: Dictionary) -> PanelContainer:
	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.custom_minimum_size.y = PLATE_HEIGHT
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(HudIcons.TEAL, 0.20)
	sb.set_corner_radius_all(8)
	plate.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 0)
	plate.add_child(row)
	for sp: Dictionary in fish:
		var path := str(sp.get("sprite", ""))
		if not ResourceLoader.exists(path):
			continue
		var pic := TextureRect.new()
		pic.texture = load(path) as Texture2D
		pic.custom_minimum_size = Vector2(FISH_PX, FISH_PX)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not discovered.has(str(sp.get("id", ""))):
			pic.modulate = SILHOUETTE
		row.add_child(pic)
	return plate

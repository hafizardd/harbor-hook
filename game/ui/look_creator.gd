class_name LookCreator
extends VBoxContainer
## The rows that make the player's own character (#303): hair, colours, face, outfit and hat.
## Shapes step with the arrow buttons, colours are round swatches. The main menu shows it
## next to the turning preview, the pause menu shows it with a portrait.

signal changed(look_id: String)

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const ROW_LABELS := {
	"hair": "Hair", "hair_color": "Hair color", "skin": "Skin", "face": "Face",
	"outfit": "Outfit", "outfit_color": "Outfit color", "hat": "Hat",
}
const LABEL_WIDTH := 104.0
const ROW_HEIGHT := 30.0
## The skipper a new game starts with.
const STARTER := "me:0,1,1,0,0,0,3"

var look_id := STARTER

var _choice: Array[int] = []
var _rng := RandomNumberGenerator.new()
var _values: Dictionary = {} # row -> Label
var _swatches: Dictionary = {} # row -> Array of Button


func setup(start_look: String) -> void:
	add_theme_constant_override("separation", 4)
	_rng.randomize()
	_choice = CharacterLook.owner_choice(start_look if start_look.begins_with(CharacterLook.OWNER_PREFIX) else STARTER)
	look_id = CharacterLook.owner_id(_choice)
	for i in CharacterLook.OWNER_ROWS.size():
		_add_row(i)
	_show_choice()


## A new random character, never the one on show.
func surprise() -> void:
	var before := look_id
	while look_id == before:
		look_id = CharacterLook.random_owner(_rng)
	_choice = CharacterLook.owner_choice(look_id)
	_show_choice()
	changed.emit(look_id)


func pick(row_name: String, value: int) -> void:
	var i := CharacterLook.OWNER_ROWS.find(row_name)
	var count := CharacterLook.owner_options(row_name).size()
	if i < 0 or count == 0:
		return
	_choice[i] = posmod(value, count)
	look_id = CharacterLook.owner_id(_choice)
	_show_choice()
	changed.emit(look_id)


func _add_row(index: int) -> void:
	var id := CharacterLook.OWNER_ROWS[index]
	var options := CharacterLook.owner_options(id)
	var row := HBoxContainer.new()
	row.name = "Row_" + id
	row.custom_minimum_size.y = ROW_HEIGHT
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	var lbl := Label.new()
	lbl.text = str(ROW_LABELS[id])
	lbl.custom_minimum_size.x = LABEL_WIDTH
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	row.add_child(lbl)
	if not options.is_empty() and (options[0] as Dictionary).has("label"):
		row.add_child(_arrow("Prev_" + id, true, func() -> void: pick(id, _choice[index] - 1)))
		var value := Label.new()
		value.name = "Value"
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		value.add_theme_font_override("font", HEADING_FONT)
		value.add_theme_font_size_override("font_size", 14)
		value.add_theme_color_override("font_color", HudIcons.INK)
		row.add_child(value)
		_values[id] = value
		row.add_child(_arrow("Next_" + id, false, func() -> void: pick(id, _choice[index] + 1)))
		return
	var dots: Array[Button] = []
	for i in options.size():
		var dot := Swatch.new()
		dot.name = "%s_%d" % [id, i]
		dot.paint = Color(str((options[i] as Dictionary)["color"]))
		dot.tooltip_text = Loc.f("%s %d of %d", [str(ROW_LABELS[id]), i + 1, options.size()])
		dot.pressed.connect(func() -> void: pick(id, i))
		row.add_child(dot)
		dots.append(dot)
	_swatches[id] = dots


func _arrow(node_name: String, back: bool, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.custom_minimum_size = Vector2(36, ROW_HEIGHT)
	b.icon = HudIcons.get_icon("chevron_left" if back else "chevron_right")
	b.add_theme_constant_override("icon_max_width", 14)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.tooltip_text = "Previous" if back else "Next"
	b.pressed.connect(on_pressed)
	return b


func _show_choice() -> void:
	for i in CharacterLook.OWNER_ROWS.size():
		var id := CharacterLook.OWNER_ROWS[i]
		if _values.has(id):
			(_values[id] as Label).text = str((CharacterLook.owner_options(id)[_choice[i]] as Dictionary)["label"])
		for k in (_swatches.get(id, []) as Array).size():
			var dot: Swatch = _swatches[id][k]
			dot.picked = k == _choice[i]
			dot.queue_redraw()


## One round colour. The picked one wears a dark ring with a gap, so it does not rely on colour.
class Swatch extends Button:
	var paint := Color.WHITE
	var picked := false

	func _init() -> void:
		custom_minimum_size = Vector2(30, 30)
		flat = true
		for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _draw() -> void:
		var mid := size * 0.5
		draw_circle(mid, 10.0 if not is_hovered() else 11.0, paint, true, -1.0, true)
		draw_circle(mid, 10.0 if not is_hovered() else 11.0, Color(0.16, 0.20, 0.22, 0.45), false, 1.0, true)
		if picked:
			draw_circle(mid, 13.0, HudIcons.INK, false, 2.0, true)
		if has_focus():
			draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), HudIcons.TEAL, false, 2.0)

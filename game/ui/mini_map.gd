class_name MiniMap
extends PanelContainer
## The small map at the bottom left: the name of the area you are in over a
## HarborMap that follows you. A click, or O, opens the big one (MapPanel).

const MAP_SIZE := Vector2(208, 140)

var map: HarborMap

var _hud: HarborHUD
var _area: Label
var _where: String = ""
var _wait: float = 0.0


func setup(p_hud: HarborHUD) -> void:
	_hud = p_hud
	name = "MiniMap"
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	size_flags_vertical = Control.SIZE_SHRINK_END
	add_theme_stylebox_override("panel", _hud._slim_chrome_style(6.0, 6.0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	_area = Label.new()
	_area.name = "MiniMapArea"
	_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_area.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_area.add_theme_font_override("font", HarborHUD.HEADING_FONT)
	_area.add_theme_font_size_override("font_size", 14)
	head.add_child(_area)
	head.add_child(KeyHint.new(PackedStringArray(["O"])))
	map = HarborMap.new()
	map.custom_minimum_size = MAP_SIZE
	col.add_child(map)
	var hit := HarborKit.make_hit_button(2)
	hit.name = "MiniMapButton"
	hit.focus_mode = Control.FOCUS_NONE
	hit.tooltip_text = "Open the map (O)"
	hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hit.pressed.connect(func() -> void: _hud.open_panel("map"))
	map.add_child(hit)
	_hud.place_hinted.connect(map.hint)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or map.guide == null or not is_visible_in_tree():
		return
	_wait = 0.25
	var where := map.guide.area_name(map.guide.focus())
	if where != _where:
		_where = where
		_area.text = where

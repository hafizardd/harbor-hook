class_name MapPanel
extends HudPanel
## The big map of the harbor on screen: every place with its name, who is about and
## where the quest is. Pick a place, then walk there (a branch harbor moves the view).

const MAP_SIZE := Vector2(510, 360)

var map: HarborMap

var _picked: String = ""


func _init() -> void:
	panel_id = "map"


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	super.setup(p_hud, p_sim)
	use_object_shell("paper", "", {"title_dark": true})
	content.add_theme_constant_override("separation", 8)


func get_title() -> String:
	return hud.map_guide.title() if hud.map_guide != null else "Map"


func open() -> void:
	_picked = ""
	if hud.map_guide != null:
		hud.map_guide.forget()
		_picked = str(hud.map_guide.goal().get("id", ""))
	super.open()


func pick(id: String) -> void:
	_picked = id
	refresh()


func _state_signature() -> String:
	return ""


func _build(box: VBoxContainer) -> void:
	if hud.map_guide == null:
		return
	map = HarborMap.new()
	map.name = "BigMap"
	map.whole = true
	map.guide = hud.map_guide
	map.picked = _picked
	map.custom_minimum_size = MAP_SIZE
	box.add_child(map)
	map._aim_at(MAP_SIZE)
	for spec in _stops():
		var hit := HarborKit.make_hit_button(12)
		hit.name = "MapStop_" + str(spec["id"]).replace(":", "_")
		hit.tooltip_text = str(spec["name"])
		hit.size = Vector2(26, 26)
		hit.position = MAP_SIZE * 0.5 + map.offset_of(spec["at"]) - hit.size * 0.5
		hit.pressed.connect(pick.bind(str(spec["id"])))
		map.add_child(hit)
	box.add_child(_slip())
	box.add_child(_legend())


func _stops() -> Array[Dictionary]:
	return hud.map_guide.places() + hud.map_guide.people()


## What was picked, and the way there.
func _slip() -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 40.0
	row.add_theme_constant_override("separation", 12)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	for spec in _stops():
		if str(spec["id"]) != _picked:
			continue
		words.add_child(PaperKit.bold(str(spec["name"]), 16))
		var note := str(spec.get("detail", "Talk"))
		if not bool(spec.get("seen", true)):
			note = "You have not been here yet."
		if note != "":
			words.add_child(PaperKit.body(note, 14, HarborKit.INK_MUTED_DARK))
		var go := Button.new()
		go.name = "MapGoButton"
		go.text = "Walk there" if sim.is_home_view() else "Show me"
		go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hud.style_primary(go)
		go.pressed.connect(func() -> void: hud.map_guide.go(_picked))
		row.add_child(go)
		return row
	words.add_child(PaperKit.body("Choose a place on the map.", 14, HarborKit.INK_MUTED_DARK))
	return row


func _legend() -> Control:
	var row := HBoxContainer.new()
	row.name = "MapLegend"
	row.add_theme_constant_override("separation", 16)
	var specs := []
	if not hud.map_guide.you().is_empty():
		specs.append(["you", "You"])
	if sim.is_home_view():
		specs.append(["goal", "Your quest"])
		specs.append(["ask", "Wants to talk"])
		if sim.places.strict:
			specs.append(["new", "Not visited yet"])
	for spec: Array in specs:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 4)
		row.add_child(item)
		var sign_box := MapSign.new()
		sign_box.kind = str(spec[0])
		item.add_child(sign_box)
		item.add_child(PaperKit.body(str(spec[1]), 12, HarborKit.INK_MUTED_DARK))
	return row


## One sign of the map, for the legend.
class MapSign extends HarborMap:
	var kind: String = ""

	func _init() -> void:
		super._init()
		clip_contents = false
		custom_minimum_size = Vector2(18, 20)

	func _draw() -> void:
		var c := size * 0.5
		match kind:
			"you":
				_draw_you(c, -PI * 0.5)
			"goal":
				draw_circle(c, 7.0, HarborKit.ORANGE_MAIN, true, -1.0, true)
				draw_circle(c, 2.8, DISC, true, -1.0, true)
			"ask":
				draw_circle(c, 6.0, HarborKit.ORANGE_MAIN, true, -1.0, true)
				draw_line(c + Vector2(0.0, -3.4), c + Vector2(0.0, 0.8), Color.WHITE, 2.0, true)
				draw_circle(c + Vector2(0.0, 3.2), 1.1, Color.WHITE)
			"new":
				draw_circle(c, 7.0, Color("#E4DCC8"), true, -1.0, true)
				draw_circle(c, 7.0, Color(INK, 0.45), false, 1.5, true)
				draw_circle(c + Vector2(5.0, -5.0), 3.0, HarborKit.ORANGE_MAIN, true, -1.0, true)

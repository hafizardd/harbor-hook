class_name RecordBoard
extends Node3D
## Clay-toy Nordic weathered-timber notice board on the pier entrance (#217).
## Displays the player's top showcase catch (latest/heaviest legendary, else
## heaviest recorded species) and opens the Logbook directly to that species.

const HITBOX_NAME := "RecordBoardHitbox"
const ACTION := "record_board"
const BOARD_WIDTH := 0.96
const BOARD_HEIGHT := 0.58
const BOARD_Y := 1.04
const HOVER_HEIGHT := 1.66

var sim: HarborSim
var _header_label: SignLabel
var _species_label: SignLabel
var _weight_label: SignLabel
var _legend_crest: MeshInstance3D
var _hitbox: StaticBody3D
var _highlight: Dictionary = {}
var _last_key: String = ""
var _primed: bool = false


func _init() -> void:
	name = "RecordBoard"


func setup(p_sim: HarborSim) -> void:
	sim = p_sim
	_build_geometry()
	_build_labels()
	_build_hitbox()
	sync()
	_primed = true


func get_hitbox() -> StaticBody3D:
	return _hitbox


func get_highlight() -> Dictionary:
	return _highlight.duplicate(true)


func get_display_text() -> String:
	var lines: PackedStringArray = PackedStringArray()
	for lbl: SignLabel in [_header_label, _species_label, _weight_label]:
		if lbl != null and lbl.text != "":
			lines.append(Loc.t(lbl.text))
	return "\n".join(lines)


func sync() -> void:
	if sim == null or sim.town == null:
		return
	var next: Dictionary = sim.town.get_catch_highlight()
	var next_key := "%s|%.2f|%s|%s" % [
		str(next.get("species_id", "")),
		float(next.get("weight_kg", 0.0)),
		str(next.get("morph", "normal")),
		str(bool(next.get("is_legendary", false))),
	]
	var changed := next_key != _last_key
	_last_key = next_key
	_highlight = next

	if next.is_empty():
		_set_sign(_header_label, "Pier Records", HarborArt.TIMBER_DARK)
		_set_sign(_species_label, "Cast a line!", HarborArt.TIMBER_DARK)
		_set_sign(_weight_label, "", HarborArt.TIMBER_DARK)
		if _legend_crest != null:
			_legend_crest.visible = false
		if _hitbox != null:
			_hitbox.set_meta("hover_text", "Pier Record Board\nCast a line to post your first catch")
	else:
		var is_leg := bool(next.get("is_legendary", false))
		var sp_name := str(next.get("species_name", ""))
		var morph := str(next.get("morph", "normal"))
		var weight := float(next.get("weight_kg", 0.0))
		var shown_name := SpeciesDB.display_name(sp_name, morph)
		var header_txt := "Legend Catch" if is_leg else "Pier Record"
		var header_col := Color(0.58, 0.34, 0.04) if is_leg else HarborArt.TIMBER_DARK
		_set_sign(_header_label, header_txt, header_col)
		_set_sign(_species_label, shown_name, HarborArt.TIMBER_DARK)
		_set_sign(_weight_label, "%.2f kg" % weight, HarborArt.TIMBER_DARK)
		if _legend_crest != null:
			_legend_crest.visible = is_leg
		if _hitbox != null:
			var hover := Loc.f("Pier Record Board\nLegend: %s (%.2f kg)", [shown_name, weight]) if is_leg else Loc.f("Pier Record Board\n%s (%.2f kg)", [shown_name, weight])
			_hitbox.set_meta("hover_text", hover)

	if changed and _primed and is_inside_tree():
		HarborArt.bounce(self, 0.08)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and sim != null and is_node_ready():
		sync()


func _build_geometry() -> void:
	var frame := Node3D.new()
	frame.name = "BoardFrame"
	add_child(frame)

	var post_mat := HarborArt.mat(HarborArt.TIMBER_DARK, 0.92)
	var trim_mat := HarborArt.mat(HarborArt.TIMBER, 0.90)
	var light_mat := HarborArt.mat(HarborArt.TIMBER_LIGHT, 0.88)
	var stone_mat := HarborArt.mat(HarborArt.STONE, 0.94)
	var roof_mat := HarborArt.mat(HarborArt.ROOF_DARK, 0.88)
	var paper_mat := HarborArt.mat(HarborArt.CREAM, 0.92)

	# Small stone footings + weathered posts
	for px: float in [-0.46, 0.46]:
		frame.add_child(HarborArt.box("Footing", Vector3(0.18, 0.10, 0.18), Vector3(px, 0.05, 0.0), stone_mat))
		frame.add_child(HarborArt.box("Post", Vector3(0.09, 1.38, 0.09), Vector3(px, 0.72, 0.0), post_mat))

	# Cross rails and framed notice panel
	frame.add_child(HarborArt.box("BackPanel", Vector3(BOARD_WIDTH, BOARD_HEIGHT, 0.06), Vector3(0.0, BOARD_Y, -0.01), trim_mat))
	frame.add_child(HarborArt.box("PaperFace", Vector3(BOARD_WIDTH - 0.10, BOARD_HEIGHT - 0.10, 0.02), Vector3(0.0, BOARD_Y, 0.022), paper_mat))
	frame.add_child(HarborArt.box("TopTrim", Vector3(BOARD_WIDTH + 0.08, 0.06, 0.09), Vector3(0.0, BOARD_Y + BOARD_HEIGHT * 0.5 + 0.01, 0.005), post_mat))
	frame.add_child(HarborArt.box("BotTrim", Vector3(BOARD_WIDTH + 0.08, 0.07, 0.11), Vector3(0.0, BOARD_Y - BOARD_HEIGHT * 0.5 - 0.015, 0.015), light_mat))

	# Small pitched roof cap shielding the board from coastal rain
	frame.add_child(HarborArt.box("RoofEaves", Vector3(1.18, 0.05, 0.34), Vector3(0.0, 1.40, 0.02), post_mat))
	frame.add_child(HarborArt.gable_roof("RoofCap", 1.22, 0.38, 0.19, Vector3(0.0, 1.515, 0.02), roof_mat))

	# Flatten all solid matte primitives into one shadow-free draw call.
	HarborArt.merge_static(frame, "BoardMesh", false)

	# Optional ochre brass crest toggled only when showcasing a legendary catch.
	_legend_crest = HarborArt.box("LegendCrest", Vector3(0.22, 0.06, 0.03), Vector3(0.0, BOARD_Y + BOARD_HEIGHT * 0.5 + 0.02, 0.052), HarborArt.mat(HarborArt.SHED_OCHRE, 0.65))
	_legend_crest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_legend_crest.visible = false
	add_child(_legend_crest)

	add_child(HarborArt.blob_shadow(0.58, 0.32))


func _build_labels() -> void:
	_header_label = SignLabel.make("Pier Records", 24, 0.0038, BOARD_WIDTH - 0.10)
	_header_label.name = "HeaderSign"
	_header_label.position = Vector3(0.0, BOARD_Y + 0.15, 0.036)
	_header_label.no_depth_test = false
	add_child(_header_label)

	_species_label = SignLabel.make("Cast a line!", 30, 0.0042, BOARD_WIDTH - 0.10)
	_species_label.name = "SpeciesSign"
	_species_label.position = Vector3(0.0, BOARD_Y + 0.005, 0.036)
	_species_label.no_depth_test = false
	add_child(_species_label)

	_weight_label = SignLabel.make("", 26, 0.0040, BOARD_WIDTH - 0.10)
	_weight_label.name = "WeightSign"
	_weight_label.position = Vector3(0.0, BOARD_Y - 0.135, 0.036)
	_weight_label.no_depth_test = false
	add_child(_weight_label)


func _build_hitbox() -> void:
	_hitbox = StaticBody3D.new()
	_hitbox.name = HITBOX_NAME
	_hitbox.position = Vector3(0.0, 0.80, 0.0)
	_hitbox.set_meta("diorama_action", ACTION)
	_hitbox.set_meta("hover_text", "Pier Record Board\nCast a line to post your first catch")
	_hitbox.set_meta("follow_node", self)
	_hitbox.set_meta("hover_height", HOVER_HEIGHT)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.18, 1.60, 0.44)
	cs.shape = shape
	_hitbox.add_child(cs)
	add_child(_hitbox)


func _set_sign(lbl: SignLabel, text: String, color: Color) -> void:
	if lbl == null:
		return
	lbl.text = text
	lbl.modulate = color
	lbl.visible = text != ""
	lbl.notification(NOTIFICATION_TRANSLATION_CHANGED)

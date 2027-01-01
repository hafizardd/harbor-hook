class_name CatchTag
extends Control
## The moment a fish is landed: the fish itself, large over the water, with a
## paper tag on a string at its mouth. A first catch or a record gets a banner
## and light behind it; an ordinary fish stays calm.

signal continue_pressed
signal photo_pressed

const STAGE := Vector2(1080.0, 600.0)
const FISH_RECT := Rect2(10.0, 58.0, 770.0, 475.0)
const TAG_AT := Vector2(786.0, 156.0)
const TAG_WIDTH := 272.0
const TAG_TILT := 2.5
const INK := Color(0.11, 0.17, 0.19)
const MUTED := Color(0.337, 0.408, 0.424)
const PAPER := Color("#FAF2E1")
const TWINE := Color(0.79, 0.66, 0.45)
const BRASS := Color(0.70, 0.49, 0.10)
const ACCENT := Color(0.76, 0.27, 0.07)

var clean_row: Control
var clean_label: Label
## Set by the game: what this fish sells for today, 0 when nobody buys it.
var appraise: Callable

var _stage: Control
var _rays: Rays
var _string: Control
var _svc: SubViewportContainer
var _view: SubViewport
var _cam: Camera3D
var _turntable: Node3D
var _mesh: MeshInstance3D
var _mouth := Vector3.ZERO
var _tag: TagPaper
var _banner: PanelContainer
var _banner_label: Label
var _banner_note: Label
var _title: Label
var _stars: Array[TextureRect] = []
var _rarity: Label
var _kind_label: Label
var _weight: Label
var _length: Label
var _grade_ring: PanelContainer
var _grade: Label
var _worth_row: Control
var _worth: Label
var _handling: Label
var _xp: Label
var _continue: Button
var _shown_secs := -99
var _time := 0.0
var _enter: Tween


func _init() -> void:
	name = "ResultCard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := TextureRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.texture = _shade_texture()
	add_child(shade)
	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.size = STAGE
	add_child(_stage)
	_rays = Rays.new()
	_rays.position = FISH_RECT.get_center()
	_stage.add_child(_rays)
	_build_fish()
	_build_banner()
	_string = Control.new()
	_string.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_string.draw.connect(_draw_string)
	_stage.add_child(_string) # behind the paper, it comes out through the eyelet
	_build_tag()
	_build_buttons()
	resized.connect(_fit)
	_fit()


## Keeps the whole scene on screen with a large interface size or a narrow window.
func _fit() -> void:
	var k := minf(1.0, minf(size.x / (STAGE.x + 20.0), size.y / (STAGE.y + 20.0)))
	_stage.scale = Vector2.ONE * k
	_stage.position = ((size - STAGE * k) * 0.5).round()


func show_catch(e: Dictionary, db: SpeciesDB, old_best: float) -> void:
	var is_first := bool(e.get("is_first", false))
	var is_record := bool(e.get("is_record", false))
	_banner.visible = is_first or is_record
	_banner_note.visible = _banner.visible
	_rays.visible = _banner.visible
	_banner_label.text = "First catch!" if is_first else "New record!"
	var gain := float(e.get("weight_kg", 0.0)) - old_best
	_banner_note.text = "A new page in your Logbook" if is_first else (Loc.f("%.2f kg heavier than your old best", gain) if old_best > 0.0 and gain >= 0.005 else "Your heaviest yet")

	var morph := str(e.get("morph", "normal"))
	_title.text = SpeciesDB.display_name(str(e.get("species_name", "Unknown fish")), morph)
	var rarity := str(e.get("rarity", "common"))
	var color: Color = SpeciesDB.RARITY_COLOR.get(rarity, Color(0.56, 0.66, 0.72))
	var count := clampi(int(SpeciesDB.RARITY_STARS.get(rarity, 1)), 1, 5)
	for i in _stars.size():
		_stars[i].visible = i < count
		_stars[i].modulate = color
	_rarity.text = str(SpeciesDB.RARITY_LABEL.get(rarity, "Common"))
	_rarity.add_theme_color_override("font_color", color.darkened(0.42))
	_kind_label.visible = bool(e.get("released", false)) or (morph != "normal" and morph != "")
	_kind_label.text = "Released" if bool(e.get("released", false)) else morph.capitalize()

	_weight.text = Loc.f("%.2f kg", float(e.get("weight_kg", 0.0)))
	_length.text = Loc.f("%.1f cm long", float(e.get("length_cm", 0.0)))
	var grade := str(e.get("grade", "C"))
	var grade_color: Color = FishingHUD.GRADE_COLORS.get(grade, FishingHUD.GRADE_COLORS["C"])
	_grade.text = grade
	_grade.add_theme_color_override("font_color", grade_color)
	_grade_ring.add_theme_stylebox_override("panel", _ring(grade_color))

	var price := 0.0
	if appraise.is_valid() and not bool(e.get("released", false)) and not bool(e.get("is_legendary", false)):
		price = float(appraise.call(e))
	_worth_row.visible = price >= 1.0
	_worth.text = Money.text(roundf(price))
	var handled := int(round(float(e.get("handling", 0.0)) * 100.0))
	_handling.text = "%d%%" % handled
	_handling.add_theme_color_override("font_color", FishingHUD.GRADE_COLORS["A"] if handled >= 80 else INK)
	var clean := int(e.get("clean", 0))
	clean_row.visible = clean > 0
	clean_label.text = Loc.f("+%d%% price", int(round(CatchResult.CLEAN_PRICE * 100.0 * float(clean))))
	_xp.text = Loc.f("+%d XP", int(e.get("xp", 0)))

	_show_fish(str(e.get("species_id", "")), morph, db)
	_shown_secs = -99
	_time = 0.0
	visible = true
	_tag.reset_size()
	_play_entrance()


## Seconds until the player may go on, 0 when they may.
func set_hold(left: float) -> void:
	var secs := ceili(left) if left > 0.0 else 0
	if secs == _shown_secs:
		return
	_shown_secs = secs
	_continue.disabled = secs > 0
	_continue.text = Loc.f("Keep fishing in %d", secs) if secs > 0 else "Keep fishing (Space)"


func forget_text() -> void:
	_shown_secs = -99


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if not HudMotion.is_reduced(self):
		# It turns its flank to you and back, so it is never seen end on.
		_turntable.rotation.y = -0.1 + sin(_time * 0.8) * 0.5
		_rays.rotation = _time * 0.05
	_string.queue_redraw()


func _play_entrance() -> void:
	if _enter != null:
		_enter.kill()
	_svc.scale = Vector2.ONE
	_tag.rotation_degrees = TAG_TILT
	_tag.modulate.a = 1.0
	modulate.a = 1.0
	if HudMotion.is_reduced(self):
		return
	_svc.scale = Vector2.ONE * 0.8
	_tag.rotation_degrees = -16.0
	_tag.modulate.a = 0.0
	modulate.a = 0.0
	_enter = create_tween().set_parallel()
	_enter.tween_property(self, "modulate:a", 1.0, 0.15)
	_enter.tween_property(_svc, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_enter.tween_property(_tag, "modulate:a", 1.0, 0.15).set_delay(0.15)
	_enter.tween_property(_tag, "rotation_degrees", TAG_TILT, 0.7).set_delay(0.15).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


# ------------------------------------------------------------------ fish ----

func _build_fish() -> void:
	_svc = SubViewportContainer.new()
	_svc.position = FISH_RECT.position
	_svc.size = FISH_RECT.size
	_svc.pivot_offset = FISH_RECT.size * 0.5
	_svc.stretch = true
	_svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_svc)
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	var settings := get_node_or_null("/root/Settings")
	_view.msaa_3d = settings.call("get_viewport_msaa") as Viewport.MSAA if settings != null and settings.has_method("get_viewport_msaa") else Viewport.MSAA_2X
	_svc.add_child(_view)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.84, 0.87, 0.90)
	env.ambient_light_energy = 0.68
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.08
	var world := WorldEnvironment.new()
	world.environment = env
	_view.add_child(world)
	_cam = Camera3D.new()
	_cam.fov = 34.0
	_cam.look_at_from_position(Vector3(0.0, 0.10, 1.15), Vector3.ZERO, Vector3.UP)
	_view.add_child(_cam)
	for spec: Array in [[Vector3(-34, 28, 0), Color(1.0, 0.97, 0.92), 1.2], [Vector3(16, -145, 0), Color(0.78, 0.88, 1.0), 0.62], [Vector3(-12, 165, 0), Color(0.90, 0.96, 1.0), 0.52]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = spec[0]
		light.light_color = spec[1]
		light.light_energy = spec[2]
		_view.add_child(light)
	_turntable = Node3D.new()
	_view.add_child(_turntable)
	_mesh = MeshInstance3D.new()
	_mesh.name = "TurntableFish"
	_turntable.add_child(_mesh)
	# Drawn once unseen, so the shader for these three lights is ready before the
	# first fish is landed (#109: it froze a browser for 0.6 s).
	var sample := {"id": "cod", "body": "slim", "color": "#6d8892", "belly_color": "#ebeae2", "pattern": "mottled", "sheen": 0.55}
	_mesh.mesh = FishMeshBuilder.mesh_for(sample, "normal")
	_mesh.material_override = FishMaterials.surface_material(sample, "normal")
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _show_fish(species_id: String, morph: String, db: SpeciesDB) -> void:
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_turntable.rotation.y = -0.1
	var sp := db.get_by_id(species_id) if db != null else {}
	if sp.is_empty():
		return
	var mesh := FishMeshBuilder.mesh_for(sp, morph)
	_mesh.mesh = mesh
	_mesh.material_override = FishMaterials.surface_material(sp, morph)
	var box := mesh.get_aabb()
	var fit := 1.02 / maxf(0.25, maxf(box.size.x, maxf(box.size.y, box.size.z)))
	# A flatfish shows its back, or there would be only an edge to see.
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(58.0)) if box.size.y < box.size.z * 0.6 and box.size.x > box.size.z else Basis.IDENTITY
	_mesh.basis = tilt.scaled(Vector3.ONE * fit)
	_mesh.position = -(tilt * box.get_center()) * fit
	_mouth = Vector3(box.size.x * 0.47 * fit, 0.0, 0.0) if box.size.x >= box.size.z else Vector3(0.0, 0.0, box.size.z * 0.47 * fit)


# ------------------------------------------------------------------- tag ----

func _build_banner() -> void:
	_banner = PanelContainer.new()
	_banner.name = "CatchBanner"
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = BRASS
	sb.border_color = BRASS.darkened(0.3)
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 24.0
	sb.content_margin_right = 24.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 6.0
	_banner.add_theme_stylebox_override("panel", sb)
	var holder := VBoxContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_theme_constant_override("separation", 6)
	holder.position = Vector2(FISH_RECT.position.x, 14.0)
	holder.size = Vector2(FISH_RECT.size.x, 80.0)
	_stage.add_child(holder)
	_banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.add_child(_banner)
	_banner_label = _text(_banner, 24, HarborKit.title_font(24), Color("#FFF6E6"))
	_banner_note = _text(holder, 16, HarborKit.font_heading(), Color("#FFF6E6"))
	_banner_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_note.add_theme_color_override("font_outline_color", Color(0.03, 0.14, 0.18, 0.85))
	_banner_note.add_theme_constant_override("outline_size", 6)


func _build_tag() -> void:
	_tag = TagPaper.new()
	_tag.name = "CatchPaper"
	_tag.position = TAG_AT
	_tag.custom_minimum_size = Vector2(TAG_WIDTH, 0.0)
	_tag.pivot_offset = TagPaper.HOLE
	_tag.rotation_degrees = TAG_TILT
	_stage.add_child(_tag)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 4)
	_tag.add_child(v)
	_title = _text(v, 24, HarborKit.title_font(24), INK)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.custom_minimum_size = Vector2(TAG_WIDTH - 44.0, 0.0)
	var rarity_row := _row(v, 2)
	for i in 5:
		var star := TextureRect.new()
		star.texture = HudIcons.get_icon("star", Color.WHITE)
		star.custom_minimum_size = Vector2(16, 16)
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rarity_row.add_child(star)
		_stars.append(star)
	_rarity = _text(rarity_row, 14, HarborKit.font_heading(), INK)
	_kind_label = _text(rarity_row, 14, HarborKit.font_heading(), BRASS.darkened(0.2))
	_kind_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kind_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	var measures := _row(v, 8)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	measures.add_child(col)
	_weight = _text(col, 28, HarborKit.font_hand(), INK)
	_length = _text(col, 20, HarborKit.font_hand(), INK)
	# A container would straighten the stamp, so it hangs in a plain holder.
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.custom_minimum_size = Vector2(72, 72)
	measures.add_child(holder)
	_grade_ring = PanelContainer.new()
	_grade_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grade_ring.size = Vector2(68, 68)
	_grade_ring.pivot_offset = Vector2(34, 34)
	_grade_ring.rotation_degrees = -12.0
	holder.add_child(_grade_ring)
	_grade = _text(_grade_ring, 28, HarborKit.title_font(28), INK)
	_grade.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_grade.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	v.add_child(HarborKit.make_dashed_divider(Color(TWINE, 0.9), 6.0, 4.0))
	_worth = _fact(v, "Worth about", INK, 16)
	_worth_row = _worth.get_parent() as Control
	_handling = _fact(v, "Handling", INK, 14)
	clean_label = _fact(v, "Clean fight", FishingHUD.GRADE_COLORS["A"], 14)
	clean_row = clean_label.get_parent() as Control
	_xp = _fact(v, "Experience", ACCENT, 14)


func _build_buttons() -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.position = Vector2(FISH_RECT.position.x, 532.0)
	row.size = Vector2(FISH_RECT.size.x, 44.0)
	_stage.add_child(row)
	var photo := Button.new()
	photo.name = "PhotoButton"
	photo.text = "Take a Photo (K)"
	photo.icon = HudIcons.get_icon("camera")
	photo.add_theme_constant_override("icon_max_width", 18)
	photo.focus_mode = Control.FOCUS_NONE
	photo.pressed.connect(func() -> void: photo_pressed.emit())
	row.add_child(photo)
	_continue = Button.new()
	_continue.name = "ContinueButton"
	_continue.theme_type_variation = &"HarborMainButton"
	_continue.custom_minimum_size = Vector2(230, 44)
	_continue.focus_mode = Control.FOCUS_NONE
	_continue.pressed.connect(func() -> void: continue_pressed.emit())
	row.add_child(_continue)


func _draw_string() -> void:
	if _cam == null or _view.size.x < 2:
		return
	var at := _cam.unproject_position(_turntable.transform * _mouth) * (_svc.size / Vector2(_view.size))
	var from := _svc.position + _svc.pivot_offset + (at - _svc.pivot_offset) * _svc.scale
	var hole := _tag.position + TagPaper.HOLE
	var pts := PackedVector2Array()
	var sag := 30.0 + from.distance_to(hole) * 0.16
	for i in 19:
		var t := float(i) / 18.0
		pts.append(from.lerp(hole, t) + Vector2(0.0, sin(t * PI) * sag))
	_string.draw_polyline(pts, TWINE.darkened(0.35), 6.0, true)
	_string.draw_polyline(pts, TWINE, 3.5, true)
	_string.draw_circle(from, 5.0, TWINE.darkened(0.2), true, -1.0, true)


func _row(parent: Node, gap: int) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", gap)
	parent.add_child(h)
	return h


func _fact(parent: Node, caption: String, color: Color, font_size: int) -> Label:
	var row := _row(parent, 8)
	var cap := _text(row, 14, HarborKit.font_body(), MUTED)
	cap.text = caption
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return _text(row, font_size, HarborKit.font_heading(), color)


func _text(parent: Node, font_size: int, font: Font, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _ring(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color, 0.08)
	sb.border_color = color
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(34)
	sb.anti_aliasing_size = 1.5
	return sb


static func _shade_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.15, 0.20, 0.12))
	g.set_color(1, Color(0.02, 0.15, 0.20, 0.68))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 128
	t.height = 72
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.44, 0.48)
	t.fill_to = Vector2(1.0, 0.95)
	return t


## Paper with clipped top corners and a brass eyelet.
class TagPaper extends MarginContainer:
	const HOLE := Vector2(44.0, 24.0)
	const CUT := 40.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side: String in ["left", "right"]:
			add_theme_constant_override("margin_" + side, 20)
		add_theme_constant_override("margin_top", 44)
		add_theme_constant_override("margin_bottom", 16)

	func _draw() -> void:
		var shape := PackedVector2Array([Vector2(CUT, 0), Vector2(size.x - CUT, 0), Vector2(size.x, CUT * 0.8), size, Vector2(0, size.y), Vector2(0, CUT * 0.8)])
		var shadow := PackedVector2Array()
		for p in shape:
			shadow.append(p + Vector2(3, 7))
		draw_colored_polygon(shadow, Color(0.02, 0.10, 0.13, 0.35))
		draw_colored_polygon(shape, PAPER)
		shape.append(shape[0])
		draw_polyline(shape, TWINE, 1.5, true)
		draw_circle(HOLE, 11.0, BRASS, true, -1.0, true)
		draw_circle(HOLE, 6.0, Color(0.06, 0.20, 0.24), true, -1.0, true)
		draw_circle(HOLE - Vector2(2, 0), 4.0, TWINE, true, -1.0, true)


## Slow beams of light behind a fish worth remembering.
class Rays extends Control:
	const COUNT := 18
	const REACH := 420.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var near := Color(1.0, 0.92, 0.66, 0.26)
		var far := Color(1.0, 0.92, 0.66, 0.0)
		for i in COUNT:
			var a := TAU * float(i) / float(COUNT)
			draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2.from_angle(a - 0.08) * REACH, Vector2.from_angle(a + 0.08) * REACH]),
				PackedColorArray([near, far, far]))

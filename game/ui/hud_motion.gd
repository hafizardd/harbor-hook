class_name HudMotion
extends Control
## Cozy tactile UI motion layer (M17 #100, PLAN §13.3):
## - Coin fly-to-counter arcs on sales
## - Crate grade flip badges on spoil / grade change
## - Quest / milestone completion banner spring
## - Golden level-up star burst on crew portraits & owner level pill
## Every tween checks Settings.is_reduce_motion() and degrades gracefully.

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const GRADE_COLORS := {
	"A": Color(0.184, 0.561, 0.384),
	"B": Color(0.18, 0.50, 0.54),
	"C": Color(0.78, 0.54, 0.18),
	"D": Color(0.45, 0.48, 0.50),
}

var coins_spawned: int = 0
var flips_played: int = 0
var bursts_played: int = 0
var banners_animated: int = 0


func _ready() -> void:
	name = "HudMotionLayer"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Safe lookup that works inside -s headless tests before autoloads compile.
static func is_reduced(node: Node) -> bool:
	if node == null or not node.is_inside_tree():
		return false
	var settings := node.get_node_or_null("/root/Settings")
	if settings != null and settings.has_method("is_reduce_motion"):
		return bool(settings.call("is_reduce_motion"))
	return false


## A small spring from almost full size, `delay` seconds from now. Nothing moves
## with reduced motion.
static func pop_in(ctrl: Control, delay: float = 0.0) -> void:
	if is_reduced(ctrl) or not ctrl.is_inside_tree():
		return
	ctrl.pivot_offset = ctrl.size * 0.5
	ctrl.scale = Vector2(0.8, 0.8)
	ctrl.modulate.a = 0.0
	var tw := ctrl.create_tween().set_parallel(true)
	tw.tween_property(ctrl, "scale", Vector2.ONE, 0.25).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(ctrl, "modulate:a", 1.0, 0.14).set_delay(delay)


func active_fx_count() -> int:
	return get_child_count()


## Flies 3-6 coin chips along curved arcs into `target_ctrl` (TopLeft Cash pill).
func play_coin_fly(from_pos: Vector2, target_ctrl: Control, amount: float) -> void:
	if not is_inside_tree() or target_ctrl == null:
		return
	var dst := target_ctrl.get_global_rect().get_center()
	if dst == Vector2.ZERO:
		dst = Vector2(64.0, 26.0)
	if is_reduced(self):
		return
	var count := clampi(int(round(amount / 18.0)) + 2, 3, 6)
	var coin_tex := HudIcons.get_icon("coin")
	for i in range(count):
		var chip := TextureRect.new()
		chip.name = "FlyCoin_%d" % i
		chip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		chip.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		chip.texture = coin_tex
		chip.custom_minimum_size = Vector2(18, 18)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(chip)
		chip.size = Vector2(18, 18)
		var start := from_pos + Vector2(randf_range(-24.0, 24.0), randf_range(-16.0, 16.0))
		chip.global_position = start - Vector2(9, 9)
		chip.scale = Vector2(0.5, 0.5)
		chip.pivot_offset = Vector2(9, 9)
		coins_spawned += 1

		var delay := float(i) * 0.045
		var mid := start.lerp(dst, 0.45) + Vector2(randf_range(-42.0, 42.0), -randf_range(38.0, 74.0))
		var tw := chip.create_tween()
		if delay > 0.0:
			tw.tween_interval(delay)
		tw.set_parallel(true)
		tw.tween_property(chip, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_method(func(t: float) -> void:
			if not is_instance_valid(chip):
				return
			var p0 := start.lerp(mid, t)
			var p1 := mid.lerp(dst, t)
			chip.global_position = p0.lerp(p1, t) - Vector2(9, 9)
		, 0.0, 1.0, 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tw.chain().tween_callback(func() -> void:
			if is_instance_valid(chip):
				chip.queue_free()
			if i == count - 1 and is_instance_valid(target_ctrl):
				_pop_counter(target_ctrl)
		)


func _pop_counter(ctrl: Control) -> void:
	if is_reduced(self) or ctrl == null or not is_instance_valid(ctrl):
		return
	ctrl.pivot_offset = ctrl.size * 0.5
	var tw := ctrl.create_tween()
	tw.tween_property(ctrl, "scale", Vector2(1.16, 1.16), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ctrl, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Tactile crate grade flip card (e.g. Grade A -> Grade B) near anchor_ctrl.
func play_grade_flip(from_grade: String, to_grade: String, species_name: String, anchor_ctrl: Control = null) -> void:
	if not is_inside_tree():
		return
	flips_played += 1
	var reduced := is_reduced(self)
	var card := PanelContainer.new()
	card.name = "GradeFlipCard"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var from_col: Color = GRADE_COLORS.get(from_grade, GRADE_COLORS["B"])
	var to_col: Color = GRADE_COLORS.get(to_grade, GRADE_COLORS["C"])
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.988, 0.969, 0.925, 0.96)
	sb.border_color = from_col
	sb.set_border_width_all(2)
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 6.0
	card.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)

	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_sb := StyleBoxFlat.new()
	badge_sb.bg_color = from_col
	badge_sb.border_color = from_col.darkened(0.25)
	badge_sb.set_border_width_all(1)
	badge_sb.border_width_bottom = 2
	badge_sb.set_corner_radius_all(6)
	badge_sb.content_margin_left = 7.0
	badge_sb.content_margin_right = 7.0
	badge_sb.content_margin_top = 2.0
	badge_sb.content_margin_bottom = 2.0
	badge.add_theme_stylebox_override("panel", badge_sb)
	row.add_child(badge)

	var glbl := Label.new()
	glbl.text = to_grade.capitalize() if reduced else from_grade
	glbl.add_theme_font_override("font", HEADING_FONT)
	glbl.add_theme_font_size_override("font_size", 14)
	glbl.add_theme_color_override("font_color", Color.WHITE)
	badge.add_child(glbl)

	var txt := Label.new()
	txt.text = Loc.f("%s: %s to %s", [species_name, from_grade, to_grade])
	txt.add_theme_font_override("font", HEADING_FONT)
	txt.add_theme_font_size_override("font_size", 12)
	txt.add_theme_color_override("font_color", Color(0.11, 0.17, 0.19))
	row.add_child(txt)

	add_child(card)
	var vp_sz := get_viewport_rect().size
	var pos := Vector2(vp_sz.x - 240.0, 128.0)
	if anchor_ctrl != null and is_instance_valid(anchor_ctrl) and anchor_ctrl.is_visible_in_tree():
		var r := anchor_ctrl.get_global_rect()
		pos = Vector2(clampf(r.position.x - 18.0, 16.0, vp_sz.x - 240.0), clampf(r.position.y, 76.0, vp_sz.y - 120.0))
	pos.x = minf(pos.x, vp_sz.x - card.get_combined_minimum_size().x - 16.0)
	card.global_position = pos
	# "Spoiled" is wider than the letter it replaces.
	card.resized.connect(func() -> void: card.position.x = minf(card.position.x, vp_sz.x - card.size.x - 16.0))

	if reduced:
		sb.border_color = to_col
		badge_sb.bg_color = to_col
		badge_sb.border_color = to_col.darkened(0.25)
		var tw_r := card.create_tween()
		tw_r.tween_interval(1.6)
		tw_r.tween_callback(card.queue_free)
		return

	badge.pivot_offset = Vector2(12, 12)
	card.modulate.a = 0.0
	var tw := card.create_tween()
	tw.tween_property(card, "modulate:a", 1.0, 0.14)
	tw.tween_interval(0.12)
	# Horizontal flip: 1 -> 0, swap grade color & letter, 0 -> 1
	tw.tween_property(badge, "scale:x", 0.02, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(glbl):
			return
		glbl.text = to_grade.capitalize()
		badge_sb.bg_color = to_col
		badge_sb.border_color = to_col.darkened(0.25)
		sb.border_color = to_col
	)
	tw.tween_property(badge, "scale:x", 1.0, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.2)
	tw.tween_property(card, "modulate:a", 0.0, 0.28)
	tw.tween_callback(card.queue_free)


## Golden star radial burst over a crew portrait or level pill (PLAN §13.3).
func play_level_up_burst(target_ctrl: Control, tag_text: String = "") -> void:
	if not is_inside_tree() or target_ctrl == null or not is_instance_valid(target_ctrl):
		return
	bursts_played += 1
	var center := target_ctrl.get_global_rect().get_center()
	if center == Vector2.ZERO:
		center = Vector2(220.0, 180.0)
	if is_reduced(self):
		return
	_pop_counter(target_ctrl)
	# The stars stay on screen: a pill at the edge throws them inwards.
	var screen := get_viewport_rect().grow(-10.0)
	var star_tex := HudIcons.get_icon("star", HudIcons.GOLD)
	var rays := 7
	for i in range(rays):
		var star := TextureRect.new()
		star.name = "LevelStar_%d" % i
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		star.texture = star_tex
		star.custom_minimum_size = Vector2(16, 16)
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(star)
		star.size = Vector2(16, 16)
		star.pivot_offset = Vector2(8, 8)
		star.global_position = center - Vector2(8, 8)
		star.scale = Vector2(0.3, 0.3)

		var ang := TAU * float(i) / float(rays) + randf_range(-0.18, 0.18)
		var dist := randf_range(28.0, 46.0)
		var end_pos := center + Vector2(cos(ang), sin(ang)) * dist
		end_pos = end_pos.clamp(screen.position, screen.end) - Vector2(8, 8)
		var tw := star.create_tween().set_parallel(true)
		tw.tween_property(star, "global_position", end_pos, 0.52).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(star, "scale", Vector2(1.15, 1.15), 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(star, "rotation", randf_range(-1.4, 1.4), 0.52)
		tw.tween_property(star, "modulate:a", 0.0, 0.24).set_delay(0.28)
		tw.chain().tween_callback(star.queue_free)

	if tag_text != "":
		var lbl := Label.new()
		lbl.text = tag_text
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_theme_font_override("font", HEADING_FONT)
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
		lbl.add_theme_color_override("font_outline_color", Color(0.99, 0.97, 0.92))
		lbl.add_theme_constant_override("outline_size", 5)
		add_child(lbl)
		# It rises over the target, or beside it when there is no room above.
		var tag_size := lbl.get_combined_minimum_size()
		var rise := 40.0
		var from := center - Vector2(tag_size.x * 0.5, 14.0 + tag_size.y)
		if from.y - rise < screen.position.y:
			rise = 6.0
			from = Vector2(target_ctrl.get_global_rect().end.x + 12.0, center.y - tag_size.y * 0.5 + 3.0)
		from = from.clamp(screen.position + Vector2(0.0, rise), (screen.end - tag_size).max(screen.position))
		lbl.global_position = from
		var ltw := lbl.create_tween().set_parallel(true)
		ltw.tween_property(lbl, "global_position:y", from.y - rise, 0.72).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		ltw.tween_property(lbl, "modulate:a", 0.0, 0.30).set_delay(0.45)
		ltw.chain().tween_callback(lbl.queue_free)


## Animates the quest / milestone completion banner (respects reduce_motion).
func animate_banner_in(banner: Control) -> void:
	if banner == null or not is_instance_valid(banner):
		return
	banners_animated += 1
	banner.visible = true
	banner.modulate.a = 1.0
	banner.scale = Vector2.ONE
	if is_reduced(self):
		return
	banner.pivot_offset = banner.size * 0.5
	banner.scale = Vector2(0.84, 0.84)
	banner.modulate.a = 0.0
	var tw := banner.create_tween().set_parallel(true)
	tw.tween_property(banner, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(banner, "modulate:a", 1.0, 0.16)

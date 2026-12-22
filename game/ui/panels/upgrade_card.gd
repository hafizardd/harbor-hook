class_name UpgradeCard
extends PanelContainer
## Shared upgrade progression card (#170) used by NetLoftPanel, BoatShedPanel
## and BuildPanel. Shows a colour-and-text tier badge (T1-T4 / Lv.1-Lv.4), tier
## pips, and Before -> After stat bars with a hatched gain segment so meaning
## never relies on colour alone. Uses only existing tokens and HudIcons.

const HEADING_FONT: Font = preload("res://ui/fonts/Nunito-800.ttf")
const INK := Color(0.11, 0.17, 0.19)
const CARD_BG := Color(0.97, 0.95, 0.91, 1.0)
const TRACK_BG := Color(0.84, 0.79, 0.70, 1.0)

var body: VBoxContainer
var header: HBoxContainer
var _badge: PanelContainer
var _pips: HBoxContainer
var _stats: VBoxContainer


## Distinct badge tone per tier (T1-T4), built from existing HUD/icon tokens.
static func tier_tone(tier: int) -> Dictionary:
	match clampi(tier, 1, 4):
		1:
			return {
				"bg": Color(0.90, 0.86, 0.78),
				"border": Color(0.72, 0.65, 0.54),
				"text": HarborHUD.INK_MUTED,
				"pip": Color(0.62, 0.55, 0.45),
			}
		2:
			return {
				"bg": Color(0.84, 0.93, 0.93),
				"border": HudIcons.TEAL,
				"text": HudIcons.TEAL.darkened(0.22),
				"pip": HudIcons.TEAL,
			}
		3:
			return {
				"bg": Color(0.99, 0.90, 0.83),
				"border": HarborHUD.ACCENT_ORANGE,
				"text": HarborHUD.ACCENT_ORANGE_HOVER,
				"pip": HarborHUD.ACCENT_ORANGE,
			}
		_:
			return {
				"bg": Color(0.99, 0.94, 0.78),
				"border": HudIcons.GOLD.darkened(0.18),
				"text": HudIcons.GOLD.darkened(0.45),
				"pip": HudIcons.GOLD.darkened(0.12),
			}


static func make(title_text: String, icon_name: String, tier: int, max_tier: int, badge_prefix: String = "T", border_color: Color = Color(0.80, 0.70, 0.55)) -> UpgradeCard:
	var card := UpgradeCard.new()
	card.setup(title_text, icon_name, tier, max_tier, badge_prefix, border_color)
	return card


func setup(title_text: String, icon_name: String, tier: int, max_tier: int, badge_prefix: String = "T", border_color: Color = Color(0.80, 0.70, 0.55)) -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override("panel", _card_style(border_color))

	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	add_child(body)

	header = HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	body.add_child(header)

	if icon_name != "":
		var ic := TextureRect.new()
		ic.texture = HudIcons.get_icon(icon_name)
		ic.custom_minimum_size = Vector2(20, 20)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(ic)

	var title := Label.new()
	title.text = title_text
	title.add_theme_font_override("font", HEADING_FONT)
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(title)

	_pips = build_tier_pips(tier, max_tier, tier + 1 if tier < max_tier else -1)
	header.add_child(_pips)

	_badge = build_tier_badge(tier, badge_prefix)
	header.add_child(_badge)


## Rounded tier badge with distinct colour and explicit text (e.g. T1..T4).
static func build_tier_badge(tier: int, prefix: String = "T") -> PanelContainer:
	var tone := tier_tone(tier)
	var badge := PanelContainer.new()
	badge.name = "TierBadge_%s%d" % [prefix, tier]
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = tone["bg"] as Color
	sb.border_color = tone["border"] as Color
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 2.0
	sb.anti_aliasing_size = 1.2
	badge.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.text = "%s%d" % [prefix, tier]
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", tone["text"] as Color)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(lbl)
	return badge


## Horizontal row of tier pips: owned solid, next outlined preview, rest muted.
static func build_tier_pips(current_tier: int, max_tier: int, next_tier: int = -1) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "TierPips"
	row.add_theme_constant_override("separation", 3)
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var total := maxi(1, max_tier)
	for i in range(1, total + 1):
		var pip := PanelContainer.new()
		pip.custom_minimum_size = Vector2(10, 7)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(3)
		sb.anti_aliasing_size = 1.0
		if i <= current_tier:
			var t_col := tier_tone(current_tier)["pip"] as Color
			sb.bg_color = t_col
			sb.border_color = t_col.darkened(0.25)
			sb.set_border_width_all(1)
		elif i == next_tier:
			sb.bg_color = Color(HarborHUD.GOOD_GREEN.r, HarborHUD.GOOD_GREEN.g, HarborHUD.GOOD_GREEN.b, 0.28)
			sb.border_color = HarborHUD.GOOD_GREEN
			sb.set_border_width_all(1)
		else:
			sb.bg_color = Color(0.80, 0.74, 0.64, 0.55)
		pip.add_theme_stylebox_override("panel", sb)
		row.add_child(pip)
	return row


## Adds a crisp "Current -> Next" transition line using HudIcons chevron_right.
func add_transition_line(current_name: String, next_name: String, is_max: bool = false) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(row)

	var cur := Label.new()
	cur.text = current_name
	cur.add_theme_font_size_override("font_size", 11)
	cur.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	cur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(cur)

	if is_max:
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(spacer)
		var done := Label.new()
		done.text = "Top tier"
		done.add_theme_font_override("font", HEADING_FONT)
		done.add_theme_font_size_override("font_size", 10)
		done.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN)
		done.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(done)
		return

	var arrow := TextureRect.new()
	arrow.texture = HudIcons.get_icon("chevron_right", HarborHUD.ACCENT_ORANGE)
	arrow.custom_minimum_size = Vector2(12, 12)
	arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(arrow)

	var nxt := Label.new()
	nxt.text = next_name
	nxt.add_theme_font_override("font", HEADING_FONT)
	nxt.add_theme_font_size_override("font_size", 11)
	nxt.add_theme_color_override("font_color", INK)
	nxt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nxt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nxt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(nxt)


## Adds a Before -> After comparison bar with explicit text values, an icon
## arrow, a delta pill, and a hatched gain segment readable without colour.
func add_stat_bar(stat_label: String, before_val: float, after_val: float, max_val: float,
		before_text: String, after_text: String, delta_text: String = "") -> void:
	if _stats == null:
		_stats = VBoxContainer.new()
		_stats.name = "StatBars"
		_stats.add_theme_constant_override("separation", 4)
		body.add_child(_stats)

	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 2)
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats.add_child(block)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_child(row)

	var name_lbl := Label.new()
	name_lbl.text = stat_label
	name_lbl.add_theme_font_size_override("font_size", 11)
	name_lbl.add_theme_color_override("font_color", INK)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name_lbl)

	var b_lbl := Label.new()
	b_lbl.text = before_text
	b_lbl.add_theme_font_size_override("font_size", 10)
	b_lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	b_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(b_lbl)

	if after_text != "" and after_text != before_text:
		var arrow := TextureRect.new()
		arrow.texture = HudIcons.get_icon("chevron_right", HarborHUD.GOOD_GREEN)
		arrow.custom_minimum_size = Vector2(10, 10)
		arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(arrow)

		var a_lbl := Label.new()
		a_lbl.text = after_text
		a_lbl.add_theme_font_override("font", HEADING_FONT)
		a_lbl.add_theme_font_size_override("font_size", 10)
		a_lbl.add_theme_color_override("font_color", INK)
		a_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(a_lbl)

	if delta_text != "":
		var pill := PanelContainer.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ps := StyleBoxFlat.new()
		ps.bg_color = Color(HarborHUD.GOOD_GREEN.r, HarborHUD.GOOD_GREEN.g, HarborHUD.GOOD_GREEN.b, 0.16)
		ps.border_color = Color(HarborHUD.GOOD_GREEN.r, HarborHUD.GOOD_GREEN.g, HarborHUD.GOOD_GREEN.b, 0.55)
		ps.set_border_width_all(1)
		ps.set_corner_radius_all(4)
		ps.content_margin_left = 4.0
		ps.content_margin_right = 4.0
		ps.content_margin_top = 0.0
		ps.content_margin_bottom = 1.0
		pill.add_theme_stylebox_override("panel", ps)
		var d_lbl := Label.new()
		d_lbl.text = delta_text
		d_lbl.add_theme_font_override("font", HEADING_FONT)
		d_lbl.add_theme_font_size_override("font_size", 9)
		d_lbl.add_theme_color_override("font_color", HarborHUD.GOOD_GREEN.darkened(0.15))
		d_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(d_lbl)
		row.add_child(pill)

	var bar := StatCompareBar.new()
	bar.setup(before_val, after_val, max_val)
	block.add_child(bar)


## Justify-between bottom row holding a price/status label and the action button.
func add_action_row(price_text: String, button: Button) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	body.add_child(row)

	var p_lbl := Label.new()
	p_lbl.text = price_text
	p_lbl.add_theme_font_override("font", HEADING_FONT)
	p_lbl.add_theme_font_size_override("font_size", 12)
	p_lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	p_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(p_lbl)

	if button != null:
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(button)
	return row


func _card_style(border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = CARD_BG
	sb.border_color = Color(border.r, border.g, border.b, 0.55)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 9.0
	sb.content_margin_right = 9.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 8.0
	sb.anti_aliasing_size = 1.2
	return sb


## Custom-drawn progress track showing current fill (teal) and the gain segment
## (green with diagonal stripes and a tick divider) so gains read without colour.
class StatCompareBar extends Control:
	var before_ratio: float = 0.0
	var after_ratio: float = 0.0

	func setup(before_val: float, after_val: float, max_val: float) -> void:
		var denom := maxf(max_val, 0.001)
		before_ratio = clampf(before_val / denom, 0.0, 1.0)
		after_ratio = clampf(after_val / denom, 0.0, 1.0)
		custom_minimum_size = Vector2(0, 8)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var h := size.y
		var w := size.x
		if w <= 2.0 or h <= 2.0:
			return
		var bg := StyleBoxFlat.new()
		bg.bg_color = TRACK_BG
		bg.set_corner_radius_all(4)
		draw_style_box(bg, Rect2(Vector2.ZERO, size))

		var b_w := w * before_ratio
		var a_w := w * after_ratio
		if a_w > b_w + 1.0:
			var g_rect := Rect2(Vector2(maxf(0.0, b_w - 2.0), 0.0), Vector2(a_w - maxf(0.0, b_w - 2.0), h))
			var gain_sb := StyleBoxFlat.new()
			gain_sb.bg_color = HarborHUD.GOOD_GREEN
			gain_sb.set_corner_radius_all(4)
			draw_style_box(gain_sb, g_rect)
			# Diagonal hatching for non-colour-only contrast on the gain segment.
			var sx := maxf(b_w + 2.0, 2.0)
			while sx < a_w - 1.0:
				draw_line(Vector2(sx, h - 1.0), Vector2(minf(sx + 4.0, a_w - 1.0), 1.0), Color(1.0, 1.0, 1.0, 0.55), 1.2)
				sx += 6.0

		if b_w > 1.0:
			var cur_sb := StyleBoxFlat.new()
			cur_sb.bg_color = HudIcons.TEAL
			cur_sb.set_corner_radius_all(4)
			draw_style_box(cur_sb, Rect2(Vector2.ZERO, Vector2(b_w, h)))

		if a_w > b_w + 1.0 and b_w > 1.0:
			draw_line(Vector2(b_w, 0.0), Vector2(b_w, h), Color(0.99, 0.97, 0.92, 0.95), 1.5)

class_name HarborKit
extends RefCounted
## Shared harbor-object UI kit (#226): tokens, OFL fonts with fallbacks,
## 2x 9-slice surface styles, triple-layer focus ring, selection frames,
## tab strips, fish crates, pinned notes, leaders, dividers, badges, hearts,
## checkboxes, and the shared HudPanel wood-frame object shell.
##
## Every static Resource cache is cleared by App.clear_caches() -> HarborKit.clear_caches().

const ORANGE_MAIN := Color("#C24412")
const TEXT_SIZES: Array[int] = [12, 14, 16, 20, 24, 28] # tools/check-ui-scale.mjs
const SELECT_YELLOW := Color("#F0C44C")
const INK_DARK := Color("#1C2B30")
const INK_MUTED_DARK := Color("#4A5659")
const CHALK_CREAM := Color("#F6EFE0")
const CHALK_GOLD := Color("#F2C45A")
const CHALK_MUTED := Color("#B5C4C0")
const TIMBER_BAR := Color("#4A2E1A")
const PAPER_BG := Color("#FAF2DF")
const BLUEPRINT_INK := Color("#F2F7FC")
const BLUEPRINT_MUTED := Color("#B8D4EC")
const WARN_RED := Color("#A92B20")
const SAFE_GREEN := Color("#1E6B47")

const SURFACE_PATHS := {
	"wood_frame": "res://assets/textures/ui/wood_frame.png",
	"chalkboard": "res://assets/textures/ui/chalkboard.png",
	"paper": "res://assets/textures/ui/paper.png",
	"cork": "res://assets/textures/ui/cork.png",
	"painted_boards": "res://assets/textures/ui/painted_boards.png",
	"blueprint": "res://assets/textures/ui/blueprint.png",
	"red_roof": "res://assets/textures/ui/red_roof.png",
	"wood_crate": "res://assets/textures/ui/wood_crate.png",
	"focus_ring": "res://assets/textures/ui/focus_ring.png",
	"pegboard": "res://assets/textures/ui/pegboard.png",
	"tackle_box": "res://assets/textures/ui/tackle_box.png",
	"chart_table": "res://assets/textures/ui/chart_table.png",
}

const DARK_SURFACES := ["chalkboard", "blueprint", "red_roof", "wood_frame", "tackle_box", "chart_table"]
## Surfaces with a 12 px 9-slice margin; the others use 16.
const SLIM_SURFACES := ["wood_crate", "focus_ring", "tackle_box"]

static var _font_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}
static var _style_cache: Dictionary = {}
static var _pin_cache: Dictionary = {}
static var _check_cache: Dictionary = {}
static var _grey_cache: Dictionary = {}


## Drops every cached Font, Texture2D and StyleBox so nothing leaks at exit (#10).
static func clear_caches() -> void:
	_font_cache = {}
	_tex_cache = {}
	_style_cache = {}
	_pin_cache = {}
	_check_cache = {}
	_grey_cache = {}


# ---- OFL fonts (with Nunito fallbacks) ----

static func font_alfa() -> Font:
	if _font_cache.has("alfa"):
		return _font_cache["alfa"] as Font
	var fv := FontVariation.new()
	fv.base_font = load("res://ui/fonts/AlfaSlabOne-Regular.ttf") as Font
	fv.fallbacks = [font_heading()]
	_font_cache["alfa"] = fv
	return fv


static func font_hand() -> Font:
	if _font_cache.has("hand"):
		return _font_cache["hand"] as Font
	var fv := FontVariation.new()
	fv.base_font = load("res://ui/fonts/PatrickHand-Regular.ttf") as Font
	fv.fallbacks = [font_body()]
	_font_cache["hand"] = fv
	return fv


static func font_heading() -> Font:
	if _font_cache.has("heading"):
		return _font_cache["heading"] as Font
	var f := load("res://ui/fonts/Nunito-800.ttf") as Font
	_font_cache["heading"] = f
	return f


static func font_body() -> Font:
	if _font_cache.has("body"):
		return _font_cache["body"] as Font
	var f := load("res://ui/fonts/Nunito-600.ttf") as Font
	_font_cache["body"] = f
	return f


# ---- 9-slice textures & StyleBox helpers ----

## Titles are in Alfa Slab One from 20 px up, smaller headings in heavy Nunito.
static func title_font(px: int) -> Font:
	return font_alfa() if px >= 20 else font_heading()


static func surface_texture(kind: String) -> Texture2D:
	if _tex_cache.has(kind):
		return _tex_cache[kind] as Texture2D
	var path: String = str(SURFACE_PATHS.get(kind, ""))
	if path == "" or not ResourceLoader.exists(path):
		push_warning("HarborKit: unknown surface kind '%s'" % kind)
		return null
	var tex := load(path) as Texture2D
	_tex_cache[kind] = tex
	return tex


static func surface_margin(kind: String) -> float:
	return 12.0 if SLIM_SURFACES.has(kind) else 16.0


static func surface_style(kind: String, pad_x: float = 16.0, pad_y: float = 12.0) -> StyleBoxTexture:
	var key := "surf|%s|%.1f|%.1f" % [kind, pad_x, pad_y]
	if _style_cache.has(key):
		return _style_cache[key] as StyleBoxTexture
	var sb := StyleBoxTexture.new()
	sb.texture = surface_texture(kind)
	var m := surface_margin(kind)
	sb.texture_margin_left = m
	sb.texture_margin_top = m
	sb.texture_margin_right = m
	sb.texture_margin_bottom = m
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.content_margin_left = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_right = pad_x
	sb.content_margin_bottom = pad_y
	_style_cache[key] = sb
	return sb


static func focus_style(expand: float = 3.0) -> StyleBoxTexture:
	var key := "focus|%.1f" % expand
	if _style_cache.has(key):
		return _style_cache[key] as StyleBoxTexture
	var sb := StyleBoxTexture.new()
	sb.texture = surface_texture("focus_ring")
	sb.texture_margin_left = 12.0
	sb.texture_margin_top = 12.0
	sb.texture_margin_right = 12.0
	sb.texture_margin_bottom = 12.0
	sb.expand_margin_left = expand
	sb.expand_margin_top = expand
	sb.expand_margin_right = expand
	sb.expand_margin_bottom = expand
	sb.draw_center = false
	_style_cache[key] = sb
	return sb


static func selected_frame_style(bg: Color = Color(0, 0, 0, 0), radius: int = 6) -> StyleBoxFlat:
	var key := "selframe|%s|%d" % [bg.to_html(true), radius]
	if _style_cache.has(key):
		return _style_cache[key] as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.draw_center = bg.a > 0.0
	sb.border_color = SELECT_YELLOW
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 2.0
	sb.content_margin_top = 2.0
	sb.content_margin_right = 2.0
	sb.content_margin_bottom = 2.0
	sb.anti_aliasing_size = 1.0
	_style_cache[key] = sb
	return sb


## Wraps any Control in the selected yellow frame + dark outer/inner edge + top-right circular tick badge.
## Keeps identical outer footprint whether selected or not so toggling selection never shifts layout.
static func make_selection_wrapper(inner: Control, selected: bool, bg: Color = Color(0, 0, 0, 0)) -> PanelContainer:
	var outer := PanelContainer.new()
	outer.mouse_filter = Control.MOUSE_FILTER_PASS
	outer.set_meta("selected", selected)
	var outer_sb := StyleBoxFlat.new()
	outer_sb.set_corner_radius_all(8)
	outer_sb.set_border_width_all(2)
	outer_sb.content_margin_left = 4.0
	outer_sb.content_margin_top = 4.0
	outer_sb.content_margin_right = 4.0
	outer_sb.content_margin_bottom = 4.0
	outer_sb.anti_aliasing_size = 1.0
	if selected:
		outer_sb.bg_color = SELECT_YELLOW
		outer_sb.border_color = INK_DARK
		outer_sb.draw_center = true
	else:
		outer_sb.bg_color = bg
		outer_sb.border_color = Color(0, 0, 0, 0)
		outer_sb.draw_center = bg.a > 0.0
	outer.add_theme_stylebox_override("panel", outer_sb)

	var inner_frame := PanelContainer.new()
	inner_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inner_frame.mouse_filter = Control.MOUSE_FILTER_PASS
	var inner_sb := StyleBoxFlat.new()
	inner_sb.set_corner_radius_all(4)
	inner_sb.set_border_width_all(1)
	inner_sb.content_margin_left = 0.0
	inner_sb.content_margin_top = 0.0
	inner_sb.content_margin_right = 0.0
	inner_sb.content_margin_bottom = 0.0
	inner_sb.bg_color = bg
	inner_sb.draw_center = bg.a > 0.0
	inner_sb.border_color = INK_DARK if selected else Color(0, 0, 0, 0)
	inner_frame.add_theme_stylebox_override("panel", inner_sb)
	inner_frame.add_child(inner)
	outer.add_child(inner_frame)

	if selected:
		var badge_layer := Control.new()
		badge_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var tick := make_tick_badge(20.0)
		tick.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		tick.offset_left = -15.0
		tick.offset_top = -6.0
		tick.offset_right = 5.0
		tick.offset_bottom = 14.0
		badge_layer.add_child(tick)
		outer.add_child(badge_layer)
	return outer


# ---- Text and pictures ----

static func make_label(text: String, font: Font, px: int, color: Color, wrap: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", px)
	lbl.add_theme_color_override("font_color", color)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return lbl


## A one-line label that uses a smaller size when its (translated) text is wider
## than `width`, and cuts the text off only below `min_px`.
static func make_fitted_label(text: String, font: Font, px: int, color: Color, width: float, min_px: int = 12) -> Label:
	var shown := Loc.t(text)
	while px > min_px and font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x > width:
		px = TEXT_SIZES[maxi(0, TEXT_SIZES.find(px) - 1)]
	var lbl := make_label(text, font, px, color)
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.clip_text = true
	return lbl


## A picture from res://assets/, in grey tones for something still locked.
static func picture(path: String, grey: bool = false) -> Texture2D:
	var tex := load(path) as Texture2D
	if not grey or tex == null:
		return tex
	if _grey_cache.has(path):
		return _grey_cache[path] as Texture2D
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	img.adjust_bcs(0.92, 0.75, 0.0)
	_grey_cache[path] = ImageTexture.create_from_image(img)
	return _grey_cache[path] as Texture2D


static func make_picture(tex: Texture2D, box: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = tex
	rect.custom_minimum_size = box
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


# ---- Shared pieces ----

## Yellow frame with a dark edge and a tick badge, drawn over `target` without
## changing its size. `target` must be a container that fits its children, like a
## MarginContainer.
static func add_selection_frame(target: Control) -> void:
	var frame := SelectionFrame.new()
	frame.name = "SelectionFrame"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target.add_child(frame)
	var tick := make_tick_badge(20.0)
	tick.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tick.offset_left = -13.0
	tick.offset_top = -9.0
	tick.offset_right = 7.0
	tick.offset_bottom = 11.0
	frame.add_child(tick)


## A see-through button over a card, for mouse and keyboard.
static func make_hit_button(radius: int = 4) -> Button:
	var hit := Button.new()
	var hover_key := "hit|%d" % radius
	if not _style_cache.has(hover_key):
		var hover_sb := StyleBoxFlat.new()
		hover_sb.bg_color = Color(1.0, 0.98, 0.92, 0.16)
		hover_sb.border_color = Color(1.0, 0.98, 0.92, 0.85)
		hover_sb.set_border_width_all(2)
		hover_sb.set_corner_radius_all(radius)
		_style_cache[hover_key] = hover_sb
	if not _style_cache.has("empty"):
		_style_cache["empty"] = StyleBoxEmpty.new()
	for state: String in ["normal", "disabled"]:
		hit.add_theme_stylebox_override(state, _style_cache["empty"])
	for state: String in ["hover", "pressed", "hover_pressed"]:
		hit.add_theme_stylebox_override(state, _style_cache[hover_key])
	hit.add_theme_stylebox_override("focus", focus_style(3.0))
	return hit


## A small button inside a card. The words sit in the middle of the face, above
## the bottom edge, and sink with it when the button goes down.
static func compact_button(btn: Button, pad_x: float, pad_top: float, pad_bottom: float) -> void:
	var project_theme := ThemeDB.get_project_theme()
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var key := "btnpad|%s|%s|%.0f|%.0f|%.0f" % [btn.theme_type_variation, st, pad_x, pad_top, pad_bottom]
		if not _style_cache.has(key):
			var base: StyleBox = null
			if project_theme != null and project_theme.has_stylebox(st, btn.theme_type_variation):
				base = project_theme.get_stylebox(st, btn.theme_type_variation)
			else:
				base = btn.get_theme_stylebox(st, btn.theme_type_variation)
			if not base is StyleBoxFlat:
				continue
			var down := st.ends_with("pressed")
			var dup := (base as StyleBoxFlat).duplicate() as StyleBoxFlat
			dup.content_margin_left = pad_x
			dup.content_margin_right = pad_x
			dup.content_margin_top = pad_bottom if down else pad_top
			dup.content_margin_bottom = pad_top if down else pad_bottom
			_style_cache[key] = dup
		btn.add_theme_stylebox_override(st, _style_cache[key] as StyleBox)


## Dark timber tab strip shared by every multi-tab harbor-object panel.
## Each entry in `tabs` is either `[id, label]` or `{"id": ..., "label": ...}`.
static func make_tab_strip(tabs: Array, active_id: String, on_select: Callable, name_prefix: String = "Tab") -> PanelContainer:
	var bar := PanelContainer.new()
	bar.name = "%sStrip" % name_prefix
	var sb := StyleBoxFlat.new()
	sb.bg_color = TIMBER_BAR
	sb.border_width_top = 1
	sb.border_width_bottom = 2
	sb.border_color = Color("#2C190C")
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 0.0
	bar.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	bar.add_child(row)

	for entry: Variant in tabs:
		var tid := ""
		var label := ""
		if entry is Array:
			var arr := entry as Array
			tid = str(arr[0])
			label = str(arr[1])
		elif entry is Dictionary:
			var d := entry as Dictionary
			tid = str(d.get("id", ""))
			label = str(d.get("label", tid))
		var is_active := tid == active_id
		var btn := Button.new()
		btn.name = "%s_%s" % [name_prefix, tid]
		btn.text = label
		btn.toggle_mode = true
		btn.button_pressed = is_active
		btn.theme_type_variation = &"HarborTabActive" if is_active else &"HarborTab"
		btn.custom_minimum_size = Vector2(0, 32)
		var captured_id := tid
		btn.pressed.connect(func() -> void:
			if on_select.is_valid():
				on_select.call(captured_id)
		)
		row.add_child(btn)
	return bar


## Wooden fish crate matching 02-shared-kit.png: pine slats, freshness pill (red + alert icon at <= 1d),
## fish sprite, crisp cream bottom tag, hit button, and selected yellow frame + tick badge.
static func make_fish_crate(item: Dictionary, selected: bool, on_select: Callable, opts: Dictionary = {}) -> PanelContainer:
	var item_id := str(item.get("id", "0"))
	var sp_id := str(item.get("species_id", ""))
	var sp_name := str(item.get("species_name", sp_id.capitalize()))
	var qty := int(item.get("qty", 1))
	var grade := str(item.get("grade", "A"))
	var weight_kg := float(item.get("weight_kg", 0.0))
	var smoked := bool(item.get("_smoked", item.get("smoked", false)))
	var alive := bool(item.get("alive", false)) and not smoked
	var days_left := int(item.get("days_until_spoil", 2))
	var crate_w := float(opts.get("width", 118.0))
	var fish_h := float(opts.get("fish_height", 38.0))
	var selectable := bool(opts.get("selectable", true))
	var colorblind := bool(opts.get("colorblind", false))

	var crate := PanelContainer.new()
	crate.name = "FishCrate_%s" % item_id
	crate.custom_minimum_size = Vector2(crate_w, 0)
	crate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crate.add_theme_stylebox_override("panel", surface_style("wood_crate", 8.0, 8.0))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crate.add_child(vbox)

	# Top-left freshness pill (+ optional compact Alive pill on right)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 4)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(top_row)
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pill_sb := StyleBoxFlat.new()
	pill_sb.set_corner_radius_all(4)
	pill_sb.content_margin_left = 4.0
	pill_sb.content_margin_right = 4.0
	pill_sb.content_margin_top = 0.0
	pill_sb.content_margin_bottom = 2.0
	var pill_hb := HBoxContainer.new()
	pill_hb.add_theme_constant_override("separation", 4)
	pill_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(pill_hb)
	var pill_lbl := Label.new()
	pill_lbl.add_theme_font_override("font", font_heading())
	pill_lbl.add_theme_font_size_override("font_size", 12)
	pill_lbl.add_theme_color_override("font_color", Color.WHITE)
	pill_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if smoked:
		pill_sb.bg_color = Color("#6D3F1E")
		pill_lbl.text = "Smoked"
	elif days_left <= 1:
		pill_sb.bg_color = Color("#B85A00") if colorblind else WARN_RED
		var alert_ic := TextureRect.new()
		alert_ic.texture = HudIcons.get_icon("alert", Color.WHITE)
		alert_ic.custom_minimum_size = Vector2(11, 11)
		alert_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		alert_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		alert_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		alert_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill_hb.add_child(alert_ic)
		pill_lbl.text = Loc.f("%d day", maxi(days_left, 1))
	else:
		pill_sb.bg_color = Color("#24363B")
		pill_lbl.text = Loc.f("%d days", days_left)
	pill.add_theme_stylebox_override("panel", pill_sb)
	pill_hb.add_child(pill_lbl)
	top_row.add_child(pill)
	top_row.visible = not bool(opts.get("hide_days", false))

	if alive:
		var apill := PanelContainer.new()
		apill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ap_sb := StyleBoxFlat.new()
		ap_sb.bg_color = Color("#1B5A96") if colorblind else SAFE_GREEN
		ap_sb.set_corner_radius_all(4)
		ap_sb.content_margin_left = 4.0
		ap_sb.content_margin_right = 4.0
		ap_sb.content_margin_top = 0.0
		ap_sb.content_margin_bottom = 2.0
		apill.add_theme_stylebox_override("panel", ap_sb)
		var albl := Label.new()
		albl.text = "Alive"
		albl.add_theme_font_override("font", font_heading())
		albl.add_theme_font_size_override("font_size", 12)
		albl.add_theme_color_override("font_color", Color.WHITE)
		albl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		apill.add_child(albl)
		top_row.add_child(apill)

	# Centered fish sprite (clipped frame so 320x320 square fish cards fill the crate cleanly)
	var fish_frame := Control.new()
	fish_frame.custom_minimum_size = Vector2(crate_w - 20.0, fish_h)
	fish_frame.clip_contents = true
	fish_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	fish_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(fish_frame)

	var fish_rect := TextureRect.new()
	var fish_path := "res://assets/fish/%s.png" % sp_id
	if sp_id != "" and ResourceLoader.exists(fish_path):
		fish_rect.texture = load(fish_path) as Texture2D
	else:
		fish_rect.texture = HudIcons.get_icon("fish", INK_DARK)
	var sprite_px := maxf(fish_h * 1.75, 64.0)
	fish_rect.set_anchors_preset(Control.PRESET_CENTER)
	fish_rect.offset_left = -sprite_px * 0.5
	fish_rect.offset_right = sprite_px * 0.5
	fish_rect.offset_top = -sprite_px * 0.5
	fish_rect.offset_bottom = sprite_px * 0.5
	fish_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fish_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fish_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fish_frame.add_child(fish_rect)

	# Crisp cream bottom tag
	var tag := PanelContainer.new()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tag_sb := StyleBoxFlat.new()
	tag_sb.bg_color = PAPER_BG
	tag_sb.border_color = Color("#C4B190")
	tag_sb.set_border_width_all(1)
	tag_sb.set_corner_radius_all(4)
	tag_sb.content_margin_left = 4.0
	tag_sb.content_margin_right = 4.0
	tag_sb.content_margin_top = 4.0
	tag_sb.content_margin_bottom = 4.0
	tag.add_theme_stylebox_override("panel", tag_sb)
	vbox.add_child(tag)

	var tag_vb := VBoxContainer.new()
	tag_vb.add_theme_constant_override("separation", 0)
	tag_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_child(tag_vb)

	var name_lbl := Label.new()
	name_lbl.text = Loc.f("%s x%d", [sp_name, qty]) if qty >= 2 else sp_name
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_override("font", font_heading())
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.add_theme_color_override("font_color", INK_DARK)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_vb.add_child(name_lbl)

	var meta_lbl := Label.new()
	meta_lbl.text = Loc.f("Smoked, %.1f kg", weight_kg) if smoked else Loc.f("Grade %s, %.1f kg", [grade, weight_kg])
	meta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meta_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	meta_lbl.add_theme_font_override("font", font_body())
	meta_lbl.add_theme_font_size_override("font_size", 12)
	meta_lbl.add_theme_color_override("font_color", INK_MUTED_DARK)
	meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_vb.add_child(meta_lbl)
	if opts.has("meta"):
		meta_lbl.text = str(opts["meta"])
	if opts.has("footer"):
		tag_vb.add_child(opts["footer"] as Control)

	# Full-rect transparent hit button for mouse + keyboard focus (omitted for display-only crates)
	if selectable:
		var hit := Button.new()
		hit.name = "CrateHit_%s" % item_id
		hit.text = ""
		hit.tooltip_text = str(opts.get("tooltip", name_lbl.text))
		var empty_sb := StyleBoxFlat.new()
		empty_sb.bg_color = Color(0, 0, 0, 0)
		empty_sb.set_corner_radius_all(4)
		var hover_sb := StyleBoxFlat.new()
		hover_sb.bg_color = Color(1.0, 0.98, 0.92, 0.16)
		hover_sb.border_color = Color(1.0, 0.98, 0.92, 0.70)
		hover_sb.set_border_width_all(2)
		hover_sb.set_corner_radius_all(4)
		hit.add_theme_stylebox_override("normal", empty_sb)
		hit.add_theme_stylebox_override("hover", hover_sb)
		hit.add_theme_stylebox_override("pressed", hover_sb)
		hit.add_theme_stylebox_override("hover_pressed", hover_sb)
		hit.add_theme_stylebox_override("focus", focus_style(3.0))
		hit.pressed.connect(func() -> void:
			if on_select.is_valid():
				on_select.call(item.get("id", 0))
		)
		crate.add_child(hit)

	var wrapped := make_selection_wrapper(crate, selected)
	wrapped.name = "CrateCard_%s" % item_id
	wrapped.set_meta("item_id", item.get("id", 0))
	return wrapped


## Procedurally shaded 3D pushpin cached in _pin_cache (cleared in clear_caches()).
static func make_pin(color: Color = Color(0.95, 0.92, 0.85), px: float = 14.0) -> TextureRect:
	var key := color.to_html(false)
	var tex: ImageTexture
	if _pin_cache.has(key):
		tex = _pin_cache[key] as ImageTexture
	else:
		var sz := 48
		var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		var center := Vector2(sz * 0.5, sz * 0.45)
		var shadow_c := Vector2(sz * 0.52, sz * 0.58)
		var r := sz * 0.34
		var light_dir := Vector2(-0.36, -0.38)
		for y in range(sz):
			for x in range(sz):
				var p := Vector2(float(x) + 0.5, float(y) + 0.5)
				var out := Color(0, 0, 0, 0)
				# Soft drop shadow underneath
				var ds := p.distance_to(shadow_c)
				if ds < r * 1.18:
					var sa := clampf(1.0 - ds / (r * 1.18), 0.0, 1.0)
					out = Color(0.08, 0.06, 0.04, sa * sa * 0.42)
				# Pin sphere
				var dp := p.distance_to(center)
				var cov := clampf(r - dp + 0.8, 0.0, 1.0)
				if cov > 0.0:
					var nxy := (p - center) / r
					var nz := sqrt(maxf(0.0, 1.0 - nxy.length_squared()))
					var ndl := clampf(nxy.dot(light_dir) * 0.55 + nz * 0.82, 0.0, 1.0)
					var shaded := color.darkened(clampf(0.45 - ndl * 0.48, 0.0, 0.55))
					if ndl > 0.72:
						shaded = shaded.lightened((ndl - 0.72) * 0.65)
					# Specular highlight dot
					var spec_d := (nxy - Vector2(-0.32, -0.34)).length()
					if spec_d < 0.32:
						var sp := clampf(1.0 - spec_d / 0.32, 0.0, 1.0)
						shaded = shaded.lerp(Color.WHITE, sp * sp * 0.72)
					# Crisp subtle dark rim
					if dp > r - 1.6:
						var rim := clampf((dp - (r - 1.6)) / 1.6, 0.0, 1.0)
						shaded = shaded.darkened(rim * 0.35)
					var a := cov
					var oa := a + out.a * (1.0 - a)
					var rgb := (Color(shaded.r, shaded.g, shaded.b) * a + Color(out.r, out.g, out.b) * out.a * (1.0 - a)) / maxf(oa, 0.0001)
					out = Color(rgb.r, rgb.g, rgb.b, oa)
				if out.a > 0.0:
					img.set_pixel(x, y, out)
		img.generate_mipmaps()
		tex = ImageTexture.create_from_image(img)
		_pin_cache[key] = tex

	var rect := TextureRect.new()
	rect.texture = tex
	rect.custom_minimum_size = Vector2(px, px)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## Cream paper sheet with soft shadow and a centered 3D pushpin at the top edge.
## Returns {"root": Control, "card": PanelContainer, "body": VBoxContainer, "pin": TextureRect}.
static func make_pinned_paper(pin_color: Color = Color(0.95, 0.92, 0.85), pad_x: float = 12.0, pad_y: float = 12.0) -> Dictionary:
	var root := MarginContainer.new()
	root.add_theme_constant_override("margin_top", 6)
	root.add_theme_constant_override("margin_bottom", 4)
	root.add_theme_constant_override("margin_left", 2)
	root.add_theme_constant_override("margin_right", 2)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var shadow_wrap := PanelContainer.new()
	shadow_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := StyleBoxFlat.new()
	sh.bg_color = Color(0, 0, 0, 0)
	sh.shadow_color = Color(0.10, 0.08, 0.05, 0.24)
	sh.shadow_size = 5
	sh.shadow_offset = Vector2(1, 3)
	sh.content_margin_left = 0.0
	sh.content_margin_top = 0.0
	sh.content_margin_right = 0.0
	sh.content_margin_bottom = 0.0
	shadow_wrap.add_theme_stylebox_override("panel", sh)
	root.add_child(shadow_wrap)

	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_theme_stylebox_override("panel", surface_style("paper", pad_x, pad_y))
	shadow_wrap.add_child(card)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(body)

	var pin_layer := Control.new()
	pin_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pin_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pin := make_pin(pin_color, 16.0)
	pin.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pin.offset_left = -8.0
	pin.offset_top = -8.0
	pin.offset_right = 8.0
	pin.offset_bottom = 8.0
	pin_layer.add_child(pin)
	shadow_wrap.add_child(pin_layer)

	return {"root": root, "card": card, "body": body, "pin": pin}


## Expanding custom-drawn dotted leader (no Unicode or text-separator glyphs).
static func make_dotted_leader(color: Color = CHALK_MUTED, dot_radius: float = 1.2, step: float = 6.0) -> Control:
	var leader := DottedLeader.new()
	leader.dot_color = color
	leader.dot_radius = dot_radius
	leader.dot_step = step
	leader.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leader.size_flags_vertical = Control.SIZE_EXPAND_FILL
	leader.custom_minimum_size = Vector2(16, 12)
	leader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return leader


## Custom-drawn dashed horizontal divider (no Unicode or text-separator glyphs).
static func make_dashed_divider(color: Color = CHALK_MUTED, dash: float = 6.0, gap: float = 4.0) -> Control:
	var div := DashedDivider.new()
	div.dash_color = color
	div.dash_len = dash
	div.gap_len = gap
	div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	div.custom_minimum_size = Vector2(24, 6)
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return div


## Circular yellow tick badge with dark border and dark tick icon.
static func make_tick_badge(px: float = 20.0) -> PanelContainer:
	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(px, px)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = SELECT_YELLOW
	sb.border_color = INK_DARK
	sb.set_border_width_all(2)
	var rad := int(ceil(px * 0.5))
	sb.set_corner_radius_all(rad)
	sb.content_margin_left = 4.0
	sb.content_margin_top = 4.0
	sb.content_margin_right = 4.0
	sb.content_margin_bottom = 4.0
	sb.anti_aliasing_size = 1.0
	badge.add_theme_stylebox_override("panel", sb)

	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon("tick", INK_DARK)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(ic)
	return badge


## Yellow "Best" badge with HudIcons star icon (no Unicode star).
static func make_best_badge(text: String = "Best") -> PanelContainer:
	var badge := PanelContainer.new()
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#ECC04C")
	sb.border_color = Color("#B88F24")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	badge.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(row)

	var star := TextureRect.new()
	star.texture = HudIcons.get_icon("star", INK_DARK)
	star.custom_minimum_size = Vector2(12, 12)
	star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(star)

	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", font_heading())
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", INK_DARK)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lbl)
	return badge


## Row of filled red hearts and outline empty hearts using HudIcons.
static func make_hearts_row(hearts: float, max_hearts: int = 5, icon_px: float = 14.0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var filled := clampi(int(floor(hearts + 0.001)), 0, max_hearts)
	var empty_tint := Color("#73665A")
	for i in range(max_hearts):
		var ic := TextureRect.new()
		ic.texture = HudIcons.get_icon("heart", WARN_RED) if i < filled else HudIcons.get_icon("heart_empty", empty_tint)
		ic.custom_minimum_size = Vector2(icon_px, icon_px)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
	return row


## Custom checkbox matching 02-shared-kit.png: yellow checked box + dark tick,
## cream unchecked box + dark border, and triple-layer focus ring.
static func make_checkbox(text: String, checked: bool, dark_bg: bool = true) -> CheckBox:
	var cb := CheckBox.new()
	cb.text = text
	cb.button_pressed = checked
	cb.add_theme_font_override("font", font_heading())
	cb.add_theme_font_size_override("font_size", 14)
	cb.add_theme_constant_override("h_separation", 8)

	var clear := StyleBoxFlat.new()
	clear.bg_color = Color(0, 0, 0, 0)
	clear.set_corner_radius_all(6)
	clear.content_margin_left = 4.0
	clear.content_margin_right = 6.0
	clear.content_margin_top = 4.0
	clear.content_margin_bottom = 4.0
	var hover := clear.duplicate() as StyleBoxFlat
	hover.bg_color = Color(1.0, 0.98, 0.92, 0.12) if dark_bg else Color(0.11, 0.17, 0.19, 0.08)

	cb.add_theme_stylebox_override("normal", clear)
	cb.add_theme_stylebox_override("pressed", clear)
	cb.add_theme_stylebox_override("disabled", clear)
	cb.add_theme_stylebox_override("hover", hover)
	cb.add_theme_stylebox_override("hover_pressed", hover)
	cb.add_theme_stylebox_override("focus", focus_style(2.0))

	var fg := CHALK_CREAM if dark_bg else INK_DARK
	var fg_dis := CHALK_MUTED if dark_bg else INK_MUTED_DARK
	for st: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		cb.add_theme_color_override(st, fg)
	cb.add_theme_color_override("font_disabled_color", fg_dis)

	var on_tex := _checkbox_icon(true, false)
	var off_tex := _checkbox_icon(false, false)
	var on_dis := _checkbox_icon(true, true)
	var off_dis := _checkbox_icon(false, true)
	cb.add_theme_icon_override("checked", on_tex)
	cb.add_theme_icon_override("unchecked", off_tex)
	cb.add_theme_icon_override("checked_disabled", on_dis)
	cb.add_theme_icon_override("unchecked_disabled", off_dis)
	return cb


static func _checkbox_icon(checked: bool, disabled: bool) -> ImageTexture:
	var key := "%s|%s" % [str(checked), str(disabled)]
	if _check_cache.has(key):
		return _check_cache[key] as ImageTexture
	var sz := 18
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var fill: Color
	if checked:
		fill = Color("#C9B068") if disabled else SELECT_YELLOW
	else:
		fill = Color("#D5CFC4") if disabled else PAPER_BG
	var border := Color("#6A645B") if disabled else INK_DARK
	var tick_col := Color("#45433E") if disabled else INK_DARK
	var half := Vector2(sz * 0.5, sz * 0.5)
	var r := 3.2
	for y in range(sz):
		for x in range(sz):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5) - half
			var q := p.abs() - (half - Vector2(0.5, 0.5)) + Vector2(r, r)
			var sdf := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r
			var cov := clampf(0.5 - sdf, 0.0, 1.0)
			if cov <= 0.0:
				continue
			var c := fill
			if sdf > -1.8:
				c = fill.lerp(border, clampf((sdf + 1.8) / 0.8, 0.0, 1.0))
			if checked:
				# Crisp dark checkmark stroke
				var np := Vector2(p.x / (sz * 0.5), p.y / (sz * 0.5))
				var s1 := _seg_dist(np, Vector2(-0.46, 0.04), Vector2(-0.12, 0.38)) - 0.14
				var s2 := _seg_dist(np, Vector2(-0.12, 0.38), Vector2(0.48, -0.34)) - 0.14
				var tcov := clampf(0.5 - minf(s1, s2) * float(sz) * 0.5 / 1.1, 0.0, 1.0)
				if tcov > 0.0:
					c = c.lerp(tick_col, tcov)
			c.a = cov
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_check_cache[key] = tex
	return tex


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / maxf(ba.dot(ba), 0.0001), 0.0, 1.0)
	return (pa - ba * h).length()


# ---- Shared harbor-object shell for HudPanel subclasses ----

## Applies the shared wood-frame harbor-object shell to a HudPanel (opt-in).
## Returns {"header": PanelContainer, "top_slot": VBoxContainer, "body": PanelContainer, "bottom_slot": VBoxContainer}.
static func apply_object_shell(panel: HudPanel, surface_kind: String, header_kind: String = "", opts: Dictionary = {}) -> Dictionary:
	var hdr_surface := header_kind if header_kind != "" else surface_kind
	var frame_pad := float(opts.get("frame_pad", 12.0))
	var body_pad_x := float(opts.get("body_pad_x", 16.0))
	var body_pad_y := float(opts.get("body_pad_y", 12.0))

	# Outer wood_frame 9-slice
	panel.add_theme_stylebox_override("panel", surface_style("wood_frame", frame_pad, frame_pad))

	# Reparent panel's existing title label, close button, and scroll box into the harbor-object shell
	var old_vbox := panel.get_child(0) as VBoxContainer
	var title_lbl := panel.get_title_label()
	var close_btn := panel.get_close_button()
	var scroll := panel.scroll_box

	if title_lbl.get_parent() != null:
		title_lbl.get_parent().remove_child(title_lbl)
	if close_btn.get_parent() != null:
		close_btn.get_parent().remove_child(close_btn)
	if scroll.get_parent() != null:
		scroll.get_parent().remove_child(scroll)

	if old_vbox != null:
		panel.remove_child(old_vbox)
		old_vbox.queue_free()

	var shell := VBoxContainer.new()
	shell.name = "ObjectShell"
	shell.add_theme_constant_override("separation", 0)
	panel.add_child(shell)

	# Header strip
	var header := PanelContainer.new()
	header.name = "ObjectHeader"
	header.add_theme_stylebox_override("panel", surface_style(hdr_surface, 16.0, 12.0))
	shell.add_child(header)

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 8)
	header.add_child(hdr_row)

	title_lbl.theme_type_variation = &"HarborPanelTitle"
	title_lbl.remove_theme_font_override("font")
	title_lbl.remove_theme_font_size_override("font_size")
	var dark_hdr := DARK_SURFACES.has(hdr_surface)
	var title_dark := bool(opts.get("title_dark", not dark_hdr))
	title_lbl.add_theme_color_override("font_color", INK_DARK if title_dark else PAPER_BG)
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr_row.add_child(title_lbl)

	close_btn.theme_type_variation = &"HarborCloseButton"
	close_btn.text = ""
	close_btn.icon = HudIcons.get_icon("close", INK_DARK)
	close_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_btn.custom_minimum_size = Vector2(34, 34)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr_row.add_child(close_btn)

	# Fixed top slot (e.g. dark timber tab strip)
	var top_slot := VBoxContainer.new()
	top_slot.name = "TopSlot"
	top_slot.add_theme_constant_override("separation", 0)
	shell.add_child(top_slot)

	# Main surface body holding scroll_box (+ fixed bottom slot unless footer_flush is set)
	var footer_flush := bool(opts.get("footer_flush", false))
	var body := PanelContainer.new()
	body.name = "ObjectBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_stylebox_override("panel", surface_style(surface_kind, body_pad_x, body_pad_y))
	shell.add_child(body)

	var body_vb := VBoxContainer.new()
	body_vb.add_theme_constant_override("separation", 8)
	body.add_child(body_vb)

	body_vb.add_child(scroll)

	var bottom_slot := VBoxContainer.new()
	bottom_slot.name = "BottomSlot"
	bottom_slot.add_theme_constant_override("separation", 0 if footer_flush else 6)
	if footer_flush:
		shell.add_child(bottom_slot)
	else:
		body_vb.add_child(bottom_slot)

	return {
		"header": header,
		"top_slot": top_slot,
		"body": body,
		"bottom_slot": bottom_slot,
	}


# ---- Custom-drawn inner Controls (zero Unicode glyphs) ----

class DottedLeader extends Control:
	var dot_color: Color = CHALK_MUTED
	var dot_radius: float = 1.2
	var dot_step: float = 6.0

	func _draw() -> void:
		var y := size.y * 0.65
		var x := dot_radius + 2.0
		var max_x := size.x - dot_radius - 2.0
		while x <= max_x:
			draw_circle(Vector2(x, y), dot_radius, dot_color)
			x += dot_step


class DashedDivider extends Control:
	var dash_color: Color = CHALK_MUTED
	var dash_len: float = 6.0
	var gap_len: float = 4.0

	func _draw() -> void:
		var y := size.y * 0.5
		var x := 0.0
		while x < size.x:
			var x2 := minf(x + dash_len, size.x)
			draw_line(Vector2(x, y), Vector2(x2, y), dash_color, 1.5, true)
			x += dash_len + gap_len


class SelectionFrame extends Control:
	func _draw() -> void:
		var area := Rect2(Vector2.ZERO, size)
		draw_style_box(_edge(INK_DARK, 2, 6), area.grow(2.0))
		draw_style_box(_edge(SELECT_YELLOW, 3, 4), area)
		draw_style_box(_edge(INK_DARK, 1, 2), area.grow(-3.0))

	func _edge(color: Color, width: int, radius: int) -> StyleBoxFlat:
		var key := "edge|%s|%d|%d" % [color.to_html(), width, radius]
		if not HarborKit._style_cache.has(key):
			var sb := StyleBoxFlat.new()
			sb.draw_center = false
			sb.border_color = color
			sb.set_border_width_all(width)
			sb.set_corner_radius_all(radius)
			HarborKit._style_cache[key] = sb
		return HarborKit._style_cache[key] as StyleBoxFlat


## An empty place: only a dashed outline.
class DashedBox extends Control:
	var dash_color: Color = INK_MUTED_DARK

	func _draw() -> void:
		var area := Rect2(Vector2.ZERO, size).grow(-1.0)
		var corners := [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]
		for i in 4:
			draw_dashed_line(corners[i], corners[(i + 1) % 4], dash_color, 1.0, 4.0)

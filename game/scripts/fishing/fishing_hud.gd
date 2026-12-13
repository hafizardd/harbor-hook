class_name FishingHUD
extends Control
## Fishing HUD (PLAN §7.8): day clock, catch counter, lure and depth, cast
## power with the sweet spot and wind, tension gauge with the safe band,
## stamina, drag and line out, strike flash, net/gaff meter, result card with
## a turntable and the end-of-day summary.

signal auto_fish_pressed
signal end_day_pressed
signal again_pressed
signal return_pressed

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const BODY_FONT := preload("res://ui/fonts/Nunito-600.ttf")
const INK := Color(0.07, 0.13, 0.17, 0.86)
const PAPER := Color(0.99, 0.96, 0.9)
const STYLE_NAMES := {"steady": "Steady", "twitch": "Twitch", "pause": "Pause / sink"}

var controller: FishingController
var colorblind: bool = false

var _title: Label
var _clock: Label
var _catch: Label
var _lure: Label
var _hint: Label
var _banner: Label
var _banner_t: float = 0.0
var _auto_btn: Button
var _end_btn: Button
var _card: PanelContainer
var _card_title: Label
var _again_btn: Button
var _summary_shown_ms: int = 0
const SUMMARY_KEY_DELAY_MS := 600
var _again_text: String = "Fish another day"
var _summary_note: String = ""
var _last_summary: CatchResult
var _card_body: Label
var _card_badge: Label
var _turntable: Node3D
var _summary: PanelContainer
var _summary_body: Label
var _flash: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var top := PanelContainer.new()
	top.name = "TopLeft"
	top.position = Vector2(16, 14)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 2)
	top.add_child(tv)
	_title = _label(tv, 18, true)
	_clock = _label(tv, 16, false)
	_catch = _label(tv, 15, false)

	var right := HBoxContainer.new()
	right.name = "TopRight"
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.offset_left = -390
	right.offset_right = -16
	right.offset_top = 14
	right.alignment = BoxContainer.ALIGNMENT_END
	right.add_theme_constant_override("separation", 8)
	add_child(right)
	_auto_btn = Button.new()
	_auto_btn.text = "Auto-fish the rest (Q)"
	_auto_btn.tooltip_text = "Let the day finish on its own: an average haul, no rare fish."
	_auto_btn.focus_mode = Control.FOCUS_NONE
	_auto_btn.pressed.connect(func() -> void: auto_fish_pressed.emit())
	right.add_child(_auto_btn)
	_end_btn = Button.new()
	_end_btn.text = "End day (Esc)"
	_end_btn.focus_mode = Control.FOCUS_NONE
	_end_btn.pressed.connect(func() -> void: end_day_pressed.emit())
	right.add_child(_end_btn)

	var bottom := PanelContainer.new()
	bottom.name = "LurePanel"
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	bottom.offset_left = 16
	bottom.offset_top = -86
	bottom.offset_bottom = -14
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)
	_lure = _label(bottom, 15, false)

	_hint = Label.new()
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_left = -360
	_hint.offset_right = 360
	_hint.offset_top = -44
	_hint.offset_bottom = -14
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", PAPER)
	_hint.add_theme_color_override("font_outline_color", Color(0.05, 0.09, 0.12))
	_hint.add_theme_constant_override("outline_size", 6)
	add_child(_hint)

	_banner = Label.new()
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_left = -330
	_banner.offset_right = 330
	_banner.offset_top = 92
	_banner.offset_bottom = 132
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_override("font", HEADING_FONT)
	_banner.add_theme_font_size_override("font_size", 22)
	_banner.add_theme_color_override("font_outline_color", Color(0.05, 0.09, 0.12))
	_banner.add_theme_constant_override("outline_size", 8)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_banner)

	_build_card()
	_build_summary()


func setup(p_controller: FishingController) -> void:
	controller = p_controller
	if controller.message.is_connected(show_message):
		return
	controller.message.connect(show_message)
	controller.bite.connect(func(_a: FishAgent) -> void: _flash = 1.0)
	controller.fish_landed.connect(show_result)
	controller.session_completed.connect(show_summary)
	controller.state_changed.connect(func(s: int) -> void:
		if s != FishingController.State.RESULT:
			_card.visible = false
		if s != FishingController.State.SUMMARY:
			_summary.visible = false)


func reset() -> void:
	_card.visible = false
	_summary.visible = false
	_banner_t = 0.0
	_banner.text = ""


func show_message(text: String, kind: String) -> void:
	_banner.text = text
	_banner_t = 2.6
	var col := PAPER
	match kind:
		"good":
			col = Color(0.55, 0.95, 0.7) if not colorblind else Color(0.55, 0.8, 1.0)
		"warn":
			col = Color(1.0, 0.82, 0.35)
		"bad":
			col = Color(1.0, 0.5, 0.42) if not colorblind else Color(1.0, 0.65, 0.2)
	_banner.add_theme_color_override("font_color", col)


func _process(delta: float) -> void:
	if controller == null or not visible:
		return
	_time += delta
	_flash = maxf(0.0, _flash - delta * 2.5)
	if _banner_t > 0.0:
		_banner_t -= delta
		_banner.modulate.a = clampf(_banner_t / 0.4, 0.0, 1.0)
	var c := controller
	var S := FishingController.State
	_title.text = "%s  ·  %s" % [c.title if c.title != "" else _mode_name(c.mode), c.season.capitalize()]
	var secs := int(ceil(c.remaining))
	_clock.text = "Day clock  %d:%02d" % [secs / 60, secs % 60]
	if c.remaining < 15.0:
		_clock.add_theme_color_override("font_color", Color(0.85, 0.3, 0.2))
	else:
		_clock.remove_theme_color_override("font_color")
	_catch.text = "Catch  %d fish  ·  %.2f kg" % [c.result.catches.size(), c.result.total_weight_kg()]
	var lure_name := str(c.lure.data.get("name", "Lure"))
	var best := str(c.lure.data.get("best_retrieve", "steady"))
	var lure_line := "Lure: %s  (best: %s)" % [lure_name, STYLE_NAMES.get(best, best)]
	if c.state in [S.RETRIEVE, S.STRIKE]:
		lure_line += "\nWorking it: %s  ·  depth %.1f m (%s)" % [STYLE_NAMES.get(c.lure.style, c.lure.style), c.lure.depth(), c.lure.band()]
	elif c.state == S.READ:
		lure_line += "\nTab / 1-%d: change lure" % c.available_lures().size()
	_lure.text = lure_line
	_hint.text = _hint_for(c)
	_auto_btn.disabled = c.state == S.SUMMARY
	_end_btn.disabled = c.state == S.SUMMARY
	if _turntable != null and _card.visible:
		_turntable.rotation.y += delta * 1.2
	queue_redraw()


func _hint_for(c: FishingController) -> String:
	var S := FishingController.State
	match c.state:
		S.ARRIVE:
			return "Reading the water..."
		S.READ:
			return "Aim with the mouse or A/D + W/S. Hold click / Space to cast, let go at the marker."
		S.CAST:
			return ""
		S.RETRIEVE:
			return "Hold = steady reel  ·  Tap = twitch  ·  Let go = pause and sink. Wait for the BITE."
		S.STRIKE:
			return "STRIKE! Click / Space now!"
		S.FIGHT:
			return "Keep tension in the moving band: hold to reel  ·  Rod against the run: mouse or A/D  ·  Drag: wheel or W/S"
		S.LAND:
			return "Tap when the marker is in the window!"
		S.RESULT:
			return "Click / Space to continue"
	return ""


func _mode_name(m: String) -> String:
	match m:
		"boat":
			return "Boat"
		"festival":
			return "Festival contest"
	return "Pier"


# --- Gauges -----------------------------------------------------------------

func _draw() -> void:
	if controller == null:
		return
	var c := controller
	var S := FishingController.State
	var sz := size
	if c.state == S.READ:
		_draw_wind(Vector2(sz.x - 90, 120))
		if c.charging:
			_draw_power(Rect2(sz.x * 0.5 - 160, sz.y - 120, 320, 20))
	if c.sonar_tier > 0 and c.state not in [S.ARRIVE, S.RESULT, S.SUMMARY]:
		_draw_sonar(Rect2(22, sz.y - 290, 300, 170))
	if c.state in [S.RETRIEVE, S.STRIKE]:
		_draw_depth(Rect2(sz.x - 62, sz.y * 0.3, 22, sz.y * 0.4))
	if c.state in [S.FIGHT, S.LAND] and c.fight != null:
		_draw_fight(Rect2(sz.x - 140, sz.y * 0.22, 34, sz.y * 0.5))
		if c.fight.inked > 0.0:
			_draw_ink(c.fight.inked / FishFight.INK_TIME)
	if c.state == S.LAND:
		_draw_land(Rect2(sz.x * 0.5 - 180, sz.y * 0.62, 360, 26))
	if _flash > 0.0:
		var col := Color(1.0, 0.85, 0.3, _flash * 0.35)
		draw_rect(Rect2(Vector2.ZERO, sz), col, false, 18.0 * _flash)
		draw_string(HEADING_FONT, Vector2(sz.x * 0.5 - 40, sz.y * 0.42), "!", HORIZONTAL_ALIGNMENT_CENTER, 80, int(80 + 30 * _flash), Color(1.0, 0.85, 0.3, _flash))


func _good_color() -> Color:
	return Color(0.3, 0.6, 0.95) if colorblind else Color(0.3, 0.78, 0.5)


func _bad_color() -> Color:
	return Color(0.98, 0.6, 0.12) if colorblind else Color(0.92, 0.32, 0.28)


func _draw_panel(r: Rect2) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = INK
	sb.set_corner_radius_all(8)
	draw_style_box(sb, r.grow(6))


func _draw_power(r: Rect2) -> void:
	var c := controller
	_draw_panel(r)
	draw_rect(r, Color(0.15, 0.22, 0.26))
	draw_rect(Rect2(r.position, Vector2(r.size.x * c.power, r.size.y)), Color(0.98, 0.55, 0.2))
	var sx := r.position.x + r.size.x * c.sweet_power()
	draw_rect(Rect2(sx - 3, r.position.y - 8, 6, r.size.y + 16), PAPER)
	draw_string(BODY_FONT, r.position + Vector2(0, -12), "Power — let go at the white marker", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, PAPER)


func _draw_wind(at: Vector2) -> void:
	var w := controller.wind
	_draw_panel(Rect2(at - Vector2(40, 40), Vector2(80, 92)))
	draw_string(BODY_FONT, at + Vector2(-40, -26), "Wind", HORIZONTAL_ALIGNMENT_CENTER, 80, 14, PAPER)
	# Screen space: +x right, +z (out to sea) is up.
	var v := Vector2(w.x, -w.y)
	var len := clampf(v.length() / 2.0, 0.25, 1.0) * 30.0
	if v.length() > 0.05:
		var tip := at + v.normalized() * len
		draw_line(at, tip, PAPER, 3.0)
		var back := -v.normalized() * 8.0
		draw_line(tip, tip + back.rotated(0.5), PAPER, 3.0)
		draw_line(tip, tip + back.rotated(-0.5), PAPER, 3.0)
	draw_string(BODY_FONT, at + Vector2(-40, 44), "%.1f m/s" % w.length(), HORIZONTAL_ALIGNMENT_CENTER, 80, 13, PAPER)


func _draw_depth(r: Rect2) -> void:
	var c := controller
	_draw_panel(r)
	var max_d := 6.0
	var cols := [Color(0.35, 0.68, 0.72), Color(0.18, 0.45, 0.56), Color(0.08, 0.25, 0.36)]
	for i in 3:
		var y0 := r.position.y + r.size.y * (float(i) * 2.0 / max_d)
		draw_rect(Rect2(r.position.x, y0, r.size.x, r.size.y / 3.0), cols[i])
	var limit := r.position.y + r.size.y * clampf(c.lure.max_depth / max_d, 0.0, 1.0)
	draw_rect(Rect2(r.position.x, limit, r.size.x, r.end.y - limit), Color(0.2, 0.17, 0.13))
	var ly := r.position.y + r.size.y * clampf(c.lure.depth() / max_d, 0.0, 1.0)
	draw_rect(Rect2(r.position.x - 6, ly - 3, r.size.x + 12, 6), Color(1.0, 0.8, 0.3))
	draw_string(BODY_FONT, Vector2(r.position.x - 30, r.position.y - 10), "Depth", HORIZONTAL_ALIGNMENT_CENTER, 80, 13, PAPER)


func _draw_fight(r: Rect2) -> void:
	var f := controller.fight
	_draw_panel(Rect2(r.position.x - 10, r.position.y - 30, 124, r.size.y + 112))
	draw_string(BODY_FONT, r.position + Vector2(-4, -10), "Line", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, PAPER)
	draw_rect(r, Color(0.15, 0.22, 0.26))
	var top := 1.2
	var b0 := r.end.y - r.size.y * (f.safe_band.x / top)
	var b1 := r.end.y - r.size.y * (f.safe_band.y / top)
	draw_rect(Rect2(r.position.x, b1, r.size.x, b0 - b1), _good_color().darkened(0.25))
	var snap_y := r.end.y - r.size.y * (1.0 / top)
	draw_rect(Rect2(r.position.x, r.position.y, r.size.x, snap_y - r.position.y), _bad_color().darkened(0.35))
	var t := clampf(f.tension, 0.0, top)
	var ty := r.end.y - r.size.y * (t / top)
	var tcol := _good_color() if f.in_band() else (_bad_color() if f.tension > f.safe_band.y else Color(0.75, 0.8, 0.85))
	draw_rect(Rect2(r.position.x - 6, ty - 4, r.size.x + 12, 8), tcol.lightened(0.2))
	# Stamina
	var sr := Rect2(r.end.x + 14, r.position.y, 14, r.size.y)
	draw_rect(sr, Color(0.15, 0.22, 0.26))
	var sh := sr.size.y * f.stamina
	draw_rect(Rect2(sr.position.x, sr.end.y - sh, sr.size.x, sh), Color(0.95, 0.75, 0.25))
	draw_string(BODY_FONT, sr.position + Vector2(0, -10), "Fish", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, PAPER)
	# Drag pips + line out
	var py := r.end.y + 18
	draw_string(BODY_FONT, Vector2(r.position.x - 2, py + 10), "Drag", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, PAPER)
	for i in 5:
		var on := i < f.drag_step
		draw_rect(Rect2(r.position.x + 36 + i * 12, py, 9, 12), PAPER if on else Color(0.3, 0.38, 0.42))
	draw_string(BODY_FONT, Vector2(r.position.x - 2, py + 34), "Line %.1f m" % f.line_out, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, PAPER)
	var dir_txt := ""
	match f.direction:
		FishFight.Dir.LEFT:
			dir_txt = "<< runs left"
		FishFight.Dir.RIGHT:
			dir_txt = "runs right >>"
		FishFight.Dir.DOWN:
			dir_txt = "dives!"
		FishFight.Dir.TOWARD:
			dir_txt = "comes in"
		_:
			dir_txt = "pulls away"
	if f.surging:
		dir_txt = "SURGE! ease off"
	if f.jumping:
		dir_txt = "JUMP! stop reeling"
	draw_string(BODY_FONT, Vector2(r.position.x - 2, py + 54), dir_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.85, 0.45))


## Boat sonar: the water column along the aim line (or lure / hooked fish).
## Distance runs left to right, depth top to bottom.
func _draw_sonar(r: Rect2) -> void:
	var c := controller
	_draw_panel(r)
	var title := "Sonar" + ("  ·  species" if c.sonar_tier >= 2 else "") + ("  ·  sizes" if c.sonar_tier >= 3 else "")
	draw_string(BODY_FONT, r.position + Vector2(2, 12), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, PAPER)
	var plot := Rect2(r.position + Vector2(0, 20), r.size - Vector2(0, 20))
	var max_d := 6.0
	var range_m := c.sonar_range()
	draw_rect(plot, Color(0.03, 0.1, 0.13))
	# Band lines at 2 m and 4 m
	for d: float in [2.0, 4.0]:
		var y := plot.position.y + plot.size.y * d / max_d
		draw_dashed_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(0.35, 0.6, 0.65, 0.5), 1.0, 5.0)
		draw_string(BODY_FONT, Vector2(plot.position.x + 3, y - 3), "%d m" % int(d), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.6, 0.8, 0.85, 0.8))
	# Seabed
	var bed := PackedVector2Array()
	var floor_d := c.lure.max_depth if c.lure != null else max_d
	for i in 31:
		var t := float(i) / 30.0
		var d := minf(max_d, floor_d + 0.25 * sin(t * 9.0 + 1.3) + 0.15 * sin(t * 23.0))
		bed.append(Vector2(plot.position.x + plot.size.x * t, plot.position.y + plot.size.y * d / max_d))
	bed.append(plot.end)
	bed.append(Vector2(plot.position.x, plot.end.y))
	draw_colored_polygon(bed, Color(0.42, 0.3, 0.16))
	# Fish arcs
	for contact in c.sonar_contacts():
		var x := plot.position.x + plot.size.x * clampf(float(contact["dist"]) / range_m, 0.0, 1.0)
		var y := plot.position.y + plot.size.y * clampf(float(contact["depth"]) / max_d, 0.0, 1.0)
		var rad := clampf(4.0 + float(contact["weight_kg"]) * 2.0, 4.0, 14.0)
		var label := FishPond.sonar_label(contact, c.sonar_tier)
		var col := Color(1.0, 0.85, 0.3)
		if str(label["icon"]) != "":
			col = Color.html(str(contact["color"])).lightened(0.2)
		draw_arc(Vector2(x, y + rad * 0.5), rad, PI * 1.1, PI * 1.9, 10, col, 2.5)
		if str(label["icon"]) != "":
			draw_string(HEADING_FONT, Vector2(x - 5, y - rad * 0.4), str(label["icon"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		if str(label["size"]) != "":
			draw_string(BODY_FONT, Vector2(x + rad * 0.6, y + 4), str(label["size"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, PAPER)
	# Lure
	if c.state in [FishingController.State.RETRIEVE, FishingController.State.STRIKE]:
		var ld := c.lure.distance_to(c.origin)
		var lp := Vector2(plot.position.x + plot.size.x * clampf(ld / range_m, 0.0, 1.0), plot.position.y + plot.size.y * clampf(c.lure.depth() / max_d, 0.0, 1.0))
		draw_circle(lp, 3.5, PAPER)
	draw_string(BODY_FONT, Vector2(plot.end.x - 60, plot.end.y - 4), "%d m" % int(range_m), HORIZONTAL_ALIGNMENT_RIGHT, 56, 11, Color(0.8, 0.9, 0.9, 0.8))


func _draw_land(r: Rect2) -> void:
	var c := controller
	_draw_panel(r)
	draw_rect(r, Color(0.15, 0.22, 0.26))
	var w := c.land_window()
	draw_rect(Rect2(r.position.x + r.size.x * (0.5 - w), r.position.y, r.size.x * w * 2.0, r.size.y), _good_color())
	var mx := r.position.x + r.size.x * c.land_marker()
	draw_rect(Rect2(mx - 3, r.position.y - 6, 6, r.size.y + 12), PAPER)
	draw_string(HEADING_FONT, r.position + Vector2(0, -12), ("NET IT!" if c.land_kind == "net" else "GAFF IT!"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 18, PAPER)


func _draw_ink(amount: float) -> void:
	var a := clampf(amount, 0.0, 1.0) * 0.75
	var sz := size
	for i in 7:
		var p := Vector2(sz.x * (0.2 + 0.1 * i), sz.y * (0.35 + 0.08 * sin(float(i) * 2.1)))
		draw_circle(p, 90.0 + 30.0 * sin(float(i)), Color(0.03, 0.03, 0.06, a))


# --- Result card and summary ------------------------------------------------

func _build_card() -> void:
	_card = PanelContainer.new()
	_card.name = "ResultCard"
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_card.offset_left = -190
	_card.offset_right = 190
	_card.offset_top = -170
	_card.offset_bottom = 150
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_card.add_child(v)
	_card_badge = _label(v, 15, true)
	_card_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_badge.add_theme_color_override("font_color", Color(0.85, 0.45, 0.1))
	_card_title = _label(v, 24, true)
	_card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var svc := SubViewportContainer.new()
	svc.custom_minimum_size = Vector2(340, 130)
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(svc)
	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	sv.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	svc.add_child(sv)
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 0.15, 1.0)
	cam.fov = 35.0
	sv.add_child(cam)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 30, 0)
	sv.add_child(light)
	_turntable = Node3D.new()
	sv.add_child(_turntable)
	var fish := HarborArt.model("food-kit", "fish", 1.4)
	fish.rotation.z = PI * 0.5
	_turntable.add_child(fish)
	_card_body = _label(v, 15, false)
	_card_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hint := _label(v, 13, false)
	hint.text = "Click / Space to continue"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate.a = 0.7


func show_result(e: Dictionary) -> void:
	var badges: Array[String] = []
	if bool(e.get("is_first", false)):
		badges.append("FIRST CATCH!")
	if bool(e.get("is_record", false)):
		badges.append("NEW RECORD!")
	_card_badge.text = "  ·  ".join(badges)
	_card_badge.visible = not badges.is_empty()
	_card_title.text = str(e.get("species_name", "Fish"))
	var handling := float(e.get("handling", 0.0))
	_card_body.text = "%.1f cm  ·  %.2f kg  ·  Grade %s\nHandling %d%%  ·  %s  ·  +%d XP" % [
		float(e.get("length_cm", 0.0)), float(e.get("weight_kg", 0.0)), str(e.get("grade", "C")),
		int(round(handling * 100.0)), str(e.get("morph", "normal")).capitalize(), int(e.get("xp", 0))]
	_card.visible = true
	_card.scale = Vector2(0.85, 0.85)
	_card.pivot_offset = _card.size * 0.5
	create_tween().tween_property(_card, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _build_summary() -> void:
	_summary = PanelContainer.new()
	_summary.name = "Summary"
	_summary.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_summary.offset_left = -230
	_summary.offset_right = 230
	_summary.offset_top = -110
	_summary.offset_bottom = 110
	_summary.visible = false
	add_child(_summary)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_summary.add_child(v)
	var t := _label(v, 22, true)
	t.text = "Fishing day over"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_body = _label(v, 15, false)
	_summary_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 10)
	v.add_child(hb)
	var again := Button.new()
	again.name = "AgainBtn"
	again.text = "Fish another day (Space)"
	again.focus_mode = Control.FOCUS_NONE
	again.pressed.connect(func() -> void: again_pressed.emit())
	hb.add_child(again)
	_again_btn = again
	var back := Button.new()
	back.name = "ReturnBtn"
	back.text = "Back to the harbor (Esc)"
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func() -> void: return_pressed.emit())
	hb.add_child(back)


## Summary-card options set by the host: again_text "" hides the again button;
## note is an extra line under the stats. Can be called before or after show_summary.
func set_summary_options(again_text: String, note: String) -> void:
	_again_text = again_text
	_summary_note = note
	if _again_btn != null:
		_again_btn.text = again_text + " (Space)"
		_again_btn.visible = again_text != ""
	if _last_summary != null and _summary.visible:
		show_summary(_last_summary)


## True once the summary has been up long enough to take keyboard input, so the
## key that ended the day (or dismissed the last card) can't also skip it.
func summary_accepts_keys() -> bool:
	return _summary.visible and Time.get_ticks_msec() - _summary_shown_ms >= SUMMARY_KEY_DELAY_MS


func has_again() -> bool:
	return _again_btn != null and _again_btn.visible


func show_summary(r: CatchResult) -> void:
	if not _summary.visible:
		_summary_shown_ms = Time.get_ticks_msec()
	_last_summary = r
	_card.visible = false
	var hits := 0
	for s in r.strike_log:
		if s >= 0.0:
			hits += 1
	_summary_body.text = "%s\nCasts: %d  ·  Strikes: %d/%d  ·  Snaps: %d  ·  Lost: %d\nOwner XP: +%d" % [
		r.summary_text(), r.bait_used, hits, r.strike_log.size(), r.line_snaps, r.lost_fish, r.total_xp()]
	if _summary_note != "":
		_summary_body.text += "\n" + _summary_note
	_summary.visible = true


func _label(parent: Node, font_size: int, heading: bool) -> Label:
	var l := Label.new()
	if heading:
		l.add_theme_font_override("font", HEADING_FONT)
	l.add_theme_font_size_override("font_size", font_size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

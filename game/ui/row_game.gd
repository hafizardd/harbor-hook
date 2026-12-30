class_name RowGame
extends Control
## The oars of the Blossom Regatta (#307) at the foot of the screen, while the
## boats race behind it. It draws a RowRace on the fight gauge's arc and feeds it
## the one button: Space, Enter or the mouse. Esc rests the oars, a second Esc
## gives up and comes in last.

signal done(place: int)

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const BODY_FONT := preload("res://ui/fonts/Nunito-600.ttf")
const RADIUS := 225.0
const EMPTY := Color(0.25, 0.34, 0.39)
const SOFT := Color(0.88, 0.95, 0.98)
const LANE := 6.0
const WORDS := {"good": "Good stroke!", "early": "Too early", "late": "Too late", "missed": "You missed one"}
const PLACES := {1: "1st of 4", 2: "2nd of 4", 3: "3rd of 4", 4: "4th of 4"}

var race: RowRace
var colorblind: bool = false
var held: bool = false
## Moves the boats in the harbor: gets the race every frame.
var show_race: Callable
var sound: Callable # gets the name of a sound for every pull

var _finished: bool = false
var _flash: float = 0.0


func setup(p_race: RowRace, p_colorblind: bool) -> void:
	name = "RowGame"
	race = p_race
	colorblind = p_colorblind
	custom_minimum_size = Vector2(540, 206)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _process(delta: float) -> void:
	if _finished:
		return
	if not held:
		race.step(minf(delta, 0.1))
	_flash = maxf(0.0, _flash - delta * 3.0)
	if show_race.is_valid():
		show_race.call(race)
	queue_redraw()
	if race.is_done():
		_finish(race.place())


func step_back() -> bool:
	if held:
		_finish(4)
	else:
		held = true
	return true


func _finish(place: int) -> void:
	if _finished:
		return
	_finished = true
	done.emit(place)


func _gui_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	var click := event as InputEventMouseButton
	var hit := (key != null and not key.echo and key.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]) \
		or (click != null and click.button_index == MOUSE_BUTTON_LEFT)
	if hit and event.is_pressed():
		if held:
			held = false
		else:
			pull()
	# Space and Enter must not press a button too, echoes included.
	if hit or (key != null and key.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_TAB]):
		accept_event()


func pull() -> void:
	if race.wait > 0.0 or race.has_rowed():
		return
	race.press()
	_flash = 1.0
	if sound.is_valid():
		sound.call("splash" if race.last == "good" else "rod_creak")


func status() -> String:
	if held:
		return "Oars at rest. Space rows on, Esc gives up"
	if race.wait > 0.0:
		return "Press Space when the oar is in the green"
	if race.last == "":
		return "Row!"
	return str(WORDS[race.last])


func _draw() -> void:
	var good := GaugeArc.good_color(colorblind)
	var bad := GaugeArc.bad_color(colorblind)
	draw_style_box(_backing(), Rect2(Vector2.ZERO, size))
	var center := Vector2(size.x * 0.5, 28.0 + RADIUS)
	GaugeArc.segment(self, center, RADIUS, 0.0, 1.0, 22.0, EMPTY, true)
	var g0 := RowRace.GREEN_AT - race.green_half
	var g1 := RowRace.GREEN_AT + race.green_half
	GaugeArc.segment(self, center, RADIUS, g0, g1, 22.0, good)
	for edge: float in [g0, g1]:
		GaugeArc.tick(self, center, RADIUS, edge, 13.0, GaugeArc.PAPER, 2.4)
	var at := clampf(race.phase, 0.005, 0.995)
	var hit := race.last == "good"
	GaugeArc.segment(self, center, RADIUS, 0.005, at, 10.0, Color(GaugeArc.PAPER, 0.35 if race.has_rowed() else 0.8))
	GaugeArc.tick(self, center, RADIUS, at, 17.0, GaugeArc.PAPER, 4.6)
	var knob := center + GaugeArc.dir(at) * RADIUS
	draw_circle(knob, 7.0 + 6.0 * _flash, Color((good if hit else bad), 0.35 + 0.65 * _flash) if _flash > 0.0 else GaugeArc.PAPER, true, -1.0, true)
	draw_circle(knob, 4.2, good if race.in_green() else Color(0.76, 0.84, 0.88), true, -1.0, true)

	var words := Loc.t(status())
	draw_multiline_string(HEADING_FONT, Vector2(center.x - 128.0, 90.0), words, HORIZONTAL_ALIGNMENT_CENTER, 256.0, 16, 2,
		GaugeArc.PAPER if race.last in ["", "good"] or held else bad.lightened(0.32))
	_draw_course(good)


## The four boats from above, the player's on top and named by its place.
func _draw_course(good: Color) -> void:
	var left := 120.0
	var wide := size.x - 240.0
	var top := size.y - 54.0
	for i in 4:
		var y := top + float(i) * (LANE + 4.0)
		var mine := i == 0
		draw_line(Vector2(left, y), Vector2(left + wide, y), Color(EMPTY, 1.0), 2.0, true)
		var x := left + wide * race.boats[i]
		draw_line(Vector2(left, y), Vector2(x, y), good if mine else Color(SOFT, 0.35), 3.0 if mine else 2.0, true)
		draw_circle(Vector2(x, y), 5.5 if mine else 4.0, GaugeArc.PAPER if mine else Color(0.62, 0.72, 0.78), true, -1.0, true)
	draw_line(Vector2(left + wide, top - 6.0), Vector2(left + wide, top + 3.0 * (LANE + 4.0) + 6.0), GaugeArc.PAPER, 2.0, true)
	draw_string(HEADING_FONT, Vector2(8.0, top + 6.0), Loc.t("You"), HORIZONTAL_ALIGNMENT_RIGHT, left - 20.0, 14, GaugeArc.PAPER)
	draw_string(BODY_FONT, Vector2(left + wide + 14.0, top + 20.0), Loc.t(str(PLACES[race.place()])), HORIZONTAL_ALIGNMENT_LEFT, 100.0, 14, GaugeArc.PAPER)


func _backing() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = GaugeArc.INK
	sb.set_corner_radius_all(12)
	if has_focus(true):
		sb.set_border_width_all(2)
		sb.border_color = Color(0.18, 0.5, 0.54, 0.6)
	return sb

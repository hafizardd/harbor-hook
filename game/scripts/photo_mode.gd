class_name PhotoMode
extends CanvasLayer
## Photo mode (#110): the world stops, the HUD goes away and a free camera, a
## few looks and a frame make a picture. It changes nothing for good: the whole
## tree is paused, it films with a camera of its own, and close() gives back the
## hour it borrowed. The harbor scene opens it and says where the camera may go.

signal closed
signal shutter

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const FILTER_SHADER := preload("res://shaders/photo_filter.gdshader")
const THEME := preload("res://ui/harbor_theme.tres")
const PAPER := Color(0.985, 0.960, 0.905)
const FOLDER := "Harbor Hook"
## Hours to choose from on TimeOfDay's 0..1 scale; -1 is the real one.
const TIMES: Array[Dictionary] = [
	{"name": "Now", "time": -1.0}, {"name": "Morning", "time": 0.10}, {"name": "Noon", "time": 0.40},
	{"name": "Golden hour", "time": 0.68}, {"name": "Dusk", "time": 0.755}, {"name": "Night", "time": 0.90},
]
const FILTERS: Array[Dictionary] = [
	{"name": "Natural"},
	{"name": "Honey", "tint": Color(1.06, 0.98, 0.84), "saturation": 1.08},
	{"name": "Fjord", "tint": Color(0.90, 0.99, 1.08), "saturation": 0.88},
	{"name": "Vivid", "saturation": 1.32, "contrast": 1.10},
	{"name": "Faded", "tint": Color(1.02, 0.99, 0.93), "saturation": 0.72, "contrast": 0.92, "lift": 0.09},
	{"name": "Sepia", "mono": 1.0, "tone": Color(1.12, 0.94, 0.72), "lift": 0.03},
	{"name": "Ink", "mono": 1.0, "contrast": 1.16},
]
const FRAMES: Array[String] = ["None", "Postcard", "Square"]
const PAN_SPEED := 0.62 # of the picture's height per second
const TURN_SPEED := 62.0
const TILT_SPEED := 34.0
const NOTE_TIME := 3.2
const TITLE_MAX := 32
const CARD_EDGE := 3.4 # the postcard's border, in hundredths of the picture's height
const CARD_FOOT := 13.0
const TITLE_PX := 5.2
const NOT_PRINTABLE := "The card can't print that character"

## Pictures go here; "" = the player's Pictures folder. Tests set their own.
var folder_override: String = ""
var last_path: String = ""

var _open: bool = false
var _busy: bool = false
var _was_paused: bool = false
var _cam: Camera3D
var _old_cam: Camera3D
var _tod: TimeOfDay
var _real_time: float = 0.0
var _moved := Callable()
var _keep_inside := Callable()
var _floor := Callable()

var _focus := Vector3.ZERO
var _yaw: float = 0.0
var _pitch: float = 0.0
var _height: float = 10.0
var _now_focus := Vector3.ZERO
var _now_yaw: float = 0.0
var _now_pitch: float = 0.0
var _now_height: float = 10.0
var _yaw_range := Vector2(-INF, INF)
var _pitch_range := Vector2(-72.0, -14.0)
var _height_range := Vector2(5.0, 25.0)

var time_index: int = 0
var filter_index: int = 0
var frame_index: int = 0
var vignette: bool = false
var logo: bool = true
var _place: String = ""
var _caption: String = ""

var _root: Control
var _filter: ColorRect
var _filter_mat: ShaderMaterial
var _frame: Control
var _bar: Control
var _flash: ColorRect
var _note: PanelContainer
var _note_lbl: Label
var _note_t: float = 0.0
var _title: LineEdit # lies on the card; the frame draws its words
var _tip: PanelContainer
var _tip_lbl: Label
var _tip_error: String = ""
var _values: Dictionary = {}


func _init() -> void:
	name = "PhotoMode"
	layer = 40 # above every HUD, below the fades of SceneRouter
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	_cam = Camera3D.new()
	_cam.name = "PhotoCamera"
	_cam.near = 0.3
	_cam.far = 260.0
	add_child(_cam)
	_root = Control.new()
	_root.theme = THEME
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_filter = _full_rect("Filter")
	_filter_mat = ShaderMaterial.new()
	_filter_mat.shader = FILTER_SHADER
	_filter.material = _filter_mat
	_frame = Control.new()
	_frame.name = "Frame"
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.draw.connect(_draw_frame)
	_root.add_child(_frame)
	_build_title()
	_build_bar()
	_bar.visibility_changed.connect(_apply_title)
	_frame.resized.connect(_apply_look)
	_flash = _full_rect("Flash")
	_flash.color = Color(1.0, 0.99, 0.95)
	_flash.modulate.a = 0.0
	set_process(false)
	set_process_input(false)
	set_process_unhandled_input(false)


func _exit_tree() -> void:
	if _open: # the game is quitting or changing scene
		_open = false
		get_tree().paused = _was_paused


func is_open() -> bool:
	return _open


## `shot`: focus, yaw, pitch, height (metres of world in the picture's height)
## and fov to start from; yaw_range, pitch_range, height_range; keep_inside
## (Vector3 -> Vector3) for the focus and floor (x, z -> lowest camera height);
## moved, called after the camera or the hour changed; place and caption for the postcard.
func open(shot: Dictionary, time_of_day: TimeOfDay) -> void:
	if _open:
		return
	_open = true
	_was_paused = get_tree().paused
	_old_cam = get_viewport().get_camera_3d()
	_tod = time_of_day
	_real_time = _tod.time
	_focus = shot["focus"]
	_yaw = float(shot["yaw"])
	_pitch = float(shot["pitch"])
	_height = float(shot["height"])
	_cam.fov = float(shot.get("fov", 30.0))
	_yaw_range = shot.get("yaw_range", Vector2(-INF, INF))
	_pitch_range = shot.get("pitch_range", Vector2(-72.0, -14.0))
	_height_range = shot.get("height_range", Vector2(5.0, 25.0))
	_keep_inside = shot.get("keep_inside", Callable())
	_floor = shot.get("floor", Callable())
	_moved = shot.get("moved", Callable())
	_place = str(shot.get("place", "Skarra"))
	_caption = str(shot.get("caption", ""))
	time_index = 0
	filter_index = 0
	frame_index = 0
	vignette = false
	logo = true
	_title.text = ""
	_tip_error = ""
	get_tree().paused = true
	visible = true
	_bar.visible = true
	_note.visible = false
	_flash.modulate.a = 0.0
	_cam.make_current()
	_snap()
	_apply_look()
	for on: Callable in [set_process, set_process_input, set_process_unhandled_input]:
		on.call(true)


func close() -> void:
	if not _open or _busy:
		return
	_title.release_focus()
	_tod.set_time(_real_time)
	if is_instance_valid(_old_cam):
		_old_cam.make_current()
	else:
		_cam.clear_current()
	_open = false
	visible = false
	for on: Callable in [set_process, set_process_input, set_process_unhandled_input]:
		on.call(false)
	get_tree().paused = _was_paused
	closed.emit()


# ---------------------------------------------------------------- camera ----

func turn(degrees: float) -> void:
	_yaw = clampf(_yaw + degrees, _yaw_range.x, _yaw_range.y)


func tilt(degrees: float) -> void:
	_pitch = clampf(_pitch + degrees, _pitch_range.x, _pitch_range.y)


## > 1 moves away.
func zoom(factor: float) -> void:
	_height = clampf(_height * factor, _height_range.x, _height_range.y)


## Moves the view by a part of the picture's height, along the ground.
func pan(by: Vector2) -> void:
	var flat := Basis(Vector3.UP, deg_to_rad(_yaw))
	_focus += flat * Vector3(by.x, 0.0, by.y) * _height
	if _keep_inside.is_valid():
		_focus = _keep_inside.call(_focus)


func get_view_height() -> float:
	return _now_height


func get_camera() -> Camera3D:
	return _cam


func _snap() -> void:
	_now_focus = _focus
	_now_yaw = _yaw
	_now_pitch = _pitch
	_now_height = _height
	_place_camera()


func _place_camera() -> void:
	var rot := Basis.from_euler(Vector3(deg_to_rad(_now_pitch), deg_to_rad(_now_yaw), 0.0))
	var eye := _now_focus + rot * Vector3(0.0, 0.0, _now_height / (2.0 * tan(deg_to_rad(_cam.fov) * 0.5)))
	if _floor.is_valid():
		eye.y = maxf(eye.y, float(_floor.call(eye.x, eye.z)))
	_cam.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(_now_focus, Vector3.UP)
	if _moved.is_valid():
		_moved.call(_cam)


func _process(delta: float) -> void:
	if _note_t > 0.0:
		_note_t -= delta
		if _note_t <= 0.0:
			_note.visible = false
	_flash.modulate.a = move_toward(_flash.modulate.a, 0.0, delta * 3.0)
	if _busy or is_typing(): # the camera keys are letters of the title now
		_glide(delta)
		return
	pan(Vector2(_axis([KEY_A, KEY_LEFT], [KEY_D, KEY_RIGHT]), _axis([KEY_W, KEY_UP], [KEY_S, KEY_DOWN])) * PAN_SPEED * delta)
	turn(_axis([KEY_Q], [KEY_E]) * TURN_SPEED * delta)
	tilt(_axis([KEY_R], [KEY_F]) * TILT_SPEED * delta)
	zoom(1.0 + _axis([KEY_PAGEUP, KEY_EQUAL, KEY_KP_ADD], [KEY_PAGEDOWN, KEY_MINUS, KEY_KP_SUBTRACT]) * 0.9 * delta)
	_glide(delta)


## The camera follows where it was sent.
func _glide(delta: float) -> void:
	var k := 1.0 - exp(-12.0 * delta)
	var before := [_now_focus, _now_yaw, _now_pitch, _now_height]
	_now_focus = _now_focus.lerp(_focus, k)
	_now_yaw = lerpf(_now_yaw, _yaw, k)
	_now_pitch = lerpf(_now_pitch, _pitch, k)
	_now_height = lerpf(_now_height, _height, k)
	if before != [_now_focus, _now_yaw, _now_pitch, _now_height]:
		_place_camera()


static func _axis(less: Array[Key], more: Array[Key]) -> float:
	var v := 0.0
	for key in less:
		if Input.is_physical_key_pressed(key):
			v = -1.0
	for key in more:
		if Input.is_physical_key_pressed(key):
			v += 1.0
			break
	return v


# ----------------------------------------------------------------- input ----

## Every key belongs to photo mode while it is open, and to the title while one
## is typed: then only Enter, Esc and Tab are ours, and they end the typing.
func _input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and is_typing() and not _title.get_global_rect().has_point(click.position):
		_title.release_focus()
	var key := event as InputEventKey
	if key == null:
		return
	if is_typing() and not _busy and not _router_busy():
		if key.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE, KEY_TAB]:
			get_viewport().set_input_as_handled()
			if key.pressed and not key.echo:
				_title.release_focus()
		return
	get_viewport().set_input_as_handled()
	if not key.pressed or key.echo or _busy or _router_busy():
		return
	match key.physical_keycode:
		KEY_ESCAPE, KEY_K:
			close()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			take()
		KEY_TAB, KEY_H:
			toggle_bar()
		KEY_T:
			next_time()
		KEY_C:
			next_filter()
		KEY_B:
			next_frame()
		KEY_V:
			toggle_vignette()
		KEY_L:
			toggle_logo()
		KEY_N:
			edit_title()


## Looked up by path: -s scripts compile this class before autoloads exist.
func _router_busy() -> bool:
	var router := get_node_or_null("/root/SceneRouter")
	return router != null and bool(router.call("is_busy"))


## Drag turns and tilts, drag with the right or middle button moves, the wheel zooms.
func _unhandled_input(event: InputEvent) -> void:
	if _busy:
		return
	var button := event as InputEventMouseButton
	if button != null and button.pressed:
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(0.92)
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.0 / 0.92)
	var motion := event as InputEventMouseMotion
	if motion != null and motion.button_mask != 0:
		var by := motion.relative / maxf(_root.size.y, 1.0)
		if motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			turn(-by.x * 150.0)
			tilt(-by.y * 90.0)
		else:
			pan(-by * 1.15)


# ----------------------------------------------------------------- looks ----

func next_time() -> void:
	time_index = (time_index + 1) % TIMES.size()
	var hour := float(TIMES[time_index]["time"])
	_tod.set_time(_real_time if hour < 0.0 else hour)
	if _moved.is_valid():
		_moved.call(_cam)
	_apply_look()


func next_filter() -> void:
	filter_index = (filter_index + 1) % FILTERS.size()
	_apply_look()


func next_frame() -> void:
	frame_index = (frame_index + 1) % FRAMES.size()
	_apply_look()


func toggle_vignette() -> void:
	vignette = not vignette
	_apply_look()


func toggle_logo() -> void:
	logo = not logo
	_apply_look()


## Puts the cursor on the card, when the frame has a title to write.
func edit_title() -> void:
	if _title.is_visible_in_tree():
		_title.edit()


func is_typing() -> bool:
	return _title.has_focus()


func default_title() -> String:
	return Loc.f("Greetings from %s", _place)


## What the postcard says: the player's words, or the default when there are none.
func postcard_title() -> String:
	var own := _title.text.strip_edges()
	return own if own != "" else default_title()


## What the card's font can print: no line breaks, no emoji, no letters it lacks.
static func printable(words: String) -> String:
	var out := ""
	for c in words.replace("\n", " ").replace("\t", " "):
		if HEADING_FONT.has_char(c.unicode_at(0)):
			out += c
	return out


func _on_title_changed(words: String) -> void:
	# A full field sends this after it refused letters: that tip stays.
	if words.length() < TITLE_MAX or _tip_error == NOT_PRINTABLE:
		_tip_error = ""
	var clean := printable(words)
	if clean != words:
		var at := printable(words.left(_title.caret_column)).length()
		_title.text = clean
		_title.caret_column = at
		_tip_error = NOT_PRINTABLE
	_apply_title()


## The field took what fits and refused the rest.
func _on_title_too_long(_rest: String) -> void:
	_tip_error = Loc.f("A title has %d characters at most", TITLE_MAX)
	_apply_title()


func _on_title_focus(typing: bool) -> void:
	_tip_error = ""
	if not typing:
		_title.text = _title.text.strip_edges()
	_apply_title()


## Lays the field exactly over the words the frame draws, and says how to use it.
func _apply_title() -> void:
	var area := _frame.size
	var u := area.y / 100.0
	_title.visible = FRAMES[frame_index] == "Postcard" and _bar.visible
	_tip.visible = _title.visible
	if _title.visible:
		var px := int(title_size(area))
		_title.add_theme_font_size_override("font_size", px)
		_title.add_theme_constant_override("caret_width", maxi(2, int(0.35 * u)))
		_title.size = Vector2(title_room(area) + 0.6 * u, HEADING_FONT.get_height(px))
		_title.position = _title_foot(area) - Vector2(0.0, HEADING_FONT.get_ascent(px))
		_title.caret_column = _title.caret_column # a smaller size lets it scroll back
		if _tip_error != "":
			_tip_lbl.text = _tip_error
		elif is_typing():
			_tip_lbl.text = Loc.f("%d of %d characters. Enter when done", [_title.text.length(), TITLE_MAX])
		else:
			_tip_lbl.text = "Click the title to change it (N)"
		var full := is_typing() and _title.text.length() >= TITLE_MAX
		_tip_lbl.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE.lightened(0.35) if full or _tip_error != "" else HudIcons.CREAM)
		_tip.size = Vector2.ZERO # as small as its words
		_tip.position = Vector2(CARD_EDGE * u + 12.0, area.y - CARD_FOOT * u - _tip.get_combined_minimum_size().y - 10.0)
	_frame.queue_redraw()


## Where the title's first letter stands.
func _title_foot(area: Vector2) -> Vector2:
	var u := area.y / 100.0
	return Vector2((CARD_EDGE + 0.4) * u, area.y - (CARD_FOOT - 6.6) * u)


func _draw_title(area: Vector2) -> void:
	var foot := _title_foot(area)
	var u := area.y / 100.0
	var px := title_size(area)
	var ink := HarborArt.SHED_SLATE.darkened(0.35)
	var typing := is_typing()
	var words := _shown_title()
	if typing and _title.text == "":
		ink.a = 0.35 # what the card says when nothing is written
	_text(foot, words, px, ink)
	if not _title.visible: # the picture itself, or the bar is hidden
		return
	var wide := HEADING_FONT.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px)).x
	var y := foot.y + 1.35 * u
	_frame.draw_dashed_line(Vector2(foot.x, y), Vector2(foot.x + clampf(wide, 24.0 * u, title_room(area)), y),
			HarborHUD.ACCENT_ORANGE if typing else HarborHUD.INK_MUTED, maxf(1.5, 0.3 * u), 1.1 * u)


## While typing, exactly what is in the field, so the caret stands where it should.
func _shown_title() -> String:
	return _title.text if is_typing() and _title.text != "" else postcard_title()


func toggle_bar() -> void:
	_bar.visible = not _bar.visible
	if not _bar.visible:
		_show_note("Press Tab for the controls")
	else:
		_note.visible = false


func _apply_look() -> void:
	var look := FILTERS[filter_index]
	_filter.visible = filter_index > 0 or vignette
	var tint: Color = look.get("tint", Color.WHITE)
	var tone: Color = look.get("tone", Color.WHITE)
	_filter_mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	_filter_mat.set_shader_parameter("tone", Vector3(tone.r, tone.g, tone.b))
	for part: Array in [["saturation", 1.0], ["contrast", 1.0], ["lift", 0.0], ["mono", 0.0]]:
		_filter_mat.set_shader_parameter(str(part[0]), float(look.get(part[0], part[1])))
	_filter_mat.set_shader_parameter("vignette", 0.62 if vignette else 0.0)
	var area := _root.size
	_filter_mat.set_shader_parameter("half_width", 0.5 * minf(1.0, area.y / maxf(area.x, 1.0)) if FRAMES[frame_index] == "Square" else 0.5)
	for row: Array in [["time", TIMES[time_index]["name"]], ["filter", look["name"]], ["frame", FRAMES[frame_index]],
			["vignette", "On" if vignette else "Off"], ["logo", "On" if logo else "Off"]]:
		(_values[row[0]] as Button).text = str(row[1])
	_apply_title()


## The part of the screen that ends up in the picture.
func picture_rect(area: Vector2) -> Rect2:
	if FRAMES[frame_index] == "Square":
		var side := minf(area.x, area.y)
		return Rect2((area - Vector2(side, side)) * 0.5, Vector2(side, side))
	return Rect2(Vector2.ZERO, area)


func _draw_frame() -> void:
	var area := _frame.size
	var pic := picture_rect(area)
	var u := pic.size.y / 100.0
	if FRAMES[frame_index] == "Postcard":
		var edge := CARD_EDGE * u
		var foot := CARD_FOOT * u
		for r: Rect2 in [Rect2(0, 0, area.x, edge), Rect2(0, edge, edge, area.y - edge), Rect2(area.x - edge, edge, edge, area.y - edge), Rect2(edge, area.y - foot, area.x - edge * 2.0, foot)]:
			_frame.draw_rect(r, PAPER)
		var inner := Rect2(edge, edge, area.x - edge * 2.0, area.y - edge - foot)
		_frame.draw_rect(inner.grow(0.5 * u), HarborHUD.ACCENT_ORANGE, false, maxf(1.0, 0.28 * u))
		var base := area.y - foot
		_draw_title(area)
		_text(Vector2(edge + 0.5 * u, base + 10.6 * u), Loc.t(_caption), 2.7 * u, HarborHUD.INK_MUTED)
		if logo:
			_draw_logo(Vector2(area.x - edge - 0.4 * u, base + 8.2 * u), 4.6 * u, HarborHUD.ACCENT_ORANGE, false)
		return
	if FRAMES[frame_index] == "Square":
		# Only the middle is kept: the sides are dimmed here and cut off in the file.
		for r: Rect2 in [Rect2(0, 0, pic.position.x, area.y), Rect2(pic.end.x, 0, area.x - pic.end.x, area.y)]:
			_frame.draw_rect(r, Color(0.05, 0.09, 0.12, 0.72))
	if logo:
		_draw_logo(pic.end - Vector2(3.0, 3.2) * u, 4.4 * u, HudIcons.CREAM, true)


## The room for the title on the card: from the left edge to the logo.
func title_room(area: Vector2) -> float:
	var u := area.y / 100.0
	return area.x - 2.0 * (CARD_EDGE + 0.4) * u - (_logo_width(4.6 * u) + 3.0 * u if logo else 0.0)


## Text size of the title: smaller when the words would not fit in their room.
func title_size(area: Vector2) -> float:
	var px := TITLE_PX * area.y / 100.0
	var words := _shown_title()
	var room := title_room(area)
	while px > 6.0 and HEADING_FONT.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px)).x > room:
		px -= 1.0
	return px


func _logo_width(px: float) -> float:
	return HEADING_FONT.get_string_size(Loc.t("Harbor Hook"), HORIZONTAL_ALIGNMENT_LEFT, -1, int(px)).x + px * 1.37


func _draw_logo(right_foot: Vector2, px: float, col: Color, outline: bool) -> void:
	var words := Loc.t("Harbor Hook")
	var wide := HEADING_FONT.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px)).x
	_text(right_foot - Vector2(wide, 0.0), words, px, col, outline)
	var icon := px * 1.15
	_frame.draw_texture_rect(HudIcons.get_icon("harbor", col), Rect2(right_foot + Vector2(-wide - icon - px * 0.22, -px * 0.90), Vector2(icon, icon)), false)


## Draws the words as they are: a title the player typed is never translated.
func _text(at: Vector2, words: String, px: float, col: Color, outline: bool = false) -> void:
	if outline:
		_frame.draw_string_outline(HEADING_FONT, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px), int(px * 0.24), Color(0.05, 0.09, 0.12, 0.55))
	_frame.draw_string(HEADING_FONT, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px), col)


# --------------------------------------------------------------- picture ----

## Takes the picture: one frame without the bar, then the file.
func take() -> void:
	if _busy or not _open:
		return
	_busy = true
	var bar_was := _bar.visible
	_bar.visible = false
	_note.visible = false
	_flash.modulate.a = 0.0
	await get_tree().process_frame
	var image: Image = null
	if DisplayServer.get_name() != "headless": # nothing is ever drawn there
		await RenderingServer.frame_post_draw
		image = get_viewport().get_texture().get_image()
	_busy = false
	_bar.visible = bar_was
	var done := store(image)
	if bool(done["ok"]):
		shutter.emit()
		if not HudMotion.is_reduced(self):
			_flash.modulate.a = 0.8
	_show_note(str(done["text"]))


## Cuts the picture to its frame and writes it. Returns {ok, text, path}.
func store(image: Image) -> Dictionary:
	if image == null or image.is_empty():
		return {"ok": false, "text": "The picture could not be taken.", "path": ""}
	if FRAMES[frame_index] == "Square":
		image = image.get_region(Rect2i(picture_rect(Vector2(image.get_size()))))
	image.convert(Image.FORMAT_RGB8)
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(image.save_png_to_buffer(), _file_name() + ".png", "image/png")
		return {"ok": true, "text": "Picture sent to your downloads.", "path": ""}
	var dir := pictures_folder()
	DirAccess.make_dir_recursive_absolute(dir)
	if not DirAccess.dir_exists_absolute(dir):
		return {"ok": false, "text": Loc.f("Can't write to %s", dir), "path": ""}
	var stem := dir.path_join(_file_name())
	var path := stem + ".png"
	var n := 2
	while FileAccess.file_exists(path):
		path = "%s (%d).png" % [stem, n]
		n += 1
	if image.save_png(path) != OK:
		return {"ok": false, "text": Loc.f("Can't write to %s", dir), "path": ""}
	last_path = path
	return {"ok": true, "text": Loc.f("Saved in your Pictures, folder %s", FOLDER) if folder_override == "" else "Saved", "path": path}


func pictures_folder() -> String:
	if folder_override != "":
		return folder_override
	var pictures := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	return (pictures if pictures != "" else OS.get_user_data_dir()).path_join(FOLDER)


static func _file_name() -> String:
	var t := Time.get_datetime_dict_from_system()
	return Loc.f("Harbor Hook %04d-%02d-%02d %02d.%02d.%02d", [t["year"], t["month"], t["day"], t["hour"], t["minute"], t["second"]])


# ------------------------------------------------------------------- bar ----

func _full_rect(node_name: String) -> ColorRect:
	var r := ColorRect.new()
	r.name = node_name
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(r)
	return r


func _build_bar() -> void:
	_bar = VBoxContainer.new()
	_bar.name = "Controls"
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bar.offset_top = 10 # the frames keep their words at the bottom
	_bar.add_theme_constant_override("separation", 6)
	_root.add_child(_bar)
	var hint := Label.new()
	hint.name = "CameraHint"
	hint.text = "Drag to turn (Q E R F), right-drag to move (W A S D), wheel to zoom (+ -)"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", HudIcons.CREAM)
	hint.add_theme_color_override("font_outline_color", Color(0.05, 0.09, 0.12))
	hint.add_theme_constant_override("outline_size", 6)
	var panel := PanelContainer.new()
	_bar.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	_option(row, "time", "Hour (T)", "clock", next_time, 118)
	_option(row, "filter", "Filter (C)", "filter", next_filter, 96)
	_option(row, "vignette", "Vignette (V)", "vignette", toggle_vignette, 82)
	_option(row, "frame", "Frame (B)", "frame", next_frame, 106)
	_option(row, "logo", "Logo (L)", "harbor", toggle_logo, 74)
	row.add_child(VSeparator.new())
	_action(row, "PhotoHide", "Hide (Tab)", "eye", toggle_bar)
	_action(row, "PhotoClose", "Close (Esc)", "close", close)
	var save := _action(row, "PhotoSave", "Take Photo (Enter)", "camera", take, true)
	save.custom_minimum_size.x = 168
	_bar.add_child(hint)
	_note = PanelContainer.new()
	_note.name = "Note"
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_note.offset_top = 112
	_note.add_theme_stylebox_override("panel", _pill())
	_note_lbl = Label.new()
	_note_lbl.add_theme_color_override("font_color", HudIcons.CREAM)
	_note.add_child(_note_lbl)
	_root.add_child(_note)


## Only the postcard has a title. The field is see-through: it brings the caret,
## the selection and the keyboard, and the frame draws the words under it.
func _build_title() -> void:
	_title = LineEdit.new()
	_title.name = "PhotoTitle"
	_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # the player's own words
	_title.max_length = TITLE_MAX
	_title.focus_mode = Control.FOCUS_CLICK
	_title.context_menu_enabled = false
	_title.caret_blink = true
	_title.add_theme_font_override("font", HEADING_FONT)
	for box: String in ["normal", "focus", "read_only"]:
		_title.add_theme_stylebox_override(box, StyleBoxEmpty.new())
	for col: String in ["font_color", "font_selected_color"]:
		_title.add_theme_color_override(col, Color.TRANSPARENT)
	_title.add_theme_color_override("caret_color", HarborHUD.ACCENT_ORANGE)
	_title.add_theme_color_override("selection_color", Color(HarborHUD.ACCENT_ORANGE, 0.28))
	_title.add_theme_constant_override("minimum_character_width", 0)
	_title.text_changed.connect(_on_title_changed)
	_title.text_change_rejected.connect(_on_title_too_long)
	_title.focus_entered.connect(_on_title_focus.bind(true))
	_title.focus_exited.connect(_on_title_focus.bind(false))
	_root.add_child(_title)
	_tip = PanelContainer.new()
	_tip.name = "TitleTip"
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.add_theme_stylebox_override("panel", _pill())
	_tip_lbl = Label.new()
	_tip_lbl.add_theme_font_size_override("font_size", 14)
	_tip.add_child(_tip_lbl)
	_root.add_child(_tip)


static func _pill() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.11, 0.17, 0.20, 0.92)
	box.set_corner_radius_all(20)
	box.content_margin_left = 18
	box.content_margin_right = 18
	box.content_margin_top = 7
	box.content_margin_bottom = 7
	return box


## A caption with its key over a button that shows the choice and steps to the next.
func _option(row: HBoxContainer, id: String, caption: String, icon: String, on_press: Callable, width: float) -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)
	var cap := Label.new()
	cap.text = caption
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_theme_font_size_override("font_size", 12)
	cap.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	col.add_child(cap)
	var b := Button.new()
	b.name = "Photo" + id.capitalize()
	b.icon = HudIcons.get_icon(icon)
	b.custom_minimum_size = Vector2(width, 30)
	_dress(b, on_press)
	col.add_child(b)
	_values[id] = b


func _action(row: HBoxContainer, node_name: String, text: String, icon: String, on_press: Callable, primary: bool = false) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.icon = HudIcons.get_icon(icon, Color.WHITE if primary else Color(0, 0, 0, 0))
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size.y = 38
	if primary:
		HarborHUD.style_primary(b)
	_dress(b, on_press)
	row.add_child(b)
	return b


## The keys work by themselves, so no button keeps the focus.
static func _dress(b: Button, on_press: Callable) -> void:
	b.focus_mode = Control.FOCUS_NONE
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", 16)
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(on_press)


func _show_note(text: String) -> void:
	_note_lbl.text = text
	_note.visible = true
	_note_t = NOTE_TIME


func note_text() -> String:
	return _note_lbl.text if _note.visible else ""

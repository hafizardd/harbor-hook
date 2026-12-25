extends SceneTree
## Dev-only: lets a tester play the real game through mouse, keyboard and
## screenshots only. The game stands still between commands, so a slow tester
## still gets a fair fight. Driven by tools/qa_play.mjs; run it hidden with
## -EngineArgs "--fixed-fps 60" so a step is always 1/60 s of game time.
##
## Args: <session_dir> [w h]. Reads <session>/cmd_<n>.txt, one command a line,
## and answers with <session>/done_<n>.txt.

const IDLE_QUIT_MS := 1200000 # nobody sent a command for 20 minutes

var _dir := ""
var _lines: PackedStringArray = []
var _reply: PackedStringArray = []
var _turn := 1
var _wait := 0
var _shots := 0
var _busy := false
var _booted := false
var _mouse := Vector2.ZERO
var _buttons: int = 0
var _strip: Array[Image] = []
var _strip_left := 0
var _strip_gap := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_dir = args[0]
	if args.size() > 2:
		root.size = Vector2i(int(args[1]), int(args[2]))
	change_scene_to_file("res://scenes/main_menu.tscn")
	_wait = 90


func _process(_delta: float) -> bool:
	if _wait > 0:
		_wait -= 1
		return false
	if not _booted:
		_booted = true
		_write("ready.txt", "ready")
	if _strip_left > 0:
		_strip.append(root.get_texture().get_image())
		_strip_left -= 1
		_wait = _strip_gap
		if _strip_left == 0:
			_save_strip()
			_wait = 0
		return false
	if _lines.is_empty():
		if _busy:
			_write("done_%d.txt" % _turn, "\n".join(_reply))
			_busy = false
			_turn += 1
		if not _read_turn():
			root.get_node("App").call("quit", 0)
			_wait = 600
			return false
	if _lines.is_empty(): # an empty command file
		return false
	for photo in root.find_children("*", "PhotoMode", true, false):
		(photo as PhotoMode).folder_override = _dir # never the owner's Pictures folder
	var line := _lines[0].strip_edges()
	_lines.remove_at(0)
	if line != "":
		_run_line(line)
	return false


## Blocks the whole game until the next command file is there.
func _read_turn() -> bool:
	var path := _dir.path_join("cmd_%d.txt" % _turn)
	var since := Time.get_ticks_msec()
	while not FileAccess.file_exists(path):
		if Time.get_ticks_msec() - since > IDLE_QUIT_MS:
			return false
		OS.delay_msec(30)
	_lines = FileAccess.get_file_as_string(path).split("\n", false)
	_reply = []
	_busy = true
	return true


func _run_line(line: String) -> void:
	var p := line.split(" ", false)
	if p.is_empty():
		return
	match p[0]:
		"move":
			_move(_at(p, 1))
			_wait = 2
		"click", "rclick", "dblclick":
			var button := MOUSE_BUTTON_RIGHT if p[0] == "rclick" else MOUSE_BUTTON_LEFT
			_move(_at(p, 1))
			for i in (2 if p[0] == "dblclick" else 1):
				_lines.insert(0, "_button %d 0" % button)
				_lines.insert(0, "_button %d 1" % button)
			_wait = 2
		"_button":
			_button(int(p[1]) as MouseButton, p[2] == "1")
			_wait = 3
		"mousedown", "mouseup":
			_button(MOUSE_BUTTON_RIGHT if p.size() > 1 and p[1] == "right" else MOUSE_BUTTON_LEFT, p[0] == "mousedown")
			_wait = 1
		"wheel":
			_button(MOUSE_BUTTON_WHEEL_UP if p[1] == "up" else MOUSE_BUTTON_WHEEL_DOWN, true)
			_button(MOUSE_BUTTON_WHEEL_UP if p[1] == "up" else MOUSE_BUTTON_WHEEL_DOWN, false)
			_wait = 3
		"key":
			_lines.insert(0, "keyup " + p[1])
			_lines.insert(0, "keydown " + p[1])
		"keydown", "keyup":
			_key(p[1], p[0] == "keydown")
			_wait = 3
		"type":
			for c in line.substr(5):
				var ev := InputEventKey.new()
				ev.unicode = c.unicode_at(0)
				ev.keycode = OS.find_keycode_from_string(c.to_upper())
				ev.pressed = true
				Input.parse_input_event(ev)
			_wait = 3
		"wait":
			_wait = maxi(1, int(float(p[1]) * 60.0))
		"resize":
			root.size = Vector2i(int(p[1]), int(p[2]))
			_wait = 10
		"shot":
			_shots += 1
			var path := _dir.path_join("shot_%03d%s.png" % [_shots, "_" + p[1] if p.size() > 1 else ""])
			root.get_texture().get_image().save_png(path)
			_reply.append(path)
		"strip":
			_strip = []
			_strip_left = clampi(int(p[1]), 1, 12)
			_strip_gap = maxi(1, int(float(p[2]) * 60.0))
		"quit":
			root.get_node("App").call("quit", 0)
			_wait = 600
		_:
			_reply.append("unknown command: " + line)


func _at(p: PackedStringArray, i: int) -> Vector2:
	return Vector2(float(p[i]), float(p[i + 1])) if p.size() > i + 1 else _mouse


func _move(to: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = to
	ev.global_position = to
	ev.relative = to - _mouse
	ev.button_mask = _buttons
	_mouse = to
	Input.parse_input_event(ev)


func _button(button: MouseButton, down: bool) -> void:
	if button <= MOUSE_BUTTON_MIDDLE:
		var bit := 1 << (button - 1)
		_buttons = _buttons | bit if down else _buttons & ~bit
	var ev := InputEventMouseButton.new()
	ev.position = _mouse
	ev.global_position = _mouse
	ev.button_index = button
	ev.button_mask = _buttons
	ev.pressed = down
	Input.parse_input_event(ev)


func _key(key_name: String, down: bool) -> void:
	var code := OS.find_keycode_from_string(key_name)
	if code == KEY_NONE:
		_reply.append("unknown key: " + key_name)
		return
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.unicode = key_name.to_lower().unicode_at(0) if key_name.length() == 1 else 0
	ev.pressed = down
	Input.parse_input_event(ev)


func _save_strip() -> void:
	var cols := mini(3, _strip.size())
	var rows := ceili(float(_strip.size()) / cols)
	var cell := Vector2i(640, 640 * _strip[0].get_height() / _strip[0].get_width())
	var sheet := Image.create(cell.x * cols, cell.y * rows, false, Image.FORMAT_RGB8)
	for i in _strip.size():
		var img := _strip[i]
		img.convert(Image.FORMAT_RGB8)
		img.resize(cell.x, cell.y)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, cell), Vector2i(i % cols, i / cols) * cell)
	_strip = []
	_shots += 1
	var path := _dir.path_join("shot_%03d_strip.png" % _shots)
	sheet.save_png(path)
	_reply.append(path)


func _write(file: String, text: String) -> void:
	var tmp := _dir.path_join(file + ".tmp")
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	f.store_string(text + "\n")
	f.close()
	DirAccess.rename_absolute(tmp, _dir.path_join(file))

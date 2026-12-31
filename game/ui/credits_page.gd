class_name CreditsPage
extends PanelContainer
## The harbor noticeboard with everyone who made the game and what it is built with
## (#107), shared by the main menu and the ending. The font and engine licenses ask
## that their text comes with every copy, so a second page holds both in full.

signal back_pressed

const DATA_PATH := "res://data/credits.json"
const OFL_PATH := "res://ui/fonts/OFL.txt"
const BOARD := Vector2(1168, 640)
## Licenses on the second page: tab id -> section of the data file.
const LICENSES := {"ofl": "fonts", "engine": "engine"}
const PIN_RED := Color("#C8402A")
const SCROLL_STEP := 60

var _title: Label
var _version: Label
var _back: Button
var _cork: Control
var _licenses: VBoxContainer
var _license_scroll: ScrollContainer


static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


static func load_data() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	return parsed as Dictionary if parsed is Dictionary else {}


func _ready() -> void:
	name = "CreditsPage"
	visible = false
	custom_minimum_size = BOARD
	add_theme_stylebox_override("panel", HarborKit.surface_style("wood_frame", 12.0, 12.0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	add_child(col)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	col.add_child(header)
	_title = PaperKit.title("Credits", 28, HarborKit.PAPER_BG)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	_version = PaperKit.body(Loc.f("Version %s", version()), 12, HarborKit.PAPER_BG)
	_version.name = "CreditsVersion"
	header.add_child(_version)
	_back = Button.new()
	_back.name = "CreditsBackBtn"
	_back.text = "Back (Esc)"
	_back.pressed.connect(func() -> void:
		if not step_back():
			back_pressed.emit()
	)
	header.add_child(_back)
	var board := PanelContainer.new()
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board.add_theme_stylebox_override("panel", HarborKit.surface_style("cork", 16.0, 16.0))
	col.add_child(board)
	_cork = Control.new() # notes hang where they were pinned
	_cork.name = "CreditsNotes"
	board.add_child(_cork)
	_licenses = VBoxContainer.new()
	_licenses.name = "CreditsLicenses"
	_licenses.add_theme_constant_override("separation", 0)
	board.add_child(_licenses)


func open() -> void:
	_version.text = Loc.f("Version %s", version())
	_show_notes()
	visible = true
	_back.grab_focus()


func close() -> void:
	visible = false
	_clear(_licenses)
	_license_scroll = null


## From the licenses to the notes. False when the notes already show.
func step_back() -> bool:
	if not visible or not _licenses.visible:
		return false
	_show_notes()
	(_cork.find_child("LicensesBtn", true, false) as Button).grab_focus()
	return true


## The keyboard scrolls the long license text.
func _input(event: InputEvent) -> void:
	if _license_scroll == null or not is_visible_in_tree():
		return
	var step := 0
	if event.is_action_pressed("ui_down", true):
		step = SCROLL_STEP
	elif event.is_action_pressed("ui_up", true):
		step = -SCROLL_STEP
	elif event.is_action_pressed("ui_page_down", true):
		step = int(_license_scroll.size.y)
	elif event.is_action_pressed("ui_page_up", true):
		step = -int(_license_scroll.size.y)
	if step != 0:
		_license_scroll.scroll_vertical += step
		get_viewport().set_input_as_handled()


# --- The notes ---

func _show_notes() -> void:
	_clear(_licenses)
	_license_scroll = null
	_licenses.visible = false
	_title.text = "Credits"
	_clear(_cork)
	_cork.visible = true
	var data := load_data()
	var people := data["people"] as Array
	_person(Rect2(8, 12, 316, 256), -1.2, people[0] as Dictionary)
	_person(Rect2(344, 12, 316, 256), 1.0, people[1] as Dictionary)
	_music(Rect2(680, 12, 424, 256), -0.6, data["music"] as Dictionary)

	var kenney := _maker(Rect2(8, 292, 424, 192), 0.6, data["models"] as Dictionary)
	_picture(kenney, "res://assets/boats/skiff.png", Rect2(252, 40, 144, 96))
	var quaternius := _maker(Rect2(452, 292, 212, 192), -1.0, data["fish"] as Dictionary)
	_picture(quaternius, "res://assets/fish/cod.png", Rect2(24, 30, 132, 132))
	_fonts(Rect2(684, 292, 204, 192), 0.8, data["fonts"] as Dictionary)
	_maker(Rect2(908, 292, 196, 112), -0.8, data["engine"] as Dictionary)

	var read := Button.new()
	read.name = "LicensesBtn"
	read.text = "Read the licenses"
	read.position = Vector2(908, 428)
	read.size = Vector2(196, 40)
	read.pressed.connect(func() -> void: show_license("ofl"))
	_cork.add_child(read)
	var thanks := PaperKit.hand("Thank you for playing!", 24, HarborKit.INK_DARK)
	thanks.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	thanks.position = Vector2(0, 494)
	thanks.size = Vector2(1112, 32)
	_cork.add_child(thanks)


## A pinned sheet. The paper hangs a little crooked, its text stays straight and
## sharp, as on every other note in the game. Returns the column for the text.
func _note(area: Rect2, tilt_deg: float) -> VBoxContainer:
	var note := Control.new()
	note.position = area.position
	note.size = area.size
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cork.add_child(note)
	var sheet := HarborKit.make_pinned_paper(PIN_RED)
	var paper := sheet["root"] as Control
	paper.size = area.size
	paper.pivot_offset = Vector2(area.size.x * 0.5, 0.0)
	paper.rotation_degrees = tilt_deg
	note.add_child(paper)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_PASS
	col.position = Vector2(16, 20)
	col.size = area.size - Vector2(32, 36)
	note.add_child(col)
	return col


func _person(area: Rect2, tilt_deg: float, who: Dictionary) -> void:
	var col := _note(area, tilt_deg)
	var boat := BoatPicture.new()
	boat.boat = load("res://assets/boats/%s.png" % str(who["boat"])) as Texture2D
	boat.sky = Color(str(who["sky"]))
	boat.custom_minimum_size.y = 136.0
	boat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(boat)
	var who_lbl := _own_name(PaperKit.title(str(who["credit"]), 28))
	who_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(who_lbl)
	var role := HarborKit.make_fitted_label(str(who["role"]), HarborKit.font_hand(), 20, HarborKit.INK_DARK, col.size.x)
	role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(role)


func _music(area: Rect2, tilt_deg: float, music: Dictionary) -> void:
	var col := _note(area, tilt_deg)
	col.add_child(PaperKit.title(str(music["title"]), 20))
	col.add_child(_own_name(PaperKit.hand(str(music["credit"]), 24, HarborKit.INK_DARK)))
	col.add_child(PaperKit.body(str(music["note"]), 14, HarborKit.INK_DARK, true))
	_picture(col, "res://assets/crew/visitor_fiddler.png", Rect2(300, 124, 92, 92))
	var track := playing_track(music["tracks"] as Dictionary)
	if track == "":
		return
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	push.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(push)
	col.add_child(PaperKit.body("Now playing", 12, HarborKit.INK_MUTED_DARK))
	col.add_child(_own_name(PaperKit.hand(track, 20, HarborKit.INK_DARK)))


## The title of the music that can be heard right now, or "".
func playing_track(tracks: Dictionary) -> String:
	var music := get_node_or_null("/root/Music")
	if music == null:
		return ""
	var state := str(music.get("current_state"))
	var bus := AudioServer.get_bus_index("Music")
	if AudioServer.is_bus_mute(0) or (bus >= 0 and AudioServer.is_bus_mute(bus)) or not bool(music.call("is_state_loaded", state)):
		return ""
	return str(tracks.get(state, ""))


## Somebody else's work: what it is, who made it, where to find it.
func _maker(area: Rect2, tilt_deg: float, maker: Dictionary) -> VBoxContainer:
	var col := _note(area, tilt_deg)
	col.add_child(HarborKit.make_fitted_label(str(maker["title"]), HarborKit.font_alfa(), 20, HarborKit.INK_DARK, col.size.x))
	col.add_child(_own_name(PaperKit.bold(str(maker["credit"]), 16)))
	col.add_child(_own_name(PaperKit.body(str(maker["site"]), 12, HarborKit.INK_MUTED_DARK)))
	if maker.has("note"):
		var what := PaperKit.body(str(maker["note"]), 14, HarborKit.INK_DARK, true)
		what.custom_minimum_size.x = 228.0
		what.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		col.add_child(what)
	if maker.has("text"):
		var terms := PaperKit.body(str(maker["text"]), 12, HarborKit.INK_MUTED_DARK)
		terms.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
		col.add_child(terms)
	return col


## Every font written in its own letters.
func _fonts(area: Rect2, tilt_deg: float, fonts: Dictionary) -> void:
	var col := _note(area, tilt_deg)
	col.add_theme_constant_override("separation", 0)
	col.add_child(PaperKit.title(str(fonts["title"]), 20))
	var looks: Array[Font] = [HarborKit.font_alfa(), HarborKit.font_hand(), HarborKit.font_heading()]
	var rows := fonts["rows"] as Array
	for i in rows.size():
		var row := rows[i] as Dictionary
		col.add_child(_own_name(HarborKit.make_label(str(row["credit"]), looks[i], 16, HarborKit.INK_DARK)))
		col.add_child(_own_name(PaperKit.body(str(row["by"]), 12, HarborKit.INK_MUTED_DARK)))


## A picture on a note, placed from the top left of its text.
func _picture(col: Control, path: String, area: Rect2) -> void:
	var pic := HarborKit.make_picture(HarborKit.picture(path), Vector2.ZERO)
	pic.position = col.position + area.position
	pic.size = area.size
	col.get_parent().add_child(pic)


# --- The licenses ---

func show_license(which: String) -> void:
	_cork.visible = false
	_title.text = "Licenses"
	_clear(_licenses)
	_licenses.visible = true
	var data := load_data()
	var tabs: Array = []
	for id: String in LICENSES:
		tabs.append([id, str((data[LICENSES[id]] as Dictionary)["title"])])
	_licenses.add_child(HarborKit.make_tab_strip(tabs, which, show_license, &"License"))
	var sheet := PanelContainer.new()
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 16.0, 12.0))
	_licenses.add_child(sheet)
	_license_scroll = ScrollContainer.new()
	_license_scroll.name = "CreditsScroll"
	_license_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sheet.add_child(_license_scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	_license_scroll.add_child(col)
	for row: Dictionary in (data[LICENSES[which]] as Dictionary)["rows"] as Array:
		col.add_child(_own_name(PaperKit.bold(str(row["credit"]), 14)))
		col.add_child(_own_name(PaperKit.body(str(row["legal"]), 12, HarborKit.INK_DARK, true)))
	col.add_child(PaperKit.rule())
	var text := _own_name(PaperKit.body(license_text(which), 12, HarborKit.INK_DARK, true))
	text.name = "LicenseText"
	col.add_child(text)
	(_licenses.find_child("License_" + which, true, false) as Button).grab_focus()


static func license_text(which: String) -> String:
	if which == "ofl":
		var text := FileAccess.get_file_as_string(OFL_PATH)
		return text.substr(maxi(0, text.find("This Font Software")))
	var parts: Array[String] = [Engine.get_license_text()]
	var used: Dictionary = {}
	for part: Dictionary in Engine.get_copyright_info():
		for piece: Dictionary in part["parts"] as Array:
			parts.append("%s\n%s\n%s" % [part["name"], "\n".join(PackedStringArray(piece["copyright"] as Array)), piece["license"]])
			for id in str(piece["license"]).replace(" and ", "|").replace(" or ", "|").split("|"):
				used[id.strip_edges()] = true
	var texts := Engine.get_license_info()
	for id: String in texts:
		if used.has(id):
			parts.append("%s\n%s" % [id, texts[id]])
	return "\n\n".join(parts)


## Names and legal lines are the same in every language.
func _own_name(lbl: Label) -> Label:
	lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lbl.add_to_group("own_name")
	return lbl


func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


## A boat on calm water, the photo on a person's note.
class BoatPicture extends Control:
	const WATER := Color("#3D8A93")
	const WAVE := Color("#6FB0B3")
	var boat: Texture2D
	var sky: Color

	func _draw() -> void:
		var line := size.y * 0.76
		draw_rect(Rect2(0, 0, size.x, line), sky)
		draw_rect(Rect2(0, line, size.x, size.y - line), WATER)
		var wide := (size.y - 8.0) * boat.get_width() / float(boat.get_height())
		draw_texture_rect(boat, Rect2((size.x - wide) * 0.5, 4, wide, size.y - 8.0), false)
		draw_rect(Rect2(0, size.y - 14.0, size.x, 14), WATER) # the hull sits in the sea
		for i in 5:
			var x := size.x * (0.1 + 0.19 * i)
			draw_line(Vector2(x, size.y - 12.0 + (i % 2) * 5.0), Vector2(x + 26.0, size.y - 12.0 + (i % 2) * 5.0), WAVE, 2.0)

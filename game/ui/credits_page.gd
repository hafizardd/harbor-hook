class_name CreditsPage
extends VBoxContainer
## Who made the game and what it is built with (#107), shared by the main menu and
## the ending. The font and engine licenses ask that their text comes with every
## copy, so both fold out here.

signal back_pressed

const DATA_PATH := "res://data/credits.json"
const OFL_PATH := "res://ui/fonts/OFL.txt"
const BODY_FONT := preload("res://ui/fonts/Nunito-800.ttf")
## Screen height kept free around the list: page header and margins.
const CHROME := 160.0

var _scroll: ScrollContainer
var _box: VBoxContainer
var _back: Button


static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


static func load_sections() -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	return (parsed as Dictionary).get("sections", []) as Array if parsed is Dictionary else []


func _ready() -> void:
	name = "CreditsPage"
	visible = false
	add_theme_constant_override("separation", 12)
	var header := HBoxContainer.new()
	add_child(header)
	var title := _label(header, "Credits", 24, HarborKit.INK_DARK, HarborKit.title_font(24))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_back = Button.new()
	_back.name = "CreditsBackBtn"
	_back.text = "Back (Esc)"
	_back.pressed.connect(func() -> void: back_pressed.emit())
	header.add_child(_back)
	_scroll = ScrollContainer.new()
	_scroll.name = "CreditsScroll"
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	var pad := MarginContainer.new() # keeps the rows clear of the scrollbar
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 4)
	pad.add_theme_constant_override("margin_right", 16)
	_scroll.add_child(pad)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 4)
	pad.add_child(_box)
	get_viewport().size_changed.connect(_fit)


func open() -> void:
	_fill()
	visible = true
	_scroll.scroll_vertical = 0
	_fit()
	_back.grab_focus()


func close() -> void:
	visible = false


func _fill() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_label(_box, Loc.f("Version %s", version()), 12, HarborHUD.INK_MUTED).name = "CreditsVersion"
	for section: Dictionary in load_sections():
		_gap()
		_label(_box, str(section["title"]), 16, HarborHUD.ACCENT_ORANGE, HarborKit.title_font(16))
		for row: Dictionary in section["rows"] as Array:
			if row.has("title"):
				_label(_box, str(row["title"]), 12, HarborHUD.INK_MUTED)
			_own_name(_label(_box, str(row["credit"]), 14, HarborKit.INK_DARK, BODY_FONT))
			if row.has("note"):
				_label(_box, str(row["note"]), 12, HarborKit.INK_DARK)
			if row.has("legal"):
				_own_name(_label(_box, str(row["legal"]), 12, HarborHUD.INK_MUTED))
		if section.has("license"):
			_license(str(section["license"]))
	_gap()
	_label(_box, "Thank you for playing!", 14, HarborKit.INK_DARK, BODY_FONT)


## A button that folds a license out. The text is long, so it is made on demand.
func _license(which: String) -> void:
	var head := Button.new()
	head.name = "License_%s" % which
	head.text = "Read the license"
	head.toggle_mode = true
	head.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_box.add_child(head)
	var body := _own_name(_label(_box, "", 12, HarborHUD.INK_MUTED))
	body.visible = false
	head.toggled.connect(func(on: bool) -> void:
		if on and body.text == "":
			body.text = license_text(which)
		body.visible = on
		_fit.call_deferred()
	)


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


func _gap() -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = 8.0
	_box.add_child(gap)


func _label(parent: Node, text: String, font_size: int, color: Color, font: Font = null) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	if font != null:
		lbl.add_theme_font_override("font", font)
	parent.add_child(lbl)
	return lbl


func _fit() -> void:
	if not visible:
		return
	var content := (_scroll.get_child(0) as Control).get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = minf(content, get_viewport_rect().size.y - CHROME)

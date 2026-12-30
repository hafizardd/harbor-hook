class_name HarborMenu
extends VBoxContainer
## The pause menu (Esc): who, when and how rich, then Resume, Save / Load,
## Settings, Help and the way back to the title. Lives inside HudModal, which
## shows the settings and help pages in its place.

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")

var hud: HarborHUD
var modal: HudModal

var _page: String = "" # "" = the menu itself, "saves" or "leave"
var _came_from: String = ""
var _picker: SaveSlotPicker


func setup(p_modal: HudModal, p_hud: HarborHUD) -> void:
	modal = p_modal
	hud = p_hud
	name = "HarborMenu"
	visible = false
	add_theme_constant_override("separation", 12)


func open() -> void:
	visible = true
	show_home("MenuKeepPlaying")


func close() -> void:
	visible = false
	_clear()


## Esc: takes back a question, then the page. False on the menu itself.
func go_back() -> bool:
	if _picker != null and _picker.cancel_ask():
		return true
	if _page == "":
		return false
	show_home(_came_from)
	return true


func show_home(focus: String) -> void:
	_clear()
	_page = ""
	_add_header()
	var resume := _button(self, "MenuKeepPlaying", "Resume (Esc)", "play", hud.close_harbor_menu, true)
	resume.custom_minimum_size.y = 44
	resume.add_theme_font_size_override("font_size", 16)
	_button(self, "MenuSaves", "Save / Load", "save", show_saves)
	_button(self, "MenuPhoto", "Photo Mode (K)", "camera", _open_photo_mode)
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 8)
	add_child(pair)
	for b: Button in [_button(pair, "MenuSettings", "Settings", "gear", modal.open_settings), _button(pair, "MenuHelp", "Help", "help", modal.open_help)]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if hud.guide != null and hud.guide.is_locked():
		var skip_btn := _button(self, "MenuSkipTutorial", "Skip Tutorial", "close", ask_skip_tutorial)
		quiet(skip_btn)
	add_child(HSeparator.new())
	var leave := _button(self, "MenuReturnToTitle", "Return to Title", "leave", ask_leave)
	quiet(leave)
	_refit(focus)


func show_saves() -> void:
	_start_page("saves", "Save / Load", "MenuSaves")
	_picker = SaveSlotPicker.new(SaveSlotPicker.Mode.MANAGE)
	_picker.current_slot = hud.sim.current_slot
	_picker.loses_progress = hud.has_unsaved_progress
	_picker.write_confirmed.connect(func(slot: String) -> void:
		if hud.save_to_slot(slot):
			_picker.mark_saved(slot)
	)
	_picker.load_confirmed.connect(func(slot: String, _path: String) -> void: hud.load_from_slot(slot))
	add_child(_picker)
	var settings := get_node_or_null("/root/Settings")
	var mins: int = int(settings.call("get_autosave_minutes")) if settings != null else 5
	if mins <= 0:
		_note("Autosave is off (change it in Settings).")
	else:
		_note(Loc.f("The autosave writes itself every %d min and when a chapter starts.", mins))
	_refit("")
	_picker.focus_first.call_deferred()


## The mirror (#303): the same rows as on a new harbor, with a portrait that follows them.
func show_look() -> void:
	var sim := hud.sim
	_start_page("look", "Change look", "MenuLook")
	var face := portrait(sim.company.owner_portrait(), 112.0)
	face.name = "LookPortrait"
	add_child(face)
	var creator := LookCreator.new()
	creator.name = "LookCreator"
	creator.setup(sim.player_look)
	add_child(creator)
	var shown := func(id: String) -> void: (face.get_child(0) as TextureRect).texture = CharacterLook.portrait(id)
	creator.changed.connect(shown)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	var dice := _button(row, "LookSurprise", "Surprise me", "", creator.surprise)
	var wear := _button(row, "LookWear", "Wear this", "check", func() -> void:
		sim.player_look = creator.look_id
		hud.owner_look_changed.emit()
		go_back()
	, true)
	for b: Button in [dice, wear]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not sim.player_look.begins_with(CharacterLook.OWNER_PREFIX):
		shown.call(creator.look_id)
	_refit("LookWear")


## Straight back to the title when everything is saved; otherwise asks.
func ask_leave() -> void:
	if not hud.has_unsaved_progress():
		_leave()
		return
	_start_page("leave", "Save before you go?", "MenuReturnToTitle")
	_note("Something changed since your last save. Pick a slot, or leave it behind.")
	_picker = SaveSlotPicker.new(SaveSlotPicker.Mode.CHOOSE)
	_picker.current_slot = hud.sim.current_slot
	_picker.selected = hud.sim.current_slot
	add_child(_picker)
	var save := _button(self, "MenuSaveAndLeave", "Save and Leave", "save", func() -> void: _picker.request_write(_picker.selected), true)
	save.custom_minimum_size.y = 40
	var drop := _button(self, "MenuLeave", "Leave Without Saving", "leave", _leave)
	quiet(drop)
	_picker.asking_changed.connect(func(asking: bool) -> void:
		save.disabled = asking
		drop.disabled = asking
	)
	_picker.write_confirmed.connect(func(slot: String) -> void:
		if hud.save_to_slot(slot):
			_leave()
	)
	_refit("MenuSaveAndLeave")


func _open_photo_mode() -> void:
	hud.close_harbor_menu()
	hud.photo_requested.emit()


## Confirmation page before skipping Gunnar's mandatory first-day tour (#243).
func ask_skip_tutorial() -> void:
	_start_page("skip_tutorial", "Skip Gunnar's first day?", "MenuSkipTutorial")
	_note("Everything in the harbor will open at once. You can replay the tour anytime from Help.")
	var confirm := _button(self, "MenuConfirmSkipTutorial", "Skip Tutorial", "check", func() -> void:
		if hud.guide != null:
			hud.guide.skip()
		hud.close_harbor_menu()
	, true)
	confirm.custom_minimum_size.y = 40
	_refit("MenuConfirmSkipTutorial")


func _leave() -> void:
	modal.visible = false
	hud.set_speed(0)
	hud.main_menu_requested.emit()


# --- Pieces ---

func _clear() -> void:
	_picker = null
	for c in get_children():
		remove_child(c)
		c.queue_free()


func _start_page(id: String, title: String, from: String) -> void:
	_clear()
	_page = id
	_came_from = from
	var row := HBoxContainer.new()
	add_child(row)
	var lbl := _label(row, title, 20, HarborKit.INK_DARK, true)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back := Button.new()
	back.name = "MenuBack"
	back.text = "Back (Esc)"
	back.pressed.connect(go_back)
	row.add_child(back)


func _refit(focus: String) -> void:
	modal.custom_minimum_size.x = 360.0 if _page == "" else 500.0
	modal.refit()
	var btn := find_child(focus, true, false) as Button if focus != "" else null
	if btn != null:
		btn.grab_focus()


## Skipper, date, cash and the slot this harbor is saved in.
func _add_header() -> void:
	var sim := hud.sim
	var row := HBoxContainer.new()
	row.name = "MenuHeader"
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	row.add_child(portrait(sim.company.owner_portrait(), 56.0))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_theme_constant_override("separation", -1)
	row.add_child(col)
	var who := _label(col, sim.player_name, 20, HudIcons.INK, true)
	who.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	who.clip_text = true
	who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_label(col, Loc.f("%s is paused", sim.view_harbor().name), 12, HarborHUD.INK_MUTED)
	var mirror := Button.new()
	mirror.name = "MenuLook"
	mirror.text = "Change look"
	mirror.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mirror.add_theme_font_size_override("font_size", 12)
	mirror.pressed.connect(show_look)
	row.add_child(mirror)

	var unsaved := hud.has_unsaved_progress()
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 6)
	add_child(tiles)
	_fact(tiles, "calendar", Loc.f("%s %d", [sim.get_season().capitalize(), sim.day_of_season]), Loc.f("Year %d", sim.year))
	_fact(tiles, "coin", Money.short(sim.money), "Cash")
	_fact(tiles, "save", SaveGame.slot_label(sim.current_slot), "Not saved yet" if unsaved else "Saved", HarborHUD.ACCENT_ORANGE if unsaved else HarborHUD.GOOD_GREEN).name = "MenuSlotBadge"


func _fact(parent: Control, icon: String, value: String, caption: String, caption_color: Color = HarborHUD.INK_MUTED) -> PanelContainer:
	var tile := fact_tile(icon, value, caption, caption_color)
	parent.add_child(tile)
	return tile


## One of a row of equal tiles: icon, value, caption. The quest card uses it too.
static func fact_tile(icon: String, value: String, caption: String, caption_color: Color = HarborHUD.INK_MUTED, icon_px: int = 18) -> PanelContainer:
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.955, 0.928, 0.875)
	sb.border_color = Color(0.84, 0.77, 0.65, 0.6)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 6.0
	tile.add_theme_stylebox_override("panel", sb)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 0)
	tile.add_child(col)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon)
	ic.custom_minimum_size = Vector2(icon_px, icon_px)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	col.add_child(ic)
	for spec: Array in [[value, 16, HudIcons.INK, true], [caption, 12, caption_color, false]]:
		var lbl := _label(col, spec[0], spec[1], spec[2], spec[3])
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return tile


## A round portrait.
static func portrait(tex: Texture2D, px: float) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(px, px)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color(0.90, 0.85, 0.74)
	ring.set_corner_radius_all(int(px * 0.5))
	frame.add_theme_stylebox_override("panel", ring)
	var face := TextureRect.new()
	face.texture = tex
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.add_child(face)
	return frame


## Text only until hovered or focused, for the choice that should not call out.
static func quiet(btn: Button) -> void:
	var base := btn.get_theme_stylebox("normal", "Button")
	var empty := StyleBoxEmpty.new()
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		empty.set_content_margin(side, base.get_margin(side))
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("disabled", empty)
	btn.add_theme_color_override("font_color", HarborHUD.INK_MUTED)


func _button(parent: Control, node_name: String, text: String, icon: String, on_pressed: Callable, primary: bool = false) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	if icon != "":
		b.icon = HudIcons.get_icon(icon, Color.WHITE if primary else Color(0, 0, 0, 0))
	b.custom_minimum_size.y = 36
	b.add_theme_constant_override("icon_max_width", 16)
	b.add_theme_constant_override("h_separation", 8)
	b.pressed.connect(on_pressed)
	parent.add_child(b)
	if primary:
		HarborHUD.style_primary(b)
	return b


func _note(text: String) -> void:
	var lbl := _label(self, text, 12, HarborHUD.INK_MUTED)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


static func _label(parent: Control, text: String, font_size: int, color: Color, heavy: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	if heavy:
		lbl.add_theme_font_override("font", HarborKit.title_font(font_size))
	parent.add_child(lbl)
	return lbl

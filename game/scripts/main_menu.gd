class_name MainMenu
extends Control
## Main Menu (M20 #163): left-aligned title and navigation column over the live
## orbiting harbor diorama, with a soft left scrim so text stays readable at any
## time of day. Sub-views (Skipper Setup + Slot Picker, Load Picker, Settings,
## Help) replace the nav column on the left so the right side stays clear for
## the live harbor and skipper preview on the pier.

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const CREAM := Color(0.992, 0.969, 0.922)
const CREAM_SOFT := Color(0.955, 0.925, 0.865, 0.90)
const TEXT_SHADOW := Color(0.03, 0.08, 0.12, 0.68)

const LOOKS: Array[Dictionary] = [
	{
		"id": "oilskin",
		"label": "Rain Jacket",
		"short": "Rain Jacket",
		"model": "character-worker",
		"portrait": "res://assets/crew/character-worker.png",
	},
	{
		"id": "knit",
		"label": "Harbor Knit",
		"short": "Harbor Knit",
		"model": "character-female-c",
		"portrait": "res://assets/crew/character-female-c.png",
	},
	{
		"id": "captain",
		"label": "Captain Coat",
		"short": "Captain Coat",
		"model": "character-male-c",
		"portrait": "res://assets/crew/character-male-c.png",
	},
]

const SKIPPER_PREVIEW_POS := Vector3(4.2, HarborSet.FINGER_Y, 6.6)
const HOME_PIVOT_POS := Vector3(-1.4, 0.9, 0.4)
const SETUP_PIVOT_POS := Vector3(4.2, HarborSet.FINGER_Y + 0.72, 6.6)
const HOME_CAM_POS := Vector3(0.0, 12.6, 26.2)
const HOME_LOOK_LOCAL := Vector3(-1.4, 0.4, 0.0)
const SETUP_CAM_POS := Vector3(-1.10, 0.72, 5.6)
const SETUP_LOOK_LOCAL := Vector3(-1.10, -0.05, 0.0)

var selected_look: String = "oilskin"
var current_view: String = "home" # "home", "new", "load", "settings", "help"

var _audio: HarborAudio
var _backdrop_pivot: Node3D
var _backdrop_cam: Camera3D
var _backdrop_tod: TimeOfDay
var _backdrop_t: float = 0.0
var _preview_root: Node3D
var _preview_model: Node3D
var _cam_blend: float = 0.0 # 0 = orbiting harbor hero, 1 = close pier skipper preview
var _last_view_btn: Button
var _language_btn: Button
var _offered_name: String = ""

var _new_view: VBoxContainer
var _load_view: VBoxContainer
var _new_picker: SaveSlotPicker
var _load_picker: SaveSlotPicker
var _settings_page: SettingsPage
var _help_page: HelpPage

@onready var _left_col: VBoxContainer = $SafeMargin/MenuLayout/LeftColumn
@onready var _title_block: VBoxContainer = $SafeMargin/MenuLayout/LeftColumn/TitleBlock
@onready var _eyebrow: HBoxContainer = $SafeMargin/MenuLayout/LeftColumn/TitleBlock/Eyebrow
@onready var _title_lbl: Label = $SafeMargin/MenuLayout/LeftColumn/TitleBlock/Title
@onready var _subtitle_lbl: Label = $SafeMargin/MenuLayout/LeftColumn/TitleBlock/Subtitle
@onready var _nav_col: VBoxContainer = $SafeMargin/MenuLayout/LeftColumn/NavColumn
@onready var _sub_card: PanelContainer = $SafeMargin/MenuLayout/LeftColumn/SubViewCard
@onready var _sub_body: VBoxContainer = $SafeMargin/MenuLayout/LeftColumn/SubViewCard/SubViewBody
@onready var _continue_hint: Label = $SafeMargin/MenuLayout/LeftColumn/NavColumn/ContinueHint
@onready var _top_spacer: Control = $SafeMargin/MenuLayout/LeftColumn/TopSpacer
@onready var _bottom_spacer: Control = $SafeMargin/MenuLayout/LeftColumn/BottomSpacer
@onready var _footer_row: HBoxContainer = $SafeMargin/MenuLayout/LeftColumn/FooterRow

@onready var continue_btn: Button = $SafeMargin/MenuLayout/LeftColumn/NavColumn/ContinueBtn
@onready var new_btn: Button = $SafeMargin/MenuLayout/LeftColumn/NavColumn/NewBtn
@onready var settings_btn: Button = $SafeMargin/MenuLayout/LeftColumn/NavColumn/SettingsBtn
@onready var help_btn: Button = $SafeMargin/MenuLayout/LeftColumn/NavColumn/HelpBtn
@onready var quit_btn: Button = $SafeMargin/MenuLayout/LeftColumn/NavColumn/QuitBtn
@onready var mute_btn: Button = $SafeMargin/MenuLayout/LeftColumn/FooterRow/MuteBtn

var name_input: LineEdit
var oilskin_btn: Button
var knit_btn: Button
var captain_btn: Button
var start_btn: Button


func _ready() -> void:
	_audio = HarborAudio.new()
	add_child(_audio)
	_build_backdrop()
	_build_left_scrim()
	_style_chrome()
	_build_sub_views()

	continue_btn.pressed.connect(func() -> void: show_view("load"))
	new_btn.pressed.connect(func() -> void: show_view("new"))
	settings_btn.pressed.connect(func() -> void: show_view("settings"))
	help_btn.pressed.connect(func() -> void: show_view("help"))
	quit_btn.visible = not OS.has_feature("web") # browsers close the tab instead
	quit_btn.pressed.connect(func() -> void: _quit_game())
	mute_btn.pressed.connect(_on_toggle_mute)
	_language_btn = Button.new()
	_language_btn.name = "LanguageBtn"
	_language_btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_language_btn.custom_minimum_size = mute_btn.custom_minimum_size
	_style_quiet_button(_language_btn, "")
	_language_btn.add_theme_font_size_override("font_size", 12)
	_language_btn.pressed.connect(func() -> void: get_node("/root/Settings").call("next_language"))
	_footer_row.add_child(_language_btn)
	_refresh_language()

	_refresh_continue_state()
	_refresh_mute_label()
	select_look("oilskin")
	show_view("home", false)
	_play_intro()

	var music := get_node_or_null("/root/Music")
	if music != null and music.has_method("set_state"):
		music.call("set_state", "menu")

	var bench := FishingBench.requested()
	if bench != "":
		# Performance benchmark (#18): skip the menu, no saves.
		var router := get_node_or_null("/root/SceneRouter")
		if router != null:
			router.call("go_to", "diorama", {"load_save": false, "bench": bench})


func _process(delta: float) -> void:
	_backdrop_t += delta
	var target_blend := 1.0 if current_view == "new" else 0.0
	if HudMotion.is_reduced(self):
		_cam_blend = target_blend
	else:
		_cam_blend = lerpf(_cam_blend, target_blend, clampf(delta * 3.8, 0.0, 1.0))
	if _backdrop_pivot != null:
		var orbit_yaw := deg_to_rad(22.0) + sin(_backdrop_t * 0.09) * deg_to_rad(14.0)
		var setup_yaw := deg_to_rad(14.0) + sin(_backdrop_t * 0.35) * 0.05
		_backdrop_pivot.rotation.y = lerp_angle(orbit_yaw, setup_yaw, _cam_blend)
		_backdrop_pivot.position = HOME_PIVOT_POS.lerp(SETUP_PIVOT_POS, _cam_blend)
	if _backdrop_cam != null:
		var pos := HOME_CAM_POS.lerp(SETUP_CAM_POS, _cam_blend)
		var local_look := HOME_LOOK_LOCAL.lerp(SETUP_LOOK_LOCAL, _cam_blend)
		_backdrop_cam.transform = Transform3D(Basis.IDENTITY, pos).looking_at(local_look, Vector3.UP)
	if _preview_root != null:
		var target_rot := lerpf(0.55, 0.18, _cam_blend)
		_preview_root.rotation.y = lerpf(_preview_root.rotation.y, target_rot, clampf(delta * 4.5, 0.0, 1.0))


func _input(event: InputEvent) -> void:
	if current_view == "home" or not event.is_action_pressed("ui_cancel"):
		return
	# Inside Skipper Setup or Load, Esc cancels an open overwrite question first,
	# even when the skipper name LineEdit has focus.
	if current_view == "new" and _new_picker != null and _new_picker.cancel_ask():
		get_viewport().set_input_as_handled()
		return
	if current_view == "load" and _load_picker != null and _load_picker.cancel_ask():
		get_viewport().set_input_as_handled()
		return
	show_view("home")
	get_viewport().set_input_as_handled()


## Switches the left column between the main nav and one sub-view.
func show_view(view_name: String, play_sfx: bool = true) -> void:
	if view_name == "load" and not SaveGame.has_any_save():
		_refresh_continue_state()
		return
	if play_sfx and _audio != null and view_name != current_view:
		_audio.play_sfx("click")
	var leaving := current_view
	current_view = view_name
	var is_home := view_name == "home"
	_nav_col.visible = is_home
	_title_block.visible = is_home
	_footer_row.visible = is_home
	_sub_card.visible = not is_home
	var tall_sub := view_name in ["settings", "help"]
	_top_spacer.size_flags_stretch_ratio = 0.9 if is_home else (0.35 if tall_sub else 0.5)
	_bottom_spacer.size_flags_stretch_ratio = 1.2 if is_home else (0.35 if tall_sub else 0.5)
	# Keep Settings/Help comfortable in width and let setup/load fit cleanly on the left.
	_sub_card.custom_minimum_size.x = 468.0 if view_name in ["new", "load"] else 432.0
	_left_col.custom_minimum_size.x = 0.0 if is_home else _sub_card.custom_minimum_size.x

	_new_view.visible = view_name == "new"
	_load_view.visible = view_name == "load"
	if view_name == "settings":
		_settings_page.open()
	else:
		_settings_page.close()
	if view_name == "help":
		_help_page.open()
	else:
		_help_page.close()

	match view_name:
		"home":
			_refresh_continue_state()
			_refresh_mute_label()
			var focus_btn := _last_view_btn
			if focus_btn == null or not focus_btn.is_visible_in_tree() or focus_btn.disabled:
				focus_btn = continue_btn if not continue_btn.disabled else new_btn
			if focus_btn != null and is_inside_tree():
				focus_btn.grab_focus()
		"new":
			_last_view_btn = new_btn
			_new_picker.reload()
			var free_slot := SaveGame.first_free_slot()
			_new_picker.select(free_slot)
			if start_btn != null:
				start_btn.disabled = false
				start_btn.icon = HudIcons.get_icon("boat", Color.WHITE)
			if is_inside_tree():
				name_input.grab_focus()
		"load":
			_last_view_btn = continue_btn
			_load_picker.reload()
			if is_inside_tree():
				_load_picker.focus_first.call_deferred()
		"settings":
			_last_view_btn = settings_btn
		"help":
			_last_view_btn = help_btn

	if not is_home and leaving != view_name:
		_sub_card.reset_size()
		_sub_card.reset_size.call_deferred()
		if not HudMotion.is_reduced(self):
			HudMotion.pop_in(_sub_card, 0.0)


func select_look(look_id: String) -> void:
	var found := false
	for spec in LOOKS:
		if str(spec["id"]) == look_id:
			found = true
			break
	if not found:
		return
	selected_look = look_id
	_refresh_preview()
	if oilskin_btn != null:
		oilskin_btn.button_pressed = (look_id == "oilskin")
	if knit_btn != null:
		knit_btn.button_pressed = (look_id == "knit")
	if captain_btn != null:
		captain_btn.button_pressed = (look_id == "captain")
	if _audio != null and is_inside_tree() and current_view == "new":
		_audio.play_sfx("click")


## Sets the backdrop time of day (0..1) so readability can be tested at any hour.
func set_time_of_day(t: float) -> void:
	if _backdrop_tod != null:
		_backdrop_tod.set_time(t)


func _on_start_harbor_pressed() -> void:
	if _new_picker == null:
		return
	var target_slot := _new_picker.selected
	if target_slot == "" or not (target_slot in SaveGame.SLOTS):
		target_slot = SaveGame.first_free_slot()
		_new_picker.selected = target_slot
	_new_picker.request_write(target_slot)


func _launch_new_harbor(slot: String) -> void:
	var pname := name_input.text.strip_edges() if name_input != null else ""
	if pname == "":
		pname = Loc.t("Skipper")
	var router := get_node_or_null("/root/SceneRouter")
	if router != null:
		router.call("go_to", "diorama", {
			"load_save": false,
			"player_name": pname,
			"player_look": selected_look,
			"slot": slot,
		})


func _launch_loaded_harbor(_slot: String, path: String) -> void:
	var router := get_node_or_null("/root/SceneRouter")
	if router != null:
		router.call("go_to", "diorama", {
			"load_save": true,
			"load_path": path,
		})


func _on_toggle_mute() -> void:
	var settings := get_node_or_null("/root/Settings")
	if settings != null:
		var muted := bool(settings.call("is_muted"))
		settings.call("set_muted", not muted)
	_refresh_mute_label()


func _quit_game() -> void:
	var app := get_node_or_null("/root/App")
	if app != null:
		app.call("quit")


func _refresh_continue_state() -> void:
	var has_save := SaveGame.has_any_save()
	continue_btn.disabled = not has_save
	_continue_hint.visible = not has_save
	if has_save:
		continue_btn.tooltip_text = "Choose a saved harbor (Slots 1-3 or Autosave)"
		HarborHUD.style_primary(continue_btn)
		continue_btn.icon = HudIcons.get_icon("play", Color.WHITE)
		_style_nav_button(new_btn, "boat", false)
	else:
		continue_btn.tooltip_text = "No saved harbor yet. Start a new harbor first."
		_style_nav_button(continue_btn, "play", false)
		continue_btn.add_theme_color_override("font_disabled_color", Color(0.32, 0.36, 0.38, 0.90))
		continue_btn.icon = HudIcons.get_icon("play", Color(0.32, 0.36, 0.38, 0.72))
		HarborHUD.style_primary(new_btn)
		new_btn.icon = HudIcons.get_icon("boat", Color.WHITE)
	continue_btn.add_theme_font_override("font", HEADING_FONT)
	new_btn.add_theme_font_override("font", HEADING_FONT)


## The name in the box until the player types one.
func _offer_name() -> void:
	if name_input.text in ["", _offered_name]:
		_offered_name = Loc.t("Skipper")
		name_input.text = _offered_name


## The name of the language now, with its own word for "language".
func _refresh_language() -> void:
	_language_btn.text = str(Loc.LANGUAGES[get_node("/root/Settings").call("get_language")])
	_language_btn.tooltip_text = Loc.t("Switch language")


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _language_btn != null:
		_refresh_language()
		_offer_name()


func _refresh_mute_label() -> void:
	var settings := get_node_or_null("/root/Settings")
	var muted := settings != null and bool(settings.call("is_muted"))
	mute_btn.text = "Sound: Off" if muted else "Sound: On"


# --- Building UI ---

func _style_chrome() -> void:
	# Eyebrow above title
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon("harbor", CREAM)
	ic.custom_minimum_size = Vector2(16, 16)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_eyebrow.add_child(ic)
	var eye := Label.new()
	eye.text = "SKARRA COVE"
	eye.add_theme_font_override("font", HEADING_FONT)
	eye.add_theme_font_size_override("font_size", 11)
	eye.add_theme_color_override("font_color", CREAM_SOFT)
	_apply_text_shadow(eye, 3)
	_eyebrow.add_child(eye)

	# Title and tagline
	_title_lbl.add_theme_font_override("font", HEADING_FONT)
	_title_lbl.add_theme_font_size_override("font_size", 56)
	_title_lbl.add_theme_color_override("font_color", CREAM)
	_apply_text_shadow(_title_lbl, 8)
	if Demo.active():
		_subtitle_lbl.text = "Free demo: play the Prologue and Chapter 1."
	_subtitle_lbl.add_theme_font_size_override("font_size", 15)
	_subtitle_lbl.add_theme_color_override("font_color", CREAM_SOFT)
	_apply_text_shadow(_subtitle_lbl, 4)

	_continue_hint.add_theme_font_size_override("font_size", 12)
	_continue_hint.add_theme_color_override("font_color", Color(0.96, 0.90, 0.78, 0.84))
	_apply_text_shadow(_continue_hint, 3)

	_style_nav_button(continue_btn, "play", true)
	_style_nav_button(new_btn, "boat", false)
	_style_nav_button(settings_btn, "gear", false)
	_style_nav_button(help_btn, "help", false)
	_style_quiet_button(quit_btn, "leave")
	_style_quiet_button(mute_btn, "")
	mute_btn.add_theme_font_size_override("font_size", 12)

	# Soft crisp parchment panel for left-side sub-views
	var sub_sb := get_theme_stylebox("panel", "PanelContainer") as StyleBoxFlat
	if sub_sb != null:
		var dup := sub_sb.duplicate() as StyleBoxFlat
		dup.content_margin_left = 18.0
		dup.content_margin_right = 18.0
		dup.content_margin_top = 14.0
		dup.content_margin_bottom = 16.0
		_sub_card.add_theme_stylebox_override("panel", dup)


func _style_nav_button(btn: Button, icon_name: String, primary: bool) -> void:
	btn.add_theme_font_override("font", HEADING_FONT)
	btn.add_theme_font_size_override("font_size", 16)
	btn.add_theme_constant_override("icon_max_width", 18)
	btn.add_theme_constant_override("h_separation", 10)
	if icon_name != "":
		btn.icon = HudIcons.get_icon(icon_name, Color.WHITE if primary else Color(0, 0, 0, 0))
	if primary:
		HarborHUD.style_primary(btn)


func _style_quiet_button(btn: Button, icon_name: String) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.05, 0.12, 0.16, 0.42)
	normal.border_color = Color(0.98, 0.94, 0.86, 0.24)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(10)
	normal.content_margin_left = 14.0
	normal.content_margin_right = 14.0
	normal.content_margin_top = 7.0
	normal.content_margin_bottom = 8.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.08, 0.18, 0.24, 0.68)
	hover.border_color = HarborHUD.ACCENT_ORANGE
	var pressed := hover.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.93, 0.42, 0.18, 0.92)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("hover_pressed", pressed)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(c, CREAM)
	btn.add_theme_font_override("font", HEADING_FONT)
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_constant_override("icon_max_width", 16)
	btn.add_theme_constant_override("h_separation", 8)
	if icon_name != "":
		btn.icon = HudIcons.get_icon(icon_name, CREAM)


func _apply_text_shadow(lbl: Label, outline: int) -> void:
	lbl.add_theme_color_override("font_shadow_color", TEXT_SHADOW)
	lbl.add_theme_constant_override("shadow_offset_x", 0)
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	lbl.add_theme_constant_override("shadow_outline_size", outline)


func _build_sub_views() -> void:
	_build_new_harbor_view()
	_build_load_view()

	_settings_page = SettingsPage.new()
	_sub_body.add_child(_settings_page)
	_settings_page.back_pressed.connect(func() -> void: show_view("home"))

	_help_page = HelpPage.new()
	_sub_body.add_child(_help_page)
	_help_page.back_pressed.connect(func() -> void: show_view("home"))


func _build_new_harbor_view() -> void:
	_new_view = VBoxContainer.new()
	_new_view.name = "NewHarborView"
	_new_view.visible = false
	_new_view.add_theme_constant_override("separation", 8)
	_sub_body.add_child(_new_view)

	_add_sub_header(_new_view, "New Harbor")

	var name_lbl := _section_label(_new_view, "Skipper Name")
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_input = LineEdit.new()
	name_input.name = "NameInput"
	_offer_name()
	name_input.placeholder_text = "Enter skipper name"
	name_input.max_length = 24
	name_input.select_all_on_focus = true # typing replaces the offered name
	name_input.text_submitted.connect(func(_t: String) -> void:
		if start_btn != null and not start_btn.disabled:
			start_btn.grab_focus()
	)
	_new_view.add_child(name_input)

	_section_label(_new_view, "Choose Your Look")
	var looks_row := HBoxContainer.new()
	looks_row.name = "LooksRow"
	looks_row.add_theme_constant_override("separation", 8)
	_new_view.add_child(looks_row)
	var look_btns: Dictionary = {}
	for spec in LOOKS:
		var look_id := str(spec["id"])
		var btn := _make_look_button(look_id, str(spec["short"]), str(spec["portrait"]))
		btn.pressed.connect(func() -> void: select_look(look_id))
		looks_row.add_child(btn)
		look_btns[look_id] = btn
	oilskin_btn = look_btns["oilskin"] as Button
	knit_btn = look_btns["knit"] as Button
	captain_btn = look_btns["captain"] as Button

	_section_label(_new_view, "Save Slot")
	_new_picker = SaveSlotPicker.new(SaveSlotPicker.Mode.CHOOSE)
	_new_picker.name = "NewSlotPicker"
	_new_picker.replace_note = "Starting here replaces that harbor."
	_new_picker.write_confirmed.connect(_launch_new_harbor)
	_new_picker.asking_changed.connect(func(asking: bool) -> void:
		if start_btn != null:
			start_btn.disabled = asking
			start_btn.icon = HudIcons.get_icon("boat", Color(0.38, 0.40, 0.40, 0.72) if asking else Color.WHITE)
	)
	_new_view.add_child(_new_picker)

	start_btn = Button.new()
	start_btn.name = "StartHarborBtn"
	start_btn.text = "Set Sail"
	start_btn.icon = HudIcons.get_icon("boat", Color.WHITE)
	start_btn.custom_minimum_size = Vector2(0, 42)
	start_btn.add_theme_font_override("font", HEADING_FONT)
	start_btn.add_theme_font_size_override("font_size", 16)
	start_btn.add_theme_constant_override("icon_max_width", 18)
	start_btn.add_theme_constant_override("h_separation", 8)
	HarborHUD.style_primary(start_btn)
	start_btn.pressed.connect(_on_start_harbor_pressed)
	_new_view.add_child(start_btn)


func _make_look_button(look_id: String, short_name: String, portrait_path: String) -> Button:
	var btn := Button.new()
	match look_id:
		"oilskin":
			btn.name = "OilskinBtn"
		"knit":
			btn.name = "KnitBtn"
		"captain":
			btn.name = "CaptainBtn"
	btn.toggle_mode = true
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 82)
	btn.tooltip_text = short_name

	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: Array in [["margin_left", 6], ["margin_right", 6], ["margin_top", 6], ["margin_bottom", 6]]:
		pad.add_theme_constant_override(str(side[0]), int(side[1]))
	btn.add_child(pad)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 3)
	pad.add_child(col)

	var tex := load(portrait_path) as Texture2D
	var pic := HarborMenu.portrait(tex, 44.0)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(pic)

	var lbl := Label.new()
	lbl.text = short_name
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", HudIcons.INK)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(lbl)

	# Keep the look label legible on both warm cream (normal) and orange (selected).
	btn.toggled.connect(func(on: bool) -> void:
		lbl.add_theme_color_override("font_color", Color.WHITE if on else HudIcons.INK)
	)
	return btn


func _build_load_view() -> void:
	_load_view = VBoxContainer.new()
	_load_view.name = "LoadHarborView"
	_load_view.visible = false
	_load_view.add_theme_constant_override("separation", 8)
	_sub_body.add_child(_load_view)

	_add_sub_header(_load_view, "Load Harbor")

	var note := Label.new()
	note.text = "Pick a saved harbor to continue right where you left off."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 12)
	note.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	_load_view.add_child(note)

	_load_picker = SaveSlotPicker.new(SaveSlotPicker.Mode.LOAD)
	_load_picker.name = "LoadSlotPicker"
	_load_picker.load_confirmed.connect(_launch_loaded_harbor)
	_load_view.add_child(_load_picker)


func _add_sub_header(parent: Control, title_text: String) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var title := Label.new()
	title.text = title_text
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", HEADING_FONT)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
	row.add_child(title)
	var back := Button.new()
	back.name = "BackBtn"
	back.text = "Back (Esc)"
	back.pressed.connect(func() -> void: show_view("home"))
	row.add_child(back)


func _section_label(parent: Control, text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	parent.add_child(lbl)
	return lbl


func _play_intro() -> void:
	if HudMotion.is_reduced(self):
		return
	_left_col.modulate.a = 0.0
	create_tween().tween_property(_left_col, "modulate:a", 1.0, 0.45).set_delay(0.1)


# --- Soft left scrim for readability at any time of day ---

func _build_left_scrim() -> void:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.28, 0.50, 0.68])
	grad.colors = PackedColorArray([
		Color(0.03, 0.08, 0.12, 0.74),
		Color(0.03, 0.08, 0.12, 0.52),
		Color(0.03, 0.08, 0.12, 0.16),
		Color(0.03, 0.08, 0.12, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 512
	tex.height = 4
	tex.fill = GradientTexture2D.FILL_LINEAR
	tex.fill_from = Vector2(0.0, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)

	var scrim := TextureRect.new()
	scrim.name = "LeftScrim"
	scrim.texture = tex
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(scrim)
	move_child(scrim, 2) # above Bg (0) and Backdrop3D (1), below SafeMargin


# --- Live 3D harbor backdrop ---

func _build_backdrop() -> void:
	var container := SubViewportContainer.new()
	container.name = "Backdrop3D"
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(container)
	move_child(container, 1) # just above the flat Bg colour
	var settings := get_node_or_null("/root/Settings")
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = settings.call("get_viewport_msaa") as Viewport.MSAA if settings != null and settings.has_method("get_viewport_msaa") else Viewport.MSAA_2X
	container.add_child(vp)

	var world := Node3D.new()
	vp.add_child(world)
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 30.0
	env.fog_depth_end = 80.0
	env.fog_density = 1.0
	env.fog_sky_affect = 0.0
	env.glow_enabled = bool(settings.call("is_glow_enabled")) if settings != null and settings.has_method("is_glow_enabled") else true
	env.glow_intensity = 0.55
	env.glow_strength = 0.9
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.95
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.04
	env_node.environment = env
	world.add_child(env_node)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = bool(settings.call("is_shadows_enabled")) if settings != null and settings.has_method("is_shadows_enabled") else true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 55.0
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.6
	sun.light_angular_distance = 1.5
	world.add_child(sun)

	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(160.0, 160.0)
	plane.subdivide_width = 32
	plane.subdivide_depth = 32
	sea.mesh = plane
	var sea_mat := ShaderMaterial.new()
	sea_mat.shader = load("res://shaders/harbor_water.gdshader")
	if settings != null and settings.has_method("is_simple_water"):
		sea_mat.set_shader_parameter("simple_water", 1.0 if bool(settings.call("is_simple_water")) else 0.0)
	sea.material_override = sea_mat
	sea.layers = 2
	world.add_child(sea)
	if settings != null and settings.has_signal("changed"):
		var on_vid := func(key: String, _val: Variant) -> void:
			if not is_instance_valid(vp):
				return
			if key in ["video/msaa", "video/effects_quality"]:
				vp.msaa_3d = settings.call("get_viewport_msaa") as Viewport.MSAA
			if key in ["video/glow", "video/effects_quality"]:
				env.glow_enabled = bool(settings.call("is_glow_enabled"))
			if key in ["video/shadows", "video/effects_quality"]:
				sun.shadow_enabled = bool(settings.call("is_shadows_enabled"))
			if key in ["video/simple_water", "video/effects_quality"]:
				sea_mat.set_shader_parameter("simple_water", 1.0 if bool(settings.call("is_simple_water")) else 0.0)
		settings.connect("changed", on_vid)
		vp.tree_exiting.connect(func() -> void:
			if settings.is_connected("changed", on_vid):
				settings.disconnect("changed", on_vid)
		)

	_backdrop_tod = TimeOfDay.new()
	_backdrop_tod.running = false
	world.add_child(_backdrop_tod)
	_backdrop_tod.setup(sun, env, sea_mat)
	_backdrop_tod.set_time(0.66)

	var set_node := HarborSet.new()
	world.add_child(set_node)
	set_node.build(_backdrop_tod)
	var office := CutawayRoom.new()
	office.position = Vector3(-1.4, 0.9, -0.7)
	office.floor_texture = load("res://assets/textures/office_oak.png")
	office.wall_texture = load("res://assets/textures/wall_clapboard.png")
	world.add_child(office)
	var cold := CutawayRoom.new()
	cold.room_kind = "cold"
	cold.room_size = Vector3(3.2, 2.1, 3.1)
	cold.wall_thickness = 0.18
	cold.floor_texture = load("res://assets/textures/cold_tile.png")
	cold.wall_texture = load("res://assets/textures/wall_cold_metal.png")
	cold.wall_tint = Color(0.62, 0.74, 0.82)
	cold.interior_light_color = HarborArt.FROST
	cold.position = Vector3(3.25, 0.9, 0.45)
	world.add_child(cold)
	var boat := BoatModel.create("skiff", {})
	boat.position = Vector3(-3.0, 0.15, 6.2)
	world.add_child(boat)

	# Owner preview standing at the end of the fishing pier (changes with the chosen look)
	_preview_root = Node3D.new()
	_preview_root.position = SKIPPER_PREVIEW_POS
	_preview_root.rotation.y = 0.55
	world.add_child(_preview_root)
	_preview_root.add_child(HarborArt.blob_shadow(0.45, 0.42))
	_refresh_preview()

	_backdrop_pivot = Node3D.new()
	_backdrop_pivot.position = HOME_PIVOT_POS
	_backdrop_pivot.rotation.y = deg_to_rad(22.0)
	world.add_child(_backdrop_pivot)
	_backdrop_cam = Camera3D.new()
	_backdrop_cam.fov = 32.0
	_backdrop_cam.transform = Transform3D(Basis.IDENTITY, HOME_CAM_POS).looking_at(HOME_LOOK_LOCAL, Vector3.UP)
	_backdrop_pivot.add_child(_backdrop_cam)
	_backdrop_cam.current = true


func _refresh_preview() -> void:
	if _preview_root == null:
		return
	if _preview_model != null:
		_preview_model.queue_free()
	var model_name := "character-worker"
	for spec in LOOKS:
		if str(spec["id"]) == selected_look:
			model_name = str(spec["model"])
			break
	_preview_model = HarborArt.model("mini-characters", model_name, 1.75)
	_preview_root.add_child(_preview_model)
	var anim := CharacterAnimator.attach(_preview_model, 7)
	if anim != null:
		anim.set_lod_enabled(false)
		anim.trigger_oneshot("Celebrate", "Idle")
	HarborArt.pop_in(_preview_model)

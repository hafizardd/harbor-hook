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

const SKIPPER_PREVIEW_POS := Vector3(4.2, HarborSet.FINGER_Y, 6.6)
const HOME_PIVOT_POS := Vector3(-1.4, 0.9, 0.4)
const SETUP_PIVOT_POS := Vector3(4.2, HarborSet.FINGER_Y + 0.72, 6.6)
const HOME_CAM_POS := Vector3(0.0, 12.6, 26.2)
const HOME_LOOK_LOCAL := Vector3(-1.4, 0.4, 0.0)
const SETUP_CAM_POS := Vector3(-1.10, 0.72, 5.6)
const SETUP_LOOK_LOCAL := Vector3(-1.10, -0.05, 0.0)

var selected_look: String = LookCreator.STARTER
var selected_level: String = SimDifficulty.SUGGESTED
var current_view: String = "home" # "home", "new", "load", "settings", "help", "credits"

var _audio: HarborAudio
var _menu_loading: bool = false
var _local_loading_screen: Control
var _backdrop_container: SubViewportContainer
var _backdrop_vp: SubViewport
var _backdrop_world: Node3D
var _backdrop_env: Environment
var _backdrop_sun: DirectionalLight3D
var _backdrop_sea_mat: ShaderMaterial
var _backdrop_pivot: Node3D
var _backdrop_cam: Camera3D
var _backdrop_tod: TimeOfDay
var _backdrop_t: float = 0.0
var _desired_tod: float = 0.66
var _backdrop_building: bool = false
var _backdrop_full_built: bool = false
var _backdrop_cancelled: bool = false
var _backdrop_fade_tw: Tween
var _preview_root: Node3D
var _preview_model: Node3D
var _cam_blend: float = 0.0 # 0 = orbiting harbor hero, 1 = close pier skipper preview
var _last_view_btn: Button
var _language_btn: Button
var _offered_name: String = ""
var _settings_video_cb: Callable

var _new_view: VBoxContainer
var _load_view: VBoxContainer
var _new_picker: SaveSlotPicker
var _load_picker: SaveSlotPicker
var _settings_page: SettingsPage
var _level_line: Label
var _help_page: HelpPage
var _credits_page: CreditsPage
var _credits_layer: ColorRect # dims the menu behind the noticeboard
var _credits_btn: Button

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
var look_creator: LookCreator
var surprise_btn: Button
var next_btn: Button
var start_btn: Button
var _look_step: VBoxContainer
var _harbor_step: VBoxContainer


func _ready() -> void:
	_audio = HarborAudio.new()
	add_child(_audio)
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
	_credits_btn = Button.new()
	_credits_btn.name = "CreditsBtn"
	_credits_btn.text = "Credits"
	_credits_btn.custom_minimum_size = mute_btn.custom_minimum_size
	_style_quiet_button(_credits_btn, "")
	_credits_btn.add_theme_font_size_override("font_size", 12)
	_credits_btn.pressed.connect(func() -> void: show_view("credits"))
	_footer_row.add_child(_credits_btn)

	_refresh_continue_state()
	_refresh_mute_label()
	_refresh_preview()
	show_view("home", false)
	_connect_video_settings()

	var music := get_node_or_null("/root/Music")
	if music != null and music.has_method("set_state"):
		music.call("set_state", "menu")

	var bench := FishingBench.requested()
	if bench != "":
		# Performance benchmark (#18): skip menu 3D backdrop and go straight to harbor.
		var router := get_node_or_null("/root/SceneRouter")
		if router != null:
			router.call("go_to", "diorama", {"load_save": false, "bench": bench})
		return

	# Show styled loading screen while the real 3D harbor backdrop & skipper preview build (#263).
	_begin_menu_loading()
	_build_backdrop_incremental.call_deferred()


func _exit_tree() -> void:
	_backdrop_cancelled = true
	if _menu_loading:
		_menu_loading = false
		var ls := _get_loading_screen(false)
		if ls != null and ls.has_method("hide_immediate"):
			ls.call("hide_immediate")
	if _backdrop_fade_tw != null and _backdrop_fade_tw.is_valid():
		_backdrop_fade_tw.kill()
	_backdrop_fade_tw = null
	var settings := get_node_or_null("/root/Settings")
	if settings != null and _settings_video_cb.is_valid() and settings.is_connected("changed", _settings_video_cb):
		settings.disconnect("changed", _settings_video_cb)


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
		# While the player dresses the skipper, the figure turns to show both sides.
		var turn := 0.0 if HudMotion.is_reduced(self) else sin(_backdrop_t * 0.55) * 0.75
		var target_rot := lerpf(0.55, 0.18 + turn, _cam_blend)
		_preview_root.rotation.y = lerpf(_preview_root.rotation.y, target_rot, clampf(delta * 4.5, 0.0, 1.0))


func _input(event: InputEvent) -> void:
	if _menu_loading:
		if event is InputEventKey or event is InputEventMouseButton:
			get_viewport().set_input_as_handled()
		return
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
	_go_back()
	get_viewport().set_input_as_handled()


func _go_back() -> void:
	if current_view == "new" and _harbor_step.visible:
		show_new_step(1)
	elif not _credits_page.step_back():
		show_view("home")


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
	_sub_card.visible = not is_home and view_name != "credits"
	_credits_layer.visible = view_name == "credits"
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
	if view_name == "credits":
		_credits_page.open()
	else:
		_credits_page.close()

	match view_name:
		"home":
			_refresh_continue_state()
			_refresh_mute_label()
			var focus_btn := _last_view_btn
			if focus_btn == null or not focus_btn.is_visible_in_tree() or focus_btn.disabled:
				focus_btn = continue_btn if not continue_btn.disabled else new_btn
			if focus_btn != null and is_inside_tree() and not _menu_loading:
				focus_btn.grab_focus()
		"new":
			_last_view_btn = new_btn
			_ensure_skipper_preview_ready()
			_new_picker.reload()
			var free_slot := SaveGame.first_free_slot()
			_new_picker.select(free_slot)
			if start_btn != null:
				start_btn.disabled = false
				start_btn.icon = HudIcons.get_icon("boat", Color.WHITE)
			show_new_step(1)
		"load":
			_last_view_btn = continue_btn
			_load_picker.reload()
			if is_inside_tree() and not _menu_loading:
				_load_picker.focus_first.call_deferred()
		"settings":
			_last_view_btn = settings_btn
		"help":
			_last_view_btn = help_btn
		"credits":
			_last_view_btn = _credits_btn

	if view_name == "credits":
		if leaving != view_name and not HudMotion.is_reduced(self):
			HudMotion.pop_in(_credits_page, 0.0)
	elif not is_home and leaving != view_name:
		_sub_card.reset_size()
		_sub_card.reset_size.call_deferred()
		if not HudMotion.is_reduced(self):
			HudMotion.pop_in(_sub_card, 0.0)


func select_look(look_id: String) -> void:
	selected_look = look_id
	_refresh_preview()
	if _audio != null and is_inside_tree() and current_view == "new":
		_audio.play_sfx("click")


## Sets the backdrop time of day (0..1) so readability can be tested at any hour.
func set_time_of_day(t: float) -> void:
	_desired_tod = t
	if _backdrop_tod != null:
		_backdrop_tod.set_time(t)


func is_3d_backdrop_built() -> bool:
	return _backdrop_full_built


func is_menu_loading() -> bool:
	return _menu_loading


func _on_start_harbor_pressed() -> void:
	if _new_picker == null:
		return
	var target_slot := _new_picker.selected
	if target_slot == "" or not (target_slot in SaveGame.SLOTS):
		target_slot = SaveGame.first_free_slot()
		_new_picker.selected = target_slot
	_new_picker.request_write(target_slot)


func _launch_new_harbor(slot: String) -> void:
	_backdrop_cancelled = true
	var pname := name_input.text.strip_edges() if name_input != null else ""
	if pname == "":
		pname = Loc.t("Skipper")
	var router := get_node_or_null("/root/SceneRouter")
	if router != null:
		router.call("go_to", "diorama", {
			"load_save": false,
			"player_name": pname,
			"player_look": selected_look,
			"difficulty": selected_level,
			"slot": slot,
		})


func _launch_loaded_harbor(_slot: String, path: String) -> void:
	_backdrop_cancelled = true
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
	eye.add_theme_font_size_override("font_size", 12)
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
	_subtitle_lbl.add_theme_font_size_override("font_size", 16)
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
		dup.content_margin_left = 16.0
		dup.content_margin_right = 16.0
		dup.content_margin_top = 16.0
		dup.content_margin_bottom = 16.0
		_sub_card.add_theme_stylebox_override("panel", dup)


func _style_nav_button(btn: Button, icon_name: String, primary: bool) -> void:
	btn.add_theme_font_override("font", HEADING_FONT)
	btn.add_theme_font_size_override("font_size", 16)
	btn.add_theme_constant_override("icon_max_width", 18)
	btn.add_theme_constant_override("h_separation", 12)
	if icon_name != "":
		btn.icon = HudIcons.get_icon(icon_name, Color.WHITE if primary else Color(0, 0, 0, 0))
	if primary:
		HarborHUD.style_primary(btn)


func _style_quiet_button(btn: Button, icon_name: String) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.05, 0.12, 0.16, 0.42)
	normal.border_color = Color(0.98, 0.94, 0.86, 0.24)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 16.0
	normal.content_margin_right = 16.0
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.08, 0.18, 0.24, 0.68)
	hover.border_color = HarborHUD.ACCENT_ORANGE
	var pressed := hover.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(HarborHUD.ACCENT_ORANGE, 0.92)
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

	_credits_page = CreditsPage.new()
	_credits_layer = ColorRect.new()
	_credits_layer.name = "CreditsLayer"
	_credits_layer.color = Color(0.05, 0.11, 0.15, 0.55)
	_credits_layer.visible = false
	_credits_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_credits_layer)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_credits_layer.add_child(center)
	center.add_child(_credits_page)
	_credits_page.back_pressed.connect(func() -> void: show_view("home"))


func _build_new_harbor_view() -> void:
	_new_view = VBoxContainer.new()
	_new_view.name = "NewHarborView"
	_new_view.visible = false
	_new_view.add_theme_constant_override("separation", 8)
	_sub_body.add_child(_new_view)

	_add_sub_header(_new_view, "New Harbor")

	# Two short steps, so the page fits a small window: who you are, then the harbor.
	_look_step = _new_step("LookStep")
	_harbor_step = _new_step("HarborStep")

	var name_lbl := _section_label(_look_step, "Skipper Name")
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_input = LineEdit.new()
	name_input.name = "NameInput"
	_offer_name()
	name_input.placeholder_text = "Enter skipper name"
	name_input.max_length = 24
	name_input.select_all_on_focus = true # typing replaces the offered name
	name_input.text_submitted.connect(func(_t: String) -> void:
		next_btn.grab_focus()
	)
	_look_step.add_child(name_input)

	var look_head := HBoxContainer.new()
	_look_step.add_child(look_head)
	_section_label(look_head, "Your character").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	surprise_btn = Button.new()
	surprise_btn.name = "SurpriseBtn"
	surprise_btn.text = "Surprise me"
	surprise_btn.add_theme_font_size_override("font_size", 12)
	look_head.add_child(surprise_btn)
	look_creator = LookCreator.new()
	look_creator.name = "LookCreator"
	look_creator.setup(selected_look)
	look_creator.changed.connect(select_look)
	surprise_btn.pressed.connect(look_creator.surprise)
	_look_step.add_child(look_creator)

	next_btn = _step_button("NextStepBtn", "Next")
	next_btn.pressed.connect(show_new_step.bind(2))
	_look_step.add_child(next_btn)

	_add_levels()

	_section_label(_harbor_step, "Save Slot")
	_new_picker = SaveSlotPicker.new(SaveSlotPicker.Mode.CHOOSE)
	_new_picker.name = "NewSlotPicker"
	_new_picker.replace_note = "Starting here replaces that harbor."
	_new_picker.write_confirmed.connect(_launch_new_harbor)
	_new_picker.asking_changed.connect(func(asking: bool) -> void:
		if start_btn != null:
			start_btn.disabled = asking
			start_btn.icon = HudIcons.get_icon("boat", Color(0.38, 0.40, 0.40, 0.72) if asking else Color.WHITE)
	)
	_harbor_step.add_child(_new_picker)

	start_btn = _step_button("StartHarborBtn", "Set Sail")
	start_btn.icon = HudIcons.get_icon("boat", Color.WHITE)
	start_btn.add_theme_constant_override("icon_max_width", 18)
	start_btn.add_theme_constant_override("h_separation", 8)
	start_btn.pressed.connect(_on_start_harbor_pressed)
	_harbor_step.add_child(start_btn)


func _new_step(node_name: String) -> VBoxContainer:
	var step := VBoxContainer.new()
	step.name = node_name
	step.add_theme_constant_override("separation", 8)
	_new_view.add_child(step)
	return step


func _step_button(node_name: String, words: String) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = words
	b.custom_minimum_size = Vector2(0, 42)
	b.add_theme_font_size_override("font_size", 16)
	HarborHUD.style_primary(b)
	return b


## 1 is the character, 2 the harbor. Back and Esc go from the second to the first.
func show_new_step(step: int) -> void:
	_look_step.visible = step == 1
	_harbor_step.visible = step == 2
	if not is_inside_tree() or _menu_loading:
		return
	if step == 1:
		name_input.grab_focus()
	else:
		start_btn.grab_focus()


## Three levels side by side, and what the picked one means under them.
func _add_levels() -> void:
	_section_label(_harbor_step, "Difficulty")
	var row := HBoxContainer.new()
	row.name = "LevelRow"
	row.add_theme_constant_override("separation", 8)
	_harbor_step.add_child(row)
	_level_line = Label.new()
	_level_line.name = "LevelLine"
	_level_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_level_line.add_theme_font_size_override("font_size", 12)
	_level_line.add_theme_color_override("font_color", HarborHUD.INK_MUTED)
	_harbor_step.add_child(_level_line)
	var one := ButtonGroup.new()
	for level in SimDifficulty.read_levels():
		var b := Button.new()
		b.name = "Level_" + str(level["id"])
		b.text = str(level["name"])
		b.toggle_mode = true
		b.button_group = one
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggled.connect(func(on: bool) -> void:
			if on:
				selected_level = str(level["id"])
				_level_line.text = str(level["line"])
		)
		row.add_child(b)
		b.button_pressed = str(level["id"]) == selected_level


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
	title.add_theme_font_override("font", HarborKit.font_alfa())
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", HarborKit.INK_DARK)
	row.add_child(title)
	var back := Button.new()
	back.name = "BackBtn"
	back.text = "Back (Esc)"
	back.pressed.connect(_go_back)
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
	move_child(scrim, 1) # above Bg (0), below SafeMargin


# --- First-entry loading screen while the live 3D backdrop prepares (#263) ---

func _get_loading_screen(allow_create: bool = true) -> Control:
	var router := get_node_or_null("/root/SceneRouter")
	if router != null and router.has_method("get_loading_screen"):
		var shared := router.call("get_loading_screen") as Control
		if shared != null:
			return shared
	if _local_loading_screen == null and allow_create:
		_local_loading_screen = LoadingScreen.new()
		_local_loading_screen.name = "MenuLoadingScreen"
		add_child(_local_loading_screen)
	return _local_loading_screen


func _begin_menu_loading() -> void:
	_menu_loading = true
	if _left_col != null:
		_left_col.modulate.a = 0.0
	var ls := _get_loading_screen(true)
	if ls != null and ls.has_method("show_loading"):
		ls.call("show_loading", "Harbor Hook", "Opening the harbor...", 0.0)
		ls.call("set_progress", 0.05, "Opening the harbor...")


func _update_menu_loading(fraction: float, stage_text: String) -> void:
	if not _menu_loading:
		return
	var ls := _get_loading_screen(false)
	if ls != null and ls.has_method("set_progress"):
		ls.call("set_progress", fraction, stage_text)


func _finish_menu_loading() -> void:
	if not _menu_loading:
		return
	_menu_loading = false
	var ls := _get_loading_screen(false)
	if ls != null and ls.has_method("hide_loading"):
		ls.call("hide_loading", 0.22)
	if _left_col != null:
		_left_col.modulate.a = 1.0
	_play_intro()
	if current_view == "home" and is_inside_tree():
		var focus_btn := _last_view_btn
		if focus_btn == null or not focus_btn.is_visible_in_tree() or focus_btn.disabled:
			focus_btn = continue_btn if not continue_btn.disabled else new_btn
		if focus_btn != null:
			focus_btn.grab_focus()


func _connect_video_settings() -> void:
	var settings := get_node_or_null("/root/Settings")
	if settings == null or not settings.has_signal("changed"):
		return
	_settings_video_cb = func(key: String, _val: Variant) -> void:
		if not is_inside_tree():
			return
		if _backdrop_vp != null and is_instance_valid(_backdrop_vp):
			if key in ["video/msaa", "video/effects_quality"]:
				_backdrop_vp.msaa_3d = settings.call("get_viewport_msaa") as Viewport.MSAA
			if key in ["video/resolution_scale", "video/effects_quality"]:
				_backdrop_vp.scaling_3d_scale = clampf(float(settings.call("get_value", "video/resolution_scale")), 0.5, 1.0)
		if key in ["video/glow", "video/shadows", "video/effects_quality"]:
			HarborArt.apply_environment_quality(_backdrop_env, _backdrop_sun, settings)
		if key in ["video/simple_water", "video/effects_quality"] and _backdrop_sea_mat != null:
			_backdrop_sea_mat.set_shader_parameter("simple_water", 1.0 if bool(settings.call("is_simple_water")) else 0.0)
	settings.connect("changed", _settings_video_cb)


## Ensures the camera + skipper preview exist when opening Skipper Setup.
func _ensure_skipper_preview_ready() -> void:
	_ensure_backdrop_core()
	if _preview_model == null:
		_refresh_preview()


# --- Incremental live 3D harbor backdrop (shared Environment/Sun with HarborSpike) ---

func _reset_backdrop_core() -> void:
	_backdrop_cancelled = false
	if _backdrop_fade_tw != null and _backdrop_fade_tw.is_valid():
		_backdrop_fade_tw.kill()
	_backdrop_fade_tw = null
	if _backdrop_container != null and is_instance_valid(_backdrop_container):
		if _backdrop_container.get_parent() != null:
			_backdrop_container.get_parent().remove_child(_backdrop_container)
		_backdrop_container.queue_free()
	_backdrop_container = null
	_backdrop_vp = null
	_backdrop_world = null
	_backdrop_env = null
	_backdrop_sun = null
	_backdrop_sea_mat = null
	_backdrop_pivot = null
	_backdrop_cam = null
	_backdrop_tod = null
	_preview_root = null
	_preview_model = null
	_backdrop_full_built = false
	_backdrop_building = false


func _ensure_backdrop_core() -> void:
	if _backdrop_container != null:
		return
	var settings := get_node_or_null("/root/Settings")
	_backdrop_container = SubViewportContainer.new()
	_backdrop_container.name = "Backdrop3D"
	_backdrop_container.stretch = true
	_backdrop_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop_container.modulate.a = 1.0
	add_child(_backdrop_container)
	# Keep Z-order: Bg (0) -> Backdrop3D (1) -> LeftScrim (2) -> SafeMargin (3)
	var scrim := get_node_or_null("LeftScrim")
	if scrim != null:
		move_child(_backdrop_container, scrim.get_index())
	else:
		move_child(_backdrop_container, 1)

	_backdrop_vp = SubViewport.new()
	_backdrop_vp.own_world_3d = true
	_backdrop_vp.msaa_3d = settings.call("get_viewport_msaa") as Viewport.MSAA if settings != null and settings.has_method("get_viewport_msaa") else Viewport.MSAA_2X
	if settings != null and settings.has_method("get_value"):
		_backdrop_vp.scaling_3d_scale = clampf(float(settings.call("get_value", "video/resolution_scale")), 0.5, 1.0)
	_backdrop_container.add_child(_backdrop_vp)

	_backdrop_world = Node3D.new()
	_backdrop_vp.add_child(_backdrop_world)
	var env_node := WorldEnvironment.new()
	_backdrop_env = HarborArt.create_harbor_environment(settings)
	env_node.environment = _backdrop_env
	_backdrop_world.add_child(env_node)
	_backdrop_sun = DirectionalLight3D.new()
	HarborArt.configure_harbor_sun(_backdrop_sun, settings)
	_backdrop_world.add_child(_backdrop_sun)

	_backdrop_tod = TimeOfDay.new()
	_backdrop_tod.running = false
	_backdrop_world.add_child(_backdrop_tod)
	_backdrop_tod.setup(_backdrop_sun, _backdrop_env, null)
	_backdrop_tod.set_time(_desired_tod)

	# Owner preview standing at the end of the fishing pier (changes with the chosen look)
	_preview_root = Node3D.new()
	_preview_root.position = SKIPPER_PREVIEW_POS
	_preview_root.rotation.y = 0.55
	_backdrop_world.add_child(_preview_root)
	_preview_root.add_child(HarborArt.blob_shadow(0.45, 0.42))

	_backdrop_pivot = Node3D.new()
	_backdrop_pivot.position = HOME_PIVOT_POS
	_backdrop_pivot.rotation.y = deg_to_rad(22.0)
	_backdrop_world.add_child(_backdrop_pivot)
	_backdrop_cam = Camera3D.new()
	_backdrop_cam.fov = 32.0
	_backdrop_cam.transform = Transform3D(Basis.IDENTITY, HOME_CAM_POS).looking_at(HOME_LOOK_LOCAL, Vector3.UP)
	_backdrop_pivot.add_child(_backdrop_cam)
	_backdrop_cam.current = true


func _build_backdrop_incremental() -> void:
	if _backdrop_building or _backdrop_full_built or _backdrop_cancelled or not is_inside_tree():
		return
	_backdrop_building = true

	# Yield one frame first so the styled loading screen paints cleanly before 3D work begins.
	await get_tree().process_frame
	if _backdrop_cancelled or not is_inside_tree():
		_backdrop_building = false
		return

	if _backdrop_container != null and not _backdrop_full_built:
		_reset_backdrop_core()

	# Stage 1: Core SubViewport, shared Environment/Sun, camera, skipper preview anchor.
	_update_menu_loading(0.20, "Charting the cove...")
	_ensure_backdrop_core()
	_backdrop_vp.transparent_bg = false
	_backdrop_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await get_tree().process_frame
	if _backdrop_cancelled or not is_inside_tree():
		_backdrop_building = false
		return

	# Stage 2: Sea shader, boat, and skipper preview model.
	_update_menu_loading(0.45, "Rolling in the tide...")
	var settings := get_node_or_null("/root/Settings")
	var sea := MeshInstance3D.new()
	sea.name = "SeaSurface"
	var plane := PlaneMesh.new()
	plane.size = Vector2(160.0, 160.0)
	plane.subdivide_width = 32
	plane.subdivide_depth = 32
	sea.mesh = plane
	_backdrop_sea_mat = ShaderMaterial.new()
	_backdrop_sea_mat.shader = load("res://shaders/harbor_water.gdshader")
	if settings != null and settings.has_method("is_simple_water"):
		_backdrop_sea_mat.set_shader_parameter("simple_water", 1.0 if bool(settings.call("is_simple_water")) else 0.0)
	sea.material_override = _backdrop_sea_mat
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea.layers = 2
	_backdrop_world.add_child(sea)
	_backdrop_tod.setup(_backdrop_sun, _backdrop_env, _backdrop_sea_mat)
	_backdrop_tod.set_time(_desired_tod)
	var boat := BoatModel.create("skiff", {})
	boat.position = Vector3(-3.0, 0.15, 6.2)
	_backdrop_world.add_child(boat)
	if _preview_model == null:
		_refresh_preview()
	await get_tree().process_frame
	if _backdrop_cancelled or not is_inside_tree():
		_backdrop_building = false
		return

	# Stage 3: HarborSet scenery + SeasonPaint (matches harbor shader path so shaders compile once).
	_update_menu_loading(0.70, "Raising the harbor...")
	var set_node := HarborSet.new()
	set_node.name = "HarborSet"
	_backdrop_world.add_child(set_node)
	set_node.build(_backdrop_tod)
	SeasonPaint.show_season("spring")
	SeasonPaint.paint(set_node)
	await get_tree().process_frame
	if _backdrop_cancelled or not is_inside_tree():
		_backdrop_building = false
		return

	# Stage 4: Cutaway office & cold store rooms.
	_update_menu_loading(0.90, "Lighting the sheds...")
	var office := CutawayRoom.new()
	office.level = 2
	office.position = Vector3(-1.4, 0.9, -0.7)
	office.floor_texture = load("res://assets/textures/office_oak.png")
	office.wall_texture = load("res://assets/textures/wall_clapboard.png")
	_backdrop_world.add_child(office)
	var cold := CutawayRoom.new()
	cold.room_kind = "cold"
	cold.level = 2
	cold.room_size = Vector3(3.2, 2.1, 3.1)
	cold.wall_thickness = 0.18
	cold.floor_texture = load("res://assets/textures/cold_tile.png")
	cold.wall_texture = load("res://assets/textures/wall_cold_metal.png")
	cold.wall_tint = Color(0.62, 0.74, 0.82)
	cold.interior_light_color = HarborArt.FROST
	cold.position = Vector3(3.25, 0.9, 0.45)
	_backdrop_world.add_child(cold)
	await get_tree().process_frame
	if _backdrop_cancelled or not is_inside_tree():
		_backdrop_building = false
		return

	# Stage 5: Let the 3D SubViewport render one clean frame, then reveal the menu over the live backdrop.
	_update_menu_loading(1.0, "Ready at the pier!")
	_backdrop_full_built = true
	_backdrop_building = false
	_backdrop_container.visible = true
	_backdrop_container.modulate.a = 1.0
	await get_tree().process_frame
	if _backdrop_cancelled or not is_inside_tree():
		return
	_finish_menu_loading()


func _refresh_preview() -> void:
	if _preview_root == null:
		return
	if _preview_model != null:
		_preview_model.queue_free()
	_preview_model = HarborArt.model("mini-characters", selected_look, 1.75)
	_preview_root.add_child(_preview_model)
	var anim := CharacterAnimator.attach(_preview_model, 7)
	if anim != null:
		anim.set_lod_enabled(false)
		anim.trigger_oneshot("Celebrate", "Idle")
	HarborArt.pop_in(_preview_model)

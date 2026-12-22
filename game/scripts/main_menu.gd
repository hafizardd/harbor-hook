class_name MainMenu
extends Control
## Main Menu: player name, 3 looks (oilskin/knit/captain), New Harbor / Continue,
## settings (sound, effects, window) and Quit. Scene changes go through SceneRouter.

const ACCENT_ORANGE := Color(0.949, 0.400, 0.169)
## Screen height kept free around the settings list: page header, card and margins.
const SETTINGS_CHROME := 150.0
const LOOK_COAT_COLORS := {
	"oilskin": Color(0.95, 0.72, 0.18),
	"knit": Color(0.86, 0.82, 0.74),
	"captain": Color(0.16, 0.34, 0.46),
}

var selected_look: String = "oilskin"
var _audio: HarborAudio

@onready var name_input: LineEdit = $Center/Card/VBox/NameInput
@onready var oilskin_btn: Button = $Center/Card/VBox/LooksRow/OilskinBtn
@onready var knit_btn: Button = $Center/Card/VBox/LooksRow/KnitBtn
@onready var captain_btn: Button = $Center/Card/VBox/LooksRow/CaptainBtn
@onready var new_btn: Button = $Center/Card/VBox/ActionsRow/NewBtn
@onready var continue_btn: Button = $Center/Card/VBox/ActionsRow/ContinueBtn
@onready var mute_btn: Button = $Center/Card/VBox/MuteBtn


var _backdrop_pivot: Node3D
var _backdrop_t: float = 0.0
var _preview_root: Node3D
var _preview_model: Node3D
var _settings_page: VBoxContainer
var _settings_scroll: ScrollContainer
var _settings_box: VBoxContainer
var quit_btn: Button
var settings_btn: Button


func _ready() -> void:
	_audio = HarborAudio.new()
	add_child(_audio)
	_build_backdrop()
	_style_card()

	oilskin_btn.pressed.connect(func() -> void: select_look("oilskin"))
	knit_btn.pressed.connect(func() -> void: select_look("knit"))
	captain_btn.pressed.connect(func() -> void: select_look("captain"))
	new_btn.pressed.connect(_on_new_harbor)
	continue_btn.pressed.connect(_on_continue_harbor)
	mute_btn.pressed.connect(_on_toggle_mute)
	_build_settings_and_quit()

	continue_btn.disabled = not SaveGame.has_any_save()
	select_look("oilskin")
	_refresh_mute_label()
	var music := get_node_or_null("/root/Music")
	if music != null and music.has_method("set_state"):
		music.call("set_state", "menu")

	var bench := FishingBench.requested()
	if bench != "":
		# Performance benchmark (#18): skip the menu, no saves.
		SceneRouter.go_to("diorama", {"load_save": false, "bench": bench})


func select_look(look_id: String) -> void:
	if not LOOK_COAT_COLORS.has(look_id):
		return
	selected_look = look_id
	_refresh_preview()
	oilskin_btn.button_pressed = (look_id == "oilskin")
	knit_btn.button_pressed = (look_id == "knit")
	captain_btn.button_pressed = (look_id == "captain")
	if _audio != null:
		_audio.play_sfx("click")


func _on_new_harbor() -> void:
	var pname := name_input.text.strip_edges()
	if pname == "":
		pname = "Skipper"
	SceneRouter.go_to("diorama", {"load_save": false, "player_name": pname, "player_look": selected_look, "slot": SaveGame.first_free_slot()})


func _on_continue_harbor() -> void:
	# Newest save: a slot, the autosave, or the pre-M7 v1 file (migrated on load).
	SceneRouter.go_to("diorama", {"load_save": true, "load_path": SaveGame.latest_save_path()})


func _on_toggle_mute() -> void:
	Settings.set_muted(not Settings.is_muted())
	_refresh_mute_label()


func _refresh_mute_label() -> void:
	mute_btn.text = "Sound: MUTED" if Settings.is_muted() else "Sound: ON"


## Settings and Quit, beside the Sound button.
func _build_settings_and_quit() -> void:
	var vbox := mute_btn.get_parent() as VBoxContainer
	var row := HBoxContainer.new()
	row.name = "SystemRow"
	row.add_theme_constant_override("separation", 8)
	vbox.add_child(row)
	vbox.move_child(row, mute_btn.get_index())
	mute_btn.reparent(row)
	mute_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	settings_btn = Button.new()
	settings_btn.name = "SettingsBtn"
	settings_btn.text = "Settings"
	settings_btn.toggle_mode = true
	settings_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(settings_btn)

	quit_btn = Button.new()
	quit_btn.name = "QuitBtn"
	quit_btn.text = "Quit"
	quit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quit_btn.visible = not OS.has_feature("web") # browsers close the tab instead
	quit_btn.pressed.connect(func() -> void: App.quit())
	row.add_child(quit_btn)

	_build_settings_page(vbox)
	settings_btn.toggled.connect(_show_settings)
	get_viewport().size_changed.connect(_fit_settings)


## Settings take over the card as their own page. The list scrolls, so every
## setting stays reachable however short the window is (#133).
func _build_settings_page(card_box: VBoxContainer) -> void:
	_settings_page = VBoxContainer.new()
	_settings_page.name = "SettingsPage"
	_settings_page.visible = false
	_settings_page.add_theme_constant_override("separation", 10)
	card_box.add_child(_settings_page)

	var header := HBoxContainer.new()
	_settings_page.add_child(header)
	var title := _heading(header, "Settings", 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back := Button.new()
	back.name = "SettingsBackBtn"
	back.text = "Back (Esc)"
	back.pressed.connect(func() -> void: settings_btn.button_pressed = false)
	header.add_child(back)

	_settings_scroll = ScrollContainer.new()
	_settings_scroll.name = "SettingsScroll"
	_settings_scroll.follow_focus = true # Tab and arrow keys scroll the list along
	_settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_settings_page.add_child(_settings_scroll)
	var pad := MarginContainer.new() # keeps the rows clear of the scrollbar
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 4)
	pad.add_theme_constant_override("margin_right", 14)
	_settings_scroll.add_child(pad)
	_settings_box = VBoxContainer.new()
	_settings_box.name = "SettingsBox"
	_settings_box.add_theme_constant_override("separation", 6)
	pad.add_child(_settings_box)

	_heading(_settings_box, "Sound", 16)
	_add_volume_slider("Master", "audio/master_volume")
	_add_volume_slider("Music", "audio/music_volume")
	_add_volume_slider("Ambience", "audio/ambience_volume")
	_add_volume_slider("Sound effects", "audio/sfx_volume")
	_add_volume_slider("UI sounds", "audio/ui_volume")

	_heading(_settings_box, "Display", 16)
	_add_check("High effects (shadows, glow)", not Settings.is_low_effects(),
		func(on: bool) -> void: Settings.set_value("video/effects_quality", "high" if on else "low"))
	_add_check("Reduce UI motion", Settings.is_reduce_motion(),
		func(on: bool) -> void: Settings.set_reduce_motion(on)).name = "ReduceMotionCheck"

	if not OS.has_feature("web"):
		_add_check("Fullscreen", str(Settings.get_value("video/window_mode")) == "fullscreen",
			func(on: bool) -> void: Settings.set_value("video/window_mode", "fullscreen" if on else "windowed"))

	_heading(_settings_box, "Fishing assists", 16)
	for spec in [
		["Auto-strike on bites", "assists/fishing_auto_strike"],
		["Wider tension band and net window", "assists/fishing_wide_band"],
		["Line never snaps (it slips)", "assists/fishing_no_snap"],
		["Slower fish", "assists/fishing_slow_fight"],
		["Click to toggle reel (no holding)", "assists/fishing_toggle_reel"],
		["Colorblind-safe colors", "assists/colorblind_cues"],
	]:
		var key: String = spec[1]
		_add_check(str(spec[0]), bool(Settings.get_value(key)), func(on: bool) -> void: Settings.set_value(key, on))


## Swaps the card between the main page and the settings page.
func _show_settings(on: bool) -> void:
	for child in _settings_page.get_parent().get_children():
		(child as Control).visible = (child == _settings_page) == on
	if on:
		_settings_scroll.scroll_vertical = 0
		_fit_settings()
		(_settings_page.find_child("SettingsBackBtn", true, false) as Button).grab_focus()
	else:
		Settings.save_settings() # keyboard changes to a slider have no drag to end
		settings_btn.grab_focus()


## The list is as tall as its content, up to what the window can show.
func _fit_settings() -> void:
	var room := get_viewport_rect().size.y - SETTINGS_CHROME
	var content := (_settings_scroll.get_child(0) as Control).get_combined_minimum_size().y
	_settings_scroll.custom_minimum_size.y = minf(content, room)


func _unhandled_input(event: InputEvent) -> void:
	if _settings_page.visible and event.is_action_pressed("ui_cancel"):
		settings_btn.button_pressed = false
		get_viewport().set_input_as_handled()


func _heading(parent: Node, text: String, font_size: int) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", load("res://ui/fonts/Nunito-800.ttf"))
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", ACCENT_ORANGE)
	parent.add_child(lbl)
	return lbl


func _add_check(text: String, on: bool, apply: Callable) -> CheckButton:
	var cb := CheckButton.new()
	cb.text = text
	cb.button_pressed = on
	cb.toggled.connect(apply)
	_settings_box.add_child(cb)
	return cb


func _add_volume_slider(label: String, key: String) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label
	lbl.custom_minimum_size = Vector2(120, 0)
	row.add_child(lbl)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.scrollable = false # the wheel scrolls the list, not the volume
	slider.value = float(Settings.get_value(key))
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Save once the drag ends; apply live while dragging.
	slider.value_changed.connect(func(v: float) -> void: Settings.set_value(key, v, false))
	slider.drag_ended.connect(func(_changed: bool) -> void: Settings.save_settings())
	row.add_child(slider)
	_settings_box.add_child(row)


func _process(delta: float) -> void:
	if _backdrop_pivot != null:
		_backdrop_t += delta
		_backdrop_pivot.rotation.y = deg_to_rad(35.0) + _backdrop_t * 0.06


## Live 3D harbor behind the menu card: same set dressing as the game, golden-hour light,
## slowly orbiting camera.
func _build_backdrop() -> void:
	var container := SubViewportContainer.new()
	container.name = "Backdrop3D"
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(container)
	move_child(container, 1) # just above the flat Bg colour
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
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
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env_node.environment = env
	world.add_child(env_node)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	world.add_child(sun)

	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(160.0, 160.0)
	plane.subdivide_width = 80
	plane.subdivide_depth = 80
	sea.mesh = plane
	var sea_mat := ShaderMaterial.new()
	sea_mat.shader = load("res://shaders/harbor_water.gdshader")
	sea.material_override = sea_mat
	sea.layers = 2
	world.add_child(sea)

	var tod := TimeOfDay.new()
	tod.running = false
	world.add_child(tod)
	tod.setup(sun, env, sea_mat)
	tod.set_time(0.66)

	var set_node := HarborSet.new()
	world.add_child(set_node)
	set_node.build(tod)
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
	var boat := HarborArt.model("watercraft-kit", "boat-fishing-small", 1.15)
	boat.position = Vector3(-3.0, -0.17, 6.2)
	boat.rotation.y = PI * 0.5
	world.add_child(boat)

	# Owner preview standing at the end of the fishing pier (changes with the chosen look)
	_preview_root = Node3D.new()
	_preview_root.position = Vector3(4.2, HarborSet.FINGER_Y, 6.6)
	_preview_root.rotation.y = 0.5
	world.add_child(_preview_root)
	_preview_root.add_child(HarborArt.blob_shadow(0.45, 0.42))
	_refresh_preview()

	_backdrop_pivot = Node3D.new()
	_backdrop_pivot.position = Vector3(1.0, 1.0, 1.5)
	world.add_child(_backdrop_pivot)
	var cam := Camera3D.new()
	cam.fov = 32.0
	cam.position = Vector3(0.0, 13.0, 26.0)
	_backdrop_pivot.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(0.0, 0.0, 0.0), Vector3.UP)
	cam.current = true

	# Soft vignette so the card reads cleanly over the scene
	var bg := get_node_or_null("Bg") as ColorRect
	if bg != null:
		bg.color = Color(0.16, 0.30, 0.36, 1.0)
	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.05, 0.10, 0.14, 0.18)
	add_child(shade)
	move_child(shade, 2)


func _refresh_preview() -> void:
	if _preview_root == null:
		return
	if _preview_model != null:
		_preview_model.queue_free()
	var model_name := "character-worker"
	match selected_look:
		"knit":
			model_name = "character-female-c"
		"captain":
			model_name = "character-male-c"
	_preview_model = HarborArt.model("mini-characters", model_name, 1.75)
	_preview_root.add_child(_preview_model)
	var anim := CharacterAnimator.attach(_preview_model, 7)
	if anim != null:
		anim.set_lod_enabled(false)
		anim.trigger_oneshot("Celebrate", "Idle")
	HarborArt.pop_in(_preview_model)


func _style_card() -> void:
	var title := get_node_or_null("Center/Card/VBox/Title") as Label
	if title != null:
		title.add_theme_font_override("font", load("res://ui/fonts/Nunito-800.ttf"))
		title.add_theme_font_size_override("font_size", 40)
		title.add_theme_color_override("font_color", Color(0.93, 0.42, 0.18))
	var new_btn_node := get_node_or_null("Center/Card/VBox/ActionsRow/NewBtn") as Button
	if new_btn_node != null:
		var normal := StyleBoxFlat.new()
		normal.bg_color = Color(0.93, 0.42, 0.18)
		normal.set_corner_radius_all(10)
		normal.border_width_bottom = 4
		normal.border_color = Color(0.70, 0.27, 0.09)
		normal.content_margin_top = 9.0
		normal.content_margin_bottom = 10.0
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = Color(0.97, 0.50, 0.25)
		new_btn_node.add_theme_stylebox_override("normal", normal)
		new_btn_node.add_theme_stylebox_override("hover", hover)
		new_btn_node.add_theme_stylebox_override("pressed", hover)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			new_btn_node.add_theme_color_override(c, Color.WHITE)
		new_btn_node.add_theme_font_override("font", load("res://ui/fonts/Nunito-800.ttf"))
	var card := get_node_or_null("Center/Card") as PanelContainer
	if card != null:
		card.modulate.a = 0.0
		create_tween().tween_property(card, "modulate:a", 1.0, 0.6).set_delay(0.2)

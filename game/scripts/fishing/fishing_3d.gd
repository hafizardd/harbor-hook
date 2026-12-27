class_name Fishing3D
extends Node3D
## Hands-on 3D fishing (scenes/fishing_3d.tscn): puts the controller, the 3D
## view and the HUD together and maps mouse and keyboard to the controller.
## The harbor scene instances it and calls begin()/end().
##
## Controls: mouse or WASD aims, left click or Space casts, strikes and reels
## (the whole fight is that one button), Tab opens the lure bag and 1-7 select a
## lure, K takes a picture with the fish on the catch card, right click or R winds the lure in at once (or lets the fish go), Esc
## ends the day.

signal session_completed(result: CatchResult)
signal fish_landed(entry: Dictionary)
signal again_requested
signal exit_requested
## A picture with the fish just landed (#110).
signal photo_requested
## Sound cues the harbor's audio plays: name, pitch jitter, volume (dB).
signal sfx_requested(sfx_name: String, jitter: float, volume_db: float)

## Where the angler stands for each spot (harbor coordinates).
const SPOTS := {
	"pier": {
		"angler_pos": Vector3(4.2, 0.8, 6.6), "platform": "pier",
		"origin": Vector3(4.4, 2.6, 8.1), "region": Rect2(-4.0, 10.6, 17.0, 12.4),
		"exclusion_rect": Rect2(1.5, 4.0, 5.5, 5.2),
		"rod_keepout_center": Vector2(4.4, 8.6), "rod_keepout_radius": 2.0,
	},
	"boat": {
		"angler_pos": Vector3(1.0, 0.25, 21.0), "platform": "boat",
		"origin": Vector3(1.2, 2.6, 22.5), "region": Rect2(-8.0, 26.2, 18.0, 11.4),
		"exclusion_rect": Rect2(-1.46, 19.32, 4.92, 4.46),
		"rod_keepout_center": Vector2(1.2, 22.8), "rod_keepout_radius": 2.6,
	},
}
const AIM_TURN_SPEED: float = 1.2 # rad/s
const AIM_DIST_SPEED: float = 7.0 # m/s

var controller: FishingController
var view: FishingView
var hud: FishingHUD
## Where each finished day's play log goes (#31); "" turns logging off.
var play_log_path: String = FishingPlayLog.LOG_PATH
var hud_layer: CanvasLayer
var active: bool = false
var _extra_assists: Dictionary = {}


func _ready() -> void:
	controller = FishingController.new()
	controller.name = "Controller"
	controller.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(controller)
	view = FishingView.new()
	view.name = "View"
	add_child(view)
	hud_layer = CanvasLayer.new()
	hud_layer.name = "FishingHUDLayer"
	hud_layer.layer = 5
	add_child(hud_layer)
	hud = FishingHUD.new()
	hud.name = "FishingHUD"
	hud_layer.add_child(hud)
	hud.setup(controller)
	hud.fish_point = _fish_screen_point
	hud.auto_fish_pressed.connect(func() -> void: controller.auto_fish_rest())
	hud.recall_pressed.connect(func() -> void: controller.recall())
	hud.end_day_pressed.connect(func() -> void:
		var g := _find_guide()
		if g != null and not g.allows_fishing_finish():
			g.nudge()
			return
		controller.finish()
	)
	hud.again_pressed.connect(func() -> void: again_requested.emit())
	hud.photo_pressed.connect(func() -> void: photo_requested.emit())
	hud.return_pressed.connect(func() -> void: exit_requested.emit())
	controller.session_completed.connect(func(r: CatchResult) -> void:
		if play_log_path != "":
			FishingPlayLog.append(controller.play_log.to_dict(), play_log_path)
		session_completed.emit(r))
	controller.fish_landed.connect(func(e: Dictionary) -> void: fish_landed.emit(e))
	controller.fake_nibble.connect(func(_a: FishAgent) -> void: sfx_requested.emit("nibble", 0.1, -8.0))
	controller.fight_event.connect(_on_fight_event)
	_set_active(false)


func _on_fight_event(ev: Dictionary) -> void:
	match str(ev["kind"]):
		"tell":
			sfx_requested.emit("tell", 0.0, -4.0)
		"move":
			if str(ev["move"]) in ["jump", "run"]:
				sfx_requested.emit("splash", 0.1, -3.0)
		"missed":
			sfx_requested.emit("missed", 0.0, -4.0)
		"streak":
			sfx_requested.emit("streak_%d" % clampi(int(ev["level"]), 1, FishFight.STREAK_MAX), 0.0, -7.0)
		"last_stand":
			sfx_requested.emit("splash", 0.0, 2.0)


## The hooked fish on screen, for the HUD's warnings; null when it is off camera.
func _fish_screen_point() -> Variant:
	var cam := view.camera
	if cam == null or not cam.current:
		return null
	var at := view.fish_anchor()
	return null if cam.is_position_behind(at) else cam.unproject_position(at)


## Exact HudIcons (name, tint) pairs FishingHUD requests on first retrieve/fight/result.
## Pre-warming them during loading or begin() eliminates ~140 ms CPU SDF rasterization hitches (#249).
static func warmup_hud_icon_specs() -> Array[Array]:
	var paper := Color(0.99, 0.96, 0.9)
	var driftwood := Color(0.80, 0.70, 0.55)
	var ink_muted := Color(0.337, 0.408, 0.424)
	var gold := Color(1.0, 0.80, 0.30)
	var good_norm := GaugeArc.good_color(false)
	var bad_norm := GaugeArc.bad_color(false)
	var good_cb := GaugeArc.good_color(true)
	var bad_cb := GaugeArc.bad_color(true)
	return [
		["heart", Color(0.95, 0.45, 0.42)],
		["heart", Color(1.0, 0.55, 0.2)],
		["heart", Color(0.95, 0.75, 0.25)],
		["fish", Color(0.38, 0.78, 0.86)],
		["fish", driftwood],
		["fish", gold],
		["fish", good_norm],
		["fish", good_cb],
		["fish", bad_norm],
		["fish", bad_cb],
		["fish", paper],
		["fish", ink_muted],
		["fish", Color(0, 0, 0, 0)],
		["check", Color(0, 0, 0, 0)],
		["check", good_norm],
		["check", good_cb],
		["alert", gold],
		["alert", good_norm],
		["alert", good_cb],
		["alert", bad_norm],
		["alert", bad_cb],
		["close", Color(0, 0, 0, 0)],
		["close", bad_norm],
		["close", bad_cb],
		["close", gold],
		["ring", driftwood],
		["ring", gold],
		["bait", paper],
		["wave", paper],
		["weather_cloudy", paper],
		["clock", paper],
		["camera", Color(0, 0, 0, 0)],
		["bag", paper],
		["bag", Color(0, 0, 0, 0)],
		["star", Color.WHITE],
		["repeat", Color(0, 0, 0, 0)],
	]


## Pre-warms all fishing HUD icon cache entries synchronously (no-op once cached).
static func warmup_hud_icons() -> void:
	for entry: Array in warmup_hud_icon_specs():
		HudIcons.get_icon(str(entry[0]), entry[1] as Color)


## config: everything FishingController.start() takes, plus
## spot ("pier" | "boat"), look (owner model name).
## Set defer_camera = true to stage the 3D angler/boat in-world before a camera swoop.
func begin(config: Dictionary, defer_camera: bool = false) -> void:
	warmup_hud_icons()
	var spot_id := str(config.get("spot", "boat" if str(config.get("mode", "pier")) == "boat" else "pier"))
	var spot: Dictionary = SPOTS.get(spot_id, SPOTS["pier"]).duplicate()
	spot["look"] = config.get("look", "character-worker")
	spot["part_tiers"] = config.get("part_tiers", {})
	var cfg := config.duplicate()
	if not cfg.has("origin"):
		cfg["origin"] = spot["origin"]
	if not cfg.has("region"):
		cfg["region"] = spot["region"]
	if not cfg.has("exclusion_rect") and spot.has("exclusion_rect"):
		cfg["exclusion_rect"] = spot["exclusion_rect"]
	if not cfg.has("rod_keepout_center") and spot.has("rod_keepout_center"):
		cfg["rod_keepout_center"] = spot["rod_keepout_center"]
	if not cfg.has("rod_keepout_radius") and spot.has("rod_keepout_radius"):
		cfg["rod_keepout_radius"] = spot["rod_keepout_radius"]
	cfg["assists"] = _assists_from_settings(cfg.get("assists", {}))
	var colorblind := bool(_setting("assists/colorblind_cues"))
	view.colorblind = colorblind
	hud.colorblind = colorblind
	controller.allow_slow_mo = not HudMotion.is_reduced(self)
	controller.start(cfg)
	_extra_assists = config.get("assists", {})
	var settings := get_node_or_null("/root/Settings")
	if settings != null and not settings.is_connected("changed", _on_setting_changed):
		settings.connect("changed", _on_setting_changed)
	view.setup(controller, spot)
	hud.reset()
	if defer_camera:
		active = false
		visible = true
		hud.visible = false
		controller.process_mode = Node.PROCESS_MODE_DISABLED
		set_process(false)
		set_process_unhandled_input(false)
		view.set_backdrop_visible(false)
		if view.camera != null:
			view.camera.current = false
	else:
		_set_active(true)
		view.make_current()


## Activates fishing with an instant camera cut after the diorama swoop arrives.
func complete_handoff() -> void:
	view.set_backdrop_visible(true)
	_set_active(true)
	view.make_current(true)


## Finishes the session and hides HUD/backdrop while keeping the 3D scene visible
## so the camera can pull smoothly back out to the diorama.
func prepare_exit_handoff() -> Dictionary:
	var snap: Dictionary = {}
	if view != null and view.camera != null:
		snap = {
			"transform": view.camera.global_transform,
			"look": view.get_current_look(),
			"fov": view.camera.fov,
		}
	if controller.is_running():
		controller.finish()
	active = false
	hud.visible = false
	controller.process_mode = Node.PROCESS_MODE_DISABLED
	set_process(false)
	set_process_unhandled_input(false)
	if view != null:
		view.set_backdrop_visible(false)
		if view.camera != null:
			view.camera.current = false
	return snap


func end() -> void:
	if controller.is_running():
		controller.finish()
	_set_active(false)


func _set_active(on: bool) -> void:
	active = on
	visible = on
	hud.visible = on
	controller.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	set_process(on)
	set_process_unhandled_input(on)
	if not on and view.camera != null:
		view.camera.current = false


## Assists toggle live, also mid-fight.
func _on_setting_changed(key: String, _value: Variant) -> void:
	if not key.begins_with("assists/"):
		return
	apply_assists(_assists_from_settings(_extra_assists), bool(_setting("assists/colorblind_cues")))


func apply_assists(assists: Dictionary, colorblind: bool) -> void:
	controller.assists = assists
	view.colorblind = colorblind
	hud.colorblind = colorblind
	var f := controller.fight
	if f != null:
		f.no_snap = bool(assists.get("no_snap", false))
		f.slow_fish = bool(assists.get("slow_fish", false))
		f.wide_band = bool(assists.get("wide_band", false))


## Reads the Settings autoload at runtime (false when it is not loaded).
func _setting(key: String) -> Variant:
	var settings := get_node_or_null("/root/Settings")
	return settings.call("get_value", key) if settings != null else false


func _assists_from_settings(extra: Dictionary) -> Dictionary:
	var out := {
		"auto_strike": bool(_setting("assists/fishing_auto_strike")),
		"slow_fish": bool(_setting("assists/fishing_slow_fight")),
		"wide_band": bool(_setting("assists/fishing_wide_band")),
		"no_snap": bool(_setting("assists/fishing_no_snap")),
		"toggle_reel": bool(_setting("assists/fishing_toggle_reel")),
	}
	out.merge(extra, true)
	return out


func _process(delta: float) -> void:
	var c := controller
	var S := FishingController.State
	var turn := _key_axis(KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT)
	var dist := _key_axis(KEY_S, KEY_W, KEY_DOWN, KEY_UP)
	if c.state == S.READ and (absf(turn) > 0.0 or absf(dist) > 0.0):
		# Looking out to sea (+z), "right" on screen is -x: turn the other way.
		c.nudge_aim(-turn * AIM_TURN_SPEED * delta, dist * AIM_DIST_SPEED * delta)


func _key_axis(neg: Key, pos: Key, neg2: Key, pos2: Key) -> float:
	var v := 0.0
	if Input.is_physical_key_pressed(neg) or Input.is_physical_key_pressed(neg2):
		v -= 1.0
	if Input.is_physical_key_pressed(pos) or Input.is_physical_key_pressed(pos2):
		v += 1.0
	return v


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	var c := controller
	var S := FishingController.State
	if event is InputEventMouseMotion and c.state == S.READ:
		var hit: Variant = _water_point((event as InputEventMouseMotion).position)
		if hit != null:
			c.set_aim_target(hit)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					c.primary_pressed()
				else:
					c.primary_released()
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_RIGHT:
				if mb.pressed and c.recall():
					get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.echo:
			return
		if c.state == S.SUMMARY:
			_summary_key(k)
			return
		match k.physical_keycode:
			KEY_SPACE, KEY_ENTER:
				if k.pressed:
					c.primary_pressed()
				else:
					c.primary_released()
				get_viewport().set_input_as_handled()
			KEY_TAB:
				if k.pressed and c.state in [S.READ, S.CAST, S.RETRIEVE, S.STRIKE]:
					hud.toggle_lure_bag()
					get_viewport().set_input_as_handled()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7:
				if k.pressed and c.select_lure(int(k.physical_keycode - KEY_1)):
					hud.close_lure_bag()
			KEY_ESCAPE:
				if k.pressed and c.is_running():
					var g := _find_guide()
					if g != null and not g.allows_fishing_finish():
						g.nudge()
					else:
						c.finish()
					get_viewport().set_input_as_handled()
			KEY_R:
				if k.pressed and c.recall():
					get_viewport().set_input_as_handled()
			KEY_K:
				if k.pressed and c.state == S.RESULT:
					photo_requested.emit()
					get_viewport().set_input_as_handled()
			KEY_Q:
				if k.pressed and c.is_running():
					c.auto_fish_rest()
					get_viewport().set_input_as_handled()


## Summary card: Space/Enter = fish again (or the next sea day), Esc/Backspace = harbor.
func _summary_key(k: InputEventKey) -> void:
	if not k.pressed:
		return
	match k.physical_keycode:
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			get_viewport().set_input_as_handled()
			if hud.summary_accepts_keys() and hud.has_again():
				again_requested.emit()
		KEY_ESCAPE, KEY_BACKSPACE:
			get_viewport().set_input_as_handled()
			if hud.summary_accepts_keys():
				exit_requested.emit()


func _find_guide() -> HarborGuide:
	var parent := get_parent()
	if parent != null and parent.get_parent() != null:
		var g := parent.get_parent().find_child("HarborGuide", true, false)
		if g is HarborGuide:
			return g as HarborGuide
	return null


## Mouse ray onto the water plane (y = 0); null when it misses.
func _water_point(screen: Vector2) -> Variant:
	var cam := view.camera
	if cam == null or not cam.current:
		return null
	var from := cam.project_ray_origin(screen)
	var dir := cam.project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return null
	var t := -from.y / dir.y
	if t <= 0.0:
		return null
	return from + dir * t

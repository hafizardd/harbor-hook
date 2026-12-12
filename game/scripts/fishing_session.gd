class_name FishingSession
extends Control
## M1 Gray-box Hands-on Fishing Session.
## Self-contained side-view fishing loop: depth band -> cast -> steer past hazards ->
## bite & hook -> reel timing bar (steady/darting/heavy) -> CatchResult.

signal session_completed(result: CatchResult)
signal fish_landed(catch_entry: Dictionary)
signal return_requested

enum Phase {
	AIM_CAST,
	SINKING,
	BITE,
	REELING,
	SUMMARY,
}

const BAND_ORDER: Array[String] = ["shallow", "mid", "deep"]
const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const BAND_Y_RANGE := {
	"shallow": Vector2(0.18, 0.42),
	"mid": Vector2(0.46, 0.70),
	"deep": Vector2(0.74, 0.94),
}

@export var session_duration_sec: float = 65.0
@export var allowed_bands: Array[String] = ["shallow", "mid", "deep"]
@export var season: String = "spring"
@export var location_name: String = "boat"
@export var crew_skill: float = 0.65

var phase: Phase = Phase.AIM_CAST
var selected_band: String = "shallow"
var remaining_sec: float = 65.0

var _db: SpeciesDB
var _rng := RandomNumberGenerator.new()
var _result: CatchResult
var _fish_textures: Dictionary = {}
var _jelly_texture: Texture2D

# Cast state
var _charging_cast: bool = false
var _cast_power: float = 0.0
var _cast_dir: float = 1.0

# Hook & sinking state (normalized 0..1 within playfield)
var _hook_pos: Vector2 = Vector2(0.5, 0.14)
var _target_depth_y: float = 0.30
var _sink_speed: float = 0.17
var _steer_speed: float = 0.58
var _mouse_steer_active: bool = false
var _mouse_target_x: float = 0.5

# Entities in water (normalized 0..1)
var _swimmers: Array[Dictionary] = []
var _hazards: Array[Dictionary] = []

# Bite & reel state
var _hooked_fish: Dictionary = {}
var _bite_timer: float = 0.0
var _bite_window: float = 1.25
var _reel_marker: float = 0.5
var _reel_vel: float = 0.0
var _zone_center: float = 0.5
var _zone_half: float = 0.14
var _zone_target: float = 0.5
var _zone_pattern_t: float = 0.0
var _catch_progress: float = 0.0
var _line_strain: float = 0.0
var _in_zone_time: float = 0.0
var _total_reel_time: float = 0.0
var _holding_action: bool = false

# Feedback banner
var _banner_text: String = ""
var _banner_color: Color = Color(0.98, 0.96, 0.92)
var _banner_timer: float = 0.0

# UI references
@onready var playfield: Control = $Playfield
@onready var band_shallow_btn: Button = $TopHUD/LeftBox/ShallowBtn
@onready var band_mid_btn: Button = $TopHUD/LeftBox/MidBtn
@onready var band_deep_btn: Button = $TopHUD/LeftBox/DeepBtn
@onready var timer_label: Label = $TopHUD/RightBox/StatsPanel/StatsHBox/TimerLabel
@onready var catch_label: Label = $TopHUD/RightBox/StatsPanel/StatsHBox/CatchLabel
@onready var auto_btn: Button = $TopHUD/RightBox/AutoFishBtn
@onready var finish_btn: Button = $TopHUD/RightBox/FinishBtn
@onready var help_label: Label = $BottomHint/HintLabel
@onready var summary_panel: PanelContainer = $SummaryModal
@onready var summary_body: Label = $SummaryModal/VBox/SummaryBody
@onready var again_btn: Button = $SummaryModal/VBox/Buttons/AgainBtn
@onready var return_btn: Button = $SummaryModal/VBox/Buttons/ReturnBtn


func _ready() -> void:
	_db = SpeciesDB.new()
	_rng.randomize()
	_load_sprites()
	_wire_buttons()
	start_session({
		"allowed_bands": allowed_bands,
		"season": season,
		"location": location_name,
		"duration": session_duration_sec,
		"crew_skill": crew_skill,
	})


func _load_sprites() -> void:
	for sp in _db.all_species():
		var path := str(sp.get("sprite", ""))
		if path != "" and ResourceLoader.exists(path):
			_fish_textures[str(sp["id"])] = load(path) as Texture2D
	if ResourceLoader.exists("res://assets/fish/jellyfish.png"):
		_jelly_texture = load("res://assets/fish/jellyfish.png") as Texture2D


func _wire_buttons() -> void:
	band_shallow_btn.pressed.connect(func() -> void: select_band("shallow"))
	band_mid_btn.pressed.connect(func() -> void: select_band("mid"))
	band_deep_btn.pressed.connect(func() -> void: select_band("deep"))
	auto_btn.pressed.connect(func() -> void: trigger_auto_fish())
	finish_btn.pressed.connect(func() -> void: finish_session())
	again_btn.pressed.connect(func() -> void: start_session({
		"allowed_bands": allowed_bands,
		"season": season,
		"location": location_name,
		"duration": session_duration_sec,
		"crew_skill": crew_skill,
	}))
	return_btn.pressed.connect(func() -> void: return_requested.emit())
	playfield.draw.connect(_draw_playfield)


func start_session(config: Dictionary = {}) -> void:
	var raw_bands: Array = config.get("allowed_bands", ["shallow", "mid", "deep"])
	var next_bands: Array[String] = []
	for b in raw_bands:
		next_bands.append(str(b))
	if next_bands.is_empty():
		next_bands.append("shallow")
	allowed_bands = next_bands
	season = str(config.get("season", "spring"))
	location_name = str(config.get("location", "boat"))
	session_duration_sec = float(config.get("duration", 65.0))
	crew_skill = float(config.get("crew_skill", 0.65))
	if config.has("seed"):
		_rng.seed = int(config["seed"])

	remaining_sec = session_duration_sec
	_result = CatchResult.new()
	_result.location = location_name
	_result.season = season

	selected_band = allowed_bands[0]
	phase = Phase.AIM_CAST
	_charging_cast = false
	_holding_action = false
	_cast_power = 0.0
	_banner_text = ""
	_banner_timer = 0.0
	summary_panel.visible = false

	_spawn_water_life()
	_refresh_band_buttons()
	_refresh_hud()
	playfield.queue_redraw()


func select_band(band: String) -> bool:
	if not allowed_bands.has(band):
		return false
	if phase != Phase.AIM_CAST:
		return false
	selected_band = band
	_refresh_band_buttons()
	_refresh_hud()
	return true


func get_result() -> CatchResult:
	return _result


func _unhandled_input(event: InputEvent) -> void:
	if not visible or phase == Phase.SUMMARY:
		return

	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_1:
				select_band("shallow")
				return
			elif ke.keycode == KEY_2:
				select_band("mid")
				return
			elif ke.keycode == KEY_3:
				select_band("deep")
				return
			elif ke.keycode == KEY_SPACE:
				_on_primary_pressed()
				return
		elif not ke.pressed and ke.keycode == KEY_SPACE:
			_on_primary_released()
			return

	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			# Ignore clicks on top HUD buttons
			if mb.position.y < 76.0:
				return
			if mb.pressed:
				_on_primary_pressed()
			else:
				_on_primary_released()
	elif event is InputEventMouseMotion and phase == Phase.SINKING:
		var rect := playfield.get_global_rect()
		if rect.size.x > 1.0:
			_mouse_steer_active = true
			_mouse_target_x = clampf((event.position.x - rect.position.x) / rect.size.x, 0.08, 0.92)


func _on_primary_pressed() -> void:
	_holding_action = true
	match phase:
		Phase.AIM_CAST:
			_charging_cast = true
			_cast_power = 0.08
			_cast_dir = 1.0
		Phase.BITE:
			_hook_fish_success()
		Phase.REELING:
			pass


func _on_primary_released() -> void:
	_holding_action = false
	if phase == Phase.AIM_CAST and _charging_cast:
		_charging_cast = false
		begin_cast(_cast_power)


func begin_cast(power: float = 0.65) -> void:
	if phase != Phase.AIM_CAST:
		return
	var p := clampf(power, 0.1, 1.0)
	_result.bait_used += 1
	var band_range: Vector2 = BAND_Y_RANGE.get(selected_band, Vector2(0.18, 0.42))
	_target_depth_y = lerpf(band_range.x + 0.03, band_range.y - 0.03, p)
	_hook_pos = Vector2(lerpf(0.24, 0.76, p), 0.14)
	_mouse_steer_active = false
	phase = Phase.SINKING
	_refresh_hud()


func _process(delta: float) -> void:
	if not visible or phase == Phase.SUMMARY:
		return

	remaining_sec = maxf(0.0, remaining_sec - delta)
	_result.duration_sec = session_duration_sec - remaining_sec
	if _banner_timer > 0.0:
		_banner_timer = maxf(0.0, _banner_timer - delta)

	_update_water_life(delta)

	match phase:
		Phase.AIM_CAST:
			if _charging_cast:
				_cast_power += _cast_dir * delta * 1.15
				if _cast_power >= 1.0:
					_cast_power = 1.0
					_cast_dir = -1.0
				elif _cast_power <= 0.1:
					_cast_power = 0.1
					_cast_dir = 1.0
		Phase.SINKING:
			_step_sinking(delta)
		Phase.BITE:
			_bite_timer -= delta
			if _bite_timer <= 0.0:
				_result.lost_fish += 1
				_show_banner("Too slow — fish slipped away!", Color(0.95, 0.68, 0.25))
				phase = Phase.AIM_CAST
		Phase.REELING:
			_step_reeling(delta)

	if remaining_sec <= 0.0 and phase != Phase.SUMMARY:
		finish_session()

	_refresh_hud()
	playfield.queue_redraw()


func _step_sinking(delta: float) -> void:
	var steer_axis := Input.get_axis("cam_pan_left", "cam_pan_right")
	if absf(steer_axis) > 0.05:
		_mouse_steer_active = false
		_hook_pos.x = clampf(_hook_pos.x + steer_axis * _steer_speed * delta, 0.08, 0.92)
	elif _mouse_steer_active:
		_hook_pos.x = lerpf(_hook_pos.x, _mouse_target_x, 1.0 - exp(-9.0 * delta))

	_hook_pos.y = minf(_hook_pos.y + _sink_speed * delta, _target_depth_y)

	# Check hazard collisions (jellyfish & kelp snags)
	for hz in _hazards:
		var pos: Vector2 = hz["pos"]
		var rad: float = float(hz["radius"])
		if _hook_pos.distance_to(pos) <= rad:
			_on_hazard_hit(str(hz["kind"]))
			return

	# Check if a fish in the selected band is close to the hook, or hook reached target depth
	var band_range: Vector2 = BAND_Y_RANGE.get(selected_band, Vector2(0.18, 0.42))
	if _hook_pos.y >= band_range.x - 0.02:
		for sw in _swimmers:
			if str(sw["band"]) == selected_band and _hook_pos.distance_to(sw["pos"]) < 0.075:
				_trigger_bite(sw["species"])
				return

	if _hook_pos.y >= _target_depth_y - 0.002:
		# Pick a fish from the selected band
		var candidates := _db.filter(selected_band, season, true)
		if candidates.is_empty():
			candidates = _db.filter(selected_band, "", true)
		var picked: Dictionary = candidates[_rng.randi() % candidates.size()] if not candidates.is_empty() else _db.all_species()[0]
		_trigger_bite(picked)


func _on_hazard_hit(kind: String) -> void:
	_result.line_snaps += 1
	var msg := "Stung by moon jellyfish — line snapped!" if kind == "jellyfish" else "Snagged on kelp — line snapped!"
	_show_banner(msg, Color(0.92, 0.34, 0.30))
	phase = Phase.AIM_CAST
	_holding_action = false


func _trigger_bite(species: Dictionary) -> void:
	_hooked_fish = species
	var diff := float(species.get("difficulty", 0.35))
	_bite_window = lerpf(1.35, 0.85, diff)
	_bite_timer = _bite_window
	phase = Phase.BITE
	_show_banner("BITE! Click or press SPACE to hook!", Color(0.99, 0.82, 0.25))


func _hook_fish_success() -> void:
	var diff := float(_hooked_fish.get("difficulty", 0.35))
	_reel_marker = 0.5
	_reel_vel = 0.0
	_zone_center = 0.5
	_zone_target = 0.5
	_zone_half = lerpf(0.17, 0.10, diff)
	_zone_pattern_t = 0.0
	_catch_progress = 0.20
	_line_strain = 0.0
	_in_zone_time = 0.0
	_total_reel_time = 0.0
	phase = Phase.REELING
	_show_banner("Hooked %s! Keep marker in the green zone!" % str(_hooked_fish.get("name", "fish")), Color(0.42, 0.90, 0.65))


func _step_reeling(delta: float) -> void:
	_total_reel_time += delta
	_zone_pattern_t += delta
	var pattern := str(_hooked_fish.get("fight_pattern", "steady"))
	var diff := float(_hooked_fish.get("difficulty", 0.4))

	# Move safe zone based on fight pattern
	match pattern:
		"steady":
			_zone_center = 0.5 + sin(_zone_pattern_t * (1.8 + diff)) * 0.28
		"darting":
			if fmod(_zone_pattern_t, 0.72) < delta:
				_zone_target = _rng.randf_range(0.18, 0.82)
			_zone_center = lerpf(_zone_center, _zone_target, 1.0 - exp(-6.5 * delta))
		"heavy":
			var surge := sin(_zone_pattern_t * 1.1) * 0.32 + sin(_zone_pattern_t * 3.4) * 0.11
			_zone_center = clampf(0.5 + surge, 0.16, 0.84)

	# Player controls reel marker (hold = rise, release = fall)
	var accel := 2.35 if _holding_action else -2.10
	_reel_vel = clampf(_reel_vel + accel * delta, -1.15, 1.15)
	_reel_marker += _reel_vel * delta
	if _reel_marker < 0.05:
		_reel_marker = 0.05
		_reel_vel = maxf(0.0, _reel_vel)
	elif _reel_marker > 0.95:
		_reel_marker = 0.95
		_reel_vel = minf(0.0, _reel_vel)

	var in_zone := absf(_reel_marker - _zone_center) <= _zone_half
	if in_zone:
		_in_zone_time += delta
		_catch_progress = minf(1.0, _catch_progress + delta * lerpf(0.36, 0.24, diff))
		_line_strain = maxf(0.0, _line_strain - delta * 0.32)
	else:
		_catch_progress = maxf(0.0, _catch_progress - delta * 0.14)
		_line_strain = minf(1.0, _line_strain + delta * lerpf(0.24, 0.38, diff))

	if _line_strain >= 1.0:
		_result.line_snaps += 1
		_result.lost_fish += 1
		_show_banner("Line snapped! %s got away." % str(_hooked_fish.get("name", "Fish")), Color(0.92, 0.34, 0.30))
		phase = Phase.AIM_CAST
		_holding_action = false
	elif _catch_progress >= 1.0:
		var accuracy := _in_zone_time / maxf(_total_reel_time, 0.01)
		var entry := _result.add_catch(_hooked_fish, accuracy, true, _rng)
		fish_landed.emit(entry)
		_show_banner("Landed %s (%.2f kg) — Grade %s!" % [entry["species_name"], entry["weight_kg"], entry["grade"]], Color(0.30, 0.86, 0.56))
		phase = Phase.AIM_CAST
		_holding_action = false


func trigger_auto_fish() -> void:
	if phase == Phase.SUMMARY:
		return
	var expected_count := maxi(1, int(floor((remaining_sec / 16.0) * (0.65 + crew_skill * 0.65))))
	var pool: Array[Dictionary] = []
	for band in allowed_bands:
		for sp in _db.filter(band, season, false):
			pool.append(sp)
	if pool.is_empty():
		pool = _db.filter("", "", false)

	for _i in range(expected_count):
		var sp: Dictionary = pool[_rng.randi() % pool.size()]
		_result.bait_used += 1
		_result.add_catch(sp, clampf(crew_skill * 0.85, 0.35, 0.72), false, _rng)

	_result.auto_fished = true
	remaining_sec = 0.0
	finish_session()


func finish_session() -> void:
	if phase == Phase.SUMMARY:
		return
	phase = Phase.SUMMARY
	_charging_cast = false
	_holding_action = false
	summary_body.text = "%s\nBait used: %d  |  Line snaps: %d  |  Lost bites: %d" % [
		_result.summary_text(),
		_result.bait_used,
		_result.line_snaps,
		_result.lost_fish,
	]
	summary_panel.visible = true
	_refresh_hud()
	session_completed.emit(_result)


func _spawn_water_life() -> void:
	_swimmers.clear()
	_hazards.clear()

	# Spawn swimming fish across unlocked bands
	for band in allowed_bands:
		var pool := _db.filter(band, season, true)
		if pool.is_empty():
			pool = _db.filter(band, "", true)
		if pool.is_empty():
			continue
		var y_range: Vector2 = BAND_Y_RANGE[band]
		for i in range(3):
			var sp: Dictionary = pool[i % pool.size()]
			var dir := 1.0 if _rng.randf() > 0.5 else -1.0
			_swimmers.append({
				"species": sp,
				"band": band,
				"pos": Vector2(_rng.randf_range(0.12, 0.88), _rng.randf_range(y_range.x + 0.03, y_range.y - 0.03)),
				"speed": dir * _rng.randf_range(0.06, 0.14),
			})

	# Spawn 2 hazard types: drifting moon jellyfish (mid/deep) + swaying kelp snags
	if allowed_bands.has("mid"):
		_hazards.append({"kind": "jellyfish", "pos": Vector2(0.32, 0.54), "speed": 0.055, "radius": 0.042})
		_hazards.append({"kind": "snag", "pos": Vector2(0.72, 0.66), "speed": 0.0, "radius": 0.040})
	if allowed_bands.has("deep"):
		_hazards.append({"kind": "jellyfish", "pos": Vector2(0.66, 0.80), "speed": -0.065, "radius": 0.044})
		_hazards.append({"kind": "snag", "pos": Vector2(0.28, 0.88), "speed": 0.0, "radius": 0.042})
	if allowed_bands.size() == 1:
		# Pier shallow still has one gentle snag to teach steering
		_hazards.append({"kind": "snag", "pos": Vector2(0.60, 0.36), "speed": 0.0, "radius": 0.036})


func _update_water_life(delta: float) -> void:
	for sw in _swimmers:
		var pos: Vector2 = sw["pos"]
		var spd: float = float(sw["speed"])
		pos.x += spd * delta
		if pos.x > 0.96:
			pos.x = 0.04
		elif pos.x < 0.04:
			pos.x = 0.96
		sw["pos"] = pos

	for hz in _hazards:
		var spd: float = float(hz["speed"])
		if absf(spd) > 0.001:
			var pos: Vector2 = hz["pos"]
			pos.x += spd * delta
			if pos.x > 0.92 or pos.x < 0.08:
				hz["speed"] = -spd
				pos.x = clampf(pos.x, 0.08, 0.92)
			hz["pos"] = pos


func _refresh_band_buttons() -> void:
	var btns := {"shallow": band_shallow_btn, "mid": band_mid_btn, "deep": band_deep_btn}
	for b in BAND_ORDER:
		var btn: Button = btns[b]
		btn.disabled = not allowed_bands.has(b)
		btn.button_pressed = (selected_band == b)


func _refresh_hud() -> void:
	timer_label.text = "Time: %ds" % int(ceil(remaining_sec))
	catch_label.text = "Catch: %d (%.2f kg)" % [_result.catches.size(), _result.total_weight_kg()]
	match phase:
		Phase.AIM_CAST:
			help_label.text = "1/2/3: Choose depth (%s)  |  Hold Click or SPACE to cast" % selected_band.capitalize()
		Phase.SINKING:
			help_label.text = "Move mouse or A/D to steer past jellyfish & kelp snags"
		Phase.BITE:
			help_label.text = "BITE! Click or press SPACE now to hook!"
		Phase.REELING:
			help_label.text = "Hold/Release Click or SPACE to keep marker inside the green safe zone (%s)" % str(_hooked_fish.get("fight_pattern", "steady"))
		Phase.SUMMARY:
			help_label.text = "Session complete."


func _show_banner(text: String, color: Color) -> void:
	_banner_text = text
	_banner_color = color
	_banner_timer = 2.6


func _draw_playfield() -> void:
	var sz := playfield.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return
	var t := float(Time.get_ticks_msec()) * 0.001
	var surf_y := sz.y * 0.14

	# --- Sky: warm gradient, distant headland with pines + lighthouse ---
	_grad_rect(Rect2(0, 0, sz.x, surf_y), Color(0.62, 0.78, 0.86), Color(0.95, 0.88, 0.76))
	playfield.draw_circle(Vector2(sz.x * 0.82, surf_y * 0.42), surf_y * 0.22, Color(1.0, 0.92, 0.70, 0.9))
	var hill := PackedVector2Array([Vector2(sz.x * 0.38, surf_y), Vector2(sz.x * 0.46, surf_y * 0.62), Vector2(sz.x * 0.58, surf_y * 0.5),
		Vector2(sz.x * 0.70, surf_y * 0.66), Vector2(sz.x * 0.76, surf_y)])
	playfield.draw_colored_polygon(hill, Color(0.36, 0.50, 0.46))
	for k in range(6):
		var px := sz.x * (0.45 + float(k) * 0.045)
		var base_y := surf_y * (0.62 + absf(sin(float(k) * 1.7)) * 0.08)
		var h := surf_y * (0.26 + 0.08 * sin(float(k) * 2.3))
		playfield.draw_colored_polygon(PackedVector2Array([Vector2(px - h * 0.32, base_y), Vector2(px, base_y - h), Vector2(px + h * 0.32, base_y)]), Color(0.22, 0.38, 0.36))
	var lhx := sz.x * 0.72
	playfield.draw_rect(Rect2(lhx - 6, surf_y * 0.28, 12, surf_y * 0.42), Color(0.96, 0.94, 0.88))
	playfield.draw_rect(Rect2(lhx - 6, surf_y * 0.40, 12, surf_y * 0.08), Color(0.78, 0.26, 0.20))
	playfield.draw_rect(Rect2(lhx - 6, surf_y * 0.56, 12, surf_y * 0.08), Color(0.78, 0.26, 0.20))
	playfield.draw_rect(Rect2(lhx - 8, surf_y * 0.22, 16, surf_y * 0.07), Color(0.78, 0.26, 0.20))

	# --- Water column: smooth gradient through the three depth bands (fully opaque) ---
	_grad_rect(Rect2(0, surf_y, sz.x, sz.y * 0.30), Color(0.30, 0.66, 0.70), Color(0.18, 0.50, 0.58))
	_grad_rect(Rect2(0, sz.y * 0.44, sz.x, sz.y * 0.28), Color(0.15, 0.44, 0.54), Color(0.09, 0.30, 0.42))
	_grad_rect(Rect2(0, sz.y * 0.72, sz.x, sz.y * 0.28 + 1.0), Color(0.07, 0.25, 0.37), Color(0.04, 0.14, 0.24))

	# Light shafts in the shallows
	for k in range(5):
		var x0 := fposmod(sz.x * (0.12 + float(k) * 0.21) + sin(t * 0.3 + float(k)) * 30.0, sz.x)
		var w := 40.0 + 18.0 * sin(t * 0.5 + float(k) * 1.3)
		var a := 0.06 + 0.03 * sin(t * 0.7 + float(k))
		var ray_top := Color(0.9, 1.0, 0.95, a)
		var ray_bot := Color(0.9, 1.0, 0.95, 0.0)
		playfield.draw_polygon(PackedVector2Array([Vector2(x0, surf_y), Vector2(x0 + w, surf_y),
			Vector2(x0 + w * 2.4 + 60.0, sz.y * 0.66), Vector2(x0 + 60.0, sz.y * 0.66)]),
			PackedColorArray([ray_top, ray_top, ray_bot, ray_bot]))

	# Highlight selected target depth band subtly
	var sel_range: Vector2 = BAND_Y_RANGE.get(selected_band, Vector2(0.18, 0.42))
	playfield.draw_rect(Rect2(0, sz.y * sel_range.x, sz.x, sz.y * (sel_range.y - sel_range.x)), Color(1.0, 0.95, 0.80, 0.06))

	# Band dividers (soft dashed)
	for yy in [sz.y * 0.44, sz.y * 0.72]:
		var x := 0.0
		while x < sz.x:
			playfield.draw_line(Vector2(x, yy), Vector2(x + 14.0, yy), Color(0.85, 0.95, 1.0, 0.22), 2.0)
			x += 26.0

	# Seabed: sand dunes, rocks, swaying kelp
	var bed := PackedVector2Array()
	var steps := 48
	for i in range(steps + 1):
		var x := sz.x * float(i) / float(steps)
		bed.append(Vector2(x, sz.y * 0.95 + sin(float(i) * 0.7) * 6.0 + sin(float(i) * 0.23) * 10.0))
	bed.append(Vector2(sz.x, sz.y))
	bed.append(Vector2(0, sz.y))
	playfield.draw_colored_polygon(bed, Color(0.36, 0.34, 0.28))
	for k in range(7):
		var rx := sz.x * (0.06 + float(k) * 0.15)
		playfield.draw_circle(Vector2(rx, sz.y * 0.955), 10.0 + float(k % 3) * 5.0, Color(0.24, 0.27, 0.27))
	for k in range(9):
		var kx := sz.x * (0.04 + float(k) * 0.115)
		_draw_kelp(Vector2(kx, sz.y * 0.96), sz.y * (0.12 + 0.05 * float(k % 3)), t + float(k) * 0.8, Color(0.16, 0.40, 0.28, 0.9), 5.0)

	# Rising bubbles
	for k in range(14):
		var bx := sz.x * fposmod(float(k) * 0.137 + 0.05, 1.0) + sin(t * 1.6 + float(k)) * 6.0
		var by := sz.y - fposmod(t * (30.0 + float(k % 4) * 12.0) + float(k) * 97.0, sz.y - surf_y)
		playfield.draw_arc(Vector2(bx, by), 2.5 + float(k % 3), 0.0, TAU, 10, Color(0.85, 0.97, 1.0, 0.45), 1.2)

	# Surface: rolling wave crest + foam line
	var crest := PackedVector2Array()
	for i in range(65):
		var x := sz.x * float(i) / 64.0
		crest.append(Vector2(x, surf_y + sin(x * 0.02 + t * 1.6) * 3.0 + sin(x * 0.051 - t * 1.1) * 2.0))
	var crest_fill := crest.duplicate()
	crest_fill.append(Vector2(sz.x, surf_y + 14.0))
	crest_fill.append(Vector2(0, surf_y + 14.0))
	playfield.draw_colored_polygon(crest_fill, Color(0.42, 0.76, 0.78))
	playfield.draw_polyline(crest, Color(0.94, 0.99, 1.0, 0.95), 3.0, true)

	# Depth tags at the left edge (readable chips)
	var font := HEADING_FONT
	for band_spec in [["shallow", "Shallow  0–2 m", 0.30], ["mid", "Mid  2–4 m", 0.57], ["deep", "Deep  4–6 m", 0.83]]:
		var by := sz.y * float(band_spec[2]) - 13.0
		var active := selected_band == str(band_spec[0])
		var locked := not allowed_bands.has(str(band_spec[0]))
		var chip := Rect2(14, by, 132, 26)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.99, 0.96, 0.90, 0.92) if active else Color(0.05, 0.12, 0.18, 0.55)
		sb.set_corner_radius_all(13)
		playfield.draw_style_box(sb, chip)
		var txt_col := Color(0.11, 0.17, 0.19) if active else Color(0.86, 0.94, 0.96, 0.4 if locked else 0.9)
		playfield.draw_string(font, chip.position + Vector2(12, 18), str(band_spec[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, txt_col)

	# Pier with posts going into the water, plus the angler
	var pier_w := sz.x * 0.24
	for k in range(4):
		var px := 12.0 + float(k) * (pier_w - 24.0) / 3.0
		playfield.draw_rect(Rect2(px, surf_y - 20, 12, sz.y * 0.12), Color(0.26, 0.19, 0.14))
	playfield.draw_rect(Rect2(0, surf_y - 26, pier_w, 12), Color(0.55, 0.40, 0.28))
	playfield.draw_rect(Rect2(0, surf_y - 15, pier_w, 4), Color(0.36, 0.25, 0.18))
	var ax := sz.x * 0.17
	var ay := surf_y - 26.0
	playfield.draw_rect(Rect2(ax - 9, ay - 30, 18, 30), Color(0.95, 0.72, 0.18))
	playfield.draw_circle(Vector2(ax, ay - 38), 9.0, Color(0.96, 0.80, 0.66))
	playfield.draw_rect(Rect2(ax - 12, ay - 50, 24, 6), Color(0.95, 0.72, 0.18))
	playfield.draw_line(Vector2(ax + 6, ay - 22), Vector2(sz.x * 0.22, surf_y - 38.0), Color(0.30, 0.20, 0.13), 3.0)

	# Hazards: drifting jellyfish + kelp snag thickets
	for hz in _hazards:
		var p := Vector2(hz["pos"].x * sz.x, hz["pos"].y * sz.y)
		var r := float(hz["radius"]) * minf(sz.x, sz.y)
		if str(hz["kind"]) == "jellyfish":
			var pulse := 1.0 + 0.08 * sin(t * 3.0 + p.x)
			if _jelly_texture != null:
				playfield.draw_texture_rect(_jelly_texture, Rect2(p - Vector2(r * 1.4, r * 1.1) * pulse, Vector2(r * 2.8, r * 2.2) * pulse), false)
			else:
				playfield.draw_circle(p, r, Color(0.90, 0.56, 0.84, 0.85))
		else:
			var root := Vector2(p.x, p.y + r * 1.3)
			for k in range(5):
				var off := Vector2((float(k) - 2.0) * r * 0.35, 0.0)
				_draw_kelp(root + off, r * (2.2 + 0.4 * float(k % 2)), t * 1.3 + float(k), Color(0.20, 0.48, 0.30, 0.95), 4.0)
			playfield.draw_circle(root, r * 0.55, Color(0.18, 0.22, 0.22))
			playfield.draw_arc(p, r * 1.5, 0.0, TAU, 24, Color(0.95, 0.45, 0.30, 0.35 + 0.15 * sin(t * 4.0)), 2.0)

	# Draw swimming fish
	for sw in _swimmers:
		var sp: Dictionary = sw["species"]
		var p := Vector2(sw["pos"].x * sz.x, sw["pos"].y * sz.y)
		var tex: Texture2D = _fish_textures.get(str(sp["id"]), null)
		var w := 64.0
		var h := 38.0
		if tex != null:
			var flip := float(sw["speed"]) < 0.0
			var rect := Rect2(p - Vector2(w * 0.5, h * 0.5), Vector2(w, h))
			if flip:
				rect = Rect2(Vector2(p.x + w * 0.5, p.y - h * 0.5), Vector2(-w, h))
			playfield.draw_texture_rect(tex, rect, false)
		else:
			playfield.draw_circle(p, 14.0, Color.html(str(sp.get("color", "#88c0d0"))))

	# Draw fishing line & hook when sinking, biting, or reeling
	var rod_tip := Vector2(sz.x * 0.22, surf_y - 38.0)
	if phase in [Phase.SINKING, Phase.BITE, Phase.REELING]:
		var hp := Vector2(_hook_pos.x * sz.x, _hook_pos.y * sz.y)
		playfield.draw_line(rod_tip, hp, Color(0.96, 0.96, 0.92, 0.88), 2.0)
		var hook_col := Color(0.99, 0.82, 0.25) if phase == Phase.BITE else Color(0.95, 0.40, 0.17)
		playfield.draw_circle(hp, 8.0, hook_col)
		if phase == Phase.BITE:
			playfield.draw_arc(hp, 24.0 + sin(Time.get_ticks_msec() * 0.02) * 5.0, 0.0, TAU, 24, Color(1.0, 0.86, 0.28), 3.5)

	# Draw cast power bar when charging
	if phase == Phase.AIM_CAST and _charging_cast:
		var bar_rect := Rect2(sz.x * 0.5 - 140, sz.y * 0.24, 280, 22)
		playfield.draw_rect(bar_rect, Color(0.08, 0.16, 0.20, 0.88))
		playfield.draw_rect(Rect2(bar_rect.position + Vector2(3, 3), Vector2((bar_rect.size.x - 6) * _cast_power, bar_rect.size.y - 6)), Color(0.95, 0.40, 0.17))

	# Draw Reel timing bar on right side during REELING
	if phase == Phase.REELING:
		var track := Rect2(sz.x - 92.0, sz.y * 0.20, 34.0, sz.y * 0.58)
		playfield.draw_rect(track, Color(0.07, 0.14, 0.18, 0.92))
		# Safe zone (y inverted so 1.0 is top)
		var z_top := track.position.y + (1.0 - minf(1.0, _zone_center + _zone_half)) * track.size.y
		var z_bot := track.position.y + (1.0 - maxf(0.0, _zone_center - _zone_half)) * track.size.y
		playfield.draw_rect(Rect2(track.position.x + 3, z_top, track.size.x - 6, maxf(8.0, z_bot - z_top)), Color(0.22, 0.74, 0.48, 0.88))
		# Player marker
		var my := track.position.y + (1.0 - _reel_marker) * track.size.y
		playfield.draw_rect(Rect2(track.position.x - 4, my - 5, track.size.x + 8, 10), Color(0.99, 0.96, 0.88))

		# Catch progress bar beside track
		var prog := Rect2(sz.x - 46.0, track.position.y, 14.0, track.size.y)
		playfield.draw_rect(prog, Color(0.07, 0.14, 0.18, 0.85))
		var fill_h := prog.size.y * _catch_progress
		playfield.draw_rect(Rect2(prog.position.x + 2, prog.end.y - fill_h, prog.size.x - 4, fill_h), Color(0.95, 0.72, 0.18))

		# Strain indicator (red bar on left of track)
		var strain := Rect2(sz.x - 110.0, track.position.y, 10.0, track.size.y)
		playfield.draw_rect(strain, Color(0.07, 0.14, 0.18, 0.75))
		var sh := strain.size.y * _line_strain
		playfield.draw_rect(Rect2(strain.position.x + 1, strain.end.y - sh, strain.size.x - 2, sh), Color(0.88, 0.28, 0.24))

	# Draw transient banner
	if _banner_timer > 0.0 and _banner_text != "":
		var b_rect := Rect2(sz.x * 0.5 - 250, sz.y * 0.18, 500, 42)
		var bsb := StyleBoxFlat.new()
		bsb.bg_color = Color(0.07, 0.15, 0.19, 0.9)
		bsb.set_corner_radius_all(21)
		bsb.shadow_color = Color(0, 0, 0, 0.3)
		bsb.shadow_size = 8
		playfield.draw_style_box(bsb, b_rect)
		playfield.draw_string(HEADING_FONT, Vector2(b_rect.position.x + 16, b_rect.position.y + 28), _banner_text, HORIZONTAL_ALIGNMENT_CENTER, b_rect.size.x - 32, 17, _banner_color)


func _grad_rect(r: Rect2, top: Color, bottom: Color) -> void:
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	playfield.draw_polygon(pts, PackedColorArray([top, top, bottom, bottom]))


func _draw_kelp(root: Vector2, height: float, phase_t: float, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	var segs := 8
	for i in range(segs + 1):
		var f := float(i) / float(segs)
		var sway := sin(phase_t * 1.2 + f * 2.6) * 10.0 * f
		pts.append(root + Vector2(sway, -height * f))
	playfield.draw_polyline(pts, col, width, true)
	for i in range(2, segs, 2):
		var f := float(i) / float(segs)
		var leaf_dir := Vector2(1.0 if i % 4 == 0 else -1.0, -0.6).normalized()
		playfield.draw_line(pts[i], pts[i] + leaf_dir * width * 2.6, col, width * 0.8, true)

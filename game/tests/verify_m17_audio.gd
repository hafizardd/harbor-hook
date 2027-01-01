extends SceneTree
## Headless M17 Adaptive Music, Credits, Ambience & Sampled SFX verification (#101, #102, #103).
## Run: godot_console --headless --path game -s res://tests/verify_m17_audio.gd

const MAX_MUSIC_DEMO_BYTES := 8 * 1024 * 1024 # 8 MB budget (PLAN §14.4, #102)
const EXPECTED_BUSES: Array[String] = ["Master", "Music", "Ambience", "SFX", "UI"]
const EXPECTED_STATES: Array[String] = [
	"menu", "harbor_day", "harbor_night", "fishing_calm", "fishing_fight", "fishing_legendary",
	"festival", "festival_spring", "festival_summer", "festival_winter", "storm", "story", "ending", "cooking",
]
const EXPECTED_STINGERS: Array[String] = [
	"first_catch", "record", "legendary", "quest_complete", "chapter_complete", "level_up", "dish_done", "dish_rough",
]
const EXPECTED_AMBIENCE: Array[String] = [
	"waves", "gulls", "rain", "wind", "town_chatter", "rope_creak",
]
const EXPECTED_SAMPLED_SFX: Array[String] = [
	"reel_click", "splash", "net", "gaff", "crowd", "gull_squawk", "hammer",
]

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	_test_audio_buses_and_settings()
	await _test_music_autoload()
	_test_music_files_budget_and_credits()
	await _test_ambience_and_sampled_sfx()
	await _test_scene_music_state_wiring()
	root.get_node("App").call("clear_caches")
	await _frames(2)
	_finish()


# --- #101: Audio buses and Settings persistence ---

func _test_audio_buses_and_settings() -> void:
	var settings := root.get_node("Settings")
	_assert(settings != null, "Settings autoload exists")
	for bus in EXPECTED_BUSES:
		var idx := AudioServer.get_bus_index(bus)
		_assert(idx >= 0, "Audio bus '%s' exists" % bus)
		if idx > 0:
			_assert(AudioServer.get_bus_send(idx) == &"Master", "Bus '%s' sends to Master" % bus)

	var test_cfg := "user://test_m17_audio.cfg"
	settings.call("set_value", "audio/master_volume", 0.65, false)
	settings.call("set_value", "audio/music_volume", 0.55, false)
	settings.call("set_value", "audio/ambience_volume", 0.45, false)
	settings.call("set_value", "audio/sfx_volume", 0.75, false)
	settings.call("set_value", "audio/ui_volume", 0.85, false)
	_assert(bool(settings.call("save_settings", test_cfg)), "Audio bus volumes save to ConfigFile")
	settings.call("reset_to_defaults")
	_assert(bool(settings.call("load_settings", test_cfg)), "Audio bus volumes reload from ConfigFile")
	_assert(is_equal_approx(float(settings.call("get_value", "audio/ambience_volume")), 0.45), "Ambience volume persists")
	_assert(is_equal_approx(float(settings.call("get_value", "audio/ui_volume")), 0.85), "UI volume persists")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_cfg))
	settings.call("load_settings")


# --- #101: Adaptive Music autoload (every state and stinger) ---

func _test_music_autoload() -> void:
	var music := root.get_node_or_null("Music")
	_assert(music != null, "Music autoload is registered")
	if music == null:
		return

	# Eager states loaded upfront (web lazy-load policy, PLAN §14.4)
	_assert(bool(music.call("is_state_loaded", "menu")), "Menu track loads eagerly")
	_assert(bool(music.call("is_state_loaded", "harbor_day")), "Harbor Day track loads eagerly")

	music.call("ensure_all_loaded")
	var players: Array[AudioStreamPlayer] = [music.get_node("CrossfadePlayerA"), music.get_node("CrossfadePlayerB")]
	var seen_states: Array[String] = []
	music.connect("state_changed", func(st: String) -> void: seen_states.append(st))
	for st in EXPECTED_STATES:
		_assert(bool(music.call("is_state_loaded", st)), "Music state '%s' track loaded" % st)
		_assert(bool(music.call("set_state", st)), "Music.set_state('%s') succeeds" % st)
		_assert(str(music.get("current_state")) == st, "Music.current_state updates to '%s'" % st)
		var live: AudioStreamPlayer = players[int(music.get("_active_player"))]
		_assert(live.stream != null and live.stream.resource_path.get_file() == st + ".ogg", "the live player holds the '%s' track" % st)
	_assert(seen_states.size() == EXPECTED_STATES.size(), "All 13 state_changed signals emitted")

	var seen_stingers: Array[String] = []
	music.connect("stinger_played", func(sg: String) -> void: seen_stingers.append(sg))
	for sg in EXPECTED_STINGERS:
		_assert(bool(music.call("play_stinger", sg)), "Music.play_stinger('%s') succeeds" % sg)
	_assert(seen_stingers.size() == EXPECTED_STINGERS.size(), "Every stinger played")
	var fanfare: Vector2 = music.call("duck_for", 9.2)
	var jingle: Vector2 = music.call("duck_for", 0.8)
	_assert(fanfare.x < jingle.x and fanfare.y > 8.0, "The music makes room for a long fanfare until it ends")
	music.call("stop_music")


# --- #102: Music file sizes (<= 8 MB web budget) and CREDITS.md coverage ---

func _test_music_files_budget_and_credits() -> void:
	var total_bytes := 0
	for st in EXPECTED_STATES:
		var res_path := "res://assets/audio/music/%s.ogg" % st
		var abs_path := ProjectSettings.globalize_path(res_path)
		_assert(FileAccess.file_exists(res_path), "Music file exists: %s" % res_path)
		var f := FileAccess.open(res_path, FileAccess.READ)
		if f != null:
			var sz := f.get_length()
			f.close()
			_assert(sz > 20000, "Music file %s has real audio payload (%d bytes)" % [st, sz])
			if st != "ending": # the web demo ends before it
				total_bytes += sz
		var stream := load(res_path) as AudioStreamOggVorbis
		_assert(stream != null and stream.loop, "Music stream %s loads as looping OGG Vorbis" % st)
		_assert(abs_path != "", "Resolved music path for %s" % st)

	_assert(total_bytes <= MAX_MUSIC_DEMO_BYTES,
		"Total music size stays <= 8 MB web budget (got %.2f MB)" % (float(total_bytes) / (1024.0 * 1024.0)))

	var credits := FileAccess.get_file_as_string("res://assets/CREDITS.md")
	_assert(credits != "", "CREDITS.md is readable")
	for st in EXPECTED_STATES:
		_assert(credits.contains("audio/music/%s.ogg" % st), "CREDITS.md credits audio/music/%s.ogg" % st)
	_assert(credits.contains("GeneralUser GS"), "CREDITS.md credits the sound bank of the original tracks")
	for sg in EXPECTED_STINGERS:
		_assert(credits.contains("audio/stingers/%s.ogg" % sg), "CREDITS.md credits audio/stingers/%s.ogg" % sg)
	_assert(credits.contains("kenney.nl/assets/rpg-audio"), "CREDITS.md logs Kenney RPG Audio")
	_assert(credits.contains("kenney.nl/assets/impact-sounds"), "CREDITS.md logs Kenney Impact Sounds")


# --- #103: Ambience mix (day/night/storm/zoom/fishing) & sampled SFX + UI bus ---

func _test_ambience_and_sampled_sfx() -> void:
	var amb := HarborAmbience.new()
	root.add_child(amb)
	await _frames(2)
	_assert(amb.has_all_streams(), "HarborAmbience loads all 6 looping OGG layers")
	for l in EXPECTED_AMBIENCE:
		_assert(amb.get_layer_names().has(l), "Ambience exposes layer '%s'" % l)

	# Day clear close zoom vs far zoom
	amb.update_mix({"zoom_index": 0, "weather_id": "clear", "wind_strength": 0.4, "is_night": false, "in_fishing": false, "town_open": 4, "camera_z": 0.0}, 0.1, true)
	var day_close := amb.get_layer_gains()
	amb.update_mix({"zoom_index": 2, "weather_id": "clear", "wind_strength": 0.4, "is_night": false, "in_fishing": false, "town_open": 4, "camera_z": 0.0}, 0.1, true)
	var day_far := amb.get_layer_gains()
	_assert(float(day_close["waves"]) > float(day_far["waves"]), "Waves are louder at close zoom than far zoom")
	_assert(float(day_close["rope_creak"]) > float(day_far["rope_creak"]), "Rope creak is louder at close zoom than far zoom")
	_assert(float(day_close["rain"]) < 0.01, "Rain is silent on clear day")
	_assert(float(day_close["gulls"]) > 0.25, "Gulls are audible on clear day")
	_assert(float(day_close["town_chatter"]) > 0.1, "Town chatter is audible by day")

	# Night quietens gulls and town chatter
	amb.update_mix({"zoom_index": 0, "weather_id": "clear", "wind_strength": 0.4, "is_night": true, "in_fishing": false, "town_open": 4, "camera_z": 0.0}, 0.1, true)
	var night_mix := amb.get_layer_gains()
	_assert(float(night_mix["gulls"]) < float(day_close["gulls"]) * 0.2, "Gulls quiet down at night")
	_assert(float(night_mix["town_chatter"]) < float(day_close["town_chatter"]) * 0.25, "Town chatter quiets down at night")

	# Storm swells rain, wind, waves and silences gulls
	amb.update_mix({"zoom_index": 1, "weather_id": "storm", "wind_strength": 2.8, "is_night": false, "in_fishing": false, "town_open": 4, "camera_z": 0.0}, 0.1, true)
	var storm_mix := amb.get_layer_gains()
	_assert(float(storm_mix["rain"]) > 0.65, "Rain swells in storm (got %.2f)" % float(storm_mix["rain"]))
	_assert(float(storm_mix["wind"]) > 0.65, "Wind swells in storm (got %.2f)" % float(storm_mix["wind"]))
	_assert(float(storm_mix["waves"]) > float(day_far["waves"]), "Waves swell in storm")
	_assert(float(storm_mix["gulls"]) < 0.08, "Gulls hide during storm")

	# Fishing view drops town chatter and brings waves up
	amb.update_mix({"zoom_index": 1, "weather_id": "clear", "wind_strength": 0.5, "is_night": false, "in_fishing": true, "town_open": 4, "camera_z": 0.0}, 0.1, true)
	var fish_mix := amb.get_layer_gains()
	_assert(float(fish_mix["town_chatter"]) < 0.01, "Town chatter mutes in fishing view")
	_assert(float(fish_mix["waves"]) > 0.65, "Waves are prominent in fishing view")
	amb.queue_free()

	# Sampled SFX on SFX bus + procedural UI ticks on UI bus
	var audio: Node = load("res://scripts/harbor_audio.gd").new()
	root.add_child(audio)
	await _frames(2)
	for s in EXPECTED_SAMPLED_SFX:
		_assert(bool(audio.call("is_sampled", s)), "Sampled SFX '%s' loaded from OGG" % s)
		_assert(str(audio.call("get_bus_for", s)) == "SFX", "Sampled SFX '%s' routes to SFX bus" % s)
	_assert(str(audio.call("get_bus_for", "click")) == "UI", "Procedural UI tick 'click' routes to UI bus")
	_assert(str(audio.call("get_bus_for", "coin")) == "UI", "Procedural UI chime 'coin' routes to UI bus")
	audio.queue_free()
	await _frames(2)


# --- Live scene wiring: HarborSpike drives Music across all gameplay states ---

func _test_scene_music_state_wiring() -> void:
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(4)

	var music := root.get_node("Music")
	_assert(str(scene.desired_music_state()) == "harbor_day", "Starts in harbor_day music state")
	_assert(str(music.get("current_state")) == "harbor_day", "Music autoload switched to harbor_day")

	# Night
	scene._apply_day_night(true)
	await _frames(2)
	_assert(str(scene.desired_music_state()) == "harbor_night", "Night switches music to harbor_night")

	# Storm overrides day/night
	scene.sim.weather.current_state = "storm"
	scene.sim.weather_changed.emit(scene.sim.weather.get_state_info())
	await _frames(2)
	_assert(str(scene.desired_music_state()) == "storm", "Storm weather switches music to storm")
	scene.sim.weather.current_state = "clear"
	scene.sim.weather_changed.emit(scene.sim.weather.get_state_info())
	scene._apply_day_night(false)

	# Fishing calm & fight
	scene.camera_rig.set_view_mode(DioramaCamera.ViewMode.FISHING, true)
	await _frames(3)
	_assert(str(scene.desired_music_state()) == "fishing_calm", "Fishing view switches music to fishing_calm")
	var f := FishFight.new()
	f.setup(scene.sim.species_db.get_by_id("cod"), 1.5, 8.0, FishingController.DEFAULT_GEAR, {})
	scene._fishing.controller.fight = f
	scene._fishing.controller._set_state(FishingController.State.FIGHT)
	await _frames(2)
	_assert(str(scene.desired_music_state()) == "fishing_fight", "Hooked fight switches music to fishing_fight")
	_assert(str(music.get("current_state")) == "fishing_fight", "and the player hears it")
	var legend := FishFight.new()
	legend.setup(scene.sim.species_db.get_by_id("old_copperjaw"), 30.0, 8.0, FishingController.DEFAULT_GEAR, {})
	scene._fishing.controller._set_state(FishingController.State.READ)
	scene._fishing.controller.fight = legend
	scene._fishing.controller._set_state(FishingController.State.FIGHT)
	_assert(legend.is_legendary and str(music.get("current_state")) == "fishing_legendary", "A legend on the line has its own fight music from the first second")
	scene.camera_rig.set_view_mode(DioramaCamera.ViewMode.DIORAMA, true)
	await _frames(2)

	# Festival & Ending
	scene._festival_active = true
	_assert(str(scene.desired_music_state()) == "festival", "Festival switches music to festival")
	scene._festival_active = false
	scene._ending_active = true
	_assert(str(scene.desired_music_state()) == "ending", "Ending switches music to ending")

	scene.queue_free()
	await _frames(3)


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M17 AUDIO ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M17_AUDIO_OK: all %d checks passed" % _checks)
		quit(0)
	else:
		printerr("M17_AUDIO_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		for f in _failures:
			printerr(" - " + f)
		quit(1)

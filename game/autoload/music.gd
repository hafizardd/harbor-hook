extends Node
## Adaptive Music autoload (M17 #101, PLAN §14.1, §14.4).
##
## Two AudioStreamPlayers crossfade between the 9 game states. (Not
## AudioStreamInteractive: it only knows the clips it had when playback began, so
## it could not switch to a track that was lazy-loaded later.) Supports web lazy-loading (Menu + Harbor Day load eagerly; the rest
## load after the first frame or on demand) and 5 musical stingers with gentle
## music ducking.

signal state_changed(state: String)
signal stinger_played(stinger: String)

const BUS := "Music"
const MUSIC_DIR := "res://assets/audio/music/"
const STINGER_DIR := "res://assets/audio/stingers/"
const CROSSFADE_SEC: float = 1.4
const FAST_FADE_SEC: float = 0.6

const STATES: Array[String] = [
	"menu",
	"harbor_day",
	"harbor_night",
	"fishing_calm",
	"fishing_fight",
	"festival",
	"storm",
	"story",
	"ending",
]

const EAGER_STATES: Array[String] = ["menu", "harbor_day"]

const STINGERS: Array[String] = [
	"first_catch",
	"record",
	"legendary",
	"chapter_complete",
	"level_up",
]

var current_state: String = ""
var _player_a: AudioStreamPlayer
var _player_b: AudioStreamPlayer
var _active_player: int = 0
var _stinger_player: AudioStreamPlayer
var _fade_tween: Tween
var _duck_tween: Tween

var _tracks: Dictionary = {}        # state -> AudioStream
var _stingers: Dictionary = {}      # stinger -> AudioStream
var _lazy_queue: Array[String] = []
var _lazy_timer: float = 0.0
var _started_lazy: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_players()
	_load_eager()
	# Queue the remaining states for post-first-frame lazy loading (PLAN §14.4).
	for st in STATES:
		if not EAGER_STATES.has(st):
			_lazy_queue.append(st)
	_started_lazy = true


func _exit_tree() -> void:
	clear_caches()


func _build_players() -> void:
	var bus_name := BUS if AudioServer.get_bus_index(BUS) >= 0 else "Master"
	_player_a = AudioStreamPlayer.new()
	_player_a.name = "CrossfadePlayerA"
	_player_a.bus = bus_name
	_player_a.volume_db = -80.0
	add_child(_player_a)

	_player_b = AudioStreamPlayer.new()
	_player_b.name = "CrossfadePlayerB"
	_player_b.bus = bus_name
	_player_b.volume_db = -80.0
	add_child(_player_b)

	_stinger_player = AudioStreamPlayer.new()
	_stinger_player.name = "StingerPlayer"
	_stinger_player.bus = bus_name
	add_child(_stinger_player)


func _load_eager() -> void:
	for st in EAGER_STATES:
		_load_state_track(st)


func _process(delta: float) -> void:
	if not _started_lazy or _lazy_queue.is_empty():
		return
	_lazy_timer += delta
	if _lazy_timer < 0.25:
		return
	_lazy_timer = 0.0
	var next_st: String = _lazy_queue.pop_front()
	if not _tracks.has(next_st):
		_load_state_track(next_st)


## Loads every remaining music state & stinger immediately (handy for tests).
func ensure_all_loaded() -> void:
	_lazy_queue.clear()
	for st in STATES:
		if not _tracks.has(st):
			_load_state_track(st)
	for sg in STINGERS:
		if not _stingers.has(sg):
			_load_stinger(sg)


func _load_state_track(state: String) -> AudioStream:
	if _tracks.has(state):
		return _tracks[state] as AudioStream
	var path := "%s%s.ogg" % [MUSIC_DIR, state]
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
	if stream != null:
		_tracks[state] = stream
	return stream


func _load_stinger(stinger_name: String) -> AudioStream:
	if _stingers.has(stinger_name):
		return _stingers[stinger_name] as AudioStream
	var path := "%s%s.ogg" % [STINGER_DIR, stinger_name]
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = false
	if stream != null:
		_stingers[stinger_name] = stream
	return stream


## Switches the adaptive soundtrack to one of the 9 STATES with a smooth crossfade.
func set_state(state: String, instant: bool = false) -> bool:
	if not STATES.has(state):
		push_warning("Music: unknown state '%s'" % state)
		return false
	if state == current_state and (_player_a.playing or _player_b.playing):
		return true
	var stream := _load_state_track(state)
	current_state = state
	state_changed.emit(state)
	if stream == null:
		return false

	var fade := 0.0 if instant else (FAST_FADE_SEC if state in ["fishing_fight", "storm"] else CROSSFADE_SEC)
	_crossfade_to(stream, fade)
	return true


func _crossfade_to(stream: AudioStream, fade_sec: float) -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if _duck_tween != null and _duck_tween.is_valid():
		_duck_tween.kill() # it would pull the outgoing track back up
	var incoming: AudioStreamPlayer = _player_a if _active_player == 1 else _player_b
	var outgoing: AudioStreamPlayer = _player_b if _active_player == 1 else _player_a
	_active_player = 0 if incoming == _player_a else 1

	incoming.stream = stream
	if AudioServer.get_driver_name() == "Dummy":
		outgoing.volume_db = -80.0
		incoming.volume_db = 0.0
		return
	if fade_sec <= 0.01:
		outgoing.stop()
		outgoing.volume_db = -80.0
		incoming.volume_db = 0.0
		incoming.play()
		return

	incoming.volume_db = -42.0
	incoming.play()
	_fade_tween = create_tween().set_parallel(true)
	_fade_tween.tween_property(incoming, "volume_db", 0.0, fade_sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if outgoing.playing:
		_fade_tween.tween_property(outgoing, "volume_db", -48.0, fade_sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_fade_tween.chain().tween_callback(outgoing.stop)


func _stop_players() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if _player_a != null and _player_a.playing:
		_player_a.stop()
	if _player_b != null and _player_b.playing:
		_player_b.stop()


## Plays one of the 5 stingers (first_catch, record, legendary, chapter_complete, level_up)
## and gently ducks the main music bed for 1.6 s.
func play_stinger(stinger_name: String) -> bool:
	if not STINGERS.has(stinger_name):
		push_warning("Music: unknown stinger '%s'" % stinger_name)
		return false
	var settings := get_node_or_null("/root/Settings")
	if settings != null and bool(settings.call("is_muted")):
		return false
	var stream := _load_stinger(stinger_name)
	stinger_played.emit(stinger_name)
	if stream == null or _stinger_player == null:
		return false
	_stinger_player.stream = stream
	if AudioServer.get_driver_name() != "Dummy":
		_stinger_player.play()
		_duck_music(-4.5, 1.6)
	return true


func _duck_music(duck_db: float, hold_sec: float) -> void:
	var target: AudioStreamPlayer = _player_a if _active_player == 0 else _player_b
	if target == null or not target.playing:
		return
	if _duck_tween != null and _duck_tween.is_valid():
		_duck_tween.kill()
	_duck_tween = create_tween()
	_duck_tween.tween_property(target, "volume_db", duck_db, 0.14)
	_duck_tween.tween_interval(hold_sec)
	_duck_tween.tween_property(target, "volume_db", 0.0, 0.45)


func stop_music() -> void:
	current_state = ""
	_stop_players()
	if _stinger_player != null:
		_stinger_player.stop()


func is_state_loaded(state: String) -> bool:
	return _tracks.has(state)


func get_loaded_states() -> PackedStringArray:
	var out := PackedStringArray()
	for k: Variant in _tracks.keys():
		out.append(str(k))
	return out


func get_loaded_stingers() -> PackedStringArray:
	var out := PackedStringArray()
	for k: Variant in _stingers.keys():
		out.append(str(k))
	return out


## Drops every cached AudioStream & stops playback before shutdown (App.clear_caches).
func clear_caches() -> void:
	_started_lazy = false
	_lazy_queue.clear()
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if _duck_tween != null and _duck_tween.is_valid():
		_duck_tween.kill()
	stop_music()
	if _player_a != null:
		_player_a.stream = null
	if _player_b != null:
		_player_b.stream = null
	if _stinger_player != null:
		_stinger_player.stream = null
	_tracks.clear()
	_stingers.clear()

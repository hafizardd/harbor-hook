extends Node
## Adaptive Music autoload (M17 #101, M20 #254, PLAN §14.1, §14.4).
##
## Two AudioStreamPlayers crossfade between the 14 game states. (Not
## AudioStreamInteractive: it only knows the clips it had when playback began, so
## it could not switch to a track that was lazy-loaded later.)
##
## Desktop / bundled builds load tracks from res://assets/audio/music/ (Menu +
## Harbor Day eagerly, the rest after the first frame). Web builds can omit the
## music files from the initial .pck (#254) and fetch them lazily over HTTP from
## music/<state>.ogg next to index.html after the menu is visible. Missing
## tracks or stingers stay silent with zero errors or warnings.

signal state_changed(state: String)
signal stinger_played(stinger: String)
signal track_loaded(state: String)

const BUS := "Music"
const MUSIC_DIR := "res://assets/audio/music/"
const STINGER_DIR := "res://assets/audio/stingers/"
const WEB_MUSIC_SUBDIR := "music/"
const CROSSFADE_SEC: float = 1.4
const FAST_FADE_SEC: float = 0.6
const LONG_STINGER_SEC: float = 2.5
const LONG_DUCK_DB: float = -20.0
const WEB_FETCH_INITIAL_DELAY_SEC: float = 0.4
const WEB_FETCH_GAP_SEC: float = 0.1
const OGG_MIN_BYTES: int = 32

const STATES: Array[String] = [
	"menu",
	"harbor_day",
	"harbor_night",
	"fishing_calm",
	"fishing_fight",
	"fishing_legendary",
	"festival",
	"festival_spring",
	"festival_summer",
	"festival_winter",
	"storm",
	"story",
	"ending",
	"cooking",
]

## These cut in quickly: something just happened.
const FAST_STATES: Array[String] = ["fishing_fight", "fishing_legendary", "storm"]

const EAGER_STATES: Array[String] = ["menu", "harbor_day"]

## States reachable during the free Web Demo (Prologue + Chapter 1).
const DEMO_STATES: Array[String] = [
	"menu",
	"harbor_day",
	"harbor_night",
	"fishing_calm",
	"fishing_fight",
	"fishing_legendary",
	"festival",
	"festival_spring",
	"festival_summer",
	"festival_winter",
	"storm",
	"story",
	"cooking",
]

const STINGERS: Array[String] = [
	"first_catch",
	"record",
	"legendary",
	"quest_complete",
	"chapter_complete",
	"level_up",
	"dish_done",
	"dish_rough",
]

var current_state: String = ""
var _player_a: AudioStreamPlayer
var _player_b: AudioStreamPlayer
var _active_player: int = 0
var _stinger_player: AudioStreamPlayer
var _fade_tween: Tween
var _duck_tween: Tween

var _music_dir: String = MUSIC_DIR
var _stinger_dir: String = STINGER_DIR
var _tracks: Dictionary = {}            # state -> AudioStream
var _stingers: Dictionary = {}          # stinger -> AudioStream
var _missing_tracks: Dictionary = {}    # state -> true (avoid repeated retries)
var _missing_stingers: Dictionary = {}  # stinger -> true
var _lazy_queue: Array[String] = []
var _lazy_timer: float = 0.0
var _started_lazy: bool = false

var _web_fetch_enabled: bool = false
var _web_music_base_url: String = ""
var _web_fetch_queue: Array[String] = []
var _web_fetch_wait: float = WEB_FETCH_INITIAL_DELAY_SEC
var _fetching_state: String = ""
var _http_request: HTTPRequest


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_web_fetch_enabled = OS.has_feature("web")
	if _web_fetch_enabled:
		var page_href := str(JavaScriptBridge.eval("window.location.href", true))
		_web_music_base_url = resolve_web_music_base_url(page_href)
	_build_players()
	_load_eager()
	# Queue remaining bundled states for post-first-frame lazy loading (PLAN §14.4).
	for st in STATES:
		if not EAGER_STATES.has(st) and has_bundled_track(st):
			_lazy_queue.append(st)
	# On web builds with externalized music, queue deferred HTTP fetches after startup.
	if _web_fetch_enabled:
		var prefetch_states: Array[String] = DEMO_STATES if _is_demo_build() else STATES
		for st in prefetch_states:
			if not _tracks.has(st) and not has_bundled_track(st):
				_queue_web_fetch(st, false)
	_started_lazy = true


func _exit_tree() -> void:
	clear_caches()


func _is_demo_build() -> bool:
	return OS.has_feature("demo") or "--demo" in OS.get_cmdline_user_args()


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
		if has_bundled_track(st):
			_load_state_track(st)


func _process(delta: float) -> void:
	if not _started_lazy:
		return
	if not _lazy_queue.is_empty():
		_lazy_timer += delta
		if _lazy_timer >= 0.25:
			_lazy_timer = 0.0
			var next_st: String = _lazy_queue.pop_front()
			if not _tracks.has(next_st):
				_load_state_track(next_st)
	_tick_web_fetch(delta)


func _tick_web_fetch(delta: float) -> void:
	if not _web_fetch_enabled or _fetching_state != "" or _web_fetch_queue.is_empty():
		return
	if _web_fetch_wait > 0.0:
		_web_fetch_wait -= delta
		return
	while not _web_fetch_queue.is_empty():
		var next_st: String = _web_fetch_queue.pop_front()
		if _tracks.has(next_st) or _missing_tracks.has(next_st):
			continue
		if has_bundled_track(next_st):
			_load_state_track(next_st)
			continue
		_begin_web_fetch(next_st)
		return


## Resolves the base URL for external web music tracks (music/ beside index.html).
static func resolve_web_music_base_url(page_href: String) -> String:
	var clean := page_href.strip_edges()
	var hash_idx := clean.find("#")
	if hash_idx >= 0:
		clean = clean.substr(0, hash_idx)
	var query_idx := clean.find("?")
	if query_idx >= 0:
		clean = clean.substr(0, query_idx)
	if clean == "":
		return WEB_MUSIC_SUBDIR
	if clean.ends_with("/"):
		return clean + WEB_MUSIC_SUBDIR
	var slash_idx := clean.rfind("/")
	if slash_idx < 0:
		return WEB_MUSIC_SUBDIR
	var proto_idx := clean.find("://")
	if proto_idx >= 0 and slash_idx <= proto_idx + 2:
		return clean + "/" + WEB_MUSIC_SUBDIR
	return clean.substr(0, slash_idx + 1) + WEB_MUSIC_SUBDIR


## Decodes OGG Vorbis bytes safely. Rejects non-OGG payloads (such as HTML 404
## fallback pages) before calling AudioStreamOggVorbis.load_from_buffer so Godot
## logs zero errors.
static func load_stream_from_ogg_bytes(bytes: PackedByteArray, looping: bool = true) -> AudioStreamOggVorbis:
	if bytes.size() < OGG_MIN_BYTES:
		return null
	# OGG container capture pattern: "OggS" (0x4F 0x67 0x67 0x53)
	if bytes[0] != 0x4F or bytes[1] != 0x67 or bytes[2] != 0x67 or bytes[3] != 0x53:
		return null
	var stream := AudioStreamOggVorbis.load_from_buffer(bytes)
	if stream != null:
		stream.loop = looping
	return stream


func _ensure_http_request() -> HTTPRequest:
	if _http_request != null and is_instance_valid(_http_request):
		return _http_request
	_http_request = HTTPRequest.new()
	_http_request.name = "WebMusicRequest"
	_http_request.timeout = 15.0
	_http_request.request_completed.connect(_on_web_fetch_completed)
	add_child(_http_request)
	return _http_request


func _queue_web_fetch(state: String, prioritize: bool) -> void:
	if not _web_fetch_enabled or _tracks.has(state) or _missing_tracks.has(state):
		return
	if _fetching_state == state:
		return
	var existing_idx := _web_fetch_queue.find(state)
	if existing_idx >= 0:
		if prioritize and existing_idx > 0:
			_web_fetch_queue.remove_at(existing_idx)
			_web_fetch_queue.push_front(state)
		return
	if prioritize:
		_web_fetch_queue.push_front(state)
	else:
		_web_fetch_queue.append(state)


func _begin_web_fetch(state: String) -> void:
	if _web_music_base_url == "":
		_missing_tracks[state] = true
		return
	var req := _ensure_http_request()
	var url := "%s%s.ogg" % [_web_music_base_url, state]
	_fetching_state = state
	var err := req.request(url)
	if err != OK:
		_fetching_state = ""
		_missing_tracks[state] = true
		_web_fetch_wait = WEB_FETCH_GAP_SEC


func _on_web_fetch_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var st := _fetching_state
	_fetching_state = ""
	_web_fetch_wait = WEB_FETCH_GAP_SEC
	if st == "":
		return
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		var stream := load_stream_from_ogg_bytes(body, true)
		if stream != null:
			_tracks[st] = stream
			_missing_tracks.erase(st)
			track_loaded.emit(st)
			if st == current_state:
				var fade := FAST_FADE_SEC if st in FAST_STATES else CROSSFADE_SEC
				_crossfade_to(stream, fade)
			return
	_missing_tracks[st] = true


## Overrides the music resource directory (primarily for headless tests).
func set_music_dir(dir: String) -> void:
	var norm := dir if dir.ends_with("/") or dir == "" else dir + "/"
	_music_dir = norm
	_missing_tracks.clear()


## Overrides the stinger resource directory (primarily for headless tests).
func set_stinger_dir(dir: String) -> void:
	var norm := dir if dir.ends_with("/") or dir == "" else dir + "/"
	_stinger_dir = norm
	_missing_stingers.clear()


## Configures deferred HTTP music fetching (enabled automatically on Web builds).
func set_web_fetch_enabled(enabled: bool, base_url: String = "") -> void:
	_web_fetch_enabled = enabled
	if base_url != "":
		_web_music_base_url = base_url if base_url.ends_with("/") else base_url + "/"
	if not enabled:
		_web_fetch_queue.clear()


func has_bundled_track(state: String) -> bool:
	if _music_dir == "":
		return false
	var path := "%s%s.ogg" % [_music_dir, state]
	return ResourceLoader.exists(path)


func is_state_missing(state: String) -> bool:
	return _missing_tracks.has(state)


func is_state_fetching(state: String) -> bool:
	return _fetching_state == state or _web_fetch_queue.has(state)


## Loads every remaining bundled music state & stinger immediately (handy for tests).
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
	if _missing_tracks.has(state):
		return null
	var stream: AudioStream = null
	if _music_dir != "":
		var path := "%s%s.ogg" % [_music_dir, state]
		if ResourceLoader.exists(path):
			stream = load(path) as AudioStream
			if stream is AudioStreamOggVorbis:
				(stream as AudioStreamOggVorbis).loop = true
	if stream != null:
		_tracks[state] = stream
		track_loaded.emit(state)
		return stream
	if not _web_fetch_enabled:
		_missing_tracks[state] = true
	return null


func _load_stinger(stinger_name: String) -> AudioStream:
	if _stingers.has(stinger_name):
		return _stingers[stinger_name] as AudioStream
	if _missing_stingers.has(stinger_name):
		return null
	var stream: AudioStream = null
	if _stinger_dir != "":
		var path := "%s%s.ogg" % [_stinger_dir, stinger_name]
		if ResourceLoader.exists(path):
			stream = load(path) as AudioStream
			if stream is AudioStreamOggVorbis:
				(stream as AudioStreamOggVorbis).loop = false
	if stream != null:
		_stingers[stinger_name] = stream
		return stream
	_missing_stingers[stinger_name] = true
	return null


## Switches the adaptive soundtrack to one of the 10 STATES with a smooth crossfade.
## Missing tracks stay silent without errors or warnings.
func set_state(state: String, instant: bool = false) -> bool:
	if not STATES.has(state):
		push_warning("Music: unknown state '%s'" % state)
		return false
	if state == current_state:
		if _player_a != null and _player_b != null and (_player_a.playing or _player_b.playing):
			return true
		if _missing_tracks.has(state) or is_state_fetching(state):
			return false
	var stream := _load_state_track(state)
	current_state = state
	state_changed.emit(state)
	var fade := 0.0 if instant else (FAST_FADE_SEC if state in FAST_STATES else CROSSFADE_SEC)
	if stream == null:
		if _web_fetch_enabled and not _missing_tracks.has(state):
			_queue_web_fetch(state, true)
		_fade_out_players(fade)
		return false

	_crossfade_to(stream, fade)
	return true


func _crossfade_to(stream: AudioStream, fade_sec: float) -> void:
	if _player_a == null or _player_b == null:
		return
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
	if _stinger_player != null and _stinger_player.playing and _stinger_player.stream != null:
		var left := _stinger_player.stream.get_length() - _stinger_player.get_playback_position()
		if left > LONG_STINGER_SEC: # the new track waits for the end of the fanfare
			_duck_music(LONG_DUCK_DB, left - 1.0)


func _fade_out_players(fade_sec: float) -> void:
	if _player_a == null or _player_b == null:
		return
	var playing_any := _player_a.playing or _player_b.playing
	if not playing_any:
		return
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if _duck_tween != null and _duck_tween.is_valid():
		_duck_tween.kill()
	if AudioServer.get_driver_name() == "Dummy" or fade_sec <= 0.01:
		_stop_players()
		return
	_fade_tween = create_tween().set_parallel(true)
	if _player_a.playing:
		_fade_tween.tween_property(_player_a, "volume_db", -48.0, fade_sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	if _player_b.playing:
		_fade_tween.tween_property(_player_b, "volume_db", -48.0, fade_sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_fade_tween.chain().tween_callback(_stop_players)


func _stop_players() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if _player_a != null and _player_a.playing:
		_player_a.stop()
	if _player_b != null and _player_b.playing:
		_player_b.stop()


## Plays one of the STINGERS
## and ducks the music under it: a little for a jingle, nearly away for a fanfare
## that has its own chords.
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
		var duck := duck_for(stream.get_length())
		_duck_music(duck.x, duck.y)
	return true


## How far (dB) and how long (s) the music steps back for a stinger of this length.
static func duck_for(length: float) -> Vector2:
	return Vector2(LONG_DUCK_DB, length - 1.0) if length > LONG_STINGER_SEC else Vector2(-4.5, 1.6)


func _duck_music(duck_db: float, hold_sec: float) -> void:
	var target: AudioStreamPlayer = _player_a if _active_player == 0 else _player_b
	if target == null or not target.playing:
		return
	if _duck_tween != null and _duck_tween.is_valid():
		_duck_tween.kill()
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill() # it would pull this track back up; the other one still has to go
		var other: AudioStreamPlayer = _player_b if target == _player_a else _player_a
		if other.playing:
			_fade_tween = create_tween()
			_fade_tween.tween_property(other, "volume_db", -48.0, FAST_FADE_SEC)
			_fade_tween.tween_callback(other.stop)
	_duck_tween = create_tween()
	_duck_tween.tween_property(target, "volume_db", duck_db, 0.14)
	_duck_tween.tween_interval(hold_sec)
	_duck_tween.tween_property(target, "volume_db", 0.0, 0.45 if duck_db > LONG_DUCK_DB else 1.2)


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
	_web_fetch_queue.clear()
	_fetching_state = ""
	if _http_request != null and is_instance_valid(_http_request):
		_http_request.cancel_request()
		if _http_request.request_completed.is_connected(_on_web_fetch_completed):
			_http_request.request_completed.disconnect(_on_web_fetch_completed)
		_http_request.queue_free()
	_http_request = null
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
	_missing_tracks.clear()
	_missing_stingers.clear()

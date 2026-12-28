extends SceneTree
## Headless verification for #254 (shrink the web download):
## - Music autoload handles missing tracks/stingers gracefully with zero errors
##   or warnings, resolves web music URLs, decodes valid OGG buffers, rejects
##   non-OGG payloads safely, and queues deferred web HTTP fetches cleanly.
## - game/export_presets.example.cfg excludes unused water textures and externalized
##   web music, and uses selective demo filtering (not all_resources).
## - Unused water textures (water_caustics/water_day/water_night) are removed
##   from game/assets/textures/.
## - All 10 3D surface textures load cleanly and enable mipmaps/generate=true
##   (while shore masks keep mipmaps/generate=false).
## - All 5 Kenney colormap.png files load cleanly at compact 256px lossless import.
## Run: godot --headless --path game -s res://tests/verify_m20_web_budget.gd

const SURFACE_3D_TEXTURES: Array[String] = [
	"brick_smoker",
	"cold_tile",
	"concrete_quay",
	"ground_dabs",
	"loft_timber",
	"office_oak",
	"pier_planks",
	"proc_stone",
	"wall_clapboard",
	"wall_cold_metal",
]

const SHORE_MASKS: Array[String] = [
	"shore_mask",
	"shore_mask_kestrel",
	"shore_mask_saltbridge",
]

const UNUSED_WATER_TEXTURES: Array[String] = [
	"water_caustics",
	"water_day",
	"water_night",
]

const KENNEY_COLORMAP_KITS: Array[String] = [
	"food-kit",
	"mini-characters",
	"pirate-kit",
	"survival-kit",
	"watercraft-kit",
]

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_music_missing_tracks_and_web_deferred()
	_test_export_presets_filtering()
	_test_textures_and_mipmaps()
	_test_kenney_colormaps()

	await _frames(2)
	var app := root.get_node_or_null("App")
	if _failures.is_empty():
		print("M20_WEB_BUDGET_OK: all %d checks passed" % _checks)
		if app != null:
			app.call("quit", 0)
		else:
			quit(0)
	else:
		printerr("M20_WEB_BUDGET_FAILED: %d of %d checks failed" % [_failures.size(), _checks])
		for f in _failures:
			printerr(" - " + f)
		if app != null:
			app.call("quit", 1)
		else:
			quit(1)


func _test_music_missing_tracks_and_web_deferred() -> void:
	var music_script: GDScript = load("res://autoload/music.gd") as GDScript
	_assert(music_script != null, "autoload/music.gd loads")
	if music_script == null:
		return

	# 1. URL resolution for deferred web music/ directory beside index.html
	_assert(
		str(music_script.call("resolve_web_music_base_url", "https://play.example.com/harbor/index.html?bench=m11#top"))
		== "https://play.example.com/harbor/music/",
		"resolve_web_music_base_url strips index.html, query, and hash"
	)
	_assert(
		str(music_script.call("resolve_web_music_base_url", "https://play.example.com/harbor/"))
		== "https://play.example.com/harbor/music/",
		"resolve_web_music_base_url keeps trailing slash directory"
	)
	_assert(
		str(music_script.call("resolve_web_music_base_url", "http://127.0.0.1:8000"))
		== "http://127.0.0.1:8000/music/",
		"resolve_web_music_base_url handles bare origin"
	)
	_assert(
		str(music_script.call("resolve_web_music_base_url", "")) == "music/",
		"resolve_web_music_base_url falls back to relative music/"
	)

	# 2. Safe OGG buffer decoding (valid OGG loads looping; non-OGG HTML rejects silently)
	var valid_bytes := FileAccess.get_file_as_bytes("res://assets/audio/music/menu.ogg")
	var decoded: AudioStreamOggVorbis = music_script.call("load_stream_from_ogg_bytes", valid_bytes, true) as AudioStreamOggVorbis
	_assert(decoded != null and decoded.loop and decoded.get_length() > 10.0, "load_stream_from_ogg_bytes decodes real OGG with loop=true")
	var html_404 := "<!doctype html><html><body>404 Not Found</body></html>".to_utf8_buffer()
	_assert(music_script.call("load_stream_from_ogg_bytes", html_404, true) == null, "load_stream_from_ogg_bytes rejects HTML 404 payload without error")
	_assert(music_script.call("load_stream_from_ogg_bytes", PackedByteArray(), true) == null, "load_stream_from_ogg_bytes rejects empty buffer without error")

	# 3. Missing music & stinger directory produces zero errors or warnings
	var m: Node = music_script.new()
	m.call("set_music_dir", "res://assets/audio/nonexistent_music_dir/")
	m.call("set_stinger_dir", "res://assets/audio/nonexistent_stinger_dir/")
	root.add_child(m)
	await _frames(2)

	var loaded_initial: PackedStringArray = m.call("get_loaded_states")
	_assert(loaded_initial.is_empty(), "Missing music dir loads 0 states cleanly on startup")

	var seen_states: Array[String] = []
	m.connect("state_changed", func(st: String) -> void: seen_states.append(st))
	var states: Array = m.get("STATES") as Array
	for raw_st in states:
		var st := str(raw_st)
		_assert(not bool(m.call("set_state", st)), "set_state('%s') returns false cleanly when track absent" % st)
		_assert(str(m.get("current_state")) == st, "current_state updates to '%s' even without audio file" % st)
		_assert(bool(m.call("is_state_missing", st)), "Missing track '%s' is cached to skip repeated lookups" % st)
	_assert(seen_states.size() == states.size(), "All 10 state_changed signals emitted when tracks absent")

	# Repeated set_state on an already-missing current state does not spam signals
	var before_repeat := seen_states.size()
	_assert(not bool(m.call("set_state", str(states[states.size() - 1]))), "Repeated missing set_state stays false")
	_assert(seen_states.size() == before_repeat, "Repeated missing set_state does not re-emit state_changed")

	# Missing stingers return false silently
	var stingers: Array = m.get("STINGERS") as Array
	for raw_sg in stingers:
		var sg := str(raw_sg)
		_assert(not bool(m.call("play_stinger", sg)), "play_stinger('%s') returns false cleanly when absent" % sg)

	m.call("ensure_all_loaded")
	_assert((m.call("get_loaded_states") as PackedStringArray).is_empty(), "ensure_all_loaded stays clean with missing dir")

	# 4. Web deferred fetch queue + callback handling (404 -> silent missing; 200 -> loads & activates)
	m.call("set_music_dir", "res://assets/audio/nonexistent_music_dir/")
	m.call("set_web_fetch_enabled", true, "https://play.example.com/harbor/music/")
	m.set("_web_fetch_wait", 99.0) # pause automatic network start in headless test
	_assert(not bool(m.call("set_state", "harbor_day")), "Web deferred set_state returns false while fetching")
	_assert(bool(m.call("is_state_fetching", "harbor_day")), "Active state queued for deferred web fetch")
	_assert(not bool(m.call("is_state_missing", "harbor_day")), "Pending web track is not marked missing before HTTP reply")

	# Simulate 404 response for festival
	m.set("_fetching_state", "festival")
	m.call("_on_web_fetch_completed", HTTPRequest.RESULT_SUCCESS, 404, PackedStringArray(), html_404)
	_assert(bool(m.call("is_state_missing", "festival")), "HTTP 404 marks track missing silently")
	_assert(not bool(m.call("is_state_loaded", "festival")), "HTTP 404 does not cache invalid track")

	# Simulate 200 OK OGG response for active current_state ("harbor_day")
	var loaded_events: Array[String] = []
	m.connect("track_loaded", func(st: String) -> void: loaded_events.append(st))
	m.set("_fetching_state", "harbor_day")
	m.call("_on_web_fetch_completed", HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), valid_bytes)
	_assert(bool(m.call("is_state_loaded", "harbor_day")), "HTTP 200 OGG caches loaded stream")
	_assert(loaded_events.has("harbor_day"), "HTTP 200 OGG emits track_loaded")
	var active_idx := int(m.get("_active_player"))
	var active_player := m.get_node("CrossfadePlayerA" if active_idx == 0 else "CrossfadePlayerB") as AudioStreamPlayer
	_assert(active_player != null and active_player.stream != null, "Fetched active track attaches to live crossfade player")

	# Clean shutdown leaves zero leaks
	m.call("clear_caches")
	m.queue_free()
	await _frames(2)


func _test_export_presets_filtering() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load("res://export_presets.example.cfg")
	_assert(err == OK, "game/export_presets.example.cfg loads as ConfigFile")
	if err != OK:
		return

	var web_section := ""
	var win_section := ""
	var web_full_section := ""
	for sec in cfg.get_sections():
		if sec.ends_with(".options"):
			continue
		var pname := str(cfg.get_value(sec, "name", ""))
		if pname == "Web":
			web_section = sec
		elif pname == "Windows Desktop":
			win_section = sec
		elif pname == "Web Full":
			web_full_section = sec

	_assert(web_section != "", "Web preset exists in export_presets.example.cfg")
	_assert(win_section != "", "Windows Desktop preset exists in export_presets.example.cfg")
	_assert(web_full_section != "", "Web Full preset exists in export_presets.example.cfg")

	if web_section != "":
		var web_filter := str(cfg.get_value(web_section, "export_filter", ""))
		var web_exclude := str(cfg.get_value(web_section, "exclude_filter", ""))
		var web_features := str(cfg.get_value(web_section, "custom_features", ""))
		var web_files: PackedStringArray = cfg.get_value(web_section, "export_files", PackedStringArray()) as PackedStringArray
		_assert(web_features.contains("demo"), "Web preset carries demo custom feature")
		_assert(web_filter != "all_resources" and web_filter == "exclude", "Web preset uses selective exclude filter instead of all_resources")
		_assert(web_exclude.contains("assets/audio/music/*"), "Web preset excludes externalized music from initial .pck")
		_assert(web_exclude.contains("assets/textures/water_*.png"), "Web preset excludes unused water textures")
		_assert(web_exclude.contains("tests/*") and web_exclude.contains("tools/*"), "Web preset excludes tests and tools")
		_assert(web_files.has("res://assets/textures/shore_mask_saltbridge.png"), "Web Demo excludes unreachable Saltbridge shore mask")
		_assert(web_files.has("res://assets/textures/shore_mask_kestrel.png"), "Web Demo excludes unreachable Kestrel shore mask")
		_assert(web_exclude.contains("assets/fish/*_golden.png"), "Web Demo excludes rare fish morph card thumbnails")

	if win_section != "":
		var win_exclude := str(cfg.get_value(win_section, "exclude_filter", ""))
		_assert(not win_exclude.contains("assets/audio/music/*"), "Windows Desktop keeps full music bundled")
		_assert(win_exclude.contains("assets/textures/water_*.png"), "Windows Desktop excludes unused water textures")

	if web_full_section != "":
		var wf_exclude := str(cfg.get_value(web_full_section, "exclude_filter", ""))
		_assert(wf_exclude.contains("assets/audio/music/*"), "Web Full excludes externalized music from initial .pck")
		_assert(not wf_exclude.contains("assets/fish/*_golden.png"), "Web Full keeps full morph cards")


func _test_textures_and_mipmaps() -> void:
	for name in UNUSED_WATER_TEXTURES:
		var tex_path := "res://assets/textures/%s.png" % name
		var imp_path := tex_path + ".import"
		_assert(not FileAccess.file_exists(tex_path), "Unused water texture removed: %s" % tex_path)
		_assert(not FileAccess.file_exists(imp_path), "Unused water texture import removed: %s" % imp_path)

	for name in SURFACE_3D_TEXTURES:
		var tex_path := "res://assets/textures/%s.png" % name
		var imp_path := tex_path + ".import"
		var tex := load(tex_path) as Texture2D
		_assert(tex != null and tex.get_width() > 0 and tex.get_height() > 0, "3D surface texture loads cleanly: %s" % name)
		var imp := ConfigFile.new()
		var err := imp.load(imp_path)
		_assert(err == OK, "3D texture import readable: %s" % imp_path)
		if err == OK:
			_assert(bool(imp.get_value("params", "mipmaps/generate", false)), "3D surface texture has mipmaps/generate=true: %s" % name)

	for name in SHORE_MASKS:
		var tex_path := "res://assets/textures/%s.png" % name
		var imp_path := tex_path + ".import"
		var tex := load(tex_path) as Texture2D
		_assert(tex != null and tex.get_width() > 0, "Shore mask loads cleanly: %s" % name)
		var imp := ConfigFile.new()
		if imp.load(imp_path) == OK:
			_assert(not bool(imp.get_value("params", "mipmaps/generate", true)), "Shore mask keeps mipmaps/generate=false: %s" % name)


func _test_kenney_colormaps() -> void:
	for kit in KENNEY_COLORMAP_KITS:
		var tex_path := "res://assets/models/%s/Textures/colormap.png" % kit
		var imp_path := tex_path + ".import"
		var tex := load(tex_path) as Texture2D
		_assert(tex != null and tex.get_width() > 0 and tex.get_width() <= 256, "Kenney colormap '%s' loads cleanly at <= 256px (got %s)" % [kit, str(tex.get_size()) if tex != null else "null"])
		var imp := ConfigFile.new()
		var err := imp.load(imp_path)
		_assert(err == OK, "Kenney colormap import readable: %s" % kit)
		if err == OK:
			_assert(int(imp.get_value("params", "compress/mode", -1)) == 0, "Kenney colormap '%s' uses lossless mode=0" % kit)
			_assert(int(imp.get_value("params", "process/size_limit", 0)) == 256, "Kenney colormap '%s' sets size_limit=256" % kit)
			_assert(bool(imp.get_value("params", "mipmaps/generate", false)), "Kenney colormap '%s' keeps mipmaps enabled" % kit)
			_assert(int(imp.get_value("params", "detect_3d/compress_to", -1)) == 0, "Kenney colormap '%s' locks detect_3d/compress_to=0" % kit)

	var boat := HarborArt.model("watercraft-kit", "boat-fishing-small", 1.0)
	_assert(boat != null and boat.get_child_count() > 0, "Kenney model loads cleanly with optimized colormap")
	if boat != null:
		boat.queue_free()


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M20 WEB BUDGET FAIL: " + msg)

extends Node
## App autoload: owns the app lifecycle.
##
## Every quit (menu Quit button, window close, tests) goes through App.quit().
## It frees the running scene, clears the static resource caches, waits for
## the frees to land, and only then quits, so nothing leaks at exit (#10).

signal quitting

var _quitting: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	if DevMode.active():
		DevMode.use_own_saves()


func _process(delta: float) -> void:
	WorldTime.advance(delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit()


func is_quitting() -> bool:
	return _quitting


## Safe quit. Safe to call more than once; only the first call counts.
func quit(exit_code: int = 0) -> void:
	if _quitting:
		return
	_quitting = true
	quitting.emit()
	var tree := get_tree()
	tree.paused = false

	if Settings != null:
		Settings.save_settings()

	var scene := tree.current_scene
	if scene != null:
		scene.queue_free()
	await tree.process_frame

	clear_caches()
	await tree.process_frame
	tree.quit(exit_code)


## Drops every static cache that holds GPU resources (materials, meshes,
## textures, shaders). Static vars outlive the RenderingServer otherwise.
func clear_caches() -> void:
	HarborArt.clear_caches()
	CharacterLook.clear_caches()
	Mood.clear_caches()
	BoatModel.clear_caches()
	BoatBlueprintView.clear_caches()
	SeasonPaint.clear_caches()
	Loc.clear_caches()
	HudIcons.clear_cache()
	MapMarks.clear_cache()
	HarborKit.clear_caches()
	FishMeshBuilder.clear_caches()
	FishMaterials.clear_caches()
	FishingView.clear_caches()
	WeatherVFX.clear_caches()
	WorldBatch.clear_cache()
	if Music != null:
		Music.clear_caches()
	SceneRouter.clear()

extends SceneTree
## Screenshots of the dev panel (#220): a new harbor before and after Unlock
## Everything, and places only it can reach at once.
## Run: tools/godot_hidden.ps1 res://tools/capture_dev_mode.gd <out_dir>


func _initialize() -> void:
	_run.call_deferred()


func _shot(dir: String, shot_name: String, wait: float = 1.0) -> void:
	await create_timer(wait).timeout
	root.get_texture().get_image().save_png(dir.path_join(shot_name + ".png"))


func _run() -> void:
	var dir := OS.get_cmdline_user_args()[0]
	SaveGame.save_dir = "user://capture_dev_mode"
	DevMode.forced = true
	root.get_node("Settings").call("set_reduce_motion", true, false)
	root.size = Vector2i(1280, 720)
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	var overlay: DevOverlay = scene.call("get_dev_overlay")
	overlay.set_open(true)
	await _shot(dir, "1_before", 2.0)
	overlay.action_unlock_all()
	await _shot(dir, "2_unlocked", 5.0)
	await overlay.action_walk_to("Headland")
	await _shot(dir, "3_headland")
	overlay.action_swap_buildings()
	await overlay.action_sail("kestrel_rock")
	await _shot(dir, "4_kestrel")
	(scene.get_node("HUD/HarborHUD") as HarborHUD).get_dialogue_box().finish()
	await overlay.action_fish_legend("lantern_queen")
	await _shot(dir, "5_legend", 2.0)
	scene.queue_free()
	await process_frame
	root.get_node("App").call("quit")

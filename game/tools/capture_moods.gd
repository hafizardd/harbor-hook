extends SceneTree
## Dev-only: every feeling on a few people, as one sheet.
## godot_hidden.ps1 res://tools/capture_moods.gd <out.png> [look,look,...] [seconds into the pose] [mouth 0/1]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var looks := args[1].split(",") if args.size() > 1 else PackedStringArray(["pella", "gunnar", "juno_park", "captain_hal"])
	var wait := float(args[2]) if args.size() > 2 else 1.2
	var talks := args.size() > 3 and args[3] == "1"
	var sheet := Image.create_empty(170 * Mood.ALL.size(), 170 * looks.size(), false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#e8dcc2"))
	var rooms: Array[SubViewport] = []
	for look in looks:
		for mood in Mood.ALL:
			var room := SubViewport.new()
			room.size = Vector2i(170, 170)
			room.transparent_bg = true
			room.own_world_3d = true
			room.msaa_3d = Viewport.MSAA_4X
			room.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			root.add_child(room)
			var acting := CharacterActing.of(LookStudio.set_stage(room, look))
			var cam := room.get_camera_3d()
			cam.position = Vector3(0.0, 0.5, 2.25)
			cam.look_at(Vector3(0.0, 0.40, 0.0))
			acting.voice = func() -> bool: return talks
			acting.feel(mood, true)
			rooms.append(room)
	await create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	for i in rooms.size():
		var img := rooms[i].get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		sheet.blend_rect(img, Rect2i(0, 0, 170, 170), Vector2i(i % Mood.ALL.size(), i / Mood.ALL.size()) * 170)
	sheet.save_png(args[0])
	for room in rooms:
		room.queue_free()
	await process_frame
	print("MOODS_OK")
	root.get_node("App").call("quit", 0)

class_name TalkPortrait
extends SubViewport
## The living face on the dialogue card: the speaker in a small room of their own, who
## blinks, talks and acts out the line.

const SIZE := 212

var _look := ""
var _person: Node3D


func _init() -> void:
	name = "TalkPortrait"
	size = Vector2i(SIZE, SIZE)
	transparent_bg = true
	own_world_3d = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED


func show_person(look_id: String, mood: String, speaks: bool, voice: Callable, still: bool) -> void:
	if look_id != _look:
		_look = look_id
		for c in get_children():
			remove_child(c)
			c.queue_free()
		_person = LookStudio.set_stage(self, look_id)
		var cam := get_camera_3d() # a little closer than the still picture, for the face
		cam.position = Vector3(0.0, 0.55, 1.42)
		cam.look_at(Vector3(0.0, 0.485, 0.0))
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var acting := CharacterActing.of(_person)
	if acting != null:
		acting.voice = voice if speaks else Callable()
		acting.still = still
		acting.feel(mood, true)


func stop() -> void:
	render_target_update_mode = SubViewport.UPDATE_DISABLED

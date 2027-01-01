class_name LookStudio
extends SubViewport
## Photographs one character look for its card (#302): head and shoulders in soft warm light
## on a clear background. tools/render_crew_portraits.gd saves the townsfolk and the crew with
## it, CharacterLook.portrait() uses it for the player's own face. Frees itself when done.

signal done(image: Image)

const SIZE := 160

var _id := ""
var _target: ImageTexture


func setup(look_id: String, target: ImageTexture = null) -> void:
	_id = look_id
	_target = target


func _ready() -> void:
	size = Vector2i(SIZE, SIZE)
	transparent_bg = true
	own_world_3d = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	msaa_3d = Viewport.MSAA_4X
	set_stage(self, _id)
	_shoot()


## Light, camera and the person in a viewport of their own.
static func set_stage(room: SubViewport, look_id: String) -> Node3D:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.95, 0.90, 0.82)
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	var world := WorldEnvironment.new()
	world.environment = env
	room.add_child(world)
	_light(room, Color(1.0, 0.95, 0.87), 1.05, Vector3(-28.0, 32.0, 0.0))
	_light(room, Color(0.76, 0.88, 0.98), 0.42, Vector3(-16.0, -140.0, 0.0))
	var person := HarborArt.model("mini-characters", look_id, 1.0)
	person.rotation_degrees.y = 22.0
	room.add_child(person)
	HarborArt.play_anim(person, "idle", 0.0)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.near = 0.05
	cam.far = 20.0
	room.add_child(cam)
	cam.position = Vector3(0.0, 0.55, 1.62)
	cam.look_at(Vector3(0.0, 0.505, 0.0))
	cam.current = true
	return person


static func _light(room: SubViewport, color: Color, energy: float, degrees: Vector3) -> void:
	var sun := DirectionalLight3D.new()
	sun.light_color = color
	sun.light_energy = energy
	sun.rotation_degrees = degrees
	room.add_child(sun)


func _shoot() -> void:
	for _i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_texture().get_image()
	if img != null and not img.is_empty():
		img.convert(Image.FORMAT_RGBA8)
		if _target != null:
			_target.update(img)
		done.emit(img)
	queue_free()

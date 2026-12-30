class_name WorldTime
extends RefCounted
## The harbor's own time (#309). Everything that moves in the world (sea, flags,
## smoke, birds, boats, particles) asks here how much time passed, so Pause stops
## all of it in one place. The camera, the HUD and pop-ups keep real time.

## Shaders read this global uniform instead of TIME.
const SHADER_PARAM := &"world_time"
## Shader sines lose precision in very large numbers, so the clock starts over.
const WRAP_SECONDS := 7200.0

static var frozen: bool = false
static var seconds: float = 0.0


## Real frame time, or nothing at all while the harbor is paused.
static func scaled(delta: float) -> float:
	return 0.0 if frozen else delta


## Moves the shaders on. App calls this once a frame, in every scene.
static func advance(delta: float) -> void:
	if frozen:
		return
	seconds = fposmod(seconds + delta, WRAP_SECONDS)
	RenderingServer.global_shader_parameter_set(SHADER_PARAM, seconds)


## Stops or starts every particle cloud below `root`.
static func freeze_particles(root: Node, on: bool) -> void:
	for node in root.find_children("*", "CPUParticles3D", true, false):
		var cloud := node as CPUParticles3D
		if on and not cloud.has_meta("live_speed"):
			cloud.set_meta("live_speed", cloud.speed_scale)
			cloud.speed_scale = 0.0
		elif not on and cloud.has_meta("live_speed"):
			cloud.speed_scale = float(cloud.get_meta("live_speed"))
			cloud.remove_meta("live_speed")

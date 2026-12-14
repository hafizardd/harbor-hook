extends SceneTree
## Bakes game/assets/textures/shore_mask.png for the harbor water shader (M11 #49).
## World bounds: x and z in [-48, 48] (96 x 96 m). Pixel (px, py) centre maps to
## uv = ((px + 0.5) / N, (py + 0.5) / N) -> world x = -48 + u * 96, z = -48 + v * 96
## (the shader uses the same mapping with shore_bounds = (-48, -48, 96, 96)).
## R = clamp(-sdf / 12, 0, 1): 0 at/inside land, 1 at >= 12 m offshore; border pixels are 1.
## G = land mask (1 on land, 0 in water) for debugging. B = 0. A = 255.
## Run: godot --headless --path game -s res://tools/bake_shore_mask.gd

const IslandSetScript := preload("res://scripts/island_set.gd")
const OUT_PATH := "res://assets/textures/shore_mask.png"
const SIZE := 512


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var min_x: float = IslandSetScript.SHORE_MIN.x
	var min_z: float = IslandSetScript.SHORE_MIN.y
	var width: float = IslandSetScript.SHORE_SIZE.x
	var depth: float = IslandSetScript.SHORE_SIZE.y
	var fade: float = IslandSetScript.SHORE_FADE
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for py in range(SIZE):
		var wz := min_z + (float(py) + 0.5) / float(SIZE) * depth
		for px in range(SIZE):
			var wx := min_x + (float(px) + 0.5) / float(SIZE) * width
			var sd := IslandSetScript.island_sdf(wx, wz)
			var r := clampf(-sd / fade, 0.0, 1.0)
			if px == 0 or py == 0 or px == SIZE - 1 or py == SIZE - 1:
				r = 1.0
			var g := 1.0 if sd > 0.0 else 0.0
			img.set_pixel(px, py, Color(r, g, 0.0, 1.0))
	var out := ProjectSettings.globalize_path(OUT_PATH)
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var err := img.save_png(out)
	if err != OK:
		printerr("bake_shore_mask: save failed (%d) -> %s" % [err, out])
		quit(1)
		return
	print("SHORE_MASK_BAKED: %s (%dx%d) bounds x,z in [%.0f, %.0f] + %.0f, fade %.0f m" % [OUT_PATH, SIZE, SIZE, min_x, min_x + width, width, fade])
	quit(0)

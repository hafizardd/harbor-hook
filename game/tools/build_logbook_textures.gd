extends SceneTree
## Bakes the two painted textures of the Logbook (#272): the page paper (it repeats)
## and the watercolor wash behind a fish (grey, tinted by the water it lives in).
## Everything else in the book is drawn from code in ui/logbook_art.gd.
##
## Run: godot --headless --path game -s res://tools/build_logbook_textures.gd

const OUT_DIR := "res://assets/logbook"
const WASH := Vector2i(784, 448)


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_paper().save_png(ProjectSettings.globalize_path(OUT_DIR.path_join("paper.png")))
	_watercolor().save_png(ProjectSettings.globalize_path(OUT_DIR.path_join("watercolor.png")))
	print("LOGBOOK_TEXTURES_OK")
	quit(0)


func _noise(seed_value: int, cell_px: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0 / cell_px
	noise.fractal_octaves = octaves
	return noise


## Warm blotches, like old paper held against the light.
func _paper() -> Image:
	var side := 512
	var blots := _noise(11, 150.0, 4).get_seamless_image(side, side)
	var out := Image.create(side, side, false, Image.FORMAT_RGB8)
	for y in side:
		for x in side:
			var v := blots.get_pixel(x, y).r
			out.set_pixel(x, y, Color(1.0, 1.0, 1.0).lerp(Color(0.955, 0.905, 0.805), v * 0.85))
	return out


func _watercolor() -> Image:
	var tear := _noise(5, 70.0, 4)
	var fray := _noise(6, 14.0, 2)
	var wash := _noise(7, 190.0, 4)
	var bloom := _noise(8, 120.0, 3)
	var out := Image.create(WASH.x, WASH.y, false, Image.FORMAT_RGBA8)
	for y in WASH.y:
		for x in WASH.x:
			var edge := minf(minf(x, WASH.x - 1 - x), minf(y, WASH.y - 1 - y))
			var inside := edge - 17.0 - tear.get_noise_2d(x, y) * 24.0 - fray.get_noise_2d(x, y) * 5.0
			var alpha := smoothstep(0.0, 3.0, inside)
			var light := 0.90 + wash.get_noise_2d(x, y * 1.8) * 0.20
			light -= 0.26 * exp(-maxf(inside, 0.0) / 5.0) # pigment gathers at the edge
			light -= 0.06 * exp(-absf(bloom.get_noise_2d(x, y)) * 12.0)
			light -= 0.07 * float(y) / WASH.y
			light = clampf(light, 0.0, 1.0)
			out.set_pixel(x, y, Color(light, light, light, alpha))
	return out

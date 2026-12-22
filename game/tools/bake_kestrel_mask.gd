extends SceneTree
## Bakes game/assets/textures/shore_mask_kestrel.png, the Kestrel Rock shoreline
## for the harbor water shader. Same layout as tools/bake_shore_mask.gd: world
## x and z in [-48, 48], R = offshore distance / 12 m (0 on land), G = land mask.
## Rerun after changing KestrelSet.MASSES.
## Run: godot --headless --path game -s res://tools/bake_kestrel_mask.gd

const KestrelSetScript := preload("res://scripts/kestrel_set.gd")
const OUT_PATH := "res://assets/textures/shore_mask_kestrel.png"
const SIZE := 512
const WORLD := Rect2(-48.0, -48.0, 96.0, 96.0)
const FADE := 12.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var polygons := KestrelSetScript.shoreline_polygons()
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for py in SIZE:
		for px in SIZE:
			var p := WORLD.position + Vector2(float(px) + 0.5, float(py) + 0.5) / float(SIZE) * WORLD.size
			var sd := KestrelSetScript.shore_sdf(p, polygons)
			var r := clampf(-sd / FADE, 0.0, 1.0)
			if px == 0 or py == 0 or px == SIZE - 1 or py == SIZE - 1:
				r = 1.0
			img.set_pixel(px, py, Color(r, 1.0 if sd > 0.0 else 0.0, 0.0, 1.0))
	var err := img.save_png(ProjectSettings.globalize_path(OUT_PATH))
	if err != OK:
		printerr("bake_kestrel_mask: save failed (%d)" % err)
		quit(1)
		return
	print("KESTREL_MASK_BAKED: %s (%dx%d)" % [OUT_PATH, SIZE, SIZE])
	quit(0)

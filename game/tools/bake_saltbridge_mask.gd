extends SceneTree
## Bakes game/assets/textures/shore_mask_saltbridge.png for the harbor water shader (M16).
## Same encoding as bake_shore_mask.gd (R = offshore distance, G = land), over
## SaltbridgeSet.MASK_BOUNDS. The mainland runs past the map edge, so the border keeps
## its real values instead of being forced to open water.
## Run: godot --headless --path game -s res://tools/bake_saltbridge_mask.gd

const OUT_PATH := "res://assets/textures/shore_mask_saltbridge.png"
const SIZE := 512


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var bounds := SaltbridgeSet.MASK_BOUNDS
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for py in SIZE:
		var z := bounds.y + (float(py) + 0.5) / float(SIZE) * bounds.w
		for px in SIZE:
			var x := bounds.x + (float(px) + 0.5) / float(SIZE) * bounds.z
			var sd := SaltbridgeSet.land_sdf(x, z)
			img.set_pixel(px, py, Color(clampf(-sd / SaltbridgeSet.MASK_FADE, 0.0, 1.0), 1.0 if sd > 0.0 else 0.0, 0.0, 1.0))
	var err := img.save_png(ProjectSettings.globalize_path(OUT_PATH))
	if err != OK:
		printerr("bake_saltbridge_mask: save failed (%d)" % err)
		quit(1)
		return
	print("SHORE_MASK_BAKED: %s" % OUT_PATH)
	quit(0)

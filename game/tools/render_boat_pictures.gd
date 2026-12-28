extends "res://tools/render_gear_pictures.gd"
## Renders the four hulls from the side (#271, #276) into game/assets/boats/, from
## the same BoatModel the harbor shows. Used by the Quest Journal and the Sea Chart.
##
## Run hidden, then import the new files:
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/render_boat_pictures.gd game/assets/boats
##   godot --headless --path game --import


func _jobs() -> Dictionary:
	var jobs: Dictionary = {}
	for hull: String in BoatModel.HULLS:
		jobs[hull] = func() -> Node3D: return BoatModel.create(hull, {})
	return jobs


func _size(_kind: String) -> Vector2i:
	return Vector2i(280, 200)


func _view(_kind: String) -> Vector3:
	return Vector3(0.0, 0.14, 1.0)

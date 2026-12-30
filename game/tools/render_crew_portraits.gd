extends SceneTree
## Saves a face for every townsperson and crew member of data/looks.json into
## game/assets/crew/<look id>.png (transparent, 160 px, see LookStudio). Villagers on the
## street have no card and get no picture. Run it again after changing a look:
##   tools/godot_hidden.ps1 res://tools/render_crew_portraits.gd


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var dir := ProjectSettings.globalize_path("res://assets/crew").trim_suffix("/")
	var ids: Array = (CharacterLook.data()["looks"] as Dictionary).keys().filter(func(id: String) -> bool: return not id.begins_with("villager"))
	var saved := 0
	for id: String in ids:
		var studio := LookStudio.new()
		studio.setup(id)
		root.add_child(studio)
		var img: Image = await studio.done
		if img.save_png("%s/%s.png" % [dir, id]) == OK:
			saved += 1
	await process_frame
	print("CREW_PORTRAITS_OK (%d/%d)" % [saved, ids.size()])
	root.get_node("App").call("quit", 0 if saved == ids.size() else 1)

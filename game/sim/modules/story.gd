class_name SimStory
extends SimModule
## Placeholder for the main story: chapters, scenes and endings (M13, M15). Holds no state yet; it exists so the facade,
## tick order and save format already have a slot for it.


func module_id() -> String:
	return "story"

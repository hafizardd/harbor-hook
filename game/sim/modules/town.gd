class_name SimTown
extends SimModule
## Placeholder for town restoration projects and friendship (M13, M15). Holds no state yet; it exists so the facade,
## tick order and save format already have a slot for it.


func module_id() -> String:
	return "town"

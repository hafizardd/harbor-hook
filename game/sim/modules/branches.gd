class_name SimBranches
extends SimModule
## Placeholder for branch harbors and their managers (M16). Holds no state yet; it exists so the facade,
## tick order and save format already have a slot for it.


func module_id() -> String:
	return "branches"

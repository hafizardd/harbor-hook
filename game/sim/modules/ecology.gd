class_name SimEcology
extends SimModule
## Placeholder for fish stock per ground, overfishing and recovery (M14). Holds no state yet; it exists so the facade,
## tick order and save format already have a slot for it.


func module_id() -> String:
	return "ecology"

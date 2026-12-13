class_name SimWeather
extends SimModule
## Placeholder for daily weather, forecasts and storms (M14). Holds no state yet; it exists so the facade,
## tick order and save format already have a slot for it.


func module_id() -> String:
	return "weather"

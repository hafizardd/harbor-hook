class_name SavesPanel
extends HudPanel
## Save and load from the top bar: the same slot picker as in the menus.

var _picker: SaveSlotPicker


func _init() -> void:
	panel_id = "saves"


func get_title() -> String:
	return "Save & Load"


func open() -> void:
	_picker = null # read the files again
	super.open()


## A passing day must not wipe a question the player is reading.
func refresh() -> void:
	if _picker == null:
		super.refresh()


func _build(_box: VBoxContainer) -> void:
	var settings := get_node_or_null("/root/Settings")
	var mins: int = int(settings.call("get_autosave_minutes")) if settings != null else 5
	var note_text: String = "Pick the slot yourself. Autosave is off (change it in Settings)." if mins <= 0 \
		else Loc.f("Pick the slot yourself. The autosave writes itself every %d min and when a chapter starts.", mins)
	add_label(note_text, HarborHUD.INK_MUTED, true).add_theme_font_size_override("font_size", 12)
	_picker = SaveSlotPicker.new(SaveSlotPicker.Mode.MANAGE)
	_picker.current_slot = sim.current_slot
	_picker.loses_progress = hud.has_unsaved_progress
	_picker.write_confirmed.connect(func(slot: String) -> void:
		if hud.save_to_slot(slot):
			_picker.mark_saved(slot)
	)
	_picker.load_confirmed.connect(func(slot: String, _path: String) -> void: hud.load_from_slot(slot))
	content.add_child(_picker)
	_picker.focus_first()

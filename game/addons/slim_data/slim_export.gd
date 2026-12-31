@tool
extends EditorExportPlugin
## Takes the white space between the values out of our JSON files on export. Works on
## the text, so numbers and their order stay exactly as they were written.


func _get_name() -> String:
	return "SlimData"


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if not path.begins_with("res://data/") or path.get_extension() != "json":
		return
	var between := RegEx.create_from_string("(\"(?:[^\"\\\\]|\\\\.)*\")|\\s+")
	var slim := between.sub(FileAccess.get_file_as_string(path), "$1", true)
	skip()
	add_file(path, slim.to_utf8_buffer(), false)

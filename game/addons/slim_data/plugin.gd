@tool
extends EditorPlugin

const SlimExport := preload("res://addons/slim_data/slim_export.gd")

var _export: EditorExportPlugin


func _enter_tree() -> void:
	_export = SlimExport.new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null

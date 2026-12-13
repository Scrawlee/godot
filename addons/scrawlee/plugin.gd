@tool
extends EditorPlugin
## Adds the `Scrawlee` autoload and copies `res://scrawlee.yml` next to the
## exported page (Scrawlee reads it at the root of what you publish).

const AUTOLOAD := "Scrawlee"
const ExportPlugin := preload("res://addons/scrawlee/export_plugin.gd")

var _export: EditorExportPlugin


func _enable_plugin() -> void:
	add_autoload_singleton(AUTOLOAD, "res://addons/scrawlee/scrawlee.gd")


func _disable_plugin() -> void:
	remove_autoload_singleton(AUTOLOAD)


func _enter_tree() -> void:
	_export = ExportPlugin.new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null

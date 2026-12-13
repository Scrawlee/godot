@tool
extends EditorExportPlugin
## Web exports: copies `res://scrawlee.yml` into the export folder, next to
## the page, where Scrawlee (and the local mode of "Run in Browser") reads it.

const SOURCE := "res://scrawlee.yml"

var _folder := ""


func _get_name() -> String:
	return "Scrawlee"


func _export_begin(features: PackedStringArray, _is_debug: bool, path: String, _flags: int) -> void:
	_folder = path.get_base_dir() if features.has("web") else ""


func _export_end() -> void:
	if _folder == "":
		return
	if not FileAccess.file_exists(SOURCE):
		push_warning("Scrawlee: no res://scrawlee.yml, so this export declares no cloud data.")
		return
	var text := FileAccess.get_file_as_string(SOURCE)
	var f := FileAccess.open(_folder.path_join("scrawlee.yml"), FileAccess.WRITE)
	if f == null:
		push_error("Scrawlee: cannot write scrawlee.yml into %s" % _folder)
		return
	f.store_string(text)
	f.close()
	_folder = ""

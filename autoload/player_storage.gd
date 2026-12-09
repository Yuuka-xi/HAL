extends Node

# 有些安卓沙箱允许平台 API 写入私有数据，却无法用原生文件路径创建 user://。
var preferences: Object

func _ready() -> void:
	if Engine.has_singleton("AndroidRuntime"):
		var activity: Object = Engine.get_singleton("AndroidRuntime").getActivity()
		if activity != null:
			preferences = activity.getSharedPreferences("hal_player_data", 0)

func _has_backup(path: String) -> bool:
	return preferences != null and preferences.contains(path)

func exists(path: String) -> bool:
	return _has_backup(path) or FileAccess.file_exists(path)

func read_text(path: String) -> String:
	if _has_backup(path):
		return preferences.getString(path, "")
	if FileAccess.file_exists(path):
		return FileAccess.get_file_as_string(path)
	return ""

func write_text(path: String, text: String) -> Error:
	# 已经使用备用存储的记录继续写在同一处，避免下次读到旧版本。
	if not _has_backup(path):
		var error := _write_file(path, text)
		if error == OK or preferences == null:
			return error
	var editor: Object = preferences.edit()
	editor.putString(path, text)
	return OK if editor.commit() else ERR_FILE_CANT_WRITE

func _write_file(path: String, text: String) -> Error:
	var parent := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent):
		var error := DirAccess.make_dir_recursive_absolute(parent)
		if error != OK:
			return error
	var pending := path + ".tmp"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written := file.store_string(text)
	file.flush()
	var error := file.get_error()
	file.close()
	if written and error == OK:
		error = DirAccess.rename_absolute(pending, path)
	if not written or error != OK:
		DirAccess.remove_absolute(pending)
		return error if error != OK else ERR_FILE_CANT_WRITE
	return OK

func erase(path: String) -> Error:
	if FileAccess.file_exists(path):
		var error := DirAccess.remove_absolute(path)
		if error != OK:
			return error
	if _has_backup(path):
		var editor: Object = preferences.edit()
		editor.remove(path)
		if not editor.commit():
			return ERR_FILE_CANT_WRITE
	return OK

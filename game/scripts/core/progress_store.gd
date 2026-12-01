class_name ProgressStore
extends RefCounted

const SAVE_PATH: String = "user://level_progress.json"


static func load_progress() -> Dictionary:
	var progress: Dictionary = {
		"played": false,
		"last_level": "",
		"best_score": 0,
	}
	if not FileAccess.file_exists(SAVE_PATH):
		return progress

	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_warning("读取游戏进度失败：%s" % error_string(FileAccess.get_open_error()))
		return progress

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_warning("游戏进度文件格式无效，已使用默认值")
		return progress

	var data: Dictionary = parsed as Dictionary
	progress["played"] = is_same(data.get("played"), true)
	progress["last_level"] = _normalize_level_id(data.get("last_level", ""))
	var best: Variant = data.get("best_score")
	if best is int or best is float:
		progress["best_score"] = maxi(0, int(best))
	return progress


static func save_progress(progress: Dictionary) -> Error:
	var normalized: Dictionary = {
		"played": bool(progress.get("played", false)),
		"last_level": _normalize_level_id(progress.get("last_level", "")),
		"best_score": maxi(0, int(progress.get("best_score", 0))),
	}
	var temporary := SAVE_PATH + ".tmp"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	if not file.store_string(JSON.stringify(normalized, "\t")):
		return ERR_FILE_CANT_WRITE
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		return error
	return DirAccess.rename_absolute(temporary, SAVE_PATH)


static func mark_level_started(level_id: String) -> Error:
	var progress: Dictionary = load_progress()
	progress["played"] = true
	progress["last_level"] = _normalize_level_id(level_id)
	return save_progress(progress)


static func record_level_finished(level_id: String, score: int) -> Error:
	var progress: Dictionary = load_progress()
	progress["played"] = true
	progress["last_level"] = _normalize_level_id(level_id)
	progress["best_score"] = maxi(int(progress["best_score"]), score)
	return save_progress(progress)


static func _normalize_level_id(value: Variant) -> String:
	return value.strip_edges() if value is String else ""

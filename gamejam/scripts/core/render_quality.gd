extends RefCounted

const SETTINGS_PATH: String = "user://game_settings.json"
const SUBVIEWPORT_GROUP := &"render_quality_subviewport"
const DEFAULT_QUALITY_INDEX: int = 2
const RENDER_SCALES := [3, 2, 1]

static var _quality_index: int = DEFAULT_QUALITY_INDEX
static var _loaded_from_settings: bool = false


static func get_quality_index() -> int:
	return _quality_index


static func get_render_scale() -> int:
	return int(RENDER_SCALES[_quality_index])


static func normalize_quality_index(value: Variant) -> int:
	if (value is int or value is float) and is_finite(float(value)):
		return int(clampf(float(value), 0.0, float(RENDER_SCALES.size() - 1)))
	return DEFAULT_QUALITY_INDEX


static func read_quality_index(data: Dictionary) -> int:
	return normalize_quality_index(data.get("render_quality", DEFAULT_QUALITY_INDEX))


static func set_quality_index(index: int, tree: SceneTree = null) -> void:
	_quality_index = normalize_quality_index(index)
	_loaded_from_settings = true
	if tree != null:
		apply_to_tree(tree)


static func load_from_settings(path: String = SETTINGS_PATH) -> int:
	_quality_index = read_quality_index(read_settings(path))
	_loaded_from_settings = true
	return _quality_index


static func ensure_loaded(path: String = SETTINGS_PATH) -> int:
	if not _loaded_from_settings:
		load_from_settings(path)
	return _quality_index


static func load_and_apply(tree: SceneTree, path: String = SETTINGS_PATH) -> void:
	load_from_settings(path)
	apply_to_tree(tree)


static func save_quality_index(index: int, path: String = SETTINGS_PATH) -> bool:
	if path.strip_edges().is_empty():
		return false
	var data: Dictionary = read_settings(path)
	data["render_quality"] = normalize_quality_index(index)
	var temporary := path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	var stored: bool = file.store_string(JSON.stringify(data, "  ", true))
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if not stored or write_error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		return false
	var abs_tmp: String = ProjectSettings.globalize_path(temporary)
	var abs_dst: String = ProjectSettings.globalize_path(path)
	if DirAccess.rename_absolute(abs_tmp, abs_dst) == OK:
		return true
	# Windows fallback if target exists and rename_absolute refuses overwrite
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(abs_dst)
	return DirAccess.rename_absolute(abs_tmp, abs_dst) == OK


static func quality_label(index: int = DEFAULT_QUALITY_INDEX) -> String:
	match normalize_quality_index(index):
		0:
			return "省电 · 1/3 3D"
		1:
			return "均衡 · 1/2 3D"
		_:
			return "清晰 · 原生 3D"


static func quality_tooltip() -> String:
	return "向左降低 3D 实际渲染分辨率，向右提高；界面与热区保持原位"


static func apply_to_tree(tree: SceneTree) -> void:
	if tree == null or tree.root == null:
		return
	for node: Node in tree.get_nodes_in_group(SUBVIEWPORT_GROUP):
		if node.has_method("set_render_scale"):
			node.set_render_scale(get_render_scale())


static func read_settings(path: String) -> Dictionary:
	if path.strip_edges().is_empty() or not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var source: String = file.get_as_text()
	var read_error: Error = file.get_error()
	file.close()
	if read_error != OK and read_error != ERR_FILE_EOF:
		return {}
	var parsed: Variant = JSON.parse_string(source)
	return parsed as Dictionary if parsed is Dictionary else {}

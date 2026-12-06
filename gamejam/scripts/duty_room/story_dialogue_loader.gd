extends RefCounted

const STORY_PATH := "res://data/story_dialogues.json"
const USER_STORY_PATH := "user://story_dialogues.json"
const ACTIONS: Array[String] = ["start_level", "close"]
const BOX_TYPES: Array[String] = ["normal", "phone", "monologue", "sleep"]
const POINTER_TARGETS: Array[String] = ["", "none", "phone", "door", "book", "papers", "bulb", "shop", "character"]


class LoadResult extends RefCounted:
	var episodes: Dictionary = {}
	var monologues: Dictionary[String, PackedStringArray] = {}
	var errors: PackedStringArray = []


static func active_story_path() -> String:
	return USER_STORY_PATH if FileAccess.file_exists(USER_STORY_PATH) else STORY_PATH


static func load_from_file(path: String = "") -> LoadResult:
	var resolved := active_story_path() if path.is_empty() else path
	var file := FileAccess.open(resolved, FileAccess.READ)
	var result := LoadResult.new()
	if file == null:
		result.errors.append("无法打开剧本 %s：%s" % [resolved, error_string(FileAccess.get_open_error())])
		return result
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		result.errors.append("%s 第 %d 行：%s" % [resolved, json.get_error_line(), json.get_error_message()])
		return result
	return parse_dict(json.data)


static func load_raw_dict(path: String = "") -> Dictionary:
	var resolved := active_story_path() if path.is_empty() else path
	if not FileAccess.file_exists(resolved):
		return {}
	var file := FileAccess.open(resolved, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return (parsed as Dictionary).duplicate(true) if parsed is Dictionary else {}


static func save_to_file(raw: Dictionary, path: String = USER_STORY_PATH) -> Error:
	var check := parse_dict(raw)
	if not check.errors.is_empty():
		return ERR_INVALID_DATA
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	if not file.store_string(JSON.stringify(raw, "  ", true)):
		file.close()
		return ERR_FILE_CANT_WRITE
	file.flush()
	var err := file.get_error()
	file.close()
	if err != OK:
		return err
	var abs_tmp := ProjectSettings.globalize_path(temporary)
	var abs_dst := ProjectSettings.globalize_path(path)
	var renamed := DirAccess.rename_absolute(abs_tmp, abs_dst)
	if renamed != OK and FileAccess.file_exists(path):
		DirAccess.remove_absolute(abs_dst)
		renamed = DirAccess.rename_absolute(abs_tmp, abs_dst)
	return renamed


static func parse_dict(raw: Variant) -> LoadResult:
	var result := LoadResult.new()
	if not raw is Dictionary or not raw.get("episodes") is Dictionary or raw["episodes"].is_empty():
		result.errors.append("剧本必须包含非空的 episodes 对象")
		return result
	var episodes: Dictionary = raw["episodes"]
	for id: Variant in episodes:
		var episode: Variant = episodes[id]
		if not _has_text(id) or not episode is Dictionary:
			result.errors.append("剧集 ID 必须为非空字符串，剧集内容必须为对象")
			continue
		if _validate_episode(id, episode, result.errors):
			result.episodes[id] = episode
	var monologues: Variant = raw.get("monologues", {})
	if not monologues is Dictionary:
		result.errors.append("monologues 必须为对象")
		return result
	for group: String in ["round_1", "round_2", "round_3"]:
		if not monologues.has(group):
			continue
		var lines: Variant = monologues[group]
		if not lines is Array or lines.is_empty() or not lines.all(_has_text):
			result.errors.append("monologues.%s 必须为非空台词数组" % group)
			continue
		result.monologues[group] = PackedStringArray(lines)
	return result


static func _validate_episode(id: String, episode: Dictionary, errors: PackedStringArray) -> bool:
	var previous_errors := errors.size()
	var nodes_raw: Variant = episode.get("nodes")
	if not nodes_raw is Dictionary or nodes_raw.is_empty():
		errors.append("%s.nodes 必须为非空对象" % id)
		return false
	var nodes: Dictionary = nodes_raw
	if not _is_node_ref(episode.get("start_node"), nodes):
		errors.append("%s.start_node 必须引用已存在的节点" % id)
	if episode.get("default_end_action") not in ACTIONS:
		errors.append("%s.default_end_action 必须为 start_level 或 close" % id)
	for node_id: Variant in nodes:
		var node: Variant = nodes[node_id]
		var path := "%s.nodes.%s" % [id, node_id]
		if not _has_text(node_id) or not node is Dictionary:
			errors.append("%s 必须有有效的节点 ID 和对象内容" % path)
			continue
		_validate_node(path, node, nodes, errors)
	return previous_errors == errors.size()


static func _validate_node(path: String, node: Dictionary, nodes: Dictionary, errors: PackedStringArray) -> void:
	if not node.get("speaker") is String:
		errors.append("%s.speaker 必须为字符串" % path)
	for key: String in ["text", "mood"]:
		if not _has_text(node.get(key)):
			errors.append("%s.%s 必须为非空字符串" % [path, key])
	var transition_count := int(node.has("next")) + int(node.has("choices")) + int(node.has("action"))
	if transition_count > 1:
		errors.append("%s 只能指定一种后续动作（next、choices 或 action）" % path)
	if node.has("next") and not _is_node_ref(node["next"], nodes):
		errors.append("%s.next 必须引用已存在的节点" % path)
	if node.has("action") and node["action"] not in ACTIONS:
		errors.append("%s.action 必须为 start_level 或 close" % path)
	if not node.has("choices"):
		return
	var choices: Variant = node["choices"]
	if not choices is Array or choices.is_empty():
		errors.append("%s.choices 必须为非空数组" % path)
		return
	for choice: Variant in choices:
		if not choice is Dictionary or not _has_text(choice.get("label")) or not _is_node_ref(choice.get("next"), nodes):
			errors.append("%s.choices 的每个选项必须有非空 label 和有效 next" % path)


static func _has_text(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()


static func _is_node_ref(value: Variant, nodes: Dictionary) -> bool:
	return _has_text(value) and nodes.has(value)

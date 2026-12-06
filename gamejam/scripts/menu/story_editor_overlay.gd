extends Control

## 阶段 12：开发者版首页 F2 线性剧情编辑器
## 管理第 1–3 关车前/车后（6 段）+ 第 4 关车前（1 段），共 7 段线性剧情。
## 仅开发者/制谱版在首页按 F2 开放，玩家版屏蔽。

const StoryLoader = preload("res://scripts/duty_room/story_dialogue_loader.gd")
const UI_FONT_PATH := "res://assets/fonts/KeinanMaruPopJP.ttf"
const UI_FONT_FALLBACK_PATH := "res://assets/fonts/KeinanPop.ttf"
const SHOP_FONT_PATH := "res://assets/fonts/SumrSans.ttf"

const SEGMENTS: Array[Dictionary] = [
	{"id": "level1_intro", "label": "第 1 关 · 开车前", "end_action": "start_level"},
	{"id": "return_home_round2", "label": "第 1 关 · 开车后", "end_action": "close"},
	{"id": "level2_before", "label": "第 2 关 · 开车前", "end_action": "start_level"},
	{"id": "level2_after", "label": "第 2 关 · 开车后", "end_action": "close"},
	{"id": "level3_before", "label": "第 3 关 · 开车前", "end_action": "start_level"},
	{"id": "level3_after", "label": "第 3 关 · 开车后", "end_action": "close"},
	{"id": "level4_before", "label": "第 4 关 · 开车前", "end_action": "start_level"},
]

const SPEAKERS: Array[Dictionary] = [
	{"id": "", "label": "主角（空说话方）"},
	{"id": "电话", "label": "电话"},
	{"id": "旁白", "label": "旁白"},
]

const BOX_TYPES: Array[Dictionary] = [
	{"id": "normal", "label": "普通三帧框"},
	{"id": "phone", "label": "电话静态框"},
	{"id": "monologue", "label": "独白框"},
	{"id": "sleep", "label": "睡眠表达"},
]

const MOODS: Array[String] = ["neutral", "alert", "quiet", "sleep"]

var _raw_data: Dictionary = {}
var _current_segment_index: int = 0
var _lines: Array[Dictionary] = []
var _selected_line_index: int = -1
var _preview_index: int = -1
var _syncing := false

var _segment_picker: OptionButton
var _line_list: ItemList
var _speaker_option: OptionButton
var _box_option: OptionButton
var _mood_option: OptionButton
var _pose_edit: LineEdit
var _text_edit: TextEdit
var _preview_label: Label
var _status_label: Label
var _ui_built := false


func _ready() -> void:
	_ensure_ui()
	hide()


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	name = "StoryEditorOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_ui_font()
	_build_ui()


func _apply_ui_font() -> void:
	if not ResourceLoader.exists(UI_FONT_PATH):
		return
	var primary := load(UI_FONT_PATH) as Font
	if primary == null:
		return
	var fbs: Array[Font] = []
	for fb_path: String in [UI_FONT_FALLBACK_PATH, SHOP_FONT_PATH]:
		if ResourceLoader.exists(fb_path):
			var fb := load(fb_path) as Font
			if fb != null:
				fbs.append(fb)
	var font_to_use: Font = primary
	if primary is FontFile and not fbs.is_empty():
		var copy := (primary as FontFile).duplicate() as FontFile
		copy.fallbacks = fbs
		font_to_use = copy
	var t := Theme.new()
	t.default_font = font_to_use
	t.default_font_size = 16
	theme = t


func open_editor() -> void:
	_ensure_ui()
	_reload_from_disk()
	show()


func close_editor() -> void:
	hide()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.05, 0.07, 0.88)
	add_child(dim)

	var frame := PanelContainer.new()
	frame.position = Vector2(36, 28)
	frame.size = Vector2(968, 664)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#111b24")
	style.border_color = Color("#3e5c6b")
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(14)
	frame.add_theme_stylebox_override("panel", style)
	add_child(frame)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 10)
	frame.add_child(root_box)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root_box.add_child(header)

	var title := Label.new()
	title.text = "开发者剧情编辑器 [F2]  (对话中按 F6 跳过)"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color("#e2f1ef"))
	header.add_child(title)

	_segment_picker = OptionButton.new()
	_segment_picker.custom_minimum_size = Vector2(210, 30)
	for seg: Dictionary in SEGMENTS:
		_segment_picker.add_item(str(seg.label))
	_segment_picker.item_selected.connect(_on_segment_selected)
	header.add_child(_segment_picker)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	_add_btn(header, "保存全部", _save_all)
	_add_btn(header, "重读文件", _reload_from_disk)
	_add_btn(header, "关闭 [Esc]", close_editor)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root_box.add_child(body)

	# Left: line list + ordering buttons
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(360, 0)
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)

	var list_ops := HBoxContainer.new()
	list_ops.add_theme_constant_override("separation", 6)
	left.add_child(list_ops)
	_add_btn(list_ops, "＋ 新增台词", _add_line)
	_add_btn(list_ops, "删除", _delete_line)
	_add_btn(list_ops, "上移", _move_line.bind(-1))
	_add_btn(list_ops, "下移", _move_line.bind(1))

	_line_list = ItemList.new()
	_line_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_line_list.item_selected.connect(_on_line_selected)
	left.add_child(_line_list)

	# Right: inspector + preview
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	body.add_child(right)

	var meta_row1 := HBoxContainer.new()
	meta_row1.add_theme_constant_override("separation", 8)
	right.add_child(meta_row1)

	meta_row1.add_child(_make_label("说话方"))
	_speaker_option = OptionButton.new()
	for sp: Dictionary in SPEAKERS:
		_speaker_option.add_item(str(sp.label))
	_speaker_option.item_selected.connect(func(_i: int) -> void: _commit_current_line())
	meta_row1.add_child(_speaker_option)

	meta_row1.add_child(_make_label("框类型"))
	_box_option = OptionButton.new()
	for bt: Dictionary in BOX_TYPES:
		_box_option.add_item(str(bt.label))
	_box_option.item_selected.connect(func(_i: int) -> void: _commit_current_line())
	meta_row1.add_child(_box_option)

	var meta_row2 := HBoxContainer.new()
	meta_row2.add_theme_constant_override("separation", 8)
	right.add_child(meta_row2)

	meta_row2.add_child(_make_label("情绪/状态"))
	_mood_option = OptionButton.new()
	for m: String in MOODS:
		_mood_option.add_item(m)
	_mood_option.item_selected.connect(func(_i: int) -> void: _commit_current_line())
	meta_row2.add_child(_mood_option)

	meta_row2.add_child(_make_label("立绘图层/键"))
	_pose_edit = LineEdit.new()
	_pose_edit.placeholder_text = "例如：日常2 / 写字（留空沿用默认）"
	_pose_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pose_edit.text_changed.connect(func(_t: String) -> void: _commit_current_line())
	meta_row2.add_child(_pose_edit)

	right.add_child(_make_label("台词正文"))
	_text_edit = TextEdit.new()
	_text_edit.custom_minimum_size = Vector2(0, 150)
	_text_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_text_edit.text_changed.connect(_commit_current_line)
	right.add_child(_text_edit)

	# Preview strip
	var preview_panel := PanelContainer.new()
	var pv_style := StyleBoxFlat.new()
	pv_style.bg_color = Color("#0b131a")
	pv_style.border_color = Color("#2e4856")
	pv_style.set_border_width_all(1)
	pv_style.set_content_margin_all(10)
	preview_panel.add_theme_stylebox_override("panel", pv_style)
	right.add_child(preview_panel)

	var pv_box := VBoxContainer.new()
	pv_box.add_theme_constant_override("separation", 6)
	preview_panel.add_child(pv_box)

	var pv_ops := HBoxContainer.new()
	pv_ops.add_theme_constant_override("separation", 6)
	pv_box.add_child(pv_ops)
	pv_ops.add_child(_make_label("顺序预览"))
	_add_btn(pv_ops, "从头预览", _start_preview)
	_add_btn(pv_ops, "上一句", _step_preview.bind(-1))
	_add_btn(pv_ops, "下一句", _step_preview.bind(1))

	_preview_label = Label.new()
	_preview_label.custom_minimum_size = Vector2(0, 74)
	_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_label.add_theme_color_override("font_color", Color("#d8ebe4"))
	pv_box.add_child(_preview_label)

	_status_label = Label.new()
	_status_label.add_theme_color_override("font_color", Color("#ffd4a1"))
	root_box.add_child(_status_label)


func _reload_from_disk() -> void:
	_raw_data = StoryLoader.load_raw_dict()
	if not _raw_data.has("episodes") or not (_raw_data["episodes"] is Dictionary):
		_raw_data["episodes"] = {}
	if not _raw_data.has("monologues") or not (_raw_data["monologues"] is Dictionary):
		_raw_data["monologues"] = {}
	_load_segment(_current_segment_index)
	_status_label.text = "已读取：%s" % StoryLoader.active_story_path()


func _on_segment_selected(index: int) -> void:
	_write_segment_back()
	_current_segment_index = clampi(index, 0, SEGMENTS.size() - 1)
	_load_segment(_current_segment_index)


func _load_segment(index: int) -> void:
	_current_segment_index = index
	_segment_picker.select(index)
	_lines.clear()
	var seg_id := str(SEGMENTS[index].id)
	var episodes: Dictionary = _raw_data.get("episodes", {})
	if episodes.has(seg_id) and episodes[seg_id] is Dictionary:
		var ep: Dictionary = episodes[seg_id]
		var nodes: Dictionary = ep.get("nodes", {})
		var visited := {}
		var cursor := str(ep.get("start_node", ""))
		while not cursor.is_empty() and nodes.has(cursor) and not visited.has(cursor):
			visited[cursor] = true
			var node: Dictionary = nodes[cursor]
			_lines.append({
				"speaker": str(node.get("speaker", "")),
				"text": str(node.get("text", "")),
				"mood": str(node.get("mood", "neutral")),
				"box_type": str(node.get("box_type", "phone" if str(node.get("speaker", "")) == "电话" else "normal")),
				"pose": str(node.get("pose", "")),
				"pointer_target": str(node.get("pointer_target", "")),
			})
			cursor = str(node.get("next", ""))
	_selected_line_index = 0 if not _lines.is_empty() else -1
	_preview_index = _selected_line_index
	_refresh_list()
	_refresh_inspector()
	_refresh_preview()


func _write_segment_back() -> void:
	var seg: Dictionary = SEGMENTS[_current_segment_index]
	var seg_id := str(seg.id)
	var end_action := str(seg.end_action)
	var episodes: Dictionary = _raw_data.get("episodes", {})
	if _lines.is_empty():
		episodes.erase(seg_id)
		_raw_data["episodes"] = episodes
		return
	var nodes := {}
	for i in _lines.size():
		var item: Dictionary = _lines[i]
		var node_id := "line_%02d" % (i + 1)
		var text_val := str(item.get("text", "")).strip_edges()
		if text_val.is_empty():
			text_val = "（待补台词）"
		var node := {
			"speaker": str(item.get("speaker", "")),
			"text": text_val,
			"mood": str(item.get("mood", "neutral")),
			"box_type": str(item.get("box_type", "normal")),
		}
		var pose_val := str(item.get("pose", "")).strip_edges()
		if not pose_val.is_empty():
			node["pose"] = pose_val
		var ptr_val := str(item.get("pointer_target", "")).strip_edges()
		if not ptr_val.is_empty():
			node["pointer_target"] = ptr_val
		if i + 1 < _lines.size():
			node["next"] = "line_%02d" % (i + 2)
		else:
			node["action"] = end_action
		nodes[node_id] = node
	episodes[seg_id] = {
		"start_node": "line_01",
		"default_end_action": end_action,
		"nodes": nodes,
	}
	_raw_data["episodes"] = episodes


func _save_all() -> void:
	_commit_current_line()
	_write_segment_back()
	var err := StoryLoader.save_to_file(_raw_data)
	if err == OK:
		_status_label.text = "保存成功 -> %s" % StoryLoader.USER_STORY_PATH
	else:
		_status_label.text = "保存失败：%s" % error_string(err)


func _add_line() -> void:
	var new_line := {
		"speaker": "",
		"text": "新台词",
		"mood": "neutral",
		"box_type": "normal",
		"pose": "",
	}
	var insert_at := _lines.size() if _selected_line_index < 0 else _selected_line_index + 1
	_lines.insert(insert_at, new_line)
	_selected_line_index = insert_at
	_refresh_list()
	_refresh_inspector()
	_refresh_preview()


func _delete_line() -> void:
	if _selected_line_index < 0 or _selected_line_index >= _lines.size():
		return
	_lines.remove_at(_selected_line_index)
	_selected_line_index = mini(_selected_line_index, _lines.size() - 1)
	_refresh_list()
	_refresh_inspector()
	_refresh_preview()


func _move_line(delta: int) -> void:
	var target := _selected_line_index + delta
	if _selected_line_index < 0 or target < 0 or target >= _lines.size():
		return
	var item := _lines[_selected_line_index]
	_lines.remove_at(_selected_line_index)
	_lines.insert(target, item)
	_selected_line_index = target
	_refresh_list()
	_refresh_preview()


func _on_line_selected(index: int) -> void:
	_selected_line_index = index
	_preview_index = index
	_refresh_inspector()
	_refresh_preview()


func _commit_current_line() -> void:
	if _syncing or _selected_line_index < 0 or _selected_line_index >= _lines.size():
		return
	var item := _lines[_selected_line_index]
	item["speaker"] = str(SPEAKERS[clampi(_speaker_option.selected, 0, SPEAKERS.size() - 1)].id)
	item["box_type"] = str(BOX_TYPES[clampi(_box_option.selected, 0, BOX_TYPES.size() - 1)].id)
	item["mood"] = MOODS[clampi(_mood_option.selected, 0, MOODS.size() - 1)]
	item["pose"] = _pose_edit.text.strip_edges()
	item["text"] = _text_edit.text
	_refresh_list()
	_refresh_preview()


func _refresh_list() -> void:
	_line_list.clear()
	for i in _lines.size():
		var item: Dictionary = _lines[i]
		var who := "主角" if str(item.speaker).is_empty() else str(item.speaker)
		var snippet := str(item.text).replace("\n", " ")
		if snippet.length() > 22:
			snippet = snippet.substr(0, 22) + "…"
		_line_list.add_item("%02d. [%s] %s" % [i + 1, who, snippet])
	if _selected_line_index >= 0 and _selected_line_index < _line_list.item_count:
		_line_list.select(_selected_line_index)


func _refresh_inspector() -> void:
	_syncing = true
	var enabled := _selected_line_index >= 0 and _selected_line_index < _lines.size()
	_speaker_option.disabled = not enabled
	_box_option.disabled = not enabled
	_mood_option.disabled = not enabled
	_pose_edit.editable = enabled
	_text_edit.editable = enabled
	if enabled:
		var item: Dictionary = _lines[_selected_line_index]
		var sp_idx := 0
		for i in SPEAKERS.size():
			if str(SPEAKERS[i].id) == str(item.speaker):
				sp_idx = i
				break
		_speaker_option.select(sp_idx)
		var bt_idx := 0
		for i in BOX_TYPES.size():
			if str(BOX_TYPES[i].id) == str(item.box_type):
				bt_idx = i
				break
		_box_option.select(bt_idx)
		_mood_option.select(maxi(0, MOODS.find(str(item.mood))))
		_pose_edit.text = str(item.pose)
		_text_edit.text = str(item.text)
	else:
		_pose_edit.text = ""
		_text_edit.text = ""
	_syncing = false


func _start_preview() -> void:
	_preview_index = 0 if not _lines.is_empty() else -1
	_refresh_preview()


func _step_preview(delta: int) -> void:
	if _lines.is_empty():
		_preview_index = -1
	else:
		_preview_index = clampi(_preview_index + delta, 0, _lines.size() - 1)
	_refresh_preview()


func _refresh_preview() -> void:
	if _preview_index < 0 or _preview_index >= _lines.size():
		_preview_label.text = "当前段落暂无台词。"
		return
	var item: Dictionary = _lines[_preview_index]
	var who := "主角" if str(item.speaker).is_empty() else str(item.speaker)
	var pose_hint := (" · 立绘:%s" % str(item.pose)) if not str(item.pose).is_empty() else ""
	_preview_label.text = "【%d/%d · %s · %s%s】\n%s" % [
		_preview_index + 1, _lines.size(), who, str(item.box_type), pose_hint, str(item.text)]


func _add_btn(parent: Control, caption: String, handler: Callable) -> Button:
	var btn := Button.new()
	btn.text = caption
	btn.pressed.connect(handler)
	parent.add_child(btn)
	return btn


func _make_label(caption: String) -> Label:
	var lbl := Label.new()
	lbl.text = caption
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return lbl


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		close_editor()
		get_viewport().set_input_as_handled()

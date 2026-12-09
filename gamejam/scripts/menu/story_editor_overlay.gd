extends Control

const Sfx = preload("res://scripts/core/scene_sfx.gd")

## 开发者版首页 F2 剧情编辑器
## 层级结构：第一大分类（时间段）-> 两个独立小框：
##   小框 1：主线剧情（无睡眠表达，含蓝色光标位置配置）
##   小框 2：点击互动池子（内部分为「非睡眠」与「睡眠」两个子池）
## 仅开发者/制谱版在首页按 F2 开放，玩家版屏蔽。

const StoryLoader = preload("res://scripts/duty_room/story_dialogue_loader.gd")
const UI_FONT_PATH := "res://assets/fonts/KeinanMaruPopJP.ttf"
const UI_FONT_FALLBACK_PATH := "res://assets/fonts/KeinanPop.ttf"
const SHOP_FONT_PATH := "res://assets/fonts/SumrSans.ttf"

const SEGMENTS: Array[Dictionary] = [
	{"id": "opening", "label": "第 1 天 · 开场引导", "end_action": "close", "pool_group": "round_1"},
	{"id": "level1_intro", "label": "第 1 关 · 开车前", "end_action": "start_level", "pool_group": "round_1"},
	{"id": "return_home_round2", "label": "第 1 关 · 开车后", "end_action": "close", "pool_group": "round_2"},
	{"id": "level2_before", "label": "第 2 关 · 开车前", "end_action": "start_level", "pool_group": "round_2"},
	{"id": "level2_after", "label": "第 2 关 · 开车后", "end_action": "close", "pool_group": "round_2"},
	{"id": "level3_before", "label": "第 3 关 · 开车前", "end_action": "start_level", "pool_group": "round_3"},
	{"id": "level3_after", "label": "第 3 关 · 开车后", "end_action": "close", "pool_group": "round_3"},
	{"id": "level4_before", "label": "第 4 关 · 开车前", "end_action": "start_level", "pool_group": "round_4"},
]

const SPEAKERS: Array[Dictionary] = [
	{"id": "", "label": "主角（空说话方）"},
	{"id": "电话", "label": "电话"},
	{"id": "旁白", "label": "旁白"},
]

# 主线中没有睡眠表达：仅保留普通三帧框、电话静态框、独白框
const BOX_TYPES: Array[Dictionary] = [
	{"id": "normal", "label": "普通三帧框"},
	{"id": "phone", "label": "电话静态框"},
	{"id": "monologue", "label": "独白框"},
]

# 主线中没有睡眠状态
const MOODS: Array[String] = ["neutral", "alert", "quiet"]

const POINTER_TARGETS: Array[Dictionary] = [
	{"id": "", "label": "不改变 / 无"},
	{"id": "none", "label": "隐藏光标"},
	{"id": "phone", "label": "电话"},
	{"id": "door", "label": "门"},
	{"id": "book", "label": "书本 / 桌面"},
	{"id": "papers", "label": "文件纸张"},
	{"id": "bulb", "label": "灯泡（提示）"},
	{"id": "shop", "label": "商店"},
	{"id": "character", "label": "主角"},
]

var _raw_data: Dictionary = {}
var _current_segment_index: int = 0

# 小框 1：主线剧情状态
var _lines: Array[Dictionary] = []
var _selected_line_index: int = -1
var _preview_index: int = -1

# 小框 2：点击互动池子状态（非睡眠 / 睡眠）
var _awake_lines: Array[String] = []
var _sleep_lines: Array[String] = []
var _selected_awake_index: int = -1
var _selected_sleep_index: int = -1

var _syncing := false
var _ui_built := false

# 顶部时间段栏
var _segment_picker: OptionButton

# 主线剧情控件
var _line_list: ItemList
var _speaker_option: OptionButton
var _box_option: OptionButton
var _mood_option: OptionButton
var _pointer_option: OptionButton
var _pose_edit: LineEdit
var _text_edit: TextEdit
var _preview_label: Label

# 点击互动池子控件（非睡眠 / 睡眠）
var _awake_list: ItemList
var _awake_edit: LineEdit
var _sleep_list: ItemList
var _sleep_edit: LineEdit

var _inline_edit: LineEdit
var _inline_target_kind: String = ""
var _inline_target_index: int = -1
var _inline_original_text: String = ""
var _inline_closing := false

var _status_label: Label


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
	t.default_font_size = 15
	theme = t


func open_editor() -> void:
	_ensure_ui()
	_reload_from_disk()
	show()


func close_editor() -> void:
	if visible:
		Sfx.play_hard_click(self)
	_commit_inline_edit()
	hide()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.05, 0.07, 0.90)
	add_child(dim)

	var frame := PanelContainer.new()
	frame.position = Vector2(20, 18)
	frame.size = Vector2(1000, 684)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#111b24")
	style.border_color = Color("#3e5c6b")
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(12)
	frame.add_theme_stylebox_override("panel", style)
	add_child(frame)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 8)
	frame.add_child(root_box)

	# ===== 第一大分类：时间段选择与操作栏 =====
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root_box.add_child(header)

	var title := Label.new()
	title.text = "剧情编辑器 [F2]"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color("#e2f1ef"))
	header.add_child(title)

	var period_lbl := _make_label("时间段：")
	period_lbl.add_theme_color_override("font_color", Color("#9fd4e8"))
	header.add_child(period_lbl)

	_segment_picker = OptionButton.new()
	_segment_picker.custom_minimum_size = Vector2(220, 30)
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

	# ===== 小框 1：主线剧情 =====
	var mainline_panel := _make_section_panel(Color("#0e1821"), Color("#4a7a8c"))
	mainline_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mainline_panel.size_flags_stretch_ratio = 1.65
	root_box.add_child(mainline_panel)

	var mainline_vbox := VBoxContainer.new()
	mainline_vbox.add_theme_constant_override("separation", 6)
	mainline_panel.add_child(mainline_vbox)

	var mainline_title := Label.new()
	mainline_title.text = "【小框 1 · 主线剧情】当前时间段线性台词（不含睡眠表达）"
	mainline_title.add_theme_font_size_override("font_size", 15)
	mainline_title.add_theme_color_override("font_color", Color("#8fd3ea"))
	mainline_vbox.add_child(mainline_title)

	var mainline_body := HBoxContainer.new()
	mainline_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mainline_body.add_theme_constant_override("separation", 10)
	mainline_vbox.add_child(mainline_body)

	# 左侧：主线台词列表 + 排序按钮
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(300, 0)
	left.add_theme_constant_override("separation", 6)
	mainline_body.add_child(left)

	var list_ops := HBoxContainer.new()
	list_ops.add_theme_constant_override("separation", 5)
	left.add_child(list_ops)
	_add_btn(list_ops, "＋ 新增", _add_line)
	_add_btn(list_ops, "删除", _delete_line)
	_add_btn(list_ops, "上移", _move_line.bind(-1))
	_add_btn(list_ops, "下移", _move_line.bind(1))

	_line_list = ItemList.new()
	_line_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_line_list.item_selected.connect(_on_line_selected)
	_line_list.item_activated.connect(_begin_inline_edit.bind("mainline"))
	left.add_child(_line_list)

	# 右侧：主线属性检查器 + 顺序预览
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	mainline_body.add_child(right)

	var meta_row1 := HBoxContainer.new()
	meta_row1.add_theme_constant_override("separation", 6)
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

	meta_row1.add_child(_make_label("情绪/状态"))
	_mood_option = OptionButton.new()
	for m: String in MOODS:
		_mood_option.add_item(m)
	_mood_option.item_selected.connect(func(_i: int) -> void: _commit_current_line())
	meta_row1.add_child(_mood_option)

	var meta_row2 := HBoxContainer.new()
	meta_row2.add_theme_constant_override("separation", 6)
	right.add_child(meta_row2)

	meta_row2.add_child(_make_label("蓝色光标位置"))
	_pointer_option = OptionButton.new()
	_pointer_option.custom_minimum_size = Vector2(150, 0)
	for pt: Dictionary in POINTER_TARGETS:
		_pointer_option.add_item(str(pt.label))
	_pointer_option.item_selected.connect(func(_i: int) -> void: _commit_current_line())
	meta_row2.add_child(_pointer_option)

	meta_row2.add_child(_make_label("立绘图层/键"))
	_pose_edit = LineEdit.new()
	_pose_edit.placeholder_text = "例如：日常2 / on_phone（留空沿用默认）"
	_pose_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pose_edit.text_changed.connect(func(_t: String) -> void: _commit_current_line())
	meta_row2.add_child(_pose_edit)

	_text_edit = TextEdit.new()
	_text_edit.placeholder_text = "在此输入主线台词正文……"
	_text_edit.custom_minimum_size = Vector2(0, 96)
	_text_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_text_edit.text_changed.connect(_commit_current_line)
	right.add_child(_text_edit)

	# 顺序预览条
	var preview_panel := _make_section_panel(Color("#0b131a"), Color("#2e4856"), 8)
	right.add_child(preview_panel)

	var pv_box := VBoxContainer.new()
	pv_box.add_theme_constant_override("separation", 4)
	preview_panel.add_child(pv_box)

	var pv_ops := HBoxContainer.new()
	pv_ops.add_theme_constant_override("separation", 6)
	pv_box.add_child(pv_ops)
	pv_ops.add_child(_make_label("顺序预览"))
	_add_btn(pv_ops, "从头预览", _start_preview)
	_add_btn(pv_ops, "上一句", _step_preview.bind(-1))
	_add_btn(pv_ops, "下一句", _step_preview.bind(1))

	_preview_label = Label.new()
	_preview_label.custom_minimum_size = Vector2(0, 52)
	_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_label.add_theme_color_override("font_color", Color("#d8ebe4"))
	pv_box.add_child(_preview_label)

	# ===== 小框 2：点击互动池子（非睡眠 / 睡眠） =====
	var pool_panel := _make_section_panel(Color("#131521"), Color("#6d5f8d"))
	pool_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pool_panel.size_flags_stretch_ratio = 1.0
	root_box.add_child(pool_panel)

	var pool_vbox := VBoxContainer.new()
	pool_vbox.add_theme_constant_override("separation", 6)
	pool_panel.add_child(pool_vbox)

	var pool_title := Label.new()
	pool_title.text = "【小框 2 · 点击互动池子】点击角色触发的随机台词（双击列表行可直接行内编辑）"
	pool_title.add_theme_font_size_override("font_size", 15)
	pool_title.add_theme_color_override("font_color", Color("#cbb8f0"))
	pool_vbox.add_child(pool_title)

	var pool_split := HBoxContainer.new()
	pool_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pool_split.add_theme_constant_override("separation", 10)
	pool_vbox.add_child(pool_split)

	# 互动池子左框：非睡眠 (Awake)
	var awake_box := _make_section_panel(Color("#0d151d"), Color("#3f6778"), 8)
	awake_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pool_split.add_child(awake_box)

	var awake_v := VBoxContainer.new()
	awake_v.add_theme_constant_override("separation", 5)
	awake_box.add_child(awake_v)

	var awake_hdr := HBoxContainer.new()
	awake_hdr.add_theme_constant_override("separation", 6)
	awake_v.add_child(awake_hdr)
	var awake_lbl := _make_label("非睡眠互动池 (Awake)")
	awake_lbl.add_theme_color_override("font_color", Color("#a9e0d2"))
	awake_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	awake_hdr.add_child(awake_lbl)
	_add_btn(awake_hdr, "＋ 新增", _add_awake_line)
	_add_btn(awake_hdr, "删除", _delete_awake_line)

	_awake_list = ItemList.new()
	_awake_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_awake_list.item_selected.connect(_on_awake_selected)
	_awake_list.item_activated.connect(_begin_inline_edit.bind("awake"))
	awake_v.add_child(_awake_list)

	_awake_edit = LineEdit.new()
	_awake_edit.placeholder_text = "选中一条非睡眠互动台词进行编辑……"
	_awake_edit.text_changed.connect(_on_awake_text_changed)
	awake_v.add_child(_awake_edit)

	# 互动池子右框：睡眠 (Sleep)
	var sleep_box := _make_section_panel(Color("#121120"), Color("#6d5b8c"), 8)
	sleep_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pool_split.add_child(sleep_box)

	var sleep_v := VBoxContainer.new()
	sleep_v.add_theme_constant_override("separation", 5)
	sleep_box.add_child(sleep_v)

	var sleep_hdr := HBoxContainer.new()
	sleep_hdr.add_theme_constant_override("separation", 6)
	sleep_v.add_child(sleep_hdr)
	var sleep_lbl := _make_label("睡眠互动池 (Sleep)")
	sleep_lbl.add_theme_color_override("font_color", Color("#d7c4f5"))
	sleep_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sleep_hdr.add_child(sleep_lbl)
	_add_btn(sleep_hdr, "＋ 新增", _add_sleep_line)
	_add_btn(sleep_hdr, "删除", _delete_sleep_line)

	_sleep_list = ItemList.new()
	_sleep_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sleep_list.item_selected.connect(_on_sleep_selected)
	_sleep_list.item_activated.connect(_begin_inline_edit.bind("sleep"))
	sleep_v.add_child(_sleep_list)

	_sleep_edit = LineEdit.new()
	_sleep_edit.placeholder_text = "选中一条睡眠互动台词进行编辑……"
	_sleep_edit.text_changed.connect(_on_sleep_text_changed)
	sleep_v.add_child(_sleep_edit)

	# 底部状态栏
	_status_label = Label.new()
	_status_label.add_theme_color_override("font_color", Color("#ffd4a1"))
	root_box.add_child(_status_label)

	_inline_edit = LineEdit.new()
	_inline_edit.name = "InlineDialogueEdit"
	_inline_edit.visible = false
	_inline_edit.placeholder_text = "输入台词内容，Enter 保存，Esc 取消"
	var inline_style := StyleBoxFlat.new()
	inline_style.bg_color = Color("#0b151e")
	inline_style.border_color = Color("#8fd3ea")
	inline_style.set_border_width_all(2)
	inline_style.set_corner_radius_all(3)
	inline_style.set_content_margin_all(4)
	_inline_edit.add_theme_stylebox_override("normal", inline_style)
	_inline_edit.add_theme_stylebox_override("focus", inline_style)
	_inline_edit.text_submitted.connect(func(_t: String) -> void: _commit_inline_edit())
	_inline_edit.focus_exited.connect(_commit_inline_edit)
	add_child(_inline_edit)


func _make_section_panel(bg: Color, border: Color, margin: int = 10) -> PanelContainer:
	var panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(1)
	st.set_corner_radius_all(5)
	st.set_content_margin_all(margin)
	panel.add_theme_stylebox_override("panel", st)
	return panel


func _reload_from_disk() -> void:
	_raw_data = StoryLoader.load_raw_dict()
	if not _raw_data.has("episodes") or not (_raw_data["episodes"] is Dictionary):
		_raw_data["episodes"] = {}
	if not _raw_data.has("monologues") or not (_raw_data["monologues"] is Dictionary):
		_raw_data["monologues"] = {}
	if not _raw_data.has("interaction_pools") or not (_raw_data["interaction_pools"] is Dictionary):
		_raw_data["interaction_pools"] = {}
	_load_segment(_current_segment_index)
	_status_label.text = "已读取：%s" % StoryLoader.active_story_path()


func _on_segment_selected(index: int) -> void:
	_commit_inline_edit()
	_commit_current_line()
	_write_segment_back()
	_current_segment_index = clampi(index, 0, SEGMENTS.size() - 1)
	_load_segment(_current_segment_index)


func _load_segment(index: int) -> void:
	_current_segment_index = clampi(index, 0, SEGMENTS.size() - 1)
	_segment_picker.select(_current_segment_index)
	var seg: Dictionary = SEGMENTS[_current_segment_index]
	var seg_id := str(seg.id)
	var pool_group := str(seg.pool_group)

	# 1. 加载小框 1：主线剧情（并规范化旧版 sleep 字段）
	_lines.clear()
	var episodes: Dictionary = _raw_data.get("episodes", {})
	if episodes.has(seg_id) and episodes[seg_id] is Dictionary:
		var ep: Dictionary = episodes[seg_id]
		var nodes: Dictionary = ep.get("nodes", {})
		var visited := {}
		var cursor := str(ep.get("start_node", ""))
		while not cursor.is_empty() and nodes.has(cursor) and not visited.has(cursor):
			visited[cursor] = true
			var node: Dictionary = nodes[cursor]
			var speaker := str(node.get("speaker", ""))
			var raw_box := str(node.get("box_type", "phone" if speaker == "电话" else "normal"))
			var raw_mood := str(node.get("mood", "neutral"))
			var raw_ptr := str(node.get("pointer_target", ""))
			_lines.append({
				"speaker": speaker,
				"text": str(node.get("text", "")),
				"mood": _normalize_mainline_mood(raw_mood),
				"box_type": _normalize_mainline_box_type(raw_box, speaker),
				"pose": str(node.get("pose", "")),
				"pointer_target": _normalize_pointer_target(raw_ptr),
			})
			cursor = str(node.get("next", ""))
	_selected_line_index = 0 if not _lines.is_empty() else -1
	_preview_index = _selected_line_index
	_refresh_list()
	_refresh_inspector()
	_refresh_preview()

	# 2. 加载小框 2：点击互动池子（非睡眠 / 睡眠）
	_awake_lines.clear()
	_sleep_lines.clear()
	var pools: Dictionary = _raw_data.get("interaction_pools", {})
	var monologues: Dictionary = _raw_data.get("monologues", {})
	var pool_entry: Dictionary = {}
	if pools.has(seg_id) and pools[seg_id] is Dictionary:
		pool_entry = pools[seg_id]
	elif pools.has(pool_group) and pools[pool_group] is Dictionary:
		pool_entry = pools[pool_group]

	if not pool_entry.is_empty():
		var awake_raw: Variant = pool_entry.get("awake", [])
		if awake_raw is Array:
			for line: Variant in awake_raw:
				if line is String and not line.strip_edges().is_empty():
					_awake_lines.append(line)
		var sleep_raw: Variant = pool_entry.get("sleep", [])
		if sleep_raw is Array:
			for line: Variant in sleep_raw:
				if line is String and not line.strip_edges().is_empty():
					_sleep_lines.append(line)
	elif monologues.has(pool_group) and monologues[pool_group] is Array:
		for line: Variant in monologues[pool_group]:
			if line is String and not line.strip_edges().is_empty():
				_awake_lines.append(line)

	_selected_awake_index = 0 if not _awake_lines.is_empty() else -1
	_selected_sleep_index = 0 if not _sleep_lines.is_empty() else -1
	_refresh_pool_ui()


func _normalize_mainline_box_type(raw_box: String, speaker: String) -> String:
	if raw_box == "sleep":
		return "phone" if speaker == "电话" else "normal"
	for bt: Dictionary in BOX_TYPES:
		if str(bt.id) == raw_box:
			return raw_box
	return "phone" if speaker == "电话" else "normal"


func _normalize_mainline_mood(raw_mood: String) -> String:
	if raw_mood == "sleep" or not MOODS.has(raw_mood):
		return "neutral"
	return raw_mood


func _normalize_pointer_target(raw_ptr: String) -> String:
	for pt: Dictionary in POINTER_TARGETS:
		if str(pt.id) == raw_ptr:
			return raw_ptr
	return ""


func _write_segment_back() -> void:
	var seg: Dictionary = SEGMENTS[_current_segment_index]
	var seg_id := str(seg.id)
	var end_action := str(seg.end_action)
	var pool_group := str(seg.pool_group)

	# 1. 写回主线剧情
	var episodes: Dictionary = _raw_data.get("episodes", {})
	if _lines.is_empty():
		episodes.erase(seg_id)
	else:
		var nodes := {}
		for i in _lines.size():
			var item: Dictionary = _lines[i]
			var node_id := "line_%02d" % (i + 1)
			var text_val := str(item.get("text", "")).strip_edges()
			if text_val.is_empty():
				text_val = "（待补台词）"
			var speaker := str(item.get("speaker", ""))
			var node := {
				"speaker": speaker,
				"text": text_val,
				"mood": _normalize_mainline_mood(str(item.get("mood", "neutral"))),
				"box_type": _normalize_mainline_box_type(str(item.get("box_type", "normal")), speaker),
			}
			var pose_val := str(item.get("pose", "")).strip_edges()
			if not pose_val.is_empty():
				node["pose"] = pose_val
			var ptr_val := _normalize_pointer_target(str(item.get("pointer_target", "")).strip_edges())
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

	# 2. 写回点击互动池子（非睡眠 / 睡眠），并同步兼容 monologues
	var cleaned_awake: Array[String] = []
	for s: String in _awake_lines:
		var trimmed := s.strip_edges()
		if not trimmed.is_empty():
			cleaned_awake.append(trimmed)
	var cleaned_sleep: Array[String] = []
	for s: String in _sleep_lines:
		var trimmed := s.strip_edges()
		if not trimmed.is_empty():
			cleaned_sleep.append(trimmed)

	var pools: Dictionary = _raw_data.get("interaction_pools", {})
	pools[seg_id] = {
		"awake": cleaned_awake,
		"sleep": cleaned_sleep,
	}
	_raw_data["interaction_pools"] = pools

	if pool_group in ["round_1", "round_2", "round_3"] and not cleaned_awake.is_empty():
		var monologues: Dictionary = _raw_data.get("monologues", {})
		monologues[pool_group] = cleaned_awake.duplicate()
		_raw_data["monologues"] = monologues


func _save_all() -> void:
	_commit_current_line()
	_write_segment_back()
	var err := StoryLoader.save_to_file(_raw_data)
	if err == OK:
		_status_label.text = "保存成功 -> %s" % StoryLoader.USER_STORY_PATH
	else:
		_status_label.text = "保存失败：%s" % error_string(err)


# ===== 小框 1：主线剧情操作 =====

func _add_line() -> void:
	var new_line := {
		"speaker": "",
		"text": "新台词",
		"mood": "neutral",
		"box_type": "normal",
		"pose": "",
		"pointer_target": "",
	}
	var insert_at := _lines.size() if _selected_line_index < 0 else _selected_line_index + 1
	_lines.insert(insert_at, new_line)
	_selected_line_index = insert_at
	_preview_index = insert_at
	_refresh_list()
	_refresh_inspector()
	_refresh_preview()


func _delete_line() -> void:
	if _selected_line_index < 0 or _selected_line_index >= _lines.size():
		return
	_lines.remove_at(_selected_line_index)
	_selected_line_index = mini(_selected_line_index, _lines.size() - 1)
	_preview_index = _selected_line_index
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
	_preview_index = target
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
	item["pointer_target"] = str(POINTER_TARGETS[clampi(_pointer_option.selected, 0, POINTER_TARGETS.size() - 1)].id)
	item["pose"] = _pose_edit.text.strip_edges()
	item["text"] = _text_edit.text
	_refresh_list()
	_refresh_preview()


func _refresh_list() -> void:
	_line_list.clear()
	for i in _lines.size():
		var item: Dictionary = _lines[i]
		var who := "主角" if str(item.speaker).is_empty() else str(item.speaker)
		var ptr_id := str(item.get("pointer_target", ""))
		var ptr_tag := (" [光标:%s]" % _pointer_label(ptr_id)) if not ptr_id.is_empty() else ""
		var snippet := str(item.text).replace("\n", " ")
		if snippet.length() > 18:
			snippet = snippet.substr(0, 18) + "…"
		_line_list.add_item("%02d. [%s]%s %s" % [i + 1, who, ptr_tag, snippet])
	if _selected_line_index >= 0 and _selected_line_index < _line_list.item_count:
		_line_list.select(_selected_line_index)


func _refresh_inspector() -> void:
	_syncing = true
	var enabled := _selected_line_index >= 0 and _selected_line_index < _lines.size()
	_speaker_option.disabled = not enabled
	_box_option.disabled = not enabled
	_mood_option.disabled = not enabled
	_pointer_option.disabled = not enabled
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
		var pt_idx := 0
		var ptr_id := str(item.get("pointer_target", ""))
		for i in POINTER_TARGETS.size():
			if str(POINTER_TARGETS[i].id) == ptr_id:
				pt_idx = i
				break
		_pointer_option.select(pt_idx)
		_pose_edit.text = str(item.pose)
		_text_edit.text = str(item.text)
	else:
		_pointer_option.select(0)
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
		_preview_label.text = "当前时间段暂无主线台词。"
		return
	var item: Dictionary = _lines[_preview_index]
	var who := "主角" if str(item.speaker).is_empty() else str(item.speaker)
	var pose_hint := (" · 立绘:%s" % str(item.pose)) if not str(item.pose).is_empty() else ""
	var ptr_id := str(item.get("pointer_target", ""))
	var ptr_hint := (" · 光标:%s" % _pointer_label(ptr_id)) if not ptr_id.is_empty() else ""
	_preview_label.text = "【%d/%d · %s · %s%s%s】\n%s" % [
		_preview_index + 1, _lines.size(), who, str(item.box_type), ptr_hint, pose_hint, str(item.text)]


func _pointer_label(ptr_id: String) -> String:
	for pt: Dictionary in POINTER_TARGETS:
		if str(pt.id) == ptr_id:
			return str(pt.label)
	return ptr_id


# ===== 小框 2：点击互动池子操作（非睡眠 / 睡眠） =====

func _add_awake_line() -> void:
	var insert_at := _awake_lines.size() if _selected_awake_index < 0 else _selected_awake_index + 1
	_awake_lines.insert(insert_at, "新的非睡眠互动台词")
	_selected_awake_index = insert_at
	_refresh_pool_ui()


func _delete_awake_line() -> void:
	if _selected_awake_index < 0 or _selected_awake_index >= _awake_lines.size():
		return
	_awake_lines.remove_at(_selected_awake_index)
	_selected_awake_index = mini(_selected_awake_index, _awake_lines.size() - 1)
	_refresh_pool_ui()


func _on_awake_selected(index: int) -> void:
	_selected_awake_index = index
	_syncing = true
	_awake_edit.editable = index >= 0 and index < _awake_lines.size()
	_awake_edit.text = _awake_lines[index] if _awake_edit.editable else ""
	_syncing = false


func _on_awake_text_changed(new_text: String) -> void:
	if _syncing or _selected_awake_index < 0 or _selected_awake_index >= _awake_lines.size():
		return
	_awake_lines[_selected_awake_index] = new_text
	_awake_list.set_item_text(_selected_awake_index, "%02d. %s" % [_selected_awake_index + 1, new_text])


func _add_sleep_line() -> void:
	var insert_at := _sleep_lines.size() if _selected_sleep_index < 0 else _selected_sleep_index + 1
	_sleep_lines.insert(insert_at, "新的睡眠互动台词")
	_selected_sleep_index = insert_at
	_refresh_pool_ui()


func _delete_sleep_line() -> void:
	if _selected_sleep_index < 0 or _selected_sleep_index >= _sleep_lines.size():
		return
	_sleep_lines.remove_at(_selected_sleep_index)
	_selected_sleep_index = mini(_selected_sleep_index, _sleep_lines.size() - 1)
	_refresh_pool_ui()


func _on_sleep_selected(index: int) -> void:
	_selected_sleep_index = index
	_syncing = true
	_sleep_edit.editable = index >= 0 and index < _sleep_lines.size()
	_sleep_edit.text = _sleep_lines[index] if _sleep_edit.editable else ""
	_syncing = false


func _on_sleep_text_changed(new_text: String) -> void:
	if _syncing or _selected_sleep_index < 0 or _selected_sleep_index >= _sleep_lines.size():
		return
	_sleep_lines[_selected_sleep_index] = new_text
	_sleep_list.set_item_text(_selected_sleep_index, "%02d. %s" % [_selected_sleep_index + 1, new_text])


func _refresh_pool_ui() -> void:
	_syncing = true
	_awake_list.clear()
	for i in _awake_lines.size():
		_awake_list.add_item("%02d. %s" % [i + 1, _awake_lines[i]])
	var awake_valid := _selected_awake_index >= 0 and _selected_awake_index < _awake_lines.size()
	_awake_edit.editable = awake_valid
	if awake_valid:
		_awake_list.select(_selected_awake_index)
		_awake_edit.text = _awake_lines[_selected_awake_index]
	else:
		_awake_edit.text = ""

	_sleep_list.clear()
	for i in _sleep_lines.size():
		_sleep_list.add_item("%02d. %s" % [i + 1, _sleep_lines[i]])
	var sleep_valid := _selected_sleep_index >= 0 and _selected_sleep_index < _sleep_lines.size()
	_sleep_edit.editable = sleep_valid
	if sleep_valid:
		_sleep_list.select(_selected_sleep_index)
		_sleep_edit.text = _sleep_lines[_selected_sleep_index]
	else:
		_sleep_edit.text = ""
	_syncing = false


func _add_btn(parent: Control, caption: String, handler: Callable) -> Button:
	var btn := Button.new()
	btn.text = caption
	if handler == close_editor:
		btn.set_meta("button_sfx_override", "handled")
	btn.pressed.connect(handler)
	parent.add_child(btn)
	return btn


func _make_label(caption: String) -> Label:
	var lbl := Label.new()
	lbl.text = caption
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return lbl


func _begin_inline_edit(index: int, kind: String) -> void:
	if index < 0:
		return
	_commit_inline_edit()
	var target_list: ItemList = null
	var raw_text := ""
	match kind:
		"mainline":
			if index >= _lines.size():
				return
			_on_line_selected(index)
			_line_list.select(index)
			target_list = _line_list
			raw_text = str(_lines[index].get("text", ""))
		"awake":
			if index >= _awake_lines.size():
				return
			_on_awake_selected(index)
			_awake_list.select(index)
			target_list = _awake_list
			raw_text = _awake_lines[index]
		"sleep":
			if index >= _sleep_lines.size():
				return
			_on_sleep_selected(index)
			_sleep_list.select(index)
			target_list = _sleep_list
			raw_text = _sleep_lines[index]
		_:
			return
	if target_list == null or _inline_edit == null:
		return
	_inline_target_kind = kind
	_inline_target_index = index
	_inline_original_text = raw_text
	var item_rect: Rect2 = target_list.get_item_rect(index, false)
	var v_scroll := target_list.get_v_scroll_bar()
	var scroll_y := v_scroll.value if (v_scroll != null and v_scroll.visible) else 0.0
	var list_pos := target_list.global_position - global_position
	var row_h := maxf(28.0, item_rect.size.y)
	var row_y := clampf(list_pos.y + item_rect.position.y - scroll_y, list_pos.y, list_pos.y + maxf(0.0, target_list.size.y - row_h))
	var bar_w := v_scroll.size.x if (v_scroll != null and v_scroll.visible) else 0.0
	var row_w := maxf(120.0, target_list.size.x - bar_w - 4.0)
	_inline_edit.position = Vector2(list_pos.x + 2.0, row_y)
	_inline_edit.size = Vector2(row_w, row_h)
	_inline_edit.text = raw_text
	_inline_edit.visible = true
	call_deferred("_focus_inline_edit")


func _focus_inline_edit() -> void:
	if _inline_edit != null and _inline_edit.visible:
		_inline_edit.grab_focus()
		_inline_edit.select_all()
		_inline_edit.caret_column = _inline_edit.text.length()


func _commit_inline_edit() -> void:
	if _inline_closing or _inline_edit == null or not _inline_edit.visible:
		return
	_inline_closing = true
	var kind := _inline_target_kind
	var idx := _inline_target_index
	var new_text := _inline_edit.text
	_inline_edit.visible = false
	_inline_target_kind = ""
	_inline_target_index = -1
	if idx >= 0:
		var changed := false
		match kind:
			"mainline":
				if idx < _lines.size():
					var trimmed := new_text.strip_edges()
					if trimmed.is_empty():
						trimmed = _inline_original_text
					_lines[idx]["text"] = trimmed
					_selected_line_index = idx
					_preview_index = idx
					_refresh_list()
					_refresh_inspector()
					_refresh_preview()
					changed = true
			"awake":
				if idx < _awake_lines.size():
					var trimmed := new_text.strip_edges()
					if not trimmed.is_empty():
						_awake_lines[idx] = trimmed
					_selected_awake_index = idx
					_refresh_pool_ui()
					changed = true
			"sleep":
				if idx < _sleep_lines.size():
					var trimmed := new_text.strip_edges()
					if not trimmed.is_empty():
						_sleep_lines[idx] = trimmed
					_selected_sleep_index = idx
					_refresh_pool_ui()
					changed = true
		if changed:
			_write_segment_back()
			var err := StoryLoader.save_to_file(_raw_data)
			if _status_label != null:
				_status_label.text = ("已行内保存 -> %s" % StoryLoader.USER_STORY_PATH) if err == OK else ("保存失败：%s" % error_string(err))
	_inline_closing = false


func _cancel_inline_edit() -> void:
	if _inline_closing or _inline_edit == null or not _inline_edit.visible:
		return
	_inline_closing = true
	_inline_edit.visible = false
	_inline_target_kind = ""
	_inline_target_index = -1
	_inline_closing = false


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		if _inline_edit != null and _inline_edit.visible:
			_cancel_inline_edit()
		else:
			close_editor()
		get_viewport().set_input_as_handled()

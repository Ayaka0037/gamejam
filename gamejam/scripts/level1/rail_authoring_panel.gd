extends PanelContainer

signal changed()
signal page_changed()
signal drive_preview_requested()
signal example_requested(use_example: bool)
signal seek(time: float, lane: int)
signal event_preview_requested(event_data: Dictionary)

const Chart = preload("res://scripts/data/chart_data.gd")
const Sequence = preload("res://scripts/data/rail_sequence.gd")
const RouteMap = preload("res://scripts/level1/rail_route_map.gd")
const CurveGraph = preload("res://scripts/level1/camera_curve_graph.gd")
const UI_FONT_PATH := "res://assets/fonts/KeinanMaruPopJP.ttf"
const UI_FONT_FALLBACK_PATH := "res://assets/fonts/KeinanPop.ttf"
const SHOP_FONT_PATH := "res://assets/fonts/SumrSans.ttf"
const CHANNELS := ["yaw", "pitch", "fov", "pan_x", "pan_y"]
const MODES := ["linear", "smooth", "hold", "custom"]
const SEGMENT_KINDS := ["free", "guided", "puzzle"]
const SEGMENT_LABELS := ["自由段", "引导段", "拼图段"]
const LANE_PREVIEW_LABELS := ["从左3线预览", "从左2线预览", "从左1线预览", "从中线预览", "从右1线预览", "从右2线预览", "从右3线预览"]
const LANE_START_LABELS := ["左3线出发", "左2线出发", "左1线出发", "中线出发", "右1线出发", "右2线出发", "右3线出发"]
const LANE_FROM_LABELS := ["左3线", "左2线", "左1线", "中线", "右1线", "右2线", "右3线"]
const LANE_TO_LABELS := ["到左3线", "到左2线", "到左1线", "到中线", "到右1线", "到右2线", "到右3线"]
const RETURN_MODE_IDS := ["continue", "duty_room", "result", "next_level"]
const RETURN_MODE_LABELS := [
	"继续行车 (continue)",
	"返回值班室 (duty_room)",
	"进入结算 (result)",
	"进入下一关 (next_level)",
]
const PROP_TYPE_LABELS := {
	"weed": "杂草",
	"bat": "蝙蝠",
	"cat": "猫咪",
	"rose": "玫瑰",
	"mirror_split": "镜子门·分裂",
	"mirror_return": "镜子门·回归",
	"station": "车站",
}
const DRIVER_POSE_OPTIONS := [
	{"id": "", "label": "沿用上帧", "icon": ""},
	{"id": "default", "label": "驾驶默认", "icon": "res://assets/paint/A28.png"},
	{"id": "alt_look", "label": "抬头/差分预留", "icon": "res://assets/rig/24.png"},
	{"id": "alt_focus", "label": "专注/差分预留", "icon": "res://assets/rig/22.png"},
]

var chart: RefCounted
var duration := 1.0
var time := 0.0
var slot_order: Array[int] = [1, 2, 3, 4]
var preview_lane := 0
var manual_pose := Vector3(INF, INF, INF)
var manual_pan := Vector2(INF, INF)
var overlay_gameplay_hud := false
var _page := -1
var _route_lane: OptionButton
var _route_branch: OptionButton
var _route_status: Label
var _frame_status: Label
var _view_zoom: HSlider
var full_map := false
var preview_connected := false
var _map: Control
var _status: Label
var _time_label: Label
var _panes: Array[VBoxContainer] = []
var _length: SpinBox
var _keep_branch: CheckBox
var _travel_speed: SpinBox
var _drive_preview: CheckButton
var _distance_label: Label
var _map_menu: PopupMenu
var _map_anchor: Vector3
var _from: OptionButton
var _to: OptionButton
var _shape: OptionButton
var _section_list: OptionButton
var _decorative_toggle: CheckBox
var _mirror_sync: CheckBox
var _mirror_fill: Button
var _guide_hint: CheckBox
var _guide_lead: SpinBox
var _section: Dictionary = {}
var _bind_prop: OptionButton
var _prop_id := ""
var _show_lane: OptionButton
var _pick_lane: OptionButton
var _break_lane: OptionButton
var _events: OptionButton
var _event: Dictionary = {}
var _point_labels: Array[Label] = []
var _slot_speed: SpinBox
var _puzzle_switch: CheckBox
var _mode_start: SpinBox
var _mode_end: SpinBox
var _mode_kind: OptionButton
var _mode_picker: OptionButton
var _mode_index := -1
var _mode_dirty := false
var _grass_picker: OptionButton
var _grass_start: SpinBox
var _grass_end: SpinBox
var _grass_left_gap: OptionButton
var _grass_right_gap: OptionButton
var _grass_density: SpinBox
var _grass_index := -1
var _piece: OptionButton
var _event_index := -1
var _keys: OptionButton
var _angles: Array[SpinBox] = []
var _axis: OptionButton
var _mode: OptionButton
var _curve: Control
var _key: Dictionary = {}
var _overlay_hud_toggle: CheckBox
var _sprite_pose: OptionButton
var _sprite_visible: OptionButton
var _sprite_transition: OptionButton
var _sprite_off_x: SpinBox
var _sprite_off_y: SpinBox
var _refreshing := false
var active_slot: int = 0
var chart_mode: String = "drive"

var _segment_mode_box: VBoxContainer
var _fill_free_props_btn: Button
var _bound_event_list: ItemList
var _bound_event_index: int = -1
var _bound_event_slot_hint: Label
var _be_title: LineEdit
var _be_time: SpinBox
var _be_pos: LineEdit
var _be_continue: CheckBox
var _be_asset: LineEdit
var _be_target: LineEdit
var _be_action: LineEdit
var _be_duration: SpinBox
var _be_clear: LineEdit
var _be_ctrl_train: CheckBox
var _be_ctrl_music: CheckBox
var _be_ctrl_chart: CheckBox
var _be_ctrl_input: CheckBox
var _be_wait_click: CheckBox
var _be_return_mode: OptionButton
var _be_up_btn: Button
var _be_down_btn: Button
var _be_del_btn: Button
var _be_preview_btn: Button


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
	t.default_font_size = 14
	theme = t


func set_active_slot(slot: int) -> void:
	active_slot = maxi(0, slot)
	if _bound_event_slot_hint != null:
		_bound_event_slot_hint.text = "特殊事件列表（当前绑定：第 %d 槽）" % active_slot if active_slot > 0 else "特殊事件列表（当前未绑定槽位）"


func set_chart_mode(mode: String) -> void:
	chart_mode = mode if mode in Chart.VALID_CHART_MODES else "drive"
	_apply_chart_mode_visibility()


func _apply_chart_mode_visibility() -> void:
	var is_dropoff := chart_mode == "monorail_dropoff"
	if _keep_branch != null:
		_keep_branch.visible = not is_dropoff
		if is_dropoff:
			_keep_branch.set_pressed_no_signal(false)
	if _decorative_toggle != null:
		_decorative_toggle.visible = not is_dropoff
		_mirror_sync.visible = not is_dropoff
		_mirror_fill.visible = not is_dropoff
	if _from != null:
		_from.disabled = is_dropoff
		if is_dropoff:
			_from.select(-Sequence.MIN_LANE)
	if _to != null:
		_to.disabled = is_dropoff
		if is_dropoff:
			_to.select(-Sequence.MIN_LANE)
	if _shape != null:
		_shape.disabled = is_dropoff
		if is_dropoff:
			_shape.select(0)
	if _segment_mode_box != null:
		_segment_mode_box.visible = not is_dropoff
	if _fill_free_props_btn != null:
		_fill_free_props_btn.visible = not is_dropoff


func _ready() -> void:
	_apply_ui_font()
	position = Vector2(15, 61)
	custom_minimum_size.x = 430
	var card := StyleBoxFlat.new()
	card.bg_color = Color("#101923")
	card.border_color = Color("#304356")
	card.set_border_width_all(1)
	card.set_content_margin_all(10)
	add_theme_stylebox_override("panel", card)
	var contents := VBoxContainer.new()
	add_child(contents)
	_map = RouteMap.new()
	_map.custom_minimum_size = Vector2(410, 86)
	_map.tooltip_text = "双指捏合或滚轮缩放。拖动定位，Shift + 点击切换预览起始线。"
	_map.editable = true
	_map.preview = true
	_map.seek.connect(_map_seek)
	contents.add_child(_map)
	_time_label = _label(contents, "")
	var intro := _row(contents)
	var lane_picker := _options(intro, LANE_PREVIEW_LABELS)
	lane_picker.select(-Sequence.MIN_LANE)
	lane_picker.item_selected.connect(func(index: int) -> void: _map_seek(time, index + Sequence.MIN_LANE))
	_button(intro, "拼接示例", _confirm_reload.bind(true))
	_button(intro, "重读存档", _confirm_reload.bind(false))
	_button(intro, "收起", hide)
	var preview_toggle := CheckBox.new()
	preview_toggle.text = "预览接轨"
	preview_toggle.toggled.connect(func(value: bool) -> void:
		preview_connected = value
		_update_preview_connections()
		seek.emit(time, preview_lane))
	intro.add_child(preview_toggle)
	for index in 5:
		var pane := VBoxContainer.new()
		contents.add_child(pane)
		_panes.append(pane)
	_status = _label(contents, "")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 0
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.add_theme_color_override("font_color", Color("#ffd4a1"))
	_build_track(_panes[0])
	_build_events(_panes[1])
	_build_camera(_panes[2])
	_build_route(_panes[3])
	_build_modes(_panes[4])
	_build_map_menu()
	hide()


func _confirm_reload(use_example: bool) -> void:
	var prompt := ConfirmationDialog.new()
	prompt.title = "载入拼接示例" if use_example else "重读当前存档"
	prompt.dialog_text = "当前未保存的制谱改动将丢失。"
	add_child(prompt)
	prompt.confirmed.connect(func() -> void:
		example_requested.emit(use_example)
		prompt.queue_free())
	prompt.canceled.connect(prompt.queue_free)
	prompt.popup_centered()


func bind(new_chart: RefCounted, new_duration: float) -> void:
	if chart != new_chart:
		_map.reset_zoom()
		_mode_index = -1
		_mode_dirty = false
		_grass_index = -1
		_bound_event_index = -1
		manual_pose = Vector3(INF, INF, INF)
		manual_pan = Vector2(INF, INF)
		_section = {}
		_event = {}
		_event_index = -1
		_key = {}
	chart = new_chart
	duration = new_duration
	if chart != null and chart.get("chart_mode") != null:
		chart_mode = str(chart.chart_mode)
	_apply_chart_mode_visibility()
	refresh()


func update_playhead(value: float) -> void:
	if not is_equal_approx(time, value) and chart != null:
		_commit_camera_draft()
	time = value
	if _map == null:
		return
	_map.progress = time
	_update_preview_connections()
	_map.queue_redraw()
	if _frame_status != null:
		_frame_status.text = "播放位置 %.3f s · %s" % [time, "正在编辑 %.3f s" % float(_key.time) if not _key.is_empty() else "请选择关键帧"]
	_time_label.text = "%.2f / %.2f 秒  ·  预览%s线  ·  拖动定位" % [time, duration, Sequence.lane_label(preview_lane)]


func preview_connections() -> Dictionary:
	var connected := {}
	if preview_connected and chart != null:
		for event: Dictionary in chart.rail_sequence.active_events():
			var tick := int(event.break_tick)
			if tick * Sequence.STEP <= time + 0.000001:
				connected[tick] = "hit"
	return connected


func _first_input_time_sec() -> float:
	return chart.get_first_input_time_sec() if chart != null else 0.5


func _before_first_input(time_sec: float) -> bool:
	return chart != null and time_sec + 0.000001 < chart.get_first_input_time_sec()


func _reject_before_first_input(event_name: String) -> void:
	_status.text = "%s需放在谱面起点后至少 0.5 秒（最早 %.3f 秒）。" % [
		event_name, _first_input_time_sec()
	]


func _update_preview_connections() -> void:
	_map.decisions = preview_connections()
	_map.queue_redraw()


func show_page(index: int) -> void:
	var switching := _page != index
	size.x = 0
	_page = index
	if switching and chart != null:
		_commit_camera_draft()
	for i in _panes.size():
		_panes[i].visible = i == index
	size.y = 0
	show()
	refresh()
	page_changed.emit()


func is_camera_open() -> bool:
	return visible and _page == 2


func adjust_camera(event: InputEvent) -> bool:
	if not is_camera_open() or chart == null:
		return false
	var pan := Vector2.ZERO
	if event is InputEventPanGesture and event.shift_pressed:
		pan = event.delta * 0.18
	elif event is InputEventMouseButton and event.pressed and event.shift_pressed and not event.ctrl_pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: pan.y = -0.28
			MOUSE_BUTTON_WHEEL_DOWN: pan.y = 0.28
			MOUSE_BUTTON_WHEEL_LEFT: pan.x = -0.28
			MOUSE_BUTTON_WHEEL_RIGHT: pan.x = 0.28
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and event.shift_pressed:
		pan = event.relative * 0.014
	if pan != Vector2.ZERO:
		if not manual_pan.is_finite():
			manual_pan = chart.rail_sequence.camera_pan(time)
		manual_pan = (manual_pan + Vector2(-pan.x, pan.y)).clamp(Vector2(-12, -8), Vector2(12, 8))
		return true
	var delta := Vector3.ZERO
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		delta = Vector3(-event.relative.x * 0.34, event.relative.y * 0.30, 0.0)
	elif event is InputEventMagnifyGesture:
		delta.z = (1.0 - event.factor) * 32.0
	elif event is InputEventMouseButton and event.pressed and (not event.shift_pressed or event.ctrl_pressed):
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			delta.z = -3.0 * maxf(0.5, event.factor)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			delta.z = 3.0 * maxf(0.5, event.factor)
	if delta == Vector3.ZERO:
		return false
	if not manual_pose.is_finite():
		manual_pose = chart.rail_sequence.camera_pose(time)
	manual_pose += delta
	manual_pose.x = clampf(manual_pose.x, -720.0, 720.0)
	manual_pose.y = clampf(manual_pose.y, -85.0, 85.0)
	manual_pose.z = clampf(manual_pose.z, 15.0, 100.0)
	for axis in 3:
		_angles[axis].set_value_no_signal(manual_pose[axis])
	_view_zoom.set_value_no_signal(manual_pose.z)
	return true


func refresh() -> void:
	if chart == null or _map == null:
		return
	_refreshing = true
	var sequence: RefCounted = chart.rail_sequence
	for event: Dictionary in sequence.events:
		if event.has("start_slot") and event.has("piece") and sequence.valid_event(event):
			event.start_slot = sequence.start_slot_for_target(
				event, int(event.piece), chart.get_beat_sec()
			)
	_map.sequence = sequence
	_map.duration = duration
	_map.lane = preview_lane
	update_playhead(time)
	_refresh_track_list(sequence)
	_travel_speed.set_value_no_signal(sequence.speed_mps)
	_distance_label.text = "%.1f m · %.1f 秒 · %.1f km/h" % [duration * sequence.speed_mps, duration, sequence.speed_mps * 3.6]
	_refresh_route(sequence)
	_refresh_event_list(sequence)
	_refresh_modes(sequence)
	_refresh_grass_ranges(sequence)
	_refresh_bound_events()
	_refresh_key_list(sequence)
	var issues: PackedStringArray = chart.validate_rail_sequence(duration)
	_status.text = issues[0] if not issues.is_empty() else ""
	if _page == 1 and _status.text.is_empty() and sequence.valid_event(_event):
		var slot: int = sequence.target_slot(slot_order, _event, chart.get_beat_sec())
		var intervals: Array[Vector2] = sequence.hit_intervals(
			_event, chart.get_beat_sec(), chart.timing.judge_window_sec, slot, slot_order
		)
		var ranges := PackedStringArray()
		for interval: Vector2 in intervals:
			ranges.append("%.3f–%.3f" % [interval.x, interval.y])
		_status.text = "当前配置的有效时间  " + " / ".join(ranges) if not ranges.is_empty() else "当前槽位顺序没有可命中的时间，请调整节拍或点位。"
	_refreshing = false


func _map_seek(at: float, lane: int) -> void:
	preview_lane = lane
	_map.lane = lane
	seek.emit(at, lane)


func is_top_open() -> bool:
	return visible and _page in [0, 1, 3, 4] and not (_page == 0 and _drive_preview.button_pressed)


func selected_rail_id() -> String:
	return Sequence.section_id(_section)


func _build_route(pane: Control) -> void:
	_label(pane, "点选地图里的轨段，再将它设为该岔口的走向。")
	var row := _row(pane)
	_route_lane = _options(row, LANE_START_LABELS)
	_route_lane.select(-Sequence.MIN_LANE)
	_route_lane.item_selected.connect(func(index: int) -> void:
		chart.rail_sequence.route_start_lane = index + Sequence.MIN_LANE
		chart.rail_sequence.route_authored = true
		_map_seek(time, index + Sequence.MIN_LANE)
		_edit())
	_button(row, "启用路线制谱", func() -> void:
		chart.rail_sequence.route_authored = true
		_edit())
	_route_branch = _options(pane, [])
	_route_branch.item_selected.connect(func(index: int) -> void:
		var item: Dictionary = _route_branch.get_item_metadata(index)
		if not item.is_empty():
			_section = item
			seek.emit(int(item.start) * Sequence.STEP, preview_lane)
			refresh())
	_button(pane, "设为路线走向", _choose_route_section)
	_route_status = _label(pane, "")


func _choose_route_section() -> void:
	if _section.is_empty():
		_status.text = "请先点击轨道选择一段。"
		return
	var sequence: RefCounted = chart.rail_sequence
	sequence.route_authored = true
	var key := Sequence.junction_id(int(_section.start), int(_section.from))
	sequence.route_choices[key] = Sequence.section_id(_section)
	_edit()


func _refresh_route(sequence: RefCounted) -> void:
	_route_lane.select(clampi(sequence.route_start_lane, Sequence.MIN_LANE, Sequence.MAX_LANE) - Sequence.MIN_LANE)
	_route_branch.clear()
	_route_branch.add_item("轨段列表")
	_route_branch.set_item_metadata(0, {})
	for section: Dictionary in sequence.sections:
		var index := _route_branch.item_count
		_route_branch.add_item("%.1f s · %s · %s线" % [int(section.start) * Sequence.STEP,
			Sequence.LABELS[Sequence.SHAPES.find(section.shape)], Sequence.lane_label(int(section.from))])
		_route_branch.set_item_metadata(index, section)
		if section == _section:
			_route_branch.select(index)
	var path: Array[Dictionary] = sequence.route_path(sequence.planned_connections())
	var end := int(path.back().section.end) * Sequence.STEP if not path.is_empty() else 0.0
	_route_status.text = "路线延伸至 %.1f 秒 · %d 个转向" % [end, chart.route_notes(sequence.planned_connections()).size()] if sequence.route_authored else "选择路线后生成转向音符。"


func _build_track(pane: Control) -> void:
	var framing := _row(pane)
	var all := CheckButton.new()
	all.text = "整张轨道"
	framing.add_child(all)
	all.toggled.connect(func(value: bool) -> void:
		full_map = value
		page_changed.emit())
	_mirror_sync = CheckBox.new()
	_mirror_sync.text = "镜像同步制轨"
	_mirror_sync.tooltip_text = "从镜子门区间起铺时沿分裂门车道对称，其余沿中线对称。"
	framing.add_child(_mirror_sync)
	_mirror_fill = _button_ref(framing, "按镜子门同步补全镜像轨", _fill_mirror_doors)
	_label(pane, "双击行车点铺设弯道或直轨。")
	var travel := _row(pane)
	_label(travel, "列车速度 m/s")
	_travel_speed = _spin(travel, Sequence.MIN_SPEED, Sequence.MAX_SPEED, 0.5, Sequence.SPEED)
	_travel_speed.value_changed.connect(func(value: float) -> void:
		if chart != null:
			chart.rail_sequence.speed_mps = value
			_edit())
	_distance_label = _label(pane, "")
	_drive_preview = CheckButton.new()
	_drive_preview.text = "3D 行驶预览"
	_drive_preview.toggled.connect(func(enabled: bool) -> void:
		page_changed.emit()
		if enabled:
			drive_preview_requested.emit())
	pane.add_child(_drive_preview)
	_label(pane, "从时间游标开始铺设")
	var row := _row(pane)
	_from = _options(row, LANE_FROM_LABELS)
	_from.select(-Sequence.MIN_LANE)
	_to = _options(row, LANE_TO_LABELS)
	_to.select(-Sequence.MIN_LANE)
	_shape = _options(row, Sequence.LABELS)
	_length = _spin(row, 0.1, 180, 0.1, 1.0)
	_label(row, "秒")
	_button(row, "铺设", _lay)
	_keep_branch = CheckBox.new()
	_keep_branch.text = "保留原直轨作岔路"
	pane.add_child(_keep_branch)
	_button(row, "填充全曲直轨", _fill)
	var list := _row(pane)
	_section_list = _options(list, [])
	_section_list.item_selected.connect(_select_section)
	_button(list, "跳到末端", func() -> void:
		if not _section.is_empty():
			seek.emit(int(_section.end) * Sequence.STEP, preview_lane))
	_button(list, "删除轨段", _delete_section)
	_decorative_toggle = CheckBox.new()
	_decorative_toggle.text = "仅装饰支路（不生成强制事件）"
	_decorative_toggle.toggled.connect(func(value: bool) -> void:
		if _refreshing or _section.is_empty():
			return
		if value:
			_section["decorative"] = true
		else:
			_section.erase("decorative")
		_edit())
	pane.add_child(_decorative_toggle)
	var guide := _row(pane)
	_guide_hint = CheckBox.new()
	_guide_hint.text = "引导提示"
	guide.add_child(_guide_hint)
	_guide_hint.toggled.connect(func(enabled: bool) -> void:
		if not _refreshing and not _section.is_empty():
			if enabled:
				_section["guide_hint"] = true
			else:
				_section.erase("guide_hint")
			_edit())
	_label(guide, "提前量(s)")
	_guide_lead = _spin(guide, 0.0, 10.0, 0.05, 0.0)
	_guide_lead.allow_greater = true
	_guide_lead.tooltip_text = "0 使用谱面默认提前量。"
	_guide_lead.value_changed.connect(func(value: float) -> void:
		if not _refreshing and not _section.is_empty():
			if value > 0.0:
				_section["guide_lead_sec"] = value
			else:
				_section.erase("guide_lead_sec")
			_edit())
	var bindings := _row(pane)
	_bind_prop = _options(bindings, [])
	_bind_prop.item_selected.connect(func(index: int) -> void:
		_prop_id = str(_bind_prop.get_item_metadata(index)))
	_button(bindings, "部件绑定到所选轨段", _bind_selected_prop.bind(true))
	_button(bindings, "恢复按车道绑定", _bind_selected_prop.bind(false))


func _refresh_track_list(sequence: RefCounted) -> void:
	_section_list.clear()
	_section_list.add_item("已铺轨段")
	for section: Dictionary in sequence.sections:
		var deco_tag := "  [装饰]" if Sequence.is_decorative(section) else ""
		_section_list.add_item("%.1f–%.1f 秒  %s→%s  %s%s" % [int(section.start) * Sequence.STEP, int(section.end) * Sequence.STEP,
			Sequence.lane_label(int(section.from)), Sequence.lane_label(int(section.to)), Sequence.LABELS[Sequence.SHAPES.find(section.shape)], deco_tag])
	var index: int = sequence.sections.find(_section)
	_section_list.select(index + 1)
	if _decorative_toggle != null:
		_decorative_toggle.disabled = _section.is_empty()
		_decorative_toggle.set_pressed_no_signal(Sequence.is_decorative(_section))
	_guide_hint.disabled = _section.is_empty()
	_guide_hint.set_pressed_no_signal(_section.get("guide_hint", false) == true)
	_guide_lead.editable = not _section.is_empty()
	_guide_lead.set_value_no_signal(maxf(0.0, float(_section.get("guide_lead_sec", 0.0))))
	_bind_prop.clear()
	_bind_prop.add_item("选择轨道部件")
	_bind_prop.set_item_metadata(0, "")
	for prop: RefCounted in chart.track_props:
		var item: int = _bind_prop.item_count
		var kind := str(PROP_TYPE_LABELS.get(prop.prop_type, prop.prop_type))
		_bind_prop.add_item("%s %.3f 秒%s" % [kind, prop.time_sec, "  已绑定" if not prop.rail_section.is_empty() else ""])
		_bind_prop.set_item_metadata(item, prop.id)
		if prop.id == _prop_id:
			_bind_prop.select(item)


func _bind_selected_prop(use_section: bool) -> void:
	for prop: RefCounted in chart.track_props:
		if prop.id != _prop_id:
			continue
		if use_section:
			var tick := floori(float(prop.time_sec) / Sequence.STEP + 0.000001)
			if _section.is_empty() or tick < int(_section.start) or tick >= int(_section.end):
				_status.text = "请选择包含该部件时刻的轨段。可先在原「轨道部件轨」调整时间。"
				return
			prop.rail_section = Sequence.section_id(_section)
			prop.lane = int(_section.from)
		else:
			prop.rail_section = ""
		_edit()
		return
	_status.text = "请先在原「轨道部件轨」添加并选择一个部件。"


func _select_section(index: int) -> void:
	if index <= 0:
		_section = {}
		refresh()
		return
	_section = chart.rail_sequence.sections[index - 1]
	_from.select(clampi(int(_section.from), Sequence.MIN_LANE, Sequence.MAX_LANE) - Sequence.MIN_LANE)
	_to.select(clampi(int(_section.to), Sequence.MIN_LANE, Sequence.MAX_LANE) - Sequence.MIN_LANE)
	_shape.select(Sequence.SHAPES.find(_section.shape))
	_length.value = (int(_section.end) - int(_section.start)) * Sequence.STEP
	refresh()
	seek.emit(int(_section.start) * Sequence.STEP, preview_lane)


func _lay() -> void:
	var sequence: RefCounted = chart.rail_sequence
	var start := roundi(time / Sequence.STEP)
	var end := mini(floori(duration / Sequence.STEP + 0.0001), start + roundi(_length.value / Sequence.STEP))
	if end <= start:
		_status.text = "当前进度之后没有可铺的完整轨段。"
		return
	var from := _from.selected + Sequence.MIN_LANE
	var to := _to.selected + Sequence.MIN_LANE
	var shape: String = Sequence.SHAPES[_shape.selected]
	if (shape == "straight" and to != from) or (shape == "left" and to > from) or (shape == "right" and to < from):
		_status.text = "轨形与起终车道不匹配。"
		return
	var next: Array[Dictionary] = []
	var laid: Array[Dictionary] = []
	var continued_target := false
	for section: Dictionary in sequence.sections:
		var a := int(section.start)
		var b := int(section.end)
		if int(section.from) != from or b <= start or a >= end:
			next.append(section)
			continue
		if section.shape != "straight" or int(section.to) != from:
			if start <= a and end >= b and str(section.shape) != shape and a == start:
				next.append(section)
				continue
			_status.text = "这里已有曲线轨段。可先删除整段，或从同一接头建立分支。"
			return
		if a < start:
			var head := _slice_straight(section, a, start)
			next.append(head)
		if _keep_branch.button_pressed and shape != "straight" and a <= start and b >= end:
			var branch := _slice_straight(section, start, end)
			next.append(branch)
		if b > end:
			if to != from and not _keep_branch.button_pressed:
				if not continued_target and sequence.section_at(end, to).is_empty():
					var target_tail := b
					for track: Dictionary in sequence.sections:
						if int(track.from) == to and int(track.start) > end:
							target_tail = mini(target_tail, int(track.start))
					if target_tail > end:
						var cont := {"start": end, "end": target_tail, "from": to, "to": to, "shape": "straight"}
						if target_tail == b and section.has("exact_end"):
							cont["exact_end"] = section["exact_end"]
						next.append(cont)
						laid.append(cont)
						continued_target = true
			else:
				var tail := section.duplicate()
				tail.start = end
				next.append(tail)
	_section = {"start":start, "end":end, "from":from, "to":to, "shape":shape}
	next.append(_section)
	sequence.sections = next
	sequence.map_authored = true
	laid.push_front(_section)
	_sync_new_tracks(laid)
	_edit()


func _fill() -> void:
	if not chart.rail_sequence.sections.is_empty():
		_status.text = "已有轨段。可以用铺设工具补齐空白。"
		return
	chart.rail_sequence.map_authored = true
	chart.rail_sequence.make_single_track(duration, preview_lane)
	_edit()


func _delete_section() -> void:
	if not _section.is_empty():
		var deleted_id := Sequence.section_id(_section)
		chart.rail_sequence.sections.erase(_section)
		for junction: Variant in chart.rail_sequence.route_choices.keys():
			if str(chart.rail_sequence.route_choices[junction]) == deleted_id:
				chart.rail_sequence.route_choices.erase(junction)
		_section = {}
		_edit()


func _build_modes(pane: Control) -> void:
	_segment_mode_box = VBoxContainer.new()
	_segment_mode_box.add_theme_constant_override("separation", 4)
	pane.add_child(_segment_mode_box)
	_label(_segment_mode_box, "未标记的范围默认引导段。自由/引导/拼图段均可独立划分。")
	_mode_picker = _options(_segment_mode_box, [])
	_mode_picker.item_selected.connect(select_mode)
	var mode := _row(_segment_mode_box)
	_mode_kind = _options(mode, SEGMENT_LABELS)
	_mode_kind.select(0)
	_label(mode, "起点（秒）")
	_mode_start = _spin(mode, 0.0, 7200.0, 0.1, 0.0)
	_button(mode, "取播放位置", func() -> void: _mode_start.value = time)
	var end := _row(_segment_mode_box)
	_label(end, "终点（秒）")
	_mode_end = _spin(end, 0.0, 7200.0, 0.1, 4.0)
	_button(end, "取播放位置", func() -> void: _mode_end.value = time)
	var actions := _row(_segment_mode_box)
	_mode_kind.item_selected.connect(func(_index: int) -> void: _mode_dirty = true)
	_mode_start.value_changed.connect(func(_value: float) -> void: _mode_dirty = true)
	_mode_end.value_changed.connect(func(_value: float) -> void: _mode_dirty = true)
	_button(actions, "保存段落", _save_mode)
	_button(actions, "删除段落", func() -> void:
		if _mode_index >= 0:
			chart.rail_sequence.modes.remove_at(_mode_index)
			_mode_index = -1
			_mode_dirty = false
			_edit())
	_fill_free_props_btn = Button.new()
	_fill_free_props_btn.text = "给自由段放置障碍"
	_fill_free_props_btn.pressed.connect(_fill_free_props)
	actions.add_child(_fill_free_props_btn)

	# 草丛遮盖范围编辑轨道（严格位于轨道间隙，可按镜头车道对齐，3D世界坐标固定）
	var grass_sep := HSeparator.new()
	_segment_mode_box.add_child(grass_sep)
	var grass_hdr := _label(_segment_mode_box, "草丛遮盖范围（仅位于车道间隙 · 按镜头车道计算，最终固定不随镜头）")
	grass_hdr.add_theme_color_override("font_color", Color("#8ee6b3"))
	_grass_picker = _options(_segment_mode_box, [])
	_grass_picker.item_selected.connect(select_grass_range)
	var g_time_row := _row(_segment_mode_box)
	_label(g_time_row, "起点(s)")
	_grass_start = _spin(g_time_row, 0.0, 7200.0, 0.1, 0.0)
	_button(g_time_row, "取当前", func() -> void: _grass_start.value = snappedf(time, 0.1))
	_label(g_time_row, "终点(s)")
	_grass_end = _spin(g_time_row, 0.0, 7200.0, 0.1, 8.0)
	_button(g_time_row, "取当前", func() -> void: _grass_end.value = snappedf(time, 0.1))
	var g_gap_row := _row(_segment_mode_box)
	_label(g_gap_row, "左界")
	_grass_left_gap = _options(g_gap_row, Sequence.GRASS_GAP_LABELS)
	_grass_left_gap.select(0)
	_label(g_gap_row, "右界")
	_grass_right_gap = _options(g_gap_row, Sequence.GRASS_GAP_LABELS)
	_grass_right_gap.select(Sequence.GRASS_GAP_LABELS.size() - 1)
	_label(g_gap_row, "密度")
	_grass_density = _spin(g_gap_row, 0.25, 2.5, 0.1, 1.0)
	var g_ops := _row(_segment_mode_box)
	_button(g_ops, "按当前镜头车道居中", _align_grass_to_camera_lane)
	_button(g_ops, "保存草丛范围", _save_grass_range)
	_button(g_ops, "删除草丛范围", _delete_grass_range)

	# 特殊事件编辑区（原 F2 段落页内扩展，沿用 story_editor_overlay 文本列表风格）
	var sep := HSeparator.new()
	pane.add_child(sep)
	_bound_event_slot_hint = _label(pane, "特殊事件列表（当前未绑定槽位）")
	_bound_event_slot_hint.add_theme_color_override("font_color", Color("#9fd4e8"))

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(410, 320)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pane.add_child(scroll)

	var ev_box := VBoxContainer.new()
	ev_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ev_box.add_theme_constant_override("separation", 5)
	scroll.add_child(ev_box)

	_bound_event_list = ItemList.new()
	_bound_event_list.custom_minimum_size = Vector2(396, 86)
	_bound_event_list.item_selected.connect(select_bound_event)
	ev_box.add_child(_bound_event_list)

	var list_ops := _row(ev_box)
	_button(list_ops, "新增", _add_bound_event)
	_be_up_btn = _button_ref(list_ops, "上移", func() -> void: _move_bound_event(-1))
	_be_down_btn = _button_ref(list_ops, "下移", func() -> void: _move_bound_event(1))
	_be_del_btn = _button_ref(list_ops, "删除", _delete_bound_event)
	_be_preview_btn = _button_ref(list_ops, "预览", _preview_bound_event)

	var r_title := _row(ev_box)
	_label(r_title, "标题")
	_be_title = _line_edit(r_title, "事件标题", 160.0)
	_be_title.text_changed.connect(func(_t: String) -> void: _commit_bound_event_form())
	_label(r_title, "触发(s)")
	_be_time = _spin(r_title, 0.0, 7200.0, 0.01, 0.0)
	_be_time.custom_minimum_size.x = 78.0
	_be_time.value_changed.connect(func(_v: float) -> void: _commit_bound_event_form())
	_button(r_title, "取当前", func() -> void:
		if _bound_event_index >= 0:
			_be_time.value = snappedf(time, 0.01))

	var r_pos := _row(ev_box)
	_label(r_pos, "触发位置")
	_be_pos = _line_edit(r_pos, "路段/坐标标识", 150.0)
	_be_pos.text_changed.connect(func(_t: String) -> void: _commit_bound_event_form())
	_be_continue = CheckBox.new()
	_be_continue.text = "接续未走完路段"
	_be_continue.toggled.connect(func(_v: bool) -> void: _commit_bound_event_form())
	r_pos.add_child(_be_continue)

	var r_asset := _row(ev_box)
	_label(r_asset, "素材")
	_be_asset = _line_edit(r_asset, "res://... 或资源ID", 145.0)
	_be_asset.text_changed.connect(func(_t: String) -> void: _commit_bound_event_form())
	_label(r_asset, "指向")
	_be_target = _line_edit(r_asset, "目标对象", 120.0)
	_be_target.text_changed.connect(func(_t: String) -> void: _commit_bound_event_form())

	var r_act := _row(ev_box)
	_label(r_act, "动作")
	_be_action = _line_edit(r_act, "动作名", 140.0)
	_be_action.text_changed.connect(func(_t: String) -> void: _commit_bound_event_form())
	_label(r_act, "时长(s)")
	_be_duration = _spin(r_act, 0.0, 600.0, 0.05, 0.0)
	_be_duration.custom_minimum_size.x = 78.0
	_be_duration.value_changed.connect(func(_v: float) -> void: _commit_bound_event_form())

	var r_clear := _row(ev_box)
	_label(r_clear, "通关条件")
	_be_clear = _line_edit(r_clear, "留空则按时长/点击结束", 280.0)
	_be_clear.text_changed.connect(func(_t: String) -> void: _commit_bound_event_form())

	var r_ctrl := _row(ev_box)
	_be_ctrl_train = _check(r_ctrl, "控车辆")
	_be_ctrl_music = _check(r_ctrl, "控音乐")
	_be_ctrl_chart = _check(r_ctrl, "控谱面")
	_be_ctrl_input = _check(r_ctrl, "控输入")
	_be_wait_click = _check(r_ctrl, "等待点击")

	var r_ret := _row(ev_box)
	_label(r_ret, "结束返回")
	_be_return_mode = _options(r_ret, RETURN_MODE_LABELS)
	_be_return_mode.item_selected.connect(func(_i: int) -> void: _commit_bound_event_form())


func select_bound_event(index: int) -> void:
	if chart == null:
		return
	var events: Array = chart.bound_events
	if index < 0 or index >= events.size():
		_bound_event_index = -1
	else:
		_bound_event_index = index
	_refresh_bound_event_form()


func _refresh_bound_events() -> void:
	if _bound_event_list == null or chart == null:
		return
	var events: Array = chart.bound_events
	if _bound_event_index >= events.size():
		_bound_event_index = events.size() - 1
	_bound_event_list.clear()
	for i: int in range(events.size()):
		var ev: Dictionary = events[i]
		var title := str(ev.get("title", "")).strip_edges()
		if title.is_empty():
			title = str(ev.get("id", "ev_%02d" % (i + 1)))
		var act := str(ev.get("action", "")).strip_edges()
		var slot_num := int(ev.get("chart_slot", 0))
		var suffix := ""
		if not act.is_empty():
			suffix += " [%s]" % act
		if slot_num > 0:
			suffix += " (槽%d)" % slot_num
		_bound_event_list.add_item("#%d · %.2fs · %s%s" % [i + 1, float(ev.get("trigger_time_sec", 0.0)), title, suffix])
	if _bound_event_index >= 0 and _bound_event_index < _bound_event_list.item_count:
		_bound_event_list.select(_bound_event_index)
	_refresh_bound_event_form()


func _refresh_bound_event_form() -> void:
	if _be_title == null or chart == null:
		return
	var events: Array = chart.bound_events
	var valid := _bound_event_index >= 0 and _bound_event_index < events.size()
	_be_up_btn.disabled = not valid or _bound_event_index <= 0
	_be_down_btn.disabled = not valid or _bound_event_index >= events.size() - 1
	_be_del_btn.disabled = not valid
	_be_preview_btn.disabled = not valid
	for edit: LineEdit in [_be_title, _be_pos, _be_asset, _be_target, _be_action, _be_clear]:
		edit.editable = valid
	_be_time.editable = valid
	_be_duration.editable = valid
	for cb: CheckBox in [_be_continue, _be_ctrl_train, _be_ctrl_music, _be_ctrl_chart, _be_ctrl_input, _be_wait_click]:
		cb.disabled = not valid
	_be_return_mode.disabled = not valid
	var prev_refresh := _refreshing
	_refreshing = true
	if valid:
		var ev: Dictionary = events[_bound_event_index]
		_be_title.text = str(ev.get("title", ""))
		_be_time.max_value = maxf(duration, 7200.0)
		_be_time.set_value_no_signal(float(ev.get("trigger_time_sec", 0.0)))
		_be_pos.text = str(ev.get("trigger_pos", ""))
		_be_continue.set_pressed_no_signal(bool(ev.get("continue_remaining", true)))
		_be_asset.text = str(ev.get("asset", ""))
		_be_target.text = str(ev.get("target", ""))
		_be_action.text = str(ev.get("action", ""))
		_be_duration.set_value_no_signal(float(ev.get("duration_sec", 0.0)))
		_be_clear.text = str(ev.get("clear_condition", ""))
		_be_ctrl_train.set_pressed_no_signal(bool(ev.get("control_train", false)))
		_be_ctrl_music.set_pressed_no_signal(bool(ev.get("control_music", false)))
		_be_ctrl_chart.set_pressed_no_signal(bool(ev.get("control_chart", false)))
		_be_ctrl_input.set_pressed_no_signal(bool(ev.get("control_input", false)))
		_be_wait_click.set_pressed_no_signal(bool(ev.get("wait_click", false)))
		var ret_idx := RETURN_MODE_IDS.find(str(ev.get("end_return_mode", "continue")))
		_be_return_mode.select(maxi(0, ret_idx))
	else:
		_be_title.text = ""
		_be_time.set_value_no_signal(0.0)
		_be_pos.text = ""
		_be_continue.set_pressed_no_signal(true)
		_be_asset.text = ""
		_be_target.text = ""
		_be_action.text = ""
		_be_duration.set_value_no_signal(0.0)
		_be_clear.text = ""
		_be_ctrl_train.set_pressed_no_signal(false)
		_be_ctrl_music.set_pressed_no_signal(false)
		_be_ctrl_chart.set_pressed_no_signal(false)
		_be_ctrl_input.set_pressed_no_signal(false)
		_be_wait_click.set_pressed_no_signal(false)
		_be_return_mode.select(0)
	_refreshing = prev_refresh


func _commit_bound_event_form() -> void:
	if _refreshing or chart == null:
		return
	var events: Array = chart.bound_events
	if _bound_event_index < 0 or _bound_event_index >= events.size():
		return
	var ev: Dictionary = events[_bound_event_index]
	ev["title"] = _be_title.text
	ev["trigger_time_sec"] = _be_time.value
	ev["trigger_pos"] = _be_pos.text
	ev["continue_remaining"] = _be_continue.button_pressed
	ev["asset"] = _be_asset.text
	ev["target"] = _be_target.text
	ev["action"] = _be_action.text
	ev["duration_sec"] = _be_duration.value
	ev["clear_condition"] = _be_clear.text
	ev["control_train"] = _be_ctrl_train.button_pressed
	ev["control_music"] = _be_ctrl_music.button_pressed
	ev["control_chart"] = _be_ctrl_chart.button_pressed
	ev["control_input"] = _be_ctrl_input.button_pressed
	ev["wait_click"] = _be_wait_click.button_pressed
	ev["end_return_mode"] = RETURN_MODE_IDS[clampi(_be_return_mode.selected, 0, RETURN_MODE_IDS.size() - 1)]
	if active_slot > 0:
		ev["chart_slot"] = active_slot
	var title := str(ev.get("title", "")).strip_edges()
	if title.is_empty():
		title = str(ev.get("id", "ev_%02d" % (_bound_event_index + 1)))
	var act := str(ev.get("action", "")).strip_edges()
	var slot_num := int(ev.get("chart_slot", 0))
	var suffix := ""
	if not act.is_empty():
		suffix += " [%s]" % act
	if slot_num > 0:
		suffix += " (槽%d)" % slot_num
	if _bound_event_index < _bound_event_list.item_count:
		_bound_event_list.set_item_text(_bound_event_index, "#%d · %.2fs · %s%s" % [
			_bound_event_index + 1, float(ev.get("trigger_time_sec", 0.0)), title, suffix
		])
	changed.emit()


func _add_bound_event() -> void:
	if chart == null:
		return
	var used: Dictionary = {}
	for existing: Dictionary in chart.bound_events:
		used[str(existing.get("id", ""))] = true
	var idx := 1
	var next_id := "ev_01"
	while used.has("ev_%02d" % idx):
		idx += 1
	next_id = "ev_%02d" % idx
	var ev: Dictionary = Chart.normalize_bound_event({
		"id": next_id,
		"title": "特殊事件 %d" % idx,
		"trigger_time_sec": snappedf(time, 0.01),
		"chart_slot": active_slot,
	}, next_id)
	chart.bound_events.append(ev)
	_bound_event_index = chart.bound_events.size() - 1
	_edit()


func _move_bound_event(delta: int) -> void:
	if chart == null:
		return
	var events: Array = chart.bound_events
	var target := _bound_event_index + delta
	if _bound_event_index < 0 or target < 0 or target >= events.size():
		return
	var tmp: Dictionary = events[_bound_event_index]
	events[_bound_event_index] = events[target]
	events[target] = tmp
	_bound_event_index = target
	_edit()


func _delete_bound_event() -> void:
	if chart == null:
		return
	if _bound_event_index < 0 or _bound_event_index >= chart.bound_events.size():
		return
	chart.bound_events.remove_at(_bound_event_index)
	_bound_event_index = mini(_bound_event_index, chart.bound_events.size() - 1)
	_edit()


func _preview_bound_event() -> void:
	if chart == null or _bound_event_index < 0 or _bound_event_index >= chart.bound_events.size():
		return
	_be_time.apply()
	_be_duration.apply()
	_commit_bound_event_form()
	var ev: Dictionary = chart.bound_events[_bound_event_index].duplicate(true)
	seek.emit(float(ev.get("trigger_time_sec", time)), preview_lane)
	_status.text = "正在预览特殊事件：%s @ %.2fs" % [str(ev.get("title", ev.get("id", ""))), float(ev.get("trigger_time_sec", 0.0))]
	event_preview_requested.emit(ev)


func _refresh_modes(sequence: RefCounted) -> void:
	var dirty := _mode_dirty
	_mode_start.max_value = duration
	_mode_end.max_value = duration
	_mode_dirty = dirty
	_mode_picker.clear()
	_mode_picker.add_item("新建段落")
	for interval: Dictionary in sequence.modes:
		var kind_idx := maxi(0, SEGMENT_KINDS.find(str(interval.kind)))
		_mode_picker.add_item("%s · %.1f–%.1f s" % [SEGMENT_LABELS[kind_idx], interval.start, interval.end])
	_mode_picker.select(_mode_index + 1)


func select_mode(index: int) -> void:
	_mode_dirty = false
	_mode_index = index - 1
	if _mode_index < 0:
		return
	var item: Dictionary = chart.rail_sequence.modes[_mode_index]
	_mode_kind.select(maxi(0, SEGMENT_KINDS.find(str(item.kind))))
	_mode_start.set_value_no_signal(float(item.start))
	_mode_end.set_value_no_signal(float(item.end))


func _save_mode() -> void:
	_commit_mode_draft()
	_edit()


func _commit_mode_draft() -> void:
	var modes: Array[Dictionary] = chart.rail_sequence.modes
	var begin := _mode_start.value
	var end := _mode_end.value
	var kind_str: String = SEGMENT_KINDS[clampi(_mode_kind.selected, 0, SEGMENT_KINDS.size() - 1)]
	var item := {"start":begin, "end":end, "kind":kind_str}
	if _mode_index >= 0:
		modes[_mode_index] = item
	else:
		modes.append(item)
	chart.rail_sequence.sort()
	_mode_index = modes.find(item)
	_mode_dirty = false


func _refresh_grass_ranges(sequence: RefCounted) -> void:
	if _grass_picker == null:
		return
	_grass_start.max_value = maxf(duration, 1.0)
	_grass_end.max_value = maxf(duration, 1.0)
	_grass_picker.clear()
	_grass_picker.add_item("新建草丛范围")
	for gr: Dictionary in sequence.grass_ranges:
		_grass_picker.add_item("草丛 %.1f–%.1f s · [%.1f, %.1f] · 密%.1f" % [
			float(gr.get("start", 0.0)), float(gr.get("end", 0.0)),
			float(gr.get("left_gap", -3.5)), float(gr.get("right_gap", 3.5)),
			float(gr.get("density", 1.0)),
		])
	if _grass_index >= sequence.grass_ranges.size():
		_grass_index = -1
	_grass_picker.select(_grass_index + 1)


func select_grass_range(index: int) -> void:
	_grass_index = index - 1
	if chart == null or _grass_index < 0 or _grass_index >= chart.rail_sequence.grass_ranges.size():
		return
	var gr: Dictionary = chart.rail_sequence.grass_ranges[_grass_index]
	_grass_start.set_value_no_signal(float(gr.get("start", 0.0)))
	_grass_end.set_value_no_signal(float(gr.get("end", 4.0)))
	_grass_left_gap.select(Sequence.grass_gap_index(float(gr.get("left_gap", -3.5))))
	_grass_right_gap.select(Sequence.grass_gap_index(float(gr.get("right_gap", 3.5))))
	_grass_density.set_value_no_signal(float(gr.get("density", 1.0)))


func _align_grass_to_camera_lane() -> void:
	var ref_lane := clampi(preview_lane, Sequence.MIN_LANE, Sequence.MAX_LANE)
	var lg := Sequence.snap_grass_gap(float(ref_lane) - 1.5)
	var rg := Sequence.snap_grass_gap(float(ref_lane) + 1.5)
	_grass_left_gap.select(Sequence.grass_gap_index(lg))
	_grass_right_gap.select(Sequence.grass_gap_index(rg))
	_status.text = "已按当前镜头车道(%s)计算草丛范围 [%.1f, %.1f]（保存后在3D世界固定显示）" % [Sequence.lane_label(ref_lane), lg, rg]


func _save_grass_range() -> void:
	if chart == null:
		return
	var begin := _grass_start.value
	var end := _grass_end.value
	if end <= begin:
		_status.text = "草丛范围终点要晚于起点。"
		return
	var lg: float = Sequence.GRASS_GAP_POSITIONS[clampi(_grass_left_gap.selected, 0, Sequence.GRASS_GAP_POSITIONS.size() - 1)]
	var rg: float = Sequence.GRASS_GAP_POSITIONS[clampi(_grass_right_gap.selected, 0, Sequence.GRASS_GAP_POSITIONS.size() - 1)]
	if rg < lg:
		var tmp := lg
		lg = rg
		rg = tmp
	var entry := {
		"start": begin,
		"end": end,
		"left_gap": lg,
		"right_gap": rg,
		"density": clampf(_grass_density.value, 0.25, 2.5),
		"camera_ref_lane": clampi(preview_lane, Sequence.MIN_LANE, Sequence.MAX_LANE),
	}
	var list: Array[Dictionary] = chart.rail_sequence.grass_ranges
	if _grass_index >= 0 and _grass_index < list.size():
		list[_grass_index] = entry
	else:
		list.append(entry)
	chart.rail_sequence.sort()
	_grass_index = list.find(entry)
	_edit()


func _delete_grass_range() -> void:
	if chart == null:
		return
	if _grass_index >= 0 and _grass_index < chart.rail_sequence.grass_ranges.size():
		chart.rail_sequence.grass_ranges.remove_at(_grass_index)
		_grass_index = -1
		_edit()


func _fill_free_props() -> void:
	if _mode_index < 0 or _mode_index >= chart.rail_sequence.modes.size() or chart.rail_sequence.modes[_mode_index].kind != "free":
		_status.text = "请先保存并选中一个自由段。"
		return
	var item: Dictionary = chart.rail_sequence.modes[_mode_index]
	var index := 0
	var at := maxf(float(item.start) + 0.75, chart.get_first_input_time_sec())
	while at < float(item.end) - 0.15:
		var id := "free_%d" % roundi(at * 1000.0)
		if not chart.track_props.any(func(prop: RefCounted) -> bool: return prop.id == id):
			var prop = preload("res://scripts/data/chart_data.gd").TrackPropData.new()
			prop.id = id
			prop.time_sec = at
			prop.lane = [0, -1, 1, -2, 2, -3, 3][index % 7]
			prop.prop_type = "weed" if index % 3 == 1 else "bat"
			prop.hit_score_delta = 50 if prop.prop_type == "weed" else -50
			chart.track_props.append(prop)
		index += 1
		at += 0.9
	chart.sort_track_props()
	_edit()
	_status.text = "已避开谱面起点后 0.5 秒，填入可交互的草丛与蝙蝠。"


func _build_events(pane: Control) -> void:
	_label(pane, "双击断点成组 · 一圈为四格总秒数 · 悬停查看单格时长")
	_button(pane, "在当前位置生成断崖事件", func() -> void:
		var seq: RefCounted = chart.rail_sequence
		var segment: Dictionary = seq.route_section(time, seq.planned_connections())
		_auto_gap(chart.rail_sequence.world_point(segment, time)))
	var toolbar := _row(pane)
	_events = _options(toolbar, [])
	_events.item_selected.connect(_select_event)
	_button(toolbar, "新组", _new_event)
	_button(toolbar, "删除组", _delete_event)
	_label(toolbar, "一圈（秒）")
	_slot_speed = _spin(toolbar, 0.4, 60, 0.01, 2.0)
	_slot_speed.value_changed.connect(func(value: float) -> void:
		if chart != null and not _refreshing:
			var target_piece: int = chart.rail_sequence.resolved_event_slot(_event, chart.get_beat_sec()) if chart.rail_sequence.valid_event(_event) else clampi(int(_event.get("piece", 1)), 1, 4)
			_event.cycle_sec = value
			if _event_index >= 0 and _event_index < chart.rail_sequence.events.size():
				chart.rail_sequence.events[_event_index].cycle_sec = value
			if chart.rail_sequence.valid_event(_event):
				_event.piece = target_piece
				_event.start_slot = chart.rail_sequence.start_slot_for_target(_event, target_piece, chart.get_beat_sec())
			_edit()
			_slot_speed.tooltip_text = "单格 %.3f 秒" % (value/4.0))
	_puzzle_switch = CheckBox.new()
	_puzzle_switch.text = "拼图段"
	toolbar.add_child(_puzzle_switch)
	_puzzle_switch.toggled.connect(func(value: bool) -> void:
		_event.puzzle = value)
	for point: Array in [["show_tick", "四格出现点"], ["pick_tick", "弯道入口"], ["break_tick", "断点"]]:
		var row := _row(pane)
		_button(row, "定位到当前时间 · " + str(point[1]), _place_point.bind(point[0]))
		if point[0] == "show_tick":
			_show_lane = _options(row, LANE_FROM_LABELS)
			_show_lane.select(-Sequence.MIN_LANE)
		elif point[0] == "pick_tick":
			_pick_lane = _options(row, LANE_FROM_LABELS)
			_pick_lane.select(-Sequence.MIN_LANE)
		elif point[0] == "break_tick":
			_break_lane = _options(row, LANE_FROM_LABELS)
			_break_lane.select(-Sequence.MIN_LANE)
		_point_labels.append(_label(row, "未放置"))
	var pieces := _row(pane)
	_label(pieces, "正确轨件编号")
	_piece = _options(pieces, ["1", "2", "3", "4"])
	_piece.item_selected.connect(func(index: int) -> void:
		_event.piece = index + 1
		if chart.rail_sequence.valid_event(_event):
			_event.start_slot = chart.rail_sequence.start_slot_for_target(
				_event, index + 1, chart.get_beat_sec()
			)
		refresh())
	_button(pieces, "保存此组", _save_event)


func _refresh_event_list(sequence: RefCounted) -> void:
	_events.clear()
	_events.add_item("选择事件组")
	for index in sequence.events.size():
		_events.add_item("第 %d 组  %.1f 秒" % [index + 1, int(sequence.events[index].pick_tick) * Sequence.STEP])
	_events.select(_event_index + 1)
	var displayed_piece: int = sequence.resolved_event_slot(_event, chart.get_beat_sec()) if sequence.valid_event(_event) else clampi(int(_event.get("piece", 1)), 1, 4)
	_piece.select(displayed_piece - 1)
	_slot_speed.set_value_no_signal(4.0*sequence.slot_step(chart.get_beat_sec(),_event))
	_slot_speed.tooltip_text = "单格 %.3f 秒" % (_slot_speed.value/4.0)
	_puzzle_switch.set_pressed_no_signal(_event.get("puzzle", false))
	for index in _point_labels.size():
		var tick := int(_event.get(["show_tick", "pick_tick", "break_tick"][index], -1))
		_point_labels[index].text = "%.1f 秒" % (tick * Sequence.STEP) if tick >= 0 else "未放置"


func _new_event() -> void:
	_event_index = -1
	_event = {}
	refresh()


func _select_event(index: int) -> void:
	_event_index = index - 1
	_event = chart.rail_sequence.events[index - 1].duplicate(true) if index > 0 else {}
	if not _event.is_empty():
		_show_lane.select(clampi(int(_event.get("show_lane", _event.pick_lane)), Sequence.MIN_LANE, Sequence.MAX_LANE) - Sequence.MIN_LANE)
		_pick_lane.select(clampi(int(_event.pick_lane), Sequence.MIN_LANE, Sequence.MAX_LANE) - Sequence.MIN_LANE)
		_break_lane.select(clampi(int(_event.break_lane), Sequence.MIN_LANE, Sequence.MAX_LANE) - Sequence.MIN_LANE)
		seek.emit(int(_event.pick_tick) * Sequence.STEP, preview_lane)
	refresh()


func _build_map_menu() -> void:
	_map_menu = PopupMenu.new()
	_map_menu.theme = theme
	add_child(_map_menu)
	for dir: int in [-1, 1]:
		var submenu := PopupMenu.new()
		submenu.theme = theme
		submenu.name = "Left" if dir < 0 else "Right"
		submenu.add_item("保留直轨作岔路", 1)
		submenu.add_item("直轨改为弯道", 0)
		submenu.id_pressed.connect(func(keep: int) -> void: _create_bend(_map_anchor, dir, keep == 1))
		_map_menu.add_child(submenu)
		_map_menu.add_submenu_node_item("向左转" if dir < 0 else "向右转", submenu)
	_map_menu.add_item("以当前节点为起始点制造直达终点的直轨道", 100)
	_map_menu.id_pressed.connect(func(id: int) -> void:
		if id == 100:
			_fill_straight_tail(_map_anchor))


func activate_map_point(point: Vector3, where: Vector2) -> void:
	if _page == 1:
		_auto_gap(point)
	elif _page == 0:
		_map_anchor = point
		var inset := get_viewport().get_window().position + Vector2i(where)
		_map_menu.position = inset if DisplayServer.get_name() == "headless" else DisplayServer.mouse_get_position()
		_map_menu.popup()


func _fill_straight_tail(point: Vector3) -> void:
	if chart == null:
		return
	var seq: RefCounted = chart.rail_sequence
	var tick := maxi(0, roundi(-point.z / seq.speed_mps / Sequence.STEP))
	if tick * Sequence.STEP >= duration - 0.000001:
		_status.text = "当前节点已到曲尾。"
		return
	var lane := clampi(roundi(point.x / Sequence.LANE_WIDTH), Sequence.MIN_LANE, Sequence.MAX_LANE)
	var tail := {"start": tick, "end": ceili(duration / Sequence.STEP - 0.000001),
		"exact_end": duration, "from": lane, "to": lane, "shape": "straight"}
	for section: Dictionary in seq.sections.duplicate():
		if int(section.from) != lane or int(section.end) <= tick:
			continue
		# Keep branches at this junction and curves entering it from other lanes.
		if section.shape != "straight" and int(section.start) <= tick:
			continue
		var parts: Array[Dictionary] = []
		if int(section.start) < tick:
			parts.append(_slice_straight(section, int(section.start), tick))
		parts.append(tail)
		_replace_track(section, parts)
		seq.sections.erase(tail)
	tail.entry = tick > 0 and not seq.sections.any(func(section: Dictionary) -> bool:
		return int(section.end) == tick and int(section.to) == lane)
	seq.sections.append(tail)
	if tick == 0:
		seq.route_start_lane = lane
	if seq.route_authored:
		seq.route_choices[Sequence.junction_id(tick, lane)] = Sequence.section_id(tail)
	seq.map_authored = true
	_section = tail
	_sync_new_tracks([tail])
	_edit()
	_status.text = "已从 %.1f 秒沿%s线铺至曲尾" % [tick * Sequence.STEP, Sequence.lane_label(lane)]
	seek.emit(tick * Sequence.STEP, lane)


func _create_bend(point: Vector3, direction: int, keep: bool) -> void:
	if chart == null:
		return
	var seq: RefCounted = chart.rail_sequence
	var tick := maxi(0, roundi(-point.z / seq.speed_mps / Sequence.STEP))
	var lane := clampi(roundi(point.x / Sequence.LANE_WIDTH), Sequence.MIN_LANE, Sequence.MAX_LANE)
	var target := lane + direction
	if absi(target) > Sequence.MAX_LANE:
		_status.text = "已经在最外侧轨道，请选择向内转。"
		return
	var shape := "left" if direction < 0 else "right"
	var line: Dictionary = {}
	for track: Dictionary in seq.sections:
		if int(track.from) != lane or int(track.end) <= tick or int(track.start) > tick:
			continue
		if track.shape == "straight":
			line = track
		elif int(track.start) == tick and track.shape == shape:
			_status.text = "此处已有同向弯道。"
			return
		elif int(track.start) < tick:
			_status.text = "请在弯道的接头处铺轨。"
			return
	var last_tick := ceili(duration / Sequence.STEP - 0.000001)
	if line.is_empty() and seq.sections.is_empty():
		line = {"start": 0, "end": last_tick, "exact_end": duration, "from": lane, "to": lane, "shape": "straight"}
		seq.route_start_lane = lane
		seq.sections.append(line)
	var end := mini(int(line.get("end", last_tick)), tick + 7)
	if end <= tick:
		_status.text = "曲尾没有足够空间放置弯道。"
		return
	var bend := {"start": tick, "end": end, "from": lane, "to": target, "shape": shape}
	var laid: Array[Dictionary] = [bend]
	var outgoing_end: int = end
	if not line.is_empty():
		var replacements: Array[Dictionary] = []
		if int(line.start) < tick:
			replacements.append(_slice_straight(line, int(line.start), tick))
		if keep:
			replacements.append(_slice_straight(line, tick, int(line.end)))
		else:
			replacements.append(bend)
		_replace_track(line, replacements)
		outgoing_end = int(line.end)
		if end == outgoing_end and line.has("exact_end"):
			bend["exact_end"] = line.exact_end
	if not seq.sections.has(bend):
		seq.sections.append(bend)
	if not keep and seq.route_authored:
		seq.route_choices[Sequence.junction_id(tick, lane)] = Sequence.section_id(bend)
	if end < outgoing_end and seq.section_at(end, target).is_empty():
		var tail := outgoing_end
		for track: Dictionary in seq.sections:
			if int(track.from) == target and int(track.start) > end:
				tail = mini(tail, int(track.start))
		if tail > end:
			var cont := {"start": end, "end": tail, "from": target, "to": target, "shape": "straight"}
			if tail == outgoing_end and line.has("exact_end"):
				cont["exact_end"] = line.exact_end
			seq.sections.append(cont)
			laid.append(cont)
	seq.map_authored = true
	_section = bend
	_sync_new_tracks(laid)
	_edit()
	seek.emit(tick * Sequence.STEP, lane)


func _mirror_ranges() -> Array[Dictionary]:
	var ranges: Array[Dictionary] = []
	for interval: Dictionary in chart.mirror_intervals():
		var split: RefCounted = interval.split
		var closing: RefCounted = interval["return"]
		if closing == null and not bool(split.ext.get("open_at_finish", false)):
			continue
		var stop: float = closing.time_sec if closing != null else duration
		ranges.append({"start": ceili(split.time_sec / Sequence.STEP - 0.000001),
			"end": floori(stop / Sequence.STEP + 0.000001), "axis": int(split.lane)})
	return ranges


func _sync_new_tracks(tracks: Array[Dictionary]) -> void:
	if chart_mode != "drive":
		return
	var ranges := _mirror_ranges()
	if _mirror_sync.button_pressed:
		# Keep the axis at the operation's starting node for its full continuation.
		var tick := int(tracks[0].start)
		var axis := 0
		for region: Dictionary in ranges:
			if tick >= int(region.start) and tick < int(region.end):
				axis = int(region.axis)
				break
		for source: Dictionary in tracks:
			_reflect_track(source, {"start": source.start, "end": source.end, "axis": axis})
		return
	for source: Dictionary in tracks:
		for region: Dictionary in ranges:
			_reflect_track(source, region)


func _fill_mirror_doors() -> void:
	if chart == null:
		return
	var ranges := _mirror_ranges()
	if ranges.is_empty():
		_status.text = "请先放置配对的分裂门和回归门。"
		return
	var seq: RefCounted = chart.rail_sequence
	var path: Array[Dictionary] = seq.route_path(seq.planned_connections())
	var added := 0
	for region: Dictionary in ranges:
		for entry: Dictionary in path:
			added += _reflect_track(entry.section, region)
	_edit()
	_status.text = "已补全 %d 段镜像轨" % added if added else "没有需要补全的镜像轨。"


func _reflect_track(source: Dictionary, region: Dictionary) -> int:
	var start := maxi(int(source.start), int(region.start))
	var end := mini(int(source.end), int(region.end))
	var from := 2 * int(region.axis) - int(source.from)
	var to := 2 * int(region.axis) - int(source.to)
	if end <= start or absi(from) > Sequence.MAX_LANE or absi(to) > Sequence.MAX_LANE:
		return 0
	var shape: String = source.shape
	if shape == "straight":
		if from == int(source.from):
			return 0
		var gaps: Array[Vector2i] = [Vector2i(start, end)]
		for track: Dictionary in chart.rail_sequence.sections:
			if int(track.from) != from:
				continue
			var occupied := Vector2i(int(track.start), int(track.end))
			if track.shape != "straight" and occupied.x == start:
				continue # A bend and a straight can share the same junction.
			var empty: Array[Vector2i] = []
			for gap: Vector2i in gaps:
				if occupied.y <= gap.x or occupied.x >= gap.y:
					empty.append(gap)
					continue
				if occupied.x > gap.x:
					empty.append(Vector2i(gap.x, occupied.x))
				if occupied.y < gap.y:
					empty.append(Vector2i(occupied.y, gap.y))
			gaps = empty
		for gap: Vector2i in gaps:
			var straight := _slice_straight(source, gap.x, gap.y)
			straight.from = from
			straight.to = to
			chart.rail_sequence.sections.append(straight)
		return gaps.size()
	if start != int(source.start) or end != int(source.end):
		return 0 # A curve must have both of its original endpoints in the interval.
	var opposite := {"left": "right", "right": "left", "s_left": "s_right", "s_right": "s_left"}
	var mirrored := source.duplicate(true)
	mirrored.from = from
	mirrored.to = to
	mirrored.shape = opposite[shape]
	var approach: Dictionary = {}
	var mirrored_id := Sequence.section_id(mirrored)
	for track: Dictionary in chart.rail_sequence.sections:
		if int(track.from) != from or int(track.end) <= start or int(track.start) >= end:
			continue
		if Sequence.section_id(track) == mirrored_id:
			return 0
		if int(track.start) == start and track.shape != mirrored.shape:
			continue
		if track.shape == "straight" and int(track.start) < start:
			approach = track
		else:
			return 0
	if not approach.is_empty():
		var parts: Array[Dictionary] = [_slice_straight(approach, int(approach.start), start),
			_slice_straight(approach, start, int(approach.end))]
		_replace_track(approach, parts)
	chart.rail_sequence.sections.append(mirrored)
	return 1


func _slice_straight(section: Dictionary, start: int, end: int) -> Dictionary:
	var result := section.duplicate()
	result.start = start
	result.end = end
	if end != int(section.end):
		result.erase("exact_end")
	return result


func _replace_track(original: Dictionary, replacements: Array[Dictionary]) -> void:
	var seq: RefCounted = chart.rail_sequence
	seq.sections.erase(original)
	seq.sections.append_array(replacements)
	var previous := Sequence.section_id(original)
	for prop: RefCounted in chart.track_props:
		if prop.rail_section != previous:
			continue
		var tick := floori(float(prop.time_sec) / Sequence.STEP + 0.00001)
		prop.rail_section = ""
		for part: Dictionary in replacements:
			if tick >= int(part.start) and tick < int(part.end):
				prop.rail_section = Sequence.section_id(part)
				break
	for key: Variant in seq.route_choices.keys():
		if seq.route_choices[key] != previous:
			continue
		seq.route_choices.erase(key)
		for part: Dictionary in replacements:
			if Sequence.junction_id(int(part.start), int(part.from)) == key:
				seq.route_choices[key] = Sequence.section_id(part)
				break
	for event: Dictionary in seq.events:
		for field: String in ["pick", "break"]:
			var ref_key := field + "_section"
			if event.get(ref_key) != previous:
				continue
			for part: Dictionary in replacements:
				if int(part.start) == int(event.get(field + "_tick", -1)) and int(part.from) == int(event.get(field + "_lane", 0)):
					event[ref_key] = Sequence.section_id(part)
					break


func _auto_gap(point: Vector3) -> void:
	var seq: RefCounted = chart.rail_sequence
	var tick := roundi(-point.z / chart.rail_sequence.speed_mps / Sequence.STEP)
	var path: Array[Dictionary] = seq.route_path(seq.planned_connections())
	var bend: Dictionary = {}
	var target: Dictionary = {}
	for entry: Dictionary in path:
		var track: Dictionary = entry.section
		if int(track.start) >= tick or int(entry.at) >= tick:
			if int(track.start) == tick:
				target = track
			break
		if not Sequence.turn_direction(track).is_empty():
			bend = track
		if tick < int(track.end):
			target = track
			break
	if bend.is_empty() or target.is_empty() or target == bend or absf(chart.rail_sequence.world_point(target, tick * Sequence.STEP).x - point.x) > 1.4:
		_status.text = "请在选定路线的弯道之后双击断点。"
		return
	var pick := int(bend.start)
	if pick * Sequence.STEP + 0.000001 < chart.get_first_input_time_sec():
		_reject_before_first_input("选轨拐点")
		return
	for existing: Dictionary in seq.active_events():
		if tick >= int(existing.show_tick) and pick <= int(existing.break_tick):
			_status.text = "该位置与已有选轨事件重叠。"
			return
	var show := maxi(0, pick - maxi(1, roundi(chart.get_beat_sec() / Sequence.STEP)))
	for existing: Dictionary in seq.active_events():
		if int(existing.break_tick) < pick:
			show = maxi(show, int(existing.break_tick))
	var approach: Dictionary = seq.route_section(show * Sequence.STEP, seq.planned_connections())
	var gap := target
	if target.shape == "straight":
		var end := mini(int(target.end), tick + 6)
		var replacements: Array[Dictionary] = []
		if int(target.start) < tick:
			replacements.append(_slice_straight(target, int(target.start), tick))
		gap = _slice_straight(target, tick, end)
		replacements.append(gap)
		if end < int(target.end):
			replacements.append(_slice_straight(target, end, int(target.end)))
		_replace_track(target, replacements)
	elif int(target.start) != tick:
		_status.text = "断点可放在直轨上，或放在另一段弯道的入口。"
		return
	var draft := {"show_tick": show, "pick_tick": pick}
	var piece: int = seq.computed_event_slot(draft, chart.get_beat_sec())
	var start_slot: int = seq.start_slot_for_target(draft, piece, chart.get_beat_sec())
	_event = {"show_tick":show, "pick_tick":pick, "break_tick":tick,
		"show_lane":int(approach.from), "pick_lane":int(bend.from), "break_lane":int(gap.from),
		"pick_section":Sequence.section_id(bend), "break_section":Sequence.section_id(gap),
		"piece":piece, "start_slot":start_slot}
	_event_index = -1
	_save_event()
	_select_event(_event_index + 1)
	seek.emit(tick * Sequence.STEP, preview_lane)


func event_map_points() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not is_top_open() or _page != 1 or _event.is_empty():
		return result
	var seq: RefCounted = chart.rail_sequence
	for spec: Array in [["show", "四槽出现", Color("#db70e3")], ["pick", "弯道入口", Color("#60ded7")], ["break", "断点", Color("#ff6777")]]:
		var tick := int(_event.get(spec[0] + "_tick", -1))
		if tick < 0:
			continue
		var lane := int(_event.get(spec[0] + "_lane", 0))
		var segment: Dictionary = seq.section_at(tick, lane)
		if not segment.is_empty():
			result.append({"position":chart.rail_sequence.world_point(segment, tick * Sequence.STEP), "label":spec[1], "color":spec[2]})
	return result


func pick_world_track(point: Vector3) -> void:
	if _page not in [0, 1, 3] or chart == null:
		return
	var at := clampf(-point.z / chart.rail_sequence.speed_mps, 0.0, duration)
	var nearest: Dictionary = {}
	var distance := 1.1
	for section: Dictionary in chart.rail_sequence.sections:
		if at < int(section.start) * Sequence.STEP or at > int(section.end) * Sequence.STEP:
			continue
		var dx := absf(chart.rail_sequence.world_point(section, at).x - point.x)
		if dx < distance:
			distance = dx
			nearest = section
	if not nearest.is_empty():
		_section = nearest
		if _page == 1:
			var from_idx := clampi(int(_section.from), Sequence.MIN_LANE, Sequence.MAX_LANE) - Sequence.MIN_LANE
			_show_lane.select(from_idx)
			_pick_lane.select(from_idx)
			_break_lane.select(from_idx)
		_from.select(clampi(int(_section.from), Sequence.MIN_LANE, Sequence.MAX_LANE) - Sequence.MIN_LANE)
		_to.select(clampi(int(_section.to), Sequence.MIN_LANE, Sequence.MAX_LANE) - Sequence.MIN_LANE)
		_shape.select(Sequence.SHAPES.find(_section.shape))
		_length.set_value_no_signal((int(_section.end) - int(_section.start)) * Sequence.STEP)
		refresh()
	var target := snappedf(at, Sequence.STEP)
	if not nearest.is_empty() and _page == 1 and not Sequence.turn_direction(nearest).is_empty():
		target = int(nearest.start) * Sequence.STEP
	seek.emit(target, preview_lane)


func _place_point(key: String) -> void:
	var sequence: RefCounted = chart.rail_sequence
	var tick := roundi(time / Sequence.STEP)
	var previous_target: int = sequence.resolved_event_slot(_event, chart.get_beat_sec()) if sequence.valid_event(_event) else clampi(int(_event.get("piece", 1)), 1, 4)
	if key == "pick_tick" and _before_first_input(tick * Sequence.STEP):
		_reject_before_first_input("选轨拐点")
		return
	var lane := _pick_lane.selected + Sequence.MIN_LANE if key == "pick_tick" else _break_lane.selected + Sequence.MIN_LANE
	if key == "pick_tick" and not _section.is_empty() and not Sequence.turn_direction(_section).is_empty():
		tick = int(_section.start)
		lane = int(_section.from)
	if key == "show_tick":
		lane = _show_lane.selected + Sequence.MIN_LANE
		if sequence.section_at(tick, lane).is_empty():
			_status.text = "四格出现点必须放在所选车道的轨道上。"
			return
		_event.show_lane = lane
	else:
		var choices: Array[Dictionary] = sequence.outgoing(tick, lane)
		var section: Dictionary = _section if choices.has(_section) else {}
		if section.is_empty():
			for choice: Dictionary in choices:
				if key == "break_tick" or not Sequence.turn_direction(choice).is_empty():
					section = choice
					break
		if section.is_empty() or (key == "pick_tick" and Sequence.turn_direction(section).is_empty()):
			_status.text = "请跳到对应车道的轨段起点。选点要使用左弯或右弯。"
			return
		_event["pick_lane" if key == "pick_tick" else "break_lane"] = lane
		_event["pick_section" if key == "pick_tick" else "break_section"] = Sequence.section_id(section)
	_event[key] = tick
	if _event.has("show_tick") and _event.has("pick_tick") and int(_event.pick_tick) >= int(_event.show_tick):
		var target_piece: int = clampi(int(_event.get("piece", previous_target)), 1, 4)
		_event.piece = target_piece
		_event.start_slot = sequence.start_slot_for_target(_event, target_piece, chart.get_beat_sec())
	refresh()


func _save_event() -> void:
	if chart != null and _event_index < 0 and int(_event.get("pick_tick", -1)) >= 0 \
			and _before_first_input(int(_event.pick_tick) * Sequence.STEP):
		_reject_before_first_input("选轨事件")
		return
	_commit_event_draft()
	_edit()


func _commit_event_draft() -> void:
	var sequence: RefCounted = chart.rail_sequence
	if _event.is_empty():
		return
	for key: String in ["show_tick", "pick_tick", "break_tick", "pick_lane", "break_lane"]:
		if not _event.has(key):
			_event[key] = -1 if key.ends_with("_tick") else 0
	if _event_index >= 0 and _event_index < sequence.events.size():
		sequence.events[_event_index] = _event.duplicate(true)
	else:
		sequence.events.append(_event.duplicate(true))
	sequence.sort()
	_event_index = sequence.events.find(_event)


func commit_pending_edits() -> void:
	for field: SpinBox in [_mode_start, _mode_end, _grass_start, _grass_end, _grass_density, _slot_speed, _be_time, _be_duration]:
		if field != null and field.get_line_edit().has_focus():
			field.apply()
	_commit_bound_event_form()
	var sequence: RefCounted = chart.rail_sequence
	if not _event.is_empty() and (_event_index < 0 or _event_index >= sequence.events.size() or _event != sequence.events[_event_index]):
		_commit_event_draft()
	if _mode_dirty:
		_commit_mode_draft()
	if _guide_lead.get_line_edit().has_focus():
		_guide_lead.apply()
	if _page == 2:
		for angle: SpinBox in _angles:
			if angle.get_line_edit().has_focus():
				angle.apply()
	_commit_camera_draft()
	_edit()


func _commit_camera_draft() -> void:
	if not manual_pose.is_finite() and not manual_pan.is_finite():
		return
	var sequence: RefCounted = chart.rail_sequence
	var at := snappedf(time, 0.001)
	if not _key.is_empty() and absf(float(_key.time) - at) < 0.0005:
		at = float(_key.time)
	_key = {}
	for frame: Dictionary in sequence.cameras:
		if absf(float(frame.time) - at) < 0.0005:
			_key = frame
			break
	var pose: Vector3 = manual_pose if manual_pose.is_finite() else sequence.camera_pose(time)
	var pan: Vector2 = manual_pan if manual_pan.is_finite() else sequence.camera_pan(time)
	if _key.is_empty():
		_key = {"time":at, "curves":{}}
		sequence.cameras.append(_key)
	for axis in 3:
		_key[CHANNELS[axis]] = pose[axis]
	_key.pan_x = pan.x
	_key.pan_y = pan.y
	manual_pose = Vector3(INF, INF, INF)
	manual_pan = Vector2(INF, INF)
	sequence.sort()


func _delete_event() -> void:
	if _event_index >= 0 and _event_index < chart.rail_sequence.events.size():
		chart.rail_sequence.events.remove_at(_event_index)
	_new_event()
	_edit()


func _build_camera(pane: Control) -> void:
	_label(pane, "左键绕车头 · 双指捏合变焦 · Shift + 双指滑动平移")
	_frame_status = _label(pane, "")
	var nav := _row(pane)
	_button(nav, "行车原画预设", _b1_pose)
	_button(nav, "上一帧", _step_key.bind(-1))
	_button(nav, "下一帧", _step_key.bind(1))
	_button(nav, "−", _zoom_camera.bind(3.0))
	_button(nav, "＋", _zoom_camera.bind(-3.0))
	_view_zoom = HSlider.new()
	_view_zoom.min_value = 15
	_view_zoom.max_value = 100
	_view_zoom.custom_minimum_size.x = 130
	_view_zoom.value_changed.connect(func(value: float) -> void:
		_zoom_camera(value - _angles[2].value))
	nav.add_child(_view_zoom)
	var toolbar := _row(pane)
	_keys = _options(toolbar, [])
	_keys.item_selected.connect(_select_key)
	_button(toolbar, "在播放位置新建帧", _apply_key)
	_button(toolbar, "更新选中帧", _commit_pose)
	_button(toolbar, "删除帧", _delete_key)
	_button(toolbar, "恢复谱面镜头", func() -> void:
		manual_pose = Vector3(INF, INF, INF)
		manual_pan = Vector2(INF, INF)
		page_changed.emit())
	var row := _row(pane)
	for field: Array in [["水平",-720,720,0.0],["俯仰",-85,85,22.0],["视野",15,100,52.0]]:
		_label(row, field[0])
		var box := _spin(row, field[1], field[2], 0.1, field[3])
		box.suffix = "°"
		_angles.append(box)
		box.value_changed.connect(_update_pose)
	var mode_row := _row(pane)
	_label(mode_row, "到下一帧")
	_axis = _options(mode_row, ["水平角", "俯仰角", "视野角", "横向平移", "纵向平移"])
	_axis.item_selected.connect(func(_index: int) -> void: _refresh_curve())
	_mode = _options(mode_row, ["线性", "平滑", "保持", "自定义"])
	_mode.item_selected.connect(_set_curve_mode)
	_curve = CurveGraph.new()
	pane.add_child(_curve)
	_curve.curve_changed.connect(_set_curve)
	_overlay_hud_toggle = CheckBox.new()
	_overlay_hud_toggle.text = "叠加实玩界面预览"
	_overlay_hud_toggle.toggled.connect(func(enabled: bool) -> void:
		overlay_gameplay_hud = enabled
		page_changed.emit())
	pane.add_child(_overlay_hud_toggle)
	_label(pane, "运镜帧人物贴图与位移（作用于当前选中关键帧）")
	var sprite_row := _row(pane)
	_sprite_pose = OptionButton.new()
	_sprite_pose.fit_to_longest_item = false
	_sprite_pose.custom_minimum_size.x = 148
	for opt: Dictionary in DRIVER_POSE_OPTIONS:
		var idx := _sprite_pose.item_count
		_sprite_pose.add_item(str(opt.label))
		_sprite_pose.set_item_metadata(idx, str(opt.id))
		var icon_path := str(opt.icon)
		if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
			var tex := load(icon_path) as Texture2D
			if tex != null:
				var img := tex.get_image()
				if img != null and not img.is_empty():
					img.resize(24, 24, Image.INTERPOLATE_BILINEAR)
					_sprite_pose.set_item_icon(idx, ImageTexture.create_from_image(img))
	_sprite_pose.item_selected.connect(func(_i: int) -> void: _apply_sprite_ops())
	sprite_row.add_child(_sprite_pose)
	_sprite_visible = _options(sprite_row, ["显隐沿用", "显示人物", "隐藏人物"])
	_sprite_visible.item_selected.connect(func(_i: int) -> void: _apply_sprite_ops())
	_sprite_transition = _options(sprite_row, ["瞬切", "渐移"])
	_sprite_transition.item_selected.connect(func(_i: int) -> void: _apply_sprite_ops())
	var off_row := _row(pane)
	_label(off_row, "偏移 X")
	_sprite_off_x = _spin(off_row, -400.0, 400.0, 1.0, 0.0)
	_sprite_off_x.value_changed.connect(func(_v: float) -> void: _apply_sprite_ops())
	_label(off_row, "Y")
	_sprite_off_y = _spin(off_row, -400.0, 400.0, 1.0, 0.0)
	_sprite_off_y.value_changed.connect(func(_v: float) -> void: _apply_sprite_ops())


func _refresh_key_list(sequence: RefCounted) -> void:
	_keys.clear()
	_keys.add_item("选择关键帧")
	for key: Dictionary in sequence.cameras:
		_keys.add_item("%.2f 秒" % float(key.time))
	_keys.select(sequence.cameras.find(_key) + 1)
	_refresh_curve()


func _step_key(direction: int) -> void:
	if chart.rail_sequence.cameras.is_empty():
		return
	_select_key(clampi(_keys.selected + direction, 1, chart.rail_sequence.cameras.size()))


func _zoom_camera(delta: float) -> void:
	if chart == null:
		return
	if not manual_pose.is_finite():
		manual_pose = Vector3(_angles[0].value, _angles[1].value, _angles[2].value)
	manual_pose.z = clampf(manual_pose.z + delta, 15.0, 100.0)
	_angles[2].set_value_no_signal(manual_pose.z)
	_view_zoom.set_value_no_signal(manual_pose.z)
	page_changed.emit()


func _commit_pose() -> void:
	if _key.is_empty():
		_status.text = "请先选中要更新的关键帧。"
		return
	manual_pose = Vector3(INF, INF, INF)
	if manual_pan.is_finite():
		_key.pan_x = manual_pan.x
		_key.pan_y = manual_pan.y
	manual_pan = Vector2(INF, INF)
	for axis in 3:
		_key[CHANNELS[axis]] = _angles[axis].value
	_edit()


func _select_key(index: int) -> void:
	var frame: Dictionary = chart.rail_sequence.cameras[index - 1] if index > 0 else {}
	_commit_camera_draft()
	_key = frame
	_refresh_key_list(chart.rail_sequence)
	if not _key.is_empty():
		for axis in 3:
			_angles[axis].set_value_no_signal(float(_key[CHANNELS[axis]]))
		_view_zoom.set_value_no_signal(_angles[2].value)
		seek.emit(float(_key.time), preview_lane)
	update_playhead(time)
	_refresh_curve()


func _apply_key() -> void:
	var pose: Vector3 = manual_pose if manual_pose.is_finite() else chart.rail_sequence.camera_pose(time)
	for axis in 3:
		_angles[axis].set_value_no_signal(pose[axis])
	manual_pose = Vector3(INF, INF, INF)
	var sequence: RefCounted = chart.rail_sequence
	var at := snappedf(time, 0.001)
	_key = {}
	for key: Dictionary in sequence.cameras:
		if absf(float(key.time) - at) < 0.0005:
			_key = key
			break
	if _key.is_empty():
		var pan: Vector2 = chart.rail_sequence.camera_pan(at)
		_key = {"time":at, "curves":{}, "pan_x":pan.x, "pan_y":pan.y}
		sequence.cameras.append(_key)
	_commit_pose()


func _update_pose(_value: float) -> void:
	manual_pose = Vector3(_angles[0].value, _angles[1].value, _angles[2].value)
	_view_zoom.set_value_no_signal(manual_pose.z)
	page_changed.emit()


func _delete_key() -> void:
	chart.rail_sequence.cameras.erase(_key)
	_key = {}
	_edit()


func _refresh_curve() -> void:
	_axis.disabled = _key.is_empty()
	_mode.disabled = _key.is_empty()
	var curve: Dictionary = _key.get("curves", {}).get(CHANNELS[_axis.selected], {})
	_mode.select(maxi(0, MODES.find(curve.get("mode", "smooth"))))
	_curve.curve = curve.duplicate()
	_curve.queue_redraw()
	_refresh_sprite_ops()


func _refresh_sprite_ops() -> void:
	if _sprite_pose == null:
		return
	var disabled := _key.is_empty()
	_sprite_pose.disabled = disabled
	_sprite_visible.disabled = disabled
	_sprite_transition.disabled = disabled
	_sprite_off_x.editable = not disabled
	_sprite_off_y.editable = not disabled
	var ops: Dictionary = _key.get("sprite_ops", {}) if not disabled else {}
	var pose_id := str(ops.get("pose", ""))
	var pose_idx := 0
	for i in DRIVER_POSE_OPTIONS.size():
		if str(DRIVER_POSE_OPTIONS[i].id) == pose_id:
			pose_idx = i
			break
	_sprite_pose.select(pose_idx)
	var vis := int(ops.get("visible", -1))
	_sprite_visible.select(0 if vis < 0 else (1 if vis == 1 else 2))
	_sprite_transition.select(1 if str(ops.get("transition", "instant")) == "smooth" else 0)
	var off: Variant = ops.get("offset", [0.0, 0.0])
	var ox := float(off[0]) if off is Array and off.size() == 2 else 0.0
	var oy := float(off[1]) if off is Array and off.size() == 2 else 0.0
	_sprite_off_x.set_value_no_signal(ox)
	_sprite_off_y.set_value_no_signal(oy)


func _apply_sprite_ops() -> void:
	if _refreshing or _key.is_empty():
		return
	var pose_id := str(_sprite_pose.get_item_metadata(_sprite_pose.selected))
	var vis := -1 if _sprite_visible.selected == 0 else (1 if _sprite_visible.selected == 1 else 0)
	var transition := "smooth" if _sprite_transition.selected == 1 else "instant"
	var ox := _sprite_off_x.value
	var oy := _sprite_off_y.value
	if pose_id.is_empty() and vis == -1 and transition == "instant" and is_zero_approx(ox) and is_zero_approx(oy):
		_key.erase("sprite_ops")
	else:
		_key["sprite_ops"] = {
			"pose": pose_id,
			"visible": vis,
			"transition": transition,
			"offset": [ox, oy],
		}
	changed.emit()
	page_changed.emit()


func _set_curve_mode(index: int) -> void:
	var curve: Dictionary = _curve.curve.duplicate()
	curve.mode = MODES[index]
	_set_curve(curve)
	_curve.curve = curve.duplicate()
	_curve.queue_redraw()
	var frame := int(_keys.selected)
	if frame > 0 and frame < chart.rail_sequence.cameras.size() and is_equal_approx(time, float(_key.time)):
		var next: Dictionary = chart.rail_sequence.cameras[frame]
		seek.emit(lerpf(float(_key.time), float(next.time), 0.5), preview_lane)


func _set_curve(curve: Dictionary) -> void:
	if _key.is_empty():
		return
	if not _key.has("curves"):
		_key.curves = {}
	_key.curves[CHANNELS[_axis.selected]] = curve.duplicate()
	_mode.select(maxi(0,MODES.find(curve.get("mode","smooth"))))
	manual_pose = Vector3(INF, INF, INF)
	manual_pan = Vector2(INF, INF)
	changed.emit()
	page_changed.emit()


func _edit() -> void:
	chart.rail_sequence.sort()
	refresh()
	changed.emit()


func _row(parent: Control) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 5)
	parent.add_child(row)
	return row


func _options(parent: Control, labels: Array) -> OptionButton:
	var options := OptionButton.new()
	for label: String in labels:
		options.add_item(label)
	parent.add_child(options)
	return options


func _button(parent: Control, title: String, handler: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.pressed.connect(handler)
	parent.add_child(button)


func _button_ref(parent: Control, title: String, handler: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(handler)
	parent.add_child(button)
	return button


func _line_edit(parent: Control, placeholder: String, min_w: float) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.custom_minimum_size.x = min_w
	parent.add_child(edit)
	return edit


func _check(parent: Control, title: String) -> CheckBox:
	var cb := CheckBox.new()
	cb.text = title
	cb.toggled.connect(func(_v: bool) -> void: _commit_bound_event_form())
	parent.add_child(cb)
	return cb


func _label(parent: Control, title: String) -> Label:
	var label := Label.new()
	label.text = title
	parent.add_child(label)
	return label


func _spin(parent: Control, low: float, high: float, step: float, value: float) -> SpinBox:
	var box := SpinBox.new()
	box.min_value = low
	box.max_value = high
	box.step = step
	box.value = value
	parent.add_child(box)
	return box


func _b1_pose() -> void:
	if chart == null:
		return
	manual_pose = Vector3(-160.0, 34.0, 55.0)
	manual_pan = Vector2(-0.35, -1.64)
	_apply_key()
	page_changed.emit()


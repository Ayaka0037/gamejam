class_name ChartEditorOverlay
extends Control

signal editor_closed()
signal scrub_time_changed(time_sec: float)
signal play_state_changed(is_playing: bool)
signal chart_changed(chart: Chart)
signal save_requested(chart: Chart)

const Chart = preload("res://scripts/data/chart_data.gd")
const Rules = preload("res://scripts/core/judgment_rules.gd")

const VIEWPORT_SIZE: Vector2 = Vector2(1323.0, 959.0)
const TOP_BAR_HEIGHT: float = 56.0
const BOTTOM_BAR_HEIGHT: float = 185.0
const STEP_DELTA_SEC: float = 0.05
const MIN_SEGMENT_DURATION_SEC: float = 0.05
const MIN_SPLIT_REMAINDER_SEC: float = 0.02

const PART_IDS: PackedStringArray = ["cyan_arch", "yellow_barrier", "track_junction"]
const PART_LABELS: PackedStringArray = [
	"青蓝拱门 (cyan_arch)",
	"黄色横杆 (yellow_barrier)",
	"轨道岔口 (track_junction)",
]
const DIRECTION_IDS: PackedStringArray = ["left", "right"]
const DIRECTION_LABELS: PackedStringArray = ["左 (left)", "右 (right)"]
const EFFECT_IDS: PackedStringArray = ["rail_connect", "cliff_repair"]
const EFFECT_LABELS: PackedStringArray = ["接轨 (rail_connect)", "悬崖补道 (cliff_repair)"]
const TRACK_TYPE_IDS: PackedStringArray = [
	"straight",
	"left_turn",
	"right_turn",
	"cliff",
	"repair",
]
const TRACK_TYPE_LABELS: PackedStringArray = [
	"直轨 (straight)",
	"左转向 (left_turn)",
	"右转向 (right_turn)",
	"悬崖 (cliff)",
	"补道 (repair)",
]
const TRACK_TYPE_SHORT_LABELS: Dictionary = {
	"straight": "直轨",
	"left_turn": "左弯",
	"right_turn": "右弯",
	"cliff": "悬崖",
	"repair": "补道",
}
const TRACK_TYPE_COLORS: Dictionary = {
	"straight": Color(0.35, 0.48, 0.64, 0.48),
	"left_turn": Color(0.12, 0.78, 0.88, 0.58),
	"right_turn": Color(0.95, 0.74, 0.18, 0.58),
	"cliff": Color(0.92, 0.23, 0.28, 0.66),
	"repair": Color(0.18, 0.82, 0.48, 0.62),
}


class TimelineTrackControl extends Control:
	signal time_scrubbed(time_sec: float)
	signal node_selected(node_id: String, time_sec: float)
	signal brush_painted(start_sec: float, end_sec: float)

	var chart_ref: Chart = null
	var duration_sec: float = 22.0
	var current_time_sec: float = 0.0
	var selected_node_id: String = ""
	var brush_mode: bool = false
	var brush_track_type: String = "straight"

	var _dragging_scrub: bool = false
	var _dragging_brush: bool = false
	var _brush_anchor_sec: float = 0.0
	var _brush_cursor_sec: float = 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true

	func cancel_drag() -> void:
		_dragging_scrub = false
		_dragging_brush = false
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					var clicked_time: float = _x_to_time(mb.position.x)
					if brush_mode:
						_dragging_brush = true
						_brush_anchor_sec = clicked_time
						_brush_cursor_sec = clicked_time
						queue_redraw()
					else:
						var hit_node: Chart.ChartNodeData = _pick_node_at(mb.position)
						if hit_node != null:
							selected_node_id = hit_node.id
							node_selected.emit(hit_node.id, hit_node.time_sec)
						else:
							_dragging_scrub = true
							time_scrubbed.emit(clicked_time)
						queue_redraw()
					accept_event()
				else:
					if _dragging_brush:
						_dragging_brush = false
						_brush_cursor_sec = _x_to_time(mb.position.x)
						var a: float = minf(_brush_anchor_sec, _brush_cursor_sec)
						var b: float = maxf(_brush_anchor_sec, _brush_cursor_sec)
						if b - a >= MIN_SEGMENT_DURATION_SEC or is_equal_approx(b - a, MIN_SEGMENT_DURATION_SEC):
							brush_painted.emit(a, b)
						else:
							time_scrubbed.emit(_brush_cursor_sec)
						queue_redraw()
					_dragging_scrub = false
					accept_event()
			elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
				cancel_drag()
				time_scrubbed.emit(_x_to_time(mb.position.x))
				accept_event()
		elif event is InputEventMouseMotion:
			var mm: InputEventMouseMotion = event
			if _dragging_brush:
				_brush_cursor_sec = _x_to_time(mm.position.x)
				queue_redraw()
				accept_event()
			elif _dragging_scrub:
				time_scrubbed.emit(_x_to_time(mm.position.x))
				queue_redraw()
				accept_event()

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		if rect.size.x <= 4.0 or rect.size.y <= 4.0:
			return
		var font: Font = ThemeDB.fallback_font
		var font_size: int = 11

		# Base recessed track.
		draw_rect(rect, Color(0.03, 0.06, 0.11, 0.96), true)
		draw_rect(rect, Color(0.20, 0.50, 0.72, 0.75), false, 1.5)

		var safe_duration: float = maxf(duration_sec, 0.1)
		var ruler_h: float = 16.0
		var seg_top: float = ruler_h + 2.0
		var seg_h: float = maxf(16.0, (rect.size.y - ruler_h) * 0.45)
		var node_lane_top: float = seg_top + seg_h + 2.0
		var node_lane_h: float = maxf(14.0, rect.size.y - node_lane_top - 3.0)

		# Beat grid lines.
		var beat_sec: float = chart_ref.get_beat_sec() if chart_ref != null else 0.5
		if beat_sec >= 0.15:
			var beat_index: int = 0
			var t_beat: float = 0.0
			while t_beat <= safe_duration + 0.0001 and beat_index < 1200:
				var bx: float = _time_to_x(t_beat)
				var is_bar: bool = (beat_index % 4) == 0
				var grid_color := Color(0.26, 0.46, 0.64, 0.30) if is_bar else Color(0.18, 0.30, 0.44, 0.18)
				draw_line(Vector2(bx, ruler_h), Vector2(bx, rect.size.y - 2.0), grid_color, 1.0)
				beat_index += 1
				t_beat = float(beat_index) * beat_sec

		# Ruler background and second ticks.
		draw_rect(Rect2(0.0, 0.0, rect.size.x, ruler_h), Color(0.07, 0.13, 0.22, 0.95), true)
		draw_line(Vector2(0.0, ruler_h), Vector2(rect.size.x, ruler_h), Color(0.24, 0.54, 0.76, 0.65), 1.0)
		var sec_step: float = 1.0 if safe_duration <= 30.0 else (2.0 if safe_duration <= 70.0 else 5.0)
		var t_tick: float = 0.0
		while t_tick <= safe_duration + 0.001:
			var tx: float = _time_to_x(t_tick)
			draw_line(Vector2(tx, 0.0), Vector2(tx, ruler_h), Color(0.55, 0.78, 0.95, 0.60), 1.0)
			if font != null and tx + 24.0 <= rect.size.x:
				draw_string(
					font,
					Vector2(tx + 3.0, ruler_h - 3.0),
					"%ds" % roundi(t_tick),
					HORIZONTAL_ALIGNMENT_LEFT,
					-1.0,
					font_size,
					Color(0.75, 0.89, 0.98, 0.85)
				)
			t_tick += sec_step

		# Lane separator.
		draw_line(
			Vector2(0.0, node_lane_top - 1.0),
			Vector2(rect.size.x, node_lane_top - 1.0),
			Color(0.16, 0.32, 0.48, 0.55),
			1.0
		)

		# Track segments ribbon.
		if chart_ref != null:
			for seg: Chart.TrackSegmentData in chart_ref.segments:
				var sx: float = _time_to_x(seg.start_sec)
				var ex: float = _time_to_x(seg.end_sec)
				var seg_w: float = maxf(2.0, ex - sx)
				var fill_color: Color = TRACK_TYPE_COLORS.get(seg.track_type, Color(0.35, 0.48, 0.64, 0.5))
				var seg_rect := Rect2(sx, seg_top, seg_w, seg_h)
				draw_rect(seg_rect, fill_color, true)
				draw_rect(seg_rect, fill_color.lightened(0.28), false, 1.0)
				if font != null and seg_w >= 32.0:
					var short_name: String = str(TRACK_TYPE_SHORT_LABELS.get(seg.track_type, seg.track_type))
					if seg.metronome_enabled:
						short_name += "♪"
					draw_string(
						font,
						Vector2(sx + 4.0, seg_top + seg_h * 0.72),
						short_name,
						HORIZONTAL_ALIGNMENT_LEFT,
						seg_w - 6.0,
						font_size,
						Color(0.96, 0.99, 1.0, 0.95)
					)

		# Brush live drag preview.
		if _dragging_brush:
			var bx0: float = _time_to_x(minf(_brush_anchor_sec, _brush_cursor_sec))
			var bx1: float = _time_to_x(maxf(_brush_anchor_sec, _brush_cursor_sec))
			var preview_color: Color = TRACK_TYPE_COLORS.get(brush_track_type, Color(0.2, 0.8, 0.9, 0.5))
			preview_color.a = 0.72
			var preview_rect := Rect2(bx0, seg_top, maxf(2.0, bx1 - bx0), seg_h)
			draw_rect(preview_rect, preview_color, true)
			draw_rect(preview_rect, Color.WHITE, false, 1.5)

		# Chart node markers.
		if chart_ref != null:
			var marker_center_y: float = node_lane_top + node_lane_h * 0.52
			for node: Chart.ChartNodeData in chart_ref.nodes:
				var nx: float = _time_to_x(node.time_sec)
				var is_selected: bool = node.id == selected_node_id
				var node_color := Color(0.18, 0.92, 1.0, 1.0) if node.direction == "left" else Color(1.0, 0.72, 0.16, 1.0)
				var stem_width: float = 2.6 if is_selected else 1.8
				draw_line(
					Vector2(nx, ruler_h + 1.0),
					Vector2(nx, rect.size.y - 2.0),
					node_color if is_selected else Color(node_color.r, node_color.g, node_color.b, 0.72),
					stem_width
				)
				var radius: float = 6.5 if is_selected else 4.8
				if is_selected:
					draw_circle(Vector2(nx, marker_center_y), radius + 2.5, Color(1.0, 1.0, 1.0, 0.92))
				draw_circle(Vector2(nx, marker_center_y), radius, node_color)
				if font != null and is_selected:
					var tag: String = "%s%d" % ["L" if node.direction == "left" else "R", node.target_slot]
					var tag_x: float = clampf(nx + 7.0, 2.0, rect.size.x - 28.0)
					draw_string(
						font,
						Vector2(tag_x, marker_center_y + 4.0),
						tag,
						HORIZONTAL_ALIGNMENT_LEFT,
						-1.0,
						font_size,
						Color(1.0, 1.0, 1.0, 0.98)
					)

		# Playhead red line.
		var px: float = _time_to_x(current_time_sec)
		draw_line(Vector2(px, 0.0), Vector2(px, rect.size.y), Color(1.0, 0.22, 0.28, 0.98), 2.2)
		var tri := PackedVector2Array([
			Vector2(px - 6.0, 0.0),
			Vector2(px + 6.0, 0.0),
			Vector2(px, 9.0),
		])
		draw_colored_polygon(tri, Color(1.0, 0.26, 0.32, 1.0))

	func _time_to_x(time_sec: float) -> float:
		var usable_w: float = maxf(size.x - 16.0, 1.0)
		var ratio: float = clampf(time_sec / maxf(duration_sec, 0.1), 0.0, 1.0)
		return 8.0 + ratio * usable_w

	func _x_to_time(x_pos: float) -> float:
		var usable_w: float = maxf(size.x - 16.0, 1.0)
		var ratio: float = clampf((x_pos - 8.0) / usable_w, 0.0, 1.0)
		return snappedf(ratio * maxf(duration_sec, 0.1), 0.01)

	func _pick_node_at(pos: Vector2) -> Chart.ChartNodeData:
		if chart_ref == null:
			return null
		var best: Chart.ChartNodeData = null
		var best_dist: float = 10.0
		for node: Chart.ChartNodeData in chart_ref.nodes:
			var dist: float = absf(_time_to_x(node.time_sec) - pos.x)
			if dist <= best_dist:
				best_dist = dist
				best = node
		return best


var _chart: Chart = null
var _duration_sec: float = 22.0
var _current_time: float = 0.0
var _editor_active: bool = false
var _is_playing: bool = false
var _selected_node_id: String = ""
var _brush_mode: bool = false
var _brush_duration_sec: float = 2.0
var _selected_part_id: String = "cyan_arch"
var _selected_direction: String = "left"
var _selected_slot: int = 1
var _auto_slot_enabled: bool = true
var _selected_effect_type: String = "rail_connect"
var _selected_track_type: String = "cliff"
var _status_message: String = ""

var _ui_built: bool = false
var _updating_ui: bool = false

var _time_label: Label
var _bpm_spin: SpinBox
var _play_button: Button
var _status_label: Label
var _timeline_track: TimelineTrackControl
var _timeline_slider: HSlider

var _part_option: OptionButton
var _direction_option: OptionButton
var _slot_option: OptionButton
var _auto_slot_check: CheckBox
var _effect_option: OptionButton
var _selected_node_label: Label
var _delete_node_button: Button

var _brush_toggle: CheckButton
var _track_type_option: OptionButton
var _brush_duration_spin: SpinBox
var _segment_info_label: Label


func _init() -> void:
	name = "ChartEditorOverlay"
	size = VIEWPORT_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process_input(_editor_active)
	visibility_changed.connect(_on_visibility_changed)


func _ready() -> void:
	_build_ui()
	visible = _editor_active
	_on_visibility_changed()
	_refresh_ui()


func bind_chart(chart: Chart, total_duration_sec: float) -> void:
	_chart = chart
	_duration_sec = maxf(total_duration_sec if is_finite(total_duration_sec) else 22.0, 1.0)
	_current_time = clampf(_current_time, 0.0, _duration_sec)
	if _chart != null:
		_chart.sort_nodes_and_segments()
		if _selected_node_id.is_empty() or _find_node_by_id(_selected_node_id) == null:
			_selected_node_id = _chart.nodes[0].id if not _chart.nodes.is_empty() else ""
		_sync_auto_slot()
	else:
		_selected_node_id = ""
	_refresh_ui()


func set_current_time(time_sec: float, emit_signal: bool = false) -> void:
	var clamped: float = clampf(time_sec if is_finite(time_sec) else 0.0, 0.0, _duration_sec)
	_current_time = clamped
	_sync_auto_slot()
	_refresh_ui()
	if emit_signal:
		scrub_time_changed.emit(_current_time)


func get_current_time() -> float:
	return _current_time


func set_editor_active(active: bool) -> void:
	_editor_active = active
	if not active:
		_is_playing = false
	visible = active
	_on_visibility_changed()
	_refresh_ui()


func _on_visibility_changed() -> void:
	var active: bool = _editor_active and (is_visible_in_tree() if is_inside_tree() else visible)
	set_process_input(active)
	if active:
		return
	if _timeline_track != null:
		_timeline_track.cancel_drag()
	if is_inside_tree():
		var focus_owner: Control = get_viewport().gui_get_focus_owner()
		if focus_owner != null and is_ancestor_of(focus_owner):
			focus_owner.release_focus()


func is_editor_active() -> bool:
	return _editor_active


func set_playing_state(playing: bool) -> void:
	_is_playing = playing
	_refresh_ui()


func set_status_message(message: String) -> void:
	_status_message = message
	if _ui_built and _status_label != null:
		_status_label.text = _status_message


func get_selected_node() -> Chart.ChartNodeData:
	return _find_node_by_id(_selected_node_id)


func add_node_at_current_time(
	direction: String = "",
	target_slot: int = -1,
	part_id: String = "",
	effect_type: String = ""
) -> Chart.ChartNodeData:
	if _chart == null:
		return null

	var resolved_direction: String = direction if direction in DIRECTION_IDS else _selected_direction
	var resolved_part: String = part_id if not part_id.strip_edges().is_empty() else _selected_part_id
	var resolved_effect: String = effect_type if not effect_type.strip_edges().is_empty() else _selected_effect_type
	var node_time: float = _resolve_unique_node_time(_current_time)
	if not is_finite(node_time):
		set_status_message("当前时间轴没有可用的元件时间")
		return null

	var resolved_slot: int = target_slot
	if resolved_slot < 1 or resolved_slot > 4:
		if _auto_slot_enabled:
			resolved_slot = _compute_recommended_slot(node_time)
		else:
			resolved_slot = clampi(_selected_slot, 1, 4)

	var node: Chart.ChartNodeData = Chart.ChartNodeData.new()
	node.id = _generate_unique_node_id()
	node.time_sec = node_time
	node.direction = resolved_direction
	node.target_slot = resolved_slot
	node.part_id = resolved_part
	node.effect_type = resolved_effect
	node.ext = {"mirror": false, "camera_fx": "", "custom_tag": ""}

	_chart.nodes.append(node)
	_chart.sort_nodes_and_segments()
	_selected_node_id = node.id
	_selected_direction = resolved_direction
	_selected_slot = resolved_slot
	_selected_part_id = resolved_part
	_selected_effect_type = resolved_effect
	_status_message = "已添加 %s @ %.2fs [%s/槽%d]" % [
		node.id,
		node.time_sec,
		"左" if node.direction == "left" else "右",
		node.target_slot,
	]
	_refresh_ui()
	chart_changed.emit(_chart)
	return node


func paint_segment(
	start_sec: float, end_sec: float, track_type: String
) -> Chart.TrackSegmentData:
	if _chart == null or track_type not in Chart.VALID_TRACK_TYPES:
		return null
	if not is_finite(start_sec) or not is_finite(end_sec):
		return null

	var s: float = clampf(snappedf(minf(start_sec, end_sec), 0.01), 0.0, _duration_sec)
	var e: float = clampf(snappedf(maxf(start_sec, end_sec), 0.01), 0.0, _duration_sec)
	if e - s < MIN_SEGMENT_DURATION_SEC and not is_equal_approx(e - s, MIN_SEGMENT_DURATION_SEC):
		return null

	var used_ids: Dictionary[String, bool] = {}
	for existing: Chart.TrackSegmentData in _chart.segments:
		used_ids[existing.id] = true

	var next_segments: Array[Chart.TrackSegmentData] = []
	for seg: Chart.TrackSegmentData in _chart.segments:
		if seg.end_sec <= s or seg.start_sec >= e:
			next_segments.append(seg)
		elif seg.start_sec >= s and seg.end_sec <= e:
			# Fully covered by the painted range.
			continue
		elif seg.start_sec < s and seg.end_sec > e:
			# Split into left and right pieces around [s, e].
			var right_piece: Chart.TrackSegmentData = Chart.TrackSegmentData.new()
			right_piece.id = _next_segment_id(used_ids)
			right_piece.start_sec = e
			right_piece.end_sec = seg.end_sec
			right_piece.track_type = seg.track_type
			right_piece.metronome_enabled = seg.metronome_enabled
			seg.end_sec = s
			if seg.end_sec - seg.start_sec >= MIN_SPLIT_REMAINDER_SEC:
				next_segments.append(seg)
			if right_piece.end_sec - right_piece.start_sec >= MIN_SPLIT_REMAINDER_SEC:
				next_segments.append(right_piece)
		elif seg.start_sec < s and seg.end_sec > s:
			seg.end_sec = s
			if seg.end_sec - seg.start_sec >= MIN_SPLIT_REMAINDER_SEC:
				next_segments.append(seg)
		elif seg.start_sec < e and seg.end_sec > e:
			seg.start_sec = e
			if seg.end_sec - seg.start_sec >= MIN_SPLIT_REMAINDER_SEC:
				next_segments.append(seg)

	var painted: Chart.TrackSegmentData = Chart.TrackSegmentData.new()
	painted.id = _next_segment_id(used_ids)
	painted.start_sec = s
	painted.end_sec = e
	painted.track_type = track_type
	painted.metronome_enabled = track_type in ["cliff", "repair"]
	next_segments.append(painted)

	_chart.segments = next_segments
	_chart.sort_nodes_and_segments()
	_selected_track_type = track_type
	var label_name: String = str(TRACK_TYPE_SHORT_LABELS.get(track_type, track_type))
	_status_message = "已刷入轨道段 %s [%.2f~%.2fs]%s" % [
		label_name,
		painted.start_sec,
		painted.end_sec,
		" ♪节拍器" if painted.metronome_enabled else "",
	]
	_refresh_ui()
	chart_changed.emit(_chart)
	return painted


func remove_selected_node() -> bool:
	if _chart == null or _selected_node_id.is_empty():
		return false
	for index: int in range(_chart.nodes.size()):
		if _chart.nodes[index].id == _selected_node_id:
			var removed_id: String = _chart.nodes[index].id
			_chart.nodes.remove_at(index)
			_selected_node_id = ""
			if _chart.nodes.is_empty():
				_status_message = "已删除 %s（保存前至少需保留 1 个元件）" % removed_id
			else:
				_status_message = "已删除元件 %s" % removed_id
			_refresh_ui()
			chart_changed.emit(_chart)
			return true
	return false


func clear_segment_at_current_time() -> bool:
	if _chart == null:
		return false
	var seg: Chart.TrackSegmentData = _chart.get_segment_at(_current_time)
	if seg == null:
		_status_message = "当前时间无自定义轨道段"
		_refresh_ui()
		return false
	var idx: int = _chart.segments.find(seg)
	if idx < 0:
		return false
	_chart.segments.remove_at(idx)
	_status_message = "已清除轨道段 %s" % seg.id
	_refresh_ui()
	chart_changed.emit(_chart)
	return true


func _input(event: InputEvent) -> void:
	if not _editor_active or not is_visible_in_tree():
		return
	if not event is InputEventKey:
		return
	var key_event: InputEventKey = event
	if not key_event.pressed:
		return

	if key_event.keycode == KEY_F2 or key_event.keycode == KEY_ESCAPE:
		if not key_event.echo:
			get_viewport().set_input_as_handled()
			_request_close()
		return

	if key_event.ctrl_pressed or key_event.alt_pressed or key_event.meta_pressed:
		return
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit:
		return

	match key_event.keycode:
		KEY_LEFT:
			get_viewport().set_input_as_handled()
			set_current_time(_current_time - STEP_DELTA_SEC, true)
		KEY_RIGHT:
			get_viewport().set_input_as_handled()
			set_current_time(_current_time + STEP_DELTA_SEC, true)
		KEY_SPACE:
			if not key_event.echo:
				get_viewport().set_input_as_handled()
				_toggle_play()
		KEY_Q:
			if not key_event.echo:
				get_viewport().set_input_as_handled()
				add_node_at_current_time("left")
		KEY_E:
			if not key_event.echo:
				get_viewport().set_input_as_handled()
				add_node_at_current_time("right")
		KEY_1:
			if not key_event.echo:
				get_viewport().set_input_as_handled()
				_select_manual_slot(1)
		KEY_2:
			if not key_event.echo:
				get_viewport().set_input_as_handled()
				_select_manual_slot(2)
		KEY_3:
			if not key_event.echo:
				get_viewport().set_input_as_handled()
				_select_manual_slot(3)
		KEY_4:
			if not key_event.echo:
				get_viewport().set_input_as_handled()
				_select_manual_slot(4)
		KEY_DELETE, KEY_BACKSPACE:
			if not key_event.echo:
				get_viewport().set_input_as_handled()
				remove_selected_node()


func _build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	_build_top_toolbar()
	_build_bottom_dock()


func _build_top_toolbar() -> void:
	var top_panel := PanelContainer.new()
	top_panel.name = "TopToolbar"
	top_panel.position = Vector2.ZERO
	top_panel.size = Vector2(VIEWPORT_SIZE.x, TOP_BAR_HEIGHT)
	top_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	top_panel.add_theme_stylebox_override("panel", _make_bar_style(false))
	add_child(top_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	top_panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)

	var title := _make_label("制谱器", 18, Color(0.42, 0.90, 1.0, 1.0))
	title.custom_minimum_size = Vector2(72.0, 0.0)
	row.add_child(title)

	_time_label = _make_label("00.00s / 22.00s", 16, Color(0.95, 0.98, 1.0, 1.0))
	_time_label.custom_minimum_size = Vector2(150.0, 0.0)
	row.add_child(_time_label)

	row.add_child(_make_label("BPM", 14, Color(0.72, 0.86, 0.96, 1.0)))
	_bpm_spin = SpinBox.new()
	_bpm_spin.min_value = 40.0
	_bpm_spin.max_value = 300.0
	_bpm_spin.step = 1.0
	_bpm_spin.value = 120.0
	_bpm_spin.custom_minimum_size = Vector2(82.0, 32.0)
	_bpm_spin.value_changed.connect(_on_bpm_changed)
	row.add_child(_bpm_spin)

	var step_back := _make_button("-0.05s", Color(0.14, 0.25, 0.38, 0.95), 72.0)
	step_back.pressed.connect(func() -> void: set_current_time(_current_time - STEP_DELTA_SEC, true))
	row.add_child(step_back)

	_play_button = _make_button("▶ 播放", Color(0.12, 0.44, 0.62, 0.98), 94.0)
	_play_button.pressed.connect(_toggle_play)
	row.add_child(_play_button)

	var step_fwd := _make_button("+0.05s", Color(0.14, 0.25, 0.38, 0.95), 72.0)
	step_fwd.pressed.connect(func() -> void: set_current_time(_current_time + STEP_DELTA_SEC, true))
	row.add_child(step_fwd)

	_status_label = _make_label("快捷键: Space播放 | ←/→微调 | Q左/E右添加 | 1~4槽位 | Del删除", 13, Color(0.68, 0.85, 0.92, 0.92))
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.clip_text = true
	row.add_child(_status_label)

	var save_btn := _make_button("保存到 JSON", Color(0.12, 0.52, 0.38, 0.98), 118.0)
	save_btn.pressed.connect(_on_save_pressed)
	row.add_child(save_btn)

	var close_btn := _make_button("退出制谱器 (F2)", Color(0.62, 0.20, 0.24, 0.98), 132.0)
	close_btn.pressed.connect(_request_close)
	row.add_child(close_btn)


func _build_bottom_dock() -> void:
	var bottom_panel := PanelContainer.new()
	bottom_panel.name = "BottomDock"
	bottom_panel.position = Vector2(0.0, VIEWPORT_SIZE.y - BOTTOM_BAR_HEIGHT)
	bottom_panel.size = Vector2(VIEWPORT_SIZE.x, BOTTOM_BAR_HEIGHT)
	bottom_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	bottom_panel.add_theme_stylebox_override("panel", _make_bar_style(true))
	add_child(bottom_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	bottom_panel.add_child(margin)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	margin.add_child(stack)

	# Row 1a: Custom timeline canvas.
	_timeline_track = TimelineTrackControl.new()
	_timeline_track.name = "TimelineTrack"
	_timeline_track.custom_minimum_size = Vector2(0.0, 62.0)
	_timeline_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline_track.time_scrubbed.connect(func(t: float) -> void: set_current_time(t, true))
	_timeline_track.node_selected.connect(_on_timeline_node_selected)
	_timeline_track.brush_painted.connect(_on_timeline_brush_painted)
	stack.add_child(_timeline_track)

	# Row 1b: Slim HSlider for smooth scrubbing.
	_timeline_slider = HSlider.new()
	_timeline_slider.focus_mode = Control.FOCUS_NONE
	_timeline_slider.name = "TimelineSlider"
	_timeline_slider.min_value = 0.0
	_timeline_slider.max_value = _duration_sec
	_timeline_slider.step = 0.01
	_timeline_slider.custom_minimum_size = Vector2(0.0, 18.0)
	_timeline_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline_slider.value_changed.connect(_on_slider_value_changed)
	stack.add_child(_timeline_slider)

	# Row 2: Element quick-add bar ("一键添加元件").
	var node_row := HBoxContainer.new()
	node_row.add_theme_constant_override("separation", 8)
	stack.add_child(node_row)

	node_row.add_child(_make_label("一键添加元件", 14, Color(0.45, 0.90, 1.0, 1.0)))

	_part_option = OptionButton.new()
	_part_option.custom_minimum_size = Vector2(162.0, 32.0)
	_part_option.fit_to_longest_item = false
	_part_option.clip_text = true
	_part_option.focus_mode = Control.FOCUS_NONE
	for label: String in PART_LABELS:
		_part_option.add_item(label)
	_part_option.item_selected.connect(_on_part_selected)
	node_row.add_child(_part_option)

	_direction_option = OptionButton.new()
	_direction_option.custom_minimum_size = Vector2(84.0, 32.0)
	_direction_option.fit_to_longest_item = false
	_direction_option.clip_text = true
	_direction_option.focus_mode = Control.FOCUS_NONE
	for label: String in DIRECTION_LABELS:
		_direction_option.add_item(label)
	_direction_option.item_selected.connect(_on_direction_selected)
	node_row.add_child(_direction_option)

	_slot_option = OptionButton.new()
	_slot_option.custom_minimum_size = Vector2(76.0, 32.0)
	_slot_option.fit_to_longest_item = false
	_slot_option.clip_text = true
	_slot_option.focus_mode = Control.FOCUS_NONE
	for slot_idx: int in range(1, 5):
		_slot_option.add_item("槽位 %d" % slot_idx)
	_slot_option.item_selected.connect(_on_slot_selected)
	node_row.add_child(_slot_option)

	_auto_slot_check = CheckBox.new()
	_auto_slot_check.focus_mode = Control.FOCUS_NONE
	_auto_slot_check.text = "自动对齐槽位"
	_auto_slot_check.button_pressed = _auto_slot_enabled
	_auto_slot_check.toggled.connect(_on_auto_slot_toggled)
	node_row.add_child(_auto_slot_check)

	_effect_option = OptionButton.new()
	_effect_option.custom_minimum_size = Vector2(144.0, 32.0)
	_effect_option.fit_to_longest_item = false
	_effect_option.clip_text = true
	_effect_option.focus_mode = Control.FOCUS_NONE
	for label: String in EFFECT_LABELS:
		_effect_option.add_item(label)
	_effect_option.item_selected.connect(_on_effect_selected)
	node_row.add_child(_effect_option)

	var add_node_btn := _make_button("+ 在当前秒一键添加元件", Color(0.10, 0.48, 0.68, 0.98), 180.0)
	add_node_btn.pressed.connect(func() -> void: add_node_at_current_time())
	node_row.add_child(add_node_btn)

	_delete_node_button = _make_button("删除选中元件", Color(0.56, 0.22, 0.24, 0.95), 112.0)
	_delete_node_button.pressed.connect(func() -> void: remove_selected_node())
	node_row.add_child(_delete_node_button)

	_selected_node_label = _make_label("未选中", 13, Color(0.84, 0.92, 0.98, 0.92))
	_selected_node_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_selected_node_label.custom_minimum_size.x = 160.0
	_selected_node_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_selected_node_label.clip_text = true
	node_row.add_child(_selected_node_label)

	# Row 3: Track procedural auto-brush bar.
	var brush_row := HBoxContainer.new()
	brush_row.add_theme_constant_override("separation", 8)
	stack.add_child(brush_row)

	brush_row.add_child(_make_label("轨道自动笔刷", 14, Color(1.0, 0.80, 0.36, 1.0)))

	_brush_toggle = CheckButton.new()
	_brush_toggle.focus_mode = Control.FOCUS_NONE
	_brush_toggle.text = "时间轴拖拽刷入"
	_brush_toggle.button_pressed = _brush_mode
	_brush_toggle.toggled.connect(_on_brush_toggled)
	brush_row.add_child(_brush_toggle)

	_track_type_option = OptionButton.new()
	_track_type_option.custom_minimum_size = Vector2(158.0, 32.0)
	_track_type_option.fit_to_longest_item = false
	_track_type_option.clip_text = true
	_track_type_option.focus_mode = Control.FOCUS_NONE
	for label: String in TRACK_TYPE_LABELS:
		_track_type_option.add_item(label)
	_track_type_option.select(TRACK_TYPE_IDS.find(_selected_track_type))
	_track_type_option.item_selected.connect(_on_track_type_selected)
	brush_row.add_child(_track_type_option)

	brush_row.add_child(_make_label("段落时长(s)", 13, Color(0.75, 0.88, 0.96, 1.0)))
	_brush_duration_spin = SpinBox.new()
	_brush_duration_spin.min_value = 0.2
	_brush_duration_spin.max_value = 30.0
	_brush_duration_spin.step = 0.25
	_brush_duration_spin.value = _brush_duration_sec
	_brush_duration_spin.custom_minimum_size = Vector2(82.0, 32.0)
	_brush_duration_spin.value_changed.connect(_on_brush_duration_changed)
	brush_row.add_child(_brush_duration_spin)

	var paint_btn := _make_button("+ 在当前秒刷入轨道段", Color(0.56, 0.40, 0.12, 0.98), 170.0)
	paint_btn.pressed.connect(_on_paint_current_segment_pressed)
	brush_row.add_child(paint_btn)

	var clear_seg_btn := _make_button("清除当前段", Color(0.36, 0.24, 0.28, 0.95), 98.0)
	clear_seg_btn.pressed.connect(func() -> void: clear_segment_at_current_time())
	brush_row.add_child(clear_seg_btn)

	_segment_info_label = _make_label("当前段: 默认直轨", 13, Color(0.84, 0.92, 0.98, 0.92))
	_segment_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_segment_info_label.clip_text = true
	brush_row.add_child(_segment_info_label)


func _refresh_ui() -> void:
	if not _ui_built:
		return
	_updating_ui = true

	_time_label.text = "%05.2fs / %05.2fs" % [_current_time, _duration_sec]
	_play_button.text = "⏸ 暂停" if _is_playing else "▶ 播放"
	if _chart != null:
		_bpm_spin.value = _chart.bpm

	_timeline_slider.max_value = _duration_sec
	_timeline_slider.value = _current_time

	_timeline_track.chart_ref = _chart
	_timeline_track.duration_sec = _duration_sec
	_timeline_track.current_time_sec = _current_time
	_timeline_track.selected_node_id = _selected_node_id
	_timeline_track.brush_mode = _brush_mode
	_timeline_track.brush_track_type = _selected_track_type
	_timeline_track.queue_redraw()

	var part_idx: int = PART_IDS.find(_selected_part_id)
	if part_idx >= 0:
		_part_option.select(part_idx)
	var dir_idx: int = DIRECTION_IDS.find(_selected_direction)
	if dir_idx >= 0:
		_direction_option.select(dir_idx)
	_slot_option.select(clampi(_selected_slot - 1, 0, 3))
	_auto_slot_check.button_pressed = _auto_slot_enabled
	var eff_idx: int = EFFECT_IDS.find(_selected_effect_type)
	if eff_idx >= 0:
		_effect_option.select(eff_idx)

	var selected_node: Chart.ChartNodeData = _find_node_by_id(_selected_node_id)
	_delete_node_button.disabled = selected_node == null
	if selected_node != null:
		_selected_node_label.text = "选中: %s @ %.2fs [%s/槽%d]" % [
			selected_node.id,
			selected_node.time_sec,
			"左" if selected_node.direction == "left" else "右",
			selected_node.target_slot,
		]
	else:
		_selected_node_label.text = "共 %d 个元件 | 未选中" % (_chart.nodes.size() if _chart != null else 0)

	_selected_node_label.tooltip_text = _selected_node_label.text

	_brush_toggle.button_pressed = _brush_mode
	var track_idx: int = TRACK_TYPE_IDS.find(_selected_track_type)
	if track_idx >= 0:
		_track_type_option.select(track_idx)
	_brush_duration_spin.value = _brush_duration_sec

	var current_seg: Chart.TrackSegmentData = _chart.get_segment_at(_current_time) if _chart != null else null
	if current_seg != null:
		var seg_name: String = str(TRACK_TYPE_SHORT_LABELS.get(current_seg.track_type, current_seg.track_type))
		_segment_info_label.text = "当前段: %s [%.2f~%.2fs]%s" % [
			seg_name,
			current_seg.start_sec,
			current_seg.end_sec,
			" ♪节拍器" if current_seg.metronome_enabled else "",
		]
	else:
		var seg_count: int = _chart.segments.size() if _chart != null else 0
		_segment_info_label.text = "当前段: 默认直轨 (共 %d 段)" % seg_count

	if not _status_message.is_empty():
		_status_label.text = _status_message

	_updating_ui = false


func _toggle_play() -> void:
	_is_playing = not _is_playing
	_refresh_ui()
	play_state_changed.emit(_is_playing)


func _request_close() -> void:
	if not _editor_active:
		return
	set_editor_active(false)
	editor_closed.emit()


func _select_manual_slot(slot_number: int) -> void:
	_auto_slot_enabled = false
	_selected_slot = clampi(slot_number, 1, 4)
	_status_message = "目标槽位已切换为槽位 %d" % _selected_slot
	_refresh_ui()


func _sync_auto_slot() -> void:
	if _auto_slot_enabled:
		_selected_slot = _compute_recommended_slot(_current_time)


func _compute_recommended_slot(time_sec: float) -> int:
	var step_sec: float = 0.5
	if _chart != null and _chart.timing != null and _chart.timing.slot_step_sec > 0.0:
		step_sec = _chart.timing.slot_step_sec
	return Rules.compute_active_slot(time_sec, step_sec)


func _resolve_unique_node_time(raw_time_sec: float) -> float:
	var candidate: float = clampf(snappedf(raw_time_sec, 0.01), 0.05, maxf(0.05, _duration_sec))
	if _chart == null:
		return candidate
	while _has_node_near_time(candidate) and candidate + 0.01 <= _duration_sec:
		candidate = snappedf(candidate + 0.01, 0.01)
	while _has_node_near_time(candidate) and candidate - 0.01 >= 0.05:
		candidate = snappedf(candidate - 0.01, 0.01)
	return NAN if _has_node_near_time(candidate) else candidate


func _has_node_near_time(time_sec: float) -> bool:
	if _chart == null:
		return false
	for node: Chart.ChartNodeData in _chart.nodes:
		if absf(node.time_sec - time_sec) < 0.005:
			return true
	return false


func _generate_unique_node_id() -> String:
	var used: Dictionary[String, bool] = {}
	if _chart != null:
		for node: Chart.ChartNodeData in _chart.nodes:
			used[node.id] = true
	var index: int = 1
	while true:
		var candidate: String = "node_%02d" % index
		if not used.has(candidate):
			return candidate
		index += 1
	return "node_01"


func _next_segment_id(used: Dictionary[String, bool]) -> String:
	var index: int = 1
	while true:
		var candidate: String = "seg_%02d" % index
		if not used.has(candidate):
			used[candidate] = true
			return candidate
		index += 1
	return "seg_01"


func _find_node_by_id(node_id: String) -> Chart.ChartNodeData:
	if _chart == null or node_id.is_empty():
		return null
	for node: Chart.ChartNodeData in _chart.nodes:
		if node.id == node_id:
			return node
	return null


func _on_bpm_changed(new_bpm: float) -> void:
	if _updating_ui or _chart == null:
		return
	_chart.bpm = maxf(new_bpm, 1.0)
	_status_message = "BPM 已更新为 %.0f" % _chart.bpm
	_refresh_ui()
	chart_changed.emit(_chart)


func _on_slider_value_changed(new_value: float) -> void:
	if _updating_ui:
		return
	set_current_time(new_value, true)


func _on_timeline_node_selected(node_id: String, time_sec: float) -> void:
	_selected_node_id = node_id
	var node: Chart.ChartNodeData = _find_node_by_id(node_id)
	if node != null:
		_selected_part_id = node.part_id if node.part_id in PART_IDS else _selected_part_id
		_selected_direction = node.direction if node.direction in DIRECTION_IDS else _selected_direction
		_selected_effect_type = node.effect_type if node.effect_type in EFFECT_IDS else _selected_effect_type
		_selected_slot = clampi(node.target_slot, 1, 4)
	set_current_time(time_sec, true)


func _on_timeline_brush_painted(start_sec: float, end_sec: float) -> void:
	paint_segment(start_sec, end_sec, _selected_track_type)


func _on_part_selected(index: int) -> void:
	if _updating_ui or index < 0 or index >= PART_IDS.size():
		return
	_selected_part_id = PART_IDS[index]


func _on_direction_selected(index: int) -> void:
	if _updating_ui or index < 0 or index >= DIRECTION_IDS.size():
		return
	_selected_direction = DIRECTION_IDS[index]


func _on_slot_selected(index: int) -> void:
	if _updating_ui or index < 0 or index > 3:
		return
	_auto_slot_enabled = false
	_selected_slot = index + 1
	_refresh_ui()


func _on_auto_slot_toggled(pressed: bool) -> void:
	if _updating_ui:
		return
	_auto_slot_enabled = pressed
	_sync_auto_slot()
	_refresh_ui()


func _on_effect_selected(index: int) -> void:
	if _updating_ui or index < 0 or index >= EFFECT_IDS.size():
		return
	_selected_effect_type = EFFECT_IDS[index]


func _on_brush_toggled(pressed: bool) -> void:
	if _updating_ui:
		return
	_brush_mode = pressed
	_status_message = "笔刷模式已开启：在时间轴按住左键拖拽即可刷入轨道段" if _brush_mode else "笔刷模式已关闭：点击/拖拽时间轴可定位或选中元件"
	_refresh_ui()


func _on_track_type_selected(index: int) -> void:
	if _updating_ui or index < 0 or index >= TRACK_TYPE_IDS.size():
		return
	_selected_track_type = TRACK_TYPE_IDS[index]
	_refresh_ui()


func _on_brush_duration_changed(value: float) -> void:
	if _updating_ui:
		return
	_brush_duration_sec = maxf(value, MIN_SEGMENT_DURATION_SEC)


func _on_paint_current_segment_pressed() -> void:
	var start_t: float = _current_time
	var end_t: float = minf(_duration_sec, start_t + _brush_duration_sec)
	if end_t - start_t < MIN_SEGMENT_DURATION_SEC:
		start_t = maxf(0.0, _duration_sec - _brush_duration_sec)
		end_t = _duration_sec
	paint_segment(start_t, end_t, _selected_track_type)


func _on_save_pressed() -> void:
	if _chart == null:
		return
	if _chart.nodes.is_empty():
		set_status_message("无法保存空谱面，请至少添加 1 个元件。")
		return
	_chart.sort_nodes_and_segments()
	_status_message = "正在保存谱面（%d 元件 / %d 轨道段）..." % [
		_chart.nodes.size(), _chart.segments.size()
	]
	_refresh_ui()
	save_requested.emit(_chart)


func _make_bar_style(is_bottom: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.09, 0.16, 0.92)
	style.border_color = Color(0.22, 0.66, 0.88, 0.88)
	if is_bottom:
		style.border_width_top = 2
	else:
		style.border_width_bottom = 2
	return style


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_button(text: String, tint: Color, min_width: float) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(min_width, 32.0)
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_color_override("font_color", Color(0.96, 0.99, 1.0, 1.0))

	var normal := StyleBoxFlat.new()
	normal.bg_color = tint
	normal.border_color = tint.lightened(0.32)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(4)
	normal.content_margin_left = 8.0
	normal.content_margin_right = 8.0
	normal.content_margin_top = 4.0
	normal.content_margin_bottom = 4.0

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = tint.lightened(0.14)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = tint.darkened(0.15)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.14, 0.18, 0.24, 0.65)
	disabled.border_color = Color(0.24, 0.30, 0.38, 0.55)

	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	return button

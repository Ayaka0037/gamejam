class_name ChartEditorOverlay
extends Control

signal editor_closed()
signal rail_world_pick(position: Vector2)
signal rail_example_requested(use_example: bool)
signal scrub_time_changed(time_sec: float)
signal play_state_changed(is_playing: bool)
signal chart_changed(chart: Chart)
signal rose_preview_changed()
signal track_prop_offset_changed(prop_id: String, offset_x: float)
signal save_requested(chart: Chart)
signal bgm_imported(stream: AudioStream)
signal perspective_changed(config: PerspectiveMathLib.PerspectiveConfig)
signal event_preview_requested(event_data: Dictionary)

const RailAuthoring = preload("res://scripts/level1/rail_authoring_panel.gd")
var _rail_panel: Control
var _camera_input: Control
var _top_view: Control
const RailTopView = preload("res://scripts/level1/rail_top_view.gd")


func render_top_view(sections: Array[Dictionary], path: Array[Dictionary], gaps: Dictionary, position: Vector3) -> void:
	var authored: Array[Dictionary] = []
	if _chart.rail_sequence.map_authored or not _chart.rail_sequence.sections.is_empty():
		authored = sections
	else:
		authored.append({"start":0, "end":maxi(1, ceili(_duration_sec / 0.1)), "exact_end":_duration_sec,
			"from":0, "to":0, "shape":"straight"})
	_top_view.sections = authored
	_top_view.route = path
	_top_view.gaps = gaps
	_top_view.cursor = position
	_top_view.selected = _rail_panel.selected_rail_id()
	_top_view.duration = _duration_sec
	_top_view.speed_mps = _chart.rail_sequence.speed_mps
	_top_view.set_full_map(_rail_panel.full_map)
	_top_view.event_points = _rail_panel.event_map_points()
	_top_view.queue_redraw()


func is_rail_top_open() -> bool:
	return _rail_panel != null and _rail_panel.is_top_open()
const RAIL_PREVIEW_RECT := Rect2(462, 58, 854, 633)
const FULL_STAGE_RECT := Rect2(0, 0, 1323, 959)


func rail_viewport_rect() -> Rect2:
	return RAIL_PREVIEW_RECT if _rail_panel != null and _rail_panel.visible else FULL_STAGE_RECT


func rail_viewport_pose() -> Vector3:
	return _rail_panel.manual_pose if _rail_panel != null and _rail_panel.is_camera_open() else Vector3(INF, INF, INF)


func rail_viewport_pan() -> Vector2:
	return _rail_panel.manual_pan if _rail_panel != null and _rail_panel.is_camera_open() else Vector2(INF, INF)


func _sync_camera_input() -> void:
	if _camera_input == null:
		return
	_camera_input.visible = _rail_panel.is_camera_open()
	_top_view.visible = _rail_panel.is_top_open()
	if _editor_active:
		scrub_time_changed.emit(_current_time)
var rail_preview_lane := 0

func get_rail_preview_connections() -> Dictionary:
	return _rail_panel.preview_connections() if _rail_panel != null else {}


func set_rail_slot_order(order: Array[int]) -> void:
	if _rail_panel != null:
		_rail_panel.slot_order = order
		if _rail_panel.visible:
			_rail_panel.refresh()


const Chart = preload("res://scripts/data/chart_data.gd")
const Rules = preload("res://scripts/core/judgment_rules.gd")
const AudioClockLib = preload("res://scripts/core/audio_clock.gd")
const PerspectiveMathLib = preload("res://scripts/core/perspective_math.gd")

const VIEWPORT_SIZE: Vector2 = Vector2(1323.0, 959.0)
const TOP_BAR_HEIGHT: float = 54.0
const BOTTOM_BAR_HEIGHT: float = 256.0
const STEP_DELTA_SEC: float = 0.05
const MIN_SEGMENT_DURATION_SEC: float = 0.05
const MIN_SPLIT_REMAINDER_SEC: float = 0.02
const TIME_STEP_SEC: float = 0.01
const PRECISE_TIME_STEP_SEC: float = 0.001

const PART_IDS: PackedStringArray = ["cyan_arch", "track_junction"]
const PART_LABELS: PackedStringArray = [
	"青蓝拱门",
	"岔道口",
]
const DIRECTION_IDS: PackedStringArray = ["left", "right"]
const DIRECTION_LABELS: PackedStringArray = ["左 ←", "右 →"]
const EFFECT_IDS: PackedStringArray = ["rail_connect", "cliff_repair"]
const EFFECT_LABELS: PackedStringArray = ["接轨", "悬崖补道"]
const TRACK_TYPE_IDS: PackedStringArray = ["straight", "left_turn", "right_turn", "cliff", "repair"]
const TRACK_TYPE_LABELS: PackedStringArray = [
	"直轨",
	"左转向",
	"右转向",
	"悬崖",
	"补道",
]
const TRACK_TYPE_SHORT_LABELS: Dictionary = {
	"straight": "直轨",
	"left_turn": "左弯",
	"right_turn": "右弯",
	"cliff": "悬崖",
	"repair": "补道",
}
const TRACK_TYPE_COLORS: Dictionary = {
	"straight": Color(0.35, 0.48, 0.64, 0.50),
	"left_turn": Color(0.12, 0.78, 0.88, 0.60),
	"right_turn": Color(0.95, 0.74, 0.18, 0.60),
	"cliff": Color(0.92, 0.23, 0.28, 0.70),
	"repair": Color(0.18, 0.82, 0.48, 0.64),
}
const LANE_VALUES: Array[int] = [-1, 0, 1]
const LANE_LABELS: PackedStringArray = ["左轨", "中轨", "右轨"]
const VISUAL_STYLE_IDS: PackedStringArray = ["straight", "cliff_gap", "repair_bridge"]
const VISUAL_STYLE_LABELS: PackedStringArray = ["直轨单元", "断崖缺口", "补道桥"]
const UI_FONT_PATH: String = "res://assets/fonts/KeinanMaruPopJP.ttf"
const UI_FONT_FALLBACK_PATH: String = "res://assets/fonts/KeinanPop.ttf"
const SHOP_FONT_PATH: String = "res://assets/fonts/SumrSans.ttf"
const STATUS_NORMAL_COLOR: Color = Color(0.68, 0.85, 0.92, 0.92)
const STATUS_ERROR_COLOR: Color = Color(1.0, 0.34, 0.34, 1.0)
const START_MARKER_COLOR: Color = Color(1.0, 0.78, 0.20, 1.0)
const CHART_MODE_IDS: PackedStringArray = Chart.VALID_CHART_MODES
const CHART_MODE_LABELS: PackedStringArray = [
	"行车 (drive)",
	"单轨送客 (monorail_dropoff)",
	"主页回合 (home_turns)",
]
const DROPOFF_TYPE_IDS: PackedStringArray = ["dropoff", "forward", "backward", "blackout"]
const DROPOFF_TYPE_LABELS: PackedStringArray = [
	"送客/车灯 (dropoff)",
	"向前音符 (forward)",
	"向后音符 (backward)",
	"黑屏节点 (blackout)",
]
const MIRROR_DIR_IDS: PackedStringArray = Chart.VALID_MIRROR_DIRS
const MIRROR_DIR_LABELS: PackedStringArray = ["左分裂 (left)", "右分裂 (right)"]
const MIRROR_ACCEPT_IDS: PackedStringArray = Chart.VALID_MIRROR_ACCEPTS
const MIRROR_ACCEPT_LABELS: PackedStringArray = ["实体车 (entity)", "镜像车 (mirror)"]
const TRACK_PROP_IDS: PackedStringArray = [
	"weed",
	"bat",
	"cat",
	"rose",
	"mirror_split",
	"mirror_return",
	"station",
	"decor",
]
const TRACK_PROP_LABELS: PackedStringArray = [
	"杂草 (+)",
	"蝙蝠 (-)",
	"猫咪 (+)",
	"玫瑰 (-)",
	"镜子门·分裂",
	"镜子门·回归",
	"车站",
	"装饰",
]
const TRACK_PROP_SHORT_LABELS: Dictionary = {
	"weed": "杂草",
	"bat": "蝙蝠",
	"cat": "猫咪",
	"rose": "玫瑰",
	"mirror_split": "镜·分裂",
	"mirror_return": "镜·回归",
	"station": "车站",
	"decor": "装饰",
}
const TRACK_PROP_COLORS: Dictionary = {
	"weed": Color(0.36, 0.95, 0.48, 1.0),
	"bat": Color(0.98, 0.34, 0.56, 1.0),
	"cat": Color(1.0, 0.72, 0.30, 1.0),
	"rose": Color(0.96, 0.24, 0.34, 1.0),
	"mirror_split": Color(0.30, 0.90, 1.0, 1.0),
	"mirror_return": Color(0.66, 0.52, 1.0, 1.0),
	"station": Color(1.0, 0.88, 0.36, 1.0),
	"decor": Color(0.56, 0.88, 0.78, 1.0),
}


# T9: 交互式透视面积可视化拖拽框（实时控制 2D 舞台投影与元件缩放）
class PerspectiveAreaGuide extends Control:
	signal area_edited()

	const HANDLE_RADIUS: float = 18.0
	var config: PerspectiveMathLib.PerspectiveConfig = null
	var _drag_handle: String = ""
	var _drag_offset: float = 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		visible = false

	func _stage_quad() -> PackedVector2Array:
		return config.get_area_trapezoid(size)

	func _has_point(point: Vector2) -> bool:
		if config == null:
			return false
		var quad: PackedVector2Array = _stage_quad()
		if point.distance_to(quad[0].lerp(quad[1], 0.5)) <= HANDLE_RADIUS:
			return true
		for corner: Vector2 in quad:
			if point.distance_to(corner) <= HANDLE_RADIUS:
				return true
		return false

	func _gui_input(event: InputEvent) -> void:
		if not visible or config == null:
			return
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					var quad: PackedVector2Array = _stage_quad()
					if mb.position.distance_to(quad[0].lerp(quad[1], 0.5)) <= HANDLE_RADIUS:
						_drag_handle = "vanish_y"
						_drag_offset = config.get_horizon_ratio() - mb.position.y / size.y
						accept_event()
					elif _hits_width_handle(mb.position, quad, 0, 1):
						_drag_handle = "far_w"
						_drag_offset = config.get_guide_width(true, size) - 2.0 * absf(mb.position.x - size.x * 0.5)
						accept_event()
					elif _hits_width_handle(mb.position, quad, 3, 2):
						_drag_handle = "near_w"
						_drag_offset = config.get_guide_width(false, size) - 2.0 * absf(mb.position.x - size.x * 0.5)
						accept_event()
				else:
					if not _drag_handle.is_empty():
						_drag_handle = ""
						accept_event()
		elif event is InputEventMouseMotion and not _drag_handle.is_empty():
			var mm: InputEventMouseMotion = event
			if _drag_handle == "vanish_y":
				config.set_guide_horizon(mm.position.y / size.y + _drag_offset)
			else:
				var width: float = 2.0 * absf(mm.position.x - size.x * 0.5)
				config.set_guide_width(width + _drag_offset, _drag_handle == "far_w", size)
			queue_redraw()
			area_edited.emit()
			accept_event()

	func _hits_width_handle(point: Vector2, quad: PackedVector2Array, left: int, right: int) -> bool:
		return point.distance_to(quad[left]) <= HANDLE_RADIUS or point.distance_to(quad[right]) <= HANDLE_RADIUS

	func _draw() -> void:
		if not visible or config == null:
			return
		var quad: PackedVector2Array = _stage_quad()
		draw_colored_polygon(quad, Color(0.28, 0.88, 1.0, 0.08))
		var closed := PackedVector2Array([quad[0], quad[1], quad[2], quad[3], quad[0]])
		draw_polyline(closed, Color(0.36, 0.92, 1.0, 0.88), 2.2, true)
		# 绘制三轨道透视辅助线
		for lane_f: float in [-0.33, 0.0, 0.33]:
			var t0: Vector2 = quad[0].lerp(quad[1], 0.5 + lane_f)
			var b0: Vector2 = quad[3].lerp(quad[2], 0.5 + lane_f)
			draw_dashed_line(t0, b0, Color(0.45, 0.95, 0.82, 0.55), 1.5, 8.0)

		var top_mid: Vector2 = (quad[0] + quad[1]) * 0.5
		_draw_handle(top_mid, Color(1.0, 0.82, 0.26), "消失点")
		_draw_handle(quad[1], Color(0.38, 0.92, 1.0), "远端宽")
		_draw_handle(quad[2], Color(0.44, 0.98, 0.72), "近端宽", -12.0)
		_draw_handle(quad[0], Color(0.38, 0.92, 1.0), "")
		_draw_handle(quad[3], Color(0.44, 0.98, 0.72), "")

	func _draw_handle(pos: Vector2, col: Color, label: String, label_y: float = 24.0) -> void:
		draw_circle(pos, 9.0, Color(0.04, 0.10, 0.16, 0.92))
		draw_circle(pos, 6.5, col)
		var font: Font = get_theme_default_font()
		if font == null:
			font = ThemeDB.fallback_font
		if font != null and not label.is_empty():
			var label_width: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12).x
			draw_string(font, pos + Vector2(-label_width * 0.5, label_y), label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, col)


class TimelineTrackControl extends Control:
	const LABEL_GUTTER: float = 48.0
	const METRONOME_TOP: float = 35.0
	const VISUAL_TOP: float = 50.0
	const VISUAL_LANE_HEIGHT: float = 12.0
	const VISUAL_HEIGHT: float = 3.0 * VISUAL_LANE_HEIGHT
	const NODE_TOP: float = VISUAL_TOP + VISUAL_HEIGHT + 1.0
	const PROP_TOP: float = NODE_TOP + 18.0
	const PROP_LANE_HEIGHT: float = 14.0
	const TRACK_HEIGHT: float = PROP_TOP + 3.0 * PROP_LANE_HEIGHT + 2.0

	signal time_scrubbed(time_sec: float)
	signal node_selected(node_id: String, time_sec: float)
	signal prop_selected(prop_id: String, time_sec: float)
	signal brush_painted(start_sec: float, end_sec: float)
	signal visual_lane_picked(lane: int)
	signal rail_marker_selected(kind: String, index: int, time: float)
	signal home_turn_selected(turn_index: int, time_sec: float)
	signal dropoff_selected(dropoff_index: int, time_sec: float)
	signal dropoff_quick_placed(time_sec: float)
	var markers: Array[Dictionary] = []
	var selected_marker := ""

	var chart_ref: Chart = null
	var duration_sec: float = 22.0
	var current_time_sec: float = 0.0
	var zoom_factor: float = 1.0
	var view_start_sec: float = 0.0
	var selected_node_id: String = ""
	var selected_prop_id: String = ""
	var selected_home_turn_index: int = -1
	var selected_dropoff_index: int = -1
	var brush_mode: bool = false
	var brush_target: String = "segment" # "segment" | "metronome" | "visual_track"
	var brush_track_type: String = "straight"
	var brush_lane: int = 0
	var visual_style: String = "straight"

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
					if chart_ref != null and chart_ref.chart_mode == "home_turns":
						var hit_turn: int = _pick_home_turn_at(mb.position)
						if hit_turn >= 0:
							selected_home_turn_index = hit_turn
							home_turn_selected.emit(hit_turn, float(chart_ref.home_turns[hit_turn].get("time_sec", 0.0)))
							queue_redraw()
							accept_event()
							return
					if chart_ref != null and chart_ref.chart_mode == "monorail_dropoff":
						if mb.shift_pressed:
							dropoff_quick_placed.emit(clicked_time)
							queue_redraw()
							accept_event()
							return
						var hit_dropoff: int = _pick_dropoff_at(mb.position)
						if hit_dropoff >= 0:
							selected_dropoff_index = hit_dropoff
							var beat_sec := chart_ref.get_beat_sec()
							dropoff_selected.emit(hit_dropoff, float(chart_ref.dropoff_nodes[hit_dropoff].get("target_beat", 0.0)) * beat_sec)
							queue_redraw()
							accept_event()
							return
					if _select_marker(mb.position):
						accept_event()
						return
					var in_visual_row: bool = mb.position.y >= VISUAL_TOP and mb.position.y < VISUAL_TOP + VISUAL_HEIGHT
					if in_visual_row:
						visual_lane_picked.emit(floori((mb.position.y - VISUAL_TOP) / VISUAL_LANE_HEIGHT) - 1)
					var in_metro_row: bool = mb.position.y >= METRONOME_TOP and mb.position.y < VISUAL_TOP
					if brush_mode and mb.position.y < PROP_TOP and (brush_target != "metronome" or in_metro_row):
						_dragging_brush = true
						_brush_anchor_sec = clicked_time
						_brush_cursor_sec = clicked_time
						queue_redraw()
					elif in_visual_row:
						_dragging_scrub = true
						time_scrubbed.emit(clicked_time)
					else:
						var hit_prop: Chart.TrackPropData = _pick_prop_at(mb.position)
						if hit_prop != null:
							selected_prop_id = hit_prop.id
							prop_selected.emit(hit_prop.id, hit_prop.time_sec)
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
			elif (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN) and mb.pressed:
				var anchor := _x_to_time(mb.position.x)
				var next_zoom := zoom_factor * (1.25 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8)
				set_zoom(next_zoom, anchor)
				accept_event()
		elif event is InputEventMagnifyGesture:
			var anchor := _x_to_time(event.position.x)
			set_zoom(zoom_factor * event.factor, anchor)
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

	func _select_marker(position: Vector2) -> bool:
		var best: Dictionary = {}
		var distance := 10.0
		for marker: Dictionary in markers:
			var dy := absf(position.y - float(marker.y))
			var dx := absf(position.x - _time_to_x(float(marker.time)))
			if dy <= 6.5 and dx < distance:
				best = marker
				distance = dx
		if best.is_empty() and chart_ref != null and position.y >= VISUAL_TOP and position.y < VISUAL_TOP + VISUAL_HEIGHT:
			var lane := floori((position.y - VISUAL_TOP) / VISUAL_LANE_HEIGHT) - 1
			var time := _x_to_time(position.x)
			var index := -1
			for section: Dictionary in chart_ref.rail_sequence.sections:
				index += 1
				if int(section.from) == lane and time >= int(section.start) * 0.1 and time < int(section.end) * 0.1:
					rail_marker_selected.emit("section", index, time)
					return true
		if best.is_empty():
			return false
		selected_marker = str(best.key)
		rail_marker_selected.emit(str(best.kind), int(best.index), float(best.time))
		return true

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		if rect.size.x <= 4.0 or rect.size.y <= 4.0:
			return
		var font: Font = get_theme_default_font()
		if font == null:
			font = ThemeDB.fallback_font
		var font_size: int = 10

		draw_rect(rect, Color(0.03, 0.06, 0.11, 0.96), true)
		draw_rect(rect, Color(0.20, 0.50, 0.72, 0.75), false, 1.5)

		var safe_duration: float = duration_sec
		var ruler_h: float = 15.0
		var seg_top: float = ruler_h + 1.0
		var seg_h: float = 18.0
		var metro_top: float = METRONOME_TOP
		var metro_h: float = 14.0
		var node_top: float = NODE_TOP

		# Beat grid lines
		var beat_sec: float = chart_ref.get_beat_sec() if chart_ref != null else 0.5
		if beat_sec >= 0.15:
			var beat_index: int = 0
			var t_beat: float = 0.0
			while t_beat <= safe_duration + 0.0001 and beat_index < 2000:
				var bx: float = _time_to_x(t_beat)
				var is_bar: bool = (beat_index % 4) == 0
				var grid_color := Color(0.26, 0.46, 0.64, 0.28) if is_bar else Color(0.18, 0.30, 0.44, 0.15)
				draw_line(Vector2(bx, ruler_h), Vector2(bx, rect.size.y - 2.0), grid_color, 1.0)
				beat_index += 1
				t_beat = float(beat_index) * beat_sec

		# Ruler
		draw_rect(Rect2(0.0, 0.0, rect.size.x, ruler_h), Color(0.07, 0.13, 0.22, 0.95), true)
		var sec_step: float = 1.0 if safe_duration <= 30.0 else (2.0 if safe_duration <= 80.0 else 5.0)
		var t_tick: float = 0.0
		while t_tick <= safe_duration + 0.001:
			var tx: float = _time_to_x(t_tick)
			draw_line(Vector2(tx, 0.0), Vector2(tx, ruler_h), Color(0.55, 0.78, 0.95, 0.60), 1.0)
			if font != null and tx + 22.0 <= rect.size.x:
				draw_string(font, Vector2(tx + 3.0, ruler_h - 3.0), "%ds" % roundi(t_tick), HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, Color(0.75, 0.89, 0.98, 0.85))
			t_tick += sec_step

		for y_line: float in [metro_top - 1.0, VISUAL_TOP - 1.0, node_top - 1.0, PROP_TOP - 1.0]:
			draw_line(Vector2(0.0, y_line), Vector2(rect.size.x, y_line), Color(0.16, 0.30, 0.45, 0.50), 1.0)
		for lane: int in [-1, 0, 1]:
			var y: float = VISUAL_TOP + (lane + 1) * VISUAL_LANE_HEIGHT
			var active: bool = brush_target == "visual_track" and lane == brush_lane
			draw_rect(Rect2(0.0, y, size.x, VISUAL_LANE_HEIGHT - 1.0),
				Color(0.21, 0.45, 0.59, 0.42 if active else 0.16))
			var prop_y: float = PROP_TOP + (lane + 1) * PROP_LANE_HEIGHT
			draw_rect(Rect2(0.0, prop_y, size.x, PROP_LANE_HEIGHT - 1.0), Color(0.25, 0.54, 0.32, 0.24))

		if chart_ref != null:
			# Row 1: 轨道逻辑段 (segments)
			for seg: Chart.TrackSegmentData in chart_ref.segments:
				var sx: float = _time_to_x(seg.start_sec)
				var ex: float = _time_to_x(seg.end_sec)
				var seg_w: float = maxf(2.0, ex - sx)
				var fill_color: Color = TRACK_TYPE_COLORS.get(seg.track_type, Color(0.35, 0.48, 0.64, 0.5))
				var seg_rect := Rect2(sx, seg_top, seg_w, seg_h)
				draw_rect(seg_rect, fill_color, true)
				draw_rect(seg_rect, fill_color.lightened(0.28), false, 1.0)
				if font != null and seg_w >= 26.0:
					draw_string(font, Vector2(sx + 3.0, seg_top + seg_h - 4.0), str(TRACK_TYPE_SHORT_LABELS.get(seg.track_type, seg.track_type)), HORIZONTAL_ALIGNMENT_LEFT, seg_w - 4.0, font_size, Color(0.98, 0.99, 1.0, 0.95))

			for section: Dictionary in chart_ref.rail_sequence.sections:
				var x := _time_to_x(int(section.start) * 0.1)
				var length := maxf(1.0, _time_to_x(int(section.end) * 0.1) - x)
				var y := VISUAL_TOP + (int(section.from) + 1) * VISUAL_LANE_HEIGHT
				draw_rect(Rect2(x, y + 1.0, length, VISUAL_LANE_HEIGHT - 3.0), Color("#467f92"))
			for marker: Dictionary in markers:
				var point := Vector2(_time_to_x(float(marker.time)), float(marker.y))
				var color: Color = marker.color
				draw_circle(point, 6.0 if marker.key == selected_marker else 4.0, color, true, -1, true)

			# Row 3 (T5): 画面三轨道笔刷轨 (左 -1 / 中 0 / 右 +1)
			for vseg: Chart.VisualTrackSegmentData in chart_ref.visual_tracks:
				var vx0: float = _time_to_x(vseg.start_sec)
				var vx1: float = _time_to_x(vseg.end_sec)
				var vw: float = maxf(2.0, vx1 - vx0)
				var lane_row: int = clampi(vseg.lane + 1, 0, 2)
				var vy: float = VISUAL_TOP + lane_row * VISUAL_LANE_HEIGHT
				draw_rect(Rect2(vx0, vy, vw, VISUAL_LANE_HEIGHT - 1.0), _visual_color(vseg.lane, vseg.style))

			var node_cy: float = (node_top + PROP_TOP) * 0.5
			var legacy_nodes: Array[Chart.ChartNodeData] = []
			if not chart_ref.rail_sequence.route_authored:
				legacy_nodes = chart_ref.nodes
			for node: Chart.ChartNodeData in legacy_nodes:
				var nx: float = _time_to_x(node.time_sec)
				var is_sel: bool = node.id == selected_node_id
				var ncol := Color(0.18, 0.92, 1.0, 1.0) if node.direction == "left" else Color(1.0, 0.72, 0.16, 1.0)
				draw_line(Vector2(nx, node_top), Vector2(nx, PROP_TOP - 1.0), Color(ncol, 0.62 if is_sel else 0.35), 2.0 if is_sel else 1.2)
				if is_sel:
					draw_circle(Vector2(nx, node_cy), 7.5, Color.WHITE)
				draw_circle(Vector2(nx, node_cy), 5.0 if is_sel else 4.0, ncol)

			for prop: Chart.TrackPropData in chart_ref.track_props:
				var px_prop: float = _time_to_x(prop.time_sec)
				var is_psel: bool = prop.id == selected_prop_id
				var pcol: Color = TRACK_PROP_COLORS.get(prop.prop_type, Color(0.98, 0.34, 0.56, 1.0))
				var py: float = PROP_TOP + (prop.lane + 1.5) * PROP_LANE_HEIGHT
				var r: float = 4.8 if is_psel else 3.8
				var diamond := PackedVector2Array([
					Vector2(px_prop, py - r),
					Vector2(px_prop + r, py),
					Vector2(px_prop, py + r),
					Vector2(px_prop - r, py),
				])
				if is_psel:
					draw_circle(Vector2(px_prop, py), r + 1.0, Color.WHITE)
				draw_colored_polygon(diamond, pcol)

			# 单轨送客模式：黑屏段落分区、方向音符（向前/向后）、轨道侧面送客/车灯节点（站台灯标号 1,2,3...）
			if chart_ref.chart_mode == "monorail_dropoff":
				var beat_s: float = chart_ref.get_beat_sec()
				# 1) 绘制由黑屏节点切分的段落背景
				var seg_starts: Array[float] = [0.0]
				for dn_b: Dictionary in chart_ref.dropoff_nodes:
					if str(dn_b.get("node_type", "dropoff")) == "blackout":
						seg_starts.append(float(dn_b.get("target_beat", 0.0)) * beat_s)
				seg_starts.append(safe_duration)
				for si: int in range(seg_starts.size() - 1):
					var sx0: float = _time_to_x(seg_starts[si])
					var sx1: float = _time_to_x(seg_starts[si + 1])
					if sx1 > sx0 + 2.0:
						var band_c := Color(0.14, 0.28, 0.38, 0.14) if si % 2 == 0 else Color(0.24, 0.20, 0.42, 0.16)
						draw_rect(Rect2(sx0, NODE_TOP, sx1 - sx0, rect.size.y - NODE_TOP - 2.0), band_c, true)
						if font != null and sx1 - sx0 >= 36.0:
							draw_string(font, Vector2(sx0 + 4.0, rect.size.y - 4.0), "第%d段" % (si + 1), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color(0.75, 0.88, 0.96, 0.72))

				var auto_pnum := 1
				var last_seg_idx := -1
				for idx: int in range(chart_ref.dropoff_nodes.size()):
					var dn: Dictionary = chart_ref.dropoff_nodes[idx]
					var ntype: String = str(dn.get("node_type", "dropoff"))
					var cue_t: float = float(dn.get("cue_beat", 0.0)) * beat_s
					var tgt_t: float = float(dn.get("target_beat", 0.0)) * beat_s
					var cue_x: float = _time_to_x(cue_t)
					var tgt_x: float = _time_to_x(tgt_t)
					var is_dsel: bool = idx == selected_dropoff_index
					var cur_seg_idx := 0
					for si2: int in range(1, seg_starts.size() - 1):
						if tgt_t >= seg_starts[si2] - 0.001:
							cur_seg_idx = si2
					if cur_seg_idx != last_seg_idx:
						last_seg_idx = cur_seg_idx
						auto_pnum = 1

					if ntype == "blackout":
						var dur_s: float = maxf(0.1, float(dn.get("duration_sec", 1.0)))
						var end_x: float = _time_to_x(tgt_t + dur_s)
						var bw: float = maxf(8.0, end_x - tgt_x)
						draw_rect(Rect2(tgt_x, NODE_TOP, bw, rect.size.y - NODE_TOP - 2.0), Color(0.08, 0.05, 0.14, 0.86), true)
						draw_rect(Rect2(tgt_x, NODE_TOP, bw, rect.size.y - NODE_TOP - 2.0), Color.WHITE if is_dsel else Color(0.76, 0.48, 1.0, 0.95), false, 2.0 if is_dsel else 1.4)
						if font != null:
							var ord_txt: String = str(dn.get("segment_light_order", "")).strip_edges()
							var blbl := "黑屏%.1fs%s" % [dur_s, (" [%s]" % ord_txt) if not ord_txt.is_empty() else ""]
							draw_string(font, Vector2(tgt_x + 4.0, NODE_TOP + 13.0), blbl, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color(0.90, 0.76, 1.0, 0.98))
					elif ntype in ["forward", "backward"]:
						var is_fwd := ntype == "forward"
						var ncol := Color(0.24, 0.94, 0.86, 0.95) if is_fwd else Color(1.0, 0.56, 0.24, 0.95)
						draw_rect(Rect2(minf(cue_x, tgt_x), node_top + 3.0, maxf(4.0, absf(tgt_x - cue_x)), 10.0), Color(ncol, 0.22), true)
						draw_line(Vector2(tgt_x, node_top), Vector2(tgt_x, PROP_TOP - 1.0), Color.WHITE if is_dsel else ncol, 2.2 if is_dsel else 1.5)
						var tri := PackedVector2Array([
							Vector2(tgt_x + (6.0 if is_fwd else -6.0), node_cy),
							Vector2(tgt_x - (4.0 if is_fwd else -4.0), node_cy - 5.0),
							Vector2(tgt_x - (4.0 if is_fwd else -4.0), node_cy + 5.0),
						])
						draw_colored_polygon(tri, Color.WHITE if is_dsel else ncol)
						if font != null:
							draw_string(font, Vector2(tgt_x + 7.0, node_top + 13.0), ">>向前" if is_fwd else "<<向后", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, ncol)
					else:
						var pnum: int = int(dn.get("platform_number", 0))
						if pnum <= 0:
							pnum = auto_pnum
						auto_pnum += 1
						var is_left_side: bool = str(dn.get("direction", "left")) == "left"
						var side_y: float = PROP_TOP + (8.0 if is_left_side else 28.0)
						var dcol := Color(0.32, 0.88, 1.0, 0.95) if is_left_side else Color(1.0, 0.84, 0.28, 0.95)
						draw_rect(Rect2(minf(cue_x, tgt_x), side_y - 5.0, maxf(4.0, absf(tgt_x - cue_x)), 10.0), Color(dcol, 0.24), true)
						draw_circle(Vector2(tgt_x, side_y), 7.5 if is_dsel else 6.0, Color.WHITE if is_dsel else dcol)
						if font != null:
							var cid := str(dn.get("car_light_id", "")).strip_edges()
							var tag := "#%d %s" % [pnum, cid if not cid.is_empty() else str(dn.get("station", "")).left(4)]
							draw_string(font, Vector2(tgt_x + 9.0, side_y + 4.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color(1.0, 0.96, 0.84, 0.95))

			# 主页回合模式：可视化绘制换手点与“主角/玩家”归属区间
			if chart_ref.chart_mode == "home_turns":
				var prev_t: float = 0.0
				for idx: int in range(chart_ref.home_turns.size()):
					var turn: Dictionary = chart_ref.home_turns[idx]
					var t_sec: float = clampf(float(turn.get("time_sec", 0.0)), 0.0, safe_duration)
					var actor: String = str(turn.get("actor", "protagonist"))
					var locked: bool = bool(turn.get("locked_end", false))
					var is_tsel: bool = idx == selected_home_turn_index
					var sx: float = _time_to_x(prev_t)
					var ex: float = _time_to_x(t_sec)
					var span_w: float = maxf(2.0, ex - sx)
					var band_col := Color(0.20, 0.76, 0.96, 0.34) if actor == "protagonist" else Color(0.98, 0.72, 0.24, 0.34)
					var line_col := Color(0.32, 0.92, 1.0, 1.0) if actor == "protagonist" else Color(1.0, 0.80, 0.28, 1.0)
					draw_rect(Rect2(sx, ruler_h + 1.0, span_w, rect.size.y - ruler_h - 3.0), band_col, true)
					draw_line(Vector2(ex, ruler_h + 1.0), Vector2(ex, rect.size.y - 2.0), Color.WHITE if is_tsel else line_col, 2.4 if is_tsel else 1.8)
					draw_circle(Vector2(ex, node_cy), 6.5 if is_tsel else 4.8, Color.WHITE if is_tsel else line_col)
					if font != null:
						var actor_txt := "主角" if actor == "protagonist" else "玩家"
						if span_w >= 28.0:
							draw_string(font, Vector2(sx + 5.0, seg_top + 13.0), actor_txt, HORIZONTAL_ALIGNMENT_LEFT, span_w - 6.0, 11, Color(0.98, 0.99, 1.0, 0.95))
						var tag_txt := "%s%s" % [actor_txt, "[锁尾]" if locked else ""]
						draw_string(font, Vector2(clampf(ex - 24.0, LABEL_GUTTER + 4.0, rect.size.x - 48.0), node_top + 13.0), tag_txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, line_col)
					prev_t = t_sec

		if chart_ref != null and is_finite(chart_ref.start_time_sec):
			var start_t: float = clampf(chart_ref.start_time_sec, 0.0, safe_duration)
			var start_x: float = _time_to_x(start_t)
			if start_x >= LABEL_GUTTER and start_x <= rect.size.x:
				draw_rect(Rect2(start_x - 3.0, ruler_h, 6.0, rect.size.y - ruler_h - 2.0),
					Color(START_MARKER_COLOR, 0.14), true)
				draw_line(Vector2(start_x, 0.0), Vector2(start_x, rect.size.y),
					START_MARKER_COLOR, 2.6)
				if font != null:
					var start_label: String = "开始 %.3fs" % start_t
					var label_w: float = font.get_string_size(
						start_label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x + 10.0
					var label_x: float = clampf(start_x - label_w * 0.5,
						LABEL_GUTTER + 2.0, maxf(LABEL_GUTTER + 2.0, rect.size.x - label_w - 2.0))
					draw_rect(Rect2(label_x, 1.0, label_w, ruler_h - 2.0),
						Color(0.08, 0.06, 0.03, 0.96), true)
					draw_rect(Rect2(label_x, 1.0, label_w, ruler_h - 2.0),
						START_MARKER_COLOR, false, 1.0)
					draw_string(font, Vector2(label_x + 5.0, ruler_h - 4.0),
						start_label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size,
						Color(1.0, 0.94, 0.72, 1.0))

		# Live drag brush preview
		if _dragging_brush:
			var bx0: float = _time_to_x(minf(_brush_anchor_sec, _brush_cursor_sec))
			var bx1: float = _time_to_x(maxf(_brush_anchor_sec, _brush_cursor_sec))
			var b_top: float = seg_top
			var b_h: float = seg_h
			var b_col: Color = TRACK_TYPE_COLORS.get(brush_track_type, Color(0.2, 0.8, 0.9, 0.65))
			if brush_target == "metronome":
				b_top = metro_top
				b_h = metro_h
				b_col = Color(0.62, 0.38, 1.0, 0.75)
			elif brush_target == "visual_track":
				b_top = VISUAL_TOP + (brush_lane + 1) * VISUAL_LANE_HEIGHT
				b_h = VISUAL_LANE_HEIGHT
				b_col = _visual_color(brush_lane, visual_style)
			draw_rect(Rect2(bx0, b_top, maxf(2.0, bx1 - bx0), b_h), b_col, true)
			draw_rect(Rect2(bx0, b_top, maxf(2.0, bx1 - bx0), b_h), Color.WHITE, false, 1.5)

		# Left lane micro labels
		if font != null:
			draw_rect(Rect2(0.0, ruler_h, LABEL_GUTTER, size.y - ruler_h), Color(0.07, 0.13, 0.22), true)
			var lane_font_size: int = 9
			var baseline_offset: float = (font.get_ascent(lane_font_size) - font.get_descent(lane_font_size)) * 0.5
			draw_string(font, Vector2(3.0, seg_top + 12.0), "逻辑", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color(0.8, 0.9, 1.0, 0.55))
			draw_string(font, Vector2(3.0, metro_top + 11.0), "镜头/选轨", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color(0.85, 0.72, 1.0, 0.65))
			for row: int in range(3):
				draw_string(font, Vector2(3.0, roundf(VISUAL_TOP + (row + 0.5) * VISUAL_LANE_HEIGHT + baseline_offset)),
					["左", "中", "右"][row], HORIZONTAL_ALIGNMENT_LEFT, -1.0, lane_font_size, Color.WHITE)
			draw_string(font, Vector2(3.0, node_top + 12.0), "转向", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color(0.75, 0.95, 0.78, 0.75))
			for row: int in range(3):
				draw_string(font, Vector2(3.0, roundf(PROP_TOP + (row + 0.5) * PROP_LANE_HEIGHT + baseline_offset)),
					["部件·左", "部件·中", "部件·右"][row], HORIZONTAL_ALIGNMENT_LEFT, -1.0, lane_font_size, Color(0.75, 0.95, 0.78, 0.85))

		# Playhead
		var px: float = _time_to_x(current_time_sec)
		draw_line(Vector2(px, 0.0), Vector2(px, rect.size.y), Color(1.0, 0.22, 0.28, 0.98), 2.2)
		draw_colored_polygon(PackedVector2Array([
			Vector2(px - 6.0, 0.0), Vector2(px + 6.0, 0.0), Vector2(px, 8.0),
		]), Color(1.0, 0.26, 0.32, 1.0))

	func _visual_color(lane: int, style: String) -> Color:
		match style:
			"cliff_gap": return Color(0.95, 0.28, 0.30, 0.85)
			"repair_bridge": return Color(0.40, 1.0, 0.59, 0.85)
		return [Color(0.24, 0.85, 0.95, 0.72), Color(0.55, 0.78, 0.92, 0.65),
			Color(1.0, 0.76, 0.28, 0.72)][lane + 1]

	func set_zoom(factor: float, anchor_time: float = -1.0) -> void:
		var clamped := clampf(factor, 1.0, 8.0)
		var old_span := maxf(duration_sec / zoom_factor, 0.25)
		var new_span := maxf(duration_sec / clamped, 0.25)
		var focus := current_time_sec if anchor_time < 0.0 else clampf(anchor_time, 0.0, duration_sec)
		var ratio := clampf((focus - view_start_sec) / old_span, 0.0, 1.0) if zoom_factor > 1.001 else clampf(focus / maxf(duration_sec, 0.001), 0.0, 1.0)
		zoom_factor = clamped
		view_start_sec = clampf(focus - ratio * new_span, 0.0, maxf(0.0, duration_sec - new_span))
		queue_redraw()

	func ensure_time_visible(time_sec: float) -> void:
		if zoom_factor <= 1.001:
			view_start_sec = 0.0
			return
		var span := maxf(duration_sec / zoom_factor, 0.25)
		if time_sec < view_start_sec or time_sec > view_start_sec + span:
			view_start_sec = clampf(time_sec - span * 0.5, 0.0, maxf(0.0, duration_sec - span))

	func _time_to_x(time_sec: float) -> float:
		var usable_w: float = maxf(size.x - LABEL_GUTTER - 16.0, 1.0)
		var span: float = maxf(duration_sec / zoom_factor, 0.25)
		var start: float = clampf(view_start_sec, 0.0, maxf(0.0, duration_sec - span))
		var ratio: float = (time_sec - start) / span
		return LABEL_GUTTER + 8.0 + ratio * usable_w

	func _x_to_time(x_pos: float) -> float:
		var usable_w: float = maxf(size.x - LABEL_GUTTER - 16.0, 1.0)
		var span: float = maxf(duration_sec / zoom_factor, 0.25)
		var start: float = clampf(view_start_sec, 0.0, maxf(0.0, duration_sec - span))
		var ratio: float = clampf((x_pos - LABEL_GUTTER - 8.0) / usable_w, 0.0, 1.0)
		var raw_time: float = start + ratio * span
		return clampf(snappedf(raw_time, TIME_STEP_SEC), 0.0, duration_sec) if ratio < 1.0 and duration_sec >= 1.0 else clampf(raw_time, 0.0, duration_sec)

	func _pick_node_at(pos: Vector2) -> Chart.ChartNodeData:
		if chart_ref == null or pos.y < NODE_TOP or pos.y >= PROP_TOP:
			return null
		var best: Chart.ChartNodeData = null
		var best_dist: float = 10.0
		for node: Chart.ChartNodeData in chart_ref.nodes:
			var dist: float = absf(_time_to_x(node.time_sec) - pos.x)
			if dist <= best_dist:
				best_dist = dist
				best = node
		return best

	func _pick_prop_at(pos: Vector2) -> Chart.TrackPropData:
		if chart_ref == null or pos.y < PROP_TOP or pos.y >= PROP_TOP + 3.0 * PROP_LANE_HEIGHT:
			return null
		var lane: int = floori((pos.y - PROP_TOP) / PROP_LANE_HEIGHT) - 1
		var best: Chart.TrackPropData = null
		var best_dist: float = 10.0
		for prop: Chart.TrackPropData in chart_ref.track_props:
			if prop.lane != lane:
				continue
			var dist: float = absf(_time_to_x(prop.time_sec) - pos.x)
			if dist <= best_dist:
				best_dist = dist
				best = prop
		return best

	func _pick_home_turn_at(pos: Vector2) -> int:
		if chart_ref == null or chart_ref.home_turns.is_empty():
			return -1
		var best_idx: int = -1
		var best_dist: float = 11.0
		for i: int in range(chart_ref.home_turns.size()):
			var t_sec: float = float(chart_ref.home_turns[i].get("time_sec", 0.0))
			var dist: float = absf(_time_to_x(t_sec) - pos.x)
			if dist <= best_dist:
				best_dist = dist
				best_idx = i
		return best_idx

	func _pick_dropoff_at(pos: Vector2) -> int:
		if chart_ref == null or chart_ref.dropoff_nodes.is_empty() or pos.y < NODE_TOP:
			return -1
		var beat_s: float = chart_ref.get_beat_sec()
		var best_idx: int = -1
		var best_dist: float = 14.0
		for i: int in range(chart_ref.dropoff_nodes.size()):
			var dn: Dictionary = chart_ref.dropoff_nodes[i]
			var t_sec: float = float(dn.get("target_beat", 0.0)) * beat_s
			var tx: float = _time_to_x(t_sec)
			if str(dn.get("node_type", "dropoff")) == "blackout":
				var ex: float = _time_to_x(t_sec + maxf(0.1, float(dn.get("duration_sec", 1.0))))
				if pos.x >= tx - 4.0 and pos.x <= maxf(tx + 8.0, ex) + 4.0:
					return i
			var dist: float = absf(tx - pos.x)
			if dist <= best_dist:
				best_dist = dist
				best_idx = i
		return best_idx


var _chart: Chart = null
var _perspective_config: PerspectiveMathLib.PerspectiveConfig = PerspectiveMathLib.PerspectiveConfig.new()
var _duration_sec: float = 22.0
var _current_time: float = 0.0
var _editor_active: bool = false
var _is_playing: bool = false
var _selected_node_id: String = ""
var _selected_prop_id: String = ""
var _active_tab_index: int = 0
var _brush_mode: bool = false
var _brush_target: String = "segment"
var _brush_duration_sec: float = 2.0
var _selected_part_id: String = "cyan_arch"
var _selected_direction: String = "left"
var _selected_slot: int = 1
var _auto_slot_enabled: bool = true
var _selected_effect_type: String = "rail_connect"
var _selected_track_type: String = "cliff"
var _selected_visual_lane: int = 0
var _selected_visual_style: String = "straight"
var _metro_lead_sec: float = 1.0
var _selected_prop_type: String = "weed"
var _selected_prop_lane: int = 0
var _selected_prop_hit_score: int = 50
var _selected_prop_miss_score: int = 0
var _selected_prop_shatterable: bool = true
var _selected_prop_mirror_dir: String = "left"
var _selected_prop_mirror_accept: String = "entity"
var _selected_prop_pair_id: String = ""
var _selected_prop_station_light: bool = false
var _selected_dropoff_index: int = -1
var _selected_home_turn_index: int = -1
var _active_slot: int = 0
var _status_is_error: bool = false
var _perspective_tool_open: bool = false
var _status_message: String = ""

var _ui_built: bool = false
var _updating_ui: bool = false

var _time_label: Label
var _bpm_spin: SpinBox
var _play_button: Button
var _status_label: Label
var _chart_mode_option: OptionButton
var _slot_badge_label: Label
var _rail_btn: Button
var _routes_btn: Button
var _mode_btn: Button
var _events_btn: Button
var _camera_btn: Button
var _bind_save_btn: Button
var _bottom_panel: PanelContainer
var _advanced_legacy_btn: Button
var _timeline_track: TimelineTrackControl
var _timeline_slider: HSlider
var _start_time_spin: SpinBox
var _bgm_dialog: FileDialog

var _tab_buttons: Array[Button] = []
var _tab_panels: Array[Control] = []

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
var _metro_brush_toggle: CheckButton
var _metro_segments_option: OptionButton
var _metro_start_spin: SpinBox
var _metro_end_spin: SpinBox
var _metro_apply_button: Button
var _metro_delete_button: Button
var _segment_info_label: Label

var _visual_brush_toggle: CheckButton
var _visual_lane_option: OptionButton
var _visual_style_option: OptionButton
var _visual_duration_spin: SpinBox
var _visual_info_label: Label

var _prop_picker: OptionButton
var _prop_time_spin: SpinBox
var _apply_prop_button: Button
var _prop_type_option: OptionButton
var _prop_lane_option: OptionButton
var _prop_hit_spin: SpinBox
var _prop_offset_spin: SpinBox
var show_preview_roses := true
var _prop_miss_spin: SpinBox
var _prop_shatterable_check: CheckBox
var _prop_mirror_dir_label: Label
var _prop_mirror_dir_option: OptionButton
var _prop_mirror_accept_label: Label
var _prop_mirror_accept_option: OptionButton
var _prop_pair_id_label: Label
var _prop_pair_id_edit: LineEdit
var _prop_station_light_check: CheckBox
var _prop_quick_station_btn: Button
var _delete_prop_button: Button
var _selected_prop_label: Label

# 单轨送客节点编辑控件 (Tab 5)
var _dropoff_picker: OptionButton
var _dropoff_type_option: OptionButton
var _dropoff_passenger_edit: LineEdit
var _dropoff_station_edit: LineEdit
var _dropoff_cue_spin: SpinBox
var _dropoff_target_spin: SpinBox
var _dropoff_dir_option: OptionButton
var _dropoff_platform_spin: SpinBox
var _dropoff_car_light_edit: LineEdit
var _dropoff_duration_spin: SpinBox
var _dropoff_order_edit: LineEdit
var _dropoff_expr_edit: LineEdit
var _dropoff_dialogue_edit: LineEdit
var _dropoff_light_check: CheckBox
var _dropoff_apply_btn: Button
var _dropoff_delete_btn: Button
var _dropoff_detail_row: HBoxContainer
var _dropoff_blackout_row: HBoxContainer

# 主页回合编辑控件 (Tab 6)
var _home_turn_picker: OptionButton
var _home_turn_snap_check: CheckBox
var _delete_home_turn_btn: Button
var _home_turn_info_label: Label

# T9: 自主透视面积控制工具
var _perspective_guide: PerspectiveAreaGuide
var _perspective_panel: PanelContainer
var _perspective_toggle_btn: Button
var _persp_sliders: Dictionary = {}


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
	_duration_sec = total_duration_sec if is_finite(total_duration_sec) and total_duration_sec > 0.0 else 22.0
	_current_time = clampf(_current_time, 0.0, _duration_sec)
	if _chart != null:
		_chart.sort_nodes_and_segments()
		if _selected_node_id.is_empty() or _find_node_by_id(_selected_node_id) == null:
			_selected_node_id = _chart.nodes[0].id if not _chart.nodes.is_empty() else ""
		if _find_prop_by_id(_selected_prop_id) == null:
			_selected_prop_id = ""
		_selected_dropoff_index = 0 if not _chart.dropoff_nodes.is_empty() else -1
		_selected_home_turn_index = 0 if not _chart.home_turns.is_empty() else -1
		_sync_auto_slot()
	else:
		_selected_node_id = ""
		_selected_prop_id = ""
		_selected_dropoff_index = -1
		_selected_home_turn_index = -1
	_refresh_metronome_editor()
	_refresh_prop_editor()
	_refresh_dropoff_editor()
	_refresh_home_turn_editor()
	_apply_chart_mode_visibility()
	_refresh_ui()
	if _rail_panel != null:
		_rail_panel.set_active_slot(_active_slot)
		_rail_panel.bind(_chart, _duration_sec)


func bind_perspective_config(cfg: PerspectiveMathLib.PerspectiveConfig) -> void:
	if cfg != null:
		_perspective_config = cfg
	if _perspective_guide != null:
		_perspective_guide.config = _perspective_config
		_perspective_guide.queue_redraw()
	_refresh_perspective_sliders()


func set_current_time(time_sec: float, emit_signal: bool = false) -> void:
	var clamped: float = clampf(time_sec if is_finite(time_sec) else 0.0, 0.0, _duration_sec)
	_current_time = clamped
	if _rail_panel != null:
		_rail_panel.update_playhead(clamped)
	_sync_auto_slot()
	_refresh_ui()
	if emit_signal:
		scrub_time_changed.emit(_current_time)


func get_current_time() -> float:
	return _current_time


func get_duration_sec() -> float:
	return _duration_sec


func set_editor_active(active: bool) -> void:
	_editor_active = active
	if not active:
		_is_playing = false
		set_perspective_tool_open(false)
	visible = active
	_on_visibility_changed()
	_refresh_ui()


func is_editor_active() -> bool:
	return _editor_active


func set_playing_state(playing: bool) -> void:
	_is_playing = playing
	_refresh_ui()


func set_active_slot(slot: int) -> void:
	_active_slot = maxi(0, slot)
	if _slot_badge_label != null:
		_slot_badge_label.text = "第 %d 槽" % _active_slot if _active_slot > 0 else "未绑槽"
		_slot_badge_label.tooltip_text = "当前谱面槽位：第 %d 槽" % _active_slot if _active_slot > 0 else "当前谱面槽位：未绑定"
	if _rail_panel != null:
		_rail_panel.set_active_slot(_active_slot)


func get_active_slot() -> int:
	return _active_slot


func set_status_message(message: String, is_error: bool = false) -> void:
	_status_message = message
	_status_is_error = is_error
	if _ui_built and _status_label != null:
		_status_label.text = _status_message
		_status_label.tooltip_text = _status_message
		_status_label.add_theme_color_override("font_color", STATUS_ERROR_COLOR if _status_is_error else STATUS_NORMAL_COLOR)


func set_perspective_tool_open(opened: bool) -> void:
	_perspective_tool_open = opened
	if _perspective_guide != null:
		_perspective_guide.visible = opened and _editor_active
		_perspective_guide.queue_redraw()
	if _perspective_panel != null:
		_perspective_panel.visible = opened and _editor_active
	if _perspective_toggle_btn != null:
		_perspective_toggle_btn.text = "关闭透视工具" if opened else "透视"
	_refresh_perspective_sliders()


func is_perspective_tool_open() -> bool:
	return _perspective_tool_open


func get_selected_node() -> Chart.ChartNodeData:
	return _find_node_by_id(_selected_node_id)


# T9: 选择/导入 BGM 并自动生成与 BGM 等长的空白谱面
func import_bgm_and_generate_chart(bgm_path: String, speed_mps: float = -1.0) -> float:
	if _chart == null or bgm_path.strip_edges().is_empty():
		return -1.0
	var path: String = ProjectSettings.localize_path(bgm_path.replace("\\", "/")).simplify_path()
	var stream: AudioStream = AudioClockLib.load_audio_from_any_path(path)
	if stream == null:
		set_status_message("无法读取音频时长：%s" % path.get_file())
		return -1.0

	var duration: float = stream.get_length()
	_chart.bgm_path = path
	_chart.start_time_sec = 0.0
	_chart.duration_sec = duration
	_chart.nodes.clear()
	_chart.segments.clear()
	_chart.visual_tracks.clear()
	_chart.metronome_segments.clear()
	_chart.track_props.clear()
	var requested_speed: float = speed_mps if speed_mps > 0.0 else _chart.rail_sequence.speed_mps
	_chart.rail_sequence = preload("res://scripts/data/rail_sequence.gd").new()
	_chart.rail_sequence.speed_mps = clampf(requested_speed, _chart.rail_sequence.MIN_SPEED, _chart.rail_sequence.MAX_SPEED)
	_chart.rail_sequence.make_single_track(duration)
	_chart.visual_tracks_authored = false
	_chart.metronome_segments_authored = false
	_selected_node_id = ""
	_selected_prop_id = ""
	_brush_mode = false
	if _timeline_track != null:
		_timeline_track.cancel_drag()
	_duration_sec = duration
	_is_playing = false
	_refresh_metronome_editor()
	_refresh_prop_editor()
	set_current_time(0.0)
	if _rail_panel != null:
		_rail_panel.bind(_chart, _duration_sec)
	set_status_message("已生成 %.2f 秒 · %.1f 米" % [duration, duration * _chart.rail_sequence.speed_mps])
	bgm_imported.emit(stream)
	chart_changed.emit(_chart)
	return duration


func add_node_at_current_time(
	direction: String = "",
	target_slot: int = -1,
	part_id: String = "",
	effect_type: String = ""
) -> Chart.ChartNodeData:
	if _chart != null and _chart.rail_sequence.route_authored:
		set_status_message("转向音符来自选定路线的弯道入口，请在轨道或路线页修改。")
		return null
	if _chart == null:
		return null

	var resolved_direction: String = direction if direction in DIRECTION_IDS else _selected_direction
	var resolved_part: String = part_id if not part_id.strip_edges().is_empty() else _selected_part_id
	if Chart.is_startup_gate_part(resolved_part):
		set_status_message("黄色栏子仅用于开场发车闸门")
		return null
	var resolved_effect: String = effect_type if not effect_type.strip_edges().is_empty() else _selected_effect_type
	var node_time: float = _resolve_unique_node_time(_current_time)
	if not is_finite(node_time):
		set_status_message("当前时间轴没有可用的元件时间")
		return null
	if _before_first_input(node_time):
		_reject_before_first_input("转向音符")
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
		node.id, node.time_sec, "左" if node.direction == "left" else "右", node.target_slot,
	]
	_refresh_ui()
	chart_changed.emit(_chart)
	return node


func paint_segment(start_sec: float, end_sec: float, track_type: String) -> Chart.TrackSegmentData:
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
			continue
		elif seg.start_sec < s and seg.end_sec > e:
			var right_piece: Chart.TrackSegmentData = Chart.TrackSegmentData.new()
			right_piece.id = _next_id("seg_", used_ids)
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
	painted.id = _next_id("seg_", used_ids)
	painted.start_sec = s
	painted.end_sec = e
	painted.track_type = track_type
	painted.metronome_enabled = false
	next_segments.append(painted)

	_chart.segments = next_segments
	_chart.sort_nodes_and_segments()
	_selected_track_type = track_type
	_status_message = "已刷入逻辑段 %s [%.2f~%.2fs]" % [
		str(TRACK_TYPE_SHORT_LABELS.get(track_type, track_type)), painted.start_sec, painted.end_sec
	]
	_refresh_ui()
	chart_changed.emit(_chart)
	return painted


# T7: 独立节拍器区间轨——可与悬崖区间完全重叠共存，互不覆盖！
func paint_metronome_segment(
	start_sec: float,
	end_sec: float,
	linked_segment_id: String = ""
) -> Chart.MetronomeSegmentData:
	if _chart == null:
		return null
	if not _valid_metronome_bounds(start_sec, end_sec):
		return null

	var used_ids: Dictionary[String, bool] = {}
	for existing: Chart.MetronomeSegmentData in _chart.metronome_segments:
		used_ids[existing.id] = true

	var mseg := Chart.MetronomeSegmentData.new()
	mseg.id = _next_id("mseg_", used_ids)
	mseg.start_sec = start_sec
	mseg.end_sec = end_sec
	mseg.linked_segment_id = linked_segment_id
	_chart.metronome_segments_authored = true
	_chart.metronome_segments.append(mseg)
	_chart.sort_nodes_and_segments()
	_status_message = "已添加节拍器区间 %s" % mseg.id
	_refresh_metronome_editor(mseg)
	_refresh_ui()
	chart_changed.emit(_chart)
	return mseg


func _valid_metronome_bounds(start_sec: float, end_sec: float) -> bool:
	var duration: float = end_sec - start_sec
	if not is_finite(duration) or start_sec < 0.0 or end_sec > _duration_sec \
			or (duration < MIN_SEGMENT_DURATION_SEC and not is_equal_approx(duration, MIN_SEGMENT_DURATION_SEC)):
		set_status_message("节拍器区间须位于时间轴内，且至少持续 %.2f 秒" % MIN_SEGMENT_DURATION_SEC)
		return false
	return true


func update_metronome_segment(seg: Chart.MetronomeSegmentData, start_sec: float, end_sec: float) -> bool:
	if _chart == null or seg == null or not _chart.metronome_segments.has(seg):
		return false
	if not _valid_metronome_bounds(start_sec, end_sec):
		return false
	if not is_equal_approx(seg.end_sec, end_sec):
		seg.linked_segment_id = ""
	seg.start_sec = start_sec
	seg.end_sec = end_sec
	_chart.metronome_segments_authored = true
	_chart.sort_nodes_and_segments()
	_status_message = "已更新节拍器区间 %s" % seg.id
	_refresh_metronome_editor(seg)
	_refresh_ui()
	chart_changed.emit(_chart)
	return true


# T7: 一键创建与目标悬崖段结束时间对齐、但提前开启的节拍器区间
func add_metronome_aligned_to_cliff(lead_sec: float = -1.0) -> Chart.MetronomeSegmentData:
	if _chart == null:
		return null
	var lead: float = lead_sec if lead_sec > 0.0 else _metro_lead_sec
	var target: Chart.TrackSegmentData = null
	for seg: Chart.TrackSegmentData in _chart.segments:
		if seg.track_type == "cliff" and seg.end_sec >= _current_time:
			target = seg
			break
	if target == null:
		set_status_message("当前及后方没有可对齐的悬崖")
		return null
	if target.start_sec <= 0.0:
		set_status_message("该悬崖从 0 秒开始，没有可用的提前区间")
		return null
	var start_t: float = maxf(0.0, target.start_sec - lead)
	return paint_metronome_segment(start_t, target.end_sec, target.id)


# T5: 画面三轨道笔刷——按左(-1)/中(0)/右(+1)三轨道刷入远去生成的轨道段
func paint_visual_track_segment(
	start_sec: float,
	end_sec: float,
	lane: int,
	style: String = "straight"
) -> Chart.VisualTrackSegmentData:
	if _chart == null or not is_finite(start_sec) or not is_finite(end_sec):
		return null
	var clamped_lane: int = clampi(lane, -1, 1)
	var s: float = clampf(snappedf(minf(start_sec, end_sec), 0.01), 0.0, _duration_sec)
	var e: float = clampf(snappedf(maxf(start_sec, end_sec), 0.01), 0.0, _duration_sec)
	if e - s < MIN_SEGMENT_DURATION_SEC and not is_equal_approx(e - s, MIN_SEGMENT_DURATION_SEC):
		return null

	var used_ids: Dictionary[String, bool] = {}
	for existing: Chart.VisualTrackSegmentData in _chart.visual_tracks:
		used_ids[existing.id] = true

	# 仅裁剪同一条轨道(lane)上重叠的部分，允许左/中/右三轨道并存！
	var kept: Array[Chart.VisualTrackSegmentData] = []
	for seg: Chart.VisualTrackSegmentData in _chart.visual_tracks:
		if seg.lane != clamped_lane or seg.end_sec <= s or seg.start_sec >= e:
			kept.append(seg)
			continue
		if seg.end_sec > e:
			var right_piece := Chart.VisualTrackSegmentData.new()
			right_piece.id = _next_id("vseg_", used_ids) if seg.start_sec < s else seg.id
			right_piece.start_sec = e
			right_piece.end_sec = seg.end_sec
			right_piece.lane = seg.lane
			right_piece.style = seg.style
			kept.append(right_piece)
		if seg.start_sec < s:
			seg.end_sec = s
			kept.append(seg)

	var vseg := Chart.VisualTrackSegmentData.new()
	vseg.id = _next_id("vseg_", used_ids)
	vseg.start_sec = s
	vseg.end_sec = e
	vseg.lane = clamped_lane
	vseg.style = style if style in Chart.VALID_VISUAL_TRACK_STYLES else "straight"
	kept.append(vseg)
	_chart.visual_tracks = kept
	_chart.visual_tracks_authored = true
	_chart.sort_nodes_and_segments()
	_selected_visual_lane = clamped_lane
	_status_message = "已刷入画面轨道 [%s | %.2f~%.2fs]" % [LANE_LABELS[clamped_lane + 1], s, e]
	_refresh_ui()
	chart_changed.emit(_chart)
	return vseg


# T10: 轨道部件轨——放置杂草/蝙蝠到左/中/右指定轨道，并配置撞击/未撞加减分
func add_track_prop_at_current_time(
	prop_type: String = "",
	lane: int = -99,
	hit_score_delta: Variant = null,
	miss_score_delta: Variant = null
) -> Chart.TrackPropData:
	if _chart == null:
		return null
	var p_type: String = prop_type if prop_type in TRACK_PROP_IDS else _selected_prop_type
	var p_lane: int = lane if lane in RailAuthoring.Sequence.LANE_INDICES else _selected_prop_lane
	var hit_delta: int = _selected_prop_hit_score if prop_type.is_empty() else Chart.default_prop_hit_score(p_type)
	var miss_delta: int = _selected_prop_miss_score if prop_type.is_empty() else 0
	if hit_score_delta != null:
		hit_delta = int(hit_score_delta)
	if miss_score_delta != null:
		miss_delta = int(miss_score_delta)
	var t_val: float = clampf(_current_time, minf(0.001, _duration_sec), _duration_sec)
	var guarded_shatterable: bool = _selected_prop_shatterable if p_type == "weed" else true
	if _prop_requires_input_guard(p_type, guarded_shatterable) and _before_first_input(t_val):
		_reject_before_first_input("可交互轨道部件")
		return null

	var used_ids: Dictionary[String, bool] = {}
	for existing: Chart.TrackPropData in _chart.track_props:
		used_ids[existing.id] = true

	var prop := Chart.TrackPropData.new()
	prop.id = _next_id("prop_", used_ids)
	prop.time_sec = t_val
	prop.lane = p_lane
	if _prop_offset_spin != null and _selected_prop_id.is_empty():
		_prop_offset_spin.apply()
		if not is_zero_approx(_prop_offset_spin.value):
			prop.ext["offset_x"] = _prop_offset_spin.value
	prop.prop_type = p_type
	prop.hit_score_delta = hit_delta
	prop.miss_score_delta = miss_delta
	prop.shatterable = guarded_shatterable
	prop.mirror_dir = _selected_prop_mirror_dir if _selected_prop_mirror_dir in MIRROR_DIR_IDS else "left"
	prop.mirror_accept = _selected_prop_mirror_accept if _selected_prop_mirror_accept in MIRROR_ACCEPT_IDS else "entity"
	prop.pair_id = _selected_prop_pair_id.strip_edges() if p_type in ["mirror_split", "mirror_return"] else ""
	prop.station_light = _selected_prop_station_light if p_type == "station" else false
	_chart.track_props.append(prop)
	_chart.sort_track_props()
	_selected_prop_id = prop.id
	_refresh_prop_editor()
	var prop_name := str(TRACK_PROP_SHORT_LABELS.get(p_type, p_type))
	_status_is_error = false
	_status_message = "已添加轨道部件 %s (%s @ %s %.2fs 撞:%+d)" % [
		prop.id, prop_name, RailAuthoring.Sequence.lane_label(p_lane), t_val, hit_delta
	]
	_refresh_ui()
	chart_changed.emit(_chart)
	return prop


func remove_selected_track_prop() -> bool:
	if _chart == null or _selected_prop_id.is_empty():
		return false
	for i: int in range(_chart.track_props.size()):
		if _chart.track_props[i].id == _selected_prop_id:
			var rid: String = _chart.track_props[i].id
			_chart.track_props.remove_at(i)
			_selected_prop_id = ""
			_refresh_prop_editor()
			_status_message = "已删除轨道部件 %s" % rid
			_refresh_ui()
			chart_changed.emit(_chart)
			return true
	return false


func remove_selected_node() -> bool:
	if _chart == null or _selected_node_id.is_empty():
		return false
	for index: int in range(_chart.nodes.size()):
		if _chart.nodes[index].id == _selected_node_id:
			var removed_id: String = _chart.nodes[index].id
			_chart.nodes.remove_at(index)
			_selected_node_id = ""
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
		set_status_message("当前时间无逻辑轨道段")
		return false
	_chart.segments.erase(seg)
	_status_message = "已清除逻辑段 %s" % seg.id
	_refresh_ui()
	chart_changed.emit(_chart)
	return true


func clear_metronome_at_current_time() -> bool:
	if _chart == null:
		return false
	var mseg: Chart.MetronomeSegmentData = _chart.get_metronome_segment_at(_current_time)
	if mseg == null:
		set_status_message("当前时间无节拍器区间")
		return false
	return _remove_metronome_segment(mseg)


func _remove_metronome_segment(mseg: Chart.MetronomeSegmentData) -> bool:
	if _chart == null or mseg == null or not _chart.metronome_segments.has(mseg):
		return false
	_chart.metronome_segments_authored = true
	_chart.metronome_segments.erase(mseg)
	_status_message = "已清除节拍器段 %s" % mseg.id
	_refresh_metronome_editor()
	_refresh_ui()
	chart_changed.emit(_chart)
	return true


func clear_visual_track_at_current_time(lane: int = -99) -> bool:
	if _chart == null:
		return false
	var target_lane: int = clampi(lane, -1, 1) if lane >= -1 and lane <= 1 else _selected_visual_lane
	var seg: Chart.VisualTrackSegmentData = _chart.get_visual_track_at(_current_time, target_lane)
	if seg == null:
		set_status_message("当前时间在所选轨道无画面轨道段")
		return false
	_chart.visual_tracks_authored = true
	_chart.visual_tracks.erase(seg)
	_status_message = "已清除画面轨道段 %s" % seg.id
	_refresh_ui()
	chart_changed.emit(_chart)
	return true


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
				if _active_tab_index == 3:
					remove_selected_track_prop()
				else:
					remove_selected_node()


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


func _build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	_apply_ui_font()

	# T9: 交互式透视面积可视化拖拽引导层（位于顶栏和底栏之间）
	_perspective_guide = PerspectiveAreaGuide.new()
	_perspective_guide.name = "PerspectiveAreaGuide"
	_perspective_guide.size = VIEWPORT_SIZE
	_perspective_guide.config = _perspective_config
	_perspective_guide.area_edited.connect(_on_perspective_area_dragged)
	add_child(_perspective_guide)

	_build_top_toolbar()
	_build_perspective_panel()
	_build_bottom_dock()
	_top_view = RailTopView.new()
	_top_view.editor = true
	_top_view.position = RAIL_PREVIEW_RECT.position
	_top_view.size = RAIL_PREVIEW_RECT.size
	_top_view.hide()
	add_child(_top_view)
	_top_view.ground_selected.connect(func(point: Vector3) -> void: _rail_panel.pick_world_track(point))
	_top_view.point_activated.connect(func(point: Vector3, where: Vector2) -> void:
		if _is_playing:
			_toggle_play()
		_rail_panel.activate_map_point(point, where))
	_camera_input = Control.new()
	_camera_input.position = RAIL_PREVIEW_RECT.position
	_camera_input.size = RAIL_PREVIEW_RECT.size
	_camera_input.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_camera_input.hide()
	add_child(_camera_input)
	_rail_panel = RailAuthoring.new()
	add_child(_rail_panel)
	_camera_input.gui_input.connect(func(event: InputEvent) -> void:
		if _rail_panel.adjust_camera(event):
			_camera_input.accept_event()
			scrub_time_changed.emit(_current_time)
		)
	_rail_panel.page_changed.connect(_sync_camera_input)
	_rail_panel.drive_preview_requested.connect(func() -> void:
		if not _is_playing:
			_toggle_play())
	_rail_panel.visibility_changed.connect(_sync_camera_input)
	_rail_panel.changed.connect(func() -> void:
		_refresh_ui()
		chart_changed.emit(_chart))
	_rail_panel.event_preview_requested.connect(func(ev: Dictionary) -> void: event_preview_requested.emit(ev))
	_rail_panel.example_requested.connect(func(use_example: bool) -> void: rail_example_requested.emit(use_example))
	_rail_panel.seek.connect(func(time: float, lane: int) -> void:
		rail_preview_lane = lane
		set_current_time(time, true))
	_rail_panel.set_active_slot(_active_slot)

	_bgm_dialog = FileDialog.new()
	_bgm_dialog.name = "BgmFileDialog"
	_bgm_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_bgm_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_bgm_dialog.current_dir = ProjectSettings.globalize_path("res://")
	_bgm_dialog.title = "选择 BGM 音频（自动生成等长空白谱面）"
	_bgm_dialog.filters = PackedStringArray(["*.ogg, *.wav, *.mp3 ; 音频文件"])
	_bgm_dialog.file_selected.connect(func(path: String) -> void:
		if import_bgm_and_generate_chart(path, float(_bgm_dialog.get_meta("generation_speed", 8.0))) > 0.0:
			_rail_panel.show_page(0))
	add_child(_bgm_dialog)
	_refresh_prop_editor()


func _build_top_toolbar() -> void:
	var top_panel := PanelContainer.new()
	top_panel.name = "TopToolbar"
	top_panel.position = Vector2.ZERO
	top_panel.size = Vector2(VIEWPORT_SIZE.x, TOP_BAR_HEIGHT)
	top_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	top_panel.add_theme_stylebox_override("panel", _make_bar_style(false))
	add_child(top_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 7)
	margin.add_theme_constant_override("margin_bottom", 7)
	top_panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	margin.add_child(row)

	var title := _make_label("F2", 14, Color(0.42, 0.90, 1.0, 1.0))
	title.custom_minimum_size = Vector2(24.0, 0.0)
	row.add_child(title)

	_chart_mode_option = _make_option(CHART_MODE_LABELS, 96.0)
	_chart_mode_option.name = "ChartModeOption"
	_chart_mode_option.fit_to_longest_item = false
	_chart_mode_option.clip_text = true
	_chart_mode_option.tooltip_text = "切换谱面模式：行车 / 单轨送客 / 主页回合"
	_chart_mode_option.item_selected.connect(_on_chart_mode_selected)
	row.add_child(_chart_mode_option)

	_slot_badge_label = _make_label("未绑槽", 12, Color(1.0, 0.88, 0.45, 1.0))
	_slot_badge_label.name = "ActiveSlotLabel"
	_slot_badge_label.custom_minimum_size = Vector2(54.0, 0.0)
	_slot_badge_label.clip_text = true
	row.add_child(_slot_badge_label)

	_time_label = _make_label("00.00s / 24.00s", 12, Color(0.95, 0.98, 1.0, 1.0))
	_time_label.custom_minimum_size = Vector2(104.0, 0.0)
	_time_label.clip_text = true
	row.add_child(_time_label)

	row.add_child(_make_label("BPM", 12, Color(0.72, 0.86, 0.96, 1.0)))
	_bpm_spin = SpinBox.new()
	_bpm_spin.min_value = 40.0
	_bpm_spin.max_value = 300.0
	_bpm_spin.step = 1.0
	_bpm_spin.value = 120.0
	_bpm_spin.custom_minimum_size = Vector2(60.0, 30.0)
	_bpm_spin.value_changed.connect(_on_bpm_changed)
	row.add_child(_bpm_spin)

	var step_back := _make_button("-0.05", Color(0.14, 0.25, 0.38, 0.95), 42.0)
	step_back.pressed.connect(func() -> void: set_current_time(_current_time - STEP_DELTA_SEC, true))
	row.add_child(step_back)

	_play_button = _make_button("▶ 播放", Color(0.12, 0.44, 0.62, 0.98), 62.0)
	_play_button.pressed.connect(_toggle_play)
	row.add_child(_play_button)

	var step_fwd := _make_button("+0.05", Color(0.14, 0.25, 0.38, 0.95), 42.0)
	step_fwd.pressed.connect(func() -> void: set_current_time(_current_time + STEP_DELTA_SEC, true))
	row.add_child(step_fwd)

	# T9: 导入 BGM 自动定长
	var bgm_btn := _make_button("导入BGM", Color(0.28, 0.36, 0.64, 0.98), 68.0)
	bgm_btn.pressed.connect(_pick_bgm_speed)
	row.add_child(bgm_btn)

	# T9: 透视面积控制工具
	_perspective_toggle_btn = _make_button("透视", Color(0.20, 0.48, 0.56, 0.98), 40.0)
	_perspective_toggle_btn.pressed.connect(func() -> void: set_perspective_tool_open(not _perspective_tool_open))
	row.add_child(_perspective_toggle_btn)
	_perspective_toggle_btn.tooltip_text = "高级透视参数。镜头关键帧及曲线请使用运镜。"
	_rail_btn = _make_button("制轨", Color("#235f70"), 40.0)
	_rail_btn.pressed.connect(func() -> void:
		_rail_panel.show_page(0))
	row.add_child(_rail_btn)
	_routes_btn = _make_button("路线", Color("#315b58"), 40.0)
	_routes_btn.pressed.connect(func() -> void: _rail_panel.show_page(3))
	row.add_child(_routes_btn)
	_mode_btn = _make_button("段落", Color("#5a4834"), 40.0)
	_mode_btn.pressed.connect(func() -> void: _rail_panel.show_page(4))
	row.add_child(_mode_btn)
	_events_btn = _make_button("选轨", Color("#385a74"), 40.0)
	_events_btn.tooltip_text = "选轨事件"
	_events_btn.pressed.connect(func() -> void: _rail_panel.show_page(1))
	row.add_child(_events_btn)
	_camera_btn = _make_button("运镜", Color("#514875"), 40.0)
	_camera_btn.pressed.connect(func() -> void: _rail_panel.show_page(2))
	row.add_child(_camera_btn)


	_status_label = _make_label("Space播放 | ←/→微调 | Q左/E右 | 1~4槽", 12, STATUS_NORMAL_COLOR)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.clip_text = true
	row.add_child(_status_label)

	_bind_save_btn = _make_button("绑并二存", Color(0.26, 0.46, 0.24, 0.98), 68.0)
	_bind_save_btn.name = "BindAndSaveButton"
	_bind_save_btn.tooltip_text = "按当前谱面槽号绑定特殊事件并二次保存"
	_bind_save_btn.pressed.connect(_on_bind_save_pressed)
	row.add_child(_bind_save_btn)

	var save_btn := _make_button("存读", Color(0.12, 0.52, 0.38, 0.98), 46.0)
	save_btn.tooltip_text = "谱面存读"
	save_btn.pressed.connect(_on_save_pressed)
	row.add_child(save_btn)

	var close_btn := _make_button("退出", Color(0.62, 0.20, 0.24, 0.98), 46.0)
	close_btn.tooltip_text = "退出(F2)"
	close_btn.pressed.connect(_request_close)
	row.add_child(close_btn)


func _build_perspective_panel() -> void:
	_perspective_panel = PanelContainer.new()
	_perspective_panel.name = "PerspectiveControlPanel"
	_perspective_panel.position = Vector2(14.0, TOP_BAR_HEIGHT + 12.0)
	_perspective_panel.custom_minimum_size.x = 270.0
	_perspective_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_perspective_panel.visible = false
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.05, 0.11, 0.18, 0.94)
	st.border_color = Color(0.32, 0.85, 1.0, 0.90)
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	_perspective_panel.add_theme_stylebox_override("panel", st)
	add_child(_perspective_panel)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 12)
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 10)
	_perspective_panel.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	pad.add_child(vbox)

	vbox.add_child(_make_label("2D 透视 · 拖拽消失点与近远端宽度", 13, Color(0.42, 0.94, 1.0, 1.0)))
	_add_persp_slider(vbox, "消失点高度", "horizon", 0.08, 0.54, 0.01)
	_add_persp_slider(vbox, "远端宽度", "far_width", 140.0, 440.0, 1.0)
	_add_persp_slider(vbox, "近端宽度", "near_width", 450.0, 840.0, 1.0)
	_add_persp_slider(vbox, "统一退行速度", "world_scroll_speed", 5.0, 36.0, 0.5)
	_add_persp_slider(vbox, "元件/部件缩放", "prop_scale", 0.4, 2.2, 0.05)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	vbox.add_child(btn_row)
	var save_p_btn := _make_button("保存透视", Color(0.12, 0.50, 0.42, 0.96), 82.0)
	save_p_btn.pressed.connect(_on_save_perspective_pressed)
	btn_row.add_child(save_p_btn)
	var load_p_btn := _make_button("读取", Color(0.20, 0.37, 0.52, 0.96), 66.0)
	load_p_btn.pressed.connect(_on_load_perspective_pressed)
	btn_row.add_child(load_p_btn)
	var reset_p_btn := _make_button("恢复默认", Color(0.28, 0.36, 0.48, 0.96), 72.0)
	reset_p_btn.pressed.connect(_on_reset_perspective_pressed)
	btn_row.add_child(reset_p_btn)


func _add_persp_slider(parent: VBoxContainer, label_txt: String, field: String, lo: float, hi: float, step_v: float) -> void:
	var top := HBoxContainer.new()
	parent.add_child(top)
	var name_l := _make_label(label_txt, 12, Color(0.88, 0.95, 1.0))
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_l)
	var val_l := _make_label("0.0", 12, Color(0.45, 0.92, 1.0))
	top.add_child(val_l)

	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step_v
	sl.focus_mode = Control.FOCUS_NONE
	sl.value_changed.connect(func(v: float) -> void:
		if _updating_ui:
			return
		_perspective_config.set(field, v)
		_perspective_config.clamp_values()
		val_l.text = "%.2f" % float(_perspective_config.get(field))
		if _perspective_guide != null:
			_perspective_guide.queue_redraw()
		if _chart != null:
			_chart.perspective = _perspective_config.to_dict()
		perspective_changed.emit(_perspective_config)
	)
	parent.add_child(sl)
	_persp_sliders[field] = {"slider": sl, "label": val_l}


func _build_bottom_dock() -> void:
	_bottom_panel = PanelContainer.new()
	_bottom_panel.name = "BottomDock"
	_bottom_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bottom_panel.position = Vector2(0.0, VIEWPORT_SIZE.y - BOTTOM_BAR_HEIGHT)
	_bottom_panel.size = Vector2(VIEWPORT_SIZE.x, BOTTOM_BAR_HEIGHT)
	_bottom_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_bottom_panel.add_theme_stylebox_override("panel", _make_bar_style(true))
	add_child(_bottom_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	_bottom_panel.add_child(margin)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 5)
	margin.add_child(stack)

	# Multi-lane Timeline Canvas
	_timeline_track = TimelineTrackControl.new()
	_timeline_track.name = "TimelineTrack"
	_timeline_track.custom_minimum_size.y = TimelineTrackControl.TRACK_HEIGHT
	_timeline_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline_track.time_scrubbed.connect(func(t: float) -> void: set_current_time(t, true))
	_timeline_track.node_selected.connect(_on_timeline_node_selected)
	_timeline_track.prop_selected.connect(_on_timeline_prop_selected)
	_timeline_track.rail_marker_selected.connect(_on_rail_marker_selected)
	_timeline_track.home_turn_selected.connect(_on_timeline_home_turn_selected)
	_timeline_track.dropoff_selected.connect(_on_timeline_dropoff_selected)
	_timeline_track.dropoff_quick_placed.connect(func(t_sec: float) -> void:
		if _dropoff_type_option != null:
			var tid := DROPOFF_TYPE_IDS[clampi(_dropoff_type_option.selected, 0, DROPOFF_TYPE_IDS.size() - 1)]
			_quick_add_dropoff_type(tid, t_sec)
	)
	_timeline_track.brush_painted.connect(_on_timeline_brush_painted)
	_timeline_track.visual_lane_picked.connect(func(lane: int) -> void:
		_selected_visual_lane = lane
		_visual_lane_option.select(lane + 1)
		_switch_tab(2)
	)
	stack.add_child(_timeline_track)

	# Slider + Zoom Row
	var slider_row := HBoxContainer.new()
	slider_row.add_theme_constant_override("separation", 6)
	stack.add_child(slider_row)

	_timeline_slider = HSlider.new()
	_timeline_slider.focus_mode = Control.FOCUS_NONE
	_timeline_slider.name = "TimelineSlider"
	_timeline_slider.min_value = 0.0
	_timeline_slider.max_value = _duration_sec
	_timeline_slider.step = 0.0
	_timeline_slider.custom_minimum_size = Vector2(0.0, 16.0)
	_timeline_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline_slider.value_changed.connect(_on_slider_value_changed)
	slider_row.add_child(_timeline_slider)

	var roses := CheckButton.new()
	roses.name = "RosePreview"
	roses.text = "预览：显示玫瑰"
	roses.button_pressed = show_preview_roses
	roses.toggled.connect(func(enabled: bool) -> void:
		show_preview_roses = enabled
		roses.text = "预览：显示玫瑰" if enabled else "预览：隐藏玫瑰（无道具）"
		rose_preview_changed.emit())
	slider_row.add_child(roses)

	slider_row.add_child(_make_label("起点", 12, Color(1.0, 0.88, 0.48, 1.0)))
	_start_time_spin = SpinBox.new()
	_start_time_spin.name = "ChartStartTimeSpin"
	_start_time_spin.min_value = 0.0
	_start_time_spin.max_value = _duration_sec
	_start_time_spin.step = PRECISE_TIME_STEP_SEC
	_start_time_spin.custom_arrow_step = TIME_STEP_SEC
	_start_time_spin.allow_greater = false
	_start_time_spin.rounded = false
	_start_time_spin.custom_minimum_size = Vector2(86.0, 24.0)
	_start_time_spin.tooltip_text = "谱面起点（秒）。可直接输入毫秒，上下箭头按 0.01 秒微调。"
	_start_time_spin.value_changed.connect(_on_start_time_changed)
	slider_row.add_child(_start_time_spin)

	var set_start_btn := Button.new()
	set_start_btn.text = "取播放头"
	set_start_btn.tooltip_text = "将谱面起点设为当前播放头位置"
	set_start_btn.custom_minimum_size = Vector2(68.0, 24.0)
	set_start_btn.pressed.connect(_set_start_time_from_playhead)
	slider_row.add_child(set_start_btn)

	var clear_start_btn := Button.new()
	clear_start_btn.text = "清零"
	clear_start_btn.tooltip_text = "将谱面起点恢复为 0 秒"
	clear_start_btn.custom_minimum_size = Vector2(44.0, 24.0)
	clear_start_btn.pressed.connect(_clear_start_time)
	slider_row.add_child(clear_start_btn)

	var zoom_out_btn := Button.new()
	zoom_out_btn.text = "−"
	zoom_out_btn.tooltip_text = "缩小时间轴"
	zoom_out_btn.custom_minimum_size = Vector2(26, 20)
	zoom_out_btn.pressed.connect(func() -> void: _timeline_track.set_zoom(_timeline_track.zoom_factor * 0.8))
	slider_row.add_child(zoom_out_btn)

	var zoom_reset_btn := Button.new()
	zoom_reset_btn.text = "1x"
	zoom_reset_btn.tooltip_text = "重置时间轴缩放"
	zoom_reset_btn.custom_minimum_size = Vector2(34, 20)
	zoom_reset_btn.pressed.connect(func() -> void: _timeline_track.set_zoom(1.0))
	slider_row.add_child(zoom_reset_btn)

	var zoom_in_btn := Button.new()
	zoom_in_btn.text = "＋"
	zoom_in_btn.tooltip_text = "放大时间轴"
	zoom_in_btn.custom_minimum_size = Vector2(26, 20)
	zoom_in_btn.pressed.connect(func() -> void: _timeline_track.set_zoom(_timeline_track.zoom_factor * 1.25))
	slider_row.add_child(zoom_in_btn)

	# Tab Selector Row
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	stack.add_child(tab_row)
	var tab_titles: PackedStringArray = [
		"转向音符",
		"旧谱 · 逻辑轨",
		"旧谱 · 三轨笔刷",
		"障碍与部件",
		"旧谱 · 节拍区间",
		"送客节点",
		"主页回合",
	]
	for idx: int in range(tab_titles.size()):
		var btn := _make_button(tab_titles[idx], Color(0.14, 0.28, 0.42, 0.95), 148.0)
		if idx in [1, 2, 5, 6]:
			btn.hide()
		if idx == 4:
			btn.name = "MetronomeTab"
			btn.hide()
		btn.pressed.connect(func() -> void: _switch_tab(idx))
		tab_row.add_child(btn)
		_tab_buttons.append(btn)

	_advanced_legacy_btn = _make_button("旧谱兼容 ▸", Color("#39495c"), 130)
	_advanced_legacy_btn.toggle_mode = true
	_advanced_legacy_btn.tooltip_text = "仅用于旧谱。新谱请在选轨事件中设置四格循环。"
	tab_row.add_child(_advanced_legacy_btn)
	_advanced_legacy_btn.toggled.connect(func(open: bool) -> void:
		_advanced_legacy_btn.text = "收起旧谱" if open else "旧谱兼容 ▸"
		for i in [1, 2, 4]:
			_tab_buttons[i].visible = open
		if not open and _active_tab_index in [1, 2, 4]:
			_switch_tab(0))
	# Tab 0: 转向元件
	var node_row := HBoxContainer.new()
	node_row.add_theme_constant_override("separation", 8)
	stack.add_child(node_row)
	_tab_panels.append(node_row)

	_part_option = _make_option(PART_LABELS, 116.0)
	_part_option.item_selected.connect(func(i: int) -> void: _selected_part_id = PART_IDS[i])
	node_row.add_child(_part_option)

	_direction_option = _make_option(DIRECTION_LABELS, 84.0)
	_direction_option.item_selected.connect(func(i: int) -> void: _selected_direction = DIRECTION_IDS[i])
	node_row.add_child(_direction_option)

	_slot_option = _make_option(PackedStringArray(["槽位 1", "槽位 2", "槽位 3", "槽位 4"]), 92.0)
	_slot_option.item_selected.connect(func(i: int) -> void:
		_auto_slot_enabled = false
		_selected_slot = i + 1
		_refresh_ui()
	)
	node_row.add_child(_slot_option)

	_auto_slot_check = CheckBox.new()
	_auto_slot_check.focus_mode = Control.FOCUS_NONE
	_auto_slot_check.text = "自动槽位"
	_auto_slot_check.button_pressed = _auto_slot_enabled
	_auto_slot_check.toggled.connect(func(p: bool) -> void:
		_auto_slot_enabled = p
		_sync_auto_slot()
		_refresh_ui()
	)
	node_row.add_child(_auto_slot_check)

	_effect_option = _make_option(EFFECT_LABELS, 116.0)
	_effect_option.item_selected.connect(func(i: int) -> void: _selected_effect_type = EFFECT_IDS[i])
	node_row.add_child(_effect_option)

	var add_node_btn := _make_button("+ 添加转向元件", Color(0.10, 0.48, 0.68, 0.98), 134.0)
	add_node_btn.pressed.connect(func() -> void: add_node_at_current_time())
	node_row.add_child(add_node_btn)

	_delete_node_button = _make_button("删除元件", Color(0.56, 0.22, 0.24, 0.95), 86.0)
	_delete_node_button.pressed.connect(func() -> void: remove_selected_node())
	node_row.add_child(_delete_node_button)

	_selected_node_label = _make_label("未选中", 12, Color(0.84, 0.92, 0.98, 0.92))
	_selected_node_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_selected_node_label.clip_text = true
	node_row.add_child(_selected_node_label)

	# Tab 1: 逻辑轨
	var brush_row := HBoxContainer.new()
	brush_row.add_theme_constant_override("separation", 6)
	stack.add_child(brush_row)
	_tab_panels.append(brush_row)

	_brush_toggle = CheckButton.new()
	_brush_toggle.focus_mode = Control.FOCUS_NONE
	_brush_toggle.text = "拖拽刷入"
	_brush_toggle.toggled.connect(func(p: bool) -> void:
		_brush_mode = p
		_brush_target = "segment"
		_refresh_ui()
	)
	brush_row.add_child(_brush_toggle)

	_track_type_option = _make_option(TRACK_TYPE_LABELS, 136.0)
	_track_type_option.select(TRACK_TYPE_IDS.find(_selected_track_type))
	_track_type_option.item_selected.connect(func(i: int) -> void: _selected_track_type = TRACK_TYPE_IDS[i]; _refresh_ui())
	brush_row.add_child(_track_type_option)

	_brush_duration_spin = _add_time_field(brush_row, MIN_SEGMENT_DURATION_SEC, 30.0)
	_set_time_field(_brush_duration_spin, _brush_duration_sec)
	_brush_duration_spin.value_changed.connect(func(v: float) -> void: _brush_duration_sec = maxf(v, MIN_SEGMENT_DURATION_SEC))

	var paint_btn := _make_button("+ 刷逻辑段", Color(0.56, 0.40, 0.12, 0.98), 96.0)
	paint_btn.pressed.connect(func() -> void: paint_segment(_current_time, minf(_duration_sec, _current_time + _brush_duration_sec), _selected_track_type))
	brush_row.add_child(paint_btn)

	var clear_seg_btn := _make_button("清逻辑段", Color(0.36, 0.24, 0.28, 0.95), 78.0)
	clear_seg_btn.pressed.connect(func() -> void: clear_segment_at_current_time())
	brush_row.add_child(clear_seg_btn)

	_segment_info_label = _make_label("", 11, Color(0.84, 0.92, 0.98, 0.92))
	_segment_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_segment_info_label.clip_text = true
	brush_row.add_child(_segment_info_label)

	# Tab 2: 画面三轨道笔刷 (T5)
	var visual_row := HBoxContainer.new()
	visual_row.add_theme_constant_override("separation", 8)
	stack.add_child(visual_row)
	_tab_panels.append(visual_row)

	_visual_brush_toggle = CheckButton.new()
	_visual_brush_toggle.focus_mode = Control.FOCUS_NONE
	_visual_brush_toggle.text = "拖拽刷三轨"
	_visual_brush_toggle.toggled.connect(func(p: bool) -> void:
		_brush_mode = p
		_brush_target = "visual_track"
		_refresh_ui()
	)
	visual_row.add_child(_visual_brush_toggle)

	_visual_lane_option = _make_option(LANE_LABELS, 112.0)
	_visual_lane_option.select(1)
	_visual_lane_option.item_selected.connect(func(i: int) -> void: _selected_visual_lane = LANE_VALUES[i]; _refresh_ui())
	visual_row.add_child(_visual_lane_option)

	_visual_style_option = _make_option(VISUAL_STYLE_LABELS, 112.0)
	_visual_style_option.item_selected.connect(func(i: int) -> void:
		_selected_visual_style = VISUAL_STYLE_IDS[i]
		_refresh_ui()
	)
	visual_row.add_child(_visual_style_option)

	_visual_duration_spin = _add_time_field(visual_row, MIN_SEGMENT_DURATION_SEC, 60.0)
	_set_time_field(_visual_duration_spin, 4.0)

	var paint_v_btn := _make_button("+ 刷入画面轨道段", Color(0.14, 0.54, 0.64, 0.98), 146.0)
	paint_v_btn.pressed.connect(func() -> void: paint_visual_track_segment(_current_time, minf(_duration_sec, _current_time + _visual_duration_spin.value), _selected_visual_lane, _selected_visual_style))
	visual_row.add_child(paint_v_btn)

	var clear_v_btn := _make_button("清除所选轨道段", Color(0.42, 0.24, 0.28, 0.95), 124.0)
	clear_v_btn.pressed.connect(func() -> void: clear_visual_track_at_current_time(_selected_visual_lane))
	visual_row.add_child(clear_v_btn)

	_visual_info_label = _make_label("左/中/右三轨可并存，按统一 2D 透视退行", 12, Color(0.75, 0.92, 0.98))
	_visual_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	visual_row.add_child(_visual_info_label)

	# Tab 3: 轨道部件轨 (T10 + 扩展：杂草碎裂/猫/玫瑰/镜子门/车站)
	var prop_box := VBoxContainer.new()
	prop_box.add_theme_constant_override("separation", 4)
	stack.add_child(prop_box)
	_tab_panels.append(prop_box)

	var prop_row := HBoxContainer.new()
	prop_row.add_theme_constant_override("separation", 6)
	prop_box.add_child(prop_row)

	_prop_picker = _make_option([], 154.0)
	_prop_picker.name = "TrackPropPicker"
	_prop_picker.item_selected.connect(func(i: int) -> void:
		var prop: Chart.TrackPropData = _find_prop_by_id(str(_prop_picker.get_item_metadata(i)))
		if prop != null:
			_on_timeline_prop_selected(prop.id, prop.time_sec)
		else:
			_selected_prop_id = ""
			_refresh_prop_editor()
			_refresh_ui()
	)
	prop_row.add_child(_prop_picker)

	_prop_type_option = _make_option(TRACK_PROP_LABELS, 126.0)
	_prop_type_option.name = "TrackPropType"
	_prop_type_option.item_selected.connect(func(i: int) -> void:
		_selected_prop_type = TRACK_PROP_IDS[i]
		if _selected_prop_id.is_empty():
			_prop_hit_spin.value = Chart.default_prop_hit_score(_selected_prop_type)
			_prop_miss_spin.value = 0
		_update_prop_type_controls()
	)
	prop_row.add_child(_prop_type_option)

	_prop_lane_option = _make_option(RailAuthoring.Sequence.LANE_NAMES, 90.0)
	_prop_lane_option.name = "TrackPropLane"
	_prop_lane_option.select(-RailAuthoring.Sequence.MIN_LANE)
	_prop_lane_option.item_selected.connect(func(i: int) -> void: _selected_prop_lane = i + RailAuthoring.Sequence.MIN_LANE)
	prop_row.add_child(_prop_lane_option)

	prop_row.add_child(_make_label("时间(s)", 12, Color(0.84, 0.94, 0.88)))
	_prop_time_spin = _add_time_field(prop_row, 0.0, _duration_sec, PRECISE_TIME_STEP_SEC)
	_prop_time_spin.name = "TrackPropTime"

	prop_row.add_child(_make_label("撞击分", 12, Color(0.84, 0.94, 0.88)))
	_prop_hit_spin = SpinBox.new()
	_prop_hit_spin.name = "TrackPropHitScore"
	_prop_hit_spin.allow_lesser = true
	_prop_hit_spin.allow_greater = true
	_prop_hit_spin.step = 1
	_prop_hit_spin.value = _selected_prop_hit_score
	_prop_hit_spin.custom_minimum_size = Vector2(70.0, 30.0)
	_prop_hit_spin.value_changed.connect(func(v: float) -> void: _selected_prop_hit_score = int(v))
	prop_row.add_child(_prop_hit_spin)

	prop_row.add_child(_make_label("未撞分", 12, Color(0.84, 0.94, 0.88)))
	_prop_miss_spin = SpinBox.new()
	_prop_miss_spin.name = "TrackPropMissScore"
	_prop_miss_spin.allow_lesser = true
	_prop_miss_spin.allow_greater = true
	_prop_miss_spin.step = 1
	_prop_miss_spin.value = _selected_prop_miss_score
	_prop_miss_spin.custom_minimum_size = Vector2(70.0, 30.0)
	_prop_miss_spin.value_changed.connect(func(v: float) -> void: _selected_prop_miss_score = int(v))
	prop_row.add_child(_prop_miss_spin)

	var add_prop_btn := _make_button("+ 在播放头放置", Color(0.18, 0.54, 0.34, 0.98), 112.0)
	add_prop_btn.name = "AddTrackProp"
	add_prop_btn.pressed.connect(func() -> void:
		_prop_hit_spin.apply()
		_prop_miss_spin.apply()
		add_track_prop_at_current_time()
	)
	prop_row.add_child(add_prop_btn)

	_apply_prop_button = _make_button("应用修改", Color(0.14, 0.52, 0.58, 0.98), 78.0)
	_apply_prop_button.name = "ApplyTrackProp"
	_apply_prop_button.pressed.connect(_apply_track_prop_fields)
	prop_row.add_child(_apply_prop_button)

	_delete_prop_button = _make_button("删除部件", Color(0.56, 0.22, 0.24, 0.95), 78.0)
	_delete_prop_button.name = "DeleteTrackProp"
	_delete_prop_button.pressed.connect(func() -> void: remove_selected_track_prop())
	prop_row.add_child(_delete_prop_button)

	# Row 2: 元件专属属性（杂草碎裂 / 镜子门分裂与回归 / 车站灯）
	var prop_ext_row := HBoxContainer.new()
	prop_ext_row.add_theme_constant_override("separation", 8)
	prop_box.add_child(prop_ext_row)

	prop_ext_row.add_child(_make_label("横向偏移", 12, Color(0.84, 0.94, 0.88)))
	_prop_offset_spin = SpinBox.new()
	_prop_offset_spin.name = "TrackPropOffsetX"
	_prop_offset_spin.min_value = -12.0
	_prop_offset_spin.max_value = 12.0
	_prop_offset_spin.allow_lesser = true
	_prop_offset_spin.allow_greater = true
	_prop_offset_spin.step = 0.1
	_prop_offset_spin.tooltip_text = "相对中线的世界横坐标（米），左负右正。"
	_prop_offset_spin.value_changed.connect(func(value: float) -> void:
		var prop := _find_prop_by_id(_selected_prop_id)
		if prop != null:
			prop.ext["offset_x"] = value
			track_prop_offset_changed.emit(prop.id, value))
	prop_ext_row.add_child(_prop_offset_spin)

	_prop_shatterable_check = CheckBox.new()
	_prop_shatterable_check.focus_mode = Control.FOCUS_NONE
	_prop_shatterable_check.text = "有碎裂帧才碰撞（取消则作纯装饰）"
	_prop_shatterable_check.button_pressed = _selected_prop_shatterable
	_prop_shatterable_check.toggled.connect(func(v: bool) -> void: _selected_prop_shatterable = v)
	prop_ext_row.add_child(_prop_shatterable_check)

	_prop_mirror_dir_label = _make_label("分裂方向", 12, Color(0.56, 0.92, 1.0))
	prop_ext_row.add_child(_prop_mirror_dir_label)
	_prop_mirror_dir_option = _make_option(MIRROR_DIR_LABELS, 126.0)
	_prop_mirror_dir_option.item_selected.connect(func(i: int) -> void: _selected_prop_mirror_dir = MIRROR_DIR_IDS[i])
	prop_ext_row.add_child(_prop_mirror_dir_option)

	_prop_mirror_accept_label = _make_label("回归接收", 12, Color(0.78, 0.68, 1.0))
	prop_ext_row.add_child(_prop_mirror_accept_label)
	_prop_mirror_accept_option = _make_option(MIRROR_ACCEPT_LABELS, 146.0)
	_prop_mirror_accept_option.item_selected.connect(func(i: int) -> void: _selected_prop_mirror_accept = MIRROR_ACCEPT_IDS[i])
	prop_ext_row.add_child(_prop_mirror_accept_option)

	_prop_pair_id_label = _make_label("配对ID", 12, Color(0.76, 0.88, 1.0))
	prop_ext_row.add_child(_prop_pair_id_label)
	_prop_pair_id_edit = LineEdit.new()
	_prop_pair_id_edit.placeholder_text = "pair_01"
	_prop_pair_id_edit.custom_minimum_size = Vector2(96.0, 28.0)
	_prop_pair_id_edit.text_changed.connect(func(t: String) -> void: _selected_prop_pair_id = t.strip_edges())
	prop_ext_row.add_child(_prop_pair_id_edit)

	_prop_station_light_check = CheckBox.new()
	_prop_station_light_check.focus_mode = Control.FOCUS_NONE
	_prop_station_light_check.text = "车站亮灯 (station_light)"
	_prop_station_light_check.button_pressed = _selected_prop_station_light
	_prop_station_light_check.toggled.connect(func(v: bool) -> void: _selected_prop_station_light = v)
	prop_ext_row.add_child(_prop_station_light_check)

	_prop_quick_station_btn = _make_button("+ 快速放置车站", Color(0.72, 0.54, 0.14, 0.98), 124.0)
	_prop_quick_station_btn.visible = false
	_prop_quick_station_btn.pressed.connect(func() -> void:
		_selected_prop_type = "station"
		_selected_prop_lane = 0
		add_track_prop_at_current_time("station", 0, 0, 0))
	prop_ext_row.add_child(_prop_quick_station_btn)

	_selected_prop_label = _make_label("未选中部件", 12, Color(0.84, 0.95, 0.88))
	_selected_prop_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_selected_prop_label.clip_text = true
	prop_ext_row.add_child(_selected_prop_label)

	_build_metronome_editor(stack)
	_build_dropoff_editor(stack)
	_build_home_turns_editor(stack)
	_update_prop_type_controls()
	_switch_tab(0)


func _build_metronome_editor(parent: VBoxContainer) -> void:
	var metro_row := HBoxContainer.new()
	metro_row.add_theme_constant_override("separation", 6)
	parent.add_child(metro_row)
	_tab_panels.append(metro_row)

	_metro_brush_toggle = CheckButton.new()
	_metro_brush_toggle.focus_mode = Control.FOCUS_NONE
	_metro_brush_toggle.text = "拖拽刷入"
	_metro_brush_toggle.toggled.connect(func(enabled: bool) -> void:
		_brush_mode = enabled
		_refresh_ui()
	)
	metro_row.add_child(_metro_brush_toggle)

	metro_row.add_child(_make_label("提前秒数", 12, Color(0.84, 0.72, 1.0)))
	var lead_spin: SpinBox = _add_time_field(metro_row, TIME_STEP_SEC, 30.0)
	_set_time_field(lead_spin, _metro_lead_sec)
	lead_spin.value_changed.connect(func(value: float) -> void: _metro_lead_sec = value)
	var align_button := _make_button("对齐悬崖", Color(0.46, 0.26, 0.78, 0.98), 88.0)
	align_button.pressed.connect(func() -> void: add_metronome_aligned_to_cliff())
	metro_row.add_child(align_button)

	_metro_segments_option = _make_option([], 226.0)
	_metro_segments_option.name = "MetronomeSegments"
	_metro_segments_option.item_selected.connect(_show_metronome_segment_fields)
	metro_row.add_child(_metro_segments_option)

	metro_row.add_child(_make_label("开始秒", 12, Color.WHITE))
	_metro_start_spin = _add_time_field(metro_row, 0.0, _duration_sec, PRECISE_TIME_STEP_SEC)
	_metro_start_spin.name = "MetronomeStart"
	metro_row.add_child(_make_label("结束秒", 12, Color.WHITE))
	_metro_end_spin = _add_time_field(metro_row, 0.0, _duration_sec, PRECISE_TIME_STEP_SEC)
	_metro_end_spin.name = "MetronomeEnd"

	var add_button := _make_button("添加区间", Color(0.36, 0.22, 0.64, 0.98), 84.0)
	add_button.pressed.connect(func() -> void: paint_metronome_segment(_metro_start_spin.value, _metro_end_spin.value))
	metro_row.add_child(add_button)
	_metro_apply_button = _make_button("更新选中", Color(0.36, 0.22, 0.64, 0.98), 84.0)
	_metro_apply_button.name = "UpdateMetronomeSegment"
	_metro_apply_button.pressed.connect(func() -> void:
		var segment: Chart.MetronomeSegmentData = _selected_metronome_segment()
		if segment != null:
			update_metronome_segment(segment, _read_time_field(_metro_start_spin, segment.start_sec),
				_read_time_field(_metro_end_spin, segment.end_sec))
	)
	metro_row.add_child(_metro_apply_button)
	_metro_delete_button = _make_button("删除选中", Color(0.56, 0.22, 0.24, 0.95), 84.0)
	_metro_delete_button.name = "DeleteMetronomeSegment"
	_metro_delete_button.pressed.connect(func() -> void: _remove_metronome_segment(_selected_metronome_segment()))
	metro_row.add_child(_metro_delete_button)
	_refresh_metronome_editor()


func _build_dropoff_editor(parent: VBoxContainer) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	parent.add_child(box)
	_tab_panels.append(box)

	# Row 0: 时间轴快捷放置栏（时间轴为主流程）
	var quick_row := HBoxContainer.new()
	quick_row.add_theme_constant_override("separation", 6)
	box.add_child(quick_row)

	quick_row.add_child(_make_label("时间轴快捷放置 (Shift+左键):", 11, Color(0.75, 0.92, 1.0)))
	var q_fwd := _make_button("+ 向前音符 >>", Color(0.14, 0.52, 0.56, 0.98), 110.0)
	q_fwd.pressed.connect(func() -> void: _quick_add_dropoff_type("forward"))
	quick_row.add_child(q_fwd)

	var q_bwd := _make_button("+ 向后音符 <<", Color(0.68, 0.36, 0.16, 0.98), 110.0)
	q_bwd.pressed.connect(func() -> void: _quick_add_dropoff_type("backward"))
	quick_row.add_child(q_bwd)

	var q_drop := _make_button("+ 送客/车灯", Color(0.20, 0.54, 0.34, 0.98), 96.0)
	q_drop.pressed.connect(func() -> void: _quick_add_dropoff_type("dropoff"))
	quick_row.add_child(q_drop)

	var q_blk := _make_button("+ 黑屏节点(分段)", Color(0.42, 0.24, 0.62, 0.98), 120.0)
	q_blk.pressed.connect(func() -> void: _quick_add_dropoff_type("blackout"))
	quick_row.add_child(q_blk)

	var renum_btn := _make_button("重排站台灯号", Color(0.26, 0.38, 0.52, 0.96), 104.0)
	renum_btn.pressed.connect(_renumber_dropoff_platforms)
	quick_row.add_child(renum_btn)

	# Row 1: 节点选择、类型、拍数、方向
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	box.add_child(row1)

	_dropoff_picker = _make_option([], 170.0)
	_dropoff_picker.name = "DropoffNodePicker"
	_dropoff_picker.item_selected.connect(func(i: int) -> void:
		_selected_dropoff_index = i - 1
		_refresh_dropoff_fields()
		if _chart != null and _selected_dropoff_index >= 0 and _selected_dropoff_index < _chart.dropoff_nodes.size():
			var tgt_beat: float = float(_chart.dropoff_nodes[_selected_dropoff_index].get("target_beat", 0.0))
			set_current_time(tgt_beat * _chart.get_beat_sec(), true)
	)
	row1.add_child(_dropoff_picker)

	_dropoff_type_option = _make_option(DROPOFF_TYPE_LABELS, 146.0)
	_dropoff_type_option.item_selected.connect(func(_i: int) -> void:
		_update_dropoff_type_controls()
	)
	row1.add_child(_dropoff_type_option)

	row1.add_child(_make_label("预告拍", 12, Color(0.75, 0.92, 1.0)))
	_dropoff_cue_spin = SpinBox.new()
	_dropoff_cue_spin.min_value = 0.0
	_dropoff_cue_spin.max_value = 9999.0
	_dropoff_cue_spin.step = 0.25
	_dropoff_cue_spin.custom_minimum_size = Vector2(70.0, 26.0)
	row1.add_child(_dropoff_cue_spin)

	row1.add_child(_make_label("目标拍", 12, Color(0.75, 0.92, 1.0)))
	_dropoff_target_spin = SpinBox.new()
	_dropoff_target_spin.min_value = 0.0
	_dropoff_target_spin.max_value = 9999.0
	_dropoff_target_spin.step = 0.25
	_dropoff_target_spin.custom_minimum_size = Vector2(70.0, 26.0)
	row1.add_child(_dropoff_target_spin)

	var grab_beat_btn := _make_button("取当前拍", Color(0.24, 0.42, 0.56, 0.96), 72.0)
	grab_beat_btn.pressed.connect(func() -> void:
		if _chart == null:
			return
		var b := snappedf(_current_time / maxf(_chart.get_beat_sec(), 0.05), 0.25)
		_dropoff_target_spin.value = b
		if _dropoff_cue_spin.value > b:
			_dropoff_cue_spin.value = maxf(0.0, b - 2.0)
	)
	row1.add_child(grab_beat_btn)

	var add_dn_btn := _make_button("+ 新增", Color(0.18, 0.54, 0.36, 0.98), 66.0)
	add_dn_btn.pressed.connect(_add_dropoff_node)
	row1.add_child(add_dn_btn)

	_dropoff_apply_btn = _make_button("应用", Color(0.16, 0.48, 0.62, 0.98), 58.0)
	_dropoff_apply_btn.pressed.connect(_apply_dropoff_node)
	row1.add_child(_dropoff_apply_btn)

	_dropoff_delete_btn = _make_button("删除", Color(0.56, 0.22, 0.24, 0.95), 58.0)
	_dropoff_delete_btn.pressed.connect(_delete_dropoff_node)
	row1.add_child(_dropoff_delete_btn)

	# Row 2A: 送客/车灯专属属性（站台灯标号、车灯ID、轨道侧、站名、表情、对白）
	_dropoff_detail_row = HBoxContainer.new()
	_dropoff_detail_row.add_theme_constant_override("separation", 5)
	box.add_child(_dropoff_detail_row)

	_dropoff_detail_row.add_child(_make_label("灯号", 12, Color(1.0, 0.90, 0.56)))
	_dropoff_platform_spin = SpinBox.new()
	_dropoff_platform_spin.min_value = 1
	_dropoff_platform_spin.max_value = 99
	_dropoff_platform_spin.step = 1
	_dropoff_platform_spin.value = 1
	_dropoff_platform_spin.custom_minimum_size = Vector2(60.0, 26.0)
	_dropoff_detail_row.add_child(_dropoff_platform_spin)

	_dropoff_detail_row.add_child(_make_label("车灯ID", 12, Color(0.95, 0.90, 0.72)))
	_dropoff_car_light_edit = LineEdit.new()
	_dropoff_car_light_edit.placeholder_text = "车灯/乘客ID"
	_dropoff_car_light_edit.custom_minimum_size = Vector2(88.0, 26.0)
	_dropoff_detail_row.add_child(_dropoff_car_light_edit)

	_dropoff_passenger_edit = LineEdit.new()
	_dropoff_passenger_edit.placeholder_text = "乘客名"
	_dropoff_passenger_edit.custom_minimum_size = Vector2(76.0, 26.0)
	_dropoff_detail_row.add_child(_dropoff_passenger_edit)

	_dropoff_station_edit = LineEdit.new()
	_dropoff_station_edit.placeholder_text = "站名"
	_dropoff_station_edit.custom_minimum_size = Vector2(78.0, 26.0)
	_dropoff_detail_row.add_child(_dropoff_station_edit)

	_dropoff_dir_option = _make_option(DIRECTION_LABELS, 70.0)
	_dropoff_detail_row.add_child(_dropoff_dir_option)

	_dropoff_light_check = CheckBox.new()
	_dropoff_light_check.focus_mode = Control.FOCUS_NONE
	_dropoff_light_check.button_pressed = true
	_dropoff_light_check.text = "亮灯"
	_dropoff_detail_row.add_child(_dropoff_light_check)

	_dropoff_expr_edit = LineEdit.new()
	_dropoff_expr_edit.placeholder_text = "表情(happy)"
	_dropoff_expr_edit.custom_minimum_size = Vector2(84.0, 26.0)
	_dropoff_detail_row.add_child(_dropoff_expr_edit)

	_dropoff_dialogue_edit = LineEdit.new()
	_dropoff_dialogue_edit.placeholder_text = "到站对白..."
	_dropoff_dialogue_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dropoff_dialogue_edit.custom_minimum_size = Vector2(140.0, 26.0)
	_dropoff_detail_row.add_child(_dropoff_dialogue_edit)

	# Row 2B: 黑屏节点专属属性（自定义时长 + 新段落站台灯顺序/触发配置）
	_dropoff_blackout_row = HBoxContainer.new()
	_dropoff_blackout_row.add_theme_constant_override("separation", 8)
	_dropoff_blackout_row.visible = false
	box.add_child(_dropoff_blackout_row)

	_dropoff_blackout_row.add_child(_make_label("黑屏时长(秒)", 12, Color(0.88, 0.72, 1.0)))
	_dropoff_duration_spin = SpinBox.new()
	_dropoff_duration_spin.min_value = 0.1
	_dropoff_duration_spin.max_value = 20.0
	_dropoff_duration_spin.step = 0.1
	_dropoff_duration_spin.value = 1.0
	_dropoff_duration_spin.custom_minimum_size = Vector2(82.0, 26.0)
	_dropoff_blackout_row.add_child(_dropoff_duration_spin)

	_dropoff_blackout_row.add_child(_make_label("新段落站台灯顺序(触发配置)", 12, Color(0.75, 0.92, 1.0)))
	_dropoff_order_edit = LineEdit.new()
	_dropoff_order_edit.placeholder_text = "例如: 1,2,3 (留空则按该段送客节点自动排序)"
	_dropoff_order_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dropoff_order_edit.custom_minimum_size = Vector2(260.0, 26.0)
	_dropoff_blackout_row.add_child(_dropoff_order_edit)


func _build_home_turns_editor(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	_tab_panels.append(row)

	_home_turn_picker = _make_option([], 210.0)
	_home_turn_picker.name = "HomeTurnPicker"
	_home_turn_picker.item_selected.connect(func(i: int) -> void:
		_selected_home_turn_index = i - 1
		if _chart != null and _selected_home_turn_index >= 0 and _selected_home_turn_index < _chart.home_turns.size():
			var t_sec: float = float(_chart.home_turns[_selected_home_turn_index].get("time_sec", 0.0))
			set_current_time(t_sec, true)
		_refresh_home_turn_editor()
	)
	row.add_child(_home_turn_picker)

	_home_turn_snap_check = CheckBox.new()
	_home_turn_snap_check.focus_mode = Control.FOCUS_NONE
	_home_turn_snap_check.text = "节拍吸附"
	_home_turn_snap_check.button_pressed = true
	row.add_child(_home_turn_snap_check)

	var mark_btn := _make_button("+ 在当前时间标出换手点", Color(0.16, 0.52, 0.68, 0.98), 178.0)
	mark_btn.name = "AddHomeTurnButton"
	mark_btn.pressed.connect(_add_home_turn_at_current_time)
	row.add_child(mark_btn)

	_delete_home_turn_btn = _make_button("删除换手点", Color(0.56, 0.22, 0.24, 0.95), 102.0)
	_delete_home_turn_btn.name = "DeleteHomeTurnButton"
	_delete_home_turn_btn.pressed.connect(_delete_selected_home_turn)
	row.add_child(_delete_home_turn_btn)

	var rebuild_btn := _make_button("重算交替与锁尾", Color(0.34, 0.44, 0.26, 0.96), 124.0)
	rebuild_btn.pressed.connect(func() -> void:
		if _chart == null:
			return
		_chart.rebuild_home_turn_actors(_duration_sec)
		_refresh_home_turn_editor()
		_refresh_ui()
		set_status_message("已重算主角/玩家交替归属并锁定曲尾")
		chart_changed.emit(_chart)
	)
	row.add_child(rebuild_btn)

	_home_turn_info_label = _make_label("点击时间轴或按钮标出换手点", 12, Color(0.86, 0.94, 1.0))
	_home_turn_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_home_turn_info_label.clip_text = true
	row.add_child(_home_turn_info_label)


func _add_time_field(parent: Control, minimum: float, maximum: float, step_sec: float = TIME_STEP_SEC) -> SpinBox:
	var field := SpinBox.new()
	field.min_value = minimum
	field.max_value = maximum
	field.step = step_sec
	field.custom_arrow_step = TIME_STEP_SEC
	field.rounded = false
	field.allow_greater = false
	field.custom_minimum_size = Vector2(104.0, 30.0)
	# SpinBox refreshes its own text when it draws or finishes editing.
	field.draw.connect(func() -> void: _refresh_time_field_display.call_deferred(field))
	field.get_line_edit().editing_toggled.connect(func(editing: bool) -> void:
		if not editing:
			_refresh_time_field_display.call_deferred(field)
	)
	parent.add_child(field)
	return field


func _set_time_field(field: SpinBox, time_sec: float) -> void:
	field.set_value_no_signal(snappedf(time_sec, field.step))
	_refresh_time_field_display(field)


func _refresh_time_field_display(field: SpinBox) -> void:
	var line_edit: LineEdit = field.get_line_edit()
	if line_edit.is_editing():
		return
	var has_milliseconds: bool = absf(field.value - snappedf(field.value, TIME_STEP_SEC)) >= PRECISE_TIME_STEP_SEC * 0.5
	var display_text: String = "%.3f" % field.value if has_milliseconds else "%.2f" % field.value
	if line_edit.text != display_text:
		line_edit.text = display_text
	line_edit.deselect()
	line_edit.caret_column = 0


func _read_time_field(field: SpinBox, original_time: float) -> float:
	# Editing other fields must preserve the exact authored time (e.g. a clip end).
	var displayed_time: float = clampf(snappedf(original_time, field.step), field.min_value, field.max_value)
	return original_time if field.value == displayed_time else field.value


func _selected_metronome_segment() -> Chart.MetronomeSegmentData:
	var index: int = _metro_segments_option.selected
	return _chart.metronome_segments[index] if _chart != null and index >= 0 and index < _chart.metronome_segments.size() else null


func _refresh_metronome_editor(selected: Chart.MetronomeSegmentData = null) -> void:
	if _metro_segments_option == null:
		return
	_metro_segments_option.clear()
	_metro_start_spin.max_value = _duration_sec
	_metro_end_spin.max_value = _duration_sec
	var index: int = -1
	if _chart != null:
		for seg: Chart.MetronomeSegmentData in _chart.metronome_segments:
			if seg == selected:
				index = _metro_segments_option.item_count
			var item_index: int = _metro_segments_option.item_count
			_metro_segments_option.add_item("#%d · %.3f–%.3f 秒" % [item_index + 1, seg.start_sec, seg.end_sec])
			_metro_segments_option.get_popup().set_item_tooltip(item_index, seg.id)
	if index == -1 and _metro_segments_option.item_count > 0:
		index = 0
	_metro_segments_option.select(index)
	_show_metronome_segment_fields(index)


func _show_metronome_segment_fields(_index: int) -> void:
	var seg: Chart.MetronomeSegmentData = _selected_metronome_segment()
	_metro_apply_button.disabled = seg == null
	_metro_delete_button.disabled = seg == null
	_set_time_field(_metro_start_spin, seg.start_sec if seg != null else _current_time)
	_set_time_field(_metro_end_spin, seg.end_sec if seg != null else minf(_duration_sec, _current_time + _brush_duration_sec))


func _switch_tab(tab_idx: int) -> void:
	_active_tab_index = clampi(tab_idx, 0, _tab_panels.size() - 1)
	if _active_tab_index == 1:
		_brush_target = "segment"
	elif _active_tab_index == 2:
		_brush_target = "visual_track"
	elif _active_tab_index == 4:
		_brush_target = "metronome"
	else:
		_brush_mode = false
	for i: int in range(_tab_panels.size()):
		_tab_panels[i].visible = (i == _active_tab_index)
		_tab_buttons[i].modulate = Color(1.0, 1.0, 1.0, 1.0) if i == _active_tab_index else Color(0.68, 0.74, 0.82, 0.88)
	if _bottom_panel != null:
		var dock_h: float = BOTTOM_BAR_HEIGHT + (56.0 if _active_tab_index == 5 else (34.0 if _active_tab_index == 3 else 0.0))
		_bottom_panel.position = Vector2(0.0, VIEWPORT_SIZE.y - dock_h)
		_bottom_panel.size = Vector2(VIEWPORT_SIZE.x, dock_h)
	_refresh_ui()


func _on_chart_mode_selected(index: int) -> void:
	if _updating_ui or _chart == null:
		return
	var mode: String = CHART_MODE_IDS[clampi(index, 0, CHART_MODE_IDS.size() - 1)]
	_chart.chart_mode = mode
	if mode == "monorail_dropoff" and (_chart.bgm_path.is_empty() or _chart.bgm_path.ends_with("level1_bgm.ogg")):
		_chart.bgm_path = "res://assets/audio/bgm/level2_bgm.mp3"
	if mode == "home_turns" and not _chart.home_turns.is_empty():
		_chart.rebuild_home_turn_actors(_duration_sec)
	_apply_chart_mode_visibility()
	if _rail_panel != null:
		_rail_panel.set_chart_mode(mode)
	set_status_message("谱面模式已切换为：%s" % CHART_MODE_LABELS[clampi(index, 0, CHART_MODE_LABELS.size() - 1)])
	_refresh_ui()
	chart_changed.emit(_chart)


func _apply_chart_mode_visibility() -> void:
	if not _ui_built:
		return
	var mode: String = _chart.chart_mode if _chart != null and _chart.chart_mode in CHART_MODE_IDS else "drive"
	var is_drive := mode == "drive"
	var is_dropoff := mode == "monorail_dropoff"
	var is_home := mode == "home_turns"

	if _chart_mode_option != null:
		var m_idx := CHART_MODE_IDS.find(mode)
		if m_idx >= 0:
			_chart_mode_option.select(m_idx)

	# 顶栏按钮按模式显隐
	if _rail_btn != null:
		_rail_btn.visible = is_drive or is_dropoff
	if _routes_btn != null:
		_routes_btn.visible = is_drive
	if _mode_btn != null:
		_mode_btn.visible = is_drive or is_dropoff
	if _events_btn != null:
		_events_btn.visible = is_drive
	if _camera_btn != null:
		_camera_btn.visible = is_drive or is_dropoff
	if _perspective_toggle_btn != null:
		_perspective_toggle_btn.visible = is_drive or is_dropoff
	if is_home:
		if _rail_panel != null and _rail_panel.visible:
			_rail_panel.hide()
		set_perspective_tool_open(false)
	elif _rail_panel != null:
		_rail_panel.set_chart_mode(mode)

	# 底部标签按模式显隐
	if _tab_buttons.size() >= 7:
		_tab_buttons[0].visible = is_drive
		_tab_buttons[3].visible = is_drive or is_dropoff
		_tab_buttons[5].visible = is_dropoff
		_tab_buttons[6].visible = is_home
		if _advanced_legacy_btn != null:
			_advanced_legacy_btn.visible = is_drive
			if not is_drive:
				_advanced_legacy_btn.set_pressed_no_signal(false)
				for i: int in [1, 2, 4]:
					_tab_buttons[i].visible = false

	# 单轨送客模式下禁选镜子门并突出显示车站
	if _prop_type_option != null:
		var split_idx := TRACK_PROP_IDS.find("mirror_split")
		var ret_idx := TRACK_PROP_IDS.find("mirror_return")
		if split_idx >= 0:
			_prop_type_option.set_item_disabled(split_idx, is_dropoff)
		if ret_idx >= 0:
			_prop_type_option.set_item_disabled(ret_idx, is_dropoff)
	if _prop_quick_station_btn != null:
		_prop_quick_station_btn.visible = is_dropoff
	if is_dropoff and _selected_prop_type in ["mirror_split", "mirror_return"]:
		_selected_prop_type = "station"
		_refresh_prop_editor()

	# 自动切到对应模式的首选标签
	if is_home and _active_tab_index != 6:
		_switch_tab(6)
	elif is_dropoff and _active_tab_index not in [3, 5]:
		_switch_tab(5)
	elif is_drive and _active_tab_index in [5, 6]:
		_switch_tab(0)


func _update_prop_type_controls() -> void:
	if _prop_shatterable_check == null:
		return
	var is_weed := _selected_prop_type == "weed"
	_prop_hit_spin.editable = not is_weed
	_prop_miss_spin.editable = not is_weed
	if is_weed:
		_prop_hit_spin.value = 0
		_prop_miss_spin.value = 0
	var is_split := _selected_prop_type == "mirror_split"
	var is_ret := _selected_prop_type == "mirror_return"
	var is_mirror := is_split or is_ret
	var is_station := _selected_prop_type == "station"
	_prop_shatterable_check.visible = is_weed
	_prop_mirror_dir_label.visible = is_split
	_prop_mirror_dir_option.visible = is_split
	_prop_mirror_accept_label.visible = is_ret
	_prop_mirror_accept_option.visible = is_ret
	_prop_pair_id_label.visible = is_mirror
	_prop_pair_id_edit.visible = is_mirror
	_prop_station_light_check.visible = is_station


func _update_dropoff_type_controls() -> void:
	if _dropoff_type_option == null:
		return
	var tid := DROPOFF_TYPE_IDS[clampi(_dropoff_type_option.selected, 0, DROPOFF_TYPE_IDS.size() - 1)]
	if _dropoff_detail_row != null:
		_dropoff_detail_row.visible = (tid == "dropoff")
	if _dropoff_blackout_row != null:
		_dropoff_blackout_row.visible = (tid == "blackout")


func _next_platform_number_at(target_beat: float) -> int:
	if _chart == null:
		return 1
	var seg_start := 0.0
	for dn: Dictionary in _chart.dropoff_nodes:
		if str(dn.get("node_type", "dropoff")) == "blackout":
			var bt := float(dn.get("target_beat", 0.0))
			if bt <= target_beat + 0.001 and bt >= seg_start:
				seg_start = bt
	var count := 0
	for dn: Dictionary in _chart.dropoff_nodes:
		if str(dn.get("node_type", "dropoff")) == "dropoff":
			var dt := float(dn.get("target_beat", 0.0))
			if dt >= seg_start - 0.001 and dt <= target_beat + 0.001:
				count += 1
	return count + 1


func _refresh_dropoff_editor() -> void:
	if _dropoff_picker == null:
		return
	_dropoff_picker.clear()
	_dropoff_picker.add_item("新建时间轴节点")
	if _chart != null:
		for i: int in range(_chart.dropoff_nodes.size()):
			var dn: Dictionary = _chart.dropoff_nodes[i]
			var ntype := str(dn.get("node_type", "dropoff"))
			var beat_val := float(dn.get("target_beat", 0.0))
			if ntype == "forward":
				_dropoff_picker.add_item("#%d · 拍%.2f · >> 向前音符" % [i + 1, beat_val])
			elif ntype == "backward":
				_dropoff_picker.add_item("#%d · 拍%.2f · << 向后音符" % [i + 1, beat_val])
			elif ntype == "blackout":
				_dropoff_picker.add_item("#%d · 拍%.2f · 黑屏(%.1fs)" % [i + 1, beat_val, float(dn.get("duration_sec", 1.0))])
			else:
				var pnum := int(dn.get("platform_number", 0))
				var st := str(dn.get("station", "")).strip_edges()
				var dir_arrow := "←" if str(dn.get("direction", "left")) == "left" else "→"
				_dropoff_picker.add_item("#%d · 拍%.2f · 灯#%d %s %s" % [
					i + 1, beat_val, maxi(1, pnum), st if not st.is_empty() else "车灯", dir_arrow
				])
		if _selected_dropoff_index >= _chart.dropoff_nodes.size():
			_selected_dropoff_index = _chart.dropoff_nodes.size() - 1
	else:
		_selected_dropoff_index = -1
	_dropoff_picker.select(_selected_dropoff_index + 1)
	_refresh_dropoff_fields()


func _refresh_dropoff_fields() -> void:
	if _dropoff_passenger_edit == null:
		return
	var valid := _chart != null and _selected_dropoff_index >= 0 and _selected_dropoff_index < _chart.dropoff_nodes.size()
	_dropoff_apply_btn.disabled = not valid
	_dropoff_delete_btn.disabled = not valid
	if valid:
		var dn: Dictionary = _chart.dropoff_nodes[_selected_dropoff_index]
		var ntype := str(dn.get("node_type", "dropoff"))
		var tidx := DROPOFF_TYPE_IDS.find(ntype)
		_dropoff_type_option.select(maxi(0, tidx))
		_dropoff_passenger_edit.text = str(dn.get("passenger", ""))
		_dropoff_station_edit.text = str(dn.get("station", ""))
		_dropoff_cue_spin.set_value_no_signal(float(dn.get("cue_beat", 0.0)))
		_dropoff_target_spin.set_value_no_signal(float(dn.get("target_beat", 0.0)))
		_dropoff_dir_option.select(0 if str(dn.get("direction", "left")) == "left" else 1)
		_dropoff_platform_spin.set_value_no_signal(float(maxi(1, int(dn.get("platform_number", 1)))))
		_dropoff_car_light_edit.text = str(dn.get("car_light_id", ""))
		_dropoff_duration_spin.set_value_no_signal(float(dn.get("duration_sec", 1.0)))
		_dropoff_order_edit.text = str(dn.get("segment_light_order", ""))
		_dropoff_expr_edit.text = str(dn.get("expression", ""))
		_dropoff_dialogue_edit.text = str(dn.get("dialogue", ""))
		_dropoff_light_check.set_pressed_no_signal(bool(dn.get("station_light", true)))
	else:
		var cur_beat := snappedf(_current_time / maxf(_chart.get_beat_sec(), 0.05), 0.25) if _chart != null else 0.0
		_dropoff_cue_spin.set_value_no_signal(maxf(0.0, cur_beat - 2.0))
		_dropoff_target_spin.set_value_no_signal(cur_beat)
		_dropoff_platform_spin.set_value_no_signal(float(_next_platform_number_at(cur_beat)))
	_update_dropoff_type_controls()


func _read_dropoff_form_dict(fallback_id: String) -> Dictionary:
	_dropoff_cue_spin.apply()
	_dropoff_target_spin.apply()
	_dropoff_platform_spin.apply()
	_dropoff_duration_spin.apply()
	var ntype := DROPOFF_TYPE_IDS[clampi(_dropoff_type_option.selected, 0, DROPOFF_TYPE_IDS.size() - 1)]
	return Chart.normalize_dropoff_node({
		"id": fallback_id,
		"node_type": ntype,
		"passenger": _dropoff_passenger_edit.text.strip_edges(),
		"station": _dropoff_station_edit.text.strip_edges(),
		"cue_beat": _dropoff_cue_spin.value,
		"target_beat": _dropoff_target_spin.value,
		"direction": DIRECTION_IDS[clampi(_dropoff_dir_option.selected, 0, 1)],
		"platform_number": int(_dropoff_platform_spin.value),
		"car_light_id": _dropoff_car_light_edit.text.strip_edges(),
		"duration_sec": _dropoff_duration_spin.value,
		"segment_light_order": _dropoff_order_edit.text.strip_edges(),
		"expression": _dropoff_expr_edit.text.strip_edges(),
		"dialogue": _dropoff_dialogue_edit.text,
		"station_light": _dropoff_light_check.button_pressed,
	}, fallback_id)


func _quick_add_dropoff_type(node_type: String, time_sec: float = -1.0) -> void:
	if _chart == null:
		return
	var t_val := time_sec if time_sec >= 0.0 else _current_time
	var beat_val := snappedf(t_val / maxf(_chart.get_beat_sec(), 0.05), 0.25)
	if _dropoff_requires_input_guard(node_type) and _before_first_input(beat_val * _chart.get_beat_sec()):
		_reject_before_first_input("乘客交互节点")
		return
	var cue_val := maxf(0.0, beat_val - 2.0)
	var used: Dictionary[String, bool] = {}
	for existing: Dictionary in _chart.dropoff_nodes:
		used[str(existing.get("id", ""))] = true
	var prefix := "blk_" if node_type == "blackout" else ("dir_" if node_type in ["forward", "backward"] else "drop_")
	var nid := _next_id(prefix, used)
	var raw := {
		"id": nid,
		"node_type": node_type,
		"cue_beat": beat_val if node_type == "blackout" else cue_val,
		"target_beat": beat_val,
		"direction": "right" if node_type == "forward" else "left",
		"station_light": node_type == "dropoff",
		"platform_number": _next_platform_number_at(beat_val) if node_type == "dropoff" else 0,
		"duration_sec": 1.0 if node_type == "blackout" else 0.0,
	}
	var dn := Chart.normalize_dropoff_node(raw, nid)
	_chart.dropoff_nodes.append(dn)
	_chart.sort_nodes_and_segments()
	_selected_dropoff_index = _chart.dropoff_nodes.find(dn)
	_refresh_dropoff_editor()
	set_status_message("已放置 %s 节点（拍 %.2f）" % [node_type, beat_val])
	_refresh_ui()
	chart_changed.emit(_chart)


func _renumber_dropoff_platforms() -> void:
	if _chart == null:
		return
	_chart.sort_nodes_and_segments()
	var num := 1
	for i: int in range(_chart.dropoff_nodes.size()):
		var dn: Dictionary = _chart.dropoff_nodes[i]
		var ntype := str(dn.get("node_type", "dropoff"))
		if ntype == "blackout":
			num = 1
		elif ntype == "dropoff":
			dn["platform_number"] = num
			num += 1
	_refresh_dropoff_editor()
	_refresh_ui()
	set_status_message("已按黑屏段落重排站台灯标号 (1, 2, 3...)")
	chart_changed.emit(_chart)


func _add_dropoff_node() -> void:
	if _chart == null:
		return
	var used: Dictionary[String, bool] = {}
	for existing: Dictionary in _chart.dropoff_nodes:
		used[str(existing.get("id", ""))] = true
	var nid := _next_id("drop_", used)
	var dn := _read_dropoff_form_dict(nid)
	var node_time := float(dn.get("target_beat", 0.0)) * _chart.get_beat_sec()
	if _dropoff_requires_input_guard(str(dn.get("node_type", "dropoff"))) and _before_first_input(node_time):
		_reject_before_first_input("乘客交互节点")
		return
	_chart.dropoff_nodes.append(dn)
	_chart.sort_nodes_and_segments()
	_selected_dropoff_index = _chart.dropoff_nodes.find(dn)
	_refresh_dropoff_editor()
	set_status_message("已添加送客节点 %s（目标拍 %.2f）" % [nid, float(dn.get("target_beat", 0.0))])
	_refresh_ui()
	chart_changed.emit(_chart)


func _apply_dropoff_node() -> void:
	if _chart == null or _selected_dropoff_index < 0 or _selected_dropoff_index >= _chart.dropoff_nodes.size():
		return
	var previous := _chart.dropoff_nodes[_selected_dropoff_index]
	var old_id := str(previous.get("id", "drop_%02d" % (_selected_dropoff_index + 1)))
	var dn := _read_dropoff_form_dict(old_id)
	var node_time := float(dn.get("target_beat", 0.0)) * _chart.get_beat_sec()
	var previous_time := float(previous.get("target_beat", 0.0)) * _chart.get_beat_sec()
	var was_guarded := _dropoff_requires_input_guard(str(previous.get("node_type", "dropoff")))
	if _dropoff_requires_input_guard(str(dn.get("node_type", "dropoff"))) and _before_first_input(node_time) \
			and (not was_guarded or not is_equal_approx(node_time, previous_time)):
		_reject_before_first_input("乘客交互节点")
		return
	_chart.dropoff_nodes[_selected_dropoff_index] = dn
	_chart.sort_nodes_and_segments()
	_selected_dropoff_index = _chart.dropoff_nodes.find(dn)
	_refresh_dropoff_editor()
	set_status_message("已更新送客节点 %s" % old_id)
	_refresh_ui()
	chart_changed.emit(_chart)


func _delete_dropoff_node() -> void:
	if _chart == null or _selected_dropoff_index < 0 or _selected_dropoff_index >= _chart.dropoff_nodes.size():
		return
	var rid := str(_chart.dropoff_nodes[_selected_dropoff_index].get("id", ""))
	_chart.dropoff_nodes.remove_at(_selected_dropoff_index)
	_selected_dropoff_index = mini(_selected_dropoff_index, _chart.dropoff_nodes.size() - 1)
	_refresh_dropoff_editor()
	set_status_message("已删除送客节点 %s" % rid)
	_refresh_ui()
	chart_changed.emit(_chart)


func _on_timeline_dropoff_selected(index: int, time_sec: float) -> void:
	_selected_dropoff_index = index
	_switch_tab(5)
	_refresh_dropoff_editor()
	set_current_time(time_sec, true)


func _refresh_home_turn_editor() -> void:
	if _home_turn_picker == null:
		return
	_home_turn_picker.clear()
	_home_turn_picker.add_item("选择换手点")
	if _chart != null:
		for i: int in range(_chart.home_turns.size()):
			var turn: Dictionary = _chart.home_turns[i]
			var actor_lbl := "主角" if str(turn.get("actor", "protagonist")) == "protagonist" else "玩家"
			var lock_tag := " [曲尾锁定]" if bool(turn.get("locked_end", false)) else ""
			_home_turn_picker.add_item("#%d · %.2fs · %s%s" % [i + 1, float(turn.get("time_sec", 0.0)), actor_lbl, lock_tag])
		if _selected_home_turn_index >= _chart.home_turns.size():
			_selected_home_turn_index = _chart.home_turns.size() - 1
	else:
		_selected_home_turn_index = -1
	_home_turn_picker.select(_selected_home_turn_index + 1)
	if _delete_home_turn_btn != null:
		_delete_home_turn_btn.disabled = _chart == null or _selected_home_turn_index < 0 or _selected_home_turn_index >= _chart.home_turns.size()
	if _home_turn_info_label != null:
		if _chart == null or _chart.home_turns.is_empty():
			_home_turn_info_label.text = "共 0 个换手点（将在首尾自动交替标注主角/玩家）"
		else:
			var cur_actor := "主角"
			for turn: Dictionary in _chart.home_turns:
				cur_actor = "主角" if str(turn.get("actor", "protagonist")) == "protagonist" else "玩家"
				if _current_time <= float(turn.get("time_sec", 0.0)) + 0.0001:
					break
			_home_turn_info_label.text = "共 %d 个换手点 · 当前归属：%s（末端已锁曲尾）" % [_chart.home_turns.size(), cur_actor]


func _add_home_turn_at_current_time() -> void:
	if _chart == null:
		return
	var target_t: float = _current_time
	if _home_turn_snap_check != null and _home_turn_snap_check.button_pressed:
		var beat_sec := maxf(_chart.get_beat_sec(), 0.05)
		target_t = clampf(snappedf(_current_time, beat_sec * 0.5), 0.0, _duration_sec)
	else:
		target_t = clampf(snappedf(_current_time, TIME_STEP_SEC), 0.0, _duration_sec)
	if _before_first_input(target_t):
		_reject_before_first_input("换手操作点")
		return
	var used: Dictionary[String, bool] = {}
	for existing: Dictionary in _chart.home_turns:
		used[str(existing.get("id", ""))] = true
	var tid := _next_id("turn_", used)
	_chart.home_turns.append(Chart.normalize_home_turn({
		"id": tid,
		"time_sec": target_t,
		"actor": "protagonist",
		"locked_end": false,
	}, tid))
	_chart.rebuild_home_turn_actors(_duration_sec)
	_selected_home_turn_index = -1
	for i: int in range(_chart.home_turns.size()):
		if str(_chart.home_turns[i].get("id", "")) == tid:
			_selected_home_turn_index = i
			break
	_refresh_home_turn_editor()
	set_status_message("已标出换手点 @ %.2fs，已自动交替标注主角/玩家并锁定曲尾" % target_t)
	_refresh_ui()
	chart_changed.emit(_chart)


func _delete_selected_home_turn() -> void:
	if _chart == null or _selected_home_turn_index < 0 or _selected_home_turn_index >= _chart.home_turns.size():
		return
	var rid := str(_chart.home_turns[_selected_home_turn_index].get("id", ""))
	_chart.home_turns.remove_at(_selected_home_turn_index)
	if not _chart.home_turns.is_empty():
		_chart.rebuild_home_turn_actors(_duration_sec)
	_selected_home_turn_index = mini(_selected_home_turn_index, _chart.home_turns.size() - 1)
	_refresh_home_turn_editor()
	set_status_message("已删除换手点 %s 并重新计算交替归属" % rid)
	_refresh_ui()
	chart_changed.emit(_chart)


func _on_timeline_home_turn_selected(index: int, time_sec: float) -> void:
	_selected_home_turn_index = index
	_switch_tab(6)
	_refresh_home_turn_editor()
	set_current_time(time_sec, true)


func _on_bind_save_pressed() -> void:
	if _chart == null:
		return
	commit_pending_chart_edits()
	if _active_slot > 0:
		for ev: Dictionary in _chart.bound_events:
			ev["chart_slot"] = _active_slot
	_chart.perspective = _perspective_config.to_dict()
	_chart.sort_nodes_and_segments()
	if _active_slot > 0:
		set_status_message("已按第 %d 槽绑定 %d 条特殊事件，正在二次保存..." % [_active_slot, _chart.bound_events.size()])
	else:
		set_status_message("当前未指定谱面槽位，请在存读面板选择谱面槽位完成二次保存")
	_refresh_ui()
	save_requested.emit(_chart)


func _refresh_ui() -> void:
	if not _ui_built:
		return
	_updating_ui = true

	_time_label.text = "%05.2f/%05.2fs" % [_current_time, _duration_sec]
	_play_button.text = "⏸ 暂停" if _is_playing else "▶ 播放"
	if _chart != null:
		_bpm_spin.value = _chart.bpm

	_timeline_slider.max_value = _duration_sec
	_timeline_slider.value = _current_time
	_start_time_spin.max_value = minf(maxf(_duration_sec, 0.0), Chart.MAX_START_TIME_SEC)
	_set_time_field(_start_time_spin, _chart.start_time_sec if _chart != null else 0.0)

	_timeline_track.chart_ref = _chart
	_refresh_rail_markers()
	_timeline_track.duration_sec = _duration_sec
	_timeline_track.current_time_sec = _current_time
	_timeline_track.selected_node_id = _selected_node_id
	_timeline_track.selected_prop_id = _selected_prop_id
	_timeline_track.selected_home_turn_index = _selected_home_turn_index
	_timeline_track.selected_dropoff_index = _selected_dropoff_index
	_timeline_track.brush_mode = _brush_mode
	_timeline_track.brush_target = _brush_target if _active_tab_index in [1, 2, 4] else ""
	_timeline_track.brush_track_type = _selected_track_type
	_timeline_track.brush_lane = _selected_visual_lane
	_timeline_track.visual_style = _selected_visual_style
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
			selected_node.id, selected_node.time_sec, "左" if selected_node.direction == "left" else "右", selected_node.target_slot
		]
	else:
		_selected_node_label.text = "共 %d 元件" % (_chart.nodes.size() if _chart != null else 0)

	_metro_brush_toggle.set_pressed_no_signal(_brush_mode and _brush_target == "metronome")
	_brush_toggle.set_pressed_no_signal(_brush_mode and _brush_target == "segment")
	_visual_brush_toggle.set_pressed_no_signal(_brush_mode and _brush_target == "visual_track")
	_visual_lane_option.select(_selected_visual_lane + 1)

	var current_seg: Chart.TrackSegmentData = _chart.get_segment_at(_current_time) if _chart != null else null
	var current_metro: Chart.MetronomeSegmentData = _chart.get_metronome_segment_at(_current_time) if _chart != null else null
	var seg_txt: String = str(TRACK_TYPE_SHORT_LABELS.get(current_seg.track_type, "直轨")) if current_seg != null else "直轨"
	var metro_txt: String = " | ♪节拍器激活" if current_metro != null else ""
	_segment_info_label.text = "%s%s" % [seg_txt, metro_txt]

	var active_v_count: int = 0
	if _chart != null:
		for lane: int in LANE_VALUES:
			if _chart.get_visual_track_at(_current_time, lane) != null:
				active_v_count += 1
	_visual_info_label.text = "当前秒活跃画面轨: %d 条 (共 %d 段)" % [active_v_count, _chart.visual_tracks.size() if _chart != null else 0]

	var sel_prop: Chart.TrackPropData = _find_prop_by_id(_selected_prop_id)
	_delete_prop_button.disabled = sel_prop == null
	_apply_prop_button.disabled = sel_prop == null
	_prop_time_spin.editable = sel_prop != null
	if sel_prop == null:
		_set_time_field(_prop_time_spin, _current_time)
	if sel_prop != null:
		var pname := str(TRACK_PROP_SHORT_LABELS.get(sel_prop.prop_type, sel_prop.prop_type))
		var extra := ""
		if sel_prop.prop_type == "weed" and not sel_prop.shatterable:
			extra = " [纯装饰]"
		elif sel_prop.prop_type == "mirror_split":
			extra = " [%s/%s]" % [sel_prop.mirror_dir, sel_prop.pair_id]
		elif sel_prop.prop_type == "mirror_return":
			extra = " [%s/%s]" % [sel_prop.mirror_accept, sel_prop.pair_id]
		elif sel_prop.prop_type == "station":
			extra = " [亮灯]" if sel_prop.station_light else " [暗灯]"
		_selected_prop_label.text = "选中: %s (%s %s 撞:%+d)%s" % [
			sel_prop.id, pname, LANE_LABELS[clampi(sel_prop.lane + 1, 0, 2)], sel_prop.hit_score_delta, extra
		]
	else:
		_selected_prop_label.text = "共 %d 个轨道部件" % (_chart.track_props.size() if _chart != null else 0)

	if _chart != null and _chart.chart_mode == "home_turns":
		_refresh_home_turn_editor()

	if not _status_message.is_empty():
		_status_label.text = _status_message
		_status_label.tooltip_text = _status_message
		_status_label.add_theme_color_override("font_color", STATUS_ERROR_COLOR if _status_is_error else STATUS_NORMAL_COLOR)

	_updating_ui = false


func _refresh_perspective_sliders() -> void:
	if not _ui_built or _perspective_config == null:
		return
	_updating_ui = true
	for field: String in _persp_sliders.keys():
		var item: Dictionary = _persp_sliders[field]
		var val: float = float(_perspective_config.get(field))
		(item["slider"] as HSlider).value = val
		(item["label"] as Label).text = "%.2f" % val
	_updating_ui = false


func _on_perspective_area_dragged() -> void:
	_refresh_perspective_sliders()
	if _chart != null:
		_chart.perspective = _perspective_config.to_dict()
	perspective_changed.emit(_perspective_config)


func _on_save_perspective_pressed(path: String = PerspectiveMathLib.PERSPECTIVE_CONFIG_PATH) -> void:
	var err: Error = _perspective_config.save_to_file(path)
	if _chart != null:
		_chart.perspective = _perspective_config.to_dict()
	set_status_message("透视配置已保存" if err == OK else "透视配置保存失败(%d)" % err)
	perspective_changed.emit(_perspective_config)


func _on_load_perspective_pressed(path: String = PerspectiveMathLib.PERSPECTIVE_CONFIG_PATH) -> void:
	if _perspective_config.load_from_file(path):
		_perspective_guide.queue_redraw()
		_on_perspective_area_dragged()
		set_status_message("已读取已保存的透视配置")
	else:
		set_status_message("无法读取已保存的透视配置")


func _on_reset_perspective_pressed() -> void:
	_perspective_config.reset_defaults()
	if _chart != null:
		_chart.perspective = _perspective_config.to_dict()
	_refresh_perspective_sliders()
	if _perspective_guide != null:
		_perspective_guide.queue_redraw()
	set_status_message("已恢复默认 2D 透视")
	perspective_changed.emit(_perspective_config)


func _toggle_play() -> void:
	_is_playing = not _is_playing
	_refresh_ui()
	play_state_changed.emit(_is_playing)


func _request_close() -> void:
	if not _editor_active:
		return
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


func _before_first_input(time_sec: float) -> bool:
	return _chart != null and time_sec + 0.000001 < _chart.get_first_input_time_sec()


func _reject_before_first_input(element_name: String) -> void:
	set_status_message(
		"%s只能放在谱面起点后至少 0.5 秒（最早 %.3f 秒）。" % [
			element_name, _chart.get_first_input_time_sec()
		],
		true
	)


func _prop_requires_input_guard(prop_type: String, shatterable: bool, decorative: bool = false) -> bool:
	return prop_type not in ["station", "decor"] and not decorative \
		and (prop_type != "weed" or shatterable)


func _dropoff_requires_input_guard(node_type: String) -> bool:
	return node_type in ["dropoff", "forward", "backward"]


func _resolve_unique_node_time(raw_time_sec: float) -> float:
	var candidate: float = clampf(snappedf(raw_time_sec, 0.01), minf(0.05, _duration_sec), _duration_sec)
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
	return _next_id("node_", used)


func _next_id(prefix: String, used: Dictionary[String, bool]) -> String:
	var index: int = 1
	while true:
		var candidate: String = "%s%02d" % [prefix, index]
		if not used.has(candidate):
			used[candidate] = true
			return candidate
		index += 1
	return "%s01" % prefix


func _find_node_by_id(node_id: String) -> Chart.ChartNodeData:
	if _chart == null or node_id.is_empty():
		return null
	for node: Chart.ChartNodeData in _chart.nodes:
		if node.id == node_id:
			return node
	return null


func _find_prop_by_id(prop_id: String) -> Chart.TrackPropData:
	if _chart == null or prop_id.is_empty():
		return null
	for prop: Chart.TrackPropData in _chart.track_props:
		if prop.id == prop_id:
			return prop
	return null


func _on_bpm_changed(new_bpm: float) -> void:
	if _updating_ui or _chart == null:
		return
	_chart.bpm = maxf(new_bpm, 1.0)
	_status_message = "BPM 已更新为 %.0f" % _chart.bpm
	_refresh_ui()
	chart_changed.emit(_chart)


func _on_start_time_changed(new_start_time: float) -> void:
	if _updating_ui or _chart == null:
		return
	_apply_start_time(new_start_time, "谱面起点已更新")


func _set_start_time_from_playhead() -> void:
	if _chart == null:
		return
	_apply_start_time(_current_time, "已按当前播放头设置谱面起点")


func _clear_start_time() -> void:
	if _chart == null:
		return
	_apply_start_time(0.0, "谱面起点已清零")


func _apply_start_time(value: float, message: String) -> void:
	var upper: float = minf(maxf(_duration_sec, 0.0), Chart.MAX_START_TIME_SEC)
	var safe_value: float = clampf(value if is_finite(value) else 0.0, 0.0, upper)
	_chart.start_time_sec = clampf(snappedf(safe_value, PRECISE_TIME_STEP_SEC), 0.0, upper)
	_updating_ui = true
	_start_time_spin.max_value = upper
	_start_time_spin.set_value_no_signal(_chart.start_time_sec)
	_updating_ui = false
	set_status_message("%s（%.3fs）" % [message, _chart.start_time_sec])
	_timeline_track.queue_redraw()
	chart_changed.emit(_chart)


func _on_slider_value_changed(new_value: float) -> void:
	if _updating_ui:
		return
	set_current_time(new_value, true)


func _refresh_rail_markers() -> void:
	var markers: Array[Dictionary] = []
	if _chart != null:
		var sequence := _chart.rail_sequence
		for index in sequence.modes.size():
			var mode: Dictionary = sequence.modes[index]
			markers.append({"kind":"mode","index":index,"time":mode.start,
				"y":24.0,"color":Color("#d9cb83") if mode.kind == "free" else Color("#8cc7dd"),"key":"mode:%s" % index})
		for index in sequence.cameras.size():
			var key: Dictionary = sequence.cameras[index]
			markers.append({"kind":"camera","index":index,"time":key.time,
				"y":39.0,"color":Color("#c5a4ff"),"key":"camera:%s" % index})
		for index in sequence.events.size():
			var group: Dictionary = sequence.events[index]
			for field: String in ["show_tick","pick_tick","break_tick"]:
				var tick := int(group.get(field, -1))
				if tick < 0:
					continue
				markers.append({"kind":"event","index":index,"time":tick * sequence.STEP,
					"y":46.0,"color":Color("#ffba83"),"key":"event:%s:%s" % [index, field]})
		if sequence.route_authored:
			for note: Chart.ChartNodeData in _chart.route_notes(sequence.planned_connections()):
				markers.append({"kind":"turn","index":-1,"time":note.time_sec,
					"y":TimelineTrackControl.NODE_TOP + 8.0,"color":Color("#56d7e7"),"key":note.id})
		for index in _chart.bound_events.size():
			var bev: Dictionary = _chart.bound_events[index]
			markers.append({"kind":"bound_event","index":index,"time":float(bev.get("trigger_time_sec", 0.0)),
				"y":24.0,"color":Color("#ff7de9"),"key":"bound_event:%s" % index})
	_timeline_track.markers = markers


func _on_rail_marker_selected(kind: String, index: int, time: float) -> void:
	match kind:
		"mode":
			_rail_panel.show_page(4)
			_rail_panel.select_mode(index + 1)
			set_current_time(time, true)
		"bound_event":
			_rail_panel.show_page(4)
			_rail_panel.select_bound_event(index)
			set_current_time(time, true)
		"camera":
			_rail_panel.show_page(2)
			_rail_panel._select_key(index + 1)
		"event":
			_rail_panel.show_page(1)
			_rail_panel._select_event(index + 1)
			set_current_time(time, true)
		"section":
			_rail_panel.show_page(0)
			_rail_panel._select_section(index + 1)
			set_current_time(time, true)
		"turn":
			_rail_panel.show_page(3)
			var sequence := _chart.rail_sequence
			var section := sequence.route_section(time, sequence.planned_connections())
			_rail_panel._section = section
			_rail_panel.refresh()
			set_current_time(time, true)


func _on_timeline_node_selected(node_id: String, time_sec: float) -> void:
	_switch_tab(0)
	_selected_node_id = node_id
	var node: Chart.ChartNodeData = _find_node_by_id(node_id)
	if node != null:
		_selected_part_id = node.part_id if node.part_id in PART_IDS else _selected_part_id
		_selected_direction = node.direction if node.direction in DIRECTION_IDS else _selected_direction
		_selected_effect_type = node.effect_type if node.effect_type in EFFECT_IDS else _selected_effect_type
		_selected_slot = clampi(node.target_slot, 1, 4)
	set_current_time(time_sec, true)


func _on_timeline_prop_selected(prop_id: String, time_sec: float) -> void:
	_selected_prop_id = prop_id
	var prop: Chart.TrackPropData = _find_prop_by_id(prop_id)
	if prop != null:
		_switch_tab(3)
		_refresh_prop_editor()
		set_current_time(time_sec, true)


func _refresh_prop_editor() -> void:
	if _prop_picker == null:
		return
	_prop_picker.clear()
	_prop_picker.add_item("新部件")
	_prop_picker.set_item_metadata(0, "")
	if _chart != null:
		for prop: Chart.TrackPropData in _chart.track_props:
			var index: int = _prop_picker.item_count
			_prop_picker.add_item("#%d · %.3fs" % [index, prop.time_sec])
			_prop_picker.get_popup().set_item_tooltip(index, prop.id)
			_prop_picker.set_item_metadata(index, prop.id)
			if prop.id == _selected_prop_id:
				_prop_picker.select(index)
	var selected: Chart.TrackPropData = _find_prop_by_id(_selected_prop_id)
	if selected == null:
		_prop_picker.select(0)
	_selected_prop_type = selected.prop_type if selected != null else "weed"
	_selected_prop_lane = selected.lane if selected != null else 0
	_selected_prop_hit_score = selected.hit_score_delta if selected != null else Chart.default_prop_hit_score(_selected_prop_type)
	_selected_prop_miss_score = selected.miss_score_delta if selected != null else 0
	_selected_prop_shatterable = selected.shatterable if selected != null else true
	_selected_prop_mirror_dir = selected.mirror_dir if selected != null and selected.mirror_dir in MIRROR_DIR_IDS else "left"
	_selected_prop_mirror_accept = selected.mirror_accept if selected != null and selected.mirror_accept in MIRROR_ACCEPT_IDS else "entity"
	_selected_prop_pair_id = selected.pair_id if selected != null else ""
	_selected_prop_station_light = selected.station_light if selected != null else false
	_prop_type_option.select(maxi(0, TRACK_PROP_IDS.find(_selected_prop_type)))
	_prop_lane_option.select(clampi(_selected_prop_lane, RailAuthoring.Sequence.MIN_LANE, RailAuthoring.Sequence.MAX_LANE) - RailAuthoring.Sequence.MIN_LANE)
	var offset: Variant = selected.ext.get("offset_x", 0.0) if selected != null else 0.0
	_prop_offset_spin.set_value_no_signal(float(offset) if (offset is float or offset is int) and is_finite(float(offset)) else 0.0)
	_prop_hit_spin.set_value_no_signal(_selected_prop_hit_score)
	_prop_miss_spin.set_value_no_signal(_selected_prop_miss_score)
	if _prop_shatterable_check != null:
		_prop_shatterable_check.set_pressed_no_signal(_selected_prop_shatterable)
		_prop_mirror_dir_option.select(maxi(0, MIRROR_DIR_IDS.find(_selected_prop_mirror_dir)))
		_prop_mirror_accept_option.select(maxi(0, MIRROR_ACCEPT_IDS.find(_selected_prop_mirror_accept)))
		_prop_pair_id_edit.text = _selected_prop_pair_id
		_prop_station_light_check.set_pressed_no_signal(_selected_prop_station_light)
		_update_prop_type_controls()
	_prop_time_spin.max_value = _duration_sec
	_prop_time_spin.min_value = minf(0.001, _duration_sec)
	_set_time_field(_prop_time_spin, selected.time_sec if selected != null else _current_time)


func commit_pending_chart_edits() -> void:
	if _bpm_spin.get_line_edit().has_focus():
		_bpm_spin.apply()
	if _start_time_spin.get_line_edit().has_focus():
		_start_time_spin.apply()
	if _active_tab_index == 3 and _find_prop_by_id(_selected_prop_id) != null:
		_store_selected_prop_fields()
	_rail_panel.commit_pending_edits()


func _apply_track_prop_fields() -> void:
	var prop := _store_selected_prop_fields()
	if prop == null:
		return
	_refresh_prop_editor()
	set_current_time(prop.time_sec, true)
	set_status_message("已更新轨道部件 %s" % prop.id)
	chart_changed.emit(_chart)


func _store_selected_prop_fields() -> Chart.TrackPropData:
	var prop: Chart.TrackPropData = _find_prop_by_id(_selected_prop_id)
	if prop == null:
		return null
	_prop_time_spin.apply()
	if _prop_offset_spin.get_line_edit().has_focus():
		_prop_offset_spin.apply()
	_prop_hit_spin.apply()
	_prop_miss_spin.apply()
	var next_time := _read_time_field(_prop_time_spin, prop.time_sec)
	var next_shatterable := _selected_prop_shatterable if _selected_prop_type == "weed" else true
	var was_guarded := _prop_requires_input_guard(
		prop.prop_type, prop.shatterable, bool(prop.ext.get("decorative", false))
	)
	var next_decorative := bool(prop.ext.get("decorative", false))
	if _prop_requires_input_guard(_selected_prop_type, next_shatterable, next_decorative) and _before_first_input(next_time) \
			and (not was_guarded or not is_equal_approx(next_time, prop.time_sec)):
		_reject_before_first_input("可交互轨道部件")
		return null
	prop.time_sec = next_time
	prop.lane = _selected_prop_lane
	prop.prop_type = _selected_prop_type
	prop.hit_score_delta = _selected_prop_hit_score
	prop.miss_score_delta = _selected_prop_miss_score
	prop.shatterable = next_shatterable
	prop.mirror_dir = _selected_prop_mirror_dir if _selected_prop_mirror_dir in MIRROR_DIR_IDS else "left"
	prop.mirror_accept = _selected_prop_mirror_accept if _selected_prop_mirror_accept in MIRROR_ACCEPT_IDS else "entity"
	prop.pair_id = _selected_prop_pair_id.strip_edges() if _selected_prop_type in ["mirror_split", "mirror_return"] else ""
	prop.station_light = _selected_prop_station_light if _selected_prop_type == "station" else false
	_chart.sort_track_props()
	return prop


func _on_timeline_brush_painted(start_sec: float, end_sec: float) -> void:
	match _brush_target:
		"metronome":
			paint_metronome_segment(start_sec, end_sec)
		"visual_track":
			paint_visual_track_segment(start_sec, end_sec, _selected_visual_lane, _selected_visual_style)
		_:
			paint_segment(start_sec, end_sec, _selected_track_type)


func _pick_bgm_speed() -> void:
	if _chart == null:
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "导入 BGM 并生成关卡"
	dialog.dialog_text = "选取音频后按音频时长和列车速度生成单轨场景。当前编辑内容将被替换。"
	dialog.ok_button_text = "选择音频"
	add_child(dialog)
	var row := HBoxContainer.new()
	dialog.add_child(row)
	var label := Label.new()
	label.text = "列车速度（米/秒）"
	row.add_child(label)
	var speed := SpinBox.new()
	speed.min_value = _chart.rail_sequence.MIN_SPEED
	speed.max_value = _chart.rail_sequence.MAX_SPEED
	speed.step = 0.5
	speed.value = _chart.rail_sequence.speed_mps
	row.add_child(speed)
	dialog.confirmed.connect(func() -> void:
		_bgm_dialog.set_meta("generation_speed", speed.value)
		dialog.queue_free()
		_bgm_dialog.popup_centered(Vector2i(760, 520)))
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()


func _on_save_pressed() -> void:
	if _chart == null:
		return
	commit_pending_chart_edits()
	_chart.perspective = _perspective_config.to_dict()
	_chart.sort_nodes_and_segments()
	_status_is_error = false
	_status_message = "正在保存谱面（%d 元件 / %d 逻辑段 / %d 三轨 / %d 节拍 / %d 部件）..." % [
		_chart.nodes.size(),
		_chart.segments.size(),
		_chart.visual_tracks.size(),
		_chart.metronome_segments.size(),
		_chart.track_props.size(),
	]
	_refresh_ui()
	save_requested.emit(_chart)


func _make_option(labels: PackedStringArray, min_w: float) -> OptionButton:
	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(min_w, 30.0)
	opt.focus_mode = Control.FOCUS_NONE
	for l: String in labels:
		opt.add_item(l)
	return opt


func _make_bar_style(is_bottom: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.09, 0.16, 0.92)
	style.border_color = Color(0.22, 0.66, 0.88, 0.88)
	if is_bottom:
		style.border_width_top = 2
	else:
		style.bg_color.a = 1.0
		style.border_width_bottom = 2
	return style


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", maxi(font_size,15))
	label.add_theme_color_override("font_color", color)
	return label


func _make_button(text: String, tint: Color, min_width: float) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(min_width, 30.0)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", Color(0.96, 0.99, 1.0, 1.0))

	var normal := StyleBoxFlat.new()
	normal.bg_color = tint
	normal.border_color = tint.lightened(0.32)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(4)
	normal.content_margin_left = 7.0
	normal.content_margin_right = 7.0
	normal.content_margin_top = 3.0
	normal.content_margin_bottom = 3.0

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

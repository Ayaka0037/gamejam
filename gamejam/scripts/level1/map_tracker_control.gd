class_name MapTrackerControl
extends Control

const _CHART_DATA = preload("res://scripts/data/chart_data.gd")
const B1Art = preload("res://scripts/level1/b1_art.gd")
const FOOTER_FONT: Font = preload("res://assets/fonts/KeinanMaruPopJP.ttf")

const MAP_SIZE: Vector2 = Vector2(168.0, 178.0)
const ASSET_DIR: String = "res://assets/sprites/ui/hud/"
const ROUTE_COLOR: Color = Color("#5b8298")
const RAIL_SLEEPER_COLOR: Color = Color("#2e4f66")
const TRAVELED_COLOR: Color = Color("#5be5ff")
const CLIFF_COLOR: Color = Color("#ff5447")
const REPAIR_COLOR: Color = Color("#ffb84d")
const SAFE_MIN_Y: float = 0.15
const SAFE_MAX_Y: float = 0.78
const LANE_SPACING: float = 0.105
const LANE_CHANGE_SEC: float = 0.62
const TURN_ARC_STEPS: int = 4

var _progress: float = 0.0
var _song_time_sec: float = 0.0
var _total_duration_sec: float = 22.0
var _hazard_state: String = "normal"
var _chart: _CHART_DATA

var _driving: bool = false
var _cues: Array[_CHART_DATA.ChartNodeData] = []
var _next_cue: int = 0
var _current_lane: int = 0
var _driven_turns: Array[Vector2] = [] # x = 时间，y = 目标轨道
var _resolved_cues: Dictionary = {}
var _resolved_cue_count: int = 0
var _route_points: Array[Vector2] = []
var _route_ratios: PackedFloat64Array = PackedFloat64Array()
var _hazard_segments: Array[Dictionary] = []
var _turn_bend_count: int = 0

var _cached_marker_norm: Vector2 = Vector2(0.50, 0.76)

var _frame_tex: Texture2D
var _marker_tex: Texture2D
var use_psd_layers := false
var show_route_child := false


func _init() -> void:
	custom_minimum_size = MAP_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rebuild_route()


func _ready() -> void:
	_frame_tex = _load_tex(ASSET_DIR + "ui_map_tracker_frame.png", true)
	_marker_tex = _load_tex(ASSET_DIR + "ui_map_tracker_marker.png", true)
	if _marker_tex == null:
		push_warning("地图追踪点素材缺失：ui_map_tracker_marker.png")
	_update_marker_cache()
	queue_redraw()


func is_using_marker_texture() -> bool:
	return _marker_tex != null


func get_turn_bend_count() -> int:
	return _turn_bend_count


func configure_from_chart(chart: _CHART_DATA, total_duration_sec: float) -> void:
	_chart = chart
	var fallback: float = chart.get_effective_duration_sec(22.0) if chart != null else 22.0
	_total_duration_sec = total_duration_sec if total_duration_sec > 0.001 and is_finite(total_duration_sec) else fallback
	_driving = false
	_driven_turns.clear()
	_resolved_cues = {}
	_resolved_cue_count = 0
	_next_cue = 0
	_current_lane = 0
	_cues.clear()
	_hazard_segments.clear()
	if chart != null:
		for node: _CHART_DATA.ChartNodeData in chart.nodes:
			if node != null and is_finite(node.time_sec) and node.time_sec >= 0.0 and node.time_sec < _total_duration_sec:
				_cues.append(node)
		_cues.sort_custom(func(a: _CHART_DATA.ChartNodeData, b: _CHART_DATA.ChartNodeData) -> bool:
			return a.id < b.id if a.time_sec == b.time_sec else a.time_sec < b.time_sec
		)
		for seg: _CHART_DATA.TrackSegmentData in chart.segments:
			if seg == null or seg.track_type not in ["cliff", "repair"]:
				continue
			var start: float = clampf(seg.start_sec / _total_duration_sec, 0.0, 1.0)
			var end: float = clampf(seg.end_sec / _total_duration_sec, 0.0, 1.0)
			if start < end:
				_hazard_segments.append({"type": seg.track_type, "start_ratio": start, "end_ratio": end})
	_rebuild_route()
	set_progress(_song_time_sec / _total_duration_sec)


func sync_timeline(song_time_sec: float, total_duration_sec: float, hazard_state: String = "normal") -> void:
	if _driving or (total_duration_sec > 0.001 and not is_equal_approx(total_duration_sec, _total_duration_sec)):
		configure_from_chart(_chart, total_duration_sec)
	_hazard_state = hazard_state
	set_progress(song_time_sec / _total_duration_sec)


func sync_gameplay(song_time_sec: float, current_lane: int, hazard_state: String, resolved_cues: Dictionary) -> void:
	# 已行驶部分取玩家实际变道，尚未驶过的部分预览未判定谱面节点。
	_driving = true
	_hazard_state = hazard_state
	var prior_cue: int = _next_cue
	while _next_cue < _cues.size() and _cues[_next_cue].time_sec <= song_time_sec:
		_next_cue += 1
	var rebuild: bool = prior_cue != _next_cue or _resolved_cue_count != resolved_cues.size()
	_resolved_cues = resolved_cues
	_resolved_cue_count = resolved_cues.size()
	if current_lane != _current_lane:
		_current_lane = current_lane
		var turn := Vector2(song_time_sec, current_lane)
		if not _driven_turns.is_empty() and _driven_turns.back().x == turn.x:
			_driven_turns[_driven_turns.size() - 1] = turn
		else:
			_driven_turns.append(turn)
		rebuild = true
	if rebuild:
		_rebuild_route()
	set_progress(song_time_sec / _total_duration_sec)


func _rebuild_route() -> void:
	_route_points.clear()
	_route_ratios.clear()
	_turn_bend_count = 0
	_append_route_point(0.0, 0.0)
	var targets: Array[Vector2] = _driven_turns.duplicate()
	var lane: int = _current_lane
	for i: int in range(_next_cue, _cues.size()):
		var cue: _CHART_DATA.ChartNodeData = _cues[i]
		if _resolved_cues.has(cue.id):
			continue
		lane = clampi(lane + (-1 if cue.direction == "left" else 1), -1, 1)
		if not targets.is_empty() and targets.back().x == cue.time_sec:
			targets[targets.size() - 1] = Vector2(cue.time_sec, lane)
		else:
			targets.append(Vector2(cue.time_sec, lane))

	var position_lane: float = 0.0
	var previous_target: float = 0.0
	for i: int in range(targets.size()):
		var target: Vector2 = targets[i]
		var start: float = target.x
		_append_route_point(start, position_lane)
		if previous_target == target.y or start >= _total_duration_sec:
			continue
		previous_target = target.y
		var end: float = minf(start + LANE_CHANGE_SEC, _total_duration_sec)
		# Repeated cues for the same lane do not interrupt an underway turn.
		for j: int in range(i + 1, targets.size()):
			if targets[j].y != target.y:
				end = minf(end, targets[j].x)
				break
		_turn_bend_count += 1
		var from_lane: float = position_lane
		for step: int in range(1, TURN_ARC_STEPS + 1):
			var t: float = minf(start + LANE_CHANGE_SEC * float(step) / TURN_ARC_STEPS, end)
			position_lane = lerpf(from_lane, target.y, smoothstep(0.0, LANE_CHANGE_SEC, t - start))
			_append_route_point(t, position_lane)
			if t >= end:
				break
	_append_route_point(_total_duration_sec, position_lane)


func _append_route_point(time_sec: float, lane: float) -> void:
	var ratio: float = clampf(time_sec / _total_duration_sec, 0.0, 1.0)
	if not _route_ratios.is_empty() and ratio <= _route_ratios[-1]:
		return
	_route_ratios.append(ratio)
	# 纵向固定映射谱面时间，横向仅随轨道位置变化。
	_route_points.append(Vector2(0.5 + lane * LANE_SPACING, lerpf(SAFE_MAX_Y, SAFE_MIN_Y, ratio)))


func set_progress(ratio: float) -> void:
	_progress = clampf(ratio, 0.0, 1.0)
	_song_time_sec = _progress * _total_duration_sec
	_update_marker_cache()
	queue_redraw()


func get_progress() -> float:
	return _progress


func get_route_point_count() -> int:
	return _route_points.size()


func get_marker_position() -> Vector2:
	var draw_size: Vector2 = size if size.x > 0.0 and size.y > 0.0 else MAP_SIZE
	return _cached_marker_norm * draw_size


func reset_state() -> void:
	_song_time_sec = 0.0
	_hazard_state = "normal"
	configure_from_chart(_chart, _total_duration_sec)


func _update_marker_cache() -> void:
	_cached_marker_norm = _sample_route_at_ratio(_progress)


func _sample_route_at_ratio(ratio: float) -> Vector2:
	var index: int = clampi(_route_ratios.bsearch(ratio), 1, _route_ratios.size() - 1)
	var fraction: float = inverse_lerp(_route_ratios[index - 1], _route_ratios[index], ratio)
	return _route_points[index - 1].lerp(_route_points[index], fraction)


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	if use_psd_layers and show_route_child:
		return
	var bounds: Rect2 = Rect2(Vector2.ZERO, size)
	if not use_psd_layers:
		if _frame_tex != null:
			draw_texture_rect(_frame_tex, bounds, false)
		else:
			draw_rect(bounds.grow(-3.0), Color("#102435"))
		draw_rect(bounds.grow(-3.0), Color("#436273"), false, 2.0, true)

	if _route_points.size() < 2:
		if not use_psd_layers:
			_draw_footer_label()
		return

	var points: PackedVector2Array = PackedVector2Array()
	for norm_pt: Vector2 in _route_points:
		points.append(norm_pt * size)

	# 俯视双轨铁路底图（枕木横纹 + 两条平行钢轨外廓）
	_draw_top_down_railway(points, ROUTE_COLOR)

	# 悬崖/补道警示段
	_draw_hazard_segments()

	# 已行驶俯视轨段高亮
	var traveled_pts: PackedVector2Array = _build_traveled_polyline(points)
	if traveled_pts.size() >= 2:
		draw_polyline(traveled_pts, Color(TRAVELED_COLOR, 0.28), 7.5, true)
		draw_polyline(traveled_pts, TRAVELED_COLOR, 3.2, true)

	# T8: 必须使用真实贴图素材渲染追踪点
	_draw_train_marker()
	if not use_psd_layers:
		_draw_footer_label()


func _draw_top_down_railway(points: PackedVector2Array, rail_color: Color) -> void:
	var half_gauge: float = 3.2
	var left_rail: PackedVector2Array = PackedVector2Array()
	var right_rail: PackedVector2Array = PackedVector2Array()

	for i: int in range(points.size()):
		var prev_p: Vector2 = points[maxi(0, i - 1)]
		var next_p: Vector2 = points[mini(points.size() - 1, i + 1)]
		var tangent: Vector2 = (next_p - prev_p).normalized()
		if tangent.length_squared() < 0.001:
			tangent = Vector2.UP
		var perp: Vector2 = Vector2(-tangent.y, tangent.x)
		left_rail.append(points[i] + perp * half_gauge)
		right_rail.append(points[i] - perp * half_gauge)

	# 绘制俯视枕木横线
	for i: int in range(1, points.size()):
		var a: Vector2 = points[i - 1]
		var b: Vector2 = points[i]
		var seg_len: float = a.distance_to(b)
		if seg_len < 1.0:
			continue
		var dir: Vector2 = (b - a) / seg_len
		var perp: Vector2 = Vector2(-dir.y, dir.x)
		var steps: int = maxi(1, int(floor(seg_len / 7.5)))
		for s: int in range(steps):
			var p: Vector2 = a.lerp(b, (float(s) + 0.5) / float(steps))
			draw_line(p - perp * 4.5, p + perp * 4.5, RAIL_SLEEPER_COLOR, 1.5, true)

	draw_polyline(points, Color(rail_color, 0.22), 8.0, true)
	draw_polyline(left_rail, rail_color, 1.6, true)
	draw_polyline(right_rail, rail_color, 1.6, true)


func _build_traveled_polyline(screen_points: PackedVector2Array) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	result.append(screen_points[0])
	var marker_pos: Vector2 = _cached_marker_norm * size
	for i: int in range(1, screen_points.size()):
		if _progress >= _route_ratios[i]:
			result.append(screen_points[i])
		else:
			if result[result.size() - 1].distance_squared_to(marker_pos) > 0.25:
				result.append(marker_pos)
			break
	return result


func _draw_hazard_segments() -> void:
	if _hazard_segments.is_empty():
		return
	for seg: Dictionary in _hazard_segments:
		var seg_type: String = String(seg["type"])
		var r_start: float = float(seg["start_ratio"])
		var r_end: float = float(seg["end_ratio"])
		var seg_pts: PackedVector2Array = _slice_polyline_by_ratio(r_start, r_end)
		if seg_pts.size() < 2:
			continue
		var base_col: Color = CLIFF_COLOR if seg_type == "cliff" else REPAIR_COLOR
		draw_polyline(seg_pts, Color(base_col, 0.35), 8.0, true)
		for i: int in range(1, seg_pts.size()):
			if seg_pts[i - 1] != seg_pts[i]:
				draw_dashed_line(seg_pts[i - 1], seg_pts[i], Color(base_col, 0.95), 3.0, 5.0)


func _slice_polyline_by_ratio(r_start: float, r_end: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var s: float = clampf(r_start, 0.0, 1.0)
	var e: float = clampf(r_end, s, 1.0)
	pts.append(_sample_route_at_ratio(s) * size)
	for i: int in range(_route_points.size()):
		var r: float = _route_ratios[i]
		if r > s and r < e:
			pts.append(_route_points[i] * size)
	var end_pos: Vector2 = _sample_route_at_ratio(e) * size
	if pts[pts.size() - 1].distance_squared_to(end_pos) > 0.25:
		pts.append(end_pos)
	return pts


func _draw_train_marker() -> void:
	var marker: Vector2 = _cached_marker_norm * size
	if use_psd_layers:
		draw_texture(B1Art.tex("map_signal"), marker - Vector2(7, 9))
		return
	var is_hazard: bool = _hazard_state == "cliff_fall" or _hazard_state == "blackout" or _hazard_state == "recover"
	var marker_size: Vector2 = Vector2(24.0, 24.0)
	var modulate_col: Color = Color(1.0, 0.48, 0.42, 1.0) if is_hazard else Color.WHITE
	if _marker_tex != null:
		draw_texture_rect(_marker_tex, Rect2(marker - marker_size * 0.5, marker_size), false, modulate_col)


func _draw_footer_label() -> void:
	var font: Font = FOOTER_FONT
	if font == null:
		return
	var is_hazard: bool = _hazard_state == "cliff_fall" or _hazard_state == "blackout"
	var label: String = "警示 · 掉崖" if is_hazard else "轨道俯视图"
	var label_color: Color = CLIFF_COLOR if is_hazard else Color("#e3f4f9")
	var text_width: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14).x
	var baseline: Vector2 = Vector2((size.x - text_width) * 0.5, size.y * 0.90)
	draw_string(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, label_color)


static func _load_tex(res_path: String, prefer_source: bool = false) -> Texture2D:
	var global_path: String = ProjectSettings.globalize_path(res_path)
	if prefer_source and FileAccess.file_exists(global_path):
		var img: Image = Image.load_from_file(global_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	if ResourceLoader.exists(res_path):
		var r: Resource = load(res_path)
		if r is Texture2D:
			return r
	return null

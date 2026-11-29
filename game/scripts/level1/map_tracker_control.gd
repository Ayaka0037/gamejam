class_name MapTrackerControl
extends Control

const _CHART_DATA = preload("res://scripts/data/chart_data.gd")

const MAP_SIZE: Vector2 = Vector2(210.0, 118.0)
const ASSET_DIR: String = "res://assets/sprites/ui/hud/"
const ROUTE_COLOR: Color = Color("#53778a")
const TRAVELED_COLOR: Color = Color("#5be5ff")
const LEFT_NODE_COLOR: Color = Color("#75e5ff")
const RIGHT_NODE_COLOR: Color = Color("#ffd078")
const CLIFF_COLOR: Color = Color("#ff5447")
const REPAIR_COLOR: Color = Color("#ffb84d")
const SAFE_MIN_X: float = 0.13
const SAFE_MAX_X: float = 0.87
const SAFE_MIN_Y: float = 0.20
const SAFE_MAX_Y: float = 0.67

const ROUTE_POINTS: Array[Vector2] = [
	Vector2(0.12, 0.56),
	Vector2(0.28, 0.56),
	Vector2(0.43, 0.32),
	Vector2(0.64, 0.32),
	Vector2(0.77, 0.46),
	Vector2(0.88, 0.46),
]

var _progress: float = 0.0
var _song_time_sec: float = 0.0
var _total_duration_sec: float = 22.0
var _lever_state: String = "center"
var _hazard_state: String = "normal"
var _chart: _CHART_DATA

var _has_chart_route: bool = false
var _route_points: Array[Vector2] = []
var _route_ratios: PackedFloat64Array = PackedFloat64Array()
var _node_markers: Array[Dictionary] = []
var _hazard_segments: Array[Dictionary] = []

var _cached_marker_norm: Vector2 = Vector2(0.12, 0.56)
var _cached_marker_tangent: Vector2 = Vector2.RIGHT

var _frame_tex: Texture2D
var _marker_tex: Texture2D


func _init() -> void:
	custom_minimum_size = MAP_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reset_to_default_route()


func _ready() -> void:
	_frame_tex = _load_tex(ASSET_DIR + "ui_map_tracker_frame.png")
	_marker_tex = _load_tex(ASSET_DIR + "ui_map_tracker_marker.png")
	_update_marker_cache()
	queue_redraw()


func configure_from_chart(chart: _CHART_DATA, total_duration_sec: float) -> void:
	_chart = chart
	if chart == null:
		_total_duration_sec = maxf(total_duration_sec, 0.001) if total_duration_sec > 0.0 else 22.0
		_progress = clampf(_song_time_sec / _total_duration_sec, 0.0, 1.0)
		_reset_to_default_route()
		queue_redraw()
		return

	var sorted_nodes: Array[_CHART_DATA.ChartNodeData] = []
	for node: _CHART_DATA.ChartNodeData in chart.nodes:
		if node != null and is_finite(node.time_sec):
			sorted_nodes.append(node)
	sorted_nodes.sort_custom(func(a: _CHART_DATA.ChartNodeData, b: _CHART_DATA.ChartNodeData) -> bool:
		if a.time_sec != b.time_sec:
			return a.time_sec < b.time_sec
		if a.id != b.id:
			return a.id < b.id
		return a.direction < b.direction
	)

	var duration: float = total_duration_sec
	if duration <= 0.001:
		duration = 22.0
		for node: _CHART_DATA.ChartNodeData in sorted_nodes:
			duration = maxf(duration, node.time_sec + 4.5)
	_total_duration_sec = maxf(duration, 0.001)
	_progress = clampf(_song_time_sec / _total_duration_sec, 0.0, 1.0)

	var raw_points: Array[Dictionary] = []
	var lane_y: float = 0.0
	var prev_time: float = 0.0
	raw_points.append({
		"time_sec": 0.0,
		"lane_y": lane_y,
		"kind": "start",
	})

	_node_markers.clear()
	for node: _CHART_DATA.ChartNodeData in sorted_nodes:
		var node_time: float = clampf(node.time_sec, 0.0, _total_duration_sec)
		var gap: float = node_time - prev_time
		if gap > 0.25:
			var bend_span: float = minf(gap * 0.35, 0.55)
			var pre_time: float = maxf(prev_time + 0.02, node_time - bend_span)
			if pre_time > prev_time + 0.01 and pre_time < node_time - 0.01:
				raw_points.append({
					"time_sec": pre_time,
					"lane_y": lane_y,
					"kind": "bend_start",
				})

		var step: float = -1.0 if node.direction == "left" else 1.0
		lane_y += step
		raw_points.append({
			"time_sec": node_time,
			"lane_y": lane_y,
			"kind": "node",
			"node_id": node.id,
			"direction": node.direction,
			"target_slot": node.target_slot,
		})
		prev_time = node_time

	if _total_duration_sec > prev_time or raw_points.size() < 2:
		raw_points.append({
			"time_sec": _total_duration_sec,
			"lane_y": lane_y,
			"kind": "end",
		})
	_hazard_segments.clear()
	for segment: _CHART_DATA.TrackSegmentData in chart.segments:
		if segment == null or not is_finite(segment.start_sec) or not is_finite(segment.end_sec):
			continue
		var seg_type: String = _normalize_segment_type(segment.track_type)
		if seg_type != "cliff" and seg_type != "repair":
			continue
		var start_sec: float = clampf(segment.start_sec, 0.0, _total_duration_sec)
		var end_sec: float = clampf(segment.end_sec, 0.0, _total_duration_sec)
		if end_sec <= start_sec:
			continue
		_hazard_segments.append({
			"type": seg_type,
			"start_sec": start_sec,
			"end_sec": end_sec,
			"start_ratio": start_sec / _total_duration_sec,
			"end_ratio": end_sec / _total_duration_sec,
		})
		_insert_raw_waypoint(raw_points, start_sec)
		_insert_raw_waypoint(raw_points, end_sec)

	# Normalize coordinates into the blue frame's safe interior margins.
	var min_y: float = INF
	var max_y: float = -INF
	for entry: Dictionary in raw_points:
		var y_val: float = float(entry["lane_y"])
		min_y = minf(min_y, y_val)
		max_y = maxf(max_y, y_val)

	var y_span: float = max_y - min_y
	var target_min_y: float = SAFE_MIN_Y
	var target_max_y: float = SAFE_MAX_Y
	if y_span < 0.001:
		target_min_y = (SAFE_MIN_Y + SAFE_MAX_Y) * 0.5
		target_max_y = target_min_y
	elif y_span <= 1.2:
		target_min_y = 0.31
		target_max_y = 0.56
	elif y_span <= 2.2:
		target_min_y = 0.25
		target_max_y = 0.62

	_route_points.clear()
	_route_ratios = PackedFloat64Array()
	for i: int in range(raw_points.size()):
		var entry: Dictionary = raw_points[i]
		var time_sec: float = float(entry["time_sec"])
		var ratio: float = clampf(time_sec / _total_duration_sec, 0.0, 1.0)
		var norm_x: float = lerpf(SAFE_MIN_X, SAFE_MAX_X, ratio)
		var norm_y: float = target_min_y
		if y_span >= 0.001:
			var y_t: float = (float(entry["lane_y"]) - min_y) / y_span
			norm_y = lerpf(target_min_y, target_max_y, y_t)
		var norm_pos: Vector2 = Vector2(norm_x, norm_y)
		_route_points.append(norm_pos)
		_route_ratios.append(ratio)

		if String(entry.get("kind", "")) == "node":
			_node_markers.append({
				"route_index": i,
				"norm_pos": norm_pos,
				"time_sec": time_sec,
				"ratio": ratio,
				"direction": String(entry.get("direction", "left")),
				"target_slot": int(entry.get("target_slot", 1)),
				"node_id": String(entry.get("node_id", "")),
			})

	_has_chart_route = _route_points.size() >= 2
	if not _has_chart_route:
		_reset_to_default_route()
	_update_marker_cache()
	queue_redraw()


func sync_timeline(
	song_time_sec: float,
	total_duration_sec: float,
	lever_state: String = "center",
	hazard_state: String = "normal"
) -> void:
	_song_time_sec = maxf(song_time_sec, 0.0)
	if total_duration_sec > 0.001 and total_duration_sec != _total_duration_sec and _chart != null:
		configure_from_chart(_chart, total_duration_sec)
	elif total_duration_sec > 0.001:
		_total_duration_sec = total_duration_sec
	_lever_state = lever_state if lever_state == "left" or lever_state == "right" else "center"
	_hazard_state = hazard_state
	_progress = clampf(_song_time_sec / maxf(_total_duration_sec, 0.001), 0.0, 1.0)
	_update_marker_cache()
	queue_redraw()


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
	_progress = 0.0
	_song_time_sec = 0.0
	_lever_state = "center"
	_hazard_state = "normal"
	_update_marker_cache()
	queue_redraw()


func _reset_to_default_route() -> void:
	_has_chart_route = false
	_route_points.clear()
	_node_markers.clear()
	_hazard_segments.clear()
	for pt: Vector2 in ROUTE_POINTS:
		_route_points.append(pt)

	var total_len: float = 0.0
	var cumulative: Array[float] = [0.0]
	for i: int in range(1, _route_points.size()):
		total_len += _route_points[i - 1].distance_to(_route_points[i])
		cumulative.append(total_len)

	_route_ratios = PackedFloat64Array()
	for dist: float in cumulative:
		_route_ratios.append(dist / maxf(total_len, 0.0001))
	_update_marker_cache()


func _insert_raw_waypoint(raw_points: Array[Dictionary], target_sec: float) -> void:
	for entry: Dictionary in raw_points:
		if absf(float(entry["time_sec"]) - target_sec) <= 0.015:
			return
	for i: int in range(1, raw_points.size()):
		var prev: Dictionary = raw_points[i - 1]
		var curr: Dictionary = raw_points[i]
		var t0: float = float(prev["time_sec"])
		var t1: float = float(curr["time_sec"])
		if target_sec > t0 and target_sec < t1:
			var frac: float = (target_sec - t0) / maxf(t1 - t0, 0.0001)
			var interp_y: float = lerpf(float(prev["lane_y"]), float(curr["lane_y"]), frac)
			raw_points.insert(i, {
				"time_sec": target_sec,
				"lane_y": interp_y,
				"kind": "segment_bound",
			})
			return


func _update_marker_cache() -> void:
	if _route_points.is_empty():
		_cached_marker_norm = Vector2(0.5, 0.45)
		_cached_marker_tangent = Vector2.RIGHT
		return
	if _route_points.size() == 1:
		_cached_marker_norm = _route_points[0]
		_cached_marker_tangent = Vector2.RIGHT
		return

	var sampled: Dictionary = _sample_route_at_ratio(_progress)
	_cached_marker_norm = sampled["pos"]
	_cached_marker_tangent = sampled["tangent"]


func _sample_route_at_ratio(ratio: float) -> Dictionary:
	var r: float = clampf(ratio, 0.0, 1.0)
	var count: int = _route_points.size()
	if count == 0:
		return {"pos": Vector2(0.5, 0.45), "tangent": Vector2.RIGHT, "segment_index": 0}
	if count == 1:
		return {"pos": _route_points[0], "tangent": Vector2.RIGHT, "segment_index": 0}

	for i: int in range(1, count):
		var r0: float = _route_ratios[i - 1]
		var r1: float = _route_ratios[i]
		# At a shared timestamp the train has reached the last point in that group.
		if r < r1 or i == count - 1:
			var frac: float = clampf((r - r0) / (r1 - r0), 0.0, 1.0) if r1 > r0 else 1.0
			var p0: Vector2 = _route_points[i - 1]
			var p1: Vector2 = _route_points[i]
			var delta_v: Vector2 = p1 - p0
			var tangent: Vector2 = delta_v.normalized() if delta_v.length_squared() > 0.000001 else Vector2.RIGHT
			return {
				"pos": p0.lerp(p1, frac),
				"tangent": tangent,
				"segment_index": i - 1,
			}
	return {"pos": _route_points[count - 1], "tangent": Vector2.RIGHT, "segment_index": count - 2}


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var bounds: Rect2 = Rect2(Vector2.ZERO, size)
	if _frame_tex != null:
		draw_texture_rect(_frame_tex, bounds, false)
	else:
		draw_rect(bounds.grow(-3.0), Color("#102435"))
		draw_rect(bounds.grow(-3.0), Color("#436273"), false, 2.0, true)

	_draw_radar_grid()

	if _route_points.size() < 2:
		_draw_footer_label()
		return

	var points: PackedVector2Array = PackedVector2Array()
	for norm_pt: Vector2 in _route_points:
		points.append(norm_pt * size)

	# Base untraveled route track.
	draw_polyline(points, Color(ROUTE_COLOR, 0.35), 7.0, true)
	draw_polyline(points, ROUTE_COLOR, 3.5, true)

	# Highlight cliff / repair hazard segments along the route.
	_draw_hazard_segments()

	# Traveled route polyline up to current train position.
	var traveled_pts: PackedVector2Array = _build_traveled_polyline(points)
	if traveled_pts.size() >= 2:
		draw_polyline(traveled_pts, Color(TRAVELED_COLOR, 0.25), 7.5, true)
		draw_polyline(traveled_pts, TRAVELED_COLOR, 3.8, true)

	# Terminal and node markers.
	_draw_station(points[0], true, 4.5, TRAVELED_COLOR)
	_draw_station(points[points.size() - 1], _progress >= 0.999, 4.5, TRAVELED_COLOR if _progress >= 0.999 else ROUTE_COLOR)

	if _has_chart_route:
		_draw_chart_node_markers()
	else:
		for i: int in range(1, points.size() - 1):
			var reached: bool = _progress >= _route_ratios[i]
			_draw_station(points[i], reached, 5.0, TRAVELED_COLOR if reached else ROUTE_COLOR)

	# Train real-time tracker marker with glow ring, direction pointer & hazard flash.
	_draw_train_marker()
	_draw_footer_label()


func _draw_radar_grid() -> void:
	var grid_color: Color = Color(0.36, 0.62, 0.78, 0.10)
	var x_left: float = size.x * 0.10
	var x_right: float = size.x * 0.90
	var y_top: float = size.y * 0.16
	var y_bottom: float = size.y * 0.72
	for row: int in range(3):
		var y: float = lerpf(y_top, y_bottom, float(row) / 2.0)
		draw_line(Vector2(x_left, y), Vector2(x_right, y), grid_color, 1.0, true)
	for col: int in range(4):
		var x: float = lerpf(x_left, x_right, float(col) / 3.0)
		draw_line(Vector2(x, y_top), Vector2(x, y_bottom), grid_color, 1.0, true)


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
	var pulse: float = 0.68 + 0.32 * sin(_song_time_sec * 10.0)
	for seg: Dictionary in _hazard_segments:
		var seg_type: String = String(seg["type"])
		var r_start: float = float(seg["start_ratio"])
		var r_end: float = float(seg["end_ratio"])
		var seg_pts: PackedVector2Array = _slice_polyline_by_ratio(r_start, r_end)
		if seg_pts.size() < 2:
			continue
		var base_col: Color = CLIFF_COLOR if seg_type == "cliff" else REPAIR_COLOR
		var glow_col: Color = Color(base_col, 0.34 * pulse)
		draw_polyline(seg_pts, glow_col, 9.0, true)
		for i: int in range(1, seg_pts.size()):
			if seg_pts[i - 1] != seg_pts[i]:
				draw_dashed_line(seg_pts[i - 1], seg_pts[i], Color(base_col, 0.95), 3.2, 5.0)
		# Small warning dots at segment endpoints.
		for end_pt: Vector2 in [seg_pts[0], seg_pts[seg_pts.size() - 1]]:
			draw_circle(end_pt, 3.2, base_col, true, -1.0, true)


func _slice_polyline_by_ratio(r_start: float, r_end: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var s: float = clampf(r_start, 0.0, 1.0)
	var e: float = clampf(r_end, s, 1.0)
	var start_sample: Dictionary = _sample_route_at_ratio(s)
	pts.append(Vector2(start_sample["pos"]) * size)
	for i: int in range(_route_points.size()):
		var r: float = _route_ratios[i]
		if r > s and r < e:
			pts.append(_route_points[i] * size)
	var end_sample: Dictionary = _sample_route_at_ratio(e)
	var end_pos: Vector2 = Vector2(end_sample["pos"]) * size
	if pts[pts.size() - 1].distance_squared_to(end_pos) > 0.25:
		pts.append(end_pos)
	return pts


func _draw_chart_node_markers() -> void:
	for marker_info: Dictionary in _node_markers:
		var ratio: float = float(marker_info["ratio"])
		var time_sec: float = float(marker_info["time_sec"])
		var direction: String = String(marker_info["direction"])
		var pos: Vector2 = Vector2(marker_info["norm_pos"]) * size
		var dir_color: Color = LEFT_NODE_COLOR if direction == "left" else RIGHT_NODE_COLOR

		var dt: float = time_sec - _song_time_sec
		var is_passed: bool = _progress > ratio + 0.004
		var is_current: bool = not is_passed and dt <= 2.0 and dt >= -0.2

		if is_current:
			var pulse: float = 0.65 + 0.35 * sin(_song_time_sec * 12.0)
			draw_circle(pos, 8.5 + pulse * 2.0, Color(dir_color, 0.28 * pulse), true, -1.0, true)
			draw_arc(pos, 7.2, 0.0, TAU, 16, dir_color, 1.6, true)
			_draw_station(pos, true, 5.2, dir_color)
		elif is_passed:
			_draw_station(pos, true, 4.6, TRAVELED_COLOR)
		else:
			_draw_station(pos, false, 4.4, Color(dir_color, 0.62))

		# Tiny directional indicator tick (up for left, down for right).
		var tick_dir: float = -1.0 if direction == "left" else 1.0
		var tick_base: Vector2 = pos + Vector2(0.0, tick_dir * 6.8)
		var tick_tip: Vector2 = pos + Vector2(0.0, tick_dir * 10.2)
		var tick_alpha: float = 0.95 if is_current else (0.55 if is_passed else 0.45)
		draw_line(tick_base, tick_tip, Color(dir_color, tick_alpha), 1.6, true)


func _draw_train_marker() -> void:
	var marker: Vector2 = _cached_marker_norm * size
	var is_hazard: bool = _hazard_state == "cliff_fall" or _hazard_state == "blackout" or _hazard_state == "recover"
	var flash: float = 0.5 + 0.5 * sin(_song_time_sec * (24.0 if is_hazard else 7.0))

	var ring_color: Color = TRAVELED_COLOR
	if is_hazard:
		ring_color = CLIFF_COLOR.lerp(REPAIR_COLOR, flash)
	elif _lever_state == "left":
		ring_color = LEFT_NODE_COLOR
	elif _lever_state == "right":
		ring_color = RIGHT_NODE_COLOR

	# Outer luminous aura + crisp pulse ring.
	var outer_radius: float = 12.0 + flash * (4.5 if is_hazard else 2.4)
	draw_circle(marker, outer_radius, Color(ring_color, 0.28 if is_hazard else 0.18), true, -1.0, true)
	draw_arc(marker, 9.8 + flash * 1.6, 0.0, TAU, 24, Color(ring_color, 0.85 if is_hazard else 0.65), 1.8, true)

	# Directional heading chevron aligned with route tangent (+ slight lever lean).
	var screen_tangent: Vector2 = Vector2(_cached_marker_tangent.x * size.x, _cached_marker_tangent.y * size.y)
	if screen_tangent.length_squared() < 0.0001:
		screen_tangent = Vector2.RIGHT
	else:
		screen_tangent = screen_tangent.normalized()
	if _lever_state == "left":
		screen_tangent = screen_tangent.rotated(-0.28)
	elif _lever_state == "right":
		screen_tangent = screen_tangent.rotated(0.28)
	var perp: Vector2 = Vector2(-screen_tangent.y, screen_tangent.x)
	var chevron_tip: Vector2 = marker + screen_tangent * 15.0
	var chevron_left: Vector2 = marker + screen_tangent * 9.5 + perp * 4.2
	var chevron_right: Vector2 = marker + screen_tangent * 9.5 - perp * 4.2
	draw_colored_polygon(PackedVector2Array([chevron_tip, chevron_left, chevron_right]), Color(ring_color, 0.95))

	# Draw marker sprite texture (or vector fallback).
	if _marker_tex != null:
		var marker_size: Vector2 = Vector2(21.0, 21.0)
		var modulate_col: Color = Color(1.0, 0.52, 0.45, 1.0) if (is_hazard and flash > 0.45) else Color.WHITE
		draw_texture_rect(_marker_tex, Rect2(marker - marker_size * 0.5, marker_size), false, modulate_col)
	else:
		draw_circle(marker, 7.6, Color("#13354b"), true, -1.0, true)
		draw_circle(marker, 5.2, ring_color if is_hazard else Color("#f5ffff"), true, -1.0, true)


func _draw_station(center: Vector2, reached: bool, radius: float = 5.5, fill_color: Color = TRAVELED_COLOR) -> void:
	draw_circle(center, radius, fill_color if reached else Color(fill_color, 0.72), true, -1.0, true)
	draw_circle(center, radius * 0.45, Color("#102435"), true, -1.0, true)


func _draw_footer_label() -> void:
	var font: Font = get_theme_default_font()
	if font == null:
		return
	var is_hazard: bool = _hazard_state == "cliff_fall" or _hazard_state == "blackout"
	var label: String = "警示 · 掉崖" if is_hazard else "地图追踪"
	var label_color: Color = CLIFF_COLOR if is_hazard else Color("#e3f4f9")
	var text_width: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15).x
	var baseline: Vector2 = Vector2((size.x - text_width) * 0.5, size.y * 0.86)
	draw_string(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, label_color)


static func _normalize_segment_type(raw_type: Variant) -> String:
	var text: String = String(raw_type).strip_edges().to_lower()
	match text:
		"cliff", "cliff_fall", "hazard", "broken", "gap":
			return "cliff"
		"repair", "bridge", "recover", "patch", "mend":
			return "repair"
		"left", "left_turn":
			return "left_turn"
		"right", "right_turn":
			return "right_turn"
		_:
			return "straight"


static func _load_tex(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var r: Resource = load(res_path)
		if r is Texture2D:
			return r
	var global_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(global_path):
		var img: Image = Image.load_from_file(global_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null

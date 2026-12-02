class_name TrackStitchLayer
extends Node2D

const _PERSPECTIVE_MATH = preload("res://scripts/core/perspective_math.gd")

const PIECE_STRAIGHT: String = "straight"
const PIECE_Y_FULL: String = "y_full"
const PIECE_Y_LEFT: String = "y_left"
const PIECE_Y_RIGHT: String = "y_right"

const VIEW_LEAD_SEC: float = 2.0
const SEAM_AHEAD_SEC: float = 0.15 # Measured from the close of the input window.
const FLY_IN_DURATION_SEC: float = 0.12
const TURN_DURATION_SEC: float = 0.58
const TURN_SETTLE_SEC: float = 0.02
const LOCK_FLASH_DURATION_SEC: float = 0.30
const BRANCH_OFFSET: float = 0.88
const NOSE_LATERAL_PX_PER_UNIT: float = 115.0
const MAX_VISIBLE_Z: float = 1.75

const BED_COLOR: Color = Color("#182530", 0.94)
const BED_EDGE_COLOR: Color = Color("#345063", 0.90)
const SLEEPER_COLOR: Color = Color("#4a4339", 0.92)
const RAIL_SHADOW_COLOR: Color = Color("#0c141c", 0.95)
const RAIL_STEEL_COLOR: Color = Color("#9cc2d4", 0.98)
const RAIL_SPECULAR_COLOR: Color = Color("#e0f6ff", 0.85)
const SEAM_GLOW_COLOR: Color = Color("#62f7d4")
const VOID_CUT_COLOR: Color = Color("#060a10", 0.88)

var train_nose_contact_anchor: Vector2 = Vector2(695.0, 405.0)
var perspective_config := _PERSPECTIVE_MATH.PerspectiveConfig.new()

var _song_time_sec: float = 0.0
var _stitched_segments: Array[Dictionary] = []
var _flying_pieces: Array[Dictionary] = []
var _lock_landed_at: float = -INF
var _lock_flash_sec: float = 0.0
var _lock_flash_x: float = 0.0


static func get_seam_lead(transit_sec: float) -> float:
	return minf(SEAM_AHEAD_SEC, transit_sec * 0.5)


func reset_state(initial_end_sec: float = 4.68) -> void:
	_song_time_sec = 0.0
	_flying_pieces.clear()
	_lock_landed_at = -INF
	_stitched_segments = [
		{
			"id": "initial_straight",
			"piece_type": PIECE_STRAIGHT,
			"start_sec": -2.5,
			"end_sec": initial_end_sec,
			"start_x": 0.0,
			"end_x": 0.0,
			"curve_duration": 0.0,
			"branch_offset": 0.0,
		}
	]
	queue_redraw()


func _latest_frontier() -> Dictionary:
	var stitched: Dictionary = _stitched_segments.back()
	if not _flying_pieces.is_empty():
		var flying: Dictionary = _flying_pieces.back()
		if float(flying["end_sec"]) >= float(stitched["end_sec"]):
			return flying
	return stitched


func ensure_recovery_bridge(to_sec: float) -> void:
	var frontier := _latest_frontier()
	var start_sec: float = frontier["end_sec"]
	if to_sec <= start_sec:
		return
	var start_x: float = frontier["end_x"]
	_stitched_segments.append({
		"id": "",
		"piece_type": PIECE_STRAIGHT,
		"start_sec": start_sec,
		"end_sec": to_sec,
		"start_x": start_x,
		"end_x": start_x,
		"curve_duration": 0.0,
		"branch_offset": 0.0,
	})
	_sort_segments()
	queue_redraw()


func trigger_piece_fly_in(
	piece_id: String,
	piece_type: String,
	start_pos: Vector2,
	input_sec: float,
	stitch_start_sec: float,
	stitch_end_sec: float,
	next_window_open_sec: float,
	chosen_direction: String = "center"
) -> void:
	var normalized: String = normalize_piece_type(piece_type)
	for existing: Dictionary in _flying_pieces:
		if String(existing.get("id", "")) == piece_id:
			return
	for seg: Dictionary in _stitched_segments:
		if String(seg.get("id", "")) == piece_id:
			return

	var frontier := _latest_frontier()
	var start_x: float = float(frontier["end_x"])
	if float(frontier["end_sec"]) > stitch_start_sec:
		# A live window adjustment can move a seam within the preceding straight exit.
		frontier["end_sec"] = stitch_start_sec
	else:
		ensure_recovery_bridge(stitch_start_sec)

	var remaining_sec := next_window_open_sec - stitch_start_sec
	var settle_sec := minf(TURN_SETTLE_SEC, remaining_sec * 0.15)
	var curve_duration := minf(TURN_DURATION_SEC, remaining_sec - settle_sec) if normalized != PIECE_STRAIGHT else 0.0
	var branch_offset := BRANCH_OFFSET * curve_duration / TURN_DURATION_SEC
	var effective_dir: String = _effective_branch_direction(normalized, chosen_direction)
	var end_x: float = start_x
	if effective_dir == "left":
		end_x = start_x - branch_offset
	elif effective_dir == "right":
		end_x = start_x + branch_offset

	var fly_duration := minf(FLY_IN_DURATION_SEC, (stitch_start_sec - input_sec) * 0.8)
	_flying_pieces.append({
		"id": piece_id,
		"piece_type": normalized,
		"start_pos": start_pos,
		"start_sec": stitch_start_sec,
		"end_sec": stitch_end_sec,
		"start_x": start_x,
		"end_x": end_x,
		"curve_duration": curve_duration,
		"branch_offset": branch_offset,
		"launch_sec": input_sec,
		"land_sec": input_sec + fly_duration,
	})
	queue_redraw()


static func _effective_branch_direction(piece_type: String, chosen_direction: String) -> String:
	match piece_type:
		PIECE_Y_LEFT:
			return "left"
		PIECE_Y_RIGHT:
			return "right"
		PIECE_Y_FULL:
			return "left" if chosen_direction == "left" else "right"
		_:
			return "center"


func has_active_fly_in() -> bool:
	return not _flying_pieces.is_empty()


func get_stitched_count() -> int:
	return _stitched_segments.size()


func get_train_world_x(t_sec: float = -1.0) -> float:
	var query_t: float = _song_time_sec if t_sec < 0.0 else t_sec
	return _sample_train_world_x(query_t)


func get_train_curve_angle() -> float:
	var seg := _segment_at(_song_time_sec)
	if seg.is_empty():
		return 0.0
	var duration: float = seg["curve_duration"]
	var elapsed := _song_time_sec - float(seg["start_sec"])
	if elapsed <= 0.0 or elapsed >= duration:
		return 0.0
	var u := elapsed / duration
	var slope := (float(seg["end_x"]) - float(seg["start_x"])) * 6.0 * u * (1.0 - u) / duration
	# Measure the projected tangent relative to the straight-track heading of the sprite.
	const SAMPLE_SEC: float = 0.001
	var nose: Vector2 = _sample_frame(1.0)["center"]
	var ahead: Vector2 = _sample_frame(_time_to_z(_song_time_sec + SAMPLE_SEC))["center"]
	var straight := (ahead - nose) / SAMPLE_SEC
	return straight.angle_to(straight + Vector2(slope * NOSE_LATERAL_PX_PER_UNIT, 0.0))


func _segment_at(t_sec: float) -> Dictionary:
	for seg: Dictionary in _stitched_segments:
		if t_sec >= float(seg["start_sec"]) and t_sec < float(seg["end_sec"]):
			return seg
	return {}


static func _sample_branch_x(t_sec: float, start_sec: float, duration: float, start_x: float, offset: float) -> float:
	if duration <= 0.0:
		return start_x
	var u := clampf((t_sec - start_sec) / duration, 0.0, 1.0)
	return start_x + offset * u * u * (3.0 - 2.0 * u)


func _sample_train_world_x(t_sec: float) -> float:
	if _stitched_segments.is_empty():
		return 0.0
	var last_x: float = 0.0
	for seg: Dictionary in _stitched_segments:
		var s0: float = float(seg.get("start_sec", 0.0))
		var s1: float = float(seg.get("end_sec", 0.0))
		var sx: float = float(seg.get("start_x", 0.0))
		var ex: float = float(seg.get("end_x", sx))
		if t_sec < s0:
			return last_x
		if t_sec <= s1:
			return _sample_branch_x(t_sec, s0, float(seg["curve_duration"]), sx, ex - sx)
		last_x = ex
	return last_x


func sync_timeline(song_time_sec: float) -> void:
	_song_time_sec = maxf(song_time_sec, 0.0)
	if not _flying_pieces.is_empty():
		var still_flying: Array[Dictionary] = []
		for item: Dictionary in _flying_pieces:
			if _song_time_sec >= float(item["land_sec"]):
				_commit_piece(item)
			else:
				still_flying.append(item)
		_flying_pieces = still_flying
	queue_redraw()


func _commit_piece(item: Dictionary) -> void:
	_stitched_segments.append(item)
	_sort_segments()
	_lock_landed_at = item["land_sec"]
	_lock_flash_sec = item["start_sec"]
	_lock_flash_x = item["start_x"]


func _sort_segments() -> void:
	_stitched_segments.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("start_sec", 0.0)) < float(b.get("start_sec", 0.0)))


static func normalize_piece_type(raw: String) -> String:
	match raw.strip_edges().to_lower():
		PIECE_Y_FULL, "y", "full_y":
			return PIECE_Y_FULL
		PIECE_Y_LEFT, "y_left_half", "left_y":
			return PIECE_Y_LEFT
		PIECE_Y_RIGHT, "y_right_half", "right_y":
			return PIECE_Y_RIGHT
		_:
			return PIECE_STRAIGHT


func _time_to_z(t_sec: float) -> float:
	if perspective_config != null:
		return perspective_config.event_depth(t_sec, _song_time_sec, VIEW_LEAD_SEC)
	return 1.0 - (t_sec - _song_time_sec) / VIEW_LEAD_SEC


func _z_to_time(z: float) -> float:
	var scroll_multiplier := perspective_config.scroll_multiplier() if perspective_config != null else 1.0
	return _song_time_sec + (1.0 - z) * VIEW_LEAD_SEC / scroll_multiplier


func _sample_frame(z: float, rel_world_x: float = 0.0) -> Dictionary:
	# 支持 z 从 0.0(前景底部) 一直延伸到 MAX_VISIBLE_Z(车体后方顶部)，让已走过的轨道自然从车下向后滑出
	var clamped_z := clampf(z, 0.0, MAX_VISIBLE_Z)
	var depth_t := 1.0 - clamped_z
	var raw_center := train_nose_contact_anchor.lerp(Vector2(470.0, 959.0), depth_t)
	var center := raw_center
	if perspective_config != null:
		center = perspective_config.project_art_point(raw_center, train_nose_contact_anchor)
	var base_half_w := maxf(24.0, lerpf(52.0, 108.0, depth_t))
	if perspective_config != null:
		base_half_w *= perspective_config.width_multiplier(clampf(depth_t, 0.0, 1.0))
	var lateral_px_per_unit := maxf(68.0, NOSE_LATERAL_PX_PER_UNIT + 140.0 * depth_t)
	center.x += rel_world_x * lateral_px_per_unit
	return {
		"center": center,
		"half_w": base_half_w,
		"scale": clampf(base_half_w / 100.0, 0.35, 1.25),
	}


func _draw() -> void:
	var cam_x := _sample_train_world_x(_song_time_sec)

	# 1. 绘制所有已拼接轨道段（包括正在车下行驶和刚驶过车尾的段落，绝不凭空消失或回溯）
	var furthest_end_sec: float = -INF
	var furthest_end_x: float = 0.0
	for seg: Dictionary in _stitched_segments:
		var start_sec: float = float(seg.get("start_sec", 0.0))
		var end_sec: float = float(seg.get("end_sec", 0.0))
		if end_sec >= furthest_end_sec:
			furthest_end_sec = end_sec
			furthest_end_x = float(seg.get("end_x", 0.0))
		var z_near: float = _time_to_z(start_sec)
		var z_far: float = _time_to_z(end_sec)
		if z_far > MAX_VISIBLE_Z or z_near < -0.02:
			continue
		var vis_near := clampf(z_near, 0.0, MAX_VISIBLE_Z)
		var vis_far := clampf(z_far, 0.0, MAX_VISIBLE_Z)
		if vis_near <= vis_far + 0.002:
			continue
		_draw_piece_span(seg, cam_x, vis_far, vis_near)

	# 2. 最前端待拼接断口提示（当还没有飞入中的轨道接在后面时显示）
	if is_finite(furthest_end_sec) and _flying_pieces.is_empty():
		var frontier_z := _time_to_z(furthest_end_sec)
		if frontier_z > 0.02 and frontier_z < 1.05:
			_draw_frontier_dropoff(frontier_z, furthest_end_x - cam_x)

	# 3. 拼轨落位瞬间的青色锁合闪光
	var flash_age := _song_time_sec - _lock_landed_at
	if flash_age >= 0.0 and flash_age < LOCK_FLASH_DURATION_SEC:
		var ratio := 1.0 - flash_age / LOCK_FLASH_DURATION_SEC
		var flash_z := clampf(_time_to_z(_lock_flash_sec), 0.06, 1.15)
		var f := _sample_frame(flash_z, _lock_flash_x - cam_x)
		var c: Vector2 = f["center"]
		var hw: float = float(f["half_w"]) * (1.2 + (1.0 - ratio) * 0.45)
		draw_line(c + Vector2(-hw, 0.0), c + Vector2(hw, 0.0), Color(SEAM_GLOW_COLOR, 0.35 * ratio), 22.0 * ratio, true)
		draw_line(c + Vector2(-hw, 0.0), c + Vector2(hw, 0.0), Color(Color.WHITE, 0.92 * ratio), 4.0, true)

	# 4. 绘制正在从底部选轨槽飞入并放大的轨道块
	for item: Dictionary in _flying_pieces:
		_draw_flying_piece(item, cam_x)


func _draw_piece_span(
	segment: Dictionary,
	cam_x: float,
	vis_z_far: float,
	vis_z_near: float
) -> void:
	var piece_type: String = segment["piece_type"]
	match piece_type:
		PIECE_Y_FULL:
			_draw_y_branch_span(segment, cam_x, vis_z_far, vis_z_near, true, true)
		PIECE_Y_LEFT:
			_draw_y_branch_span(segment, cam_x, vis_z_far, vis_z_near, true, false)
		PIECE_Y_RIGHT:
			_draw_y_branch_span(segment, cam_x, vis_z_far, vis_z_near, false, true)
		_:
			_draw_single_strip(segment, cam_x, 0.0, vis_z_far, vis_z_near)


func _draw_y_branch_span(
	segment: Dictionary,
	cam_x: float,
	vis_z_far: float,
	vis_z_near: float,
	has_left: bool,
	has_right: bool
) -> void:
	var offset: float = segment["branch_offset"]
	if has_left:
		_draw_single_strip(segment, cam_x, -offset, vis_z_far, vis_z_near)
	if has_right:
		_draw_single_strip(segment, cam_x, offset, vis_z_far, vis_z_near)


func _sample_strip_frame(segment: Dictionary, cam_x: float, offset: float, z: float) -> Dictionary:
	var world_x := _sample_branch_x(
		_z_to_time(z), segment["start_sec"], segment["curve_duration"], segment["start_x"], offset
	)
	return _sample_frame(z, world_x - cam_x)


func _draw_single_strip(
	segment: Dictionary,
	cam_x: float,
	offset: float,
	vis_z_far: float,
	vis_z_near: float
) -> void:
	const STEPS: int = 16
	var seg_start_sec: float = segment["start_sec"]
	var seg_end_sec: float = segment["end_sec"]
	var duration: float = segment["curve_duration"]
	var depths: Array[float] = []
	for i in range(STEPS + 1):
		depths.append(lerpf(vis_z_far, vis_z_near, float(i) / STEPS))
	# Sample the short bend at its own resolution, including both tangency points.
	if duration > 0.0:
		for i in range(STEPS + 1):
			var z := _time_to_z(seg_start_sec + duration * float(i) / STEPS)
			if z > vis_z_far and z < vis_z_near:
				depths.append(z)
	if vis_z_far < 1.0 and vis_z_near > 1.0:
		depths.append(1.0)
	depths.sort()
	depths.reverse()

	var left_edge := PackedVector2Array()
	var right_edge := PackedVector2Array()
	var left_rail := PackedVector2Array()
	var right_rail := PackedVector2Array()

	var last_z := INF
	for z in depths:
		if last_z - z < 1e-8:
			continue
		last_z = z
		var frame := _sample_strip_frame(segment, cam_x, offset, z)
		var c: Vector2 = frame["center"]
		var hw: float = float(frame["half_w"])
		left_edge.append(c + Vector2(-hw * 1.18, 0.0))
		right_edge.append(c + Vector2(hw * 1.18, 0.0))
		left_rail.append(c + Vector2(-hw * 0.72, 0.0))
		right_rail.append(c + Vector2(hw * 0.72, 0.0))

	var bed_poly := PackedVector2Array()
	for p: Vector2 in left_edge:
		bed_poly.append(p)
	for i: int in range(right_edge.size() - 1, -1, -1):
		bed_poly.append(right_edge[i])
	draw_colored_polygon(bed_poly, BED_COLOR)

	draw_polyline(left_edge, BED_EDGE_COLOR, 2.5, true)
	draw_polyline(right_edge, BED_EDGE_COLOR, 2.5, true)

	var sleeper_step_sec := 0.16
	var first_idx := ceili(seg_start_sec / sleeper_step_sec)
	var last_idx := floori(seg_end_sec / sleeper_step_sec)
	for idx: int in range(first_idx, last_idx + 1):
		var t_s := float(idx) * sleeper_step_sec
		var z := _time_to_z(t_s)
		if z < vis_z_far or z > vis_z_near:
			continue
		var frame := _sample_strip_frame(segment, cam_x, offset, z)
		var c: Vector2 = frame["center"]
		var hw: float = float(frame["half_w"]) * 1.02
		var thickness := clampf(float(frame["scale"]) * 8.5, 2.0, 9.0)
		draw_line(c + Vector2(-hw, 0.0), c + Vector2(hw, 0.0), SLEEPER_COLOR, thickness, true)

	draw_polyline(left_rail, Color(RAIL_SHADOW_COLOR, 1.0), 7.5, true)
	draw_polyline(right_rail, Color(RAIL_SHADOW_COLOR, 1.0), 7.5, true)
	draw_polyline(left_rail, Color(RAIL_STEEL_COLOR, 1.0), 4.2, true)
	draw_polyline(right_rail, Color(RAIL_STEEL_COLOR, 1.0), 4.2, true)
	draw_polyline(left_rail, Color(RAIL_SPECULAR_COLOR, 0.65), 1.6, true)
	draw_polyline(right_rail, Color(RAIL_SPECULAR_COLOR, 0.65), 1.6, true)


func _draw_frontier_dropoff(frontier_z: float, rel_x: float) -> void:
	var frame := _sample_frame(frontier_z, rel_x)
	var c: Vector2 = frame["center"]
	var hw: float = float(frame["half_w"]) * 1.25
	var pulse := 0.65 + 0.35 * sin(_song_time_sec * 12.0)

	var bot_frame := _sample_frame(maxf(0.0, frontier_z - 0.14), rel_x)
	var bc: Vector2 = bot_frame["center"]
	var bhw: float = float(bot_frame["half_w"]) * 1.35
	draw_polygon(
		PackedVector2Array([
			c + Vector2(-hw, 0.0),
			c + Vector2(hw, 0.0),
			bc + Vector2(bhw, 0.0),
			bc + Vector2(-bhw, 0.0),
		]),
		PackedColorArray([
			Color(VOID_CUT_COLOR, 0.68),
			Color(VOID_CUT_COLOR, 0.68),
			Color(VOID_CUT_COLOR, 0.0),
			Color(VOID_CUT_COLOR, 0.0),
		])
	)
	draw_dashed_line(
		c + Vector2(-hw, 0.0),
		c + Vector2(hw, 0.0),
		Color(SEAM_GLOW_COLOR, 0.78 * pulse),
		3.5,
		10.0
	)


func _draw_flying_piece(item: Dictionary, cam_x: float) -> void:
	var raw_t := clampf(inverse_lerp(float(item["launch_sec"]), float(item["land_sec"]), _song_time_sec), 0.0, 1.0)
	var move_t := 1.0 - pow(1.0 - raw_t, 3.0)
	var overshoot := 1.0 + sin(raw_t * PI) * 0.07
	var scale_val := lerpf(0.24, 1.0, move_t) * overshoot

	var start_sec: float = item["start_sec"]
	var end_sec: float = item["end_sec"]
	var start_x: float = item["start_x"]
	var z_near := clampf(_time_to_z(start_sec), 0.0, 1.0)
	var z_far := clampf(_time_to_z(end_sec), 0.0, z_near)
	var z_mid := (z_near + z_far) * 0.5
	var target_frame := _sample_frame(z_mid, start_x - cam_x)
	var target_pos: Vector2 = target_frame["center"]
	var start_pos: Vector2 = to_local(item.get("start_pos", Vector2(660.0, 860.0)))
	var arc := Vector2(0.0, -sin(raw_t * PI) * 40.0)
	var pos := start_pos.lerp(target_pos, move_t) + arc

	var piece_type: String = String(item.get("piece_type", PIECE_STRAIGHT))
	var half_w := float(target_frame["half_w"]) * scale_val * 1.1
	var half_h := maxf(54.0, absf(_sample_frame(z_far, start_x - cam_x)["center"].y - _sample_frame(z_near, start_x - cam_x)["center"].y) * 0.48) * scale_val
	_draw_piece_card(pos, piece_type, half_w, half_h, clampf(0.58 + 0.42 * move_t, 0.0, 1.0))


func _draw_piece_card(center: Vector2, piece_type: String, half_w: float, half_h: float, alpha: float) -> void:
	var top_w := half_w * 0.68
	var bot_w := half_w * 1.42
	var card := PackedVector2Array([
		center + Vector2(-top_w, -half_h),
		center + Vector2(top_w, -half_h),
		center + Vector2(bot_w, half_h),
		center + Vector2(-bot_w, half_h),
	])
	draw_colored_polygon(card, Color(BED_COLOR, 0.88 * alpha))
	draw_polyline(PackedVector2Array([card[0], card[1], card[2], card[3], card[0]]), Color(SEAM_GLOW_COLOR, 0.92 * alpha), 3.0, true)

	var draw_arm := func(end_offset_x: float) -> void:
		var pts_l := PackedVector2Array()
		var pts_r := PackedVector2Array()
		for i: int in range(9):
			var u := float(i) / 8.0
			var y := lerpf(-half_h * 0.92, half_h * 0.92, u)
			var w := lerpf(top_w * 0.48, bot_w * 0.32, u)
			var cx := end_offset_x * smoothstep(0.18, 0.90, u)
			pts_l.append(center + Vector2(cx - w, y))
			pts_r.append(center + Vector2(cx + w, y))
		draw_polyline(pts_l, Color(RAIL_STEEL_COLOR, alpha), maxf(2.0, 4.5 * (half_w / 100.0)), true)
		draw_polyline(pts_r, Color(RAIL_STEEL_COLOR, alpha), maxf(2.0, 4.5 * (half_w / 100.0)), true)
		draw_polyline(pts_l, Color(RAIL_SPECULAR_COLOR, 0.75 * alpha), 1.5, true)
		draw_polyline(pts_r, Color(RAIL_SPECULAR_COLOR, 0.75 * alpha), 1.5, true)

	match piece_type:
		PIECE_Y_FULL:
			draw_arm.call(-bot_w * 0.64)
			draw_arm.call(bot_w * 0.64)
		PIECE_Y_LEFT:
			draw_arm.call(-bot_w * 0.64)
		PIECE_Y_RIGHT:
			draw_arm.call(bot_w * 0.64)
		_:
			draw_arm.call(0.0)

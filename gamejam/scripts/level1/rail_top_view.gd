extends Control

signal ground_selected(point: Vector3)
signal point_activated(point: Vector3, where: Vector2)
var event_points: Array[Dictionary] = []
var puzzle_hint: Dictionary = {}
const Rail = preload("res://scripts/data/rail_sequence.gd")
const GROUND = preload("res://assets/sprites/bg/bg_ground_tile_3d.png")
const MAP_FONT: Font = preload("res://assets/fonts/KeinanMaruPopJP.ttf")
const B1Art = preload("res://scripts/level1/b1_art.gd")

var corridor_source: RefCounted
var choices := {}
var sections: Array[Dictionary] = []
var route: Array[Dictionary] = []
var gaps: Dictionary = {}
var cursor := Vector3.ZERO
var duration := 1.0
var speed_mps := Rail.SPEED
var _zoom_span := 0.0
var _zoom_offset := 0.0
var editor := false
var full_map := false
var selected := ""
var use_psd_minimap := false


func _draw() -> void:
	if use_psd_minimap:
		pass
	elif mouse_filter == MOUSE_FILTER_IGNORE:
		var unit := size / Vector2(142.0, 122.0)
		var t71 := B1Art.tex("orig71")
		var t69 := B1Art.tex("orig69")
		var t68 := B1Art.tex("orig68")
		if t71 != null or t69 != null or t68 != null:
			if t71 != null:
				draw_texture_rect(t71, Rect2(Vector2(5, 11) * unit, Vector2(130, 105) * unit), false)
			if t69 != null:
				draw_texture_rect(t69, Rect2(Vector2(-24, -26) * unit, Vector2(199, 181) * unit), false, Color(1, 1, 1, 0.42))
			if t68 != null:
				draw_texture_rect(t68, Rect2(Vector2(5, 4) * unit, Vector2(132, 113) * unit), false)
		else:
			draw_texture_rect(preload("res://assets/paint/A35.png"), Rect2(Vector2.ZERO, size), false)
			draw_texture_rect(preload("res://assets/paint/A38.png"), Rect2(Vector2.ZERO, size), false)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#111d29"))
	var depth := _depth()
	var scale := _world_scale(depth.y - depth.x)
	var ground_width := minf(size.x, 24.0 * scale)
	var ground := Rect2((size.x - ground_width) * 0.5, 10.0, ground_width, size.y - 20.0)
	if mouse_filter != MOUSE_FILTER_IGNORE: draw_texture_rect(GROUND, ground, true, Color("#a3b8c5"))
	var drawn_gap_bands: Dictionary = {}
	for section: Dictionary in sections:
		var start := int(section.start) * Rail.STEP
		var end := Rail.section_end(section)
		var a := maxf(start, depth.x)
		var b := minf(end, depth.y)
		if b <= a:
			continue
		var id := Rail.section_id(section)
		var is_gap := gaps.has(id)
		if is_gap:
			if corridor_source != null and not editor:
				continue
			var band_key := "%d:%d" % [int(section.start), int(section.end)]
			if not drawn_gap_bands.has(band_key):
				drawn_gap_bands[band_key] = true
				var cut_start := _point(Vector3(0, 0, -a * speed_mps), depth, scale)
				var cut_end := _point(Vector3(0, 0, -b * speed_mps), depth, scale)
				var band_top := minf(cut_start.y, cut_end.y)
				var band_h := absf(cut_end.y - cut_start.y)
				draw_rect(Rect2(ground.position.x, band_top, ground.size.x, band_h), Color(0.03, 0.05, 0.08, 0.88))
				# 绘制断崖双侧断口警戒线与断口斜纹标记
				var edge_col := Color("#e86c58")
				draw_dashed_line(Vector2(ground.position.x, cut_start.y), Vector2(ground.end.x, cut_start.y), edge_col, 2.0, 4.0)
				draw_dashed_line(Vector2(ground.position.x, cut_end.y), Vector2(ground.end.x, cut_end.y), edge_col, 2.0, 4.0)
				var x_step := maxf(10.0, ground.size.x / 6.0)
				var hatch_x := ground.position.x + x_step * 0.5
				while hatch_x < ground.end.x - 4.0:
					draw_line(
						Vector2(hatch_x - 3.0, band_top + 2.0),
						Vector2(hatch_x + 3.0, band_top + minf(band_h - 2.0, 8.0)),
						Color(0.91, 0.42, 0.35, 0.35), 1.2, true)
					hatch_x += x_step
			# 在断崖入口与出口画明显断口端帽，但轨道主体完全留空不绘制
			var entry_pt := _point(Rail.rail_point(section, a, speed_mps), depth, scale)
			var exit_pt := _point(Rail.rail_point(section, b, speed_mps), depth, scale)
			var cap_w := maxf(4.5, minf(scale * 1.1, 10.0))
			draw_line(entry_pt + Vector2(-cap_w, 0.0), entry_pt + Vector2(cap_w, 0.0), Color("#ff7e67"), 2.4, true)
			draw_line(exit_pt + Vector2(-cap_w, 0.0), exit_pt + Vector2(cap_w, 0.0), Color("#ff7e67"), 2.4, true)
			continue
		var color := Color("#b2d0dd") if route.has(section) else Color("#718d9f")
		if id == selected:
			color = Color("#ffce72")
		var count := maxi(2, ceili((b - a) / 0.16))
		var t_prev := a
		var previous := _point(Rail.rail_point(section, a, speed_mps), depth, scale)
		for index in range(1, count + 1):
			var t := lerpf(a, b, float(index) / count)
			var point := _point(Rail.rail_point(section, t, speed_mps), depth, scale)
			if not _crosses_cut(t_prev, t) and (corridor_source == null or corridor_source.mode_at(t) != "free"):
				draw_line(previous, point, color,
					maxf(1.5, minf(scale * 0.69, 10.0)), true)
			t_prev = t
			previous = point
	if corridor_source != null:
		for mode: Dictionary in corridor_source.modes:
			if mode.kind != "free":
				continue
			var lo := maxf(depth.x, float(mode.start))
			var hi := minf(depth.y, float(mode.end))
			if hi <= lo:
				continue
			var c: Dictionary = corridor_source.corridor(lo, choices)
			if c.is_empty():
				continue
			var steps := maxi(2, ceili((hi - lo) / 0.06))
			for lane_idx: int in Rail.LANE_INDICES:
				var points := PackedVector2Array()
				for i in range(steps + 1):
					var t := lerpf(lo, hi, float(i) / steps)
					var x := Rail.corridor_x(c, float(lane_idx), t)
					var p := _point(Vector3(x, 0.0, -t * speed_mps), depth, scale)
					if _is_cut(t):
						if points.size() > 1:
							draw_polyline(points, Color("#b2d0dd"), 1.8, true)
						points.clear()
					else:
						points.append(p)
				if points.size() > 1:
					draw_polyline(points, Color("#b2d0dd"), 1.8, true)
	if editor:
		for event_point: Dictionary in event_points:
			var world: Vector3 = event_point.position
			var dot := _point(world, depth, scale)
			if not Rect2(Vector2.ZERO, size).has_point(dot):
				continue
			draw_circle(dot, 7.0, event_point.color)
			draw_string(MAP_FONT, dot + Vector2(12, 5), event_point.label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color.WHITE)
	if not puzzle_hint.is_empty():
		var cut := _point(Vector3(0.0, 0.0, -float(puzzle_hint.time) * speed_mps), depth, scale)
		var turn := _point(puzzle_hint.pick, depth, scale)
		draw_dashed_line(Vector2(ground.position.x, cut.y), Vector2(ground.end.x, cut.y), Color("#ff8d77"), 2.0, 4.0)
		draw_circle(turn, 4.0, Color("#65e8d2"))
		var arrow := "←" if puzzle_hint.direction == "left" else "→"
		var label := "%s  %s" % [arrow, puzzle_hint.shape]
		draw_string(MAP_FONT, Vector2(8.0, size.y - 7.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#ffe095"))
	var marker := _point(cursor, depth, scale)
	if Rect2(Vector2.ZERO, size).has_point(marker):
		if use_psd_minimap:
			draw_texture(B1Art.tex("map_signal"), marker - Vector2(7, 9))
		elif editor:
			draw_line(Vector2(12.0, marker.y), Vector2(size.x - 12.0, marker.y), Color("#e5bc6a88"), 1.0, true)
			draw_circle(marker, 5.0, Color("#f7cb79"), true, -1, true)
		else:
			var t66 := B1Art.tex("orig66")
			if t66 != null:
				draw_texture_rect(t66, Rect2(marker - Vector2(10, 11), Vector2(20, 22)), false)
			else:
				draw_circle(marker, 3.5, Color("#f7cb79"), true, -1, true)


func _crosses_cut(a: float, b: float) -> bool:
	if gaps.is_empty():
		return false
	for section: Dictionary in sections:
		if gaps.has(Rail.section_id(section)) and b > int(section.start) * Rail.STEP and a < Rail.section_end(section):
			return true
	return false


func _is_cut(time: float) -> bool:
	for section: Dictionary in sections:
		if gaps.has(Rail.section_id(section)) and time > int(section.start) * Rail.STEP and time < Rail.section_end(section):
			return true
	return false


func set_full_map(enabled: bool) -> void:
	if enabled != full_map:
		full_map = enabled
		_zoom_span = 0.0
		_zoom_offset = 0.0


func _gui_input(event: InputEvent) -> void:
	if not editor:
		return
	if event is InputEventMagnifyGesture and event.factor > 0.0:
		_zoom(event.position.y, event.factor)
		accept_event()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var factor := pow(1.2, maxf(0.5, event.factor))
		_zoom(event.position.y, factor if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / factor)
		accept_event()
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var depth := _depth()
	var scale := _world_scale(depth.y - depth.x)
	var marker := _point(cursor, depth, scale)
	var t := clampf(depth.x + (event.position.y - 10.0) / (scale * speed_mps), depth.x, depth.y)
	var point := Vector3((event.position.x - size.x * 0.5) / scale, 0.0, -t * speed_mps)
	if event.position.distance_to(marker) <= 13.0:
		point = cursor
	if event.double_click:
		point_activated.emit(point, get_global_mouse_position())
	else:
		ground_selected.emit(point)
	accept_event()


func _zoom(y: float, factor: float) -> void:
	var old := _depth()
	var at := clampf((y - 10.0) / (_world_scale(old.y - old.x) * speed_mps), 0.0, old.y - old.x) + old.x
	_zoom_span = clampf((old.y - old.x) / factor, minf(0.8, duration), duration)
	var padding := clampf((y - 10.0) / (_world_scale(_zoom_span) * speed_mps), 0.0, _zoom_span)
	var start := clampf(at - padding, 0.0, maxf(0.0, duration - _zoom_span))
	_zoom_offset = start + _zoom_span * 0.5 + cursor.z / speed_mps
	queue_redraw()


func _depth() -> Vector2:
	if corridor_source != null and not editor:
		var now := -cursor.z / speed_mps
		return Vector2(now - 3.0, now + 3.0)
	var span := maxf(0.1, duration) if not editor or full_map else minf(duration, 8.0)
	if editor and _zoom_span > 0:
		span = minf(duration, _zoom_span)
	var centre := -cursor.z / speed_mps + (_zoom_offset if editor else 0.0)
	var start := clampf(centre - span * 0.5, 0.0, maxf(0.0, duration - span))
	return Vector2(start, start + maxf(0.1, span))


func _world_scale(span: float) -> float:
	return maxf(0.01, minf((size.y - 20.0) / (span * speed_mps), (size.x - 20.0) / 22.0))


func _point(world: Vector3, depth: Vector2, scale: float) -> Vector2:
	if corridor_source != null and not editor:
		var anchor := size * 0.5
		if use_psd_minimap:
			var progress := clampf(-cursor.z / (speed_mps * maxf(duration, 0.1)), 0.0, 1.0)
			anchor.x += clampf(cursor.x * scale, -size.x * 0.19, size.x * 0.19)
			anchor.y = lerpf(size.y * 0.68, size.y * 0.30, progress)
		return anchor + Vector2(world.x - cursor.x, world.z - cursor.z).rotated(0.28) * scale
	return Vector2(size.x * 0.5 + world.x * scale, 10.0 + (-world.z - depth.x * speed_mps) * scale)


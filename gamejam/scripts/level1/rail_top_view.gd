extends Control

signal ground_selected(point: Vector3)
signal point_activated(point: Vector3, where: Vector2)
var event_points: Array[Dictionary] = []
var puzzle_hint: Dictionary = {}
const Rail = preload("res://scripts/data/rail_sequence.gd")
const GROUND = preload("res://assets/sprites/bg/bg_ground_tile_3d.png")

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


func _draw() -> void:
	if mouse_filter == MOUSE_FILTER_IGNORE:
		draw_texture_rect(preload("res://assets/paint/A35.png"),Rect2(Vector2.ZERO,size),false)
		draw_texture_rect(preload("res://assets/paint/A38.png"),Rect2(Vector2.ZERO,size),false)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#111d29"))
	var depth := _depth()
	var scale := _world_scale(depth.y - depth.x)
	var ground_width := minf(size.x, 24.0 * scale)
	var ground := Rect2((size.x - ground_width) * 0.5, 10.0, ground_width, size.y - 20.0)
	if mouse_filter != MOUSE_FILTER_IGNORE: draw_texture_rect(GROUND, ground, true, Color("#a3b8c5"))
	for section: Dictionary in sections:
		var start := int(section.start) * Rail.STEP
		var end := Rail.section_end(section)
		var a := maxf(start, depth.x)
		var b := minf(end, depth.y)
		if b <= a:
			continue
		var id := Rail.section_id(section)
		var color := Color("#b2d0dd") if route.has(section) else Color("#718d9f")
		if gaps.has(id):
			var cut_start := _point(Vector3(0, 0, -a * speed_mps), depth, scale)
			var cut_end := _point(Vector3(0, 0, -b * speed_mps), depth, scale)
			draw_rect(Rect2(ground.position.x, cut_start.y, ground.size.x, cut_end.y - cut_start.y), Color("#080c13"))
		if id == selected:
			color = Color("#ffce72")
		var count := maxi(2, ceili((b - a) / 0.16))
		var previous := _point(Rail.rail_point(section, a, speed_mps), depth, scale)
		for index in range(1, count + 1):
			var t := lerpf(a, b, float(index) / count)
			var point := _point(Rail.rail_point(section, t, speed_mps), depth, scale)
			if not _is_cut(t):
				draw_line(previous, point, Color("#c3795e") if gaps.has(id) else color,
					maxf(1.5, minf(scale * 0.69, 10.0)), true)
			previous = point
	if editor:
		for event_point: Dictionary in event_points:
			var world: Vector3 = event_point.position
			var dot := _point(world, depth, scale)
			if not Rect2(Vector2.ZERO, size).has_point(dot):
				continue
			draw_circle(dot, 7.0, event_point.color)
			draw_string(ThemeDB.fallback_font, dot + Vector2(12, 5), event_point.label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color.WHITE)
	if not puzzle_hint.is_empty():
		var cut := _point(Vector3(0.0, 0.0, -float(puzzle_hint.time) * speed_mps), depth, scale)
		var turn := _point(puzzle_hint.pick, depth, scale)
		draw_dashed_line(Vector2(ground.position.x, cut.y), Vector2(ground.end.x, cut.y), Color("#ff8d77"), 2.0, 4.0)
		draw_circle(turn, 4.0, Color("#65e8d2"))
		var arrow := "←" if puzzle_hint.direction == "left" else "→"
		var label := "%s  %s" % [arrow, puzzle_hint.shape]
		draw_string(ThemeDB.fallback_font, Vector2(8.0, size.y - 7.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#ffe095"))
	var marker := _point(cursor, depth, scale)
	if Rect2(Vector2.ZERO, size).has_point(marker):
		if editor:
			draw_line(Vector2(12.0, marker.y), Vector2(size.x - 12.0, marker.y), Color("#e5bc6a88"), 1.0, true)
		draw_circle(marker, 5.0 if editor else 3.5, Color("#f7cb79"), true, -1, true)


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
	var span := maxf(0.1, duration) if not editor or full_map else minf(duration, 8.0)
	if editor and _zoom_span > 0:
		span = minf(duration, _zoom_span)
	var centre := -cursor.z / speed_mps + (_zoom_offset if editor else 0.0)
	var start := clampf(centre - span * 0.5, 0.0, maxf(0.0, duration - span))
	return Vector2(start, start + maxf(0.1, span))


func _world_scale(span: float) -> float:
	return maxf(0.01, minf((size.y - 20.0) / (span * speed_mps), (size.x - 20.0) / 12.0))


func _point(world: Vector3, depth: Vector2, scale: float) -> Vector2:
	return Vector2(size.x * 0.5 + world.x * scale, 10.0 + (-world.z - depth.x * speed_mps) * scale)


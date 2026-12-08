extends Control

signal seek(time: float, lane: int)

const Sequence = preload("res://scripts/data/rail_sequence.gd")
const ROUTE_FONT: Font = preload("res://assets/fonts/KeinanMaruPopJP.ttf")

var sequence: RefCounted
var progress := 0.0
var duration := 1.0
var lane := 0
var preview := false
var decisions: Dictionary = {}
var editable := false
var _visible_time := Vector2.ZERO


func _ready() -> void:
	clip_contents = true


func reset_zoom() -> void:
	_visible_time = Vector2.ZERO
	queue_redraw()


func _time_window() -> Vector2:
	return _visible_time if _visible_time.y > _visible_time.x else Vector2(0.0, duration)


func _pinch(x: float, factor: float) -> void:
	var window := _time_window()
	var fraction := clampf((x - 12.0) / maxf(1.0, size.x - 24.0), 0.0, 1.0)
	var anchor := lerpf(window.x, window.y, fraction)
	var span := clampf((window.y - window.x) / factor, minf(0.8, duration), duration)
	var start := clampf(anchor - fraction * span, 0.0, maxf(0.0, duration - span))
	_visible_time = Vector2(start, start + span)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if editable and event is InputEventMagnifyGesture and event.factor > 0.0:
		_pinch(event.position.x, event.factor)
		accept_event()
		return
	if editable and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var factor := pow(1.25, maxf(0.5, event.factor))
		_pinch(event.position.x, factor if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / factor)
		accept_event()
		return
	if editable and (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
			or event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		var window := _time_window()
		var time := lerpf(window.x, window.y, clampf((event.position.x - 12.0) / maxf(1.0, size.x - 24.0), 0, 1))
		var selected_lane := clampi(roundi((event.position.y - size.y * 0.50) / (size.y * 0.105)), Sequence.MIN_LANE, Sequence.MAX_LANE)
		seek.emit(snappedf(time, Sequence.STEP), selected_lane if event.shift_pressed else lane)
		accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#132937"))
	if sequence == null:
		return
	var window := _time_window()
	# 绘制 7 条车道参考虚线
	for lane_idx: int in Sequence.LANE_INDICES:
		var ly := size.y * (0.50 + 0.105 * float(lane_idx))
		var line_col := Color(0.45, 0.65, 0.78, 0.26 if lane_idx == 0 else 0.13)
		draw_line(Vector2(12.0, ly), Vector2(size.x - 12.0, ly), line_col, 1.0)
	# 绘制草丛遮盖范围轨道区段（绿色半透明覆盖带）
	if sequence.grass_ranges is Array:
		for gr: Dictionary in sequence.grass_ranges:
			var g_start := maxf(window.x, float(gr.get("start", 0.0)))
			var g_end := minf(window.y, float(gr.get("end", 0.0)))
			if g_end <= g_start:
				continue
			var lg := float(gr.get("left_gap", -3.5))
			var rg := float(gr.get("right_gap", 3.5))
			var p_tl := _point(g_start, lg)
			var p_br := _point(g_end, rg)
			var rect := Rect2(Vector2(p_tl.x, minf(p_tl.y, p_br.y)), Vector2(maxf(2.0, p_br.x - p_tl.x), maxf(4.0, absf(p_br.y - p_tl.y))))
			draw_rect(rect, Color(0.24, 0.72, 0.44, 0.22))
			draw_rect(rect, Color(0.42, 0.88, 0.58, 0.55), false, 1.0)
	var gaps := {}
	for event: Dictionary in sequence.events:
		if not event.has("break_tick"):
			continue
		var gap: Dictionary = sequence.break_section(event)
		if not gap.is_empty():
			gaps[gap] = int(event.break_tick)
	var traveled := {}
	for entry: Dictionary in sequence.route_path(decisions, lane if preview else 0):
		traveled[entry.section] = int(entry.at) * Sequence.STEP
	for section: Dictionary in sequence.sections:
		var start := maxf(window.x, int(section.start) * Sequence.STEP)
		var end := minf(window.y, Sequence.section_end(section))
		if end <= start:
			continue
		var color := Color("#67a8bd")
		if gaps.has(section) and decisions.get(gaps[section], "") != "hit":
			color = Color("#be7354")
		for index in range(12):
			var a := lerpf(start, end, index / 12.0)
			var b := lerpf(start, end, (index + 1) / 12.0)
			if gaps.has(section) and decisions.get(gaps[section], "") != "hit" and index % 2 == 0:
				continue
			var started := float(traveled.get(section, INF))
			var tint := Color("#77f2cb") if b <= progress and b >= started else color
			draw_line(_rail(section, a), _rail(section, b), tint, 2.0, true)
	for event: Dictionary in sequence.events:
		for point: Array in [["show_tick", "四", Color("#77c4ff")], ["pick_tick", "选", Color("#ffe07f")], ["break_tick", "断", Color("#ff8b78")]]:
			var time := int(event.get(point[0], -1)) * Sequence.STEP
			if time < 0:
				continue
			var lane_field := str(point[0]).replace("_tick", "_lane")
			var marker_lane := int(event.get(lane_field, event.get("pick_lane", 0)))
			var section: Dictionary = sequence.section_at(roundi(time / Sequence.STEP), marker_lane)
			var p := _point(time, float(marker_lane)) if section.is_empty() else _rail(section, time)
			draw_line(Vector2(p.x, 14), p, Color(point[2], 0.6), 1.0)
			draw_circle(p, 3.2, point[2])
			if editable:
				draw_string(ROUTE_FONT, Vector2(p.x + 3, 15), point[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, point[2])
	if editable:
		for key: Dictionary in sequence.cameras:
			var p := _point(float(key.time), 0.0)
			draw_circle(Vector2(p.x, size.y - 7), 3.5, Color("#cda4ff"))
	var current: Dictionary = sequence.route_section(progress, decisions, lane if preview else 9)
	var pin := _rail(current, progress)
	draw_circle(pin, 5.0, Color("#ffe078"))
	draw_circle(pin, 5.0, Color("#0e1e2d"), false, 1.2, true)


func _rail(section: Dictionary, time: float) -> Vector2:
	var world := Sequence.rail_point(section, time)
	return _point(time, world.x / Sequence.LANE_WIDTH)


func _point(time: float, line: float) -> Vector2:
	var window := _time_window()
	return Vector2(12.0 + (time - window.x) / maxf(0.01, window.y - window.x) * (size.x - 24.0),
		size.y * (0.50 + 0.105 * line))


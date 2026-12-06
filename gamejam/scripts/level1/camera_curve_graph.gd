extends Control

signal curve_changed(curve: Dictionary)
const Sequence = preload("res://scripts/data/rail_sequence.gd")

var curve := {}
var _handle := 0


func _init() -> void:
	custom_minimum_size = Vector2(300, 116)
	mouse_default_cursor_shape = CURSOR_CROSS


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#132634"))
	for i in range(5):
		var p := float(i) / 4.0
		draw_line(_position(Vector2(p, -0.5)), _position(Vector2(p, 1.5)), Color("#304653"))
	for h: float in [0.0, 0.5, 1.0]:
		draw_line(_position(Vector2(0, h)), _position(Vector2(1, h)), Color("#304653"))
	var points := PackedVector2Array()
	for i in range(81):
		var u := float(i) / 80.0
		points.append(_position(Vector2(u, Sequence.curve_value({"curves":{"axis":curve}}, "axis", u))))
	draw_polyline(points, Color("#8cecd4"), 2.0, true)
	if curve.get("mode") == "custom":
		for index in [1, 2]:
			var handle := _position(_coordinates(index))
			draw_line(_position(Vector2.ZERO if index == 1 else Vector2.ONE), handle, Color("#9db1c3"), 1.0, true)
			draw_circle(handle, 7.0, Color("#ffd474"))


func _gui_input(event: InputEvent) -> void:
	if curve.get("mode") != "custom":
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_handle = 0
		if event.pressed:
			var a: float = event.position.distance_to(_position(_coordinates(1)))
			var b: float = event.position.distance_to(_position(_coordinates(2)))
			if minf(a, b) <= 18.0:
				_handle = 1 if a <= b else 2
				accept_event()
	if event is InputEventMouseMotion and _handle > 0 and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var uv := Vector2((event.position.x - 12.0) / (size.x - 24.0),
			1.5 - (event.position.y - 8.0) * 2.0 / (size.y - 16.0))
		curve["x%d" % _handle] = clampf(uv.x, 0.0 if _handle == 1 else _coordinates(1).x,
			_coordinates(2).x if _handle == 1 else 1.0)
		curve["y%d" % _handle] = clampf(uv.y, -0.5, 1.5)
		queue_redraw()
		curve_changed.emit(curve)
		accept_event()


func _coordinates(index: int) -> Vector2:
	return Vector2(float(curve.get("x%d" % index, 0.25 if index == 1 else 0.75)),
		float(curve.get("y%d" % index, 0.0 if index == 1 else 1.0)))


func _position(uv: Vector2) -> Vector2:
	return Vector2(12.0 + uv.x * (size.x - 24.0), 8.0 + (1.5 - uv.y) * 0.5 * (size.y - 16.0))


class_name BlueLeverControl
extends Control

signal lever_triggered(direction: String)
signal lever_state_changed(state: String)

const LEVER_SIZE: Vector2 = Vector2(150.0, 380.0)
const RETURN_TIME_SEC: float = 0.16
const DRAG_THRESHOLD: float = 24.0
const ASSET_DIR: String = "res://assets/sprites/ui/lever/"
const LEFT_ROTATION_RAD: float = -0.085
const RIGHT_ROTATION_RAD: float = 0.085
const LEFT_STRETCH_Y: float = 1.095
const RIGHT_STRETCH_Y: float = 0.905

var _return_time_sec: float = RETURN_TIME_SEC
var _drag_threshold: float = DRAG_THRESHOLD
var _input_enabled: bool = true
var _lever_state: String = "center"
var _return_remaining: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _mouse_held: bool = false
var _touch_index: int = -1
var _press_y: float = 0.0
var _drag_triggered: bool = false
var _visual_rotation: float = 0.0
var _visual_stretch_y: float = 1.0
var _external_visual_transform: bool = false

var _center_tex: Texture2D
var _up_tex: Texture2D
var _down_tex: Texture2D
var _base_tex: Texture2D


func _init() -> void:
	custom_minimum_size = LEVER_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	custom_minimum_size = LEVER_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	_center_tex = _load_tex(ASSET_DIR + "ui_blue_lever_stick_center.png")
	_up_tex = _load_tex(ASSET_DIR + "ui_blue_lever_stick_up.png")
	_down_tex = _load_tex(ASSET_DIR + "ui_blue_lever_stick_down.png")
	_base_tex = _load_tex(ASSET_DIR + "ui_blue_lever_base.png")
	queue_redraw()


func set_input_enabled(enabled: bool) -> void:
	_input_enabled = enabled
	if not enabled:
		_clear_gesture()


func apply_tuning(return_time_sec: float, drag_threshold: float) -> void:
	_return_time_sec = clampf(return_time_sec, 0.06, 0.40) if is_finite(return_time_sec) else RETURN_TIME_SEC
	_drag_threshold = clampf(drag_threshold, 8.0, 60.0) if is_finite(drag_threshold) else DRAG_THRESHOLD
	_return_remaining = minf(_return_remaining, _return_time_sec)


func get_tuning() -> Dictionary:
	return {"return_time_sec": _return_time_sec, "drag_threshold": _drag_threshold}


func set_visual_transform(rotation_rad: float, stretch_y: float) -> void:
	_external_visual_transform = true
	_visual_rotation = clampf(rotation_rad, -0.22, 0.22) if is_finite(rotation_rad) else 0.0
	_visual_stretch_y = clampf(stretch_y, 0.78, 1.22) if is_finite(stretch_y) else 1.0
	queue_redraw()


func clear_visual_transform_override() -> void:
	_external_visual_transform = false
	_advance_visual_transform(1.0)
	queue_redraw()


func get_visual_transform() -> Dictionary:
	return {
		"rotation": _visual_rotation,
		"stretch_y": _visual_stretch_y,
		"external": _external_visual_transform,
	}


func trigger_direction(direction: String) -> void:
	if not _input_enabled or direction not in ["left", "right"]:
		return
	_lever_state = direction
	_return_remaining = _return_time_sec
	_shake_offset = Vector2(2.0, 0.0)
	queue_redraw()
	lever_state_changed.emit(direction)
	lever_triggered.emit(direction)


func get_lever_state() -> String:
	return _lever_state


func step_for_test(delta: float) -> void:
	_advance(delta)


func reset_state() -> void:
	_lever_state = "center"
	_return_remaining = 0.0
	_shake_offset = Vector2.ZERO
	_visual_rotation = 0.0
	_visual_stretch_y = 1.0
	_external_visual_transform = false
	_clear_gesture()
	queue_redraw()


func _process(delta: float) -> void:
	_advance(delta)
	if not _external_visual_transform:
		_advance_visual_transform(delta)


func _advance(delta: float) -> void:
	if _return_remaining <= 0.0:
		return
	_return_remaining = maxf(0.0, _return_remaining - maxf(delta, 0.0))
	var strength: float = _return_remaining / maxf(_return_time_sec, 0.001)
	var phase: float = (1.0 - strength) * TAU * 2.0
	_shake_offset = Vector2(cos(phase) * 2.0, sin(phase) * 1.5) * strength
	if _return_remaining <= 0.0:
		_lever_state = "center"
		queue_redraw()
		lever_state_changed.emit("center")
		return
	queue_redraw()


func _advance_visual_transform(delta: float) -> void:
	var target_rotation := 0.0
	var target_stretch := 1.0
	if _lever_state == "left":
		target_rotation = LEFT_ROTATION_RAD
		target_stretch = LEFT_STRETCH_Y
	elif _lever_state == "right":
		target_rotation = RIGHT_ROTATION_RAD
		target_stretch = RIGHT_STRETCH_Y
	var weight := 1.0 - exp(-maxf(delta, 0.0) * 24.0)
	var previous_rotation := _visual_rotation
	var previous_stretch := _visual_stretch_y
	_visual_rotation = lerpf(_visual_rotation, target_rotation, weight)
	_visual_stretch_y = lerpf(_visual_stretch_y, target_stretch, weight)
	if not is_equal_approx(previous_rotation, _visual_rotation) \
			or not is_equal_approx(previous_stretch, _visual_stretch_y):
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not _input_enabled or event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	if event is InputEventScreenTouch:
		if event.canceled:
			if event.index == _touch_index:
				_clear_gesture()
				accept_event()
		elif event.pressed:
			if _touch_index < 0 and not _mouse_held:
				_touch_index = event.index
				_begin_gesture(event.position.y)
				accept_event()
		elif event.index == _touch_index:
			accept_event()
			_finish_gesture(event.position.y)
	elif event is InputEventScreenDrag:
		if event.index == _touch_index:
			accept_event()
			_update_gesture(event.position.y)
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		if _touch_index >= 0:
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_mouse_held = true
				_begin_gesture(event.position.y)
				accept_event()
			elif _mouse_held:
				accept_event()
				_finish_gesture(event.position.y)
		elif event is InputEventMouseMotion and _mouse_held:
			accept_event()
			_update_gesture(event.position.y)


func _begin_gesture(y: float) -> void:
	_press_y = y
	_drag_triggered = false


func _update_gesture(y: float) -> void:
	var dy: float = y - _press_y
	if _drag_triggered or absf(dy) < _drag_threshold:
		return
	_drag_triggered = true
	trigger_direction("left" if dy < 0.0 else "right")


func _finish_gesture(y: float) -> void:
	var dy: float = y - _press_y
	var already_triggered: bool = _drag_triggered
	_clear_gesture()
	if already_triggered:
		return
	if absf(dy) >= _drag_threshold:
		trigger_direction("left" if dy < 0.0 else "right")
	else:
		trigger_direction("left" if y < size.y * 0.5 else "right")


func _clear_gesture() -> void:
	_mouse_held = false
	_touch_index = -1
	_press_y = 0.0
	_drag_triggered = false


func _draw() -> void:
	var stick: Texture2D = _center_tex
	var knob_y: float = 0.5
	if _lever_state == "left":
		stick = _up_tex
		knob_y = 0.26
	elif _lever_state == "right":
		stick = _down_tex
		knob_y = 0.74
	var pivot := size * 0.5 + _shake_offset
	draw_set_transform(pivot, _visual_rotation, Vector2(1.0, _visual_stretch_y))
	_draw_white_glow()
	_draw_base_button()
	if stick != null:
		var texture_size := stick.get_size()
		var fit := minf(size.x / texture_size.x, size.y / texture_size.y)
		var draw_size := texture_size * fit
		draw_texture_rect(stick, Rect2(-draw_size * 0.5, draw_size), false)
	else:
		var bounds := Rect2(-size * 0.5, size)
		draw_rect(bounds.grow(-5.0), Color("#112d43"))
		draw_rect(bounds.grow(-5.0), Color("#4b91b3"), false, 2.0, true)
		var lever_pivot := Vector2(0.0, lerpf(-size.y * 0.29, size.y * 0.29, 0.5))
		var knob := Vector2(0.0, lerpf(-size.y * 0.29, size.y * 0.29, knob_y))
		draw_line(lever_pivot, knob, Color("#71b6d0"), 10.0, true)
		draw_circle(knob, 23.0, Color("#123e60"), true, -1.0, true)
		draw_circle(knob, 17.0, Color("#53ceff"), true, -1.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_white_glow() -> void:
	var center := Vector2(0.0, 0.04 * size.y)
	for ring in 4:
		var radius := 38.0 + float(ring) * 19.0
		var alpha := 0.040 - float(ring) * 0.007
		draw_circle(center, radius, Color(1.0, 1.0, 1.0, maxf(alpha, 0.0)), true, -1.0, true)
	draw_circle(Vector2(0.0, size.y * 0.23), 44.0, Color(1.0, 1.0, 1.0, 0.07), true, -1.0, true)


func _draw_base_button() -> void:
	var center := Vector2(0.0, size.y * 0.23)
	var max_size := Vector2(size.x * 0.78, size.y * 0.34)
	if _base_tex != null:
		var texture_size := _base_tex.get_size()
		var fit := minf(max_size.x / maxf(1.0, texture_size.x), max_size.y / maxf(1.0, texture_size.y))
		var draw_size := texture_size * fit
		draw_texture_rect(_base_tex, Rect2(center - draw_size * 0.5, draw_size), false)
		return
	draw_rect(Rect2(center - max_size * 0.5, max_size), Color("#153c56"), true)
	draw_rect(Rect2(center - max_size * 0.5, max_size), Color("#75d7ff"), false, 2.0, true)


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

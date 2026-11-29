class_name BlueLeverControl
extends Control

signal lever_triggered(direction: String)
signal lever_state_changed(state: String)

const LEVER_SIZE: Vector2 = Vector2(150.0, 380.0)
const RETURN_TIME_SEC: float = 0.16
const DRAG_THRESHOLD: float = 24.0
const ASSET_DIR: String = "res://assets/sprites/ui/lever/"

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

var _center_tex: Texture2D
var _up_tex: Texture2D
var _down_tex: Texture2D


func _init() -> void:
	custom_minimum_size = LEVER_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	custom_minimum_size = LEVER_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	_center_tex = _load_tex(ASSET_DIR + "ui_blue_lever_stick_center.png")
	_up_tex = _load_tex(ASSET_DIR + "ui_blue_lever_stick_up.png")
	_down_tex = _load_tex(ASSET_DIR + "ui_blue_lever_stick_down.png")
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
	_clear_gesture()
	queue_redraw()


func _process(delta: float) -> void:
	_advance(delta)
	if not _input_enabled:
		return
	if InputMap.has_action("steer_left") and Input.is_action_just_pressed("steer_left"):
		trigger_direction("left")
	if InputMap.has_action("steer_right") and Input.is_action_just_pressed("steer_right"):
		trigger_direction("right")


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
	if stick != null:
		var texture_size := stick.get_size()
		var fit := minf(size.x / texture_size.x, size.y / texture_size.y)
		var draw_size := texture_size * fit
		draw_texture_rect(stick, Rect2((size - draw_size) * 0.5 + _shake_offset, draw_size), false)
	else:
		var bounds := Rect2(Vector2.ZERO, size)
		draw_rect(bounds.grow(-5.0), Color("#112d43"))
		draw_rect(bounds.grow(-5.0), Color("#4b91b3"), false, 2.0, true)
		draw_line(size * Vector2(0.5, 0.21), size * Vector2(0.5, 0.79), Color("#081925"), 16.0, true)
		var pivot: Vector2 = size * 0.5 + _shake_offset
		var knob: Vector2 = size * Vector2(0.5, knob_y) + _shake_offset
		draw_line(pivot, knob, Color("#71b6d0"), 10.0, true)
		draw_circle(knob, 23.0, Color("#123e60"), true, -1.0, true)
		draw_circle(knob, 17.0, Color("#53ceff"), true, -1.0, true)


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

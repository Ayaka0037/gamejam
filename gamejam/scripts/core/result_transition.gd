extends ColorRect

const FADE_SEC := 0.55
const HOLD_SEC := 1.5

var _transition: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	cancel()


func cancel() -> void:
	if _transition != null:
		_transition.kill()
	_transition = null
	color = Color(0, 0, 0, 0)
	hide()


func present(on_revealed: Callable) -> void:
	if _transition != null:
		return
	show()
	_transition = create_tween()
	if color.a < 1.0:
		_transition.tween_property(self, "color:a", 1.0, FADE_SEC)
	_transition.tween_interval(HOLD_SEC)
	_transition.tween_property(self, "color:a", 0.0, FADE_SEC)
	_transition.tween_callback(func() -> void:
		_transition = null
		hide()
		on_revealed.call())


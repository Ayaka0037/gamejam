extends Control

## 阶段 13：三帧引导状态机框架
## 每轮总长 2.0 秒，三帧按指定帧序循环，支持指向目标位置、触发/通过/错误反馈、等待时暂停选项。
## 待创作者确认并交付 5 类引导的三帧原层（发车/摇杆/障碍/补轨/选轨）后直接绑定贴图即可启用。

signal tutorial_started(guide_id: String)
signal tutorial_passed(guide_id: String)
signal tutorial_wrong_action(guide_id: String, action_name: String)

const DEFAULT_CYCLE_SEC: float = 2.0

var _guides: Dictionary = {}
var _completed_ids: Dictionary = {}
var _active_id: String = ""
var _elapsed_in_cycle: float = 0.0
var _frame_index: int = 0
var _frame_rect: TextureRect
var _caption_label: Label
var _error_label: Label
var _error_timer: float = 0.0


var _ui_built: bool = false


func _ready() -> void:
	_ensure_ui()
	hide()


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	name = "TutorialGuideOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame_rect = TextureRect.new()
	_frame_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_frame_rect)

	_caption_label = Label.new()
	_caption_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption_label.add_theme_color_override("font_color", Color("#f2f6f4"))
	add_child(_caption_label)

	_error_label = Label.new()
	_error_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error_label.add_theme_color_override("font_color", Color("#ff9482"))
	add_child(_error_label)


func register_guide(guide_id: String, spec: Dictionary) -> void:
	## spec keys:
	##   frames: Array[Texture2D] (3 frames)
	##   durations: Array[float] (optional, sum = 2.0s; default equal 2/3s each)
	##   rect: Rect2 (target position & size)
	##   caption: String
	##   expected_action: String (e.g. "start_train", "lever_left", "lever_right", "select_slot")
	##   pause_while_waiting: bool
	##   replay_on_retry: bool
	_guides[guide_id] = spec.duplicate(true)


func is_active() -> bool:
	return not _active_id.is_empty() and visible


func active_guide_id() -> String:
	return _active_id


func should_pause_gameplay() -> bool:
	if not is_active():
		return false
	return bool(_guides.get(_active_id, {}).get("pause_while_waiting", false))


func trigger_guide(guide_id: String, is_retry: bool = false) -> bool:
	_ensure_ui()
	if not _guides.has(guide_id):
		return false
	var spec: Dictionary = _guides[guide_id]
	if _completed_ids.has(guide_id) and (not is_retry or not bool(spec.get("replay_on_retry", true))):
		return false
	_active_id = guide_id
	_elapsed_in_cycle = 0.0
	_frame_index = 0
	_error_timer = 0.0
	_error_label.text = ""
	var area: Rect2 = spec.get("rect", Rect2(320, 200, 400, 220))
	_frame_rect.position = area.position
	_frame_rect.size = area.size
	_caption_label.position = Vector2(area.position.x, area.end.y + 8.0)
	_caption_label.size = Vector2(area.size.x, 32.0)
	_caption_label.text = str(spec.get("caption", ""))
	_error_label.position = Vector2(area.position.x, area.end.y + 40.0)
	_error_label.size = Vector2(area.size.x, 28.0)
	_apply_frame(0)
	show()
	tutorial_started.emit(guide_id)
	return true


func submit_action(action_name: String) -> bool:
	if not is_active():
		return false
	var spec: Dictionary = _guides.get(_active_id, {})
	var expected := str(spec.get("expected_action", ""))
	if expected.is_empty() or action_name == expected:
		var finished := _active_id
		_completed_ids[finished] = true
		dismiss()
		tutorial_passed.emit(finished)
		return true
	_error_label.text = str(spec.get("error_hint", "操作不匹配，请按提示尝试"))
	_error_timer = 1.2
	tutorial_wrong_action.emit(_active_id, action_name)
	return false


func dismiss() -> void:
	_active_id = ""
	_error_timer = 0.0
	_error_label.text = ""
	hide()


func reset_session_progress() -> void:
	dismiss()
	_completed_ids.clear()


func _process(delta: float) -> void:
	if not is_active():
		return
	if _error_timer > 0.0:
		_error_timer = maxf(0.0, _error_timer - delta)
		if _error_timer <= 0.0:
			_error_label.text = ""
	var spec: Dictionary = _guides.get(_active_id, {})
	var durations := _frame_durations(spec)
	var total := durations[0] + durations[1] + durations[2]
	if total <= 0.001:
		total = DEFAULT_CYCLE_SEC
	_elapsed_in_cycle = fposmod(_elapsed_in_cycle + delta, total)
	var next_idx := 0
	if _elapsed_in_cycle >= durations[0] + durations[1]:
		next_idx = 2
	elif _elapsed_in_cycle >= durations[0]:
		next_idx = 1
	if next_idx != _frame_index:
		_frame_index = next_idx
		_apply_frame(_frame_index)


func _frame_durations(spec: Dictionary) -> Array[float]:
	var custom: Variant = spec.get("durations", null)
	if custom is Array and custom.size() == 3:
		return [maxf(0.05, float(custom[0])), maxf(0.05, float(custom[1])), maxf(0.05, float(custom[2]))]
	var third := DEFAULT_CYCLE_SEC / 3.0
	return [third, third, third]


func _apply_frame(index: int) -> void:
	var frames: Variant = _guides.get(_active_id, {}).get("frames", [])
	if frames is Array and index >= 0 and index < frames.size() and frames[index] is Texture2D:
		_frame_rect.texture = frames[index]
	else:
		_frame_rect.texture = null

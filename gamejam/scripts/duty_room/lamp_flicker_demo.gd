extends Control

const Sfx = preload("res://scripts/core/scene_sfx.gd")
var _quitting := false

enum FlickerPhase {
	BRIGHT,
	DARKEN,
	HOLD,
	RECOVER,
	BETWEEN_PULSES,
}

const ROOM_SIZE := Vector2(1040.0, 720.0)
const MIN_BRIGHT_SECONDS := 4.5
const MAX_BRIGHT_SECONDS := 9.5
const DutyRoomBackdrop := preload("res://scripts/duty_room/duty_room_backdrop.gd")

var _phase := FlickerPhase.BRIGHT
var _phase_elapsed := 0.0
var _phase_duration := 0.0
var _bright_remaining := 0.0
var _pulse_count := 1
var _pulse_index := 0
var _darkness_level := 0.0
var _darkest_factor := 0.58
var _interval_scale := 1.0
var _paused := false

var _light_effect: TextureRect
var _light_base_alpha := 1.0
var _dim_overlay: ColorRect
var _dev_panel: PanelContainer
var _status_label: Label
var _darkness_value_label: Label
var _interval_value_label: Label
var _pause_button: Button
var _darkness_slider: HSlider
var _interval_slider: HSlider


func _ready() -> void:
	_build_backdrop_demo()
	_build_developer_strip()
	_schedule_next_bright()
	_apply_darkness(0.0)
	_refresh_setting_labels()
	_refresh_status()


func _build_backdrop_demo() -> void:
	var room := Control.new()
	room.name = "BackdropStage"
	room.size = ROOM_SIZE
	room.clip_contents = true
	room.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(room)

	var backdrop := DutyRoomBackdrop.new()
	backdrop.name = "DutyRoomBackdrop"
	backdrop.use_current_psd_backdrop = true
	room.add_child(backdrop)
	_light_effect = backdrop.lamp_glow
	_light_base_alpha = _light_effect.modulate.a

	_dim_overlay = ColorRect.new()
	_dim_overlay.name = "WholeRoomDim"
	_dim_overlay.position = Vector2.ZERO
	_dim_overlay.size = ROOM_SIZE
	_dim_overlay.mouse_filter = MOUSE_FILTER_IGNORE
	_dim_overlay.color = Color(0.015, 0.03, 0.055, 0.0)
	room.add_child(_dim_overlay)


func _build_developer_strip() -> void:
	var panel := PanelContainer.new()
	_dev_panel = panel
	panel.name = "DeveloperPreviewStrip"
	panel.position = Vector2(14.0, 14.0)
	panel.size = Vector2(800.0, 108.0)
	panel.custom_minimum_size = Vector2(800.0, 108.0)
	panel.mouse_filter = MOUSE_FILTER_STOP

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.055, 0.06, 0.94)
	panel_style.border_color = Color(0.38, 0.48, 0.45, 0.9)
	panel_style.border_width_left = 1
	panel_style.border_width_top = 1
	panel_style.border_width_right = 1
	panel_style.border_width_bottom = 1
	panel_style.corner_radius_top_left = 4
	panel_style.corner_radius_top_right = 4
	panel_style.corner_radius_bottom_right = 4
	panel_style.corner_radius_bottom_left = 4
	panel_style.content_margin_left = 12.0
	panel_style.content_margin_top = 10.0
	panel_style.content_margin_right = 12.0
	panel_style.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", panel_style)
	add_child(panel)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 8)
	panel.add_child(stack)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 10)
	stack.add_child(action_row)

	var trigger_button := _make_button("立即触发 [Space]")
	trigger_button.custom_minimum_size = Vector2(156.0, 30.0)
	trigger_button.tooltip_text = "暂停中触发会自动继续播放"
	trigger_button.pressed.connect(_start_flicker)
	action_row.add_child(trigger_button)

	_pause_button = _make_button("暂停")
	_pause_button.custom_minimum_size = Vector2(82.0, 30.0)
	_pause_button.pressed.connect(_toggle_pause)
	action_row.add_child(_pause_button)

	_status_label = Label.new()
	_status_label.custom_minimum_size = Vector2(388.0, 30.0)
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_label.add_theme_color_override("font_color", Color(0.82, 0.92, 0.84))
	action_row.add_child(_status_label)

	var tuning_row := HBoxContainer.new()
	tuning_row.add_theme_constant_override("separation", 8)
	stack.add_child(tuning_row)

	tuning_row.add_child(_make_label("最暗系数", 76.0))
	_darkness_slider = HSlider.new()
	_darkness_slider.min_value = 0.10
	_darkness_slider.max_value = 0.90
	_darkness_slider.step = 0.01
	_darkness_slider.value = _darkest_factor
	_darkness_slider.custom_minimum_size = Vector2(148.0, 30.0)
	_darkness_slider.value_changed.connect(_on_darkness_changed)
	tuning_row.add_child(_darkness_slider)

	_darkness_value_label = _make_label("", 48.0)
	tuning_row.add_child(_darkness_value_label)
	tuning_row.add_child(_make_label("间隔", 40.0))

	_interval_slider = HSlider.new()
	_interval_slider.min_value = 0.50
	_interval_slider.max_value = 2.00
	_interval_slider.step = 0.05
	_interval_slider.value = _interval_scale
	_interval_slider.custom_minimum_size = Vector2(150.0, 30.0)
	_interval_slider.value_changed.connect(_on_interval_changed)
	tuning_row.add_child(_interval_slider)

	_interval_value_label = _make_label("", 158.0)
	tuning_row.add_child(_interval_value_label)


func _make_button(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = FOCUS_ALL
	return button


func _make_label(caption: String, width: float) -> Label:
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size = Vector2(width, 30.0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _schedule_next_bright() -> void:
	_bright_remaining = randf_range(MIN_BRIGHT_SECONDS, MAX_BRIGHT_SECONDS) * _interval_scale


func _start_flicker() -> void:
	if _paused:
		_set_paused(false)
	_pulse_count = randi_range(1, 3)
	_pulse_index = 0
	_darkness_level = 0.0
	_enter_phase(FlickerPhase.DARKEN)
	_refresh_status()


func _enter_phase(next_phase: FlickerPhase) -> void:
	_phase = next_phase
	_phase_elapsed = 0.0
	match _phase:
		FlickerPhase.DARKEN:
			_phase_duration = randf_range(0.045, 0.085)
		FlickerPhase.HOLD:
			_phase_duration = randf_range(0.030, 0.075)
		FlickerPhase.RECOVER:
			_phase_duration = randf_range(0.090, 0.160)
		FlickerPhase.BETWEEN_PULSES:
			_phase_duration = randf_range(0.045, 0.090)
		_:
			_phase_duration = 0.0


func _process(delta: float) -> void:
	if _paused:
		return

	match _phase:
		FlickerPhase.BRIGHT:
			_bright_remaining -= delta
			if _bright_remaining <= 0.0:
				_start_flicker()
		FlickerPhase.DARKEN:
			_phase_elapsed += delta
			var darken_progress := clampf(_phase_elapsed / _phase_duration, 0.0, 1.0)
			_apply_darkness(darken_progress * darken_progress)
			if darken_progress >= 1.0:
				_enter_phase(FlickerPhase.HOLD)
		FlickerPhase.HOLD:
			_phase_elapsed += delta
			_apply_darkness(1.0)
			if _phase_elapsed >= _phase_duration:
				_enter_phase(FlickerPhase.RECOVER)
		FlickerPhase.RECOVER:
			_phase_elapsed += delta
			var recovery_progress := clampf(_phase_elapsed / _phase_duration, 0.0, 1.0)
			var eased_recovery := recovery_progress * recovery_progress * (3.0 - 2.0 * recovery_progress)
			_apply_darkness(1.0 - eased_recovery)
			if recovery_progress >= 1.0:
				_finish_recovery()
		FlickerPhase.BETWEEN_PULSES:
			_phase_elapsed += delta
			_apply_darkness(0.0)
			if _phase_elapsed >= _phase_duration:
				_enter_phase(FlickerPhase.DARKEN)

	_refresh_status()


func _finish_recovery() -> void:
	_pulse_index += 1
	if _pulse_index < _pulse_count:
		_apply_darkness(0.0)
		_enter_phase(FlickerPhase.BETWEEN_PULSES)
		return

	_apply_darkness(0.0)
	_phase = FlickerPhase.BRIGHT
	_schedule_next_bright()


func _apply_darkness(level: float) -> void:
	_darkness_level = clampf(level, 0.0, 1.0)
	if _dim_overlay != null:
		var alpha := (1.0 - _darkest_factor) * _darkness_level
		_dim_overlay.color.a = alpha
	if _light_effect != null:
		_light_effect.modulate.a = _light_base_alpha * lerpf(1.0, _darkest_factor, _darkness_level)


func _toggle_pause() -> void:
	_set_paused(not _paused)


func _set_paused(value: bool) -> void:
	_paused = value
	_pause_button.text = "继续" if _paused else "暂停"
	_refresh_status()


func _on_darkness_changed(value: float) -> void:
	_darkest_factor = value
	_refresh_setting_labels()
	_apply_darkness(_darkness_level)


func _on_interval_changed(value: float) -> void:
	_interval_scale = value
	_refresh_setting_labels()
	if _phase == FlickerPhase.BRIGHT:
		_schedule_next_bright()


func _refresh_setting_labels() -> void:
	if _darkness_value_label != null:
		_darkness_value_label.text = "%.2f" % _darkest_factor
	if _interval_value_label != null:
		_interval_value_label.text = "%.1f–%.1f 秒" % [
			MIN_BRIGHT_SECONDS * _interval_scale, MAX_BRIGHT_SECONDS * _interval_scale]


func _refresh_status() -> void:
	if _status_label == null:
		return
	if _paused:
		_status_label.text = "已暂停 | 触发会自动继续"
		return

	match _phase:
		FlickerPhase.BRIGHT:
			_status_label.text = "常亮 | %0.1f 秒后触发" % maxf(_bright_remaining, 0.0)
		FlickerPhase.DARKEN:
			_status_label.text = "快速压暗 | %d/%d" % [_pulse_index + 1, _pulse_count]
		FlickerPhase.HOLD:
			_status_label.text = "最暗保持 | %d/%d" % [_pulse_index + 1, _pulse_count]
		FlickerPhase.RECOVER:
			_status_label.text = "恢复亮度 | %d/%d" % [_pulse_index + 1, _pulse_count]
		FlickerPhase.BETWEEN_PULSES:
			_status_label.text = "短间隔 | 下一次 %d/%d" % [_pulse_index + 2, _pulse_count]


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_SPACE:
		_start_flicker()
		get_viewport().set_input_as_handled()
	elif key_event.keycode == KEY_H:
		if _dev_panel != null:
			_dev_panel.visible = not _dev_panel.visible
		get_viewport().set_input_as_handled()
	elif key_event.keycode == KEY_ESCAPE and not _quitting:
		get_viewport().set_input_as_handled()
		_quitting = true
		var click := Sfx.play_hard_click(self)
		if click != null:
			await click.finished
		get_tree().quit()

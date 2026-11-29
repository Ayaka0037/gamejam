class_name TuningPanelControl
extends Control

const FeelTuningConfigScript = preload("res://scripts/core/feel_tuning_config.gd")
const UiAnimatorLib = preload("res://scripts/level1/ui_animator.gd")

signal tuning_changed(config: FeelTuningConfigScript)
signal panel_closed()

const PANEL_DEFAULT_POS: Vector2 = Vector2(860.0, 128.0)
const PANEL_DEFAULT_SIZE: Vector2 = Vector2(436.0, 694.0)

const COLOR_PANEL_BG: Color = Color(0.055, 0.115, 0.175, 0.94)
const COLOR_SECTION_BG: Color = Color(0.085, 0.165, 0.240, 0.88)
const COLOR_BORDER: Color = Color("#4a7f9c")
const COLOR_ACCENT: Color = Color("#5be5ff")
const COLOR_TEXT_MAIN: Color = Color("#e6f6fb")
const COLOR_TEXT_MUTED: Color = Color("#8eb0c4")
const COLOR_STATUS_OK: Color = Color("#68f5c8")
const COLOR_STATUS_WARN: Color = Color("#ff9854")

var f3_shortcut_enabled: bool = true
var save_path: String = FeelTuningConfigScript.DEFAULT_PATH

var _config: FeelTuningConfigScript = FeelTuningConfigScript.new()
var _is_open: bool = false
var _ui_built: bool = false
var _syncing_ui: bool = false

var _panel_container: PanelContainer
var _status_label: Label
var _save_button: Button
var _reset_button: Button
var _close_button: Button

var _slider_bindings: Dictionary = {}
var _toggle_bindings: Dictionary = {}


func _init() -> void:
	position = PANEL_DEFAULT_POS
	custom_minimum_size = PANEL_DEFAULT_SIZE
	size = PANEL_DEFAULT_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	_ensure_ui_built()
	refresh_from_config()
	visible = _is_open


func _unhandled_input(event: InputEvent) -> void:
	if not f3_shortcut_enabled:
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_F3:
			var viewport: Viewport = get_viewport()
			if viewport != null:
				viewport.set_input_as_handled()
			toggle_panel()


func bind_config(config: FeelTuningConfigScript) -> void:
	_config = config if config != null else FeelTuningConfigScript.new()
	_config.clamp_values()
	_ensure_ui_built()
	refresh_from_config()


func get_bound_config() -> FeelTuningConfigScript:
	return _config


func toggle_panel() -> void:
	set_panel_open(not _is_open)


func set_panel_open(opened: bool) -> void:
	_ensure_ui_built()
	var was_open: bool = _is_open
	_is_open = opened
	if opened:
		refresh_from_config()
		visible = true
		var anim_enabled: bool = _config == null or _config.ui_animations_enabled
		UiAnimatorLib.play_overlay_show(self, self, _panel_container, 0.24, anim_enabled)
	else:
		UiAnimatorLib.reset_overlay(self, _panel_container)
		UiAnimatorLib.play_button_pulse(self, _save_button, false)
		UiAnimatorLib.play_button_pulse(self, _reset_button, false)
		visible = false
		if was_open:
			panel_closed.emit()


func is_panel_open() -> bool:
	return _is_open


func get_status_message() -> String:
	return _status_label.text if _status_label != null else ""


func get_slider(field_name: String) -> HSlider:
	_ensure_ui_built()
	var binding: Dictionary = _slider_bindings.get(field_name, {})
	return binding.get("slider") as HSlider


func get_toggle(field_name: String) -> CheckButton:
	_ensure_ui_built()
	return _toggle_bindings.get(field_name) as CheckButton


func get_parameter_count() -> int:
	_ensure_ui_built()
	return _slider_bindings.size() + _toggle_bindings.size()


func refresh_from_config() -> void:
	if not _ui_built or _config == null:
		return
	_config.clamp_values()
	_syncing_ui = true
	for field_name: String in _slider_bindings.keys():
		var binding: Dictionary = _slider_bindings[field_name]
		var slider: HSlider = binding["slider"] as HSlider
		var value_label: Label = binding["value_label"] as Label
		var fmt: String = str(binding["format"])
		var val: float = float(_config.get(field_name))
		slider.value = val
		value_label.text = fmt % val
	for field_name: String in _toggle_bindings.keys():
		var toggle: CheckButton = _toggle_bindings[field_name] as CheckButton
		toggle.button_pressed = bool(_config.get(field_name))
	_syncing_ui = false


func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true

	_panel_container = PanelContainer.new()
	_panel_container.name = "TuningPanelFrame"
	_panel_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel_container.add_theme_stylebox_override("panel", _make_box_style(COLOR_PANEL_BG, COLOR_BORDER, 2, 8))
	add_child(_panel_container)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_panel_container.add_child(margin)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	margin.add_child(root_vbox)

	# Header row.
	var header_row: HBoxContainer = HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 8)
	root_vbox.add_child(header_row)

	var title_label: Label = Label.new()
	title_label.text = "手感与表现调参面板 (F3)"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.add_theme_font_size_override("font_size", 19)
	title_label.add_theme_color_override("font_color", COLOR_ACCENT)
	header_row.add_child(title_label)

	var mini_close: Button = Button.new()
	mini_close.text = "×"
	mini_close.custom_minimum_size = Vector2(30.0, 28.0)
	mini_close.add_theme_font_size_override("font_size", 16)
	_style_button(mini_close, Color("#1b354b"), COLOR_BORDER)
	mini_close.pressed.connect(_on_close_pressed)
	header_row.add_child(mini_close)

	_status_label = Label.new()
	_status_label.text = "拖动滑块即时生效，可保存至本地配置文件"
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	root_vbox.add_child(_status_label)

	# Scrollable parameter groups.
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(scroll)

	var groups_vbox: VBoxContainer = VBoxContainer.new()
	groups_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	groups_vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(groups_vbox)

	var g_judge: VBoxContainer = _add_section(groups_vbox, "判定与谱面")
	_add_slider_row(
		g_judge, "判定窗口", "judge_window_sec",
		FeelTuningConfigScript.MIN_JUDGE_WINDOW_SEC,
		FeelTuningConfigScript.MAX_JUDGE_WINDOW_SEC,
		0.01, "%.2f s"
	)
	_add_slider_row(
		g_judge, "音符提前量", "note_lead_time_sec",
		FeelTuningConfigScript.MIN_NOTE_LEAD_TIME_SEC,
		FeelTuningConfigScript.MAX_NOTE_LEAD_TIME_SEC,
		0.05, "%.2f s"
	)
	_add_slider_row(
		g_judge, "音频延迟偏移", "audio_offset_sec",
		FeelTuningConfigScript.MIN_AUDIO_OFFSET_SEC,
		FeelTuningConfigScript.MAX_AUDIO_OFFSET_SEC,
		0.01, "%+.2f s"
	)

	var g_lever: VBoxContainer = _add_section(groups_vbox, "拉杆手感")
	_add_slider_row(
		g_lever, "拉杆回中时间", "lever_return_time_sec",
		FeelTuningConfigScript.MIN_LEVER_RETURN_TIME_SEC,
		FeelTuningConfigScript.MAX_LEVER_RETURN_TIME_SEC,
		0.01, "%.2f s"
	)
	_add_slider_row(
		g_lever, "拉杆拖动阈值", "lever_drag_threshold",
		FeelTuningConfigScript.MIN_LEVER_DRAG_THRESHOLD,
		FeelTuningConfigScript.MAX_LEVER_DRAG_THRESHOLD,
		1.0, "%.0f px"
	)

	var g_train: VBoxContainer = _add_section(groups_vbox, "列车动态表现")
	_add_slider_row(
		g_train, "镜头震动强度", "camera_shake_intensity",
		FeelTuningConfigScript.MIN_CAMERA_SHAKE_INTENSITY,
		FeelTuningConfigScript.MAX_CAMERA_SHAKE_INTENSITY,
		0.05, "%.2fx"
	)
	_add_slider_row(
		g_train, "速度线强度", "speed_lines_intensity",
		FeelTuningConfigScript.MIN_SPEED_LINES_INTENSITY,
		FeelTuningConfigScript.MAX_SPEED_LINES_INTENSITY,
		0.05, "%.2fx"
	)
	_add_slider_row(
		g_train, "车身摇晃强度", "train_sway_intensity",
		FeelTuningConfigScript.MIN_TRAIN_SWAY_INTENSITY,
		FeelTuningConfigScript.MAX_TRAIN_SWAY_INTENSITY,
		0.05, "%.2fx"
	)

	var g_metro: VBoxContainer = _add_section(groups_vbox, "悬崖节拍器")
	_add_slider_row(
		g_metro, "节拍器提前拍数", "metronome_lead_beats",
		FeelTuningConfigScript.MIN_METRONOME_LEAD_BEATS,
		FeelTuningConfigScript.MAX_METRONOME_LEAD_BEATS,
		0.5, "%.1f 拍"
	)
	_add_toggle_row(g_metro, "节拍器音效开关", "metronome_sfx_enabled")
	_add_slider_row(
		g_metro, "节拍器音效音量", "metronome_sfx_volume_db",
		FeelTuningConfigScript.MIN_METRONOME_SFX_VOLUME_DB,
		FeelTuningConfigScript.MAX_METRONOME_SFX_VOLUME_DB,
		0.5, "%+.1f dB"
	)

	var g_ui: VBoxContainer = _add_section(groups_vbox, "UI 动效")
	_add_toggle_row(g_ui, "UI 动画开关", "ui_animations_enabled")
	_add_slider_row(
		g_ui, "UI 入场时长", "ui_intro_duration_sec",
		FeelTuningConfigScript.MIN_UI_INTRO_DURATION_SEC,
		FeelTuningConfigScript.MAX_UI_INTRO_DURATION_SEC,
		0.05, "%.2f s"
	)

	# Footer action buttons.
	var footer_row: HBoxContainer = HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 8)
	root_vbox.add_child(footer_row)

	_save_button = _make_action_button("保存配置", Color("#174963"), COLOR_ACCENT)
	_save_button.pressed.connect(_on_save_pressed)
	footer_row.add_child(_save_button)

	_reset_button = _make_action_button("恢复默认", Color("#2a3b4c"), COLOR_BORDER)
	_reset_button.pressed.connect(_on_reset_pressed)
	footer_row.add_child(_reset_button)

	_close_button = _make_action_button("关闭 (F3)", Color("#1b2d3e"), COLOR_BORDER)
	_close_button.pressed.connect(_on_close_pressed)
	footer_row.add_child(_close_button)


func _add_section(parent: Control, title: String) -> VBoxContainer:
	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _make_box_style(COLOR_SECTION_BG, Color(COLOR_BORDER, 0.55), 1, 6))
	parent.add_child(card)

	var pad: MarginContainer = MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	card.add_child(pad)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	pad.add_child(vbox)

	var header: Label = Label.new()
	header.text = title
	header.add_theme_font_size_override("font_size", 14)
	header.add_theme_color_override("font_color", COLOR_ACCENT)
	vbox.add_child(header)

	return vbox


func _add_slider_row(
	parent: Control,
	label_text: String,
	field_name: String,
	min_val: float,
	max_val: float,
	step_val: float,
	value_format: String
) -> void:
	var row: VBoxContainer = VBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	parent.add_child(row)

	var top: HBoxContainer = HBoxContainer.new()
	row.add_child(top)

	var name_label: Label = Label.new()
	name_label.text = label_text
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", 13)
	name_label.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	top.add_child(name_label)

	var val_label: Label = Label.new()
	val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_label.custom_minimum_size = Vector2(78.0, 0.0)
	val_label.add_theme_font_size_override("font_size", 13)
	val_label.add_theme_color_override("font_color", COLOR_ACCENT)
	top.add_child(val_label)

	var slider: HSlider = HSlider.new()
	slider.name = "Slider_%s" % field_name
	slider.min_value = min_val
	slider.max_value = max_val
	slider.step = step_val
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(_on_slider_changed.bind(field_name, val_label, value_format))
	row.add_child(slider)

	_slider_bindings[field_name] = {
		"slider": slider,
		"value_label": val_label,
		"format": value_format,
	}


func _add_toggle_row(parent: Control, label_text: String, field_name: String) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	parent.add_child(row)

	var name_label: Label = Label.new()
	name_label.text = label_text
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", 13)
	name_label.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	row.add_child(name_label)

	var toggle: CheckButton = CheckButton.new()
	toggle.name = "Toggle_%s" % field_name
	toggle.toggled.connect(_on_toggle_changed.bind(field_name))
	row.add_child(toggle)

	_toggle_bindings[field_name] = toggle


func _on_slider_changed(new_value: float, field_name: String, value_label: Label, value_format: String) -> void:
	if _syncing_ui or _config == null:
		return
	_config.set(field_name, new_value)
	_config.clamp_values()
	var clamped_val: float = float(_config.get(field_name))
	get_slider(field_name).set_value_no_signal(clamped_val)
	value_label.text = value_format % clamped_val
	tuning_changed.emit(_config)


func _on_toggle_changed(pressed: bool, field_name: String) -> void:
	if _syncing_ui or _config == null:
		return
	_config.set(field_name, pressed)
	_config.clamp_values()
	tuning_changed.emit(_config)


func _on_save_pressed() -> void:
	if _config == null:
		return
	UiAnimatorLib.play_button_pulse(self, _save_button, _config.ui_animations_enabled)
	var err: Error = _config.save_to_file(save_path)
	if err == OK:
		_set_status("配置已保存至 %s" % save_path, COLOR_STATUS_OK)
	else:
		_set_status("保存失败（错误码 %d）" % err, COLOR_STATUS_WARN)


func _on_reset_pressed() -> void:
	reset_to_defaults()


func reset_to_defaults() -> void:
	if _config == null:
		return
	UiAnimatorLib.play_button_pulse(self, _reset_button, _config.ui_animations_enabled)
	_config.reset_defaults()
	refresh_from_config()
	tuning_changed.emit(_config)
	_set_status("已恢复全部默认手感参数", COLOR_STATUS_OK)


func _on_close_pressed() -> void:
	set_panel_open(false)


func _set_status(message: String, color: Color) -> void:
	if _status_label == null:
		return
	_status_label.text = message
	_status_label.add_theme_color_override("font_color", color)


func _make_action_button(text_label: String, fill: Color, border: Color) -> Button:
	var btn: Button = Button.new()
	btn.text = text_label
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, 36.0)
	btn.add_theme_font_size_override("font_size", 14)
	_style_button(btn, fill, border)
	return btn


func _style_button(btn: Button, fill: Color, border: Color) -> void:
	btn.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", _make_box_style(fill, border, 1, 5))
	btn.add_theme_stylebox_override("hover", _make_box_style(fill.lightened(0.14), COLOR_ACCENT, 1, 5))
	btn.add_theme_stylebox_override("pressed", _make_box_style(fill.darkened(0.15), COLOR_ACCENT, 2, 5))


static func _make_box_style(bg: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	return style

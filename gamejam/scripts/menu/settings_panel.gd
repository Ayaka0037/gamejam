extends ColorRect

signal closed
signal feel_changed(config: FeelTuningConfigScript)

const FeelTuningConfigScript = preload("res://scripts/core/feel_tuning_config.gd")
const RenderQuality = preload("res://scripts/core/render_quality.gd")
const UI_FONT_PATH := "res://assets/fonts/KeinanMaruPopJP.ttf"
const UI_FONT_FALLBACK_PATH := "res://assets/fonts/KeinanPop.ttf"
const SHOP_FONT_PATH := "res://assets/fonts/SumrSans.ttf"
const KNOB_ICON := preload("res://assets/room_art/knob.png")

const DEFAULT_GAME_SETTINGS_PATH: String = "user://game_settings.json"
const DEFAULT_FEEL_SETTINGS_PATH: String = "user://feel_tuning.json"
const DEFAULT_VOLUME_PERCENT: float = 80.0

const COLOR_MASK: Color = Color(0.02, 0.03, 0.025, 0.62)
const COLOR_PANEL: Color = Color("#3e4f4b")
const COLOR_PANEL_ALT: Color = Color("#2e3c38")
const COLOR_BORDER: Color = Color("#6f7d6e")
const COLOR_ACCENT: Color = Color("#e8dec8")
const COLOR_TEXT: Color = Color("#f5eddb")
const COLOR_MUTED: Color = Color("#c8bfa8")
const COLOR_OK: Color = Color("#b8d8b0")
const COLOR_WARN: Color = Color("#e8b878")

const HELP_TEXT: String = "拉杆选轨：W/S 或 ↑/↓ 或拖动蓝拉杆 | 暂停：Esc / P | 剧情/制谱编辑器：F2 | 调参：F3 | 跳过对话：F6"

var feel: FeelTuningConfigScript = FeelTuningConfigScript.new()
var game_settings_path: String = DEFAULT_GAME_SETTINGS_PATH
var feel_settings_path: String = DEFAULT_FEEL_SETTINGS_PATH

var _is_open: bool = false
var _ui_built: bool = false
var _syncing_ui: bool = false
var _volume_percent: float = DEFAULT_VOLUME_PERCENT
var _fullscreen_enabled: bool = false
var _render_quality_index: int = RenderQuality.DEFAULT_QUALITY_INDEX
var _previous_focus: Control
var _open_tween: Tween

var _popup_panel: PanelContainer
var _volume_slider: HSlider
var _offset_slider: HSlider
var _quality_slider: HSlider
var _animations_toggle: CheckButton
var _fullscreen_toggle: CheckButton
var _volume_value_label: Label
var _offset_value_label: Label
var _quality_value_label: Label
var _status_label: Label
var _close_button: Button


func _init() -> void:
	name = "SettingsPanel"
	color = COLOR_MASK
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ensure_ui_built()
	_load_and_apply_settings()
	visible = _is_open


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_panel()


func _gui_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			if _popup_panel == null or not _popup_panel.get_rect().has_point(mouse_event.position):
				get_viewport().set_input_as_handled()
				_close_panel()


func set_open(opened: bool) -> void:
	_ensure_ui_built()
	if opened == _is_open:
		return

	if opened:
		_capture_previous_focus()
		_is_open = true
		visible = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		modulate.a = 1.0
		if feel.ui_animations_enabled:
			modulate.a = 0.0
			_open_tween = create_tween()
			_open_tween.tween_property(self, "modulate:a", 1.0, 0.16)
		call_deferred("_focus_first_control")
		return

	_is_open = false
	if _open_tween:
		_open_tween.kill()
	visible = false
	_release_panel_focus_and_restore()
	closed.emit()


func is_open() -> bool:
	return _is_open


func reload_feel_from_file() -> bool:
	var loaded: bool = feel.load_from_file(feel_settings_path)
	feel.clamp_values()
	_sync_controls_from_settings()
	if loaded:
		_set_status("已重新载入 F3 调参数据", COLOR_OK)
		feel_changed.emit(feel)
	return loaded


func _close_panel() -> void:
	set_open(false)


func _capture_previous_focus() -> void:
	_previous_focus = null
	if not is_inside_tree():
		return
	var viewport: Viewport = get_viewport()
	if viewport != null:
		_previous_focus = viewport.gui_get_focus_owner()


func _focus_first_control() -> void:
	if _is_open and is_instance_valid(_volume_slider):
		_volume_slider.grab_focus()


func _release_panel_focus_and_restore() -> void:
	if not is_inside_tree():
		return
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return
	var focus_owner: Control = viewport.gui_get_focus_owner()
	if focus_owner != null and is_ancestor_of(focus_owner):
		viewport.gui_release_focus()
	if is_instance_valid(_previous_focus) \
			and _previous_focus.is_inside_tree() \
			and _previous_focus.is_visible_in_tree():
		_previous_focus.grab_focus()
	_previous_focus = null


func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true
	_apply_ui_font()

	_popup_panel = PanelContainer.new()
	_popup_panel.name = "PopupPanel"
	_popup_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_popup_panel.offset_left = 28.0
	_popup_panel.offset_top = -548.0
	_popup_panel.offset_right = 528.0
	_popup_panel.offset_bottom = -28.0
	_popup_panel.custom_minimum_size = Vector2(500.0, 520.0)
	_popup_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_popup_panel.add_theme_stylebox_override(
		"panel",
		_make_box_style(COLOR_PANEL, COLOR_BORDER, 2, 8)
	)
	add_child(_popup_panel)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	_popup_panel.add_child(margin)

	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	margin.add_child(content)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	content.add_child(header)

	var title: Label = Label.new()
	title.text = "设置"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", COLOR_TEXT)
	header.add_child(title)

	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = "关闭"
	_close_button.custom_minimum_size = Vector2(72.0, 32.0)
	_close_button.focus_mode = Control.FOCUS_ALL
	_style_button(_close_button, false)
	_close_button.pressed.connect(_close_panel)
	header.add_child(_close_button)

	var subtitle: Label = Label.new()
	subtitle.text = "音频、延迟、画质与桌面显示"
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", COLOR_MUTED)
	content.add_child(subtitle)

	var separator_top: HSeparator = HSeparator.new()
	separator_top.add_theme_constant_override("separation", 1)
	content.add_child(separator_top)

	var volume_row: Dictionary = _add_slider_row(
		content,
		"主音量",
		"VolumeSlider",
		0.0,
		100.0,
		1.0,
		"%.0f%%"
	)
	_volume_slider = volume_row["slider"] as HSlider
	_volume_value_label = volume_row["value_label"] as Label
	_volume_slider.tooltip_text = "0% 为静音，100% 为主音量全开"
	_volume_slider.value_changed.connect(_on_volume_changed)

	var offset_row: Dictionary = _add_slider_row(
		content,
		"音频延迟偏移",
		"OffsetSlider",
		FeelTuningConfigScript.MIN_AUDIO_OFFSET_SEC * 1000.0,
		FeelTuningConfigScript.MAX_AUDIO_OFFSET_SEC * 1000.0,
		1.0,
		"%+.0f ms"
	)
	_offset_slider = offset_row["slider"] as HSlider
	_offset_value_label = offset_row["value_label"] as Label
	_offset_slider.tooltip_text = "负值让 BGM 延后，正值让 BGM 提前"
	_offset_slider.value_changed.connect(_on_offset_changed)

	var offset_hint: Label = Label.new()
	offset_hint.text = "负值：BGM 延后    正值：BGM 提前"
	offset_hint.add_theme_font_size_override("font_size", 12)
	offset_hint.add_theme_color_override("font_color", COLOR_MUTED)
	content.add_child(offset_hint)

	var quality_row: Dictionary = _add_slider_row(
		content,
		"渲染画质",
		"QualitySlider",
		0.0,
		2.0,
		1.0,
		"%s"
	)
	_quality_slider = quality_row["slider"] as HSlider
	_quality_value_label = quality_row["value_label"] as Label
	_quality_slider.tooltip_text = RenderQuality.quality_tooltip()
	_quality_slider.value_changed.connect(_on_quality_changed)

	var separator_middle: HSeparator = HSeparator.new()
	separator_middle.add_theme_constant_override("separation", 1)
	content.add_child(separator_middle)

	_animations_toggle = _add_toggle_row(content, "UI 动效", "AnimationsToggle")
	_animations_toggle.toggled.connect(_on_animations_toggled)

	_fullscreen_toggle = _add_toggle_row(content, "全屏显示", "FullscreenToggle")
	_fullscreen_toggle.get_parent().visible = OS.has_feature("pc")
	_fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(spacer)

	var help_panel: PanelContainer = PanelContainer.new()
	help_panel.add_theme_stylebox_override(
		"panel",
		_make_box_style(COLOR_PANEL_ALT, Color(COLOR_BORDER, 0.65), 1, 6)
	)
	content.add_child(help_panel)

	var help_margin: MarginContainer = MarginContainer.new()
	help_margin.add_theme_constant_override("margin_left", 10)
	help_margin.add_theme_constant_override("margin_right", 10)
	help_margin.add_theme_constant_override("margin_top", 8)
	help_margin.add_theme_constant_override("margin_bottom", 8)
	help_panel.add_child(help_margin)

	var help_label: Label = Label.new()
	help_label.text = HELP_TEXT
	help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_label.add_theme_font_size_override("font_size", 12)
	help_label.add_theme_color_override("font_color", COLOR_MUTED)
	help_margin.add_child(help_label)

	var footer: HBoxContainer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	content.add_child(footer)

	_status_label = Label.new()
	_status_label.text = "修改后自动保存"
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", COLOR_MUTED)
	footer.add_child(_status_label)

	var done_button: Button = Button.new()
	done_button.name = "DoneButton"
	done_button.text = "完成"
	done_button.custom_minimum_size = Vector2(92.0, 36.0)
	_style_button(done_button, true)
	done_button.pressed.connect(_close_panel)
	footer.add_child(done_button)


func _add_slider_row(
	parent: Control,
	label_text: String,
	control_name: String,
	min_value: float,
	max_value: float,
	step_value: float,
	value_format: String
) -> Dictionary:
	var row: VBoxContainer = VBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)

	var label_row: HBoxContainer = HBoxContainer.new()
	label_row.add_theme_constant_override("separation", 8)
	row.add_child(label_row)

	var name_label: Label = Label.new()
	name_label.text = label_text
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", 15)
	name_label.add_theme_color_override("font_color", COLOR_TEXT)
	label_row.add_child(name_label)

	var value_label: Label = Label.new()
	value_label.custom_minimum_size = Vector2(84.0, 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.add_theme_font_size_override("font_size", 14)
	value_label.add_theme_color_override("font_color", COLOR_ACCENT)
	label_row.add_child(value_label)

	var slider: HSlider = HSlider.new()
	slider.name = control_name
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step_value
	slider.value = clampf(0.0, min_value, max_value)
	slider.custom_minimum_size = Vector2(0.0, 26.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.focus_mode = Control.FOCUS_ALL
	for state: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		slider.add_theme_icon_override(state, KNOB_ICON)
	row.add_child(slider)

	return {
		"slider": slider,
		"value_label": value_label,
		"format": value_format,
	}


func _add_toggle_row(parent: Control, label_text: String, control_name: String) -> CheckButton:
	var row: HBoxContainer = HBoxContainer.new()
	row.custom_minimum_size = Vector2(0.0, 34.0)
	parent.add_child(row)

	var label: Label = Label.new()
	label.text = label_text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", COLOR_TEXT)
	row.add_child(label)

	var toggle: CheckButton = CheckButton.new()
	toggle.name = control_name
	toggle.focus_mode = Control.FOCUS_ALL
	row.add_child(toggle)
	return toggle


func _load_and_apply_settings() -> void:
	feel = FeelTuningConfigScript.new()
	feel.load_from_file(feel_settings_path)
	feel.clamp_values()

	var data: Dictionary = _read_json_dictionary(game_settings_path)
	_volume_percent = _read_clamped_float(
		data,
		"volume",
		DEFAULT_VOLUME_PERCENT,
		0.0,
		100.0
	)
	_fullscreen_enabled = _read_display_mode(data)
	_render_quality_index = RenderQuality.read_quality_index(data)

	_apply_volume(_volume_percent)
	_apply_fullscreen(_fullscreen_enabled)
	RenderQuality.set_quality_index(_render_quality_index, get_tree())
	_sync_controls_from_settings()


func _read_json_dictionary(path: String) -> Dictionary:
	if path.strip_edges().is_empty() or not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var source: String = file.get_as_text()
	var read_error: Error = file.get_error()
	file.close()
	if read_error != OK and read_error != ERR_FILE_EOF:
		return {}
	var parsed: Variant = JSON.parse_string(source)
	return parsed as Dictionary if parsed is Dictionary else {}


func _read_clamped_float(
	data: Dictionary,
	key: String,
	fallback: float,
	min_value: float,
	max_value: float
) -> float:
	var raw: Variant = data.get(key, fallback)
	var number: float = float(raw) if (raw is float or raw is int) else fallback
	if not is_finite(number):
		number = fallback
	return clampf(number, min_value, max_value)


func _read_display_mode(data: Dictionary) -> bool:
	var mode_value: String = str(data.get("display_mode", "")).to_lower()
	if mode_value == "fullscreen":
		return true
	if mode_value == "windowed":
		return false
	var fallback_raw: Variant = data.get("fullscreen", false)
	return bool(fallback_raw)


func _apply_volume(percent: float) -> void:
	_volume_percent = clampf(percent, 0.0, 100.0)
	var linear_volume: float = _volume_percent / 100.0
	AudioServer.set_bus_volume_db(0, linear_to_db(clampf(linear_volume, 0.0001, 1.0)))
	AudioServer.set_bus_mute(0, _volume_percent <= 0.0)


func _apply_fullscreen(enabled: bool) -> void:
	_fullscreen_enabled = enabled
	if not OS.has_feature("pc") or DisplayServer.get_name() == "headless":
		return
	var mode: DisplayServer.WindowMode = (
		DisplayServer.WINDOW_MODE_FULLSCREEN
		if enabled
		else DisplayServer.WINDOW_MODE_WINDOWED
	)
	DisplayServer.window_set_mode(mode)


func _sync_controls_from_settings() -> void:
	if not _ui_built:
		return
	_syncing_ui = true
	_volume_slider.set_value_no_signal(_volume_percent)
	_volume_value_label.text = "%.0f%%" % _volume_percent
	var offset_ms: float = clampf(
		feel.audio_offset_sec * 1000.0,
		FeelTuningConfigScript.MIN_AUDIO_OFFSET_SEC * 1000.0,
		FeelTuningConfigScript.MAX_AUDIO_OFFSET_SEC * 1000.0
	)
	_offset_slider.set_value_no_signal(offset_ms)
	_offset_value_label.text = "%+.0f ms" % offset_ms
	_quality_slider.set_value_no_signal(_render_quality_index)
	_quality_value_label.text = RenderQuality.quality_label(_render_quality_index)
	_animations_toggle.set_pressed_no_signal(feel.ui_animations_enabled)
	_fullscreen_toggle.set_pressed_no_signal(_fullscreen_enabled)
	_syncing_ui = false


func _on_volume_changed(value: float) -> void:
	if _syncing_ui:
		return
	_apply_volume(value)
	_sync_controls_from_settings()
	var saved: bool = _save_game_settings()
	_set_status(
		"音量已保存" if saved else "音量已应用，保存失败",
		COLOR_OK if saved else COLOR_WARN
	)


func _on_offset_changed(value: float) -> void:
	if _syncing_ui:
		return
	feel.audio_offset_sec = clampf(
		value / 1000.0,
		FeelTuningConfigScript.MIN_AUDIO_OFFSET_SEC,
		FeelTuningConfigScript.MAX_AUDIO_OFFSET_SEC
	)
	feel.clamp_values()
	_sync_controls_from_settings()
	var saved: bool = _save_feel_settings()
	_set_status(
		"偏移已同步到 F3 调参" if saved else "偏移已应用，保存失败",
		COLOR_OK if saved else COLOR_WARN
	)
	feel_changed.emit(feel)


func _on_animations_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	feel.ui_animations_enabled = enabled
	var saved: bool = _save_feel_settings()
	_set_status(
		"UI 动效设置已保存" if saved else "UI 动效已应用，保存失败",
		COLOR_OK if saved else COLOR_WARN
	)
	feel_changed.emit(feel)


func _on_fullscreen_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	_apply_fullscreen(enabled)
	var saved: bool = _save_game_settings()
	_set_status(
		"显示模式已保存" if saved else "显示模式已应用，保存失败",
		COLOR_OK if saved else COLOR_WARN
	)


func _on_quality_changed(value: float) -> void:
	if _syncing_ui:
		return
	_render_quality_index = RenderQuality.normalize_quality_index(roundi(value))
	RenderQuality.set_quality_index(_render_quality_index, get_tree())
	_sync_controls_from_settings()
	var saved: bool = RenderQuality.save_quality_index(_render_quality_index, game_settings_path)
	_set_status(
		"渲染画质已保存" if saved else "渲染画质已应用，保存失败",
		COLOR_OK if saved else COLOR_WARN
	)


func _save_all_settings() -> void:
	_save_game_settings()
	_save_feel_settings()


func _save_game_settings() -> bool:
	if game_settings_path.strip_edges().is_empty():
		return false
	var data: Dictionary = _read_json_dictionary(game_settings_path)
	data["volume"] = _volume_percent
	data["display_mode"] = "fullscreen" if _fullscreen_enabled else "windowed"
	data["render_quality"] = _render_quality_index
	return _write_json_dictionary(game_settings_path, data)


func _save_feel_settings() -> bool:
	if feel_settings_path.strip_edges().is_empty():
		return false
	return feel.save_to_file(feel_settings_path) == OK


func _write_json_dictionary(path: String, data: Dictionary) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var stored: bool = file.store_string(JSON.stringify(data, "  ", true))
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	return stored and (write_error == OK or write_error == ERR_FILE_EOF)


func _set_status(message: String, color: Color) -> void:
	if _status_label == null:
		return
	_status_label.text = message
	_status_label.add_theme_color_override("font_color", color)


func _style_button(button: Button, accent: bool) -> void:
	var fill: Color = Color("#1d5067") if accent else Color("#1b2d3c")
	var border: Color = COLOR_ACCENT if accent else COLOR_BORDER
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", COLOR_TEXT)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_focus_color", Color.WHITE)
	button.add_theme_stylebox_override("normal", _make_box_style(fill, border, 1, 5))
	button.add_theme_stylebox_override(
		"hover",
		_make_box_style(fill.lightened(0.14), COLOR_ACCENT, 1, 5)
	)
	button.add_theme_stylebox_override(
		"pressed",
		_make_box_style(fill.darkened(0.16), COLOR_ACCENT, 2, 5)
	)
	button.add_theme_stylebox_override(
		"focus",
		_make_box_style(Color.TRANSPARENT, COLOR_ACCENT, 2, 5)
	)


func _apply_ui_font() -> void:
	if not ResourceLoader.exists(UI_FONT_PATH):
		return
	var primary := load(UI_FONT_PATH) as Font
	if primary == null:
		return
	var fbs: Array[Font] = []
	for fb_path: String in [UI_FONT_FALLBACK_PATH, SHOP_FONT_PATH]:
		if ResourceLoader.exists(fb_path):
			var fb := load(fb_path) as Font
			if fb != null:
				fbs.append(fb)
	var font_to_use: Font = primary
	if primary is FontFile and not fbs.is_empty():
		var copy := (primary as FontFile).duplicate() as FontFile
		copy.fallbacks = fbs
		font_to_use = copy
	var t := Theme.new()
	t.default_font = font_to_use
	t.default_font_size = 16
	theme = t


static func _make_box_style(
	background: Color,
	border: Color,
	border_width: int,
	corner_radius: int
) -> StyleBox:
	if corner_radius == 5:
		return StyleBoxEmpty.new()
	var style := StyleBoxTexture.new()
	style.texture = preload("res://assets/room_art/B82.png")
	return style

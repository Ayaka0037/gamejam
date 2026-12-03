extends Control

signal action_requested(action: String, completed: bool)
signal mood_changed(mood: String)

const CHARACTERS_PER_SECOND := 32.0
const AUTO_WAIT := 1.4
const INK := Color("#f5eddb")

var animations_enabled: bool = true
var current_node_id: String = ""
var typing: bool = false
var auto_enabled: bool = false
var history: Array[Dictionary] = []

var _episode: Dictionary
var _node: Dictionary
var _character_count: float
var _auto_time: float
var _nameplate: Panel
var _speaker: Label
var _body: Label
var _indicator: Label
var _choice_scroll: ScrollContainer
var _choices: VBoxContainer
var _auto: Button
var _close: Button
var _history_panel: Panel
var _history_title: Label
var _history_scroll: ScrollContainer
var _history_entries: VBoxContainer


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	set_process(false)


func open_episode(episode: Dictionary, animate: bool, phone_call: bool = true) -> void:
	_episode = episode
	animations_enabled = animate
	auto_enabled = false
	_auto.set_pressed_no_signal(false)
	_close.text = "挂断" if phone_call else "关闭"
	_history_title.text = "通话记录" if phone_call else "独白记录"
	history.clear()
	_history_panel.hide()
	show()
	grab_focus()
	_show_node(episode["start_node"])
	set_process(true)


func hang_up() -> void:
	_end("close", false)


func advance() -> void:
	if not visible or _history_panel.visible:
		return
	if typing:
		_finish_line()
	elif not _node.has("choices"):
		if _node.has("next"):
			_show_node(_node["next"])
		else:
			_end(_node.get("action", _episode["default_end_action"]))


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if _history_panel.visible:
			_toggle_history()
		else:
			hang_up()
	elif event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		var focused := get_viewport().gui_get_focus_owner()
		if focused is BaseButton and is_ancestor_of(focused):
			return
		get_viewport().set_input_as_handled()
		advance()


func _process(delta: float) -> void:
	if _history_panel.visible:
		return
	if typing:
		_character_count += delta * CHARACTERS_PER_SECOND
		if int(_character_count) >= _body.text.length():
			_finish_line()
		else:
			_body.visible_characters = int(_character_count)
		return
	if not _indicator.visible:
		return
	_auto_time += delta
	_indicator.modulate.a = 0.74 + 0.26 * cos(_auto_time * TAU) if animations_enabled else 1.0
	if auto_enabled and _auto_time >= AUTO_WAIT:
		advance()


func _show_node(node_id: String) -> void:
	current_node_id = node_id
	var nodes: Dictionary = _episode["nodes"]
	_node = nodes[node_id]
	mood_changed.emit(_node["mood"])
	_speaker.text = _node["speaker"]
	_nameplate.visible = not _speaker.text.is_empty()
	_body.text = _node["text"]
	_body.visible_characters = 0
	_character_count = 0.0
	_auto_time = 0.0
	_indicator.hide()
	_choice_scroll.hide()
	for child: Node in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	typing = animations_enabled
	if not typing:
		_finish_line()


func _finish_line() -> void:
	typing = false
	_body.visible_characters = -1
	_auto_time = 0.0
	history.append({"speaker": _speaker.text, "text": _body.text})
	var choices: Array = _node.get("choices", [])
	_indicator.visible = choices.is_empty()
	_indicator.modulate.a = 1.0
	if choices.is_empty():
		return
	_choice_scroll.show()
	_choice_scroll.scroll_vertical = 0
	for choice: Dictionary in choices:
		var button := _button(_choices, "ChoiceButton%d" % (_choices.get_child_count() + 1),
			choice["label"], Rect2())
		button.custom_minimum_size.y = 44
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.tooltip_text = choice["label"]
		button.pressed.connect(_choose.bind(choice))


func _choose(choice: Dictionary) -> void:
	history.append({"speaker": "选择", "text": choice["label"]})
	grab_focus()
	_show_node(choice["next"])


func _end(action: String, completed: bool = true) -> void:
	if not visible:
		return
	set_process(false)
	hide()
	mood_changed.emit("neutral")
	action_requested.emit(action, completed)


func _toggle_history() -> void:
	grab_focus()
	_history_panel.visible = not _history_panel.visible
	_choice_scroll.visible = not _history_panel.visible and not typing and _node.has("choices")
	if not _history_panel.visible:
		return
	for child: Node in _history_entries.get_children():
		_history_entries.remove_child(child)
		child.queue_free()
	for entry: Dictionary in history:
		if not entry["speaker"].is_empty():
			var speaker := _label(_history_entries, "HistorySpeaker", entry["speaker"], Rect2(), 19)
			speaker.add_theme_color_override("font_color", Color("#b8cfba"))
		var line := _label(_history_entries, "HistoryLine", entry["text"], Rect2(), 23)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_theme_constant_override("line_spacing", 7)
	await get_tree().process_frame
	if _history_panel.is_visible_in_tree():
		_history_scroll.scroll_vertical = int(_history_scroll.get_v_scroll_bar().max_value)


func _set_auto(enabled: bool) -> void:
	auto_enabled = enabled
	_auto_time = 0.0
	grab_focus()


func _on_panel_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		grab_focus()
		advance()


func _build_ui() -> void:
	var shade := TextureRect.new()
	shade.name = "DialogueShade"
	shade.position = Vector2(0, 390)
	shade.size = Vector2(1323, 569)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.035, 0.065, 0.068, 0), Color(0.035, 0.065, 0.068, 0.87)])
	var gradient := GradientTexture2D.new()
	gradient.gradient = ramp
	gradient.fill_to = Vector2.DOWN
	shade.texture = gradient
	add_child(shade)

	var dialogue_panel := _panel("DialoguePanel", Rect2(72, 650, 1179, 272), Color("#192525ea"))
	dialogue_panel.gui_input.connect(_on_panel_input)
	_nameplate = Panel.new()
	_nameplate.name = "Nameplate"
	_nameplate.position = Vector2(32, 24)
	_nameplate.size = Vector2(245, 47)
	_nameplate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nameplate.add_theme_stylebox_override("panel", panel_skin(Color("#344842"), Color("#647a6f")))
	dialogue_panel.add_child(_nameplate)
	_speaker = _label(_nameplate, "SpeakerLabel", "", Rect2(12, 0, 221, 47), 23)
	_speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speaker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_body = _label(dialogue_panel, "BodyTextLabel", "", Rect2(45, 94, 1089, 120), 29)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_body.add_theme_constant_override("line_spacing", 9)
	_indicator = _label(dialogue_panel, "ContinueIndicator", "▼", Rect2(1080, 217, 58, 32), 21)
	_indicator.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_indicator.add_theme_color_override("font_color", Color("#bbd4b3"))

	_auto = _button(dialogue_panel, "AutoButton", "自动", Rect2(721, 25, 94, 45))
	_auto.toggle_mode = true
	_auto.toggled.connect(_set_auto)
	_button(dialogue_panel, "LogButton", "记录", Rect2(825, 25, 94, 45)).pressed.connect(_toggle_history)
	_button(dialogue_panel, "SkipButton", "跳过", Rect2(929, 25, 94, 45)).pressed.connect(
		func() -> void: _end(_episode["default_end_action"]))
	_close = _button(dialogue_panel, "CloseButton", "挂断", Rect2(1033, 25, 110, 45))
	_close.pressed.connect(hang_up)

	_choice_scroll = _scroll(self, "ChoiceScroll", Rect2(350, 490, 623, 140))
	_choices = VBoxContainer.new()
	_choices.name = "ChoicesContainer"
	_choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choices.add_theme_constant_override("separation", 10)
	_choice_scroll.add_child(_choices)
	_choice_scroll.hide()

	_history_panel = _panel("HistoryPanel", Rect2(250, 178, 823, 452), Color("#1d2a2afc"))
	_history_title = _label(_history_panel, "HistoryTitle", "", Rect2(30, 20, 300, 46), 25)
	_button(_history_panel, "CloseHistoryButton", "关闭记录", Rect2(659, 22, 135, 42)).pressed.connect(_toggle_history)
	_history_scroll = _scroll(_history_panel, "HistoryScroll", Rect2(31, 80, 760, 342))
	_history_entries = VBoxContainer.new()
	_history_entries.name = "HistoryEntries"
	_history_entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_history_entries.add_theme_constant_override("separation", 11)
	_history_scroll.add_child(_history_entries)
	_history_panel.hide()


func _panel(node_name: String, bounds: Rect2, color: Color) -> Panel:
	var panel := Panel.new()
	panel.name = node_name
	panel.position = bounds.position
	panel.size = bounds.size
	panel.add_theme_stylebox_override("panel", panel_skin(color, Color("#728a79")))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	return panel


func _scroll(parent: Control, node_name: String, bounds: Rect2) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = node_name
	scroll.position = bounds.position
	scroll.size = bounds.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	parent.add_child(scroll)
	return scroll


func _label(parent: Control, node_name: String, caption: String, bounds: Rect2, font_size: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = caption
	label.position = bounds.position
	label.size = bounds.size
	label.clip_text = true
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", INK)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _button(parent: Control, node_name: String, caption: String, bounds: Rect2) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = caption
	button.position = bounds.position
	button.size = bounds.size
	skin_button(button)
	parent.add_child(button)
	return button


static func panel_skin(fill: Color, edge: Color, radius: int = 8) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	return style


static func skin_button(button: Button) -> void:
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 19)
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color("#fff4ce"))
	button.add_theme_color_override("font_disabled_color", Color("#8f9a90"))
	button.add_theme_stylebox_override("normal", panel_skin(Color("#273932"), Color("#577064")))
	button.add_theme_stylebox_override("hover", panel_skin(Color("#384f42"), Color("#91a989")))
	button.add_theme_stylebox_override("pressed", panel_skin(Color("#48604b"), Color("#bdceaa")))
	button.add_theme_stylebox_override("hover_pressed", panel_skin(Color("#49654f"), Color("#bdceaa")))
	button.add_theme_stylebox_override("disabled", panel_skin(Color("#28302e"), Color("#484f49")))
	button.add_theme_stylebox_override("focus", panel_skin(Color.TRANSPARENT, Color("#e8d4a0")))

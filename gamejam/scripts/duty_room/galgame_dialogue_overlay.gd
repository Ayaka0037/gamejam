extends Control

signal action_requested(action: String, completed: bool)
signal mood_changed(mood: String)
signal node_changed(node: Dictionary)

const Progress = preload("res://scripts/core/progress_store.gd")
const Sfx = preload("res://scripts/core/scene_sfx.gd")
const CHARACTERS_PER_SECOND := 32.0
const DIALOGUE_FONT_PATH := "res://assets/fonts/KeinanMaruPopJP.ttf"
const DIALOGUE_FONT_FALLBACK_PATH := "res://assets/fonts/KeinanPop.ttf"
const SHOP_FONT_FALLBACK_PATH := "res://assets/fonts/SumrSans.ttf"
const V2_DIR := "res://assets/paint_v2/"
const BUBBLE_FRAME_SEC := 0.28
const MAINLINE_PHONE_RECT := Rect2(50, 504, 270, 108)
const MAINLINE_PROTAGONIST_RECT := Rect2(255, 324, 205, 114)
var pages: Array[String] = []
const TIMED_PHONE_TINT := """
shader_type canvas_item;
uniform vec4 tint : source_color = vec4(1.0);
uniform float strength : hint_range(0.0, 1.0);
void fragment() {
	float value = max(COLOR.r, max(COLOR.g, COLOR.b));
	vec3 green_ink = tint.rgb * mix(0.42, 0.94, value);
	COLOR.rgb = mix(COLOR.rgb, green_ink, strength);
}
"""
const INK := Color("#f5eddb")

var _reply_bubble_styles: Array[StyleBoxTexture] = []
var _bubble_anim_time: float = 0.0
var _bubble_frame_idx: int = -1
var _current_is_call: bool = false
var _story_dialogue_active: bool = false

var _timed_cue_active: bool = false
var _timed_cue_revealed: bool = false
var _timed_cue_bounds: Rect2
var _timed_cue_phone_style: bool = false
var _timed_cue_tint := Color.WHITE
var _timed_cue_strength := 0.0
var _timed_phone_material: ShaderMaterial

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
var _dialogue_panel: Panel
var _dev_skip_hint: Label
var _typing_sfx: AudioStreamPlayer


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_dialogue_font()
	_load_reply_bubble_frames()
	_build_ui()
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			_stop_typing_sfx()
	)
	set_process(false)


func _load_reply_bubble_frames() -> void:
	_reply_bubble_styles.clear()
	for i in range(1, 4):
		var path := "%sreply_bubble_%d.png" % [V2_DIR, i]
		var tex: Texture2D = null
		if ResourceLoader.exists(path):
			tex = load(path) as Texture2D
		else:
			var abs_p := ProjectSettings.globalize_path(path)
			if FileAccess.file_exists(abs_p):
				var img := Image.load_from_file(abs_p)
				if img != null and not img.is_empty():
					tex = ImageTexture.create_from_image(img)
		if tex != null:
			var sb := StyleBoxTexture.new()
			sb.texture = tex
			_reply_bubble_styles.append(sb)


func _apply_dialogue_font() -> void:
	if not ResourceLoader.exists(DIALOGUE_FONT_PATH):
		return
	var primary := load(DIALOGUE_FONT_PATH) as Font
	if primary == null:
		return
	var fbs: Array[Font] = []
	if ResourceLoader.exists(DIALOGUE_FONT_FALLBACK_PATH):
		var fb1 := load(DIALOGUE_FONT_FALLBACK_PATH) as Font
		if fb1 != null:
			fbs.append(fb1)
	if ResourceLoader.exists(SHOP_FONT_FALLBACK_PATH):
		var fb2 := load(SHOP_FONT_FALLBACK_PATH) as Font
		if fb2 != null:
			fbs.append(fb2)
	var font_to_use: Font = primary
	if primary is FontFile and not fbs.is_empty():
		var font_copy := (primary as FontFile).duplicate() as FontFile
		font_copy.fallbacks = fbs
		font_to_use = font_copy
	var t := Theme.new()
	t.default_font = font_to_use
	t.default_font_size = 21
	theme = t


func open_episode(episode: Dictionary, animate: bool, phone_call: bool = true) -> void:
	clear_timed_cue()
	_stop_typing_sfx()
	_episode = episode
	_story_dialogue_active = true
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
	if _timed_cue_active:
		return
	if visible:
		Sfx.play_hard_click(self)
	_end("close", false)


func skip_episode() -> void:
	if not visible or _timed_cue_active:
		return
	var end_action := str(_episode.get("default_end_action", "close"))
	_end(end_action, true)


func get_active_dialogue_rect() -> Rect2:
	if not visible or _dialogue_panel == null:
		return Rect2()
	return Rect2(_dialogue_panel.position, _dialogue_panel.size)


func configure_timed_cue(bounds: Rect2, phone_style: bool) -> void:
	_timed_cue_bounds = bounds
	_timed_cue_phone_style = phone_style
	if _timed_cue_active:
		_apply_timed_cue_layout()
	elif not _story_dialogue_active:
		hide()


func show_timed_cue(text: String) -> void:
	if _story_dialogue_active or _dialogue_panel == null:
		return
	_timed_cue_active = true
	_timed_cue_revealed = false
	pages.clear()
	_apply_timed_cue_layout()
	_nameplate.hide()
	_speaker.text = ""
	_history_panel.hide()
	_choice_scroll.hide()
	_dev_skip_hint.hide()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show()
	pages = _paginate(text, _timed_cue_page_limit())
	_next_page()
	set_process(true)


func clear_timed_cue() -> void:
	if not _timed_cue_active:
		return
	_stop_typing_sfx()
	_timed_cue_active = false
	_timed_cue_revealed = false
	pages.clear()
	typing = false
	_body.text = ""
	_body.visible_characters = -1
	_indicator.hide()
	_dialogue_panel.material = null
	_body.modulate = Color.WHITE
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(false)
	hide()


func set_timed_cue_tint(color: Color, strength: float = 1.0) -> void:
	_timed_cue_tint = color
	_timed_cue_strength = strength
	if _timed_cue_active:
		_apply_timed_cue_tint()


func _apply_timed_cue_tint() -> void:
	if not _timed_cue_phone_style:
		return
	if _timed_phone_material == null:
		var shader := Shader.new()
		shader.code = TIMED_PHONE_TINT
		_timed_phone_material = ShaderMaterial.new()
		_timed_phone_material.shader = shader
	_dialogue_panel.material = _timed_phone_material
	_timed_phone_material.set_shader_parameter("tint", _timed_cue_tint)
	_timed_phone_material.set_shader_parameter("strength", _timed_cue_strength)
	_body.modulate = Color.WHITE.lerp(_timed_cue_tint, _timed_cue_strength * 0.45)


func is_timed_cue_revealed() -> bool:
	return _timed_cue_active and _timed_cue_revealed and not typing


func _is_developer_mode() -> bool:
	return OS.has_feature("editor") or OS.has_feature("authoring") or Progress.is_chart_editor_unlocked()


func advance() -> void:
	if not visible or _history_panel.visible:
		return
	if _timed_cue_active:
		_advance_timed_cue()
		return
	if typing:
		_finish_line()
	elif not pages.is_empty():
		_next_page()
	elif not _node.has("choices"):
		if _node.has("next"):
			_show_node(_node["next"])
		else:
			_end(_node.get("action", _episode["default_end_action"]))


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if _timed_cue_active:
		return
	if event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if _history_panel.visible:
			Sfx.play_hard_click(self)
			_toggle_history()
		else:
			hang_up()
	elif event.keycode == KEY_F6 and _is_developer_mode():
		get_viewport().set_input_as_handled()
		skip_episode()
	elif event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		var focused := get_viewport().gui_get_focus_owner()
		if focused is BaseButton and is_ancestor_of(focused):
			return
		get_viewport().set_input_as_handled()
		advance()


func _process(delta: float) -> void:
	if _history_panel.visible:
		return
	# 普通对话框三帧循环，电话气泡保持静态
	if animations_enabled and not _current_is_call and _reply_bubble_styles.size() == 3:
		_bubble_anim_time += delta
		var next_idx := int(_bubble_anim_time / BUBBLE_FRAME_SEC) % 3
		if next_idx != _bubble_frame_idx:
			_bubble_frame_idx = next_idx
			var bubble := _body.get_parent() as Panel
			if bubble != null:
				bubble.add_theme_stylebox_override("panel", _reply_bubble_styles[_bubble_frame_idx])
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
	if not _timed_cue_active and auto_enabled and _auto_time >= clampf(0.9+_body.text.length()*0.115,1.9,5.5):
		advance()


var previous: Panel
var last_voice := ""

func _show_node(node_id: String) -> void:
	current_node_id = node_id
	var nodes: Dictionary = _episode["nodes"]
	_node = nodes[node_id]
	mood_changed.emit(_node["mood"])
	node_changed.emit(_node)
	if _dev_skip_hint != null:
		_dev_skip_hint.visible = _is_developer_mode()
	_speaker.text = _node["speaker"]
	_nameplate.hide()
	var bubble := _body.get_parent() as Panel
	if _body.text != "" and visible and _speaker.text != last_voice:
		if is_instance_valid(previous):
			var old := previous
			old.hide()
			old.queue_free()
		previous = Panel.new()
		previous.position = bubble.position
		previous.size = bubble.size
		previous.mouse_filter = MOUSE_FILTER_IGNORE
		previous.add_theme_stylebox_override("panel",bubble.get_theme_stylebox("panel"))
		previous.add_child(_body.duplicate())
		previous.self_modulate.a = 0.75
		add_child(previous)
		move_child(previous,0)
		var drift := previous.create_tween()
		drift.tween_property(previous,"position:y",previous.position.y+18,0.28)
		drift.tween_interval(1.25)
		drift.tween_property(previous,"modulate:a",0.0,0.38)
		drift.tween_callback(previous.queue_free)
	last_voice = _speaker.text
	var call_line := last_voice == "电话"
	_current_is_call = call_line
	_bubble_anim_time = 0.0
	_bubble_frame_idx = 0
	var bounds := MAINLINE_PHONE_RECT if call_line else MAINLINE_PROTAGONIST_RECT
	bubble.position = bounds.position
	bubble.size = bounds.size
	_body.position = Vector2(57,14) if call_line else Vector2(13,14)
	_body.size = Vector2(195,79) if call_line else Vector2(157,80)
	_indicator.position = Vector2(207,74) if call_line else Vector2(126,80)
	if not call_line and _reply_bubble_styles.size() == 3:
		bubble.add_theme_stylebox_override("panel", _reply_bubble_styles[0])
	else:
		bubble.add_theme_stylebox_override("panel", paper("B61" if call_line else "B63"))
	pages = _paginate(str(_node.text), 16 if call_line else 14)
	_next_page()

func _next_page():
	_body.text = pages.pop_front()
	_body.visible_characters = 0
	_character_count = 0.0
	_auto_time = 0.0
	_indicator.hide()
	_choice_scroll.hide()
	for child: Node in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	typing = animations_enabled and (not _timed_cue_active or not _body.text.is_empty())
	if not typing:
		_finish_line()
	elif _timed_cue_active or _speaker_uses_typewriter():
		_start_typing_sfx()


func _speaker_uses_typewriter() -> bool:
	var speaker_name := _speaker.text.strip_edges()
	return speaker_name.is_empty() or speaker_name.contains("主角")


func _resolve_timed_cue_bounds() -> Rect2:
	if _timed_cue_bounds.has_area():
		return _timed_cue_bounds
	return MAINLINE_PHONE_RECT if _timed_cue_phone_style else MAINLINE_PROTAGONIST_RECT


func _apply_timed_cue_layout() -> void:
	var cue_bounds := _resolve_timed_cue_bounds()
	_dialogue_panel.position = cue_bounds.position
	_dialogue_panel.size = cue_bounds.size
	_current_is_call = _timed_cue_phone_style
	_bubble_anim_time = 0.0
	_bubble_frame_idx = 0
	if _timed_cue_phone_style:
		_body.position = Vector2(57, 14)
		_body.size = Vector2(maxf(1.0, cue_bounds.size.x - 75.0), maxf(1.0, cue_bounds.size.y - 29.0))
		_indicator.position = Vector2(maxf(0.0, cue_bounds.size.x - 63.0), maxf(0.0, cue_bounds.size.y - 34.0))
	else:
		_body.position = Vector2(24, 14)
		_body.size = Vector2(maxf(1.0, cue_bounds.size.x - 48.0), maxf(1.0, cue_bounds.size.y - 28.0))
		_indicator.position = Vector2(maxf(0.0, cue_bounds.size.x - 43.0), maxf(0.0, cue_bounds.size.y - 35.0))
	var initial_style := paper("B61" if _timed_cue_phone_style else "B63")
	if not _timed_cue_phone_style and _reply_bubble_styles.size() == 3:
		initial_style = _reply_bubble_styles[0]
	_dialogue_panel.add_theme_stylebox_override("panel", initial_style)
	_apply_timed_cue_tint()


func _timed_cue_page_limit() -> int:
	if _timed_cue_phone_style:
		return 16
	var chars_per_line := maxi(14, int(_body.size.x / 21.0))
	var lines_per_page := maxi(1, int(_body.size.y / 23.0))
	return chars_per_line * lines_per_page


func _paginate(text: String, limit: int) -> Array[String]:
	var result: Array[String] = []
	var rest := text
	while rest.length() > limit:
		var split := limit
		for i in range(limit - 1, limit / 2, -1):
			if rest[i] in "，。！？、；…":
				split = i + 1
				break
		result.append(rest.left(split))
		rest = rest.substr(split)
	result.append(rest)
	return result


func _advance_timed_cue() -> bool:
	if typing:
		_finish_line()
		return true
	if not pages.is_empty():
		_next_page()
		return true
	return false


func _finish_line() -> void:
	_stop_typing_sfx()
	typing = false
	_body.visible_characters = -1
	_auto_time = 0.0
	if _timed_cue_active:
		_timed_cue_revealed = pages.is_empty()
		_indicator.visible = not _timed_cue_revealed
		_indicator.modulate.a = 1.0
		return
	history.append({"speaker": _speaker.text, "text": _body.text})
	var choices: Array = _node.get("choices", []) if pages.is_empty() else []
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
	_play_ui_click()
	history.append({"speaker": "选择", "text": choice["label"]})
	grab_focus()
	_show_node(choice["next"])


func _end(action: String, completed: bool = true) -> void:
	if not visible:
		return
	if _timed_cue_active:
		clear_timed_cue()
		return
	_stop_typing_sfx()
	set_process(false)
	hide()
	_body.text = ""
	_story_dialogue_active = false
	if is_instance_valid(previous): previous.queue_free()
	previous = null
	mood_changed.emit("neutral")
	action_requested.emit(action, completed)


func _toggle_history() -> void:
	grab_focus()
	_history_panel.visible = not _history_panel.visible
	if _history_panel.visible:
		_stop_typing_sfx()
	elif typing:
		_start_typing_sfx()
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
	_play_ui_click()
	auto_enabled = enabled
	_auto_time = 0.0
	grab_focus()


func _on_panel_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if _timed_cue_active:
			if _advance_timed_cue():
				_play_ui_click()
			return
		grab_focus()
		advance()
		_play_ui_click()


func _build_ui() -> void:
	var dialogue_panel := _panel("DialoguePanel", Rect2(234, 679, 315, 159), Color("#192525ea"))
	_dialogue_panel = dialogue_panel
	dialogue_panel.gui_input.connect(_on_panel_input)
	_nameplate = Panel.new()
	_nameplate.name = "Nameplate"
	_nameplate.position = Vector2(16, 3)
	_nameplate.size = Vector2(245, 47)
	_nameplate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nameplate.add_theme_stylebox_override("panel", paper("B63"))
	dialogue_panel.add_child(_nameplate)
	_nameplate.hide()
	_speaker = _label(_nameplate, "SpeakerLabel", "", Rect2(12, 0, 221, 47), 23)
	_speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speaker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_body = _label(dialogue_panel, "BodyTextLabel", "", Rect2(15, 14, 188, 99), 21)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_body.add_theme_constant_override("line_spacing", 2)
	_indicator = _label(dialogue_panel, "ContinueIndicator", "▼", Rect2(223, 118, 43, 27), 21)
	_indicator.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_indicator.add_theme_color_override("font_color", Color("#bbd4b3"))

	_auto = _button(dialogue_panel, "AutoButton", "自动", Rect2(340, 115, 0, 0))
	_auto.toggle_mode = true
	_auto.toggled.connect(_set_auto)
	_button(dialogue_panel, "LogButton", "记录", Rect2(340, 115, 0, 0)).pressed.connect(func() -> void:
		_play_ui_click()
		_toggle_history()
	)
	_button(dialogue_panel, "SkipButton", "跳过", Rect2(340, 115, 0, 0)).pressed.connect(func() -> void:
		_play_ui_click()
		skip_episode()
	)
	_close = _button(dialogue_panel, "CloseButton", "挂断", Rect2(340, 115, 0, 0))
	_close.pressed.connect(hang_up)

	_choice_scroll = _scroll(self, "ChoiceScroll", Rect2(380, 350, 580, 135))
	_choices = VBoxContainer.new()
	_choices.name = "ChoicesContainer"
	_choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choices.add_theme_constant_override("separation", 10)
	_choice_scroll.add_child(_choices)
	_choice_scroll.hide()

	_history_panel = _panel("HistoryPanel", Rect2(250, 178, 823, 452), Color("#1d2a2afc"))
	_history_title = _label(_history_panel, "HistoryTitle", "", Rect2(30, 20, 300, 46), 25)
	_button(_history_panel, "CloseHistoryButton", "关闭记录", Rect2(659, 22, 135, 42)).pressed.connect(func() -> void:
		Sfx.play_hard_click(self)
		_toggle_history()
	)
	_history_scroll = _scroll(_history_panel, "HistoryScroll", Rect2(31, 80, 760, 342))
	_history_entries = VBoxContainer.new()
	_history_entries.name = "HistoryEntries"
	_history_entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_history_entries.add_theme_constant_override("separation", 11)
	_history_scroll.add_child(_history_entries)
	_history_panel.hide()

	_dev_skip_hint = _label(self, "DevSkipHint", "[DEV] F6 跳过当前对话", Rect2(18, 684, 240, 26), 14)
	_dev_skip_hint.add_theme_color_override("font_color", Color(0.95, 0.91, 0.78, 0.78))
	_dev_skip_hint.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.75))
	_dev_skip_hint.add_theme_constant_override("shadow_offset_x", 1)
	_dev_skip_hint.add_theme_constant_override("shadow_offset_y", 1)
	_dev_skip_hint.visible = _is_developer_mode()


func _panel(node_name: String, bounds: Rect2, color: Color) -> Panel:
	var panel := Panel.new()
	panel.name = node_name
	panel.position = bounds.position
	panel.size = bounds.size
	panel.add_theme_stylebox_override("panel", paper("B63" if node_name == "DialoguePanel" else "B80"))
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
	if node_name in ["AutoButton", "LogButton", "SkipButton", "CloseButton"]:
		button.hide()
	button.position = bounds.position
	button.size = bounds.size
	skin_button(button)
	parent.add_child(button)
	return button


static func paper(id: String) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = load("res://assets/paint/" + id + ".png")
	return style


static func panel_skin(_fill: Color, _edge: Color, _radius: int = 8) -> StyleBox:
	return StyleBoxEmpty.new()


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


func _play_ui_click() -> void:
	Sfx.play_soft_click(self)


func _start_typing_sfx() -> void:
	_stop_typing_sfx()
	_typing_sfx = Sfx.play_typewriter(self)


func _stop_typing_sfx() -> void:
	if _typing_sfx != null:
		Sfx.stop(_typing_sfx)
	_typing_sfx = null


func _exit_tree() -> void:
	_stop_typing_sfx()

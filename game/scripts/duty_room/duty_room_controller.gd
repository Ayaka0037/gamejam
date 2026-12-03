extends Control

const Charts = preload("res://scripts/data/chart_loader.gd")
const Progress = preload("res://scripts/core/progress_store.gd")
const Feel = preload("res://scripts/core/feel_tuning_config.gd")
const Story = preload("res://scripts/duty_room/story_dialogue_loader.gd")
const Backdrop = preload("res://scripts/duty_room/duty_room_backdrop.gd")
const Dialogue = preload("res://scripts/duty_room/galgame_dialogue_overlay.gd")

const CANVAS := Rect2(0, 0, 1323, 959)
const LEVEL1 := "res://scenes/level1_main.tscn"
const MAIN_MENU := "res://scenes/main_menu.tscn"
const LEVEL_OPEN := Vector2(246, 79)
const LEVEL_CLOSED := Vector2(246, 45)
const OPENING := "opening"
const RETURN_HOME := "return_home_round2"

var selected_level_slot: int = 1
var feel := Feel.new()
var story_round: int = 1
var bulb_hint_active: bool = false
var play_opening_in_headless: bool = false
var monologue_chance: float = 0.75

var _episodes: Dictionary
var _monologues: Dictionary[String, PackedStringArray]
var _active_episode: String
var _controls: Control
var _bulb: Button
var _bulb_hint_time: float
var _phone: Button
var _reaction: Panel
var _reaction_text: Label
var _reaction_left: float
var _level_drawer: Panel
var _level_open: bool = false
var _level_tween: Tween
var _slot_buttons: Array[Button] = []
var _fade: ColorRect
var _transitioning: bool = false
var _focus_modes: Dictionary[Button, int] = {}
var _return_focus: Control

@onready var _backdrop: Backdrop = $Backdrop
@onready var _dialogue: Dialogue = $GalgameDialogueOverlay


func _ready() -> void:
	feel.load_from_file()
	_backdrop.motion_enabled = feel.ui_animations_enabled
	var story := Story.load_from_file()
	_episodes = story.episodes
	_monologues = story.monologues
	for error: String in story.errors:
		push_error(error)

	_controls = _control(self, "RoomControls", CANVAS)
	move_child(_controls, _dialogue.get_index())
	_build_room_controls()
	_build_level_drawer()
	_build_level_tab()
	_build_reaction()
	_update_slots()
	_dialogue.action_requested.connect(_on_dialogue_action)
	_dialogue.mood_changed.connect(_backdrop.set_mood)
	_dialogue.visibility_changed.connect(_update_room_focus)
	_backdrop.character_returned.connect(_on_character_returned)
	_fade = ColorRect.new()
	_fade.name = "SceneFade"
	_fade.color = Color.BLACK
	_fade.size = CANVAS.size
	_fade.hide()
	add_child(_fade)

	var progress := Progress.load_progress()
	story_round = progress["story_round"]
	_backdrop.set_story_round(story_round)
	if progress["pending_return_home"]:
		_open_episode(RETURN_HOME, false)
	elif not progress["opening_seen"] and (DisplayServer.get_name() != "headless" or play_opening_in_headless):
		_open_episode(OPENING, false)


func _process(delta: float) -> void:
	if _backdrop.motion_enabled != feel.ui_animations_enabled:
		_backdrop.motion_enabled = feel.ui_animations_enabled
		_bulb.queue_redraw()
		_phone.queue_redraw()
	if feel.ui_animations_enabled:
		_phone.queue_redraw()
		if bulb_hint_active:
			_bulb_hint_time += delta
			_bulb.queue_redraw()
	if _reaction_left > 0.0:
		_reaction_left = maxf(0, _reaction_left - delta)
		_reaction.visible = _reaction_left > 0.0
		_reaction.modulate.a = minf(1.0, _reaction_left / 0.4) if feel.ui_animations_enabled else 1.0


func _show_hint() -> void:
	bulb_hint_active = false
	_bulb.queue_redraw()
	if story_round >= 2:
		_show_reaction("提示：现在是休息时间。可以点一点值班员，或者等下一班车来电 / 点击左侧箭头直接发车。", 5.0)
	elif _selected_level_scene().is_empty():
		_show_reaction("提示：这个班次暂未开放。可以在上方选择第 1 关。", 5.0)
	else:
		_show_reaction("提示：电话那边有动静，先接听今天的第一通电话吧。", 5.0)


func _bulb_glow() -> float:
	if not bulb_hint_active:
		return 0.0
	return 0.65 + 0.3 * sin(_bulb_hint_time * TAU / 2.4) if feel.ui_animations_enabled else 0.65


func _think_aloud() -> void:
	if _level_open or _backdrop.character_absent or randf() >= monologue_chance:
		return
	var lines: PackedStringArray = _monologues.get("round_%d" % mini(story_round, 3), PackedStringArray())
	if not lines.is_empty():
		_show_reaction(lines[randi_range(0, lines.size() - 1)])


func _on_character_returned() -> void:
	if story_round == 3 and not _dialogue.visible and not _transitioning:
		_show_reaction("我刚才去厕所了")


func _show_reaction(caption: String, duration: float = 3.0) -> void:
	_reaction_text.text = caption
	_reaction_left = duration
	_reaction.modulate.a = 1.0
	_reaction.show()


func _toggle_level_drawer() -> void:
	if not _level_open:
		_update_slots()
	_level_open = not _level_open
	if _level_tween != null:
		_level_tween.kill()
	_level_tween = _slide(_level_drawer, _level_open, LEVEL_OPEN if _level_open else LEVEL_CLOSED)


func _slide(panel: Panel, opened: bool, destination: Vector2) -> Tween:
	if not feel.ui_animations_enabled:
		panel.position = destination
		panel.modulate.a = float(opened)
		panel.visible = opened
		return null
	panel.show()
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(panel, "position", destination, 0.24)
	tween.tween_property(panel, "modulate:a", float(opened), 0.20)
	if not opened:
		tween.chain().tween_callback(panel.hide)
	return tween


func _update_slots() -> void:
	var progress := Progress.load_progress()
	var state := "已游玩" if progress["played"] else "未游玩"
	_slot_buttons[0].text = "01 · 花园路 B1    %s    最高分 %d" % [state, progress["best_score"]]
	for slot: int in range(2, Charts.SLOT_COUNT + 1):
		var info := "待开放"
		if Charts.has_slot(slot):
			var chart := Charts.load_slot(slot)
			info = "自定义 · " + chart.data.station_name if chart.ok else "自定义谱面无效"
		_slot_buttons[slot - 1].text = "%02d · %s" % [slot, info]
	_select_slot(selected_level_slot)


func _select_slot(slot: int) -> void:
	selected_level_slot = slot
	for index: int in range(_slot_buttons.size()):
		_slot_buttons[index].set_pressed_no_signal(index + 1 == slot)


func _selected_level_scene() -> String:
	if selected_level_slot == 1 and ResourceLoader.exists(LEVEL1, "PackedScene"):
		return LEVEL1
	return ""


func _depart_selected() -> void:
	var path := _selected_level_scene()
	if path.is_empty():
		_show_reaction("第 %d 关尚未开放，无法发车。" % selected_level_slot)
	else:
		_change_scene(path)


func _call_dispatch() -> void:
	var episode_id := "slot_unopened" if _selected_level_scene().is_empty() else "level1_intro"
	_open_episode(episode_id, true)


func _open_episode(episode_id: String, phone_call: bool) -> void:
	if _transitioning or _dialogue.visible:
		return
	var episode: Dictionary = _episodes.get(episode_id, {})
	if episode.is_empty():
		_show_reaction("线路暂时接不通。" if phone_call else "暂时无法显示独白。")
		return
	if _level_open:
		_toggle_level_drawer()
	_reaction_left = 0.0
	_reaction.hide()
	_active_episode = episode_id
	_dialogue.open_episode(episode, feel.ui_animations_enabled, phone_call)


func _on_dialogue_action(action: String, completed: bool) -> void:
	var episode_id := _active_episode
	_active_episode = ""
	if action == "start_level":
		_depart_selected()
	elif episode_id == OPENING and completed:
		var error := Progress.mark_opening_seen()
		if error != OK:
			push_warning("保存开场进度失败：%s" % error_string(error))
		bulb_hint_active = true
		_bulb_hint_time = 0.0
		_bulb.queue_redraw()
	elif episode_id == RETURN_HOME:
		var error := Progress.consume_return_home()
		if error != OK:
			push_warning("保存回家进度失败：%s" % error_string(error))


func _unhandled_key_input(event: InputEvent) -> void:
	if _transitioning or _dialogue.visible or not event.pressed or event.echo or event.keycode != KEY_ESCAPE:
		return
	get_viewport().set_input_as_handled()
	if _level_open:
		_toggle_level_drawer()
	else:
		_change_scene(MAIN_MENU)


func _change_scene(path: String) -> void:
	if _transitioning or not is_inside_tree():
		return
	_transitioning = true
	_update_room_focus()
	_fade.modulate.a = 1.0
	_fade.show()
	if feel.ui_animations_enabled and DisplayServer.get_name() != "headless":
		_fade.modulate.a = 0
		var tween := create_tween()
		tween.tween_property(_fade, "modulate:a", 1.0, 0.25)
		await tween.finished
	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		_transitioning = false
		_fade.hide()
		_update_room_focus()
		_show_reaction("暂时无法切换场景。")
		push_error("无法进入 %s：%s" % [path, error_string(error)])


func _update_room_focus() -> void:
	if _dialogue.visible or _transitioning:
		if _focus_modes.is_empty():
			_return_focus = get_viewport().gui_get_focus_owner()
			for child: Node in _controls.find_children("*", "Button", true, false):
				var button := child as Button
				_focus_modes[button] = button.focus_mode
				button.focus_mode = Control.FOCUS_NONE
		return
	for button: Button in _focus_modes:
		button.focus_mode = _focus_modes[button] as Control.FocusMode
	_focus_modes.clear()
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
		_return_focus.grab_focus()
	_return_focus = null


func _build_room_controls() -> void:
	var clock := _control(_controls, "DigitalClock", Rect2(24, 24, 190, 92))
	clock.accessibility_name = "值班时钟 00:00"
	clock.draw.connect(func() -> void: _backdrop.draw_clock(clock))

	_hit_area(_controls, "AttendantHotspot", "值班员", Rect2(612, 223, 375, 529), _think_aloud)
	var arrow := _hit_area(_controls, "LeftArrowButton", "直接发车", Rect2(110, 425, 58, 70), _depart_selected)
	arrow.draw.connect(func() -> void: _backdrop.draw_arrow(arrow, _active(arrow)))
	var panel := _control(_controls, "RightControlPanel", Rect2(1075, 0, 248, 959))
	panel.draw.connect(func() -> void: _backdrop.draw_panel(panel))
	_bulb = _hit_area(panel, "LightBulbVisual", "思绪提示", Rect2(63, 61, 128, 144), _show_hint)
	_bulb.draw.connect(func() -> void: _backdrop.draw_bulb(_bulb, _bulb_glow()))
	var hint_switch := _hit_area(panel, "LightSwitchButton", "思绪提示", Rect2(53, 198, 148, 68), _show_hint)
	hint_switch.draw.connect(func() -> void: _backdrop.draw_switch(hint_switch, _active(hint_switch)))
	var pet := _hit_area(panel, "PetActionButton", "", Rect2(57, 366, 144, 102))
	pet.draw.connect(func() -> void: _backdrop.draw_hand(pet, false))
	var poke := _hit_area(panel, "PokeActionButton", "", Rect2(57, 494, 144, 102))
	poke.draw.connect(func() -> void: _backdrop.draw_hand(poke, true))
	for gesture in [pet, poke]:
		gesture.focus_mode = Control.FOCUS_NONE
		gesture.mouse_default_cursor_shape = Control.CURSOR_ARROW
	_phone = _hit_area(panel, "PhoneButton", "接听电话", Rect2(10, 710, 228, 232), _call_dispatch)
	_phone.draw.connect(func() -> void: _backdrop.draw_phone(_phone, _active(_phone)))


func _build_reaction() -> void:
	_reaction = _panel(_controls, "ReactionBubble", Rect2(268, 124, 332, 96), Color("#e8e6ce"), Color("#647664"))
	_reaction.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reaction_text = _label(_reaction, "ReactionText", "", Rect2(12, 3, 308, 90), 19)
	_reaction_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reaction_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reaction_text.add_theme_constant_override("line_spacing", 0)
	_reaction_text.add_theme_color_override("font_color", Color("#354b42"))
	_reaction.hide()


func _build_level_drawer() -> void:
	var board := Color("#27342ded")
	var edge := Color("#89947b")
	_level_drawer = _panel(_controls, "LevelSelectDrawer", Rect2(LEVEL_CLOSED, Vector2(429, 367)), board, edge)
	_label(_level_drawer, "DrawerTitle", "班次表", Rect2(20, 10, 388, 43), 23)
	for slot: int in range(1, Charts.SLOT_COUNT + 1):
		var row := _text_button(_level_drawer, "LevelSlot%d" % slot, "",
			Rect2(20, 57 + (slot - 1) * 59, 389, 50), _select_slot.bind(slot))
		row.toggle_mode = true
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_slot_buttons.append(row)
	_text_button(_level_drawer, "CollapseLevelDrawerButton", "收起", Rect2(20, 307, 109, 42), _toggle_level_drawer)
	_text_button(_level_drawer, "BackToMenuButton", "返回主菜单", Rect2(244, 307, 165, 42),
		_change_scene.bind(MAIN_MENU))
	_level_drawer.modulate.a = 0.0
	_level_drawer.hide()


func _build_level_tab() -> void:
	var tab := _text_button(_controls, "LevelSelectTab", "选择关卡", Rect2(229, 1, 301, 69), _toggle_level_drawer)
	tab.add_theme_font_size_override("font_size", 24)
	tab.add_theme_stylebox_override("normal", Dialogue.panel_skin(Color("#343936f5"), Color("#807e69"), 6))
	var cord := _hit_area(_controls, "PullCord", "拉绳 · 选择关卡", Rect2(233, 49, 30, 218), _toggle_level_drawer)
	cord.draw.connect(func() -> void:
		var color := Color("#c7bd96") if _active(cord) else Color("#383633")
		cord.draw_circle(Vector2(15, 4), 5.5, Color("#1b201e"), true, -1, true)
		cord.draw_line(Vector2(15, 6), Vector2(18, 173), color, 2, true)
		cord.draw_line(Vector2(18, 174), Vector2(17, 199), color, 4, true)
		cord.draw_circle(Vector2(17, 201), 5, color, true, -1, true)
	)


func _active(button: Button) -> bool:
	return button.is_hovered() or button.has_focus()


func _control(parent: Control, id: String, bounds: Rect2) -> Control:
	var control := Control.new()
	control.name = id
	control.position = bounds.position
	control.size = bounds.size
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(control)
	return control


func _panel(parent: Control, id: String, bounds: Rect2, fill: Color, edge: Color) -> Panel:
	var panel := Panel.new()
	panel.name = id
	panel.position = bounds.position
	panel.size = bounds.size
	panel.add_theme_stylebox_override("panel", Dialogue.panel_skin(fill, edge))
	parent.add_child(panel)
	return panel


func _label(parent: Control, id: String, caption: String, bounds: Rect2, font_size: int) -> Label:
	var label := Label.new()
	label.name = id
	label.text = caption
	label.position = bounds.position
	label.size = bounds.size
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", Dialogue.INK)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _text_button(parent: Control, id: String, caption: String, bounds: Rect2, callback: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.position = bounds.position
	button.size = bounds.size
	Dialogue.skin_button(button)
	if callback.is_valid():
		button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _hit_area(parent: Control, id: String, caption: String, bounds: Rect2, callback: Callable = Callable()) -> Button:
	var button := _text_button(parent, id, "", bounds, callback)
	button.accessibility_name = caption
	button.tooltip_text = caption
	var empty := StyleBoxEmpty.new()
	for style: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		button.add_theme_stylebox_override(style, empty)
	button.add_theme_stylebox_override("focus", empty)
	button.mouse_entered.connect(button.queue_redraw)
	button.mouse_exited.connect(button.queue_redraw)
	button.focus_entered.connect(button.queue_redraw)
	button.focus_exited.connect(button.queue_redraw)
	return button

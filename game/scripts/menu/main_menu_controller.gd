extends Control

const Assets = preload("res://scripts/core/asset_provider.gd")
const Settings = preload("res://scripts/menu/settings_panel.gd")
const Progress = preload("res://scripts/core/progress_store.gd")
const ART := "res://assets/sprites/ui/main_menu/"
const DUTY_ROOM := "res://scenes/duty_room.tscn"
const CANVAS := Rect2(0, 0, 1323, 959)
# tools/export_main_menu.py 输出的透明像素边界，热区独立于图像。
const TITLE := Rect2(120, 191, 489, 269)
const START := Rect2(402, 469, 155, 74)
const CONTINUE := Rect2(409, 555, 73, 45)
const SETTINGS := Rect2(416, 606, 64, 52)
const HIT_MARGIN := Vector2(16, 3)
const LOCKED := Color(0.75, 0.75, 0.75, 0.42)
const HIGHLIGHT := Color(1.22, 1.20, 1.08)

var continue_unlocked := false
var elapsed := 0.0
var entering := false
var buttons: Array[Button] = []
var continue_button: Button
var settings_button: Button
var quit_button: Button
var hint: Label
var hint_time := 0.0
var dust: TextureRect
var title: TextureRect
var panel: Settings
var fade: ColorRect


func _ready() -> void:
	_art(self, "Background", "bg_main_menu", CANVAS)
	dust = _art(self, "DustMotesLayer", "fx_dust_motes", CANVAS)
	title = _art(self, "TitleLogo", "title_logo_huayuanlu_b1", TITLE)
	_button("StartGameButton", "开始游戏", "btn_start_game", START, enter_level)
	continue_button = _button("ContinueButton", "继续", "btn_continue", CONTINUE, _continue_game)
	settings_button = _button("SettingsButton", "设置", "btn_settings", SETTINGS, _toggle_settings)
	hint = Label.new()
	hint.name = "ContinueHint"
	hint.text = "暂无存档，请先开始游戏"
	hint.position = Vector2(180, 603)
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_constant_override("outline_size", 5)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.hide()
	add_child(hint)
	continue_button.mouse_entered.connect(_show_locked_hint)
	quit_button = Button.new()
	quit_button.name = "QuitButton"
	quit_button.text = "退出游戏"
	quit_button.flat = true
	quit_button.position = Vector2(1195, 899)
	quit_button.size = Vector2(108, 46)
	quit_button.add_theme_color_override("font_color", Color(1, 0.95, 0.85, 0.65))
	quit_button.visible = OS.has_feature("pc") and not OS.has_feature("web")
	quit_button.pressed.connect(get_tree().quit)
	add_child(quit_button)
	panel = Settings.new()
	panel.name = "SettingsPanel"
	add_child(panel)
	panel.closed.connect(_settings_closed)
	fade = ColorRect.new()
	fade.name = "SceneFade"
	fade.color = Color.BLACK
	fade.size = CANVAS.size
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.hide()
	add_child(fade)
	refresh_progress()
	_process(0.0)


func _art(parent: Control, node_name: String, file: String, bounds: Rect2) -> TextureRect:
	var art := TextureRect.new()
	art.name = node_name
	art.texture = Assets.load_texture(ART + file + ".png")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.position = bounds.position
	art.size = bounds.size
	parent.add_child(art)
	return art


func _button(node_name: String, caption: String, file: String, bounds: Rect2, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.accessibility_name = caption
	button.flat = true
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for style in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		button.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	button.position = bounds.position - HIT_MARGIN
	button.size = bounds.size + 2 * HIT_MARGIN
	add_child(button)
	var ink := _art(button, "Artwork", file, Rect2(HIT_MARGIN, bounds.size))
	ink.pivot_offset.y = ink.size.y * 0.5
	var mark := ColorRect.new()
	mark.name = "FocusMark"
	mark.color = Color("#fff0b9")
	mark.size = Vector2(3, 24)
	mark.position = Vector2(4, (button.size.y - 24) / 2)
	mark.modulate.a = 0
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(mark)
	button.pressed.connect(action)
	buttons.append(button)
	return button


func refresh_progress() -> void:
	continue_unlocked = Progress.load_progress()["played"]
	continue_button.modulate = Color.WHITE if continue_unlocked else LOCKED
	continue_button.focus_mode = Control.FOCUS_ALL if continue_unlocked else Control.FOCUS_NONE
	if continue_unlocked:
		hint.hide()


func _show_locked_hint() -> void:
	if not continue_unlocked:
		hint_time = 2.5
		hint.show()


func _continue_game() -> void:
	if continue_unlocked:
		enter_level()
	else:
		_show_locked_hint()


func _toggle_settings() -> void:
	if panel.visible:
		panel.set_open(false)
		return
	hint.hide()
	for button in buttons:
		button.focus_mode = Control.FOCUS_NONE
	quit_button.focus_mode = Control.FOCUS_NONE
	panel.set_open(true)


func _settings_closed() -> void:
	for button in buttons:
		button.focus_mode = Control.FOCUS_ALL
	quit_button.focus_mode = Control.FOCUS_ALL
	refresh_progress()
	settings_button.grab_focus()


func _input(event: InputEvent) -> void:
	if entering or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if panel.visible:
		if event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			panel.set_open(false)
		return
	var down: bool = event.keycode in [KEY_DOWN, KEY_S]
	if not down and event.keycode not in [KEY_UP, KEY_W]:
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and get_viewport().gui_get_focus_owner() == null:
			get_viewport().set_input_as_handled()
			enter_level()
		return
	var available := buttons.filter(func(b: Button) -> bool: return b.focus_mode != Control.FOCUS_NONE)
	var index := available.find(get_viewport().gui_get_focus_owner())
	if index < 0:
		index = 0 if down else available.size() - 1
	else:
		index = posmod(index + (1 if down else -1), available.size())
	available[index].grab_focus()
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	elapsed += delta
	var animate: bool = panel.feel.ui_animations_enabled
	dust.position = Vector2(4 * sin(elapsed * 0.31), 3 * sin(elapsed * 0.24)) if animate else Vector2.ZERO
	dust.modulate.a = 0.825 + 0.175 * cos(elapsed * 0.7) if animate else 1.0
	title.position.y = TITLE.position.y + (2.5 * sin(elapsed * 0.85) if animate else 0.0)
	title.modulate.a = smoothstep(0.0, 0.55, elapsed) if animate else 1.0
	var weight := 1.0 - exp(-14.0 * delta) if animate else 1.0
	for button in buttons:
		var active := not panel.visible and (button.is_hovered() or button.has_focus())
		active = active and (button != continue_button or continue_unlocked)
		var ink := button.get_node("Artwork") as TextureRect
		ink.position = ink.position.lerp(HIT_MARGIN + Vector2(8 if active else 0, 0), weight)
		ink.scale = ink.scale.lerp(Vector2.ONE * (1.06 if active else 1.0), weight)
		ink.modulate = ink.modulate.lerp(HIGHLIGHT if active else Color.WHITE, weight)
		var mark := button.get_node("FocusMark") as ColorRect
		mark.modulate.a = lerpf(mark.modulate.a, 1.0 if active else 0.0, weight)
	if hint.visible:
		hint_time -= delta
		if hint_time <= 0 and not continue_button.is_hovered():
			hint.hide()


func enter_level() -> void:
	if entering or not is_inside_tree():
		return
	entering = true
	fade.show()
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	if DisplayServer.get_name() != "headless" and panel.feel.ui_animations_enabled:
		fade.modulate.a = 0
		var tween := create_tween()
		tween.tween_property(fade, "modulate:a", 1.0, 0.25)
		await tween.finished
	var error := get_tree().change_scene_to_file(DUTY_ROOM)
	if error != OK:
		entering = false
		fade.hide()
		push_error("进入值班室失败：%s" % error_string(error))


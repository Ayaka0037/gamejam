extends SceneTree

const Assets = preload("res://scripts/core/asset_provider.gd")
const ProgressStore = preload("res://scripts/core/progress_store.gd")

const MAIN_MENU_PATH: String = "res://scenes/main_menu.tscn"
const DUTY_ROOM_PATH: String = "res://scenes/duty_room.tscn"
const LEVEL_PATH: String = "res://scenes/level1_main.tscn"
const ART_PATH: String = "res://assets/sprites/ui/main_menu/"
const CANVAS_RECT := Rect2(0.0, 0.0, 1323.0, 959.0)
const PROGRESS_PATH: String = "user://level_progress.json"
const GAME_SETTINGS_PATH: String = "user://game_settings.json"
const FEEL_SETTINGS_PATH: String = "user://feel_tuning.json"
const PROTECTED_USER_FILES: Array[String] = [
	PROGRESS_PATH,
	PROGRESS_PATH + ".tmp",
	GAME_SETTINGS_PATH,
	FEEL_SETTINGS_PATH,
]
const MENU_ASSETS: Dictionary = {
	"Background": "bg_main_menu.png",
	"DustMotesLayer": "fx_dust_motes.png",
	"TitleLogo": "title_logo_huayuanlu_b1.png",
	"StartGameButton": "btn_start_game.png",
	"ContinueButton": "btn_continue.png",
	"SettingsButton": "btn_settings.png",
}

var _failures: int = 0
var _checks: int = 0
var _original_user_files: Dictionary = {}
var _original_audio_db: float = 0.0
var _original_audio_muted: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_capture_user_files()
	_original_audio_db = AudioServer.get_bus_volume_db(0)
	_original_audio_muted = AudioServer.is_bus_mute(0)
	_clear_test_files()

	var menu: Control = await _new_main_menu()
	if menu != null:
		await _check_menu_contract(menu)

	_finish()


func _check_menu_contract(menu: Control) -> void:
	_check(ProjectSettings.get_setting("application/run/main_scene") == MAIN_MENU_PATH,
		"项目启动场景为 main_menu.tscn")
	_check(menu.name == &"MainMenu" and menu.get_script() != null
		and menu.get_script().resource_path == "res://scripts/menu/main_menu_controller.gd",
		"启动根节点与菜单控制器正确")
	_check(menu.has_method("refresh_progress") and menu.has_method("enter_level")
		and "continue_unlocked" in menu, "菜单公开 refresh_progress、continue_unlocked、enter_level")

	var background := _find_control(menu, "Background")
	var dust := _find_control(menu, "DustMotesLayer")
	var title := _find_control(menu, "TitleLogo")
	var start_button := _find_base_button(menu, "StartGameButton") as Button
	var continue_button := _find_base_button(menu, "ContinueButton") as Button
	var settings_button := _find_base_button(menu, "SettingsButton") as Button
	var quit_button := _find_base_button(menu, "QuitButton") as Button
	var hint := _find_control(menu, "ContinueHint") as Label
	if [background, dust, title, start_button, continue_button, settings_button, quit_button, hint].has(null):
		return
	_check(background is TextureRect and dust is TextureRect and title is TextureRect,
		"背景、尘埃层、标题是 TextureRect")
	_check(start_button != null and continue_button != null and settings_button != null,
		"开始、继续、设置按钮存在")
	_check(quit_button != null and quit_button.visible, "桌面平台退出按钮存在且可见")
	_check(hint != null and hint.text == "暂无存档，请先开始游戏", "无档温和提示文案正确")

	_check(not bool(menu.get("continue_unlocked")), "无档时 continue_unlocked 为 false")
	_check(continue_button.focus_mode == Control.FOCUS_NONE and continue_button.modulate.a < 0.5,
		"无档继续按钮呈锁定态且不可聚焦")
	continue_button.mouse_entered.emit()
	await process_frame
	_check(hint.visible, "无档悬停继续按钮显示温和提示")
	continue_button.pressed.emit()
	await process_frame
	_check(current_scene == menu, "无档按下继续不会切换场景")
	var write_error := ProgressStore.mark_level_started("level1")
	menu.call("refresh_progress")
	_check(write_error == OK and menu.get("continue_unlocked"), "写入存档并刷新同一菜单后立即解锁")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PROGRESS_PATH))
	menu.call("refresh_progress")

	settings_button.pressed.emit()
	await process_frame
	var settings_panel := _find_control(menu, "SettingsPanel")
	var volume := _find_control(menu, "VolumeSlider") as HSlider
	var offset := _find_control(menu, "OffsetSlider") as HSlider
	var animations := _find_control(menu, "AnimationsToggle") as CheckButton
	var done := _find_base_button(menu, "DoneButton") as Button
	_check(settings_panel != null and settings_panel.visible, "设置弹窗可由真实按钮打开")
	if settings_panel == null:
		return
	_check(volume != null and offset != null and animations != null,
		"设置弹窗包含 VolumeSlider、OffsetSlider、AnimationsToggle")
	_check(done != null, "设置弹窗包含 DoneButton")

	if volume != null and offset != null and animations != null and done != null:
		_check(is_equal_approx(volume.value, 80.0), "默认主音量为 80%")
		_check(is_equal_approx(offset.value, 0.0), "默认音频偏移为 0ms")
		_check(animations.button_pressed, "默认 UI 动效开启")
		animations.button_pressed = false
		volume.value = 35.0
		_check(is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.35)),
			"音量滑条实时应用到 Master")
		offset.value = -40.0
		await process_frame
		await process_frame
		_check(not animations.button_pressed, "AnimationsToggle 可关闭 UI 动效")
		await _check_real_menu_assets_and_bounds(menu)
		_check(dust.position == Vector2.ZERO and title.position == Vector2(120.0, 191.0),
			"关闭动效后尘埃静止、标题坐标稳定")
		_check(_rect_within_canvas(settings_panel.get_global_rect()), "设置弹窗坐标不越界")
		done.pressed.emit()
		await process_frame
		_check(not settings_panel.visible, "DoneButton 可关闭设置弹窗")
		var game_settings := _read_json(GAME_SETTINGS_PATH)
		var feel_settings := _read_json(FEEL_SETTINGS_PATH)
		_check(FileAccess.file_exists(GAME_SETTINGS_PATH)
			and is_equal_approx(float(game_settings.get("volume", -1)), 35.0),
			"实际写入 game_settings.json 主音量")
		_check(FileAccess.file_exists(FEEL_SETTINGS_PATH)
			and is_equal_approx(float(feel_settings.get("audio_offset_sec", 99.0)), -0.04)
			and feel_settings.get("ui_animations_enabled") == false,
			"实际写入 feel_tuning.json 偏移与动效")

	start_button.pressed.emit()
	var entered_room: bool = await _wait_for_scene(DUTY_ROOM_PATH)
	_check(entered_room, "开始按钮真实切换到值班室")
	var entered_level := false
	if entered_room:
		_check(not FileAccess.file_exists(PROGRESS_PATH), "进入值班室时进度仍未写入")
		_check(_press_visible(current_scene, "PhoneButton"), "值班室可打电话")
		var body := _find_control(current_scene, "BodyTextLabel") as Label
		_check(body != null and body.is_visible_in_tree() and body.visible_characters == -1,
			"值班室沿用菜单关闭动效的设置，来电立即显示全文")
		_check(_press_visible(current_scene, "SkipButton"), "可跳过首班来电")
		entered_level = await _wait_for_scene(LEVEL_PATH)
	_check(entered_level, "首班来电切换到第一关")
	if entered_level and current_scene != null and current_scene.has_method("start_level"):
		current_scene.call("start_level")
		current_scene.call("step_simulation", 0.8)
		current_scene.call("toggle_pause")
		await process_frame
		await process_frame
		var progress := _read_json(PROGRESS_PATH)
		_check(FileAccess.file_exists(PROGRESS_PATH) and progress.get("played") == true
			and str(progress.get("last_level", "")) == "level1" and progress.has("best_score"),
			"关卡启动实际写入 level_progress.json")
		await _press_return_and_expect_menu("ReturnMenuButton", "暂停返回主菜单按钮")

	var returned_menu := current_scene as Control
	if returned_menu != null and returned_menu.name == &"MainMenu":
		var loaded_volume := _find_control(returned_menu, "VolumeSlider") as HSlider
		var loaded_offset := _find_control(returned_menu, "OffsetSlider") as HSlider
		_check(loaded_volume != null and loaded_offset != null and loaded_volume.value == 35
			and loaded_offset.value == -40, "重新进入菜单后滑条回读正确")
		_check(bool(returned_menu.get("continue_unlocked")), "返回菜单后继续游戏解锁")
		var returned_continue := _find_base_button(returned_menu, "ContinueButton") as Button
		_check(returned_continue != null and returned_continue.focus_mode == Control.FOCUS_ALL,
			"解锁后的继续按钮可聚焦")
		if returned_continue != null:
			returned_continue.pressed.emit()
			var continued_room: bool = await _wait_for_scene(DUTY_ROOM_PATH)
			_check(continued_room, "解锁的继续按钮真实切换到值班室")
			if continued_room:
				_check(_press_visible(current_scene, "LevelSelectTab"), "值班室可打开班次表")
				var slot := _find_base_button(current_scene, "LevelSlot1") as Button
				_check(slot != null and slot.text.contains("已游玩"), "班次表读取第 1 关游玩状态")
				_check(_press_visible(current_scene, "LeftArrowButton"), "左箭头可直接发车")
				var continued_level: bool = await _wait_for_scene(LEVEL_PATH)
				_check(continued_level, "直接发车真实切换到第一关")
				if continued_level:
					current_scene.call("start_level")
					current_scene.call("step_simulation", 0.8)
					current_scene.call("_on_track_finished")
					await _press_return_and_expect_menu("ResultMenuButton", "结算返回主菜单按钮")

	var final_menu := current_scene as Control
	_check(final_menu != null and final_menu.name == &"MainMenu"
		and final_menu.scene_file_path == MAIN_MENU_PATH,
		"关卡到主菜单的真实反向切换完成")
	if final_menu != null and final_menu.scene_file_path == MAIN_MENU_PATH:
		for key: Key in [KEY_ENTER, KEY_SPACE]:
			_press_key(key)
			var keyboard_room: bool = await _wait_for_scene(DUTY_ROOM_PATH)
			_check(keyboard_room, "无焦点 %s 可进入值班室" % OS.get_keycode_string(key))
			if not keyboard_room:
				break
			if key == KEY_ENTER:
				_check(_press_visible(current_scene, "CloseButton"), "关闭结算后待播的回家独白")
				_check(_press_visible(current_scene, "LevelSelectTab"), "打开关卡抽屉")
				var back_button := _find_base_button(current_scene, "BackToMenuButton")
				_check(back_button != null and back_button.get_parent().name == &"LevelSelectDrawer",
					"返回主菜单按钮位于关卡抽屉")
				_check(_press_visible(current_scene, "BackToMenuButton"), "关卡抽屉可返回主菜单")
			else:
				_press_key(KEY_ESCAPE)
			var keyboard_returned: bool = await _wait_for_scene(MAIN_MENU_PATH)
			_check(keyboard_returned, "值班室真实切回主菜单")
			if not keyboard_returned:
				break


func _press_key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		root.push_input(event, true)


func _press_visible(from: Node, node_name: String) -> bool:
	var button := _find_base_button(from, node_name)
	if button == null or button.disabled or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	return true


func _check_real_menu_assets_and_bounds(menu: Control) -> void:
	for node_name: String in MENU_ASSETS:
		var file_name: String = MENU_ASSETS[node_name]
		var path: String = ART_PATH + file_name
		var control: Control = _find_control(menu, node_name)
		_check(FileAccess.file_exists(path), "菜单素材文件存在：%s" % file_name)
		var absolute_path: String = ProjectSettings.globalize_path(path)
		var image: Image = Image.load_from_file(absolute_path)
		_check(image != null and not image.is_empty() and image.get_width() > 0 and image.get_height() > 0,
			"菜单素材真实可解码：%s" % file_name)
		if control == null:
			continue
		var texture_rect := control as TextureRect
		if node_name.ends_with("Button"):
			var button := control as Button
			texture_rect = button.get_node_or_null("Artwork") as TextureRect
		var loaded := Assets.load_texture(path)
		_check(loaded != null and texture_rect != null and texture_rect.texture == loaded
			and loaded.get_size() == Vector2(image.get_size()),
			"菜单素材已绑定 Texture2D：%s" % file_name)
		if texture_rect != null:
			_check(_rect_within_canvas(control.get_global_rect()), "节点热区在画布内：%s" % node_name)
			_check(_rect_within_canvas(texture_rect.get_global_rect()),
				"菜单素材坐标不越界：%s" % file_name)


func _press_return_and_expect_menu(button_name: String, label: String) -> void:
	var level: Node = current_scene
	var button := _find_base_button(level, button_name) if level != null else null
	_check(button != null and button.is_visible_in_tree(), "%s 在对应界面可见" % label)
	if button != null:
		button.pressed.emit()
	var returned: bool = await _wait_for_scene(MAIN_MENU_PATH)
	_check(returned, "%s 真实返回主菜单" % label)


func _new_main_menu() -> Control:
	var packed := load(MAIN_MENU_PATH) as PackedScene
	_check(packed != null, "主菜单场景可加载")
	if packed == null:
		return null
	var menu := packed.instantiate() as Control
	_check(menu != null, "主菜单场景可实例化")
	if menu == null:
		return null
	root.add_child(menu)
	current_scene = menu
	await process_frame
	await process_frame
	return menu


func _wait_for_scene(path: String, max_frames: int = 300) -> bool:
	for _frame: int in range(max_frames):
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path:
			await process_frame
			await process_frame
			return true
	return false


func _find_control(root_node: Node, node_name: String) -> Control:
	var node: Node = root_node.find_child(node_name, true, false)
	_check(node != null, "节点存在：%s" % node_name)
	return node as Control


func _find_base_button(root_node: Node, node_name: String) -> BaseButton:
	var node: Node = root_node.find_child(node_name, true, false)
	_check(node is BaseButton, "按钮节点存在：%s" % node_name)
	return node as BaseButton


func _rect_within_canvas(rect: Rect2) -> bool:
	return rect.position.x >= CANVAS_RECT.position.x \
		and rect.position.y >= CANVAS_RECT.position.y \
		and rect.end.x <= CANVAS_RECT.end.x \
		and rect.end.y <= CANVAS_RECT.end.y


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed as Dictionary if parsed is Dictionary else {}


func _capture_user_files() -> void:
	for path: String in PROTECTED_USER_FILES:
		if FileAccess.file_exists(path):
			_original_user_files[path] = {
				"exists": true,
				"bytes": FileAccess.get_file_as_bytes(path),
			}
		else:
			_original_user_files[path] = {"exists": false}


func _restore_user_files() -> bool:
	var restored: bool = true
	for path: String in PROTECTED_USER_FILES:
		var snapshot: Dictionary = _original_user_files.get(path, {"exists": false})
		if bool(snapshot.get("exists", false)):
			var file := FileAccess.open(path, FileAccess.WRITE)
			if file == null:
				restored = false
				continue
			file.store_buffer(snapshot["bytes"])
			file.flush()
			file.close()
			var expected: PackedByteArray = snapshot["bytes"]
			restored = restored and FileAccess.get_file_as_bytes(path) == expected
		else:
			if FileAccess.file_exists(path):
				var removed := DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK
				restored = restored and removed
			restored = restored and not FileAccess.file_exists(path)
	return restored


func _clear_test_files() -> void:
	for path: String in PROTECTED_USER_FILES:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("[MAIN_MENU_VERIFY] PASS: %s" % label)
	else:
		_failures += 1
		push_error("[MAIN_MENU_VERIFY] FAIL: %s" % label)


func _finish() -> void:
	var scene: Node = current_scene
	current_scene = null
	if is_instance_valid(scene):
		scene.free()
	AudioServer.set_bus_volume_db(0, _original_audio_db)
	AudioServer.set_bus_mute(0, _original_audio_muted)
	_check(_restore_user_files(), "测试后恢复受保护用户文件原字节")
	if _failures == 0:
		print("[MAIN_MENU_VERIFY] %d CHECKS, ALL CHECKS PASSED" % _checks)
		quit(0)
	else:
		push_error("[MAIN_MENU_VERIFY] %d CHECKS, %d FAILED" % [_checks, _failures])
		quit(1)

extends SceneTree

const Room = preload("res://scripts/duty_room/duty_room_controller.gd")
const Dialogue = preload("res://scripts/duty_room/galgame_dialogue_overlay.gd")
const Backdrop = preload("res://scripts/duty_room/duty_room_backdrop.gd")
const Stories = preload("res://scripts/duty_room/story_dialogue_loader.gd")
const Charts = preload("res://scripts/data/chart_loader.gd")
const Progress = preload("res://scripts/core/progress_store.gd")
const Level = preload("res://scripts/level1/level1_controller.gd")

const ROOM_PATH := "res://scenes/duty_room.tscn"
const MENU_PATH := "res://scenes/main_menu.tscn"
const LEVEL_PATH := "res://scenes/level1_main.tscn"
const CANVAS := Rect2(0, 0, 1323, 959)

var _checks: int = 0
var _failures: int = 0
var _snapshots: Dictionary[String, Variant] = {}
var _room: Room
var _dialogue: Dialogue
var _backdrop: Backdrop


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(20).timeout.connect(func() -> void:
		_check(false, "验收超时")
		_finish()
	)
	_check_story_data()
	_prepare_fixtures()
	if await _load_room(true):
		await _check_opening_and_controls()
		await _check_unopened_slot()
		if await _check_intro_and_return_home():
			await _check_scene_routes()
	_finish()


func _check_story_data() -> void:
	var result := Stories.load_from_file()
	_check(result.errors.is_empty() and result.episodes.has_all(["opening", "level1_intro", "return_home_round2", "slot_unopened"]),
		"四段内置剧情通过校验")
	for group: String in ["round_1", "round_2", "round_3"]:
		_check(not result.monologues.get(group, PackedStringArray()).is_empty(), "自言自语词库包含 %s" % group)
	var bad := Stories.parse_dict({"episodes": {"bad": {
		"start_node": "absent", "default_end_action": "bad_action", "nodes": {
			"call": {"speaker": "电话", "text": "测试", "mood": "neutral",
				"choices": [{"label": "继续", "next": "absent"}], "action": "bad_action"}
		}
	}}, "monologues": {"round_2": ["有效台词", 42]}})
	_check(bad.errors.size() == 6 and bad.episodes.is_empty() and bad.monologues.is_empty(),
		"拒绝无效节点引用、动作、互斥字段和非文本自言自语")


func _prepare_fixtures() -> void:
	var paths: Array[String] = [Progress.SAVE_PATH, Progress.SAVE_PATH + ".tmp", Charts.slot_path(2) + ".tmp"]
	for slot: int in range(2, 5):
		paths.append(Charts.slot_path(slot))
	for path: String in paths:
		_snapshots[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null

	var legacy := FileAccess.open(Progress.SAVE_PATH, FileAccess.WRITE)
	_check(legacy != null and legacy.store_string('{"played":true,"last_level":"level1","best_score":570}'), "准备旧存档")
	if legacy != null:
		legacy.close()
	var progress := Progress.load_progress()
	_check(progress["played"] and progress["last_level"] == "level1" and progress["best_score"] == 570,
		"旧存档保留游玩记录")
	_check(progress["story_round"] == 1 and not progress["opening_seen"] and not progress["pending_return_home"],
		"旧存档补齐三个剧情字段的默认值")

	var chart := Charts.load_from_file("res://data/level1_chart.json")
	if chart.ok:
		chart.data.station_name = "测试班次"
	_check(chart.ok and Charts.save_slot(2, chart.data) == OK, "准备第 2 槽已有自定义谱面的存档")
	var empty_path := Charts.slot_path(3)
	if FileAccess.file_exists(empty_path):
		_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(empty_path)) == OK, "清空第 3 槽样本")
	var invalid_slot := FileAccess.open(Charts.slot_path(4), FileAccess.WRITE)
	_check(invalid_slot != null and invalid_slot.store_string("{}"), "准备第 4 槽无效谱面样本")


func _load_room(play_opening: bool = false) -> bool:
	if play_opening:
		var packed := load(ROOM_PATH) as PackedScene
		_check(packed != null, "值班室场景可加载")
		if packed == null:
			return false
		var room := packed.instantiate() as Room
		room.play_opening_in_headless = true
		root.add_child(room)
		current_scene = room
	else:
		_check(change_scene_to_file(ROOM_PATH) == OK, "值班室场景可加载")
	return await _bind_room()


func _bind_room() -> bool:
	var loaded := await _wait_for_scene(ROOM_PATH)
	_room = current_scene as Room
	_check(loaded and _room != null and _room.name == &"DutyRoom" and _room.get_rect() == CANVAS,
		"值班室根节点与 1323 × 959 画布正确")
	if not loaded or _room == null:
		return false
	_backdrop = _room.get_node_or_null("Backdrop") as Backdrop
	_dialogue = _room.get_node_or_null("GalgameDialogueOverlay") as Dialogue
	_check(_backdrop != null and _dialogue != null, "场景包含分层绘画与 Galgame 覆盖层")
	return _backdrop != null and _dialogue != null


func _check_opening_and_controls() -> void:
	_check(_room.selected_level_slot == 1 and _backdrop.story_round == 1 and not _backdrop.character_absent,
		"默认选择第 1 关且值班员在座")
	_check(_backdrop.get_pose() == Backdrop.Pose.UPRIGHT, "第 1 回合保持抱胸坐姿")
	_check(_dialogue.get_global_rect() == CANVAS and _dialogue.mouse_filter == Control.MOUSE_FILTER_STOP,
		"对话层铺满画布并阻断底层鼠标")
	_check_line("我需要做点什么，比如工作。", "")
	_click(_button("LightBulbVisual").get_global_rect().get_center())
	_check(not _control("ReactionBubble").visible and _button("LightBulbVisual").focus_mode == Control.FOCUS_NONE,
		"开场独白期间灯泡无法夺取鼠标与键盘焦点")
	_finish_line()
	_key(KEY_SPACE)
	_check_line("我的思绪混乱，所以应该去找个灯泡，这样就能拿到提示。", "")
	_finish_line()
	_check(not Progress.load_progress()["opening_seen"] and not _room.bulb_hint_active,
		"第二句结束前不写入开场标志")
	_key(KEY_SPACE)
	var progress := Progress.load_progress()
	_check(not _dialogue.visible and progress["opening_seen"] and progress["best_score"] == 570
		and _room.bulb_hint_active, "开场两句播完后关闭对话、保存进度并高亮灯泡")
	_room.feel.ui_animations_enabled = true
	var glow := _room._bulb_glow()
	await create_timer(0.3).timeout
	_check(_room._bulb_glow() != glow, "灯泡高亮以呼吸节奏变化")

	var clock := _control("DigitalClock")
	_check(clock.get_global_rect() == Rect2(24, 24, 190, 92)
		and not clock.get_global_rect().intersects(_control("LevelSelectTab").get_global_rect()), "数字时钟完整露出")
	_check(_control("RightControlPanel").get_global_rect() == Rect2(1075, 0, 248, 959), "右侧控制栏位置正确")
	_check(_control("PhoneButton").get_global_rect() == Rect2(1085, 710, 228, 232), "电话热区位置正确")
	_check_bounds(_room)
	for button_name: String in ["PetActionButton", "PokeActionButton"]:
		_press(button_name)
		_check(not _dialogue.visible and not _control("ReactionBubble").visible and current_scene == _room,
			"%s 静默点击" % button_name)
	_press("LightBulbVisual")
	_check(_reaction_contains("先接听今天的第一通电话吧。") and not _room.bulb_hint_active and _room._bulb_glow() == 0.0,
		"点击灯泡显示来电提示并清除呼吸高亮")
	_press("LightSwitchButton")
	_check(_reaction_contains("电话那边有动静") and _room.find_child("NightFilter", true, false) == null,
		"下方开关显示相同提示，场景没有夜班滤镜")
	await create_timer(1.05).timeout
	_check(clock.accessibility_name == "值班时钟 00:00", "数字时钟安静显示 00:00")
	_room.monologue_chance = 1.0
	_press("AttendantHotspot")
	_check_monologue("round_1")


func _check_unopened_slot() -> void:
	var drawer := _control("LevelSelectDrawer")
	_press("PullCord")
	_check(drawer.visible and drawer.position.y < Room.LEVEL_OPEN.y, "拉绳启动关卡抽屉动效")
	await create_timer(0.28).timeout
	_check(drawer.position.is_equal_approx(Room.LEVEL_OPEN), "关卡抽屉滑到展开位置")
	_check(_button("BackToMenuButton").get_parent() == drawer and _control("SideDrawer") == null
		and _control("DirectDepartureButton") == null, "返回主菜单在关卡抽屉底部，左侧无旧抽屉或重复发车按钮")
	_check(_button("LevelSlot1").text.contains("已游玩") and _button("LevelSlot1").text.contains("570"),
		"第 1 槽显示原游玩状态和最高分")
	_check(_button("LevelSlot2").text.contains("自定义 · 测试班次")
		and _button("LevelSlot3").text.contains("待开放") and _button("LevelSlot4").text.contains("谱面无效"),
		"保留已有自定义谱面状态")
	_check_bounds(_room)
	_press("LevelSlot2")
	_press("LeftArrowButton")
	await process_frame
	_check(_room.selected_level_slot == 2 and current_scene == _room
		and _reaction_contains("第 2 关尚未开放，无法发车。"), "第 2 关有自定义谱面时仍无可发车场景")
	_room.feel.ui_animations_enabled = false
	for slot: int in range(2, 5):
		if slot > 2:
			_press("LevelSelectTab")
			_press("LevelSlot%d" % slot)
		_press("PhoneButton")
		_check_line("这个班次暂未开放。", "电话")
		_press("CloseButton")
		_check(not _dialogue.visible and current_scene == _room, "挂断第 %d 班电话后留在值班室" % slot)


func _check_intro_and_return_home() -> bool:
	_press("LevelSelectTab")
	_press("LevelSlot1")
	_room.feel.ui_animations_enabled = true
	_press("PhoneButton")
	_check_line("今天的第一辆车要发车了。", "电话")
	_check(_dialogue.typing, "电话显示打字动画")
	await create_timer(0.16).timeout
	var body := _control("BodyTextLabel") as Label
	_check(body.visible_characters > 0 and body.visible_characters < body.text.length(), "打字机逐帧显示当前台词")
	_click(Vector2(310, 785))
	_press("LogButton")
	await process_frame
	_check(_dialogue.history.size() == 1 and _control("HistoryPanel").visible,
		"可查看已播出的电话台词")
	_key(KEY_ESCAPE)
	_check(_dialogue.visible and not _control("HistoryPanel").visible, "Esc 优先关闭记录")
	_key(KEY_SPACE)
	_check_line("好的，我现在会到", "")
	_finish_line()
	_key(KEY_SPACE)
	_check_line("起身开门走了", "旁白")
	_finish_line()
	_key(KEY_SPACE)
	var entered := await _wait_for_scene(LEVEL_PATH)
	_check(entered, "首班来电自然结束后进入 level1_main.tscn")
	if not entered:
		return false

	if not await _finish_run_and_return(610, 2):
		return false
	_check(_room.story_round == 2 and _backdrop.get_pose() == Backdrop.Pose.UPRIGHT,
		"第 1 次开车回家后仍保持抱胸坐姿")
	for line: String in [
		"这是我每天的工作，一天中应当有三次。没有工作时，我在这里休息。",
		"可以消磨时间，也可以做点有用的事，这取决于我想怎么做",
		"我每天都生活在这里并做这样的工作，没有特殊的理由",
	]:
		_check_line(line, "")
		_finish_line()
		_key(KEY_SPACE)
	_check(not _dialogue.visible and not Progress.load_progress()["pending_return_home"], "三句回家独白结束后消费一次性标志")
	_press("LightSwitchButton")
	_check(_reaction_contains("现在是休息时间") and _reaction_contains("点击左侧箭头直接发车"), "提示随回合进入休息语境")
	var bubble := _control("ReactionBubble")
	var reaction_text := _control("ReactionText") as Label
	_check(Rect2(250, 120, 350, 100).encloses(bubble.get_global_rect())
		and bubble.get_global_rect().encloses(reaction_text.get_global_rect())
		and reaction_text.get_line_count() > 1 and reaction_text.get_visible_line_count() == reaction_text.get_line_count(),
		"长提示在帽顶左侧自动换行并完整显示")
	_room.monologue_chance = 1.0
	_press("AttendantHotspot")
	_check_monologue("round_2")
	_backdrop.set_character_absent(true)
	_backdrop.set_character_absent(false)
	_check(not _reaction_contains("我刚才去厕所了"), "第 2 回合回座时不触发厕所台词")
	return true


func _finish_run_and_return(score: int, expected_round: int) -> bool:
	var level := current_scene as Level
	level.start_level()
	level.step_simulation(Level.STARTUP_GATE_DURATION_SEC + 0.1)
	level.score = score
	level._on_track_finished()
	await process_frame
	var progress := Progress.load_progress()
	_check(progress["story_round"] == expected_round and progress["opening_seen"] and progress["pending_return_home"]
		and progress["best_score"] >= score, "结算存档推进第 %d 回合、写入回家标志和最高分" % expected_round)
	var result_button := level.find_child("ResultDutyRoomButton", true, false) as BaseButton
	_check(result_button != null and result_button.is_visible_in_tree() and CANVAS.encloses(result_button.get_global_rect()),
		"回到值班室按钮显示在结算画布内")
	if result_button == null:
		return false
	_click(result_button.get_global_rect().get_center())
	return await _bind_room()


func _check_scene_routes() -> void:
	if not await _load_room():
		return
	_check(not _dialogue.visible and _room.story_round == 2 and not _room.bulb_hint_active,
		"读档后开场和回家独白不重复弹出")
	_press("LeftArrowButton")
	var departed := await _wait_for_scene(LEVEL_PATH)
	_check(departed, "第 1 关可从左箭头直接发车")
	if not departed:
		return

	if not await _finish_run_and_return(590, 3):
		return
	_check(_room.story_round == 3 and _backdrop.get_pose() == Backdrop.Pose.RESTING,
		"第 2 次开车回家后切换至趴桌休息姿态")
	_key(KEY_ESCAPE)
	_room.monologue_chance = 0.0
	_press("AttendantHotspot")
	_check(not _control("ReactionBubble").visible, "概率测试钩子可关闭自言自语")
	_room.monologue_chance = 1.0
	_press("AttendantHotspot")
	_check_monologue("round_3")
	var chair := _backdrop.get_node_or_null("Chair") as Node2D
	var actor := _backdrop.get_node_or_null("Attendant") as Node2D
	var pet := _backdrop.get_node_or_null("HatPet") as Node2D
	_backdrop.set_character_absent(true)
	_check(chair != null and chair.visible and actor != null and not actor.visible and pet != null and not pet.visible,
		"第 3 回合离开时只保留空椅")
	_backdrop.set_character_absent(false)
	_check(actor != null and actor.visible and pet != null and pet.visible
		and _backdrop.get_pose() == Backdrop.Pose.RESTING and _reaction_contains("我刚才去厕所了"),
		"第 3 回合回座时恢复趴桌休息姿态并显示原句")

	_press("LeftArrowButton")
	if not await _wait_for_scene(LEVEL_PATH):
		_check(false, "第 3 回合可再次发车")
		return
	if not await _finish_run_and_return(600, 4):
		return
	_check(_room.story_round == 4 and _backdrop.get_pose() == Backdrop.Pose.RELAXED,
		"第 3 次开车回家后切换至玩笔姿态")
	_key(KEY_ESCAPE)
	_backdrop.set_character_absent(true)
	_backdrop.set_character_absent(false)
	_check(not _reaction_contains("我刚才去厕所了"), "第 4 回合回座时不触发厕所台词")

	_room.feel.ui_animations_enabled = false
	_press("LevelSelectTab")
	_key(KEY_ESCAPE)
	_check(current_scene == _room and not _control("LevelSelectDrawer").visible, "Esc 优先关闭关卡抽屉")
	_press("LevelSelectTab")
	_press("BackToMenuButton")
	_check(await _wait_for_scene(MENU_PATH), "关卡抽屉的返回按钮真实切换到主菜单")
	if await _load_room():
		_key(KEY_ESCAPE)
		_check(await _wait_for_scene(MENU_PATH), "无弹窗时 Esc 真实切换到主菜单")


func _check_line(expected: String, speaker: String) -> void:
	var line := _control("BodyTextLabel") as Label
	var name_label := _control("SpeakerLabel") as Label
	_check(_dialogue.visible and line.text == expected and name_label.text == speaker
		and _control("Nameplate").visible == not speaker.is_empty(), "显示策划台词及名牌：%s" % expected)


func _finish_line() -> void:
	if _dialogue.typing:
		_key(KEY_ENTER)


func _check_monologue(group: String) -> void:
	var line := _control("ReactionText") as Label
	_check(line.is_visible_in_tree() and line.text in Stories.load_from_file().monologues[group]
		and not _dialogue.visible, "%s 自言自语显示所属词库的一句，保留自由互动" % group)


func _reaction_contains(fragment: String) -> bool:
	var label := _control("ReactionText") as Label
	return label.is_visible_in_tree() and label.text.contains(fragment)


func _press(node_name: String) -> void:
	var button := _button(node_name)
	_check(button != null and button.is_visible_in_tree() and not button.disabled, "可点击 %s" % node_name)
	if button != null:
		_click(button.get_global_rect().get_center())


func _click(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = at
		click.global_position = at
		click.pressed = pressed
		root.push_input(click, true)


func _key(value: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = value
		event.pressed = pressed
		root.push_input(event, true)


func _control(node_name: String) -> Control:
	return _room.find_child(node_name, true, false) as Control


func _button(node_name: String) -> Button:
	return _control(node_name) as Button


func _check_bounds(node: Node, clip: Rect2 = CANVAS) -> void:
	var visible_clip := clip
	if node is Control and node.is_visible_in_tree():
		var region: Rect2 = node.get_global_rect()
		if clip != CANVAS:
			region = clip.intersection(region)
		_check(not region.has_area() or CANVAS.encloses(region), "控件在画布内 %s" % node.name)
		if node is ScrollContainer:
			visible_clip = region
	for child: Node in node.get_children():
		_check_bounds(child, visible_clip)


func _wait_for_scene(path: String) -> bool:
	for _frame: int in range(45):
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path:
			await process_frame
			return true
	return false


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("[DUTY_ROOM_VERIFY] FAIL: %s" % label)


func _finish() -> void:
	for path: String in _snapshots:
		var before: Variant = _snapshots[path]
		var restored := true
		if before == null:
			if FileAccess.file_exists(path):
				restored = DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK
		else:
			var file := FileAccess.open(path, FileAccess.WRITE)
			restored = file != null and file.store_buffer(before)
			if file != null:
				file.close()
			restored = restored and FileAccess.get_file_as_bytes(path) == before
		_check(restored, "恢复受保护测试文件 %s" % path)
	if _failures == 0:
		print("[DUTY_ROOM_VERIFY] %d CHECKS, ALL CHECKS PASSED" % _checks)
	else:
		push_error("[DUTY_ROOM_VERIFY] %d CHECKS, %d FAILED" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)

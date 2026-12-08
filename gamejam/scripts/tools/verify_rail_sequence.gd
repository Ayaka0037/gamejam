extends SceneTree

const Level = preload("res://scripts/level1/level1_controller.gd")
const Loader = preload("res://scripts/data/chart_loader.gd")
const Sequence = preload("res://scripts/data/rail_sequence.gd")
const SAMPLE := "res://data/rail_sequence_example.json"
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var loaded := Loader.load_from_file(SAMPLE)
	if not _expect(loaded.ok, "示例谱面通过结构校验：" + " / ".join(loaded.errors)):
		quit(1)
		return
	var chart := loaded.data
	var roundtrip := Loader.parse_dict(Loader.to_dict(chart))
	_expect(roundtrip.ok and roundtrip.data.rail_sequence.to_dict() == chart.rail_sequence.to_dict(), "新谱面 JSON 往返")
	var seq := chart.rail_sequence
	var event := seq.events[0]
	_expect(seq.hit_intervals(event, chart.get_beat_sec(), 0.28, 2).size() == 1, "有效窗口与第 2 槽重叠")
	var route_turns := chart.route_notes(seq.planned_connections())
	_expect(route_turns.size() == 2 and is_equal_approx(route_turns[0].time_sec, 4.8) and is_equal_approx(route_turns[1].time_sec, 5.8), "路线音符使用实际弯道入口")
	var bypass := seq.planned_connections()
	bypass["42:0"] = "42:48:0:0:straight"
	_expect(chart.route_notes(bypass).is_empty(), "走直线的分支省略另一线路的转向")
	_expect(seq.mode_at(1.0) == "free" and seq.mode_at(5.0) == "guided", "段落读取自由与引导")
	var incomplete := {"show_tick":3, "pick_tick":4}
	seq.events.append(incomplete)
	_expect(seq.active_events().size() == 1, "缺点事件不创建悬崖")
	seq.events.erase(incomplete)
	_expect(seq.show_event(3.39).is_empty() and not seq.show_event(3.4).is_empty() and seq.show_event(4.8).is_empty(), "四蓝只在事件范围出现")
	var pose := seq.camera_pose(3.9)
	_expect(pose.x < 23.0 and pose.x > 0.0 and is_equal_approx(pose.z, 52.0), "水平自定义曲线和线性变焦独立")
	_expect(seq.camera_pose(4.8).x == 46.0, "曲线准确到达关键帧")
	var instance: Level = load("res://scenes/level1_main.tscn").instantiate()
	root.add_child(instance)
	var startup := instance.world_view.get_node_or_null("OrbitRailStage")
	_expect(startup != null and startup.visible, "默认谱面冷启动显示 3D 舞台")
	instance.set_chart_editor_open(true)
	var path := instance._slot_path(1)
	var stock := instance.get_chart()
	_expect(instance._write_chart_slot(stock, 1), "第 1 关先写入原始谱面")
	var old_file := FileAccess.get_file_as_string(path)
	instance._load_rail_example(true)
	var editor := instance.get_chart_editor()
	var panel = editor._rail_panel
	var custom := instance.get_chart()
	panel._event = {"show_tick":34}
	_expect(instance._write_chart_slot(custom, 1), "不完整的选轨组可以覆盖旧谱面")
	var draft := Loader.load_from_file(path)
	_expect(FileAccess.get_file_as_string(path) != old_file and draft.ok
		and draft.data.rail_sequence.events.size() == 2 and draft.data.rail_sequence.active_events().size() == 1
		and not draft.warnings.is_empty(), "草稿可读回，局内只启用完整选轨组")
	var complete: Dictionary = custom.rail_sequence.active_events()[0]
	panel._event = complete.duplicate(true)
	panel._event_index = custom.rail_sequence.events.find(complete)
	panel._event.puzzle = false
	panel.select_mode(1)
	panel._mode_end.value = 3.0
	panel.show_page(2)
	panel._select_key(2)
	panel._angles[0].value = 9.0
	var overwritten := instance._write_chart_slot(custom, 1)
	_expect(overwritten, "覆盖第 1 关时提交还未单独保存的控件 · " + editor._status_message)
	_expect(instance._read_chart_file(path, "读取覆盖的第 1 关"), "第 1 关在编辑器可读回")
	var reloaded := instance.get_chart()
	_expect(reloaded.rail_sequence.sections.size() == custom.rail_sequence.sections.size()
		and not bool(reloaded.rail_sequence.active_events()[0].puzzle)
		and is_equal_approx(float(reloaded.rail_sequence.modes[0].end), 3.0)
		and is_equal_approx(float(reloaded.rail_sequence.cameras[1].yaw), 9.0),
		"重读后轨道、选轨草稿、段落草稿和镜头草稿都已写入")
	instance._load_rail_example(true)
	var loaded_scene := instance.get_chart()
	var authored := loaded_scene.rail_sequence
	editor._rail_panel.show_page(0)
	_expect(editor._top_view.visible and not instance.rhythm_chart.visible, "轨道页只显示俯视地图")
	_expect(editor._top_view.sections.size() == authored.sections.size(), "俯视图展示全局几何")
	var detached: Dictionary = authored.section_at(0, 1)
	var detached_index := authored.sections.find(detached)
	editor._rail_panel._section = detached
	editor._rail_panel._delete_section()
	_expect(not editor._top_view.sections.has(detached) and not startup.map_sections.has(detached), "删轨后俯视和3D立即移除")
	authored.sections.insert(detached_index, detached)
	editor._rail_panel._edit()
	var frames := authored.cameras.duplicate()
	authored.cameras.clear()
	instance.scrub_to_time(4.15)
	var fixed_rotation: Basis = startup._camera.global_basis
	instance.scrub_to_time(4.40)
	_expect(startup._camera.global_basis.is_equal_approx(fixed_rotation), "车辆进弯时摄像机不随车身旋转")
	authored.cameras.assign(frames)
	if DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://rail-top-edit.png")
	_expect(instance._write_chart_slot(loaded_scene, 2), "保存到第二关")
	_expect(instance._write_chart_slot(loaded_scene, 2), "可原子覆盖第二关")
	_expect(instance._read_chart_file(instance._slot_path(2), "已读取第二关"), "读取第二关")
	_expect(instance.get_chart().rail_sequence.route_authored, "关卡槽位保存路线选择")
	_expect(not FileAccess.file_exists(instance._slot_path(3)), "第二关保存不影响第三关")
	instance.restart_level()
	instance._show_level_picker()
	_expect(instance._level_picker.visible and instance._level_picker.get_child(0).get_child_count() == 4, "待机可打开四关选择")
	instance._select_level(2)
	_expect(instance._active_slot == 2 and instance.get_chart().rail_sequence.route_authored, "待机直接载入二号槽")
	instance._select_level(4)
	_expect(instance._active_slot == 4 and instance.is_chart_editor_open() and instance.get_chart().rail_sequence.sections.size() == 1,
		"空的四号关卡可直接进入单轨制谱")
	instance._select_level(2)
	instance.set_chart_editor_open(true)
	editor._rail_panel.show_page(0)
	var map_span: Vector2 = editor._top_view._depth()
	editor._top_view._zoom(250.0, 2.0)
	var tighter: Vector2 = editor._top_view._depth()
	_expect(tighter.y - tighter.x < map_span.y - map_span.x, "俯视图可以放大")
	var strip: Control = editor._rail_panel._map
	strip._pinch(200.0, 2.0)
	var strip_window: Vector2 = strip._time_window()
	_expect(strip_window.y - strip_window.x < instance.audio_clock.get_duration_sec(), "轨道长条可以放大")
	_expect(not instance.metronome.visible, "顶部节拍器删除")
	editor._on_rail_marker_selected("camera", 1, 3.0)
	_expect(editor._rail_panel.is_camera_open() and is_equal_approx(float(editor._rail_panel._key.time), 3.0), "点时间轴镜头直接选中关键帧")
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.relative = Vector2(15, 0)
	_expect(editor._rail_panel.adjust_camera(drag), "镜头视口支持左键拖动")
	editor._rail_panel._zoom_camera(-3.0)
	var gesture := InputEventPanGesture.new()
	gesture.delta = Vector2(4, -3)
	_expect(not editor._rail_panel.adjust_camera(gesture), "普通双指滑动不平移")
	gesture.shift_pressed = true
	_expect(editor._rail_panel.adjust_camera(gesture), "Shift 加双指事件平移镜头")
	var pinch := InputEventMagnifyGesture.new()
	pinch.factor = 1.1
	var initial_fov: float = editor._rail_panel.manual_pose.z
	_expect(editor._rail_panel.adjust_camera(pinch) and editor._rail_panel.manual_pose.z < initial_fov, "双指捏合改变焦距")
	_expect(editor._rail_panel.manual_pan.is_finite() and not editor._rail_panel.manual_pan.is_zero_approx(), "平移预览保存屏幕平面偏移")
	editor._rail_panel._commit_pose()
	_expect(not instance.get_chart().rail_sequence.camera_pan(3.0).is_zero_approx(), "保存关键帧平移量")
	editor._rail_panel._select_key(2)
	editor._rail_panel._set_curve_mode(0)
	var linear_yaw: float = instance.get_chart().rail_sequence.camera_pose(3.9).x
	editor._rail_panel._set_curve_mode(3)
	_expect(editor._rail_panel._curve.curve.mode == "custom", "切换自定义时立刻显示控制柄")
	await process_frame
	var graph: Control = editor._rail_panel._curve
	var handle: Vector2 = graph.get_global_rect().position + graph._position(graph._coordinates(1))
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = handle
	press.global_position = handle
	press.pressed = true
	root.push_input(press, true)
	var pull := InputEventMouseMotion.new()
	pull.position = handle + Vector2(30, 44)
	pull.global_position = pull.position
	pull.relative = Vector2(30, 44)
	pull.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(pull, true)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = pull.position
	release.global_position = release.position
	root.push_input(release, true)
	_expect(instance.get_chart().rail_sequence.cameras[1].curves.yaw.has("y1"), "视口真实输入可拖动曲线控制柄")
	_expect(not is_equal_approx(instance.get_chart().rail_sequence.camera_pose(3.9).x, linear_yaw), "控制柄改变实际插值")
	instance.get_chart().rail_sequence.cameras[1].pan_x = 0.0
	instance.get_chart().rail_sequence.cameras[1].pan_y = 0.0
	instance.scrub_to_time(3.9)
	await process_frame
	var orbit := instance.world_view.get_node_or_null("OrbitRailStage")
	if _expect(orbit != null and orbit.visible, "F2 预览使用实际摄像机"):
		_expect(is_equal_approx(orbit.get_orbit_distance(), 8.0), "变焦后摄像机与车头距离固定")
		var pos: Vector2 = instance.world_view.get_switchman_position()
		instance.scrub_to_time(4.55)
		_expect(instance.world_view.get_switchman_position() == pos, "扳道工在屏幕原处")
	if DisplayServer.get_name() != "headless":
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://rail-editor-preview.png")
	instance.set_chart_editor_open(false)
	instance.start_level()
	instance.step_simulation(1.0)
	instance.step_simulation(1.75)
	instance.submit_lever_input("right")
	_expect(instance.current_lane == 1, "自由段离开谱面时刻也可转向")
	instance.submit_lever_input("left")
	instance.step_simulation(1.60)
	instance.submit_lever_input("right")
	_expect(instance.current_lane == 0, "引导段无提示时转向键无效")
	_expect(not instance.track_slots.visible, "发车后四蓝尚未出现")
	instance.step_simulation(0.05)
	_expect(instance.track_slots.visible, "出现点后显示四蓝")
	_expect(not instance.rhythm_chart.visible and not instance._route_map.puzzle_hint.is_empty(), "拼图段用地图提示替代谱面")
	_expect(orbit._gap_meshes[48].visible and not orbit._broken_meshes[48].visible, "抵达前全幅地面完整")
	instance.step_simulation(0.8)
	var played_at: float = instance.get_audio_clock().get_song_time_sec()
	instance.submit_lever_input("left")
	_expect(instance._rail_pending.has(48) and not instance._rail_decisions.has(48), "拐点收到拉杆，断点尚未结算（%.2f）" % played_at)
	instance.step_simulation(0.62)
	_expect(instance._rail_decisions.get(48) == "hit", "通过断点时接轨")
	_expect(instance.track_slots.rail_candidates.is_empty() and instance.rhythm_chart.visible, "拼图结束恢复谱面")
	_expect(orbit._deck_meshes[48].visible, "成功接轨显示全幅预制板")
	instance.step_simulation(0.61)
	_expect(instance.resolved_prop_ids.get("prop_02") == "hit" and instance.resolved_prop_ids.get("prop_03") == "avoided", "左轨杂草撞掉，原轨蝙蝠避开")
	instance.step_simulation(0.8)
	_expect(instance.get_hazard_state() == Level.HazardState.NORMAL, "普通拐点漏按不会掉崖")
	if orbit != null:
		_expect(orbit.visible and orbit._gap_meshes[48].visible and not orbit._broken_meshes[48].visible, "成功接轨显示完整模型")
		_expect(not orbit._prop_nodes["prop_02"].visible and orbit._prop_nodes["prop_03"].visible, "画面移除撞到的杂草")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://rail-game-preview.png")
	instance.restart_level()
	instance.start_level()
	instance.step_simulation(1.0)
	instance.step_simulation(4.22)
	instance.submit_lever_input("right")
	instance.step_simulation(0.7)
	_expect(instance._rail_decisions.get(48) == "miss" and instance.wrong_count == 1, "方向错在断点按原规则失败")
	instance.step_simulation(0.2)
	_expect(orbit._train.position.y < -0.5, "列车在断口实际下降")
	if orbit != null:
		_expect(not orbit._gap_meshes[48].visible and not orbit._deck_meshes[48].visible and orbit._broken_meshes[48].visible and orbit._broken_meshes[48].get_child_count() >= 4, "失败时整个轨道横截面打开")
	instance.set_chart_editor_open(true)
	var sequence := instance.get_chart().rail_sequence
	sequence.sections.clear()
	sequence.events.clear()
	sequence.route_choices.clear()
	sequence.route_authored = false
	sequence.map_authored = false
	editor._rail_panel._edit()
	editor._rail_panel.show_page(0)
	editor._rail_panel.activate_map_point(Vector3(0, 0, -2.0 * Sequence.SPEED), Vector2(500, 380))
	_expect(editor._rail_panel._map_menu.visible, "双击行车点打开左右转菜单")
	editor._rail_panel._map_menu.hide()
	editor._rail_panel._create_bend(Vector3(0, 0, -2.0 * Sequence.SPEED), -1, true)
	_expect(sequence.outgoing(20, 0).size() == 2, "保留原轨时入口形成直行加转向两支")
	var options := sequence.outgoing(20, 0)
	for option in options:
		if option.shape == "left":
			editor._rail_panel._section = option
			editor._rail_panel._choose_route_section()
			break
	editor._rail_panel.show_page(1)
	editor._rail_panel.activate_map_point(Vector3(-Sequence.LANE_WIDTH, 0, -3.5 * Sequence.SPEED), Vector2.ZERO)
	_expect(sequence.events.size() == 1 and int(sequence.events[0].pick_tick) == 20 and int(sequence.events[0].break_tick) == 35, "选断点时从同一路线的真实弯道入口自动生成三点")
	_expect(editor._rail_panel.event_map_points().size() == 3, "三点都显示在地图上")
	instance.audio_clock.stop_and_reset()
	instance.queue_free()
	await create_timer(0.2).timeout
	if failures == 0:
		print("[RAIL_SEQUENCE] ALL CHECKS PASSED")
	quit(0 if failures == 0 else 1)


func _expect(ok: bool, detail: String) -> bool:
	if not ok:
		failures += 1
		push_error("[RAIL_SEQUENCE] " + detail)
	return ok


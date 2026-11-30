extends SceneTree

const Level = preload("res://scripts/level1/level1_controller.gd")
const Chart = preload("res://scripts/data/chart_data.gd")
const ChartLoader = preload("res://scripts/data/chart_loader.gd")
const FeelTuning = preload("res://scripts/core/feel_tuning_config.gd")
const ProceduralTrack = preload("res://scripts/level1/procedural_track_layer.gd")
const DynamicsFx = preload("res://scripts/level1/train_dynamics_fx.gd")
const Metronome = preload("res://scripts/level1/metronome_control.gd")

const SCENE_PATH: String = "res://scenes/level1_main.tscn"
const PREFIX: String = "[V2_FEATURES_VERIFY]"

var _failures: int = 0
var _beats: Array[int] = []


func _initialize() -> void:
	_run_checks.call_deferred()


func _run_checks() -> void:
	var orphan_count: int = Node.get_orphan_node_ids().size()
	var chart_hash: String = _file_hash(Level.CHART_PATH)
	var tuning_hash: String = _file_hash(FeelTuning.DEFAULT_PATH)
	var scene: PackedScene = load(SCENE_PATH) as PackedScene
	if not _check(scene != null, "加载真实主场景"):
		_finish(null)
		return
	var instance: Node = scene.instantiate()
	var level: Level = instance as Level
	if not _check(level != null, "主场景挂载关卡控制器"):
		_finish(instance)
		return
	root.add_child(level)

	var world := level.world_view
	var track: ProceduralTrack = world.get_procedural_track_layer() as ProceduralTrack if world != null else null
	var dynamics: DynamicsFx = world.get_dynamics_fx() as DynamicsFx if world != null else null
	var bgm: AudioStreamPlayer = level.audio_clock.get_node_or_null("BGM") as AudioStreamPlayer if level.audio_clock != null else null
	if _check(track != null and dynamics != null and bgm != null and level.get_chart() != null
			and level.map_tracker != null and level.track_slots != null and level.blue_lever != null
			and level.get_chart_editor() != null and level.get_tuning_panel() != null
			and level.get_metronome() != null and level.get_feel_tuning() != null, "场景组件完整挂载"):
		_check(level.map_tracker.get_route_point_count() > 6, "地图从真实谱面生成路径")
		_check(track.get_slice_count() >= 40, "程序化轨道至少 40 个切片")
		level.metronome.beat_triggered.connect(func(index: int, _accent: bool) -> void: _beats.append(index))
		_check_editor(level, track, bgm)
		_check_metronome(level, bgm)
		_check_tuning(level, dynamics)

	if level.audio_clock != null:
		# Allow queued playbacks to reach the mixer before stopping the players.
		await create_timer(0.15).timeout
		for child: Node in level.audio_clock.get_children():
			if child is AudioStreamPlayer:
				child.stop()
		await create_timer(0.05).timeout
	level.free()
	await process_frame
	await process_frame
	_check(Node.get_orphan_node_ids().size() == orphan_count, "关卡节点已释放")
	_check(get_processed_tweens().is_empty(), "关卡动效已清理")
	_check(_file_hash(Level.CHART_PATH) == chart_hash, "磁盘谱面内容保持原样")
	_check(_file_hash(FeelTuning.DEFAULT_PATH) == tuning_hash, "用户调参文件保持原样")
	_finish(null)


func _check_editor(level: Level, track: ProceduralTrack, bgm: AudioStreamPlayer) -> void:
	level.set_chart_editor_open(true)
	if not _check(level.is_chart_editor_open() and level.chart_editor.is_editor_active(), "打开制谱器"):
		return
	level.scrub_to_time(3.5)
	_check(track.is_turn_indicator_visible(), "3.50s 显示首个转向提示")

	level.scrub_to_time(4.0)
	var initial_sample: Array = _sample_stage(level)
	level.scrub_to_time(11.5)
	var cliff_sample: Array = _sample_stage(level)
	_check(cliff_sample[0] != initial_sample[0] and cliff_sample[1] != initial_sample[1]
		and cliff_sample[2] != initial_sample[2], "切换时间后滚动相位、地图进度和槽位均变化")
	_check(track.get_active_segment_type() == "cliff", "11.50s 进入悬崖段")
	level.scrub_to_time(4.0)
	_check(_sample_stage(level) == initial_sample, "回到 4.00s 时三个视图精确还原")

	var chart: Chart = level.get_chart()
	var nodes_before: int = chart.nodes.size()
	var route_before: int = level.map_tracker.get_route_point_count()
	level.scrub_to_time(5.5)
	var node: Chart.ChartNodeData = level.chart_editor.add_node_at_current_time("left", 3, "cyan_arch", "rail_connect")
	_check(node != null and node.time_sec == 5.5 and node.direction == "left" and node.target_slot == 3
		and node.part_id == "cyan_arch" and node.effect_type == "rail_connect"
		and chart.nodes.size() == nodes_before + 1, "5.50s 一键添件参数与数量正确")
	_check(level.map_tracker.get_route_point_count() > route_before, "新增元件立即更新地图轨迹")

	var segment: Chart.TrackSegmentData = level.chart_editor.paint_segment(5.0, 6.2, "repair")
	level.scrub_to_time(5.6)
	_check(segment != null and track.get_active_segment_type() == "repair", "补道笔刷实时更新程序化轨道")
	var encoded: Dictionary = ChartLoader.to_dict(chart)
	var decoded: ChartLoader.LoadResult = ChartLoader.parse_dict(encoded)
	_check(decoded.ok and decoded.data != null and ChartLoader.to_dict(decoded.data) == encoded,
		"编辑后的节点和轨道段完整往返序列化")

	var duration: float = level.audio_clock.get_duration_sec()
	level.scrub_to_time(duration)
	_press_key(KEY_SPACE)
	bgm.stop()
	_check(level.audio_clock.is_playing() and is_zero_approx(level.audio_clock.get_song_time_sec()),
		"从曲尾开始预览时回到曲首")
	level.chart_editor.set_current_time(11.2, true)
	bgm.stop()
	_check(level.audio_clock.is_playing() and is_equal_approx(level.audio_clock.get_song_time_sec(), 11.2),
		"播放预览中拖拽同步跳转逻辑时钟")
	level.chart_editor.set_current_time(duration, true)
	_check(not level.audio_clock.is_playing() and not level.editor_preview_playing and not level.is_result_visible(),
		"播放中拖到时间轴末端停止预览")
	_press_key(KEY_SPACE)
	bgm.stop()
	_check(level.audio_clock.is_playing() and is_zero_approx(level.audio_clock.get_song_time_sec()),
		"拖到曲尾后再次播放仍从曲首开始")
	level.audio_clock.advance_for_test(duration)
	_check(not level.audio_clock.is_playing() and not level.editor_preview_playing
		and level.is_chart_editor_open() and not level.is_result_visible()
		and is_equal_approx(level.chart_editor.get_current_time(), duration), "预览结束停在曲尾且不弹出结算")

	level.set_chart_editor_open(false)
	_check(level.get_game_state() == Level.GameState.IDLE and not level.is_chart_editor_open()
		and not level.is_result_visible() and is_zero_approx(level.audio_clock.get_song_time_sec()),
		"关闭制谱器恢复干净待机")


func _check_metronome(level: Level, bgm: AudioStreamPlayer) -> void:
	level.start_level()
	level.step_simulation(Level.STARTUP_GATE_DURATION_SEC + 0.05)
	bgm.stop()
	if not _check(level.get_game_state() == Level.GameState.RUNNING, "关卡开闸启动进入行驶"):
		return
	_step_to(level, 9.75)
	_check(level.metronome.is_metronome_visible() and level.metronome.get_phase() == Metronome.Phase.LEAD_IN,
		"9.75s 显示悬崖提前节拍")
	var previous_count: int = _beats.size()
	_step_to(level, 11.2)
	_check(level.metronome.get_phase() == Metronome.Phase.ACTIVE and _beats.size() > previous_count,
		"11.20s 进入悬崖且发出拍点")
	var tick_player: AudioStreamPlayer = level.audio_clock.get_node_or_null("Metronome") as AudioStreamPlayer
	_check(tick_player != null and tick_player.stream != null
		and is_equal_approx(tick_player.volume_db, level.get_feel_tuning().metronome_sfx_volume_db),
		"拍点信号接通音频时钟并应用节拍器音量")
	_step_to(level, 13.3)
	_check(level.metronome.get_phase() == Metronome.Phase.ACTIVE, "13.30s 补道段保持节拍")

	_press_key(KEY_F2)
	_check(level.is_chart_editor_open() and level.audio_clock.is_paused()
		and is_equal_approx(level.chart_editor.get_current_time(), 13.3), "F2 从行驶进入制谱并保留时间")
	previous_count = _beats.size()
	level.chart_editor.set_current_time(9.95, true)
	level.chart_editor.set_current_time(10.1, true)
	level.scrub_to_time(10.6, false, false)
	_check(_beats.size() == previous_count and level.metronome.get_phase() == Metronome.Phase.ACTIVE,
		"静音拖拽跨过拍点时仅更新节拍器画面")
	_press_key(KEY_F2)
	_check(not level.is_chart_editor_open() and level.get_game_state() == Level.GameState.IDLE,
		"F2 在制谱器内关闭一次并回到待机")


func _check_tuning(level: Level, dynamics: DynamicsFx) -> void:
	level.toggle_tuning_panel()
	var panel := level.tuning_panel
	_check(level.is_tuning_panel_open() and not panel.f3_shortcut_enabled, "调参面板打开且快捷键由主场景处理")
	var judge: HSlider = panel.get_slider("judge_window_sec")
	var lever: HSlider = panel.get_slider("lever_return_time_sec")
	var shake: HSlider = panel.get_slider("camera_shake_intensity")
	var animations: CheckButton = panel.get_toggle("ui_animations_enabled")
	if not _check(judge != null and lever != null and shake != null and animations != null, "调参控件存在"):
		return
	judge.value = 0.28
	lever.value = 0.22
	shake.value = 1.6
	animations.button_pressed = false
	_check(is_equal_approx(level.get_chart().timing.judge_window_sec, 0.28), "判定窗口实时更新为 0.28s")
	_check(is_equal_approx(float(level.blue_lever.get_tuning()["return_time_sec"]), 0.22), "拉杆回正实时更新为 0.22s")
	_check(is_equal_approx(float(dynamics.get_tuning()["shake_intensity"]), 1.6), "镜头震动实时更新为 1.6")
	var hud: Control = level.get_node("HudLayer/HudRoot") as Control
	var editor_button: Button = hud.get_node_or_null("EditorToggleButton") as Button
	var tuning_button: Button = hud.get_node_or_null("TuningToggleButton") as Button
	_check(not level.get_feel_tuning().ui_animations_enabled and editor_button != null and tuning_button != null
		and editor_button.get_rect() == Rect2(372, 20, 82, 34)
		and tuning_button.get_rect() == Rect2(460, 20, 82, 34)
		and level.metronome.get_rect() == Rect2(554, 16, 248, 146)
		and editor_button.focus_mode == Control.FOCUS_NONE and tuning_button.focus_mode == Control.FOCUS_NONE,
		"关闭动效后 HUD 控件恢复指定位置和尺寸")

	panel.reset_to_defaults()
	judge.grab_focus()
	_press_key(KEY_F3)
	var defaults: FeelTuning = FeelTuning.new()
	_check(not level.is_tuning_panel_open() and level.get_feel_tuning().to_dict() == defaults.to_dict()
		and is_equal_approx(level.get_chart().timing.judge_window_sec, defaults.judge_window_sec)
		and is_equal_approx(float(level.blue_lever.get_tuning()["return_time_sec"]), defaults.lever_return_time_sec)
		and is_equal_approx(float(dynamics.get_tuning()["shake_intensity"]), defaults.camera_shake_intensity),
		"恢复默认并用 F3 单次关闭，配置与各系统均复位")


func _sample_stage(level: Level) -> Array:
	return [level.world_view.get_scroll_phase(), level.map_tracker.get_progress(), level.track_slots.get_active_slot()]


func _step_to(level: Level, target_sec: float) -> void:
	for _step: int in range(ceili(target_sec / 0.1) + 1):
		var remaining: float = target_sec - level.audio_clock.get_song_time_sec()
		if remaining <= 0.0 or not level.audio_clock.is_playing():
			break
		level.step_simulation(minf(0.1, remaining))
	_check(is_equal_approx(level.audio_clock.get_song_time_sec(), target_sec), "精确推进到 %.2fs" % target_sec)


func _press_key(key: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event)


func _file_hash(path: String) -> String:
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""


func _check(condition: bool, label: String) -> bool:
	if not condition:
		_failures += 1
		push_error("%s FAIL %s" % [PREFIX, label])
	return condition


func _finish(instance: Node) -> void:
	if instance != null:
		instance.free()
	if _failures == 0:
		print("%s ALL CHECKS PASSED" % PREFIX)
		quit(0)
	else:
		push_error("%s %d CHECKS FAILED" % [PREFIX, _failures])
		quit(1)

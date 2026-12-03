extends SceneTree

const Level = preload("res://scripts/level1/level1_controller.gd")
const Chart = preload("res://scripts/data/chart_data.gd")
const ChartLoader = preload("res://scripts/data/chart_loader.gd")
const AudioClockScript = preload("res://scripts/core/audio_clock.gd")

const SCENE_PATH: String = "res://scenes/level1_main.tscn"
const PREFIX: String = "[MERGED_FEATURES_VERIFY]"

var _failures: int = 0


func _initialize() -> void:
	_run_checks.call_deferred()


func _run_checks() -> void:
	var scene: PackedScene = load(SCENE_PATH) as PackedScene
	if not _check(scene != null, "加载主场景"):
		_finish(null)
		return
	var level: Level = scene.instantiate() as Level
	if not _check(level != null, "实例化 Level1Controller"):
		_finish(level)
		return
	root.add_child(level)

	# 1. 正式 BGM 音频加载与外部音频哈希缓存
	var bgm_stream: AudioStream = AudioClockScript.load_audio_from_any_path(AudioClockScript.DEFAULT_BGM_FALLBACK_PATH)
	_check(bgm_stream != null and bgm_stream.get_length() > 120.0,
		"内置正式 BGM MP3 可读取且时长 > 120s（实际 %.2fs）" % (bgm_stream.get_length() if bgm_stream != null else -1.0))
	var bgm_player: AudioStreamPlayer = level.audio_clock.get_node("BGM") as AudioStreamPlayer
	_check(bgm_player.stream != null and bgm_player.stream.get_length() > 120.0 and is_equal_approx(level.audio_clock.get_duration_sec(), 24.0),
		"默认关卡播放正式 BGM 且保持 24s 谱面时长")

	# 2. 首班车分时段引导 & F4 开发者模式切换
	_check(level.is_guided_mode() and level.get_guide_text() == "这是今天的第一辆车。现在它要发车了，我应该踩下红色按钮。",
		"待机态默认显示首班车发车口述")
	level.start_level()
	level.step_simulation(Level.STARTUP_GATE_DURATION_SEC + 0.05)
	bgm_player.stop()
	_check(level.get_guide_text() == "前面有岔口。上下扳动左边的蓝色摇杆，就能让车转向。", "0~4s 显示转向口述")
	_step_to(level, 5.0)
	_check(level.get_guide_text() == "路上有障碍物。看准距离和时机把摇杆摇下去，避开或撞过去。", "4~9s 显示障碍口述")
	_step_to(level, 10.0)
	_check(level.get_guide_text() == "前面轨道断了。看准底下的选轨时机把摇杆摇下去，就能补上轨道。", "9~13s 显示补轨口述")
	var outro_time := level.audio_clock.get_duration_sec() - 4.5
	_check(level._guide_text_for_time(outro_time - 0.01).is_empty()
		and level._guide_text_for_time(outro_time) == "不用等列车停下。不再有声音出现的时候就可以回去了。",
		"曲终口述从剩余 4.5s 开始显示")
	for expected: bool in [false, true]:
		for pressed: bool in [true, false]:
			var f4 := InputEventKey.new()
			f4.keycode = KEY_F4
			f4.pressed = pressed
			root.push_input(f4, true)
		_check(level.is_guided_mode() == expected and level.get_guide_text().is_empty() != expected,
			"按 F4 切换首班引导显示为 %s" % expected)

	# 3. 轨道外路障停用，悬崖接轨仍由近到远擦除
	level.restart_level()
	level.start_level()
	level.step_simulation(Level.STARTUP_GATE_DURATION_SEC + 0.05)
	bgm_player.stop()
	var obs_node: Chart.ChartNodeData = level.get_chart().nodes[0]
	_step_to(level, obs_node.time_sec - 0.5)
	var obs_sprite := level.world_view.get_node_or_null("WorldPropsLayer/NodeProps/NodeProp_%s" % obs_node.id) as Sprite2D
	_check(obs_sprite == null or not obs_sprite.visible, "首个岔口维持纯轨道画面")
	_check(level.get_chart().track_props.is_empty(), "第一关谱面已删除杂草与蝙蝠")

	level.world_view.trigger_rail_connect_fx()
	level.step_simulation(0.10)
	var wipe_mid: float = level.world_view.get_procedural_track_layer().get_bridge_wipe_progress()
	_check(wipe_mid > 0.1 and wipe_mid < 0.9, "接轨后悬崖裂缝由近到远擦除进度正常推进（%.2f）" % wipe_mid)
	level.step_simulation(0.25)
	_check(is_equal_approx(level.world_view.get_procedural_track_layer().get_bridge_wipe_progress(), 0.0),
		"擦除过渡在 0.28s 后复位")

	# 4. 运行态跳过轨道部件，试玩仍按时间轴还原镜子门与双生分身
	level.restart_level()
	var chart: Chart = level.get_chart()
	var m1 := Chart.TrackPropData.new()
	m1.id = "mirror_01"
	m1.time_sec = 1.5
	m1.lane = 0
	m1.prop_type = "mirror"
	m1.hit_score_delta = 0
	var m2 := Chart.TrackPropData.new()
	m2.id = "mirror_02"
	m2.time_sec = 3.0
	m2.lane = 0 # 奇数镜像状态下，twin_lane = second_mirror_lane(0) = 1
	m2.prop_type = "mirror"
	m2.hit_score_delta = 0
	chart.track_props.append(m1)
	chart.track_props.append(m2)
	chart.sort_track_props()

	level.start_level()
	level.step_simulation(Level.STARTUP_GATE_DURATION_SEC + 0.05)
	bgm_player.stop()
	_step_to(level, 3.05)
	_check(level.resolved_prop_ids.get(m1.id) == "avoided" and level.resolved_prop_ids.get(m2.id) == "avoided"
		and level.get_mirror_parity() == 0 and level.world_view.get_mirror_parity() == 0 and level.score == 0,
		"首班运行态跳过镜子门碰撞结算")
	var turn := Chart.ChartNodeData.new()
	turn.id = "mirror_test_turn"
	turn.time_sec = 2.5
	turn.direction = "right"
	chart.nodes.push_front(turn)
	level.start_audition_at(3.05)
	bgm_player.stop()
	_check(level.get_current_lane() == 1 and level.get_mirror_parity() == 2 and level.world_view.get_mirror_parity() == 2,
		"从右轨双生分身之后试玩，时间轴还原镜像奇偶为 2")
	chart.nodes.erase(turn)

	# 5. 选轨器独立提前量（selector_lead_sec）序列化与生效
	var first_node: Chart.ChartNodeData = chart.nodes[0]
	first_node.selector_lead_sec = 0.85
	var roundtrip_dict: Dictionary = ChartLoader.to_dict(chart)
	var parsed: ChartLoader.LoadResult = ChartLoader.parse_dict(roundtrip_dict)
	_check(parsed.ok and is_equal_approx(parsed.data.nodes[0].selector_lead_sec, 0.85),
		"selector_lead_sec 序列化往返精确保持 0.85s")
	level.restart_level()
	level.start_level()
	level.step_simulation(Level.STARTUP_GATE_DURATION_SEC + 0.05)
	bgm_player.stop()
	_step_to(level, first_node.time_sec - 1.2)
	_check(level.track_slots.get_target_hint_slot() == 0, "超出 selector_lead_sec(0.85s) 前不提前高亮目标槽")
	_step_to(level, first_node.time_sec - 0.5)
	_check(level.track_slots.get_target_hint_slot() == first_node.target_slot,
		"进入 selector_lead_sec(0.85s) 后高亮目标槽 %d" % first_node.target_slot)

	# 6. 制谱器「从此试玩（Audition）」与 4 关卡槽位原子读写
	level.set_chart_editor_open(true)
	level.chart_editor.set_current_time(2.2, true)
	level.start_audition_at(2.2)
	bgm_player.stop()
	_check(not level.is_chart_editor_open() and level.get_game_state() == Level.GameState.RUNNING
		and level.audio_clock.get_song_time_sec() >= 2.15
		and level.get_mirror_parity() == 1 and level.world_view.get_mirror_parity() == 1,
		"从 2.2s 试玩成功退出制谱器、跳转音乐时间并还原该时刻前的镜像状态")

	var slot_err: Error = ChartLoader.save_slot(4, chart)
	var slot_loaded: ChartLoader.LoadResult = ChartLoader.load_slot(4)
	_check(slot_err == OK and slot_loaded.ok and slot_loaded.data.track_props.size() == chart.track_props.size(),
		"第 4 关槽位原子保存并完整读回（含 mirror 部件与 selector_lead_sec）")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ChartLoader.slot_path(4)))

	_finish(level)


func _step_to(level: Level, target_time: float) -> void:
	var guard: int = 0
	while level.audio_clock.get_song_time_sec() < target_time and guard < 600:
		var dt: float = minf(0.05, target_time - level.audio_clock.get_song_time_sec())
		level.step_simulation(maxf(dt, 0.01))
		guard += 1


func _check(cond: bool, desc: String) -> bool:
	if cond:
		print("%s PASS: %s" % [PREFIX, desc])
		return true
	_failures += 1
	printerr("%s FAIL: %s" % [PREFIX, desc])
	return false


func _finish(node: Node) -> void:
	if node != null:
		node.queue_free()
	if _failures == 0:
		print("%s ALL CHECKS PASSED" % PREFIX)
		quit(0)
	else:
		printerr("%s %d CHECK(S) FAILED" % [PREFIX, _failures])
		quit(1)

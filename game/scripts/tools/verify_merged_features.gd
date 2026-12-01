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
	_check(level.is_guided_mode() and "红色按钮" in level.get_guide_text(), "待机态默认显示首班车发车引导")
	level.start_level()
	level.step_simulation(Level.STARTUP_GATE_DURATION_SEC + 0.05)
	bgm_player.stop()
	_check("扳动拉杆" in level.get_guide_text(), "0~4s 显示转向引导文案")
	_step_to(level, 5.0)
	_check("障碍" in level.get_guide_text(), "4~9s 显示另一条岔路障碍引导文案")
	_step_to(level, 10.0)
	_check("轨道接上" in level.get_guide_text(), "9~13s 显示悬崖接轨引导文案")
	level.set_guided_mode(false)
	_check(not level.is_guided_mode() and level.get_guide_text().is_empty(), "切换到开发者模式后隐藏引导文案")
	level.set_guided_mode(true)

	# 3. 障碍在另一条岔路 & 选对路线后视线左下拉回位 & 悬崖接轨由近到远补桥擦除
	level.restart_level()
	level.start_level()
	level.step_simulation(Level.STARTUP_GATE_DURATION_SEC + 0.05)
	bgm_player.stop()
	var obs_node: Chart.ChartNodeData = level.get_chart().nodes[0]
	_step_to(level, obs_node.time_sec - 0.5)
	var obs_sprite := level.world_view.get_node_or_null("WorldPropsLayer/NodeProps/NodeProp_%s" % obs_node.id) as Sprite2D
	var expected_obs_dir: String = "right" if obs_node.direction == "left" else "left"
	var z_now: float = level.world_view.get_perspective_config().event_depth(
		obs_node.time_sec, level.world_view.get_scroll_phase(), level.get_chart().get_node_lead_time(obs_node)
	)
	var expected_obs_pos: Vector2 = level.world_view._project_rail(z_now, expected_obs_dir)["pos"]
	_check(obs_sprite != null and obs_sprite.visible and obs_sprite.position.distance_to(expected_obs_pos) < 2.0,
		"节点障碍物显示在相反的另一条岔路上")
	_check(level.get_chart().track_props.is_empty(), "第一关谱面已删除杂草与蝙蝠")

	level.world_view.trigger_rail_connect_fx()
	level.step_simulation(0.10)
	var wipe_mid: float = level.world_view.get_procedural_track_layer().get_bridge_wipe_progress()
	_check(wipe_mid > 0.1 and wipe_mid < 0.9, "接轨后悬崖裂缝由近到远擦除进度正常推进（%.2f）" % wipe_mid)
	level.step_simulation(0.25)
	_check(is_equal_approx(level.world_view.get_procedural_track_layer().get_bridge_wipe_progress(), 0.0),
		"擦除过渡在 0.28s 后复位")

	# 4. 镜子门（mirror）机制 + 双生分身 + 确定性时间轴还原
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
	_step_to(level, 1.55)
	_check(level.get_mirror_parity() == 1 and level.world_view.get_mirror_parity() == 1,
		"穿过中轨镜子门 mirror_01 后镜像奇偶变为 1")
	# 切到右轨（lane = 1 = second_mirror_lane(0)），穿过双生分身门 m2
	level.submit_lever_input("right")
	_step_to(level, 3.05)
	_check(level.get_mirror_parity() == 2 and level.world_view.get_mirror_parity() == 2,
		"在镜像分身轨（右轨）穿过 mirror_02 后镜像奇偶还原为 2")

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
		and level.audio_clock.get_song_time_sec() >= 2.15 and level.get_mirror_parity() == 1,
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

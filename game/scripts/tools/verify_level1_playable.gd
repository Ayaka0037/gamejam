extends SceneTree

const LevelControllerScript = preload("res://scripts/level1/level1_controller.gd")
const PerspectiveMathLib = preload("res://scripts/core/perspective_math.gd")
const Chart = preload("res://scripts/data/chart_data.gd")
const AudioClockScript = preload("res://scripts/core/audio_clock.gd")
const WorldStageViewScript = preload("res://scripts/level1/world_stage_view.gd")
const TrackSlotsControlScript = preload("res://scripts/level1/track_slots_control.gd")
const BlueLeverControlScript = preload("res://scripts/level1/blue_lever_control.gd")
const Rules = preload("res://scripts/core/judgment_rules.gd")

const SCENE_PATH: String = "res://scenes/level1_main.tscn"

var failures: int = 0


func _initialize() -> void:
	_run_checks.call_deferred()


func _run_checks() -> void:
	# 1. Instantiate and bind the playable scene.
	var scene: PackedScene = load(SCENE_PATH) as PackedScene
	_check(scene != null, "01 主场景可加载")
	if scene == null:
		_finish(null)
		return
	var instance: Node = scene.instantiate()
	var level: LevelControllerScript = instance as LevelControllerScript
	_check(level != null, "01 主场景挂载关卡控制器")
	if level == null:
		_finish(instance)
		return
	root.add_child(level)
	var world: WorldStageViewScript = level.get_world_view() as WorldStageViewScript
	var clock: AudioClockScript = level.get_audio_clock() as AudioClockScript
	var slots: TrackSlotsControlScript = level.get_track_slots() as TrackSlotsControlScript
	var lever: BlueLeverControlScript = level.get_blue_lever() as BlueLeverControlScript
	var chart: Chart = level.get_chart()
	_check(world != null and world.get_loaded_texture_count() >= 15, "01 场景加载至少 15 张贴图")
	var bindings_valid: bool = world != null and clock != null and slots != null and lever != null
	var chart_valid: bool = chart != null and chart.nodes.size() >= 2
	_check(bindings_valid and chart_valid, "01 音频、场景、选路槽、拉杆及谱面可用")
	if not bindings_valid or not chart_valid:
		_finish(level)
		return

	# This harness advances the clock by hand. The audio server is covered by the V3 harness.
	level.set_process(false)
	var offline_audio := Node.new()
	for child: Node in clock.get_children():
		if child is AudioStreamPlayer:
			clock.remove_child(child)
			offline_audio.add_child(child)

	# 2. Idle.
	var stats: Dictionary = level.get_stats()
	_check(level.get_game_state() == LevelControllerScript.GameState.IDLE, "02 初始待机")
	_check(not level.is_start_button_disabled(), "02 启动按钮可按")
	_check(is_zero_approx(float(stats["speed_kmh"])), "02 待机速度为零")
	_check(not level.is_result_visible(), "02 待机隐藏结算")

	# 3. Start (T2: yellow gate opens first, then transitions to RUNNING) and guard against duplicate start.
	level.start_level()
	_check(level.get_game_state() == LevelControllerScript.GameState.STARTING, "03 点击启动先播放黄色栏子打开")
	_check(level.is_start_button_disabled(), "03 启动按钮立即禁用")
	_check(not clock.is_playing(), "03 栏子打开期间尚未开始计时")
	level.step_simulation(LevelControllerScript.STARTUP_GATE_DURATION_SEC + 0.05)
	_check(level.get_game_state() == LevelControllerScript.GameState.RUNNING, "03 栏子打开后进入行驶")
	_check(clock.is_playing(), "03 音频时钟正在播放")
	# Advance to the first slot sample before retrying so a reset to zero is observable.
	level.step_simulation(0.1)
	var before_retry: float = clock.get_song_time_sec()
	level.start_level()
	_check(level.get_game_state() == LevelControllerScript.GameState.RUNNING and clock.is_playing()
		and level.is_start_button_disabled() and is_equal_approx(before_retry, clock.get_song_time_sec()),
		"03 二次启动不重置或改变运行状态")

	# 4. Perspective scale and train nose contact.
	_check_perspective(world.train_nose_contact_anchor)
	_check_stage_layers(world)

	# 5. Drive the slots from t=0 through the 4-to-1 wrap.
	var expected_slots: Array[int] = [1, 2, 3, 4, 1]
	for index: int in range(expected_slots.size()):
		var sample_time: float = 0.1 + float(index) * 0.5
		if index > 0:
			level.step_simulation(0.5)
		_check(is_equal_approx(clock.get_song_time_sec(), sample_time), "05 槽位采样时间 %.1fs" % sample_time)
		_check(slots.get_active_slot() == expected_slots[index], "05 %.1fs 槽位为 %d" % [
			sample_time, expected_slots[index]
		])
	_check(slots.did_last_update_teleport(), "05 槽位从 4 返回 1 时瞬移")

	# 6. Exercise the lever's real signal path outside a judgment window.
	level.submit_lever_input("right")
	_check(lever.get_lever_state() == "right", "06 空档拉杆向右")
	for _step: int in range(5):
		level.step_simulation(0.05)
	_check(lever.get_lever_state() == "center", "06 0.25s 内拉杆自动回中")
	level.submit_lever_input("left")
	_check(world.get_train_lane() == 0 and not world.is_turning(), "06 空档拉杆不改变列车轨道或触发偏转")
	for _step: int in range(9):
		level.step_simulation(0.05)
	level.submit_lever_input("left")
	for _step: int in range(14):
		level.step_simulation(0.05)
	_check(world.get_train_lane() == 0 and lever.get_lever_state() == "center", "06 拉杆回中且列车仍在直轨")
	stats = level.get_stats()
	_check(stats["combo"] == 0 and stats["resolved_count"] == 0,
		"06 空档输入不消耗谱面节点")

	# 7. First node hit 0.15s early via the real lever signal.
	var first: Chart.ChartNodeData = chart.nodes[0]
	var score_before_first: int = int(level.get_stats()["score"])
	_step_to(level, clock, first.time_sec - 0.15)
	score_before_first = int(level.get_stats()["score"])
	_check(first.target_slot == 1 and slots.get_active_slot() == first.target_slot, "07 槽位匹配第一个节点")
	level.submit_lever_input(first.direction)
	stats = level.get_stats()
	_check(int(stats["score"]) == score_before_first + 100 and stats["combo"] == 1 and stats["hit_count"] == 1, "07 提前 0.15s 命中并计分")
	_check(level.get_hazard_state() == LevelControllerScript.HazardState.NORMAL, "07 提前命中时正常行驶")

	# 8. Wrong input and non-pausing blackout.
	var second: Chart.ChartNodeData = chart.nodes[1]
	_step_to(level, clock, second.time_sec)
	var score_before_second: int = int(level.get_stats()["score"])
	_check(slots.get_active_slot() == second.target_slot and second.direction == "right", "08 第二节点方向正确值为右且槽位匹配")
	level.submit_lever_input("left")
	stats = level.get_stats()
	_check(int(stats["score"]) == score_before_second - 50 and stats["combo"] == 0 and stats["wrong_count"] == 1, "08 方向选错扣分并清空连击")
	_check(level.get_hazard_state() == LevelControllerScript.HazardState.CLIFF_FALL, "08 选错进入掉崖")
	level.step_simulation(0.45)
	_check(level.get_hazard_state() == LevelControllerScript.HazardState.BLACKOUT, "08 进入黑屏")
	_check(level.is_blackout_opaque(), "08 黑屏完全不透明")
	_check(clock.is_playing() and not clock.is_paused(), "08 黑屏期间音频继续播放")
	var blackout_time: float = clock.get_song_time_sec()
	level.step_simulation(0.2)
	_check(clock.get_song_time_sec() > blackout_time, "08 黑屏期间曲目时间严格递增")
	level.step_simulation(0.45)
	_check(level.get_hazard_state() == LevelControllerScript.HazardState.RECOVER, "08 跨段推进至恢复")
	level.step_simulation(0.30)
	_check(level.get_hazard_state() == LevelControllerScript.HazardState.NORMAL and not level.is_blackout_opaque(),
		"08 恢复正常行驶并清除黑屏")

	# 9. Pause and resume the same clock.
	level.toggle_pause()
	_check(level.get_game_state() == LevelControllerScript.GameState.PAUSED and clock.is_paused(), "09 暂停时钟")
	var paused_time: float = clock.get_song_time_sec()
	level.step_simulation(0.5)
	_check(is_equal_approx(clock.get_song_time_sec(), paused_time), "09 暂停期间曲目时间不变")
	level.toggle_pause()
	_check(level.get_game_state() == LevelControllerScript.GameState.RUNNING and not clock.is_paused(), "09 恢复行驶")
	level.step_simulation(0.1)
	_check(clock.get_song_time_sec() > paused_time, "09 恢复后曲目时间严格递增")

	# 10. Resolve the remaining nodes, finish the track and keep scrolling.
	if chart.nodes.size() >= 3:
		var score_before_miss: int = int(level.get_stats()["score"])
		var miss_time: float = chart.nodes[2].time_sec + chart.timing.judge_window_sec + 0.01
		_step_to(level, clock, miss_time)
		stats = level.get_stats()
		_check(stats["miss_count"] == 1 and stats["resolved_count"] == 3 and int(stats["score"]) <= score_before_miss
			and level.get_hazard_state() == LevelControllerScript.HazardState.CLIFF_FALL,
			"10 过窗漏判在曲终前扣分并触发掉崖")
	for _step: int in range(2400):
		if level.get_game_state() == LevelControllerScript.GameState.FINISHED:
			break
		level.step_simulation(0.05)
	_check(level.get_game_state() == LevelControllerScript.GameState.FINISHED, "10 曲目在步进上限内结束")
	_check(level.is_result_visible(), "10 曲终显示结算")
	stats = level.get_stats()
	_check(stats["resolved_count"] == chart.nodes.size() and stats["miss_count"] == chart.nodes.size() - 2
		and stats["max_combo"] == 1 and is_equal_approx(float(stats["accuracy"]), 1.0 / chart.nodes.size()),
		"10 结算包含全部节点的命中、选错、漏判及正确率")
	if level.get_game_state() == LevelControllerScript.GameState.FINISHED:
		var phase: float = world.get_scroll_phase()
		for index: int in range(5):
			level.step_simulation(0.05)
			var next_phase: float = world.get_scroll_phase()
			_check(next_phase > phase, "10 曲终后第 %d 帧场景继续前行" % (index + 1))
			phase = next_phase

	# 11. Restore a fresh idle state.
	level.restart_level()
	stats = level.get_stats()
	_check(level.get_game_state() == LevelControllerScript.GameState.IDLE, "11 重玩后待机")
	_check(stats["score"] == 0 and stats["combo"] == 0 and stats["resolved_count"] == 0,
		"11 重玩复位得分、连击和判定")
	_check(not level.is_start_button_disabled() and not level.is_result_visible()
		and not level.is_blackout_opaque(), "11 重玩复位按钮、结算和黑屏")

	# 12. On a clean run, hit each node within the late side of its effective window.
	level.start_level()
	level.step_simulation(LevelControllerScript.STARTUP_GATE_DURATION_SEC + 0.05)
	for index: int in range(chart.nodes.size()):
		var node: Chart.ChartNodeData = chart.nodes[index]
		var bounds := Rules.get_window_bounds(chart.nodes, index, chart.timing.judge_window_sec)
		var input_time := minf(node.time_sec + 0.15, bounds[1] - 0.01)
		_step_to(level, clock, input_time)
		level.submit_lever_input(node.direction)
		stats = level.get_stats()
		_check(stats["hit_count"] == index + 1 and stats["resolved_count"] == index + 1
			and stats["wrong_count"] == 0 and stats["miss_count"] == 0
			and level.get_hazard_state() == LevelControllerScript.HazardState.NORMAL,
			"12 %s 在 %.2fs 命中且未坠崖" % [node.id, input_time])

	clock.stop_and_reset()
	offline_audio.free()
	_finish(level)


func _check_stage_layers(world: WorldStageViewScript) -> void:
	var layers := {
		"BackgroundLayer": 0, "TrackPerspectiveLayer": 10, "ProceduralTrackLayer": 15,
		"Pseudo3DTrainLayer": 20, "SwitchmanLayer": 30, "WorldPropsLayer": 40,
	}
	for layer_name: String in layers:
		var layer := world.get_node_or_null(layer_name) as Node2D
		_check(layer != null and layer.z_index == layers[layer_name], "04 2D 舞台层 " + layer_name)
	var train := world.get_node_or_null("Pseudo3DTrainLayer/TrainComposite") as Polygon2D
	_check(train != null and train.texture != null and train.uv.size() == 4
		and train.get_parent().position == Vector2(695.0, 405.0)
		and world.get_loaded_texture_count() >= 15, "04 手绘列车网格、车头锚点和舞台贴图就绪")
	_check(world.get_switchman_position() == Vector2(900.0, 595.0), "04 扳道工稳态原位")


func _check_perspective(anchor: Vector2) -> void:
	var near: Dictionary = PerspectiveMathLib.project_track_point(0.0, anchor)
	var middle: Dictionary = PerspectiveMathLib.project_track_point(0.5, anchor)
	var far: Dictionary = PerspectiveMathLib.project_track_point(1.0, anchor)
	_check(float(near["scale"]) > float(middle["scale"]) and float(middle["scale"]) > float(far["scale"]),
		"04 透视缩放严格递减")
	var contact: Vector2 = far["pos"]
	_check(contact.distance_to(anchor) <= 0.5, "04 轨道投影对齐车头接触点")


func _step_to(level: LevelControllerScript, clock: AudioClockScript, target_sec: float) -> void:
	level.step_simulation(maxf(0.0, target_sec - clock.get_song_time_sec()))
	_check(is_equal_approx(clock.get_song_time_sec(), target_sec), "精确推进至谱面节点 %.2fs" % target_sec)


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error("[LEVEL1_VERIFY] FAIL: %s" % label)


func _finish(instance: Node) -> void:
	if instance != null:
		instance.free()
	if failures == 0:
		print("[LEVEL1_VERIFY] ALL CHECKS PASSED")
		quit(0)
	else:
		push_error("[LEVEL1_VERIFY] %d CHECKS FAILED" % failures)
		quit(1)

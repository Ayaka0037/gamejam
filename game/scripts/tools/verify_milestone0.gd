extends SceneTree

const Chart = preload("res://scripts/data/chart_data.gd")
const ChartReader = preload("res://scripts/data/chart_loader.gd")
const ManifestReader = preload("res://scripts/data/asset_manifest_loader.gd")
const Rules = preload("res://scripts/core/judgment_rules.gd")

const CHART_PATH: String = "res://data/level1_chart.json"
const MANIFEST_PATH: String = "res://data/asset_manifest.json"
const MAIN_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const LEVEL_SCENE_PATH: String = "res://scenes/level1_main.tscn"
const EXPECTED_CHART_NODE_COUNT: int = 8
const EXPECTED_ASSET_COUNT: int = 68
const EXPECTED_REQUIRED_ASSET_COUNT: int = 47
const EXPECTED_OPTIONAL_ASSET_COUNT: int = 21
const EXPECTED_AUDIO_ASSET_COUNT: int = 6
const EXPECTED_REQUIRED_AUDIO_ASSET_COUNT: int = 1
const EXPECTED_NON_AUDIO_PNG_COUNT: int = 62

var failures: int = 0


func _initialize() -> void:
	_check_project()
	var chart: Chart = _check_chart()
	_check_manifest(chart)
	if chart != null and not chart.nodes.is_empty():
		_check_judgment(chart)

	if failures == 0:
		print("[MILESTONE0_VERIFY] ALL CHECKS PASSED")
		quit(0)
	else:
		push_error("[MILESTONE0_VERIFY] %d CHECKS FAILED" % failures)
		quit(1)


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error("[MILESTONE0_VERIFY] FAIL: %s" % label)


func _check_project() -> void:
	var settings: Dictionary = {
		"application/config/name": "花园路 B1",
		"application/run/main_scene": MAIN_SCENE_PATH,
		"display/window/size/viewport_width": 1323,
		"display/window/size/viewport_height": 959,
		"display/window/stretch/mode": "canvas_items",
		"display/window/stretch/aspect": "keep",
		"display/window/handheld/orientation": "landscape",
		"rendering/renderer/rendering_method": "gl_compatibility",
		"rendering/renderer/rendering_method.mobile": "gl_compatibility",
	}
	for setting: String in settings:
		_check(ProjectSettings.get_setting(setting) == settings[setting], setting)

	_check_action(&"steer_left", [KEY_UP, KEY_W])
	_check_action(&"steer_right", [KEY_DOWN, KEY_S])
	_check_action(&"pause_game", [KEY_ESCAPE, KEY_P])

	var main_scene: PackedScene = load(MAIN_SCENE_PATH) as PackedScene
	_check(main_scene != null, "启动主菜单场景可加载")
	if main_scene != null:
		var scene: Node = main_scene.instantiate()
		_check(scene is Control and scene.name == &"MainMenu", "启动场景根节点为 MainMenu Control")
		var script: Script = scene.get_script() as Script
		_check(script != null and script.resource_path ==
			"res://scripts/menu/main_menu_controller.gd", "主菜单挂载控制器脚本")
		scene.free()

	var level_scene: PackedScene = load(LEVEL_SCENE_PATH) as PackedScene
	_check(level_scene != null, "关卡场景可加载")
	if level_scene != null:
		var scene: Node = level_scene.instantiate()
		_check(scene is Node2D and scene.name == &"Level1Main", "关卡场景根节点为 Level1Main Node2D")
		var script: Script = scene.get_script() as Script
		_check(script != null and script.resource_path ==
			"res://scripts/level1/level1_controller.gd", "关卡场景挂载关卡控制脚本")
		scene.free()


func _check_action(action: StringName, expected_keys: Array[Key]) -> void:
	_check(InputMap.has_action(action), "输入动作 %s 已注册" % action)
	if not InputMap.has_action(action):
		return
	var events: Array[InputEvent] = InputMap.action_get_events(action)
	_check(events.size() == expected_keys.size(), "输入动作 %s 按键数量" % action)
	for key: Key in expected_keys:
		var expected: InputEventKey = InputEventKey.new()
		expected.keycode = key
		_check(InputMap.action_has_event(action, expected), "%s → %s" % [action, OS.get_keycode_string(key)])


func _check_chart() -> Chart:
	var result: ChartReader.LoadResult = ChartReader.load_from_file(CHART_PATH)
	_check(result.ok and result.data != null, "谱面读取成功。%s" % "；".join(result.errors))
	if not result.ok or result.data == null:
		return null

	var chart: Chart = result.data
	_check(chart.level_id == "level_1_huayuanlu_b1" and chart.station_name == "花园路B1↑"
		and chart.audio_offset_sec == 0.0 and chart.bgm_path == "res://assets/audio/bgm/level1_bgm.ogg",
		"关卡标识与 BGM 配置")
	_check(chart.nodes.size() == EXPECTED_CHART_NODE_COUNT, "谱面节点数为 8")
	if chart.nodes.size() != EXPECTED_CHART_NODE_COUNT:
		return chart
	_check(is_equal_approx(chart.timing.judge_window_sec, 0.28) and chart.timing.slot_step_sec == 0.5
		and chart.timing.note_lead_time_sec == 2.0 and chart.timing.cliff_fall_duration_sec == 0.4
		and chart.timing.blackout_duration_sec == 0.6 and chart.timing.recover_duration_sec == 0.3,
		"时间参数（含 T6 放宽判定窗 0.28s）")
	_check(chart.scoring.default_score_add == 100 and chart.scoring.default_score_sub == 50
		and chart.scoring.reset_combo_on_miss and not chart.scoring.allow_negative_score
		and chart.scoring.scoreboard_anchor == "top_right_below_combo", "一期计分配置")

	var parts: Dictionary[String, bool] = {}
	var directions: Dictionary[String, bool] = {}
	var slots: Dictionary[int, bool] = {}
	for node: Chart.ChartNodeData in chart.nodes:
		parts[node.part_id] = true
		directions[node.direction] = true
		slots[node.target_slot] = true
		_check(node.effect_type == "rail_connect"
			and node.ext == {"mirror": false, "camera_fx": "", "custom_tag": ""}, "%s 的效果及扩展字段" % node.id)
		var step := chart.timing.slot_step_sec
		_check(Rules.compute_active_slot(node.time_sec, step) == node.target_slot,
			"%s 在谱面时间可命中目标槽位" % node.id)
	_check(parts.has_all(["cyan_arch", "track_junction"]) and not parts.has("yellow_barrier")
		and directions.size() == 2 and slots.size() == 4, "测试谱面覆盖部件（无道中黄栏）、方向与槽位")

	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHART_PATH))
	var nodes: Array = raw["nodes"]
	var first: Dictionary = nodes[0]
	var second: Dictionary = nodes[1]
	second["time_sec"] = float(first["time_sec"]) - 1.0
	second["direction"] = "up"
	second["target_slot"] = 5
	var invalid: ChartReader.LoadResult = ChartReader.parse_dict(raw)
	_check(not invalid.ok and invalid.data == null, "拒绝非法谱面字典")
	for field: String in ["time_sec", "direction", "target_slot"]:
		_check(_contains_error(invalid.errors, "nodes[1]." + field), "谱面报错定位 %s" % field)

	second["target_slot"] = 1.5
	invalid = ChartReader.parse_dict(raw)
	_check(_contains_error(invalid.errors, "nodes[1].target_slot 必须是整数"), "拒绝分数槽位")
	return chart


func _contains_error(errors: PackedStringArray, prefix: String) -> bool:
	for error: String in errors:
		if error.begins_with(prefix):
			return true
	return false


func _check_manifest(chart: Chart) -> void:
	var report: ManifestReader.ValidationReport = ManifestReader.validate_manifest(MANIFEST_PATH)
	_check(report.schema_errors.is_empty(), "资源清单结构合法。%s" % "；".join(report.schema_errors))
	_check(report.total_count == EXPECTED_ASSET_COUNT, "资源清单包含 68 项")
	if not report.schema_errors.is_empty():
		return

	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	var assets: Array = raw["assets"]
	var required_count: int = 0
	var expected_present: int = 0
	var expected_required: PackedStringArray = []
	var expected_optional: PackedStringArray = []
	var non_audio_png_count: int = 0
	var missing_non_audio: PackedStringArray = []
	var audio_count: int = 0
	var required_audio_count: int = 0
	var bgm_listed: bool = false
	for entry: Dictionary in assets:
		var path: String = entry["path"]
		var required: bool = entry["required"]
		var is_audio: bool = entry["category"] == "audio"
		if required:
			required_count += 1
		if chart != null and path == chart.bgm_path and required:
			bgm_listed = true
		if is_audio:
			audio_count += 1
			if required:
				required_audio_count += 1
		elif path.get_extension().to_lower() == "png":
			non_audio_png_count += 1
		else:
			missing_non_audio.append(path)

		if FileAccess.file_exists(path):
			expected_present += 1
			var file: FileAccess = FileAccess.open(path, FileAccess.READ)
			_check(file != null and file.get_length() > 0, "素材文件非空 %s" % path)
		else:
			if is_audio:
				if required:
					expected_required.append(path)
				else:
					expected_optional.append(path)
			else:
				missing_non_audio.append(path)

	_check(required_count == EXPECTED_REQUIRED_ASSET_COUNT
		and assets.size() - required_count == EXPECTED_OPTIONAL_ASSET_COUNT, "47 项必需、21 项可选")
	_check(bgm_listed, "谱面 BGM 在必需资源中")
	_check(audio_count == EXPECTED_AUDIO_ASSET_COUNT
		and required_audio_count == EXPECTED_REQUIRED_AUDIO_ASSET_COUNT
		and audio_count - required_audio_count == 5, "音频清单为 1 项必需、5 项可选")
	_check(non_audio_png_count == EXPECTED_NON_AUDIO_PNG_COUNT, "资源清单包含 62 项非音频 PNG")
	_check(missing_non_audio.is_empty(), "62 项非音频 PNG 均就位")
	_check(report.present_count == expected_present, "已就位数量准确")
	_check(_missing_paths(report.missing_required) == expected_required, "必需缺失列表和数量准确")
	_check(_missing_paths(report.missing_optional) == expected_optional, "可选缺失列表和数量准确")
	_check(report.ok == expected_required.is_empty(), "仅缺失必需资源会令资源校验不通过")
	print("[MILESTONE0_VERIFY] 资源 %d 项，已就位 %d 项，缺失必需 %d 项，缺失可选 %d 项。" % [
		report.total_count, report.present_count, report.missing_required.size(), report.missing_optional.size()
	])


func _missing_paths(entries: Array[ManifestReader.AssetEntry]) -> PackedStringArray:
	var paths: PackedStringArray = []
	for entry: ManifestReader.AssetEntry in entries:
		paths.append(entry.path)
	return paths


func _check_judgment(chart: Chart) -> void:
	var sample_times: Array[float] = [-0.1, 0.0, 0.49, 0.5, 1.0, 1.5, 1.99, 2.0]
	var expected_slots: Array[int] = [1, 1, 1, 2, 3, 4, 4, 1]
	for index: int in range(sample_times.size()):
		var elapsed_sec: float = sample_times[index]
		_check(Rules.compute_active_slot(elapsed_sec, chart.timing.slot_step_sec) == expected_slots[index],
			"槽位循环 t=%.2f" % elapsed_sec)

	var node: Chart.ChartNodeData = chart.nodes[1]
	var lower: float = node.time_sec - chart.timing.judge_window_sec
	var upper: float = node.time_sec + chart.timing.judge_window_sec
	var opposite: String = "right" if node.direction == "left" else "left"
	var other_slot: int = node.target_slot % 4 + 1
	_check_input(chart, node, lower - 0.001, opposite, other_slot, Rules.Outcome.NONE)
	_check_input(chart, node, lower, node.direction, node.target_slot, Rules.Outcome.HIT)
	_check_input(chart, node, upper, node.direction, node.target_slot, Rules.Outcome.HIT)
	_check_input(chart, node, node.time_sec, opposite, node.target_slot, Rules.Outcome.WRONG_DIRECTION)
	_check_input(chart, node, node.time_sec, node.direction, other_slot, Rules.Outcome.WRONG_SLOT)
	_check_input(chart, node, node.time_sec, opposite, other_slot, Rules.Outcome.WRONG_BOTH)
	_check_input(chart, node, upper + 0.001, node.direction, node.target_slot, Rules.Outcome.MISS)
	_check(not Rules.is_node_missed(node, upper, chart.timing.judge_window_sec),
		"判定窗右端点仍可判定")
	_check(Rules.is_node_missed(node, upper + 0.001, chart.timing.judge_window_sec), "越过右端点漏判")

	_check(chart.get_node_lead_time(node) == 2.0, "默认音符提前量")
	_check(Rules.apply_score(0, 0, 0, Rules.Outcome.HIT, chart, node) ==
		{"score": 100, "combo": 1, "max_combo": 1, "delta": 100}, "首次命中与连击")
	_check(Rules.apply_score(100, 1, 1, Rules.Outcome.HIT, chart, node) ==
		{"score": 200, "combo": 2, "max_combo": 2, "delta": 100}, "再次命中累计连击")
	_check(Rules.apply_score(200, 2, 4, Rules.Outcome.NONE, chart, node) ==
		{"score": 200, "combo": 2, "max_combo": 4, "delta": 0}, "无判定时计分不变")
	for outcome: Rules.Outcome in [
		Rules.Outcome.WRONG_DIRECTION, Rules.Outcome.WRONG_SLOT, Rules.Outcome.WRONG_BOTH, Rules.Outcome.MISS
	]:
		_check(Rules.apply_score(100, 2, 4, outcome, chart, node) ==
			{"score": 50, "combo": 0, "max_combo": 4, "delta": -50}, "扣分并清零连击 %s" % Rules.Outcome.keys()[outcome])
		_check(Rules.apply_score(30, 2, 4, outcome, chart, node) ==
			{"score": 0, "combo": 0, "max_combo": 4, "delta": -30}, "扣分下限 %s" % Rules.Outcome.keys()[outcome])

	var alternate: Chart = Chart.new()
	alternate.scoring.allow_negative_score = true
	alternate.scoring.reset_combo_on_miss = false
	var override_node: Chart.ChartNodeData = Chart.ChartNodeData.new()
	override_node.score_sub = 20
	_check(Rules.apply_score(5, 2, 4, Rules.Outcome.MISS, alternate, override_node) ==
		{"score": -15, "combo": 2, "max_combo": 4, "delta": -20}, "可允许负分并保留连击")


func _check_input(
	chart: Chart, node: Chart.ChartNodeData, time_sec: float, direction: String, slot: int,
	expected: Rules.Outcome
) -> void:
	var result: Rules.Outcome = Rules.evaluate_lever_input(
		node, time_sec, direction, slot, chart.timing.judge_window_sec
	)
	_check(result == expected, "拉杆判定 %s t=%.3f" % [Rules.Outcome.keys()[expected], time_sec])

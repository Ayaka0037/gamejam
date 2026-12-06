extends SceneTree

const Level = preload("res://scripts/level1/level1_controller.gd")
const Chart = preload("res://scripts/data/chart_data.gd")
const ChartLoader = preload("res://scripts/data/chart_loader.gd")
const FeelTuning = preload("res://scripts/core/feel_tuning_config.gd")
const PerspectiveMath = preload("res://scripts/core/perspective_math.gd")
const Rules = preload("res://scripts/core/judgment_rules.gd")
const WorldStage = preload("res://scripts/level1/world_stage_view.gd")
const ProceduralTrack = preload("res://scripts/level1/procedural_track_layer.gd")
const Metronome = preload("res://scripts/level1/metronome_control.gd")
const TrackSlots = preload("res://scripts/level1/track_slots_control.gd")
const ChartEditor = preload("res://scripts/level1/chart_editor_overlay.gd")
const AudioClockScript = preload("res://scripts/core/audio_clock.gd")
const MapTracker = preload("res://scripts/level1/map_tracker_control.gd")

const SCENE_PATH: String = "res://scenes/level1_main.tscn"
const TMP_SLOTS_CFG: String = "user://_verify_v3_slots_tmp.json"
const TMP_PERSP_CFG: String = "user://_verify_v3_persp_tmp.json"
const TMP_BGM_WAV: String = "user://_verify_v3_bgm_tmp.wav"
const TMP_VISUAL_CHART: String = "user://_verify_v3_visual_tmp.json"
const TMP_METRO_CHART: String = "user://_verify_v3_metronome_tmp.json"
const TMP_SLOT_IMAGE: String = "user://_verify_v3_slot_icon_tmp.png"
const TMP_EDITED_CHART: String = "user://_verify_v3_edited_chart.json"
# 1097 silent mono samples at 8000 Hz, encoded as Vorbis and gapless MP3.
const CODEC_TEST_DURATION: float = 1097.0 / 8000.0
const OGG_FIXTURE: String = (
	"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"
)
const MP3_FIXTURE: String = (
	"eJzzdDFmYQABpZDgYFcGBgY+BgZmn8SyNDNjPUM9QwMjBgT4/9jiAJzjmZeWz8DAwM/AwMDCwMD4g2ESDrANF7iNC/zHBUD2+iSWJYPdhuQwBhWm"
	+ "cgiD8Yej1HtRBtLA/8cSRxgYGJg9wOY7+roa6xkaGISSDP4/ljhiDTOHdO0o5pRRyZyNVDAHALhJuOI="
)
const PREFIX: String = "[V3_REFACTOR_VERIFY]"

var _failures: int = 0


class SlotConfigFixture extends TrackSlots:
	func save_slot_config(_path: String = DEFAULT_CONFIG_PATH) -> Error:
		return super.save_slot_config(TMP_SLOTS_CFG)


class AudioLatencyFixture extends AudioClockScript:
	var reported_delay: float = 0.0
	var stream_start: float = -1.0

	func _audio_start_delay_sec() -> float:
		return reported_delay

	func _play_bgm(stream_time_sec: float) -> void:
		stream_start = stream_time_sec
		super._play_bgm(stream_time_sec)


func _initialize() -> void:
	_run_checks.call_deferred()


func _run_checks() -> void:
	var chart_hash: String = _file_hash(Level.CHART_PATH)
	var scene: PackedScene = load(SCENE_PATH) as PackedScene
	if not _check(scene != null, "加载主场景"):
		_finish(null)
		return
	var instance: Node = scene.instantiate()
	var level: Level = instance as Level
	if not _check(level != null, "实例化 Level1Controller"):
		_finish(instance)
		return
	root.add_child(level)

	var world := level.world_view
	var bgm: AudioStreamPlayer = level.audio_clock.get_node("BGM") as AudioStreamPlayer
	var chart: Chart = level.get_chart()
	_write_test_wav(TMP_BGM_WAV, 3.5)
	_check_audio_timing()
	_check_gate_chart_inputs(level, world)
	_check_gate_editor(level, world, bgm)
	_check_gate_and_cruise(level, world, bgm)

	_check_train_art(world)
	_check_turn_interruptions(level, world)
	_check_world_movement(level, world)

	# ===== T10 (live gameplay collision): 轨道部件撞击/避让加减分 =====
	level.restart_level()
	level.start_level()
	level.step_simulation(0.75)
	bgm.stop()
	level.track_slots.set_slot_order([4, 2, 3, 1])
	# 保持中轨(0)通过 t=2.6s 的杂草 prop_01 (+50)
	_step_to(level, 2.65)
	var s1: Dictionary = level.get_stats()
	_check(int(s1["score"]) == 50 and int(s1["prop_hit_count"]) == 1,
		"T10 中轨撞到杂草 prop_01 正确加 50 分")
	# 在 t=4.25s 正常左转进入左轨(-1)并命中 node_01 (+100 -> 150)
	_step_to(level, 4.25)
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	key = InputEventKey.new()
	key.keycode = KEY_W
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	_check(int(level.get_stats()["score"]) == 150 and level.get_current_lane() == -1
		and level.track_slots.get_active_slot() == 1,
		"T6 槽位调序后，真实键盘按下立即按指针所在槽号判定并进入左轨")
	# 在左轨通过 t=5.4s：撞到左轨杂草 prop_02 (+50 -> 200)，同时避开中轨蝙蝠 prop_03 (不扣分!)
	_step_to(level, 5.60)
	var s2: Dictionary = level.get_stats()
	_check(int(s2["score"]) == 200 and int(s2["prop_hit_count"]) == 2 and int(s2["prop_avoid_count"]) == 1,
		"T10 左轨撞到杂草(+50)且自然避开中轨蝙蝠(不扣分)")

	# ===== T6: 判定放宽、转向优先但错槽仍扣分掉崖 + 4 槽位自定义 =====
	_check(is_equal_approx(FeelTuning.DEFAULT_JUDGE_WINDOW_SEC, 0.28)
		and is_equal_approx(chart.timing.judge_window_sec, 0.28),
		"T6 默认判定窗口已放宽至 0.28s")
	_check_overlapping_judgment(level)
	# node_02 @ 6.75s: direction="right", target_slot=2 (slot 2 is [6.5, 7.0); slot 1 is [6.0, 6.5))
	# At t=6.48s (within 0.28s window of 6.75s!), active_slot is 1 (WRONG_SLOT), direction "right" is RIGHT!
	_step_to(level, 6.48)
	level.submit_lever_input("right")
	_check(level.get_hazard_state() == Level.HazardState.NORMAL
		and int(level.get_stats()["score"]) == 300 and level.get_current_lane() == 0,
		"普通引导弯只按时间与方向转向，不要求拼轨槽位")

	var slots: TrackSlots = level.track_slots
	slots.reset_slot_config()
	_check(slots.swap_slots(0, 3) and slots.get_slot_order() == [4, 2, 3, 1],
		"T6 底部 4 槽位支持自由调换顺序")
	_check(slots.set_slot_texture_path(1, TrackSlots.DEFAULT_ICON_PATHS[3])
		and slots.save_slot_config(TMP_SLOTS_CFG) == OK,
		"T6 底部 4 槽位支持自主更换贴图并保存")
	var slots_verify := TrackSlots.new()
	_check(slots_verify.load_slot_config(TMP_SLOTS_CFG)
		and slots_verify.get_slot_order() == [4, 2, 3, 1]
		and slots_verify.get_slot_texture_path(1) == TrackSlots.DEFAULT_ICON_PATHS[3],
		"T6 槽位顺序与自定义贴图可持久化还原")
	slots_verify.free()
	slots.reset_slot_config()
	_check_slot_customization(level)

	# ===== T7: 节拍器素材纠错 + 独立共存区间轨 =====
	_check(level.rhythm_chart.has_bottom_key_icons_texture() and _matches_source_texture(
		level.rhythm_chart._bottom_tex, "res://assets/sprites/ui/chart/ui_chart_bottom_icons.png"
	),
		"T7 右侧谱面底部 4 格键位素材已归位渲染")
	_check(level.metronome.has_dedicated_metronome_textures()
		and _matches_source_texture(level.metronome._body_tex, Metronome.BODY_ASSET_PATH)
		and _matches_source_texture(level.metronome._needle_tex, Metronome.NEEDLE_ASSET_PATH),
		"T7 节拍器已使用专用本体与摆针素材（不再误用地图/谱面素材）")
	# level1_chart.json has mseg_01 [9.5, 15.2] linked to cliff [10.5, 12.8] + repair [12.8, 15.2]
	level.metronome.sync_timeline(9.0, chart, level.feel_tuning, false)
	_check(not level.metronome.is_metronome_visible(), "T7 节拍器区间外(9.0s)彻底隐藏")
	level.metronome.sync_timeline(9.8, chart, level.feel_tuning, false)
	_check(level.metronome.is_metronome_visible() and level.metronome.get_phase() == Metronome.Phase.LEAD_IN,
		"T7 节拍器在悬崖前(9.8s)提前开启并显示准备态")
	level.metronome.sync_timeline(11.5, chart, level.feel_tuning, false)
	_check(level.metronome.is_metronome_visible() and level.metronome.get_phase() == Metronome.Phase.ACTIVE,
		"T7 节拍器与悬崖段(11.5s)共存激活")
	level.metronome.sync_timeline(15.25, chart, level.feel_tuning, false)
	_check(not level.metronome.is_metronome_visible(), "T7 越过对齐结束点(15.25s)后彻底隐藏")
	_check_metronome_gameplay(level)

	# ===== T8: 左上角俯视轨道地图追踪 =====
	_check(level.map_tracker.is_using_marker_texture() and _matches_source_texture(
		level.map_tracker._marker_tex, "res://assets/sprites/ui/hud/ui_map_tracker_marker.png"
	),
		"T8 地图追踪点使用真实贴图素材渲染")
	_check_map_geometry()

	# ===== T5 / T7 / T9 / T10: 制谱器全功能测试 =====
	level.set_chart_editor_open(true)
	var editor: ChartEditor = level.chart_editor
	var v_left: Chart.VisualTrackSegmentData = editor.paint_visual_track_segment(1.0, 5.0, -1, "straight")
	var v_right: Chart.VisualTrackSegmentData = editor.paint_visual_track_segment(1.0, 5.0, 1, "straight")
	_check(v_left != null and v_right != null and chart.get_visual_tracks_at(3.0).size() == 3,
		"T5 画面三轨笔刷支持左/中/右三轨道并存刷入")
	_check_visual_brush(level, world)

	var cliff_seg: Chart.TrackSegmentData = editor.paint_segment(6.0, 8.0, "cliff")
	editor.set_current_time(6.2, false)
	var m_aligned: Chart.MetronomeSegmentData = editor.add_metronome_aligned_to_cliff(1.2)
	_check(cliff_seg != null and m_aligned != null
		and is_equal_approx(m_aligned.end_sec, cliff_seg.end_sec)
		and m_aligned.start_sec < cliff_seg.start_sec,
		"T7 独立节拍器轨可与悬崖共存且结束时间对齐、开始时间提前")
	_check_metronome_editing(level, m_aligned)

	editor.set_current_time(7.2, false)
	var added_prop: Chart.TrackPropData = editor.add_track_prop_at_current_time("bat", -1, -60, 10)
	_check(added_prop != null and added_prop.prop_type == "bat" and added_prop.lane == -1
		and added_prop.hit_score_delta == -60 and added_prop.miss_score_delta == 10,
		"T10 制谱器轨道部件轨支持放置蝙蝠并自定义撞击/未撞分值")

	_check_track_prop_editor(level, world, added_prop)

	# 序列化往返验证（含 visual_tracks / metronome_segments / track_props / perspective）
	var encoded: Dictionary = ChartLoader.to_dict(chart)
	var decoded: ChartLoader.LoadResult = ChartLoader.parse_dict(encoded)
	_check(decoded.ok and decoded.data != null and ChartLoader.to_dict(decoded.data) == encoded,
		"T5/T7/T10 新扩展谱面字段完整往返序列化")

	_check_perspective_editor(level, world)
	_check_bgm_import(level, bgm)
	_check_track_prop_contacts(level, world, bgm)

	level.set_chart_editor_open(false)

	# 清理临时测试文件
	for tmp: String in [TMP_SLOTS_CFG, TMP_PERSP_CFG, TMP_BGM_WAV, TMP_EDITED_CHART, TMP_VISUAL_CHART, TMP_METRO_CHART, TMP_SLOT_IMAGE]:
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))

	level.set_process(false)
	await create_timer(0.15).timeout
	for child: Node in level.audio_clock.get_children():
		if child is AudioStreamPlayer:
			child.stop()
	await create_timer(0.05).timeout
	_check(_file_hash(Level.CHART_PATH) == chart_hash, "磁盘 level1_chart.json 保持未污染")
	_finish(level)


func _check_perspective_editor(level: Level, stage: WorldStage) -> void:
	var editor: ChartEditor = level.chart_editor
	editor.set_perspective_tool_open(true)
	var config := level.get_perspective_config()
	config.reset_defaults()
	editor.bind_perspective_config(config)
	var rail := stage.get_node("TrackPerspectiveLayer/PaintedRail_center") as Polygon2D
	var train := stage.get_node("Pseudo3DTrainLayer") as Node2D
	var original_rail := rail.polygon
	var original_y := train.position.y
	var guide: ChartEditor.PerspectiveAreaGuide = editor.get_node("PerspectiveAreaGuide")
	var points := config.get_area_trapezoid(guide.size)
	_drag_perspective_handle(guide, points[0].lerp(points[1], 0.5), Vector2(0.0, 48.0))
	_check(train.position.y > original_y and rail.polygon != original_rail,
		"T9 消失点拖拽实时移动手绘轨道与车头接触点")
	var mesh_before := rail.polygon
	points = config.get_area_trapezoid(guide.size)
	_drag_perspective_handle(guide, points[1], Vector2(26.0, 0.0))
	_check(config.far_width > PerspectiveMath.PerspectiveConfig.DEFAULT_FAR_WIDTH
		and rail.polygon[2].x < mesh_before[2].x, "T9 远端宽度拖拽实时展宽远端轨道")
	points = config.get_area_trapezoid(guide.size)
	mesh_before = rail.polygon
	_drag_perspective_handle(guide, points[2], Vector2(-36.0, 0.0))
	_check(config.near_width < PerspectiveMath.PerspectiveConfig.DEFAULT_NEAR_WIDTH
		and rail.polygon[-1].x < mesh_before[-1].x, "T9 近端宽度拖拽实时压窄近端轨道")

	var chart := Chart.new()
	var node := Chart.ChartNodeData.new()
	node.id = "scale_node"
	node.time_sec = 1.3
	node.part_id = "cyan_arch"
	chart.nodes.append(node)
	var prop := Chart.TrackPropData.new()
	prop.id = "scale_prop"
	prop.time_sec = 1.3
	prop.prop_type = "weed"
	chart.track_props.append(prop)
	stage.sync_props(1.0, chart, {}, {})
	var node_sprite := stage.get_node("WorldPropsLayer/NodeProps/NodeProp_scale_node") as Sprite2D
	var prop_sprite := stage.get_node("WorldPropsLayer/TrackProps/TrackProp_scale_prop") as Sprite2D
	var before_y := node_sprite.position.y
	var before_prop_y := prop_sprite.position.y
	var speed: HSlider = editor._persp_sliders["world_scroll_speed"]["slider"]
	speed.value = 12.0
	_check(is_equal_approx(config.world_scroll_speed, 12.0) and node_sprite.position.y > before_y
		and prop_sprite.position.y > before_prop_y, "T9 速度滑条实时驱动元件与部件退行")
	stage.sync_props(1.0, chart, {}, {})
	var node_scale := node_sprite.scale
	var prop_scale := prop_sprite.scale
	var scale_slider: HSlider = editor._persp_sliders["prop_scale"]["slider"]
	scale_slider.value = 1.5
	_check(node_sprite.scale.is_equal_approx(node_scale * 1.5)
		and prop_sprite.scale.is_equal_approx(prop_scale * 1.5), "T9 缩放滑条实时驱动元件与部件")

	var customized := config.to_dict()
	editor._on_save_perspective_pressed(TMP_PERSP_CFG)
	_check(level.chart.perspective == customized, "T9 编辑器保存透视到谱面元数据")
	_check(ChartLoader.save_to_file(level.chart, TMP_EDITED_CHART) == OK, "T9/T10 保存带透视和部件的 JSON")
	var reloaded := ChartLoader.load_from_file(TMP_EDITED_CHART)
	_check(reloaded.ok and ChartLoader.to_dict(reloaded.data) == ChartLoader.to_dict(level.chart),
		"T9/T10 透视和已编辑部件的磁盘 JSON 完整往返")
	editor._on_reset_perspective_pressed()
	_check(rail.polygon == original_rail and is_equal_approx(train.position.y, original_y)
		and is_equal_approx(config.world_scroll_speed, PerspectiveMath.PerspectiveConfig.DEFAULT_WORLD_SCROLL_SPEED),
		"T9 恢复手绘轨道默认投影与退行速度")
	editor._on_load_perspective_pressed(TMP_PERSP_CFG)
	_check(config.to_dict() == customized and level.chart.perspective == customized
		and rail.polygon != original_rail, "T9 从文件恢复实时 2D 透视")
	var legacy := PerspectiveMath.PerspectiveConfig.new()
	legacy.apply_dict({"camera_fov": 50.0, "camera_height": 5.5, "camera_distance": 15.0,
		"camera_pitch_deg": -15.0, "world_scroll_speed": 12.0, "prop_scale": 1.4})
	_check(legacy.far_width != PerspectiveMath.PerspectiveConfig.DEFAULT_FAR_WIDTH
		and legacy.world_scroll_speed == 12.0 and legacy.prop_scale == 1.4,
		"T9 旧 JSON 摄像机参数迁移为 2D 透视并保留速度与缩放")
	editor._on_reset_perspective_pressed()
	level.scrub_to_time(editor.get_current_time())

func _drag_perspective_handle(guide: ChartEditor.PerspectiveAreaGuide, start: Vector2, offset: Vector2) -> void:
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = true
	button.position = guide.get_global_transform() * start
	root.push_input(button, true)
	var motion := InputEventMouseMotion.new()
	motion.position = button.position + offset
	motion.relative = offset
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	button.position = motion.position
	button.pressed = false
	root.push_input(button, true)


func _check_bgm_import(level: Level, bgm: AudioStreamPlayer) -> void:
	var editor: ChartEditor = level.chart_editor
	var chart: Chart = level.chart
	var original_path: String = chart.bgm_path
	_check(editor.import_bgm_and_generate_chart("user://_verify_v3_missing_file.ogg") < 0.0
		and chart.bgm_path == original_path and not chart.nodes.is_empty(),
		"T9 读取失败保留原谱面")
	for ext: String in ["wav", "ogg", "mp3"]:
		for directory: String in ["res://", "user://"]:
			var file_path: String = "%s_verify_v3_bgm_fixture.%s" % [directory, ext]
			var absolute_path: String = ProjectSettings.globalize_path(file_path)
			if ext == "wav":
				_write_test_wav(file_path, CODEC_TEST_DURATION)
			else:
				var encoded: String = OGG_FIXTURE if ext == "ogg" else MP3_FIXTURE
				var file := FileAccess.open(file_path, FileAccess.WRITE)
				if not _check(file != null, "写入测试音频 %s" % file_path):
					continue
				file.store_buffer(Marshalls.base64_to_raw(encoded).decompress_dynamic(4096, FileAccess.COMPRESSION_DEFLATE))
				file.close()
			var selected_path: String = file_path if directory == "res://" else absolute_path
			var expected_path: String = selected_path
			if directory == "res://":
				# A project file selected from the native filesystem dialog stays portable.
				editor._bgm_dialog.set_meta("generation_speed", 12.0)
				editor._bgm_dialog.file_selected.emit(absolute_path)
			else:
				editor.import_bgm_and_generate_chart(absolute_path, 12.0)
			_check(chart.bgm_path == expected_path and absf(chart.duration_sec - CODEC_TEST_DURATION) < 0.000001
				and chart.duration_sec == editor.get_duration_sec()
				and chart.duration_sec == level.audio_clock.get_duration_sec()
				and chart.duration_sec == chart.get_effective_duration_sec()
				and bgm.stream != null and bgm.stream.get_length() == chart.duration_sec,
				"T9 %s %s 路径精确定长且使用同一音频流" % [directory, ext])
			_check(chart.rail_sequence.sections.size() == 1 and is_equal_approx(chart.rail_sequence.speed_mps, 12.0)
				and is_equal_approx(chart.rail_sequence.section_end(chart.rail_sequence.sections[0]), chart.duration_sec),
				"按音乐精确时长与速度生成单轨")
			var far: Vector3 = chart.rail_sequence.world_point(chart.rail_sequence.sections[0], chart.duration_sec)
			_check(is_equal_approx(-far.z, chart.duration_sec * 12.0), "场景长度为音乐秒数乘速度")
			_check(chart.nodes.is_empty() and chart.segments.is_empty() and chart.visual_tracks.is_empty()
				and chart.metronome_segments.is_empty() and chart.track_props.is_empty()
				and not chart.visual_tracks_authored and not chart.metronome_segments_authored
				and editor.get_current_time() == 0.0 and editor._timeline_slider.max_value == chart.duration_sec,
				"T9 清空各轨并重置播放头")
			editor._timeline_slider.value = chart.duration_sec
			_check(level.audio_clock.get_song_time_sec() == chart.duration_sec, "T9 调整进度条到精确终点")
			editor.play_state_changed.emit(true)
			_check(bgm.playing, "T9 导入后可从头播放 %s" % ext)
			var beat_player: AudioStreamPlayer = level.audio_clock.get_node("Metronome")
			level.audio_clock.play_metronome_tick(true)
			_check(not beat_player.playing, "导入 BGM 后不叠加四槽节拍声")
			var previous_stream: AudioStream = bgm.stream
			_check(editor.import_bgm_and_generate_chart(selected_path) == chart.duration_sec
				and bgm.stream != previous_stream and not bgm.playing and not level.editor_preview_playing,
				"T9 播放中重载同一音频安全复位 %s" % ext)
			_check(ChartLoader.save_to_file(chart, TMP_EDITED_CHART) == OK, "T9 保存生成的空白 JSON")
			var reloaded: ChartLoader.LoadResult = ChartLoader.load_from_file(TMP_EDITED_CHART)
			if _check(reloaded.ok and reloaded.data.duration_sec == chart.duration_sec
				and reloaded.data.bgm_path == expected_path and reloaded.data.track_props.is_empty(),
				"T9 空白谱面磁盘往返"):
				level.audio_clock.setup(reloaded.data.bgm_path, reloaded.data.get_effective_duration_sec())
				_check(level.audio_clock.get_duration_sec() == chart.duration_sec, "T9 从保存的 BGM 路径重建时钟")
				level.audio_clock.play_metronome_tick(false)
				_check(not beat_player.playing, "重载带 BGM 的谱面仍不叠加节拍声")
			DirAccess.remove_absolute(absolute_path)
	_write_test_wav(TMP_BGM_WAV, 2.173125)
	editor.import_bgm_and_generate_chart(TMP_BGM_WAV)
	level.scrub_to_time(1.0, true)
	var stage = level.world_view.orbit_stage()
	_check(is_equal_approx(stage.map_position.z, -chart.rail_sequence.speed_mps)
		and is_equal_approx(level.speed_kmh, chart.rail_sequence.speed_mps * 3.6),
		"行驶预览位置和速度读数使用导入时的速度")
	# 后续用例手工构造转向和部件，覆盖旧谱面无地图时的换轨规则。
	chart.rail_sequence = preload("res://scripts/data/rail_sequence.gd").new()


func _check_track_prop_editor(level: Level, stage: WorldStage, added: Chart.TrackPropData) -> void:
	var editor: ChartEditor = level.chart_editor
	var track: ChartEditor.TimelineTrackControl = editor._timeline_track
	var picker: OptionButton = editor.find_child("TrackPropPicker", true, false)
	var lane: OptionButton = editor.find_child("TrackPropLane", true, false)
	var type: OptionButton = editor.find_child("TrackPropType", true, false)
	var time_field: SpinBox = editor.find_child("TrackPropTime", true, false)
	var hit_field: SpinBox = editor.find_child("TrackPropHitScore", true, false)
	var miss_field: SpinBox = editor.find_child("TrackPropMissScore", true, false)
	var apply: Button = editor.find_child("ApplyTrackProp", true, false)
	var delete: Button = editor.find_child("DeleteTrackProp", true, false)

	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(track._time_to_x(added.time_sec), track.PROP_TOP + track.PROP_LANE_HEIGHT * 0.5)
	track._gui_input(click)
	_check(editor._active_tab_index == 3 and picker.get_selected_metadata() == added.id
		and is_equal_approx(time_field.value, 7.2) and hit_field.value == -60 and miss_field.value == 10,
		"T10 点击独立部件轨可选择部件并载入字段")
	type.select(0)
	type.item_selected.emit(0)
	lane.select(2)
	lane.item_selected.emit(2)
	time_field.get_line_edit().text = "7.375"
	hit_field.get_line_edit().text = "53"
	miss_field.get_line_edit().text = "-7"
	apply.pressed.emit()
	_check(added.lane == 1 and added.prop_type == "weed" and added.time_sec == 7.375
		and added.hit_score_delta == 53 and added.miss_score_delta == -7,
		"T10 已选部件的时间、轨道、类型与整数分值可编辑")

	# Same-time props remain individually selectable on adjacent lanes.
	var bat: Chart.TrackPropData = editor.add_track_prop_at_current_time("bat", 0)
	_check(bat.hit_score_delta == -50 and bat.miss_score_delta == 0, "T10 蝙蝠使用默认 -50 / 0")
	click.position = Vector2(track._time_to_x(bat.time_sec), track.PROP_TOP + track.PROP_LANE_HEIGHT * 1.5)
	track._gui_input(click)
	_check(picker.get_selected_metadata() == bat.id, "T10 同一秒的不同轨部件可独立选择")
	var middle := stage.get_node_or_null("WorldPropsLayer/TrackProps/TrackProp_%s" % bat.id) as Sprite2D
	var right := stage.get_node_or_null("WorldPropsLayer/TrackProps/TrackProp_%s" % added.id) as Sprite2D
	var procedural := stage.get_procedural_track_layer() as ProceduralTrack
	_check(middle != null and right != null and middle.visible and right.visible
		and is_equal_approx(middle.position.x, procedural.project_lane(1.0, 0).x)
		and is_equal_approx(right.position.x, procedural.project_lane(1.0, 1).x)
		and middle.position.x < right.position.x and middle.position.y < right.position.y
		and middle.texture == stage._loaded_tex_paths[WorldStage.PROP_PATH + "prop_bat.png"]
		and right.texture == stage._loaded_tex_paths[WorldStage.PROP_PATH + "prop_weed.png"],
		"T10 杂草与蝙蝠沿所属轨道准时经过车头区域")
	var pose := right.transform
	level.scrub_to_time(added.time_sec - 0.3)
	_check(right.visible and right.position.y > pose.origin.y and right.scale.x > pose.x.length(),
		"T10 部件从近端推进并缩小")
	level.scrub_to_time(added.time_sec)
	_check(right.transform == pose, "T10 拖回同一时间确定性恢复部件投影")
	delete.pressed.emit()
	_check(not level.chart.track_props.has(bat) and level.chart.track_props.has(added) and not middle.visible,
		"T10 删除时只移除选中部件及其 2D 预览")


func _check_track_prop_contacts(level: Level, stage: WorldStage, bgm: AudioStreamPlayer) -> void:
	var editor: ChartEditor = level.chart_editor
	var chart: Chart = level.chart
	editor.set_current_time(0.5)
	var weed: Chart.TrackPropData = editor.add_track_prop_at_current_time("weed", 0)
	var bat: Chart.TrackPropData = editor.add_track_prop_at_current_time("bat", -1, -50, 7)
	editor.set_current_time(chart.duration_sec)
	var last: Chart.TrackPropData = editor.add_track_prop_at_current_time("bat", 0, -13)
	level.set_chart_editor_open(false)
	level.start_level()
	level.step_simulation(Level.STARTUP_GATE_DURATION_SEC + 0.05)
	bgm.stop()
	level.step_simulation(0.49)
	_check(level.resolved_prop_ids.is_empty() and level.score == 0, "T10 到达前不提前裁定")
	level.step_simulation(0.60)
	_check(level.score == 57 and level.resolved_prop_ids.get(weed.id) == "hit"
		and level.resolved_prop_ids.get(bat.id) == "avoided"
		and "撞到杂草 +50" in level.get_last_feedback_text() and "避开蝙蝠 +7" in level.get_last_feedback_text(),
		"T10 掉帧跨过同秒部件仍按轨道分别结分，并显示实际分差")
	var collided := stage.get_node_or_null("WorldPropsLayer/TrackProps/TrackProp_%s" % weed.id) as Sprite2D
	_check(collided != null and not collided.visible, "T10 碰撞后立即隐藏部件贴图")
	level.step_simulation(0.10)
	_check(level.score == 57 and level.prop_hit_count == 1 and level.prop_avoid_count == 1,
		"T10 重复推进不会重复触发")
	level.step_simulation(2.0)
	_check(level.get_game_state() == Level.GameState.FINISHED and level.score == 44
		and level.resolved_prop_ids.get(last.id) == "hit", "T10 音频终点的蝙蝠正常扣分")

	level.set_chart_editor_open(true)
	level.scrub_to_time(weed.time_sec)
	var sprite := stage.get_node_or_null("WorldPropsLayer/TrackProps/TrackProp_%s" % weed.id) as Sprite2D
	_check(sprite != null and sprite.visible and level.score == 44 and not level._prop_feedback_label.visible,
		"T10 拖回已撞位置恢复部件预览且无碰撞或得分副作用")
	level.set_chart_editor_open(false)
	_check(level.resolved_prop_ids.is_empty() and level.prop_hit_count == 0 and level.prop_avoid_count == 0,
		"T10 重启清空部件判定与计数")
	level.start_level()
	level.step_simulation(Level.STARTUP_GATE_DURATION_SEC + 0.05)
	bgm.stop()
	level.step_simulation(0.5)
	_check(level.score == 57 and level.prop_hit_count == 1, "T10 重启后同一个部件可以再次触发")
	level.restart_level()
	chart.track_props.clear()
	level.start_level()
	level.step_simulation(Level.STARTUP_GATE_DURATION_SEC + 0.05)
	bgm.stop()
	level.step_simulation(3.0)
	_check(level.get_game_state() == Level.GameState.FINISHED and level.score == 0 and level.resolved_prop_ids.is_empty(),
		"T10 零部件谱面可正常完成")

	level.restart_level()
	var turn := Chart.ChartNodeData.new()
	turn.id = "simultaneous_turn"
	turn.time_sec = 0.5
	turn.direction = "left"
	turn.target_slot = level.track_slots.get_slot_at_time(turn.time_sec, chart.timing.slot_step_sec)
	chart.nodes.append(turn)
	weed.time_sec = 0.495
	bat.time_sec = 0.5
	chart.track_props.assign([weed, bat])
	level.start_level()
	level.step_simulation(Level.STARTUP_GATE_DURATION_SEC + 0.05)
	level.audio_clock.seek_to(turn.time_sec, true)
	level.submit_lever_input("left")
	_check(level.resolved_prop_ids.get(weed.id) == "hit" and level.resolved_prop_ids.get(bat.id) == "hit"
		and level.feedback_label.visible and "接轨" in level.feedback_label.text
		and level._prop_feedback_label.visible and "撞到蝙蝠" in level._prop_feedback_label.text,
		"T10 转向前后按实际轨道裁定，同时保留接轨和部件反馈")
	level.restart_level()


func _check_audio_timing() -> void:
	var clock := AudioLatencyFixture.new()
	root.add_child(clock)
	clock.setup(TMP_BGM_WAV, 3.5, -0.30)
	clock.start()
	clock.advance_for_test(0.29)
	_check(not clock._bgm_started and is_equal_approx(clock.get_song_time_sec(), 0.29),
		"T6 负偏移在第一段静音期间保持连续谱面时间")
	clock.advance_for_test(0.02)
	_check(clock._bgm_started and is_equal_approx(clock.stream_start, 0.01)
		and is_equal_approx(clock.get_song_time_sec(), 0.31),
		"T6 过负偏移起点从对应音频采样开始，谱面时间连续")
	clock.set_paused(true)
	clock.advance_for_test(0.2)
	_check(is_equal_approx(clock.get_song_time_sec(), 0.31), "T6 暂停期间判定时钟冻结")
	clock.set_audio_offset(0.20)
	clock.set_paused(false)
	_check(is_equal_approx(clock.stream_start, 0.51) and is_equal_approx(clock.get_song_time_sec(), 0.31),
		"T6 暂停时调整为正偏移，恢复后应用到音频位置")

	clock._use_frame_time = false
	clock.reported_delay = 0.10
	var before_seek: int = Time.get_ticks_usec()
	clock.seek_to(0.65, true)
	var after_seek: int = Time.get_ticks_usec()
	var anchor: int = clock._clock_anchor_usec
	_check(is_equal_approx(clock.stream_start, 0.85) and anchor >= before_seek + 100000
		and anchor <= after_seek + 100000 and is_equal_approx(clock.get_song_time_sec(), 0.65),
		"T6 模拟 100ms 输出等待，延迟只加到一次起播时钟锚点，与偏移独立")
	clock._clock_anchor_usec = Time.get_ticks_usec() - 50000
	_check(absf(clock.get_song_time_sec() - 0.70) < 0.02, "T6 输入实时取样无需等待下一帧推进")
	clock.set_scrub_time(0.40)
	_check(is_equal_approx(clock.get_song_time_sec(), 0.40) and not clock.is_playing(),
		"T6 编辑器向后定位保留精确谱面时间")
	clock.free()


func _check_overlapping_judgment(level: Level) -> void:
	var chart := Chart.new()
	var earlier := Chart.ChartNodeData.new()
	earlier.id = "preceding"
	earlier.time_sec = 1.85
	earlier.direction = "left"
	var later := Chart.ChartNodeData.new()
	later.id = "matching"
	later.time_sec = 2.25
	later.direction = "right"
	later.target_slot = 1
	chart.nodes.assign([earlier, later])
	var candidate: Chart.ChartNodeData = Rules.find_best_candidate_node(chart.nodes, {}, 2.0, 0.28, "right")
	_check(candidate == later and Rules.evaluate_lever_input(later, 2.0, "right", 1, 0.28) == Rules.Outcome.HIT,
		"T6 重叠判定窗口先匹配方向，接受距节点 0.25 秒的有效输入")
	_check(Rules.compute_active_slot(0.30, 0.10) == 4 and Rules.compute_active_slot(0.2999, 0.10) == 3,
		"T6 十进制节拍的整槽边界可靠切换，边界前保留原槽")
	chart.scoring.reset_combo_on_miss = false
	var penalty: Dictionary = Rules.apply_score(100, 3, 3, Rules.Outcome.WRONG_SLOT, chart, later)
	_check(penalty["score"] == 50 and penalty["combo"] == 0, "T6 错槽始终扣分并断连击")
	chart.nodes.assign([later])
	level.rhythm_chart.sync_notes(later.time_sec + 0.27, chart, {})
	_check(level.rhythm_chart.get_visible_note_count() == 1, "T6 判定窗口最后 0.03 秒仍显示待判音符")
	level.rhythm_chart.sync_notes(later.time_sec + 0.281, chart, {})
	_check(level.rhythm_chart.get_visible_note_count() == 0, "T6 判定窗口关闭后才隐藏待判音符")


func _check_slot_customization(level: Level) -> void:
	var panel: PanelContainer = level._slot_custom_panel
	var dialog: FileDialog = level._slot_custom_dialog
	var trigger: Button = level.find_child("SlotsConfigButton", true, false) as Button
	var reset: Button = panel.find_child("ResetSlotConfiguration", true, false) as Button if panel != null else null
	if not _check(trigger != null and panel != null and dialog != null and reset != null
			and not level._slot_custom_rows.is_empty(), "T6 槽位配置界面挂载完整"):
		return
	var original: TrackSlots = level.track_slots
	var slots := SlotConfigFixture.new()
	level.add_child(slots)
	level.track_slots = slots
	slots.reset_slot_config()
	trigger.pressed.emit()
	var row: HBoxContainer = level._slot_custom_rows[0].get_parent() as HBoxContainer
	var move_right: Button = row.get_child(2) as Button
	var builtin: Button = row.get_child(3) as Button
	var browse: Button = row.get_child(4) as Button
	move_right.pressed.emit()
	_check(panel.visible and slots.get_slot_order() == [2, 1, 3, 4],
		"T6 游戏界面可打开槽位配置并调换图标")
	builtin.pressed.emit()
	_check(slots.get_slot_texture_path(0) == TrackSlots.DEFAULT_ICON_PATHS[2],
		"T6 配置界面可替换内置图标")
	for step: int in range(5):
		slots.update_cycle(step * 0.5, 0.5, true)
		_check(slots.get_active_slot() == step % 4 + 1 and slots._pointer_slot == float(step % 4 + 1),
			"T6 调序后指针与判定采样按位置循环到槽 %d" % (step % 4 + 1))
	var icon: Image = Image.create(16, 8, false, Image.FORMAT_RGBA8)
	icon.fill(Color(0.13, 0.51, 0.74))
	icon.set_pixel(0, 0, Color.hex(int(Time.get_ticks_usec()) & 0xffffffff))
	_check(icon.save_png(TMP_SLOT_IMAGE) == OK, "T6 生成自定义图片测试素材")
	browse.pressed.emit()
	_check(dialog.visible, "T6 配置界面可打开本地图片选择器")
	dialog.file_selected.emit(ProjectSettings.globalize_path(TMP_SLOT_IMAGE))
	dialog.hide()
	var managed_icon: String = slots.get_slot_texture_path(0)
	DirAccess.remove_absolute(TMP_SLOT_IMAGE)
	var reloaded := TrackSlots.new()
	_check(managed_icon.begins_with(TrackSlots.CUSTOM_ICON_DIR + "/")
		and reloaded.load_slot_config(TMP_SLOTS_CFG)
		and reloaded.get_slot_texture_path(0) == managed_icon and reloaded.get_slot_order() == [2, 1, 3, 4],
		"T6 自定义贴图独立保存，源图移除后仍可随槽位配置读取")
	reset.pressed.emit()
	_check(reloaded.load_slot_config(TMP_SLOTS_CFG) and reloaded.get_slot_order() == [1, 2, 3, 4]
		and reloaded.get_slot_texture_path(0) == TrackSlots.DEFAULT_ICON_PATHS[0], "T6 通过界面恢复并保存默认顺序及图标")
	if managed_icon.begins_with(TrackSlots.CUSTOM_ICON_DIR + "/"):
		DirAccess.remove_absolute(managed_icon)
	reloaded.free()
	trigger.pressed.emit()
	level.track_slots = original
	slots.free()


func _check_metronome_gameplay(level: Level) -> void:
	var beats: Array[int] = []
	var record_beat := func(index: int, _accent: bool) -> void: beats.append(index)
	level.metronome.beat_triggered.connect(record_beat)
	var player: AudioStreamPlayer = level.audio_clock.get_node("Metronome")
	_step_to(level, 9.49)
	_check(not level.metronome.visible and beats.is_empty() and level.track_slots.visible,
		"游戏只显示底部四槽")
	_step_to(level, 9.51)
	_check(not level.metronome.visible and beats.is_empty() and player.stream != null,
		"节拍音由底部四槽产生")
	_step_to(level, 15.25)
	_check(not level.metronome.visible and level.track_slots.visible, "旧区间结束后底部四槽继续轮转")
	level.metronome.beat_triggered.disconnect(record_beat)


func _check_metronome_editing(level: Level, aligned: Chart.MetronomeSegmentData) -> void:
	if aligned == null:
		return
	var editor: ChartEditor = level.chart_editor
	var chart: Chart = level.chart
	var tab: Button = editor.find_child("MetronomeTab", true, false) as Button
	var start: SpinBox = editor.find_child("MetronomeStart", true, false) as SpinBox
	var update: Button = editor.find_child("UpdateMetronomeSegment", true, false) as Button
	var delete: Button = editor.find_child("DeleteMetronomeSegment", true, false) as Button
	if not _check(tab != null and start != null and update != null and delete != null,
			"T7 制谱器独立轨入口与编辑控件挂载完整"):
		return
	tab.pressed.emit()
	start.value = 5.0
	update.pressed.emit()
	_check(update.is_visible_in_tree() and is_equal_approx(aligned.start_sec, 5.0)
		and is_equal_approx(aligned.end_sec, 8.0) and not aligned.linked_segment_id.is_empty(),
		"T7 独立编辑页可修改开始时间并保持悬崖结束时间对齐")
	level.scrub_to_time(5.1)
	_check(not level.metronome.visible, "预览旧节拍数据时顶部组件隐藏")
	level.scrub_to_time(7.0)
	_check(not level.metronome.visible and chart.get_segment_at(7.0).track_type == "cliff",
		"退役的顶部组件不影响旧悬崖数据")
	level.scrub_to_time(8.01)
	_check(not level.metronome.visible, "T7 向前拖出区间后立即隐藏")
	level.scrub_to_time(7.0)
	_check(not level.metronome.visible and not (level.audio_clock.get_node("Metronome") as AudioStreamPlayer).playing,
		"拖动预览保持静音")

	_check(ChartLoader.save_to_file(chart, TMP_METRO_CHART) == OK, "T7 可保存独立节拍器编辑")
	var edited: ChartLoader.LoadResult = ChartLoader.load_from_file(TMP_METRO_CHART)
	_check(edited.ok and edited.data.get_metronome_segment_at(5.1) != null,
		"T7 保存后重载保留编辑结果")
	var prior: Array[Chart.MetronomeSegmentData] = chart.metronome_segments.duplicate()
	while not chart.metronome_segments.is_empty() and not delete.disabled:
		var before: int = chart.metronome_segments.size()
		delete.pressed.emit()
		if chart.metronome_segments.size() == before:
			break
	_check(ChartLoader.save_to_file(chart, TMP_METRO_CHART) == OK, "T7 可保存清空后的独立轨")
	var empty: ChartLoader.LoadResult = ChartLoader.load_from_file(TMP_METRO_CHART)
	_check(empty.ok and empty.data.metronome_segments.is_empty() and empty.data.uses_metronome_track()
		and not level.metronome.visible and chart.get_segment_at(7.0).track_type == "cliff",
		"T7 删除最后区间后悬崖保留，节拍器保持隐藏，空轨可保存重载")
	chart.metronome_segments = prior
	editor.bind_chart(chart, level.audio_clock.get_duration_sec())
	level.scrub_to_time(7.0)
	var tracker: MapTracker = level.map_tracker
	var position: Vector2 = tracker.get_marker_position()
	level.scrub_to_time(5.0)
	_check(tracker.get_marker_position().y > position.y, "T8 编辑器向后拖动，追踪点沿同一路径倒回")
	level.scrub_to_time(7.0)
	_check(tracker.get_marker_position().is_equal_approx(position), "T8 编辑器回到同一秒，追踪点返回同一坐标")


func _check_map_geometry() -> void:
	var chart := Chart.new()
	var directions: Array[String] = ["left", "left", "right"]
	for i: int in range(directions.size()):
		var node := Chart.ChartNodeData.new()
		node.id = str(i)
		node.time_sec = 2.0 + i
		node.direction = directions[i]
		chart.nodes.append(node)
	var tracker := MapTracker.new()
	root.add_child(tracker)
	tracker.configure_from_chart(chart, 10.0)
	tracker.sync_timeline(1.0, 10.0)
	var before: Vector2 = tracker.get_marker_position()
	tracker.sync_timeline(1.9, 10.0)
	var approach: Vector2 = tracker.get_marker_position()
	tracker.sync_timeline(2.7, 10.0)
	var left: Vector2 = tracker.get_marker_position()
	tracker.sync_timeline(3.6, 10.0)
	var still_left: Vector2 = tracker.get_marker_position()
	_check(tracker.get_turn_bend_count() == 2 and is_equal_approx(before.x, approach.x)
		and before.y > approach.y and left.x < approach.x and is_equal_approx(left.x, still_left.x),
		"T8 直道横坐标恒定，外侧轨道上再次同向扳杆不添加弯道")
	tracker.sync_gameplay(2.7, 0, "normal", {})
	_check(is_equal_approx(tracker.get_marker_position().x, before.x), "T8 游戏中漏按不会把追踪点带入预测弯道")
	tracker.sync_gameplay(2.8, 1, "normal", {"1": "wrong"})
	tracker.sync_gameplay(3.5, 1, "normal", {"1": "wrong"})
	_check(tracker.get_marker_position().x > before.x,
		"T8 游戏中按实际变道时刻与方向移动，已判定元件不再重复预测")
	tracker.free()


func _check_train_art(stage: WorldStage) -> void:
	var train := stage.get_node("Pseudo3DTrainLayer/TrainComposite") as Polygon2D
	_check(train.texture == stage._loaded_tex_paths[WorldStage.TRAIN_PATH + "train_full_composite.png"]
		and train.polygon.size() == 4 and train.uv.size() == 4, "T3 手绘列车使用整图 UV 网格")
	for file: String in ["train_front_face.png", "train_roof_body.png", "train_side_left.png",
			"train_side_right.png", "train_connector.png"]:
		_check(stage._loaded_tex_paths.has(WorldStage.TRAIN_PATH + file), "T3 保留列车拆件 " + file)

func _check_turn_interruptions(level: Level, stage: WorldStage) -> void:
	var train := stage.get_node("Pseudo3DTrainLayer") as Node2D
	var track := stage.get_node("TrackPerspectiveLayer") as Node2D
	var anchor := stage.train_nose_contact_anchor
	stage.trigger_train_turn("left", -1)
	level.step_simulation(0.12)
	_check(stage.get_turn_phase_name() == "turning" and train.position.x < anchor.x
		and train.rotation < 0.0 and track.position == Vector2.ZERO, "T3 2D 车身先偏移并倾斜")
	level.step_simulation(0.24)
	_check(stage.get_turn_phase_name() == "camera_following" and track.position.x > 0.0,
		"T3 2D 轨道和场景随转向跟进")
	level.step_simulation(0.15)
	_check(stage.get_turn_phase_name() == "recentering" and absf(train.position.x - anchor.x) < 35.0,
		"T3 回中阶段车头逐渐归位")
	level.step_simulation(0.21)
	_check(stage.get_turn_phase_name() == "idle" and stage.get_train_lane() == -1
		and train.position == anchor and train.rotation == 0.0 and track.position == Vector2.ZERO,
		"T3 左轨落定后恢复完全稳态")

	stage.trigger_train_turn("left", -2)
	stage.set_running_visual(false, 0.30)
	var before := train.transform
	var track_before := track.transform
	stage.trigger_train_turn("right", 0)
	stage.set_running_visual(false, 0.0)
	_check(train.transform == before and track.transform == track_before and stage.get_train_lane() == 0,
		"T3 边界限位与反向输入从当前姿态平滑衔接")
	stage.set_running_visual(false, WorldStage.TURN_TOTAL_SEC)
	_check(train.position == anchor and track.position == Vector2.ZERO, "T3 反向后回中")

	stage.trigger_train_turn("right", 1)
	stage.set_running_visual(false, 0.12)
	stage.set_hazard_state("cliff_fall")
	stage.set_running_visual(false, 0.18)
	var cliff_fx := stage.get_node("WorldPropsLayer/CliffBreak") as Sprite2D
	_check(train.position.y > anchor.y and stage.get_turn_phase_name() == "idle"
		and cliff_fx.visible and cliff_fx.global_position == train.global_position,
		"T3 掉崖取消转向且接触点特效随车")
	stage.set_hazard_state("blackout")
	_check(stage.modulate.r < 0.2, "T3 掉崖后黑屏")
	stage.set_hazard_state("recover")
	stage.set_running_visual(false, 0.65)
	stage.set_hazard_state("normal")
	_check(stage.modulate == Color.WHITE and train.position == anchor and train.rotation == 0.0,
		"T3 恢复后车头回到接触点")

	stage.set_scroll_phase_deterministic(5.0, level.chart)
	var seek_pose := train.transform
	stage.set_hazard_state("cliff_fall")
	stage.set_scroll_phase_deterministic(5.0, level.chart)
	_check(train.transform == seek_pose and stage.get_train_lane() == -1,
		"T3 重复拖到同一时间还原相同轨道与车姿")
	level.restart_level()
	_check(stage.get_train_lane() == 0 and stage.get_turn_phase_name() == "idle",
		"T3 关卡重开清理转向与车道状态")

func _check_world_movement(level: Level, stage: WorldStage) -> void:
	for file: String in ["bg_tunnel_base.png", "bg_ground_base.png",
			"bg_left_slope_tile.png", "bg_right_wall_tile.png"]:
		_check(stage._loaded_tex_paths.has(WorldStage.BG_PATH + file), "T4 恢复手绘背景 " + file)
	for file: String in ["track_straight_tile.png", "track_branch_left.png", "track_branch_right.png",
			"track_cliff_break.png", "track_connect_fx.png"]:
		_check(stage._loaded_tex_paths.has(WorldStage.TRACK_PATH + file), "T4 恢复手绘轨道 " + file)
	var procedural := stage.get_procedural_track_layer() as ProceduralTrack
	for layer: String in ["SliceOverlayRoot", "AutoBrushSeamOverlay", "ProceduralCliffOverlay",
			"ProceduralRepairOverlay", "TurnIndicatorLayer"]:
		_check(procedural.has_node(layer), "T4 2D 轨道叠加层 " + layer)
	_check(procedural.get_slice_count() >= 30, "T4 透视轨道纹理切片就绪")

	var base := stage.get_node("BackgroundLayer") as Node2D
	var slope := stage._left_tiles[0]
	var before := slope.position
	var wrap := 1.0 / 0.14
	stage.set_scroll_phase_deterministic(wrap - 0.001, null)
	var far := slope.position
	var far_alpha := slope.self_modulate.a
	stage.set_scroll_phase_deterministic(wrap + 0.001, null)
	_check(far.y < slope.position.y and far_alpha < 0.001 and slope.self_modulate.a < 0.001
		and slope.position.distance_to(before) < 1.0 and base.position == Vector2.ZERO,
		"T4 背景固定，两侧透明景物在远近端渐隐循环")

	var first := level.chart.nodes[0]
	stage.sync_props(first.time_sec - 0.29, level.chart, {}, {})
	var indicator := procedural.get_node("TurnIndicatorLayer") as ProceduralTrack.TurnIndicatorLayer
	_check(indicator.active and not indicator.is_in_judge_zone(), "T4 接近转向时显示提示牌")
	stage.sync_props(first.time_sec - 0.27, level.chart, {}, {})
	_check(indicator.is_in_judge_zone(), "T4 进入 0.28 秒窗口时高亮提示牌")
	level.restart_level()

func _check_visual_brush(level: Level, stage: WorldStage) -> void:
	var editor: ChartEditor = level.chart_editor
	var chart: Chart = level.get_chart()
	var timeline := editor._timeline_track
	var logic_before: Array[Chart.TrackSegmentData] = chart.segments.duplicate()
	editor._switch_tab(1)
	editor._brush_toggle.button_pressed = true
	editor._switch_tab(2)
	editor._visual_style_option.item_selected.emit(1)
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	mouse.position = Vector2(timeline._time_to_x(5.18), 75.0)
	timeline._gui_input(mouse)
	mouse.pressed = false
	mouse.position.x = timeline._time_to_x(5.23)
	timeline._gui_input(mouse)
	var painted: Chart.VisualTrackSegmentData = chart.get_visual_track_at(5.2, 1)
	_check(painted != null and painted.style == "cliff_gap" and editor._visual_lane_option.selected == 2,
		"T5 从右轨行拖刷 0.05 秒断崖，切换逻辑和画面标签时笔刷独立")
	_check(chart.segments == logic_before, "T5 画面刷入保持逻辑轨道区间")

	level.scrub_to_time(5.2)
	var speed := stage.get_perspective_config().scroll_multiplier() / ProceduralTrack.BRUSH_LEAD_SEC
	var clipped: Array[Vector2] = _style_intervals(stage, 1, "cliff_gap")
	var expected := Vector2.ONE + Vector2(-0.03, 0.02) * speed
	_check(clipped.size() == 1 and clipped[0].distance_to(expected) < 0.001,
		"T5 短区间确实生成 2D 断轨，起止点与笔刷时间精确对应")
	var procedural := stage.get_procedural_track_layer() as ProceduralTrack
	_check(not _style_intervals(stage, -1, "straight").is_empty()
		and not _style_intervals(stage, 0, "straight").is_empty()
		and procedural.project_lane(0.6, -1).x < procedural.project_lane(0.6, 0).x
		and procedural.project_lane(0.6, 0).x < procedural.project_lane(0.6, 1).x,
		"T5 左中右画面轨同时存在并分开投影")
	level.scrub_to_time(1.2)
	_check(_style_intervals(stage, 1, "cliff_gap").is_empty(), "T5 尚未进入生成窗口的画面轨没有出现在池内")
	level.world_view.set_running_visual(true, 0.8)
	level.world_view.sync_props(5.2, chart, {}, {})
	_check(_style_intervals(stage, 1, "cliff_gap") == clipped,
		"T5 同一歌曲时间的运行更新与编辑器拖动生成相同轨道")
	level.scrub_to_time(5.26)
	var moved: Array[Vector2] = _style_intervals(stage, 1, "cliff_gap")
	_check(moved.size() == 1 and moved[0].distance_to(expected + Vector2.ONE * 0.06 * speed) < 0.001,
		"T5 画面轨沿相同世界速度退远，区间长度保持")
	level.scrub_to_time(5.2)
	_check(_style_intervals(stage, 1, "cliff_gap") == clipped, "T5 来回拖动精确还原轨形")

	var repair: Chart.VisualTrackSegmentData = editor.paint_visual_track_segment(5.19, 5.25, 1, "repair_bridge")
	_check(repair != null and chart.get_visual_track_at(5.185, 1) != null
		and chart.get_visual_track_at(5.185, 1).style == "cliff_gap"
		and chart.get_visual_track_at(5.19, 1) == repair
		and chart.get_visual_track_at(5.20, 0) != null,
		"T5 同轨覆盖保留短余段，区间采用左闭右开，其他轨照常显示")
	_check(not _style_intervals(stage, 1, "repair_bridge").is_empty(),
		"T5 补道桥画面样式实时应用")
	editor.set_current_time(5.2, true)
	_check(editor.clear_visual_track_at_current_time(1) and chart.get_visual_track_at(5.2, 1) == null
		and chart.get_visual_track_at(5.2, 0) != null
		and _style_intervals(stage, 1, "repair_bridge").is_empty(),
		"T5 清除指定车道区间后预览立即移除该轨，邻轨保留")

	var authored := Chart.new()
	authored.duration_sec = 10.0
	var standalone := ChartEditor.new()
	root.add_child(standalone)
	standalone.bind_chart(authored, authored.duration_sec)
	standalone.paint_visual_track_segment(0.0, 4.0, 0)
	standalone.set_current_time(2.0, false)
	_check(standalone.clear_visual_track_at_current_time(0)
		and ChartLoader.save_to_file(authored, TMP_VISUAL_CHART) == OK,
		"T5 擦除最后一段后仍可保存画面轨")
	standalone.free()
	var loaded: ChartLoader.LoadResult = ChartLoader.load_from_file(TMP_VISUAL_CHART)
	if _check(loaded.ok and loaded.data.uses_visual_tracks() and loaded.data.visual_tracks.is_empty(),
			"T5 显式空 visual_tracks 持久化"):
		stage.sync_props(2.0, loaded.data, {}, {})
		var base_rail := stage.get_node("TrackPerspectiveLayer/PaintedRail_center") as Polygon2D
		var authored_has_rail := base_rail.visible
		var payload: Dictionary = ChartLoader.to_dict(loaded.data)
		payload.erase("visual_tracks")
		var legacy: ChartLoader.LoadResult = ChartLoader.parse_dict(payload)
		stage.sync_props(2.0, legacy.data, {}, {})
		_check(not authored_has_rail and legacy.ok and base_rail.visible,
			"T5 显式空谱面保持擦除，旧谱面仍使用默认直轨")
	level.scrub_to_time(5.2)


func _style_intervals(stage: WorldStage, lane: int, style: String) -> Array[Vector2]:
	var intervals: Array[Vector2] = []
	var procedural := stage.get_procedural_track_layer() as ProceduralTrack
	for span: Dictionary in procedural.get_brush_spans():
		if span["lane"] == lane and span["style"] == style:
			intervals.append(span["depths"])
	return intervals

func _check_gate_chart_inputs(level: Level, stage: WorldStage) -> void:
	var chart: Chart = level.get_chart()
	var payload: Dictionary = ChartLoader.to_dict(chart)
	var first_node: Dictionary = payload["nodes"][0]
	for part_id: String in ChartEditor.PART_IDS:
		_check(not Chart.is_startup_gate_part(part_id), "T2 发车闸门已从制谱器元件库移除")
	_check(ChartLoader.load_from_file(Level.CHART_PATH).ok, "T2 默认谱面通过发车闸门约束")

	level.set_chart_editor_open(true)
	level.chart_editor.set_current_time(1.0, true)
	var node_count: int = chart.nodes.size()
	for alias: String in ["yellow_barrier", "prop_yellow_barrier", "  PROP_YELLOW_BARRIER.png  "]:
		first_node["part_id"] = alias
		var rejected := ChartLoader.parse_dict(payload)
		_check(not rejected.ok and rejected.errors.size() == 1
			and rejected.errors[0].contains("黄色栏子"), "T2 加载时拒绝 %s" % alias)
		_check(level.chart_editor.add_node_at_current_time("left", 1, alias) == null
			and chart.nodes.size() == node_count, "T2 制谱器拒绝新增 %s" % alias)
	level.set_chart_editor_open(false)

	var injected: Chart = ChartLoader.parse_dict(ChartLoader.to_dict(chart)).data
	var first: Chart.ChartNodeData = injected.nodes[0]
	var prop_path: String = "WorldPropsLayer/NodeProps/NodeProp_%s" % first.id
	level.world_view.sync_props(first.time_sec, injected, {})
	var sprite := stage.get_node_or_null(prop_path) as Sprite2D
	_check(sprite != null and sprite.visible, "T2 正常谱面元件可生成")
	first.part_id = "prop_yellow_barrier"
	level.world_view.sync_props(first.time_sec, injected, {})
	_check(sprite != null and not sprite.visible, "T2 运行时过滤绕过读谱校验的闸门，清理已复用的元件")
	level.restart_level()


func _check_gate_editor(level: Level, stage: WorldStage, bgm: AudioStreamPlayer) -> void:
	level.start_level()
	level.step_simulation(0.25)
	level.set_chart_editor_open(true)
	_check(level.get_game_state() == Level.GameState.IDLE and stage.is_startup_gate_visible()
		and stage.get_startup_gate_progress() == 0.0 and not bgm.playing,
		"T2 抬杆时打开制谱器会取消发车，零秒静态预览为关闭姿态")
	level.chart_editor._toggle_play()
	_check(not stage.is_startup_gate_visible() and bgm.playing,
		"T2 从零秒播放制谱预览时立即隐藏闸门")
	level.chart_editor.set_current_time(0.01, true)
	level.chart_editor._toggle_play()
	_check(not stage.is_startup_gate_visible() and not bgm.playing, "T2 暂停在首个正时间点仍隐藏闸门")
	level.chart_editor.set_current_time(0.0, true)
	_check(stage.is_startup_gate_visible() and stage.get_startup_gate_progress() == 0.0,
		"T2 拖回零秒显示关闭姿态")
	level.set_chart_editor_open(false)

	level.start_level()
	level.step_simulation(Level.STARTUP_GATE_DURATION_SEC)
	bgm.stop()
	level.step_simulation(0.3)
	level.set_chart_editor_open(true)
	_check(level.chart_editor.get_current_time() > 0.0 and not stage.is_startup_gate_visible(),
		"T2 行进中打开制谱器，沿用当前时间并隐藏闸门")
	level.restart_level()
	_check(not level.is_chart_editor_open() and level.get_game_state() == Level.GameState.IDLE
		and stage.is_startup_gate_visible() and stage.get_startup_gate_progress() == 0.0
		and level.audio_clock.get_song_time_sec() == 0.0 and not bgm.playing,
		"T2 从制谱器重开回到可发车的关闭待机")


func _check_gate_and_cruise(level: Level, stage: WorldStage, bgm: AudioStreamPlayer) -> void:
	var world := level.world_view
	var arm := stage.get_node("WorldPropsLayer/StartupYellowGate") as Node2D
	var beam := arm.get_node("YellowBarrier") as Sprite2D
	var train := stage.get_node("Pseudo3DTrainLayer") as Node2D
	var background := stage.get_node("BackgroundLayer") as Node2D
	var sleeper := stage._sleepers[0]
	var scenery := stage._left_tiles[0]
	var scenery_positions: Array[Vector2] = [sleeper.position, scenery.position]
	var train_pose := train.transform
	var background_pose := background.transform
	var canvas_items: Array[Node] = level.get_node("HudLayer/HudRoot").find_children("*", "Control", true, false)
	canvas_items.append_array(world.get_node("SwitchmanLayer").get_children())
	var canvas_poses: Dictionary = {}
	for item: CanvasItem in canvas_items:
		canvas_poses[item] = item.get_global_transform()

	_check(level.tuning_panel.get_slider("speed_lines_intensity") == null
		and level.tuning_panel.get_slider("train_sway_intensity") == null,
		"T1 已移除速度线与车身摇晃的调参入口")
	_check(level.get_game_state() == Level.GameState.IDLE and stage.is_startup_gate_visible()
		and stage.get_startup_gate_progress() == 0.0 and arm.rotation == 0.0
		and arm.get_child_count() == 1
		and beam.texture == stage._loaded_tex_paths[WorldStage.PROP_PATH + "prop_yellow_barrier.png"]
		and level.speed_kmh == 0.0 and world.get_scroll_phase() == 0.0
		and level.audio_clock.get_song_time_sec() == 0.0 and not level.audio_clock.is_playing() and not bgm.playing,
		"T2 初始闭门使用黄色栏子贴图，列车停在零秒")

	level.start_button.pressed.emit()
	level.step_simulation(0.25)
	level.restart_level()
	_check(level.get_game_state() == Level.GameState.IDLE and not level.start_button.disabled
		and stage.is_startup_gate_visible() and arm.rotation == 0.0 and level.gate_open_elapsed == 0.0,
		"T2 抬杆中途重开可干净复位")
	level.start_button.pressed.emit()
	level.step_simulation(0.35)
	var progress: float = stage.get_startup_gate_progress()
	level.start_button.pressed.emit()
	level.pause_button.pressed.emit()
	for key: Key in [KEY_ESCAPE, KEY_P]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = true
		root.push_input(event)
	_check(level.get_game_state() == Level.GameState.STARTING and level.start_button.disabled
		and level.pause_button.disabled and not level.pause_overlay.visible
		and stage.is_startup_gate_visible() and arm.rotation < 0.0
		and is_equal_approx(progress, 0.5) and stage.get_startup_gate_progress() == progress
		and level.audio_clock.get_song_time_sec() == 0.0 and level.speed_kmh == 0.0
		and not level.audio_clock.is_playing() and not bgm.playing
		and world.get_scroll_phase() == 0.0 and train.transform == train_pose and background.transform == background_pose
		and [sleeper.position, scenery.position] == scenery_positions,
		"T2 启动锁定，Esc/P/暂停键不打断抬杆，BGM、计时和场景保持静止")
	level.step_simulation(Level.STARTUP_GATE_DURATION_SEC * 0.9995 - level.gate_open_elapsed)
	_check(level.get_game_state() == Level.GameState.STARTING
		and stage.is_startup_gate_visible() and not bgm.playing and level.audio_clock.get_song_time_sec() == 0.0,
		"T2 接近抬杆终点时闸门仍显示，BGM 与计时尚未启动")
	level.step_simulation(0.01)
	_check(level.get_game_state() == Level.GameState.RUNNING and not stage.is_startup_gate_visible()
		and stage.get_startup_gate_progress() == 1.0 and not level.pause_button.disabled
		and level.audio_clock.is_playing() and bgm.playing and world.get_scroll_phase() == 0.0,
		"T2 闸门完全打开后才进入行驶态并启动 BGM")
	bgm.stop()
	var steady: bool = true
	for i: int in range(10):
		level.step_simulation(0.03)
		steady = steady and level.get_game_state() == Level.GameState.RUNNING
		steady = steady and level.get_hazard_state() == Level.HazardState.NORMAL
		steady = steady and train.transform == train_pose and background.transform == background_pose
		for item: CanvasItem in canvas_poses:
			steady = steady and item.get_global_transform() == canvas_poses[item]
	_check(steady, "T1 巡航时逐帧核对列车、背景、扳道工、操作台和 HUD 的实际变换")
	_check(level.audio_clock.get_song_time_sec() > 0.0 and world.get_scroll_phase() > 0.0
		and sleeper.position.y < scenery_positions[0].y and scenery.position.y < scenery_positions[1].y and not stage.is_startup_gate_visible(),
		"T1/T2 开闸后由枕木与两侧叠图退行表现前进，闸门持续隐藏")


func _step_to(level: Level, target_sec: float) -> void:
	for _i: int in range(ceili(target_sec / 0.05) + 4):
		var rem: float = target_sec - level.audio_clock.get_song_time_sec()
		if rem <= 0.0001 or not level.audio_clock.is_playing():
			break
		level.step_simulation(minf(0.05, rem))


func _write_test_wav(path: String, duration_sec: float) -> void:
	var sample_rate: int = 8000
	var num_samples: int = roundi(duration_sec * sample_rate)
	var data_size: int = num_samples * 2
	var buf := StreamPeerBuffer.new()
	buf.big_endian = false
	buf.put_data("RIFF".to_ascii_buffer())
	buf.put_u32(36 + data_size)
	buf.put_data("WAVE".to_ascii_buffer())
	buf.put_data("fmt ".to_ascii_buffer())
	buf.put_u32(16)
	buf.put_u16(1) # PCM
	buf.put_u16(1) # mono
	buf.put_u32(sample_rate)
	buf.put_u32(sample_rate * 2)
	buf.put_u16(2)
	buf.put_u16(16)
	buf.put_data("data".to_ascii_buffer())
	buf.put_u32(data_size)
	var pcm := PackedByteArray()
	pcm.resize(data_size)
	buf.put_data(pcm)
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_buffer(buf.data_array)
		f.close()


func _file_hash(path: String) -> String:
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""


func _matches_source_texture(texture: Texture2D, path: String) -> bool:
	if texture == null or not FileAccess.file_exists(path):
		return false
	var source: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	var actual: Image = texture.get_image()
	return source != null and actual != null and actual.get_size() == source.get_size() \
		and actual.get_data() == source.get_data()


func _check(condition: bool, label: String) -> bool:
	if not condition:
		_failures += 1
		push_error("%s FAIL: %s" % [PREFIX, label])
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

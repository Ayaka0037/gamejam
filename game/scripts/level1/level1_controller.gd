class_name Level1Controller
extends Node2D

const Chart = preload("res://scripts/data/chart_data.gd")
const ChartReader = preload("res://scripts/data/chart_loader.gd")
const ManifestReader = preload("res://scripts/data/asset_manifest_loader.gd")
const Rules = preload("res://scripts/core/judgment_rules.gd")
const AssetProviderLib = preload("res://scripts/core/asset_provider.gd")
const PerspectiveMathLib = preload("res://scripts/core/perspective_math.gd")
const ProgressStore = preload("res://scripts/core/progress_store.gd")
const AudioClockScript = preload("res://scripts/core/audio_clock.gd")
const WorldStageViewScript = preload("res://scripts/level1/world_stage_view.gd")
const TrackStitch = preload("res://scripts/level1/track_stitch_layer.gd")
const BlueLeverControlScript = preload("res://scripts/level1/blue_lever_control.gd")
const TrackSlotsControlScript = preload("res://scripts/level1/track_slots_control.gd")
const RhythmChartControlScript = preload("res://scripts/level1/rhythm_chart_control.gd")
const MapTrackerControlScript = preload("res://scripts/level1/map_tracker_control.gd")
const MetronomeControlScript = preload("res://scripts/level1/metronome_control.gd")
const ChartEditorOverlayScript = preload("res://scripts/level1/chart_editor_overlay.gd")
const TuningPanelControlScript = preload("res://scripts/level1/tuning_panel_control.gd")
const FeelTuningScript = preload("res://scripts/core/feel_tuning_config.gd")
const UiAnimatorScript = preload("res://scripts/level1/ui_animator.gd")

const CHART_PATH: String = "res://data/level1_chart.json"
const MANIFEST_PATH: String = "res://data/asset_manifest.json"
const VIEWPORT_SIZE: Vector2 = Vector2(1323.0, 959.0)
const HUD_PATH: String = "res://assets/sprites/ui/hud/"
const START_PATH: String = "res://assets/sprites/ui/start_button/"
const RESULT_PATH: String = "res://assets/sprites/ui/result/"
const SLOT_ICON_NAMES_PATH: String = "user://track_slot_icon_names.cfg"
const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const DUTY_ROOM_SCENE_PATH: String = "res://scenes/duty_room.tscn"
const FEEDBACK_DURATION_SEC: float = 1.05
const STARTUP_GATE_DURATION_SEC: float = 0.70
const LEVEL_ID: String = "level1"

# T2: 增加 STARTING（开场黄色栏子抬杆打开阶段，完全打开后才进入 RUNNING 开始计时与行驶）
enum GameState { IDLE, STARTING, RUNNING, PAUSED, FINISHED }
enum HazardState { NORMAL, CLIFF_FALL, BLACKOUT, RECOVER }

var game_state: GameState = GameState.IDLE
var hazard_state: HazardState = HazardState.NORMAL
var chart: Chart
var resolved_ids: Dictionary = {}
var resolved_prop_ids: Dictionary = {}
var score: int = 0
var combo: int = 0
var max_combo: int = 0
var hit_count: int = 0
var wrong_count: int = 0
var miss_count: int = 0
var prop_hit_count: int = 0
var prop_avoid_count: int = 0
var current_lane: int = 0 # -1 = 左轨, 0 = 中轨, +1 = 右轨
var mirror_parity: int = 0
var speed_kmh: float = 0.0
var gate_open_elapsed: float = 0.0
var hazard_timer: float = 0.0
var feedback_remaining: float = 0.0
var _prop_feedback_remaining: float = 0.0
var last_feedback_text: String = ""
var start_locked: bool = false
var editor_mode_active: bool = false
var editor_preview_playing: bool = false
var _leaving_level: bool = false
var _finished_progress_saved: bool = false

@export var load_saved_feel_tuning: bool = true
@export var guided_mode: bool = true

var audio_clock: AudioClockScript
var world_view: WorldStageViewScript
var blue_lever: BlueLeverControlScript
var track_slots: TrackSlotsControlScript
var rhythm_chart: RhythmChartControlScript
var map_tracker: MapTrackerControlScript
var metronome: MetronomeControlScript
var chart_editor: ChartEditorOverlayScript
var tuning_panel: TuningPanelControlScript
var feel_tuning: FeelTuningScript
var perspective_config: PerspectiveMathLib.PerspectiveConfig

var start_button: TextureButton
var pause_button: TextureButton
var speed_label: Label
var combo_label: Label
var score_label: Label
var feedback_label: Label
var _prop_feedback_label: Label
var _guide_label: Label
var _mode_toggle_button: Button
var blackout_rect: ColorRect
var pause_overlay: CanvasLayer
var result_overlay: CanvasLayer
var result_details: Label
var _pause_overlay_root: Control
var _result_overlay_root: Control
var _result_panel: Control
var _hud_anim_targets: Dictionary = {}
var _editor_hud_controls: Array[Control] = []
var _editor_hud_visibility: Array[bool] = []
var _rhythm_chart_offsets: Vector2
var _rhythm_chart_minimum_height: float
var _metronome_offsets: Vector2

# T6: 底部 4 槽位自定义弹窗（更换贴图 & 调换顺序）
var _slot_custom_panel: PanelContainer
var _slot_custom_dialog: FileDialog
var _slot_custom_target_idx: int = 0
var _slot_custom_rows: Array[Label] = []
var _slot_custom_previews: Array[TextureRect] = []
var _slot_custom_status: Label
var _slot_icon_names := ConfigFile.new()


func _ready() -> void:
	var loaded: ChartReader.LoadResult = ChartReader.load_from_file(CHART_PATH)
	if loaded.ok and loaded.data != null:
		chart = loaded.data
		print("[LEVEL1] 谱面已加载：%s（%d 个节点 / %d 部件）" % [
			chart.station_name, chart.nodes.size(), chart.track_props.size()
		])
	else:
		print("[LEVEL1] 谱面加载失败：%s" % "；".join(loaded.errors))
	for warning: String in loaded.warnings:
		print("[LEVEL1] 谱面警告：%s" % warning)

	feel_tuning = FeelTuningScript.new()
	if chart != null:
		feel_tuning.judge_window_sec = chart.timing.judge_window_sec
		feel_tuning.note_lead_time_sec = chart.timing.note_lead_time_sec
		feel_tuning.audio_offset_sec = chart.audio_offset_sec
	if load_saved_feel_tuning:
		feel_tuning.load_from_file()

	perspective_config = PerspectiveMathLib.PerspectiveConfig.new()
	perspective_config.load_from_file()
	if chart != null and not chart.perspective.is_empty():
		perspective_config.apply_dict(chart.perspective)

	var report: ManifestReader.ValidationReport = ManifestReader.validate_manifest(MANIFEST_PATH)
	print("[LEVEL1] 资源清单：\n%s" % ManifestReader.format_report(report))

	_assemble_stage()
	_build_hud(_get_control(_get_layer("HudLayer", 10), "HudRoot"))
	blackout_rect = _add_rect(_get_layer("BlackoutLayer", 20), "BlackoutRect", Color.TRANSPARENT)
	pause_overlay = _get_layer("PauseOverlayLayer", 25)
	result_overlay = _get_layer("ResultOverlayLayer", 30)
	_build_pause_overlay()
	_build_result_overlay()
	_build_tool_overlays()
	_build_slot_customize_panel()

	var duration: float = audio_clock.get_duration_sec()
	world_view.apply_perspective_config(perspective_config)
	map_tracker.configure_from_chart(chart, duration)
	chart_editor.bind_chart(chart, duration)
	chart_editor.bind_perspective_config(perspective_config)
	_apply_feel_tuning(feel_tuning)
	_apply_idle_state()


func _assemble_stage() -> void:
	audio_clock = get_node_or_null("AudioClock") as AudioClockScript
	if audio_clock == null:
		audio_clock = AudioClockScript.new()
		audio_clock.name = "AudioClock"
		add_child(audio_clock)
	# 先处理音频时钟，避免发车那一帧的抬杆用时计入谱面。
	audio_clock.process_priority = process_priority - 1

	var fallback_duration_sec: float = 24.0
	var bgm_path: String = ""
	var audio_offset_sec: float = 0.0
	if chart != null:
		bgm_path = chart.bgm_path
		audio_offset_sec = chart.audio_offset_sec
		fallback_duration_sec = chart.get_effective_duration_sec(24.0)
	audio_clock.setup(bgm_path, fallback_duration_sec, audio_offset_sec)
	audio_clock.track_finished.connect(_on_track_finished)

	world_view = get_node_or_null("WorldStageView") as WorldStageViewScript
	if world_view == null:
		world_view = WorldStageViewScript.new()
		world_view.name = "WorldStageView"
		add_child(world_view)


func _get_layer(node_name: String, layer_index: int) -> CanvasLayer:
	var canvas: CanvasLayer = get_node_or_null(NodePath(node_name)) as CanvasLayer
	if canvas == null:
		canvas = CanvasLayer.new()
		canvas.name = node_name
		add_child(canvas)
	canvas.layer = layer_index
	return canvas


func _get_control(parent: Node, node_name: String) -> Control:
	var control: Control = parent.get_node_or_null(NodePath(node_name)) as Control
	if control == null:
		control = Control.new()
		control.name = node_name
		parent.add_child(control)
	control.size = VIEWPORT_SIZE
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return control


func _build_hud(hud: Control) -> void:
	var top_bar: TextureRect = _add_texture(hud, "TopBar", HUD_PATH + "ui_top_bar_bg.png", Rect2(20, 16, 340, 72))
	pause_button = _add_texture_button(
		hud, "PauseButton", HUD_PATH + "ui_pause_btn.png", Rect2(29, 25, 54, 54)
	)
	_style_pause_button()
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.tooltip_text = "暂停"
	pause_button.pressed.connect(toggle_pause)
	var station_label: Label = _add_label(hud, "StationLabel", _station_name(), Rect2(94, 16, 258, 72), 28)
	speed_label = _add_label(hud, "SpeedLabel", "", Rect2(24, 108, 185, 46), 30)
	var editor_button: Button = _add_text_button(
		hud, "EditorToggleButton", "制谱 F2", Rect2(372, 20, 82, 34), toggle_chart_editor, 16
	)
	var tuning_button: Button = _add_text_button(
		hud, "TuningToggleButton", "调参 F3", Rect2(460, 20, 82, 34), toggle_tuning_panel, 16
	)
	var slots_cfg_button: Button = _add_text_button(
		hud, "SlotsConfigButton", "槽位配置", Rect2(372, 58, 170, 28), toggle_slot_customize_panel, 14
	)
	_mode_toggle_button = _add_text_button(
		hud, "ModeToggleButton", "开发模式 F4", Rect2(372, 90, 170, 26), toggle_guided_mode, 13
	)
	editor_button.focus_mode = Control.FOCUS_NONE
	tuning_button.focus_mode = Control.FOCUS_NONE
	slots_cfg_button.focus_mode = Control.FOCUS_NONE
	_mode_toggle_button.focus_mode = Control.FOCUS_NONE

	metronome = MetronomeControlScript.new()
	_place(hud, metronome, "MetronomeControl", Rect2(554, 16, 248, 146))
	metronome.beat_triggered.connect(_on_metronome_beat)

	map_tracker = hud.get_node_or_null("MapTrackerControl") as MapTrackerControlScript
	if map_tracker == null:
		map_tracker = MapTrackerControlScript.new()
		_place(hud, map_tracker, "MapTrackerControl", Rect2(24, 162, 168, 178))
	blue_lever = hud.get_node_or_null("BlueLeverControl") as BlueLeverControlScript
	if blue_lever == null:
		blue_lever = BlueLeverControlScript.new()
		_place(hud, blue_lever, "BlueLeverControl", Rect2(20, 410, 160, 360))
	blue_lever.lever_state_changed.connect(_on_lever_state_changed)
	blue_lever.lever_triggered.connect(_on_lever_triggered)

	track_slots = hud.get_node_or_null("TrackSlotsControl") as TrackSlotsControlScript
	if track_slots == null:
		track_slots = TrackSlotsControlScript.new()
		_place(hud, track_slots, "TrackSlotsControl", Rect2(340, 816, 640, 126))
	rhythm_chart = hud.get_node_or_null("RhythmChartControl") as RhythmChartControlScript
	if rhythm_chart == null:
		rhythm_chart = RhythmChartControlScript.new()
		_place(hud, rhythm_chart, "RhythmChartControl", Rect2(1110, 200, 185, 560))

	combo_label = _add_label(hud, "ComboLabel", "", Rect2(980, 18, 315, 42), 30, HORIZONTAL_ALIGNMENT_RIGHT)
	var scoreboard: Control = Control.new()
	scoreboard.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(hud, scoreboard, "ScoreboardPanel", Rect2(980, 64, 315, 76))
	_add_texture(scoreboard, "ScoreboardBackground", HUD_PATH + "ui_scoreboard_bg.png", Rect2(0, 0, 315, 76))
	score_label = _add_label(
		scoreboard, "ScoreLabel", "", Rect2(12, 0, 284, 76), 30, HORIZONTAL_ALIGNMENT_RIGHT
	)
	feedback_label = _add_label(
		hud, "FeedbackLabel", "", Rect2(900, 148, 395, 42), 24, HORIZONTAL_ALIGNMENT_RIGHT
	)
	_prop_feedback_label = _add_label(
		hud, "TrackPropFeedback", "", Rect2(378, 148, 506, 42), 22, HORIZONTAL_ALIGNMENT_RIGHT
	)
	_prop_feedback_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_guide_label = _add_label(
		hud, "GuideHintLabel", "", Rect2(216, 122, 332, 70), 19, HORIZONTAL_ALIGNMENT_CENTER
	)
	var guide_style := StyleBoxFlat.new()
	guide_style.bg_color = Color(0.05, 0.09, 0.13, 0.78)
	guide_style.border_color = Color(0.72, 0.80, 0.85, 0.55)
	guide_style.set_border_width_all(1)
	guide_style.set_corner_radius_all(8)
	guide_style.content_margin_left = 12.0
	guide_style.content_margin_right = 12.0
	guide_style.content_margin_top = 6.0
	guide_style.content_margin_bottom = 6.0
	_guide_label.add_theme_stylebox_override("normal", guide_style)
	_guide_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_guide_label.add_theme_color_override("font_color", Color("#e8f8ff"))
	_guide_label.add_theme_constant_override("outline_size", 1)
	start_button = _add_texture_button(
		hud, "StartButton", START_PATH + "ui_start_btn_normal.png", Rect2(1126, 782, 164, 164)
	)
	start_button.focus_mode = Control.FOCUS_NONE
	start_button.texture_pressed = AssetProviderLib.load_texture(START_PATH + "ui_start_btn_pressed.png")
	start_button.texture_disabled = start_button.texture_pressed
	start_button.tooltip_text = "启动"
	start_button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	start_button.pressed.connect(start_level)
	_hud_anim_targets = {
		"top_bar": [top_bar, pause_button, station_label, editor_button, tuning_button, slots_cfg_button, _mode_toggle_button],
		"left_panel": [speed_label, map_tracker, blue_lever],
		"bottom_slots": [track_slots],
		"right_panel": [combo_label, scoreboard, rhythm_chart, start_button],
	}
	_editor_hud_controls = [
		top_bar, pause_button, station_label, editor_button, tuning_button, slots_cfg_button, _mode_toggle_button,
		_guide_label, combo_label, scoreboard, track_slots, start_button, blue_lever,
	]


func _style_pause_button() -> void:
	if pause_button.texture_normal == null:
		return
	var image: Image = pause_button.texture_normal.get_image()
	if image == null or image.is_empty():
		return
	image = image.duplicate() as Image
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var backing := Color("#294957")
	var glyph := Color("#e2f9ff")
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			var pixel: Color = image.get_pixel(x, y)
			# Use the source contrast to separate the two bars from the circular backing.
			var tint: Color = backing.lerp(glyph, smoothstep(0.24, 0.40, pixel.get_luminance()))
			# The source artwork's body peaks at an alpha of 80/255.
			tint.a = clampf(pixel.a * (255.0 / 80.0), 0.0, 1.0)
			image.set_pixel(x, y, tint)
	pause_button.texture_normal = ImageTexture.create_from_image(image)
	pause_button.texture_disabled = pause_button.texture_normal


func _build_tool_overlays() -> void:
	tuning_panel = TuningPanelControlScript.new()
	tuning_panel.name = "TuningPanelControl"
	tuning_panel.f3_shortcut_enabled = false
	_get_layer("TuningOverlayLayer", 28).add_child(tuning_panel)
	tuning_panel.bind_config(feel_tuning)
	tuning_panel.tuning_changed.connect(_on_feel_tuning_changed)
	tuning_panel.panel_closed.connect(_on_tuning_panel_closed)

	chart_editor = ChartEditorOverlayScript.new()
	chart_editor.name = "ChartEditorOverlay"
	_get_layer("EditorOverlayLayer", 35).add_child(chart_editor)
	chart_editor.set_editor_active(false)
	chart_editor.editor_closed.connect(_on_chart_editor_closed)
	chart_editor.scrub_time_changed.connect(_on_editor_scrub_time_changed)
	chart_editor.play_state_changed.connect(_on_editor_play_state_changed)
	chart_editor.chart_changed.connect(_on_editor_chart_changed)
	chart_editor.save_requested.connect(_on_editor_save_requested)
	chart_editor.audition_requested.connect(_on_editor_audition_requested)
	chart_editor.slot_load_requested.connect(_on_editor_slot_load_requested)
	chart_editor.slot_save_requested.connect(_on_editor_slot_save_requested)
	chart_editor.bgm_imported.connect(_on_editor_bgm_imported)
	chart_editor.perspective_changed.connect(_on_editor_perspective_changed)


func _build_slot_customize_panel() -> void:
	var layer: CanvasLayer = _get_layer("SlotConfigOverlayLayer", 29)
	_slot_icon_names.load(SLOT_ICON_NAMES_PATH)
	_slot_custom_panel = PanelContainer.new()
	_slot_custom_panel.name = "SlotCustomizePanel"
	_slot_custom_panel.position = Vector2(231.5, 460.0)
	_slot_custom_panel.size = Vector2(860.0, 348.0)
	_slot_custom_panel.visible = false
	_slot_custom_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.055, 0.115, 0.175, 0.96)
	st.border_color = Color("#5be5ff")
	st.set_border_width_all(2)
	st.set_corner_radius_all(8)
	_slot_custom_panel.add_theme_stylebox_override("panel", st)
	layer.add_child(_slot_custom_panel)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	_slot_custom_panel.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	pad.add_child(vbox)

	var title := Label.new()
	title.text = "底部 4 选轨槽自定义（修改贴图 & 调换顺序）"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color("#5be5ff"))
	vbox.add_child(title)

	var hint := Label.new()
	hint.text = "槽号按屏幕位置从左到右排列，图标调序后指针仍按 1→2→3→4 循环。"
	vbox.add_child(hint)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	vbox.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)

	_slot_custom_rows.clear()
	_slot_custom_previews.clear()
	for i: int in range(TrackSlotsControlScript.SLOT_COUNT):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		rows.add_child(row)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.custom_minimum_size.y = 36.0
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 13)
		# Keep the preview inside the label so the row's button order stays stable.
		var label_padding := StyleBoxEmpty.new()
		label_padding.content_margin_left = 44.0
		lbl.add_theme_stylebox_override("normal", label_padding)
		row.add_child(lbl)
		_slot_custom_rows.append(lbl)

		var preview := TextureRect.new()
		preview.name = "SlotIconPreview"
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_child(preview)
		preview.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
		preview.offset_top = -18.0
		preview.offset_right = 36.0
		preview.offset_bottom = 18.0
		_slot_custom_previews.append(preview)

		var left_btn := Button.new()
		left_btn.text = "← 左移"
		left_btn.focus_mode = Control.FOCUS_NONE
		left_btn.disabled = (i == 0)
		left_btn.pressed.connect(func() -> void:
			track_slots.swap_slots(i, i - 1)
			_save_slot_customization()
		)
		row.add_child(left_btn)

		var right_btn := Button.new()
		right_btn.text = "右移 →"
		right_btn.focus_mode = Control.FOCUS_NONE
		right_btn.disabled = (i == TrackSlotsControlScript.SLOT_COUNT - 1)
		right_btn.pressed.connect(func() -> void:
			track_slots.swap_slots(i, i + 1)
			_save_slot_customization()
		)
		row.add_child(right_btn)

		var cycle_btn := Button.new()
		cycle_btn.text = "切换内置贴图"
		cycle_btn.focus_mode = Control.FOCUS_NONE
		cycle_btn.pressed.connect(func() -> void:
			track_slots.cycle_slot_builtin_texture(i)
			_save_slot_customization()
		)
		row.add_child(cycle_btn)

		var browse_btn := Button.new()
		browse_btn.text = "选择图片…"
		browse_btn.focus_mode = Control.FOCUS_NONE
		browse_btn.pressed.connect(func() -> void:
			_slot_custom_target_idx = i
			_slot_custom_dialog.popup_centered(Vector2i(720, 480))
		)
		row.add_child(browse_btn)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	vbox.add_child(footer)
	var reset_btn := Button.new()
	reset_btn.name = "ResetSlotConfiguration"
	reset_btn.text = "恢复默认顺序与贴图"
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.pressed.connect(func() -> void:
		track_slots.reset_slot_config()
		_save_slot_customization()
	)
	footer.add_child(reset_btn)

	var close_btn := Button.new()
	close_btn.text = "完成并关闭"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(func() -> void: _slot_custom_panel.visible = false)
	footer.add_child(close_btn)

	_slot_custom_status = Label.new()
	vbox.add_child(_slot_custom_status)

	_slot_custom_dialog = FileDialog.new()
	_slot_custom_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_slot_custom_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_slot_custom_dialog.filters = PackedStringArray(["*.png, *.webp, *.jpg, *.jpeg ; 贴图图片"])
	_slot_custom_dialog.file_selected.connect(func(path: String) -> void:
		var err: Error = track_slots.import_slot_texture(_slot_custom_target_idx, path)
		if err == OK:
			var slot_id: int = track_slots.get_slot_order()[_slot_custom_target_idx]
			var stored_file: String = track_slots.get_slot_texture_path(_slot_custom_target_idx).get_file()
			_slot_icon_names.set_value(str(slot_id), stored_file, path.get_file())
			var name_error: Error = _slot_icon_names.save(SLOT_ICON_NAMES_PATH)
			_save_slot_customization()
			if name_error != OK:
				_slot_custom_status.text += " · 文件名保存失败（%s）" % error_string(name_error)
		else:
			_slot_custom_status.text = "无法导入图片（%s）" % error_string(err)
	)
	layer.add_child(_slot_custom_dialog)
	_refresh_slot_customize_panel()


func toggle_slot_customize_panel() -> void:
	if _slot_custom_panel == null:
		return
	_slot_custom_panel.visible = not _slot_custom_panel.visible
	if _slot_custom_panel.visible:
		_refresh_slot_customize_panel()


func _refresh_slot_customize_panel() -> void:
	if track_slots == null or _slot_custom_rows.size() != TrackSlotsControlScript.SLOT_COUNT:
		return
	var order: Array[int] = track_slots.get_slot_order()
	for i: int in range(TrackSlotsControlScript.SLOT_COUNT):
		var path: String = track_slots.get_slot_texture_path(i)
		var tex_name: String = path.get_file()
		var builtin: int = TrackSlotsControlScript.DEFAULT_ICON_PATHS.find(path)
		if builtin >= 0:
			tex_name = "内置#%d" % (builtin + 1)
		elif path.begins_with(TrackSlotsControlScript.CUSTOM_ICON_DIR + "/"):
			tex_name = str(_slot_icon_names.get_value(str(order[i]), tex_name, tex_name))
		_slot_custom_rows[i].text = "位置 %d · 原槽#%d (%s)" % [i + 1, order[i], tex_name]
		_slot_custom_previews[i].texture = track_slots.get_slot_texture(i)


func _save_slot_customization() -> void:
	var err: Error = track_slots.save_slot_config()
	_slot_custom_status.text = "配置已保存" if err == OK else "保存失败（%s）" % error_string(err)
	_refresh_slot_customize_panel()


func _build_pause_overlay() -> void:
	var overlay: Control = _get_control(pause_overlay, "PauseOverlay")
	_pause_overlay_root = overlay
	var shade: ColorRect = _add_rect(overlay, "PauseShade", Color(0.0, 0.0, 0.0, 0.68))
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	var card := Panel.new()
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.055, 0.115, 0.175, 0.96)
	card_style.border_color = Color("#477d9c")
	card_style.set_border_width_all(2)
	card_style.set_corner_radius_all(12)
	card.add_theme_stylebox_override("panel", card_style)
	_place(overlay, card, "PauseCard", Rect2(461.5, 287, 400, 385))
	_add_label(card, "PauseTitle", "暂停", Rect2(24, 24, 352, 64), 38, HORIZONTAL_ALIGNMENT_CENTER)
	var resume := _add_text_button(card, "ResumeButton", "继续游戏", Rect2(64, 111, 272, 60), toggle_pause)
	var restart := _add_text_button(card, "RestartButton", "重新开始", Rect2(64, 191, 272, 60), restart_level)
	var return_button := _add_text_button(
		card, "ReturnMenuButton", "返回主菜单", Rect2(64, 271, 272, 60), return_to_main_menu
	)
	var button_style := StyleBoxFlat.new()
	button_style.bg_color = Color("#21577a")
	button_style.border_color = Color("#5398bb")
	button_style.set_border_width_all(1)
	button_style.set_corner_radius_all(8)
	var hover_style := button_style.duplicate() as StyleBoxFlat
	hover_style.bg_color = Color("#2d6d93")
	var pressed_style := button_style.duplicate() as StyleBoxFlat
	pressed_style.bg_color = Color("#174362")
	var focus_style := button_style.duplicate() as StyleBoxFlat
	focus_style.draw_center = false
	focus_style.border_color = Color("#84e6ff")
	focus_style.set_border_width_all(2)
	for button: Button in [resume, restart, return_button]:
		button.add_theme_stylebox_override("normal", button_style)
		button.add_theme_stylebox_override("hover", hover_style)
		button.add_theme_stylebox_override("pressed", pressed_style)
		button.add_theme_stylebox_override("focus", focus_style)
		button.add_theme_color_override("font_color", Color("#f4faff"))


func _build_result_overlay() -> void:
	var overlay: Control = _get_control(result_overlay, "ResultOverlay")
	_result_overlay_root = overlay
	var shade: ColorRect = _add_rect(overlay, "ResultShade", Color(0.0, 0.0, 0.0, 0.30))
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_panel = _add_texture(overlay, "ResultPanel", RESULT_PATH + "ui_result_panel_bg.png", Rect2(362, 220, 599, 519))
	_add_label(overlay, "ResultStation", _station_name(), Rect2(412, 265, 499, 72), 40, HORIZONTAL_ALIGNMENT_CENTER)
	result_details = _add_label(
		overlay, "ResultDetails", "", Rect2(412, 343, 499, 240), 25, HORIZONTAL_ALIGNMENT_CENTER
	)
	_add_result_button(overlay, "ResultRestartButton", "重新开始", 401, restart_level)
	_add_result_button(overlay, "ResultDutyRoomButton", "回到值班室", 581, return_to_duty_room)
	_add_result_button(overlay, "ResultMenuButton", "返回主菜单", 761, return_to_main_menu)


func _add_result_button(overlay: Control, node_name: String, title: String, x: float, callback: Callable) -> void:
	var bounds := Rect2(x, 606, 161, 60)
	var button := _add_texture_button(overlay, node_name, RESULT_PATH + "ui_result_restart_btn.png", bounds)
	button.tooltip_text = title
	button.accessibility_name = title
	var label := _add_label(
		button, "Label", title, Rect2(Vector2.ZERO, bounds.size), 24, HORIZONTAL_ALIGNMENT_CENTER
	)
	label.add_theme_color_override("font_color", Color("#f4faff"))
	label.add_theme_constant_override("outline_size", 3)
	button.pressed.connect(callback)


func _station_name() -> String:
	return chart.station_name if chart != null else "花园路B1↑"


func _place(parent: Node, control: Control, node_name: String, bounds: Rect2) -> void:
	control.name = node_name
	control.position = bounds.position
	control.size = bounds.size
	parent.add_child(control)


func _add_rect(parent: Node, node_name: String, color: Color) -> ColorRect:
	var rect: ColorRect = parent.get_node_or_null(NodePath(node_name)) as ColorRect
	if rect == null:
		rect = ColorRect.new()
		_place(parent, rect, node_name, Rect2(Vector2.ZERO, VIEWPORT_SIZE))
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _add_texture(parent: Node, node_name: String, path: String, bounds: Rect2) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.texture = AssetProviderLib.load_texture(path)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(parent, rect, node_name, bounds)
	return rect


func _add_texture_button(parent: Node, node_name: String, path: String, bounds: Rect2) -> TextureButton:
	var button: TextureButton = TextureButton.new()
	button.texture_normal = AssetProviderLib.load_texture(path)
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_place(parent, button, node_name, bounds)
	return button


func _add_text_button(
	parent: Node, node_name: String, title: String, bounds: Rect2, action: Callable, font_size: int = 26
) -> Button:
	var button: Button = Button.new()
	button.text = title
	button.add_theme_font_size_override("font_size", font_size)
	_place(parent, button, node_name, bounds)
	button.pressed.connect(action)
	return button


func _add_label(
	parent: Node, node_name: String, title: String, bounds: Rect2,
	font_size: int, alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> Label:
	var label: Label = Label.new()
	label.text = title
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
	label.add_theme_constant_override("outline_size", 5)
	_place(parent, label, node_name, bounds)
	return label


func _apply_idle_state() -> void:
	game_state = GameState.IDLE
	_finished_progress_saved = false
	start_locked = false
	gate_open_elapsed = 0.0
	start_button.disabled = chart == null
	pause_button.disabled = true
	pause_overlay.hide()
	result_overlay.hide()
	UiAnimatorScript.reset_overlay(_pause_overlay_root)
	UiAnimatorScript.reset_overlay(_result_overlay_root, _result_panel)
	result_details.text = ""
	resolved_ids.clear()
	resolved_prop_ids.clear()
	score = 0
	combo = 0
	max_combo = 0
	hit_count = 0
	wrong_count = 0
	miss_count = 0
	prop_hit_count = 0
	prop_avoid_count = 0
	current_lane = 0
	mirror_parity = 0
	feedback_remaining = 0.0
	last_feedback_text = ""
	feedback_label.text = ""
	feedback_label.hide()
	_prop_feedback_remaining = 0.0
	_prop_feedback_label.text = ""
	_prop_feedback_label.hide()
	blue_lever.set_input_enabled(false)
	blue_lever.reset_state()
	track_slots.reset_state()
	rhythm_chart.reset_state()
	map_tracker.reset_state()
	metronome.reset_state()
	world_view.reset_visuals()
	world_view.configure_stitch_track(_initial_stitch_end_sec())
	world_view.set_lever_visual(blue_lever.get_lever_state())
	world_view.sync_props(0.0, chart, resolved_ids, resolved_prop_ids)
	hazard_timer = 0.0
	_set_hazard_state(HazardState.NORMAL)
	_update_score_labels()
	_set_speed(0.0)
	_update_guide_hint(0.0)
	# T1: 常规 UI 稳态归位
	UiAnimatorScript.restore_base_positions(_hud_anim_targets)


func toggle_guided_mode() -> void:
	set_guided_mode(not guided_mode)


func set_guided_mode(enabled: bool) -> void:
	guided_mode = enabled
	if _mode_toggle_button != null:
		_mode_toggle_button.text = "开发模式 F4" if guided_mode else "首班引导 F4"
	var t: float = audio_clock.get_song_time_sec() if audio_clock != null else 0.0
	_update_guide_hint(t)


func is_guided_mode() -> bool:
	return guided_mode


func get_guide_text() -> String:
	return _guide_label.text if _guide_label != null and _guide_label.visible else ""


func _guide_text_for_time(t: float) -> String:
	if game_state == GameState.IDLE:
		return "这是今天的第一辆车。现在它要发车了，我应该踩下红色按钮。"
	if game_state != GameState.RUNNING:
		return ""
	var dur: float = audio_clock.get_duration_sec() if audio_clock != null else 24.0
	if dur > 0.0 and dur - t <= 4.5:
		return "不用等列车停下。不再有声音出现的时候就可以回去了。"
	if t < 4.0:
		return "前面有岔口。上下扳动左边的蓝色摇杆，就能让车转向。"
	if t < 9.0:
		return "路上有障碍物。看准距离和时机把摇杆摇下去，避开或撞过去。"
	if t < 13.0:
		return "前面轨道断了。看准底下的选轨时机把摇杆摇下去，就能补上轨道。"
	return ""


func _update_guide_hint(t: float) -> void:
	if _guide_label == null:
		return
	if _mode_toggle_button != null:
		_mode_toggle_button.text = "开发模式 F4" if guided_mode else "首班引导 F4"
	if not guided_mode or editor_mode_active:
		_guide_label.text = ""
		_guide_label.hide()
		return
	var text: String = _guide_text_for_time(t)
	_guide_label.text = text
	_guide_label.visible = not text.is_empty()


# T2: 点击启动按钮先播放开场黄色栏子打开动画；栏子完全打开后才开始 BGM 播放、计时与列车行驶
func start_level() -> void:
	if editor_mode_active or game_state != GameState.IDLE or start_locked or chart == null:
		return
	var progress_error: Error = ProgressStore.mark_level_started(LEVEL_ID)
	if progress_error != OK:
		push_warning("保存关卡启动进度失败：%s" % error_string(progress_error))
	start_locked = true
	start_button.disabled = true
	pause_button.disabled = true
	gate_open_elapsed = 0.0
	game_state = GameState.STARTING
	blue_lever.set_input_enabled(false)
	audio_clock.play_sfx("start")


func _tick_starting(delta: float) -> void:
	gate_open_elapsed += maxf(delta, 0.0)
	var progress: float = clampf(gate_open_elapsed / STARTUP_GATE_DURATION_SEC, 0.0, 1.0)
	world_view.set_startup_gate_progress(progress, true)
	if progress >= 1.0:
		_begin_running_after_gate()


func _begin_running_after_gate() -> void:
	if game_state != GameState.STARTING:
		return
	world_view.set_startup_gate_progress(1.0, false)
	game_state = GameState.RUNNING
	pause_button.disabled = false
	blue_lever.set_input_enabled(true)
	audio_clock.start()
	if game_state == GameState.RUNNING:
		_tick_gameplay(0.0)


func toggle_pause() -> void:
	# 发车动画期间不切换暂停，闸门开完后才启用暂停按钮。
	if editor_mode_active or game_state == GameState.STARTING:
		return
	match game_state:
		GameState.RUNNING:
			game_state = GameState.PAUSED
			audio_clock.set_paused(true)
			blue_lever.set_input_enabled(false)
			track_slots.update_cycle(audio_clock.get_song_time_sec(), chart.timing.slot_step_sec, false)
			world_view.set_running_visual(false, 0.0)
			pause_overlay.show()
			UiAnimatorScript.play_overlay_show(self, _pause_overlay_root, null, 0.28, feel_tuning.ui_animations_enabled)
		GameState.PAUSED:
			game_state = GameState.RUNNING
			audio_clock.set_paused(false)
			blue_lever.set_input_enabled(true)
			track_slots.update_cycle(audio_clock.get_song_time_sec(), chart.timing.slot_step_sec, true)
			pause_overlay.hide()
			UiAnimatorScript.reset_overlay(_pause_overlay_root)
			world_view.set_running_visual(true, 0.0)


func restart_level() -> void:
	var was_editing: bool = editor_mode_active
	if was_editing:
		editor_mode_active = false
		editor_preview_playing = false
		chart_editor.set_editor_active(false)
		chart_editor.set_playing_state(false)
		map_tracker.configure_from_chart(chart, audio_clock.get_duration_sec())
	game_state = GameState.IDLE
	audio_clock.stop_and_reset()
	_apply_idle_state()
	if was_editing:
		_restore_hud_after_editor()


func return_to_main_menu() -> void:
	if _leaving_level:
		return
	_leaving_level = true
	if editor_mode_active:
		editor_mode_active = false
		editor_preview_playing = false
		chart_editor.set_editor_active(false)
		chart_editor.set_playing_state(false)
	get_tree().paused = false
	audio_clock.stop_and_reset()
	_apply_idle_state()
	if not _editor_hud_visibility.is_empty():
		_restore_hud_after_editor()
	_change_exit_scene.call_deferred(MAIN_MENU_SCENE_PATH)


func return_to_duty_room() -> void:
	if _leaving_level or game_state != GameState.FINISHED:
		return
	if _save_finished_progress() != OK:
		return
	_leaving_level = true
	get_tree().paused = false
	audio_clock.stop_and_reset()
	var fade := _add_rect(_get_layer("SceneFadeLayer", 100), "SceneFade", Color.BLACK)
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	fade.modulate.a = 1.0
	fade.show()
	if feel_tuning.ui_animations_enabled and DisplayServer.get_name() != "headless":
		fade.modulate.a = 0.0
		var tween := create_tween()
		tween.tween_property(fade, "modulate:a", 1.0, 0.25)
		await tween.finished
	_change_exit_scene.call_deferred(DUTY_ROOM_SCENE_PATH, fade)


func _change_exit_scene(path: String, fade: ColorRect = null) -> void:
	var error: Error = get_tree().change_scene_to_file(path)
	if error != OK:
		_leaving_level = false
		if fade != null:
			fade.hide()
		push_warning("无法进入 %s：%s" % [path, error_string(error)])


func submit_lever_input(direction: String) -> void:
	if game_state == GameState.RUNNING and (world_view == null or not world_view.is_turning()):
		blue_lever.trigger_direction(direction)


func _input(event: InputEvent) -> void:
	if _leaving_level:
		get_viewport().set_input_as_handled()
		return
	# 游玩运行态优先拦截转向方向键（支持 ↑/↓/W/S 以及 ←/→/A/D），避免被任何 GUI 按钮/焦点导航吞掉。
	if editor_mode_active or game_state != GameState.RUNNING or event.is_echo():
		return
	if is_tuning_panel_open() or (_slot_custom_panel != null and _slot_custom_panel.visible):
		return
	var is_left: bool = event.is_action_pressed(&"steer_left") or (
		event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT, KEY_A]
	)
	var is_right: bool = event.is_action_pressed(&"steer_right") or (
		event is InputEventKey and event.pressed and event.keycode in [KEY_RIGHT, KEY_D]
	)
	if is_left:
		get_viewport().set_input_as_handled()
		submit_lever_input("left")
	elif is_right:
		get_viewport().set_input_as_handled()
		submit_lever_input("right")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F2:
				get_viewport().set_input_as_handled()
				toggle_chart_editor()
				return
			KEY_F3:
				get_viewport().set_input_as_handled()
				toggle_tuning_panel()
				return
			KEY_F4:
				get_viewport().set_input_as_handled()
				toggle_guided_mode()
				return
	if not editor_mode_active and event.is_action_pressed(&"pause_game") \
			and game_state in [GameState.STARTING, GameState.RUNNING, GameState.PAUSED]:
		get_viewport().set_input_as_handled()
		toggle_pause()
	elif not editor_mode_active and game_state == GameState.RUNNING and not event.is_echo():
		if event.is_action_pressed(&"steer_left"):
			get_viewport().set_input_as_handled()
			submit_lever_input("left")
		elif event.is_action_pressed(&"steer_right"):
			get_viewport().set_input_as_handled()
			submit_lever_input("right")


func _process(delta: float) -> void:
	if editor_mode_active:
		if editor_preview_playing:
			var time_sec: float = audio_clock.get_song_time_sec()
			scrub_to_time(time_sec, true, true)
			if not audio_clock.is_playing() or time_sec >= audio_clock.get_duration_sec():
				_stop_editor_preview()
		return
	match game_state:
		GameState.STARTING:
			_tick_starting(delta)
		GameState.RUNNING:
			_tick_gameplay(delta)
		GameState.FINISHED:
			_tick_finished(delta)
		GameState.IDLE:
			world_view.set_running_visual(false, delta)


func step_simulation(delta: float) -> void:
	if editor_mode_active or not is_finite(delta) or delta < 0.0:
		return
	if game_state == GameState.STARTING:
		_tick_starting(delta)
		return
	if game_state == GameState.RUNNING:
		audio_clock.advance_for_test(delta)
		blue_lever.step_for_test(delta)
		if game_state == GameState.RUNNING:
			_tick_gameplay(delta)
			return
	if game_state == GameState.FINISHED:
		_tick_finished(delta)
	elif game_state == GameState.IDLE:
		world_view.set_running_visual(false, delta)
		blue_lever.step_for_test(delta)


func _tick_gameplay(delta: float) -> void:
	var song_time: float = audio_clock.get_song_time_sec()
	world_view.set_running_visual(true, delta)
	blue_lever.set_input_enabled(not world_view.is_turning())
	_advance_hazard(delta)
	_advance_feedback(delta)
	_resolve_overdue_nodes(song_time)
	_resolve_track_props(song_time)
	# T1: 匀速巡航稳态速度显示
	_set_speed(11.0)
	_sync_views(song_time, delta)


func _tick_finished(delta: float) -> void:
	world_view.set_running_visual(true, delta)
	_advance_feedback(delta)
	world_view.sync_procedural_and_fx(audio_clock.get_duration_sec(), true, chart, resolved_ids, delta)


func _sync_views(song_time: float, delta: float = 0.0) -> void:
	world_view.sync_props(song_time, chart, resolved_ids, resolved_prop_ids)
	world_view.sync_procedural_and_fx(
		song_time, game_state == GameState.RUNNING or game_state == GameState.FINISHED,
		chart, resolved_ids, delta
	)
	track_slots.update_cycle(song_time, chart.timing.slot_step_sec, game_state == GameState.RUNNING)
	track_slots.set_target_hint_slot(_find_selector_hint_slot(song_time))
	rhythm_chart.sync_notes(song_time, chart, resolved_ids)
	map_tracker.sync_gameplay(song_time, current_lane, _hazard_state_name(), resolved_ids)
	_sync_metronome(song_time, game_state == GameState.RUNNING)
	_update_guide_hint(song_time)


func _find_selector_hint_slot(song_time: float) -> int:
	if chart == null or game_state != GameState.RUNNING:
		return 0
	var window: float = chart.timing.judge_window_sec
	for index in range(chart.nodes.size()):
		var node := chart.nodes[index]
		if node == null or resolved_ids.has(node.id):
			continue
		var dt: float = node.time_sec - song_time
		var bounds := Rules.get_window_bounds(chart.nodes, index, window)
		if song_time <= bounds[1] and dt <= chart.get_node_selector_lead_time(node):
			return node.target_slot
	return 0


func _hazard_state_name() -> String:
	return HazardState.keys()[hazard_state].to_lower()


func _on_metronome_beat(_beat_index: int, is_accent: bool) -> void:
	if feel_tuning != null and feel_tuning.metronome_sfx_enabled:
		audio_clock.play_metronome_tick(is_accent, feel_tuning.metronome_sfx_volume_db)


func _sync_metronome(song_time: float, emit_beats: bool) -> void:
	metronome.sync_timeline(song_time, chart, feel_tuning, emit_beats)
	if not emit_beats or not metronome.is_metronome_visible() or not feel_tuning.metronome_sfx_enabled:
		audio_clock.stop_metronome_tick()


func toggle_chart_editor() -> void:
	set_chart_editor_open(not editor_mode_active)


func set_chart_editor_open(opened: bool) -> void:
	if opened == editor_mode_active:
		return
	if not opened:
		restart_level()
		return
	if chart == null:
		return
	if game_state == GameState.STARTING:
		restart_level()

	set_tuning_panel_open(false)
	if _slot_custom_panel != null:
		_slot_custom_panel.visible = false
	var current_t: float = audio_clock.get_song_time_sec()
	audio_clock.set_paused(true)
	blue_lever.set_input_enabled(false)
	pause_overlay.hide()
	result_overlay.hide()
	editor_mode_active = true
	editor_preview_playing = false
	_advance_feedback(maxf(feedback_remaining, _prop_feedback_remaining))
	chart_editor.bind_chart(chart, audio_clock.get_duration_sec())
	chart_editor.bind_perspective_config(perspective_config)
	chart_editor.set_editor_active(true)
	_fit_hud_for_editor()
	chart_editor.set_playing_state(false)
	scrub_to_time(current_t)


func _fit_hud_for_editor() -> void:
	_editor_hud_visibility.clear()
	for control: Control in _editor_hud_controls:
		_editor_hud_visibility.append(control.visible)
		control.hide()

	var toolbar: Control = chart_editor.get_node("TopToolbar")
	var dock: Control = chart_editor.get_node("BottomDock")
	var preview_top: float = toolbar.get_global_rect().end.y + 8.0
	var preview_bottom: float = dock.get_global_rect().position.y - 8.0
	_rhythm_chart_offsets = Vector2(rhythm_chart.offset_top, rhythm_chart.offset_bottom)
	_rhythm_chart_minimum_height = rhythm_chart.custom_minimum_size.y
	var chart_rect: Rect2 = rhythm_chart.get_global_rect()
	var preview_height: float = minf(chart_rect.size.y, preview_bottom - preview_top)
	var chart_top: float = clampf(chart_rect.position.y, preview_top, preview_bottom - preview_height)
	rhythm_chart.custom_minimum_size.y = minf(_rhythm_chart_minimum_height, preview_height)
	rhythm_chart.offset_top += chart_top - chart_rect.position.y
	rhythm_chart.offset_bottom += chart_top + preview_height - chart_rect.end.y

	_metronome_offsets = Vector2(metronome.offset_top, metronome.offset_bottom)
	var metronome_shift: float = maxf(0.0, preview_top - metronome.get_global_rect().position.y)
	metronome.offset_top += metronome_shift
	metronome.offset_bottom += metronome_shift


func _restore_hud_after_editor() -> void:
	for i: int in range(_editor_hud_controls.size()):
		_editor_hud_controls[i].visible = _editor_hud_visibility[i]
	_editor_hud_visibility.clear()
	rhythm_chart.custom_minimum_size.y = _rhythm_chart_minimum_height
	rhythm_chart.offset_top = _rhythm_chart_offsets.x
	rhythm_chart.offset_bottom = _rhythm_chart_offsets.y
	metronome.offset_top = _metronome_offsets.x
	metronome.offset_bottom = _metronome_offsets.y


func is_chart_editor_open() -> bool:
	return editor_mode_active


func scrub_to_time(time_sec: float, is_preview_playing: bool = false, emit_metronome_beats: bool = false) -> void:
	if not editor_mode_active or chart == null:
		return
	var duration: float = audio_clock.get_duration_sec()
	var clamped: float = clampf(time_sec if is_finite(time_sec) else 0.0, 0.0, duration)
	if not is_preview_playing:
		audio_clock.set_scrub_time(clamped)
		if editor_preview_playing:
			editor_preview_playing = false
			chart_editor.set_playing_state(false)
	chart_editor.set_current_time(clamped, false)

	world_view.set_lever_visual("center")
	world_view.set_hazard_state("normal")
	world_view.set_scroll_phase_deterministic(clamped, chart)
	var show_closed_gate: bool = clamped == 0.0 and not is_preview_playing
	world_view.set_startup_gate_progress(0.0 if show_closed_gate else 1.0, show_closed_gate)
	_set_blackout_alpha(0.0)
	_set_speed(11.0 if is_preview_playing else 0.0)
	var empty_resolved: Dictionary = {}
	world_view.sync_procedural_and_fx(clamped, is_preview_playing, chart, empty_resolved)
	track_slots.update_cycle(clamped, chart.timing.slot_step_sec, true)
	rhythm_chart.sync_notes(clamped, chart, empty_resolved)
	map_tracker.sync_timeline(clamped, duration)
	_sync_metronome(clamped, emit_metronome_beats)


func _on_chart_editor_closed() -> void:
	set_chart_editor_open(false)


func _on_editor_scrub_time_changed(time_sec: float) -> void:
	if not editor_mode_active:
		return
	if editor_preview_playing and time_sec < audio_clock.get_duration_sec():
		audio_clock.seek_to(time_sec, true)
		scrub_to_time(time_sec, true, false)
	else:
		editor_preview_playing = false
		chart_editor.set_playing_state(false)
		scrub_to_time(time_sec)


func _on_editor_play_state_changed(is_playing: bool) -> void:
	if not editor_mode_active:
		return
	if not is_playing:
		_stop_editor_preview()
		return
	var start_t: float = chart_editor.get_current_time()
	if start_t >= audio_clock.get_duration_sec():
		start_t = 0.0
	editor_preview_playing = true
	scrub_to_time(start_t, true, false)
	audio_clock.seek_to(start_t, true)


func _stop_editor_preview() -> void:
	editor_preview_playing = false
	chart_editor.set_playing_state(false)
	audio_clock.set_paused(true)
	scrub_to_time(audio_clock.get_song_time_sec())


func _on_editor_chart_changed(updated_chart: Chart) -> void:
	if updated_chart == null:
		return
	chart = updated_chart
	map_tracker.configure_from_chart(chart, audio_clock.get_duration_sec())
	if editor_mode_active:
		scrub_to_time(chart_editor.get_current_time(), editor_preview_playing, false)


func _on_editor_bgm_imported(stream: AudioStream) -> void:
	if chart == null:
		return
	audio_clock.setup_stream(stream, chart.audio_offset_sec)
	editor_preview_playing = false
	chart_editor.set_playing_state(false)
	metronome.reset_state()


func _on_editor_perspective_changed(cfg: PerspectiveMathLib.PerspectiveConfig) -> void:
	perspective_config = cfg
	world_view.apply_perspective_config(perspective_config)
	if editor_mode_active:
		scrub_to_time(chart_editor.get_current_time(), editor_preview_playing, false)


func _on_editor_save_requested(updated_chart: Chart) -> void:
	var error: Error = ChartReader.save_to_file(updated_chart, CHART_PATH)
	if error == OK:
		chart_editor.mark_saved()
		chart_editor.set_status_message("已保存谱面：%s" % CHART_PATH)
	else:
		chart_editor.set_status_message("保存谱面失败（错误码 %d）" % error)


func _on_editor_audition_requested(time_sec: float) -> void:
	start_audition_at(time_sec)


func start_audition_at(time_sec: float) -> void:
	if chart == null:
		return
	var was_editing: bool = editor_mode_active
	if was_editing:
		editor_mode_active = false
		editor_preview_playing = false
		chart_editor.set_editor_active(false)
		chart_editor.set_playing_state(false)
		_restore_hud_after_editor()
	var duration: float = audio_clock.get_duration_sec()
	var target_t: float = clampf(time_sec if is_finite(time_sec) else 0.0, 0.0, maxf(0.0, duration - 0.05))
	audio_clock.stop_and_reset()
	_apply_idle_state()
	map_tracker.configure_from_chart(chart, duration)
	current_lane = WorldStageViewScript._expected_lane_at(chart, target_t)
	mirror_parity = WorldStageViewScript.compute_mirror_parity_at(chart, target_t)
	for node: Chart.ChartNodeData in chart.nodes:
		if node != null and node.time_sec < target_t:
			resolved_ids[node.id] = "hit"
	for prop: Chart.TrackPropData in chart.track_props:
		if prop != null and prop.time_sec < target_t:
			resolved_prop_ids[prop.id] = "avoided"
	world_view.set_startup_gate_progress(1.0, false)
	world_view.set_train_lane_immediate(current_lane)
	world_view.set_mirror_parity(mirror_parity)
	start_locked = true
	start_button.disabled = true
	pause_button.disabled = false
	blue_lever.set_input_enabled(true)
	game_state = GameState.RUNNING
	audio_clock.seek_to(target_t, true)
	_tick_gameplay(0.0)


func _on_editor_slot_load_requested(slot: int) -> void:
	var loaded: ChartReader.LoadResult = ChartReader.load_slot(slot, CHART_PATH)
	if not loaded.ok or loaded.data == null:
		chart_editor.set_status_message("第 %d 关槽位为空或谱面不可读，可将当前草稿存入此关。" % slot)
		return
	chart = loaded.data
	audio_clock.setup(chart.bgm_path, chart.get_effective_duration_sec(24.0), chart.audio_offset_sec)
	if not chart.perspective.is_empty():
		perspective_config.apply_dict(chart.perspective)
		world_view.apply_perspective_config(perspective_config)
	var duration: float = audio_clock.get_duration_sec()
	map_tracker.configure_from_chart(chart, duration)
	chart_editor.bind_chart(chart, duration)
	chart_editor.bind_perspective_config(perspective_config)
	chart_editor.set_selected_level_slot(slot)
	chart_editor.set_status_message("已读取第 %d 关谱面" % slot)
	if editor_mode_active:
		scrub_to_time(0.0, false, false)


func _on_editor_slot_save_requested(slot: int, updated_chart: Chart) -> void:
	var error: Error = ChartReader.save_slot(slot, updated_chart)
	if error == OK:
		chart_editor.mark_saved()
		chart_editor.set_status_message("已保存到第 %d 关槽位" % slot)
	else:
		chart_editor.set_status_message("保存到第 %d 关失败（错误码 %d）" % [slot, error])


func toggle_tuning_panel() -> void:
	set_tuning_panel_open(not is_tuning_panel_open())


func set_tuning_panel_open(opened: bool) -> void:
	if opened == is_tuning_panel_open():
		return
	if opened and editor_mode_active:
		set_chart_editor_open(false)
	tuning_panel.set_panel_open(opened)


func is_tuning_panel_open() -> bool:
	return tuning_panel.is_panel_open()


func _on_tuning_panel_closed() -> void:
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner != null and tuning_panel.is_ancestor_of(focus_owner):
		focus_owner.release_focus()


func _on_feel_tuning_changed(config: FeelTuningScript) -> void:
	_apply_feel_tuning(config)


func _apply_feel_tuning(config: FeelTuningScript) -> void:
	if chart != null:
		chart.timing.judge_window_sec = config.judge_window_sec
		chart.timing.note_lead_time_sec = config.note_lead_time_sec
		chart.audio_offset_sec = config.audio_offset_sec
	audio_clock.set_audio_offset(config.audio_offset_sec)
	blue_lever.apply_tuning(config.lever_return_time_sec, config.lever_drag_threshold)
	world_view.apply_dynamics_tuning(config.camera_shake_intensity)
	if not config.ui_animations_enabled:
		UiAnimatorScript.restore_base_positions(_hud_anim_targets)
		UiAnimatorScript.reset_overlay(_pause_overlay_root)
		UiAnimatorScript.reset_overlay(_result_overlay_root, _result_panel)
	if editor_mode_active:
		scrub_to_time(chart_editor.get_current_time(), editor_preview_playing, false)
	elif game_state == GameState.RUNNING:
		_sync_views(audio_clock.get_song_time_sec())


func _on_lever_state_changed(state: String) -> void:
	world_view.set_lever_visual(state)


func _on_lever_triggered(direction: String) -> void:
	if editor_mode_active or game_state != GameState.RUNNING:
		return
	# 上一次偏转结束前，不允许再次偏转。
	if world_view != null and world_view.is_turning():
		return
	var song_time: float = audio_clock.get_song_time_sec()
	_resolve_overdue_nodes(song_time)
	# Resolve earlier contacts using the lane before this input.
	_resolve_track_props(song_time, false)

	var window: float = chart.timing.judge_window_sec
	var slot_step: float = chart.timing.slot_step_sec
	var active_slot: int = track_slots.get_slot_at_time(song_time, slot_step)
	var candidate: Chart.ChartNodeData = Rules.find_best_candidate_node(
		chart.nodes, resolved_ids, song_time, window, direction
	)
	_resolve_track_props(song_time)

	if candidate != null:
		var bounds := _judge_bounds(chart.nodes.find(candidate))
		var outcome := Rules.evaluate_lever_input(candidate, song_time, direction, active_slot, window, bounds)
		if outcome == Rules.Outcome.HIT and Rules.slot_requires_direction(candidate.target_slot):
			var delta_lane: int = -1 if direction == "left" else 1
			current_lane = clampi(current_lane + delta_lane, -1, 1)
		_resolve_node(candidate, outcome, song_time)
		_sync_views(song_time)
		return
	var lever_pan: float = -0.38 if direction == "left" else 0.38
	audio_clock.play_sfx_layers([
		{"id": "lever_click", "volume_db": -1.5, "pitch": 1.0, "pan": lever_pan, "jitter": 0.03},
		{"id": "lever_thud", "volume_db": -4.0, "pitch": 1.0, "pan": lever_pan, "jitter": 0.025},
	])
	_sync_views(song_time)


func _resolve_overdue_nodes(song_time: float) -> void:
	for index in range(chart.nodes.size()):
		var node := chart.nodes[index]
		if not resolved_ids.has(node.id) and song_time > _judge_bounds(index)[1]:
			_resolve_node(node, Rules.Outcome.MISS)


# 暂时移除所有轨道外路障与部件结算，仅保留纯轨道与选错掉崖逻辑。
func _resolve_track_props(song_time: float, include_at_time: bool = true) -> void:
	if chart == null or chart.track_props.is_empty():
		return
	for prop: Chart.TrackPropData in chart.track_props:
		if prop.time_sec > song_time or (not include_at_time and prop.time_sec == song_time):
			break
		if not resolved_prop_ids.has(prop.id):
			resolved_prop_ids[prop.id] = "avoided"
	return


func _initial_stitch_end_sec() -> float:
	if chart == null:
		return 4.25
	if chart.nodes.is_empty():
		return maxf(chart.get_effective_duration_sec(), 4.0)
	return _stitch_seam_at(0)


func _judge_bounds(index: int) -> Array[float]:
	return Rules.get_window_bounds(chart.nodes, index, chart.timing.judge_window_sec)


func _next_window_open(index: int) -> float:
	if index + 1 < chart.nodes.size():
		return _judge_bounds(index + 1)[0]
	return maxf(chart.get_effective_duration_sec(), _judge_bounds(index)[1] + 2.5)


func _stitch_seam_at(index: int) -> float:
	var closes_at := _judge_bounds(index)[1]
	return closes_at + TrackStitch.get_seam_lead(_next_window_open(index) - closes_at)


func _next_unresolved_seam(after_sec: float) -> float:
	for index in range(chart.nodes.size()):
		var node := chart.nodes[index]
		if not resolved_ids.has(node.id) and _judge_bounds(index)[1] >= after_sec:
			return _stitch_seam_at(index)
	return maxf(chart.get_effective_duration_sec(), after_sec + 2.5)


func _resolve_node(node: Chart.ChartNodeData, outcome: Rules.Outcome, input_sec: float = 0.0) -> void:
	match outcome:
		Rules.Outcome.HIT:
			resolved_ids[node.id] = "hit"
			hit_count += 1
		Rules.Outcome.MISS:
			resolved_ids[node.id] = "miss"
			miss_count += 1
		Rules.Outcome.WRONG_DIRECTION, Rules.Outcome.WRONG_SLOT, Rules.Outcome.WRONG_BOTH:
			resolved_ids[node.id] = "wrong"
			wrong_count += 1
		_:
			return

	var prev_combo: int = combo
	var score_res: Dictionary = Rules.apply_score(score, combo, max_combo, outcome, chart, node)
	score = int(score_res["score"])
	combo = int(score_res["combo"])
	max_combo = int(score_res["max_combo"])
	var score_delta: int = int(score_res["delta"])
	_update_score_labels()
	var node_pan: float = -0.38 if node.direction == "left" else 0.38
	if outcome == Rules.Outcome.HIT:
		var piece_type: String = Rules.piece_type_for_slot(node.target_slot)
		var launch_pos: Vector2 = track_slots.get_slot_global_center(node.target_slot)
		var index := chart.nodes.find(node)
		var next_open := _next_window_open(index)
		var next_seam := _stitch_seam_at(index + 1) if index + 1 < chart.nodes.size() else next_open
		world_view.trigger_track_piece_fly_in(
			node.id, piece_type, launch_pos, input_sec, _stitch_seam_at(index), next_seam, next_open, node.direction
		)
		world_view.trigger_rail_connect_fx()
		_show_feedback("接轨 +%d" % score_delta, Color("#68f5c8"))
		var chime_pitch: float = 1.0 + minf(float(maxi(combo - 1, 0)), 14.0) * 0.024
		var hit_layers: Array = [
			{"id": "lever_click", "volume_db": -6.0, "pitch": 1.0, "pan": node_pan, "jitter": 0.02},
			{"id": "hit_latch", "volume_db": 0.0, "pitch": 1.0, "pan": node_pan, "jitter": 0.018},
			{"id": "hit_chime", "volume_db": -2.0, "pitch": chime_pitch, "pan": node_pan, "jitter": 0.01},
		]
		var seg: Chart.TrackSegmentData = chart.get_segment_at(node.time_sec) if chart != null else null
		var is_heavy_beat: bool = (seg != null and seg.track_type in ["cliff", "repair"]) or (combo >= 5 and combo % 5 == 0)
		if is_heavy_beat:
			hit_layers.append({"id": "hit_accent", "volume_db": -1.5, "pitch": 1.0, "pan": 0.0, "jitter": 0.015})
		audio_clock.play_sfx_layers(hit_layers)
		return

	# T6: 方向错、方向对但槽位错、漏按均触发扣分与掉崖，但反馈文案明确区分
	_enter_cliff_fall()
	match outcome:
		Rules.Outcome.WRONG_DIRECTION:
			_show_feedback("方向错 %d" % score_delta, Color("#ff895a"))
		Rules.Outcome.WRONG_SLOT:
			_show_feedback("方向正确·槽位错 %d" % score_delta, Color("#ffb84d"))
		Rules.Outcome.WRONG_BOTH:
			_show_feedback("方向错 %d" % score_delta, Color("#ff895a"))
		Rules.Outcome.MISS:
			_show_feedback("漏按 %d" % score_delta, Color("#ff5b66"))
	var miss_layers: Array = [
		{"id": "miss_clank", "volume_db": 0.0, "pitch": 1.0, "pan": 0.0, "jitter": 0.02},
	]
	if prev_combo >= 3 and combo == 0:
		miss_layers.append({"id": "combo_break", "volume_db": -1.5, "pitch": 1.0, "pan": 0.0})
	audio_clock.play_sfx_layers(miss_layers)
	audio_clock.duck_bgm(-5.5, 0.03, 0.20)


func _enter_cliff_fall() -> void:
	hazard_timer = 0.0
	_set_hazard_state(HazardState.CLIFF_FALL)


func _advance_hazard(delta: float) -> void:
	if hazard_state == HazardState.NORMAL:
		return
	hazard_timer += delta
	while hazard_state != HazardState.NORMAL:
		var duration: float = _hazard_duration()
		if hazard_timer < duration and not is_equal_approx(hazard_timer, duration):
			break
		hazard_timer = maxf(0.0, hazard_timer - duration)
		match hazard_state:
			HazardState.CLIFF_FALL:
				_set_hazard_state(HazardState.BLACKOUT)
			HazardState.BLACKOUT:
				var now_sec: float = audio_clock.get_song_time_sec() if audio_clock != null else 0.0
				world_view.ensure_stitch_recovery_bridge(_next_unresolved_seam(now_sec))
				_set_hazard_state(HazardState.RECOVER)
			HazardState.RECOVER:
				hazard_timer = 0.0
				_set_hazard_state(HazardState.NORMAL)
	if hazard_state == HazardState.RECOVER:
		_set_blackout_alpha(1.0 - clampf(hazard_timer / _hazard_duration(), 0.0, 1.0))


func _hazard_duration() -> float:
	match hazard_state:
		HazardState.CLIFF_FALL:
			return chart.timing.cliff_fall_duration_sec
		HazardState.BLACKOUT:
			return chart.timing.blackout_duration_sec
		HazardState.RECOVER:
			return chart.timing.recover_duration_sec
	return 0.0


func _set_hazard_state(next_state: HazardState) -> void:
	hazard_state = next_state
	match hazard_state:
		HazardState.NORMAL:
			world_view.set_hazard_state("normal")
			_set_blackout_alpha(0.0)
		HazardState.CLIFF_FALL:
			world_view.set_hazard_state("cliff_fall")
			_set_blackout_alpha(0.0)
		HazardState.BLACKOUT:
			world_view.set_hazard_state("blackout")
			_set_blackout_alpha(1.0)
		HazardState.RECOVER:
			world_view.set_hazard_state("recover")
			_set_blackout_alpha(1.0)


func _set_blackout_alpha(alpha: float) -> void:
	blackout_rect.color = Color(0.0, 0.0, 0.0, alpha)
	blackout_rect.visible = alpha > 0.0


func _show_feedback(message: String, tint: Color) -> void:
	feedback_remaining = FEEDBACK_DURATION_SEC
	_set_feedback_label(feedback_label, message, tint)


func _set_feedback_label(label: Label, message: String, tint: Color) -> void:
	last_feedback_text = message
	label.text = message
	label.add_theme_color_override("font_color", tint)
	label.modulate = Color.WHITE
	label.show()


func _advance_feedback(delta: float) -> void:
	if feedback_remaining > 0.0:
		feedback_remaining = _fade_feedback_label(feedback_label, feedback_remaining - delta)
	if _prop_feedback_remaining > 0.0:
		_prop_feedback_remaining = _fade_feedback_label(_prop_feedback_label, _prop_feedback_remaining - delta)


func _fade_feedback_label(label: Label, remaining: float) -> float:
	var time_left: float = maxf(0.0, remaining)
	label.modulate.a = time_left / FEEDBACK_DURATION_SEC
	label.visible = time_left > 0.0
	return time_left


func _set_speed(value: float) -> void:
	speed_kmh = value
	speed_label.text = "%d km/h" % roundi(value)


func _update_score_labels() -> void:
	combo_label.text = "COMBO %d" % combo
	score_label.text = "SCORE %d" % score


func _on_track_finished() -> void:
	if editor_mode_active:
		_stop_editor_preview()
		return
	if game_state != GameState.RUNNING and game_state != GameState.PAUSED:
		return
	_resolve_track_props(audio_clock.get_duration_sec())
	game_state = GameState.FINISHED
	hazard_timer = 0.0
	_set_hazard_state(HazardState.NORMAL)
	blue_lever.set_input_enabled(false)
	pause_button.disabled = true
	pause_overlay.hide()
	for node: Chart.ChartNodeData in chart.nodes:
		if not resolved_ids.has(node.id):
			resolved_ids[node.id] = "miss"
			miss_count += 1
	_save_finished_progress()
	_set_speed(11.0)
	_sync_views(audio_clock.get_duration_sec())
	metronome.reset_state()
	result_details.text = (
		"最终得分  %d\n最大 Combo  %d\n命中 %d  ·  选错 %d  ·  漏判 %d\n部件撞击 %d  ·  避开 %d  ·  正确率 %.1f%%"
		% [score, max_combo, hit_count, wrong_count, miss_count, prop_hit_count, prop_avoid_count, _accuracy() * 100.0]
	)
	result_overlay.show()
	UiAnimatorScript.play_overlay_show(self, _result_overlay_root, _result_panel, 0.28, feel_tuning.ui_animations_enabled)
	audio_clock.play_sfx("result")


func _save_finished_progress() -> Error:
	if _finished_progress_saved:
		return OK
	var error := ProgressStore.record_level_finished(LEVEL_ID, score)
	_finished_progress_saved = error == OK
	if error != OK:
		push_warning("保存关卡结算进度失败：%s" % error_string(error))
	return error


func _accuracy() -> float:
	return float(hit_count) / float(chart.nodes.size()) if chart != null and not chart.nodes.is_empty() else 0.0


func get_game_state() -> int:
	return game_state


func get_hazard_state() -> int:
	return hazard_state


func get_current_lane() -> int:
	return current_lane


func get_last_feedback_text() -> String:
	return last_feedback_text


func get_stats() -> Dictionary:
	return {
		"score": score,
		"combo": combo,
		"max_combo": max_combo,
		"hit_count": hit_count,
		"wrong_count": wrong_count,
		"miss_count": miss_count,
		"prop_hit_count": prop_hit_count,
		"prop_avoid_count": prop_avoid_count,
		"total_nodes": chart.nodes.size() if chart != null else 0,
		"resolved_count": resolved_ids.size(),
		"accuracy": _accuracy(),
		"song_time_sec": audio_clock.get_song_time_sec(),
		"speed_kmh": speed_kmh,
		"current_lane": current_lane,
		"mirror_parity": mirror_parity,
	}


func get_mirror_parity() -> int:
	return mirror_parity


func is_start_button_disabled() -> bool:
	return start_button.disabled


func is_result_visible() -> bool:
	return result_overlay.visible


func is_blackout_opaque() -> bool:
	return blackout_rect.visible and is_equal_approx(blackout_rect.color.a, 1.0)


func get_audio_clock() -> Node:
	return audio_clock


func get_world_view() -> Node2D:
	return world_view


func get_blue_lever() -> Control:
	return blue_lever


func get_track_slots() -> Control:
	return track_slots


func get_rhythm_chart() -> Control:
	return rhythm_chart


func get_map_tracker() -> Control:
	return map_tracker


func get_chart() -> Chart:
	return chart


func get_metronome() -> Control:
	return metronome


func get_chart_editor() -> Control:
	return chart_editor


func get_tuning_panel() -> Control:
	return tuning_panel


func get_feel_tuning() -> FeelTuningScript:
	return feel_tuning


func get_perspective_config() -> PerspectiveMathLib.PerspectiveConfig:
	return perspective_config

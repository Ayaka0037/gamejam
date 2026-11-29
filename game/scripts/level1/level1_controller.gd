class_name Level1Controller
extends Node2D

const Chart = preload("res://scripts/data/chart_data.gd")
const ChartReader = preload("res://scripts/data/chart_loader.gd")
const ManifestReader = preload("res://scripts/data/asset_manifest_loader.gd")
const Rules = preload("res://scripts/core/judgment_rules.gd")
const AssetProviderLib = preload("res://scripts/core/asset_provider.gd")
const AudioClockScript = preload("res://scripts/core/audio_clock.gd")
const WorldStageViewScript = preload("res://scripts/level1/world_stage_view.gd")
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
const FEEDBACK_DURATION_SEC: float = 0.9

enum GameState { IDLE, RUNNING, PAUSED, FINISHED }
enum HazardState { NORMAL, CLIFF_FALL, BLACKOUT, RECOVER }

var game_state: GameState = GameState.IDLE
var hazard_state: HazardState = HazardState.NORMAL
var chart: Chart
var resolved_ids: Dictionary = {}
var score: int = 0
var combo: int = 0
var max_combo: int = 0
var hit_count: int = 0
var wrong_count: int = 0
var miss_count: int = 0
var speed_kmh: float = 0.0
var hazard_timer: float = 0.0
var feedback_remaining: float = 0.0
var start_locked: bool = false
var editor_mode_active: bool = false
var editor_preview_playing: bool = false

@export var load_saved_feel_tuning: bool = false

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

var start_button: TextureButton
var pause_button: TextureButton
var speed_label: Label
var combo_label: Label
var score_label: Label
var feedback_label: Label
var blackout_rect: ColorRect
var pause_overlay: CanvasLayer
var result_overlay: CanvasLayer
var result_details: Label
var _pause_overlay_root: Control
var _result_overlay_root: Control
var _result_panel: Control
var _hud_anim_targets: Dictionary = {}


func _ready() -> void:
	var loaded: ChartReader.LoadResult = ChartReader.load_from_file(CHART_PATH)
	if loaded.ok and loaded.data != null:
		chart = loaded.data
		print("[LEVEL1] 谱面已加载：%s（%d 个节点）" % [chart.station_name, chart.nodes.size()])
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
	var duration: float = audio_clock.get_duration_sec()
	map_tracker.configure_from_chart(chart, duration)
	chart_editor.bind_chart(chart, duration)
	_apply_feel_tuning(feel_tuning)
	_apply_idle_state()


func _assemble_stage() -> void:
	audio_clock = get_node_or_null("AudioClock") as AudioClockScript
	if audio_clock == null:
		audio_clock = AudioClockScript.new()
		audio_clock.name = "AudioClock"
		add_child(audio_clock)

	var fallback_duration_sec: float = 22.0
	var bgm_path: String = ""
	var audio_offset_sec: float = 0.0
	if chart != null:
		bgm_path = chart.bgm_path
		audio_offset_sec = chart.audio_offset_sec
		if not chart.nodes.is_empty():
			var last_node: Chart.ChartNodeData = chart.nodes[chart.nodes.size() - 1]
			fallback_duration_sec = maxf(22.0, last_node.time_sec + 4.5)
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
	pause_button.tooltip_text = "暂停"
	pause_button.pressed.connect(toggle_pause)
	var station_label: Label = _add_label(hud, "StationLabel", _station_name(), Rect2(94, 16, 258, 72), 28)
	speed_label = _add_label(hud, "SpeedLabel", "", Rect2(24, 108, 185, 46), 30)
	var editor_button: Button = _add_text_button(
		hud, "EditorToggleButton", "制谱 F2", Rect2(372, 20, 82, 34), toggle_chart_editor, 18
	)
	var tuning_button: Button = _add_text_button(
		hud, "TuningToggleButton", "调参 F3", Rect2(460, 20, 82, 34), toggle_tuning_panel, 18
	)
	editor_button.focus_mode = Control.FOCUS_NONE
	tuning_button.focus_mode = Control.FOCUS_NONE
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
		hud, "FeedbackLabel", "", Rect2(960, 148, 335, 40), 28, HORIZONTAL_ALIGNMENT_RIGHT
	)
	start_button = _add_texture_button(
		hud, "StartButton", START_PATH + "ui_start_btn_normal.png", Rect2(1126, 782, 164, 164)
	)
	start_button.texture_pressed = AssetProviderLib.load_texture(START_PATH + "ui_start_btn_pressed.png")
	start_button.texture_disabled = start_button.texture_pressed
	start_button.tooltip_text = "启动"
	start_button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	start_button.pressed.connect(start_level)
	_hud_anim_targets = {
		"top_bar": [top_bar, pause_button, station_label, editor_button, tuning_button],
		"left_panel": [speed_label, map_tracker, blue_lever],
		"bottom_slots": [track_slots],
		"right_panel": [combo_label, scoreboard, rhythm_chart, start_button],
	}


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


func _build_pause_overlay() -> void:
	var overlay: Control = _get_control(pause_overlay, "PauseOverlay")
	_pause_overlay_root = overlay
	var shade: ColorRect = _add_rect(overlay, "PauseShade", Color(0.0, 0.0, 0.0, 0.68))
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_add_label(overlay, "PauseTitle", "暂停", Rect2(461, 338, 401, 72), 46, HORIZONTAL_ALIGNMENT_CENTER)
	_add_text_button(overlay, "ResumeButton", "继续", Rect2(531, 439, 261, 60), toggle_pause)
	_add_text_button(overlay, "RestartButton", "重玩", Rect2(531, 519, 261, 60), restart_level)


func _build_result_overlay() -> void:
	var overlay: Control = _get_control(result_overlay, "ResultOverlay")
	_result_overlay_root = overlay
	var shade: ColorRect = _add_rect(overlay, "ResultShade", Color(0.0, 0.0, 0.0, 0.58))
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_panel = _add_texture(overlay, "ResultPanel", RESULT_PATH + "ui_result_panel_bg.png", Rect2(362, 220, 599, 519))
	_add_label(overlay, "ResultStation", _station_name(), Rect2(412, 265, 499, 72), 40, HORIZONTAL_ALIGNMENT_CENTER)
	result_details = _add_label(
		overlay, "ResultDetails", "", Rect2(412, 343, 499, 240), 27, HORIZONTAL_ALIGNMENT_CENTER
	)
	var restart: TextureButton = _add_texture_button(
		overlay, "ResultRestartButton", RESULT_PATH + "ui_result_restart_btn.png", Rect2(551, 606, 221, 72)
	)
	restart.tooltip_text = "重玩"
	restart.pressed.connect(restart_level)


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
	start_locked = false
	start_button.disabled = chart == null
	pause_button.disabled = true
	pause_overlay.hide()
	result_overlay.hide()
	UiAnimatorScript.reset_overlay(_pause_overlay_root)
	UiAnimatorScript.reset_overlay(_result_overlay_root, _result_panel)
	result_details.text = ""
	resolved_ids.clear()
	score = 0
	combo = 0
	max_combo = 0
	hit_count = 0
	wrong_count = 0
	miss_count = 0
	feedback_remaining = 0.0
	feedback_label.text = ""
	feedback_label.hide()
	blue_lever.set_input_enabled(false)
	blue_lever.reset_state()
	track_slots.reset_state()
	rhythm_chart.reset_state()
	map_tracker.reset_state()
	metronome.reset_state()
	world_view.reset_visuals()
	world_view.set_lever_visual(blue_lever.get_lever_state())
	world_view.set_running_visual(false, 0.0)
	hazard_timer = 0.0
	_set_hazard_state(HazardState.NORMAL)
	_update_score_labels()
	_set_speed(0.0)
	if not editor_mode_active:
		UiAnimatorScript.play_hud_intro(
			self, _hud_anim_targets, feel_tuning.ui_intro_duration_sec, feel_tuning.ui_animations_enabled
		)


func start_level() -> void:
	if editor_mode_active or game_state != GameState.IDLE or start_locked or chart == null:
		return
	start_locked = true
	start_button.disabled = true
	pause_button.disabled = false
	game_state = GameState.RUNNING
	blue_lever.set_input_enabled(true)
	audio_clock.start()
	audio_clock.play_sfx("start")
	UiAnimatorScript.play_button_pulse(self, start_button, feel_tuning.ui_animations_enabled)
	if game_state == GameState.RUNNING:
		_tick_gameplay(0.0)


func toggle_pause() -> void:
	if editor_mode_active:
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
	game_state = GameState.IDLE
	audio_clock.stop_and_reset()
	_apply_idle_state()


func submit_lever_input(direction: String) -> void:
	if game_state == GameState.RUNNING:
		blue_lever.trigger_direction(direction)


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
	if not editor_mode_active and event.is_action_pressed(&"pause_game") \
			and game_state in [GameState.RUNNING, GameState.PAUSED]:
		get_viewport().set_input_as_handled()
		toggle_pause()


func _process(delta: float) -> void:
	if editor_mode_active:
		if editor_preview_playing:
			var time_sec: float = audio_clock.get_song_time_sec()
			scrub_to_time(time_sec, true, true)
			if not audio_clock.is_playing() or time_sec >= audio_clock.get_duration_sec():
				_stop_editor_preview()
		return
	match game_state:
		GameState.RUNNING:
			_tick_gameplay(delta)
		GameState.FINISHED:
			_tick_finished(delta)
		GameState.IDLE:
			world_view.set_running_visual(false, delta)


func step_simulation(delta: float) -> void:
	if editor_mode_active or not is_finite(delta) or delta < 0.0:
		return
	if game_state == GameState.RUNNING:
		audio_clock.advance_for_test(delta)
		blue_lever.step_for_test(delta)
		# The clock can emit track_finished synchronously from advance_for_test().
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
	_advance_hazard(delta)
	_advance_feedback(delta)
	_resolve_overdue_nodes(song_time)
	_set_speed(11.0 + sin(song_time * 3.1) * 0.4)
	_sync_views(song_time, delta)


func _tick_finished(delta: float) -> void:
	world_view.set_running_visual(true, delta)
	_advance_hazard(delta)
	_advance_feedback(delta)
	world_view.sync_procedural_and_fx(audio_clock.get_duration_sec(), true, speed_kmh, chart, resolved_ids, delta)


func _sync_views(song_time: float, delta: float = 0.0) -> void:
	world_view.sync_props(song_time, chart, resolved_ids)
	world_view.sync_procedural_and_fx(
		song_time, game_state == GameState.RUNNING or game_state == GameState.FINISHED,
		speed_kmh, chart, resolved_ids, delta
	)
	track_slots.update_cycle(song_time, chart.timing.slot_step_sec, game_state == GameState.RUNNING)
	rhythm_chart.sync_notes(song_time, chart, resolved_ids)
	map_tracker.sync_timeline(song_time, audio_clock.get_duration_sec(), blue_lever.get_lever_state(), _hazard_state_name())
	metronome.sync_timeline(song_time, chart, feel_tuning, game_state == GameState.RUNNING)


func _hazard_state_name() -> String:
	return HazardState.keys()[hazard_state].to_lower()


func _on_metronome_beat(_beat_index: int, is_accent: bool) -> void:
	if feel_tuning != null and feel_tuning.metronome_sfx_enabled:
		audio_clock.play_metronome_tick(is_accent, feel_tuning.metronome_sfx_volume_db)


func toggle_chart_editor() -> void:
	set_chart_editor_open(not editor_mode_active)


func set_chart_editor_open(opened: bool) -> void:
	if opened == editor_mode_active:
		return
	var duration: float = audio_clock.get_duration_sec()
	if not opened:
		editor_mode_active = false
		editor_preview_playing = false
		chart_editor.set_editor_active(false)
		chart_editor.set_playing_state(false)
		map_tracker.configure_from_chart(chart, duration)
		restart_level()
		return
	if chart == null:
		return

	set_tuning_panel_open(false)
	var current_t: float = audio_clock.get_song_time_sec()
	audio_clock.set_paused(true)
	blue_lever.set_input_enabled(false)
	pause_overlay.hide()
	result_overlay.hide()
	editor_mode_active = true
	editor_preview_playing = false
	chart_editor.bind_chart(chart, duration)
	chart_editor.set_editor_active(true)
	chart_editor.set_playing_state(false)
	scrub_to_time(current_t)


func is_chart_editor_open() -> bool:
	return editor_mode_active


func scrub_to_time(time_sec: float, is_preview_playing: bool = false, emit_metronome_beats: bool = false) -> void:
	if chart == null:
		return
	var duration: float = audio_clock.get_duration_sec()
	var clamped: float = clampf(time_sec if is_finite(time_sec) else 0.0, 0.0, duration)
	if not is_preview_playing:
		audio_clock.set_scrub_time(clamped)
	if editor_mode_active:
		if not is_preview_playing and editor_preview_playing:
			editor_preview_playing = false
			chart_editor.set_playing_state(false)
		chart_editor.set_current_time(clamped, false)

	world_view.set_lever_visual("center")
	world_view.set_hazard_state("normal")
	world_view.set_scroll_phase_deterministic(clamped)
	_set_blackout_alpha(0.0)
	_set_speed(11.0 if is_preview_playing else 0.0)
	var empty_resolved: Dictionary = {}
	world_view.sync_props(clamped, chart, empty_resolved)
	world_view.sync_procedural_and_fx(clamped, is_preview_playing, speed_kmh, chart, empty_resolved, 0.0)
	track_slots.update_cycle(clamped, chart.timing.slot_step_sec, true)
	rhythm_chart.sync_notes(clamped, chart, empty_resolved)
	map_tracker.sync_timeline(clamped, duration, "center", "normal")
	metronome.sync_timeline(clamped, chart, feel_tuning, emit_metronome_beats)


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


func _on_editor_save_requested(updated_chart: Chart) -> void:
	var error: Error = ChartReader.save_to_file(updated_chart, CHART_PATH)
	if error == OK:
		chart_editor.set_status_message("已保存谱面：%s" % CHART_PATH)
	else:
		chart_editor.set_status_message("保存谱面失败（错误码 %d）" % error)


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
	world_view.apply_dynamics_tuning(
		config.camera_shake_intensity, config.speed_lines_intensity, config.train_sway_intensity
	)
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
	var song_time: float = audio_clock.get_song_time_sec()
	_resolve_overdue_nodes(song_time)
	var window: float = chart.timing.judge_window_sec
	var slot_step: float = chart.timing.slot_step_sec
	var active_slot: int = Rules.compute_active_slot(song_time, slot_step)
	for node: Chart.ChartNodeData in chart.nodes:
		if song_time < node.time_sec - window:
			break
		if not resolved_ids.has(node.id) and song_time <= node.time_sec + window:
			var outcome: Rules.Outcome = Rules.evaluate_lever_input(node, song_time, direction, active_slot, window)
			_resolve_node(node, outcome)
			_sync_views(song_time)
			return
	audio_clock.play_sfx("lever")
	_sync_views(song_time)


func _resolve_overdue_nodes(song_time: float) -> void:
	for node: Chart.ChartNodeData in chart.nodes:
		if not resolved_ids.has(node.id) and Rules.is_node_missed(node, song_time, chart.timing.judge_window_sec):
			_resolve_node(node, Rules.Outcome.MISS)


func _resolve_node(node: Chart.ChartNodeData, outcome: Rules.Outcome) -> void:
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

	var score_res: Dictionary = Rules.apply_score(score, combo, max_combo, outcome, chart, node)
	score = int(score_res["score"])
	combo = int(score_res["combo"])
	max_combo = int(score_res["max_combo"])
	var score_delta: int = int(score_res["delta"])
	_update_score_labels()
	if outcome == Rules.Outcome.HIT:
		UiAnimatorScript.play_button_pulse(self, combo_label, feel_tuning.ui_animations_enabled)
		world_view.trigger_rail_connect_fx()
		_show_feedback("接轨 +%d" % score_delta, Color("#68f5c8"))
		audio_clock.play_sfx("hit")
		return

	_enter_cliff_fall()
	match outcome:
		Rules.Outcome.WRONG_DIRECTION:
			_show_feedback("方向错 %d" % score_delta, Color("#ff895a"))
		Rules.Outcome.WRONG_SLOT:
			_show_feedback("槽位错 %d" % score_delta, Color("#ff895a"))
		Rules.Outcome.WRONG_BOTH:
			_show_feedback("方向/槽位错 %d" % score_delta, Color("#ff5b66"))
		Rules.Outcome.MISS:
			_show_feedback("漏判 %d" % score_delta, Color("#ff5b66"))
	audio_clock.play_sfx("miss")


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
	feedback_label.text = message
	feedback_label.add_theme_color_override("font_color", tint)
	feedback_label.modulate = Color.WHITE
	feedback_label.show()


func _advance_feedback(delta: float) -> void:
	if feedback_remaining <= 0.0:
		return
	feedback_remaining = maxf(0.0, feedback_remaining - delta)
	feedback_label.modulate = Color(1.0, 1.0, 1.0, feedback_remaining / FEEDBACK_DURATION_SEC)
	feedback_label.visible = feedback_remaining > 0.0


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
	game_state = GameState.FINISHED
	blue_lever.set_input_enabled(false)
	pause_button.disabled = true
	pause_overlay.hide()
	# Record any nodes beyond the end of the track without a late score penalty.
	for node: Chart.ChartNodeData in chart.nodes:
		if not resolved_ids.has(node.id):
			resolved_ids[node.id] = "miss"
			miss_count += 1
	_set_speed(11.0)
	_sync_views(audio_clock.get_duration_sec())
	result_details.text = (
		"最终得分  %d\n最大 Combo  %d\n命中 %d  ·  选错 %d  ·  漏判 %d\n正确率  %.1f%%"
		% [score, max_combo, hit_count, wrong_count, miss_count, _accuracy() * 100.0]
	)
	result_overlay.show()
	UiAnimatorScript.play_overlay_show(self, _result_overlay_root, _result_panel, 0.28, feel_tuning.ui_animations_enabled)
	audio_clock.play_sfx("result")


func _accuracy() -> float:
	return float(hit_count) / float(chart.nodes.size()) if chart != null and not chart.nodes.is_empty() else 0.0


func get_game_state() -> int:
	return game_state


func get_hazard_state() -> int:
	return hazard_state


func get_stats() -> Dictionary:
	return {
		"score": score,
		"combo": combo,
		"max_combo": max_combo,
		"hit_count": hit_count,
		"wrong_count": wrong_count,
		"miss_count": miss_count,
		"total_nodes": chart.nodes.size() if chart != null else 0,
		"resolved_count": resolved_ids.size(),
		"accuracy": _accuracy(),
		"song_time_sec": audio_clock.get_song_time_sec(),
		"speed_kmh": speed_kmh,
	}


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

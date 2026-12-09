class_name HomeTurnMinigameOverlay
extends Control

## 第三大关（值班室回合小游戏）：纯 PSD 美术呈现 + 主角通过 Galgame 对话框引导 + 可视化时间轴制作器
## 严格遵循字体规范：仅使用 KeinanMaruPopJP.ttf（回退 KeinanPop.ttf -> SumrSans.ttf），严禁 SystemFont。

signal session_finished(result: Dictionary)
signal home_pose_requested(frame: int)

const HOME_POSE_LABELS := {
	0: "沿用值班室姿势",
	22: "普通",
	23: "交叉手臂",
	24: "日常",
	25: "站立",
	26: "睡觉",
	20: "开门",
	30: "伸手接电话",
	31: "接听电话",
}

const AudioClockScript = preload("res://scripts/core/audio_clock.gd")
const ProgressStoreScript = preload("res://scripts/core/progress_store.gd")
const Sfx = preload("res://scripts/core/scene_sfx.gd")

const UI_FONT_PATH := "res://assets/fonts/KeinanMaruPopJP.ttf"
const UI_FONT_FALLBACK_PATH := "res://assets/fonts/KeinanPop.ttf"
const SHOP_FONT_FALLBACK_PATH := "res://assets/fonts/SumrSans.ttf"
const DEFAULT_BGM_PATH := "res://assets/audio/bgm/level3_bgm.mp3"
const USER_CHART_PATH := "user://level3_chart.json"
const RES_CHART_PATH := "res://data/level3_chart.json"

const B3_ART_DIR := "res://assets/b3/"
const B3_BG_FRAMES: Array[String] = ["bg_0.png", "bg_1.png", "bg_2.png"]
const B3_DRAG_BORDER_FRAMES: Array[String] = ["drag_border.png", "drag_layer122_a.png", "drag_layer122_b.png"]
const B3_MOBIUS_LOOP_FRAMES: Array[String] = ["click_8.png", "click_loop1.png", "click_loop2.png"]

const V2_DIR := "res://assets/paint_v2/"
const PAPER_DIR := "res://assets/sprites/ui/paper/"
const SCREEN_SIZE := Vector2(1040.0, 720.0)
const DAILY_BUBBLE_RECT := Rect2(109, 199, 211, 101)
const DAILY_TEXT_RECT := Rect2(124, 215, 148, 74)
const FINAL_LINE_HOLD_SEC := 0.9
const FINAL_LINE_TIMEOUT_SEC := 4.0

# 4501?2285 PSD canvas, cropped to the duty-room viewport before scaling.
const PSD_VIEWPORT := Rect2(180.0, 146.0, 2843.0, 1968.0)
const PSD_SCALE := SCREEN_SIZE / PSD_VIEWPORT.size

# Visible pixel bounds from assets/b3/manifest.json, expressed as x, y, w, h.
const PSD_BBOXES := {
	"bg_0": Rect2(688.0, 457.0, 1854.0, 1330.0),
	"bg_1": Rect2(695.0, 470.0, 1849.0, 1307.0),
	"bg_2": Rect2(695.0, 475.0, 1860.0, 1305.0),
	"hop_turn": Rect2(974.0, 990.0, 1089.0, 495.0),
	"hop_forward": Rect2(1921.0, 1056.0, 142.0, 212.0),
	"hop_layer117_a": Rect2(891.0, 653.0, 1442.0, 228.0),
	"hop_layer117_b": Rect2(895.0, 653.0, 1435.0, 226.0),
	"hop_grid": Rect2(842.0, 1060.0, 1553.0, 495.0),
	"hop_guide": Rect2(1734.0, 941.0, 549.0, 231.0),
	"drag_border": Rect2(1492.0, 708.0, 893.0, 789.0),
	"drag_piece": Rect2(1678.0, 810.0, 514.0, 234.0),
	"drag_layer125": Rect2(1158.0, 1331.0, 703.0, 259.0),
	"click_0": Rect2(921.0, 753.0, 512.0, 858.0),
	"click_1": Rect2(1024.0, 799.0, 534.0, 727.0),
	"click_2": Rect2(1139.0, 899.0, 467.0, 578.0),
	"click_3": Rect2(877.0, 864.0, 820.0, 613.0),
	"click_4": Rect2(876.0, 815.0, 850.0, 667.0),
	"click_5": Rect2(1027.0, 786.0, 610.0, 667.0),
	"click_6": Rect2(1117.0, 896.0, 397.0, 671.0),
	"click_7": Rect2(1064.0, 893.0, 537.0, 638.0),
	"click_8": Rect2(1057.0, 821.0, 660.0, 732.0),
	"click_loop1": Rect2(1000.0, 796.0, 728.0, 740.0),
	"click_loop2": Rect2(1006.0, 795.0, 703.0, 741.0),
}

const PORTRAIT_OPTIONS: Array[Dictionary] = [
	{"label": "主角·正常", "path": "res://assets/b1/34.png"},
	{"label": "主角·思考", "path": "res://assets/b1/35.png"},
	{"label": "主角·提示", "path": "res://assets/b1/36.png"},
	{"label": "主角·微笑", "path": "res://assets/b1/37.png"},
	{"label": "值班·常规", "path": "res://assets/sprites/ui/duty_room/duty_room_pose_normal.png"},
	{"label": "值班·发呆", "path": "res://assets/sprites/ui/duty_room/duty_room_pose_absent.png"},
	{"label": "值班·执笔", "path": "res://assets/sprites/ui/duty_room/duty_room_pose_pen.png"},
	{"label": "值班·休息", "path": "res://assets/sprites/ui/duty_room/duty_room_pose_resting.png"},
	{"label": "黑猫 0", "path": "res://assets/b1/cat0.png"},
	{"label": "黑猫 1", "path": "res://assets/b1/cat1.png"},
	{"label": "黑猫 2", "path": "res://assets/b1/cat2.png"},
	{"label": "黑猫 3", "path": "res://assets/b1/cat3.png"},
]

const MODES: Array[String] = ["click", "drag", "hop"]
const MODE_NAMES := {
	"click": "点击",
	"drag": "拖动",
	"hop": "跳房子",
}

var _ui_font: Font
var _audio_clock: Node
var _stage_canvas: _PsdStageCanvas
var _b3_tex_cache: Dictionary = {}
var _portrait_cache: Dictionary = {}

# Galgame 风格对话框（主角通过对话框说话，无任何自制回合 UI）
var _dialogue_root: Control
var _dialogue_bubble: Panel
var _dialogue_speaker_label: Label
var _dialogue_body_label: Label
var _dialogue_portrait: TextureRect
var _daily_bubble_styles: Array[StyleBoxTexture] = []
var _bubble_anim_time: float = 0.0
var _bubble_frame_idx: int = -1
var _active_dialogue_text: String = ""
var _dialogue_visible_chars: float = 0.0
var _dialogue_type_sfx: AudioStreamPlayer

# 仅开发者/制作模式可见的制作器入口
var _dev_editor_btn: Button

# 运行时回合与交互状态
var _initialized: bool = false
var _session_active: bool = false
var _exit_tween: Tween
var _dialogue_enter_tween: Tween
var _dialogue_start_sec := 0.0
var _total_duration_sec: float = 48.0
var _bpm: float = 120.0
var _bgm_path: String = DEFAULT_BGM_PATH
var _audio_offset_sec: float = 0.0
var _turns: Array[Dictionary] = []
var _dialogue_cues: Array[Dictionary] = []
var _timeline_cues: Array[Dictionary] = []
var _fired_cue_ids: Dictionary = {}
var _current_turn_index: int = -1
var _active_mode: String = "click"
var _current_turn_steps: int = 3
var _completed_in_turn: int = 0
var _protagonist_next_demo_step: int = 0
var _turn_locked_early: bool = false

var _total_player_steps: int = 0
var _player_completed_steps: int = 0
var _auto_filled_steps: int = 0
var _session_progress: float = 0.0
var _session_elapsed_fallback: float = 0.0
var _waiting_final_dialogue := false
var _final_dialogue_wait_timer := 0.0
var _final_dialogue_hold_timer := 0.0
var _anim_clock: float = 0.0
var _mobius_frame_step: int = 0
var _hop_step_total: int = 0
var _dragging_sofa: bool = false
var _drag_current_pos: Vector2 = Vector2.ZERO
var _drag_start_pos: Vector2 = Vector2.ZERO

# 时间轴制作器 UI
var _editor_panel: PanelContainer
var _editor_canvas: _Level3TimelineCanvas
var _editor_play_btn: Button
var _editor_snap_btn: CheckButton
var _editor_status_label: Label
var _editor_turns: Array[Dictionary] = []
var _editor_dialogues: Array[Dictionary] = []
var _editor_cues: Array[Dictionary] = []
var _editor_duration_sec: float = 48.0
var _editor_playhead_sec: float = 0.0
var _editor_playing: bool = false
var _editor_snap_enabled: bool = true
var _editor_sel_track: int = -1 # 0=turn, 1=dialogue, 2=cue
var _editor_sel_idx: int = -1

# 制作器属性栏控件
var _prop_turn_box: HBoxContainer
var _prop_actor_btn: Button
var _prop_mode_btn: Button
var _prop_steps_btn: Button
var _prop_dlg_box: VBoxContainer
var _prop_speaker_edit: LineEdit
var _prop_dlg_text_edit: TextEdit
var _prop_portrait_preview: TextureRect
var _prop_portrait_buttons: Array[Button] = []
var _prop_cue_box: HBoxContainer
var _prop_cue_type_btn: Button
var _home_pose_frame := 0
var _show_bg_frame := true
var _prop_home_pose: OptionButton
var _prop_bg_frame: CheckBox
var _prop_dialogue_only: CheckBox
var _prop_cue_sfx_btn: Button


class _PsdStageCanvas extends Control:
	var owner_overlay: HomeTurnMinigameOverlay

	func _draw() -> void:
		if owner_overlay != null:
			owner_overlay._draw_psd_stage(self)

	func _gui_input(event: InputEvent) -> void:
		if owner_overlay != null:
			owner_overlay._handle_stage_input(event)


func _ready() -> void:
	_ensure_initialized()


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	name = "HomeTurnMinigameOverlay"
	position = Vector2.ZERO
	size = SCREEN_SIZE
	mouse_filter = MOUSE_FILTER_STOP
	_apply_ui_font()
	_setup_audio_clock()
	_load_daily_bubble_frames()
	_build_psd_stage_and_dialogue()
	hide()
	set_process(false)


func _is_developer_mode() -> bool:
	return OS.has_feature("editor") or OS.has_feature("authoring") or ProgressStoreScript.is_chart_editor_unlocked()


func _apply_ui_font() -> void:
	var primary: Font = load(UI_FONT_PATH) as Font if ResourceLoader.exists(UI_FONT_PATH) else null
	if primary == null and ResourceLoader.exists(SHOP_FONT_FALLBACK_PATH):
		primary = load(SHOP_FONT_FALLBACK_PATH) as Font
	if primary == null:
		return
	var fbs: Array[Font] = []
	for fb_path: String in [UI_FONT_FALLBACK_PATH, SHOP_FONT_FALLBACK_PATH]:
		if ResourceLoader.exists(fb_path):
			var fb := load(fb_path) as Font
			if fb != null:
				fbs.append(fb)
	var font_to_use: Font = primary
	if primary is FontFile and not fbs.is_empty():
		var copy := (primary as FontFile).duplicate() as FontFile
		copy.fallbacks = fbs
		font_to_use = copy
	_ui_font = font_to_use
	var t := Theme.new()
	t.default_font = _ui_font
	t.default_font_size = 18
	theme = t


func _setup_audio_clock() -> void:
	_audio_clock = AudioClockScript.new()
	_audio_clock.name = "HomeTurnAudioClock"
	add_child(_audio_clock)
	_audio_clock.track_finished.connect(_on_track_finished)


func _load_daily_bubble_frames() -> void:
	_daily_bubble_styles.clear()
	for i in range(1, 4):
		var tex := _load_any_tex("%smono_bubble_%d.png" % [V2_DIR, i])
		if tex != null:
			var sb := StyleBoxTexture.new()
			sb.texture = tex
			_daily_bubble_styles.append(sb)
	if _daily_bubble_styles.is_empty():
		var paper_tex := _load_any_tex(PAPER_DIR + "B66.png")
		if paper_tex != null:
			var sb := StyleBoxTexture.new()
			sb.texture = paper_tex
			_daily_bubble_styles.append(sb)


func _build_psd_stage_and_dialogue() -> void:
	_stage_canvas = _PsdStageCanvas.new()
	_stage_canvas.owner_overlay = self
	_stage_canvas.name = "B3PsdStageCanvas"
	_stage_canvas.position = Vector2.ZERO
	_stage_canvas.size = SCREEN_SIZE
	_stage_canvas.mouse_filter = MOUSE_FILTER_STOP
	add_child(_stage_canvas)

	# 主角 Galgame 对话框（非阻塞点击，纯靠原画气泡与荆南圆体传达状态）
	_dialogue_root = Control.new()
	_dialogue_root.name = "ProtagonistDialogueBox"
	_dialogue_root.position = Vector2.ZERO
	_dialogue_root.size = SCREEN_SIZE
	_dialogue_root.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_dialogue_root)

	_dialogue_portrait = TextureRect.new()
	_dialogue_portrait.name = "ProtagonistPortrait"
	_dialogue_portrait.position = Vector2(18.0, 188.0)
	_dialogue_portrait.size = Vector2(90.0, 112.0)
	_dialogue_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dialogue_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_dialogue_portrait.mouse_filter = MOUSE_FILTER_IGNORE
	_dialogue_portrait.texture = _load_any_tex("res://assets/b1/34.png")
	_dialogue_root.add_child(_dialogue_portrait)

	_dialogue_bubble = Panel.new()
	_dialogue_bubble.name = "GalgameBubble"
	_dialogue_bubble.position = DAILY_BUBBLE_RECT.position
	_dialogue_bubble.size = DAILY_BUBBLE_RECT.size
	_dialogue_bubble.mouse_filter = MOUSE_FILTER_IGNORE
	if not _daily_bubble_styles.is_empty():
		_dialogue_bubble.add_theme_stylebox_override("panel", _daily_bubble_styles[0])
	_dialogue_root.add_child(_dialogue_bubble)

	_dialogue_speaker_label = Label.new()
	_dialogue_speaker_label.name = "SpeakerLabel"
	_dialogue_speaker_label.position = DAILY_TEXT_RECT.position - DAILY_BUBBLE_RECT.position
	_dialogue_speaker_label.size = Vector2(148.0, 17.0)
	_dialogue_speaker_label.mouse_filter = MOUSE_FILTER_IGNORE
	_dialogue_speaker_label.add_theme_font_size_override("font_size", 14)
	_dialogue_speaker_label.add_theme_color_override("font_color", Color("#f2d99b"))
	_dialogue_speaker_label.text = "主角"
	_dialogue_bubble.add_child(_dialogue_speaker_label)

	_dialogue_body_label = Label.new()
	_dialogue_body_label.name = "DialogueBodyLabel"
	_dialogue_body_label.position = _dialogue_speaker_label.position + Vector2(0.0, 19.0)
	_dialogue_body_label.size = DAILY_TEXT_RECT.size - Vector2(0.0, 19.0)
	_dialogue_body_label.mouse_filter = MOUSE_FILTER_IGNORE
	_dialogue_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_body_label.add_theme_font_size_override("font_size", 16)
	_dialogue_body_label.add_theme_color_override("font_color", Color("#f5eddb"))
	_dialogue_bubble.add_child(_dialogue_body_label)

	# 仅开发/制作模式显示的时间轴制作器按钮
	_dev_editor_btn = Button.new()
	_dev_editor_btn.name = "Level3TimelineEditorButton"
	_dev_editor_btn.text = "时间轴制作器 (F3)"
	_dev_editor_btn.position = Vector2(16.0, 14.0)
	_dev_editor_btn.size = Vector2(168.0, 32.0)
	_dev_editor_btn.focus_mode = Control.FOCUS_NONE
	_dev_editor_btn.add_theme_font_size_override("font_size", 14)
	_dev_editor_btn.pressed.connect(func() -> void:
		_play_ui_click()
		toggle_timeline_editor()
	)
	_dev_editor_btn.visible = false
	add_child(_dev_editor_btn)


func start_session(chart_data: Variant = null, audio_stream: AudioStream = null) -> void:
	_ensure_initialized()
	_reset_exit_fade()
	_stop_dialogue_type_sfx()
	_session_active = false
	_current_turn_index = -1
	_completed_in_turn = 0
	_protagonist_next_demo_step = 0
	_turn_locked_early = false
	_total_player_steps = 0
	_player_completed_steps = 0
	_auto_filled_steps = 0
	_session_progress = 0.0
	_reset_session_timing()
	_anim_clock = 0.0
	_mobius_frame_step = 0
	_hop_step_total = 0
	_dragging_sofa = false
	_fired_cue_ids.clear()
	_active_dialogue_text = ""

	var parsed := _extract_chart_info(chart_data)
	_bpm = float(parsed.get("bpm", 120.0))
	if not is_finite(_bpm) or _bpm <= 0.0:
		_bpm = 120.0
	_audio_offset_sec = float(parsed.get("audio_offset_sec", 0.0))
	_bgm_path = str(parsed.get("bgm_path", DEFAULT_BGM_PATH))
	if _bgm_path.is_empty():
		_bgm_path = DEFAULT_BGM_PATH
	var chart_dur: float = float(parsed.get("duration_sec", 0.0))

	var resolved_stream: AudioStream = audio_stream
	if resolved_stream == null and not _bgm_path.is_empty():
		resolved_stream = AudioClockScript.load_audio_from_any_path(_bgm_path)

	if resolved_stream != null and is_finite(resolved_stream.get_length()) and resolved_stream.get_length() > 0.0:
		_audio_clock.setup_stream(resolved_stream, _audio_offset_sec)
		_total_duration_sec = resolved_stream.get_length()
	else:
		_total_duration_sec = chart_dur if is_finite(chart_dur) and chart_dur > 0.0 else 48.0
		_audio_clock.setup("", _total_duration_sec, _audio_offset_sec)

	_turns = _build_turns(parsed.get("home_turns", []), _bpm, _total_duration_sec)
	_dialogue_cues = _parse_dialogue_cues(parsed.get("dialogue_cues", []))
	_timeline_cues = _parse_timeline_cues(parsed.get("timeline_cues", []))

	for turn: Dictionary in _turns:
		if str(turn.get("actor", "protagonist")) == "player":
			_total_player_steps += int(turn.get("steps", 3))

	if _dev_editor_btn != null:
		_dev_editor_btn.visible = _is_developer_mode()

	_dialogue_root.hide()
	_apply_dialogue_scene({})
	show()
	_session_active = true
	set_process(true)
	_audio_clock.start()
	_dialogue_start_sec = maxf(0.0, -_audio_offset_sec) + AudioServer.get_output_latency()
	if _stage_canvas != null:
		_stage_canvas.queue_redraw()


func _reset_session_timing() -> void:
	_session_elapsed_fallback = 0.0
	_waiting_final_dialogue = false
	_final_dialogue_wait_timer = 0.0
	_final_dialogue_hold_timer = 0.0


func _reset_exit_fade() -> void:
	if _exit_tween != null:
		_exit_tween.kill()
		_exit_tween = null
	modulate.a = 1.0


func stop_session() -> void:
	_reset_exit_fade()
	_stop_dialogue_type_sfx()
	_session_active = false
	_reset_session_timing()
	_editor_playing = false
	if _audio_clock != null:
		_audio_clock.stop_and_reset()
	set_process(false)
	close_timeline_editor()
	_apply_dialogue_scene({})
	hide()


func _input(event: InputEvent) -> void:
	if not visible or _exit_tween != null:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_F3 and _is_developer_mode():
			toggle_timeline_editor()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_anim_clock += delta
	var final_line_revealed := _active_dialogue_text.is_empty() or int(_dialogue_visible_chars) >= _active_dialogue_text.length()
	_update_dialogue_bubble_anim(delta)

	if _editor_panel != null and _editor_panel.visible:
		_process_editor_playback(delta)
		return

	if not _session_active:
		return

	_session_elapsed_fallback += delta
	if _waiting_final_dialogue:
		_final_dialogue_wait_timer += delta
		if final_line_revealed:
			_final_dialogue_hold_timer += delta
		var line_done := _final_dialogue_hold_timer >= FINAL_LINE_HOLD_SEC or _final_dialogue_wait_timer >= FINAL_LINE_TIMEOUT_SEC
		if line_done and _audio_clock.get_song_time_sec() >= _total_duration_sec:
			_finish_session_now()
		return

	var song_time := maxf(_audio_clock.get_song_time_sec(), _session_elapsed_fallback)
	_session_progress = clampf(song_time / maxf(0.01, _total_duration_sec), 0.0, 1.0)
	var target_idx := _find_turn_index_at(song_time)
	while target_idx > _current_turn_index:
		_resolve_previous_turn_before_handoff()
		_enter_turn(_current_turn_index + 1, _current_turn_index + 1 == target_idx and song_time < _total_duration_sec)

	var final_turn_done := _turns.is_empty()
	if _current_turn_index >= 0 and _current_turn_index < _turns.size():
		var turn: Dictionary = _turns[_current_turn_index]
		var start_t: float = float(turn.get("start_sec", 0.0))
		var end_t: float = float(turn.get("end_sec", _total_duration_sec))
		var span: float = maxf(0.05, end_t - start_t)
		var local_t: float = clampf(song_time - start_t, 0.0, span)
		if not _is_player_turn():
			_update_protagonist_demo(local_t, span)
		if _current_turn_index >= _turns.size() - 1:
			var player_done := _is_player_turn() and _completed_in_turn >= _current_turn_steps
			final_turn_done = song_time >= end_t or player_done

	_process_timeline_cues(song_time)
	if _audio_clock.get_song_time_sec() > _dialogue_start_sec or not _audio_clock.is_playing():
		if final_turn_done:
			_begin_final_dialogue()
		else:
			_sync_dialogue_at_time(song_time, _dialogue_cues)

	if _stage_canvas != null:
		_stage_canvas.queue_redraw()


func _on_track_finished() -> void:
	if _editor_panel != null and _editor_panel.visible:
		_editor_playing = false
		if _editor_play_btn != null:
			_editor_play_btn.text = "播放音乐"


# ==============================================================================
# 回合与交互逻辑（无任何自制 UI，仅驱动 PSD 图层与对白）
# ==============================================================================

func _normalize_mode(raw: String) -> String:
	var m := raw.strip_edges().to_lower()
	match m:
		"mobius", "click":
			return "click"
		"sofa_corner", "drag":
			return "drag"
		"hopscotch", "hop":
			return "hop"
		_:
			return "click"


func _enter_turn(turn_index: int, _play_handoff_cue: bool) -> void:
	if turn_index < 0 or turn_index >= _turns.size():
		return
	_current_turn_index = turn_index
	var turn: Dictionary = _turns[turn_index]
	var actor: String = str(turn.get("actor", "protagonist"))
	_current_turn_steps = clampi(int(turn.get("steps", 3)), 1, 3)
	_completed_in_turn = 0
	_protagonist_next_demo_step = 0
	_turn_locked_early = false
	_dragging_sofa = false
	_active_mode = _normalize_mode(str(turn.get("mode", "click")))

	if _stage_canvas != null:
		_stage_canvas.queue_redraw()


func _resolve_previous_turn_before_handoff() -> void:
	if _current_turn_index < 0 or _current_turn_index >= _turns.size():
		return
	var prev_turn: Dictionary = _turns[_current_turn_index]
	if str(prev_turn.get("actor", "protagonist")) != "player":
		return
	var remaining := _current_turn_steps - _completed_in_turn
	if remaining > 0:
		_auto_filled_steps += remaining
		_completed_in_turn = _current_turn_steps


func _update_protagonist_demo(local_t: float, span: float) -> void:
	if _protagonist_next_demo_step >= _current_turn_steps:
		return
	var step_fraction := (float(_protagonist_next_demo_step) + 0.55) / float(_current_turn_steps + 0.5)
	if local_t >= span * step_fraction:
		_completed_in_turn = _protagonist_next_demo_step + 1
		_protagonist_next_demo_step += 1
		_advance_mode_visual_step()


func _advance_mode_visual_step() -> void:
	if _active_mode == "click":
		_mobius_frame_step += 1
	elif _active_mode == "hop":
		_hop_step_total += 1


func _handle_stage_input(event: InputEvent) -> void:
	if not _session_active or _waiting_final_dialogue or _turn_locked_early:
		return
	if _editor_panel != null and _editor_panel.visible:
		return
	if not _is_player_turn():
		return

	if _active_mode == "drag":
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb := event as InputEventMouseButton
			if mb.pressed:
				_play_ui_click()
				_dragging_sofa = true
				_drag_start_pos = mb.position
				_drag_current_pos = mb.position
			elif _dragging_sofa:
				_dragging_sofa = false
				_complete_player_step()
			accept_event()
		elif event is InputEventMouseMotion and _dragging_sofa:
			_drag_current_pos = (event as InputEventMouseMotion).position
			if _drag_current_pos.distance_to(_drag_start_pos) >= 56.0:
				_drag_start_pos = _drag_current_pos
				_complete_player_step()
			accept_event()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_play_ui_click()
			_complete_player_step()
			accept_event()


func _complete_player_step() -> void:
	if _completed_in_turn >= _current_turn_steps:
		return
	_completed_in_turn += 1
	_player_completed_steps += 1
	_advance_mode_visual_step()
	if _completed_in_turn >= _current_turn_steps:
		_turn_locked_early = true
		_dragging_sofa = false
	if _stage_canvas != null:
		_stage_canvas.queue_redraw()


func _process_timeline_cues(song_time: float) -> void:
	for i in range(_timeline_cues.size()):
		var cue: Dictionary = _timeline_cues[i]
		var cid := str(cue.get("id", "cue_%d" % i))
		if _fired_cue_ids.has(cid):
			continue
		if song_time >= float(cue.get("time_sec", 0.0)):
			_fired_cue_ids[cid] = true


func _finish_session_now() -> void:
	if not _session_active:
		return
	_stop_dialogue_type_sfx()
	_session_active = false
	_reset_session_timing()
	set_process(false)
	_audio_clock.stop_and_reset()

	if _current_turn_index >= 0 and _current_turn_index < _turns.size():
		var last_turn: Dictionary = _turns[_current_turn_index]
		if str(last_turn.get("actor", "protagonist")) == "player":
			var remaining := _current_turn_steps - _completed_in_turn
			if remaining > 0:
				_auto_filled_steps += remaining
				_completed_in_turn = _current_turn_steps

	var accuracy: float = float(_player_completed_steps) / float(_total_player_steps) if _total_player_steps > 0 else 1.0
	var result := {
		"completed_steps": _player_completed_steps,
		"total_steps": _total_player_steps,
		"auto_filled_steps": _auto_filled_steps,
		"accuracy": clampf(accuracy, 0.0, 1.0),
		"duration_sec": _total_duration_sec,
		"turns_count": _turns.size(),
	}
	_exit_tween = create_tween()
	_exit_tween.tween_property(self, "modulate:a", 0.0, 0.24)
	_exit_tween.tween_callback(func() -> void:
		_exit_tween = null
		_apply_dialogue_scene({})
		hide()
		session_finished.emit(result))


# ==============================================================================
# Galgame 对话框更新（主角通过对话框说话）
# ==============================================================================

func _sync_dialogue_at_time(song_time: float, cues: Array[Dictionary]) -> void:
	var matched_cue: Dictionary = {}
	for cue: Dictionary in cues:
		var s := float(cue.get("time_sec", 0.0))
		var d := float(cue.get("duration_sec", 3.0))
		if song_time >= s and song_time <= s + d:
			matched_cue = cue
			break

	_show_dialogue(matched_cue)


func _begin_final_dialogue() -> void:
	_waiting_final_dialogue = true
	_dragging_sofa = false
	var final_cue: Dictionary = {}
	for i in range(_dialogue_cues.size() - 1, -1, -1):
		var cue: Dictionary = _dialogue_cues[i]
		if not str(cue.text).strip_edges().is_empty():
			final_cue = cue
			break
	_show_dialogue(final_cue)


func _apply_dialogue_scene(cue: Dictionary) -> void:
	var frame := int(cue.get("home_pose", 0))
	if frame != _home_pose_frame:
		_home_pose_frame = frame
		home_pose_requested.emit(frame)
	var show_frame := bool(cue.get("show_bg_frame", true))
	if show_frame != _show_bg_frame:
		_show_bg_frame = show_frame
		_stage_canvas.queue_redraw()
	_dialogue_portrait.visible = not bool(cue.get("dialogue_only", false))


func _show_dialogue(cue: Dictionary) -> void:
	_apply_dialogue_scene(cue)
	var target_speaker := str(cue.get("speaker", "主角"))
	var target_text := str(cue.text) if not cue.is_empty() else _fallback_dialogue_for_current_turn()
	var fallback_portrait := "res://assets/b1/36.png" if _is_player_turn() and cue.is_empty() else "res://assets/b1/34.png"
	var target_portrait := str(cue.get("portrait_path", fallback_portrait))
	if _dialogue_speaker_label != null:
		_dialogue_speaker_label.text = target_speaker
	if _dialogue_portrait != null and not target_portrait.is_empty():
		var p_tex := _load_any_tex(target_portrait)
		if p_tex != null:
			_dialogue_portrait.texture = p_tex
	if not _dialogue_root.visible:
		_dialogue_root.show()
		if _dialogue_enter_tween != null:
			_dialogue_enter_tween.kill()
		_dialogue_bubble.scale = Vector2(0.96, 0.96)
		_dialogue_enter_tween = create_tween()
		_dialogue_enter_tween.tween_property(_dialogue_bubble, "scale", Vector2.ONE, 0.09)
	if target_text != _active_dialogue_text:
		_stop_dialogue_type_sfx()
		_active_dialogue_text = target_text
		_dialogue_visible_chars = 0.0
		if _dialogue_body_label != null:
			_dialogue_body_label.text = target_text
			_dialogue_body_label.visible_characters = 0
		if not target_text.is_empty():
			_start_dialogue_type_sfx()


func _fallback_dialogue_for_current_turn() -> String:
	var is_player := _is_player_turn()
	match _active_mode:
		"click":
			return "轮到你了，点一点画面让它接起来。" if is_player else "先看我点几下，跟着节奏接上这圈线。"
		"drag":
			return "到你啦，顺着拐角把沙发拖过去试试？" if is_player else "这个转角有点窄，我先试着推过去。"
		"hop":
			return "轮到你了，跟着节拍一步步跳过去。" if is_player else "最后是跳房子，每向前一步都要转弯。"
	return ""


func _update_dialogue_bubble_anim(delta: float) -> void:
	if _dialogue_bubble != null and _daily_bubble_styles.size() >= 3:
		_bubble_anim_time += delta
		var next_idx := int(_bubble_anim_time / 0.28) % 3
		if next_idx != _bubble_frame_idx:
			_bubble_frame_idx = next_idx
			_dialogue_bubble.add_theme_stylebox_override("panel", _daily_bubble_styles[_bubble_frame_idx])
	if _dialogue_body_label != null and not _active_dialogue_text.is_empty():
		var rate := 72.0 if _dialogue_speaker_label.text == "主角" else 36.0
		_dialogue_visible_chars += delta * rate
		if int(_dialogue_visible_chars) >= _active_dialogue_text.length():
			_stop_dialogue_type_sfx()
			_dialogue_body_label.visible_characters = -1
		else:
			_dialogue_body_label.visible_characters = int(_dialogue_visible_chars)


# ==============================================================================
# 纯 PSD 美术渲染（严格使用 assets/b3/* 原画与 PSD 相对坐标）
# ==============================================================================

func _psd_to_screen_rect(psd_bbox: Rect2) -> Rect2:
	return Rect2((psd_bbox.position - PSD_VIEWPORT.position) * PSD_SCALE, psd_bbox.size * PSD_SCALE)


func _draw_psd_stage(canvas: Control) -> void:
	if not _show_bg_frame:
		return
	# 1. 背景：bg_0 / bg_1 / bg_2 三帧沸腾线 + 随进度渐变为青色
	var t := clampf(_session_progress, 0.0, 1.0)
	if _turns.size() > 1 and _current_turn_index >= 0:
		t = maxf(t, float(_current_turn_index) / float(maxi(1, _turns.size() - 1)) * 0.85)
	var bg_idx := int(floor(_anim_clock * 3.5)) % B3_BG_FRAMES.size()
	var bg_frame := B3_BG_FRAMES[bg_idx]
	var bg_tex := _load_b3_tex(bg_frame)
	var bg_rect := _psd_to_screen_rect(PSD_BBOXES[bg_frame.get_basename()])
	var bg_tint := Color(0.96, 1.0, 0.96, 1.0).lerp(Color(0.54, 1.18, 1.28, 1.0), t)
	if bg_tex != null:
		canvas.draw_texture_rect(bg_tex, bg_rect, false, bg_tint)

	# 2. 根据当前回合模式仅绘制对应 PSD 原画图层
	match _active_mode:
		"click":
			_draw_psd_click_mode(canvas)
		"drag":
			_draw_psd_drag_mode(canvas)
		"hop":
			_draw_psd_hop_mode(canvas)


func _draw_psd_click_mode(canvas: Control) -> void:
	var key: String
	if _mobius_frame_step < 8:
		key = "click_%d" % clampi(_mobius_frame_step, 0, 7)
	else:
		var loop_idx := int(floor(_anim_clock * 4.5)) % B3_MOBIUS_LOOP_FRAMES.size()
		key = B3_MOBIUS_LOOP_FRAMES[loop_idx].get_basename()
	var tex := _load_b3_tex(key + ".png")
	if tex != null and PSD_BBOXES.has(key):
		canvas.draw_texture_rect(tex, _psd_to_screen_rect(PSD_BBOXES[key]), false, Color.WHITE)


func _draw_psd_drag_mode(canvas: Control) -> void:
	var boil_idx := int(floor(_anim_clock * 3.5)) % B3_DRAG_BORDER_FRAMES.size()
	var border_tex := _load_b3_tex(B3_DRAG_BORDER_FRAMES[boil_idx])
	if border_tex != null:
		canvas.draw_texture_rect(border_tex, _psd_to_screen_rect(PSD_BBOXES["drag_border"]), false, Color.WHITE)
	var hint_tex := _load_b3_tex("drag_layer125.png")
	if hint_tex != null:
		canvas.draw_texture_rect(hint_tex, _psd_to_screen_rect(PSD_BBOXES["drag_layer125"]), false, Color.WHITE)
	var piece_tex := _load_b3_tex("drag_piece.png")
	if piece_tex != null:
		var base_rect := _psd_to_screen_rect(PSD_BBOXES["drag_piece"])
		var step_idx := clampi(_completed_in_turn, 0, 3)
		var offsets: Array[Vector2] = [Vector2.ZERO, Vector2(100.0, 48.0), Vector2(163.0, 177.0), Vector2(155.0, 329.0)]
		var angles: Array[float] = [0.0, 0.28, 1.05, 1.54]
		var center := base_rect.get_center() + offsets[step_idx] * PSD_SCALE
		canvas.draw_set_transform(center, angles[step_idx], Vector2.ONE)
		canvas.draw_texture_rect(piece_tex, Rect2(-base_rect.size * 0.5, base_rect.size), false, Color.WHITE)
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_psd_hop_mode(canvas: Control) -> void:
	var header_name := "hop_layer117_a.png" if int(floor(_anim_clock * 2.5)) % 2 == 0 else "hop_layer117_b.png"
	var header_tex := _load_b3_tex(header_name)
	if header_tex != null:
		canvas.draw_texture_rect(header_tex, _psd_to_screen_rect(PSD_BBOXES[header_name.get_basename()]), false, Color.WHITE)
	var grid_tex := _load_b3_tex("hop_grid.png")
	if grid_tex != null:
		canvas.draw_texture_rect(grid_tex, _psd_to_screen_rect(PSD_BBOXES["hop_grid"]), false, Color.WHITE)
	var turn_tex := _load_b3_tex("hop_turn.png")
	if turn_tex != null:
		canvas.draw_texture_rect(turn_tex, _psd_to_screen_rect(PSD_BBOXES["hop_turn"]), false, Color.WHITE)
	var guide_tex := _load_b3_tex("hop_guide.png")
	if guide_tex != null:
		canvas.draw_texture_rect(guide_tex, _psd_to_screen_rect(PSD_BBOXES["hop_guide"]), false, Color.WHITE)
	var pawn_tex := _load_b3_tex("hop_forward.png")
	if pawn_tex != null:
		var base_rect := _psd_to_screen_rect(PSD_BBOXES["hop_forward"])
		var step_frac := float(_completed_in_turn) / float(maxi(1, _current_turn_steps))
		var hop_offset := Vector2(-step_frac * 443.0, sin(step_frac * PI) * -52.0 - absf(sin(_anim_clock * 5.0)) * 15.0) * PSD_SCALE
		canvas.draw_texture_rect(pawn_tex, Rect2(base_rect.position + hop_offset, base_rect.size), false, Color.WHITE)


# ==============================================================================
# 关卡 3 时间轴制作器（同步 level3_bgm.mp3，编辑回合/主角对话/节拍触发器）
# ==============================================================================

func toggle_timeline_editor() -> void:
	if _editor_panel != null and _editor_panel.visible:
		close_timeline_editor()
	else:
		open_timeline_editor()


func open_timeline_editor() -> void:
	_ensure_initialized()
	_ensure_editor_ui()
	_editor_turns = _turns.duplicate(true)
	_editor_dialogues = _dialogue_cues.duplicate(true)
	_editor_cues = _timeline_cues.duplicate(true)
	_editor_duration_sec = maxf(10.0, _total_duration_sec)
	_editor_playhead_sec = 0.0
	_editor_playing = false
	_editor_sel_track = 0 if not _editor_turns.is_empty() else -1
	_editor_sel_idx = 0 if not _editor_turns.is_empty() else -1
	if _audio_clock != null:
		_audio_clock.stop_and_reset()
	if _editor_play_btn != null:
		_editor_play_btn.text = "播放音乐"
	_editor_panel.visible = true
	move_child(_editor_panel, get_child_count() - 1)
	_preview_stage_at_playhead(_editor_playhead_sec)
	_sync_editor_inspector()
	_refresh_editor_canvas()


func close_timeline_editor() -> void:
	_editor_playing = false
	if _editor_play_btn != null:
		_editor_play_btn.text = "播放音乐"
	if _editor_panel != null and _editor_panel.visible:
		_editor_panel.hide()
		if _session_active:
			_sync_dialogue_at_time(_session_elapsed_fallback, _dialogue_cues)


func _ensure_editor_ui() -> void:
	if _editor_panel != null:
		return
	_editor_panel = PanelContainer.new()
	_editor_panel.name = "Level3TimelineEditorPanel"
	_editor_panel.position = Vector2(20.0, 306.0)
	_editor_panel.size = Vector2(1000.0, 414.0)
	_editor_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.10, 0.13, 0.96)
	sb.border_color = Color(0.45, 0.82, 0.68, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	_editor_panel.add_theme_stylebox_override("panel", sb)
	_editor_panel.visible = false
	add_child(_editor_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_editor_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	margin.add_child(vbox)

	# 顶部栏
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	vbox.add_child(top)

	var title := Label.new()
	title.text = "第三关时间轴制作器（同步 level3_bgm.mp3）"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color("#9ee8d8"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)

	_editor_play_btn = _make_editor_btn("播放音乐", Color("#2a5f6e"))
	_editor_play_btn.pressed.connect(_on_editor_play_pressed)
	top.add_child(_editor_play_btn)

	_editor_snap_btn = CheckButton.new()
	_editor_snap_btn.text = "吸附0.5s"
	_editor_snap_btn.button_pressed = _editor_snap_enabled
	_editor_snap_btn.add_theme_font_size_override("font_size", 13)
	_editor_snap_btn.toggled.connect(func(v: bool) -> void:
		_play_ui_click()
		_editor_snap_enabled = v
	)
	top.add_child(_editor_snap_btn)

	var del_btn := _make_editor_btn("删除选中", Color("#6b3333"))
	del_btn.pressed.connect(_on_editor_delete_selected)
	top.add_child(del_btn)

	var save_user_btn := _make_editor_btn("保存预览", Color("#1e6b4d"))
	save_user_btn.pressed.connect(_on_editor_save.bind(false))
	top.add_child(save_user_btn)

	var save_res_btn := _make_editor_btn("写入工程JSON", Color("#29587a"))
	save_res_btn.pressed.connect(_on_editor_save.bind(true))
	top.add_child(save_res_btn)

	var apply_btn := _make_editor_btn("应用试玩", Color("#5f5222"))
	apply_btn.pressed.connect(_on_editor_apply_and_play)
	top.add_child(apply_btn)

	var close_btn := _make_editor_btn("关闭", Color("#3c434f"))
	close_btn.pressed.connect(close_timeline_editor)
	top.add_child(close_btn)

	# 三轨可视化时间轴
	_editor_canvas = _Level3TimelineCanvas.new()
	_editor_canvas.owner_overlay = self
	_editor_canvas.custom_minimum_size = Vector2(968.0, 186.0)
	_editor_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(_editor_canvas)

	# 选中项编辑区
	_prop_turn_box = HBoxContainer.new()
	_prop_turn_box.add_theme_constant_override("separation", 8)
	_prop_turn_box.visible = false
	vbox.add_child(_prop_turn_box)

	var t_lbl := Label.new()
	t_lbl.text = "回合属性："
	t_lbl.add_theme_font_size_override("font_size", 14)
	_prop_turn_box.add_child(t_lbl)

	_prop_actor_btn = _make_editor_btn("切换：主角/玩家", Color("#335a50"))
	_prop_actor_btn.pressed.connect(_on_toggle_turn_actor)
	_prop_turn_box.add_child(_prop_actor_btn)

	_prop_mode_btn = _make_editor_btn("模式：点击", Color("#2e4b66"))
	_prop_mode_btn.pressed.connect(_on_cycle_turn_mode)
	_prop_turn_box.add_child(_prop_mode_btn)

	_prop_steps_btn = _make_editor_btn("步数：3", Color("#4a4a32"))
	_prop_steps_btn.pressed.connect(_on_cycle_turn_steps)
	_prop_turn_box.add_child(_prop_steps_btn)

	# 对话属性区
	_prop_dlg_box = VBoxContainer.new()
	_prop_dlg_box.add_theme_constant_override("separation", 6)
	_prop_dlg_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_prop_dlg_box.visible = false
	vbox.add_child(_prop_dlg_box)

	var scene_row := HBoxContainer.new()
	scene_row.add_theme_constant_override("separation", 12)
	_prop_dlg_box.add_child(scene_row)

	var pose_label := Label.new()
	pose_label.text = "值班室主页面姿势"
	scene_row.add_child(pose_label)
	_prop_home_pose = OptionButton.new()
	for frame: int in HOME_POSE_LABELS:
		_prop_home_pose.add_item(HOME_POSE_LABELS[frame], frame)
	_prop_home_pose.item_selected.connect(func(index: int) -> void:
		_on_editor_dialogue_option_changed(_prop_home_pose.get_item_id(index), "home_pose"))
	scene_row.add_child(_prop_home_pose)

	_prop_bg_frame = CheckBox.new()
	_prop_bg_frame.text = "显示第三关背景框"
	_prop_bg_frame.toggled.connect(_on_editor_dialogue_option_changed.bind("show_bg_frame"))
	scene_row.add_child(_prop_bg_frame)

	_prop_dialogue_only = CheckBox.new()
	_prop_dialogue_only.text = "隐藏主角立绘，仅显示对话框"
	_prop_dialogue_only.toggled.connect(_on_editor_dialogue_option_changed.bind("dialogue_only"))
	scene_row.add_child(_prop_dialogue_only)

	var dlg_row := HBoxContainer.new()
	dlg_row.add_theme_constant_override("separation", 10)
	dlg_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_prop_dlg_box.add_child(dlg_row)

	_prop_portrait_preview = TextureRect.new()
	_prop_portrait_preview.custom_minimum_size = Vector2(74.0, 112.0)
	_prop_portrait_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_prop_portrait_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	dlg_row.add_child(_prop_portrait_preview)

	var p_scroll := ScrollContainer.new()
	p_scroll.custom_minimum_size = Vector2(360.0, 112.0)
	dlg_row.add_child(p_scroll)

	var p_grid := GridContainer.new()
	p_grid.columns = 6
	p_grid.add_theme_constant_override("h_separation", 4)
	p_grid.add_theme_constant_override("v_separation", 4)
	p_scroll.add_child(p_grid)

	_prop_portrait_buttons.clear()
	for opt: Dictionary in PORTRAIT_OPTIONS:
		var p_path := str(opt.get("path", ""))
		var p_btn := Button.new()
		p_btn.custom_minimum_size = Vector2(52.0, 52.0)
		p_btn.tooltip_text = str(opt.get("label", ""))
		p_btn.focus_mode = Control.FOCUS_NONE
		var p_tex := _load_any_tex(p_path)
		if p_tex != null:
			p_btn.icon = p_tex
			p_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			p_btn.expand_icon = true
		p_btn.set_meta("portrait_path", p_path)
		p_btn.pressed.connect(_play_ui_click)
		p_btn.pressed.connect(_on_editor_portrait_picked.bind(p_path))
		p_grid.add_child(p_btn)
		_prop_portrait_buttons.append(p_btn)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 4)
	dlg_row.add_child(text_col)

	var sp_row := HBoxContainer.new()
	sp_row.add_theme_constant_override("separation", 6)
	text_col.add_child(sp_row)

	var sp_lbl := Label.new()
	sp_lbl.text = "说话人："
	sp_lbl.add_theme_font_size_override("font_size", 13)
	sp_row.add_child(sp_lbl)

	_prop_speaker_edit = LineEdit.new()
	_prop_speaker_edit.custom_minimum_size = Vector2(140.0, 28.0)
	_prop_speaker_edit.text_changed.connect(_on_editor_speaker_changed)
	sp_row.add_child(_prop_speaker_edit)

	_prop_dlg_text_edit = TextEdit.new()
	_prop_dlg_text_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_prop_dlg_text_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_prop_dlg_text_edit.text_changed.connect(_on_editor_dlg_text_changed)
	text_col.add_child(_prop_dlg_text_edit)

	# 触发器属性区
	_prop_cue_box = HBoxContainer.new()
	_prop_cue_box.add_theme_constant_override("separation", 8)
	_prop_cue_box.visible = false
	vbox.add_child(_prop_cue_box)

	var c_lbl := Label.new()
	c_lbl.text = "节拍/触发器属性："
	c_lbl.add_theme_font_size_override("font_size", 14)
	_prop_cue_box.add_child(c_lbl)

	_prop_cue_type_btn = _make_editor_btn("类型：音效", Color("#3a4b63"))
	_prop_cue_type_btn.pressed.connect(_on_cycle_cue_type)
	_prop_cue_box.add_child(_prop_cue_type_btn)

	_prop_cue_sfx_btn = _make_editor_btn("音效：ui_click_soft", Color("#36594f"))
	_prop_cue_sfx_btn.pressed.connect(_on_cycle_cue_sfx)
	_prop_cue_box.add_child(_prop_cue_sfx_btn)

	_editor_status_label = Label.new()
	_editor_status_label.text = "点击三轨空白处添加回合/对白/触发器，拖拽移动或调整长度。"
	_editor_status_label.add_theme_font_size_override("font_size", 13)
	_editor_status_label.add_theme_color_override("font_color", Color("#e8d89e"))
	vbox.add_child(_editor_status_label)


func _make_editor_btn(caption: String, bg_col: Color) -> Button:
	var btn := Button.new()
	btn.text = caption
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 13)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = bg_col.lightened(0.32)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	btn.add_theme_stylebox_override("normal", sb)
	btn.pressed.connect(_play_ui_click)
	return btn


func _process_editor_playback(_delta: float) -> void:
	if not _editor_playing or _audio_clock == null:
		return
	_editor_playhead_sec = _audio_clock.get_song_time_sec()
	if _editor_playhead_sec >= _editor_duration_sec:
		_editor_playing = false
		_audio_clock.stop_and_reset()
		if _editor_play_btn != null:
			_editor_play_btn.text = "播放音乐"
	_preview_stage_at_playhead(_editor_playhead_sec)
	_refresh_editor_canvas()


func _preview_stage_at_playhead(t_sec: float) -> void:
	_session_progress = clampf(t_sec / maxf(0.01, _editor_duration_sec), 0.0, 1.0)
	for turn: Dictionary in _editor_turns:
		var s := float(turn.get("start_sec", 0.0))
		var e := float(turn.get("end_sec", _editor_duration_sec))
		if t_sec >= s and t_sec < e:
			_active_mode = _normalize_mode(str(turn.get("mode", "click")))
			break
	_sync_dialogue_at_time(t_sec, _editor_dialogues)
	if _stage_canvas != null:
		_stage_canvas.queue_redraw()


func _on_editor_play_pressed() -> void:
	_editor_playing = not _editor_playing
	if _editor_playing:
		_audio_clock.start(_editor_playhead_sec)
		_editor_play_btn.text = "暂停音乐"
	else:
		_audio_clock.set_paused(true)
		_editor_play_btn.text = "播放音乐"


func _on_editor_add_item(track: int, at_sec: float) -> void:
	var t := snappedf(at_sec, 0.5) if _editor_snap_enabled else at_sec
	t = clampf(t, 0.0, maxf(0.0, _editor_duration_sec - 0.5))
	if track == 0:
		var item := {
			"id": "turn_%d" % (_editor_turns.size() + 1),
			"start_sec": t,
			"end_sec": minf(_editor_duration_sec, t + 4.0),
			"actor": "player" if _editor_turns.size() % 2 == 1 else "protagonist",
			"mode": MODES[_editor_turns.size() % MODES.size()],
			"steps": 3,
		}
		_editor_turns.append(item)
		_editor_turns.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["start_sec"]) < float(b["start_sec"]))
		_editor_sel_track = 0
		_editor_sel_idx = _editor_turns.find(item)
	elif track == 1:
		var dlg := {
			"id": "dlg_%d" % (_editor_dialogues.size() + 1),
			"time_sec": t,
			"duration_sec": 3.5,
			"speaker": "主角",
			"portrait_path": "res://assets/b1/34.png",
			"home_pose": 0,
			"show_bg_frame": true,
			"dialogue_only": false,
			"text": "跟着节拍来吧。",
		}
		_editor_dialogues.append(dlg)
		_editor_dialogues.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["time_sec"]) < float(b["time_sec"]))
		_editor_sel_track = 1
		_editor_sel_idx = _editor_dialogues.find(dlg)
	elif track == 2:
		var cue := {
			"id": "cue_%d" % (_editor_cues.size() + 1),
			"time_sec": t,
			"type": "sfx",
			"sfx": "ui_click_soft",
			"text": "节拍提示",
		}
		_editor_cues.append(cue)
		_editor_cues.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["time_sec"]) < float(b["time_sec"]))
		_editor_sel_track = 2
		_editor_sel_idx = _editor_cues.find(cue)
	_sync_editor_inspector()
	_refresh_editor_canvas()


func _on_editor_delete_selected() -> void:
	if _editor_sel_track == 0 and _editor_sel_idx >= 0 and _editor_sel_idx < _editor_turns.size():
		_editor_turns.remove_at(_editor_sel_idx)
		_editor_sel_idx = mini(_editor_sel_idx, _editor_turns.size() - 1)
	elif _editor_sel_track == 1 and _editor_sel_idx >= 0 and _editor_sel_idx < _editor_dialogues.size():
		_editor_dialogues.remove_at(_editor_sel_idx)
		_editor_sel_idx = mini(_editor_sel_idx, _editor_dialogues.size() - 1)
	elif _editor_sel_track == 2 and _editor_sel_idx >= 0 and _editor_sel_idx < _editor_cues.size():
		_editor_cues.remove_at(_editor_sel_idx)
		_editor_sel_idx = mini(_editor_sel_idx, _editor_cues.size() - 1)
	_sync_editor_inspector()
	_refresh_editor_canvas()


func _on_toggle_turn_actor() -> void:
	if _editor_sel_track != 0 or _editor_sel_idx < 0 or _editor_sel_idx >= _editor_turns.size():
		return
	var cur := str(_editor_turns[_editor_sel_idx].get("actor", "protagonist"))
	_editor_turns[_editor_sel_idx]["actor"] = "player" if cur == "protagonist" else "protagonist"
	_sync_editor_inspector()
	_refresh_editor_canvas()


func _on_cycle_turn_mode() -> void:
	if _editor_sel_track != 0 or _editor_sel_idx < 0 or _editor_sel_idx >= _editor_turns.size():
		return
	var cur := _normalize_mode(str(_editor_turns[_editor_sel_idx].get("mode", "click")))
	var next_idx := (MODES.find(cur) + 1) % MODES.size()
	_editor_turns[_editor_sel_idx]["mode"] = MODES[next_idx]
	_sync_editor_inspector()
	_refresh_editor_canvas()


func _on_cycle_turn_steps() -> void:
	if _editor_sel_track != 0 or _editor_sel_idx < 0 or _editor_sel_idx >= _editor_turns.size():
		return
	var cur := clampi(int(_editor_turns[_editor_sel_idx].get("steps", 3)), 1, 3)
	_editor_turns[_editor_sel_idx]["steps"] = (cur % 3) + 1
	_sync_editor_inspector()
	_refresh_editor_canvas()


func _on_editor_dialogue_option_changed(value: Variant, key: String) -> void:
	if _editor_sel_track != 1 or _editor_sel_idx < 0 or _editor_sel_idx >= _editor_dialogues.size():
		return
	_editor_dialogues[_editor_sel_idx][key] = value
	_sync_editor_inspector()


func _on_editor_portrait_picked(p_path: String) -> void:
	if _editor_sel_track != 1 or _editor_sel_idx < 0 or _editor_sel_idx >= _editor_dialogues.size():
		return
	_editor_dialogues[_editor_sel_idx]["portrait_path"] = p_path
	_sync_editor_inspector()
	_refresh_editor_canvas()


func _on_editor_speaker_changed(new_text: String) -> void:
	if _editor_sel_track != 1 or _editor_sel_idx < 0 or _editor_sel_idx >= _editor_dialogues.size():
		return
	_editor_dialogues[_editor_sel_idx]["speaker"] = new_text


func _on_editor_dlg_text_changed() -> void:
	if _editor_sel_track != 1 or _editor_sel_idx < 0 or _editor_sel_idx >= _editor_dialogues.size():
		return
	_editor_dialogues[_editor_sel_idx]["text"] = _prop_dlg_text_edit.text
	_refresh_editor_canvas()


func _on_cycle_cue_type() -> void:
	if _editor_sel_track != 2 or _editor_sel_idx < 0 or _editor_sel_idx >= _editor_cues.size():
		return
	var types := ["sfx", "flash", "beat"]
	var cur := str(_editor_cues[_editor_sel_idx].get("type", "sfx"))
	_editor_cues[_editor_sel_idx]["type"] = types[(types.find(cur) + 1) % types.size()]
	_sync_editor_inspector()
	_refresh_editor_canvas()


func _on_cycle_cue_sfx() -> void:
	if _editor_sel_track != 2 or _editor_sel_idx < 0 or _editor_sel_idx >= _editor_cues.size():
		return
	var sfx_list := ["ui_click_soft", "sfx_result_popup", "sfx_lever_switch", "light_fx", "start"]
	var cur := str(_editor_cues[_editor_sel_idx].get("sfx", "ui_click_soft"))
	_editor_cues[_editor_sel_idx]["sfx"] = sfx_list[(sfx_list.find(cur) + 1) % sfx_list.size()]
	_sync_editor_inspector()


func _build_chart_export_dict() -> Dictionary:
	return {
		"schema_version": 1,
		"level_id": "level_3_duty_room",
		"bgm_path": _bgm_path,
		"audio_offset_sec": _audio_offset_sec,
		"duration_sec": _editor_duration_sec,
		"bpm": _bpm,
		"home_turns": _editor_turns,
		"dialogue_cues": _editor_dialogues,
		"timeline_cues": _editor_cues,
	}


func _on_editor_save(write_to_project: bool) -> void:
	var payload := JSON.stringify(_build_chart_export_dict(), "  ")
	var target_path := RES_CHART_PATH if write_to_project else USER_CHART_PATH
	var f := FileAccess.open(target_path, FileAccess.WRITE)
	if f != null:
		f.store_string(payload + "\n")
		f.close()
		if _editor_status_label != null:
			_editor_status_label.text = "已保存至 %s" % target_path
	else:
		if _editor_status_label != null:
			_editor_status_label.text = "保存失败：%s" % target_path


func _on_editor_apply_and_play() -> void:
	var chart_dict := _build_chart_export_dict()
	close_timeline_editor()
	start_session(chart_dict)


func _sync_editor_inspector() -> void:
	if _prop_turn_box == null:
		return
	_prop_turn_box.visible = (_editor_sel_track == 0 and _editor_sel_idx >= 0 and _editor_sel_idx < _editor_turns.size())
	_prop_dlg_box.visible = (_editor_sel_track == 1 and _editor_sel_idx >= 0 and _editor_sel_idx < _editor_dialogues.size())
	_prop_cue_box.visible = (_editor_sel_track == 2 and _editor_sel_idx >= 0 and _editor_sel_idx < _editor_cues.size())

	if _prop_turn_box.visible:
		var t: Dictionary = _editor_turns[_editor_sel_idx]
		var is_p := str(t.get("actor", "protagonist")) == "player"
		_prop_actor_btn.text = "角色：玩家" if is_p else "角色：主角"
		var m := _normalize_mode(str(t.get("mode", "click")))
		_prop_mode_btn.text = "模式：%s" % str(MODE_NAMES.get(m, m))
		_prop_steps_btn.text = "步数：%d" % int(t.get("steps", 3))
	elif _prop_dlg_box.visible:
		var d: Dictionary = _editor_dialogues[_editor_sel_idx]
		if _prop_speaker_edit.text != str(d.get("speaker", "主角")):
			_prop_speaker_edit.text = str(d.get("speaker", "主角"))
		if _prop_dlg_text_edit.text != str(d.get("text", "")):
			_prop_dlg_text_edit.text = str(d.get("text", ""))
		var p_path := str(d.get("portrait_path", "res://assets/b1/34.png"))
		_prop_portrait_preview.texture = _load_any_tex(p_path)
		_prop_portrait_preview.visible = not bool(d.get("dialogue_only", false))
		_prop_home_pose.select(_prop_home_pose.get_item_index(int(d.get("home_pose", 0))))
		_prop_bg_frame.set_pressed_no_signal(bool(d.get("show_bg_frame", true)))
		_prop_dialogue_only.set_pressed_no_signal(bool(d.get("dialogue_only", false)))
		if not _editor_playing:
			_show_dialogue(d)
	elif _prop_cue_box.visible:
		var c: Dictionary = _editor_cues[_editor_sel_idx]
		_prop_cue_type_btn.text = "类型：%s" % str(c.get("type", "sfx"))
		_prop_cue_sfx_btn.text = "音效：%s" % str(c.get("sfx", "ui_click_soft"))


func _refresh_editor_canvas() -> void:
	if _editor_canvas != null:
		_editor_canvas.queue_redraw()


class _Level3TimelineCanvas extends Control:
	var owner_overlay: HomeTurnMinigameOverlay
	var _drag_mode: String = "" # "scrub" | "move" | "resize"
	var _drag_track: int = -1
	var _drag_idx: int = -1
	var _drag_offset_sec: float = 0.0
	const RULER_H := 26.0
	const TRACK_H := 48.0
	const TRACK_GAP := 4.0
	const PAD_X := 72.0

	func _time_to_x(t_sec: float) -> float:
		var dur := maxf(10.0, owner_overlay._editor_duration_sec) if owner_overlay != null else 48.0
		var w := maxf(60.0, size.x - PAD_X - 14.0)
		return PAD_X + clampf(t_sec / dur, 0.0, 1.0) * w

	func _x_to_time(x_px: float) -> float:
		var dur := maxf(10.0, owner_overlay._editor_duration_sec) if owner_overlay != null else 48.0
		var w := maxf(60.0, size.x - PAD_X - 14.0)
		return clampf((x_px - PAD_X) / w, 0.0, 1.0) * dur

	func _track_y(track_idx: int) -> float:
		return RULER_H + 6.0 + float(track_idx) * (TRACK_H + TRACK_GAP)

	func _item_rect(track_idx: int, start_sec: float, end_sec: float) -> Rect2:
		var x1 := _time_to_x(start_sec)
		var x2 := _time_to_x(end_sec)
		return Rect2(x1, _track_y(track_idx) + 4.0, maxf(18.0, x2 - x1), TRACK_H - 8.0)

	func _gui_input(event: InputEvent) -> void:
		if owner_overlay == null:
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_handle_press(mb.position)
				else:
					_drag_mode = ""
					_drag_idx = -1
				accept_event()
		elif event is InputEventMouseMotion and not _drag_mode.is_empty():
			_handle_drag((event as InputEventMouseMotion).position)
			accept_event()

	func _handle_press(pos: Vector2) -> void:
		if pos.y <= RULER_H:
			_drag_mode = "scrub"
			owner_overlay._editor_playhead_sec = _x_to_time(pos.x)
			owner_overlay._preview_stage_at_playhead(owner_overlay._editor_playhead_sec)
			queue_redraw()
			return
		for track_idx in range(3):
			var ty := _track_y(track_idx)
			if pos.y < ty or pos.y > ty + TRACK_H:
				continue
			var list: Array = owner_overlay._editor_turns if track_idx == 0 else (owner_overlay._editor_dialogues if track_idx == 1 else owner_overlay._editor_cues)
			for i in range(list.size() - 1, -1, -1):
				var item: Dictionary = list[i]
				var s := float(item.get("start_sec", item.get("time_sec", 0.0)))
				var e := float(item.get("end_sec", s + float(item.get("duration_sec", 1.2))))
				var r := _item_rect(track_idx, s, e)
				if r.has_point(pos):
					owner_overlay._editor_sel_track = track_idx
					owner_overlay._editor_sel_idx = i
					owner_overlay._sync_editor_inspector()
					_drag_track = track_idx
					_drag_idx = i
					if track_idx != 2 and pos.x >= r.end.x - 10.0:
						_drag_mode = "resize"
					else:
						_drag_mode = "move"
						_drag_offset_sec = _x_to_time(pos.x) - s
					queue_redraw()
					return
			owner_overlay._on_editor_add_item(track_idx, _x_to_time(pos.x))
			return

	func _handle_drag(pos: Vector2) -> void:
		if _drag_mode == "scrub":
			owner_overlay._editor_playhead_sec = _x_to_time(pos.x)
			owner_overlay._preview_stage_at_playhead(owner_overlay._editor_playhead_sec)
			queue_redraw()
			return
		var list: Array = owner_overlay._editor_turns if _drag_track == 0 else (owner_overlay._editor_dialogues if _drag_track == 1 else owner_overlay._editor_cues)
		if _drag_idx < 0 or _drag_idx >= list.size():
			return
		var item: Dictionary = list[_drag_idx]
		var dur := owner_overlay._editor_duration_sec
		if _drag_mode == "move":
			var new_s := _x_to_time(pos.x) - _drag_offset_sec
			if owner_overlay._editor_snap_enabled:
				new_s = snappedf(new_s, 0.5)
			new_s = clampf(new_s, 0.0, maxf(0.0, dur - 0.5))
			if _drag_track == 0:
				var span := float(item.get("end_sec", new_s + 4.0)) - float(item.get("start_sec", 0.0))
				item["start_sec"] = new_s
				item["end_sec"] = minf(dur, new_s + maxf(0.5, span))
			else:
				item["time_sec"] = new_s
		elif _drag_mode == "resize":
			var new_e := _x_to_time(pos.x)
			if owner_overlay._editor_snap_enabled:
				new_e = snappedf(new_e, 0.5)
			if _drag_track == 0:
				var s := float(item.get("start_sec", 0.0))
				item["end_sec"] = clampf(new_e, s + 0.5, dur)
			elif _drag_track == 1:
				var s := float(item.get("time_sec", 0.0))
				item["duration_sec"] = clampf(new_e - s, 0.5, dur - s)
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.12, 0.15, 0.96), true)
		draw_rect(Rect2(0.0, 0.0, size.x, RULER_H), Color(0.12, 0.17, 0.21, 1.0), true)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.32, 0.45, 0.48, 0.8), false, 1.5)
		if owner_overlay == null:
			return
		var dur := maxf(10.0, owner_overlay._editor_duration_sec)
		var font: Font = owner_overlay._ui_font
		var track_names := ["回合", "对白", "触发"]
		for ti in range(3):
			var ty := _track_y(ti)
			draw_rect(Rect2(4.0, ty, size.x - 8.0, TRACK_H), Color(0.10, 0.15, 0.18, 0.72), true)
			if font != null:
				draw_string(font, Vector2(10.0, ty + 34.0), track_names[ti], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#9ec4be"))

		var t := 0.0
		while t <= dur + 0.001:
			var x := _time_to_x(t)
			var major := int(round(t)) % 4 == 0
			draw_line(Vector2(x, RULER_H - (10.0 if major else 5.0)), Vector2(x, RULER_H), Color("#85b5b0"), 1.5 if major else 1.0)
			if major:
				draw_line(Vector2(x, RULER_H), Vector2(x, size.y), Color(0.25, 0.34, 0.36, 0.3), 1.0)
				if font != null:
					draw_string(font, Vector2(x + 3.0, 16.0), "%ds" % int(round(t)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#cde2de"))
			t += 2.0

		for i in range(owner_overlay._editor_turns.size()):
			var turn: Dictionary = owner_overlay._editor_turns[i]
			var r := _item_rect(0, float(turn.get("start_sec", 0.0)), float(turn.get("end_sec", 4.0)))
			var is_p := str(turn.get("actor", "protagonist")) == "player"
			var sel := (owner_overlay._editor_sel_track == 0 and owner_overlay._editor_sel_idx == i)
			draw_rect(r, Color("#1f5448") if is_p else Color("#4a3a1d"), true)
			draw_rect(r, Color("#74e4b8") if sel else Color("#5e7b78"), false, 2.5 if sel else 1.2)
			if font != null and r.size.x > 26.0:
				var m := owner_overlay._normalize_mode(str(turn.get("mode", "click")))
				var lbl := "%s·%s" % ["玩家" if is_p else "主角", str(MODE_NAMES.get(m, m))]
				draw_string(font, Vector2(r.position.x + 5.0, r.position.y + 30.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 10.0, 12, Color("#f2f6f4"))

		for i in range(owner_overlay._editor_dialogues.size()):
			var dlg: Dictionary = owner_overlay._editor_dialogues[i]
			var s := float(dlg.get("time_sec", 0.0))
			var r := _item_rect(1, s, s + float(dlg.get("duration_sec", 3.0)))
			var sel := (owner_overlay._editor_sel_track == 1 and owner_overlay._editor_sel_idx == i)
			draw_rect(r, Color("#243f59"), true)
			draw_rect(r, Color("#8cd4ff") if sel else Color("#4b6f8a"), false, 2.5 if sel else 1.2)
			if font != null and r.size.x > 24.0:
				draw_string(font, Vector2(r.position.x + 5.0, r.position.y + 30.0), str(dlg.get("text", "")).left(8), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 10.0, 12, Color("#f2f6f4"))

		for i in range(owner_overlay._editor_cues.size()):
			var cue: Dictionary = owner_overlay._editor_cues[i]
			var s := float(cue.get("time_sec", 0.0))
			var r := _item_rect(2, s, s + 0.8)
			var sel := (owner_overlay._editor_sel_track == 2 and owner_overlay._editor_sel_idx == i)
			draw_rect(r, Color("#593a4e"), true)
			draw_rect(r, Color("#f5b8e0") if sel else Color("#8a5d7c"), false, 2.5 if sel else 1.2)

		var px := _time_to_x(owner_overlay._editor_playhead_sec)
		draw_line(Vector2(px, 0.0), Vector2(px, size.y), Color("#f5c451"), 2.0)


# ==============================================================================
# 数据解析与资源加载辅助
# ==============================================================================

func _is_player_turn() -> bool:
	if _current_turn_index < 0 or _current_turn_index >= _turns.size():
		return false
	return str(_turns[_current_turn_index].get("actor", "protagonist")) == "player"


func _find_turn_index_at(song_time: float) -> int:
	for i in range(_turns.size() - 1, -1, -1):
		if song_time >= float(_turns[i].start_sec):
			return i
	return -1


func _extract_chart_info(chart_data: Variant) -> Dictionary:
	var out := {
		"bpm": 120.0,
		"duration_sec": 48.0,
		"audio_offset_sec": 0.0,
		"bgm_path": DEFAULT_BGM_PATH,
		"home_turns": [],
		"dialogue_cues": [],
		"timeline_cues": [],
	}
	if chart_data is Dictionary:
		var d := chart_data as Dictionary
		for k: String in ["bpm", "duration_sec", "audio_offset_sec", "bgm_path", "home_turns", "dialogue_cues", "timeline_cues"]:
			if d.has(k):
				out[k] = d[k]
	elif chart_data is Object:
		var obj := chart_data as Object
		for k: String in ["bpm", "duration_sec", "audio_offset_sec", "bgm_path", "home_turns", "dialogue_cues", "timeline_cues"]:
			if k in obj:
				out[k] = obj.get(k)
	return out


func _build_turns(raw_turns: Variant, bpm: float, total_duration: float) -> Array[Dictionary]:
	var built: Array[Dictionary] = []
	if raw_turns is Array and not (raw_turns as Array).is_empty():
		var arr := raw_turns as Array
		for i in range(arr.size()):
			var item: Variant = arr[i]
			if not item is Dictionary:
				continue
			var d := item as Dictionary
			var start_t := maxf(0.0, float(d.get("start_sec", d.get("time_sec", 0.0))))
			var end_t := float(d.get("end_sec", -1.0))
			var actor_raw := str(d.get("actor", "protagonist")).strip_edges().to_lower()
			var actor := "player" if actor_raw in ["player", "user", "you", "玩家"] else "protagonist"
			var steps := clampi(int(d.get("steps", 3)), 1, 3)
			var mode_raw := _normalize_mode(str(d.get("mode", d.get("game", MODES[(i / 2) % MODES.size()]))))
			built.append({
				"id": str(d.get("id", "turn_%d" % (i + 1))),
				"start_sec": start_t,
				"end_sec": end_t,
				"actor": actor,
				"steps": steps,
				"mode": mode_raw,
			})
		built.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["start_sec"]) < float(b["start_sec"]))
		for i in range(built.size()):
			var next_start := float(built[i + 1]["start_sec"]) if i + 1 < built.size() else total_duration
			if float(built[i]["end_sec"]) <= float(built[i]["start_sec"]):
				built[i]["end_sec"] = maxf(float(built[i]["start_sec"]) + 0.5, next_start)
		if not built.is_empty():
			return built

	var beat_sec := 60.0 / (bpm if is_finite(bpm) and bpm > 0.0 else 120.0)
	var turn_len := beat_sec * 8.0
	var cursor := 0.0
	var idx := 0
	while cursor < total_duration - 0.05:
		var next_t := minf(total_duration, cursor + turn_len)
		built.append({
			"id": "turn_%d" % (idx + 1),
			"start_sec": cursor,
			"end_sec": next_t,
			"actor": "protagonist" if (idx % 2 == 0) else "player",
			"steps": 3,
			"mode": MODES[(idx / 2) % MODES.size()],
		})
		cursor = next_t
		idx += 1
	return built


func _parse_dialogue_cues(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not raw is Array:
		return out
	for i in range((raw as Array).size()):
		var item: Variant = (raw as Array)[i]
		if not item is Dictionary:
			continue
		var d := item as Dictionary
		var frame := int(d.get("home_pose", 0))
		out.append({
			"id": str(d.get("id", "dlg_%d" % (i + 1))),
			"time_sec": maxf(0.0, float(d.get("time_sec", 0.0))),
			"duration_sec": maxf(0.5, float(d.get("duration_sec", 3.2))),
			"speaker": str(d.get("speaker", "主角")),
			"portrait_path": str(d.get("portrait_path", "res://assets/b1/34.png")),
			"home_pose": frame if HOME_POSE_LABELS.has(frame) else 0,
			"show_bg_frame": bool(d.get("show_bg_frame", true)),
			"dialogue_only": bool(d.get("dialogue_only", false)),
			"text": str(d.get("text", "")),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["time_sec"]) < float(b["time_sec"]))
	return out


func _parse_timeline_cues(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not raw is Array:
		return out
	for i in range((raw as Array).size()):
		var item: Variant = (raw as Array)[i]
		if not item is Dictionary:
			continue
		var d := item as Dictionary
		out.append({
			"id": str(d.get("id", "cue_%d" % (i + 1))),
			"time_sec": maxf(0.0, float(d.get("time_sec", 0.0))),
			"type": str(d.get("type", "sfx")),
			"sfx": str(d.get("sfx", "ui_click_soft")),
			"text": str(d.get("text", "")),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["time_sec"]) < float(b["time_sec"]))
	return out


func _load_b3_tex(filename: String) -> Texture2D:
	if _b3_tex_cache.has(filename):
		return _b3_tex_cache[filename] as Texture2D
	var tex := _load_any_tex(B3_ART_DIR + filename)
	_b3_tex_cache[filename] = tex
	return tex


func _load_any_tex(res_path: String) -> Texture2D:
	if res_path.is_empty():
		return null
	if _portrait_cache.has(res_path):
		return _portrait_cache[res_path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = ResourceLoader.load(res_path) as Texture2D
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	_portrait_cache[res_path] = tex
	return tex


func _play_ui_click() -> void:
	Sfx.play(self, "ui_click_soft", false, 1.0, -6.0)


func _start_dialogue_type_sfx() -> void:
	_stop_dialogue_type_sfx()
	_dialogue_type_sfx = Sfx.play(self, "dialogue_type", true, 1.5, -9.0)


func _stop_dialogue_type_sfx() -> void:
	if _dialogue_type_sfx != null:
		Sfx.stop(_dialogue_type_sfx)
	_dialogue_type_sfx = null


func _exit_tree() -> void:
	_stop_dialogue_type_sfx()

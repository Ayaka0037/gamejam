class_name HomeTurnMinigameOverlay
extends Control

## 第三大关（值班室回合小游戏）：纯 PSD 美术呈现 + 主角通过 Galgame 对话框引导 + 可视化时间轴制作器
## 严格遵循字体规范：仅使用 KeinanMaruPopJP.ttf（回退 KeinanPop.ttf -> SumrSans.ttf），严禁 SystemFont。

signal session_finished(result: Dictionary)
signal home_pose_requested(frame: int)

const HOME_POSE_LABELS := {
	0: "沿用值班室姿势",
	20: "开门",
	22: "普通",
	23: "交叉手臂",
	24: "日常",
	25: "站立",
	26: "睡觉",
	30: "伸手接电话",
	31: "接听电话",
}

const AudioClockScript = preload("res://scripts/core/audio_clock.gd")
const ProgressStoreScript = preload("res://scripts/core/progress_store.gd")
const ChartLoaderScript = preload("res://scripts/data/chart_loader.gd")
const Chart = preload("res://scripts/data/chart_data.gd")
const Sfx = preload("res://scripts/core/scene_sfx.gd")

const UI_FONT_PATH := "res://assets/fonts/KeinanMaruPopJP.ttf"
const UI_FONT_FALLBACK_PATH := "res://assets/fonts/KeinanPop.ttf"
const SHOP_FONT_FALLBACK_PATH := "res://assets/fonts/SumrSans.ttf"
const DEFAULT_BGM_PATH := ChartLoaderScript.LEVEL3_BGM_PATH
const CHART_SLOT := 3

const B3_ART_DIR := "res://assets/b3/"
const B3_BG_FRAMES: Array[String] = ["bg_0.png", "bg_1.png", "bg_2.png"]
const B3_DRAG_BORDER_FRAMES: Array[String] = ["drag_border.png", "drag_layer122_a.png", "drag_layer122_b.png"]
const B3_MOBIUS_LOOP_FRAMES: Array[String] = ["click_8.png", "click_loop1.png", "click_loop2.png"]

const DialogueOverlay = preload("res://scripts/duty_room/galgame_dialogue_overlay.gd")
const Layout = preload("res://assets/b3/level3_layout.json")
const SCREEN_SIZE := Vector2(1040.0, 720.0)
const FINAL_LINE_HOLD_SEC := 0.9
const FINAL_LINE_TIMEOUT_SEC := 4.0
const STEP_GAP_SEC := 0.05
const HOP_ROTATION := TAU / 3.0
const HOP_HOME_PSD := Vector2(1975, 1212)
const HOP_FORWARD_PSD := Vector2(1817, 1085)
const HOP_SETTLE_SEC := 0.30
const PHONE_GREEN := Color("#70f081")
const CUE_NAMES := {"sfx": "音效", "flash": "闪烁", "note": "备注", "bg_hide": "隐藏", "bg_show": "出现"}

const MODES: Array[String] = ["hop", "drag", "click"]
const MODE_NAMES := {
	"click": "点击",
	"drag": "拖动",
	"hop": "跳房子",
}

var _ui_font: Font
var _audio_clock: Node
var _stage_canvas: _PsdStageCanvas
var _b3_tex_cache: Dictionary = {}
var _texture_cache: Dictionary = {}
var _psd_bboxes: Dictionary = {}
var _psd_scale: float
var _hop_mask: Sprite2D
var _hop_board: _HopBoard
var _left_dialogue: DialogueOverlay
var _phone_dialogue: DialogueOverlay
var _shown_dialogues := ["", ""]
var _background_visible := true
var _song_time := 0.0
var _hop_started_at := -1.0
var _hop_animation_sec := HOP_SETTLE_SEC

# 仅开发者/制作模式可见的制作器入口
var _dev_editor_btn: Button

# 运行时回合与交互状态
var _initialized: bool = false
var _session_active: bool = false
const ResultTransition = preload("res://scripts/core/result_transition.gd")
var _result_blackout: ResultTransition
var _total_duration_sec: float = 48.0
var _bpm: float = 120.0
var _bgm_path: String = DEFAULT_BGM_PATH
var _audio_offset_sec: float = 0.0
var _chart_start_time_sec: float = 0.0
var _is_chart_preview := false
var _turns: Array[Dictionary] = []
var _chart_turns: Array[Dictionary] = []
var _dialogue_cues: Array[Dictionary] = []
var _timeline_cues: Array[Dictionary] = []
var _next_cue_index := 0
var _current_turn_index: int = -1
var _active_mode: String = "hop"
var _current_turn_steps: int = 3
var _completed_in_turn: int = 0
var _turn_locked_early: bool = false

var _total_player_steps: int = 0
var _player_completed_steps: int = 0
var _auto_filled_steps: int = 0
var _session_progress: float = 0.0
var _waiting_final_dialogue := false
var _final_dialogue_wait_timer := 0.0
var _final_dialogue_hold_timer := 0.0
var _anim_clock: float = 0.0
var _mobius_frame_step: int = 0
var _hop_step_total: int = 0
var _dragging_sofa: bool = false
var _drag_current_pos: Vector2 = Vector2.ZERO
var _drag_start_pos: Vector2 = Vector2.ZERO
var _home_pose_frame := 0

# 时间轴制作器 UI
var _editor_panel: PanelContainer
var _editor_canvas: _Level3TimelineCanvas
var _editor_play_btn: Button
var _editor_delete_btn: Button
var _editor_visual: Dictionary = {}
var _editor_snap_btn: CheckButton
var _editor_status_label: Label
var _editor_turns: Array[Dictionary] = []
var _editor_dialogues: Array[Dictionary] = []
var _editor_cues: Array[Dictionary] = []
var _editor_duration_sec: float = 48.0
var _editor_playhead_sec: float = 0.0
var _editor_playing: bool = false
var _editor_snap_enabled: bool = true
var _editor_sel_track: int = -1 # 0=turn, 1=dialogue, 2=cue, 3=step
var _editor_sel_idx: int = -1

# 制作器属性栏控件
var _prop_turn_box: HBoxContainer
var _prop_actor_btn: Button
var _prop_mode_btn: Button
var _prop_steps_btn: Button
var _prop_dlg_box: VBoxContainer
var _prop_dialogue_side: Button
var _prop_dlg_text_edit: TextEdit
var _prop_step_box: HBoxContainer
var _prop_step_time: SpinBox
var _prop_step_label: Label
var _prop_step_prev: Button
var _prop_step_next: Button
var _prop_step_hint: LineEdit
var _editor_sel_step := -1
var _updating_step_fields := false
var _prop_cue_box: HBoxContainer
var _prop_cue_type_btn: Button
var _prop_cue_sfx_btn: Button
var _prop_cue_time: SpinBox


class _PsdStageCanvas extends Control:
	var owner_overlay: HomeTurnMinigameOverlay

	func _draw() -> void:
		if owner_overlay != null:
			owner_overlay._draw_psd_stage(self)

	func _gui_input(event: InputEvent) -> void:
		if owner_overlay != null:
			owner_overlay._handle_stage_input(event)


class _HopBoard extends Node2D:
	var overlay: HomeTurnMinigameOverlay

	func _draw() -> void:
		overlay._draw_hop_board(self)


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
	_psd_scale = SCREEN_SIZE.y / float(Layout.data.canvas_size[1])
	for layer: Dictionary in Layout.data.game_layers + Layout.data.room_layers:
		var b: Array = layer.bbox
		_psd_bboxes[str(layer.filename)] = Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1])
	_build_psd_stage_and_dialogue()
	_result_blackout = ResultTransition.new()
	_result_blackout.name = "ResultBlackout"
	_result_blackout.z_index = 100
	add_child(_result_blackout)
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


func _build_psd_stage_and_dialogue() -> void:
	_stage_canvas = _PsdStageCanvas.new()
	_stage_canvas.owner_overlay = self
	_stage_canvas.name = "B3PsdStageCanvas"
	_stage_canvas.size = SCREEN_SIZE
	_stage_canvas.z_index = -1
	_stage_canvas.mouse_filter = MOUSE_FILTER_STOP
	add_child(_stage_canvas)

	_hop_mask = Sprite2D.new()
	_hop_mask.centered = false
	_hop_mask.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_hop_mask.hide()
	_stage_canvas.add_child(_hop_mask)
	_hop_board = _HopBoard.new()
	_hop_board.overlay = self
	_hop_mask.add_child(_hop_board)

	_left_dialogue = DialogueOverlay.new()
	_left_dialogue.name = "ClockDialogue"
	add_child(_left_dialogue)
	var clock := _layer_rect("room_clock_segments_on.png")
	var board := _layer_rect("bg_0.png")
	_left_dialogue.configure_timed_cue(Rect2(clock.end.x + 10.0, 26.0, 270.0, board.position.y - 38.0), false)

	_phone_dialogue = DialogueOverlay.new()
	_phone_dialogue.name = "PhoneDialogue"
	add_child(_phone_dialogue)
	var phone_style := DialogueOverlay.MAINLINE_PHONE_RECT
	var phone_rect := Rect2(SCREEN_SIZE.x - phone_style.end.x, board.end.y + 10.0, phone_style.size.x, phone_style.size.y)
	_phone_dialogue.configure_timed_cue(phone_rect, true)

	# 仅开发/制作模式显示的时间轴制作器按钮
	_dev_editor_btn = Button.new()
	_dev_editor_btn.name = "Level3TimelineEditorButton"
	_dev_editor_btn.text = "时间轴制作器 (F3)"
	_dev_editor_btn.position = Vector2(854.0, 14.0)
	_dev_editor_btn.size = Vector2(168.0, 32.0)
	_dev_editor_btn.focus_mode = Control.FOCUS_NONE
	_dev_editor_btn.add_theme_font_size_override("font_size", 14)
	_dev_editor_btn.pressed.connect(func() -> void:
		_play_ui_click()
		toggle_timeline_editor()
	)
	_dev_editor_btn.visible = false
	add_child(_dev_editor_btn)


func start_session(chart_data: Variant = null, audio_stream: AudioStream = null, preview := false) -> void:
	_ensure_initialized()
	_is_chart_preview = preview
	_result_blackout.cancel()
	_clear_session_dialogues()
	_session_active = false
	_current_turn_index = -1
	_completed_in_turn = 0
	_turn_locked_early = false
	_total_player_steps = 0
	_player_completed_steps = 0
	_auto_filled_steps = 0
	_session_progress = 0.0
	_reset_session_timing()
	_anim_clock = 0.0
	_mobius_frame_step = 0
	_hop_step_total = 0
	_active_mode = "hop"
	_current_turn_steps = 0
	_dragging_sofa = false
	_next_cue_index = 0
	_background_visible = true
	_hop_started_at = -1.0
	_emit_home_pose(0)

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
		_total_duration_sec = _audio_clock.get_duration_sec()
	else:
		_total_duration_sec = chart_dur if is_finite(chart_dur) and chart_dur > 0.0 else 48.0
		_audio_clock.setup("", _total_duration_sec, _audio_offset_sec)

	_chart_turns = _build_turns(parsed.get("home_turns"), _bpm, _total_duration_sec)
	_turns = _chart_turns
	_dialogue_cues = _parse_dialogue_cues(parsed.get("dialogue_cues", []))
	_timeline_cues = _parse_timeline_cues(parsed.get("timeline_cues", []))
	_chart_start_time_sec = float(parsed.get("start_time_sec", 0.0))
	var start_sec := clampf(_chart_start_time_sec, 0.0, _total_duration_sec)
	var first_input_sec := start_sec + Chart.FIRST_INPUT_GUARD_SEC
	_turns = _turns.filter(func(turn: Dictionary) -> bool:
		return float(turn.end_sec) > start_sec and (
			str(turn.actor) != "player" or float(turn.start_sec) >= first_input_sec))
	_song_time = start_sec
	_process_timeline_cues(start_sec, false)

	for turn: Dictionary in _turns:
		if str(turn.get("actor", "protagonist")) == "player":
			_total_player_steps += int(turn.get("steps", 3))

	if _dev_editor_btn != null:
		_dev_editor_btn.visible = _is_developer_mode()

	show()
	_session_active = true
	set_process(true)
	_audio_clock.start(start_sec)
	if _find_turn_index_at(start_sec) >= 0:
		_enter_turn(_find_turn_index_at(start_sec))
	_update_music_progress(start_sec, _total_duration_sec)
	_sync_dialogue_at_time(start_sec)
	_redraw_stage()


func _reset_session_timing() -> void:
	_waiting_final_dialogue = false
	_final_dialogue_wait_timer = 0.0
	_final_dialogue_hold_timer = 0.0


func stop_session() -> void:
	if _result_blackout != null:
		_result_blackout.cancel()
	_clear_session_dialogues()
	_emit_home_pose(0)
	_session_active = false
	_reset_session_timing()
	_editor_playing = false
	if _audio_clock != null:
		_audio_clock.stop_and_reset()
	set_process(false)
	close_timeline_editor()
	hide()


func _input(event: InputEvent) -> void:
	if not visible or _result_blackout.visible:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_F3 and _is_developer_mode():
			toggle_timeline_editor()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_anim_clock += delta

	if _editor_panel != null and _editor_panel.visible:
		_process_editor_playback()
		return

	if not _session_active:
		return

	if _waiting_final_dialogue:
		_final_dialogue_wait_timer += delta
		if _phone_dialogue.is_timed_cue_revealed():
			_final_dialogue_hold_timer += delta
		var line_done := _final_dialogue_hold_timer >= FINAL_LINE_HOLD_SEC or _final_dialogue_wait_timer >= FINAL_LINE_TIMEOUT_SEC
		if line_done:
			_finish_session_now()
		return

	var clock_time: float = _audio_clock.get_song_time_sec()
	_song_time = clampf(maxf(_song_time, clock_time), 0.0, _total_duration_sec)
	_update_music_progress(_song_time, _total_duration_sec)
	_process_timeline_cues(_song_time)
	var target_idx := _find_turn_index_at(_song_time)
	while target_idx > _current_turn_index:
		_resolve_previous_turn_before_handoff()
		_enter_turn(_current_turn_index + 1)

	if _current_turn_index >= 0:
		_update_scheduled_steps(_song_time)
	if _song_time >= _total_duration_sec:
		_resolve_previous_turn_before_handoff()
		_begin_final_dialogue()
	else:
		_sync_dialogue_at_time(_song_time)
	_redraw_stage()


func _on_track_finished() -> void:
	if _editor_panel != null and _editor_panel.visible:
		_editor_playing = false
		_editor_playhead_sec = _editor_duration_sec
		_editor_play_btn.text = "播放音乐"
		_preview_stage_at_playhead(_editor_playhead_sec)
		_refresh_editor_canvas()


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


func _enter_turn(turn_index: int) -> void:
	if turn_index < 0 or turn_index >= _turns.size():
		return
	_current_turn_index = turn_index
	var turn: Dictionary = _turns[turn_index]
	_current_turn_steps = (turn.step_nodes as Array).size()
	_completed_in_turn = 0
	_turn_locked_early = false
	_dragging_sofa = false
	_active_mode = _normalize_mode(str(turn.get("mode", "click")))

	if _stage_canvas != null:
		_stage_canvas.queue_redraw()


func _resolve_previous_turn_before_handoff() -> void:
	if _current_turn_index < 0:
		return
	while _completed_in_turn < _current_turn_steps:
		_advance_step(_song_time, false, 0.0)


func _update_scheduled_steps(song_time: float) -> void:
	var turn := _turns[_current_turn_index]
	var nodes: Array = turn.step_nodes
	while _completed_in_turn < nodes.size():
		var at := float(nodes[_completed_in_turn].time_sec)
		var deadline := _step_deadline(turn, _completed_in_turn)
		if _is_player_turn():
			if song_time < deadline:
				break
			_advance_step(deadline, false, 0.0)
		else:
			if song_time < at:
				break
			_advance_step(at, false, minf(HOP_SETTLE_SEC, deadline - at))


func _step_deadline(turn: Dictionary, step: int) -> float:
	var nodes: Array = turn.step_nodes
	return float(nodes[step + 1].time_sec) if step + 1 < nodes.size() else float(turn.end_sec)


func _advance_step(at: float, player_hit: bool, animation_sec: float) -> void:
	_completed_in_turn += 1
	if _is_player_turn():
		if player_hit:
			_player_completed_steps += 1
		else:
			_auto_filled_steps += 1
	match _active_mode:
		"click":
			_mobius_frame_step += 1
		"hop":
			_hop_step_total += 1
			_hop_started_at = at
			_hop_animation_sec = animation_sec


func _player_can_step() -> bool:
	if not _background_visible or not _is_player_turn() or _completed_in_turn >= _current_turn_steps:
		return false
	var turn := _turns[_current_turn_index]
	var step: Dictionary = turn.step_nodes[_completed_in_turn]
	return _song_time >= float(step.time_sec) and _song_time < _step_deadline(turn, _completed_in_turn) \
		and (_active_mode != "hop" or _song_time >= _hop_started_at + _hop_animation_sec)


func _handle_stage_input(event: InputEvent) -> void:
	if not _session_active or _waiting_final_dialogue or _turn_locked_early:
		return
	if _editor_panel != null and _editor_panel.visible:
		return
	if not _background_visible or not _is_player_turn():
		return

	if _active_mode == "drag":
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb := event as InputEventMouseButton
			var sofa_size := _layer_rect("drag_piece.png").size
			var hit_sofa := Rect2(-sofa_size * 0.5, sofa_size).has_point(_sofa_pose().affine_inverse() * mb.position)
			if mb.pressed and _player_can_step() and hit_sofa:
				_dragging_sofa = true
				_drag_start_pos = mb.position
				_drag_current_pos = mb.position
			elif not mb.pressed and _dragging_sofa:
				_dragging_sofa = false
				_complete_player_step()
			accept_event()
		elif event is InputEventMouseMotion and _dragging_sofa:
			_drag_current_pos = (event as InputEventMouseMotion).position
			if _player_can_step() and _drag_current_pos.distance_to(_drag_start_pos) >= 56.0:
				_drag_start_pos = _drag_current_pos
				_complete_player_step()
			accept_event()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and _player_can_step():
			if _active_mode == "hop" and mb.position.distance_to(_hop_target()) > _hop_stride().length() * 0.48:
				return
			_play_ui_click()
			_complete_player_step()
			accept_event()


func _complete_player_step() -> void:
	if not _player_can_step():
		return
	var remaining := _step_deadline(_turns[_current_turn_index], _completed_in_turn) - _song_time
	_advance_step(_song_time, true, minf(HOP_SETTLE_SEC, remaining))
	if _completed_in_turn >= _current_turn_steps:
		_turn_locked_early = true
		_dragging_sofa = false
	_redraw_stage()


func _process_timeline_cues(song_time: float, play_audio := true) -> void:
	while _next_cue_index < _timeline_cues.size():
		var cue := _timeline_cues[_next_cue_index]
		if float(cue.time_sec) > song_time:
			break
		_next_cue_index += 1
		_apply_background_cue(cue)
		if play_audio:
			var sfx_id := str(cue.get("sfx", "")).strip_edges()
			if sfx_id == "prop_good":
				sfx_id = "element_trigger"
			if not sfx_id.is_empty() and sfx_id != "none":
				Sfx.play(self, sfx_id)


func _apply_background_cue(cue: Dictionary) -> void:
	match str(cue.type):
		"bg_hide":
			_background_visible = false
			_dragging_sofa = false
			_set_dialogue(0, "")
		"bg_show":
			_background_visible = true


func _finish_session_now() -> void:
	if not _session_active:
		return
	_clear_session_dialogues()
	_emit_home_pose(0)
	_session_active = false
	_reset_session_timing()
	set_process(false)
	_audio_clock.stop_and_reset()

	var accuracy: float = float(_player_completed_steps) / float(_total_player_steps) if _total_player_steps > 0 else 1.0
	var result := {
		"completed_steps": _player_completed_steps,
		"total_steps": _total_player_steps,
		"auto_filled_steps": _auto_filled_steps,
		"accuracy": clampf(accuracy, 0.0, 1.0),
		"duration_sec": _total_duration_sec,
		"turns_count": _turns.size(),
		"is_chart_preview": _is_chart_preview,
	}
	_result_blackout.present(func() -> void:
		hide()
		session_finished.emit(result))


# ==============================================================================
# Galgame 对话框更新（主角通过对话框说话）
# ==============================================================================

func _sync_dialogue_at_time(song_time: float) -> void:
	var lines := ["", ""]
	var active_home_pose := 0
	for cue: Dictionary in _dialogue_cues:
		var start := float(cue.time_sec)
		if song_time >= start and song_time < start + float(cue.duration_sec):
			var side := 1 if cue.actor == "player" else 0
			lines[side] = str(cue.text)
			active_home_pose = int(cue.get("home_pose", 0))
	var side := 1 if _is_player_turn() else 0
	if _current_turn_index >= 0 and lines[side].is_empty():
		var turn := _turns[_current_turn_index]
		var available: Array = turn.step_nodes
		if _completed_in_turn < available.size():
			lines[side] = str(available[_completed_in_turn].hint)
	_emit_home_pose(active_home_pose)
	_set_dialogue(0, lines[0] if _background_visible else "")
	_set_dialogue(1, lines[1])


func _emit_home_pose(frame: int) -> void:
	var resolved := frame if HOME_POSE_LABELS.has(frame) else 0
	if resolved == _home_pose_frame:
		return
	_home_pose_frame = resolved
	home_pose_requested.emit(resolved)


func _begin_final_dialogue() -> void:
	_waiting_final_dialogue = true
	_dragging_sofa = false
	_set_dialogue(0, "")
	var final_text := "走到这里了。"
	for i in range(_dialogue_cues.size() - 1, -1, -1):
		var cue := _dialogue_cues[i]
		if cue.actor == "player" and float(cue.time_sec) <= _song_time and not str(cue.text).strip_edges().is_empty():
			final_text = str(cue.text)
			break
	_set_dialogue(1, final_text)


func _set_dialogue(side: int, line: String) -> void:
	if _shown_dialogues[side] == line:
		return
	_shown_dialogues[side] = line
	var view := _phone_dialogue if side == 1 else _left_dialogue
	if line.is_empty():
		view.clear_timed_cue()
	else:
		view.show_timed_cue(line)


func _clear_session_dialogues() -> void:
	if _left_dialogue != null:
		_set_dialogue(0, "")
		_set_dialogue(1, "")


func _update_music_progress(song_time: float, duration_sec: float) -> void:
	_session_progress = clampf(song_time / duration_sec, 0.0, 1.0)
	_phone_dialogue.set_timed_cue_tint(PHONE_GREEN, _session_progress)


# ==============================================================================
# 纯 PSD 美术渲染（严格使用 assets/b3/* 原画与 PSD 相对坐标）
# ==============================================================================

func _layer_rect(filename: String) -> Rect2:
	var box: Rect2 = _psd_bboxes[filename]
	return Rect2(box.position * _psd_scale, box.size * _psd_scale)


func _draw_layer(canvas: CanvasItem, filename: String, tint := Color.WHITE) -> void:
	var texture := _load_b3_tex(filename)
	if texture != null:
		canvas.draw_texture_rect(texture, _layer_rect(filename), false, tint)


func _background_frame() -> String:
	return B3_BG_FRAMES[int(_anim_clock * 3.5) % B3_BG_FRAMES.size()]


func _background_tint() -> Color:
	return Color(0.96, 1.0, 0.96).lerp(Color(0.54, 1.18, 1.28), _session_progress)


func _redraw_stage() -> void:
	_hop_mask.visible = _background_visible and _active_mode == "hop"
	if _hop_mask.visible:
		var frame := B3_BG_FRAMES[0]
		var bounds := _layer_rect(frame)
		_hop_mask.texture = _load_b3_tex(frame)
		_hop_mask.self_modulate = _background_tint()
		_hop_mask.position = bounds.position
		_hop_mask.scale = Vector2.ONE * _psd_scale
		_hop_board.position = -bounds.position / _psd_scale
		_hop_board.scale = Vector2.ONE / _psd_scale
		_hop_board.queue_redraw()
	_stage_canvas.queue_redraw()


func _draw_psd_stage(canvas: Control) -> void:
	if not _background_visible or _active_mode == "hop":
		return
	_draw_layer(canvas, _background_frame(), _background_tint())
	match _active_mode:
		"click":
			_draw_psd_click_mode(canvas)
		"drag":
			_draw_psd_drag_mode(canvas)


func _draw_psd_click_mode(canvas: Control) -> void:
	var frame := int(_editor_visual.get("click_steps", _mobius_frame_step))
	var filename := "click_%d.png" % frame
	if frame >= 8:
		filename = B3_MOBIUS_LOOP_FRAMES[int(_anim_clock * 4.5) % B3_MOBIUS_LOOP_FRAMES.size()]
	_draw_layer(canvas, filename)


func _sofa_pose() -> Transform2D:
	var base := _layer_rect("drag_piece.png")
	var path := [base.get_center(), Vector2(2110, 942) * _psd_scale,
		Vector2(2158, 1085) * _psd_scale, Vector2(2130, 1242) * _psd_scale]
	var angles := [0.0, 0.18, 0.9, PI * 0.5]
	var step := clampi(int(_editor_visual.get("drag_steps", _completed_in_turn)), 0, 3)
	return Transform2D(angles[step], path[step])


func _draw_psd_drag_mode(canvas: Control) -> void:
	_draw_layer(canvas, B3_DRAG_BORDER_FRAMES[int(_anim_clock * 3.5) % B3_DRAG_BORDER_FRAMES.size()])
	var rect := _layer_rect("drag_piece.png")
	var sofa := _load_b3_tex("drag_piece.png")
	if sofa != null:
		canvas.draw_set_transform_matrix(_sofa_pose())
		canvas.draw_texture_rect(sofa, Rect2(-rect.size * 0.5, rect.size), false)
		canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	_draw_layer(canvas, "drag_layer125.png")


func _hop_stride() -> Vector2:
	return (HOP_FORWARD_PSD - HOP_HOME_PSD) * _psd_scale


func _hop_target() -> Vector2:
	return HOP_FORWARD_PSD * _psd_scale


# A -> B -> C -> A, with C on the left of the first directed edge.
# Each handoff pivots around the occupied cell, so the same screen-space stride advances the next edge.
func _hop_cell(index: int) -> Vector2:
	var a := HOP_HOME_PSD * _psd_scale
	match posmod(index, 3):
		1:
			return _hop_target()
		2:
			return a + _hop_stride().rotated(-PI / 3.0)
	return a


func _hop_pose(song_time: float) -> Dictionary:
	return _calculate_hop_pose(song_time, _hop_step_total, _hop_started_at, _hop_animation_sec)


func _calculate_hop_pose(song_time: float, steps: int, started_at: float, animation_sec: float) -> Dictionary:
	var home := _hop_cell(0)
	var stride := _hop_stride()
	var phase := posmod(steps, 3)
	var elapsed := song_time - started_at
	if steps == 0 or elapsed >= animation_sec:
		return {"pawn": home, "facing": stride.angle(), "cell": phase,
			"house": Transform2D(phase * HOP_ROTATION, home) * Transform2D(0.0, -_hop_cell(phase))}
	var previous := posmod(phase - 1, 3)
	var fraction := clampf(elapsed / animation_sec, 0.0, 1.0)
	var angle := previous * HOP_ROTATION
	if fraction < 0.4:
		var forward := smoothstep(0.0, 0.4, fraction)
		return {"pawn": home + stride * forward, "facing": stride.angle(), "cell": previous,
			"house": Transform2D(angle, home) * Transform2D(0.0, -_hop_cell(previous))}
	var back := smoothstep(0.4, 1.0, fraction)
	var pawn := home + stride * (1.0 - back)
	return {"pawn": pawn, "facing": stride.angle(), "cell": phase,
		"house": Transform2D(angle + HOP_ROTATION * back, pawn) * Transform2D(0.0, -_hop_cell(phase))}


func _draw_hop_board(canvas: Node2D) -> void:
	var pose: Dictionary = _editor_visual.hop_pose if _editor_visual.has("hop_pose") else _hop_pose(_song_time)
	canvas.draw_set_transform_matrix(pose.house)
	_draw_layer(canvas, "hop_turn.png")
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	var pawn_rect := _layer_rect("hop_forward.png")
	pawn_rect.position += Vector2(pose.pawn) - _hop_cell(0)
	var pawn := _load_b3_tex("hop_forward.png")
	if pawn != null:
		canvas.draw_texture_rect(pawn, pawn_rect, false)
	_draw_layer(canvas, "hop_layer117_a.png" if int(_anim_clock * 2.5) % 2 == 0 else "hop_layer117_b.png")
	_draw_layer(canvas, "hop_grid.png")
	var guide := _load_b3_tex("hop_guide.png")
	if guide != null:
		var guide_rect := _layer_rect("hop_guide.png")
		# The light spot underneath the PSD arrow marks the intended cell center.
		var guide_pin := _hop_target()
		var house: Transform2D = pose.house
		guide_rect.position += house * _hop_cell(int(pose.cell) + 1) - guide_pin
		canvas.draw_texture_rect(guide, guide_rect, false)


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
	_editor_turns = _chart_turns.duplicate(true)
	_editor_dialogues = _dialogue_cues.duplicate(true)
	_editor_cues = _timeline_cues.duplicate(true)
	_editor_duration_sec = _total_duration_sec
	_editor_canvas.reset_view()
	_editor_playhead_sec = 0.0
	_editor_playing = false
	_editor_sel_track = 0 if not _editor_turns.is_empty() else -1
	_editor_sel_idx = 0 if not _editor_turns.is_empty() else -1
	_editor_sel_step = -1
	if _audio_clock != null:
		_audio_clock.stop_and_reset()
	if _editor_play_btn != null:
		_editor_play_btn.text = "播放音乐"
	_editor_panel.visible = true
	_preview_stage_at_playhead(0.0)
	move_child(_editor_panel, get_child_count() - 1)
	_sync_editor_inspector()
	_refresh_editor_canvas()


func close_timeline_editor() -> void:
	if _editor_panel == null or not _editor_panel.visible:
		return
	Sfx.play_hard_click(self)
	_editor_playing = false
	if _editor_play_btn != null:
		_editor_play_btn.text = "播放音乐"
	_editor_panel.hide()
	_editor_visual.clear()
	if _session_active:
		_background_visible = true
		for cue: Dictionary in _timeline_cues.slice(0, _next_cue_index):
			_apply_background_cue(cue)
		_active_mode = _turns[_current_turn_index].mode if _current_turn_index >= 0 else "hop"
		_audio_clock.start(_song_time)
		_update_music_progress(_song_time, _total_duration_sec)
		_sync_dialogue_at_time(_song_time)
		_redraw_stage()


func _ensure_editor_ui() -> void:
	if _editor_panel != null:
		return
	_editor_panel = PanelContainer.new()
	_editor_panel.name = "Level3TimelineEditorPanel"
	_editor_panel.position = Vector2(20.0, 18.0)
	_editor_panel.size = Vector2(1000.0, 512.0)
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
	vbox.add_theme_constant_override("separation", 8)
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

	_editor_delete_btn = _make_editor_btn("删除选中", Color("#6b3333"))
	_editor_delete_btn.pressed.connect(_on_editor_delete_selected)
	top.add_child(_editor_delete_btn)

	var save_slot_btn := _make_editor_btn("保存槽位 3", Color("#1e6b4d"))
	save_slot_btn.pressed.connect(_on_editor_save)
	top.add_child(save_slot_btn)

	var apply_btn := _make_editor_btn("应用试玩", Color("#5f5222"))
	apply_btn.pressed.connect(_on_editor_apply_and_play)
	top.add_child(apply_btn)

	var close_btn := _make_editor_btn("关闭", Color("#3c434f"))
	close_btn.pressed.connect(close_timeline_editor)
	top.add_child(close_btn)

	# 三轨可视化时间轴
	_editor_canvas = _Level3TimelineCanvas.new()
	_editor_canvas.clip_contents = true
	_editor_canvas.owner_overlay = self
	_editor_canvas.custom_minimum_size = Vector2(968.0, 274.0)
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

	var cue_actions := HBoxContainer.new()
	vbox.add_child(cue_actions)
	for kind: String in ["bg_hide", "bg_show"]:
		var caption := "插入背景全部消失" if kind == "bg_hide" else "插入背景全部出现"
		var button := _make_editor_btn(caption, Color("#394c60"))
		button.pressed.connect(_insert_background_cue.bind(kind))
		cue_actions.add_child(button)

	_prop_step_box = HBoxContainer.new()
	vbox.add_child(_prop_step_box)
	_prop_step_prev = _make_editor_btn("上一步", Color("#394c60"))
	_prop_step_prev.pressed.connect(_select_adjacent_step.bind(-1))
	_prop_step_box.add_child(_prop_step_prev)
	_prop_step_label = Label.new()
	_prop_step_box.add_child(_prop_step_label)
	_prop_step_next = _make_editor_btn("下一步", Color("#394c60"))
	_prop_step_next.pressed.connect(_select_adjacent_step.bind(1))
	_prop_step_box.add_child(_prop_step_next)
	_prop_step_time = SpinBox.new()
	_prop_step_time.step = 0.001
	_prop_step_time.suffix = "秒"
	_prop_step_time.value_changed.connect(_on_step_time_edited)
	_prop_step_box.add_child(_prop_step_time)
	_prop_step_hint = LineEdit.new()
	_prop_step_hint.placeholder_text = "下一步提示"
	_prop_step_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_prop_step_hint.text_changed.connect(_on_step_hint_edited)
	_prop_step_box.add_child(_prop_step_hint)

	_prop_dlg_box = VBoxContainer.new()
	vbox.add_child(_prop_dlg_box)
	_prop_dialogue_side = _make_editor_btn("时钟侧", Color("#335a50"))
	_prop_dialogue_side.pressed.connect(_on_editor_dialogue_side_toggled)
	_prop_dlg_box.add_child(_prop_dialogue_side)
	_prop_dlg_text_edit = TextEdit.new()
	_prop_dlg_text_edit.custom_minimum_size.y = 66.0
	_prop_dlg_text_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_prop_dlg_text_edit.text_changed.connect(_on_editor_dlg_text_changed)
	_prop_dlg_box.add_child(_prop_dlg_text_edit)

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

	_prop_cue_time = SpinBox.new()
	_prop_cue_time.step = 0.001
	_prop_cue_time.suffix = "秒"
	_prop_cue_time.value_changed.connect(func(at: float) -> void:
		if _prop_cue_box.visible:
			_set_editor_cue_time(_editor_sel_idx, at))
	_prop_cue_box.add_child(_prop_cue_time)

	_editor_status_label = Label.new()
	_editor_status_label.text = "滚轮缩放，Shift + 滚轮平移。拖动步节点或在下方输入时间。"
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


func _process_editor_playback() -> void:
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
	_update_music_progress(t_sec, _editor_duration_sec)
	_background_visible = true
	var latest := -1.0
	for cue: Dictionary in _editor_cues:
		var at := float(cue.time_sec)
		if cue.type in ["bg_hide", "bg_show"] and at <= t_sec and at >= latest:
			_apply_background_cue(cue)
			latest = at
	_active_mode = "hop"
	var hop_steps := 0
	var click_steps := 0
	var drag_steps := 0
	var hop_at := -1.0
	var hop_duration := 0.0
	for turn: Dictionary in _editor_turns:
		if t_sec < float(turn.start_sec):
			break
		_active_mode = str(turn.mode)
		drag_steps = 0
		var steps: Array = turn.step_nodes
		for i in range(steps.size()):
			var at := float(steps[i].time_sec)
			if at > t_sec:
				break
			match _active_mode:
				"hop":
					hop_steps += 1
					hop_at = at
					hop_duration = minf(HOP_SETTLE_SEC, _step_deadline(turn, i) - at)
				"click":
					click_steps += 1
				"drag":
					drag_steps += 1
	_editor_visual = {"click_steps": click_steps, "drag_steps": drag_steps,
		"hop_pose": _calculate_hop_pose(t_sec, hop_steps, hop_at, hop_duration)}
	var lines := ["", ""]
	for dialogue: Dictionary in _editor_dialogues:
		var at := float(dialogue.time_sec)
		if t_sec >= at and t_sec < at + float(dialogue.duration_sec):
			lines[1 if dialogue.actor == "player" else 0] = str(dialogue.text)
	_set_dialogue(0, lines[0] if _background_visible else "")
	_set_dialogue(1, lines[1])
	_redraw_stage()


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
	t = clampf(t, 0.0, _editor_duration_sec)
	if track == 0:
		var actor := "player" if _editor_turns.size() % 2 == 1 else "protagonist"
		if actor == "player" and t < _chart_start_time_sec + Chart.FIRST_INPUT_GUARD_SEC:
			_editor_status_label.text = "发车保护区内不能放置玩家操作点。"
			return
		var end := minf(_editor_duration_sec, t + 4.0)
		for existing: Dictionary in _editor_turns:
			if t >= float(existing.start_sec) and t < float(existing.end_sec):
				return
			if float(existing.start_sec) > t:
				end = minf(end, float(existing.start_sec))
		if end - t < 4.0 * STEP_GAP_SEC:
			return
		var item := {
			"id": "turn_%d" % Time.get_ticks_usec(),
			"start_sec": t,
			"end_sec": end,
			"actor": actor,
			"mode": MODES[_editor_turns.size() % MODES.size()],
			"steps": 3,
		}
		_normalize_step_nodes(item)
		_editor_turns.append(item)
		_editor_turns.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["start_sec"]) < float(b["start_sec"]))
		_editor_sel_track = 0
		_editor_sel_idx = _editor_turns.find(item)
	elif track == 1:
		var dlg := {
			"id": "dlg_%d" % Time.get_ticks_usec(),
			"time_sec": t,
			"duration_sec": 3.5,
			"actor": "protagonist",
			"text": "跟着节拍来吧。",
		}
		_editor_dialogues.append(dlg)
		_editor_dialogues.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["time_sec"]) < float(b["time_sec"]))
		_editor_sel_track = 1
		_editor_sel_idx = _editor_dialogues.find(dlg)
	elif track == 2:
		var cue := {
			"id": "cue_%d" % Time.get_ticks_usec(),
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
	_preview_stage_at_playhead(_editor_playhead_sec)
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
	var turn := _editor_turns[_editor_sel_idx]
	var nodes: Array = turn.step_nodes
	turn.steps = (nodes.size() % 3) + 1
	nodes.resize(turn.steps)
	_normalize_step_nodes(turn)
	_sync_editor_inspector()
	_refresh_editor_canvas()


func _on_editor_dialogue_side_toggled() -> void:
	var dialogue := _editor_dialogues[_editor_sel_idx]
	dialogue.actor = "player" if dialogue.actor == "protagonist" else "protagonist"
	_sync_editor_inspector()
	_preview_stage_at_playhead(_editor_playhead_sec)


func _insert_background_cue(kind: String) -> void:
	_play_ui_click()
	var at := clampf(_editor_playhead_sec, 0.0, _editor_duration_sec)
	var cue := {"id": "bg_%d" % Time.get_ticks_usec(), "time_sec": at, "type": kind, "sfx": "none"}
	_editor_cues.append(cue)
	_editor_sel_track = 2
	_editor_sel_idx = _editor_cues.size() - 1
	_sync_editor_inspector()
	_preview_stage_at_playhead(at)
	_refresh_editor_canvas()


func _set_editor_cue_time(index: int, at: float) -> void:
	var cue := _editor_cues[index]
	cue.time_sec = clampf(at, 0.0, _editor_duration_sec)
	_editor_playhead_sec = float(cue.time_sec)
	_prop_cue_time.set_value_no_signal(_editor_playhead_sec)
	_preview_stage_at_playhead(_editor_playhead_sec)
	_refresh_editor_canvas()


func _on_step_time_edited(value: float) -> void:
	if not _updating_step_fields:
		_set_editor_step_time(_editor_sel_idx, _editor_sel_step, value)


func _on_step_hint_edited(value: String) -> void:
	if not _updating_step_fields:
		_editor_turns[_editor_sel_idx].step_nodes[_editor_sel_step].hint = value


func _set_editor_step_time(turn_idx: int, step_idx: int, at: float) -> void:
	var turn := _editor_turns[turn_idx]
	var limits := _step_time_limits(turn, step_idx)
	turn.step_nodes[step_idx].time_sec = clampf(at, limits.x, limits.y)
	_editor_playhead_sec = float(turn.step_nodes[step_idx].time_sec)
	_preview_stage_at_playhead(_editor_playhead_sec)
	_update_step_fields()
	_refresh_editor_canvas()


func _select_adjacent_step(offset: int) -> void:
	var turn := _editor_turns[_editor_sel_idx]
	_editor_sel_step = clampi(_editor_sel_step + offset, 0, turn.step_nodes.size() - 1)
	_editor_playhead_sec = float(turn.step_nodes[_editor_sel_step].time_sec)
	_preview_stage_at_playhead(_editor_playhead_sec)
	_update_step_fields()
	_refresh_editor_canvas()


func _update_step_fields() -> void:
	if not _prop_step_box.visible:
		return
	var turn := _editor_turns[_editor_sel_idx]
	var limits := _step_time_limits(turn, _editor_sel_step)
	var step: Dictionary = turn.step_nodes[_editor_sel_step]
	var count: int = turn.step_nodes.size()
	_prop_step_label.text = "%d / %d" % [_editor_sel_step + 1, count]
	_prop_step_prev.disabled = _editor_sel_step == 0
	_prop_step_next.disabled = _editor_sel_step == count - 1
	_updating_step_fields = true
	_prop_step_time.min_value = limits.x
	_prop_step_time.max_value = limits.y
	_prop_step_time.set_value_no_signal(step.time_sec)
	_prop_step_hint.text = step.hint
	_updating_step_fields = false


func _step_time_limits(turn: Dictionary, step_idx: int) -> Vector2:
	var steps: Array = turn.step_nodes
	var before := float(turn.start_sec) if step_idx == 0 else float(steps[step_idx - 1].time_sec)
	var after := _step_deadline(turn, step_idx)
	return Vector2(before + STEP_GAP_SEC, maxf(before + STEP_GAP_SEC, after - STEP_GAP_SEC))


func _on_editor_dlg_text_changed() -> void:
	if _editor_sel_track != 1 or _editor_sel_idx < 0 or _editor_sel_idx >= _editor_dialogues.size():
		return
	_editor_dialogues[_editor_sel_idx]["text"] = _prop_dlg_text_edit.text
	_refresh_editor_canvas()


func _on_cycle_cue_type() -> void:
	if _editor_sel_track != 2 or _editor_sel_idx < 0 or _editor_sel_idx >= _editor_cues.size():
		return
	var types := CUE_NAMES.keys()
	var cur := str(_editor_cues[_editor_sel_idx].get("type", "sfx"))
	var cue := _editor_cues[_editor_sel_idx]
	cue.type = types[(types.find(cur) + 1) % types.size()]
	if cue.type in ["bg_hide", "bg_show"]:
		cue.sfx = "none"
	_sync_editor_inspector()
	_preview_stage_at_playhead(_editor_playhead_sec)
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
		"station_name": "值班室",
		"chart_mode": "home_turns",
		"judgment_mode": "dual_match_direction_and_slot",
		"start_time_sec": _chart_start_time_sec,
		"bgm_path": _bgm_path,
		"audio_offset_sec": _audio_offset_sec,
		"duration_sec": _editor_duration_sec,
		"bpm": _bpm,
		"home_turns": _editor_turns,
		"dialogue_cues": _editor_dialogues,
		"timeline_cues": _editor_cues,
	}


func _on_editor_save() -> void:
	var parsed := ChartLoaderScript.parse_dict(_build_chart_export_dict())
	var chart := parsed.data
	if chart == null:
		if _editor_status_label != null:
			_editor_status_label.text = "保存失败：无法生成槽位 %d 谱面" % CHART_SLOT
		return
	var warnings: Array[String] = []
	var save_error := ChartLoaderScript.save_slot(chart, CHART_SLOT, warnings)
	var target_path := ChartLoaderScript.slot_path(CHART_SLOT)
	if _editor_status_label == null:
		return
	if save_error == OK:
		var warning_text := "\n" + "；".join(warnings) if not warnings.is_empty() else ""
		_editor_status_label.text = "已保存至 %s%s" % [target_path, warning_text]
	else:
		_editor_status_label.text = "保存失败：%s\n错误码 %d" % [target_path, save_error]


func _on_editor_apply_and_play() -> void:
	var chart_dict := _build_chart_export_dict()
	close_timeline_editor()
	start_session(chart_dict, null, true)


func _sync_editor_inspector() -> void:
	if _prop_turn_box == null:
		return
	_prop_step_box.visible = _editor_sel_track == 3 and _editor_sel_step >= 0
	_editor_delete_btn.disabled = _prop_step_box.visible or _editor_sel_idx < 0
	_update_step_fields()
	_prop_turn_box.visible = (_editor_sel_track == 0 and _editor_sel_idx >= 0 and _editor_sel_idx < _editor_turns.size())
	_prop_dlg_box.visible = (_editor_sel_track == 1 and _editor_sel_idx >= 0 and _editor_sel_idx < _editor_dialogues.size())
	_prop_cue_box.hide()
	var cue_selected := _editor_sel_track == 2 and _editor_sel_idx >= 0 and _editor_sel_idx < _editor_cues.size()

	if _prop_turn_box.visible:
		var t: Dictionary = _editor_turns[_editor_sel_idx]
		var is_p := str(t.get("actor", "protagonist")) == "player"
		_prop_actor_btn.text = "角色：玩家" if is_p else "角色：主角"
		var m := _normalize_mode(str(t.get("mode", "click")))
		_prop_mode_btn.text = "模式：%s" % str(MODE_NAMES.get(m, m))
		_prop_steps_btn.text = "步数：%d" % int(t.get("steps", 3))
	elif _prop_dlg_box.visible:
		var d: Dictionary = _editor_dialogues[_editor_sel_idx]
		_prop_dialogue_side.text = "电话侧" if d.actor == "player" else "时钟侧"
		if _prop_dlg_text_edit.text != str(d.text):
			_prop_dlg_text_edit.text = str(d.text)
	elif cue_selected:
		var c: Dictionary = _editor_cues[_editor_sel_idx]
		_prop_cue_time.max_value = _editor_duration_sec
		_prop_cue_time.set_value_no_signal(c.time_sec)
		_prop_cue_box.show()
		_prop_cue_type_btn.text = str(CUE_NAMES.get(c.type, c.type))
		_prop_cue_sfx_btn.visible = c.type not in ["bg_hide", "bg_show"]
		_prop_cue_sfx_btn.text = "音效：%s" % str(c.get("sfx", "ui_click_soft"))



func _refresh_editor_canvas() -> void:
	if _editor_canvas != null:
		_editor_canvas.queue_redraw()


class _Level3TimelineCanvas extends Control:
	var owner_overlay: HomeTurnMinigameOverlay
	var _drag_mode: String = "" # "scrub" | "move" | "resize"
	var _drag_track: int = -1
	var _drag_idx: int = -1
	var _drag_step := -1
	var _drag_offset_sec: float = 0.0
	var _view_start_sec := 0.0
	var _view_span_sec := 48.0
	const RULER_H := 26.0
	const TRACK_H := 56.0
	const TRACK_GAP := 4.0
	const PAD_X := 72.0

	func reset_view() -> void:
		_view_start_sec = 0.0
		_view_span_sec = maxf(0.01, owner_overlay._editor_duration_sec)

	func _time_to_x(t_sec: float) -> float:
		var w := maxf(60.0, size.x - PAD_X - 14.0)
		return PAD_X + (t_sec - _view_start_sec) / _view_span_sec * w

	func _x_to_time(x_px: float) -> float:
		var w := maxf(60.0, size.x - PAD_X - 14.0)
		return _view_start_sec + clampf((x_px - PAD_X) / w, 0.0, 1.0) * _view_span_sec

	func _change_view(event: InputEventMouseButton) -> void:
		var direction := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
		var duration := maxf(0.01, owner_overlay._editor_duration_sec)
		if event.shift_pressed:
			_view_start_sec += direction * _view_span_sec * 0.2
		else:
			var anchor := _x_to_time(event.position.x)
			var fraction := (anchor - _view_start_sec) / _view_span_sec
			_view_span_sec = clampf(_view_span_sec * pow(1.5, direction), minf(8.0, duration), duration)
			_view_start_sec = anchor - fraction * _view_span_sec
		_view_start_sec = clampf(_view_start_sec, 0.0, duration - _view_span_sec)
		queue_redraw()

	func _track_y(track_idx: int) -> float:
		return RULER_H + 6.0 + float(track_idx) * (TRACK_H + TRACK_GAP)

	func _item_rect(track_idx: int, start_sec: float, end_sec: float) -> Rect2:
		if end_sec < _view_start_sec or start_sec > _view_start_sec + _view_span_sec:
			return Rect2()
		var x1 := _time_to_x(start_sec)
		var x2 := _time_to_x(end_sec)
		var left := maxf(PAD_X, x1)
		var right := minf(size.x, maxf(x1 + 18.0, x2))
		return Rect2(left, _track_y(track_idx) + 4.0, right - left, TRACK_H - 8.0)

	func _gui_input(event: InputEvent) -> void:
		if owner_overlay == null:
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				_change_view(mb)
				accept_event()
				return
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
		if pos.x < PAD_X:
			return
		if pos.y <= RULER_H:
			_drag_mode = "scrub"
			owner_overlay._editor_playhead_sec = _x_to_time(pos.x)
			owner_overlay._preview_stage_at_playhead(owner_overlay._editor_playhead_sec)
			queue_redraw()
			return
		if pos.y >= _track_y(3) and pos.y <= _track_y(3) + TRACK_H:
			_select_step(pos.x)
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
				var r := _cue_rect(item) if track_idx == 2 else _item_rect(track_idx, s, e)
				if r.has_point(pos):
					owner_overlay._editor_sel_track = track_idx
					owner_overlay._editor_sel_idx = i
					owner_overlay._editor_playhead_sec = s
					owner_overlay._preview_stage_at_playhead(s)
					owner_overlay._sync_editor_inspector()
					_drag_track = track_idx
					_drag_idx = i
					if track_idx != 2 and absf(pos.x - _time_to_x(e)) <= 10.0:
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
		if _drag_mode == "step":
			var at := _x_to_time(pos.x)
			if owner_overlay._editor_snap_enabled:
				at = snappedf(at, 0.5)
			owner_overlay._set_editor_step_time(_drag_idx, _drag_step, at)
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
			new_s = clampf(new_s, 0.0, dur)
			if _drag_track == 0:
				var span := float(item.end_sec) - float(item.start_sec)
				var earliest := float(list[_drag_idx - 1].end_sec) if _drag_idx > 0 else 0.0
				if item.actor == "player":
					earliest = maxf(earliest, owner_overlay._chart_start_time_sec + Chart.FIRST_INPUT_GUARD_SEC)
				var latest := float(list[_drag_idx + 1].start_sec) if _drag_idx + 1 < list.size() else dur
				new_s = clampf(new_s, earliest, maxf(earliest, latest - span))
				var offset := new_s - float(item.start_sec)
				item.start_sec = new_s
				item.end_sec = new_s + span
				for step: Dictionary in item.step_nodes:
					step.time_sec = float(step.time_sec) + offset
			elif _drag_track == 2:
				owner_overlay._set_editor_cue_time(_drag_idx, new_s)
			else:
				item.time_sec = new_s
		elif _drag_mode == "resize":
			var new_e := _x_to_time(pos.x)
			if owner_overlay._editor_snap_enabled:
				new_e = snappedf(new_e, 0.5)
			if _drag_track == 0:
				var latest := float(list[_drag_idx + 1].start_sec) if _drag_idx + 1 < list.size() else dur
				var earliest := float(item.step_nodes.back().time_sec) + STEP_GAP_SEC
				item.end_sec = clampf(new_e, earliest, maxf(earliest, latest))
			elif _drag_track == 1:
				var s := float(item.get("time_sec", 0.0))
				item["duration_sec"] = clampf(new_e - s, 0.5, dur - s)
		queue_redraw()

	func _select_step(x: float) -> void:
		var distance := 10.0
		var best_turn := -1
		var best_step := -1
		for i in range(owner_overlay._editor_turns.size()):
			var steps: Array = owner_overlay._editor_turns[i].step_nodes
			for j in range(steps.size()):
				var at := float(steps[j].time_sec)
				if at < _view_start_sec or at > _view_start_sec + _view_span_sec:
					continue
				var dx := absf(x - _time_to_x(at))
				if dx <= distance:
					distance = dx
					best_turn = i
					best_step = j
		if best_turn < 0:
			return
		_drag_idx = best_turn
		_drag_step = best_step
		_drag_mode = "step"
		owner_overlay._editor_sel_track = 3
		owner_overlay._editor_sel_idx = best_turn
		owner_overlay._editor_sel_step = best_step
		owner_overlay._editor_playhead_sec = owner_overlay._editor_turns[best_turn].step_nodes[best_step].time_sec
		owner_overlay._preview_stage_at_playhead(owner_overlay._editor_playhead_sec)
		owner_overlay._sync_editor_inspector()
		queue_redraw()

	func _cue_rect(cue: Dictionary) -> Rect2:
		if float(cue.time_sec) < _view_start_sec or float(cue.time_sec) > _view_start_sec + _view_span_sec:
			return Rect2()
		var lane := 2
		match str(cue.type):
			"bg_hide":
				lane = 0
			"bg_show":
				lane = 1
		return Rect2(_time_to_x(cue.time_sec) - 5.0, _track_y(2) + 3.0 + lane * 17.0, 10.0, 15.0)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.12, 0.15, 0.96), true)
		draw_rect(Rect2(0.0, 0.0, size.x, RULER_H), Color(0.12, 0.17, 0.21, 1.0), true)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.32, 0.45, 0.48, 0.8), false, 1.5)
		if owner_overlay == null:
			return
		var font: Font = owner_overlay._ui_font
		var track_names := ["回合", "对白", "触发", "步节点"]
		for ti in range(4):
			var ty := _track_y(ti)
			draw_rect(Rect2(4.0, ty, size.x - 8.0, TRACK_H), Color(0.10, 0.15, 0.18, 0.72), true)
			if font != null:
				draw_string(font, Vector2(10.0, ty + 34.0), track_names[ti], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#9ec4be"))

		var minor_tick := maxf(0.5, ceilf(_view_span_sec / 40.0 * 2.0) / 2.0)
		for tick in range(ceili(_view_start_sec / minor_tick), floori((_view_start_sec + _view_span_sec) / minor_tick) + 1):
			var t := tick * minor_tick
			var x := _time_to_x(t)
			var major := tick % 2 == 0
			draw_line(Vector2(x, RULER_H - (10.0 if major else 5.0)), Vector2(x, RULER_H), Color("#85b5b0"), 1.5 if major else 1.0)
			if major:
				draw_line(Vector2(x, RULER_H), Vector2(x, size.y), Color(0.25, 0.34, 0.36, 0.3), 1.0)
				if font != null:
					draw_string(font, Vector2(x + 3.0, 16.0), "%ds" % int(round(t)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#cde2de"))

		for i in range(owner_overlay._editor_turns.size()):
			var turn: Dictionary = owner_overlay._editor_turns[i]
			var r := _item_rect(0, float(turn.get("start_sec", 0.0)), float(turn.get("end_sec", 4.0)))
			if not r.has_area():
				continue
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
			if not r.has_area():
				continue
			var sel := (owner_overlay._editor_sel_track == 1 and owner_overlay._editor_sel_idx == i)
			draw_rect(r, Color("#243f59"), true)
			draw_rect(r, Color("#8cd4ff") if sel else Color("#4b6f8a"), false, 2.5 if sel else 1.2)
			if font != null and r.size.x > 24.0:
				draw_string(font, Vector2(r.position.x + 5.0, r.position.y + 30.0), str(dlg.get("text", "")).left(8), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 10.0, 12, Color("#f2f6f4"))

		for i in range(owner_overlay._editor_cues.size()):
			var cue: Dictionary = owner_overlay._editor_cues[i]
			var r := _cue_rect(cue)
			if not r.has_area():
				continue
			var sel := (owner_overlay._editor_sel_track == 2 and owner_overlay._editor_sel_idx == i)
			var color := Color("#593a4e")
			if cue.type == "bg_hide":
				color = Color("#b36a50")
			elif cue.type == "bg_show":
				color = Color("#2f835f")
			draw_rect(r, color, true)
			draw_rect(r, Color("#f5b8e0") if sel else color.lightened(0.2), false, 2.0)
			if font != null:
				draw_string(font, Vector2(r.end.x + 3.0, r.position.y + 12.0), str(CUE_NAMES.get(cue.type, cue.type)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12)

		for i in range(owner_overlay._editor_turns.size()):
			var turn: Dictionary = owner_overlay._editor_turns[i]
			var steps: Array = turn.step_nodes
			for j in range(steps.size()):
				var position := Vector2(_time_to_x(steps[j].time_sec), _track_y(3) + 21.0)
				if position.x < PAD_X or position.x > size.x - 14.0:
					continue
				var tint := Color("#76d7b4") if turn.actor == "player" else Color("#e7ba73")
				var selected := owner_overlay._editor_sel_track == 3 and owner_overlay._editor_sel_idx == i and owner_overlay._editor_sel_step == j
				draw_circle(position, 6.0 if selected else 4.0, Color.WHITE if selected else tint)
				if font != null:
					draw_string(font, position + Vector2(-3.0, 22.0), str(j + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint)

		var px := _time_to_x(owner_overlay._editor_playhead_sec)
		if px >= PAD_X and px <= size.x - 14.0:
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
		"home_turns": null,
		"dialogue_cues": [],
		"timeline_cues": [],
	}
	if chart_data is Dictionary:
		var d := chart_data as Dictionary
		for k: String in ["bpm", "duration_sec", "start_time_sec", "audio_offset_sec", "bgm_path", "home_turns", "dialogue_cues", "timeline_cues"]:
			if d.has(k):
				out[k] = d[k]
	elif chart_data is Object:
		var obj := chart_data as Object
		for k: String in ["bpm", "duration_sec", "start_time_sec", "audio_offset_sec", "bgm_path", "home_turns", "dialogue_cues", "timeline_cues"]:
			if k in obj:
				out[k] = obj.get(k)
	return out


func _build_turns(raw_turns: Variant, bpm: float, total_duration: float) -> Array[Dictionary]:
	var built: Array[Dictionary] = []
	if raw_turns is Array:
		var arr := raw_turns as Array
		for i in range(arr.size()):
			var item: Variant = arr[i]
			if not item is Dictionary:
				continue
			var d := item as Dictionary
			var start_t := maxf(0.0, float(d.get("time_sec", d.get("start_sec", 0.0))))
			var end_t := float(d.get("end_sec", -1.0))
			var actor_raw := str(d.get("actor", "protagonist")).strip_edges().to_lower()
			var actor := "player" if actor_raw in ["player", "user", "you", "玩家"] else "protagonist"
			var raw_steps: Variant = d.get("step_nodes")
			var steps := clampi(int(d.get("steps", 3)), 1, 3)
			if raw_steps is Array and not raw_steps.is_empty():
				steps = mini(3, raw_steps.size())
			var mode_raw := _normalize_mode(str(d.get("mode", d.get("game", MODES[(i / 2) % MODES.size()]))))
			built.append({
				"id": str(d.get("id", "turn_%d" % (i + 1))),
				"start_sec": start_t,
				"end_sec": end_t,
				"actor": actor,
				"steps": steps,
				"step_nodes": raw_steps.duplicate(true) if raw_steps is Array else [],
				"mode": mode_raw,
			})
		built.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["start_sec"]) < float(b["start_sec"]))
		for i in range(built.size()):
			var next_start := float(built[i + 1]["start_sec"]) if i + 1 < built.size() else total_duration
			if float(built[i].end_sec) <= float(built[i].start_sec):
				built[i].end_sec = next_start
			built[i].end_sec = minf(float(built[i].end_sec), next_start)
		built = built.filter(func(turn: Dictionary) -> bool:
			return float(turn.end_sec) - float(turn.start_sec) >= 2.0 * STEP_GAP_SEC)
		for turn: Dictionary in built:
			_normalize_step_nodes(turn)
		return built

	var beat_sec := 60.0 / (bpm if is_finite(bpm) and bpm > 0.0 else 120.0)
	var turn_len := beat_sec * 8.0
	var cursor := 0.0
	var idx := 0
	while cursor <= total_duration - 2.0 * STEP_GAP_SEC:
		var next_t := minf(total_duration, cursor + turn_len)
		built.append({
			"id": "turn_%d" % (idx + 1),
			"start_sec": cursor,
			"end_sec": next_t,
			"actor": "protagonist" if (idx % 2 == 0) else "player",
			"steps": 3,
			"mode": MODES[(idx / 2) % MODES.size()],
		})
		_normalize_step_nodes(built.back())
		cursor = next_t
		idx += 1
	return built


func _normalize_step_nodes(turn: Dictionary) -> void:
	var previous := float(turn.start_sec)
	var end := float(turn.end_sec)
	var raw_steps: Array = turn.get("step_nodes", [])
	var max_steps := maxi(1, floori((end - previous + 0.00001) / STEP_GAP_SEC) - 1)
	var count := mini(int(turn.steps), max_steps)
	var nodes: Array[Dictionary] = []
	for i in range(count):
		var item: Dictionary = raw_steps[i].duplicate(true) if i < raw_steps.size() and raw_steps[i] is Dictionary else {}
		var default_time := lerpf(float(turn.start_sec), end, (float(i) + 0.5) / float(count))
		var at := float(item.get("time_sec", default_time))
		if not is_finite(at):
			at = default_time
		item.time_sec = clampf(at, previous + STEP_GAP_SEC, maxf(previous + STEP_GAP_SEC, end - (count - i) * STEP_GAP_SEC))
		item.hint = str(item.get("hint", ""))
		nodes.append(item)
		previous = item.time_sec
	turn.steps = count
	turn.step_nodes = nodes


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
			"actor": "player" if str(d.get("actor", d.get("speaker", ""))).to_lower() in ["player", "玩家"] else "protagonist",
			"home_pose": frame if HOME_POSE_LABELS.has(frame) else 0,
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
			"_source_index": i,
			"id": str(d.get("id", "cue_%d" % (i + 1))),
			"time_sec": maxf(0.0, float(d.get("time_sec", 0.0))),
			"type": str(d.get("type", "sfx")),
			"sfx": str(d.get("sfx", "none" if str(d.get("type", "")).begins_with("bg_") else "ui_click_soft")),
			"text": str(d.get("text", "")),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a._source_index) < int(b._source_index) if a.time_sec == b.time_sec else float(a.time_sec) < float(b.time_sec))
	for cue: Dictionary in out:
		cue.erase("_source_index")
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
	if _texture_cache.has(res_path):
		return _texture_cache[res_path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = ResourceLoader.load(res_path) as Texture2D
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	_texture_cache[res_path] = tex
	return tex


func _play_ui_click() -> void:
	Sfx.play_soft_click(self)

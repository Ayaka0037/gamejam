class_name HomeTurnMinigameOverlay
extends Control

signal session_finished(result: Dictionary)

const AudioClockScript = preload("res://scripts/core/audio_clock.gd")

const UI_FONT_PATH := "res://assets/fonts/KeinanMaruPopJP.ttf"
const UI_FONT_FALLBACK_PATH := "res://assets/fonts/KeinanPop.ttf"
const SHOP_FONT_FALLBACK_PATH := "res://assets/fonts/SumrSans.ttf"
const B3_ART_DIR := "res://assets/b3/"
const B3_BG_FRAMES: Array[String] = ["bg_0.png", "bg_1.png", "bg_2.png"]
const B3_DRAG_BORDER_FRAMES: Array[String] = ["drag_border.png", "drag_layer122_a.png", "drag_layer122_b.png"]
const B3_MOBIUS_LOOP_FRAMES: Array[String] = ["click_8.png", "click_loop1.png", "click_loop2.png"]

const SCREEN_SIZE := Vector2(1040.0, 720.0)
const PANEL_RECT := Rect2(200.0, 118.0, 640.0, 484.0)
const BOARD_RECT := Rect2(24.0, 126.0, 592.0, 244.0)

const MODES: Array[String] = ["hopscotch", "sofa_corner", "mobius"]
const MODE_TITLES := {
	"hopscotch": "跳房子",
	"sofa_corner": "沙发过转角",
	"mobius": "莫比乌斯环",
}
const MODE_STEP_LABELS := {
	"hopscotch": ["跳 1", "跳 2", "跳 3"],
	"sofa_corner": ["直推", "转角", "推进"],
	"mobius": ["节点 ①", "节点 ②", "节点 ③"],
}

const COLOR_BG_DIM := Color(0.05, 0.06, 0.08, 0.30)
const COLOR_PANEL_BG := Color(0.11, 0.14, 0.15, 0.94)
const COLOR_BORDER_PROTAGONIST := Color("#e6b667")
const COLOR_BORDER_PLAYER := Color("#6ee7b7")
const COLOR_BORDER_IDLE := Color("#5c6f70")
const COLOR_INK := Color("#f5eddb")
const COLOR_MUTED := Color("#b7c4be")
const COLOR_ACCENT_GOLD := Color("#f3c76b")
const COLOR_ACCENT_MINT := Color("#74e4b8")
const COLOR_ACCENT_DONE := Color("#88c999")
const COLOR_ACCENT_AUTO := Color("#d89c60")

var _audio_clock: Node
var _panel: Panel
var _panel_style: StyleBoxFlat
var _bg_art_rect: TextureRect
var _bg_cyan_wash: ColorRect
var _flash_overlay: ColorRect
var _title_label: Label
var _mode_buttons: Dictionary = {}
var _pause_button: Button
var _turn_badge: Label
var _turn_badge_panel: Panel
var _turn_badge_style: StyleBoxFlat
var _turn_timer_label: Label
var _turn_progress_bar: ProgressBar
var _board_canvas: Control
var _step_buttons: Array[Button] = []
var _status_label: Label
var _song_progress_bar: ProgressBar
var _song_time_label: Label
var _pause_mask: ColorRect
var _pause_mask_label: Label

var _b3_tex_cache: Dictionary = {}
var _session_progress: float = 0.0
var _mobius_frame_step: int = 0
var _last_bg_frame_idx: int = -1

var _initialized: bool = false
var _session_active: bool = false
var _is_paused: bool = false
var _total_duration_sec: float = 32.0
var _bpm: float = 120.0
var _turns: Array[Dictionary] = []
var _current_turn_index: int = -1
var _active_mode: String = "hopscotch"
var _manual_mode_override: String = ""

var _current_turn_steps: int = 3
var _completed_in_turn: int = 0
var _step_states: Array[String] = ["pending", "pending", "pending"]
var _protagonist_next_demo_step: int = 0
var _turn_locked_early: bool = false

var _total_player_steps: int = 0
var _player_completed_steps: int = 0
var _auto_filled_steps: int = 0
var _handoff_flash: float = 0.0
var _anim_clock: float = 0.0
var _shake_timer: float = 0.0
var _shake_btn_index: int = -1


class _BoardCanvas extends Control:
	var owner_overlay: HomeTurnMinigameOverlay

	func _draw() -> void:
		if owner_overlay != null:
			owner_overlay._draw_board(self)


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
	_build_ui()
	hide()
	set_process(false)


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
	var t := Theme.new()
	t.default_font = font_to_use
	t.default_font_size = 18
	theme = t


func _setup_audio_clock() -> void:
	_audio_clock = AudioClockScript.new()
	_audio_clock.name = "HomeTurnAudioClock"
	add_child(_audio_clock)
	_audio_clock.track_finished.connect(_on_track_finished)


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.name = "DimBackdrop"
	dim.position = Vector2.ZERO
	dim.size = SCREEN_SIZE
	dim.color = COLOR_BG_DIM
	dim.mouse_filter = MOUSE_FILTER_STOP
	add_child(dim)

	_panel = Panel.new()
	_panel.name = "MinigamePanel"
	_panel.position = PANEL_RECT.position
	_panel.size = PANEL_RECT.size
	_panel.mouse_filter = MOUSE_FILTER_STOP
	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = COLOR_PANEL_BG
	_panel_style.border_color = COLOR_BORDER_IDLE
	_panel_style.set_border_width_all(4)
	_panel_style.set_corner_radius_all(14)
	_panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.48)
	_panel_style.shadow_size = 14
	_panel.add_theme_stylebox_override("panel", _panel_style)
	add_child(_panel)

	# 第三大关手绘黑板背景（随进度逐渐变为青色）
	_bg_art_rect = TextureRect.new()
	_bg_art_rect.name = "B3BgArt"
	_bg_art_rect.position = Vector2(4.0, 4.0)
	_bg_art_rect.size = PANEL_RECT.size - Vector2(8.0, 8.0)
	_bg_art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_art_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_bg_art_rect.mouse_filter = MOUSE_FILTER_IGNORE
	_bg_art_rect.texture = _load_b3_tex(B3_BG_FRAMES[0])
	_bg_art_rect.visible = (_bg_art_rect.texture != null)
	_panel.add_child(_bg_art_rect)

	_bg_cyan_wash = ColorRect.new()
	_bg_cyan_wash.name = "B3CyanWash"
	_bg_cyan_wash.position = Vector2(4.0, 4.0)
	_bg_cyan_wash.size = PANEL_RECT.size - Vector2(8.0, 8.0)
	_bg_cyan_wash.color = Color(0.14, 0.76, 0.84, 0.0)
	_bg_cyan_wash.mouse_filter = MOUSE_FILTER_IGNORE
	_panel.add_child(_bg_cyan_wash)

	_flash_overlay = ColorRect.new()
	_flash_overlay.name = "HandoffFlash"
	_flash_overlay.position = Vector2(4.0, 4.0)
	_flash_overlay.size = PANEL_RECT.size - Vector2(8.0, 8.0)
	_flash_overlay.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash_overlay.mouse_filter = MOUSE_FILTER_IGNORE
	_panel.add_child(_flash_overlay)

	# 顶部标题 + 模式切换 + 暂停按钮
	_title_label = _make_label(_panel, "TitleLabel", "值班室回合 · 跳房子", Rect2(20, 14, 240, 32), 20, COLOR_INK)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	var mode_x := 256.0
	for mode_key: String in MODES:
		var btn := _make_styled_button(_panel, "Mode_%s" % mode_key, str(MODE_TITLES[mode_key]), Rect2(mode_x, 14, 92, 30), 13)
		btn.pressed.connect(_on_mode_button_pressed.bind(mode_key))
		_mode_buttons[mode_key] = btn
		mode_x += 96.0

	_pause_button = _make_styled_button(_panel, "PauseButton", "暂停", Rect2(552, 14, 68, 30), 15)
	_pause_button.pressed.connect(_toggle_pause)

	# 回合归属栏 + 回合倒计时进度条
	_turn_badge_panel = Panel.new()
	_turn_badge_panel.name = "TurnBadgePanel"
	_turn_badge_panel.position = Vector2(24, 56)
	_turn_badge_panel.size = Vector2(148, 38)
	_turn_badge_panel.mouse_filter = MOUSE_FILTER_IGNORE
	_turn_badge_style = StyleBoxFlat.new()
	_turn_badge_style.bg_color = Color(0.24, 0.22, 0.16, 0.95)
	_turn_badge_style.border_color = COLOR_BORDER_PROTAGONIST
	_turn_badge_style.set_border_width_all(2)
	_turn_badge_style.set_corner_radius_all(8)
	_turn_badge_panel.add_theme_stylebox_override("panel", _turn_badge_style)
	_panel.add_child(_turn_badge_panel)

	_turn_badge = _make_label(_turn_badge_panel, "TurnBadgeLabel", "主角回合", Rect2(0, 0, 148, 38), 19, COLOR_ACCENT_GOLD)
	_turn_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_turn_timer_label = _make_label(_panel, "TurnTimerLabel", "交接倒计时 4.0s", Rect2(184, 54, 432, 22), 14, COLOR_MUTED)
	_turn_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_turn_progress_bar = _make_progress_bar(_panel, "TurnProgressBar", Rect2(184, 78, 432, 16), COLOR_ACCENT_GOLD)

	# 中央小游戏棋盘
	var board_frame := Panel.new()
	board_frame.name = "BoardFrame"
	board_frame.position = BOARD_RECT.position
	board_frame.size = BOARD_RECT.size
	board_frame.mouse_filter = MOUSE_FILTER_IGNORE
	var board_style := StyleBoxFlat.new()
	board_style.bg_color = Color(0.06, 0.10, 0.11, 0.42)
	board_style.border_color = Color(0.38, 0.50, 0.49, 0.85)
	board_style.set_border_width_all(2)
	board_style.set_corner_radius_all(10)
	board_frame.add_theme_stylebox_override("panel", board_style)
	_panel.add_child(board_frame)

	var canvas := _BoardCanvas.new()
	canvas.owner_overlay = self
	canvas.name = "BoardCanvas"
	canvas.position = Vector2.ZERO
	canvas.size = BOARD_RECT.size
	canvas.mouse_filter = MOUSE_FILTER_IGNORE
	board_frame.add_child(canvas)
	_board_canvas = canvas

	# 3 个小按键（固定数量，按当前模式自动重排坐标与文案）
	_step_buttons.clear()
	for idx in range(3):
		var step_btn := _make_styled_button(board_frame, "StepButton%d" % (idx + 1), "步骤 %d" % (idx + 1), Rect2(0, 0, 96, 44), 16)
		step_btn.pressed.connect(_on_step_button_pressed.bind(idx))
		_step_buttons.append(step_btn)

	# 状态提示文本
	_status_label = _make_label(_panel, "StatusLabel", "准备开始……", Rect2(24, 380, 592, 32), 17, COLOR_INK)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# 底部歌曲总进度条
	var song_caption := _make_label(_panel, "SongCaption", "歌曲总进度", Rect2(24, 420, 120, 22), 14, COLOR_MUTED)
	song_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_song_time_label = _make_label(_panel, "SongTimeLabel", "00:00 / 00:32", Rect2(456, 420, 160, 22), 14, COLOR_MUTED)
	_song_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_song_progress_bar = _make_progress_bar(_panel, "SongProgressBar", Rect2(24, 446, 592, 18), Color("#90b8d8"))

	# 暂停遮罩（覆盖棋盘区域）
	_pause_mask = ColorRect.new()
	_pause_mask.name = "PauseMask"
	_pause_mask.position = BOARD_RECT.position
	_pause_mask.size = BOARD_RECT.size
	_pause_mask.color = Color(0.05, 0.07, 0.08, 0.72)
	_pause_mask.mouse_filter = MOUSE_FILTER_STOP
	_pause_mask.hide()
	_panel.add_child(_pause_mask)

	_pause_mask_label = _make_label(_pause_mask, "PauseMaskLabel", "已暂停（音乐与回合计时已冻结）", Rect2(0, 0, BOARD_RECT.size.x, BOARD_RECT.size.y), 21, COLOR_INK)
	_pause_mask_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_layout_step_buttons_for_mode(_active_mode)


func start_session(chart_data: Variant = null, audio_stream: AudioStream = null) -> void:
	_ensure_initialized()
	_session_active = false
	_is_paused = false
	_manual_mode_override = ""
	_current_turn_index = -1
	_completed_in_turn = 0
	_protagonist_next_demo_step = 0
	_turn_locked_early = false
	_total_player_steps = 0
	_player_completed_steps = 0
	_auto_filled_steps = 0
	_handoff_flash = 0.0
	_anim_clock = 0.0
	_shake_timer = 0.0
	_shake_btn_index = -1
	_session_progress = 0.0
	_mobius_frame_step = 0
	_last_bg_frame_idx = -1
	_pause_button.text = "暂停"
	_pause_mask.hide()

	var parsed := _extract_chart_info(chart_data)
	_bpm = float(parsed.get("bpm", 120.0))
	if not is_finite(_bpm) or _bpm <= 0.0:
		_bpm = 120.0
	var audio_offset: float = float(parsed.get("audio_offset_sec", 0.0))
	var bgm_path: String = str(parsed.get("bgm_path", ""))
	var chart_dur: float = float(parsed.get("duration_sec", 0.0))

	var resolved_stream: AudioStream = audio_stream
	if resolved_stream == null and not bgm_path.is_empty():
		resolved_stream = AudioClockScript.load_audio_from_any_path(bgm_path)

	if resolved_stream != null and is_finite(resolved_stream.get_length()) and resolved_stream.get_length() > 0.0:
		_audio_clock.setup_stream(resolved_stream, audio_offset)
		_total_duration_sec = resolved_stream.get_length()
	else:
		_total_duration_sec = chart_dur if is_finite(chart_dur) and chart_dur > 0.0 else 32.0
		_audio_clock.setup("", _total_duration_sec, audio_offset)

	_turns = _build_turns(parsed.get("home_turns", []), _bpm, _total_duration_sec)
	for turn: Dictionary in _turns:
		if str(turn.get("actor", "protagonist")) == "player":
			_total_player_steps += int(turn.get("steps", 3))

	show()
	_session_active = true
	set_process(true)
	_audio_clock.start()
	_enter_turn(0, false)
	_update_song_progress_ui(0.0)
	_update_b3_background_visual()


func stop_session() -> void:
	_session_active = false
	_is_paused = false
	if _audio_clock != null:
		_audio_clock.stop_and_reset()
	set_process(false)
	hide()


func _process(delta: float) -> void:
	if not _session_active:
		return
	if _is_paused:
		return

	_anim_clock += delta
	if _handoff_flash > 0.0:
		_handoff_flash = maxf(0.0, _handoff_flash - delta * 2.4)
		_flash_overlay.color.a = _handoff_flash * 0.22
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		if _shake_timer <= 0.0:
			_shake_btn_index = -1
			_layout_step_buttons_for_mode(_active_mode)

	var song_time: float = _audio_clock.get_song_time_sec()
	_update_song_progress_ui(song_time)
	_update_b3_background_visual()

	if song_time >= _total_duration_sec:
		_finish_session_now()
		return

	var target_idx := _find_turn_index_at(song_time)
	if target_idx != _current_turn_index and target_idx >= 0:
		_resolve_previous_turn_before_handoff()
		_enter_turn(target_idx, true)

	if _current_turn_index >= 0 and _current_turn_index < _turns.size():
		var turn: Dictionary = _turns[_current_turn_index]
		var start_t: float = float(turn.get("start_sec", 0.0))
		var end_t: float = float(turn.get("end_sec", _total_duration_sec))
		var span: float = maxf(0.05, end_t - start_t)
		var local_t: float = clampf(song_time - start_t, 0.0, span)
		var remain: float = maxf(0.0, end_t - song_time)
		_turn_progress_bar.value = clampf(local_t / span * 100.0, 0.0, 100.0)
		_turn_timer_label.text = "交接倒计时 %.1fs" % remain

		if str(turn.get("actor", "protagonist")) == "protagonist":
			_update_protagonist_demo(local_t, span)

	if _board_canvas != null:
		_board_canvas.queue_redraw()


func _on_track_finished() -> void:
	if _session_active:
		_finish_session_now()


func _toggle_pause() -> void:
	if not _session_active:
		return
	_is_paused = not _is_paused
	_audio_clock.set_paused(_is_paused)
	_pause_button.text = "继续" if _is_paused else "暂停"
	_pause_mask.visible = _is_paused
	_refresh_step_buttons()


func _on_mode_button_pressed(mode_key: String) -> void:
	if not _session_active:
		return
	_manual_mode_override = mode_key
	_apply_mode(mode_key)


func _apply_mode(mode_key: String) -> void:
	if not MODES.has(mode_key):
		mode_key = "hopscotch"
	_active_mode = mode_key
	_title_label.text = "值班室回合 · %s" % str(MODE_TITLES.get(mode_key, "跳房子"))
	for k: String in _mode_buttons:
		var b: Button = _mode_buttons[k]
		var active := (k == mode_key)
		var sb := _make_button_style(
			Color("#36534b") if active else Color("#1e292b"),
			COLOR_ACCENT_MINT if active else Color("#4a5d5f"),
			2 if active else 1
		)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", _make_button_style(Color("#41665c"), COLOR_ACCENT_MINT, 2))
		b.add_theme_color_override("font_color", COLOR_INK if active else COLOR_MUTED)
	_layout_step_buttons_for_mode(mode_key)
	_refresh_step_buttons()
	if _board_canvas != null:
		_board_canvas.queue_redraw()


func _enter_turn(turn_index: int, play_handoff_cue: bool) -> void:
	if turn_index < 0 or turn_index >= _turns.size():
		return
	_current_turn_index = turn_index
	var turn: Dictionary = _turns[turn_index]
	var actor: String = str(turn.get("actor", "protagonist"))
	_current_turn_steps = clampi(int(turn.get("steps", 3)), 1, 3)
	_completed_in_turn = 0
	_protagonist_next_demo_step = 0
	_turn_locked_early = false
	_step_states = []
	for i in range(3):
		_step_states.append("pending" if i < _current_turn_steps else "unused")

	var mode_for_turn: String = _manual_mode_override if not _manual_mode_override.is_empty() else str(turn.get("mode", "hopscotch"))
	_apply_mode(mode_for_turn)

	var is_player := (actor == "player")
	if is_player:
		_panel_style.border_color = COLOR_BORDER_PLAYER
		_turn_badge_style.border_color = COLOR_BORDER_PLAYER
		_turn_badge_style.bg_color = Color(0.11, 0.25, 0.22, 0.96)
		_turn_badge.text = "你的回合"
		_turn_badge.add_theme_color_override("font_color", COLOR_ACCENT_MINT)
		_set_bar_fill_color(_turn_progress_bar, COLOR_ACCENT_MINT)
		_status_label.text = "轮到你了！用鼠标依次点击 %d 个高亮小按键" % _current_turn_steps
		_flash_overlay.color = Color(COLOR_BORDER_PLAYER.r, COLOR_BORDER_PLAYER.g, COLOR_BORDER_PLAYER.b, 0.24)
	else:
		_panel_style.border_color = COLOR_BORDER_PROTAGONIST
		_turn_badge_style.border_color = COLOR_BORDER_PROTAGONIST
		_turn_badge_style.bg_color = Color(0.25, 0.21, 0.13, 0.96)
		_turn_badge.text = "主角回合"
		_turn_badge.add_theme_color_override("font_color", COLOR_ACCENT_GOLD)
		_set_bar_fill_color(_turn_progress_bar, COLOR_ACCENT_GOLD)
		_status_label.text = "主角先行动演示中，请留意换手拍……"
		_flash_overlay.color = Color(COLOR_BORDER_PROTAGONIST.r, COLOR_BORDER_PROTAGONIST.g, COLOR_BORDER_PROTAGONIST.b, 0.20)

	if play_handoff_cue:
		_handoff_flash = 1.0
		_audio_clock.play_sfx("prop_good" if is_player else "start")

	_refresh_step_buttons()
	if _board_canvas != null:
		_board_canvas.queue_redraw()


func _resolve_previous_turn_before_handoff() -> void:
	if _current_turn_index < 0 or _current_turn_index >= _turns.size():
		return
	var prev_turn: Dictionary = _turns[_current_turn_index]
	if str(prev_turn.get("actor", "protagonist")) != "player":
		return
	var remaining := _current_turn_steps - _completed_in_turn
	if remaining > 0:
		for i in range(_completed_in_turn, _current_turn_steps):
			_step_states[i] = "auto_filled"
		_auto_filled_steps += remaining
		_completed_in_turn = _current_turn_steps


func _update_protagonist_demo(local_t: float, span: float) -> void:
	if _protagonist_next_demo_step >= _current_turn_steps:
		return
	var step_fraction := (float(_protagonist_next_demo_step) + 0.55) / float(_current_turn_steps + 0.5)
	if local_t >= span * step_fraction:
		_step_states[_protagonist_next_demo_step] = "done_protagonist"
		_completed_in_turn = _protagonist_next_demo_step + 1
		_protagonist_next_demo_step += 1
		if _active_mode == "mobius":
			_mobius_frame_step += 1
		_audio_clock.play_sfx("lever")
		_status_label.text = "主角完成演示 %d / %d" % [_completed_in_turn, _current_turn_steps]
		_refresh_step_buttons()
		if _board_canvas != null:
			_board_canvas.queue_redraw()


func _on_step_button_pressed(step_idx: int) -> void:
	if not _session_active or _is_paused or _turn_locked_early:
		return
	if _current_turn_index < 0 or _current_turn_index >= _turns.size():
		return
	var turn: Dictionary = _turns[_current_turn_index]
	if str(turn.get("actor", "protagonist")) != "player":
		return
	if step_idx >= _current_turn_steps:
		return
	if step_idx != _completed_in_turn:
		_shake_btn_index = _completed_in_turn
		_shake_timer = 0.20
		_status_label.text = "请先点击第 %d 步高亮按键" % (_completed_in_turn + 1)
		_audio_clock.play_sfx("lever")
		return

	_step_states[step_idx] = "done_player"
	_completed_in_turn += 1
	_player_completed_steps += 1
	if _active_mode == "mobius":
		_mobius_frame_step += 1
	_audio_clock.play_sfx("hit")

	if _completed_in_turn >= _current_turn_steps:
		_turn_locked_early = true
		_status_label.text = "本轮已完成！等待交接拍……"
	else:
		_status_label.text = "漂亮！已完成 %d / %d，继续下一步" % [_completed_in_turn, _current_turn_steps]

	_refresh_step_buttons()
	if _board_canvas != null:
		_board_canvas.queue_redraw()


func _finish_session_now() -> void:
	if not _session_active:
		return
	_session_active = false
	set_process(false)
	_audio_clock.stop_and_reset()

	# 曲尾若仍有未完成步骤，主角即时补齐剩余部分（不等待动画、不循环、不设过关门槛）
	if _current_turn_index >= 0 and _current_turn_index < _turns.size():
		var last_turn: Dictionary = _turns[_current_turn_index]
		if str(last_turn.get("actor", "protagonist")) == "player":
			var remaining := _current_turn_steps - _completed_in_turn
			if remaining > 0:
				for i in range(_completed_in_turn, _current_turn_steps):
					_step_states[i] = "auto_filled"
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
	hide()
	session_finished.emit(result)


func _layout_step_buttons_for_mode(mode_key: String) -> void:
	var labels: Array = MODE_STEP_LABELS.get(mode_key, ["步 1", "步 2", "步 3"])
	var positions: Array[Vector2] = []
	match mode_key:
		"hopscotch":
			positions = [
				Vector2(86.0, 118.0),
				Vector2(248.0, 96.0),
				Vector2(410.0, 118.0),
			]
		"sofa_corner":
			positions = [
				Vector2(96.0, 168.0),
				Vector2(248.0, 146.0),
				Vector2(382.0, 56.0),
			]
		"mobius":
			positions = [
				Vector2(82.0, 102.0),
				Vector2(248.0, 102.0),
				Vector2(414.0, 102.0),
			]
		_:
			positions = [
				Vector2(86.0, 110.0),
				Vector2(248.0, 110.0),
				Vector2(410.0, 110.0),
			]

	for i in range(_step_buttons.size()):
		var btn: Button = _step_buttons[i]
		btn.position = positions[i]
		btn.size = Vector2(96.0, 44.0)
		btn.text = str(labels[i]) if i < labels.size() else "步 %d" % (i + 1)


func _refresh_step_buttons() -> void:
	var is_player_turn := false
	if _current_turn_index >= 0 and _current_turn_index < _turns.size():
		is_player_turn = str(_turns[_current_turn_index].get("actor", "protagonist")) == "player"

	for i in range(_step_buttons.size()):
		var btn: Button = _step_buttons[i]
		var state: String = _step_states[i] if i < _step_states.size() else "unused"
		btn.visible = (state != "unused")
		if not btn.visible:
			continue
		var is_next_target := is_player_turn and not _turn_locked_early and not _is_paused and (i == _completed_in_turn)
		btn.disabled = (not is_player_turn) or _turn_locked_early or _is_paused or (state != "pending")

		var bg := Color("#1c2628")
		var border := Color("#4b5f61")
		var border_w := 2
		var font_col := COLOR_MUTED

		if state == "done_player":
			bg = Color("#244c3d")
			border = COLOR_ACCENT_MINT
			border_w = 3
			font_col = Color("#eafff6")
		elif state == "done_protagonist":
			bg = Color("#4d3c1e")
			border = COLOR_ACCENT_GOLD
			border_w = 3
			font_col = Color("#fff4d4")
		elif state == "auto_filled":
			bg = Color("#463120")
			border = COLOR_ACCENT_AUTO
			border_w = 2
			font_col = Color("#ffe5c8")
		elif is_next_target:
			bg = Color("#24574a")
			border = Color("#96ffd6")
			border_w = 3
			font_col = Color.WHITE

		var normal_sb := _make_button_style(bg, border, border_w)
		btn.add_theme_stylebox_override("normal", normal_sb)
		btn.add_theme_stylebox_override("disabled", normal_sb)
		btn.add_theme_stylebox_override("hover", _make_button_style(bg.lightened(0.14), border.lightened(0.12), border_w))
		btn.add_theme_stylebox_override("pressed", _make_button_style(bg.darkened(0.10), Color.WHITE, border_w))
		btn.add_theme_color_override("font_color", font_col)
		btn.add_theme_color_override("font_disabled_color", font_col)


func _draw_board(canvas: Control) -> void:
	var w := canvas.size.x
	var h := canvas.size.y
	match _active_mode:
		"hopscotch":
			_draw_hopscotch_board(canvas, w, h)
		"sofa_corner":
			_draw_sofa_corner_board(canvas, w, h)
		"mobius":
			_draw_mobius_board(canvas, w, h)


func _draw_hopscotch_board(canvas: Control, w: float, h: float) -> void:
	var hop_board_tex := _load_b3_tex("hop_turn.png")
	if hop_board_tex != null:
		var title_tex := _load_b3_tex("hop_layer117_b.png")
		if title_tex != null:
			_draw_tex_fit(canvas, title_tex, Rect2(w * 0.16, 4.0, w * 0.68, 34.0), Color(0.95, 0.99, 0.96, 0.92))
		var accent_tex := _load_b3_tex("hop_grid.png")
		if accent_tex != null:
			_draw_tex_fit(canvas, accent_tex, Rect2(20.0, 44.0, w - 40.0, h - 52.0), Color(0.82, 0.96, 0.92, 0.55))

		var board_tint := Color(0.84, 1.0, 0.94, 0.96) if _is_player_turn() else Color(1.0, 0.94, 0.80, 0.96)
		var board_dst := _draw_tex_fit(canvas, hop_board_tex, Rect2(44.0, 46.0, w - 88.0, h - 58.0), board_tint)

		# 步骤完成光晕反馈
		var step_centers: Array[Vector2] = [
			Vector2(board_dst.position.x + board_dst.size.x * 0.24, board_dst.position.y + board_dst.size.y * 0.56),
			Vector2(board_dst.position.x + board_dst.size.x * 0.50, board_dst.position.y + board_dst.size.y * 0.44),
			Vector2(board_dst.position.x + board_dst.size.x * 0.76, board_dst.position.y + board_dst.size.y * 0.54),
		]
		for step_i in range(mini(step_centers.size(), _step_states.size())):
			var st: String = _step_states[step_i]
			if st == "done_player":
				canvas.draw_circle(step_centers[step_i], 30.0, Color(COLOR_ACCENT_MINT.r, COLOR_ACCENT_MINT.g, COLOR_ACCENT_MINT.b, 0.24))
			elif st == "done_protagonist":
				canvas.draw_circle(step_centers[step_i], 30.0, Color(COLOR_ACCENT_GOLD.r, COLOR_ACCENT_GOLD.g, COLOR_ACCENT_GOLD.b, 0.24))

		# 跳房子小人沿格子前进
		var pawn_tex := _load_b3_tex("hop_forward.png")
		var pawn_anchors: Array[Vector2] = [
			Vector2(board_dst.position.x + board_dst.size.x * 0.12, board_dst.position.y + board_dst.size.y * 0.54),
			step_centers[0],
			step_centers[1],
			Vector2(board_dst.position.x + board_dst.size.x * 0.86, board_dst.position.y + board_dst.size.y * 0.50),
		]
		var pawn_pos: Vector2 = pawn_anchors[clampi(_completed_in_turn, 0, pawn_anchors.size() - 1)]
		var bounce_y := -absf(sin(_anim_clock * 5.2)) * 6.0
		if pawn_tex != null:
			_draw_tex_fit(canvas, pawn_tex, Rect2(pawn_pos + Vector2(-24.0, -34.0 + bounce_y), Vector2(48.0, 68.0)), Color.WHITE)
		else:
			canvas.draw_circle(pawn_pos + Vector2(0.0, bounce_y), 10.0, COLOR_ACCENT_MINT if _is_player_turn() else COLOR_ACCENT_GOLD)
		return

	# 回退：矢量跳房子格子排布
	var boxes := [
		Rect2(34, 88, 66, 74),
		Rect2(106, 72, 114, 102),
		Rect2(226, 58, 140, 114),
		Rect2(372, 72, 148, 102),
		Rect2(526, 88, 42, 74),
	]
	for idx in range(boxes.size()):
		var r: Rect2 = boxes[idx]
		var fill := Color(0.15, 0.20, 0.21, 0.72)
		var stroke := Color(0.55, 0.66, 0.64, 0.65)
		if idx >= 1 and idx <= 3:
			var step_i := idx - 1
			if step_i < _step_states.size():
				if _step_states[step_i] == "done_player":
					fill = Color(0.16, 0.36, 0.29, 0.85)
					stroke = COLOR_ACCENT_MINT
				elif _step_states[step_i] == "done_protagonist":
					fill = Color(0.36, 0.28, 0.14, 0.85)
					stroke = COLOR_ACCENT_GOLD
		canvas.draw_rect(r, fill, true)
		canvas.draw_rect(r, stroke, false, 2.5)
	var line_col := Color(0.82, 0.88, 0.84, 0.35)
	canvas.draw_line(Vector2(66, 42), Vector2(w - 66, 42), line_col, 2.0)
	var progress_x := lerpf(78.0, w - 78.0, float(_completed_in_turn) / float(maxi(1, _current_turn_steps)))
	canvas.draw_circle(Vector2(progress_x, 42), 8.0, COLOR_ACCENT_MINT if _is_player_turn() else COLOR_ACCENT_GOLD)


func _draw_sofa_corner_board(canvas: Control, w: float, h: float) -> void:
	var boil_idx := int(floor(_anim_clock * 3.5)) % B3_DRAG_BORDER_FRAMES.size()
	var border_tex := _load_b3_tex(B3_DRAG_BORDER_FRAMES[boil_idx])
	if border_tex == null:
		border_tex = _load_b3_tex("drag_border.png")
	if border_tex != null:
		# L 形走廊内底浅色衬底，让黑色手绘边框更清晰
		var frame_box := Rect2(w * 0.26, 8.0, w * 0.48, h - 16.0)
		var fitted := _compute_fit_rect(border_tex.get_size(), frame_box)
		var l_tint := Color(0.56, 0.84, 0.82, 0.20) if _is_player_turn() else Color(0.86, 0.78, 0.56, 0.18)
		var l_poly := PackedVector2Array([
			fitted.position + Vector2(fitted.size.x * 0.08, fitted.size.y * 0.04),
			fitted.position + Vector2(fitted.size.x * 0.96, fitted.size.y * 0.16),
			fitted.position + Vector2(fitted.size.x * 0.90, fitted.size.y * 0.96),
			fitted.position + Vector2(fitted.size.x * 0.52, fitted.size.y * 0.90),
			fitted.position + Vector2(fitted.size.x * 0.55, fitted.size.y * 0.52),
			fitted.position + Vector2(fitted.size.x * 0.03, fitted.size.y * 0.43),
		])
		canvas.draw_colored_polygon(l_poly, l_tint)
		canvas.draw_texture_rect(border_tex, fitted, false, Color.WHITE)

		# 左下角手绘提示“拖过去试试？”
		var hint_tex := _load_b3_tex("drag_layer125.png")
		if hint_tex != null:
			_draw_tex_fit(canvas, hint_tex, Rect2(20.0, 14.0, 152.0, 56.0), Color(0.86, 0.98, 0.93, 0.88))

		# 沙发块随步骤沿 L 形转角滑动旋转
		var piece_tex := _load_b3_tex("drag_piece.png")
		var sofa_anchors: Array[Vector2] = [
			fitted.position + Vector2(fitted.size.x * 0.30, fitted.size.y * 0.24),
			fitted.position + Vector2(fitted.size.x * 0.62, fitted.size.y * 0.29),
			fitted.position + Vector2(fitted.size.x * 0.74, fitted.size.y * 0.52),
			fitted.position + Vector2(fitted.size.x * 0.72, fitted.size.y * 0.78),
		]
		var sofa_angles: Array[float] = [0.08, 0.36, 1.12, 1.54]
		var step_idx := clampi(_completed_in_turn, 0, sofa_anchors.size() - 1)
		var sofa_pos: Vector2 = sofa_anchors[step_idx]
		var sofa_angle: float = sofa_angles[step_idx]
		var accent := COLOR_ACCENT_MINT if _is_player_turn() else COLOR_ACCENT_GOLD
		var piece_tint := Color.WHITE.lerp(accent, 0.28)
		if piece_tex != null:
			var piece_sz := Vector2(104.0, 48.0)
			canvas.draw_set_transform(sofa_pos, sofa_angle, Vector2.ONE)
			canvas.draw_texture_rect(piece_tex, Rect2(-piece_sz * 0.5, piece_sz), false, piece_tint)
			canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			canvas.draw_rect(Rect2(sofa_pos - Vector2(22, 12), Vector2(44, 24)), accent, true)
		return

	# 回退：矢量 L 形走廊墙体与转角路径
	var wall_fill := Color(0.14, 0.19, 0.21, 0.88)
	var wall_edge := Color(0.62, 0.72, 0.70, 0.75)
	var corridor_h := Rect2(44, 140, 396, 84)
	var corridor_v := Rect2(336, 26, 188, 198)
	canvas.draw_rect(corridor_h, wall_fill, true)
	canvas.draw_rect(corridor_v, wall_fill, true)
	var pts := PackedVector2Array([
		Vector2(44, 224),
		Vector2(524, 224),
		Vector2(524, 26),
		Vector2(336, 26),
		Vector2(336, 140),
		Vector2(44, 140),
		Vector2(44, 224),
	])
	canvas.draw_polyline(pts, wall_edge, 3.0)
	var path_pts := PackedVector2Array([
		Vector2(90, 182),
		Vector2(296, 182),
		Vector2(430, 152),
		Vector2(430, 68),
	])
	canvas.draw_polyline(path_pts, Color(0.88, 0.82, 0.62, 0.55), 3.0)
	var sofa_positions := [
		Vector2(74, 182),
		Vector2(210, 182),
		Vector2(356, 166),
		Vector2(430, 44),
	]
	var fallback_pos: Vector2 = sofa_positions[clampi(_completed_in_turn, 0, sofa_positions.size() - 1)]
	var sofa_col := COLOR_ACCENT_MINT if _is_player_turn() else COLOR_ACCENT_GOLD
	canvas.draw_rect(Rect2(fallback_pos - Vector2(22, 12), Vector2(44, 24)), sofa_col, true)
	canvas.draw_rect(Rect2(fallback_pos - Vector2(22, 12), Vector2(44, 24)), Color.WHITE, false, 2.0)


func _draw_mobius_board(canvas: Control, w: float, h: float) -> void:
	var frame_name: String
	if _mobius_frame_step < 8:
		frame_name = "click_%d.png" % clampi(_mobius_frame_step, 0, 7)
	else:
		var loop_idx := int(floor(_anim_clock * 4.5)) % B3_MOBIUS_LOOP_FRAMES.size()
		frame_name = B3_MOBIUS_LOOP_FRAMES[loop_idx]

	var mobius_tex := _load_b3_tex(frame_name)
	if mobius_tex != null:
		var center := Vector2(w * 0.5, h * 0.50)
		var ring_col := COLOR_ACCENT_MINT if _is_player_turn() else COLOR_ACCENT_GOLD
		var pulse := 1.0 + sin(_anim_clock * 3.2) * 0.03
		canvas.draw_circle(center, 92.0 * pulse, Color(ring_col.r, ring_col.g, ring_col.b, 0.10))
		var box_w := 232.0 * pulse
		var box_h := (h - 20.0) * pulse
		var tint := Color.WHITE.lerp(ring_col, 0.16)
		_draw_tex_fit(canvas, mobius_tex, Rect2(center.x - box_w * 0.5, center.y - box_h * 0.5, box_w, box_h), tint)
		return

	# 回退：∞ 莫比乌斯闭环曲线
	var center := Vector2(w * 0.5, h * 0.50)
	var rx := 206.0
	var ry := 72.0
	var pts := PackedVector2Array()
	var segs := 72
	for i in range(segs + 1):
		var a := TAU * float(i) / float(segs)
		var x := center.x + rx * sin(a)
		var y := center.y + ry * sin(a * 2.0)
		pts.append(Vector2(x, y))
	canvas.draw_polyline(pts, Color(0.45, 0.62, 0.68, 0.45), 10.0)
	canvas.draw_polyline(pts, Color(0.84, 0.92, 0.94, 0.78), 2.5)
	var frac := float(_completed_in_turn) / float(maxi(1, _current_turn_steps))
	var phase := fmod(frac * TAU + _anim_clock * 0.55, TAU)
	var dot := Vector2(center.x + rx * sin(phase), center.y + ry * sin(phase * 2.0))
	var dot_col := COLOR_ACCENT_MINT if _is_player_turn() else COLOR_ACCENT_GOLD
	canvas.draw_circle(dot, 9.0, dot_col)
	canvas.draw_circle(dot, 4.0, Color.WHITE)


func _is_player_turn() -> bool:
	if _current_turn_index < 0 or _current_turn_index >= _turns.size():
		return false
	return str(_turns[_current_turn_index].get("actor", "protagonist")) == "player"


func _find_turn_index_at(song_time: float) -> int:
	if _turns.is_empty():
		return -1
	for i in range(_turns.size()):
		var t: Dictionary = _turns[i]
		var s: float = float(t.get("start_sec", 0.0))
		var e: float = float(t.get("end_sec", _total_duration_sec))
		if song_time >= s and song_time < e:
			return i
	return _turns.size() - 1


func _extract_chart_info(chart_data: Variant) -> Dictionary:
	var out := {
		"bpm": 120.0,
		"duration_sec": 32.0,
		"audio_offset_sec": 0.0,
		"bgm_path": "",
		"home_turns": [],
	}
	if chart_data is Dictionary:
		var d: Dictionary = chart_data as Dictionary
		if d.has("bpm"):
			out["bpm"] = float(d.get("bpm", 120.0))
		if d.has("duration_sec"):
			out["duration_sec"] = float(d.get("duration_sec", 0.0))
		if d.has("audio_offset_sec"):
			out["audio_offset_sec"] = float(d.get("audio_offset_sec", 0.0))
		if d.has("bgm_path"):
			out["bgm_path"] = str(d.get("bgm_path", ""))
		if d.has("home_turns") and d["home_turns"] is Array:
			out["home_turns"] = d["home_turns"]
	elif chart_data is Object:
		var obj: Object = chart_data as Object
		if "bpm" in obj:
			out["bpm"] = float(obj.get("bpm"))
		if "duration_sec" in obj:
			out["duration_sec"] = float(obj.get("duration_sec"))
		if "audio_offset_sec" in obj:
			out["audio_offset_sec"] = float(obj.get("audio_offset_sec"))
		if "bgm_path" in obj:
			out["bgm_path"] = str(obj.get("bgm_path"))
		if "home_turns" in obj and obj.get("home_turns") is Array:
			out["home_turns"] = obj.get("home_turns")
	return out


func _build_turns(raw_turns: Variant, bpm: float, total_duration: float) -> Array[Dictionary]:
	var built: Array[Dictionary] = []
	if raw_turns is Array and not (raw_turns as Array).is_empty():
		var arr: Array = raw_turns as Array
		for i in range(arr.size()):
			var item: Variant = arr[i]
			if not item is Dictionary:
				continue
			var d: Dictionary = item as Dictionary
			var start_t: float = float(d.get("start_sec", d.get("time_sec", 0.0)))
			var end_t: float = float(d.get("end_sec", -1.0))
			var actor_raw: String = str(d.get("actor", "protagonist")).strip_edges().to_lower()
			var actor := "player" if actor_raw in ["player", "user", "you", "玩家"] else "protagonist"
			var steps := clampi(int(d.get("steps", 3)), 1, 3)
			var mode_raw: String = str(d.get("mode", d.get("game", d.get("minigame", "")))).strip_edges().to_lower()
			if not MODES.has(mode_raw):
				mode_raw = MODES[(i / 2) % MODES.size()]
			built.append({
				"start_sec": maxf(0.0, start_t),
				"end_sec": end_t,
				"actor": actor,
				"steps": steps,
				"mode": mode_raw,
			})
		built.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a.get("start_sec", 0.0)) < float(b.get("start_sec", 0.0))
		)
		for i in range(built.size()):
			var next_start := float(built[i + 1].get("start_sec", total_duration)) if i + 1 < built.size() else total_duration
			if float(built[i].get("end_sec", -1.0)) <= float(built[i].get("start_sec", 0.0)):
				built[i]["end_sec"] = maxf(float(built[i].get("start_sec", 0.0)) + 0.5, next_start)
		if not built.is_empty():
			return built

	# 无 home_turns 时按 120 BPM（主角 8 拍 = 4.0s、玩家 8 拍 = 4.0s 交替）自动生成
	var beat_sec := 60.0 / (bpm if is_finite(bpm) and bpm > 0.0 else 120.0)
	var turn_len := beat_sec * 8.0
	var cursor := 0.0
	var idx := 0
	while cursor < total_duration - 0.05:
		var next_t := minf(total_duration, cursor + turn_len)
		var actor := "protagonist" if (idx % 2 == 0) else "player"
		var mode_key: String = MODES[(idx / 2) % MODES.size()]
		built.append({
			"start_sec": cursor,
			"end_sec": next_t,
			"actor": actor,
			"steps": 3,
			"mode": mode_key,
		})
		cursor = next_t
		idx += 1
	return built


func _update_song_progress_ui(song_time: float) -> void:
	_session_progress = clampf(song_time / maxf(0.01, _total_duration_sec), 0.0, 1.0)
	_song_progress_bar.value = _session_progress * 100.0
	_song_time_label.text = "%s / %s" % [_fmt_mmss(song_time), _fmt_mmss(_total_duration_sec)]
	var bar_col := Color("#8db69f").lerp(Color("#4ee2dc"), _session_progress)
	_set_bar_fill_color(_song_progress_bar, bar_col)


func _load_b3_tex(filename: String) -> Texture2D:
	if _b3_tex_cache.has(filename):
		return _b3_tex_cache[filename] as Texture2D
	var res_path := B3_ART_DIR + filename
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = ResourceLoader.load(res_path) as Texture2D
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	_b3_tex_cache[filename] = tex
	return tex


func _compute_fit_rect(src_size: Vector2, box: Rect2) -> Rect2:
	if src_size.x <= 0.0 or src_size.y <= 0.0 or box.size.x <= 0.0 or box.size.y <= 0.0:
		return box
	var scale_f := minf(box.size.x / src_size.x, box.size.y / src_size.y)
	var dst_size := src_size * scale_f
	var dst_pos := box.position + (box.size - dst_size) * 0.5
	return Rect2(dst_pos, dst_size)


func _draw_tex_fit(canvas: Control, tex: Texture2D, box: Rect2, modulate: Color = Color.WHITE) -> Rect2:
	if tex == null:
		return box
	var dst := _compute_fit_rect(tex.get_size(), box)
	canvas.draw_texture_rect(tex, dst, false, modulate)
	return dst


func _update_b3_background_visual() -> void:
	# 按美术备注：背景在游玩中逐渐变色，玩完变为青色，并循环 3 帧手绘沸腾线背景
	var t := clampf(_session_progress, 0.0, 1.0)
	if _turns.size() > 1 and _current_turn_index >= 0:
		var turn_frac := float(_current_turn_index) / float(maxi(1, _turns.size() - 1))
		t = maxf(t, turn_frac * 0.85)
	if _bg_art_rect != null:
		var frame_idx := int(floor(_anim_clock * 3.5)) % B3_BG_FRAMES.size()
		if frame_idx != _last_bg_frame_idx:
			_last_bg_frame_idx = frame_idx
			var bg_tex := _load_b3_tex(B3_BG_FRAMES[frame_idx])
			if bg_tex != null:
				_bg_art_rect.texture = bg_tex
				_bg_art_rect.visible = true
		var start_tint := Color(0.96, 1.0, 0.96, 0.94)
		var cyan_tint := Color(0.54, 1.18, 1.28, 0.98)
		_bg_art_rect.modulate = start_tint.lerp(cyan_tint, t)
	if _bg_cyan_wash != null:
		_bg_cyan_wash.color = Color(0.14, 0.78, 0.86, lerpf(0.0, 0.34, t))
	if _panel_style != null:
		_panel_style.bg_color = COLOR_PANEL_BG.lerp(Color(0.07, 0.28, 0.32, 0.96), t)


func _fmt_mmss(sec: float) -> String:
	var s := maxi(0, int(floor(sec)))
	return "%02d:%02d" % [s / 60, s % 60]


func _make_label(parent: Control, node_name: String, caption: String, bounds: Rect2, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.name = node_name
	lbl.text = caption
	lbl.position = bounds.position
	lbl.size = bounds.size
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	parent.add_child(lbl)
	return lbl


func _make_styled_button(parent: Control, node_name: String, caption: String, bounds: Rect2, font_size: int) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.text = caption
	btn.position = bounds.position
	btn.size = bounds.size
	btn.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", COLOR_INK)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color("#fff6d4"))
	var normal_sb := _make_button_style(Color("#202d30"), Color("#566c6f"), 2)
	btn.add_theme_stylebox_override("normal", normal_sb)
	btn.add_theme_stylebox_override("hover", _make_button_style(Color("#2d4044"), Color("#8eb4b0"), 2))
	btn.add_theme_stylebox_override("pressed", _make_button_style(Color("#385156"), COLOR_ACCENT_MINT, 2))
	btn.add_theme_stylebox_override("focus", _make_button_style(Color("#27393c"), COLOR_ACCENT_GOLD, 2))
	parent.add_child(btn)
	return btn


func _make_button_style(fill: Color, border: Color, border_w: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(8)
	return sb


func _make_progress_bar(parent: Control, node_name: String, bounds: Rect2, fill_color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.name = node_name
	bar.position = bounds.position
	bar.size = bounds.size
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 0.0
	bar.show_percentage = false
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.07, 0.09, 0.10, 0.95)
	bg.border_color = Color(0.32, 0.40, 0.42, 0.85)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("background", bg)
	_set_bar_fill_color(bar, fill_color)
	parent.add_child(bar)
	return bar


func _set_bar_fill_color(bar: ProgressBar, fill_color: Color) -> void:
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)

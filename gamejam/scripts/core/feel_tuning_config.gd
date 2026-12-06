class_name FeelTuningConfig
extends RefCounted

const DEFAULT_PATH: String = "user://feel_tuning.json"

const DEFAULT_JUDGE_WINDOW_SEC: float = 0.28
const MIN_JUDGE_WINDOW_SEC: float = 0.08
const MAX_JUDGE_WINDOW_SEC: float = 0.50

const DEFAULT_NOTE_LEAD_TIME_SEC: float = 2.0
const MIN_NOTE_LEAD_TIME_SEC: float = 0.8
const MAX_NOTE_LEAD_TIME_SEC: float = 4.0

# 正值让 BGM 领先谱面，负值让 BGM 延后。设备输出延迟由 AudioClock 单独处理。
const DEFAULT_AUDIO_OFFSET_SEC: float = 0.0
const MIN_AUDIO_OFFSET_SEC: float = -0.30
const MAX_AUDIO_OFFSET_SEC: float = 0.30

const DEFAULT_LEVER_RETURN_TIME_SEC: float = 0.16
const MIN_LEVER_RETURN_TIME_SEC: float = 0.06
const MAX_LEVER_RETURN_TIME_SEC: float = 0.40

const DEFAULT_LEVER_DRAG_THRESHOLD: float = 24.0
const MIN_LEVER_DRAG_THRESHOLD: float = 8.0
const MAX_LEVER_DRAG_THRESHOLD: float = 60.0

const DEFAULT_CAMERA_SHAKE_INTENSITY: float = 1.0
const MIN_CAMERA_SHAKE_INTENSITY: float = 0.0
const MAX_CAMERA_SHAKE_INTENSITY: float = 2.0

const DEFAULT_SPEED_LINES_INTENSITY: float = 1.0
const MIN_SPEED_LINES_INTENSITY: float = 0.0
const MAX_SPEED_LINES_INTENSITY: float = 2.0

const DEFAULT_TRAIN_SWAY_INTENSITY: float = 1.0
const MIN_TRAIN_SWAY_INTENSITY: float = 0.0
const MAX_TRAIN_SWAY_INTENSITY: float = 2.0

const DEFAULT_METRONOME_LEAD_BEATS: float = 2.0
const MIN_METRONOME_LEAD_BEATS: float = 1.0
const MAX_METRONOME_LEAD_BEATS: float = 4.0

const DEFAULT_METRONOME_SFX_ENABLED: bool = true

const DEFAULT_METRONOME_SFX_VOLUME_DB: float = -4.0
const MIN_METRONOME_SFX_VOLUME_DB: float = -24.0
const MAX_METRONOME_SFX_VOLUME_DB: float = 6.0

const DEFAULT_UI_INTRO_DURATION_SEC: float = 0.45
const MIN_UI_INTRO_DURATION_SEC: float = 0.10
const MAX_UI_INTRO_DURATION_SEC: float = 1.20

const DEFAULT_UI_ANIMATIONS_ENABLED: bool = true

# 判定与谱面
var judge_window_sec: float = DEFAULT_JUDGE_WINDOW_SEC
var note_lead_time_sec: float = DEFAULT_NOTE_LEAD_TIME_SEC
var audio_offset_sec: float = DEFAULT_AUDIO_OFFSET_SEC

# 拉杆手感
var lever_return_time_sec: float = DEFAULT_LEVER_RETURN_TIME_SEC
var lever_drag_threshold: float = DEFAULT_LEVER_DRAG_THRESHOLD

# 列车动态表现
var camera_shake_intensity: float = DEFAULT_CAMERA_SHAKE_INTENSITY
var speed_lines_intensity: float = DEFAULT_SPEED_LINES_INTENSITY
var train_sway_intensity: float = DEFAULT_TRAIN_SWAY_INTENSITY

# 节拍器
var metronome_lead_beats: float = DEFAULT_METRONOME_LEAD_BEATS
var metronome_sfx_enabled: bool = DEFAULT_METRONOME_SFX_ENABLED
var metronome_sfx_volume_db: float = DEFAULT_METRONOME_SFX_VOLUME_DB

# UI 动效
var ui_intro_duration_sec: float = DEFAULT_UI_INTRO_DURATION_SEC
var ui_animations_enabled: bool = DEFAULT_UI_ANIMATIONS_ENABLED


func reset_defaults() -> void:
	judge_window_sec = DEFAULT_JUDGE_WINDOW_SEC
	note_lead_time_sec = DEFAULT_NOTE_LEAD_TIME_SEC
	audio_offset_sec = DEFAULT_AUDIO_OFFSET_SEC
	lever_return_time_sec = DEFAULT_LEVER_RETURN_TIME_SEC
	lever_drag_threshold = DEFAULT_LEVER_DRAG_THRESHOLD
	camera_shake_intensity = DEFAULT_CAMERA_SHAKE_INTENSITY
	speed_lines_intensity = DEFAULT_SPEED_LINES_INTENSITY
	train_sway_intensity = DEFAULT_TRAIN_SWAY_INTENSITY
	metronome_lead_beats = DEFAULT_METRONOME_LEAD_BEATS
	metronome_sfx_enabled = DEFAULT_METRONOME_SFX_ENABLED
	metronome_sfx_volume_db = DEFAULT_METRONOME_SFX_VOLUME_DB
	ui_intro_duration_sec = DEFAULT_UI_INTRO_DURATION_SEC
	ui_animations_enabled = DEFAULT_UI_ANIMATIONS_ENABLED


func clamp_values() -> void:
	judge_window_sec = _safe_clamp(
		judge_window_sec, MIN_JUDGE_WINDOW_SEC, MAX_JUDGE_WINDOW_SEC, DEFAULT_JUDGE_WINDOW_SEC
	)
	note_lead_time_sec = _safe_clamp(
		note_lead_time_sec, MIN_NOTE_LEAD_TIME_SEC, MAX_NOTE_LEAD_TIME_SEC, DEFAULT_NOTE_LEAD_TIME_SEC
	)
	audio_offset_sec = _safe_clamp(
		audio_offset_sec, MIN_AUDIO_OFFSET_SEC, MAX_AUDIO_OFFSET_SEC, DEFAULT_AUDIO_OFFSET_SEC
	)
	lever_return_time_sec = _safe_clamp(
		lever_return_time_sec, MIN_LEVER_RETURN_TIME_SEC, MAX_LEVER_RETURN_TIME_SEC, DEFAULT_LEVER_RETURN_TIME_SEC
	)
	lever_drag_threshold = _safe_clamp(
		lever_drag_threshold, MIN_LEVER_DRAG_THRESHOLD, MAX_LEVER_DRAG_THRESHOLD, DEFAULT_LEVER_DRAG_THRESHOLD
	)
	camera_shake_intensity = _safe_clamp(
		camera_shake_intensity, MIN_CAMERA_SHAKE_INTENSITY, MAX_CAMERA_SHAKE_INTENSITY, DEFAULT_CAMERA_SHAKE_INTENSITY
	)
	speed_lines_intensity = _safe_clamp(
		speed_lines_intensity, MIN_SPEED_LINES_INTENSITY, MAX_SPEED_LINES_INTENSITY, DEFAULT_SPEED_LINES_INTENSITY
	)
	train_sway_intensity = _safe_clamp(
		train_sway_intensity, MIN_TRAIN_SWAY_INTENSITY, MAX_TRAIN_SWAY_INTENSITY, DEFAULT_TRAIN_SWAY_INTENSITY
	)
	metronome_lead_beats = _safe_clamp(
		metronome_lead_beats, MIN_METRONOME_LEAD_BEATS, MAX_METRONOME_LEAD_BEATS, DEFAULT_METRONOME_LEAD_BEATS
	)
	metronome_sfx_volume_db = _safe_clamp(
		metronome_sfx_volume_db, MIN_METRONOME_SFX_VOLUME_DB, MAX_METRONOME_SFX_VOLUME_DB, DEFAULT_METRONOME_SFX_VOLUME_DB
	)
	ui_intro_duration_sec = _safe_clamp(
		ui_intro_duration_sec, MIN_UI_INTRO_DURATION_SEC, MAX_UI_INTRO_DURATION_SEC, DEFAULT_UI_INTRO_DURATION_SEC
	)


func to_dict() -> Dictionary:
	clamp_values()
	return _values_as_dict()


func duplicate_config() -> FeelTuningConfig:
	var config_script: GDScript = load("res://scripts/core/feel_tuning_config.gd")
	var copy: FeelTuningConfig = config_script.new()
	copy.apply_dict(_values_as_dict())
	return copy


func _values_as_dict() -> Dictionary:
	return {
		"judge_window_sec": judge_window_sec,
		"note_lead_time_sec": note_lead_time_sec,
		"audio_offset_sec": audio_offset_sec,
		"lever_return_time_sec": lever_return_time_sec,
		"lever_drag_threshold": lever_drag_threshold,
		"camera_shake_intensity": camera_shake_intensity,
		"speed_lines_intensity": speed_lines_intensity,
		"train_sway_intensity": train_sway_intensity,
		"metronome_lead_beats": metronome_lead_beats,
		"metronome_sfx_enabled": metronome_sfx_enabled,
		"metronome_sfx_volume_db": metronome_sfx_volume_db,
		"ui_intro_duration_sec": ui_intro_duration_sec,
		"ui_animations_enabled": ui_animations_enabled,
	}


func apply_dict(data: Dictionary) -> void:
	if data.is_empty():
		clamp_values()
		return
	judge_window_sec = _read_float(data, "judge_window_sec", judge_window_sec)
	note_lead_time_sec = _read_float(data, "note_lead_time_sec", note_lead_time_sec)
	audio_offset_sec = _read_float(data, "audio_offset_sec", audio_offset_sec)
	lever_return_time_sec = _read_float(data, "lever_return_time_sec", lever_return_time_sec)
	lever_drag_threshold = _read_float(data, "lever_drag_threshold", lever_drag_threshold)
	camera_shake_intensity = _read_float(data, "camera_shake_intensity", camera_shake_intensity)
	speed_lines_intensity = _read_float(data, "speed_lines_intensity", speed_lines_intensity)
	train_sway_intensity = _read_float(data, "train_sway_intensity", train_sway_intensity)
	metronome_lead_beats = _read_float(data, "metronome_lead_beats", metronome_lead_beats)
	metronome_sfx_enabled = _read_bool(data, "metronome_sfx_enabled", metronome_sfx_enabled)
	metronome_sfx_volume_db = _read_float(data, "metronome_sfx_volume_db", metronome_sfx_volume_db)
	ui_intro_duration_sec = _read_float(data, "ui_intro_duration_sec", ui_intro_duration_sec)
	ui_animations_enabled = _read_bool(data, "ui_animations_enabled", ui_animations_enabled)
	clamp_values()


func save_to_file(path: String = DEFAULT_PATH) -> Error:
	if path.strip_edges().is_empty():
		return ERR_INVALID_PARAMETER
	var contents: String = JSON.stringify(to_dict(), "  ", true, true)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored: bool = file.store_string(contents)
	file.flush()
	var result: Error = file.get_error()
	file.close()
	return ERR_FILE_CANT_WRITE if not stored and result == OK else result


func load_from_file(path: String = DEFAULT_PATH) -> bool:
	if path.strip_edges().is_empty() or not FileAccess.file_exists(path):
		return false
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var text: String = file.get_as_text()
	var read_error: Error = file.get_error()
	file.close()
	if read_error != OK and read_error != ERR_FILE_EOF:
		return false
	var json: JSON = JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return false
	apply_dict(json.data as Dictionary)
	return true


static func _safe_clamp(value: float, min_val: float, max_val: float, fallback: float) -> float:
	if not is_finite(value):
		return fallback
	return clampf(value, min_val, max_val)


static func _read_float(data: Dictionary, key: String, fallback: float) -> float:
	if not data.has(key):
		return fallback
	var raw: Variant = data.get(key)
	if raw is float or raw is int:
		var num: float = float(raw)
		return num if is_finite(num) else fallback
	return fallback


static func _read_bool(data: Dictionary, key: String, fallback: bool) -> bool:
	if not data.has(key):
		return fallback
	var raw: Variant = data.get(key)
	if raw is bool:
		return raw
	if raw is int:
		return raw != 0
	if raw is float and is_finite(raw):
		return raw != 0.0
	return fallback

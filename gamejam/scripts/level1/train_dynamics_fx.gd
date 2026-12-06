class_name TrainDynamicsFx
extends Node2D

const VIEWPORT_SIZE: Vector2 = Vector2(1323.0, 959.0)
const BURST_DURATION_SEC: float = 0.42

const CONNECT_BURST_COLOR: Color = Color("#62f7d4")
const HAZARD_RED: Color = Color("#ff4638")
const HAZARD_AMBER: Color = Color("#ff9838")

@export var viewport_size: Vector2 = VIEWPORT_SIZE

var _shake_intensity: float = 1.0

var _song_time_sec: float = 0.0
var _hazard_state: String = "normal"
var _burst_time_left: float = 0.0


func _ready() -> void:
	queue_redraw()


func set_tuning(shake_intensity: float) -> void:
	_shake_intensity = clampf(shake_intensity, 0.0, 3.0)
	queue_redraw()


func get_tuning() -> Dictionary:
	return {
		"shake_intensity": _shake_intensity,
	}


func trigger_connect_burst() -> void:
	_burst_time_left = BURST_DURATION_SEC
	queue_redraw()


func clear_burst() -> void:
	_burst_time_left = 0.0
	queue_redraw()


func sync_timeline(
	song_time_sec: float,
	hazard_state: String,
	delta: float = 0.0
) -> void:
	_song_time_sec = maxf(song_time_sec, 0.0)
	_hazard_state = hazard_state
	if delta > 0.0 and _burst_time_left > 0.0:
		_burst_time_left = maxf(0.0, _burst_time_left - delta)
	queue_redraw()


func reset_state() -> void:
	_song_time_sec = 0.0
	_hazard_state = "normal"
	clear_burst()


func compute_stage_offset(
	song_time_sec: float,
	_is_running: bool,
	_lever_state: String,
	hazard_state: String
) -> Vector2:
	# T1: 常规行驶时保持画面、列车、小人与 UI 稳态不动，仅在掉崖/恢复危险态保留可选震动。
	if hazard_state == "blackout" or hazard_state == "normal":
		return Vector2.ZERO

	var t: float = maxf(song_time_sec, 0.0)
	var shake_scale: float = _shake_intensity
	if shake_scale <= 0.001:
		return Vector2.ZERO

	if hazard_state == "cliff_fall":
		var hazard_x: float = sin(t * 62.0) * 6.5 + cos(t * 41.0) * 3.0
		var hazard_y: float = cos(t * 54.0) * 5.0 + sin(t * 33.0) * 2.0
		return Vector2(hazard_x, hazard_y) * maxf(shake_scale, 0.35)
	if hazard_state == "recover":
		var recover_x: float = sin(t * 28.0) * 1.8
		var recover_y: float = cos(t * 24.0) * 1.4
		return Vector2(recover_x, recover_y) * shake_scale
	return Vector2.ZERO


func _draw() -> void:
	if _hazard_state == "blackout" or viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var burst_ratio: float = clampf(_burst_time_left / BURST_DURATION_SEC, 0.0, 1.0)
	# T1: 已彻底移除径向速度线与屏幕中间的圆；仅保留边缘隧道暗角与掉崖边缘警示。
	_draw_vignette_and_atmosphere(burst_ratio)


func _draw_vignette_and_atmosphere(burst_ratio: float) -> void:
	var w: float = viewport_size.x
	var h: float = viewport_size.y

	var is_cliff: bool = _hazard_state == "cliff_fall"
	var is_recover: bool = _hazard_state == "recover"
	# 稳态工业隧道边缘暗角（无呼吸闪动、无中心圆）。
	var edge_dark: Color = Color(0.02, 0.05, 0.09, 0.36)
	if is_cliff:
		var alarm: float = 0.55 + 0.45 * sin(_song_time_sec * 22.0)
		edge_dark = HAZARD_RED.lerp(HAZARD_AMBER, alarm)
		edge_dark.a = 0.44 + 0.22 * alarm
	elif is_recover:
		edge_dark = Color(0.14, 0.24, 0.30, 0.28)
	elif burst_ratio > 0.01:
		edge_dark = edge_dark.lerp(Color(CONNECT_BURST_COLOR, 0.22), burst_ratio * 0.40)

	var clear_edge: Color = Color(edge_dark.r, edge_dark.g, edge_dark.b, 0.0)
	var border_x: float = w * 0.14
	var border_y: float = h * 0.12

	# Top gradient strip.
	_draw_grad_quad(
		Vector2(0.0, 0.0), Vector2(w, 0.0), Vector2(w, border_y), Vector2(0.0, border_y),
		edge_dark, edge_dark, clear_edge, clear_edge
	)
	# Bottom gradient strip.
	_draw_grad_quad(
		Vector2(0.0, h - border_y), Vector2(w, h - border_y), Vector2(w, h), Vector2(0.0, h),
		clear_edge, clear_edge, edge_dark, edge_dark
	)
	# Left gradient strip.
	_draw_grad_quad(
		Vector2(0.0, 0.0), Vector2(border_x, 0.0), Vector2(border_x, h), Vector2(0.0, h),
		edge_dark, clear_edge, clear_edge, edge_dark
	)
	# Right gradient strip.
	_draw_grad_quad(
		Vector2(w - border_x, 0.0), Vector2(w, 0.0), Vector2(w, h), Vector2(w - border_x, h),
		clear_edge, edge_dark, edge_dark, clear_edge
	)


func _draw_grad_quad(
	p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2,
	c0: Color, c1: Color, c2: Color, c3: Color
) -> void:
	draw_polygon(
		PackedVector2Array([p0, p1, p2, p3]),
		PackedColorArray([c0, c1, c2, c3])
	)

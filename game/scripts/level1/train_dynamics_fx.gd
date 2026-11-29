class_name TrainDynamicsFx
extends Node2D

const VIEWPORT_SIZE: Vector2 = Vector2(1323.0, 959.0)
const DEFAULT_ANCHOR: Vector2 = Vector2(695.0, 405.0)
const BURST_DURATION_SEC: float = 0.42

const SPEED_LINE_COOL_PRIMARY: Color = Color("#7ae7ff")
const SPEED_LINE_COOL_SECONDARY: Color = Color("#c8f6ff")
const SPEED_LINE_STEEL: Color = Color("#468eb2")
const CONNECT_BURST_COLOR: Color = Color("#62f7d4")
const HAZARD_RED: Color = Color("#ff4638")
const HAZARD_AMBER: Color = Color("#ff9838")

@export var viewport_size: Vector2 = VIEWPORT_SIZE
@export var train_nose_contact_anchor: Vector2 = DEFAULT_ANCHOR

var _shake_intensity: float = 1.0
var _speed_lines_intensity: float = 1.0
var _sway_intensity: float = 1.0

var _song_time_sec: float = 0.0
var _is_running: bool = false
var _speed_kmh: float = 0.0
var _lever_state: String = "center"
var _hazard_state: String = "normal"
var _burst_time_left: float = 0.0

var _ray_specs: Array[Dictionary] = []
var _rail_streak_specs: Array[Dictionary] = []


func _init() -> void:
	_build_deterministic_specs()


func _ready() -> void:
	queue_redraw()


func set_tuning(
	shake_intensity: float,
	speed_lines_intensity: float,
	sway_intensity: float
) -> void:
	_shake_intensity = clampf(shake_intensity, 0.0, 3.0)
	_speed_lines_intensity = clampf(speed_lines_intensity, 0.0, 3.0)
	_sway_intensity = clampf(sway_intensity, 0.0, 3.0)
	queue_redraw()


func get_tuning() -> Dictionary:
	return {
		"shake_intensity": _shake_intensity,
		"speed_lines_intensity": _speed_lines_intensity,
		"sway_intensity": _sway_intensity,
	}


func trigger_connect_burst() -> void:
	_burst_time_left = BURST_DURATION_SEC
	queue_redraw()


func clear_burst() -> void:
	_burst_time_left = 0.0
	queue_redraw()


func sync_timeline(
	song_time_sec: float,
	is_running: bool,
	speed_kmh: float,
	lever_state: String,
	hazard_state: String,
	delta: float = 0.0
) -> void:
	_song_time_sec = maxf(song_time_sec, 0.0)
	_is_running = is_running
	_speed_kmh = maxf(speed_kmh, 0.0)
	_lever_state = lever_state if lever_state == "left" or lever_state == "right" else "center"
	_hazard_state = hazard_state
	if delta > 0.0 and _burst_time_left > 0.0:
		_burst_time_left = maxf(0.0, _burst_time_left - delta)
	queue_redraw()


func reset_state() -> void:
	_song_time_sec = 0.0
	_is_running = false
	_speed_kmh = 0.0
	_lever_state = "center"
	_hazard_state = "normal"
	clear_burst()


func compute_stage_offset(
	song_time_sec: float,
	is_running: bool,
	lever_state: String,
	hazard_state: String
) -> Vector2:
	if hazard_state == "blackout":
		return Vector2.ZERO
	if not is_running and lever_state == "center" and hazard_state == "normal" and _burst_time_left <= 0.0:
		return Vector2.ZERO

	var t: float = maxf(song_time_sec, 0.0)
	var shake_scale: float = _shake_intensity
	var sway_scale: float = _sway_intensity
	var offset: Vector2 = Vector2.ZERO

	if is_running and shake_scale > 0.001:
		# Deterministic rail-clack & wheel vibration harmonics (subtle micro-shake).
		var rail_joint_phase: float = fposmod(t * 2.0, 1.0)
		var joint_thump: float = exp(-rail_joint_phase * 14.0) * 1.45
		var micro_x: float = (sin(t * 29.0) * 0.65 + cos(t * 47.0) * 0.35) * 1.15
		var micro_y: float = (sin(t * 37.0) * 0.55 + joint_thump) * 1.10
		offset += Vector2(micro_x, micro_y) * shake_scale

	# Lateral sway kick when switching rails.
	var lane_dir: float = _lane_sign(lever_state)
	if not is_zero_approx(lane_dir) and sway_scale > 0.001:
		var sway_wave: float = 0.8 + 0.2 * sin(t * 15.0) if is_running else 0.8
		offset.x += lane_dir * 3.8 * sway_wave * sway_scale
		offset.y += 1.2 * sway_scale

	# Connect burst crisp forward punch.
	if _burst_time_left > 0.0 and shake_scale > 0.001:
		var burst_ratio: float = clampf(_burst_time_left / BURST_DURATION_SEC, 0.0, 1.0)
		var punch: float = burst_ratio * burst_ratio * sin(burst_ratio * TAU * 2.5)
		offset += Vector2(punch * 2.4, -burst_ratio * 3.2) * shake_scale

	# Hazard vibration during cliff fall / damped recovery.
	if hazard_state == "cliff_fall" and shake_scale > 0.001:
		var hazard_x: float = sin(t * 62.0) * 7.5 + cos(t * 41.0) * 3.5
		var hazard_y: float = cos(t * 54.0) * 6.0 + sin(t * 33.0) * 2.5
		offset += Vector2(hazard_x, hazard_y) * maxf(shake_scale, 0.35)
	elif hazard_state == "recover" and shake_scale > 0.001:
		var recover_x: float = sin(t * 28.0) * 2.2
		var recover_y: float = cos(t * 24.0) * 1.8
		offset += Vector2(recover_x, recover_y) * shake_scale

	return offset


func compute_train_extra_tilt(lever_state: String, song_time_sec: float, is_running: bool = true) -> float:
	if _sway_intensity <= 0.001:
		return 0.0
	var t: float = maxf(song_time_sec, 0.0)
	var lane_dir: float = _lane_sign(lever_state)
	var bank_tilt: float = lane_dir * 0.032
	var harmonic_sway: float = 0.0
	if is_running:
		harmonic_sway = sin(t * 4.4) * 0.0075 + sin(t * 11.3) * 0.0032
	var burst_tilt: float = 0.0
	if _burst_time_left > 0.0:
		var burst_ratio: float = clampf(_burst_time_left / BURST_DURATION_SEC, 0.0, 1.0)
		burst_tilt = sin(burst_ratio * PI * 3.0) * 0.012
	return (bank_tilt + harmonic_sway + burst_tilt) * _sway_intensity


func _draw() -> void:
	if _hazard_state == "blackout" or viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var burst_ratio: float = clampf(_burst_time_left / BURST_DURATION_SEC, 0.0, 1.0)
	_draw_vignette_and_atmosphere(burst_ratio)
	_draw_perspective_speed_lines(burst_ratio)
	if burst_ratio > 0.005:
		_draw_connect_burst(burst_ratio)


func _draw_vignette_and_atmosphere(burst_ratio: float) -> void:
	var w: float = viewport_size.x
	var h: float = viewport_size.y
	var breath: float = 0.5 + 0.5 * sin(_song_time_sec * 2.2) if _is_running else 0.5

	var is_cliff: bool = _hazard_state == "cliff_fall"
	var is_recover: bool = _hazard_state == "recover"
	# Base industrial dark tunnel vignette edges.
	var edge_dark: Color = Color(0.02, 0.05, 0.09, 0.44 + 0.08 * breath)
	if is_cliff:
		var alarm: float = 0.55 + 0.45 * sin(_song_time_sec * 22.0)
		edge_dark = HAZARD_RED.lerp(HAZARD_AMBER, alarm)
		edge_dark.a = 0.46 + 0.24 * alarm
	elif is_recover:
		edge_dark = Color(0.14, 0.24, 0.30, 0.34)
	elif burst_ratio > 0.01:
		edge_dark = edge_dark.lerp(Color(CONNECT_BURST_COLOR, 0.24), burst_ratio * 0.45)

	var clear_edge: Color = Color(edge_dark.r, edge_dark.g, edge_dark.b, 0.0)
	var border_x: float = w * 0.16
	var border_y: float = h * 0.15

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

	# Subtle tunnel ambient breath halo around the nose vanishing point.
	var halo_color: Color = SPEED_LINE_COOL_PRIMARY
	var halo_alpha: float = 0.045 + 0.025 * breath
	if is_cliff:
		halo_color = HAZARD_RED
		halo_alpha = 0.14 + 0.08 * sin(_song_time_sec * 18.0)
	elif burst_ratio > 0.01:
		halo_color = CONNECT_BURST_COLOR
		halo_alpha += 0.14 * burst_ratio
	draw_circle(train_nose_contact_anchor, 175.0 + breath * 18.0, Color(halo_color, halo_alpha), true, -1.0, true)


func _draw_perspective_speed_lines(burst_ratio: float) -> void:
	if _speed_lines_intensity <= 0.001:
		return
	var speed_factor: float = clampf(_speed_kmh / 11.0, 0.0, 2.2) if _is_running else 0.0
	var active_strength: float = clampf(speed_factor * _speed_lines_intensity + burst_ratio * 0.95, 0.0, 2.6)
	if active_strength <= 0.02:
		return

	var is_hazard: bool = _hazard_state == "cliff_fall"
	var lever_shift: float = _lane_sign(_lever_state) * 28.0
	var origin: Vector2 = train_nose_contact_anchor + Vector2(lever_shift, -10.0)
	var max_radius: float = viewport_size.length() * 0.72

	# Layer 1: Radial tunnel wall perspective speed streaks.
	for spec: Dictionary in _ray_specs:
		var angle: float = float(spec["angle"])
		var seed_phase: float = float(spec["phase"])
		var speed_mul: float = float(spec["speed"])
		var layer_depth: float = float(spec["layer"])
		var base_width: float = float(spec["width"])
		var base_len: float = float(spec["length"])

		var travel: float = fposmod(seed_phase + _song_time_sec * (0.95 + speed_factor * 1.15) * speed_mul, 1.0)
		# Exponential perspective acceleration from tunnel depth outward.
		var r_near: float = lerpf(110.0, max_radius * 0.92, travel * travel)
		var streak_len: float = base_len * lerpf(0.35, 1.55, travel) * (1.0 + burst_ratio * 0.65)
		var r_far: float = r_near + streak_len

		var dir_vec: Vector2 = Vector2(cos(angle), sin(angle))
		var p_start: Vector2 = origin + dir_vec * r_near
		var p_end: Vector2 = origin + dir_vec * r_far

		var edge_fade: float = smoothstep(0.0, 0.14, travel) * smoothstep(0.0, 0.18, 1.0 - travel)
		var alpha: float = clampf(edge_fade * (0.14 + 0.22 * layer_depth) * active_strength, 0.0, 0.85)
		if alpha <= 0.015:
			continue

		var tint: Color = SPEED_LINE_COOL_PRIMARY if layer_depth > 0.5 else SPEED_LINE_STEEL
		if burst_ratio > 0.05:
			tint = tint.lerp(CONNECT_BURST_COLOR, burst_ratio * 0.7)
		elif is_hazard:
			tint = tint.lerp(HAZARD_AMBER, 0.65)

		var line_w: float = base_width * lerpf(0.55, 1.45, travel) * (1.0 + burst_ratio * 0.35)
		draw_line(p_start, p_end, Color(tint, alpha), line_w, true)

	# Layer 2: Low foreground rail-side kinetic streaks rushing past the tracks.
	for r_spec: Dictionary in _rail_streak_specs:
		var side_sign: float = float(r_spec["side"])
		var seed_phase: float = float(r_spec["phase"])
		var speed_mul: float = float(r_spec["speed"])
		var lateral_spread: float = float(r_spec["spread"])

		var prog: float = fposmod(seed_phase + _song_time_sec * (1.3 + speed_factor * 1.35) * speed_mul, 1.0)
		var p_start_t: float = prog * prog
		var p_end_t: float = clampf((prog + 0.14) * (prog + 0.14), 0.0, 1.1)

		var top_pt: Vector2 = train_nose_contact_anchor + Vector2(side_sign * (75.0 + lateral_spread * 35.0), 18.0)
		var bot_pt: Vector2 = Vector2(
			(140.0 if side_sign < 0.0 else viewport_size.x - 140.0) + side_sign * lateral_spread * 120.0,
			viewport_size.y + 40.0
		)
		var s0: Vector2 = top_pt.lerp(bot_pt, p_start_t)
		var s1: Vector2 = top_pt.lerp(bot_pt, p_end_t)
		var fade: float = smoothstep(0.0, 0.18, prog) * smoothstep(0.0, 0.22, 1.0 - prog)
		var alpha: float = clampf(fade * 0.24 * active_strength, 0.0, 0.72)
		if alpha <= 0.015:
			continue

		var col: Color = SPEED_LINE_COOL_SECONDARY if burst_ratio > 0.1 else SPEED_LINE_COOL_PRIMARY
		if is_hazard:
			col = HAZARD_AMBER
		draw_line(s0, s1, Color(col, alpha), lerpf(1.2, 3.6, prog), true)


func _draw_connect_burst(burst_ratio: float) -> void:
	var expand: float = 1.0 - burst_ratio
	var anchor: Vector2 = train_nose_contact_anchor

	# Expanding twin cyan shockwave rings.
	var outer_r: float = lerpf(42.0, 340.0, expand)
	var inner_r: float = lerpf(24.0, 210.0, expand)
	draw_arc(anchor, outer_r, 0.0, TAU, 48, Color(CONNECT_BURST_COLOR, 0.55 * burst_ratio), 4.5 * burst_ratio + 1.0, true)
	draw_arc(anchor, inner_r, 0.0, TAU, 36, Color(Color.WHITE, 0.70 * burst_ratio), 2.5 * burst_ratio + 0.8, true)

	# Radial impulse flare beams around the nose contact anchor.
	var beam_count: int = 12
	for i: int in range(beam_count):
		var angle: float = (TAU * float(i) / float(beam_count)) + expand * 0.22
		var dir: Vector2 = Vector2(cos(angle), sin(angle))
		var p0: Vector2 = anchor + dir * lerpf(26.0, 125.0, expand)
		var p1: Vector2 = anchor + dir * lerpf(85.0, 290.0, expand)
		draw_line(p0, p1, Color(CONNECT_BURST_COLOR, 0.48 * burst_ratio), 3.0 * burst_ratio + 0.6, true)

	# Core luminous flash.
	draw_circle(anchor, lerpf(64.0, 18.0, expand), Color(CONNECT_BURST_COLOR, 0.28 * burst_ratio), true, -1.0, true)


func _draw_grad_quad(
	p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2,
	c0: Color, c1: Color, c2: Color, c3: Color
) -> void:
	draw_polygon(
		PackedVector2Array([p0, p1, p2, p3]),
		PackedColorArray([c0, c1, c2, c3])
	)


func _build_deterministic_specs() -> void:
	_ray_specs.clear()
	_rail_streak_specs.clear()

	# 28 deterministic radial tunnel rays distributed around perimeter (biased away from center HUD text).
	var ray_count: int = 28
	for i: int in range(ray_count):
		var frac: float = float(i) / float(ray_count)
		var hash_a: float = _hash01(float(i) * 1.37 + 0.19)
		var hash_b: float = _hash01(float(i) * 2.91 + 0.73)
		var angle: float = frac * TAU + (hash_a - 0.5) * 0.14
		_ray_specs.append({
			"angle": angle,
			"phase": hash_a,
			"speed": lerpf(0.75, 1.55, hash_b),
			"layer": 1.0 if i % 2 == 0 else 0.35,
			"width": lerpf(1.2, 3.0, hash_b),
			"length": lerpf(70.0, 185.0, hash_a),
		})

	# 10 deterministic foreground rail-flank kinetic streaks (5 left, 5 right).
	for j: int in range(10):
		var side_sign: float = -1.0 if j < 5 else 1.0
		var h1: float = _hash01(float(j) * 3.17 + 1.41)
		var h2: float = _hash01(float(j) * 5.23 + 0.61)
		_rail_streak_specs.append({
			"side": side_sign,
			"phase": h1,
			"speed": lerpf(0.85, 1.45, h2),
			"spread": h2,
		})


static func _lane_sign(lever_state: String) -> float:
	match lever_state:
		"left":
			return -1.0
		"right":
			return 1.0
		_:
			return 0.0


static func _hash01(seed_val: float) -> float:
	var s: float = sin(seed_val * 12.9898) * 43758.5453
	return s - floor(s)

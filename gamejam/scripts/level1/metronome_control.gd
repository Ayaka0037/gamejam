class_name MetronomeControl
extends Control

signal beat_triggered(beat_index: int, is_accent: bool)

const AssetProviderLib = preload("res://scripts/core/asset_provider.gd")
const ChartDataScript = preload("res://scripts/data/chart_data.gd")
const FeelTuningConfigScript = preload("res://scripts/core/feel_tuning_config.gd")

const METRONOME_SIZE: Vector2 = Vector2(248.0, 146.0)
# T7: 仅使用节拍器专用素材，不再借用地图蓝框或底部槽位指针素材
const BODY_ASSET_PATH: String = "res://assets/sprites/ui/hud/ui_metronome_body.png"
const NEEDLE_ASSET_PATH: String = "res://assets/sprites/ui/hud/ui_metronome_needle.png"

const DEFAULT_BEAT_SEC: float = 0.5
const FADE_OUT_SEC: float = 0.35
const DENSE_NODE_GAP_SEC: float = 1.0
const DENSE_PAD_SEC: float = 0.5
const EFFECT_GROUP_GAP_SEC: float = 2.5
const EFFECT_PAD_SEC: float = 0.5
const MAX_SWING_RAD: float = 0.64
const BEAT_BOUNDARY_EPSILON: float = 0.000000001

const LABEL_LEAD_IN: String = "前方悬崖 · 准备卡点"
const LABEL_ACTIVE: String = "悬崖补道 · 节拍同步"
const LABEL_FADE_OUT: String = "悬崖补道 · 节拍同步"

const COLOR_BG_OUTER: Color = Color("#0c1c2a")
const COLOR_BG_INNER: Color = Color("#132a3e")
const COLOR_STEEL_BORDER: Color = Color("#466c82")
const COLOR_CYAN: Color = Color("#5be5ff")
const COLOR_ORANGE: Color = Color("#ff9a4d")
const COLOR_GOLD: Color = Color("#ffd66b")
const COLOR_TEXT_MAIN: Color = Color("#e3f4f9")
const COLOR_TEXT_SUB: Color = Color("#8fb2c6")
const COLOR_LED_OFF: Color = Color("#1c374c")

enum Phase { HIDDEN, LEAD_IN, ACTIVE, FADE_OUT }


class MetronomeWindow extends RefCounted:
	var start_sec: float = 0.0
	var end_sec: float = 0.0
	var beat_sec: float = DEFAULT_BEAT_SEC
	var explicit_track: bool = false
	var active_split_sec: float = -1.0 # 若关联悬崖，表示悬崖起始秒（此之前为提前准备段 LEAD_IN）

	func _init(
		p_start: float,
		p_end: float,
		p_beat: float,
		p_explicit: bool = false,
		p_split: float = -1.0
	) -> void:
		start_sec = p_start
		end_sec = p_end
		beat_sec = p_beat
		explicit_track = p_explicit
		active_split_sec = p_split


var _body_tex: Texture2D
var _needle_tex: Texture2D
var _assets_loaded: bool = false

var _phase: Phase = Phase.HIDDEN
var _phase_label: String = ""
var _visible_alpha: float = 0.0
var _active_beat_sec: float = DEFAULT_BEAT_SEC
var _current_beat_index: int = -1
var _current_beat_in_bar: int = 0
var _swing_angle_rad: float = 0.0
var _beat_pulse: float = 0.0
var _is_accent_beat: bool = false
var _window_count: int = 0

var _has_last_time: bool = false
var _last_song_time_sec: float = 0.0
var _last_beat_index: int = -1


func _init() -> void:
	custom_minimum_size = METRONOME_SIZE
	size = METRONOME_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	visible = false


func _ready() -> void:
	custom_minimum_size = METRONOME_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_assets_loaded()
	queue_redraw()


func _ensure_assets_loaded() -> void:
	if _assets_loaded:
		return
	_assets_loaded = true
	_body_tex = _load_tex(BODY_ASSET_PATH)
	_needle_tex = _load_tex(NEEDLE_ASSET_PATH)


func has_dedicated_metronome_textures() -> bool:
	_ensure_assets_loaded()
	return _body_tex != null and _needle_tex != null


func sync_timeline(
	song_time_sec: float,
	chart: ChartDataScript,
	tuning: FeelTuningConfigScript,
	emit_audio_beats: bool = false
) -> void:
	if chart == null or not is_finite(song_time_sec):
		_hide_and_clear()
		return

	var default_beat_sec: float = _resolve_default_beat_sec(chart)
	var lead_beats: float = FeelTuningConfigScript.DEFAULT_METRONOME_LEAD_BEATS
	if tuning != null and is_finite(tuning.metronome_lead_beats):
		lead_beats = clampf(
			tuning.metronome_lead_beats,
			FeelTuningConfigScript.MIN_METRONOME_LEAD_BEATS,
			FeelTuningConfigScript.MAX_METRONOME_LEAD_BEATS
		)

	var windows: Array[MetronomeWindow] = _resolve_windows(chart, default_beat_sec)
	_window_count = windows.size()

	var best_phase: Phase = Phase.HIDDEN
	var best_alpha: float = 0.0
	var best_beat_sec: float = default_beat_sec
	var best_start: float = -INF
	var best_lead_start: float = 0.0
	var best_window: MetronomeWindow

	for win: MetronomeWindow in windows:
		var candidate_phase: Phase = Phase.HIDDEN
		var candidate_alpha: float = 0.0
		var candidate_lead_start: float = win.start_sec

		if win.explicit_track:
			# T7: 独立节拍器区间轨——仅在 [start_sec, end_sec] 内显示，区间外彻底隐藏！
			if song_time_sec >= win.start_sec and song_time_sec <= win.end_sec:
				if win.start_sec < win.active_split_sec and song_time_sec < win.active_split_sec and win.active_split_sec < win.end_sec:
					candidate_phase = Phase.LEAD_IN
					var fade_in_span: float = minf(0.25, win.active_split_sec - win.start_sec)
					var ramp: float = clampf((song_time_sec - win.start_sec) / maxf(0.001, fade_in_span), 0.0, 1.0)
					candidate_alpha = lerpf(0.25, 1.0, ramp)
				else:
					candidate_phase = Phase.ACTIVE
					candidate_alpha = 1.0
				candidate_lead_start = win.start_sec
		else:
			var lead_sec: float = lead_beats * win.beat_sec
			var lead_start: float = win.start_sec - lead_sec
			var fade_end: float = win.end_sec + FADE_OUT_SEC
			candidate_lead_start = lead_start

			if song_time_sec >= win.start_sec and song_time_sec <= win.end_sec:
				candidate_phase = Phase.ACTIVE
				candidate_alpha = 1.0
			elif song_time_sec >= lead_start and song_time_sec < win.start_sec:
				candidate_phase = Phase.LEAD_IN
				var fade_in_span: float = minf(0.35, lead_sec)
				var elapsed_in_lead: float = song_time_sec - lead_start
				var ramp: float = clampf(elapsed_in_lead / maxf(0.001, fade_in_span), 0.0, 1.0)
				candidate_alpha = lerpf(0.12, 1.0, ramp)
			elif song_time_sec > win.end_sec and song_time_sec < fade_end:
				candidate_phase = Phase.FADE_OUT
				candidate_alpha = clampf((fade_end - song_time_sec) / FADE_OUT_SEC, 0.0, 1.0)

		if candidate_phase == Phase.HIDDEN:
			continue

		var priority: int = _phase_priority(candidate_phase)
		var best_priority: int = _phase_priority(best_phase)
		var wins_tie: bool = candidate_alpha > best_alpha or (
			candidate_phase == Phase.ACTIVE and win.start_sec > best_start
		)
		if priority > best_priority or (priority == best_priority and wins_tie):
			best_phase = candidate_phase
			best_alpha = candidate_alpha
			best_beat_sec = win.beat_sec
			best_start = win.start_sec
			best_lead_start = candidate_lead_start
			best_window = win

	var previous_beat_sec: float = _active_beat_sec
	_active_beat_sec = maxf(0.1, best_beat_sec)
	_phase = best_phase
	_visible_alpha = clampf(best_alpha, 0.0, 1.0)

	match _phase:
		Phase.LEAD_IN:
			_phase_label = LABEL_LEAD_IN
		Phase.ACTIVE:
			_phase_label = "节拍同步" if best_window.explicit_track and best_window.active_split_sec < 0.0 else LABEL_ACTIVE
		Phase.FADE_OUT:
			_phase_label = LABEL_FADE_OUT
		_:
			_phase_label = ""

	var exact_beat: float = song_time_sec / _active_beat_sec + BEAT_BOUNDARY_EPSILON
	var beat_index: int = floori(exact_beat)
	var beat_frac: float = fposmod(exact_beat, 1.0)
	_current_beat_index = beat_index
	_current_beat_in_bar = posmod(beat_index, 4)
	_is_accent_beat = _current_beat_in_bar == 0
	_swing_angle_rad = cos(exact_beat * PI) * MAX_SWING_RAD
	_beat_pulse = clampf(1.0 - beat_frac * 2.4, 0.0, 1.0)

	var should_show: bool = _phase != Phase.HIDDEN and _visible_alpha > 0.0
	visible = should_show
	modulate = Color(1.0, 1.0, 1.0, _visible_alpha if should_show else 0.0)

	var dt: float = song_time_sec - _last_song_time_sec
	var max_forward_step: float = maxf(_active_beat_sec * 1.5, 0.6)
	var first_crossed_beat: int = beat_index + 1
	if emit_audio_beats and _has_last_time and dt > 0.0 and dt <= max_forward_step \
			and (_phase == Phase.LEAD_IN or _phase == Phase.ACTIVE):
		var previous_beat: int = _last_beat_index
		if previous_beat_sec != _active_beat_sec:
			previous_beat = floori(_last_song_time_sec / _active_beat_sec)
		first_crossed_beat = maxi(0, previous_beat + 1)
		first_crossed_beat = maxi(first_crossed_beat, ceili(best_lead_start / _active_beat_sec))
	_has_last_time = true
	_last_song_time_sec = song_time_sec
	_last_beat_index = beat_index
	queue_redraw()
	for crossed_beat: int in range(first_crossed_beat, beat_index + 1):
		beat_triggered.emit(crossed_beat, posmod(crossed_beat, 4) == 0)


func is_metronome_visible() -> bool:
	return _phase != Phase.HIDDEN and visible and _visible_alpha > 0.0


func get_phase() -> Phase:
	return _phase


func get_visible_alpha() -> float:
	return _visible_alpha


func get_active_phase_label() -> String:
	return _phase_label


func get_active_beat_index() -> int:
	return _current_beat_index


func get_active_beat_in_bar() -> int:
	return _current_beat_in_bar + 1 if _phase != Phase.HIDDEN else 0


func get_window_count() -> int:
	return _window_count


func reset_state() -> void:
	_hide_and_clear()


func _hide_and_clear() -> void:
	_phase = Phase.HIDDEN
	_phase_label = ""
	_visible_alpha = 0.0
	_active_beat_sec = DEFAULT_BEAT_SEC
	_current_beat_index = -1
	_current_beat_in_bar = 0
	_swing_angle_rad = 0.0
	_beat_pulse = 0.0
	_is_accent_beat = false
	_window_count = 0
	_has_last_time = false
	_last_song_time_sec = 0.0
	_last_beat_index = -1
	visible = false
	modulate = Color(1.0, 1.0, 1.0, 0.0)
	queue_redraw()


func _draw() -> void:
	if not is_metronome_visible():
		return

	_ensure_assets_loaded()
	var bounds: Rect2 = Rect2(Vector2.ZERO, size)
	var is_lead_in: bool = _phase == Phase.LEAD_IN
	var primary_glow: Color = COLOR_ORANGE if is_lead_in else COLOR_CYAN
	var accent_glow: Color = COLOR_GOLD if _is_accent_beat else primary_glow

	# 1. 节拍器专用本体外框贴图
	if _body_tex != null:
		draw_texture_rect(_body_tex, bounds, false)
	else:
		draw_rect(bounds.grow(-2.0), Color(COLOR_BG_OUTER, 0.92))
		var inner: Rect2 = bounds.grow(-6.0)
		draw_rect(inner, Color(COLOR_BG_INNER, 0.86))
		draw_rect(bounds.grow(-2.0), COLOR_STEEL_BORDER, false, 2.0, true)

	# 2. Header status bar (LED + phase label + BPM).
	var header_h: float = 28.0
	var header_rect: Rect2 = Rect2(8.0, 7.0, size.x - 16.0, header_h)
	draw_rect(header_rect, Color(0.03, 0.08, 0.13, 0.85))
	draw_line(
		Vector2(header_rect.position.x, header_rect.end.y),
		Vector2(header_rect.end.x, header_rect.end.y),
		Color(primary_glow, 0.55),
		1.5,
		true
	)

	var status_led: Vector2 = Vector2(header_rect.position.x + 12.0, header_rect.get_center().y)
	draw_circle(status_led, 6.5, Color(accent_glow, 0.28 + _beat_pulse * 0.35), true, -1.0, true)
	draw_circle(status_led, 3.8, accent_glow, true, -1.0, true)

	var font: Font = get_theme_default_font()
	if font != null:
		var text_y: float = header_rect.get_center().y + (font.get_ascent(13) - font.get_descent(13)) * 0.5
		var label_x: float = status_led.x + 10.0
		var bpm_text: String = "%d BPM" % roundi(60.0 / _active_beat_sec)
		var bpm_w: float = font.get_string_size(bpm_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11).x
		var bpm_x: float = header_rect.end.x - bpm_w - 6.0
		draw_string(
			font,
			Vector2(label_x, text_y),
			_phase_label,
			HORIZONTAL_ALIGNMENT_LEFT,
			bpm_x - label_x - 10.0,
			13,
			COLOR_TEXT_MAIN
		)
		draw_string(
			font,
			Vector2(bpm_x, text_y),
			bpm_text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			11,
			COLOR_TEXT_SUB
		)

	# 3. Pendulum dial & needle.
	var pivot: Vector2 = Vector2(size.x * 0.5, size.y - 44.0)
	var dial_radius: float = minf(size.x * 0.29, pivot.y - header_rect.end.y - 16.0)
	var start_ang: float = -PI * 0.5 - MAX_SWING_RAD
	var end_ang: float = -PI * 0.5 + MAX_SWING_RAD

	draw_arc(pivot, dial_radius, start_ang, end_ang, 28, Color(COLOR_STEEL_BORDER, 0.72), 2.0, true)
	for tick_idx: int in range(-3, 4):
		var frac: float = float(tick_idx) / 3.0
		var ang: float = -PI * 0.5 + frac * MAX_SWING_RAD
		var dir: Vector2 = Vector2(cos(ang), sin(ang))
		var inner_r: float = dial_radius - (10.0 if tick_idx == 0 else 6.0)
		var tick_color: Color = accent_glow if tick_idx == 0 else Color(COLOR_TEXT_SUB, 0.70)
		draw_line(pivot + dir * inner_r, pivot + dir * (dial_radius + 2.0), tick_color, 2.0 if tick_idx == 0 else 1.2, true)

	var needle_dir: Vector2 = Vector2(sin(_swing_angle_rad), -cos(_swing_angle_rad))
	var needle_tip: Vector2 = pivot + needle_dir * (dial_radius - 2.0)
	if _needle_tex != null:
		var tex_size: Vector2 = _needle_tex.get_size()
		var target_h: float = dial_radius + 4.0
		var draw_size: Vector2 = Vector2(minf(18.0, target_h * tex_size.aspect()), target_h)
		draw_set_transform(pivot, _swing_angle_rad, Vector2.ONE)
		draw_texture_rect(
			_needle_tex,
			Rect2(Vector2(-draw_size.x * 0.5, -draw_size.y + 5.0), draw_size),
			false
		)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_line(pivot, needle_tip, Color("#d8f6ff"), 2.8, true)
		draw_circle(needle_tip, 3.5 + _beat_pulse * 2.0, accent_glow, true, -1.0, true)

	draw_circle(pivot, 6.0, COLOR_STEEL_BORDER, true, -1.0, true)
	draw_circle(pivot, 3.2, COLOR_BG_OUTER, true, -1.0, true)

	# 4. Four-beat LED bar at bottom.
	var dot_y: float = size.y - 17.0
	var dot_spacing: float = 34.0
	var start_x: float = size.x * 0.5 - dot_spacing * 1.5
	for i: int in range(4):
		var center: Vector2 = Vector2(start_x + float(i) * dot_spacing, dot_y)
		var is_current: bool = i == _current_beat_in_bar
		var is_first: bool = i == 0
		var radius: float = 6.2 if is_first else 5.0
		if is_current:
			var glow_col: Color = COLOR_GOLD if is_first else primary_glow
			draw_circle(center, radius + 2.8 + _beat_pulse * 2.0, Color(glow_col, 0.28 + _beat_pulse * 0.30), true, -1.0, true)
			draw_circle(center, radius, glow_col, true, -1.0, true)
			draw_circle(center, radius * 0.45, Color("#ffffff"), true, -1.0, true)
		else:
			draw_circle(center, radius, COLOR_LED_OFF, true, -1.0, true)
			var ring_col: Color = Color(COLOR_GOLD, 0.55) if is_first else Color(COLOR_STEEL_BORDER, 0.70)
			draw_circle(center, radius, ring_col, false, 1.3, true)


func _resolve_default_beat_sec(chart: ChartDataScript) -> float:
	if chart.has_method("get_beat_sec"):
		var method_beat: Variant = chart.call("get_beat_sec")
		if (method_beat is float or method_beat is int) and is_finite(float(method_beat)) and float(method_beat) > 0.05:
			return clampf(float(method_beat), 0.15, 2.0)
	var bpm_val: Variant = _get_field(chart, "bpm", null)
	if (bpm_val is float or bpm_val is int) and is_finite(float(bpm_val)) and float(bpm_val) > 10.0:
		return clampf(60.0 / float(bpm_val), 0.15, 2.0)
	if chart.timing != null and is_finite(chart.timing.slot_step_sec) and chart.timing.slot_step_sec > 0.05:
		return clampf(chart.timing.slot_step_sec, 0.15, 2.0)
	return DEFAULT_BEAT_SEC


func _resolve_windows(chart: ChartDataScript, default_beat_sec: float) -> Array[MetronomeWindow]:
	var windows: Array[MetronomeWindow] = []

	if chart.uses_metronome_track():
		for mseg: ChartDataScript.MetronomeSegmentData in chart.metronome_segments:
			if mseg == null or not is_finite(mseg.start_sec) or not is_finite(mseg.end_sec) \
					or mseg.start_sec < 0.0 or mseg.end_sec <= mseg.start_sec:
				continue
			var beat_sec: float = default_beat_sec
			if is_finite(mseg.bpm) and mseg.bpm > 0.0:
				beat_sec = clampf(60.0 / mseg.bpm, 0.15, 2.0)
			var split_sec: float = _get_linked_hazard_start(chart, mseg)
			windows.append(MetronomeWindow.new(mseg.start_sec, mseg.end_sec, beat_sec, true, split_sec))
		return windows

	# Source 1 (兼容旧谱面与单元测试): explicit chart.segments if present and non-empty.
	if "segments" in chart:
		var raw_segments: Variant = chart.get("segments")
		if raw_segments is Array and not (raw_segments as Array).is_empty():
			for seg: Variant in raw_segments:
				var track_type: String = str(_get_field(seg, "track_type", ""))
				var metronome_enabled: bool = bool(_get_field(seg, "metronome_enabled", false))
				if track_type not in ["cliff", "repair"] and not metronome_enabled:
					continue
				var start_sec: float = _read_time_field(seg, ["start_sec", "start_time_sec", "from_sec"], -1.0)
				var end_sec: float = _read_time_field(seg, ["end_sec", "end_time_sec", "to_sec"], -1.0)
				if start_sec < 0.0 or end_sec <= start_sec:
					continue
				var seg_beat: float = default_beat_sec
				var raw_seg_beat: float = _read_time_field(seg, ["beat_sec"], 0.0)
				var raw_seg_bpm: float = _read_time_field(seg, ["bpm"], 0.0)
				if raw_seg_beat > 0.05:
					seg_beat = clampf(raw_seg_beat, 0.15, 2.0)
				elif raw_seg_bpm > 10.0:
					seg_beat = clampf(60.0 / raw_seg_bpm, 0.15, 2.0)
				windows.append(MetronomeWindow.new(start_sec, end_sec, seg_beat, false, -1.0))
			return _merge_windows(windows)

	# Source 2a/2b: legacy node fallbacks.
	if chart.nodes.is_empty():
		return windows

	var sorted_times: PackedFloat64Array = PackedFloat64Array()
	var hazard_times: PackedFloat64Array = PackedFloat64Array()
	for node: ChartDataScript.ChartNodeData in chart.nodes:
		if node == null or not is_finite(node.time_sec):
			continue
		sorted_times.append(node.time_sec)
		if node.effect_type in ["cliff_repair", "cliff_hazard"]:
			hazard_times.append(node.time_sec)

	if not hazard_times.is_empty():
		hazard_times.sort()
		var run_start: float = hazard_times[0]
		var run_end: float = hazard_times[0]
		for i: int in range(1, hazard_times.size()):
			var t: float = hazard_times[i]
			if t - run_end <= EFFECT_GROUP_GAP_SEC:
				run_end = t
			else:
				windows.append(MetronomeWindow.new(
					maxf(0.0, run_start - EFFECT_PAD_SEC),
					run_end + EFFECT_PAD_SEC,
					default_beat_sec
				))
				run_start = t
				run_end = t
		windows.append(MetronomeWindow.new(
			maxf(0.0, run_start - EFFECT_PAD_SEC),
			run_end + EFFECT_PAD_SEC,
			default_beat_sec
		))
		return _merge_windows(windows)

	sorted_times.sort()
	var idx: int = 0
	while idx < sorted_times.size() - 1:
		if sorted_times[idx + 1] - sorted_times[idx] <= DENSE_NODE_GAP_SEC:
			var cluster_start: float = sorted_times[idx]
			var cluster_end: float = sorted_times[idx + 1]
			idx += 1
			while idx < sorted_times.size() - 1 \
					and sorted_times[idx + 1] - sorted_times[idx] <= DENSE_NODE_GAP_SEC:
				cluster_end = sorted_times[idx + 1]
				idx += 1
			windows.append(MetronomeWindow.new(
				maxf(0.0, cluster_start - DENSE_PAD_SEC),
				cluster_end + DENSE_PAD_SEC,
				default_beat_sec
			))
		idx += 1

	return _merge_windows(windows)


func _get_linked_hazard_start(chart: ChartDataScript, window: ChartDataScript.MetronomeSegmentData) -> float:
	if window.linked_segment_id.is_empty():
		return -1.0
	for i: int in range(chart.segments.size()):
		var linked: ChartDataScript.TrackSegmentData = chart.segments[i]
		if linked == null or linked.id != window.linked_segment_id or linked.track_type not in ["cliff", "repair"]:
			continue
		# 兼容链接到紧接悬崖的补道末端的谱面。
		if linked.track_type == "repair" and i > 0:
			var previous: ChartDataScript.TrackSegmentData = chart.segments[i - 1]
			if previous != null and previous.track_type == "cliff" and is_equal_approx(previous.end_sec, linked.start_sec):
				return previous.start_sec
		return linked.start_sec
	return -1.0


func _merge_windows(raw: Array[MetronomeWindow]) -> Array[MetronomeWindow]:
	if raw.size() <= 1:
		return raw
	raw.sort_custom(func(a: MetronomeWindow, b: MetronomeWindow) -> bool: return a.start_sec < b.start_sec)
	var merged: Array[MetronomeWindow] = [raw[0]]
	for i: int in range(1, raw.size()):
		var prev: MetronomeWindow = merged[merged.size() - 1]
		var curr: MetronomeWindow = raw[i]
		if curr.start_sec <= prev.end_sec and is_equal_approx(prev.beat_sec, curr.beat_sec):
			prev.end_sec = maxf(prev.end_sec, curr.end_sec)
		else:
			merged.append(curr)
	return merged


static func _phase_priority(phase: Phase) -> int:
	match phase:
		Phase.ACTIVE:
			return 3
		Phase.LEAD_IN:
			return 2
		Phase.FADE_OUT:
			return 1
	return 0


static func _get_field(target: Variant, field_name: String, fallback: Variant) -> Variant:
	if target == null:
		return fallback
	if target is Dictionary:
		var dict: Dictionary = target
		return dict.get(field_name, fallback)
	if target is Object and field_name in target:
		return (target as Object).get(field_name)
	return fallback


static func _read_time_field(target: Variant, candidate_keys: Array[String], fallback: float) -> float:
	for key: String in candidate_keys:
		var raw: Variant = _get_field(target, key, null)
		if raw is float or raw is int:
			var val: float = float(raw)
			if is_finite(val):
				return val
	return fallback


static func _load_tex(res_path: String) -> Texture2D:
	var global_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(global_path):
		var img: Image = Image.load_from_file(global_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return AssetProviderLib.load_texture(res_path)

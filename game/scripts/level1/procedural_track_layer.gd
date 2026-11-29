class_name ProceduralTrackLayer
extends Node2D

const _ASSET_PROVIDER = preload("res://scripts/core/asset_provider.gd")
const _PERSPECTIVE_MATH = preload("res://scripts/core/perspective_math.gd")
const _CHART_DATA = preload("res://scripts/data/chart_data.gd")

const TRACK_PATH: String = "res://assets/sprites/track/"
const CHART_UI_PATH: String = "res://assets/sprites/ui/chart/"

const SEGMENT_STRAIGHT: String = "straight"
const SEGMENT_LEFT_TURN: String = "left_turn"
const SEGMENT_RIGHT_TURN: String = "right_turn"
const SEGMENT_CLIFF: String = "cliff"
const SEGMENT_REPAIR: String = "repair"

const LEFT_ACCENT: Color = Color("#5be5ff")
const RIGHT_ACCENT: Color = Color("#ffd078")
const CLIFF_ACCENT: Color = Color("#ff5647")
const REPAIR_ACCENT: Color = Color("#6bf5d0")

# Perspective horizontal strip boundaries spanning y = 405.0 (nose) to 959.0 (foreground).
const SLICE_Y_BOUNDS: Array[float] = [
	405.0, 442.0, 480.0, 525.0, 570.0, 610.0, 660.0, 720.0, 795.0, 875.0, 959.0,
]

# Exact rail centerline rows matching WorldStageView.TRACK_CENTER_ROWS:
# Vector3(screen_y, left_rail_center_x, right_rail_center_x).
const TRACK_CENTER_ROWS: Array[Vector3] = [
	Vector3(405.0, 695.0, 695.0),
	Vector3(480.0, 641.0, 657.0),
	Vector3(525.0, 503.0, 644.0),
	Vector3(570.0, 399.0, 705.0),
	Vector3(600.0, 358.0, 739.0),
	Vector3(650.0, 324.0, 737.0),
	Vector3(700.0, 282.0, 719.0),
	Vector3(800.0, 183.0, 660.0),
	Vector3(885.0, 110.0, 623.0),
	Vector3(959.0, 56.0, 596.0),
]

const TRACK_TEXTURES_SPEC: Dictionary = {
	SEGMENT_STRAIGHT: "track_straight_tile.png",
	SEGMENT_LEFT_TURN: "track_branch_left.png",
	SEGMENT_RIGHT_TURN: "track_branch_right.png",
	SEGMENT_CLIFF: "track_cliff_break.png",
	SEGMENT_REPAIR: "track_connect_fx.png",
}

@export var train_nose_contact_anchor: Vector2 = Vector2(695.0, 405.0)

var _built: bool = false
var _source_textures: Dictionary = {}
var _slice_cache: Dictionary = {}
var _slices_by_type: Dictionary = {}

var _slice_overlay_root: Node2D
var _slice_sprites: Array[Sprite2D] = []
var _seam_overlay: SeamOverlayNode
var _cliff_sprite: Sprite2D
var _repair_sprite: Sprite2D
var _turn_indicator_layer: TurnIndicatorLayer

var _active_segment_type: String = SEGMENT_STRAIGHT
var _active_transitions: Array[Dictionary] = []
var _seam_highlights: Array[Dictionary] = []
var _song_time_sec: float = 0.0
var _scroll_phase: float = 0.0


class SeamOverlayNode extends Node2D:
	var highlights: Array[Dictionary] = []
	var song_time: float = 0.0

	func _draw() -> void:
		for item: Dictionary in highlights:
			var y: float = float(item.get("y", 600.0))
			var center_x: float = float(item.get("x", 600.0))
			var half_w: float = float(item.get("half_width", 110.0))
			var color: Color = item.get("color", Color("#5be5ff"))
			var fx_mode: String = String(item.get("fx_mode", "seam_smooth"))
			var alpha: float = clampf(float(item.get("alpha", 0.65)), 0.0, 1.0)
			var p0: Vector2 = Vector2(center_x - half_w, y)
			var p1: Vector2 = Vector2(center_x + half_w, y)

			if fx_mode == "cliff_warning_cut":
				var pulse: float = 0.65 + 0.35 * sin(song_time * 16.0)
				draw_line(p0, p1, Color(color, 0.35 * alpha * pulse), 16.0, true)
				draw_dashed_line(p0, p1, Color(color, 0.92 * alpha), 4.0, 12.0)
			elif fx_mode == "repair_bridge_glow":
				var glow: float = 0.72 + 0.28 * sin(song_time * 11.0)
				draw_line(p0, p1, Color(color, 0.30 * alpha * glow), 18.0, true)
				draw_line(p0, p1, Color(Color.WHITE, 0.80 * alpha * glow), 3.0, true)
			else:
				draw_line(p0, p1, Color(color, 0.28 * alpha), 10.0, true)
				draw_line(p0, p1, Color(color, 0.72 * alpha), 2.5, true)


class TurnIndicatorLayer extends Node2D:
	var active: bool = false
	var direction: String = "left"
	var target_slot: int = 0
	var approach_progress: float = 0.0
	var time_to_node: float = 0.0
	var has_target_node: bool = false
	var scroll_phase: float = 0.0
	var song_time: float = 0.0
	var contact_anchor: Vector2 = Vector2(695.0, 405.0)
	var left_arrow_tex: Texture2D
	var right_arrow_tex: Texture2D

	func configure_state(
		is_active: bool,
		turn_dir: String,
		slot_num: int,
		progress: float,
		dt_to_node: float,
		from_node: bool,
		phase: float,
		t_sec: float,
		anchor: Vector2
	) -> void:
		active = is_active
		direction = "left" if turn_dir == "left" else "right"
		target_slot = slot_num
		approach_progress = clampf(progress, 0.0, 1.15)
		time_to_node = dt_to_node
		has_target_node = from_node
		scroll_phase = phase
		song_time = t_sec
		contact_anchor = anchor
		visible = active
		queue_redraw()

	func _draw() -> void:
		if not active:
			return

		var is_left: bool = direction == "left"
		var accent: Color = LEFT_ACCENT if is_left else RIGHT_ACCENT
		var intensity: float = lerpf(0.45, 1.0, clampf(approach_progress, 0.0, 1.0)) if has_target_node else 0.72
		var in_judge_zone: bool = has_target_node and absf(time_to_node) <= 0.22
		var pulse: float = 0.78 + 0.22 * sin(song_time * (18.0 if in_judge_zone else 9.0))

		_draw_guidance_light_strip(is_left, accent, intensity, pulse)
		_draw_flowing_arrows(is_left, accent, intensity, pulse)
		_draw_floating_sign(is_left, accent, intensity, pulse, in_judge_zone)

	func _draw_guidance_light_strip(is_left: bool, accent: Color, intensity: float, pulse: float) -> void:
		var anchor_delta: Vector2 = contact_anchor - Vector2(TRACK_CENTER_ROWS[0].y, TRACK_CENTER_ROWS[0].x)
		var left_edge: PackedVector2Array = PackedVector2Array()
		var right_edge: PackedVector2Array = PackedVector2Array()
		var center_pts: PackedVector2Array = PackedVector2Array()

		var row_count: int = TRACK_CENTER_ROWS.size()
		for i: int in range(row_count):
			var row: Vector3 = TRACK_CENTER_ROWS[i]
			var depth_from_nose: float = float(i) / float(row_count - 1) # 0 at nose, 1 at bottom
			var progress: float = 1.0 - depth_from_nose
			var base_x: float = row.y if is_left else row.z
			var center: Vector2 = Vector2(base_x, row.x) + anchor_delta * progress
			var half_w: float = lerpf(24.0, 92.0, depth_from_nose)
			center_pts.append(center)
			left_edge.append(center - Vector2(half_w, 0.0))
			right_edge.append(center + Vector2(half_w, 0.0))

		# Translucent perspective ribbon polygon along the target branch rail.
		for i: int in range(row_count - 1):
			var d0: float = float(i) / float(row_count - 1)
			var d1: float = float(i + 1) / float(row_count - 1)
			var wave0: float = 0.65 + 0.35 * sin((d0 * 5.0 + song_time * 4.5) * PI)
			var wave1: float = 0.65 + 0.35 * sin((d1 * 5.0 + song_time * 4.5) * PI)
			var fade0: float = smoothstep(0.0, 0.12, d0) * smoothstep(0.0, 0.14, 1.0 - d0)
			var fade1: float = smoothstep(0.0, 0.12, d1) * smoothstep(0.0, 0.14, 1.0 - d1)
			var a0: float = 0.24 * intensity * pulse * wave0 * maxf(fade0, 0.18)
			var a1: float = 0.24 * intensity * pulse * wave1 * maxf(fade1, 0.18)
			var quad: PackedVector2Array = PackedVector2Array([
				left_edge[i], right_edge[i], right_edge[i + 1], left_edge[i + 1],
			])
			var colors: PackedColorArray = PackedColorArray([
				Color(accent, a0), Color(accent, a0), Color(accent, a1), Color(accent, a1),
			])
			draw_polygon(quad, colors)

		# Glowing guide rails on left/right borders and crisp centerline.
		draw_polyline(left_edge, Color(accent, 0.58 * intensity * pulse), 3.0, true)
		draw_polyline(right_edge, Color(accent, 0.58 * intensity * pulse), 3.0, true)
		draw_polyline(center_pts, Color(Color.WHITE, 0.32 * intensity * pulse), 2.2, true)

	func _draw_flowing_arrows(is_left: bool, accent: Color, intensity: float, pulse: float) -> void:
		var arrow_tex: Texture2D = left_arrow_tex if is_left else right_arrow_tex
		var arrow_count: int = 5
		var flow_rate: float = scroll_phase * 0.75 + song_time * 0.35
		for i: int in range(arrow_count):
			var z: float = fposmod(float(i) / float(arrow_count) + flow_rate, 1.0)
			var p0: Vector2 = _sample_rail_center(z, direction, contact_anchor)
			var p1: Vector2 = _sample_rail_center(minf(z + 0.05, 1.0), direction, contact_anchor)
			var tangent: Vector2 = p1 - p0
			var edge_fade: float = smoothstep(0.0, 0.12, z) * smoothstep(0.0, 0.15, 1.0 - z)
			var depth_scale: float = lerpf(1.15, 0.44, z)
			var arrow_alpha: float = edge_fade * intensity * (0.65 + 0.35 * pulse)
			if arrow_alpha <= 0.02:
				continue

			if arrow_tex != null:
				var draw_sz: Vector2 = Vector2(58.0, 34.0) * depth_scale
				var tint: Color = Color(accent.lerp(Color.WHITE, 0.38), arrow_alpha)
				draw_texture_rect(arrow_tex, Rect2(p0 - draw_sz * 0.5, draw_sz), false, tint)
			else:
				var forward: Vector2 = tangent.normalized() if tangent.length_squared() > 0.001 else Vector2(0.0, -1.0)
				var side: Vector2 = Vector2(-forward.y, forward.x)
				var sz: float = 24.0 * depth_scale
				var chevron: PackedVector2Array = PackedVector2Array([
					p0 - forward * sz * 0.45 - side * sz * 0.85,
					p0 + forward * sz * 0.55,
					p0 - forward * sz * 0.45 + side * sz * 0.85,
				])
				draw_polyline(chevron, Color(accent, arrow_alpha), maxf(2.5, 4.5 * depth_scale), true)

	func _draw_floating_sign(
		is_left: bool,
		accent: Color,
		intensity: float,
		pulse: float,
		in_judge_zone: bool
	) -> void:
		var dir_sign: float = -1.0 if is_left else 1.0
		var sign_scale: float = lerpf(0.92, 1.08, clampf(approach_progress, 0.0, 1.0)) if has_target_node else 0.96
		if in_judge_zone:
			sign_scale += 0.04 * pulse
		var box_size: Vector2 = Vector2(216.0, 56.0) * sign_scale
		var float_bob: float = sin(song_time * 6.5) * 3.0
		var center: Vector2 = contact_anchor + Vector2(dir_sign * 150.0, -96.0 + float_bob)
		center.x = clampf(center.x, 220.0, _PERSPECTIVE_MATH.VIEWPORT_SIZE.x - 220.0)
		center.y = clampf(center.y, 110.0, 355.0)
		var rect: Rect2 = Rect2(center - box_size * 0.5, box_size)

		var bg_alpha: float = lerpf(0.62, 0.92, intensity)
		draw_rect(rect.grow(4.0), Color(accent, 0.22 * intensity * pulse))
		draw_rect(rect, Color(0.05, 0.11, 0.18, bg_alpha))
		draw_rect(rect, Color(accent, (0.98 if in_judge_zone else 0.78) * intensity), false, 2.5, true)

		# Small pointer line toward the target branch rail.
		var stem_end: Vector2 = contact_anchor + Vector2(dir_sign * 42.0, -14.0)
		draw_line(
			Vector2(center.x - dir_sign * box_size.x * 0.22, rect.end.y),
			stem_end,
			Color(accent, 0.55 * intensity),
			2.0,
			true
		)

		# Arrow texture on the leading side of the badge.
		var arrow_tex: Texture2D = left_arrow_tex if is_left else right_arrow_tex
		var icon_sz: Vector2 = Vector2(30.0, 18.0) * sign_scale
		var icon_pos: Vector2 = Vector2(rect.position.x + 12.0 * sign_scale, rect.position.y + 11.0 * sign_scale)
		if arrow_tex != null:
			draw_texture_rect(arrow_tex, Rect2(icon_pos, icon_sz), false, Color(accent.lerp(Color.WHITE, 0.35), intensity))

		# Label text ("← 左转 · 槽位 1" / "→ 右转 · 槽位 2").
		var font: Font = ThemeDB.fallback_font
		if font != null:
			var label: String = ""
			if has_target_node and target_slot > 0:
				label = ("← 左转 · 槽位 %d" if is_left else "→ 右转 · 槽位 %d") % target_slot
			else:
				label = "← 左轨转向" if is_left else "→ 右轨转向"
			var font_size: int = maxi(14, roundi(17.0 * sign_scale))
			var text_pos: Vector2 = Vector2(
				rect.position.x + (48.0 if arrow_tex != null else 14.0) * sign_scale,
				rect.position.y + 27.0 * sign_scale
			)
			draw_string(font, text_pos + Vector2(1.0, 1.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, Color(0.0, 0.0, 0.0, 0.85 * intensity))
			draw_string(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, Color(0.95, 0.99, 1.0, intensity))

		# Distance approach progress bar at the bottom of the floating sign.
		var bar_margin: float = 12.0 * sign_scale
		var bar_h: float = 7.0 * sign_scale
		var bar_rect: Rect2 = Rect2(
			rect.position.x + bar_margin,
			rect.end.y - bar_h - 8.0 * sign_scale,
			rect.size.x - bar_margin * 2.0,
			bar_h
		)
		draw_rect(bar_rect, Color(0.12, 0.22, 0.32, 0.85 * intensity))
		var fill_ratio: float = clampf(approach_progress, 0.0, 1.0) if has_target_node else 1.0
		var fill_rect: Rect2 = Rect2(bar_rect.position, Vector2(bar_rect.size.x * fill_ratio, bar_rect.size.y))
		var bar_color: Color = Color.WHITE if in_judge_zone and pulse > 0.88 else accent
		draw_rect(fill_rect, Color(bar_color, 0.95 * intensity))

	static func _sample_rail_center(z: float, turn_dir: String, anchor: Vector2) -> Vector2:
		var proj: Dictionary = _PERSPECTIVE_MATH.project_track_point(z, anchor)
		var scale_factor: float = float(proj["scale"])
		var progress: float = clampf(inverse_lerp(1.35, 0.36, scale_factor), 0.0, 1.0)
		var first: Vector3 = TRACK_CENTER_ROWS[0]
		var last: Vector3 = TRACK_CENTER_ROWS[TRACK_CENTER_ROWS.size() - 1]
		var y: float = lerpf(last.x, first.x, progress)
		var x: float = first.y if turn_dir == "left" else first.z
		for i: int in range(1, TRACK_CENTER_ROWS.size()):
			var lower: Vector3 = TRACK_CENTER_ROWS[i]
			if y <= lower.x:
				var upper: Vector3 = TRACK_CENTER_ROWS[i - 1]
				var t: float = inverse_lerp(upper.x, lower.x, y)
				x = lerpf(upper.y, lower.y, t) if turn_dir == "left" else lerpf(upper.z, lower.z, t)
				break
		return Vector2(x, y) + (anchor - Vector2(first.y, first.x)) * progress


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true

	_slice_overlay_root = Node2D.new()
	_slice_overlay_root.name = "SliceOverlayRoot"
	_slice_overlay_root.z_index = 1
	add_child(_slice_overlay_root)

	_load_and_slice_track_textures()

	var band_count: int = SLICE_Y_BOUNDS.size() - 1
	for i: int in range(band_count):
		var sp: Sprite2D = Sprite2D.new()
		sp.name = "TrackSlice_%02d" % i
		sp.centered = false
		sp.position = Vector2(0.0, SLICE_Y_BOUNDS[i])
		sp.visible = false
		_slice_overlay_root.add_child(sp)
		_slice_sprites.append(sp)

	_seam_overlay = SeamOverlayNode.new()
	_seam_overlay.name = "AutoBrushSeamOverlay"
	_seam_overlay.z_index = 2
	add_child(_seam_overlay)

	_cliff_sprite = Sprite2D.new()
	_cliff_sprite.name = "ProceduralCliffOverlay"
	_cliff_sprite.texture = _source_textures.get(SEGMENT_CLIFF)
	_cliff_sprite.z_index = 3
	_cliff_sprite.visible = false
	add_child(_cliff_sprite)

	_repair_sprite = Sprite2D.new()
	_repair_sprite.name = "ProceduralRepairOverlay"
	_repair_sprite.texture = _source_textures.get(SEGMENT_REPAIR)
	_repair_sprite.z_index = 4
	_repair_sprite.visible = false
	add_child(_repair_sprite)

	_turn_indicator_layer = TurnIndicatorLayer.new()
	_turn_indicator_layer.name = "TurnIndicatorLayer"
	_turn_indicator_layer.z_index = 6
	_turn_indicator_layer.left_arrow_tex = _load_tex(CHART_UI_PATH + "ui_chart_arrow_left.png")
	_turn_indicator_layer.right_arrow_tex = _load_tex(CHART_UI_PATH + "ui_chart_arrow_right.png")
	add_child(_turn_indicator_layer)

	reset_state()


func _load_and_slice_track_textures() -> void:
	_source_textures.clear()
	_slice_cache.clear()
	_slices_by_type.clear()

	var band_count: int = SLICE_Y_BOUNDS.size() - 1
	var total_depth_h: float = SLICE_Y_BOUNDS[band_count] - SLICE_Y_BOUNDS[0]

	for track_type_key: Variant in TRACK_TEXTURES_SPEC.keys():
		var track_type: String = String(track_type_key)
		var file_name: String = String(TRACK_TEXTURES_SPEC[track_type])
		var prefer_source: bool = track_type in [SEGMENT_STRAIGHT, SEGMENT_LEFT_TURN, SEGMENT_RIGHT_TURN]
		var tex: Texture2D = _load_tex(TRACK_PATH + file_name, prefer_source)
		if tex == null:
			continue
		_source_textures[track_type] = tex
		var tex_size: Vector2 = tex.get_size()
		var is_full_viewport: bool = tex_size.y >= SLICE_Y_BOUNDS[band_count] - 1.0

		var list: Array[AtlasTexture] = []
		for i: int in range(band_count):
			var y0: float = SLICE_Y_BOUNDS[i]
			var y1: float = SLICE_Y_BOUNDS[i + 1]
			if not is_full_viewport:
				y0 = roundf((y0 - SLICE_Y_BOUNDS[0]) * tex_size.y / total_depth_h)
				y1 = roundf((y1 - SLICE_Y_BOUNDS[0]) * tex_size.y / total_depth_h)
			y0 = clampf(y0, 0.0, tex_size.y - 1.0)
			y1 = clampf(y1, y0 + 1.0, tex_size.y)

			var atlas: AtlasTexture = AtlasTexture.new()
			atlas.atlas = tex
			atlas.region = Rect2(0.0, y0, tex_size.x, y1 - y0)
			atlas.filter_clip = true
			list.append(atlas)
			_slice_cache["%s:%d" % [track_type, i]] = atlas
		_slices_by_type[track_type] = list


func get_slice_texture(track_type: String, slice_index: int) -> AtlasTexture:
	_ensure_built()
	var key: String = "%s:%d" % [normalize_segment_type(track_type), slice_index]
	return _slice_cache.get(key) as AtlasTexture


func get_slice_count() -> int:
	_ensure_built()
	return _slice_cache.size()


func get_active_segment_type() -> String:
	_ensure_built()
	return _active_segment_type


func is_turn_indicator_visible() -> bool:
	_ensure_built()
	return _turn_indicator_layer != null and _turn_indicator_layer.active


func get_last_transitions() -> Array[Dictionary]:
	return _active_transitions


func reset_state() -> void:
	_ensure_built()
	_active_segment_type = SEGMENT_STRAIGHT
	_active_transitions.clear()
	_seam_highlights.clear()
	_song_time_sec = 0.0
	_scroll_phase = 0.0
	_hide_all_slice_sprites()
	if _cliff_sprite != null:
		_cliff_sprite.visible = false
	if _repair_sprite != null:
		_repair_sprite.visible = false
	_seam_overlay.highlights = []
	_seam_overlay.song_time = _song_time_sec
	_seam_overlay.queue_redraw()
	if _turn_indicator_layer != null:
		_turn_indicator_layer.configure_state(false, "left", 0, 0.0, 0.0, false, 0.0, 0.0, train_nose_contact_anchor)


func sync_timeline(
	song_time_sec: float,
	scroll_phase: float,
	lever_state: String,
	chart: _CHART_DATA,
	resolved_ids: Dictionary,
	hazard_state: String = "normal"
) -> void:
	_ensure_built()
	_song_time_sec = maxf(song_time_sec, 0.0)
	_scroll_phase = scroll_phase
	_hide_all_slice_sprites()
	_seam_highlights.clear()
	_cliff_sprite.visible = false
	_repair_sprite.visible = false

	var normalized_lever: String = lever_state if lever_state == "left" or lever_state == "right" else "center"
	var chart_segments: Array = _extract_chart_segments(chart)
	_active_transitions = resolve_auto_brush_transitions(chart_segments)

	# 1. Inspect upcoming chart node for pre-lay branch slices & turn guidance.
	var next_node_info: Dictionary = _find_upcoming_turn_node(_song_time_sec, chart, resolved_ids)
	var has_upcoming_node: bool = bool(next_node_info.get("found", false))
	var upcoming_dir: String = String(next_node_info.get("direction", "left"))
	var upcoming_slot: int = int(next_node_info.get("target_slot", 0))
	var upcoming_dt: float = float(next_node_info.get("dt", 99.0))
	var upcoming_lead: float = float(next_node_info.get("lead_time", 2.0))
	var upcoming_z: float = clampf(1.0 - upcoming_dt / maxf(upcoming_lead, 0.1), 0.0, 1.15)

	# 2. Inspect active or approaching explicit segment from `chart.segments`.
	var seg_info: Dictionary = _find_relevant_segment(_song_time_sec, chart_segments, 1.8)
	var seg_type: String = String(seg_info.get("type", SEGMENT_STRAIGHT))
	var seg_is_active: bool = bool(seg_info.get("active", false))
	var seg_is_approaching: bool = bool(seg_info.get("approaching", false))
	var seg_z: float = float(seg_info.get("z", 0.5))

	# 3. Determine active segment type (hazard > explicit segment > lever/upcoming turn > straight).
	if hazard_state == "cliff_fall" or hazard_state == "blackout":
		_active_segment_type = SEGMENT_CLIFF
	elif hazard_state == "recover":
		_active_segment_type = SEGMENT_REPAIR
	elif seg_is_active and seg_type != SEGMENT_STRAIGHT:
		_active_segment_type = seg_type
	elif normalized_lever == "left":
		_active_segment_type = SEGMENT_LEFT_TURN
	elif normalized_lever == "right":
		_active_segment_type = SEGMENT_RIGHT_TURN
	elif seg_is_approaching and seg_type in [SEGMENT_CLIFF, SEGMENT_REPAIR]:
		_active_segment_type = seg_type
	else:
		_active_segment_type = SEGMENT_STRAIGHT

	# 4. Render procedural perspective slices & rule-tile overlays ONLY when needed
	#    (keeps normal straight cruising visually clean without obstructing base art).
	if _active_segment_type == SEGMENT_CLIFF or (seg_is_approaching and seg_type == SEGMENT_CLIFF):
		var cliff_z: float = 0.92 if hazard_state == "cliff_fall" else clampf(seg_z, 0.08, 0.96)
		_render_cliff_overlay(cliff_z, normalized_lever, hazard_state == "cliff_fall")
	elif _active_segment_type == SEGMENT_REPAIR or (seg_is_approaching and seg_type == SEGMENT_REPAIR):
		var repair_z: float = 0.85 if hazard_state == "recover" else clampf(seg_z, 0.08, 0.95)
		_render_repair_overlay(repair_z, normalized_lever, hazard_state == "recover")

	# Turn nodes take precedence over the explicit segment preview.
	var turn_type: String = SEGMENT_STRAIGHT
	var turn_z: float = 0.0
	if has_upcoming_node:
		turn_type = SEGMENT_LEFT_TURN if upcoming_dir == "left" else SEGMENT_RIGHT_TURN
		turn_z = upcoming_z
	elif seg_type == SEGMENT_LEFT_TURN or seg_type == SEGMENT_RIGHT_TURN:
		turn_type = seg_type
		turn_z = seg_z
	else:
		var turn_segment: Dictionary = _find_relevant_segment(_song_time_sec, chart_segments, 1.8, true)
		turn_type = turn_segment["type"]
		turn_z = turn_segment["z"]

	var has_turn: bool = turn_type != SEGMENT_STRAIGHT
	var turn_direction: String = "left" if turn_type == SEGMENT_LEFT_TURN else "right"
	if has_turn:
		if normalized_lever != turn_direction:
			_render_prelay_branch_slices(turn_type, turn_z, turn_direction)
		else:
			_render_locked_turn_seam(turn_z, turn_direction)

	# Render any auto-brush transition seams approaching within 1.8s.
	for transition: Dictionary in _active_transitions:
		var t_sec: float = float(transition.get("transition_time_sec", -999.0))
		var dt_tr: float = t_sec - _song_time_sec
		if dt_tr >= -0.15 and dt_tr <= 1.8:
			var tz: float = clampf(1.0 - dt_tr / 1.8, 0.05, 0.98)
			var dir_hint: String = "left" if String(transition.get("to_type", "")) == SEGMENT_LEFT_TURN else "right"
			var pt: Vector2 = sample_rail_center(tz, dir_hint, train_nose_contact_anchor)
			_seam_highlights.append({
				"x": pt.x,
				"y": pt.y,
				"half_width": lerpf(120.0, 42.0, tz),
				"color": transition.get("accent_color", LEFT_ACCENT),
				"fx_mode": String(transition.get("fx_mode", "seam_smooth")),
				"alpha": smoothstep(0.0, 0.15, tz) * smoothstep(0.0, 0.12, 1.0 - tz),
			})

	_seam_overlay.highlights = _seam_highlights
	_seam_overlay.song_time = _song_time_sec
	_seam_overlay.queue_redraw()

	# 5. Update TurnIndicatorLayer (guidance light strip + floating turn sign).
	_turn_indicator_layer.configure_state(
		has_turn or normalized_lever != "center",
		turn_direction if has_turn else normalized_lever,
		upcoming_slot,
		turn_z if has_turn else 0.65,
		upcoming_dt if has_upcoming_node else 0.0,
		has_upcoming_node,
		_scroll_phase,
		_song_time_sec,
		train_nose_contact_anchor
	)


func _render_prelay_branch_slices(track_type: String, approach_z: float, direction: String) -> void:
	var slices: Variant = _slices_by_type.get(track_type)
	if not (slices is Array):
		return
	var slice_list: Array = slices
	var band_count: int = slice_list.size()
	if band_count == 0:
		return

	# approach_z goes 0.0 (foreground/bottom slice band_count-1) -> 1.0 (nose/top slice 0).
	var center_band_f: float = lerpf(float(band_count - 1), 0.0, clampf(approach_z, 0.0, 1.0))
	var accent: Color = LEFT_ACCENT if direction == "left" else RIGHT_ACCENT
	var tint: Color = Color.WHITE.lerp(accent, 0.25)

	for i: int in range(mini(band_count, _slice_sprites.size())):
		var dist: float = absf(float(i) - center_band_f)
		if dist > 2.6:
			continue
		var weight: float = clampf(1.0 - dist / 2.6, 0.0, 1.0)
		var alpha: float = weight * lerpf(0.32, 0.62, clampf(approach_z, 0.0, 1.0))
		var sp: Sprite2D = _slice_sprites[i]
		sp.texture = slice_list[i] as Texture2D
		sp.position = Vector2(0.0, SLICE_Y_BOUNDS[i])
		sp.modulate = Color(tint.r, tint.g, tint.b, alpha)
		sp.visible = alpha > 0.03

	var seam_pt: Vector2 = sample_rail_center(clampf(approach_z, 0.05, 0.96), direction, train_nose_contact_anchor)
	_seam_highlights.append({
		"x": seam_pt.x,
		"y": seam_pt.y,
		"half_width": lerpf(118.0, 40.0, clampf(approach_z, 0.0, 1.0)),
		"color": accent,
		"fx_mode": "turn_feather",
		"alpha": 0.72,
	})


func _render_locked_turn_seam(approach_z: float, direction: String) -> void:
	var accent: Color = LEFT_ACCENT if direction == "left" else RIGHT_ACCENT
	var seam_pt: Vector2 = sample_rail_center(clampf(approach_z, 0.05, 0.96), direction, train_nose_contact_anchor)
	_seam_highlights.append({
		"x": seam_pt.x,
		"y": seam_pt.y,
		"half_width": lerpf(104.0, 34.0, clampf(approach_z, 0.0, 1.0)),
		"color": accent,
		"fx_mode": "seam_smooth",
		"alpha": 0.55,
	})


func _render_cliff_overlay(cliff_z: float, lever_state: String, is_falling: bool) -> void:
	var dir_hint: String = "left" if lever_state == "left" else "right"
	var proj_pt: Vector2 = sample_rail_center(cliff_z, dir_hint, train_nose_contact_anchor)
	var depth_scale: float = lerpf(1.25, 0.48, cliff_z)
	if _cliff_sprite.texture != null:
		_cliff_sprite.position = proj_pt
		_cliff_sprite.scale = Vector2.ONE * (depth_scale * 0.85)
		_cliff_sprite.modulate = Color(1.0, 0.88, 0.85, 0.95 if is_falling else 0.82)
		_cliff_sprite.visible = true

	_seam_highlights.append({
		"x": proj_pt.x,
		"y": proj_pt.y,
		"half_width": lerpf(135.0, 52.0, cliff_z),
		"color": CLIFF_ACCENT,
		"fx_mode": "cliff_warning_cut",
		"alpha": 0.95,
	})


func _render_repair_overlay(repair_z: float, lever_state: String, is_recovering: bool) -> void:
	var dir_hint: String = "left" if lever_state == "left" else "right"
	var proj_pt: Vector2 = sample_rail_center(repair_z, dir_hint, train_nose_contact_anchor)
	var depth_scale: float = lerpf(1.20, 0.46, repair_z)
	if _repair_sprite.texture != null:
		var shimmer: float = 0.72 + 0.28 * sin(_song_time_sec * 12.0)
		_repair_sprite.position = proj_pt
		_repair_sprite.scale = Vector2.ONE * (depth_scale * 0.92)
		_repair_sprite.modulate = Color(0.85, 1.0, 0.96, (0.92 if is_recovering else 0.78) * shimmer)
		_repair_sprite.visible = true

	_seam_highlights.append({
		"x": proj_pt.x,
		"y": proj_pt.y,
		"half_width": lerpf(130.0, 48.0, repair_z),
		"color": REPAIR_ACCENT,
		"fx_mode": "repair_bridge_glow",
		"alpha": 0.90,
	})


func _hide_all_slice_sprites() -> void:
	for sp: Sprite2D in _slice_sprites:
		sp.visible = false


func _find_upcoming_turn_node(song_time_sec: float, chart: _CHART_DATA, resolved_ids: Dictionary) -> Dictionary:
	if chart == null:
		return {"found": false}
	var best_node: _CHART_DATA.ChartNodeData = null
	var best_dt: float = INF
	var best_lead: float = 2.0

	for node: _CHART_DATA.ChartNodeData in chart.nodes:
		if node == null or node.direction not in ["left", "right"]:
			continue
		if resolved_ids.has(node.id) and (resolved_ids[node.id] != "hit" or song_time_sec > node.time_sec):
			continue
		var lead_time: float = maxf(chart.get_node_lead_time(node), 0.1)
		var dt: float = node.time_sec - song_time_sec
		if dt < -0.15 or dt > lead_time:
			continue
		if dt < best_dt:
			best_dt = dt
			best_node = node
			best_lead = lead_time

	if best_node == null:
		return {"found": false}
	return {
		"found": true,
		"node_id": best_node.id,
		"direction": best_node.direction,
		"target_slot": best_node.target_slot,
		"dt": best_dt,
		"lead_time": best_lead,
	}


func _find_relevant_segment(
	song_time_sec: float, segments: Array, preview_window_sec: float, turns_only: bool = false
) -> Dictionary:
	var best_approach: Dictionary = {"type": SEGMENT_STRAIGHT, "active": false, "approaching": false, "z": 0.0}
	var closest_dt: float = INF
	for seg: Variant in segments:
		var seg_type: String = _extract_segment_type(seg)
		if seg_type == SEGMENT_STRAIGHT or (
			turns_only and seg_type != SEGMENT_LEFT_TURN and seg_type != SEGMENT_RIGHT_TURN
		):
			continue
		var start_sec: float = float(_read_prop(seg, "start_sec", _read_prop(seg, "start_time_sec", _read_prop(seg, "start_time", 0.0))))
		var end_sec: float = float(_read_prop(seg, "end_sec", _read_prop(seg, "end_time_sec", _read_prop(seg, "end_time", start_sec + 0.5))))
		if end_sec <= start_sec:
			continue
		if song_time_sec >= start_sec and song_time_sec < end_sec:
			var span: float = maxf(end_sec - start_sec, 0.05)
			var progress_in_seg: float = clampf((song_time_sec - start_sec) / span, 0.0, 1.0)
			return {
				"type": seg_type,
				"active": true,
				"approaching": false,
				"z": lerpf(0.70, 0.96, progress_in_seg),
			}
		var dt: float = start_sec - song_time_sec
		if dt > 0.0 and dt <= preview_window_sec and dt < closest_dt:
			closest_dt = dt
			best_approach = {
				"type": seg_type,
				"active": false,
				"approaching": true,
				"z": clampf(1.0 - dt / maxf(preview_window_sec, 0.1), 0.0, 1.0),
			}
	return best_approach


static func resolve_auto_brush_transitions(segments: Array) -> Array[Dictionary]:
	var transitions: Array[Dictionary] = []
	if segments.size() < 2:
		return transitions

	for i: int in range(1, segments.size()):
		var prev_seg: Variant = segments[i - 1]
		var next_seg: Variant = segments[i]
		var prev_type: String = _extract_segment_type(prev_seg)
		var next_type: String = _extract_segment_type(next_seg)
		if prev_type == next_type:
			continue

		var boundary_sec: float = float(_read_prop(
			next_seg,
			"start_sec",
			_read_prop(next_seg, "start_time_sec", _read_prop(prev_seg, "end_sec", float(i)))
		))

		var fx_mode: String = "seam_smooth"
		var blend_slices: int = 2
		var blend_alpha: float = 0.65
		var accent_color: Color = LEFT_ACCENT

		if next_type == SEGMENT_CLIFF:
			fx_mode = "cliff_warning_cut"
			blend_slices = 3
			blend_alpha = 0.92
			accent_color = CLIFF_ACCENT
		elif next_type == SEGMENT_REPAIR:
			fx_mode = "repair_bridge_glow"
			blend_slices = 3
			blend_alpha = 0.88
			accent_color = REPAIR_ACCENT
		elif prev_type == SEGMENT_STRAIGHT and next_type == SEGMENT_LEFT_TURN:
			fx_mode = "turn_feather"
			blend_slices = 3
			blend_alpha = 0.72
			accent_color = LEFT_ACCENT
		elif prev_type == SEGMENT_STRAIGHT and next_type == SEGMENT_RIGHT_TURN:
			fx_mode = "turn_feather"
			blend_slices = 3
			blend_alpha = 0.72
			accent_color = RIGHT_ACCENT
		elif (prev_type == SEGMENT_LEFT_TURN and next_type == SEGMENT_RIGHT_TURN) or (
			prev_type == SEGMENT_RIGHT_TURN and next_type == SEGMENT_LEFT_TURN
		):
			fx_mode = "turn_cross"
			blend_slices = 3
			blend_alpha = 0.78
			accent_color = LEFT_ACCENT if next_type == SEGMENT_LEFT_TURN else RIGHT_ACCENT
		elif prev_type == SEGMENT_REPAIR:
			fx_mode = "repair_exit_seal"
			blend_slices = 2
			blend_alpha = 0.70
			accent_color = REPAIR_ACCENT

		transitions.append({
			"from_index": i - 1,
			"to_index": i,
			"from_type": prev_type,
			"to_type": next_type,
			"rule_id": "%s_to_%s" % [prev_type, next_type],
			"transition_time_sec": boundary_sec,
			"blend_slices": blend_slices,
			"blend_alpha": blend_alpha,
			"accent_color": accent_color,
			"fx_mode": fx_mode,
		})

	return transitions


static func sample_rail_center(z: float, direction: String, contact_anchor: Vector2) -> Vector2:
	var proj: Dictionary = _PERSPECTIVE_MATH.project_track_point(z, contact_anchor)
	var scale_factor: float = float(proj["scale"])
	var progress: float = clampf(inverse_lerp(1.35, 0.36, scale_factor), 0.0, 1.0)
	var first: Vector3 = TRACK_CENTER_ROWS[0]
	var last: Vector3 = TRACK_CENTER_ROWS[TRACK_CENTER_ROWS.size() - 1]
	var y: float = lerpf(last.x, first.x, progress)
	var x: float = first.y if direction == "left" else first.z
	for i: int in range(1, TRACK_CENTER_ROWS.size()):
		var lower: Vector3 = TRACK_CENTER_ROWS[i]
		if y <= lower.x:
			var upper: Vector3 = TRACK_CENTER_ROWS[i - 1]
			var t: float = inverse_lerp(upper.x, lower.x, y)
			x = lerpf(upper.y, lower.y, t) if direction == "left" else lerpf(upper.z, lower.z, t)
			break
	return Vector2(x, y) + (contact_anchor - Vector2(first.y, first.x)) * progress


static func normalize_segment_type(raw_type: Variant) -> String:
	var text: String = String(raw_type).strip_edges().to_lower()
	match text:
		"left", "left_turn":
			return SEGMENT_LEFT_TURN
		"right", "right_turn":
			return SEGMENT_RIGHT_TURN
		"cliff", "cliff_fall", "hazard", "broken", "gap":
			return SEGMENT_CLIFF
		"repair", "bridge", "recover", "patch", "mend":
			return SEGMENT_REPAIR
		_:
			return SEGMENT_STRAIGHT


static func _extract_segment_type(seg: Variant) -> String:
	if seg is String or seg is StringName:
		return normalize_segment_type(seg)
	return normalize_segment_type(
		_read_prop(
			seg, "track_type",
			_read_prop(seg, "type", _read_prop(seg, "segment_type", _read_prop(seg, "kind", SEGMENT_STRAIGHT)))
		)
	)


static func _extract_chart_segments(chart: _CHART_DATA) -> Array:
	return chart.segments if chart != null else []


static func _read_prop(item: Variant, key: String, fallback: Variant) -> Variant:
	if item is Dictionary:
		var dict: Dictionary = item
		return dict.get(key, fallback)
	if item is Object:
		var obj: Object = item
		if key in obj:
			var val: Variant = obj.get(key)
			if val != null:
				return val
	return fallback


static func _load_tex(res_path: String, prefer_source: bool = false) -> Texture2D:
	var source_path: String = ProjectSettings.globalize_path(res_path)
	if prefer_source and FileAccess.file_exists(source_path):
		var image: Image = Image.load_from_file(source_path)
		if image != null and not image.is_empty():
			return ImageTexture.create_from_image(image)
	return _ASSET_PROVIDER.load_texture(res_path)

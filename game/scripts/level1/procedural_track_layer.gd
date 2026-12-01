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

const BRUSH_LEAD_SEC: float = 1.8
const BRUSH_FAR_Z: float = 1.24
const BRIDGE_WIPE_DURATION_SEC: float = 0.28

@export var train_nose_contact_anchor: Vector2 = Vector2(695.0, 405.0)

var perspective_config := _PERSPECTIVE_MATH.PerspectiveConfig.new()
var _brush_spans: Array[Dictionary] = []

var _built: bool = false
var _source_textures: Dictionary = {}
var _slice_cache: Dictionary = {}
var _slices_by_type: Dictionary = {}

var _slice_overlay_root: Node2D
var _slice_sprites: Array[Polygon2D] = []
var _seam_overlay: SeamOverlayNode
var _cliff_sprite: Sprite2D
var _cliff_wipe_material: ShaderMaterial
var _repair_sprite: Sprite2D
var _turn_indicator_layer: TurnIndicatorLayer

var _active_segment_type: String = SEGMENT_STRAIGHT
var _active_transitions: Array[Dictionary] = []
var _seam_highlights: Array[Dictionary] = []
var _song_time_sec: float = 0.0
var _scroll_phase: float = 0.0
var _bridge_wipe_active: bool = false
var _bridge_wipe_elapsed: float = 0.0
var _last_cliff_z: float = 0.72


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
		t_sec: float,
		anchor: Vector2
	) -> void:
		active = is_active
		direction = "left" if turn_dir == "left" else "right"
		target_slot = slot_num
		approach_progress = clampf(progress, 0.0, 1.15)
		time_to_node = dt_to_node
		has_target_node = from_node
		song_time = t_sec
		contact_anchor = anchor
		visible = active
		queue_redraw()

	func is_in_judge_zone() -> bool:
		return active and has_target_node and absf(time_to_node) <= 0.28

	func _draw() -> void:
		if not active:
			return

		var is_left: bool = direction == "left"
		var accent: Color = LEFT_ACCENT if is_left else RIGHT_ACCENT
		var intensity: float = lerpf(0.45, 1.0, clampf(approach_progress, 0.0, 1.0)) if has_target_node else 0.72
		var in_judge_zone: bool = has_target_node and is_in_judge_zone()
		var pulse: float = 0.78 + 0.22 * sin(song_time * (18.0 if in_judge_zone else 9.0))

		_draw_floating_sign(is_left, accent, intensity, pulse, in_judge_zone)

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
		var sp := Polygon2D.new()
		sp.name = "TrackSlice_%02d" % i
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
	var wipe_shader := Shader.new()
	wipe_shader.code = """shader_type canvas_item;
uniform float wipe_progress = 0.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float reveal = smoothstep(-0.04, 0.0, wipe_progress * 1.15 - (1.0 - UV.y)) * step(0.001, wipe_progress);
	COLOR = vec4(c.rgb, c.a * (1.0 - reveal));
}
"""
	_cliff_wipe_material = ShaderMaterial.new()
	_cliff_wipe_material.shader = wipe_shader
	_cliff_wipe_material.set_shader_parameter("wipe_progress", 0.0)
	_cliff_sprite.material = _cliff_wipe_material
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
	_brush_spans.clear()
	queue_redraw()
	_seam_highlights.clear()
	_song_time_sec = 0.0
	_scroll_phase = 0.0
	_bridge_wipe_active = false
	_bridge_wipe_elapsed = 0.0
	_last_cliff_z = 0.72
	_hide_all_slice_sprites()
	if _cliff_sprite != null:
		_cliff_sprite.visible = false
	if _cliff_wipe_material != null:
		_cliff_wipe_material.set_shader_parameter("wipe_progress", 0.0)
	if _repair_sprite != null:
		_repair_sprite.visible = false
	_seam_overlay.highlights = []
	_seam_overlay.song_time = _song_time_sec
	_seam_overlay.queue_redraw()
	if _turn_indicator_layer != null:
		_turn_indicator_layer.configure_state(false, "left", 0, 0.0, 0.0, false, 0.0, train_nose_contact_anchor)


func trigger_bridge_wipe() -> void:
	_ensure_built()
	_bridge_wipe_active = true
	_bridge_wipe_elapsed = 0.0
	if _cliff_wipe_material != null:
		_cliff_wipe_material.set_shader_parameter("wipe_progress", 0.01)


func advance_bridge_wipe(delta: float) -> void:
	if not _bridge_wipe_active:
		return
	_bridge_wipe_elapsed += maxf(delta, 0.0)
	if _bridge_wipe_elapsed >= BRIDGE_WIPE_DURATION_SEC:
		_bridge_wipe_active = false
		_bridge_wipe_elapsed = 0.0
		if _cliff_wipe_material != null:
			_cliff_wipe_material.set_shader_parameter("wipe_progress", 0.0)


func get_bridge_wipe_progress() -> float:
	if not _bridge_wipe_active:
		return 0.0
	return clampf(_bridge_wipe_elapsed / BRIDGE_WIPE_DURATION_SEC, 0.0, 1.0)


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
	_sync_visual_brush(chart)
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
	var wipe_progress: float = get_bridge_wipe_progress()
	if _active_segment_type == SEGMENT_CLIFF or (seg_is_approaching and seg_type == SEGMENT_CLIFF):
		var cliff_z: float = 0.92 if hazard_state == "cliff_fall" else clampf(seg_z, 0.08, 0.96)
		_last_cliff_z = cliff_z
		_render_cliff_overlay(cliff_z, normalized_lever, hazard_state == "cliff_fall", wipe_progress)
	elif _bridge_wipe_active:
		_render_cliff_overlay(_last_cliff_z, normalized_lever, false, wipe_progress)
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
			var pt: Vector2 = _project_rail(tz, dir_hint)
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

	# Keep the sign aligned with the current perspective projection.
	_turn_indicator_layer.configure_state(
		has_turn or normalized_lever != "center",
		turn_direction if has_turn else normalized_lever,
		upcoming_slot,
		turn_z if has_turn else 0.65,
		upcoming_dt if has_upcoming_node else 0.0,
		has_upcoming_node,
		_song_time_sec,
		perspective_config.project_art_point(train_nose_contact_anchor, train_nose_contact_anchor)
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
		var sp := _slice_sprites[i]
		sp.texture = slice_list[i] as Texture2D
		var pos := Vector2(0.0, SLICE_Y_BOUNDS[i])
		update_art_mesh(sp, Rect2(pos, Vector2(sp.texture.get_width(), SLICE_Y_BOUNDS[i + 1] - pos.y)))
		sp.modulate = Color(tint.r, tint.g, tint.b, alpha)
		sp.visible = alpha > 0.03

	var seam_pt: Vector2 = _project_rail(clampf(approach_z, 0.05, 0.96), direction)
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
	var seam_pt: Vector2 = _project_rail(clampf(approach_z, 0.05, 0.96), direction)
	_seam_highlights.append({
		"x": seam_pt.x,
		"y": seam_pt.y,
		"half_width": lerpf(104.0, 34.0, clampf(approach_z, 0.0, 1.0)),
		"color": accent,
		"fx_mode": "seam_smooth",
		"alpha": 0.55,
	})


func _render_cliff_overlay(cliff_z: float, lever_state: String, is_falling: bool, wipe_progress: float = 0.0) -> void:
	var dir_hint: String = "left" if lever_state == "left" else "right"
	var proj_pt: Vector2 = _project_rail(cliff_z, dir_hint)
	var depth_scale: float = lerpf(1.25, 0.48, cliff_z)
	if _cliff_sprite.texture != null:
		_cliff_sprite.position = proj_pt
		_cliff_sprite.scale = Vector2.ONE * (depth_scale * 0.85)
		_cliff_sprite.modulate = Color(1.0, 0.88, 0.85, 0.95 if is_falling else 0.82)
		if _cliff_wipe_material != null:
			_cliff_wipe_material.set_shader_parameter("wipe_progress", wipe_progress)
		_cliff_sprite.visible = true

	if wipe_progress > 0.0:
		# Sweep a bright repair seam from near (bottom) to far (top) as the crack wipes away.
		var sweep_z: float = clampf(lerpf(maxf(0.08, cliff_z - 0.30), minf(0.98, cliff_z + 0.24), wipe_progress), 0.05, 0.98)
		var sweep_pt: Vector2 = _project_rail(sweep_z, dir_hint)
		_seam_highlights.append({
			"x": sweep_pt.x,
			"y": sweep_pt.y,
			"half_width": lerpf(140.0, 48.0, sweep_z),
			"color": REPAIR_ACCENT,
			"fx_mode": "repair_bridge_glow",
			"alpha": clampf(1.0 - wipe_progress * 0.45, 0.35, 1.0),
		})
	else:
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
	var proj_pt: Vector2 = _project_rail(repair_z, dir_hint)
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
	for sp: Polygon2D in _slice_sprites:
		sp.visible = false


func _find_upcoming_turn_node(song_time_sec: float, chart: _CHART_DATA, resolved_ids: Dictionary) -> Dictionary:
	if chart == null:
		return {"found": false}
	var best_node: _CHART_DATA.ChartNodeData = null
	var best_dt: float = INF
	var best_lead: float = 2.0

	for node: _CHART_DATA.ChartNodeData in chart.nodes:
		if node == null or node.direction not in ["left", "right"] or _CHART_DATA.is_startup_gate_part(node.part_id):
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


func _project_rail(z: float, direction: String) -> Vector2:
	return perspective_config.project_art_point(
		sample_rail_center(z, direction, train_nose_contact_anchor), train_nose_contact_anchor
	)


func project_lane(z: float, lane: int) -> Vector2:
	var base := _project_rail(z, "center")
	var left := _project_rail(z, "left")
	var far_width := perspective_config.width_multiplier(0.0)
	var spacing := clampf(base.x - left.x, 54.0 * far_width, 198.0 * perspective_config.width_multiplier(1.0))
	if lane < 0:
		base.x = minf(left.x, base.x - 54.0 * far_width)
	else:
		base.x += lane * spacing
	return base


func update_art_mesh(mesh: Polygon2D, art_rect: Rect2) -> void:
	# Keep UVs in painted coordinates and deform the rows in screen space.
	var rows: Array[float] = [art_rect.position.y, art_rect.end.y]
	for row: Vector3 in TRACK_CENTER_ROWS:
		if row.x > art_rect.position.y and row.x < art_rect.end.y:
			rows.append(row.x)
	var anchor_y := train_nose_contact_anchor.y
	if anchor_y > art_rect.position.y and anchor_y < art_rect.end.y and not rows.has(anchor_y):
		rows.append(anchor_y)
	rows.sort()
	var vertices := PackedVector2Array()
	var uv := PackedVector2Array()
	var bands: Array[PackedInt32Array] = []
	for y: float in rows:
		for x: float in [art_rect.position.x, art_rect.end.x]:
			var point := Vector2(x, y)
			vertices.append(perspective_config.project_art_point(point, train_nose_contact_anchor))
			uv.append((point - art_rect.position) / art_rect.size * mesh.texture.get_size())
	for i: int in range(0, vertices.size() - 2, 2):
		bands.append(PackedInt32Array([i, i + 1, i + 3, i + 2]))
	mesh.polygon = vertices
	mesh.uv = uv
	mesh.polygons = bands


func get_brush_spans() -> Array[Dictionary]:
	return _brush_spans.duplicate(true)


func _sync_visual_brush(chart: _CHART_DATA) -> void:
	_brush_spans.clear()
	queue_redraw()
	if chart == null:
		return
	for segment: _CHART_DATA.VisualTrackSegmentData in chart.visual_tracks:
		if segment == null:
			continue
		var near_z := perspective_config.event_depth(segment.end_sec, _scroll_phase, BRUSH_LEAD_SEC)
		var far_z := perspective_config.event_depth(segment.start_sec, _scroll_phase, BRUSH_LEAD_SEC)
		var clipped := Vector2(maxf(0.0, near_z), minf(BRUSH_FAR_Z, far_z))
		if clipped.x >= clipped.y:
			continue
		_brush_spans.append({
			"lane": segment.lane, "style": segment.style, "depths": clipped, "segment_near": near_z,
		})
	_brush_spans.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["depths"].y > b["depths"].y
	)


func _draw() -> void:
	for span: Dictionary in _brush_spans:
		var lane: int = span["lane"]
		var depths: Vector2 = span["depths"]
		var style: String = span["style"]
		var bed := Color(0.24, 0.22, 0.20, 0.56)
		var bed_width := 1.0
		if style == "cliff_gap":
			bed = Color("#231a20")
			bed_width = 1.85
		elif style == "repair_bridge":
			bed = Color("#635143")
		var rail_color := Color("#d1a98a") if style == "repair_bridge" else Color("#9a9281")
		var steps := maxi(1, ceili((depths.y - depths.x) * 28.0))
		# Back-to-front strips track the curved painted rail and its changing width.
		for i: int in range(steps, 0, -1):
			var far_z := lerpf(depths.x, depths.y, float(i) / steps)
			var near_z := lerpf(depths.x, depths.y, float(i - 1) / steps)
			_draw_brush_strip(lane, near_z, far_z, -bed_width, bed_width, bed)
			if style != "cliff_gap":
				for rail: float in [-0.63, 0.63]:
					_draw_brush_strip(lane, near_z, far_z, rail - 0.10, rail + 0.10, rail_color)
		if style == "cliff_gap":
			var segment_near: float = span["segment_near"]
			if is_equal_approx(depths.x, segment_near):
				var edge_end := minf(depths.x + 0.035, depths.y)
				_draw_brush_strip(lane, depths.x, edge_end, -bed_width, bed_width, Color("#bc7162"))
		else:
			_draw_brush_sleepers(lane, depths, span["segment_near"], style == "repair_bridge")


func _draw_brush_sleepers(lane: int, depths: Vector2, segment_near: float, bridge: bool) -> void:
	var step := (0.11 if bridge else 0.19) * perspective_config.scroll_multiplier()
	var far_z := depths.x + fposmod(segment_near - depths.x, step)
	while far_z < depths.y:
		var point := project_lane(far_z, lane)
		var width := _brush_half_width(far_z) * (0.98 if bridge else 0.86)
		var color := Color("#d2a36a") if bridge else Color("#8a7661")
		draw_line(point - Vector2(width, 0.0), point + Vector2(width, 0.0), color, maxf(1.0, width * 0.11), true)
		far_z += step


func _draw_brush_strip(lane: int, near_z: float, far_z: float, left: float, right: float, color: Color) -> void:
	var near := project_lane(near_z, lane)
	var far := project_lane(far_z, lane)
	if absf(near.y - far.y) < 0.02:
		return
	var near_width := _brush_half_width(near_z)
	var far_width := _brush_half_width(far_z)
	draw_colored_polygon(PackedVector2Array([
		near + Vector2(left * near_width, 0.0), near + Vector2(right * near_width, 0.0),
		far + Vector2(right * far_width, 0.0), far + Vector2(left * far_width, 0.0),
	]), color)


func _brush_half_width(z: float) -> float:
	var scale_factor := float(_PERSPECTIVE_MATH.project_track_point(z, train_nose_contact_anchor)["scale"])
	var foreground := clampf(inverse_lerp(0.36, 1.35, scale_factor), 0.0, 1.0)
	return scale_factor * perspective_config.width_multiplier(foreground) * 36.0


static func sample_rail_center(z: float, direction: String, contact_anchor: Vector2) -> Vector2:
	var proj: Dictionary = _PERSPECTIVE_MATH.project_track_point(z, contact_anchor)
	var scale_factor: float = float(proj["scale"])
	var progress: float = inverse_lerp(1.35, 0.36, scale_factor)
	var first: Vector3 = TRACK_CENTER_ROWS[0]
	var last: Vector3 = TRACK_CENTER_ROWS[TRACK_CENTER_ROWS.size() - 1]
	var y: float = lerpf(last.x, first.x, progress)
	var x: float = first.y if direction == "left" else first.z
	if z >= 1.0:
		return Vector2(contact_anchor.x, y + contact_anchor.y - first.x)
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

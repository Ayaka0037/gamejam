class_name RhythmChartControl
extends Control

const Chart = preload("res://scripts/data/chart_data.gd")
const Rules = preload("res://scripts/core/judgment_rules.gd")
const AssetProviderLib = preload("res://scripts/core/asset_provider.gd")

const CHART_SIZE: Vector2 = Vector2(220.0, 560.0)
const ASSET_DIR: String = "res://assets/sprites/ui/chart/"
const LEFT_COLOR: Color = Color("#75e5ff")
const RIGHT_COLOR: Color = Color("#ffd078")
const SPAWN_Y_RATIO: float = 0.08
const JUDGE_Y_RATIO: float = 0.835
# 底图四个手绘格子的边界与图标条的切分位置。
const KEY_WELL_EDGES: PackedFloat32Array = [19.0 / 163.0, 48.0 / 163.0, 86.0 / 163.0, 119.0 / 163.0, 145.0 / 163.0]
const KEY_ICON_EDGES: PackedFloat32Array = [0.0, 30.0 / 124.0, 65.0 / 124.0, 100.0 / 124.0, 1.0]
const KEY_TOP_RATIO: float = 375.0 / 442.0
const KEY_BOTTOM_RATIO: float = 420.0 / 442.0


class VisibleNote:
	var direction: String
	var target_slot: int
	var progress: float

	func _init(note_direction: String, note_slot: int, note_progress: float) -> void:
		direction = note_direction
		target_slot = note_slot
		progress = note_progress


var _visible_notes: Array[VisibleNote] = []
var _frame_tex: Texture2D
var _left_tex: Texture2D
var _right_tex: Texture2D
var _bottom_tex: Texture2D


func _init() -> void:
	custom_minimum_size = CHART_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	clip_contents = true
	_frame_tex = _load_tex(ASSET_DIR + "ui_chart_frame.png", true)
	_left_tex = _load_tex(ASSET_DIR + "ui_chart_arrow_left.png")
	_right_tex = _load_tex(ASSET_DIR + "ui_chart_arrow_right.png")
	# T7: 始终加载并渲染右侧谱面底部 4 格键位素材（归还给右侧谱面键位区）
	_bottom_tex = _load_tex(ASSET_DIR + "ui_chart_bottom_icons.png", true)
	queue_redraw()


func has_bottom_key_icons_texture() -> bool:
	return _bottom_tex != null


func sync_notes(song_time_sec: float, chart: Chart, resolved_ids: Dictionary) -> void:
	_visible_notes.clear()
	if chart != null:
		for index in range(chart.nodes.size()):
			var node := chart.nodes[index]
			if resolved_ids.has(node.id) and not is_same(resolved_ids[node.id], false):
				continue
			var lead_time: float = chart.get_node_lead_time(node)
			if lead_time <= 0.001:
				lead_time = 2.0
			var bounds := Rules.get_window_bounds(chart.nodes, index, chart.timing.judge_window_sec)
			if song_time_sec < node.time_sec - lead_time or song_time_sec > bounds[1]:
				continue
			var progress: float = clampf(1.0 - (node.time_sec - song_time_sec) / lead_time, 0.0, 1.0)
			_visible_notes.append(VisibleNote.new(node.direction, node.target_slot, progress))
	queue_redraw()


func get_visible_note_count() -> int:
	return _visible_notes.size()


func reset_state() -> void:
	_visible_notes.clear()
	queue_redraw()


func _draw() -> void:
	var bounds: Rect2 = Rect2(Vector2.ZERO, size)
	if _frame_tex != null:
		draw_texture_rect(_frame_tex, bounds, false)
	else:
		draw_rect(bounds.grow(-3.0), Color("#101f31"))
		draw_rect(bounds.grow(-3.0), Color("#486b89"), false, 2.0, true)

	var spawn_y: float = size.y * SPAWN_Y_RATIO
	var judge_line_y: float = size.y * JUDGE_Y_RATIO
	var lane_left_x: float = size.x * 0.13
	var lane_right_x: float = size.x * 0.87
	var divider_x: float = size.x * 0.5
	var lane_height: float = judge_line_y - spawn_y
	draw_rect(Rect2(lane_left_x, spawn_y, divider_x - lane_left_x, lane_height), Color(LEFT_COLOR, 0.08))
	draw_rect(Rect2(divider_x, spawn_y, lane_right_x - divider_x, lane_height), Color(RIGHT_COLOR, 0.08))
	if _frame_tex == null:
		draw_dashed_line(Vector2(divider_x, spawn_y), Vector2(divider_x, judge_line_y), Color("#8da7ba"), 1.0, 6.0)

	var left_x: float = (lane_left_x + divider_x) * 0.5
	var right_x: float = (lane_right_x + divider_x) * 0.5

	var line_start := Vector2(size.x * 0.12, judge_line_y)
	var line_end := Vector2(size.x * 0.90, judge_line_y)
	draw_line(line_start, line_end, Color(LEFT_COLOR, 0.30), 8.0, true)
	draw_line(line_start, line_end, Color("#f4ffff"), 3.0, true)

	var font: Font = get_theme_default_font()
	if font != null:
		var marker := Vector2(size.x * 0.065, judge_line_y)
		draw_circle(marker, 10.0, Color("#213b52"), true, -1.0, true)
		_draw_label(font, "抵", marker, 15, Color.WHITE)

	_draw_bottom_keys(font)

	for note: VisibleNote in _visible_notes:
		var points_left: bool = note.direction == "left"
		var note_y: float = lerpf(spawn_y, judge_line_y, note.progress)
		var center: Vector2 = Vector2(left_x if points_left else right_x, note_y)
		_draw_arrow(center, points_left, 42.0)
		var badge: Vector2 = center + Vector2(19.0, -13.0)
		draw_circle(badge, 12.0, Color("#091620"), true, -1.0, true)
		draw_circle(badge, 10.5, LEFT_COLOR if points_left else RIGHT_COLOR, true, -1.0, true)
		if font != null:
			_draw_label(font, str(note.target_slot), badge, 16, Color("#091620"))


func _draw_bottom_keys(font: Font) -> void:
	for index: int in range(4):
		var left: float = KEY_WELL_EDGES[index] * size.x
		var width: float = KEY_WELL_EDGES[index + 1] * size.x - left
		var well := Rect2(left, size.y * KEY_TOP_RATIO, width, size.y * (KEY_BOTTOM_RATIO - KEY_TOP_RATIO))
		if _frame_tex == null:
			draw_rect(well.grow(-2.0), Color("#213b52"))
		if _bottom_tex != null:
			var sheet: Vector2 = _bottom_tex.get_size()
			var source_x: float = roundf(KEY_ICON_EDGES[index] * sheet.x)
			var source_width: float = roundf(KEY_ICON_EDGES[index + 1] * sheet.x) - source_x
			var source := Rect2(source_x, 0.0, source_width, sheet.y)
			var available: Vector2 = well.size * 0.86
			var fitted: Vector2 = source.size * minf(available.x / source_width, available.y / sheet.y)
			draw_texture_rect_region(_bottom_tex, Rect2(well.get_center() - fitted * 0.5, fitted), source)
		elif _frame_tex == null and font != null:
			_draw_label(font, str(index + 1), well.get_center(), 18, Color.WHITE)


func _draw_arrow(center: Vector2, points_left: bool, side: float) -> void:
	var texture: Texture2D = _left_tex if points_left else _right_tex
	if texture != null:
		var arrow_size: Vector2 = Vector2.ONE * side
		draw_texture_rect(texture, Rect2(center - arrow_size * 0.5, arrow_size), false)
		return
	var facing: float = -1.0 if points_left else 1.0
	var tip: Vector2 = center + Vector2(facing * side * 0.44, 0.0)
	var tail: Vector2 = center - Vector2(facing * side * 0.38, 0.0)
	var shoulder: Vector2 = center + Vector2(facing * side * 0.04, 0.0)
	var tint: Color = LEFT_COLOR if points_left else RIGHT_COLOR
	draw_line(tail, tip, tint, 3.5, true)
	draw_polyline(PackedVector2Array([
		shoulder - Vector2(0.0, side * 0.29),
		tip,
		shoulder + Vector2(0.0, side * 0.29),
	]), tint, 3.5, true)


func _draw_label(font: Font, label: String, center: Vector2, font_size: int, tint: Color) -> void:
	var width: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	var baseline: float = (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	draw_string(font, center + Vector2(-width * 0.5, baseline), label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, tint)


static func _load_tex(res_path: String, prefer_source: bool = false) -> Texture2D:
	var global_path := ProjectSettings.globalize_path(res_path)
	if prefer_source and FileAccess.file_exists(global_path):
		var img := Image.load_from_file(global_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return AssetProviderLib.load_texture(res_path)

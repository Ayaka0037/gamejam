class_name TrackSlotsControl
extends Control

const Rules = preload("res://scripts/core/judgment_rules.gd")

const SLOTS_SIZE: Vector2 = Vector2(460.0, 140.0)
const SLOT_COUNT: int = 4
const ASSET_DIR: String = "res://assets/sprites/ui/slots/"
const ACCENT: Color = Color("#6ce8ff")

var _active_slot: int = 1
var _teleported_on_last_update: bool = false
var _cycle_running: bool = false
var _pointer_slot: float = 1.0
var _float_phase: float = 0.0

var _box_tex: Texture2D
var _icon_textures: Array[Texture2D] = []
var _pointer_tex: Texture2D


func _init() -> void:
	custom_minimum_size = SLOTS_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_box_tex = _load_tex(ASSET_DIR + "ui_slot_box_bg.png")
	for slot: int in range(1, SLOT_COUNT + 1):
		_icon_textures.append(_load_tex(ASSET_DIR + "ui_slot_icon_%d.png" % slot))
	_pointer_tex = _load_tex(ASSET_DIR + "ui_slot_pointer_triangle.png")
	queue_redraw()


func update_cycle(song_time_sec: float, slot_step_sec: float, active: bool) -> void:
	_teleported_on_last_update = false
	_cycle_running = active
	if not active:
		return
	var prev_slot: int = _active_slot
	var next_slot: int = Rules.compute_active_slot(song_time_sec, slot_step_sec)
	_active_slot = next_slot
	if next_slot < prev_slot:
		_pointer_slot = float(next_slot)
		_teleported_on_last_update = true
	queue_redraw()


func get_active_slot() -> int:
	return _active_slot


func did_last_update_teleport() -> bool:
	return _teleported_on_last_update


func reset_state() -> void:
	_active_slot = 1
	_teleported_on_last_update = false
	_cycle_running = false
	_pointer_slot = 1.0
	_float_phase = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if not _cycle_running:
		return
	_pointer_slot = lerpf(_pointer_slot, float(_active_slot), 1.0 - exp(-18.0 * delta))
	_float_phase = fposmod(_float_phase + 6.0 * delta, TAU)
	queue_redraw()


func _draw() -> void:
	var column_width: float = size.x / float(SLOT_COUNT)
	var font: Font = get_theme_default_font()
	for index: int in range(SLOT_COUNT):
		var box: Rect2 = Rect2(
			Vector2(column_width * float(index) + 6.0, size.y * 0.30),
			Vector2(column_width - 12.0, size.y * 0.65)
		)
		var is_active: bool = index + 1 == _active_slot
		if _box_tex != null:
			draw_texture_rect(_box_tex, box, false)
		else:
			draw_rect(box, Color("#152d40"))
			draw_rect(box, Color("#365770"), false, 1.0, true)
		if is_active:
			draw_rect(box, Color(ACCENT, 0.20))
			draw_rect(box.grow(-1.5), ACCENT, false, 3.0, true)

		var icon_center: Vector2 = box.position + box.size * Vector2(0.5, 0.39)
		var icon_side: float = minf(box.size.x, box.size.y) * 0.55
		if index < _icon_textures.size() and _icon_textures[index] != null:
			var icon_size: Vector2 = Vector2.ONE * icon_side
			draw_texture_rect(_icon_textures[index], Rect2(icon_center - icon_size * 0.5, icon_size), false)
		else:
			draw_circle(icon_center, icon_side * 0.25, ACCENT if is_active else Color("#7795ac"), false, 2.0, true)
		if font != null:
			var label: String = str(index + 1)
			var label_width: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20).x
			var baseline: Vector2 = Vector2(icon_center.x - label_width * 0.5, box.end.y - 10.0)
			draw_string(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, ACCENT if is_active else Color.WHITE)

	var pointer_center: Vector2 = Vector2(
		column_width * (_pointer_slot - 0.5), size.y * 0.15 + sin(_float_phase) * 3.0
	)
	if _pointer_tex != null:
		var pointer_size: Vector2 = Vector2(34.0, 25.0)
		draw_texture_rect(_pointer_tex, Rect2(pointer_center - pointer_size * 0.5, pointer_size), false)
	else:
		draw_colored_polygon(PackedVector2Array([
			pointer_center + Vector2(-15.0, -7.0),
			pointer_center + Vector2(15.0, -7.0),
			pointer_center + Vector2(0.0, 11.0),
		]), ACCENT)


static func _load_tex(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var r: Resource = load(res_path)
		if r is Texture2D:
			return r
	var global_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(global_path):
		var img: Image = Image.load_from_file(global_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null

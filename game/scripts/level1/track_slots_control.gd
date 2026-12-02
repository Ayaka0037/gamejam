class_name TrackSlotsControl
extends Control

signal slot_config_changed()

const Rules = preload("res://scripts/core/judgment_rules.gd")

const SLOTS_SIZE: Vector2 = Vector2(460.0, 140.0)
const SLOT_COUNT: int = 4
const ASSET_DIR: String = "res://assets/sprites/ui/slots/"
const DEFAULT_CONFIG_PATH: String = "user://track_slots_config.json"
const CUSTOM_ICON_DIR: String = "user://track_slot_icons"
const ACCENT: Color = Color("#6ce8ff")
const POINTER_COLOR: Color = Color("#ffe066")

const DEFAULT_ICON_PATHS: PackedStringArray = [
	ASSET_DIR + "ui_slot_icon_1.png",
	ASSET_DIR + "ui_slot_icon_2.png",
	ASSET_DIR + "ui_slot_icon_3.png",
	ASSET_DIR + "ui_slot_icon_4.png",
]

var _active_slot: int = 1
var _target_hint_slot: int = 0
var _teleported_on_last_update: bool = false
var _pointer_slot: float = 1.0

# T6: 底部 4 槽位支持自主更换贴图与自由调换顺序并持久化
var _slot_order: Array[int] = [1, 2, 3, 4]
var _slot_texture_paths: Array[String] = [
	DEFAULT_ICON_PATHS[0],
	DEFAULT_ICON_PATHS[1],
	DEFAULT_ICON_PATHS[2],
	DEFAULT_ICON_PATHS[3],
]
var _box_tex: Texture2D
var _icon_textures: Array[Texture2D] = []
var _pointer_tex: Texture2D


func _init() -> void:
	custom_minimum_size = SLOTS_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_box_tex = _load_tex(ASSET_DIR + "ui_slot_box_bg.png")
	_pointer_tex = _load_tex(ASSET_DIR + "ui_slot_pointer_triangle.png")
	if _pointer_tex != null:
		var pointer_image: Image = _pointer_tex.get_image()
		if pointer_image != null and not pointer_image.is_empty():
			pointer_image = pointer_image.duplicate() as Image
			if pointer_image.is_compressed():
				pointer_image.decompress()
			pointer_image.convert(Image.FORMAT_RGBA8)
			for y: int in range(pointer_image.get_height()):
				for x: int in range(pointer_image.get_width()):
					pointer_image.set_pixel(x, y, Color(POINTER_COLOR, pointer_image.get_pixel(x, y).a))
			_pointer_tex = ImageTexture.create_from_image(pointer_image)
	load_slot_config(DEFAULT_CONFIG_PATH)
	_reload_icon_textures()
	queue_redraw()


func update_cycle(song_time_sec: float, slot_step_sec: float, active: bool) -> void:
	_teleported_on_last_update = false
	if not active:
		return
	var prev_slot: int = _active_slot
	var next_slot: int = get_slot_at_time(song_time_sec, slot_step_sec)
	_active_slot = next_slot
	_pointer_slot = float(next_slot)
	_teleported_on_last_update = next_slot < prev_slot
	queue_redraw()


const SLOT_PIECE_LABELS: PackedStringArray = ["直线", "全Y", "Y左半", "Y右半"]


func get_slot_global_center(slot: int) -> Vector2:
	var idx: int = clampi(slot, 1, SLOT_COUNT) - 1
	var column_width: float = size.x / float(SLOT_COUNT)
	var local_center := Vector2(column_width * (float(idx) + 0.5), size.y * 0.62)
	return global_position + local_center


func get_active_slot() -> int:
	return _active_slot


func get_slot_at_time(song_time_sec: float, slot_step_sec: float) -> int:
	# 槽号是屏幕从左到右的键位，调序只移动图标，不重编号。
	return Rules.compute_active_slot(song_time_sec, slot_step_sec)


func did_last_update_teleport() -> bool:
	return _teleported_on_last_update


func reset_state() -> void:
	_active_slot = 1
	_target_hint_slot = 0
	_teleported_on_last_update = false
	_pointer_slot = 1.0
	queue_redraw()


func set_target_hint_slot(slot: int) -> void:
	var clamped: int = slot if slot >= 1 and slot <= SLOT_COUNT else 0
	if clamped == _target_hint_slot:
		return
	_target_hint_slot = clamped
	queue_redraw()


func get_target_hint_slot() -> int:
	return _target_hint_slot


func get_slot_order() -> Array[int]:
	return _slot_order.duplicate()


func set_slot_order(order: Array[int]) -> bool:
	if order.size() != SLOT_COUNT:
		return false
	var seen: Dictionary[int, bool] = {}
	for v: int in order:
		if v < 1 or v > SLOT_COUNT or seen.has(v):
			return false
		seen[v] = true
	var prev_paths: Array[String] = _slot_texture_paths.duplicate()
	var prev_order: Array[int] = _slot_order.duplicate()
	var path_by_id: Dictionary = {}
	for i: int in range(SLOT_COUNT):
		path_by_id[prev_order[i]] = prev_paths[i]
	_slot_order = order.duplicate()
	for i: int in range(SLOT_COUNT):
		var slot_id: int = _slot_order[i]
		_slot_texture_paths[i] = str(path_by_id.get(slot_id, DEFAULT_ICON_PATHS[slot_id - 1]))
	_reload_icon_textures()
	queue_redraw()
	slot_config_changed.emit()
	return true


func swap_slots(idx_a: int, idx_b: int) -> bool:
	if idx_a < 0 or idx_a >= SLOT_COUNT or idx_b < 0 or idx_b >= SLOT_COUNT or idx_a == idx_b:
		return false
	var tmp_id: int = _slot_order[idx_a]
	_slot_order[idx_a] = _slot_order[idx_b]
	_slot_order[idx_b] = tmp_id

	var tmp_path: String = _slot_texture_paths[idx_a]
	_slot_texture_paths[idx_a] = _slot_texture_paths[idx_b]
	_slot_texture_paths[idx_b] = tmp_path

	_reload_icon_textures()
	queue_redraw()
	slot_config_changed.emit()
	return true


func set_slot_texture_path(slot_index: int, texture_path: String) -> bool:
	if slot_index < 0 or slot_index >= SLOT_COUNT or texture_path.strip_edges().is_empty():
		return false
	var tex: Texture2D = _load_tex(texture_path)
	if tex == null:
		return false
	_slot_texture_paths[slot_index] = texture_path
	_reload_icon_textures()
	queue_redraw()
	slot_config_changed.emit()
	return true


func cycle_slot_builtin_texture(slot_index: int) -> String:
	if slot_index < 0 or slot_index >= SLOT_COUNT:
		return ""
	var cur: String = _slot_texture_paths[slot_index]
	var cur_idx: int = DEFAULT_ICON_PATHS.find(cur)
	var next_idx: int = (cur_idx + 1) % DEFAULT_ICON_PATHS.size()
	set_slot_texture_path(slot_index, DEFAULT_ICON_PATHS[next_idx])
	return _slot_texture_paths[slot_index]


func import_slot_texture(slot_index: int, source_path: String) -> Error:
	if slot_index < 0 or slot_index >= SLOT_COUNT or not FileAccess.file_exists(source_path):
		return ERR_INVALID_PARAMETER
	var icon: Image = Image.load_from_file(source_path)
	if icon == null or icon.is_empty():
		return ERR_FILE_UNRECOGNIZED
	var icon_scale: float = minf(1.0, 256.0 / maxi(icon.get_width(), icon.get_height()))
	if icon_scale < 1.0:
		icon.resize(maxi(1, roundi(icon.get_width() * icon_scale)), maxi(1, roundi(icon.get_height() * icon_scale)), Image.INTERPOLATE_LANCZOS)
	var png: PackedByteArray = icon.save_png_to_buffer()
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(png)
	var path: String = "%s/%s.png" % [CUSTOM_ICON_DIR, hash.finish().hex_encode()]
	var err: Error = DirAccess.make_dir_recursive_absolute(CUSTOM_ICON_DIR)
	if err != OK:
		return err
	if not FileAccess.file_exists(path):
		err = icon.save_png(path)
		if err != OK:
			return err
	return OK if set_slot_texture_path(slot_index, path) else ERR_FILE_CORRUPT


func get_slot_texture_path(slot_index: int) -> String:
	if slot_index < 0 or slot_index >= SLOT_COUNT:
		return ""
	return _slot_texture_paths[slot_index]


func get_slot_texture(slot_index: int) -> Texture2D:
	if slot_index < 0 or slot_index >= _icon_textures.size():
		return null
	return _icon_textures[slot_index]


func get_slot_config_dict() -> Dictionary:
	return {
		"slot_order": _slot_order.duplicate(),
		"slot_texture_paths": _slot_texture_paths.duplicate(),
	}


func reset_slot_config() -> void:
	_slot_order = [1, 2, 3, 4]
	_slot_texture_paths = [
		DEFAULT_ICON_PATHS[0],
		DEFAULT_ICON_PATHS[1],
		DEFAULT_ICON_PATHS[2],
		DEFAULT_ICON_PATHS[3],
	]
	_reload_icon_textures()
	queue_redraw()
	slot_config_changed.emit()


func save_slot_config(path: String = DEFAULT_CONFIG_PATH) -> Error:
	if path.strip_edges().is_empty():
		return ERR_INVALID_PARAMETER
	var temporary_path: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var ok: bool = file.store_string(JSON.stringify(get_slot_config_dict(), "  ", true, true) + "\n")
	file.close()
	var err: Error = DirAccess.rename_absolute(temporary_path, path) if ok else ERR_FILE_CANT_WRITE
	if err != OK:
		DirAccess.remove_absolute(temporary_path)
	return err


func load_slot_config(path: String = DEFAULT_CONFIG_PATH) -> bool:
	if path.strip_edges().is_empty() or not FileAccess.file_exists(path):
		return false
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var text: String = file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return false
	var data: Dictionary = json.data as Dictionary
	_slot_order = [1, 2, 3, 4]
	var raw_order: Variant = data.get("slot_order")
	if raw_order is Array and (raw_order as Array).size() == SLOT_COUNT:
		var parsed_order: Array[int] = []
		var valid_order: bool = true
		var seen: Dictionary[int, bool] = {}
		for item: Variant in raw_order as Array:
			if not (item is int or item is float) or not is_finite(float(item)) \
					or float(item) != floorf(float(item)):
				valid_order = false
				break
			var v: int = int(item)
			if v < 1 or v > SLOT_COUNT or seen.has(v):
				valid_order = false
				break
			seen[v] = true
			parsed_order.append(v)
		if valid_order:
			_slot_order = parsed_order
	for i: int in range(SLOT_COUNT):
		_slot_texture_paths[i] = DEFAULT_ICON_PATHS[_slot_order[i] - 1]
	var raw_paths: Variant = data.get("slot_texture_paths")
	if raw_paths is Array and (raw_paths as Array).size() == SLOT_COUNT:
		for i: int in range(SLOT_COUNT):
			var raw_path: Variant = raw_paths[i]
			if raw_path is not String:
				continue
			var p: String = raw_path.strip_edges()
			if not p.is_empty() and _load_tex(p) != null:
				_slot_texture_paths[i] = p
	_reload_icon_textures()
	queue_redraw()
	return true


func _reload_icon_textures() -> void:
	_icon_textures.clear()
	for i: int in range(SLOT_COUNT):
		var tex: Texture2D = _load_tex(_slot_texture_paths[i])
		if tex == null:
			tex = _load_tex(DEFAULT_ICON_PATHS[_slot_order[i] - 1])
		_icon_textures.append(tex)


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
		if index + 1 == _target_hint_slot:
			draw_rect(box.grow(2.0), Color(POINTER_COLOR, 0.92), false, 3.0, true)

		var icon_center: Vector2 = box.position + box.size * Vector2(0.5, 0.39)
		var icon_side: float = minf(box.size.x, box.size.y) * 0.55
		var texture: Texture2D = get_slot_texture(index)
		if texture != null:
			var icon_size: Vector2 = texture.get_size() * (icon_side / maxf(texture.get_width(), texture.get_height()))
			draw_texture_rect(texture, Rect2(icon_center - icon_size * 0.5, icon_size), false)
		else:
			draw_circle(icon_center, icon_side * 0.25, ACCENT if is_active else Color("#7795ac"), false, 2.0, true)
		if font != null:
			var label: String = "%d %s" % [index + 1, SLOT_PIECE_LABELS[index]]
			var label_width: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15).x
			var baseline: Vector2 = Vector2(icon_center.x - label_width * 0.5, box.end.y - 12.0)
			draw_string_outline(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, 3, Color("#0a1724"))
			draw_string(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, ACCENT if is_active else Color.WHITE)

	# T1: 指针垂直位置保持稳态不动（无 sin 浮晃）
	var pointer_center: Vector2 = Vector2(
		column_width * (_pointer_slot - 0.5), size.y * 0.15
	)
	if _pointer_tex != null:
		var pointer_size: Vector2 = Vector2(34.0, 25.0)
		draw_texture_rect(_pointer_tex, Rect2(pointer_center - pointer_size * 0.5, pointer_size), false)
	else:
		draw_colored_polygon(PackedVector2Array([
			pointer_center + Vector2(-15.0, -7.0),
			pointer_center + Vector2(15.0, -7.0),
			pointer_center + Vector2(0.0, 11.0),
		]), POINTER_COLOR)


static func _load_tex(res_path: String) -> Texture2D:
	if res_path.begins_with("res://") and ResourceLoader.exists(res_path):
		var r: Resource = load(res_path)
		if r is Texture2D:
			return r
	var global_path: String = ProjectSettings.globalize_path(res_path) if res_path.begins_with("res://") or res_path.begins_with("user://") else res_path
	if FileAccess.file_exists(global_path):
		var img: Image = Image.load_from_file(global_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null

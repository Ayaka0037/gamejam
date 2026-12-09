class_name TrackSlotsControl
extends Control

signal slot_config_changed()

const Rules = preload("res://scripts/core/judgment_rules.gd")
const ArtB1 = preload("res://scripts/level1/b1_art.gd")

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
var rail_candidates: Array = []


func set_rail_candidates(pieces: Array) -> void:
	if pieces != rail_candidates:
		rail_candidates = pieces
		queue_redraw()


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
	update_active_slot(get_slot_at_time(song_time_sec, slot_step_sec))


func update_active_slot(next_slot: int) -> void:
	var prev_slot: int = _active_slot
	_teleported_on_last_update = next_slot < prev_slot
	if next_slot == prev_slot:
		return
	_active_slot = next_slot
	_pointer_slot = float(next_slot)
	queue_redraw()


func get_active_slot() -> int:
	return _active_slot


func get_slot_at_time(song_time_sec: float, slot_step_sec: float) -> int:
	# 槽号是屏幕从左到右的键位，调序只移动图标，不重编号。
	return Rules.compute_active_slot(song_time_sec, slot_step_sec)


func did_last_update_teleport() -> bool:
	return _teleported_on_last_update


func reset_state() -> void:
	if movement: movement.kill()
	sinking = false
	lift = 0.0
	hide()
	_active_slot = 1
	_teleported_on_last_update = false
	_pointer_slot = 1.0
	queue_redraw()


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


var sinking := false
var lift := 0.0
var movement: Tween
var half_beat := 0.22


func present(active: bool) -> void:
	if active == (visible and not sinking):
		return
	if not active and sinking:
		return
	if movement:
		movement.kill()
	sinking = not active
	show()
	movement = create_tween()
	movement.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	movement.tween_method(_lift, lift, 1.0 if active else 0.0, half_beat)
	if sinking:
		movement.tween_callback(hide)


func _lift(value: float) -> void:
	lift = value
	modulate.a = value
	queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2(0.0, (1.0 - lift) * size.y), 0.0, size / Vector2(811.0, 177.0))
	var slots4_tex: Texture2D = ArtB1.tex("slots4")
	if slots4_tex != null:
		draw_texture(slots4_tex, Vector2(0.0, 62.0))
	var at := clampi(_active_slot - 1, 0, 3)
	var centers := [343.0, 541.0, 740.0, 938.0]
	var pointer_tex: Texture2D = ArtB1.tex("pointer")
	if pointer_tex != null:
		draw_texture(pointer_tex, Vector2(155.0 + centers[at] - 343.0, 0.0))
	for j in 4:
		var id := _slot_order[j] - 1
		var icon: Texture2D = ArtB1.tex("choice" + str(id))
		if _slot_texture_paths[j] != DEFAULT_ICON_PATHS[id]:
			var custom := get_slot_texture(j)
			if custom != null:
				icon = custom
		if icon == null:
			continue
		var src := icon.get_size()
		if src.x <= 0.0 or src.y <= 0.0:
			continue
		var dims: Vector2 = src * minf(170.0 / src.x, 56.0 / src.y)
		var shift: float = [305.0, 457.0, 650.0, 845.0][id] - centers[id]
		var center := Vector2(centers[j] - 215.0 + shift + src.x * 0.5, 111.0)
		draw_texture_rect(icon, Rect2(center - dims * 0.5, dims), false, Color.WHITE if j == at else Color(0.83, 0.83, 0.83, 0.87))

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

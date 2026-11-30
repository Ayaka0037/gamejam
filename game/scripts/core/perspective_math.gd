class_name PerspectiveMath
extends RefCounted

const VIEWPORT_SIZE: Vector2 = Vector2(1323.0, 959.0)
const TRACK_FOREGROUND_POS: Vector2 = Vector2(661.5, 885.0)
const PERSPECTIVE_CONFIG_PATH: String = "user://perspective_config.json"


static func world_z_at(event_sec: float, song_time_sec: float, speed: float) -> float:
	return (event_sec - song_time_sec) * speed


# T9: 可自主操控的透视面积与 3D 摄像机视角配置（支持实时预览与持久化）
class PerspectiveConfig extends RefCounted:
	const DEFAULT_CAMERA_FOV: float = 38.0
	const DEFAULT_CAMERA_HEIGHT: float = 5.4
	const DEFAULT_CAMERA_DISTANCE: float = 16.4
	const DEFAULT_CAMERA_PITCH_DEG: float = -14.0
	# Ground-level props clear the lower frustum roughly 1.2 seconds before contact.
	const DEFAULT_WORLD_SCROLL_SPEED: float = 6.6
	const DEFAULT_PROP_SCALE: float = 1.0
	const GUIDE_SPAN: float = 10.0
	const GUIDE_FAR_DEPTH: float = 35.0
	const GUIDE_TOP_MIN: float = 0.08
	const GUIDE_BOTTOM: float = 0.71

	var camera_fov: float = DEFAULT_CAMERA_FOV
	var camera_height: float = DEFAULT_CAMERA_HEIGHT
	var camera_distance: float = DEFAULT_CAMERA_DISTANCE
	var camera_pitch_deg: float = DEFAULT_CAMERA_PITCH_DEG
	var world_scroll_speed: float = DEFAULT_WORLD_SCROLL_SPEED
	var prop_scale: float = DEFAULT_PROP_SCALE


	func reset_defaults() -> void:
		camera_fov = DEFAULT_CAMERA_FOV
		camera_height = DEFAULT_CAMERA_HEIGHT
		camera_distance = DEFAULT_CAMERA_DISTANCE
		camera_pitch_deg = DEFAULT_CAMERA_PITCH_DEG
		world_scroll_speed = DEFAULT_WORLD_SCROLL_SPEED
		prop_scale = DEFAULT_PROP_SCALE

	func clamp_values() -> void:
		camera_fov = _clamp_finite(camera_fov, 25.0, 88.0, DEFAULT_CAMERA_FOV)
		camera_height = _clamp_finite(camera_height, 1.8, 11.0, DEFAULT_CAMERA_HEIGHT)
		camera_distance = _clamp_finite(camera_distance, 4.5, 18.0, DEFAULT_CAMERA_DISTANCE)
		camera_pitch_deg = _clamp_finite(camera_pitch_deg, -45.0, 4.0, DEFAULT_CAMERA_PITCH_DEG)
		world_scroll_speed = _clamp_finite(world_scroll_speed, 5.0, 36.0, DEFAULT_WORLD_SCROLL_SPEED)
		prop_scale = _clamp_finite(prop_scale, 0.4, 2.2, DEFAULT_PROP_SCALE)

	func to_dict() -> Dictionary:
		clamp_values()
		return {
			"camera_fov": camera_fov,
			"camera_height": camera_height,
			"camera_distance": camera_distance,
			"camera_pitch_deg": camera_pitch_deg,
			"world_scroll_speed": world_scroll_speed,
			"prop_scale": prop_scale,
		}

	func apply_dict(data: Dictionary) -> void:
		if data.is_empty():
			clamp_values()
			return
		camera_fov = _read_num(data, "camera_fov", camera_fov)
		camera_height = _read_num(data, "camera_height", camera_height)
		camera_distance = _read_num(data, "camera_distance", camera_distance)
		camera_pitch_deg = _read_num(data, "camera_pitch_deg", camera_pitch_deg)
		world_scroll_speed = _read_num(data, "world_scroll_speed", world_scroll_speed)
		prop_scale = _read_num(data, "prop_scale", prop_scale)
		clamp_values()

	# Godot's camera keeps the vertical FOV. Derive the guide from that projection
	# so camera sliders and drag handles always read the same camera settings.
	func get_horizon_ratio() -> float:
		return 0.5 + tan(deg_to_rad(camera_pitch_deg)) / (2.0 * tan(deg_to_rad(camera_fov * 0.5)))

	func set_guide_horizon(y_ratio: float) -> void:
		camera_pitch_deg = rad_to_deg(atan((y_ratio - 0.5) * 2.0 * tan(deg_to_rad(camera_fov * 0.5))))
		clamp_values()

	func get_guide_width(far: bool, vp_size: Vector2) -> float:
		var depth: float = _camera_depth(GUIDE_FAR_DEPTH if far else 0.0)
		return GUIDE_SPAN * vp_size.y / (2.0 * tan(deg_to_rad(camera_fov * 0.5)) * depth)

	func set_guide_width(width: float, far: bool, vp_size: Vector2) -> void:
		var desired_width: float = maxf(width, 1.0)
		if far:
			camera_fov = rad_to_deg(2.0 * atan(GUIDE_SPAN * vp_size.y / (2.0 * desired_width * _camera_depth(GUIDE_FAR_DEPTH))))
		else:
			var pitch: float = deg_to_rad(camera_pitch_deg)
			var depth: float = GUIDE_SPAN * vp_size.y / (2.0 * desired_width * tan(deg_to_rad(camera_fov * 0.5)))
			camera_distance = (depth + camera_height * sin(pitch)) / cos(pitch)
		clamp_values()

	func _camera_depth(further: float) -> float:
		var pitch: float = deg_to_rad(camera_pitch_deg)
		return (camera_distance + further) * cos(pitch) - camera_height * sin(pitch)

	func get_area_trapezoid(vp_size: Vector2 = VIEWPORT_SIZE) -> PackedVector2Array:
		var cx: float = vp_size.x * 0.5
		var top_y: float = vp_size.y * clampf(get_horizon_ratio(), GUIDE_TOP_MIN, GUIDE_BOTTOM - 0.08)
		var bot_y: float = vp_size.y * GUIDE_BOTTOM
		var half_top: float = clampf(get_guide_width(true, vp_size) * 0.5, 30.0, cx * 0.88)
		var half_bot: float = clampf(get_guide_width(false, vp_size) * 0.5, 30.0, cx * 0.88)
		return PackedVector2Array([
			Vector2(cx - half_top, top_y),
			Vector2(cx + half_top, top_y),
			Vector2(cx + half_bot, bot_y),
			Vector2(cx - half_bot, bot_y),
		])

	func save_to_file(path: String = PERSPECTIVE_CONFIG_PATH) -> Error:
		if path.strip_edges().is_empty():
			return ERR_INVALID_PARAMETER
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			return FileAccess.get_open_error()
		var ok: bool = file.store_string(JSON.stringify(to_dict(), "  ", true, true) + "\n")
		file.close()
		return OK if ok else ERR_FILE_CANT_WRITE

	func load_from_file(path: String = PERSPECTIVE_CONFIG_PATH) -> bool:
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
		apply_dict(json.data as Dictionary)
		return true

	static func _clamp_finite(v: float, lo: float, hi: float, fallback: float) -> float:
		return clampf(v, lo, hi) if is_finite(v) else fallback

	static func _read_num(d: Dictionary, key: String, fallback: float) -> float:
		if not d.has(key):
			return fallback
		var raw: Variant = d[key]
		if (raw is float or raw is int) and is_finite(float(raw)):
			return float(raw)
		return fallback


static func project_track_point(
	z: float, contact_anchor: Vector2, lane_offset: float = 0.0
) -> Dictionary:
	var t := clampf(z, -0.2, 1.3)
	var denom := 1.0 + 2.75 * t
	var scale_val := 1.35 / denom
	if t == 1.0:
		return {"pos": contact_anchor, "scale": scale_val}

	var depth_progress := (3.75 * t) / denom
	var base_pos := TRACK_FOREGROUND_POS.lerp(contact_anchor, depth_progress)
	var lateral_weight := maxf(0.0, 1.0 - depth_progress)
	var final_pos := base_pos + Vector2(lane_offset * 190.0 * lateral_weight, 0.0)
	return {"pos": final_pos, "scale": scale_val}


static func project_left_slope(z: float) -> Dictionary:
	var t := clampf(z, -0.2, 1.3)
	var denom := 1.0 + 2.4 * t
	var scale_val := 1.25 / denom
	var progress := (3.4 * t) / denom
	var pos := Vector2(220.0, 860.0).lerp(Vector2(640.0, 140.0), progress)
	return {"pos": pos, "scale": scale_val}


static func project_right_wall(z: float) -> Dictionary:
	var t := clampf(z, -0.2, 1.3)
	var denom := 1.0 + 2.4 * t
	var scale_val := 1.25 / denom
	var progress := (3.4 * t) / denom
	var pos := Vector2(930.0, 880.0).lerp(Vector2(900.0, 140.0), progress)
	return {"pos": pos, "scale": scale_val}

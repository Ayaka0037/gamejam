class_name PerspectiveMath
extends RefCounted

const VIEWPORT_SIZE: Vector2 = Vector2(1323.0, 959.0)
const TRACK_FOREGROUND_POS: Vector2 = Vector2(500.0, 885.0)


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

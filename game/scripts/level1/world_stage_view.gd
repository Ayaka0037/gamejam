class_name WorldStageView
extends Node2D

@export var train_nose_contact_anchor: Vector2 = Vector2(695.0, 405.0)

const _ASSET_PROVIDER = preload("res://scripts/core/asset_provider.gd")
const _PERSPECTIVE_MATH = preload("res://scripts/core/perspective_math.gd")
const _CHART_DATA = preload("res://scripts/data/chart_data.gd")
const _PROCEDURAL_TRACK_SCRIPT = preload("res://scripts/level1/procedural_track_layer.gd")
const _TRAIN_DYNAMICS_FX_SCRIPT = preload("res://scripts/level1/train_dynamics_fx.gd")

const BG_PATH: String = "res://assets/sprites/bg/"
const TRACK_PATH: String = "res://assets/sprites/track/"
const TRAIN_PATH: String = "res://assets/sprites/train/"
const SWITCHMAN_PATH: String = "res://assets/sprites/character/"
const PROP_PATH: String = "res://assets/sprites/props/"
const SWITCHMAN_POSITION: Vector2 = Vector2(900.0, 595.0)
const SCENERY_OPACITY: Color = Color(1.0, 1.0, 1.0, 0.35)
const SLEEPER_COUNT: int = 10
const SLEEPER_COLOR: Color = Color(0.55, 0.50, 0.44, 0.65)
# Sample rows of the painted rails, in screen y / left center x / right center x order.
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
const CONNECT_DURATION: float = 0.45

var _built: bool = false
var _loaded_tex_paths: Dictionary[String, Texture2D] = {}
var _scroll_phase: float = 0.0
var _lever_state: String = "center"
var _hazard_state: String = "normal"
var _hazard_elapsed: float = 0.0
var _connect_time_left: float = 0.0
var _recovery_offset: Vector2 = Vector2.ZERO
var _recovery_rotation: float = 0.0
var _recovery_tint: Color = Color.WHITE
var _is_moving: bool = false
var _timeline_time_sec: float = 0.0
var _speed_kmh: float = 0.0
var _fx_stage_offset: Vector2 = Vector2.ZERO
var _fx_train_tilt: float = 0.0

var _bg_layer: Node2D
var _procedural_track_layer: Node2D
var _dynamics_fx: Node2D
var _left_tiles: Array[Sprite2D] = []
var _right_tiles: Array[Sprite2D] = []
var _sleepers: Array[Line2D] = []
var _track_bases: Dictionary[String, Sprite2D] = {}
var _train_layer: Node2D
var _train_mesh: Polygon2D
var _switchman_idle: Sprite2D
var _switchman_lever: Sprite2D
var _idle_textures: Array[Texture2D] = []
var _lever_textures: Dictionary[String, Texture2D] = {}
var _props_layer: Node2D
var _prop_textures: Dictionary[String, Texture2D] = {}
var _prop_pool: Dictionary[String, Sprite2D] = {}
var _connect_fx: Sprite2D
var _cliff_break: Sprite2D


func _ready() -> void:
	_ensure_built()


func set_running_visual(is_moving: bool, delta: float) -> void:
	_ensure_built()
	_is_moving = is_moving
	var elapsed := maxf(delta, 0.0)
	if is_moving:
		_scroll_phase += elapsed
		_timeline_time_sec += elapsed
		_update_scroll()
		_update_switchman()
	_hazard_elapsed += elapsed
	_connect_time_left = maxf(0.0, _connect_time_left - elapsed)
	_sync_dynamics(elapsed)
	_update_train()
	_update_track_fx()


func get_scroll_phase() -> float:
	return _scroll_phase


func set_scroll_phase_deterministic(song_time_sec: float) -> void:
	_ensure_built()
	_scroll_phase = maxf(song_time_sec, 0.0)
	_timeline_time_sec = _scroll_phase
	_connect_time_left = 0.0
	if _dynamics_fx != null:
		(_dynamics_fx as _TRAIN_DYNAMICS_FX_SCRIPT).clear_burst()
	_sync_dynamics(0.0)
	_update_scroll()
	_update_switchman()
	_update_train()
	_update_track_fx()


func sync_procedural_and_fx(song_time_sec: float, is_running: bool, speed_kmh: float, chart: _CHART_DATA, resolved_ids: Dictionary, delta: float = 0.0) -> void:
	_ensure_built()
	var procedural := _procedural_track_layer as _PROCEDURAL_TRACK_SCRIPT
	procedural.train_nose_contact_anchor = train_nose_contact_anchor
	procedural.sync_timeline(song_time_sec, _scroll_phase, _lever_state, chart, resolved_ids, _hazard_state)
	_timeline_time_sec = maxf(song_time_sec, 0.0)
	_is_moving = is_running
	_speed_kmh = speed_kmh
	_sync_dynamics(delta)
	_update_train()


func apply_dynamics_tuning(shake_intensity: float, speed_lines_intensity: float, sway_intensity: float) -> void:
	_ensure_built()
	(_dynamics_fx as _TRAIN_DYNAMICS_FX_SCRIPT).set_tuning(shake_intensity, speed_lines_intensity, sway_intensity)


func get_procedural_track_layer() -> Node2D:
	_ensure_built()
	return _procedural_track_layer


func get_dynamics_fx() -> Node2D:
	_ensure_built()
	return _dynamics_fx


func _sync_dynamics(delta: float) -> void:
	var dynamics := _dynamics_fx as _TRAIN_DYNAMICS_FX_SCRIPT
	dynamics.train_nose_contact_anchor = train_nose_contact_anchor
	dynamics.sync_timeline(_timeline_time_sec, _is_moving, _speed_kmh, _lever_state, _hazard_state, delta)
	if _is_moving or _hazard_state != "normal":
		_fx_stage_offset = dynamics.compute_stage_offset(_timeline_time_sec, _is_moving, _lever_state, _hazard_state)
		_fx_train_tilt = dynamics.compute_train_extra_tilt(_lever_state, _timeline_time_sec, _is_moving)
	else:
		_fx_stage_offset = Vector2.ZERO
		_fx_train_tilt = 0.0
	if _hazard_state == "blackout":
		_bg_layer.position = Vector2.ZERO
	else:
		_bg_layer.position = (_fx_stage_offset * 0.22).clamp(Vector2(-6.0, -6.0), Vector2(6.0, 6.0))


func set_lever_visual(state: String) -> void:
	_ensure_built()
	_lever_state = state if state == "left" or state == "right" else "center"
	_update_lever()
	_update_scroll()
	_update_train()


func sync_props(song_time_sec: float, chart: _CHART_DATA, resolved_ids: Dictionary) -> void:
	_ensure_built()
	# The gameplay controller updates stage timing through this entry point.
	var speed_kmh := 11.0 + sin(maxf(song_time_sec, 0.0) * 3.1) * 0.4
	sync_procedural_and_fx(song_time_sec, _is_moving, speed_kmh, chart, resolved_ids)
	_hide_props()
	if chart == null:
		return

	for node: _CHART_DATA.ChartNodeData in chart.nodes:
		if node == null:
			continue
		# Keep an early hit on screen until its prop reaches the nose.
		if resolved_ids.has(node.id) and (
			resolved_ids[node.id] != "hit" or song_time_sec > node.time_sec
		):
			continue
		var lead_time := maxf(chart.get_node_lead_time(node), 0.1)
		var raw_z := 1.0 - (node.time_sec - song_time_sec) / lead_time
		if raw_z < 0.0 or raw_z > 1.25:
			continue
		var texture: Texture2D = _prop_textures.get(node.part_id)
		if texture == null:
			continue

		var sprite: Sprite2D = _prop_pool.get(node.id)
		if sprite == null:
			sprite = _add_sprite(_props_layer, texture)
			_prop_pool[node.id] = sprite
		sprite.texture = texture
		var proj := _project_rail(raw_z, node.direction)
		sprite.position = proj["pos"]
		sprite.scale = Vector2.ONE * (float(proj["scale"]) * 0.78)
		sprite.show()


func trigger_rail_connect_fx() -> void:
	_ensure_built()
	_connect_time_left = CONNECT_DURATION
	(_dynamics_fx as _TRAIN_DYNAMICS_FX_SCRIPT).trigger_connect_burst()
	_update_track_fx()


func set_hazard_state(state: String) -> void:
	_ensure_built()
	if state == _hazard_state:
		return
	_recovery_offset = _train_layer.position - train_nose_contact_anchor
	_recovery_rotation = _train_layer.rotation
	_recovery_tint = modulate
	_hazard_state = state
	_hazard_elapsed = 0.0
	_sync_dynamics(0.0)
	_update_train()
	_update_track_fx()


func get_loaded_texture_count() -> int:
	_ensure_built()
	return _loaded_tex_paths.size()


func reset_visuals() -> void:
	_ensure_built()
	_scroll_phase = 0.0
	_lever_state = "center"
	_hazard_state = "normal"
	_hazard_elapsed = 0.0
	_connect_time_left = 0.0
	_is_moving = false
	_timeline_time_sec = 0.0
	_speed_kmh = 0.0
	_fx_stage_offset = Vector2.ZERO
	_fx_train_tilt = 0.0
	_bg_layer.position = Vector2.ZERO
	(_procedural_track_layer as _PROCEDURAL_TRACK_SCRIPT).reset_state()
	(_dynamics_fx as _TRAIN_DYNAMICS_FX_SCRIPT).reset_state()
	_hide_props()
	_update_lever()
	_update_scroll()
	_update_train()
	_update_switchman()
	_update_track_fx()


func _ensure_built() -> void:
	if _built:
		return
	_bg_layer = _add_layer("BackgroundLayer", 0)
	_build_background(_bg_layer)
	_build_track(_add_layer("TrackPerspectiveLayer", 10))
	var procedural := _PROCEDURAL_TRACK_SCRIPT.new()
	procedural.name = "ProceduralTrackLayer"
	procedural.z_index = 15
	procedural.train_nose_contact_anchor = train_nose_contact_anchor
	_procedural_track_layer = procedural
	add_child(_procedural_track_layer)
	_train_layer = _add_layer("Pseudo3DTrainLayer", 20)
	_build_train()
	_build_switchman(_add_layer("SwitchmanLayer", 30))
	_props_layer = _add_layer("WorldPropsLayer", 40)
	_build_props()
	var dynamics := _TRAIN_DYNAMICS_FX_SCRIPT.new()
	dynamics.name = "TrainDynamicsFx"
	dynamics.z_index = 45
	dynamics.train_nose_contact_anchor = train_nose_contact_anchor
	_dynamics_fx = dynamics
	add_child(_dynamics_fx)
	_built = true
	reset_visuals()


func _build_background(layer: Node2D) -> void:
	for file_name: String in ["bg_tunnel_base.png", "bg_ground_base.png"]:
		var sprite := _add_sprite(layer, _load_stage_tex(BG_PATH + file_name, true))
		sprite.centered = false
		sprite.position = Vector2.ZERO

	var slope := _load_stage_tex(BG_PATH + "bg_left_slope_tile.png", true)
	var wall := _load_stage_tex(BG_PATH + "bg_right_wall_tile.png", true)
	for i in range(4):
		var left_tile := _add_sprite(layer, slope)
		left_tile.modulate = SCENERY_OPACITY
		_left_tiles.append(left_tile)
		var right_tile := _add_sprite(layer, wall)
		right_tile.modulate = SCENERY_OPACITY
		_right_tiles.append(right_tile)


func _build_track(layer: Node2D) -> void:
	# Paint the sleepers below the rail sprites so the rails cover their ends.
	for i in range(SLEEPER_COUNT):
		var sleeper := Line2D.new()
		sleeper.points = PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
		sleeper.default_color = SLEEPER_COLOR
		sleeper.antialiased = true
		layer.add_child(sleeper)
		_sleepers.append(sleeper)

	var files := {
		"center": "track_straight_tile.png",
		"left": "track_branch_left.png",
		"right": "track_branch_right.png",
	}
	for state: String in files:
		var rail := _add_sprite(layer, _load_stage_tex(TRACK_PATH + files[state], true))
		rail.centered = false
		rail.position = Vector2.ZERO
		rail.scale = Vector2.ONE
		_track_bases[state] = rail


func _build_train() -> void:
	for file_name: String in [
		"train_front_face.png", "train_roof_body.png", "train_side_left.png",
		"train_side_right.png", "train_connector.png",
	]:
		_load_stage_tex(TRAIN_PATH + file_name)
	var composite := _load_stage_tex(TRAIN_PATH + "train_full_composite.png")
	if composite == null:
		return

	var texture_size := composite.get_size()
	_train_mesh = Polygon2D.new()
	_train_mesh.uv = PackedVector2Array([
		Vector2.ZERO, Vector2(texture_size.x, 0.0), texture_size, Vector2(0.0, texture_size.y),
	])
	_train_mesh.texture = composite
	_train_mesh.antialiased = true
	_train_layer.add_child(_train_mesh)


func _build_switchman(layer: Node2D) -> void:
	layer.position = SWITCHMAN_POSITION
	var console := _add_sprite(
		layer, _load_stage_tex(SWITCHMAN_PATH + "switchman_console_base.png")
	)
	console.position = Vector2(0.0, 32.0)
	console.scale = Vector2.ONE * 0.85
	_idle_textures.append(_load_stage_tex(SWITCHMAN_PATH + "switchman_idle_01.png"))
	_idle_textures.append(_load_stage_tex(SWITCHMAN_PATH + "switchman_idle_02.png"))
	_switchman_idle = _add_sprite(layer, _idle_textures[0])
	_switchman_idle.scale = Vector2.ONE * 0.82
	for state: String in ["center", "left", "right"]:
		_lever_textures[state] = _load_stage_tex(
			SWITCHMAN_PATH + "switchman_lever_%s.png" % state
		)
	_switchman_lever = _add_sprite(layer, _lever_textures["center"])
	_switchman_lever.position = Vector2(-26.0, -4.0)
	_switchman_lever.scale = Vector2.ONE * 0.82


func _build_props() -> void:
	for part_id: String in ["cyan_arch", "yellow_barrier", "track_junction"]:
		var asset_id := "prop_" + part_id
		var texture := _load_stage_tex(PROP_PATH + asset_id + ".png")
		_prop_textures[part_id] = texture
		_prop_textures[asset_id] = texture
	_cliff_break = _add_sprite(_props_layer, _load_stage_tex(TRACK_PATH + "track_cliff_break.png"))
	_cliff_break.scale = Vector2.ONE * 0.52
	_cliff_break.z_index = 1
	_connect_fx = _add_sprite(_props_layer, _load_stage_tex(TRACK_PATH + "track_connect_fx.png"))
	_connect_fx.z_index = 2


func _update_scroll() -> void:
	var scenery_phase := _scroll_phase * 0.14
	for i in range(_left_tiles.size()):
		var left_z := fposmod(float(i) / _left_tiles.size() + scenery_phase, 1.0)
		var right_z := fposmod((float(i) + 0.5) / _right_tiles.size() + scenery_phase, 1.0)
		_update_scenery_tile(_left_tiles[i], left_z, Vector2(180, 860), Vector2(560, 110))
		_update_scenery_tile(_right_tiles[i], right_z, Vector2(1040, 860), Vector2(1000, 120))

	for i in range(SLEEPER_COUNT):
		var z := fposmod(float(i) / SLEEPER_COUNT + _scroll_phase * 0.42, 1.0)
		var projection := _project_rail(z, _lever_state)
		var depth := float(projection["progress"])
		var span := lerpf(190.0, 54.0, depth)
		var slope := 0.20 if _lever_state == "left" else 0.16
		var end := Vector2(span, span * slope).normalized() * (span * 0.5)
		var sleeper := _sleepers[i]
		sleeper.position = projection["pos"]
		sleeper.width = lerpf(9.0, 2.5, depth)
		sleeper.set_point_position(0, -end)
		sleeper.set_point_position(1, end)
		sleeper.self_modulate.a = smoothstep(0.0, 0.025, z) * smoothstep(0.0, 0.12, 1.0 - z)


func _update_scenery_tile(tile: Sprite2D, z: float, near: Vector2, far: Vector2) -> void:
	var divisor := 1.0 + 2.4 * z
	tile.position = near.lerp(far, 3.4 * z / divisor)
	tile.scale = Vector2.ONE * (0.65 / divisor)
	tile.self_modulate.a = smoothstep(0.0, 0.10, z) * smoothstep(0.0, 0.18, 1.0 - z)


func _project_rail(z: float, direction: String) -> Dictionary:
	var proj := _PERSPECTIVE_MATH.project_track_point(z, train_nose_contact_anchor)
	var scale_factor := float(proj["scale"])
	# The projection shrinks from 1.35 at the foreground to 0.36 at contact.
	var progress := inverse_lerp(1.35, 0.36, scale_factor)
	proj["progress"] = progress
	if z >= 1.0:
		return proj

	var first := TRACK_CENTER_ROWS[0]
	var last := TRACK_CENTER_ROWS[-1]
	var y := lerpf(last.x, first.x, progress)
	var x := first.y if direction == "left" else first.z
	# The neutral sleepers follow the same approach to the nose as the right rail.
	for i in range(1, TRACK_CENTER_ROWS.size()):
		var lower := TRACK_CENTER_ROWS[i]
		if y <= lower.x:
			var upper := TRACK_CENTER_ROWS[i - 1]
			var t := inverse_lerp(upper.x, lower.x, y)
			x = lerpf(upper.y, lower.y, t) if direction == "left" else lerpf(upper.z, lower.z, t)
			break
	proj["pos"] = Vector2(x, y) + (train_nose_contact_anchor - Vector2(first.y, first.x)) * progress
	return proj


func _update_lever() -> void:
	_switchman_lever.texture = _lever_textures[_lever_state]
	for state: String in _track_bases:
		_track_bases[state].visible = state == _lever_state


func _update_train() -> void:
	var lane := _lane_offset(_lever_state)
	var bounce := sin(_scroll_phase * 31.0) if _is_moving else 0.0
	var sway := sin(_scroll_phase * 23.0) if _is_moving else 0.0
	var travel_offset := Vector2(lane * 5.0, bounce * 1.2)
	var travel_rotation := lane * 0.025 + sway * 0.004
	var offset := travel_offset
	var angle := travel_rotation
	var tint := Color.WHITE
	match _hazard_state:
		"cliff_fall":
			var drop := minf(_hazard_elapsed, 0.9)
			offset += Vector2(sin(drop * 48.0) * minf(drop * 55.0, 8.0), 260.0 * drop * drop)
			angle += drop * 0.42
		"blackout":
			offset = _recovery_offset
			angle = _recovery_rotation
			tint = Color(0.08, 0.09, 0.12)
		"recover":
			var progress := clampf(_hazard_elapsed / 0.65, 0.0, 1.0)
			var remaining := 1.0 - progress
			var rebound := remaining * remaining * cos(progress * TAU * 1.4)
			offset = travel_offset + (_recovery_offset - travel_offset) * rebound
			angle = travel_rotation + (_recovery_rotation - travel_rotation) * rebound
			tint = _recovery_tint.lerp(Color.WHITE, progress)
	if _hazard_state != "blackout":
		offset += _fx_stage_offset * 0.65
		angle += _fx_train_tilt
	_train_layer.position = train_nose_contact_anchor + offset
	_train_layer.rotation = angle
	if _train_mesh != null:
		var top_shift := lane * 9.0 + sway * 1.4
		var bottom_shift := lane * 2.0
		_train_mesh.polygon = PackedVector2Array([
			Vector2(-95.0 + top_shift, -400.0 + lane * 2.0),
			Vector2(225.0 + top_shift, -400.0 - lane * 2.0),
			Vector2(225.0 + bottom_shift, 8.0 - lane),
			Vector2(-95.0 + bottom_shift, 8.0 + lane),
		])
	modulate = tint


func _update_switchman() -> void:
	var frame := floori(_scroll_phase * 3.0) % _idle_textures.size()
	var texture := _idle_textures[frame]
	_switchman_idle.texture = texture if texture != null else _idle_textures[1 - frame]
	_switchman_idle.position = Vector2(18.0, -55.0 + sin(_scroll_phase * 4.0) * 2.0)


func _update_track_fx() -> void:
	_connect_fx.position = train_nose_contact_anchor
	_cliff_break.position = train_nose_contact_anchor
	_cliff_break.visible = _hazard_state == "cliff_fall" and _cliff_break.texture != null
	_connect_fx.visible = _connect_time_left > 0.0 and _connect_fx.texture != null
	var opacity := _connect_time_left / CONNECT_DURATION
	_connect_fx.modulate = Color(1.0, 1.0, 1.0, opacity)
	_connect_fx.scale = Vector2.ONE * lerpf(0.68, 0.38, opacity)


func _hide_props() -> void:
	for sprite: Sprite2D in _prop_pool.values():
		sprite.hide()


func _lane_offset(direction: String) -> float:
	match direction:
		"left":
			return -1.0
		"right":
			return 1.0
		_:
			return 0.0


func _load_stage_tex(path: String, prefer_source: bool = false) -> Texture2D:
	var texture: Texture2D
	# Use the recut PNG when running from source even if the editor import predates it.
	var source_path := ProjectSettings.globalize_path(path)
	if prefer_source and FileAccess.file_exists(source_path):
		var image := Image.load_from_file(source_path)
		if image != null and not image.is_empty():
			texture = ImageTexture.create_from_image(image)
	if texture == null:
		texture = _ASSET_PROVIDER.load_texture(path)
	if texture != null:
		_loaded_tex_paths[path] = texture
	return texture


func _add_layer(layer_name: String, layer_z: int) -> Node2D:
	var layer := Node2D.new()
	layer.name = layer_name
	layer.z_index = layer_z
	add_child(layer)
	return layer


func _add_sprite(parent: Node2D, texture: Texture2D) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	parent.add_child(sprite)
	return sprite

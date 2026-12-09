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
const SWITCHMAN_POSITION: Vector2 = Vector2(1052.0, 658.0)
const SCENERY_OPACITY: Color = Color(1.0, 1.0, 1.0, 0.35)
const SLEEPER_COUNT: int = 10
const SLEEPER_COLOR: Color = Color(0.55, 0.50, 0.44, 0.65)
const TRACK_LANE_WIDTH: float = 2.6
const TRACK_CENTER_ROWS = _PROCEDURAL_TRACK_SCRIPT.TRACK_CENTER_ROWS
const CONNECT_DURATION: float = 0.45
const TURN_TOTAL_SEC: float = 0.62

var _built: bool = false
var _loaded_tex_paths: Dictionary[String, Texture2D] = {}
static var _stage_texture_cache: Dictionary = {}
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
var _awaiting_first_running_step: bool = false
var _last_chart: _CHART_DATA
var _last_resolved_nodes: Dictionary = {}
var _last_resolved_props: Dictionary = {}
var _chart_roses_visible := true
var _perspective_config := _PERSPECTIVE_MATH.PerspectiveConfig.new()
var _train_lane: int = 0
var _turn_phase: String = "idle"
var _turn_elapsed: float = 0.0
var _turn_start_offset: float = 0.0
var _turn_start_camera: float = 0.0
var _turn_start_angle: float = 0.0
var _turn_peak: float = 0.0
var _turn_offset: float = 0.0
var _turn_camera: float = 0.0
var _turn_angle: float = 0.0
var _gate_progress: float = 0.0

var _bg_layer: Node2D
var _track_layer: Node2D
var _procedural_track_layer: _PROCEDURAL_TRACK_SCRIPT
var _dynamics_fx: _TRAIN_DYNAMICS_FX_SCRIPT
var _left_tiles: Array[Sprite2D] = []
var _right_tiles: Array[Sprite2D] = []
var _sleepers: Array[Line2D] = []
var _track_bases: Dictionary[String, Polygon2D] = {}
var _train_layer: Node2D
var _switchman_lever: Sprite2D
var crew: Sprite2D
var small_handle: Sprite2D
var _lever_textures: Dictionary[String, Texture2D] = {}
var _props_layer: Node2D
var _node_props_root: Node2D
var _track_props_root: Node2D
const WEED_TEXTURES := [
	preload("res://assets/b1/grass_random_0.png"),
	preload("res://assets/b1/grass_random_4.png"),
	preload("res://assets/b1/grass_random_8.png"),
]
var _prop_textures: Dictionary[String, Texture2D] = {}
var _node_prop_pool: Dictionary[String, Sprite2D] = {}
var _track_prop_pool: Dictionary[String, Sprite2D] = {}
var _weed_layout_cache: Dictionary = {}
var _startup_gate: Node2D
var _connect_fx: Sprite2D
var _cliff_break: Sprite2D


const OrbitStage = preload("res://scripts/level1/orbit_rail_stage.gd")
var _orbit_stage: SubViewportContainer
var _preview_rect := Rect2(0, 0, 1323, 959)
var _orbit_override := Vector3(INF, INF, INF)
var _pan_override := Vector2(INF, INF)
var _camera_focus_behind := 0.0

func set_orbit_preview(rect: Rect2, pose: Vector3, pan: Vector2 = Vector2(INF, INF),
		focus_behind: float = 0.0) -> void:
	_pan_override = pan
	_camera_focus_behind = focus_behind
	_preview_rect = rect
	_orbit_override = pose


func orbit_stage() -> SubViewportContainer:
	return _orbit_stage


func set_free_lane(lane: int) -> void:
	if _orbit_stage != null:
		_orbit_stage.set_free_lane(lane)


func set_track_prop_offset(prop_id: String, offset_x: float) -> void:
	if _orbit_stage != null and _orbit_stage.visible:
		_orbit_stage.set_track_prop_offset(prop_id, offset_x)
	elif _built:
		_refresh_timeline()


func set_chart_roses_visible(enabled: bool) -> void:
	if _chart_roses_visible == enabled:
		return
	_chart_roses_visible = enabled
	if _orbit_stage != null:
		_orbit_stage.set_chart_roses_visible(enabled)
	if _built and (_orbit_stage == null or not _orbit_stage.visible):
		_refresh_timeline()


func trigger_orbit_turn_prediction(
	direction: String,
	time: float,
	chart: _CHART_DATA,
	decisions: Dictionary,
	from_lane: int,
	to_lane: int
) -> void:
	if _orbit_stage != null:
		_orbit_stage.trigger_turn_prediction(direction, time, chart, decisions, from_lane, to_lane)


func sync_gardening_roses(enabled: bool, roses: Array[Dictionary], resolved_rose_ids: Dictionary) -> void:
	if _orbit_stage != null:
		_orbit_stage.sync_gardening_roses(enabled, roses, resolved_rose_ids)


func sync_mirror_state(state: Dictionary) -> void:
	if _orbit_stage != null:
		_orbit_stage.sync_mirror_state(state)


func trigger_mirror_door_fx(prop_id: String) -> void:
	if _orbit_stage != null:
		_orbit_stage.trigger_mirror_door_fx(prop_id)


func trigger_cat_flee(prop_id: String, flee_dir: float = 1.0) -> void:
	if _orbit_stage != null:
		_orbit_stage.trigger_cat_flee(prop_id, flee_dir)


func trigger_weed_shatter(prop_id: String) -> void:
	if _orbit_stage != null:
		_orbit_stage.trigger_weed_shatter(prop_id)


func add_rose_stain(variant_index: int = -1) -> void:
	if _orbit_stage != null:
		_orbit_stage.add_rose_stain(variant_index)


func clear_rose_stains() -> void:
	if _orbit_stage != null:
		_orbit_stage.clear_rose_stains()


func set_monorail_mode(enabled: bool) -> void:
	if _orbit_stage != null:
		_orbit_stage.set_monorail_mode(enabled)


func sync_monorail_state(state: Dictionary) -> void:
	if _orbit_stage != null:
		_orbit_stage.sync_monorail_state(state)


func spawn_passenger_dropoff_fx(side: int = 1) -> void:
	if _orbit_stage != null:
		_orbit_stage.spawn_passenger_dropoff_fx(side)


func set_orbit_fall(depth: float, anchor: Vector3 = Vector3(INF, INF, INF)) -> void:
	if _orbit_stage != null:
		_orbit_stage.fall_depth = depth
		_orbit_stage.fall_anchor = anchor


func project_orbit_ground(position: Vector2) -> Vector3:
	if _orbit_stage != null and _orbit_stage.visible:
		return _orbit_stage.project_ground(position)
	return Vector3(INF, INF, INF)


func invalidate_orbit_stage() -> void:
	if _orbit_stage != null:
		_orbit_stage.invalidate()


func sync_orbit(chart: _CHART_DATA, time: float, decisions: Dictionary, contacts: Dictionary,
	preview: bool, lane: int, available: bool, rail_end: float = 0.0) -> void:
	var active: bool = available and chart != null
	if active and _orbit_stage == null:
		_orbit_stage = OrbitStage.new()
		_orbit_stage.name = "OrbitRailStage"
		add_child(_orbit_stage)
		_orbit_stage.set_chart_roses_visible(_chart_roses_visible)
	if _orbit_stage != null:
		_orbit_stage.set_rendering(active)
	_bg_layer.visible = not active
	_track_layer.visible = not active
	_train_layer.visible = not active
	_procedural_track_layer.visible = not active
	_node_props_root.visible = not active
	_track_props_root.visible = not active
	if active:
		_startup_gate.modulate.a = 0.0
		_orbit_stage.position = _preview_rect.position
		_orbit_stage.size = _preview_rect.size
		_orbit_stage.set_gate(_gate_progress, _startup_gate.visible)
		_orbit_stage.sync(chart, time, decisions, contacts, preview, lane, _orbit_override,
			_perspective_config, _pan_override, _camera_focus_behind, rail_end)
		var side := -1.0 if _lever_state == "left" else (1.0 if _lever_state == "right" else 0.0)
		var dt := clampf(time - _arm_time, 0.0, 0.1)
		_arm_time = time
		_arm_blend = move_toward(_arm_blend, side * 3.0, dt * 21.0)
		_cab_lever.rotation = _arm_blend * 0.02
		_cab_lever.scale.y = 1.0 - _arm_blend * 0.018
		if not _arms.is_empty():
			var index := clampi(roundi(_arm_blend) + 3, 0, _arms.size() - 1)
			for i in _arms.size():
				_arms[i].visible = i == index
		_stage_actor.position.y = sin(time * chart.rail_sequence.speed_mps * 1.8) * 1.45
	else:
		_startup_gate.modulate.a = 1.0


func _ready() -> void:
	_ensure_built()


func set_running_visual(is_moving: bool, delta: float) -> void:
	_ensure_built()
	_is_moving = is_moving
	var elapsed := maxf(delta, 0.0)
	if is_moving and elapsed > 0.0:
		_awaiting_first_running_step = false
		_scroll_phase += elapsed
		_update_scroll()
	_hazard_elapsed += elapsed
	_connect_time_left = maxf(0.0, _connect_time_left - elapsed)
	_advance_turn(elapsed)
	_dynamics_fx.sync_timeline(_timeline_time_sec, _hazard_state, elapsed)
	_update_train()
	_update_track_fx()


func get_scroll_phase() -> float:
	return _scroll_phase


func set_scroll_phase_deterministic(song_time_sec: float, chart: _CHART_DATA) -> void:
	_ensure_built()
	_timeline_time_sec = maxf(song_time_sec, 0.0)
	_scroll_phase = _timeline_time_sec
	_awaiting_first_running_step = false
	_hazard_state = "normal"
	_hazard_elapsed = 0.0
	_connect_time_left = 0.0
	_dynamics_fx.reset_state()
	set_train_lane_immediate(_expected_lane_at(chart, _timeline_time_sec))
	sync_props(_timeline_time_sec, chart, {}, {})
	_update_track_fx()


func sync_procedural_and_fx(
	song_time_sec: float, is_running: bool, chart: _CHART_DATA,
	resolved_ids: Dictionary, _delta: float = 0.0
) -> void:
	_ensure_built()
	_is_moving = is_running
	var time := 0.0 if _awaiting_first_running_step else maxf(song_time_sec, 0.0)
	if time != _timeline_time_sec or chart != _last_chart or resolved_ids != _last_resolved_nodes:
		sync_props(time, chart, resolved_ids, _last_resolved_props)
	elif _scroll_phase != time:
		_refresh_timeline()
	_dynamics_fx.sync_timeline(time, _hazard_state)


func sync_props(
	song_time_sec: float, chart: _CHART_DATA, resolved_ids: Dictionary,
	resolved_props: Dictionary = {}
) -> void:
	_ensure_built()
	_timeline_time_sec = 0.0 if _awaiting_first_running_step else maxf(song_time_sec, 0.0)
	_scroll_phase = _timeline_time_sec
	_last_chart = chart
	_last_resolved_nodes = resolved_ids
	_last_resolved_props = resolved_props
	_refresh_timeline()


func _refresh_timeline() -> void:
	_update_lever()
	_update_scroll()
	_procedural_track_layer.train_nose_contact_anchor = train_nose_contact_anchor
	_procedural_track_layer.sync_timeline(
		_timeline_time_sec, _scroll_phase, _lever_state, _last_chart, _last_resolved_nodes, _hazard_state
	)
	for pool: Dictionary in [_node_prop_pool, _track_prop_pool]:
		for sprite: Sprite2D in pool.values():
			sprite.hide()
	if _last_chart == null:
		return

	for node: _CHART_DATA.ChartNodeData in _last_chart.nodes:
		if node == null or _CHART_DATA.is_startup_gate_part(node.part_id) or _last_resolved_nodes.has(node.id):
			continue
		var z := _perspective_config.event_depth(
			node.time_sec, _scroll_phase, maxf(_last_chart.get_node_lead_time(node), 0.1)
		)
		if z < 0.0 or z > 1.24:
			continue
		var texture: Texture2D = _prop_textures.get(node.part_id, _prop_textures["cyan_arch"])
		var proj := _project_rail(z, node.direction)
		_show_prop(_node_prop_pool, _node_props_root, node.id, texture, proj["pos"], float(proj["scale"]) * 0.78, z)

	for prop: _CHART_DATA.TrackPropData in _last_chart.track_props:
		if prop == null:
			continue
		if prop.prop_type == "rose" and not _chart_roses_visible:
			continue
		var prop_ext: Dictionary = prop.ext if prop.ext is Dictionary else {}
		var decorative := prop.prop_type == "decor" or bool(prop_ext.get("decorative", false))
		if not decorative and _last_resolved_props.get(prop.id) == "hit":
			continue
		var z := _perspective_config.event_depth(
			prop.time_sec, _scroll_phase, _PROCEDURAL_TRACK_SCRIPT.BRUSH_LEAD_SEC
		)
		var texture: Texture2D = _prop_textures.get(prop.prop_type)
		if z < 0.0 or z > 1.24 or texture == null:
			continue
		var depth_scale := _projected_scale(z)
		var point := _procedural_track_layer.project_lane(z, prop.lane)
		var lane_center_x := float(prop.lane) * TRACK_LANE_WIDTH
		var ground_offset_x := 0.0
		var offset_x: Variant = prop_ext.get("offset_x")
		if (offset_x is int or offset_x is float) and is_finite(float(offset_x)):
			ground_offset_x = float(offset_x) - lane_center_x
		elif prop.prop_type == "weed":
			var edge_sign := 1.0
			if prop.lane < 0:
				edge_sign = -1.0
			elif prop.lane == 0 and posmod(hash(prop.id), 2) == 0:
				edge_sign = -1.0
			ground_offset_x = edge_sign * TRACK_LANE_WIDTH * 0.43
		if not is_zero_approx(ground_offset_x):
			var center_projection := _procedural_track_layer.project_lane(z, 0)
			var one_lane_projection := _procedural_track_layer.project_lane(z, 1)
			var pixels_per_ground_unit := absf(one_lane_projection.x - center_projection.x) / TRACK_LANE_WIDTH
			point.x += ground_offset_x * pixels_per_ground_unit
		point.y -= depth_scale * _perspective_config.prop_scale * (73.0 if prop.prop_type == "bat" else 29.0)
		if prop.prop_type == "weed":
			_show_weed_cluster(prop.id, point, depth_scale, z)
		else:
			_show_prop(_track_prop_pool, _track_props_root, prop.id, texture, point, depth_scale * 0.45, z)


func _show_weed_cluster(id: String, point: Vector2, depth_scale: float, z: float) -> void:
	var first := posmod(hash(id), WEED_TEXTURES.size())
	var layout: Array = _weed_layout_cache.get(id, [])
	if layout.is_empty():
		for index in WEED_TEXTURES.size():
			var key := "%s/blade%d" % [id, index]
			var seed := posmod(hash(key), 100)
			layout.append({
				"key": key,
				"texture_index": (index + first) % WEED_TEXTURES.size(),
				"width": 34.0 + float(seed) * 0.25,
				"offset": Vector2((index - 1) * 16.0, float(seed % 11) - 5.0),
				"flip_h": seed % 2 == 0,
			})
		_weed_layout_cache[id] = layout
	for blade: Dictionary in layout:
		var art: Texture2D = WEED_TEXTURES[int(blade.texture_index)]
		var offset: Vector2 = blade.offset * depth_scale
		_show_prop(
			_track_prop_pool,
			_track_props_root,
			String(blade.key),
			art,
			point + offset,
			depth_scale * float(blade.width) / art.get_width(),
			z
		)
		_track_prop_pool[String(blade.key)].flip_h = bool(blade.flip_h)


func _show_prop(
	pool: Dictionary, parent: Node2D, id: String, texture: Texture2D,
	point: Vector2, size_factor: float, z: float
) -> void:
	var sprite: Sprite2D = pool.get(id)
	if sprite == null:
		sprite = _add_sprite(parent, texture)
		sprite.name = ("TrackProp_" if parent == _track_props_root else "NodeProp_") + id.validate_node_name()
		pool[id] = sprite
	sprite.texture = texture
	sprite.position = point
	sprite.scale = Vector2.ONE * size_factor * _perspective_config.prop_scale
	sprite.self_modulate.a = smoothstep(0.0, 0.08, z) * (1.0 - smoothstep(1.08, 1.24, z))
	sprite.show()


func apply_dynamics_tuning(shake_intensity: float) -> void:
	_ensure_built()
	_dynamics_fx.set_tuning(shake_intensity)


func apply_perspective_config(cfg: _PERSPECTIVE_MATH.PerspectiveConfig) -> void:
	_ensure_built()
	if cfg == null:
		return
	cfg.clamp_values()
	_perspective_config = cfg
	_procedural_track_layer.perspective_config = cfg
	for rail: Polygon2D in _track_bases.values():
		if rail.texture != null:
			_procedural_track_layer.update_art_mesh(rail, Rect2(Vector2.ZERO, rail.texture.get_size()))
	_update_startup_gate()
	_refresh_timeline()
	_update_train()
	_update_track_fx()


func get_perspective_config() -> _PERSPECTIVE_MATH.PerspectiveConfig:
	return _perspective_config


func get_procedural_track_layer() -> Node2D:
	_ensure_built()
	return _procedural_track_layer


func get_dynamics_fx() -> Node2D:
	_ensure_built()
	return _dynamics_fx


func set_startup_gate_progress(progress: float, visible_flag: bool = true) -> void:
	_ensure_built()
	if not visible_flag and progress >= 1.0 and _startup_gate.visible:
		_awaiting_first_running_step = _timeline_time_sec == 0.0
	_gate_progress = clampf(progress, 0.0, 1.0)
	_startup_gate.visible = visible_flag
	if _orbit_stage != null:
		_orbit_stage.set_gate(_gate_progress, visible_flag)
	_update_startup_gate()


func is_startup_gate_visible() -> bool:
	_ensure_built()
	return _startup_gate.visible


func get_startup_gate_progress() -> float:
	return _gate_progress


func trigger_train_turn(direction: String, target_lane: int) -> void:
	_ensure_built()
	var lane := clampi(target_lane, -3, 3)
	var distance := 76.0 if lane != _train_lane else 36.0
	_train_lane = lane
	if _hazard_state != "normal":
		return
	_turn_start_offset = _turn_offset
	_turn_start_camera = _turn_camera
	_turn_start_angle = _turn_angle
	_turn_peak = -distance if direction == "left" else distance
	_turn_elapsed = 0.0
	_turn_phase = "turning"


func set_train_lane_immediate(lane: int) -> void:
	_ensure_built()
	_train_lane = clampi(lane, -3, 3)
	_clear_turn()
	_update_train()
	_update_track_fx()


func get_train_lane() -> int:
	return _train_lane


func get_turn_phase_name() -> String:
	return _turn_phase


static func _expected_lane_at(chart: _CHART_DATA, time: float) -> int:
	var lane := 0
	if chart != null:
		for node: _CHART_DATA.ChartNodeData in chart.nodes:
			if node != null and node.time_sec <= time and not _CHART_DATA.is_startup_gate_part(node.part_id):
				lane = clampi(lane + (-1 if node.direction == "left" else 1), -3, 3)
	return lane


func _clear_turn() -> void:
	_turn_phase = "idle"
	_turn_elapsed = 0.0
	_turn_offset = 0.0
	_turn_camera = 0.0
	_turn_angle = 0.0


func _advance_turn(delta: float) -> void:
	if _turn_phase == "idle" or delta <= 0.0:
		return
	_turn_elapsed += delta
	var peak_angle := _turn_peak * 0.0016
	if _turn_elapsed >= TURN_TOTAL_SEC:
		_clear_turn()
	elif _turn_elapsed < 0.20:
		var t := smoothstep(0.0, 0.20, _turn_elapsed)
		_turn_offset = lerpf(_turn_start_offset, _turn_peak, t)
		_turn_camera = _turn_start_camera
		_turn_angle = lerpf(_turn_start_angle, peak_angle, t)
	elif _turn_elapsed < 0.40:
		_turn_phase = "camera_following"
		var t := smoothstep(0.20, 0.40, _turn_elapsed)
		_turn_offset = _turn_peak
		_turn_camera = lerpf(_turn_start_camera, _turn_peak * 0.7, t)
		_turn_angle = lerpf(peak_angle, peak_angle * 0.35, t)
	else:
		_turn_phase = "recentering"
		var remaining := 1.0 - smoothstep(0.40, TURN_TOTAL_SEC, _turn_elapsed)
		_turn_offset = _turn_peak * remaining
		_turn_camera = _turn_offset * 0.7
		_turn_angle = peak_angle * 0.35 * remaining


func set_lever_visual(state: String) -> void:
	_ensure_built()
	_lever_state = state if state == "left" or state == "right" else "center"
	_refresh_timeline()


func trigger_rail_connect_fx() -> void:
	_ensure_built()
	_connect_time_left = CONNECT_DURATION
	_dynamics_fx.trigger_connect_burst()
	_update_track_fx()


func set_hazard_state(state: String) -> void:
	_ensure_built()
	if state == _hazard_state:
		return
	_recovery_offset = _train_layer.position - _projected_anchor()
	_recovery_rotation = _train_layer.rotation
	_recovery_tint = modulate
	_clear_turn()
	_hazard_state = state
	_hazard_elapsed = 0.0
	_dynamics_fx.sync_timeline(_timeline_time_sec, _hazard_state)
	_update_train()
	_update_track_fx()
	_refresh_timeline()


func get_loaded_texture_count() -> int:
	_ensure_built()
	return _loaded_tex_paths.size()


func get_switchman_position() -> Vector2:
	return to_global(SWITCHMAN_POSITION)


func reset_visuals() -> void:
	_ensure_built()
	_scroll_phase = 0.0
	_lever_state = "center"
	_hazard_state = "normal"
	_hazard_elapsed = 0.0
	_connect_time_left = 0.0
	_is_moving = false
	_awaiting_first_running_step = false
	_timeline_time_sec = 0.0
	_last_chart = null
	_last_resolved_nodes = {}
	_last_resolved_props = {}
	_train_lane = 0
	_arm_time = 0.0
	_arm_blend = 0.0
	if _arms.size() > 3:
		for i in _arms.size():
			_arms[i].visible = i == 3
	_clear_turn()
	if _orbit_stage != null:
		_orbit_stage.reset_motion()
		_orbit_stage.sync_mirror_state({"active": false, "makeup_glow": false, "merging": false, "colliding": false, "collision_phase": 0.0})
		_orbit_stage.clear_rose_stains()
		_orbit_stage.set_monorail_mode(false)
	_procedural_track_layer.reset_state()
	_dynamics_fx.reset_state()
	set_startup_gate_progress(0.0)
	_refresh_timeline()
	_update_train()
	_update_track_fx()


func _ensure_built() -> void:
	if _built:
		return
	_bg_layer = _add_layer("BackgroundLayer", 0)
	_build_background(_bg_layer)
	_track_layer = _add_layer("TrackPerspectiveLayer", 10)
	var procedural := _PROCEDURAL_TRACK_SCRIPT.new()
	procedural.name = "ProceduralTrackLayer"
	procedural.z_index = 15
	procedural.train_nose_contact_anchor = train_nose_contact_anchor
	_procedural_track_layer = procedural
	add_child(_procedural_track_layer)
	_build_track(_track_layer)
	_train_layer = _add_layer("Pseudo3DTrainLayer", 20)
	_build_train()
	_build_switchman(_add_layer("SwitchmanLayer", 30))
	_props_layer = _add_layer("WorldPropsLayer", 40)
	_build_props()
	var dynamics := _TRAIN_DYNAMICS_FX_SCRIPT.new()
	dynamics.name = "TrainDynamicsFx"
	dynamics.z_index = 45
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
		var rail := Polygon2D.new()
		rail.name = "PaintedRail_" + state
		rail.texture = _load_stage_tex(TRACK_PATH + files[state], true)
		layer.add_child(rail)
		if rail.texture != null:
			_procedural_track_layer.update_art_mesh(rail, Rect2(Vector2.ZERO, rail.texture.get_size()))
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
	var mesh := Polygon2D.new()
	mesh.name = "TrainComposite"
	mesh.uv = PackedVector2Array([
		Vector2.ZERO, Vector2(texture_size.x, 0.0), texture_size, Vector2(0.0, texture_size.y),
	])
	mesh.polygon = PackedVector2Array([
		Vector2(-95.0, -400.0), Vector2(225.0, -400.0),
		Vector2(225.0, 8.0), Vector2(-95.0, 8.0),
	])
	mesh.texture = composite
	mesh.antialiased = true
	_train_layer.add_child(mesh)


const B1Art = preload("res://scripts/level1/b1_art.gd")
var _stage_actor := Node2D.new()
var _cab_lever := Node2D.new()
var _cab_lever_art := Node2D.new()
var _arms: Array[Node2D] = []
var _arm_time := 0.0
var _arm_blend := 0.0


func _piece(parent: Node2D, id: String, x: int, y: int) -> Sprite2D:
	var item := _add_sprite(parent, B1Art.tex(id))
	item.centered = false
	item.position = Vector2((x - 126) * 1.255, (y - 108) * 1.378) - SWITCHMAN_POSITION
	item.scale = Vector2(1.255, 1.378)
	return item


func _build_switchman(layer: Node2D) -> void:
	layer.position = SWITCHMAN_POSITION
	layer.add_child(_stage_actor)
	_cab_lever.position = Vector2((815 - 126) * 1.255, (533 - 108) * 1.378) - SWITCHMAN_POSITION
	_stage_actor.add_child(_cab_lever)
	_cab_lever_art.position = -_cab_lever.position
	_cab_lever.add_child(_cab_lever_art)
	var blue_block := _piece(_cab_lever_art, "u102", 780, 516)
	B1Art.blend_sprite(_cab_lever_art, blue_block, 1, 1.0)
	_piece(_cab_lever_art, "u101", 768, 512)
	var idle := _piece(_stage_actor, "body", 820, 385)
	crew = idle
	for spec in [[86, 797, 432, 794, 478], [84, 801, 432, 796, 479], [88, 805, 433, 798, 481], [90, 810, 433, 798, 480], [92, 815, 433, 799, 484], [82, 818, 438, 795, 482], [80, 824, 439, 796, 484]]:
		var pair := Node2D.new()
		_cab_lever_art.add_child(pair)
		_arms.append(pair)
		pair.visible = spec[0] == 90
		small_handle = _piece(pair, "u" + str(spec[0] + 1), spec[3], spec[4])
		_piece(pair, "u" + str(spec[0]), spec[1], spec[2])
	for state in ["center", "left", "right"]:
		_lever_textures[state] = idle.texture
	_switchman_lever = _add_sprite(layer, idle.texture)
	_switchman_lever.hide()

func _build_props() -> void:
	_node_props_root = Node2D.new()
	_node_props_root.name = "NodeProps"
	_props_layer.add_child(_node_props_root)
	_track_props_root = Node2D.new()
	_track_props_root.name = "TrackProps"
	_props_layer.add_child(_track_props_root)
	for part_id: String in ["cyan_arch", "track_junction", "weed", "bat"]:
		var asset_id := "prop_" + part_id
		var texture := _load_stage_tex(PROP_PATH + asset_id + ".png")
		_prop_textures[part_id] = texture
		_prop_textures[asset_id] = texture
	_startup_gate = Node2D.new()
	_startup_gate.name = "StartupYellowGate"
	_props_layer.add_child(_startup_gate)
	var bar := _add_sprite(_startup_gate, _load_stage_tex(PROP_PATH + "prop_yellow_barrier.png"))
	bar.name = "YellowBarrier"
	if bar.texture != null:
		bar.offset = Vector2(bar.texture.get_width() * 0.5, 0.0)
	_cliff_break = _add_sprite(_props_layer, _load_stage_tex(TRACK_PATH + "track_cliff_break.png"))
	_cliff_break.name = "CliffBreak"
	_cliff_break.scale = Vector2.ONE * 0.52
	_cliff_break.z_index = 1
	_connect_fx = _add_sprite(_props_layer, _load_stage_tex(TRACK_PATH + "track_connect_fx.png"))
	_connect_fx.name = "ConnectFx"
	_connect_fx.z_index = 2


func _update_scroll() -> void:
	var phase := _scroll_phase * _perspective_config.scroll_multiplier()
	var scenery_phase := phase * 0.14
	for i in range(_left_tiles.size()):
		var left_z := fposmod(float(i) / _left_tiles.size() + scenery_phase, 1.0)
		var right_z := fposmod((float(i) + 0.5) / _right_tiles.size() + scenery_phase, 1.0)
		_update_scenery_tile(_left_tiles[i], left_z, Vector2(180, 860), Vector2(560, 110))
		_update_scenery_tile(_right_tiles[i], right_z, Vector2(1040, 860), Vector2(1000, 120))

	for i in range(SLEEPER_COUNT):
		var z := fposmod(float(i) / SLEEPER_COUNT + phase * 0.42, 1.0)
		var projection := _project_rail(z, _lever_state)
		var depth := float(projection["progress"])
		var span := lerpf(190.0, 54.0, depth) * _perspective_config.width_multiplier(1.0 - depth)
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
	var point := near.lerp(far, 3.4 * z / divisor)
	tile.position = _perspective_config.project_art_point(point, train_nose_contact_anchor)
	tile.scale = Vector2.ONE * (0.65 / divisor) * _perspective_config.width_multiplier(1.0 - z)
	tile.self_modulate.a = smoothstep(0.0, 0.10, z) * smoothstep(0.0, 0.18, 1.0 - z)


func _update_startup_gate() -> void:
	var left := _procedural_track_layer.project_lane(0.09, -1)
	var right := _procedural_track_layer.project_lane(0.09, 1)
	_startup_gate.position = left + Vector2(-65.0, -36.0)
	_startup_gate.scale = Vector2((right.x - left.x + 130.0) / 360.0, 1.28)
	_startup_gate.rotation = -1.45 * (1.0 - pow(1.0 - _gate_progress, 3.0))


func _projected_anchor() -> Vector2:
	return _perspective_config.project_art_point(train_nose_contact_anchor, train_nose_contact_anchor)


func _projected_scale(z: float) -> float:
	var base_scale := float(_PERSPECTIVE_MATH.project_track_point(z, train_nose_contact_anchor)["scale"])
	var foreground := clampf(inverse_lerp(0.36, 1.35, base_scale), 0.0, 1.0)
	return base_scale * _perspective_config.width_multiplier(foreground)


func _project_rail(z: float, direction: String) -> Dictionary:
	var base := _PERSPECTIVE_MATH.project_track_point(z, train_nose_contact_anchor)
	var point := _PROCEDURAL_TRACK_SCRIPT.sample_rail_center(z, direction, train_nose_contact_anchor)
	if z > 1.0:
		point = base["pos"]
	return {
		"pos": _perspective_config.project_art_point(point, train_nose_contact_anchor),
		"scale": _projected_scale(z),
		"progress": inverse_lerp(1.35, 0.36, float(base["scale"])),
	}


func _update_lever() -> void:
	_switchman_lever.texture = _lever_textures[_lever_state]
	var show_base := _last_chart == null or not _last_chart.uses_visual_tracks() \
		or not _last_chart.visual_tracks.is_empty() or _timeline_time_sec <= 0.0
	for sleeper: Line2D in _sleepers:
		sleeper.visible = show_base
	for state: String in _track_bases:
		_track_bases[state].visible = show_base and state == _lever_state


func _update_train() -> void:
	var offset := Vector2(_turn_offset - _turn_camera, 0.0)
	var angle := _turn_angle
	var tint := Color.WHITE
	var shake_weight := 1.0
	match _hazard_state:
		"cliff_fall":
			var drop := minf(_hazard_elapsed, 0.9)
			offset = _recovery_offset + Vector2(sin(drop * 48.0) * minf(drop * 55.0, 8.0), 260.0 * drop * drop)
			angle = _recovery_rotation + drop * 0.42
		"blackout":
			offset = _recovery_offset
			angle = _recovery_rotation
			tint = Color(0.08, 0.09, 0.12)
		"recover":
			var duration := _last_chart.timing.recover_duration_sec if _last_chart != null else 0.3
			var progress := clampf(_hazard_elapsed / maxf(duration, 0.001), 0.0, 1.0)
			var remaining := 1.0 - progress
			shake_weight = remaining
			var rebound := remaining * remaining * cos(progress * TAU * 1.4)
			offset = _recovery_offset * rebound
			angle = _recovery_rotation * rebound
			tint = _recovery_tint.lerp(Color.WHITE, progress)
	var shake := _dynamics_fx.compute_stage_offset(
		_timeline_time_sec, _is_moving, _lever_state, _hazard_state
	) * shake_weight
	var follow := Vector2(-_turn_camera, 0.0)
	_bg_layer.position = follow * 0.22 + shake * 0.22
	_track_layer.position = follow
	_procedural_track_layer.position = follow
	_props_layer.position = follow
	_train_layer.position = _projected_anchor() + offset + shake * 0.65
	_train_layer.rotation = angle
	modulate = tint


func _update_track_fx() -> void:
	_connect_fx.position = _train_layer.position - _props_layer.position
	_cliff_break.position = _connect_fx.position
	_cliff_break.visible = false
	_connect_fx.visible = false
	var opacity := _connect_time_left / CONNECT_DURATION
	_connect_fx.modulate = Color(1.0, 1.0, 1.0, opacity)
	_connect_fx.scale = Vector2.ONE * lerpf(0.68, 0.38, opacity)


func _load_stage_tex(path: String, prefer_source: bool = false) -> Texture2D:
	var cache_key := "%d:%s" % [1 if prefer_source else 0, path]
	if _stage_texture_cache.has(cache_key):
		var cached := _stage_texture_cache[cache_key] as Texture2D
		if cached != null:
			_loaded_tex_paths[path] = cached
		return cached
	var texture: Texture2D
	if path.begins_with(TRACK_PATH):
		texture = _PROCEDURAL_TRACK_SCRIPT.load_cached_texture(path, prefer_source)
	# Use the recut PNG when running from source even if the editor import predates it.
	var source_path := ProjectSettings.globalize_path(path)
	if texture == null and prefer_source and FileAccess.file_exists(source_path):
		var image := Image.load_from_file(source_path)
		if image != null and not image.is_empty():
			texture = ImageTexture.create_from_image(image)
	if texture == null:
		texture = _ASSET_PROVIDER.load_texture(path)
	if texture != null:
		_loaded_tex_paths[path] = texture
		_stage_texture_cache[cache_key] = texture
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

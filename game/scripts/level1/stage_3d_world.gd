class_name Stage3DWorld
extends Node3D

const AssetProviderLib = preload("res://scripts/core/asset_provider.gd")
const Chart = preload("res://scripts/data/chart_data.gd")
const PerspectiveMathLib = preload("res://scripts/core/perspective_math.gd")

const TRAIN_PATH: String = "res://assets/sprites/train/"
const TRACK_PATH: String = "res://assets/sprites/track/"
const BG_PATH: String = "res://assets/sprites/bg/"
const PROP_PATH: String = "res://assets/sprites/props/"

const LANE_SPACING: float = 2.85
const Z_TRAIN: float = 0.0
const Z_NEAR_LOOP: float = 26.0
const Z_FAR_LIMIT: float = -154.0
const SCENERY_FADE_LENGTH: float = 22.0
const NEAR_FADE_LENGTH: float = 5.0

const GROUND_TILE_LEN: float = 12.0
const GROUND_TILE_COUNT: int = 16
const TRACK_UNIT_LEN: float = 3.0
const TRACK_UNIT_COUNT: int = 62
const SCENERY_STEP: float = 5.625
const SCENERY_COUNT: int = 32

const TURN_TOTAL_SEC: float = 0.62

var perspective_config: PerspectiveMathLib.PerspectiveConfig = PerspectiveMathLib.PerspectiveConfig.new()
var loaded_textures: Dictionary[String, Texture2D] = {}

var _camera: Camera3D
var _train_root: Node3D
var _train_head_mesh_count: int = 0
var _startup_gate_root: Node3D
var _startup_gate_arm: Node3D
var _ground_tiles: Array[MeshInstance3D] = []
var _track_units_by_lane: Dictionary = {} # lane int -> Array[MeshInstance3D]
var _track_fragments_by_lane: Dictionary = {} # additional pieces at chart boundaries
var _left_scenery: Array[Node3D] = []
var _right_scenery: Array[Node3D] = []
var _node_prop_pool: Dictionary = {} # node_id -> Sprite3D
var _track_prop_pool: Dictionary = {} # prop_id -> Sprite3D
var _props_root: Node3D
var _track_props_root: Node3D

var _mat_track_straight: StandardMaterial3D
var _mat_track_cliff: StandardMaterial3D
var _mat_track_repair: StandardMaterial3D
var _mat_ground: StandardMaterial3D

var _prop_textures: Dictionary[String, Texture2D] = {}
var _track_prop_textures: Dictionary[String, Texture2D] = {}

var _song_time_sec: float = 0.0
var _recover_duration: float = 0.35
var _hazard_state: String = "normal"
var _hazard_elapsed: float = 0.0
var _gate_open_progress: float = 0.0

# T3: 3-stage turn choreography (车转向 -> 摄像机跟进 -> 车回中)
var _train_lane: int = 0
var _train_x: float = 0.0
var _train_yaw: float = 0.0
var _cam_x: float = 0.0
var _turn_active: bool = false
var _turn_elapsed: float = 0.0
var _turn_from_x: float = 0.0
var _turn_from_cam_x: float = 0.0
var _turn_from_yaw: float = 0.0
var _turn_to_x: float = 0.0
var _turn_peak_x: float = 0.0
var _turn_peak_yaw: float = 0.0
var _turn_phase_name: String = "idle"

var _built: bool = false


func _ready() -> void:
	ensure_built()


func ensure_built() -> void:
	if _built:
		return
	_built = true
	_build_environment_and_lights()
	_build_camera()
	_build_ground_loop()
	_build_tracks_loop()
	_build_side_scenery_loop()
	_build_multipart_train()
	_build_startup_yellow_gate()
	_build_prop_layers()
	apply_perspective_config(perspective_config)
	reset_visuals()


func apply_perspective_config(cfg: PerspectiveMathLib.PerspectiveConfig) -> void:
	ensure_built()
	if cfg != null:
		perspective_config = cfg
	perspective_config.clamp_values()
	if _camera != null:
		_camera.fov = perspective_config.camera_fov
		_update_camera_transform()
	if _startup_gate_root != null:
		# Preserve a foreground beam when an authored camera uses a shorter setback.
		_startup_gate_root.position.z = lerpf(3.0, 7.0,
			inverse_lerp(9.2, PerspectiveMathLib.PerspectiveConfig.DEFAULT_CAMERA_DISTANCE,
				perspective_config.camera_distance))


func get_world_scroll_speed() -> float:
	return perspective_config.world_scroll_speed if perspective_config != null \
		else PerspectiveMathLib.PerspectiveConfig.DEFAULT_WORLD_SCROLL_SPEED


func get_train_lane() -> int:
	return _train_lane


func get_train_world_x() -> float:
	return _train_x


func get_camera_world_x() -> float:
	return _cam_x


func get_turn_phase_name() -> String:
	return _turn_phase_name


func get_train_contact_screen_position() -> Vector2:
	return _camera.unproject_position(_train_root.to_global(Vector3(0.0, 0.08, 0.02)))


func get_train_piece_mesh_count() -> int:
	return _train_head_mesh_count


func uses_composite_train_texture() -> bool:
	return loaded_textures.has(TRAIN_PATH + "train_full_composite.png")


func get_startup_gate_progress() -> float:
	return _gate_open_progress


func is_startup_gate_visible() -> bool:
	return _startup_gate_root != null and _startup_gate_root.visible


func set_startup_gate_progress(progress: float, visible_flag: bool = true) -> void:
	ensure_built()
	_gate_open_progress = clampf(progress, 0.0, 1.0)
	_startup_gate_root.visible = visible_flag and _startup_gate_arm != null
	if _startup_gate_arm != null:
		# Smooth ease-out lift from horizontal (0 rad) to raised (+1.45 rad)
		var eased: float = 1.0 - pow(1.0 - _gate_open_progress, 3.0)
		_startup_gate_arm.rotation.z = lerpf(0.0, 1.45, eased)


func set_train_lane_immediate(lane: int) -> void:
	ensure_built()
	_train_lane = clampi(lane, -1, 1)
	_train_x = float(_train_lane) * LANE_SPACING
	_cam_x = _train_x
	_train_yaw = 0.0
	_turn_active = false
	_turn_elapsed = 0.0
	_turn_phase_name = "idle"
	_update_train_and_camera()


func trigger_train_turn(direction: String, target_lane: int) -> void:
	ensure_built()
	var clamped_lane: int = clampi(target_lane, -1, 1)
	if _hazard_state != "normal":
		_train_lane = clamped_lane
		return
	var direction_sign: float = -1.0 if direction == "left" else 1.0
	_turn_from_x = _train_x
	_turn_from_cam_x = _cam_x
	_turn_from_yaw = _train_yaw
	_turn_to_x = float(clamped_lane) * LANE_SPACING
	_turn_peak_x = _turn_to_x + direction_sign * 0.45 if clamped_lane == _train_lane else _turn_to_x
	_turn_peak_yaw = direction_sign * 0.25
	_train_lane = clamped_lane
	_turn_active = true
	_turn_elapsed = 0.0
	_turn_phase_name = "turning"


func set_hazard_state(state: String) -> void:
	ensure_built()
	if state == _hazard_state:
		return
	_hazard_state = state
	_hazard_elapsed = 0.0
	match state:
		"cliff_fall":
			_turn_active = false
			_turn_phase_name = "idle"
		"blackout", "recover", "normal":
			set_train_lane_immediate(_train_lane)
			return
	_update_train_and_camera()


func reset_visuals() -> void:
	ensure_built()
	_song_time_sec = 0.0
	_hazard_state = "normal"
	_hazard_elapsed = 0.0
	_train_lane = 0
	_train_x = 0.0
	_train_yaw = 0.0
	_cam_x = 0.0
	_turn_active = false
	_turn_elapsed = 0.0
	_turn_phase_name = "idle"
	set_startup_gate_progress(0.0, true)
	_hide_all_props()
	_update_loops(0.0, null)
	_update_train_and_camera()


func sync_timeline(
	song_time_sec: float,
	chart: Chart,
	resolved_nodes: Dictionary,
	resolved_props: Dictionary
) -> void:
	ensure_built()
	_song_time_sec = maxf(song_time_sec, 0.0)
	if chart != null:
		_recover_duration = chart.timing.recover_duration_sec
	_update_loops(_song_time_sec, chart)
	_sync_node_props(_song_time_sec, chart, resolved_nodes)
	_sync_track_props(_song_time_sec, chart, resolved_props)


func advance_animation(delta: float) -> void:
	ensure_built()
	var dt: float = maxf(delta, 0.0)
	_hazard_elapsed += dt
	_advance_turn_choreography(dt)
	_update_train_and_camera()


func set_deterministic_state(
	song_time_sec: float,
	chart: Chart,
	resolved_nodes: Dictionary,
	resolved_props: Dictionary
) -> void:
	ensure_built()
	_hazard_state = "normal"
	_hazard_elapsed = 0.0
	var expected_lane: int = compute_expected_lane_at(chart, maxf(song_time_sec, 0.0))
	set_train_lane_immediate(expected_lane)
	sync_timeline(song_time_sec, chart, resolved_nodes, resolved_props)


static func compute_expected_lane_at(chart: Chart, song_time_sec: float) -> int:
	if chart == null:
		return 0
	var lane: int = 0
	for node: Chart.ChartNodeData in chart.nodes:
		if node != null and node.time_sec <= song_time_sec:
			lane = clampi(lane + (-1 if node.direction == "left" else 1), -1, 1)
	return lane


func _advance_turn_choreography(delta: float) -> void:
	if not _turn_active:
		_turn_phase_name = "idle"
		return
	_turn_elapsed += delta
	var p: float = clampf(_turn_elapsed / TURN_TOTAL_SEC, 0.0, 1.0)
	var cam_follow_x: float = lerpf(_turn_from_cam_x, _turn_peak_x, 0.88)

	if p <= 0.35:
		# 阶段 1: 车转向（车身偏航并向目标轨道移动，摄像机尚未完全跟进）
		_turn_phase_name = "turning"
		var s1: float = smoothstep(0.0, 0.35, p)
		_train_x = lerpf(_turn_from_x, _turn_peak_x, s1)
		_train_yaw = lerpf(_turn_from_yaw, _turn_peak_yaw, s1)
		_cam_x = _turn_from_cam_x
	elif p <= 0.72:
		# 阶段 2: 摄像机跟进（镜头沿轨道横向平移追上列车，形成真实 3D 透视切换）
		_turn_phase_name = "camera_following"
		var s2: float = smoothstep(0.35, 0.72, p)
		_train_x = _turn_peak_x
		_train_yaw = lerpf(_turn_peak_yaw, _turn_peak_yaw * 0.25, s2)
		_cam_x = lerpf(_turn_from_cam_x, cam_follow_x, s2)
	elif p < 1.0:
		# 阶段 3: 车回到屏幕中央原位（镜头锁定列车正中，车身回正为 0°）
		_turn_phase_name = "recentering"
		var s3: float = smoothstep(0.72, 1.0, p)
		_train_x = lerpf(_turn_peak_x, _turn_to_x, s3)
		_train_yaw = lerpf(_turn_peak_yaw * 0.25, 0.0, s3)
		_cam_x = lerpf(cam_follow_x, _turn_to_x, s3)
	else:
		_turn_active = false
		_turn_phase_name = "idle"
		_train_x = _turn_to_x
		_cam_x = _turn_to_x
		_train_yaw = 0.0


func _update_train_and_camera() -> void:
	if _train_root != null:
		var y_pos: float = 0.0
		var pitch_x: float = 0.0
		var roll_z: float = 0.0
		match _hazard_state:
			"cliff_fall":
				var drop: float = minf(_hazard_elapsed, 0.9)
				y_pos = -6.5 * drop * drop
				pitch_x = drop * 0.65
				roll_z = sin(drop * 18.0) * 0.14
			"blackout":
				y_pos = -4.2
			"recover":
				var prog: float = clampf(_hazard_elapsed / maxf(_recover_duration, 0.001), 0.0, 1.0)
				y_pos = lerpf(-1.6, 0.0, prog)
		# T1: 常规行驶时列车稳态不动（y=0, pitch=0, roll=0），仅在转向演出或掉崖时变化
		_train_root.position = Vector3(_train_x, y_pos, Z_TRAIN)
		_train_root.rotation = Vector3(pitch_x, _train_yaw, roll_z)
	_update_camera_transform()


func _update_camera_transform() -> void:
	if _camera == null:
		return
	var cam_y: float = perspective_config.camera_height
	var cam_z: float = perspective_config.camera_distance
	_camera.position = Vector3(_cam_x, cam_y, cam_z)
	_camera.rotation_degrees = Vector3(perspective_config.camera_pitch_deg, 0.0, 0.0)


func _update_loops(song_time_sec: float, chart: Chart) -> void:
	var speed: float = get_world_scroll_speed()
	var travel: float = -PerspectiveMathLib.world_z_at(0.0, song_time_sec, speed)
	var ground_period: float = GROUND_TILE_COUNT * GROUND_TILE_LEN
	for i: int in range(_ground_tiles.size()):
		var z: float = Z_NEAR_LOOP - fposmod(i * GROUND_TILE_LEN + travel, ground_period)
		_ground_tiles[i].position = Vector3(0.0, -0.04, z)

	var scenery_period: float = SCENERY_COUNT * SCENERY_STEP
	for i: int in range(_left_scenery.size()):
		var z_l: float = Z_NEAR_LOOP - fposmod(i * SCENERY_STEP + travel, scenery_period)
		var z_r: float = Z_NEAR_LOOP - fposmod((i + 0.5) * SCENERY_STEP + travel, scenery_period)
		_left_scenery[i].position = Vector3(-LANE_SPACING * 2.15, 0.0, z_l)
		_right_scenery[i].position = Vector3(LANE_SPACING * 2.15, 0.0, z_r)
		_fade_scenery(_left_scenery[i], z_l)
		_fade_scenery(_right_scenery[i], z_r)

	var track_period: float = TRACK_UNIT_COUNT * TRACK_UNIT_LEN
	for lane: int in [-1, 0, 1]:
		var lane_units: Array[MeshInstance3D] = _track_units_by_lane[lane]
		var fragments: Array[MeshInstance3D] = _track_fragments_by_lane[lane]
		var fragment_index: int = 0
		var spans: Array[Vector3] = _track_spans(chart, lane, song_time_sec, track_period, speed)
		for i: int in range(lane_units.size()):
			var unit: MeshInstance3D = lane_units[i]
			var offset: float = i * TRACK_UNIT_LEN
			var cycle: float = floorf((offset + travel) / track_period)
			var center: float = Z_NEAR_LOOP - offset + cycle * track_period
			var start: float = center - TRACK_UNIT_LEN * 0.5
			var end: float = center + TRACK_UNIT_LEN * 0.5
			unit.visible = false
			for span: Vector3 in spans:
				if span.x >= end:
					break
				var lo: float = maxf(start, span.x)
				var hi: float = minf(end, span.y)
				if hi <= lo:
					continue
				var piece: MeshInstance3D = unit
				if unit.visible:
					if fragment_index == fragments.size():
						var fragment := MeshInstance3D.new()
						fragment.mesh = unit.mesh
						unit.get_parent().add_child(fragment)
						fragments.append(fragment)
					piece = fragments[fragment_index]
					fragment_index += 1
				piece.position = Vector3(lane * LANE_SPACING, 0.01, (lo + hi) * 0.5 - travel)
				piece.scale.z = (hi - lo) / TRACK_UNIT_LEN
				match Chart.VALID_VISUAL_TRACK_STYLES[int(span.z)]:
					"cliff_gap": piece.material_override = _mat_track_cliff
					"repair_bridge": piece.material_override = _mat_track_repair
					_: piece.material_override = _mat_track_straight
				piece.visible = true
		for i: int in range(fragment_index, fragments.size()):
			fragments[i].visible = false


# Store span endpoints in absolute world space. Pool reuse and camera motion
# cannot shift a painted edge or change the style of a tile in view.
func _track_spans(chart: Chart, lane: int, time: float, period: float, speed: float) -> Array[Vector3]:
	var authored: bool = chart != null and chart.uses_visual_tracks()
	var first: float = time + (Z_NEAR_LOOP - period - TRACK_UNIT_LEN) / speed
	var last: float = time + (Z_NEAR_LOOP + TRACK_UNIT_LEN) / speed
	var cuts: Array[float] = [first, last]
	if chart != null:
		for seg: Chart.TrackSegmentData in chart.segments:
			if seg.end_sec > first and seg.start_sec < last:
				cuts.append(clampf(seg.start_sec, first, last))
				cuts.append(clampf(seg.end_sec, first, last))
		for seg: Chart.VisualTrackSegmentData in chart.visual_tracks:
			if seg.lane == lane and seg.end_sec > first and seg.start_sec < last:
				cuts.append(clampf(seg.start_sec, first, last))
				cuts.append(clampf(seg.end_sec, first, last))
	if authored and lane == 0 and first < 0.0 and last > 0.0:
		cuts.append(0.0)
	cuts.sort()

	var spans: Array[Vector3] = []
	var previous_end: float = -INF
	for i: int in range(cuts.size() - 1):
		if cuts[i + 1] <= cuts[i]:
			continue
		var sample: float = (cuts[i] + cuts[i + 1]) * 0.5
		var style: String = "straight"
		if authored:
			var visual: Chart.VisualTrackSegmentData = chart.get_visual_track_at(sample, lane)
			if visual != null:
				style = visual.style
			elif lane != 0 or sample >= 0.0:
				continue
		elif lane != 0 and lane != _train_lane:
			continue

		# Legacy logical cliff/repair still affects ordinary rails. A special
		# style painted on a specific lane takes precedence on that lane.
		if style == "straight" and chart != null:
			var logic: Chart.TrackSegmentData = chart.get_segment_at(sample)
			if logic != null:
				if logic.track_type == "cliff":
					style = "cliff_gap"
				elif logic.track_type == "repair":
					style = "repair_bridge"
		var style_index: int = maxi(0, Chart.VALID_VISUAL_TRACK_STYLES.find(style))
		var lo: float = cuts[i] * speed
		var hi: float = cuts[i + 1] * speed
		if not spans.is_empty() and previous_end == cuts[i] and spans[-1].z == style_index:
			spans[-1].y = hi
		else:
			spans.append(Vector3(lo, hi, style_index))
		previous_end = cuts[i + 1]
	return spans


func _world_edge_alpha(z: float) -> float:
	return smoothstep(Z_FAR_LIMIT, Z_FAR_LIMIT + SCENERY_FADE_LENGTH, z) \
		* (1.0 - smoothstep(Z_NEAR_LOOP - NEAR_FADE_LENGTH, Z_NEAR_LOOP, z))


func _fade_scenery(scenery: Node3D, z: float) -> void:
	var alpha: float = _world_edge_alpha(z)
	scenery.visible = alpha > 0.0
	for sprite: Sprite3D in scenery.get_children():
		sprite.modulate.a = alpha * (1.0 if sprite.get_index() == 0 else 0.55)


func _sync_node_props(song_time_sec: float, chart: Chart, resolved_nodes: Dictionary) -> void:
	for sp: Sprite3D in _node_prop_pool.values():
		sp.visible = false
	if chart == null:
		return

	var speed_z: float = get_world_scroll_speed()
	var p_scale: float = perspective_config.prop_scale

	for node: Chart.ChartNodeData in chart.nodes:
		if node == null:
			continue
		# T2: 严禁黄色栏子在行进途中出现
		if Chart.is_startup_gate_part(node.part_id):
			continue
		if resolved_nodes.has(node.id) and (resolved_nodes[node.id] != "hit" or song_time_sec > node.time_sec):
			continue
		var z: float = Z_TRAIN + PerspectiveMathLib.world_z_at(node.time_sec, song_time_sec, speed_z)
		var alpha: float = _world_edge_alpha(z)
		if alpha <= 0.0:
			continue
		var tex: Texture2D = _prop_textures.get(node.part_id)
		if tex == null:
			tex = _prop_textures.get("cyan_arch")
		if tex == null:
			continue

		var sp: Sprite3D = _node_prop_pool.get(node.id) as Sprite3D
		if sp == null:
			sp = Sprite3D.new()
			sp.name = "NodeProp_%s" % node.id
			sp.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			sp.transparent = true
			sp.shaded = false
			_props_root.add_child(sp)
			_node_prop_pool[node.id] = sp
		sp.texture = tex
		var lane_hint: int = compute_expected_lane_at(chart, node.time_sec - 0.001)
		var target_lane: int = clampi(lane_hint + (-1 if node.direction == "left" else 1), -1, 1)
		var is_arch: bool = tex == _prop_textures.get("cyan_arch")
		sp.pixel_size = 0.0085 if is_arch else 0.011
		var prop_x: float = lerpf(float(lane_hint), float(target_lane), 0.5) * LANE_SPACING
		if is_arch:
			# Center the opening on the incoming rails and plant its feet on the bed.
			prop_x = float(lane_hint) * LANE_SPACING
		var prop_y: float = 1.06 if is_arch else 1.35
		sp.position = Vector3(prop_x, prop_y * p_scale, z)
		sp.scale = Vector3.ONE * p_scale
		sp.modulate.a = alpha
		sp.visible = true


func _sync_track_props(song_time_sec: float, chart: Chart, resolved_props: Dictionary) -> void:
	for sp: Sprite3D in _track_prop_pool.values():
		sp.visible = false
	if chart == null:
		return

	var speed_z: float = get_world_scroll_speed()
	var p_scale: float = perspective_config.prop_scale

	for prop: Chart.TrackPropData in chart.track_props:
		if prop == null:
			continue
		# 已撞击的部件立刻消失，未撞击的继续随轨道向远方退行缩小
		if resolved_props.get(prop.id, "") == "hit":
			continue
		var z: float = Z_TRAIN + PerspectiveMathLib.world_z_at(prop.time_sec, song_time_sec, speed_z)
		var alpha: float = _world_edge_alpha(z)
		if alpha <= 0.0:
			continue
		var tex: Texture2D = _track_prop_textures.get(prop.prop_type)
		if tex == null:
			continue
		var sp: Sprite3D = _track_prop_pool.get(prop.id) as Sprite3D
		if sp == null:
			sp = Sprite3D.new()
			sp.name = "TrackProp_%s" % prop.id
			sp.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			sp.transparent = true
			sp.shaded = false
			sp.pixel_size = 0.0075
			_track_props_root.add_child(sp)
			_track_prop_pool[prop.id] = sp
		sp.texture = tex
		var y_off: float = 0.85 if prop.prop_type == "weed" else 1.45
		sp.position = Vector3(float(prop.lane) * LANE_SPACING, y_off * p_scale, z)
		sp.scale = Vector3.ONE * p_scale
		sp.modulate.a = alpha
		sp.visible = true


func _hide_all_props() -> void:
	for sp: Sprite3D in _node_prop_pool.values():
		sp.visible = false
	for sp: Sprite3D in _track_prop_pool.values():
		sp.visible = false


func _build_environment_and_lights() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.045, 0.082, 0.125, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.72, 0.85, 1.0)
	env.ambient_light_energy = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color(0.045, 0.085, 0.135, 1.0)
	env.fog_density = 0.022

	var world_env := WorldEnvironment.new()
	world_env.name = "TunnelEnvironment"
	world_env.environment = env
	add_child(world_env)

	var dir_light := DirectionalLight3D.new()
	dir_light.name = "TunnelLight"
	dir_light.rotation_degrees = Vector3(-48.0, 22.0, 0.0)
	dir_light.light_energy = 1.05
	dir_light.light_color = Color(0.84, 0.94, 1.0)
	add_child(dir_light)


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "StageCamera3D"
	_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.near = 0.2
	_camera.far = 110.0
	_camera.current = true
	add_child(_camera)


func _build_ground_loop() -> void:
	var ground_root := Node3D.new()
	ground_root.name = "GroundLoop3D"
	add_child(ground_root)

	var ground_tex: Texture2D = _load_tex(BG_PATH + "bg_ground_tile_3d.png", true)
	if ground_tex == null:
		ground_tex = _load_tex(BG_PATH + "bg_ground_base.png", true)
	_mat_ground = StandardMaterial3D.new()
	_mat_ground.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_ground.albedo_texture = ground_tex
	_mat_ground.texture_repeat = true
	_mat_ground.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_ground.albedo_color = Color(0.85, 0.90, 0.95, 1.0)
	_mat_ground.uv1_scale = Vector3(3.0, 1.0, 1.0)

	var plane_mesh := PlaneMesh.new()
	plane_mesh.size = Vector2(44.0, GROUND_TILE_LEN)

	for i: int in range(GROUND_TILE_COUNT):
		var tile := MeshInstance3D.new()
		tile.name = "GroundTile_%02d" % i
		tile.mesh = plane_mesh
		tile.material_override = _mat_ground
		ground_root.add_child(tile)
		_ground_tiles.append(tile)


func _build_tracks_loop() -> void:
	var tracks_root := Node3D.new()
	tracks_root.name = "TracksLoop3D"
	add_child(tracks_root)

	var straight_tex: Texture2D = _load_tex(TRACK_PATH + "track_unit_straight.png", true)
	var cliff_tex: Texture2D = _load_tex(TRACK_PATH + "track_unit_cliff.png", true)

	_mat_track_straight = StandardMaterial3D.new()
	_mat_track_straight.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_track_straight.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_mat_track_straight.alpha_scissor_threshold = 0.35
	_mat_track_straight.albedo_texture = straight_tex
	_mat_track_straight.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	_mat_track_cliff = StandardMaterial3D.new()
	_mat_track_cliff.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_track_cliff.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_mat_track_cliff.alpha_scissor_threshold = 0.35
	_mat_track_cliff.albedo_texture = cliff_tex if cliff_tex != null else straight_tex
	_mat_track_cliff.texture_repeat = true
	_mat_track_cliff.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	_mat_track_repair = StandardMaterial3D.new()
	_mat_track_repair.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_track_repair.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_mat_track_repair.alpha_scissor_threshold = 0.35
	_mat_track_repair.albedo_texture = straight_tex
	_mat_track_repair.albedo_color = Color(0.62, 1.0, 0.90, 1.0)
	_mat_track_repair.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	var track_plane := PlaneMesh.new()
	track_plane.size = Vector2(2.35, TRACK_UNIT_LEN)

	for lane: int in [-1, 0, 1]:
		var units: Array[MeshInstance3D] = []
		for i: int in range(TRACK_UNIT_COUNT):
			var unit := MeshInstance3D.new()
			unit.name = "TrackLane%d_Unit_%02d" % [lane + 1, i]
			unit.mesh = track_plane
			unit.material_override = _mat_track_straight
			tracks_root.add_child(unit)
			units.append(unit)
		_track_units_by_lane[lane] = units
		var fragments: Array[MeshInstance3D] = []
		_track_fragments_by_lane[lane] = fragments


func _build_side_scenery_loop() -> void:
	var scenery_root := Node3D.new()
	scenery_root.name = "SideSceneryLoop3D"
	add_child(scenery_root)

	var left_pillar_tex: Texture2D = _load_tex(BG_PATH + "bg_side_pillar_left.png", true)
	var right_pillar_tex: Texture2D = _load_tex(BG_PATH + "bg_side_pillar_right.png", true)
	var left_slope_tex: Texture2D = _load_tex(BG_PATH + "bg_left_slope_tile.png", true)
	var right_wall_tex: Texture2D = _load_tex(BG_PATH + "bg_right_wall_tile.png", true)

	for i: int in range(SCENERY_COUNT):
		var l_node := Node3D.new()
		l_node.name = "LeftScenery_%02d" % i
		var l_pillar := Sprite3D.new()
		l_pillar.texture = left_pillar_tex if left_pillar_tex != null else left_slope_tex
		l_pillar.transparent = true
		l_pillar.shaded = false
		l_pillar.pixel_size = 0.0135
		l_pillar.position = Vector3(0.0, 3.2, 0.0)
		l_node.add_child(l_pillar)
		if left_slope_tex != null and i % 2 == 0:
			var l_fog := Sprite3D.new()
			l_fog.texture = left_slope_tex
			l_fog.transparent = true
			l_fog.shaded = false
			l_fog.modulate = Color(0.85, 0.94, 1.0, 0.55)
			l_fog.pixel_size = 0.016
			l_fog.position = Vector3(-1.4, 2.2, 0.2)
			l_node.add_child(l_fog)
		scenery_root.add_child(l_node)
		_left_scenery.append(l_node)

		var r_node := Node3D.new()
		r_node.name = "RightScenery_%02d" % i
		var r_pillar := Sprite3D.new()
		r_pillar.texture = right_pillar_tex if right_pillar_tex != null else right_wall_tex
		r_pillar.transparent = true
		r_pillar.shaded = false
		r_pillar.pixel_size = 0.0135
		r_pillar.position = Vector3(0.0, 3.2, 0.0)
		r_node.add_child(r_pillar)
		if right_wall_tex != null and i % 2 == 1:
			var r_wall := Sprite3D.new()
			r_wall.texture = right_wall_tex
			r_wall.transparent = true
			r_wall.shaded = false
			r_wall.modulate = Color(0.85, 0.94, 1.0, 0.55)
			r_wall.pixel_size = 0.016
			r_wall.position = Vector3(1.4, 2.2, 0.2)
			r_node.add_child(r_wall)
		scenery_root.add_child(r_node)
		_right_scenery.append(r_node)


func _build_multipart_train() -> void:
	_train_root = Node3D.new()
	_train_root.name = "Train3D"
	add_child(_train_root)

	var front: Texture2D = _rectify_panel(_load_tex(TRAIN_PATH + "train_front_face.png", true),
		Vector2(24, 4), Vector2(89, 10), Vector2(87, 153), Vector2(15, 145), Vector2i(112, 112))
	var roof: Texture2D = _rectify_panel(_load_tex(TRAIN_PATH + "train_roof_body.png", true),
		Vector2(160, 9), Vector2(216, 9), Vector2(65, 166), Vector2(18, 151), Vector2i(112, 224))
	var right: Texture2D = _rectify_panel(_load_tex(TRAIN_PATH + "train_side_right.png", true),
		Vector2(21, 138), Vector2(122, 13), Vector2(123, 96), Vector2(23, 248), Vector2i(224, 112))
	# The left cutout supplies a narrow section beside the cab. The long
	# carriage panels use the matching window pattern from the other flank.
	var left_cab: Texture2D = _rectify_panel(_load_tex(TRAIN_PATH + "train_side_left.png", true),
		Vector2(117, 44), Vector2(99, 64), Vector2(99, 165), Vector2(117, 136), Vector2i(40, 112))
	var left_body: Texture2D = _flip_texture_h(right)
	var connector_source: Texture2D = _load_tex(TRAIN_PATH + "train_connector.png", true)
	var connector_face: Texture2D = _rectify_panel(connector_source,
		Vector2(17, 22), Vector2(84, 22), Vector2(83, 104), Vector2(14, 102), Vector2i(80, 88))
	var connector_flank: Texture2D = _rectify_panel(connector_source,
		Vector2(96, 23), Vector2(89, 25), Vector2(90, 103), Vector2(97, 92), Vector2i(40, 88))
	var connector_roof: Texture2D = _rectify_panel(connector_source,
		Vector2(24, 9), Vector2(90, 9), Vector2(83, 20), Vector2(16, 20), Vector2i(80, 40))

	const WIDTH: float = 1.92
	const HEIGHT: float = 1.72
	const HEAD_LEN: float = 4.20
	const CAB_SIDE_LEN: float = 0.82
	const TAIL_LEN: float = 5.40
	const CONNECTION_LEN: float = 0.72
	const PANEL_OFFSET: float = 0.012
	var body_y: float = HEIGHT * 0.5 + 0.18
	var roof_y: float = body_y + HEIGHT * 0.5 + PANEL_OFFSET
	var side_x: float = WIDTH * 0.5 + PANEL_OFFSET
	var head_z: float = -HEAD_LEN * 0.5
	var connector_z: float = -HEAD_LEN - CONNECTION_LEN * 0.5
	var tail_z: float = -HEAD_LEN - CONNECTION_LEN - TAIL_LEN * 0.5
	var chassis_color := Color(0.18, 0.24, 0.28)
	var bogie_color := Color(0.08, 0.11, 0.14)

	_add_train_box("HeadChassis", Vector3(WIDTH, HEIGHT, HEAD_LEN), Vector3(0.0, body_y, head_z), chassis_color)
	_add_train_box("HeadBogie", Vector3(WIDTH * 0.80, 0.24, HEAD_LEN * 0.88), Vector3(0.0, 0.12, head_z), bogie_color)
	_add_train_panel("TrainFrontFacePanel", Vector2(WIDTH, HEIGHT), Vector3(0.0, body_y, PANEL_OFFSET),
		Vector3.ZERO, front)
	_add_train_panel("TrainRoofPanel", Vector2(WIDTH, HEAD_LEN), Vector3(0.0, roof_y, head_z),
		Vector3(-90.0, 0.0, 0.0), roof)
	_add_train_panel("TrainSideRightPanel", Vector2(HEAD_LEN, HEIGHT), Vector3(side_x, body_y, head_z),
		Vector3(0.0, 90.0, 0.0), right)
	_add_train_panel("TrainSideLeftCabPanel", Vector2(CAB_SIDE_LEN, HEIGHT),
		Vector3(-side_x, body_y, -CAB_SIDE_LEN * 0.5), Vector3(0.0, -90.0, 0.0), left_cab)
	_add_train_panel("TrainSideLeftPanel", Vector2(HEAD_LEN - CAB_SIDE_LEN, HEIGHT),
		Vector3(-side_x, body_y, head_z - CAB_SIDE_LEN * 0.5), Vector3(0.0, -90.0, 0.0), left_body)

	var connection := Vector3(WIDTH * 0.81, HEIGHT * 0.84, CONNECTION_LEN)
	_add_train_box("TrainConnectorBlock", connection, Vector3(0.0, body_y, connector_z), chassis_color)
	_add_train_panel("ConnectorRoof", Vector2(connection.x, connection.z),
		Vector3(0.0, body_y + connection.y * 0.5 + PANEL_OFFSET, connector_z), Vector3(-90.0, 0.0, 0.0), connector_roof)
	for side: float in [-1.0, 1.0]:
		_add_train_panel("ConnectorLeft" if side < 0.0 else "ConnectorRight", Vector2(connection.z, connection.y),
			Vector3(side * (connection.x * 0.5 + PANEL_OFFSET), body_y, connector_z),
			Vector3(0.0, side * 90.0, 0.0), connector_flank)

	_add_train_box("TailCarChassis", Vector3(WIDTH, HEIGHT, TAIL_LEN), Vector3(0.0, body_y, tail_z), chassis_color)
	_add_train_box("TailBogie", Vector3(WIDTH * 0.80, 0.24, TAIL_LEN * 0.88), Vector3(0.0, 0.12, tail_z), bogie_color)
	_add_train_panel("TailFrontPanel", Vector2(WIDTH, HEIGHT), Vector3(0.0, body_y, tail_z + TAIL_LEN * 0.5 + PANEL_OFFSET),
		Vector3.ZERO, connector_face)
	_add_train_panel("TailRoofPanel", Vector2(WIDTH, TAIL_LEN), Vector3(0.0, roof_y, tail_z),
		Vector3(-90.0, 0.0, 0.0), roof)
	_add_train_panel("TailSideRightPanel", Vector2(TAIL_LEN, HEIGHT), Vector3(side_x, body_y, tail_z),
		Vector3(0.0, 90.0, 0.0), right)
	_add_train_panel("TailSideLeftPanel", Vector2(TAIL_LEN, HEIGHT), Vector3(-side_x, body_y, tail_z),
		Vector3(0.0, -90.0, 0.0), left_body)
	_add_train_panel("TailRearPanel", Vector2(WIDTH, HEIGHT), Vector3(0.0, body_y, tail_z - TAIL_LEN * 0.5 - PANEL_OFFSET),
		Vector3(0.0, 180.0, 0.0), connector_face)


func _add_train_box(box_name: String, size: Vector3, pos: Vector3, color: Color) -> void:
	var body := MeshInstance3D.new()
	body.name = box_name
	var box := BoxMesh.new()
	box.size = size
	body.mesh = box
	body.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	body.material_override = mat
	_train_root.add_child(body)


func _add_train_panel(panel_name: String, quad_size: Vector2, pos: Vector3, rot_deg: Vector3, tex: Texture2D) -> void:
	var panel := MeshInstance3D.new()
	panel.name = panel_name
	var quad := QuadMesh.new()
	quad.size = quad_size
	panel.mesh = quad
	panel.position = pos
	panel.rotation_degrees = rot_deg
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.32
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.texture_repeat = false
	panel.material_override = mat
	_train_root.add_child(panel)
	_train_head_mesh_count += 1


func _build_startup_yellow_gate() -> void:
	# T2: 开场黄色发车闸门（横跨前景轨道，点击红色启动按钮后抬杆打开，完全打开后才开始行驶与计时）
	_startup_gate_root = Node3D.new()
	_startup_gate_root.name = "StartupYellowGate3D"
	add_child(_startup_gate_root)

	const BEAM_WIDTH: float = 2.70
	var barrier_tex: Texture2D = _load_tex(PROP_PATH + "prop_yellow_barrier.png", true)
	if barrier_tex == null:
		return
	var source: Image = barrier_tex.get_image()
	var beam_bounds: Rect2i = source.get_used_rect()
	if beam_bounds.has_area():
		barrier_tex = ImageTexture.create_from_image(source.get_region(beam_bounds))

	_startup_gate_arm = Node3D.new()
	_startup_gate_arm.name = "GateArmPivot"
	_startup_gate_arm.position = Vector3(-BEAM_WIDTH * 0.5, 1.18, 0.0)
	_startup_gate_root.add_child(_startup_gate_arm)

	var arm_mesh := MeshInstance3D.new()
	arm_mesh.name = "YellowBarrierBeam"
	var quad := QuadMesh.new()
	quad.size = Vector2(BEAM_WIDTH, BEAM_WIDTH * barrier_tex.get_height() / barrier_tex.get_width())
	arm_mesh.mesh = quad
	arm_mesh.position = Vector3(BEAM_WIDTH * 0.5, 0.0, 0.0)
	var arm_mat := StandardMaterial3D.new()
	arm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	arm_mat.albedo_texture = barrier_tex
	arm_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	arm_mesh.material_override = arm_mat
	_startup_gate_arm.add_child(arm_mesh)


func _build_prop_layers() -> void:
	_props_root = Node3D.new()
	_props_root.name = "NodeProps3D"
	add_child(_props_root)

	_track_props_root = Node3D.new()
	_track_props_root.name = "TrackProps3D"
	add_child(_track_props_root)

	# 仅允许道中元件（不含 yellow_barrier）
	for part_id: String in ["cyan_arch", "track_junction"]:
		var tex: Texture2D = _load_tex(PROP_PATH + "prop_" + part_id + ".png", true)
		_prop_textures[part_id] = tex
		_prop_textures["prop_" + part_id] = tex

	# T10 轨道部件贴图（杂草 / 蝙蝠）
	for prop_type: String in Chart.VALID_TRACK_PROP_TYPES:
		var p_tex: Texture2D = _load_tex(PROP_PATH + "prop_" + prop_type + ".png", true)
		_track_prop_textures[prop_type] = p_tex


func _load_tex(res_path: String, prefer_source: bool = false) -> Texture2D:
	if loaded_textures.has(res_path):
		return loaded_textures[res_path]
	var tex: Texture2D = null
	var source_path: String = ProjectSettings.globalize_path(res_path)
	if prefer_source and FileAccess.file_exists(source_path):
		var img: Image = Image.load_from_file(source_path)
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	if tex == null:
		tex = AssetProviderLib.load_texture(res_path)
	if tex != null:
		loaded_textures[res_path] = tex
	return tex


# Source corners are specified in pixels in the order of the target quad's UVs.
static func _rectify_panel(
	tex: Texture2D, top_left: Vector2, top_right: Vector2, bottom_right: Vector2,
	bottom_left: Vector2, size: Vector2i
) -> Texture2D:
	if tex == null:
		return null
	var src: Image = tex.get_image()
	if src.is_compressed():
		src.decompress()
	var dst: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y: int in range(size.y):
		var v: float = float(y) / (size.y - 1)
		var left: Vector2 = top_left.lerp(bottom_left, v)
		var right: Vector2 = top_right.lerp(bottom_right, v)
		for x: int in range(size.x):
			var sample: Vector2i = Vector2i(left.lerp(right, float(x) / (size.x - 1)).round())
			dst.set_pixel(x, y, src.get_pixelv(sample))
	dst.fix_alpha_edges()
	dst.generate_mipmaps()
	return ImageTexture.create_from_image(dst)


static func _flip_texture_h(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var image: Image = tex.get_image()
	image.flip_x()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

extends SubViewportContainer

const ArtB1 = preload("res://scripts/level1/b1_art.gd")
const Sequence = preload("res://scripts/data/rail_sequence.gd")
const RenderQuality = preload("res://scripts/core/render_quality.gd")
const SWITCH_FX_SHADER = preload("res://scripts/level1/rail_switch_fx.gdshader")
const UI_FONT: Font = preload("res://assets/fonts/KeinanMaruPopJP.ttf")
const RADIUS := 8.0
const SWITCH_FX_DURATION := 1.0
const CLIFF_SINK_DEPTH := 3.8
const DECK_LIFT_SPEED := 2.8
const MIRROR_DOOR_FX_DURATION := 0.85
const MAX_ROSE_STAINS := 48
const SIDE_GRASS_BASE_X := 10.4
const SIDE_GRASS_ROW_STEP := 1.75
const SIDE_GRASS_SPACING := 3.1

var _view: SubViewport
var _world: Node3D
var _camera: Camera3D
var _train: Node3D
var _mirror_train_root: Node3D
var _mirror_suspension := Node3D.new()
var _rails: Node3D
var _props: Node3D
var _roses: Node3D
var _fx_layer: Node3D
var _monorail_root: Node3D
var _rose_stain_root: Node3D
var _rose_nodes: Dictionary = {}
var _roadside_roses: Array[Node3D] = []
var _roses_signature: String = ""
var _rose_bloom_tex: Texture2D
var _rose_thorn_tex: Texture2D
var _rose_garland_tex: Texture2D
var _rose_stain_textures: Array[Texture2D] = []
var _rose_stain_shader: Shader
var _rose_stain_count := 0
var _gap_meshes: Dictionary = {}
var _deck_meshes: Dictionary = {}
var _waiting_cliff_meshes: Dictionary = {}
var _gap_lift_progress: Dictionary = {}
var _gap_sections: Dictionary = {}
var _free_lane := 0
var _choices := {}
var floors: Array[Node3D] = []
var verge := ShaderMaterial.new()
var gravel: ShaderMaterial
var suspension := Node3D.new()
var chunks := {}
var last_block := -99999
const BLOCK := 32.0

var _gravel := StandardMaterial3D.new()
var _buried_rail := StandardMaterial3D.new()
var _cliff_wall_mat := StandardMaterial3D.new()
var _cliff_strata_mat := StandardMaterial3D.new()
var _cliff_abyss_mat := StandardMaterial3D.new()
var _ceiling_slab_mat := StandardMaterial3D.new()
var _ceiling_beam_mat := StandardMaterial3D.new()
var _ceiling_pillar_mat := StandardMaterial3D.new()
var _standing_grass_textures: Array[Texture2D] = []
var _rail_ink_mat: StandardMaterial3D
var _section_bands: Array[Dictionary] = []
var _broken_meshes: Dictionary = {}
var _prop_nodes: Dictionary = {}
var _prop_gaps: Dictionary = {}
var _prop_base_y: Dictionary = {}
var _prop_decorative: Dictionary = {}
var _chart_rose_prop_ids: Dictionary = {}
var _chart_roses_visible := true
var _prop_visibility: Dictionary = {}
var _mirror_door_nodes: Dictionary = {}
var _mirror_door_fx: Dictionary = {}
var _cat_nodes: Dictionary = {}
var _cat_states: Dictionary = {}
var _cat_idle_frames: Array[Texture2D] = []
var _cat_flee_frames: Array[Texture2D] = []
var _fx_particles: Array[Dictionary] = []
var _passenger_fx_list: Array[Dictionary] = []
var _station_nodes: Dictionary = {}
var _station_light_mats: Dictionary = {}
var _dynamic_station_nodes: Dictionary = {}
var _dynamic_station_light_mats: Dictionary = {}
var _dirty := true
var _source: RefCounted
var _geometry_hash := -1
var _gate: Node3D
var map_sections: Array[Dictionary] = []
var map_gaps: Dictionary = {}
var map_position := Vector3.ZERO
var _speed := Sequence.SPEED
var fall_depth := 0.0
var fall_anchor := Vector3(INF, INF, INF)
var _lateral := 0.0
var _last_time := -1.0
var _rail_material := StandardMaterial3D.new()
var _sleeper_material := StandardMaterial3D.new()
var _bridge_material := StandardMaterial3D.new()
var _train_face_shader: Shader
var _entity_train_mats: Array[ShaderMaterial] = []
var _mirror_train_mats: Array[ShaderMaterial] = []
var _entity_glow_shell: MeshInstance3D
var _mirror_glow_shell: MeshInstance3D
var _entity_glow_mat: StandardMaterial3D
var _mirror_glow_mat: StandardMaterial3D
var _collision_flash_mesh: MeshInstance3D
var _collision_flash_mat: StandardMaterial3D
var _blackout_overlay: ColorRect
var _mirror_state: Dictionary = {
	"active": false,
	"center_lane": 0.0,
	"entity_lane": 0.0,
	"mirror_lane": 0.0,
	"makeup_glow": false,
	"merging": false,
	"merge_progress": 0.0,
	"surviving_is_mirror": false,
	"colliding": false,
	"collision_phase": 0.0,
}
var _camera_follow_x := 0.0
var _camera_follow_initialized := false
var _monorail_enabled := false
var _monorail_state: Dictionary = {}
var _monorail_beam: MeshInstance3D
var _monorail_stations_container: Node3D
var _passenger_tex: ImageTexture
var _passenger_groups: Array = []
var _passenger_assets_loaded := false
static var _b2_tex_cache: Dictionary = {}
static var _grass_material_cache: Dictionary = {}
static var _grass_quad_meshes: Dictionary = {}
var _switch_fx_root: Node3D
var _switch_orig_mesh: MeshInstance3D
var _switch_target_mesh: MeshInstance3D
var _switch_bridge_mesh: MeshInstance3D
var _switch_traj_mesh: MeshInstance3D
var _switch_start_joint: MeshInstance3D
var _switch_end_joint: MeshInstance3D
var _switch_fx_mats: Array[ShaderMaterial] = []
var _joint_mat_start: StandardMaterial3D
var _joint_mat_end: StandardMaterial3D
var _switch_fx_active := false
var _switch_fx_start_time := 0.0
var _switch_fx_duration := SWITCH_FX_DURATION
var _switch_fx_bridge_start := 0.0
var _switch_fx_bridge_end := 0.0
var _switch_fx_free_transition := false
var _switch_fx_x0 := 0.0
var _switch_fx_x1 := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group(RenderQuality.SUBVIEWPORT_GROUP)
	size = Vector2(1323, 959)
	stretch = true
	RenderQuality.ensure_loaded()
	set_render_scale(RenderQuality.get_render_scale())
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	_world = Node3D.new()
	_view.add_child(_world)
	_camera = Camera3D.new()
	_camera.current = true
	_camera.far = 160.0
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_world.add_child(_camera)
	_rails = Node3D.new()
	_world.add_child(_rails)
	_props = Node3D.new()
	_world.add_child(_props)
	_roses = Node3D.new()
	_world.add_child(_roses)
	_fx_layer = Node3D.new()
	_fx_layer.name = "StageFxLayer"
	_world.add_child(_fx_layer)
	_monorail_root = Node3D.new()
	_monorail_root.name = "MonorailRoot"
	_monorail_root.visible = false
	_world.add_child(_monorail_root)
	_rail_material.albedo_color = Color("#597380")
	_rail_material.metallic = 0.52
	_rail_material.roughness = 0.4
	_sleeper_material.albedo_color = Color("#393831")
	_rail_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sleeper_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_gravel.albedo_texture = load("res://assets/paint/ground.png")
	_gravel.albedo_color = Color("#a39a80")
	_gravel.roughness = 1.0
	_buried_rail.albedo_color = Color("#3a3830")
	_buried_rail.roughness = 1.0
	_buried_rail.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bridge_material.albedo_color = Color("#72b29c")
	_bridge_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cliff_wall_mat.albedo_texture = load("res://assets/paint/A14.png")
	_cliff_wall_mat.albedo_color = Color("#6e5347")
	_cliff_wall_mat.roughness = 0.95
	_cliff_wall_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cliff_strata_mat.albedo_color = Color("#4a332a")
	_cliff_strata_mat.roughness = 1.0
	_cliff_strata_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cliff_abyss_mat.albedo_color = Color("#060912")
	_cliff_abyss_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cliff_abyss_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ceiling_slab_mat.albedo_color = Color("#131c29")
	_ceiling_slab_mat.roughness = 0.96
	_ceiling_slab_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ceiling_beam_mat.albedo_color = Color("#1d2a3a")
	_ceiling_beam_mat.roughness = 0.86
	_ceiling_beam_mat.metallic = 0.12
	_ceiling_pillar_mat.albedo_color = Color("#192433")
	_ceiling_pillar_mat.roughness = 0.92
	_init_stage_shaders()
	var ambient := WorldEnvironment.new()
	ambient.environment = Environment.new()
	ambient.environment.background_mode = Environment.BG_COLOR
	ambient.environment.background_color = Color("#090d19")
	ambient.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambient.environment.ambient_light_color = Color("#c6edff")
	ambient.environment.ambient_light_energy = 0.85
	ambient.environment.fog_enabled = true
	ambient.environment.fog_light_color = Color("#0c1422")
	ambient.environment.fog_density = 0.007
	ambient.environment.fog_sky_affect = 0.0
	_world.add_child(ambient)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-60, -22, 0)
	light.light_color = Color("#91d6ec")
	light.light_energy = 0.65
	_world.add_child(light)
	_build_train()
	_build_mirror_train()
	_build_gate()
	_build_switch_fx()
	_build_monorail_stage()
	_blackout_overlay = ColorRect.new()
	_blackout_overlay.name = "MirrorCollisionBlackout"
	_blackout_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blackout_overlay.color = Color(0.0, 0.0, 0.0, 0.0)
	_blackout_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blackout_overlay.visible = false
	add_child(_blackout_overlay)


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	_update_mirror_door_fx(delta)
	_update_cats(delta)
	_update_fx_particles(delta)
	_update_passenger_fx(delta)


func _init_stage_shaders() -> void:
	# Rail-only ink material. No separate underlay mesh is generated.
	_rail_ink_mat = ink("rail")
	_rail_ink_mat.albedo_color = Color(0.95, 0.89, 0.86, 1.0)

	# 列车材质 Shader（支持半透明镜像与从前往后渐隐，不附加任何建模光效）
	_train_face_shader = Shader.new()
	_train_face_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_prepass_alpha;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float alpha_scale = 1.0;
uniform float front_fade = 0.0;
uniform vec4 fade_uv_map = vec4(0.0, 0.0, 0.0, 0.0);
uniform float cyan_glow = 0.0;
uniform float flash_white = 0.0;
void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a < 0.16) {
		discard;
	}
	float car_z = clamp(UV.x * fade_uv_map.x + UV.y * fade_uv_map.y + fade_uv_map.z, 0.0, 1.0);
	float wipe = 1.0;
	if (front_fade > 0.001) {
		wipe = smoothstep(front_fade - 0.16, front_fade + 0.05, car_z);
	}
	vec3 col = c.rgb * tint.rgb;
	ALBEDO = col;
	ALPHA = clamp(c.a * tint.a * alpha_scale * wipe, 0.0, 1.0);
}
"""

	# 玫瑰车头下侧线性加深痕迹叠加 Shader（Multiply，透明处纯白无黑框）
	_rose_stain_shader = Shader.new()
	_rose_stain_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mul, cull_disabled, depth_draw_never;
uniform sampler2D stain_tex : source_color, filter_linear_mipmap;
uniform float strength = 0.88;
void fragment() {
	vec4 s = texture(stain_tex, UV);
	ALBEDO = mix(vec3(1.0), s.rgb, clamp(s.a * strength, 0.0, 1.0));
}
"""


func set_rendering(active: bool) -> void:
	visible = active
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	set_process(active)


func set_render_scale(scale: int) -> void:
	stretch_shrink = clampi(scale, 1, 3)


func set_free_lane(lane: int) -> void:
	_free_lane = lane


func set_track_prop_offset(prop_id: String, offset_x: float) -> void:
	var prop: Node3D = _prop_nodes.get(prop_id)
	if is_instance_valid(prop):
		prop.position.x = offset_x
		if prop.has_meta("offset_x"):
			prop.set_meta("offset_x", offset_x)


func set_chart_roses_visible(enabled: bool) -> void:
	_chart_roses_visible = enabled
	for prop_id: Variant in _chart_rose_prop_ids:
		var prop: Node3D = _prop_nodes.get(prop_id)
		if is_instance_valid(prop):
			prop.visible = enabled and bool(_prop_visibility.get(prop_id, false))


func invalidate() -> void:
	_dirty = true


func reset_motion() -> void:
	_last_time = -1.0
	_camera_follow_initialized = false
	clear_turn_prediction()


func sync(chart: RefCounted, time: float, decisions: Dictionary, contacts: Dictionary, preview: bool, preview_lane: int, override_pose: Vector3, perspective: RefCounted, override_pan: Vector2) -> void:
	var sequence: RefCounted = chart.rail_sequence
	_speed = sequence.speed_mps
	if _dirty or _source != sequence:
		var parts: Array = []
		for prop: RefCounted in chart.track_props:
			parts.append([prop.id, prop.time_sec, prop.lane, prop.prop_type, prop.rail_section, prop.ext])
		for cue: RefCounted in chart.nodes:
			parts.append([cue.id, cue.time_sec, cue.direction, cue.part_id])
		for track: RefCounted in chart.visual_tracks:
			parts.append([track.start_sec, track.end_sec, track.lane, track.style])
		var signature: int = hash([sequence.sections, sequence.events, sequence.modes, sequence.grass_ranges, sequence.map_authored, _speed, parts, chart.get_effective_duration_sec()])
		if _source != sequence or signature != _geometry_hash:
			_rebuild(chart)
			_geometry_hash = signature
		_dirty = false
	var pose: Vector3 = sequence.camera_pose(time)
	if sequence.cameras.is_empty() and perspective != null:
		pose.z = clampf(perspective.camera_fov, 25.0, 95.0)
		pose.y = clampf(22.0 + perspective.camera_pitch_deg * 0.45, 12.0, 62.0)
	if override_pose.is_finite():
		pose = override_pose
	var start_lane := preview_lane if (preview and not sequence.route_authored) or (sequence.sections.is_empty() and not sequence.map_authored) else 9
	var section: Dictionary = sequence.route_section(time, decisions, start_lane)
	var location := Vector3(float(preview_lane if preview else 0) * Sequence.LANE_WIDTH, 0.0, -time * _speed)
	var forward := Vector3.FORWARD
	if not section.is_empty():
		var geometry_time := minf(time, Sequence.section_end(section)) if sequence.route_authored else time
		location = _world_point(section, geometry_time)
		var ahead := _world_point(section, geometry_time + 0.012)
		var behind := _world_point(section, geometry_time - 0.012)
		if not ahead.is_equal_approx(behind):
			forward = (ahead - behind).normalized()
	if _choices != decisions:
		_choices = decisions.duplicate(true)
		for group in chunks.values():
			for item in group:
				item.queue_free()
		chunks.clear()
		last_block = -99999
	var corridor: Dictionary = {} if _monorail_enabled else _get_corridor(sequence, time, decisions)
	var traversing_freely: bool = sequence.mode_at(time) == "free"
	if traversing_freely:
		var lane := (int(corridor.center) if not corridor.is_empty() else (int(section.from) if not section.is_empty() else 0)) if preview else _free_lane
		location.x = float(lane) * Sequence.LANE_WIDTH
	if not traversing_freely and _last_time >= 0.0 and sequence.mode_at(_last_time) == "free":
		_lateral = location.x
		_switch_fx_free_transition = false
	if sequence.sections.is_empty() or traversing_freely:
		if preview or _last_time < 0.0 or time <= 0.0 or time < _last_time:
			_lateral = location.x
			_switch_fx_free_transition = false
		elif _switch_fx_active and _switch_fx_free_transition and time >= _switch_fx_bridge_start:
			var bridge_dur := maxf(0.01, _switch_fx_bridge_end - _switch_fx_bridge_start)
			var u := clampf((time - _switch_fx_bridge_start) / bridge_dur, 0.0, 1.0)
			_lateral = lerpf(_switch_fx_x0, _switch_fx_x1, smoothstep(0.0, 1.0, u))
			var vx := (_switch_fx_x1 - _switch_fx_x0) * (6.0 * u * (1.0 - u)) / bridge_dur
			forward = Vector3(vx, 0.0, -_speed).normalized()
			if u >= 1.0:
				_switch_fx_free_transition = false
				_lateral = location.x
		else:
			var change := location.x - _lateral
			_lateral = move_toward(_lateral, location.x, maxf(0.0, time - _last_time) * 10.0)
			forward = Vector3(clampf(change * 0.23, -0.4, 0.4), 0, -1).normalized()
		location.x = _lateral
		if traversing_freely and not _monorail_enabled and not corridor.is_empty():
			location.x = _corridor_x(corridor, _lateral / Sequence.LANE_WIDTH, time)
			var dx := _corridor_x(corridor, _lateral / Sequence.LANE_WIDTH, time + 0.01) - location.x
			if time >= float(corridor.merge):
				forward = Vector3(dx, 0.0, -0.01 * _speed).normalized()
	var dt := 0.0
	if _last_time >= 0.0 and time >= _last_time:
		dt = clampf(time - _last_time, 0.0, 0.2)
	else:
		_camera_follow_initialized = false
	if preview or time < _switch_fx_start_time - 0.02:
		clear_turn_prediction()
	_last_time = time
	if fall_depth > 0.0 and fall_anchor.is_finite():
		location = fall_anchor
	var mirror_active: bool = bool(_mirror_state.get("active", false)) and not preview
	if mirror_active:
		location.x = float(_mirror_state.get("entity_lane", location.x / Sequence.LANE_WIDTH)) * Sequence.LANE_WIDTH
	var monorail_extra_bank := 0.0
	if _monorail_enabled and not preview:
		var m_pos_z: float = float(_monorail_state.get("offset_z", _monorail_state.get("position", 0.0)))
		var m_pos_x: float = float(_monorail_state.get("offset_x", float(_monorail_state.get("lane", 0.0)) * Sequence.LANE_WIDTH))
		location.x = m_pos_x
		if _monorail_state.has("position") or _monorail_state.has("offset_z"):
			location.z = -m_pos_z * _speed if _monorail_state.has("position_is_time") else -m_pos_z
		monorail_extra_bank = clampf(float(_monorail_state.get("velocity", _monorail_state.get("direction", 0.0))) * 0.045, -0.09, 0.09)
	for floor_piece in floors:
		floor_piece.position.x = roundf(location.x / 8.0)*8.0
	_stream(-location.z)
	_train.position = location
	_train.look_at(location + forward, Vector3.UP)
	map_position = location
	_train.position.y -= fall_depth
	var travel := time*_speed
	var drive := smoothstep(0.0,2.0,travel) if fall_depth<=0.0 else 0.0
	var turn_bank := clampf(forward.x * 0.16, -0.075, 0.075) * drive + monorail_extra_bank
	suspension.position.y = drive*(0.014*sin(travel*3.1)+0.007*sin(travel*5.7))
	suspension.rotation = Vector3(0.003*sin(travel*2.7),0,0.006*sin(travel*1.8+0.3) - turn_bank)*drive
	if fall_depth > 0.0:
		_train.rotate_object_local(Vector3.RIGHT, -minf(0.72, fall_depth * 0.35))
		_train.rotate_object_local(Vector3.FORWARD, minf(0.16, fall_depth * 0.04))
	var focus_x := location.x
	var cam_shake := Vector3.ZERO
	if mirror_active:
		var mirror_cam_result: Dictionary = _update_mirror_visuals(time, dt, location, forward, drive)
		focus_x = float(mirror_cam_result.get("focus_x", location.x))
		cam_shake = mirror_cam_result.get("shake", Vector3.ZERO)
	else:
		_reset_mirror_visuals_inactive()
		_camera_follow_x = location.x
		_camera_follow_initialized = true
	_follow_cars(Vector3(_train.position.x, location.y, location.z), forward)
	var focus := Vector3(focus_x, location.y + 1.04, location.z)
	var active_pose := pose
	var active_radius := RADIUS
	if _monorail_enabled and not preview and not override_pose.is_finite():
		active_pose = Vector3(
			float(_monorail_state.get("camera_yaw", 16.0)),
			float(_monorail_state.get("camera_pitch", 28.0)),
			float(_monorail_state.get("camera_fov", 54.0)))
		active_radius = float(_monorail_state.get("camera_radius", 9.6))
	var yaw := deg_to_rad(active_pose.x)
	var pitch := deg_to_rad(active_pose.y)
	var orbit := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	_camera.position = focus + orbit * active_radius + cam_shake
	_camera.look_at(focus + cam_shake * 0.35, Vector3.UP)
	var pan: Vector2 = override_pan if override_pan.is_finite() else sequence.camera_pan(time)
	_camera.position += _camera.basis.x * pan.x + _camera.basis.y * pan.y
	_camera.fov = active_pose.z
	var lean := clampf(forward.dot(_camera.global_basis.x),-1.0,1.0)
	var shift := Vector2(lean*0.052-pan.x*0.023, (active_pose.y-22.0)*0.0012+pan.y*0.02)
	verge.set_shader_parameter("shift",shift.clamp(Vector2(-0.10,-0.095),Vector2(0.10,0.095)))
	verge.set_shader_parameter("zoom",clampf(tan(deg_to_rad(active_pose.z*0.5))/tan(deg_to_rad(29.0)),0.78,1.18))
	verge.set_shader_parameter("train_x",focus_x)
	if gravel:
		for key in ["train_x","shift","zoom"]: gravel.set_shader_parameter(key,verge.get_shader_parameter(key))
	map_gaps.clear()
	for event_key: Variant in _gap_meshes:
		var gap: Node3D = _gap_meshes[event_key]
		var outcome: String = decisions.get(event_key, "")
		var waiting_cliff: Node3D = _waiting_cliff_meshes.get(event_key)
		var missing: Dictionary = _gap_sections[event_key]
		gap.visible = outcome != "miss"
		if preview:
			gap.position.y = 0.0
			_deck_meshes[event_key].visible = outcome == "hit"
			_deck_meshes[event_key].position = Vector3(location.x, 0.0, 0.0)
			if waiting_cliff != null:
				waiting_cliff.visible = false
			_broken_meshes[event_key].position.x = location.x if absf(location.x) > 24.0 else 0.0
			_broken_meshes[event_key].visible = outcome == "miss"
			if outcome == "miss":
				map_gaps[Sequence.section_id(missing)] = true
		elif outcome == "hit":
			var lift_p: float = float(_gap_lift_progress.get(event_key, 0.0))
			if dt > 0.0:
				lift_p = move_toward(lift_p, 1.0, dt * DECK_LIFT_SPEED)
			elif time >= Sequence.section_end(missing):
				lift_p = 1.0
			else:
				lift_p = move_toward(lift_p, 1.0, 0.08)
			_gap_lift_progress[event_key] = lift_p
			var eased := 1.0 - pow(1.0 - lift_p, 3.0)
			var lift_y := lerpf(-CLIFF_SINK_DEPTH, 0.0, eased)
			gap.position.y = lift_y
			_deck_meshes[event_key].visible = true
			_deck_meshes[event_key].position = Vector3(location.x, lift_y, 0.0)
			_broken_meshes[event_key].visible = false
			if waiting_cliff != null:
				waiting_cliff.visible = eased < 0.98
				waiting_cliff.position.x = location.x if absf(location.x) > 24.0 else 0.0
		elif outcome == "miss":
			_gap_lift_progress[event_key] = 0.0
			gap.position.y = -CLIFF_SINK_DEPTH
			_deck_meshes[event_key].visible = false
			_broken_meshes[event_key].position.x = location.x if absf(location.x) > 24.0 else 0.0
			_broken_meshes[event_key].visible = true
			if waiting_cliff != null:
				waiting_cliff.visible = false
			map_gaps[Sequence.section_id(missing)] = true
		else:
			# 等待拼图时：整段路基、地面、轨道与附着物横向全部断开并下沉，露出断崖侧壁
			_gap_lift_progress[event_key] = 0.0
			gap.position.y = -CLIFF_SINK_DEPTH
			_deck_meshes[event_key].visible = false
			_broken_meshes[event_key].visible = false
			if waiting_cliff != null:
				waiting_cliff.visible = true
				waiting_cliff.position.x = location.x if absf(location.x) > 24.0 else 0.0
			map_gaps[Sequence.section_id(missing)] = true
	for prop_id: Variant in _prop_nodes:
		var prop: Node3D = _prop_nodes[prop_id]
		if not is_instance_valid(prop):
			continue
		if _cat_states.has(prop_id):
			var cs: Dictionary = _cat_states[prop_id]
			if bool(cs.get("fled", false)):
				prop.visible = false
				continue
			if bool(cs.get("fleeing", false)):
				prop.visible = true
				continue
		if _mirror_door_fx.has(prop_id):
			prop.visible = true
			continue
		var in_range: bool = absf(prop.position.z - location.z) < 96.0
		var gap_ok: bool = not _prop_gaps.has(prop_id) or str(decisions.get(_prop_gaps[prop_id], "")) != "miss"
		var decorative := bool(_prop_decorative.get(prop_id, false))
		var prop_visible: bool = in_range and (decorative or (contacts.get(prop_id, "") not in ["hit", "skipped"] and gap_ok))
		_prop_visibility[prop_id] = prop_visible
		if _chart_rose_prop_ids.has(prop_id):
			prop_visible = prop_visible and _chart_roses_visible
		prop.visible = prop_visible
		if not decorative and _prop_gaps.has(prop_id) and _prop_base_y.has(prop_id):
			var gap_node: Node3D = _gap_meshes.get(_prop_gaps[prop_id])
			if gap_node != null:
				prop.position.y = float(_prop_base_y[prop_id]) + gap_node.position.y
	for rose_node: Node3D in _roadside_roses:
		if is_instance_valid(rose_node):
			rose_node.visible = absf(rose_node.position.z - location.z) < 96.0
	if _monorail_enabled:
		_update_monorail_visuals(location)
	_update_switch_fx(time)


func sync_gardening_roses(enabled: bool, roses: Array[Dictionary], resolved_rose_ids: Dictionary) -> void:
	if _roses == null:
		return
	_roses.visible = enabled
	if not enabled:
		return
	var sig := "%d:%d" % [roses.size(), roundi(_speed * 10.0)]
	if sig != _roses_signature:
		_rebuild_roses(roses)
		_roses_signature = sig
	for rose_id: Variant in _rose_nodes:
		var node: Node3D = _rose_nodes[rose_id]
		if is_instance_valid(node):
			node.visible = resolved_rose_ids.get(rose_id, "") not in ["hit", "skipped"]


func _clear_roses() -> void:
	_rose_nodes.clear()
	_roadside_roses.clear()
	_roses_signature = ""
	if _roses != null:
		for child in _roses.get_children():
			_roses.remove_child(child)
			child.queue_free()


func _ensure_rose_textures() -> void:
	if _rose_bloom_tex != null and _rose_thorn_tex != null and _rose_garland_tex != null:
		return
	var b1_rose: Texture2D = ArtB1.tex("rose")
	if b1_rose != null:
		_rose_bloom_tex = b1_rose
		_rose_thorn_tex = b1_rose
	else:
		_rose_bloom_tex = _make_rose_texture(Color("#d92b5a"), Color("#ff88a9"), Color("#2c7a47"), false)
		_rose_thorn_tex = _make_rose_texture(Color("#781a3d"), Color("#c94b74"), Color("#1f452d"), true)
	if _rose_garland_tex == null:
		_rose_garland_tex = b1_rose if b1_rose != null else _make_rose_garland_texture()


func _make_rose_texture(petal_dark: Color, petal_light: Color, stem_col: Color, thorny: bool) -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var leaf_light := stem_col.lightened(0.22)
	var petal_core := petal_light.lightened(0.25)
	# 花茎与锯齿叶片
	for y in range(30, 62):
		var sway := int(round(sin(float(y) * 0.14) * 1.5))
		for dx in range(-2, 3):
			img.set_pixel(clampi(32 + sway + dx, 0, 63), y, stem_col if abs(dx) > 0 else leaf_light)
	for y in range(36, 54):
		for x in range(14, 50):
			var lx := float(x - 22) / 9.0
			var ly := float(y - 44) / 4.5
			var rx := float(x - 42) / 9.0
			var ry := float(y - 47) / 4.5
			if lx * lx + ly * ly <= 1.0 or rx * rx + ry * ry <= 1.0:
				img.set_pixel(x, y, leaf_light if (x + y) % 3 == 0 else stem_col)
	if thorny:
		var thorn_col := Color("#4f1826")
		for ty in [38, 46, 54]:
			for k in range(5):
				img.set_pixel(clampi(29 - k, 0, 63), clampi(ty - k / 2, 0, 63), thorn_col)
				img.set_pixel(clampi(35 + k, 0, 63), clampi(ty + 2 - k / 2, 0, 63), thorn_col)
	# 分层花瓣（新版玫瑰高细节造型）
	for y in range(6, 38):
		for x in range(12, 52):
			var dx := float(x - 32)
			var dy := float(y - 22)
			var dist := sqrt(dx * dx + dy * dy)
			var angle := atan2(dy, dx)
			var petal_wave := sin(angle * 5.0 + dist * 0.18) * 2.2
			if dist <= 14.5 + petal_wave:
				var c := petal_dark
				if dist < 5.2:
					c = petal_core
				elif dist < 10.2 + petal_wave * 0.5:
					c = petal_light
				elif sin(angle * 5.0) > 0.35:
					c = petal_dark.darkened(0.18)
				img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _make_rose_garland_texture() -> ImageTexture:
	var img := Image.create(64, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var vine := Color("#235b38")
	var leaf := Color("#398552")
	var bloom_a := Color("#e23664")
	var bloom_b := Color("#ff98b6")
	for y in range(14, 46):
		for x in range(4, 60):
			var nx := float(x - 32) / 26.0
			var ny := float(y - 32) / 14.0
			var d := nx * nx + ny * ny + sin(float(x) * 0.45) * 0.08
			if d <= 1.0:
				img.set_pixel(x, y, leaf if ((x * 3 + y * 5) % 7 < 3) else vine)
	for center: Vector2 in [Vector2(18, 22), Vector2(33, 17), Vector2(47, 24)]:
		for y in range(int(center.y) - 8, int(center.y) + 9):
			for x in range(int(center.x) - 8, int(center.x) + 9):
				if x < 0 or x >= 64 or y < 0 or y >= 48:
					continue
				var dist := Vector2(x, y).distance_to(center)
				if dist <= 6.8:
					img.set_pixel(x, y, bloom_b if dist < 3.2 else bloom_a)
	return ImageTexture.create_from_image(img)


func _rebuild_roses(roses: Array[Dictionary]) -> void:
	_clear_roses()
	_ensure_rose_textures()
	for entry: Dictionary in roses:
		var rose_id := str(entry.get("id", ""))
		var t := float(entry.get("time_sec", 0.0))
		var lane := int(entry.get("lane", 0))
		var is_thorn := str(entry.get("kind", "bloom")) == "thorn"
		var custom_tex_path := str(entry.get("texture", ""))
		var tex: Texture2D = _rose_thorn_tex if is_thorn else _rose_bloom_tex
		if not custom_tex_path.is_empty() and ResourceLoader.exists(custom_tex_path):
			tex = load(custom_tex_path)
		var pos := Vector3(float(lane) * Sequence.LANE_WIDTH, 0.44, -t * _speed)
		var sp := Sprite3D.new()
		sp.texture = tex
		sp.pixel_size = 1.15 / maxf(1.0, float(sp.texture.get_width()))
		sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sp.position = pos
		_roses.add_child(sp)
		_rose_nodes[rose_id] = sp
		# 花园路两侧同步点缀新版装饰玫瑰丛与藤蔓花环图层
		for side: float in [-1.0, 1.0]:
			var bush := Sprite3D.new()
			bush.texture = _rose_garland_tex
			bush.pixel_size = 1.15 / maxf(1.0, float(bush.texture.get_width()))
			bush.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			bush.position = Vector3(side * (Sequence.LANE_WIDTH * 1.85 + 1.05), 0.42, -t * _speed + side * 0.75)
			_roses.add_child(bush)
			_roadside_roses.append(bush)
			var decor := Sprite3D.new()
			decor.texture = _rose_bloom_tex
			decor.pixel_size = 1.2 / maxf(1.0, float(decor.texture.get_width()))
			decor.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			decor.position = Vector3(side * (Sequence.LANE_WIDTH * 2.15 + 1.45), 0.56, -t * _speed - side * 1.15)
			_roses.add_child(decor)
			_roadside_roses.append(decor)


func add_rose_stain(variant_index: int = -1) -> void:
	if _rose_stain_root == null:
		return
	_ensure_rose_stain_textures()
	if _rose_stain_textures.is_empty():
		return
	var idx := posmod(variant_index, _rose_stain_textures.size()) if variant_index >= 0 else randi() % _rose_stain_textures.size()
	if _rose_stain_root.get_child_count() >= MAX_ROSE_STAINS:
		var oldest := _rose_stain_root.get_child(0)
		_rose_stain_root.remove_child(oldest)
		oldest.queue_free()
	var mat := ShaderMaterial.new()
	mat.shader = _rose_stain_shader
	mat.set_shader_parameter("stain_tex", _rose_stain_textures[idx])
	mat.set_shader_parameter("strength", randf_range(0.76, 0.94))
	mat.render_priority = 6 + mini(_rose_stain_count, 32)
	var quad := QuadMesh.new()
	var w := randf_range(0.36, 0.56)
	var h := randf_range(0.24, 0.42)
	quad.size = Vector2(w, h)
	var mesh := MeshInstance3D.new()
	mesh.name = "RoseStain_%d" % _rose_stain_count
	mesh.mesh = quad
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 贴合车头下侧（front 面位于 y=0.87, h=1.51 -> 下半部 y in [0.24, 0.68], z=-0.04 朝前）
	var slot_x := lerpf(-0.38, 0.38, fposmod(float(_rose_stain_count) * 0.37 + randf() * 0.28, 1.0))
	var slot_y := randf_range(0.28, 0.64)
	var z_offset := -0.052 - float(_rose_stain_count % MAX_ROSE_STAINS) * 0.0012
	mesh.position = Vector3(slot_x, slot_y, z_offset)
	mesh.rotation_degrees = Vector3(0.0, 180.0, randf_range(-28.0, 28.0))
	_rose_stain_root.add_child(mesh)
	_rose_stain_count += 1


func clear_rose_stains() -> void:
	_rose_stain_count = 0
	if _rose_stain_root == null:
		return
	for child in _rose_stain_root.get_children():
		_rose_stain_root.remove_child(child)
		child.queue_free()


func _ensure_rose_stain_textures() -> void:
	if _rose_stain_textures.size() == 6:
		return
	_rose_stain_textures.clear()
	var palettes: Array[Color] = [
		Color("#8d1b38"),
		Color("#74132d"),
		Color("#a82448"),
		Color("#681529"),
		Color("#962140"),
		Color("#5a1226"),
	]
	for variant in range(6):
		var b1_mark: Texture2D = ArtB1.tex("mark%d" % variant)
		if b1_mark != null:
			_rose_stain_textures.append(b1_mark)
		else:
			_rose_stain_textures.append(_make_rose_stain_texture(variant, palettes[variant]))


func _make_rose_stain_texture(variant: int, base_col: Color) -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(1.0, 1.0, 1.0, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4109 + variant * 7919
	var blobs: Array[Vector4] = []
	var count := 6 + (variant % 3) * 2
	for i in range(count):
		var cx := rng.randf_range(16.0, 48.0)
		var cy := rng.randf_range(18.0, 46.0)
		var rx := rng.randf_range(7.0, 15.0)
		var ry := rng.randf_range(5.0, 12.0)
		blobs.append(Vector4(cx, cy, rx, ry))
	for y in range(64):
		for x in range(64):
			var density := 0.0
			for b: Vector4 in blobs:
				var dx := (float(x) - b.x) / b.z
				var dy := (float(y) - b.y) / b.w
				var d2 := dx * dx + dy * dy
				if d2 < 1.0:
					density = maxf(density, (1.0 - d2) * (1.0 - d2))
			# 增加放射状飞溅/拖尾条纹变化，确保 6 款痕迹各具辨识度
			var angle := atan2(float(y - 32), float(x - 32))
			var dist := Vector2(float(x - 32), float(y - 32)).length()
			var streak := sin(angle * float(3 + variant) + float(variant) * 1.1)
			if dist < 24.0 and streak > 0.62:
				density = maxf(density, (1.0 - dist / 24.0) * 0.65)
			if density > 0.04:
				var col := base_col.darkened(clampf((1.0 - density) * 0.25, 0.0, 0.3))
				col.a = clampf(density * 0.92, 0.0, 0.92)
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func project_ground(position: Vector2) -> Vector3:
	var viewport_position := position
	if _view != null and size.x > 0.0 and size.y > 0.0:
		viewport_position = Vector2(
			position.x * float(_view.size.x) / size.x,
			position.y * float(_view.size.y) / size.y)
	var origin := _camera.project_ray_origin(viewport_position)
	var ray := _camera.project_ray_normal(viewport_position)
	if ray.y < -0.005:
		return origin + ray * (-origin.y / ray.y)
	return Vector3(INF, INF, INF)


func set_gate(progress: float, shown: bool) -> void:
	_gate.visible = shown
	_gate.rotation.z = 1.55 * (1.0 - pow(1.0 - progress, 3.0))


func _build_gate() -> void:
	_gate = Node3D.new()
	_gate.position = Vector3(3.8, 1.05, -3.8)
	_world.add_child(_gate)


func get_orbit_distance() -> float:
	return _camera.position.distance_to(_train.position + Vector3.UP * 1.04)


func _rebuild(chart: RefCounted) -> void:
	_source = chart.rail_sequence
	_dirty = false
	_gap_meshes.clear()
	_broken_meshes.clear()
	_deck_meshes.clear()
	_waiting_cliff_meshes.clear()
	_gap_lift_progress.clear()
	_gap_sections.clear()
	_section_bands.clear()
	floors.clear()
	chunks.clear()
	last_block = -99999
	_prop_nodes.clear()
	_prop_gaps.clear()
	_prop_base_y.clear()
	_prop_decorative.clear()
	_chart_rose_prop_ids.clear()
	_prop_visibility.clear()
	_mirror_door_nodes.clear()
	_mirror_door_fx.clear()
	_cat_nodes.clear()
	_cat_states.clear()
	_station_nodes.clear()
	_station_light_mats.clear()
	clear_turn_prediction()
	for parent: Node3D in [_rails, _props]:
		for node: Node in parent.get_children():
			parent.remove_child(node)
			node.queue_free()
	var length := maxf(20, chart.get_effective_duration_sec() * _speed)
	var sections: Array[Dictionary] = _source.sections
	if sections.is_empty() and not _source.map_authored:
		sections = _legacy_rail_sections(chart, ceili(length / _speed / Sequence.STEP))
	map_sections = sections
	_build_bands(length, sections)
	_build_tunnel(length)
	for prop: RefCounted in chart.track_props:
		var segment: Dictionary = chart.get_prop_rail_section(prop)
		var point := Vector3(prop.lane * Sequence.LANE_WIDTH, 0.0, -prop.time_sec * _speed)
		if not segment.is_empty():
			point = _world_point(segment, prop.time_sec)
		for band: Dictionary in _section_bands:
			if int(band.gap) >= 0 and prop.time_sec >= float(band.start) and prop.time_sec < float(band.end):
				_prop_gaps[prop.id] = band.gap
				break
		var ptype := str(prop.prop_type)
		var ext: Dictionary = prop.ext if prop.ext is Dictionary else {}
		var decorative := ptype == "decor" or bool(ext.get("decorative", false))
		_prop_decorative[prop.id] = decorative
		var offset_x_value: Variant = ext.get("offset_x")
		var has_offset_x := (offset_x_value is int or offset_x_value is float) \
			and is_finite(float(offset_x_value))
		if has_offset_x:
			point.x = float(offset_x_value)
		var built_node: Node3D
		if ptype == "mirror_split":
			point.y = 0.0
			built_node = _build_mirror_door(prop.id, point, "split", false)
		elif ptype == "mirror_return" or ptype == "mirror_return_opaque" or ptype == "mirror_return_translucent":
			point.y = 0.0
			var is_trans: bool = ptype == "mirror_return_translucent" or str(prop.id).to_lower().contains("translucent")
			var variant_val: Variant = prop.get("door_variant") if prop.get("door_variant") != null else prop.get("variant")
			if variant_val != null and str(variant_val).to_lower() == "translucent":
				is_trans = true
			built_node = _build_mirror_door(prop.id, point, "return", is_trans)
		elif ptype == "cat":
			point.y = 0.24
			built_node = _build_cat_prop(prop.id, point)
		elif ptype == "rose":
			_ensure_rose_textures()
			point.y = 0.44
			var rose_sp := Sprite3D.new()
			rose_sp.texture = _rose_bloom_tex
			rose_sp.pixel_size = 1.15 / maxf(1.0, float(rose_sp.texture.get_width()))
			rose_sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			rose_sp.position = point
			_props.add_child(rose_sp)
			built_node = rose_sp
			_chart_rose_prop_ids[prop.id] = true
		elif ptype == "weed":
			if not has_offset_x:
				var lane := float(prop.lane)
				var edge_sign := -1.0 if lane < 0.0 else (1.0 if lane > 0.0 else _stable_side(prop.id))
				point.x += edge_sign * Sequence.LANE_WIDTH * 0.43
			built_node = _build_weed_cluster(prop.id, point, ext, decorative)
		elif ptype == "decor":
			var decor_tex: Texture2D = ArtB1.tex("20")
			if decor_tex != null:
				point.y = 0.55
				var decor_sp := Sprite3D.new()
				decor_sp.texture = decor_tex
				decor_sp.pixel_size = 1.15 / maxf(1.0, float(decor_tex.get_width()))
				decor_sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
				decor_sp.position = point
				_props.add_child(decor_sp)
				built_node = decor_sp
			else:
				point.y = 0.32
				built_node = _sprite("missing:decor", point, 0.67)
		elif ptype == "station" or ptype == "station_light":
			point.y = 0.0
			var st_side := -1 if prop.lane < 0 else 1
			built_node = _build_station_prop(prop.id, point, st_side, ptype == "station_light")
		else:
			point.y = 1.08 if ptype == "bat" else 0.32
			built_node = _sprite("missing:" + ptype, point, 0.67)
		_prop_nodes[prop.id] = built_node
		_prop_base_y[prop.id] = point.y
	for cue: RefCounted in chart.nodes:
		var lane := -1 if cue.direction == "left" else 1
		_sprite("res://assets/paint/A22.png",
			Vector3(lane * Sequence.LANE_WIDTH, 1.05, -cue.time_sec * _speed), 1.6)


func _legacy_rail_sections(chart: RefCounted, last_tick: int) -> Array[Dictionary]:
	var sections: Array[Dictionary] = []
	for lane: int in Sequence.LANE_INDICES:
		var cursor := 0
		for track: RefCounted in chart.visual_tracks:
			if track.lane != lane:
				continue
			var start := maxi(cursor, roundi(track.start_sec / Sequence.STEP))
			var end := mini(last_tick, roundi(track.end_sec / Sequence.STEP))
			if end <= start:
				continue
			if lane == 0 and cursor < start:
				sections.append({"start":cursor, "end":start, "from":lane, "to":lane, "shape":"straight"})
			if track.style != "cliff_gap":
				var shape := "straight"
				if track.style == "branch_left":
					shape = "left"
				elif track.style == "branch_right":
					shape = "right"
				sections.append({"start":start, "end":end, "from":lane, "to":lane, "shape":shape, "bridge":track.style == "repair_bridge"})
			cursor = end
		if lane == 0 and cursor < last_tick:
			sections.append({"start":cursor, "end":last_tick, "from":lane, "to":lane, "shape":"straight"})
	return sections


func _build_failed_gap(section: Dictionary, sections: Array[Dictionary]) -> Node3D:
	var broken := Node3D.new()
	broken.name = "FailedGap"
	_rails.add_child(broken)
	var end_cap: StandardMaterial3D
	var b1_end_tex: Texture2D = ArtB1.tex("12")
	if b1_end_tex != null:
		end_cap = _paint("#ffffff", 0.0)
		end_cap.albedo_texture = b1_end_tex
		end_cap.uv1_scale = Vector3(13, 1, 1)
	else:
		end_cap = ink("A14")
	var start_t := int(section.start) * Sequence.STEP
	var end_t := Sequence.section_end(section)
	var span_z := maxf(0.2, (end_t - start_t) * _speed)
	var mid_z := -(start_t + end_t) * 0.5 * _speed
	# 深渊底幕：增强横向完全断开下沉的断崖纵深感
	_box(broken, Vector3(96.0, 0.25, span_z + 0.4), Vector3(0.0, -7.8, mid_z), _cliff_abyss_mat)
	for edge: int in [0, 1]:
		var time := start_t if edge == 0 else end_t
		var into_gap := -1.0 if edge == 0 else 1.0
		var edge_z := -time * _speed
		# 断崖主侧壁与上层岩土断层沿，呈现明显垂直崖壁断面
		_box(broken, Vector3(96.0, 8.2, 0.34), Vector3(0.0, -4.19, edge_z), _cliff_wall_mat)
		_box(broken, Vector3(96.0, 0.52, 0.50), Vector3(0.0, -0.35, edge_z + 0.08 * into_gap), _cliff_strata_mat)
		_box(broken, Vector3(96.0, 4.5, 0.16), Vector3(0.0, -2.36, edge_z + 0.14 * into_gap), end_cap)
		var occupied := {}
		for rail: Dictionary in sections:
			if time < int(rail.start) * Sequence.STEP - 0.000001 or time > Sequence.section_end(rail) + 0.000001:
				continue
			var point := _world_point(rail, time)
			if occupied.has(roundi(point.x * 8.0)):
				continue
			occupied[roundi(point.x * 8.0)] = true
			for side: float in [-0.49, 0.49]:
				var tip := Node3D.new()
				tip.position = point + Vector3(side, -0.07, 0.34 * into_gap)
				tip.rotation_degrees = Vector3(-into_gap * 41.0, side * 27.0, side * 13.0)
				broken.add_child(tip)
				_box(tip, Vector3(0.125, 0.15, 0.81), Vector3.ZERO, _rail_material)
			_box(broken, Vector3(1.5, 0.18, 0.20), point + Vector3(0.0, -0.25, 0.51 * into_gap), _sleeper_material)
	broken.hide()
	return broken


func _build_waiting_cliff(section: Dictionary, _sections: Array[Dictionary]) -> Node3D:
	var cliff := Node3D.new()
	cliff.name = "WaitingCliffWalls"
	_rails.add_child(cliff)
	var start_t := int(section.start) * Sequence.STEP
	var end_t := Sequence.section_end(section)
	var span_z := maxf(0.2, (end_t - start_t) * _speed)
	var mid_z := -(start_t + end_t) * 0.5 * _speed
	_box(cliff, Vector3(96.0, 0.22, span_z + 0.4), Vector3(0.0, -7.6, mid_z), _cliff_abyss_mat)
	for edge: int in [0, 1]:
		var time := start_t if edge == 0 else end_t
		var into_gap := -1.0 if edge == 0 else 1.0
		var edge_z := -time * _speed
		_box(cliff, Vector3(96.0, 8.0, 0.32), Vector3(0.0, -4.10, edge_z), _cliff_wall_mat)
		_box(cliff, Vector3(96.0, 0.46, 0.44), Vector3(0.0, -0.32, edge_z + 0.06 * into_gap), _cliff_strata_mat)
	cliff.hide()
	return cliff


func _get_corridor(seq: RefCounted, t: float, choices: Dictionary) -> Dictionary:
	if seq != null and seq.has_method("corridor"):
		return seq.call("corridor", t, choices)
	return {}


static func _corridor_x(c: Dictionary, lane: float, t: float) -> float:
	if c.is_empty():
		return lane * Sequence.LANE_WIDTH
	return lerpf(lane * Sequence.LANE_WIDTH, float(c.get("target", lane * Sequence.LANE_WIDTH)), smoothstep(float(c.get("merge", t)), float(c.get("end", t)), t))


func _world_point(section: Dictionary, time: float) -> Vector3:
	if section.has("corridor"):
		return Vector3(_corridor_x(section.corridor, float(section.lane), time), 0.0, -time * _speed)
	return Sequence.rail_point(section, time, _speed)


func _ground_strip(parent: Node3D, width: float, a: float, b: float, material: Material) -> void:
	if b - a <= 0.01:
		return
	var ground := PlaneMesh.new()
	ground.size = Vector2(width, b - a)
	var mesh := MeshInstance3D.new()
	mesh.mesh = ground
	mesh.position = Vector3(0, -0.09, -(a + b) * 0.5)
	mesh.material_override = material
	parent.add_child(mesh)


func _build_bands(length: float, sections: Array[Dictionary]) -> void:
	var limits: Array[float] = [-23.0 / _speed, (length + 23.0) / _speed]
	for mode: Dictionary in _source.modes:
		limits.append(float(mode.start))
		limits.append(float(mode.end))
	var deck := ink("ground")
	for event: Dictionary in _source.active_events():
		var section: Dictionary = _source.break_section(event)
		var tick := int(event.break_tick)
		var start := tick * Sequence.STEP
		var end := Sequence.section_end(section)
		var span_z := (end - start) * _speed
		var mid_z := -(start + end) * 0.5 * _speed
		limits.append(start)
		limits.append(end)
		var patch := Node3D.new()
		patch.name = "FullWidthTrack"
		_rails.add_child(patch)
		_gap_meshes[tick] = patch
		_gap_sections[tick] = section
		var overlay := Node3D.new()
		overlay.name = "ReconnectedDeck"
		_rails.add_child(overlay)
		_box(overlay, Vector3(96.0, 0.32, span_z), Vector3(0.0, -0.23, mid_z), deck)
		# 补轨甲板前后厚实侧裙，升起吻合时呈现整块预制路基感
		_box(overlay, Vector3(96.0, 0.72, 0.24), Vector3(0.0, -0.52, -start * _speed), _cliff_strata_mat)
		_box(overlay, Vector3(96.0, 0.72, 0.24), Vector3(0.0, -0.52, -end * _speed), _cliff_strata_mat)
		_deck_meshes[tick] = overlay
		_broken_meshes[tick] = _build_failed_gap(section, sections)
		_waiting_cliff_meshes[tick] = _build_waiting_cliff(section, sections)
		_gap_lift_progress[tick] = 0.0
	limits.sort()
	for i in range(1, limits.size()):
		var a := limits[i - 1]
		var b := limits[i]
		if b - a < 0.000001:
			continue
		var mid := (a + b) * 0.5
		var key := -1
		for tick: int in _gap_sections:
			if mid >= tick * Sequence.STEP and mid < Sequence.section_end(_gap_sections[tick]):
				key = tick
				break
		_section_bands.append({"start":a, "end":b, "free":_source.mode_at(mid) == "free",
			"gap":key, "parent":_gap_meshes.get(key, _rails)})


func _build_tunnel(length: float) -> void:
	if not verge.shader:
		verge.shader = preload("res://scripts/level1/verge.gdshader")
		verge.set_shader_parameter("outline",preload("res://assets/rig/verge.png"))
		verge.set_shader_parameter("earth",preload("res://assets/paint/ground.png"))
	for band: Dictionary in _section_bands:
		if (band.end-band.start)*_speed<=0.01: continue
		_ground_strip(band.parent,96.0,band.start*_speed,band.end*_speed,verge)
		var floor_piece := band.parent.get_child(-1) as MeshInstance3D
		floors.append(floor_piece)
		if band.free:
			if not gravel: gravel = verge.duplicate() as ShaderMaterial
			gravel.set_shader_parameter("grain",2.0)
			floor_piece.material_override = gravel
	# 宽广地下层天花板顶板（覆盖全部 7 条车道及更宽的地下空间）
	var ceil_plane := PlaneMesh.new()
	ceil_plane.size = Vector2(128.0, length + 120.0)
	var ceil_mesh := MeshInstance3D.new()
	ceil_mesh.name = "UndergroundCeilingSlab"
	ceil_mesh.mesh = ceil_plane
	ceil_mesh.position = Vector3(0.0, 8.8, -length * 0.5)
	ceil_mesh.rotation_degrees = Vector3(180.0, 0.0, 0.0)
	ceil_mesh.material_override = _ceiling_slab_mat
	ceil_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rails.add_child(ceil_mesh)
	floors.append(ceil_mesh)


func _ensure_standing_grass_textures() -> void:
	if not _standing_grass_textures.is_empty():
		return
	for id: String in ["grass_stand_1", "grass_stand_2", "grass_stand_3"]:
		var t: Texture2D = ArtB1.tex(id)
		if t != null:
			_standing_grass_textures.append(t)
	if _standing_grass_textures.is_empty():
		var fallback: Texture2D = ArtB1.tex("grass")
		if fallback != null:
			_standing_grass_textures.append(fallback)


func _stable_key(text: String) -> int:
	var value := 2166136261
	for index in text.length():
		value = int((value ^ int(text.unicode_at(index))) * 16777619) & 0x7fffffff
	return value


func _stable_side(text: String) -> float:
	return -1.0 if (_stable_key(text) & 1) == 0 else 1.0


func _begin_grass_batch(parent: Node3D) -> Dictionary:
	return {"parent": parent, "instances": {}}


func _append_grass_cluster(
	batch: Dictionary,
	location: Vector3,
	seed_value: int,
	target_width: float,
	sprite_count: int = 2
) -> void:
	if _standing_grass_textures.is_empty():
		return
	var count := maxi(1, mini(sprite_count, _standing_grass_textures.size()))
	var instances: Dictionary = batch.instances
	for sprite_index in count:
		var texture_index := (seed_value + sprite_index * 5) % _standing_grass_textures.size()
		var texture: Texture2D = _standing_grass_textures[texture_index]
		if texture == null:
			continue
		var sprite_seed := _stable_key("%d:%d" % [seed_value, sprite_index])
		var width_mul := 0.82 + float(sprite_seed % 37) / 100.0
		var blade_width := target_width * width_mul
		var pixel_size := blade_width / maxf(1.0, float(texture.get_width()))
		var sprite_height := float(texture.get_height()) * pixel_size
		var spread := target_width * 0.24
		var offset_x := (float((sprite_seed >> 5) % 101) / 100.0 - 0.5) * spread
		var offset_z := (float((sprite_seed >> 11) % 101) / 100.0 - 0.5) * 0.26
		var rotation_y := (float((sprite_seed >> 19) % 100) / 100.0 - 0.5) * 0.52
		var basis := Basis(Vector3.UP, rotation_y).scaled(Vector3(blade_width, sprite_height, 1.0))
		var origin := Vector3(
			location.x + offset_x,
			sprite_height * 0.44 - 0.06,
			location.z + offset_z
		)
		var flip_h := ((sprite_seed >> 17) & 1) == 1
		var instance_key := "%d:%d" % [texture_index, 1 if flip_h else 0]
		var transforms: Array = instances.get(instance_key, [])
		transforms.append(Transform3D(basis, origin))
		instances[instance_key] = transforms


func _commit_grass_batch(batch: Dictionary) -> void:
	var parent: Node3D = batch.get("parent")
	if not is_instance_valid(parent):
		return
	var instances: Dictionary = batch.instances
	for instance_key: Variant in instances:
		var transforms: Array = instances[instance_key]
		if transforms.is_empty():
			continue
		var key_parts := String(instance_key).split(":")
		var texture_index := int(key_parts[0])
		var flip_h := int(key_parts[1]) == 1
		var texture: Texture2D = _standing_grass_textures[texture_index]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = _get_grass_quad_mesh(flip_h)
		multimesh.instance_count = transforms.size()
		for instance_index in transforms.size():
			multimesh.set_instance_transform(instance_index, transforms[instance_index])
		var batch_node := MultiMeshInstance3D.new()
		batch_node.name = "GrassBatch_%d_%d" % [texture_index, 1 if flip_h else 0]
		batch_node.multimesh = multimesh
		batch_node.material_override = _get_grass_material(texture)
		batch_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(batch_node)


static func _get_grass_quad_mesh(flip_h: bool) -> ArrayMesh:
	var key := 1 if flip_h else 0
	if _grass_quad_meshes.has(key):
		return _grass_quad_meshes[key] as ArrayMesh
	var u0 := 1.0 if flip_h else 0.0
	var u1 := 0.0 if flip_h else 1.0
	var vertices: Array[Vector3] = [
		Vector3(-0.5, 0.5, 0.0),
		Vector3(0.5, 0.5, 0.0),
		Vector3(0.5, -0.5, 0.0),
		Vector3(-0.5, -0.5, 0.0),
	]
	var uvs: Array[Vector2] = [
		Vector2(u0, 0.0),
		Vector2(u1, 0.0),
		Vector2(u1, 1.0),
		Vector2(u0, 1.0),
	]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index: int in [0, 1, 2, 0, 2, 3]:
		surface.set_uv(uvs[index])
		surface.add_vertex(vertices[index])
	var mesh := surface.commit()
	_grass_quad_meshes[key] = mesh
	return mesh


static func _get_grass_material(texture: Texture2D) -> StandardMaterial3D:
	var key := texture.get_instance_id()
	if _grass_material_cache.has(key):
		return _grass_material_cache[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	var image := texture.get_image()
	if image != null and not image.is_empty() and (not image.is_compressed() or image.decompress() == OK):
		var scale_factor := minf(1.0, 256.0 / maxf(image.get_width(), image.get_height()))
		if scale_factor < 1.0:
			image.resize(maxi(1, roundi(image.get_width() * scale_factor)),
				maxi(1, roundi(image.get_height() * scale_factor)), Image.INTERPOLATE_LANCZOS)
		image.generate_mipmaps()
		material.albedo_texture = ImageTexture.create_from_image(image)
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.25
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_grass_material_cache[key] = material
	return material


func _spawn_grass_cluster(
	parent: Node3D,
	location: Vector3,
	seed_value: int,
	target_width: float,
	sprite_count: int = 2
) -> Node3D:
	if parent == null or _standing_grass_textures.is_empty():
		return null
	var cluster := Node3D.new()
	cluster.name = "GrassCluster_%d" % (seed_value & 0xffffff)
	cluster.position = Vector3(location.x, 0.0, location.z)
	cluster.set_meta("world_seed", seed_value)
	parent.add_child(cluster)
	var count := maxi(1, mini(sprite_count, _standing_grass_textures.size()))
	for sprite_index in count:
		var texture_index := (seed_value + sprite_index * 5) % _standing_grass_textures.size()
		var texture: Texture2D = _standing_grass_textures[texture_index]
		if texture == null:
			continue
		var sprite_seed := _stable_key("%d:%d" % [seed_value, sprite_index])
		var width_mul := 0.82 + float(sprite_seed % 37) / 100.0
		var blade_width := target_width * width_mul
		var pixel_size := blade_width / maxf(1.0, float(texture.get_width()))
		var sprite_height := float(texture.get_height()) * pixel_size
		var spread := target_width * 0.24
		var offset_x := (float((sprite_seed >> 5) % 101) / 100.0 - 0.5) * spread
		var offset_z := (float((sprite_seed >> 11) % 101) / 100.0 - 0.5) * 0.26
		var blade := Sprite3D.new()
		blade.name = "Blade_%d" % sprite_index
		blade.texture = texture
		blade.pixel_size = pixel_size
		blade.flip_h = ((sprite_seed >> 17) & 1) == 1
		blade.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		blade.shaded = false
		blade.double_sided = true
		blade.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		blade.alpha_scissor_threshold = 0.25
		blade.position = Vector3(offset_x, sprite_height * 0.44 - 0.06, offset_z)
		blade.rotation.y = (float((sprite_seed >> 19) % 100) / 100.0 - 0.5) * 0.52
		cluster.add_child(blade)
	return cluster


func _build_weed_cluster(
	prop_id: String,
	point: Vector3,
	_ext: Dictionary,
	decorative: bool
) -> Node3D:
	var seed_value := _stable_key(prop_id)
	var target_width := 0.94 + float(seed_value % 31) * 0.018
	var root := _spawn_grass_cluster(_props, point, seed_value, target_width, 3)
	if root == null:
		return _sprite("res://assets/paint/raw77.png", point, 0.67)
	root.name = "WeedCluster_" + prop_id.validate_node_name()
	root.set_meta("decorative", decorative)
	root.set_meta("offset_x", point.x)
	return root


func _spawn_background_grass_for_chunk(batch: Dictionary, lo: float, hi: float) -> void:
	if _monorail_enabled or hi <= lo:
		return
	_ensure_standing_grass_textures()
	if _standing_grass_textures.is_empty():
		return
	var lo_distance := maxf(lo, 0.0) * _speed
	var hi_distance := maxf(hi, 0.0) * _speed
	var first_index := ceili(lo_distance / SIDE_GRASS_SPACING)
	var last_index := ceili(hi_distance / SIDE_GRASS_SPACING)
	for world_index in range(first_index, last_index):
		for side: float in [-1.0, 1.0]:
			for row in 3:
				var row_seed := _stable_key("%d:%d:%d" % [world_index, int(side), row])
				var z_jitter := (float((row_seed >> 7) % 100) / 100.0 - 0.5) * SIDE_GRASS_SPACING * 0.58
				var x_jitter := (float((row_seed >> 13) % 100) / 100.0 - 0.5) * 1.1
				var world_x := side * (SIDE_GRASS_BASE_X + float(row) * SIDE_GRASS_ROW_STEP + x_jitter)
				var z_world := -(float(world_index) * SIDE_GRASS_SPACING + z_jitter)
				var target_width := 1.22 + float(row_seed % 43) * 0.012
				var sprite_count := 2 + row_seed % 2
				_append_grass_cluster(
					batch,
					Vector3(world_x, 0.0, z_world),
					row_seed,
					target_width,
					sprite_count
				)


func _build_ceiling_block(block: int) -> Node3D:
	var rig := Node3D.new()
	rig.name = "CeilingBlock_%d" % block
	var z_start := -float(block) * BLOCK
	var z_mid := z_start - BLOCK * 0.5
	# 4 条纵向地下结构纵梁（形成宽广地下层透视线）
	for gx: float in [-14.5, -5.2, 5.2, 14.5]:
		_box(rig, Vector3(0.46, 0.42, BLOCK + 0.12), Vector3(gx, 8.52, z_mid), _ceiling_beam_mat)
	# 每 16m 一道横向地下顶棚大梁与外侧立柱（远在 7 条车道与草丛外侧）
	for sub in 2:
		var rz := z_start - float(sub) * (BLOCK * 0.5) - 4.0
		_box(rig, Vector3(112.0, 0.72, 0.82), Vector3(0.0, 8.22, rz), _ceiling_beam_mat)
		for side: float in [-1.0, 1.0]:
			_box(rig, Vector3(0.95, 8.8, 0.95), Vector3(side * 14.5, 4.3, rz), _ceiling_pillar_mat)
	return rig


func _spawn_standing_grass_for_chunk(batch: Dictionary, lo: float, hi: float) -> void:
	if _monorail_enabled or hi <= lo:
		return
	_ensure_standing_grass_textures()
	if _standing_grass_textures.is_empty():
		return
	var ranges: Array[Dictionary] = []
	if _source != null and _source.grass_ranges is Array and not _source.grass_ranges.is_empty():
		for gr: Dictionary in _source.grass_ranges:
			var g_lo := maxf(lo, float(gr.get("start", 0.0)))
			var g_hi := minf(hi, float(gr.get("end", 0.0)))
			if g_hi > g_lo + 0.001:
				ranges.append({
					"lo": g_lo,
					"hi": g_hi,
					"left_gap": Sequence.snap_grass_gap(float(gr.get("left_gap", -3.5))),
					"right_gap": Sequence.snap_grass_gap(float(gr.get("right_gap", 3.5))),
					"density": clampf(float(gr.get("density", 1.0)), 0.25, 2.5),
				})
	else:
		# 默认两侧边界立草（严格位于相邻车道间隙，绝不落在车道中心线上，世界坐标固定不随镜头移动）
		ranges.append({
			"lo": lo,
			"hi": hi,
			"left_gap": -3.5,
			"right_gap": 3.5,
			"density": 0.9,
			"outer_default": true,
		})
	for spec: Dictionary in ranges:
		var g_lo: float = float(spec.lo)
		var g_hi: float = float(spec.hi)
		var lg: float = float(spec.left_gap)
		var rg: float = float(spec.right_gap)
		var dens: float = float(spec.density)
		var outer_default: bool = bool(spec.get("outer_default", false))
		var step_z: float = clampf(2.4 / dens, 0.95, 5.5)
		var first_idx := ceili(g_lo * _speed / step_z)
		var last_idx := ceili(g_hi * _speed / step_z)
		for gap: float in Sequence.GRASS_GAP_POSITIONS:
			if gap < lg - 0.01 or gap > rg + 0.01:
				continue
			if outer_default and absf(gap) < 1.0:
				continue
			var world_x := gap * Sequence.LANE_WIDTH
			var gap_key := roundi(gap * 10.0)
			for idx in range(first_idx, last_idx):
				var h := absi(int(idx * 73856093) ^ int(gap_key * 19349663))
				if outer_default and absf(gap) < 2.0 and (h % 3) != 0:
					continue
				var z_jitter := (float((h >> 3) % 100) / 100.0 - 0.5) * step_z * 0.42
				var z_world := -(float(idx) * step_z + z_jitter)
				var scale_var := 0.82 + float((h >> 10) % 45) * 0.01
				var target_w := (1.55 if absf(gap) >= 2.4 else 1.18) * scale_var
				_append_grass_cluster(batch, Vector3(world_x, 0.0, z_world), h, target_w, 2)


func _stream(distance:float):
	var center := floori(distance/BLOCK)
	if center == last_block: return
	last_block = center
	for old in chunks.keys():
		if abs(old-center)>3:
			for chunk in chunks[old]: chunk.queue_free()
			chunks.erase(old)
	for block in range(center-3,center+4):
		if chunks.has(block): continue
		chunks[block] = []
		var ceil_rig := _build_ceiling_block(block)
		_rails.add_child(ceil_rig)
		chunks[block].append(ceil_rig)
		var begin := block*BLOCK/_speed
		var end := (block+1)*BLOCK/_speed
		for band:Dictionary in _section_bands:
			if band.end<=begin or band.start>=end: continue
			if band.free:
				if _monorail_enabled: continue
				var lo := maxf(begin, band.start)
				var hi := minf(end, band.end)
				var c: Dictionary = _get_corridor(_source, (lo + hi) * 0.5, _choices)
				if c.is_empty(): continue
				var free_chunk := Node3D.new()
				band.parent.add_child(free_chunk)
				chunks[block].append(free_chunk)
				var free_rails: Array[Dictionary] = []
				for lane_idx: int in Sequence.LANE_INDICES:
					free_rails.append({
						"section": {"corridor": c, "lane": lane_idx},
						"start": lo,
						"end": hi,
						"buried": false,
					})
				_build_rail_batch(free_chunk, free_rails)
				var free_grass := _begin_grass_batch(free_chunk)
				_spawn_standing_grass_for_chunk(free_grass, lo, hi)
				_spawn_background_grass_for_chunk(free_grass, lo, hi)
				_commit_grass_batch(free_grass)
				continue
			var chunk := Node3D.new()
			band.parent.add_child(chunk)
			chunks[block].append(chunk)
			var g_lo := maxf(begin, band.start)
			var g_hi := minf(end, band.end)
			var chunk_rails: Array[Dictionary] = []
			for section:Dictionary in map_sections:
				var a := maxf(begin,maxf(band.start,int(section.start)*Sequence.STEP))
				var b := minf(end,minf(band.end,Sequence.section_end(section)))
				if b>a:
					chunk_rails.append({"section": section, "start": a, "end": b, "buried": false})
			_build_rail_batch(chunk, chunk_rails)
			var chunk_grass := _begin_grass_batch(chunk)
			_spawn_standing_grass_for_chunk(chunk_grass, g_lo, g_hi)
			_spawn_background_grass_for_chunk(chunk_grass, g_lo, g_hi)
			_commit_grass_batch(chunk_grass)

func _rail_right_vector(section: Dictionary, t: float, half_width: float) -> Vector3:
	var eps := 0.008
	var t0 := t - eps
	var t1 := t + eps
	if not section.has("corridor"):
		var sec_start := int(section.start) * Sequence.STEP
		var sec_end := Sequence.section_end(section)
		t0 = maxf(sec_start, t0)
		t1 = minf(sec_end, t1)
	var dir := Vector3.FORWARD
	if t1 - t0 > 0.0005:
		var delta := _world_point(section, t1) - _world_point(section, t0)
		if delta.length_squared() > 0.000001:
			dir = delta.normalized()
	return dir.cross(Vector3.UP).normalized() * half_width


func _build_rail_batch(parent: Node3D, rails: Array[Dictionary]) -> void:
	if rails.is_empty():
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for rail: Dictionary in rails:
		_append_rail_geometry(
			surface,
			rail.section,
			float(rail.start),
			float(rail.end),
			bool(rail.get("buried", false))
		)
	var mesh := MeshInstance3D.new()
	mesh.name = "RailBatch"
	mesh.mesh = surface.commit()
	mesh.material_override = _rail_ink_mat if _rail_ink_mat != null else ink("rail")
	parent.add_child(mesh)


func _append_rail_geometry(
	surface: SurfaceTool,
	section: Dictionary,
	start: float,
	end: float,
	buried: bool
) -> void:
	var count := maxi(1, ceili((end - start) / 0.08))
	var points: Array[Vector3] = []
	var rights: Array[Vector3] = []
	var rail_height := -0.04 if buried else 0.08
	for index in range(count + 1):
		var t := lerpf(start, end, float(index) / count)
		points.append(_world_point(section, t) + Vector3.UP * rail_height)
		rights.append(_rail_right_vector(section, t, 0.83))
	for index in count:
		var t := lerpf(start, end, float(index) / count)
		var u := lerpf(start, end, float(index + 1) / count)
		var a := points[index]
		var b := points[index + 1]
		var right_a := rights[index]
		var right_b := rights[index + 1]
		for k in [0, 1, 2, 2, 1, 3]:
			var sign_x := -1.0 if k % 2 == 0 else 1.0
			var uv_v := -(t if k < 2 else u) * _speed / 8.3
			surface.set_uv(Vector2(k % 2, uv_v))
			surface.add_vertex(a + right_a * sign_x if k < 2 else b + right_b * sign_x)

func ink(id:String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/paint/"+id+".png")
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.16
	return mat

func _strip(surface: SurfaceTool, start: Vector3, stop: Vector3, width: Vector3) -> void:
	for point: Vector3 in [start - width, stop + width, start + width, start - width, stop - width, stop + width]:
		surface.add_vertex(point)


func _build_train() -> void:
	_train = Node3D.new()
	_train.name = "EntityTrain"
	_world.add_child(_train)
	_train.add_child(suspension)
	_entity_train_mats = _build_train_faces(suspension, false)
	_entity_glow_mat = null
	_entity_glow_shell = null
	_rose_stain_root = Node3D.new()
	_rose_stain_root.name = "RoseStains"
	suspension.add_child(_rose_stain_root)
	_build_consist.call_deferred()


func _build_mirror_train() -> void:
	_mirror_train_root = Node3D.new()
	_mirror_train_root.name = "MirrorTrain"
	_mirror_train_root.visible = false
	_world.add_child(_mirror_train_root)
	_mirror_train_root.add_child(_mirror_suspension)
	_mirror_train_mats = _build_train_faces(_mirror_suspension, true)
	_mirror_glow_mat = null
	_mirror_glow_shell = null
	_collision_flash_mat = null
	_collision_flash_mesh = null


func _build_train_faces(target_parent: Node3D, is_mirror: bool) -> Array[ShaderMaterial]:
	var mats: Array[ShaderMaterial] = []
	mats.append(_face_into(target_parent, "front", Vector2(1.27, 1.51), Vector3(0, 0.87, -0.04), Vector3(0, 180, 0), Vector4(0.0, 0.0, 0.0, 0.0), is_mirror))
	mats.append(_face_into(target_parent, "back", Vector2(1.27, 1.51), Vector3(0, 0.87, 3.48), Vector3.ZERO, Vector4(0.0, 0.0, 1.0, 0.0), is_mirror))
	mats.append(_face_into(target_parent, "joined", Vector2(1.27, 3.6), Vector3(0, 1.55, 1.72), Vector3(-90, 0, 0), Vector4(0.0, -1.0, 1.0, 0.0), is_mirror))
	for side in [-1, 1]:
		var uv_map := Vector4(1.0, 0.0, 0.0, 0.0) if side == -1 else Vector4(-1.0, 0.0, 1.0, 0.0)
		mats.append(_face_into(target_parent, "side", Vector2(3.64, 1.53), Vector3(0.57 * side, 0.87, 1.72), Vector3(0, 90 * side, 0), uv_map, is_mirror))
	return mats


func _face_into(target_parent: Node3D, id: String, dimensions: Vector2, at: Vector3, angles: Vector3, fade_uv_map: Vector4, is_mirror: bool) -> ShaderMaterial:
	var panel := MeshInstance3D.new()
	var plane := QuadMesh.new()
	plane.size = dimensions
	panel.mesh = plane
	panel.position = at
	panel.rotation_degrees = angles
	var mat := ShaderMaterial.new()
	mat.shader = _train_face_shader
	mat.set_shader_parameter("tex", load("res://assets/paint/" + id + ".png"))
	mat.set_shader_parameter("tint", Color(0.76, 0.94, 1.0, 0.56) if is_mirror else Color(1.0, 1.0, 1.0, 1.0))
	mat.set_shader_parameter("alpha_scale", 1.0)
	mat.set_shader_parameter("front_fade", 0.0)
	mat.set_shader_parameter("fade_uv_map", fade_uv_map)
	mat.set_shader_parameter("cyan_glow", 0.0)
	mat.set_shader_parameter("flash_white", 0.0)
	panel.material_override = mat
	target_parent.add_child(panel)
	return mat


func _make_glow_shell_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = color
	mat.render_priority = 5
	return mat


func _make_glow_shell(target_parent: Node3D, mat: StandardMaterial3D) -> MeshInstance3D:
	var shell := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.38, 1.62, 3.74)
	shell.mesh = box
	shell.position = Vector3(0.0, 0.87, 1.72)
	shell.material_override = mat
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.visible = false
	target_parent.add_child(shell)
	return shell

func _paint(color: String, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color)
	material.metallic = metallic
	material.roughness = 0.5
	return material


func _sprite(path: String, location: Vector3, height: float) -> Sprite3D:
	var prop := Sprite3D.new()
	if path.begins_with("missing:"):
		var card := Image.create(180,48,false,Image.FORMAT_RGBA8)
		card.fill(Color.WHITE)
		prop.texture = ImageTexture.create_from_image(card)
		prop.pixel_size = height/48
		var label := Label3D.new()
		label.text = "没画完（"+("蝙蝠" if path.ends_with("bat") else path.trim_prefix("missing:"))+"）"
		label.font = UI_FONT
		label.font_size = 17
		label.pixel_size = prop.pixel_size
		label.modulate = Color.RED
		label.outline_size = 0
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.render_priority = 2
		prop.add_child(label)
	elif ResourceLoader.exists(path):
		prop.texture = load(path)
		prop.pixel_size = height / maxf(1.0, prop.texture.get_height())
	prop.position = location
	prop.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_props.add_child(prop)
	return prop


func _box(parent: Node3D, dimensions: Vector3, location: Vector3, material: Material) -> void:
	var shape := BoxMesh.new()
	shape.size = dimensions
	var mesh := MeshInstance3D.new()
	mesh.mesh = shape
	mesh.position = location
	mesh.material_override = material
	parent.add_child(mesh)


func _build_switch_fx() -> void:
	_switch_fx_root = Node3D.new()
	_switch_fx_root.name = "TurnSwitchFx"
	_switch_fx_root.visible = false
	_world.add_child(_switch_fx_root)
	var rail_tex: Texture2D = load("res://assets/paint/rail.png")
	_switch_fx_mats.clear()
	for mode_idx: int in range(4):
		var mat := ShaderMaterial.new()
		mat.shader = SWITCH_FX_SHADER
		mat.set_shader_parameter("rail_tex", rail_tex)
		mat.set_shader_parameter("fx_mode", mode_idx)
		mat.render_priority = 4 + mode_idx
		_switch_fx_mats.append(mat)
	_switch_orig_mesh = _make_fx_mesh("OrigRailShift", _switch_fx_mats[0])
	_switch_target_mesh = _make_fx_mesh("TargetRailGlow", _switch_fx_mats[1])
	_switch_bridge_mesh = _make_fx_mesh("ConnectSwitchRail", _switch_fx_mats[2])
	_switch_traj_mesh = _make_fx_mesh("PredictedTrajectory", _switch_fx_mats[3])
	_joint_mat_start = _make_joint_material(Color("#ffcf87"))
	_joint_mat_end = _make_joint_material(Color("#68f5c8"))
	_switch_start_joint = _make_joint_ring("SwitchStartJoint", _joint_mat_start)
	_switch_end_joint = _make_joint_ring("SwitchEndJoint", _joint_mat_end)


func _make_fx_mesh(node_name: String, material: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.material_override = material
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_switch_fx_root.add_child(inst)
	return inst


func _make_joint_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	mat.albedo_color = color
	mat.render_priority = 10
	return mat


func _make_joint_ring(node_name: String, material: Material) -> MeshInstance3D:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.56
	torus.outer_radius = 0.86
	torus.rings = 24
	torus.ring_segments = 8
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = torus
	inst.material_override = material
	inst.scale = Vector3(1.0, 0.16, 1.0)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat_col := (material as StandardMaterial3D).albedo_color if material is StandardMaterial3D else Color.WHITE
	_add_connector_seam_quad(inst, Vector3(0.0, -0.02, 0.0), mat_col, Vector3(1.0, 6.25, 1.0))
	_switch_fx_root.add_child(inst)
	return inst


func _add_connector_seam_quad(parent: Node3D, pos: Vector3, tint: Color, quad_scale: Vector3 = Vector3.ONE) -> void:
	var tex: Texture2D = load("res://assets/sprites/track/track_connect_fx.png") as Texture2D
	if tex == null:
		tex = ArtB1.tex("orig51")
	if tex == null:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = tex
	mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.82)
	mat.render_priority = 9
	var quad := QuadMesh.new()
	quad.size = Vector2(2.3, 1.2)
	var mesh := MeshInstance3D.new()
	mesh.mesh = quad
	mesh.material_override = mat
	mesh.position = pos
	mesh.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	mesh.scale = quad_scale
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)


func clear_turn_prediction() -> void:
	_switch_fx_active = false
	_switch_fx_free_transition = false
	if _switch_fx_root != null:
		_switch_fx_root.visible = false


func trigger_turn_prediction(
	direction: String,
	time: float,
	chart: RefCounted,
	decisions: Dictionary,
	from_lane: int,
	to_lane: int
) -> void:
	if _switch_fx_root == null or chart == null or direction not in ["left", "right"]:
		return
	var sequence: RefCounted = chart.rail_sequence
	var speed: float = sequence.speed_mps
	_speed = speed
	var t0: float = maxf(time, 0.0)
	var t_end: float = t0 + SWITCH_FX_DURATION
	var free_or_legacy: bool = sequence.sections.is_empty() or sequence.mode_at(t0) == "free"
	var orig_pts: Array[Vector3] = []
	var target_pts: Array[Vector3] = []
	var bridge_pts: Array[Vector3] = []
	var traj_pts: Array[Vector3] = []

	if free_or_legacy:
		if from_lane == to_lane:
			return
		var x0: float = _lateral if _last_time >= 0.0 else float(from_lane) * Sequence.LANE_WIDTH
		var x1: float = float(to_lane) * Sequence.LANE_WIDTH
		var bridge_dur: float = clampf(absf(x1 - x0) / 8.5, 0.28, 0.48)
		_switch_fx_free_transition = true
		_switch_fx_x0 = x0
		_switch_fx_x1 = x1
		_switch_fx_bridge_start = t0
		_switch_fx_bridge_end = t0 + bridge_dur
		for i: int in range(18):
			var u := float(i) / 17.0
			var t := lerpf(t0, t_end, u)
			orig_pts.append(Vector3(x0, 0.0, -t * speed))
		var target_t0 := t0 + bridge_dur * 0.22
		for i: int in range(18):
			var u := float(i) / 17.0
			var t := lerpf(target_t0, t_end, u)
			target_pts.append(Vector3(x1, 0.0, -t * speed))
		for i: int in range(20):
			var u := float(i) / 19.0
			var t := lerpf(t0, t0 + bridge_dur, u)
			var x := lerpf(x0, x1, smoothstep(0.0, 1.0, u))
			bridge_pts.append(Vector3(x, 0.0, -t * speed))
		for i: int in range(28):
			var u := float(i) / 27.0
			var t := lerpf(t0, t_end, u)
			var bu := clampf((t - t0) / bridge_dur, 0.0, 1.0)
			var x := lerpf(x0, x1, smoothstep(0.0, 1.0, bu))
			traj_pts.append(Vector3(x, 0.0, -t * speed))
	else:
		var forecast: Dictionary = sequence.planned_connections()
		forecast.merge(decisions, true)
		var turn_sec: Dictionary = _find_upcoming_turn_section(sequence, t0, t_end, direction, forecast)
		if turn_sec.is_empty():
			return
		var sec_start := int(turn_sec.start) * Sequence.STEP
		var sec_end := Sequence.section_end(turn_sec)
		var bridge_start := maxf(t0, sec_start)
		var bridge_end := minf(t_end, sec_end)
		if bridge_end <= bridge_start + 0.02:
			bridge_end = minf(t_end, bridge_start + 0.35)
		_switch_fx_free_transition = false
		_switch_fx_bridge_start = bridge_start
		_switch_fx_bridge_end = bridge_end
		var orig_end := minf(t_end, bridge_start + 0.55)
		var orig_lane_x := float(int(turn_sec.from)) * Sequence.LANE_WIDTH
		for i: int in range(18):
			var u := float(i) / 17.0
			var t := lerpf(t0, orig_end, u)
			if t < bridge_start:
				var pre_sec: Dictionary = sequence.route_section(t, forecast)
				orig_pts.append(Sequence.rail_point(pre_sec, t, speed))
			else:
				orig_pts.append(Vector3(orig_lane_x, 0.0, -t * speed))
		var target_lane_x := float(int(turn_sec.to)) * Sequence.LANE_WIDTH
		for i: int in range(18):
			var u := float(i) / 17.0
			var t := lerpf(bridge_start, t_end, u)
			if t <= sec_end:
				target_pts.append(Sequence.rail_point(turn_sec, t, speed))
			else:
				var post_sec: Dictionary = sequence.route_section(t, forecast)
				if not post_sec.is_empty():
					target_pts.append(Sequence.rail_point(post_sec, t, speed))
				else:
					target_pts.append(Vector3(target_lane_x, 0.0, -t * speed))
		for i: int in range(20):
			var u := float(i) / 19.0
			var t := lerpf(bridge_start, bridge_end, u)
			bridge_pts.append(Sequence.rail_point(turn_sec, t, speed))
		for i: int in range(28):
			var u := float(i) / 27.0
			var t := lerpf(t0, t_end, u)
			if t >= bridge_start and t <= sec_end:
				traj_pts.append(Sequence.rail_point(turn_sec, t, speed))
			else:
				var seg: Dictionary = sequence.route_section(t, forecast)
				if not seg.is_empty():
					traj_pts.append(Sequence.rail_point(seg, t, speed))
				else:
					var fallback_x := orig_lane_x if t < bridge_start else target_lane_x
					traj_pts.append(Vector3(fallback_x, 0.0, -t * speed))

	_switch_fx_start_time = t0
	_switch_fx_duration = SWITCH_FX_DURATION
	_switch_fx_active = true
	# 局内除镜门外删除所有额外光效，仅保留自由段平滑换道插值状态
	_switch_fx_root.visible = false


func _find_upcoming_turn_section(
	sequence: RefCounted,
	t0: float,
	t_end: float,
	direction: String,
	forecast: Dictionary
) -> Dictionary:
	var fallback: Dictionary = {}
	var path: Array[Dictionary] = sequence.route_path(forecast)
	for entry: Dictionary in path:
		var sec: Dictionary = entry.section
		var sec_start := int(sec.start) * Sequence.STEP
		var sec_end := Sequence.section_end(sec)
		if sec_end <= t0 + 0.01 or sec_start > t_end:
			continue
		var dir: String = Sequence.turn_direction(sec)
		var is_turn: bool = not dir.is_empty() or int(sec.from) != int(sec.to)
		if not is_turn:
			continue
		if dir == direction:
			return sec
		if fallback.is_empty():
			fallback = sec
	if not fallback.is_empty():
		return fallback
	var current_sec: Dictionary = sequence.route_section(t0, forecast)
	var current_lane := int(current_sec.get("from", sequence.route_start_lane))
	for sec: Dictionary in sequence.sections:
		var sec_start := int(sec.start) * Sequence.STEP
		var sec_end := Sequence.section_end(sec)
		if sec_end <= t0 + 0.01 or sec_start > t_end:
			continue
		if int(sec.from) == current_lane and Sequence.turn_direction(sec) == direction:
			return sec
	return {}


func _build_ribbon_mesh(points: Array[Vector3], half_width: float, height: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	if points.size() < 2:
		return surface.commit()
	var count := points.size() - 1
	var last_right := Vector3.RIGHT * half_width
	for index: int in range(count):
		var a := points[index] + Vector3.UP * height
		var b := points[index + 1] + Vector3.UP * height
		var delta := b - a
		var right := last_right
		if delta.length_squared() > 0.000001:
			right = delta.normalized().cross(Vector3.UP).normalized() * half_width
		if index == 0:
			last_right = right
		var v0 := float(index) / float(count)
		var v1 := float(index + 1) / float(count)
		var rail_v0 := a.z / 8.3
		var rail_v1 := b.z / 8.3
		for k: int in [0, 1, 2, 2, 1, 3]:
			var sign_x := -1.0 if k % 2 == 0 else 1.0
			var uv_x := float(k % 2)
			var is_start := k < 2
			surface.set_uv(Vector2(uv_x, v0 if is_start else v1))
			surface.set_uv2(Vector2(uv_x, rail_v0 if is_start else rail_v1))
			surface.add_vertex((a + last_right * sign_x) if is_start else (b + right * sign_x))
		last_right = right
	return surface.commit()


func _update_switch_fx(time: float) -> void:
	if not _switch_fx_active or _switch_fx_root == null:
		return
	var elapsed := time - _switch_fx_start_time
	if elapsed < 0.0 or elapsed >= _switch_fx_duration:
		clear_turn_prediction()
		return
	var p := clampf(elapsed / maxf(0.01, _switch_fx_duration), 0.0, 1.0)
	var connect_p := smoothstep(0.0, 0.42, p)
	var lock_flash := exp(-pow((p - 0.44) * 11.0, 2.0))
	var fade := smoothstep(0.0, 0.06, p) * (1.0 - smoothstep(0.74, 1.0, p))
	for mat: ShaderMaterial in _switch_fx_mats:
		mat.set_shader_parameter("progress", p)
		mat.set_shader_parameter("connect_progress", connect_p)
		mat.set_shader_parameter("passed_u", p)
		mat.set_shader_parameter("lock_flash", lock_flash)
		mat.set_shader_parameter("fade", fade)
		mat.set_shader_parameter("flow_time", elapsed)
	_switch_target_mesh.position.y = (1.0 - connect_p) * 0.045
	_switch_bridge_mesh.position.y = (1.0 - connect_p) * 0.03
	var start_pop := 0.75 + 0.45 * sin(minf(p / 0.35, 1.0) * PI)
	_switch_start_joint.scale = Vector3(start_pop, 0.16, start_pop)
	_joint_mat_start.albedo_color = Color(1.0, 0.82, 0.52, clampf(0.85 * fade, 0.0, 1.0))
	var end_reveal := smoothstep(0.32, 0.44, p)
	var end_pop := lerpf(0.55, 1.32, end_reveal) - 0.32 * smoothstep(0.46, 0.72, p)
	_switch_end_joint.scale = Vector3(end_pop, 0.16, end_pop)
	var end_col := Color("#68f5c8").lerp(Color.WHITE, lock_flash * 0.85)
	end_col.a = clampf((0.25 + 0.75 * end_reveal) * fade, 0.0, 1.0)
	_joint_mat_end.albedo_color = end_col


# ==============================================================================
# 镜子门双车系统、回归融合与相撞演出
# ==============================================================================

func sync_mirror_state(state: Dictionary) -> void:
	for key: String in [
		"active", "center_lane", "entity_lane", "mirror_lane",
		"makeup_glow", "merging", "merge_progress",
		"surviving_is_mirror", "colliding", "collision_phase",
	]:
		if state.has(key):
			_mirror_state[key] = state[key]
	if not bool(_mirror_state.get("active", false)):
		_reset_mirror_visuals_inactive()


func trigger_mirror_door_fx(prop_id: String) -> void:
	if bool(_prop_decorative.get(prop_id, false)):
		return
	if not _mirror_door_nodes.has(prop_id):
		return
	var entry: Dictionary = _mirror_door_nodes[prop_id]
	var node: Node3D = entry.get("node")
	if not is_instance_valid(node):
		return
	node.visible = true
	_mirror_door_fx[prop_id] = {
		"node": node,
		"elapsed": 0.0,
		"duration": MIRROR_DOOR_FX_DURATION,
		"base_scale": node.scale,
		"materials": entry.get("materials", []),
		"base_colors": entry.get("base_colors", []),
		"door_mat": entry.get("door_mat", null),
	}


func _build_mirror_door(prop_id: String, point: Vector3, kind: String, is_translucent: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "MirrorDoor_" + prop_id.validate_node_name()
	root.position = point
	_props.add_child(root)

	var b1_door_tex: Texture2D = ArtB1.tex("8")
	if b1_door_tex != null:
		var door_mat := StandardMaterial3D.new()
		door_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		door_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		door_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		door_mat.albedo_texture = b1_door_tex
		door_mat.albedo_color = Color(0.92, 0.98, 1.0, 0.96) if kind == "split" else (
			Color(0.75, 0.94, 1.0, 0.56) if is_translucent else Color(1.0, 0.97, 0.92, 1.0)
		)
		var aspect := float(b1_door_tex.get_width()) / maxf(1.0, float(b1_door_tex.get_height()))
		var door_h := 2.75
		var quad := QuadMesh.new()
		quad.size = Vector2(door_h * aspect, door_h)
		var panel := MeshInstance3D.new()
		panel.name = "MirrorDoorArt"
		panel.mesh = quad
		panel.position = Vector3(0.0, door_h * 0.5, 0.0)
		panel.material_override = door_mat
		panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(panel)
		var b1_mats: Array[StandardMaterial3D] = [door_mat]
		var b1_colors: Array[Color] = [door_mat.albedo_color]
		_mirror_door_nodes[prop_id] = {
			"node": root,
			"kind": kind,
			"translucent": is_translucent,
			"materials": b1_mats,
			"base_colors": b1_colors,
			"door_mat": door_mat,
		}
		return root

	var frame_col := Color("#88d9ef") if kind == "split" else (Color("#8fd8ff") if is_translucent else Color("#d9b47a"))
	var pane_col := Color(0.50, 0.94, 1.0, 0.62) if kind == "split" else (
		Color(0.55, 0.88, 1.0, 0.42) if is_translucent else Color(0.95, 0.87, 0.70, 0.96)
	)
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = frame_col
	frame_mat.metallic = 0.65
	frame_mat.roughness = 0.25
	frame_mat.emission_enabled = true
	frame_mat.emission = frame_col * (0.45 if is_translucent or kind == "split" else 0.22)
	frame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	frame_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if is_translucent:
		frame_mat.albedo_color.a = 0.68

	var pane_mat := StandardMaterial3D.new()
	pane_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pane_mat.albedo_color = pane_col
	pane_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pane_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# 左右门柱 + 顶部横梁 + 镜面玻璃
	_box(root, Vector3(0.22, 2.55, 0.26), Vector3(-1.05, 1.28, 0.0), frame_mat)
	_box(root, Vector3(0.22, 2.55, 0.26), Vector3(1.05, 1.28, 0.0), frame_mat)
	_box(root, Vector3(2.38, 0.28, 0.32), Vector3(0.0, 2.58, 0.0), frame_mat)
	_box(root, Vector3(1.88, 2.38, 0.08), Vector3(0.0, 1.24, 0.0), pane_mat)

	# 顶部标识菱晶：分裂门双菱，回归门单菱
	var crest_mat := StandardMaterial3D.new()
	crest_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crest_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	crest_mat.albedo_color = Color("#7ef7ff") if kind == "split" else (Color("#9be7ff", 0.75) if is_translucent else Color("#ffe1a6", 0.98))
	if kind == "split":
		for sx: float in [-0.36, 0.36]:
			var gem := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.24, 0.24, 0.24)
			gem.mesh = box
			gem.position = Vector3(sx, 2.92, 0.0)
			gem.rotation_degrees = Vector3(0.0, 0.0, 45.0)
			gem.material_override = crest_mat
			root.add_child(gem)
	else:
		var gem := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.32, 0.32, 0.32)
		gem.mesh = box
		gem.position = Vector3(0.0, 2.94, 0.0)
		gem.rotation_degrees = Vector3(0.0, 0.0, 45.0)
		gem.material_override = crest_mat
		root.add_child(gem)

	var mats: Array[StandardMaterial3D] = [frame_mat, pane_mat, crest_mat]
	var base_colors: Array[Color] = [frame_mat.albedo_color, pane_mat.albedo_color, crest_mat.albedo_color]
	_mirror_door_nodes[prop_id] = {
		"node": root,
		"kind": kind,
		"translucent": is_translucent,
		"materials": mats,
		"base_colors": base_colors,
	}
	return root


func _update_mirror_door_fx(delta: float) -> void:
	if _mirror_door_fx.is_empty():
		return
	var finished: Array[String] = []
	for prop_id: String in _mirror_door_fx.keys():
		var fx: Dictionary = _mirror_door_fx[prop_id]
		var node: Node3D = fx.get("node")
		if not is_instance_valid(node):
			finished.append(prop_id)
			continue
		fx.elapsed = float(fx.elapsed) + delta
		var p := clampf(float(fx.elapsed) / maxf(0.05, float(fx.duration)), 0.0, 1.0)
		var base_scale: Vector3 = fx.base_scale
		var mats: Array = fx.materials
		var base_colors: Array = fx.base_colors
		var door_mat: StandardMaterial3D = fx.get("door_mat", null)
		if p < 0.42:
			# 消失 1：明灭闪烁 + 轻微蓄力膨胀
			if door_mat != null:
				var tex3: Texture2D = ArtB1.tex("3")
				if tex3 != null:
					door_mat.albedo_texture = tex3
			var u := p / 0.42
			var flicker := 0.45 + 0.55 * absf(sin(u * PI * 5.0))
			var s := lerpf(1.0, 1.18, smoothstep(0.0, 1.0, u))
			node.scale = base_scale * s
			for i in range(mats.size()):
				var mat: StandardMaterial3D = mats[i]
				var bc: Color = base_colors[i]
				var bright := bc.lerp(Color(0.85, 0.98, 1.0, bc.a), 0.55 * flicker)
				bright.a = clampf(bc.a * (0.35 + 0.65 * flicker), 0.0, 1.0)
				mat.albedo_color = bright
		else:
			# 消失 2：快速扩大 + 渐隐消散（总时长 0.85s <= 1.0s）
			if door_mat != null:
				var tex2: Texture2D = ArtB1.tex("2")
				if tex2 != null:
					door_mat.albedo_texture = tex2
			var u := (p - 0.42) / 0.58
			var eased := smoothstep(0.0, 1.0, u)
			var s := lerpf(1.18, 1.88, eased)
			node.scale = base_scale * s
			var alpha_mul := 1.0 - eased
			for i in range(mats.size()):
				var mat: StandardMaterial3D = mats[i]
				var bc: Color = base_colors[i]
				var col := bc.lerp(Color(0.72, 0.96, 1.0, bc.a), 0.4)
				col.a = clampf(bc.a * alpha_mul, 0.0, 1.0)
				mat.albedo_color = col
		if p >= 1.0:
			if door_mat != null:
				var tex8: Texture2D = ArtB1.tex("8")
				if tex8 != null:
					door_mat.albedo_texture = tex8
			node.visible = false
			node.scale = base_scale
			finished.append(prop_id)
	for prop_id: String in finished:
		_mirror_door_fx.erase(prop_id)


func _set_train_mats_params(
	mats: Array[ShaderMaterial],
	tint: Color,
	alpha_scale: float,
	front_fade: float,
	cyan_glow: float,
	flash_white: float
) -> void:
	for mat: ShaderMaterial in mats:
		mat.set_shader_parameter("tint", tint)
		mat.set_shader_parameter("alpha_scale", alpha_scale)
		mat.set_shader_parameter("front_fade", front_fade)
		mat.set_shader_parameter("cyan_glow", cyan_glow)
		mat.set_shader_parameter("flash_white", flash_white)


func _reset_mirror_visuals_inactive() -> void:
	if _train != null:
		_train.visible = true
	if _mirror_train_root != null:
		_mirror_train_root.visible = false
	if _collision_flash_mesh != null:
		_collision_flash_mesh.visible = false
	if _blackout_overlay != null:
		_blackout_overlay.visible = false
		_blackout_overlay.color.a = 0.0
	var glow_on := 0.0
	_set_train_mats_params(_entity_train_mats, Color(1.0, 1.0, 1.0, 1.0), 1.0, 0.0, glow_on, 0.0)
	_set_train_mats_params(_mirror_train_mats, Color(0.76, 0.94, 1.0, 0.56), 1.0, 0.0, 0.0, 0.0)
	if _entity_glow_shell != null:
		_entity_glow_shell.visible = false
	if _mirror_glow_shell != null:
		_mirror_glow_shell.visible = false


func _update_mirror_visuals(time: float, dt: float, location: Vector3, forward: Vector3, drive: float) -> Dictionary:
	var center_x := float(_mirror_state.get("center_lane", 0.0)) * Sequence.LANE_WIDTH
	var entity_x := float(_mirror_state.get("entity_lane", 0.0)) * Sequence.LANE_WIDTH
	var mirror_x := float(_mirror_state.get("mirror_lane", 0.0)) * Sequence.LANE_WIDTH
	var makeup_glow := bool(_mirror_state.get("makeup_glow", false))
	var merging := bool(_mirror_state.get("merging", false))
	var merge_progress := clampf(float(_mirror_state.get("merge_progress", 0.0)), 0.0, 1.0)
	var surviving_is_mirror := bool(_mirror_state.get("surviving_is_mirror", false))
	var colliding := bool(_mirror_state.get("colliding", false))
	var collision_phase := clampf(float(_mirror_state.get("collision_phase", 0.0)), 0.0, 1.0)

	var glow_val := 1.0 if makeup_glow else 0.0
	var entity_tint := Color(1.0, 1.0, 1.0, 1.0)
	var mirror_tint := Color(0.76, 0.94, 1.0, 0.56)
	var entity_alpha := 1.0
	var mirror_alpha := 1.0
	var entity_fade := 0.0
	var mirror_fade := 0.0
	var entity_flash := 0.0
	var mirror_flash := 0.0
	var entity_yaw_extra := 0.0
	var mirror_yaw_extra := 0.0
	var shake := Vector3.ZERO
	var blackout_a := 0.0
	var show_collision_flash := false
	var collision_flash_alpha := 0.0
	var collision_flash_scale := 1.0

	var target_focus_x := center_x

	if colliding:
		# 相撞演出 6 阶段：继续一段(0~0.18) -> 闪烁(0.18~0.36) -> 靠近(0.36~0.58) -> 同时实体化(0.58~0.72) -> 车头相撞(0.72~0.86) -> 画面变暗(0.86~1.0)
		if collision_phase < 0.18:
			pass
		elif collision_phase < 0.36:
			var u := (collision_phase - 0.18) / 0.18
			var blink := 0.45 + 0.55 * absf(sin(u * PI * 7.0))
			entity_alpha = blink
			mirror_alpha = blink
			entity_flash = 0.25 * (1.0 - blink)
			mirror_flash = 0.35 * (1.0 - blink)
		elif collision_phase < 0.58:
			var u := smoothstep(0.0, 1.0, (collision_phase - 0.36) / 0.22)
			var half_gap := maxf(0.45, absf(entity_x - center_x))
			var sign_e := 1.0 if entity_x >= center_x else -1.0
			entity_x = lerpf(entity_x, center_x + sign_e * 0.62, u)
			mirror_x = lerpf(mirror_x, center_x - sign_e * 0.62, u)
			entity_yaw_extra = sign_e * 0.18 * u
			mirror_yaw_extra = -sign_e * 0.18 * u
			var blink := 0.72 + 0.28 * absf(sin(u * PI * 4.0))
			mirror_tint.a = lerpf(0.56, 0.88, u) * blink
		elif collision_phase < 0.72:
			var u := smoothstep(0.0, 1.0, (collision_phase - 0.58) / 0.14)
			var sign_e := 1.0 if entity_x >= center_x else -1.0
			entity_x = center_x + sign_e * lerpf(0.62, 0.48, u)
			mirror_x = center_x - sign_e * lerpf(0.62, 0.48, u)
			entity_yaw_extra = sign_e * 0.24
			mirror_yaw_extra = -sign_e * 0.24
			# 同时实体化
			mirror_tint = mirror_tint.lerp(Color(1.0, 1.0, 1.0, 1.0), u)
			entity_flash = 0.45 * sin(u * PI)
			mirror_flash = 0.65 * sin(u * PI)
		elif collision_phase < 0.86:
			var u := clampf((collision_phase - 0.72) / 0.14, 0.0, 1.0)
			var sign_e := 1.0 if entity_x >= center_x else -1.0
			entity_x = center_x + sign_e * lerpf(0.48, 0.28, smoothstep(0.0, 0.4, u))
			mirror_x = center_x - sign_e * lerpf(0.48, 0.28, smoothstep(0.0, 0.4, u))
			entity_yaw_extra = sign_e * lerpf(0.24, 0.36, u)
			mirror_yaw_extra = -sign_e * lerpf(0.24, 0.36, u)
			mirror_tint = Color(1.0, 1.0, 1.0, 1.0)
			entity_flash = (1.0 - u) * 0.85
			mirror_flash = (1.0 - u) * 0.85
			show_collision_flash = true
			collision_flash_alpha = (1.0 - u) * 0.92
			collision_flash_scale = lerpf(0.6, 2.8, smoothstep(0.0, 1.0, u))
			var amp := (1.0 - u) * 0.42
			shake = Vector3(sin(time * 75.0) * amp, cos(time * 91.0) * amp * 0.7, 0.0)
		else:
			var u := smoothstep(0.0, 1.0, (collision_phase - 0.86) / 0.14)
			var sign_e := 1.0 if entity_x >= center_x else -1.0
			entity_x = center_x + sign_e * 0.28
			mirror_x = center_x - sign_e * 0.28
			entity_yaw_extra = sign_e * 0.36
			mirror_yaw_extra = -sign_e * 0.36
			mirror_tint = Color(1.0, 1.0, 1.0, 1.0)
			blackout_a = u
	elif merging:
		# 回归融合：穿过回归门的车瞬间成为唯一实体，另一车从前往后渐隐消失，镜头平滑回归唯一实体车
		var fade_val := merge_progress * 1.18
		if surviving_is_mirror:
			mirror_tint = Color(1.0, 1.0, 1.0, 1.0)
			mirror_alpha = 1.0
			mirror_fade = 0.0
			entity_fade = fade_val
			target_focus_x = lerpf(center_x, mirror_x, smoothstep(0.0, 1.0, merge_progress))
		else:
			entity_tint = Color(1.0, 1.0, 1.0, 1.0)
			entity_alpha = 1.0
			entity_fade = 0.0
			mirror_fade = fade_val
			target_focus_x = lerpf(center_x, entity_x, smoothstep(0.0, 1.0, merge_progress))

	_train.position.x = entity_x
	if absf(entity_yaw_extra) > 0.0001:
		_train.rotate_y(entity_yaw_extra)

	if _mirror_train_root != null:
		_mirror_train_root.visible = not (merging and not surviving_is_mirror and merge_progress >= 0.99)
		_mirror_train_root.position = Vector3(mirror_x, location.y - fall_depth, location.z)
		_mirror_train_root.look_at(_mirror_train_root.position + forward, Vector3.UP)
		if absf(mirror_yaw_extra) > 0.0001:
			_mirror_train_root.rotate_y(mirror_yaw_extra)
		_mirror_suspension.position = suspension.position
		_mirror_suspension.rotation = Vector3(suspension.rotation.x, 0.0, -suspension.rotation.z)
		if fall_depth > 0.0:
			_mirror_train_root.rotate_object_local(Vector3.RIGHT, -minf(0.72, fall_depth * 0.35))
			_mirror_train_root.rotate_object_local(Vector3.FORWARD, -minf(0.16, fall_depth * 0.04))

	_set_train_mats_params(_entity_train_mats, entity_tint, entity_alpha, entity_fade, 0.0, 0.0)
	_set_train_mats_params(_mirror_train_mats, mirror_tint, mirror_alpha, mirror_fade, 0.0, 0.0)

	if _entity_glow_shell != null:
		_entity_glow_shell.visible = false
	if _mirror_glow_shell != null:
		_mirror_glow_shell.visible = false
	if _collision_flash_mesh != null:
		_collision_flash_mesh.visible = false

	if _blackout_overlay != null:
		_blackout_overlay.visible = blackout_a > 0.005
		_blackout_overlay.color = Color(0.0, 0.0, 0.0, blackout_a)

	if not _camera_follow_initialized or dt <= 0.0:
		_camera_follow_x = target_focus_x
		_camera_follow_initialized = true
	else:
		_camera_follow_x = lerpf(_camera_follow_x, target_focus_x, clampf(dt * 8.5, 0.0, 1.0))

	return {"focus_x": _camera_follow_x, "shake": shake}


# ==============================================================================
# 猫咪帧动画离场 & 杂草碎裂散落 FX（不留车头痕迹）
# ==============================================================================

func _ensure_cat_frames() -> void:
	if not _cat_idle_frames.is_empty() and not _cat_flee_frames.is_empty():
		return
	_cat_idle_frames.clear()
	_cat_flee_frames.clear()
	var b1_idle: Texture2D = ArtB1.tex("cat0")
	if b1_idle != null:
		_cat_idle_frames.append(b1_idle)
	else:
		for i in range(2):
			var path := "res://assets/paint/cat_idle_%d.png" % i
			if ResourceLoader.exists(path):
				_cat_idle_frames.append(load(path))
			else:
				_cat_idle_frames.append(_make_cat_frame("idle", i))
	var b1_flee_loaded := false
	for id: String in ["cat1", "cat2", "cat3"]:
		var t: Texture2D = ArtB1.tex(id)
		if t != null:
			_cat_flee_frames.append(t)
			b1_flee_loaded = true
	if not b1_flee_loaded:
		for i in range(3):
			var path := "res://assets/paint/cat_flee_%d.png" % i
			if ResourceLoader.exists(path):
				_cat_flee_frames.append(load(path))
			else:
				_cat_flee_frames.append(_make_cat_frame("flee", i))


func _make_cat_frame(pose: String, frame_idx: int) -> ImageTexture:
	var img := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var fur := Color("#e9a45c")
	var stripe := Color("#b86b2d")
	var belly := Color("#fff0d4")
	var eye := Color("#1c242b")
	if pose == "idle":
		# 趴卧猫咪（车不来时一直趴着，帧 0/1 轻微动耳摆尾）
		for y in range(24, 42):
			for x in range(10, 38):
				var dx := float(x - 24) / 13.5
				var dy := float(y - 34) / 7.5
				if dx * dx + dy * dy <= 1.0:
					img.set_pixel(x, y, stripe if (x % 6 == 0 and y < 34) else fur)
		# 头部
		for y in range(16, 30):
			for x in range(12, 26):
				if Vector2(x - 19, y - 23).length() <= 6.5:
					img.set_pixel(x, y, fur)
		# 猫耳
		var ear_shift := 1 if frame_idx == 1 else 0
		for dy in range(5):
			for dx in range(-dy / 2, dy / 2 + 1):
				img.set_pixel(15 + dx, 13 + dy + ear_shift, stripe)
				img.set_pixel(23 + dx, 13 + dy, stripe)
		# 眼睛与小鼻
		img.set_pixel(16, 22, eye)
		img.set_pixel(21, 22, eye)
		img.set_pixel(18, 25, Color("#e87b88"))
		# 尾巴微摆
		var tail_y := 32 if frame_idx == 0 else 28
		for tx in range(36, 44):
			img.set_pixel(tx, clampi(tail_y + (tx - 36) / 2, 0, 47), stripe)
	else:
		# 惊吓跃起离场帧序列（弓背 -> 腾空 -> 舒展飞跃）
		var lift := 4 * frame_idx
		for y in range(14, 34):
			for x in range(10, 38):
				var dx := float(x - 24) / 12.0
				var dy := float(y - (25 - lift / 2)) / 6.5
				if dx * dx + dy * dy <= 1.0:
					img.set_pixel(x, y, belly if y > 26 - lift / 2 else fur)
		for y in range(8, 22):
			for x in range(28, 42):
				if Vector2(x - 35, y - (16 - lift / 3)).length() <= 6.0:
					img.set_pixel(x, y, fur)
		img.set_pixel(37, 14 - lift / 3, eye)
		img.set_pixel(33, 14 - lift / 3, eye)
		# 伸展四肢
		for leg in range(7):
			img.set_pixel(clampi(12 - frame_idx + leg / 2, 0, 47), clampi(30 + leg - lift / 2, 0, 47), stripe)
			img.set_pixel(clampi(32 + frame_idx - leg / 2, 0, 47), clampi(28 + leg - lift / 2, 0, 47), stripe)
	return ImageTexture.create_from_image(img)


func _build_cat_prop(prop_id: String, point: Vector3) -> Node3D:
	_ensure_cat_frames()
	var sp := Sprite3D.new()
	sp.name = "CatProp_" + prop_id.validate_node_name()
	sp.texture = _cat_idle_frames[0]
	sp.pixel_size = 0.95 / maxf(1.0, float(sp.texture.get_width()))
	sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sp.position = point
	_props.add_child(sp)
	_cat_nodes[prop_id] = sp
	_cat_states[prop_id] = {
		"fleeing": false,
		"fled": false,
		"elapsed": 0.0,
		"dir": 1.0,
		"origin": point,
		"idle_phase": randf() * TAU,
	}
	return sp


func trigger_cat_flee(prop_id: String, flee_dir: float = 1.0) -> void:
	if bool(_prop_decorative.get(prop_id, false)):
		return
	if not _cat_states.has(prop_id):
		return
	var st: Dictionary = _cat_states[prop_id]
	if bool(st.get("fleeing", false)) or bool(st.get("fled", false)):
		return
	st.fleeing = true
	st.elapsed = 0.0
	st.dir = -1.0 if flee_dir < 0.0 else 1.0
	var sp: Sprite3D = _cat_nodes.get(prop_id)
	if is_instance_valid(sp):
		st.origin = sp.position
		sp.flip_h = float(st.dir) < 0.0
		sp.visible = true


func _update_cats(delta: float) -> void:
	if _cat_states.is_empty():
		return
	for prop_id: String in _cat_states.keys():
		var sp: Sprite3D = _cat_nodes.get(prop_id)
		if not is_instance_valid(sp):
			continue
		var st: Dictionary = _cat_states[prop_id]
		if bool(st.get("fled", false)):
			sp.visible = false
			continue
		if bool(st.get("fleeing", false)):
			st.elapsed = float(st.elapsed) + delta
			var dur := 0.72
			var p := clampf(float(st.elapsed) / dur, 0.0, 1.0)
			var origin: Vector3 = st.origin
			var dir: float = float(st.dir)
			var eased := 1.0 - pow(1.0 - p, 2.0)
			sp.position = Vector3(
				origin.x + dir * eased * 3.25,
				origin.y + sin(p * PI) * 1.48,
				origin.z - p * 1.15
			)
			if not _cat_flee_frames.is_empty():
				var frame_idx := mini(_cat_flee_frames.size() - 1, int(floor(p * float(_cat_flee_frames.size()) * 1.6)) % _cat_flee_frames.size())
				sp.texture = _cat_flee_frames[frame_idx]
				sp.pixel_size = 0.95 / maxf(1.0, float(sp.texture.get_width()))
			sp.modulate.a = 1.0 - smoothstep(0.62, 1.0, p)
			if p >= 1.0:
				st.fleeing = false
				st.fled = true
				sp.visible = false
		else:
			st.idle_phase = float(st.idle_phase) + delta * 2.2
			if not _cat_idle_frames.is_empty():
				var idx := int(floor(float(st.idle_phase))) % _cat_idle_frames.size()
				sp.texture = _cat_idle_frames[idx]
				sp.pixel_size = 0.95 / maxf(1.0, float(sp.texture.get_width()))


func trigger_weed_shatter(prop_id: String) -> void:
	if bool(_prop_decorative.get(prop_id, false)):
		return
	var origin := _train.position + Vector3(0.0, 0.35, -0.3) if _train != null else Vector3.ZERO
	if _prop_nodes.has(prop_id):
		var prop: Node3D = _prop_nodes[prop_id]
		if is_instance_valid(prop):
			origin = prop.global_position
			prop.visible = false
	if _fx_layer == null:
		return
	_ensure_standing_grass_textures()
	for i in range(9):
		var shard := MeshInstance3D.new()
		var quad := QuadMesh.new()
		var sz := randf_range(0.18, 0.34)
		quad.size = Vector2(sz, sz * randf_range(0.7, 1.3))
		shard.mesh = quad
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var leaf_tex: Texture2D
		if not _standing_grass_textures.is_empty():
			leaf_tex = _standing_grass_textures[i % _standing_grass_textures.size()]
		if leaf_tex != null:
			mat.albedo_texture = leaf_tex
			mat.albedo_color = Color(0.88, 1.0, 0.85, 1.0)
		else:
			mat.albedo_color = Color("#4a8d45")
		shard.material_override = mat
		shard.position = origin + Vector3(randf_range(-0.35, 0.35), randf_range(0.0, 0.35), randf_range(-0.2, 0.2))
		shard.rotation_degrees = Vector3(randf_range(-40, 40), randf_range(0, 360), randf_range(-40, 40))
		_fx_layer.add_child(shard)
		var angle := (float(i) / 9.0) * TAU + randf_range(-0.25, 0.25)
		var speed_out := randf_range(2.2, 4.6)
		_fx_particles.append({
			"node": shard,
			"mat": mat,
			"vel": Vector3(cos(angle) * speed_out, randf_range(2.4, 4.8), sin(angle) * speed_out * 0.6 - 1.5),
			"spin": Vector3(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0), randf_range(-9.0, 9.0)),
			"elapsed": 0.0,
			"duration": randf_range(0.48, 0.72),
		})


func _update_fx_particles(delta: float) -> void:
	if _fx_particles.is_empty():
		return
	var i := _fx_particles.size() - 1
	while i >= 0:
		var p: Dictionary = _fx_particles[i]
		var node: Node3D = p.get("node")
		if not is_instance_valid(node):
			_fx_particles.remove_at(i)
			i -= 1
			continue
		p.elapsed = float(p.elapsed) + delta
		var t := clampf(float(p.elapsed) / maxf(0.05, float(p.duration)), 0.0, 1.0)
		var vel: Vector3 = p.vel
		vel.y -= 11.5 * delta
		p.vel = vel
		node.position += vel * delta
		node.rotation += Vector3(p.spin) * delta
		var mat: StandardMaterial3D = p.mat
		mat.albedo_color.a = 1.0 - smoothstep(0.45, 1.0, t)
		if t >= 1.0:
			node.queue_free()
			_fx_particles.remove_at(i)
		i -= 1


# ==============================================================================
# 第二关单轨送客 3D 模式、车站元件与蓝色乘客下车淡出特效
# ==============================================================================

static func _load_b2_tex(id: String) -> Texture2D:
	if _b2_tex_cache.has(id):
		return _b2_tex_cache[id]
	var res_path := "res://assets/b2/" + id + ".png"
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = ResourceLoader.load(res_path) as Texture2D
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var im := Image.load_from_file(abs_path)
			if im != null and not im.is_empty():
				tex = ImageTexture.create_from_image(im)
	_b2_tex_cache[id] = tex
	return tex


func _build_monorail_stage() -> void:
	if _monorail_root == null:
		return
	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color("#4a5c6b")
	beam_mat.metallic = 0.45
	beam_mat.roughness = 0.42
	var beam := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.18, 0.44, 180.0)
	beam.mesh = box
	beam.position = Vector3(0.0, -0.22, -60.0)
	beam.material_override = beam_mat
	_monorail_root.add_child(beam)
	_monorail_beam = beam
	# 顶部导轨金属条（无发光光效）
	var strip_mat := StandardMaterial3D.new()
	strip_mat.albedo_color = Color("#586b7a")
	strip_mat.roughness = 0.65
	_box(_monorail_root, Vector3(0.24, 0.06, 180.0), Vector3(0.0, 0.03, -60.0), strip_mat)
	_monorail_stations_container = Node3D.new()
	_monorail_stations_container.name = "DynamicMonorailStations"
	_monorail_root.add_child(_monorail_stations_container)


func set_monorail_mode(enabled: bool) -> void:
	_monorail_enabled = enabled
	if _monorail_root != null:
		_monorail_root.visible = enabled
	if not enabled:
		_monorail_state.clear()


func sync_monorail_state(state: Dictionary) -> void:
	_monorail_state = state.duplicate(true)
	if state.has("enabled"):
		set_monorail_mode(bool(state.enabled))
	if state.has("stations") and state.stations is Array:
		_sync_dynamic_monorail_stations(state.stations)
	var active_id := str(state.get("active_station_id", ""))
	var lights: Dictionary = state.get("station_lights", {}) if state.get("station_lights") is Dictionary else {}
	for st_id: Variant in _station_light_mats:
		var id_str := str(st_id)
		var lit := id_str == active_id or bool(lights.get(id_str, false))
		_apply_station_light_visual(_station_light_mats[st_id], lit)
	for st_id: Variant in _dynamic_station_light_mats:
		var id_str := str(st_id)
		if lights.has(id_str) or not active_id.is_empty():
			var lit := id_str == active_id or bool(lights.get(id_str, false))
			_apply_station_light_visual(_dynamic_station_light_mats[st_id], lit)


func _build_station_prop(
	prop_id: String,
	point: Vector3,
	side: int,
	lit: bool,
	parent_node: Node3D = null,
	label_text: String = ""
) -> Node3D:
	var target_parent := parent_node if parent_node != null else _props
	var st := Node3D.new()
	st.name = "Station_" + prop_id.validate_node_name()
	st.position = point
	target_parent.add_child(st)
	var s := -1.0 if side < 0 else 1.0
	var plat_x := s * 2.15
	var platform_mat := StandardMaterial3D.new()
	platform_mat.albedo_color = Color("#5b6673")
	platform_mat.roughness = 0.85
	var canopy_mat := StandardMaterial3D.new()
	canopy_mat.albedo_color = Color("#2f4254")
	canopy_mat.roughness = 0.5
	# 站台甲板 + 支柱 + 雨棚
	_box(st, Vector3(2.4, 0.36, 4.6), Vector3(plat_x, 0.18, 0.0), platform_mat)
	_box(st, Vector3(0.16, 2.35, 0.16), Vector3(plat_x + s * 0.75, 1.35, -1.6), canopy_mat)
	_box(st, Vector3(0.16, 2.35, 0.16), Vector3(plat_x + s * 0.75, 1.35, 1.6), canopy_mat)
	_box(st, Vector3(2.55, 0.14, 4.8), Vector3(plat_x, 2.55, 0.0), canopy_mat)
	# 车站指示标识材质（无额外发光球与灯带光效）
	var light_mat := StandardMaterial3D.new()
	light_mat.roughness = 0.8
	_apply_station_light_visual(light_mat, lit)
	# 站台手绘车门贴图（第二大关 PSD 车门内部 + 车门贴图，缺失时自动回退）
	var door_interior_tex := _load_b2_tex("train_door_interior")
	var door_panel_tex := _load_b2_tex("train_door_tex")
	var door_rot_y := (PI * 0.5) if s < 0.0 else (-PI * 0.5)
	if door_interior_tex != null:
		var interior_sp := Sprite3D.new()
		interior_sp.name = "StationDoorInterior"
		interior_sp.texture = door_interior_tex
		interior_sp.pixel_size = 1.95 / maxf(1.0, float(door_interior_tex.get_height()))
		interior_sp.double_sided = true
		interior_sp.shaded = false
		interior_sp.position = Vector3(plat_x - s * 0.86, 1.34, 0.0)
		interior_sp.rotation.y = door_rot_y
		st.add_child(interior_sp)
	if door_panel_tex != null:
		var panel_sp := Sprite3D.new()
		panel_sp.name = "StationDoorPanel"
		panel_sp.texture = door_panel_tex
		panel_sp.pixel_size = 1.98 / maxf(1.0, float(door_panel_tex.get_height()))
		panel_sp.double_sided = true
		panel_sp.shaded = false
		panel_sp.position = Vector3(plat_x - s * 0.94, 1.35, 0.52)
		panel_sp.rotation.y = door_rot_y
		st.add_child(panel_sp)
	if not label_text.is_empty():
		var sign_label := Label3D.new()
		sign_label.text = label_text
		sign_label.font = UI_FONT
		sign_label.font_size = 24
		sign_label.pixel_size = 0.012
		sign_label.modulate = Color("#f3ebd8")
		sign_label.outline_size = 4
		sign_label.outline_modulate = Color("#1b2632")
		sign_label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sign_label.position = Vector3(plat_x, 2.95, 0.0)
		st.add_child(sign_label)
	if parent_node == null:
		_station_nodes[prop_id] = st
		_station_light_mats[prop_id] = light_mat
	else:
		_dynamic_station_nodes[prop_id] = st
		_dynamic_station_light_mats[prop_id] = light_mat
	return st


func _apply_station_light_visual(mat: StandardMaterial3D, lit: bool) -> void:
	if mat == null:
		return
	if lit:
		mat.albedo_color = Color("#72f5ff")
	else:
		mat.albedo_color = Color("#3a4e5c")


func _sync_dynamic_monorail_stations(stations: Array) -> void:
	if _monorail_stations_container == null:
		return
	var seen: Dictionary = {}
	for idx in range(stations.size()):
		var item: Variant = stations[idx]
		if not item is Dictionary:
			continue
		var entry: Dictionary = item
		var st_id := str(entry.get("id", "station_%d" % idx))
		seen[st_id] = true
		var z_val := -float(entry.get("time_sec", 0.0)) * _speed if entry.has("time_sec") else float(entry.get("z", -float(entry.get("position", 0.0))))
		var side := int(entry.get("side", 1))
		var lit := bool(entry.get("light_on", entry.get("lit", entry.get("active", false))))
		var label_text := str(entry.get("label", ""))
		if not _dynamic_station_nodes.has(st_id) or not is_instance_valid(_dynamic_station_nodes[st_id]):
			_build_station_prop(st_id, Vector3(0.0, 0.0, z_val), side, lit, _monorail_stations_container, label_text)
		else:
			var node: Node3D = _dynamic_station_nodes[st_id]
			node.position = Vector3(0.0, 0.0, z_val)
			_apply_station_light_visual(_dynamic_station_light_mats.get(st_id), lit)
	for existing_id: Variant in _dynamic_station_nodes.keys():
		if not seen.has(existing_id):
			var old_node: Node3D = _dynamic_station_nodes[existing_id]
			if is_instance_valid(old_node):
				old_node.queue_free()
			_dynamic_station_nodes.erase(existing_id)
			_dynamic_station_light_mats.erase(existing_id)


func _update_monorail_visuals(location: Vector3) -> void:
	if _monorail_beam != null:
		_monorail_beam.position.z = location.z


func _ensure_passenger_texture() -> void:
	if not _passenger_assets_loaded:
		_passenger_assets_loaded = true
		_passenger_groups.clear()
		var group_ranges := [
			[0, 1, 2, 3],
			[4, 5, 6, 7],
			[8, 9, 10, 11],
		]
		for indices: Array in group_ranges:
			var group_texs: Array[Texture2D] = []
			for idx: int in indices:
				var tex := _load_b2_tex("passenger_%d" % idx)
				if tex != null:
					group_texs.append(tex)
			_passenger_groups.append(group_texs)
	if _passenger_tex != null:
		return
	var img := Image.create(32, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var body_col := Color("#5cc8ff")
	var core_col := Color("#c6f2ff")
	# 头部
	for y in range(4, 16):
		for x in range(10, 22):
			var d := Vector2(x - 16, y - 10).length()
			if d <= 5.2:
				img.set_pixel(x, y, core_col if d < 2.6 else body_col)
	# 身体与双腿剪影
	for y in range(16, 36):
		for x in range(9, 23):
			var half_w := 5.5 if y < 28 else 4.5
			if absf(float(x - 16)) <= half_w:
				img.set_pixel(x, y, core_col if absf(float(x - 16)) < 2.2 else body_col)
	for y in range(36, 46):
		for dx in [-3, -2, 2, 3]:
			img.set_pixel(16 + dx, y, body_col)
	_passenger_tex = ImageTexture.create_from_image(img)


func spawn_passenger_dropoff_fx(side: int = 1) -> void:
	if _fx_layer == null or _train == null:
		return
	_ensure_passenger_texture()
	var s := -1.0 if side < 0 else 1.0
	var base_door_pos := _train.position + Vector3(s * 0.72, 0.78, 1.35)
	# 依美术说明：从左上/右上/下侧三组中各随机抽取 1 个，连续下车 3 次并轻微向下向远位移
	for step_idx in range(3):
		var chosen_tex: Texture2D = null
		var using_real_art := false
		if step_idx < _passenger_groups.size():
			var grp: Array = _passenger_groups[step_idx]
			if not grp.is_empty():
				chosen_tex = grp[randi() % grp.size()]
				using_real_art = true
		if chosen_tex == null:
			chosen_tex = _passenger_tex
		var sp := Sprite3D.new()
		sp.name = "PassengerDropoffFx_%d" % step_idx
		sp.texture = chosen_tex
		sp.pixel_size = (1.08 / maxf(1.0, float(chosen_tex.get_height()))) if using_real_art else 0.022
		sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sp.shaded = false
		sp.modulate = Color(1.0, 1.0, 1.0, 1.0) if using_real_art else Color(0.75, 0.94, 1.0, 1.0)
		var door_pos := base_door_pos + Vector3(0.0, -float(step_idx) * 0.04, float(step_idx) * 0.16)
		sp.position = door_pos
		sp.visible = (step_idx == 0)
		_fx_layer.add_child(sp)
		_passenger_fx_list.append({
			"node": sp,
			"origin": door_pos,
			"side": s,
			"elapsed": 0.0,
			"delay": float(step_idx) * 0.15,
			"duration": 0.92,
			"spread_x": float(step_idx) * 0.18,
			"spread_z": float(step_idx) * 0.24,
		})


func _update_passenger_fx(delta: float) -> void:
	if _passenger_fx_list.is_empty():
		return
	var i := _passenger_fx_list.size() - 1
	while i >= 0:
		var fx: Dictionary = _passenger_fx_list[i]
		var sp: Sprite3D = fx.get("node")
		if not is_instance_valid(sp):
			_passenger_fx_list.remove_at(i)
			i -= 1
			continue
		fx.elapsed = float(fx.elapsed) + delta
		var delay := float(fx.get("delay", 0.0))
		if float(fx.elapsed) < delay:
			sp.visible = false
			i -= 1
			continue
		sp.visible = true
		var active_t := float(fx.elapsed) - delay
		var p := clampf(active_t / maxf(0.05, float(fx.duration)), 0.0, 1.0)
		var origin: Vector3 = fx.origin
		var s: float = float(fx.side)
		var spread_x := float(fx.get("spread_x", 0.0))
		var spread_z := float(fx.get("spread_z", 0.0))
		var step_bob := absf(sin(p * PI * 3.0)) * 0.11
		sp.position = Vector3(
			origin.x + s * smoothstep(0.0, 1.0, p) * (1.85 + spread_x),
			origin.y + step_bob - p * 0.34,
			origin.z + p * (0.72 + spread_z)
		)
		var recede_scale := lerpf(1.0, 0.78, p)
		sp.scale = Vector3.ONE * recede_scale
		sp.modulate.a = 1.0 - smoothstep(0.45, 1.0, p)
		if p >= 1.0:
			sp.queue_free()
			_passenger_fx_list.remove_at(i)
		i -= 1


# ==============================================================================
# 多节编组车厢跟随（无灰色连接件，车厢素材盒紧贴合拢）
# ==============================================================================

const CAR_SPACING := 3.50
var cars: Array[Node3D] = []
var trail: Array[Vector3] = []


func _build_consist() -> void:
	if _train == null or _world == null or not cars.is_empty():
		return
	for i in 2:
		var car := _train.duplicate() as Node3D
		car.name = "ConsistCar_%d" % (i + 1)
		_world.add_child(car)
		car.hide()
		cars.append(car)


func _follow_cars(head: Vector3, heading: Vector3) -> void:
	if cars.is_empty():
		return
	if trail.is_empty() or head.z > trail[0].z + 0.001 or head.distance_to(trail[0]) > 4.0:
		trail.assign([head])
	elif head.distance_to(trail[0]) > 0.035:
		trail.push_front(head)
	while trail.size() > 2 and trail.back().z > head.z + 15.0:
		trail.pop_back()
	for i in cars.size():
		var car := cars[i]
		var p := _history(CAR_SPACING * (i + 1), heading)
		var tail := _history(CAR_SPACING * (i + 1) + 3.48, heading)
		car.visible = _train.visible
		car.position = p - Vector3.UP * fall_depth
		var car_dir := p - tail
		if car_dir.length_squared() > 0.000001:
			car.look_at(car.position + car_dir.normalized(), Vector3.UP)
		if car.get_child_count() > 0:
			car.get_child(0).transform = suspension.transform


func _history(distance: float, heading: Vector3) -> Vector3:
	for k in range(1, trail.size()):
		var length := trail[k - 1].distance_to(trail[k])
		if length >= distance:
			return trail[k - 1].lerp(trail[k], distance / maxf(length, 0.00001))
		distance -= length
	if trail.size() > 1:
		var seg := trail[-2] - trail[-1]
		if seg.length_squared() > 0.000001:
			heading = seg.normalized()
	return trail[-1] - heading * distance






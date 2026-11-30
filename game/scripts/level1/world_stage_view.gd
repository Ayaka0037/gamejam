class_name WorldStageView
extends Node2D

@export var train_nose_contact_anchor: Vector2 = Vector2(661.5, 430.0)

const _ASSET_PROVIDER = preload("res://scripts/core/asset_provider.gd")
const _PERSPECTIVE_MATH = preload("res://scripts/core/perspective_math.gd")
const _CHART_DATA = preload("res://scripts/data/chart_data.gd")
const _PROCEDURAL_TRACK_SCRIPT = preload("res://scripts/level1/procedural_track_layer.gd")
const _TRAIN_DYNAMICS_FX_SCRIPT = preload("res://scripts/level1/train_dynamics_fx.gd")
const _STAGE_3D_SCRIPT = preload("res://scripts/level1/stage_3d_world.gd")

const TRACK_PATH: String = "res://assets/sprites/track/"
const SWITCHMAN_PATH: String = "res://assets/sprites/character/"
const SWITCHMAN_POSITION: Vector2 = Vector2(1050.0, 315.0)
const CONNECT_DURATION: float = 0.40

var _built: bool = false
var _loaded_tex_paths: Dictionary[String, Texture2D] = {}
var _scroll_phase: float = 0.0
var _lever_state: String = "center"
var _hazard_state: String = "normal"
var _connect_time_left: float = 0.0
var _is_moving: bool = false
var _awaiting_first_running_step: bool = false
var _timeline_time_sec: float = 0.0
var _last_chart: _CHART_DATA = null
var _last_resolved_nodes: Dictionary = {}
var _last_resolved_props: Dictionary = {}

var _sub_viewport: SubViewport
var _stage_3d: _STAGE_3D_SCRIPT
var _stage_display: Sprite2D
var _procedural_track_layer: Node2D
var _dynamics_fx: Node2D
var _switchman_layer: Node2D
var _switchman_idle: Sprite2D
var _switchman_lever: Sprite2D
var _lever_textures: Dictionary[String, Texture2D] = {}
var _connect_fx: Sprite2D


func _ready() -> void:
	_ensure_built()


func set_running_visual(is_moving: bool, delta: float) -> void:
	_ensure_built()
	_is_moving = is_moving
	var elapsed: float = maxf(delta, 0.0)
	if is_moving and elapsed > 0.0:
		_awaiting_first_running_step = false
		_scroll_phase += elapsed
	_connect_time_left = maxf(0.0, _connect_time_left - elapsed)
	_stage_3d.advance_animation(elapsed)
	_sync_dynamics(elapsed)
	_update_track_fx()


func get_scroll_phase() -> float:
	return _scroll_phase


func set_scroll_phase_deterministic(song_time_sec: float, chart: _CHART_DATA) -> void:
	_ensure_built()
	_timeline_time_sec = maxf(song_time_sec, 0.0)
	_scroll_phase = _timeline_time_sec
	_awaiting_first_running_step = false
	_hazard_state = "normal"
	_connect_time_left = 0.0
	if _dynamics_fx != null:
		(_dynamics_fx as _TRAIN_DYNAMICS_FX_SCRIPT).clear_burst()
	_last_chart = chart
	_last_resolved_nodes = {}
	_last_resolved_props = {}
	_stage_3d.set_deterministic_state(
		_timeline_time_sec, chart, _last_resolved_nodes, _last_resolved_props
	)
	_sync_dynamics(0.0)
	_update_track_fx()


func sync_procedural_and_fx(
	song_time_sec: float,
	is_running: bool,
	chart: _CHART_DATA,
	resolved_ids: Dictionary,
	delta: float = 0.0
) -> void:
	_ensure_built()
	_last_chart = chart
	_last_resolved_nodes = resolved_ids
	# Starting BGM can expose a sub-frame audio estimate before the first
	# running tick. Keep the departure pose stationary through that handoff.
	var time: float = 0.0 if _awaiting_first_running_step else maxf(song_time_sec, 0.0)
	if time != _timeline_time_sec:
		_scroll_phase = time
	_timeline_time_sec = time
	var procedural := _procedural_track_layer as _PROCEDURAL_TRACK_SCRIPT
	procedural.train_nose_contact_anchor = train_nose_contact_anchor
	procedural.sync_timeline(_timeline_time_sec, _scroll_phase, _lever_state, chart, resolved_ids, _hazard_state)
	_is_moving = is_running
	_stage_3d.sync_timeline(_scroll_phase, chart, resolved_ids, _last_resolved_props)
	_sync_dynamics(delta)


func apply_dynamics_tuning(shake_intensity: float) -> void:
	_ensure_built()
	(_dynamics_fx as _TRAIN_DYNAMICS_FX_SCRIPT).set_tuning(shake_intensity)


func apply_perspective_config(cfg: _PERSPECTIVE_MATH.PerspectiveConfig) -> void:
	_ensure_built()
	_stage_3d.apply_perspective_config(cfg)


func get_perspective_config() -> _PERSPECTIVE_MATH.PerspectiveConfig:
	_ensure_built()
	return _stage_3d.perspective_config


func get_stage_3d() -> _STAGE_3D_SCRIPT:
	_ensure_built()
	return _stage_3d


func get_procedural_track_layer() -> Node2D:
	_ensure_built()
	return _procedural_track_layer


func get_dynamics_fx() -> Node2D:
	_ensure_built()
	return _dynamics_fx


func set_startup_gate_progress(progress: float, visible_flag: bool = true) -> void:
	_ensure_built()
	if not visible_flag and progress >= 1.0 and _stage_3d.is_startup_gate_visible():
		_awaiting_first_running_step = _timeline_time_sec == 0.0
	_stage_3d.set_startup_gate_progress(progress, visible_flag)


func trigger_train_turn(direction: String, target_lane: int) -> void:
	_ensure_built()
	_stage_3d.trigger_train_turn(direction, target_lane)


func set_train_lane_immediate(lane: int) -> void:
	_ensure_built()
	_stage_3d.set_train_lane_immediate(lane)


func set_lever_visual(state: String) -> void:
	_ensure_built()
	_lever_state = state if state == "left" or state == "right" else "center"
	if _switchman_lever != null and _lever_textures.has(_lever_state):
		_switchman_lever.texture = _lever_textures[_lever_state]


func sync_props(
	song_time_sec: float,
	chart: _CHART_DATA,
	resolved_ids: Dictionary,
	resolved_props: Dictionary = {}
) -> void:
	_ensure_built()
	_last_chart = chart
	_last_resolved_nodes = resolved_ids
	_last_resolved_props = resolved_props
	# Gameplay supplies an audio time each frame. After the song ends, only
	# the FX sync continues and the visual clock can keep scrolling.
	_scroll_phase = 0.0 if _awaiting_first_running_step else maxf(song_time_sec, 0.0)
	sync_procedural_and_fx(song_time_sec, _is_moving, chart, resolved_ids)


func trigger_rail_connect_fx() -> void:
	_ensure_built()
	_connect_time_left = CONNECT_DURATION
	(_dynamics_fx as _TRAIN_DYNAMICS_FX_SCRIPT).trigger_connect_burst()
	_update_track_fx()


func set_hazard_state(state: String) -> void:
	_ensure_built()
	if state == _hazard_state:
		return
	_hazard_state = state
	_stage_3d.set_hazard_state(state)
	_sync_dynamics(0.0)
	_update_track_fx()


func get_loaded_texture_count() -> int:
	_ensure_built()
	var merged: Dictionary[String, bool] = {}
	for path: String in _loaded_tex_paths.keys():
		merged[path] = true
	if _stage_3d != null:
		for path: String in _stage_3d.loaded_textures.keys():
			merged[path] = true
	return merged.size()


func get_switchman_position() -> Vector2:
	_ensure_built()
	return _switchman_idle.global_position if _switchman_idle != null else SWITCHMAN_POSITION


func reset_visuals() -> void:
	_ensure_built()
	_scroll_phase = 0.0
	_lever_state = "center"
	_hazard_state = "normal"
	_connect_time_left = 0.0
	_is_moving = false
	_awaiting_first_running_step = false
	_timeline_time_sec = 0.0
	_last_chart = null
	_last_resolved_nodes = {}
	_last_resolved_props = {}
	modulate = Color.WHITE
	_stage_3d.reset_visuals()
	(_procedural_track_layer as _PROCEDURAL_TRACK_SCRIPT).reset_state()
	(_dynamics_fx as _TRAIN_DYNAMICS_FX_SCRIPT).reset_state()
	set_lever_visual("center")
	_update_track_fx()


func _ensure_built() -> void:
	if _built:
		return
	_built = true

	# T3 & T4: 真实 Godot 3D 舞台（通过 1323x959 SubViewport 渲染 3D 列车、三轨道直轨、循环地面、两侧景物与开场黄色闸门）
	_sub_viewport = SubViewport.new()
	_sub_viewport.name = "Stage3DViewport"
	_sub_viewport.size = Vector2i(int(_PERSPECTIVE_MATH.VIEWPORT_SIZE.x), int(_PERSPECTIVE_MATH.VIEWPORT_SIZE.y))
	_sub_viewport.own_world_3d = true
	_sub_viewport.transparent_bg = false
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_sub_viewport)

	_stage_3d = _STAGE_3D_SCRIPT.new()
	_stage_3d.name = "Stage3DWorld"
	_sub_viewport.add_child(_stage_3d)
	_stage_3d.ensure_built()

	_stage_display = Sprite2D.new()
	_stage_display.name = "Stage3DDisplay"
	_stage_display.centered = false
	_stage_display.position = Vector2.ZERO
	_stage_display.z_index = 0
	_stage_display.texture = _sub_viewport.get_texture()
	add_child(_stage_display)

	var procedural := _PROCEDURAL_TRACK_SCRIPT.new()
	procedural.name = "ProceduralTrackLayer"
	procedural.z_index = 15
	procedural.train_nose_contact_anchor = train_nose_contact_anchor
	_procedural_track_layer = procedural
	add_child(_procedural_track_layer)

	_switchman_layer = _add_layer("SwitchmanLayer", 30)
	_build_switchman(_switchman_layer)

	var fx_layer := _add_layer("TrackFxLayer", 35)
	_connect_fx = _add_sprite(fx_layer, _load_stage_tex(TRACK_PATH + "track_connect_fx.png"))

	var dynamics := _TRAIN_DYNAMICS_FX_SCRIPT.new()
	dynamics.name = "TrainDynamicsFx"
	dynamics.z_index = 45
	_dynamics_fx = dynamics
	add_child(_dynamics_fx)

	reset_visuals()


func _build_switchman(layer: Node2D) -> void:
	# T1: 常规行驶时扳道工小人保持稳态静止不动，仅响应拉杆方向切图
	# The platform sits above the spread of the rails even at the leftmost camera pose.
	layer.position = SWITCHMAN_POSITION
	layer.scale = Vector2.ONE * 0.78
	var console := _add_sprite(
		layer, _load_stage_tex(SWITCHMAN_PATH + "switchman_console_base.png")
	)
	console.position = Vector2(0.0, 32.0)
	console.scale = Vector2.ONE * 0.85

	var idle_tex: Texture2D = _load_stage_tex(SWITCHMAN_PATH + "switchman_idle_01.png")
	_switchman_idle = _add_sprite(layer, idle_tex)
	_switchman_idle.position = Vector2(18.0, -55.0)
	_switchman_idle.scale = Vector2.ONE * 0.82

	for state: String in ["center", "left", "right"]:
		_lever_textures[state] = _load_stage_tex(
			SWITCHMAN_PATH + "switchman_lever_%s.png" % state
		)
	_switchman_lever = _add_sprite(layer, _lever_textures["center"])
	_switchman_lever.position = Vector2(-26.0, -4.0)
	_switchman_lever.scale = Vector2.ONE * 0.82


func _sync_dynamics(delta: float) -> void:
	var dynamics := _dynamics_fx as _TRAIN_DYNAMICS_FX_SCRIPT
	dynamics.sync_timeline(_timeline_time_sec, _hazard_state, delta)
	# T1: 常规行驶时舞台画面零抖动；仅掉崖黑屏时响应暗色
	if _hazard_state == "blackout":
		modulate = Color(0.08, 0.09, 0.12)
	else:
		modulate = Color.WHITE


func _update_track_fx() -> void:
	_connect_fx.visible = _connect_time_left > 0.0 and _connect_fx.texture != null
	if not _connect_fx.visible:
		return
	_connect_fx.position = _stage_3d.get_train_contact_screen_position() \
		if _stage_3d.is_inside_tree() else train_nose_contact_anchor
	var opacity: float = _connect_time_left / CONNECT_DURATION
	_connect_fx.modulate = Color(1.0, 1.0, 1.0, opacity)
	_connect_fx.scale = Vector2.ONE * lerpf(0.66, 0.36, opacity)


func _load_stage_tex(path: String, prefer_source: bool = false) -> Texture2D:
	var texture: Texture2D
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

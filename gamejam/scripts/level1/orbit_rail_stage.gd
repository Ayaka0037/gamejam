extends SubViewportContainer

const Sequence = preload("res://scripts/data/rail_sequence.gd")
const RenderQuality = preload("res://scripts/core/render_quality.gd")
const SWITCH_FX_SHADER = preload("res://scripts/level1/rail_switch_fx.gdshader")
const RADIUS := 8.0
const SWITCH_FX_DURATION := 1.0

var _view: SubViewport
var _world: Node3D
var _camera: Camera3D
var _train: Node3D
var _rails: Node3D
var _props: Node3D
var _roses: Node3D
var _rose_nodes: Dictionary = {}
var _roadside_roses: Array[Node3D] = []
var _roses_signature: String = ""
var _rose_bloom_tex: ImageTexture
var _rose_thorn_tex: ImageTexture
var _gap_meshes: Dictionary = {}
var _deck_meshes: Dictionary = {}
var _gap_sections: Dictionary = {}
var _free_lane := 0
var floors: Array[Node3D] = []
var verge := ShaderMaterial.new()
var gravel: ShaderMaterial
var suspension := Node3D.new()
var chunks := {}
var last_block := -99999
const BLOCK := 32.0

var _gravel := StandardMaterial3D.new()
var _buried_rail := StandardMaterial3D.new()
var _section_bands: Array[Dictionary] = []
var _broken_meshes: Dictionary = {}
var _prop_nodes: Dictionary = {}
var _prop_gaps: Dictionary = {}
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
	var ambient := WorldEnvironment.new()
	ambient.environment = Environment.new()
	ambient.environment.background_mode = Environment.BG_COLOR
	ambient.environment.background_color = Color("#090d19")
	ambient.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambient.environment.ambient_light_color = Color("#c6edff")
	ambient.environment.ambient_light_energy = 0.65
	_world.add_child(ambient)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-60, -22, 0)
	light.light_color = Color("#91d6ec")
	light.light_energy = 1.2
	_world.add_child(light)
	_build_train()
	_build_gate()
	_build_switch_fx()


func set_rendering(active: bool) -> void:
	visible = active
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED


func set_render_scale(scale: int) -> void:
	stretch_shrink = clampi(scale, 1, 3)


func set_free_lane(lane: int) -> void:
	_free_lane = lane


func invalidate() -> void:
	_dirty = true


func sync(chart: RefCounted, time: float, decisions: Dictionary, contacts: Dictionary, preview: bool, preview_lane: int, override_pose: Vector3, perspective: RefCounted, override_pan: Vector2) -> void:
	var sequence: RefCounted = chart.rail_sequence
	_speed = sequence.speed_mps
	if _dirty or _source != sequence:
		var parts: Array = []
		for prop: RefCounted in chart.track_props:
			parts.append([prop.id, prop.time_sec, prop.lane, prop.prop_type, prop.rail_section])
		for cue: RefCounted in chart.nodes:
			parts.append([cue.id, cue.time_sec, cue.direction, cue.part_id])
		for track: RefCounted in chart.visual_tracks:
			parts.append([track.start_sec, track.end_sec, track.lane, track.style])
		var signature: int = hash([sequence.sections, sequence.events, sequence.modes, sequence.map_authored, _speed, parts, chart.get_effective_duration_sec()])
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
	var traversing_freely: bool = sequence.mode_at(time) == "free"
	if traversing_freely:
		var lane := int(section.from) if preview and not section.is_empty() else _free_lane
		location.x = float(lane) * Sequence.LANE_WIDTH
	if sequence.sections.is_empty() or traversing_freely:
		if preview or time <= 0.0 or time < _last_time:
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
	if preview or time < _switch_fx_start_time - 0.02:
		clear_turn_prediction()
	_last_time = time
	if fall_depth > 0.0 and fall_anchor.is_finite():
		location = fall_anchor
	for floor_piece in floors:
		floor_piece.position.x = roundf(location.x / 8.0)*8.0
	_stream(-location.z)
	_train.position = location
	_train.look_at(location + forward, Vector3.UP)
	map_position = location
	_train.position.y -= fall_depth
	var travel := time*_speed
	var drive := smoothstep(0.0,2.0,travel) if fall_depth<=0.0 else 0.0
	var turn_bank := clampf(forward.x * 0.16, -0.075, 0.075) * drive
	suspension.position.y = drive*(0.014*sin(travel*3.1)+0.007*sin(travel*5.7))
	suspension.rotation = Vector3(0.003*sin(travel*2.7),0,0.006*sin(travel*1.8+0.3) - turn_bank)*drive
	if fall_depth > 0.0:
		_train.rotate_object_local(Vector3.RIGHT, -minf(0.72, fall_depth * 0.35))
		_train.rotate_object_local(Vector3.FORWARD, minf(0.16, fall_depth * 0.04))
	var focus := location + Vector3.UP * 1.04
	var yaw := deg_to_rad(pose.x)
	var pitch := deg_to_rad(pose.y)
	var orbit := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	_camera.position = focus + orbit * RADIUS
	_camera.look_at(focus, Vector3.UP)
	var pan: Vector2 = override_pan if override_pan.is_finite() else sequence.camera_pan(time)
	_camera.position += _camera.basis.x * pan.x + _camera.basis.y * pan.y
	_camera.fov = pose.z
	var lean := clampf(forward.dot(_camera.global_basis.x),-1.0,1.0)
	var shift := Vector2(lean*0.052-pan.x*0.023, (pose.y-22.0)*0.0012+pan.y*0.02)
	verge.set_shader_parameter("shift",shift.clamp(Vector2(-0.10,-0.095),Vector2(0.10,0.095)))
	verge.set_shader_parameter("zoom",clampf(tan(deg_to_rad(pose.z*0.5))/tan(deg_to_rad(29.0)),0.78,1.18))
	verge.set_shader_parameter("train_x",location.x)
	if gravel:
		for key in ["train_x","shift","zoom"]: gravel.set_shader_parameter(key,verge.get_shader_parameter(key))
	map_gaps.clear()
	for event_key: Variant in _gap_meshes:
		var gap: Node3D = _gap_meshes[event_key]
		var outcome: String = decisions.get(event_key, "")
		gap.visible = outcome != "miss"
		_deck_meshes[event_key].visible = outcome == "hit"
		_deck_meshes[event_key].position.x = location.x
		_broken_meshes[event_key].position.x = location.x if absf(location.x)>24.0 else 0.0
		_broken_meshes[event_key].visible = outcome == "miss"
		if outcome == "miss":
			var missing: Dictionary = _gap_sections[event_key]
			map_gaps[Sequence.section_id(missing)] = true
	for prop_id: Variant in _prop_nodes:
		var prop: Node3D = _prop_nodes[prop_id]
		prop.visible = absf(prop.position.z-location.z)<96.0 and contacts.get(prop_id, "") != "hit" and (
			not _prop_gaps.has(prop_id) or decisions.get(_prop_gaps[prop_id], "") != "miss")
	for rose_node: Node3D in _roadside_roses:
		if is_instance_valid(rose_node):
			rose_node.visible = absf(rose_node.position.z - location.z) < 96.0
	_update_switch_fx(time)


func sync_gardening_roses(enabled: bool, roses: Array[Dictionary], resolved_rose_ids: Dictionary) -> void:
	if _roses == null:
		return
	if not enabled:
		if not _rose_nodes.is_empty() or not _roadside_roses.is_empty():
			_clear_roses()
		_roses.visible = false
		return
	_roses.visible = true
	var sig := "%d:%d" % [roses.size(), roundi(_speed * 10.0)]
	if sig != _roses_signature:
		_roses_signature = sig
		_rebuild_roses(roses)
	for rose_id: Variant in _rose_nodes:
		var node: Node3D = _rose_nodes[rose_id]
		if is_instance_valid(node):
			node.visible = resolved_rose_ids.get(rose_id, "") != "hit"


func _clear_roses() -> void:
	_rose_nodes.clear()
	_roadside_roses.clear()
	_roses_signature = ""
	if _roses != null:
		for child in _roses.get_children():
			_roses.remove_child(child)
			child.queue_free()


func _ensure_rose_textures() -> void:
	if _rose_bloom_tex != null and _rose_thorn_tex != null:
		return
	_rose_bloom_tex = _make_rose_texture(Color("#e83b64"), Color("#ff8fa8"), Color("#2c7a47"))
	_rose_thorn_tex = _make_rose_texture(Color("#8c2246"), Color("#c75678"), Color("#274d34"))


func _make_rose_texture(petal_dark: Color, petal_light: Color, stem_col: Color) -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(16, 31):
		img.set_pixel(15, y, stem_col)
		img.set_pixel(16, y, stem_col)
	for x in range(10, 15):
		img.set_pixel(x, 22, stem_col)
		img.set_pixel(x, 23, stem_col)
	for x in range(17, 22):
		img.set_pixel(x, 24, stem_col)
		img.set_pixel(x, 25, stem_col)
	for y in range(4, 18):
		for x in range(8, 24):
			var dx := float(x - 16)
			var dy := float(y - 11)
			var dist := sqrt(dx * dx + dy * dy)
			if dist <= 7.2:
				var c := petal_light if dist < 3.6 else petal_dark
				img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _rebuild_roses(roses: Array[Dictionary]) -> void:
	_clear_roses()
	_ensure_rose_textures()
	for entry: Dictionary in roses:
		var rose_id := str(entry.get("id", ""))
		var t := float(entry.get("time_sec", 0.0))
		var lane := int(entry.get("lane", 0))
		var is_thorn := str(entry.get("kind", "bloom")) == "thorn"
		var pos := Vector3(float(lane) * Sequence.LANE_WIDTH, 0.42, -t * _speed)
		var sp := Sprite3D.new()
		sp.texture = _rose_thorn_tex if is_thorn else _rose_bloom_tex
		sp.pixel_size = 0.024
		sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sp.position = pos
		_roses.add_child(sp)
		_rose_nodes[rose_id] = sp
		# 花园路两侧同步点缀装饰玫瑰
		for side: float in [-1.0, 1.0]:
			var decor := Sprite3D.new()
			decor.texture = _rose_bloom_tex
			decor.pixel_size = 0.026
			decor.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			decor.position = Vector3(side * (Sequence.LANE_WIDTH * 1.9 + 1.2), 0.48, -t * _speed + side * 1.1)
			_roses.add_child(decor)
			_roadside_roses.append(decor)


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
	_gap_sections.clear()
	_section_bands.clear()
	floors.clear()
	chunks.clear()
	last_block = -99999
	_prop_nodes.clear()
	_prop_gaps.clear()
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
		point.y = 1.08 if prop.prop_type == "bat" else 0.32
		_prop_nodes[prop.id] = _sprite("res://assets/paint/raw77.png" if prop.prop_type=="weed" else "missing:"+prop.prop_type, point, 0.67)
	for cue: RefCounted in chart.nodes:
		var lane := -1 if cue.direction == "left" else 1
		_sprite("res://assets/paint/A22.png",
			Vector3(lane * Sequence.LANE_WIDTH, 1.05, -cue.time_sec * _speed), 1.6)


func _legacy_rail_sections(chart: RefCounted, last_tick: int) -> Array[Dictionary]:
	var sections: Array[Dictionary] = []
	for lane: int in [-1, 0, 1]:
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
	var end_cap := ink("A14")
	for edge: int in [0, 1]:
		var time := int(section.start) * Sequence.STEP if edge == 0 else Sequence.section_end(section)
		var into_gap := -1.0 if edge == 0 else 1.0
		_box(broken, Vector3(96.0, 4.5, 0.16), Vector3(0, -2.36, -time * _speed), end_cap)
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


func _world_point(section: Dictionary, time: float) -> Vector3:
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
		_box(overlay, Vector3(96.0, 0.28, (end - start) * _speed), Vector3(0, -0.217, -(start + end) * 0.5 * _speed), deck)
		_deck_meshes[tick] = overlay
		_broken_meshes[tick] = _build_failed_gap(section, sections)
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
		verge.set_shader_parameter("left_blades",preload("res://assets/rig/l.png"))
		verge.set_shader_parameter("right_blades",preload("res://assets/rig/r.png"))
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
		var begin := block*BLOCK/_speed
		var end := (block+1)*BLOCK/_speed
		for band:Dictionary in _section_bands:
			if band.end<=begin or band.start>=end or band.free: continue
			var chunk := Node3D.new()
			band.parent.add_child(chunk)
			chunks[block].append(chunk)
			for section:Dictionary in map_sections:
				var a := maxf(begin,maxf(band.start,int(section.start)*Sequence.STEP))
				var b := minf(end,minf(band.end,Sequence.section_end(section)))
				if b>a: _build_rail(chunk,section,a,b,false)

func _build_rail(parent: Node3D, section: Dictionary, start: float, end: float, buried: bool) -> void:
	var count := maxi(1, ceili((end - start) / 0.12))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last_right := Vector3.ZERO
	for index in count:
		var t := lerpf(start,end,float(index)/count)
		var u := lerpf(start,end,float(index+1)/count)
		var a := _world_point(section,t)+Vector3.UP*0.08
		var b := _world_point(section,u)+Vector3.UP*0.08
		var right := (b-a).normalized().cross(Vector3.UP)*0.83
		if index == 0: last_right = right
		for k in [0,1,2,2,1,3]:
			var sign_x := -1.0 if k%2==0 else 1.0
			surface.set_uv(Vector2(k%2,-(t if k<2 else u)*_speed/8.3))
			surface.add_vertex(a+last_right*sign_x if k<2 else b+right*sign_x)
		last_right = right
	var mesh := MeshInstance3D.new()
	mesh.mesh = surface.commit()
	mesh.material_override = ink("rail")
	if buried: mesh.position.y = -0.12
	parent.add_child(mesh)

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
	_world.add_child(_train)
	_train.add_child(suspension)
	_face("front",Vector2(1.27,1.51),Vector3(0,0.87,-0.04),Vector3(0,180,0))
	_face("back",Vector2(1.27,1.51),Vector3(0,0.87,3.48),Vector3.ZERO)
	_face("joined",Vector2(1.27,3.6),Vector3(0,1.55,1.72),Vector3(-90,0,0))
	for side in [-1,1]:
		_face("side",Vector2(3.64,1.53),Vector3(0.57*side,0.87,1.72),Vector3(0,90*side,0))

func _face(id:String,dimensions:Vector2,at:Vector3,angles:Vector3):
	var panel := MeshInstance3D.new()
	var plane := QuadMesh.new()
	plane.size = dimensions
	panel.mesh = plane
	panel.position = at
	panel.rotation_degrees = angles
	panel.material_override = ink(id)
	suspension.add_child(panel)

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
	_switch_fx_root.add_child(inst)
	return inst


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

	_switch_orig_mesh.mesh = _build_ribbon_mesh(orig_pts, 0.88, 0.105)
	_switch_target_mesh.mesh = _build_ribbon_mesh(target_pts, 0.90, 0.115)
	_switch_bridge_mesh.mesh = _build_ribbon_mesh(bridge_pts, 0.86, 0.125)
	_switch_traj_mesh.mesh = _build_ribbon_mesh(traj_pts, 0.50, 0.16)
	_switch_start_joint.position = bridge_pts[0] + Vector3.UP * 0.13
	_switch_end_joint.position = bridge_pts[bridge_pts.size() - 1] + Vector3.UP * 0.13
	_switch_fx_start_time = t0
	_switch_fx_duration = SWITCH_FX_DURATION
	_switch_fx_active = true
	_switch_fx_root.visible = true
	_update_switch_fx(t0)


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





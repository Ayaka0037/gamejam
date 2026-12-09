class_name ChartLoader
extends RefCounted

const Chart = preload("res://scripts/data/chart_data.gd")
const AudioClockScript = preload("res://scripts/core/audio_clock.gd")
const LEVEL3_BGM_PATH := "res://assets/audio/bgm/level3_bgm.mp3"
const JUDGMENT_MODE: String = "dual_match_direction_and_slot"
const SCOREBOARD_ANCHOR: String = "top_right_below_combo"
const CHART_DIRECTORY := "user://charts"


class LoadResult extends RefCounted:
	var ok: bool = false
	var data: Chart
	var errors: PackedStringArray = []
	var warnings: PackedStringArray = []
	var source_path: String = ""


static func slot_path(slot: int) -> String:
	if slot == 0:
		return CHART_DIRECTORY + "/tutorial_chart.json"
	if slot < 1 or slot > 4:
		return ""
	return CHART_DIRECTORY + "/slot_%d.json" % slot


static func load_slot(slot: int, include_builtin := true) -> LoadResult:
	var path := slot_path(slot)
	var failure := LoadResult.new()
	if path.is_empty():
		failure.errors.append("无效的谱面槽位：%d" % slot)
		return failure
	var candidates: PackedStringArray = [path]
	if slot == 0:
		candidates.append("user://level1_tutorial_chart.json")
	else:
		var filename := "level%d_chart.json" % slot
		if slot == 4:
			candidates.append("user://level4_chart_v2.json")
		elif slot != 3:
			candidates.append("user://" + filename)
		if include_builtin:
			candidates.append("res://data/" + filename)
	for candidate: String in candidates:
		if not FileAccess.file_exists(candidate):
			continue
		if failure.source_path.is_empty():
			failure.source_path = candidate
		var loaded := load_from_file(candidate)
		if loaded.ok:
			if not failure.errors.is_empty():
				push_warning("谱面读取已回退到 %s · %s" % [candidate, "；".join(failure.errors)])
			loaded.warnings.append_array(failure.errors)
			return loaded
		failure.errors.append_array(loaded.errors)
	if failure.errors.is_empty():
		failure.errors.append("第 %d 槽没有可读取的谱面" % slot)
	return failure


static func save_slot(chart: Chart, slot: int, warnings: Array[String] = []) -> Error:
	var path := slot_path(slot)
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CHART_DIRECTORY))
	if error != OK:
		return error
	if chart != null:
		_warn_about_departure_inputs(chart, warnings)
	error = save_to_file(chart, path, warnings)
	if error != OK:
		warnings.push_front("无法写入 %s（%s）" % [path, error_string(error)])
	return error


static func prop_requires_input(prop: Chart.TrackPropData) -> bool:
	return prop.prop_type not in ["station", "decor"] \
		and not bool(prop.ext.get("decorative", false)) \
		and (prop.prop_type != "weed" or prop.shatterable)


static func _warn_about_departure_inputs(chart: Chart, warnings: Array[String]) -> void:
	var limit := chart.get_first_input_time_sec()
	var count := 0
	for note: Chart.ChartNodeData in chart.nodes:
		count += int(note != null and note.time_sec < limit and not Chart.is_startup_gate_part(note.part_id))
	for event: Dictionary in chart.rail_sequence.active_events():
		count += int(int(event.pick_tick) * chart.rail_sequence.STEP < limit)
	for prop: Chart.TrackPropData in chart.track_props:
		count += int(prop != null and prop.time_sec < limit and prop_requires_input(prop))
	var beat_sec := chart.get_beat_sec()
	for node: Dictionary in chart.dropoff_nodes:
		if str(node.get("node_type", "")) in ["forward", "backward"]:
			count += int(float(node.get("target_beat", 0.0)) * beat_sec < limit)
	for turn: Dictionary in chart.home_turns:
		if str(turn.get("actor", "")) == "player":
			count += int(float(turn.get("time_sec", turn.get("start_sec", 0.0))) < limit)
	if count > 0:
		warnings.append("发车保护区内有 %d 个操作器件（%.3f 秒前），行车会跳过判定" % [count, limit])


static func load_from_file(path: String) -> LoadResult:
	var result: LoadResult = LoadResult.new()
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		result.errors.append("无法打开谱面 %s（错误码 %d）" % [path, FileAccess.get_open_error()])
		return result

	var source: String = file.get_as_text()
	file.close()
	var json: JSON = JSON.new()
	if json.parse(source) != OK:
		result.errors.append("%s 第 %d 行 JSON 解析失败：%s" % [
			path, json.get_error_line(), json.get_error_message()
		])
		return result
	var parsed := parse_dict(json.data)
	parsed.source_path = path
	if not parsed.ok:
		parsed.errors.append("谱面格式无效：%s" % path)
	return parsed


static func parse_dict(raw: Variant) -> LoadResult:
	var result: LoadResult = LoadResult.new()
	if not raw is Dictionary:
		result.errors.append("谱面根结构必须是对象")
		return result

	var fields: Dictionary = raw
	if not (fields.has("level_id") or fields.has("nodes") or fields.has("home_turns")
			or fields.has("dropoff_nodes") or fields.has("rail_sequence")):
		result.errors.append("未找到有效谱面字段")
		return result
	var chart: Chart = Chart.new()
	chart.schema_version = _integer(fields, "schema_version", "", result)
	if chart.schema_version != 1:
		result.warnings.append("schema_version 必须为 1")
		chart.schema_version = 1
	var level_id := _nonempty_string(fields, "level_id", "", result)
	if not level_id.is_empty():
		chart.level_id = level_id
	var station_name := _nonempty_string(fields, "station_name", "", result)
	if not station_name.is_empty():
		chart.station_name = station_name
	if fields.has("chart_mode"):
		chart.chart_mode = _nonempty_string(fields, "chart_mode", "", result)
		if not chart.chart_mode.is_empty() and chart.chart_mode not in Chart.VALID_CHART_MODES:
			result.warnings.append("chart_mode 必须为 %s 之一" % "/".join(Chart.VALID_CHART_MODES))
	elif chart.level_id == "level_3_duty_room":
		chart.chart_mode = "home_turns"
	if chart.chart_mode not in Chart.VALID_CHART_MODES:
		chart.chart_mode = "drive"
	var bgm: Variant = fields.get("bgm_path")
	chart.bgm_path = bgm if bgm is String else ""
	if not bgm is String or (not chart.bgm_path.is_empty() and not _is_valid_bgm_path(chart.bgm_path)):
		result.warnings.append("bgm_path 必须是有效音频路径")
		chart.bgm_path = ""
	chart.audio_offset_sec = _number(fields, "audio_offset_sec", "", result, 0.0)
	if fields.has("duration_sec"):
		var dur: float = _number(fields, "duration_sec", "", result)
		if is_finite(dur) and dur < 0.0:
			result.warnings.append("duration_sec 必须大于或等于 0")
		chart.duration_sec = maxf(dur, 0.0) if is_finite(dur) else 0.0
	if chart.chart_mode == "home_turns":
		# Legacy Level 3 charts used duration_sec as a playback cap.
		var length := AudioClockScript.probe_audio_duration(chart.bgm_path if not chart.bgm_path.is_empty() else LEVEL3_BGM_PATH)
		if length > 0.0:
			chart.duration_sec = length + maxf(0.0, -chart.audio_offset_sec)
	if fields.has("start_time_sec"):
		chart.start_time_sec = _number(fields, "start_time_sec", "", result)
		if is_finite(chart.start_time_sec):
			if chart.start_time_sec < 0.0:
				result.warnings.append("start_time_sec 必须大于或等于 0")
			elif chart.start_time_sec > Chart.MAX_START_TIME_SEC:
				result.warnings.append("start_time_sec 不能超过 %.0f 秒" % Chart.MAX_START_TIME_SEC)
			elif chart.duration_sec > 0.0 and chart.start_time_sec > chart.duration_sec:
				result.warnings.append("start_time_sec 不能超过谱面时长")
	chart.start_time_sec = _clamp_time(chart.start_time_sec, Chart.MAX_START_TIME_SEC)
	chart.start_time_sec = _clamp_time(chart.start_time_sec, chart.duration_sec)
	chart.judgment_mode = _nonempty_string(fields, "judgment_mode", "", result)
	if chart.judgment_mode != JUDGMENT_MODE:
		result.warnings.append("judgment_mode 必须为 %s" % JUDGMENT_MODE)
		chart.judgment_mode = JUDGMENT_MODE

	_parse_timing(fields.get("timing"), chart.timing, result)
	_parse_bpm(fields, chart, result)
	_parse_scoring(fields.get("scoring"), chart.scoring, result)
	if fields.has("perspective") and fields["perspective"] is Dictionary:
		chart.perspective = (fields["perspective"] as Dictionary).duplicate(true)
	_parse_nodes(fields.get("nodes"), chart, result)
	if fields.has("segments"):
		_parse_segments(fields.get("segments"), chart, result)
	if fields.has("visual_tracks"):
		_parse_visual_tracks(fields.get("visual_tracks"), chart, result)
	if fields.has("metronome_segments"):
		chart.metronome_segments_authored = true
		_parse_metronome_segments(fields.get("metronome_segments"), chart, result)
	if fields.has("track_props"):
		_parse_track_props(fields.get("track_props"), chart, result)
	if fields.has("bound_events"):
		_parse_bound_events(fields.get("bound_events"), chart, result)
	if fields.has("dropoff_nodes"):
		_parse_dropoff_nodes(fields.get("dropoff_nodes"), chart, result)
	if fields.has("home_turns"):
		_parse_home_turns(fields.get("home_turns"), chart, result)
	_parse_cues(fields.get("dialogue_cues", []), chart.dialogue_cues, "dialogue_cues", chart.duration_sec, result)
	_parse_cues(fields.get("timeline_cues", []), chart.timeline_cues, "timeline_cues", chart.duration_sec, result)
	if fields.has("rail_sequence"):
		var rail_warnings: Array[String] = []
		if not chart.rail_sequence.from_dict(fields.rail_sequence, rail_warnings, chart.duration_sec):
			result.warnings.append("rail_sequence 格式无效")
		result.warnings.append_array(PackedStringArray(rail_warnings))
	chart.sort_nodes_and_segments()
	result.warnings.append_array(chart.validate_rail_sequence(chart.get_effective_duration_sec()))
	result.ok = true
	result.data = chart
	return result


static func to_dict(chart: Chart) -> Dictionary:
	if chart == null:
		return {}
	var timing_dict: Dictionary = {
		"judge_window_sec": chart.timing.judge_window_sec,
		"note_lead_time_sec": chart.timing.note_lead_time_sec,
		"slot_step_sec": chart.timing.slot_step_sec,
		"cliff_fall_duration_sec": chart.timing.cliff_fall_duration_sec,
		"blackout_duration_sec": chart.timing.blackout_duration_sec,
		"recover_duration_sec": chart.timing.recover_duration_sec,
	}
	var scoring_dict: Dictionary = {
		"default_score_add": chart.scoring.default_score_add,
		"default_score_sub": chart.scoring.default_score_sub,
		"reset_combo_on_miss": chart.scoring.reset_combo_on_miss,
		"allow_negative_score": chart.scoring.allow_negative_score,
		"scoreboard_anchor": chart.scoring.scoreboard_anchor,
	}
	var nodes_array: Array[Dictionary] = []
	for node: Chart.ChartNodeData in chart.nodes:
		if node == null:
			continue
		var node_dict: Dictionary = {
			"id": node.id,
			"time_sec": node.time_sec,
			"direction": node.direction,
			"target_slot": node.target_slot,
			"part_id": node.part_id,
			"effect_type": node.effect_type,
			"ext": node.ext.duplicate(true),
		}
		if node.lead_time_sec > 0.0:
			node_dict["lead_time_sec"] = node.lead_time_sec
		if node.score_add >= 0:
			node_dict["score_add"] = node.score_add
		if node.score_sub >= 0:
			node_dict["score_sub"] = node.score_sub
		nodes_array.append(node_dict)

	var segments_array: Array[Dictionary] = []
	for segment: Chart.TrackSegmentData in chart.segments:
		if segment == null:
			continue
		segments_array.append({
			"id": segment.id,
			"start_sec": segment.start_sec,
			"end_sec": segment.end_sec,
			"track_type": segment.track_type,
			"metronome_enabled": segment.metronome_enabled,
		})

	var visual_tracks_array: Array[Dictionary] = []
	for vseg: Chart.VisualTrackSegmentData in chart.visual_tracks:
		if vseg == null:
			continue
		visual_tracks_array.append({
			"id": vseg.id,
			"start_sec": vseg.start_sec,
			"end_sec": vseg.end_sec,
			"lane": vseg.lane,
			"style": vseg.style,
		})

	var metro_array: Array[Dictionary] = []
	for mseg: Chart.MetronomeSegmentData in chart.metronome_segments:
		if mseg == null:
			continue
		var md: Dictionary = {
			"id": mseg.id,
			"start_sec": mseg.start_sec,
			"end_sec": mseg.end_sec,
			"linked_segment_id": mseg.linked_segment_id,
		}
		if mseg.bpm > 0.0:
			md["bpm"] = mseg.bpm
		metro_array.append(md)

	var props_array: Array[Dictionary] = []
	for prop: Chart.TrackPropData in chart.track_props:
		if prop == null:
			continue
		var prop_fields := {
			"id": prop.id,
			"time_sec": prop.time_sec,
			"lane": prop.lane,
			"prop_type": prop.prop_type,
			"hit_score_delta": prop.hit_score_delta,
			"miss_score_delta": prop.miss_score_delta,
		}
		if not prop.rail_section.is_empty():
			prop_fields["rail_section"] = prop.rail_section
		if not prop.shatterable:
			prop_fields["shatterable"] = false
		if prop.prop_type in ["mirror_split", "mirror_return"] or prop.mirror_dir != "left":
			prop_fields["mirror_dir"] = prop.mirror_dir
		if prop.prop_type in ["mirror_split", "mirror_return"] or prop.mirror_accept != "entity":
			prop_fields["mirror_accept"] = prop.mirror_accept
		if not prop.pair_id.is_empty():
			prop_fields["pair_id"] = prop.pair_id
		if prop.station_light or prop.prop_type == "station":
			prop_fields["station_light"] = prop.station_light
		if not prop.ext.is_empty():
			prop_fields["ext"] = prop.ext.duplicate(true)
		props_array.append(prop_fields)

	var payload: Dictionary = {
		"schema_version": chart.schema_version,
		"level_id": chart.level_id,
		"station_name": chart.station_name,
		"chart_mode": chart.chart_mode,
		"bgm_path": chart.bgm_path,
		"audio_offset_sec": chart.audio_offset_sec,
		"start_time_sec": chart.start_time_sec,
		"bpm": chart.bpm,
		"judgment_mode": chart.judgment_mode,
		"timing": timing_dict,
		"scoring": scoring_dict,
		"segments": segments_array,
		"nodes": nodes_array,
	}
	if chart.duration_sec > 0.0:
		payload["duration_sec"] = chart.duration_sec
	if not chart.perspective.is_empty():
		payload["perspective"] = chart.perspective.duplicate(true)
	if chart.uses_visual_tracks():
		payload["visual_tracks"] = visual_tracks_array
	if chart.uses_metronome_track():
		payload["metronome_segments"] = metro_array
	payload["track_props"] = props_array
	if not chart.bound_events.is_empty():
		payload["bound_events"] = chart.bound_events.duplicate(true)
	if not chart.dropoff_nodes.is_empty():
		payload["dropoff_nodes"] = chart.dropoff_nodes.duplicate(true)
	if chart.chart_mode == "home_turns" or not chart.home_turns.is_empty():
		payload["home_turns"] = chart.home_turns.duplicate(true)
	if not chart.dialogue_cues.is_empty():
		payload["dialogue_cues"] = chart.dialogue_cues.duplicate(true)
	if not chart.timeline_cues.is_empty():
		payload["timeline_cues"] = chart.timeline_cues.duplicate(true)
	if not chart.rail_sequence.is_empty():
		payload["rail_sequence"] = chart.rail_sequence.to_dict()
	return payload


static func save_to_file(chart: Chart, path: String, warnings: Array[String] = []) -> Error:
	if chart == null or path.strip_edges().is_empty():
		return ERR_INVALID_PARAMETER
	var serialized := JSON.stringify(to_dict(chart), "  ", false, true) + "\n"
	var json := JSON.new()
	if json.parse(serialized) != OK:
		return ERR_INVALID_DATA
	warnings.append_array(Array(parse_dict(json.data).warnings))
	var temporary := "%s.%d-%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written := file.store_string(serialized)
	file.flush()
	file.close()
	var verified := written and FileAccess.get_file_as_string(temporary) == serialized
	var error := DirAccess.rename_absolute(temporary, path) if verified else ERR_FILE_CANT_WRITE
	if error != OK:
		DirAccess.remove_absolute(temporary)
		return error
	return OK


static func _is_valid_bgm_path(path: String) -> bool:
	if path.strip_edges().is_empty() or path.ends_with("/"):
		return false
	if path.begins_with("res://") or path.begins_with("user://"):
		return path == path.simplify_path() and not ("\\" in path)
	return path.is_absolute_path() and path.get_extension().to_lower() in ["ogg", "wav", "mp3"]


static func _parse_bpm(fields: Dictionary, chart: Chart, result: LoadResult) -> void:
	if fields.has("bpm"):
		var bpm_value: float = _number(fields, "bpm", "", result)
		if is_finite(bpm_value) and bpm_value <= 0.0:
			result.warnings.append("bpm 必须大于 0")
		chart.bpm = bpm_value if is_finite(bpm_value) and bpm_value > 0.0 else 120.0
	elif is_finite(chart.timing.slot_step_sec) and chart.timing.slot_step_sec > 0.0:
		chart.bpm = 60.0 / chart.timing.slot_step_sec
	else:
		chart.bpm = 120.0


static func _parse_timing(raw: Variant, timing: Chart.ChartTiming, result: LoadResult) -> void:
	if not raw is Dictionary:
		result.warnings.append("timing 必须是对象")
		return
	var fields: Dictionary = raw
	for key: String in ["judge_window_sec", "note_lead_time_sec", "slot_step_sec"]:
		var value: float = _number(fields, key, "timing.", result)
		if value <= 0.0:
			result.warnings.append("timing.%s 必须大于 0" % key)
		if is_finite(value) and value > 0.0:
			timing.set(key, value)
	for key: String in ["cliff_fall_duration_sec", "blackout_duration_sec", "recover_duration_sec"]:
		var value: float = _number(fields, key, "timing.", result)
		if value < 0.0:
			result.warnings.append("timing.%s 必须大于或等于 0" % key)
		if is_finite(value) and value >= 0.0:
			timing.set(key, value)


static func _parse_scoring(raw: Variant, scoring: Chart.ChartScoring, result: LoadResult) -> void:
	if not raw is Dictionary:
		result.warnings.append("scoring 必须是对象")
		return
	var fields: Dictionary = raw
	scoring.default_score_add = _nonnegative_int(fields, "default_score_add", "scoring.", result, scoring.default_score_add)
	scoring.default_score_sub = _nonnegative_int(fields, "default_score_sub", "scoring.", result, scoring.default_score_sub)
	scoring.reset_combo_on_miss = _boolean(fields, "reset_combo_on_miss", "scoring.", result, true)
	scoring.allow_negative_score = _boolean(fields, "allow_negative_score", "scoring.", result)
	scoring.scoreboard_anchor = _nonempty_string(fields, "scoreboard_anchor", "scoring.", result)
	if scoring.scoreboard_anchor != SCOREBOARD_ANCHOR:
		result.warnings.append("scoring.scoreboard_anchor 必须为 %s" % SCOREBOARD_ANCHOR)
		scoring.scoreboard_anchor = SCOREBOARD_ANCHOR


static func _parse_nodes(raw: Variant, chart: Chart, result: LoadResult) -> void:
	if not raw is Array:
		result.warnings.append("nodes 必须是数组")
		return
	var nodes: Array = raw
	if nodes.is_empty():
		if chart.duration_sec > 0.0 or chart.chart_mode != "drive":
			return
		result.warnings.append("nodes 必须是非空数组（或设置 duration_sec > 0 的空白制谱模板）")
		return
	var ids: Dictionary[String, bool] = {}
	var previous_time_sec: float = 0.0
	for index: int in range(nodes.size()):
		var prefix: String = "nodes[%d]." % index
		if not nodes[index] is Dictionary:
			result.warnings.append("nodes[%d] 必须是对象" % index)
			continue

		var fields: Dictionary = nodes[index]
		var node: Chart.ChartNodeData = Chart.ChartNodeData.new()
		node.id = _nonempty_string(fields, "id", prefix, result)
		node.id = _unique_id(node.id, "node", index, ids, result)

		node.time_sec = _number(fields, "time_sec", prefix, result)
		if is_finite(node.time_sec):
			if node.time_sec <= 0.0 or node.time_sec <= previous_time_sec:
				result.warnings.append("%stime_sec 必须大于 0 且严格递增" % prefix)
			previous_time_sec = node.time_sec
		if chart.duration_sec > 0.0 and node.time_sec > chart.duration_sec:
			result.warnings.append("%stime_sec 超出谱面时长" % prefix)
		node.time_sec = _clamp_time(node.time_sec, chart.duration_sec)

		node.direction = _nonempty_string(fields, "direction", prefix, result)
		if node.direction not in ["left", "right"]:
			result.warnings.append("%sdirection 必须为 left 或 right" % prefix)
			node.direction = "left"
		node.target_slot = _integer(fields, "target_slot", prefix, result)
		if node.target_slot < 1 or node.target_slot > 4:
			result.warnings.append("%starget_slot 必须为 1..4 的整数" % prefix)

		node.target_slot = clampi(node.target_slot, 1, 4)
		var part := _nonempty_string(fields, "part_id", prefix, result)
		if Chart.is_startup_gate_part(part):
			result.warnings.append("%spart_id 黄色栏子仅用于开场发车闸门，已使用默认部件" % prefix)
		elif not part.is_empty():
			node.part_id = part
		var effect := _nonempty_string(fields, "effect_type", prefix, result)
		if not effect.is_empty():
			node.effect_type = effect
		if fields.has("ext"):
			if fields["ext"] is Dictionary:
				node.ext = (fields["ext"] as Dictionary).duplicate(true)
			else:
				result.warnings.append("%sext 必须是对象" % prefix)

		if fields.has("lead_time_sec"):
			node.lead_time_sec = _number(fields, "lead_time_sec", prefix, result)
			if not is_finite(node.lead_time_sec) or node.lead_time_sec <= 0.0:
				node.lead_time_sec = -1.0
				result.warnings.append("%slead_time_sec 必须大于 0" % prefix)
		if fields.has("score_add"):
			node.score_add = _nonnegative_int(fields, "score_add", prefix, result)
		if fields.has("score_sub"):
			node.score_sub = _nonnegative_int(fields, "score_sub", prefix, result)
		chart.nodes.append(node)


static func _parse_segments(raw: Variant, chart: Chart, result: LoadResult) -> void:
	if not raw is Array:
		result.warnings.append("segments 必须是数组")
		return
	var raw_segments: Array = raw
	var ids: Dictionary[String, bool] = {}
	for index: int in range(raw_segments.size()):
		var prefix: String = "segments[%d]." % index
		if not raw_segments[index] is Dictionary:
			result.warnings.append("segments[%d] 必须是对象" % index)
			continue

		var fields: Dictionary = raw_segments[index]
		var segment: Chart.TrackSegmentData = Chart.TrackSegmentData.new()
		segment.id = _nonempty_string(fields, "id", prefix, result)
		if not segment.id.is_empty():
			if ids.has(segment.id):
				result.warnings.append("%sid 重复：%s" % [prefix, segment.id])
			ids[segment.id] = true

		segment.start_sec = _number(fields, "start_sec", prefix, result)
		if is_finite(segment.start_sec) and segment.start_sec < 0.0:
			result.warnings.append("%sstart_sec 必须大于或等于 0" % prefix)

		segment.end_sec = _number(fields, "end_sec", prefix, result)
		if is_finite(segment.start_sec) and is_finite(segment.end_sec) and segment.end_sec <= segment.start_sec:
			result.warnings.append("%send_sec 必须大于 start_sec" % prefix)

		segment.track_type = _nonempty_string(fields, "track_type", prefix, result)
		if not segment.track_type.is_empty() and segment.track_type not in Chart.VALID_TRACK_TYPES:
			result.warnings.append("%strack_type 必须为 %s 之一" % [
				prefix, "/".join(Chart.VALID_TRACK_TYPES)
			])

		if fields.has("metronome_enabled"):
			segment.metronome_enabled = _boolean(fields, "metronome_enabled", prefix, result)
		else:
			segment.metronome_enabled = false
		if segment.track_type not in Chart.VALID_TRACK_TYPES:
			segment.track_type = "straight"
		if _normalize_interval(segment, chart.duration_sec, prefix, result):
			chart.segments.append(segment)


static func _parse_visual_tracks(raw: Variant, chart: Chart, result: LoadResult) -> void:
	if not raw is Array:
		result.warnings.append("visual_tracks 必须是数组")
		return
	chart.visual_tracks_authored = true
	var raw_list: Array = raw
	var ids: Dictionary[String, bool] = {}
	for index: int in range(raw_list.size()):
		var prefix: String = "visual_tracks[%d]." % index
		if not raw_list[index] is Dictionary:
			result.warnings.append("visual_tracks[%d] 必须是对象" % index)
			continue
		var fields: Dictionary = raw_list[index]
		var seg: Chart.VisualTrackSegmentData = Chart.VisualTrackSegmentData.new()
		seg.id = _nonempty_string(fields, "id", prefix, result)
		if not seg.id.is_empty():
			if ids.has(seg.id):
				result.warnings.append("%sid 重复：%s" % [prefix, seg.id])
			ids[seg.id] = true
		seg.start_sec = _number(fields, "start_sec", prefix, result)
		seg.end_sec = _number(fields, "end_sec", prefix, result)
		if is_finite(seg.start_sec) and seg.start_sec < 0.0:
			result.warnings.append("%sstart_sec 必须大于或等于 0" % prefix)
		if is_finite(seg.start_sec) and is_finite(seg.end_sec) and seg.end_sec <= seg.start_sec:
			result.warnings.append("%send_sec 必须大于 start_sec" % prefix)
		seg.lane = _integer(fields, "lane", prefix, result)
		if seg.lane < -1 or seg.lane > 1:
			result.warnings.append("%slane 必须为 -1/0/1" % prefix)
		seg.style = str(fields.get("style", "straight")).strip_edges().to_lower()
		if seg.style not in Chart.VALID_VISUAL_TRACK_STYLES:
			seg.style = "straight"
		seg.lane = clampi(seg.lane, -1, 1)
		if _normalize_interval(seg, chart.duration_sec, prefix, result):
			chart.visual_tracks.append(seg)


static func _parse_metronome_segments(raw: Variant, chart: Chart, result: LoadResult) -> void:
	if not raw is Array:
		result.warnings.append("metronome_segments 必须是数组")
		return
	var raw_list: Array = raw
	var ids: Dictionary[String, bool] = {}
	for index: int in range(raw_list.size()):
		var prefix: String = "metronome_segments[%d]." % index
		if not raw_list[index] is Dictionary:
			result.warnings.append("metronome_segments[%d] 必须是对象" % index)
			continue
		var fields: Dictionary = raw_list[index]
		var seg: Chart.MetronomeSegmentData = Chart.MetronomeSegmentData.new()
		seg.id = _nonempty_string(fields, "id", prefix, result)
		if not seg.id.is_empty():
			if ids.has(seg.id):
				result.warnings.append("%sid 重复：%s" % [prefix, seg.id])
			ids[seg.id] = true
		seg.start_sec = _number(fields, "start_sec", prefix, result)
		seg.end_sec = _number(fields, "end_sec", prefix, result)
		if is_finite(seg.start_sec) and seg.start_sec < 0.0:
			result.warnings.append("%sstart_sec 必须大于或等于 0" % prefix)
		if is_finite(seg.start_sec) and is_finite(seg.end_sec) and seg.end_sec <= seg.start_sec:
			result.warnings.append("%send_sec 必须大于 start_sec" % prefix)
		seg.linked_segment_id = str(fields.get("linked_segment_id", ""))
		if fields.has("bpm"):
			seg.bpm = maxf(0.0, _number(fields, "bpm", prefix, result, 0.0))
		if _normalize_interval(seg, chart.duration_sec, prefix, result):
			chart.metronome_segments.append(seg)


static func _parse_track_props(raw: Variant, chart: Chart, result: LoadResult) -> void:
	if not raw is Array:
		result.warnings.append("track_props 必须是数组")
		return
	var raw_list: Array = raw
	var ids: Dictionary[String, bool] = {}
	for index: int in range(raw_list.size()):
		var prefix: String = "track_props[%d]." % index
		if not raw_list[index] is Dictionary:
			result.warnings.append("track_props[%d] 必须是对象" % index)
			continue
		var fields: Dictionary = raw_list[index]
		var prop: Chart.TrackPropData = Chart.TrackPropData.new()
		prop.id = _nonempty_string(fields, "id", prefix, result)
		prop.id = _unique_id(prop.id, "prop", index, ids, result)
		prop.time_sec = _number(fields, "time_sec", prefix, result)
		if is_finite(prop.time_sec):
			if prop.time_sec <= 0.0:
				result.warnings.append("%stime_sec 必须大于 0" % prefix)
			elif chart.duration_sec > 0.0 and prop.time_sec > chart.duration_sec:
				result.warnings.append("%stime_sec 超出谱面时长" % prefix)
		prop.time_sec = _clamp_time(prop.time_sec, chart.duration_sec)
		prop.lane = _integer(fields, "lane", prefix, result, 0)
		if absf(float(prop.lane)) > chart.rail_sequence.MAX_LANE:
			result.warnings.append("%slane 超出车道范围" % prefix)
			prop.lane = clampi(prop.lane, chart.rail_sequence.MIN_LANE, chart.rail_sequence.MAX_LANE)
		prop.rail_section = str(fields.get("rail_section", ""))
		prop.prop_type = _nonempty_string(fields, "prop_type", prefix, result)
		if prop.prop_type not in Chart.VALID_TRACK_PROP_TYPES and prop.prop_type not in ["mirror_return_opaque", "mirror_return_translucent"]:
			result.warnings.append("%sprop_type 必须为 %s 之一" % [
				prefix, "/".join(Chart.VALID_TRACK_PROP_TYPES)
			])
			continue
		if fields.has("hit_score_delta"):
			prop.hit_score_delta = _integer(fields, "hit_score_delta", prefix, result, Chart.default_prop_hit_score(prop.prop_type))
		else:
			prop.hit_score_delta = Chart.default_prop_hit_score(prop.prop_type)
		if fields.has("miss_score_delta"):
			prop.miss_score_delta = _integer(fields, "miss_score_delta", prefix, result, 0)
		else:
			prop.miss_score_delta = 0
		if fields.has("shatterable"):
			prop.shatterable = _boolean(fields, "shatterable", prefix, result)
		else:
			prop.shatterable = true
		if fields.has("mirror_dir"):
			prop.mirror_dir = _nonempty_string(fields, "mirror_dir", prefix, result).to_lower()
			if not prop.mirror_dir.is_empty() and prop.mirror_dir not in Chart.VALID_MIRROR_DIRS:
				result.warnings.append("%smirror_dir 必须为 left 或 right" % prefix)
		else:
			prop.mirror_dir = "left"
		if fields.has("mirror_accept"):
			prop.mirror_accept = _nonempty_string(fields, "mirror_accept", prefix, result).to_lower()
			if not prop.mirror_accept.is_empty() and prop.mirror_accept not in Chart.VALID_MIRROR_ACCEPTS:
				result.warnings.append("%smirror_accept 必须为 entity 或 mirror" % prefix)
		else:
			prop.mirror_accept = "entity"
		if prop.mirror_dir not in Chart.VALID_MIRROR_DIRS:
			prop.mirror_dir = "left"
		if prop.mirror_accept not in Chart.VALID_MIRROR_ACCEPTS:
			prop.mirror_accept = "entity"
		if fields.has("pair_id"):
			prop.pair_id = str(fields.get("pair_id", "")).strip_edges()
		if fields.has("station_light"):
			prop.station_light = _boolean(fields, "station_light", prefix, result)
		if fields.has("ext"):
			if fields["ext"] is Dictionary:
				prop.ext = (fields["ext"] as Dictionary).duplicate(true)
			else:
				result.warnings.append("%sext 必须是对象" % prefix)
		chart.track_props.append(prop)


static func _parse_bound_events(raw: Variant, chart: Chart, result: LoadResult) -> void:
	if not raw is Array:
		result.warnings.append("bound_events 必须是数组")
		return
	var raw_list: Array = raw
	var ids: Dictionary[String, bool] = {}
	for index: int in range(raw_list.size()):
		var prefix: String = "bound_events[%d]." % index
		if not raw_list[index] is Dictionary:
			result.warnings.append("bound_events[%d] 必须是对象" % index)
			continue
		var fields: Dictionary = raw_list[index]
		var ev_id: String = _nonempty_string(fields, "id", prefix, result)
		ev_id = _unique_id(ev_id, "event", index, ids, result)
		var trigger_time: float = _number(fields, "trigger_time_sec", prefix, result)
		if is_finite(trigger_time) and trigger_time < 0.0:
			result.warnings.append("%strigger_time_sec 必须大于或等于 0" % prefix)
		var duration_sec: float = 0.0
		if fields.has("duration_sec"):
			duration_sec = _number(fields, "duration_sec", prefix, result)
			if is_finite(duration_sec) and duration_sec < 0.0:
				result.warnings.append("%sduration_sec 必须大于或等于 0" % prefix)
		var return_mode: String = str(fields.get("end_return_mode", "continue")).strip_edges()
		if return_mode not in Chart.VALID_EVENT_RETURN_MODES:
			result.warnings.append("%send_return_mode 必须为 %s 之一" % [
				prefix, "/".join(Chart.VALID_EVENT_RETURN_MODES)
			])
		var chart_slot: int = 0
		if fields.has("chart_slot"):
			chart_slot = _nonnegative_int(fields, "chart_slot", prefix, result)
		for bool_key: String in [
			"continue_remaining", "control_train", "control_music",
			"control_chart", "control_input", "wait_click"
		]:
			if fields.has(bool_key):
				_boolean(fields, bool_key, prefix, result)
		var safe := fields.duplicate()
		safe["id"] = ev_id
		safe["trigger_time_sec"] = _clamp_time(trigger_time, chart.duration_sec)
		safe["duration_sec"] = _clamp_time(duration_sec, 0.0)
		if chart.duration_sec > 0.0:
			var remaining := maxf(0.0, chart.duration_sec - float(safe.trigger_time_sec))
			if trigger_time > chart.duration_sec or safe.duration_sec > remaining:
				result.warnings.append("%s事件超出谱面时长" % prefix)
			safe.duration_sec = minf(safe.duration_sec, remaining)
		safe["chart_slot"] = maxi(0, chart_slot)
		var normalized := Chart.normalize_bound_event(safe, ev_id)
		chart.bound_events.append(normalized)


static func _parse_dropoff_nodes(raw: Variant, chart: Chart, result: LoadResult) -> void:
	if not raw is Array:
		result.warnings.append("dropoff_nodes 必须是数组")
		return
	var raw_list: Array = raw
	var ids: Dictionary[String, bool] = {}
	for index: int in range(raw_list.size()):
		var prefix: String = "dropoff_nodes[%d]." % index
		if not raw_list[index] is Dictionary:
			result.warnings.append("dropoff_nodes[%d] 必须是对象" % index)
			continue
		var fields: Dictionary = raw_list[index]
		var node_id: String = _nonempty_string(fields, "id", prefix, result)
		node_id = _unique_id(node_id, "dropoff", index, ids, result)
		var cue_beat: float = _number(fields, "cue_beat", prefix, result)
		if is_finite(cue_beat) and cue_beat < 0.0:
			result.warnings.append("%scue_beat 必须大于或等于 0" % prefix)
		var target_beat: float = _number(fields, "target_beat", prefix, result)
		if is_finite(cue_beat) and is_finite(target_beat) and target_beat < cue_beat:
			result.warnings.append("%starget_beat 必须大于或等于 cue_beat" % prefix)
		var direction: String = _nonempty_string(fields, "direction", prefix, result).to_lower()
		if not direction.is_empty() and direction not in ["left", "right"]:
			result.warnings.append("%sdirection 必须为 left 或 right" % prefix)
		if fields.has("station_light"):
			_boolean(fields, "station_light", prefix, result)
		var safe := fields.duplicate()
		var beat_limit := chart.duration_sec / chart.get_beat_sec()
		safe["id"] = node_id
		safe["cue_beat"] = _clamp_time(cue_beat, beat_limit)
		safe["target_beat"] = _clamp_time(target_beat, beat_limit)
		safe["duration_sec"] = _number(fields, "duration_sec", prefix, result, 0.0) if fields.has("duration_sec") else (1.0 if fields.get("node_type") == "blackout" else 0.0)
		safe["platform_number"] = _integer(fields, "platform_number", prefix, result, 0) if fields.has("platform_number") else 0
		chart.dropoff_nodes.append(Chart.normalize_dropoff_node(safe, node_id))


static func _parse_home_turns(raw: Variant, chart: Chart, result: LoadResult) -> void:
	if not raw is Array:
		result.warnings.append("home_turns 必须是数组")
		return
	var raw_list: Array = raw
	var ids: Dictionary[String, bool] = {}
	for index: int in range(raw_list.size()):
		var prefix: String = "home_turns[%d]." % index
		if not raw_list[index] is Dictionary:
			result.warnings.append("home_turns[%d] 必须是对象" % index)
			continue
		var fields: Dictionary = raw_list[index]
		var turn_id: String = _nonempty_string(fields, "id", prefix, result)
		turn_id = _unique_id(turn_id, "turn", index, ids, result)
		var time_key := "start_sec" if fields.has("start_sec") and not fields.has("time_sec") else "time_sec"
		var time_sec: float = _number(fields, time_key, prefix, result)
		if is_finite(time_sec) and time_sec < 0.0:
			result.warnings.append("%stime_sec 必须大于或等于 0" % prefix)
		if fields.has("actor"):
			var actor: String = _nonempty_string(fields, "actor", prefix, result).to_lower()
			if not actor.is_empty() and actor not in Chart.VALID_HOME_TURN_ACTORS:
				result.warnings.append("%sactor 必须为 protagonist 或 player" % prefix)
		if fields.has("locked_end"):
			_boolean(fields, "locked_end", prefix, result)
		var safe := fields.duplicate()
		safe["id"] = turn_id
		safe["time_sec"] = _clamp_time(time_sec, chart.duration_sec)
		if safe.has("start_sec"):
			safe["start_sec"] = safe["time_sec"]
		if safe.has("end_sec"):
			var end_sec := _number(fields, "end_sec", prefix, result, safe["time_sec"])
			safe["end_sec"] = maxf(safe["time_sec"], _clamp_time(end_sec, chart.duration_sec))
		chart.home_turns.append(Chart.normalize_home_turn(safe, turn_id))


static func _parse_cues(raw: Variant, cues: Array[Dictionary], key: String, duration: float, result: LoadResult) -> void:
	if not raw is Array:
		result.warnings.append("%s 必须是数组" % key)
		return
	var ids: Dictionary[String, bool] = {}
	for index: int in range(raw.size()):
		if not raw[index] is Dictionary:
			result.warnings.append("%s[%d] 必须是对象" % [key, index])
			continue
		var cue: Dictionary = raw[index].duplicate(true)
		var prefix := "%s[%d]." % [key, index]
		cue["id"] = _unique_id(_nonempty_string(cue, "id", prefix, result), key, index, ids, result)
		cue["time_sec"] = _clamp_time(_number(cue, "time_sec", prefix, result), duration)
		cues.append(cue)


static func _nonempty_string(
	fields: Dictionary, key: String, prefix: String, result: LoadResult
) -> String:
	var value: Variant = fields.get(key)
	if value is String and not (value as String).strip_edges().is_empty():
		return value
	result.warnings.append("%s%s 必须是非空字符串" % [prefix, key])
	return ""


static func _number(fields: Dictionary, key: String, prefix: String, result: LoadResult, fallback: float = NAN) -> float:
	var value: Variant = fields.get(key)
	if (value is float or value is int) and is_finite(float(value)):
		return float(value)
	result.warnings.append("%s%s 必须是有限数值" % [prefix, key])
	return fallback


static func _integer(fields: Dictionary, key: String, prefix: String, result: LoadResult, fallback: int = -1) -> int:
	var value: Variant = fields.get(key)
	if value is int:
		return value
	if value is float and value >= -9223372036854775808.0 \
			and value < 9223372036854775808.0 and value == floorf(value):
		return int(value)
	result.warnings.append("%s%s 必须是整数" % [prefix, key])
	return fallback


static func _nonnegative_int(
	fields: Dictionary, key: String, prefix: String, result: LoadResult, fallback: int = -1
) -> int:
	var value: int = _integer(fields, key, prefix, result)
	if value < 0:
		result.warnings.append("%s%s 必须大于或等于 0" % [prefix, key])
	return value


static func _boolean(fields: Dictionary, key: String, prefix: String, result: LoadResult, fallback: bool = false) -> bool:
	var value: Variant = fields.get(key)
	if value is bool:
		return value
	result.warnings.append("%s%s 必须是布尔值" % [prefix, key])
	return fallback


static func _clamp_time(value: float, duration: float) -> float:
	if not is_finite(value):
		return 0.0
	return clampf(value, 0.0, duration if duration > 0.0 else INF)


static func _normalize_interval(segment: RefCounted, duration: float, prefix: String, result: LoadResult) -> bool:
	if duration > 0.0 and segment.end_sec > duration:
		result.warnings.append("%s轨道区间超出谱面时长" % prefix)
	segment.start_sec = _clamp_time(segment.start_sec, duration)
	segment.end_sec = _clamp_time(segment.end_sec, duration)
	return segment.end_sec > segment.start_sec


static func _unique_id(id: String, kind: String, index: int, used: Dictionary[String, bool], result: LoadResult) -> String:
	if used.has(id):
		result.warnings.append("%s[%d].id 重复：%s" % [kind, index, id])
	if id.is_empty() or used.has(id):
		id = "%s_%d" % [kind, index + 1]
		while used.has(id):
			id += "_"
	used[id] = true
	return id

class_name ChartLoader
extends RefCounted

const Chart = preload("res://scripts/data/chart_data.gd")
const JUDGMENT_MODE: String = "dual_match_direction_and_slot"
const SCOREBOARD_ANCHOR: String = "top_right_below_combo"


class LoadResult extends RefCounted:
	var ok: bool = false
	var data: Chart
	var errors: PackedStringArray = []
	var warnings: PackedStringArray = []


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
	return parse_dict(json.data)


static func parse_dict(raw: Variant) -> LoadResult:
	var result: LoadResult = LoadResult.new()
	if not raw is Dictionary:
		result.errors.append("谱面根结构必须是对象")
		return result

	var fields: Dictionary = raw
	var chart: Chart = Chart.new()
	chart.schema_version = _integer(fields, "schema_version", "", result)
	if chart.schema_version != 1:
		result.errors.append("schema_version 必须为 1")
	chart.level_id = _nonempty_string(fields, "level_id", "", result)
	chart.station_name = _nonempty_string(fields, "station_name", "", result)
	if fields.has("chart_mode"):
		chart.chart_mode = _nonempty_string(fields, "chart_mode", "", result)
		if not chart.chart_mode.is_empty() and chart.chart_mode not in Chart.VALID_CHART_MODES:
			result.errors.append("chart_mode 必须为 %s 之一" % "/".join(Chart.VALID_CHART_MODES))
	else:
		chart.chart_mode = "drive"
	chart.bgm_path = _nonempty_string(fields, "bgm_path", "", result)
	if not _is_valid_bgm_path(chart.bgm_path):
		result.errors.append("bgm_path 必须是有效音频路径")
	chart.audio_offset_sec = _number(fields, "audio_offset_sec", "", result)
	if fields.has("duration_sec"):
		var dur: float = _number(fields, "duration_sec", "", result)
		if is_finite(dur) and dur < 0.0:
			result.errors.append("duration_sec 必须大于或等于 0")
		chart.duration_sec = maxf(dur, 0.0) if is_finite(dur) else 0.0
	chart.judgment_mode = _nonempty_string(fields, "judgment_mode", "", result)
	if chart.judgment_mode != JUDGMENT_MODE:
		result.errors.append("judgment_mode 必须为 %s" % JUDGMENT_MODE)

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
	if fields.has("rail_sequence"):
		if chart.rail_sequence.from_dict(fields.rail_sequence):
			result.errors.append_array(chart.validate_rail_sequence(chart.get_effective_duration_sec()))
		else:
			result.errors.append("rail_sequence 格式无效")
	else:
		result.errors.append_array(chart.validate_mirror_doors())
	if result.errors.is_empty():
		chart.sort_track_props()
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
		segments_array.append({
			"id": segment.id,
			"start_sec": segment.start_sec,
			"end_sec": segment.end_sec,
			"track_type": segment.track_type,
			"metronome_enabled": segment.metronome_enabled,
		})

	var visual_tracks_array: Array[Dictionary] = []
	for vseg: Chart.VisualTrackSegmentData in chart.visual_tracks:
		visual_tracks_array.append({
			"id": vseg.id,
			"start_sec": vseg.start_sec,
			"end_sec": vseg.end_sec,
			"lane": vseg.lane,
			"style": vseg.style,
		})

	var metro_array: Array[Dictionary] = []
	for mseg: Chart.MetronomeSegmentData in chart.metronome_segments:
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
		var ev_array: Array[Dictionary] = []
		for ev: Dictionary in chart.bound_events:
			ev_array.append(Chart.normalize_bound_event(ev))
		payload["bound_events"] = ev_array
	if not chart.dropoff_nodes.is_empty():
		var dn_array: Array[Dictionary] = []
		for dn: Dictionary in chart.dropoff_nodes:
			dn_array.append(Chart.normalize_dropoff_node(dn))
		payload["dropoff_nodes"] = dn_array
	if not chart.home_turns.is_empty():
		var ht_array: Array[Dictionary] = []
		for ht: Dictionary in chart.home_turns:
			ht_array.append(Chart.normalize_home_turn(ht))
		payload["home_turns"] = ht_array
	if not chart.rail_sequence.is_empty():
		payload["rail_sequence"] = chart.rail_sequence.to_dict()
	return payload


static func save_to_file(chart: Chart, path: String) -> Error:
	if chart == null or path.strip_edges().is_empty():
		return ERR_INVALID_PARAMETER
	if not chart.validate_rail_sequence(chart.get_effective_duration_sec()).is_empty():
		return ERR_INVALID_DATA
	chart.sort_nodes_and_segments()
	var serialized := JSON.stringify(to_dict(chart), "  ", false, true) + "\n"
	if not parse_dict(JSON.parse_string(serialized)).ok:
		return ERR_INVALID_DATA
	var temporary := "%s.%d-%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written := file.store_string(serialized)
	file.close()
	var verified := written and FileAccess.get_file_as_string(temporary) == serialized
	var error := DirAccess.rename_absolute(temporary, path) if verified else ERR_FILE_CANT_WRITE
	if error != OK:
		DirAccess.remove_absolute(temporary)
		return error
	return OK if FileAccess.get_file_as_string(path) == serialized else ERR_FILE_CORRUPT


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
			result.errors.append("bpm 必须大于 0")
		chart.bpm = bpm_value if is_finite(bpm_value) and bpm_value > 0.0 else 120.0
	elif is_finite(chart.timing.slot_step_sec) and chart.timing.slot_step_sec > 0.0:
		chart.bpm = 60.0 / chart.timing.slot_step_sec
	else:
		chart.bpm = 120.0


static func _parse_timing(raw: Variant, timing: Chart.ChartTiming, result: LoadResult) -> void:
	if not raw is Dictionary:
		result.errors.append("timing 必须是对象")
		return
	var fields: Dictionary = raw
	for key: String in ["judge_window_sec", "note_lead_time_sec", "slot_step_sec"]:
		var value: float = _number(fields, key, "timing.", result)
		if value <= 0.0:
			result.errors.append("timing.%s 必须大于 0" % key)
		timing.set(key, value)
	for key: String in ["cliff_fall_duration_sec", "blackout_duration_sec", "recover_duration_sec"]:
		var value: float = _number(fields, key, "timing.", result)
		if value < 0.0:
			result.errors.append("timing.%s 必须大于或等于 0" % key)
		timing.set(key, value)


static func _parse_scoring(raw: Variant, scoring: Chart.ChartScoring, result: LoadResult) -> void:
	if not raw is Dictionary:
		result.errors.append("scoring 必须是对象")
		return
	var fields: Dictionary = raw
	scoring.default_score_add = _nonnegative_int(fields, "default_score_add", "scoring.", result)
	scoring.default_score_sub = _nonnegative_int(fields, "default_score_sub", "scoring.", result)
	scoring.reset_combo_on_miss = _boolean(fields, "reset_combo_on_miss", "scoring.", result)
	scoring.allow_negative_score = _boolean(fields, "allow_negative_score", "scoring.", result)
	scoring.scoreboard_anchor = _nonempty_string(fields, "scoreboard_anchor", "scoring.", result)
	if scoring.scoreboard_anchor != SCOREBOARD_ANCHOR:
		result.errors.append("scoring.scoreboard_anchor 必须为 %s" % SCOREBOARD_ANCHOR)


static func _parse_nodes(raw: Variant, chart: Chart, result: LoadResult) -> void:
	if not raw is Array:
		result.errors.append("nodes 必须是数组")
		return
	var nodes: Array = raw
	if nodes.is_empty():
		if chart.duration_sec > 0.0 or chart.chart_mode != "drive":
			return
		result.errors.append("nodes 必须是非空数组（或设置 duration_sec > 0 的空白制谱模板）")
		return
	var ids: Dictionary[String, bool] = {}
	var previous_time_sec: float = 0.0
	for index: int in range(nodes.size()):
		var prefix: String = "nodes[%d]." % index
		if not nodes[index] is Dictionary:
			result.errors.append("nodes[%d] 必须是对象" % index)
			continue

		var fields: Dictionary = nodes[index]
		var node: Chart.ChartNodeData = Chart.ChartNodeData.new()
		node.id = _nonempty_string(fields, "id", prefix, result)
		if ids.has(node.id):
			result.errors.append("%sid 重复：%s" % [prefix, node.id])
		ids[node.id] = true

		node.time_sec = _number(fields, "time_sec", prefix, result)
		if is_finite(node.time_sec):
			if node.time_sec <= 0.0 or node.time_sec <= previous_time_sec:
				result.errors.append("%stime_sec 必须大于 0 且严格递增" % prefix)
			previous_time_sec = node.time_sec

		node.direction = _nonempty_string(fields, "direction", prefix, result)
		if node.direction not in ["left", "right"]:
			result.errors.append("%sdirection 必须为 left 或 right" % prefix)
		node.target_slot = _integer(fields, "target_slot", prefix, result)
		if node.target_slot < 1 or node.target_slot > 4:
			result.errors.append("%starget_slot 必须为 1..4 的整数" % prefix)

		node.part_id = _nonempty_string(fields, "part_id", prefix, result)
		if Chart.is_startup_gate_part(node.part_id):
			result.errors.append("%spart_id 黄色栏子仅用于开场发车闸门" % prefix)
		node.effect_type = _nonempty_string(fields, "effect_type", prefix, result)
		if fields.has("ext"):
			if fields["ext"] is Dictionary:
				node.ext = (fields["ext"] as Dictionary).duplicate(true)
			else:
				result.errors.append("%sext 必须是对象" % prefix)

		if fields.has("lead_time_sec"):
			node.lead_time_sec = _number(fields, "lead_time_sec", prefix, result)
			if node.lead_time_sec <= 0.0:
				result.errors.append("%slead_time_sec 必须大于 0" % prefix)
		if fields.has("score_add"):
			node.score_add = _nonnegative_int(fields, "score_add", prefix, result)
		if fields.has("score_sub"):
			node.score_sub = _nonnegative_int(fields, "score_sub", prefix, result)
		chart.nodes.append(node)


static func _parse_segments(raw: Variant, chart: Chart, result: LoadResult) -> void:
	if not raw is Array:
		result.errors.append("segments 必须是数组")
		return
	var raw_segments: Array = raw
	var ids: Dictionary[String, bool] = {}
	for index: int in range(raw_segments.size()):
		var prefix: String = "segments[%d]." % index
		if not raw_segments[index] is Dictionary:
			result.errors.append("segments[%d] 必须是对象" % index)
			continue

		var fields: Dictionary = raw_segments[index]
		var segment: Chart.TrackSegmentData = Chart.TrackSegmentData.new()
		segment.id = _nonempty_string(fields, "id", prefix, result)
		if not segment.id.is_empty():
			if ids.has(segment.id):
				result.errors.append("%sid 重复：%s" % [prefix, segment.id])
			ids[segment.id] = true

		segment.start_sec = _number(fields, "start_sec", prefix, result)
		if is_finite(segment.start_sec) and segment.start_sec < 0.0:
			result.errors.append("%sstart_sec 必须大于或等于 0" % prefix)

		segment.end_sec = _number(fields, "end_sec", prefix, result)
		if is_finite(segment.start_sec) and is_finite(segment.end_sec) and segment.end_sec <= segment.start_sec:
			result.errors.append("%send_sec 必须大于 start_sec" % prefix)

		segment.track_type = _nonempty_string(fields, "track_type", prefix, result)
		if not segment.track_type.is_empty() and segment.track_type not in Chart.VALID_TRACK_TYPES:
			result.errors.append("%strack_type 必须为 %s 之一" % [
				prefix, "/".join(Chart.VALID_TRACK_TYPES)
			])

		if fields.has("metronome_enabled"):
			segment.metronome_enabled = _boolean(fields, "metronome_enabled", prefix, result)
		else:
			segment.metronome_enabled = false
		chart.segments.append(segment)


static func _parse_visual_tracks(raw: Variant, chart: Chart, result: LoadResult) -> void:
	if not raw is Array:
		result.errors.append("visual_tracks 必须是数组")
		return
	chart.visual_tracks_authored = true
	var raw_list: Array = raw
	var ids: Dictionary[String, bool] = {}
	for index: int in range(raw_list.size()):
		var prefix: String = "visual_tracks[%d]." % index
		if not raw_list[index] is Dictionary:
			result.errors.append("visual_tracks[%d] 必须是对象" % index)
			continue
		var fields: Dictionary = raw_list[index]
		var seg: Chart.VisualTrackSegmentData = Chart.VisualTrackSegmentData.new()
		seg.id = _nonempty_string(fields, "id", prefix, result)
		if not seg.id.is_empty():
			if ids.has(seg.id):
				result.errors.append("%sid 重复：%s" % [prefix, seg.id])
			ids[seg.id] = true
		seg.start_sec = _number(fields, "start_sec", prefix, result)
		seg.end_sec = _number(fields, "end_sec", prefix, result)
		if is_finite(seg.start_sec) and seg.start_sec < 0.0:
			result.errors.append("%sstart_sec 必须大于或等于 0" % prefix)
		if is_finite(seg.start_sec) and is_finite(seg.end_sec) and seg.end_sec <= seg.start_sec:
			result.errors.append("%send_sec 必须大于 start_sec" % prefix)
		seg.lane = _integer(fields, "lane", prefix, result)
		if seg.lane < -1 or seg.lane > 1:
			result.errors.append("%slane 必须为 -1/0/1" % prefix)
		seg.style = str(fields.get("style", "straight")).strip_edges().to_lower()
		if seg.style not in Chart.VALID_VISUAL_TRACK_STYLES:
			seg.style = "straight"
		chart.visual_tracks.append(seg)


static func _parse_metronome_segments(raw: Variant, chart: Chart, result: LoadResult) -> void:
	if not raw is Array:
		result.errors.append("metronome_segments 必须是数组")
		return
	var raw_list: Array = raw
	var ids: Dictionary[String, bool] = {}
	for index: int in range(raw_list.size()):
		var prefix: String = "metronome_segments[%d]." % index
		if not raw_list[index] is Dictionary:
			result.errors.append("metronome_segments[%d] 必须是对象" % index)
			continue
		var fields: Dictionary = raw_list[index]
		var seg: Chart.MetronomeSegmentData = Chart.MetronomeSegmentData.new()
		seg.id = _nonempty_string(fields, "id", prefix, result)
		if not seg.id.is_empty():
			if ids.has(seg.id):
				result.errors.append("%sid 重复：%s" % [prefix, seg.id])
			ids[seg.id] = true
		seg.start_sec = _number(fields, "start_sec", prefix, result)
		seg.end_sec = _number(fields, "end_sec", prefix, result)
		if is_finite(seg.start_sec) and seg.start_sec < 0.0:
			result.errors.append("%sstart_sec 必须大于或等于 0" % prefix)
		if is_finite(seg.start_sec) and is_finite(seg.end_sec) and seg.end_sec <= seg.start_sec:
			result.errors.append("%send_sec 必须大于 start_sec" % prefix)
		seg.linked_segment_id = str(fields.get("linked_segment_id", ""))
		if fields.has("bpm"):
			seg.bpm = maxf(0.0, _number(fields, "bpm", prefix, result))
		chart.metronome_segments.append(seg)


static func _parse_track_props(raw: Variant, chart: Chart, result: LoadResult) -> void:
	if not raw is Array:
		result.errors.append("track_props 必须是数组")
		return
	var raw_list: Array = raw
	var ids: Dictionary[String, bool] = {}
	for index: int in range(raw_list.size()):
		var prefix: String = "track_props[%d]." % index
		if not raw_list[index] is Dictionary:
			result.errors.append("track_props[%d] 必须是对象" % index)
			continue
		var fields: Dictionary = raw_list[index]
		var prop: Chart.TrackPropData = Chart.TrackPropData.new()
		prop.id = _nonempty_string(fields, "id", prefix, result)
		if not prop.id.is_empty():
			if ids.has(prop.id):
				result.errors.append("%sid 重复：%s" % [prefix, prop.id])
			ids[prop.id] = true
		prop.time_sec = _number(fields, "time_sec", prefix, result)
		if is_finite(prop.time_sec):
			if prop.time_sec <= 0.0:
				result.errors.append("%stime_sec 必须大于 0" % prefix)
			elif chart.duration_sec > 0.0 and prop.time_sec > chart.duration_sec:
				result.errors.append("%stime_sec 超出谱面时长" % prefix)
		prop.lane = _integer(fields, "lane", prefix, result)
		if prop.lane < -1 or prop.lane > 1:
			result.errors.append("%slane 必须为 -1/0/1" % prefix)
		prop.rail_section = str(fields.get("rail_section", ""))
		prop.prop_type = _nonempty_string(fields, "prop_type", prefix, result)
		if not prop.prop_type.is_empty() and prop.prop_type not in Chart.VALID_TRACK_PROP_TYPES:
			result.errors.append("%sprop_type 必须为 %s 之一" % [
				prefix, "/".join(Chart.VALID_TRACK_PROP_TYPES)
			])
		if fields.has("hit_score_delta"):
			prop.hit_score_delta = _integer(fields, "hit_score_delta", prefix, result)
		else:
			prop.hit_score_delta = Chart.default_prop_hit_score(prop.prop_type)
		if fields.has("miss_score_delta"):
			prop.miss_score_delta = _integer(fields, "miss_score_delta", prefix, result)
		else:
			prop.miss_score_delta = 0
		if fields.has("shatterable"):
			prop.shatterable = _boolean(fields, "shatterable", prefix, result)
		else:
			prop.shatterable = true
		if fields.has("mirror_dir"):
			prop.mirror_dir = _nonempty_string(fields, "mirror_dir", prefix, result).to_lower()
			if not prop.mirror_dir.is_empty() and prop.mirror_dir not in Chart.VALID_MIRROR_DIRS:
				result.errors.append("%smirror_dir 必须为 left 或 right" % prefix)
		else:
			prop.mirror_dir = "left"
		if fields.has("mirror_accept"):
			prop.mirror_accept = _nonempty_string(fields, "mirror_accept", prefix, result).to_lower()
			if not prop.mirror_accept.is_empty() and prop.mirror_accept not in Chart.VALID_MIRROR_ACCEPTS:
				result.errors.append("%smirror_accept 必须为 entity 或 mirror" % prefix)
		else:
			prop.mirror_accept = "entity"
		if fields.has("pair_id"):
			prop.pair_id = str(fields.get("pair_id", "")).strip_edges()
		if fields.has("station_light"):
			prop.station_light = _boolean(fields, "station_light", prefix, result)
		if fields.has("ext"):
			if fields["ext"] is Dictionary:
				prop.ext = (fields["ext"] as Dictionary).duplicate(true)
			else:
				result.errors.append("%sext 必须是对象" % prefix)
		chart.track_props.append(prop)


static func _parse_bound_events(raw: Variant, chart: Chart, result: LoadResult) -> void:
	if not raw is Array:
		result.errors.append("bound_events 必须是数组")
		return
	var raw_list: Array = raw
	var ids: Dictionary[String, bool] = {}
	for index: int in range(raw_list.size()):
		var prefix: String = "bound_events[%d]." % index
		if not raw_list[index] is Dictionary:
			result.errors.append("bound_events[%d] 必须是对象" % index)
			continue
		var fields: Dictionary = raw_list[index]
		var ev_id: String = _nonempty_string(fields, "id", prefix, result)
		if not ev_id.is_empty():
			if ids.has(ev_id):
				result.errors.append("%sid 重复：%s" % [prefix, ev_id])
			ids[ev_id] = true
		var trigger_time: float = _number(fields, "trigger_time_sec", prefix, result)
		if is_finite(trigger_time) and trigger_time < 0.0:
			result.errors.append("%strigger_time_sec 必须大于或等于 0" % prefix)
		var duration_sec: float = 0.0
		if fields.has("duration_sec"):
			duration_sec = _number(fields, "duration_sec", prefix, result)
			if is_finite(duration_sec) and duration_sec < 0.0:
				result.errors.append("%sduration_sec 必须大于或等于 0" % prefix)
		var return_mode: String = str(fields.get("end_return_mode", "continue")).strip_edges()
		if return_mode not in Chart.VALID_EVENT_RETURN_MODES:
			result.errors.append("%send_return_mode 必须为 %s 之一" % [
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
		var normalized := Chart.normalize_bound_event(fields, ev_id)
		normalized["chart_slot"] = maxi(0, chart_slot)
		chart.bound_events.append(normalized)


static func _parse_dropoff_nodes(raw: Variant, chart: Chart, result: LoadResult) -> void:
	if not raw is Array:
		result.errors.append("dropoff_nodes 必须是数组")
		return
	var raw_list: Array = raw
	var ids: Dictionary[String, bool] = {}
	for index: int in range(raw_list.size()):
		var prefix: String = "dropoff_nodes[%d]." % index
		if not raw_list[index] is Dictionary:
			result.errors.append("dropoff_nodes[%d] 必须是对象" % index)
			continue
		var fields: Dictionary = raw_list[index]
		var node_id: String = _nonempty_string(fields, "id", prefix, result)
		if not node_id.is_empty():
			if ids.has(node_id):
				result.errors.append("%sid 重复：%s" % [prefix, node_id])
			ids[node_id] = true
		var cue_beat: float = _number(fields, "cue_beat", prefix, result)
		if is_finite(cue_beat) and cue_beat < 0.0:
			result.errors.append("%scue_beat 必须大于或等于 0" % prefix)
		var target_beat: float = _number(fields, "target_beat", prefix, result)
		if is_finite(cue_beat) and is_finite(target_beat) and target_beat < cue_beat:
			result.errors.append("%starget_beat 必须大于或等于 cue_beat" % prefix)
		var direction: String = _nonempty_string(fields, "direction", prefix, result).to_lower()
		if not direction.is_empty() and direction not in ["left", "right"]:
			result.errors.append("%sdirection 必须为 left 或 right" % prefix)
		if fields.has("station_light"):
			_boolean(fields, "station_light", prefix, result)
		chart.dropoff_nodes.append(Chart.normalize_dropoff_node(fields, node_id))


static func _parse_home_turns(raw: Variant, chart: Chart, result: LoadResult) -> void:
	if not raw is Array:
		result.errors.append("home_turns 必须是数组")
		return
	var raw_list: Array = raw
	var ids: Dictionary[String, bool] = {}
	for index: int in range(raw_list.size()):
		var prefix: String = "home_turns[%d]." % index
		if not raw_list[index] is Dictionary:
			result.errors.append("home_turns[%d] 必须是对象" % index)
			continue
		var fields: Dictionary = raw_list[index]
		var turn_id: String = _nonempty_string(fields, "id", prefix, result)
		if not turn_id.is_empty():
			if ids.has(turn_id):
				result.errors.append("%sid 重复：%s" % [prefix, turn_id])
			ids[turn_id] = true
		var time_sec: float = _number(fields, "time_sec", prefix, result)
		if is_finite(time_sec) and time_sec < 0.0:
			result.errors.append("%stime_sec 必须大于或等于 0" % prefix)
		if fields.has("actor"):
			var actor: String = _nonempty_string(fields, "actor", prefix, result).to_lower()
			if not actor.is_empty() and actor not in Chart.VALID_HOME_TURN_ACTORS:
				result.errors.append("%sactor 必须为 protagonist 或 player" % prefix)
		if fields.has("locked_end"):
			_boolean(fields, "locked_end", prefix, result)
		chart.home_turns.append(Chart.normalize_home_turn(fields, turn_id))


static func _nonempty_string(
	fields: Dictionary, key: String, prefix: String, result: LoadResult
) -> String:
	var value: Variant = fields.get(key)
	if value is String and not (value as String).strip_edges().is_empty():
		return value
	result.errors.append("%s%s 必须是非空字符串" % [prefix, key])
	return ""


static func _number(fields: Dictionary, key: String, prefix: String, result: LoadResult) -> float:
	var value: Variant = fields.get(key)
	if (value is float or value is int) and is_finite(float(value)):
		return float(value)
	result.errors.append("%s%s 必须是有限数值" % [prefix, key])
	return NAN


static func _integer(fields: Dictionary, key: String, prefix: String, result: LoadResult) -> int:
	var value: Variant = fields.get(key)
	if value is int:
		return value
	if value is float and value >= -9223372036854775808.0 \
			and value < 9223372036854775808.0 and value == floorf(value):
		return int(value)
	result.errors.append("%s%s 必须是整数" % [prefix, key])
	return -1


static func _nonnegative_int(
	fields: Dictionary, key: String, prefix: String, result: LoadResult
) -> int:
	var value: int = _integer(fields, key, prefix, result)
	if value < 0:
		result.errors.append("%s%s 必须大于或等于 0" % [prefix, key])
	return value


static func _boolean(fields: Dictionary, key: String, prefix: String, result: LoadResult) -> bool:
	var value: Variant = fields.get(key)
	if value is bool:
		return value
	result.errors.append("%s%s 必须是布尔值" % [prefix, key])
	return false

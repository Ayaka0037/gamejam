class_name ChartData
extends RefCounted

const VALID_CHART_MODES: PackedStringArray = [
	"drive",
	"monorail_dropoff",
	"home_turns",
]

const VALID_TRACK_TYPES: PackedStringArray = [
	"straight",
	"left_turn",
	"right_turn",
	"cliff",
	"repair",
]

const VALID_VISUAL_TRACK_STYLES: PackedStringArray = [
	"straight",
	"branch_left",
	"branch_right",
	"cliff_gap",
	"repair_bridge",
]

const VALID_TRACK_PROP_TYPES: PackedStringArray = [
	"weed",
	"bat",
	"cat",
	"rose",
	"mirror_split",
	"mirror_return",
	"station",
	"decor",
]

const VALID_MIRROR_DIRS: PackedStringArray = [
	"left",
	"right",
]

const VALID_MIRROR_ACCEPTS: PackedStringArray = [
	"entity",
	"mirror",
]

const VALID_EVENT_RETURN_MODES: PackedStringArray = [
	"continue",
	"duty_room",
	"result",
	"next_level",
]

const VALID_HOME_TURN_ACTORS: PackedStringArray = [
	"protagonist",
	"player",
]

const VALID_DROPOFF_NODE_TYPES: PackedStringArray = [
	"dropoff",
	"forward",
	"backward",
	"blackout",
]

const MAX_START_TIME_SEC: float = 86400.0
const FIRST_INPUT_GUARD_SEC: float = 0.5


class ChartTiming extends RefCounted:
	var judge_window_sec: float = 0.28
	var note_lead_time_sec: float = 2.0
	var slot_step_sec: float = 0.5
	var cliff_fall_duration_sec: float = 0.4
	var blackout_duration_sec: float = 0.6
	var recover_duration_sec: float = 0.3


class ChartScoring extends RefCounted:
	var default_score_add: int = 100
	var default_score_sub: int = 50
	var reset_combo_on_miss: bool = true
	var allow_negative_score: bool = false
	var scoreboard_anchor: String = "top_right_below_combo"


class ChartNodeData extends RefCounted:
	var id: String = ""
	var time_sec: float = 0.0
	var direction: String = "left"
	var target_slot: int = 1
	var part_id: String = "cyan_arch"
	var effect_type: String = "rail_connect"
	var ext: Dictionary = {}
	var lead_time_sec: float = -1.0
	var score_add: int = -1
	var score_sub: int = -1


class TrackSegmentData extends RefCounted:
	var id: String = ""
	var start_sec: float = 0.0
	var end_sec: float = 0.0
	var track_type: String = "straight"
	var metronome_enabled: bool = false


# T5: 画面三轨道笔刷段（左 -1 / 中 0 / 右 +1），驱动 3D 远去生成
class VisualTrackSegmentData extends RefCounted:
	var id: String = ""
	var start_sec: float = 0.0
	var end_sec: float = 0.0
	var lane: int = 0 # -1 = left, 0 = center, 1 = right
	var style: String = "straight"


# T7: 独立节拍器区间轨（可与悬崖区间重叠共存、结束时间对齐、提前开启）
class MetronomeSegmentData extends RefCounted:
	var id: String = ""
	var start_sec: float = 0.0
	var end_sec: float = 0.0
	var linked_segment_id: String = ""
	var bpm: float = 0.0 # <= 0 继承 chart.bpm


# T10: 轨道部件轨（杂草/蝙蝠/猫/玫瑰/镜子门/车站等固定在左/中/右某条轨道上并随统一 3D 速度退行缩小）
class TrackPropData extends RefCounted:
	var id: String = ""
	var time_sec: float = 0.0
	var lane: int = 0 # -1 = left, 0 = center, 1 = right
	var prop_type: String = "weed"
	var hit_score_delta: int = 0
	var miss_score_delta: int = 0
	var rail_section: String = ""
	var shatterable: bool = true
	var mirror_dir: String = "left"
	var mirror_accept: String = "entity"
	var pair_id: String = ""
	var station_light: bool = false
	var ext: Dictionary = {}


var schema_version: int = 1
var level_id: String = "level_1_huayuanlu_b1"
var station_name: String = "花园路B1↑"
var chart_mode: String = "drive"
var bgm_path: String = "res://assets/audio/bgm/level1_bgm.ogg"
var audio_offset_sec: float = 0.0
var start_time_sec: float = 0.0
var duration_sec: float = 0.0 # T9: >0 时显式指定与 BGM 等长的谱面时长
var bpm: float = 120.0
var judgment_mode: String = "dual_match_direction_and_slot"
var timing: ChartTiming = ChartTiming.new()
var scoring: ChartScoring = ChartScoring.new()
var perspective: Dictionary = {} # T9: 透视面积/3D摄像机参数
var nodes: Array[ChartNodeData] = []
var segments: Array[TrackSegmentData] = []
var visual_tracks: Array[VisualTrackSegmentData] = []
var visual_tracks_authored: bool = false
var metronome_segments: Array[MetronomeSegmentData] = []
var metronome_segments_authored: bool = false
var track_props: Array[TrackPropData] = []
var bound_events: Array[Dictionary] = []
var dropoff_nodes: Array[Dictionary] = []
var home_turns: Array[Dictionary] = []
var dialogue_cues: Array[Dictionary] = []
var timeline_cues: Array[Dictionary] = []
var rail_sequence := preload("res://scripts/data/rail_sequence.gd").new()


func get_prop_rail_section(prop: TrackPropData) -> Dictionary:
	var tick := floori(prop.time_sec / rail_sequence.STEP + 0.000001)
	if prop.rail_section.is_empty():
		return rail_sequence.section_at(tick, prop.lane)
	for section: Dictionary in rail_sequence.sections:
		if int(section.start) <= tick and tick < int(section.end) and rail_sequence.section_id(section) == prop.rail_section:
			return section
	return {}


func mirror_intervals() -> Array[Dictionary]:
	var intervals: Array[Dictionary] = []
	var doors: Array[TrackPropData] = []
	for prop: TrackPropData in track_props:
		if prop != null and prop.prop_type in ["mirror_split", "mirror_return", "mirror_return_opaque", "mirror_return_translucent"]:
			doors.append(prop)
	doors.sort_custom(func(a: TrackPropData, b: TrackPropData) -> bool: return a.time_sec < b.time_sec)
	var used_returns := {}
	for split: TrackPropData in doors:
		if split.prop_type != "mirror_split":
			continue
		var closing: TrackPropData = null
		for door: TrackPropData in doors:
			if door.time_sec <= split.time_sec or used_returns.has(door):
				continue
			if door.prop_type == "mirror_split":
				if split.pair_id.is_empty():
					break
				continue
			if door.pair_id == split.pair_id:
				closing = door
				used_returns[door] = true
				break
		intervals.append({"split": split, "return": closing})
	return intervals


func validate_mirror_doors() -> PackedStringArray:
	var issues := PackedStringArray()
	var paired_returns := {}
	var previous_end := -1.0
	for interval: Dictionary in mirror_intervals():
		var split: TrackPropData = interval.split
		var closing: TrackPropData = interval["return"]
		if split.mirror_dir not in VALID_MIRROR_DIRS:
			issues.append("镜子门 %s（%.3f 秒）的分裂方向无效" % [split.id, split.time_sec])
		if split.time_sec < previous_end:
			issues.append("镜子门 %.3f 秒的分裂区间与上一段重叠" % split.time_sec)
		if closing != null:
			paired_returns[closing] = true
			previous_end = maxf(previous_end, closing.time_sec)
		elif not bool(split.ext.get("open_at_finish", false)):
			issues.append("镜子门未闭合：%.3f 秒的分裂门缺少配对回归门" % split.time_sec)
		else:
			previous_end = INF
	for door: TrackPropData in track_props:
		if door != null and door.prop_type in ["mirror_return", "mirror_return_opaque", "mirror_return_translucent"]:
			if not paired_returns.has(door):
				issues.append("镜子门未配对：%.3f 秒的回归门缺少分裂门" % door.time_sec)
			if door.mirror_accept not in VALID_MIRROR_ACCEPTS:
				issues.append("镜子门 %s（%.3f 秒）的回归接收对象无效" % [door.id, door.time_sec])
	return issues


func validate_rail_sequence(duration: float) -> PackedStringArray:
	var issues := rail_sequence.validation(duration)
	for prop: TrackPropData in track_props:
		if prop != null and not prop.rail_section.is_empty() and get_prop_rail_section(prop).is_empty():
			issues.append("部件 %.3f 秒 的绑定轨段失效，请重新绑定。" % prop.time_sec)
	issues.append_array(validate_mirror_doors())
	return issues


func route_notes(decisions: Dictionary) -> Array[ChartNodeData]:
	if not rail_sequence.route_authored and not rail_sequence.has_guide_hints:
		return nodes
	var notes: Array[ChartNodeData] = []
	if not rail_sequence.route_authored:
		notes.assign(nodes)
	var grouped := {}
	for event: Dictionary in rail_sequence.active_events():
		var section := rail_sequence.pick_section(event)
		if not section.is_empty():
			grouped[rail_sequence.section_id(section)] = true
	for entry: Dictionary in rail_sequence.route_path(decisions):
		var section: Dictionary = entry.section
		var direction := rail_sequence.turn_direction(section)
		var id := rail_sequence.section_id(section)
		if direction.is_empty() or grouped.has(id) or (not rail_sequence.route_authored and section.get("guide_hint") != true):
			continue
		var note := ChartNodeData.new()
		note.id = "route:" + id
		note.time_sec = int(section.start) * rail_sequence.STEP
		note.direction = direction
		note.part_id = "track_junction"
		note.target_slot = 1
		note.lead_time_sec = float(section.get("guide_lead_sec", -1.0))
		if section.get("guide_hint", false):
			note.ext["guide_hint"] = true
		notes.append(note)
	if not rail_sequence.route_authored and notes.size() != nodes.size():
		notes.sort_custom(func(a: ChartNodeData, b: ChartNodeData) -> bool: return a.time_sec < b.time_sec)
	return notes


func rail_event_note(event: Dictionary) -> ChartNodeData:
	var node := ChartNodeData.new()
	var section := rail_sequence.pick_section(event)
	node.id = rail_sequence.event_id(event)
	node.time_sec = int(event.pick_tick) * rail_sequence.STEP
	node.direction = rail_sequence.turn_direction(section)
	if node.direction.is_empty():
		node.direction = "left"
	node.part_id = "track_junction"
	return node


static func default_prop_hit_score(prop_type: String) -> int:
	match prop_type:
		"bat":
			return -50
		"rose":
			return -75
		"cat":
			return 50
		"weed", "mirror_split", "mirror_return", "station", "decor":
			return 0
		_:
			return 50


static func normalize_bound_event(raw: Dictionary, fallback_id: String = "") -> Dictionary:
	var return_mode := str(raw.get("end_return_mode", "continue")).strip_edges()
	if return_mode not in VALID_EVENT_RETURN_MODES:
		return_mode = "continue"
	var trigger_time := float(raw.get("trigger_time_sec", 0.0))
	if not is_finite(trigger_time) or trigger_time < 0.0:
		trigger_time = 0.0
	var dur := float(raw.get("duration_sec", 0.0))
	if not is_finite(dur) or dur < 0.0:
		dur = 0.0
	var out := {
		"id": str(raw.get("id", fallback_id)).strip_edges(),
		"title": str(raw.get("title", "")),
		"trigger_time_sec": trigger_time,
		"trigger_pos": str(raw.get("trigger_pos", "")),
		"continue_remaining": bool(raw.get("continue_remaining", true)),
		"asset": str(raw.get("asset", "")),
		"target": str(raw.get("target", "")),
		"action": str(raw.get("action", "")),
		"duration_sec": dur,
		"clear_condition": str(raw.get("clear_condition", "")),
		"control_train": bool(raw.get("control_train", false)),
		"control_music": bool(raw.get("control_music", false)),
		"control_chart": bool(raw.get("control_chart", false)),
		"control_input": bool(raw.get("control_input", false)),
		"wait_click": bool(raw.get("wait_click", false)),
		"end_return_mode": return_mode,
		"chart_slot": maxi(0, int(raw.get("chart_slot", 0))),
	}
	if out["id"].is_empty() and not fallback_id.is_empty():
		out["id"] = fallback_id
	return out


static func normalize_dropoff_node(raw: Dictionary, fallback_id: String = "") -> Dictionary:
	var node_type := str(raw.get("node_type", "dropoff")).strip_edges().to_lower()
	if node_type not in VALID_DROPOFF_NODE_TYPES:
		node_type = "dropoff"
	var direction := str(raw.get("direction", "left")).strip_edges().to_lower()
	if direction not in ["left", "right"]:
		direction = "left"
	if node_type == "forward":
		direction = "right"
	elif node_type == "backward":
		direction = "left"
	var cue_beat := float(raw.get("cue_beat", 0.0))
	if not is_finite(cue_beat) or cue_beat < 0.0:
		cue_beat = 0.0
	var target_beat := float(raw.get("target_beat", cue_beat))
	if not is_finite(target_beat) or target_beat < cue_beat:
		target_beat = cue_beat
	var dur_sec := float(raw.get("duration_sec", 1.0 if node_type == "blackout" else 0.0))
	if not is_finite(dur_sec) or dur_sec < 0.0:
		dur_sec = 1.0 if node_type == "blackout" else 0.0
	var platform_num := maxi(0, int(raw.get("platform_number", 0)))
	var out := {
		"id": str(raw.get("id", fallback_id)).strip_edges(),
		"node_type": node_type,
		"passenger": str(raw.get("passenger", "")),
		"station": str(raw.get("station", "")),
		"cue_beat": cue_beat,
		"target_beat": target_beat,
		"direction": direction,
		"expression": str(raw.get("expression", "")),
		"dialogue": str(raw.get("dialogue", "")),
		"station_light": bool(raw.get("station_light", false)),
		"platform_number": platform_num,
		"car_light_id": str(raw.get("car_light_id", "")).strip_edges(),
		"duration_sec": dur_sec,
		"segment_light_order": str(raw.get("segment_light_order", "")).strip_edges(),
	}
	if out["id"].is_empty() and not fallback_id.is_empty():
		out["id"] = fallback_id
	return out


static func normalize_home_turn(raw: Dictionary, fallback_id: String = "") -> Dictionary:
	var actor := str(raw.get("actor", "protagonist")).strip_edges().to_lower()
	if actor not in VALID_HOME_TURN_ACTORS:
		actor = "protagonist"
	var t := float(raw.get("time_sec", 0.0))
	if not is_finite(t) or t < 0.0:
		t = 0.0
	var out := raw.duplicate(true)
	out.merge({
		"id": str(raw.get("id", fallback_id)).strip_edges(),
		"time_sec": t,
		"actor": actor,
		"locked_end": bool(raw.get("locked_end", false)),
	}, true)
	if out["id"].is_empty() and not fallback_id.is_empty():
		out["id"] = fallback_id
	return out


static func rebuild_home_turn_actors_list(turns: Array[Dictionary], end_time_sec: float = -1.0) -> Array[Dictionary]:
	if turns.is_empty():
		return []
	var regular: Array[Dictionary] = []
	var locked_tail: Dictionary = {}
	for i: int in range(turns.size()):
		var item := normalize_home_turn(turns[i], "turn_%02d" % (i + 1))
		if bool(item.get("locked_end", false)):
			if locked_tail.is_empty() or float(item.get("time_sec", 0.0)) >= float(locked_tail.get("time_sec", 0.0)):
				if not locked_tail.is_empty():
					locked_tail["locked_end"] = false
					regular.append(locked_tail)
				locked_tail = item
			else:
				item["locked_end"] = false
				regular.append(item)
		else:
			regular.append(item)
	regular.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta := float(a.get("time_sec", 0.0))
		var tb := float(b.get("time_sec", 0.0))
		if is_equal_approx(ta, tb):
			return str(a.get("id", "")) < str(b.get("id", ""))
		return ta < tb
	)
	var rebuilt: Array[Dictionary] = []
	for item: Dictionary in regular:
		item["locked_end"] = false
		rebuilt.append(item)
	var max_regular_time := float(rebuilt[rebuilt.size() - 1].get("time_sec", 0.0)) if not rebuilt.is_empty() else 0.0
	if not locked_tail.is_empty():
		var tail_time := float(locked_tail.get("time_sec", 0.0))
		if is_finite(end_time_sec) and end_time_sec > 0.0:
			tail_time = maxf(end_time_sec, max_regular_time)
		else:
			tail_time = maxf(tail_time, max_regular_time)
		locked_tail["time_sec"] = tail_time
		locked_tail["locked_end"] = true
		rebuilt.append(locked_tail)
	elif not rebuilt.is_empty():
		var last_item: Dictionary = rebuilt[rebuilt.size() - 1]
		if is_finite(end_time_sec) and end_time_sec > 0.0:
			last_item["time_sec"] = maxf(end_time_sec, float(last_item.get("time_sec", 0.0)))
		last_item["locked_end"] = true
	for idx: int in range(rebuilt.size()):
		rebuilt[idx]["actor"] = "protagonist" if idx % 2 == 0 else "player"
	return rebuilt


func rebuild_home_turn_actors(end_time_sec: float = -1.0) -> void:
	if home_turns.any(func(turn: Dictionary) -> bool: return turn.has("end_sec")):
		home_turns.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a.get("time_sec", 0.0)) < float(b.get("time_sec", 0.0)))
		return
	var target_end := end_time_sec
	if target_end <= 0.0 and is_finite(duration_sec) and duration_sec > 0.0:
		target_end = duration_sec
	home_turns = rebuild_home_turn_actors_list(home_turns, target_end)


static func is_startup_gate_part(part_id: String) -> bool:
	return part_id.strip_edges().to_lower().get_file().get_basename() in ["yellow_barrier", "prop_yellow_barrier"]


func get_node_lead_time(node: ChartNodeData) -> float:
	return node.lead_time_sec if node.lead_time_sec >= 0.0 else timing.note_lead_time_sec


func get_node_score_add(node: ChartNodeData) -> int:
	return node.score_add if node.score_add >= 0 else scoring.default_score_add


func get_node_score_sub(node: ChartNodeData) -> int:
	return node.score_sub if node.score_sub >= 0 else scoring.default_score_sub


func get_beat_sec() -> float:
	return 60.0 / bpm if is_finite(bpm) and bpm > 0.0 else 0.5


func get_first_input_time_sec() -> float:
	var safe_start := start_time_sec if is_finite(start_time_sec) else 0.0
	return maxf(0.0, safe_start) + FIRST_INPUT_GUARD_SEC


func get_effective_duration_sec(fallback_min: float = 22.0) -> float:
	if is_finite(duration_sec) and duration_sec > 0.0:
		return duration_sec
	var dur: float = fallback_min
	if not nodes.is_empty():
		dur = maxf(dur, nodes[nodes.size() - 1].time_sec + 4.5)
	for seg: TrackSegmentData in segments:
		if seg != null and is_finite(seg.end_sec):
			dur = maxf(dur, seg.end_sec + 1.0)
	for vseg: VisualTrackSegmentData in visual_tracks:
		if vseg != null and is_finite(vseg.end_sec):
			dur = maxf(dur, vseg.end_sec + 1.0)
	for mseg: MetronomeSegmentData in metronome_segments:
		if mseg != null and is_finite(mseg.end_sec):
			dur = maxf(dur, mseg.end_sec + 1.0)
	for prop: TrackPropData in track_props:
		if prop != null and is_finite(prop.time_sec):
			dur = maxf(dur, prop.time_sec + 2.0)
	for ev: Dictionary in bound_events:
		var ev_end := float(ev.get("trigger_time_sec", 0.0)) + maxf(0.0, float(ev.get("duration_sec", 0.0)))
		if is_finite(ev_end):
			dur = maxf(dur, ev_end + 1.0)
	var beat_sec := get_beat_sec()
	for dnode: Dictionary in dropoff_nodes:
		var t_beat := float(dnode.get("target_beat", 0.0))
		if is_finite(t_beat):
			dur = maxf(dur, t_beat * beat_sec + maxf(0.0, float(dnode.get("duration_sec", 0.0))) + 2.0)
	for turn: Dictionary in home_turns:
		var t_sec := float(turn.get("time_sec", 0.0))
		if is_finite(t_sec):
			dur = maxf(dur, t_sec)
	for section: Dictionary in rail_sequence.sections:
		dur = maxf(dur, int(section.get("end", 0)) * rail_sequence.STEP)
	for key: Dictionary in rail_sequence.cameras:
		dur = maxf(dur, float(key.get("time", 0.0)))
	return dur


func get_segment_at(time_sec: float) -> TrackSegmentData:
	for segment: TrackSegmentData in segments:
		if time_sec >= segment.start_sec and time_sec < segment.end_sec:
			return segment
	return null


func get_visual_tracks_at(time_sec: float) -> Array[VisualTrackSegmentData]:
	var active: Array[VisualTrackSegmentData] = []
	for seg: VisualTrackSegmentData in visual_tracks:
		if seg != null and time_sec >= seg.start_sec and time_sec < seg.end_sec:
			active.append(seg)
	return active


func uses_visual_tracks() -> bool:
	return visual_tracks_authored or not visual_tracks.is_empty()


func get_visual_track_at(time_sec: float, lane: int) -> VisualTrackSegmentData:
	for seg: VisualTrackSegmentData in visual_tracks:
		if seg != null and seg.lane == lane and time_sec >= seg.start_sec and time_sec < seg.end_sec:
			return seg
	return null


func get_metronome_segment_at(time_sec: float) -> MetronomeSegmentData:
	for seg: MetronomeSegmentData in metronome_segments:
		if seg != null and time_sec >= seg.start_sec and time_sec <= seg.end_sec:
			return seg
	return null


func uses_metronome_track() -> bool:
	return metronome_segments_authored or not metronome_segments.is_empty()


func get_hazard_segments() -> Array[TrackSegmentData]:
	var hazards: Array[TrackSegmentData] = []
	for segment: TrackSegmentData in segments:
		if segment.track_type in ["cliff", "repair"] or segment.metronome_enabled:
			hazards.append(segment)
	return hazards


func sort_nodes_and_segments() -> void:
	nodes.sort_custom(func(a: ChartNodeData, b: ChartNodeData) -> bool:
		if a.time_sec == b.time_sec:
			return a.id < b.id
		return a.time_sec < b.time_sec
	)
	segments.sort_custom(func(a: TrackSegmentData, b: TrackSegmentData) -> bool:
		if a.start_sec == b.start_sec:
			if a.end_sec == b.end_sec:
				return a.id < b.id
			return a.end_sec < b.end_sec
		return a.start_sec < b.start_sec
	)
	visual_tracks.sort_custom(func(a: VisualTrackSegmentData, b: VisualTrackSegmentData) -> bool:
		if a.start_sec == b.start_sec:
			if a.lane != b.lane:
				return a.lane < b.lane
			return a.id < b.id
		return a.start_sec < b.start_sec
	)
	metronome_segments.sort_custom(func(a: MetronomeSegmentData, b: MetronomeSegmentData) -> bool:
		if a.start_sec == b.start_sec:
			if a.end_sec == b.end_sec:
				return a.id < b.id
			return a.end_sec < b.end_sec
		return a.start_sec < b.start_sec
	)
	sort_track_props()
	bound_events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta := float(a.get("trigger_time_sec", 0.0))
		var tb := float(b.get("trigger_time_sec", 0.0))
		if is_equal_approx(ta, tb):
			return str(a.get("id", "")) < str(b.get("id", ""))
		return ta < tb
	)
	dropoff_nodes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ba := float(a.get("target_beat", 0.0))
		var bb := float(b.get("target_beat", 0.0))
		if is_equal_approx(ba, bb):
			var ca := float(a.get("cue_beat", 0.0))
			var cb := float(b.get("cue_beat", 0.0))
			if is_equal_approx(ca, cb):
				return str(a.get("id", "")) < str(b.get("id", ""))
			return ca < cb
		return ba < bb
	)
	if not home_turns.is_empty():
		rebuild_home_turn_actors()


func sort_track_props() -> void:
	track_props.sort_custom(func(a: TrackPropData, b: TrackPropData) -> bool:
		if a.time_sec == b.time_sec:
			if a.lane != b.lane:
				return a.lane < b.lane
			return a.id < b.id
		return a.time_sec < b.time_sec
	)

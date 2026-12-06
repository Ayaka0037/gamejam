class_name ChartData
extends RefCounted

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
]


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


# T10: 轨道部件轨（杂草/蝙蝠等固定在左/中/右某条轨道上并随统一 3D 速度退行缩小）
class TrackPropData extends RefCounted:
	var id: String = ""
	var time_sec: float = 0.0
	var lane: int = 0 # -1 = left, 0 = center, 1 = right
	var prop_type: String = "weed"
	var hit_score_delta: int = 50
	var miss_score_delta: int = 0
	var rail_section: String = ""


var schema_version: int = 1
var level_id: String = "level_1_huayuanlu_b1"
var station_name: String = "花园路B1↑"
var bgm_path: String = "res://assets/audio/bgm/level1_bgm.ogg"
var audio_offset_sec: float = 0.0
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
var rail_sequence := preload("res://scripts/data/rail_sequence.gd").new()


func get_prop_rail_section(prop: TrackPropData) -> Dictionary:
	var tick := floori(prop.time_sec / rail_sequence.STEP + 0.000001)
	if prop.rail_section.is_empty():
		return rail_sequence.section_at(tick, prop.lane)
	for section: Dictionary in rail_sequence.sections:
		if int(section.start) <= tick and tick < int(section.end) and rail_sequence.section_id(section) == prop.rail_section:
			return section
	return {}


func validate_rail_sequence(duration: float) -> PackedStringArray:
	var issues := rail_sequence.validation(duration)
	for prop: TrackPropData in track_props:
		if not prop.rail_section.is_empty() and get_prop_rail_section(prop).is_empty():
			issues.append("部件 %.3f 秒 的绑定轨段失效，请重新绑定。" % prop.time_sec)
	return issues


func route_notes(decisions: Dictionary) -> Array[ChartNodeData]:
	if not rail_sequence.route_authored:
		return nodes
	var notes: Array[ChartNodeData] = []
	var grouped := {}
	for event: Dictionary in rail_sequence.active_events():
		var section := rail_sequence.pick_section(event)
		if not section.is_empty():
			grouped[rail_sequence.section_id(section)] = true
	for entry: Dictionary in rail_sequence.route_path(decisions):
		var section: Dictionary = entry.section
		var direction := rail_sequence.turn_direction(section)
		var id := rail_sequence.section_id(section)
		if direction.is_empty() or grouped.has(id):
			continue
		var note := ChartNodeData.new()
		note.id = "route:" + id
		note.time_sec = int(section.start) * rail_sequence.STEP
		note.direction = direction
		note.part_id = "track_junction"
		note.target_slot = 1
		notes.append(note)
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
	return -50 if prop_type == "bat" else 50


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


func sort_track_props() -> void:
	track_props.sort_custom(func(a: TrackPropData, b: TrackPropData) -> bool:
		if a.time_sec == b.time_sec:
			if a.lane != b.lane:
				return a.lane < b.lane
			return a.id < b.id
		return a.time_sec < b.time_sec
	)

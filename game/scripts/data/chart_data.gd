class_name ChartData
extends RefCounted

const VALID_TRACK_TYPES: PackedStringArray = [
	"straight",
	"left_turn",
	"right_turn",
	"cliff",
	"repair",
]


class ChartTiming extends RefCounted:
	var judge_window_sec: float
	var note_lead_time_sec: float
	var slot_step_sec: float
	var cliff_fall_duration_sec: float
	var blackout_duration_sec: float
	var recover_duration_sec: float


class ChartScoring extends RefCounted:
	var default_score_add: int
	var default_score_sub: int
	var reset_combo_on_miss: bool
	var allow_negative_score: bool
	var scoreboard_anchor: String


class ChartNodeData extends RefCounted:
	var id: String
	var time_sec: float
	var direction: String
	var target_slot: int
	var part_id: String
	var effect_type: String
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


var schema_version: int
var level_id: String
var station_name: String
var bgm_path: String
var audio_offset_sec: float
var bpm: float = 120.0
var judgment_mode: String
var timing: ChartTiming = ChartTiming.new()
var scoring: ChartScoring = ChartScoring.new()
var nodes: Array[ChartNodeData] = []
var segments: Array[TrackSegmentData] = []


func get_node_lead_time(node: ChartNodeData) -> float:
	return node.lead_time_sec if node.lead_time_sec >= 0.0 else timing.note_lead_time_sec


func get_node_score_add(node: ChartNodeData) -> int:
	return node.score_add if node.score_add >= 0 else scoring.default_score_add


func get_node_score_sub(node: ChartNodeData) -> int:
	return node.score_sub if node.score_sub >= 0 else scoring.default_score_sub


func get_beat_sec() -> float:
	return 60.0 / bpm if is_finite(bpm) and bpm > 0.0 else 0.5


func get_segment_at(time_sec: float) -> TrackSegmentData:
	for segment: TrackSegmentData in segments:
		if time_sec >= segment.start_sec and time_sec < segment.end_sec:
			return segment
	return null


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

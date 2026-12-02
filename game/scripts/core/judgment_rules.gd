class_name JudgmentRules
extends RefCounted

const Chart = preload("res://scripts/data/chart_data.gd")

enum Outcome { NONE, HIT, WRONG_DIRECTION, WRONG_SLOT, WRONG_BOTH, MISS }

const TRACK_TRANSIT_SEC: float = 0.34


static func get_window_bounds(
	nodes: Array[Chart.ChartNodeData], index: int, window_sec: float
) -> Array[float]:
	var time_sec: float = nodes[index].time_sec
	var early := window_sec
	var late := window_sec
	if index > 0 and nodes[index - 1] != null:
		early = minf(early, _shared_window_limit(time_sec - nodes[index - 1].time_sec))
	if index + 1 < nodes.size() and nodes[index + 1] != null:
		late = minf(late, _shared_window_limit(nodes[index + 1].time_sec - time_sec))
	return [time_sec - early, time_sec + late]


static func _shared_window_limit(gap_sec: float) -> float:
	# Split the available input time equally on the two sides of the gap.
	var transit_sec := minf(TRACK_TRANSIT_SEC, gap_sec * 0.68)
	return maxf(0.0, (gap_sec - transit_sec) * 0.5)


static func compute_active_slot(elapsed_sec: float, slot_step_sec: float) -> int:
	if not is_finite(elapsed_sec) or elapsed_sec < 0.0 or not is_finite(slot_step_sec) or slot_step_sec <= 0.0:
		return 1
	# 消除十进制节拍边界在浮点除法中落入前一槽的舍入误差。
	return floori(elapsed_sec / slot_step_sec + 1e-9) % 4 + 1


const PIECE_STRAIGHT: String = "straight"
const PIECE_Y_FULL: String = "y_full"
const PIECE_Y_LEFT: String = "y_left"
const PIECE_Y_RIGHT: String = "y_right"


static func piece_type_for_slot(slot: int) -> String:
	match slot:
		1:
			return PIECE_STRAIGHT
		2:
			return PIECE_Y_FULL
		3:
			return PIECE_Y_LEFT
		4:
			return PIECE_Y_RIGHT
		_:
			return PIECE_STRAIGHT


static func slot_requires_direction(slot: int) -> bool:
	# 槽位 1 为直线，不用分左右；槽位 2/3/4（全Y / Y左半 / Y右半）需要判断方向。
	return slot != 1


# T6: 直线（槽位1）不区分方向仅判槽位与时机；全Y/Y左半/Y右半先判方向再判选轨槽。
static func evaluate_lever_input(
	node: Chart.ChartNodeData,
	input_time_sec: float,
	input_direction: String,
	active_slot: int,
	judge_window_sec: float,
	bounds: Array[float] = []
) -> Outcome:
	var opens_at := node.time_sec - judge_window_sec if bounds.is_empty() else bounds[0]
	var closes_at := node.time_sec + judge_window_sec if bounds.is_empty() else bounds[1]
	if input_time_sec < opens_at:
		return Outcome.NONE
	if input_time_sec > closes_at:
		return Outcome.MISS

	if not slot_requires_direction(node.target_slot):
		return Outcome.HIT if active_slot == node.target_slot else Outcome.WRONG_SLOT

	# 第一优先：转向方向判定
	if input_direction != node.direction:
		return Outcome.WRONG_DIRECTION if active_slot == node.target_slot else Outcome.WRONG_BOTH
	# 方向正确，再判选轨槽
	if active_slot == node.target_slot:
		return Outcome.HIT
	return Outcome.WRONG_SLOT


static func find_best_candidate_node(
	nodes: Array[Chart.ChartNodeData],
	resolved_ids: Dictionary,
	input_time_sec: float,
	judge_window_sec: float,
	input_direction: String = ""
) -> Chart.ChartNodeData:
	var best_node: Chart.ChartNodeData = null
	var best_abs_dt: float = INF
	var best_direction_matches: bool = false
	for index in range(nodes.size()):
		var node := nodes[index]
		if node == null or resolved_ids.has(node.id):
			continue
		var bounds := get_window_bounds(nodes, index, judge_window_sec)
		if input_time_sec < bounds[0]:
			break
		if input_time_sec <= bounds[1]:
			var abs_dt: float = absf(input_time_sec - node.time_sec)
			var direction_matches: bool = (not slot_requires_direction(node.target_slot)) or node.direction == input_direction
			if (direction_matches and not best_direction_matches) \
					or (direction_matches == best_direction_matches and abs_dt < best_abs_dt):
				best_abs_dt = abs_dt
				best_node = node
				best_direction_matches = direction_matches
	return best_node


static func is_node_missed(
	node: Chart.ChartNodeData, current_time_sec: float, judge_window_sec: float
) -> bool:
	return current_time_sec > node.time_sec + judge_window_sec


static func apply_score(
	current_score: int,
	current_combo: int,
	max_combo: int,
	outcome: Outcome,
	chart: Chart,
	node: Chart.ChartNodeData
) -> Dictionary:
	var score: int = current_score
	var combo: int = current_combo
	match outcome:
		Outcome.HIT:
			score += chart.get_node_score_add(node)
			combo += 1
			max_combo = maxi(max_combo, combo)
		Outcome.WRONG_DIRECTION, Outcome.WRONG_SLOT, Outcome.WRONG_BOTH, Outcome.MISS:
			score -= chart.get_node_score_sub(node)
			if not chart.scoring.allow_negative_score:
				score = maxi(0, score)
			if outcome == Outcome.WRONG_SLOT or chart.scoring.reset_combo_on_miss:
				combo = 0

	return {"score": score, "combo": combo, "max_combo": max_combo, "delta": score - current_score}


static func apply_prop_score(
	current_score: int,
	score_delta: int,
	allow_negative_score: bool = false
) -> Dictionary:
	var next_score: int = current_score + score_delta
	if not allow_negative_score:
		next_score = maxi(0, next_score)
	return {"score": next_score, "delta": next_score - current_score}

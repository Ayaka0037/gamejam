class_name JudgmentRules
extends RefCounted

const Chart = preload("res://scripts/data/chart_data.gd")

enum Outcome { NONE, HIT, WRONG_DIRECTION, WRONG_SLOT, WRONG_BOTH, MISS }


static func compute_active_slot(elapsed_sec: float, slot_step_sec: float) -> int:
	if not is_finite(elapsed_sec) or elapsed_sec < 0.0 or not is_finite(slot_step_sec) or slot_step_sec <= 0.0:
		return 1
	# 消除十进制节拍边界在浮点除法中落入前一槽的舍入误差。
	return floori(elapsed_sec / slot_step_sec + 1e-9) % 4 + 1


# T6: 转向按键判定为第一优先，先判时机与方向；方向匹配后再判底部选轨槽，错槽依旧失败（扣分掉崖）但明确区分反馈。
static func evaluate_lever_input(
	node: Chart.ChartNodeData,
	input_time_sec: float,
	input_direction: String,
	active_slot: int,
	judge_window_sec: float
) -> Outcome:
	if input_time_sec < node.time_sec - judge_window_sec:
		return Outcome.NONE
	if is_node_missed(node, input_time_sec, judge_window_sec):
		return Outcome.MISS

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
	for node: Chart.ChartNodeData in nodes:
		if node == null or resolved_ids.has(node.id):
			continue
		if input_time_sec < node.time_sec - judge_window_sec:
			break
		if input_time_sec <= node.time_sec + judge_window_sec:
			var abs_dt: float = absf(input_time_sec - node.time_sec)
			var direction_matches: bool = node.direction == input_direction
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


static func compute_grade(bad_count: int, miss_count: int) -> String:
	if bad_count <= 0:
		return "A"
	if miss_count <= 0:
		return "B"
	return "D"

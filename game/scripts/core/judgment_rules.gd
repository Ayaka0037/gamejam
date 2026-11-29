class_name JudgmentRules
extends RefCounted

const Chart = preload("res://scripts/data/chart_data.gd")

enum Outcome { NONE, HIT, WRONG_DIRECTION, WRONG_SLOT, WRONG_BOTH, MISS }


static func compute_active_slot(elapsed_sec: float, slot_step_sec: float) -> int:
	if elapsed_sec < 0.0:
		return 1
	return int(floor(elapsed_sec / slot_step_sec)) % 4 + 1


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

	var direction_matches: bool = input_direction == node.direction
	var slot_matches: bool = active_slot == node.target_slot
	if direction_matches and slot_matches:
		return Outcome.HIT
	if direction_matches:
		return Outcome.WRONG_SLOT
	if slot_matches:
		return Outcome.WRONG_DIRECTION
	return Outcome.WRONG_BOTH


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
			if chart.scoring.reset_combo_on_miss:
				combo = 0

	return {"score": score, "combo": combo, "max_combo": max_combo, "delta": score - current_score}

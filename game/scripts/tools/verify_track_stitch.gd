extends SceneTree

const Level = preload("res://scripts/level1/level1_controller.gd")
const Rules = preload("res://scripts/core/judgment_rules.gd")
const Stitch = preload("res://scripts/level1/track_stitch_layer.gd")

var failures: int = 0
var log_lines: PackedStringArray = []


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, msg: String) -> void:
	if ok:
		log_lines.append("PASS: " + msg)
	else:
		failures += 1
		log_lines.append("FAIL: " + msg)


func _run() -> void:
	var level: Level = load("res://scenes/level1_main.tscn").instantiate()
	root.add_child(level)
	level.set_process(false)

	var stitch := level.world_view.get_stitch_track_layer()
	_expect(stitch != null, "TrackStitchLayer exists on WorldStageView")
	if stitch == null:
		quit(1)
		return
	_expect(stitch.get_stitched_count() == 1, "Initial state has 1 straight track segment")
	_expect(not stitch.has_active_fly_in(), "No fly-in before start")

	_verify_successful_run(level, false)
	_verify_successful_run(level, true)
	_verify_close_window_edges(level)
	_verify_wrong_direction(level)
	await process_frame

	for line: String in log_lines:
		print(line)
	print("FAILURES=%d" % failures)
	level.audio_clock.stop_and_reset()
	level.free()
	quit(0 if failures == 0 else 1)


func _start(level: Level) -> void:
	level.restart_level()
	level.start_level()
	level.step_simulation(1.0)
	_expect(int(level.get("game_state")) == Level.GameState.RUNNING, "Level enters RUNNING after startup gate")


func _step_to(level: Level, time_sec: float) -> void:
	level.step_simulation(maxf(0.0, time_sec - level.audio_clock.get_song_time_sec()))


func _verify_successful_run(level: Level, late_hits: bool) -> void:
	_start(level)
	var stitch := level.world_view.get_stitch_track_layer()
	var train := level.world_view.get_node("Pseudo3DTrainLayer") as Node2D
	var chart := level.chart
	var steady_x := 0.0
	for index in range(chart.nodes.size()):
		var node := chart.nodes[index]
		var label := "%s %s" % [node.id, "late" if late_hits else "early"]
		var bounds := Rules.get_window_bounds(chart.nodes, index, chart.timing.judge_window_sec)
		var slot_step := chart.timing.slot_step_sec
		var slot_start := floorf(node.time_sec / slot_step) * slot_step
		var input_sec := maxf(bounds[0], slot_start) + 0.003
		if late_hits:
			input_sec = minf(bounds[1], slot_start + slot_step) - 0.003
		_step_to(level, minf(node.time_sec, input_sec) - 0.008)
		var frontier := stitch._latest_frontier()
		var seam: float = frontier["end_sec"]
		var preview_z := stitch._time_to_z(seam)
		_expect(preview_z > 0.02 and preview_z < 1.0 and not stitch.has_active_fly_in(),
			label + " sees the pending seam ahead of the train before input")
		_expect(is_equal_approx(stitch.get_train_world_x(), steady_x) and is_zero_approx(train.rotation),
			label + " train is steady before the note and input")
		if late_hits:
			_step_to(level, node.time_sec)
			_expect(is_equal_approx(stitch.get_train_world_x(), steady_x) and is_zero_approx(train.rotation),
				label + " train is still steady at note time without a hit")

		_step_to(level, input_sec)
		level.submit_lever_input("right" if node.target_slot == 1 else node.direction)
		_expect(level.resolved_ids.get(node.id) == "hit" and stitch.has_active_fly_in(),
			label + " correct input launches the piece")
		if not stitch.has_active_fly_in():
			return
		var piece: Dictionary = stitch._flying_pieces.front()
		var land: float = piece["land_sec"]
		var duration: float = piece["curve_duration"]
		var offset := float(piece["end_x"]) - float(piece["start_x"])
		var next_open: float = INF
		if index + 1 < chart.nodes.size():
			next_open = Rules.get_window_bounds(chart.nodes, index + 1, chart.timing.judge_window_sec)[0]
		_expect(is_equal_approx(seam, float(piece["start_sec"])) and input_sec < land and land < seam,
			label + " lands at the advertised seam before reaching it")
		_step_to(level, (input_sec + land) * 0.5)
		_expect(stitch.has_active_fly_in() and is_equal_approx(stitch.get_train_world_x(), steady_x)
			and is_zero_approx(train.rotation), label + " no turn while the piece is flying")
		_step_to(level, (land + seam) * 0.5)
		_expect(not stitch.has_active_fly_in() and stitch.get_stitched_count() == index + 2
			and is_equal_approx(stitch.get_train_world_x(), steady_x) and is_zero_approx(train.rotation),
			label + " landed rail leaves the train straight until entry")
		_step_to(level, seam)
		_expect(is_equal_approx(stitch.get_train_world_x(), steady_x) and is_zero_approx(train.rotation),
			label + " no jump in position or heading at the seam")

		if duration > 0.0:
			_expect(seam + duration < next_open and seam + duration < float(piece["end_sec"]),
				label + " exits onto straight rail before the next window opens")
			_verify_curve(level, stitch, train, piece, offset, label)

		steady_x = piece["end_x"]
		var settled_sec := minf(seam + duration + 0.005, next_open)
		_step_to(level, settled_sec)
		_expect(is_equal_approx(stitch.get_train_world_x(), steady_x) and is_zero_approx(train.rotation),
			label + " steady after the curve")
		if is_finite(next_open):
			_step_to(level, next_open)
			_expect(is_equal_approx(stitch.get_train_world_x(), steady_x) and is_zero_approx(train.rotation),
				label + " still steady when the next window opens")
		if index in [3, 6]:
			_expect(absf(bounds[1] - node.time_sec - 0.08) < 1e-7 and duration >= 0.16,
				label + " half-second pair reserves room for a smooth bend")


func _verify_curve(level: Level, stitch: Stitch, train: Node2D, piece: Dictionary, offset: float, label: String) -> void:
	var seam: float = piece["start_sec"]
	var duration: float = piece["curve_duration"]
	var start_x: float = piece["start_x"]
	var x_matches := true
	var angle_matches := true
	var last_x := start_x
	for fraction: float in [0.1, 0.25, 0.5, 0.75, 0.9]:
		_step_to(level, seam + duration * fraction)
		var x := stitch.get_train_world_x()
		var depth := stitch._time_to_z(level.audio_clock.get_song_time_sec() + 0.0001)
		var nose: Vector2 = stitch._sample_strip_frame(piece, x, offset, 1.0)["center"]
		var next: Vector2 = stitch._sample_strip_frame(piece, x, offset, depth)["center"]
		var straight: Vector2 = stitch._sample_frame(depth)["center"] - nose
		var expected_angle := straight.angle_to(next - nose)
		var expected_x := start_x + offset * smoothstep(0.0, 1.0, fraction)
		x_matches = x_matches and absf(x - expected_x) < 0.0001 and (x - last_x) * offset > 0.0 \
			and stitch.to_global(nose).distance_to(train.global_position) < 0.01
		angle_matches = angle_matches and absf(train.rotation - expected_angle) < 0.006 \
			and train.rotation * offset < 0.0
		last_x = x
	_expect(x_matches, label + " train follows the rendered branch through the turn")
	_expect(angle_matches, label + " train rotation matches the rendered tangent through the turn")


func _verify_close_window_edges(level: Level) -> void:
	var chart := level.chart
	for index in [3, 6]:
		var closes := Rules.get_window_bounds(chart.nodes, index, chart.timing.judge_window_sec)[1]
		var opens := Rules.get_window_bounds(chart.nodes, index + 1, chart.timing.judge_window_sec)[0]
		var first := chart.nodes[index]
		var second := chart.nodes[index + 1]
		var window := chart.timing.judge_window_sec
		_expect(Rules.find_best_candidate_node(chart.nodes, {}, closes, window, first.direction) == first
			and Rules.find_best_candidate_node(chart.nodes, {}, closes + 0.001, window, first.direction) == null,
			first.id + " latest input is inclusive and the old late overrun is rejected")
		_expect(Rules.find_best_candidate_node(chart.nodes, {}, opens - 0.001, window, second.direction) == null
			and Rules.find_best_candidate_node(chart.nodes, {}, opens, window, second.direction) == second,
			second.id + " next input starts only when its window opens")


func _verify_wrong_direction(level: Level) -> void:
	_start(level)
	var stitch := level.world_view.get_stitch_track_layer()
	_step_to(level, level.chart.nodes[0].time_sec)
	level.submit_lever_input("right")
	_expect(level.hit_count == 1, "Straight piece accepts either direction")
	_step_to(level, level.chart.nodes[1].time_sec)
	level.submit_lever_input("left")
	_expect(level.wrong_count == 1, "Full-Y piece (slot 2) rejects wrong direction")
	_expect(not stitch.has_active_fly_in(), "Wrong direction does not fly in a piece")
	_expect(int(level.get("hazard_state")) == Level.HazardState.CLIFF_FALL, "Wrong direction triggers cliff fall")

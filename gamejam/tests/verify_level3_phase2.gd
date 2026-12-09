extends SceneTree
## Run in windowed Godot with a fresh APPDATA directory under .phase2-user.
## User data lives there so this check can exercise the real slot writer.

const Overlay = preload("res://scripts/duty_room/home_turn_minigame_overlay.gd")
const Loader = preload("res://scripts/data/chart_loader.gd")
const Layout = preload("res://assets/b3/level3_layout.json")
var failures: Array[String] = []


func _initialize() -> void:
	if "--natural" in OS.get_cmdline_user_args():
		call_deferred("_verify_real_playback")
	else:
		call_deferred("_verify")


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures.append(description)
		push_error(description)


func _verify() -> void:
	var destination := ProjectSettings.globalize_path(Loader.slot_path(3)).replace("\\", "/")
	if not destination.contains("/.phase2-user/"):
		push_error("Use a dedicated APPDATA under .phase2-user for chart verification.")
		quit(1)
		return
	root.content_scale_size = Vector2i(1040, 720)
	root.size = Vector2i(1040, 720)
	var level := Overlay.new()
	root.add_child(level)
	var builtin := Loader.load_from_file("res://data/level3_chart.json")
	_check(builtin.ok, "Built-in chart loads")
	var legacy_chart := Loader.to_dict(builtin.data)
	legacy_chart.duration_sec = 48.0
	level.start_session(legacy_chart, null, true)
	print("LEVEL3_VERIFY display=", DisplayServer.get_name(), " duration=", level._total_duration_sec)
	_check(DisplayServer.get_name() != "headless", "Windowed display is required")
	_check(level._active_mode == "hop", "Hop starts the default chart")
	_check(level._total_duration_sec > 210.0 and is_equal_approx(level._total_duration_sec, builtin.data.duration_sec),
		"Legacy chart duration cannot truncate the MP3")
	_check(level._hop_mask.clip_children == CanvasItem.CLIP_CHILDREN_AND_DRAW, "The stationary hop background draws and clips")

	for row: Dictionary in Layout.data.room_layers + Layout.data.game_layers:
		var bbox: Array = row.bbox
		var scale := 720.0 / float(Layout.data.canvas_size[1])
		var expected := Rect2(Vector2(bbox[0], bbox[1]) * scale, Vector2(bbox[2] - bbox[0], bbox[3] - bbox[1]) * scale)
		_check(level._layer_rect(row.filename).is_equal_approx(expected), "%s mapped to PSD bbox" % row.filename)
		var texture := level._load_b3_tex(row.filename)
		_check(texture != null and texture.get_size().is_equal_approx(expected.size / scale), "%s source dimensions" % row.filename)

	var initial := level._hop_pose(0.0)
	var stride := level._hop_stride()
	for i in range(3):
		var before := level._hop_pose(10.0)
		var house_before: Transform2D = before.house
		_check((house_before * level._hop_cell(i + 1)).is_equal_approx(level._hop_target()), "Step %d targets the next cell" % (i + 1))
		level._advance_step(float(i), false, 0.25)
		var landing := level._hop_pose(float(i) + 0.10001)
		_check(Vector2(landing.pawn).is_equal_approx(Vector2(initial.pawn) + stride), "Step %d lands one fixed stride forward" % (i + 1))
		var returning := level._hop_pose(float(i) + 0.175)
		var house_return: Transform2D = returning.house
		_check((house_return * level._hop_cell(i + 1)).is_equal_approx(returning.pawn), "Step %d keeps pawn on the occupied cell while rotating" % (i + 1))
	var closed := level._hop_pose(10.0)
	_check(closed == initial, "Three-step final position, facing, house transform and occupied cell equal the initial state")

	level.start_session(Loader.to_dict(builtin.data), null, true)
	level._audio_clock.advance_for_test(0.75)
	await process_frame
	await process_frame
	_check(level._completed_in_turn == 1, "Demo executes at the authored step time")
	_check(level._hop_mask.texture == level._load_b3_tex("bg_0.png") and is_zero_approx(level._hop_mask.rotation),
		"Hop background stays fixed while the house moves")
	var left_rect := level._left_dialogue.get_active_dialogue_rect()
	_check(left_rect.has_area() and left_rect.position.x < 520 and not left_rect.intersects(level._layer_rect("bg_0.png")), "Clock side bubble clears the core art")
	_check(level._left_dialogue.typing and level._left_dialogue._typing_sfx != null
		and level._left_dialogue._typing_sfx.playing, "Mainline dialogue starts its SceneSfx typing loop")
	level._left_dialogue.advance()
	_check(not level._left_dialogue._nameplate.visible and level._left_dialogue._speaker.text.is_empty(), "No on-screen speaker name")
	_check(level.find_child("*Portrait*", true, false) == null, "No portrait control")
	await _capture("hop-and-clock")

	level._audio_clock.advance_for_test(3.50)
	await process_frame
	await process_frame
	_check(level._is_player_turn(), "Music enters the authored player round")
	var steps_before := level._player_completed_steps
	_click_stage(level._hop_target())
	_check(level._player_completed_steps == steps_before, "Click before its time is rejected")
	level._audio_clock.advance_for_test(0.33)
	await process_frame
	await process_frame
	_click_stage(Vector2(100.0, 500.0))
	_check(level._player_completed_steps == steps_before, "Off-target click is rejected")
	_click_stage(level._hop_target())
	_check(level._player_completed_steps == steps_before + 1, "Player clicks one step at the scheduled cell")
	_click_stage(level._hop_target())
	_check(level._player_completed_steps == steps_before + 1, "Next click waits for return and its own node")
	for target_time: float in [5.58, 6.58]:
		level._audio_clock.advance_for_test(target_time - level._audio_clock.get_song_time_sec())
		await process_frame
		await process_frame
		_click_stage(level._hop_target())
	_check(level._player_completed_steps == steps_before + 3, "The player completes all three authored hop nodes")
	_check(level._hop_pose(7.0) == initial, "The playable three-step loop closes after settling")
	var phone_rect := level._phone_dialogue.get_active_dialogue_rect()
	_check(phone_rect.has_area() and phone_rect.position.x >= 520 and phone_rect.position.y >= 500, "Phone bubble uses lower-right placement")

	level._audio_clock.advance_for_test(15.7 - level._audio_clock.get_song_time_sec())
	await process_frame
	await process_frame
	_check(not level._background_visible and not level._hop_mask.visible and not level._left_dialogue.visible, "Background hide clears minigame art and the clock bubble")
	await _capture("background-hidden")
	level._audio_clock.advance_for_test(0.6)
	await process_frame
	await process_frame
	_check(level._background_visible and level._active_mode == "drag", "Background show restores the art on the authored timeline")
	await _capture("drag")

	level.open_timeline_editor()
	await process_frame
	_check(is_equal_approx(level._editor_duration_sec, level._total_duration_sec), "Editor timeline spans the whole song")
	var timeline = level._editor_canvas
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.position.x = timeline._time_to_x(20.0)
	timeline._change_view(wheel)
	_check(timeline._view_span_sec < level._editor_duration_sec
		and is_equal_approx(timeline._x_to_time(wheel.position.x), 20.0), "Timeline zoom preserves the hovered time")
	wheel.shift_pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	var previous_view_start: float = timeline._view_start_sec
	timeline._change_view(wheel)
	_check(timeline._view_start_sec > previous_view_start, "Timeline can scroll to edit the rest of the song")
	level._editor_sel_track = 3
	level._editor_sel_idx = 0
	level._editor_sel_step = 1
	level._sync_editor_inspector()
	var turn: Dictionary = level._editor_turns[0]
	level._set_editor_step_time(0, 1, 100.0)
	_check(is_equal_approx(turn.step_nodes[1].time_sec, float(turn.step_nodes[2].time_sec) - Overlay.STEP_GAP_SEC), "Dragging past the next step clamps")
	level._prop_step_time.value = -100.0
	_check(is_equal_approx(turn.step_nodes[1].time_sec, float(turn.step_nodes[0].time_sec) + Overlay.STEP_GAP_SEC), "Numeric edit before the previous step clamps")
	var legacy := level._build_turns([{"start_sec": 0.0, "end_sec": 3.0, "steps": 3}], 120.0, 3.0)
	_check(legacy[0].step_nodes.size() == 3 and is_equal_approx(legacy[0].step_nodes[1].time_sec, 1.5), "Legacy three-step turns expand evenly")
	var cue_count: int = level._editor_cues.size()
	level._editor_playhead_sec = 1.125
	level._insert_background_cue("bg_hide")
	_check(not level._background_visible and level._editor_cues.size() == cue_count + 1, "Editor inserts a hide at the playhead")
	await _capture("timeline")
	level._on_editor_delete_selected()
	level._preview_stage_at_playhead(1.125)
	_check(level._background_visible and level._editor_cues.size() == cue_count, "Editor deletes the selected background event")
	level._editor_playhead_sec = 1.5
	level._insert_background_cue("bg_show")
	level._prop_cue_time.value = 1.625
	_check(is_equal_approx(level._editor_cues.back().time_sec, 1.625), "The background node time can be edited precisely")

	var progress_path := "user://level_progress.json"
	var sentinel := FileAccess.open(progress_path, FileAccess.WRITE)
	sentinel.store_string("{\"story_round\":3}")
	sentinel.close()
	var progress_before := FileAccess.get_file_as_bytes(progress_path) if FileAccess.file_exists(progress_path) else PackedByteArray()
	var had_progress := FileAccess.file_exists(progress_path)
	level._on_editor_save()
	var saved := Loader.load_slot(3, false)
	_check(saved.ok and saved.source_path == "user://charts/slot_3.json", "Editor saves and loads slot 3 in the charts directory")
	if saved.ok:
		_check(saved.data.timeline_cues.size() == cue_count + 1 and is_equal_approx(saved.data.home_turns[0].step_nodes[1].time_sec, turn.step_nodes[1].time_sec), "Saved steps and background nodes round-trip")
	_check(had_progress == FileAccess.file_exists(progress_path) and progress_before == (FileAccess.get_file_as_bytes(progress_path) if had_progress else PackedByteArray()), "Chart saving never touches game progress")

	level.close_timeline_editor()
	level._audio_clock.advance_for_test(level._total_duration_sec)
	await process_frame
	await process_frame
	_check(is_equal_approx(level._session_progress, 1.0) and is_equal_approx(level._phone_dialogue._timed_cue_strength, 1.0), "Phone bubble reaches green at song end")
	level._phone_dialogue.advance()
	await _capture("phone-end")
	level.stop_session()
	level.queue_free()
	await process_frame

	var room_scene := load("res://scenes/duty_room.tscn") as PackedScene
	var room: Node = room_scene.instantiate()
	root.add_child(room)
	await process_frame
	room._start_level3_home_minigame()
	var lights := room.get_node("AmbientLighting") as CanvasItem
	_check(room.home_minigame.visible and room.carriage.visible and lights.visible and room.post.visible,
		"Level 3 preserves the carriage, lights and right post")
	await _capture("room-overlay")
	room.home_minigame.stop_session()
	_check(room.carriage.visible, "Exiting the Level 3 stage restores the normal duty room")
	room.queue_free()
	await process_frame
	print("LEVEL3_VERIFY ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)


func _verify_real_playback() -> void:
	root.content_scale_size = Vector2i(1040, 720)
	root.size = Vector2i(1040, 720)
	var level := Overlay.new()
	root.add_child(level)
	var chart := Loader.load_from_file("res://data/level3_chart.json")
	if not chart.ok:
		quit(1)
		return
	var result: Dictionary = {}
	level.session_finished.connect(func(data: Dictionary) -> void: result.merge(data))
	level.start_session(Loader.to_dict(chart.data), null, true)
	var begin := Time.get_ticks_msec()
	var full_length_ms := roundi(level._total_duration_sec * 1000.0)
	var saw_hidden := false
	var saw_restored := false
	var saw_green := false
	while result.is_empty() and Time.get_ticks_msec() - begin < full_length_ms + 10000:
		await process_frame
		if not level._background_visible:
			saw_hidden = true
		elif saw_hidden:
			saw_restored = true
		if level._waiting_final_dialogue:
			saw_green = is_equal_approx(level._phone_dialogue._timed_cue_strength, 1.0)
	_check(saw_hidden and saw_restored and saw_green, "Real playback reaches hide, show and green ending")
	_check(int(result.get("total_steps", 0)) == 18 and int(result.get("auto_filled_steps", 0)) == 18, "Natural playback reaches settlement after the full chart")
	_check(Time.get_ticks_msec() - begin >= full_length_ms, "No early settlement before the full song ends")
	print("LEVEL3_NATURAL ", "PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)


func _click_stage(at: Vector2) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	mouse.position = at
	root.push_input(mouse, true)
	mouse = mouse.duplicate()
	mouse.pressed = false
	root.push_input(mouse, true)


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var target := ProjectSettings.globalize_path("user://") + "level3-" + label + ".png"
	var image := root.get_texture().get_image()
	_check(image.save_png(target) == OK, "Capture " + label)

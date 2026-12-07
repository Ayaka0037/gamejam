extends SceneTree

const ChartDataScript := preload("res://scripts/data/chart_data.gd")
const ChartLoaderScript := preload("res://scripts/data/chart_loader.gd")
const JudgmentRulesScript := preload("res://scripts/core/judgment_rules.gd")
const ProgressStoreScript := preload("res://scripts/core/progress_store.gd")
const HomeTurnOverlayScript := preload("res://scripts/duty_room/home_turn_minigame_overlay.gd")

var _failures: PackedStringArray = PackedStringArray()


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("[V4_VERIFY][FAIL] " + msg)
	else:
		print("[V4_VERIFY][OK]   " + msg)


func _initialize() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	_test_grade_rules()
	_test_chart_modes_and_mirror_validation()
	_test_progress_and_multi_loop()
	await _test_level1_scene_and_editor_integration()
	await _test_duty_room_and_home_turns()
	_test_no_system_font_in_modified_scripts()

	if _failures.is_empty():
		print("[V4_VERIFY] ALL CHECKS PASSED")
		quit(0)
	else:
		push_error("[V4_VERIFY] FAILED COUNT: %d" % _failures.size())
		quit(1)


func _test_grade_rules() -> void:
	_check(JudgmentRulesScript.compute_grade(0, 0) == "A", "Grade(0 bad, 0 miss) == A")
	_check(JudgmentRulesScript.compute_grade(0, 12) == "A", "Grade(0 bad, >0 miss) == A (no C)")
	_check(JudgmentRulesScript.compute_grade(3, 0) == "B", "Grade(>0 bad, 0 miss) == B")
	_check(JudgmentRulesScript.compute_grade(2, 1) == "D", "Grade(>0 bad, >0 miss) == D")


func _test_chart_modes_and_mirror_validation() -> void:
	var chart: ChartData = ChartDataScript.new()
	chart.chart_mode = "drive"
	chart.duration_sec = 40.0

	# Odd mirror door count should fail
	var p1 := ChartDataScript.TrackPropData.new()
	p1.id = "m1"
	p1.time_sec = 5.0
	p1.prop_type = "mirror_split"
	p1.mirror_dir = "left"
	chart.track_props.append(p1)
	_check(not chart.validate_mirror_doors().is_empty(), "Odd mirror door count rejected")

	# Valid pair should pass
	var p2 := ChartDataScript.TrackPropData.new()
	p2.id = "m2"
	p2.time_sec = 10.0
	p2.prop_type = "mirror_return"
	p2.mirror_accept = "entity"
	chart.track_props.append(p2)
	_check(chart.validate_mirror_doors().is_empty(), "Valid mirror split->return pair accepted")

	# Bound events, dropoff nodes, home turns round-trip
	chart.bound_events.append({
		"id": "ev_1",
		"title": "Test Event",
		"trigger_time_sec": 3.0,
		"continue_remaining": true,
		"control_train": true,
		"end_return_mode": "continue",
		"chart_slot": 4,
	})
	chart.dropoff_nodes.append({
		"id": "drop_1",
		"passenger": "Passenger A",
		"station": "Station 1",
		"cue_beat": 4.0,
		"target_beat": 6.0,
		"direction": "right",
		"station_light": true,
	})
	chart.home_turns = [
		{"id": "t1", "time_sec": 4.0, "actor": "protagonist", "locked_end": false},
		{"id": "t2", "time_sec": 8.0, "actor": "protagonist", "locked_end": false},
	]
	chart.rebuild_home_turn_actors(16.0)
	_check(chart.home_turns.size() >= 2, "Home turns rebuilt with locked song end")
	_check(chart.home_turns[0].get("actor", "") == "protagonist", "Turn 0 is protagonist")
	_check(chart.home_turns[1].get("actor", "") == "player", "Turn 1 alternates to player")
	_check(bool(chart.home_turns[chart.home_turns.size() - 1].get("locked_end", false)), "Last turn locked to song end")

	var raw: Dictionary = ChartLoaderScript.to_dict(chart)
	var parsed = ChartLoaderScript.parse_dict(raw)
	_check(parsed.ok, "Extended chart round-trip parse_dict ok")
	if parsed.ok:
		_check(parsed.data.bound_events.size() == 1, "bound_events preserved on round-trip")
		_check(parsed.data.dropoff_nodes.size() == 1, "dropoff_nodes preserved on round-trip")
		_check(parsed.data.home_turns.size() == chart.home_turns.size(), "home_turns preserved on round-trip")


func _test_progress_and_multi_loop() -> void:
	var test_slot := 4
	var backup_path := ProgressStoreScript.path(test_slot)
	var had_backup := FileAccess.file_exists(backup_path)
	var backup_text := ""
	if had_backup:
		backup_text = FileAccess.get_file_as_string(backup_path)

	ProgressStoreScript.remember(test_slot)
	var clean := ProgressStoreScript.default_progress()
	ProgressStoreScript.save_progress(clean, test_slot)

	var p1 := ProgressStoreScript.complete_chapter(1, 500, {"slot": test_slot})
	_check(int(p1.get("unlocked", 1)) >= 2, "Chapter 1 completion unlocks chapter 2")
	_check(bool(p1.get("first_intro_seen", false)), "Chapter 1 completion sets first_intro_seen")

	var p3 := ProgressStoreScript.complete_chapter(3, 0, {"slot": test_slot})
	_check(int(p3.get("unlocked", 1)) >= 4, "Chapter 3 completion unlocks chapter 4 without train result")
	_check(not bool(p3.get("pending_return_home", false)), "Chapter 3 does not force pending_return_home")

	# Replaying chapter 1 must not downgrade unlocked chapter
	var p1_replay := ProgressStoreScript.complete_chapter(1, 100, {"slot": test_slot})
	_check(int(p1_replay.get("unlocked", 1)) >= 4, "Replaying chapter 1 does not overwrite unlocked chapter")

	var looped := ProgressStoreScript.start_next_loop(test_slot)
	_check(int(looped.get("loop_count", 0)) == 1, "start_next_loop increments loop_count")
	_check(ProgressStoreScript.is_multi_loop(test_slot), "is_multi_loop true after start_next_loop")

	# Restore slot 4
	if had_backup:
		var f := FileAccess.open(backup_path, FileAccess.WRITE)
		if f != null:
			f.store_string(backup_text)
			f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(backup_path))


func _test_level1_scene_and_editor_integration() -> void:
	var packed: PackedScene = load("res://scenes/level1_main.tscn")
	_check(packed != null, "level1_main.tscn loads cleanly")
	if packed == null:
		return
	var ctrl := packed.instantiate()
	root.add_child(ctrl)
	await process_frame
	await process_frame

	_check(ctrl.get("_tutorial_overlay") != null, "Level1Controller instantiates TutorialGuideOverlay")
	_check(ctrl.get("_event_director") != null, "Level1Controller instantiates LevelEventDirector")
	_check(ctrl.get("chart_editor") != null, "Level1Controller instantiates ChartEditorOverlay")

	# Open editor and verify mode switching + active slot sync
	var editor = ctrl.get("chart_editor")
	if editor != null:
		_check(editor.has_method("set_active_slot"), "ChartEditorOverlay exposes set_active_slot")
		editor.set_active_slot(2)
		_check(editor.get_active_slot() == 2, "ChartEditorOverlay active slot syncs to 2")

	# Verify world stage proxy methods exist and run cleanly
	var stage = ctrl.get("world_view")
	_check(stage != null, "Level1Controller has world_view")
	if stage != null:
		_check(stage.has_method("sync_mirror_state"), "WorldStageView exposes sync_mirror_state")
		_check(stage.has_method("trigger_cat_flee"), "WorldStageView exposes trigger_cat_flee")
		_check(stage.has_method("trigger_weed_shatter"), "WorldStageView exposes trigger_weed_shatter")
		_check(stage.has_method("add_rose_stain"), "WorldStageView exposes add_rose_stain")
		_check(stage.has_method("set_monorail_mode"), "WorldStageView exposes set_monorail_mode")
		stage.add_rose_stain(0)
		stage.add_rose_stain(2)
		stage.clear_rose_stains()

	ctrl.queue_free()
	await process_frame


func _test_duty_room_and_home_turns() -> void:
	var packed: PackedScene = load("res://scenes/duty_room.tscn")
	_check(packed != null, "duty_room.tscn loads cleanly")
	if packed != null:
		var room := packed.instantiate()
		root.add_child(room)
		await process_frame
		await process_frame
		_check(is_instance_valid(room), "duty_room.tscn instantiates and runs _ready without error")
		room.queue_free()
		await process_frame

	# HomeTurnMinigameOverlay direct check
	var overlay = HomeTurnOverlayScript.new()
	root.add_child(overlay)
	await process_frame
	var finished_flag := [false]
	overlay.session_finished.connect(func(_res: Dictionary) -> void:
		finished_flag[0] = true
	)
	overlay.start_session({
		"bpm": 120.0,
		"duration_sec": 2.0,
		"home_turns": [
			{"id": "h1", "time_sec": 0.0, "actor": "protagonist", "locked_end": false},
			{"id": "h2", "time_sec": 1.0, "actor": "player", "locked_end": false},
			{"id": "h3", "time_sec": 2.0, "actor": "protagonist", "locked_end": true},
		],
	})
	_check(overlay.visible, "HomeTurnMinigameOverlay visible on start_session")
	overlay.queue_free()
	await process_frame


func _test_no_system_font_in_modified_scripts() -> void:
	var paths := [
		"res://scripts/level1/orbit_rail_stage.gd",
		"res://scripts/level1/world_stage_view.gd",
		"res://scripts/level1/rail_top_view.gd",
		"res://scripts/level1/tutorial_guide_overlay.gd",
		"res://scripts/level1/level_event_director.gd",
		"res://scripts/level1/chart_editor_overlay.gd",
		"res://scripts/level1/rail_authoring_panel.gd",
		"res://scripts/level1/level1_controller.gd",
		"res://scripts/duty_room/duty_room_controller.gd",
		"res://scripts/duty_room/home_turn_minigame_overlay.gd",
	]
	for p in paths:
		var txt := FileAccess.get_file_as_string(p)
		_check(not txt.contains("SystemFont.new") and not txt.contains(": SystemFont"), "No SystemFont usage in " + p)

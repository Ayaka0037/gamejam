extends Node

## 按谱面槽（1~4）驱动的事件与结局导演
## 严格隔离约束（V2.0 策划红线）：
##   1. 所有关卡事件严格按谱面槽（chart_slot: 1~4）匹配，绝不用剧情档编号代替。
##   2. 第四关专属演出与结局分歧仅允许在第 4 谱面槽（chart_slot == 4）触发。
##   3. 道具持有状态从当前剧情存档（ProgressStore）读取，不写入谱面；预览模式绝不推进主线。

signal intro_and_tutorial_requested()
signal event_triggered(level_slot: int, event_id: String, payload: Dictionary)
signal event_control_changed(controls: Dictionary)
signal mini_story_requested(event_data: Dictionary)
signal event_finished(event_id: String, continue_remaining: bool, end_return_mode: String)
signal ending_requested(ending_id: String, context: Dictionary)

const Progress = preload("res://scripts/core/progress_store.gd")

const LEVEL1_CHART_SLOT: int = 1
const LEVEL4_EXCLUSIVE_CHART_SLOT: int = 4

const ENDING_NORMAL_STOP := "normal_stop"
const ENDING_CONTROL := "control"
const ENDING_ESCAPE := "escape"

const RETURN_MODE_LOOP_NEXT := "loop_next"
const RETURN_MODE_LEVEL4_PRE_DEPARTURE := "level4_pre_departure"
const RETURN_MODE_DUTY_ROOM := "duty_room"

var _active_chart_slot: int = 1
var _triggers: Array[Dictionary] = []
var _fired_ids: Dictionary = {}

var _is_first_clear_done: bool = false
var _is_preview: bool = false
var _is_multi_loop: bool = false
var _level4_params: Dictionary = {}
var _intro_requested_this_run: bool = false

var _active_event: Dictionary = {}
var _active_event_remaining_sec: float = 0.0


func configure_for_run(chart_slot: int, bound_events: Array = [], options: Dictionary = {}) -> void:
	_active_chart_slot = clampi(chart_slot, 1, 4)
	_fired_ids.clear()
	_triggers.clear()
	_active_event.clear()
	_active_event_remaining_sec = 0.0
	_intro_requested_this_run = false

	_is_first_clear_done = bool(options.get("is_first_clear_done", false))
	_is_preview = bool(options.get("is_preview", false))
	_is_multi_loop = bool(options.get("is_multi_loop", false))
	var raw_l4: Variant = options.get("level4_params", {})
	_level4_params = (raw_l4 as Dictionary).duplicate(true) if raw_l4 is Dictionary else {}

	var idx := 0
	for item: Variant in bound_events:
		idx += 1
		if item is Dictionary:
			_triggers.append(_normalize_event(item as Dictionary, idx))

	if should_trigger_intro_tutorial():
		_intro_requested_this_run = true
		intro_and_tutorial_requested.emit()


func should_trigger_intro_tutorial() -> bool:
	return (
		_active_chart_slot == LEVEL1_CHART_SLOT
		and not _is_first_clear_done
		and not _is_multi_loop
		and not _is_preview
		and not _intro_requested_this_run
	)


func get_active_chart_slot() -> int:
	return _active_chart_slot


func is_preview_run() -> bool:
	return _is_preview


func is_multi_loop_run() -> bool:
	return _is_multi_loop


func has_active_event() -> bool:
	return not _active_event.is_empty()


func get_active_event() -> Dictionary:
	return _active_event.duplicate(true)


static func can_trigger_level4_event(chart_slot: int) -> bool:
	## 硬约束：仅第 4 谱面槽允许触发第 4 关专属演出（与剧情存档槽号无关）。
	return chart_slot == LEVEL4_EXCLUSIVE_CHART_SLOT


func is_event_allowed_in_current_chart(trig: Dictionary) -> bool:
	var required_slot := int(trig.get("chart_slot", 0))
	if required_slot == LEVEL4_EXCLUSIVE_CHART_SLOT:
		return can_trigger_level4_event(_active_chart_slot)
	if required_slot > 0:
		return _active_chart_slot == required_slot
	return true


func evaluate(song_time_sec: float, replay_allowed: bool = false, start_time_sec: float = 0.0) -> Array[Dictionary]:
	var fired: Array[Dictionary] = []
	for trig: Dictionary in _triggers:
		var eid := str(trig.get("id", ""))
		if eid.is_empty():
			continue
		if not is_event_allowed_in_current_chart(trig):
			continue
		if _fired_ids.has(eid) and not replay_allowed:
			continue
		if _should_skip_by_run_options(trig):
			continue
		var trigger_time := float(trig.get("trigger_time_sec", INF))
		if trigger_time >= start_time_sec and song_time_sec >= trigger_time:
			_fired_ids[eid] = true
			fired.append(trig)
			_dispatch_event(trig)
	return fired


func tick(delta: float) -> void:
	if _active_event.is_empty():
		return
	var wait_click := bool(_active_event.get("wait_click", false))
	var is_mini := _is_mini_story_event(_active_event)
	if wait_click or is_mini:
		return
	if _active_event_remaining_sec > 0.0:
		_active_event_remaining_sec = maxf(0.0, _active_event_remaining_sec - delta)
		if _active_event_remaining_sec <= 0.0:
			complete_active_event()


func complete_active_event() -> void:
	if _active_event.is_empty():
		return
	var finished_ev := _active_event.duplicate(true)
	_active_event.clear()
	_active_event_remaining_sec = 0.0

	var eid := str(finished_ev.get("id", ""))
	var continue_remaining := bool(finished_ev.get("continue_remaining", true))
	var end_return_mode := str(finished_ev.get("end_return_mode", ""))
	var was_mini_story := _is_mini_story_event(finished_ev)

	var restore_controls := {
		"event_id": eid,
		"chart_slot": _active_chart_slot,
		"phase": "complete",
		"control_train": "resume" if continue_remaining else "stop",
		"control_music": "resume" if continue_remaining else "stop",
		"control_chart": "resume" if continue_remaining else "stop",
		"control_input": "unlock" if continue_remaining else "lock",
		"wait_click": false,
		"continue_remaining": continue_remaining,
		"end_return_mode": end_return_mode,
		"asset": str(finished_ev.get("asset", "")),
		"target": str(finished_ev.get("target", "")),
		"action": str(finished_ev.get("action", "")),
		"duration_sec": 0.0,
		"clear_condition": finished_ev.get("clear_condition", ""),
		"black_screen_transition": was_mini_story,
	}
	event_control_changed.emit(restore_controls)
	event_finished.emit(eid, continue_remaining, end_return_mode)


func resolve_level4_ending(run_result: Dictionary = {}) -> Dictionary:
	## 仅当第 4 谱面槽允许触发结局分歧时才解析结局；否则返回空字典。
	if not can_trigger_level4_event(_active_chart_slot):
		return {}

	var merged_params := _level4_params.duplicate(true)
	var extra_params: Variant = run_result.get("level4_params", null)
	if extra_params is Dictionary:
		for k: Variant in (extra_params as Dictionary).keys():
			merged_params[k] = (extra_params as Dictionary)[k]

	var used_trio_rescue := bool(run_result.get("used_trio_rescue", merged_params.get("used_trio_rescue", false)))
	var has_trio := (
		used_trio_rescue
		or bool(run_result.get("has_trio", merged_params.get("has_trio", false)))
		or Progress.has_all_trio_items()
	)
	var player_chose_step_out := bool(
		run_result.get("player_chose_step_out", merged_params.get("player_chose_step_out", false))
	)
	var crashed := bool(run_result.get("crashed", run_result.get("failed", false)))
	var reached_destination := bool(run_result.get("reached_destination", not crashed))

	var ending_id := ENDING_NORMAL_STOP
	var return_mode := RETURN_MODE_LEVEL4_PRE_DEPARTURE

	if crashed or not reached_destination:
		ending_id = ENDING_NORMAL_STOP
		return_mode = RETURN_MODE_LEVEL4_PRE_DEPARTURE
	elif has_trio:
		if player_chose_step_out:
			ending_id = ENDING_ESCAPE
			var enter_loop := bool(run_result.get("enter_multi_loop", merged_params.get("enter_multi_loop", true)))
			return_mode = RETURN_MODE_LOOP_NEXT if enter_loop else RETURN_MODE_LEVEL4_PRE_DEPARTURE
		else:
			ending_id = ENDING_CONTROL
			var enter_loop := bool(run_result.get("enter_multi_loop", merged_params.get("enter_multi_loop", false)))
			return_mode = RETURN_MODE_LOOP_NEXT if enter_loop else RETURN_MODE_LEVEL4_PRE_DEPARTURE
	else:
		ending_id = ENDING_NORMAL_STOP
		var enter_loop := bool(run_result.get("enter_multi_loop", merged_params.get("enter_multi_loop", false)))
		return_mode = RETURN_MODE_LOOP_NEXT if enter_loop else RETURN_MODE_LEVEL4_PRE_DEPARTURE

	var explicit_return := str(run_result.get("end_return_mode", "")).strip_edges()
	if not explicit_return.is_empty():
		return_mode = explicit_return

	var recorded := false
	if not _is_preview:
		Progress.record_ending(ending_id)
		recorded = true

	var loop_next := return_mode == RETURN_MODE_LOOP_NEXT
	var context := {
		"chart_slot": _active_chart_slot,
		"story_slot": Progress.recent(),
		"ending_id": ending_id,
		"return_mode": return_mode,
		"loop_next": loop_next,
		"next_chart_slot": LEVEL1_CHART_SLOT if loop_next else LEVEL4_EXCLUSIVE_CHART_SLOT,
		"skip_dialogue": loop_next,
		"has_trio": has_trio,
		"used_trio_rescue": used_trio_rescue,
		"player_chose_step_out": player_chose_step_out,
		"reached_destination": reached_destination,
		"crashed": crashed,
		"is_preview": _is_preview,
		"is_multi_loop": _is_multi_loop,
		"recorded": recorded,
		"level4_params": merged_params,
		"run_result": run_result.duplicate(true),
	}
	ending_requested.emit(ending_id, context)
	return context


func reset_run() -> void:
	_fired_ids.clear()
	_active_event.clear()
	_active_event_remaining_sec = 0.0
	_intro_requested_this_run = false


func _normalize_event(raw: Dictionary, index: int) -> Dictionary:
	var ev := raw.duplicate(true)
	var eid := str(ev.get("id", "")).strip_edges()
	if eid.is_empty():
		eid = "bound_event_%d_%d" % [_active_chart_slot, index]
	ev["id"] = eid

	if not ev.has("chart_slot"):
		ev["chart_slot"] = _active_chart_slot
	else:
		ev["chart_slot"] = clampi(int(ev.get("chart_slot", _active_chart_slot)), 0, 4)

	if not ev.has("trigger_time_sec"):
		if ev.has("time_sec"):
			ev["trigger_time_sec"] = float(ev.get("time_sec", INF))
		elif ev.has("time"):
			ev["trigger_time_sec"] = float(ev.get("time", INF))
		else:
			ev["trigger_time_sec"] = INF
	else:
		ev["trigger_time_sec"] = float(ev.get("trigger_time_sec", INF))

	ev["control_train"] = ev.get("control_train", "keep")
	ev["control_music"] = ev.get("control_music", "keep")
	ev["control_chart"] = ev.get("control_chart", "keep")
	ev["control_input"] = ev.get("control_input", "keep")
	ev["wait_click"] = bool(ev.get("wait_click", false))
	ev["continue_remaining"] = bool(ev.get("continue_remaining", true))
	ev["end_return_mode"] = str(ev.get("end_return_mode", ""))
	ev["asset"] = str(ev.get("asset", ""))
	ev["target"] = str(ev.get("target", ""))
	ev["action"] = str(ev.get("action", ""))
	ev["duration_sec"] = maxf(0.0, float(ev.get("duration_sec", 0.0)))
	ev["clear_condition"] = ev.get("clear_condition", "")
	return ev


func _should_skip_by_run_options(trig: Dictionary) -> bool:
	if _is_first_clear_done and (bool(trig.get("first_clear_only", false)) or bool(trig.get("first_time_only", false))):
		return true
	if _is_multi_loop and not bool(trig.get("force_in_multi_loop", false)):
		var act := str(trig.get("action", "")).strip_edges().to_lower()
		var ev_type := str(trig.get("type", "")).strip_edges().to_lower()
		if (
			bool(trig.get("is_dialogue", false))
			or bool(trig.get("skip_in_multi_loop", false))
			or act == "dialogue"
			or act == "mini_story"
			or ev_type == "dialogue"
			or ev_type == "mini_story"
		):
			return true
	return false


func _is_mini_story_event(trig: Dictionary) -> bool:
	if not can_trigger_level4_event(_active_chart_slot):
		return false
	var act := str(trig.get("action", "")).strip_edges().to_lower()
	var ev_type := str(trig.get("type", "")).strip_edges().to_lower()
	return bool(trig.get("is_mini_story", false)) or act == "mini_story" or ev_type == "mini_story"


func _dispatch_event(trig: Dictionary) -> void:
	var eid := str(trig.get("id", ""))
	var is_mini := _is_mini_story_event(trig)
	var controls := {
		"event_id": eid,
		"chart_slot": _active_chart_slot,
		"phase": "start",
		"control_train": "pause" if is_mini and str(trig.get("control_train", "keep")) == "keep" else trig.get("control_train", "keep"),
		"control_music": "pause" if is_mini and str(trig.get("control_music", "keep")) == "keep" else trig.get("control_music", "keep"),
		"control_chart": "pause" if is_mini and str(trig.get("control_chart", "keep")) == "keep" else trig.get("control_chart", "keep"),
		"control_input": "lock" if is_mini and str(trig.get("control_input", "keep")) == "keep" else trig.get("control_input", "keep"),
		"wait_click": bool(trig.get("wait_click", false)) or is_mini,
		"continue_remaining": bool(trig.get("continue_remaining", true)),
		"end_return_mode": str(trig.get("end_return_mode", "")),
		"asset": str(trig.get("asset", "")),
		"target": str(trig.get("target", "")),
		"action": str(trig.get("action", "")),
		"duration_sec": float(trig.get("duration_sec", 0.0)),
		"clear_condition": trig.get("clear_condition", ""),
		"black_screen_transition": is_mini,
	}

	event_control_changed.emit(controls)
	event_triggered.emit(_active_chart_slot, eid, trig)

	if is_mini:
		_active_event = trig.duplicate(true)
		_active_event_remaining_sec = 0.0
		var mini_payload := trig.duplicate(true)
		mini_payload["black_screen_transition"] = true
		mini_payload["controls"] = controls
		mini_story_requested.emit(mini_payload)
		return

	var wait_click := bool(trig.get("wait_click", false))
	var dur := float(trig.get("duration_sec", 0.0))
	if wait_click or dur > 0.0:
		_active_event = trig.duplicate(true)
		_active_event_remaining_sec = dur
	else:
		event_finished.emit(eid, bool(trig.get("continue_remaining", true)), str(trig.get("end_return_mode", "")))

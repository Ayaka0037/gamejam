extends Node

## 阶段 15：第 2–4 关特殊演出触发器与结局路由框架
## 严格隔离约束（V2.0 策划红线）：
##   1. 第四关专属演出只允许在第 4 个谱面槽（chart_slot == 4）触发，绝不因第 4 份剧情存档误触。
##   2. 道具持有状态从当前剧情存档（ProgressStore）读取，不写入谱面。
##   3. 未确认正式分镜/文案前仅提供可预览与可绑定的标准结构，不写死未批准台词。

signal event_triggered(level_slot: int, event_id: String, payload: Dictionary)
signal ending_requested(ending_id: String, context: Dictionary)

const Progress = preload("res://scripts/core/progress_store.gd")

const LEVEL4_EXCLUSIVE_CHART_SLOT: int = 4
const ENDING_NORMAL_STOP := "normal_stop"
const ENDING_CONTROL := "control"
const ENDING_ESCAPE := "escape"

var _active_chart_slot: int = 1
var _triggers: Array[Dictionary] = []
var _fired_ids: Dictionary = {}


func configure_for_run(chart_slot: int, custom_triggers: Array[Dictionary] = []) -> void:
	_active_chart_slot = clampi(chart_slot, 1, 4)
	_fired_ids.clear()
	_triggers.clear()
	for trig: Dictionary in custom_triggers:
		_triggers.append(trig.duplicate(true))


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


func evaluate(song_time_sec: float, replay_allowed: bool = false) -> Array[Dictionary]:
	var fired: Array[Dictionary] = []
	for trig: Dictionary in _triggers:
		var eid := str(trig.get("id", ""))
		if eid.is_empty():
			continue
		if not is_event_allowed_in_current_chart(trig):
			continue
		if _fired_ids.has(eid) and not replay_allowed:
			continue
		var trigger_time := float(trig.get("trigger_time_sec", INF))
		if song_time_sec >= trigger_time:
			_fired_ids[eid] = true
			fired.append(trig)
			event_triggered.emit(_active_chart_slot, eid, trig)
	return fired


func resolve_level4_ending(player_chose_step_out: bool, used_trio_rescue: bool) -> String:
	## 仅当第 4 谱面槽允许触发结局分歧时才解析结局；否则返回空串。
	if not can_trigger_level4_event(_active_chart_slot):
		return ""
	var ending_id := ENDING_NORMAL_STOP
	if used_trio_rescue or Progress.has_all_trio_items():
		ending_id = ENDING_ESCAPE if player_chose_step_out else ENDING_CONTROL
	Progress.record_ending(ending_id)
	ending_requested.emit(ending_id, {
		"chart_slot": _active_chart_slot,
		"story_slot": Progress.recent(),
		"player_chose_step_out": player_chose_step_out,
		"used_trio_rescue": used_trio_rescue,
	})
	return ending_id


func reset_run() -> void:
	_fired_ids.clear()

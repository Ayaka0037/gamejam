extends RefCounted

const STEP := 0.1
const LANE_WIDTH := 2.6
const MIN_LANE := -3
const MAX_LANE := 3
const LANE_COUNT := 7
const LANE_INDICES: Array[int] = [-3, -2, -1, 0, 1, 2, 3]
const LANE_NAMES: Array[String] = ["左3", "左2", "左1", "中", "右1", "右2", "右3"]
const GRASS_GAP_POSITIONS: Array[float] = [-3.5, -2.5, -1.5, -0.5, 0.5, 1.5, 2.5, 3.5]
const GRASS_GAP_LABELS: Array[String] = [
	"左3外 (-3.5)", "左3/左2 (-2.5)", "左2/左1 (-1.5)", "左1/中 (-0.5)",
	"中/右1 (+0.5)", "右1/右2 (+1.5)", "右2/右3 (+2.5)", "右3外 (+3.5)",
]
const SPEED := 8.0
const MIN_SPEED := 1.0
const MAX_SPEED := 32.0
const SLOT_BOUNDARY_EPSILON := 0.000000001
const DEFAULT_SLOT_ORDER: Array[int] = [1, 2, 3, 4]
const SHAPES := ["straight", "left", "right", "s_left", "s_right"]
const LABELS := ["直轨", "左弯", "右弯", "左绕行", "右绕行"]
const DEFAULT_VIEW := Vector3(0.0, 22.0, 52.0)

var sections: Array[Dictionary] = []
var map_authored := false
var speed_mps := SPEED
var route_authored := false
var route_start_lane := 0
var route_choices: Dictionary = {}
var events: Array[Dictionary] = []
var cameras: Array[Dictionary] = []
var hide_chart := false # Legacy import flag; converted to per-group puzzle on load.
var modes: Array[Dictionary] = []
var grass_ranges: Array[Dictionary] = []
var slots_per_beat := 1.0
var _route_cache: Dictionary = {}
var has_guide_hints := false


func from_dict(raw: Variant, warnings: Array[String] = [], duration: float = 0.0) -> bool:
	if not raw is Dictionary:
		return false
	for field: String in ["sections", "events", "cameras", "modes"]:
		var values: Variant = raw.get(field, [])
		if not values is Array:
			warnings.append("%s 应为数组，已跳过。" % field)
			continue
		for index in values.size():
			var entry: Variant = values[index]
			var item := _parse_entry(field, entry, duration) if entry is Dictionary else {}
			if item.is_empty():
				warnings.append("%s[%d] 无效，已跳过。" % [field, index])
				continue
			if item != entry:
				warnings.append("%s[%d] 已补齐缺省字段或调整越界值。" % [field, index])
			get(field).append(item)
	map_authored = raw.get("map_authored", not sections.is_empty()) == true
	speed_mps = clampf(_number(raw.get("speed_mps"), SPEED), MIN_SPEED, MAX_SPEED)
	route_authored = raw.get("route_authored", false) == true
	route_start_lane = int(clampf(_number(raw.get("route_start_lane"), 0), MIN_LANE, MAX_LANE))
	var choices: Variant = raw.get("route_choices", {})
	if choices is Dictionary:
		for key: Variant in choices:
			if key is String and choices[key] is String:
				route_choices[key] = choices[key]
			else:
				warnings.append("路线引用格式无效，已跳过。")
	else:
		warnings.append("路线引用应为对象，已跳过。")
	var raw_grass: Variant = raw.get("grass_ranges", [])
	if not raw_grass is Array:
		warnings.append("杂草范围应为数组，已跳过。")
		raw_grass = []
	grass_ranges.clear()
	for gr: Variant in raw_grass:
		if not gr is Dictionary:
			warnings.append("无效的杂草范围，已跳过。")
			continue
		var g_start := _number(gr.get("start"), NAN)
		var g_end := _number(gr.get("end"), NAN)
		if not is_finite(g_start) or not is_finite(g_end):
			warnings.append("无效的杂草范围时间，已跳过。")
			continue
		var lg := snap_grass_gap(_number(gr.get("left_gap"), -3.5))
		var rg := snap_grass_gap(_number(gr.get("right_gap"), 3.5))
		if rg < lg:
			var tmp := lg
			lg = rg
			rg = tmp
		var dens := clampf(_number(gr.get("density"), 1.0), 0.25, 2.5)
		var ref_lane := int(clampf(_number(gr.get("camera_ref_lane"), 0), MIN_LANE, MAX_LANE))
		grass_ranges.append({
			"start": float(g_start),
			"end": float(g_end),
			"left_gap": lg,
			"right_gap": rg,
			"density": dens,
			"camera_ref_lane": ref_lane,
		})
	hide_chart = raw.get("hide_chart", false) == true
	if hide_chart:
		for event: Dictionary in events:
			if not event.has("puzzle"):
				event.puzzle = true
	hide_chart = false
	slots_per_beat = clampf(_number(raw.get("slots_per_beat"), 1.0), 0.25, 8.0)
	sort()
	return true


static func _number(value: Variant, fallback: float) -> float:
	return float(value) if (value is int or value is float) and is_finite(float(value)) else fallback


static func _parse_entry(field: String, entry: Dictionary, duration: float) -> Dictionary:
	var item := entry.duplicate(true)
	var limit := duration if duration > 0.0 else INF
	match field:
		"sections":
			var start := _number(item.get("start"), -1)
			var end := _number(item.get("end"), -1)
			var from := _number(item.get("from"), 0)
			var to := _number(item.get("to"), from)
			if end <= 0 or maxf(0, start) >= end or start * STEP >= limit \
					or absf(from) > MAX_LANE or absf(to) > MAX_LANE:
				return {}
			var exact := minf(_number(item.get("exact_end"), end * STEP), limit)
			if exact <= maxf(0, start) * STEP:
				return {}
			item.start = int(maxf(0, start))
			item.end = ceili(minf(end, limit / STEP) - 0.000001)
			if item.has("exact_end") or exact < end * STEP:
				item.exact_end = exact if absf(exact - item.end * STEP) < STEP else item.end * STEP
			item.from = int(from)
			item.to = int(to)
			var default_shape := "left" if to < from else ("right" if to > from else "straight")
			var shape: Variant = item.get("shape", default_shape)
			if shape not in SHAPES or (shape == "straight" and from != to):
				return {}
			item.shape = shape
			if item.has("guide_lead_sec"):
				item.guide_lead_sec = _number(item.guide_lead_sec, -1)
		"events":
			for key: String in ["show_tick", "pick_tick", "break_tick"]:
				item[key] = int(_number(item.get(key), -1))
				if float(item[key]) * STEP > limit:
					item[key] = -1
			for key: String in ["show_lane", "pick_lane", "break_lane"]:
				if key != "show_lane" or item.has(key):
					item[key] = int(clampf(_number(item.get(key), 0), MIN_LANE, MAX_LANE))
			if item.has("cycle_sec"):
				item.cycle_sec = clampf(_number(item.cycle_sec, 2.0), 0.4, 60.0)
			if item.has("piece"):
				item.piece = int(clampf(_number(item.piece, 1), 1, 4))
			if item.has("start_slot"):
				item.start_slot = int(clampf(_number(item.start_slot, 1), 1, 4))
			if item.has("puzzle"):
				item.puzzle = item.puzzle == true
		"cameras":
			for key: String in ["time", "yaw", "pitch", "fov"]:
				item[key] = _number(item.get(key), NAN)
				if not is_finite(item[key]):
					return {}
			item.time = clampf(item.time, 0, limit)
			item.pitch = clampf(item.pitch, -85, 85)
			item.fov = clampf(item.fov, 15, 100)
			for axis: String in ["pan_x", "pan_y"]:
				if item.has(axis):
					item[axis] = _number(item[axis], 0)
			if item.has("curves") and not item.curves is Dictionary:
				item.erase("curves")
			var curves: Dictionary = item.get("curves", {})
			for channel: Variant in curves.keys():
				if not curves[channel] is Dictionary:
					curves.erase(channel)
					continue
				for handle: String in ["x1", "y1", "x2", "y2"]:
					if curves[channel].has(handle):
						curves[channel][handle] = _number(curves[channel][handle], 0)
			if item.has("sprite_ops"):
				if not item.sprite_ops is Dictionary:
					item.erase("sprite_ops")
				else:
					var ops: Dictionary = item.sprite_ops
					if ops.has("visible"):
						ops.visible = int(clampf(_number(ops.visible, -1), -1, 1))
					if ops.has("offset"):
						var offset: Variant = ops.offset
						if not offset is Array or offset.size() != 2:
							ops.erase("offset")
						else:
							ops.offset = [_number(offset[0], 0), _number(offset[1], 0)]
		"modes":
			item.start = clampf(_number(item.get("start"), 0), 0, limit)
			item.end = minf(_number(item.get("end"), 0), limit)
			if item.end <= item.start or item.get("kind") not in ["free", "guided", "puzzle"]:
				return {}
	return item


func to_dict() -> Dictionary:
	return {
		"sections": sections.duplicate(true), "events": events.duplicate(true),
		"map_authored": map_authored, "route_authored": route_authored, "speed_mps": speed_mps,
		"route_start_lane": route_start_lane, "route_choices": route_choices.duplicate(),
		"cameras": cameras.duplicate(true), "modes": modes.duplicate(true),
		"grass_ranges": grass_ranges.duplicate(true), "slots_per_beat": slots_per_beat,
	}


func is_empty() -> bool:
	return not map_authored and not route_authored and sections.is_empty() and events.is_empty() and cameras.is_empty() and modes.is_empty() and grass_ranges.is_empty()


func sort() -> void:
	_route_cache.clear()
	has_guide_hints = sections.any(func(section: Dictionary) -> bool: return section.get("guide_hint") == true)
	modes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.start) < float(b.start))
	grass_ranges.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.start) < float(b.start))
	sections.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("start", 0)) != int(b.get("start", 0)):
			return int(a.get("start", 0)) < int(b.get("start", 0))
		return int(a.get("from", 0)) < int(b.get("from", 0)))
	events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("show_tick", 0)) < int(b.get("show_tick", 0)))
	cameras.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("time", 0)) < float(b.get("time", 0)))


static func section_id(section: Dictionary) -> String:
	if section.is_empty():
		return ""
	return "%d:%d:%d:%d:%s" % [int(section.start), int(section.end), int(section.from), int(section.to), str(section.shape)]


func section_at(tick: int, lane: int) -> Dictionary:
	for section: Dictionary in sections:
		if int(section.start) > tick:
			break
		if tick < int(section.end) and int(section.from) == lane:
			return section
	return {}


func outgoing(tick: int, lane: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for section: Dictionary in sections:
		if int(section.start) > tick:
			break
		if int(section.start) == tick and int(section.from) == lane:
			result.append(section)
	return result


func break_section(event: Dictionary) -> Dictionary:
	var tick := int(event.get("break_tick", -1))
	var lane := int(event.get("break_lane", 0))
	var id := str(event.get("break_section", ""))
	for section: Dictionary in outgoing(tick, lane):
		if id.is_empty() or id == section_id(section):
			return section
	return {}


func pick_section(event: Dictionary) -> Dictionary:
	var id := str(event.get("pick_section", ""))
	for section: Dictionary in outgoing(int(event.get("pick_tick", -1)), int(event.get("pick_lane", 0))):
		if not turn_direction(section).is_empty() and (id.is_empty() or section_id(section) == id):
			return section
	return {}


func mode_at(time: float) -> String:
	for interval: Dictionary in modes:
		if time >= float(interval.start) and time < float(interval.end):
			return str(interval.kind)
	return "guided"


func is_puzzle_at(time: float, event: Dictionary = {}) -> bool:
	if mode_at(time) == "puzzle":
		return true
	return event.get("puzzle", false) == true


static func is_decorative(section: Dictionary) -> bool:
	return section.get("decorative", false) == true


func valid_event(event: Dictionary) -> bool:
	for key: String in ["show_tick", "pick_tick", "break_tick", "pick_lane", "break_lane"]:
		if not event.has(key):
			return false
	var show := int(event.show_tick)
	var pick := int(event.pick_tick)
	var stop := int(event.break_tick)
	return 0 <= show and show < pick and pick < stop and not pick_section(event).is_empty() \
		and not break_section(event).is_empty() and not section_at(show, int(event.get("show_lane", event.pick_lane))).is_empty()


func active_events() -> Array[Dictionary]:
	var complete: Array[Dictionary] = []
	var previous_end := -1
	for event: Dictionary in events:
		if valid_event(event) and int(event.show_tick) >= previous_end:
			complete.append(event)
			previous_end = int(event.break_tick)
	return complete


func show_event(time: float) -> Dictionary:
	for event: Dictionary in active_events():
		if time + 0.000001 >= int(event.show_tick) * STEP and time + 0.000001 < int(event.break_tick) * STEP:
			return event
	return {}


func slot_step(beat: float, event := {}) -> float:
	if event.has("cycle_sec"):
		return clampf(float(event.cycle_sec),0.4,60.0)/4.0
	return maxf(0.000001, beat / slots_per_beat)


func slot_elapsed(event: Dictionary, time: float) -> float:
	return maxf(0.0, time - int(event.show_tick) * STEP)


func elapsed_slot_count(event: Dictionary, time: float, beat: float) -> int:
	var step := slot_step(beat, event)
	return maxi(0, floori(slot_elapsed(event, time) / step + SLOT_BOUNDARY_EPSILON))


func selection_slot_at_time(event: Dictionary, time: float, beat: float) -> int:
	var start_slot := resolved_event_start_slot(event)
	return 1 + posmod(start_slot - 1 + elapsed_slot_count(event, time, beat), 4)


func computed_event_slot(event: Dictionary, beat: float) -> int:
	return selection_slot_at_time(event, int(event.get("pick_tick", -1)) * STEP, beat)


func resolved_event_start_slot(event: Dictionary) -> int:
	if event.has("start_slot"):
		return int(clampf(float(event.get("start_slot", 1)), 1, 4))
	# Legacy sheets had no phase field; their pointer always began on physical slot 1.
	return 1


func start_slot_for_target(event: Dictionary, target_piece: int, beat: float) -> int:
	var elapsed := elapsed_slot_count(event, int(event.get("pick_tick", -1)) * STEP, beat)
	return 1 + posmod(clampi(target_piece, 1, 4) - 1 - elapsed, 4)


func physical_slot_at_time(order: Array[int], event: Dictionary, time: float, beat: float) -> int:
	var elapsed := elapsed_slot_count(event, time, beat)
	if not event.has("start_slot"):
		# Legacy sheets advanced the pointer over physical slots from slot 1.
		return 1 + posmod(elapsed, 4)
	var piece := clampi(int(event.get("piece", 1)), 1, 4)
	var order_index := order.find(piece)
	if order_index < 0:
		order_index = piece - 1
	# Keep the pointer contiguous in screen positions while compensating its
	# persisted phase so it lands on the custom-order slot for this piece.
	var physical_start := resolved_event_start_slot(event) - 1 \
		+ order_index - (piece - 1)
	return 1 + posmod(physical_start + elapsed, 4)


func resolved_event_slot(event: Dictionary, beat: float = 0.5) -> int:
	if not event.has("start_slot"):
		return clampi(int(event.get("piece", 1)), 1, 4)
	return computed_event_slot(event, beat)


func candidates(event: Dictionary, beat: float = 0.5, order: Array[int] = DEFAULT_SLOT_ORDER) -> Array:
	var section := break_section(event)
	var shape := str(section.get("shape", "straight"))
	var pieces: Array = []
	for option: String in SHAPES:
		if option != shape and pieces.size() < 3:
			pieces.append(option)
	pieces.insert(target_slot(order, event, beat) - 1, shape)
	return pieces


func target_slot(order: Array[int], event: Dictionary, beat: float = 0.5) -> int:
	if not event.has("start_slot"):
		var piece := clampi(int(event.get("piece", 1)), 1, 4)
		var order_index := order.find(piece)
		return order_index + 1 if order_index >= 0 else piece
	return physical_slot_at_time(order, event, int(event.get("pick_tick", -1)) * STEP, beat)


func hit_intervals(
	event: Dictionary,
	beat: float,
	window: float,
	slot: int,
	order: Array[int] = DEFAULT_SLOT_ORDER
) -> Array[Vector2]:
	var centre := int(event.pick_tick) * STEP
	var show_time := int(event.show_tick) * STEP
	var end := minf(centre + window, int(event.break_tick) * STEP)
	var step := slot_step(beat,event)
	var intervals: Array[Vector2] = []
	var first := maxi(0, floori((centre - window - show_time) / step))
	for index in range(first, ceili((end - show_time) / step)):
		var interval_time := show_time + index * step
		if physical_slot_at_time(order, event, interval_time, beat) != slot:
			continue
		var start := maxf(centre - window, interval_time)
		var stop := minf(end, interval_time + step)
		if stop > start:
			intervals.append(Vector2(start, stop))
	return intervals


func validation(duration: float) -> PackedStringArray:
	var issues := PackedStringArray()
	var previous_mode_end := 0.0
	for interval: Dictionary in modes:
		if float(interval.start) < previous_mode_end or float(interval.end) <= float(interval.start) or float(interval.end) > duration + 0.001:
			issues.append("段落时间重叠、为空或超出歌曲范围。")
		previous_mode_end = float(interval.end)
	for index in sections.size():
		var section := sections[index]
		for key: String in ["start", "end", "from", "to", "shape"]:
			if not section.has(key):
				issues.append("轨段 %d 缺少 %s" % [index + 1, key])
				return issues
		var start := int(section.start)
		var end := int(section.end)
		if start < 0 or start >= end or section_end(section) > duration + 0.001 or section_end(section) <= start * STEP or absf(section_end(section) - end * STEP) >= STEP + 0.000001 				or absi(int(section.from)) > MAX_LANE or absi(int(section.to)) > MAX_LANE or section.shape not in SHAPES:
			issues.append("轨段 %d 的时间、车道或轨形无效" % (index + 1))
			continue
		if start > 0 and section.get("entry", false) == false:
			var connected := false
			for previous: Dictionary in sections:
				if (int(previous.get("end", -1)) == start and int(previous.get("to", 9)) == int(section.from)) or (
					int(previous.get("start", -1)) < start and int(previous.get("end", -1)) > start
					and int(previous.get("from", 9)) == int(section.from) and previous.get("shape") == "straight"):
					connected = true
					break
			if not connected:
				issues.append("%.1f 秒的轨段没有接上的入口" % (start * STEP))
		for earlier: int in index:
			var previous := sections[earlier]
			if int(previous.get("from", 9)) == int(section.from) and int(previous.get("end", -1)) > start:
				if int(previous.get("start", -1)) != start or previous.get("shape") == section.shape:
					issues.append("%.1f 秒同一车道的轨段重叠" % (start * STEP))
					break

	var previous_break := -1
	for index in events.size():
		var event := events[index]
		for key: String in ["show_tick", "pick_tick", "break_tick", "pick_lane", "break_lane"]:
			if not event.has(key):
				issues.append("选轨组 %d 缺少 %s" % [index + 1, key])
				return issues
		var show_tick := int(event.show_tick)
		var pick_tick := int(event.pick_tick)
		var break_tick := int(event.break_tick)
		if show_tick < previous_break or show_tick >= pick_tick or pick_tick >= break_tick:
			issues.append("选轨组 %d 的三点顺序有误或与前一组重叠" % (index + 1))
		previous_break = break_tick
		var pick := pick_section(event)
		if pick.is_empty() or int(pick.start) != pick_tick or turn_direction(pick).is_empty():
			issues.append("选轨组 %d 的选点必须放在左／右拐点起点" % (index + 1))
		var gap := break_section(event)
		if gap.is_empty() or int(gap.start) != break_tick:
			issues.append("选轨组 %d 的断点必须是要补上的轨段起点" % (index + 1))
		if section_at(show_tick, int(event.get("show_lane", event.pick_lane))).is_empty():
			issues.append("选轨组 %d 的四蓝出现点必须在轨道上" % (index + 1))

	var previous_time := -1.0
	for key: Dictionary in cameras:
		var time := float(key.get("time", -1.0))
		var pitch := float(key.get("pitch", 99.0))
		var fov := float(key.get("fov", 0.0))
		if not key.has("yaw") or not is_finite(float(key.get("yaw", INF))) or time < 0.0 or time > duration or time <= previous_time or absf(pitch) > 85.0 or fov < 15.0 or fov > 100.0:
			issues.append("摄像机关键帧的时间、俯仰角或视野角无效")
			break
		previous_time = time
	if not issues.is_empty():
		return issues
	if route_authored:
		for junction: String in route_choices:
			if not sections.any(func(section: Dictionary) -> bool: return section_id(section) == route_choices[junction]):
				issues.append("路线引用的轨段已删除，请重新选择该岔口。")
		var cursor := 0
		for entry: Dictionary in route_path(route_choices):
			var section: Dictionary = entry.section
			var tick := int(entry.at)
			var key := junction_id(tick, int(section.from))
			if tick > cursor:
				issues.append("%.1f 秒的路线有断轨，运行时将在当前车道继续。" % (cursor * STEP))
			if outgoing(tick, int(section.from)).size() > 1 and not route_choices.has(key):
				issues.append("%.1f 秒的岔口未指定走向，运行时将沿可用轨道继续。" % (tick * STEP))
			cursor = int(section.end)
		if cursor * STEP < duration - STEP:
			issues.append("所选路线未铺至曲尾，运行时将在当前车道继续。")
	var successful := {}
	for event: Dictionary in events:
		successful[int(event.break_tick)] = "hit"
	for event: Dictionary in events:
		var show_tick := int(event.show_tick)
		var pick_tick := int(event.pick_tick)
		var break_tick := int(event.break_tick)
		var show := section_at(show_tick, int(event.get("show_lane", event.pick_lane)))
		# 同一张地图可以为别的路线保存选轨组。
		if route_authored and route_section(pick_tick * STEP, successful) != pick_section(event):
			continue
		if route_section(show_tick * STEP, successful) != show 				or route_section(pick_tick * STEP, successful) != pick_section(event) 				or route_section(break_tick * STEP, successful) != break_section(event):
			issues.append("%.1f 秒的选轨组三点必须沿同一条可通行路线依次到达。" % (pick_tick * STEP))
	return issues


func make_single_track(duration: float, lane: int = 0) -> void:
	map_authored = true
	route_start_lane = lane
	sections.assign([{"start":0, "end":maxi(1, ceili(duration / STEP - 0.000001)),
		"exact_end":duration, "from":lane, "to":lane, "shape":"straight"}])
	sort()


static func section_end(section: Dictionary) -> float:
	return float(section.get("exact_end", int(section.end) * STEP))


func sections_with_straight_tail(duration: float) -> Array[Dictionary]:
	var route_end := 0.0
	for section: Dictionary in sections:
		if not is_decorative(section):
			route_end = maxf(route_end, section_end(section))
	if duration <= route_end:
		return sections
	var extended := sections.duplicate()
	for i in sections.size():
		var section := sections[i]
		if section.shape == "straight" and not is_decorative(section) and is_equal_approx(section_end(section), route_end):
			var tail := section.duplicate()
			tail.end = ceili(duration / STEP)
			tail.exact_end = duration
			extended[i] = tail
	return extended


func world_point(section: Dictionary, time: float) -> Vector3:
	return rail_point(section, time, speed_mps)


static func rail_point(section: Dictionary, time: float, speed: float = SPEED) -> Vector3:
	var start := int(section.start) * STEP
	var end := section_end(section)
	var u := clampf(inverse_lerp(start, end, time), 0.0, 1.0)
	var x := lerpf(float(section.from), float(section.to), smoothstep(0.0, 1.0, u)) * LANE_WIDTH
	var shape := str(section.shape)
	if int(section.from) == int(section.to) or shape.begins_with("s_"):
		var sign_x := -1.0 if shape.ends_with("left") else 1.0
		if shape != "straight":
			x += sign_x * (sin(PI * u) ** 2) * 0.65
			if shape.begins_with("s_"):
				x += sign_x * sin(TAU * u) * sin(PI * u) * 0.65
	return Vector3(x, 0.0, -time * speed)


func camera_pose(time: float) -> Vector3:
	if cameras.is_empty():
		return DEFAULT_VIEW
	var previous: Dictionary = cameras[0]
	for next: Dictionary in cameras:
		if float(next.time) > time:
			var end := float(next.time)
			var begin := float(previous.time)
			if end == begin:
				return _pose(previous)
			var u := clampf(inverse_lerp(begin, end, time), 0.0, 1.0)
			var a := _pose(previous)
			var b := _pose(next)
			return Vector3(
				lerpf(a.x, b.x, curve_value(previous, "yaw", u)),
				clampf(lerpf(a.y, b.y, curve_value(previous, "pitch", u)), -85.0, 85.0),
				clampf(lerpf(a.z, b.z, curve_value(previous, "fov", u)), 15.0, 100.0)
			)
		previous = next
	return _pose(previous)


func camera_pan(time: float) -> Vector2:
	if cameras.is_empty():
		return Vector2.ZERO
	var previous: Dictionary = cameras[0]
	for next: Dictionary in cameras:
		if float(next.time) > time:
			var a := Vector2(float(previous.get("pan_x", 0.0)), float(previous.get("pan_y", 0.0)))
			if next == previous:
				return a
			var u := clampf(inverse_lerp(float(previous.time), float(next.time), time), 0.0, 1.0)
			return Vector2(lerpf(a.x, float(next.get("pan_x", 0.0)), curve_value(previous, "pan_x", u)),
				lerpf(a.y, float(next.get("pan_y", 0.0)), curve_value(previous, "pan_y", u)))
		previous = next
	return Vector2(float(previous.get("pan_x", 0.0)), float(previous.get("pan_y", 0.0)))


func camera_sprite_state(time: float) -> Dictionary:
	var result := {
		"pose": "default",
		"visible": true,
		"offset": Vector2.ZERO,
	}
	if cameras.is_empty():
		return result
	var prev_offset := Vector2.ZERO
	var prev_time := -INF
	var next_key: Dictionary = {}
	for key: Dictionary in cameras:
		var kt := float(key.get("time", 0.0))
		if kt <= time + 0.000001:
			var ops: Dictionary = key.get("sprite_ops", {})
			if not ops.is_empty():
				var pose_val := str(ops.get("pose", ""))
				if not pose_val.is_empty():
					result.pose = pose_val
				var vis_val := int(ops.get("visible", -1))
				if vis_val == 0:
					result.visible = false
				elif vis_val == 1:
					result.visible = true
				var off_arr: Variant = ops.get("offset", null)
				if off_arr is Array and off_arr.size() == 2:
					prev_offset = Vector2(float(off_arr[0]), float(off_arr[1]))
					result.offset = prev_offset
			prev_time = kt
		else:
			next_key = key
			break
	if not next_key.is_empty() and prev_time > -INF:
		var next_ops: Dictionary = next_key.get("sprite_ops", {})
		if str(next_ops.get("transition", "instant")) == "smooth":
			var next_off_arr: Variant = next_ops.get("offset", null)
			if next_off_arr is Array and next_off_arr.size() == 2:
				var next_offset := Vector2(float(next_off_arr[0]), float(next_off_arr[1]))
				var next_time := float(next_key.get("time", prev_time))
				if next_time > prev_time:
					var u := clampf(inverse_lerp(prev_time, next_time, time), 0.0, 1.0)
					var eased := smoothstep(0.0, 1.0, u)
					result.offset = prev_offset.lerp(next_offset, eased)
	return result


static func _pose(key: Dictionary) -> Vector3:
	return Vector3(float(key.yaw), float(key.pitch), float(key.fov))


static func curve_value(key: Dictionary, channel: String, u: float) -> float:
	var curve: Dictionary = key.get("curves", {}).get(channel, {})
	match str(curve.get("mode", "smooth")):
		"hold":
			return 0.0 if u < 1.0 else 1.0
		"linear":
			return u
		"custom":
			var a: Vector2 = Vector2(float(curve.get("x1", 0.25)), float(curve.get("y1", 0.0)))
			var b: Vector2 = Vector2(float(curve.get("x2", 0.75)), float(curve.get("y2", 1.0)))
			a.x = clampf(a.x, 0.0, 1.0)
			b.x = clampf(b.x, a.x, 1.0)
			var low := 0.0
			var high := 1.0
			for iteration in range(20):
				var mid := (low + high) * 0.5
				if _bezier(a.x, b.x, mid) < u:
					low = mid
				else:
					high = mid
			return _bezier(a.y, b.y, (low + high) * 0.5)
		_:
			return smoothstep(0.0, 1.0, u)


static func _bezier(a: float, b: float, t: float) -> float:
	var v := 1.0 - t
	return 3.0 * v * v * t * a + 3.0 * v * t * t * b + t * t * t



func route_section(time: float, decisions: Dictionary, start_lane: int = 9) -> Dictionary:
	var tick := floori(time / STEP + 0.000001)
	var lane := route_start_lane if start_lane == 9 else start_lane
	var path := route_path(decisions, lane)
	var low := 0
	var high := path.size()
	while low < high:
		var mid := (low + high) >> 1
		if int(path[mid].at) <= tick:
			low = mid + 1
		else:
			high = mid
	if low > 0:
		var entry: Dictionary = path[low - 1]
		if tick < int(entry.section.end):
			return entry.section
		lane = int(entry.section.to)
	return {"start":tick, "end":tick + 1, "from":lane, "to":lane, "shape":"straight"}


func route_path(decisions: Dictionary, start_lane: int = 9) -> Array[Dictionary]:
	if start_lane == 9:
		start_lane = route_start_lane
	var key := "%s:%s" % [start_lane, hash(decisions)]
	if _route_cache.has(key):
		return _route_cache[key]
	var result: Array[Dictionary] = []
	var complete := active_events()
	var lane := start_lane
	var at := 0
	while true:
		var choices := outgoing(at, lane)
		if choices.is_empty():
			var existing := section_at(at, lane)
			if not existing.is_empty():
				choices.append(existing)
		if choices.is_empty():
			var next := -1
			for section: Dictionary in sections:
				if int(section.from) == lane and int(section.start) > at:
					next = int(section.start)
					break
			if next < 0:
				break
			at = next
			continue
		var selected: Dictionary = choices[0]
		if route_authored:
			for option: Dictionary in choices:
				if option.shape == "straight" and not is_decorative(option):
					selected = option
					break
			var branch := junction_id(at, lane)
			var preferred := str(decisions.get(branch, route_choices.get(branch, "")))
			if not preferred.is_empty():
				for option: Dictionary in choices:
					if section_id(option) == preferred:
						selected = option
						break
		for event: Dictionary in complete:
			if not route_authored and int(event.pick_tick) == at and int(event.pick_lane) == lane:
				var pick := pick_section(event)
				if choices.has(pick):
					selected = pick
			elif int(event.break_tick) == at and int(event.break_lane) == lane:
				var gap := break_section(event)
				if decisions.get(at) == "hit" and choices.has(gap):
					selected = gap
				elif choices.size() > 1:
					for branch: Dictionary in choices:
						if branch != gap:
							selected = branch
							break
		var end := int(selected.end)
		if end <= at:
			break
		result.append({"at":at, "section":selected})
		lane = int(selected.to)
		at = end
	if _route_cache.size() >= 12:
		_route_cache.clear()
	_route_cache[key] = result
	return result


static func junction_id(tick: int, lane: int) -> String:
	return "%d:%d" % [tick, lane]


static func turn_direction(section: Dictionary) -> String:
	var shape := str(section.get("shape", ""))
	if shape == "straight" or shape.is_empty():
		return ""
	return "left" if shape.ends_with("left") else "right"


func planned_connections() -> Dictionary:
	var result := {}
	for event: Dictionary in active_events():
		result[int(event.break_tick)] = "hit"
	return result


func event_id(event: Dictionary) -> String:
	return "rail_event_%d" % int(event.break_tick)


static func lane_label(lane: int) -> String:
	return LANE_NAMES[clampi(lane, MIN_LANE, MAX_LANE) - MIN_LANE]


static func snap_grass_gap(val: float) -> float:
	var best := GRASS_GAP_POSITIONS[0]
	var best_dist := INF
	for gap: float in GRASS_GAP_POSITIONS:
		var d := absf(val - gap)
		if d < best_dist:
			best_dist = d
			best = gap
	return best


static func grass_gap_index(val: float) -> int:
	var snapped := snap_grass_gap(val)
	for i in GRASS_GAP_POSITIONS.size():
		if is_equal_approx(GRASS_GAP_POSITIONS[i], snapped):
			return i
	return 0


static func mirror_shifted_lane(base_lane: int, mirror_dir: String) -> int:
	var step := -1 if mirror_dir == "left" else 1
	return clampi(base_lane + step, MIN_LANE, MAX_LANE)


static func mirror_opposite_lane(lane: int) -> int:
	return clampi(-lane, MIN_LANE, MAX_LANE)


func corridor(t: float, choices: Dictionary) -> Dictionary:
	for m: Dictionary in modes:
		if m.kind != "free" or t < m.start or t >= m.end:
			continue
		var a := float(m.start)
		var b := float(m.end)
		var entry := route_section(a, choices)
		var exit_track := route_section(b, choices)
		var center := roundi(world_point(entry, a).x / LANE_WIDTH) if not entry.is_empty() else route_start_lane
		var target := world_point(exit_track, b).x if not exit_track.is_empty() else center * LANE_WIDTH
		return {"center": center, "merge": b - minf(1.0, (b - a) * 0.33), "end": b, "target": target}
	return {}


static func corridor_x(c: Dictionary, lane: float, t: float) -> float:
	return lerpf(lane * LANE_WIDTH, float(c.target), smoothstep(c.merge, c.end, t))


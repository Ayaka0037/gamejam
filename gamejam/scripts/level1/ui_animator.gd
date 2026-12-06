class_name UiAnimator
extends RefCounted

const META_BASE_POS: StringName = &"_ui_base_pos"
const META_BASE_SCALE: StringName = &"_ui_base_scale"
const META_INTRO_TWEEN: StringName = &"_ui_intro_tween"
const META_OVERLAY_TWEEN: StringName = &"_ui_overlay_tween"
const META_PULSE_TWEEN: StringName = &"_ui_pulse_tween"

const STAGGER_STEP_SEC: float = 0.06
const GROUP_ORDER: Array[String] = ["top_bar", "left_panel", "bottom_slots", "right_panel"]
const GROUP_OFFSETS: Dictionary = {
	"top_bar": Vector2(0.0, -48.0),
	"left_panel": Vector2(-64.0, 0.0),
	"bottom_slots": Vector2(0.0, 56.0),
	"right_panel": Vector2(64.0, 0.0),
}
const DEFAULT_SLIDE_OFFSET: Vector2 = Vector2(0.0, -24.0)


static func play_hud_intro(
	host: Node,
	hud_targets: Dictionary,
	duration_sec: float = 0.45,
	enabled: bool = true
) -> void:
	restore_base_positions(hud_targets)
	var can_animate: bool = (
		enabled
		and is_instance_valid(host)
		and host.is_inside_tree()
		and is_finite(duration_sec)
		and duration_sec > 0.001
	)
	if not can_animate:
		return

	var seen: Dictionary = {}
	var clamped_duration: float = clampf(duration_sec, 0.05, 3.0)
	var group_index: int = 0
	for key: Variant in _collect_ordered_keys(hud_targets):
		var controls: Array[Control] = _extract_controls(hud_targets.get(key))
		var slide_offset: Vector2 = GROUP_OFFSETS.get(str(key), DEFAULT_SLIDE_OFFSET) as Vector2
		var delay_sec: float = float(group_index) * STAGGER_STEP_SEC
		var started_group: bool = false
		for control: Control in controls:
			if seen.has(control):
				continue
			seen[control] = true
			started_group = true
			_cache_base_position(control)
			var base_pos: Vector2 = control.get_meta(META_BASE_POS) as Vector2
			control.position = base_pos + slide_offset
			control.modulate.a = 0.0
			var tween: Tween = host.create_tween()
			tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tween.set_parallel(true)
			tween.tween_property(control, "position", base_pos, clamped_duration) \
				.set_delay(delay_sec) \
				.set_trans(Tween.TRANS_CUBIC) \
				.set_ease(Tween.EASE_OUT)
			tween.tween_property(control, "modulate:a", 1.0, clamped_duration * 0.85) \
				.set_delay(delay_sec) \
				.set_trans(Tween.TRANS_CUBIC) \
				.set_ease(Tween.EASE_OUT)
			control.set_meta(META_INTRO_TWEEN, tween)
		if started_group:
			group_index += 1


static func play_overlay_show(
	host: Node,
	overlay_root: Control,
	panel: Control = null,
	duration_sec: float = 0.28,
	enabled: bool = true
) -> void:
	if not is_instance_valid(overlay_root):
		return

	reset_overlay(overlay_root, panel)
	if is_instance_valid(panel):
		if not panel.has_meta(META_BASE_SCALE):
			panel.set_meta(META_BASE_SCALE, panel.scale)

	overlay_root.visible = true

	var can_animate: bool = (
		enabled
		and is_instance_valid(host)
		and host.is_inside_tree()
		and is_finite(duration_sec)
		and duration_sec > 0.001
	)
	if not can_animate:
		return

	var clamped_duration: float = clampf(duration_sec, 0.05, 2.0)
	overlay_root.modulate.a = 0.0
	var tween: Tween = host.create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_parallel(true)
	tween.tween_property(overlay_root, "modulate:a", 1.0, clamped_duration) \
		.set_trans(Tween.TRANS_CUBIC) \
		.set_ease(Tween.EASE_OUT)
	overlay_root.set_meta(META_OVERLAY_TWEEN, tween)

	if is_instance_valid(panel):
		var base_scale: Vector2 = panel.get_meta(META_BASE_SCALE, Vector2.ONE) as Vector2
		panel.pivot_offset = panel.size * 0.5
		panel.scale = base_scale * 0.90
		tween.tween_property(panel, "scale", base_scale, clamped_duration) \
			.set_trans(Tween.TRANS_BACK) \
			.set_ease(Tween.EASE_OUT)
		if panel != overlay_root:
			panel.modulate.a = 0.0
			tween.tween_property(panel, "modulate:a", 1.0, clamped_duration * 0.78) \
				.set_trans(Tween.TRANS_CUBIC) \
				.set_ease(Tween.EASE_OUT)
			panel.set_meta(META_OVERLAY_TWEEN, tween)


static func reset_overlay(overlay_root: Control, panel: Control = null) -> void:
	var targets: Array[Control] = [overlay_root]
	if panel != overlay_root:
		targets.append(panel)
	for target: Control in targets:
		if not is_instance_valid(target):
			continue
		_kill_stored_tween(target, META_OVERLAY_TWEEN)
		_kill_stored_tween(target, META_PULSE_TWEEN)
		_restore_base_scale_and_alpha(target)


static func play_button_pulse(host: Node, target: Control, enabled: bool = true) -> void:
	if not is_instance_valid(target):
		return

	_kill_stored_tween(target, META_PULSE_TWEEN)
	if not enabled:
		_restore_base_scale(target)
		return
	if not target.has_meta(META_BASE_SCALE):
		target.set_meta(META_BASE_SCALE, target.scale)
	var base_scale: Vector2 = target.get_meta(META_BASE_SCALE, Vector2.ONE) as Vector2

	if not is_instance_valid(host) or not host.is_inside_tree():
		target.scale = base_scale
		return

	target.pivot_offset = target.size * 0.5
	target.scale = base_scale
	var tween: Tween = host.create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(target, "scale", base_scale * 1.08, 0.07) \
		.set_trans(Tween.TRANS_QUAD) \
		.set_ease(Tween.EASE_OUT)
	tween.tween_property(target, "scale", base_scale, 0.13) \
		.set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_OUT)
	target.set_meta(META_PULSE_TWEEN, tween)


static func restore_base_positions(hud_targets: Dictionary) -> void:
	var seen: Dictionary = {}
	for entry: Variant in hud_targets.values():
		for control: Control in _extract_controls(entry):
			if seen.has(control):
				continue
			seen[control] = true
			_kill_stored_tween(control, META_INTRO_TWEEN)
			_kill_stored_tween(control, META_PULSE_TWEEN)
			_kill_stored_tween(control, META_OVERLAY_TWEEN)
			if control.has_meta(META_BASE_POS):
				control.position = control.get_meta(META_BASE_POS) as Vector2
			_restore_base_scale_and_alpha(control)


static func _restore_base_scale(control: Control) -> void:
	if control.has_meta(META_BASE_SCALE):
		control.scale = control.get_meta(META_BASE_SCALE) as Vector2


static func _restore_base_scale_and_alpha(control: Control) -> void:
	_restore_base_scale(control)
	control.modulate.a = 1.0


static func _cache_base_position(control: Control) -> void:
	if not control.has_meta(META_BASE_POS):
		control.set_meta(META_BASE_POS, control.position)


static func _kill_stored_tween(control: Control, meta_key: StringName) -> void:
	if not control.has_meta(meta_key):
		return
	var existing: Variant = control.get_meta(meta_key)
	if existing is Tween and (existing as Tween).is_valid():
		(existing as Tween).kill()
	control.remove_meta(meta_key)


static func _collect_ordered_keys(hud_targets: Dictionary) -> Array:
	var ordered: Array = []
	for known: String in GROUP_ORDER:
		if hud_targets.has(known):
			ordered.append(known)
	for key: Variant in hud_targets.keys():
		if key not in ordered:
			ordered.append(key)
	return ordered


static func _extract_controls(entry: Variant) -> Array[Control]:
	var list: Array[Control] = []
	if typeof(entry) == TYPE_OBJECT and is_instance_valid(entry) and entry is Control:
		list.append(entry as Control)
	elif entry is Array:
		for item: Variant in entry as Array:
			if typeof(item) == TYPE_OBJECT and is_instance_valid(item) and item is Control:
				list.append(item as Control)
	return list

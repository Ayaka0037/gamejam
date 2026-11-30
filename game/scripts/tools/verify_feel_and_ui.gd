extends SceneTree

const Config = preload("res://scripts/core/feel_tuning_config.gd")
const Chart = preload("res://scripts/data/chart_data.gd")
const Metronome = preload("res://scripts/level1/metronome_control.gd")
const Animator = preload("res://scripts/level1/ui_animator.gd")
const PanelScript = preload("res://scripts/level1/tuning_panel_control.gd")

const CONFIG_PATH: String = "user://_verify_feel_tuning_tmp.json"
const PANEL_PATH: String = "user://_verify_tuning_panel_tmp.json"
const DEFAULTS: Dictionary = {
	"judge_window_sec": 0.28,
	"note_lead_time_sec": 2.0,
	"audio_offset_sec": 0.0,
	"lever_return_time_sec": 0.16,
	"lever_drag_threshold": 24.0,
	"camera_shake_intensity": 1.0,
	"speed_lines_intensity": 1.0,
	"train_sway_intensity": 1.0,
	"metronome_lead_beats": 2.0,
	"metronome_sfx_enabled": true,
	"metronome_sfx_volume_db": -4.0,
	"ui_intro_duration_sec": 0.45,
	"ui_animations_enabled": true,
}
const LIMITS: Dictionary = {
	"judge_window_sec": Vector2(0.08, 0.50),
	"note_lead_time_sec": Vector2(0.8, 4.0),
	"audio_offset_sec": Vector2(-0.30, 0.30),
	"lever_return_time_sec": Vector2(0.06, 0.40),
	"lever_drag_threshold": Vector2(8.0, 60.0),
	"camera_shake_intensity": Vector2(0.0, 2.0),
	"speed_lines_intensity": Vector2(0.0, 2.0),
	"train_sway_intensity": Vector2(0.0, 2.0),
	"metronome_lead_beats": Vector2(1.0, 4.0),
	"metronome_sfx_volume_db": Vector2(-24.0, 6.0),
	"ui_intro_duration_sec": Vector2(0.10, 1.20),
}


class TempoSegment extends Chart.TrackSegmentData:
	var beat_sec: float = 0.5


var _failures: int = 0


func _initialize() -> void:
	_run_checks.call_deferred()


func _run_checks() -> void:
	var orphan_count: int = Node.get_orphan_node_ids().size()
	var fixture := Node.new()
	root.add_child(fixture)
	_remove_temp_file(CONFIG_PATH)
	_remove_temp_file(PANEL_PATH)
	_check(_check_config(), "configuration suite completed")
	_check(await _check_metronome(fixture), "metronome suite completed")
	_check(await _check_animator(fixture), "animator suite completed")
	_check(await _check_panel(fixture), "panel suite completed")
	root.remove_child(fixture)
	fixture.free()
	_remove_temp_file(CONFIG_PATH)
	_remove_temp_file(PANEL_PATH)
	await process_frame
	_check(Node.get_orphan_node_ids().size() == orphan_count, "temporary nodes were freed")
	_check(get_processed_tweens().is_empty(), "temporary tweens were cleared")
	if _failures == 0:
		print("[FEEL_UI_VERIFY] ALL CHECKS PASSED")
		quit(0)
	else:
		push_error("[FEEL_UI_VERIFY] %d CHECKS FAILED" % _failures)
		quit(1)


func _check_config() -> bool:
	var cfg := Config.new()
	_check(cfg.to_dict() == DEFAULTS, "all 13 configuration defaults")
	for field: String in LIMITS:
		var limits: Vector2 = LIMITS[field]
		for input: float in [1000.0, -1000.0, NAN, INF, -INF]:
			cfg.set(field, input)
			cfg.clamp_values()
			var expected: float = DEFAULTS[field]
			if is_finite(input):
				expected = limits.x if input < 0.0 else limits.y
			_check(is_equal_approx(float(cfg.get(field)), expected),
				"%s clamps %s to %s" % [field, input, expected])

	cfg.judge_window_sec = 8.0
	cfg.audio_offset_sec = INF
	var copy := cfg.duplicate_config()
	_check(copy != cfg and is_equal_approx(copy.judge_window_sec, 0.50) and copy.audio_offset_sec == 0.0,
		"duplicate is a clamped independent object")
	_check(cfg.judge_window_sec == 8.0 and is_inf(cfg.audio_offset_sec), "duplicate leaves source intact")
	copy.judge_window_sec = 0.12
	copy.metronome_sfx_enabled = false
	_check(cfg.judge_window_sec == 8.0 and cfg.metronome_sfx_enabled, "duplicate edits stay isolated")

	cfg.reset_defaults()
	cfg.apply_dict({"note_lead_time_sec": 3, "judge_window_sec": 0.31,
		"metronome_sfx_enabled": 0.0, "ui_animations_enabled": 0})
	var expected: Dictionary = DEFAULTS.duplicate()
	expected.merge({"note_lead_time_sec": 3.0, "judge_window_sec": 0.31,
		"metronome_sfx_enabled": false, "ui_animations_enabled": false}, true)
	_check(cfg.to_dict() == expected, "partial apply preserves absent fields and reads int/float")
	cfg.apply_dict({"metronome_sfx_enabled": NAN, "ui_animations_enabled": INF,
		"judge_window_sec": NAN, "note_lead_time_sec": "2"})
	_check(cfg.to_dict() == expected, "non-finite and wrong-typed values preserve current fields")
	cfg.apply_dict({"metronome_sfx_enabled": 1.0, "ui_animations_enabled": true})
	_check(cfg.metronome_sfx_enabled and cfg.ui_animations_enabled, "float 1.0 and bool true are read")
	cfg.apply_dict({"metronome_sfx_enabled": 1, "ui_animations_enabled": false})
	_check(cfg.metronome_sfx_enabled and not cfg.ui_animations_enabled, "int 1 and bool false are read")

	# Give every field a non-default value so omissions cannot pass the round trip.
	var saved: Dictionary = {}
	for field: String in LIMITS:
		var limits: Vector2 = LIMITS[field]
		saved[field] = float(limits.x) if not is_equal_approx(limits.x, DEFAULTS[field]) else float(limits.y)
	saved["metronome_sfx_enabled"] = false
	saved["ui_animations_enabled"] = false
	cfg.apply_dict(saved)
	var before: Dictionary = cfg.to_dict()
	_check(cfg.save_to_file(" ") == ERR_INVALID_PARAMETER, "blank save path rejected")
	_check(cfg.save_to_file(CONFIG_PATH) == OK, "temporary tuning config written")
	var loaded := Config.new()
	_check(loaded.load_from_file(CONFIG_PATH) and loaded.to_dict() == before, "all 13 fields round trip")
	_remove_temp_file(CONFIG_PATH)
	_check(not cfg.load_from_file(CONFIG_PATH) and cfg.to_dict() == before, "missing file preserves values")
	_check(not cfg.load_from_file(" ") and cfg.to_dict() == before, "blank load path preserves values")
	for malformed: String in ["{\"judge_window_sec\":", "[1, 2]", "null"]:
		var file: FileAccess = FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
		_check(file != null, "invalid JSON fixture can be opened")
		if file == null:
			continue
		_check(file.store_string(malformed), "invalid JSON fixture can be written")
		file.close()
		_check(not cfg.load_from_file(CONFIG_PATH) and cfg.to_dict() == before,
			"invalid JSON or non-dictionary root preserves values: %s" % malformed)
	cfg.reset_defaults()
	_check(cfg.to_dict() == DEFAULTS, "reset restores all 13 fields")
	return true


func _check_metronome(fixture: Node) -> bool:
	var metro := Metronome.new()
	fixture.add_child(metro)
	var cfg := Config.new()
	var chart := Chart.new()
	chart.segments.assign([
		_segment(0.0, 3.0, "straight"),
		_segment(4.0, 6.0, "cliff"),
		_segment(9.0, 10.0, "repair"),
		_segment(12.0, 13.4, "custom", true),
		_segment(14.0, INF, "cliff"),
	])
	_check(metro.clip_contents, "metronome clips its contents")
	metro.sync_timeline(2.99, chart, cfg)
	_check(metro.get_phase() == Metronome.Phase.HIDDEN, "two-beat lead does not start early")
	metro.sync_timeline(3.0, chart, cfg)
	_check(metro.get_window_count() == 3 and metro.get_phase() == Metronome.Phase.LEAD_IN
		and metro.is_metronome_visible() and metro.get_visible_alpha() > 0.0
		and metro.get_active_phase_label() == "前方悬崖 · 准备卡点", "two-beat lead begins at 3.0s")
	cfg.metronome_lead_beats = 3.0
	metro.sync_timeline(2.49, chart, cfg)
	_check(metro.get_phase() == Metronome.Phase.HIDDEN, "three-beat lead does not start early")
	metro.sync_timeline(2.5, chart, cfg)
	_check(metro.get_phase() == Metronome.Phase.LEAD_IN and metro.is_metronome_visible(),
		"tuned three-beat lead begins at 2.5s")
	for time: float in [4.0, 9.1, 12.1]:
		metro.sync_timeline(time, chart, cfg)
		_check(metro.get_phase() == Metronome.Phase.ACTIVE and metro.visible
			and metro.get_visible_alpha() == 1.0 and metro.get_active_phase_label() == "悬崖补道 · 节拍同步",
			"cliff, repair and explicitly enabled segments become active at %.2fs" % time)
		await process_frame
	metro.sync_timeline(6.1, chart, cfg)
	_check(metro.get_phase() == Metronome.Phase.FADE_OUT and metro.visible
		and metro.get_visible_alpha() > 0.0 and metro.get_visible_alpha() < 1.0, "fade-out is visible")
	metro.sync_timeline(6.0 + Metronome.FADE_OUT_SEC, chart, cfg)
	_check(metro.get_phase() == Metronome.Phase.HIDDEN and not metro.visible
		and metro.get_visible_alpha() == 0.0, "fade-out ends at the exact boundary")

	var legacy := Chart.new()
	legacy.nodes.assign([_chart_node(15.0, "cliff_repair"), _chart_node(7.5, "cliff_hazard"),
		_chart_node(5.0, "cliff_repair")])
	metro.sync_timeline(6.0, legacy, cfg)
	_check(metro.get_window_count() == 2 and metro.get_phase() == Metronome.Phase.ACTIVE,
		"legacy special nodes group across 2.5s and split distant runs")
	legacy.nodes.assign([_chart_node(9.0), _chart_node(3.00005), _chart_node(2.0), _chart_node(1.0)])
	metro.sync_timeline(1.5, legacy, cfg)
	_check(metro.get_window_count() == 1 and metro.get_phase() == Metronome.Phase.ACTIVE,
		"legacy dense nodes include exact 1s gaps")
	metro.sync_timeline(3.1, legacy, cfg)
	_check(metro.get_phase() == Metronome.Phase.HIDDEN, "legacy dense cluster excludes gaps over 1s")
	legacy.nodes.append(_chart_node(1.7, "cliff_repair"))
	legacy.segments.append(_segment(0.0, 4.0, "straight"))
	metro.sync_timeline(1.6, legacy, cfg)
	_check(metro.get_window_count() == 0 and not metro.is_metronome_visible(),
		"explicit ordinary segments suppress both legacy fallbacks")

	var beats: Array[Vector2i] = []
	metro.beat_triggered.connect(func(index: int, accent: bool) -> void:
		beats.append(Vector2i(index, int(accent)))
	)
	cfg.reset_defaults()
	metro.reset_state()
	for tenth: int in range(29, 61):
		metro.sync_timeline(tenth / 10.0, chart, cfg, true)
	_check(beats == [Vector2i(6, 0), Vector2i(7, 0), Vector2i(8, 1), Vector2i(9, 0),
		Vector2i(10, 0), Vector2i(11, 0), Vector2i(12, 1)], "exact lead and active beats with downbeats")
	beats.clear()
	metro.sync_timeline(4.1, chart, cfg, true)
	metro.sync_timeline(5.4, chart, cfg, true)
	metro.sync_timeline(5.4, chart, cfg, true)
	metro.sync_timeline(4.2, chart, cfg, false)
	metro.sync_timeline(5.95, chart, cfg, false)
	metro.sync_timeline(5.99, chart, cfg, true)
	_check(beats.is_empty(), "backward, large and stationary steps plus silent scrub do not replay beats")
	metro.sync_timeline(6.0, chart, cfg, true)
	_check(beats == [Vector2i(12, 1)], "playback after scrub emits only the next crossing")
	beats.clear()
	metro.sync_timeline(4.4, chart, cfg)
	metro.sync_timeline(5.05, chart, cfg, true)
	_check(beats == [Vector2i(9, 0), Vector2i(10, 0)], "both beats are emitted within an allowed step")
	beats.clear()
	metro.sync_timeline(13.39, chart, cfg)
	metro.sync_timeline(13.51, chart, cfg, true)
	_check(beats.is_empty() and metro.get_phase() == Metronome.Phase.FADE_OUT, "fade-out crossings are silent")
	metro.sync_timeline(14.01, chart, cfg, true)
	_check(beats.is_empty() and metro.get_phase() == Metronome.Phase.HIDDEN,
		"fade and hidden crossings are silent")

	var tempo_chart := Chart.new()
	tempo_chart.segments.assign([_segment(4.0, 7.0, "cliff"),
		_segment(4.5, 6.0, "repair", false, 0.50000001),
		_segment(5.1, 6.0, "repair", false, 0.25)])
	metro.sync_timeline(5.09, tempo_chart, cfg)
	metro.sync_timeline(5.11, tempo_chart, cfg, true)
	_check(metro.get_window_count() == 2 and metro.get_active_beat_index() == 20 and beats.is_empty(),
		"equal tempo merges, a different overlapping tempo wins without a false crossing")
	metro.sync_timeline(5.25, tempo_chart, cfg, true)
	_check(beats == [Vector2i(21, 0)], "the overlapping tempo emits its own next beat")
	metro.reset_state()
	_check(metro.get_phase() == Metronome.Phase.HIDDEN and not metro.visible
		and metro.get_visible_alpha() == 0.0 and metro.get_active_phase_label().is_empty()
		and metro.get_active_beat_index() == -1 and metro.get_active_beat_in_bar() == 0
		and metro.get_window_count() == 0, "metronome reset clears phase, beat and windows")
	beats.clear()
	metro.sync_timeline(5.5, tempo_chart, cfg, true)
	_check(beats.is_empty(), "the first sample after reset establishes a baseline")
	return true


func _check_animator(fixture: Node) -> bool:
	var host := Node.new()
	fixture.add_child(host)
	var base_positions: Dictionary = {}
	var hud: Dictionary = {}
	for group: String in Animator.GROUP_ORDER:
		var control := Control.new()
		host.add_child(control)
		control.position = Vector2(100.0, 80.0) + Vector2(33.0, 17.0) * base_positions.size()
		base_positions[control] = control.position
		hud[group] = control
	var top: Control = hud["top_bar"]
	var left: Control = hud["left_panel"]
	hud["left_panel"] = [top, left, left]
	var overlay := Control.new()
	var panel := Control.new()
	host.add_child(overlay)
	overlay.add_child(panel)
	var baseline: Vector2 = Vector2(1.2, 0.9)
	panel.scale = baseline

	for round_index: int in range(3):
		# Idle -> running; pause and finish while the intro is still in flight.
		Animator.play_hud_intro(host, hud)
		_check(top.position == Vector2(base_positions[top]) + Vector2(0.0, -48.0)
			and get_processed_tweens().size() == 4, "every HUD control gets exactly one tween")
		await process_frame
		Animator.play_hud_intro(host, hud)
		Animator.play_overlay_show(host, overlay, panel)
		await process_frame
		Animator.play_overlay_show(host, overlay, panel)
		Animator.play_button_pulse(host, left)
		await process_frame
		# Return to idle while the HUD intro, pulse and overlay are still pending.
		Animator.restore_base_positions(hud)
		Animator.reset_overlay(overlay, panel)
		_check_hud(base_positions, "replay %d immediate HUD reset" % round_index)
		_check_overlay(overlay, panel, baseline, "immediate overlay reset")
		await process_frame
		await process_frame
		_check_hud(base_positions, "replay %d HUD has no drift after two frames" % round_index)
		_check_overlay(overlay, panel, baseline, "no residual overlay tween")

	Animator.play_hud_intro(host, hud)
	var intro: Tween = top.get_meta(Animator.META_INTRO_TWEEN)
	Animator.play_hud_intro(host, hud, 0.45, false)
	_check(not intro.is_valid(), "disabling intro kills its existing tween")
	_check_hud(base_positions, "disabled intro restores every control immediately")
	Animator.play_hud_intro(host, hud)
	Animator.play_hud_intro(null, hud)
	_check_hud(base_positions, "invalid intro host restores every control immediately")

	Animator.play_overlay_show(host, left, left)
	Animator.restore_base_positions(hud)
	_check_hud(base_positions, "HUD reset also clears an overlay tween")
	Animator.play_overlay_show(host, overlay, panel)
	_check(overlay.visible and overlay.modulate.a == 0.0 and panel.modulate.a == 0.0
		and panel.scale.is_equal_approx(baseline * 0.9), "play overlay starts from the intended scale and alpha")
	Animator.play_overlay_show(host, overlay, panel, 0.28, false)
	_check_overlay(overlay, panel, baseline, "disabled overlay cancels and restores")
	Animator.play_overlay_show(host, panel, panel)
	var overlay_tween: Tween = panel.get_meta(Animator.META_OVERLAY_TWEEN)
	overlay_tween.custom_step(0.22)
	_check(panel.modulate.a > 0.0 and panel.modulate.a < 1.0,
		"overlay equal to panel has only the root fade duration")
	Animator.play_button_pulse(host, panel)
	Animator.reset_overlay(panel, panel)
	_check_overlay(panel, panel, baseline, "overlay equal to panel resets its pulse and scale")

	var button := Button.new()
	host.add_child(button)
	button.scale = baseline
	for repeat: int in range(3):
		Animator.play_button_pulse(host, button)
		_check(button.scale.is_equal_approx(baseline), "pulse %d starts from base scale" % repeat)
		var pulse: Tween = button.get_meta(Animator.META_PULSE_TWEEN)
		pulse.custom_step(0.04)
		_check(button.scale.x > baseline.x, "pulse %d is in flight" % repeat)
	Animator.play_button_pulse(host, button, false)
	_check(button.scale.is_equal_approx(baseline) and not button.has_meta(Animator.META_PULSE_TWEEN),
		"disabled pulse clears the tween and restores the non-unit base scale")
	await process_frame
	await process_frame
	_check(button.scale.is_equal_approx(baseline), "button has no residual scale change")
	return true


func _check_panel(fixture: Node) -> bool:
	var panel := PanelScript.new()
	fixture.add_child(panel)
	var cfg := Config.new()
	var changes: Array[Config] = []
	var closes: Array[bool] = []
	panel.tuning_changed.connect(func(changed: Config) -> void: changes.append(changed))
	panel.panel_closed.connect(func() -> void: closes.append(true))
	panel.bind_config(cfg)
	_check(panel.get_parameter_count() == 11 and panel.get_bound_config() == cfg
		and panel.get_slider("unknown") == null and panel.get_toggle("unknown") == null, "panel bindings")
	_check(panel.save_path == Config.DEFAULT_PATH, "default save path is unchanged")
	_check(not panel.is_panel_open() and not panel.visible, "panel starts closed")
	var judge: HSlider = panel.get_slider("judge_window_sec")
	var lead: HSlider = panel.get_slider("metronome_lead_beats")
	var sfx: CheckButton = panel.get_toggle("metronome_sfx_enabled")
	var animations: CheckButton = panel.get_toggle("ui_animations_enabled")
	var frame := panel.get_node_or_null("TuningPanelFrame") as Control
	var save_button: Button = _find_button(panel, "保存配置")
	var reset_button: Button = _find_button(panel, "恢复默认")
	var controls_valid: bool = (judge != null and lead != null and sfx != null and animations != null
		and frame != null and save_button != null and reset_button != null)
	_check(controls_valid, "panel slider, toggle and button controls exist")
	if not controls_valid:
		return false
	cfg.judge_window_sec = 0.24
	cfg.metronome_sfx_enabled = false
	panel.refresh_from_config()
	_check(changes.is_empty() and is_equal_approx(judge.value, 0.24) and not sfx.button_pressed,
		"binding and refresh synchronize without emitting tuning_changed")
	panel.toggle_panel()
	_check(panel.is_panel_open() and panel.visible, "toggle opens panel")
	panel.set_panel_open(false)
	panel.set_panel_open(false)
	_check(not panel.is_panel_open() and not panel.visible and closes.size() == 1,
		"exactly one close signal across repeated closes")
	_check_overlay(panel, frame, Vector2.ONE, "closing during open resets the overlay")
	panel.f3_shortcut_enabled = true
	_send_f3()
	_check(panel.is_panel_open() and panel.visible, "enabled F3 opens panel")
	_send_f3()
	_check(not panel.is_panel_open() and closes.size() == 2, "enabled F3 closes panel")
	panel.f3_shortcut_enabled = false
	_send_f3()
	_check(not panel.is_panel_open() and closes.size() == 2, "disabled F3 leaves closed panel alone")
	panel.set_panel_open(true)
	_send_f3()
	_check(panel.is_panel_open() and panel.visible, "disabled F3 leaves open panel alone")

	judge.value = 20.0
	lead.value = 3.0
	sfx.button_pressed = true
	animations.button_pressed = false
	_check(is_equal_approx(cfg.judge_window_sec, 0.50) and cfg.metronome_lead_beats == 3.0
		and cfg.metronome_sfx_enabled and not cfg.ui_animations_enabled
		and changes == [cfg, cfg, cfg, cfg], "sliders clamp and toggles emit with the bound configuration")
	var judge_row: Node = judge.get_parent()
	var value_text: Label = judge_row.get_child(0).get_child(1) as Label
	_check(value_text != null and value_text.text == "0.50 s", "slider readout shows the clamped value")
	await process_frame
	panel.save_path = PANEL_PATH
	save_button.pressed.emit()
	var loaded := Config.new()
	_check(loaded.load_from_file(PANEL_PATH) and loaded.to_dict() == cfg.to_dict()
		and panel.get_status_message() == "配置已保存至 %s" % PANEL_PATH, "save button writes config and status")
	_check(not save_button.has_meta(Animator.META_PULSE_TWEEN), "saving honors disabled animations")
	reset_button.pressed.emit()
	_check(cfg.to_dict() == DEFAULTS and changes.size() == 5 and changes.back() == cfg
		and panel.get_status_message() == "已恢复全部默认手感参数", "reset button restores config and emits once")
	for field: String in DEFAULTS:
		if field in ["speed_lines_intensity", "train_sway_intensity"]:
			_check(panel.get_slider(field) == null, "%s has no UI control" % field)
			continue
		if DEFAULTS[field] is bool:
			var toggle: CheckButton = panel.get_toggle(field)
			_check(toggle != null and toggle.button_pressed == DEFAULTS[field], "%s toggle reset" % field)
		else:
			var slider: HSlider = panel.get_slider(field)
			_check(slider != null and is_equal_approx(slider.value, DEFAULTS[field]), "%s slider reset" % field)
	_check(not reset_button.has_meta(Animator.META_PULSE_TWEEN), "reset honors the pre-click animation setting")
	panel.reset_to_defaults()
	_check(changes.size() == 6 and reset_button.has_meta(Animator.META_PULSE_TWEEN),
		"public reset follows the same path and plays pulse when enabled")
	panel.set_panel_open(false)
	_check(not reset_button.has_meta(Animator.META_PULSE_TWEEN), "closing clears the reset-button pulse")
	return true


func _check_hud(base_positions: Dictionary, context: String) -> void:
	for control: Control in base_positions:
		var base: Vector2 = base_positions[control]
		_check(control.position.distance_to(base) <= 0.001 and control.scale == Vector2.ONE
			and control.modulate.a == 1.0 and not control.has_meta(Animator.META_INTRO_TWEEN)
			and not control.has_meta(Animator.META_PULSE_TWEEN) and not control.has_meta(Animator.META_OVERLAY_TWEEN),
			"%s (%s)" % [context, control.name])


func _check_overlay(overlay: Control, panel: Control, baseline: Vector2, context: String) -> void:
	_check(overlay.modulate.a == 1.0 and panel.modulate.a == 1.0 and panel.scale.is_equal_approx(baseline)
		and not overlay.has_meta(Animator.META_OVERLAY_TWEEN) and not panel.has_meta(Animator.META_OVERLAY_TWEEN)
		and not overlay.has_meta(Animator.META_PULSE_TWEEN) and not panel.has_meta(Animator.META_PULSE_TWEEN), context)


func _segment(start: float, end: float, track: String, enabled: bool = false, beat: float = 0.5) -> TempoSegment:
	var segment := TempoSegment.new()
	segment.start_sec = start
	segment.end_sec = end
	segment.track_type = track
	segment.metronome_enabled = enabled
	segment.beat_sec = beat
	return segment


func _chart_node(time: float, effect: String = "") -> Chart.ChartNodeData:
	var node := Chart.ChartNodeData.new()
	node.time_sec = time
	node.effect_type = effect
	return node


func _find_button(parent: Node, title: String) -> Button:
	for child: Node in parent.get_children():
		if child is Button and child.text == title:
			return child
		var match_button: Button = _find_button(child, title)
		if match_button != null:
			return match_button
	return null


func _send_f3() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_F3
	event.pressed = true
	root.push_input(event)


func _remove_temp_file(path: String) -> void:
	if FileAccess.file_exists(path):
		_check(DirAccess.remove_absolute(path) == OK, "remove temporary file %s" % path)


func _check(condition: Variant, label: String) -> void:
	if condition != true:
		_failures += 1
		push_error("[FEEL_UI_VERIFY] FAIL: %s" % label)

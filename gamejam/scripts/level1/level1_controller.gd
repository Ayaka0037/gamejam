class_name Level1Controller
extends Node2D

const Sfx = preload("res://scripts/core/scene_sfx.gd")

const Chart = preload("res://scripts/data/chart_data.gd")
const ChartReader = preload("res://scripts/data/chart_loader.gd")
const ManifestReader = preload("res://scripts/data/asset_manifest_loader.gd")
const Rules = preload("res://scripts/core/judgment_rules.gd")
const AssetProviderLib = preload("res://scripts/core/asset_provider.gd")
const PerspectiveMathLib = preload("res://scripts/core/perspective_math.gd")
const AudioClockScript = preload("res://scripts/core/audio_clock.gd")
const WorldStageViewScript = preload("res://scripts/level1/world_stage_view.gd")
const BlueLeverControlScript = preload("res://scripts/level1/blue_lever_control.gd")
const TrackSlotsControlScript = preload("res://scripts/level1/track_slots_control.gd")
const RhythmChartControlScript = preload("res://scripts/level1/rhythm_chart_control.gd")
const MapTrackerControlScript = preload("res://scripts/level1/map_tracker_control.gd")
const MetronomeControlScript = preload("res://scripts/level1/metronome_control.gd")
const ChartEditorOverlayScript = preload("res://scripts/level1/chart_editor_overlay.gd")
const TuningPanelControlScript = preload("res://scripts/level1/tuning_panel_control.gd")
const FeelTuningScript = preload("res://scripts/core/feel_tuning_config.gd")
const UiAnimatorScript = preload("res://scripts/level1/ui_animator.gd")
const PauseBlurShader = preload("res://scripts/level1/pause_blur.gdshader")
const TutorialGuideOverlayScript = preload("res://scripts/level1/tutorial_guide_overlay.gd")
const LevelEventDirectorScript = preload("res://scripts/level1/level_event_director.gd")
const Level2MonorailScript = preload("res://scripts/level2/level2_monorail_controller.gd")

const UI_FONT_PATH: String = "res://assets/fonts/KeinanMaruPopJP.ttf"
const UI_FONT_FALLBACK_PATH: String = "res://assets/fonts/KeinanPop.ttf"
const UI_FONT_FALLBACK_2_PATH: String = "res://assets/fonts/SumrSans.ttf"
const MIRROR_MERGE_DURATION_SEC: float = 0.65
const MIRROR_COLLISION_DURATION_SEC: float = 1.80
const EQUIP_CHECK_DURATION_SEC: float = 2.00

const CHART_PATH: String = "res://data/level1_chart.json"
const SAVED_CHART_PATH: String = "user://level1_chart.json"
const LEVEL1_ID := "level_1_huayuanlu_b1"
const LEVEL1_BGM_PATH := "res://assets/audio/bgm/tutorial_bgm.mp3"
const LEVEL4_CHART_PATH := "res://data/level4_chart.json"
# Use a fresh save path so legacy fourth-level charts cannot override the reset.
const LEVEL4_SAVED_CHART_PATH := "user://level4_chart_v2.json"
const RouteMap = preload("res://scripts/level1/rail_top_view.gd")
var _gap_fall_active := false
var _free_mode_active := false
var _corridor := {}
var _demo_mode := false
var _actor_base_pos: Vector2 = Vector2.ZERO
var _gap_fall_anchor := Vector3(INF, INF, INF)
var _route_map: Control
var _rail_pending: Dictionary = {}
var _rail_decisions: Dictionary = {}
const MANIFEST_PATH: String = "res://data/asset_manifest.json"
const VIEWPORT_SIZE: Vector2 = Vector2(1323.0, 959.0)
const HUD_PATH: String = "res://assets/sprites/ui/hud/"
const START_PATH: String = "res://assets/sprites/ui/start_button/"
const RESULT_PATH: String = "res://assets/sprites/ui/result/"
const SLOT_ICON_NAMES_PATH: String = "user://track_slot_icon_names.cfg"
const FEEDBACK_DURATION_SEC: float = 1.05
const DEPARTURE_DRIVE_SEC := 2.40
const DEPARTURE_BLACK_SEC := 0.42
const DEPARTURE_REVEAL_SEC := 0.50
const DEPARTURE_CAMERA_POSE := Vector3(-135.0, 45.0, 29.0)
const DEPARTURE_CAMERA_FOCUS_BEHIND := 1.6
const STARTUP_GATE_DURATION_SEC := DEPARTURE_DRIVE_SEC + DEPARTURE_BLACK_SEC + DEPARTURE_REVEAL_SEC

# T2: 增加 STARTING（开场黄色栏子抬杆打开阶段，完全打开后才进入 RUNNING 开始计时与行驶）
enum GameState { IDLE, STARTING, RUNNING, PAUSED, FINISHED }
enum HazardState { NORMAL, CLIFF_FALL, BLACKOUT, RECOVER, MIRROR_COLLISION }

var game_state: GameState = GameState.IDLE
var hazard_state: HazardState = HazardState.NORMAL
var chart: Chart
var resolved_ids: Dictionary = {}
var resolved_prop_ids: Dictionary = {}
var score: int = 0
var combo: int = 0
var max_combo: int = 0
var hit_count: int = 0
var wrong_count: int = 0
var miss_count: int = 0
var prop_hit_count: int = 0
var prop_avoid_count: int = 0
var current_lane: int = 0 # -1 = 左轨, 0 = 中轨, +1 = 右轨
var speed_kmh: float = 0.0
var gate_open_elapsed: float = 0.0
var hazard_timer: float = 0.0
var feedback_remaining: float = 0.0
var _prop_feedback_remaining: float = 0.0
var last_feedback_text: String = ""
var start_locked: bool = false
var editor_mode_active: bool = false
var editor_preview_playing: bool = false

@export var load_saved_feel_tuning: bool = false

var audio_clock: AudioClockScript
var world_view: WorldStageViewScript
var blue_lever: BlueLeverControlScript
var track_slots: TrackSlotsControlScript
var rhythm_chart: RhythmChartControlScript
var map_tracker: MapTrackerControlScript
var metronome: MetronomeControlScript
var chart_editor: ChartEditorOverlayScript
var tuning_panel: TuningPanelControlScript
var feel_tuning: FeelTuningScript
var perspective_config: PerspectiveMathLib.PerspectiveConfig

var start_button: TextureButton
var _level_button: Button
var _level_picker: AcceptDialog
var _station_label: Label
var _active_slot := 1
var pause_button: TextureButton
var speed_label: Label
var combo_label: Label
var score_label: Label
var feedback_label: Label
var _prop_feedback_label: Label
var blackout_rect: ColorRect
var pause_overlay: CanvasLayer
var result_overlay: CanvasLayer
var _restart_cover: ColorRect
var _departure_layer: CanvasLayer
var _departure_cover: ColorRect
var _departure_sides: Array[ColorRect] = []
var _departure_hidden_layers: Array[CanvasLayer] = []
var _departure_pass: AudioStreamPlayer
var _departure_chart: Chart
var _departure_prepared := false
var _run_start_sec := 0.0
var _last_turn_section := ""
var _restarting := false
var result_details: Label
var _pause_overlay_root: Control
var _result_overlay_root: Control
var _result_panel: Control
var _hud_anim_targets: Dictionary = {}
var _editor_hud_controls: Array[Control] = []
var _editor_hud_visibility: Array[bool] = []
var _rhythm_chart_offsets: Vector2
var _rhythm_chart_minimum_height: float
var _metronome_offsets: Vector2

# T6: 底部 4 槽位自定义弹窗（更换贴图 & 调换顺序）
var _slot_custom_panel: PanelContainer
var _slot_custom_dialog: FileDialog

# 商店道具局内状态 & F2 玩家版解锁弹窗
var _gimbal_charges: int = 0
var _mirror_shield_charges: int = 0
var _heliocentric_active: bool = false
var _heliocentric_revive_available: bool = false
var _heliocentric_window_active: bool = false
var _heliocentric_window_remaining: float = 0.0
var _heliocentric_cutscene_playing: bool = false
var _last_fall_event_key: int = -1
var _gardening_kit_active: bool = false
var _runtime_roses: Array[Dictionary] = []
var _preview_roses: Array[Dictionary] = []
var _mirror_returns: Dictionary = {}
var _resolved_rose_ids: Dictionary = {}

var _item_fx_layer: CanvasLayer
var _star_banner_panel: PanelContainer
var _star_banner_label: Label
var _revive_prompt_panel: PanelContainer
var _revive_prompt_btn: Button
var _revive_cutscene_root: Control
var _revive_cutscene_text: Label
var _revive_cutscene_art_box: PanelContainer
var _f2_unlock_root: Control
var _f2_code_input: LineEdit
var _f2_status_label: Label
var _slot_custom_target_idx: int = 0
var _slot_custom_rows: Array[Label] = []
var _slot_custom_previews: Array[TextureRect] = []
var _slot_custom_status: Label
var _slot_icon_names := ConfigFile.new()

# V2.0 主控集成：教学引导、事件导演、镜子门、猫咪、单轨送客、装备检定与统一确认框
var _ui_font: Font
var _tutorial_overlay: Control
var _event_director: Node
var _is_preview_event_run: bool = false
var _event_paused_train: bool = false
var _event_paused_music: bool = false
var _event_paused_chart: bool = false
var _event_locked_input: bool = false
var _used_trio_rescue_this_run: bool = false
var _level4_ending_context: Dictionary = {}
var _level4_loop_btn: Button
var _chapter_committed_this_run: bool = false
var _level2_missing_chart: bool = false

# 统一“要继续吗？”确认弹窗 & 行车前 2 秒黑屏装备检定 & 第 4 关小窗口剧情
var _continue_confirm_root: Control
var _equip_check_root: Control
var _equip_check_title: Label
var _equip_check_body: Label
var _equip_check_cg_box: PanelContainer
var _equip_check_active: bool = false
var _equip_check_done_for_run: bool = false
var _mini_story_root: Control
var _mini_story_title: Label
var _mini_story_body: Label
var _mini_story_btn: Button
var _mini_story_active: bool = false

# 镜子门双车与回归状态
var _mirror_state: Dictionary = {
	"active": false,
	"center_lane": 0,
	"entity_lane": 0,
	"mirror_lane": 0,
	"makeup_glow": false,
	"merging": false,
	"merge_progress": 0.0,
	"surviving_is_mirror": false,
	"colliding": false,
	"collision_phase": 0.0,
}

# 猫咪程序化兜底音频播放器

# 第二关“单轨送客”控制器与状态
var _level2_ctrl := Level2MonorailScript.new()
var _monorail_hidden_score: int = 0

const PSD = preload("res://scripts/level1/b1_art.gd")
var song_art: TextureRect
var song_start := Vector2.ZERO
var b1_speed = preload("res://scripts/level1/b1_digits.gd").new()
var b1_combo = preload("res://scripts/level1/b1_digits.gd").new()
var offset_digits = preload("res://scripts/level1/b1_digits.gd").new()
var badge := TextureRect.new()
var receipt := Control.new()
var receipt_numbers: Array[Control] = []
var result_footer: TextureRect
var fail_sheet := Control.new()
var fail_retry: Button
var fail_home: Button


const ARRIVAL_FRAME_SEC := 5.8 / 4.0
const APERTURE_OPEN_SEC := 3.2
const ENTRY_HUD_SEC := 1.5
const ENTRY_LEVER_START_SEC := ENTRY_HUD_SEC + 0.5
const ENTRY_HUD_END_SEC := ENTRY_LEVER_START_SEC + 0.45
const ResultTransition = preload("res://scripts/core/result_transition.gd")
const ARRIVAL_FOCUS := [Vector2(990, 595), Vector2(926, 560), Vector2(883, 500), Vector2(831, 452)]
enum TrainEntry { NONE, ARRIVAL, GUIDE }
var _train_entry := TrainEntry.NONE
var _entry_time := 0.0
var _first_boarding_pending := false
var _level1_guide_enabled := false
var _explicit_boarding := false
var _entry_hud_items: Dictionary = {}
var _tutorial_pointer_note: Chart.ChartNodeData
var _result_cover: ResultTransition
var _hud_root: Control
var _skin: Control
var _legacy_window: TextureRect
var _b1_exterior: Control
var _b1_front_decoration: TextureRect
var _b1_chart_art: Control
var _b1_map: TextureRect
var _b1_map_panel: Control
var _b1_speed_art: Control
var _red_button_art: TextureRect
var _pressed_button_art: TextureRect
var _entry_art: Control
var _entry_window: Control
var _entry_frames: Array[TextureRect] = []
var _entry_hand: TextureRect
var _driving_burn: TextureRect


func _psd_canvas(parent: Node) -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.position = _hud_pos(0, 0)
	root.scale = _hud_size(1, 1)
	parent.add_child(root)
	return root


func _build_b1_presentation() -> void:
	var blend_root := _psd_canvas(_get_layer("B1BlendLayer", 19))
	_driving_burn = PSD.blend(blend_root, "train_burn", Vector2.ZERO, 1, 0.553)

	_entry_art = _psd_canvas(_get_layer("TrainEntryLayer", 9))
	_entry_window = Control.new()
	_entry_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_entry_art.add_child(_entry_window)
	PSD.place(_entry_window, "window_frame", Vector2(69, 10))
	_entry_window.hide()
	# PSD stack, back to front: layer 31, arrival pose, lever, middle arm.
	PSD.place(_entry_art, "cab_panel", Vector2(745, 504))
	for index in ARRIVAL_FOCUS.size():
		_entry_frames.append(PSD.place(_entry_art, "arrival_%d" % index, Vector2.ZERO))
	PSD.place(_entry_art, "cab_lever", Vector2(798, 479))
	_entry_hand = PSD.place(_entry_art, "cab_hand", Vector2(809, 432))
	_show_entry_frame(_entry_frames.size())

	_b1_exterior = Control.new()
	_b1_exterior.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skin.add_child(_b1_exterior)
	_skin.move_child(_b1_exterior, 0)
	# Godot draws later siblings in front. These are PSD layers 8, 73, and the front decoration.
	PSD.place(_b1_exterior, "window_lines", Vector2.ZERO)
	PSD.place(_b1_exterior, "window_frame", Vector2(69, 10))
	_b1_front_decoration = PSD.place(_b1_exterior, "front_decoration", Vector2(99, 67))
	_b1_speed_art = PSD.place(_b1_exterior, "speed_illustration", Vector2(207, 239))

	_b1_chart_art = Control.new()
	_b1_chart_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_b1_exterior.add_child(_b1_chart_art)
	# PSD layers 12, 55, selection, 45, 54, 48, 44 (add), 48 (burn), 46.
	PSD.place(_b1_chart_art, "chart_backing_psd", Vector2(938, 50))
	PSD.place(_b1_chart_art, "chart_panel_psd", Vector2(965, 0)).self_modulate.a = 218.0 / 255.0
	PSD.place(_b1_chart_art, "chart_vertical", Vector2(1033, 168))
	PSD.place(_b1_chart_art, "chart_frame_psd", Vector2(960, 166))
	PSD.place(_b1_chart_art, "chart_label_psd", Vector2(1010, 600))
	PSD.place(_b1_chart_art, "chart_buttons_psd", Vector2(981, 540))
	PSD.blend(_b1_chart_art, "chart_glow_psd", Vector2(975, 525), 2, 109.0 / 255.0)
	PSD.blend(_b1_chart_art, "chart_shadow_psd", Vector2(981, 539), 1, 133.0 / 255.0)
	PSD.place(_b1_chart_art, "chart_judge_psd", Vector2(965, 530))

	_b1_map_panel = Control.new()
	_b1_map_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_b1_exterior.add_child(_b1_map_panel)
	_b1_map = PSD.place(_b1_map_panel, "map_base", Vector2(214, 367))
	_b1_map.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	PSD.blend(_b1_map_panel, "map_burn", Vector2(214, 367), 1, 0.56)
	PSD.place(_b1_map_panel, "map_rim", Vector2(214, 367))


func _apply_b1_hud_layout() -> void:
	var use_b1 := _active_slot == 1 and not editor_mode_active
	_b1_exterior.visible = use_b1
	_station_label.visible = _active_slot != 1
	pause_button.tooltip_text = "" if _active_slot == 1 else "暂停"
	_driving_burn.visible = use_b1 and _train_entry == TrainEntry.NONE
	_entry_art.visible = use_b1 or _train_entry != TrainEntry.NONE
	_legacy_window.visible = not use_b1
	rhythm_chart.use_psd_panel = use_b1
	rhythm_chart.custom_minimum_size = Vector2.ZERO if use_b1 else RhythmChartControlScript.CHART_SIZE
	rhythm_chart.size = _hud_size(155, 438) if use_b1 else Vector2(220, 560)
	rhythm_chart.queue_redraw()
	b1_speed.use_psd_speed_illustration = use_b1
	b1_speed.queue_redraw()
	map_tracker.use_psd_layers = use_b1
	var map_parent: Control = _b1_map if use_b1 else _hud_root
	if map_tracker.get_parent() != map_parent:
		map_tracker.reparent(map_parent, false)
	map_tracker.custom_minimum_size = Vector2.ZERO if use_b1 else MapTrackerControlScript.MAP_SIZE
	map_tracker.position = Vector2.ZERO if use_b1 else _hud_pos(209, 356)
	map_tracker.size = Vector2(131, 105) if use_b1 else _hud_size(142, 122)
	_update_b1_map_route(editor_mode_active)
	map_tracker.queue_redraw()


func _update_b1_map_route(preview: bool) -> void:
	if _route_map == null:
		return
	var sequence := chart.rail_sequence
	map_tracker.show_route_child = sequence.route_authored or sequence.map_authored or not sequence.active_events().is_empty()
	_route_map.use_psd_minimap = map_tracker.use_psd_layers and not preview
	var margin := 0 if _route_map.use_psd_minimap else 5
	_route_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, margin)


func _reset_train_entry() -> void:
	_train_entry = TrainEntry.NONE
	if _tutorial_overlay != null:
		_tutorial_overlay.reset()
	_tutorial_pointer_note = null
	_restore_entry_hud()
	_hud_root.show()
	_hud_root.modulate.a = 1.0
	if _b1_map_panel.get_parent() != _b1_exterior:
		_b1_map_panel.reparent(_b1_exterior, false)
	_entry_window.hide()
	_show_entry_frame(_entry_frames.size())


func _show_entry_frame(index: int) -> void:
	# The fifth frame keeps the last PSD pose and adds the middle arm.
	var pose := mini(index, _entry_frames.size() - 1)
	for i in _entry_frames.size():
		_entry_frames[i].visible = i == pose
	_entry_hand.visible = index >= _entry_frames.size()


func _begin_first_boarding_if_pending() -> bool:
	if not _first_boarding_pending:
		return false
	_first_boarding_pending = false
	_train_entry = TrainEntry.ARRIVAL
	_entry_time = 0.0
	_hud_root.hide()
	start_button.disabled = true
	_driving_burn.hide()
	_entry_art.show()
	_entry_window.show()
	_show_entry_frame(0)
	_tutorial_overlay.show_aperture(_entry_art.get_global_transform_with_canvas() * ARRIVAL_FOCUS[0], 0.0)
	return true


func _tick_train_entry(delta: float) -> bool:
	if _train_entry == TrainEntry.GUIDE:
		_entry_time += delta
		_tutorial_overlay.move_pointer(_entry_time, _control_center(start_button) + Vector2(-8, -4))
		return true
	if _train_entry != TrainEntry.ARRIVAL:
		return false
	_entry_time += delta
	var arrival_end := ARRIVAL_FRAME_SEC * _entry_frames.size()
	var open_end := arrival_end + APERTURE_OPEN_SEC
	var frame := _entry_frames.size() if _entry_time >= arrival_end else int(_entry_time / ARRIVAL_FRAME_SEC)
	_show_entry_frame(frame)
	var progress := clampf((_entry_time - arrival_end) / APERTURE_OPEN_SEC, 0.0, 1.0)
	var focus: Vector2 = ARRIVAL_FOCUS[mini(frame, ARRIVAL_FOCUS.size() - 1)]
	_tutorial_overlay.show_aperture(_entry_art.get_global_transform_with_canvas() * focus, progress)
	if _entry_time >= open_end:
		if not _hud_root.visible:
			_apply_b1_hud_layout()
			_hud_root.show()
			_capture_entry_hud()
		var hud_time := _entry_time - open_end
		_slide_entry_hud(hud_time)
		if hud_time >= ENTRY_HUD_END_SEC:
			_restore_entry_hud()
			_train_entry = TrainEntry.GUIDE
			start_button.disabled = false
			_tutorial_overlay.set_pointer("start", _entry_time)
			_tutorial_overlay.move_pointer(_entry_time, _control_center(start_button) + Vector2(-8, -4))
	return true


func _capture_entry_hud() -> void:
	var groups := [
		[[song_art, _station_label, pause_button], Vector2(0, -270), Vector2(-24, 0), 0.0, ENTRY_HUD_SEC],
		[[_b1_speed_art, speed_label, _b1_map_panel], Vector2(-540, 0), Vector2(0, -36), 0.08, ENTRY_HUD_SEC],
		[[_b1_chart_art, rhythm_chart, combo_label], Vector2(520, 0), Vector2(0, -30), 0.16, ENTRY_HUD_SEC],
		[[track_slots, edge, start_button, _red_button_art, _pressed_button_art], Vector2(0, 360), Vector2(38, 0), 0.24, ENTRY_HUD_SEC],
		[[stick, blue_lever], Vector2(-240, 120), Vector2(0, 32), ENTRY_LEVER_START_SEC, ENTRY_HUD_END_SEC],
	]
	for group: Array in groups:
		for item: Control in group[0]:
			var to_parent := item.get_parent().get_global_transform_with_canvas().affine_inverse() as Transform2D
			_entry_hud_items[item] = [item.position, to_parent.basis_xform(group[1]),
				to_parent.basis_xform(group[2]), item.modulate.a, group[3], group[4]]


func _slide_entry_hud(time: float) -> void:
	for item: Control in _entry_hud_items:
		var base: Array = _entry_hud_items[item]
		var progress := clampf(inverse_lerp(base[4], base[5], time), 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - progress, 3.0)
		item.position = base[0] + base[1] * (1.0 - eased) + base[2] * (4.0 * eased * (1.0 - eased))
		item.modulate.a = base[3] * smoothstep(0.0, 1.0, progress)


func _restore_entry_hud() -> void:
	_slide_entry_hud(ENTRY_HUD_END_SEC)
	_entry_hud_items.clear()


func _launch_after_guide_click() -> void:
	if _train_entry == TrainEntry.GUIDE:
		_train_entry = TrainEntry.NONE
		_entry_art.hide()
		_entry_window.hide()
		_tutorial_overlay.reset()
		start_locked = true
		start_button.disabled = true
		_level_button.disabled = true
		game_state = GameState.STARTING
		_prepare_formal_start()
		_begin_running_after_gate()
		return
	if _should_show_pre_run_equipment_check():
		_run_pre_run_equipment_check()
		return
	_begin_start_gate_sequence()


func _original(parent: Node, id: String, x: float, y: float) -> TextureRect:
	var tex := TextureRect.new()
	tex.texture = PSD.tex(id)
	tex.position = Vector2(x, y)
	if tex.texture != null:
		tex.size = tex.texture.get_size()
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tex)
	return tex


func _paper_canvas(layer: CanvasLayer):
	var paper := Paper.new()
	layer.add_child(paper)
	paper.size = Vector2(1323, 959)
	paper.scale = Vector2(1040.0 / 1052.0, 720.0 / 700.0)
	paper.position = -Vector2(125, 107) * paper.scale
	paper.apply_font()
	return paper


func _hud_pos(x: float, y: float) -> Vector2:
	return Vector2((x - 125) * 1040.0 / 1052.0 * 959.0 / 720.0 - 31.1111, (y - 107) * 959.0 / 700.0)


func _hud_size(w: float, h: float) -> Vector2:
	return Vector2(w * 1040.0 / 1052.0 * 959.0 / 720.0, h * 959.0 / 700.0)


func _ready() -> void:
	var chart_path := _level_slot_source(1)
	if get_tree().has_meta("shift_slot") and int(get_tree().get_meta("shift_slot")) != 1:
		chart_path = CHART_PATH
	var loaded: ChartReader.LoadResult = ChartReader.load_from_file(chart_path)
	if not loaded.ok and chart_path != CHART_PATH:
		push_warning("保存的谱面无法读取，已载入随游戏附带的谱面。")
		loaded = ChartReader.load_from_file(CHART_PATH)
	if loaded.ok and loaded.data != null:
		chart = loaded.data
		print("[LEVEL1] 谱面已加载：%s（%d 个节点 / %d 部件）" % [
			chart.station_name, chart.nodes.size(), chart.track_props.size()
		])
	else:
		print("[LEVEL1] 谱面加载失败：%s" % "；".join(loaded.errors))
	for warning: String in loaded.warnings:
		print("[LEVEL1] 谱面警告：%s" % warning)

	feel_tuning = FeelTuningScript.new()
	if chart != null:
		feel_tuning.judge_window_sec = chart.timing.judge_window_sec
		feel_tuning.note_lead_time_sec = chart.timing.note_lead_time_sec
		feel_tuning.audio_offset_sec = chart.audio_offset_sec
	if load_saved_feel_tuning:
		feel_tuning.load_from_file()

	perspective_config = PerspectiveMathLib.PerspectiveConfig.new()
	perspective_config.load_from_file()
	if chart != null and not chart.perspective.is_empty():
		perspective_config.apply_dict(chart.perspective)

	var report: ManifestReader.ValidationReport = ManifestReader.validate_manifest(MANIFEST_PATH)
	print("[LEVEL1] 资源清单：\n%s" % ManifestReader.format_report(report))

	_assemble_stage()
	_actor_y = world_view.get_node("SwitchmanLayer").position.y
	_actor_base_pos = world_view.get_node("SwitchmanLayer").position
	_build_hud(_get_control(_get_layer("HudLayer", 10), "HudRoot"))
	blackout_rect = _add_rect(_get_layer("BlackoutLayer", 20), "BlackoutRect", Color.TRANSPARENT)
	pause_overlay = _get_layer("PauseOverlayLayer", 25)
	result_overlay = _get_layer("ResultOverlayLayer", 30)
	_build_pause_overlay()
	_build_result_overlay()
	_build_tool_overlays()
	_build_slot_customize_panel()

	var duration: float = audio_clock.get_duration_sec()
	world_view.apply_perspective_config(perspective_config)
	map_tracker.configure_from_chart(chart, duration)
	chart_editor.bind_chart(chart, duration)
	chart_editor.rail_example_requested.connect(_load_rail_example)
	chart_editor.rail_world_pick.connect(func(position: Vector2) -> void:
		var point := world_view.project_orbit_ground(position)
		if point.is_finite():
			chart_editor._rail_panel.pick_world_track(point))
	chart_editor.set_rail_slot_order(track_slots.get_slot_order())
	track_slots.slot_config_changed.connect(func() -> void: chart_editor.set_rail_slot_order(track_slots.get_slot_order()))
	chart_editor.bind_perspective_config(perspective_config)
	_apply_feel_tuning(feel_tuning)
	_apply_idle_state()
	_explicit_boarding = get_tree().has_meta("shift_slot")
	if get_tree().has_meta("first_departure"):
		get_tree().remove_meta("first_departure")
	if _explicit_boarding:
		_select_level.call_deferred(int(get_tree().get_meta("shift_slot")))
		get_tree().remove_meta("shift_slot")
	elif developer():
		_show_level_picker.call_deferred()
	var factor := 720.0/959.0
	world_view.scale = Vector2.ONE*factor
	world_view.position.x = (1040.0-1323.0*factor)/2.0
	for child in get_children():
		if child is CanvasLayer and child != pause_overlay and child != result_overlay and child.name != "TutorialOverlayLayer":
			child.scale = Vector2.ONE*factor
			child.offset.x = world_view.position.x
	_restart_cover = _screen_rect(_get_layer("RestartTransitionLayer", 40), "RestartCover")
	_restart_cover.color = Color(0.0, 0.0, 0.0, 0.0)
	_restart_cover.hide()
	_result_cover = ResultTransition.new()
	_result_cover.name = "ResultBlackout"
	_get_layer("ResultTransitionLayer", 38).add_child(_result_cover)
	_build_departure_layer()
	_build_item_and_unlock_overlays()
	_build_v2_overlays()
	_configure_event_director(false)
	if not _explicit_boarding and not developer():
		_begin_first_boarding_if_pending()


func _assemble_stage() -> void:
	audio_clock = get_node_or_null("AudioClock") as AudioClockScript
	if audio_clock == null:
		audio_clock = AudioClockScript.new()
		audio_clock.name = "AudioClock"
		add_child(audio_clock)
	# 先处理音频时钟，避免发车那一帧的抬杆用时计入谱面。
	audio_clock.process_priority = process_priority - 1

	var fallback_duration_sec: float = 24.0
	var bgm_path: String = ""
	var audio_offset_sec: float = 0.0
	if chart != null:
		bgm_path = chart.bgm_path
		audio_offset_sec = chart.audio_offset_sec
		fallback_duration_sec = chart.get_effective_duration_sec(24.0)
	audio_clock.setup(bgm_path, fallback_duration_sec, audio_offset_sec)
	audio_clock.track_finished.connect(_on_track_finished)

	world_view = get_node_or_null("WorldStageView") as WorldStageViewScript
	if world_view == null:
		world_view = WorldStageViewScript.new()
		world_view.name = "WorldStageView"
		add_child(world_view)


func _get_layer(node_name: String, layer_index: int) -> CanvasLayer:
	var canvas: CanvasLayer = get_node_or_null(NodePath(node_name)) as CanvasLayer
	if canvas == null:
		canvas = CanvasLayer.new()
		canvas.name = node_name
		add_child(canvas)
	canvas.layer = layer_index
	return canvas


func _get_control(parent: Node, node_name: String) -> Control:
	var control: Control = parent.get_node_or_null(NodePath(node_name)) as Control
	if control == null:
		control = Control.new()
		control.name = node_name
		parent.add_child(control)
	control.size = VIEWPORT_SIZE
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return control


func _segment_hud(seq: RefCounted, t: float, puzzle: bool, event: Dictionary, preview: bool) -> void:
	if _is_monorail_mode():
		if is_instance_valid(song_art):
			song_art.position.y = song_start.y
			song_art.modulate.a = 1.0
		_station_label.position.y = _hud_pos(351, 129).y
		pause_button.position.y = _hud_pos(165, 148).y
		_station_label.modulate.a = 1.0
		pause_button.modulate.a = 1.0
		if not preview:
			pause_button.disabled = game_state == GameState.STARTING
		return
	var compact: bool = puzzle or seq.mode_at(t) == "free"
	var visibility := 0.0 if compact else 1.0
	var half: float = seq.slot_step(chart.get_beat_sec(), event) * 0.5
	var latest := -1.0
	for interval in seq.modes:
		for at in [interval.start, interval.end]:
			if at <= t and at > latest:
				latest = at
	for item in seq.active_events():
		if not item.get("puzzle", false):
			continue
		for at in [int(item.show_tick) * seq.STEP - seq.slot_step(chart.get_beat_sec(), item) * 0.5, int(item.break_tick) * seq.STEP]:
			if at <= t and at > latest:
				latest = at
				half = seq.slot_step(chart.get_beat_sec(), item) * 0.5
	if latest > 0 and t - latest < half:
		var before := latest - 0.0001
		var prior: bool = seq.mode_at(before) in ["free", "puzzle"] or seq.show_event(before).get("puzzle", false)
		if prior != compact:
			visibility = lerpf(0.0 if prior else 1.0, visibility, smoothstep(0, half, t - latest))
	if is_instance_valid(song_art):
		song_art.position.y = song_start.y - (1.0 - visibility) * 188
		song_art.modulate.a = visibility
	_station_label.position.y = _hud_pos(351, 129).y - (1.0 - visibility) * 230
	pause_button.position.y = _hud_pos(165, 148).y - (1.0 - visibility) * 230
	for part in [_station_label, pause_button, combo_label, rhythm_chart]:
		part.modulate.a = visibility
	_b1_chart_art.modulate.a = visibility
	if not preview:
		pause_button.disabled = visibility < 0.1 or game_state == GameState.STARTING


func _build_hud(hud: Control) -> void:
	_hud_root = hud
	var top_bar: TextureRect = _add_texture(hud, "TopBar", HUD_PATH + "ui_top_bar_bg.png", Rect2(20, 16, 340, 72))
	pause_button = _add_texture_button(
		hud, "PauseButton", HUD_PATH + "ui_pause_btn.png", Rect2(29, 25, 54, 54)
	)
	pause_button.texture_normal = PSD.tex("orig73")
	pause_button.tooltip_text = "暂停"
	pause_button.pressed.connect(toggle_pause)
	_station_label = _add_label(hud, "StationLabel", _station_name(), Rect2(94, 16, 258, 72), 28)
	_level_button = _add_text_button(hud, "SelectLevel", "选关", Rect2(553, 20, 73, 34), _show_level_picker, 16)
	_level_button.focus_mode = Control.FOCUS_NONE
	speed_label = _add_label(hud, "SpeedLabel", "", Rect2(24, 108, 185, 46), 30)
	var editor_button: Button = _add_text_button(
		hud, "EditorToggleButton", "制谱 F2", Rect2(372, 20, 82, 34), toggle_chart_editor, 16
	)
	var tuning_button: Button = _add_text_button(
		hud, "TuningToggleButton", "调参 F3", Rect2(460, 20, 82, 34), toggle_tuning_panel, 16
	)
	var slots_cfg_button: Button = _add_text_button(
		hud, "SlotsConfigButton", "槽位配置", Rect2(372, 58, 170, 28), toggle_slot_customize_panel, 14
	)
	editor_button.focus_mode = Control.FOCUS_NONE
	tuning_button.focus_mode = Control.FOCUS_NONE
	slots_cfg_button.focus_mode = Control.FOCUS_NONE

	metronome = MetronomeControlScript.new()
	_place(hud, metronome, "MetronomeControl", Rect2(554, 16, 248, 146))
	metronome.hide()

	map_tracker = hud.get_node_or_null("MapTrackerControl") as MapTrackerControlScript
	if map_tracker == null:
		map_tracker = MapTrackerControlScript.new()
		_place(hud, map_tracker, "MapTrackerControl", Rect2(24, 162, 168, 178))
	blue_lever = hud.get_node_or_null("BlueLeverControl") as BlueLeverControlScript
	if blue_lever == null:
		blue_lever = BlueLeverControlScript.new()
		_place(hud, blue_lever, "BlueLeverControl", Rect2(20, 410, 160, 360))
	blue_lever.lever_state_changed.connect(_on_lever_state_changed)
	blue_lever.lever_triggered.connect(_on_lever_triggered)

	track_slots = hud.get_node_or_null("TrackSlotsControl") as TrackSlotsControlScript
	if track_slots == null:
		track_slots = TrackSlotsControlScript.new()
		_place(hud, track_slots, "TrackSlotsControl", Rect2(340, 816, 640, 126))
	rhythm_chart = hud.get_node_or_null("RhythmChartControl") as RhythmChartControlScript
	if rhythm_chart == null:
		rhythm_chart = RhythmChartControlScript.new()
		_place(hud, rhythm_chart, "RhythmChartControl", Rect2(1110, 200, 185, 560))

	combo_label = _add_label(hud, "ComboLabel", "", Rect2(1050, 674, 195, 42), 25, HORIZONTAL_ALIGNMENT_RIGHT)
	var scoreboard: Control = Control.new()
	scoreboard.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(hud, scoreboard, "ScoreboardPanel", Rect2(980, 64, 315, 76))
	_add_texture(scoreboard, "ScoreboardBackground", HUD_PATH + "ui_scoreboard_bg.png", Rect2(0, 0, 315, 76))
	score_label = _add_label(
		scoreboard, "ScoreLabel", "", Rect2(12, 0, 284, 76), 30, HORIZONTAL_ALIGNMENT_RIGHT
	)
	feedback_label = _add_label(
		hud, "FeedbackLabel", "", Rect2(900, 148, 395, 42), 24, HORIZONTAL_ALIGNMENT_RIGHT
	)
	_prop_feedback_label = _add_label(
		hud, "TrackPropFeedback", "", Rect2(378, 148, 506, 42), 22, HORIZONTAL_ALIGNMENT_RIGHT
	)
	_prop_feedback_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	start_button = _add_texture_button(
		hud, "StartButton", START_PATH + "ui_start_btn_normal.png", Rect2(1126, 782, 164, 164)
	)
	start_button.texture_pressed = AssetProviderLib.load_texture(START_PATH + "ui_start_btn_pressed.png")
	start_button.texture_disabled = start_button.texture_pressed
	start_button.tooltip_text = "启动"
	start_button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	start_button.pressed.connect(start_level)
	for item in [top_bar,editor_button,tuning_button,slots_cfg_button,_level_button,scoreboard.get_node("ScoreboardBackground")]:
		item.hide()
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var skin := Paper.new()
	_skin = skin
	skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(skin)
	hud.move_child(skin,0)
	skin.scale = _hud_size(1, 1)
	skin.position = _hud_pos(0, 0)
	edge = skin.art(skin, "edge", Rect2(125, 807, 1052, 419))
	gate_arm = TextureRect.new()
	gate_hand = TextureRect.new()
	skin.add_child(gate_arm)
	skin.add_child(gate_hand)
	song_art = _original(skin, "song_base", 47, 14)
	song_start = song_art.position
	strip = _original(skin, "chart_base", 910, 0)
	_legacy_window = _original(skin, "full_border", 105, 72)
	stick = _original(skin, "lever22", 96, 392)
	stick.pivot_offset = Vector2(72, 396)
	var lever_glow := TextureRect.new()
	lever_glow.name = "LeverUnderlight"
	lever_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lever_glow.show_behind_parent = true
	lever_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lever_glow.position = stick.pivot_offset - Vector2(86, 60)
	lever_glow.size = Vector2(172, 120)
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(1, 1, 1, 0.48), Color(1, 1, 1, 0)])
	var glow_texture := GradientTexture2D.new()
	glow_texture.gradient = gradient
	glow_texture.fill = GradientTexture2D.FILL_RADIAL
	glow_texture.fill_from = Vector2(0.5, 0.5)
	glow_texture.fill_to = Vector2(1.0, 0.5)
	lever_glow.texture = glow_texture
	stick.add_child(lever_glow)
	var red := _original(skin, "key22", 996, 592)
	_red_button_art = red
	var pressed := _original(skin, "u21", 1053, 656)
	_pressed_button_art = pressed
	pressed.hide()
	start_button.pressed.connect(func():
		red.hide()
		pressed.show()
		get_tree().create_timer(1.0).timeout.connect(func():
			if is_instance_valid(red):
				pressed.hide()
				red.show()))
	map_tracker.position = _hud_pos(209, 356)
	map_tracker.size = _hud_size(142, 122)
	_station_label.add_theme_color_override("font_shadow_color",Color.WHITE)
	_station_label.add_theme_constant_override("shadow_outline_size",5)
	_station_label.add_theme_constant_override("shadow_offset_x",0)
	_station_label.add_theme_constant_override("shadow_offset_y",0)
	start_button.self_modulate.a = 0
	start_button.position = _hud_pos(1053, 656)
	start_button.size = _hud_size(144, 138)
	blue_lever.self_modulate.a = 0
	blue_lever.position = Vector2(-25,399)
	pause_button.position = _hud_pos(165, 148)
	pause_button.size = _hud_size(50, 49)
	_station_label.position = _hud_pos(351, 129)
	_station_label.size = _hud_size(151, 59)
	_station_label.add_theme_font_size_override("font_size", 21)
	_station_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_station_label.clip_text = true
	_station_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	speed_label.position = _hud_pos(236, 278)
	rhythm_chart.position = _hud_pos(960, 166)
	rhythm_chart.size = _hud_size(155, 438)
	track_slots.position = _hud_pos(215, 630)
	track_slots.size = _hud_size(811, 177)
	b1_speed.kind = "speed"
	b1_combo.kind = "num"
	for pair in [[speed_label, b1_speed], [combo_label, b1_combo]]:
		pair[0].add_child(pair[1])
		pair[1].mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair[0].self_modulate.a = 0.0
	combo_label.position = _hud_pos(1010, 600)
	speed_label.clip_contents = false
	b1_speed.position = Vector2.ZERO
	b1_speed.z_index = 2
	b1_combo.position = Vector2.ZERO
	b1_speed.scale = _hud_size(1, 1)
	b1_combo.scale = _hud_size(1, 1)
	_hud_anim_targets = {
		"top_bar": [top_bar, pause_button, _station_label, editor_button, tuning_button, slots_cfg_button],
		"left_panel": [speed_label, map_tracker, blue_lever],
		"bottom_slots": [track_slots],
		"right_panel": [combo_label, scoreboard, rhythm_chart, start_button],
	}
	_build_b1_presentation()
	_editor_hud_controls = [
		_b1_exterior, _driving_burn, skin, top_bar, pause_button, _station_label, editor_button, tuning_button, slots_cfg_button,
		combo_label, scoreboard, track_slots, start_button, blue_lever, _level_button,
	]


func _style_pause_button() -> void:
	if pause_button.texture_normal == null:
		return
	var image: Image = pause_button.texture_normal.get_image()
	if image == null or image.is_empty():
		return
	image = image.duplicate() as Image
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var backing := Color("#294957")
	var glyph := Color("#e2f9ff")
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			var pixel: Color = image.get_pixel(x, y)
			# Use the source contrast to separate the two bars from the circular backing.
			var tint: Color = backing.lerp(glyph, smoothstep(0.24, 0.40, pixel.get_luminance()))
			# The source artwork's body peaks at an alpha of 80/255.
			tint.a = clampf(pixel.a * (255.0 / 80.0), 0.0, 1.0)
			image.set_pixel(x, y, tint)
	pause_button.texture_normal = ImageTexture.create_from_image(image)
	pause_button.texture_disabled = pause_button.texture_normal


func _build_tool_overlays() -> void:
	tuning_panel = TuningPanelControlScript.new()
	tuning_panel.name = "TuningPanelControl"
	tuning_panel.f3_shortcut_enabled = false
	_get_layer("TuningOverlayLayer", 28).add_child(tuning_panel)
	tuning_panel.bind_config(feel_tuning)
	tuning_panel.tuning_changed.connect(_on_feel_tuning_changed)
	tuning_panel.panel_closed.connect(_on_tuning_panel_closed)

	chart_editor = ChartEditorOverlayScript.new()
	chart_editor.name = "ChartEditorOverlay"
	_get_layer("EditorOverlayLayer", 35).add_child(chart_editor)
	chart_editor.set_editor_active(false)
	chart_editor.editor_closed.connect(_on_chart_editor_closed)
	chart_editor.scrub_time_changed.connect(_on_editor_scrub_time_changed)
	chart_editor.play_state_changed.connect(_on_editor_play_state_changed)
	chart_editor.chart_changed.connect(_on_editor_chart_changed)
	chart_editor.track_prop_offset_changed.connect(world_view.set_track_prop_offset)
	chart_editor.rose_preview_changed.connect(func() -> void:
		if editor_mode_active:
			_sync_rail_views(chart_editor.get_current_time(), true))
	chart_editor.save_requested.connect(_on_editor_save_requested)
	chart_editor.bgm_imported.connect(_on_editor_bgm_imported)
	chart_editor.perspective_changed.connect(_on_editor_perspective_changed)
	if chart_editor.has_signal("event_preview_requested"):
		chart_editor.connect("event_preview_requested", _on_editor_event_preview_requested)

	_event_director = LevelEventDirectorScript.new()
	_event_director.name = "LevelEventDirector"
	add_child(_event_director)
	_event_director.event_control_changed.connect(_on_event_control_changed)
	_event_director.mini_story_requested.connect(_on_mini_story_requested)
	_event_director.event_finished.connect(_on_director_event_finished)
	_event_director.ending_requested.connect(_on_director_ending_requested)

	_tutorial_overlay = TutorialGuideOverlayScript.new()
	_get_layer("TutorialOverlayLayer", 24).add_child(_tutorial_overlay)


func _build_slot_customize_panel() -> void:
	var layer: CanvasLayer = _get_layer("SlotConfigOverlayLayer", 29)
	_slot_icon_names.load(SLOT_ICON_NAMES_PATH)
	_slot_custom_panel = PanelContainer.new()
	_slot_custom_panel.name = "SlotCustomizePanel"
	_slot_custom_panel.position = Vector2(231.5, 460.0)
	_slot_custom_panel.size = Vector2(860.0, 348.0)
	_slot_custom_panel.visible = false
	_slot_custom_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.055, 0.115, 0.175, 0.96)
	st.border_color = Color("#5be5ff")
	st.set_border_width_all(2)
	st.set_corner_radius_all(8)
	_slot_custom_panel.add_theme_stylebox_override("panel", st)
	layer.add_child(_slot_custom_panel)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	_slot_custom_panel.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	pad.add_child(vbox)

	var title := Label.new()
	title.text = "底部 4 选轨槽自定义（修改贴图 & 调换顺序）"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color("#5be5ff"))
	vbox.add_child(title)

	var hint := Label.new()
	hint.text = "槽号按屏幕位置从左到右排列，图标调序后指针仍按 1→2→3→4 循环。"
	vbox.add_child(hint)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	vbox.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)

	_slot_custom_rows.clear()
	_slot_custom_previews.clear()
	for i: int in range(TrackSlotsControlScript.SLOT_COUNT):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		rows.add_child(row)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.custom_minimum_size.y = 36.0
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 13)
		# Keep the preview inside the label so the row's button order stays stable.
		var label_padding := StyleBoxEmpty.new()
		label_padding.content_margin_left = 44.0
		lbl.add_theme_stylebox_override("normal", label_padding)
		row.add_child(lbl)
		_slot_custom_rows.append(lbl)

		var preview := TextureRect.new()
		preview.name = "SlotIconPreview"
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_child(preview)
		preview.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
		preview.offset_top = -18.0
		preview.offset_right = 36.0
		preview.offset_bottom = 18.0
		_slot_custom_previews.append(preview)

		var left_btn := Button.new()
		left_btn.text = "← 左移"
		left_btn.focus_mode = Control.FOCUS_NONE
		left_btn.disabled = (i == 0)
		left_btn.pressed.connect(func() -> void:
			track_slots.swap_slots(i, i - 1)
			_save_slot_customization()
		)
		row.add_child(left_btn)

		var right_btn := Button.new()
		right_btn.text = "右移 →"
		right_btn.focus_mode = Control.FOCUS_NONE
		right_btn.disabled = (i == TrackSlotsControlScript.SLOT_COUNT - 1)
		right_btn.pressed.connect(func() -> void:
			track_slots.swap_slots(i, i + 1)
			_save_slot_customization()
		)
		row.add_child(right_btn)

		var cycle_btn := Button.new()
		cycle_btn.text = "切换内置贴图"
		cycle_btn.focus_mode = Control.FOCUS_NONE
		cycle_btn.pressed.connect(func() -> void:
			track_slots.cycle_slot_builtin_texture(i)
			_save_slot_customization()
		)
		row.add_child(cycle_btn)

		var browse_btn := Button.new()
		browse_btn.text = "选择图片…"
		browse_btn.focus_mode = Control.FOCUS_NONE
		browse_btn.pressed.connect(func() -> void:
			_slot_custom_target_idx = i
			_slot_custom_dialog.popup_centered(Vector2i(720, 480))
		)
		row.add_child(browse_btn)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	vbox.add_child(footer)
	var reset_btn := Button.new()
	reset_btn.name = "ResetSlotConfiguration"
	reset_btn.text = "恢复默认顺序与贴图"
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.pressed.connect(func() -> void:
		track_slots.reset_slot_config()
		_save_slot_customization()
	)
	footer.add_child(reset_btn)

	var close_btn := Button.new()
	close_btn.text = "完成并关闭"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(func() -> void: _slot_custom_panel.visible = false)
	footer.add_child(close_btn)

	_slot_custom_status = Label.new()
	vbox.add_child(_slot_custom_status)

	_slot_custom_dialog = FileDialog.new()
	_slot_custom_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_slot_custom_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_slot_custom_dialog.filters = PackedStringArray(["*.png, *.webp, *.jpg, *.jpeg ; 贴图图片"])
	_slot_custom_dialog.file_selected.connect(func(path: String) -> void:
		var err: Error = track_slots.import_slot_texture(_slot_custom_target_idx, path)
		if err == OK:
			var slot_id: int = track_slots.get_slot_order()[_slot_custom_target_idx]
			var stored_file: String = track_slots.get_slot_texture_path(_slot_custom_target_idx).get_file()
			_slot_icon_names.set_value(str(slot_id), stored_file, path.get_file())
			var name_error: Error = _slot_icon_names.save(SLOT_ICON_NAMES_PATH)
			_save_slot_customization()
			if name_error != OK:
				_slot_custom_status.text += " · 文件名保存失败（%s）" % error_string(name_error)
		else:
			_slot_custom_status.text = "无法导入图片（%s）" % error_string(err)
	)
	layer.add_child(_slot_custom_dialog)
	_refresh_slot_customize_panel()


func toggle_slot_customize_panel() -> void:
	if _slot_custom_panel == null:
		return
	_slot_custom_panel.visible = not _slot_custom_panel.visible
	if _slot_custom_panel.visible:
		_refresh_slot_customize_panel()


func _refresh_slot_customize_panel() -> void:
	if track_slots == null or _slot_custom_rows.size() != TrackSlotsControlScript.SLOT_COUNT:
		return
	var order: Array[int] = track_slots.get_slot_order()
	for i: int in range(TrackSlotsControlScript.SLOT_COUNT):
		var path: String = track_slots.get_slot_texture_path(i)
		var tex_name: String = path.get_file()
		var builtin: int = TrackSlotsControlScript.DEFAULT_ICON_PATHS.find(path)
		if builtin >= 0:
			tex_name = "内置#%d" % (builtin + 1)
		elif path.begins_with(TrackSlotsControlScript.CUSTOM_ICON_DIR + "/"):
			tex_name = str(_slot_icon_names.get_value(str(order[i]), tex_name, tex_name))
		_slot_custom_rows[i].text = "位置 %d · 原槽#%d (%s)" % [i + 1, order[i], tex_name]
		_slot_custom_previews[i].texture = track_slots.get_slot_texture(i)


func _save_slot_customization() -> void:
	var err: Error = track_slots.save_slot_config()
	_slot_custom_status.text = "配置已保存" if err == OK else "保存失败（%s）" % error_string(err)
	_refresh_slot_customize_panel()


const Paper = preload("res://scripts/psd_room_art.gd")
const Saves = preload("res://scripts/core/progress_store.gd")
var edge: TextureRect
var strip: TextureRect
var stick_motion: Tween
var stick: TextureRect
var gate_arm: TextureRect
var gate_hand: TextureRect
var _actor_y := 0.0
var failed := false
var countdown := false
var idle_pause := false
var retry: Button
var return_btn: Button
var reset_btn: Button
var calibration: Label
var tick: TextureRect
var calibrating := false
var count_label: Label
var offset_ms := 0
var beat_start := 0
var exit_confirm: Control

func _home(reset := false, commit_result := false):
	if _restarting:
		return
	if commit_result and not failed and not _is_preview_event_run:
		_commit_chapter_progress_if_needed()
	if reset:
		var data := Saves.load_progress()
		data.opening_seen = false
		data.pending_return_home = false
		if Saves.save_progress(data) != OK: return
		get_tree().set_meta("restart_day",true)
	get_tree().change_scene_to_file("res://scenes/duty_room.tscn")

func _page(layer:CanvasLayer,id:String):
	var page := Paper.new()
	layer.add_child(page)
	page.size = Vector2(1040,720)
	page.apply_font()
	page.blend(page.paint(page,"A65"),"exclusion")
	page.paint(page,id)
	return page

func _build_pause_overlay() -> void:
	if AudioServer.get_bus_index("SFX") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count-1,"SFX")
	_add_pause_blur_pass("BlurHorizontal", Vector2.RIGHT, 0.0)
	_add_pause_blur_pass("BlurVertical", Vector2.DOWN, 0.18)
	# The existing exclusion artwork should sample the finished blur.
	_copy_pause_back_buffer()
	var page = _paper_canvas(pause_overlay)
	_pause_overlay_root = page
	page.gui_input.connect(_on_pause_background_input)
	_original(page, "res12", 362, 0)
	_original(page, "pause_ink", 414, 130)
	_original(page, "res10", 415, 690)
	_original(page, "res9", 506, 581)
	page.hit(page, "退出", Rect2(404, 722, 89, 55), func(): exit_confirm.show())
	page.hit(page, "返回", Rect2(495, 722, 99, 55), toggle_pause)
	page.hit(page, "重开", Rect2(405, 774, 196, 32), _show_continue_confirm)
	for row in 2:
		var bus := 0 if row == 0 else AudioServer.get_bus_index("SFX")
		if bus < 0: continue
		var dots: Array[TextureRect] = []
		for i in 3:
			var xy: Vector2 = [[Vector2(469, 125), Vector2(506, 123), Vector2(548, 126)], [Vector2(467, 191), Vector2(504, 190), Vector2(549, 191)]][row][i]
			var dot := _original(page, "dot%d%d" % [row, i], xy.x, xy.y)
			dots.append(dot)
			dot.visible = i == roundi(db_to_linear(AudioServer.get_bus_volume_db(bus)) * 2)
			page.hit(page, "音量", Rect2(xy - Vector2(2, 4), Vector2(36, 36)), func():
				for j in dots.size():
					dots[j].visible = (j == i)
				AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(0.0001, i * 0.5))))
	tick = _original(page, "fallnote", 453, 281)
	_original(page, "ms", 563, 417)
	calibration = _add_label(page, "Offset", "", Rect2(496, 414, 68, 38), 21, HORIZONTAL_ALIGNMENT_RIGHT)
	calibration.add_theme_constant_override("outline_size", 0)
	calibration.hide()
	offset_digits.kind = "offset"
	offset_digits.position = Vector2(565, 420)
	offset_digits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(offset_digits)
	var cfg := ConfigFile.new()
	if cfg.load("user://offset.cfg")==OK: offset_ms = int(cfg.get_value("beat","ms",0))
	_adjust(0)
	page.hit(page, "－", Rect2(542, 464, 58, 52), _adjust.bind(-5))
	page.hit(page, "＋", Rect2(542, 362, 58, 52), _adjust.bind(5))
	var begin = page.hit(page, "开始", Rect2(448, 314, 86, 48), _beat, true)
	begin.add_theme_font_size_override("font_size", 19)
	count_label = _add_label(pause_overlay, "Count", "", Rect2(), 62, HORIZONTAL_ALIGNMENT_CENTER)
	count_label.theme = page.theme
	count_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	exit_confirm = page.overlay()
	page.paint(exit_confirm,"B61").position = Vector2(243,301)
	page.hit(exit_confirm,"退出并回到值班室？",Rect2(258,316,305,47),func():pass,true)
	page.hit(exit_confirm,"退出",Rect2(290,368,100,50),_home,true)
	page.hit(exit_confirm,"取消",Rect2(430,368,100,50),exit_confirm.hide,true)

func _screen_rect(layer: CanvasLayer, node_name: String) -> ColorRect:
	var rect := ColorRect.new()
	rect.name = node_name
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return rect

func _copy_pause_back_buffer() -> void:
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	pause_overlay.add_child(copy)

func _add_pause_blur_pass(node_name: String, axis: Vector2, tint: float) -> void:
	_copy_pause_back_buffer()
	var rect := _screen_rect(pause_overlay, node_name)
	var material := ShaderMaterial.new()
	material.shader = PauseBlurShader
	material.set_shader_parameter("blur_axis", axis)
	material.set_shader_parameter("tint_alpha", tint)
	rect.material = material

func _adjust(delta_ms:int):
	offset_ms = clampi(offset_ms+delta_ms,-500,500)
	calibration.text = "%+d" % offset_ms
	offset_digits.set_value(offset_ms)
	audio_clock.set_audio_offset(chart.audio_offset_sec+offset_ms*0.001)
	var cfg := ConfigFile.new()
	cfg.set_value("beat","ms",offset_ms)
	cfg.save("user://offset.cfg")

func _on_pause_background_input(event: InputEvent) -> void:
	if not calibrating or exit_confirm.visible or (_continue_confirm_root != null and _continue_confirm_root.visible):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_tap()
		_pause_overlay_root.accept_event()


func _tap() -> void:
	_adjust(Time.get_ticks_msec() - beat_start - 1000 - offset_ms)

func _beat():
	if calibrating or countdown or _restarting: return
	calibrating = true
	beat_start = Time.get_ticks_msec()
	var last := -1
	while calibrating and pause_overlay.visible:
		var elapsed := Time.get_ticks_msec()-beat_start
		tick.position.y = 281+389*clampf(elapsed/1000.0,0,1)
		var beat := floori(elapsed/500.0)
		if beat > last and beat <= 2:
			audio_clock.play_metronome_tick(beat==2,-4.0,true)
			last = beat
		if elapsed >= 1450: break
		await get_tree().process_frame
	tick.position.y = 281
	calibrating = false

func _build_result_overlay() -> void:
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	result_overlay.add_child(copy)
	var background := _screen_rect(result_overlay, "ResultGrayscaleBackground")
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/level1/result_grayscale.gdshader")
	background.material = material
	var page = _paper_canvas(result_overlay)
	_result_overlay_root = page
	page.add_child(receipt)
	receipt.size = page.size
	receipt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_panel = receipt
	for a in [["res19", 362, 0], ["res18", 293, 131], ["res17", 406, 228], ["res15", 397, 589]]:
		_original(receipt, a[0], a[1], a[2])
	receipt_numbers.clear()
	for xy in [[492, 445, 94], [536, 489, 59], [536, 520, 59], [536, 553, 59]]:
		var number = preload("res://scripts/level1/b1_digits.gd").new()
		number.kind = "result"
		number.position = Vector2(xy[0], xy[1])
		number.size = Vector2(xy[2], 30)
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		receipt.add_child(number)
		receipt_numbers.append(number)
	receipt.add_child(badge)
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_SCALE
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.hide()
	result_footer = _original(receipt, "res13", 507, 697)
	return_btn = page.hit(receipt, "返回", Rect2(503, 689, 132, 109), _home.bind(false, true))
	retry = page.hit(receipt, "重来", Rect2(405, 590, 96, 106), _show_continue_confirm)
	retry.tooltip_text = "重新开始"
	reset_btn = page.hit(receipt, "回到当天开始", Rect2(402, 236, 176, 83), _home.bind(true, false))
	reset_btn.tooltip_text = "回到当天开始"
	_level4_loop_btn = page.hit(receipt, "进入多周目", Rect2(648, 706, 180, 54), _on_enter_multi_loop_pressed, true)
	_level4_loop_btn.add_theme_color_override("font_color", Color("#202938"))
	_level4_loop_btn.hide()
	page.add_child(fail_sheet)
	fail_sheet.size = page.size
	_original(fail_sheet, "40", 352, 385)
	result_details = _add_label(fail_sheet, "Result", "", Rect2(375, 403, 530, 82), 27, HORIZONTAL_ALIGNMENT_CENTER)
	fail_retry = page.hit(fail_sheet, "重来", Rect2(423, 489, 154, 59), _show_continue_confirm, true)
	fail_home = page.hit(fail_sheet, "回到当天开始", Rect2(613, 489, 225, 59), _home.bind(true, false), true)
	fail_sheet.hide()

func _show_receipt(grade: String) -> void:
	fail_sheet.hide()
	receipt.show()
	var values := [score, miss_count, wrong_count, max_combo]
	for i in values.size():
		if i < receipt_numbers.size():
			receipt_numbers[i].set_value(maxi(0, values[i]))
	var resolved_grade := grade if grade in ["A", "B", "D"] else "D"
	badge.texture = PSD.tex("grade" + resolved_grade)
	if badge.texture != null:
		badge.size = badge.texture.get_size()
	badge.position = Vector2({"A": 407, "B": 389, "D": 378}[resolved_grade], 585)
	badge.show()

func _fail(reason: String = "列车坠落"):
	failed = true
	game_state = GameState.FINISHED
	audio_clock.stop_and_reset()
	blue_lever.set_input_enabled(false)
	pause_button.disabled = true
	world_view.hide()
	receipt.hide()
	fail_sheet.show()
	if fail_home != null:
		fail_home.show()
	result_details.text = "%s\n要重新开始吗？" % reason
	return_btn.hide()
	if _level4_loop_btn != null:
		_level4_loop_btn.hide()
	retry.show()
	reset_btn.show()
	result_overlay.show()

func _station_name() -> String:
	if chart != null and chart.bgm_path == "res://assets/audio/bgm/level1_bgm.mp3":
		return "Mysterious\nleberch"
	return chart.station_name if chart != null else "花园路B1↑"


func _place(parent: Node, control: Control, node_name: String, bounds: Rect2) -> void:
	control.name = node_name
	control.position = bounds.position
	control.size = bounds.size
	parent.add_child(control)


func _add_rect(parent: Node, node_name: String, color: Color) -> ColorRect:
	var rect: ColorRect = parent.get_node_or_null(NodePath(node_name)) as ColorRect
	if rect == null:
		rect = ColorRect.new()
		_place(parent, rect, node_name, Rect2(Vector2.ZERO, VIEWPORT_SIZE))
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _add_texture(parent: Node, node_name: String, path: String, bounds: Rect2) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.texture = AssetProviderLib.load_texture(path)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(parent, rect, node_name, bounds)
	return rect


func _add_texture_button(parent: Node, node_name: String, path: String, bounds: Rect2) -> TextureButton:
	var button: TextureButton = TextureButton.new()
	button.texture_normal = AssetProviderLib.load_texture(path)
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_place(parent, button, node_name, bounds)
	return button


func _add_text_button(
	parent: Node, node_name: String, title: String, bounds: Rect2, action: Callable, font_size: int = 26
) -> Button:
	var button: Button = Button.new()
	button.text = title
	button.add_theme_font_size_override("font_size", font_size)
	_place(parent, button, node_name, bounds)
	button.pressed.connect(action)
	return button


func _add_label(
	parent: Node, node_name: String, title: String, bounds: Rect2,
	font_size: int, alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> Label:
	var label: Label = Label.new()
	label.text = title
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
	label.add_theme_constant_override("outline_size", 5)
	_place(parent, label, node_name, bounds)
	return label


func _apply_idle_state() -> void:
	if _result_cover != null:
		_result_cover.cancel()
	_cancel_departure()
	for child in get_children():
		if child is AudioStreamPlayer:
			Sfx.stop(child)
	_run_start_sec = 0.0
	_last_turn_section = ""
	_reset_train_entry()
	badge.hide()
	idle_pause = false
	calibrating = false
	tick.position.y = 281
	count_label.text = ""
	exit_confirm.hide()
	failed = false
	world_view.show()
	retry.hide()
	reset_btn.hide()
	if _level4_loop_btn != null:
		_level4_loop_btn.hide()
	return_btn.show()
	_adjust(0)
	game_state = GameState.IDLE
	start_locked = false
	gate_open_elapsed = 0.0
	gate_arm.show()
	gate_hand.show()
	gate_arm.modulate.a = 1.0
	gate_hand.modulate.a = 1.0
	start_button.disabled = chart == null or _level2_missing_chart
	_level_button.disabled = false
	pause_button.disabled = false
	pause_overlay.hide()
	result_overlay.hide()
	if _continue_confirm_root != null:
		_continue_confirm_root.hide()
	if _equip_check_root != null:
		_equip_check_root.hide()
	if _mini_story_root != null:
		_mini_story_root.hide()
	_equip_check_active = false
	_equip_check_done_for_run = false
	_mini_story_active = false
	_event_paused_train = false
	_event_paused_music = false
	_event_paused_chart = false
	_event_locked_input = false
	_used_trio_rescue_this_run = false
	_level4_ending_context.clear()
	_chapter_committed_this_run = false
	_is_preview_event_run = false
	if _tutorial_pointer_note != null:
		_tutorial_overlay.reset()
		_tutorial_pointer_note = null
	_reset_mirror_state()
	_mirror_returns.clear()
	if chart != null:
		for interval: Dictionary in chart.mirror_intervals():
			var split: Chart.TrackPropData = interval.split
			var closing: Chart.TrackPropData = interval["return"]
			if closing != null:
				_mirror_returns[split.id] = closing.id
			elif bool(split.ext.get("open_at_finish", false)):
				_mirror_returns[split.id] = ""
	_reset_monorail_state()
	if world_view != null:
		world_view.clear_rose_stains()
		world_view.sync_mirror_state(_mirror_state)
		world_view.set_monorail_mode(_is_monorail_mode())
	if _event_director != null:
		_event_director.reset_run()
	UiAnimatorScript.reset_overlay(_pause_overlay_root)
	UiAnimatorScript.reset_overlay(_result_overlay_root, _result_panel)
	result_details.text = ""
	resolved_ids.clear()
	resolved_prop_ids.clear()
	_rail_pending.clear()
	_rail_decisions.clear()
	_gap_fall_active = false
	_gap_fall_anchor = Vector3(INF, INF, INF)
	_free_mode_active = false
	_corridor = {}
	_reset_shop_item_run_state()
	world_view.set_orbit_fall(0.0)
	track_slots.hide()
	track_slots.set_rail_candidates([])
	rhythm_chart.show()
	if _route_map != null:
		_route_map.hide()
	world_view.set_orbit_preview(Rect2(0, 0, 1323, 959), Vector3(INF, INF, INF))
	score = 0
	combo = 0
	max_combo = 0
	hit_count = 0
	wrong_count = 0
	miss_count = 0
	prop_hit_count = 0
	prop_avoid_count = 0
	current_lane = 0
	feedback_remaining = 0.0
	last_feedback_text = ""
	feedback_label.text = ""
	feedback_label.hide()
	_prop_feedback_remaining = 0.0
	_prop_feedback_label.text = ""
	_prop_feedback_label.hide()
	blue_lever.set_input_enabled(false)
	blue_lever.reset_state()
	track_slots.reset_state()
	rhythm_chart.reset_state()
	map_tracker.reset_state()
	metronome.reset_state()
	world_view.reset_visuals()
	world_view.set_lever_visual(blue_lever.get_lever_state())
	world_view.sync_props(0.0, chart, resolved_ids, resolved_prop_ids)
	if chart != null:
		_sync_rail_views(0.0)
	hazard_timer = 0.0
	_set_hazard_state(HazardState.NORMAL)
	_update_score_labels()
	_set_speed(0.0)
	_apply_monorail_hud_layout()
	# T1: 常规 UI 稳态归位
	UiAnimatorScript.restore_base_positions(_hud_anim_targets)


func start_level() -> void:
	if _restarting or idle_pause or editor_mode_active or game_state != GameState.IDLE or start_locked or chart == null or _level2_missing_chart or _equip_check_active:
		return
	if is_instance_valid(_level_picker) and _level_picker.visible:
		return
	if _train_entry == TrainEntry.ARRIVAL:
		return
	if _train_entry == TrainEntry.GUIDE:
		_launch_after_guide_click()
		return
	if _first_boarding_pending and _active_slot == 1 and not _demo_mode:
		_begin_first_boarding_if_pending()
		return
	_launch_after_guide_click()


func _build_departure_layer() -> void:
	_departure_layer = _get_layer("DepartureLayer", 39)
	for bounds: Vector2 in [Vector2(0.0, 0.24), Vector2(0.76, 1.0)]:
		var side := _departure_mask()
		side.anchor_left = bounds.x
		side.anchor_right = bounds.y
		side.offset_left = 0.0
		side.offset_right = 0.0
		_departure_sides.append(side)
	_departure_cover = _departure_mask()
	_departure_cover.color.a = 0.0
	_departure_layer.hide()


func _departure_mask() -> ColorRect:
	var mask := ColorRect.new()
	mask.color = Color.BLACK
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_departure_layer.add_child(mask)
	mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return mask


func _begin_start_gate_sequence() -> void:
	start_locked = true
	start_button.disabled = true
	_level_button.disabled = true
	pause_button.disabled = true
	gate_open_elapsed = 0.0
	game_state = GameState.STARTING
	blue_lever.set_input_enabled(false)
	audio_clock.stop_and_reset()
	for child in get_children():
		if child is CanvasLayer and child != _departure_layer and child != _restart_cover.get_parent() and child.visible:
			_departure_hidden_layers.append(child)
			child.hide()
	for side in _departure_sides:
		side.show()
	_departure_cover.color.a = 0.0
	_departure_layer.show()
	_departure_pass = Sfx.play(self, "train_pass")
	_departure_chart = Chart.new()
	_departure_chart.rail_sequence.speed_mps = chart.rail_sequence.speed_mps
	_departure_chart.rail_sequence.make_single_track(DEPARTURE_DRIVE_SEC + 16.0)
	world_view.reset_visuals()
	world_view.get_node("SwitchmanLayer").hide()
	world_view.set_monorail_mode(false)
	world_view.set_orbit_preview(Rect2(-32, -1, 1387, 961), DEPARTURE_CAMERA_POSE,
		Vector2.ZERO, DEPARTURE_CAMERA_FOCUS_BEHIND)
	world_view.set_startup_gate_progress(1.0, false)
	world_view.sync_orbit(_departure_chart, 0.0, {}, {}, false, 0, true)


func _tick_starting(delta: float) -> void:
	gate_open_elapsed += maxf(delta, 0.0)
	var blackout_at := DEPARTURE_DRIVE_SEC + DEPARTURE_BLACK_SEC
	if not _departure_prepared:
		var fade := smoothstep(DEPARTURE_DRIVE_SEC, blackout_at, gate_open_elapsed)
		world_view.set_running_visual(true, delta)
		world_view.sync_orbit(_departure_chart, minf(gate_open_elapsed, blackout_at), {}, {}, false, 0, true)
		_departure_cover.color.a = fade
		if is_instance_valid(_departure_pass):
			_departure_pass.volume_db = linear_to_db(maxf(0.0001, 1.0 - fade))
		if gate_open_elapsed >= blackout_at:
			_prepare_formal_start()
			gate_open_elapsed = blackout_at
		return
	_departure_cover.color.a = 1.0 - smoothstep(blackout_at, blackout_at + DEPARTURE_REVEAL_SEC, gate_open_elapsed)
	if gate_open_elapsed >= STARTUP_GATE_DURATION_SEC:
		_begin_running_after_gate()


func _restore_departure_layers() -> void:
	for layer in _departure_hidden_layers:
		layer.show()
	_departure_hidden_layers.clear()


func _cancel_departure() -> void:
	Sfx.stop(_departure_pass)
	_departure_pass = null
	_departure_chart = null
	_departure_prepared = false
	_restore_departure_layers()
	if _departure_layer != null:
		_departure_layer.hide()


func _prepare_formal_start() -> void:
	Sfx.stop(_departure_pass)
	_departure_pass = null
	_departure_chart = null
	_departure_prepared = true
	_restore_departure_layers()
	for side in _departure_sides:
		side.hide()
	gate_arm.hide()
	gate_hand.hide()
	_run_start_sec = 0.0 if _uses_level1_route() else clampf(chart.start_time_sec, 0.0, audio_clock.get_duration_sec())
	if _run_start_sec >= audio_clock.get_duration_sec():
		_run_start_sec = 0.0
	audio_clock.seek_to(_run_start_sec)
	var sequence := chart.rail_sequence
	# Restore rail continuity across skipped puzzles without recording a judgment.
	for group: Dictionary in sequence.active_events():
		if int(group.pick_tick) * sequence.STEP < _run_start_sec:
			_rail_decisions[int(group.break_tick)] = "hit"
	for note: Chart.ChartNodeData in chart.route_notes(_forecast_route(_rail_decisions)):
		if note.time_sec < _run_start_sec:
			resolved_ids[note.id] = "skipped"
	for prop: Chart.TrackPropData in chart.track_props:
		if prop.time_sec < _run_start_sec:
			resolved_prop_ids[prop.id] = "skipped"
	for rose: Dictionary in _runtime_roses:
		if float(rose.time_sec) < _run_start_sec:
			_resolved_rose_ids[rose.id] = "skipped"
	if _is_monorail_mode():
		_level2_ctrl.seek_to_start(_run_start_sec, chart)
	else:
		var section := sequence.route_section(_run_start_sec, _rail_decisions)
		if float(section.get("start", 0)) * sequence.STEP < _run_start_sec:
			_last_turn_section = sequence.section_id(section)
		current_lane = int(section.get("from", 0))
		if sequence.sections.is_empty():
			for note in chart.nodes:
				if note.time_sec >= _run_start_sec:
					break
				if not Chart.is_startup_gate_part(note.part_id):
					current_lane = clampi(current_lane + (-1 if note.direction == "left" else 1), -1, 1)
		_update_drive_mode(_run_start_sec)
	world_view.reset_visuals()
	world_view.set_startup_gate_progress(1.0, false)
	world_view.set_scroll_phase_deterministic(_run_start_sec, chart)
	_set_speed(_drive_speed_kmh())
	_sync_views(_run_start_sec)


func _begin_running_after_gate() -> void:
	if game_state != GameState.STARTING:
		return
	_cancel_departure()
	game_state = GameState.RUNNING
	pause_button.disabled = false
	blue_lever.set_input_enabled(true)
	audio_clock.start(_run_start_sec)
	if _heliocentric_active:
		_show_star_opening_banner("???????")
	if game_state == GameState.RUNNING:
		_tick_gameplay(0.0)


func toggle_pause() -> void:
	if _train_entry != TrainEntry.NONE:
		return
	if countdown or _restarting: return
	if exit_confirm.visible:
		exit_confirm.hide()
		return
	if game_state == GameState.IDLE:
		idle_pause = not idle_pause
		pause_overlay.visible = idle_pause
		start_button.disabled = idle_pause
		return
	# 发车动画期间不切换暂停，闸门开完后才启用暂停按钮。
	if editor_mode_active or game_state == GameState.STARTING:
		return
	match game_state:
		GameState.RUNNING:
			game_state = GameState.PAUSED
			if track_slots.movement and track_slots.movement.is_running(): track_slots.movement.pause()
			audio_clock.set_paused(true)
			blue_lever.set_input_enabled(false)
			world_view.set_running_visual(false, 0.0)
			pause_overlay.show()
			UiAnimatorScript.play_overlay_show(self, _pause_overlay_root, null, 0.28, feel_tuning.ui_animations_enabled)
		GameState.PAUSED:
			calibrating = false
			countdown = true
			for number in [3,2,1]:
				count_label.text = str(number)
				await get_tree().create_timer(1.0).timeout
			count_label.text = ""
			countdown = false
			if track_slots.movement and track_slots.movement.is_valid(): track_slots.movement.play()
			game_state = GameState.RUNNING
			audio_clock.set_paused(false)
			blue_lever.set_input_enabled(true)
			pause_overlay.hide()
			UiAnimatorScript.reset_overlay(_pause_overlay_root)
			world_view.set_running_visual(true, 0.0)


func _restart_with_transition() -> void:
	if _restarting or countdown or exit_confirm.visible:
		return
	_restarting = true
	Sfx.stop(_departure_pass)
	_departure_pass = null
	calibrating = false
	audio_clock.stop_metronome_tick()
	_restart_cover.mouse_filter = Control.MOUSE_FILTER_STOP
	_restart_cover.color.a = 0.0
	_restart_cover.show()
	var transition := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	transition.tween_property(_restart_cover, "color:a", 1.0, 0.22)
	transition.tween_callback(restart_level)
	transition.tween_interval(0.14)
	transition.tween_property(_restart_cover, "color:a", 0.0, 0.24)
	await transition.finished
	if not is_instance_valid(self) or not is_inside_tree():
		return
	_restart_cover.hide()
	_restart_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_restarting = false


func restart_level() -> void:
	var was_editing: bool = editor_mode_active
	if was_editing:
		editor_mode_active = false
		editor_preview_playing = false
		chart_editor.set_editor_active(false)
		chart_editor.set_playing_state(false)
		map_tracker.configure_from_chart(chart, audio_clock.get_duration_sec())
	game_state = GameState.IDLE
	audio_clock.stop_and_reset()
	_apply_idle_state()
	_configure_event_director(false)
	if was_editing:
		_restore_hud_after_editor()
		_apply_b1_hud_layout()
		track_slots.reset_state()


func submit_lever_input(direction: String) -> void:
	if game_state == GameState.RUNNING:
		blue_lever.trigger_direction(direction)


func developer() -> bool:
	return OS.has_feature("authoring") or (OS.has_feature("editor") and "--authoring" in OS.get_cmdline_user_args())


func can_open_chart_editor() -> bool:
	return developer() or Saves.is_chart_editor_unlocked()


func _effective_judge_window_sec() -> float:
	if chart == null:
		return 0.28
	return chart.timing.judge_window_sec * (1.35 if _heliocentric_active else 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6 and developer() and game_state == GameState.IDLE and not editor_mode_active:
		get_viewport().set_input_as_handled()
		_start_demo()
		return
	if countdown or _equip_check_active: return
	if _heliocentric_cutscene_playing:
		return
	if _continue_confirm_root != null and _continue_confirm_root.visible:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_continue_confirm_root.hide()
		return
	if _mini_story_active and _mini_story_root != null and _mini_story_root.visible:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			get_viewport().set_input_as_handled()
			_on_mini_story_continue_pressed()
		return
	if _f2_unlock_root != null and _f2_unlock_root.visible:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_close_f2_unlock_modal()
		return
	if _heliocentric_window_active and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_SPACE, KEY_E, KEY_ENTER, KEY_KP_ENTER]:
			get_viewport().set_input_as_handled()
			_trigger_heliocentric_revive()
			return
	if event is InputEventKey and event.pressed and not event.echo and not pause_overlay.visible:
		if event.keycode == KEY_F5 and developer():
			get_viewport().set_input_as_handled()
			_show_level_picker()
			return
		if event.keycode == KEY_F2:
			get_viewport().set_input_as_handled()
			if can_open_chart_editor():
				toggle_chart_editor()
			else:
				_open_f2_unlock_modal()
			return
		if developer() and event.keycode == KEY_F3:
			get_viewport().set_input_as_handled()
			toggle_tuning_panel()
			return
	var pause_pressed: bool = (InputMap.has_action(&"pause_game") and event.is_action_pressed(&"pause_game")) \
		or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_P])
	if not editor_mode_active and pause_pressed \
			and game_state in [GameState.IDLE,GameState.STARTING, GameState.RUNNING, GameState.PAUSED]:
		get_viewport().set_input_as_handled()
		toggle_pause()
		return
	if _train_entry in [TrainEntry.ARRIVAL, TrainEntry.GUIDE]:
		if _train_entry == TrainEntry.GUIDE and event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			start_button.pressed.emit()
			get_viewport().set_input_as_handled()
		return
	if not editor_mode_active and game_state == GameState.RUNNING and not event.is_echo():
		if _event_locked_input:
			return
		var left_pressed: bool = (InputMap.has_action(&"steer_left") and event.is_action_pressed(&"steer_left")) \
			or (event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT, KEY_A])
		var right_pressed: bool = (InputMap.has_action(&"steer_right") and event.is_action_pressed(&"steer_right")) \
			or (event is InputEventKey and event.pressed and event.keycode in [KEY_RIGHT, KEY_D])
		if left_pressed:
			get_viewport().set_input_as_handled()
			submit_lever_input("left")
		elif right_pressed:
			get_viewport().set_input_as_handled()
			submit_lever_input("right")


func _input(_event: InputEvent) -> void:
	if _restarting or game_state == GameState.STARTING:
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _restarting:
		return
	_tutorial_overlay.visible = not (pause_overlay.visible or editor_mode_active or _mini_story_active or result_overlay.visible)
	if editor_mode_active:
		if editor_preview_playing:
			var time_sec: float = audio_clock.get_song_time_sec()
			scrub_to_time(time_sec, true, true)
			if not audio_clock.is_playing() or time_sec >= audio_clock.get_duration_sec():
				_stop_editor_preview()
		return
	if _tick_train_entry(delta):
		return
	match game_state:
		GameState.STARTING:
			_tick_starting(delta)
		GameState.RUNNING:
			_tick_gameplay(delta)
		GameState.FINISHED:
			_tick_finished(delta)
		GameState.IDLE:
			world_view.set_running_visual(false, delta)


func step_simulation(delta: float) -> void:
	if _restarting or editor_mode_active or not is_finite(delta) or delta < 0.0:
		return
	if _tick_train_entry(delta):
		return
	if game_state == GameState.STARTING:
		_tick_starting(delta)
		return
	if game_state == GameState.RUNNING:
		audio_clock.advance_for_test(delta)
		blue_lever.step_for_test(delta)
		if game_state == GameState.RUNNING:
			_tick_gameplay(delta)
			return
	if game_state == GameState.FINISHED:
		_tick_finished(delta)
	elif game_state == GameState.IDLE:
		world_view.set_running_visual(false, delta)
		blue_lever.step_for_test(delta)


func _tick_gameplay(delta: float) -> void:
	if _heliocentric_cutscene_playing or _mini_story_active:
		return
	var song_time: float = audio_clock.get_song_time_sec()
	if _event_director != null:
		_event_director.evaluate(song_time, _is_preview_event_run, _run_start_sec)
		_event_director.tick(delta)
	if _mini_story_active or _event_paused_train:
		world_view.set_running_visual(false, 0.0)
		return
	world_view.set_running_visual(true, delta)
	_advance_hazard(delta)
	if failed or _heliocentric_cutscene_playing: return
	_advance_mirror_merge(delta)
	_advance_feedback(delta)
	if _is_monorail_mode():
		_tick_monorail_dropoff(song_time, delta)
	else:
		_resolve_overdue_nodes(song_time)
		_resolve_rail_events(song_time)
		_update_drive_mode(song_time)
		_play_rail_turn_at(song_time)
		_update_tutorial_mirror_route(song_time)
		_resolve_track_props(song_time)
		_update_tutorial_mirror_route(song_time)
		_resolve_runtime_roses(song_time)
	# T1: 匀速巡航稳态速度显示
	_set_speed(_drive_speed_kmh())
	_sync_views(song_time, delta)
	if _show_level1_guide() or (not _uses_level1_route() and not _is_monorail_mode() and chart.rail_sequence.has_guide_hints):
		_update_tutorial_presentation(song_time)


func _tick_finished(delta: float) -> void:
	if failed: return
	world_view.set_running_visual(true, delta)
	_advance_mirror_merge(delta)
	_advance_feedback(delta)
	world_view.sync_procedural_and_fx(audio_clock.get_duration_sec(), true, chart, resolved_ids, delta)
	_sync_rail_views(audio_clock.get_duration_sec())


func _sync_views(song_time: float, delta: float = 0.0) -> void:
	world_view.sync_props(song_time, chart, resolved_ids, resolved_prop_ids)
	world_view.sync_procedural_and_fx(
		song_time, game_state == GameState.RUNNING or game_state == GameState.FINISHED,
		chart, resolved_ids, delta
	)
	rhythm_chart.sync_notes(song_time, chart, resolved_ids)
	map_tracker.sync_gameplay(song_time, current_lane, _hazard_state_name(), resolved_ids)
	_sync_rail_views(song_time)
	_sync_metronome(song_time, game_state == GameState.RUNNING)


func _sync_rail_views(time: float, preview: bool = false) -> void:
	var sequence := chart.rail_sequence
	var selected_lane: int = chart_editor.rail_preview_lane if preview else current_lane
	var decisions := chart_editor.get_rail_preview_connections() if preview else _rail_decisions
	if preview and sequence.route_authored:
		selected_lane = sequence.route_start_lane
	var fell := _gap_fall_active and not preview and hazard_state in [HazardState.CLIFF_FALL, HazardState.BLACKOUT]
	var fall_progress := 1.0 if hazard_state == HazardState.BLACKOUT else clampf(hazard_timer / maxf(0.01, chart.timing.cliff_fall_duration_sec), 0.0, 1.0)
	world_view.get_node("SwitchmanLayer").position.y = _actor_y + (1200.0 * fall_progress * fall_progress if fell else 0.0)
	world_view.set_orbit_fall(32.0 * fall_progress * fall_progress if fell else 0.0, _gap_fall_anchor)
	var is_monorail := _is_monorail_mode() and not preview
	var viewport_rect := chart_editor.rail_viewport_rect() if preview else (Rect2(-32, -1, 826, 961) if is_monorail else Rect2(-32, -1, 1387, 961))
	var pose := chart_editor.rail_viewport_pose() if preview else Vector3(INF, INF, INF)
	var pan := chart_editor.rail_viewport_pan() if preview else Vector2(INF, INF)
	world_view.set_orbit_preview(viewport_rect, pose, pan)
	world_view.set_free_lane(current_lane)
	world_view.set_monorail_mode(is_monorail)
	world_view.sync_mirror_state(_mirror_state)
	var render_decisions := decisions.duplicate()
	if not preview:
		for k in _rail_pending:
			if _rail_pending[k] == Rules.Outcome.HIT:
				render_decisions[k] = "hit"
	var monorail_stage_ready := is_monorail and world_view.orbit_stage() != null
	if monorail_stage_ready:
		_sync_monorail_stage(time)
	var show_roses: bool = chart_editor.show_preview_roses if preview else _gardening_kit_active
	_b1_front_decoration.texture = PSD.tex("front_decoration_rose" if show_roses else "front_decoration")
	world_view.set_chart_roses_visible(show_roses)
	var rail_end := audio_clock.get_duration_sec() if _uses_level1_route() else 0.0
	world_view.sync_orbit(chart, time, render_decisions, {} if preview else resolved_prop_ids, preview, selected_lane, true, rail_end)
	world_view.sync_gardening_roses(show_roses and not is_monorail,
		_preview_roses if preview else _runtime_roses, {} if preview else _resolved_rose_ids)
	if is_monorail and not monorail_stage_ready:
		_sync_monorail_stage(time)
	if _route_map == null:
		_route_map = RouteMap.new()
		_route_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
		map_tracker.add_child(_route_map)
	_update_b1_map_route(preview)
	var stage := world_view.orbit_stage()
	var event := sequence.show_event(time)
	if not event.is_empty() and (not _rail_group_on_route(event, decisions) or (not preview and _rail_group_skipped(event))):
		event = {}
	var prelift := false
	if event.is_empty():
		for upcoming in sequence.active_events():
			var dt := int(upcoming.show_tick) * sequence.STEP - time
			if dt > 0 and dt <= sequence.slot_step(chart.get_beat_sec(), upcoming) * 0.5 and _rail_group_on_route(upcoming, decisions) and (preview or not _rail_group_skipped(upcoming)):
				event = upcoming
				prelift = true
				break
	if not event.is_empty():
		track_slots.half_beat = sequence.slot_step(chart.get_beat_sec(), event) * 0.5
	var puzzle: bool = sequence.is_puzzle_at(time, event)
	_segment_hud(sequence, time, puzzle, event, preview)
	strip.position.x = 910
	_apply_camera_sprite_state(sequence, time)
	edge.visible = not event.is_empty()
	if edge.visible:
		var remaining := float(event.break_tick) * sequence.STEP - time
		edge.position.y = lerpf(807, 408, clampf(1.0 - remaining / 1.6, 0, 1))
	stage.position = viewport_rect.position
	var path: Array[Dictionary] = []
	for entry: Dictionary in sequence.route_path(decisions, selected_lane if preview else 9):
		path.append(entry.section)
	_route_map.visible = not map_tracker.use_psd_layers or map_tracker.show_route_child
	_route_map.clip_contents = true
	if not is_monorail:
		_route_map.corridor_source = sequence
		_route_map.choices = decisions
	_route_map.sections = stage.map_sections
	_route_map.route = path
	_route_map.gaps = stage.map_gaps
	_route_map.puzzle_hint = _puzzle_hint(event) if puzzle else {}
	_route_map.cursor = stage.map_position
	_route_map.duration = audio_clock.get_duration_sec()
	_route_map.speed_mps = sequence.speed_mps
	_route_map.queue_redraw()
	if preview:
		chart_editor.render_top_view(stage.map_sections, path, stage.map_gaps, stage.map_position)
	var showing := not event.is_empty() and (preview or not _rail_pending.has(int(event.break_tick))) and (preview or game_state == GameState.RUNNING or _departure_prepared)
	if preview:
		track_slots.scale = Vector2.ONE * 0.6
		track_slots.position = Vector2(531, 542)
		track_slots.visible = showing and not chart_editor._rail_panel.is_top_open()
		track_slots.sinking = false
		var remaining: float = int(event.get("show_tick", 0)) * sequence.STEP - time
		track_slots._lift((1.0 - smoothstep(0.0, track_slots.half_beat, remaining) if prelift else 1.0) if showing else 0.0)
	else:
		track_slots.scale = Vector2.ONE
		track_slots.position = _hud_pos(215, 630)
		track_slots.present(showing)
		if showing:
			if track_slots.movement: track_slots.movement.kill()
			var remaining: float = int(event.show_tick) * sequence.STEP - time
			track_slots._lift(1.0 - smoothstep(0.0, track_slots.half_beat, remaining) if prelift else 1.0)
	if showing:
		track_slots.set_rail_candidates(sequence.candidates(event))
		track_slots.update_cycle(sequence.slot_elapsed(event,time),sequence.slot_step(chart.get_beat_sec(),event),true)
	if is_monorail:
		track_slots.hide()
		rhythm_chart.hide()
		return
	if sequence.active_events().is_empty() and not sequence.route_authored:
		rhythm_chart.visible = rhythm_chart.modulate.a > 0.001
		return
	rhythm_chart.visible = rhythm_chart.modulate.a > 0.001
	var notes: Array[Chart.ChartNodeData] = []
	if sequence.route_authored:
		notes.append_array(chart.route_notes(_forecast_route(decisions)))
	for group: Dictionary in sequence.active_events():
		if not _rail_group_on_route(group, decisions):
			continue
		var key := int(group.break_tick)
		if (not preview and (_rail_decisions.has(key) or _rail_pending.get(key) == Rules.Outcome.HIT)) or time >= key * sequence.STEP:
			continue
		var note := chart.rail_event_note(group)
		note.target_slot = sequence.target_slot(track_slots.get_slot_order(), group)
		notes.append(note)
	rhythm_chart.sync_notes(time, chart, {} if preview else resolved_ids, notes)


func _puzzle_hint(event: Dictionary) -> Dictionary:
	var sequence := chart.rail_sequence
	var missing := sequence.break_section(event)
	var bend := sequence.pick_section(event)
	return {"time": int(event.break_tick) * sequence.STEP,
		"pick": sequence.world_point(bend, int(event.pick_tick) * sequence.STEP),
		"direction": sequence.turn_direction(bend),
		"shape": sequence.LABELS[sequence.SHAPES.find(str(missing.shape))]}


func _update_drive_mode(time: float) -> void:
	if _is_monorail_mode():
		_free_mode_active = false
		_corridor = {}
		return
	var sequence := chart.rail_sequence
	var freely := sequence.mode_at(time) == "free"
	if freely:
		if not _free_mode_active or _corridor.is_empty() or time >= float(_corridor.get("end", 0.0)):
			_corridor = sequence.corridor(time, _forecast_route(_rail_decisions))
			if not _corridor.is_empty():
				current_lane = int(_corridor.get("center", current_lane))
	elif _free_mode_active:
		if not _corridor.is_empty():
			current_lane = roundi(float(_corridor.get("target", 0.0)) / sequence.LANE_WIDTH)
		_corridor = {}
	_free_mode_active = freely


func _bounded_lane(delta: int, time: float) -> int:
	if not _free_mode_active or _is_monorail_mode() or _corridor.is_empty():
		return clampi(current_lane + delta, -1, 1)
	if time >= float(_corridor.get("merge", INF)):
		return current_lane
	var center := int(_corridor.get("center", 0))
	return clampi(current_lane + delta, center - 1, center + 1)


func _apply_camera_sprite_state(sequence: RefCounted, time: float) -> void:
	var switchman := world_view.get_node_or_null("SwitchmanLayer") as Node2D
	if switchman == null or _gap_fall_active:
		return
	var state: Dictionary = sequence.camera_sprite_state(time)
	switchman.visible = (_active_slot != 1 or editor_mode_active) and state.get("visible", true) == true
	var offset: Vector2 = state.get("offset", Vector2.ZERO)
	switchman.position = _actor_base_pos + offset


func _forecast_route(decisions: Dictionary) -> Dictionary:
	var expected := chart.rail_sequence.planned_connections()
	expected.merge(decisions, true)
	return expected


func _rail_group_on_route(group: Dictionary, decisions: Dictionary) -> bool:
	var sequence := chart.rail_sequence
	if not sequence.route_authored:
		return true
	var pick := sequence.pick_section(group)
	if pick.is_empty():
		return false
	var path := _forecast_route(decisions)
	return sequence.route_section(int(group.pick_tick) * sequence.STEP, path) == pick \
		and sequence.route_section(int(group.break_tick) * sequence.STEP, path) == sequence.break_section(group)


func _submit_rail_input(song_time: float, direction: String) -> bool:
	var sequence := chart.rail_sequence
	var event := sequence.show_event(song_time)
	if event.is_empty() or _rail_group_skipped(event) or not _rail_group_on_route(event, _rail_decisions):
		return false
	var note := chart.rail_event_note(event)
	var key := int(event.break_tick)
	var judge_win := _effective_judge_window_sec()
	if absf(song_time - note.time_sec) > judge_win:
		return false
	if _rail_pending.has(key):
		return true
	note.target_slot = sequence.target_slot(track_slots.get_slot_order(), event)
	var slot := track_slots.get_slot_at_time(sequence.slot_elapsed(event, song_time), sequence.slot_step(chart.get_beat_sec(),event))
	var outcome := Rules.evaluate_lever_input(note, song_time, direction, slot, judge_win)
	if outcome == Rules.Outcome.NONE:
		return false
	_rail_pending[key] = outcome
	track_slots.present(false)
	if outcome == Rules.Outcome.HIT:
		Sfx.play(self, "phone_hint")
		_show_feedback("轨件已锁定", Color("#68f5c8"))
	elif outcome == Rules.Outcome.WRONG_SLOT:
		_show_feedback("轨件选择错误", Color("#ffce89"))
	else:
		_show_feedback("请按箭头方向扳杆", Color("#ff9e8d"))
	return true


func _resolve_rail_events(time: float) -> void:
	for event: Dictionary in chart.rail_sequence.active_events():
		var key := int(event.break_tick)
		if _rail_decisions.has(key) or key * chart.rail_sequence.STEP > time + 0.000001:
			continue
		if not _rail_group_on_route(event, _rail_decisions):
			_rail_decisions[key] = "bypass"
			continue
		var outcome: Rules.Outcome = _rail_pending.get(key, Rules.Outcome.MISS)
		_rail_decisions[key] = "hit" if outcome == Rules.Outcome.HIT else "miss"
		_gap_fall_active = outcome != Rules.Outcome.HIT
		if _gap_fall_active:
			_last_fall_event_key = key
		var missing := chart.rail_sequence.break_section(event)
		if _gap_fall_active and not missing.is_empty():
			_gap_fall_anchor = chart.rail_sequence.world_point(missing, key * chart.rail_sequence.STEP)
		_resolve_node(chart.rail_event_note(event), outcome, true)


func _hazard_state_name() -> String:
	return HazardState.keys()[hazard_state].to_lower()


func _rail_group_skipped(group: Dictionary) -> bool:
	return int(group.pick_tick) * chart.rail_sequence.STEP < _run_start_sec


func _play_rail_turn_at(time: float) -> void:
	var sequence := chart.rail_sequence
	if sequence.sections.is_empty():
		return
	var section := sequence.route_section(time, _rail_decisions)
	var id := sequence.section_id(section)
	if id != _last_turn_section and not _free_mode_active and not sequence.turn_direction(section).is_empty():
		Sfx.play(self, "hit")
	_last_turn_section = id


func _sync_metronome(song_time: float, emit_beats: bool) -> void:
	if chart.rail_sequence.active_events().is_empty() and not chart.metronome_segments.is_empty():
		metronome.sync_timeline(song_time, chart, feel_tuning, emit_beats)
	else:
		metronome.hide()


func toggle_chart_editor() -> void:
	set_chart_editor_open(not editor_mode_active)


func set_chart_editor_open(opened: bool) -> void:
	if opened and not can_open_chart_editor():
		_open_f2_unlock_modal()
		return
	if opened == editor_mode_active:
		return
	if not opened:
		chart_editor.commit_pending_chart_edits()
		restart_level()
		return
	if chart == null:
		return
	if game_state == GameState.STARTING or _train_entry != TrainEntry.NONE:
		restart_level()

	set_tuning_panel_open(false)
	if _slot_custom_panel != null:
		_slot_custom_panel.visible = false
	var current_t: float = audio_clock.get_song_time_sec()
	audio_clock.set_paused(true)
	blue_lever.set_input_enabled(false)
	pause_overlay.hide()
	result_overlay.hide()
	editor_mode_active = true
	editor_preview_playing = false
	_advance_feedback(maxf(feedback_remaining, _prop_feedback_remaining))
	chart_editor.bind_chart(chart, audio_clock.get_duration_sec())
	chart_editor.bind_perspective_config(perspective_config)
	if chart_editor.has_method("set_active_slot"):
		chart_editor.call("set_active_slot", _active_slot)
	chart_editor.set_editor_active(true)
	_preview_roses = _make_gardening_roses()
	_level2_ctrl.set_visible_hud(false)
	_apply_b1_hud_layout()
	_fit_hud_for_editor()
	chart_editor.set_playing_state(false)
	scrub_to_time(current_t)


func _fit_hud_for_editor() -> void:
	_editor_hud_visibility.clear()
	for control: Control in _editor_hud_controls:
		_editor_hud_visibility.append(control.visible)
		control.hide()

	var toolbar: Control = chart_editor.get_node("TopToolbar")
	var dock: Control = chart_editor.get_node("BottomDock")
	var preview_top: float = toolbar.get_global_rect().end.y + 8.0
	var preview_bottom: float = dock.get_global_rect().position.y - 8.0
	_rhythm_chart_offsets = Vector2(rhythm_chart.offset_top, rhythm_chart.offset_bottom)
	_rhythm_chart_minimum_height = rhythm_chart.custom_minimum_size.y
	var chart_rect: Rect2 = rhythm_chart.get_global_rect()
	var preview_height: float = minf(chart_rect.size.y, preview_bottom - preview_top)
	var chart_top: float = clampf(chart_rect.position.y, preview_top, preview_bottom - preview_height)
	rhythm_chart.custom_minimum_size.y = minf(_rhythm_chart_minimum_height, preview_height)
	rhythm_chart.offset_top += chart_top - chart_rect.position.y
	rhythm_chart.offset_bottom += chart_top + preview_height - chart_rect.end.y

	_metronome_offsets = Vector2(metronome.offset_top, metronome.offset_bottom)
	var metronome_shift: float = maxf(0.0, preview_top - metronome.get_global_rect().position.y)
	metronome.offset_top += metronome_shift
	metronome.offset_bottom += metronome_shift


func _restore_hud_after_editor() -> void:
	for i: int in range(_editor_hud_controls.size()):
		_editor_hud_controls[i].visible = _editor_hud_visibility[i]
	_editor_hud_visibility.clear()
	rhythm_chart.custom_minimum_size.y = _rhythm_chart_minimum_height
	rhythm_chart.offset_top = _rhythm_chart_offsets.x
	rhythm_chart.offset_bottom = _rhythm_chart_offsets.y
	metronome.offset_top = _metronome_offsets.x
	metronome.offset_bottom = _metronome_offsets.y


func is_chart_editor_open() -> bool:
	return editor_mode_active


func scrub_to_time(time_sec: float, is_preview_playing: bool = false, emit_metronome_beats: bool = false) -> void:
	if not editor_mode_active or chart == null:
		return
	var duration: float = audio_clock.get_duration_sec()
	var clamped: float = clampf(time_sec if is_finite(time_sec) else 0.0, 0.0, duration)
	if not is_preview_playing:
		audio_clock.set_scrub_time(clamped)
		if editor_preview_playing:
			editor_preview_playing = false
			chart_editor.set_playing_state(false)
	chart_editor.set_current_time(clamped, false)
	if chart_editor != null and chart_editor._rail_panel != null and _editor_hud_visibility.size() == _editor_hud_controls.size():
		var show_live_hud: bool = chart_editor._rail_panel.is_camera_open() and chart_editor._rail_panel.overlay_gameplay_hud
		for i: int in range(_editor_hud_controls.size()):
			_editor_hud_controls[i].visible = _editor_hud_visibility[i] if show_live_hud else false

	world_view.set_lever_visual("center")
	world_view.set_hazard_state("normal")
	world_view.set_scroll_phase_deterministic(clamped, chart)
	var show_closed_gate: bool = clamped == 0.0 and not is_preview_playing
	world_view.set_startup_gate_progress(0.0 if show_closed_gate else 1.0, show_closed_gate)
	_set_blackout_alpha(0.0)
	_set_speed(_drive_speed_kmh() if is_preview_playing else 0.0)
	var empty_resolved: Dictionary = {}
	world_view.sync_procedural_and_fx(clamped, is_preview_playing, chart, empty_resolved)
	rhythm_chart.sync_notes(clamped, chart, empty_resolved)
	map_tracker.sync_timeline(clamped, duration)
	_sync_rail_views(clamped, true)
	if chart_editor.is_rail_top_open():
		rhythm_chart.hide()
	_sync_metronome(clamped, emit_metronome_beats)


func _on_chart_editor_closed() -> void:
	set_chart_editor_open(false)


func _on_editor_scrub_time_changed(time_sec: float) -> void:
	if not editor_mode_active:
		return
	if editor_preview_playing and time_sec < audio_clock.get_duration_sec():
		audio_clock.seek_to(time_sec, true)
		scrub_to_time(time_sec, true, false)
	else:
		editor_preview_playing = false
		chart_editor.set_playing_state(false)
		scrub_to_time(time_sec)


func _on_editor_play_state_changed(is_playing: bool) -> void:
	if not editor_mode_active:
		return
	if not is_playing:
		_stop_editor_preview()
		return
	var start_t: float = chart_editor.get_current_time()
	if start_t >= audio_clock.get_duration_sec():
		start_t = 0.0
	editor_preview_playing = true
	scrub_to_time(start_t, true, false)
	audio_clock.seek_to(start_t, true)


func _stop_editor_preview() -> void:
	editor_preview_playing = false
	chart_editor.set_playing_state(false)
	audio_clock.set_paused(true)
	scrub_to_time(audio_clock.get_song_time_sec())


func _on_editor_chart_changed(updated_chart: Chart) -> void:
	if updated_chart == null:
		return
	chart = updated_chart
	world_view.invalidate_orbit_stage()
	map_tracker.configure_from_chart(chart, audio_clock.get_duration_sec())
	if editor_mode_active:
		_preview_roses = _make_gardening_roses()
		scrub_to_time(chart_editor.get_current_time(), editor_preview_playing, false)


func _load_rail_example(use_example: bool) -> void:
	var path := "res://data/rail_sequence_example.json" if use_example else CHART_PATH
	if not use_example:
		var selected := _level_slot_source(_active_slot)
		if FileAccess.file_exists(selected):
			path = selected
		elif _active_slot != 1:
			chart_editor.set_status_message("第 %d 关还没有存档。" % _active_slot)
			return
	_read_chart_file(path, "已载入拼接示例，按 F2 退出后可直接发车。" if use_example else "已重读已保存谱面。")


func _read_chart_file(path: String, message: String, slot_id: int = 0) -> bool:
	var loaded := ChartReader.load_from_file(path)
	if not loaded.ok:
		chart_editor.set_status_message("载入谱面失败：" + "；".join(loaded.errors))
		return false
	_stop_editor_preview()
	if slot_id > 0:
		_active_slot = slot_id
	chart = loaded.data
	_demo_mode = path.ends_with("b1_demo.json")
	if not chart.perspective.is_empty():
		perspective_config.apply_dict(chart.perspective)
		world_view.apply_perspective_config(perspective_config)
		chart_editor.bind_perspective_config(perspective_config)
	_station_label.text = _station_name()
	_rail_pending.clear()
	_rail_decisions.clear()
	audio_clock.setup(chart.bgm_path, chart.get_effective_duration_sec(), 0.0 if _uses_level1_route() else chart.audio_offset_sec + offset_ms * 0.001)
	chart_editor.bind_chart(chart, audio_clock.get_duration_sec())
	if not loaded.warnings.is_empty():
		message += "（附 %d 条提示） · %s" % [loaded.warnings.size(), "；".join(loaded.warnings)]
	chart_editor.set_status_message(message)
	_on_editor_chart_changed(chart)
	scrub_to_time(0.0)
	return true


func _on_editor_bgm_imported(stream: AudioStream) -> void:
	if chart == null:
		return
	audio_clock.setup_stream(stream, chart.audio_offset_sec+offset_ms*0.001)
	editor_preview_playing = false
	chart_editor.set_playing_state(false)
	metronome.reset_state()


func _on_editor_perspective_changed(cfg: PerspectiveMathLib.PerspectiveConfig) -> void:
	perspective_config = cfg
	world_view.apply_perspective_config(perspective_config)
	if editor_mode_active:
		scrub_to_time(chart_editor.get_current_time(), editor_preview_playing, false)


func _start_demo() -> void:
	if is_instance_valid(_level_picker):
		_level_picker.hide()
		_level_picker.queue_free()
	if _read_chart_file("res://data/b1_demo.json", "元件试车"):
		_demo_mode = true
		restart_level()
		start_level()


func _show_level_picker() -> void:
	if editor_mode_active or game_state not in [GameState.IDLE, GameState.FINISHED]:
		return
	if is_instance_valid(_level_picker):
		_level_picker.popup_centered()
		return
	var dialog := AcceptDialog.new()
	dialog.title = "选择关卡"
	dialog.ok_button_text = "返回"
	_level_picker = dialog
	add_child(dialog)
	var rows := VBoxContainer.new()
	rows.custom_minimum_size.x = 420
	dialog.add_child(rows)
	for slot in range(1, 5):
		var path := _level_slot_source(slot)
		var title := "空槽 · 新建关卡"
		if FileAccess.file_exists(path):
			var stored := ChartReader.load_from_file(path)
			title = stored.data.station_name if stored.ok else "谱面读取失败"
		elif slot == 1:
			title = "花园路 B1"
		var button := Button.new()
		button.custom_minimum_size.y = 40.0
		button.text = "第 %d 关   %s" % [slot, title]
		button.pressed.connect(func() -> void: _select_level(slot))
		rows.add_child(button)
	var demo_button := Button.new()
	demo_button.text = "F6    断崖与镜像试车   ·   24 秒"
	demo_button.custom_minimum_size.y = 46.0
	demo_button.pressed.connect(_start_demo)
	rows.add_child(demo_button)
	var shortcuts := Label.new()
	shortcuts.text = "F2 制谱    F3 调参    段落内编辑事件和元件    F5 选关"
	shortcuts.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(shortcuts)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()


func _select_level(slot: int) -> void:
	_demo_mode = false
	_level2_missing_chart = false
	var path := _level_slot_source(slot)
	if slot == 2 and not FileAccess.file_exists(path):
		if FileAccess.file_exists("res://data/level2_chart.json"):
			path = "res://data/level2_chart.json"
		elif not editor_mode_active:
			# 缺第 2 关谱时明确提示，绝不静默误播第 1 关
			_active_slot = 2
			_level2_missing_chart = true
			if is_instance_valid(_level_picker):
				_level_picker.hide()
				_level_picker.queue_free()
			chart = Chart.new()
			chart.level_id = "level_2_missing"
			chart.station_name = "第 2 关 · 缺少谱面"
			chart.bgm_path = Level2MonorailScript.LEVEL2_BGM_PATH
			chart.duration_sec = 24.0
			chart.rail_sequence.make_single_track(chart.duration_sec)
			_station_label.text = chart.station_name
			audio_clock.setup(chart.bgm_path, chart.duration_sec, chart.audio_offset_sec + offset_ms * 0.001)
			if chart_editor != null and chart_editor.has_method("set_active_slot"):
				chart_editor.call("set_active_slot", _active_slot)
			restart_level()
			_show_feedback("缺少第 2 关谱面，请先通过 F2 制谱保存", Color("#ff9482"))
			return
	var missing := not FileAccess.file_exists(path) and slot == 3 and not editor_mode_active
	if missing:
		path = CHART_PATH
	if FileAccess.file_exists(path):
		var loaded := _read_chart_file(path, "已读取第 %d 关" % slot, slot)
		if not loaded:
			if is_instance_valid(_level_picker):
				_level_picker.title = "第 %d 关谱面读取失败" % slot
			return
		_active_slot = slot
		if chart_editor != null and chart_editor.has_method("set_active_slot"):
			chart_editor.call("set_active_slot", _active_slot)
		if missing: _station_label.text = "第%d关未制谱\n试玩内置谱面"%slot
		if is_instance_valid(_level_picker):
			_level_picker.hide()
			_level_picker.queue_free()
		restart_level()
		if not editor_mode_active:
			var board_now := _explicit_boarding
			_explicit_boarding = false
			if not _begin_first_boarding_if_pending() and board_now:
				_launch_after_guide_click()
		return
	_active_slot = slot
	if chart_editor != null and chart_editor.has_method("set_active_slot"):
		chart_editor.call("set_active_slot", _active_slot)
	if is_instance_valid(_level_picker):
		_level_picker.hide()
		_level_picker.queue_free()
	chart = Chart.new()
	chart.station_name = "第 %d 关" % slot
	if slot == 2:
		chart.bgm_path = Level2MonorailScript.LEVEL2_BGM_PATH
	chart.duration_sec = 24.0
	chart.rail_sequence.make_single_track(chart.duration_sec)
	_station_label.text = _station_name()
	audio_clock.setup(chart.bgm_path, chart.duration_sec, chart.audio_offset_sec + offset_ms * 0.001)
	restart_level()
	chart_editor.bind_chart(chart, audio_clock.get_duration_sec())
	_on_editor_chart_changed(chart)
	set_chart_editor_open(true)
	chart_editor._rail_panel.show_page(0)
	chart_editor.set_status_message("已创建第 %d 关，可导入 BGM。" % slot)


func _uses_level1_route() -> bool:
	return _active_slot == 1 and chart != null and chart.level_id == LEVEL1_ID


func _show_level1_guide() -> bool:
	return _level1_guide_enabled and _uses_level1_route()


func _level_slot_source(slot: int) -> String:
	var saved := _slot_path(slot)
	if slot == 1:
		if FileAccess.file_exists(saved):
			var loaded := ChartReader.load_from_file(saved)
			if loaded.ok and loaded.data.level_id == LEVEL1_ID and loaded.data.bgm_path == LEVEL1_BGM_PATH:
				return saved
		return CHART_PATH
	if slot == 4 and not FileAccess.file_exists(saved):
		return LEVEL4_CHART_PATH
	return saved


func _slot_path(slot: int) -> String:
	if slot == 1:
		return SAVED_CHART_PATH
	if slot == 4:
		return LEVEL4_SAVED_CHART_PATH
	return "user://level%d_chart.json" % slot


func _on_editor_save_requested(updated_chart: Chart) -> void:
	if updated_chart == null:
		return
	var dialog := AcceptDialog.new()
	dialog.title = "关卡谱面"
	_apply_ui_font_theme(dialog)
	dialog.ok_button_text = "关闭"
	chart_editor.add_child(dialog)
	var rows := VBoxContainer.new()
	rows.custom_minimum_size.x = 540
	dialog.add_child(rows)
	var save_status := Label.new()
	save_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	save_status.custom_minimum_size.x = 520
	save_status.add_theme_color_override("font_color", Color("#ffba9c"))
	rows.add_child(save_status)
	for slot in range(1, 5):
		var path := _level_slot_source(slot)
		if slot == 2 and not FileAccess.file_exists(path):
			path = "res://data/level2_chart.json"
		var occupied := FileAccess.file_exists(path)
		var row := HBoxContainer.new()
		rows.add_child(row)
		var label := Label.new()
		var name_text := "空槽"
		if occupied:
			var loaded := ChartReader.load_from_file(path)
			name_text = loaded.data.station_name if loaded.ok else "谱面读取失败"
		label.text = "第 %d 关  ·  %s" % [slot, name_text]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var read := Button.new()
		read.text = "读取"
		read.disabled = not occupied
		read.pressed.connect(func() -> void:
			if _read_chart_file(path, "已读取谱面", slot):
				_active_slot = slot
				chart_editor.set_active_slot(_active_slot)
				dialog.queue_free())
		row.add_child(read)
		var save := Button.new()
		save.text = "覆盖" if occupied else "保存"
		save.pressed.connect(func() -> void:
			if not occupied:
				if _write_chart_slot(updated_chart, slot):
					dialog.queue_free()
				else:
					save_status.text = chart_editor._status_message
				return
			var confirm := ConfirmationDialog.new()
			confirm.title = "覆盖第 %d 关" % slot
			confirm.dialog_text = "将当前谱面保存到第 %d 关。" % slot
			_apply_ui_font_theme(confirm)
			dialog.add_child(confirm)
			confirm.confirmed.connect(func() -> void:
				if _write_chart_slot(updated_chart, slot):
					dialog.queue_free()
				else:
					save_status.text = chart_editor._status_message
					confirm.queue_free())
			confirm.canceled.connect(confirm.queue_free)
			confirm.popup_centered())
		row.add_child(save)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()


func _write_chart_slot(updated_chart: Chart, slot: int) -> bool:
	if not is_same(updated_chart, chart):
		chart_editor.set_status_message("当前谱面已切换，请重新打开存读窗口。")
		return false
	if editor_mode_active:
		chart_editor.commit_pending_chart_edits()
	updated_chart.perspective = perspective_config.to_dict()
	updated_chart.sort_nodes_and_segments()
	if slot == 1 and (updated_chart.level_id != LEVEL1_ID or updated_chart.bgm_path != LEVEL1_BGM_PATH):
		chart_editor.set_status_message("第 1 关只能保存使用原引导音乐的第一关谱面。")
		return false
	var path := _slot_path(slot)
	var slot_label := "第 %d 关" % slot
	var warnings: Array[String] = []
	var error := ChartReader.save_to_file(updated_chart, path, warnings)
	if error == OK:
		_active_slot = slot
		if slot == 2:
			_level2_missing_chart = false
		if chart_editor != null and chart_editor.has_method("set_active_slot"):
			chart_editor.call("set_active_slot", _active_slot)
		var message := "%s已保存" % slot_label
		if not warnings.is_empty():
			message = "已保存（附 %d 条提示） · %s" % [warnings.size(), "；".join(warnings)]
		chart_editor.set_status_message(message)
	else:
		chart_editor.set_status_message("%s保存失败（%s）" % [slot_label, error_string(error)])
	return error == OK


func toggle_tuning_panel() -> void:
	set_tuning_panel_open(not is_tuning_panel_open())


func set_tuning_panel_open(opened: bool) -> void:
	if opened == is_tuning_panel_open():
		return
	if opened and editor_mode_active:
		set_chart_editor_open(false)
	tuning_panel.set_panel_open(opened)


func is_tuning_panel_open() -> bool:
	return tuning_panel.is_panel_open()


func _on_tuning_panel_closed() -> void:
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner != null and tuning_panel.is_ancestor_of(focus_owner):
		focus_owner.release_focus()


func _on_feel_tuning_changed(config: FeelTuningScript) -> void:
	_apply_feel_tuning(config)


func _apply_feel_tuning(config: FeelTuningScript) -> void:
	if chart != null:
		chart.timing.judge_window_sec = config.judge_window_sec
		chart.timing.note_lead_time_sec = config.note_lead_time_sec
		chart.audio_offset_sec = config.audio_offset_sec
	audio_clock.set_audio_offset(0.0 if _uses_level1_route() else config.audio_offset_sec+offset_ms*0.001)
	blue_lever.apply_tuning(config.lever_return_time_sec, config.lever_drag_threshold)
	world_view.apply_dynamics_tuning(config.camera_shake_intensity)
	if not config.ui_animations_enabled:
		UiAnimatorScript.restore_base_positions(_hud_anim_targets)
		UiAnimatorScript.reset_overlay(_pause_overlay_root)
		UiAnimatorScript.reset_overlay(_result_overlay_root, _result_panel)
	if editor_mode_active:
		scrub_to_time(chart_editor.get_current_time(), editor_preview_playing, false)
	elif game_state == GameState.RUNNING:
		_sync_views(audio_clock.get_song_time_sec())


func _on_lever_state_changed(state: String) -> void:
	world_view.set_lever_visual(state)
	if not is_instance_valid(stick): return
	if stick_motion: stick_motion.kill()
	stick_motion = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var direction := -1.0 if state=="left" else (1.0 if state=="right" else 0.0)
	var duration := 0.15 if direction==0 else 0.055
	stick_motion.tween_property(stick,"rotation",direction*0.085,duration)
	stick_motion.tween_property(stick,"scale:y",1.0-direction*0.095,duration)


func _on_lever_triggered(direction: String) -> void:
	if editor_mode_active or game_state != GameState.RUNNING:
		return
	if _event_locked_input or _mini_story_active or _train_entry == TrainEntry.GUIDE:
		return
	var song_time: float = audio_clock.get_song_time_sec()
	if _is_monorail_mode():
		_handle_monorail_lever_input(song_time, direction)
		_sync_views(song_time)
		return
	_resolve_overdue_nodes(song_time)
	# Resolve earlier contacts using the lane before this input.
	_resolve_rail_events(song_time)
	_update_drive_mode(song_time)
	_resolve_track_props(song_time, false)
	if _submit_rail_input(song_time, direction):
		world_view.trigger_orbit_turn_prediction(direction, song_time, chart, _rail_decisions, current_lane, current_lane)
		_sync_views(song_time)
		return

	var active := chart.rail_sequence.show_event(song_time)
	if not active.is_empty() and not _rail_group_skipped(active) and chart.rail_sequence.is_puzzle_at(song_time, active) and _rail_group_on_route(active, _rail_decisions):
		world_view.trigger_orbit_turn_prediction(direction, song_time, chart, _rail_decisions, current_lane, current_lane)
		return
	var notes := chart.route_notes(_forecast_route(_rail_decisions)).filter(
		func(note: Chart.ChartNodeData) -> bool: return note.time_sec >= _run_start_sec)
	var judge_win := _effective_judge_window_sec()
	var candidate := Rules.find_best_candidate_node(notes, resolved_ids, song_time, judge_win, direction)
	var valid_turn := candidate != null and candidate.direction == direction
	# 一次性自动化云台：手和摇杆分离，自动正确操作一次（对坠崖无效）
	if not valid_turn and candidate != null and candidate.direction != direction and _gimbal_charges > 0 and candidate.effect_type != "cliff_repair":
		_gimbal_charges -= 1
		direction = candidate.direction
		valid_turn = true
		_play_gimbal_auto_lever_fx(direction)
		_show_feedback("一次性自动化云台 · 已自动纠正转向", Color("#8af7d9"))
	var mirror_dual_active := bool(_mirror_state.get("active", false)) and not bool(_mirror_state.get("merging", false)) and not bool(_mirror_state.get("colliding", false))
	if not _free_mode_active and not valid_turn and (not mirror_dual_active or _uses_level1_route()):
		if not _uses_level1_route() and not chart.rail_sequence.sections.is_empty():
			world_view.trigger_orbit_turn_prediction(direction, song_time, chart, _rail_decisions, current_lane, current_lane)
		return
	var previous_lane := current_lane
	if mirror_dual_active and not _uses_level1_route():
		# 双车期间无最边缘轨道限制、允许交错，实体车与镜像车严格轴对称移动
		var delta_lane := -1 if direction == "left" else 1
		current_lane = current_lane + delta_lane
		_mirror_state["entity_lane"] = current_lane
		_mirror_state["mirror_lane"] = 2 * int(_mirror_state.get("center_lane", 0)) - current_lane
		world_view.sync_mirror_state(_mirror_state)
		world_view.trigger_train_turn(direction, clampi(current_lane, -1, 1))
	elif _free_mode_active or not chart.rail_sequence.route_authored:
		var delta_lane := -1 if direction == "left" else 1
		current_lane = _bounded_lane(delta_lane, audio_clock.get_song_time_sec())
		world_view.trigger_train_turn(direction, current_lane)
	if not _uses_level1_route() or _free_mode_active:
		world_view.trigger_orbit_turn_prediction(direction, song_time, chart, _rail_decisions, previous_lane, current_lane)
	if current_lane != previous_lane:
		Sfx.play(self, "hit")
	if valid_turn:
		_resolve_node(candidate, Rules.Outcome.HIT)
	_resolve_track_props(song_time)
	_resolve_runtime_roses(song_time)
	_sync_views(song_time)


func _resolve_overdue_nodes(song_time: float) -> void:
	var judge_win := _effective_judge_window_sec()
	for node: Chart.ChartNodeData in chart.route_notes(_forecast_route(_rail_decisions)):
		if node.time_sec >= _run_start_sec and not resolved_ids.has(node.id) and Rules.is_node_missed(node, song_time, judge_win):
			var guided: bool = node.ext.get("guide_hint") == true
			if (guided or _gimbal_charges > 0) and node.effect_type != "cliff_repair":
				if not guided:
					_gimbal_charges -= 1
				var mirror_dual := bool(_mirror_state.get("active", false)) and not bool(_mirror_state.get("merging", false))
				if mirror_dual:
					var delta_lane := -1 if node.direction == "left" else 1
					current_lane += delta_lane
					_mirror_state["entity_lane"] = current_lane
					_mirror_state["mirror_lane"] = 2 * int(_mirror_state.get("center_lane", 0)) - current_lane
					world_view.sync_mirror_state(_mirror_state)
				elif _free_mode_active or not chart.rail_sequence.route_authored:
					var delta_lane := -1 if node.direction == "left" else 1
					current_lane = _bounded_lane(delta_lane, audio_clock.get_song_time_sec())
				if mirror_dual or _free_mode_active or not chart.rail_sequence.route_authored:
					Sfx.play(self, "hit")
				_play_gimbal_auto_lever_fx(node.direction)
				world_view.trigger_train_turn(node.direction, clampi(current_lane, -1, 1))
				_resolve_node(node, Rules.Outcome.HIT)
				if not guided or not _uses_level1_route() or _show_level1_guide():
					_show_feedback("引导 · 已自动转向" if guided else "一次性自动化云台 · 已自动纠正转向", Color("#8af7d9"))
				continue
			if _uses_level1_route():
				_resolve_node(node, Rules.Outcome.MISS)
			else:
				resolved_ids[node.id] = "miss"
				miss_count += 1


# T10: 轨道部件碰撞判定（支持杂草/蝙蝠/猫咪/玫瑰/镜子门分裂与回归/车站）
func _resolve_track_props(song_time: float, include_at_time: bool = true) -> void:
	if chart == null or chart.track_props.is_empty():
		return
	var messages: PackedStringArray = []
	var lost_points: bool = false
	var score_before: int = score
	var allow_neg: bool = chart.scoring.allow_negative_score if chart != null else false
	for prop: Chart.TrackPropData in chart.track_props:
		if prop.time_sec > song_time or (not include_at_time and prop.time_sec == song_time):
			break
		if resolved_prop_ids.has(prop.id):
			continue
		if prop.prop_type == "decor" or bool(prop.ext.get("decorative", false)):
			resolved_prop_ids[prop.id] = "decor"
			continue

		# 1. 镜子分裂门
		if prop.prop_type == "mirror_split":
			resolved_prop_ids[prop.id] = "passed"
			if not _mirror_returns.has(prop.id) or bool(_mirror_state.get("active", false)):
				continue
			var center_l := prop.lane
			var shift := -1 if prop.mirror_dir == "left" else 1
			var entity_l := center_l + shift
			var mirror_l := center_l - shift
			if absi(entity_l) > chart.rail_sequence.MAX_LANE or absi(mirror_l) > chart.rail_sequence.MAX_LANE:
				continue
			world_view.trigger_mirror_door_fx(prop.id)
			current_lane = entity_l
			_mirror_state = {
				"active": true,
				"center_lane": center_l,
				"return_id": _mirror_returns[prop.id],
				"entity_lane": entity_l,
				"mirror_lane": mirror_l,
				"makeup_glow": Saves.has_item(Saves.ITEM_INFINITE_MIRROR),
				"merging": false,
				"merge_progress": 0.0,
				"surviving_is_mirror": false,
				"colliding": false,
				"collision_phase": 0.0,
			}
			world_view.sync_mirror_state(_mirror_state)
			messages.append("镜像分裂")
			continue

		# 2. 镜子回归门
		if prop.prop_type in ["mirror_return", "mirror_return_opaque", "mirror_return_translucent"]:
			resolved_prop_ids[prop.id] = "passed"
			if bool(_mirror_state.get("active", false)) and prop.id == _mirror_state.get("return_id") and not bool(_mirror_state.get("colliding", false)):
				var entity_l := roundi(float(_mirror_state.get("entity_lane", current_lane)))
				var mirror_l := roundi(float(_mirror_state.get("mirror_lane", current_lane)))
				var accept_mirror := prop.mirror_accept == "mirror"
				var matched := (mirror_l == prop.lane) if accept_mirror else (entity_l == prop.lane)
				if matched:
					world_view.trigger_mirror_door_fx(prop.id)
					if accept_mirror:
						current_lane = mirror_l
					_mirror_state["entity_lane"] = current_lane
					_mirror_state["merging"] = true
					_mirror_state["merge_progress"] = 0.0
					_mirror_state["surviving_is_mirror"] = accept_mirror
					_mirror_state["makeup_glow"] = false
					world_view.sync_mirror_state(_mirror_state)
					messages.append("镜像回归")
				else:
					_mirror_state["colliding"] = true
					_mirror_state["collision_phase"] = 0.0
					_mirror_state["makeup_glow"] = false
					world_view.sync_mirror_state(_mirror_state)
					hazard_timer = 0.0
					_set_hazard_state(HazardState.MIRROR_COLLISION)
					messages.append("镜像回归失败！")
					lost_points = true
			continue

		# 3. 车站仅视觉展示
		if prop.prop_type == "station":
			resolved_prop_ids[prop.id] = "passed"
			continue

		# 4. 猫咪：仅实体车检测；同轨惊吓躲开 +50，相邻轨绕开 +30，触发 5 种猫声
		if prop.prop_type == "cat":
			var dist := absi(current_lane - prop.lane)
			if dist == 0:
				resolved_prop_ids[prop.id] = "scared"
				prop_hit_count += 1
				var flee_dir := -1.0 if (posmod(hash(prop.id), 2) == 0) else 1.0
				world_view.trigger_cat_flee(prop.id, flee_dir)
				var cat_res := Rules.apply_prop_score(score, prop.hit_score_delta, allow_neg)
				score = int(cat_res["score"])
				messages.append("惊吓猫咪 %+d" % int(cat_res["delta"]))
			elif dist == 1:
				resolved_prop_ids[prop.id] = "avoided"
				prop_avoid_count += 1
				var cat_res := Rules.apply_prop_score(score, 30, allow_neg)
				score = int(cat_res["score"])
				messages.append("绕开猫咪 %+d" % int(cat_res["delta"]))
			else:
				resolved_prop_ids[prop.id] = "passed"
			continue

		# 5. 玫瑰：仅在拥有园艺套装时生效；避开 +100，撞击 -75 清 Combo，不计 Bad/Miss，车头下侧叠加六选一痕迹
		if prop.prop_type == "rose":
			if not _gardening_kit_active:
				resolved_prop_ids[prop.id] = "inactive"
				continue
			var rose_hit: bool = _check_entity_prop_collision(prop)
			resolved_prop_ids[prop.id] = "hit" if rose_hit else "avoided"
			prop_hit_count += int(rose_hit)
			prop_avoid_count += int(not rose_hit)
			if rose_hit:
				combo = 0
				Sfx.play(self, "rose")
				world_view.add_rose_stain()
				var rose_res := Rules.apply_prop_score(score, prop.hit_score_delta, allow_neg)
				score = int(rose_res["score"])
				messages.append("撞到玫瑰 %+d" % int(rose_res["delta"]))
				lost_points = true
			else:
				var rose_res := Rules.apply_prop_score(score, 100, allow_neg)
				score = int(rose_res["score"])
				messages.append("避开玫瑰 %+d" % int(rose_res["delta"]))
			continue

		# 6. 杂草：仅 prop.shatterable == true 参与碰撞，撞后碎裂消失，不留车头痕迹
		if prop.prop_type == "weed" and not prop.shatterable:
			resolved_prop_ids[prop.id] = "decor"
			continue

		var hit: bool = _check_entity_prop_collision(prop)
		resolved_prop_ids[prop.id] = "hit" if hit else "avoided"
		prop_hit_count += int(hit)
		prop_avoid_count += int(not hit)
		if prop.prop_type == "weed":
			if hit:
				world_view.trigger_weed_shatter(prop.id)
				Sfx.play(self, "weed")
			continue
		var requested_delta: int = prop.hit_score_delta if hit else prop.miss_score_delta
		var result: Dictionary = Rules.apply_prop_score(score, requested_delta, allow_neg)
		score = int(result["score"])
		# A zero-point dodge is silent, so it cannot obscure a simultaneous hit.
		if hit or requested_delta != 0:
			messages.append("%s蝙蝠 %+d" % ["撞到" if hit else "避开", int(result["delta"])])
			lost_points = lost_points or requested_delta < 0
	if score != score_before:
		_update_score_labels()
	if not messages.is_empty():
		_prop_feedback_remaining = FEEDBACK_DURATION_SEC
		_set_feedback_label(_prop_feedback_label, " · ".join(messages), Color("#ff6b78") if lost_points else Color("#6cf59d"))


func _check_entity_prop_collision(prop: Chart.TrackPropData) -> bool:
	var hit: bool = current_lane == prop.lane
	if bool(_mirror_state.get("active", false)):
		return hit
	if not chart.rail_sequence.sections.is_empty() and chart.rail_sequence.mode_at(prop.time_sec) != "free":
		var rail: Dictionary = chart.rail_sequence.route_section(prop.time_sec, _rail_decisions)
		var actual: Vector3 = chart.rail_sequence.world_point(rail, prop.time_sec)
		var lane_section := chart.get_prop_rail_section(prop)
		var prop_x: float = float(prop.lane) * chart.rail_sequence.LANE_WIDTH
		if not lane_section.is_empty():
			var prop_location: Vector3 = chart.rail_sequence.world_point(lane_section, prop.time_sec)
			prop_x = prop_location.x
		hit = rail == lane_section if not lane_section.is_empty() else absf(actual.x - prop_x) < 0.4
		if hit and not lane_section.is_empty():
			for event: Dictionary in chart.rail_sequence.active_events():
				if chart.rail_sequence.break_section(event) == lane_section and _rail_decisions.get(int(event.break_tick)) != "hit":
					hit = false
					break
	return hit


func _resolve_node(node: Chart.ChartNodeData, outcome: Rules.Outcome, at_cliff: bool = false) -> void:
	if _tutorial_pointer_note != null and node.id == _tutorial_pointer_note.id:
		_tutorial_overlay.set_pointer("away_right", audio_clock.get_song_time_sec())
		_tutorial_pointer_note = null
	match outcome:
		Rules.Outcome.HIT:
			resolved_ids[node.id] = "hit"
			hit_count += 1
		Rules.Outcome.MISS:
			resolved_ids[node.id] = "miss"
			miss_count += 1
		Rules.Outcome.WRONG_DIRECTION, Rules.Outcome.WRONG_SLOT, Rules.Outcome.WRONG_BOTH:
			resolved_ids[node.id] = "wrong"
			wrong_count += 1
		_:
			return

	var score_before_combo: int = combo
	var score_res: Dictionary = Rules.apply_score(score, combo, max_combo, outcome, chart, node)
	score = int(score_res["score"])
	combo = int(score_res["combo"])
	max_combo = int(score_res["max_combo"])
	var score_delta: int = int(score_res["delta"])
	var mirror_protected: bool = false
	if outcome != Rules.Outcome.HIT and not at_cliff and _is_mirror_node_or_period(node) and _mirror_shield_charges > 0:
		# 无暇化妆镜：自动免疫两次“镜子”期间的非坠崖伤害（对分数消减无效，但保住连击与状态）
		_mirror_shield_charges -= 1
		combo = score_before_combo
		mirror_protected = true
	_update_score_labels()
	if outcome == Rules.Outcome.HIT:
		world_view.trigger_rail_connect_fx()
		_show_feedback("接轨 +%d" % score_delta, Color("#68f5c8"))
		return
	if mirror_protected:
		_show_feedback("无暇化妆镜 · 免疫镜像伤害（剩余 %d 次） %d" % [_mirror_shield_charges, score_delta], Color("#b7e4ff"))
		return

	if at_cliff:
		_enter_cliff_fall()
	match outcome:
		Rules.Outcome.WRONG_DIRECTION:
			_show_feedback("方向错 %d" % score_delta, Color("#ff895a"))
		Rules.Outcome.WRONG_SLOT:
			_show_feedback("方向正确·槽位错 %d" % score_delta, Color("#ffb84d"))
		Rules.Outcome.WRONG_BOTH:
			_show_feedback("方向错 %d" % score_delta, Color("#ff895a"))
		Rules.Outcome.MISS:
			_show_feedback("漏按 %d" % score_delta, Color("#ff5b66"))


func _enter_cliff_fall() -> void:
	_gap_fall_active = true
	hazard_timer = 0.0
	var song_time := audio_clock.get_song_time_sec() if audio_clock != null else 0.0
	if _heliocentric_revive_available and _is_unassisted_section(song_time):
		_heliocentric_window_active = true
		_heliocentric_window_remaining = 5.0
		if _revive_prompt_panel != null:
			_revive_prompt_panel.show()
			_update_revive_prompt_text()
	_set_hazard_state(HazardState.CLIFF_FALL)


func _advance_hazard(delta: float) -> void:
	if _heliocentric_cutscene_playing:
		return
	if _heliocentric_window_active:
		_heliocentric_window_remaining = maxf(0.0, _heliocentric_window_remaining - delta)
		_update_revive_prompt_text()
		if _heliocentric_window_remaining <= 0.0:
			_heliocentric_window_active = false
			if _revive_prompt_panel != null:
				_revive_prompt_panel.hide()
			_fail()
		return
	if hazard_state == HazardState.NORMAL:
		return
	hazard_timer += delta
	while hazard_state != HazardState.NORMAL:
		var duration: float = _hazard_duration()
		if hazard_state == HazardState.MIRROR_COLLISION:
			var phase := clampf(hazard_timer / maxf(0.01, duration), 0.0, 1.0)
			_mirror_state["collision_phase"] = phase
			world_view.sync_mirror_state(_mirror_state)
			if phase > 0.72:
				_set_blackout_alpha(clampf((phase - 0.72) / 0.28, 0.0, 1.0))
		if hazard_timer < duration and not is_equal_approx(hazard_timer, duration):
			break
		hazard_timer = maxf(0.0, hazard_timer - duration)
		match hazard_state:
			HazardState.CLIFF_FALL:
				_fail("列车坠落")
				return
			HazardState.MIRROR_COLLISION:
				_fail("镜像相撞")
				return
			HazardState.BLACKOUT:
				_set_hazard_state(HazardState.RECOVER)
			HazardState.RECOVER:
				hazard_timer = 0.0
				_set_hazard_state(HazardState.NORMAL)
	if hazard_state == HazardState.RECOVER:
		_set_blackout_alpha(1.0 - clampf(hazard_timer / _hazard_duration(), 0.0, 1.0))


func _hazard_duration() -> float:
	match hazard_state:
		HazardState.CLIFF_FALL:
			return chart.timing.cliff_fall_duration_sec
		HazardState.MIRROR_COLLISION:
			return MIRROR_COLLISION_DURATION_SEC
		HazardState.BLACKOUT:
			return chart.timing.blackout_duration_sec
		HazardState.RECOVER:
			return chart.timing.recover_duration_sec
	return 0.0


func _set_hazard_state(next_state: HazardState) -> void:
	hazard_state = next_state
	match hazard_state:
		HazardState.NORMAL:
			world_view.set_hazard_state("normal")
			_set_blackout_alpha(0.0)
		HazardState.CLIFF_FALL:
			world_view.set_hazard_state("cliff_fall")
			_set_blackout_alpha(0.0)
		HazardState.MIRROR_COLLISION:
			world_view.set_hazard_state("cliff_fall")
			_set_blackout_alpha(0.0)
		HazardState.BLACKOUT:
			world_view.set_hazard_state("blackout")
			_set_blackout_alpha(1.0)
		HazardState.RECOVER:
			world_view.set_hazard_state("recover")
			_set_blackout_alpha(1.0)


func _set_blackout_alpha(alpha: float) -> void:
	blackout_rect.color = Color(0.0, 0.0, 0.0, alpha)
	blackout_rect.visible = alpha > 0.0


func _show_feedback(message: String, tint: Color) -> void:
	feedback_remaining = FEEDBACK_DURATION_SEC
	_set_feedback_label(feedback_label, message, tint)


func _set_feedback_label(label: Label, message: String, tint: Color) -> void:
	last_feedback_text = message
	label.text = message
	label.add_theme_color_override("font_color", tint)
	label.modulate = Color.WHITE
	label.show()


func _advance_feedback(delta: float) -> void:
	if feedback_remaining > 0.0:
		feedback_remaining = _fade_feedback_label(feedback_label, feedback_remaining - delta)
	if _prop_feedback_remaining > 0.0:
		_prop_feedback_remaining = _fade_feedback_label(_prop_feedback_label, _prop_feedback_remaining - delta)


func _fade_feedback_label(label: Label, remaining: float) -> float:
	var time_left: float = maxf(0.0, remaining)
	label.modulate.a = time_left / FEEDBACK_DURATION_SEC
	label.visible = time_left > 0.0
	return time_left


func _drive_speed_kmh() -> float:
	if chart != null and chart.rail_sequence.map_authored:
		return chart.rail_sequence.speed_mps * 3.6
	return 11.0


func _set_speed(value: float) -> void:
	b1_speed.set_value(roundi(value))
	speed_kmh = value
	speed_label.text = "%d km/h" % roundi(value)


func _update_score_labels() -> void:
	b1_combo.set_value(combo)
	combo_label.text = "COMBO %d" % combo
	score_label.hide()
	_level2_ctrl.set_combo(combo)


func _on_track_finished() -> void:
	if editor_mode_active:
		_stop_editor_preview()
		return
	if game_state != GameState.RUNNING and game_state != GameState.PAUSED:
		return
	if _is_monorail_mode():
		_tick_monorail_dropoff(audio_clock.get_duration_sec() + 5.0, 0.0)
	else:
		var end_time := audio_clock.get_duration_sec()
		_resolve_overdue_nodes(end_time)
		_resolve_rail_events(end_time)
		_update_tutorial_mirror_route(end_time)
		_resolve_track_props(end_time)
	if hazard_state in [HazardState.CLIFF_FALL, HazardState.MIRROR_COLLISION]:
		return
	feedback_label.hide()
	_prop_feedback_label.hide()
	if _demo_mode:
		reset_btn.hide()
		return_btn.hide()
		if _level4_loop_btn != null:
			_level4_loop_btn.hide()
		blue_lever.set_input_enabled(false)
		pause_button.disabled = true
		game_state = GameState.FINISHED
		receipt.hide()
		fail_sheet.show()
		if fail_home != null:
			fail_home.hide()
		result_details.text = "试车结束　得分 %d" % score
		retry.show()
		_present_result_after_blackout()
		return
	game_state = GameState.FINISHED
	hazard_timer = 0.0
	_set_hazard_state(HazardState.NORMAL)
	blue_lever.set_input_enabled(false)
	pause_button.disabled = true
	pause_overlay.hide()
	if not _is_monorail_mode():
		for node: Chart.ChartNodeData in chart.route_notes(_forecast_route(_rail_decisions)):
			if not resolved_ids.has(node.id):
				resolved_ids[node.id] = "miss"
				miss_count += 1
	_set_speed(_drive_speed_kmh())
	_sync_views(audio_clock.get_duration_sec())
	metronome.reset_state()
	# 评级统一走 JudgmentRules.compute_grade(bad_count, miss_count) -> A / B / D（无 C，无 Bad 即 A）
	var grade: String = Rules.compute_grade(wrong_count, miss_count)
	var save_ok := true
	if not _is_preview_event_run:
		save_ok = _commit_chapter_progress_if_needed(grade)
	var details_text := "得分  %d\n最高连击  %d\n评级  %s\n正确率  %.1f%%" % [score, max_combo, grade, _accuracy() * 100.0]
	if _active_slot == 4 and not _is_preview_event_run and _event_director != null:
		_level4_ending_context = _event_director.resolve_level4_ending({
			"score": score,
			"grade": grade,
			"crashed": false,
			"reached_destination": true,
			"used_trio_rescue": _used_trio_rescue_this_run,
			"has_trio": _heliocentric_active,
		})
		var eid := str(_level4_ending_context.get("ending_id", ""))
		if not eid.is_empty():
			details_text += "\n结局  %s" % _ending_display_name(eid)
		if _level4_loop_btn != null:
			_level4_loop_btn.show()
	elif _level4_loop_btn != null:
		_level4_loop_btn.hide()
	if not save_ok:
		push_warning("进度保存失败")
		details_text += "\n进度保存失败"
	result_details.text = details_text
	_show_receipt(grade)
	return_btn.show()
	retry.show()
	reset_btn.show()
	_present_result_after_blackout()


func _present_result_after_blackout() -> void:
	_tutorial_overlay.reset()
	_result_cover.present(func() -> void:
		result_overlay.show()
		Sfx.play(self, "sfx_result_popup")
		UiAnimatorScript.play_overlay_show(self, _result_overlay_root, _result_panel, 0.28, feel_tuning.ui_animations_enabled))


func _accuracy() -> float:
	var total := hit_count + wrong_count + miss_count
	return float(hit_count) / total if total > 0 else 0.0


func get_game_state() -> int:
	return game_state


func get_hazard_state() -> int:
	return hazard_state


func get_current_lane() -> int:
	return current_lane


func get_last_feedback_text() -> String:
	return last_feedback_text


func get_stats() -> Dictionary:
	return {
		"score": score,
		"combo": combo,
		"max_combo": max_combo,
		"hit_count": hit_count,
		"wrong_count": wrong_count,
		"miss_count": miss_count,
		"prop_hit_count": prop_hit_count,
		"prop_avoid_count": prop_avoid_count,
		"total_nodes": chart.nodes.size() if chart != null else 0,
		"resolved_count": resolved_ids.size(),
		"accuracy": _accuracy(),
		"song_time_sec": audio_clock.get_song_time_sec(),
		"speed_kmh": speed_kmh,
		"current_lane": current_lane,
	}


func is_start_button_disabled() -> bool:
	return start_button.disabled


func is_result_visible() -> bool:
	return result_overlay.visible


func is_blackout_opaque() -> bool:
	return blackout_rect.visible and is_equal_approx(blackout_rect.color.a, 1.0)


func get_audio_clock() -> Node:
	return audio_clock


func get_world_view() -> Node2D:
	return world_view


func get_blue_lever() -> Control:
	return blue_lever


func get_track_slots() -> Control:
	return track_slots


func get_rhythm_chart() -> Control:
	return rhythm_chart


func get_map_tracker() -> Control:
	return map_tracker


func get_chart() -> Chart:
	return chart


func get_metronome() -> Control:
	return metronome


func get_chart_editor() -> Control:
	return chart_editor


func get_tuning_panel() -> Control:
	return tuning_panel


func get_feel_tuning() -> FeelTuningScript:
	return feel_tuning


func get_perspective_config() -> PerspectiveMathLib.PerspectiveConfig:
	return perspective_config


func _reset_shop_item_run_state() -> void:
	_gimbal_charges = 1 if Saves.has_item(Saves.ITEM_AUTO_GIMBAL) else 0
	_mirror_shield_charges = 2 if Saves.has_item(Saves.ITEM_INFINITE_MIRROR) else 0
	_heliocentric_active = Saves.has_heliocentric_notes()
	_heliocentric_revive_available = _heliocentric_active
	_heliocentric_window_active = false
	_heliocentric_window_remaining = 0.0
	_heliocentric_cutscene_playing = false
	_last_fall_event_key = -1
	_gardening_kit_active = Saves.has_item(Saves.ITEM_GARDENING_KIT)
	if _uses_level1_route():
		_gimbal_charges = 0
		_mirror_shield_charges = 0
		_heliocentric_active = false
		_heliocentric_revive_available = false
		_gardening_kit_active = false
	_resolved_rose_ids.clear()
	_runtime_roses.clear()
	if _gardening_kit_active:
		_runtime_roses = _make_gardening_roses()
	world_view.set_chart_roses_visible(_gardening_kit_active)
	if _star_banner_panel != null:
		_star_banner_panel.hide()
	if _revive_prompt_panel != null:
		_revive_prompt_panel.hide()
	if _revive_cutscene_root != null:
		_revive_cutscene_root.hide()


func _make_gardening_roses() -> Array[Dictionary]:
	var roses: Array[Dictionary] = []
	var chart_has_authored_roses := false
	if chart != null:
		for prop: Chart.TrackPropData in chart.track_props:
			if prop != null and prop.prop_type == "rose":
				chart_has_authored_roses = true
				break
	if not chart_has_authored_roses and chart != null and chart.chart_mode == "drive" and audio_clock != null:
		var dur := maxf(24.0, audio_clock.get_duration_sec())
		var idx := 0
		var t := 2.5
		while t < dur - 2.0:
			var lane := (idx % 3) - 1
			roses.append({
				"id": "rose_%03d" % idx,
				"time_sec": t,
				"lane": lane,
				"kind": "rose",
				"hit_delta": -75,
				"miss_delta": 100,
			})
			idx += 1
			t += 3.5
	return roses


func _resolve_runtime_roses(song_time: float) -> void:
	if not _gardening_kit_active or _runtime_roses.is_empty():
		return
	var score_before := score
	var messages: PackedStringArray = []
	var lost := false
	for rose: Dictionary in _runtime_roses:
		var rose_id := str(rose.get("id", ""))
		if _resolved_rose_ids.has(rose_id):
			continue
		if float(rose.get("time_sec", 0.0)) > song_time:
			break
		var hit: bool = current_lane == int(rose.get("lane", 0))
		_resolved_rose_ids[rose_id] = "hit" if hit else "avoided"
		var delta_val := -75 if hit else 100
		if hit:
			combo = 0
			Sfx.play(self, "rose")
			world_view.add_rose_stain()
			lost = true
		var res := Rules.apply_prop_score(score, delta_val, chart.scoring.allow_negative_score if chart != null else false)
		score = int(res["score"])
		var actual_delta := int(res["delta"])
		messages.append(("撞到玫瑰 %+d" if hit else "避开玫瑰 %+d") % actual_delta)
	if score != score_before:
		_update_score_labels()
	if not messages.is_empty():
		_prop_feedback_remaining = FEEDBACK_DURATION_SEC
		_set_feedback_label(_prop_feedback_label, " · ".join(messages), Color("#ff6b78") if lost else Color("#ff9fc0"))


func _is_mirror_node_or_period(node: Chart.ChartNodeData) -> bool:
	if node != null and node.ext is Dictionary and bool(node.ext.get("mirror", false)):
		return true
	if chart == null or audio_clock == null:
		return false
	var now_t := audio_clock.get_song_time_sec()
	for n: Chart.ChartNodeData in chart.nodes:
		if n != null and n.ext is Dictionary and bool(n.ext.get("mirror", false)):
			if absf(n.time_sec - now_t) <= 1.0:
				return true
	return false


func _is_unassisted_section(song_time: float) -> bool:
	if chart == null or chart.rail_sequence == null:
		return true
	var mode := chart.rail_sequence.mode_at(song_time)
	if mode != "guided":
		return true
	var active := chart.rail_sequence.show_event(song_time)
	if not active.is_empty() and not _rail_group_skipped(active) and chart.rail_sequence.is_puzzle_at(song_time, active):
		return true
	return false


func _build_item_and_unlock_overlays() -> void:
	_item_fx_layer = _get_layer("ShopItemFxLayer", 35)
	var root := Control.new()
	root.name = "ItemFxRoot"
	root.position = Vector2.ZERO
	root.size = Vector2(1040, 720)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_item_fx_layer.add_child(root)

	# 1. 开场提示：「群星指引着你。」
	_star_banner_panel = PanelContainer.new()
	_star_banner_panel.position = Vector2(300, 120)
	_star_banner_panel.size = Vector2(440, 62)
	_star_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var star_sb := StyleBoxFlat.new()
	star_sb.bg_color = Color(0.06, 0.09, 0.16, 0.88)
	star_sb.border_color = Color(0.95, 0.85, 0.52, 0.92)
	star_sb.set_border_width_all(2)
	star_sb.set_corner_radius_all(10)
	_star_banner_panel.add_theme_stylebox_override("panel", star_sb)
	_star_banner_panel.hide()
	root.add_child(_star_banner_panel)

	_star_banner_label = Label.new()
	_star_banner_label.text = "群星指引着你。"
	_star_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_star_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_star_banner_label.add_theme_font_size_override("font_size", 24)
	_star_banner_label.add_theme_color_override("font_color", Color("#fff2c2"))
	_star_banner_panel.add_child(_star_banner_label)

	# 2. 日心游记 5 秒主动复活按钮
	_revive_prompt_panel = PanelContainer.new()
	_revive_prompt_panel.position = Vector2(280, 520)
	_revive_prompt_panel.size = Vector2(480, 76)
	var rev_sb := StyleBoxFlat.new()
	rev_sb.bg_color = Color(0.07, 0.10, 0.19, 0.94)
	rev_sb.border_color = Color(1.0, 0.86, 0.45, 0.95)
	rev_sb.set_border_width_all(2)
	rev_sb.set_corner_radius_all(10)
	_revive_prompt_panel.add_theme_stylebox_override("panel", rev_sb)
	_revive_prompt_panel.hide()
	root.add_child(_revive_prompt_panel)

	_revive_prompt_btn = Button.new()
	_revive_prompt_btn.text = "发动「日心游记」复活 (Space / 点击)"
	_revive_prompt_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_revive_prompt_btn.add_theme_font_size_override("font_size", 20)
	_revive_prompt_btn.pressed.connect(_trigger_heliocentric_revive)
	_revive_prompt_panel.add_child(_revive_prompt_btn)

	# 3. 日心游记开大演出覆盖层
	_revive_cutscene_root = Control.new()
	_revive_cutscene_root.position = Vector2.ZERO
	_revive_cutscene_root.size = Vector2(1040, 720)
	_revive_cutscene_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_revive_cutscene_root.hide()
	root.add_child(_revive_cutscene_root)

	var sky_bg := ColorRect.new()
	sky_bg.position = Vector2.ZERO
	sky_bg.size = Vector2(1040, 720)
	sky_bg.color = Color(0.03, 0.04, 0.09, 0.96)
	_revive_cutscene_root.add_child(sky_bg)

	_revive_cutscene_art_box = PanelContainer.new()
	_revive_cutscene_art_box.position = Vector2(220, 120)
	_revive_cutscene_art_box.size = Vector2(600, 260)
	var art_sb := StyleBoxFlat.new()
	art_sb.bg_color = Color.WHITE
	art_sb.border_color = Color(0.95, 0.78, 0.35, 1.0)
	art_sb.set_border_width_all(3)
	art_sb.set_corner_radius_all(8)
	_revive_cutscene_art_box.add_theme_stylebox_override("panel", art_sb)
	_revive_cutscene_art_box.hide()
	_revive_cutscene_root.add_child(_revive_cutscene_art_box)

	var art_lbl := Label.new()
	art_lbl.text = "没画完（日心游记 · 开大画面）"
	art_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	art_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	art_lbl.add_theme_font_size_override("font_size", 28)
	art_lbl.add_theme_color_override("font_color", Color.RED)
	_revive_cutscene_art_box.add_child(art_lbl)

	_revive_cutscene_text = Label.new()
	_revive_cutscene_text.position = Vector2(120, 415)
	_revive_cutscene_text.size = Vector2(800, 180)
	_revive_cutscene_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_revive_cutscene_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_revive_cutscene_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_revive_cutscene_text.add_theme_font_size_override("font_size", 28)
	_revive_cutscene_text.add_theme_color_override("font_color", Color("#f8eed6"))
	_revive_cutscene_root.add_child(_revive_cutscene_text)

	# 4. 玩家版 F2 制谱器解锁代码弹窗
	_f2_unlock_root = Control.new()
	_f2_unlock_root.position = Vector2.ZERO
	_f2_unlock_root.size = Vector2(1040, 720)
	_f2_unlock_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_f2_unlock_root.hide()
	root.add_child(_f2_unlock_root)

	var dim := ColorRect.new()
	dim.position = Vector2.ZERO
	dim.size = Vector2(1040, 720)
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	_f2_unlock_root.add_child(dim)

	var modal := PanelContainer.new()
	modal.position = Vector2(270, 210)
	modal.size = Vector2(500, 270)
	var modal_sb := StyleBoxFlat.new()
	modal_sb.bg_color = Color(0.11, 0.14, 0.17, 0.97)
	modal_sb.border_color = Color(0.60, 0.86, 0.98, 0.92)
	modal_sb.set_border_width_all(2)
	modal_sb.set_corner_radius_all(10)
	modal_sb.content_margin_left = 22
	modal_sb.content_margin_right = 22
	modal_sb.content_margin_top = 18
	modal_sb.content_margin_bottom = 18
	modal.add_theme_stylebox_override("panel", modal_sb)
	_f2_unlock_root.add_child(modal)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	modal.add_child(vbox)

	var m_title := Label.new()
	m_title.text = "制谱器解锁（开发者模式）"
	m_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m_title.add_theme_font_size_override("font_size", 22)
	m_title.add_theme_color_override("font_color", Color("#eef6ff"))
	vbox.add_child(m_title)

	var m_hint := Label.new()
	m_hint.text = "请输入当前存档「天体接收器模型」提供的解锁代码，验证通过后将永久解锁本存档 F2 制谱器。"
	m_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	m_hint.add_theme_font_size_override("font_size", 14)
	m_hint.add_theme_color_override("font_color", Color("#b8ccd8"))
	vbox.add_child(m_hint)

	_f2_code_input = LineEdit.new()
	_f2_code_input.placeholder_text = "例如：B1-XXXXXX"
	_f2_code_input.custom_minimum_size = Vector2(0, 38)
	_f2_code_input.text_submitted.connect(func(_t: String) -> void: _submit_f2_unlock_code())
	vbox.add_child(_f2_code_input)

	_f2_status_label = Label.new()
	_f2_status_label.text = ""
	_f2_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_f2_status_label.add_theme_font_size_override("font_size", 14)
	_f2_status_label.add_theme_color_override("font_color", Color("#ff9494"))
	vbox.add_child(_f2_status_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	vbox.add_child(btn_row)

	var confirm_btn := Button.new()
	confirm_btn.text = "确认解锁"
	confirm_btn.custom_minimum_size = Vector2(128, 36)
	confirm_btn.pressed.connect(_submit_f2_unlock_code)
	btn_row.add_child(confirm_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "取消"
	cancel_btn.custom_minimum_size = Vector2(100, 36)
	cancel_btn.pressed.connect(_close_f2_unlock_modal)
	btn_row.add_child(cancel_btn)


func _show_star_opening_banner(message: String) -> void:
	if _star_banner_panel == null or _star_banner_label == null:
		return
	_star_banner_label.text = message
	_star_banner_panel.modulate.a = 0.0
	_star_banner_panel.show()
	var tw := create_tween()
	tw.tween_property(_star_banner_panel, "modulate:a", 1.0, 0.35)
	tw.tween_interval(2.4)
	tw.tween_property(_star_banner_panel, "modulate:a", 0.0, 0.45)
	tw.tween_callback(_star_banner_panel.hide)


func _update_revive_prompt_text() -> void:
	if _revive_prompt_btn != null:
		_revive_prompt_btn.text = "发动「日心游记」复活 [Space / 点击] (%.1fs)" % _heliocentric_window_remaining


func _trigger_heliocentric_revive() -> void:
	if not _heliocentric_window_active or not _heliocentric_revive_available or _heliocentric_cutscene_playing:
		return
	_used_trio_rescue_this_run = true
	_heliocentric_window_active = false
	_heliocentric_revive_available = false
	_heliocentric_cutscene_playing = true
	if _revive_prompt_panel != null:
		_revive_prompt_panel.hide()
	blue_lever.set_input_enabled(false)
	audio_clock.set_paused(true)

	if _revive_cutscene_root != null:
		_revive_cutscene_art_box.hide()
		_revive_cutscene_root.show()
		var lines: Array[String] = [
			"深渊的尽头剩下一片星空。",
			"星空是寂冷无边的黑暗",
			"如今，在温暖明亮的余晖下",
			"我们何去何从？",
		]
		for line: String in lines:
			if not is_instance_valid(self) or not is_inside_tree():
				return
			_revive_cutscene_text.text = line
			await get_tree().create_timer(1.25).timeout
		if not is_instance_valid(self) or not is_inside_tree():
			return
		_revive_cutscene_art_box.show()
		_revive_cutscene_text.text = "群星指引着我。"
		await get_tree().create_timer(1.6).timeout
		if not is_instance_valid(self) or not is_inside_tree():
			return
		_revive_cutscene_art_box.hide()
		_revive_cutscene_root.hide()

	# 复活并恢复列车正常运行
	if _last_fall_event_key >= 0:
		_rail_decisions[_last_fall_event_key] = "hit"
		_last_fall_event_key = -1
	_gap_fall_active = false
	_gap_fall_anchor = Vector3(INF, INF, INF)
	hazard_timer = 0.0
	_set_hazard_state(HazardState.NORMAL)
	world_view.set_orbit_fall(0.0)
	var switchman := world_view.get_node_or_null("SwitchmanLayer") as Node2D
	if switchman != null:
		switchman.position.y = _actor_y
	_heliocentric_cutscene_playing = false
	blue_lever.set_input_enabled(true)
	audio_clock.set_paused(false)
	_show_feedback("群星指引着我 · 列车已重回轨道", Color("#ffe99c"))


func _open_f2_unlock_modal() -> void:
	if _f2_unlock_root == null:
		return
	_f2_code_input.text = ""
	_f2_status_label.text = ""
	_f2_unlock_root.show()
	_f2_code_input.grab_focus()


func _close_f2_unlock_modal() -> void:
	if _f2_unlock_root != null:
		_f2_unlock_root.hide()


func _submit_f2_unlock_code() -> void:
	var res := Saves.unlock_chart_editor_with_code(_f2_code_input.text)
	if bool(res.get("ok", false)):
		_close_f2_unlock_modal()
		_show_feedback("制谱器已永久解锁！", Color("#7ff2c2"))
		set_chart_editor_open(true)
	else:
		_f2_status_label.text = "代码错误，请确认当前存档「天体接收器模型」提供的代码。"


# ==============================================================================
# V2.0 行车主控集成：字体、教学引导、事件导演、确认框、装备检定、镜子门、猫咪、单轨送客
# ==============================================================================

func _get_ui_font() -> Font:
	if _ui_font != null:
		return _ui_font
	var primary: Font = load(UI_FONT_PATH) as Font if ResourceLoader.exists(UI_FONT_PATH) else null
	if primary == null:
		primary = load(UI_FONT_FALLBACK_2_PATH) as Font if ResourceLoader.exists(UI_FONT_FALLBACK_2_PATH) else null
	if primary == null:
		return null
	var fallbacks: Array[Font] = []
	for fb_path: String in [UI_FONT_FALLBACK_PATH, UI_FONT_FALLBACK_2_PATH]:
		if ResourceLoader.exists(fb_path):
			var fb := load(fb_path) as Font
			if fb != null and fb != primary:
				fallbacks.append(fb)
	if primary is FontFile and not fallbacks.is_empty():
		var copy := (primary as FontFile).duplicate() as FontFile
		copy.fallbacks = fallbacks
		_ui_font = copy
	else:
		_ui_font = primary
	return _ui_font


func _apply_ui_font_theme(control: Node, default_size: int = 20) -> void:
	if control == null:
		return
	var face := _get_ui_font()
	if face == null:
		return
	var t := Theme.new()
	t.default_font = face
	t.default_font_size = default_size
	control.theme = t


func _build_v2_overlays() -> void:
	var v2_layer: CanvasLayer = _get_layer("V2ModalLayer", 38)
	var v2_root := Control.new()
	v2_root.name = "V2ModalRoot"
	v2_root.position = Vector2.ZERO
	v2_root.size = Vector2(1040, 720)
	v2_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_ui_font_theme(v2_root, 20)
	v2_layer.add_child(v2_root)

	# 2. 统一“要继续吗？”确认弹窗（暂停重开 & 失败重试共用，确认后直接重开不额外黑屏）
	_continue_confirm_root = Control.new()
	_continue_confirm_root.name = "ContinueConfirmModal"
	_continue_confirm_root.size = Vector2(1040, 720)
	_continue_confirm_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_continue_confirm_root.hide()
	v2_root.add_child(_continue_confirm_root)

	var c_dim := ColorRect.new()
	c_dim.size = Vector2(1040, 720)
	c_dim.color = Color(0.0, 0.0, 0.0, 0.56)
	_continue_confirm_root.add_child(c_dim)

	var c_panel := PanelContainer.new()
	c_panel.position = Vector2(320, 250)
	c_panel.size = Vector2(400, 190)
	var c_sb := StyleBoxFlat.new()
	c_sb.bg_color = Color(0.09, 0.13, 0.17, 0.96)
	c_sb.border_color = Color("#7fdcf2")
	c_sb.set_border_width_all(2)
	c_sb.set_corner_radius_all(12)
	c_sb.set_content_margin_all(22)
	c_panel.add_theme_stylebox_override("panel", c_sb)
	_continue_confirm_root.add_child(c_panel)

	var c_vbox := VBoxContainer.new()
	c_vbox.add_theme_constant_override("separation", 18)
	c_panel.add_child(c_vbox)

	var c_title := Label.new()
	c_title.text = "要继续吗？"
	c_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c_title.add_theme_font_size_override("font_size", 26)
	c_title.add_theme_color_override("font_color", Color("#f2f7fa"))
	c_vbox.add_child(c_title)

	var c_hint := Label.new()
	c_hint.text = "将立即重置本关并刷新当局道具次数。"
	c_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c_hint.add_theme_font_size_override("font_size", 15)
	c_hint.add_theme_color_override("font_color", Color("#b8ccd8"))
	c_vbox.add_child(c_hint)

	var c_btns := HBoxContainer.new()
	c_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	c_btns.add_theme_constant_override("separation", 24)
	c_vbox.add_child(c_btns)

	var c_yes := Button.new()
	c_yes.text = "继续"
	c_yes.custom_minimum_size = Vector2(116, 40)
	c_yes.pressed.connect(_confirm_continue_restart)
	c_btns.add_child(c_yes)

	var c_no := Button.new()
	c_no.text = "取消"
	c_no.custom_minimum_size = Vector2(116, 40)
	c_no.pressed.connect(func() -> void: _continue_confirm_root.hide())
	c_btns.add_child(c_no)

	# 3. 行车前 2 秒黑屏装备检定（含集齐 CG 占位）
	_equip_check_root = Control.new()
	_equip_check_root.name = "EquipmentCheckOverlay"
	_equip_check_root.size = Vector2(1040, 720)
	_equip_check_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_equip_check_root.hide()
	v2_root.add_child(_equip_check_root)

	var eq_bg := ColorRect.new()
	eq_bg.size = Vector2(1040, 720)
	eq_bg.color = Color(0.02, 0.025, 0.035, 0.98)
	_equip_check_root.add_child(eq_bg)

	_equip_check_title = Label.new()
	_equip_check_title.position = Vector2(120, 120)
	_equip_check_title.size = Vector2(800, 56)
	_equip_check_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_equip_check_title.add_theme_font_size_override("font_size", 30)
	_equip_check_title.add_theme_color_override("font_color", Color("#f6e5b8"))
	_equip_check_root.add_child(_equip_check_title)

	_equip_check_cg_box = PanelContainer.new()
	_equip_check_cg_box.position = Vector2(240, 195)
	_equip_check_cg_box.size = Vector2(560, 220)
	var cg_sb := StyleBoxFlat.new()
	cg_sb.bg_color = Color(0.10, 0.13, 0.18, 0.94)
	cg_sb.border_color = Color("#f3d79b")
	cg_sb.set_border_width_all(2)
	cg_sb.set_corner_radius_all(10)
	_equip_check_cg_box.add_theme_stylebox_override("panel", cg_sb)
	_equip_check_cg_box.hide()
	_equip_check_root.add_child(_equip_check_cg_box)

	var cg_placeholder := Label.new()
	cg_placeholder.text = "【三件信物共鸣 CG 占位】\n群星指引着你。"
	cg_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cg_placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cg_placeholder.add_theme_font_size_override("font_size", 24)
	cg_placeholder.add_theme_color_override("font_color", Color("#ffe9b0"))
	_equip_check_cg_box.add_child(cg_placeholder)

	_equip_check_body = Label.new()
	_equip_check_body.position = Vector2(160, 440)
	_equip_check_body.size = Vector2(720, 180)
	_equip_check_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_equip_check_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_equip_check_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_equip_check_body.add_theme_font_size_override("font_size", 22)
	_equip_check_body.add_theme_color_override("font_color", Color("#d8eef7"))
	_equip_check_root.add_child(_equip_check_body)

	# 4. 第 4 关小窗口剧情面板
	_mini_story_root = Control.new()
	_mini_story_root.name = "MiniStoryOverlay"
	_mini_story_root.size = Vector2(1040, 720)
	_mini_story_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_mini_story_root.hide()
	v2_root.add_child(_mini_story_root)

	var ms_dim := ColorRect.new()
	ms_dim.size = Vector2(1040, 720)
	ms_dim.color = Color(0.0, 0.0, 0.0, 0.52)
	_mini_story_root.add_child(ms_dim)

	var ms_panel := PanelContainer.new()
	ms_panel.position = Vector2(180, 170)
	ms_panel.size = Vector2(680, 340)
	var ms_sb := StyleBoxFlat.new()
	ms_sb.bg_color = Color(0.08, 0.11, 0.14, 0.96)
	ms_sb.border_color = Color("#e8d6a8")
	ms_sb.set_border_width_all(2)
	ms_sb.set_corner_radius_all(12)
	ms_sb.set_content_margin_all(24)
	ms_panel.add_theme_stylebox_override("panel", ms_sb)
	_mini_story_root.add_child(ms_panel)

	var ms_vbox := VBoxContainer.new()
	ms_vbox.add_theme_constant_override("separation", 16)
	ms_panel.add_child(ms_vbox)

	_mini_story_title = Label.new()
	_mini_story_title.text = "途中插曲"
	_mini_story_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mini_story_title.add_theme_font_size_override("font_size", 24)
	_mini_story_title.add_theme_color_override("font_color", Color("#f5dfb0"))
	ms_vbox.add_child(_mini_story_title)

	_mini_story_body = Label.new()
	_mini_story_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mini_story_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mini_story_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mini_story_body.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mini_story_body.add_theme_font_size_override("font_size", 20)
	_mini_story_body.add_theme_color_override("font_color", Color("#edf4f7"))
	ms_vbox.add_child(_mini_story_body)

	_mini_story_btn = Button.new()
	_mini_story_btn.text = "继续行车"
	_mini_story_btn.custom_minimum_size = Vector2(160, 42)
	_mini_story_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_mini_story_btn.pressed.connect(_on_mini_story_continue_pressed)
	ms_vbox.add_child(_mini_story_btn)

	# 5. 第二关“单轨送客”右侧 HUD（委托给 Level2MonorailController）
	var hud_root: Control = _get_control(_get_layer("HudLayer", 10), "HudRoot")
	_level2_ctrl.setup_hud(hud_root)


func _configure_event_director(is_preview: bool = false) -> void:
	if _event_director == null:
		return
	_is_preview_event_run = is_preview
	var first_clear_done := Saves.has_chapter_grade(1)
	var multi_loop := Saves.is_multi_loop()
	_level1_guide_enabled = not is_preview and not first_clear_done and not multi_loop
	_first_boarding_pending = _show_level1_guide()
	var bound_events: Array = chart.bound_events if chart != null else []
	_event_director.configure_for_run(_active_slot, bound_events, {
		"is_first_clear_done": first_clear_done,
		"is_preview": is_preview,
		"is_multi_loop": multi_loop,
	})


func _control_center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)


func _update_tutorial_mirror_route(time: float) -> void:
	if not _uses_level1_route() or not bool(_mirror_state.get("active", false)) or bool(_mirror_state.get("merging", false)):
		return
	var sequence := chart.rail_sequence
	var rail := sequence.route_section(time, _rail_decisions)
	var lane := sequence.world_point(rail, time).x / sequence.LANE_WIDTH
	current_lane = roundi(lane)
	_mirror_state["entity_lane"] = lane
	_mirror_state["mirror_lane"] = 2.0 * float(_mirror_state["center_lane"]) - lane


func _update_tutorial_presentation(time: float) -> void:
	if _show_level1_guide():
		_tutorial_overlay.advance(time)
	for note: Chart.ChartNodeData in chart.route_notes(_rail_decisions):
		if note.ext.get("guide_hint") != true or note.time_sec < _run_start_sec or resolved_ids.has(note.id):
			continue
		if time >= note.time_sec - chart.get_node_lead_time(note) and _tutorial_pointer_note == null:
			_tutorial_pointer_note = note
			_tutorial_overlay.set_pointer("note", time)
			break
	var target := Vector2(470, 290)
	var stage := world_view.orbit_stage()
	match _tutorial_overlay.pointer_target:
		"lever":
			target = _control_center(stick) - Vector2(0, 90)
		"note":
			if _tutorial_pointer_note != null:
				var note := _tutorial_pointer_note
				var progress := clampf(1.0 - (note.time_sec - time) / chart.get_node_lead_time(note), 0.0, 1.0)
				var local := Vector2(41.0 if note.direction == "left" else 112.0, lerpf(25.0, 369.0, progress))
				target = rhythm_chart.get_global_transform_with_canvas() * (local * (rhythm_chart.size / Vector2(155, 438)))
		"chart":
			target = _control_center(rhythm_chart)
		"train", "gate":
			if stage != null and stage._camera != null:
				var point: Vector3 = stage.map_position + Vector3.UP
				if _tutorial_overlay.pointer_target == "gate":
					var sequence := chart.rail_sequence
					var door: Dictionary = sequence.route_section(35.2, _rail_decisions)
					point = sequence.world_point(door, 35.2) + Vector3.UP * 1.7
				target = stage.get_global_transform_with_canvas() * stage._camera.unproject_position(point)
				target = target.clamp(Vector2(90, 70), Vector2(940, 510))
	_tutorial_overlay.move_pointer(time, target)


func _on_event_control_changed(controls: Dictionary) -> void:
	var c_train := str(controls.get("control_train", "keep"))
	var c_music := str(controls.get("control_music", "keep"))
	var c_chart := str(controls.get("control_chart", "keep"))
	var c_input := str(controls.get("control_input", "keep"))
	if c_train == "pause" or c_train == "stop":
		_event_paused_train = true
	elif c_train == "resume":
		_event_paused_train = false
	if c_music == "pause" or c_music == "stop":
		_event_paused_music = true
		if audio_clock != null:
			audio_clock.set_paused(true)
	elif c_music == "resume":
		_event_paused_music = false
		if audio_clock != null and game_state == GameState.RUNNING:
			audio_clock.set_paused(false)
	if c_chart == "pause" or c_chart == "stop":
		_event_paused_chart = true
	elif c_chart == "resume":
		_event_paused_chart = false
	if c_input == "lock":
		_event_locked_input = true
		if blue_lever != null:
			blue_lever.set_input_enabled(false)
	elif c_input == "unlock":
		_event_locked_input = false
		if blue_lever != null and game_state == GameState.RUNNING:
			blue_lever.set_input_enabled(true)


func _on_mini_story_requested(event_data: Dictionary) -> void:
	if _mini_story_root == null:
		if _event_director != null:
			_event_director.complete_active_event()
		return
	_mini_story_active = true
	if audio_clock != null:
		audio_clock.set_paused(true)
	if blue_lever != null:
		blue_lever.set_input_enabled(false)
	_mini_story_title.text = str(event_data.get("title", "途中插曲"))
	var body := str(event_data.get("dialogue", event_data.get("text", event_data.get("clear_condition", "")))).strip_edges()
	if body.is_empty():
		body = "列车暂歇片刻。点击继续，沿着未走完的铁轨前行。"
	_mini_story_body.text = body
	_mini_story_root.show()


func _on_mini_story_continue_pressed() -> void:
	if not _mini_story_active:
		return
	_mini_story_active = false
	if _mini_story_root != null:
		_mini_story_root.hide()
	if DisplayServer.get_name() != "headless" and _restart_cover != null:
		_restart_cover.color = Color(0.0, 0.0, 0.0, 0.0)
		_restart_cover.show()
		var tw := create_tween()
		tw.tween_property(_restart_cover, "color:a", 1.0, 0.16)
		tw.tween_interval(0.08)
		tw.tween_property(_restart_cover, "color:a", 0.0, 0.16)
		await tw.finished
		if not is_instance_valid(self) or not is_inside_tree():
			return
		_restart_cover.hide()
	if _event_director != null:
		_event_director.complete_active_event()


func _on_director_event_finished(_event_id: String, continue_remaining: bool, end_return_mode: String) -> void:
	if continue_remaining:
		return
	if _is_preview_event_run:
		_show_feedback("事件预览结束（未推进主线）", Color("#7fdcf2"))
		return
	match end_return_mode:
		"duty_room", "level4_pre_departure":
			_home(false, false)
		"result":
			_on_track_finished()
		"next_level", "loop_next":
			_on_enter_multi_loop_pressed()


func _on_director_ending_requested(ending_id: String, context: Dictionary) -> void:
	_level4_ending_context = context.duplicate(true)
	if not ending_id.is_empty():
		_show_feedback("达成结局：%s" % _ending_display_name(ending_id), Color("#f6e5b8"))


func _on_editor_event_preview_requested(event_data: Dictionary) -> void:
	if _event_director == null or event_data.is_empty():
		return
	_is_preview_event_run = true
	_event_director.configure_for_run(_active_slot, [event_data], {
		"is_first_clear_done": true,
		"is_preview": true,
		"is_multi_loop": false,
	})
	var t := float(event_data.get("trigger_time_sec", 0.0))
	_event_director.evaluate(t, true)


func _on_enter_multi_loop_pressed() -> void:
	if _is_preview_event_run:
		return
	Saves.start_next_loop()
	get_tree().set_meta("shift_slot", 1)
	_select_level(1)


func _ending_display_name(ending_id: String) -> String:
	match ending_id:
		"escape":
			return "出逃结局"
		"control":
			return "掌控结局"
		"normal_stop":
			return "常态停靠结局"
		_:
			return ending_id


func _commit_chapter_progress_if_needed(grade: String = "") -> bool:
	if _chapter_committed_this_run or _is_preview_event_run:
		return true
	_chapter_committed_this_run = true
	var effective_score := maxi(0, score + (_monorail_hidden_score if _is_monorail_mode() else 0))
	var opts := {
		"level_id": "level%d" % _active_slot,
		"award_currency": true,
		"pending_return_home": true,
	}
	if not grade.is_empty():
		opts["grade"] = grade
	if _active_slot == 4 and not _level4_ending_context.is_empty():
		opts["ending_id"] = str(_level4_ending_context.get("ending_id", ""))
	var res := Saves.complete_chapter(_active_slot, effective_score, opts)
	if _active_slot == 2:
		get_tree().set_meta("enter_level3_directly", true)
	return bool(res.get("ok", false))


func _show_continue_confirm() -> void:
	if _restarting or countdown or exit_confirm.visible:
		return
	if _continue_confirm_root == null:
		restart_level()
		return
	_continue_confirm_root.show()


func _confirm_continue_restart() -> void:
	if _continue_confirm_root != null:
		_continue_confirm_root.hide()
	calibrating = false
	audio_clock.stop_metronome_tick()
	# 不插入额外黑屏，直接重置当局状态并刷新道具次数
	restart_level()


func _should_show_pre_run_equipment_check() -> bool:
	if _equip_check_done_for_run or _equip_check_root == null:
		return false
	if DisplayServer.get_name() == "headless":
		return false
	return (
		Saves.has_item(Saves.ITEM_AUTO_GIMBAL)
		or Saves.has_item(Saves.ITEM_GARDENING_KIT)
		or Saves.has_item(Saves.ITEM_INFINITE_MIRROR)
		or Saves.has_all_trio_items()
	)


func _run_pre_run_equipment_check() -> void:
	_equip_check_active = true
	_equip_check_done_for_run = true
	start_button.disabled = true
	pause_button.disabled = true
	var has_trio := Saves.has_all_trio_items()
	var lines: PackedStringArray = []
	if Saves.has_item(Saves.ITEM_AUTO_GIMBAL):
		lines.append("✓ 一次性自动化云台：自动正确纠偏一次（手与摇杆分离）")
	if Saves.has_item(Saves.ITEM_INFINITE_MIRROR):
		lines.append("✓ 无暇化妆镜：穿越镜子门后散发青色光芒直至回归")
	if Saves.has_item(Saves.ITEM_GARDENING_KIT):
		lines.append("✓ 园艺套装：轨道盛放玫瑰（避开 +100 / 撞击 -75 清连击）")
	if has_trio:
		_equip_check_title.text = "群星指引着你。"
		_equip_check_cg_box.show()
	else:
		_equip_check_title.text = "行车前装备检定"
		_equip_check_cg_box.hide()
	_equip_check_body.text = "\n".join(lines)
	_equip_check_root.show()
	await get_tree().create_timer(EQUIP_CHECK_DURATION_SEC).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	_equip_check_root.hide()
	_equip_check_active = false
	if game_state == GameState.IDLE:
		_begin_start_gate_sequence()


func _play_gimbal_auto_lever_fx(direction: String) -> void:
	if not is_instance_valid(stick):
		return
	var dir_sign := -1.0 if direction == "left" else 1.0
	if stick_motion:
		stick_motion.kill()
	stick_motion = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	stick_motion.tween_property(stick, "rotation", dir_sign * 0.14, 0.08)
	stick_motion.tween_property(stick, "rotation", 0.0, 0.22)


func _reset_mirror_state() -> void:
	_mirror_state = {
		"active": false,
		"center_lane": 0,
		"entity_lane": 0,
		"mirror_lane": 0,
		"makeup_glow": false,
		"merging": false,
		"merge_progress": 0.0,
		"surviving_is_mirror": false,
		"colliding": false,
		"collision_phase": 0.0,
	}
	if world_view != null:
		world_view.sync_mirror_state(_mirror_state)


func _advance_mirror_merge(delta: float) -> void:
	if not bool(_mirror_state.get("active", false)) or not bool(_mirror_state.get("merging", false)):
		return
	var next_prog := clampf(float(_mirror_state.get("merge_progress", 0.0)) + delta / MIRROR_MERGE_DURATION_SEC, 0.0, 1.0)
	_mirror_state["merge_progress"] = next_prog
	if next_prog >= 1.0:
		_mirror_state["active"] = false
		_mirror_state["merging"] = false
		_mirror_state["merge_progress"] = 0.0
	world_view.sync_mirror_state(_mirror_state)


# ==============================================================================
# 第二关“单轨送客”模式（chart.chart_mode == "monorail_dropoff"）
# ==============================================================================

func _is_monorail_mode() -> bool:
	return chart != null and _active_slot != 2 and chart.chart_mode == "monorail_dropoff"


func _reset_monorail_state() -> void:
	_monorail_hidden_score = 0
	_level2_ctrl.reset(chart)


func _apply_monorail_hud_layout() -> void:
	var monorail := _is_monorail_mode() and not editor_mode_active
	_apply_b1_hud_layout()
	_level2_ctrl.set_visible_hud(monorail)
	if is_instance_valid(strip):
		strip.visible = not monorail and _active_slot != 1
	if monorail:
		rhythm_chart.hide()
		track_slots.hide()
		combo_label.hide()
		score_label.get_parent().hide()
	else:
		combo_label.show()
		score_label.get_parent().show()


func _monorail_callbacks() -> Dictionary:
	return {
		"on_hit": func(pts: int, msg: String) -> void:
			hit_count += 1
			combo += 1
			max_combo = maxi(max_combo, combo)
			score += pts
			_monorail_hidden_score += pts
			_update_score_labels()
			_show_feedback(msg, Color("#68f5c8")),
		"on_miss": func(is_wrong: bool, msg: String) -> void:
			if is_wrong:
				wrong_count += 1
			else:
				miss_count += 1
			combo = 0
			_monorail_hidden_score -= 50
			_update_score_labels()
			if not msg.is_empty():
				_show_feedback(msg, Color("#ff895a")),
		"on_feedback": func(msg: String, col: Color) -> void:
			_show_feedback(msg, col),
	}


func _handle_monorail_lever_input(song_time: float, direction: String) -> void:
	var previous_direction: int = _level2_ctrl.train_direction
	_level2_ctrl.handle_input(song_time, direction, chart, _effective_judge_window_sec(), _monorail_callbacks())
	if _level2_ctrl.train_direction != previous_direction:
		Sfx.play(self, "hit")


func _tick_monorail_dropoff(song_time: float, delta: float = 0.0) -> void:
	var previous_direction: int = _level2_ctrl.train_direction
	_level2_ctrl.tick(song_time, delta, chart, world_view, _effective_judge_window_sec(), _monorail_callbacks())
	if _level2_ctrl.train_direction != previous_direction:
		Sfx.play(self, "hit")


func _sync_monorail_stage(song_time: float) -> void:
	_level2_ctrl.sync_stage(song_time, chart, world_view)



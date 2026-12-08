extends Control

## 首次入场光圈演出 + 首关 5 步三帧引导状态机
## 严格遵循字体规范：仅使用 KeinanMaruPopJP.ttf（回退 KeinanPop.ttf -> SumrSans.ttf），严禁 SystemFont。

signal intro_aperture_finished
signal tutorial_started(guide_id: String)
signal tutorial_passed(guide_id: String)
signal tutorial_wrong_action(guide_id: String, action_name: String)
signal auto_action_triggered(step_id: String, action_name: String)
signal sequence_finished
signal departure_requested
signal departure_finished

const ArtB1 = preload("res://scripts/level1/b1_art.gd")

const UI_FONT_PATH := "res://assets/fonts/KeinanMaruPopJP.ttf"
const UI_FONT_FALLBACK_PATH := "res://assets/fonts/KeinanPop.ttf"
const UI_FONT_FALLBACK_2_PATH := "res://assets/fonts/SumrSans.ttf"
const GUIDE_PATH := "user://first_departure.cfg"
const DEFAULT_GUIDE_LINES := "点右下角的红色按钮，我们发车吧！\n看上方，那就是我们正在驾驶的列车。\n左边是小地图，蓝点会跟着列车移动。\n前方轨道上有杂草，等车头撞过去。\n杂草撞散了。遇到其他障碍时，记得留意轨道。\n准备好了？接下来跟着右侧谱面的节拍行车。"
const DEPARTURE_PORTRAITS := [80, 85, 85, 80, 87, 80]
const DEPARTURE_DURATIONS := [1.2, 1.1, 1.1, 1.0, 2.6, 2.6]
const DEPARTURE_TARGETS := [Vector2(1095, 754), Vector2(650, 264), Vector2(282, 415), Vector2(655, 357)]
const PORTRAIT_RECTS := {
	"guide_80": Rect2(731, 230, 200, 374),
	"guide_85": Rect2(747, 239, 227, 348),
	"guide_87": Rect2(714, 236, 225, 365),
}
const PORTRAIT_OPTIONS: Array[Dictionary] = [
	{"label": "列车立绘 80", "path": "res://assets/b1/guide_80.png"},
	{"label": "列车立绘 85", "path": "res://assets/b1/guide_85.png"},
	{"label": "列车立绘 87", "path": "res://assets/b1/guide_87.png"},
	{"label": "主角·正常", "path": "res://assets/b1/34.png"},
	{"label": "主角·思考", "path": "res://assets/b1/35.png"},
	{"label": "主角·提示", "path": "res://assets/b1/36.png"},
	{"label": "主角·微笑", "path": "res://assets/b1/37.png"},
	{"label": "值班·常规", "path": "res://assets/sprites/ui/duty_room/duty_room_pose_normal.png"},
	{"label": "值班·发呆", "path": "res://assets/sprites/ui/duty_room/duty_room_pose_absent.png"},
	{"label": "值班·执笔", "path": "res://assets/sprites/ui/duty_room/duty_room_pose_pen.png"},
	{"label": "值班·休息", "path": "res://assets/sprites/ui/duty_room/duty_room_pose_resting.png"},
	{"label": "黑猫 0", "path": "res://assets/b1/cat0.png"},
	{"label": "黑猫 1", "path": "res://assets/b1/cat1.png"},
	{"label": "黑猫 2", "path": "res://assets/b1/cat2.png"},
	{"label": "黑猫 3", "path": "res://assets/b1/cat3.png"},
	{"label": "乘客 0", "path": "res://assets/b2/passenger_0.png"},
	{"label": "乘客 1", "path": "res://assets/b2/passenger_1.png"},
	{"label": "乘客 2", "path": "res://assets/b2/passenger_2.png"},
	{"label": "乘客 3", "path": "res://assets/b2/passenger_3.png"},
	{"label": "乘客 4", "path": "res://assets/b2/passenger_4.png"},
	{"label": "乘客 5", "path": "res://assets/b2/passenger_5.png"},
]
const PREVIEW_FINGER_TARGETS: Array[Vector2] = [
	Vector2(1184.0, 746.0),
	Vector2(211.0, 434.0),
	Vector2(392.0, 363.0),
	Vector2(1080.0, 296.0),
]

const DEFAULT_CYCLE_SEC: float = 2.0
const DEFAULT_AUTO_TAKEOVER_SEC: float = 4.5
const DEFAULT_TAKEOVER_TRANSITION_SEC: float = 1.4
const DEFAULT_OPERATOR_POS: Vector2 = Vector2(520.0, 440.0)

const FIVE_STEP_ORDER: Array[String] = [
	"start_drive",
	"follow_guide",
	"garden_weed",
	"read_chart",
	"steer_lr",
]

const TAKEOVER_LINES: Array[String] = [
	"噢……",
	"好吧没关系，我们继续",
	"我先帮你拉一下，我们继续",
]

const APERTURE_SHADER_CODE := """
shader_type canvas_item;
uniform vec2 viewport_size = vec2(1040.0, 720.0);
uniform vec2 center_px = vec2(520.0, 440.0);
uniform float radius_px = 110.0;
uniform float feather_px = 28.0;
uniform float mask_alpha = 0.96;

void fragment() {
	vec2 px = UV * viewport_size;
	float dist = length(px - center_px);
	float hole = smoothstep(max(0.0, radius_px - feather_px), radius_px + feather_px, dist);
	COLOR = vec4(0.025, 0.03, 0.028, hole * mask_alpha);
}
"""

enum IntroPhase {
	NONE,
	FOLLOW_OPERATOR,
	ZOOM_OUT,
}

@export var auto_takeover_sec: float = DEFAULT_AUTO_TAKEOVER_SEC
@export var takeover_transition_sec: float = DEFAULT_TAKEOVER_TRANSITION_SEC
@export var intro_follow_duration_sec: float = 1.15
@export var intro_zoom_duration_sec: float = 0.85

var _guides: Dictionary = {}
var _completed_ids: Dictionary = {}
var _active_id: String = ""
var _elapsed_in_cycle: float = 0.0
var _frame_index: int = 0
var _error_timer: float = 0.0

var _ui_built: bool = false
var _ui_font: Font

var _aperture_rect: ColorRect
var _aperture_mat: ShaderMaterial
var _intro_phase: int = IntroPhase.NONE
var _intro_elapsed: float = 0.0
var _intro_operator_pos: Vector2 = DEFAULT_OPERATOR_POS
var _intro_zoom_done_cb: Callable = Callable()

var _sequence_active: bool = false
var _sequence_index: int = -1
var _step_elapsed: float = 0.0
var _in_takeover_transition: bool = false
var _takeover_timer: float = 0.0
var _takeover_line_cursor: int = 0

var _frame_panel: _PlaceholderFrameCanvas
var _frame_rect: TextureRect
var _caption_label: Label
var _takeover_label: Label
var _error_label: Label
var _pointer_finger: _PointerFingerControl

var _preview_active: bool = false
var _preview_lines: PackedStringArray = PackedStringArray()
var _preview_page: int = 0
var _preview_elapsed: float = 0.0
var _preview_done_cb: Callable = Callable()
var _custom_sequence_lines: PackedStringArray = PackedStringArray()

var _preview_shield: Control
var _portrait_rect: TextureRect
var _dialogue_card: Button
var _continue_art: TextureRect
var _departure_round := -1
var _departure_elapsed := 0.0
var _departure_clicked := false
var _departure_start_rect := Rect2()
var _departure_start_pointer: _PointerFingerControl
var _departure_cues: Array[Dictionary] = []
var _psd_to_view := Transform2D(Vector2(0.98, 0), Vector2(0, 1.03), Vector2(-123, -110))
var _preview_cues: Array[Dictionary] = []
var _portrait_cache: Dictionary = {}
var _open_editor_btn: Button

var _timeline_editor_panel: PanelContainer
var _timeline_canvas: _GuideTimelineCanvas
var _timeline_play_btn: Button
var _timeline_snap_btn: CheckButton
var _timeline_status_label: Label
var _cue_text_edit: TextEdit
var _cue_pointer_check: CheckButton
var _cue_pick_pointer_btn: Button
var _cue_portrait_preview: TextureRect
var _cue_portrait_name_label: Label
var _cue_portrait_buttons: Array[Button] = []

var _editor_cues: Array[Dictionary] = []
var _editor_duration_sec: float = 15.0
var _editor_selected_idx: int = -1
var _editor_playhead_sec: float = 0.0
var _editor_playing: bool = false
var _editor_snap_enabled: bool = true
var _editor_picking_pointer: bool = false


static func _is_authoring_mode() -> bool:
	return OS.has_feature("editor") or OS.has_feature("authoring")


static func _default_cues_from_lines(lines_raw: String) -> Array[Dictionary]:
	var parsed := lines_raw.strip_edges().split("\n", false)
	if parsed.is_empty():
		parsed = DEFAULT_GUIDE_LINES.split("\n", false)
	var out: Array[Dictionary] = []
	for i in range(parsed.size()):
		var t := float(i) * 2.5
		var target := _default_pointer_target(i)
		var portrait := "res://assets/b1/guide_%d.png" % DEPARTURE_PORTRAITS[i % DEPARTURE_PORTRAITS.size()]
		out.append({
			"id": "cue_%d" % (i + 1),
			"time_sec": t,
			"duration_sec": DEPARTURE_DURATIONS[i] if i < DEPARTURE_DURATIONS.size() else 2.2,
			"text": parsed[i].strip_edges(),
			"portrait_path": portrait,
			"pointer_target": target,
			"show_pointer": i < DEPARTURE_TARGETS.size(),
		})
	return out


static func _default_pointer_target(index: int) -> Vector2:
	if index >= DEPARTURE_TARGETS.size():
		return Vector2.ZERO
	return Transform2D(Vector2(0.98, 0), Vector2(0, 1.03), Vector2(-123, -110)) * DEPARTURE_TARGETS[index]


static func load_timeline_cues() -> Array[Dictionary]:
	var cfg := ConfigFile.new()
	if cfg.load(GUIDE_PATH) == OK:
		var raw: Variant = cfg.get_value("timeline", "cues", null)
		if raw is Array:
			var out: Array[Dictionary] = []
			for i in range((raw as Array).size()):
				var item: Variant = (raw as Array)[i]
				if not item is Dictionary:
					continue
				var d := item as Dictionary
				var pt_val: Variant = d.get("pointer_target", Vector2(520.0, 420.0))
				var pt := Vector2(520.0, 420.0)
				if pt_val is Vector2:
					pt = pt_val as Vector2
				elif pt_val is Array and (pt_val as Array).size() >= 2:
					pt = Vector2(float(pt_val[0]), float(pt_val[1]))
				out.append({
					"id": str(d.get("id", "cue_%d" % (i + 1))),
					"time_sec": maxf(0.0, float(d.get("time_sec", float(i) * 2.5))),
					"duration_sec": clampf(float(d.get("duration_sec", 2.2)), 0.5, 12.0),
					"text": str(d.get("text", "")),
					"portrait_path": str(d.get("portrait_path", "res://assets/b1/34.png")),
					"pointer_target": pt,
					"show_pointer": bool(d.get("show_pointer", false)),
				})
			out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return float(a.get("time_sec", 0.0)) < float(b.get("time_sec", 0.0))
			)
			# Older versions saved text-only edits to the intro section.
			var legacy_lines := str(cfg.get_value("intro", "lines", "")).strip_edges()
			var timeline_lines := PackedStringArray()
			for cue: Dictionary in out:
				var line := str(cue.text).strip_edges()
				if not line.is_empty():
					timeline_lines.append(line)
			if not legacy_lines.is_empty() and legacy_lines != "\n".join(timeline_lines):
				return _cues_with_edited_lines(legacy_lines.split("\n", false), out)
			return out
	return _default_cues_from_lines(load_guide_lines())


static func load_timeline_duration_sec() -> float:
	var cfg := ConfigFile.new()
	if cfg.load(GUIDE_PATH) == OK:
		var d := float(cfg.get_value("timeline", "duration_sec", 15.0))
		if is_finite(d) and d >= 5.0:
			return d
	return 15.0


static func save_timeline_cues(cues: Array[Dictionary], total_duration: float = 15.0) -> int:
	var sorted := cues.duplicate(true)
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("time_sec", 0.0)) < float(b.get("time_sec", 0.0))
	)
	var lines: PackedStringArray = PackedStringArray()
	for c: Dictionary in sorted:
		var txt := str(c.get("text", "")).strip_edges()
		if not txt.is_empty():
			lines.append(txt)
	var cfg := ConfigFile.new()
	cfg.load(GUIDE_PATH)
	cfg.set_value("timeline", "cues", sorted)
	cfg.set_value("timeline", "duration_sec", maxf(5.0, total_duration))
	cfg.set_value("intro", "lines", "\n".join(lines))
	return cfg.save(GUIDE_PATH)


static func load_guide_lines() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(GUIDE_PATH) == OK:
		if cfg.get_value("timeline", "cues", null) is Array:
			var lines := PackedStringArray()
			for cue: Dictionary in load_timeline_cues():
				lines.append(str(cue.text))
			return "\n".join(lines)
		var saved := str(cfg.get_value("intro", "lines", "")).strip_edges()
		if not saved.is_empty():
			return saved
	return DEFAULT_GUIDE_LINES


static func save_guide_lines(raw_text: String) -> int:
	var cleaned := raw_text.strip_edges()
	if cleaned.is_empty():
		return ERR_INVALID_DATA
	var cues := _cues_with_edited_lines(cleaned.split("\n", false), load_timeline_cues())
	return save_timeline_cues(cues, load_timeline_duration_sec())


static func _cues_with_edited_lines(lines: PackedStringArray, saved_cues: Array[Dictionary]) -> Array[Dictionary]:
	var cues := _default_cues_from_lines("\n".join(lines))
	for i in cues.size():
		if i < saved_cues.size():
			cues[i] = saved_cues[i].duplicate(true)
			cues[i].text = lines[i].strip_edges()
		elif i > 0:
			var previous: Dictionary = cues[i - 1]
			cues[i].time_sec = maxf(float(cues[i].time_sec), float(previous.time_sec) + float(previous.duration_sec))
	return cues


func _ready() -> void:
	_ensure_ui()
	_register_default_five_steps()
	hide()


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	name = "TutorialGuideOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_ui_font()

	_aperture_rect = ColorRect.new()
	_aperture_rect.name = "IntroApertureMask"
	_aperture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aperture_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_aperture_rect.color = Color(0.025, 0.03, 0.028, 0.96)
	var shader := Shader.new()
	shader.code = APERTURE_SHADER_CODE
	_aperture_mat = ShaderMaterial.new()
	_aperture_mat.shader = shader
	_aperture_rect.material = _aperture_mat
	_aperture_rect.visible = false
	add_child(_aperture_rect)

	_frame_panel = _PlaceholderFrameCanvas.new()
	_frame_panel.name = "PlaceholderFrameCanvas"
	_frame_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_panel.font = _ui_font
	_frame_panel.visible = false
	add_child(_frame_panel)

	_frame_rect = TextureRect.new()
	_frame_rect.name = "TutorialFrameTexture"
	_frame_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_frame_rect.visible = false
	add_child(_frame_rect)

	_caption_label = Label.new()
	_caption_label.name = "TutorialCaptionLabel"
	_caption_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption_label.add_theme_font_size_override("font_size", 22)
	_caption_label.add_theme_color_override("font_color", Color("#f2f6f4"))
	_caption_label.add_theme_color_override("font_outline_color", Color("#1b2320"))
	_caption_label.add_theme_constant_override("outline_size", 4)
	add_child(_caption_label)

	_takeover_label = Label.new()
	_takeover_label.name = "AutoTakeoverLabel"
	_takeover_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_takeover_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_takeover_label.add_theme_font_size_override("font_size", 20)
	_takeover_label.add_theme_color_override("font_color", Color("#f3d79b"))
	_takeover_label.add_theme_color_override("font_outline_color", Color("#1b2320"))
	_takeover_label.add_theme_constant_override("outline_size", 4)
	add_child(_takeover_label)

	_error_label = Label.new()
	_error_label.name = "TutorialErrorLabel"
	_error_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error_label.add_theme_font_size_override("font_size", 18)
	_error_label.add_theme_color_override("font_color", Color("#ff9482"))
	_error_label.add_theme_color_override("font_outline_color", Color("#1b2320"))
	_error_label.add_theme_constant_override("outline_size", 3)
	add_child(_error_label)

	_pointer_finger = _PointerFingerControl.new()
	_pointer_finger.name = "GuidePointerFinger"
	_pointer_finger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var default_finger: Texture2D = ArtB1.tex("guide_pointer")
	if default_finger != null:
		_pointer_finger.custom_texture = default_finger
		_pointer_finger.custom_minimum_size = Vector2(47.0, 55.5)
		_pointer_finger.size = Vector2(47.0, 55.5)
	_pointer_finger.visible = false
	add_child(_pointer_finger)
	_departure_start_pointer = _PointerFingerControl.new()
	_departure_start_pointer.name = "DepartureStartPointer"
	_departure_start_pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_departure_start_pointer.custom_texture = default_finger
	_departure_start_pointer.custom_minimum_size = _pointer_finger.custom_minimum_size
	_departure_start_pointer.size = _pointer_finger.size
	_departure_start_pointer.hide()
	add_child(_departure_start_pointer)

	_preview_shield = Control.new()
	_preview_shield.name = "GuidePreviewShield"
	_preview_shield.mouse_filter = Control.MOUSE_FILTER_STOP
	_preview_shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview_shield.visible = false
	add_child(_preview_shield)

	_portrait_rect = TextureRect.new()
	_portrait_rect.name = "GuidePortraitRect"
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_rect.position = Vector2(809.0, 158.0)
	_portrait_rect.size = Vector2(227.0, 391.0)
	_portrait_rect.visible = false
	add_child(_portrait_rect)

	_dialogue_card = Button.new()
	_dialogue_card.name = "GuideDialogueCard"
	_dialogue_card.position = Vector2(319.0, 550.0)
	_dialogue_card.size = Vector2(690.0, 137.0)
	_dialogue_card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_card.focus_mode = Control.FOCUS_NONE
	_dialogue_card.add_theme_font_size_override("font_size", 24)
	_dialogue_card.add_theme_color_override("font_color", Color("#f2f6f4"))
	var card_tex: Texture2D = ArtB1.tex("guide_dialogue_bg")
	if card_tex != null:
		var card_style := StyleBoxTexture.new()
		card_style.texture = card_tex
		card_style.content_margin_left = 45.0
		card_style.content_margin_right = 68.0
		card_style.content_margin_top = 52.0
		card_style.content_margin_bottom = 12.0
		for mode: String in ["normal", "hover", "pressed", "focus"]:
			_dialogue_card.add_theme_stylebox_override(mode, card_style)
	else:
		var fallback_style := StyleBoxFlat.new()
		fallback_style.bg_color = Color(0.10, 0.14, 0.13, 0.92)
		fallback_style.border_color = Color(0.84, 0.79, 0.67, 0.92)
		fallback_style.set_border_width_all(2)
		fallback_style.set_corner_radius_all(8)
		fallback_style.content_margin_left = 24.0
		fallback_style.content_margin_right = 24.0
		for mode: String in ["normal", "hover", "pressed", "focus"]:
			_dialogue_card.add_theme_stylebox_override(mode, fallback_style)
	_dialogue_card.pressed.connect(_on_dialogue_pressed)
	_dialogue_card.visible = false
	add_child(_dialogue_card)
	_dialogue_card.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_continue_art = ArtB1.place(_dialogue_card, "guide_continue", Vector2.ZERO)
	_continue_art.hide()
	set_departure_transform(_psd_to_view)

	_open_editor_btn = Button.new()
	_open_editor_btn.name = "OpenGuideTimelineBtn"
	_open_editor_btn.text = "时间轴编辑 (F3)"
	_open_editor_btn.position = Vector2(18.0, 18.0)
	_open_editor_btn.size = Vector2(168.0, 36.0)
	_open_editor_btn.focus_mode = Control.FOCUS_NONE
	_open_editor_btn.add_theme_font_size_override("font_size", 16)
	_open_editor_btn.pressed.connect(toggle_timeline_editor)
	_open_editor_btn.visible = false
	add_child(_open_editor_btn)

	# Keep pointer finger on top of shield/card
	move_child(_pointer_finger, get_child_count() - 1)
	move_child(_departure_start_pointer, get_child_count() - 1)


func _apply_ui_font() -> void:
	if not ResourceLoader.exists(UI_FONT_PATH):
		return
	var primary := load(UI_FONT_PATH) as Font
	if primary == null:
		return
	var fallbacks: Array[Font] = []
	if ResourceLoader.exists(UI_FONT_FALLBACK_PATH):
		var fb1 := load(UI_FONT_FALLBACK_PATH) as Font
		if fb1 != null:
			fallbacks.append(fb1)
	if ResourceLoader.exists(UI_FONT_FALLBACK_2_PATH):
		var fb2 := load(UI_FONT_FALLBACK_2_PATH) as Font
		if fb2 != null:
			fallbacks.append(fb2)
	var font_to_use: Font = primary
	if primary is FontFile and not fallbacks.is_empty():
		var font_copy := (primary as FontFile).duplicate() as FontFile
		font_copy.fallbacks = fallbacks
		font_to_use = font_copy
	_ui_font = font_to_use
	var t := Theme.new()
	t.default_font = _ui_font
	t.default_font_size = 20
	theme = t


func _register_default_five_steps() -> void:
	var defaults: Array[Dictionary] = [
		{
			"id": "start_drive",
			"title": "开车",
			"caption": "开车",
			"rect": Rect2(350.0, 120.0, 340.0, 180.0),
			"pointer_target": Vector2(520.0, 585.0),
			"show_pointer": true,
			"expected_action": "start_drive",
			"accepted_actions": ["start_drive", "start_train", "click_start", "accept", "ui_accept"],
			"auto_action": "start_drive",
			"pause_while_waiting": false,
			"driving_locked": true,
			"replay_on_retry": true,
		},
		{
			"id": "follow_guide",
			"title": "跟随引导",
			"caption": "跟随引导",
			"rect": Rect2(350.0, 120.0, 340.0, 180.0),
			"pointer_target": Vector2(520.0, 320.0),
			"show_pointer": true,
			"expected_action": "follow_guide",
			"accepted_actions": ["follow_guide", "confirm", "space", "click_confirm", "ui_accept"],
			"auto_action": "follow_guide",
			"pause_while_waiting": false,
			"driving_locked": true,
			"replay_on_retry": true,
		},
		{
			"id": "garden_weed",
			"title": "花园路有草",
			"caption": "花园路有草",
			"rect": Rect2(350.0, 120.0, 340.0, 180.0),
			"pointer_target": Vector2(660.0, 540.0),
			"show_pointer": true,
			"expected_action": "garden_weed",
			"accepted_actions": [
				"garden_weed",
				"steer_left",
				"steer_right",
				"lever_left",
				"lever_right",
				"move_left",
				"move_right",
			],
			"auto_action": "steer_right",
			"pause_while_waiting": false,
			"driving_locked": true,
			"replay_on_retry": true,
		},
		{
			"id": "read_chart",
			"title": "看谱",
			"caption": "看谱",
			"rect": Rect2(350.0, 120.0, 340.0, 180.0),
			"pointer_target": Vector2(520.0, 420.0),
			"show_pointer": true,
			"expected_action": "read_chart",
			"accepted_actions": ["read_chart", "click_chart", "confirm_chart", "enter", "ui_accept"],
			"auto_action": "read_chart",
			"pause_while_waiting": false,
			"driving_locked": true,
			"replay_on_retry": true,
		},
		{
			"id": "steer_lr",
			"title": "左右操作",
			"caption": "左右操作",
			"rect": Rect2(350.0, 120.0, 340.0, 180.0),
			"pointer_target": Vector2.ZERO,
			"show_pointer": false,
			"expected_action": "steer_lr",
			"accepted_actions": [
				"steer_lr",
				"steer_left",
				"steer_right",
				"lever_left",
				"lever_right",
				"move_left",
				"move_right",
			],
			"auto_action": "steer_left",
			"pause_while_waiting": false,
			"driving_locked": true,
			"replay_on_retry": true,
		},
	]
	for spec: Dictionary in defaults:
		var sid := str(spec.get("id", ""))
		if not _guides.has(sid):
			_guides[sid] = spec


func register_guide(guide_id: String, spec: Dictionary) -> void:
	## spec keys:
	##   frames: Array[Texture2D] (3 frames)
	##   durations: Array[float] (optional, sum = 2.0s; default equal 2/3s each)
	##   rect: Rect2 (target position & size)
	##   title: String
	##   caption: String
	##   pointer_target: Vector2
	##   show_pointer: bool (forced false for "steer_lr")
	##   expected_action: String
	##   accepted_actions: Array[String]
	##   auto_action: String
	##   auto_takeover_sec: float
	##   pause_while_waiting: bool (default false)
	##   driving_locked: bool
	##   replay_on_retry: bool
	var merged: Dictionary = _guides.get(guide_id, {}).duplicate(true)
	for k: Variant in spec.keys():
		merged[k] = spec[k]
	if guide_id == "steer_lr":
		merged["show_pointer"] = false
	_guides[guide_id] = merged


func configure_step_target(step_id: String, area: Rect2, pointer_target: Vector2) -> void:
	if not _guides.has(step_id):
		_register_default_five_steps()
	if not _guides.has(step_id):
		return
	var spec: Dictionary = _guides[step_id]
	spec["rect"] = area
	spec["pointer_target"] = pointer_target
	if step_id == "steer_lr":
		spec["show_pointer"] = false
	_guides[step_id] = spec
	if _active_id == step_id and visible:
		_layout_active_step(spec)


func set_pointer_texture(tex: Texture2D) -> void:
	_ensure_ui()
	_pointer_finger.custom_texture = tex
	_pointer_finger.queue_redraw()


func start_first_intro_sequence(operator_pos: Vector2 = DEFAULT_OPERATOR_POS, on_intro_zoom_done: Callable = Callable()) -> void:
	## 首次入场光圈 + 站上操作台放大 + 无缝衔接首关 5 步教学
	_ensure_ui()
	_register_default_five_steps()
	_preview_active = false
	_preview_done_cb = Callable()
	if _preview_shield != null:
		_preview_shield.visible = false
	if _portrait_rect != null:
		_portrait_rect.visible = false
	if _dialogue_card != null:
		_dialogue_card.visible = false
	_active_id = ""
	_sequence_active = true
	_sequence_index = -1
	_in_takeover_transition = false
	_takeover_timer = 0.0
	_error_timer = 0.0
	_error_label.text = ""
	_takeover_label.text = ""
	_caption_label.text = ""
	_frame_rect.visible = false
	_frame_panel.visible = false
	_pointer_finger.visible = false

	_intro_operator_pos = operator_pos
	_intro_zoom_done_cb = on_intro_zoom_done
	_intro_phase = IntroPhase.FOLLOW_OPERATOR
	_intro_elapsed = 0.0
	_aperture_rect.visible = true
	_update_aperture_uniforms(_intro_operator_pos, 96.0, 26.0, 0.96)
	show()


func start_standalone_guide_preview(lines_override: String = "", operator_pos: Vector2 = DEFAULT_OPERATOR_POS, on_done: Callable = Callable()) -> void:
	## 独立首次引导预览：入场光圈 + 3 帧立绘 + 动态手指 + 可点击/空格推进对白卡，Esc 取消
	_ensure_ui()
	var source := lines_override.strip_edges()
	if source.is_empty():
		source = load_guide_lines()

	_active_id = ""
	_sequence_active = false
	_sequence_index = -1
	_in_takeover_transition = false
	_takeover_timer = 0.0
	_error_timer = 0.0
	_error_label.text = ""
	_takeover_label.text = ""
	_caption_label.text = ""
	_frame_rect.visible = false
	_frame_panel.visible = false
	_pointer_finger.visible = false
	_portrait_rect.visible = false
	_dialogue_card.visible = false

	_preview_active = true
	_preview_cues = _build_preview_cues(source.split("\n", false), lines_override)
	_preview_lines = PackedStringArray()
	for cue: Dictionary in _preview_cues:
		_preview_lines.append(str(cue.text))
	_preview_page = 0
	_preview_elapsed = 0.0
	_preview_done_cb = on_done
	_preview_shield.visible = true
	if _open_editor_btn != null:
		_open_editor_btn.visible = _is_authoring_mode()

	_intro_operator_pos = operator_pos
	_intro_zoom_done_cb = Callable()
	_intro_phase = IntroPhase.FOLLOW_OPERATOR
	_intro_elapsed = 0.0
	_aperture_rect.visible = true
	_update_aperture_uniforms(_intro_operator_pos, 96.0, 26.0, 0.96)
	show()



func set_departure_transform(to_view: Transform2D) -> void:
	_psd_to_view = to_view
	_dialogue_card.position = to_view * Vector2(313, 502)
	_dialogue_card.size = to_view.basis_xform(Vector2(583, 182))
	_continue_art.position = to_view.basis_xform(Vector2(840, 625) - Vector2(313, 502))
	_continue_art.scale = to_view.get_scale()


func start_departure_guide(start_rect := Rect2()) -> void:
	_ensure_ui()
	dismiss()
	_departure_cues = load_timeline_cues()
	_departure_start_rect = start_rect
	_departure_clicked = false
	_dialogue_card.mouse_filter = MOUSE_FILTER_IGNORE
	show()
	_show_departure_round(0)


func is_departure_guide_active() -> bool:
	return _departure_round >= 0


func click_departure() -> void:
	if _departure_round == 0 and not _departure_clicked and not is_timeline_editor_open():
		_departure_clicked = true
		_departure_start_pointer.hide()
		departure_requested.emit()
		_advance_departure_round()


func cancel_departure_guide() -> void:
	if _departure_round < 0:
		return
	_departure_round = -1
	close_timeline_editor()
	_dialogue_card.mouse_filter = MOUSE_FILTER_STOP
	dismiss()


func tick_departure_guide(delta: float) -> void:
	if _departure_round < 0:
		return
	if _pointer_finger.visible:
		_pointer_finger.advance_anim(delta)
	if _departure_start_pointer.visible:
		_departure_start_pointer.advance_anim(delta)
	if not _departure_clicked:
		return
	_departure_elapsed += delta
	if _departure_elapsed >= float(_departure_cues[_departure_round].duration_sec):
		_advance_departure_round()


func _show_departure_round(index: int) -> void:
	_departure_round = index
	_departure_elapsed = 0.0
	var cue: Dictionary = _departure_cues[index] if index < _departure_cues.size() else {}
	_dialogue_card.text = str(cue.get("text", ""))
	_dialogue_card.visible = not _dialogue_card.text.is_empty()
	var path := str(cue.get("portrait_path", ""))
	var portrait := _load_portrait_tex(path) if not path.is_empty() else null
	if portrait == null and not cue.is_empty():
		path = "res://assets/b1/guide_%d.png" % DEPARTURE_PORTRAITS[index % DEPARTURE_PORTRAITS.size()]
		portrait = _load_portrait_tex(path)
	_show_portrait(portrait, path)
	_portrait_rect.visible = portrait != null
	_continue_art.hide()
	var target: Vector2 = cue.get("pointer_target", Vector2.ZERO)
	_pointer_finger.visible = bool(cue.get("show_pointer", false))
	if _pointer_finger.visible:
		_pointer_finger.set_target_position(target)
	_departure_start_pointer.visible = not _departure_clicked and (
		not _pointer_finger.visible or (_departure_start_rect.has_area() and not _departure_start_rect.has_point(target)))
	if _departure_start_pointer.visible:
		var start_target := _departure_start_rect.get_center() if _departure_start_rect.has_area() else _default_pointer_target(0)
		_departure_start_pointer.set_target_position(start_target)


func _show_portrait(tex: Texture2D, path: String) -> void:
	var bounds: Rect2 = PORTRAIT_RECTS.get(path.get_file().get_basename(), Rect2(731, 230, 227, 374))
	_portrait_rect.position = _psd_to_view * bounds.position
	_portrait_rect.size = _psd_to_view.basis_xform(bounds.size)
	_portrait_rect.texture = tex


func _advance_departure_round() -> void:
	var next := _departure_round + 1
	if next >= _departure_cues.size():
		cancel_departure_guide()
		departure_finished.emit()
		return
	_show_departure_round(next)


func _on_dialogue_pressed() -> void:
	_advance_preview_page()


func update_intro_operator_position(operator_pos: Vector2) -> void:
	_intro_operator_pos = operator_pos
	if _intro_phase == IntroPhase.FOLLOW_OPERATOR and _aperture_mat != null:
		_aperture_mat.set_shader_parameter("center_px", _intro_operator_pos)


func start_five_step_sequence(start_index: int = 0) -> void:
	_ensure_ui()
	_register_default_five_steps()
	_preview_active = false
	_preview_done_cb = Callable()
	if _preview_shield != null:
		_preview_shield.visible = false
	if _portrait_rect != null:
		_portrait_rect.visible = false
	if _dialogue_card != null:
		_dialogue_card.visible = false
	_custom_sequence_lines = PackedStringArray()
	if FileAccess.file_exists(GUIDE_PATH):
		var saved := load_guide_lines()
		if not saved.is_empty():
			_custom_sequence_lines = saved.split("\n", false)
	_intro_phase = IntroPhase.NONE
	_aperture_rect.visible = false
	_sequence_active = true
	_sequence_index = clampi(start_index, 0, FIVE_STEP_ORDER.size() - 1)
	_in_takeover_transition = false
	_takeover_timer = 0.0
	_activate_sequence_step(_sequence_index)


func is_active() -> bool:
	return visible and (_departure_round >= 0 or _intro_phase != IntroPhase.NONE or _preview_active or not _active_id.is_empty())


func is_sequence_active() -> bool:
	return _sequence_active and visible


func is_driving_locked() -> bool:
	if not visible:
		return false
	if (_departure_round >= 0 and not _departure_clicked) or _intro_phase != IntroPhase.NONE or _preview_active:
		return true
	if _sequence_active:
		var spec: Dictionary = _guides.get(_active_id, {})
		return bool(spec.get("driving_locked", true))
	if not _active_id.is_empty():
		var spec: Dictionary = _guides.get(_active_id, {})
		return bool(spec.get("driving_locked", false))
	return false


func active_guide_id() -> String:
	return _active_id


func should_pause_gameplay() -> bool:
	## 普通教学默认不暂停音乐、列车或谱面
	if not is_active():
		return false
	if _active_id.is_empty():
		return false
	return bool(_guides.get(_active_id, {}).get("pause_while_waiting", false))


func trigger_guide(guide_id: String, is_retry: bool = false) -> bool:
	_ensure_ui()
	_register_default_five_steps()
	if not _guides.has(guide_id):
		return false
	var spec: Dictionary = _guides[guide_id]
	if _completed_ids.has(guide_id) and (not is_retry or not bool(spec.get("replay_on_retry", true))):
		return false
	_intro_phase = IntroPhase.NONE
	_aperture_rect.visible = false
	_active_id = guide_id
	_elapsed_in_cycle = 0.0
	_step_elapsed = 0.0
	_frame_index = 0
	_in_takeover_transition = false
	_takeover_timer = 0.0
	_error_timer = 0.0
	_error_label.text = ""
	_takeover_label.text = ""
	_layout_active_step(spec)
	_apply_frame(0)
	show()
	tutorial_started.emit(guide_id)
	return true


func handle_player_input(action_name: String) -> bool:
	if not visible:
		return false
	if _intro_phase != IntroPhase.NONE or _in_takeover_transition:
		return false
	if _active_id.is_empty():
		return false
	var cleaned := action_name.strip_edges().to_lower()
	var spec: Dictionary = _guides.get(_active_id, {})
	if _matches_step_action(spec, cleaned):
		var finished := _active_id
		_completed_ids[finished] = true
		tutorial_passed.emit(finished)
		if _sequence_active:
			_advance_sequence()
		else:
			dismiss()
		return true
	_error_label.text = str(spec.get("error_hint", "请按当前提示按键操作"))
	_error_timer = 1.2
	tutorial_wrong_action.emit(_active_id, action_name)
	return false


func submit_action(action_name: String) -> bool:
	return handle_player_input(action_name)


func skip_all() -> void:
	cancel_departure_guide()
	_intro_phase = IntroPhase.NONE
	_intro_zoom_done_cb = Callable()
	_preview_active = false
	_preview_done_cb = Callable()
	if _aperture_rect != null:
		_aperture_rect.visible = false
	if _preview_shield != null:
		_preview_shield.visible = false
	if _portrait_rect != null:
		_portrait_rect.visible = false
	if _dialogue_card != null:
		_dialogue_card.visible = false
	var was_seq := _sequence_active
	_sequence_active = false
	_sequence_index = -1
	_in_takeover_transition = false
	_takeover_timer = 0.0
	dismiss()
	if was_seq:
		sequence_finished.emit()


func dismiss() -> void:
	_active_id = ""
	_step_elapsed = 0.0
	_in_takeover_transition = false
	_takeover_timer = 0.0
	_error_timer = 0.0
	if _error_label != null:
		_error_label.text = ""
	if _takeover_label != null:
		_takeover_label.text = ""
	if _caption_label != null:
		_caption_label.text = ""
	if _frame_rect != null:
		_frame_rect.visible = false
	if _frame_panel != null:
		_frame_panel.visible = false
	if _pointer_finger != null:
		_pointer_finger.visible = false
	if _departure_start_pointer != null:
		_departure_start_pointer.hide()
	if not _preview_active:
		if _preview_shield != null:
			_preview_shield.visible = false
		if _portrait_rect != null:
			_portrait_rect.visible = false
		if _dialogue_card != null:
			_dialogue_card.visible = false
	if _intro_phase == IntroPhase.NONE and not _preview_active:
		hide()


func reset_session_progress() -> void:
	skip_all()
	_completed_ids.clear()
	_takeover_line_cursor = 0


func _process(delta: float) -> void:
	if not visible:
		return
	if _departure_round >= 0 and not is_timeline_editor_open():
		tick_departure_guide(delta)
		return

	if _intro_phase != IntroPhase.NONE:
		_process_intro_aperture(delta)
		return

	if _timeline_editor_panel != null and _timeline_editor_panel.visible:
		_process_timeline_editor(delta)
		return

	if _preview_active:
		_preview_elapsed = fposmod(_preview_elapsed + delta, DEFAULT_CYCLE_SEC)
		_refresh_preview_visuals(delta)
		return

	if _active_id.is_empty():
		return

	if _error_timer > 0.0:
		_error_timer = maxf(0.0, _error_timer - delta)
		if _error_timer <= 0.0:
			_error_label.text = ""

	if _pointer_finger != null and _pointer_finger.visible:
		_pointer_finger.advance_anim(delta)

	var spec: Dictionary = _guides.get(_active_id, {})
	var durations := _frame_durations(spec)
	var total := durations[0] + durations[1] + durations[2]
	if total <= 0.001:
		total = DEFAULT_CYCLE_SEC
	_elapsed_in_cycle = fposmod(_elapsed_in_cycle + delta, total)
	var next_idx := 0
	if _elapsed_in_cycle >= durations[0] + durations[1]:
		next_idx = 2
	elif _elapsed_in_cycle >= durations[0]:
		next_idx = 1
	if next_idx != _frame_index:
		_frame_index = next_idx
		_apply_frame(_frame_index)

	if _in_takeover_transition:
		_takeover_timer = maxf(0.0, _takeover_timer - delta)
		if _takeover_timer <= 0.0:
			_in_takeover_transition = false
			_takeover_label.text = ""
			var finished := _active_id
			_completed_ids[finished] = true
			if _sequence_active:
				_advance_sequence()
			else:
				dismiss()
		return

	if _sequence_active:
		_step_elapsed += delta
		var limit := maxf(0.5, float(spec.get("auto_takeover_sec", auto_takeover_sec)))
		if _step_elapsed >= limit:
			_trigger_auto_takeover(spec)


func _process_intro_aperture(delta: float) -> void:
	_intro_elapsed += delta
	var vp_size := size if size.x > 1.0 and size.y > 1.0 else Vector2(1040.0, 720.0)
	if _intro_phase == IntroPhase.FOLLOW_OPERATOR:
		var dur := maxf(0.1, intro_follow_duration_sec)
		var t := clampf(_intro_elapsed / dur, 0.0, 1.0)
		var radius := lerpf(92.0, 128.0, t) + sin(_intro_elapsed * 4.5) * 4.0
		_update_aperture_uniforms(_intro_operator_pos, radius, 26.0, 0.96)
		if _intro_elapsed >= dur:
			_intro_phase = IntroPhase.ZOOM_OUT
			_intro_elapsed = 0.0
	elif _intro_phase == IntroPhase.ZOOM_OUT:
		var dur := maxf(0.1, intro_zoom_duration_sec)
		var t := clampf(_intro_elapsed / dur, 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - t, 3.0)
		var full_radius := vp_size.length() + 120.0
		var radius := lerpf(128.0, full_radius, eased)
		var alpha := lerpf(0.96, 0.0, clampf((t - 0.35) / 0.65, 0.0, 1.0))
		_update_aperture_uniforms(_intro_operator_pos, radius, lerpf(26.0, 72.0, eased), alpha)
		if _intro_elapsed >= dur:
			_intro_phase = IntroPhase.NONE
			_aperture_rect.visible = false
			var cb := _intro_zoom_done_cb
			_intro_zoom_done_cb = Callable()
			if cb.is_valid():
				cb.call()
			intro_aperture_finished.emit()
			if _preview_active:
				_show_preview_card()
			elif _sequence_active:
				start_five_step_sequence(0)


func _input(event: InputEvent) -> void:
	if _editor_picking_pointer and _timeline_editor_panel != null and _timeline_editor_panel.visible:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var click_pos := (event as InputEventMouseButton).position
			_apply_picked_pointer_pos(click_pos)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_F3 and _is_authoring_mode() and visible:
			toggle_timeline_editor()
			get_viewport().set_input_as_handled()
			return
	if not visible or not _preview_active:
		return
	if _timeline_editor_panel != null and _timeline_editor_panel.visible:
		if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).keycode == KEY_ESCAPE:
			close_timeline_editor()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			if key.keycode == KEY_ESCAPE:
				_finish_standalone_preview()
				get_viewport().set_input_as_handled()
			elif key.keycode == KEY_SPACE and _intro_phase == IntroPhase.NONE and _dialogue_card != null and _dialogue_card.visible:
				_advance_preview_page()
				get_viewport().set_input_as_handled()


func _show_preview_card() -> void:
	if _preview_lines.is_empty():
		_finish_standalone_preview()
		return
	_preview_page = clampi(_preview_page, 0, _preview_lines.size() - 1)
	_preview_elapsed = 0.0
	_portrait_rect.visible = true
	_dialogue_card.visible = true
	_continue_art.show()
	_refresh_preview_card()


func _refresh_preview_card() -> void:
	if _preview_lines.is_empty() or _preview_page < 0 or _preview_page >= _preview_lines.size():
		return
	var line := _preview_lines[_preview_page].strip_edges()
	_dialogue_card.text = line
	var cue: Dictionary = _preview_cues[_preview_page] if _preview_page < _preview_cues.size() else {}
	var show_ptr := bool(cue.get("show_pointer", _preview_page < PREVIEW_FINGER_TARGETS.size()))
	if show_ptr:
		var ptr_pos: Vector2 = cue.get("pointer_target", PREVIEW_FINGER_TARGETS[_preview_page] if _preview_page < PREVIEW_FINGER_TARGETS.size() else Vector2(520.0, 420.0))
		_pointer_finger.set_target_position(ptr_pos)
		_pointer_finger.visible = true
	else:
		_pointer_finger.visible = false
	_refresh_preview_visuals(0.0)


func _refresh_preview_visuals(delta: float) -> void:
	var portrait_tex: Texture2D = null
	if _preview_page >= 0 and _preview_page < _preview_cues.size():
		var p_path := str(_preview_cues[_preview_page].get("portrait_path", ""))
		if not p_path.is_empty():
			portrait_tex = _load_portrait_tex(p_path)
	if portrait_tex == null:
		portrait_tex = ArtB1.tex(str(34 + int(_preview_elapsed * 1.5) % 3))
	if portrait_tex != null:
		_show_portrait(portrait_tex, str(_preview_cues[_preview_page].get("portrait_path", "")) if _preview_page < _preview_cues.size() else "")
		_portrait_rect.visible = true
	else:
		_portrait_rect.visible = false
	if _pointer_finger != null and _pointer_finger.visible and delta > 0.0:
		_pointer_finger.advance_anim(delta)


func _load_portrait_tex(res_path: String) -> Texture2D:
	if res_path.begins_with("res://assets/b1/"):
		return ArtB1.tex(res_path.get_file().get_basename())
	if res_path.is_empty():
		return null
	if _portrait_cache.has(res_path):
		return _portrait_cache[res_path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = ResourceLoader.load(res_path) as Texture2D
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	_portrait_cache[res_path] = tex
	return tex


func _build_preview_cues(parsed: PackedStringArray, lines_override: String) -> Array[Dictionary]:
	var saved_cues := load_timeline_cues()
	if lines_override.strip_edges().is_empty() or lines_override.strip_edges() == load_guide_lines().strip_edges():
		return saved_cues
	return _cues_with_edited_lines(parsed, saved_cues)


func _advance_preview_page() -> void:
	if not _preview_active or _intro_phase != IntroPhase.NONE:
		return
	_preview_page += 1
	if _preview_page < _preview_lines.size():
		_preview_elapsed = 0.0
		_refresh_preview_card()
		return
	_finish_standalone_preview()


func _finish_standalone_preview() -> void:
	_preview_active = false
	_intro_phase = IntroPhase.NONE
	if _aperture_rect != null:
		_aperture_rect.visible = false
	if _preview_shield != null:
		_preview_shield.visible = false
	if _portrait_rect != null:
		_portrait_rect.visible = false
	if _dialogue_card != null:
		_dialogue_card.visible = false
	if _pointer_finger != null:
		_pointer_finger.visible = false
	if _open_editor_btn != null:
		_open_editor_btn.visible = false
	close_timeline_editor()
	hide()
	var cb := _preview_done_cb
	_preview_done_cb = Callable()
	if cb.is_valid():
		cb.call()


func _update_aperture_uniforms(center_px: Vector2, radius_px: float, feather_px: float, mask_alpha: float) -> void:
	if _aperture_mat == null:
		return
	var vp_size := size if size.x > 1.0 and size.y > 1.0 else Vector2(1040.0, 720.0)
	_aperture_mat.set_shader_parameter("viewport_size", vp_size)
	_aperture_mat.set_shader_parameter("center_px", center_px)
	_aperture_mat.set_shader_parameter("radius_px", radius_px)
	_aperture_mat.set_shader_parameter("feather_px", feather_px)
	_aperture_mat.set_shader_parameter("mask_alpha", mask_alpha)


func _activate_sequence_step(index: int) -> void:
	if index < 0 or index >= FIVE_STEP_ORDER.size():
		_sequence_active = false
		_sequence_index = -1
		dismiss()
		sequence_finished.emit()
		return
	var step_id := FIVE_STEP_ORDER[index]
	var spec: Dictionary = _guides.get(step_id, {})
	_active_id = step_id
	_elapsed_in_cycle = 0.0
	_step_elapsed = 0.0
	_frame_index = 0
	_in_takeover_transition = false
	_takeover_timer = 0.0
	_error_timer = 0.0
	_error_label.text = ""
	_takeover_label.text = ""
	_layout_active_step(spec)
	_apply_frame(0)
	show()
	tutorial_started.emit(step_id)


func _advance_sequence() -> void:
	_sequence_index += 1
	if _sequence_index >= FIVE_STEP_ORDER.size():
		_sequence_active = false
		_sequence_index = -1
		dismiss()
		sequence_finished.emit()
		return
	_activate_sequence_step(_sequence_index)


func _trigger_auto_takeover(spec: Dictionary) -> void:
	_in_takeover_transition = true
	_takeover_timer = maxf(0.2, takeover_transition_sec)
	if _pointer_finger != null:
		_pointer_finger.visible = false
	var line := TAKEOVER_LINES[_takeover_line_cursor % TAKEOVER_LINES.size()]
	_takeover_line_cursor += 1
	_takeover_label.text = line
	var auto_action := str(spec.get("auto_action", spec.get("expected_action", _active_id)))
	auto_action_triggered.emit(_active_id, auto_action)


func _layout_active_step(spec: Dictionary) -> void:
	var area: Rect2 = spec.get("rect", Rect2(350.0, 120.0, 340.0, 180.0))
	_frame_panel.position = area.position
	_frame_panel.size = area.size
	_frame_panel.step_title = str(spec.get("title", spec.get("caption", _active_id)))
	_frame_panel.step_index = _sequence_index + 1 if _sequence_active else 0
	_frame_panel.step_total = FIVE_STEP_ORDER.size() if _sequence_active else 0

	_frame_rect.position = area.position
	_frame_rect.size = area.size

	_caption_label.position = Vector2(area.position.x - 40.0, area.end.y + 8.0)
	_caption_label.size = Vector2(area.size.x + 80.0, 32.0)
	var caption_text := str(spec.get("caption", spec.get("title", "")))
	if _sequence_active and _sequence_index >= 0 and _sequence_index < _custom_sequence_lines.size():
		var custom_line := _custom_sequence_lines[_sequence_index].strip_edges()
		if not custom_line.is_empty():
			caption_text = custom_line
	_caption_label.text = caption_text

	_takeover_label.position = Vector2(area.position.x - 60.0, area.end.y + 42.0)
	_takeover_label.size = Vector2(area.size.x + 120.0, 30.0)

	_error_label.position = Vector2(area.position.x - 60.0, area.end.y + 44.0)
	_error_label.size = Vector2(area.size.x + 120.0, 28.0)

	var show_pointer := bool(spec.get("show_pointer", false)) and _active_id != "steer_lr"
	if show_pointer:
		var target_pos: Vector2 = spec.get("pointer_target", Vector2(area.get_center().x, area.end.y + 96.0))
		_pointer_finger.set_target_position(target_pos)
		_pointer_finger.visible = true
	else:
		_pointer_finger.visible = false


func _matches_step_action(spec: Dictionary, cleaned_action: String) -> bool:
	var accepted: Variant = spec.get("accepted_actions", null)
	if accepted is Array and not (accepted as Array).is_empty():
		for item: Variant in (accepted as Array):
			if str(item).strip_edges().to_lower() == cleaned_action:
				return true
		return false
	var expected := str(spec.get("expected_action", "")).strip_edges().to_lower()
	return expected.is_empty() or cleaned_action == expected


func _frame_durations(spec: Dictionary) -> Array[float]:
	var custom: Variant = spec.get("durations", null)
	if custom is Array and (custom as Array).size() == 3:
		return [
			maxf(0.05, float(custom[0])),
			maxf(0.05, float(custom[1])),
			maxf(0.05, float(custom[2])),
		]
	var third := DEFAULT_CYCLE_SEC / 3.0
	return [third, third, third]


func _apply_frame(index: int) -> void:
	var frames: Variant = _guides.get(_active_id, {}).get("frames", [])
	if frames is Array and index >= 0 and index < (frames as Array).size() and frames[index] is Texture2D:
		_frame_rect.texture = frames[index]
		_frame_rect.visible = true
		_frame_panel.visible = false
	else:
		_frame_rect.texture = null
		_frame_rect.visible = false
		_frame_panel.frame_index = index
		_frame_panel.visible = true
		_frame_panel.queue_redraw()


class _PlaceholderFrameCanvas extends Control:
	var font: Font
	var step_title: String = ""
	var step_index: int = 0
	var step_total: int = 0
	var frame_index: int = 0

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.11, 0.145, 0.135, 0.84), true)
		draw_rect(rect, Color(0.84, 0.79, 0.67, 0.92), false, 2.5)
		var inner := rect.grow(-8.0)
		draw_rect(inner, Color(0.24, 0.31, 0.28, 0.55), false, 1.2)

		var pulse_x := inner.position.x + inner.size.x * (0.24 + 0.26 * float(frame_index))
		var pulse_y := inner.position.y + inner.size.y * 0.44
		draw_circle(Vector2(pulse_x, pulse_y), 14.0 + float(frame_index) * 2.0, Color(0.95, 0.84, 0.58, 0.28))
		draw_circle(Vector2(pulse_x, pulse_y), 6.0, Color(0.95, 0.84, 0.58, 0.9))

		if font != null and not step_title.is_empty():
			var header := step_title
			if step_index > 0 and step_total > 0:
				header = "%d/%d  %s" % [step_index, step_total, step_title]
			var font_size := 22
			var text_size := font.get_string_size(header, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
			var text_pos := Vector2((size.x - text_size.x) * 0.5, size.y * 0.68)
			draw_string(font, text_pos, header, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("#f2f6f4"))

		var dot_y := size.y - 20.0
		var center_x := size.x * 0.5
		for i in range(3):
			var dx := center_x + float(i - 1) * 18.0
			var col := Color("#f3d79b") if i == frame_index else Color(0.75, 0.78, 0.75, 0.38)
			draw_circle(Vector2(dx, dot_y), 4.5 if i == frame_index else 3.2, col)


class _PointerFingerControl extends Control:
	var custom_texture: Texture2D
	var _base_target: Vector2 = Vector2.ZERO
	var _anim_time: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(56.0, 56.0)
		size = Vector2(56.0, 56.0)

	func set_target_position(target_pos: Vector2) -> void:
		_base_target = target_pos
		_anim_time = 0.0
		_sync_pos()

	func advance_anim(delta: float) -> void:
		_anim_time += delta
		_sync_pos()
		queue_redraw()

	func _sync_pos() -> void:
		var bob := sin(_anim_time * 5.2) * 7.0
		position = _base_target + Vector2(-5.0 + bob * 0.35, -4.0 + absf(bob))

	func _draw() -> void:
		if custom_texture != null:
			draw_texture_rect(custom_texture, Rect2(Vector2.ZERO, size), false)
			return
		var pulse := 0.5 + 0.5 * sin(_anim_time * 5.2)
		draw_arc(Vector2(12.0, 8.0), 10.0 + pulse * 5.0, 0.0, TAU, 24, Color(0.96, 0.85, 0.58, 0.55 * (1.0 - pulse * 0.5)), 2.0)
		var pts := PackedVector2Array([
			Vector2(12.0, 6.0),
			Vector2(19.0, 20.0),
			Vector2(27.0, 18.0),
			Vector2(34.0, 24.0),
			Vector2(37.0, 37.0),
			Vector2(27.0, 46.0),
			Vector2(16.0, 44.0),
			Vector2(10.0, 31.0),
			Vector2(9.0, 16.0),
		])
		draw_colored_polygon(pts, Color("#f6ecda"))
		var outline := PackedVector2Array(pts)
		outline.append(pts[0])
		draw_polyline(outline, Color("#24302c"), 2.4, true)
		draw_line(Vector2(18.0, 24.0), Vector2(20.0, 32.0), Color("#24302c"), 1.6)
		draw_line(Vector2(25.0, 23.0), Vector2(27.0, 31.0), Color("#24302c"), 1.6)


# ==============================================================================
# 可视化引导时间轴编辑器（拖拽/点击放置节点 + 选择人物立绘，无秒数输入框）
# ==============================================================================

func is_timeline_editor_open() -> bool:
	return _timeline_editor_panel != null and _timeline_editor_panel.visible


func toggle_timeline_editor() -> void:
	if is_timeline_editor_open():
		close_timeline_editor()
	else:
		open_timeline_editor()


func open_timeline_editor() -> void:
	_ensure_ui()
	_ensure_timeline_editor_ui()
	_editor_cues = load_timeline_cues()
	_editor_duration_sec = load_timeline_duration_sec()
	_editor_selected_idx = 0 if not _editor_cues.is_empty() else -1
	_editor_playhead_sec = 0.0
	_editor_playing = false
	_editor_picking_pointer = false
	if _timeline_play_btn != null:
		_timeline_play_btn.text = "播放预览"
	_timeline_editor_panel.visible = true
	move_child(_timeline_editor_panel, get_child_count() - 1)
	show()
	_sync_editor_inspector()
	_refresh_timeline_canvas()


func close_timeline_editor() -> void:
	_editor_playing = false
	_editor_picking_pointer = false
	if _timeline_play_btn != null:
		_timeline_play_btn.text = "播放预览"
	if _timeline_editor_panel != null:
		_timeline_editor_panel.visible = false
	if _departure_round >= 0:
		var elapsed := _departure_elapsed
		_departure_cues = load_timeline_cues()
		if _departure_clicked and _departure_round >= _departure_cues.size():
			_advance_departure_round()
			return
		_show_departure_round(_departure_round)
		_departure_elapsed = elapsed


func _ensure_timeline_editor_ui() -> void:
	if _timeline_editor_panel != null:
		return
	_timeline_editor_panel = PanelContainer.new()
	_timeline_editor_panel.name = "GuideTimelineEditorPanel"
	_timeline_editor_panel.position = Vector2(24.0, 22.0)
	_timeline_editor_panel.size = Vector2(992.0, 496.0)
	_timeline_editor_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.06, 0.10, 0.13, 0.96)
	panel_sb.border_color = Color(0.45, 0.82, 0.68, 0.92)
	panel_sb.set_border_width_all(2)
	panel_sb.set_corner_radius_all(8)
	_timeline_editor_panel.add_theme_stylebox_override("panel", panel_sb)
	_timeline_editor_panel.visible = false
	add_child(_timeline_editor_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_timeline_editor_panel.add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	margin.add_child(root_vbox)

	# 顶部工具栏
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 6)
	root_vbox.add_child(top_bar)

	var title_lbl := Label.new()
	title_lbl.text = "引导时间轴编辑器（点击空白放置 · 拖拽移动 · 拖右缘调时长）"
	title_lbl.add_theme_font_size_override("font_size", 15)
	title_lbl.add_theme_color_override("font_color", Color("#9ee8d8"))
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_lbl)

	_timeline_play_btn = _make_editor_btn("播放预览", Color("#2a5f6e"))
	_timeline_play_btn.pressed.connect(_on_timeline_play_pressed)
	top_bar.add_child(_timeline_play_btn)

	_timeline_snap_btn = CheckButton.new()
	_timeline_snap_btn.text = "吸附0.25s"
	_timeline_snap_btn.button_pressed = _editor_snap_enabled
	_timeline_snap_btn.add_theme_font_size_override("font_size", 13)
	_timeline_snap_btn.toggled.connect(func(v: bool) -> void: _editor_snap_enabled = v)
	top_bar.add_child(_timeline_snap_btn)

	var shrink_btn := _make_editor_btn("-5s", Color("#32424d"))
	shrink_btn.pressed.connect(func() -> void:
		_editor_duration_sec = maxf(5.0, _editor_duration_sec - 5.0)
		_refresh_timeline_canvas()
	)
	top_bar.add_child(shrink_btn)

	var expand_btn := _make_editor_btn("+5s", Color("#32424d"))
	expand_btn.pressed.connect(func() -> void:
		_editor_duration_sec = minf(60.0, _editor_duration_sec + 5.0)
		_refresh_timeline_canvas()
	)
	top_bar.add_child(expand_btn)

	var add_btn := _make_editor_btn("+ 节点", Color("#29664c"))
	add_btn.pressed.connect(_on_timeline_add_cue)
	top_bar.add_child(add_btn)

	var del_btn := _make_editor_btn("删除", Color("#6b3333"))
	del_btn.pressed.connect(_on_timeline_delete_cue)
	top_bar.add_child(del_btn)

	var save_btn := _make_editor_btn("保存时间轴", Color("#1e6b4d"))
	save_btn.pressed.connect(_on_timeline_save)
	top_bar.add_child(save_btn)

	var close_btn := _make_editor_btn("关闭", Color("#3c434f"))
	close_btn.pressed.connect(close_timeline_editor)
	top_bar.add_child(close_btn)

	# 可视化时间轴轨道
	_timeline_canvas = _GuideTimelineCanvas.new()
	_timeline_canvas.owner_overlay = self
	_timeline_canvas.custom_minimum_size = Vector2(960.0, 148.0)
	_timeline_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(_timeline_canvas)

	# 选中节点属性 + 立绘选择区
	var inspector := HBoxContainer.new()
	inspector.add_theme_constant_override("separation", 12)
	inspector.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(inspector)

	# 左侧：人物立绘选择器
	var portrait_box := VBoxContainer.new()
	portrait_box.custom_minimum_size = Vector2(490.0, 0.0)
	portrait_box.add_theme_constant_override("separation", 6)
	inspector.add_child(portrait_box)

	var portrait_header := HBoxContainer.new()
	portrait_header.add_theme_constant_override("separation", 8)
	portrait_box.add_child(portrait_header)

	var p_title := Label.new()
	p_title.text = "选择人物立绘："
	p_title.add_theme_font_size_override("font_size", 14)
	p_title.add_theme_color_override("font_color", Color("#f2d99b"))
	portrait_header.add_child(p_title)

	_cue_portrait_name_label = Label.new()
	_cue_portrait_name_label.text = "未选择"
	_cue_portrait_name_label.add_theme_font_size_override("font_size", 14)
	_cue_portrait_name_label.add_theme_color_override("font_color", Color("#f2f6f4"))
	portrait_header.add_child(_cue_portrait_name_label)

	var portrait_row := HBoxContainer.new()
	portrait_row.add_theme_constant_override("separation", 10)
	portrait_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	portrait_box.add_child(portrait_row)

	_cue_portrait_preview = TextureRect.new()
	_cue_portrait_preview.custom_minimum_size = Vector2(92.0, 138.0)
	_cue_portrait_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cue_portrait_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait_row.add_child(_cue_portrait_preview)

	var grid_scroll := ScrollContainer.new()
	grid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	portrait_row.add_child(grid_scroll)

	var portrait_grid := GridContainer.new()
	portrait_grid.columns = 6
	portrait_grid.add_theme_constant_override("h_separation", 6)
	portrait_grid.add_theme_constant_override("v_separation", 6)
	grid_scroll.add_child(portrait_grid)

	_cue_portrait_buttons.clear()
	for opt: Dictionary in PORTRAIT_OPTIONS:
		var p_path := str(opt.get("path", ""))
		var p_label := str(opt.get("label", ""))
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(56.0, 62.0)
		btn.tooltip_text = p_label
		btn.focus_mode = Control.FOCUS_NONE
		var tex := _load_portrait_tex(p_path)
		if tex != null:
			btn.icon = tex
			btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			btn.expand_icon = true
		else:
			btn.text = p_label.left(3)
		btn.set_meta("portrait_path", p_path)
		btn.set_meta("portrait_label", p_label)
		btn.pressed.connect(_on_portrait_option_pressed.bind(p_path, p_label))
		portrait_grid.add_child(btn)
		_cue_portrait_buttons.append(btn)

	# 右侧：台词与手指引导设置
	var detail_box := VBoxContainer.new()
	detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_box.add_theme_constant_override("separation", 6)
	inspector.add_child(detail_box)

	var txt_lbl := Label.new()
	txt_lbl.text = "当前节点台词："
	txt_lbl.add_theme_font_size_override("font_size", 14)
	txt_lbl.add_theme_color_override("font_color", Color("#9ee8d8"))
	detail_box.add_child(txt_lbl)

	_cue_text_edit = TextEdit.new()
	_cue_text_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cue_text_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_cue_text_edit.add_theme_font_size_override("font_size", 15)
	_cue_text_edit.text_changed.connect(_on_cue_text_changed)
	detail_box.add_child(_cue_text_edit)

	var ptr_row := HBoxContainer.new()
	ptr_row.add_theme_constant_override("separation", 10)
	detail_box.add_child(ptr_row)

	_cue_pointer_check = CheckButton.new()
	_cue_pointer_check.text = "显示手指引导"
	_cue_pointer_check.add_theme_font_size_override("font_size", 14)
	_cue_pointer_check.toggled.connect(_on_cue_pointer_toggled)
	ptr_row.add_child(_cue_pointer_check)

	_cue_pick_pointer_btn = _make_editor_btn("拾取手指位置", Color("#3a566b"))
	_cue_pick_pointer_btn.pressed.connect(_on_pick_pointer_pressed)
	ptr_row.add_child(_cue_pick_pointer_btn)

	_timeline_status_label = Label.new()
	_timeline_status_label.text = "点击时间轴放置或选中节点，选择立绘后点击保存。"
	_timeline_status_label.add_theme_font_size_override("font_size", 13)
	_timeline_status_label.add_theme_color_override("font_color", Color("#e8d89e"))
	root_vbox.add_child(_timeline_status_label)


func _make_editor_btn(caption: String, bg_col: Color) -> Button:
	var btn := Button.new()
	btn.text = caption
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 13)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = bg_col.lightened(0.32)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	btn.add_theme_stylebox_override("normal", sb)
	var hover_sb := sb.duplicate() as StyleBoxFlat
	hover_sb.bg_color = bg_col.lightened(0.14)
	btn.add_theme_stylebox_override("hover", hover_sb)
	return btn


func _process_timeline_editor(delta: float) -> void:
	if not _editor_playing:
		return
	_editor_playhead_sec += delta
	if _editor_playhead_sec >= _editor_duration_sec:
		_editor_playhead_sec = 0.0
	_preview_cue_at_playhead(_editor_playhead_sec)
	_refresh_timeline_canvas()


func _preview_cue_at_playhead(t_sec: float) -> void:
	var active_idx := -1
	for i in range(_editor_cues.size()):
		var c := _editor_cues[i]
		var s := float(c.get("time_sec", 0.0))
		var d := float(c.get("duration_sec", 2.0))
		if t_sec >= s and t_sec <= s + d:
			active_idx = i
			break
	if active_idx >= 0:
		_preview_cues = _editor_cues
		_preview_page = active_idx
		var line := str(_editor_cues[active_idx].get("text", "")).strip_edges()
		if _dialogue_card != null:
			_dialogue_card.text = line
			_dialogue_card.visible = true
		var p_path := str(_editor_cues[active_idx].get("portrait_path", ""))
		var p_tex := _load_portrait_tex(p_path)
		if p_tex != null and _portrait_rect != null:
			_show_portrait(p_tex, p_path)
			_portrait_rect.visible = true
		var show_ptr := bool(_editor_cues[active_idx].get("show_pointer", false))
		if _pointer_finger != null:
			if show_ptr:
				_pointer_finger.set_target_position(_editor_cues[active_idx].get("pointer_target", Vector2(520.0, 420.0)))
				_pointer_finger.visible = true
			else:
				_pointer_finger.visible = false
	else:
		if _pointer_finger != null:
			_pointer_finger.visible = false


func _on_timeline_play_pressed() -> void:
	_editor_playing = not _editor_playing
	if _timeline_play_btn != null:
		_timeline_play_btn.text = "暂停预览" if _editor_playing else "播放预览"


func _on_timeline_add_cue(at_sec: float = -1.0) -> void:
	var t := at_sec if at_sec >= 0.0 else _editor_playhead_sec
	if _editor_snap_enabled:
		t = snappedf(t, 0.25)
	t = clampf(t, 0.0, maxf(0.0, _editor_duration_sec - 0.5))
	var new_cue := {
		"id": "cue_%d" % (_editor_cues.size() + 1),
		"time_sec": t,
		"duration_sec": 2.0,
		"text": "新的引导节点",
		"portrait_path": str(PORTRAIT_OPTIONS[0]["path"]),
		"pointer_target": Vector2(520.0, 420.0),
		"show_pointer": false,
	}
	_editor_cues.append(new_cue)
	_sort_editor_cues_and_select(new_cue)


func _on_timeline_delete_cue() -> void:
	if _editor_selected_idx < 0 or _editor_selected_idx >= _editor_cues.size():
		return
	_editor_cues.remove_at(_editor_selected_idx)
	_editor_selected_idx = mini(_editor_selected_idx, _editor_cues.size() - 1)
	_sync_editor_inspector()
	_refresh_timeline_canvas()


func _on_timeline_save() -> void:
	var err := save_timeline_cues(_editor_cues, _editor_duration_sec)
	if err == OK:
		_preview_cues = load_timeline_cues()
		var lines := load_guide_lines().split("\n", false)
		_preview_lines = lines
		if _timeline_status_label != null:
			_timeline_status_label.text = "已保存 %d 个时间轴节点与立绘配置。" % _editor_cues.size()
	else:
		if _timeline_status_label != null:
			_timeline_status_label.text = "保存失败，请检查 user:// 权限。"


func _on_portrait_option_pressed(p_path: String, p_label: String) -> void:
	if _editor_selected_idx < 0 or _editor_selected_idx >= _editor_cues.size():
		return
	_editor_cues[_editor_selected_idx]["portrait_path"] = p_path
	if _cue_portrait_name_label != null:
		_cue_portrait_name_label.text = p_label
	_sync_editor_inspector()
	_refresh_timeline_canvas()
	_preview_cue_at_playhead(float(_editor_cues[_editor_selected_idx].get("time_sec", 0.0)))


func _on_cue_text_changed() -> void:
	if _editor_selected_idx < 0 or _editor_selected_idx >= _editor_cues.size() or _cue_text_edit == null:
		return
	_editor_cues[_editor_selected_idx]["text"] = _cue_text_edit.text
	_refresh_timeline_canvas()


func _on_cue_pointer_toggled(enabled: bool) -> void:
	if _editor_selected_idx < 0 or _editor_selected_idx >= _editor_cues.size():
		return
	_editor_cues[_editor_selected_idx]["show_pointer"] = enabled


func _on_pick_pointer_pressed() -> void:
	if _editor_selected_idx < 0 or _editor_selected_idx >= _editor_cues.size():
		return
	_editor_picking_pointer = true
	if _timeline_status_label != null:
		_timeline_status_label.text = "请在屏幕任意位置点击，以设置当前节点的手指指向坐标……"


func _apply_picked_pointer_pos(pos: Vector2) -> void:
	_editor_picking_pointer = false
	if _editor_selected_idx >= 0 and _editor_selected_idx < _editor_cues.size():
		_editor_cues[_editor_selected_idx]["pointer_target"] = pos
		_editor_cues[_editor_selected_idx]["show_pointer"] = true
		if _cue_pointer_check != null:
			_cue_pointer_check.button_pressed = true
		if _pointer_finger != null:
			_pointer_finger.set_target_position(pos)
			_pointer_finger.visible = true
		if _timeline_status_label != null:
			_timeline_status_label.text = "已设置手指位置 (%d, %d)" % [int(pos.x), int(pos.y)]


func _sort_editor_cues_and_select(target_cue: Dictionary) -> void:
	_editor_cues.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("time_sec", 0.0)) < float(b.get("time_sec", 0.0))
	)
	_editor_selected_idx = _editor_cues.find(target_cue)
	_sync_editor_inspector()
	_refresh_timeline_canvas()


func _sync_editor_inspector() -> void:
	var has_sel := _editor_selected_idx >= 0 and _editor_selected_idx < _editor_cues.size()
	if not has_sel:
		if _cue_text_edit != null:
			_cue_text_edit.text = ""
		if _cue_portrait_preview != null:
			_cue_portrait_preview.texture = null
		if _cue_portrait_name_label != null:
			_cue_portrait_name_label.text = "未选择"
		return
	var cue := _editor_cues[_editor_selected_idx]
	if _cue_text_edit != null and _cue_text_edit.text != str(cue.get("text", "")):
		_cue_text_edit.text = str(cue.get("text", ""))
	if _cue_pointer_check != null:
		_cue_pointer_check.button_pressed = bool(cue.get("show_pointer", false))
	var p_path := str(cue.get("portrait_path", ""))
	if _cue_portrait_preview != null:
		_cue_portrait_preview.texture = _load_portrait_tex(p_path)
	var matched_label := p_path.get_file()
	for opt: Dictionary in PORTRAIT_OPTIONS:
		if str(opt.get("path", "")) == p_path:
			matched_label = str(opt.get("label", matched_label))
			break
	if _cue_portrait_name_label != null:
		_cue_portrait_name_label.text = matched_label
	for btn: Button in _cue_portrait_buttons:
		var is_cur := str(btn.get_meta("portrait_path", "")) == p_path
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#285549") if is_cur else Color("#182228")
		sb.border_color = Color("#74e4b8") if is_cur else Color("#3c4f54")
		sb.set_border_width_all(2 if is_cur else 1)
		sb.set_corner_radius_all(4)
		btn.add_theme_stylebox_override("normal", sb)


func _refresh_timeline_canvas() -> void:
	if _timeline_canvas != null:
		_timeline_canvas.queue_redraw()


class _GuideTimelineCanvas extends Control:
	var owner_overlay: Control
	var _drag_mode: String = "" # "scrub" | "move" | "resize"
	var _drag_cue_idx: int = -1
	var _drag_offset_sec: float = 0.0
	const RULER_H := 28.0
	const PAD_X := 16.0

	func _time_to_x(t_sec: float) -> float:
		var dur := maxf(5.0, owner_overlay._editor_duration_sec) if owner_overlay != null else 15.0
		var usable_w := maxf(40.0, size.x - PAD_X * 2.0)
		return PAD_X + clampf(t_sec / dur, 0.0, 1.0) * usable_w

	func _x_to_time(x_px: float) -> float:
		var dur := maxf(5.0, owner_overlay._editor_duration_sec) if owner_overlay != null else 15.0
		var usable_w := maxf(40.0, size.x - PAD_X * 2.0)
		return clampf((x_px - PAD_X) / usable_w, 0.0, 1.0) * dur

	func _cue_rect(cue: Dictionary) -> Rect2:
		var x1 := _time_to_x(float(cue.get("time_sec", 0.0)))
		var x2 := _time_to_x(float(cue.get("time_sec", 0.0)) + float(cue.get("duration_sec", 2.0)))
		return Rect2(x1, RULER_H + 14.0, maxf(26.0, x2 - x1), size.y - RULER_H - 26.0)

	func _gui_input(event: InputEvent) -> void:
		if owner_overlay == null:
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_handle_press(mb.position)
				else:
					_drag_mode = ""
					_drag_cue_idx = -1
				accept_event()
		elif event is InputEventMouseMotion and not _drag_mode.is_empty():
			_handle_drag((event as InputEventMouseMotion).position)
			accept_event()

	func _handle_press(pos: Vector2) -> void:
		if pos.y <= RULER_H:
			_drag_mode = "scrub"
			owner_overlay._editor_playhead_sec = _x_to_time(pos.x)
			owner_overlay._preview_cue_at_playhead(owner_overlay._editor_playhead_sec)
			queue_redraw()
			return
		var cues: Array = owner_overlay._editor_cues
		for i in range(cues.size() - 1, -1, -1):
			var r := _cue_rect(cues[i])
			if r.has_point(pos):
				owner_overlay._editor_selected_idx = i
				owner_overlay._sync_editor_inspector()
				owner_overlay._preview_cue_at_playhead(float(cues[i].get("time_sec", 0.0)))
				_drag_cue_idx = i
				if pos.x >= r.end.x - 10.0:
					_drag_mode = "resize"
				else:
					_drag_mode = "move"
					_drag_offset_sec = _x_to_time(pos.x) - float(cues[i].get("time_sec", 0.0))
				queue_redraw()
				return
		# 点击空白处直接放置新节点
		owner_overlay._on_timeline_add_cue(_x_to_time(pos.x))

	func _handle_drag(pos: Vector2) -> void:
		if _drag_mode == "scrub":
			owner_overlay._editor_playhead_sec = _x_to_time(pos.x)
			owner_overlay._preview_cue_at_playhead(owner_overlay._editor_playhead_sec)
			queue_redraw()
			return
		if _drag_cue_idx < 0 or _drag_cue_idx >= owner_overlay._editor_cues.size():
			return
		var cue: Dictionary = owner_overlay._editor_cues[_drag_cue_idx]
		var dur: float = float(owner_overlay._editor_duration_sec)
		if _drag_mode == "move":
			var new_t := _x_to_time(pos.x) - _drag_offset_sec
			if owner_overlay._editor_snap_enabled:
				new_t = snappedf(new_t, 0.25)
			cue["time_sec"] = clampf(new_t, 0.0, maxf(0.0, dur - 0.5))
		elif _drag_mode == "resize":
			var end_t := _x_to_time(pos.x)
			if owner_overlay._editor_snap_enabled:
				end_t = snappedf(end_t, 0.25)
			var start_t := float(cue.get("time_sec", 0.0))
			cue["duration_sec"] = clampf(end_t - start_t, 0.5, dur - start_t)
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.12, 0.15, 0.96), true)
		draw_rect(Rect2(0.0, 0.0, size.x, RULER_H), Color(0.12, 0.17, 0.21, 1.0), true)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.32, 0.45, 0.48, 0.8), false, 1.5)
		if owner_overlay == null:
			return
		var dur := maxf(5.0, owner_overlay._editor_duration_sec)
		var font: Font = owner_overlay._ui_font
		var step := 0.5
		var t := 0.0
		while t <= dur + 0.001:
			var x := _time_to_x(t)
			var is_major := is_equal_approx(fmod(t, 1.0), 0.0)
			draw_line(Vector2(x, RULER_H - (12.0 if is_major else 6.0)), Vector2(x, RULER_H), Color("#85b5b0"), 1.5 if is_major else 1.0)
			if is_major:
				draw_line(Vector2(x, RULER_H), Vector2(x, size.y), Color(0.25, 0.34, 0.36, 0.35), 1.0)
				if font != null:
					draw_string(font, Vector2(x + 3.0, 16.0), "%ds" % int(round(t)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#cde2de"))
			t += step
		for i in range(owner_overlay._editor_cues.size()):
			var cue: Dictionary = owner_overlay._editor_cues[i]
			var r := _cue_rect(cue)
			var selected: bool = (i == int(owner_overlay._editor_selected_idx))
			var fill := Color("#235449") if selected else Color("#193842")
			var stroke := Color("#74e4b8") if selected else Color("#4b7f8c")
			draw_rect(r, fill, true)
			draw_rect(r, stroke, false, 2.5 if selected else 1.5)
			draw_rect(Rect2(r.end.x - 7.0, r.position.y + 4.0, 4.0, r.size.y - 8.0), Color("#f3d79b"), true)
			var p_tex: Texture2D = owner_overlay._load_portrait_tex(str(cue.get("portrait_path", "")))
			var text_x := r.position.x + 6.0
			if p_tex != null and r.size.x > 36.0:
				var thumb_h := r.size.y - 8.0
				var thumb_w := minf(thumb_h * 0.72, 34.0)
				draw_texture_rect(p_tex, Rect2(r.position.x + 4.0, r.position.y + 4.0, thumb_w, thumb_h), false)
				text_x += thumb_w + 6.0
			if font != null and r.size.x - (text_x - r.position.x) > 18.0:
				var label := "%d. %s" % [i + 1, str(cue.get("text", "")).strip_edges().left(10)]
				draw_string(font, Vector2(text_x, r.position.y + r.size.y * 0.56), label, HORIZONTAL_ALIGNMENT_LEFT, r.end.x - text_x - 10.0, 13, Color("#f2f6f4"))
		var px := _time_to_x(owner_overlay._editor_playhead_sec)
		draw_line(Vector2(px, 0.0), Vector2(px, size.y), Color("#f5c451"), 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(px - 6.0, 0.0), Vector2(px + 6.0, 0.0), Vector2(px, 10.0)]), Color("#f5c451"))

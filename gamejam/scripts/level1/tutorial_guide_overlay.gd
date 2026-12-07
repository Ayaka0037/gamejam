extends Control

## 首次入场光圈演出 + 首关 5 步三帧引导状态机
## 严格遵循字体规范：仅使用 KeinanMaruPopJP.ttf（回退 KeinanPop.ttf -> SumrSans.ttf），严禁 SystemFont。

signal intro_aperture_finished
signal tutorial_started(guide_id: String)
signal tutorial_passed(guide_id: String)
signal tutorial_wrong_action(guide_id: String, action_name: String)
signal auto_action_triggered(step_id: String, action_name: String)
signal sequence_finished

const ArtB1 = preload("res://scripts/level1/b1_art.gd")

const UI_FONT_PATH := "res://assets/fonts/KeinanMaruPopJP.ttf"
const UI_FONT_FALLBACK_PATH := "res://assets/fonts/KeinanPop.ttf"
const UI_FONT_FALLBACK_2_PATH := "res://assets/fonts/SumrSans.ttf"
const GUIDE_PATH := "user://first_departure.cfg"
const DEFAULT_GUIDE_LINES := "发车了！点对白或按空格，我带你看一圈。\n看左边的小地图，蓝点是我们的位置。\n前方有草丛，留意轨道两侧。\n右侧是谱面，跟着提示把握节拍。\n摇杆向上，列车向左。向下，列车向右。"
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


static func load_guide_lines() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(GUIDE_PATH) == OK:
		var saved := str(cfg.get_value("intro", "lines", "")).strip_edges()
		if not saved.is_empty():
			return saved
	return DEFAULT_GUIDE_LINES


static func save_guide_lines(raw_text: String) -> int:
	var cleaned := raw_text.strip_edges()
	if cleaned.is_empty():
		return ERR_INVALID_DATA
	var cfg := ConfigFile.new()
	cfg.load(GUIDE_PATH)
	cfg.set_value("intro", "lines", cleaned)
	return cfg.save(GUIDE_PATH)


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
	var default_finger: Texture2D = ArtB1.tex("finger")
	if default_finger != null:
		_pointer_finger.custom_texture = default_finger
		_pointer_finger.custom_minimum_size = Vector2(63.0, 74.0)
		_pointer_finger.size = Vector2(63.0, 74.0)
	_pointer_finger.visible = false
	add_child(_pointer_finger)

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
	var card_tex: Texture2D = ArtB1.tex("40")
	if card_tex != null:
		var card_style := StyleBoxTexture.new()
		card_style.texture = card_tex
		card_style.content_margin_left = 24.0
		card_style.content_margin_right = 24.0
		card_style.content_margin_top = 12.0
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
	_dialogue_card.pressed.connect(_advance_preview_page)
	_dialogue_card.visible = false
	add_child(_dialogue_card)
	# Keep pointer finger on top of shield/card
	move_child(_pointer_finger, get_child_count() - 1)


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
	var parsed := source.split("\n", false)
	if parsed.is_empty():
		parsed = DEFAULT_GUIDE_LINES.split("\n", false)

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
	_preview_lines = parsed
	_preview_page = 0
	_preview_elapsed = 0.0
	_preview_done_cb = on_done
	_preview_shield.visible = true

	_intro_operator_pos = operator_pos
	_intro_zoom_done_cb = Callable()
	_intro_phase = IntroPhase.FOLLOW_OPERATOR
	_intro_elapsed = 0.0
	_aperture_rect.visible = true
	_update_aperture_uniforms(_intro_operator_pos, 96.0, 26.0, 0.96)
	show()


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
	return visible and (_intro_phase != IntroPhase.NONE or _preview_active or not _active_id.is_empty())


func is_sequence_active() -> bool:
	return _sequence_active and visible


func is_driving_locked() -> bool:
	if not visible:
		return false
	if _intro_phase != IntroPhase.NONE or _preview_active:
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

	if _intro_phase != IntroPhase.NONE:
		_process_intro_aperture(delta)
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
	if not visible or not _preview_active:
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
	_refresh_preview_card()


func _refresh_preview_card() -> void:
	if _preview_lines.is_empty() or _preview_page < 0 or _preview_page >= _preview_lines.size():
		return
	var line := _preview_lines[_preview_page].strip_edges()
	_dialogue_card.text = "  引导    %d / %d\n%s" % [_preview_page + 1, _preview_lines.size(), line]
	if _preview_page < PREVIEW_FINGER_TARGETS.size():
		_pointer_finger.set_target_position(PREVIEW_FINGER_TARGETS[_preview_page])
		_pointer_finger.visible = true
	else:
		_pointer_finger.visible = false
	_refresh_preview_visuals(0.0)


func _refresh_preview_visuals(delta: float) -> void:
	var portrait_tex: Texture2D = ArtB1.tex(str(34 + int(_preview_elapsed * 1.5) % 3))
	if portrait_tex != null:
		_portrait_rect.texture = portrait_tex
		_portrait_rect.visible = true
	else:
		_portrait_rect.visible = false
	if _pointer_finger != null and _pointer_finger.visible and delta > 0.0:
		_pointer_finger.advance_anim(delta)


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
		position = _base_target + Vector2(-10.0 + bob * 0.35, 4.0 + absf(bob))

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

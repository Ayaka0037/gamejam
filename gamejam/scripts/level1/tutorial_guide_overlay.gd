extends "res://scripts/psd_room_art.gd"

const Timeline = preload("res://scripts/level1/tutorial_timeline.gd")
const Sfx = preload("res://scripts/core/scene_sfx.gd")
const PORTRAITS := {
	80: preload("res://assets/b1/guide_80.png"),
	85: preload("res://assets/b1/guide_85.png"),
	87: preload("res://assets/b1/guide_87.png"),
}
const APERTURE_SHADER := """
shader_type canvas_item;
uniform vec2 viewport_size;
uniform vec2 center_px;
uniform float radius_px;
void fragment() {
	float dist = length(UV * viewport_size - center_px);
	COLOR = vec4(0.015, 0.019, 0.017, smoothstep(radius_px - 22.0, radius_px + 22.0, dist));
}
"""

var _aperture: ColorRect
var _dialogue: TextureRect
var _portrait: TextureRect
var _line: Label
var _pointer: TextureRect
var _cue_index := 0
var _line_start := 0.0
var _line_duration := 0.0
var _pointer_start := 0.0
var _pointer_from := Vector2.ZERO
var _typing_sfx: AudioStreamPlayer
var pointer_target := ""


func _ready() -> void:
	apply_font()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_aperture = ColorRect.new()
	_aperture.name = "IntroApertureMask"
	_aperture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = APERTURE_SHADER
	var aperture_material := ShaderMaterial.new()
	aperture_material.shader = shader
	_aperture.material = aperture_material
	add_child(_aperture)
	_aperture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_dialogue = _texture("GuideDialogue", preload("res://assets/b1/guide_dialogue_bg.png"), Rect2(233, 546, 583, 161))
	_line = Label.new()
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.position = Vector2(40, 30)
	_line.size = Vector2(480, 96)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			_stop_typing_sound())
	_line.add_theme_font_size_override("font_size", 26)
	_line.add_theme_color_override("font_color", Color("#efe6d2"))
	_dialogue.add_child(_line)
	_portrait = _texture("GuidePortrait", PORTRAITS[80], Rect2(798, 320, 196, 369))

	_pointer = _texture("GuidePointer", preload("res://assets/b1/guide_pointer.png"), Rect2(0, 0, 47, 62))
	reset()


func _texture(node_name: String, art: Texture2D, bounds: Rect2) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = node_name
	rect.texture = art
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.position = bounds.position
	rect.size = bounds.size
	add_child(rect)
	return rect


func reset() -> void:
	_stop_typing_sound()
	visible = true
	_aperture.hide()
	_dialogue.hide()
	_portrait.hide()
	_pointer.hide()
	_line.text = ""
	pointer_target = ""
	_cue_index = 0


func show_aperture(center: Vector2, opening: float) -> void:
	var material := _aperture.material as ShaderMaterial
	material.set_shader_parameter("viewport_size", size)
	material.set_shader_parameter("center_px", center)
	material.set_shader_parameter("radius_px", lerpf(118.0, size.length() + 24.0, opening))
	_aperture.visible = opening < 1.0


func advance(time: float) -> void:
	while _cue_index < Timeline.CUES.size() and Timeline.CUES[_cue_index].time <= time:
		var cue: Dictionary = Timeline.CUES[_cue_index]
		_cue_index += 1
		if cue.get("hide", false):
			_dialogue.hide()
			_portrait.hide()
			_line.text = ""
		if cue.has("portrait"):
			_portrait.texture = PORTRAITS[cue.portrait]
			_portrait.show()
			_dialogue.show()
		if cue.has("line"):
			_stop_typing_sound()
			_line.text = cue.line
			_line.visible_characters = 0
			_line_start = cue.time
			_line_duration = float(cue.get("line_duration", _line.text.length() / Timeline.LINE_RATE)) * 0.5
		if cue.has("pointer"):
			set_pointer(cue.pointer, cue.time)
	var alpha := clampf(time / 1.6, 0.0, 1.0)
	_dialogue.modulate.a = alpha
	_portrait.modulate.a = alpha
	if _line_duration > 0.0:
		var progress := clampf((time - _line_start) / _line_duration, 0.0, 1.0)
		_line.visible_characters = floori(_line.text.length() * progress + 0.00001)
		if progress < 1.0 and _dialogue.is_visible_in_tree() and not _line.text.is_empty():
			if not is_instance_valid(_typing_sfx):
				_typing_sfx = Sfx.play_typewriter(self)
		else:
			_stop_typing_sound()


func _stop_typing_sound() -> void:
	Sfx.stop(_typing_sfx)
	_typing_sfx = null


func set_pointer(target: String, time: float) -> void:
	_pointer_from = _pointer.position
	pointer_target = target
	_pointer_start = time
	_pointer.flip_h = target in ["start", "train", "lever"]
	_pointer.visible = not target.is_empty()


func move_pointer(time: float, target: Vector2) -> void:
	if pointer_target.is_empty():
		return
	var elapsed := maxf(0.0, time - _pointer_start)
	var blend := smoothstep(0.0, 0.32, elapsed)
	if pointer_target.begins_with("away_"):
		var end := _pointer_from
		match pointer_target:
			"away_up": end.y = -_pointer.size.y
			"away_left": end.x = -_pointer.size.x
			"away_right": end.x = size.x
		_pointer.position = _pointer_from.lerp(end, blend)
		if blend >= 1.0:
			set_pointer("", time)
		return
	var tip := Vector2(38, 5) if _pointer.flip_h else Vector2(7, 5)
	var anchored := target - tip + Vector2(0, 5.0 * sin(time * TAU * 0.85))
	if pointer_target == "lever":
		anchored.x += 18.0 * sin(elapsed * TAU * 1.3)
	if pointer_target == "note":
		anchored.x = lerpf(size.x, anchored.x, blend)
	elif pointer_target == "chart":
		anchored = _pointer_from.lerp(anchored, blend)
	_pointer.position = anchored

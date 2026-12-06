extends Control

const ART := "res://assets/room_art/"
const SCREEN := Rect2(0, 0, 1040, 720)
const RenderQuality = preload("res://scripts/core/render_quality.gd")

func art(parent: Control, id: String, bounds: Rect2) -> TextureRect:
	var node := TextureRect.new()
	node.texture = load((PAINT if ResourceLoader.exists(PAINT+id+".png") else ART) + id + ".png")
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.mouse_filter = MOUSE_FILTER_IGNORE
	node.position = bounds.position
	node.size = bounds.size
	parent.add_child(node)
	return node

func hit(parent: Control, caption: String, bounds: Rect2, action: Callable, words := false) -> Button:
	var node := Button.new()
	node.position = bounds.position
	node.size = bounds.size
	node.accessibility_name = caption
	node.text = caption if words else ""
	node.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		node.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	node.pressed.connect(action)
	parent.add_child(node)
	return node

func icon(parent: Control, id: String, caption: String, bounds: Rect2, action: Callable) -> Button:
	var button := hit(parent, caption, bounds, action)
	art(button, id, Rect2(Vector2.ZERO, bounds.size))
	return button

func overlay() -> Control:
	var node := Control.new()
	node.size = SCREEN.size
	add_child(node)
	node.hide()
	return node

var _fading := false

func fade_to(path: String) -> void:
	if _fading:
		return
	_fading = true
	var black := ColorRect.new()
	black.size = SCREEN.size
	black.color = Color.BLACK
	black.modulate.a = 0.0
	add_child(black)
	await create_tween().tween_property(black, "modulate:a", 1.0, 0.60).finished
	await get_tree().create_timer(0.5).timeout
	get_tree().change_scene_to_file(path)

const PAINT := "res://assets/paint/"
const LAYERS := {"A1": [0, 0, 1040, 720, 255], "A2": [0, 0, 1040, 720, 255], "A3": [0, 0, 1040, 720, 255], "A4": [0, 0, 1040, 720, 255], "A5": [0, 0, 874, 720, 255], "A6": [0, 0, 781, 720, 38], "A7": [258, 0, 369, 720, 255], "A8": [124, 0, 913, 720, 255], "A9": [0, 461, 1040, 259, 41], "A10": [0, 0, 1040, 720, 255], "A11": [0, 0, 1040, 720, 255], "A12": [0, 0, 1040, 720, 255], "A13": [12, 133, 812, 518, 255], "A14": [0, 301, 1040, 419, 255], "A15": [0, 456, 1040, 264, 255], "A16": [0, 0, 1040, 720, 36], "A17": [30, 0, 1003, 720, 255], "A18": [500, 0, 282, 305, 255], "A19": [17, 4, 909, 640, 255], "A20": [91, 70, 600, 567, 255], "A21": [423, 414, 74, 193, 255], "A22": [260, 148, 377, 400, 255], "A23": [636, 417, 160, 179, 99], "A24": [638, 414, 135, 116, 255], "A25": [653, 380, 55, 116, 255], "A26": [670, 426, 45, 60, 255], "A27": [83, 97, 662, 403, 78], "A28": [83, 97, 662, 403, 255], "A29": [0, 0, 1040, 720, 141], "A31": [0, 0, 1040, 691, 255], "A32": [211, 24, 171, 58, 227], "A33": [83, 33, 128, 97, 120], "A34": [16, 29, 62, 65, 255], "A35": [67, 265, 139, 112, 255], "A36": [33, 56, 272, 536, 255], "A37": [31, 220, 223, 206, 143], "A38": [67, 259, 141, 120, 255], "A39": [2, 397, 206, 300, 255], "A41": [258, 53, 228, 667, 120], "A42": [314, 270, 313, 147, 255], "A43": [324, 0, 125, 720, 255], "A45": [846, 68, 149, 652, 218], "A46": [914, 62, 21, 389, 255], "A47": [838, 59, 162, 454, 255], "A48": [888, 505, 76, 42, 255], "A49": [972, 509, 25, 38, 255], "A50": [1014, 70, 22, 389, 255], "A51": [858, 443, 125, 49, 255], "A52": [852, 430, 141, 72, 109], "A53": [858, 442, 125, 49, 133], "A54": [844, 434, 152, 14, 255], "A55": [33, 135, 904, 491, 224], "A57": [75, 556, 866, 164, 255], "A58": [163, 623, 699, 61, 255], "A59": [761, 286, 279, 301, 255], "A60": [722, 324, 233, 160, 255], "A61": [0, 0, 1040, 720, 255], "A62": [0, 0, 1040, 720, 255], "A63": [0, 272, 1040, 448, 255], "A64": [0, 290, 1040, 430, 255], "A65": [0, 0, 1040, 720, 71], "A67": [216, 0, 297, 720, 255], "A68": [253, 114, 225, 511, 255], "A69": [273, 165, 144, 439, 255], "A70": [216, 0, 281, 720, 255], "A71": [272, 21, 183, 679, 255], "A72": [368, 485, 95, 122, 92], "A73": [0, 0, 1040, 720, 255], "A74": [0, 0, 1040, 720, 255], "A76": [698, 718, 342, 2, 255], "B1": [0, 0, 1040, 720, 255], "B2": [13, 0, 1027, 720, 19], "B3": [0, 0, 1040, 720, 150], "B4": [0, 0, 1040, 720, 255], "B5": [0, 0, 1040, 720, 255], "B6": [220, 116, 217, 525, 255], "B7": [202, 57, 284, 646, 255], "B8": [134, 6, 120, 676, 255], "B9": [0, 0, 1040, 720, 181], "B10": [0, 0, 1040, 351, 97], "B11": [0, 0, 1040, 351, 97], "B12": [430, 0, 180, 64, 255], "B13": [603, 0, 436, 720, 255], "B14": [579, 2, 461, 718, 255], "B15": [551, 424, 319, 237, 255], "B16": [0, 593, 1040, 127, 255], "B17": [355, 570, 662, 150, 55], "B18": [0, 616, 381, 104, 235], "B19": [0, 616, 381, 104, 166], "B20": [202, 181, 491, 430, 255], "B21": [343, 130, 263, 478, 255], "B22": [7, 55, 1019, 614, 255], "B23": [528, 82, 446, 553, 255], "B24": [516, 88, 416, 521, 255], "B25": [405, 0, 532, 637, 255], "B26": [342, 314, 556, 351, 255], "B28": [518, 136, 333, 513, 255], "B30": [102, 121, 731, 525, 255], "B31": [473, 66, 411, 564, 255], "B32": [21, 530, 600, 180, 255], "B33": [0, 0, 1040, 720, 75], "B34": [0, 488, 573, 212, 70], "B35": [0, 0, 1040, 720, 160], "B36": [0, 149, 104, 368, 255], "B37": [0, 139, 55, 397, 255], "B38": [0, 0, 1040, 720, 202], "B39": [681, 541, 337, 179, 255], "B40": [0, 0, 1009, 667, 93], "B41": [0, 481, 1040, 239, 236], "B43": [769, 0, 271, 720, 255], "B44": [71, 34, 76, 132, 255], "B45": [37, 25, 177, 103, 53], "B46": [38, 23, 178, 103, 255], "B49": [146, 0, 318, 58, 255], "B50": [174, 0, 271, 41, 255], "B51": [174, 0, 271, 41, 255], "B52": [177, 0, 268, 41, 255], "B53": [221, 0, 192, 32, 255], "B54": [172, 3, 285, 57, 255], "B55": [310, 14, 137, 30, 255], "B56": [159, 26, 17, 225, 255], "B57": [108, 45, 927, 635, 255], "B58": [972, 7, 57, 97, 255], "B59": [977, 0, 63, 64, 255], "B61": [5, 548, 363, 143, 192], "B62": [82, 563, 68, 44, 255], "B63": [183, 512, 238, 132, 255], "B64": [211, 526, 91, 39, 255], "B65": [5, 464, 362, 143, 255], "B66": [297, 208, 300, 140, 255], "B67": [906, 343, 134, 354, 255], "B70": [972, 633, 64, 41, 255], "B71": [322, 421, 58, 78, 119], "B72": [322, 418, 58, 79, 145], "B73": [101, 144, 372, 261, 181], "B74": [100, 142, 373, 261, 139], "B75": [96, 136, 383, 362, 255], "B76": [317, 358, 119, 143, 143], "B77": [106, 146, 364, 349, 255], "B79": [0, 10, 1040, 710, 255], "B80": [744, 9, 281, 471, 255], "B81": [763, 35, 245, 419, 255], "B82": [152, 477, 181, 123, 255], "B83": [173, 485, 140, 93, 255], "B84": [226, 484, 93, 49, 255], "B85": [0, 0, 1040, 720, 255], "B87": [0, 0, 1040, 720, 82], "B88": [0, 0, 1002, 720, 255], "B89": [0, 0, 1040, 720, 255]}
func paint(parent: Control, id: String) -> TextureRect:
	var a: Array = LAYERS[id]
	var pic := art(parent,id,Rect2(a[0],a[1],a[2],a[3]))
	pic.modulate.a = a[4]/255.0
	return pic

const UI_FONT_PATH := "res://assets/fonts/KeinanMaruPopJP.ttf"
const UI_FONT_FALLBACK_PATH := "res://assets/fonts/KeinanPop.ttf"
const SHOP_FONT_PATH := "res://assets/fonts/SumrSans.ttf"

func load_ui_font() -> Font:
	var primary: Font = load(UI_FONT_PATH) as Font if ResourceLoader.exists(UI_FONT_PATH) else null
	if primary == null:
		return load(SHOP_FONT_PATH) as Font if ResourceLoader.exists(SHOP_FONT_PATH) else null
	var fbs: Array[Font] = []
	for fb_path: String in [UI_FONT_FALLBACK_PATH, SHOP_FONT_PATH]:
		if ResourceLoader.exists(fb_path):
			var fb := load(fb_path) as Font
			if fb != null:
				fbs.append(fb)
	if primary is FontFile and not fbs.is_empty():
		var font_copy := (primary as FontFile).duplicate() as FontFile
		font_copy.fallbacks = fbs
		return font_copy
	return primary

func apply_font():
	theme = Theme.new()
	var face := load_ui_font()
	if face != null:
		theme.default_font = face
	theme.default_font_size = 21

func blend(pic:TextureRect,mode:String):
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	var fx := "base+ink-2.0*base*ink" if mode=="exclusion" else ("1.0-min(vec3(1.0),(1.0-base)/max(ink,vec3(0.001)))" if mode=="burn" else "mix(2.0*base*ink,1.0-2.0*(1.0-base)*(1.0-ink),step(vec3(0.5),ink))")
	if mode=="dodge": fx="min(vec3(1.0),base/max(vec3(0.001),1.0-ink))"
	m.shader.code = "shader_type canvas_item; uniform sampler2D screen_tex:hint_screen_texture,filter_nearest; void fragment(){vec3 base=texture(screen_tex,SCREEN_UV).rgb; vec3 ink=texture(TEXTURE,UV).rgb; COLOR=vec4("+fx+",COLOR.a);}"
	pic.material = m

func settings_page() -> Control:
	var page := overlay()
	paint(page,"B82")
	paint(page,"B83")
	icon(page,"x","关闭设置",Rect2(299,481,26,26),page.hide)
	RenderQuality.load_and_apply(get_tree())
	if AudioServer.get_bus_index("SFX") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count-1,"SFX")
	_slider(page,"音效",Rect2(252,493,44,19),AudioServer.get_bus_index("SFX"))
	_slider(page,"音量",Rect2(231,524,77,19),0)
	_quality_slider(page,"画质",Rect2(231,555,77,19))
	return page

func _slider(parent: Control, caption: String, bounds: Rect2, bus: int) -> void:
	var slider := _settings_slider(caption, bounds)
	slider.max_value = 100
	slider.value = db_to_linear(AudioServer.get_bus_volume_db(bus)) * 100.0
	slider.value_changed.connect(func(value: float):
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(0.0001, value / 100))))
	parent.add_child(slider)

func _quality_slider(parent: Control, caption: String, bounds: Rect2) -> void:
	var slider := _settings_slider(caption, bounds)
	slider.tooltip_text = RenderQuality.quality_tooltip()
	slider.max_value = 2
	slider.step = 1
	slider.value = RenderQuality.get_quality_index()
	slider.value_changed.connect(func(value: float):
		RenderQuality.set_quality_index(roundi(value), get_tree())
		RenderQuality.save_quality_index(RenderQuality.get_quality_index()))
	parent.add_child(slider)

func _settings_slider(caption: String, bounds: Rect2) -> HSlider:
	var slider := HSlider.new()
	slider.accessibility_name = caption
	slider.position = bounds.position
	slider.size = bounds.size
	for state in ["slider", "grabber_area", "grabber_area_highlight"]:
		slider.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for state in ["grabber", "grabber_highlight", "grabber_disabled"]:
		slider.add_theme_icon_override(state, preload("res://assets/room_art/knob.png"))
	return slider

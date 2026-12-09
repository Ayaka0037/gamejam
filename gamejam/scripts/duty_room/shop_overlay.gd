extends Control

signal espresso_activated
signal backdrop_covered

const Progress = preload("res://scripts/core/progress_store.gd")
const Sfx = preload("res://scripts/core/scene_sfx.gd")
const SHOP_FONT_PATH := "res://assets/fonts/SumrSans.ttf"
const V2_DIR := "res://assets/paint_v2/"
const GRAYSCALE_SHADER_CODE := """
shader_type canvas_item;
void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	vec3 gray = mix(vec3(luma), vec3(0.42), 0.22) * 0.72;
	COLOR = vec4(gray, tex.a * 0.78);
}
"""

const ITEM_HOTSPOTS := {
	"infinite_mirror": Rect2(375, 76, 155, 160),
	"espresso": Rect2(545, 65, 255, 165),
	"gardening_kit": Rect2(390, 280, 275, 195),
	"auto_gimbal": Rect2(675, 265, 290, 210),
	"celestial_receiver": Rect2(415, 488, 295, 228),
	"red_scarf": Rect2(710, 488, 295, 228),
}

const DESC_BOX_SIZE := Vector2(296.0, 196.0)
const DESC_PARALLAX_RANGE := Vector2(14.0, 10.0)

var _shop_font: Font
var _gray_material: ShaderMaterial
var _drawer: Control
var _shop_sign: TextureButton
var _glow1: TextureRect
var _glow2: TextureRect
var _desc_box: TextureRect
var _desc_label: Label
var _toast_panel: PanelContainer
var _toast_label: Label
var _confirm_root: Control
var _confirm_label: Label
var _confirm_yes_cb: Callable
var _item_visuals: Dictionary = {}
var _item_tags: Dictionary = {}
var _item_buttons: Dictionary = {}
var _slide_tween: Tween
var _closing := false
var _elapsed: float = 0.0
var _hovered_item: String = ""
var _shop_light_sfx: AudioStreamPlayer


func _ready() -> void:
	name = "ShopOverlay"
	position = Vector2.ZERO
	size = Vector2(1040, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_load_shop_font()
	_build_ui()
	visibility_changed.connect(_on_visibility_changed)
	refresh_shop()


func _load_shop_font() -> void:
	if ResourceLoader.exists(SHOP_FONT_PATH):
		var loaded := load(SHOP_FONT_PATH)
		if loaded is Font:
			_shop_font = loaded as Font
	if _shop_font != null:
		var t := Theme.new()
		t.default_font = _shop_font
		t.default_font_size = 16
		theme = t


func _v2_tex(filename: String) -> Texture2D:
	var path := V2_DIR + filename + ".png"
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res as Texture2D
	var abs_p := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_p):
		var img := Image.load_from_file(abs_p)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func _add_v2_rect(parent: Control, filename: String, bounds: Rect2, alpha: float = 1.0, additive: bool = false) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = _v2_tex(filename)
	tr.position = bounds.position
	tr.size = bounds.size
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.modulate.a = alpha
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if additive:
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		tr.material = mat
	parent.add_child(tr)
	return tr


func _add_v2_region_rect(parent: Control, base_tex: Texture2D, base_origin: Vector2, region: Rect2) -> TextureRect:
	var tr := TextureRect.new()
	if base_tex != null:
		var atlas := AtlasTexture.new()
		atlas.atlas = base_tex
		atlas.region = region
		tr.texture = atlas
	tr.position = base_origin + region.position
	tr.size = region.size
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)
	return tr


func _build_grayscale_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = GRAYSCALE_SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


func _apply_shop_font(ctrl: Control) -> void:
	if _shop_font != null and ctrl != null:
		ctrl.add_theme_font_override("font", _shop_font)


func _build_ui() -> void:
	_gray_material = _build_grayscale_material()

	# Clicking transparent area outside shelf closes shop smoothly (no dimming below shop)
	var dim := Button.new()
	dim.position = Vector2.ZERO
	dim.size = Vector2(1040, 720)
	dim.flat = true
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		dim.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	dim.pressed.connect(close_animated)
	add_child(dim)

	_drawer = Control.new()
	_drawer.position = Vector2(724, 0)
	_drawer.size = Vector2(1040, 720)
	_drawer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_drawer)

	# 1010.psd 商店官方手绘分层（按商品与价签拆分，便于购后单独灰显与隐藏牌子）
	var bg := _add_v2_rect(_drawer, "shop_bg", Rect2(316, 0, 724, 720))
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_glow1 = _add_v2_rect(_drawer, "shop_glow1", Rect2(389, 486, 364, 234), 0.35, true)
	_glow2 = _add_v2_rect(_drawer, "shop_glow2", Rect2(426, 488, 309, 232), 0.48, true)

	var items_a_tex := _v2_tex("shop_items_a")
	var items_a_origin := Vector2(396, 73)
	_item_tags[Progress.ITEM_INFINITE_MIRROR] = _add_v2_region_rect(_drawer, items_a_tex, items_a_origin, Rect2(80, 0, 40, 68))
	_item_visuals[Progress.ITEM_INFINITE_MIRROR] = _add_v2_region_rect(_drawer, items_a_tex, items_a_origin, Rect2(0, 68, 120, 100))
	_item_tags[Progress.ITEM_ESPRESSO] = _add_v2_region_rect(_drawer, items_a_tex, items_a_origin, Rect2(165, 90, 112, 74))
	_item_visuals[Progress.ITEM_ESPRESSO] = _add_v2_region_rect(_drawer, items_a_tex, items_a_origin, Rect2(277, 0, 125, 160))
	_item_visuals[Progress.ITEM_CELESTIAL_RECEIVER] = _add_v2_region_rect(_drawer, items_a_tex, items_a_origin, Rect2(40, 450, 250, 197))
	_item_visuals[Progress.ITEM_RED_SCARF] = _add_v2_region_rect(_drawer, items_a_tex, items_a_origin, Rect2(310, 405, 293, 242))

	var items_b_tex := _v2_tex("shop_items_b")
	var items_b_origin := Vector2(458, 276)
	_item_visuals[Progress.ITEM_GARDENING_KIT] = _add_v2_region_rect(_drawer, items_b_tex, items_b_origin, Rect2(0, 0, 240, 206))
	_item_tags[Progress.ITEM_AUTO_GIMBAL] = _add_v2_region_rect(_drawer, items_b_tex, items_b_origin, Rect2(400, 0, 120, 206))

	_item_visuals[Progress.ITEM_AUTO_GIMBAL] = _add_v2_rect(_drawer, "shop_item_focus", Rect2(695, 275, 173, 200))
	_item_tags[Progress.ITEM_GARDENING_KIT] = _add_v2_rect(_drawer, "shop_price_tag", Rect2(399, 304, 115, 106))

	# 招牌「兑换柜」：点击扭曲变窄并收回商店
	_shop_sign = TextureButton.new()
	_shop_sign.texture_normal = _v2_tex("shop_sign")
	_shop_sign.position = Vector2(317, 330)
	_shop_sign.size = Vector2(112, 364)
	_shop_sign.ignore_texture_size = true
	_shop_sign.stretch_mode = TextureButton.STRETCH_SCALE
	_shop_sign.pivot_offset = Vector2(56, 22)
	_shop_sign.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_shop_sign.tooltip_text = "收起兑换柜"
	_shop_sign.pressed.connect(close_animated)
	_drawer.add_child(_shop_sign)

	# 6 个货架道具点击与悬停热区（日心游记不在商店显示）
	for item_id: String in ITEM_HOTSPOTS:
		var rect: Rect2 = ITEM_HOTSPOTS[item_id]
		var btn := Button.new()
		btn.position = rect.position
		btn.size = rect.size
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		btn.mouse_entered.connect(_on_item_hovered.bind(item_id))
		btn.mouse_exited.connect(_on_item_unhovered.bind(item_id))
		btn.pressed.connect(_on_item_clicked.bind(item_id))
		_drawer.add_child(btn)
		_item_buttons[item_id] = btn

	# 悬停介绍框（1010.psd 原图 `介绍`，贴近对应商品旁边并随鼠标微动）
	_desc_box = _add_v2_rect(self, "shop_desc_box", Rect2(Vector2.ZERO, DESC_BOX_SIZE))
	_desc_box.hide()

	_desc_label = Label.new()
	_desc_label.position = Vector2(24, 22)
	_desc_label.size = Vector2(DESC_BOX_SIZE.x - 48.0, DESC_BOX_SIZE.y - 44.0)
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desc_label.add_theme_font_size_override("font_size", 14)
	_desc_label.add_theme_color_override("font_color", Color(0.14, 0.12, 0.10))
	_apply_shop_font(_desc_label)
	_desc_box.add_child(_desc_label)

	# 左下角提示条（仅用于 F2 解锁代码与浓缩咖啡生效提示，绝不显示货币或不可购买提示）
	_toast_panel = PanelContainer.new()
	_toast_panel.position = Vector2(24, 588)
	_toast_panel.size = Vector2(342, 108)
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var toast_sb := StyleBoxFlat.new()
	toast_sb.bg_color = Color(0.09, 0.12, 0.11, 0.90)
	toast_sb.border_color = Color(0.75, 0.72, 0.56, 0.85)
	toast_sb.set_border_width_all(1)
	toast_sb.set_corner_radius_all(8)
	toast_sb.content_margin_left = 12
	toast_sb.content_margin_right = 12
	toast_sb.content_margin_top = 8
	toast_sb.content_margin_bottom = 8
	_toast_panel.add_theme_stylebox_override("panel", toast_sb)
	_toast_panel.hide()
	add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_label.add_theme_font_size_override("font_size", 14)
	_toast_label.add_theme_color_override("font_color", Color("#f2ebd8"))
	_apply_shop_font(_toast_label)
	_toast_panel.add_child(_toast_label)

	# 复用确认框（仅用于主动使用浓缩咖啡确认）
	_build_confirm_modal()


func _build_confirm_modal() -> void:
	_confirm_root = Control.new()
	_confirm_root.position = Vector2.ZERO
	_confirm_root.size = Vector2(1040, 720)
	_confirm_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_root.hide()
	add_child(_confirm_root)

	var dim := ColorRect.new()
	dim.position = Vector2.ZERO
	dim.size = Vector2(1040, 720)
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	_confirm_root.add_child(dim)

	_add_v2_rect(_confirm_root, "confirm_glow", Rect2(386, 265, 268, 190), 0.28, true)
	_add_v2_rect(_confirm_root, "confirm_bg", Rect2(427, 300, 186, 119))
	_add_v2_rect(_confirm_root, "confirm_options", Rect2(459, 366, 122, 33))

	_confirm_label = Label.new()
	_confirm_label.position = Vector2(320, 256)
	_confirm_label.size = Vector2(400, 36)
	_confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_label.add_theme_font_size_override("font_size", 16)
	_confirm_label.add_theme_color_override("font_color", Color("#f6f0de"))
	_confirm_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	_confirm_label.add_theme_constant_override("shadow_offset_x", 1)
	_confirm_label.add_theme_constant_override("shadow_offset_y", 1)
	_apply_shop_font(_confirm_label)
	_confirm_root.add_child(_confirm_label)

	var yes_btn := Button.new()
	yes_btn.position = Vector2(445, 358)
	yes_btn.size = Vector2(74, 42)
	yes_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		yes_btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	yes_btn.pressed.connect(func() -> void:
		_confirm_root.hide()
		if _confirm_yes_cb.is_valid():
			_confirm_yes_cb.call()
	)
	_confirm_root.add_child(yes_btn)

	var no_btn := Button.new()
	no_btn.position = Vector2(521, 358)
	no_btn.size = Vector2(74, 42)
	no_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		no_btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	no_btn.pressed.connect(func() -> void:
		Sfx.play_hard_click(self)
		_confirm_root.hide()
	)
	_confirm_root.add_child(no_btn)


func _on_visibility_changed() -> void:
	if visible:
		Sfx.play_page_turn(self)
		_start_shop_light_sfx()
		_closing = false
		_hovered_item = ""
		_confirm_root.hide()
		_desc_box.hide()
		_toast_panel.hide()
		refresh_shop()
		_animate_drawer(true)
	else:
		_stop_shop_light_sfx()


func _animate_drawer(opening: bool) -> void:
	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	if opening:
		_drawer.position.x = 724.0
		_shop_sign.scale.x = 1.0
	_slide_tween = create_tween()
	var target_x := 0.0 if opening else 724.0
	# 按原稿注释：点击商店时会扭一下（扭曲变窄）然后拉出商店，停止后复原状；回去亦然
	_slide_tween.tween_property(_shop_sign, "scale:x", 0.52, 0.09).set_trans(Tween.TRANS_SINE)
	_slide_tween.parallel().tween_property(_drawer, "position:x", target_x, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if opening:
		_slide_tween.tween_callback(func() -> void:
			backdrop_covered.emit()
		)
	_slide_tween.tween_property(_shop_sign, "scale:x", 1.0, 0.16).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if opening:
		_slide_tween.tween_callback(func() -> void:
			_shop_sign.scale.x = 1.0
		)
	else:
		_slide_tween.tween_callback(func() -> void:
			_shop_sign.scale.x = 1.0
			_closing = false
			hide()
		)


func close_shop() -> void:
	close_animated()


func close_animated() -> void:
	if not visible or _closing:
		return
	Sfx.play_hard_click(self)
	_stop_shop_light_sfx()
	_closing = true
	_hovered_item = ""
	_confirm_root.hide()
	_desc_box.hide()
	_toast_panel.hide()
	_animate_drawer(false)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _confirm_root.visible:
			Sfx.play_hard_click(self)
			_confirm_root.hide()
		else:
			close_animated()


func _process(delta: float) -> void:
	if not visible:
		return
	_elapsed += delta
	# 天体接收器模型底部呼吸光效（购买后仍保持彩色与呼吸光）
	if _glow1 != null and _glow2 != null:
		_glow1.modulate.a = 0.22 + 0.34 * (0.5 + 0.5 * sin(_elapsed * 1.45))
		_glow2.modulate.a = 0.28 + 0.42 * (0.5 + 0.5 * sin(_elapsed * 1.45 + 1.1))
	# 悬停商品介绍框随鼠标在商品旁轻微平滑位移
	if _desc_box != null and _desc_box.visible and not _hovered_item.is_empty():
		var target := _compute_desc_target_pos(_hovered_item)
		var weight := 1.0 - exp(-12.0 * delta)
		_desc_box.position = _desc_box.position.lerp(target, weight)


func _compute_desc_base_pos(item_id: String) -> Vector2:
	var box_size := _desc_box.size
	var anchor_rect: Rect2 = ITEM_HOTSPOTS.get(item_id, Rect2(500, 300, 150, 150))
	if _item_visuals.has(item_id):
		var vis: TextureRect = _item_visuals[item_id]
		anchor_rect = Rect2(vis.position + _drawer.position, vis.size)
	else:
		anchor_rect = Rect2(anchor_rect.position + _drawer.position, anchor_rect.size)

	var gap := 16.0
	var target_x := anchor_rect.position.x - box_size.x - gap
	if target_x < 16.0:
		target_x = anchor_rect.end.x + gap
	var target_y := anchor_rect.get_center().y - box_size.y * 0.5
	target_x = clampf(target_x, 16.0, size.x - box_size.x - 16.0)
	target_y = clampf(target_y, 16.0, size.y - box_size.y - 16.0)
	return Vector2(target_x, target_y)


func _compute_desc_target_pos(item_id: String) -> Vector2:
	var base_pos := _compute_desc_base_pos(item_id)
	var hotspot: Rect2 = ITEM_HOTSPOTS.get(item_id, Rect2(500, 300, 150, 150))
	var shifted_hotspot := Rect2(hotspot.position + _drawer.position, hotspot.size)
	var mouse_pos := get_local_mouse_position()
	var center := shifted_hotspot.get_center()
	var half_w := maxf(shifted_hotspot.size.x * 0.5, 1.0)
	var half_h := maxf(shifted_hotspot.size.y * 0.5, 1.0)
	var rel := Vector2(
		clampf((mouse_pos.x - center.x) / half_w, -1.0, 1.0),
		clampf((mouse_pos.y - center.y) / half_h, -1.0, 1.0)
	)
	var target := base_pos + rel * DESC_PARALLAX_RANGE
	target.x = clampf(target.x, 12.0, size.x - _desc_box.size.x - 12.0)
	target.y = clampf(target.y, 12.0, size.y - _desc_box.size.y - 12.0)
	return target


func refresh_shop() -> void:
	var progress := Progress.load_progress()
	var owned: Array = progress.get("owned_items", [])
	if _glow1 != null:
		_glow1.visible = true
	if _glow2 != null:
		_glow2.visible = true

	for item_id: String in _item_visuals:
		var is_owned := owned.has(item_id)
		var vis: TextureRect = _item_visuals[item_id]
		vis.material = _gray_material if is_owned and item_id != Progress.ITEM_CELESTIAL_RECEIVER else null
		if _item_tags.has(item_id):
			var tag: TextureRect = _item_tags[item_id]
			tag.visible = not is_owned
		if _item_buttons.has(item_id):
			var btn: Button = _item_buttons[item_id]
			var interactive_when_owned := item_id == Progress.ITEM_ESPRESSO or item_id == Progress.ITEM_CELESTIAL_RECEIVER
			btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if (not is_owned or interactive_when_owned) else Control.CURSOR_ARROW

	if not _hovered_item.is_empty():
		_update_desc_box(_hovered_item)


func _on_item_hovered(item_id: String) -> void:
	if _closing:
		return
	var was_visible := _desc_box.visible
	_hovered_item = item_id
	_update_desc_box(item_id)
	var target := _compute_desc_target_pos(item_id)
	if not was_visible:
		_desc_box.position = target
	_desc_box.show()


func _on_item_unhovered(item_id: String) -> void:
	if _hovered_item == item_id:
		_hovered_item = ""
		_desc_box.hide()


func _update_desc_box(item_id: String) -> void:
	var item := Progress.get_shop_item(item_id)
	if item.is_empty():
		return
	if item_id == Progress.ITEM_CELESTIAL_RECEIVER:
		var owned_receiver := Progress.has_item(item_id)
		if owned_receiver:
			var code := Progress.get_or_create_editor_unlock_code()
			var unlock_status := "本存档制谱器已永久解锁。" if Progress.is_chart_editor_unlocked() else "到列车页按 F2，输入代码：%s，即可永久解锁制谱器。" % code
			_desc_label.text = "%s\n\n%s" % [str(item.get("name", "天体接收器模型")), unlock_status]
		else:
			_desc_label.text = "%s\n\n接受指引。" % str(item.get("name", "天体接收器模型"))
		return
	if item_id == Progress.ITEM_RED_SCARF:
		_desc_label.text = "%s\n\n腐殖质。\n需要前置道具以解锁购买" % str(item.get("name", "红围巾"))
		return

	var progress := Progress.load_progress()
	var owned: Array = progress.get("owned_items", [])
	var is_owned := owned.has(item_id)
	var lines: PackedStringArray = [
		str(item.get("name", "")),
		"「%s」" % str(item.get("subtitle", "")),
		str(item.get("desc", "")),
	]
	if is_owned:
		if item_id == Progress.ITEM_ESPRESSO:
			lines.append("【已生效】本存档内不再出现睡觉的列车员" if Progress.is_espresso_used() else "【已拥有】点击使用")
		else:
			lines.append("【已拥有】")
	_desc_label.text = "\n".join(lines)


func _show_toast(text: String) -> void:
	_toast_label.text = text
	_toast_panel.show()


func _open_confirm(prompt_text: String, on_yes: Callable) -> void:
	_confirm_label.text = prompt_text
	_confirm_yes_cb = on_yes
	_confirm_root.show()
	Sfx.play_popup(self)


func _on_item_clicked(item_id: String) -> void:
	if _closing:
		return
	var item := Progress.get_shop_item(item_id)
	if item.is_empty():
		return
	if item_id == Progress.ITEM_CELESTIAL_RECEIVER:
		_restart_shop_light_sfx()
	else:
		_play_ui_click()
	if Progress.has_item(item_id):
		if item_id == Progress.ITEM_ESPRESSO:
			if not Progress.is_espresso_used():
				_open_confirm("是否主动使用「浓缩咖啡」？\n本存档内将不再出现睡觉的列车员。", _on_use_espresso)
		elif item_id == Progress.ITEM_CELESTIAL_RECEIVER:
			_update_desc_box(item_id)
		return

	if bool(item.get("requires_trio", false)) and not Progress.has_all_trio_items():
		return

	var price := int(item.get("price", 0))
	var progress := Progress.load_progress()
	var money := int(progress.get("currency", 0))
	if money < price:
		return

	var result := Progress.purchase_item(item_id, price)
	if not bool(result.get("ok", false)):
		return

	refresh_shop()
	if item_id == Progress.ITEM_CELESTIAL_RECEIVER:
		_update_desc_box(item_id)


func _on_use_espresso() -> void:
	var result := Progress.use_espresso()
	if bool(result.get("ok", false)):
		_show_toast("打起精神！已使用浓缩咖啡，本存档内不再出现睡觉的列车员。")
		espresso_activated.emit()
	refresh_shop()


func _play_ui_click() -> void:
	Sfx.play_soft_click(self)


func _start_shop_light_sfx() -> void:
	_stop_shop_light_sfx()
	_shop_light_sfx = Sfx.play(self, "light_fx", true)


func _restart_shop_light_sfx() -> void:
	if _shop_light_sfx != null and is_instance_valid(_shop_light_sfx):
		_shop_light_sfx.stop()
		_shop_light_sfx.play()
	else:
		_start_shop_light_sfx()


func _stop_shop_light_sfx() -> void:
	if _shop_light_sfx != null:
		Sfx.stop(_shop_light_sfx)
	_shop_light_sfx = null


func _exit_tree() -> void:
	_stop_shop_light_sfx()

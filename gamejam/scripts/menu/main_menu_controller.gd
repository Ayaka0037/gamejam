extends "res://scripts/psd_room_art.gd"

const Progress = preload("res://scripts/core/progress_store.gd")
const StoryEditorOverlay = preload("res://scripts/menu/story_editor_overlay.gd")
const SettingsPanelScript = preload("res://scripts/menu/settings_panel.gd")
const Sfx = preload("res://scripts/core/scene_sfx.gd")
const ROOM := "res://scenes/duty_room.tscn"
const V2_DIR := "res://assets/paint_v2/"
const MENU_OVERSCAN := 1.02
const BACKGROUND_TRAVEL := Vector2(5.0, 4.0)
const DUST_ORIGIN := Vector2(520, 394)
const FOLIAGE_ORIGIN := Vector2(-18, 390)
var background: TextureRect
var _menu_art: Control
var _dust: CPUParticles2D
var _parallax := Vector2.ZERO
var settings: Control
var saves: Control
var confirming: Control
var credits_page: Control
var story_editor: Control
var dev_panel_host: Control
var _dev_bar: HBoxContainer
var _dev_toggle_btn: Button
var _dev_menu_btn: Button
var _dev_story_btn: Button
var _settings_dev_toggle_btn: Button
var _settings_dev_menu_btn: Button
var entering := false

var prompt: Control
var _prompt_glow_tween: Tween
var overwrite := false
var foliage_silhouette: TextureRect
var _foliage_time := 0.0
var _glow_tweens: Dictionary = {}
var _train_sfx: AudioStreamPlayer

func _ready() -> void:
	get_tree().node_added.connect(_bind_button_sound)
	for node in find_children("*", "BaseButton", true, false):
		_bind_button_sound(node)
	Sfx.play(self, "light_fx", true)
	_train_sfx = Sfx.play_train_pass(self, true)
	apply_font()
	# The menu labels are baked into the background, so their hit areas share its transform.
	_menu_art = Control.new()
	_menu_art.size = SCREEN.size
	_menu_art.pivot_offset = SCREEN.get_center()
	_menu_art.scale = Vector2.ONE * MENU_OVERSCAN
	_menu_art.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_menu_art)
	background = art(_menu_art,"menu22",SCREEN)
	var glow_rects: Array[Rect2] = [
		Rect2(3, 3, 112, 41),
		Rect2(4, 10, 56, 32),
		Rect2(10, 4, 48, 34),
	]
	for i in 3:
		var area: Rect2 = [Rect2(317,358,119,50),Rect2(317,408,77,50),Rect2(317,458,77,43)][i]
		var b := hit(_menu_art,["开始游戏","继续","设置"][i],area,[enter_level,show_saves,show_settings][i])
		if i == 2:
			_set_button_sfx(b, "silent")
		var shade := art(b,"pressed"+str(i),Rect2(0,0,119,area.size.y))
		shade.hide()
		b.button_down.connect(shade.show)
		b.button_up.connect(shade.hide)
		var glow := _v2_art(b, "menu_glow_" + str(i), glow_rects[i])
		var add_mat := CanvasItemMaterial.new()
		add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		glow.material = add_mat
		glow.modulate = Color(1.0, 0.97, 0.88, 0.0)
		_bind_button_glow(b, glow, i)
	var motes := CPUParticles2D.new()
	motes.name = "Dust"
	motes.texture = preload("res://assets/rig/glow.png")
	motes.position = DUST_ORIGIN
	motes.local_coords = true
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	motes.emission_rect_extents = Vector2(515,347)
	motes.amount = 17
	motes.lifetime = 7.5
	motes.preprocess = 7.5
	motes.direction = Vector2.UP
	motes.spread = 29
	motes.gravity = Vector2.ZERO
	motes.initial_velocity_min = 5
	motes.initial_velocity_max = 14
	motes.scale_amount_min = 0.3
	motes.scale_amount_max = 0.94
	motes.color_ramp = Gradient.new()
	motes.color_ramp.offsets = PackedFloat32Array([0.0,0.24,0.66,1.0])
	motes.color_ramp.colors = PackedColorArray([Color(1,1,1,0),Color.WHITE,Color(1,1,1,0.83),Color(1,1,1,0)])
	add_child(motes)
	_dust = motes
	foliage_silhouette = _v2_art(self, "foliage_foreground", Rect2(FOLIAGE_ORIGIN, Vector2(172, 342)))
	foliage_silhouette.pivot_offset = Vector2(42, 342)
	foliage_silhouette.modulate = Color(0.82, 0.86, 0.80, 0.42)
	paint(self,"B70")
	var credits_button := hit(self,"制作信息",Rect2(972,633,64,41),func() -> void:
		Sfx.play_popup(self)
		credits_page.show())
	_set_button_sfx(credits_button, "silent")
	settings = settings_page()
	saves = overlay()
	paint(saves,"B80")
	art(saves,"papers",Rect2(763,35,97,419))
	var saves_notebook := _v2_art(saves, "notebook_closed", Rect2(772, 518, 210, 115))
	saves_notebook.modulate = Color(0.92, 0.90, 0.86, 0.82)
	var slot_ys: Array[int] = [42, 154, 270, 360]
	for i in range(1, 5):
		var data := Progress.load_progress(i)
		var used := FileAccess.file_exists(Progress.path(i))
		var slot_y: int = slot_ys[i - 1]
		var accessible_caption := "存档 %d 第 %d 天 %d 分 %s" % [i, data.story_round, data.best_score, data.stamp] if used else "存档 %d 空存档" % i
		var slot_btn := hit(saves, accessible_caption, Rect2(758, slot_y - 4, 250, 76), choose.bind(i), false)
		slot_btn.tooltip_text = data.stamp if used and not str(data.stamp).is_empty() else "空存档"
		if used:
			_save_label(saves, "存档 %d" % i, Rect2(866, slot_y + 1, 96, 20), 15, Color("#e8dec8"))
			_save_label(saves, _format_save_stamp(str(data.stamp)), Rect2(866, slot_y + 22, 96, 18), 13, Color("#d6cab3"))
			_save_label(saves, "%d 分" % data.best_score, Rect2(866, slot_y + 42, 96, 19), 14, Color("#ddd1bc"))
			var unlocked_endings: Variant = data.get("unlocked_endings", [])
			var has_ending := unlocked_endings is Array and (unlocked_endings as Array).size() > 0
			if has_ending:
				var badge := _v2_art(saves, "b1_badge", Rect2(969, slot_y + 2, 30, 30))
				badge.pivot_offset = Vector2(15, 15)
				badge.rotation = -0.08
				badge.modulate = Color(1.0, 1.0, 1.0, 0.85)
				_save_label(saves, "第%d天" % data.story_round, Rect2(958, slot_y + 34, 52, 18), 13, Color("#ddd1bc"), HORIZONTAL_ALIGNMENT_CENTER)
			else:
				_save_label(saves, "第%d天" % data.story_round, Rect2(958, slot_y + 22, 52, 18), 13, Color("#ddd1bc"), HORIZONTAL_ALIGNMENT_CENTER)
		else:
			_save_label(saves, "空存档", Rect2(866, slot_y + 20, 134, 26), 16, Color(0.867, 0.820, 0.737, 0.78))
	_set_button_sfx(icon(saves,"cross","关闭",Rect2(973,415,35,39),saves.hide), "hard")
	credits_page = _build_credits_page()
	prompt = overlay()
	dev_panel_host = SettingsPanelScript.new()
	add_child(dev_panel_host)
	dev_panel_host.dev_mode_changed.connect(func(_enabled: bool) -> void: _sync_dev_ui())
	dev_panel_host.dev_inventory_changed.connect(_sync_dev_ui)
	_build_dev_bar()
	_build_settings_dev_controls()
	_ensure_story_editor()
	_sync_dev_ui()


func _process(delta: float) -> void:
	var target := Vector2.ZERO
	if not entering:
		target = ((get_local_mouse_position() - SCREEN.get_center()) / SCREEN.get_center()).clamp(-Vector2.ONE, Vector2.ONE)
	_parallax = _parallax.lerp(target, 1.0 - exp(-7.0 * delta))
	# Centered overscan gives 10.4 × 7.2 px per side at the design resolution.
	_menu_art.position = -_parallax * BACKGROUND_TRAVEL
	_dust.position = DUST_ORIGIN - _parallax * Vector2(8.0, 6.0)
	_foliage_time += delta
	foliage_silhouette.rotation = sin(_foliage_time * 0.85) * 0.022
	var sway := Vector2(sin(_foliage_time * 0.6) * 2.0, 0.0)
	foliage_silhouette.position = FOLIAGE_ORIGIN + sway - _parallax * Vector2(10.0, 7.0)


func _tween_glow(idx: int, glow: TextureRect, target_alpha: float, duration: float) -> void:
	var prev: Tween = _glow_tweens.get(idx)
	if prev != null and prev.is_valid():
		prev.kill()
	var tw := create_tween()
	tw.tween_property(glow, "modulate:a", target_alpha, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_glow_tweens[idx] = tw


func _bind_button_glow(b: Button, glow: TextureRect, idx: int) -> void:
	var state := {"hovered": false, "pressed": false}
	b.mouse_entered.connect(func():
		state["hovered"] = true
		if not state["pressed"]:
			_tween_glow(idx, glow, 0.55, 0.16)
	)
	b.mouse_exited.connect(func():
		state["hovered"] = false
		if not state["pressed"]:
			_tween_glow(idx, glow, 0.0, 0.20)
	)
	b.button_down.connect(func():
		state["pressed"] = true
		_tween_glow(idx, glow, 0.95, 0.07)
	)
	b.button_up.connect(func():
		state["pressed"] = false
		_tween_glow(idx, glow, 0.55 if state["hovered"] else 0.0, 0.12)
	)


func _is_authoring_build() -> bool:
	return OS.has_feature("editor") or OS.has_feature("authoring") or Progress.is_chart_editor_unlocked() or Progress.is_dev_mode()


func _ensure_story_editor() -> void:
	if story_editor == null and _is_authoring_build():
		story_editor = StoryEditorOverlay.new()
		add_child(story_editor)


func _build_dev_bar() -> void:
	_dev_bar = HBoxContainer.new()
	_dev_bar.name = "DevModeBar"
	_dev_bar.position = Vector2(20, 18)
	_dev_bar.add_theme_constant_override("separation", 8)
	add_child(_dev_bar)

	_dev_toggle_btn = _make_dev_bar_btn("开发者模式：关", _on_dev_toggle_pressed, false)
	_dev_bar.add_child(_dev_toggle_btn)

	_dev_menu_btn = _make_dev_bar_btn("开发者道具面板", func() -> void:
		if dev_panel_host != null and dev_panel_host.has_method("open_dev_menu"):
			dev_panel_host.open_dev_menu()
	, true)
	_dev_bar.add_child(_dev_menu_btn)

	_dev_story_btn = _make_dev_bar_btn("剧情编辑器 [F2]", func() -> void:
		_ensure_story_editor()
		if story_editor != null:
			story_editor.open_editor()
	, false)
	_dev_bar.add_child(_dev_story_btn)


func _build_settings_dev_controls() -> void:
	if settings == null:
		return
	var row := HBoxContainer.new()
	row.name = "SettingsDevBar"
	row.position = Vector2(24, 636)
	row.add_theme_constant_override("separation", 8)
	settings.add_child(row)

	_settings_dev_toggle_btn = _make_dev_bar_btn("开发者模式：关", _on_dev_toggle_pressed, false)
	row.add_child(_settings_dev_toggle_btn)

	_settings_dev_menu_btn = _make_dev_bar_btn("开发者道具面板", func() -> void:
		if dev_panel_host != null and dev_panel_host.has_method("open_dev_menu"):
			dev_panel_host.open_dev_menu()
	, true)
	row.add_child(_settings_dev_menu_btn)


func _make_dev_bar_btn(caption: String, handler: Callable, accent: bool) -> Button:
	var btn := Button.new()
	btn.text = caption
	btn.pressed.connect(handler)
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", Color("#f5eddb"))
	var fill := Color(0.16, 0.36, 0.32, 0.90) if accent else Color(0.11, 0.16, 0.19, 0.86)
	var border := Color("#b8d8b0") if accent else Color("#6f7d6e")
	var normal_st := StyleBoxFlat.new()
	normal_st.bg_color = fill
	normal_st.border_color = border
	normal_st.set_border_width_all(1)
	normal_st.set_corner_radius_all(5)
	normal_st.set_content_margin_all(7)
	var hover_st := normal_st.duplicate() as StyleBoxFlat
	hover_st.bg_color = fill.lightened(0.15)
	btn.add_theme_stylebox_override("normal", normal_st)
	btn.add_theme_stylebox_override("hover", hover_st)
	btn.add_theme_stylebox_override("pressed", hover_st)
	return btn


func _on_dev_toggle_pressed() -> void:
	var next_state := not Progress.is_dev_mode()
	if dev_panel_host != null and dev_panel_host.has_method("set_dev_mode_enabled"):
		dev_panel_host.set_dev_mode_enabled(next_state)
	else:
		Progress.set_dev_mode(next_state)
		_sync_dev_ui()


func _sync_dev_ui() -> void:
	var enabled := Progress.is_dev_mode()
	if enabled:
		_ensure_story_editor()
	if _dev_toggle_btn != null:
		_dev_toggle_btn.text = "开发者模式：开" if enabled else "开发者模式：关"
	if _dev_menu_btn != null:
		_dev_menu_btn.visible = enabled
	if _dev_story_btn != null:
		_dev_story_btn.visible = enabled
	if _settings_dev_toggle_btn != null:
		_settings_dev_toggle_btn.text = "开发者模式：开" if enabled else "开发者模式：关"
	if _settings_dev_menu_btn != null:
		_settings_dev_menu_btn.visible = enabled


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if prompt.visible:
			Sfx.play_hard_click(self)
			dismiss()
			get_viewport().set_input_as_handled()
			return
		for page: Control in [credits_page, settings, saves]:
			if page.visible:
				Sfx.play_hard_click(self)
				page.hide()
				get_viewport().set_input_as_handled()
				return
	if not _is_authoring_build() or entering or story_editor == null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2:
		if story_editor.visible:
			story_editor.close_editor()
		else:
			story_editor.open_editor()
		get_viewport().set_input_as_handled()

func _v2_art(parent: Control, filename: String, bounds: Rect2) -> TextureRect:
	var node := TextureRect.new()
	var path := V2_DIR + filename + ".png"
	if ResourceLoader.exists(path):
		node.texture = load(path)
	else:
		var abs_p := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_p):
			var img := Image.load_from_file(abs_p)
			if img != null and not img.is_empty():
				node.texture = ImageTexture.create_from_image(img)
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_SCALE
	node.mouse_filter = MOUSE_FILTER_IGNORE
	node.position = bounds.position
	node.size = bounds.size
	parent.add_child(node)
	return node


func _save_label(parent: Control, text_value: String, bounds: Rect2, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lbl := Label.new()
	lbl.text = text_value
	lbl.position = bounds.position
	lbl.size = bounds.size
	lbl.horizontal_alignment = align
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.mouse_filter = MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	parent.add_child(lbl)
	return lbl


func _format_save_stamp(raw_stamp: String) -> String:
	var cleaned := raw_stamp.strip_edges()
	if cleaned.length() >= 16 and cleaned[4] == "-" and cleaned[7] == "-":
		return cleaned.substr(5, 11)
	return cleaned


func _build_credits_page() -> Control:
	var page := overlay()
	var dim := ColorRect.new()
	dim.size = SCREEN.size
	dim.color = Color(0.0, 0.0, 0.0, 0.58)
	page.add_child(dim)
	_v2_art(page, "credits_bg", Rect2(139, 107, 680, 405))
	var b2_title := _v2_art(page, "title_huayuanlu_b2", Rect2(142, 18, 180, 90))
	var ink_mat := ShaderMaterial.new()
	ink_mat.shader = Shader.new()
	ink_mat.shader.code = "shader_type canvas_item; void fragment() { vec4 tex = texture(TEXTURE, UV); COLOR = vec4(0.95, 0.92, 0.84, tex.a * COLOR.a); }"
	b2_title.material = ink_mat
	b2_title.modulate.a = 0.88
	_v2_art(page, "credits_options", Rect2(519, 399, 277, 96))
	_set_button_sfx(hit(page, "我已知晓", Rect2(519, 399, 277, 48), page.hide), "hard")
	var quit_button := hit(page, "分不清退出游戏", Rect2(519, 447, 277, 48), _quit_with_sound)
	_set_button_sfx(quit_button, "hard")
	return page


func _bind_button_sound(node: Node) -> void:
	if node is BaseButton \
			and is_ancestor_of(node) \
			and not node.has_meta("button_sfx_override") \
			and not node.pressed.is_connected(_play_button_sound) \
			and not node.pressed.is_connected(_play_hard_click):
		var caption: String = node.accessibility_name
		if caption.is_empty() and node is Button:
			caption = node.text
		if caption.contains("关闭") or caption.begins_with("返回") or caption.begins_with("退出"):
			node.pressed.connect(_play_hard_click)
		else:
			node.pressed.connect(_play_button_sound)


func _play_button_sound() -> void:
	Sfx.play_soft_click(self)


func _play_hard_click() -> void:
	Sfx.play_hard_click(self)


func _set_button_sfx(button: BaseButton, mode: String) -> void:
	if button == null:
		return
	button.set_meta("button_sfx_override", mode)
	if button.pressed.is_connected(_play_button_sound):
		button.pressed.disconnect(_play_button_sound)
	if button.pressed.is_connected(_play_hard_click):
		button.pressed.disconnect(_play_hard_click)
	if mode == "hard":
		button.pressed.connect(_play_hard_click)


func _quit_with_sound() -> void:
	await get_tree().create_timer(0.75).timeout
	get_tree().quit()


func dismiss():
	if _prompt_glow_tween != null and _prompt_glow_tween.is_valid():
		_prompt_glow_tween.kill()
	prompt.hide()

func ask(title:String, option:String, action:Callable, cancel_action:Callable = dismiss):
	if _prompt_glow_tween != null and _prompt_glow_tween.is_valid():
		_prompt_glow_tween.kill()
	for child in prompt.get_children():
		prompt.remove_child(child)
		child.queue_free()
	var dim := ColorRect.new()
	dim.size = SCREEN.size
	dim.color = Color(0.0, 0.0, 0.0, 0.45)
	prompt.add_child(dim)
	hit(prompt, "关闭弹窗", SCREEN, dismiss)
	var glow := _v2_art(prompt, "confirm_glow", Rect2(386, 265, 268, 190))
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add_mat
	glow.modulate = Color(0.86, 0.94, 1.0, 0.24)
	_prompt_glow_tween = create_tween().set_loops()
	_prompt_glow_tween.tween_property(glow, "modulate:a", 0.36, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_prompt_glow_tween.tween_property(glow, "modulate:a", 0.16, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_v2_art(prompt, "confirm_bg", Rect2(427, 300, 186, 119))
	_v2_art(prompt, "confirm_options", Rect2(459, 366, 122, 33))
	if not title.is_empty():
		var lbl := Label.new()
		lbl.text = title
		lbl.position = Vector2(320, 260)
		lbl.size = Vector2(400, 32)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_color", Color("#f6f0de"))
		lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
		lbl.add_theme_constant_override("shadow_offset_x", 1)
		lbl.add_theme_constant_override("shadow_offset_y", 1)
		lbl.mouse_filter = MOUSE_FILTER_IGNORE
		prompt.add_child(lbl)
	var yes_button := hit(prompt, option, Rect2(445, 358, 74, 42), action)
	var no_button := hit(prompt, "否", Rect2(521, 358, 74, 42), cancel_action)
	if title.contains("退出") or option == "是":
		_set_button_sfx(yes_button, "silent")
	_set_button_sfx(no_button, "hard")
	prompt.show()
	Sfx.play_popup(self)

func show_settings():
	Sfx.play_page_turn(self)
	settings.show()

func show_saves():
	overwrite = false
	saves.show()

func choose(i:int):
	if overwrite:
		ask("覆盖存档 %d？原进度将丢失" % i,"确认覆盖",begin.bind(i,true))
	elif FileAccess.file_exists(Progress.path(i)):
		begin(i,false)

func fresh():
	dismiss()
	var i := Progress.empty()
	if i == 0:
		overwrite = true
		saves.show()
	else:
		begin(i,true)

func enter_level():
	if Progress.recent() == 0:
		fresh()
	else:
		ask("", "继续上次", begin.bind(Progress.recent(), false), fresh)

func begin(i:int,fresh_game:bool):
	if entering: return
	Progress.current = i
	if fresh_game:
		var init_data: Dictionary = {}
		if Progress.is_dev_mode():
			init_data["dev_mode"] = true
			init_data["currency"] = Progress.DEV_GRANT_AMOUNT
			init_data["dev_currency_granted"] = true
		if Progress.save_progress(init_data) != OK:
			ask("保存失败","返回",dismiss)
			return
	elif Progress.is_dev_mode():
		Progress.set_dev_mode(true, i)
	Progress.remember(i)
	entering = true
	overlay().show()
	prompt.hide()
	saves.hide()
	get_tree().set_meta("from_title",true)
	for pose in [22,23,26]:
		background.texture = load(PAINT+"menu%d.png"%pose)
		await get_tree().create_timer({22:0.7,23:0.8,26:1.0}[pose]).timeout
	fade_to(ROOM)

class_name Level2MonorailController
extends RefCounted

const Chart = preload("res://scripts/data/chart_data.gd")

const LEVEL2_BGM_PATH: String = "res://assets/audio/bgm/level2_bgm.mp3"
const VIEWPORT_SIZE: Vector2 = Vector2(1323.0, 959.0)
const UI_FONT_PATH: String = "res://assets/fonts/KeinanMaruPopJP.ttf"
const UI_FONT_FALLBACK_A: String = "res://assets/fonts/KeinanPop.ttf"
const UI_FONT_FALLBACK_B: String = "res://assets/fonts/SumrSans.ttf"

const B2_DIR: String = "res://assets/b2/"
const POSE_TEXTURES: Dictionary = {
	"normal": "res://assets/paint/pose22.png",
	"happy": "res://assets/paint/pose23.png",
	"smile": "res://assets/paint/pose23.png",
	"joy": "res://assets/paint/pose23.png",
	"surprise": "res://assets/paint/pose24.png",
	"alert": "res://assets/paint/pose24.png",
	"active": "res://assets/paint/pose25.png",
	"sad": "res://assets/paint/pose26.png",
	"tired": "res://assets/paint/pose26.png",
	"phone": "res://assets/paint/pose28.png",
}

var hud_root: Control = null
var portrait_mask_rect: TextureRect = null
var portrait_rect: TextureRect = null
var portrait_fallback: Label = null
var dialog_box_rect: TextureRect = null
var dialogue_label: Label = null
var combo_label: Label = null
var cue_label: Label = null
var segment_label: Label = null
var platform_lights_box: HBoxContainer = null
var judge_ring_left: TextureRect = null
var judge_ring_right: TextureRect = null
var hit_fx_left: TextureRect = null
var hit_fx_right: TextureRect = null
var note_layer: Control = null
var blackout_overlay: ColorRect = null

var _ui_font: Font = null
var _note_pool: Array[TextureRect] = []
var _light_badges: Array[PanelContainer] = []
var _tex_cache: Dictionary = {}

# Gameplay state
var train_direction: int = 1 # 1 = forward (default), -1 = backward
var train_pos_sec: float = 0.0
var resolved_ids: Dictionary = {}
var station_lights: Dictionary = {}
var car_light_order: Array[String] = []
var active_station_id: String = ""
var current_segment_index: int = 0
var segment_light_order: Array[int] = []
var blackout_active: bool = false
var blackout_end_sec: float = -1.0
var _teleport_flash_alpha: float = 0.0
var _hit_fx_left_timer: float = 0.0
var _hit_fx_right_timer: float = 0.0
var _expression: String = "normal"
var _segments_cache: Array[Dictionary] = []


func _load_font() -> Font:
	if _ui_font != null:
		return _ui_font
	if ResourceLoader.exists(UI_FONT_PATH):
		var primary := load(UI_FONT_PATH) as FontFile
		if primary != null:
			var fallbacks: Array[Font] = []
			for fb_path: String in [UI_FONT_FALLBACK_A, UI_FONT_FALLBACK_B]:
				if ResourceLoader.exists(fb_path):
					var fb := load(fb_path) as Font
					if fb != null:
						fallbacks.append(fb)
			if not fallbacks.is_empty():
				primary.fallbacks = fallbacks
			_ui_font = primary
			return _ui_font
	for alt_path: String in [UI_FONT_FALLBACK_A, UI_FONT_FALLBACK_B]:
		if ResourceLoader.exists(alt_path):
			_ui_font = load(alt_path) as Font
			if _ui_font != null:
				return _ui_font
	return null


func _load_tex(res_path: String) -> Texture2D:
	if _tex_cache.has(res_path):
		return _tex_cache[res_path]
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = load(res_path) as Texture2D
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	_tex_cache[res_path] = tex
	return tex


func setup_hud(parent_hud_root: Control, custom_font: Font = null) -> void:
	if parent_hud_root == null:
		return
	if custom_font != null:
		_ui_font = custom_font
	else:
		_load_font()

	if is_instance_valid(hud_root):
		hud_root.queue_free()

	hud_root = Control.new()
	hud_root.name = "MonorailRightHud"
	hud_root.position = Vector2.ZERO
	hud_root.size = VIEWPORT_SIZE
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.hide()
	parent_hud_root.add_child(hud_root)

	# 右侧手绘底板 (hud_layer_4_right.png)
	var right_panel := TextureRect.new()
	right_panel.name = "RightHudArt"
	right_panel.position = Vector2(780.0, 0.0)
	right_panel.size = Vector2(543.0, 959.0)
	right_panel.texture = _load_tex(B2_DIR + "hud_layer_4_right.png")
	right_panel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	right_panel.stretch_mode = TextureRect.STRETCH_SCALE
	right_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(right_panel)

	# 右侧立绘剪切蒙版槽位 (portrait_mask_slot.png: bbox [820, 170, 1285, 703])
	portrait_mask_rect = TextureRect.new()
	portrait_mask_rect.name = "PortraitMaskSlot"
	portrait_mask_rect.position = Vector2(820.0, 170.0)
	portrait_mask_rect.size = Vector2(465.0, 533.0)
	portrait_mask_rect.texture = _load_tex(B2_DIR + "portrait_mask_slot.png")
	portrait_mask_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait_mask_rect.stretch_mode = TextureRect.STRETCH_SCALE
	portrait_mask_rect.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	portrait_mask_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(portrait_mask_rect)

	# 主角立绘 + 主页面背景（被 portrait_mask_slot 剪切蒙版裁切）
	portrait_rect = TextureRect.new()
	portrait_rect.name = "MonorailPortrait"
	portrait_rect.position = Vector2(-40.0, -10.0)
	portrait_rect.size = Vector2(545.0, 560.0)
	portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_rect.texture = _load_tex(POSE_TEXTURES["normal"])
	portrait_mask_rect.add_child(portrait_rect)

	portrait_fallback = Label.new()
	portrait_fallback.position = Vector2(0.0, 220.0)
	portrait_fallback.size = Vector2(465.0, 60.0)
	portrait_fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	portrait_fallback.text = "【主角立绘】"
	portrait_fallback.visible = portrait_rect.texture == null
	_apply_font(portrait_fallback, 24)
	portrait_mask_rect.add_child(portrait_fallback)

	# 顶部操作/方向提示（左侧 60% 区域上方）
	cue_label = Label.new()
	cue_label.position = Vector2(180.0, 96.0)
	cue_label.size = Vector2(560.0, 46.0)
	cue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cue_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cue_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_font(cue_label, 26)
	cue_label.add_theme_color_override("font_color", Color("#8af2ff"))
	cue_label.add_theme_color_override("font_outline_color", Color("#0d1a24"))
	cue_label.add_theme_constant_override("outline_size", 5)
	hud_root.add_child(cue_label)

	# 段落与站台灯序号条（左侧上方）
	segment_label = Label.new()
	segment_label.position = Vector2(40.0, 28.0)
	segment_label.size = Vector2(220.0, 36.0)
	segment_label.text = "第 1 段 · 向前"
	segment_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_font(segment_label, 20)
	segment_label.add_theme_color_override("font_color", Color("#f3ebd8"))
	segment_label.add_theme_color_override("font_outline_color", Color("#0d1a24"))
	segment_label.add_theme_constant_override("outline_size", 4)
	hud_root.add_child(segment_label)

	platform_lights_box = HBoxContainer.new()
	platform_lights_box.name = "PlatformLightsStrip"
	platform_lights_box.position = Vector2(40.0, 66.0)
	platform_lights_box.size = Vector2(700.0, 38.0)
	platform_lights_box.add_theme_constant_override("separation", 8)
	platform_lights_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(platform_lights_box)

	# 底部节拍判定轨道与双判定环 (judge_ring_left / judge_ring_right)
	note_layer = Control.new()
	note_layer.name = "MonorailRhythmTrack"
	note_layer.position = Vector2.ZERO
	note_layer.size = VIEWPORT_SIZE
	note_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(note_layer)

	var track_bg := Panel.new()
	track_bg.position = Vector2(248.0, 718.0)
	track_bg.size = Vector2(496.0, 72.0)
	track_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tb_sb := StyleBoxFlat.new()
	tb_sb.bg_color = Color(0.06, 0.10, 0.14, 0.62)
	tb_sb.border_color = Color(0.45, 0.78, 0.88, 0.55)
	tb_sb.set_border_width_all(2)
	tb_sb.set_corner_radius_all(18)
	track_bg.add_theme_stylebox_override("panel", tb_sb)
	note_layer.add_child(track_bg)

	judge_ring_left = TextureRect.new()
	judge_ring_left.position = Vector2(273.0, 712.0)
	judge_ring_left.size = Vector2(63.0, 85.0)
	judge_ring_left.texture = _load_tex(B2_DIR + "judge_ring_left.png")
	judge_ring_left.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	judge_ring_left.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	judge_ring_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_layer.add_child(judge_ring_left)

	judge_ring_right = TextureRect.new()
	judge_ring_right.position = Vector2(657.0, 710.0)
	judge_ring_right.size = Vector2(63.0, 85.0)
	judge_ring_right.texture = _load_tex(B2_DIR + "judge_ring_right.png")
	judge_ring_right.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	judge_ring_right.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	judge_ring_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_layer.add_child(judge_ring_right)

	hit_fx_left = TextureRect.new()
	hit_fx_left.position = Vector2(258.0, 695.0)
	hit_fx_left.size = Vector2(93.0, 117.0)
	hit_fx_left.texture = _load_tex(B2_DIR + "note_hit_fx_left.png")
	hit_fx_left.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hit_fx_left.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hit_fx_left.modulate = Color(1.0, 1.0, 1.0, 0.0)
	hit_fx_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_layer.add_child(hit_fx_left)

	hit_fx_right = TextureRect.new()
	hit_fx_right.position = Vector2(641.0, 693.0)
	hit_fx_right.size = Vector2(93.0, 117.0)
	hit_fx_right.texture = _load_tex(B2_DIR + "note_hit_fx.png")
	hit_fx_right.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hit_fx_right.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hit_fx_right.modulate = Color(1.0, 1.0, 1.0, 0.0)
	hit_fx_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_layer.add_child(hit_fx_right)

	# 跨栏对白框 (dialog_box.png: bbox [524, 579, 962, 797])
	dialog_box_rect = TextureRect.new()
	dialog_box_rect.name = "MonorailDialogBox"
	dialog_box_rect.position = Vector2(524.0, 579.0)
	dialog_box_rect.size = Vector2(438.0, 218.0)
	dialog_box_rect.texture = _load_tex(B2_DIR + "dialog_box.png")
	dialog_box_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dialog_box_rect.stretch_mode = TextureRect.STRETCH_SCALE
	dialog_box_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(dialog_box_rect)

	dialogue_label = Label.new()
	dialogue_label.position = Vector2(42.0, 36.0)
	dialogue_label.size = Vector2(340.0, 128.0)
	dialogue_label.text = "列车持续前行中，按节拍切换方向并留意站台车灯。"
	dialogue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dialogue_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_font(dialogue_label, 22)
	dialogue_label.add_theme_color_override("font_color", Color("#1e2d38"))
	dialog_box_rect.add_child(dialogue_label)

	# 右下角蓝色 Combo
	combo_label = Label.new()
	combo_label.position = Vector2(1010.0, 792.0)
	combo_label.size = Vector2(280.0, 128.0)
	combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combo_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	combo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combo_label.text = "COMBO\n0"
	_apply_font(combo_label, 40)
	combo_label.add_theme_color_override("font_color", Color("#58d4ff"))
	combo_label.add_theme_color_override("font_outline_color", Color("#0c2436"))
	combo_label.add_theme_constant_override("outline_size", 6)
	hud_root.add_child(combo_label)

	# 黑屏瞬移遮罩
	blackout_overlay = ColorRect.new()
	blackout_overlay.name = "MonorailBlackoutOverlay"
	blackout_overlay.position = Vector2.ZERO
	blackout_overlay.size = VIEWPORT_SIZE
	blackout_overlay.color = Color(0.0, 0.0, 0.0, 0.0)
	blackout_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blackout_overlay.z_index = 40
	hud_root.add_child(blackout_overlay)


func _apply_font(ctrl: Control, font_size: int) -> void:
	if ctrl == null:
		return
	var f := _load_font()
	if f != null:
		ctrl.add_theme_font_override("font", f)
	ctrl.add_theme_font_size_override("font_size", font_size)


func set_visible_hud(visible: bool) -> void:
	if hud_root != null:
		hud_root.visible = visible


func set_combo(combo: int) -> void:
	if combo_label != null:
		combo_label.text = "COMBO\n%d" % combo


func set_dialogue(text: String) -> void:
	if dialogue_label != null and not text.is_empty():
		dialogue_label.text = text


func set_expression(expr_name: String) -> void:
	_expression = expr_name
	if portrait_rect == null:
		return
	var key := expr_name.strip_edges().to_lower()
	var tex_path: String = POSE_TEXTURES.get(key, POSE_TEXTURES["normal"])
	var tex := _load_tex(tex_path)
	if tex != null:
		portrait_rect.texture = tex
	match key:
		"happy", "smile", "joy":
			portrait_rect.modulate = Color(1.04, 1.02, 0.96, 1.0)
		"surprise", "alert":
			portrait_rect.modulate = Color(0.96, 1.04, 1.08, 1.0)
		"sad", "tired":
			portrait_rect.modulate = Color(0.86, 0.90, 0.98, 1.0)
		_:
			portrait_rect.modulate = Color.WHITE


func reset(chart: Chart = null) -> void:
	train_direction = 1
	train_pos_sec = 0.0
	resolved_ids.clear()
	station_lights.clear()
	car_light_order.clear()
	active_station_id = ""
	current_segment_index = 0
	segment_light_order.clear()
	blackout_active = false
	blackout_end_sec = -1.0
	_teleport_flash_alpha = 0.0
	_hit_fx_left_timer = 0.0
	_hit_fx_right_timer = 0.0
	_segments_cache = _build_segments_from_chart(chart)
	if not _segments_cache.is_empty():
		segment_light_order.assign(_segments_cache[0].get("order", []))
	_rebuild_platform_lights_ui(chart)
	if dialogue_label != null:
		dialogue_label.text = "列车持续前行中，按节拍切换方向并留意站台车灯。"
	if cue_label != null:
		cue_label.text = ""
	if combo_label != null:
		combo_label.text = "COMBO\n0"
	if blackout_overlay != null:
		blackout_overlay.color = Color(0.0, 0.0, 0.0, 0.0)
	set_expression("normal")
	_update_segment_label()


func seek_to_start(time_sec: float, chart: Chart, first_input_sec := 0.0) -> void:
	train_pos_sec = time_sec
	var beat_sec := chart.get_beat_sec()
	var latest_direction_sec := -1.0
	for item: Dictionary in chart.dropoff_nodes:
		var target_sec := float(item.get("target_beat", 0.0)) * beat_sec
		var kind := str(item.get("node_type", "dropoff"))
		var is_direction := kind in ["forward", "backward"]
		if target_sec >= time_sec and (not is_direction or target_sec >= first_input_sec):
			continue
		resolved_ids[str(item.get("id", ""))] = "skipped"
		if is_direction and target_sec < time_sec and target_sec >= latest_direction_sec:
			latest_direction_sec = target_sec
			train_direction = 1 if kind == "forward" else -1
	current_segment_index = _segment_for_beat(time_sec / beat_sec)
	segment_light_order.assign(_segments_cache[current_segment_index].get("order", []))
	_rebuild_platform_lights_ui(chart)
	_update_segment_label()
	_update_note_visuals(time_sec, chart)


func _parse_light_order(order_str: String) -> Array[int]:
	var out: Array[int] = []
	for part: String in order_str.split(",", false):
		var cleaned := part.strip_edges()
		if cleaned.is_valid_int():
			out.append(int(cleaned))
	return out


func _build_segments_from_chart(chart: Chart) -> Array[Dictionary]:
	var segs: Array[Dictionary] = [{"start_beat": 0.0, "order": []}]
	if chart == null:
		return segs
	for item: Dictionary in chart.dropoff_nodes:
		if str(item.get("node_type", "dropoff")) == "blackout":
			segs.append({
				"start_beat": float(item.get("target_beat", 0.0)),
				"order": _parse_light_order(str(item.get("segment_light_order", ""))),
				"blackout_id": str(item.get("id", "")),
			})
	return segs


func _segment_for_beat(beat: float) -> int:
	var seg_idx := 0
	for i: int in range(1, _segments_cache.size()):
		if beat >= float(_segments_cache[i].get("start_beat", 0.0)) - 0.001:
			seg_idx = i
	return seg_idx


func _rebuild_platform_lights_ui(chart: Chart) -> void:
	if platform_lights_box == null:
		return
	for child: Node in platform_lights_box.get_children():
		child.queue_free()
	_light_badges.clear()
	if chart == null:
		return
	var nums: Array[int] = []
	if not segment_light_order.is_empty():
		nums = segment_light_order.duplicate()
	else:
		var auto_num := 1
		for item: Dictionary in chart.dropoff_nodes:
			if str(item.get("node_type", "dropoff")) != "dropoff":
				continue
			var t_beat := float(item.get("target_beat", 0.0))
			if _segment_for_beat(t_beat) != current_segment_index:
				continue
			var pnum := int(item.get("platform_number", 0))
			if pnum <= 0:
				pnum = auto_num
			auto_num += 1
			nums.append(pnum)
	for pnum: int in nums:
		var badge := PanelContainer.new()
		badge.custom_minimum_size = Vector2(36.0, 34.0)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.14, 0.20, 0.26, 0.85)
		sb.border_color = Color("#4d6b7d")
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		badge.add_theme_stylebox_override("panel", sb)
		var lbl := Label.new()
		lbl.text = str(pnum)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_apply_font(lbl, 16)
		lbl.add_theme_color_override("font_color", Color("#9bb5c4"))
		badge.add_child(lbl)
		badge.set_meta("platform_number", pnum)
		badge.set_meta("label", lbl)
		badge.set_meta("style", sb)
		platform_lights_box.add_child(badge)
		_light_badges.append(badge)


func _refresh_platform_light_badges(chart: Chart) -> void:
	if chart == null:
		return
	var lit_nums: Dictionary = {}
	var auto_num := 1
	for item: Dictionary in chart.dropoff_nodes:
		if str(item.get("node_type", "dropoff")) != "dropoff":
			continue
		if _segment_for_beat(float(item.get("target_beat", 0.0))) != current_segment_index:
			continue
		var pnum := int(item.get("platform_number", 0))
		if pnum <= 0:
			pnum = auto_num
		auto_num += 1
		var nid := str(item.get("id", ""))
		if bool(station_lights.get(nid, false)):
			lit_nums[pnum] = true
	for badge: PanelContainer in _light_badges:
		var pnum := int(badge.get_meta("platform_number", 0))
		var is_lit := lit_nums.has(pnum)
		var sb: StyleBoxFlat = badge.get_meta("style")
		var lbl: Label = badge.get_meta("label")
		if sb != null:
			sb.bg_color = Color(0.18, 0.78, 0.92, 0.95) if is_lit else Color(0.14, 0.20, 0.26, 0.85)
			sb.border_color = Color("#fff2b2") if is_lit else Color("#4d6b7d")
		if lbl != null:
			lbl.add_theme_color_override("font_color", Color("#0c1c26") if is_lit else Color("#9bb5c4"))


func _update_segment_label() -> void:
	if segment_label == null:
		return
	var dir_txt := "向前 ▶" if train_direction >= 0 else "◀ 向后"
	segment_label.text = "第 %d 段 · %s" % [current_segment_index + 1, dir_txt]


func handle_input(song_time: float, direction: String, chart: Chart, judge_window_sec: float, callbacks: Dictionary = {}) -> bool:
	if chart == null or chart.dropoff_nodes.is_empty():
		return false
	var beat_sec := chart.get_beat_sec()
	var best_node: Dictionary = {}
	var best_dt := INF
	for item: Dictionary in chart.dropoff_nodes:
		var ntype := str(item.get("node_type", "dropoff"))
		if ntype not in ["forward", "backward"]:
			continue
		var nid := str(item.get("id", ""))
		if nid.is_empty() or resolved_ids.has(nid):
			continue
		var target_t := float(item.get("target_beat", 0.0)) * beat_sec
		var dt := absf(song_time - target_t)
		if dt <= judge_window_sec and dt < best_dt:
			best_dt = dt
			best_node = item
	if best_node.is_empty():
		return false

	var nid := str(best_node.get("id", ""))
	var ntype := str(best_node.get("node_type", "forward"))
	var expected_dir := "right" if ntype == "forward" else "left"
	if direction == expected_dir:
		resolved_ids[nid] = "hit"
		train_direction = 1 if ntype == "forward" else -1
		if ntype == "forward":
			_hit_fx_right_timer = 0.22
		else:
			_hit_fx_left_timer = 0.22
		_update_segment_label()
		if callbacks.has("on_hit") and callbacks["on_hit"] is Callable:
			(callbacks["on_hit"] as Callable).call(100, "切换%s +100" % ("向前" if train_direction > 0 else "向后"))
		return true
	else:
		resolved_ids[nid] = "wrong"
		train_direction = 1 if ntype == "forward" else -1
		_update_segment_label()
		if callbacks.has("on_miss") and callbacks["on_miss"] is Callable:
			(callbacks["on_miss"] as Callable).call(true, "方向音符失误")
		return true


func tick(song_time: float, delta: float, chart: Chart, world_view: Node, judge_window_sec: float, callbacks: Dictionary = {}) -> void:
	if chart == null:
		return
	var beat_sec := chart.get_beat_sec()
	# 列车始终保持移动状态（默认向前）
	train_pos_sec += delta * float(train_direction)

	# 1. 黑屏节点：自定义时长、清空车灯顺序和触发状态、刷新新段落配置
	var in_blackout := false
	for item: Dictionary in chart.dropoff_nodes:
		if str(item.get("node_type", "dropoff")) != "blackout":
			continue
		var nid := str(item.get("id", ""))
		if resolved_ids.get(nid) == "skipped":
			continue
		var t_start := float(item.get("target_beat", 0.0)) * beat_sec
		var dur := maxf(0.1, float(item.get("duration_sec", 1.0)))
		var t_end := t_start + dur
		if song_time >= t_start and song_time < t_end:
			in_blackout = true
			if not resolved_ids.has(nid):
				resolved_ids[nid] = "triggered"
				blackout_active = true
				blackout_end_sec = t_end
				# 清空当前场景的车灯顺序与触发状态，刷新至新段落
				station_lights.clear()
				car_light_order.clear()
				active_station_id = ""
				current_segment_index = _segment_for_beat(float(item.get("target_beat", 0.0)))
				segment_light_order = _parse_light_order(str(item.get("segment_light_order", "")))
				_rebuild_platform_lights_ui(chart)
				_update_segment_label()
				if cue_label != null:
					cue_label.text = "信号切换中..."
			break
	if blackout_active and not in_blackout and song_time >= blackout_end_sec:
		blackout_active = false
		_teleport_flash_alpha = 0.85
		train_pos_sec = song_time
		if callbacks.has("on_feedback") and callbacks["on_feedback"] is Callable:
			(callbacks["on_feedback"] as Callable).call("进入第 %d 段" % (current_segment_index + 1), Color("#8af2ff"))

	# 更新黑屏遮罩
	if blackout_overlay != null:
		if in_blackout:
			blackout_overlay.color = Color(0.0, 0.0, 0.0, 1.0)
		elif _teleport_flash_alpha > 0.0:
			_teleport_flash_alpha = maxf(0.0, _teleport_flash_alpha - delta * 3.2)
			blackout_overlay.color = Color(0.75, 0.96, 1.0, _teleport_flash_alpha * 0.45)
		else:
			blackout_overlay.color = Color(0.0, 0.0, 0.0, 0.0)

	# 2. 方向音符未击打超时自动切换方向，送客节点自动判定
	var cue_text := ""
	var auto_num := 1
	var last_seg := -1
	for item: Dictionary in chart.dropoff_nodes:
		var ntype := str(item.get("node_type", "dropoff"))
		var nid := str(item.get("id", ""))
		var target_beat := float(item.get("target_beat", 0.0))
		var seg_idx := _segment_for_beat(target_beat)
		if seg_idx != last_seg:
			last_seg = seg_idx
			auto_num = 1
		var pnum := int(item.get("platform_number", 0))
		if ntype == "dropoff":
			if pnum <= 0:
				pnum = auto_num
			auto_num += 1

		if nid.is_empty() or resolved_ids.has(nid):
			continue
		var cue_t := float(item.get("cue_beat", 0.0)) * beat_sec
		var target_t := target_beat * beat_sec

		if ntype in ["forward", "backward"]:
			if song_time > target_t + judge_window_sec:
				resolved_ids[nid] = "pass"
				train_direction = 1 if ntype == "forward" else -1
				_update_segment_label()
				if callbacks.has("on_miss") and callbacks["on_miss"] is Callable:
					(callbacks["on_miss"] as Callable).call(false, "")
				continue
			if song_time >= cue_t and song_time <= target_t + judge_window_sec and cue_text.is_empty():
				cue_text = "→ 向前音符 (按 D/右)" if ntype == "forward" else "← 向后音符 (按 A/左)"
		elif ntype == "dropoff":
			# 轨道侧面送客节点：到达对应节拍自动判定，点亮序号站台灯与车灯
			if song_time >= target_t:
				resolved_ids[nid] = "auto_hit"
				active_station_id = nid
				station_lights[nid] = true
				var light_id := str(item.get("car_light_id", "")).strip_edges()
				if light_id.is_empty():
					light_id = str(pnum)
				car_light_order.append(light_id)
				var side := -1 if str(item.get("direction", "left")) == "left" else 1
				if world_view != null and world_view.has_method("spawn_passenger_dropoff_fx"):
					world_view.call("spawn_passenger_dropoff_fx", side)
				var expr := str(item.get("expression", "happy"))
				if not expr.is_empty():
					set_expression(expr)
				var line := str(item.get("dialogue", "")).strip_edges()
				var st_name := str(item.get("station", "站台 %d" % pnum))
				if not line.is_empty():
					set_dialogue(line)
				else:
					set_dialogue("已安全送达「%s」（%d号灯）" % [st_name, pnum])
				_refresh_platform_light_badges(chart)
				if callbacks.has("on_hit") and callbacks["on_hit"] is Callable:
					(callbacks["on_hit"] as Callable).call(100, "送达 %d 号站台灯 +100" % pnum)
			elif song_time >= cue_t and cue_text.is_empty():
				var st_name := str(item.get("station", ""))
				cue_text = "即将停靠 #%d %s" % [pnum, st_name]

	if cue_label != null and not in_blackout:
		cue_label.text = cue_text

	_update_hit_fx(delta)
	_update_note_visuals(song_time, chart)
	sync_stage(song_time, chart, world_view)


func _update_hit_fx(delta: float) -> void:
	if _hit_fx_left_timer > 0.0:
		_hit_fx_left_timer = maxf(0.0, _hit_fx_left_timer - delta)
	if _hit_fx_right_timer > 0.0:
		_hit_fx_right_timer = maxf(0.0, _hit_fx_right_timer - delta)
	if hit_fx_left != null:
		hit_fx_left.modulate.a = clampf(_hit_fx_left_timer / 0.22, 0.0, 1.0)
	if hit_fx_right != null:
		hit_fx_right.modulate.a = clampf(_hit_fx_right_timer / 0.22, 0.0, 1.0)


func _update_note_visuals(song_time: float, chart: Chart) -> void:
	if note_layer == null or chart == null:
		return
	var beat_sec := chart.get_beat_sec()
	var lead_sec := maxf(0.8, chart.timing.note_lead_time_sec)
	var center_x := 496.0
	var left_ring_x := 304.0
	var right_ring_x := 688.0
	var note_y := 724.0
	var tex_fwd := _load_tex(B2_DIR + "note.png")
	var tex_bwd := _load_tex(B2_DIR + "note_backward.png")

	var active_notes: Array[Dictionary] = []
	for item: Dictionary in chart.dropoff_nodes:
		var ntype := str(item.get("node_type", "dropoff"))
		if ntype not in ["forward", "backward"]:
			continue
		var nid := str(item.get("id", ""))
		if resolved_ids.has(nid):
			continue
		var target_t := float(item.get("target_beat", 0.0)) * beat_sec
		var dt := target_t - song_time
		if dt >= -0.25 and dt <= lead_sec:
			active_notes.append({"type": ntype, "dt": dt})

	while _note_pool.size() < active_notes.size():
		var nr := TextureRect.new()
		nr.size = Vector2(45.0, 60.0)
		nr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		nr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		nr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		note_layer.add_child(nr)
		_note_pool.append(nr)

	for i: int in range(_note_pool.size()):
		var nr := _note_pool[i]
		if i >= active_notes.size():
			nr.visible = false
			continue
		var info: Dictionary = active_notes[i]
		var progress := clampf(1.0 - float(info["dt"]) / lead_sec, 0.0, 1.15)
		var is_fwd := str(info["type"]) == "forward"
		nr.texture = tex_fwd if is_fwd else tex_bwd
		var target_x := right_ring_x if is_fwd else left_ring_x
		var x_pos := lerpf(center_x, target_x, progress) - 22.5
		nr.position = Vector2(x_pos, note_y)
		nr.modulate = Color("#8af2ff") if is_fwd else Color("#ffae68")
		nr.visible = true


func sync_stage(_song_time: float, chart: Chart, world_view: Node) -> void:
	if chart == null or world_view == null or not world_view.has_method("sync_monorail_state"):
		return
	var beat_sec := chart.get_beat_sec()
	var stations: Array[Dictionary] = []
	var auto_num := 1
	var last_seg := -1
	for item: Dictionary in chart.dropoff_nodes:
		var ntype := str(item.get("node_type", "dropoff"))
		var target_beat := float(item.get("target_beat", 0.0))
		var seg_idx := _segment_for_beat(target_beat)
		if seg_idx != last_seg:
			last_seg = seg_idx
			auto_num = 1
		if ntype != "dropoff":
			continue
		var pnum := int(item.get("platform_number", 0))
		if pnum <= 0:
			pnum = auto_num
		auto_num += 1
		if seg_idx != current_segment_index:
			continue
		var nid := str(item.get("id", ""))
		if resolved_ids.get(nid) == "skipped":
			continue
		var target_t := target_beat * beat_sec
		var side := -1 if str(item.get("direction", "left")) == "left" else 1
		var st_name := str(item.get("station", ""))
		var label_str := "#%d %s" % [pnum, st_name] if not st_name.is_empty() else "#%d" % pnum
		stations.append({
			"id": nid,
			"time_sec": target_t,
			"side": side,
			"light_on": bool(station_lights.get(nid, false)) or nid == active_station_id,
			"label": label_str,
		})
	world_view.call("sync_monorail_state", {
		"enabled": true,
		"stations": stations,
		"active_station_id": active_station_id,
		"station_lights": station_lights,
		"position": train_pos_sec,
		"position_is_time": true,
		"direction": train_direction,
		"velocity": float(train_direction),
	})

extends "res://scripts/psd_room_art.gd"

const Progress = preload("res://scripts/core/progress_store.gd")
const Story = preload("res://scripts/duty_room/story_dialogue_loader.gd")
const ShopOverlayScript = preload("res://scripts/duty_room/shop_overlay.gd")
const Backdrop = preload("res://scripts/duty_room/duty_room_backdrop.gd")
const StoryEditorOverlay = preload("res://scripts/menu/story_editor_overlay.gd")
const HomeTurnMinigameOverlayScript = preload("res://scripts/duty_room/home_turn_minigame_overlay.gd")
const AudioClockScript = preload("res://scripts/core/audio_clock.gd")
const Sfx = preload("res://scripts/core/scene_sfx.gd")
const ChartLoaderScript = preload("res://scripts/data/chart_loader.gd")
const DIALOGUE_FONT_PATH := "res://assets/fonts/KeinanMaruPopJP.ttf"
const DIALOGUE_FONT_FALLBACK_PATH := "res://assets/fonts/KeinanPop.ttf"
const SHOP_FONT_FALLBACK_PATH := "res://assets/fonts/SumrSans.ttf"
const V2_DIR := "res://assets/paint_v2/"
const MENU := "res://scenes/main_menu.tscn"
const DRIVE := "res://scenes/level1_main.tscn"
const BOARD_COLLAPSED_Y := -50.0
const BOARD_EXPANDED_Y := -12.0
const CORD_COLLAPSED_Y := 26.0
const CORD_EXPANDED_Y := 64.0
const AUTOSAVE_COIN_SIZE := Vector2(56.0, 56.0)
const AUTOSAVE_COIN_START_POS := Vector2(964.0, 638.0)
const AUTOSAVE_COIN_TARGET_POS := Vector2(832.0, 646.0)
const MONOLOGUE_BUBBLE_RECT := Rect2(207.0, 209.0, 246.0, 116.0)
const MONOLOGUE_TEXT_RECT := Rect2(225.0, 224.0, 210.0, 86.0)
const POSE_NAME_MAP := {
	"open_door": 20,
	"depart_back": 21,
	"normal": 22,
	"crossed": 23,
	"daily": 24,
	"stand": 25,
	"sleep": 26,
	"chin": 28,
	"reach_phone": 30,
	"on_phone": 31,
}

enum Phone { IDLE, RINGING, TALKING, DEPART }
var phone_state := Phone.IDLE
var selected_slot := 1
var active_episode := ""
var episodes: Dictionary
var monologues: Dictionary
var interaction_pools: Dictionary = {}
var progress: Dictionary
const RIG := "res://assets/rig/"
const FRAME := Vector2(66,53)
var carriage := Node2D.new()
var post_layer := Node2D.new()
var seat := Node2D.new()
var desk := Node2D.new()
var receiver := Node2D.new()
var wall: Sprite2D
var chair: Sprite2D
var papers: Sprite2D
var post: Sprite2D
var background: Sprite2D
var head_center := Vector2.ZERO

func _load_tex_fallback(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	var abs_p := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_p):
		var img := Image.load_from_file(abs_p)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null

func _part(parent:Node, id:String) -> Sprite2D:
	var node := Sprite2D.new()
	node.centered = false
	node.position = -FRAME
	node.texture = _load_tex_fallback(RIG+id+".png")
	parent.add_child(node)
	return node
var hint_page: Control
var settings: Control
var exit_page: Control
var shop_page: Control
var story_editor: Control
var home_minigame: Control
var _level3_base_pose := 0
var missing_level2_modal: Control
var level_board: Control
var tab_title_art: TextureRect
var pull_cord: Control
var slots: Control
var slots_dynamic: Control
var slots_open := false
var slots_tween: Tween
var tab: Button
var arrow: Button
var arrow_base_pos := Vector2(108, 294)
var arrow_target_rot := 0.0
var arrow_tween: Tween
var phone_cover: TextureRect
var handset: TextureRect
var handset_home: Vector2
var handset_dragging := false
var light_ambient_dodge: TextureRect
var light_ceiling_add: TextureRect
var light_desk_burn: TextureRect
var light_lamp_dodge: TextureRect
var light_side_dodge: TextureRect
var light_shafts_add: TextureRect
var light_base_alphas: Dictionary = {}
var _lamp_light_origin := Vector2.ZERO
var _shaft_light_origin := Vector2.ZERO
var _light_pulse_at := 0.0
var _light_pulse_duration := 0.0
var _light_rng := RandomNumberGenerator.new()
var cursor_id := ""
var left_pressed := false
var cursor_textures: Dictionary = {}
var monologue: Control
var monologue_bg: TextureRect
var monologue_frames: Array[Texture2D] = []
var monologue_text: Label
var monologue_timer: Timer
var _last_monologue_text := ""
var exit_idle_tex: TextureRect
var exit_dropdown: Control
var exit_btn: Button
var autosave_coin_layer: Control
var autosave_coin: TextureRect
var _autosave_coin_tween: Tween
var _autosave_listener: Callable
var _hanging_up_phone := false
var departing := false
var _pending_level3_result: Dictionary = {}
var _dialogue_records: Dictionary = {
	"first": {},
	"replay": {},
	"repeatable": {},
}
var _active_dialogue_kind: String = ""
var _pending_ring_after_dialogue := false
var _train_rng := RandomNumberGenerator.new()
var _train_in_burst := false
var _train_calm_timer := 1.6
var _train_jolts_left := 0
var _train_jolt_age := 0.0
var _train_jolt_duration := 0.22
var _train_jolt_amp := Vector2.ZERO
var _train_seat_lag := Vector2.ZERO
var _prev_mouse_pos := Vector2.ZERO
var _has_prev_mouse := false
var _pet_squash := 0.0
var _pet_squash_target := 0.0
var _pet_head_sfx_cooldown := 0.0
var _train_bgm: AudioStreamPlayer
var _level3_intro_bgm: AudioStreamPlayer
var _pose_base_y := 645.0
var _phone_ring_player: AudioStreamPlayer
var _phone_ring_wait := 0.0
var _phone_ring_rng := RandomNumberGenerator.new()
var _arrow_visible_key := ""
@onready var dialogue = $GalgameDialogueOverlay

func _phone(id:int) -> TextureRect:
	var piece := TextureRect.new()
	piece.texture = load(RIG+str(id)+".png")
	piece.position = Vector2(-42,150) if id==36 else Vector2(-56,136)
	piece.mouse_filter = MOUSE_FILTER_IGNORE
	receiver.add_child(piece)
	return piece

func _ready() -> void:
	apply_font()
	_train_rng.randomize()
	_phone_ring_rng.randomize()
	var story := Story.load_from_file()
	episodes = story.episodes
	monologues = story.monologues
	interaction_pools = story.interaction_pools if "interaction_pools" in story else {}
	progress = Progress.load_progress()
	var enter_level3_now := false
	if get_tree().has_meta("enter_level3_directly"):
		get_tree().remove_meta("enter_level3_directly")
		enter_level3_now = true
		selected_slot = 3
		progress["story_round"] = 3
		progress["unlocked"] = maxi(int(progress.get("unlocked", 1)), 3)
		progress["pending_return_home"] = false
		if not _is_preview_mode():
			Progress.save_progress(progress)
	else:
		selected_slot = clampi(int(progress.story_round), 1, 4)
	# 1. carriage (wall, seat, desk, character, papers, receiver/handset)
	add_child(carriage)
	move_child(carriage,0)
	wall = _part(carriage,"wall")
	carriage.add_child(seat)
	chair = _part(seat,"chair")
	carriage.add_child(desk)
	_part(desk,"desk")
	background = _part(carriage,"22")
	# Keep the drawing hand planted on the table while the shoulders follow the seat.
	papers = _part(carriage,"papers")
	carriage.add_child(receiver)
	handset = _phone(36)
	phone_cover = _phone(37)
	handset_home = handset.position
	handset.mouse_filter = MOUSE_FILTER_STOP
	handset.gui_input.connect(_drag_handset)
	# 2. ambient_layer
	var ambient_layer := Control.new()
	ambient_layer.name = "AmbientLighting"
	ambient_layer.size = SCREEN.size
	ambient_layer.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(ambient_layer)
	move_child(ambient_layer, dialogue.get_index())
	_setup_ambient_lighting(ambient_layer)
	# 3. room_controls (level_board, pull_cord, arrow, monologue — 位于商店后方)
	var room_controls := Control.new()
	room_controls.name = "RoomControls"
	room_controls.size = SCREEN.size
	room_controls.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(room_controls)
	move_child(room_controls, dialogue.get_index())
	# 单一关卡板（无重复底板）：收起时显示“选择关卡”字样，下拉后字样淡出、1234 与装饰浮现
	level_board = Control.new()
	level_board.name = "LevelBoard"
	level_board.position = Vector2(146, BOARD_COLLAPSED_Y)
	level_board.size = Vector2(320, 108)
	level_board.mouse_filter = MOUSE_FILTER_IGNORE
	room_controls.add_child(level_board)
	_add_v2_tex(level_board, "level_board_full", Rect2(0, 0, 320, 108))
	tab = hit(level_board, "选择关卡", Rect2(0, 50, 320, 58), _toggle_slots)
	_wire_soft_click(tab)
	_wire_hover_sound(tab)
	tab_title_art = art(level_board, "B55", Rect2(164, 64, 137, 30))
	slots = Control.new()
	slots.name = "LevelSlots"
	slots.position = Vector2.ZERO
	slots.modulate.a = 0.0
	slots.mouse_filter = MOUSE_FILTER_IGNORE
	level_board.add_child(slots)
	art(slots, "B53", Rect2(78, 57, 192, 32))
	slots_dynamic = Control.new()
	slots_dynamic.name = "LevelSlotsDynamic"
	slots_dynamic.position = Vector2.ZERO
	slots_dynamic.size = level_board.size
	slots_dynamic.mouse_filter = MOUSE_FILTER_IGNORE
	slots.add_child(slots_dynamic)
	_build_slots()
	slots.hide()
	# 拉绳位于选择关卡板的前一层级，遮挡板子并随板子同步下拉
	pull_cord = Control.new()
	pull_cord.name = "PullCord"
	pull_cord.position = Vector2(159, CORD_COLLAPSED_Y)
	pull_cord.size = Vector2(17, 225)
	pull_cord.mouse_filter = MOUSE_FILTER_IGNORE
	room_controls.add_child(pull_cord)
	art(pull_cord, "B56", Rect2(0, 0, 17, 225))
	var pull_cord_btn := hit(pull_cord, "拉绳", Rect2(-10, 18, 40, 210), _toggle_slots)
	_wire_soft_click(pull_cord_btn)
	_wire_hover_sound(pull_cord_btn)
	arrow = icon(room_controls,"arrow","接听 / 出门",Rect2(108,294,48,63),_advance_phone)
	arrow.pivot_offset = arrow.size * 0.5
	arrow.hide()
	monologue = Control.new()
	monologue.mouse_filter = MOUSE_FILTER_IGNORE
	room_controls.add_child(monologue)
	for i in range(1, 4):
		var mf := _load_v2_tex("mono_bubble_%d" % i)
		if mf != null:
			monologue_frames.append(mf)
	monologue_bg = art(monologue,"B66",MONOLOGUE_BUBBLE_RECT)
	if not monologue_frames.is_empty():
		monologue_bg.texture = monologue_frames[0]
	monologue_text = Label.new()
	monologue_text.position = MONOLOGUE_TEXT_RECT.position
	monologue_text.size = MONOLOGUE_TEXT_RECT.size
	monologue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	monologue_text.add_theme_font_size_override("font_size", 20)
	var dialogue_font := _load_dialogue_font()
	if dialogue_font != null:
		monologue_text.add_theme_font_override("font", dialogue_font)
	monologue_text.mouse_filter = MOUSE_FILTER_IGNORE
	monologue.add_child(monologue_text)
	monologue.hide()
	monologue_timer = Timer.new()
	monologue_timer.one_shot = true
	monologue_timer.timeout.connect(monologue.hide)
	add_child(monologue_timer)
	# 4. shop_page (位于选择关卡组件之前，仅次于右侧栏)
	shop_page = ShopOverlayScript.new()
	shop_page.hide()
	add_child(shop_page)
	move_child(shop_page, dialogue.get_index())
	shop_page.espresso_activated.connect(_on_espresso_activated)
	# 5. autosave_coin_layer (位于右侧大黑条之后，B1 硬币从黑条后方滚出到桌上再滚回)
	autosave_coin_layer = Control.new()
	autosave_coin_layer.name = "AutosaveCoinLayer"
	autosave_coin_layer.size = SCREEN.size
	autosave_coin_layer.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(autosave_coin_layer)
	move_child(autosave_coin_layer, dialogue.get_index())
	autosave_coin = _add_v2_tex(autosave_coin_layer, "b1_badge", Rect2(AUTOSAVE_COIN_START_POS, AUTOSAVE_COIN_SIZE))
	autosave_coin.pivot_offset = AUTOSAVE_COIN_SIZE * 0.5
	autosave_coin.hide()
	# 6. post_layer (右侧大黑条独立前景层，位于商店与自动存档硬币之上、右侧按钮之下)
	post_layer.name = "RightPostLayer"
	add_child(post_layer)
	move_child(post_layer, dialogue.get_index())
	post = _part(post_layer,"post")
	# 7. right_bar_controls (B85 边框与右侧栏交互按钮)
	var right_bar_controls := Control.new()
	right_bar_controls.name = "RightBarControls"
	right_bar_controls.size = SCREEN.size
	right_bar_controls.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(right_bar_controls)
	move_child(right_bar_controls, dialogue.get_index())
	var frame_border := paint(right_bar_controls,"B85")
	frame_border.mouse_filter = MOUSE_FILTER_IGNORE
	icon(right_bar_controls,"bulb","提示",Rect2(942,45,65,83),func():
		Sfx.play_popup(self)
		hint_page.show())
	icon(right_bar_controls,"shop","商店",Rect2(940,159,83,40),func():
		if shop_page.visible:
			if shop_page.has_method("close_animated"):
				shop_page.close_animated()
			elif shop_page.has_method("close_shop"):
				shop_page.close_shop()
			else:
				Sfx.play_hard_click(self)
				shop_page.hide()
		else:
			shop_page.show())
	icon(right_bar_controls,"phone","电话",Rect2(955,548,80,132),_ring.bind(true))
	exit_idle_tex = _add_v2_tex(right_bar_controls, "exit_idle", Rect2(977, 0, 63, 64))
	exit_dropdown = Control.new()
	exit_dropdown.name = "ExitOpenOverlay"
	exit_dropdown.mouse_filter = MOUSE_FILTER_IGNORE
	right_bar_controls.add_child(exit_dropdown)
	var exit_open_full := _load_v2_tex("exit_open")
	if exit_open_full != null:
		# 小门部分精准叠加到原三角形小门框与白色门把手位置（误差 < 1px）
		var door_atlas := AtlasTexture.new()
		door_atlas.atlas = exit_open_full
		door_atlas.region = Rect2(0, 27, 57, 70)
		var door_node := TextureRect.new()
		door_node.texture = door_atlas
		door_node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		door_node.stretch_mode = TextureRect.STRETCH_SCALE
		door_node.mouse_filter = MOUSE_FILTER_IGNORE
		door_node.position = Vector2(996, 1)
		door_node.size = Vector2(52, 63)
		exit_dropdown.add_child(door_node)
		# 箭头紧邻小门左侧指向门洞
		var arrow_atlas := AtlasTexture.new()
		arrow_atlas.atlas = exit_open_full
		arrow_atlas.region = Rect2(20, 0, 37, 27)
		var arrow_node := TextureRect.new()
		arrow_node.texture = arrow_atlas
		arrow_node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		arrow_node.stretch_mode = TextureRect.STRETCH_SCALE
		arrow_node.mouse_filter = MOUSE_FILTER_IGNORE
		arrow_node.position = Vector2(968, 12)
		arrow_node.size = Vector2(28, 21)
		exit_dropdown.add_child(arrow_node)
	exit_dropdown.hide()
	exit_btn = hit(right_bar_controls, "退出", Rect2(970, 0, 70, 64), func():
		if departing:
			return
		exit_dropdown.hide()
		exit_page.show()
		Sfx.play_popup(self))
	exit_btn.mouse_entered.connect(func():
		if departing or exit_page.visible:
			return
		exit_dropdown.show())
	exit_btn.mouse_exited.connect(func():
		exit_dropdown.hide())
	var settings_btn := hit(right_bar_controls, "设置", Rect2(982, 222, 52, 86), func():
		Sfx.play_page_turn(self)
		settings.show())
	var settings_sw := _add_v2_tex(settings_btn, "settings_switch", Rect2(8, 4, 39, 78))
	if settings_sw.texture == null:
		art(settings_btn, "settings", Rect2(0, 20, 52, 36))
	# 8. overlays (hint_page, settings, exit_page, dialogue, story_editor)
	hint_page = overlay()
	blend(paint(hint_page,"B87"),"hard")
	paint(hint_page,"B88")
	hit(hint_page,"关闭",Rect2(930,35,90,105),func():
		Sfx.play_hard_click(self)
		hint_page.hide())
	settings = settings_page()
	_wire_soft_clicks(settings)
	exit_page = _message("退出", "", true)
	missing_level2_modal = _build_missing_level2_modal()
	home_minigame = HomeTurnMinigameOverlayScript.new()
	add_child(home_minigame)
	home_minigame.visibility_changed.connect(func() -> void:
		# 第三关使用独立的 PSD 舞台，演出期间收起值班室原场景。
		carriage.visible = not home_minigame.visible
		ambient_layer.visible = not home_minigame.visible
		post_layer.visible = not home_minigame.visible
	)
	home_minigame.session_finished.connect(_on_home_minigame_finished)
	home_minigame.home_pose_requested.connect(_on_level3_home_pose_requested)
	_train_bgm = Sfx.play(self, "train_pass", true, 1.0, -14.0)
	home_minigame.visibility_changed.connect(_sync_train_bgm)
	move_child(dialogue, -1)
	dialogue.action_requested.connect(_dialogue_done)
	dialogue.node_changed.connect(_on_dialogue_node_changed)
	if _is_developer_mode():
		story_editor = StoryEditorOverlay.new()
		add_child(story_editor)
		story_editor.visibility_changed.connect(_on_story_editor_visibility_changed)
	_autosave_listener = Callable(self, "_play_autosave_coin")
	Progress.add_auto_save_listener(_autosave_listener)
	_cursor("cursor")
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
	shader_type canvas_item;
	uniform vec2 head;
	uniform float base_y;
	uniform float squash;
	uniform float breath;
	uniform float tilt;
	void fragment(){
		vec2 p = UV / TEXTURE_PIXEL_SIZE - vec2(66., 53.);
		float sy = 1.0 - 0.048 * squash;
		float sx = 1.0 + 0.022 * squash;
		vec2 anchor = vec2(head.x, base_y);
		vec2 ps = anchor + vec2((p.x - anchor.x) / sx, (p.y - anchor.y) / sy);
		vec2 q = ps - head;
		float w = 1. - smoothstep(35., 213., length(q * vec2(1., 0.84)));
		vec2 offset = w * (vec2(0., breath) + tilt * vec2(-q.y, q.x));
		float shoulder = (1. - smoothstep(0., 260., length(ps - head - vec2(32., 164.)))) * (1. - smoothstep(440., 556., ps.y));
		offset += vec2(0.38 * breath, -0.46 * breath) * shoulder;
		vec2 sample_uv = (ps - offset + vec2(66., 53.)) * TEXTURE_PIXEL_SIZE;
		if (sample_uv.x < 0.0 || sample_uv.x > 1.0 || sample_uv.y < 0.0 || sample_uv.y > 1.0) {
			COLOR = vec4(0.0);
		} else {
			COLOR = texture(TEXTURE, sample_uv);
		}
	}"""
	background.material = mat
	_pose(22)
	if shop_page.has_signal("backdrop_covered"):
		shop_page.connect("backdrop_covered", _daily_change_pose)
	else:
		shop_page.hidden.connect(_daily_change_pose)
	var blocker := overlay()
	blocker.show()
	if get_tree().has_meta("restart_day"):
		get_tree().remove_meta("restart_day")
		_daily()
	if get_tree().has_meta("from_title"):
		get_tree().remove_meta("from_title")
		if not Progress.is_espresso_used():
			_pose(26)
			await get_tree().create_timer(0.9).timeout
		_pose(22)
	if enter_level3_now:
		_daily()
		blocker.queue_free()
		if not _is_multi_loop() and episodes.has("level3_opening"):
			await _start_level3_intro_music()
			_pending_ring_after_dialogue = true
			_open("level3_opening", false, "replay" if _is_replay_slot(3) else "first")
		else:
			_ring()
		return
	if progress["pending_return_home"]:
		if selected_slot == 4 and str(progress.get("last_level", "")).find("level_4") >= 0:
			# 从第 4 关返回主页时保持在第四关出发前状态
			_pose(22)
			if not _is_preview_mode():
				Progress.consume_return_home()
				progress = Progress.load_progress()
		else:
			# 禁止在关卡结束后播放 21.png 出门背影图，仅播开门进屋与站立过渡
			for frame in [20, 25]:
				_pose(frame)
				await get_tree().create_timer(0.78).timeout
			_daily()
			if _is_multi_loop():
				if not _is_preview_mode():
					Progress.consume_return_home()
					progress = Progress.load_progress()
			else:
				_open("return_home_round2", false, "replay" if _is_replay_slot(selected_slot) else "first")
	elif not progress["opening_seen"]:
		if _is_multi_loop():
			if not _is_preview_mode():
				Progress.mark_opening_seen()
				progress = Progress.load_progress()
		else:
			_open("opening", false, "first")
	blocker.queue_free()

var silhouette: Image
var hand := false
var press_time := 0
var head: Rect2

var current_pose_frame: int = 22

func _pose(frame:int):
	if frame == 21 and not departing:
		frame = 22
	# Older dialogue can request the unfinished chin pose by name or frame number.
	if frame == 28 or (frame == 26 and Progress.is_espresso_used()):
		frame = 22
	current_pose_frame = frame
	var mask := _load_tex_fallback(PAINT+"hit%d.png"%frame)
	silhouette = mask.get_image() if mask != null else null
	chair.texture = _load_tex_fallback(RIG+("linked" if frame==23 else "chair")+".png")
	wall.texture = _load_tex_fallback(RIG+("door" if frame==20 else "wall")+".png")
	if frame == 26:
		head = Rect2(362, 302, 374, 251)
	elif frame == 30:
		head = Rect2(310, 125, 310, 270)
	elif frame == 31:
		head = Rect2(475, 68, 330, 290)
	else:
		head = Rect2(437, 44, 365, 340)
	head_center = head.get_center()
	var layer_key := "B%d" % frame
	if LAYERS.has(layer_key):
		var box: Array = LAYERS[layer_key]
		_pose_base_y = float(box[1]) + float(box[3])
	else:
		_pose_base_y = 645.0
	background.material.set_shader_parameter("head", head_center)
	background.material.set_shader_parameter("base_y", _pose_base_y)
	background.texture = _load_tex_fallback(RIG+str(frame)+".png")

func _daily_candidates() -> Array[int]:
	if Progress.is_espresso_used():
		return [22, 23, 24]
	return [22, 23, 24, 26]

func _daily():
	var candidates := _daily_candidates()
	_pose(candidates.pick_random())

func _daily_change_pose() -> void:
	var candidates := _daily_candidates()
	var filtered: Array[int] = []
	for frame: int in candidates:
		if frame != current_pose_frame:
			filtered.append(frame)
	if not filtered.is_empty():
		_pose(filtered.pick_random())
	else:
		_pose(candidates.pick_random())

func _play_autosave_coin() -> void:
	if autosave_coin == null or not is_inside_tree():
		return
	if _autosave_coin_tween != null and _autosave_coin_tween.is_valid():
		_autosave_coin_tween.kill()
	autosave_coin.show()
	autosave_coin.position = AUTOSAVE_COIN_START_POS
	autosave_coin.rotation = 0.0
	autosave_coin.scale = Vector2(0.84, 0.84)
	_autosave_coin_tween = create_tween()
	_autosave_coin_tween.set_parallel(true)
	_autosave_coin_tween.tween_property(autosave_coin, "position", AUTOSAVE_COIN_TARGET_POS, 0.58).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_autosave_coin_tween.tween_property(autosave_coin, "rotation", -TAU * 1.15, 0.58).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_autosave_coin_tween.tween_property(autosave_coin, "scale", Vector2(1.06, 1.06), 0.58).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_autosave_coin_tween.chain().tween_interval(0.55)
	_autosave_coin_tween.chain().set_parallel(true)
	_autosave_coin_tween.tween_property(autosave_coin, "position", AUTOSAVE_COIN_START_POS, 0.54).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_autosave_coin_tween.tween_property(autosave_coin, "rotation", 0.0, 0.54).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_autosave_coin_tween.tween_property(autosave_coin, "scale", Vector2(0.84, 0.84), 0.54).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_autosave_coin_tween.chain().tween_callback(func() -> void:
		if autosave_coin != null:
			autosave_coin.hide()
	)

func _on_espresso_activated() -> void:
	progress = Progress.load_progress()
	if current_pose_frame == 26:
		_pose(22)

func _load_dialogue_font() -> Font:
	var primary: Font = load(DIALOGUE_FONT_PATH) as Font if ResourceLoader.exists(DIALOGUE_FONT_PATH) else null
	if primary == null:
		return null
	var fbs: Array[Font] = []
	if ResourceLoader.exists(DIALOGUE_FONT_FALLBACK_PATH):
		var fb1 := load(DIALOGUE_FONT_FALLBACK_PATH) as Font
		if fb1 != null:
			fbs.append(fb1)
	if ResourceLoader.exists(SHOP_FONT_FALLBACK_PATH):
		var fb2 := load(SHOP_FONT_FALLBACK_PATH) as Font
		if fb2 != null:
			fbs.append(fb2)
	if primary is FontFile and not fbs.is_empty():
		var font_copy := (primary as FontFile).duplicate() as FontFile
		font_copy.fallbacks = fbs
		return font_copy
	return primary

func _over(pos:Vector2) -> bool:
	if not silhouette or not SCREEN.has_point(pos) or departing: return false
	if shop_page.visible or settings.visible or hint_page.visible or exit_page.visible: return false
	if (home_minigame != null and home_minigame.visible) or (missing_level2_modal != null and missing_level2_modal.visible):
		return false
	var local := background.to_local(pos)-FRAME
	return SCREEN.has_point(local) and silhouette.get_pixelv(Vector2i(local)).a>0.4

func _is_developer_mode() -> bool:
	return OS.has_feature("editor") or OS.has_feature("authoring") or Progress.is_chart_editor_unlocked()

func _on_story_editor_visibility_changed() -> void:
	if story_editor == null:
		return
	if story_editor.visible:
		_wire_soft_clicks(story_editor)
	else:
		var reloaded := Story.load_from_file()
		if reloaded.errors.is_empty():
			episodes = reloaded.episodes
			monologues = reloaded.monologues
			interaction_pools = reloaded.interaction_pools if "interaction_pools" in reloaded else {}

func _unhandled_input(event: InputEvent) -> void:
	if home_minigame != null and home_minigame.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		for page: Control in [exit_page, settings, hint_page, missing_level2_modal]:
			if is_instance_valid(page) and page.visible:
				Sfx.play_hard_click(self)
				page.hide()
				get_viewport().set_input_as_handled()
				return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			_play_blank_click_sound(mouse.position)
	if not _is_developer_mode() or departing or story_editor == null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2:
		if story_editor.visible:
			story_editor.close_editor()
		else:
			story_editor.open_editor()
		get_viewport().set_input_as_handled()

func _input(event:InputEvent):
	if story_editor != null and story_editor.visible:
		return
	if (home_minigame != null and home_minigame.visible) or (missing_level2_modal != null and missing_level2_modal.visible):
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		left_pressed = event.pressed
		if event.pressed:
			press_time = Time.get_ticks_msec() if _over(event.position) else 0
		elif press_time>0:
			if Time.get_ticks_msec()-press_time<240 and _over(event.position): _think()
			press_time=0
		hand = _over(event.position)
		_refresh_cursor()

func _start_train_jolt() -> void:
	_train_jolt_age = 0.0
	_train_jolt_duration = _train_rng.randf_range(0.17, 0.27)
	var lat_sign := -1.0 if _train_rng.randf() < 0.5 else 1.0
	_train_jolt_amp = Vector2(
		lat_sign * _train_rng.randf_range(0.85, 1.65),
		_train_rng.randf_range(1.75, 3.05)
	)

func _sample_train_sway(delta: float, t: float) -> Vector2:
	# 轻微高频轨道微震 + 极缓基础漂移
	var micro := Vector2(
		0.22 * sin(t * 23.0) + 0.14 * sin(t * 37.5),
		0.28 * sin(t * 29.0) + 0.16 * sin(t * 43.0)
	)
	var drift := Vector2(0.20 * sin(t * 1.35), 0.12 * sin(t * 1.95))
	var pulse := Vector2.ZERO
	if _train_in_burst:
		_train_jolt_age += delta
		var u := clampf(_train_jolt_age / maxf(_train_jolt_duration, 0.05), 0.0, 1.0)
		var env := sin(u * PI) * exp(-2.2 * u) * 2.1 - 0.26 * sin(u * TAU) * exp(-3.4 * u)
		pulse = _train_jolt_amp * env
		micro *= 1.45
		if _train_jolt_age >= _train_jolt_duration:
			_train_jolts_left -= 1
			if _train_jolts_left > 0:
				_start_train_jolt()
			else:
				_train_in_burst = false
				_train_calm_timer = _train_rng.randf_range(1.8, 4.4)
	else:
		_train_calm_timer -= delta
		if _train_calm_timer <= 0.0:
			_train_in_burst = true
			_train_jolts_left = _train_rng.randi_range(2, 5)
			_start_train_jolt()
	return drift + micro + pulse

var room_clock := 0.0
func _process(delta:float):
	room_clock += delta
	var t := room_clock
	var sway := _sample_train_sway(delta, t)
	carriage.position = sway * 0.85
	wall.position = -FRAME - sway * 0.45
	_train_seat_lag = _train_seat_lag.lerp(sway * Vector2(0.58, 0.48), 1.0 - exp(-11.0 * delta))
	seat.position = _train_seat_lag
	desk.position = sway * 0.55
	papers.position = -FRAME + desk.position + Vector2(0.18 * sin(t * 19.0), 0.12 * sin(t * 27.0))
	post.position = -FRAME + sway * 1.15
	receiver.position = desk.position + sway * 0.65
	if handset.visible and not handset_dragging:
		handset.position = handset_home + sway * Vector2(0.32, 0.28)
	background.position = -FRAME + seat.position.lerp(desk.position, 0.4)
	background.material.set_shader_parameter("breath", 1.55 * sin(t * 1.85) + 0.18 * sway.y)
	background.material.set_shader_parameter("tilt", 0.008 * sin(1.85 * t - 0.55) + 0.0018 * sway.x)
	_update_ambient_lighting(t)
	var pos := get_local_mouse_position()
	var dy := (pos.y - _prev_mouse_pos.y) if _has_prev_mouse else 0.0
	_prev_mouse_pos = pos
	_has_prev_mouse = true
	var hovered := _over(pos)
	var pressed_now := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if hovered != hand or pressed_now != left_pressed:
		hand = hovered
		left_pressed = pressed_now
		_refresh_cursor()
	# 摸头变形：仅在头上半部分区域向下移动/压动时，整体贴图以底部为轴轻微下压
	if _pet_head_sfx_cooldown > 0.0:
		_pet_head_sfx_cooldown = maxf(0.0, _pet_head_sfx_cooldown - delta)
	_update_phone_ring_sound(delta)
	var head_top := Rect2(head.position, Vector2(head.size.x, head.size.y * 0.55))
	var in_head_top := hovered and head_top.has_point(pos)
	if in_head_top:
		if dy > 0.25:
			_pet_squash_target = clampf(_pet_squash_target + dy * 0.018, 0.0, 1.0)
			if _pet_head_sfx_cooldown <= 0.0:
				_play_pet_head_sound()
				_pet_head_sfx_cooldown = 0.48
		elif pressed_now:
			_pet_squash_target = maxf(_pet_squash_target, 0.48)
		else:
			_pet_squash_target = move_toward(_pet_squash_target, 0.0, delta * 2.4)
	else:
		_pet_squash_target = 0.0
	var squash_rate := 16.0 if _pet_squash_target > _pet_squash else 7.5
	_pet_squash = lerpf(_pet_squash, _pet_squash_target, 1.0 - exp(-squash_rate * delta))
	if _pet_squash < 0.001 and _pet_squash_target == 0.0:
		_pet_squash = 0.0
	background.material.set_shader_parameter("squash", _pet_squash)
	if arrow != null and arrow.visible:
		var bob_dir := Vector2(-1.0, 0.0).rotated(arrow.rotation)
		arrow.position = arrow_base_pos + bob_dir * (sin(t * 4.6) * 5.0)
	if monologue != null and monologue.visible and monologue_bg != null and monologue_frames.size() == 3:
		monologue_bg.texture = monologue_frames[int(room_clock / 0.28) % 3]

func _refresh_cursor() -> void:
	var target := "touch" if hand else ("click" if left_pressed else "cursor")
	if target != cursor_id:
		_cursor(target)

func _cursor(id:String):
	var tex: Texture2D = cursor_textures.get(id)
	if tex == null:
		var path := PAINT + id + "Pointer.png"
		if ResourceLoader.exists(path):
			tex = load(path) as Texture2D
		else:
			var abs_p := ProjectSettings.globalize_path(path)
			if FileAccess.file_exists(abs_p):
				var img := Image.load_from_file(abs_p)
				if img != null and not img.is_empty():
					tex = ImageTexture.create_from_image(img)
		if tex != null:
			cursor_textures[id] = tex
	if tex == null:
		return
	cursor_id = id
	var hotspot := Vector2(5, 20) if id == "touch" else (Vector2(15, 7) if id == "click" else Vector2.ZERO)
	Input.set_custom_mouse_cursor(tex, Input.CURSOR_ARROW, hotspot)

func _add_additive_light(parent: Control, id: String, tint: Color, alpha: float) -> TextureRect:
	var node := paint(parent, id)
	node.mouse_filter = MOUSE_FILTER_IGNORE
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	node.material = mat
	node.modulate = Color(tint.r, tint.g, tint.b, alpha)
	return node

func _setup_ambient_lighting(parent: Control) -> void:
	var slot := clampi(selected_slot, 1, 4)
	var ambient_tint := Color(1.0, 0.98, 0.94)
	var ambient_scale := 1.0
	var lamp_scale := 1.0
	var shaft_scale := 1.0
	match slot:
		2:
			ambient_tint = Color(1.04, 0.99, 0.90)
			ambient_scale = 1.08
			lamp_scale = 0.96
			shaft_scale = 1.14
		3:
			ambient_tint = Color(0.92, 0.95, 1.04)
			ambient_scale = 0.90
			lamp_scale = 1.02
			shaft_scale = 0.84
		4:
			ambient_tint = Color(1.05, 0.90, 0.80)
			ambient_scale = 0.86
			lamp_scale = 1.12
			shaft_scale = 0.78
	light_desk_burn = paint(parent, "B17")
	light_desk_burn.mouse_filter = MOUSE_FILTER_IGNORE
	blend(light_desk_burn, "burn")
	light_desk_burn.modulate = Color(1.0, 1.0, 1.0, 55.0 / 255.0)
	light_ambient_dodge = paint(parent, "B9")
	light_ambient_dodge.mouse_filter = MOUSE_FILTER_IGNORE
	blend(light_ambient_dodge, "dodge")
	var b9_a := (181.0 / 255.0) * 0.58 * ambient_scale
	light_ambient_dodge.modulate = Color(ambient_tint.r, ambient_tint.g, ambient_tint.b, b9_a)
	light_lamp_dodge = paint(parent, "B35")
	light_lamp_dodge.mouse_filter = MOUSE_FILTER_IGNORE
	blend(light_lamp_dodge, "dodge")
	var b35_a := (160.0 / 255.0) * 0.78 * lamp_scale
	light_lamp_dodge.modulate = Color(ambient_tint.r, ambient_tint.g, ambient_tint.b, b35_a)
	light_side_dodge = paint(parent, "B38")
	light_side_dodge.mouse_filter = MOUSE_FILTER_IGNORE
	blend(light_side_dodge, "dodge")
	var b38_a := (202.0 / 255.0) * 0.88 * ambient_scale
	light_side_dodge.modulate = Color(ambient_tint.r, ambient_tint.g, ambient_tint.b, b38_a)
	var b10_a := (97.0 / 255.0) * 0.62 * ambient_scale
	light_ceiling_add = _add_additive_light(parent, "B10", ambient_tint, b10_a)
	var b40_a := (93.0 / 255.0) * 0.48 * shaft_scale
	light_shafts_add = _add_additive_light(parent, "B40", ambient_tint, b40_a)
	# PSD 1010 layers 032 (color dodge) and 037 (screen) map to B35 and B40.
	_lamp_light_origin = light_lamp_dodge.position
	_shaft_light_origin = light_shafts_add.position
	_schedule_light_pulse(room_clock)
	light_base_alphas = {
		"B9": b9_a,
		"B10": b10_a,
		"B35": b35_a,
		"B38": b38_a,
		"B40": b40_a,
	}

func _schedule_light_pulse(t: float) -> void:
	_light_pulse_at = t + _light_rng.randf_range(8.0, 20.0)
	_light_pulse_duration = _light_rng.randf_range(3.2, 4.8)


func _update_ambient_lighting(t: float) -> void:
	var pulse_age := t - _light_pulse_at
	if pulse_age >= _light_pulse_duration:
		_schedule_light_pulse(t)
		pulse_age = t - _light_pulse_at
	var phase := clampf(pulse_age / _light_pulse_duration, 0.0, 1.0)
	var envelope := pow(sin(phase * PI), 2.0)
	var drift := Vector2(1.4 * sin(t * 0.23), 0.85 * sin(t * 0.31))
	if light_ambient_dodge != null:
		light_ambient_dodge.modulate.a = float(light_base_alphas.get("B9", 0.41)) * (1.0 + 0.05 * sin(t * 0.78))
	if light_lamp_dodge != null:
		light_lamp_dodge.position = _lamp_light_origin + drift
		light_lamp_dodge.modulate.a = float(light_base_alphas["B35"]) * (1.0 + 0.55 * envelope * sin(pulse_age * 1.45))
	if light_side_dodge != null:
		light_side_dodge.modulate.a = float(light_base_alphas.get("B38", 0.70)) * (1.0 + 0.06 * sin(t * 1.05 + 2.1))
	if light_ceiling_add != null:
		light_ceiling_add.modulate.a = float(light_base_alphas.get("B10", 0.24)) * (1.0 + 0.05 * sin(t * 0.62 + 1.4))
	if light_shafts_add != null:
		light_shafts_add.position = _shaft_light_origin + drift * 0.65
		light_shafts_add.modulate.a = float(light_base_alphas["B40"]) * (1.0 + 0.65 * envelope * sin(pulse_age * 1.45 + 1.1))

func _load_v2_tex(filename: String) -> Texture2D:
	var path := V2_DIR + filename + ".png"
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	var abs_p := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_p):
		var img := Image.load_from_file(abs_p)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func _add_v2_tex(parent: Control, filename: String, bounds: Rect2) -> TextureRect:
	var node := TextureRect.new()
	node.texture = _load_v2_tex(filename)
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_SCALE
	node.mouse_filter = MOUSE_FILTER_IGNORE
	node.position = bounds.position
	node.size = bounds.size
	parent.add_child(node)
	return node


func _message(title: String, text: String, exits := false) -> Control:
	var page := overlay()
	if not exits:
		var missing := ColorRect.new()
		missing.position = Vector2(415,0)
		missing.size = Vector2(530,720)
		page.add_child(missing)
		var close := hit(page,"没画完（商店）  关闭",Rect2(445,320,460,65), _close_missing_page.bind(page), true)
		close.add_theme_color_override("font_color",Color.RED)
		return page
	var dim := ColorRect.new()
	dim.size = SCREEN.size
	dim.color = Color(0.0, 0.0, 0.0, 0.45)
	page.add_child(dim)
	var glow := _add_v2_tex(page, "confirm_glow", Rect2(386, 265, 268, 190))
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add_mat
	glow.modulate = Color(0.86, 0.94, 1.0, 0.28)
	_add_v2_tex(page, "confirm_bg", Rect2(427, 300, 186, 119))
	_add_v2_tex(page, "confirm_options", Rect2(459, 366, 122, 33))
	if not text.is_empty():
		var lbl := Label.new()
		lbl.text = text
		lbl.position = Vector2(320, 260)
		lbl.size = Vector2(400, 32)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_color", Color("#f6f0de"))
		lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
		lbl.add_theme_constant_override("shadow_offset_x", 1)
		lbl.add_theme_constant_override("shadow_offset_y", 1)
		lbl.mouse_filter = MOUSE_FILTER_IGNORE
		page.add_child(lbl)
	hit(page,"是",Rect2(445,358,74,42),func() -> void:
		fade_to(MENU))
	hit(page,"否",Rect2(521,358,74,42),func() -> void:
		Sfx.play_hard_click(self)
		page.hide())
	return page

func _build_slots() -> void:
	var target_parent: Control = slots_dynamic if slots_dynamic != null else slots
	for child: Node in target_parent.get_children():
		target_parent.remove_child(child)
		child.queue_free()
	var unlocked_icons := _load_v2_tex("level_full_2")
	var locked_icons := _load_v2_tex("level_full_3")
	# Transparent gutters in the PSD badge strips preserve each badge's original offset.
	var cuts := [0, 66, 137, 205, 267]
	var slot_w := 267.0 / 4.0
	var unlocked_count := clampi(int(progress.unlocked), 1, 4)
	for n in range(4):
		var unlocked := n < unlocked_count
		var strip := unlocked_icons if unlocked else locked_icons
		if strip != null:
			var atlas := AtlasTexture.new()
			atlas.atlas = strip
			atlas.region = Rect2(cuts[n], 0, cuts[n + 1] - cuts[n], 71)
			atlas.filter_clip = true
			var badge := TextureRect.new()
			badge.texture = atlas
			badge.position = Vector2(33.0 + cuts[n], 24.0)
			badge.mouse_filter = MOUSE_FILTER_IGNORE
			if unlocked and n + 1 == selected_slot:
				badge.modulate = Color(1.38, 1.32, 1.16)
			target_parent.add_child(badge)
		if unlocked:
			var slot_btn := hit(target_parent, "第%d天" % (n + 1), Rect2(33.0 + n * slot_w, 22.0, slot_w, 74.0), _select_slot.bind(n + 1))
			_wire_soft_click(slot_btn)
			_wire_hover_sound(slot_btn)

func _rebuild_slots() -> void:
	_build_slots()

func _select_slot(slot: int) -> void:
	if slot > int(progress.unlocked): return
	# Keep the selection cue alive through the room reload.
	Sfx.play(get_tree().root, "start", false, 1.0, -6.0)
	progress.story_round = slot
	progress.opening_seen = false
	progress.pending_return_home = false
	if Progress.save_progress(progress)==OK:
		get_tree().set_meta("restart_day",true)
		get_tree().reload_current_scene()

func _is_point_in_active_dialogue_box(pos: Vector2) -> bool:
	if monologue != null and monologue.visible and monologue_bg != null:
		var mono_rect := Rect2(monologue.position + monologue_bg.position, monologue_bg.size)
		if mono_rect.has_point(pos):
			return true
	if dialogue != null and dialogue.visible:
		if dialogue.has_method("get_active_dialogue_rect"):
			var dlg_rect: Rect2 = dialogue.get_active_dialogue_rect()
			if dlg_rect.size.x > 0.0 and dlg_rect.has_point(pos):
				return true
		else:
			return true
	return false

func _toggle_slots() -> void:
	if _is_point_in_active_dialogue_box(get_local_mouse_position()):
		return
	slots_open = not slots_open
	if slots_tween != null and slots_tween.is_valid():
		slots_tween.kill()
	slots_tween = create_tween().set_parallel(true)
	if slots_open:
		slots.show()
		slots.modulate.a = 0.0
		slots_tween.tween_property(level_board, "position:y", BOARD_EXPANDED_Y, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		slots_tween.tween_property(pull_cord, "position:y", CORD_EXPANDED_Y, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		slots_tween.tween_property(tab_title_art, "modulate:a", 0.0, 0.16).set_trans(Tween.TRANS_SINE)
		slots_tween.tween_property(slots, "modulate:a", 1.0, 0.24).set_delay(0.08).set_trans(Tween.TRANS_SINE)
		slots_tween.chain().tween_callback(func() -> void:
			tab_title_art.hide()
		)
	else:
		tab_title_art.show()
		tab_title_art.modulate.a = 0.0
		slots_tween.tween_property(slots, "modulate:a", 0.0, 0.16).set_trans(Tween.TRANS_SINE)
		slots_tween.tween_property(level_board, "position:y", BOARD_COLLAPSED_Y, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		slots_tween.tween_property(pull_cord, "position:y", CORD_COLLAPSED_Y, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		slots_tween.tween_property(tab_title_art, "modulate:a", 1.0, 0.20).set_delay(0.08).set_trans(Tween.TRANS_SINE)
		slots_tween.chain().tween_callback(func() -> void:
			slots.hide()
		)

func set_arrow_target(target_key: String, smooth: bool = true) -> void:
	if arrow == null:
		return
	var cleaned := target_key.strip_edges().to_lower()
	if cleaned.is_empty() or cleaned == "none":
		if arrow_tween != null and arrow_tween.is_valid():
			arrow_tween.kill()
		_arrow_visible_key = ""
		arrow.hide()
		return
	var info: Dictionary = Backdrop.get_arrow_target_transform(cleaned)
	if info.is_empty():
		return
	if not arrow.visible or cleaned != _arrow_visible_key:
		_play_result_popup()
	_arrow_visible_key = cleaned
	var target_pos: Vector2 = info["pos"]
	var target_rot: float = float(info["rot"])
	if arrow_tween != null and arrow_tween.is_valid():
		arrow_tween.kill()
	if not arrow.visible or not smooth:
		arrow_base_pos = target_pos
		arrow_target_rot = target_rot
		arrow.position = target_pos
		arrow.rotation = target_rot
		arrow.modulate.a = 0.0
		arrow.show()
		arrow_tween = create_tween()
		arrow_tween.tween_property(arrow, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_SINE)
	else:
		arrow_target_rot = target_rot
		arrow_tween = create_tween().set_parallel(true)
		arrow_tween.tween_property(arrow, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_SINE)
		arrow_tween.tween_property(self, "arrow_base_pos", target_pos, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		arrow_tween.tween_property(arrow, "rotation", target_rot, 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _apply_story_pose(pose_spec: Variant) -> void:
	if pose_spec == null:
		return
	var key := str(pose_spec).strip_edges().to_lower()
	if key.is_empty():
		return
	if POSE_NAME_MAP.has(key):
		_pose(int(POSE_NAME_MAP[key]))
	elif key.is_valid_int():
		_pose(int(key))

func _on_dialogue_node_changed(node: Dictionary) -> void:
	if node.has("pose"):
		_apply_story_pose(node.get("pose"))
	if node.has("pointer_target"):
		set_arrow_target(str(node.get("pointer_target", "")), true)
	elif node.has("cursor_target"):
		set_arrow_target(str(node.get("cursor_target", "")), true)

func _is_multi_loop() -> bool:
	return int(progress.get("loop_count", 0)) > 0

func _is_preview_mode() -> bool:
	return get_tree().has_meta("preview_mode") or get_tree().has_meta("chart_preview")

func _is_replay_slot(slot: int) -> bool:
	if _is_multi_loop():
		return true
	return slot < int(progress.get("unlocked", 1))

func _record_dialogue_event(kind: String, key: String) -> void:
	if not _dialogue_records.has(kind):
		_dialogue_records[kind] = {}
	var bucket: Dictionary = _dialogue_records[kind]
	bucket[key] = int(bucket.get(key, 0)) + 1

func _has_level2_chart() -> bool:
	var loaded := ChartLoaderScript.load_slot(2, true)
	return loaded.ok and loaded.data != null

func _build_missing_level2_modal() -> Control:
	var page := overlay()
	var dim := ColorRect.new()
	dim.size = SCREEN.size
	dim.color = Color(0.0, 0.0, 0.0, 0.56)
	dim.mouse_filter = MOUSE_FILTER_STOP
	page.add_child(dim)

	var panel := Panel.new()
	panel.position = Vector2(270, 224)
	panel.size = Vector2(500, 272)
	panel.mouse_filter = MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.14, 0.15, 0.96)
	sb.border_color = Color("#e6b667")
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	page.add_child(panel)

	var title := Label.new()
	title.text = "第 2 关谱面尚未就绪"
	title.position = Vector2(24, 22)
	title.size = Vector2(452, 36)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 23)
	title.add_theme_color_override("font_color", Color("#f3c76b"))
	panel.add_child(title)

	var body := Label.new()
	body.text = "未能读取第 2 关谱面（标准路径：%s）。\n为避免误播第 1 关，已拦截直接发车。\n开发/制谱模式下可按 F2 打开剧情编辑器，或点击下方进入第 2 槽空白制谱。" % ChartLoaderScript.slot_path(2)
	body.position = Vector2(28, 68)
	body.size = Vector2(444, 118)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	body.add_theme_font_size_override("font_size", 16)
	body.add_theme_color_override("font_color", Color("#f5eddb"))
	panel.add_child(body)

	var back_btn := _make_modal_button(panel, "返回值班室", Rect2(44, 204, 186, 44), Color("#233235"), Color("#8ba4a2"))
	back_btn.pressed.connect(func() -> void:
		Sfx.play_hard_click(self)
		page.hide()
		phone_state = Phone.IDLE
	)

	var edit_btn := _make_modal_button(panel, "进入第 2 槽空白 / 制谱", Rect2(246, 204, 210, 44), Color("#374f42"), Color("#8de2be"))
	edit_btn.pressed.connect(func() -> void:
		page.hide()
		if departing:
			return
		departing = true
		overlay().show()
		get_tree().set_meta("shift_slot", 2)
		get_tree().set_meta("allow_empty_slot_chart", true)
		Input.set_custom_mouse_cursor(null)
		fade_to(DRIVE)
	)
	return page

func _make_modal_button(parent: Control, caption: String, bounds: Rect2, fill: Color, border: Color) -> Button:
	var btn := Button.new()
	btn.text = caption
	btn.position = bounds.position
	btn.size = bounds.size
	btn.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 16)
	btn.add_theme_color_override("font_color", Color("#f5eddb"))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	btn.add_theme_stylebox_override("normal", sb)
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = fill.lightened(0.14)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("focus", sb_h)
	_wire_soft_click(btn)
	parent.add_child(btn)
	return btn

func _ring(play_click := false) -> void:
	if phone_state != Phone.IDLE or dialogue.visible or departing:
		return
	if (home_minigame != null and home_minigame.visible) or (missing_level2_modal != null and missing_level2_modal.visible):
		return
	if play_click:
		Sfx.play_hard_click(self)
	phone_state = Phone.RINGING
	_start_phone_ring_sound()
	set_arrow_target("phone", false)
	_record_dialogue_event("repeatable", "ring_slot_%d" % selected_slot)

func _build_fallback_phone_episode(slot: int) -> Dictionary:
	var call_text := "今天的第一辆车要发车了。"
	var reply_text := "好的，我现在会到。"
	match slot:
		2:
			call_text = "第二班车准备发车了，请前往驾驶室。"
			reply_text = "好的，我这就过去。"
		3:
			call_text = "第三班次改在值班室同步调度，请留在原地配合节奏。"
			reply_text = "明白，我在值班室待命。"
		4:
			call_text = "今天的最后一班车要发车了。"
			reply_text = "……好的，我现在出发。"
	return {
		"start_node": "connection",
		"default_end_action": "start_level",
		"nodes": {
			"connection": {
				"speaker": "电话",
				"text": call_text,
				"mood": "alert",
				"pose": "on_phone",
				"next": "reply",
			},
			"reply": {
				"speaker": "",
				"text": reply_text,
				"mood": "neutral",
				"pose": "on_phone",
				"action": "start_level",
			},
		},
	}

func _open_phone_dialogue_for_slot(slot: int) -> void:
	var base_key := "level%d_intro" % clampi(slot, 1, 4)
	var replay := _is_replay_slot(slot)
	var kind := "replay" if replay else "first"
	if replay and episodes.has(base_key + "_replay"):
		_open(base_key + "_replay", true, kind)
		return
	if episodes.has(base_key):
		_open(base_key, true, kind)
		return
	if slot == 1 and episodes.has("level1_intro"):
		_open("level1_intro", true, kind)
		return
	_open_custom(base_key, _build_fallback_phone_episode(slot), true, kind)

func _advance_phone() -> void:
	if phone_state == Phone.RINGING:
		Sfx.play_hard_click(self)
		phone_state = Phone.TALKING
		_stop_phone_ring_sound()
		handset_dragging = false
		set_arrow_target("none", false)
		# 先伸手拿电话（30），再切换接电话立绘（31）
		_pose(30)
		await get_tree().create_timer(0.32).timeout
		if not is_inside_tree():
			return
		handset.visible = false
		_pose(31)
		if _is_multi_loop():
			_finish_phone_call("start_level", true)
		else:
			if selected_slot == 3:
				await _start_level3_intro_music()
			_open_phone_dialogue_for_slot(selected_slot)
	elif phone_state == Phone.DEPART and not departing:
		_play_result_popup()
		departing = true
		overlay().show()
		set_arrow_target("none", false)
		_pose(25)
		await get_tree().create_timer(0.55).timeout
		if not is_inside_tree():
			return
		_pose(21)
		await get_tree().create_timer(0.75).timeout
		if not is_inside_tree():
			return
		get_tree().set_meta("shift_slot", selected_slot)
		get_tree().set_meta("first_departure", int(progress.get("story_round", 1)) == 1)
		Input.set_custom_mouse_cursor(null)
		fade_to(DRIVE)

func _missing(label:String):
	var card := ColorRect.new()
	card.size = Vector2(184,46)
	card.position = Vector2(106,427)
	card.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(card)
	var words := Label.new()
	words.text = "没画完（"+label+"）"
	words.add_theme_color_override("font_color",Color.RED)
	words.position = Vector2(10,9)
	card.add_child(words)
	get_tree().create_timer(0.64).timeout.connect(card.queue_free)

func _open(id: String, phone: bool, kind: String = "first") -> void:
	if not episodes.has(id):
		return
	monologue.hide()
	active_episode = id
	_active_dialogue_kind = kind
	_record_dialogue_event(kind, id)
	dialogue.open_episode(episodes[id], true, phone)

func _open_custom(id: String, episode_dict: Dictionary, phone: bool, kind: String = "first") -> void:
	monologue.hide()
	active_episode = id
	_active_dialogue_kind = kind
	_record_dialogue_event(kind, id)
	dialogue.open_episode(episode_dict, true, phone)

func _finish_phone_call(action: String, _completed: bool) -> void:
	if _hanging_up_phone:
		return
	_hanging_up_phone = true
	handset_dragging = false
	# 播放伸手立绘（30）表示将听筒放回原位
	_pose(30)
	await get_tree().create_timer(0.32).timeout
	if not is_inside_tree():
		_hanging_up_phone = false
		return
	handset.position = handset_home
	handset.visible = true
	_pose(22)
	_hanging_up_phone = false

	if action != "start_level":
		_stop_level3_intro_music()
		phone_state = Phone.IDLE
		set_arrow_target("none", false)
		return

	match selected_slot:
		2:
			if not _has_level2_chart():
				phone_state = Phone.IDLE
				set_arrow_target("none", false)
				if missing_level2_modal != null:
					missing_level2_modal.show()
					Sfx.play_popup(self)
				return
			phone_state = Phone.DEPART
			set_arrow_target("phone", false)
			set_arrow_target("door", true)
		3:
			# 第 3 关留在主页，跳过起身/出门/行车切场，直接弹出主页回合小游戏
			phone_state = Phone.IDLE
			set_arrow_target("none", false)
			_start_level3_home_minigame()
		_:
			# 第 1 关与第 4 关：进入出门发车状态
			phone_state = Phone.DEPART
			set_arrow_target("phone", false)
			set_arrow_target("door", true)

func _load_level3_session_data() -> Dictionary:
	var loaded := ChartLoaderScript.load_slot(3, true)
	if not loaded.ok or loaded.data == null:
		var details := "\n".join(loaded.errors)
		_show_chart_load_error(3, details)
		return {}
	return ChartLoaderScript.to_dict(loaded.data)


func _show_chart_load_error(slot: int, details: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "谱面读取失败"
	dialog.ok_button_text = "返回"
	dialog.dialog_text = "槽位 %d 无法读取。\n%s\n\n标准路径：%s" % [
		slot,
		details if not details.is_empty() else "谱面数据无效。",
		ChartLoaderScript.slot_path(slot),
	]
	add_child(dialog)
	dialog.get_label().theme = theme
	dialog.get_ok_button().theme = theme
	var dismiss := func() -> void:
		Sfx.play_hard_click(self)
		dialog.queue_free()
	dialog.confirmed.connect(dismiss)
	dialog.canceled.connect(dismiss)
	Sfx.play_popup(self)
	dialog.popup_centered(Vector2i(520, 240))

func _sync_train_bgm() -> void:
	if is_instance_valid(_train_bgm):
		_train_bgm.stream_paused = home_minigame.visible or (
			is_instance_valid(_level3_intro_bgm) and _level3_intro_bgm.playing
		)


func _start_level3_intro_music() -> void:
	if _level3_intro_bgm == null:
		_level3_intro_bgm = AudioStreamPlayer.new()
		_level3_intro_bgm.stream = AudioClockScript.load_audio_from_any_path(HomeTurnMinigameOverlayScript.DEFAULT_BGM_PATH)
		_level3_intro_bgm.bus = &"BGM" if AudioServer.get_bus_index(&"BGM") >= 0 else &"Master"
		_level3_intro_bgm.finished.connect(_sync_train_bgm)
		add_child(_level3_intro_bgm)
	if _level3_intro_bgm.playing or _level3_intro_bgm.stream == null:
		return
	_level3_intro_bgm.play()
	_sync_train_bgm()
	var output_delay := AudioServer.get_time_to_next_mix() + AudioServer.get_output_latency()
	await get_tree().create_timer(output_delay).timeout


func _stop_level3_intro_music() -> void:
	if _level3_intro_bgm != null:
		_level3_intro_bgm.stop()
		_sync_train_bgm()


func _start_level3_home_minigame() -> void:
	if home_minigame == null:
		return
	monologue.hide()
	if slots_open:
		_toggle_slots()
	var chart_dict := _load_level3_session_data()
	if chart_dict.is_empty():
		return
	_stop_level3_intro_music()
	var stream: AudioStream = null
	var bgm_path := str(chart_dict.get("bgm_path", ""))
	if not bgm_path.is_empty():
		stream = AudioClockScript.load_audio_from_any_path(bgm_path)
	home_minigame.start_session(chart_dict, stream)


func _on_level3_home_pose_requested(frame: int) -> void:
	if frame == 0:
		if _level3_base_pose != 0:
			_pose(_level3_base_pose)
			_level3_base_pose = 0
		return
	if _level3_base_pose == 0:
		_level3_base_pose = current_pose_frame
	_pose(frame)


func _on_home_minigame_finished(result: Dictionary) -> void:
	var preview := bool(result.get("is_chart_preview", false))
	if not preview:
		_pending_level3_result = result.duplicate(true)
	var receipt := AcceptDialog.new()
	receipt.title = "制谱试玩结算" if preview else "第三关结算"
	receipt.ok_button_text = "关闭" if preview else "继续"
	receipt.dialog_text = "完成步数  %d / %d\n补齐步数  %d\n正确率  %.1f%%" % [
		int(result.get("completed_steps", 0)), int(result.get("total_steps", 0)),
		int(result.get("auto_filled_steps", 0)), float(result.get("accuracy", 0.0)) * 100.0,
	]
	add_child(receipt)
	receipt.get_label().theme = theme
	receipt.get_ok_button().theme = theme
	var continue_story := func() -> void:
		receipt.queue_free()
		if preview:
			Sfx.play_hard_click(self)
			return
		if _is_multi_loop():
			_finalize_level3_completion(_pending_level3_result)
		else:
			_open_level3_ending_dialogue()
	receipt.confirmed.connect(continue_story)
	receipt.canceled.connect(continue_story)
	_play_result_popup()
	receipt.popup_centered(Vector2i(400, 216))


func _open_level3_ending_dialogue() -> void:
	var replay := _is_replay_slot(3)
	var kind := "replay" if replay else "first"
	if replay and episodes.has("level3_after_replay"):
		_open("level3_after_replay", false, kind)
		return
	if episodes.has("level3_after"):
		_open("level3_after", false, kind)
		return
	if episodes.has("level3_ending"):
		_open("level3_ending", false, kind)
		return
	var fallback := {
		"start_node": "echo",
		"default_end_action": "close",
		"nodes": {
			"echo": {
				"speaker": "",
				"text": "刚才的节拍……好像和值班室里的钟声重合了。",
				"mood": "neutral",
				"next": "wrap",
			},
			"wrap": {
				"speaker": "",
				"text": "第三班次结束了，接下来只剩最后一班车。",
				"mood": "neutral",
				"action": "close",
			},
		},
	}
	_open_custom("level3_after", fallback, false, kind)

func _finalize_level3_completion(_result: Dictionary) -> void:
	if not _is_preview_mode():
		Progress.complete_chapter(3, 0, {"level_id": "level3", "pending_return_home": false})
	progress = Progress.load_progress()
	if not _is_preview_mode():
		selected_slot = clampi(int(progress.get("story_round", 4)), 1, 4)
	_rebuild_slots()
	phone_state = Phone.IDLE
	set_arrow_target("none", false)
	_daily()

func _dialogue_done(action: String, completed: bool) -> void:
	var finished_episode := active_episode
	active_episode = ""
	_active_dialogue_kind = ""
	if finished_episode == "opening":
		set_arrow_target("none", false)
		if completed and not _is_preview_mode():
			Progress.mark_opening_seen()
			progress = Progress.load_progress()
	elif finished_episode == "return_home_round2":
		set_arrow_target("none", false)
		if not _is_preview_mode():
			Progress.consume_return_home()
			progress = Progress.load_progress()
	elif finished_episode == "level3_opening":
		set_arrow_target("none", false)
		if _pending_ring_after_dialogue:
			_pending_ring_after_dialogue = false
			_ring()
	elif finished_episode in ["level3_after", "level3_after_replay", "level3_ending"]:
		set_arrow_target("none", false)
		_finalize_level3_completion(_pending_level3_result)
	elif finished_episode.begins_with("level") and finished_episode.find("_intro") >= 0 or phone_state == Phone.TALKING or current_pose_frame == 31:
		_finish_phone_call(action, completed)

func _get_current_interaction_period() -> String:
	var round_idx := clampi(int(progress.get("story_round", 1)), 1, 4)
	var pending_return := bool(progress.get("pending_return_home", false))
	match round_idx:
		1:
			return "opening" if not bool(progress.get("opening_seen", false)) else "level1_intro"
		2:
			return "return_home_round2" if pending_return else "level2_before"
		3:
			return "level2_after" if pending_return else "level3_before"
		_:
			return "level3_after" if pending_return else "level4_before"

func _think() -> void:
	if dialogue.visible or phone_state != Phone.IDLE:
		return
	if (home_minigame != null and home_minigame.visible) or (missing_level2_modal != null and missing_level2_modal.visible):
		return
	if _pet_head_sfx_cooldown <= 0.0:
		_play_pet_head_sound()
		_pet_head_sfx_cooldown = 0.25
	_record_dialogue_event("repeatable", "monologue_click")
	# 若当前已经出现对话，再点击角色关闭对话并等待下一次点击
	if monologue.visible:
		monologue_timer.stop()
		monologue.hide()
		return
	var round_idx := clampi(int(progress.get("story_round", 1)), 1, 4)
	var lines := Story.get_interaction_lines(
		interaction_pools,
		monologues,
		_get_current_interaction_period(),
		round_idx,
		current_pose_frame == 26
	)
	if lines.is_empty():
		lines = monologues.get("round_%d" % mini(round_idx, 3), PackedStringArray())
	if not lines.is_empty():
		var picked := lines[randi_range(0, lines.size() - 1)]
		if lines.size() > 1 and picked == _last_monologue_text:
			picked = lines[(lines.find(picked) + 1) % lines.size()]
		_last_monologue_text = picked
		monologue_text.text = picked
		monologue.show()
		monologue_timer.start(clampf(1.2+monologue_text.text.length()*0.135,2.2,6.0))

func _drag_handset(event: InputEvent) -> void:
	if phone_state == Phone.TALKING or not handset.visible:
		handset_dragging = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		handset_dragging = event.pressed
		if not handset_dragging:
			handset.position = handset_home
	elif event is InputEventMouseMotion and handset_dragging:
		handset.position = (handset.position+event.relative).clamp(handset_home-Vector2(4,32),handset_home+Vector2(33,30))

func _play_ui_click() -> void:
	Sfx.play_soft_click(self)


func _play_blank_click_sound(pos: Vector2) -> void:
	if departing:
		return
	if shop_page.visible or settings.visible or hint_page.visible or exit_page.visible:
		return
	if (home_minigame != null and home_minigame.visible) or (missing_level2_modal != null and missing_level2_modal.visible):
		return
	if story_editor != null and story_editor.visible:
		return
	var hovered_control := get_viewport().gui_get_hovered_control()
	if hovered_control is BaseButton:
		return
	if handset != null and handset.visible and handset.get_global_rect().has_point(pos):
		return
	if _over(pos) or _is_point_in_active_dialogue_box(pos):
		return
	if arrow != null and arrow.visible and arrow.get_global_rect().has_point(pos):
		return
	_play_ui_click()


func _play_result_popup() -> void:
	Sfx.play_popup(self)


func _play_pet_head_sound() -> void:
	Sfx.play_pet_head(self)


func _wire_soft_click(button: BaseButton) -> void:
	if button == null or button.has_meta("duty_soft_click"):
		return
	button.set_meta("duty_soft_click", true)
	if button.accessibility_name.begins_with("关闭"):
		button.pressed.connect(func() -> void: Sfx.play_hard_click(self))
	else:
		button.pressed.connect(_play_ui_click)


func _wire_hover_sound(control: Control) -> void:
	if control == null or control.has_meta("duty_hover_start"):
		return
	control.set_meta("duty_hover_start", true)
	control.mouse_entered.connect(func() -> void:
		Sfx.play(self, "start")
	)


func _wire_soft_clicks(root: Node) -> void:
	if root is BaseButton:
		_wire_soft_click(root)
	elif root is Slider and not root.has_meta("duty_soft_click"):
		root.set_meta("duty_soft_click", true)
		root.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				_play_ui_click()
		)
	for child: Node in root.get_children():
		_wire_soft_clicks(child)


func _close_missing_page(page: Control) -> void:
	_play_ui_click()
	page.hide()


func _start_phone_ring_sound() -> void:
	_stop_phone_ring_sound()
	_phone_ring_wait = 0.0
	_update_phone_ring_sound(0.0)


func _update_phone_ring_sound(delta: float) -> void:
	if phone_state != Phone.RINGING:
		if _phone_ring_player != null:
			_stop_phone_ring_sound()
		return
	if _phone_ring_player != null and is_instance_valid(_phone_ring_player) and _phone_ring_player.playing:
		return
	_phone_ring_wait -= delta
	if _phone_ring_wait > 0.0:
		return
	var pitch := _phone_ring_rng.randf_range(0.94, 1.06)
	_phone_ring_player = Sfx.play_phone_ring(self, pitch)
	_phone_ring_wait = _phone_ring_rng.randf_range(0.18, 0.65)


func _stop_phone_ring_sound() -> void:
	if _phone_ring_player != null:
		Sfx.stop(_phone_ring_player)
	_phone_ring_player = null
	_phone_ring_wait = 0.0

func _exit_tree() -> void:
	_stop_phone_ring_sound()
	if _autosave_listener.is_valid():
		Progress.remove_auto_save_listener(_autosave_listener)
	Input.set_custom_mouse_cursor(null)

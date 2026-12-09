extends CanvasLayer

const Sfx = preload("res://scripts/core/scene_sfx.gd")

const PAGES = [
	["抬头看光", "回头看玩家", "破防表情"],
	["猫", "上班族", "玫瑰"],
	["一次性自动化云台", "园艺套装", "无限化妆镜"],
	["停车结局 CG", "控制成功 CG", "逃离成功 CG"]
]
var page := 0
var cards: Array[Label] = []
var next: Button

func _ready() -> void:
	layer = 90
	var toggle := Button.new()
	toggle.text = "缺图预览"
	toggle.position = Vector2(22, 892)
	add_child(toggle)
	var cover := ColorRect.new()
	cover.color = Color(0.04, 0.05, 0.08, 0.86)
	cover.size = Vector2(1323, 959)
	add_child(cover)
	cover.hide()
	toggle.pressed.connect(cover.show)
	for i in 3:
		var card := Label.new()
		card.position = Vector2(85 + i * 393, 300)
		card.size = Vector2(366, 265)
		card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		card.add_theme_color_override("font_color", Color.RED)
		card.add_theme_font_size_override("font_size", 23)
		var paper := StyleBoxFlat.new()
		paper.bg_color = Color.WHITE
		card.add_theme_stylebox_override("normal", paper)
		cover.add_child(card)
		cards.append(card)
	next = Button.new()
	next.position = Vector2(520, 620)
	cover.add_child(next)
	next.pressed.connect(func():
		page = (page + 1) % PAGES.size()
		refresh()
	)
	var back := Button.new()
	back.text = "关闭"
	back.position = Vector2(740, 620)
	back.pressed.connect(func() -> void:
		Sfx.play_hard_click(self)
		cover.hide())
	cover.add_child(back)
	refresh()

func refresh() -> void:
	for i in 3:
		cards[i].text = "没画完（%s）" % PAGES[page][i]
	next.text = "下一页   %d / 4" % (page + 1)

extends RefCounted
const ScreenBlend = preload("res://scripts/level1/b1_screen_blend.gdshader")

static var cache := {}


static func place(parent: Node, id: String, at: Vector2) -> TextureRect:
	var item := TextureRect.new()
	item.texture = tex(id)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.position = at
	parent.add_child(item)
	return item


static func blend(parent: Node, id: String, at: Vector2, mode: int, strength: float) -> TextureRect:
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_RECT
	parent.add_child(copy)
	var item := place(parent, id, at)
	if item.texture != null:
		copy.rect = Rect2(at, item.texture.get_size()).grow(4.0)
	copy.visible = item.is_visible_in_tree()
	var material := ShaderMaterial.new()
	material.shader = ScreenBlend
	material.set_shader_parameter("blend_mode", mode)
	material.set_shader_parameter("strength", strength)
	item.material = material
	# Keep screen copies out of the draw list when their paint layer is inactive.
	item.visibility_changed.connect(func() -> void: copy.visible = item.is_visible_in_tree())
	return item


static func blend_sprite(parent: Node, sprite: Sprite2D, mode: int = 1, strength: float = 1.0) -> Sprite2D:
	if parent == null or sprite == null:
		return sprite
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_RECT
	copy.rect = _sprite_copy_rect(sprite)
	parent.add_child(copy)
	if sprite.get_parent() == parent:
		parent.move_child(copy, sprite.get_index())
	var material := ShaderMaterial.new()
	material.shader = ScreenBlend
	material.set_shader_parameter("blend_mode", mode)
	material.set_shader_parameter("strength", strength)
	sprite.material = material
	copy.visible = sprite.is_visible_in_tree()
	sprite.visibility_changed.connect(func() -> void: copy.visible = sprite.is_visible_in_tree())
	return sprite


static func _sprite_copy_rect(sprite: Sprite2D) -> Rect2:
	var local_rect := sprite.get_rect()
	var transform := sprite.transform
	var corners: Array[Vector2] = [
		transform * local_rect.position,
		transform * Vector2(local_rect.end.x, local_rect.position.y),
		transform * local_rect.end,
		transform * Vector2(local_rect.position.x, local_rect.end.y),
	]
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	for point: Vector2 in corners:
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	return Rect2(minimum, maximum - minimum).grow(4.0)


static func tex(id:String)->Texture2D:
	if not cache.has(id):
		var res_path := "res://assets/b1/" + id + ".png"
		var loaded: Texture2D = null
		if ResourceLoader.exists(res_path):
			loaded = ResourceLoader.load(res_path) as Texture2D
		if loaded == null:
			var abs_path := ProjectSettings.globalize_path(res_path)
			if FileAccess.file_exists(abs_path):
				var im := Image.load_from_file(abs_path)
				if im != null and not im.is_empty():
					loaded = ImageTexture.create_from_image(im)
		if loaded == null:
			return null
		cache[id] = loaded
	return cache[id]

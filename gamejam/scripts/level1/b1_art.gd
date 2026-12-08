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
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	parent.add_child(copy)
	var item := place(parent, id, at)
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
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	parent.add_child(copy)
	if sprite.get_parent() == parent:
		parent.move_child(copy, sprite.get_index())
	var material := ShaderMaterial.new()
	material.shader = ScreenBlend
	material.set_shader_parameter("blend_mode", mode)
	material.set_shader_parameter("strength", strength)
	sprite.material = material
	sprite.visibility_changed.connect(func() -> void: copy.visible = sprite.is_visible_in_tree())
	return sprite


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

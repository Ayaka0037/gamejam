extends RefCounted
static var cache := {}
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

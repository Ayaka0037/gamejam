class_name AssetProvider
extends RefCounted

static var _tex_cache: Dictionary = {}


static func load_texture(res_path: String) -> Texture2D:
	if res_path.is_empty():
		return null
	if _tex_cache.has(res_path):
		return _tex_cache[res_path] as Texture2D

	if ResourceLoader.exists(res_path):
		var res := load(res_path)
		if res is Texture2D:
			_tex_cache[res_path] = res
			return res

	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(res_path) or FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			var tex := ImageTexture.create_from_image(img)
			_tex_cache[res_path] = tex
			return tex
	return null


static func load_audio(res_path: String) -> AudioStream:
	if res_path.is_empty():
		return null
	if ResourceLoader.exists(res_path):
		var res := load(res_path)
		if res is AudioStream:
			return res
	return null

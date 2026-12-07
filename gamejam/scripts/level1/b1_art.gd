extends RefCounted
static var cache := {}
static func tex(id:String)->Texture2D:
	if not cache.has(id):
		var im:=Image.load_from_file(ProjectSettings.globalize_path("res://assets/b1/"+id+".png"))
		if im==null:return null
		cache[id]=ImageTexture.create_from_image(im)
	return cache[id]

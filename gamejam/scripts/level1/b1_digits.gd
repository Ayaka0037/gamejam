extends Control
const Art=preload("res://scripts/level1/b1_art.gd")
var kind:="speed"
var shown:=""
var use_psd_speed_illustration := false
func set_value(value:int):
	if shown!=str(value):
		shown=str(value)
		queue_redraw()
func _draw():
	if kind=="speed":
		if not use_psd_speed_illustration:
			draw_texture(Art.tex("kmh"), Vector2(45, 0))
		var end:=45.0
		for i in range(shown.length()-1,-1,-1):
			var ch:=shown[i]
			var pic:=Art.tex("speed"+ch)
			if ch=="1":
				draw_texture(pic,Vector2(end-45,0))
				end-=30
			else:
				var w:=pic.get_width()*50.0/pic.get_height()
				draw_texture_rect(pic,Rect2(end-w-5,25,w,50),false)
				end-=w+4
	elif kind=="offset":
		var x:=0.0
		for i in range(shown.length()-1,-1,-1):
			var ch:=shown[i]
			var pic:=Art.tex("minus" if ch=="-" else ("white1" if ch=="1" else "speed"+ch))
			var width:=minf(19,26*pic.get_width()/float(pic.get_height()))
			x-=width
			draw_texture_rect(pic,Rect2(x,0,width,26),false)
			x-=1.0
	elif kind=="num":
		var x:=80.0
		var h:=minf(32,49.0/maxf(1,shown.length())*1.55)
		for ch in shown:
			var pic:=Art.tex("orig55" if ch=="6" else "num"+ch)
			var w:=h*pic.get_width()/pic.get_height()
			draw_texture_rect(pic,Rect2(x,36-h,w,h),false)
			x+=w+1.0
	else:
		var x:=0.0
		var factor:=minf(1.0,size.x/maxf(1,shown.length()*20.0))
		for ch in shown:
			var pic:=Art.tex("result"+ch)
			draw_texture_rect(pic,Rect2(x,(30-30*factor)/2,pic.get_width()*factor,30*factor),false)
			x+=pic.get_width()*factor

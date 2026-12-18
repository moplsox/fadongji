extends Control
## Coordinates are in the 1440 × 900 design plane. Keep the reticle at
## its centre and scale uniformly with the actual window.
const INK := Color("07111f")
const NIGHT := Color("102337")
const CARD := Color("163246")
const FADE := Color("1f4359")
const LINE := Color("416074")
const DIM := Color("97b1c2")
const SALT := Color("edf6fd")
const SEA := Color("55f2d1")
const FIRE := Color("ff625f")
const GOLD := Color("ffcd71")
const OP := [Color("b9ff4c"),Color("ff6c3e"),Color("aa90ff"),Color("72dfd3"),Color("fdc555"),Color("72beff"),Color("f791d5"),Color("e3a26d")]
const MAP := ["霓虹港","日耀基地","极地前线"]
const CODE := ["NEON HARBOR", "SOLARIS", "FROSTLINE"]
const MODES := ["ranked","quick","deathmatch","training","custom"]
const MATCH := ["竞技模式","快速模式","死亡竞赛","训练场","自定义比赛"]
const AI := ["新手","普通","困难","专家","竞技大师"]
const Stage := preload("res://scripts/ops/ui_stage.gd")
var ui
var g
var bold: FontVariation
var _buttons: Array[Button] = []
var _hover: Button
var _clock := 0.0

func setup(owner_ui) -> void:
	ui = owner_ui
	g = ui.g
	size = Vector2(1440,900)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	bold = FontVariation.new()
	bold.base_font = get_theme_default_font()
	bold.variation_embolden = .78

func _process(dt: float) -> void:
	_clock += dt
	queue_redraw()

func clear_buttons() -> void:
	for b in _buttons:
		remove_child(b)
		b.queue_free()
	_buttons.clear()
	_hover = null

# Each custom card is a real Godot button. Draw captions in the parent to
# keep their baselines, arrows, badges and prices aligned on a shared grid.
func hit(r: Rect2, title: String, action: Callable, entered := Callable(), hover := true) -> Button:
	var b := Button.new()
	b.text = title
	b.clip_text = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",1)
	for state in ["normal","hover","pressed","focus","disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color.TRANSPARENT
		if hover and state in ["hover","pressed"]:
			style.bg_color = Color(SALT,.09 if state=="hover" else .2)
			style.border_color = Color(SALT,.5)
			style.set_border_width_all(1)
		b.add_theme_stylebox_override(state,style)
	for key in ["font_color","font_focus_color","font_hover_color","font_pressed_color","font_hover_pressed_color"]:
		b.add_theme_color_override(key,Color.TRANSPARENT)
	b.position = r.position
	b.size = r.size
	b.pressed.connect(action)
	b.mouse_entered.connect(func():
		_hover = b
		if entered.is_valid(): entered.call())
	b.mouse_exited.connect(func():
		if _hover == b: _hover = null)
	_buttons.append(b)
	add_child(b)
	return b

func label(x: float, y: float, s: String, px := 16, color := SALT, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, strong := false) -> void:
	var font: Font = bold if strong else get_theme_default_font()
	draw_string(font,Vector2(x,y),s,align,width,px,color)

func center(x: float, y: float, w: float, s: String, px := 16, color := SALT, strong := false) -> void:
	label(x,y,s,px,color,w,HORIZONTAL_ALIGNMENT_CENTER,strong)

func right(x: float, y: float, w: float, s: String, px := 16, color := SALT, strong := false) -> void:
	label(x,y,s,px,color,w,HORIZONTAL_ALIGNMENT_RIGHT,strong)

func paragraph(x: float,y: float,w: float,s: String,px := 16,color := DIM, lines := 3) -> void:
	draw_multiline_string(get_theme_default_font(),Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,w,px,lines,color)

func rect(x: float,y: float,w: float,h: float,ink: Color) -> void:
	draw_rect(Rect2(x,y,w,h),ink)

func line(x0: float,y0: float,x1: float,y1: float,c := LINE,w := 1.) -> void:
	draw_line(Vector2(x0,y0),Vector2(x1,y1),c,w,true)

func poly(points: Array,ink: Color) -> void:
	var v := PackedVector2Array()
	for p in range(0,points.size()-1,2): v.append(Vector2(points[p],points[p+1]))
	draw_colored_polygon(v,ink)

func plate(x: float,y: float,w: float,h: float,ink: Color,cut := 11.) -> void:
	poly([x,y,x+w,y,x+w,y+h-cut,x+w-cut,y+h,x,y+h],ink)

func badge(x: float, y: float,w: float,h: float,s: String, ink := SALT,bg := CARD,px := 16) -> void:
	plate(x,y,w,h,bg,minf(h*.22,11.))
	center(x,y+h*.5+px*.36,w,s,px,ink,true)

func chevron(x: float,y: float,direction: int,ink := SALT,span := 6.) -> void:
	line(x-direction*span*.5,y-span,x+direction*span*.5,y,ink,2)
	line(x+direction*span*.5,y,x-direction*span*.5,y+span,ink,2)

func mark(x: float,y: float,scale_factor: float,ink := FIRE) -> void:
	draw_set_transform(Vector2(x,y),0,Vector2.ONE*scale_factor)
	poly([0,31,18,0,26,0,8,31],ink)
	poly([17,31,28,12,39,31,31,31,28,25,24,31],ink)
	draw_set_transform(Vector2.ZERO)

func meter(x: float,y: float,w: float,h: float,t: float,ink: Color) -> void:
	rect(x,y,w,h,Color(LINE,.52))
	if t > 0.0: rect(x,y,w*minf(1,t),h,ink)

func shield(x: float,y: float,r: float,ink: Color) -> void:
	draw_set_transform(Vector2(x,y),0,Vector2.ONE*r/10.0)
	poly([-9,-7,0,-10,9,-7,8,3,0,10,-8,3],ink)
	poly([0,-7,6,-5,5,2,0,6],Color(INK,.38))
	draw_set_transform(Vector2.ZERO)

# Small hard-surface silhouettes. The buy counter uses these at the same
# scale as the kill feed, and the armory provides a live, rotatable mesh.
func gun(x: float,y: float,w: float,id: int,ink: Color) -> void:
	draw_set_transform(Vector2(x,y),0,Vector2.ONE*w/100.)
	if id in [18,-1]:
		poly([0,0,32,-4,38,-11,40,-5,100,-6,81,5,41,5,38,10,34,4,1,5],ink)
	elif id==19:
		poly([30,-14,69,-14,77,-8,77,12,25,12,25,-8],ink)
		rect(42,-20,17,6,ink)
		rect(33,-6,34,6,INK)
	elif id<=4:
		poly([15,-10,22,-16,74,-16,74,-4,57,-1,50,9,34,9,32,23,13,23,21,0,15,-2],ink)
		poly([39,0,53,0,48,6,37,6],INK)
		if id==1: rect(74,-14,23,7,ink)
		if id==2: draw_circle(Vector2(38,-7),13,ink)
		if id==3: rect(41,-22,21,6,ink)
		if id==4: rect(69,-3,11,7,ink)
	else:
		var end := 64. if id in [5,6] else 75.
		poly([0,-7,19,-7,24,-10,end,-10,end,2,44,3,36,8,31,8,28,18,21,18,24,2,19,1,4,11,0,11],ink)
		rect(end,-7,99-end,4,ink)
		rect(94,-9,6,8,ink)
		if id in [13,14,15,11]:
			rect(28,-18,32,6,ink)
			rect(36,-12,12,5,ink)
			rect(55,-20,8,10,ink)
		elif id in [5,6,10,12,16,17,20]:
			rect(24,-15,16,6,ink)
			if id==10: rect(80,-9,20,8,ink)
		if id in [16,17,8]:
			rect(40,0,17,15,ink)
		elif id==7:
			rect(65,-3,24,6,ink)
		else:
			poly([39,1,49,1,54 if id==9 else 50,14,44,16],ink)
	draw_set_transform(Vector2.ZERO)

# Hand-drawn helmet emblems, matched to the eight original field suits.
func portrait(x: float,y: float,w: float,i: int,side := SALT) -> void:
	var c: Color = OP[i]
	var pale := c.lightened(.63)
	var steel := Color("5d7486")
	var shade := Color("203445")
	draw_set_transform(Vector2(x,y),0,Vector2.ONE*w/64.)
	rect(0,0,64,64,c.lerp(NIGHT,.72))
	poly([20,0,64,0,64,39,44,64,0,64,0,26],c.lerp(NIGHT,.46))
	poly([44,0,50,0,4,64,0,64,0,59],Color(SALT,.11))
	poly([0,64,0,55,24,43,27,36,45,42,47,49,64,56,64,64],INK)
	poly([0,64,0,57,18,49,32,64],steel)
	poly([0,59,19,49,23,52,5,62],c)
	poly([49,52,64,57,64,64,55,64],shade)
	poly([13,29,17,16,28,9,44,10,53,18,56,31,52,43,44,54,35,55,20,46],INK)
	poly([18,28,29,18,52,21,54,31,48,44,33,45,20,38],shade)
	poly([22,24,55,22,53,36,40,41,29,36],INK)
	match i:
		0:
			poly([10,34,13,18,23,9,37,6,53,13,59,22,43,20,28,26,17,39],c)
			poly([13,19,24,9,38,6,51,12,33,11,21,20],pale)
			poly([8,10,24,29,25,40,15,36],shade)
			poly([7,9,21,25,20,33,10,23],c)
			poly([27,27,44,34,55,25,46,39,41,39],pale)
			poly([24,37,40,47,52,39,45,51,34,51],steel)
		1:
			poly([8,24,13,12,27,6,46,8,55,17,61,22,28,26],c)
			poly([27,6,34,7,25,19,18,20],pale)
			poly([20,27,56,25,53,34,33,36,24,33],GOLD)
			poly([41,26,47,26,37,35,31,35],pale)
			poly([28,43,43,35,52,40,52,48,44,55,35,49],steel)
			for p in [Vector2(24,42),Vector2(53,44)]:
				draw_circle(p,8,INK)
				draw_circle(p,6,c)
				draw_circle(p,4,shade)
		2:
			poly([5,50,11,19,30,4,49,8,59,26,56,52,47,50,53,27,44,18,30,23,22,40,32,52,19,56],c)
			poly([7,47,11,19,30,4,47,8,25,14,16,25],pale)
			poly([31,28,53,26,43,45],c)
			poly([36,30,49,29,43,39],INK)
			poly([7,48,17,22,28,15,19,37,21,49],c.darkened(.43))
		3:
			draw_circle(Vector2(33,28),23,Color("d4f6fa"))
			poly([13,23,31,11,47,11,55,22,28,21,18,43,13,35],c)
			poly([18,29,28,21,54,21,58,30,52,41,41,50,34,48],INK)
			for j in 3: line(28+j*4,27+j*5,54-j*2,26+j*5,c,2)
		4:
			poly([12,29,13,16,25,7,43,7,55,16,58,22,21,25],steel)
			poly([24,8,44,7,51,13,24,13],c)
			line(13,7,16,30,INK,3)
			draw_circle(Vector2(17,33),12,INK)
			draw_circle(Vector2(17,33),9,c)
			draw_circle(Vector2(17,33),6,shade)
			poly([27,26,57,24,55,33,47,35,43,32,36,36,29,34],c)
			line(16,40,23,49,c,2)
			line(23,49,37,48,c,2)
			rect(33,46,7,5,pale)
		5:
			line(14,2,17,29,INK,3)
			draw_circle(Vector2(34,29),22,steel)
			draw_arc(Vector2(34,29),22,3.35,5.98,20,pale,4,true)
			poly([20,23,53,19,57,31,46,44,29,42],INK)
			draw_circle(Vector2(39,30),14,shade)
			draw_circle(Vector2(39,30),10,c)
			draw_circle(Vector2(39,30),7,INK)
			draw_circle(Vector2(39,30),4,pale)
			poly([12,20,22,22,22,38,14,41],c)
		6:
			poly([6,9,23,13,34,2,42,12,58,8,52,22,33,25,19,40],pale)
			poly([6,9,21,21,19,40],c)
			poly([34,2,43,11,33,25],c)
			poly([27,30,41,27,44,20,46,27,57,29,46,34,42,46,40,34],c)
			poly([23,40,42,50,52,42,46,54,34,54],pale)
		7:
			poly([10,36,10,16,18,9,48,9,56,16,56,24,29,24,24,38],steel)
			rect(15,14,33,6,c)
			rect(8,23,15,18,shade)
			draw_circle(Vector2(15,32),4,c)
			poly([26,27,41,29,41,35,28,33],c)
			rect(45,28,10,6,c)
			poly([27,42,34,38,50,38,56,42,48,52,36,52],steel)
			for j in 4: rect(34+5*j,41,2,6,INK)
	rect(0,61,64,3,side)
	draw_set_transform(Vector2.ZERO)

func skill(x: float,y: float,d: float,hero: int,slot: int,ink: Color) -> void:
	draw_set_transform(Vector2(x,y),0,Vector2.ONE*(d/40.))
	var shape: int = [[0,1,2,3],[4,5,6,0],[7,2,8,9],[7,8,6,10],[11,12,13,3],[11,5,13,10],[7,6,14,15],[12,11,16,13]][hero][slot]
	match shape:
		0,1,2:
			var step := 7 if shape==2 else 0
			for a in [-1,1]:
				var s: int = a*step
				if shape==1: s = a*5
				if shape==1: poly([-13,8+s,0,-4+s,13,8+s,0,2+s],ink)
				elif shape==2: poly([-8+s,-13,4+s,0,-8+s,13,-2+s,0],ink)
				elif a==1: poly([-11,-1,0,-17,11,-1,0,14],ink)
				else: line(-15,14,15,14,ink,2)
		3,9,10:
			draw_arc(Vector2.ZERO,14,-.69,2.45,24,ink,2.5,true)
			draw_arc(Vector2.ZERO,14,PI-.69,PI+2.45,24,ink,2.5,true)
			draw_circle(Vector2.ZERO,5,ink)
			if shape==9: line(-11,-10,11,10,ink,2)
			if shape==10:
				for s in [-1,1]: line(s*11,-10,s*7,8,ink,2)
		4: poly([-12,8,-6,-7,-5,1,3,-17,5,-1,10,-5,12,9,0,16],ink)
		5:
			for i in 8:
				var a := Vector2.UP.rotated(TAU*i/8.)
				draw_line(a*6,a*(16 if i%2==0 else 11),ink,2,true)
			draw_circle(Vector2.ZERO,4,ink)
		6:
			for i in [-1,0,1]: rect(i*10-3,-13+absi(i*4),6,26-absi(i*8),ink)
		7:
			poly([-17,5,0,-3,17,5,0,13],ink)
			poly([-7,-2,0,-14,7,-2,0,1],ink)
		8:
			draw_circle(Vector2.ZERO,14,ink,false,2,true)
			for i in [-1,0,1]: line(-10,i*5,10,i*5,ink,2)
		11:
			poly([-17,0,0,-11,17,0,0,11],ink)
			draw_circle(Vector2.ZERO,7,INK)
			draw_circle(Vector2.ZERO,4,ink)
		12,13:
			for r in [9,15]:
				for d0 in [-1,1]:
					var rot: float = PI*(1.-d0)/2.
					draw_arc(Vector2.ZERO,r,rot-.8,rot+.8,18,ink,2,true)
			if shape==13: draw_circle(Vector2.ZERO,4,ink)
			else: line(0,-11,0,11,ink,3)
		14:
			rect(-13,-4,26,8,ink)
			rect(-4,-13,8,26,ink)
		15: shield(x,y,d*.375,ink)
		16:
			rect(-9,-12,18,14,ink)
			rect(9,-9,9,5,ink)
			line(0,0,-9,14,ink,3)
			line(0,0,9,14,ink,3)
	draw_set_transform(Vector2.ZERO)

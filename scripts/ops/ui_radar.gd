extends "res://scripts/ops/ui_canvas.gd"
## North is -Z throughout. Tactical view and radar share the same projection.
var _map_rect: Rect2
var _metre: float
var _large: bool

func _point(p: Vector3) -> Vector2:
	return _map_rect.position + (Vector2(p.x,p.z) - g.arena.bounds.position)*_metre

func _ring(pos: Vector3,r: float,c: Color) -> void:
	var p := _point(pos)
	var radius := r*_metre
	if radius<=0: return
	# Clip the footstep and ability ranges at the map edge.
	var n := 72 if _large else 36
	var vertices := PackedVector2Array()
	for i in n:
		var edge := p + Vector2.RIGHT.rotated(i*TAU/n)*radius
		vertices.append(edge)
		var next := p + Vector2.RIGHT.rotated((i+1)*TAU/n)*radius
		if _map_rect.has_point(edge) and _map_rect.has_point(next):
			draw_line(edge,next,c,1.35,true)
	var clipped := Geometry2D.intersect_polygons(vertices,PackedVector2Array([
		_map_rect.position,Vector2(_map_rect.end.x,_map_rect.position.y),_map_rect.end,Vector2(_map_rect.position.x,_map_rect.end.y)]))
	for piece in clipped:
		if piece.size()>2: draw_colored_polygon(piece,Color(c,.105))

func _arrow(a) -> void:
	var p := _point(a.position)
	var f := Vector2.UP.rotated(-a.rotation.y)
	var is_view: bool = a==g.viewer
	var c := SALT if is_view else (SEA if a.team==0 else FIRE)
	var s := (9. if _large else 4.) + (2 if is_view else 0)
	if is_view:
		draw_colored_polygon(PackedVector2Array([p,p+f.rotated(-.58)*s*4,p+f.rotated(.58)*s*4]),Color(c,.24))
	var tip := p+f*s*2.14
	var side := f.orthogonal()*s*.87
	draw_colored_polygon(PackedVector2Array([p+side,p-side,tip]),c)
	draw_circle(p,s+1,INK)
	draw_circle(p,s,c)
	if _large:
		center(p.x-12,p.y+4,24,str((a.id%5)+1),12,INK,true)
	if g.carrier==a and a.team==0:
		draw_circle(p,s+2,GOLD,false,1.65,true)

func draw_map(large: bool) -> void:
	_large = large
	var bounds: Rect2 = g.arena.bounds
	_metre = (760. if large else 232.) / maxf(bounds.size.x,bounds.size.y)
	var extent := bounds.size*_metre
	var at := Vector2(720,450) if large else Vector2(147,150)
	_map_rect = Rect2(at-extent*.5,extent)
	if large:
		rect(-1200,-800,3840,2500,Color(INK,.9))
		_map_title()
	else:
		plate(23,18,248,303,Color(INK,.84),15)
		rect(23,18,50,3,SEA)
		label(39,300,g.arena.region(g.viewer.position),16,SALT,174,HORIZONTAL_ALIGNMENT_LEFT,true)
		right(194,300,58,g.key_text("map"),14,SEA,true)
	draw_rect(_map_rect,Color("56788caa"))
	draw_rect(_map_rect,Color(DIM,.65),false,1)
	for i in range(1,8):
		var x := _map_rect.position.x+i*extent.x/8
		var y := _map_rect.position.y+i*extent.y/8
		line(_map_rect.position.x,y,_map_rect.end.x,y,Color(SALT,.09))
		line(x,_map_rect.position.y,x,_map_rect.end.y,Color(SALT,.09))
	for wall: Rect2 in g.arena.walls:
		var block := Rect2(_map_rect.position+(wall.position-bounds.position)*_metre,wall.size*_metre)
		draw_rect(block,Color("0b1b2a"))
		draw_rect(block,Color(DIM,.51),false,.8)
	if large:
		for key: String in g.arena.zones:
			var pos: Vector3 = g.arena.zones[key]
			if key.ends_with(" 点"): continue
			var p := _point(pos)
			if g.arena.sites.has(pos): p.y+=58.
			elif absf(pos.z)>29: p.y-=36.*signf(pos.z)
			p.x = clampf(p.x,_map_rect.position.x+54.,_map_rect.end.x-54.)
			badge(p.x-51,p.y-9,102,21,key,SALT,Color(NIGHT,.89),13)
	for i in g.arena.sites.size():
		var p := _point(g.arena.sites[i])
		var r: float = _metre*g.site_radius
		draw_circle(p,r,Color(GOLD,.3))
		draw_circle(p,r,GOLD,false,1.3,true)
		center(p.x-r,p.y+(8 if large else 5),2*r,char(65+i),23 if large else 15,GOLD,true)
	for field in g.powers.fields:
		if field.team!=0 or field.disabled or field.left<=0: continue
		_ring(field.pos,field.spec.radius,Color(SEA,.62))
		draw_circle(_point(field.pos),3. if large else 2.,SEA)
	if g.preview>=0 and g.powers.preview_radius>0:
		_ring(g.powers.preview_pos,g.powers.preview_radius,GOLD)
	var a = g.viewer
	if a.alive and a.step_radius>0:
		_ring(a.position,a.step_radius,Color(SALT,.68))
	if not g.carrier and not g.practice() and (g.planted or g.attacking==0):
		var p := _point(g.bomb)
		var r := 10 if large else 6
		poly([p.x,p.y-r,p.x+r,p.y,p.x,p.y+r,p.x-r,p.y],FIRE if g.planted else GOLD)
		draw_circle(p,r+3+sin(_clock*6),SALT,false,1.2,true)
	for b in g.actors:
		if b!=a and b.alive and (b.team==0 or b in g.spotted): _arrow(b)
	if a.alive: _arrow(a)

func _map_title() -> void:
	mark(68,88,1.1)
	label(68,181,g.map_title(g.map_id).left(14),33,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	label(68,212,g.map_code(g.map_id),16,SEA)
	line(68,250,319,250)
	label(68,295,"战术地图",22,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	var legend := ["当前视角与脚步范围","友方 / 技能范围","已发现的敌方","目标点 / 技能预览"]
	for i in 4:
		draw_circle(Vector2(77,347+i*46),6,[SALT,SEA,FIRE,GOLD][i])
		label(103,353+i*46,legend[i],17)
	label(68,808,"松开 "+g.key_text("map")+"  关闭地图",17,SEA)
	for i in 10:
		var b = g.actors[i]
		var y := 127+i*61+(61 if i>=5 else 0)
		if i%5==0: label(1119,y-20,"我方" if i==0 else "敌方",18,SEA if i==0 else FIRE)
		portrait(1119,y,45,b.hero,SEA if i<5 else FIRE)
		label(1180,y+28,"%s    %s" % [i%5+1,b.title],17,SALT if b.alive else DIM)
		if not b.alive:
			rect(1119,y,45,45,Color(INK,.68))
			line(1129,y+34,1152,y+11,FIRE,2)

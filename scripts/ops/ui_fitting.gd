extends "res://scripts/ops/ui_canvas.gd"
## The preview has its own World3D. Applying is the only write to the game profile.
const CustomMap = preload("res://scripts/ops/custom_map.gd")
const WeaponSkin = preload("res://scripts/ops/gun_skin.gd")
const FRAME := Rect2(58,154,824,584)
const MARKERS := ["进攻方出生区","防守方出生区","A 目标区","B 目标区","C 目标区"]
const AXES := ["横向 X","高度 Y","纵深 Z"]
const DOTS := [Color("ff7966"),Color("41e6ca"),Color("ffcd71"),Color("ffcd71"),Color("ffcd71")]
var mapping := false
var data: Dictionary
var failure := ""
var settings := {}
var stage
var area
var texture:TextureRect
var lens:Camera3D
var pins := {}
var markers := {}
var picking := 0
var scale_px := 1.
var origin := Vector2.ZERO
var schematic := false
var coarse := false
var adjustment := "muzzle"

func setup(owner_ui) -> void:
	super(owner_ui)
	mapping = ui.page=="mapfit"
	data = ui.draft
	hit(Rect2(1218,43,162,55),"取消校准",cancel)
	hit(Rect2(924,757,457,70),"应用地图" if mapping else "应用外观",apply)
	hit(Rect2(58,767,205,55),"重新选择 GLB",ui.choose_file.bind("map" if mapping else "gun"))
	hit(Rect2(276,767,184,55),"重置校准",_reset)
	if mapping:
		markers = data.get("markers",{}).duplicate(true)
		texture = TextureRect.new()
		texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		texture.position = FRAME.position
		texture.size = FRAME.size
		texture.mouse_default_cursor_shape = Control.CURSOR_CROSS
		texture.show_behind_parent = true
		texture.gui_input.connect(_pin)
		add_child(texture)
		stage = SubViewport.new()
		stage.size = Vector2i(FRAME.size)
		stage.own_world_3d = true
		stage.gui_disable_input = true
		stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		texture.add_child(stage)
		texture.texture = stage.get_texture()
		lens = Camera3D.new()
		stage.add_child(lens)
		lens.projection = Camera3D.PROJECTION_ORTHOGONAL
		lens.rotation.x = -PI/2.
		lens.far = 1400.
		for i in 5:
			hit(Rect2(924,222+73*i,457,62),MARKERS[i],_select_pin.bind(i))
		hit(Rect2(472,767,195,55),"切换平面图",_toggle_map)
		hit(Rect2(679,767,203,55),"清除所选点位",_unset_pin)
		_rebuild_map()
	else:
		WeaponSkin.setup(data.store,g.gun_skins)
		settings = data.get("config",WeaponSkin.defaults(ui.shop_item,data.asset)).duplicate(true)
		stage = Stage.new()
		add_child(stage)
		stage.setup(FRAME,false)
		for i in 3: hit(Rect2(924+155*i,210,145,51),"旋转 "+"XYZ"[i],_turn.bind(i))
		if not settings.has("support"): settings.support = Vector3.ZERO
		if ui.shop_item>=5 and ui.shop_item<18:
			hit(Rect2(1160,517,217,37),"切换左手和枪口",_toggle_adjustment)
		for i in 7:
			var title:String = "长度" if i==0 else (("枪口" if i>3 else "模型")+AXES[(i-1)%3])
			for signum in [-1,1]:
				hit(Rect2(1146 if signum==-1 else 1322,_row(i),57,46),("减少" if signum==-1 else "增加")+title,_nudge.bind(i,signum))
		hit(Rect2(472,767,195,55),"切换调整幅度",_coarse)
		hit(Rect2(679,767,203,55),"恢复原装武器",_original)
		_rebuild_weapon()

func _toggle_adjustment() -> void:
	adjustment = "support" if adjustment=="muzzle" else "muzzle"

func _coarse() -> void:
	coarse = not coarse

func _row(i:int) -> int:
	return 276+i*54+(34 if i>0 else 0)+(31 if i>3 else 0)

func _turn(i:int) -> void:
	settings.turns[i] = (settings.turns[i]+1)%4
	_rebuild_weapon()

func _nudge(i:int,direction:int) -> void:
	var step := direction*(.05 if coarse else .005)
	if i==0: settings.length=clampf(settings.length+step,.05,2.)
	else:
		var k := adjustment if i>3 else "offset"
		var axis := (i-1)%3
		settings[k][axis] = clampf(settings[k][axis]+step,-2.,2.)
	_rebuild_weapon()

func _dot(model:Node3D,pos:Vector3,color:Color) -> void:
	var m := MeshInstance3D.new()
	m.mesh = SphereMesh.new()
	m.mesh.radius = .012*settings.length+.004
	m.mesh.height = 2.*m.mesh.radius
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.no_depth_test = true
	ink.render_priority = 120
	ink.albedo_color = color
	m.material_override = ink
	m.position = pos
	model.add_child(m)

func _rebuild_weapon() -> void:
	var model = WeaponSkin.preview(ui.shop_item,settings)
	failure = "" if model else "无法适配该文件。请检查网格或重新导入。"
	if not model: return
	var yaw:float = stage._turn if stage.subject else 1.43
	stage.set_subject(model)
	stage._turn = yaw
	stage._yaw = yaw
	_dot(model,Vector3.ZERO,SEA)
	_dot(model,model.get_meta("muzzle"),FIRE)
	_dot(model,model.get_meta("support"),GOLD)

func _toggle_map() -> void:
	schematic = not schematic
	texture.self_modulate.a = 0. if schematic else 1.

func _select_pin(index:int) -> void:
	picking = index

func _unset_pin() -> void:
	markers.erase(CustomMap.KEYS[picking])
	_rebuild_map()

func _pin(event:InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index!=1 or not area: return
	var p:Vector2 = (event.position+FRAME.position-origin)/scale_px
	if not area.bounds.has_point(p):
		ui.note("请选择地图范围内的地面")
		return
	markers[CustomMap.KEYS[picking]] = Vector3(p.x,0,p.y)
	_rebuild_map()

func _rebuild_map() -> void:
	if area: area.free()
	pins.clear()
	area = CustomMap.new()
	stage.add_child(area)
	failure = area.build_custom(data.store,data.asset,markers)
	var box:Rect2 = area.bounds
	if not box.has_area(): return
	scale_px = minf((FRAME.size.x-46.)/box.size.x,(FRAME.size.y-46.)/box.size.y)
	origin = FRAME.get_center()-box.get_center()*scale_px
	lens.size = FRAME.size.y/scale_px
	var altitude:float = 350.
	if area.get_child_count() and area.get_child(0).has_meta("bounds"):
		altitude += area.get_child(0).get_meta("bounds").end.y
	lens.position = Vector3(box.get_center().x,altitude,box.get_center().y)
	lens.current = true
	for i in area.spawns.size(): pins[i] = area.spawns[i][0]
	for i in area.sites.size(): pins[i+2] = area.sites[i]
	for i in 5:
		if not pins.has(i) and markers.has(CustomMap.KEYS[i]): pins[i]=markers[CustomMap.KEYS[i]]
	if not failure.is_empty() and not schematic: _toggle_map()

func _reset() -> void:
	if mapping:
		markers.clear()
		_rebuild_map()
	else:
		settings = WeaponSkin.defaults(ui.shop_item,data.asset)
		_rebuild_weapon()

func cancel() -> void:
	WeaponSkin.setup(g.host.assets,g.gun_skins)
	ui.draft = {}
	ui.show_page("lobby" if mapping else "armory")

func _original() -> void:
	var prev:Dictionary = g.gun_skins.duplicate(true)
	g.gun_skins.erase(ui.shop_item)
	if not g.save_settings():
		g.gun_skins = prev
		return
	cancel()
	ui.note("已恢复 "+g.guns[ui.shop_item].name+" 的原装外观")

func apply() -> void:
	if not failure.is_empty():
		ui.note(failure)
		return
	if not g.commit_file(data): return
	if mapping:
		var index:int = g.remember_map(data,markers,area.sites.size())
		if index<0: return
		ui.arena = index
	else:
		var prev:Dictionary = g.gun_skins.duplicate(true)
		g.gun_skins[ui.shop_item] = settings.duplicate(true)
		if not g.save_settings():
			g.gun_skins = prev
			return
	cancel()
	ui.note(("已选用地图 " if mapping else "已换装 "+g.guns[ui.shop_item].name+"   /   ")+data.name)

func _draw() -> void:
	if not ui: return
	mark(58,48,1.25)
	label(124,82,"地图布置" if mapping else "武器校准",31,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	label(314,80,("LOCAL   /   " if mapping else g.guns[ui.shop_item].name+"   /   ")+data.name,19,SEA,851)
	badge(1218,43,162,55,"取消     ESC",SALT,CARD,18)
	line(58,121,1380,121,LINE)
	draw_rect(FRAME,LINE,false,1.)
	badge(58,767,205,55,"选择其他 GLB",SALT,CARD,17)
	badge(276,767,184,55,"重置校准",SALT,CARD,17)
	if mapping: _map_layout()
	else: _weapon_layout()
	if failure: paragraph(925,701,452,failure,15,FIRE,3)
	badge(924,757,457,70,"应用并选用这张地图" if mapping else "应用到 "+g.guns[ui.shop_item].name,INK,DIM if failure else SEA,21)

func _map_layout() -> void:
	if schematic:
		draw_rect(FRAME,NIGHT)
		for wall in area.walls:
			draw_rect(Rect2(origin+wall.position*scale_px,wall.size*scale_px),Color("46607a"))
		for lane in area.routes:
			var path := PackedVector2Array()
			for p in lane: path.append(origin+Vector2(p.x,p.z)*scale_px)
			if path.size()>=2: draw_polyline(path,Color(SEA,.6),1.5,true)
	for i in pins:
		var pos:Vector3 = pins[i]
		var p := origin+Vector2(pos.x,pos.z)*scale_px
		draw_circle(p,19.,INK)
		draw_circle(p,18.,DOTS[i],false,2.,true)
		if i==picking: draw_circle(p,24.,SALT,false,1.5,true)
		center(p.x-18,p.y+6,36,["攻","守","A","B","C"][i],18,DOTS[i],true)
	label(924,187,"选择点位，再点左侧地面",24,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	for i in 5:
		var y := 222+73*i
		plate(924,y,457,62,CARD if picking!=i else FADE)
		rect(924,y,5,62,DOTS[i])
		label(950,y+39,MARKERS[i],19,DOTS[i])
		if pins.has(i):
			var p:Vector3 = pins[i]
			right(1115,y+38,236,"%.1f  /  %.1f m" % [p.x,p.z],17,SALT)
		else: right(1115,y+38,236,"可选" if i==4 else "待设置",16,DIM)
	if not failure:
		label(925,638,"已生成 10 个出生位    /    %d 个目标区"%area.sites.size(),18,SEA)
		paragraph(925,677,455,"优先采用 Blender 标记。点位会吸附到附近的可通行地面。切到平面图查看路线。",16,DIM)
	badge(472,767,195,55,"真实俯视图" if schematic else "路线平面图",SALT,CARD,17)
	badge(679,767,203,55,"清除手动点位",SALT,CARD,17)

func _weapon_layout() -> void:
	label(924,184,"旋转方向    /    每次 90°",20,SALT)
	for i in 3: badge(924+155*i,210,145,51,"XYZ"[i]+"    "+str(settings.turns[i]*90)+"°",SALT,CARD,17)
	label(925,354,"移动模型    /    对齐右手",16,SEA)
	label(925,547,"移动枪口" if adjustment=="muzzle" else "移动左手",16,FIRE if adjustment=="muzzle" else GOLD)
	if ui.shop_item>=5 and ui.shop_item<18:
		badge(1160,517,217,37,"切换到左手" if adjustment=="muzzle" else "切换到枪口",SALT,CARD,16)
	for i in 7:
		var y := _row(i)
		label(925,y+31,"全长" if i==0 else AXES[(i-1)%3],17,SALT)
		badge(1146,y,57,46,"−",SALT,CARD,20)
		badge(1322,y,57,46,"＋",SALT,CARD,20)
		var number:float = settings.length if i==0 else settings["offset" if i<4 else adjustment][(i-1)%3]
		center(1204,y+31,117,"%.1f cm"%(100.*number),16,SEA,true)
	if not failure:
		label(76,701,"拖动旋转   /   面朝左侧为枪口方向",16,DIM)
		label(506,701,"● 右手",16,SEA)
		label(629,701,"● 左手",16,GOLD)
		label(755,701,"● 枪口",16,FIRE)
	badge(472,767,195,55,"步长   "+("5 cm" if coarse else "0.5 cm"),SALT,CARD,17)
	badge(679,767,203,55,"恢复原装",SALT,CARD,17)

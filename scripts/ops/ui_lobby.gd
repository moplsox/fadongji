extends "res://scripts/ops/ui_canvas.gd"

const Heroes := preload("res://scripts/ops/heroes.gd")
const NAV := ["大厅","英雄","武器库","战绩","设置"]
const PAGES := ["lobby","heroes","armory","history","settings"]
const RULES := [
	"先取 13 分，半场换边。12 平后净胜两分。",
	"先取 5 分。4 平后净胜两分。",
	"8 分钟团队对抗。先获 40 次击杀，阵亡 3 秒后重生。",
	"静止靶兵，随时打开商店练枪和技能。",
	"右侧调整赛制和阵营。"
]
const CONFIG := ["rounds","cash","buy","time","defend"]
const OPTION := ["目标分数","初始资金","购买时间","回合时间","起始阵营"]
const DESCRIPTION := ["海滨科研城   /   双目标","沙漠研究所   /   三目标","极地科考站   /   双目标"]
var stage: TextureRect
var _skill := 2
var _records := 0

func setup(owner_ui) -> void:
	super(owner_ui)
	_menu()
	if ui.page=="history": return
	stage = Stage.new()
	add_child(stage)
	stage.setup(Rect2(431,80,578,728),true)
	_apply()

func _select(i: int) -> void:
	ui.hero = i
	_menu()
	_apply()

func _apply() -> void:
	stage.set_subject(g.make_hero(ui.hero,true))
	ui.background.material.set_shader_parameter("tint",OP[ui.hero])

func _change_mode(index: int) -> void:
	ui.mode = index
	_menu()

func _menu() -> void:
	clear_buttons()
	for i in NAV.size():
		hit(Rect2(363+i*122,10,113,66),NAV[i],ui.show_page.bind(PAGES[i]))
	hit(Rect2(1107,21,160,42),"返回造物场",g.leave)
	hit(Rect2(1279,21,104,42),"退出游戏",ui.show_page.bind("exit"))
	if ui.page=="history":
		if g.history.size()>8:
			hit(Rect2(1080,778,123,46),"较新战绩",func(): _records = maxi(0,_records-8))
			hit(Rect2(1217,778,123,46),"较早战绩",func():
				if _records+8<g.history.size(): _records+=8)
		return
	var dossier: bool = ui.page=="heroes"
	if not dossier:
		for i in 5:
			hit(Rect2(57,176+51*i,335,48),MATCH[i],_change_mode.bind(i))
		hit(Rect2(57,502,53,81),"上一张地图",func(): ui.arena = posmod(ui.arena-1,g.map_count()))
		hit(Rect2(110,502,282,81),"下一张地图",func(): ui.arena = (ui.arena+1)%g.map_count())
		hit(Rect2(57,583,171,50),"导入地图 GLB",ui.choose_file.bind("map"))
		hit(Rect2(229,583,163,50),"地图点位",_map_action)
		for i in 5:
			hit(Rect2(57+68*i,686,63,48),AI[i],func(): ui.level = i)
	hit(Rect2(57,766,335,77),"开始游戏" if not dossier else "确定英雄",ui.start if not dossier else ui.show_page.bind("lobby"))
	for i in 8:
		hit(Rect2(1043+(i%4)*87,589+87*(i/4),77,77),Heroes.info(i).name,_select.bind(i))
	hit(Rect2(1043,780,199,56),"导入 GLB",ui.choose_skin)
	hit(Rect2(1252,780,129,56),"恢复原装",ui.reset_skin)
	if ui.mode!=4 or dossier:
		for i in 4:
			hit(Rect2(1043+i*87,325,77,70),g.powers.info(ui.hero,i).name,func(): _skill = i,func(): _skill = i)
	else:
		for i in 5:
			hit(Rect2(1186,203+i*64,45,50),"减少"+OPTION[i],_adjust.bind(i,-1))
			hit(Rect2(1336,203+i*64,45,50),"增加"+OPTION[i],_adjust.bind(i,1))

func _map_action() -> void:
	if ui.arena>=3: ui.edit_map()
	else: ui.arena = (ui.arena+1)%g.map_count()

func _adjust(i: int,d: int) -> void:
	if i==4:
		ui.custom.defend = not ui.custom.defend
		return
	var key: String = CONFIG[i]
	ui.custom[key] = clampi(ui.custom[key]+[1,200,5,10][i]*d,[1,800,5,30][i],[13,9000,60,180][i])

func _draw() -> void:
	if not ui: return
	rect(0,0,1440,84,Color(INK,.77))
	line(56,84,1384,84,Color(LINE,.58))
	mark(57,22,1.22)
	label(123,44,"弧光行动",23,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	label(125,65,"A R C    O P S",12,SEA)
	for i in 5:
		var active: bool = PAGES[i]==ui.page
		center(363+i*122,51,113,NAV[i],20,SEA if active else DIM,active)
		if active: rect(384+i*122,81,71,3,SEA)
	center(1107,49,160,"‹    返回造物场",17,SALT)
	center(1279,49,104,"退出游戏",16,DIM)
	if ui.page=="history":
		_history()
		return
	var dossier: bool = ui.page=="heroes"
	if dossier: _dossier()
	else: _config()
	if ui.mode==4 and not dossier: _custom()
	else: _abilities()
	_roster()
	# Coordinate ticks and rotation handle below the interactive hero.
	for j in [-1,1]:
		var xx: int = 720+265*j
		for i in 27:
			line(xx,220+i*16,xx+(12 if i%5==0 else 4)*j,220+i*16,Color(SALT,.3))
		chevron(720+110*j,817,j,SEA,5)
	center(597,822,246,"拖动旋转角色",15,DIM)
	line(57,867,1383,867,Color(LINE,.6))
	draw_circle(Vector2(63,882),3.4,SEA)
	label(75,887,"本地对战     /     无需联网",14,DIM)
	right(1010,887,372,"FIELDWORKS      +      ARC  OPS",13,DIM)

func _config() -> void:
	label(56,149,"选择模式",29,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	right(246,149,146,"5   V   5     /    AI",15,SEA)
	for i in 5:
		var y := 176+i*51
		var active: bool = ui.mode==i
		plate(57,y,335,48,Color(SEA,.18) if active else Color(NIGHT,.72))
		if active: rect(57,y,4,48,SEA)
		label(75,y+31,"0%d" % (i+1),15,SEA if active else DIM)
		label(119,y+32,MATCH[i],20,SEA if active else SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,active)
		if active: chevron(364,y+24,1,SEA)
	paragraph(57,458,339,RULES[ui.mode],16,DIM,2)
	_landscape()
	label(57,670,"AI 难度",18)
	right(149,670,243,AI[ui.level],17,SEA)
	for i in 5:
		plate(57+68*i,686,63,48,SEA if ui.level==i else CARD,7)
		for j in i+1:
			rect(88+68*i+j*7-3.5*i,711-j*4,4,9+j*4,INK if ui.level==i else DIM)
	badge(57,766,335,77,"开始游戏",INK,FIRE,26)
	chevron(354,804,1,INK,8)
	chevron(364,804,1,INK,8)

func _landscape() -> void:
	var index: int = ui.arena
	var c: Color = [Color("71cfea"),Color("fda16f"),Color("bfd7f8"),SEA][mini(index,3)]
	draw_set_transform(Vector2(57,502))
	plate(0,0,335,131,c.darkened(.48))
	draw_circle(Vector2(257,44),31,c.lightened(.32))
	match index:
		0:
			for i in 10:
				var y := 20+(i*73)%48
				rect(70+i*22,y,19,86-y,c.darkened(.68))
				rect(71+i*22,y+8,9,4,FIRE if i%2==0 else c)
			poly([57,85,335,43,335,55,57,96],CARD)
			line(124,77,334,45,SEA,1)
			line(211,69,211,105,CARD,9)
			line(318,51,318,101,CARD,9)
		1:
			poly([0,62,139,28,163,63,209,36,246,57,311,23,335,49,335,100,0,100],c.darkened(.5))
			rect(198,17,13,69,Color("703b3b"))
			rect(201,24,4,46,SALT)
			for i in 5:
				poly([127+i*44,70,139+i*44,52,167+i*44,52,154+i*44,70],NIGHT)
				line(130+i*44,68,141+i*44,53,c)
		2:
			poly([0,32,122,75,187,14,227,45,251,36,296,58,335,26,335,125,0,125],c.lightened(.1))
			poly([184,19,160,68,126,71],FADE)
			poly([230,43,215,61,201,59,184,19],c.darkened(.19))
			poly([175,74,219,42,252,44,278,63,319,54,279,89,198,89],NIGHT)
			rect(230,48,15,6,FIRE)
		_:
			for j in 12:
				line(68+j*24,2,68+j*24,80,Color(SEA,.25))
				line(50,10*j,335,10*j,Color(SEA,.25))
			draw_arc(Vector2(237,41),25,0,TAU,32,SEA,1.6)
			draw_circle(Vector2(237,41),5,SEA)
	for i in 30:
		rect(i*10,0,10,131,Color(INK,.71*(1.-i/30.)))
	rect(0,81,324,50,Color(INK,.79))
	chevron(25,42,-1,SALT)
	chevron(313,42,1,SALT)
	label(51,27,g.map_code(index)+"    /    %d · %d"%[index+1,g.map_count()],13,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	label(51,61,g.map_title(index).left(19),23,SALT,245,HORIZONTAL_ALIGNMENT_LEFT,true)
	label(17,113,"＋ 导入地图 GLB",17,SEA)
	line(171,91,171,120,LINE)
	if index>=3: label(195,113,"编辑比赛点位",17,SALT)
	else: label(189,113,"下一张地图    ›",16,SALT)
	draw_set_transform(Vector2.ZERO)

func _custom() -> void:
	label(1043,153,"比赛规则",27,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	for i in 5:
		var y := 203+i*64
		plate(1043,y,338,50,Color(NIGHT,.88))
		label(1061,y+32,OPTION[i],18,DIM)
		chevron(1208,y+24,-1)
		chevron(1358,y+24,1)
		var val: String = str(ui.custom[CONFIG[i]])
		if i==4: val = "防守" if ui.custom.defend else "进攻"
		elif i in [2,3]: val += " 秒"
		center(1230,y+32,104,val,18,SEA,true)

func _abilities() -> void:
	var data := Heroes.info(ui.hero)
	var c: Color = OP[ui.hero]
	label(1043,147,"0%d     /     %s" % [ui.hero+1,data.role],17,c,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	label(1040,218,data.name,63,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	paragraph(1044,252,336,data.bio,16,DIM)
	for i in 4:
		var x := 1043+i*87
		plate(x,325,77,70,c if i==_skill else Color(CARD,.88))
		skill(x+39,350,38,ui.hero,i,INK if i==_skill else SALT)
		center(x,385,77,g.key_text(["c","q","e","x"][i]),14,INK if i==_skill else DIM,true)
	var info: Dictionary = g.powers.info(ui.hero,_skill)
	label(1043,435,info.name,21,c,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	right(1242,435,139,["购买技能","购买技能","招牌技能","终极技能"][_skill],15,DIM)
	paragraph(1044,468,337,info.desc,16,SALT,3)

func _roster() -> void:
	label(1043,567,"出战英雄    /    "+Heroes.info(ui.hero).name,18)
	if g.skins.has(ui.hero): right(1273,567,108,"自定义",15,SEA)
	for i in 8:
		var x := 1043+(i%4)*87
		var y := 589+(i/4)*87
		if i==ui.hero: draw_rect(Rect2(x-3,y-3,83,83),SALT,false,2)
		portrait(x,y,77,i,OP[i])
		if g.skins.has(i): rect(x+4,y+4,7,7,SEA)
	badge(1043,780,199,56,"＋  导入 GLB",SEA,CARD,17)
	badge(1252,780,129,56,"恢复原装",SALT,NIGHT,17)

func _dossier() -> void:
	label(57,153,"技能档案",29,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	for i in 4:
		var info: Dictionary = g.powers.info(ui.hero,i)
		var y := 187+132*i
		plate(57,y,335,120,Color(NIGHT,.82))
		skill(95,y+36,45,ui.hero,i,OP[ui.hero])
		label(134,y+40,info.name,19,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
		right(257,y+38,113,["购买","购买","招牌","终极"][i],14,DIM)
		label(77,y+75,("费用 %s    ·    最多 %s 次" % [info.price,info.max]) if i<2 else ("终极充能   7 点" if i==3 else "每回合自动获得"),16,SEA)
		label(77,y+101,"冷却 %.1f s      持续 %.1f s      半径 %.1f m" % [info.cooldown,info.duration,info.radius],14,DIM)
	badge(57,766,335,77,"确定英雄",INK,FIRE,24)

func _history() -> void:
	label(98,164,"本地战绩",32,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	right(1140,164,201,"%d 场已结束" % g.history.size(),16,SEA)
	for i in 6:
		label([120,271,479,705,898,1114][i],224,["结果","出战英雄","地图","模式","比分","击杀 / 阵亡 / 助攻"][i],16,DIM)
	if not g.history:
		center(198,421,1044,"尚无战绩",29,SALT,true)
		center(198,470,1044,"完成一场比赛后，在这里回顾比分与个人表现。",18,DIM)
	for i in mini(g.history.size()-_records,8):
		var row: Dictionary = g.history[i+_records]
		var y := 244+i*65
		var c: Color = SEA if row.won else FIRE
		plate(98,y,1242,61,Color(NIGHT,.91))
		rect(98,y,4,61,c)
		label(120,y+26,"胜利" if row.won else "失利",17,c)
		label(120,y+48,row.date.replace("T"," "),13,DIM,148)
		portrait(271,y+8,45,row.hero,c)
		label(331,y+38,Heroes.info(row.hero).name,18)
		label(479,y+38,str(row.get("map_title",g.map_title(row.map))).left(13),18)
		label(705,y+38,MATCH[MODES.find(row.mode)],18)
		label(898,y+38,row.score,20,c)
		label(1114,y+38,"%d    /    %d    /    %d" % [row.kills,row.deaths,row.assists],18)
	if g.history.size()>8:
		badge(1080,778,123,46,"较新",SALT,CARD)
		badge(1217,778,123,46,"较早",SALT,CARD)

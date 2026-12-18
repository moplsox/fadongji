extends "res://scripts/ops/ui_radar.gd"
## Match HUD lives above the separate world and first-person viewports.
const T := preload("res://scripts/ops/tuning.gd")
const GLASS := Color("071421d9")
const MID := Vector2(720,450)
const POWER := ["c","q","e","x"]

func setup(owner_ui) -> void:
	super(owner_ui)
	if ui.page=="over":
		hit(Rect2(462,799,248,61),"返回大厅",g.lobby)
		hit(Rect2(730,799,248,61),"再来一局",ui.start)

func _draw() -> void:
	if not g or not is_instance_valid(g.me): return
	if ui.page=="over" or g.board:
		_board(ui.page=="over")
		return
	var a = g.viewer
	if not is_instance_valid(a): return
	var flash := clampf(a.blind,0.,1.) if a.alive else 0.
	if flash>0.:
		rect(-1200,-800,3840,2500,Color(.94,.99,1.,flash))
	if g.tactical and flash<.55:
		draw_map(true)
		return
	if a.alive:
		_aim(a)
		_interaction(a)
	_loadout(a)
	_clock_bar()
	if flash<.55: draw_map(false)
	_feed()
	if not g.me.alive: _report()
	if g.phase=="end":
		var won: bool = g.winner==0
		var c := SEA if won else FIRE
		plate(450,179,540,113,GLASS,22)
		rect(450,179,540,4,c)
		center(450,237,540,"回合胜利" if won else "回合失利",36,c,true)
		center(450,271,540,g.reason,18)
	elif g.phase=="buy":
		plate(479,127,482,94,GLASS,16)
		rect(479,127,482,3,SEA)
		center(479,168,482,"购买阶段",25,SALT,true)
		center(479,201,482,"[ %s ]  商店          [ %s ]  提前开局" % [g.key_text("shop"),g.key_text("skip")],17,SEA)

func _clock_bar() -> void:
	poly([332,10,1108,10,1088,70,352,70],GLASS)
	var seconds := maxi(0,ceili(g.clock))
	var caption := "%02d:%02d" % [seconds/60,seconds%60]
	if g.mode=="training": caption = "训练"
	var alert: bool = g.planted or seconds<=10 and g.mode!="training"
	var top := FIRE if alert else SALT
	poly([653,10,787,10,766,70,674,70],Color(top,.13))
	center(655,51,130,caption,29,top,true)
	rect(653,10,134,3,top)
	for i in 2:
		var x := 353+i*496
		var c := SEA if i==0 else FIRE
		center(593+188*i,52,66,str(g.scores[i]),30,c,true)
		for j in 5:
			var b = g.actors[i*5+j]
			var px := x+48*j
			portrait(px,18,43,b.hero,c)
			if not b.alive:
				rect(px,18,43,43,Color(INK,.84))
				line(px+12,29,px+31,49,DIM,2)
				line(px+31,29,px+12,49,DIM,2)
			elif b==g.viewer:
				draw_rect(Rect2(px-1,17,45,45),SALT,false,2.)
			if g.carrier==b and i==0:
				poly([px+36,13,px+43,20,px+36,27,px+29,20],GOLD)
	var state := "核心未部署"
	if g.attacking==0 and g.carrier:
		state = "核心  ·  "+g.carrier.title
	elif not g.carrier and g.attacking==0:
		state = "核心已掉落"
	if g.planted:
		var site: int = g.site(g.bomb)
		state = ("%s 点  ·  " % char(65+site) if site>=0 else "")+"核心已启动"
	if g.phase=="end": state = "回合结束"
	var side := "进攻方" if g.attacking==0 else "防守方"
	var text := "%s    /    第 %d 回合    /    %s" % [side,g.round_no,state]
	if g.practice():
		var kind: String = g.mode_names[g.mode]
		if g.mode=="deathmatch": kind += "   ·   目标 %d"%g.target
		text = "%s    /    [ %s ]  免费装备" % [kind,g.key_text("shop")]
	badge(505,70,430,31,text,FIRE if g.planted else SALT,GLASS,15)
	if g.planted:
		meter(505,101,421,3,g.clock/T.FUSE,FIRE)

func _feed() -> void:
	for i in mini(5,g.feed.size()):
		var row: Dictionary = g.feed[i]
		var c := SEA if row.team==0 else FIRE
		var y := 83+i*39
		plate(1063,y,353,36,GLASS,8.)
		rect(1063,y,3,36,c)
		right(1071,y+24,103,row.killer,15,c,true)
		label(1305,y+24,row.dead,15,FIRE if row.team==0 else SEA,102,HORIZONTAL_ALIGNMENT_LEFT,true)
		var id := -1
		for w in g.guns:
			if row.weapon==w.name:
				id = w.id
				break
		if id>=0: gun(1188,y+18,56,id,SALT)
		else: center(1177,y+24,77,row.weapon,13,SALT)
		if row.through:
			for j in 2: chevron(1255+j*6,y+17,1,GOLD,5)
		if row.head:
			draw_circle(Vector2(1283,y+18),7,FIRE,false,1.6,true)
			line(1272,y+18,1294,y+18,FIRE,1.4)
			line(1283,y+7,1283,y+29,FIRE,1.4)

func _loadout(a) -> void:
	var hp := FIRE if a.hp<31 else SEA
	plate(26,773,290,103,GLASS,19)
	portrait(41,789,71,a.hero,OP[a.hero])
	rect(130,820,20,6,hp)
	rect(137,813,6,20,hp)
	label(158,836,str(ceili(a.hp)),34,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	shield(242,824,12,DIM)
	label(260,832,str(ceili(a.armor)),21,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	label(131,801,a.title,16,SALT,153)
	meter(130,850,155,6,a.hp/100.,hp)
	meter(229,803,56,3,a.armor/50.,DIM)
	for i in 4:
		var x := 504+i*110
		var spec: Dictionary = g.powers.info(a.hero,i)
		var charge: int = a.ult if i==3 else a.charges[i]
		var count: int = 7 if i==3 else spec.max
		var ready: bool = a.jammed<=0 and a.cooldowns[i]<=0 and charge>=(7 if i==3 else 1)
		var c := SEA if ready else DIM
		if i==3 and ready: c = GOLD
		if g.preview==i: c = SALT
		plate(x,773,102,103,Color(CARD,.95) if g.preview==i else GLASS)
		skill(x+50,803,44,a.hero,i,c)
		if a.cooldowns[i]>0:
			badge(x+20,787,62,30,"%.1f" % a.cooldowns[i],SALT,INK,16)
		for j in count:
			var w := 80./count
			rect(x+10+j*w,829,w-2,4,c if j<charge else LINE)
		var key: String = g.key_text(POWER[i])
		center(x,858,100,key+"  ·  "+str(charge) if i!=3 else key+"  ·  %d/7"%charge,14 if key.length()>2 else 16,c,true)
	plate(1106,773,308,103,GLASS,19)
	gun(1124,810,100,a.gun.id,SALT)
	label(1123,856,a.gun.name,17,SEA,137,HORIZONTAL_ALIGNMENT_LEFT,true)
	right(1258,856,133,"¤  %d" % a.cash,17,GOLD,true)
	if a.gun.mag>0:
		right(1237,824,78,str(a.ammo),36,FIRE if a.ammo<=a.gun.mag*.2 else SALT,true)
		label(1326,822,"/  %s" % a.reserve,20,DIM)
	else: right(1240,819,151,a.gun.category,20,SALT,true)
	var status := []
	if a.jammed>0: status.append("干扰")
	if a.revealed>0: status.append("已暴露")
	if a.slow<1.: status.append("减速")
	if a.buff>1.: status.append("过载")
	if a.status.has("protected"): status.append("镜盾")
	if a.status.has("remote"): status.append("远程操控")
	if a.quiet: status.append("静步" if not a.crouched else "下蹲")
	if status: badge(516,733,408,31,"   /   ".join(status),GOLD,GLASS,15)
	if a.reloading>0:
		meter(1123,865,269,4,1.-a.reloading/a.gun.reload,SEA)
	if (a.equipping>0 or a.inspecting>0) and g.me.alive:
		_slots(a)

func _slots(a) -> void:
	var y := 730
	for i in 4:
		var id: int = a.inventory[i]
		if id<0: continue
		var c := SEA if i==a.slot else SALT
		var key: String = g.key_text(["primary","pistol","knife","device"][i])
		plate(1237,y,177,35,GLASS,8.)
		center(1240,y+23,67,key,14,c,true)
		gun(1314,y+17,73,id,c)
		if i==a.slot: rect(1237,y,3,35,SEA)
		y-=40

func _aim(a) -> void:
	if not a.ads and not a.interaction and a.slot!=3:
		var gap := clampf(3.5+a.error*5.5,4.,43.)
		for d in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
			draw_line(MID+d*(gap-1),MID+d*(gap+8),Color(INK,.95),4.,true)
			draw_line(MID+d*gap,MID+d*(gap+7),SEA,2.2,true)
		draw_circle(MID,1.2,SALT)
	if a.hit_time>0:
		var t := clampf(a.hit_time*4.,0.,1.)
		var angle: float = a.hit_angle-PI*.5
		for i in 4:
			draw_arc(MID,96+i*4,angle-.39+.07*i,angle+.39-.07*i,26,Color(FIRE,t*(1.-i*.23)),4.4,true)
		var window:Vector2 = get_viewport_rect().size/ui.root.scale
		for i in 12:
			draw_rect(Rect2(MID-window*.5,window).grow(-3*i),Color(FIRE,t*.27*(1.-i/12.)),false,3.)
	if a.confirm>0:
		for i in 4:
			var d := Vector2.UP.rotated(PI*.25+i*PI*.5)
			draw_line(MID+d*8,MID+d*18,INK,4.,true)
			draw_line(MID+d*9,MID+d*17,FIRE if a.frag>0 else SALT,2.6,true)
	if a.frag>0:
		var y := 615+minf(a.frag*5.,7.)
		draw_circle(Vector2(720,y),25,GLASS)
		draw_arc(Vector2(720,y),25,-PI*.5,-PI*.5+TAU*minf(1.,a.frag),40,SEA,3.,true)
		mark(704,y-13,.82,SEA)
		for d in [-1,1]:
			chevron(720+d*41,y,-d,SEA,8)
			line(720+d*60,y,720+d*91,y,SEA,2.)

func _interaction(a) -> void:
	if a.interaction:
		var plant: bool = a.interaction=="plant"
		var duration := T.PLANT if plant else T.DEFUSE
		plate(533,491,374,66,GLASS)
		center(533,521,374,"%s   /   %.1f s" % ["正在安装" if plant else "正在拆除",maxf(.0,duration-a.progress)],18,SALT,true)
		meter(553,536,334,6,a.progress/duration,SEA)
		if not plant: rect(718,533,4,12,GOLD)
	elif a==g.me:
		var hint: String = "" if g.phase=="buy" else g.prompt()
		if g.preview>=0:
			var spec: Dictionary = g.powers.info(a.hero,g.preview)
			hint = "%s    /    %s" % [spec.name,spec.desc]
		if hint:
			var width := clampf(bold.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+64.,220.,802.)
			badge(720-width*.5,539,width,41,hint,SALT,GLASS,17)

func _report() -> void:
	plate(1064,309,352,392,GLASS,19)
	rect(1064,309,352,3,FIRE)
	label(1085,351,"阵亡报告",23,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	right(1211,350,181,"击杀者   "+g.me.killer,15,FIRE)
	var stats := {}
	var lethal := ""
	for row in g.me.report:
		var incoming: bool = row.victim==g.me.title
		var other: String = row.attacker if incoming else row.victim
		if other not in stats: stats[other] = [0,0]
		stats[other][1 if incoming else 0] += row.amount
		if incoming: lethal = "%s   ·   %s   ·   %d 伤害" % [row.weapon,row.zone,row.amount]
	label(1086,384,lethal,16,GOLD,312)
	line(1086,405,1395,405)
	label(1086,433,"交战对象",15,DIM)
	right(1246,433,65,"造成",15,SEA)
	right(1323,433,66,"承受",15,FIRE)
	var i := 0
	for name0 in stats:
		var y := 465+i*29
		label(1086,y,name0,16,SALT,155)
		right(1246,y,65,str(stats[name0][0]),16,SEA,true)
		right(1323,y,66,str(stats[name0][1]),16,FIRE,true)
		i+=1
		if i==6: break
	line(1086,632,1395,632)
	var view: String = "观战   /   "+g.viewer.title if g.viewer.alive else "等待下一回合"
	if g.practice(): view = "%.1f s  后重生" % maxf(.0,3.-g.me.dead_time)
	center(1074,661 if g.viewer.alive and not g.practice() else 675,330,view,18,SEA,true)
	if g.viewer.alive and not g.practice():
		center(1074,686,330,"%s  /  %s   切换视角" % [g.key_text("prev"),g.key_text("next")],14,DIM)

func _board(finished: bool) -> void:
	rect(-1200,-800,3840,2500,Color(INK,.86))
	var outcome := SEA if g.winner==0 else FIRE
	var title := ("比赛胜利" if g.winner==0 else "比赛失利") if finished else "计分板"
	mark(143,72,1.1,outcome if finished else SEA)
	label(201,104,title,31,outcome if finished else SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	label(145,142,"%s    /    %s    /    %s" % [g.map_title(g.map_id).left(14),g.mode_names[g.mode],AI[g.difficulty]],17,DIM)
	center(577,111,112,str(g.scores[0]),47,SEA,true)
	center(687,106,66,"VS",18,DIM,true)
	center(751,111,112,str(g.scores[1]),47,FIRE,true)
	right(938,102,357,g.reason if finished else "第 %d 回合" % g.round_no,20,SALT,true)
	right(938,142,357,"本地战绩已更新" if finished else "松开 %s  关闭计分板" % g.key_text("board"),16,DIM)
	var cols := ["状态","击杀","阵亡","助攻","终极充能","武器","资金"]
	for i in 7: center(543+i*108,200,103,cols[i],16,DIM)
	for i in 2:
		var y := 215+i*283
		var c := SEA if i==0 else FIRE
		var team := "我方" if i==0 else "敌方"
		if not g.practice(): team += "  /  "+("进攻" if i==g.attacking else "防守")
		label(145,y-15,team,17,c,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
		for j in 5:
			var a = g.actors[5*i+j]
			var row := y+j*47
			plate(143,row,1154,45,Color(c,.26 if a==g.me else .09),7)
			rect(143,row,4,45,c)
			portrait(163,row+4,37,a.hero,c)
			label(221,row+29,a.title,17,SALT if a.alive else DIM,228,HORIZONTAL_ALIGNMENT_LEFT,a==g.me)
			if a==g.carrier and i==0: gun(461,row+22,43,19,GOLD)
			var show: bool = i==0 or finished
			var state := "存活" if a.alive else "阵亡"
			if a.alive and show: state = "%s + %s" % [ceili(a.hp),ceili(a.armor)]
			center(543,row+29,103,state,16,c if a.alive else DIM)
			for k in 3:
				center(651+k*108,row+29,103,str([a.kills,a.deaths,a.assists][k]),18,SALT,true)
			center(975,row+29,103,"%s / 7" % a.ult,16,GOLD if a.ult==7 else SALT)
			if show:
				gun(1104,row+23,63,a.gun.id,SALT)
				center(1191,row+29,103,"¤ %s" % a.cash,16,GOLD)
			else:
				for k in 2: center(1083+108*k,row+29,103,"—",16,DIM)
	if finished:
		badge(462,799,248,61,"返回大厅",SALT,CARD,19)
		badge(730,799,248,61,"再来一局",INK,SEA,19)
	else:
		center(435,824,570,"[ %s ]  战术地图          [ %s ]  暂停与设置" % [g.key_text("map"),g.key_text("pause")],17,DIM)
